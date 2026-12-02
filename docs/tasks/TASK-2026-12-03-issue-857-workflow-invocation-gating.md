# Task Record: Issue #857 — Separate user-only vs model-invocable workflows with host invocation gating

<a id="TASK-2026-12-03-issue-857-workflow-invocation-gating"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-03-issue-857-workflow-invocation-gating`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/857`; `docs/specs/2026-11-26-spec-ecosystem-enforcement-packs.md` (T1 frozen rulings; §5.3 five conditions; §6.1 idempotency contract; §7.2 invariants I3 and I5)
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch feat/857-workflow-invocation-gating, based on origin/main 0f7d6f2 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, release, and issue closure are not authorized without explicit human confirmation.`
- **Created**: `2026-12-03 05:30 UTC`

## Boundaries
- **Objective**: `Separate the two workflow invocation paths — a human typing pk:<name> and a model routing to it — into one canonical manifest, fail closed on drift between that manifest and workflows/*.md, and ship an opt-in host adapter installer that renders host-native skill files marking the five user-only workflows as human-invoked, without duplicating a workflow body, without installing anything by default, and without ever overwriting or deleting a file a human edited.`
- **In Scope**:
  - `scripts/workflow-invocation-classes.txt`
  - `scripts/validate-workflow-invocation.mjs`
  - `scripts/validate-workflow-invocation.sh`
  - `scripts/validate-workflow-invocation.ps1`
  - `scripts/install-invocation-adapters.mjs`
  - `scripts/install-invocation-adapters.sh`
  - `scripts/install-invocation-adapters.ps1`
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-invocation-adapters-tests.sh`
  - `scripts/tests/run-invocation-adapters-tests.ps1`
  - `.github/workflows/ci.yml`
  - `docs/ENFORCEMENT.md`
  - `docs/HOST-CONFORMANCE.md`
  - `README.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-03-issue-857-workflow-invocation-gating.md`
- **Explicit Non-Goals**:
  - `No change to any workflow body: the adapters point at workflows/<name>.md rather than copying it, so zero workflow text is duplicated.`
  - `No change to init.sh, init.ps1, package/bin/promptkit-os.js, or scripts/setup-assert-files.txt: the installer installs no enforcement and stages no adapter (T1 invariant I3).`
  - `No mutation of a user-owned opencode.json: OpenCode is advisory and the exact permission.skill block is printed for the user to merge.`
  - `No sandboxing of the model's raw shell or file-edit tools; invocation gating narrows skill auto-selection only.`
  - `No change to the three ladder tiers, to any host's Live Runtime Fidelity, or to the 11/3/0 tier distribution.`
  - `No weakening of any rubric, gate, or fixture to reach a green result.`
  - `No push, pull request, tag, release, or issue closure.`
  - `No AI attribution in commits.`
- **Dependencies**: `Issue #856 (merged at 0f7d6f2) supplies the single-implementation-plus-thin-forwarder pattern, the managed-block idempotency contract, and the fail-closed refusal shape this work follows. The T1 specification supplies invariants I3 and I5.`
- **Risk**: `The classification can rot if it is only documentation, and an adapter can overclaim if a host ignores the flag. The manifest is therefore gated in CI on both operating systems, and the host table records an evidence class per host rather than a conformance tier: three hosts ship a host-native artifact covered by fixtures, OpenCode is advisory, and no host has a live capture of the flag being honoured.`
- **Verification Condition**: `The manifest validator passes on the repository and fails closed on each drift shape, both adapter fixture suites pass in both shells, pk:doctor reports the opt-in as absent on a default install and flags a tampered adapter, the default installers contain no reference to the installer, and every repository gate in the gate table exits 0.`

## Acceptance Criteria
- [x] **AC-1**: One canonical `workflow|class` manifest classifies all 26 workflows, and a read-only validator fails closed on drift with `KEY|VALUE` stdout and exit `0`/`1`/`2`.
  - **Result**: Complete
  - **Evidence**: `scripts/workflow-invocation-classes.txt` carries 26 rows (5 `user-only`, 21 `model-invocable`). `scripts/validate-workflow-invocation.mjs` is the only implementation; the `.sh`/`.ps1` twins resolve `node` and `exec` it. Fixtures cover a clean pass, an unclassified workflow (exit 1), an orphan row (exit 1), an unknown class (exit 2), and a missing manifest (exit 2).
- [x] **AC-2**: The opt-in installer renders host-native adapters for the five user-only workflows only, is byte-identical on re-run, and never installs by default.
  - **Result**: Complete
  - **Evidence**: Claude Code and Cursor get `.claude/skills/pk-<name>/SKILL.md` and `.cursor/skills/pk-<name>/SKILL.md` with `disable-model-invocation: true`; Codex gets `.agents/skills/pk-<name>/SKILL.md` plus `agents/openai.yaml` with `policy.allow_implicit_invocation: false`. Fixtures assert five adapters and zero model-invocable adapters per host, a byte-identical second run, `--check` exit 0 clean and exit 1 on drift, and `--remove` pruning the directories it created. `rg -n 'install-invocation-adapters' init.sh init.ps1 package/bin/promptkit-os.js` returns no match.
- [x] **AC-3**: Every refusal is exit `2` and leaves the tree byte-identical, and OpenCode is never written.
  - **Result**: Complete
  - **Evidence**: Fixtures cover an unknown host, a symlinked adapter directory, an out-of-root escape, a file the installer did not create, and a hand-edited managed file on `--remove`; each exits 2 with the tree hash unchanged. `--print-opencode-snippet` emits JSON that parses and carries all five `pk-<name>: deny` entries, and `opencode.json` keeps its sha256 across an advisory `--install`.
- [x] **AC-4**: `pk:doctor` audits the adapters read-only, reports the opt-in as absent on a default install, and flags a tampered or escaped adapter.
  - **Result**: Complete
  - **Evidence**: `scripts/check-doctor.sh` and `.ps1` gain a sixth check that emits `SKIP(opt-in absent)` when no adapter exists and `DIVERGED` for a missing managed marker, a missing host gate, a symlinked path, an out-of-root path, or an adapter for a workflow the manifest does not classify as user-only. Both twins keep the existing symlink and containment guards and stay read-only; the doctor suites still report 68/68 per twin.
- [x] **AC-5**: Both fixture suites are wired into CI on both operating systems, and the documentation records the axis without overclaiming.
  - **Result**: Complete
  - **Evidence**: `.github/workflows/ci.yml` runs `validate-workflow-invocation` in the Linux and Windows lint jobs and the adapter fixture harness in `linux-code-a` and `windows-code-d`. `docs/ENFORCEMENT.md` §5d and `docs/HOST-CONFORMANCE.md` record the host table with an evidence class per host, the non-goal, and the unchanged 11/3/0 distribution. `CHANGELOG.md` carries one `### Added` bullet under `## [Unreleased]`.

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `One batch: manifest, validator, installer, doctor integration, both fixture suites, CI wiring, then documentation.`
- **Soft Checkpoint**: `After both fixture suites pass in both shells.`
- **Hard Checkpoint**: `Before the documentation commit, so the recorded host table matches the shipped artifacts.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture stops the work rather than being relaxed.`
- **Stop Conditions**: `A gate that cannot pass without weakening a rubric; any request to push, open a pull request, or close an issue.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-03 05:30 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Await owner review of the local commits; push, pull request, and issue closure remain unauthorized.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-03 05:30 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-03 05:34 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-03 06:20 UTC` | `DeepSeek Harness agent (lead)` | `All five acceptance criteria satisfied; gate table green` | `961431d`, `28ae135`, `26670ab`, `1ced953`, `06e45a4` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/workflow-invocation-classes.txt`
  - `scripts/validate-workflow-invocation.mjs`
  - `scripts/validate-workflow-invocation.sh`
  - `scripts/validate-workflow-invocation.ps1`
  - `scripts/install-invocation-adapters.mjs`
  - `scripts/install-invocation-adapters.sh`
  - `scripts/install-invocation-adapters.ps1`
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-invocation-adapters-tests.sh`
  - `scripts/tests/run-invocation-adapters-tests.ps1`
  - `.github/workflows/ci.yml`
  - `docs/ENFORCEMENT.md`
  - `docs/HOST-CONFORMANCE.md`
  - `README.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-03-issue-857-workflow-invocation-gating.md`
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `Soft checkpoint after both fixture suites passed in both shells (100 cases per twin). Hard checkpoint before the documentation commit: the host table was reconciled against the shipped artifacts before staging.`
- **Handoff Records**: `None.`
- **Verification Evidence**:

| Gate | Command | Result |
| :--- | :--- | :--- |
| Staged secret scan (CI shape, `origin/main..HEAD`) | `git worktree add --detach origin/main` + `read-tree HEAD` + `scripts/scan-staged-secrets.sh` | `SCAN_EXIT=0` |
| Shell lint | `shellcheck -S warning scripts/validate-workflow-invocation.sh scripts/install-invocation-adapters.sh scripts/check-doctor.sh scripts/tests/run-invocation-adapters-tests.sh` | `SHELLCHECK_OK` |
| PowerShell lint (repository) | `pwsh -NoProfile -File scripts/lint-powershell.ps1 -Root . -RequiredVersion 1.23.0` | `0 findings across 80 tracked PowerShell scripts` |
| PowerShell lint (touched files) | `Invoke-ScriptAnalyzer` over the four touched `.ps1` files with `PSScriptAnalyzerSettings.psd1` | `FINDINGS=0` |
| Invocation manifest (Bash) | `bash scripts/validate-workflow-invocation.sh --root .` | `invocation-manifest\|result\|PASS\|manifest and workflows agree` |
| Invocation manifest (PowerShell) | `pwsh -NoProfile -File scripts/validate-workflow-invocation.ps1 -Root .` | `invocation-manifest\|result\|PASS\|manifest and workflows agree` |
| Invocation adapter fixtures (Bash) | `bash scripts/tests/run-invocation-adapters-tests.sh` | `INVOCATION_ADAPTER_TESTS\|PASS\|100 passed` |
| Invocation adapter fixtures (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-invocation-adapters-tests.ps1` | `INVOCATION_ADAPTER_TESTS\|PASS\|100 passed, 0 skipped` |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 68 \| Failed: 0 \| Skipped: 0` |
| Doctor fixtures (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 68 \| Failed: 0 \| Skipped: 0` |
| Release archive export (Bash) | `bash scripts/tests/run-release-archive-export-tests.sh` | `SUMMARY\|passed=32\|failed=0` |
| Release archive export (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-release-archive-export-tests.ps1` | `SUMMARY\|passed=32\|failed=0` |
| init.sh safety regression (Bash) | `bash scripts/tests/run-init-safety-tests.sh` | exit 0, full pass paragraph (manifest coverage guard, fail-closed parser, README removal recipe) |
| init.ps1 safety regression (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-init-safety-tests.ps1` | exit 0, full pass paragraph (same coverage, PowerShell twin) |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| Reference validation (PowerShell) | `pwsh -NoProfile -File scripts/validate-references.ps1 . -Strict` | exit 0, all references valid |
| Behavioral contract (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1044 \| Failed: 0` |
| Behavioral contract (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1044 \| Failed: 0` |
| Execution control | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID\|AUTHORIZATION_EVIDENCE=COMPLETE`, `VALID\|RECORDS=104\|ROOT=.` |
| Changelog entry | `bash scripts/check-changelog-entry.sh --base origin/main --head HEAD` | `CHANGELOG_GATE\|PASS` |
| Token budgets | `bash scripts/measure-tokens.sh --strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Default-install isolation (I3) | `rg -n 'install-invocation-adapters\|validate-workflow-invocation' init.sh init.ps1 package/bin/promptkit-os.js` | no match |
- **CI Evidence**: `Both validators and both fixture suites are wired into `.github/workflows/ci.yml` (Linux and Windows lint jobs; `linux-code-a` and `windows-code-d`), and the workflow parses as valid YAML with 12 jobs. No CI run was triggered: pushing is not authorized in this session.`
- **Review Evidence**: `Pending.`
- **Commit Evidence**: `961431d` (manifest and validator), `28ae135` (installer and both fixture suites), `26670ab` (doctor integration), `1ced953` (CI wiring), `06e45a4` (documentation), and a follow-up record commit. Nothing is pushed.`
- **Pull Request Evidence**: `Not authorized.`
- **Release Evidence**: `Not authorized.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `17 files across five commits: one manifest, two `.mjs` implementations with four thin forwarders, two doctor twins, two fixture suites, one CI workflow, four documentation surfaces, and this record.`
- **Completion Decision and Timestamp**: `awaiting_review; DeepSeek Harness agent (lead); 2026-12-03 06:20 UTC`
- **Completion Exception**: `None.`
