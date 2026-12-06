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
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, release, and issue closure are not authorized without explicit human confirmation.`
- **Created**: `2026-12-06 04:00 UTC`

## Boundaries
- **Objective**: `Replace the docs-drift bare OK with explicit coverage over all ten required shared projection fields: OK(N/N) only at full concrete agreement, PARTIAL(n/N) naming every missing or placeholder field and the store that lacks it, DIVERGED(n/N: fields) naming every disagreement, and preserved INCOMPLETE and SKIP behavior for zero-comparable cases. Emit coverage=n/N in every docs-drift detail for release evidence, keep PARTIAL advisory by default, and fail it under --strict and --release.`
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
  - `No push, pull request, tag, release, or issue closure.`
  - `No AI attribution in commits.`
- **Dependencies**: `Issue #885; the existing #547 docs-drift contract; #824 asymmetric-label hints; #671 prose normalization; #668 ceremony-level normalization. No new runtime or package dependency.`
- **Risk**: `A previously green docs-drift row can now report PARTIAL when a projection or Task Record omits required fields. Default mode stays advisory so this change does not break ordinary installs, while --strict and --release turn the same state into a deliberate failure. The ten-field scan is shared across both shells and covered by matching fixtures.`
- **Verification Condition**: `Both doctors classify the same ten fields with identical verdicts and exit codes for the same fixture; both suites cover 0/N, 1/N, missing and placeholder gaps, diverged fields, 10/10, and strict/release exits; the documentation states the new contract; and every repository gate exits 0.`

## Acceptance Criteria
- [x] **AC-1**: Both `check-doctor` twins classify all ten required shared fields and emit `OK(N/N)` only when every field is concrete and agrees.
  - **Result**: Complete
  - **Evidence**: `scripts/check-doctor.sh` and `scripts/check-doctor.ps1` share the same ten-row field table and gap precedence. A concrete disagreement emits `DIVERGED(n/N: <fields>)` naming every diverging field and asymmetric labels; a missing or placeholder field emits `PARTIAL(n/N)` naming the field and the store that lacks it; a concrete 3A against a record with no canonical headers stays `INCOMPLETE(no comparable labels)`; zero comparable fields stay `SKIP`.
- [x] **AC-2**: Every docs-drift detail carries `coverage=n/N`; `PARTIAL` is advisory by default and fails under `--strict` and `--release`.
  - **Result**: Complete
  - **Evidence**: Both twins add a `coverage=n/N` segment to every docs-drift detail. PARTIAL exits 0 by default and 1 under `--strict` or `--release`; the existing failure states keep exiting 1. Fixtures assert both exit paths in both shells.
- [x] **AC-3**: Both fixture suites cover 0/N, 1/N, missing and placeholder partials, diverged fields, 10/10, and strict/release failure.
  - **Result**: Complete
  - **Evidence**: The N3 scenarios cover the zero-match, one-match, all-placeholder, two-field divergence with asymmetric hints, prose-reflow partial, ceremony-vocabulary partial, and ceremony-level divergence cases. N20 covers the 10/10 OK, a missing Start Time header as PARTIAL(9/10) at exit 0 and exit 1 under each strict flag, and a placeholder Start Time as PARTIAL(9/10).
- [x] **AC-4**: The docs-drift contract and release evidence wording are documented, with one Unreleased CHANGELOG entry.
  - **Result**: Complete
  - **Evidence**: `workflows/doctor.md` documents OK(N/N), PARTIAL(n/N), DIVERGED(n/N: fields), INCOMPLETE, SKIP, the coverage detail, the PARTIAL exit behavior, and the completion criteria. `docs/specs/issue-547-pk-doctor.md` carries the ten-field coverage contract. `CHANGELOG.md` has one `### Fixed` bullet under `## [Unreleased]` and no duplicate Unreleased headings.
- [x] **AC-5**: All repository gates pass locally without an out-of-scope change.
  - **Result**: Complete
  - **Evidence**: See the verification table. `docs/BENCHMARKS.md` is a separate maintenance commit because the workflow prose changed the measured full-set token total from 134,582 to 134,954 (+372).

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `One batch: both doctors, both fixture suites, the doctor workflow and spec contract, the CHANGELOG entry, then the benchmark maintenance commit and this record.`
- **Soft Checkpoint**: `After both doctor suites and both behavioral-contract suites pass.`
- **Hard Checkpoint**: `Before committing the benchmark restatement, so its anchor matches the measured implementation commit.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture stops the work rather than being relaxed.`
- **Stop Conditions**: `A gate that cannot pass without weakening a rubric; any request to push, open a pull request, or close an issue.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations, and only the executed commands and their output are evidence.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-06 04:00 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Await owner review of the local commits; push, pull request, and issue closure remain unauthorized.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-06 04:00 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-06 04:05 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-06 04:20 UTC` | `DeepSeek Harness agent (lead)` | `All acceptance criteria satisfied; gate table green` | `103dbde`, `559651d` |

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
- **Checkpoint Records**: `Soft checkpoint after both doctor suites (69/69 each) and both behavioral-contract suites (1,205/0 each) passed. Hard checkpoint before the benchmark commit: the banner anchor was set to 103dbde and the measured total was confirmed at 134,954 tok.`
- **Handoff Records**: `None.`
- **Verification Evidence**:

| Gate | Command | Result |
| :--- | :--- | :--- |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 69 \| Failed: 0 \| Skipped: 0`, exit 0 |
| Doctor fixtures (PowerShell) | `pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 69 \| Failed: 0 \| Skipped: 0`, exit 0 |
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
- **CI Evidence**: `Not triggered. Pushing is not authorized in this session.`
- **Review Evidence**: `Pending.`
- **Commit Evidence**: `103dbde` (implementation: both doctors, both suites, workflow, spec, CHANGELOG), `559651d` (benchmark anchor and 134,954 tok restatement); this record ships in the following docs commit. Nothing is pushed.`
- **Pull Request Evidence**: `Not authorized.`
- **Release Evidence**: `Not authorized.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `Nine files across three commits: two doctor twins, two fixture suites, two contract documents, one token benchmark, one changelog entry, and this record.`
- **Completion Decision and Timestamp**: `awaiting_review; DeepSeek Harness agent (lead); 2026-12-06 04:20 UTC`
- **Completion Exception**: `None.`
