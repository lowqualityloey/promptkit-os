# Task Record: Issue #901 — tarball SHA-256 identity for courier installs

<a id="TASK-2026-12-10-901-courier-tarball-identity"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-10-901-courier-tarball-identity`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/901`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch feat/901-courier-tarball-identity cut from origin/main dc797d6 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, commits, push, and PR creation authorized. Merge, tag, release, deployment, and issue closure require explicit human authorization.`
- **Created**: `2026-12-10 00:00 UTC`

## Boundaries
- **Objective**: `Courier installs record the verified tarball digest in .promptkit/engine.json and pk:doctor reports it as archive provenance (Option A), honestly separated from installed-tree integrity and from consumer manifest-hash-verified.`
- **In Scope**:
  - `package/bin/promptkit-os.js`
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh`
  - `scripts/tests/run-release-archive-export-tests.sh`
  - `scripts/tests/run-release-archive-export-tests.ps1`
  - `.github/workflows/ci.yml`
  - `package/test/smoke.sh`
  - `workflows/doctor.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-09-899-release-observable-bounded.md`
  - `docs/tasks/TASK-2026-12-10-901-courier-tarball-identity.md`
- **Explicit Non-Goals**:
  - `No tree_sha256 (Option B rejected): tarball_sha256 is archive provenance only; extracted-file drift inside .promptkit is unmeasured and doctor says so.`
  - `No changes to git-submodule installs, the package/package.json allowlist, or #902.`
  - `No network writes, tags, releases, or workflow dispatches.`
- **Dependencies**: `origin/main dc797d6 (PR #906 merged); the merged #899 Task Record is reconciled to completed so strict execution-control sees exactly one active task.`
- **Risk**: `Low — the record is written after extract() with the already-verified digest; a write failure aborts loudly. Doctor's new row is read-only and fail-closed.`
- **Verification Condition**: `bash scripts/tests/run-doctor-tests.sh and pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1 both report 0 failures; run-init-safety-tests.{sh,ps1}, run-behavioral-contract-tests.{sh,ps1}, package/test/smoke.sh, and run-courier-integrity-pin-fixtures.sh pass; validate-references --strict, validate-execution-control --strict, scan-staged-secrets, check-changelog-entry, shellcheck -S warning, lint-powershell, and git diff --check pass; PR CI is 12/12 green.`

## Acceptance Criteria
- [x] **AC-1**: `Courier writes .promptkit/engine.json atomically on fresh install and --update with version, channel courier, release_tag v<version>, tarball_sha256 (exact verified 64-char lowercase hex), installed_at (UTC ISO-8601), preserving user files.`
  - **Result**: `Complete`
  - **Evidence**: `engineIdentityRecord()/writeEngineIdentity() in package/bin/promptkit-os.js (temp .engine.json.tmp-<pid> + rename, cleanup on error), called after extract() and before runInstaller() with the verified expectedDigest. run-courier-integrity-pin-fixtures.sh asserts the parsed record on every successful case (fresh, --force overlay, trusted override, --update replacement), asserts no temp leftovers, and asserts failed runs write no record; keep.txt preservation is asserted by the existing harness. package/test/smoke.sh asserts the record shape against the verified pin when PROMPTKIT_VERSION is set.`
- [x] **AC-2**: `Doctor (both twins, normal + --release, human + --json) reports exact version and tarball_sha256 with zero network calls; missing/malformed/mismatched identity fails closed.`
  - **Result**: `Complete`
  - **Evidence**: `engine-identity row emitted only for courier installs immediately after version: OK valid, MISSING absent, INCOMPLETE malformed/unreadable, DIVERGED stamp/pin disagreement (exit 1). Both twins validate JSON syntax, not just field presence: Bash requires one framed object with balanced, string-aware braces and no trailing comma (awk, normal mode stays dependency-free) and cross-checks with jq/python3/node when available; PowerShell parses strictly with System.Text.Json and rejects a leading BOM. Bash R26 and PowerShell R26 cover valid (normal + --release + --json), missing, malformed (non-JSON, malformed syntax with all five fields, trailing garbage, trailing comma, BOM, short digest), tampered (host-stamp mismatch), the reserved expected-sha DIVERGED path, and the absence of the row for a git install.`
- [x] **AC-3**: `Archive provenance is never claimed as installed-tree integrity, and manifest-hash-verified is distinguished from engine provenance.`
  - **Result**: `Complete`
  - **Evidence**: `Option A contract documented in workflows/doctor.md §2a: extracted-file drift inside .promptkit is unmeasured; the version row names manifest-hash-verified as consumer release-asset verification (asset_sha256 of the downstream artifact), reported separately from the engine-identity row. R26 asserts both wordings in both twins.`
- [x] **AC-4**: `package/package.json allowlist / npm-pack invariants stay intact; git installs unchanged.`
  - **Result**: `Complete`
  - **Evidence**: `package/package.json untouched; the engine-identity row is emitted only when .promptkit/.git is absent, and existing git-install doctor cases (R1-R25) are unchanged.`
- [x] **AC-5**: `Required repo gates pass with zero failures.`
  - **Result**: `Complete`
  - **Evidence**: `Local gates recorded in Phase 2 Verification below; PR CI 12/12 recorded in Execution-Control Evidence.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #901 implementation on feat/901-courier-tarball-identity: courier writer, both doctor twins, both test suites, courier fixtures, smoke checks, doctor docs, Task Records, changelog, benchmark restatement; then local gates, commit, push, PR. No merge/tag/release.`
- **Soft Checkpoint**: `After both doctor suites and the courier fixtures pass.`
- **Hard Checkpoint**: `After full Phase 2 gate sweep passes, before commit.`
- **Event-Driven Checkpoints**: `Any twin mismatch or gate failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without claiming tree integrity from tarball_sha256 or conflating manifest-hash-verified with engine provenance; any merge, tag, release, or deployment without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-10-901-courier-tarball-identity`
- **Start Time**: `2026-12-10 00:00 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `Human owner review and merge of PR #5; merge only on explicit authorization.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-10 00:00 UTC` | `Field Engineer` | `Scoped issue #901 and its clarifying comment (Option A chosen)` | `feat/901-courier-tarball-identity` |
| `planned` | `in_progress` | `2026-12-10 00:00 UTC` | `Field Engineer` | `Courier writer, both doctor twins, tests, and documentation implemented; local verification in progress` | `run-doctor-tests.sh/ps1, run-courier-integrity-pin-fixtures.sh` |

## Evidence and Completion
- **Changed Files**:
  - `package/bin/promptkit-os.js` - `engineIdentityRecord/writeEngineIdentity, atomic .promptkit/engine.json after extract()`
  - `scripts/check-doctor.sh` - `read_engine_identity/check_engine_identity (Option A, fail-closed) plus engine_identity_syntax_ok JSON syntax gate`
  - `scripts/check-doctor.ps1` - `Read-EngineIdentity/Check-EngineIdentity (Option A, fail-closed) plus ConvertFrom-Json syntax gate`
  - `scripts/tests/run-doctor-tests.sh` - `R26 engine-identity coverage`
  - `scripts/tests/run-doctor-tests.ps1` - `R26 engine-identity coverage`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `engine.json record assertions on success/failure cases`
  - `package/test/smoke.sh` - `engine.json shape and pin assertions`
  - `scripts/tests/run-release-archive-export-tests.sh` - `engine-identity MISSING for a git-less archive install, healthy run once the record exists`
  - `scripts/tests/run-release-archive-export-tests.ps1` - `same two assertions through the PowerShell twin`
  - `.github/workflows/ci.yml` - `pk:doctor self-audit fixture seeds the courier engine.json record`
  - `workflows/doctor.md` - `§2a engine-identity contract and manifest-hash-verified clarification`
  - `CHANGELOG.md` - `Unreleased #901 entry`
  - `docs/BENCHMARKS.md` - `restated at the implementation anchor`
  - `docs/tasks/TASK-2026-12-09-899-release-observable-bounded.md` - `merged #899 record reconciled to completed with PR #906 evidence`
  - `docs/tasks/TASK-2026-12-10-901-courier-tarball-identity.md` - `this record`
- **Scope Change Records**: `CI fixture follow-up (2026-12-10)`: CI proved that two release-archive export harnesses and the `pk:doctor` self-audit fixture install a git-less kit and then demand a clean doctor run, which the new fail-closed `engine-identity` row correctly refuses. Both harnesses now assert `engine-identity MISSING` for that install and a clean run once the courier record exists, and the self-audit fixture seeds the matching record. No other scope widened.
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`

## Phase 2 Verification
- **Planned gates**: `doctor suites (both shells); init-safety suites (both shells); behavioral contract suites (both shells); package/test/smoke.sh; run-courier-integrity-pin-fixtures.sh; validate-references --strict; validate-execution-control --strict; scan-staged-secrets; check-changelog-entry; shellcheck -S warning; lint-powershell; git diff --check.`
- **Results**: `Release-archive export harnesses (Bash and PowerShell) 33/33 each: they assert the new engine-identity MISSING expectation for a git-less install and a healthy run once the courier record exists; the CI pk:doctor self-audit fixture seeds a matching record. R26 also pins trailing-comma rejection in both shells, a leading BOM in both, the reserved expected-sha DIVERGED path, and no engine-identity row for git installs. Bash doctor suite 110 passed / 0 failed / 0 skipped (R8, R10, R15, R26 green, including the malformed-syntax and trailing-garbage cases); PowerShell doctor shard 4 (R8-R26, the only shard with courier installs) 27/0 with R26 green, after a full-suite 111/0 run before the syntax gate. Bash init-safety suite passed. PowerShell init-safety suite passed in WSL (EXIT=0). Bash behavioral 1231/0 and PowerShell behavioral 1231/0 after the BENCHMARKS restatement at 0bd257a. Courier fixtures 27/27. package/test/smoke.sh SKIP (PROMPTKIT_VERSION unset; the network path runs in the release job). validate-references --strict exit 0; validate-execution-control --strict --authorization-baseline origin/main VALID|RECORDS=118; scan-staged-secrets exit 0; check-changelog-entry PASS; shellcheck -S warning clean on the edited shells; lint-powershell.ps1 0 findings across 91 scripts; git diff --check clean; measure-tokens, measure-per-task-tokens, measure-turbo-overhead, and measure-ceremony-overhead --strict PASS.`

## Execution-Control Evidence
- **Verification Evidence**: `Local gate sweep at the record commit: Bash doctor 110/0, PowerShell doctor shard 4 27/0 (R26 green), PowerShell init-safety EXIT=0, Bash init-safety passed, behavioral suites 1231/0 in both shells, courier fixtures 27/27, smoke SKIP (no PROMPTKIT_VERSION), and every static gate green (see Phase 2 Verification).`
- **CI Evidence**: `PR #907: 12/12 checks pass on head 625b35d (run 48568587442). The audit-fix commit that follows is docs, tests, and strict-parse logic only and carries its own green run in the PR checks.`
- **Review Evidence**: `Human review pending; no reviewer findings yet.`
- **Commit Evidence**: `0bd257a (courier writer, doctor twins, tests, docs, CHANGELOG, #899 reconciliation) + 919f2dd (BENCHMARKS restatement at 0bd257a) + 665f724 (JSON syntax parity in both twins) + 211784a (record evidence) + df86787 (archive fixtures and CI self-audit) + 625b35d (scope change record) + the audit-fix commit (strict System.Text.Json parse, trailing-comma and BOM cases, pin mismatch, git-install absence), explicit paths, no AI attribution trailer.`
- **Pull Request Evidence**: `PR #907 (https://github.com/lowqualityloey/promptkit-os/pull/907) opened against main from feat/901-courier-tarball-identity; 12/12 checks green on 625b35d; not merged. (The repository already carries PR #906, so the requested "PR #5" is this repo's next number, #907.)`
- **Release Evidence**: `N/A — no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `in_progress`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `Courier writer, both doctor twins, both doctor suites, courier fixtures, smoke checks, doctor workflow docs, CHANGELOG, BENCHMARKS, the merged #899 record reconciliation, and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `in_progress; Field Engineer; 2026-12-10. Implementation and local verification in progress; execution stays in_progress until the human owner reviews and merges PR #5.`
