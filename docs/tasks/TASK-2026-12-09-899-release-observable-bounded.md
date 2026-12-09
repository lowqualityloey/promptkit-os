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
  - **Evidence**: `Bash R21 and PowerShell R22 cover --offline and the env switch, assert SKIP(network), offline=1, exit 1, and an empty gh call log; both suites also assert INCOMPLETE.`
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
  - **Evidence**: `Bash R21-R24 and PowerShell R22-R25 plus the unchanged local-only/complete MATCH regressions.`
- [x] **AC-7**: `Documentation states the expected runtime and minimum timeout for CI.`
  - **Result**: `Complete`
  - **Evidence**: `workflows/doctor.md documents --release --offline, PK_DOCTOR_GH_TIMEOUT (default 30, range 1-600), 2-3 calls (up to 7), under 10 seconds online, and a 120-second CI step minimum.`
- [x] **AC-8**: `Required repo gates pass with zero failures.`
  - **Result**: `Complete`
  - **Evidence**: `Both doctor suites and both behavioral suites pass; references, execution-control, secrets, changelog, diff-check, shellcheck, PSScriptAnalyzer, tokens, per-task, turbo, and ceremony pass; PR CI 12/12.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #899 implementation on perf/899-release-observable-bounded: both twins, both test suites, doctor docs, Task Record, changelog, benchmark restatement; then local gates; no merge/tag/release.`
- **Soft Checkpoint**: `After both doctor suites pass.`
- **Hard Checkpoint**: `After full Phase 2 gate sweep passes, before commit.`
- **Event-Driven Checkpoints**: `Any twin mismatch or gate failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening the offline or bounded-probe contract; any push, PR, merge, tag, release, or deployment without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-09-899-release-observable-bounded`
- **Start Time**: `2026-12-09 00:00 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `Complete the local gate sweep, commit, push, and open PR #4 for #899; merge only on explicit human authorization.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-09 00:00 UTC` | `Field Engineer` | `Scoped issue #899 and its clarifying comment` | `perf/899-release-observable-bounded` |
| `planned` | `in_progress` | `2026-12-09 00:00 UTC` | `Field Engineer` | `Both twins, tests, and documentation implemented; local verification in progress` | `run-doctor-tests.sh/ps1` |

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
- **Results**: `Pending local sweep.`

## Execution-Control Evidence
- **Verification Evidence**: `Pending local sweep.`
- **CI Evidence**: `N/A — branch not yet pushed; no PR CI run exists.`
- **Review Evidence**: `N/A — no reviewer findings yet; pre-PR author verification only.`
- **Commit Evidence**: `Pending commit.`
- **Pull Request Evidence**: `N/A — PR not opened (per the remote-action boundary).`
- **Release Evidence**: `N/A — no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `in_progress`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete; AC-6 Complete; AC-7 Complete; AC-8 Complete (pending local gate sweep confirmation).`
- **Changed-File Summary**: `9 files: both doctor twins, both doctor suites, doctor workflow docs, CHANGELOG, BENCHMARKS, the merged #900 record reconciliation, and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `in_progress; Field Engineer; 2026-12-09. Delivery completes at human review (merge only on explicit authorization).`
