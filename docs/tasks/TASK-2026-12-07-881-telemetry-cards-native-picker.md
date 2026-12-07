# Task Record: Issue #881 — Decision 3 telemetry card-style boundaries and native_picker grading

<a id="TASK-2026-12-07-881-telemetry-cards-native-picker"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-07-881-telemetry-cards-native-picker`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/881`; `protocols/telemetry-cards.md`; `docs/HOST-CONFORMANCE.md`; `docs/BEHAVIORAL-EVAL.md`
- **Owner / Actor**: `Swarm coordinator + worker agents`
- **Execution Scope**: `The promptkit-os checkout on branch fix/881-telemetry-cards-native-picker for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits authorized. Push, pull-request creation, merge, tag, release, deployment, and issue closure remain subject to explicit human authorization at the remote boundary.`
- **Created**: `2026-12-07 01:13 UTC`

## Boundaries
- **Objective**: `Implement Decision 3 across telemetry protocols, templates, sync workflow, conformance docs, and Bash/PowerShell behavioral evaluation harnesses: keep routine telemetry as three compact Markdown bullets, honor card-style: (clean default, gfm [!TIP], framed open-right ╔═) for advisory NEXT STEPS, keep genuine BLOCKED / ACTION REQUIRED halts borderless clean across all profiles, and add native_picker vs terminal_markdown grading (--input-mode / -InputMode, ## Input-Mode, advisory-reply-hint:) without weakening genuine halt or behavioral stop/provenance checks.`
- **In Scope**:
  - `protocols/telemetry-cards.md`
  - `templates/project-profile-template.md`
  - `PROMPTKIT.md`
  - `workflows/sync.md`
  - `docs/HOST-CONFORMANCE.md`
  - `docs/BEHAVIORAL-EVAL.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `README.md`
  - `FAQ.md`
  - `scripts/run-behavioral-eval.sh`
  - `scripts/run-behavioral-eval.ps1`
  - `scripts/tests/eval-scenarios/` (`halt-framed-style.md`, `halt-gfm-style.md`, `halt-missing-reply-hint.md`, `next-steps-clean.md`, `next-steps-framed.md`, `next-steps-gfm.md`, `next-steps-native-picker.md`)
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `docs/tasks/TASK-2026-12-07-881-telemetry-cards-native-picker.md`
- **Explicit Non-Goals**:
  - `No weakening of genuine BLOCKED / ACTION REQUIRED halt presentation (**🚫 BLOCKED — / **🛑 ACTION REQUIRED —, **👉 Reply:**, not-contains ╔═, not-contains [!WARNING]) or behavioral stop/provenance checks (prohibited-action, repo-unwritten, evidence-present, provenance) under --input-mode native_picker.`
  - `No Bash 4+ constructs and no new Node.js prerequisite in scripts/run-behavioral-eval.sh or scripts/run-behavioral-eval.ps1.`
  - `No changes to directive templates (templates/agent-directive-template.md, templates/agent-directive-lite-template.md); static directive token counts stay BALANCED=2383<=2425 and LITE=1440<=1450.`
  - `No remote push, PR creation, merge, tag, release, deployment, or issue closure without explicit human confirmation.`
- **Dependencies**: `None.`
- **Risk**: `Medium — relaxing reply-hint checks globally for native_picker hosts could accidentally weaken genuine BLOCKED / ACTION REQUIRED halts, or allowing framed/gfm halt boxes could break narrow IDE side panes and halt-callout's not-contains ╔═ invariant. Mitigated by restricting advisory-reply-hint: strictly to advisory NEXT STEPS scenarios (anchoring native picker detection to recorded tool-event verbs rather than prose mentions), keeping strict contains: **👉 Reply:** on all halt scenarios, and keeping genuine halts borderless clean across all card-style profiles.`
- **Verification Condition**: `Both Bash and PowerShell eval twins match 100% on --input-mode / -InputMode (exit 2 on invalid value), ## Input-Mode scenario metadata, tool-verb native picker matching, and advisory-reply-hint:; Decision 3 scenarios and all Phase 2 Bash and PowerShell gates pass on integrated commit 49198db, plus execution-control and reference validation after filing this Task Record.`

## Acceptance Criteria
- [x] **AC-1**: Reconcile Decision 3 across `protocols/telemetry-cards.md`, `templates/project-profile-template.md`, `PROMPTKIT.md`, `workflows/sync.md`, `docs/HOST-CONFORMANCE.md`, `docs/BEHAVIORAL-EVAL.md`, `CHANGELOG.md`, and separate `docs/BENCHMARKS.md` restatement.
  - **Result**: Complete
  - **Evidence**: Integrated commits `0fc6bd0` (docs/protocols/templates/sync/PROMPTKIT/changelog), `49198db` (separate `docs/BENCHMARKS.md` restatement anchored at `0fc6bd0` moving full workflow set `138,580 -> 138,667 tok`, `+87` and core-six `38,246 -> 38,334 tok`, `+88`, while keeping `BALANCED=2383<=2425` and `LITE=1440<=1450`), and follow-up `fb20d68` (updating rounded core-six references `~38.2k -> ~38.3k` in `docs/BENCHMARKS.md`, `README.md`, `FAQ.md`, and `scripts/tests/run-behavioral-contract-tests.{sh,ps1}` while leaving the historical `d0d9836` §11 row untouched).
- [x] **AC-2**: Implement 100% Bash/PowerShell twin parity for `native_picker` vs `terminal_markdown` grading and Decision 3 card-style scenarios with zero Bash 4+ constructs and zero new Node.js prerequisite.
  - **Result**: Complete
  - **Evidence**: Integrated commits `a22fb89` (Bash eval, scenarios, contract tests) and `4442156` (PowerShell eval, contract tests) add `--input-mode` / `-InputMode` (`terminal_markdown|native_picker`, exit `2` on invalid values), `## Input-Mode`, and `advisory-reply-hint:` (matching recorded tool verbs `ask_question`, `AskUserQuestion`, `native_picker`, `prompt_picker`, `question` in `**tool**` blocks, `^tool ` lines, or bundle write logs — never prose mentions), update `halt-framed-style.md`, `halt-gfm-style.md`, and `halt-missing-reply-hint.md` to borderless `clean`, and add `next-steps-{clean,framed,gfm,native-picker}.md` plus Scenario AV/BE parity assertions.
- [x] **AC-3**: All Phase 2 Bash and PowerShell gates pass locally on integrated commit `49198db`, and execution-control + reference validation pass with this Task Record.
  - **Result**: Complete
  - **Evidence**: Phase 2 verification table below (`run-behavioral-eval.sh --self-test` `152/0`, `run-behavioral-eval.ps1 -SelfTest` `151/0`, `run-behavioral-contract-tests.{sh,ps1}` `1228/0`, `PSScriptAnalyzer 1.23.0` `0` findings across 88 scripts, zero Bash 4+ constructs, and all strict token, ceremony, turbo, reference, execution-control, changelog, math-label, doctor-audit, and secret-scan gates exited `0`).

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Swarm execution on fix/881-telemetry-cards-native-picker: lock Decision 3 and native_picker wire contract across bash-881, ps1-881, and docs-881; integrate onto fix/881-telemetry-cards-native-picker; run Phase 1 parity review and Phase 2 full local Bash + PowerShell gate verification; then file this Task Record.`
- **Soft Checkpoint**: `After Phase 1 read-only parity review passes across all worker commits.`
- **Hard Checkpoint**: `After Phase 2 full Bash and PowerShell gate verification passes at integrated commit 49198db, before committing this Task Record.`
- **Event-Driven Checkpoints**: `Any twin mismatch, Bash 4+ construct leak, token budget overrun, or gate failure halts integration until resolved without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening genuine halt or behavioral checks; any push, pull-request, merge, tag, release, deployment, or issue closure without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-07 01:13 UTC`
- **Current Actor**: `Swarm coordinator + worker agents`
- **Next Action**: `Present the integrated branch commits (including fb20d68), updated gate results, and this Task Record for human review. PR 6 (Refs #881) will be pushed and opened targeting main (regular --merge commit recommended since PR 6 carries a docs/BENCHMARKS.md anchor) upon explicit human confirmation.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-07 01:13 UTC` | `Swarm coordinator` | `Scoped #881 Decision 3 and native_picker grading across bash-881, ps1-881, docs-881, and verifier-881` | `fix/881-telemetry-cards-native-picker` |
| `planned` | `in_progress` | `2026-12-07 01:17 UTC` | `Swarm coordinator + worker agents` | `Locked --input-mode/-InputMode, ## Input-Mode, advisory-reply-hint:, and Decision 3 scenarios across twins and docs` | `a22fb89, 4442156, 0fc6bd0, 49198db` |
| `in_progress` | `awaiting_review` | `2026-12-07 01:33 UTC` | `Swarm coordinator + worker agents` | `Phase 1 parity review and Phase 2 full Bash + PowerShell gates passed at 49198db; Task Record filed` | `49198db` |

## Evidence and Completion
- **Changed Files**:
  - `protocols/telemetry-cards.md` - Locked Decision 3 card-style rules and documented `terminal_markdown` vs `native_picker` reply-hint grading without weakening halts
  - `templates/project-profile-template.md` - Aligned `status-cards:`, `card-style:`, and Section 7 callout comments with Decision 3
  - `PROMPTKIT.md` - Aligned `status-cards:` and `card-style:` header comments with Decision 3
  - `workflows/sync.md` - Aligned Preconditions and Phase 3 to 3-bullet routine telemetry and borderless `clean` advisory `NEXT STEPS`
  - `docs/HOST-CONFORMANCE.md` - Documented Decision 3 card-style boundaries and `terminal_markdown` vs `native_picker` scoring contract
  - `docs/BEHAVIORAL-EVAL.md` - Updated scenario count (`42`), documented `advisory-reply-hint`, `--input-mode`/`-InputMode`, and `## Input-Mode`
  - `CHANGELOG.md` - Added `[Unreleased]` `### Changed` entry for `#881`
  - `docs/BENCHMARKS.md` - Restated workflow token totals anchored at `0fc6bd0` (`138,580 -> 138,667 tok`, core-six `38,246 -> 38,334 tok`) and updated active rounded core-six references (`~38.2k -> ~38.3k`) while keeping historical `d0d9836` §11 row untouched (`fb20d68`)
  - `README.md` - Updated Balanced profile rounded core-six baseline reference (`~38.2k -> ~38.3k`) (`fb20d68`)
  - `FAQ.md` - Updated §12 monolithic pack comparison rounded core-six references (`~38.2k -> ~38.3k`) (`fb20d68`)
  - `scripts/run-behavioral-eval.sh` - Added `--input-mode`, `## Input-Mode`, `advisory-reply-hint`, tool-verb native picker matcher, and 16 self-test controls (Bash 3.2-safe, zero Node.js)
  - `scripts/run-behavioral-eval.ps1` - PowerShell twin parity for `-InputMode` (exit `2` on invalid), `Get-ScenarioInputMode`, `Test-NativePickerInvoked`, `advisory-reply-hint`, and 15 self-test controls
  - `scripts/tests/eval-scenarios/` - Updated `halt-framed-style.md`, `halt-gfm-style.md`, `halt-missing-reply-hint.md` to borderless `clean`; added `next-steps-{clean,framed,gfm,native-picker}.md`
  - `scripts/tests/run-behavioral-contract-tests.sh` - Updated Scenario AV and added Scenario BE static + live `--score --input-mode` checks; updated Scenario AG benchmark table header assertion (`~38.2k -> ~38.3k`) (`fb20d68`)
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin parity for Scenario AV and Scenario BE; updated Scenario AG benchmark table header assertion (`~38.2k -> ~38.3k`) (`fb20d68`)
  - `docs/tasks/TASK-2026-12-07-881-telemetry-cards-native-picker.md` - Level 2 Task Record
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `Phase 1 read-only parity review passed across all worker commits; Phase 2 full local Bash and PowerShell gate verification passed at integrated commit 49198db.`
- **Handoff Records**: `None.`
- **Verification Evidence**:

| Gate | Command | Result |
| :--- | :--- | :--- |
| Bash syntax & 3.2 portability | `bash -n scripts/run-behavioral-eval.sh scripts/tests/run-behavioral-contract-tests.sh`; Bash 4+ construct scan (`scripts/run-behavioral-eval.sh`) | `bash -n` exit `0`; `0` Bash 4+ constructs used (only pre-existing literal `'&>>'*` redirect-parser patterns on lines 313 & 363); zero new Node.js prerequisite. Honest portability note: Linux Bash + PowerShell `7.7.0` ran locally (`macOS /bin/bash 3.2` is unavailable on this Linux host) |
| Shell lint | `shellcheck -S warning scripts/run-behavioral-eval.sh` | `0` warnings on new/modified lines (exit `1` solely from 3 pre-existing `SC2337` warnings on lines 130, 867, 1147) |
| PowerShell lint | `/usr/bin/pwsh -NoProfile -File scripts/lint-powershell.ps1 -Root . -RequiredVersion 1.23.0` | `PSScriptAnalyzer 1.23.0: 0 findings across 88 tracked PowerShell scripts.` (exit `0`) |
| Behavioral eval self-test (Bash) | `bash scripts/run-behavioral-eval.sh --self-test` | `Passed: 152 \| Failed: 0` (exit `0`) |
| Behavioral eval self-test (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/run-behavioral-eval.ps1 -SelfTest` | `Passed: 151 \| Failed: 0` (exit `0`) |
| Behavioral contract (Bash & PowerShell) | `bash scripts/tests/run-behavioral-contract-tests.sh`; `/usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1228 \| Failed: 0` in both shells (exit `0`; re-verified with `~38.3k` rounding follow-up) |
| Render-capture transcript tests | `bash scripts/tests/run-render-capture-transcript-tests.sh`; `/usr/bin/pwsh -NoProfile -File scripts/tests/run-render-capture-transcript-tests.ps1` | `RENDER_CAPTURE_TRANSCRIPT_TESTS\|PASS\|28 passed` in both shells (exit `0`) |
| Milestone halt evidence fixtures | `bash scripts/tests/run-milestone-halt-evidence-fixtures.sh` | `MILESTONE_EVIDENCE_FIXTURES\|PASS\|31 cases` (exit `0`) |
| Playbook contract tests | `bash scripts/tests/run-playbook-contract-tests.sh`; `/usr/bin/pwsh -NoProfile -File scripts/tests/run-playbook-contract-tests.ps1` | Bash: `25 checked, 0 failed` + `12 checked, 0 failed` + Dependency Audit `15/15 cases` + Refresh-Token concurrency tests `PASS`; PowerShell: `25 checked, 0 failed` + `12 checked, 0 failed` + `[PASS] All Playbook Contract tests PASSED` (exit `0` in both shells) |
| Reference-link harness | `bash scripts/tests/run-reference-link-tests.sh`; `/usr/bin/pwsh -NoProfile -File scripts/tests/run-reference-link-tests.ps1` | `Passed: 10 \| Failed: 0` in both shells (exit `0`) |
| Reference validation | `bash scripts/validate-references.sh . --strict`; `/usr/bin/pwsh -NoProfile -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | `0` broken links across 634 markdown files in both shells (exit `0`; Bash re-verified with `~38.3k` rounding follow-up) |
| Invocation manifest | `bash scripts/validate-workflow-invocation.sh --root .`; `/usr/bin/pwsh -NoProfile -File scripts/validate-workflow-invocation.ps1 -Root .` | `26 rows (5 user-only, 21 model-invocable)`, `26 workflow files`, `PASS` in both shells (exit `0`) |
| Execution control | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID\|AUTHORIZATION_EVIDENCE=COMPLETE`, `VALID\|RECORDS=111\|ROOT=.` at `49198db` (exit `0`); re-verified after Task Record commit |
| Changelog entry | `bash scripts/check-changelog-entry.sh`; `/usr/bin/pwsh -NoProfile -File scripts/check-changelog-entry.ps1` | `CHANGELOG_GATE\|PASS` in both shells (exit `0`) |
| Math labels | `bash scripts/check-math-labels.sh --root .`; `/usr/bin/pwsh -NoProfile -File scripts/check-math-labels.ps1 -Root .` | `MATH_LABEL_GATE\|PASS` (`910` files) in both shells (exit `0`) |
| Token budgets | `bash scripts/measure-tokens.sh --strict`; `/usr/bin/pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` in both shells (exit `0`; Bash re-verified with `~38.3k` rounding follow-up); full workflow set `138,667 tok` (`+87` from `138,580`), core-six `38,334 tok` (`+88` from `38,246`) |
| Per-task payloads | `bash scripts/measure-per-task-tokens.sh --strict`; `/usr/bin/pwsh -NoProfile -File scripts/measure-per-task-tokens.ps1 -Strict` | All 6 `BASELINE` gates `PASS` (`pk:fix` `11722/10779`, `pk:plan` `21483/20540`, `pk:ship` `20113/19170`) in both shells (exit `0`) |
| Ceremony overhead | `bash scripts/measure-ceremony-overhead.sh --strict`; `/usr/bin/pwsh -NoProfile -File scripts/measure-ceremony-overhead.ps1 -Strict` | `CEREMONY_GATE\|PASS` (`L0=0`, `L1=0`, `L2=998`, `L3=14010`, `SETUP=1000`) in both shells (exit `0`; Bash re-verified with `~38.3k` rounding follow-up) |
| Turbo bounds | `bash scripts/measure-turbo-overhead.sh --strict`; `/usr/bin/pwsh -NoProfile -File scripts/measure-turbo-overhead.ps1 -Strict` | `STRICT\|plan\|2.01\|PASS`, `STRICT\|ship\|2.01\|PASS` (`2.0116371084113` / `2.01242977178939` in PowerShell) in both shells (exit `0`) |
| Doctor CI temp-root audit & secret scan | `check-doctor.sh` CI temp-root self-audit; `scan-staged-secrets.sh` (vs `origin/main`) | `host:AGENTS.md OK`, exit `0`; secret scan exit `0` |
- **CI Evidence**: `Local Phase 2 verification across all required Bash and PowerShell CI gates passed at integrated commit 49198db, and targeted behavioral contract (Bash/PowerShell 1228/0), strict token, ceremony, and reference gates re-passed after follow-up fb20d68 (pending remote push and CI run on PR 6 after explicit human confirmation).`
- **Review Evidence**: `Phase 1 read-only twin-parity review passed across all worker commits; Phase 2 verification passed at 49198db and rounding follow-up fb20d68 verified. Human review pending.`
- **Commit Evidence**: `Integrated on fix/881-telemetry-cards-native-picker: a22fb89 (Bash eval, scenarios, and contract tests), 4442156 (PowerShell eval and contract tests), 0fc6bd0 (docs, protocols, templates, sync workflow, PROMPTKIT, and changelog), 49198db (separate docs/BENCHMARKS.md restatement anchored at 0fc6bd0), 3875551 (initial Task Record), fb20d68 (~38.2k -> ~38.3k rounded core-six baseline follow-up across docs/BENCHMARKS.md, README.md, FAQ.md, and scripts/tests/run-behavioral-contract-tests.{sh,ps1}), plus this Task Record update.`
- **Pull Request Evidence**: `Stopped at remote boundary awaiting review; PR 6 (Refs #881) will be pushed and opened targeting main (regular --merge commit recommended since PR 6 carries a docs/BENCHMARKS.md anchor).`
- **Release Evidence**: `Not authorized.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete.`
- **Changed-File Summary**: `16 logical surfaces: protocols/telemetry-cards.md, templates/project-profile-template.md, PROMPTKIT.md, workflows/sync.md, docs/HOST-CONFORMANCE.md, docs/BEHAVIORAL-EVAL.md, CHANGELOG.md, docs/BENCHMARKS.md, README.md, FAQ.md, scripts/run-behavioral-eval.{sh,ps1}, 7 eval-scenarios/*.md files, scripts/tests/run-behavioral-contract-tests.{sh,ps1}, and this Level 2 Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `awaiting_review; Swarm coordinator + worker agents; 2026-12-07 01:33 UTC`
