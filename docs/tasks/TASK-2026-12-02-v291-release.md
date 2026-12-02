# TASK-2026-12-02-v291-release

> Task record for the v2.9.1 release-preparation chain. Level 3 Controlled Work under the PromptKit adaptation profile.

## 1. Identity and Authority

- **Record Type**: `Task Record`
- **Record Form**: `Full`
- **Task ID**: `TASK-2026-12-02-v291-release`
- **Ceremony Level**: `Level 3 (Release-Critical)`
- **PromptKit Adaptation Profile**: `none`
- **Work Type**: `Release preparation (release evaluation, SemVer candidate, release notes, CHANGELOG cut, gate evidence)`
- **Specification**: `The v2.9.0 approved release chain (docs/releases/2026-12-01-v2.9.0-approved-release.md) plus issue #850 and pull requests #851 and #852, all merged to `origin/main` at `ec8de2ac7671a5bb9978386c7f62cf3f77698468`.`
- **Owner / Actor**: `Maintainer @lowqualityloey (release coordinator and task owner); DeepSeek Harness agent (lead) as executing actor; a separate independent agent files the QA Review Record.`
- **Execution Scope**: `The promptkit-os checkout on branch `release/v2.9.1-prep`, created from `origin/main` at `ec8de2a`, for the lowqualityloey/promptkit-os repository. Local commits only.`
- **Approval Boundary**: `The human coordinator authorized this release-preparation task in full. Creating the tag `v2.9.1`, pushing `release/v2.9.1-prep`, running `release-npm.yml`, publishing a GitHub Release, and filing the Approved Release Record are separate external actions that this task does not perform and does not authorize.`
- **Created**: `2026-12-02`

## 2. Objective and Boundaries

- **Objective**: prepare the v2.9.1 release chain on a clean branch off `origin/main` by evaluating the post-v2.9.0 range, deriving a patch-level SemVer candidate, drafting unpublished release notes, cutting the CHANGELOG, filing this record with read-only `pk:doctor` evidence, having an independent agent file the QA Review Record, and proving the whole change set with the local gate suite - then stopping before any external action.

- **In Scope**: every path this branch changes:
  - `CHANGELOG.md` - the `[2.9.1] - 2026-12-02` cut that replaces the `[Unreleased]` block.
  - `docs/releases/2026-12-02-v2.9.1-evaluation.md` - the Release Evaluation Record.
  - `docs/releases/2026-12-02-v2.9.1-candidate.md` - the SemVer Candidate Record.
  - `docs/releases/2026-12-02-v2.9.1-release-notes.md` - the draft, unpublished Release Notes Record.
  - `docs/releases/2026-12-02-v2.9.1-qa-review.md` - the QA Review Record, filed by a separate independent agent under the same Evaluation ID.
  - `docs/tasks/TASK-2026-12-02-v291-release.md` - this record.

- **Explicit Non-Goals**:
  - `Do not file docs/releases/2026-12-02-v2.9.1-approved-release.md or make any approval claim; approval is a later human step.`
  - `Do not create the v2.9.1 tag, do not push release/v2.9.1-prep, and do not run a workflow_dispatch dry run, an npm publication, or a GitHub Release.`
  - `Do not change kit behaviour, workflows, templates, protocols, or scripts beyond the CHANGELOG cut; the released range already merged through pull requests #851 and #852.`
  - `Do not rewrite or re-score the committed v2.9.1 conformance captures; the published verdicts stand.`
  - `Do not close issues, delete branches, or perform any other remote operation from this task.`

- **Dependencies**: the merged candidate `ec8de2a`; the latest complete Approved Release Record (v2.9.0); the read-only `pk:doctor` audit; the independent QA reviewer agent.

- **Risk**: the release chain is documentation-only, but a wrong range boundary or a mislabelled impact would misstate what shipped. Both are controlled by recomputing the range and the diffstat from git, recording the tag-anchored alternative beside the approved-release-anchored one, and keeping the candidate preliminary until the QA and approval records exist.

- **Verification Condition**: every gate in section 6 exits 0 on the prepared tree (with the documented release-record baseline exception for the two legacy 2026-09-08 records), no secret is staged, and this record plus the four dossier records exist with no external action performed.

## 3. Acceptance Criteria

- [x] **AC-1 Range and evaluation**: the post-v2.9.0 range is recomputed from git and recorded in `docs/releases/2026-12-02-v2.9.1-evaluation.md` with both the approved-release-anchored and tag-anchored measurements reconciled. Result: 15 commits (11 non-merge, 4 merge), 179 files / +6578 / -279, reconciled exactly against the tag-anchored 12-commit measurement. Evidence: the evaluation's Diffstat reconciliation section.
- [x] **AC-2 SemVer candidate**: a patch-level candidate `2.9.1` is derived with its impact rationale, supporting commits and provenance. Result: `docs/releases/2026-12-02-v2.9.1-candidate.md`, Greatest Effective Impact `patch`, candidate `ec8de2a`.
- [x] **AC-3 Release notes**: public and maintenance notes are drafted and explicitly unpublished. Result: `docs/releases/2026-12-02-v2.9.1-release-notes.md`, Record Status `Draft and unpublished`, N01-N06 and M01-M03.
- [x] **AC-4 CHANGELOG cut**: `[Unreleased]` becomes `[2.9.1] - 2026-12-02` without weakening or dropping a prepared entry. Result: 9 bullets across Fixed / Added / Changed / Maintenance; `check-changelog-entry.sh` passes.
- [x] **AC-5 Task Record**: this Full-form Level 3 record exists with the four-column claim table and the read-only `pk:doctor` state-freshness output. Result: this file.
- [x] **AC-6 Independent QA**: a separate QA reviewer agent files `docs/releases/2026-12-02-v2.9.1-qa-review.md` under Evaluation ID `REL-2026-12-02-V2.9.1-001`. Result: the QA Review Record is filed by the independent qa-reviewer agent under the same Evaluation ID and is staged with this record; its commit evidence is recorded in Post-commit evidence after the commit.
- [x] **AC-7 Gate evidence**: the local gate suite runs green and is recorded row by row in section 6. Result: see Verification Evidence.
- [x] **AC-8 Stop boundary**: no tag, no push of the release branch, no dry run, no npm publication, no hosted release, no approval record. Result: see the Release Evidence and Blocker sections.

## 4. Execution Policy

- **Mode**: `Full`
- **Batch Authorization**: the coordinator authorized the whole local release-preparation task in one message, including the branch, the records, the QA review and the gate suite; every external action is excluded from that authorization.
- **Authorization Checkpoint Reference**: the coordinator message that opened this task (Level 3 release preparation, include the QA reviewer subagent, run the local gate suite which must be green, and stop at the boundary).
- **Soft Checkpoint**: after the evaluation, candidate and release-notes records exist and the validator reports no diagnostic on them.
- **Hard Checkpoint**: before the independent QA review, so the reviewer sees a stable tree.
- **Event-Driven Checkpoints**: any validator diagnostic naming a new record; any gate failure; any attempt by a tool to perform a remote or publishing action.
- **Stop Conditions**: a red gate that cannot be fixed inside the release records; any need for a credential or a remote write; any request to file the Approved Release Record.
- **Host Timer Capability**: Live host timing and forced termination are unavailable - the host exposes no autonomous timer and cannot interrupt a running command, so any elapsed-time budget is advisory and progress is reported only within a turn.

## 5. State and Active Ownership

- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-02T18:40:00Z`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Stop at the documented boundary and await explicit human sign-off for the approved release record, the tag, the dry run, the npm publication and the hosted release.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Supporting Evidence |
| --- | --- | --- | --- | --- | --- |
| `N/A` | `planned` | `2026-12-02 18:40 UTC` | `DeepSeek Harness agent (lead)` | `Created from the coordinator release-preparation order` | `N/A` |
| `planned` | `in_progress` | `2026-12-02 18:42 UTC` | `DeepSeek Harness agent (lead)` | `Branch created off origin/main; recon and records started` | `ec8de2a` |
| `in_progress` | `awaiting_review` | `2026-12-02 19:10 UTC` | `DeepSeek Harness agent (lead)` | `Dossier, CHANGELOG cut and gate evidence complete; externally blocked on human approval` | `Gate table in section 6` |

## 6. Evidence and Completion Gate

- **Changed Files**: `CHANGELOG.md`, `docs/releases/2026-12-02-v2.9.1-evaluation.md`, `docs/releases/2026-12-02-v2.9.1-candidate.md`, `docs/releases/2026-12-02-v2.9.1-release-notes.md`, `docs/releases/2026-12-02-v2.9.1-qa-review.md`, `docs/tasks/TASK-2026-12-02-v291-release.md`.

- **Scope Change Records**: none - the scope stayed documentation-only as authorized.

- **Checkpoint Records**: the soft checkpoint passed when the validator reported zero diagnostics on the three new records (`ERRORS=37`, all on the two legacy 2026-09-08 records). The hard checkpoint passed before the QA review because the tree was clean and the records stable.

- **Handoff Records**: none - the task does not hand off to another executor; the QA reviewer is a bounded reviewer, not a successor.

- **Claim / Evidence / Scope / Status**:

| Claim | Evidence | Scope | Status |
| --- | --- | --- | --- |
| The release range is exactly the eleven non-merge commits after the v2.9.0 approved candidate | `git rev-list --count 765a683..ec8de2a` = 15 with 4 merges; evaluation Range Selection and Diffstat reconciliation | Release Evaluation Record | verified this run |
| The candidate is patch-level 2.9.1 | Candidate record Greatest Effective Impact and Impact Precedence Rationale; no removed, renamed or incompatible workflow, template, protocol or install shape in `git diff --name-status 765a683..ec8de2a -- workflows/ templates/` | SemVer Candidate Record | verified this run |
| The release notes are unpublished drafts covering every public change group | Release Notes Record Record Status and N01-N06/M01-M03 tables | Release Notes Record | verified this run |
| The CHANGELOG is cut and carries an entry for the behaviour surface | `CHANGELOG.md` lines 10-28; `scripts/check-changelog-entry.sh` | CHANGELOG.md | verified this run |
| Every release record validates, with only the two grandfathered 2026-09-08 records failing | `scripts/validate-release-records.sh --root . --strict` = `ERRORS=37` on those two paths only, `RECORDS=130` with the QA Review Record present (129 before it); formal-output check with the legacy allowance | Release records | verified this run |
| Execution control finds complete authorization evidence | `scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` = `VALID|AUTHORIZATION_EVIDENCE=COMPLETE` | This record | verified this run |
| Measured prose and directive gates still pass | `scripts/measure-tokens.sh --strict`, `measure-tokenizer-delta.sh --strict`, `measure-per-task-tokens.sh --strict`, `measure-ceremony-overhead.sh --strict`, `measure-turbo-overhead.sh --strict` and their PowerShell twins | directives and measured docs | verified this run |
| References, math labels and behavioural contracts still pass | `validate-references.sh . --strict`, `validate-references.ps1 -PromptKitDir . -Strict`, `check-math-labels.sh --root .`, `run-behavioral-contract-tests.sh` and `.ps1` | whole tree | verified this run |
| No secret is staged | `scripts/scan-staged-secrets.sh` over the staged set | staged diff | verified this run |
| No external action was performed | `git tag --list 'v2.9.1*'` empty, `git ls-remote --heads origin release/v2.9.1-prep` empty, no `workflow_dispatch` run, no npm publication, no hosted release | repository and remote | verified this run |
| The state-freshness blocker is recorded rather than hidden | the read-only `pk:doctor` block below | docs/STATE.md | verified this run |

**Read-only `pk:doctor` state-freshness output** (`bash scripts/check-doctor.sh`, exit 1 because of the single blocking row; no file was modified):

```text
$ bash scripts/check-doctor.sh
host:AGENTS.md	OK	managed directive block present	-
host:CLAUDE.md	SKIP(not installed)	host file not present	-
host:.opencode/rules.md	SKIP(not installed)	host file not present	-
host:.cursorrules	SKIP(not installed)	host file not present	-
host:.windsurfrules	SKIP(not installed)	host file not present	-
host:.github/copilot-instructions.md	SKIP(not installed)	host file not present	-
host:.clinerules	SKIP(not installed)	host file not present	-
host:.traerules	SKIP(not installed)	host file not present	-
host:CONVENTIONS.md	SKIP(not installed)	host file not present	-
version	SKIP(shallow-or-offline)	shallow or offline checkout	Fetch full history (git fetch --unshallow) to check drift
branch-freshness	OK	branch release/v2.9.1-prep is level with origin/main (local tracking ref; no fetch was performed)	-
ignore:.	OK	not ignored	-
ignore:PROMPTKIT.md	OK	not ignored	-
ignore:docs	OK	not ignored	-
ignore:AGENTS.md	IGNORED(.git/info/exclude:57:AGENTS.md)	managed path is matched by an ignore rule	Un-ignore the managed path if it must be tracked, or keep the intentional ignore
submodule	SKIP(engine outside repo)	the engine directory is outside this git work tree	-
docs-drift	SKIP(no execution-control projection)	docs/STATE.md has no 3A section	Populate 3A when using Controlled Work
state-freshness	STALE(bloat: irreducible)	docs/STATE.md is over the guard: tokens 13654 > 6000; 0 archivable block(s) under the checkpoint rollover contract; commit history was unavailable for the staleness half	No archivable blocks remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval
provenance	SKIP(intake-status: legacy-partial)	intake is legacy-partial; not a completed intake	-
```

The only blocking row is `state-freshness`: `docs/STATE.md` is 13,654 tokens against the 6,000 guard with zero archivable blocks, and the documented remedy requires explicit human approval. The `ignore:AGENTS.md` row is informational and pre-existing (`.git/info/exclude`). This blocker is why the record stays at `awaiting_review` and why no release closeout is claimed.

- **Verification Evidence**: run on the prepared tree.

| Gate | Command | Result |
| --- | --- | --- |
| G01 | `bash scripts/validate-release-records.sh --root . --strict` | exit 1, `FAILED|ERRORS=37|RECORDS=130` - the count is 129 before the QA Review Record is filed and 130 with it, and every one of the 37 diagnostics still names one of the two grandfathered 2026-09-08 legacy records |
| G02 | `bash scripts/check-release-validation-output.sh --exit-code 1 --input-file /tmp/release-validation-v291.txt` | exit 0, All non-grandfathered release records passed validation (all diagnostics grandfathered). |
| G03 | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | exit 0, `VALID|AUTHORIZATION_EVIDENCE=COMPLETE` and `VALID|RECORDS=101|ROOT=.` |
| G04 | `bash scripts/check-changelog-entry.sh` | `CHANGELOG_GATE|PASS` on an empty pre-commit `origin/main...HEAD` range because nothing was committed yet; the post-commit re-run on the real range is recorded under Post-commit evidence below |
| G05 | `bash scripts/check-math-labels.sh --root .` | exit 0, `MATH_LABEL_GATE|SCOPE|mode=git|files=855` and `MATH_LABEL_GATE|PASS` |
| G06/G07 | `bash scripts/validate-references.sh . --strict and pwsh -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | exit 0 both |
| G08/G09 | `bash scripts/measure-tokens.sh --strict and pwsh -File scripts/measure-tokens.ps1 -Strict` | exit 0 both, `BALANCED|2409|2425|PASS` and `LITE|1431|1450|PASS` |
| G10/G11 | `bash scripts/measure-tokenizer-delta.sh --strict and pwsh -File scripts/measure-tokenizer-delta.ps1 -Strict` | exit 0 both, Balanced 2424 cl100k / 2413 o200k and Lite 1475 / 1474, all PASS |
| G12 | `bash scripts/measure-per-task-tokens.sh --strict` | exit 0, six `BASELINE` rows PASS including `pk:plan/lite` 20454 against 24666 and `pk:ship/lite` 17253 against 24761 |
| G13 | `bash scripts/measure-ceremony-overhead.sh --strict` | exit 0, `CEREMONY_GATE|PASS` with L2 max 6478, L3 min 14826 and L3 max 19327 |
| G14 | `bash scripts/measure-turbo-overhead.sh --strict` | exit 0, `STRICT|plan|2.01` and `STRICT|ship|2.01` inside the 1.00-2.60 claim window, AC-3 invariant OK |
| G15/G16 | `bash scripts/tests/run-behavioral-contract-tests.sh and pwsh -File scripts/tests/run-behavioral-contract-tests.ps1` | exit 0 both, `Passed: 1034` and `Failed: 0` |
| G17 | `shellcheck -S warning over every tracked non-test shell script plus scripts/pk` | exit 0, zero findings |
| G18 | `pwsh -NoProfile -File scripts/lint-powershell.ps1 -Root .` | exit 0, PSScriptAnalyzer 1.23.0: 0 findings across 77 tracked PowerShell scripts. |
| G19 | `bash scripts/scan-staged-secrets.sh over the staged release set` | the scan runs at commit time; its result is recorded under Post-commit evidence below, so no outcome is claimed here |


### Post-commit evidence

These rows depend on a commit and on a staged set, so they could not be observed while the dossier was uncommitted. The dossier commit is `e3afa8d` and the observations below were taken immediately after it by the record-only follow-up commit that carries this section.

| Item | Command | Status |
| --- | --- | --- |
| Post-commit G04 | `bash scripts/check-changelog-entry.sh` on the real `origin/main...HEAD` range | exit 0, `CHANGELOG_GATE|PASS|no behavior-surface paths in range, entry not required` (the range is documentation-only; the [2.9.1] entry itself is carried by this dossier) |
| Post-commit G19 | `bash scripts/scan-staged-secrets.sh` over the staged release set | exit 0 with no detection over the six staged files before the commit; the post-commit empty stage also exits 0 |
| Dossier commit | `git rev-parse HEAD` on `release/v2.9.1-prep` | `e3afa8d` - docs: draft the v2.9.1 release dossier |

- **Behavior IDs**: not applicable - no behaviour surface changes.

- **TDD Intent Register**: not applicable - documentation-only release preparation; the behaviour released was verified in the earlier task records.

- **TDD Execution Evidence**: not applicable for the same reason.

- **TDD Exception Verification**: not applicable.

- **CI Evidence**: the candidate `ec8de2a` carries pull-request runs 46810703121 (PR #851) and 46814041483 (PR #852), each green on all twelve checks, and post-merge push run 46818238533 green. The release-prep commits on `release/v2.9.1-prep` have no CI run because the branch is not pushed.

- **Review Evidence**: the independent QA Review Record is `docs/releases/2026-12-02-v2.9.1-qa-review.md`, filed under Evaluation ID `REL-2026-12-02-V2.9.1-001` by a separate agent.

- **Commit Evidence**: `e3afa8d` on `release/v2.9.1-prep` (docs: draft the v2.9.1 release dossier), carrying the CHANGELOG cut and the four release records; the post-commit gate results are recorded in the Post-commit evidence section. A record-only follow-up commit carries this update.

- **Pull Request Evidence**: not applicable - no pull request is opened for the release branch.

- **Release Evidence**: none - no tag, no dry run, no npm publication, no hosted release, no changelog publication. The Dry Run Before Publication decision in the evaluation record is `Required` and remains unexecuted.

- **Blocker and Resume Condition**: the human approval boundary. Resume when the coordinator authorizes the approved release record and the external release actions.

- **Completion State**: `awaiting_review`

- **Acceptance Results**: AC-1 through AC-8 pass on the local tree; AC-8 is proved by the empty tag, remote and workflow checks above.

- **Changed-File Summary**: six files, all documentation: the CHANGELOG cut, the three release records, the QA Review Record and this task record.

- **Completion Exception**: none.

- **Completion Decision and Timestamp**: `2026-12-02T19:10:00Z (recorded; post-commit evidence added after `e3afa8d`)` - the release-preparation chain is complete on the local branch and awaits human review. No external action was performed: no push of the release branch, no tag, no dry run, no npm publication and no hosted release.
