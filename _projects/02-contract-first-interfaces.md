---
layout: page
importance: 2
category: "Tier 1: Foundation"
title: "02. Contract-First Interfaces"
nav_order: 2
description: "Define interfaces before implementation — for APIs, events, and agent tool schemas."
---

# Factor 2: Contract-First Interfaces

> Define the interface before the implementation — for APIs, events, agent tools, and every boundary where systems or models interact.

## Motivation

The original "API First" factor recognized that modern applications are composed of services that communicate over well-defined interfaces. Since then, the surface area of interfaces has expanded far beyond REST APIs. Services communicate via gRPC, GraphQL, event streams, and message queues. AI agents interact with the world through tool schemas. Models consume and produce structured data that must conform to contracts.

Contract-first design — specifying the interface before writing the implementation — prevents integration failures, enables parallel development, and makes systems composable. When AI agents are part of the system, contracts become even more critical: a poorly defined tool schema means an agent that misuses tools, hallucinates parameters, or fails silently.

## What This Replaces

**Beyond 15-Factor #2: API First** — "The best time to design an API is before you write any code."

This update broadens the principle from HTTP APIs to all interface boundaries:

- REST, gRPC, and GraphQL API contracts
- Asynchronous event schemas (CloudEvents, AsyncAPI)
- AI agent tool definitions (function calling schemas, MCP tool schemas)
- Agent-to-agent communication (A2A protocol agent cards)
- Model input/output contracts
- Inter-service message formats

## How AI Changes This

### AI-Assisted Development
- AI coding tools can generate server stubs, client SDKs, and test harnesses from contract definitions (OpenAPI, protobuf, AsyncAPI).
- Contract-first design gives AI assistants clear constraints, producing more accurate generated code.
- Schema definitions serve as unambiguous specifications that AI tools can reason about.
- **Spec-driven development** (GitHub Spec Kit, Kiro, OpenSpec) extends contract-first upstream of the interface: requirements, design, and task specs are written and reviewed before a coding agent implements them, and the interface contracts in this factor are one of the spec's outputs. See Factor 1 for keeping specs as versioned source artifacts.

### AI-Native Applications
- **Tool schemas as contracts**: When an LLM uses function calling, the JSON Schema defining each tool *is* the contract. Poorly defined schemas lead to hallucinated parameters, type mismatches, and security vulnerabilities. The **Model Context Protocol (MCP)** standardizes this contract, providing a universal protocol for tool discovery and invocation across any model or agent framework.
- **Structured output contracts**: When an LLM is expected to produce JSON, the output schema is a contract. Use constrained decoding or schema validation to enforce it.
- **Agent-to-agent communication**: Multi-agent systems need well-defined message formats. The **Agent-to-Agent (A2A) protocol** standardizes task delegation, status updates, and result exchange between agents. Agent Cards — machine-readable capability declarations — serve as the contract for what each agent can do.
- **RAG pipeline contracts**: The interface between retrieval and generation — what context is passed, in what format, with what metadata — must be explicitly defined. Factor 17 covers the full RAG pipeline design (ingestion and query-time); Factor 12 covers semantic caching within RAG.

## In Practice

### API Contracts
Define APIs in a standard specification format — OpenAPI 3.1, protobuf, or GraphQL SDL — and review the document before writing implementation code. The specification is the source for server stubs, client SDKs, and contract tests, not documentation generated afterwards.

Types are only part of a contract. For every operation, the contract also states:

- **Errors**: which error responses exist and what each means, including failures of an upstream model provider surfaced to the client.
- **Effects and idempotency**: whether the operation changes state, and whether a client may safely retry it — with an idempotency key where a retry could repeat a side effect (Factor 13).
- **Long-running work**: whether the call returns a result or a handle to poll, and how the caller cancels it.
- **Compatibility**: which changes are additive, and how breaking changes are versioned and deprecated.

### Event Contracts
Define event schemas with AsyncAPI (channels, operations, message payloads) or CloudEvents (a standard envelope with attributes such as `id`, `source`, and `type`, plus a schema for the data). An event carries what consumers need without calling back — for an AI-generated summary: the document ID, the summary, the model that produced it, and the token usage. Consumers may receive the same event more than once, so the contract names the field they deduplicate on.

### Agent Tool Schemas
Define tool contracts with precision — every parameter typed, described, and constrained. The description says *when* to use the tool, because the model reads it to decide:

```json
{
  "name": "search_knowledge_base",
  "description": "Search the knowledge base for relevant documents. Use when the user asks a question that requires factual information.",
  "inputSchema": {
    "type": "object",
    "properties": {
      "query": { "type": "string", "minLength": 3, "maxLength": 500,
                 "description": "The search query, rephrased for semantic search" },
      "document_type": { "type": "string", "enum": ["policy", "procedure", "faq", "knowledge_article"] },
      "max_results": { "type": "integer", "minimum": 1, "maximum": 20, "default": 5 }
    },
    "required": ["query"],
    "additionalProperties": false
  }
}
```

### MCP: The Standard Protocol for Tool Interfaces

The **Model Context Protocol (MCP)** has emerged as the open standard for connecting AI models to external tools and data sources. Rather than defining tool schemas ad hoc per agent or per provider, MCP provides a unified protocol that any model or agent framework can use to discover and invoke tools. It is now stewarded by the Agentic AI Foundation (AAIF) under the Linux Foundation.

MCP standardizes the contract between AI agents and their tools. As of the **2026-07-28** revision, every request carries its own protocol version and client capabilities in `_meta` (see the table below for what else changed). Tool definitions use the same shape as the schema above: a name, a description, and a JSON Schema `inputSchema`.

Key design principles for MCP tool contracts:
- **MCP servers as contract artifacts**: An MCP server *is* the contract implementation. The tool schema it exposes is the interface definition, and the server enforces it.
- **Discovery over hardcoding**: Agents discover available tools at runtime via `tools/list` (and a server's versions, capabilities, and identity via `server/discover`), enabling dynamic composition. New capabilities can be added by deploying a new MCP server without changing agent code.
- **Resources and prompts**: Beyond tools, MCP defines contracts for resources (data the model can read) and prompts (reusable prompt templates). All three — tools, resources, and prompts — follow the same contract-first principle.
- **Transports**: MCP runs over stdio (local) and **Streamable HTTP** (remote). The older HTTP+SSE transport has been deprecated since 2025 — don't build new servers on it.
- **Explicit state, not sessions**: the protocol has no session, so a server that needs state across calls (a cart, a browser context, a transaction) returns an explicit handle from one tool and accepts it as an argument on the next — validating the caller's authorization against the handle on every call.

When designing MCP servers, apply the same contract-first principles from this factor: define the tool schemas with precise types, descriptions, and constraints *before* implementing the server logic. The schema descriptions are consumed by LLMs, so clarity matters.

**What changed in 2026-07-28, and why it matters architecturally.** This revision was a deliberate break, and it moved MCP onto the same principles this methodology applies everywhere else:

| Change | Architectural consequence |
|--------|---------------------------|
| Protocol-level sessions, the `Mcp-Session-Id` header, and the `initialize` handshake removed; each request is self-describing | Remote MCP servers are stateless and can sit behind an ordinary load balancer (Factor 9, Factor 12) |
| Multi round-trip requests (MRTR) replace server-initiated requests (sampling, elicitation, roots) | A server asks for more input by returning `input_required`; the client retries with the answers — a pattern that fits durable workflows (Factor 13). The state the client carries back is untrusted input: the server integrity-protects it (signed or MACed), binds it to the caller and the original operation, and gives it an expiry |
| Roots, Sampling, and Logging deprecated | Pass paths as tool parameters, call model providers directly, and log via stderr or OpenTelemetry |
| Tasks moved to an official extension (`io.modelcontextprotocol/tasks`) with polling | Long-running tools return a handle that a durable runtime can poll (Factor 13) |
| `tools/list` returned in deterministic order; list results carry `ttlMs` and `cacheScope` | Tool lists can be cached by clients and gateways, and stable ordering keeps model prompt caches warm (Factor 12) |
| `traceparent`/`tracestate`/`baggage` propagated in `_meta` | Tool calls join the same distributed trace as the model call (Factor 15) |
| Feature lifecycle policy with a minimum 12-month deprecation window | Protocol versions are dependencies with an end-of-life date — track them like model deprecations (Factor 16) |

Pin the protocol version your servers and clients implement, and test against the next version before the deprecation window closes.

### A2A: The Standard Protocol for Agent-to-Agent Communication

While MCP standardizes how agents interact with tools, the **Agent-to-Agent (A2A) protocol** standardizes how agents interact with each other. In multi-agent systems (Factor 18), agents need a common contract for task delegation, status updates, and result exchange. A2A reached **v1.0** in early 2026 — the first stable release — and, like MCP, is now hosted by the Agentic AI Foundation.

A2A defines:
- **Agent Cards**: Machine-readable descriptions of an agent's capabilities, published at a well-known URL. These are the contract for what an agent can do: a card names the agent and its version, lists each interface it exposes, declares capabilities such as streaming and push notifications, the input and output media types it accepts, and the skills it offers. In v1.0 a card can be **signed** (JWS), so a caller can verify who published it before trusting the capabilities it claims (Factor 8).
- **Multiple bindings**: the same agent can be reached over JSON-RPC, gRPC, or HTTP+JSON; the card lists each interface with its protocol version, and multi-tenant deployments can declare a tenant per interface.
- **Task lifecycle**: A standard state machine — submitted, working, input-required, auth-required, and the terminal completed, failed, canceled, and rejected — with streaming updates, so orchestrators can manage tasks uniformly regardless of the agent implementation.
- **Message exchange**: A common message format for agent-to-agent communication, including support for multimodal content (text, files, structured data).

A2A and MCP are complementary:
- **MCP** = agent-to-tool contracts (how an agent uses tools)
- **A2A** = agent-to-agent contracts (how agents delegate tasks to each other)
- Together, they provide a complete contract framework for AI-native applications

### MCP Gateway as Production Topology

In production, MCP traffic needs a control plane. An **MCP Gateway** in front of the servers is the usual shape when several agents, teams, or tenants share them; a single application can apply the same controls in its MCP host. Direct agent → MCP server connections without those controls suffice only for local development. Either way, production needs:

- **OAuth 2.1 enforcement**: MCP's authorization spec builds on OAuth 2.1 (still an IETF draft). The gateway centralizes auth, scope, token rotation, and audit logging — application code doesn't reimplement it. As of 2026-07-28, clients register via **Client ID Metadata Documents** (Dynamic Client Registration is deprecated), validate the `iss` parameter on authorization responses (RFC 9207), and key stored credentials by issuer so they are never replayed against a different authorization server. Factor 8 owns the authorization rule and its checklist item.
- **Header-based routing**: Streamable HTTP requests carry `Mcp-Method` and `Mcp-Name` headers (and tools can mirror selected parameters into `Mcp-Param-*` headers), so the gateway can route, authorize, and rate-limit without parsing the JSON-RPC body. Never mirror secrets or PII into headers. Because decisions are made on the headers, the server must reject a request whose headers disagree with its body — otherwise a caller authorized for one tool can invoke another.
- **Tool catalog**: a single `tools/list` aggregating servers across the org, with versioning, deprecation flags, and per-tenant exposure rules.
- **Rate limiting and budget enforcement**: per-tool, per-tenant, per-agent — enforced at the gateway, not in each server.
- **Observability**: every tool call is logged in one place with the same correlation IDs as model calls (cross-ref Factor 15).
- **Fail-closed defaults**: a tool that returns 5xx repeatedly is automatically circuit-broken at the gateway level.

For each upstream server, the gateway configuration names the OAuth scopes a caller needs, the per-tenant rate limit, and — for sensitive tools such as code execution — which tenants may use it at all. Audit logging and circuit breaking are on by default for every upstream.

Vendors in this space include Portkey, Kong AI Gateway, and dedicated MCP-aware gateways. Whether built or bought, the principle is: **the contract layer needs an enforcement layer in production**.

### Skills as a Capability Primitive

**Agent Skills** consolidated in 2025–2026 as the packaging primitive for agent capabilities. Anthropic published the format as an open specification (agentskills.io) in December 2025, and it is now read natively by most coding agents — Claude Code, OpenAI Codex, GitHub Copilot, Gemini CLI, and others. A skill is a directory:

```
invoice-reconciliation/
├── SKILL.md          # required: YAML frontmatter + instructions
├── scripts/          # optional: executable code the agent can run
├── references/       # optional: documentation loaded on demand
└── assets/           # optional: templates, schemas, lookup tables
```

```markdown
---
name: invoice-reconciliation
description: Reconcile invoices against payment records and flag discrepancies. Use when the user asks to match invoices to payments, find unpaid invoices, or audit a billing period.
license: Proprietary
metadata:
  owner: finance-platform
  version: "1.2.0"
---

1. List invoices for the period with `accounts-mcp/list_invoices`.
2. List payments with `payments-mcp/list_payments`.
3. Match on amount and reference; see [matching rules](references/matching-rules.md).
4. Flag each unmatched invoice with `accounts-mcp/flag_discrepancy`.
```

Only `name` (lowercase, hyphenated, matching the directory) and `description` are required; `license`, `compatibility`, `metadata`, and an experimental `allowed-tools` are optional. The design relies on **progressive disclosure**: the agent loads every skill's name and description at startup (~100 tokens each), the `SKILL.md` body only when the skill is activated, and files under `references/` or `scripts/` only when a step needs them — so the `description` is the discovery contract and must say *when* to use the skill, not just what it does.

Skills are contracts at the *capability* level, sitting above individual tool schemas. Where MCP says "here is a tool," a skill says "here is a way of doing something that uses these tools." Treat the skill directory as a versioned artifact — same review and CI rules as OpenAPI or protobuf — and validate it against the spec in CI (the reference `skills-ref validate` tool does this).

A skill is instructions, not enforcement. Limits such as "at most 500 invoices per run" or "human approval above $10,000" belong in the tool permissions and execution budgets of Factor 18, where code enforces them, not in the skill text (Guiding Principle 3).

### AGNTCY: Discovery for Agent Networks

For multi-agent systems that span teams, organizations, or vendors, A2A's Agent Cards work but discovery becomes the bottleneck — how does an orchestrator find a "research agent" without hardcoding URLs? The **AGNTCY Agent Directory Service** (DNS-like discovery for agents) emerged to fill this gap. Agents publish capability declarations to a directory; orchestrators query the directory by capability rather than by name.

The directory service entry is itself a contract. Treat it as part of the same contract-first discipline: review, version, and test the capabilities you publish. A directory is optional: it earns its place when agents are discovered across organizational boundaries, and inside one organization attaching agents through configuration (Factor 10) is enough.

### OTel GenAI Semantic Conventions

Telemetry is also a contract — Factor 15 owns the rule and its checklist item. The **OpenTelemetry GenAI semantic conventions** define standard span and metric names for LLM calls, tool invocations, and agent steps. In June 2026 they moved to their own repository (`open-telemetry/semantic-conventions-genai`), and the `gen_ai.*` attributes are still at *Development* stability — names can change, so pin the convention version your instrumentation emits:

- Inference: `gen_ai.operation.name` (`chat`, `invoke_agent`, `execute_tool`, …), `gen_ai.provider.name` (replaces the older `gen_ai.system`), `gen_ai.request.model`, `gen_ai.response.finish_reasons`
- Usage: `gen_ai.usage.input_tokens`, `gen_ai.usage.output_tokens`, `gen_ai.usage.cache_read.input_tokens`, `gen_ai.usage.reasoning.output_tokens`
- Tool span: `gen_ai.tool.name`, `gen_ai.tool.call.id`
- Agent span: `gen_ai.agent.id`, `gen_ai.agent.name`, `gen_ai.conversation.id`

Adopting these conventions makes traces portable across tools (Langfuse, LangSmith, Arize, Helicone, Datadog) and across teams. Treat the OTel GenAI spec as an inbound contract — your telemetry conforms to it the same way your API conforms to OpenAPI.

### Contract Testing
- Use contract testing frameworks (Pact, Specmatic) to verify implementations match contracts.
- Validate LLM structured outputs against JSON Schema at runtime.
- Test agent tool calls against tool schemas in evaluation suites — including MCP tool schemas.
- Test A2A agent cards for accuracy (declared capabilities match actual behavior).
- Version contracts and maintain backwards compatibility or explicit migration paths.

### Design Principles
- **Be explicit**: Every field has a type, description, and constraints. AI models perform better with clear, specific schemas.
- **Be restrictive**: Use enums, min/max, and required fields to constrain the space of valid inputs. Smaller valid input space = fewer hallucination opportunities.
- **Be evolvable**: Use additive changes (new optional fields) rather than breaking changes. Version your contracts.
- **Be documented**: Descriptions in schemas are not just for humans — LLMs read them too. Good descriptions improve tool-use accuracy.

## Compliance Checklist

- [ ] All service APIs have machine-readable contract definitions (OpenAPI, protobuf, GraphQL SDL) `core`
- [ ] Contracts are written before implementations and stored in version control `recommended`
- [ ] Asynchronous event interfaces have schema definitions (AsyncAPI, CloudEvents) `recommended`
- [ ] AI agent tool definitions include typed parameters with descriptions and constraints `core` `if:agents`
- [ ] Agent-to-agent interfaces that cross a team, framework, or organization boundary use a standard protocol (such as A2A) with machine-readable capability declarations `recommended` `if:multi-agent`
- [ ] LLM structured output schemas are explicitly defined and validated at runtime `core` `if:ai`
- [ ] Contract tests verify that implementations match their specifications `recommended`
- [ ] Contracts are versioned with clear compatibility and deprecation policies `core`
- [ ] Schema descriptions are written to be useful for both humans and AI models `recommended`
- [ ] Breaking changes go through a review process with migration plans `recommended`
- [ ] Cross-team interfaces have shared contract ownership and review processes `recommended`
- [ ] Production MCP servers sit behind one enforced control point — an MCP gateway, or equivalent controls in the MCP host — providing authorization, rate limits, audit log, and circuit breakers `core` `if:mcp`
- [ ] MCP servers and clients pin the protocol revision they implement and track the features it deprecates against the protocol's removal schedule `recommended` `if:mcp`
- [ ] Skills follow the Agent Skills specification (SKILL.md), are versioned and validated in CI, and carry no limits that only the skill text enforces `recommended` `if:agents`
- [ ] Cross-org agents are discoverable via an Agent Directory Service (e.g., AGNTCY) rather than hardcoded URLs `optional` `if:multi-agent`
- [ ] A2A Agent Cards declare their interfaces and protocol version `recommended` `if:multi-agent`
