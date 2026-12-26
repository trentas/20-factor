# The 20-Factor App

## Cloud-Native Application Development in the AI Era

The original [12-Factor App](https://12factor.net) (Heroku, 2011) and Kevin Hoffman's [Beyond the Twelve-Factor App](https://www.oreilly.com/library/view/beyond-the-twelve-factor/9781492042631/) (2016, 15 factors) defined the principles of cloud-native application development. Those principles were written before the AI revolution.

**The 20-Factor App** reimagines cloud-native application principles for the AI era, covering both **AI-assisted development** (using AI tools to build software) and **AI-native applications** (software that incorporates AI as a core capability).

This methodology extends the original 15 factors to **20 factors organized in 4 tiers**, updating existing principles for the AI era and introducing new factors for evaluation, responsible AI, durable agent runtimes, model management, prompt engineering, agent orchestration, agent memory, and AI economics.

> **Relationship to harness engineering.** "Harness engineering" — the 2026 successor to prompt and context engineering — is the discipline of building the loop, tools, memory, guardrails, and observability that turn a raw model into a reliable agent (*Agent = Model + Harness*). The 20-Factor App supplies the architectural principles a production harness must satisfy: where harness engineering asks *how* to assemble the agent loop, these factors define *which properties* it must have — bounded autonomy (F18), prompt & context engineering (F17), durable runtime (F13), memory (F19), evaluation gates (F6), guardrails (F7), and cost-aware observability (F15, F20). See [Factor 18](_projects/18-agent-orchestration-bounded-autonomy.md) for the full mapping.

---

## The 20 Factors

```
┌──────────────────────────────────────────────────────────────────────────────────┐
│                            TIER 4: INTELLIGENCE                                  │
│                                                                                  │
│  16 Model Lifecycle   17 Prompt & Context  18 Agent Orch. &   19 Agent Memory    │
│     Management           Engineering          Bounded Autonomy   Architecture    │
│                                                                                  │
│  20 AI Economics &                                                               │
│     Cost Arch.                                                                   │
├──────────────────────────────────────────────────────────────────────────────────┤
│                             TIER 3: OPERATION                                    │
│                                                                                  │
│   9 Disposability &  10 Intelligent       11 Environment     12 Stateless Proc.  │
│     Graceful Lifecycle   Backing Services    Parity             + Smart Cache    │
│                                                                                  │
│  13 Durable Agent     14 Adaptive          15 Full-Spectrum                      │
│     Runtime              Concurrency          Observability                      │
├──────────────────────────────────────────────────────────────────────────────────┤
│                            TIER 2: CONSTRUCTION                                  │
│                                                                                  │
│   5 Immutable Build    6 Evaluation-Driven  7 Responsible     8 Identity, Access │
│     Pipeline             Development          AI by Design      & Trust          │
├──────────────────────────────────────────────────────────────────────────────────┤
│                             TIER 1: FOUNDATION                                   │
│                                                                                  │
│   1 Declarative        2 Contract-First     3 Dependency      4 Configuration,   │
│     Codebase             Interfaces           Management        Credentials &    │
│                                                                 Context          │
└──────────────────────────────────────────────────────────────────────────────────┘
```

---

### Tier 1: FOUNDATION

The bedrock principles — how code, interfaces, dependencies, and configuration are organized.

| # | Factor | Summary | Origin |
|---|--------|---------|--------|
| 1 | [**Declarative Codebase**](_projects/01-declarative-codebase.md) | Every artifact — code, infrastructure, prompts — lives in version control as a declarative specification | Updated from original #1 |
| 2 | [**Contract-First Interfaces**](_projects/02-contract-first-interfaces.md) | Define interfaces before implementation — for APIs, events, and agent tool schemas | Updated from 15-Factor #2 |
| 3 | [**Dependency Management**](_projects/03-dependency-management.md) | Explicitly declare and isolate all dependencies, including AI SDKs and model weights | Updated from original #2 |
| 4 | [**Configuration, Credentials, and Context**](_projects/04-configuration-credentials-context.md) | Store config in the environment, credentials in secrets management, AI context in versioned files | Updated from 15-Factor #5 |

### Tier 2: CONSTRUCTION

How software is built, tested, and secured for deployment.

| # | Factor | Summary | Origin |
|---|--------|---------|--------|
| 5 | [**Immutable Build Pipeline**](_projects/05-immutable-build-pipeline.md) | Build once, deploy everywhere — with prompt compilation, model pinning, and eval gates | Updated from original #5 |
| 6 | [**Evaluation-Driven Development**](_projects/06-evaluation-driven-development.md) | Use evaluations, statistical quality gates, and LLM-as-judge for non-deterministic systems | **New** |
| 7 | [**Responsible AI by Design**](_projects/07-responsible-ai-by-design.md) | Build safety, fairness, and accountability into the architecture from the start | **New** |
| 8 | [**Identity, Access, and Trust**](_projects/08-identity-access-trust.md) | Every actor — human, service, and AI agent — has verifiable identity and scoped permissions | Updated from 15-Factor #15 |

### Tier 3: OPERATION

How applications run, scale, and are monitored in production.

| # | Factor | Summary | Origin |
|---|--------|---------|--------|
| 9 | [**Disposability and Graceful Lifecycle**](_projects/09-disposability-graceful-lifecycle.md) | Fast startup, graceful shutdown — with GPU release and LLM request draining | Updated from original #9 |
| 10 | [**Intelligent Backing Services**](_projects/10-intelligent-backing-services.md) | Treat LLM providers, vector DBs, and embedding services as attached resources | Updated from original #4 |
| 11 | [**Environment Parity**](_projects/11-environment-parity.md) | Keep dev, staging, and production similar — including model behavior and data representativeness | Updated from original #10 |
| 12 | [**Stateless Processes with Intelligent Caching**](_projects/12-stateless-processes-intelligent-caching.md) | Stateless workers with semantic, embedding, and provider prompt caching for AI operations | Updated from original #6 |
| 13 | [**Durable Agent Runtime**](_projects/13-durable-agent-runtime.md) | Persist long-running agent execution state with journaling, idempotent tool calls, and durable human-in-the-loop interrupts | **New** |
| 14 | [**Adaptive Concurrency**](_projects/14-adaptive-concurrency.md) | Scale independently across CPU, GPU, rate limits, and cost budgets | Updated from original #8 |
| 15 | [**Full-Spectrum Observability**](_projects/15-full-spectrum-observability.md) | Logs, traces, and metrics — plus token economics, quality scores, and safety monitoring | Merged from original #11 + 15-Factor #14 |

### Tier 4: INTELLIGENCE

Factors unique to AI-native applications — managing the AI-specific capabilities.

| # | Factor | Summary | Origin |
|---|--------|---------|--------|
| 16 | [**Model Lifecycle Management**](_projects/16-model-lifecycle-management.md) | Model registry, version pinning, A/B testing, deprecation planning, fine-tuning pipelines | **New** |
| 17 | [**Prompt and Context Engineering**](_projects/17-prompt-context-engineering.md) | Prompt versioning, context window management, RAG pipeline design, token budgeting | **New** |
| 18 | [**Agent Orchestration and Bounded Autonomy**](_projects/18-agent-orchestration-bounded-autonomy.md) | Agent architecture, tool permissions, execution budgets, human-in-the-loop gates | **New** |
| 19 | [**Agent Memory Architecture**](_projects/19-agent-memory-architecture.md) | Vector, graph, and episodic memory layers with identity-bound lifecycle, decay, and right-to-erasure | **New** |
| 20 | [**AI Economics and Cost Architecture**](_projects/20-ai-economics-cost-architecture.md) | Per-token cost modeling, model routing, semantic caching ROI, budget circuit breakers | **New** |

---

## What Changed from the Original 15 Factors

See [MAPPING.md](MAPPING.md) for a detailed mapping of every original factor to the new methodology, including rationale for updates, merges, and retirements.

**Summary of changes:**
- **10 factors updated** for the AI era (new concerns layered on top of original principles)
- **2 factors merged** (Logs + Telemetry → Full-Spectrum Observability)
- **2 factors retired** (Port Binding, Admin Processes — now table-stakes)
- **8 new factors** introduced (Evaluation-Driven Development, Responsible AI, Durable Agent Runtime, Model Lifecycle, Prompt Engineering, Agent Orchestration, Agent Memory, AI Economics)

---

## Self-Assessment

Use the interactive **[Self-Assessment Tool](assessment.html)** to check your applications against all 20 factors (330+ checklist items). Features:

- **Radar chart** updates in real time as you check off compliance items
- **Scope** — say once what the application has (AI models, agents, MCP, retrieval, personal data, EU market, and so on); items that depend on what it doesn't have are left out
- **Levels** — every item is `core`, `recommended`, or `optional`. Core coverage is reported on its own, and optional items never count for or against a score
- **Declared coverage** per factor — the share of applicable core and recommended items you checked. It is a self-assessment, not a measured maturity level
- **N/A support** — items marked not applicable are left out, and a factor with nothing applicable has no score and stays out of the totals
- **Answers tied to item wording** — when an item is reworded, its answer is kept but marked for review until you confirm it; an answer whose item was removed is kept and exported, but never moved onto another item
- **Multiple profiles** — assess each application independently
- **Export/Import JSON** — save and share assessments per application
- **Compare mode** — overlay multiple application radars side by side

---

## How to Use This Methodology

**Reading a checklist.** Every item ends with tags: its level, the condition under which it applies, and whether it is a legal obligation.

| Tag | Meaning |
|-----|---------|
| `core` | A rule of the methodology. An application it applies to has a gap until it is met. |
| `recommended` | The default practice. Skip it only for a reason you can state. |
| `optional` | Worth doing where the situation calls for it. Never a gap, and left out of coverage. |
| `if:agents`, `if:rag`, `if:eu`, … | The item applies only to applications with that characteristic. The full list is in [`_data/checklist_tags.yml`](_data/checklist_tags.yml). |
| `legal:eu`, `legal:br` | A legal obligation in that jurisdiction. The item names the law and article. |

**For teams building traditional cloud-native apps**: Tiers 1-3 (Factors 1-15) hold the general engineering practices. Their AI-specific items carry an `if:ai` condition or a narrower one, so they drop out until you add AI capabilities; Tier 4 becomes relevant at the same point. If the team builds with AI coding assistants, the `if:ai-dev` items apply even when the product itself uses no AI.

**For teams building AI-native applications**: All 20 factors apply. Start with the Foundation tier and with the `core` items of each factor, then build upward.

**For disposable and short-lived applications** (internal tools, prototypes, and one-off apps generated largely by AI): scale rigor with lifetime and blast radius, not with how the code was written. A minimum applies regardless — the `core` items on version control (F1), credentials (F4), and identity and permissions for anything the app or its agents can touch (F8), plus the data-protection items of F7 when real personal data is involved. The remaining `core` items become mandatory as soon as the app outlives its first purpose, gains users beyond its author, or handles production data.

**For each factor**, the document covers:
- **Motivation**: Why this factor exists
- **What This Replaces**: Mapping to original factors
- **How AI Changes This**: What's new in the AI era
- **In Practice**: Concrete guidance and code examples
- **Compliance Checklist**: Actionable items to verify compliance, each tagged with its level and the condition under which it applies

---

## Guiding Principles

1. **Extend, don't discard.** The original 12/15 factors were right. This methodology builds on them rather than replacing them.

2. **AI is a tool AND a component.** The methodology addresses both using AI to *build* software and building software that *contains* AI.

3. **Architectural enforcement over prompt instructions.** When controlling AI behavior, code-level enforcement beats asking the model nicely. Guardrails, permissions, and budgets are enforced architecturally.

4. **Non-determinism is the default.** AI outputs are probabilistic. Testing, monitoring, and quality management must account for distributions, not just single values.

5. **Cost is a first-class concern.** Unlike traditional compute, AI costs scale with usage at the token level. Cost architecture is as important as system architecture.

6. **Humans remain in the loop.** AI agents can take autonomous action, but the architecture must define clear boundaries, escalation paths, and human oversight mechanisms.

7. **Agent state is durable, not stateless.** Workers stay stateless, but agent execution state — multi-step plans, tool-call journals, human approvals — is persisted and resumable. Long-running agents are workflows, not request handlers.

---

## Contributing

This is a living methodology. As AI capabilities, tooling, and best practices evolve, so should these factors. Contributions, challenges, and real-world case studies are welcome.

---

## License

This work is licensed under [Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0)](https://creativecommons.org/licenses/by-sa/4.0/).
