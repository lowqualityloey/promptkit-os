# Scope Change Record: Extend the review to the router, context-sync, and the §7 turbo cell gate

## 1. Identity and Approval Boundary

- **Record Type**: `Scope Change Record`
- **Scope Change ID**: `SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-1`
- **Task ID**: `TASK-2026-11-30-stack-aware-budgets-and-ordering`
- **Specification**: `N/A - the Task Record records the absent formal specification as a deviation from the Level 2 ceremony.`
- **Proposer / Actor**: `DeepSeek Harness agent (lead)`
- **Created**: `2026-11-30 08:20 UTC`
- **Approval Boundary**: `Explicit human approval required before implementation; granted in-session by the project owner.`

## 2. Proposed Change

- **Reason or Discovery**: `Independent review left two residual items: universal Row-Level Security wording in workflows/route.md and protocols/context-sync.md, and an ungated hand-maintained Balanced column in the §7 Turbo table (docs/BENCHMARKS.md). Both sat outside the original Non-Goals and needed an approved expansion.`
- **Current Task Value**: `Explicit Non-Goals excluded workflows/route.md and protocols/; docs/BENCHMARKS.md §7 Balanced cells were unchecked against measurement.`
- **Proposed Value**: `Permit a minimal, wording-only edit to workflows/route.md and protocols/context-sync.md that scopes RLS to engines that support it, and add a gate in both behavioral suites that compares every §7 Balanced cell with the measured per-task payload.`
- **Affected Objective**: `The batch's engine-authoritative rule now reaches the router and the context-sync protocol instead of stopping at workflows/.`
- **Affected Files or Artifacts**: `workflows/route.md, protocols/context-sync.md, docs/BENCHMARKS.md, scripts/tests/run-behavioral-contract-tests.sh, scripts/tests/run-behavioral-contract-tests.ps1, docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.md`
- **Affected Acceptance Criteria**: `AC-1 and AC-5 are extended to cover the router and protocol wording and the §7 gate; no criterion is removed or weakened.`
- **Affected Dependencies**: `None`
- **New or Changed Non-Goals**: `The route.md and protocols/ exclusions are lifted for this change only; templates/, package/, and the remaining frozen workflows stay out of scope.`
- **Risk / Estimate Impact**: `Low - route.md is in the core-six Lite subset, so the core-six and full-set figures must be re-measured and restated; no per-task payload or ceremony anchor changes.`
- **Changed Verification Condition**: `Both behavioral suites must also assert the absence of engine-neutral RLS wording in route.md, the scoped context-sync sentence, and the §7 Balanced cells against the live per-task measurement.`

## 3. Impact and Disposition

- **Disposition**: `Scope expansion`
- **Independent Work Discovered**: `None`
- **Required Human Confirmation**: `Required - granted by the project owner in-session`
- **Required New Task Record**: `N/A`
- **Block Until Resolved**: `No`

## 4. Approval and Evidence

- **Decision**: `Approved`
- **Approver**: `Project owner (user)`
- **Decision Timestamp**: `2026-11-30 08:20 UTC`
- **Approval Evidence**: `User instruction in-session: "Add a gate for the §7 turbo Balanced cell so the last hand-maintained benchmark copy cannot drift, and close the remaining universal-RLS wording in protocols/context-sync.md and route.md, then re-run the gates."`
- **Related Checkpoint**: `N/A`
- **Related Handoff**: `N/A`
- **Branch / Revision**: `fix/stack-aware-budgets-and-ordering at 450bac9`
- **Verification Plan or Result**: `Plan: run both behavioral suites, measure-tokens, measure-per-task-tokens, measure-turbo-overhead, measure-ceremony-overhead in both shells, validate-references, validate-execution-control, check-changelog-entry, scan-staged-secrets, and git diff --check after the change.`
- **Blocker and Resume Condition**: `None`

## 5. Resolution

- **Previous Task State**: `awaiting_review`
- **Resulting Task State**: `awaiting_review`
- **Task Record Updated**: `docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.md (updated in this change)`
- **New Task / Exception Links**: `None`
- **Changed Scope Summary**: `Accepted: the two wording fixes and the §7 Balanced-cell gate. Rejected: any other change to route.md, protocols/, or the benchmark model.`
- **Next Action**: `Commit the approved change and re-run the full gate set.`
- **Recorded By and Timestamp**: `DeepSeek Harness agent (lead), 2026-11-30 08:20 UTC`
