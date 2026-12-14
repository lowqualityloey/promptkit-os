# Scope Change Record: Accept run-profile-matrix.ps1 CRLF assertion fix in PR #930 (#927)

## 1. Identity and Approval Boundary

- **Record Type**: `Scope Change Record`
- **Scope Change ID**: `SCOPE-2026-12-14-TASK-2026-12-14-927-state-engine-stamp-transparency-001`
- **Task ID**: `TASK-2026-12-14-927-state-engine-stamp-transparency`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/927#issuecomment-7686458479`
- **Proposer / Actor**: `Antigravity (implementation session), on prospective maintainer approval`
- **Created**: `2026-12-14 08:40 UTC`
- **Approval Boundary**: `Explicit prospective maintainer authorization at 2026-12-14 08:40 UTC adding docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md and scripts/tests/run-profile-matrix.ps1 (expanding PR #930 from 11 to 13 files) prior to editing scripts/tests/run-profile-matrix.ps1.`

> Create this record before changing the task objective, in-scope files, acceptance criteria, dependencies, non-goals, risk, or verification condition. Do not silently rewrite the original Task Record.

## 2. Proposed Change

- **Reason or Discovery**: `Exact-head CI run 49243673220 on PR #930 head de056f5 (passing 8/12) failed Windows Code Shard - Doctor & Profiles in scripts/tests/run-profile-matrix.ps1 line 245 (FAIL: courier identity stamp). On Windows runners (core.autocrlf=true), templates/state-tracker-template.md uses CRLF; before #927, init.ps1's insertion path stripped CR by appending bare LF after Last Updated, accidentally allowing (?m)^- \*\*Engine Version\*\*: v9\.8\.7 @ unknown$ (where .NET multiline $ does not match \r before \n) to pass. With #927 preserving CRLF intact on docs/STATE.md, the obsolete LF-only regex in Test 15 fails despite exact value equality.`
- **Current Task Value**: `Eleven-file baseline inventory approved for PR #930 (init.sh, init.ps1, package/bin/promptkit-os.js, README.md, package/README.md, protocols/setup.md, scripts/tests/run-init-safety-tests.{sh,ps1}, CHANGELOG.md, #927 Task Record, reconciled #924 Task Record), excluding scripts/tests/run-profile-matrix.ps1.`
- **Proposed Value**: `Expand PR #930 to 13 files by adding this Scope Change Record and updating Test 15 line 245 in scripts/tests/run-profile-matrix.ps1 to match \r?$ (preserving the exact v9.8.7 @ unknown value assertion across both LF and CRLF) alongside removing the two unused SC2034 variables in init.sh.`
- **Affected Objective**: `None. The #927 objective (lossless byte/BOM/EOL/EOF preservation, mtime no-op idempotency, encoding/duplicate guards, post-commit provenance output, aligned docs, and carried-forward #924 Task Record reconciliation) is unchanged.`
- **Affected Files or Artifacts**: `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md (new), scripts/tests/run-profile-matrix.ps1 (line 245 regex), docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md, CHANGELOG.md`
- **Affected Acceptance Criteria**: `AC-5 verification explicitly covers shellcheck -S warning (CI scope) and both Bash and PowerShell profile matrix suites (13-file PR inventory).`
- **Affected Dependencies**: `None`
- **New or Changed Non-Goals**: `Unchanged: no reversion or LF normalization of intentional CRLF preservation, no ShellCheck suppression directives, no #924/#925 logic edits, no 4-file npm-pack allowlist changes, no #926 work, no merge/release.`
- **Risk / Estimate Impact**: `Low. Accepting optional \r before $ in Test 15 fixes an obsolete test assumption while strict byte-exact tests in run-init-safety-tests.{sh,ps1} enforce exact line-ending preservation.`
- **Changed Verification Condition**: `Add CI-scoped shellcheck -S warning and both Bash and PowerShell profile-matrix suites alongside full dual-shell init-safety, courier fixtures, behavioral contracts, release archive, strict measurement/validation gates, execution-control, changelog, secret scan, exact-head CI (12/12), and fresh 11-point final-head adversarial audit.`

## 3. Impact and Disposition

- **Disposition**: `Scope expansion`
- **Independent Work Discovered**: `None`
- **Required Human Confirmation**: `Required (obtained prospectively from @lowqualityloey on 2026-12-14 08:40 UTC before editing scripts/tests/run-profile-matrix.ps1)`
- **Required New Task Record**: `N/A (carried within TASK-2026-12-14-927-state-engine-stamp-transparency)`
- **Block Until Resolved**: `No (prospective human confirmation recorded prior to Commit 2 edits)`

A scope expansion requires explicit Human Confirmation or a separate Task Record before implementation continues. If neither is available, the current task remains `blocked` or `checkpoint_due`.

## 4. Approval and Evidence

- **Decision**: `Approved`
- **Approver**: `@lowqualityloey (Maintainer)`
- **Decision Timestamp**: `2026-12-14 08:40 UTC`
- **Approval Evidence**: `Direct maintainer authorization on 2026-12-14 08:40 UTC approving 13-file PR #930 scope expansion and Commit 2 following diagnosis of exact-head CI run 49243673220 on de056f5`
- **Related Checkpoint**: `N/A`
- **Related Handoff**: `N/A`
- **Branch / Revision**: `fix/927-state-engine-stamp-transparency at base de056f5e42f2bd230d7e59c1367c8d4e50b47f61 (Commit 2 in progress)`
- **Verification Plan or Result**: `Targeted fixes ready for ShellCheck, Bash/PowerShell profile matrices, full dual-shell gates, fresh exact-head CI (12/12), and fresh 11-point final-head adversarial audit.`
- **Blocker and Resume Condition**: `None`

## 5. Resolution

- **Previous Task State**: `in_progress`
- **Resulting Task State**: `in_progress`
- **Task Record Updated**: `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md (Scope Change Records & Changed Files updated cleanly on fix/927-state-engine-stamp-transparency)`
- **New Task / Exception Links**: `None`
- **Changed Scope Summary**: `Added scripts/tests/run-profile-matrix.ps1 (Test 15 \r?$ CRLF compatibility fix) and this Scope Change Record (13 total files in PR #930), approved prospectively prior to harness modification.`
- **Next Action**: `Complete Commit 2 edits (init.sh unused variables + run-profile-matrix.ps1 line 245 + records), run ShellCheck/profile matrices/full dual-shell gates, push to PR #930, verify 12/12 CI + final-head audit, and stop before merge.`
- **Recorded By and Timestamp**: `Antigravity; 2026-12-14 08:40 UTC`
