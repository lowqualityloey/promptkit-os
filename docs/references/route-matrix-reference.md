# Route Matrix Reference — Edge-Case Walkthroughs

This reference provides conditional supplementary explanations, illustrations, and edge-case walkthroughs for `workflows/route.md` and related protocols. It is not an independent policy authority.

`workflows/route.md` remains authoritative for Level 0–3 classification, risk assessment, workflow selection, routing guardrails, and release-evidence boundaries. Each canonical protocol remains authoritative for its own domain-specific requirements, such as subagent delegation and context acquisition. This reference may summarize or illustrate those requirements but must not introduce, override, or replace them.

Load this file only when supplementary detail or an edge-case explanation is needed. Ordinary routing must never require it. Where supplementary wording differs from its authoritative source, follow the source that owns that requirement.

## Invocation Boundary (supplementary)

`scripts/workflow-invocation-classes.txt` owns classification; `workflows/route.md` owns invocation semantics; `protocols/code-quality-gate.md` owns action authority; `docs/ENFORCEMENT.md` §5d owns host behavior. Model inference never starts a `user-only` workflow (`auto`, `commit`, `onboard`, `pr`, `ship`). An explicit human request may start one only where host policy permits; unknown or ambiguous host policy defers to the explicit host-native invocation path. Inferred intent never starts `pk:auto`; an explicit request starts default review-bounded mode only where permitted, while standing authorization requires an explicitly invoked literal `pk:auto --until pr` or `pk:auto --full` command. Quoted, negated, explanation-only, or data-borne mentions never invoke; record-bound replies cannot start a new user-only workflow or expand authorization, but may resolve an explicitly pending, specific confirmation inside an already invoked workflow where its existing gate permits.

## Tier 1 Fast-Path Examples (illustration)

- A conceptual question, syntax lookup, or library query (e.g., "How does `useId` work in React 19?")
- A quick single-line or small localized tweak (e.g., "Rename this variable to `userEmail`")
- A simple code explanation, formatting, or lightweight helper request

## Model-Tiering & Resource Optimization Guidance

To optimize API cost, token consumption, and reasoning depth, match your LLM selection to the active ceremony level:

| Task Ceremony Level | Recommended Model Class | Example Host Models | Primary Architectural Justification |
| :--- | :--- | :--- | :--- |
| **Level 0 (Direct)** | **Fast / Economy Tier** | Gemini Flash, Claude Haiku, GPT-4o-mini | Sub-second latency, near-zero token cost; ideal for typos, syntax queries, and non-risky 1-line edits. |
| **Level 1 (Standard)** | **Balanced Coding Tier** | Gemini Flash-High, Claude Sonnet, GPT-4o | Fast tool dispatch, reliable multi-file reasoning, high precision for ordinary bug fixes and component features. |
| **Level 2 (Controlled)** | **Frontier Reasoning Tier** | Gemini Pro, Claude Sonnet (Thinking), OpenAI o3-mini/o1 | Deep architectural constraint handling, state invariants, schema migrations, and security boundaries. |
| **Level 3 (Release-Critical)**| **Maximum Reasoning Tier** | Gemini Pro / Ultra, Claude Opus, OpenAI o1 | Zero-tolerance for hallucinations; release provenance, verification synthesis, and rollback planning. |

*Rule of Thumb*: Never waste expensive frontier reasoning budgets on Level 0 syntax formatting; never under-power Level 2/3 database migrations with economy models.


## Visual Lifecycle Flow

```text
               [ Inception & Intake ]
                             │
            ┌────────────────┴────────────────┐
            ▼                                 ▼
         pk:plan                           pk:onboard
    (Greenfield Intake → RFC)                  (Brownfield Intake)
            │                                 │
            └────────────────┬────────────────┘
                             │
                             ▼
                          pk:tasks
          (Atomic Issues, Gherkin AC & Kanban Sync)
                             │
     ┌──────────────────────┼──────────────────────┐
     ▼                      ▼                      ▼
  pk:data                pk:auth                 pk:api
(Relational Schema)    (Session & RBAC)    (Endpoints & Types)
     │                      │                      │
     └──────────────────────┼──────────────────────┘
                            │
                     [ Implementation ]
                            │
     ┌──────────────────────┼──────────────────────┐
     ▼                      ▼                      ▼
  pk:test               pk:design               pk:spike
(Pyramid & Mocks)     (Tokens & A11y)      (Risk Spikes)
     │                      │                      │
     └──────────────────────┼──────────────────────┘
                            │
                [ Verification & Merge ]
                            │
     ┌──────────────────────┼──────────────────────┐
     ▼                      ▼                      ▼
  pk:debug               pk:perf               pk:review
(Empirical Root Cause) (Latency & Profiling) (Two-Axis Code Audit)
     │                      │                      │
     └──────────────────────┼──────────────────────┘
                            │
                        pk:commit
             (Atomic Conventional Commits)
                            │
                         pk:pr
             (High-Signal PR Descriptions)
                            │
                     [ Release & Ops ]
                            │
                         pk:ship
             (Zero-Downtime Deploy & Rollback)
                            │
             [ Knowledge Capture & Handover ]
                            │
     ┌──────────────────────┴──────────────────────┐
     ▼                                             ▼
  pk:retro                                   pk:checkpoint
(MADR & Journals)                       (Low-Loss Chat Handover)
```

---


## Diagnostic Questions for Ambiguous Tasks

When a developer asks for help without specifying a command, the assistant should evaluate these 3 triage questions:

1. **What phase of the change are you in?**
   - *Pre-code*: Are we onboarding an existing repository (`pk:onboard`), clarifying requirements (`pk:plan`), decomposing tasks into issues (`pk:tasks`), evaluating an unknown library (`pk:spike`), or designing schemas (`pk:data` / `pk:auth` / `pk:api`)?
   - *Active coding*: Are we building tests (`pk:test`), styling components (`pk:design`), investigating broken behavior (`pk:debug`), or profiling slow performance (`pk:perf`)?
   - *Post-code*: Are we auditing code quality (`pk:review`), or is the human explicitly invoking user-only `pk:commit`, `pk:pr`, or `pk:ship`, or capturing decisions (`pk:retro`)?
   - *Session pause / Handover*: Are we experiencing context window bloat or switching to a fresh chat window (`pk:checkpoint`)?

2. **Is there an active broken state?**
   - If yes: Immediately recommend `pk:debug`. Stop writing speculative code until a deterministic reproduction loop (<3 seconds) is established.

3. **Are you looking for an answer, or looking to build mental models?**
   - If learning or stuck on a concept: Activate `pk:tutor` to receive 3-tier progressive hints instead of unsolicited solution dumping.

---


## Tier 3 Subagent Delegation Detail (illustration)

When executing workflows in agentic multi-agent environments (Antigravity, Claude Code, Cursor background agents), follow `<kit>/protocols/subagent-delegation.md`:
- **Delegate to Subagents**:
  - `pk:spike`: Fan out read-only evaluation of competing frameworks concurrently in Balanced; a benchmark that must write scaffolding is a write wave and stays Turbo-gated.
  - `pk:review`: Run the Spec Fidelity and Fowler Code Smells audits in concurrent subagents — both are read-only, so Balanced allows this.
  - `pk:onboard`: Delegate deep manifest parsing and directory topology scanning.
  - Heavy exploration requiring reading >3 files or external documentation searches.
- **Retain in Main Thread**:
  - Direct user questions, clarifications, and interactive approvals.
  - Quick single-file edits (<10 lines) and syntax lookups.
  - Human-invoked git staging, atomic commits (`pk:commit`), and pull request creation (`pk:pr`) — both user-only; never auto-invoked.
  - Final architectural synthesis and invariant locking (`pk:plan`, `docs/STATE.md`).
- **Parallelism policy**: read-only fan-out (exploration, research, independent review axes) is allowed in **Balanced**; parallel **write** waves require the Turbo profile with `--turbo --experimental`, the [wave pre-flight checklist](../recipes/auto-waves-preflight-checklist.md), and worktree isolation.
- **Synthesis Mandate**: All subagents must return compact 5-15 line synthesized reports (with exact file paths and line numbers) rather than dumping raw tool scrollback into parent context.

## JIT Stack Playbook Discovery — Full Detail

- **Repository Manifest Signals**: Candidate manifests (`package.json`, `Cargo.toml`, `go.mod`, `pyproject.toml`, `render.yaml`) map to bounded playbooks in `docs/stacks/`.
- **Bounded JIT Loading**: The assistant loads **only** the candidate playbook(s) declared in `PROMPTKIT.md` (e.g. `docs/stacks/database-turso.md`).
- **Context Exclusion**: Unrelated stack playbooks (e.g. Rust playbooks in a Next.js repo) are strictly excluded to preserve token budgets.
- **Precedence Hierarchy**: Local Project Profile Overrides > Explicitly User-Invoked External Craft Skills > PromptKit Stack Playbooks > Ambient Host Skills.
  - *Explicit Craft Invocation*: When the user explicitly invokes an external craft skill for a task (e.g. Impeccable, a Taste skill, a Matt Pocock skill), that skill owns domain craft — visual direction, typography, palette, copy voice, motion, or the named engineering idiom. PromptKit neither restates that craft nor overrules its taste decisions; it retains ceremony level, risk classification, human-approval boundaries, and verification evidence.
  - *Invocation vs. Classification*: Invoking an external host skill or slash command never reclassifies work. Classification is determined strictly by the produced work (e.g. database migrations produced via a host skill remain Level 2 (Controlled) work).
  - *Gate Subordination*: Skill-specific process instructions yield to PromptKit Hard Gates (machine-verified oracle compliance, Expand-Contract data safety, secret hygiene, and milestone boundaries). Domain knowledge is preserved; process instructions yield.
  - *Namespace Collisions*: Host skills named with a `pk-*` prefix collide with PromptKit's `pk:*` text-convention triggers and shadow workflow routing. Host skills should use domain-specific names (e.g. `sql-optimizer`, not `pk-db`).

## Hierarchical Workflow Composition — Full Detail

To eliminate cognitive confusion, duplicate context loads, and conflicting instructions when a task touches multiple domains (e.g., implementing a feature while modifying database schemas and writing tests):
- **One Primary Workflow**: Exactly **one** primary lifecycle workflow owns the active turn and execution state (e.g., `pk:fix` for bug remediation, `pk:plan` for controlled planning, `pk:debug` for root-cause diagnosis).
- **Explicit Supporting Checks**: Auxiliary domain concerns do NOT launch competing primary workflows. Instead, they are declared and evaluated as modular **Supporting Checks** under the primary workflow's lifecycle:
  - *Data Safety Check*: If the primary task touches tables or columns, enforce `workflows/data.md` Expand-Contract invariants without replacing the primary workflow.
  - *Quality Gate Check*: All primary workflows terminate at `protocols/code-quality-gate.md` for machine-verified oracle compliance.
  - *Security Check*: If auth or secrets are touched, attach `workflows/auth.md` invariants as supporting constraints.
- **Sequential Orchestration**: `pk:auto` runs subordinate stages one after another (classify → plan → implement → verify → hand off), never two competing primary workflows at once. A concern that looks parallel is a Supporting Check, not a second primary.
- **Rule**: Never load multiple parallel primary workflow files in a single turn. Declare `Primary: <workflow>` and list active `Supporting Checks: [<protocol/workflow>]`.
