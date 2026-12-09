# Task Record: Issue #898 — Release-manifest evidence for waivers and timestamps

<a id="TASK-2026-12-08-898-manifest-waivers-timestamps"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-08-898-manifest-waivers-timestamps`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/898`
- **Owner / Actor**: `Field Engineer`
- **Execution Scope**: `The promptkit-os checkout on branch feat/898-manifest-waivers-timestamps, cut from origin/main 0e43ff8, for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, branch commit, branch push, and pull-request creation only. No merge, tag, release, deployment, or issue closure without explicit human confirmation. No AI attribution in commits or PR bodies. Issues #899, #900, #901, and #902 are out of scope.`
- **Created**: `2026-12-08 23:30 UTC`

## Boundaries
- **Objective**: `Let a consumer release-status manifest record a waived gate and separate source/mirror publication instants without prose, and make both validators plus pk:doctor --release reject missing or contradictory evidence while never converting "waived" into "passed".`
- **In Scope**:
  - `scripts/validate-release-manifest.sh`
  - `scripts/validate-release-manifest.ps1`
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-release-manifest-tests.sh`
  - `scripts/tests/run-release-manifest-tests.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/tests/fixtures/release-manifest/v2-waiver/`
  - `scripts/tests/fixtures/release-manifest/v2-waiver-duplicate/`
  - `workflows/ship.md`
  - `workflows/doctor.md`
  - `templates/release-checklist.md`
  - `docs/specs/issue-884-release-status-manifest.md`
  - `docs/BENCHMARKS.md`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-08-898-manifest-waivers-timestamps.md`
  - `docs/tasks/TASK-2026-12-08-897-release-status-coverage.md`
- **Explicit Non-Goals**:
  - `No policy on what may be waived; the schema records an owner decision and never infers one from prose or approval_ref.`
  - `No approval-recording write helper in this issue; both validators stay strictly read-only and the write helper is deferred to a follow-up issue.`
  - `No rewrite of historical v1 manifests, no timestamp corrections for past releases, and no tag movement.`
  - `No merge, tag, release, deployment, or issue closure; push and pull-request creation are authorized only for owner review.`
  - `No changes for issues #899, #900, #901, or #902 in this branch.`
- **Dependencies**: `Issue #884 defines the consumer manifest and issue #886 the pk:doctor --release verdict this extends; origin/main 0e43ff8 (PR #903) supplies the #897 status-owner and visible-line audits. The Bash twin stays Bash 3.2+ POSIX-compatible; the PowerShell twin stays PowerShell 7 with System.Text.Json. pk:doctor --release already requires jq, python3, or node for its JSON reads, and waiver reporting stays inside that existing gate.`
- **Risk**: `A permissive waiver block could let an agent treat a waived gate as a pass, a backfilled approved_at could masquerade as an observed approval time, or a single overloaded published_at could hide which distribution surface went live first. The schema therefore requires the literal status "waived", a later SemVer defer target, and evidence pointers; same-instant approval/tag needs explicit approval_recorded_at provenance; mirror publication is ordered after its source; and doctor emits WAIVED separately. v1 manifests keep their exact key set and behavior, so no historical record is rewritten.`
- **Verification Condition**: `Both twins accept a valid schema_version 2 waiver manifest and report WAIVERS/WAIVED_GATES/DEFERRED_TO; reject missing defer_to/approved_by/evidence_ref, status "passed", duplicate gates, defer_to at or below version, unknown waiver fields, bare approval_ref, missing approval time, same-instant approval/tag without approval_recorded_at, waiver approval after release approval, publication before approval or tag, mirror before source, and published_at disagreeing with the latest surface; keep schema_version 1 byte-for-byte behavior; and doctor --release human and --json output report a distinct WAIVED row that is never counted as a pass.`

## Acceptance Criteria
- [x] **AC-1**: A valid `waivers` array is accepted and reported by the manifest validator and `doctor --release`.
  - **Result**: Complete
  - **Evidence**: `Bash and PowerShell manifest tests 44 accept the published v2 fixture and report WAIVERS=1|WAIVED_GATES=W1|DEFERRED_TO=2.0.1; doctor R20 (Bash) / R21 (PowerShell) show the WAIVED row and the waivers JSON surface.`
- [x] **AC-2**: A waiver missing `defer_to`, missing `approved_by`, or using `status: "passed"` is rejected with a diagnostic naming the gate and field.
  - **Result**: Complete
  - **Evidence**: `Manifest tests 46 (defer_to), 47 (approved_by), and 48 (status passed) assert waivers[W1].<field> in both twins, including the "a waiver is not a passed gate" wording.`
- [x] **AC-3**: `defer_to` must be greater than `version`; `2.0.0` with `defer_to: "2.0.0"` is rejected.
  - **Result**: Complete
  - **Evidence**: `Manifest tests 49 (equal) and 50 (older) assert the gate+field diagnostic and "must be greater than version 2.0.0" in both twins.`
- [x] **AC-4**: A release with a waiver can be published, but `doctor --release` must not report "all gates passed".
  - **Result**: Complete
  - **Evidence**: `The v2 fixture is published; doctor R20/R21 assert release-waivers WAIVED, waived=1, W1, and the absence of any "all gates passed" claim in human and JSON output.`
- [x] **AC-5**: The release checklist/note template renders `WAIVED — deferred to <version>` with reason and evidence reference.
  - **Result**: Complete
  - **Evidence**: `templates/release-checklist.md carries the waived-gates field and pre-flight checkbox; both behavioral suites assert the literal "WAIVED — deferred to <version>" and "never `passed`" text.`
- [x] **AC-6**: `approved_at == tagged_at` is allowed only when the source records the same event, not as a default repair.
  - **Result**: Complete
  - **Evidence**: `Manifest tests 59-60 reject a same-instant pair without approval_recorded_at and accept it when the recorded approval instant matches; test 61 rejects a bare approval_ref such as "owner" in favor of real evidence.`
- [x] **AC-7**: `source_published_at` and `mirror_published_at` are validated when both URLs exist; each is at or after `tagged_at`.
  - **Result**: Complete
  - **Evidence**: `Test 44 validates both surfaces; test 52 validates source-only; test 53 requires the source timestamp at published; tests 56-57 reject a surface before the tag or approval.`
- [x] **AC-8**: The validator rejects a mirror timestamp earlier than the source, a source earlier than the tag, and a publication before approval.
  - **Result**: Complete
  - **Evidence**: `Manifest tests 55-57 assert mirror_published_at must not precede source_published_at, source_published_at must not precede tagged_at, and publication must not precede approved_at in both twins.`
- [x] **AC-9**: `published_at` semantics relative to the explicit surfaces are documented and tested.
  - **Result**: Complete
  - **Evidence**: `Test 54 accepts equal source/mirror times; test 64 rejects a published_at that is not the latest surface. The spec §3.1 and ship.md define published_at as the completion instant (latest declared surface).`
- [x] **AC-10**: Historical `schema_version: "1"` manifests remain readable with zero rewrites and zero behavior change.
  - **Result**: Complete
  - **Evidence**: `The v1 fixture suites still pass unchanged; test 45 rejects every v2 evidence key as unknown in v1; both validators append WAIVERS tokens only when waivers exist, keeping the v1 success line byte-for-byte identical.`
- [x] **AC-11**: Tests cover valid waiver, missing defer target, wrong defer direction, duplicate gate, source-only, mirror-only, both surfaces, equal times, out-of-order times, missing approval time, and legacy v1 compatibility.
  - **Result**: Complete
  - **Evidence**: `Bash and PowerShell manifest tests 44-74 cover every listed case, including the duplicate-gate fixture, mirror-only rejection, unknown waiver fields, the 50-gate cap (50 passes, 51 fails), case-exact literals (`Waived`, `Gate`, `Waivers`, `HTTPS://`, and distinct `W1`/`w1` gates), a non-array `waivers` value that reports the schema error at exit 1, an empty waiver entry that reports gate and status as missing fields, a malformed number under `waivers` that stays a JSON parse error at exit 2, and a candidate manifest that rejects waivers, plus tests 73-74 pinning waiver approval chronology (a waiver at the release approval instant validates; a waiver later than manifest approved_at fails naming the gate and field). Doctor R20/R21 covers the human and JSON WAIVED view and assert a non-waived entry is never advertised as WAIVED.`
- [x] **AC-12**: No behavior change for releases that use neither waivers nor separate publication timestamps; all local gates and 12 CI checks pass.
  - **Result**: Complete
  - **Evidence**: `v1 fixtures and the no-waiver release doctor cases keep their original output (the five-surface JSON shape is asserted intact); local gates are green; PR #904 passed 12/12 CI checks through the 8ec5ac2 anchor, and the waiver-chronology follow-up head is watched to 12/12 before final delivery.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Single batch: schema-v2 parsing and validation in both twins, doctor WAIVED reporting in both twins, manifest tests 44-74 plus doctor R20 (Bash) / R21 (PowerShell), v2 fixtures, ship/checklist/spec documentation, CHANGELOG entry, then this record and remote delivery; benchmark restatement follows the measured doc moves.`
- **Soft Checkpoint**: `After both manifest suites and both doctor suites reached zero failures locally, before the record and benchmark restatement.`
- **Hard Checkpoint**: `Before the final commit, so the recorded figures match the committed validators, documentation, and benchmark anchors.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture or a validation rule stops the work rather than being relaxed. Any new measured token drift forces a restatement before the commit.`
- **Stop Conditions**: `A gate that cannot pass without weakening the contract; any merge, tag, release, deployment, or issue closure without explicit human confirmation. Push and pull-request creation are authorized for owner review.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-08 23:30 UTC`
- **Current Actor**: `Field Engineer`
- **Next Action**: `None. PR #904 merged; the next issue (#900) is tracked by TASK-2026-12-08-900-plan-handoff-digest.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-08 23:30 UTC` | `Field Engineer` | `Created from issue #898 and its five-point clarification comment` | `origin/main 0e43ff8` |
| `planned` | `in_progress` | `2026-12-08 23:40 UTC` | `Field Engineer` | `Schema v2, doctor WAIVED reporting, fixtures, and tests started in worktree 898` | `branch feat/898-manifest-waivers-timestamps` |
| `in_progress` | `completed` | `2026-12-09 00:03 UTC` | `Field Engineer` | `PR #904 merged into main after 12/12 CI checks passed on head 1b6f5e1` | `merge commit 15f7135; PR #904` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/validate-release-manifest.sh`
  - `scripts/validate-release-manifest.ps1`
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-release-manifest-tests.sh`
  - `scripts/tests/run-release-manifest-tests.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/tests/fixtures/release-manifest/v2-waiver/`
  - `scripts/tests/fixtures/release-manifest/v2-waiver-duplicate/`
  - `workflows/ship.md`
  - `workflows/doctor.md`
  - `templates/release-checklist.md`
  - `docs/specs/issue-884-release-status-manifest.md`
  - `docs/BENCHMARKS.md`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-08-898-manifest-waivers-timestamps.md`
  - `docs/tasks/TASK-2026-12-08-897-release-status-coverage.md`
- **Scope Change Records**: `Four additions beyond the first draft. (1) Doctor JSON compatibility: the waivers surface is emitted only when a manifest records waivers, so a v1/no-waiver release keeps the five-surface JSON shape; both doctor twins and R1/R2 assert it. (2) Benchmark restatement: the ship/doctor/checklist documentation moved measured figures (full set 139,113 -> 139,765; pk:ship 20,615/19,672 -> 21,361/20,418; Turbo 23,994-42,972; L3 ceremony 14,295 with band 15,274-19,775; release checklist 4,143), so docs/BENCHMARKS.md and the four ceremony baselines in both twins were re-propagated. (3) The merged #897 Task Record was reconciled to completed with PR #903's 12/12 SUCCESS evidence so the strict execution-control gate sees exactly one active task; issue scope is otherwise unchanged and #899-#902 are untouched. (4) Post-review hardening: PowerShell waiver parsing now uses ordinal dictionaries and case-exact comparisons, both twins cap the waiver array at 50 gates, tests 65-72 and doctor R20b/R21b pin case sensitivity, the cap, the non-waived doctor filter, and waiver-shape exit codes (a non-array `waivers` value and an empty entry are schema errors at exit 1 in both twins, not parse errors), and the ship/spec/doctor text now scopes v1 behavior precisely instead of claiming universal no-change. Because the hardening rounds added 146 tokens of ship.md text, the benchmark restatement was re-measured at the final hardening commit and the anchor moved there from 6b7018a. (5) Review-finding follow-up: waiver approved_at must not be later than manifest approved_at once the release is approved (tests 73-74 in both twins), and docs/BENCHMARKS.md section 9 now names the 460a9b5 anchor consistently with the banner, the section 9 ship.md row, and section 11; workflows/ and templates/ are untouched so measured token inputs are unchanged. No schema or wire-format change.`
- **Checkpoint Records**: `Soft checkpoint passed with Bash manifest 185/185, PowerShell manifest 185/185, Bash doctor 104/104, PowerShell doctor 106/106 (22/22 in the release shard, including R21 and R21b on the final JSON shape), and both behavioral suites at 1231/0. Two implementation corrections were checkpointed rather than relaxed: the PowerShell harness initially passed Bash-style --print-block to a PowerShell parameter set (20 invocations corrected to -PrintBlock), and a strict-mode property probe in R2 was rewritten to a PSObject property-name check. The hard checkpoint passed after the benchmark restatement matched fresh measurements.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local gates pass at the #898 head. Both fixture suites are 185/185; both doctor suites are green with R20/R21 covering the waived gate and the non-waived filter, PowerShell shard 4 reporting 22/22 including R21/R21b; both behavioral suites are 1231 passed / 0 failed; strict token, per-task, Turbo, and ceremony gates pass with the restated figures (full set 139,765, pk:ship 21,361/20,418, Turbo 23,994-42,972, L3 ceremony 14,295); references, execution control, secret scan, changelog, shellcheck, PSSA, and whitespace are clean. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Manifest fixtures (Bash) | `bash scripts/tests/run-release-manifest-tests.sh` | `Passed: 185 | Failed: 0 | Skipped: 0` (exit 0; tests 44-74 cover waivers, surfaces, provenance, the cap, case exactness, waiver-shape exit codes, waiver approval chronology, and v1 compatibility) |
| Manifest fixtures (PowerShell) | `pwsh -NoProfile -File ./scripts/tests/run-release-manifest-tests.ps1` | `Passed: 185 | Failed: 0 | Skipped: 0` (exit 0) |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 104 | Failed: 0 | Skipped: 0` (exit 0; R20 WAIVED) |
| Doctor fixtures (PowerShell) | `pwsh -NoProfile -File ./scripts/tests/run-doctor-tests.ps1` | `Passed: 106 | Failed: 0 | Skipped: 0` (exit 0); the release shard reports 22/22 including R21 and R21b on the final JSON shape |
| Behavioral contracts (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1231 | Failed: 0` (exit 0; includes the checklist WAIVED rendering and ship provenance assertions) |
| Behavioral contracts (PowerShell) | `pwsh -NoProfile -File ./scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1231 | Failed: 0` (exit 0) |
| Token, per-task, turbo & ceremony budgets (Bash) | `measure-tokens.sh --strict`; `measure-per-task-tokens.sh --strict`; `measure-turbo-overhead.sh --strict`; `measure-ceremony-overhead.sh --strict` | all exit 0; full set `139,765`, `pk:ship` `21,361/20,418`, Turbo `23,994–42,972`, L3 ceremony `14,295` (band `15,274–19,775`, release checklist `4,143`) |
| Ceremony budget (PowerShell) | `pwsh -NoProfile -File ./scripts/measure-ceremony-overhead.ps1 -Strict` | `CEREMONY_GATE|PASS` (exit 0) |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID|RECORDS=115|ROOT=.` (exit 0) |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| PowerShell lint | `pwsh -NoProfile -File ./scripts/lint-powershell.ps1 -Root .` | `PSScriptAnalyzer 1.23.0: 0 findings` (exit 0) |
| Shell lint | `shellcheck -S warning` on changed non-test shell scripts | no findings (exit 0) |
| Whitespace / secrets / changelog | `git diff --check`; `bash scripts/scan-staged-secrets.sh .`; `bash scripts/check-changelog-entry.sh` | all exit 0; `CHANGELOG_GATE|PASS` |

- **CI Evidence**: `PR #904 merged into main at 15f7135 (2026-12-09T00:03:37Z); all 12 GitHub Actions checks concluded SUCCESS on head 1b6f5e1: Change Classification, Linux Docs & Contracts, Windows Docs & Contracts, Staged Secret Scan (PR Diff), Linux Code Shard - Installer & Runtime, Linux Code Shard - Fixtures & Benchmarks, Windows Code Shard - Doctor & Profiles, Windows Code Shard - Command Surface, Windows Code Shard - Harnesses, Windows Code Shard - Syntax Gates & Init Safety, Lint & Validate (Linux), Lint & Validate (Windows). PR run 48187144126; push run 48192512527.`
- **Review Evidence**: `Owner-approved and merged as PR #904. No tag, release, or deployment was cut from the branch.`
- **Commit Evidence**: `Scoped commits on feat/898-manifest-waivers-timestamps with explicit file paths: 6b7018a (implementation, tests, fixtures, documentation, benchmark figures, changelog, the merged #897 record reconciliation, and this record), 25ab944 (benchmark-anchor restatement), f1612f9 (case-exact waiver parsing, 50-gate cap, doctor status filter, tests 65-68/R20b/R21b, documentation precision), a4f9c61 (benchmark-anchor restatement and record), 2e107a7 (non-array `waivers` and empty entries are exit-1 schema errors in both twins, tests 69-70, §9 tokenizer restatement), 460a9b5 (JSON number grammar, tests 71-72, precise v2 optionality sentence), the final benchmark-anchor commit 8ec5ac2, and the waiver-chronology follow-up (waiver approved_at bounded by manifest approved_at, tests 73-74, section 9 anchor reconciliation, and this record); no AI attribution trailer.`
- **Pull Request Evidence**: `PR #904 from feat/898-manifest-waivers-timestamps into main referencing issue #898; human-approved and merged at 15f7135. No tag or release was cut from this branch.`
- **Release Evidence**: `N/A - no release is cut from this branch; the change ships whenever the normal release process next runs.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete; AC-6 Complete; AC-7 Complete; AC-8 Complete; AC-9 Complete; AC-10 Complete; AC-11 Complete; AC-12 Complete (local gates green; PR #904 merged with 12/12 CI on head 1b6f5e1).`
- **Changed-File Summary**: `24 tracked paths: two validators, two doctor twins, both manifest harnesses, both doctor harnesses, both behavioral harnesses, three v2 fixture files, ship/doctor documentation, the release checklist, the manifest spec, the benchmark restatement (docs/BENCHMARKS.md plus both ceremony twins), the changelog, the merged #897 record reconciliation, and this record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `completed; Field Engineer; 2026-12-09 00:03 UTC. PR #904 merged into main at 15f7135 with 12/12 green checks on head 1b6f5e1; no tag, release, or deployment was cut from this branch.`
