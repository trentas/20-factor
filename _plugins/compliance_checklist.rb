require 'digest'

module Jekyll
  class ComplianceChecklistGenerator < Generator
    safe true
    priority :high

    CHECKLIST_HEADING = /^##\s+Compliance Checklist\s*$/
    NEXT_HEADING = /^##\s+/
    CHECKLIST_ITEM = /^-\s+\[[x\s]\]\s+(.+?)\s*$/i
    TITLE_PATTERN = /^\d+\.\s+(.+)$/
    CATEGORY_PATTERN = /^Tier\s+(\d+):\s*(.+)$/

    # An item ends with tags in backticks: one level, then any `if:` and `legal:` tags.
    # The vocabulary lives in _data/checklist_tags.yml.
    TRAILING_TAG = /\s+`([^`\s]+)`\z/
    PREFIXED_TAG = /\A(?:if|legal):/
    KEY_SHAPE = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
    LEGEND_ANCHOR = 'checklist-tags'

    def generate(site)
      collection = site.collections['projects']
      return unless collection

      vocabulary = site.data['checklist_tags'] || {}
      @levels = keys_of(vocabulary['levels'])
      @traits = keys_of(vocabulary['traits'])
      @jurisdictions = keys_of(vocabulary['jurisdictions'])
      validate_vocabulary(vocabulary)

      factor_paths = {}
      catalog_lines = []
      level_counts = Hash.new(0)
      legend = legend_for(site)

      collection.docs.each do |doc|
        num = doc.data['importance']
        fail!(doc, "front matter needs an integer 'importance' (the factor number)") unless num.is_a?(Integer)
        fail!(doc, "factor number #{num} is already used by #{factor_paths[num]}") if factor_paths[num]
        factor_paths[num] = doc.relative_path

        tier_num, tier_slug = parse_category(doc.data['category'])
        fail!(doc, "category must look like 'Tier N: Name'") unless tier_slug

        items = extract_checklist(doc.content)
        fail!(doc, "no '## Compliance Checklist' section with '- [ ]' items") if items.empty?

        entries = items.map { |raw| parse_item(doc, num, raw) }
        duplicate = entries.group_by { |e| e['id'] }.find { |_, group| group.size > 1 }
        fail!(doc, "checklist item appears twice: #{duplicate.last.first['text']}") if duplicate
        entries.each do |e|
          catalog_lines << [e['id'], e['level'], e['when'].join(','), e['legal'].join(',')].join(' ')
          level_counts[e['level']] += 1
        end

        doc.data['compliance_items'] = entries.map { |e| e['text'] }
        doc.data['compliance_entries'] = entries
        doc.data['factor_name'] = extract_factor_name(doc.data['title'])
        doc.data['tier_num'] = tier_num
        doc.data['tier_slug'] = tier_slug
        doc.content = doc.content.sub(CHECKLIST_HEADING) { |heading| "#{heading}\n\n#{legend}" }
      end

      # The version changes when an item is added, removed, reworded, or retagged.
      site.data['checklist_catalog'] = {
        'version' => Digest::SHA256.hexdigest(catalog_lines.sort.join("\n"))[0, 16],
        'items' => catalog_lines.size,
        'levels' => @levels.to_h { |level| [level, level_counts[level]] }
      }
    end

    private

    # An item's ID comes from its factor and its exact wording (whitespace-normalized),
    # without its tags. Rewording an item gives it a new ID, so the assessment asks
    # people to reconfirm answers recorded against the old wording instead of silently
    # carrying them over. Retagging an item keeps its ID and its answers.
    def item_id(factor_num, text)
      Digest::SHA256.hexdigest("#{factor_num}\n#{text.strip.gsub(/\s+/, ' ')}")[0, 16]
    end

    # Splits "wording `level` `if:trait` `legal:xx`" into its wording and tags. Trailing
    # code spans are tags only while they are a level or start with `if:` / `legal:`,
    # so wording that itself ends in a code span stays intact.
    def parse_item(doc, factor_num, raw)
      text = raw.strip
      tags = []
      while (m = text.match(TRAILING_TAG)) && (@levels.include?(m[1]) || m[1].match?(PREFIXED_TAG))
        tags.unshift(m[1])
        text = m.pre_match
      end

      levels, conditions, laws = [], [], []
      tags.each do |tag|
        kind, key = tag.include?(':') ? tag.split(':', 2) : ['level', tag]
        case kind
        when 'level'
          fail!(doc, "unknown level `#{tag}` on: #{text}") unless @levels.include?(key)
          levels << key
        when 'if'
          fail!(doc, "unknown condition `#{tag}` on: #{text}") unless @traits.include?(key)
          conditions << key
        when 'legal'
          fail!(doc, "unknown jurisdiction `#{tag}` on: #{text}") unless @jurisdictions.include?(key)
          laws << key
        end
      end
      unless levels.size == 1
        fail!(doc, "checklist item needs exactly one level tag (#{@levels.map { |l| "`#{l}`" }.join(', ')}): #{text}")
      end

      {
        'id' => item_id(factor_num, text),
        'text' => text,
        'level' => levels.first,
        'when' => conditions.uniq,
        'legal' => laws.uniq
      }
    end

    # One sentence under each checklist heading, so a factor page explains its own tags.
    def legend_for(site)
      levels = @levels.map { |l| "`#{l}`" }.join(', ')
      "Each item ends with its level (#{levels}). Where it does not apply to every application, " \
        "an `if:` tag names the condition, and a `legal:` tag marks a legal obligation and its jurisdiction. " \
        "[What the tags mean](#{site.config['baseurl']}/assessment.html##{LEGEND_ANCHOR})."
    end

    def keys_of(list)
      Array(list).map { |entry| entry['key'].to_s }
    end

    # The assessment page trusts this file: keys become HTML attributes there, and a
    # characteristic that requires itself would never resolve.
    def validate_vocabulary(vocabulary)
      vocab_fail!('must list levels') if @levels.empty?
      { 'levels' => @levels, 'traits' => @traits, 'jurisdictions' => @jurisdictions }.each do |kind, keys|
        bad = keys.find { |key| !key.match?(KEY_SHAPE) }
        vocab_fail!("#{kind} key #{bad.inspect} must be lowercase letters, digits, and hyphens") if bad
        vocab_fail!("#{kind} keys must be unique") unless keys.uniq.size == keys.size
      end

      requires = Array(vocabulary['traits']).to_h { |t| [t['key'].to_s, Array(t['requires']).map(&:to_s)] }
      requires.each do |key, needed|
        unknown = needed - @traits
        vocab_fail!("trait `#{key}` requires unknown #{unknown.join(', ')}") unless unknown.empty?
      end
      visiting = {}
      visit = lambda do |key|
        vocab_fail!("trait `#{key}` requires itself, directly or through another trait") if visiting[key] == :open
        next if visiting[key] == :done
        visiting[key] = :open
        requires[key].each { |needed| visit.call(needed) }
        visiting[key] = :done
      end
      requires.each_key { |key| visit.call(key) }
    end

    def vocab_fail!(message)
      raise Jekyll::Errors::FatalException, "_data/checklist_tags.yml: #{message}"
    end

    # A factor without a checklist would silently drop out of the assessment, so the
    # build fails instead.
    def fail!(doc, message)
      raise Jekyll::Errors::FatalException, "#{doc.relative_path}: #{message}"
    end

    def extract_checklist(content)
      return [] unless content
      in_section = false
      items = []
      content.each_line do |line|
        if !in_section
          in_section = true if line =~ CHECKLIST_HEADING
        else
          break if line =~ NEXT_HEADING
          if (m = line.match(CHECKLIST_ITEM))
            items << m[1]
          end
        end
      end
      items
    end

    def extract_factor_name(title)
      return nil unless title
      m = title.to_s.match(TITLE_PATTERN)
      m ? m[1] : title.to_s
    end

    def parse_category(category)
      return [nil, nil] unless category
      m = category.to_s.match(CATEGORY_PATTERN)
      return [nil, nil] unless m
      [m[1].to_i, m[2].downcase.strip]
    end
  end
end
