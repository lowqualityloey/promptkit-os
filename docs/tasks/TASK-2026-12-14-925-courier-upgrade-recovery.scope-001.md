# Scope Change Record: Retrospective acceptance of courier fixture suite in PR #928 (#925)

## 1. Identity and Approval Boundary

- **Record Type**: `Scope Change Record`
- **Scope Change ID**: `SCOPE-2026-12-14-TASK-2026-12-14-925-courier-upgrade-recovery-001`
- **Task ID**: `TASK-2026-12-14-925-courier-upgrade-recovery`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/925#issuecomment-7686457266`
- **Proposer / Actor**: `Antigravity (implementation session), on maintainer retrospective approval`
- **Created**: `2026-12-14 05:05 UTC`
- **Approval Boundary**: `Explicit maintainer retrospective acceptance at 2026-12-14 05:03 UTC authorizing scripts/tests/run-courier-integrity-pin-fixtures.sh (introduced prior to formal scope approval in Commit 1 a2c191d and expanded in Commit 2 19941cf) and this Scope Change Record`

> Create this record before changing the task objective, in-scope files, acceptance criteria, dependencies, non-goals, risk, or verification condition. Do not silently rewrite the original Task Record.

## 2. Proposed Change

- **Reason or Discovery**: `The approved #925 scope amendment (issue #925 comment 7686457266) named package/test/smoke.sh and scripts/tests/run-init-safety-tests.{sh,ps1} for regression tests, yielding a nine-file baseline inventory. During Commit 1 (a2c191d) and Commit 2 (19941cf), executable courier policy and fault-injection tests were also added to scripts/tests/run-courier-integrity-pin-fixtures.sh because that suite already exercises package/bin/promptkit-os.js with disposable archives and stub installers. That addition occurred before explicit maintainer approval of the 10th file was recorded.`
- **Current Task Value**: `Nine-file baseline inventory from #925 comment 7686457266 excluding scripts/tests/run-courier-integrity-pin-fixtures.sh; Task Record In Scope was updated directly without a Scope Change Record (Scope Change Records: None).`
- **Proposed Value**: `Retrospectively accept scripts/tests/run-courier-integrity-pin-fixtures.sh (and this Scope Change Record, making 11 total PR files) as authorized #925 scope alongside the Commit 3 targeted fixes (spawn-error handshake reading, recursive non-symlink-following backup verification, failedSlot collision guard, and shell-quoted remediation guidance).`
- **Affected Objective**: `None. The #925 objective (representative Windows preflight, backup retention, verified rollback handshake, and fault-injection tests without -ExecutionPolicy Bypass or blind Bash fallback) is unchanged.`
- **Affected Files or Artifacts**: `scripts/tests/run-courier-integrity-pin-fixtures.sh (introduced in Commit 1 a2c191d and expanded in Commit 2 19941cf / Commit 3), docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md (new), docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md, CHANGELOG.md`
- **Affected Acceptance Criteria**: `AC-3 and AC-5 regression evidence explicitly includes scripts/tests/run-courier-integrity-pin-fixtures.sh`
- **Affected Dependencies**: `None`
- **New or Changed Non-Goals**: `Unchanged: no cross-process lockfile subsystem, no filesystem crash journal, no cryptographic backup manifest, no changes to the 4-file npm-pack allowlist, and no #924/#927/#926 work.`
- **Risk / Estimate Impact**: `Low. Adding executable fault-injection fixtures strengthens #925 verification without modifying published courier runtime behavior.`
- **Changed Verification Condition**: `Full courier fixture suite, dual-shell init-safety/behavioral/archive/execution-control/changelog/secret gates, fresh exact-head CI (12/12, 0 skipped), and a fresh independent adversarial audit on the final head.`

## 3. Impact and Disposition

- **Disposition**: `Scope expansion`
- **Independent Work Discovered**: `None`
- **Required Human Confirmation**: `Required — obtained retrospectively from Maintainer @lowqualityloey at 2026-12-14 05:03 UTC before Commit 3`
- **Required New Task Record**: `N/A`
- **Block Until Resolved**: `No`

A scope expansion requires explicit Human Confirmation or a separate Task Record before implementation continues. If neither is available, the current task remains `blocked` or `checkpoint_due`.

## 4. Approval and Evidence

- **Decision**: `Approved`
- **Approver**: `Maintainer (@lowqualityloey), via explicit "approve" authorization in this thread`
- **Decision Timestamp**: `2026-12-14 05:03 UTC`
- **Approval Evidence**: `Retrospective maintainer acceptance at 2026-12-14 05:03 UTC authorizing scripts/tests/run-courier-integrity-pin-fixtures.sh (added prior to approval in a2c191d / 19941cf) and this Scope Change Record alongside the Commit 3 targeted fixes on PR #928`
- **Related Checkpoint**: `N/A`
- **Related Handoff**: `N/A`
- **Branch / Revision**: `fix/925-courier-upgrade-recovery at 19941cf7b05ea29cb363e12cadc44bcf88297675 before Commit 3`
- **Verification Plan or Result**: `Plan: execute Commit 3 targeted fixes, run full courier fixture suite + dual-shell verification + staged secret checks, push and verify exact-head CI (12/12, 0 skipped), complete fresh independent adversarial audit on final head, update Task Record and PR #928, and stop at human merge boundary.`
- **Blocker and Resume Condition**: `None`

## 5. Resolution

- **Previous Task State**: `in_progress / awaiting_review`
- **Resulting Task State**: `in_progress / awaiting_review`
- **Task Record Updated**: `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md`
- **New Task / Exception Links**: `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md`
- **Changed Scope Summary**: `Retrospectively accepted scripts/tests/run-courier-integrity-pin-fixtures.sh (added before explicit scope approval in Commit 1 a2c191d and updated in Commit 2 19941cf) plus this Scope Change Record in PR #928 (11 files total).`
- **Next Action**: `Complete Commit 3 targeted fixes, dual-shell verification, fresh exact-head CI (12/12), fresh final-head adversarial audit, and stop at the human merge boundary on PR #928.`
- **Recorded By and Timestamp**: `Antigravity, 2026-12-14 05:05 UTC`
