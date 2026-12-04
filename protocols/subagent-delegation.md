# Subagent Delegation & Parallel Execution Protocol

## Purpose
Define the operational rules for delegating engineering tasks to background subagents versus executing them in the primary conversation thread. This protocol protects the parent agent's context window from token exhaustion, minimizes hallucinations caused by context clutter, and accelerates complex tasks through parallel execution. It also draws the line between read-only fan-out, which Balanced may use freely, and parallel write waves, which stay Turbo-gated.

> **Advisory agent instruction.** This protocol directs agent behavior; there is no runtime executor behind it — CI asserts invariant text presence only. See `protocols/context-economy.md` §11 (Enforcement Boundary) for the full boundary.

---

## 1. The Context Preservation Law

```
┌─────────────────────────────────────────────────────────────┐
│                 THE CONTEXT PRESERVATION LAW                │
├─────────────────────────────────────────────────────────────┤
│ The parent agent context is precious, finite, and reserved  │
│ for high-altitude reasoning, architectural invariants, and  │
│ direct user alignment.                                      │
│                                                             │
│ High-volume exploration, file scraping, heavy test logs,    │
│ and multi-branch spikes must be offloaded to subagents.     │
└─────────────────────────────────────────────────────────────┘
```

When an agent reads dozens of files, runs large test suites, or scrapes web documentation directly in the main thread, the context window fills with low-signal noise. This results in:
- Severe token lag and slow response times.
- Instruction drift (ignoring earlier rules and non-negotiables).
- Premature context compaction and loss of nuanced decisions.

---

## 2. Delegation Decision Matrix

Evaluate your upcoming task against this triage before executing:

| Task Characteristics | Execution Target | Rationale |
| :--- | :--- | :--- |
| **Broad Codebase Survey** (inspecting >3 files or unfamiliar folders) | **Subagent** | Keeps raw file dumps out of the parent conversation. |
| **External Documentation / Web Search** (API docs, GitHub issues) | **Subagent** | Eliminates long HTML/markdown search dumps. |
| **Parallel Risk Spikes** (evaluating Library A vs Library B) | **Subagent (Parallel)** | Read-only evaluation fans out in **Balanced** and above when the host supports concurrent subagents; a benchmark that must write to the workspace is a write wave and stays Turbo-gated. |
| **Two-Axis PR Audits** (`Spec Fidelity` + `Standards & Code Quality`) | **Subagent (Parallel)**, Level 2/3 only | Independent, unbiased reviews in `pk:review`; both axes are read-only, so Balanced may run them concurrently. Eligibility is Level 2/3 (including substantial multi-subsystem PRs, which classify as Level 2+ under `workflows/route.md`); Level 0/1 default to a single reviewer in the primary context (`workflows/review.md`). |
| **Independent Verification** (Level 2/3 Controlled) | **Subagent (Single-Pass)** | Eliminates author confirmation bias; single-pass audit contract; no child-agent delegation; max 15-line synthesis. |
| **Long-Running Test / Linter Runs** (full CI simulation) | **Subagent / Task** | Prevents terminal scrollback from cluttering context. |
| **Direct User Interaction & Alignments** | **Main Thread Only** | Subagents must never prompt the human developer directly. |
| **Small Localized Edits** (<10 lines, single file tweaks) | **Main Thread Only** | Spawning a subagent introduces unnecessary latency overhead. |
| **Git Staging, Commits & PR Submission** (`pk:commit`, `pk:pr`) | **Main Thread Only** | Requires unified workspace visibility and secret verification. |
| **Strategic Architectural Decisions** (`pk:plan`, ADR writing) | **Main Thread Only** | Parent agent must lock invariants into project memory. |

After the matrix, decide one more thing: does the delegated work **write** anything? Read-only work may fan out in Balanced; write work is a wave and follows the Turbo gate below.

---

### Read-Only Parallelism (Balanced and Above)

A subagent task is **read-only** when its brief forbids tracked-file edits, mutating shell commands, installs, migrations, commits, and pushes, and requires it to return findings only. Read-only fan-out is allowed in **Balanced** and above — no Turbo profile, no `--experimental` acknowledgement, and no wave pre-flight checklist — because disjoint readers share no mutable state:

- **Allowed fan-out**: broad codebase surveys, external documentation / API research, independent review axes (`Spec Fidelity` and `Standards & Code Quality`) on Level 2/3 work, including substantial multi-subsystem PRs, which classify as Level 2+ under `workflows/route.md` — Level 0/1 keeps a single reviewer in the primary context — candidate evaluation in `pk:spike`, and option gathering during `pk:brainstorm`.
- **Disjoint read scopes**: give each child explicit allowed and excluded paths so two children never contest the same interpretation of one file.
- **Parent owns synthesis**: children return the compact 5–15 line report, and the parent alone merges findings, talks to the human, and decides.
- **No worktree, no checklist**: the isolation machinery exists for concurrent **edits**. Read-only children need neither an isolated worktree nor the wave pre-flight checklist.
- **Escalation to a write wave**: if a child discovers it must write, it stops and returns the proposed change instead of making it. The parent then promotes that work to a write wave, which requires the Turbo profile with `--turbo --experimental`, the [wave pre-flight checklist](../docs/recipes/auto-waves-preflight-checklist.md), disjoint file ownership, and worktree isolation (Pattern D).

---

## 3. The 4-Part Subagent Briefing Contract

When invoking a subagent, provide a crisp, self-contained prompt adhering to this 4-part structure:

### 1. Role & Persona
Define a specialized role with clear capabilities:
- Examples: `Codebase Researcher`, `API Contract Auditor`, `Benchmark Analyst`, `Accessibility Inspector`.

### 2. File & Directory Boundaries
Set explicit bounds so the subagent does not wander across the repo:
- Allowed paths: `src/features/billing/`, `docs/specs/`, `packages/db/`
- Excluded paths: `node_modules/`, `dist/`, `.git/`

### 3. Concrete Actionable Objective
State the precise question to answer or experiment to run:
- Good: "Find all usages of `getUserSession` and report if any call sites omit tenant ID validation."
- Bad: "Look around the codebase and check auth."

### 4. Compact Synthesis Requirement (Mandatory)
Strictly forbid raw dumps. Require the subagent to return a compact 5-15 line synthesized markdown summary:
- **Findings**: What was discovered (with exact file paths and line numbers).
- **Risks / Invariants**: What constraints must be respected.
- **Actionable Recommendation**: 1-3 concrete next steps.
- **Structured worker evidence** (for wave workers — evidence, not prose assurance):
  - `files_changed`: exact paths touched
  - `verification`: each command run with its exit code (failures reported, never summarized away)
  - `contract`: which acceptance criteria are satisfied
  - `known_risks`: explicit list, or `none`

---

## 4. Multi-Agent Coordination Patterns

### Pattern A: Parallel Research Spike (Fan-Out / Fan-In)
When running `pk:spike` to evaluate competing architectures (read-only evaluation may fan out in Balanced; a benchmark that writes scaffolding requires Turbo, otherwise run candidates sequentially in-thread):
```text
                    [ Parent Agent: pk:spike ]
                                │
                 ┌──────────────┴──────────────┐
                 ▼                             ▼
        [ Subagent 1: Drizzle ]      [ Subagent 2: Prisma ]
        - Inspect schema syntax      - Inspect schema syntax
        - Benchmark cold starts      - Benchmark cold starts
                 │                             │
                 └──────────────┬──────────────┘
                                ▼
                    [ Parent Agent Synthesis ]
                    - Compiles trade-off matrix
                    - Writes ADR to docs/adrs/
```

### Pattern B: Dual-Axis Review
Level 0/1 work defaults to a single reviewer in the primary context. For Level 2/3 work (including substantial multi-subsystem PRs, which classify as Level 2+ under `workflows/route.md`), split `pk:review` into its two canonical axes:
1. **Subagent 1 (`Spec Fidelity`)**: Compares modified files against `docs/specs/` to catch missing requirements or scope creep.
2. **Subagent 2 (`Standards & Code Quality`)**: Audits the diff against Fowler's 12 code smells (as investigation signals), security hygiene, and `DESIGN.md`.
3. **Claims-Audit Duty**: Both reviewers enumerate verifiable claims in the Task Record and PR body, re-verifying each against the diff and recorded exit codes before synthesizing findings.
4. **Parent Agent**: Merges both reports side-by-side into the final PR review.

### Pattern C: Independent Fresh-Context Verification (Level 2/3 Controlled)
When an agent writes a complex feature (relational schema changes, authentication rewiring, breaking public APIs, or release candidates), reviewing its own implementation in the same thread introduces author confirmation bias.
1. **Scope Exclusions**: Level 0 and Level 1 tasks bypass this pattern completely (0 token impact; standard single-agent review).
2. **Execution Contract**: The parent agent spawns a single fresh-context verifier subagent with *only* the Gherkin Acceptance Criteria, the fixed-point git diff, the runnable test commands with recorded exit codes and pass counts, and bounded claim excerpts from the Task Record or PR body.
3. **Claims-Audit Duty**: The verifier enumerates the provided verifiable claim excerpts from the Task Record, PR body, or release checklist, re-verifying each claim against the diff and recorded exit codes before synthesizing a verdict.
4. **Strict Bounded Caps**:
   - **Single-Pass Contract**: Verifier performs a single-pass evaluation; child-agent delegation and recursive loops are strictly forbidden. Hosts with tool/turn budgets may enforce this ceiling.
   - **Targeted Verifier Scope**: Keep context strictly bounded to Acceptance Criteria, the resolved diff, test commands with recorded evidence, and bounded claim excerpts to minimize token consumption.
   - **Concise Output Ceiling**: Max 15-line response with a concise Pass/Fail matrix and exact line references.

### Pattern D: Isolated Worktree Execution (Level 2/3 Risky Multi-File Tasks)
When a task involves high-risk multi-file refactoring, dependency upgrades, or parallel spike implementations, running edits directly in the main working tree risks dirtying the workspace and corrupting local state.
1. **Sandbox Creation**: Use PromptKit's zero-dependency isolation script from the resolved kit root (`<kit>` — see Kit-Root & Storage-Mode Convention in `protocols/setup.md`):
    - Windows: `<kit>/scripts/isolate-worktree.ps1 create <task-id>`
    - Linux/macOS: `<kit>/scripts/isolate-worktree.sh create <task-id>`
2. **Isolated Execution**:
   - The subagent or developer operates entirely inside `.worktrees/<task-id>`, backed by a dedicated branch (`worktree/<task-id>`).
   - Run tests, compile artifacts, and verify criteria in isolation.
3. **Reconciliation & Cleanup**:
   - Once verification passes, prepare verification results and the reconciliation command for the human operator:
     - Linux/macOS: `<kit>/scripts/isolate-worktree.sh merge <task-id>`
     - Windows: `<kit>/scripts/isolate-worktree.ps1 merge <task-id>`
   - Execution of the merge helper is strictly reserved for the human operator per `protocols/code-quality-gate.md` (the AI assistant must never execute a merge).
   - Once the human merges or completes review, clean up the scratch worktree:
     - Linux/macOS: `<kit>/scripts/isolate-worktree.sh remove <task-id>`
     - Windows: `<kit>/scripts/isolate-worktree.ps1 remove <task-id>`
   - The parent project `.gitignore` automatically excludes `.worktrees/` to prevent untracked leakage.

---

## 5. Tiered Model Specialization & Lightweight Cognition

Frontier reasoning models are computationally expensive and context-sensitive. Burning frontier reasoning context on trivial classification, file scraping, or git diff parsing accelerates token exhaustion and causes instruction drift.

PromptKit OS structures multi-agent work into two distinct cognitive tiers:

| Cognitive Tier | Target Model Class | Workloads | Guiding Rule |
| :--- | :--- | :--- | :--- |
| **Tier 1: Fast / Cheap / Non-Autoregressive** | Lightweight models (`flash`, `flash_lite`, Haiku, 4o-mini) or single-pass classification tools (e.g., Laya System 1) | Intent classification, initial intake triage, broad repository scraping, git diff inspection, test failure log triage, and pre-grill question structuring | **Offload early, offload cheaply.** Never use frontier tokens to parse raw terminal scrollback or classify routine user intent. |
| **Tier 2: Frontier / High-Reasoning** | Frontier reasoning models (`pro`, Claude Sonnet/Opus, GPT-4o/o1) | Architectural planning (`pk:plan`), delicate invariant-preserving refactoring (`pk:fix`), cryptographic/security reviews, and multi-file code synthesis | **Reserve for synthesis and code changes.** The parent agent retains Tier 2 context exclusively for high-altitude reasoning and user alignment. |

### Architectural Boundary: No Embedded Model Routing
While PromptKit OS strongly prescribes **tiered cognition as an engineering discipline**, it deliberately **does not hardcode model provider names or routing APIs into its contracts** (names in the table above appear solely as illustrative examples of cognitive capability classes).
- Model selection and routing are owned by the **host runtime** (e.g. IDE model pickers, harness config, or subagent tool arguments like `Model: 'flash'`).
- PromptKit OS provides the **role contracts, file boundaries, and token budgets** that make tiered delegation safe and effective across any host.

---

## 6. Failure Recovery & Timeout Handling

- If a subagent returns incomplete information or encounters a tool error, do not spawn another subagent blindly.
- Inspect the subagent's returned error message.
- If the task is small, execute the remaining check directly in the main thread.
- If the task is still large, refine the briefing prompt with narrower file boundaries and re-invoke once.
