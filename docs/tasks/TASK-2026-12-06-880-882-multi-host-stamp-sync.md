# Task Record: Issues #880 and #882 — Audit every host stamp and honor intentional GEMINI.md splits

<a id="TASK-2026-12-06-880-882-multi-host-stamp-sync"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-06-880-882-multi-host-stamp-sync`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/880`; `https://github.com/lowqualityloey/promptkit-os/issues/882`; `workflows/sync.md`; `workflows/doctor.md`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch fix/880-882-multi-host-stamp-sync, cut from origin/main b4f47c0 (the merge of PR #888 / #883), for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits authorized on 2026-12-06. The owner authorized branch push and pull-request creation on 2026-12-07; merge, tag, release, and issue closure remain unauthorized without explicit human confirmation.`
- **Created**: `2026-12-06 10:00 UTC`

## Boundaries
- **Objective**: `Make pk:doctor audit the Engine stamp of every installed host directive instead of stopping at the first readable file, recognise an intentional GEMINI.md split without reverting the #764 one-block AGENTS.md default or double-injecting, and align the sync documentation with the full supported host set and project runtime pins.`
- **In Scope**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `workflows/sync.md`
  - `workflows/doctor.md`
  - `workflows/test.md`
  - `templates/project-profile-template.md`
  - `docs/HOST-CONFORMANCE.md`
  - `docs/specs/issue-547-pk-doctor.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `README.md`
  - `FAQ.md`
  - `docs/tasks/TASK-2026-12-06-880-882-multi-host-stamp-sync.md`
- **Explicit Non-Goals**:
  - `No redesign of Execution State and no migration of existing Task Record schemas.`
  - `No change to the #764 default: a normal install keeps the managed block in AGENTS.md only and GEMINI.md is not injected.`
  - `No automatic rewrite of GEMINI.md or PROMPTKIT.md; --fix repairs the missing AGENTS.md block only and refuses invalid paths.`
  - `No new Node.js requirement in init.sh, init.ps1, check-doctor.sh, check-doctor.ps1, run-behavioral-eval.sh, or run-behavioral-eval.ps1.`
  - `No rewrite of the six-state version-drift table, the doctor vocabulary, or the host Live Runtime Fidelity tiers.`
  - `No weakening of a fixture or gate to reach a green result.`
  - `No merge, tag, release, or issue closure.`
- **Dependencies**: `Issue #764 fixes the default one-block AGENTS.md layout. Issue #885 supplies the coverage vocabulary used elsewhere in the doctor. The split declaration is read from PROMPTKIT.md; the 24,000-byte cap is measured with wc -c in Bash and .Length in PowerShell, never with GNU stat.`
- **Risk**: `A split heuristic can misclassify a stale GEMINI.md as intentional, and a broadened audit can turn previously green installs red. The implementation therefore requires either an explicit PROMPTKIT.md declaration or a measured cap overrun, audits the GEMINI.md block itself rather than trusting the declaration alone, rejects any duplicate block, and leaves every ordinary single-host install unchanged.`
- **Verification Condition**: `Every installed host file is audited; a declared or cap-triggered split with a current GEMINI.md stamp passes while a stale split fails; a declared or undeclared duplicate block is DIVERGED; the #764 default remains one AGENTS.md block; --fix never writes GEMINI.md; empty Engine SHAs and symlinked GEMINI.md files are rejected in both shells; `Engine:` lines outside the managed block are ignored, both Cursor directive files are audited when both exist, and `--fix` refuses to append an `AGENTS.md` block under an unqualified `GEMINI.md` split; both doctor suites and both behavioral suites pass in both shells; and every required repository gate in the table below passes, with only the baseline shell-lint warnings and a host-default AI-attribution skip noted there.`

## Acceptance Criteria
- [x] **AC-1**: Every installed host directive is audited instead of the first match, with `OK`, `STALE`, `DIVERGED`, and `INCOMPLETE` states and no early break.
  - **Result**: Complete
  - **Evidence**: `scripts/check-doctor.sh` and `scripts/check-doctor.ps1` build one deduplicated list from the ten supported host files plus `GEMINI.md` when present or declared, then call one shared row function per file. Each managed block reads only its first `Engine:` line, ignoring any `Engine:` text outside the markers; the same commit is `OK`, an ancestor is `STALE`, a non-ancestor or unresolvable commit is `DIVERGED`, and a missing or malformed stamp is `INCOMPLETE`. Details name the host stamp and the on-disk version/SHA; remediation says to re-run the installer and never rewrites the host file. The old first-match break is gone. Fixtures N22, N24, N25, N26, N27, and N32 cover a stale or divergent secondary host, a host block with no stamp, and an out-of-block `Engine:` decoy. Fixtures N33–N35 cover dual Cursor files that are both current, a stale `.cursor/rules/promptkit.mdc` beside a current `.cursorrules`, and an unresolvable modern Cursor stamp.
- [x] **AC-2**: An intentional `GEMINI.md` split passes without reverting the #764 default or double-injecting; stale splits fail and duplicates are rejected.
  - **Result**: Complete
  - **Evidence**: A split is recognised only when `GEMINI.md` carries the managed block and either `PROMPTKIT.md` declares `gemini-directive: GEMINI.md` (leading/trailing whitespace, surrounding backticks, and case tolerated) or an unblocked `AGENTS.md` plus the `GEMINI.md` block exceed `HOST_FILE_CAP_BYTES=24000` (Bash `wc -c`; PowerShell `.Length` and UTF-8 byte count). Under a valid split `AGENTS.md` reports `SKIP(intentional host split)` and `GEMINI.md` is audited. Both files carrying the block report `DIVERGED` with remediation to remove one copy, whether declared or undeclared. A declared-but-absent `GEMINI.md` reports `MISSING`; `--fix` never writes `GEMINI.md`. A `--fix` run also refuses to append a second block to `AGENTS.md` when `GEMINI.md` carries a block and no valid split is declared: it reports `DIVERGED`, names the declaration and removal paths, and leaves `AGENTS.md` byte-identical. The default #764 layout (one block in `AGENTS.md`, none in `GEMINI.md`) is unchanged and not double-injected. Fixtures N23–N26, N28, and N31 cover declaration variants, the cap path, a stale split, a duplicate, and the unqualified-split `--fix` refusal.
- [x] **AC-3**: The sync documentation lists the full supported host set, audits every stamp, reads project runtime pins, and treats legacy-partial intake as incomplete rather than broken.
  - **Result**: Complete
  - **Evidence**: `workflows/sync.md` Step 1 lists `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `.opencode/rules.md`, `.cursorrules` (or `.cursor/rules/promptkit.mdc`), `.clinerules/promptkit.md` (or `.clinerules`), `.windsurfrules`, `.traerules`, `.github/copilot-instructions.md`, and `CONVENTIONS.md`, and Comparison (a) emits one line per installed file instead of the first match. The profile audit reads `.nvmrc`, `.node-version`, `package.json#engines`, `go.mod`, `rust-toolchain.toml`, and `.python-version` instead of the shell global `node -v`; `intake-status: legacy-partial` is reported as incomplete intake with an advisory refresh path; and detection remains read-only with no `PROMPTKIT.md` mutation. `templates/project-profile-template.md` and `workflows/test.md` document optional `env -u PROJECT_ENV_VAR TZ=UTC` and PowerShell `Remove-Item Env:` patterns without hardcoding another repository's variable names. `workflows/doctor.md` and `docs/specs/issue-547-pk-doctor.md` carry the same multi-host and split contract; `workflows/sync.md` also says to audit both Cursor files when both exist and to read `Engine:` only from the managed block.
- [x] **AC-4**: Both doctor fixture suites and both behavioral suites cover the new behaviour and pass.
  - **Result**: Complete
  - **Evidence**: `scripts/tests/run-doctor-tests.sh` reports `Passed: 84 | Failed: 0 | Skipped: 0` and `scripts/tests/run-doctor-tests.ps1` reports `Passed: 84 | Failed: 0 | Skipped: 0`. The suite helper writes every host except `GEMINI.md`, preserving the #764 default; the split fixtures write `GEMINI.md` explicitly. Review regressions N29 (empty Engine SHA -> `INCOMPLETE`) and N30 (a symlinked `GEMINI.md` cannot grant `AGENTS.md` an intentional-split `SKIP`) run in both shells, with N30 skipped only where symlink creation is unavailable. The PR #889 review pass adds N31 (unqualified-split `--fix` refusal with `AGENTS.md` byte-identical), N32 (out-of-block `Engine:` decoy ignored), and N33–N35 (dual Cursor current, stale, and unresolvable stamps). The behavioral doctor fixture stamps `Engine: <version> (<sha>)` from the real engine HEAD because the all-host audit otherwise correctly returns `INCOMPLETE`; both behavioral suites then pass `1205 | 0`.
- [x] **AC-5**: Documentation, changelog, benchmarks, and every repository gate are consistent at the final local head.
  - **Result**: Complete
  - **Evidence**: `CHANGELOG.md` carries two `[Unreleased]` Added bullets for #882 and #880 plus a `Fixed` bullet for the PR #889 review pass; `docs/BENCHMARKS.md` anchors at `f317cf1` with the full workflow set at 136,866 tok and core-six at 38,246 tok; both strict token budgets remain `2,383/2,425` and `1,440/1,450`. `README.md`, `FAQ.md`, and the benchmark comparison table now use the measured rounded 38.2k core-six figure, and `workflows/test.md` Step 6 is numbered sequentially. The verification table below records every gate result on the reviewed working tree, and PR #889 carries the change for review.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Initial batch: shared Bash and PowerShell scanner, duplicate and split handling, both fixture suites, documentation, benchmark restatement, then this record. Owner-review batch: empty-SHA and symlink hardening, rounded-baseline alignment, sequential test-step numbering, N29/N30 fixtures, then this record update.`
- **Soft Checkpoint**: `After both doctor suites and both behavioral suites pass.`
- **Hard Checkpoint**: `Before the benchmark and record commits, so the recorded host contract matches the shipped scanners.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture stops the work rather than being relaxed.`
- **Stop Conditions**: `A gate that cannot pass without weakening a rubric; any request to merge, tag, release, or close an issue without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-06 10:00 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `None — PR #889 merged to main (37bd04f) and issues #880 and #882 closed; eligible for v2.11.0 release evaluation.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-06 10:00 UTC` | `DeepSeek Harness agent (lead)` | `Created from issues #880 and #882` | `origin/main b4f47c0` |
| `planned` | `in_progress` | `2026-12-06 10:05 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-06 10:50 UTC` | `DeepSeek Harness agent (lead)` | `All acceptance criteria satisfied; both shells and every repository gate green` | `f28302d, 86347b2, 8d49322` |
| `awaiting_review` | `in_progress` | `2026-12-06 11:00 UTC` | `DeepSeek Harness agent (lead)` | `Owner review identified four fixes` | `fix/880-882-multi-host-stamp-sync review` |
| `in_progress` | `awaiting_review` | `2026-12-06 11:35 UTC` | `DeepSeek Harness agent (lead)` | `Review fixes applied; local gates re-run; pull request opened` | `d0d9836, PR #889` |
| `awaiting_review` | `in_progress` | `2026-12-06 12:30 UTC` | `DeepSeek Harness agent (lead)` | `Owner review identified three host-audit fixes` | `PR #889 review` |
| `in_progress` | `awaiting_review` | `2026-12-06 12:55 UTC` | `DeepSeek Harness agent (lead)` | `In-block stamp scoping, dual Cursor audit, and --fix refusal implemented with N31-N35 regressions` | `f317cf1` |
| `awaiting_review` | `completed` | `2026-12-06 14:13 UTC` | `lowqualityloey (human owner)` | `PR #889 merged to main (37bd04f) after 12/12 CI green at ee9e4d2; issues #880 and #882 closed` | `PR #889 (37bd04f), CI run #1529 (47657432721), main run #1530 (47659608497), #880, #882` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `workflows/sync.md`
  - `workflows/doctor.md`
  - `workflows/test.md`
  - `templates/project-profile-template.md`
  - `docs/HOST-CONFORMANCE.md`
  - `docs/specs/issue-547-pk-doctor.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `README.md`
  - `FAQ.md`
  - `docs/tasks/TASK-2026-12-06-880-882-multi-host-stamp-sync.md`
- **Scope Change Records**: `No scope change after the assignment. The only correction inside scope was to reject a duplicate AGENTS.md/GEMINI.md block even without a split declaration, matching the documented contract, and to align the test helpers with the #764 one-block default so the new audit is exercised against realistic fixtures.`
- **Checkpoint Records**: `Soft checkpoint after both doctor suites reached 84/84 in both shells and both behavioral suites reached 1205/0. Hard checkpoint before the benchmark and record commits: the 136,866-token full set and 38,246-token core-six were measured live and restated in a separate maintenance commit.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local Bash and PowerShell 7 gates passed on ee9e4d2 (doctor 84/84 both shells, behavioral contract 1205/0 both shells, init safety, execution-control, references, tokens BALANCED=2383 LITE=1440, core-six 38,246, changelog, lint), and PR #889 run #1529 (47657432721) passed 12/12. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 84 \| Failed: 0 \| Skipped: 0` |
| Doctor fixtures (PowerShell, native) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 84 \| Failed: 0 \| Skipped: 0` |
| Behavioral contract (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1205 \| Failed: 0` |
| Behavioral contract (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1205 \| Failed: 0` |
| Init safety (Bash) | `bash scripts/tests/run-init-safety-tests.sh` | exit 0 |
| Init safety (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-init-safety-tests.ps1` | exit 0 |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict` | `VALID\|RECORDS=109\|ROOT=.` |
| Execution control (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-execution-control.ps1 -Root . -Strict` | `VALID\|RECORDS=109\|ROOT=.` |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| Reference validation (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | exit 0, all references valid |
| Invocation manifest (Bash) | `bash scripts/validate-workflow-invocation.sh --root .` | `PASS\|26 rows (5 user-only, 21 model-invocable)` |
| Invocation manifest (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-workflow-invocation.ps1 -Root .` | `PASS\|26 rows (5 user-only, 21 model-invocable)` |
| Token budgets (Bash) | `bash scripts/measure-tokens.sh --strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Token budgets (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Full workflow set (Bash) | `bash scripts/measure-tokens.sh` | 136,866 tok |
| Core-six (Bash) | `bash scripts/measure-per-task-tokens.sh` | 38,246 tok; `pk:fix` 11,722/10,779, `pk:plan` 21,483/20,540, `pk:ship` 19,271/18,328 |
| Turbo bounds (Bash) | `bash scripts/measure-turbo-overhead.sh --strict` | `pk:ship` 21,904–38,792 tok, 1.14x–2.01x, PASS |
| Changelog entry | `bash scripts/check-changelog-entry.sh --base origin/main --head HEAD` | `CHANGELOG_GATE\|PASS` |
| AI attribution | `git log --format=%B origin/main..HEAD \| bash scripts/check-ai-attribution.sh --root . --stdin` | `AI_ATTRIBUTION\|SKIP\|host-default\|./PROMPTKIT.md` |
| Shell lint | `shellcheck -S warning` over the changed shell files | no new findings; the same 10 pre-existing warnings (1 `SC2155`, 9 `SC2337`) are present on `origin/main` |
| PowerShell lint | `Invoke-ScriptAnalyzer` with `PSScriptAnalyzerSettings.psd1` | 0 findings |
| Whitespace | `git diff origin/main...HEAD --check` | exit 0 |
- **CI Evidence**: `Pull request #889 was opened from `fix/880-882-multi-host-stamp-sync`. Its earlier head 9ee40e0 passed CI run 47647276900 12/12; the table above records pre-push local gate results on the reviewed working tree. Post-merge reconciliation: final PR #889 head ee9e4d2 passed CI run #1529 (47657432721) 12/12, and post-merge main push CI run #1530 (47659608497) on 37bd04f passed.`
- **Review Evidence**: `The first owner review identified four fixes: empty `Engine: v1.2.3 ()` SHAs matched as valid; a symlinked `GEMINI.md` could satisfy the intentional-split path; rounded core-six text still said 37.8k; and `workflows/test.md` Step 6 repeated `2.`. All four were fixed in both shells and the docs with N29/N30. The PR #889 review then identified three host-audit defects: an out-of-block `Engine:` line hijacked the version/host stanza; a current `.cursorrules` masked a stale `.cursor/rules/promptkit.mdc`; and `--fix` appended a second block to `AGENTS.md` despite an unqualified `GEMINI.md` split. All three are fixed in both shells, with N31-N35 and the sync/spec contract updated. Post-merge reconciliation: owner approved and merged PR #889 at 37bd04f (2026-12-06 14:13 UTC).`
- **Commit Evidence**: `f28302d` (multi-host stamp audit, split support, duplicate rejection, fixtures, and documentation), `86347b2` (behavioral healthy-fixture engine stamp), `8d49322` (benchmark restatement at 136,811 tok and 38,192 core-six), `fe14c3b` (initial record), `d0d9836` (review fixes and N29/N30), `9023743` (record update), `be69eb6` (benchmark anchor restatement), `9ee40e0` (final record), `f317cf1` (in-block stamp scoping, dual Cursor audit, --fix refusal, and N31-N35), `8e8a6e8` (benchmark restatement at 136,866 tok and anchor f317cf1), `6247e71` (review-fix record update), `07f87fc` (core-six correction to 38,246 tok), and `ee9e4d2` (final PR #889 Task Record commit); merged to `main` at `37bd04f` (2026-12-06 14:13 UTC).
- **Pull Request Evidence**: `https://github.com/lowqualityloey/promptkit-os/pull/889 (`fix/880-882-multi-host-stamp-sync`, `Refs #880`, `Refs #882`, final head `ee9e4d2`) — merged to `main` via merge commit `37bd04f` (2026-12-06T14:13:57Z); issues `#880` (2026-12-06T14:15:49Z) and `#882` (2026-12-06T14:15:52Z) closed.`
- **Release Evidence**: `N/A — pending v2.11.0 release evaluation (PR #889 merged to main at 37bd04f; not yet tagged or published).`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `17 files across thirteen commits: the two doctor twins, the two doctor fixture suites, the two behavioral suites, four workflow/specification surfaces, `docs/HOST-CONFORMANCE.md`, `CHANGELOG.md`, the benchmark restatement, `README.md`, `FAQ.md`, and this record. The PR #889 review pass changed the two doctor twins, both doctor fixture suites, `workflows/sync.md`, `docs/specs/issue-547-pk-doctor.md`, `CHANGELOG.md`, `docs/BENCHMARKS.md`, and this record without adding files.`
- **Completion Decision and Timestamp**: `Pre-merge: awaiting_review; DeepSeek Harness agent (lead); 2026-12-06 12:55 UTC. Post-merge completion: completed; PR #889 merged to main at 37bd04f (2026-12-06T14:13:57Z), final PR CI run #1529 (47657432721) passed 12/12, main push CI run #1530 (47659608497) passed, and issues #880 (2026-12-06T14:15:49Z) and #882 (2026-12-06T14:15:52Z) closed.`
- **Completion Exception**: `None.`
