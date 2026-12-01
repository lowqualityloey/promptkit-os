# Scope Change Record: Align the PowerShell turbo generator with the Bash flooring

## 1. Identity and Approval Boundary

- **Record Type**: `Scope Change Record`
- **Scope Change ID**: `SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-2`
- **Task ID**: `TASK-2026-11-30-stack-aware-budgets-and-ordering`
- **Specification**: `N/A - the Task Record records the absent formal specification as a deviation from the Level 2 ceremony.`
- **Proposer / Actor**: `DeepSeek Harness agent (lead)`
- **Created**: `2026-11-30 16:25 UTC`
- **Approval Boundary**: `Explicit human approval required before implementation; granted in-session through the approved push/PR plan.`

## 2. Proposed Change

- **Reason or Discovery**: `Review found the two turbo generators disagreed: scripts/measure-turbo-overhead.ps1 used [int] cast rounding (banker's rounding) and printed plan 21,433 / ship 18,232, while the Bash twin printed 21,432 / 18,231. The section 7 note calls the Bash output literal, so the cross-shell divergence made that claim false and left the published values dependent on which shell ran.`
- **Current Task Value**: `scripts/measure-turbo-overhead.ps1 TokOf used [int](byteCount / 4), which rounds halves to even instead of matching the Bash floor.`
- **Proposed Value**: `Change TokOf to [int][math]::Floor(($cleanBytes.Count + 2) / 4) so both generators emit identical token counts; no other logic or threshold changes.`
- **Affected Objective**: `Cross-shell parity for the section 7 Turbo figures and a truthful literal-output claim.`
- **Affected Files or Artifacts**: `scripts/measure-turbo-overhead.ps1, docs/BENCHMARKS.md, docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.md`
- **Affected Acceptance Criteria**: `AC-5 is extended to cover the PowerShell turbo parity; no criterion is removed or weakened.`
- **Affected Dependencies**: `None`
- **New or Changed Non-Goals**: `Only the token-floor calculation changes. The strict claim window, the per-task payloads, the ceremony baselines, and every other script behavior stay unchanged.`
- **Risk / Estimate Impact**: `Low - the plan and ship emitted counts move by one token (21,433 to 21,432; 18,232 to 18,231); the strict verdict remains PASS at 2.01 and no per-task or ceremony figure moves.`
- **Changed Verification Condition**: `Both turbo generators must print identical plan/ship counts and ranges, the strict claim window must still pass in both shells, and the full gate set must remain green.`

## 3. Impact and Disposition

- **Disposition**: `Scope expansion`
- **Independent Work Discovered**: `None`
- **Required Human Confirmation**: `Required - granted by the human owner through the approved push/PR plan`
- **Required New Task Record**: `N/A`
- **Block Until Resolved**: `No`

## 4. Approval and Evidence

- **Decision**: `Approved`
- **Approver**: `lowqualityloey (human owner)`
- **Decision Timestamp**: `2026-11-30 16:18 UTC`
- **Approval Evidence**: `Human owner approved the push/PR plan that lists scripts/measure-turbo-overhead.ps1 under Reviewer Focus and requires both shells to print identical section 7 values.`
- **Related Checkpoint**: `N/A`
- **Related Handoff**: `N/A`
- **Branch / Revision**: `fix/stack-aware-budgets-and-ordering at f646b5d`
- **Verification Plan or Result**: `Result: both generators print 11,557 / 21,432 / 18,231 and the ranges 24,091-43,114 and 20,890-36,712; Bash strict PASS 2.01, PowerShell strict PASS 2.01166480029862 and 2.01371290658768; Bash 1034/0 and PowerShell 1021/0 behavioral tests pass.`
- **Blocker and Resume Condition**: `None`

## 5. Resolution

- **Previous Task State**: `awaiting_review`
- **Resulting Task State**: `completed`
- **Task Record Updated**: `docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.md (updated in this change)`
- **New Task / Exception Links**: `None`
- **Changed Scope Summary**: `Accepted: floor the PowerShell turbo token calculation to match Bash. Rejected: any change to the strict window, per-task payloads, ceremony baselines, or other script behavior.`
- **Next Action**: `Merge with a merge commit after CI is green; do not squash or rebase.`
- **Recorded By and Timestamp**: `DeepSeek Harness agent (lead), 2026-11-30 16:25 UTC`
