# Task Record: Issue #897 — Release-status coverage for stale README/STATE surfaces

<a id="TASK-2026-12-08-897-release-status-coverage"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-08-897-release-status-coverage`
- **Ceremony Level**: `Level 1 (Standard)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/897`
- **Owner / Actor**: `Field Engineer`
- **Execution Scope**: `The promptkit-os checkout on branch fix/897-release-status-coverage, cut from origin/main 517d96e, for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, branch commit, branch push, and pull-request creation only. No merge, tag, release, deployment, or issue closure without explicit human confirmation. No AI attribution in commits or PR bodies. Issues #898, #899, #900, #901, and #902 are out of scope until PR #1 is open and green.`
- **Created**: `2026-12-08 22:40 UTC`

## Boundaries
- **Objective**: `Restore the #884/#886 acceptance behavior: a published manifest with a stale README Current release/Shipped block, a stale STATE Status line, or a stale release-note/CHECKLIST status fails pk:doctor --release naming the file and old value, while historical mentions in older release notes and docs/STATE-ARCHIVE.md stay green.`
- **In Scope**:
  - `scripts/validate-release-manifest.sh`
  - `scripts/validate-release-manifest.ps1`
  - `scripts/tests/run-release-manifest-tests.sh`
  - `scripts/tests/run-release-manifest-tests.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `workflows/ship.md`
  - `workflows/doctor.md`
  - `templates/release-checklist.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `docs/tasks/TASK-2026-12-08-897-release-status-coverage.md`
- **Explicit Non-Goals**:
  - `No renegotiation of #884/#886; no change to the 10-field Task Record projection check.`
  - `No rewrite of historical release notes; no new semantic check beyond the accepted behavior.`
  - `No merge, tag, release, deployment, or issue closure; push and pull-request creation are authorized only for owner review.`
  - `No changes for issues #898, #899, #900, #901, or #902 in this branch.`
- **Dependencies**: `Issue #884 (consumer release-status manifest) and issue #886 (pk:doctor --release) define the contract this issue restores; the fix assumes the #884 six-field RELEASE-STATUS block and #886 release-verdict plumbing are already on origin/main 517d96e. Both validator twins must stay Bash 3.2+ compatible (Bash twin) and PowerShell 7 compatible with no new runtime requirements.`
- **Risk**: `A permissive owner check could let a stale README or STATE.md pass behind a fresh managed block, an unregistered status-projecting surface (CHECKLIST, docs index, PROMPTKIT.md) could carry a stale visible line, or the visible-status audit could false-positive on historical release notes, changelogs, or STATE-ARCHIVE entries. The audit therefore checks only three bounded labels (Current release, Shipped, Status) outside the managed block, only in registered owners plus mandatory surfaces, and never scans older release notes or docs/STATE-ARCHIVE.md. Both twins stay read-only and fail closed.`
- **Verification Condition**: `Both twins reject a stale visible README Shipped/Current release line, a stale STATE Status line, a stale release-note status, and an omitted mandatory status_owners registration with OWNER_MISSING, while historical mentions and matching visible lines pass; workflows/ship.md, workflows/doctor.md, templates/release-checklist.md, and CHANGELOG.md agree; validator exit 1 remains a consumer release blocker; and every listed repository gate passes at the final head with Bash/PowerShell parity on the new tests.`

## Acceptance Criteria
- [x] **AC-1**: Fixture with manifest `1.2.3` and README `Shipped: 1.2.2` fails and names `README.md` plus the stale value.
  - **Result**: Complete
  - **Evidence**: `scripts/tests/run-release-manifest-tests.sh test 33 and run-release-manifest-tests.ps1 test 33 fail the stale visible README line, name README.md with the old value 1.2.2, and both doctor suites carry the matching R17 (Bash) / R18 (PowerShell) scenario.`
- [x] **AC-2**: Fixture with STATE `Status: PUBLISHED 1.2.2` fails and names `docs/STATE.md` plus the line.
  - **Result**: Complete
  - **Evidence**: `Both manifest suites carry test 34 failing the stale STATE Status line and naming docs/STATE.md with the old value.`
- [x] **AC-3**: Fixture with a stale release-note or CHECKLIST status fails.
  - **Result**: Complete
  - **Evidence**: `Both manifest suites carry test 35 (stale release-note status) and tests 37a/37b (status-projecting CHECKLIST, docs index, and PROMPTKIT.md must be registered; quiet conditional surfaces stay green); both doctor suites carry the matching R19 (Bash) / R20 (PowerShell) scenario.`
- [x] **AC-4**: Fixture with historical `1.2.2` text in an older release note or `docs/STATE-ARCHIVE.md` remains `OK`.
  - **Result**: Complete
  - **Evidence**: `Both manifest suites carry test 38 proving historical mentions validate cleanly with no visible-status diagnostic.`
- [x] **AC-5**: Clean fixture at the same version passes; the check is read-only and rewrites nothing.
  - **Result**: Complete
  - **Evidence**: `Both manifest suites carry test 39 proving matching visible lines validate; the Bash twin asserts the fixture tree is byte-identical after validation and the PowerShell twin now carries the same byte-identical assertion for parity.`
- [x] **AC-6**: Tests cover README, STATE section 1, release note, CHECKLIST, docs index, first-read profile, and the negative historical-mention case in both twins.
  - **Result**: Complete
  - **Evidence**: `Tests 33-39 in run-release-manifest-tests.sh and run-release-manifest-tests.ps1 plus R17-R19 in run-doctor-tests.sh and R18-R20 in run-doctor-tests.ps1 cover all listed surfaces in both shells.`
- [x] **AC-7**: Twin parity (exit codes, `--json`, thresholds) and all repository gates pass.
  - **Result**: Complete
  - **Evidence**: `The verification table below records the final gate results at the 897 head, including both manifest suites, both doctor suites, strict execution-control and reference validation in both shells, secret scan, changelog gate, diff check, shellcheck, and lint-powershell.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Single batch: OWNER_MISSING mandatory-surface audit and bounded visible-status audit in both validators, tests 33-39 in both manifest harnesses, R17-R19 (Bash) and R18-R20 (PowerShell) in both doctor harnesses, ship/doctor/checklist documentation, CHANGELOG entry, then this record and remote delivery. Review-fix batch (after CI run 48053799455 failed the Docs lanes on benchmark drift): benchmark restatement for the measured moves (full set 138,667 to 139,000; pk:ship 20,113/19,170 to 20,483/19,540; L3 ceremony 14,010 to 14,058 with band and release-checklist baselines) in docs/BENCHMARKS.md plus scripts/measure-ceremony-overhead.sh/.ps1, verified by the strict token, per-task, turbo, and ceremony gates.`
- **Soft Checkpoint**: `After both manifest suites reach 96/96 and both doctor suites reach 103/103 (Bash) and 105/105 (PowerShell).`
- **Hard Checkpoint**: `Before the record and documentation commits, so the recorded figures match the committed validators and workflow text.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture or an owner check stops the work rather than being relaxed; the ps1 test-39 byte-identical assertion was added to close a twin-parity gap instead of lowering the Bash assertion.`
- **Stop Conditions**: `A gate that cannot pass without weakening the manifest contract; any merge, tag, release, deployment, or issue closure without explicit human confirmation. Push and pull-request creation are authorized for owner review.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-08-897-release-status-coverage`
- **Start Time**: `2026-12-08 22:40 UTC`
- **Current Actor**: `Field Engineer`
- **Next Action**: `Commit the scoped 897 paths, push fix/897-release-status-coverage, open PR #1 referencing issue #897, and watch all 12 CI checks to green.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-08 22:40 UTC` | `Field Engineer` | `Created from issue #897 and its acceptance-criteria clarification comment` | `origin/main 517d96e` |
| `planned` | `in_progress` | `2026-12-08 22:45 UTC` | `Field Engineer` | `OWNER_MISSING and visible-status audits plus tests 33-39 and R17-R20 started in worktree 897` | `branch fix/897-release-status-coverage` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/validate-release-manifest.sh`
  - `scripts/validate-release-manifest.ps1`
  - `scripts/tests/run-release-manifest-tests.sh`
  - `scripts/tests/run-release-manifest-tests.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `workflows/ship.md`
  - `workflows/doctor.md`
  - `templates/release-checklist.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `docs/tasks/TASK-2026-12-08-897-release-status-coverage.md`
- **Scope Change Records**: `Review-fix restatement after CI run 48053799455 failed the Docs lanes on benchmark drift: the 897 documentation edits moved measured token figures (full set +333, pk:ship +370, L3 ceremony +48 via the release checklist), so docs/BENCHMARKS.md figures, the four ceremony baselines in both twins, and the provenance anchor (restated to the 897 commit) were re-propagated with freshly measured values. No other scope change: mandatory core surfaces plus bounded visible-line checks, historical exclusion boundary intact, consumer-specific docs left to status_owners registration, and no other issue touched in this branch.`
- **Checkpoint Records**: `Soft checkpoint passed with both manifest suites at 96/96 and both doctor suites green (Bash 103/103, PowerShell 105/105) before the record update and commit.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local Bash and PowerShell 7 gates pass at the 897 head. The ps1 manifest suite is 96/96 after adding the test-39 byte-identical read-only assertion for twin parity (Bash test 39 already asserted it). The sh/ps1 manifest count question is settled: sh 96 versus ps1 95 was the missing ps1 read-only check, not a pre-existing harness difference. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Manifest fixtures (Bash) | `bash scripts/tests/run-release-manifest-tests.sh` | `Passed: 96 | Failed: 0 | Skipped: 0` (exit 0) |
| Manifest fixtures (PowerShell) | `pwsh -NoProfile -File ./scripts/tests/run-release-manifest-tests.ps1` | `Passed: 96 | Failed: 0 | Skipped: 0` (exit 0; PowerShell `7.7.0`) |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 103 | Failed: 0 | Skipped: 0` (exit 0) |
| Doctor fixtures (PowerShell) | `pwsh -NoProfile -File ./scripts/tests/run-doctor-tests.ps1 -SingleProcess` | `Passed: 105 | Failed: 0 | Skipped: 0` (exit 0; PowerShell `7.7.0`) |
| Token, per-task, turbo & ceremony budgets (Bash) | `measure-tokens.sh --strict`; `measure-per-task-tokens.sh --strict`; `measure-turbo-overhead.sh --strict`; `measure-ceremony-overhead.sh --strict` | all exit 0; full set `139,000`, `pk:ship` `20,483/19,540`, L3 ceremony `14,058` (restated after CI run 48053799455 flagged the 897 doc edits as benchmark drift) |
| Ceremony budget (PowerShell) | `pwsh -NoProfile -File ./scripts/measure-ceremony-overhead.ps1 -Strict` | `CEREMONY_GATE|PASS` (exit 0) |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID|RECORDS=114|ROOT=.` (exit 0) |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| PowerShell lint | `pwsh -NoProfile -File ./scripts/lint-powershell.ps1 -Root .` | `PSScriptAnalyzer 1.23.0: 0 findings` (exit 0) |
| Shell lint | `shellcheck -S warning` on changed shell scripts | no new findings (exit 0) |
| Whitespace / secrets / changelog | `git diff --check`; staged secret scan; `bash scripts/check-changelog-entry.sh` | all exit 0; `CHANGELOG_GATE|PASS` |
- **CI Evidence**: `PR for issue #897 is being opened as PR #1 from branch fix/897-release-status-coverage; 12/12 GitHub Actions checks are watched to green before any work on issues #898, #899, #900, #901, or #902.`
- **Review Evidence**: `Awaiting owner review on PR #1; no review findings yet.`
- **Commit Evidence**: `Scoped commits on fix/897-release-status-coverage with explicit file paths: de796f6 (ten implementation, test, doc, and changelog paths plus this record) and the benchmark-restatement follow-up (docs/BENCHMARKS.md, both ceremony twins, record update); no AI attribution trailer.`
- **Pull Request Evidence**: `PR #1 from fix/897-release-status-coverage referencing issue #897; merge, tag, release, and issue closure remain unauthorized without explicit human confirmation.`
- **Release Evidence**: `N/A - no release is cut from this branch; the change ships whenever the normal release process next runs.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `in_progress`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete; AC-6 Complete; AC-7 Complete.`
- **Changed-File Summary**: `14 files: two validators, two manifest fixture harnesses, two doctor harnesses, ship/doctor/checklist documentation, the changelog, the benchmark restatement (docs/BENCHMARKS.md plus both ceremony twins), and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `in_progress; Field Engineer; 2026-12-08 12:15 UTC. Delivery completes when PR #1 is open and its 12 CI checks are green.`
