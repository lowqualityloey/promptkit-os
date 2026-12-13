# Scope Change Record: Move Test 36p removal-recipe source from README.md to QUICKSTART.md

## 1. Identity and Approval Boundary

- **Record Type**: `Scope Change Record`
- **Scope Change ID**: `SCOPE-2026-12-13-TASK-2026-12-13-913-modularize-checkpoint-001`
- **Task ID**: `TASK-2026-12-13-913-modularize-checkpoint`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/913`
- **Proposer / Actor**: `Field Engineer (external coding session), on maintainer instruction`
- **Created**: `2026-12-13 00:44 UTC`
- **Approval Boundary**: `Explicit maintainer approval in the pre-merge fix instruction for PR #918; implementation limited to the files named in Section 2`

> Create this record before changing the task objective, in-scope files, acceptance criteria, dependencies, non-goals, risk, or verification condition. Do not silently rewrite the original Task Record.

## 2. Proposed Change

- **Reason or Discovery**: `The #913 audit fix restored the +22-line blockquoted removal recipe in README.md so init-safety Test 36p could find 5 commands. That duplicates the canonical removal guide in QUICKSTART.md (## Removing PromptKit OS, line 251) and undoes the #912 fast-path simplification. The recipe has one canonical home after #912; the test should read it there.`
- **Current Task Value**: `README.md carries a duplicated blockquoted removal recipe (+22 lines, Bash and PowerShell fences); Test 36p in both init-safety suites extracts the recipe from README.md's blockquoted bash fence; QUICKSTART.md is untouched; no Scope Change Record exists.`
- **Proposed Value**: `README.md returns to zero diff against origin/main e5fdab4. Test 36p in both init-safety suites extracts the Bash and PowerShell removal recipes specifically from the ## Removing PromptKit OS section of QUICKSTART.md, keeping every existing assertion and fixture behavior. QUICKSTART.md stays untouched.`
- **Affected Objective**: `None. The #913 objective (modularize workflows/checkpoint.md, keep normative rules inline, preserve every assertion) is unchanged.`
- **Affected Files or Artifacts**: `README.md (revert), scripts/tests/run-init-safety-tests.sh, scripts/tests/run-init-safety-tests.ps1, docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.md, CHANGELOG.md, docs/BENCHMARKS.md (Section 11 provenance split only), docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.scope-001.md (new)`
- **Affected Acceptance Criteria**: `AC-913-9 (audit fix) verification source changes from README.md to QUICKSTART.md; no criterion is dropped or weakened`
- **Affected Dependencies**: `None. QUICKSTART.md already holds the canonical recipe with no edits required.`
- **New or Changed Non-Goals**: `None. #914/#915 remain untouched; merge, tag, release, and issue closure remain out of scope.`
- **Risk / Estimate Impact**: `Low. Extraction must be scoped to the Removing section so no other fence matches; both suites re-run in full in Bash and PowerShell before push.`
- **Changed Verification Condition**: `Test 36p passes against QUICKSTART.md in both shells; README.md shows zero diff against origin/main; fresh exact-head CI on the new PR head passes.`

## 3. Impact and Disposition

- **Disposition**: `Scope expansion`
- **Independent Work Discovered**: `None`
- **Required Human Confirmation**: `Not required with rationale: the maintainer instruction for this pass is the explicit approval for exactly this expansion`
- **Required New Task Record**: `N/A`
- **Block Until Resolved**: `No`

A scope expansion requires explicit Human Confirmation or a separate Task Record before implementation continues. If neither is available, the current task remains `blocked` or `checkpoint_due`.

## 4. Approval and Evidence

- **Decision**: `Approved`
- **Approver**: `maintainer (lowqualityloey), via the pre-merge fix instruction in this thread`
- **Decision Timestamp**: `2026-12-13 00:44 UTC`
- **Approval Evidence**: `Maintainer instruction: Hold merge on PR #918 and apply these pre-merge fixes, including the Scope Change Record requirement and the Test 36p move to QUICKSTART.md`
- **Related Checkpoint**: `N/A`
- **Related Handoff**: `N/A`
- **Branch / Revision**: `refactor/913-modularize-checkpoint at c350c3a4490469cb0c8c8e0f1440f4dda78493b0 before this change`
- **Verification Plan or Result**: `Plan: revert README.md, retarget Test 36p in both suites, run both init-safety suites and the full gate set in both shells, push, fresh exact-head CI, adversarial audit. Result recorded in the Task Record after execution.`
- **Blocker and Resume Condition**: `None`

## 5. Resolution

- **Previous Task State**: `in_progress / awaiting_review`
- **Resulting Task State**: `in_progress / awaiting_review (unchanged)`
- **Task Record Updated**: `docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.md (Scope Change Records field and changed-file inventory)`
- **New Task / Exception Links**: `None`
- **Changed Scope Summary**: `Accepted: Test 36p reads the canonical QUICKSTART.md removal recipe; README.md duplication reverted.`
- **Next Action**: `Completed: README.md reverted to zero diff and Test 36p retargeted to QUICKSTART.md in both suites (head c8cd003, exact-head CI 49053266659 passed 12/12). Remaining: await fresh exact-head CI on the record-cleanup head, human review, and separate maintainer merge authorization for PR #918.`
- **Recorded By and Timestamp**: `Field Engineer (external coding session), 2026-12-13 00:44 UTC`
