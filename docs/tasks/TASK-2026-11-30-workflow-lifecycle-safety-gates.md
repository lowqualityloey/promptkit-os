# Task Record: workflow lifecycle and safety gates
<a id="TASK-2026-11-30-workflow-lifecycle-safety-gates"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-11-30-workflow-lifecycle-safety-gates`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `Direct human request in the DeepSeek Harness session on 2026-11-30; Batch A (Lifecycle & Safety Fixes) for lowqualityloey/promptkit-os.`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `Worktree dsh-e968eac2-a147 (branch fix/workflow-lifecycle-safety-gates) for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, and release actions are not authorized without explicit human confirmation.`
- **Created**: `2026-11-30 06:08 UTC`

## Boundaries
- **Objective**: `Gate post-merge workspace mutations behind inspection and explicit human confirmation, make non-interactive runtime profile switches a read-only no-op without a target flag, isolate the deliberate red/green break test from live application changes, reconcile the Phase 0 intake record with the Phase 3 write boundary, and pin all four rules in both behavioral contract suites.`
- **In Scope**:
  - `workflows/checkpoint.md`
  - `workflows/profile.md`
  - `workflows/verify-bootstrap.md`
  - `workflows/onboard.md`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `docs/BENCHMARKS.md`
  - `README.md`
  - `FAQ.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-11-30-workflow-lifecycle-safety-gates.md`
- **Explicit Non-Goals**:
  - `Do not implement Batch B (data, test, auto, debug, fix, auth, or api workflows) in this change.`
  - `Do not modify templates/agent-directive*.md, templates/release-checklist.md, templates/execution-*.md, templates/state-tracker-template.md, workflows/route.md, workflows/ship.md, workflows/doctor.md, protocols/, or package/.`
  - `Do not push, tag, open a pull request, merge, or add AI attribution trailers.`
- **Dependencies**: `origin/main dbc75008c814a41723968b2821f594d40af93b4a carries the design follow-up reconciliation and the existing behavioral contract suite; no other dependency.`
- **Risk**: `Low — documentation and test-only changes. checkpoint.md and profile.md are in the core-six Lite subset and all four workflows are in the 26-workflow set, so docs/BENCHMARKS.md and its rounded mirrors must be restated.`
- **Verification Condition**: `All listed gates pass at HEAD: measure-tokens, measure-tokenizer-delta, measure-per-task-tokens, measure-turbo-overhead, measure-ceremony-overhead (Bash and PowerShell), Bash and PowerShell behavioral contract tests, validate-references, validate-execution-control, scan-staged-secrets, check-changelog-entry, and git diff --check.`

## Acceptance Criteria
- [x] **AC-1**: `checkpoint.md separates post-merge state reconciliation from optional workspace mutations, requires inspecting git status -s and the current branch first, requires explicit human confirmation before switching branches, pulling, or deleting a local branch, forbids stashing or mutating another active task's or agent's uncommitted work, and leaves all four ceremony SHA-256 anchors byte-identical.`
  - **Result**: `pass`
  - **Evidence**: `workflows/checkpoint.md Post-Merge Synchronization Hook; Scenario AY checkpoint assertions; measure-ceremony-overhead --strict CEREMONY_GATE|PASS in both twins.`
- [x] **AC-2**: `profile.md non-interactive mode applies an explicit profile or preset flag without prompting, but with no flag reports the active profile read-only and makes no changes; the Balanced default is scoped to fresh init.sh/init.ps1 onboarding, and the old runtime default phrase is removed.`
  - **Result**: `pass`
  - **Evidence**: `workflows/profile.md Phase 2 item 4; Scenario AY profile assertions including the removed-phrase check.`
- [x] **AC-3**: `verify-bootstrap.md requires the deliberate red test to run in a disposable fixture, temporary copy, or isolated branch/worktree, checks git status -s first, and verifies no existing uncommitted application changes can be overwritten or lost during break-and-restore.`
  - **Result**: `pass`
  - **Evidence**: `workflows/verify-bootstrap.md Phase 3 step 2; Scenario AY verify-bootstrap assertions.`
- [x] **AC-4**: `onboard.md states that interview answers and the draft Intake Record are assembled in memory during Phase 0, that Phases 0-2 remain passive and read-only, and that docs/specs/ and the PROMPTKIT.md projection are persisted only in Phase 3 after explicit human confirmation of the Phase 2 findings summary.`
  - **Result**: `pass`
  - **Evidence**: `workflows/onboard.md Phase 0 step 8; Scenario AY onboard assertions.`
- [x] **AC-5**: `Bash and PowerShell behavioral contract tests pin all four rules, CHANGELOG.md records the change under Unreleased, the full-set and core-six token totals plus rounded mirrors are restated, all listed gates pass at HEAD, and no frozen or out-of-scope file is modified.`
  - **Result**: `pass`
  - **Evidence**: `Scenario AY in both suites; CHANGELOG.md Unreleased Changed entry; docs/BENCHMARKS.md full set 126,145 -> 126,602 and core-six 35,666 -> 35,962; README.md and FAQ.md ~35.7k -> ~36.0k; Verification Evidence; changed-file diff reviewed.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Soft Checkpoint**: `Around 60 minutes`
- **Hard Checkpoint**: `At or before 90 minutes`
- **Event-Driven Checkpoints**: `Milestone, task switch, scope expansion, handoff, or compaction`
- **Stop Conditions**: `Missing approval, failed verification, blocker, hard checkpoint, or developer stop`
- **Host Timer Capability**: `The host tracks elapsed turn time but cannot mechanically enforce the soft or hard checkpoint; the checkpoints remain operator obligations.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-11-30 05:40 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Independent review of the two local commits and the recorded gate output; no push, tag, merge, or release action until the reviewer approves.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-11-30 06:08 UTC` | `DeepSeek Harness agent (lead)` | `Record created for the Batch A lifecycle and safety gates task` | `N/A` |
| `planned` | `in_progress` | `2026-11-30 06:08 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-11-30 06:10 UTC` | `DeepSeek Harness agent (lead)` | `The four workflow guards, mirrored Scenario AY assertions, benchmark restatement, changelog, and this record are in place; two local commits are prepared.` | `Verification Evidence` |

## Evidence and Completion
- **Changed Files**:
  - `workflows/checkpoint.md` - inspect-first, reconciliation-versus-mutation split, confirmation gate, cross-task stash prohibition
  - `workflows/profile.md` - non-interactive no-flag read-only no-op; Balanced default scoped to fresh onboarding
  - `workflows/verify-bootstrap.md` - deliberate break isolated from live application changes
  - `workflows/onboard.md` - Phase 0 in-memory intake, Phase 3 persistence after confirmation
  - `scripts/tests/run-behavioral-contract-tests.sh` - Scenario AY assertions and updated benchmark column pin
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin of Scenario AY and updated benchmark column pin
  - `docs/BENCHMARKS.md` - full-set 126,602 and core-six 35,962 restated; provenance anchor restated in the follow-up commit
  - `README.md` - rounded core-subset baseline ~36.0k
  - `FAQ.md` - rounded core-subset baseline ~36.0k
  - `CHANGELOG.md` - Unreleased Changed entry for the lifecycle and safety gates
  - `docs/tasks/TASK-2026-11-30-workflow-lifecycle-safety-gates.md` - this record
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `bash scripts/measure-tokens.sh --strict: BALANCED|2409|2425|PASS and LITE|1431|1450|PASS. bash scripts/measure-tokenizer-delta.sh --strict: TOKENIZER|BALANCED|cl100k_base|2429|2500|PASS, BALANCED|o200k_base|2419|2500|PASS, LITE|cl100k_base|1475|1500|PASS, LITE|o200k_base|1474|1500|PASS. bash scripts/measure-per-task-tokens.sh --strict: all six BASELINE rows PASS (fix 11396/10418, plan 21432/20454, ship 18231/17253 against 12861/24666/24761). bash scripts/measure-turbo-overhead.sh --strict: STRICT|plan|2.01|claim-window 1.00-2.60|PASS and STRICT|ship|2.01|claim-window 1.00-2.60|PASS. bash scripts/measure-ceremony-overhead.sh --strict: CEREMONY_GATE|PASS with all four checkpoint anchors OK and unchanged L2/L3 bands. /usr/bin/pwsh -NoProfile -File scripts/measure-ceremony-overhead.ps1 -Strict: CEREMONY_GATE|PASS. bash scripts/tests/run-behavioral-contract-tests.sh: Passed 967 | Failed 0. /usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1: Passed 954 | Failed 0. bash scripts/validate-references.sh . --strict: all references valid. bash scripts/validate-execution-control.sh --root . --strict: VALID|RECORDS=95|ROOT=. bash scripts/scan-staged-secrets.sh .: exit 0 with no findings after staging. bash scripts/check-changelog-entry.sh: CHANGELOG_GATE|PASS. git diff --check: clean.`
- **CI Evidence**: `N/A - local worktree only; the Windows PowerShell legs are left to Windows CI after a pull request.`
- **Review Evidence**: `N/A - awaiting independent reviewer audit before push.`
- **Commit Evidence**: `N/A before commit; the implementation commit and the docs-only provenance commit on branch fix/workflow-lifecycle-safety-gates are recorded after this record.`
- **Pull Request Evidence**: `N/A - no PR authorized.`
- **Release Evidence**: `N/A`
- **Blocker and Resume Condition**: `None`

- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 pass; AC-2 pass; AC-3 pass; AC-4 pass; AC-5 pass.`
- **Changed-File Summary**: `Separates post-merge reconciliation from confirmation-gated workspace mutations, makes non-interactive runtime profile switches a read-only no-op without a target flag, isolates the deliberate red test from live application changes, moves Phase 0 intake persistence to Phase 3 after human confirmation, and pins the four rules in both behavioral contract suites.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Awaiting independent review, DeepSeek Harness agent (lead), 2026-11-30 06:10 UTC`
