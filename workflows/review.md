# Review Workflow (Two-Axis Senior Code & Architecture Review)

> **Developer-friendly review guide:** A **Required** field or report section must be completed before the review can be considered complete. **Optional** evidence may be recorded when it exists; **Not applicable** means the concern does not apply and should say why. A **fixed point** is the exact baseline revision used for the comparison, and the two axes are independent: **Spec Fidelity** asks whether the requested behavior was implemented, while **Standards & Code Quality** asks whether it was implemented safely and maintainably. Keep findings concise and reproducible by naming the file/section, observed risk, and next action. **Example:** `src/auth.ts:42 - [IMPORTANT] missing authorization check - add the role guard and rerun the focused test`.
>
> **Acronym guide:** `PR` means Pull Request; `OWASP` means the Open Worldwide Application Security Project; `a11y` means accessibility; and `YAGNI` means You Aren't Gonna Need It. These terms explain the existing review language and do not create approval, merge, release, deployment, or rollback authority.

## Fast Shorthand
Trigger anytime with: `pk:review`

## Mission
Conduct a thorough, multi-dimensional Senior/Staff Software Engineer review on uncommitted changes, branches, or PR diffs.

Review across **two orthogonal axes**:
1. **Spec Fidelity**: Does the change faithfully implement what the issue, PR, or user spec requested without scope creep or missed constraints?
2. **Standards & Code Quality**: Does the change adhere to documented project standards (`PROMPTKIT.md`, active `docs/stacks/` playbooks), OWASP security, Fowler smell investigation heuristics, applicable performance/accessibility rules, and zero accidental data loss?

## Canonical Review Report

`pk:review` owns one durable two-axis report at `docs/reviews/<review-slug>.md`. The report has the immutable identity `REVIEW-<review-slug>` and exposes that identity as an explicit `<a id="REVIEW-<review-slug>"></a>` anchor immediately before its heading.

### Review Record Metadata

- **Review ID [Required]**: `REVIEW-<review-slug>`
- **Review Status [Required]**: `draft | complete | superseded`
- **Resolved Diff Reference [Required]**: `[non-empty fixed-point diff link or revision]`

The report remains the sole home for review findings and the recommendation-only Simplification Audit; keep that audit inside the existing two-axis report and write the exact result `No Simplification Candidates found` when no defensible candidate exists. Do not create a separate simplification authority or use the untracked `semantic-review/` directory as a canonical path.

From a Task Record, link the report with `[REVIEW-<review-slug>](../reviews/<review-slug>.md#REVIEW-<review-slug>)`; from another directory, use the relative path to `docs/reviews/<review-slug>.md`. A same-file link uses `[REVIEW-<review-slug>](#REVIEW-<review-slug>)`. Link the report to the canonical Task Record when reviewing Level 2 (Controlled) or Level 3 (Release-Critical) Work. Level 0 and Level 1 reviews do not require a formal Task Record link. A review report records findings and recommendations only; it does not edit source or authorize commit, merge, release, deployment, rollback, or other remote actions.

---

## Why Two Axes?
A pull request can fail in two completely distinct ways:
- **Standards Pass, Spec Fail**: Code conforms to all lint rules, architectural patterns, and type constraints, but implements the wrong business behavior or omits critical edge cases.
- **Spec Pass, Standards Fail**: Code implements every requested feature, but introduces code smells, security vulnerabilities, or performance regressions.

Reporting them separately ensures neither axis masks the other.

---

## Mandatory Pre-Flight Guardrails

### 1. Diff Baseline & Review Mode Pinning
Explicitly select and document one of three distinct review modes before reviewing. The resolved review diff and changed-file list must be carried through all downstream diagnostics filtering and verifier inputs without altering index state:

- **Branch / PR Review Mode (Committed feature branch against base)**:
  - **Scope**: Committed branch commits against the merge-base.
  - **Inspection**:
    ```bash
    git rev-parse <fixed-point>                    # Confirm reference exists (e.g. main, origin/main, HEAD~3)
    git diff <fixed-point>...HEAD                  # Extract three-dot comparison against merge-base
    git log <fixed-point>..HEAD --oneline          # Inspect commit history
    ```
  - **Resolved Diff**: `git diff <fixed-point>...HEAD`
  - **Resolved Files**: `git diff <fixed-point>...HEAD --name-only`
  - **Synthetic-base preflight (read-only)**: run `scripts/check-synthetic-base.sh` / `.ps1` before resolving the fixed point. `REFUSE` means `HEAD` is a synthetic workspace commit and the diff would be meaningless — return to the carrying branch or rebase onto a real branch tip first. A detached real commit reports `UNKNOWN` and proceeds. Never derive a base from a synthetic workspace commit ([`docs/MAXIMS.md`](../docs/MAXIMS.md)).

- **Staged Changes Review Mode (Index before commit)**:
  - **Scope**: Index contents only; strictly excludes unstaged edits and unselected or untracked files.
  - **Inspection**:
    ```bash
    git diff --cached                              # Extract staged changes ready for commit
    ```
  - **Resolved Diff**: `git diff --cached`
  - **Resolved Files**: `git diff --cached --name-only`

- **Working Tree / Uncommitted Review Mode (Working directory edits)**:
  - **Scope**: Staged plus unstaged tracked contents, plus explicitly scoped untracked files.
  - **Inspection**:
    ```bash
    git diff HEAD                                  # Extract all uncommitted (staged + unstaged) tracked changes
    git status -s                                  # Inspect untracked files to identify explicitly scoped additions
    ```
  - **Resolved Diff**: `git diff HEAD` (supplemented with diffs of explicitly scoped untracked files)
  - **Resolved Files**: `git diff HEAD --name-only` plus explicitly scoped untracked files

> [!NOTE]
> When reviewing uncommitted changes directly on `main` or an active working tree, running `git diff main...HEAD` produces an empty diff. Explicitly select `staged` or `working-tree` mode and carry its resolved diff and file list into downstream diagnostics and verifier stages. Never alter or reset the git index during review. If the selected baseline produces an empty diff and no untracked files exist, halt and clarify the target revision before continuing.

### 2. Accidental Data Loss Audit (STOP AND VERIFY)
> [!CAUTION]
> **MANDATORY BLOCKING AUDIT**: Review every migration, script, and database call for irreversible data loss.
>
> Any finding matching the following criteria is automatically flagged as **🚨 [BLOCKING]**:
> - **Destructive Migrations**: `DROP TABLE`, `DROP COLUMN`, `TRUNCATE`, or destructive type alterations without a backward-compatible, multi-phase migration strategy (Expand-Contract Pattern).
> - **Unbounded Deletions**: SQL `DELETE` without a strict `WHERE` clause, or bulk cascade deletions missing soft-delete flags.
> - **Filesystem & Cloud Storage Destruction**: Un-versioned object deletions (`rm -rf`, bucket purge scripts) without backup confirmation.
> - **Hard Resets**: In-code process automation running destructive Git resets or database purges.

### 2a. Pull Diagnostics Evidence (Optional, Read-Only)
> Gated on `./PROMPTKIT.md` Section 5a (`LSP Enabled: true`, or `Evidence Source: tsc-cli`). When `LSP Enabled` is `false` or `not measured`, skip this step silently and rely on the Axis 2 standards audit — never block the review on missing diagnostics. Lite profile (`lsp: disabled` default) skips this step with zero token overhead.

1. Run the project's typecheck/lint commands from `PROMPTKIT.md` Section 3 with machine-readable output:
   ```bash
   pnpm tsc --noEmit --pretty false          # or: npx tsc --noEmit --pretty false
   biome check --json .                      # or: eslint --format json .
   ```
   > [!NOTE]
   > In **Staged Changes Review Mode**, CLI diagnostics execute against live filesystem contents rather than the index snapshot. If unstaged modifications exist (`git diff --name-only` is non-empty), live CLI diagnostics must not be attributed to staged changes unless run against an isolated index snapshot (e.g. temporary worktree or checkout) without altering the user's index. When an isolated staged snapshot is unavailable and unstaged modifications exist, skip CLI diagnostics and record them as `not measured`, relying on the Axis 2 standards audit.

2. Filter diagnostics first to `$REVIEW_FILES` matching the selected review mode (`git diff <fixed-point>...HEAD --name-only` for branch, `git diff --cached --name-only` for staged, or `git diff HEAD --name-only` plus explicitly scoped untracked files for working-tree), then narrow citations to **changed hunk line ranges** (`@@ ... +<start>,<count> @@`) rather than whole-file membership. Only diagnostics whose `file:line:col` falls inside the changed hunks belong in `### Diagnostics Evidence`; diagnostics on untouched lines of modified files are pre-existing unless the patch changed a referenced signature, type, or import causing them — never attribute pre-existing untouched-line errors to the patch under review. In staged review mode, confirm cited diagnostics reflect the staged snapshot rather than live unstaged edits. Out-of-diff-file diagnostics belong to other changes — never cite them.
3. Map severity: `error` → `🚨 [BLOCKING]`, `warning` → `⚠️ [IMPORTANT]`, `info`/`hint` → `💡 [SUGGEST]`.
4. Cap injected evidence at 2 compact code blocks (<150 lines total); when the CLI emits only single-line output, cite the single line.
5. Diagnostics are read-only evidence: never auto-fix. Values not produced this turn are recorded as `not measured`.

### Controlled & Release-Critical Work Traceability Preflight

Before applying the two-axis review for Level 2 (Controlled) or Level 3 (Release-Critical) Work, validate the evidence without creating or repairing it:

- Confirm the Task ID/specification and canonical `docs/tasks/<task-id>.md` record match the reviewed branch and execution scope.
- Confirm the Task Record state, active-task ownership, allowed transitions, changed-file scope, stable `AC-*` results, verification/CI evidence, and current revision.
- Confirm blockers, Scope Change Records, Exception Records, Checkpoint/Handoff Records, and receiver validation are complete where applicable.
- Treat stale handoffs, unresolved blockers, illegal transitions, scope violations, missing completion evidence, and revision mismatches as review findings. Route them through the existing severity framework; do not silently repair records or create a third review axis.
- A passing validator, checkpoint, or CI job supports traceability only. It is not code-review approval, merge approval, release approval, or authorization for remote actions.

QA/Reviewer records stale or inconsistent execution evidence as findings in the existing severity framework, links review evidence to the Task Record, and does not silently repair records or create a third review axis. Review findings do not become release approval; the Release Coordinator remains the owner of release evaluation.

---

## Review Severity Framework

```
┌─────────────────────────────────────────────────────────────┐
│                 REVIEW COMMENT SEVERITY TIERS               │
├───────────────┬─────────────────────────────────────────────┤
│ 🚨 [BLOCKING]  │ Data loss risk, security vulnerability,     │
│               │ broken spec contract, race condition, or    │
│               │ broken build/test. Must be fixed before PR. │
├───────────────┼─────────────────────────────────────────────┤
│ ⚠️ [IMPORTANT]│ Performance degradation, missing error case,│
│               │ poor test coverage, code smell, or a11y bug.│
├───────────────┼─────────────────────────────────────────────┤
│ 💡 [SUGGEST]  │ Architectural elegance, idiomatic refactor, │
│               │ DX improvement, or naming clarity.          │
├───────────────┼─────────────────────────────────────────────┤
│ 👏 [PRAISE]   │ Clean pattern, great test, or clever design. │
└───────────────┴─────────────────────────────────────────────┘
```

---

## Evaluation Axes

> [!TIP]
> **Subagent Delegation & Verification Scope (`protocols/subagent-delegation.md`)**:
> - **Level 0 & Level 1**: Default to a **single reviewer in the primary context** (bypass fresh-context subagent delegation for zero extra token overhead).
> - **Level 2 & Level 3 (or substantial multi-subsystem PRs)**: Delegate Axis 1 (Spec Fidelity) and Axis 2 (Standards & Code Quality) to concurrent subagents, or invoke the bounded Fresh-Context Verifier Subagent below when reviewing self-authored changes. Both reviewers inherit the **Claims-Audit duty**: re-verifying task-record, PR-body, and doc claims against the resolved diff and recorded exit codes before synthesizing findings. A conditional **security-lens third reviewer** is strictly trigger-based (spawned only when auth, schema, or permission files are touched — never a standing reviewer). Review reports remain recommendation-only and create no approval, merge, release, deployment, or rollback authority.

### Axis 1: Spec Fidelity Review
Review the diff against the originating specification, issue description, or PR requirements:
- [ ] **Missing Requirements**: What requirements did the spec ask for that are omitted or only partially implemented?
- [ ] **Scope Creep**: Does the diff include unasked-for behavior, speculative abstractions, or unrelated changes?
- [ ] **Flawed Implementations**: Which requirements look implemented on the surface, but fail boundary conditions, error flows, or business rules?

---

### Axis 2: Standards & Code Quality Review

Use [`templates/code-review-checklist.md`](../templates/code-review-checklist.md) (Spec Fidelity + Standards & Code Quality checklist) as a stack-conditional pass aid — it guides the pass without replacing the two-axis report format below.

Audit the diff against documented project standards (`PROMPTKIT.md`, active `docs/stacks/` playbooks, `CODING_STANDARDS.md`, `DESIGN.md`), using the **Martin Fowler Code Smell Heuristics** below as investigation signals.

#### Martin Fowler Code Smell Heuristics (Investigation Signals)
> Treat code smells as **investigation signals, not automatic defects or mandatory refactors**. Cite a smell only when the diff demonstrates concrete maintenance, readability, coupling, or correctness harm; do not demand refactoring for stylistic symmetry alone.

1. **Mysterious Name**: Identifier obscures intent → *Investigate*: confirm whether surrounding context clarifies it or renaming prevents misuse.
2. **Duplicated Code**: Near-identical logic across hunks → *Investigate*: extract a shared helper only when semantics truly match and drift risks bugs.
3. **Feature Envy**: Function reaches heavily into another module's internals → *Investigate*: check whether moving logic near the owning data reduces coupling.
4. **Data Clumps**: Same 3+ parameters travel together repeatedly → *Investigate*: consider a cohesive parameter object if call sites keep growing.
5. **Primitive Obsession**: Raw strings/numbers for constrained domain concepts → *Investigate*: use enums, sum types, or value types where invalid states cause real bugs.
6. **Repeated Switches**: Same type/status branching duplicated across files → *Investigate*: centralize dispatch or polymorphism if new variants frequently miss branches.
7. **Shotgun Surgery**: One logical change scatters edits across unrelated files → *Investigate*: verify whether co-locating cohesive rules is warranted.
8. **Divergent Change**: One module changes for multiple unrelated reasons → *Investigate*: split along responsibility boundaries when changes conflict.
9. **Speculative Generality**: Unused hooks, flags, or abstractions added for unrequested futures → *Investigate*: inline or delete unexercised indirection (YAGNI).
10. **Message Chains**: Deep dereferencing walks (`a.b().c().d()`) → *Investigate*: encapsulate behind a clear boundary if callers couple to internal structure.
11. **Middle Man**: Wrapper delegates every call unchanged → *Investigate*: remove if it adds no boundary, translation, or decoupling value.
12. **Refused Bequest**: Subtype overrides or ignores most inherited contract → *Investigate*: prefer composition when inheritance leaks invalid assumptions.

#### The 6 Core Technical Pillars (Stack-Aware)
> **Stack-First Rule**: Prioritize `PROMPTKIT.md` and active `docs/stacks/` playbooks before applying general heuristics. Stack-specific concerns (database migrations, runtime schema validators, frontend rendering/bundles, browser UI accessibility) apply only when the reviewed diff touches that stack or runtime surface; otherwise mark `N/A - <reason>`.

- **Architecture & Cohesion**: Single responsibility, clean module boundaries, minimal coupling aligned with project conventions.
- **Correctness & Concurrency**: Cancellation/race protection appropriate to the runtime (e.g., `AbortController` in JS/TS, `context.Context` in Go, cancellation tokens or timeouts in async runtimes), unhandled error/rejection safety, atomic state updates.
- **Security & Safety**: Boundary input validation via the project's native mechanism (e.g., Zod/Valibot in TS, Pydantic in Python, typed decoders in Go/Rust), parameterized queries (when DB queries exist), output escaping/sanitization (when rendering HTML/Markdown/templates), secret/PII redaction.
- **Performance & Resources**: Eliminated N+1 queries and indexed lookups (when DB queries exist), bounded hot-path work/allocations (e.g., memoized UI computations or bundle splitting when frontend components exist), teardown of listeners, timers, handles, and connections.
- **Accessibility (a11y) & UX** *(when user-facing UI or interactive frontend surfaces exist; otherwise `N/A - no UI surface`)*: WCAG 2.2 AA compliance, semantic markup or native platform controls, keyboard navigation, visible focus indicators, accessible labels.
- **Testing & Observability**: Tests asserting observable behavior at the real seam, failure-mode test cases, structured logging with correlation/request context where applicable.

---

## Review Report Output Format

> **Compactness rule (L0/L1 vs L2/L3)**: L0/L1 reviews keep this format compact — mark `## Claims & Docs Reconciliation` as `N/A - Level 0/1 review` (or omit it) and collapse empty Axis subsections to a single `None detected.` / `N/A - <reason>` line. Do not add numerical scores or turn L0/L1 reviews into an 11-section dossier.

```markdown
<a id="REVIEW-<review-slug>"></a>
# Senior Code Review: <PR Title or Feature Name>

## Review Record Metadata
- **Review ID [Required]**: `REVIEW-<review-slug>`
- **Review Status [Required]**: `draft | complete | superseded`
- **Resolved Diff Reference [Required]**: `[non-empty fixed-point diff link or revision]`

## Executive Summary
- **Review Recommendation**: [READY FOR HUMAN DECISION | CHANGES RECOMMENDED | DISCUSSION REQUIRED | INCOMPLETE]
- **Fixed Point Baseline**: `git diff <base>...HEAD` (<N> files changed, +<X> / -<Y>)
- **Spec Fidelity**: [Clean Match | Scope Creep Detected | Missing Requirements]
- **Technical Standards**: [High Quality | Minor Signals | Blocking Issues Found]

## Scope & Inspection
- **Review Mode**: `[branch | staged | working-tree]`
- **Inspected Scope**: `[files, diffs, specs, and artifacts inspected]`
- **Excluded Scope**: `[e.g. untracked/unstaged files excluded in staged mode, or none]`
- **Read-Only Integrity**: `Zero source or git-index edits performed during review`

## Verification & Existing Evidence
*(Required. Distinguish executed commands, retrieved CI/log evidence, historical prior-revision evidence, and unmeasured items. Keep functional/test-suite pass separate from performance or non-functional targets.)*

| Command / Evidence | Revision SHA | Result | Scope | Provenance |
|---|---|---|---|---|
| `pnpm test` | `<sha>` | `42 passed, 0 failed` | `unit + integration` | `executed this review` |
| `CI lint workflow` | `<sha>` | `passed` | `repo lint` | `CI/log retrieved` |
| `Performance / latency target` | `N/A` | `not measured` | `non-functional target` | `not run` |

*(Allowed Provenance values: `executed this review | CI/log retrieved | historical | not run | not applicable`)*

*(Conditional for material goal/research claims: verify evidence, revision/scope, and goal/principle applicability; flag unsupported success/performance claims, unresolved assumptions, contradictions, and recommendations presented as approvals.)*

*(Conditional for goal/outcome claims: keep implementation/functional acceptance separate from goal achievement; treat a pending external outcome as pending only when it is outside approved acceptance criteria; flag any silent waiver of explicitly required outcome measurement and any unverified outcome claim.)*

## Claims & Docs Reconciliation
*(Required for Level 2 / Level 3; record `N/A - Level 0/1 review` for L0/L1.)*
- **Task Record / PR Claims**: `[Verified against diff & exit codes | Discrepancy: <detail> | N/A - Level 0/1 review]`
- **Goal & Research Claims (conditional)**: `[Verified against evidence/revision/scope | Discrepancy: <detail> | N/A - no material claim]`
- **Documentation Sync**: `[Docs/specs match implementation | Drift found: <detail> | N/A]`

---

## Axis 1: Spec Fidelity
*(Review against originating issue / technical specification)*

### Missing / Partial Requirements
- **`docs/specs/feature-x.md:L42`**: Missing rate-limiting fallback on tier downgrade.
  - *Detail*: Spec mandates a 429 response with `Retry-After`, but current implementation silently drops the request.

### Scope Creep / Unrequested Behavior
- None detected.

### Implementation Discrepancies
- **`src/services/billing.ts:L88`**: Discount calculation applies before tax instead of after.

---

## Axis 2: Standards & Code Quality
*(Review against project standards, OWASP, stack playbooks, and data safety)*

### 🚨 [BLOCKING]
- **`prisma/migrations/20260906_drop_user_column/migration.sql:L3`**: Irreversible column drop.
  - *Risk*: `DROP COLUMN phone_number` without an Expand-Contract transition will break rolling zero-downtime deployments.
  - *Required Fix*: Retain column as nullable/deprecated until next major deployment.

### ⚠️ [IMPORTANT]
- **`src/hooks/useProjectFilter.ts:L34`**: [Repeated Switches / Race Condition]
  - *Finding*: Filter triggers asynchronous fetch without cancellation (`AbortController`). Rapid filter clicks cause stale resolution.
  - *Remedy*: Pass `signal` to fetch client.

### Diagnostics Evidence (Optional — from Step 2a)
- **Evidence Source**: `tsc-cli | biome-cli | eslint-cli | lsp-mcp | not measured`
- Only rows whose `file:line:col` falls inside the fixed-point diff hunks; otherwise record `not measured`. Pre-existing errors on untouched lines do not belong here. Severity mapping: `error` → 🚨 [BLOCKING]; `warning` → ⚠️ [IMPORTANT]; `info`/`hint` → 💡 [SUGGEST].

| Location | Severity | Source | Message |
|----------|----------|--------|---------|
| `src/foo.ts:42:5` | 🚨 [BLOCKING] | tsc-cli | `Property 'x' does not exist on type 'Y'.` |

### 💡 [SUGGEST]
- **`src/components/UserBadge.tsx:L12`**: [Primitive Obsession]
  - *Finding*: Role passed as raw string `string` across validation boundaries.
  - *Remedy*: Use `UserRole` enum or branded union type if invalid roles have caused or risk downstream bugs.

### 👏 [PRAISE]
- **`src/lib/auth/token.ts:L55`**: Flawless timing-safe buffer comparison preventing timing attacks.
```

---

## Simplification Audit

The Simplification Audit is a recommendation-only section inside this existing `pk:review` report. It is not a third review workflow, severity axis, execution authority, or replacement for the Spec Fidelity and Standards & Code Quality axes.

### Audit Trigger and Record

Run this section only after the mandatory pre-flight, including a resolved fixed-point baseline, and only when the resolved diff is non-empty. If the diff is empty or the baseline is unresolved, stop the review and resolve the baseline; do not record a successful no-candidate result for an empty diff.

- **Review ID [Required]**: `REVIEW-<review-slug>`
- **Audit Status [Required]**: `draft | complete | superseded`
- **Resolved Diff Reference [Required]**: `[fixed-point revision or link]`
- **Audit Result [Required]**: `Candidate(s) recorded | No Simplification Candidates found`
- **Authority [Required]**: `pk:review`; the report remains the sole home for findings and recommendations

Inspect the resolved diff for behavior-preserving opportunities supported by concrete evidence. Record only candidates classified as one of:

- `deletion`
- `consolidation`
- `inlining`
- `control-flow reduction`

Do not duplicate the existing review axes or Fowler smell heuristics. An unsupported cleanup idea, a speculative refactor, or an item without preservation evidence and a verification path is not a Simplification Candidate.

### Simplification Candidate Record

For each defensible candidate, expose the exact immutable ID as an anchor immediately before the candidate heading:

<a id="SIMPLIFICATION-REVIEW-<review-slug>-001"></a>
#### Simplification Candidate: `SIMPLIFICATION-REVIEW-<review-slug>-001`

- **Candidate ID [Required]**: `SIMPLIFICATION-REVIEW-<review-slug>-<nnn>`
- **Classification [Required]**: `deletion | consolidation | inlining | control-flow reduction`
- **Affected Location [Required]**: `[File path and symbol, section, or line range]`
- **Diff Evidence [Required]**: `[Specific fixed-point diff hunk or linked review evidence]`
- **Behavior-Preservation Condition [Required]**: `[Observable behavior, contract, invariant, or compatibility condition that must remain true]`
- **Risk [Required]**: `[Risk if the recommendation is applied]`
- **Verification Action [Required]**: `[Test, check, review, or other evidence required before accepting the recommendation]`
- **Recommendation [Required]**: `[Behavior-preserving simplification recommendation for a human owner to consider]`

A candidate is valid only when every required field is supported by the resolved diff and has a verification action. The audit records a recommendation only: it does not edit, delete, stage, commit, approve, change review severity, trigger cleanup work, or authorize merge, release, deployment, rollback, or another remote action.

### No-Candidate Result

When the resolved, non-empty diff contains no defensible candidate, record exactly:

`No Simplification Candidates found`

Candidate-only fields are `N/A - no defensible candidate` only with that explicit result. Do not invent cleanup ideas to populate the section. A passing audit, validator, checkpoint, or CI result is evidence only and does not approve an implementation change.

---

## Independent Fresh-Context Verification (Level 2 & 3 Work)

When an agent reviews code it authored within the same conversation, it faces cognitive confirmation bias (assuming edge cases, null boundaries, and negative flows were naturally satisfied).

For **Level 2 (Controlled)** and **Level 3 (Release-Critical)** Work, the lead agent should delegate the two-axis audit to a dedicated **Fresh-Context Verifier Subagent** ([`protocols/subagent-delegation.md`](../protocols/subagent-delegation.md)):

1. **Scope Exclusions (Zero Overhead)**:
   - **Level 0 & Level 1**: **Bypassed completely (0 extra tokens)**. Single-agent review remains standard for localized fixes, small components, and everyday tasks.
   - **Level 2 & Level 3**: Invoked before final PR submission for relational schema changes, auth rewires, breaking public API modifications, or release candidates.
2. **Verifier Briefing Inputs**:
   - The verifier subagent receives *only*:
     - The target Gherkin Acceptance Criteria (`AC-*`) from `docs/tasks/<task-id>.md` or RFC spec.
     - The resolved mode-appropriate review diff (`$REVIEW_DIFF` matching `$REVIEW_MODE`: branch `git diff <baseline>...HEAD`, staged `git diff --cached`, or working-tree `git diff HEAD` plus scoped untracked files).
     - Bounded excerpts from `PROMPTKIT.md` and active `docs/stacks/` playbooks governing the touched surfaces.
     - The automated test runner commands and recorded execution evidence (exit codes, pass counts).
     - Bounded claim excerpts from the Task Record, docs, or draft PR body to be verified.
3. **Claims-Audit Duty**:
   - Re-verify the provided claim excerpts against the resolved diff and recorded test exit codes before synthesizing findings.
4. **Strict Bounds & Token Caps**:
   - **Single-Pass Contract**: Perform a single-pass audit; child-agent delegation and background iteration loops are strictly forbidden. Hosts capable of enforcing tool/turn budgets should apply them.
   - **15-Line Synthesis**: Output is capped at a 15-line Pass/Fail matrix with file/line references for missing edge cases.
   - **Targeted Verifier Scope**: Input is strictly bounded to the target Acceptance Criteria, mode-appropriate review diff, active stack/project standards, test commands with recorded execution evidence, and bounded claim excerpts; returns a concise synthesis, preventing expensive multi-turn downstream debugging.

### Aggregate Round Accounting (all review lanes, not only the final verifier)

The bounded final verifier above caps one lane's single pass; it does not bound repeated work across the review lanes or across the task. Round accounting is owned by `protocols/code-quality-gate.md` (referenced, not duplicated) and applies to every lane here.

- **A round is** one full review → remediate → re-verify cycle over the whole task. Findings that arrive *after* a green verification — a second Spec Fidelity pass, a reopened Standards axis, a simplification audit on new code — consume a round from the same total.
- **Default 6 rounds per task**, configurable by a human in the Task Record; the counter is durable across compaction, handoff, and debug detours. A passing lane clears the consecutive-failure counter only; it never resets the total.
- **Consolidate before fixing**: merge a round's independent findings into one remediation pass, then rerun only the lanes whose inputs changed or whose concerns are unresolved.
- **Evidence provenance**: reused evidence keeps its exact revision and coverage binding and is labeled historical. Never present reused or prior-round evidence as a current-turn green verification result.
- **On exhaustion**: checkpoint the unresolved findings and gathered evidence, state the required human action, and stop — incomplete findings stay open and no gate is bypassed or waived.
- **No speed claim**: repeated-work counters are separate from tool/network/model latency; claim no improvement without comparable recorded measurements.

---

## Socratic Debrief & Next Steps
1. Guide the author on resolving `🚨 [BLOCKING]` items first.
2. Confirm follow-up fixes pass the Quality Gate in `<kit>/protocols/code-quality-gate.md` before human merge or release decision.

---

## Completion Criteria
- Dual-axis evaluation completed (Spec Fidelity vs. Standards & Code Quality) against a resolved, non-empty fixed-point diff, with the Simplification Audit recorded.
- Durable report saved to `docs/reviews/<review-slug>.md` with `<a id="REVIEW-<review-slug>"></a>`, `Review ID`, `Review Status`, `Resolved Diff Reference`, and `Review Recommendation` (never `Approved`).
- Required `Scope & Inspection` summary, `Verification & Existing Evidence` provenance table (recording `not run`, `not applicable`, or `not measured` honestly), and `Claims & Docs Reconciliation` (for L2/L3) completed.
- Every observed `🚨 [BLOCKING]` issue is documented with location, risk, and required fix, and any cited code-smell signal is backed by concrete diff evidence of maintenance or correctness harm (review completion means the audit and durable report are complete — even when blocking findings remain open or verification tests fail/were not run).


---

## Related References
- Canonical workflow navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md)
