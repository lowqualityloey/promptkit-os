# Task Record: W2.1b Batch 1 governance remediation (directive risk-first wording, Git-availability clause, dual-shell regressions)

<a id="TASK-2026-12-22-w2-1b-batch1-governance-remediation"></a>

## 1. Identity and Authority

- **Record Type**: `Task Record`
- **Created**: `2026-12-22 05:55 UTC`
- **Task ID**: `TASK-2026-12-22-w2-1b-batch1-governance-remediation`
- **Ceremony Level**: `Level 2 (Controlled)`
- **PromptKit Adaptation Profile**: `none`
- **Specification**: `~/.local/state/promptkit/w2-batch1/BATCH1-REMEDIATION-DESIGN-REV3.md` (independently reviewed and conditionally approved; RV cohort reference: the implementation revision delivered by this record, superseding the Rev 2 reference in earlier design revisions)
- **External Reference (Optional)**: `#607 (kept open; no issue mutation authorized)`
- **Owner / Actor**: `Saffron (coordinator/operator agent), supervised by loey (maintainer)`
- **Execution Scope**: `Isolated worktree .worktrees/w2b1-remediation (detached) at verified origin/main e86744f0d9cdc469ad11259ac8b2df2239dc38d7, which is also the frozen Batch 1 fixture baseline; original checkout and all pre-existing unrelated modifications preserved`
- **Approval Boundary**: `Uncommitted implementation pass only. No commit, push, issue creation/mutation, PR, merge, global configuration change, personal host inspection, live authentication, quota consumption, RV session, Batch 2, W2.2/W2.3 execution, Wave 3, tagging, publishing or release preparation.`

## 2. Objective and Boundaries

- **Objective**: Apply the approved Rev 3 governance remediation to the directive templates and code-quality-gate protocol in an isolated worktree, with dual-shell behavioral-contract regressions and observable ordering-contract tests, leaving a complete uncommitted reviewable patch for independent review.
- **In Scope**:
  - `templates/agent-directive-template.md` — approved Rev 3 Balanced L2/Escalate replacement lines (single-line discipline).
  - `templates/agent-directive-lite-template.md` — Lite L-A replacement line.
  - `protocols/code-quality-gate.md` — item 8 Git-availability clause (linked worktrees and nested repositories preserved).
  - `scripts/tests/run-behavioral-contract-tests.sh` and `scripts/tests/run-behavioral-contract-tests.ps1` — Scenario BG regressions (textual-policy class) and Scenario BH ordered-event regressions (synthetic contract evidence with mutation proofs; not live host enforcement).
  - `CHANGELOG.md` — accurate Unreleased entry (behavior-surface gate).
  - `docs/BENCHMARKS.md` — a NEW appended pre-commit remediation measurement entry; ALL historical rows (including 553cd4b W1.2 and 7508b3c disclosures) preserved byte-for-byte; new figures NOT associated with any older committed anchor; two-commit provenance strategy retained with the implementation SHA explicitly PENDING (not fabricated).
  - `docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md` — this Task Record.
- **Explicit Non-Goals**:
  - Deterministic router (`pk-route.sh`/`.ps1`) remediation — separate optional track; known incorrect P01/P03 router outputs are NOT encoded as desired behavior.
  - Production enforcement of the L2 ordering contract (validator instrumentation or record-schema changes) — deferred to a separately designed track per independent review P0-B; this record ships synthetic regression evidence only.
  - Historical Task Record edits, diagnostic suppression, exception lists, or CI weakening (P0-A: none performed).
  - `workflows/route.md`, frozen collector/reducer, Batch 1 fixtures, first prompts, strict token budgets, global configuration.
  - Any commit, push, PR, issue mutation, live session, RV execution, Batch 2, W2.2/W2.3, Wave 3, tag, publish, release.
- **Dependencies**: `Independent review approval of BATCH1-REMEDIATION-DESIGN-REV3 (granted conditionally); maintainer authorization message for this uncommitted pass.`
- **Risk**: `Medium` — directive wording changes are behavior-surface and budget-gated; mitigated by strict token gates, tokenizer delta, dual-shell contract suites, and single-line discipline verification.
- **Verification Condition**: `Affected dual-shell gates green in the worktree (strict token budgets, tokenizer delta, behavioral contracts, execution-control fixtures, router suites unchanged, ceremony/per-task/Turbo measurement, reference validation, changelog/benchmark provenance checks as applicable to an uncommitted tree), with expected pre-commit provenance limitations reported separately from genuine failures.`

## 3. Acceptance Criteria

- [x] **AC-1**: Balanced directive carries the approved Rev 3 L2 and Escalate lines verbatim, single-line discipline preserved, strict budget PASS (≤2425).
  - **Result**: `Pass`
  - **Evidence**: `measure-tokens.sh: BALANCED|2405|2425|PASS on the edited tree`
- [x] **AC-2**: Lite directive carries the L-A line, strict budget PASS (≤1450).
  - **Result**: `Pass`
  - **Evidence**: `measure-tokens.sh: LITE|1447|1450|PASS on the edited tree`
- [x] **AC-3**: Tokenizer delta gates PASS for both profiles and encodings on the edited tree.
  - **Result**: `Pass`
  - **Evidence**: `measure-tokenizer-delta.sh --strict: cl100k 2450/2500, o200k 2443/2500 Balanced; Lite 1498/1500, 1497/1500`
- [x] **AC-4**: code-quality-gate item 8 carries the Git-availability clause preserving linked-worktree and nested-repository behavior; existing risk triggers, L3 precedence, downgrade safeguards and L0/L1 proportionality unchanged elsewhere.
  - **Result**: `Pass`
  - **Evidence**: `CQG item 8 clause present (grep-verified); Scenario BG green in both shells; route.md diff empty`
- [x] **AC-5**: New behavioral-contract regressions pass in both shells; known router false positives are not asserted as desired behavior.
  - **Result**: `Pass`
  - **Evidence**: `Scenario BG 19/19 assertions green in Bash and PowerShell; router suites 415/415 both shells`
- [x] **AC-6**: Ordering-contract evidence is bounded and honestly scoped (corrected per independent review P0-B).
  - **Result**: `Pass`
  - **Evidence**: `Production INVALID_TRANSITION_ORDERING validator changes and their timestamp fixtures REMOVED (they verified internal chronological consistency, not record-before-implementation ordering). Replaced by dual-shell Scenario BH ordered-event regressions: synthetic event logs mapping to PASS/FAIL/UNMEASURED/EXEMPT with mutation proofs for reversed/missing/unobserved evidence (16/16 Bash, 15/15 PowerShell after the multiple-classification fix: five contract cases, three mutation proofs, four hardening cases, three multiple-classification cases). Synthetic regression evidence only; not live host enforcement; no filesystem mtimes as creation-order proof; production enforcement deferred to a separately designed track`
- [x] **AC-7**: Complete uncommitted patch delivered with SHA-256, forward and reverse application checks, applied-tree content verification; independent implementation audits; changed-file inventory with diff statistics.
  - **Result**: `Pass`
  - **Evidence**: `Patch delivered and re-verified on the corrected tree after P0-A/P0-B/P1/P2 corrections: external SHA-256 identity in PATCH-SHA256.txt beside the patch (no embedded final-patch hash; superseded embedded claims withdrawn); forward apply, reverse apply, and applied-tree content identity verified on a fresh baseline worktree; diff path inventory equals the recorded changed-file set; two independent implementation audits completed 2026-12-22 (second audit findings D1/D2 fixed and the patch regenerated); independent-review acceptance remains pending by design (awaiting_review)`

## 4. Execution Policy

- **Mode**: `Gated Mode`
- **TDD Enforcement Mode**: `N/A - exception work type`
- **Batch Authorization**: `N/A`
- **Authorization Checkpoint Reference**: `AUTHZ-w2-1b-batch1-governance-remediation-001`
- **Soft Checkpoint**: `N/A - bounded single-pass implementation in one worktree session`
- **Hard Checkpoint**: `N/A - bounded single-pass implementation in one worktree session`
- **Event-Driven Checkpoints**: `Milestone, scope expansion, handoff, compaction`
- **Stop Conditions**: `Missing approval/context, failed verification/gate, blocker, developer stop`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable in this session; no mechanical enforcement is claimed; manual discipline only`

## 5. State and Active Ownership

- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-22 06:22 UTC`
- **Current Actor**: `Saffron (coordinator), supervised by loey`
- **Next Action**: `Independent implementation audit of the uncommitted patch`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Supporting Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-22 05:55 UTC` | `Saffron` | `Scoped the bounded uncommitted remediation pass from verified origin/main baseline e86744f after conditional independent review approval of Rev 3` | `AUTHZ-w2-1b-batch1-governance-remediation-001; worktree baseline e86744f; record file created 2026-12-22 05:55 UTC, before the first implementation edit` |
| `planned` | `in_progress` | `2026-12-22 06:22 UTC` | `Saffron` | `Readiness fields complete; implementation authorized to proceed in the isolated worktree` | `First implementation write (directive templates) observed at 06:22 UTC via worktree file mtimes` |
| `in_progress` | `awaiting_review` | `2026-12-22 19:55 UTC` | `Saffron` | `Uncommitted patch complete; awaiting independent review before any commit` | `Patch packaged with SHA-256; forward/reverse apply verified; independent audit completed` |

### Pending Human Actions (Optional)

| Pending Action ID | Reason and Required Condition | Owner | Status | Authority Scope | Resume Condition |
|---|---|---|---|---|---|
| `PENDING-w2-1b-batch1-governance-remediation-01` | `Two-commit delivery (implementation commit + docs-only provenance restatement), push, PR and issue handling require explicit maintainer authorization after independent review` | `loey` | `pending` | `Commit/push/PR authorization for this remediation only; nothing else` | `Maintainer GO after independent review of the patch` |

## 6. Evidence and Completion Gate

- **Changed Files**:
  - `templates/agent-directive-template.md` - `Rev 3 L2/Escalate replacement lines (2 lines, single-line discipline)`
  - `templates/agent-directive-lite-template.md` - `Lite L-A replacement line (1 line)`
  - `protocols/code-quality-gate.md` - `item 8 Git-availability precondition clause`
  - `scripts/tests/run-behavioral-contract-tests.sh` / `.ps1` - `Scenario BG textual regressions + Scenario BH ordered-event regressions (both shells)`
  - `CHANGELOG.md` - `Unreleased entry (Added), rewritten per P2`
  - `docs/BENCHMARKS.md` - `NEW appended pre-commit remediation measurement entry; ALL historical rows byte-for-byte preserved`
  - `docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md` - `this record`
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `measure-tokens.sh --strict PASS (2405/2425, 1447/1450); measure-tokenizer-delta.sh --strict PASS (2450/2500 cl100k, 2443/2500 o200k); behavioral contracts, with runs distinguished explicitly: earlier v2 correction-pass run 1330/17 (Bash) and 1329/17 (PowerShell); v3 correction-pass run (post-BH-hardening) 1334/17 (Bash) and 1333/17 (PowerShell); FINAL run after the multiple-classification fix 1337/17 (Bash) and 1336/17 (PowerShell) — in every run all 17 failures are the documented pre-commit published-vs-measured provenance limitation (restored historical BENCHMARKS figures 2403/1445 vs live tree measurements 2405/1447 and re-derived per-task payloads; resolved only by the planned docs-only Commit 2), and every other behavioral assertion passes; dry-run of the proposed docs-only Commit 2 published-figure reconciliation in disposable scratch (BENCHMARKS + setup.md 2403->2405, worktree restored byte-for-byte afterwards) yields 1347/0: ALL 17 pre-commit failures are published-figure mismatches resolved by Commit 2 and ZERO failures remain; committed-anchor drift is a separate, later-window phenomenon (appears only after Commit 1 changes measured inputs and is resolved by the Commit 2 anchor restatement; the guard PASSES in the current uncommitted tree); pk-route 415/415 both shells; validate-references both shells; ceremony/per-task/turbo gates PASS; execution-control fixtures PASS both shells; BOTH full-root strict execution-control validators exit 0 (VALID|RECORDS=142, Bash and PowerShell) after the P0-A revert; authorization evidence VALID|AUTHORIZATION_EVIDENCE=COMPLETE against exact baseline e86744f (both shells); patch identity carried EXTERNALLY in PATCH-SHA256.txt beside the delivered patch (no embedded self-referential hash); forward/reverse apply and applied-tree verification re-run on each regenerated patch` Production execution-control validators, their fixture harness, and the setup static-budget entry are UNCHANGED from baseline (earlier-pass changes reverted per independent review P0-A/P0-B/P1).
- **Behavior IDs**: `N/A - exception work type`
- **TDD Intent Register**: `N/A - exception work type`
- **TDD Execution Evidence**: `N/A - exception work type`
- **TDD Exception Verification**: `Exception work type: governance documentation/test edits verified by the repository's own dual-shell gate suites, recorded under Verification Evidence`
- **CI Evidence**: `N/A before commit`
- **Review Evidence**: `Independent implementation audit completed 2026-12-22 (read-only agent): 12-item checklist; sandbox-blocked items (patch bytes, git state, validators, fixtures) closed by coordinator shell verification; two audit-found record defects fixed (date-only timestamps -> ordered HH:MM UTC; AC Pass-vs-Pending consistency); no scope violations remaining (setup.md added to In Scope)`
- **Commit Evidence**: `N/A before commit. Planned two-commit provenance strategy (W1.5 pattern): Commit 1 = reviewed implementation patch byte-for-byte; Commit 2 = docs-only provenance reconciliation anchored to Commit 1: BENCHMARKS published-figure restatement, protocols/setup.md current Balanced static-budget figure (2403 -> 2405), and this Task Record reconciliation. Commit 1 SHA is PENDING (not fabricated); the BENCHMARKS anchor restatement to that SHA is Commit 2 work.`
- **Pull Request Evidence**: `N/A before PR`
- **Release Evidence**: `N/A`
- **Acceptance Results**: `AC-1 Pass (Balanced 2405/2425 strict PASS); AC-2 Pass (Lite 1447/1450 strict PASS); AC-3 Pass (tokenizer delta cl100k 2450/2500, o200k 2443/2500 Balanced; Lite 1498/1500, 1497/1500); AC-4 Pass (CQG item 8 clause present; BG assertions green in both shells); AC-5 Pass (Scenario BG textual regressions green in both twins; Scenario BH ordered-event regressions green in both twins (16/16 Bash, 15/15 PowerShell at the final run), including mutation proofs for reversed/missing/unobserved evidence, four P2 hardening cases (no/late/contradictory classification -> UNMEASURED, never PASS or silent EXEMPT; duplicate record events) and three multiple-classification cases (cross-level and same-level duplicates -> UNMEASURED; Bash levels>1 fall-through defect fixed to return immediately, matching PowerShell); router suites 415/415 unchanged in both shells; known router false positives not asserted); AC-6 Pass (corrected per independent review P0-B): the production INVALID_TRANSITION_ORDERING validator changes and their timestamp fixtures were REMOVED (they verified internal chronological consistency, not record-before-implementation ordering; the review's 13:10/13:20 reproduction proved the gap). Replaced by bounded ordered-event regressions in the dual-shell harness twins (Scenario BH): synthetic event logs mapping to PASS/FAIL/UNMEASURED/EXEMPT with mutation proofs. Synthetic evidence only; not live host enforcement; production enforcement deferred to a separately designed track; AC-7 Pass (patch delivered and re-verified on the corrected tree: external PATCH-SHA256.txt identity, forward/reverse apply and applied-tree content verified on a fresh baseline worktree, path inventory equals the changed-file set, two independent audits completed with findings fixed; independent-review acceptance pending by design)`
- **Changed-File Summary**: `Uncommitted working tree on detached HEAD e86744f: templates/agent-directive-template.md (2 lines), templates/agent-directive-lite-template.md (1 line), protocols/code-quality-gate.md (item 8 Git-availability clause), scripts/tests/run-behavioral-contract-tests.sh + .ps1 (Scenario BG textual regressions + Scenario BH ordered-event regressions), CHANGELOG.md (Unreleased entry), docs/BENCHMARKS.md (NEW appended pre-commit remediation measurement entry; ALL historical rows byte-for-byte preserved), docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md (this record). Production validators (scripts/validate-execution-control.sh/.ps1) and execution-control fixtures are UNCHANGED from baseline per independent review P0-A/P0-B. Original checkout and unrelated modifications untouched.`
- **Completion State**: awaiting_review
- **Completion Exception**: None
- **Completion Decision and Timestamp**: Pending: review is pending independent audit and maintainer authorization; no completion decision has been made.
- **Blocker and Resume Condition**: `None`

### Durable Authorization Checkpoints

<a id="AUTHZ-w2-1b-batch1-governance-remediation-001"></a>

- **Authorization Checkpoint ID**: `AUTHZ-w2-1b-batch1-governance-remediation-001`
- **Declared Boundary**: `review`
- **Verbatim Human Instruction**: `"Authorize a bounded, uncommitted implementation pass for the W2.1b Batch 1 governance remediation only. ... STOP after the uncommitted patch is ready for independent review."` (full maintainer message of 2026-12-22; key clauses quoted)
- **Instruction Source**: `User message in thread 7011de43-622f-4e24-b871-af64d5e4f51c (Perch Desktop), 2026-12-22`
- **Frozen Task and Milestone Scope**: `The scope corrections and implementation list of the authorizing message: Rev 3 Balanced lines, Lite L-A, CQG item 8 Git-availability, dual-shell regressions, ordering contracts with observable ordered evidence, Task Record before implementation at awaiting_review, CHANGELOG and BENCHMARKS provenance handling, no commit/push/issue/PR/live actions.`

### Commit Evidence Entries

- `Pending — recorded in a docs-only follow-up commit per the two-commit strategy; no entry may name a commit from inside that commit.`
