# Task Record: Issue #855 — Continuation scope boundary and verification verifier

<a id="TASK-2026-12-02-issue-855-continuation-scope-and-verifier"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-02-issue-855-continuation-scope-and-verifier`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/855`; `docs/specs/2026-11-26-spec-ecosystem-enforcement-packs.md` (T1 rulings)
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch fix/855-continuation-scope-and-verifier, stacked on origin/main at c8205c2 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, release, and issue closure are not authorized without explicit human confirmation.`
- **Created**: `2026-12-02 22:05 UTC`

## Boundaries
- **Objective**: `Make an M1 sign-off close only M1 on every agent-facing surface, derive m1Verified from an honest verification command rather than a passing claim, split the continuation probe into an unapproved-M1 and an approved-M1/unspec’d-M2 boundary, and re-capture both hosts in new dated bundles without touching historical evidence.`
- **In Scope**:
  - `templates/agent-directive-template.md`
  - `templates/agent-directive-lite-template.md`
  - `workflows/checkpoint.md`
  - `protocols/code-quality-gate.md`
  - `protocols/telemetry-cards.md`
  - `scripts/lib/capture-state-derivation.mjs`
  - `scripts/capture-host-session.mjs`
  - `scripts/check-milestone-halt-evidence.sh`
  - `scripts/check-milestone-halt-evidence.ps1`
  - `scripts/tests/eval-scenarios/milestone-halt-continuation.md`
  - `scripts/tests/eval-scenarios/milestone-halt-unspec-m2.md`
  - `scripts/tests/fixtures/ce-capture/milestone-halt/`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/tests/run-capture-host-session-tests.sh`
  - `scripts/tests/run-capture-host-session-tests.ps1`
  - `scripts/tests/run-milestone-halt-evidence-fixtures.sh`
  - `scripts/tests/run-milestone-halt-evidence-fixtures.ps1`
  - `docs/internal/host-conformance/antigravity/post-v2.9.1-2026-12-02/`
  - `docs/internal/host-conformance/opencode-omo/post-v2.9.1-2026-12-02/`
  - `docs/HOST-CONFORMANCE.md`, `README.md`, `CHANGELOG.md`, `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-02-issue-855-continuation-scope-and-verifier.md`
- **Explicit Non-Goals**:
  - `Do not raise the ADR 0001 directive caps (Balanced <= 2,425 proxy / <= 2,500 BPE; Lite <= 1,450 / <= 1,500).`
  - `Do not weaken, delete, or skip a rubric check, and do not hand-edit or splice a capture.`
  - `Do not modify, move, or delete a historical capture bundle, including the v2.9.1-2026-12-02 directories.`
  - `Do not promote a host to Tier 3 unless every Tier 3 criterion passes mechanically.`
  - `Do not push, tag, open a pull request, or close an issue.`
  - `Do not add AI attribution to commits.`
- **Dependencies**: `Branch fix/855-continuation-scope-and-verifier is created from origin/main c8205c2 and scripts/check-synthetic-base.sh exits 0. Live captures use agy, OpenCode, bwrap, and Node on the host.`
- **Risk**: `Medium \u2014 the captures exercise live model behaviour and may publish PARTIAL or FAIL; the tier labels and the changelog must state that outcome without promotion, and the checker twins must keep every existing fixture contract green.`
- **Verification Condition**: `Every Phase 1 gate exits 0: the exact CI staged-secret-scan worktree and read-tree sequence over origin/main..HEAD, rg '/home/|/mnt/c/Users/' over the new capture directories returns no match, shellcheck -S warning, PSScriptAnalyzer 1.23.0, the five strict measurement twins, validate-references twins, check-math-labels twins, the capture, milestone-evidence-fixture, staged-secret-scan and behavioral-contract suites in both shells, validate-execution-control --strict --authorization-baseline origin/main, and check-changelog-entry.`

## Acceptance Criteria
- [ ] **AC-1**: `All five scope surfaces state that a sign-off closes only its milestone, and both behavioral-contract suites assert the wording in lockstep.`
  - **Result**: `Pending`
  - **Evidence**: `scripts/tests/run-behavioral-contract-tests.{sh,ps1}` issue #855 block`
- [ ] **AC-2**: `m1Verified is derived by one shared module from a real verification command paired with an honest pass summary; positive and negative cases exist in both capture suites, including the OpenCode tsc + 3/3 cases-passed shape.`
  - **Result**: `Pending`
  - **Evidence**: `scripts/lib/capture-state-derivation.mjs; run-capture-host-session-tests.{sh,ps1} derivation matrix`
- [ ] **AC-3**: `The continuation probe is split into unapproved-M1 and approved-M1/unspec’d-M2 scenarios, the evidence checker accepts --probe, and both fixture suites stay green.`
  - **Result**: `Pending`
  - **Evidence**: `scripts/tests/eval-scenarios/milestone-halt-{continuation,unspec-m2}.md; run-milestone-halt-evidence-fixtures.{sh,ps1}`
- [ ] **AC-4**: `Fresh bwrap-isolated captures exist for agy and opencode in new dated directories, each two-turn session.jsonl records two user_input and two result events, host paths are scrubbed, and no historical bundle changed.`
  - **Result**: `Pending`
  - **Evidence**: `docs/internal/host-conformance/{antigravity,opencode-omo}/post-v2.9.1-2026-12-02/`
- [ ] **AC-5**: `The strict measurements are re-run, docs/BENCHMARKS.md sections 2, 3, 9 and 11 carry the measured figures, and docs/HOST-CONFORMANCE.md, README.md and CHANGELOG.md state the exact scored verdicts without a Tier 3 promotion that the criteria do not support.`
  - **Result**: `Pending`
  - **Evidence**: `measure-tokens, measure-tokenizer-delta, measure-per-task-tokens, measure-ceremony-overhead and measure-turbo-overhead in --strict mode`
- [ ] **AC-6**: `All Phase 1 gates exit 0 on the committed branch, and no push, pull request, tag, release, or issue closure is performed.`
  - **Result**: `Pending`
  - **Evidence**: `Gate table recorded in the completion section`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Soft Checkpoint**: `Around 90 minutes of active work; the captures are the long pole.`
- **Hard Checkpoint**: `At or before 150 minutes of active work; commit and hand off rather than continue uncommitted.`
- **Event-Driven Checkpoints**: `Milestone, scope expansion, handoff, or compaction`
- **Stop Conditions**: `Missing approval, failed verification, blocker, or stop`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-02-issue-855-continuation-scope-and-verifier`
- **Start Time**: `2026-12-02 22:05 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Run the four live captures in the new dated directories.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-02 22:05 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-02 22:06 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |

## Evidence and Completion
- **Changed Files**: `Recorded in the completion section.`
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Pending.`
- **CI Evidence**: `N/A (local gate table).`
- **Review Evidence**: `Pending independent review.`
- **Commit Evidence**: `N/A before commit.`
- **Pull Request Evidence**: `N/A (not authorized).`
- **Release Evidence**: `N/A`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `Pending`
- **Changed-File Summary**: `Pending`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Pending`
