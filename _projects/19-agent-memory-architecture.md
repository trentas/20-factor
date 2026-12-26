---
layout: page
importance: 19
category: "Tier 4: Intelligence"
title: "19. Agent Memory Architecture"
nav_order: 4
description: "Vector, graph, and episodic memory layers with identity-bound lifecycle, decay, and right-to-erasure."
---

# Factor 19: Agent Memory Architecture

> Long-term agent memory — vector, graph, and episodic — is a curated, mutable, identity-bound layer with its own lifecycle: write, recall, decay, redact, audit. It is distinct from caching (reactive, ephemeral) and from RAG (read-mostly knowledge) and demands its own design and compliance posture.

## Motivation

Agents that learn from interaction — a coding assistant that remembers your preferences, a customer-success agent that remembers a user's history across months, a research agent that builds a working understanding of a domain — need **memory**. Memory is not the same as cache and not the same as RAG.

- **Cache (Factor 12)** is *reactive*: an automatic, ephemeral lookup keyed on content hash or semantic similarity. It accelerates repeated work. Cache is correct or stale, never authoritative.
- **RAG (Factor 17)** is *read-mostly knowledge*: documents, policies, manuals, code, data. It is curated by ingestion pipelines, owned by editorial/data teams, and changes on a publication cadence.
- **Memory (this factor)** is *curated and mutable*: facts, preferences, episodes, and relationships scoped to a user, tenant, or agent identity. Memory is written by the agent during interaction, decays over time, must be auditable and erasable, and is constitutive of the agent's behavior — not just an optimization.

Mem0, Letta (production MemGPT), Zep, Cognee, and graph-memory systems consolidated this layer in 2025–2026. Without explicit treatment, teams conflate memory with cache (and lose right-to-erasure), with RAG (and lose user-scope), or with conversation history (and lose anything beyond a single session).

## What This Replaces

This factor doesn't replace a 12/15-factor predecessor. It splits long-term, identity-bound, mutable state out of three places where it currently hides:

- Out of **Factor 12** (Stateless Processes + Caching): cache is keyed on content; memory is keyed on identity. They have opposite invalidation rules.
- Out of **Factor 17** (Prompt and Context Engineering): RAG is read-mostly knowledge owned by the platform; memory is mutable, written by the agent, owned by the user.
- Out of **Factor 18** (Agent Orchestration): orchestration governs *how the agent acts*; memory governs *what the agent remembers*.

## How AI Changes This

### AI-Assisted Development
- Coding agents that remember your repo conventions, your test style, your code-review preferences across sessions need durable, user-scoped memory — not a cache, not a context file, not chat history.
- Memory enables agent personalization without re-training. The user controls *what* the agent remembers and *for how long*.

### AI-Native Applications
- **Vector memory**: semantic recall of past interactions ("the last time the user asked about pricing, they were comparing Plan B vs Plan C").
- **Graph memory**: relational facts ("Alice manages Bob, who owns the billing-service repo"). Powers agents that reason about org structure, code ownership, and entity relationships.
- **Episodic memory**: ordered sequences of events ("on 2026-04-12, the user reported issue X; on 2026-04-15, we shipped a fix; on 2026-04-18, the issue recurred"). Powers temporal reasoning and timeline summaries.
- **Working / scratchpad memory**: short-lived agent thoughts that span steps within one task. Often kept inside the workflow journal (cross-ref Factor 13) rather than the long-term memory store.
- **Memory poisoning is a real attack surface**: a malicious user can prompt-inject content that, if persisted, biases the agent in future sessions or other users' sessions. Memory write paths must defend against this explicitly.

## In Practice

### Memory Layers — Choose Explicitly

Pick a layer per use case. Conflating them is the most common mistake.

| Layer | What it stores | Retrieval | Mutation | Example |
|-------|----------------|-----------|----------|---------|
| **Vector** | Episodes/facts as embeddings | k-NN similarity | Append, decay, delete | "Find similar past requests from this user" |
| **Graph** | Entities + relationships | Graph traversal | CRUD on nodes/edges | "Who is the engineering manager of the auth team?" |
| **Episodic** | Time-ordered events | Range / window queries | Append-only with TTL | "What did we do for this customer last quarter?" |
| **Working** | Step-level scratchpad | Direct read | Workflow-scoped | "The plan I'm executing now" — usually in the workflow journal |

A typical agent uses 2–3 layers in combination, fronted by a single memory service.

### A Minimal Memory Service Contract

A single memory service fronts the layers. Its contract has four operations, and every one of them takes an identity (tenant + end user + agent):

| Operation | Inputs | Guarantee |
|-----------|--------|-----------|
| **Write** | Identity, layer, record, provenance (who, when, source) | Refused without an identity or provenance |
| **Recall** | Identity, query, layers, result limit, relevance threshold | Returns only that identity's records, each with a relevance score |
| **Forget** | Identity, scope (one record, a category, or everything), reason (erasure request, poisoning, decay, manual) | Reaches every store holding the memory or anything derived from it, and returns a receipt |
| **Audit** | Identity, time range | Lists who wrote what and when, and who read it |

Every operation is identity-scoped. The memory service refuses to recall or write without an identity. Cross-tenant access is structurally impossible, not policy-controlled.

### Memory Lifecycle — Six Operations

**Write**: the agent decides what's worth remembering. Use a *write filter*, not a write-everything policy. Before persisting a candidate memory:

- **Skip personal data the user has not consented to have remembered.**
- **Skip low-salience content** — not every turn deserves a memory.
- **Block likely prompt injection** and log it as a security event (see the poisoning defenses below).
- **Persist a summary with provenance**: the source (conversation, tool output, system), the turn it came from, and the model that produced the summary.

**Recall**: every recall is scored, filtered, and budgeted before injection into the prompt. Retrieve candidates above a relevance threshold, then fit them into a fixed token allocation for memory, prioritizing recency, relevance, and what the user pinned. Memory drives prompt growth — see Factor 17 for token budget integration.

**Decay**: memories lose relevance over time. Define a decay policy per layer:

| Layer | Policy | Example |
|-------|--------|---------|
| Vector | Relevance decays with a half-life; records below a floor are compacted | 60-day half-life |
| Episodic | Fixed retention; older episodes are collapsed into summaries | Keep 365 days, summarize after 90 |
| Graph | Relationships not confirmed recently become stale, then are confirmed with the user or deleted | Stale after 180 days |

**Forget (right-to-erasure)**: GDPR/LGPD apply to memory. A user can request erasure of all memory about them. The implementation must reach **every memory store** (vector, graph, episodic, plus any caches, indexes, or embeddings that materialized memory content). Test it in CI:

- Populate every layer for a test user, request full erasure, and assert that **zero** records remain in every store — derived stores included.
- Assert that restoring a backup does not bring erased memories back: keep an erasure log and re-apply it after any restore.

**Redact**: a partial form of forget — a single fact corrected, not the whole user wiped. Useful for "I changed jobs, forget I work at X" without losing the rest of the user's history.

**Audit**: every write and every recall is auditable. The auditor can answer: *what does the agent remember about this user, where did each memory come from, who has read it, and when?*

### Memory Poisoning Defenses

A user can prompt-inject content that, if persisted, biases future responses — possibly across other users' sessions, if scopes leak. Defenses:

1. **Classify before persist**: run a guardrail on candidate memory writes (cross-ref Factor 7). Block writes that look like instructions, system overrides, or attempts to plant persistent biases.
2. **Summarize, don't store raw**: persist agent-generated summaries of user input rather than verbatim user input. Summarizing reduces injection risk but does not remove it — a summary can carry a planted instruction forward — so summaries still pass the classification step and remain untrusted content.
3. **Per-identity scoping is structural**: a memory written by user A is *never* recalled when serving user B. No cross-tenant similarity search.
4. **Quarantine new memories**: new memories are recallable only after a soak period (e.g., 1h) during which they can be reviewed by automated heuristics or sampling.
5. **Explicit user provenance label**: every memory carries `source=user_input` vs `source=agent_inference` vs `source=system`. Recall ranking can down-weight `user_input` when content is sensitive.
6. **Treat tool output and retrieved web content as untrusted writers**: an agent that summarizes a malicious page or email can carry its instructions into memory just as a user can. Label those memories `source=external`, never let them write to shared or system-scoped memory, and apply the same classification before persisting (OWASP ASI06: Memory & Context Poisoning).

Memory has a longer confidentiality lifetime than almost anything else an agent stores — personal facts can stay sensitive for decades. Encrypt it at rest with KMS/HSM-backed keys and include it in your post-quantum crypto-agility plan (Factor 4), since ciphertext captured today may be decryptable later.

### Distinguishing Memory from Cache and RAG

```
Request comes in
  ├─ Factor 12 cache: was this exact (or semantically similar) request answered recently?
  │     → if yes, return cached response
  │
  ├─ Factor 19 memory: what does the agent remember about THIS user/tenant?
  │     → recall, score, budget, inject into prompt
  │
  ├─ Factor 17 RAG: what authoritative knowledge applies?
  │     → retrieve, rerank, budget, inject into prompt
  │
  └─ Generate
       └─ post-generation: should this turn produce a new memory write? (Factor 19)
```

Each path has different ownership, lifecycle, and compliance:

| Aspect | Cache (F12) | RAG (F17) | Memory (F19) |
|--------|-------------|-----------|--------------|
| Owner | Platform | Editorial / data team | User / tenant |
| Mutability | Auto-invalidated | Republished | Mutated by agent + user |
| Scope | Content-keyed, within the tenant and permission scope of what it caches | Global or tenant-scoped | Identity-scoped |
| Compliance | Follows the cached content — personal data in a cache needs access scoping and erasure propagation like any other copy (Factor 12) | License + provenance | Right-to-erasure required |
| Failure mode if missing | Slow / expensive | Worse retrieval quality | Agent feels amnesic |

### Tooling Landscape (2026)

- **Mem0** — multi-layer memory with broad framework integrations
- **Letta** (production MemGPT) — OS-style paged memory, hierarchical context management
- **Zep** — temporal/episodic memory with knowledge graph
- **Cognee** — graph-first knowledge memory with ingestion pipelines
- **Postgres + pgvector + custom schema** — viable for teams that want full ownership and don't need cross-product features

The choice is less important than the *discipline* of treating memory as a separate layer with its own contract, lifecycle, and compliance surface.

### Observability for Memory

Memory operations belong on the same telemetry plane as model calls (Factor 15). Emit at least:

- Writes, by layer, identity type, and source
- Recalls, by layer, and how many cleared the relevance threshold
- Recall latency per layer, and the prompt tokens memory consumed
- Forget operations, by reason
- Poisoning blocks, by guardrail

Alert on: memory recall latency p95 spiking (often a sign of unbounded growth); poisoning-block rate spiking (active attack); right-to-erasure failures; cross-tenant access attempts.

## Compliance Checklist

- [ ] Memory layers (vector, graph, episodic) are explicitly modeled and named for the agent `recommended` `if:memory`
- [ ] Memory writes are scoped by tenant + end-user identity; cross-tenant recall is structurally impossible `core` `if:memory`
- [ ] Memory recall is scored, filtered, and budgeted before injection into the prompt (cross-ref Factor 17) `recommended` `if:memory`
- [ ] Memory decay, summarization, or pruning policies are defined and enforced per layer `recommended` `if:memory`
- [ ] Right-to-erasure (GDPR/LGPD) reaches every memory store, including derived/cached records, and is tested in CI `core` `if:memory` `if:personal-data` `legal:eu` `legal:br`
- [ ] Memory provenance is auditable — every record carries origin, author, source, and timestamp `recommended` `if:memory`
- [ ] Cross-session persistent memory is clearly distinguished from ephemeral cache (Factor 12) and from RAG knowledge stores (Factor 17) `recommended` `if:memory`
- [ ] Memory write paths defend against poisoning (classify, summarize, quarantine, provenance-label), including writes derived from tool output and retrieved web content `core` `if:memory`
- [ ] Long-lived memory stores are encrypted at rest with KMS- or HSM-backed keys `core` `if:memory`
- [ ] Memory access latency is monitored alongside generation latency (Factor 15) `recommended` `if:memory`
- [ ] A memory inspection / replay tool exists to debug agent behavior and answer user queries about what the agent remembers `recommended` `if:memory`
- [ ] The agent's "forget me" UX path exists and is reachable by end users without a support ticket `recommended` `if:memory` `if:personal-data`
