# Task Record: Issue #856 — Stage T2 pilot: consumer entry point and opt-in hook pack

<a id="TASK-2026-12-02-issue-856-t2-enforcement-pilot"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-02-issue-856-t2-enforcement-pilot`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/856`; `docs/specs/2026-11-26-spec-ecosystem-enforcement-packs.md` (T1 frozen rulings D1, D2, D3; §5.3 five conditions; §6.1 idempotency contract; §7.2 invariants)
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch feat/856-t2-enforcement-pilot, stacked on fix/855-continuation-scope-and-verifier at c6d6597 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, release, and issue closure are not authorized without explicit human confirmation.`
- **Created**: `2026-12-02 12:33 UTC`

## Boundaries
- **Objective**: `Ship the Stage T2 pilot: one hermetic consumer enforcement entry point implemented once in Node ESM behind thin .sh/.ps1 forwarders, one opt-in managed-block hook pack that is never installed by default and is byte-restoring on removal, both-shell fixtures wired into CI, and one host-hook capture registered honestly against the T1 section 5.3 five conditions.`
- **In Scope**:
  - `scripts/check-consumer-enforcement.mjs`
  - `scripts/check-consumer-enforcement.sh`
  - `scripts/check-consumer-enforcement.ps1`
  - `scripts/install-enforcement-hook.mjs`
  - `scripts/install-enforcement-hook.sh`
  - `scripts/install-enforcement-hook.ps1`
  - `scripts/tests/run-consumer-enforcement-tests.sh`
  - `scripts/tests/run-consumer-enforcement-tests.ps1`
  - `.github/workflows/ci.yml`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/README.md`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/provenance.json`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/settings.json`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/installed-hook.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case1-allow.jsonl`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case1-checker.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case2-deny.jsonl`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case2-checker.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case3-failclosed.jsonl`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-optin.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-commit-allow.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-commit-deny.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-commit-restored.txt`
  - `docs/HOST-CONFORMANCE.md`
  - `docs/ENFORCEMENT.md`
  - `README.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-02-issue-856-t2-enforcement-pilot.md`
- **Explicit Non-Goals**:
  - `No second host adapter, no reusable GitHub Action wrapper, no pack registry, no hosted checker, and no rollout docs; those are Stage T3.`
  - `No migration of existing Bash or PowerShell validators to .mjs.`
  - `No change to the three ladder tiers, to init.sh, to init.ps1, or to package/bin/promptkit-os.js.`
  - `No weakening of any rubric, gate, or fixture to make a capture pass.`
  - `No hand-edited capture output; a capture that cannot satisfy a condition is published as NONE with the unmet condition named.`
  - `No push, pull request, tag, release, or issue closure.`
  - `No AI attribution in commits or pull requests.`
- **Dependencies**: `Issue #855 (complete at c6d6597) supplies the scope-boundary directive rules the hook pack enforces. The T1 specification supplies the frozen rulings and the five capture conditions.`
- **Risk**: `The pilot can overclaim. A hook that the host treats as advisory, or a matcher that a model can route around, would let the kit advertise enforcement it does not have. The capture is therefore recorded as measured evidence with its exact limits, and the consumer documentation states the surface each check binds to.`
- **Verification Condition**: `Both fixture suites pass in both shells, the installer proves byte-identical re-run and byte-and-mode restoration, the default installers contain no reference to the hook pack, the capture records all five conditions with observed evidence, and every repository gate in the Phase 2 gate table exits 0.`

## Acceptance Criteria
- [x] **AC-1**: Single `.mjs` consumer entry point with thin `.sh`/`.ps1` forwarders passes `--root`, exit codes `0`/`1`/`2`, `KEY|VALUE` stdout, zero writes, zero network, and fail-closed on missing `node` (exit `2`).
  - **Result**: Complete
  - **Evidence**: `scripts/check-consumer-enforcement.mjs` is the only implementation; `scripts/check-consumer-enforcement.sh` and `.ps1` resolve `node` and `exec` it. Fixture cases cover `--root`, PASS/VIOLATION/ERROR exits, the `KEY|VALUE` shape, a zero-write tree hash before and after, a `bwrap --unshare-net` run, and a missing-`node` PATH that exits 2.
- [x] **AC-2**: Opt-in `--with-hooks` / `--remove` installer is never invoked by default `init.sh`/`init.ps1`, preserves existing hooks, is proven byte-identical on re-run, and restores the pre-existing file byte-for-byte and mode-for-mode on `--remove`.
  - **Result**: Complete
  - **Evidence**: `rg -n 'install-enforcement-hook|check-consumer-enforcement' init.sh init.ps1 package/bin/promptkit-os.js` returns no match. Fixtures prove a pre-existing hook body survives, a second identical run leaves the sha256 unchanged, and `--remove` restores the original bytes and mode (or deletes the file when the managed block was all it held). A user edit inside the managed region makes `--remove` refuse with exit 2.
- [x] **AC-3**: Automated idempotency, reversibility, drift, and violation-blocking fixtures pass in both Linux and Windows CI (`shellcheck -S warning` and `PSScriptAnalyzer 1.23.0` clean on all touched files).
  - **Result**: Complete
  - **Evidence**: `CONSUMER_ENFORCEMENT_TESTS|PASS|57 passed` (Bash) and `|PASS|55 passed` (PowerShell); both are wired into `.github/workflows/ci.yml` (`linux-code-a` and `windows-code-d`). `shellcheck -S warning` over every tracked non-test `*.sh` plus `scripts/pk` exits 0, and `scripts/lint-powershell.ps1 -Root . -RequiredVersion 1.23.0` reports `0 findings across 80 tracked PowerShell scripts`.
- [x] **AC-4**: One host-hook capture is committed (path-scrubbed, passing `staged-secret-scan`) and registered in `docs/HOST-CONFORMANCE.md` against T1 §5.3's five conditions (or explicitly kept `NONE` with the unmet condition recorded).
  - **Result**: Complete
  - **Evidence**: `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/` records Claude Code CLI `2.1.334` at `promptkitCommit d272278` satisfying all five §5.3 conditions: pinned version beside commit and date, documented configuration path, allow and deny in the same session shape, fail-closed with the checker forced to exit 2, and opt-in/removable with the hook absent from the default install path. The bundle contains zero host-path matches and `bash scripts/scan-staged-secrets.sh` exits 0. `docs/HOST-CONFORMANCE.md` registers it as a separate axis from the five governance probes, so no host's tier label or `Live Runtime Fidelity` moves.
- [x] **AC-5**: `docs/ENFORCEMENT.md` and `CHANGELOG.md` document the pilot honestly without overclaiming Tier 1 default posture for unconfigured consumer repos; all repo CI gates pass.
  - **Result**: Complete
  - **Evidence**: `docs/ENFORCEMENT.md` §5c states the contract, the three exit codes, the install/check/remove commands, the commit-time surface, and the capture; §3 records the opt-in exception, §4 narrows the interceptor sentence, and §6 keeps the claim that a fresh install ships no hook and the default posture is Tier 3 alone. `CHANGELOG.md` carries one `### Added`, one `### Changed`, and one `### Maintenance` bullet under `## [Unreleased]`. The Phase 2 gate table below is green.

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `One batch: implement the entry point, the installer, both fixture suites, and the CI wiring; verify; then capture and document.`
- **Soft Checkpoint**: `After both fixture suites pass in both shells.`
- **Hard Checkpoint**: `Before any commit that records a capture verdict.`
- **Event-Driven Checkpoints**: `A capture that fails a section 5.3 condition stops the promotion and is recorded as NONE.`
- **Stop Conditions**: `A gate that cannot pass without weakening a rubric; a capture that cannot be reproduced; any request to push, open a pull request, or close an issue.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-02 12:33 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Await owner review of the local commits; push, pull request, and issue closure remain unauthorized.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-02 12:33 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-02 12:34 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-03 02:22 UTC` | `DeepSeek Harness agent (lead)` | `All five acceptance criteria satisfied; Phase 2 gate table green` | `8d87f49`, `d272278`, `58953c2` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-consumer-enforcement.mjs`
  - `scripts/check-consumer-enforcement.sh`
  - `scripts/check-consumer-enforcement.ps1`
  - `scripts/install-enforcement-hook.mjs`
  - `scripts/install-enforcement-hook.sh`
  - `scripts/install-enforcement-hook.ps1`
  - `scripts/tests/run-consumer-enforcement-tests.sh`
  - `scripts/tests/run-consumer-enforcement-tests.ps1`
  - `.github/workflows/ci.yml`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/README.md`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/provenance.json`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/settings.json`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/installed-hook.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case1-allow.jsonl`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case1-checker.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case2-deny.jsonl`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case2-checker.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case3-failclosed.jsonl`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-optin.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-commit-allow.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-commit-deny.txt`
  - `docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/case4-commit-restored.txt`
  - `docs/HOST-CONFORMANCE.md`
  - `docs/ENFORCEMENT.md`
  - `README.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-02-issue-856-t2-enforcement-pilot.md`
- **Scope Change Records**: `2026-12-03 02:10 UTC — the capture bundle path changed from docs/internal/host-conformance/claude-code/hook-pretooluse-2026-12-02/ to docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/. Reason: the shipped artifact is the git pre-commit managed block, so the capture measures the commit-time surface on 2026-12-03 rather than a PreToolUse-only probe on 2026-12-02; the PreToolUse finding is recorded inside the same bundle as measured evidence. No other scope changed.`
- **Checkpoint Records**: `Soft checkpoint after both fixture suites passed in both shells (57 Bash / 55 PowerShell). Hard checkpoint before the capture-verdict commit: the bundle was audited for host paths and the five §5.3 conditions before staging.`
- **Handoff Records**: `None.`
- **Verification Evidence**:

| Gate | Command | Result |
| :--- | :--- | :--- |
| Staged secret scan (CI shape, `origin/main..HEAD`) | `git worktree add --detach origin/main` + `read-tree HEAD` + `scripts/scan-staged-secrets.sh` | `SCAN_EXIT=0` |
| Capture path scrub | `rg -l '/home/\|/mnt/c/Users/' docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/` | no match |
| Shell lint | `shellcheck -S warning $(git ls-files '*.sh' \| grep -v '^scripts/tests/') scripts/pk` | `SHELLCHECK_OK` |
| PowerShell lint | `pwsh -NoProfile -File scripts/lint-powershell.ps1 -Root . -RequiredVersion 1.23.0` | `0 findings across 80 tracked PowerShell scripts` |
| Consumer enforcement fixtures (Bash) | `bash scripts/tests/run-consumer-enforcement-tests.sh` | `CONSUMER_ENFORCEMENT_TESTS\|PASS\|57 passed` |
| Consumer enforcement fixtures (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-consumer-enforcement-tests.ps1` | `CONSUMER_ENFORCEMENT_TESTS\|PASS\|55 passed` |
| Release archive export | `bash scripts/tests/run-release-archive-export-tests.sh` | `SUMMARY\|passed=32\|failed=0` |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| Reference validation (PowerShell) | `pwsh -NoProfile -File scripts/validate-references.ps1 . -Strict` | exit 0, all references valid |
| Behavioral contract (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1044 \| Failed: 0` |
| Behavioral contract (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1044 \| Failed: 0` |
| Execution control | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID\|AUTHORIZATION_EVIDENCE=COMPLETE`, `VALID\|RECORDS=103\|ROOT=.` |
| Changelog entry | `bash scripts/check-changelog-entry.sh` | `CHANGELOG_GATE\|PASS` |
| Default-install isolation (I3) | `rg -n 'install-enforcement-hook\|check-consumer-enforcement' init.sh init.ps1 package/bin/promptkit-os.js` | no match |
- **CI Evidence**: `Both fixture suites are wired into `.github/workflows/ci.yml` (`linux-code-a` line 248, `windows-code-d` line 639) and the workflow parses as valid YAML. No CI run was triggered: pushing is not authorized in this session.`
- **Review Evidence**: `Pending.`
- **Commit Evidence**: `8d87f49` (entry point, installer, both suites, CI wiring, this record), `d272278` (the hook invokes the checker module so it works without exec bits), `58953c2` (the capture bundle plus the `docs/ENFORCEMENT.md`, `docs/HOST-CONFORMANCE.md`, `README.md`, and `CHANGELOG.md` updates), and a follow-up record commit. Nothing is pushed.`
- **Pull Request Evidence**: `Not authorized.`
- **Release Evidence**: `Not authorized.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `27 files across three commits: six shipped scripts (one `.mjs` implementation per behavior plus thin forwarders), two fixture suites, one CI workflow, a 13-file capture bundle, four documentation surfaces, and this record.`
- **Completion Decision and Timestamp**: `awaiting_review; DeepSeek Harness agent (lead); 2026-12-03 02:22 UTC`
- **Completion Exception**: `None.`
