---
layout: page
importance: 20
category: "Tier 4: Intelligence"
title: "20. AI Economics and Cost Architecture"
nav_order: 5
description: "Per-token cost modeling, model routing, semantic caching ROI, budget circuit breakers."
---

# Factor 20: AI Economics and Cost Architecture

> Treat AI cost as a first-class architectural concern — with per-token cost modeling, intelligent model routing, semantic caching ROI, budget circuit breakers, and cost attribution.

## Motivation

Traditional cloud applications have relatively predictable cost profiles. You provision resources (compute, storage, bandwidth) and pay whether they're used or not. Costs are infrastructure-driven and scale with provisioned capacity. Optimization means right-sizing resources and reducing waste.

AI applications introduce usage-based costs that scale with *demand*, not capacity. Every LLM call costs money — measured in tokens consumed. A single user request that triggers a complex agent workflow can cost dollars, not fractions of a cent. Costs vary by orders of magnitude across model tiers (frontier vs. lightweight models), by task complexity (a simple classification vs. a multi-step research task), and by caching effectiveness. Without cost architecture, AI features can silently become the dominant line item in your cloud bill — or worse, a runaway cost incident can drain budgets in hours.

## What This Replaces

**New — no direct predecessor.** The original 12/15-factor methodology assumed infrastructure-based cost models where scaling and cost were managed through resource provisioning. The per-token, per-request cost model of AI services is fundamentally different.

## How AI Changes This

This factor *is* the AI change. It addresses:

- **Per-token cost modeling**: Understanding and predicting costs at the token level across different models and providers.
- **Model routing for cost optimization**: Sending simple requests to cheap models and complex requests to expensive ones.
- **Semantic caching ROI**: Measuring the cost savings from caching strategies.
- **Budget circuit breakers**: Hard limits that prevent runaway costs.
- **Cost attribution**: Allocating AI costs to features, teams, users, and tenants.

## In Practice

### Cost Model

A cost model makes the drivers of spend explicit for every feature — before launch, and kept current afterward:

| Driver | What to record | Why it matters |
|--------|----------------|----------------|
| Volume | Requests or tasks per month, and their growth | Usage-based cost scales with demand, not capacity |
| Tokens per call | Uncached input, cache writes and reads, output — including thinking tokens, which are billed as output | Output and thinking tokens usually dominate on reasoning routes |
| Calls per task | Model calls per completed task, including retries, judges, routers, and fallbacks | Agent loops multiply every per-call cost |
| Cache hit ratio | Share of input served from the provider's prompt cache | Cache reads cost a fraction of uncached input |
| Model and effort | Pinned model version and effort level per route | Price differs by tier; effort drives thinking-token spend (Factor 17) |
| Success rate | Share of tasks that complete acceptably | Failed attempts are paid for too |
| Multimodal inputs | Image resolution; audio duration, often cheaper transcribed first (Factor 17) | Non-text inputs are priced differently from text |

For agentic features, the unit is the **completed task**:

```
cost per completed task =
    ( Σ over every billable call in the period:
          uncached input × input price
        + cache writes × write price  +  cache reads × read price
        + output, including thinking × output price
      + paid tool calls )
    ÷ tasks completed successfully
  + human review and rework per completed task
```

"Every billable call" includes retries, routers and classifiers, LLM judges, fallbacks, and responses that were discarded; the cost of failed tasks lands on the ones that succeeded.

**Keep prices out of code and prose.** Prices, model names, and discounts change faster than architecture. Keep them in one dated, sourced price table that the cost model and the gateway read, and re-check it whenever a pinned model changes (Factor 16). This page deliberately lists none.

Two things follow from how models are priced. First, the spread between tiers is wide — input prices between a provider's smallest and mid tiers commonly differ by an order of magnitude or more — so pushing high-volume, low-complexity traffic down to the smaller tier is still the largest single lever. Second, the expensive unit is no longer the request but the **task**: an agent loop that re-reads a growing context on every step costs orders of magnitude more than any single call, and its cost is dominated by loop length, cache hit ratio, and reasoning effort. Model it per completed task, and budget it per task (see Budget Circuit Breakers below and Factor 18's execution budgets).

### Intelligent Model Routing

Route each request to the cheapest configuration that meets the quality bar for its task class:

| Task class | Examples | Starting configuration |
|------------|----------|------------------------|
| Simple | Classification, yes/no questions, format conversion | Smallest tier, low effort |
| Moderate | Summarization, Q&A with context | Mid tier, low effort |
| Complex | Multi-step reasoning, code generation | Mid tier at high effort, or the most capable tier |
| Research | Multi-step analysis, research synthesis, complex planning | Most capable tier, high effort; max only where evals show a gain |

- **Pick each class's configuration with evals, not intuition** (Factor 6), and repeat the comparison when models change (Factor 16).
- **Count the router.** Whatever assigns the class — a rule set or a classifier model — has its own cost, latency, and error rate. Misrouted complex requests show up as quality regressions, not as savings.
- **A cascade pays for every rung.** "Try the cheap model, escalate if a quality check fails" pays for the cheap attempt, the quality check, and the escalated call.

Before building a multi-model cascade, measure the simpler alternative: the more capable model at a *lower* reasoning effort. On current models, lower effort often matches the previous generation at high effort, and a cascade has a hidden cost — provider prompt caches are scoped per model, so every escalation re-pays the full uncached prompt. Judge both options on cost per *completed* task, not cost per request: a cheaper request that needs retries or extra turns is not cheaper.

### Budget Circuit Breakers

A budget breaker must hold under concurrency and must see every dollar. Reading current usage and approving in a separate step is a race: two concurrent requests both see $40 left, and both spend $30. Enforce budgets as **reserve → dispatch → reconcile**:

| Step | What happens | Invariant |
|------|--------------|-----------|
| Reserve | Before dispatch, atomically add the estimated cost to every budget the request falls under — request, user, tenant, global — or reject it | All levels reserve or none do; concurrent requests cannot approve the same remaining balance |
| Dispatch | The call runs while its reservation counts against those budgets | In-flight spend is visible to every other request |
| Reconcile | Replace the reservation with the actual cost from the response's usage data and release the remainder | Reported usage, not the estimate, is what accumulates |

Rules around the cycle:

- **Count every attempt.** Retries, responses discarded by guardrails or cascades, LLM judges, routers and classifiers, fallbacks, and paid tool calls all reserve and reconcile against the same budgets. A breaker that only sees successful final answers under-counts; Factor 18 applies the same rule to agent execution budgets.
- **Expire reservations deliberately.** A reservation whose call never reports back (crash, timeout) must not hold budget forever — but it must not be released while the provider may still bill for the call. Treat the outcome as unknown and keep it counted until the provider's usage or billing data settles it.
- **Choose the failure policy per route.** If the budget store is unavailable, either fail closed (reject; safe for cost) or fail open under a small local cap (available; bounded overspend). Decide in advance rather than letting an exception handler decide.
- **Know what the limit guarantees.** A limit enforced on estimates and reconciled afterward bounds spend only approximately: estimate error and calls already in flight can overshoot it. Size that margin (roughly, calls in flight × the largest per-call cost), present the limit as a guardrail rather than an exact invoice ceiling, and use provider-side spend limits, where offered, as a backstop.

### Budget Configuration

Define a budget at every level that has an owner, each with its own windows:

| Level | Typical windows | Purpose |
|-------|-----------------|---------|
| Per request | One call or one task | Stops a single pathological request (a runaway loop, a huge input) |
| Per user | Hourly, daily | Contains abuse and runaway clients |
| Per tenant | Daily, monthly | Enforces contracts and plans |
| Global | Hourly, daily, monthly | Caps total exposure |

Escalate as a budget fills, with critical traffic defined in advance:

| Budget used | Action |
|-------------|--------|
| 50% | Notify the owning team |
| 80% | Notify the team and management |
| 95% | Throttle non-critical traffic |
| 100% | Block non-critical traffic |

Also alert on individual requests whose cost crosses a lower threshold, even when they stay under the per-request limit — they are early signs of prompt bloat or loops.

### Cost Attribution

Every billable call — retries, judges, and fallbacks included — emits one cost record with these dimensions:

| Dimension | Example | Used for |
|-----------|---------|----------|
| Feature | `document_summary` | Cost by feature, unit economics |
| Team | `product` | Showback and chargeback |
| Tenant and user | Tenant and user IDs | Per-customer cost, abuse detection |
| Model, version, provider, effort | Pinned identifiers | Cost by model, routing decisions |
| Token breakdown | Input, cache reads and writes, output, thinking | Cache savings, thinking-token ratio |
| Task or trace ID, attempt type | Primary, retry, judge, fallback | Rolling calls up to cost per completed task (Factor 15) |

Keep high-cardinality dimensions such as user ID on the cost records themselves (events or logs), not on metric labels, so the metrics backend stays within its cardinality limits (Factor 15).

### Caching ROI Measurement

Judge caching by its net effect per route, not by hit rate alone:

- **Savings**: for each hit, what the request would have cost uncached — estimated from comparable misses on the same route, not from a global average. For provider prompt caching, compute it directly from usage data: cached tokens × (input price − cache-read price), minus any write premium.
- **Costs**: the cache infrastructure, plus the lookup paid on *every* request, hit or miss (embedding the query, searching the index).
- **Quality**: the false-hit rate — cached answers that a fresh call would have answered differently or better — measured by sampling hits against fresh responses in the eval suite (Factor 6).
- **Report all three together.** Savings that rise with the false-hit rate are a quality regression, not a win.

### Cost Optimization Strategies

| Strategy | Where the saving comes from | Complexity | Trade-off |
|----------|-----------------------------|------------|-----------|
| **Model routing** (cheap model for simple tasks) | The share of traffic a cheaper model serves at the same eval score | Medium | Slightly lower quality on edge cases |
| **Semantic caching** | The hit rate on routes where callers repeat questions over the same context | Medium | Stale or wrongly matched responses |
| **Prompt optimization** (shorter prompts) | Fewer input tokens per call | Low | May reduce quality |
| **Batch processing** (batch API discounts) | The provider's discount for asynchronous work | Low | Results arrive hours later |
| **Provider prompt caching** | Discounted cached input on a stable prefix | Low | Requires stable prompt prefixes, a minimum prefix length, and traffic inside the cache lifetime |
| **Output length control** (max_tokens) | Fewer output tokens | Low | May truncate useful content |
| **Reasoning-effort tuning** (lower effort level) | Fewer thinking tokens | Low | May reduce quality on complex tasks |
| **Fine-tuning** (smaller fine-tuned model) | A smaller model reaching the needed quality on a narrow task | High | Training cost, maintenance burden |
| **Model distillation** (large model → small specialist) | A small specialist replacing a large model | High | Distillation cost, narrow task scope |
| **Provider negotiation** (volume discounts) | Committed-spend discounts | Low | Vendor lock-in |

How much each one saves depends on your traffic mix and your provider's current prices. Measure it per route on your own usage data, and judge it on cost per completed task (see Cost Model), instead of planning on a typical percentage.

### AI Gateway as the Cost Control Plane

Cost, routing, caching, and observability are cross-cutting concerns that don't belong scattered across application code. The rule, shared with Factor 10: **production model traffic passes through one enforced control point** — an AI gateway or a shared client library — that applies cost limits, identity, routing, and telemetry. A separate gateway service is the default when several applications or teams share providers; a single application can enforce the same controls in-process. Ad hoc SDK calls scattered through the code are for prototypes only.

Gateway options include **LiteLLM**, **Portkey**, **Kong AI Gateway**, **Cloudflare AI Gateway**, **TrueFoundry**, and hyperscaler-native gateways. Whether gateway or shared library, built or bought, the control point centralizes:

- **Multi-provider routing**: a single API surface for OpenAI, Anthropic, Google, Bedrock, Azure, self-hosted, and others — with per-route policies
- **Semantic and prompt caching**: a unified cache layer across providers (cross-ref Factor 12)
- **Budget circuit breakers**: per-tenant, per-feature, per-user (cross-ref this factor)
- **Rate-limit shaping**: client-side rate limiting normalized across providers (cross-ref Factor 14)
- **Guardrails**: input/output filtering before the model and before the user (cross-ref Factor 7)
- **Audit and observability**: every call logged with the same correlation IDs as application traces (cross-ref Factor 15)

Policies are declared per route, not in application code. Each route states its pinned model and effort level, its cache policy, its budgets and what happens on a breach (block, or fall back), its input and output guardrails, and its fallback chain. Every model in a fallback chain is pinned and has passed the route's evals (Factor 6, Factor 14); a fallback to a model — or another provider's model — that was never evaluated is a silent quality change.

### Mandatory Model-Pinning per Job

Every scheduled job, every production route, every batch process **must explicitly declare which model it uses**. Implicit "use the latest" or relying on provider aliases is a recipe for silent cost and quality drift. Pin an *immutable* identifier — and know which kind your provider issues: some IDs are dated snapshots, some undated IDs are themselves immutable, and some names are floating aliases (see Factor 16).

The pattern: a release manifest entry per job, versioned with the release (Factor 5), and a control point that refuses to dispatch any request that doesn't match it. Each entry declares:

- **Model and immutable version**, plus the effort level
- **Maximum cost per run**, enforced as a budget (see Budget Circuit Breakers)
- **Expected output size** (for example, p99 output tokens), so drift is detectable
- **Fallback policy**: an explicit, evaluated fallback chain — or *fail loudly*, so a cost-sensitive job never silently falls back to a more expensive model

### Reserved Capacity and Provisioned Throughput

For predictable, high-volume workloads, **reserved/provisioned throughput** can cost less than on-demand pricing — when utilization is high enough. Available shapes include:

- **AWS Bedrock Provisioned Throughput** — model units reserved per hour
- **Azure OpenAI PTUs** (Provisioned Throughput Units) — sustained TPM commitments
- **Anthropic, OpenAI, Google enterprise contracts** — committed-spend discounts and dedicated capacity
- **Self-hosted reserved GPU** (managed K8s with Spot fallback for cost-tolerant traffic)

Architectural pattern: **base load on provisioned, spikes on on-demand**. Forecast your steady-state TPM, reserve the part of it you use consistently, and let elastic on-demand absorb the peak. A reservation pays only above a break-even utilization: compute it from the provider's current prices, and re-evaluate the reservation level monthly.

### Carbon as a Cost Dimension

Cost has two units: dollars and gCO₂e. Where a customer contract, a procurement process, or your own targets ask for carbon reporting, the architectural treatment is symmetric to dollar cost:

- Track per-request `g_co2e` alongside `usd` (cross-ref Factor 15)
- Set per-tenant or per-feature carbon budgets where customer contracts require
- Region routing as a knob: route batch workloads to low-carbon-grid regions when latency permits (cross-ref Factor 14)
- Report energy and carbon in the same dashboards as dollars

This isn't replacing dollar cost as a concern — it's adding a parallel one. Modeling both prevents teams from being surprised when a procurement RFP asks for carbon disclosure.

### Model Liability

AI incidents carry financial and legal exposure. Reporting them — the regulatory clocks, the Article 73 rules, and the AI incident log — is covered in Factor 7 (Incident Response). What belongs here is who pays:

**Model insurance**: insurers offer cover for financial loss from AI-related incidents — hallucinations causing contract errors, classification errors in insurance or lending decisions, IP infringement claims. Review coverage options annually as model capabilities and legal precedents evolve.

**Vendor liability clauses**: AI vendor MSAs include explicit liability caps, indemnification for model behavior, and IP indemnification for training data. Review these annually and ensure your use case falls within the covered scope. Document the vendor's liability obligations alongside the model entry in the registry (Factor 16).

A claim, like a regulatory report, depends on evidence: the AI incident log (Factor 7) holds the model version, inference parameters, and sanitized inputs and outputs, and is retained for as long as your contracts and regulators require.

### Agent-Initiated Spend

Tokens are no longer the only money an AI system moves. Agents that can buy — through agentic-commerce and agent-payment protocols (AP2, ACP, UCP, x402; see Factor 8) — open a second spend channel that token budgets don't see. Treat it with the same architecture as token cost, but stricter:

- **Separate ledgers**: token spend and agent-initiated purchases are attributed separately (a $0.40 agent run that books a $90 ticket is a $90.40 event, with very different owners)
- **Hard per-mandate caps**: every purchase authority carries an amount ceiling, merchant/category scope, and expiry — enforced by the payment layer, not by the prompt
- **Circuit breakers on money movement**: velocity limits per user, per agent, and per merchant, with a human gate above a threshold (cross-ref Factor 18)
- **Reconciliation**: every agent purchase is reconciled against the mandate that authorized it, the trace that produced it (Factor 15), and the user who granted it

### Coding-Agent Spend

AI-assisted development is a model workload with its own bill, and often the one nobody budgeted: seat licenses plus metered usage, spread across developers' machines and CI.

- **Attribute it**: spend per team, and per developer or pipeline, from the provider's usage data or from the gateway that development traffic passes through (Factor 15).
- **Budget it**: per-team budgets with alerts, and a ceiling per session and per CI run — an agent stuck in a loop overnight is the development version of a runaway production agent.
- **Judge it on outcomes**: compare spend with merged changes, review cycle time, and defect rates (Factor 1), not with tokens consumed.
- **Keep it apart from production**: separate keys and quotas, so a burst of development work never spends production's budget or rate limit (Factor 14).

### FinOps Maturity for AI

The 2026 State of FinOps shows real-time AI cost visibility as the top tooling request. The ladder below is this project's practical checklist for AI spend — not the FinOps Foundation's model, which assesses maturity per capability (Crawl, Walk, Run):

- **Visibility**: cost is visible per feature/tenant on a daily/weekly cadence
- **Attribution**: each team and product sees the spend it causes, through showback or chargeback. Which of the two fits is an organizational decision, not a maturity level
- **Budgets**: per-team and per-product budgets with the enforcement described above
- **Optimization**: routing, caching, and reservation decisions are made on cost data, not gut feel
- **Forecasting**: cost is a forecasted line item in product business cases; new features carry a $/unit-economics model before launch

Optimization is the practical bar to reach before the next major product expansion.

### Cost Dashboards

Essential views:
- **Cost by feature**: Which AI features cost the most?
- **Cost by model**: Where is spend concentrated?
- **Cost by tenant**: Which tenants drive the most cost?
- **Cost trend**: Is spending growing faster than usage?
- **Cache savings**: How much is caching saving?
- **Budget utilization**: How close are we to budget limits?
- **Cost per interaction**: What does each user interaction cost on average?
- **Thinking token ratio**: How many thinking tokens are consumed per output token? Are reasoning models being used for tasks that don't benefit?

## Compliance Checklist

- [ ] A cost model documents expected per-request and per-feature costs `core` `if:ai`
- [ ] Model routing directs requests to the most cost-effective model that meets quality needs `recommended` `if:ai`
- [ ] Budget circuit breakers enforce per-request, per-user, per-tenant, and global spending limits `core` `if:ai`
- [ ] Cost is attributed to features, teams, users, and tenants for accountability `core` `if:ai`
- [ ] Cost alerts fire at configurable thresholds before budgets are exhausted `recommended` `if:ai`
- [ ] Prompt and output token budgets are configured to prevent waste `recommended` `if:ai`
- [ ] Cost optimization strategies (routing, caching, batching) are actively used `optional` `if:ai`
- [ ] AI cost is a line item in capacity planning and business case analysis `recommended` `if:ai`
- [ ] All production model traffic passes through one enforced control point — an AI gateway or a shared client library — that applies cost limits, identity, routing, and telemetry `core` `if:ai`
- [ ] Reserved or provisioned capacity is used where measured steady-state utilization justifies it, and the reservation level is reviewed on a cadence `optional` `if:ai`
- [ ] Fallback chains are explicitly defined per route, including a "fail loudly" option for cost-sensitive jobs `recommended` `if:ai`
- [ ] Before major product expansion involving new AI features, AI spend is attributed to the teams and products that cause it (showback or chargeback, as fits the organization) and cost decisions are made on that data `recommended` `if:ai`
- [ ] Vendor MSA liability terms (caps, indemnification, IP coverage) are reviewed annually and documented alongside model registry entries `recommended` `if:ai`
- [ ] Features are costed per completed task — every billable call, including retries and failed attempts, plus human review, divided by tasks completed successfully (see Cost Model) — not only per request `recommended` `if:ai`
- [ ] Agent-initiated purchases are capped per mandate, rate-limited, attributed separately from token spend, and reconciled against the authorizing mandate `core` `if:payments`
- [ ] Budgets are enforced by reserving before dispatch and reconciling after, and every billable call counts against them, including retries, sub-agents, judges, and failed attempts `core` `if:ai`
- [ ] Coding-agent spend is attributed per team and per developer or pipeline, with budgets and alerts `recommended` `if:ai-dev`
