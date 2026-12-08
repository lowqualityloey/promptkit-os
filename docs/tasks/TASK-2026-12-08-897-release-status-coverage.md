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
- **Verification Condition**: `Both twins reject a stale visible README Shipped/Current release line, a stale STATE Status line, a stale release-note status, and an omitted mandatory status_owners registration with OWNER_MISSING, while historical mentions and matching visible lines pass; workflows/ship.md, workflows/doctor.md, templates/release-checklist.md, and CHANGELOG.md agree; validator exit 1 remains a consumer release blocker; and every listed repository gate passes at the final head with Bash/PowerShell parity on the new tests (40-42): unpublished-status claims fail a published manifest even when the version agrees, pre-publication visible lines stay green, and bold/italic labels match plain labels identically in both twins.`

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
  - **Evidence**: `Tests 33-43 in run-release-manifest-tests.sh and run-release-manifest-tests.ps1 plus R17-R19 in run-doctor-tests.sh and R18-R20 in run-doctor-tests.ps1 cover all listed surfaces in both shells; tests 40-43 pin the PR #903 review findings (unpublished independence, bold labels, pre-publication lifecycle, canonical-case-only parity).`
- **AC-7**: Twin parity (exit codes, `--json`, thresholds) and all repository gates pass.
- [x] **AC-8 (PR #903 review)**: A Status line naming the manifest version but claiming it is not yet published fails a published manifest; version agreement and unpublished wording are independent signals, and PowerShell recognizes `not yet published`.
  - **Result**: Complete
  - **Evidence**: `Both manifest suites carry test 40: Status: 1.2.3 - not yet published fails a 1.2.3/published manifest with claims-unpublished, plus a bare unpublished-wording case; the exact review shape (version agrees, unpublished wording) is pinned in both twins.`
- [x] **AC-9 (PR #903 review)**: Visible lines are only enforced once the manifest is published; a candidate/approved/tagged manifest keeps last-published visible lines green.
  - **Result**: Complete
  - **Evidence**: `Both manifest suites carry test 42 looping candidate/approved/tagged fixtures whose README still projects the last published 1.2.3 release plus not-published wording: all validate clean with no visible-status diagnostic. The published-manifest stale-version regression (test 4) still fails as before.`
- [x] **AC-10 (PR #903 review)**: Bold/italic labels are supported, or plain-only is documented; Bash/PowerShell behavior is identical.
  - **Result**: Complete
  - **Evidence**: `Chosen: support. Both twins normalize **Status**:, **Status:**, __X__ (and single-marker italics) to a plain label in the audit and in status-projecting detection (test 41 pins stale-bold fails, agreeing-bold passes, and unregistered bold CHECKLIST surfaces OWNER_MISSING). ship.md documents the forms; no plain-only carve-out. Audit follow-up: the PowerShell helper used case-insensitive `-match` while Bash `=~` is case-sensitive, so `Test-StatusLabelMatch` now uses `-cmatch`; test 43 pins that non-canonical case (`status:`, `STATUS:`) is ignored in both twins, including conditional-surface detection.`
  - **Result**: Complete
  - **Evidence**: `The verification table below records the final gate results at the 897 head, including both manifest suites, both doctor suites, strict execution-control and reference validation in both shells, secret scan, changelog gate, diff check, shellcheck, and lint-powershell.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Single batch: OWNER_MISSING mandatory-surface audit and bounded visible-status audit in both validators, tests 33-39 in both manifest harnesses, R17-R19 (Bash) and R18-R20 (PowerShell) in both doctor harnesses, ship/doctor/checklist documentation, CHANGELOG entry, then this record and remote delivery. Review-fix batch (after CI run 48053799455 failed the Docs lanes on benchmark drift): benchmark restatement for the measured moves (full set 138,667 to 139,000; pk:ship 20,113/19,170 to 20,483/19,540; L3 ceremony 14,010 to 14,058 with band and release-checklist baselines) in docs/BENCHMARKS.md plus scripts/measure-ceremony-overhead.sh/.ps1, verified by the strict token, per-task, turbo, and ceremony gates. PR #903 review-fix batch (this turn): independent unpublished-status detection, pre-publication lifecycle semantics, and bold/italic label support in both validators with tests 40-43 in both manifest harnesses, lifecycle-semantics documentation in workflows/ship.md and templates/release-checklist.md, the BENCHMARKS.md section-8 stale figure fix (20,113 to 20,483), and a second benchmark restatement at the review-fix anchor.`
- **Soft Checkpoint**: `After both manifest suites reach 96/96 and both doctor suites reach 103/103 (Bash) and 105/105 (PowerShell).`
- **Hard Checkpoint**: `Before the record and documentation commits, so the recorded figures match the committed validators and workflow text.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture or an owner check stops the work rather than being relaxed; the ps1 test-39 byte-identical assertion was added to close a twin-parity gap instead of lowering the Bash assertion.`
- **Stop Conditions**: `A gate that cannot pass without weakening the manifest contract; any merge, tag, release, deployment, or issue closure without explicit human confirmation. Push and pull-request creation are authorized for owner review.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-08 22:40 UTC`
- **Current Actor**: `Field Engineer`
- **Next Action**: `None. PR #903 merged; the next issue (#898) is tracked by TASK-2026-12-08-898-manifest-waivers-timestamps.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-08 22:40 UTC` | `Field Engineer` | `Created from issue #897 and its acceptance-criteria clarification comment` | `origin/main 517d96e` |
| `planned` | `in_progress` | `2026-12-08 22:45 UTC` | `Field Engineer` | `OWNER_MISSING and visible-status audits plus tests 33-39 and R17-R20 started in worktree 897` | `branch fix/897-release-status-coverage` |
| `in_progress` | `completed` | `2026-12-08 14:26 UTC` | `Field Engineer` | `PR #903 merged into main after 12/12 CI checks passed on head f667910` | `merge commit 0e43ff8; PR #903` |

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
- **Scope Change Records**: `Review-fix restatement after CI run 48053799455 failed the Docs lanes on benchmark drift: the 897 documentation edits moved measured token figures (full set +333, pk:ship +370, L3 ceremony +48 via the release checklist), so docs/BENCHMARKS.md figures, the four ceremony baselines in both twins, and the provenance anchor (restated to the 897 commit) were re-propagated with freshly measured values. No other scope change: mandatory core surfaces plus bounded visible-line checks, historical exclusion boundary intact, consumer-specific docs left to status_owners registration, and no other issue touched in this branch. PR #903 review-fix scope change (this turn): the ship.md lifecycle-semantics paragraph and the release-checklist pre-publication exemption moved measured token figures (full set +113 to 139,113; pk:ship +132 to 20,615/19,672; pk:ship Turbo to 23,248-41,480; L3 ceremony +19 to 14,077 with band 15,056-19,557 via the release checklist at 3,925), so docs/BENCHMARKS.md current figures, the four ceremony baselines in both twins (L3, release-checklist, both L3 band endpoints), and the provenance anchor (restated to the review-fix commit 3e1c80e) were re-propagated with freshly measured values, and the stale section-8 sentence (20,113) now reads the restated 20,615. No other scope change: mandatory core surfaces plus bounded visible-line checks, historical exclusion boundary intact, no other issue touched. Case-parity follow-up (this turn): the shared PowerShell label matcher used case-insensitive `-match` while Bash `=~` is case-sensitive, so non-canonical case diverged; one-line fix to `-cmatch` plus test 43 in both manifest harnesses pinning identical ignore-behavior. No measured doc/token inputs changed, so no benchmark restatement was required.`
- **Checkpoint Records**: `Soft checkpoint passed with both manifest suites at 96/96 and both doctor suites green (Bash 103/103, PowerShell 105/105) before the record update and commit. PR #903 review-fix checkpoint passed with both manifest suites at 112/112 (tests 40-42 green in both twins) and both doctor suites green (Bash 103/103, PowerShell 105/105, published-manifest paths unaffected) before this restatement commit. Case-parity follow-up checkpoint passed with both manifest suites at 116/116 (test 43 green in both twins) and lint gates clean (shellcheck, PSSA 0 findings) before this follow-up commit.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local Bash and PowerShell 7 gates pass at the 897 head. The ps1 manifest suite is 96/96 after adding the test-39 byte-identical read-only assertion for twin parity (Bash test 39 already asserted it). The sh/ps1 manifest count question is settled: sh 96 versus ps1 95 was the missing ps1 read-only check, not a pre-existing harness difference. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Manifest fixtures (Bash) | `bash scripts/tests/run-release-manifest-tests.sh` | `Passed: 116 | Failed: 0 | Skipped: 0` (exit 0; tests 40-43 pin unpublished independence, bold labels, candidate/approved/tagged lifecycle, canonical-case-only parity) |
| Manifest fixtures (PowerShell) | `pwsh -NoProfile -File ./scripts/tests/run-release-manifest-tests.ps1` | `Passed: 116 | Failed: 0 | Skipped: 0` (exit 0; includes test 43 label-case parity checks) |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 103 | Failed: 0 | Skipped: 0` (exit 0) |
| Doctor fixtures (PowerShell) | `pwsh -NoProfile -File ./scripts/tests/run-doctor-tests.ps1` | `Passed: 105 | Failed: 0 | Skipped: 0` (exit 0; default sharded mode, matching CI) |
| Token, per-task, turbo & ceremony budgets (Bash) | `measure-tokens.sh --strict`; `measure-per-task-tokens.sh --strict`; `measure-turbo-overhead.sh --strict`; `measure-ceremony-overhead.sh --strict` | all exit 0; full set `139,113`, `pk:ship` `20,615/19,672`, L3 ceremony `14,077` (restated at anchor 3e1c80e for the PR #903 review-fix doc moves: ship.md +113, release checklist +19) |
| Ceremony budget (PowerShell) | `pwsh -NoProfile -File ./scripts/measure-ceremony-overhead.ps1 -Strict` | `CEREMONY_GATE|PASS` (exit 0) |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID|RECORDS=114|ROOT=.` (exit 0) |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| PowerShell lint | `pwsh -NoProfile -File ./scripts/lint-powershell.ps1 -Root .` | `PSScriptAnalyzer 1.23.0: 0 findings` (exit 0) |
| Shell lint | `shellcheck -S warning` on changed shell scripts | no new findings (exit 0) |
| Whitespace / secrets / changelog | `git diff --check`; staged secret scan; `bash scripts/check-changelog-entry.sh` | all exit 0; `CHANGELOG_GATE|PASS` |
- **CI Evidence**: `PR #903 merged into main at 0e43ff8 (2026-12-08T14:26:23Z); all 12 GitHub Actions checks concluded SUCCESS on head f667910: Change Classification, Linux Docs & Contracts, Windows Docs & Contracts, Staged Secret Scan (PR Diff), Linux Code Shard - Installer & Runtime, Linux Code Shard - Fixtures & Benchmarks, Windows Code Shard - Doctor & Profiles, Windows Code Shard - Command Surface, Windows Code Shard - Harnesses, Windows Code Shard - Syntax Gates & Init Safety, Lint & Validate (Linux), Lint & Validate (Windows).`
- **Review Evidence**: `PR #903 review findings (4 items) addressed in commit 3e1c80e: (1) independent unpublished-status detection incl. not-yet-published in PowerShell with regression fixtures, (2) pre-publication lifecycle semantics with candidate/approved/tagged fixtures and the published stale-version regression preserved, (3) BENCHMARKS.md section-8 stale 20,113 corrected to the measured current figure, (4) bold/italic labels supported identically in both twins; owner-approved and merged as PR #903.`
- **Commit Evidence**: `Scoped commits on fix/897-release-status-coverage with explicit file paths: de796f6 (ten implementation, test, doc, and changelog paths plus this record), the benchmark-restatement follow-up (docs/BENCHMARKS.md, both ceremony twins, record update), 3e1c80e (PR #903 review fixes: both validators, both manifest harnesses tests 40-42, ship.md, release checklist, BENCHMARKS.md section-8 fix), this benchmark-restatement follow-up (docs/BENCHMARKS.md current figures at anchor 3e1c80e, both ceremony baselines, record update), and this case-parity follow-up (PowerShell `-match` to `-cmatch` in Test-StatusLabelMatch, test 43 in both manifest harnesses, record update); no AI attribution trailer.`
- **Pull Request Evidence**: `PR #903 from fix/897-release-status-coverage into main referencing issue #897; human-approved and merged at 0e43ff8. No tag or release was cut from this branch.`
- **Release Evidence**: `N/A - no release is cut from this branch; the change ships whenever the normal release process next runs.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete; AC-6 Complete; AC-7 Complete; AC-8 Complete; AC-9 Complete; AC-10 Complete.`
- **Changed-File Summary**: `14 files: two validators, two manifest fixture harnesses, two doctor harnesses, ship/doctor/checklist documentation, the changelog, the benchmark restatement (docs/BENCHMARKS.md plus both ceremony twins), the PR #903 review fixes (unpublished independence, lifecycle semantics, bold labels, tests 40-42, ship/checklist lifecycle docs, section-8 figure fix), the second benchmark restatement at anchor 3e1c80e, the `-cmatch` case-parity fix with test 43 in both manifest harnesses, and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `completed; Field Engineer; 2026-12-08 14:26 UTC. PR #903 merged into main at 0e43ff8 with 12/12 green checks on head f667910; no tag, release, or deployment was cut from this branch.`
