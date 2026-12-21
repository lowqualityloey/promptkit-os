# Task Record: W2.1a Offline Real-World Baseline
<a id="TASK-2026-12-20-w2-1a-offline-real-world-baseline"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-20-w2-1a-offline-real-world-baseline`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `Maintainer W2.1 review authorization and refinements in the active Freebuff session on 2026-12-20 (W2.1a offline implementation only; baseline c4749502dbe13b672dffc64b52b6b4fd30e34435; confirmed roadmap titles from that message; original plan attachment was not available to this session).`
- **Owner / Actor**: `Maintainer @lowqualityloey (task owner and approver); Freebuff Buffy (offline implementation, verification, report, and review-patch preparation)`
- **Execution Scope**: `Isolated worktree .git/w2-1a detached at verified baseline c4749502dbe13b672dffc64b52b6b4fd30e34435; uncommitted patch only; original checkout preserved at 076d200 with its four unrelated mode-only modifications.`
- **Approval Boundary**: `Maintainer authorized W2.1a offline implementation only with the seven listed refinement groups. No W2.1b live observations, paid model sessions, API credentials, W2.2/W2.3 implementation, Wave 3 redesign, junction remediation, or release work. Stop before commit, push, issue mutation, PR creation, tagging, or publishing; issue #607 stays open until its actual acceptance criteria are satisfied.`
- **Authorization Checkpoint Reference**: `None - direct maintainer authorization in the active Freebuff session on 2026-12-20; no AUTHZ identifier was assigned and none is invented.`
- **Created**: `2026-12-20 17:50 UTC`

## Boundaries
- **Objective**: Deliver an offline, shared-engine W2.1a real-world baseline measurement for Task Record corpus, reconciliation/lifecycle, progressive context read chains, and recorded host-session analysis, with deterministic fixtures, dual-shell parity, documentation, a proposed roadmap, and an uncommitted review patch.
- **In Scope**:
  - `scripts/measure-w2-baseline.mjs`, `scripts/measure-w2-baseline.sh`, `scripts/measure-w2-baseline.ps1`
  - `scripts/tests/run-w2-baseline-tests.sh`, `scripts/tests/run-w2-baseline-tests.ps1`
  - `scripts/tests/fixtures/w2-baseline/`
  - `.github/workflows/ci.yml`
  - `docs/BENCHMARKS.md`, `docs/BENCHMARK-METHODOLOGY.md`
  - `docs/internal/2026-12-20-w2-1-real-world-baseline.md`
  - `docs/roadmaps/engineering-effectiveness-maintainability-roadmap.md`
  - `docs/tasks/TASK-2026-12-20-w2-1a-offline-real-world-baseline.md`
  - `CHANGELOG.md`
- **Explicit Non-Goals**:
  - No W2.1b live observations, paid model sessions, or API credentials.
  - No W2.2 (#793/#600) or W2.3 (#214) implementation.
  - No Wave 3 UX/governance redesign, junction remediation, or release work.
  - No commit, push, issue mutation, PR creation, tag, or publish.
  - No modification of existing measured inputs or existing strict gate logic.
  - No invention of historical approvals, AUTHZ IDs, or unavailable source attachment content.
- **Dependencies**: `Verified baseline c4749502dbe13b672dffc64b52b6b4fd30e34435; Node ESM runtime; Git; Bash and PowerShell 7 for parity; Python 3 and tiktoken optional for tokenizer category; existing repository gates and fixtures.`
- **Risk**: `Medium` - benchmark interpretation, Git topology/shallow-history handling, and new wrappers could mislead if conventions, UNMEASURED categories, or parity were wrong; mitigated with pinned strict checks, explicit topology/UNMEASURED output, shared fixtures, and dual-shell tests.
- **Verification Condition**: `Pinned corpus, lifecycle, and read-chain strict checks pass in Bash and PowerShell; fixture/parity suites pass both shells; affected existing dual-shell gates pass; independent audit is run once and worthwhile findings are fixed and rechecked.`

## Acceptance Criteria
- [x] **AC-1**: Offline engine and wrappers measure the pinned baseline corpus, lifecycle/W1.2-W1.5 sample, and illustrative read chains with separate raw/normalized bytes, proxy/tokenizer/observed categories, and explicit UNMEASURED indicators.
  - **Result**: `Pass`
  - **Evidence**: `Pinned --strict runs for corpus/lifecycle/read-chain pass (18/10/13 checks, 0 failures) in Bash and PowerShell; W1 sample reproduces 8 PRs, 13 commits, 13 AUTHZ checkpoints.`
- [x] **AC-2**: Deterministic shared fixtures cover CRLF raw/normalized separation, lifecycle categories/topology/shallow history, read-chain apertures, tokenizer-off, session parsing, failure exits, and wrapper parity.
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-w2-baseline-tests.sh: 232 passed / 0 failed; scripts/tests/run-w2-baseline-tests.ps1: 224 passed / 0 failed.`
- [x] **AC-3**: Methodology, benchmark summary, detailed report, proposed roadmap, CHANGELOG, and CI scheduling document the work while keeping #607 open and existing gates/anchor unchanged.
  - **Result**: `Pass`
  - **Evidence**: `Docs and CI edits prepared; existing static figures and 7508b3c anchor unchanged; pinned full-corpus job gated to schedule/workflow_dispatch.`
- [ ] **AC-4**: Maintainer review and acceptance of the uncommitted patch, SHA-256, inventory, runtime/CI overhead, and independent audit.
  - **Result**: `Pending`
  - **Evidence**: `Independent source reviews completed; the second review's HOLD authorized one targeted correction pass and the third review's narrow pass authorized the final two lifecycle fixes and aggregate coverage categories. All applied within the W2.1a scope: landed PR identity and file scope computed first-parent-to-merge independently of merge-base availability (depth-two shallow regression proves the visible merge and its landed Task Record file stay counted with missing ancestry disclosed); synced-branch ancestry no longer falsely marked incomplete (complete-history regression fixture); aggregate session usage coverage categorized complete/partial/absent with permanent basic-fixture assertions; prior corrections (canonical Task Record detection, strict usage validation, field-aware policy-null, terminology) preserved. Reverified: Bash 147/0, PowerShell 140/0, pinned corpus 18/18, lifecycle 10/10, read-chain 13/13, byte-identical dual-shell parity; corrected pinned topology establishes 172 PRs / 547 branch commits with 166 shallow-cut + 3 merge-base-unavailable disclosures and 0 false incompletes. Regenerated patch, SHA-256, and inventory delivered outside the patch for maintainer review; no commit, push, PR, issue mutation, tag, or release.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - Gated Mode; W2.1a offline implementation and uncommitted review-patch preparation authorized directly by maintainer @lowqualityloey on 2026-12-20; stop before commit, push, issue mutation, PR creation, tagging, or publishing.`
- **Authorization Checkpoint Reference**: `None - no AUTHZ identifier assigned in the W2.1a authorization.`
- **Soft Checkpoint**: `After shared engine, wrappers, fixtures, dual-shell tests, documentation, roadmap, and CI edits pass local checks`
- **Hard Checkpoint**: `Before delivery: pinned dual-shell baseline checks, fixture tests, affected gates, and independent audit findings resolved; stop before commit/push/PR.`
- **Event-Driven Checkpoints**: `Any failing gate, Bash/PowerShell divergence, pinned baseline mismatch, shallow/topology handling error, or audit finding`
- **Stop Conditions**: `Failing verification gate; missing approval; audit finding requiring decision; human review boundary; stop before commit, push, issue mutation, PR creation, tagging, or publishing`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts. Local runtime observations vary with host load and are not a performance guarantee.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-20 17:50 UTC`
- **Current Actor**: `Maintainer @lowqualityloey (reviewer/approver); Freebuff Buffy (implementation and verification complete)`
- **Next Action**: `Maintainer reviews the uncommitted patch, SHA-256, exact file inventory, before/after results, runtime/CI overhead, and independent audit; stop before commit, push, issue mutation, PR creation, tagging, or publishing.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-20 17:50 UTC` | `Freebuff Buffy` | `Created from W2.1a authorization and confirmed refinements` | `Baseline c4749502dbe13b672dffc64b52b6b4fd30e34435` |
| `planned` | `in_progress` | `2026-12-20 17:50 UTC` | `Freebuff Buffy` | `Started offline implementation in isolated worktree` | `Worktree .git/w2-1a` |
| `in_progress` | `awaiting_review` | `2026-12-20 17:50 UTC` | `Freebuff Buffy` | `Offline implementation and local validation complete; awaiting independent review` | `Uncommitted patch and report prepared` |
| `awaiting_review` | `in_progress` | `2026-12-21 09:50 UTC` | `Quill (Perch operator)` | `Independent source review HOLD verdict; one authorized targeted correction pass resumed implementation within the existing W2.1a scope` | `Bash 130/0, PowerShell 123/0, pinned 18/18 + 10/10 + 13/13, byte-identical parity; regenerated 45-file patch pending maintainer review` |
| `in_progress` | `awaiting_review` | `2026-12-21 09:50 UTC` | `Quill (Perch operator)` | `First authorized correction pass complete; back to review` | `45-file patch regenerated` |
| `awaiting_review` | `in_progress` | `2026-12-21 10:40 UTC` | `Quill (Perch operator)` | `Third-review narrow pass resumed: landed PRs preserved under shallow history, synced-branch false-incomplete removed, aggregate usage coverage added` | `Bash 147/0, PowerShell 140/0, pinned 172 PRs preserved with honest shallow-cut disclosure; 45-file scope unchanged` |
| `in_progress` | `awaiting_review` | `2026-12-21 10:40 UTC` | `Quill (Perch operator)` | `Third-review narrow pass complete; back to review` | `Regenerated patch` |
| `awaiting_review` | `in_progress` | `2026-12-21 12:10 UTC` | `Quill (Perch operator)` | `Fourth-review surgical pass resumed: boundary-aware shallow classification (worktree-safe shallow file + ancestor reachability), absent coverage rule for zero usage-bearing responses, three-clone same-topology regression` | `Bash 169/0, PowerShell 162/0; pinned 166 boundary-ancestor + 3 unavailable = 169 independently re-verified with direct git merge-base checks; 45-file scope unchanged` |
| `in_progress` | `awaiting_review` | `2026-12-21 12:10 UTC` | `Quill (Perch operator)` | `Fourth-review surgical pass complete; back to review` | `Regenerated patch` |
| `awaiting_review` | `in_progress` | `2026-12-21 13:40 UTC` | `Quill (Perch operator)` | `Fifth-review surgical pass resumed: target-relative absolute shallow-path resolution with explicit unreadable failure; boundary relevance excludes shared older ancestry (ancestor of both p1 and merge base); eight-category permanent shallow regression in both shells` | `Bash 187/0, PowerShell 180/0; corrected pinned evidence: 3 incomplete (PRs 651/652/656 merge-base-unavailable) + 169 complete; previous 166 shallow-cut classifications were shared older ancestry, not forced back; 45-file scope unchanged` |
| `in_progress` | `awaiting_review` | `2026-12-21 13:40 UTC` | `Quill (Perch operator)` | `Fifth-review surgical pass complete; back to review` | `Regenerated patch` |
| `awaiting_review` | `in_progress` | `2026-12-21 15:20 UTC` | `Quill (Perch operator)` | `Sixth-review narrow correction resumed: boundary test replaced with measured-history membership (boundary inside p1..p2 but not p1 truncates; unrelated main-side boundaries outside p1..p2 never do); redundant ancestry queries and unused parameters removed; three permanent dual-shell regression fixtures` | `Bash 210/0, PowerShell 203/0; reviewer reproduction (unrelated 7-commit branch, depths 4/5) stays complete matching the complete clone; pinned topology recalculated unchanged (3 incomplete PRs 651/652/656 + 169 complete); 45-file scope unchanged` |
| `in_progress` | `awaiting_review` | `2026-12-21 15:20 UTC` | `Quill (Perch operator)` | `Sixth-review narrow correction complete; back to review` | `Regenerated patch` |
| `awaiting_review` | `in_progress` | `2026-12-21 16:40 UTC` | `Quill (Perch operator)` | `Seventh-review bounded correction resumed: contradictory unreadable-history state assignment fixed; synced-branch genuine-truncation regression added in both shells (reviewer topology reproduced exactly: complete 7/complete, depth-5 4/shallow-cut, depth-4 3/shallow-cut, depth-2 unavailable); linear depth-four fixture tightened to complete/0; mutation proof confirms both suites fail when boundaryTruncatesBranch is disabled` | `Bash 232/0, PowerShell 224/0; pinned corpus 18/18, lifecycle 10/10 (3 incomplete PRs 651/652/656 + 169 complete, unchanged), read-chain 13/13; parity byte-identical all six modes; membership algorithm and 45-file scope unchanged` |
| `in_progress` | `awaiting_review` | `2026-12-21 16:40 UTC` | `Quill (Perch operator)` | `Seventh-review bounded correction complete; back to review` | `Regenerated patch` |

## Authorization Checkpoints
No AUTHZ checkpoint identifier was assigned in the W2.1a offline authorization. The maintainer authorized W2.1a offline implementation directly in the active Freebuff session on 2026-12-20. This record does not create or infer any historical approval or AUTHZ identifier.

## Evidence and Completion
- **Changed Files**:
  - `scripts/measure-w2-baseline.mjs` - shared Node ESM offline measurement engine
  - `scripts/measure-w2-baseline.sh` - Bash forwarder
  - `scripts/measure-w2-baseline.ps1` - PowerShell forwarder
  - `scripts/tests/run-w2-baseline-tests.sh` - Bash fixture/parity tests (130 checks)
  - `scripts/tests/run-w2-baseline-tests.ps1` - PowerShell fixture tests (123 checks)
  - `scripts/tests/fixtures/w2-baseline/` - 33 shared fixture files: `mini-repo/` (19 files: `PROMPTKIT.md`, `docs/STATE.md`, `docs/tasks/TASK-2026-01-01-alpha.md`, `docs/tasks/TASK-2026-01-01-alpha.scope-1.md`, `docs/tasks/TASK-2026-01-02-beta.md`, `docs/tasks/TASK-2026-01-03-gamma.md`, `docs/tasks/TASK-not-canonical-fixture-name.md`, `examples/nested-task-records/docs/tasks/TASK-2026-01-01-nested.md`, `protocols/code-quality-gate.md`, `protocols/context-economy.md`, `scripts/tests/fixtures/ce-capture/ce-escalation/src/auth/session.ts`, `templates/agent-directive-lite-template.md`, `templates/agent-directive-template.md`, `templates/pull-request-template.md`, `workflows/commit.md`, `workflows/fix.md`, `workflows/pr.md`, `workflows/route.md`, `workflows/ship.md`), `sessions/{basic,no-usage,partial-usage,unmeasured-read}/session.jsonl`, and `invalid-sessions/{array,null,scalar,unsupported-event,bad-step-update,bad-usage-array,negative-tokens,fractional-tokens,unsafe-tokens,unknown-usage-field}.jsonl`
  - `.github/workflows/ci.yml` - fixture tests in full code lanes and scheduled/manual pinned baseline job
  - `docs/BENCHMARKS.md` - W2.1a summary section; banner anchor unchanged
  - `docs/BENCHMARK-METHODOLOGY.md` - W2.1a methodology section
  - `docs/internal/2026-12-20-w2-1-real-world-baseline.md` - detailed report
  - `docs/roadmaps/engineering-effectiveness-maintainability-roadmap.md` - proposed roadmap
  - `docs/tasks/TASK-2026-12-20-w2-1a-offline-real-world-baseline.md` - this record
  - `CHANGELOG.md` - Unreleased entry
- **Scope Change Records**: `None - all changes stay within the authorized W2.1a scope; no Scope Change Record is created.`
- **Checkpoint Records**: `None - Level 2 Lite Task Record; soft/hard checkpoints are recorded in Execution Policy.`
- **Handoff Records**: `None`
- **Verification Evidence**: `Final checks pass after the authorized correction passes: fixture suites Bash 187/0 and PowerShell 180/0; pinned corpus 18/18, lifecycle 10/10, read-chain 13/13 strict checks PASS in both wrappers at c474950, with byte-identical Bash/PowerShell outputs for corpus, lifecycle, read-chain tokenizer-auto, and session directory; shallow-boundary classification is now target-relative and boundary-relevant (absolute shallow-file resolution against the target repo; a boundary truncates a PR only when it reaches the merge or a branch commit while not being shared older ancestry; unreadable boundary metadata fails explicitly): corrected pinned evidence is 3 incomplete branch measurements (merge-base-unavailable PRs 651, 652, 656, confirmed unavailable, not guessed complete) and 169 complete PR measurements, with the previous 166 shallow-cut classifications identified as shared older ancestry and not forced back; permanent eight-category shallow regression (inside/outside parity, complete history, older shared boundary, branch-exclusive truncation, unavailable merge base with landed PR retained, base different from first parent, linked worktree, unreadable metadata) passes in both shells; zero usage-bearing responses classify as absent regardless of eligible count, with permanent dual-shell coverage assertions; corrected pinned lifecycle establishes 172 PRs / 547 branch commits with all identifiable PRs preserved and unchanged event totals (270 record-change events, 11 dedicated PRs, 75 implementation PRs); corrected field-aware null rule recalculates pinned required slots to 4,621 substantive / 830 policy-null; strict reference validation and execution-control validation (VALID|RECORDS=141) PASS in both shells; behavioral contracts, token budgets, per-task, ceremony, tokenizer-delta, Turbo, benchmark task cards/tests, math labels, workflow invocation, CI classification (PowerShell 109/0), execution-control fixtures, token-budget tests, changelog gate, git diff --check, and Bash/PowerShell syntax checks PASS.`
- **CI Evidence**: `N/A - stop before commit and push; no CI run was triggered. The new pinned job is scheduled/manual only and was not executed.`
- **Review Evidence**: `Independent audit completed once; actionable findings fixed and rechecked. Independent source review completed with a HOLD verdict authorizing one targeted correction pass within the existing scope; corrections applied and reverified (landed PR first-parent-to-merge attribution with unrelated-main-file regression; canonical docs/tasks/ Task Record detection with permanent positive/negative fixtures; strict session usage validation and eligible/usage-bearing coverage categories; bounded field-aware policy-null classification; source-blob vs excerpt byte and read-unit vs content-coverage terminology). Maintainer review remains pending.`
- **Commit Evidence**: `N/A - stop before commit per W2.1a authorization; no commit created.`
- **Pull Request Evidence**: `N/A - no PR created.`
- **Release Evidence**: `N/A - no release action, tag, publish, deployment, or release preparation performed.`
- **Blocker and Resume Condition**: `None - ready for independent review. Resume only with explicit maintainer authorization after review; stop before commit, push, issue mutation, PR creation, tagging, or publishing.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pending maintainer review (independent audit completed once and findings fixed/rechecked).`
- **Changed-File Summary**: `45 files total: 4 modified tracked files (.github/workflows/ci.yml, CHANGELOG.md, docs/BENCHMARK-METHODOLOGY.md, docs/BENCHMARKS.md); 3 new docs (report, roadmap, this Task Record); 3 new engine/wrapper files; 2 fixture/parity test suites; 33 shared fixture files (19 mini-repo, 4 session, 10 invalid-session). The original 38-file patch grew by the 7 correction-pass fixtures only; no tracked file outside this inventory is touched. Existing measured inputs and strict gates unchanged; 7508b3c benchmark anchor unchanged.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Pending maintainer review; record created 2026-12-20 17:50 UTC.`
