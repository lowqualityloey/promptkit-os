# Task Record: Issue #885 — Explicit docs-drift coverage in `pk:doctor`

<a id="TASK-2026-12-06-885-docs-drift-coverage"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-06-885-docs-drift-coverage`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/885`; `workflows/doctor.md`; `docs/specs/issue-547-pk-doctor.md`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch fix/885-docs-drift-coverage, based on origin/main b65f0ed for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation and verification, plus a push of the existing PR #887 branch and a CI watch, authorized by the owner on 2026-12-06. Merge, tag, release, and issue closure are not authorized; final merge remains the owner's decision.`
- **Created**: `2026-12-06 04:00 UTC`

## Boundaries
- **Objective**: `Replace the docs-drift bare OK with explicit coverage over all ten required shared projection fields: OK(N/N) only at full concrete agreement, PARTIAL(n/N) naming every missing or placeholder field and the store that lacks it, DIVERGED(<compared>/N: fields) naming every disagreement with compared = matched + diverged so full coverage is not understated, and preserved INCOMPLETE and SKIP behavior for zero-comparable cases. Emit coverage=<compared>/N in every docs-drift detail, carry coverage=0/10 on every early SKIP, keep PARTIAL advisory by default, and fail it under --strict and --release.`
- **In Scope**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `workflows/doctor.md`
  - `docs/specs/issue-547-pk-doctor.md`
  - `docs/BENCHMARKS.md` (separate maintenance commit for the measured full-set token restatement)
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-06-885-docs-drift-coverage.md`
- **Explicit Non-Goals**:
  - `No redesign or migration of the Execution State schema, the Task Record schema, or the STATE.md 3A projection.`
  - `No change to the #550/#553 handoff precedence contract or to any other doctor row.`
  - `No weakening or deletion of an existing fixture; the restored N2 --fix scenario stays in the PowerShell twin.`
  - `No change to the ten required fields or their classes: machine, prose, level, and the Owner / Current Actor to Current Actor asymmetric label mapping stay as shipped.`
  - `No claim that partial coverage is healthy under strict release evidence; --strict and --release fail it.`
  - `No merge, tag, release, or issue closure. The owner authorized this branch's push and the PR #887 CI watch; merge remains unauthorized.`
  - `No AI attribution in commits.`
- **Dependencies**: `Issue #885; the existing #547 docs-drift contract; #824 asymmetric-label hints; #671 prose normalization; #668 ceremony-level normalization. No new runtime or package dependency.`
- **Risk**: `A previously green docs-drift row can now report PARTIAL when a projection or Task Record omits required fields. DIVERGED now reports the full compared count rather than the match count, so a fully populated record with one mismatch is not misreported as 9/10 coverage. Default mode stays advisory so this change does not break ordinary installs, while --strict and --release turn the same state into a deliberate failure. The ten-field scan is shared across both shells and covered by matching fixtures.`
- **Verification Condition**: `Both doctors classify the same ten fields with identical verdicts and exit codes for the same fixture; both 70-case suites cover 1/N, 2/N, 4/N, 10/10 single-divergence, early-SKIP coverage=0/10, missing and placeholder gaps, and strict/release exits; the documentation states the compared/matched/diverged contract; and every repository gate exits 0.`

## Acceptance Criteria
- [x] **AC-1**: Both `check-doctor` twins classify all ten required shared fields and emit `OK(N/N)` only when every field is concrete and agrees.
  - **Result**: Complete
  - **Evidence**: `scripts/check-doctor.sh` and `scripts/check-doctor.ps1` share the same ten-row field table and gap precedence. A concrete disagreement emits `DIVERGED(<compared>/N: <fields>)`, where `compared` counts every concrete pair examined and the detail carries `coverage`, `matched`, and `diverged`; a missing or placeholder field emits `PARTIAL(n/N)` naming the field and the store that lacks it; a concrete 3A against a record with no canonical headers stays `INCOMPLETE(no comparable labels)`; zero comparable fields stay `SKIP`.
- [x] **AC-2**: Every docs-drift detail carries `coverage=n/N`; `PARTIAL` is advisory by default and fails under `--strict` and `--release`.
  - **Result**: Complete
  - **Evidence**: Both twins add a `coverage=<compared>/N` segment to every docs-drift detail; every early-return `SKIP` path adds `coverage=0/10` while keeping its status token unchanged, and `DIVERGED` details add `matched` and `diverged`. PARTIAL exits 0 by default and 1 under `--strict` or `--release`; the existing failure states keep exiting 1. Fixtures assert both exit paths in both shells.
- [x] **AC-3**: Both fixture suites cover 0/N, 1/N, missing and placeholder partials, diverged fields, 10/10, and strict/release failure.
  - **Result**: Complete
  - **Evidence**: The N3 scenarios cover 1/10, 2/10, all-placeholder, 4/10 divergence with asymmetric hints, prose-reflow partial, ceremony-vocabulary partial, and 3/10 ceremony divergence. N20 covers the 10/10 OK, a fully populated 10/10 record with one Next Action divergence as DIVERGED(10/10) with matched=9/10 and diverged=1, a missing Start Time header as PARTIAL(9/10) at exit 0 and exit 1 under each strict flag, and a placeholder Start Time as PARTIAL(9/10). N21 covers missing STATE.md, a non-canonical Task ID, and an unusable record path, each asserting coverage=0/10. Both 70-case suites pass.
- [x] **AC-4**: The docs-drift contract and release evidence wording are documented, with one Unreleased CHANGELOG entry.
  - **Result**: Complete
  - **Evidence**: `workflows/doctor.md` documents OK(N/N), PARTIAL(n/N), DIVERGED(<compared>/N: fields) with coverage/matched/diverged, INCOMPLETE, SKIP, early-SKIP coverage=0/N, the PARTIAL exit behavior, and the completion criteria. `docs/specs/issue-547-pk-doctor.md` carries the ten-field compared/matched/diverged contract. `CHANGELOG.md` has one `### Fixed` bullet under `## [Unreleased]` and no duplicate Unreleased headings.
- [x] **AC-5**: All repository gates pass locally without an out-of-scope change.
  - **Result**: Complete
  - **Evidence**: See the verification table. `docs/BENCHMARKS.md` is a separate maintenance commit because the workflow prose changed the measured full-set token total from 134,954 to 135,097 (+143; 134,582 to 135,097, +515, across #885).

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Two batches: the original implementation; then the review fixes (coverage semantics, early SKIP coverage, 10/10 single-divergence and early-SKIP fixtures, contract updates), the benchmark restatement, this record, and the authorized push and CI watch.`
- **Soft Checkpoint**: `After both doctor suites and both behavioral-contract suites pass.`
- **Hard Checkpoint**: `Before committing the benchmark restatement, so its anchor matches the measured implementation commit.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture stops the work rather than being relaxed.`
- **Stop Conditions**: `A gate that cannot pass without weakening a rubric; any request to merge, tag, release, or close an issue.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations, and only the executed commands and their output are evidence.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-06 04:00 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `None — PR #887 merged to main (ae64129) and issue #885 closed; eligible for v2.11.0 release evaluation.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-06 04:00 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-06 04:05 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-06 04:20 UTC` | `DeepSeek Harness agent (lead)` | `All acceptance criteria satisfied; gate table green` | `103dbde`, `559651d` |
| `awaiting_review` | `in_progress` | `2026-12-06 07:06 UTC` | `DeepSeek Harness agent (lead)` | `Owner review found early-SKIP coverage, DIVERGED compared-count, and Task Record gaps` | `PR #887`, run `47617812735` |
| `in_progress` | `awaiting_review` | `2026-12-06 07:25 UTC` | `DeepSeek Harness agent (lead)` | `Coverage semantics, early-SKIP details, both 70-case suites, docs, and benchmark restatement complete` | `d4cbe1a`, `32c21f9` |
| `awaiting_review` | `completed` | `2026-12-06 07:57 UTC` | `lowqualityloey (human owner)` | `PR #887 merged to main (ae64129) after 12/12 CI green at 02abcf8; issue #885 closed` | `PR #887 (ae64129), CI run #1521 (47623272194), main run #1522 (47625397901), issue #885` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `workflows/doctor.md`
  - `docs/specs/issue-547-pk-doctor.md`
  - `docs/BENCHMARKS.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-12-06-885-docs-drift-coverage.md`
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `First soft checkpoint after both doctor suites (69/69 each) and both behavioral-contract suites (1,205/0 each) passed; first hard checkpoint before the original benchmark commit at anchor 103dbde and 134,954 tok. Review-fix soft checkpoint after both doctor suites (70/70 each) passed; review-fix hard checkpoint before the benchmark commit at anchor d4cbe1a and 135,097 tok.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local Bash and PowerShell 7 gates passed on 02abcf8 (doctor 70/70 both shells, behavioral contract 1205/0 both shells, references, workflow invocation, tokens BALANCED=2383 LITE=1440, changelog, execution-control, git diff --check), and PR #887 run #1521 (47623272194) passed 12/12. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 70 \| Failed: 0 \| Skipped: 0`, exit 0 |
| Doctor fixtures (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 70 \| Failed: 0 \| Skipped: 0`, exit 0 |
| Behavioral contract (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1205 \| Failed: 0`, exit 0 |
| Behavioral contract (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1205 \| Failed: 0`, exit 0 |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| Reference validation (PowerShell) | `pwsh -NoProfile -File scripts/validate-references.ps1 . -Strict` | exit 0, all references valid |
| Workflow invocation manifest (Bash) | `bash scripts/validate-workflow-invocation.sh --root .` | `invocation-manifest\|result\|PASS\|manifest and workflows agree` |
| Workflow invocation manifest (PowerShell) | `pwsh -NoProfile -File scripts/validate-workflow-invocation.ps1 -Root .` | `invocation-manifest\|result\|PASS\|manifest and workflows agree` |
| Token budgets (Bash) | `bash scripts/measure-tokens.sh --strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Token budgets (PowerShell) | `pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Changelog entry | `bash scripts/check-changelog-entry.sh --base origin/main --head HEAD` | `CHANGELOG_GATE\|PASS\|behavior-surface changes carry a CHANGELOG.md entry` |
| Execution control | `bash scripts/validate-execution-control.sh --root . --strict` | `VALID\|RECORDS=107\|ROOT=.`, exit 0 |
| Execution control (PowerShell) | `pwsh -NoProfile -File scripts/validate-execution-control.ps1 --root . --strict` | `VALID\|RECORDS=107\|ROOT=.`, exit 0 |
| Whitespace | `git diff --check` | exit 0 |
- **CI Evidence**: `PR #887 run 47617812735 completed success (12/12 checks) on prior head d07eac3. The follow-up commits d4cbe1a and 32c21f9 and this record are pushed together; the resulting PR #887 run is watched to green before the merge checkpoint. Post-merge reconciliation: final PR #887 head 02abcf8 passed CI run #1521 (47623272194) 12/12, and post-merge main push CI run #1522 (47625397901) on ae64129 passed.`
- **Review Evidence**: `Pre-merge note: Pending. Post-merge reconciliation: owner approved and merged PR #887 at ae64129 (2026-12-06 07:57 UTC).`
- **Commit Evidence**: `103dbde` (initial implementation), `559651d` (initial benchmark restatement), `d07eac3` (initial record), `d4cbe1a` (coverage semantics, early-SKIP details, fixtures, workflow and spec contract, CHANGELOG), `32c21f9` (benchmark anchor d4cbe1a and 135,097 tok restatement); `02abcf8` (final PR #887 Task Record commit); merged to `main` at `ae64129` (2026-12-06 07:57 UTC).
- **Pull Request Evidence**: [PR #887](https://github.com/lowqualityloey/promptkit-os/pull/887) on `fix/885-docs-drift-coverage` (`02abcf8`, `Refs #885`) — merged to `main` via merge commit `ae64129` (2026-12-06 07:57 UTC); issue `#885` closed at `2026-12-06T10:07:42Z`.
- **Release Evidence**: `N/A — pending v2.11.0 release evaluation (PR #887 merged to main at ae64129; not yet tagged or published).`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `Nine files across six commits: two doctor twins, two fixture suites, two contract documents, one token benchmark, one changelog entry, and this record.`
- **Completion Decision and Timestamp**: `Pre-merge: awaiting_review; DeepSeek Harness agent (lead); 2026-12-06 07:25 UTC. Post-merge completion: completed; PR #887 merged to main at ae64129 (2026-12-06T07:57:38Z), final PR CI run #1521 (47623272194) passed 12/12, main push CI run #1522 (47625397901) passed, and issue #885 closed (2026-12-06T10:07:42Z).`
- **Completion Exception**: `None.`
