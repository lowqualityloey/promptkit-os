# Task Record: Report Section-Level STATE.md Size Contributors Near Guard (#935)
<a id="TASK-2026-12-18-935-doctor-state-section-diagnostics"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-18-935-doctor-state-section-diagnostics`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/935#issuecomment-7804234307 (superseding triage amendment reframing #935 to read-only pk:doctor section-level diagnostics with Bash/PowerShell parity, JSON compatibility, and multi-boundary regression tests)`
- **Owner / Actor**: `Maintainer @lowqualityloey (task owner and approver); Antigravity (implementation on main working tree pending review before commit)`
- **Execution Scope**: `Pinned origin/main 8a642a1c55fedd7e7d22afe4ca6704cb2c020fd8 for Issue #935 only: scripts/check-doctor.sh, scripts/check-doctor.ps1, scripts/tests/run-doctor-tests.sh, scripts/tests/run-doctor-tests.ps1, CHANGELOG.md, and docs/tasks/TASK-2026-12-18-935-doctor-state-section-diagnostics.md.`
- **Approval Boundary**: `Implementation, dual-shell verification, and exact diff/compatibility reporting only. Committing, pushing, opening a PR, closing #935, and beginning #936 remain held for explicit maintainer authorization.`
- **Created**: `2026-12-18 00:56 UTC`

## Boundaries
- **Objective**: Surface per-section `docs/STATE.md` token/line contributors (derived dynamically from actual headings using `(bytes + 2) / 4` and exact physical line counts) alongside archivable-entry visibility in `scripts/check-doctor.sh` and `scripts/check-doctor.ps1` whenever `state-freshness` reports `WARN(near guard)` or `STALE(bloat: ...)`, preserving full `--json` compatibility, exit codes, and `workflows/checkpoint.md` retention/mutation contracts.
- **In Scope**:
  - `scripts/check-doctor.sh` - `add state_section_summary() (LC_ALL=C awk with 0-3 space CommonMark fence indentation, comment-only (untitled) masking, control-char display sanitization, and raw UTF-8/CRLF byte accounting), harden json_escape() against ASCII control chars, add state_warn_remediation(), standardize ' - over:' with check-doctor.ps1, and enrich WARN(near guard) / STALE(bloat: ...) diagnostics without altering prefixes, status vocabulary, JSON schema, or exit codes`
  - `scripts/check-doctor.ps1` - `exact PowerShell parity mirror (Get-StateSectionSummary reading raw bytes via [System.IO.File]::ReadAllBytes with matching 0-3 space fence indentation, (untitled) comment masking, and control-char sanitization; Get-StateWarnRemediation) and matching Check-StateFreshness diagnostics`
  - `scripts/tests/run-doctor-tests.sh` - `add #935 regression suite (D1–D8: exact 90%/100%/>100% rows, combined eligible+25/irreducible+25 staleness+bloat, verified vs unavailable Git history, duplicate headings, deterministic tie-breaking, raw-byte reconciliation, UTF-8/CRLF byte parity, 0-3 space vs 4-space/tab fence boundaries, comment-only (untitled) masking, U+0000/U+000C/U+001B/quotes/tabs TSV+JSON safety, absent-file degradation, and non-mutation)`
  - `scripts/tests/run-doctor-tests.ps1` - `exact PowerShell parity mirror (D1–D8)`
  - `CHANGELOG.md` - `[Unreleased] Added entry for #935`
  - `docs/tasks/TASK-2026-12-18-935-doctor-state-section-diagnostics.md` - `this Level 2 Task Record (untracked)`
- **Explicit Non-Goals**:
  - `No state-archive.js or automatic compaction; no changes to workflows/checkpoint.md, workflows/doctor.md, or templates/state-tracker-template.md; no changes to default guard thresholds or retention rules; no commits, pushes, PRs, issue closure, or #936 work.`
- **Dependencies**: `Pinned origin/main 8a642a1c55fedd7e7d22afe4ca6704cb2c020fd8 (PR #939 merge commit).`
- **Risk**: `Medium` - `Diagnostic strings appear in both human TSV and --json detail/remediation fields; existing consumer prefixes, JSON validity with arbitrary/control-char headings, and raw UTF-8 byte parity between awk and PowerShell must hold.`
- **Verification Condition**: `Dual-shell run-doctor-tests.{sh,ps1} (all existing scenarios + D1-D8), shellcheck, PowerShell AST parse, validate-execution-control.{sh,ps1} --strict, validate-references.{sh,ps1} --strict ., validate-workflow-invocation.{sh,ps1}, check-math-labels.{sh,ps1}, strict measure-*.{sh,ps1}, run-behavioral-contract-tests.{sh,ps1}, check-changelog-entry.sh (empty-range check pre-commit; substantive origin/main...HEAD check post-commit before push), and git diff --check.`

## Acceptance Criteria
- [x] **AC-1 Bash & PowerShell section-level diagnostics parity**: Both `scripts/check-doctor.sh` and `scripts/check-doctor.ps1` report top `docs/STATE.md` section contributors (`tokens`, `%` share, `lines`) derived from actual headings (0–3 space CommonMark fences and multiline comments excluded, comment-only headings masked as `(untitled)`, ASCII control chars sanitized in display labels and `json_escape()`, raw bytes reconciled before top-3 truncation, `(bytes + 2) / 4` arithmetic, and ASCII `" - over:"` separator aligned) identically across `WARN(near guard)` and `STALE(bloat: ...)`.
  - **Result**: `Pass`
  - **Evidence**: `scripts/check-doctor.sh`, `scripts/check-doctor.ps1`; `D1`–`D8` permanent dual-shell parity assertions
- [x] **AC-2 Archivable visibility & advisory remediation**: `WARN(near guard)` computes and reports archivable entry/block counts under the existing `workflows/checkpoint.md` rollover contract and explicitly distinguishes advisory monitoring from over-guard human-approved bounded Section 1 compaction when `0` archivable entries remain.
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-doctor-tests.{sh,ps1}` scenarios `D1`, `D2`, `D4`
- [x] **AC-3 Backward-compatible `--json`, detail prefixes, & exit codes**: Existing `"schema_version": "1"` JSON shape, `near guard:` / `STALE(bloat:` detail prefixes, control-char safety (`U+0000`/`U+000C`/`U+001B`), `WARN` exit code `0`, and `STALE` exit code `1` remain intact across all modes (`normal`, `--strict`, `--release`, `--json`).
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-doctor-tests.{sh,ps1}` scenarios `W1`–`W16`, `D1`–`D8`
- [x] **AC-4 Multi-boundary & dual-history regression suite**: New dual-shell tests (`D1`–`D8`) verify `90%`, `100%`, and `>100%` boundaries, combined `eligible+25`/`irreducible+25`, verified and unavailable Git history, duplicate headings, equal-byte deterministic ties, UTF-8/CRLF parity, `0-3` space vs `4`-space/tab fence boundaries, `(untitled)` comment-only headings, `U+0000`/`U+000C`/`U+001B` TSV+JSON escaping, absent `docs/STATE.md`, and byte-level read-only safety.
  - **Result**: `Pass`
  - **Evidence**: `Local Bash run-doctor-tests.sh 146/0/0; local PowerShell run-doctor-tests.ps1 -SingleProcess 135/0/12 (all D1–D8, K1–K12, and R24 passed; 12 Windows unprivileged symlink/ACL platform skips passed on Bash and are expected to run in Windows CI post-PR; an earlier parallel-sharded local run had 1 timing miss on pre-existing R24 at 16.897s > 15s while -Shard 4 passed 28/0/0)`
- [x] **AC-5 Checkpoint & retention contracts preserved byte-for-byte**: `workflows/checkpoint.md`, `workflows/doctor.md`, `templates/state-tracker-template.md`, and guard limits remain unmodified.
  - **Result**: `Pass`
  - **Evidence**: `git diff --name-only` shows only the 5 modified tracked files and `git status --short` additionally accounts for 1 new untracked Task Record (preserving pre-existing untracked `This`); `measure-tokens` & `measure-ceremony-overhead` `PASS`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - single-issue implementation (#935) authorized by @lowqualityloey on 2026-12-18 00:49 UTC (stop before commit, push, PR, closure, or #936)`
- **Soft Checkpoint**: `After scripts/check-doctor.{sh,ps1} parity implementation passes prototype probe`
- **Hard Checkpoint**: `After dual-shell tests D1-D8 and full verification gates pass against final diff (with check-changelog-entry.sh empty-range pre-commit check recorded pending post-commit origin/main...HEAD validation); stop before commit/push/PR`
- **Event-Driven Checkpoints**: `Any failing parity test, JSON parser failure, or unintended contract mutation`
- **Stop Conditions**: `Any failing gate or human review boundary reached`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-18 00:56 UTC`
- **Current Actor**: `Maintainer @lowqualityloey (merged); Antigravity (post-merge reconciliation)`
- **Next Action**: `None — PR #940 merged at 18a7a82554db3c67dd5d1d867817e2cc0d9edfa3, Issue #935 closed completed, and post-merge main CI succeeded.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-18 00:56 UTC` | `Antigravity` | `Created after @lowqualityloey authorized bounded #935 diagnostics implementation from origin/main 8a642a1` | `origin/main @ 8a642a1c55fedd7e7d22afe4ca6704cb2c020fd8; issue #935 comment 7804234307` |
| `planned` | `in_progress` | `2026-12-18 00:56 UTC` | `Antigravity` | `Implemented paired section-level STATE.md size diagnostics in scripts/check-doctor.{sh,ps1} and D1-D7 regression tests` | `scripts/check-doctor.{sh,ps1}; scripts/tests/run-doctor-tests.{sh,ps1}` |
| `in_progress` | `awaiting_review` | `2026-12-18 08:06 UTC` | `Antigravity` | `Applied final U+0000 NUL normalization parity fix across Bash/PowerShell and D5 regression coverage, re-ran full dual-shell verification gates cleanly, and prepared PR against main` | `Local Bash doctor 146/0/0; local PowerShell doctor -SingleProcess 135/0/12 (R24 & D1-D8 PASS); dual-shell behavioral & validation gates PASS` |
| `awaiting_review` | `completed` | `2026-12-18 08:35 UTC` | `@lowqualityloey / Antigravity` | `PR #940 merged via --merge on maintainer authorization and Issue #935 closed as completed` | `Merge SHA 18a7a82554db3c67dd5d1d867817e2cc0d9edfa3; PR #940 head 67a283c2b29b491bf4a012569bfc39bf80ca425b; Issue #935 CLOSED (COMPLETED) comment 7835075568` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-doctor.sh` - `add state_section_summary() (LC_ALL=C awk) and state_warn_remediation(); harden json_escape() control-char handling; standardize ' - over:' separator; surface archivable stats + top section(s) on WARN(near guard) and STALE(bloat: ...)`
  - `scripts/check-doctor.ps1` - `add Get-StateSectionSummary() (raw UTF-8 ReadAllBytes) and Get-StateWarnRemediation(); exact parity with check-doctor.sh`
  - `scripts/tests/run-doctor-tests.sh` - `add D1-D8 #935 regression scenarios`
  - `scripts/tests/run-doctor-tests.ps1` - `exact PowerShell parity mirror for D1-D8`
  - `CHANGELOG.md` - `[Unreleased] Added entry documenting #935`
  - `docs/tasks/TASK-2026-12-18-935-doctor-state-section-diagnostics.md` - `this Level 2 Task Record (post-merge reconciliation staged cleanly for reviewed delivery)`
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Local Bash run-doctor-tests.sh 146/0/0 (WSL Ubuntu LF clone); local PowerShell run-doctor-tests.ps1 -SingleProcess 135/0/12 (D1-D8, K1-K12, and R24 PASS; 12 Windows unprivileged symlink/ACL platform skips; earlier parallel-sharded run had 1 pre-existing R24 timing miss at 16.897s > 15s with -Shard 4 rerun 28/0/0 PASS); shellcheck -S warning PASS; PowerShell AST ParseFile 0 errors; run-behavioral-contract-tests.{sh,ps1} (1253/0 Bash, 1252/0 pwsh); validate-references.{sh,ps1} --strict; validate-workflow-invocation.{sh,ps1}; check-math-labels.{sh,ps1}; strict measure-tokens.{sh,ps1}; measure-ceremony-overhead.{sh,ps1}; validate-execution-control.{sh,ps1} --strict (RECORDS=135); git diff --check PASS; substantive check-changelog-entry.{sh,ps1} PASS.`
- **CI Evidence**: `Exact-head PR #940 CI run 50254428968 PASSED 12/12 (0 skipped jobs; Linux Bash doctor 146/0/0; Windows PowerShell doctor 146/0/1 with D1-D8, R24, and all 11 symlink tests passing and sole P20 ACL platform skip; substantive CHANGELOG_GATE|PASS in both shells). Post-merge main push CI run 50257464114 on 18a7a82554db3c67dd5d1d867817e2cc0d9edfa3 completed success (4 passed, 8 code shards skipped per push classification).`
- **Review Evidence**: `Maintainer @lowqualityloey approved merge via --merge after full source and exact-head CI verification; 0 unresolved PR review threads.`
- **Commit Evidence**: `PR commit: 67a283c2b29b491bf4a012569bfc39bf80ca425b (feat/935-doctor-state-section-diagnostics); Merge commit on main: 18a7a82554db3c67dd5d1d867817e2cc0d9edfa3 (parents 8a642a1c55fedd7e7d22afe4ca6704cb2c020fd8 and 67a283c2b29b491bf4a012569bfc39bf80ca425b).`
- **Pull Request Evidence**: `PR #940 (https://github.com/lowqualityloey/promptkit-os/pull/940), MERGED via --merge at 2026-12-18T08:30:46Z, feature branch deleted locally and remotely; Issue #935 CLOSED (COMPLETED) at 2026-12-18T08:30:47Z (https://github.com/lowqualityloey/promptkit-os/issues/935#issuecomment-7835075568).`
- **Release Evidence**: `Not applicable — PR #940 completed ahead of #936 and any future release.`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass; AC-5 Pass (PR #940 merged at 18a7a82554db3c67dd5d1d867817e2cc0d9edfa3; Issue #935 closed completed).`
- **Changed-File Summary**: `Five modified tracked files plus one new Level 2 Task Record (six files total) merged in PR #940; post-merge Task Record reconciliation isolated cleanly on working tree.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Completed with merge evidence; @lowqualityloey / Antigravity; 2026-12-18 08:35 UTC (PR #940 merged at 18a7a82554db3c67dd5d1d867817e2cc0d9edfa3; Issue #935 closed completed)`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
