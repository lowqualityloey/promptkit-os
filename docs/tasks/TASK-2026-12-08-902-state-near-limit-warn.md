# Task Record: Issue #902 — warn before the 6,000-token guard and prompt archival

<a id="TASK-2026-12-08-902-state-near-limit-warn"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-08-902-state-near-limit-warn`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/902`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch feat/902-state-near-limit-warn cut from origin/main 58636359e49a4b914efd281f3575782a476c2966 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, commits, push, pull-request creation, and CI confirmation authorized. Merge, tag, release, deployment, and issue closure require explicit human authorization.`
- **Created**: `2026-12-11 00:00 UTC`

## Boundaries
- **Objective**: `Add an advisory, non-blocking WARN(near guard) band at 90%-100% inclusive of the docs/STATE.md size guards in both doctor twins, with exact measurements, tests, and docs, while preserving the strict >100% STALE(bloat) behavior and commit-staleness precedence.`
- **In Scope**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `workflows/doctor.md`
  - `workflows/ship.md`
  - `workflows/checkpoint.md`
  - `templates/release-checklist.md`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-10-901-courier-tarball-identity.md`
  - `docs/tasks/TASK-2026-12-08-902-state-near-limit-warn.md`
- **Explicit Non-Goals**:
  - `No change to the 500-line / 6,000-token / 25-commit guard values and no auto-archive from doctor; the check stays strictly read-only.`
  - `No new WARN semantics for any other row; WARN is scoped to state-freshness size proximity.`
  - `No merge, tag, release, deployment, or issue closure without explicit human confirmation.`
- **Dependencies**: `origin/main 5863635 (PR #907 merged, issue #901 closed); the merged #901 Task Record is reconciled to completed in this branch so strict execution-control sees exactly one active task.`
- **Risk**: `Low - additive advisory status that never sets fail; the strict > comparisons for STALE are unchanged; both twins use identical integer math (tokens = (bytes + 2) / 4, lines).`
- **Verification Condition**: `bash scripts/tests/run-doctor-tests.sh and pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1 both report 0 failures; both behavioral contract suites pass; validate-references --strict, validate-execution-control --strict --authorization-baseline origin/main, scan-staged-secrets, check-changelog-entry, shellcheck -S warning, lint-powershell, and git diff --check pass; PR CI is 12/12 green.`

## Acceptance Criteria
- [x] **AC-1**: `Bands are <90% OK, 90%-100% inclusive WARN(near guard) advisory exit 0, >100% existing STALE(bloat) blocking, in both twins with identical formulas.`
  - **Result**: `Complete`
  - **Evidence**: `Both twins compute tokens as (bytes + 2) / 4 and lines; W1-W9 assert 5,399/5,400/5,940/6,000/6,001 tokens and 449/450/500/501 lines in both suites.`
- [x] **AC-2**: `WARN detail carries exact tokens=/guard=/headroom= and lines=/guard=/headroom= triplets plus a pk:checkpoint recommendation; remediation states WARN is advisory and only STALE blocks release closeout.`
  - **Result**: `Complete`
  - **Evidence**: `W2/W4/W7/W8 assert tokens=5400 guard=6000 headroom=600, tokens=6000 guard=6000 headroom=0, lines=450 guard=500 headroom=50, and lines=500 guard=500 headroom=0 in both twins. The remediation is scoped: only STALE on the state-freshness row blocks release closeout, and a file over either guard stays STALE even when it is near the other (W16).`
- [x] **AC-3**: `WARN handling exists in emit()/Emit and --json/-Json: never fails under --strict/--release, status passes through verbatim, and the check stays read-only.`
  - **Result**: `Complete`
  - **Evidence**: `WARN arm in both emit twins; W4 and W14 parse the exact WARN(near guard) status from JSON; W14 compares docs/STATE.md SHA-256 before and after normal, --strict, --release, and --json runs.`
- [x] **AC-4**: `Commit staleness keeps precedence: STALE(+n) in the 90%-100% band and STALE(bloat: ...+n) above 100%, both exit 1.`
  - **Result**: `Complete`
  - **Evidence**: `W12 asserts STALE(+3) with a near-band size; W13 asserts STALE(bloat: irreducible+3) above the guard.`
- [x] **AC-5**: `A 90%-100% file with no readable git history warns and discloses unverified staleness; below 90% keeps SKIP(staleness unverified).`
  - **Result**: `Complete`
  - **Evidence**: `W10 asserts WARN(near guard) with "commit staleness unverified (git history unavailable)" and exit 0; W11 asserts SKIP(staleness unverified).`
- [x] **AC-6**: `state-guard: off and state-guard: disabled both suppress the warning with SKIP(guard off).`
  - **Result**: `Complete`
  - **Evidence**: `W15 exercises both spellings and asserts no WARN row.`
- [x] **AC-7**: `Documentation states WARN is advisory (non-blocking) and only STALE blocks release closeout, and contract suites pin the wording.`
  - **Result**: `Complete`
  - **Evidence**: `workflows/doctor.md section 4b, status vocabulary, exit-code table, and completion criteria; workflows/ship.md Steps 1 and 5; workflows/checkpoint.md Phase 4 Step 0; templates/release-checklist.md; both behavioral suites pin WARN(near guard) and the only-STALE rule.`
- [x] **AC-8**: `Required repo gates pass with zero failures.`
  - **Result**: `Complete`
  - **Evidence**: `Recorded in Phase 2 Verification and Execution-Control Evidence below.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #902 implementation on feat/902-state-near-limit-warn: both doctor twins, both doctor suites, both contract suites, doctor/ship/checkpoint/checklist docs, Task Record, changelog, benchmark restatement; then local gates, commit, push, PR, and CI confirmation. No merge/tag/release/issue closure.`
- **Soft Checkpoint**: `After both doctor test suites pass.`
- **Hard Checkpoint**: `After the full Phase 2 gate sweep passes, before commit.`
- **Event-Driven Checkpoints**: `Any twin mismatch or gate failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening the WARN/STALE contract; any merge, tag, release, issue closure, or deployment without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-08-902-state-near-limit-warn`
- **Start Time**: `2026-12-11 00:00 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `Await human review of PR #908. Do not merge, tag, or close issue #902.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-11 00:00 UTC` | `Field Engineer` | `Scoped issue #902 and its clarifying comment (exact 100% boundary plus WARN contract)` | `feat/902-state-near-limit-warn` |
| `planned` | `in_progress` | `2026-12-11 00:00 UTC` | `Field Engineer` | `Both twins, both doctor suites, docs, and #901 reconciliation implemented; local verification in progress` | `run-doctor-tests.sh/ps1` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-doctor.sh` - `WARN(near guard) band, advisory emit arm, exact headroom detail, history-unavailable warning`
  - `scripts/check-doctor.ps1` - `PowerShell twin with identical contract and integer math`
  - `scripts/tests/run-doctor-tests.sh` - `W1-W16 fixtures: token and line thresholds, mixed near/over precedence, no-history, commit precedence, strict/release/json, SHA-256 read-only, off/disabled`
  - `scripts/tests/run-doctor-tests.ps1` - `W1-W16 fixtures in shard 3 plus W14 in shard 4`
  - `scripts/tests/run-behavioral-contract-tests.sh` - `WARN doc-string pins`
  - `scripts/tests/run-behavioral-contract-tests.ps1` - `WARN doc-string pins`
  - `workflows/doctor.md` - `section 4b bands, status vocabulary, exit-code advisory row, completion criteria`
  - `workflows/ship.md` - `Steps 1 and 5 treat WARN(near guard) as an advisory pass; only STALE blocks closeout`
  - `workflows/checkpoint.md` - `Phase 4 Step 0 near-guard advisory note`
  - `templates/release-checklist.md` - `State Freshness field records WARN(near guard) as advisory`
  - `scripts/measure-ceremony-overhead.sh` - `L3 baseline 14,313, release checklist 4,161, band 15,292-19,793 after the checklist documentation line`
  - `scripts/measure-ceremony-overhead.ps1` - `same rebaseline in the PowerShell twin`
  - `CHANGELOG.md` - `Unreleased #902 entry`
  - `docs/BENCHMARKS.md` - `restated at 92a9194 with the audit-pass figures`
  - `docs/tasks/TASK-2026-12-10-901-courier-tarball-identity.md` - `merged #901 record reconciled to completed with PR #907 evidence`
  - `docs/tasks/TASK-2026-12-08-902-state-near-limit-warn.md` - `this record`
- **Scope Change Records**: `The implementation contract names workflows/doctor.md, but WARN must also be non-blocking in the release closeout path. This record therefore includes the narrow ship.md Step 1/Step 5, checkpoint.md preflight, and release-checklist evidence-field updates plus their behavioral-contract pins, so an advisory WARN cannot be read as a release blocker. The release-checklist documentation line moves the measured L3 ceremony baseline by 18 tokens; scripts/measure-ceremony-overhead.{sh,ps1} and docs/BENCHMARKS.md are restated with the exact figures so the strict ceremony gate does not fail over a legitimate documentation change. The audit pass also scopes "only STALE blocks release closeout" to the state-freshness row (other MISSING/INCOMPLETE rows keep their own blockers), states that over-100% wins over the near band in mixed files, and adds W16 in both doctor suites for 450 lines plus an over-token guard. No guard value, archival behavior, or other row changed.`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`

## Phase 2 Verification
- **Planned gates**: `doctor suites (both shells); behavioral contract suites (both shells); validate-references --strict; validate-execution-control --root . --strict --authorization-baseline origin/main; scan-staged-secrets; check-changelog-entry; shellcheck -S warning; lint-powershell; git diff --check; measurement gates.`
- **Results**: `PR #908 is open; CI is 12/12 green at 97ddaea (run 48862609121) and at b33c1bd (run 48865171512). At 92a9194: Bash doctor suite 126 passed / 0 failed / 0 skipped (W1-W16 green). PowerShell doctor suite 127 passed / 0 failed / 0 skipped across the four shards: shard 1 24/0, shard 2 30/0, shard 3 45/0 (W16 green), and shard 4 28/0 (W14 and R24 green). Shard 4 ran under Windows pwsh because the WSL host's release-local stage alone takes 9-12s, which pushes the pre-existing total-run R24 bound over 15s; the test assertions were not changed. Bash behavioral 1235/0 and PowerShell behavioral 1235/0 after the audit doc pins. validate-references --strict exit 0; validate-execution-control --strict --authorization-baseline origin/main VALID|RECORDS=119; scan-staged-secrets exit 0 on the staged diff; check-changelog-entry PASS; git diff --check clean; shellcheck -S warning clean on 55 non-test scripts; lint-powershell 0 findings across 91 scripts; measure-tokens, measure-ceremony-overhead, and measure-turbo-overhead --strict PASS. docs/BENCHMARKS.md is restated at 92a9194 (full set 142,685; pk:ship 21,559/20,616; Turbo 24,192-43,368; L3 ceremony 14,313 / band 15,292-19,793; core-six 38,428; release checklist 4,161).`

## Execution-Control Evidence
- **Verification Evidence**: `Local gate sweep green on the 92a9194 tree: Bash doctor 126/0/0; PowerShell doctor 127/0/0 across shards 1-4 (shard 4 under Windows pwsh; WSL release-local wall time, not logic, pushes the pre-existing R24 bound); Bash and PowerShell behavioral 1235/0 each; references, execution-control (119 records), staged secrets, changelog, diff-check, shellcheck (55 scripts), PSScriptAnalyzer (91 scripts), and the three measurement gates pass. docs/BENCHMARKS.md is restated at 92a9194 (full set 142,685; pk:ship 21,559/20,616; Turbo 24,192-43,368; L3 ceremony 14,313 / band 15,292-19,793; core-six 38,428; release checklist 4,161).`
- **CI Evidence**: `PR #908 CI run 48862609121: 12/12 checks pass at head 97ddaea. CI run 48865171512: 12/12 checks pass at head b33c1bd. The 12 checks are Change Classification, Staged Secret Scan, Linux and Windows Docs & Contracts, Linux Lint & Validate, Windows Lint & Validate, both doctor/profile shards, command-surface, harnesses, fixtures/benchmarks, installer/runtime, and syntax/gates/init-safety. The final head's CI result is visible in the PR checks and is not re-recorded in this file, to avoid a SHA-chase commit loop.`
- **Review Evidence**: `One adversarial audit pass ran on the b26bc3f/97ddaea tree and named four gaps: an absolute closeout claim, a mixed near/over boundary gap, a stale record, and the CI head. All are fixed in 92a9194 (scoped claim, W16 in both suites, record refresh, L3 byte-correction note). Human review of PR #908 is pending.`
- **Commit Evidence**: `b26bc3f (implementation, tests, docs, CHANGELOG, Task Record, ceremony rebaseline), 97ddaea (BENCHMARKS restated at b26bc3f and local gate evidence), b33c1bd (PR and CI evidence), 92a9194 (audit fixes, W16, scoped contract), and this final docs-only record and BENCHMARKS update on feat/902-state-near-limit-warn; explicit paths, no AI attribution trailer.`
- **Pull Request Evidence**: `#908 https://github.com/lowqualityloey/promptkit-os/pull/908, base main, head feat/902-state-near-limit-warn, references #902 without an issue-closing keyword; awaiting human review and not merged.`
- **Release Evidence**: `N/A - no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `in_progress`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete; AC-6 Complete; AC-7 Complete; AC-8 Complete (all local gates green).`
- **Changed-File Summary**: `16 files: both doctor twins, both doctor suites, both behavioral-contract suites, both ceremony-measurement twins, doctor/ship/checkpoint/checklist docs, CHANGELOG, BENCHMARKS, the merged #901 record reconciliation, and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `in_progress; Field Engineer; 2026-12-12. Implementation, audit fixes, local gates, PR #908, and 12/12 CI are complete; the task stays in_progress until human review. No merge, tag, or issue close was performed.`
