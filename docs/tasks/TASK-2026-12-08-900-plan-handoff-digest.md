# Task Record: Issue #900 — digest-backed handoff for approved plans

<a id="TASK-2026-12-08-900-plan-handoff-digest"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-08-900-plan-handoff-digest`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/900`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch feat/900-plan-handoff-digest cut from origin/main 15f7135 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits authorized. Push, pull-request creation, merge, tag, release, deployment, and issue closure require explicit human authorization.`
- **Created**: `2026-12-08 00:00 UTC`

## Boundaries
- **Objective**: `Bind Level 2/3 plan approval to (plan_path, plan_sha256, plan_bytes, approver, approval_event) with a read-only dual-shell validator and workflow enforcement in pk:auto, pk:tasks, and pk:ship.`
- **In Scope**:
  - `scripts/validate-plan-handoff.sh`
  - `scripts/validate-plan-handoff.ps1`
  - `scripts/tests/run-plan-handoff-tests.sh`
  - `scripts/tests/run-plan-handoff-tests.ps1`
  - `workflows/plan.md`
  - `workflows/tasks.md`
  - `workflows/auto.md`
  - `workflows/ship.md`
  - `.github/workflows/ci.yml`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-08-900-plan-handoff-digest.md`
  - `docs/tasks/TASK-2026-12-08-898-manifest-waivers-timestamps.md`
- **Explicit Non-Goals**:
  - `No persisted-plan ceremony for Level 0/1 work; both levels stay exempt.`
  - `No plan digest as execution approval by itself; the digest proves content identity, not authorization — approver plus approval event remain required.`
  - `No validator writes, auto-approvals, or plan rewrites; the check is strictly read-only.`
  - `No merge, tag, release, deployment, or issue closure without explicit human confirmation.`
- **Dependencies**: `origin/main 15f7135 (PR #904 merged); the merged #898 Task Record is reconciled to completed in this branch so the strict execution-control gate sees exactly one active task. No changes to existing validators or check-doctor.`
- **Risk**: `Low — new files plus additive workflow paragraphs; the validator fails closed (exit 1) on missing/mismatched/unsafe handoffs and fails safe (exit 2) on usage errors.`
- **Verification Condition**: `bash scripts/tests/run-plan-handoff-tests.sh and /usr/bin/pwsh -NoProfile -File scripts/tests/run-plan-handoff-tests.ps1 both report 0 failures (23/0/0 in WSL); validate-references --strict, execution-control --strict, secret-scan, changelog, diff-check, shellcheck, PSScriptAnalyzer, tokens/per-task/turbo --strict pass; ceremony --strict is gate-neutral for this change (see Evidence).`

## Acceptance Criteria
- [x] **AC-1**: `Level 2/3 plan approval records (plan_path, plan_sha256, plan_bytes, approver, approval_event) and the docs state a digest proves content identity, not authorization alone.`
  - **Result**: `Complete`
  - **Evidence**: `workflows/plan.md Approved Plan Identity section; validator requires --approver/--approval-event (BLOCKED incomplete-identity otherwise); test T11 in both twins.`
- [x] **AC-2**: `plan_path is validated as a safe repo-relative path resolving inside the root (rejects .. traversal, absolute paths, backslashes, and escaping symlinks).`
  - **Result**: `Complete`
  - **Evidence**: `Safe-path gate in both twins; tests T7/T8/T9 (T9 fully exercised under WSL Linux pwsh/bash, skipped only where the platform cannot create symlinks).`
- [x] **AC-3**: `Execution handoffs in pk:auto, pk:tasks, and pk:ship verify the digest before implementing; truncated/mismatched/missing plans block with remediation.`
  - **Result**: `Complete`
  - **Evidence**: `Digest-gate paragraphs in workflows/auto.md, workflows/tasks.md, workflows/ship.md; tests T2/T3/T4/T5 in both twins.`
- [x] **AC-4**: `Post-approval edits invalidate the approval until re-approved; re-approval with fresh values passes.`
  - **Result**: `Complete`
  - **Evidence**: `Byte/digest mismatch BLOCKED in both twins; test T6 (fresh digest after edit → VALID).`
- [x] **AC-5**: `Historical plans without a digest stay readable as legacy-unverified and are never silently upgraded.`
  - **Result**: `Complete`
  - **Evidence**: `--legacy/-Legacy mode emits LEGACY-UNVERIFIED exit 0, refuses --sha256/--bytes, and never prints VALID; test T10 in both twins.`
- [x] **AC-6**: `Required repo gates pass with zero failures.`
  - **Result**: `Complete`
  - **Evidence**: `Phase 2 table below: plan-handoff suites 23/0/0 in both shells; references, execution-control (RECORDS=116), secrets, changelog, diff-check, shellcheck, PSScriptAnalyzer (91 tracked, 0 findings), tokens, per-task, turbo, and ceremony --strict (CEREMONY_GATE|PASS both shells) all pass in the clean 15f7135 worktree with 12 scoped files; no measured template touched.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #900 implementation on feat/900-plan-handoff-digest: validator twins, test twins, four workflow paragraphs, Task Record, changelog; then local gates; no PR/merge/tag/release.`
- **Soft Checkpoint**: `After both test twins pass.`
- **Hard Checkpoint**: `After full Phase 2 gate sweep passes, before commit.`
- **Event-Driven Checkpoints**: `Any twin mismatch or gate failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening the handoff contract; any push, PR, merge, tag, release, or deployment without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-08-900-plan-handoff-digest`
- **Start Time**: `2026-12-08 00:00 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `Await human review of the committed branch; push/PR/merge only on explicit human authorization.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-08 00:00 UTC` | `Field Engineer` | `Scoped issue #900 with clarifying comment` | `feat/900-plan-handoff-digest` |
| `planned` | `in_progress` | `2026-12-08 00:00 UTC` | `Field Engineer` | `Validator twins, test twins, and workflow edits complete; both suites green` | `run-plan-handoff-tests.sh/ps1` |
| `in_progress` | `in_progress` | `2026-12-09 00:00 UTC` | `Field Engineer` | `Phase 2 gates green in clean 15f7135 worktree; committed 12 scoped files` | `84a5770` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/validate-plan-handoff.sh` - `new read-only Bash validator (VALID/BLOCKED/LEGACY-UNVERIFIED, exits 0/1/2)`
  - `scripts/validate-plan-handoff.ps1` - `new read-only PowerShell twin with identical contract`
  - `scripts/tests/run-plan-handoff-tests.sh` - `new Bash suite T1-T11`
  - `scripts/tests/run-plan-handoff-tests.ps1` - `new PowerShell suite T1-T11`
  - `workflows/plan.md` - `Approved Plan Identity & Digest-Backed Handoff section`
  - `workflows/tasks.md` - `Engineer Handoff digest-verification paragraph`
  - `workflows/auto.md` - `Approved-Plan Digest Gate section`
  - `workflows/ship.md` - `release-evidence plan-handoff verification bullet`
  - `CHANGELOG.md` - `Unreleased entry for issue #900`
  - `docs/tasks/TASK-2026-12-08-900-plan-handoff-digest.md` - `this record`
  - `docs/tasks/TASK-2026-12-08-898-manifest-waivers-timestamps.md` - `merged #898 record reconciled to completed (None pointer, PR #904 merge evidence) so strict execution-control sees one active task`
- **Scope Change Records**: `Two additions beyond the first eb0b75f draft. (1) Rebased onto origin/main 15f7135: re-applied the validator/test/workflow/CI/changelog/record edits onto the merged #898 tree instead of carrying stale pre-#897/#898 files, and reconciled the merged #898 Task Record to completed with PR #904 merge evidence (15f7135, head 1b6f5e1, run 48187144126) so strict execution-control sees exactly one active task. (2) PowerShell symlink-escape hardening: the twin now walks symlinked parent directories (Bash realpath parity) instead of checking only the file target; T9 passes in both twins and the contract text is unchanged.`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`

## Phase 2 Verification
- **Planned gates**: `plan-handoff suites (both shells); validate-references --strict; validate-execution-control --strict; scan-staged-secrets; check-changelog-entry; git diff --check; shellcheck -S warning; lint-powershell (+ explicit new-file scan); measure-tokens/per-task/turbo/ceremony --strict; YAML syntax check.`
- **Results**: `plan-handoff Bash 23 Passed | 0 Failed | 0 Skipped and PowerShell 23 Passed | 0 Failed | 0 Skipped in WSL on the clean 15f7135 worktree. validate-references --strict: all references valid. execution-control --strict --authorization-baseline origin/main: VALID|AUTHORIZATION_EVIDENCE=COMPLETE, VALID|RECORDS=116 (only #900 in_progress). scan-staged-secrets: exit 0. check-changelog-entry: CHANGELOG_GATE|PASS. git diff --check: clean. shellcheck -S warning on both new .sh files: exit 0. lint-powershell.ps1: 0 findings (new files included after staging); measure-tokens --strict PASS (BALANCED 2383/2425, LITE 1440/1450); measure-per-task-tokens --strict all PASS (plan 21960/24666, ship 21491/24761); measure-turbo-overhead --strict PASS (2.01 within 1.00-2.60); measure-ceremony-overhead --strict CEREMONY_GATE|PASS in Bash and PowerShell. ci.yml YAML: valid. PowerShell twin additionally walks symlinked parent directories so a parent-link escape is BLOCKED like Bash realpath; file-level symlink escape covered by T9 in both twins.`

## Execution-Control Evidence
- **Verification Evidence**: `All Phase 2 gates listed above pass in the clean 15f7135 worktree; ceremony --strict passes directly with no restatement (no measured template touched).`
- **CI Evidence**: `N/A — branch not yet pushed; no PR CI run exists. Local Phase 2 gates are the evidence until a PR run is recorded.`
- **Review Evidence**: `N/A — no reviewer findings yet; pre-PR author verification only.`
- **Commit Evidence**: `84a5770 (12 scoped paths) + c2c321b (record-evidence refresh, digest case wording) on feat/900-plan-handoff-digest, explicit paths, no AI attribution trailer; this record names both commits.`
- **Pull Request Evidence**: `N/A — PR not opened (per remote-action boundary, opening the PR requires explicit human authorization).`
- **Release Evidence**: `N/A — no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `in_progress`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete; AC-6 Complete (all Phase 2 gates green in the clean worktree).`
- **Changed-File Summary**: `12 files: Bash and PowerShell plan-handoff validators, Bash and PowerShell plan-handoff test suites, workflows/plan.md, workflows/tasks.md, workflows/auto.md, workflows/ship.md, .github/workflows/ci.yml, CHANGELOG.md, the merged #898 record reconciliation, and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `in_progress; Field Engineer; 2026-12-09. Phase 2 gates green and implementation committed at 84a5770; delivery completes at human review (push/PR/merge only on explicit authorization).`
