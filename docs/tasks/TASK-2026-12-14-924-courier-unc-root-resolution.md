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
- **Approval Boundary**: `Implementation, dual-shell verification, branch push, PR #929 creation with Refs #924, exact-head CI verification, fresh adversarial audit, and subsequent maintainer-authorized merge (`2026-12-14T07:37:37Z`) and Issue #924 closure. Pre-release release-npm.yml (dry_run=true), tagging, publication, and #926 remain outside this completed record.`
- **Created**: `2026-12-14 06:10 UTC`

## Boundaries
- **Objective**: Fail closed in `package/bin/promptkit-os.js` with zero release fetching or installation mutation when `win32` `process.cwd()` resolves to `%SystemRoot%`/`%WINDIR%`/`C:\Windows` without a fully qualified absolute project root (including refusing `.`, relative, drive-relative `C:project`, and leading-whitespace paths inside `resolveProjectRoot()` without `.trim()`), bypassing `INIT_CWD` probing when an explicit fully qualified root is given and treating `INIT_CWD` strictly as untrusted diagnostic context on refused `%SystemRoot%` runs while reconciling the merged `#925` execution records.
- **In Scope**:
  - `package/bin/promptkit-os.js` - `isWindowsSystemRoot()`, `isFullyQualifiedWindowsPath()` (validating raw positional args without `.trim()`), `classifyInitCwd()`, `resolveProjectRoot()` (explicit fully qualified roots return before `classifyInitCwd()`), and shell-quoted `#925`-compatible fail-closed diagnostics run prior to `kitTargetKind()`, `assertUpdatable()`, `assertInstallTargetIsClean()`, download, or staging
  - `package/README.md` - document Windows `%SystemRoot%`/`cmd.exe` UNC working-directory safeguard, diagnostic-only `INIT_CWD` network-access/latency limitation, and zero-mutation/zero-fetch refusal guarantee
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `#924` unit matrix (all 7 `INIT_CWD` states, relative/drive-relative/leading-whitespace local & UNC rejection inside `resolveProjectRoot`, zero `statSync` calls for accepted explicit local/UNC roots, ordinary relative dir, POSIX immunity), zero-side-effect subprocess checks, and all 44 existing `#925` fixtures preserved (`46` cross-platform executable fixtures + `win32`-conditional subprocess checks)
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
- [x] **AC-1 Fail closed on implicit & relative `%SystemRoot%` targets**: On `win32`, when `process.cwd()` matches `%SystemRoot%`, `%WINDIR%`, or `C:\Windows` (case-insensitive) and either no positional path is given or the positional path is relative, drive-relative, or leading-whitespace (`.`, `my-project`, `\foo`, `C:project`, ` C:\proj`, ` \\server\share\proj`), fail closed inside `resolveProjectRoot()` without `.trim()` BEFORE `fs.existsSync(root)`, `kitTargetKind()`, `assertUpdatable()`, `assertInstallTargetIsClean()`, fetch, staging, backup creation, or installer invocation (zero release fetching or installation mutation); accept explicit fully qualified local/UNC roots before calling `classifyInitCwd()` (zero `statSync` calls on `INIT_CWD`); preserve `-h`/`--help`, ordinary-directory relative paths, and pre-existing `--version` non-support cleanly.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js (resolveProjectRoot, isWindowsSystemRoot, isFullyQualifiedWindowsPath); scripts/tests/run-courier-integrity-pin-fixtures.sh (leading-whitespace local/UNC unit & win32 subprocess assertions, zero-statSync assertions for accepted explicit local & UNC roots, 46/46 cross-platform executable fixtures PASS on WSL/Linux); live win32 C:\WINDOWS subprocess verification on Windows node v26.15.0 (10/10 PASS including leading-whitespace existing local & UNC paths rejected by guard before fs.existsSync, and --version unknown-flag parity with base bc4b274); pre-existing --version behavior confirmed absent in git show bc4b274:package/bin/promptkit-os.js`
- [x] **AC-2 Diagnostic-only `INIT_CWD` classification**: Classify `INIT_CWD` safely via `statSync` inside `try/catch` (`unc_dir`, `unc_non_dir`, `missing_unc`, `inaccessible_unc`, `malformed_unc`, `non_unc`, `absent`) only on refused `%SystemRoot%` invocations (never for accepted explicit roots), never auto-adopt `INIT_CWD`, describe existing UNC `INIT_CWD` accurately as consistent with `cmd.exe`'s UNC fallback (never conclusive proof), acknowledge potential network filesystem access/latency on UNC `statSync()` without adding a timeout subsystem, and ensure filesystem errors never block refusal.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js (classifyInitCwd, formatSystemRootRefusal); package/README.md; scripts/tests/run-courier-integrity-pin-fixtures.sh`
- [x] **AC-3 Preserve `#925` guarantees & remediation accuracy**: Preserve all 44 `#925` courier fixtures and recovery state machine untouched, distinguish explicit positional root resolution from downstream `#925` PowerShell preflight safeguards on UNC shares, and verify recommended invocations (including native WSL Node, explicit absolute paths, and direct `pwsh` UNC node invocation).
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-courier-integrity-pin-fixtures.sh (46/46 cross-platform executable fixtures PASS on WSL/Linux including all 44 preserved #925 fixtures); 8-scenario empirical probe matrix on Windows 11 + WSL`
- [x] **AC-4 Housekeeping, allowlist, & dual-shell CI/audit**: Reconcile `#925` Task Record (`completed`/`Done`/`None`) and Scope Change Record (`Resulting Task State`/`Next Action` with historical approval preserved), update `package/README.md` and `CHANGELOG.md`, keep 4-file npm-pack allowlist untouched, pass dual-shell gates, exact-head CI (12/12, 0 skipped), and fresh adversarial audit on final PR head.
  - **Result**: `Pass`
  - **Evidence**: `Dual-shell local gates PASS; validate-execution-control PASS; Commit 1 (497d227) CI run 49227177094 (12/12) + Audit 1 (8026aa54 PASS); Commit 2 (75597050c18a5ab83f303a4df8d622c15fdb4441) exact-head CI run 49233557441 (12/12, 0 skipped) + final-head audit 4d5d8a28 (PASS, 0 blockers); PR #929 merged 2026-12-14T07:37:37Z at 7047ddee72db2a4e59233a1bcf4622c36408bc8b; Issue #924 closed COMPLETED (comment 7691223111).`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - single-issue PR 2 (#924) authorized by @lowqualityloey on 2026-12-14 06:09 UTC`
- **Soft Checkpoint**: `After root-resolution implementation and dual-platform courier test verification`
- **Hard Checkpoint**: `After dual-shell gates, push, exact-head CI (12/12), and fresh adversarial audit; stop before merge, issue closure, tagging, release, or #927/#926`
- **Event-Driven Checkpoints**: `Any red gate, baseline drift, or scope expansion`
- **Stop Conditions**: `Any failing gate or human review boundary reached`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-14 06:10 UTC`
- **Current Actor**: `Antigravity`
- **Next Action**: `Completed — PR #929 merged cleanly at 7047ddee72db2a4e59233a1bcf4622c36408bc8b and Issue #924 closed completed; carry forward mandatory release-npm.yml (dry_run=true) gate before next release.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-14 06:10 UTC` | `Antigravity` | `Created after @lowqualityloey authorized PR 2 (#924) under Level 2 (Controlled)` | `origin/main @ bc4b274; issue #924 comment 7686457796; empirical 8-scenario probe matrix` |
| `planned` | `in_progress` | `2026-12-14 06:12 UTC` | `Antigravity` | `Implemented fail-closed SystemRoot guard, relative/drive-relative guard, diagnostic INIT_CWD validator, #924 tests, and carried-forward #925 record reconciliation` | `package/bin/promptkit-os.js, package/README.md, 46 courier fixtures + win32 C:\WINDOWS tests, reconciled #925 records` |
| `in_progress` | `completed` | `2026-12-14 07:37 UTC` | `Antigravity` | `Maintainer authorized merge of PR #929 (--merge) and completed closure of Issue #924 after Commit 2 exact-head CI (12/12) and final-head adversarial audit PASS (0 blockers)` | `PR #929 MERGED at 7047ddee72db2a4e59233a1bcf4622c36408bc8b (head 75597050c18a5ab83f303a4df8d622c15fdb4441); CI 49233557441 12/12; audit 4d5d8a28 PASS; Issue #924 closed COMPLETED` |

## Evidence and Completion
- **Changed Files**:
  - `package/bin/promptkit-os.js` - `isWindowsSystemRoot(), isFullyQualifiedWindowsPath() (no .trim()), classifyInitCwd(), resolveProjectRoot() (explicit absolute precedence before INIT_CWD probe), shell-quoted #925-compatible refusal diagnostics before any fetch/staging/filesystem checks`
  - `package/README.md` - `document Windows SystemRoot/cmd.exe UNC safeguard, diagnostic-only INIT_CWD network-access limitation, and zero-mutation/zero-fetch refusal guarantee`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `#924 unit matrix + leading-whitespace & zero-statSync assertions + zero-side-effect --help/relative fixtures + all 44 existing #925 fixtures preserved (46 cross-platform executable fixtures + 8 win32-conditional subprocess fixtures when WSL UNC is available)`
  - `CHANGELOG.md` - `single [Unreleased] Fixed entry for #924 listing all 7 changed files and Commit 2 invariants/limitations`
  - `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` - `this Level 2 Task Record`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md` - `post-merge lifecycle reconciliation to completed / Done / Active Task Pointer: None`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md` - `post-merge Resulting Task State and Next Action update preserving 2026-12-14 05:03 UTC approval evidence`
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Empirical 8-scenario UNC/Windows/WSL probes on Windows 11; Commit 2 expanded run-courier-integrity-pin-fixtures.sh (46/46 cross-platform executable fixtures + 44 preserved #925 assertions + #924 unit matrix including leading-whitespace rejection and zero-statSync checks PASS in native-LF WSL clone; win32-conditional block in that script did not run under Git Bash due to GNU tar C: path quirk on host); live win32 C:\WINDOWS & UNC INIT_CWD subprocess suite on Windows node v26.15.0 (10/10 PASS, covering leading-whitespace local/UNC rejection on existing targets and --version unknown-flag parity with base bc4b274); dual-shell init-safety, behavioral (Bash 1235/0, PowerShell 1234/0), release-archive (39/0 both shells), validate-references, validate-workflow-invocation, check-math-labels, measure-tokens, measure-per-task-tokens, measure-ceremony-overhead, measure-turbo-overhead, validate-execution-control, check-changelog-entry, scan-staged-secrets, node --check, and git diff --check PASS. Diagnostic limitation: synchronous fs.statSync() on an arbitrary UNC INIT_CWD during refused SystemRoot runs may trigger network filesystem access/latency (no timeout subsystem added); --version was never supported in base bc4b274 and remains unsupported.`
- **CI Evidence**: `Commit 1 (497d2277f22dfa7ff53acf18b22699569206df47) exact-head CI run 49227177094 PASSED (12/12 jobs, 0 skipped); Commit 2 (75597050c18a5ab83f303a4df8d622c15fdb4441) exact-head CI run 49233557441 PASSED (12/12 jobs, 0 skipped).`
- **Review Evidence**: `Commit 1 independent adversarial audit (subagent 8026aa54-3b62-4eb1-987c-19201a371637 on 497d227) PASSED (0 blockers, 3 non-blocking observations). Commit 2 final-head independent adversarial audit (subagent 4d5d8a28-e218-4265-b11e-3f5dcad2ab14 on 75597050c18a5ab83f303a4df8d622c15fdb4441) PASSED (0 blockers, 3 non-blocking observations). Explicit maintainer merge approval on 2026-12-14; no formal GitHub PR review submitted.`
- **Commit Evidence**: `Commit 1: 497d2277f22dfa7ff53acf18b22699569206df47; Commit 2: 75597050c18a5ab83f303a4df8d622c15fdb4441; Merge commit on main: 7047ddee72db2a4e59233a1bcf4622c36408bc8b.`
- **Pull Request Evidence**: `PR #929 (https://github.com/lowqualityloey/promptkit-os/pull/929) MERGED via --merge at 2026-12-14T07:37:37Z into bc4b2747b2a2170bdd3b63e52a177381e6241ce4; remote/local branch deleted; Issue #924 closed COMPLETED (https://github.com/lowqualityloey/promptkit-os/issues/924#issuecomment-7691223111).`
- **Release Evidence**: `Not applicable — PR 2 implementation only; mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate required before the next release because package/bin/promptkit-os.js changed.`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass (exact-head CI 49233557441 12/12 PASS, final-head audit 4d5d8a28 PASS, merged at 7047ddee72db2a4e59233a1bcf4622c36408bc8b, Issue #924 closed COMPLETED)`
- **Changed-File Summary**: `Seven files in PR #929 (package/bin/promptkit-os.js, package/README.md, scripts/tests/run-courier-integrity-pin-fixtures.sh, CHANGELOG.md, docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md, docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md, docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md); reconciled to completed post-merge inside PR 3 (#927).`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `completed; @lowqualityloey authorized merge at 2026-12-14 07:36 UTC (PR #929 merged 2026-12-14T07:37:37Z as 7047ddee72db2a4e59233a1bcf4622c36408bc8b); Task Record reconciled in PR #927 branch.`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
