# Task Record: Courier Upgrade Integrity, Representative Windows Preflight, and Verified Rollback Handshake (#925)
<a id="TASK-2026-12-14-925-courier-upgrade-recovery"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-14-925-courier-upgrade-recovery`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/925#issuecomment-7686457266 (amended #925 acceptance criteria; Level 2 confirmed via workflows/route.md)`
- **Owner / Actor**: `Maintainer @lowqualityloey (task owner and approver); Antigravity (implementation on fix/925-courier-upgrade-recovery)`
- **Execution Scope**: `Branch fix/925-courier-upgrade-recovery off origin/main (375fc9aca82aff9607754519aa5ead8c081478b4) for Issue #925 only: representative Windows preflight probe, courier backup retention across runInstaller() (fresh, --update, --force Option A), PROMPTKIT_TX_STATUS_FILE verified handshake and strict transition precedence, verified Step 7 rollback reporting in init.sh and init.ps1, fault-injection regression tests, and package/README.md documentation.`
- **Approval Boundary**: `Implementation, dual-shell verification, branch push, PR creation with Refs #925, exact-head CI verification, and adversarial self-audit only. Merge, auto-merge, issue #925 closure, release-npm.yml dry run, tagging, publication, and #924/#927/#926 remain human-authorized boundaries outside this run.`
- **Created**: `2026-12-14 03:25 UTC`

## Boundaries
- **Objective**: Prevent the npm courier (`package/bin/promptkit-os.js`) from leaving a half-upgraded or inconsistently reported `.promptkit/` tree when Windows `pwsh` rejects `init.ps1` (e.g., `RemoteSigned` on UNC paths) or when `init.{sh,ps1}` fails or cancels, without silently bypassing execution policy or blindly falling back to Bash.
- **In Scope**:
  - `package/bin/promptkit-os.js` - representative Windows `pwsh` preflight probe, backup retention across `runInstaller()`, `--force` Option A pre-overlay backup with recursive structural verification, `failedSlot` collision protection, `PROMPTKIT_TX_STATUS_FILE` parser and spawn-error/exit-code precedence engine, and shell-quoted platform/mode-aware remediation
  - `init.sh` - `PROMPTKIT_TX_STATUS_FILE` transitions (`ENTERED`, `PRE_MUTATION_CANCEL`, `PRE_MUTATION_ABORT`, `COMMIT_STARTED`, `COMMITTED`, `ROLLBACK_CONFIRMED`, `ROLLBACK_FAILED`) and verified Step 7 rollback preserving `$BACKUP_DIR` on failure
  - `init.ps1` - exact PowerShell parity for `PROMPTKIT_TX_STATUS_FILE` and verified Step 7 rollback (removing swallowed `-ErrorAction SilentlyContinue` rollback failures)
  - `package/README.md` - accurate `--update`/`--force` recovery contract (recursive structural verification) and documented limitations (non-atomic multi-file recovery, empty newly created dirs, abrupt termination, non-locked concurrent invocations)
  - `package/test/smoke.sh` - zero leftover guard after courier runs
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - courier fault-injection and precedence test matrix (retrospectively accepted in `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md`)
  - `scripts/tests/run-init-safety-tests.sh` - Bash `PROMPTKIT_TX_STATUS_FILE` and rollback verification (Test 41a-f)
  - `scripts/tests/run-init-safety-tests.ps1` - PowerShell `PROMPTKIT_TX_STATUS_FILE` and rollback verification (Test 41a-f)
  - `CHANGELOG.md` - single `[Unreleased]` Fixed entry for `#925`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md` - this Level 2 Task Record
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md` - retrospective Scope Change Record accepting `scripts/tests/run-courier-integrity-pin-fixtures.sh` (approved `2026-12-14 05:03 UTC`)
- **Explicit Non-Goals**:
  - `No silent -ExecutionPolicy Bypass; no automatic Bash fallback after arbitrary PowerShell failure; no cross-process lockfile subsystem; no full filesystem crash journal; no changes for #924, #927, or #926; no changes to the 4-file npm-pack allowlist (package.json, README.md, bin/promptkit-os.js, LICENSE); no merge, tag, release, or issue closure.`
- **Dependencies**: `Pinned origin/main 375fc9aca82aff9607754519aa5ead8c081478b4; mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate required before the next release because package/bin/promptkit-os.js changed.`
- **Risk**: `Medium` - `Courier/installer transaction handling touches consumer-owned project files and kit replacement paths; mitigated by strict state-transition validation, preserving recovery artifacts on any unverified/contradictory/unclassified state, legacy exit-0 compatibility, recursive non-symlink-following backup structural verification, collision-preserving recovery guards, and 44 fault-injection fixtures plus dual-shell init-safety tests (Test 41a-f).`
- **Verification Condition**: `Courier fault-injection fixtures, dual-shell init-safety/behavioral/archive tests, all strict repository gates, exact-head CI (12/12, 0 skipped), and a fresh independent adversarial final-head audit pass.`

## Acceptance Criteria
- [x] **AC-1 Representative Windows preflight without policy bypass**: `preflightInstaller()` probes `pwsh -NoProfile -File` inside the staging directory (same filesystem/UNC share and unsigned provenance), always cleans up the probe, never passes `-ExecutionPolicy Bypass`, leaves `.promptkit/` untouched on rejection, and prints platform-aware intended-version remediation without recommending the stale `.promptkit/init.sh`, without guaranteeing mapped drives bypass `RemoteSigned`, and without presenting `git submodule` as a drop-in courier upgrade.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js; scripts/tests/run-courier-integrity-pin-fixtures.sh (preflight policy rejection, ENOENT, pass, non-bypass argv, and zero-leftover assertions)`
- [x] **AC-2 Backup retention, `--force` Option A structural verification, and collision safety**: `--update` and `--force` create a sibling backup (`backupKitTree()` with recursive `lstat`/`readlink` structural verification for `--force`: relative paths, entry types, regular-file sizes, symlink targets, no symlink traversal) before mutating `.promptkit/`, retain it across `writeEngineIdentity()` and `runInstaller()`, refuse pre-existing backup or `failedSlot` targets without overwriting, clean up backup only on confirmed/legacy exit-0 success (reporting cleanup failures loudly), and abort `--force` before mutation if backup creation or structural verification fails.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js; scripts/tests/run-courier-integrity-pin-fixtures.sh (backup collision file/dir, nested/symlink/engine.json structural verification, failedSlot collision preservation, confirmed commit cleanup, rollback restore, and preserved-backup fixtures)`
- [x] **AC-3 Verified `PROMPTKIT_TX_STATUS_FILE` handshake & strict precedence**: `init.sh` and `init.ps1` emit canonical stage transitions and verify every Step 7 rollback remove/restore without swallowing errors (preserving `$BACKUP_DIR` on `ROLLBACK_FAILED`), stay zero-I/O when the env var is unset, and `promptkit-os.js` always reads `PROMPTKIT_TX_STATUS_FILE` even when `runRes.error` exists — distinguishing courier-detected pre-spawn failures from `spawnSync()` errors, restoring only on verified pre-launch/`MISSING` or consistent abort/rollback states, preserving recovery artifacts on contradictory/unclassified/dangling/post-commit failures, and formatting shell-quoted retry commands preserving mode, flags, and project root.
  - **Result**: `Pass`
  - **Evidence**: `init.sh; init.ps1; package/bin/promptkit-os.js; scripts/tests/run-courier-integrity-pin-fixtures.sh (44 fixtures + spawn-error/quoting/unit fault-injection matrix); scripts/tests/run-init-safety-tests.{sh,ps1} (Test 41a-f)`
- [x] **AC-4 Documented limitations & npm-pack allowlist preserved**: `package/README.md` accurately documents recursive structural verification, conditional verified-rollback vs uncertain-state preservation guarantees, non-atomic multi-file recovery, empty newly created directories, abrupt termination (`SIGKILL`), and unguarded concurrent courier invocations; 4-file npm-pack allowlist unchanged; mandatory pre-release `release-npm.yml` dry run flagged.
  - **Result**: `Pass`
  - **Evidence**: `package/README.md; package/package.json unchanged; package/test/smoke.sh leftover guards`
- [x] **AC-5 Dual-shell local gates, exact-head CI, and adversarial self-audit**: Full local dual-shell verification, exact-head CI (12/12, 0 skipped), retrospective Scope Change Record approval, and fresh independent adversarial final-head audit pass on PR #928.
  - **Result**: `Pass`
  - **Evidence**: `Commit 1 (a2c191d) CI 49208719874 (12/12, 0 skipped) + Commit 1 audit (subagent 51ddbb64); Commit 2 (19941cf) CI 49212343457 (12/12, 0 skipped) + maintainer review; Commit 3 retrospective Scope Change Record approved 2026-12-14 05:03 UTC and targeted fixes re-verified across both shells (44/44 courier fixtures, Bash/PowerShell init-safety Test 41a-f, behavioral, archive, execution-control, changelog, secret scans); Commit 3 fresh exact-head CI and fresh final-head adversarial review evidence recorded on PR #928.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - single-issue PR 1 (#925) authorized by @lowqualityloey on 2026-12-14`
- **Soft Checkpoint**: `After courier/installer implementation and fault-injection fixture pass`
- **Hard Checkpoint**: `After full dual-shell verification, exact-head CI, and fresh adversarial self-audit; stop before merge, issue closure, tagging, release, or #924/#927/#926`
- **Event-Driven Checkpoints**: `Any red local or CI gate, scope expansion, or audit finding`
- **Stop Conditions**: `Any failing gate, baseline drift, or human review boundary reached`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-14 03:25 UTC`
- **Current Actor**: `Antigravity`
- **Next Action**: `None — PR #928 merged at bc4b2747b2a2170bdd3b63e52a177381e6241ce4 and Issue #925 closed completed; mandatory .github/workflows/release-npm.yml (dry_run=true) gate remains required before the next release.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-14 03:25 UTC` | `Antigravity` | `Created after @lowqualityloey authorized PR 1 (#925) under Level 2 (Controlled)` | `origin/main @ 375fc9a; issue #925 comment 7686457266` |
| `planned` | `in_progress` | `2026-12-14 03:26 UTC` | `Antigravity` | `Implemented Commit 1-2 (#925 core, audit fixes) and Commit 3 targeted fixes after retrospective scope approval (2026-12-14 05:03 UTC)` | `Commit 1 a2c191d (CI 49208719874 12/12), Commit 2 19941cf (CI 49212343457 12/12), Commit 3 e1bd189, PR #928, scope-001` |
| `in_progress` | `completed` | `2026-12-14 05:48 UTC` | `Antigravity` | `PR #928 merged via --merge on maintainer merge authorization; Issue #925 closed completed` | `Merge commit bc4b2747b2a2170bdd3b63e52a177381e6241ce4; CI 49218772569 (12/12); final audit 7c470978 PASS` |

## Evidence and Completion
- **Changed Files**:
  - `package/bin/promptkit-os.js` - `representative Windows preflight probe, backup retention across runInstaller(), --force Option A backup with recursive lstat/readlink structural verification, failedSlot collision guard, PROMPTKIT_TX_STATUS_FILE always-read & spawn-error/exit-code precedence, and shell-quoted platform/mode-aware remediation`
  - `init.sh` - `PROMPTKIT_TX_STATUS_FILE stage tracking and verified Step 7 rollback preserving $BACKUP_DIR on failure`
  - `init.ps1` - `PowerShell parity for PROMPTKIT_TX_STATUS_FILE stage tracking and verified Step 7 rollback`
  - `package/README.md` - `accurate upgrade recovery contract (recursive structural verification, conditional guarantees) and documented limitations (empty dirs, SIGKILL, non-locked concurrency)`
  - `package/test/smoke.sh` - `assert zero backup, staging, or preflight-probe leftovers after courier runs`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `expanded to 44 fixtures plus unit/fault-injection matrix covering preflight (non-bypass argv guard), handshake, spawn-error contradiction/unclassified preservation, recursive structural verification, backup/failedSlot collisions, shell quoting with spaced paths, rollback, cancel, crash, signal-name reporting, restore failure, and backup-cleanup failure`
  - `scripts/tests/run-init-safety-tests.sh` - `Test 41a-f covering Bash PROMPTKIT_TX_STATUS_FILE committed, pre-mutation abort, unwritable status file, commit-time ROLLBACK_CONFIRMED, ROLLBACK_FAILED with preserved backup dir, and post-commit Step 8 assert failure`
  - `scripts/tests/run-init-safety-tests.ps1` - `Test 41a-f covering PowerShell PROMPTKIT_TX_STATUS_FILE committed, pre-mutation abort, unwritable status file, commit-time ROLLBACK_CONFIRMED, ROLLBACK_FAILED with preserved backup dir, and post-commit Step 8 assert failure`
  - `CHANGELOG.md` - `single [Unreleased] Fixed entry for #925 listing all 11 changed files`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md` - `this Level 2 Task Record`
  - `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md` - `retrospective Scope Change Record documenting maintainer acceptance (2026-12-14 05:03 UTC) of scripts/tests/run-courier-integrity-pin-fixtures.sh`
- **Scope Change Records**: `docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md (SCOPE-2026-12-14-TASK-2026-12-14-925-courier-upgrade-recovery-001; Approved retrospectively 2026-12-14 05:03 UTC)`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Dual-shell local verification passed on Commit 3 tree: run-courier-integrity-pin-fixtures.sh (44/44 executable courier fixtures + #925 unit/preflight/handshake/spawn-error/recursive-backup/failedSlot-collision/quoting/restore/cleanup fault-injection assertions PASS in native-LF WSL clone), run-init-safety-tests.sh (PASS in native-LF WSL clone including Test 41a-f and manifest coverage guard for init.sh/init.ps1), run-init-safety-tests.ps1 (PASS in pwsh 7.7.1 with Git Bash on PATH including Test 41a-f and Test 36p), run-behavioral-contract-tests.sh (1235/0 PASS in native-LF WSL clone), run-behavioral-contract-tests.ps1 (1234/0 PASS), run-release-archive-export-tests.{sh,ps1} (39/0 PASS both shells), validate-references.{sh,ps1} --strict . (PASS), validate-workflow-invocation.{sh,ps1} (PASS, 26 rows), validate-execution-control.{sh,ps1} --strict --authorization-baseline origin/main (PASS), check-math-labels.{sh,ps1} (PASS), measure-tokens.{sh,ps1} --strict (BALANCED 2369/2425 PASS, LITE 1424/1450 PASS), measure-per-task-tokens.{sh,ps1} --strict (PASS), measure-ceremony-overhead.{sh,ps1} --strict (PASS), measure-turbo-overhead.{sh,ps1} --strict (PASS), check-changelog-entry.{sh,ps1} (PASS), scan-staged-secrets.{sh,ps1} (PASS on staged diff), node --check package/bin/promptkit-os.js (0), bash -n init.sh (0), pwsh AST parse init.ps1 and run-init-safety-tests.ps1 (0 errors), and git diff --check (clean).`
- **CI Evidence**: `Commit 1 (a2c191d5bcc1571ed44ed2cfecf6b22963209be4): exact-head CI 49208719874 (12/12, 0 skipped). Commit 2 (19941cf7b05ea29cb363e12cadc44bcf88297675): exact-head CI 49212343457 (12/12, 0 skipped). Final Commit 3 (e1bd189035514d792d87bcc1634b90ba617b1797): exact-head CI 49218772569 (12/12 jobs passed, 0 skipped).`
- **Review Evidence**: `(1) Commit 1 independent audit (subagent 51ddbb64-4317-4fdd-b3f0-d770e3517770) -> fixed in Commit 2. (2) Commit 2 regression CI + maintainer-relayed review -> fixed with retrospective Scope Change Record in Commit 3 (2026-12-14 05:03 UTC). (3) Fresh independent adversarial final-head review on e1bd189 (subagent 7c470978-8acb-430a-ac7d-5a47983f9a38): PASS (0 blockers/defects; 2 minor non-blocking observations accepted). No formal GitHub PR review submitted; human merge authorization granted 2026-12-14 05:48 UTC.`
- **Commit Evidence**: `Commit 1: a2c191d5bcc1571ed44ed2cfecf6b22963209be4; Commit 2: 19941cf7b05ea29cb363e12cadc44bcf88297675; Commit 3: e1bd189035514d792d87bcc1634b90ba617b1797; Merge commit on main: bc4b2747b2a2170bdd3b63e52a177381e6241ce4.`
- **Pull Request Evidence**: `https://github.com/lowqualityloey/promptkit-os/pull/928 (MERGED via --merge at 2026-12-14T05:48:45Z; remote/local branch fix/925-courier-upgrade-recovery deleted; Issue #925 closed COMPLETED at https://github.com/lowqualityloey/promptkit-os/issues/925#issuecomment-7689041315).`
- **Release Evidence**: `Pending pre-release gate — mandatory manual .github/workflows/release-npm.yml (dry_run=true) dry run required before the next release because package/bin/promptkit-os.js changed.`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass; AC-5 Pass (CI 49218772569 12/12 on e1bd189, final audit 7c470978 PASS, merged at bc4b274, Issue #925 closed completed)`
- **Changed-File Summary**: `Eleven files merged in PR #928 (package/bin/promptkit-os.js, init.sh, init.ps1, package/README.md, package/test/smoke.sh, scripts/tests/run-courier-integrity-pin-fixtures.sh, scripts/tests/run-init-safety-tests.sh, scripts/tests/run-init-safety-tests.ps1, CHANGELOG.md, docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.md, docs/tasks/TASK-2026-12-14-925-courier-upgrade-recovery.scope-001.md); post-merge lifecycle reconciliation completed in PR 2 (#924).`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `completed; Antigravity (on @lowqualityloey merge authorization); 2026-12-14 05:48 UTC`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
