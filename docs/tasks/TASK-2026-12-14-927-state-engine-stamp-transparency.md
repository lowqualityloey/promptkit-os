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
  - `init.sh` - separate `od` hex-staging read from `awk` RFC 3629 UTF-8 + NUL/UTF-16 validation returning explicit `VALID_UTF8`/`INVALID_UTF8` tokens (propagating `od`/partial-read/`awk` errors/unexpected tokens/staging failures into Step 7 rollback), BOM/EOL/mixed-EOL/EOF-preserving stamp pass, duplicate-anchor skip/warning, inline temp cleanup, `cmp -s` no-op guard (`mtime` untouched), post-`COMMITTED` provenance reporting
  - `init.ps1` - strict `UTF8Encoding($false, $true)` + NUL/UTF-16 byte guard (I/O errors propagate to Step 7 rollback; `DecoderFallbackException` skips cleanly; original no-BOM source encoding preserved), BOM/EOL/mixed-EOL/EOF-preserving stamp pass, duplicate-anchor skip/warning, byte-equality no-op guard (`mtime` untouched), post-commit provenance reporting
  - `package/bin/promptkit-os.js` - comment-only clarification on `writeEngineIdentity()` vs installer `docs/STATE.md` stamping
  - `README.md` - clarify rerun behavior regarding `docs/STATE.md` `Engine Version` stamping, no-op `mtime` preservation, and `@ unknown` archive provenance
  - `package/README.md` - clarify courier `.promptkit/` + `engine.json` scope vs installer `docs/STATE.md` stamping and `@ unknown` archive installs
  - `protocols/setup.md` - align `Engine Version` stamping rules with byte/BOM/EOL/mtime preservation, conservative encoding/duplicate guards, and post-commit reporting (verified zero benchmark or policy-anchor impact)
  - `scripts/tests/run-init-safety-tests.sh` - 19-case shared `#927` Bash stamping matrix (`Test 42a–m`) with exact full-file byte fixture comparisons, no-op `mtime` checks, malformed UTF-8 / UTF-16, duplicate anchors, and post-stamp rollback/Step-8 assertions, plus 9 Bash-specific operational fault-injection & recovery checks (`Test 42n`: `od` read/partial failure, `awk` exit 1/2, empty/unexpected/non-zero token outcomes, `mktemp` failure, and operational `ROLLBACK_FAILED`)
  - `scripts/tests/run-init-safety-tests.ps1` - 19-case shared `#927` PowerShell stamping parity matrix (`Test 42a–m`) with exact full-file byte fixture comparison alongside existing `#925` PowerShell transaction/rollback coverage
  - `CHANGELOG.md` - single `[Unreleased]` Fixed entry for `#927` listing all 13 changed files
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md` - this Level 2 Task Record
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md` - prospective Scope Change Record authorizing `scripts/tests/run-profile-matrix.ps1` (13 files total)
  - `scripts/tests/run-profile-matrix.ps1` - update Test 15 `Engine Version` regex (`\r?$`) so Windows CRLF preservation passes alongside LF without relaxing stamp value checks (original no-BOM encoding preserved)
  - `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` - carried-forward post-merge reconciliation to `completed` / `Done` / `Active Task Pointer: None` / `Completion State: completed` recording `PR #929` merged at `7047ddee72db2a4e59233a1bcf4622c36408bc8b`
- **Explicit Non-Goals**:
  - `No changes to #924 root-resolution or #925 recovery/handshake logic; no new transaction or journaling subsystem; no undeclared runtime dependencies; no changes to the 4-file npm-pack allowlist (package.json, README.md, bin/promptkit-os.js, LICENSE); no #926 work; no merge, tag, release, or issue closure.`
- **Dependencies**: `Pinned origin/main 7047ddee72db2a4e59233a1bcf4622c36408bc8b (PR #929 merge commit); mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate carried forward because package/bin/promptkit-os.js changed.`
- **Risk**: `Low` - `Stamp surgery operates strictly on the matched Engine Version row or first Last Updated insertion point after validating strict UTF-8 and checking byte identity before writing, with Step 7 snapshot/rollback protecting consumer files.`
- **Verification Condition**: `19-case shared #927 dual-shell matrix + 9 Bash-specific operational fault-injection checks in run-init-safety-tests.{sh,ps1} with full-file expected byte comparisons, both profile matrices (20/20), shellcheck -S warning, existing courier fixtures, behavioral contracts, release archive tests, strict validation/measurement gates, execution-control, changelog, secret scan, exact-head CI (12/12, 0 skipped), and fresh final-head adversarial audit.`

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
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-14 08:06 UTC`
- **Current Actor**: `Maintainer @lowqualityloey (merged); Antigravity (post-merge reconciliation)`
- **Next Action**: `None — PR #930 merged and Issue #927 closed as completed; mandatory manual release-npm.yml (dry_run=true) remains carried forward before next release.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-14 08:06 UTC` | `Antigravity` | `Created after @lowqualityloey authorized PR 3 (#927) under Level 2 (Controlled)` | `origin/main @ 7047ddee72db2a4e59233a1bcf4622c36408bc8b; issue #927 comment 7686458479` |
| `planned` | `in_progress` | `2026-12-14 08:07 UTC` | `Antigravity` | `Implemented lossless byte-preserving STATE.md stamping, encoding/duplicate guards, post-commit provenance output, docs, tests, and #924 record reconciliation` | `init.sh, init.ps1, docs, run-init-safety-tests.{sh,ps1}, reconciled #924 record` |
| `in_progress` | `awaiting_review` | `2026-12-14 09:35 UTC` | `Antigravity` | `Completed Commit 3 (4abd26de), exact-head CI 49253960725 (12/12, 0 skipped), and fresh final-head adversarial audit 93ee2458 (PASS, 0 blockers)` | `PR #930 updated; CI 49253960725; audit 93ee2458-4e1f-4a1a-95d7-e0d0483cb16f` |
| `awaiting_review` | `completed` | `2026-12-14 10:49 UTC` | `@lowqualityloey / Antigravity` | `PR #930 merged via --merge on maintainer authorization and Issue #927 closed as completed` | `Merge SHA 8a5543a7ded67dcb127122a0b7cca2e90576c34c; Issue #927 CLOSED (COMPLETED)` |

## Evidence and Completion
- **Changed Files**:
  - `init.sh` - `separate od hex-staging read from awk VALID_UTF8/INVALID_UTF8 token validator (propagating od/partial-read/awk/token/mktemp errors into Step 7 rollback), inline temp cleanup, BOM/EOL/EOF/unrelated-byte lossless STATE.md stamping, duplicate-anchor warning skip, cmp -s no-op mtime guard, post-COMMITTED provenance output`
  - `init.ps1` - `strict UTF8Encoding($false, $true) + NUL/UTF-16 guard (original no-BOM source encoding restored), BOM/EOL/EOF/unrelated-byte lossless STATE.md stamping, duplicate-anchor warning skip, byte-equality no-op mtime guard, post-commit provenance output`
  - `package/bin/promptkit-os.js` - `comment-only clarification distinguishing writeEngineIdentity() (.promptkit/engine.json) from installer docs/STATE.md stamping`
  - `README.md` - `clarify rerun docs/STATE.md Engine Version stamping, no-op mtime preservation, and @ unknown archive provenance`
  - `package/README.md` - `clarify courier vs installer docs/STATE.md stamping and @ unknown archive SHA behavior`
  - `protocols/setup.md` - `align Engine Version stamp rules with BOM/EOL/EOF/mtime preservation, encoding/duplicate guards, and post-commit reporting (verified zero benchmark/anchor impact)`
  - `scripts/tests/run-init-safety-tests.sh` - `19-case shared #927 Bash stamping matrix (Test 42a-m) + 9 Bash-specific operational fault-injection & recovery cases (Test 42n)`
  - `scripts/tests/run-init-safety-tests.ps1` - `19-case shared #927 PowerShell parity stamping matrix (Test 42a-m) alongside existing #925 PowerShell rollback coverage`
  - `CHANGELOG.md` - `single [Unreleased] Fixed entry for #927 listing all 13 changed files`
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md` - `this Level 2 Task Record`
  - `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md` - `prospective Scope Change Record approving scripts/tests/run-profile-matrix.ps1 (13 total files)`
  - `scripts/tests/run-profile-matrix.ps1` - `allow optional CR (\r?$) in Test 15 Engine Version regex so preserved CRLF matches alongside LF (original no-BOM source encoding restored)`
  - `docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md` - `post-merge lifecycle reconciliation to completed / Done / None with verified PR #929 merge SHA 7047ddee72db2a4e59233a1bcf4622c36408bc8b`
- **Scope Change Records**: `docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Commit 3 dual-shell suite: shellcheck -S warning (55 CI-scoped scripts PASS), run-profile-matrix.{sh,ps1} (20/20 both shells), run-init-safety-tests.{sh,ps1} (19 shared #927 stamping cases PASS in both shells with full-file cmp -s / SequenceEqual checks, unchanged pre-aged mtime on no-op LF/CRLF, UTF-8 BOM + CRLF replace/insert/no-op, mixed LF/CRLF, EOF newline preservation, BOM line-1, special chars/Unicode, duplicate Engine Version ambiguity skip, missing-anchor/0-byte skip, malformed UTF-8 & UTF-16LE/NUL skip, archive/git/unresolved-.git provenance, post-stamp ROLLBACK_CONFIRMED & ROLLBACK_FAILED distinction, Step 8 post-commit output; PLUS 9 Bash-specific Test 42n operational fault-injection & recovery cases covering od read fail, partial od fail, awk exit 1 & 2, empty exit 0, unexpected token exit 0, INVALID_UTF8 + exit 2, validation mktemp failure -> ROLLBACK_CONFIRMED with exact BOM+CRLF STATE.md restored & zero false encoding/stamp claim, and operational od fail -> ROLLBACK_FAILED backup preservation); init.ps1 & run-profile-matrix.ps1 no-BOM baseline restored; courier fixtures (46/46), behavioral (1235/0 Bash, 1234/0 pwsh), release-archive (39/0 both), validate-execution-control (RECORDS=132), validate-references --strict (673 files), strict measurement gates, check-changelog-entry, scan-staged-secrets, bash -n, node --check, pwsh AST parse, and git diff --check all PASS. Zero benchmark or POLICY_ANCHORS impact.`
- **CI Evidence**: `Commit 1 (de056f5e42f2bd230d7e59c1367c8d4e50b47f61) run 49243673220 passed 8/12 and failed 4/12 (SC2034 & Test 15 CRLF). Commit 2 (58957104143b8d7c6c751d04f92611a9986fa279) exact-head CI run 49248665388 PASSED 12/12 (0 skipped). Commit 3 (4abd26de4e85c2be222d06938f2fa13ed90fbfad) exact-head CI run 49253960725 PASSED 12/12 (0 skipped).`
- **Review Evidence**: `Scope-001 prospectively approved on 2026-12-14 08:40 UTC. Commit 2 11-point adversarial audit (subagent 5ef029d3-bc11-45cf-843e-e45818ecb3eb on 5895710) identified 1 Area 2 pipeline error-propagation edge case in init.sh plus 3 non-blocking observations, all resolved in Commit 3. Fresh Commit 3 final-head adversarial audit (subagent 93ee2458-4e1f-4a1a-95d7-e0d0483cb16f on 4abd26de4e85c2be222d06938f2fa13ed90fbfad) returned PASS with 0 substantive defects/blockers. Maintainer @lowqualityloey authorized merge; no formal GitHub PR review submitted.`
- **Commit Evidence**: `Commit 1: de056f5e42f2bd230d7e59c1367c8d4e50b47f61; Commit 2: 58957104143b8d7c6c751d04f92611a9986fa279; Commit 3 (final PR head): 4abd26de4e85c2be222d06938f2fa13ed90fbfad; Merge commit on main: 8a5543a7ded67dcb127122a0b7cca2e90576c34c.`
- **Pull Request Evidence**: `PR #930 (https://github.com/lowqualityloey/promptkit-os/pull/930), MERGED via --merge at 2026-12-14T10:48:17Z, merge SHA 8a5543a7ded67dcb127122a0b7cca2e90576c34c, feature branch fix/927-state-engine-stamp-transparency deleted; Issue #927 CLOSED (COMPLETED) at 2026-12-14T10:49:12Z (comment 7696056631).`
- **Release Evidence**: `Not applicable — PR 3 implementation only; mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate carried forward because package/bin/promptkit-os.js changed.`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass; AC-5 Pass (Commit 3 head 4abd26de4e85c2be222d06938f2fa13ed90fbfad, CI run 49253960725 12/12, audit 93ee2458 PASS, merged at 8a5543a7ded67dcb127122a0b7cca2e90576c34c).`
- **Changed-File Summary**: `Thirteen approved files on fix/927-state-engine-stamp-transparency (init.sh, init.ps1, package/bin/promptkit-os.js, README.md, package/README.md, protocols/setup.md, scripts/tests/run-init-safety-tests.sh, scripts/tests/run-init-safety-tests.ps1, scripts/tests/run-profile-matrix.ps1, CHANGELOG.md, docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.md, docs/tasks/TASK-2026-12-14-927-state-engine-stamp-transparency.scope-001.md, docs/tasks/TASK-2026-12-14-924-courier-unc-root-resolution.md).`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Completed with merge evidence; @lowqualityloey / Antigravity; 2026-12-14 10:49 UTC (PR #930 merged at 8a5543a7ded67dcb127122a0b7cca2e90576c34c; Issue #927 closed completed)`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
