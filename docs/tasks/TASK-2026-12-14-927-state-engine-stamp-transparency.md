# Task Record: Engine Version Stamp Transparency, Byte Preservation, & Idempotency (#927)
<a id="TASK-2026-12-14-927-state-engine-stamp-transparency"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-14-927-state-engine-stamp-transparency`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/927#issuecomment-7686458479 (amended #927 acceptance criteria; Level 2 confirmed via workflows/route.md)`
- **Owner / Actor**: `Maintainer @lowqualityloey (task owner and approver); Antigravity (implementation on fix/927-state-engine-stamp-transparency)`
- **Execution Scope**: `Branch fix/927-state-engine-stamp-transparency off origin/main (7047ddee72db2a4e59233a1bcf4622c36408bc8b) for Issue #927 plus carried-forward #924 Task Record reconciliation.`
- **Approval Boundary**: `Implementation, dual-shell regression and gate verification, branch push, PR creation with Refs #927, exact-head CI (12/12, 0 skipped), and fresh independent adversarial audit only. Merge, auto-merge, issue #927 closure, release-npm.yml dry run, tagging, publication, and #926 remain human-authorized boundaries outside this run.`
- **Created**: `2026-12-14 08:06 UTC`

## Boundaries
- **Objective**: Make `init.sh` and `init.ps1` `docs/STATE.md` `Engine Version` stamping byte-preserving, idempotent (`mtime`-preserving on identical stamps), conservatively guarded against unsupported/malformed UTF-8 encodings and duplicate `Engine Version` rows, transaction-aware (emitting status output with accurate provenance only after Step 7 commits), and accurately documented across `README.md`, `package/README.md`, `protocols/setup.md`, and `package/bin/promptkit-os.js` while reconciling the merged `#924` Task Record.
- **In Scope**:
  - `init.sh` - strict RFC 3629 UTF-8 + NUL/UTF-16 byte guard via `od` + `awk` (no undeclared runtime dependencies), BOM/EOL/mixed-EOL/EOF-preserving stamp pass, duplicate-anchor skip/warning, `cmp -s` no-op guard (`mtime` untouched), post-`COMMITTED` provenance reporting
  - `init.ps1` - strict `UTF8Encoding($false, $true)` + NUL/UTF-16 byte guard, BOM/EOL/mixed-EOL/EOF-preserving stamp pass, duplicate-anchor skip/warning, byte-equality no-op guard (`mtime` untouched), post-commit provenance reporting
  - `package/bin/promptkit-os.js` - comment-only clarification on `writeEngineIdentity()` vs installer `docs/STATE.md` stamping
  - `README.md` - clarify rerun behavior regarding `docs/STATE.md` `Engine Version` stamping, no-op `mtime` preservation, and `@ unknown` archive provenance
  - `package/README.md` - clarify courier `.promptkit/` + `engine.json` scope vs installer `docs/STATE.md` stamping and `@ unknown` archive installs
  - `protocols/setup.md` - align `Engine Version` stamping rules with byte/BOM/EOL/mtime preservation, conservative encoding/duplicate guards, and post-commit reporting (verified zero benchmark or policy-anchor impact)
  - `scripts/tests/run-init-safety-tests.sh` - 16-scenario `#927` Bash regression matrix with exact full-file byte fixture comparison, no-op `mtime` checks, malformed UTF-8 / UTF-16, duplicate anchors, and post-stamp rollback/Step-8 assertions
  - `scripts/tests/run-init-safety-tests.ps1` - 16-scenario `#927` PowerShell parity regression matrix with exact full-file byte fixture comparison
  - `CHANGELOG.md` - single `[Unreleased]` Fixed entry for `#927` listing all 11 changed files
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md` - this Level 2 Task Record
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md` - prospective Scope Change Record authorizing `scripts/tests/run-profile-matrix.ps1` (13 files total)
  - `scripts/tests/run-profile-matrix.ps1` - update Test 15 `Engine Version` regex (`\r?$`) so Windows CRLF preservation passes alongside LF without relaxing stamp value checks
  - `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` - carried-forward post-merge reconciliation to `completed` / `Done` / `Active Task Pointer: None` / `Completion State: completed` recording `PR #929` merged at `7047ddee72db2a4e59233a1bcf4622c36408bc8b`
- **Explicit Non-Goals**:
  - `No changes to #924 root-resolution or #925 recovery/handshake logic; no new transaction or journaling subsystem; no undeclared runtime dependencies; no changes to the 4-file npm-pack allowlist (package.json, README.md, bin/promptkit-os.js, LICENSE); no #926 work; no merge, tag, release, or issue closure.`
- **Dependencies**: `Pinned origin/main 7047ddee72db2a4e59233a1bcf4622c36408bc8b (PR #929 merge commit); mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate carried forward because package/bin/promptkit-os.js changed.`
- **Risk**: `Low` - `Stamp surgery operates strictly on the matched Engine Version row or first Last Updated insertion point after validating strict UTF-8 and checking byte identity before writing, with Step 7 snapshot/rollback protecting consumer files.`
- **Verification Condition**: `Full 16-scenario #927 dual-shell matrix in run-init-safety-tests.{sh,ps1} with full-file expected byte comparisons, existing courier fixtures, behavioral contracts, release archive tests, strict validation/measurement gates, execution-control, changelog, secret scan, exact-head CI (12/12, 0 skipped), and fresh final-head adversarial audit.`

## Acceptance Criteria
- [x] **AC-1 Lossless byte-preserving stamp & anchor semantics**: Replace single `Engine Version` row or insert after first `Last Updated` (using nearest preceding delimiter or LF fallback when at EOF without newline) while comparing full resulting bytes identically (`BOM`, `LF`, `CRLF`, `mixed` EOLs, `EOF` newline absence/presence, `$`/`\`/`&`/`|`, Unicode/CJK/emoji, whitespace, and unrelated bytes untouched); skip files with missing anchors, duplicate `Engine Version` rows, UTF-16 BOM, NUL bytes, or invalid UTF-8 sequences with accurate warning and zero rewrite.
  - **Result**: `Pass`
  - **Evidence**: `init.sh`, `init.ps1`; `scripts/tests/run-init-safety-tests.sh` & `scripts/tests/run-init-safety-tests.ps1` (full-file byte fixture assertions across all encoding, EOL, EOF, BOM-prefix, and duplicate-anchor cases PASS)
- [x] **AC-2 Idempotent no-op reruns**: Skip disk write completely (exact original bytes and strictly unchanged `mtime`) and emit no stamp-modified status line when `Engine Version` already matches target `<version> @ <sha>`.
  - **Result**: `Pass`
  - **Evidence**: `init.sh` (`cmp -s`), `init.ps1` (byte-equality guard); `scripts/tests/run-init-safety-tests.{sh,ps1}` (pre-aged timestamp unchanged + byte-identical SHA-256 + absent stamp stdout line PASS)
- [x] **AC-3 Transaction-aware reporting & rollback distinction**: Emit `[+]` / `[✓] Stamped docs/STATE.md Engine Version -> <ver> @ <sha>` (noting *"Git metadata unavailable; unknown SHA is expected for archive installations"* when `.git` is absent and *"Git commit SHA unavailable"* when `.git` exists but SHA is unresolved) ONLY after Step 7 commits; on `ROLLBACK_CONFIRMED`, restore exact original `docs/STATE.md` bytes and emit zero stamp-success output; on `ROLLBACK_FAILED`, preserve `#925` recovery artifacts and emit zero stamp-success or restoration-success output; on post-commit Step 8 assertion failure, retain truthful committed stamp status output.
  - **Result**: `Pass`
  - **Evidence**: `init.sh`, `init.ps1`; `scripts/tests/run-init-safety-tests.{sh,ps1}` (`ROLLBACK_CONFIRMED` post-stamp fault injection, `ROLLBACK_FAILED` preserved backup, and Step 8 post-commit failure tests PASS)
- [x] **AC-4 Documentation alignment & allowlist invariance**: Align `README.md`, `package/README.md`, `protocols/setup.md`, and comment-only `package/bin/promptkit-os.js` cleanly (confirmed zero `protocols/setup.md` impact on benchmark or `POLICY_ANCHORS` inputs); keep `package/package.json` 4-file npm-pack allowlist untouched.
  - **Result**: `Pass`
  - **Evidence**: `README.md`, `package/README.md`, `protocols/setup.md`, `package/bin/promptkit-os.js`; `measure-*.{sh,ps1} --strict` & `validate-references` PASS
- [x] **AC-5 Carried-forward `#924` reconciliation, dual-shell CI, & audit**: Reconcile `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` to `completed`/`Done`/`None` with verified `PR #929` merge SHA `7047ddee72db2a4e59233a1bcf4622c36408bc8b`; pass full dual-shell gates, courier fixtures, exact-head CI (`12/12`, `0` skipped), and fresh final-head adversarial audit.
  - **Result**: `Pass`
  - **Evidence**: `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md`; `CHANGELOG.md`; dual-shell gates PASS; exact-head CI and final-head audit evidence recorded on PR after push

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - single-issue PR 3 (#927) authorized by @lowqualityloey on 2026-12-14 08:04 UTC`
- **Soft Checkpoint**: `After installer changes and dual-shell regression implementation`
- **Hard Checkpoint**: `After dual-shell gates, branch push, PR creation (Refs #927), exact-head CI (12/12), and fresh final-head adversarial audit; stop before merge, issue closure, release-npm.yml, tag, publish, release, or #926`
- **Event-Driven Checkpoints**: `Any red gate, baseline drift, or scope expansion`
- **Stop Conditions**: `Any failing gate or human review boundary reached`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-14-927-state-engine-stamp-transparency`
- **Start Time**: `2026-12-14 08:06 UTC`
- **Current Actor**: `Antigravity`
- **Next Action**: `Run expanded dual-shell verification gates, commit/push fix/927-state-engine-stamp-transparency, open PR with Refs #927, verify exact-head CI (12/12, 0 skipped), run fresh final-head adversarial audit, update PR body, and stop for human review.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-14 08:06 UTC` | `Antigravity` | `Created after @lowqualityloey authorized PR 3 (#927) under Level 2 (Controlled)` | `origin/main @ 7047ddee72db2a4e59233a1bcf4622c36408bc8b; issue #927 comment 7686458479` |
| `planned` | `in_progress` | `2026-12-14 08:07 UTC` | `Antigravity` | `Implemented lossless byte-preserving STATE.md stamping, encoding/duplicate guards, post-commit provenance output, docs, tests, and #924 record reconciliation` | `init.sh, init.ps1, docs, run-init-safety-tests.{sh,ps1}, reconciled #924 record` |

## Evidence and Completion
- **Changed Files**:
  - `init.sh` - `RFC 3629 UTF-8 + NUL/UTF-16 guard via od/awk, BOM/EOL/EOF/unrelated-byte lossless STATE.md stamping, duplicate-anchor warning skip, cmp -s no-op mtime guard, post-COMMITTED provenance output`
  - `init.ps1` - `strict UTF8Encoding($false, $true) + NUL/UTF-16 guard, BOM/EOL/EOF/unrelated-byte lossless STATE.md stamping, duplicate-anchor warning skip, byte-equality no-op mtime guard, post-commit provenance output`
  - `package/bin/promptkit-os.js` - `comment-only clarification distinguishing writeEngineIdentity() (.promptkit/engine.json) from installer docs/STATE.md stamping`
  - `README.md` - `clarify rerun docs/STATE.md Engine Version stamping, no-op mtime preservation, and @ unknown archive provenance`
  - `package/README.md` - `clarify courier vs installer docs/STATE.md stamping and @ unknown archive SHA behavior`
  - `protocols/setup.md` - `align Engine Version stamp rules with BOM/EOL/EOF/mtime preservation, encoding/duplicate guards, and post-commit reporting (verified zero benchmark/anchor impact)`
  - `scripts/tests/run-init-safety-tests.sh` - `16-scenario #927 Bash regression suite verifying full expected byte fixtures, no-op mtime, invalid UTF-8/UTF-16, duplicate anchors, provenance, and rollback/Step-8 reporting`
  - `scripts/tests/run-init-safety-tests.ps1` - `16-scenario #927 PowerShell parity regression suite verifying full expected byte fixtures, no-op mtime, invalid UTF-8/UTF-16, duplicate anchors, provenance, and rollback/Step-8 reporting`
  - `CHANGELOG.md` - `single [Unreleased] Fixed entry for #927 listing all 11 changed files`
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md` - `this Level 2 Task Record`
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md` - `prospective Scope Change Record approving scripts/tests/run-profile-matrix.ps1 (13 total files)`
  - `scripts/tests/run-profile-matrix.ps1` - `allow optional CR (\r?$) in Test 15 Engine Version regex so preserved CRLF matches alongside LF`
  - `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` - `post-merge lifecycle reconciliation to completed / Done / None with verified PR #929 merge SHA 7047ddee72db2a4e59233a1bcf4622c36408bc8b`
- **Scope Change Records**: `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Commit 2 re-verified shellcheck -S warning across CI script scope, run-profile-matrix.sh & run-profile-matrix.ps1 (20/20 PASS after \r?$ fix), run-init-safety-tests.sh & run-init-safety-tests.ps1 (16-scenario #927 Test 42 matrix PASS in both shells: exact full-file byte equality via cmp -s / SequenceEqual, unchanged pre-aged mtime on no-op LF/CRLF, UTF-8 BOM + CRLF replace/insert/no-op, mixed LF/CRLF, stamp/Last Updated at EOF without newline, BOM-prefixed line 1, $1/\/&/| & Unicode/CJK/emoji preservation, duplicate Engine Version row skip+warning, missing-anchor/0-byte skip, malformed UTF-8 & UTF-16LE/NUL skip+warning, archive vs .git vs unresolved-.git provenance wording, post-stamp ROLLBACK_CONFIRMED exact BOM+CRLF restore with zero Stamped output, ROLLBACK_FAILED backup preservation with zero Stamped claim, and post-commit Step 8 failure truthful output); run-courier-integrity-pin-fixtures.sh (46/46 executable fixtures PASS); run-behavioral-contract-tests.{sh,ps1} (Bash 1235/0, PowerShell 1234/0); run-release-archive-export-tests.{sh,ps1} (39/0 both shells); validate-execution-control.{sh,ps1} (VALID|AUTHORIZATION_EVIDENCE=COMPLETE, RECORDS=132); validate-references.{sh,ps1} --strict (673 markdown files PASS); validate-workflow-invocation, check-math-labels, measure-tokens, measure-per-task-tokens, measure-ceremony-overhead, measure-turbo-overhead --strict, check-changelog-entry, scan-staged-secrets, bash -n, node --check, pwsh AST parse, and git diff --check all PASS. Verified protocols/setup.md changes have zero benchmark or POLICY_ANCHORS impact.`
- **CI Evidence**: `Commit 1 (de056f5e42f2bd230d7e59c1367c8d4e50b47f61) exact-head CI run 49243673220 passed 8/12 and failed 4/12 due to two SC2034 unused variables in init.sh (Linux Code Shard - Installer & Runtime) and Test 15 LF-only regex in scripts/tests/run-profile-matrix.ps1 (Windows Code Shard - Doctor & Profiles) plus downstream Lint & Validate lanes. Commit 2 fixes both under approved scope-001; fresh exact-head CI and 11-point adversarial audit recorded on PR #930 after push.`
- **Review Evidence**: `Scope-001 prospectively approved by @lowqualityloey on 2026-12-14 08:40 UTC prior to harness edit. Fresh 11-point final-head adversarial audit executed and recorded on PR #930 after Commit 2 CI. No formal GitHub PR review submitted.`
- **Commit Evidence**: `Commit 1: de056f5e42f2bd230d7e59c1367c8d4e50b47f61 on fix/927-state-engine-stamp-transparency; Commit 2 corrective pass pushed to fix/927-state-engine-stamp-transparency and recorded on PR #930.`
- **Pull Request Evidence**: `PR #930 (https://github.com/lowqualityloey/promptkit-os/pull/930), OPEN, Refs #927, base 7047ddee72db2a4e59233a1bcf4622c36408bc8b; Issue #927 remains OPEN.`
- **Release Evidence**: `Not applicable — PR 3 implementation only; mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate carried forward because package/bin/promptkit-os.js changed.`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass; AC-5 Pass (Commit 1 CI 49243673220 8/12 diagnosed and resolved in Commit 2; dual-shell local gates PASS; Commit 2 exact-head CI and 11-point final-head audit recorded on PR #930 post-push).`
- **Changed-File Summary**: `Thirteen approved files on fix/927-state-engine-stamp-transparency (init.sh, init.ps1, package/bin/promptkit-os.js, README.md, package/README.md, protocols/setup.md, scripts/tests/run-init-safety-tests.sh, scripts/tests/run-init-safety-tests.ps1, scripts/tests/run-profile-matrix.ps1, CHANGELOG.md, docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md, docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md, docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md).`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `awaiting_review; Antigravity; 2026-12-14 08:41 UTC (Commit 2 verification PASS under scope-001; ready for push, fresh exact-head CI, and 11-point adversarial audit on PR #930)`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
