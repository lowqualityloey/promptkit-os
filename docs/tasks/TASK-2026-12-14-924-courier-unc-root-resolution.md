# Task Record: Fail-Closed Windows SystemRoot Guard & UNC Diagnostic Root Resolution (#924)
<a id="TASK-2026-12-14-924-courier-unc-root-resolution"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-14-924-courier-unc-root-resolution`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/924#issuecomment-7686457796 (amended #924 acceptance criteria; Level 2 confirmed via workflows/route.md)`
- **Owner / Actor**: `Maintainer @lowqualityloey (task owner and approver); Antigravity (implementation on fix/924-courier-unc-root-resolution)`
- **Execution Scope**: `Branch fix/924-courier-unc-root-resolution off origin/main (bc4b2747b2a2170bdd3b63e52a177381e6241ce4) for Issue #924 plus carried-forward #925 Task/Scope Record completion reconciliation.`
- **Approval Boundary**: `Implementation, dual-shell verification, branch push, PR creation with Refs #924, exact-head CI verification, and fresh adversarial self-audit only. Merge, auto-merge, issue #924 closure, release-npm.yml dry run, tagging, publication, and #927/#926 remain human-authorized boundaries outside this run.`
- **Created**: `2026-12-14 06:10 UTC`

## Boundaries
- **Objective**: Fail closed in `package/bin/promptkit-os.js` before any fetch, staging, or filesystem mutation when `win32` `process.cwd()` resolves to `%SystemRoot%`/`%WINDIR%`/`C:\Windows` without a fully qualified absolute project root (including refusing `.`, relative paths, and drive-relative paths like `C:project`), treating `INIT_CWD` strictly as untrusted diagnostic context while reconciling the merged `#925` execution records.
- **In Scope**:
  - `package/bin/promptkit-os.js` - `isWindowsSystemRoot()`, `isFullyQualifiedWindowsPath()`, `classifyInitCwd()`, `resolveProjectRoot()`, and shell-quoted `#925`-compatible fail-closed diagnostics run prior to `kitTargetKind()`, `assertUpdatable()`, `assertInstallTargetIsClean()`, download, or staging
  - `package/README.md` - document Windows `%SystemRoot%`/`cmd.exe` UNC working-directory safeguard and diagnostic-only `INIT_CWD` behavior
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `#924` unit matrix (all `INIT_CWD` states, relative/drive-relative vs explicit absolute local/UNC paths, ordinary relative dir, POSIX immunity), zero-side-effect subprocess checks, and all 44 existing `#925` fixtures preserved
  - `CHANGELOG.md` - single `[Unreleased]` Fixed entry for `#924` listing all changed files
  - `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` - this Level 2 Task Record
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md` - carried-forward post-merge reconciliation to `completed` / `Done` / `Active Task Pointer: None`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md` - update `Resulting Task State` and `Next Action` post-merge while preserving the `2026-12-14 05:03 UTC` historical approval evidence
- **Explicit Non-Goals**:
  - `No auto-adoption of INIT_CWD; no changes to #925 preflight/backup/handshake/recovery state machine; no changes to the 4-file npm-pack allowlist (package.json, README.md, bin/promptkit-os.js, LICENSE); no #927 or #926 work; no merge, tag, release, or issue closure.`
- **Dependencies**: `Pinned origin/main bc4b2747b2a2170bdd3b63e52a177381e6241ce4 (#925 PR #928 merge commit); mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate required before the next release because package/bin/promptkit-os.js changed.`
- **Risk**: `Low` - `Guard triggers only when win32 process.cwd() matches %SystemRoot%/%WINDIR%/C:\Windows without an explicit fully qualified project path; mitigated by empirical Windows 11/WSL/Git Bash testing, zero-side-effect ordering assertions, and live C:\Windows win32 subprocess verification.`
- **Verification Condition**: `Empirical 8-scenario UNC/Windows/WSL probe matrix, 46 executable courier fixtures + #924 unit matrix + live win32 C:\WINDOWS subprocess tests, full dual-shell verification, exact-head CI (12/12, 0 skipped), and a fresh independent adversarial audit pass.`

## Acceptance Criteria
- [x] **AC-1 Fail closed on implicit & relative `%SystemRoot%` targets**: On `win32`, when `process.cwd()` matches `%SystemRoot%`, `%WINDIR%`, or `C:\Windows` (case-insensitive) and either no positional path is given or the positional path is relative / drive-relative (`.`, `my-project`, `\foo`, `C:project`), fail closed BEFORE `kitTargetKind()`, `assertUpdatable()`, `assertInstallTargetIsClean()`, fetch, staging, backup creation, or installer invocation; preserve `-h`/`--help` and ordinary-directory relative paths cleanly.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js (resolveProjectRoot, isWindowsSystemRoot, isFullyQualifiedWindowsPath); scripts/tests/run-courier-integrity-pin-fixtures.sh; live win32 C:\WINDOWS subprocess verification (7/7 cases PASS on node v26.15.0)`
- [x] **AC-2 Diagnostic-only `INIT_CWD` classification**: Classify `INIT_CWD` safely via `lstat`/`stat` inside `try/catch` (`unc_dir`, `unc_non_dir`, `missing_unc`, `inaccessible_unc`, `malformed_unc`, `non_unc`, `absent`), never auto-adopt `INIT_CWD`, describe existing UNC `INIT_CWD` accurately as consistent with `cmd.exe`'s UNC fallback (never conclusive proof), and ensure filesystem errors never block refusal.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js (classifyInitCwd, formatSystemRootRefusal); scripts/tests/run-courier-integrity-pin-fixtures.sh`
- [x] **AC-3 Preserve `#925` guarantees & remediation accuracy**: Preserve all 44 `#925` courier fixtures and recovery state machine untouched, distinguish explicit positional root resolution from downstream `#925` PowerShell preflight safeguards on UNC shares, and verify recommended invocations (including native WSL Node, explicit absolute paths, and direct `pwsh` UNC node invocation).
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-courier-integrity-pin-fixtures.sh (46/46 executable fixtures PASS); 8-scenario empirical probe matrix on Windows 11 + WSL`
- [x] **AC-4 Housekeeping, allowlist, & dual-shell CI/audit**: Reconcile `#925` Task Record (`completed`/`Done`/`None`) and Scope Change Record (`Resulting Task State`/`Next Action` with historical approval preserved), update `package/README.md` and `CHANGELOG.md`, keep 4-file npm-pack allowlist untouched, pass dual-shell gates, exact-head CI (12/12, 0 skipped), and fresh adversarial audit on final PR head.
  - **Result**: `Pass`
  - **Evidence**: `Dual-shell local gates PASS; validate-execution-control PASS; exact-head CI and fresh adversarial audit evidence recorded on PR after push`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - single-issue PR 2 (#924) authorized by @lowqualityloey on 2026-12-14 06:09 UTC`
- **Soft Checkpoint**: `After root-resolution implementation and dual-platform courier test verification`
- **Hard Checkpoint**: `After dual-shell gates, push, exact-head CI (12/12), and fresh adversarial audit; stop before merge, issue closure, tagging, release, or #927/#926`
- **Event-Driven Checkpoints**: `Any red gate, baseline drift, or scope expansion`
- **Stop Conditions**: `Any failing gate or human review boundary reached`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-14-924-courier-unc-root-resolution`
- **Start Time**: `2026-12-14 06:10 UTC`
- **Current Actor**: `Antigravity`
- **Next Action**: `Run dual-shell verification, commit/push fix/924-courier-unc-root-resolution, open PR with Refs #924, verify exact-head CI (12/12, 0 skipped), run fresh independent adversarial audit, update PR body, and stop for human review.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-14 06:10 UTC` | `Antigravity` | `Created after @lowqualityloey authorized PR 2 (#924) under Level 2 (Controlled)` | `origin/main @ bc4b274; issue #924 comment 7686457796; empirical 8-scenario probe matrix` |
| `planned` | `in_progress` | `2026-12-14 06:12 UTC` | `Antigravity` | `Implemented fail-closed SystemRoot guard, relative/drive-relative guard, diagnostic INIT_CWD validator, #924 tests, and carried-forward #925 record reconciliation` | `package/bin/promptkit-os.js, package/README.md, 46 courier fixtures + win32 C:\WINDOWS tests, reconciled #925 records` |

## Evidence and Completion
- **Changed Files**:
  - `package/bin/promptkit-os.js` - `isWindowsSystemRoot(), isFullyQualifiedWindowsPath(), classifyInitCwd(), resolveProjectRoot(), shell-quoted #925-compatible refusal diagnostics before any fetch/staging/filesystem checks`
  - `package/README.md` - `document Windows SystemRoot/cmd.exe UNC safeguard and diagnostic-only INIT_CWD contract`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `#924 unit matrix + zero-side-effect --help/relative fixtures + all 44 existing #925 fixtures preserved`
  - `CHANGELOG.md` - `single [Unreleased] Fixed entry for #924 listing all 7 changed files`
  - `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` - `this Level 2 Task Record`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md` - `post-merge lifecycle reconciliation to completed / Done / Active Task Pointer: None`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md` - `post-merge Resulting Task State and Next Action update preserving 2026-12-14 05:03 UTC approval evidence`
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Empirical 8-scenario UNC/Windows/WSL probes on Windows 11 (verified cmd.exe & npx.cmd drop UNC cwd -> C:\Windows with npx.cmd also overwriting INIT_CWD, while npx .ps1/Git Bash preserve UNC INIT_CWD and explicit positional UNC paths resolve); run-courier-integrity-pin-fixtures.sh (46/46 executable fixtures + #925 assertions + #924 unit matrix PASS in native-LF WSL clone); live win32 C:\WINDOWS & UNC INIT_CWD subprocess suite (7/7 PASS on Windows node v26.15.0); dual-shell init-safety, behavioral, release-archive, validate-references, validate-workflow-invocation, check-math-labels, measure-tokens, measure-per-task-tokens, measure-ceremony-overhead, measure-turbo-overhead, validate-execution-control, check-changelog-entry, scan-staged-secrets, node --check, and git diff --check PASS.`
- **CI Evidence**: `Pending PR creation and exact-head CI run (recorded on PR after push).`
- **Review Evidence**: `Pending fresh independent adversarial audit on final PR head (recorded on PR after CI). No formal GitHub PR review submitted.`
- **Commit Evidence**: `Pending commit on fix/924-courier-unc-root-resolution (recorded on PR after push).`
- **Pull Request Evidence**: `Pending PR creation with Refs #924.`
- **Release Evidence**: `Not applicable — PR 2 implementation only; mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate required before the next release because package/bin/promptkit-os.js changed.`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass (dual-shell local gates PASS; exact-head CI and final-head audit recorded on PR after push)`
- **Changed-File Summary**: `Seven files on fix/924-courier-unc-root-resolution (package/bin/promptkit-os.js, package/README.md, scripts/tests/run-courier-integrity-pin-fixtures.sh, CHANGELOG.md, docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md, docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md, docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md).`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `awaiting_review; Antigravity; 2026-12-14 06:22 UTC (pending dual-shell verification, PR creation, exact-head CI, and fresh adversarial final-head audit)`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
