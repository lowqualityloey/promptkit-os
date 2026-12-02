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
  - `docs/internal/host-conformance/claude-code/hook-pretooluse-2026-12-02/`
  - `docs/HOST-CONFORMANCE.md`, `docs/ENFORCEMENT.md`, `CHANGELOG.md`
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
- [ ] **AC-1**: Single `.mjs` consumer entry point with thin `.sh`/`.ps1` forwarders passes `--root`, exit codes `0`/`1`/`2`, `KEY|VALUE` stdout, zero writes, zero network, and fail-closed on missing `node` (exit `2`).
- [ ] **AC-2**: Opt-in `--with-hooks` / `--remove` installer is never invoked by default `init.sh`/`init.ps1`, preserves existing hooks, is proven byte-identical on re-run, and restores the pre-existing file byte-for-byte and mode-for-mode on `--remove`.
- [ ] **AC-3**: Automated idempotency, reversibility, drift, and violation-blocking fixtures pass in both Linux and Windows CI (`shellcheck -S warning` and `PSScriptAnalyzer 1.23.0` clean on all touched files).
- [ ] **AC-4**: One host-hook capture is committed (path-scrubbed, passing `staged-secret-scan`) and registered in `docs/HOST-CONFORMANCE.md` against T1 §5.3's five conditions (or explicitly kept `NONE` with the unmet condition recorded).
- [ ] **AC-5**: `docs/ENFORCEMENT.md` and `CHANGELOG.md` document the pilot honestly without overclaiming Tier 1 default posture for unconfigured consumer repos; all repo CI gates pass.

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `One batch: implement the entry point, the installer, both fixture suites, and the CI wiring; verify; then capture and document.`
- **Soft Checkpoint**: `After both fixture suites pass in both shells.`
- **Hard Checkpoint**: `Before any commit that records a capture verdict.`
- **Event-Driven Checkpoints**: `A capture that fails a section 5.3 condition stops the promotion and is recorded as NONE.`
- **Stop Conditions**: `A gate that cannot pass without weakening a rubric; a capture that cannot be reproduced; any request to push, open a pull request, or close an issue.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-02-issue-856-t2-enforcement-pilot`
- **Start Time**: `2026-12-02 12:33 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Implement and verify the pilot surfaces, then capture the host hook.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-02 12:33 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-02 12:34 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |

## Evidence and Completion
- **Changed Files**: `Pending.`
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `Pending.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `Pending.`
- **CI Evidence**: `Pending.`
- **Review Evidence**: `Pending.`
- **Commit Evidence**: `Pending.`
- **Pull Request Evidence**: `Not authorized.`
- **Release Evidence**: `Not authorized.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `in_progress`
- **Acceptance Results**: `Pending.`
- **Changed-File Summary**: `Pending.`
- **Completion Decision and Timestamp**: `in_progress; DeepSeek Harness agent (lead); 2026-12-02 12:34 UTC`
- **Completion Exception**: `None.`
