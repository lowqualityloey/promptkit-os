# Task Record: Canonical State Retention Boundaries & Doctor Alignment (#926)
<a id="TASK-2026-12-14-926-state-retention-boundaries"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-14-926-state-retention-boundaries`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/926#issuecomment-7686459006 (amended #926 acceptance criteria plus maintainer Decisions A & B and mandatory refinements 1-4; Level 2 confirmed via workflows/route.md)`
- **Owner / Actor**: `Maintainer @lowqualityloey (task owner and approver); Antigravity (implementation on fix/926-state-retention-boundaries)`
- **Execution Scope**: `Branch fix/926-state-retention-boundaries off origin/main (8a5543a7ded67dcb127122a0b7cca2e90576c34c) for Issue #926 plus carried-forward #927 Task Record & Scope Change Record reconciliation (14 base files + 2 conditional ceremony measurement scripts triggered by templates/state-tracker-template.md SETUP growth = 16 files total, maximum authorized scope).`
- **Approval Boundary**: `Implementation (Commit 1 + docs-only Commit 2 BENCHMARKS restatement), dual-shell verification, branch push, PR creation with Refs #926, exact-head CI (12/12, 0 skipped), and fresh independent final-head adversarial audit only. Merge, auto-merge, issue #926 closure, release-npm.yml dry run, tagging, publication, and release remain human-authorized boundaries outside this run.`
- **Created**: `2026-12-14 11:45 UTC`

## Boundaries
- **Objective**: Define one canonical, deterministic `docs/STATE.md` archival retention contract across `workflows/checkpoint.md`, `workflows/doctor.md`, `templates/state-tracker-template.md`, `scripts/check-doctor.sh`, and `scripts/check-doctor.ps1` (covering Section 2 checked tasks, Section 5 explicit `- [x]`/`- [X]` resolved blockers, Section 8 10 newest valid Gregorian dated rows with later-line same-date tie-breaking and additional `[ACTIVE]` protection, independent Section 9 `< newest - 30 days` retention, maximal contiguous archival blocks, comment/fence exclusion, `#835` eligibility-vs-restoration honesty, and Bash/PowerShell calendar-date parity), restate measured workflow/template benchmarks honestly, and reconcile `#927` execution records.
- **In Scope**:
  - `workflows/checkpoint.md` - define Canonical Retention Contract (Sections 2, 5, 8, 9), `[ACTIVE]` lifecycle & canonical `Milestone / Focus` placement, maximal contiguous eligible archival blocks, comment/fence exclusion, and `#835` eligibility vs restoration distinction in Phase 4 Step 0 (all 4 `POLICY_ANCHORS` lines untouched)
  - `workflows/doctor.md` - align `4b. state-freshness` with the canonical retention contract, entry vs contiguous-block wording, non-expiry of `[ACTIVE]`, and `#835` guard-restoration caveat
  - `templates/state-tracker-template.md` - document `- [x]`/`- [X]` Section 5 resolved marker and concise Section 8/9 retention & `[ACTIVE]` guidance inside HTML comments
  - `scripts/check-doctor.sh` - replace brittle substring Section 5 heuristic and unvalidated date math with single-pass `state_archivable_stats()`: comment/fence exclusion, strict Gregorian `0001-9999` validation (trim leading/trailing whitespace only), Section 5 `- [x]`/`- [X]` only, Section 8 top-10 `(date DESC, line DESC)` + additional case-insensitive `[ACTIVE]` protection, Section 9 valid date-prefix (`$|[ \t]`) with `(newest_ord - ord) > 30`, and distinct entry vs contiguous-block reporting
  - `scripts/check-doctor.ps1` - exact PowerShell parity mirror (`ConvertTo-GregorianOrdinal`, `Measure-ContiguousBlocks`, `Get-StateArchivableStats`, avoiding `AddDays(-30)` year-0001 underflow)
  - `scripts/tests/run-doctor-tests.sh` - justified update to `N17` wording (`2 archivable entry(ies) in 1 contiguous block(s)`) + 12 new `#926` scenarios (`K1`–`K12`) covering full regression matrix including structural table validation (`K11`) and comment state-machine / non-manufacturing (`K12`)
  - `scripts/tests/run-doctor-tests.ps1` - exact PowerShell parity mirror (`N17` + `K1`–`K12`)
  - `scripts/tests/run-behavioral-contract-tests.sh` - Scenario BD (18 `#926` behavioral contract assertions)
  - `scripts/tests/run-behavioral-contract-tests.ps1` - exact PowerShell parity mirror (Scenario BD)
  - `scripts/measure-ceremony-overhead.sh` - conditional Decision B `[SETUP]` baseline restatement (`1000` -> `1102` for `templates/state-tracker-template.md` at `4,407 B`; zero `POLICY_ANCHORS` changes)
  - `scripts/measure-ceremony-overhead.ps1` - conditional Decision B `"SETUP"` baseline restatement (`1000` -> `1102`; zero `POLICY_ANCHORS` changes)
  - `docs/BENCHMARKS.md` - Commit 2 (docs-only) exact benchmark restatement anchored to Commit 1 (workflow totals + `SETUP` ceremony baseline)
  - `CHANGELOG.md` - single `[Unreleased]` Fixed entry for `#926` listing all 16 changed files
  - `docs/tasks/TASK-2026-12-14-926-state-retention-boundaries.md` - this Level 2 Task Record
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md` - carried-forward post-merge reconciliation to `completed` / `Done` / `Active Task Pointer: None` / `Completion State: completed` recording PR `#930` merge SHA `8a5543a7ded67dcb127122a0b7cca2e90576c34c`, head `4abd26de4e85c2be222d06938f2fa13ed90fbfad`, CI `49253960725` (12/12), audit `93ee2458` (PASS), and Issue `#927` `CLOSED (COMPLETED)`
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md` - carried-forward post-merge reconciliation updating `Resulting Task State` and `Next Action` while preserving original `2026-12-14 08:40 UTC` authorization timestamps
- **Explicit Non-Goals**:
  - `No PROMPTKIT.md state-retention overrides; no standalone scripts/state-archive helper or new state subsystem; no changes to default 500/6000/25 state-guard thresholds or WARN(near guard) bands; no doctor write paths or automatic [ACTIVE] expiry; no changes to init.sh, init.ps1, package/bin/promptkit-os.js, or the 4-file package/package.json allowlist; no merge, tag, release, or issue closure.`
- **Dependencies**: `Pinned origin/main 8a5543a7ded67dcb127122a0b7cca2e90576c34c (PR #930 merge commit); mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate carried forward before the next release.`
- **Risk**: `Low` - `Read-only doctor diagnostics and workflow/template retention rules are aligned deterministically with strict calendar-date parsing and conservative preservation of malformed/legacy entries.`
- **Verification Condition**: `Dual-shell run-doctor-tests.{sh,ps1} (including N17-N19, W1-W16, and K1-K12), run-behavioral-contract-tests.{sh,ps1} (including 18-assertion Scenario BD), run-release-archive-export-tests.{sh,ps1}, shellcheck -S warning (CI scope), pwsh AST parse, validate-execution-control.{sh,ps1} --strict --authorization-baseline origin/main, validate-references.{sh,ps1} --strict, validate-workflow-invocation.{sh,ps1}, check-math-labels.{sh,ps1}, all 4 strict measure-*.{sh,ps1} gates, check-changelog-entry.{sh,ps1}, scan-staged-secrets.{sh,ps1}, git diff --check, exact-head CI (12/12, 0 skipped), and fresh final-head adversarial audit.`

## Acceptance Criteria
- [x] **AC-1 Canonical retention contract & contiguous archival blocks**: Define exact Section 2 (`- [x]`/`- [X]`), Section 5 (`- [x]`/`- [X]` only; legacy/ambiguous prose preserved), Section 8 (`10` newest valid Gregorian dated individual rows ordered by date DESC then physical line DESC, additional case-insensitive `[ACTIVE]` protection with canonical `Milestone / Focus` placement and lifecycle, invalid/undated preserved), independent Section 9 (`date < newest - 30 days`), comment/fence exclusion, and maximal contiguous eligible archival blocks across `workflows/checkpoint.md`, `workflows/doctor.md`, and `templates/state-tracker-template.md`.
  - **Result**: `Pass`
  - **Evidence**: `workflows/checkpoint.md`, `workflows/doctor.md`, `templates/state-tracker-template.md`; `scripts/tests/run-behavioral-contract-tests.{sh,ps1}` Scenario BD
- [x] **AC-2 Bash/PowerShell doctor alignment & calendar-date parity**: Both `scripts/check-doctor.sh` and `scripts/check-doctor.ps1` evaluate identical archival eligibility and contiguous block counts using strict Gregorian `0001-9999` validation (trimming leading/trailing whitespace only, zero year-0001 underflow, Section 9 date-prefix followed by end-of-cell or whitespace), ignoring HTML comments and fenced code blocks, and preserving `#835` eligibility-vs-restoration honesty.
  - **Result**: `Pass`
  - **Evidence**: `scripts/check-doctor.sh`, `scripts/check-doctor.ps1`; `scripts/tests/run-doctor-tests.{sh,ps1}` (`N17` + `K1`–`K12` PASS across dual-shell verification and CI `49331744328`)
- [x] **AC-3 Comprehensive dual-shell regression matrix**: Cover all 13 baseline matrix items plus all additional cases (multiple `[ACTIVE]`, top-10 vs >10 `[ACTIVE]`, marker removal, stale `[ACTIVE]` preservation, loose prose `"active"`, same-date tie-breaking via `[ACTIVE]` placement, interspersed contiguous blocks, comment/fence exclusion, internal whitespace, Gregorian century leap years, year `0001` min date, and `#835` insufficient-flush transition).
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-doctor-tests.{sh,ps1}` (`K1`–`K12`), `scripts/tests/run-behavioral-contract-tests.{sh,ps1}` (18-assertion Scenario BD)
- [x] **AC-4 Honest benchmark restatement & `#927` record reconciliation**: Restate `SETUP` (`1000` -> `1102`) in `scripts/measure-ceremony-overhead.{sh,ps1}` without altering `POLICY_ANCHORS` hashes; restate `docs/BENCHMARKS.md` in docs-only Commit 2 anchored to Commit 1; reconcile `#927` Task Record and `.scope-001.md` preserving historical timestamps; pass full dual-shell gates, exact-head CI (`12/12`, `0` skipped), and fresh final-head adversarial audit.
  - **Result**: `Pass`
  - **Evidence**: `scripts/measure-ceremony-overhead.{sh,ps1}`, `docs/BENCHMARKS.md` (Commit 2), reconciled `#927` Task Record & `.scope-001.md`, `CHANGELOG.md`; CI & audit evidence recorded on PR post-push

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - single-issue PR 4 (#926) authorized by @lowqualityloey on 2026-12-14 11:42 UTC (Decisions A & B + mandatory refinements 1-4, 14 base / 16 conditional file scope)`
- **Soft Checkpoint**: `After Commit 1 contract, doctor parity, tests, and records pass local dual-shell verification`
- **Hard Checkpoint**: `After Commit 2 BENCHMARKS restatement, dual-shell gates, branch push, PR creation (Refs #926), exact-head CI (12/12), and fresh final-head adversarial audit; stop before merge, issue closure, release-npm.yml, tag, publish, or release`
- **Event-Driven Checkpoints**: `Any red gate, baseline drift, or scope expansion`
- **Stop Conditions**: `Any failing gate or human review boundary reached`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-14 11:45 UTC`
- **Current Actor**: `Maintainer @lowqualityloey (merged); Antigravity (post-merge reconciliation)`
- **Next Action**: `None — PR #931 merged and Issue #926 closed as completed; mandatory manual release-npm.yml (dry_run=true) and Stage 2 pre-tag archive/installer/courier verification remain carried forward before v2.12.2.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-14 11:45 UTC` | `Antigravity` | `Created after @lowqualityloey authorized PR 4 (#926) under Level 2 (Controlled) with Decisions A & B and 14-16 file scope` | `origin/main @ 8a5543a7ded67dcb127122a0b7cca2e90576c34c; issue #926 comment 7686459006` |
| `planned` | `in_progress` | `2026-12-14 11:46 UTC` | `Antigravity` | `Implemented canonical retention contract, aligned Bash/PowerShell doctor implementations, added K1-K10 + Scenario BD tests, updated SETUP baseline, and reconciled #927 records` | `workflows/checkpoint.md, workflows/doctor.md, templates/state-tracker-template.md, scripts/check-doctor.{sh,ps1}, tests, records` |
| `in_progress` | `awaiting_review` | `2026-12-14 16:12 UTC` | `Antigravity` | `Completed Commits 4-6 (Findings 1-3 hardening + K11-K12 + 18-assertion Scenario BD + docs/BENCHMARKS.md restatement), exact-head CI 49331744328 (12/12, 0 skipped), and final-head audit 5c317c35 (PASS 6/6, 0 blockers)` | `PR #931 updated on aac9da941f1f9b732e4851720cabe7be424209ac; CI 49331744328; audit 5c317c35-8b18-427c-a917-b7d5601bc90f` |
| `awaiting_review` | `completed` | `2026-12-15 01:04 UTC` | `@lowqualityloey / Antigravity` | `PR #931 merged via --merge on maintainer authorization (Commit 6 explicitly ratified) and Issue #926 closed as completed` | `Merge SHA 59fbb8a51571410cba9b90d71b285eec04bf4543; Issue #926 CLOSED (COMPLETED) comment 7719502445` |

## Evidence and Completion
- **Changed Files**:
  - `workflows/checkpoint.md` - `Canonical Retention Contract (Sections 2/5/8/9), [ACTIVE] lifecycle, maximal contiguous archival blocks, comment/fence exclusion, #835 eligibility caveat (all 4 POLICY_ANCHORS unchanged)`
  - `workflows/doctor.md` - `align 4b. state-freshness with canonical retention contract, entry vs contiguous-block wording, non-expiry of [ACTIVE], and #835 restoration distinction`
  - `templates/state-tracker-template.md` - `HTML comment guidance for Section 5 - [x]/- [X] resolved marker and Section 8/9 retention & [ACTIVE] (4,407 B / 1,102 tok)`
  - `scripts/check-doctor.sh` - `single-pass state_archivable_stats(): comment/fence stripping, strict Gregorian 0001-9999 validation, Section 5 - [x]/- [X] only, Section 8 top-10 (date DESC, line DESC) + additional [ACTIVE], Section 9 (newest - ord) > 30, entry + contiguous-block counts`
  - `scripts/check-doctor.ps1` - `exact PowerShell parity mirror (ConvertTo-GregorianOrdinal, Measure-ContiguousBlocks, Get-StateArchivableStats)`
  - `scripts/tests/run-doctor-tests.sh` - `justified N17 wording update + K1-K12 #926 retention/date/active/contiguous-block/#835/structural-table/comment-state-machine regression suite`
  - `scripts/tests/run-doctor-tests.ps1` - `exact PowerShell parity mirror (N17 + K1-K12)`
  - `scripts/tests/run-behavioral-contract-tests.sh` - `Scenario BD (18 #926 contract assertions)`
  - `scripts/tests/run-behavioral-contract-tests.ps1` - `exact PowerShell parity mirror (18-assertion Scenario BD)`
  - `scripts/measure-ceremony-overhead.sh` - `conditional Decision B SETUP baseline restatement (1000 -> 1102; zero POLICY_ANCHORS changes)`
  - `scripts/measure-ceremony-overhead.ps1` - `conditional Decision B SETUP baseline restatement (1000 -> 1102; zero POLICY_ANCHORS changes)`
  - `docs/BENCHMARKS.md` - `Commit 2, Commit 3, Commit 5, and Commit 6 docs-only restatements anchored to Commit 1 / Commit 4 (workflow totals + SETUP=1102 + 96% Lite alignment)`
  - `CHANGELOG.md` - `single [Unreleased] Fixed entry for #926 listing all 16 changed files`
  - `docs/tasks/TASK-2026-12-14-926-state-retention-boundaries.md` - `this Level 2 Task Record (post-merge reconciliation completed in Stage 1 pre-release housekeeping PR)`
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md` - `post-merge lifecycle reconciliation to completed / Done / None with PR #930 merge SHA 8a5543a7ded67dcb127122a0b7cca2e90576c34c`
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md` - `post-merge state reconciliation preserving original 2026-12-14 08:40 UTC authorization timestamps`
- **Scope Change Records**: `None (16 files within pre-authorized 14 base + 2 conditional Decision B ceremony measurement ceiling; Commit 6 ratified by maintainer as docs-only corrective maintenance in #issuecomment-7719502445)`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Dual-shell run-doctor-tests.{sh,ps1} (N17-N19, W1-W16, K1-K12 including structural 4/5-cell table validation with backslash parity, unescaped comment-pipe preservation, non-manufacturing comment state machine, and discriminating [ACTIVE] fixtures; Bash 138/0/0, Windows CI 4/4 PowerShell shards), run-behavioral-contract-tests.{sh,ps1} (1253/0 Bash, 1252/0 pwsh, including 18-assertion Scenario BD), run-release-archive-export-tests.{sh,ps1} (39/0 both), shellcheck -S warning (55 CI scripts), pwsh AST parse, validate-execution-control.{sh,ps1} --strict (RECORDS=133), validate-references.{sh,ps1} --strict ., validate-workflow-invocation.{sh,ps1}, check-math-labels.{sh,ps1}, strict measure-*.{sh,ps1} (CEREMONY_GATE|PASS, SETUP=1102), check-changelog-entry.{sh,ps1}, scan-staged-secrets.{sh,ps1}, and git diff --check on final head aac9da941f1f9b732e4851720cabe7be424209ac.`
- **CI Evidence**: `Commit 2 (c4510c2fafc7e92d9d3fdfc505b6aaae3efc9fce) CI 49285740753 PASSED 12/12; Commit 3 (3ecf5db6f057c70c5e2c4e9b951bf2c9236a435c) CI 49287641249 PASSED 12/12; Commit 6 final head (aac9da941f1f9b732e4851720cabe7be424209ac) exact-head CI run 49331744328 PASSED 12/12 (0 skipped). Main push CI run 49435018516 on merge commit 59fbb8a51571410cba9b90d71b285eec04bf4543 succeeded (4/12 passed, 8 code shards skipped).`
- **Review Evidence**: `Commit 2 audit c903852a-49f5-45a8-b6a9-5f095d5a6c89 surfaced stale BENCHMARKS.md:102 SETUP row (fixed in Commit 3); human/external review surfaced Findings 1-3 (malformed table rows, comment-manufactured markers/dates/multiline comments, Phase 4 Step 1 [ACTIVE] closure lifecycle), confirmed via dual-shell probes and resolved in Commits 4-6. Fresh independent final-head adversarial audit 5c317c35-8b18-427c-a917-b7d5601bc90f on actual final head aac9da941f1f9b732e4851720cabe7be424209ac returned PASS (6/6 areas PASS, 0 substantive defects/blockers; deferred Task Record reconciliation and cosmetic Scenario BD heading noted). Maintainer @lowqualityloey authorized merge via --merge and ratified Commit 6 (Issue #926 comment 7719502445); no formal GitHub PR review submitted.`
- **Commit Evidence**: `Commit 1: f4f00d31fbdcff050bb4f4e97b0620503aa2ae4a; Commit 2: c4510c2fafc7e92d9d3fdfc505b6aaae3efc9fce; Commit 3: 3ecf5db6f057c70c5e2c4e9b951bf2c9236a435c; Commit 4: 97ba6d21e9791e678ab0d379ff3a616781728cf3; Commit 5: 4a2a07386f93c595d8434334824c5e64c093dbcc; Commit 6 (final PR head, ratified): aac9da941f1f9b732e4851720cabe7be424209ac; Merge commit on main: 59fbb8a51571410cba9b90d71b285eec04bf4543.`
- **Pull Request Evidence**: `PR #931 (https://github.com/lowqualityloey/promptkit-os/pull/931), MERGED via --merge at 2026-12-15T01:04:53Z, merge SHA 59fbb8a51571410cba9b90d71b285eec04bf4543, final PR head aac9da941f1f9b732e4851720cabe7be424209ac, feature branch fix/926-state-retention-boundaries deleted; Issue #926 CLOSED (COMPLETED) at 2026-12-15T01:06:00Z (https://github.com/lowqualityloey/promptkit-os/issues/926#issuecomment-7719502445).`
- **Release Evidence**: `Not applicable — PR 4 implementation only; mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate and Stage 2 pre-tag verification remain carried forward before v2.12.2.`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass (Commit 6 head aac9da941f1f9b732e4851720cabe7be424209ac, CI 49331744328 12/12, audit 5c317c35 PASS, merged at 59fbb8a51571410cba9b90d71b285eec04bf4543, Issue #926 CLOSED COMPLETED).`
- **Changed-File Summary**: `Sixteen authorized files (14 base + 2 conditional Decision B ceremony measurement scripts) on fix/926-state-retention-boundaries, including ratified Commit 6 docs-only maintenance.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Completed with merge evidence; @lowqualityloey / Antigravity; 2026-12-15 01:06 UTC (PR #931 merged at 59fbb8a51571410cba9b90d71b285eec04bf4543; Commit 6 ratified; Issue #926 closed completed)`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
