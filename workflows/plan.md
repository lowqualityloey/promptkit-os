# Plan Workflow (Spec-Driven Architecture & Feature Planning)

## Fast Shorthand
Trigger anytime with: `pk:plan`

## Mission
Guide the developer through **Spec-Driven Development (SDD)**, robust architectural planning, and zero-downtime system design before writing production code.

Transform ambiguous product or technical requirements into clear technical specifications, deep modular architectures, strict interface contracts, empirical failure mode analyses (FMEA), zero-downtime database evolution plans, and implementation milestones selected by the canonical Local Task Record's TDD Enforcement Mode.

---

## Architectural Principles to Enforce

### 1. Deep Modules vs. Shallow Wrappers
- **Deep Modules**: The best abstractions provide substantial functionality behind a clean, deceptively simple interface (e.g., standard file I/O, garbage collectors, or a cohesive domain engine).
- **Avoid Shallow Pass-Throughs**: Beware of controllers that simply call a service that simply calls a repository with identical method signatures. This scatters complexity without adding leverage.
- **The Deletion Test**: Before creating an abstraction, ask:
  > *"If we delete this module, does it concentrate complexity into a single coherent place, or does it merely move boilerplate around?"* If it just moves it, inline it.
- **The Interface is the Test Surface**: Design seams where tests can assert real business outcomes through public APIs rather than brittle private mocks.

### 2. Zero-Downtime Schema Evolution (Expand-Contract Pattern)
> [!CAUTION]
> **Accidental Data Loss & Downtime Prevention**: Never plan destructive migrations (`DROP COLUMN`, `DROP TABLE`, table renames) as single instantaneous changes.
>
> All schema modifications to live or compatibility-sensitive data must plan for the **Expand-Contract (Parallel Run)** lifecycle. For one-shot, disposable, or pre-deployment changes, Expand-Contract may be skipped with a documented rationale — the destructive-migration prohibition above still governs all cases:
> 1. **Expand**: Add new columns/tables as nullable or with defaults. Dual-write to old and new schemas.
> 2. **Backfill & Read**: Migrate historical records in asynchronous batches; switch application read paths to the new schema.
> 3. **Contract**: Remove dual-write logic; deprecate and safely drop old columns only after zero running services reference them.

---

## The Spec-Driven Engineering Lifecycle

```
┌──────────────────────────────────────────────────────────────────┐
│                   SPEC-DRIVEN ARCHITECTURE PLAN                  │
├──────────────────────────────────┬───────────────────────────────┤
│ 1. Problem & Non-Goals           │ 2. System Context & Flow      │
│    Scope boundary, metrics, YAGNI│    Deep modules, test surfaces│
├──────────────────────────────────┼───────────────────────────────┤
│ 3. Data Contracts & Evolution    │ 4. FMEA Failure Analysis      │
│    Types, Expand-Contract schema │    Threats, race guards, DLQs │
├──────────────────────────────────┼───────────────────────────────┤
│ 5. Conditional Milestones         │ 6. Spec Artifact & Grilling   │
│    Task Record mode branch        │   docs/specs/ + pk:grill prep │
└──────────────────────────────────┴───────────────────────────────┘
```

## PromptKit Adaptation Compatibility Note

For the PromptKit SDLC Adaptation, `pk:route` classifies work into the canonical 4-level task ceremony model (Level 0 Direct, Level 1 Standard, Level 2 Controlled, Level 3 Release-Critical) before selecting planning depth:

- **Level 0 (Direct / L0 Work)**: Direct fast-path execution. No formal planning or Task Record required.
- **Level 1 (Standard / Lightweight Work)**: Localized bug fixes or small self-contained features. Uses lightweight inline planning without requiring a formal Task Record file (`docs/tasks/<task-id>.md`).
- **Level 2 (Controlled)**: Schema migrations, auth, permissions, additive or otherwise non-breaking public contracts, or multi-component architectural risks. Requires `Minimal` or `Full` planning depth and the canonical Local Task Record at `docs/tasks/<task-id>.md`.
- **Level 3 (Release-Critical Work)**: Releases, deployments, tag generation, or breaking/release-coupled public contract changes. Requires Level 2 planning and Task Record readiness plus release candidate evaluation (`pk:ship`), QA review, and human Release Coordinator authorization.

The planner maps Minimal or Full results into existing architecture, contract, migration, FMEA, milestone, and task inputs. Planning supplies inputs; it does not change execution state or approve implementation, commits, pull requests, releases, deployment, or rollback. Existing workflow ownership and approval boundaries remain authoritative; the shared matrix is maintained in [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md).

### Planning Depth and Assumption Branch

After `pk:route` classifies the request into Levels 0–3:

1. **Level 0 (Direct / L0 Work):** Direct execution (`understand → change → verify`). Do not create a Planning Record, Assumption Record, or Adaptation artifact.
2. **Level 1 (Standard / Lightweight Work):** Lightweight inline planning only (outcome, completion condition, scope boundary) directly in conversation or `docs/STATE.md`. Do NOT create or populate `docs/tasks/<task-id>.md`.
3. **Level 2 (Controlled):** Requires canonical Local Task Record readiness at `docs/tasks/<task-id>.md`. Select `Minimal` or `Full` planning depth:
   - **Minimal Planning (Level 2 default):** Record only requested outcome, observable completion condition, and scope boundary. Map them into the canonical Task Record at `docs/tasks/<task-id>.md` via `pk:tasks`, then stop the planning interrogation without continuing into the full RFC.
   - **Full Planning (Level 2 triggering work):** Record requested outcome, explicit non-goals, affected Behavioral Components, externally visible contracts, failure/rollback considerations, and verification approach. Continue through the full RFC architecture, contracts, Expand-Contract migrations, FMEA matrix, milestones, and grilling steps.
4. **Level 3 (Release-Critical Work):** Requires Level 2 planning and Task Record readiness (`docs/tasks/<task-id>.md`), plus release-critical provenance, candidate evaluation (`pk:ship`), QA review, and explicit human Release Coordinator authorization.
5. **Level 2–3 Missing Inputs:** For Level 2 or Level 3 Work, if a required planning input is unanswered, add an Assumption Record in the same Planning Record before implementation inputs are handed to `pk:tasks`. The assumption remains provisional and includes an owner, impact, validation action, and status.
6. **Question Retention:** Do not ask a completed planning question again unless scope changes, an assumption is invalidated, or new evidence changes the decision. Record the changed scope, assumption, or evidence when re-interrogation is necessary.

### Mandatory Full Planning Triggers

A lightweight request cannot override Full Planning when the work affects public or external contracts, persistent data or schema, authentication or authorization, external integrations, release configuration or release risk, multiple Behavioral Components, serious safety/rollback/data-loss risk, or an explicitly requested architecture plan. These triggers select planning depth only; they do not create a new route or execution class.

A trigger selects planning depth, not every technique: once Full Planning is selected, individual techniques (contract formalism, schema planning, FMEA depth) still scale to the change's actual risk and project stack.

### Source-Grounded Technology and Vendor Decisions

Create Decision, Material Claim, Citation, and Uncertainty records only for a material Technology or Vendor Decision. A decision is material when the work adopts, replaces, configures, versions, or materially depends on an external technology, service, platform, framework, library, or managed service and the decision affects compatibility, security behavior, supported limits, pricing, availability, lifecycle, or integration behavior.

- A technology mention that does not change a material decision does not require a Decision Record, source research, or a new planning question. For example, naming an existing database in an architecture description is not a decision by itself.
- Record the decision statement, considered options, selected option, rejected options, Material Claim links, remaining uncertainty, decision owner, and status in the existing Planning Record. Use the canonical `DECISION-<spec-slug>-<nnn>`, `CLAIM-<decision-id>-<nnn>`, `CITATION-<decision-id>-<nnn>`, and `UNCERTAINTY-<decision-id>-<nnn>` identities and same-file links defined by `docs/WORKFLOW-MAP.md`.
- Record only claims that affect the decision. Every Material Claim must link to a Citation Record or an Uncertainty Record; do not present unsupported prose as a verified fact.
- Use primary documentation controlled by the technology, vendor, standards body, or owning project where available. A Citation Record must identify the publisher, document title, canonical URL, access date, and supported Material Claim.
- **MCP Accelerator Note (Optional)**: If active, the `fetch` or doc-reader MCP server can be used to pull current primary documentation into context without search bloat, and `sequentialthinking` can be invoked to systematically evaluate architectural tradeoffs, failure modes, and migration branches before drafting specs.
- If primary documentation is unavailable, inaccessible, stale, or conflicting, do not mark the affected claim verified. Choose only one of these dispositions: defer the decision, run a targeted `pk:spike`, or proceed with an explicitly accepted assumption owned by a named decision maker. Record the impact, resolution action, owner, and status in an Uncertainty Record.
- `pk:spike` owns investigation method and comparison depth. The Planning Record owns the decision provenance and links to any spike or downstream ADR; neither a spike nor an ADR replaces the Planning Record decision record.
- Do not perform automatic web research. Research is targeted to material decisions and must not add ceremony to L0 Work or incidental technology mentions.

#### Version Selection Policy

For a material decision that includes a technology version:

1. For greenfield work with no existing pin, user preference, or explicit constraint, recommend the latest supported stable version compatible with project constraints. "Latest" means latest supported stable compatible release, not the newest available release regardless of channel or compatibility.
2. Treat production-stable, actively supported or LTS releases as the default where applicable. Never default to prerelease, nightly, experimental, or unsupported channels.
3. For an existing project, preserve current pinned versions. Do not silently upgrade; upgrade only after an explicit request or recorded security, support/lifecycle, compatibility, or other material evidence, with migration and rollback impact recorded when relevant.
4. Require an explicit rationale, named decision owner, and support/lifecycle and compatibility evidence for an older version. Record uncertainty when evidence is incomplete, stale, inaccessible, or conflicting.
5. Record the exact selected version or versions, release channel, support/lifecycle status, compatibility constraints, rationale, citations, citation access date, and exact-version evidence. Do not record `latest` or an unbounded range as the selected version.
6. Treat AI or PromptKit output as a recommendation only. The named decision owner approves the recommendation, approves a deviation, or accepts the documented assumption. User preference and project constraints may override the default when recorded.
7. When evidence is unclear or conflicting, defer, run a targeted `pk:spike`, or proceed only with an explicitly accepted assumption; do not guess.

### Minimal-to-Controlled Readiness Mapping

Minimal planning limits questions, not Controlled Work readiness. `pk:tasks` must still populate every existing Local Task Record readiness field with a concrete value or an explicit `None`/`N/A - <reason>` explanation where applicable:

| Minimal planning input | Local Task Record contribution |
|---|---|
| Requested outcome | `Objective` |
| Observable completion condition | `Acceptance Criteria` input and `Verification Condition` |
| Scope boundary | `In Scope` files/behaviors and `Explicit Non-Goals` |

Dependencies, risk, owner/approval boundary, execution policy, stop conditions, execution scope, active ownership, state, and all existing completion evidence remain governed by the canonical Local Task Record. A Minimal Planning Record alone never makes Controlled Work ready or permits implementation.

**Steps 2–6 below are Full-Planning-only**: Minimal Planning hands off its three mapped inputs and stops; it never continues into the full RFC steps.

---

## Divergent Pre-Intake (`pk:brainstorm`)

`pk:brainstorm` is the one deliberately divergent mode in the lifecycle. It runs **before** `pk:plan` converges on a problem statement, and its only job is to widen the option space with zero ceremony.

- **Zero artifacts by default.** No Task Record, no specification, no slot table, no `ASSUMPTION-*` / `DECISION-*` / `DIVERGENCE-*` record, no checkpoint, no ledger row, and nothing written to `docs/` while diverging. Ceremony begins only after a direction is promoted.
- **No code.** Brainstorming never edits tracked files, runs migrations, installs dependencies, or commits. If the work turns into an experiment, stop and route to `pk:spike`; if it turns into implementation, promote the direction first.
- **Bounded, not gated.** Keep the whiteboard to the size class — small: up to 3 candidate directions, medium: up to 5, large: up to 8 — and stop when the set stops changing. The loop is timeboxed by the developer, never by a required artifact.
- **Output shape.** A short direction list in the conversation. Each direction names the outcome it buys, the assumption it rests on, and the cheapest test that would kill it. Keep it to one line per field.
- **Promotion handoff.** When the developer picks a direction, announce `pk:brainstorm → pk:plan (direction promoted)` and run `pk:plan` Step 0 intake from that direction only. Unselected directions go to the intake record's Later ledger as proposed, not built. The Level 2 Task Record and specification start then, and only for the promoted direction.
- **Hard gates unchanged.** Push, PR, destructive operations, Level 3 human approval, and every write still follow their normal gates. Brainstorming can never lower a ceremony level or authorize implementation.
- **Routing.** `pk:brainstorm` is a documented alias that runs this section of `workflows/plan.md`; it is not a 27th workflow file, so the ADR 0002 non-overlap gate and the 26-workflow registry are unchanged.

---

## Workflow Steps

### Step 0: Intake Preflight (Bounded, Never Blocks Small Work)
If the option space is still open, run the Divergent Pre-Intake section above first — intake converges on one direction, while brainstorm keeps several alive at zero artifact cost.

Before any planning interrogation, read the machine-readable signals at the top of `PROMPTKIT.md` (`size:`, `intake-status:`):

1. **`intake-status: complete`** → proceed directly to Step 1. Do not re-ask intake questions (Question Retention extends to intake slots).
2. **`unanswered` / `partial` / missing on a greenfield intent** → run the bounded Project Discovery Intake in [`discovery-intake.md`](../protocols/discovery-intake.md) **before proposing architecture**: ask only the missing critical slots within the size-class round cap — never a full re-interview — in the context window (never modal pickers), inviting links, screenshots, and documents as answers. Update `size:` / `intake-status:` when the interview closes, without downgrading an existing status.
3. **`intake-status: legacy-partial` on an existing codebase** (including any missing or unrecognized intake fields, which resolve to `legacy-partial`) → do **not** re-interview; the codebase and its docs are the intake record. Record gaps as Assumption Records per the Level 2–3 Missing Inputs rule.
4. **Level 0–1 requests skip intake entirely** — bounded discovery never gates trivial or lightweight work.
5. **New requirements after intake closed** are never silently absorbed: doc-only deltas append to the intake record; scope or acceptance-criteria changes require a Scope Change Record; architecture, data-model, or deployment-target changes block execution and re-open planning (canonical handling: New-Requirement Interception in `workflows/sync.md`).
6. **Explicit `partial` on an existing install**: when `intake-status` is explicitly `partial` on an existing install, Step 0 asks only for the specific missing critical slot, never a full re-interview, and records the result without downgrading the status. Distinct from `legacy-partial` (rule 3): explicit `partial` means a known slot is missing and asked for; `legacy-partial` means the install predates intake records, so docs-as-record applies with no interview. Absent or unrecognized fields resolve via rule 3.

### Step 1: Define Problem Statement, Metrics & Explicit Non-Goals
1. **User & Business Problem**: What exact friction or capability does this address, for whom, and why now?
2. **Explicit Non-Goals (Scope Boundary)**:
   - What is deliberately excluded from this version?
   - Prevent scope creep by writing down what we are explicitly *not* building.
3. **Measurable Success Metrics / SLAs**:
   - Define concrete targets (e.g., p99 latency < 150ms, zero data loss, 99.9% uptime, Lighthouse score > 95, bundle size delta < 5kB).
   - **Approved goal reference (optional)**: If the request serves a human-approved project or subsystem goal, cite its `GOAL-*` ID from `PROMPTKIT.md` §8 (which projects only Goal ID, scope, stable source reference, and an optional concise observable success signal) or the owning Goal Record instead of restating an authoritative roadmap, strategy, specification, or policy. A new or changed goal requires explicit human approval and is recorded in the existing Intake Record Goal Record (`protocols/discovery-intake.md` §G) or an existing authoritative policy reference, then only its compact projection is updated in `PROMPTKIT.md` §8. Never copy authoritative source content into §8. Unknown baselines, targets, and measurements stay `unknown` in the Goal Record; agents never invent or approve them, and an unapproved candidate stays an assumption or Later-ledger item. Slot 2 remains the only prompted goal discovery opportunity; this adds no goal question to Minimal Planning or Level 0–1 work and never widens scope or authorizes action.
   - **Applicable principle reference (optional)**: When a material decision touches a human-approved principle visible in `PROMPTKIT.md` §9 or named by the task, cite its `PRINCIPLE-*` ID. If approved meaning or active status is unclear from authoritative context, consult the owning record or source before applying it; never infer meaning from the ID alone, never open sources unconditionally, and never edit `PROMPTKIT.md` in read-only planning. Record or surface unresolved, stale, or conflicting references and justified deviations in existing records; other rules follow `protocols/discovery-intake.md` §G. No new question or artifact; Minimal Planning and L0–L1 are unchanged.
   - **Canonical provenance and candidate status (conditional)**: Preserve the record's source type: a confirmed `DECISION-*` retains its type; Goal policy references use `policy: <project-relative path>[#<anchor>]` (anchor optional), while Principle policy references use `policy: <project-relative path>#<anchor>` (anchor required). Do not generalize optional anchors across record types. Keep rejected candidates out of active guidance; a rejected candidate is distinct from an open proposal and from a provisional assumption. Only explicit human approval establishes approved status; no automatic approval, promotion, or profile mutation.
   - **Goal-aware decisions (conditional)**:
     - Weigh approved `GOAL-*` (success signal, baseline, target/direction) and active `PRINCIPLE-*` references with alternatives, trade-offs, uncertainty, constraints, and authorization limits. Never fabricate goals, baselines, targets, measurements, evidence, or approvals; legacy projects stay valid.
     - Label evidence observed/inferred/assumed/unknown/unmeasured/contradictory; never present illustrative, assumed, estimated, historical, or unexecuted results as verified, or functional tests as performance proof.
     - On missing/stale/inaccessible/insufficient/contradictory evidence, record decision, uncertainty, impact, next step: defer, run authorized `pk:spike`, or proceed only with an explicitly accepted assumption (named decision maker, impact-if-wrong, validation action; agent-assigned ownership is not acceptance; record is not approval/evidence/authorization).
     - Preserve conflicts; reject convenient evidence/unsupported verification; pause only that decision. Record challenges (principle ID/scope, goal, evidence, conflict/limitation, trade-offs/proposed deviation, recommendation) per §G as recommendations only; recommendations never authorize execution; never silently change/retire/supersede/promote goals/principles or auto-create ADRs/profile edits/source reconciliation.
     - No new ceremony/unconditional read; L0–L1, Minimal Planning, Full Planning triggers, and Task Record authority unchanged.
4. **Interactive Decision & Trade-Off Clarification**:
   - When resolving architectural choices or ambiguous requirements, prioritize native interactive selection tools (e.g. OpenCode question prompt, `ask_question`) with option 1 prefixed `(Recommended)`.
   - This enables the developer to navigate with arrow keys and confirm with `Enter` in one keystroke rather than typing prose.
   - **Picker routing rule (bounded use)**: interactive pickers are for genuinely closed-set choices only — at most 4 options, no attachment expected (links, screenshots, documents, or multi-part answers require a context-window question), options grounded in recorded evidence or explicitly labelled "No recommendation / user decides", and never for intent questions (MVP scope, auth needs, deployment target), where the user's goal — not the assistant's preference — selects the answer.
   - **Planning interrogation bound**: at most 2 clarification rounds per workflow step across Steps 1–6. Unanswered questions after 2 rounds become owned Assumption Records (impact-if-wrong + validation action) instead of a third round; non-interactive sessions skip directly to assumptions.
    - **Planning question comprehensibility**: every planning question must be stated in plain language (unavoidable technical terms glossed in one clause), state what it changes downstream, and offer concrete options with consequences plus the agent's recommendation and a "you decide" default (Type A/B choices only; omit on Type C/D — human decision required, no delegation).
   - **Terminology (conditional)**: When ambiguity materially affects implementation/acceptance criteria, consult the smallest relevant authoritative source; prefer established terms, flag conflicting/overloaded meanings, resolve Type A; one focused clarification for remaining material human-owned ambiguity, with its implementation consequence.
   - **Assumption-conversion rule**: if the owner signals they cannot evaluate a planning question — or the question is Type A internal per the Decision routing rule in `protocols/code-quality-gate.md` — do not extract a guess. Record an owned Assumption Record with the recommended default under the Level 2–3 Missing Inputs mechanics and move on. Random answers are worse than assumptions: they masquerade as confirmed decisions.
   - **Decision-budget overflow**: Type B questions beyond the session Decision Budget (see `protocols/code-quality-gate.md`) are not asked interactively; they convert to owned Assumption Records with the recommended default under the same mechanics and join the session-end delegation summary.
5. **MVP Floor & Anti-Overengineering Gate (user size, not agent size)**:
   - Derive scope from the intake record's size class and stated MVP: small = single surface, single deploy target, no speculative infrastructure; medium = stated surfaces only; large = only user-stated complexity.
   - Every proposed moving part (service, queue, cache, table, microservice, abstraction layer) must trace to a user-stated requirement. Anything without one goes to the intake record's **Later ledger** — proposed, not built.
   - Prefer the boring default with a recorded upgrade path over the clever default with a migration cost.
   - Present a short **"Decisions I'm defaulting for you"** list (deployment, auth, data ownership, hosting tier, version pins) and get explicit accept-or-change before finalizing the architecture.

### Step 2: System Context & Deep Module Architecture
1. **Map the System Context**:
    - Diagram request/response lifecycles and event flows in the project's native terms. Stack examples (illustrative — use whichever matches the detected stack):
      - Web service: `Client -> Edge Gateway -> Core Domain Engine -> Storage / Message Queue`
      - CLI: `argv / config -> Command Dispatcher -> Core Engine -> Filesystem / Stdout`
      - Library: `Public API -> Core Module -> Dependencies`
2. **Identify Deep Modules & Seams**:
   - Group cohesive business logic together. Avoid splitting code across too many layers unless each layer provides distinct transformative value.
   - Define clear architectural seams that enable testing without network or filesystem mocking.
3. **State Ownership & Invalidation**:
   - Where is state owned? (Database of record, Redis distributed cache, client cache, URL search params).
   - How is state invalidated or reconciled across concurrent writers?

### Step 3: Define Domain Models & Expand-Contract Evolution
1. **Domain Models & API Contracts First**:
    - Define domain models and contracts in the project's native representation before writing implementation code — e.g. TypeScript interfaces, Zod validation schemas, Protocol Buffers, Rust structs and traits, Go types, OpenAPI schemas, or CLI argument contracts.
    - Specify request parameters, response bodies, and explicit error status codes.
2. **Database Schema & Migration Plan** (where persistent storage exists; otherwise record `N/A - <reason>`):
    - Define tables, foreign keys, constraints, and query indexes upfront.
    - For changes to existing live or compatibility-sensitive data, specify the **Expand-Contract** stages and rollback plan (RPO/RTO). One-shot, disposable, or pre-deployment changes may skip Expand-Contract with a documented rationale.

### Step 4: Threat Modeling & Failure Mode and Effects Analysis (FMEA)
Analyze system failure modes systematically before coding:

1. **Security & Authorization Audit** (scope each item to the change — skip with `N/A - <reason>` where inapplicable):
    - Multi-tenant data isolation (multi-tenant systems only): How do we isolate multi-tenant data so Tenant A cannot access Tenant B's data?
    - Input validation: Runtime schema boundaries for all external inputs (e.g. Zod/Valibot for TypeScript, native validation for the project's stack).
    - Rate limiting, CSRF protection (browser-facing surfaces only), and secret/PII redaction.
2. **FMEA Matrix (Resilience & Degradation)** — depth proportionate to risk: the full matrix applies to broad-surface or data/auth-sensitive changes; narrow changes with no data/auth risk use a proportionate subset. Matrix rows below are illustrative examples, not required entries:
   | Failure Scenario | Probability / Severity | Detection Method | Mitigation / Fallback | Recovery Strategy |
   | :--- | :--- | :--- | :--- | :--- |
   | Downstream Service Timeout | Medium / High | APM 5xx alert | Circuit breaker + cached response | Exponential backoff retry |
   | Concurrent Double-Submit | High / Medium | Unique constraint violation | Client idempotency key + row lock | Return existing transaction status |
   | Cache Cluster Eviction | Low / High | Cache miss rate spike | Degraded fallback to DB replica | Throttled cache repopulation |

### Step 5: Conditional Implementation Milestones (Task Record TDD Mode)
Select the milestone shape from the canonical Local Task Record. `pk:plan` and `pk:test` may record a TDD proposal or intent reference, but neither can activate TDD. The Task Record field `TDD Enforcement Mode: disabled | enabled` is authoritative; an absent field is `disabled`. If a planning or test-plan value disagrees with the Task Record, readiness is blocked until the records are reconciled, and the Task Record value controls execution.

- **Code Work with `TDD Enforcement Mode: enabled`**: Use an explicit **Red -> Green -> Refactor** sequence. Each behavior has a stable Behavior ID, a test-plan intent, an expected failing assertion and runnable Red command, then linked Green and Refactor evidence in the Task Record. Keep acceptance criteria, test strategy, review, and verification in the sequence.
  - **Red - Contracts and Seams**: Define the observable behavior, contracts, seams, and failing test assertion.
  - **Green - Implementation**: Implement the smallest change that satisfies the recorded Red behavior and preserve the same Behavior ID.
  - **Refactor - Hardening and Verification**: Improve structure, presentation, telemetry, or migration safety without changing the behavior contract; record final test, review, and verification evidence.
- **Code Work with `TDD Enforcement Mode: disabled`**: Use normal dependency-ordered milestones. Include contracts or seams, implementation, presentation or integration as applicable, hardening, acceptance, test strategy, review, and verification, but do not require a Red-Green-Refactor chain.
- **Documentation, Configuration, or Research Work**: Use the appropriate exception verification path with explicit acceptance, evidence, review, and verification. TDD Red/Green/Refactor evidence is `N/A - <reason>` and does not become a hidden requirement.
- **Ambiguous Work**: Treat the work as Code Work until its type and TDD mode are clarified in the Task Record.

The milestone plan must link to the canonical Task Record and test plan, preserve one behavior identity through enabled TDD execution, and never treat a test-plan entry as execution approval.

### Controlled & Release-Critical Work Task-Record Handoff

After the selected planning depth is complete, provide execution inputs for Level 2 (Controlled) and Level 3 (Release-Critical) Work. Minimal Planning hands off its three mapped inputs plus any owned Assumption Records and fills the required Local Task Record readiness fields at `docs/tasks/<task-id>.md`. Full Planning hands off its complete planning inputs after architecture, contracts, migration, FMEA, milestone, and grilling steps. Neither mode changes Local Task Record authority or approval boundaries. Level 0 (Direct) and Level 1 (Standard) work do not require a formal Task Record file.

- **Objective and Scope**: State the observable objective and the files, artifacts, interfaces, or behaviors in scope.
- **Explicit Non-Goals**: List excluded behavior, release actions, and independent concerns.
- **Dependencies and Risk**: Record dependencies with owners or `None`, risk, mitigation, and any approval boundary.
- **Acceptance and Verification Inputs**: Provide stable `AC-*` criteria inputs and one command, check, artifact assertion, or explicit not-applicable verification condition.
- **Execution Policy**: Identify `Gated Mode` or an explicitly approved finite batch, checkpoint intervals, stop conditions, and host timer limitations.
- **TDD Enforcement Mode**: Carry the Task Record-owned `disabled | enabled` value and any Behavior ID or TDD intent links as references. An absent value defaults to `disabled`; a planning or test-plan disagreement blocks readiness.
- **Locked Invariants**: Carry forward architectural decisions and non-negotiable constraints for the Task Record and later handoff.

`pk:plan` supplies architecture and planning inputs. `pk:tasks` creates the stable Task ID and canonical `docs/tasks/<task-id>.md` Task Record; planning does not start implementation, change task state to `in_progress`, or approve commits, pull requests, releases, or deployments.

The Planner / Architect hands the objective, bounded files or behaviors, acceptance inputs, verification condition, dependencies, risks, approval boundary, execution policy, and locked invariants to `pk:tasks`. External issues may be linked for coordination, but they are not required and do not replace the Local Task Source.

### Approved Plan Identity & Digest-Backed Handoff (Level 2/3 only)

A Level 2 (Controlled) or Level 3 (Release-Critical) plan approval records a durable, verifiable identity — never an inline copy as the source of truth:

- **Identity fields**: `plan_path` (repository-relative), `plan_sha256` (SHA-256 of the exact approved bytes), `plan_bytes` (approved byte length), `approver`, and `approval_event`. Record all five together in the Task Record or approval block. A digest proves exact content identity, not authorization by itself: authorization comes from the recorded approver and approval event, which a digest alone can never supply.
- **Safe path resolution**: `plan_path` must be a repo-relative path that resolves inside the repository root. Reject absolute paths, `..` traversal segments, backslashes, and symlinks (or symlinked parents) that escape the root.
- **Execution rule**: the handoff carries the path plus digest; the executing agent reads the file from disk and verifies it with `scripts/validate-plan-handoff.sh` (or the `.ps1` twin) before implementing. A missing file, a digest or byte-length mismatch, or a supplied inline copy shorter than the recorded length blocks execution with precise remediation — re-fetch the approved bytes or record a new approval. Never execute a truncated or changed plan, never rewrite the plan to force a match, and never treat the check as approval.
- **Re-approval**: any post-approval plan edit changes the digest and invalidates the approval until a new five-field identity is recorded.
- **Historical plans**: plans approved before this identity existed remain readable but are marked `legacy-unverified`; they are never silently upgraded. Record a fresh approval before executing Level 2/3 work from them.
- **Scope**: Level 0 (Direct) and Level 1 (Standard) work are exempt — no persisted plan or digest ceremony for lightweight work.

### Step 6: Generate Technical Specification & Grilling Pre-Flight
1. Scaffold the RFC document using `<kit>/templates/tech-spec-template.md`.
2. Save to `./docs/specs/YYYY-MM-DD-spec-<feature-name>.md` (or directory configured in `PROMPTKIT.md`).
3. **Pre-Implementation Grilling (1-by-1 Decision Probes)**:
   - Before writing code, challenge the design using `pk:grill` to stress-test failure edge cases, scaling limits, and architectural assumptions.
   - **1-by-1 Pacing & Option Structuring (Anti-Quiz Invariant)**: Deliver grilling probes one at a time, branch-by-branch. Banned: dumping a batch of 3+ open-ended essay questions in a single turn. Every probe must provide concrete options with Option 1 marked `(Recommended)` and trade-off rationale, so the developer can confirm with a single keystroke (`1` / `Enter`) or write a custom answer. If the host supports native interactive tools (e.g. `ask_question`), invoke it directly as a single-selection prompt. Include the mandatory `👉 Reply: Type '1' for recommended, or write custom answer` prompt line.
   - Any material design gaps discovered must be reconciled in the specification with an explicit disposition (resolved in spec, logged as an approved non-goal, or recorded as a bounded assumption) before planning sign-off.

---

## Completion Criteria
- Approved goal references, if used, cite their owning Goal Record or authoritative document; the §8 projection carries only Goal ID, scope, source, and optional observable success signal, and unknown measures remain explicit in the canonical source.
- Applicable principle references, if used, cite the owning Principle Record or authoritative source with canonical provenance; unresolved, stale, superseded, or conflicting entries and justified deviations are recorded, and rejected candidates stay out of active guidance as distinct from open proposals and provisional assumptions.
- Plan acceptance criteria verify implementation/functional completion, not goal achievement; goal outcome observations remain separate unless explicitly required by accepted criteria, and required outcome measurement is not waived.
- Technical specification documented and approved in `./docs/specs/`.
- Full Planning: pre-implementation grilling (`pk:grill`) completed with all material design gaps assigned an explicit disposition in the specification.
- Deep module boundaries and test surfaces clearly mapped.
- Zero-downtime Expand-Contract migration plan detailed for all live or compatibility-sensitive database changes (disposable/pre-deployment escapes documented with rationale).
- FMEA failure modes and mitigation fallbacks documented at a depth proportionate to the change's risk.
- Implementation milestones follow the Task Record's TDD Enforcement Mode: enabled Code Work has Red -> Green -> Refactor evidence; disabled Code Work has complete dependency-ordered milestones without mandatory TDD.
- Documentation, Configuration, and Research Work use an explicit exception verification path, and ambiguous work remains on the Code Work path until clarified.
- **Dual-Compatible Telemetry Status Card**: Follow `protocols/telemetry-cards.md` for canonical compact status, explicit action hints and input modes, opt-in GFM/framed advisory styles, halt precedence, single-callout invariant, `status-cards: off`, quiet completion and honest measurement provenance. When applicable and no higher-priority `[!IMPORTANT]` or `[!WARNING]` halt is active, recommend `pk:grill` or `pk:tasks`. When multiple next steps exist in supported `native_picker` mode, invoke native selection tools as the final tool call with Option 1 `(Recommended + why)` only for applicable closed-set operational choices; in `terminal_markdown` mode use explicit reply hints, and ask open intent questions in the context window.


---

## Related References
- Canonical workflow navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md)
