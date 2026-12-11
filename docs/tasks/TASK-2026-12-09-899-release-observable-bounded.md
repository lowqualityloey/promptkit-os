# Task Record: Issue #899 — observable, bounded `pk:doctor --release`

<a id="TASK-2026-12-09-899-release-observable-bounded"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-09-899-release-observable-bounded`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/899`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch perf/899-release-observable-bounded cut from origin/main 0928354 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits authorized. Push, pull-request creation, merge, tag, release, deployment, and issue closure require explicit human authorization.`
- **Created**: `2026-12-09 00:00 UTC`

## Boundaries
- **Objective**: `Make pk:doctor --release observable and bounded: explicit offline mode that never invokes gh and never certifies, per-call gh timeouts with stage-specific UNAVAILABLE diagnostics, stage timing in human and --json output, and single-invocation response reuse.`
- **In Scope**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `workflows/doctor.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-08-900-plan-handoff-digest.md`
  - `docs/tasks/TASK-2026-12-09-899-release-observable-bounded.md`
- **Explicit Non-Goals**:
  - `No cross-run cache; responses are reused only within one invocation so a later run cannot hide a change.`
  - `No default weakening: online --release stays fail-closed, read-only, and unchanged for valid inputs.`
  - `No network writes, tags, releases, or workflow dispatches.`
  - `No changes to #901 or #902.`
- **Dependencies**: `origin/main 0928354 (PR #905 merged); the merged #900 Task Record is reconciled to completed so strict execution-control sees exactly one active task.`
- **Risk**: `Low — both twins are read-only and the new offline path only downgrades a would-be MATCH to INCOMPLETE. The timeout wrapper kills an over-budget gh call and fails that stage closed.`
- **Verification Condition**: `bash scripts/tests/run-doctor-tests.sh and pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1 both report 0 failures; run-behavioral-contract-tests.{sh,ps1} pass; validate-references --strict, validate-execution-control --strict, scan-staged-secrets, check-changelog-entry, shellcheck -S warning, lint-powershell, measure-tokens/per-task/turbo/ceremony --strict, and git diff --check pass; PR CI is 12/12 green.`

## Acceptance Criteria
- [x] **AC-1**: `--release --offline (and PK_DOCTOR_OFFLINE=1) completes a fixture without invoking gh and marks the GitHub surface SKIP(network), exiting nonzero.`
  - **Result**: `Complete`
  - **Evidence**: `Bash R21 and PowerShell R22 cover --offline and PK_DOCTOR_OFFLINE=1 with --release, assert SKIP(network), offline=1, exit 1, and an empty gh call log; both also assert the env switch alone stays in normal health mode (exit 0, no release-consistency row) and --fix does not exit 2. Both cover offline with a missing manifest and require gh.status=SKIP(network) while release-github is skipped.`
- [x] **AC-2**: `Full mode prints a stage line with elapsed time for each local and network phase before the final verdict.`
  - **Result**: `Complete`
  - **Evidence**: `release-local, release-tag, release-github, and release-assets each emit stage <name>: <status> (<n>ms) before the verdict; Bash R22 and PowerShell R23 assert all four lines and their order.`
- [x] **AC-3**: `A mocked gh that sleeps or returns malformed JSON produces a stage-specific UNAVAILABLE/INCOMPLETE diagnostic, not an unbounded wait.`
  - **Result**: `Complete`
  - **Evidence**: `PK_DOCTOR_GH_TIMEOUT=1 kills a 5s/10s mock and reports timed out after 1s (stage=release-github); malformed JSON reports unparseable JSON (stage=release-github). Bash R23/R24 and PowerShell R24/R25 assert UNAVAILABLE and bounded wall time.`
- [x] **AC-4**: `Repeating the check does not duplicate identical gh api calls within one invocation.`
  - **Result**: `Complete`
  - **Evidence**: `Per-endpoint cache in both twins; Bash R22 and PowerShell R23 assert exactly two unique calls (releases/latest and git/ref/tags/<tag>) with no duplicate endpoint.`
- [x] **AC-5**: `Existing MATCH/STALE/INCOMPLETE/UNAVAILABLE semantics and exit codes remain unchanged when inputs are valid.`
  - **Result**: `Complete`
  - **Evidence**: `The complete MATCH regression (R1/R2) still exits 0 with five MATCH surfaces and a valid JSON schema; R2-R20/R3-R21 stale, incomplete, unavailable, waiver, and courier cases are unchanged.`
- [x] **AC-6**: `Tests cover local-only success, network skipped, network slow, network malformed, and a complete MATCH.`
  - **Result**: `Complete`
  - **Evidence**: `Bash R21-R24 and PowerShell R22-R25 plus the unchanged local-only/complete MATCH regressions; R21/R22 also assert env-with-release offline mode, env-alone normal health and --fix behavior, and offline missing-manifest SKIP(network).`
- [x] **AC-7**: `Documentation states the expected runtime and minimum timeout for CI.`
  - **Result**: `Complete`
  - **Evidence**: `workflows/doctor.md documents --release --offline, PK_DOCTOR_GH_TIMEOUT (default 30, range 1-600), 2-3 calls (up to 7), under 10 seconds online. The CI step budget is stated as a formula: at most 7 sequential gh api calls, each bounded by PK_DOCTOR_GH_TIMEOUT (default 30) plus a 5-second kill grace, so the GitHub-stage worst case is 7 * (timeout + 5) seconds (245 seconds at the default); a 120-second step budget covers only about four worst-case calls and must not be presented as covering the maximum.`
- [x] **AC-8**: `Required repo gates pass with zero failures.`
  - **Result**: `Complete`
  - **Evidence**: `Local gates pass after the audit fix: Bash doctor 109/0/0; PowerShell doctor 110/0/0; both behavioral suites 1231/0; references, execution-control (117 records), staged secrets, changelog, diff-check, shellcheck, PSScriptAnalyzer (0 findings), tokens, per-task, turbo, and ceremony. PR #906 head 1a99970b35b6f7274034f53e6d529b023ea289a5 is 12/12 green (run 48229861072), after the offline-scoping fix b79751c, the audit-fix commit c3232bb, head 3e276a6 (run 48225748285), and both earlier green heads.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #899 implementation on perf/899-release-observable-bounded: both twins, both test suites, doctor docs, Task Record, changelog, benchmark restatement; then local gates; no merge/tag/release.`
- **Soft Checkpoint**: `After both doctor suites pass.`
- **Hard Checkpoint**: `After full Phase 2 gate sweep passes, before commit.`
- **Event-Driven Checkpoints**: `Any twin mismatch or gate failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening the offline or bounded-probe contract; any push, PR, merge, tag, release, or deployment without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-09 00:00 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `None.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-09 00:00 UTC` | `Field Engineer` | `Scoped issue #899 and its clarifying comment` | `perf/899-release-observable-bounded` |
| `planned` | `in_progress` | `2026-12-09 00:00 UTC` | `Field Engineer` | `Both twins, tests, and documentation implemented; local verification in progress` | `run-doctor-tests.sh/ps1` |
| `in_progress` | `completed` | `2026-12-10 00:00 UTC` | `Field Engineer` | `PR #906 merged into main at dc797d6; issue #899 closed; record reconciled so strict execution-control sees exactly one active task (#901)` | `PR #906 head a85d2d6, CI run 48527626194 12/12` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-doctor.sh` - `--offline, bounded/cached gh, four staged timings, offline JSON fields`
  - `scripts/check-doctor.ps1` - `-Offline, bounded process gh with async reads, same cache/stages/JSON`
  - `scripts/tests/run-doctor-tests.sh` - `R7 offline update plus R21-R24`
  - `scripts/tests/run-doctor-tests.ps1` - `R7 offline update plus R22-R25`
  - `workflows/doctor.md` - `offline, timeout, runtime, CI budget, stage and JSON contract`
  - `CHANGELOG.md` - `Unreleased #899 entry`
  - `docs/BENCHMARKS.md` - `banner, diagram, inventory, and §11 restated at the implementation anchor; §3/§8/§9 unchanged`
  - `docs/tasks/TASK-2026-12-08-900-plan-handoff-digest.md` - `merged #900 record reconciled to completed with PR #905 evidence`
  - `docs/tasks/TASK-2026-12-09-899-release-observable-bounded.md` - `this record`
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`

## Phase 2 Verification
- **Planned gates**: `doctor suites (both shells); behavioral contract suites (both shells); validate-references --strict; validate-execution-control --strict; scan-staged-secrets; check-changelog-entry; git diff --check; shellcheck -S warning; lint-powershell; measure-tokens/per-task/turbo/ceremony --strict; YAML syntax check.`
- **Results**: `After the audit fix: Bash doctor suite Passed 108 | Failed 0 | Skipped 0; PowerShell doctor suite Passed 110 | Failed 0 | Skipped 0 (env-alone and missing-manifest offline assertions included). Bash behavioral: Passed 1231 | Failed 0. PowerShell behavioral: Passed 1231 | Failed 0. validate-references --strict: all references valid. validate-execution-control --strict --authorization-baseline origin/main: VALID|AUTHORIZATION_EVIDENCE=COMPLETE, VALID|RECORDS=117. scan-staged-secrets: exit 0. check-changelog-entry: CHANGELOG_GATE|PASS. git diff --check: clean. shellcheck -S warning: clean. lint-powershell: 0 findings across 91 scripts. measure-tokens --strict, measure-per-task-tokens --strict, measure-turbo-overhead --strict, measure-ceremony-overhead --strict: all PASS.`

## Execution-Control Evidence
- **Verification Evidence**: `Local gates pass on the final local tree (1a99970 plus the watchdog/CI-budget fixes): Bash doctor 109/0/0 (R25 forces the shell-watchdog fallback with PK_DOCTOR_FORCE_WATCHDOG=1 and asserts slow and fast calls leave no watchdog or mock child behind), PowerShell doctor 110/0/0, both behavioral suites 1231/0, references valid, execution-control VALID|RECORDS=117, secrets clean, changelog PASS, diff-check clean, shellcheck clean, PSScriptAnalyzer 0 findings, and all four measurement gates PASS. docs/BENCHMARKS.md is restated anchored to 4e4ac37 (the commit that carries the current measured figures): full set 141,534 → 141,673 tok (+139) for the CI-budget wording, cumulative 140,810 → 141,673 (+863); §3/§8/§9 unchanged because only workflows/doctor.md moved.`
- **CI Evidence**: `PR #906 head 1a99970b35b6f7274034f53e6d529b023ea289a5: 12/12 GitHub Actions checks pass (run 48229861072). This includes Linux and Windows docs/contracts, all code shards, both lint/validate gates, and the staged-secret scan. Earlier heads 3e276a6 (run 48225748285), 4cfb460 (run 48221652960), and a9c0593 (run 48222792046) were also 12/12.`
- **Review Evidence**: `Human review pending; no reviewer findings yet.`
- **Commit Evidence**: `fb64b4d (implementation and tests) + 47de839 (BENCHMARKS restatement at fb64b4d) + f87c1db (CHANGELOG heading merge) + 4cfb460/a9c0593 (record evidence) + c3232bb (offline env and early-return fix) + 3e276a6 (audit-fix record) + b79751c (offline env scoping to explicit release) + 1a99970 (BENCHMARKS restated at b79751c) on perf/899-release-observable-bounded, explicit paths, no AI attribution trailer.`
- **Pull Request Evidence**: `PR #906 (https://github.com/lowqualityloey/promptkit-os/pull/906) merged into main at dc797d6 from perf/899-release-observable-bounded; final head a85d2d6, 12/12 GitHub Actions checks pass (run 48527626194). Issue #899 closed.`
- **Release Evidence**: `N/A — no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete; AC-6 Complete; AC-7 Complete; AC-8 Complete.`
- **Changed-File Summary**: `9 files: both doctor twins, both doctor suites, doctor workflow docs, CHANGELOG, BENCHMARKS, the merged #900 record reconciliation, and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `completed; Field Engineer; 2026-12-10. PR #906 merged into main at dc797d6 (final head a85d2d6, CI run 48527626194, 12/12); issue #899 closed. This record is reconciled to completed with a None active-task pointer so strict execution-control sees exactly one active task (#901).`
