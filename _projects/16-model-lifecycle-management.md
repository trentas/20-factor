---
layout: page
importance: 16
category: "Tier 4: Intelligence"
title: "16. Model Lifecycle Management"
nav_order: 1
description: "Model registry, version pinning, A/B testing, deprecation planning, fine-tuning pipelines."
---

# Factor 16: Model Lifecycle Management

> Manage models as versioned, tested, and deployable artifacts with their own lifecycle — from selection through fine-tuning, deployment, monitoring, and deprecation.

## Motivation

In traditional software, the application binary is the primary artifact. You build it, test it, deploy it, and monitor it. AI applications have a second primary artifact: the model. Whether you use a hosted model (API-based) or a self-hosted model, it has a lifecycle that must be managed with the same rigor as application code.

Models get updated by providers (sometimes without notice), new models emerge that may be cheaper or more capable, fine-tuned models need retraining as data evolves, and deprecated models need migration plans. Without explicit model lifecycle management, organizations discover model changes through production incidents — a summarization feature degrades because the provider silently updated the model, or a classification pipeline breaks because a deprecated model was removed.

## What This Replaces

**New — no direct predecessor.** The original 12/15-factor methodology assumed that application behavior was determined entirely by code. Models introduce a new axis of change that requires its own lifecycle management.

## How AI Changes This

This factor *is* the AI change. It exists because:

- **Models are a separate axis of change**: Code can stay constant while model behavior changes (provider updates), or models can stay constant while code changes.
- **Model selection is an ongoing decision**: New models emerge regularly. The model chosen at project start may not be the right choice six months later.
- **Fine-tuned models are custom artifacts**: If you fine-tune, the resulting model is your artifact to version, test, deploy, and maintain.
- **Deprecation is real**: Providers deprecate models on schedules. If you don't have a migration plan, you'll scramble when a deprecation notice arrives.

## In Practice

### Model Registry

Maintain a registry of every model the application uses — a versioned file in the repository (for example, `model-registry.yaml`), reviewed like code (Factor 1). Each entry records:

| Field | Why it matters |
|-------|----------------|
| Provider and model ID | What is actually called |
| ID semantics | Whether the ID is an immutable snapshot, a dated snapshot, or a floating alias (see below) |
| Pinned API version | Request shapes change with API versions, not only with models |
| Purpose and owner | Which feature depends on it, and who decides when it changes |
| Status | Active, evaluating, or deprecated |
| Eval results | Scores from the eval-suite version that justified adoption, plus cost per completed task (Factor 6, Factor 20) |
| Deprecation date | The provider's announced retirement, if any |
| Fine-tuned models | Base model, training data version, training date, retrain trigger |
| Embedding models | Vector dimension, and what re-embedding the corpus would cost if the model changed |

### Model Selection Framework

Evaluate a candidate against the current model as a controlled comparison, not a leaderboard lookup:

- **Same suite, same version.** Run the identical eval-suite version against both models (Factor 6), on cases stratified by use case.
- **Compare the trade-offs that matter.** Quality per stratum, cost per completed task, latency (p50 and p95), refusal rate, and failure modes — not a single average score.
- **Include the request shape.** Parameters the candidate rejects, or defaults it changes, are part of the migration cost (see "Pin the request surface" below).
- **Record the decision.** The comparison and the recommendation go into the registry entry, so the next review starts from evidence.

### Version Pinning Strategy

| Level | Identifier | Behavior can change when | Use |
|-------|------------|--------------------------|-----|
| **Strict** | Immutable model ID | Only when you change the ID | Production, with eval-gated upgrades |
| **Alias** | Provider alias that tracks the newest snapshot | The provider moves the alias — no deploy on your side | Development and prototypes |
| **Tier** | "Any model of this class" | A new model generation arrives | Only behind eval gates that run on every change |

Recommended: strict pinning in production, with eval-gated upgrades.

**Know what kind of identifier you hold.** "Pinned" means different things at different providers, and sometimes across generations at the same provider. Some IDs are dated snapshots with an undated alias that moves (Anthropic's `claude-sonnet-4-5-20250929` behind the `claude-sonnet-4-5` alias); some current IDs carry no date yet are themselves immutable (`claude-sonnet-5-5`); and some names float by design (`-latest`-style aliases, or a hyperscaler deployment set to auto-update). Read the provider's model-ID semantics before deciding what counts as pinned, and record it in the registry's ID-semantics field.

**Pin the request surface, not just the model.** Newer models can remove parameters or change defaults: sampling parameters rejected on reasoning models, forced tool choice or assistant prefill no longer accepted, a different default reasoning effort. A model upgrade is a code change whenever the request shape must change — run it through the same eval gate and release process (Factor 5, Factor 6), and set every behavior-relevant parameter explicitly instead of inheriting a default that the next model may change.

### A/B Testing Models

Route a fixed share of traffic to the candidate and compare it with the control on the same metrics. Assignment must be stable: Python's `hash()` of a string is salted per process, so replicas — and every restart — would put the same user in different arms. Derive the bucket from a cryptographic digest of the experiment ID and the unit ID:

```python
# WRONG — str hashes are salted per process: replicas disagree on the arm
bucket = hash(user_id) % 100

# RIGHT — stable across processes and restarts; the experiment ID keeps experiments independent
digest = hashlib.sha256(f"{experiment_id}:{user_id}".encode()).digest()
bucket = int.from_bytes(digest[:8], "big") % 100
```

- **Randomize and analyze on the same unit.** Assign per user (or per tenant) for a consistent experience, and analyze per user too — requests from the same user are not independent samples.
- **Fix promotion and abort criteria before starting**: the primary metric and the minimum effect worth shipping; guardrail metrics (safety, cost per completed task, p95 latency, refusal rate) with abort thresholds; and the sample size or duration. Stop early only under a rule decided up front.
- **Tag every trace with its arm** (Factor 15), so quality, cost, and latency differences can be attributed.

Further reading: Python, [`object.__hash__` and hash randomization](https://docs.python.org/3/reference/datamodel.html#object.__hash__).

### Deprecation Planning

Every model in the registry has a deprecation plan before a provider forces one. The plan records:

- **Dates**: when the deprecation was announced, the provider's removal date, and an internal deadline well ahead of it, when warnings start appearing in logs.
- **Migration target**, already evaluated against the full suite.
- **Steps**: update the registry → run the full eval suite → deploy to staging and smoke-test → A/B test on a small share of production traffic → full rollout.
- **Expected impact** on cost, quality, and engineering effort, so the migration is scheduled rather than rushed.

#### Platform and Protocol Deprecations

Models are not the only dependencies that get retired. Platform features, API versions, and protocol versions follow the same lifecycle — and they often break more code than a model swap, because they change request shapes and remove whole capabilities:

| Deprecation | Impact | Action |
|-------------|--------|--------|
| OpenAI Evals platform (hosted evals, datasets, graders) | Shut down on 30 Nov 2026, announced on 3 Jun 2026 ([OpenAI, Deprecations](https://developers.openai.com/api/docs/deprecations)) | Keep eval datasets and graders in the repo; run them with an open harness (Factor 6) |
| Anthropic Messages API version 2026-10-21 | `temperature`, `top_p`, and `top_k` rejected on every model | Remove sampling parameters; tune reasoning effort instead (Factor 4) |
| MCP Roots, Sampling, and Logging (deprecated in 2026-07-28) | Removal after the protocol's minimum 12-month deprecation window | Pass paths as tool parameters; call model providers directly; log via OpenTelemetry |

Track these in the same registry as models, with an owner and a date for each, and subscribe to every provider's deprecation feed. A hosted feature you depend on is a model-like dependency: plan the exit before you adopt it.

### Model Distillation

Distillation uses a larger, more capable model (the "teacher") to generate training data for a smaller, cheaper model (the "student"). Unlike fine-tuning on human-labeled data, distillation leverages the teacher model's capabilities to create high-quality training data at scale — then produces a student model that approximates the teacher's quality at a fraction of the inference cost.

A distillation pipeline has four gated steps:

1. **Generate training data with the teacher** from real production inputs — which carry the same privacy obligations as any production data (Factor 7). Filter teacher outputs with automated quality checks plus human spot checks on a sample; don't filter on the teacher's self-reported confidence, which is not a calibrated probability.
2. **Train the student** — supervised fine-tuning of a small open-weights base, pinned to a commit hash.
3. **Evaluate the student** against both the teacher (quality gap) and the current production model (improvement), with thresholds fixed before training — for example, at least 90% of the teacher's quality at 70% lower cost.
4. **Deploy through an A/B test** on a small share of traffic, monitoring quality, cost per request, and p95 latency.

**Teacher licensing in distillation**: Check the teacher model's terms of service before using its outputs as training data. Some providers have historically prohibited using model outputs to train competing models. Document the legal basis for distillation — the teacher model name, its license at the time of distillation, and the permitted use case — in the model registry entry alongside the distillation pipeline reference.

**When to distill vs. fine-tune:**
- **Distill** when you have a capable teacher model and want to reduce inference cost for a well-defined task. The teacher generates the training labels.
- **Fine-tune** when you have human-labeled data for a task that off-the-shelf models don't handle well. Humans generate the training labels.
- **Both** are part of the model lifecycle (this factor) and should follow the same versioning, evaluation, and deployment discipline.

### Parameter-Efficient Fine-Tuning (LoRA, PEFT, Adapters)

Full fine-tuning modifies all model weights — cost-prohibitive for models above ~7B parameters. Parameter-efficient fine-tuning (PEFT) techniques modify a small fraction of parameters:

- **LoRA** (Low-Rank Adaptation): injects trainable low-rank matrices into attention layers. The adapter is ~100MB vs. 70GB for a full model copy — independently versionable and deployable.
- **QLoRA**: quantizes the frozen base model to 4-bit and applies LoRA on top, cutting VRAM requirements ~4× vs. standard LoRA with minimal quality loss.
- **Adapters**: small bottleneck layers inserted between transformer blocks; compatible with most architectures.

Lifecycle implications:
- The adapter *is* the fine-tuned model for registry and deployment purposes. Register adapters as first-class entries in `model-registry.yaml` with their base model reference, training data version, and eval scores.
- Multiple adapters can target the same base model; adapter switching at inference time enables multi-task serving without loading multiple base model copies.
- Adapter merging (via `mergekit` or `peft.merge_adapter`) produces a standalone model for export or deployment where runtime adapter swapping isn't supported.

### Alignment Techniques: RLHF, DPO, and RLAIF

Alignment fine-tuning — making a model follow instructions, be helpful, and avoid harm — uses techniques beyond supervised fine-tuning (SFT):

- **RLHF** (Reinforcement Learning from Human Feedback): human preference labels train a reward model, which guides policy optimization via PPO. The gold standard for alignment but expensive in labeler time.
- **DPO** (Direct Preference Optimization): optimizes directly on preference pairs without a separate reward model. Simpler, cheaper, and often competitive with RLHF.
- **RLAIF** (RL from AI Feedback): replaces human labelers with a capable AI judge model (cross-ref distillation in this factor). Enables scale at a fraction of human-labeling cost.

These techniques live fully in the model lifecycle: training data versioning, evaluation against alignment metrics (refusal rate, helpfulness, safety), and the same deployment discipline as SFT. Track which alignment technique and dataset version each model in the registry used.

### Open-Weights Self-Hosted Lifecycle

Open-weight model families (Llama, Mistral, Qwen, Gemma, Phi, and others) have community-driven rather than provider-driven release cycles:

- New base models arrive on no fixed schedule, and instruction-tuned and quantized variants appear on model hubs within days of a release
- Quantized variants (GGUF, AWQ, GPTQ) trade quality for VRAM/speed — evaluate each quantization method on your eval suite before adopting
- Pin to a specific commit hash on Hugging Face Hub (not a floating branch alias), and store the hash in `model-registry.yaml`
- VRAM requirements must be documented in the registry entry: a Llama 4 Scout requires different infrastructure than a Phi-4-mini
- Monitor for community-discovered vulnerabilities or jailbreaks in open-weight models — the threat surface is different from hosted providers because model weights are publicly available

### Fine-Tuning Pipeline

Fine-tuning is a versioned pipeline, triggered on a schedule (for example, quarterly) or when eval scores fall below threshold:

1. **Collect training data** from production feedback, keeping only human-verified examples, with a minimum sample size.
2. **Split** into train, validation, and test sets. The test set stays held out: it never feeds training or hyperparameter tuning, or its scores stop meaning anything.
3. **Fine-tune** from a pinned base model, recording the hyperparameters with the run.
4. **Evaluate** on the versioned suite against the current production model, with pass thresholds set before training.
5. **Register** the result as a candidate in the model registry.
6. **A/B test** on a small share of traffic for a fixed period (see A/B Testing Models above).
7. **Promote or roll back** according to the criteria fixed before the test.

## Compliance Checklist

- [ ] A model registry documents all models in use (provider, version, purpose, status, owner) `core` `if:ai`
- [ ] Production models are pinned to specific versions, not "latest" `core` `if:ai`
- [ ] A structured evaluation process exists for evaluating model candidates `recommended` `if:ai`
- [ ] Model A/B testing infrastructure enables controlled rollout of model changes `recommended` `if:ai`
- [ ] Deprecation plans exist for every model in use, with migration timelines `core` `if:ai`
- [ ] Provider model deprecation notices are tracked and acted on proactively `core` `if:ai`
- [ ] The registry records each model ID's semantics (immutable snapshot, dated snapshot, or floating alias) and the pinned API version `recommended` `if:ai`
- [ ] Platform features, API versions, and protocol versions in use are tracked with deprecation dates and owners, alongside models `recommended` `if:ai`
- [ ] Fine-tuned models follow a versioned pipeline (data → train → eval → deploy) `core` `if:fine-tuning`
- [ ] Model distillation pipelines (teacher → student) are evaluated for quality gap vs. cost reduction `optional` `if:fine-tuning`
- [ ] Model changes are tracked in the same release process as code changes (Factor 5) `core` `if:ai`
- [ ] Embedding model changes are planned as data migration events `core` `if:rag`
- [ ] Model performance is continuously monitored in production (Factor 15) `recommended` `if:ai`
- [ ] LoRA/QLoRA adapters are registered as first-class model artifacts with base model reference, training data version, and eval scores `recommended` `if:fine-tuning`
- [ ] Alignment technique (RLHF/DPO/RLAIF) and training dataset version are recorded in the model registry for every fine-tuned model `recommended` `if:fine-tuning`
- [ ] Teacher model license is verified and documented before using its outputs as distillation training data `core` `if:fine-tuning`
- [ ] Open-weight models are pinned to an immutable revision (commit hash or digest), with memory requirements declared in the model registry `core` `if:self-hosted`
