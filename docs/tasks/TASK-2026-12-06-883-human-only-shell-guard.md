# Task Record: Issue #883 — Enforce human-only remote release actions at the command boundary

<a id="TASK-2026-12-06-883-human-only-shell-guard"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-06-883-human-only-shell-guard`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/883`; `docs/ENFORCEMENT.md` §5e; `workflows/ship.md` Human-Only Remote Action Boundary
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch fix/883-human-only-shell-guard, rebased onto origin/main ae64129 (the merge of PR #887 / #885) for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, commits, branch push, pull-request creation, and CI observation, all explicitly authorized on 2026-12-06. Merge, tag, release, and issue closure remain unauthorized without explicit human confirmation. The first host adapter is limited to Claude Code by explicit owner decision.`
- **Created**: `2026-12-06 04:56 UTC`

## Boundaries
- **Objective**: `Make the existing human-only tag, release-push, publication, deploy, rollback, and production-migration rule executable at the Claude Code shell boundary through one opt-in, reversible, fail-closed PreToolUse guard, while keeping every other host advisory, leaving direct human execution untouched, and documenting the three-layer boundary without claiming unbypassable enforcement.`
- **In Scope**:
  - `scripts/check-human-only-shell-guard.mjs`
  - `scripts/check-human-only-shell-guard.sh`
  - `scripts/check-human-only-shell-guard.ps1`
  - `scripts/install-human-only-shell-guard.mjs`
  - `scripts/install-human-only-shell-guard.sh`
  - `scripts/install-human-only-shell-guard.ps1`
  - `scripts/tests/run-human-only-shell-guard-tests.sh`
  - `scripts/tests/run-human-only-shell-guard-tests.ps1`
  - `.github/workflows/ci.yml`
  - `docs/ENFORCEMENT.md`
  - `workflows/ship.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-06-883-human-only-shell-guard.md`
- **Explicit Non-Goals**:
  - `No change to who may authorize a release, no second approval system, and no new approval artifact for a human who runs the same command directly.`
  - `No raw-shell sandbox claim. The guard is a best-effort command classifier on one host, not an operating-system boundary; Write/Edit and other tools are not intercepted.`
  - `No unbypassable GitHub ruleset or Environment claim. An agent that shares the human owner's credentials can still call the API outside this guard.`
  - `No model-controllable human-vs-agent environment variable. Human direct execution is distinguished by the host invoking the guard only for agent tool calls, not by a value the model can set.`
  - `No auto-install through init.sh, init.ps1, package/bin/promptkit-os.js, or scripts/setup-assert-files.txt: the adapter is strictly opt-in (I3).`
  - `No change to any workflow body, ladder tier, host Live Runtime Fidelity tier, or the 11/3/0 tier distribution.`
  - `No weakening of any fixture rubric or gate to reach a green result.`
  - `No merge, tag, release, or issue closure; no AI attribution in commits.`
- **Dependencies**: `Issue #857 invocation gating supplies the single-implementation-plus-thin-forwarder pattern this guard follows and remains complementary: it narrows skill auto-selection, not raw shell. Issue #856 supplies the managed-block idempotency and fail-closed refusal shape. T1 invariant I3 governs default-install isolation.`
- **Risk**: `A host hook can be bypassed by another tool, by editing the hook settings, or by a host that does not implement PreToolUse; the parser is best-effort and can be evaded by sufficiently unusual command construction. The design therefore does not claim a sandbox, labels every host without a shipped adapter advisory, and places the host gate inside a three-layer boundary whose second and third layers do not depend on the hook.`
- **Verification Condition**: `Both fixture suites pass in both shells, the guard blocks every listed agent command shape, including workflow-dispatch writes and non-semver or ambiguous local-tag pushes, and permits read-only inspection plus direct human execution, the installer lifecycle is byte-identical on re-run and refuses invalid state with exit 2, the default installers contain no reference to the guard, the documentation records the host capability matrix and non-claims, and every repository gate in the gate table exits 0.`

## Acceptance Criteria
- [x] **AC-1**: One opt-in Claude Code PreToolUse Bash adapter with `--install`, `--check`, and `--remove`, byte-identical on re-run, fail-closed with exit 2 on invalid or unreadable state, and absent from every default install path.
  - **Result**: Complete
  - **Evidence**: `scripts/install-human-only-shell-guard.mjs` manages one canonical hook in `.claude/settings.json` and preserves unrelated settings. It reports `INSTALLED`/`UPDATED`/`UNCHANGED`, `CURRENT` versus `ABSENT`/`DRIFT`, and `REMOVED`/`ABSENT`; it refuses a missing root, an absolute or traversal path, a symlink, invalid JSON, a wrong top-level shape, duplicate entries, and a hand-edited managed hook. Fixtures assert a byte-identical second install, semantic restore on remove, and no reference to either guard script in `init.sh`, `init.ps1`, `package/package.json`, or `package/bin/promptkit-os.js`.
- [x] **AC-2**: Agent-issued tag creation, release-ref push, `gh release` publication, and configured deploy/rollback/production-migration commands fail closed, while read-only inspection and direct human execution pass.
  - **Result**: Complete
  - **Evidence**: The checker blocks `git tag` write forms (including deletion, force, annotation, signing, and message forms), release or tag pushes (`--tags`, `--follow-tags`, `--mirror`, `--delete`, `refs/tags`, and tag-like version refs), `git update-ref refs/tags`, `gh release create/edit/delete/upload/delete-asset`, release-writing `gh api` calls, and configured deploy/rollback/migration prefixes. It allows `git tag --list`, `gh release view/list/download/verify`, GET release/tag reads, and ordinary branch pushes. Every remote ref deletion (`--delete`/`-d`) is blocked conservatively, including ordinary branch deletions, so a human or trusted CI identity must perform the deletion. Wrapper fixtures cover `sudo`, `env`, `command`, `exec`, `timeout`, `bash/sh/zsh/dash/ksh -c`, `pwsh -Command`, `cmd /c`, `eval`, substitutions, and leading assignments. A direct human-context tag in a fixture succeeds and the same agent-shaped command is blocked. The same surface blocks `gh workflow run|enable|disable` and `gh api` Actions workflow-dispatch writes, and resolves ordinary pushed ref names against local tags so non-semver or ambiguous tags are blocked across split `src:dst` sides and `:ref` deletions; local ref inspection is read-only and fails closed inside a repository.
- [x] **AC-3**: Every block names the human-only rule, the exact blocked command, and the required human action, and configured policy failures are explicit.
  - **Result**: Complete
  - **Evidence**: Blocked output carries `PROMPTKIT HUMAN-ONLY ACTION BLOCKED`, the rule anchor `protocols/code-quality-gate.md` (Action Authority Model) and `workflows/ship.md` (Execution-Control Release Evidence Gate), the command, and the required human action, plus `human-only-shell-guard|BLOCK|...` on stdout and exit 2. Fixtures cover missing, invalid, non-array, empty, and non-string policy entries; unknown keys; a configured explicit policy path; token-boundary prefix matching; a non-matching read-only command, and workflow-write blocks that name the human dispatch, enable, or disable action.
- [x] **AC-4**: Documentation records the host capability matrix, the three-layer boundary, and the non-claims without overstating enforcement.
  - **Result**: Complete
  - **Evidence**: `docs/ENFORCEMENT.md` §5e is titled `The human-only shell guard (Claude Code pilot)` and records the installer command/status table, blocked and allowed surface, parser limits, a matrix where only Claude Code ships an adapter and every other host is advisory, the three layers (host gate where supported; explicit human authorization with no spoofable environment variable; trusted release identity whose credentials the agent lacks, with the shared-credential caveat), and what the guard does not claim. `workflows/ship.md` adds the Human-Only Remote Action Boundary and states that the guard executes and authorizes nothing. `CHANGELOG.md` and `docs/BENCHMARKS.md` are restated consistently.
- [x] **AC-5**: Both fixture suites are wired into CI on both operating systems, the repository contract is recorded, and all gates pass.
  - **Result**: Complete
  - **Evidence**: `.github/workflows/ci.yml` runs the Bash guard harness after the Linux invocation-adapter step and the PowerShell guard harness after the Windows invocation-adapter step. The Bash suite reports 368 assertions and the native PowerShell suite reports 346 assertions, 0 failed; the Windows CI job runs the same harness and the repository gates in the table below pass. `docs/BENCHMARKS.md` anchors at `22f12d1` with the full workflow set at 136,098 tok (135,097 from #885 plus 1,001 from #883), `pk:ship` at 19,271/18,328 tok, and directives unchanged. PR #888's prior head `e50ebe3` passed all 12 CI jobs in run 47627682515; this review-fix head awaits its next run.

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `One batch: shared checker and forwarders, opt-in installer, both fixture suites, CI wiring, then documentation and benchmark restatement.`
- **Soft Checkpoint**: `After the Bash and PowerShell fixture suites both pass.`
- **Hard Checkpoint**: `Before the documentation and benchmark commits, so the recorded host matrix matches the shipped artifacts.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture stops the work rather than being relaxed.`
- **Stop Conditions**: `A gate that cannot pass without weakening a rubric; any request to merge, tag, release, or close an issue.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-06 04:56 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `None — PR #888 merged to main (b4f47c0) and issue #883 closed; eligible for v2.11.0 release evaluation.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-06 04:56 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-06 05:00 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-06 05:30 UTC` | `DeepSeek Harness agent (lead)` | `All five acceptance criteria satisfied; review fixes applied; gate table green` | `pre-rebase series rebased as 5264848, 11ddc51, b23a8e1, d48e91a, 6ee0da9, 55daa9e, 4c4a398, 6839b9a` |
| `awaiting_review` | `in_progress` | `2026-12-06 08:00 UTC` | `DeepSeek Harness agent (lead)` | `Rebase onto merged main and reconcile #885/#883 changelog and benchmark totals` | `ae64129` |
| `in_progress` | `awaiting_review` | `2026-12-06 08:10 UTC` | `DeepSeek Harness agent (lead)` | `Rebase conflicts confined to CHANGELOG.md and docs/BENCHMARKS.md; combined full set 136,031 tok; gates green` | `77b86f0` |
| `awaiting_review` | `in_progress` | `2026-12-06 09:00 UTC` | `DeepSeek Harness agent (lead)` | `Owner review requested workflow-dispatch, local-tag resolution, and Node-absent hook fixes` | `PR #888 review` |
| `in_progress` | `awaiting_review` | `2026-12-06 09:15 UTC` | `DeepSeek Harness agent (lead)` | `Review fixes implemented; both fixture suites and repository gates green; benchmarks restated at 136,098 tok` | `22f12d1, ebf80dc` |
| `awaiting_review` | `completed` | `2026-12-06 10:05 UTC` | `lowqualityloey (human owner)` | `PR #888 merged to main (b4f47c0) after 12/12 CI green at 0c0f5a9; issue #883 closed` | `PR #888 (b4f47c0), CI run #1524 (47634382921), main run #1525 (47636528592), issue #883` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-human-only-shell-guard.mjs`
  - `scripts/check-human-only-shell-guard.sh`
  - `scripts/check-human-only-shell-guard.ps1`
  - `scripts/install-human-only-shell-guard.mjs`
  - `scripts/install-human-only-shell-guard.sh`
  - `scripts/install-human-only-shell-guard.ps1`
  - `scripts/tests/run-human-only-shell-guard-tests.sh`
  - `scripts/tests/run-human-only-shell-guard-tests.ps1`
  - `.github/workflows/ci.yml`
  - `docs/ENFORCEMENT.md`
  - `workflows/ship.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-06-883-human-only-shell-guard.md`
- **Scope Change Records**: `Owner Decision 1 (2026-12-06) limited the first shipped adapter to Claude Code and required every other host to remain advisory. On 2026-12-06 the owner authorized branch push, PR creation, and CI observation while withholding merge, tag, release, and issue closure. The owner then requested three targeted review fixes on PR #888 (workflow-dispatch writes, local-tag resolution, and the Node-absent hook), with push and CI observation authorized again. No other scope change.`
- **Checkpoint Records**: `Soft checkpoint after both fixture suites passed. Hard checkpoint before documentation: the host matrix was reconciled against the shipped adapter before staging. Rebase checkpoint: conflicts were confined to CHANGELOG.md and docs/BENCHMARKS.md; the combined full set measured 136,031 tok. Review-fix checkpoint: both fixture suites passed at 368 Bash and 346 PowerShell assertions; the benchmark restatement measured 136,098 tok and kept both strict directive gates green.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local Bash and PowerShell 7 gates passed on 0c0f5a9 (guard fixtures 368 Bash / 346 PowerShell, behavioral contract 1205/0 both shells, doctor 70/70 both shells, execution-control, references, tokens BALANCED=2383 LITE=1440, changelog, lint), and PR #888 run #1524 (47634382921) passed 12/12. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Guard fixtures (Bash) | `bash scripts/tests/run-human-only-shell-guard-tests.sh` | `HUMAN_ONLY_SHELL_GUARD_TESTS|PASS|368 passed` |
| Guard fixtures (PowerShell, native) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-human-only-shell-guard-tests.ps1` | `HUMAN_ONLY_SHELL_GUARD_TESTS_PS|PASS|346 passed, 0 failed` |
| Behavioral contract (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1205 | Failed: 0` |
| Behavioral contract (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1205 | Failed: 0` |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 70 | Failed: 0 | Skipped: 0` |
| Doctor fixtures (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 70 | Failed: 0 | Skipped: 0` |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict` | `VALID|RECORDS=108|ROOT=.` |
| Execution control (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-execution-control.ps1 -Root . -Strict` | `VALID|RECORDS=108|ROOT=.` |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| Reference validation (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | exit 0, all references valid |
| Invocation manifest (Bash) | `bash scripts/validate-workflow-invocation.sh --root .` | `PASS|26 rows (5 user-only, 21 model-invocable)` |
| Invocation manifest (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-workflow-invocation.ps1 -Root .` | `PASS|26 rows (5 user-only, 21 model-invocable)` |
| Token budgets (Bash) | `bash scripts/measure-tokens.sh --strict` | `BALANCED|2383|2425|PASS`, `LITE|1440|1450|PASS` |
| Token budgets (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict` | `BALANCED|2383|2425|PASS`, `LITE|1440|1450|PASS` |
| Full workflow set (Bash) | `bash scripts/measure-tokens.sh` and `bash scripts/measure-per-task-tokens.sh` | `~136098 tokens`; `pk:ship` 19,271/18,328 tok |
| Turbo bounds (Bash) | `bash scripts/measure-turbo-overhead.sh` | `pk:ship` 21,904–38,792 tok, 1.14x–2.01x |
| Changelog entry | `bash scripts/check-changelog-entry.sh --base origin/main --head HEAD` | `CHANGELOG_GATE|PASS|behavior-surface changes carry a CHANGELOG.md entry` |
| AI attribution | `git log --format=%B origin/main..HEAD \| bash scripts/check-ai-attribution.sh --root . --stdin` | `AI_ATTRIBUTION\|SKIP\|host-default\|./PROMPTKIT.md` |
| Shell lint | `shellcheck -S warning` over the changed Bash forwarders and harness | no findings |
| PowerShell lint | `Invoke-ScriptAnalyzer` over the changed PowerShell files with `PSScriptAnalyzerSettings.psd1` | 0 findings |
| Default-install isolation (I3) | `rg -n 'human-only-shell-guard' init.sh init.ps1 package/package.json package/bin/promptkit-os.js` | no match beyond none; fixtures assert the same |
| Whitespace | `git diff --check` | exit 0 |
- **CI Evidence**: `Both fixture harnesses are wired into `.github/workflows/ci.yml` (Linux Bash after the invocation-adapter step; Windows PowerShell after the Windows invocation-adapter step). The workflow parses as valid YAML. PR #888's prior head `e50ebe3` passed all 12 jobs in run 47627682515 (including Windows Syntax, Gates & Init Safety at 15m32s). Post-merge reconciliation: final PR #888 head 0c0f5a9 passed CI run #1524 (47634382921) 12/12, and post-merge main push CI run #1525 (47636528592) on b4f47c0 passed.`
- **Review Evidence**: `Owner review on PR #888 raised three findings: block `gh workflow` writes and Actions workflow-dispatch API writes, resolve non-semver local tags on push refspecs instead of trusting only `v*` shapes, and fail closed when the installed hook cannot find Node.js. All three are fixed in `22f12d1`, covered by both fixture suites, and documented in `docs/ENFORCEMENT.md`, `workflows/ship.md`, and `CHANGELOG.md`. No finding was waived. Post-merge reconciliation: owner approved and merged PR #888 at b4f47c0 (2026-12-06 10:05 UTC).`
- **Commit Evidence**: `5264848` (guard implementation, installer, fixtures, CI, and documentation), `11ddc51` (benchmark restatement at the rebased guard commit), `b23a8e1` (platform-neutral absolute-settings fixture), `d48e91a` (initial record), `6ee0da9` (final evidence), `55daa9e` (split-refspec and option-prefixed parser fixes plus regressions), `4c4a398` (conservative deletion documentation), `6839b9a` (benchmark restatement for the combined 136,031-token total), `77b86f0` (final local evidence), `e50ebe3` (PR #888 record update), `22f12d1` (workflow-dispatch, local-tag, and no-node hook review fixes), `ebf80dc` (benchmark restatement at 136,098 tok), `c224022` (trailing blank-line trim in the PowerShell fixture), and `0c0f5a9` (final PR #888 Task Record commit); merged to `main` at `b4f47c0` (2026-12-06 10:05 UTC).
- **Pull Request Evidence**: `PR #888 (https://github.com/lowqualityloey/promptkit-os/pull/888, `Refs #883`, final head `0c0f5a9`) — merged to `main` via merge commit `b4f47c0` (2026-12-06T10:05:08Z); issue `#883` closed at `2026-12-06T10:07:45Z`. Zero AI attribution.`
- **Release Evidence**: `N/A — pending v2.11.0 release evaluation (PR #888 merged to main at b4f47c0; not yet tagged or published).`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `14 files across fifteen commits: one shared checker and two forwarders, one installer and two forwarders, two fixture suites, one CI workflow, three documentation surfaces, the benchmark restatement, and this record.`
- **Completion Decision and Timestamp**: `Pre-merge: awaiting_review; DeepSeek Harness agent (lead); 2026-12-06 09:30 UTC. Post-merge completion: completed; PR #888 merged to main at b4f47c0 (2026-12-06T10:05:08Z), final PR CI run #1524 (47634382921) passed 12/12, main push CI run #1525 (47636528592) passed, and issue #883 closed (2026-12-06T10:07:45Z).`
- **Completion Exception**: `None.`
