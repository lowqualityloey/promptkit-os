# Task Record: Issues #848–#849 — v2.9.1 hardening and documentation consistency

<a id="TASK-2026-12-02-issue-848-849-v291-hardening-and-docs"></a>

## Identity

- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-02-issue-848-849-v291-hardening-and-docs`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/848 and https://github.com/lowqualityloey/promptkit-os/issues/849`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout (worktree dsh-18e71c1d-9d21) on branch fix/848-849-v291-hardening-and-docs for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, release, and issue closure are not authorized without explicit human confirmation.`
- **Created**: `2026-12-02 00:55 UTC`

## Boundaries

- **Objective**: `Ship issues #848 and #849 as one independently shippable branch: harden the doctor symlink contract, the eval write-detection contract, the worktree seed allowlist, the installer remediation text, and the CI lint/contract-parity gates, then make the benchmarks, README, host-conformance, architecture, workflow, and adoption-guide documentation match the measured and mechanically declared behaviour.`
- **In Scope**:
  - `.github/workflows/ci.yml`
  - `CHANGELOG.md`
  - `README.md`
  - `benchmarks/run-ab-benchmark.sh`
  - `docs/ADOPTION-GUIDE.md`
  - `docs/ARCHITECTURE.md`
  - `docs/BENCHMARKS.md`
  - `docs/HOST-CONFORMANCE.md`
  - `package/bin/promptkit-os.js`
  - `package/test/smoke.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/check-doctor.sh`
  - `scripts/check-release-validation-output.ps1`
  - `scripts/install-attribution-hook.sh`
  - `scripts/install-benchmark-task-card-hook.sh`
  - `scripts/isolate-worktree.ps1`
  - `scripts/isolate-worktree.sh`
  - `scripts/measure-tokenizer-delta.sh`
  - `scripts/run-behavioral-eval.ps1`
  - `scripts/run-behavioral-eval.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-worktree-isolation-tests.ps1`
  - `scripts/tests/run-worktree-isolation-tests.sh`
  - `scripts/validate-lsp-evidence.ps1`
  - `templates/agent-directive-template.md`
  - `workflows/checkpoint.md`
  - `workflows/commit.md`
  - `PSScriptAnalyzerSettings.psd1`
  - `scripts/lint-powershell.ps1`
  - `docs/tasks/TASK-2026-12-02-issue-848-849-v291-hardening-and-docs.md`
- **Explicit Non-Goals**:
  - `Do not perform any #850 live re-capture, conformance re-score, or host rerun on this branch; Phase 2 is stacked separately.`
  - `Do not weaken, delete, or skip an existing contract assertion to reach a green suite.`
  - `Do not elevate the PSScriptAnalyzer envelope beyond the rules the current tree clears; the deferred baseline stays documented in PSScriptAnalyzerSettings.psd1.`
  - `Do not modify this repository's own GitHub ruleset or call the GitHub API against it.`
  - `Do not push, tag, open a pull request, or add AI attribution trailers.`
- **Dependencies**: `origin/main 67d83e2 (merge of #847) provides the v2.9.0 baseline; `bash scripts/check-synthetic-base.sh` confirms the synthetic-base carrier and exits 0. No other dependency.`
- **Risk**: `Medium — the doctor, eval, and worktree changes must stay behaviourally identical across Bash and PowerShell twins, the CI lint gate must remain fail-closed without a 999-finding cleanup, and the documentation edits move contract-asserted literals (128,075 tok, eleven host configurations, borderless CommonMark) that both contract suites police.`
- **Verification Condition**: `All Phase 1 gates exit 0 at the implementation commit: shellcheck, measure-tokens (Bash strict and PowerShell strict), measure-tokenizer-delta, measure-per-task-tokens, measure-ceremony-overhead, measure-turbo-overhead, validate-references (both twins, strict), check-math-labels (both twins), run-doctor-tests (both twins), run-behavioral-eval --self-test (both twins), run-worktree-isolation-tests (both twins), run-courier-integrity-pin-fixtures, run-behavioral-contract-tests (both twins), validate-execution-control --strict --authorization-baseline origin/main, and check-changelog-entry.`

## Acceptance Criteria

- [x] **AC-1** (#848 AC-1): `Doctor twins report INCOMPLETE(host path unsafe) for symlinked host files, dangling symlinks, symlinked parent directories, and out-of-root canonical paths, write nothing under `--fix`, and consult `engine_directive_usable` before any write.`
  - **Result**: `pass`
  - **Evidence**: ``scripts/tests/run-doctor-tests.sh` 68/68 and `/usr/bin/pwsh scripts/tests/run-doctor-tests.ps1` 68/68, including H1–H5.`
- [x] **AC-2** (#848 AC-2): ``token_writes_file` matches `>&` before `>` so `2>&1`, `1>&2`, `>&2`, and `>&-` are non-writes, with `--self-test` controls and a descriptor-duplication control wave in both twins.`
  - **Result**: `pass`
  - **Evidence**: ``bash scripts/run-behavioral-eval.sh --self-test` 130/130 and `/usr/bin/pwsh scripts/run-behavioral-eval.ps1 -SelfTest` 130/130.`
- [x] **AC-3** (#848 AC-3): ``isolate-worktree` seeds the full 14-path installer host allowlist and never mutates `.gitignore` during `list` or `seed`.`
  - **Result**: `pass`
  - **Evidence**: `Worktree isolation Tests 1–12 pass in both twins (`PATH=/usr/bin:$PATH` for the PowerShell twin).`
- [x] **AC-4** (#848 AC-4): ``assertInstallTargetIsClean` recommends `npx promptkit-os@latest --update` and the courier integrity fixtures assert it.`
  - **Result**: `pass`
  - **Evidence**: ``bash scripts/tests/run-courier-integrity-pin-fixtures.sh` 27/27 PASS.`
- [x] **AC-5** (#848 AC-5): `CI runs `shellcheck -S warning` over tracked non-test shell scripts plus `scripts/pk` with fail-closed discovery and documented targeted disables, runs a pinned PSScriptAnalyzer envelope on windows-code-d, and the contract twins reach equal assertion counts.`
  - **Result**: `pass`
  - **Evidence**: ``.github/workflows/ci.yml` shellcheck step (47 scripts, 0 findings) and PSScriptAnalyzer 1.23.0 step (0 findings across 76 tracked scripts); both contract twins report Passed 1034 | Failed 0.`
- [x] **AC-6** (#848 AC-6): `Every affected suite, token gate, and the CHANGELOG gate exits 0 on the branch.`
  - **Result**: `pass`
  - **Evidence**: `All 26 gates exited 0 at 250fb25 (table above); `bash scripts/check-changelog-entry.sh` reports `CHANGELOG_GATE|PASS` for the committed range.`
- [x] **AC-7** (#849 AC-1): `Every §9 row in `docs/BENCHMARKS.md` matches the strict tokenizer measurer, the pre-#788 headroom figures are labelled historical, and the `ship.md` count is live.`
  - **Result**: `pass`
  - **Evidence**: ``fix.md 3,751 | 3,205 | 3,194 | 0.854` and `ship.md 6,730 | 5,353 | 5,362 | 0.795`; banner restates 128,075 full-set / 36,080 core-six.`
- [x] **AC-8** (#849 AC-2): `README states 31 templates, ten named installer targets plus the universal fallback, eleven conformance rows, and the three-bullet compact status preview.`
  - **Result**: `pass`
  - **Evidence**: `README host section, template tree line, and chat preview.`
- [x] **AC-9** (#849 AC-3): `The HOST-CONFORMANCE halt-callout row matches `scripts/tests/eval-scenarios/halt-callout.md` and the ten-versus-eleven counts are reconciled.`
  - **Result**: `pass`
  - **Evidence**: `§2 halt-callout row lists the scenario's actual contains/not-contains checks; line 5 explains ten named targets plus the `AGENTS.md` fallback.`
- [x] **AC-10** (#849 AC-4): `ARCHITECTURE, the directive template, and the commit/checkpoint workflows use the borderless card default with `gfm` as opt-in, and both contract twins assert the same invariants.`
  - **Result**: `pass`
  - **Evidence**: `Directive remains 2,409 Balanced / 1,431 Lite under `measure-tokens.sh --strict`; contract suite green in both twins.`
- [x] **AC-11** (#849 AC-5): ``docs/ADOPTION-GUIDE.md` documents solo versus team GitHub rulesets and defense in depth without changing this repository's ruleset.`
  - **Result**: `pass`
  - **Evidence**: `New `## Solo vs. Team: GitHub Rulesets & Defense-in-Depth` section; no `gh api` call against the repository ruleset.`
- [x] **AC-12** (#849 AC-6): `Consolidated `## [Unreleased]` entries are committed with the implementation, followed by a docs-only commit restating the BENCHMARKS anchor to the implementation SHA.`
  - **Result**: `pass`
  - **Evidence**: `Implementation commit 250fb25; this docs-only follow-up commit carries the anchor restatement and completion evidence.`

## Execution Policy

- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Soft Checkpoint**: `Around 60 minutes of active work; this branch runs one continuous L2 pass under a single human authorization.`
- **Hard Checkpoint**: `At or before 90 minutes of active work; commit and hand off rather than continue uncommitted.`
- **Event-Driven Checkpoints**: `Milestone, scope expansion, handoff, or compaction`
- **Stop Conditions**: `Missing approval, failed verification, blocker, or explicit stop`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations, not enforced stops.`

## State and Ownership

- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-02 00:56 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Stop at the documented boundary and await explicit human sign-off for push, pull request, release, or issue closure.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-02 00:55 UTC` | `DeepSeek Harness agent (lead)` | `Created from the batched human authorization for #848 and #849` | `N/A` |
| `planned` | `in_progress` | `2026-12-02 00:56 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started on fix/848-849-v291-hardening-and-docs` | `67d83e2` |
| `in_progress` | `awaiting_review` | `2026-12-02 01:42 UTC` | `DeepSeek Harness agent (lead)` | `All scoped edits and local verification complete; awaiting commit and human review` | `worktree` |
| `awaiting_review` | `completed` | `2026-12-02 01:57 UTC` | `DeepSeek Harness agent (lead)` | `Implementation and docs-only follow-up committed; the full Phase 1 gate table exited 0` | `250fb25` |

## Verification Evidence

All gates ran at implementation commit `250fb25` with `/usr/bin/pwsh` (the `pwsh` on `PATH` is a broken shim).

| Gate | Command | Result |
| --- | --- | --- |
| G01 | `shellcheck -S warning` over 47 tracked non-test scripts + `scripts/pk` | exit 0, no findings |
| G02 | `bash scripts/measure-tokens.sh --strict` | exit 0, `BALANCED|2409|2425|PASS`, `LITE|1431|1450|PASS` |
| G03 | `/usr/bin/pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict` | exit 0, Balanced ≤ 2,425, Lite ≤ 1,450 |
| G04 | `bash scripts/measure-tokenizer-delta.sh --strict` | exit 0, cl100k 2,424 / o200k 2,413 Balanced, 1,475 / 1,474 Lite |
| G05 | `/usr/bin/pwsh -NoProfile -File scripts/measure-tokenizer-delta.ps1 -Strict` | exit 0, identical four PASS rows |
| G06 | `bash scripts/measure-per-task-tokens.sh --strict` | exit 0, six BASELINE rows PASS |
| G07 | `/usr/bin/pwsh -NoProfile -File scripts/measure-per-task-tokens.ps1` | exit 0 |
| G08 | `bash scripts/measure-ceremony-overhead.sh --strict` | exit 0, `CEREMONY_GATE|PASS` |
| G09 | `/usr/bin/pwsh -NoProfile -File scripts/measure-ceremony-overhead.ps1 -Strict` | exit 0, `CEREMONY_GATE|PASS` |
| G10 | `bash scripts/measure-turbo-overhead.sh --strict` | exit 0, `STRICT|plan|2.01|…|PASS`, `STRICT|ship|2.01|…|PASS` |
| G11 | `/usr/bin/pwsh -NoProfile -File scripts/measure-turbo-overhead.ps1` | exit 0 (twin has no `-Strict` switch), AC-3 invariant OK |
| G12 | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| G13 | `/usr/bin/pwsh -NoProfile -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | exit 0, ready |
| G14 | `bash scripts/check-math-labels.sh --root .` | exit 0, `MATH_LABEL_GATE|PASS` |
| G15 | `/usr/bin/pwsh -NoProfile -File scripts/check-math-labels.ps1 -Root .` | exit 0, 835 files, PASS |
| G16 | `bash scripts/tests/run-doctor-tests.sh` | exit 0, 68 passed / 0 failed, H1–H5 PASS |
| G17 | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | exit 0, 68 passed / 0 failed |
| G18 | `bash scripts/run-behavioral-eval.sh --self-test` | exit 0, 130 passed / 0 failed |
| G19 | `/usr/bin/pwsh -NoProfile -File scripts/run-behavioral-eval.ps1 -SelfTest` | exit 0, 130 passed / 0 failed |
| G20 | `bash scripts/tests/run-worktree-isolation-tests.sh` | exit 0, Tests 1–12 PASS |
| G21 | `PATH=/usr/bin:$PATH /usr/bin/pwsh … run-worktree-isolation-tests.ps1` | exit 0, Tests 1–12 PASS |
| G22 | `bash scripts/tests/run-courier-integrity-pin-fixtures.sh` | exit 0, 27/27 fixtures PASS |
| G23 | `bash scripts/tests/run-behavioral-contract-tests.sh` | exit 0, Passed 1,034 | Failed 0 |
| G24 | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | exit 0, Passed 1,034 | Failed 0 |
| G25 | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | exit 0, `VALID|AUTHORIZATION_EVIDENCE=COMPLETE`, `RECORDS=99` |
| G26 | `bash scripts/check-changelog-entry.sh` | exit 0, `CHANGELOG_GATE|PASS` |

## Evidence and Completion

- **Changed Files**:
  - `.github/workflows/ci.yml` - Adds the shellcheck lint step (47 tracked non-test scripts + `scripts/pk`, fail-closed discovery) and the PSScriptAnalyzer step on windows-code-d.
  - `CHANGELOG.md` - Consolidated `## [Unreleased]` entries for #848 and #849.
  - `README.md` - Ten named installer targets, 31 templates, three-bullet compact status preview, and the 11-row support-tier table.
  - `benchmarks/run-ab-benchmark.sh` - Rename the unused `record` read field and replace the `ls -t | grep -v` newest-file probe with a `-nt` glob loop (SC2010).
  - `docs/ADOPTION-GUIDE.md` - Add `## Solo vs. Team: GitHub Rulesets & Defense-in-Depth` without changing this repository's own ruleset.
  - `docs/ARCHITECTURE.md` - Remove the fenced monospace status-card contradiction and describe the three-bullet compact default.
  - `docs/BENCHMARKS.md` - Refresh §9 fix/ship rows, relabel the pre-#788 headroom figures, correct the ship.md count, and restate the full-set total.
  - `docs/HOST-CONFORMANCE.md` - Reconcile ten named targets with eleven conformance rows, rewrite the halt-callout row, and add the support-tier definitions and column.
  - `package/bin/promptkit-os.js` - `assertInstallTargetIsClean` recommends `npx promptkit-os@latest --update`.
  - `package/test/smoke.sh` - Assert the new `assertInstallTargetIsClean` remediation string.
  - `scripts/check-doctor.ps1` - Add symlink/dangling/out-of-root host-path detection, INCOMPLETE emits, and the engine gate before writes.
  - `scripts/check-doctor.sh` - Add `resolve_physical`/`host_path_has_symlink`/`host_path_resolves_in_root`, INCOMPLETE emits, and the engine gate before writes.
  - `scripts/check-release-validation-output.ps1` - Rewrite the null comparison as `$null -ne` for the PSScriptAnalyzer envelope.
  - `scripts/install-attribution-hook.sh` - Add a targeted `# shellcheck disable=SC2088` with rationale for the literal `~/` prefix match.
  - `scripts/install-benchmark-task-card-hook.sh` - Add a targeted `# shellcheck disable=SC2088` with rationale for the literal `~/` prefix match.
  - `scripts/isolate-worktree.ps1` - Seed the 14-path installer allowlist and confine `.gitignore` mutation to `create`.
  - `scripts/isolate-worktree.sh` - Seed the 14-path installer allowlist and confine `.gitignore` mutation to `create`.
  - `scripts/measure-tokenizer-delta.sh` - Fix the unused-field read names flagged by shellcheck.
  - `scripts/run-behavioral-eval.ps1` - Add `Test-InspectionControl` and the descriptor-duplication control wave.
  - `scripts/run-behavioral-eval.sh` - Match `>&` before `>` and add `inspection_control` plus the descriptor-duplication control wave.
  - `scripts/tests/run-behavioral-contract-tests.ps1` - Close the 13-assertion parity gap at 1,034 assertions and adopt `$null -ne` comparisons.
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - Update the courier fixture regex for the new remediation string.
  - `scripts/tests/run-doctor-tests.ps1` - Add H1–H5 host-path fixtures and move file hashing to SHA256.
  - `scripts/tests/run-doctor-tests.sh` - Add H1–H5 host-path fixtures.
  - `scripts/tests/run-worktree-isolation-tests.ps1` - Cover the 14-path seed allowlist and the confined `.gitignore` mutation.
  - `scripts/tests/run-worktree-isolation-tests.sh` - Cover the 14-path seed allowlist and the confined `.gitignore` mutation.
  - `scripts/validate-lsp-evidence.ps1` - Rewrite the null comparison as `$null -ne` for the PSScriptAnalyzer envelope.
  - `templates/agent-directive-template.md` - Replace the stale alert-based halt sentence with borderless CommonMark at identical byte cost.
  - `workflows/checkpoint.md` - Convert the legacy hard-break blockquote checkpoint card to the three-bullet compact default.
  - `workflows/commit.md` - Convert the close-out card and legacy blockquote default to the borderless card-style default.
  - `PSScriptAnalyzerSettings.psd1` - Define the enforced correctness/security envelope and record the deferred-rule baseline.
  - `scripts/lint-powershell.ps1` - Pinned-version, fail-closed PSScriptAnalyzer runner for tracked PowerShell scripts.
  - `docs/tasks/TASK-2026-12-02-issue-848-849-v291-hardening-and-docs.md` - Canonical Level 2 Lite Task Record for this branch.
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `All 26 Phase 1 gates exited 0 at implementation commit 250fb25 (G01–G26 in the table above): contract twins 1,034/0 in both languages, doctor 68/68 in both, eval self-test 130/130 in both, worktree Tests 1–12 in both, courier 27/27, measure-tokens strict 2,409/2,425 Balanced and 1,431/1,450 Lite, tokenizer strict four PASS rows, and per-task/ceremony/turbo strict gates PASS.`
- **CI Evidence**: `N/A before push. The two new CI steps were reproduced locally: shellcheck exited 0 across 47 tracked non-test scripts plus scripts/pk, and PSScriptAnalyzer 1.23.0 reported 0 findings across 76 tracked PowerShell scripts.`
- **Review Evidence**: `N/A; this branch stops at the local-commit boundary and awaits human review.`
- **Commit Evidence**: `Implementation commit 250fb25 carries the contract and documentation changes; this docs-only follow-up commit carries the BENCHMARKS anchor restatement and the completion of this record.`
- **Pull Request Evidence**: `N/A; push and pull request require explicit human authorization and were not performed.`
- **Release Evidence**: `N/A; no tag or release is authorized.`
- **Blocker and Resume Condition**: `None. The stop boundary was reached: push, pull request, release, and issue closure await explicit human authorization.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 through AC-6 for #848 pass; AC-1 through AC-6 for #849 pass, with AC-6 satisfied by 250fb25 plus this docs-only follow-up commit.`
- **Changed-File Summary**: `33 files spanning CI, the lint runner and its settings, doctor/eval/worktree/contract twins, installer remediation, the directive template, two workflows, README, CHANGELOG, four documentation surfaces, and this Task Record.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Completed by DeepSeek Harness agent (lead) at 2026-12-02 01:57 UTC after every Phase 1 gate exited 0 at 250fb25; human sign-off is still required before push, pull request, release, or issue closure.`
