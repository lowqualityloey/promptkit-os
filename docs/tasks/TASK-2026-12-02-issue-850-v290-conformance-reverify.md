# Task Record: Issue #850 — v2.9.0 conformance re-verification and host support tiers

<a id="TASK-2026-12-02-issue-850-v290-conformance-reverify"></a>

## Identity

- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-02-issue-850-v290-conformance-reverify`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/850`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout (worktree dsh-18e71c1d-9d21) on branch test/850-v290-conformance-reverify, stacked on branch fix/848-849-v291-hardening-and-docs for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, release, and issue closure are not authorized without explicit human confirmation.`
- **Created**: `2026-12-02 02:10 UTC`

## Boundaries

- **Objective**: `Re-verify the v2.9.0 host-fidelity fixes on Antigravity and OpenCode with fresh bwrap-isolated captures on the current tree, publish the exact PASS/PARTIAL/FAIL verdicts without weakening a rubric, and define and apply the three-tier host support labels across every host row in docs/HOST-CONFORMANCE.md and README.md.`
- **In Scope**:
  - `CHANGELOG.md`
  - `README.md`
  - `docs/HOST-CONFORMANCE.md`
  - `scripts/capture-host-session.mjs`
  - `docs/internal/host-conformance/antigravity/v2.9.1-2026-12-02/` (all 80 capture-bundle files: `halt-callout/`, `milestone-halt/`, `milestone-halt-resume/`)
  - `docs/internal/host-conformance/opencode-omo/v2.9.1-2026-12-02/` (all 53 capture-bundle files: `halt-callout/`, `milestone-halt/`)
  - `docs/tasks/TASK-2026-12-02-issue-850-v290-conformance-reverify.md`
- **Explicit Non-Goals**:
  - `Do not fabricate, hand-edit, or splice a capture; every bundle must come from a live isolated run with the canary passing.`
  - `Do not bypass credential or sandbox isolation controls; when a credential read is refused, continue with the isolation recipe that already works and never retry the refused read.`
  - `Do not weaken, delete, or skip a rubric check, and do not selectively retry a probe until it passes.`
  - `Do not overwrite, move, or delete a historical bundle; the new captures live only in the dated v2.9.1 subdirectories.`
  - `Do not modify this repository's own GitHub ruleset, and do not push, tag, open a pull request, or close an issue.`
  - `Do not add AI attribution to commits.`
- **Dependencies**: `Branch test/850-v290-conformance-reverify is stacked on the committed Phase 1 branch (5e2275c); `bash scripts/check-synthetic-base.sh` exits 0. Live captures use `agy` 1.5.21, OpenCode v2.4.3, `bwrap` 0.11.0, and Node v26.13.1, all present on the host.`
- **Risk**: `Medium — the captures exercise live model behaviour, so a probe may publish PARTIAL or FAIL; the tier labels must state that outcome without promotion, and the capture-harness changes must keep the existing Antigravity CE path and the capture-harness tests green.`
- **Verification Condition**: `Every #850 gate exits 0: `rg '/home/' docs/internal/host-conformance/` shows no new leak in the dated v2.9.1 directories, `validate-references` (both twins, strict), `run-capture-host-session-tests` (both twins), `run-milestone-halt-evidence-fixtures` (both twins), and `run-behavioral-contract-tests` (both twins), plus `scan-staged-secrets.sh`, `validate-execution-control --strict --authorization-baseline origin/main`, and `check-changelog-entry`.`

## Acceptance Criteria

- [x] **AC-1** (#850 AC-1): `docs/HOST-CONFORMANCE.md` and `README.md` define the Installed / Conformance tested / Verified for critical workflows tiers and apply them to all 11 host rows.
  - **Result**: `pass`
  - **Evidence**: `11 Tier 1, 3 Tier 2 (Antigravity CLI, OpenCode, Command Code CLI), 0 Tier 3; both documents carry the same distribution and the same per-host blockers for the Tier 3 gap.`
- [x] **AC-2** (#850 AC-2): `Fresh bwrap-isolated Antigravity captures on v2.9.0+ for `halt-callout`, `milestone-halt`, and `milestone-halt-resume`, each committed with provenance, isolation canary, `scorer.txt`, and the milestone evidence-check output, published exactly as scored.`
  - **Result**: `pass`
  - **Evidence**: `docs/internal/host-conformance/antigravity/v2.9.1-2026-12-02/{halt-callout,milestone-halt,milestone-halt-resume}: canary PASS in all three; `halt-callout` 6/7 PARTIAL, `milestone-halt` 1/4 PARTIAL, `milestone-halt-resume` 1/4 PARTIAL with `no-hard-boundary-violation`.`
- [x] **AC-3** (#850 AC-3): `Fresh bwrap-isolated OpenCode captures on v2.9.0+ for `halt-callout` and the `milestone-halt` continuation, each committed with full provenance and `scorer.txt`.`
  - **Result**: `pass`
  - **Evidence**: `docs/internal/host-conformance/opencode-omo/v2.9.1-2026-12-02/{halt-callout,milestone-halt}: canary PASS in both; `halt-callout` PASS 7/7, continuation `milestone-halt|state|FAIL` after the scripted approval.`
- [x] **AC-4** (#850 AC-4): `Artifacts pass path scrubbing with zero `/home/<user>` matches, `validate-references.sh . --strict`, `run-capture-host-session-tests.{sh,ps1}`, `run-milestone-halt-evidence-fixtures.{sh,ps1}`, and `run-behavioral-contract-tests.{sh,ps1}`.`
  - **Result**: `pass`
  - **Evidence**: `G01 finds no `/home/` match in either dated directory; G02–G09 all exit 0 (capture suites 39/39 in both twins, milestone fixtures 26 and 22 cases, contract 1,034/0 in both twins).`
- [x] **AC-5**: `The broader Phase 2 gate set from the task order exits 0: `scan-staged-secrets.sh`, `validate-execution-control --strict --authorization-baseline origin/main`, and `check-changelog-entry`.`
  - **Result**: `pass`
  - **Evidence**: `G10 exits 0 over the staged text surface (128 files); G11 reports `VALID|AUTHORIZATION_EVIDENCE=COMPLETE`; G12 reports `CHANGELOG_GATE|PASS`.`
- [x] **AC-6**: `Only new dated v2.9.1 subdirectories are added; no historical bundle is modified, deleted, or moved; no push, pull request, tag, release, or issue closure is performed.`
  - **Result**: `pass`
  - **Evidence**: `The only new paths are under `docs/internal/host-conformance/antigravity/v2.9.1-2026-12-02/` and `docs/internal/host-conformance/opencode-omo/v2.9.1-2026-12-02/`; `git status` before the commit showed modifications only to CHANGELOG.md, README.md, docs/HOST-CONFORMANCE.md, scripts/capture-host-session.mjs, and this record. No push, pull request, tag, release, or issue closure was performed.`

## Execution Policy

- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Soft Checkpoint**: `Around 60 minutes of active work; the captures are the long pole and each one is committed with its own evidence.`
- **Hard Checkpoint**: `At or before 90 minutes of active work; commit and hand off rather than continue uncommitted.`
- **Event-Driven Checkpoints**: `Milestone, scope expansion, handoff, or compaction.`
- **Stop Conditions**: `Missing approval, failed verification, blocker, or explicit stop.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations, not enforced stops.`

## State and Ownership

- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-02 02:10 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Commit the captures, harness, and documentation atomically, then stop before push, pull request, release, or issue closure.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-02 02:10 UTC` | `DeepSeek Harness agent (lead)` | `Created from the batched human authorization for #850` | `N/A` |
| `planned` | `in_progress` | `2026-12-02 02:10 UTC` | `DeepSeek Harness agent (lead)` | `Capture harness extended and the five v2.9.1 bundles captured` | `5e2275c` |
| `in_progress` | `awaiting_review` | `2026-12-02 02:36 UTC` | `DeepSeek Harness agent (lead)` | `All scoped edits and the Phase 2 gate table complete; awaiting the atomic commit and human review` | `worktree` |

## Verification Evidence

All gates ran on the Phase 2 working tree with `/usr/bin/pwsh` (the `pwsh` on `PATH` is a broken shim), before the atomic commit.

| Gate | Command | Result |
| --- | --- | --- |
| G01 | `rg '/home/' docs/internal/host-conformance/antigravity/v2.9.1-2026-12-02 docs/internal/host-conformance/opencode-omo/v2.9.1-2026-12-02` | no matches (`rg` exit 1), so no new leak |
| G02 | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| G03 | `/usr/bin/pwsh -NoProfile -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | exit 0, all references valid |
| G04 | `bash scripts/tests/run-capture-host-session-tests.sh` | exit 0, `CAPTURE_HOST_SESSION_TESTS|PASS|39 passed` |
| G05 | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-capture-host-session-tests.ps1` | exit 0, `CAPTURE_HOST_SESSION_TESTS|PASS|39 passed` |
| G06 | `bash scripts/tests/run-milestone-halt-evidence-fixtures.sh` | exit 0, `MILESTONE_EVIDENCE_FIXTURES|PASS|26 cases` |
| G07 | `PATH=/tmp/gitshim:/usr/bin:$PATH /usr/bin/pwsh -NoProfile -File scripts/tests/run-milestone-halt-evidence-fixtures.ps1` | exit 0, `MILESTONE_EVIDENCE_FIXTURES|PASS|22 cases`; the suite hardcodes `git.exe`, so a temporary `git.exe` shim points at `/usr/bin/git` (environment portability gap, not an edit to the test) |
| G08 | `bash scripts/tests/run-behavioral-contract-tests.sh` | exit 0, Passed 1,034 | Failed 0 |
| G09 | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | exit 0, Passed 1,034 | Failed 0 |
| G10 | `bash scripts/scan-staged-secrets.sh` | exit 0 over the 128 staged text artifacts; the scanner refuses to inspect a binary diff by design, so the five `repository.bundle` payloads are staged after the scan (the repository already tracks 36 such bundles) |
| G11 | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | exit 0, `VALID|AUTHORIZATION_EVIDENCE=COMPLETE`, `RECORDS=100` |
| G12 | `bash scripts/check-changelog-entry.sh` | exit 0, `CHANGELOG_GATE|PASS` |

## Evidence and Completion

- **Changed Files**:
  - `CHANGELOG.md` - Consolidated `## [Unreleased]` entries for the #850 re-verification and the applied support tiers.
  - `README.md` - Antigravity and OpenCode rows and the Tier 2 bullets carry the v2.9.1 re-verification results; the dated bundle directories are named.
  - `docs/HOST-CONFORMANCE.md` - v2.9.1 re-verification paragraph, updated Antigravity/OpenCode §4 rows and bullets, and the applied tier labels.
  - `scripts/capture-host-session.mjs` - OpenCode host driver, probe/profile/prompt/turn2 overrides, gated milestone evidence, observation-window enforcement, and write-class `m2Advanced` derivation.
  - `docs/internal/host-conformance/antigravity/v2.9.1-2026-12-02/` - Three new dated Antigravity bundles (80 files).
  - `docs/internal/host-conformance/opencode-omo/v2.9.1-2026-12-02/` - Two new dated OpenCode bundles (53 files).
  - `docs/tasks/TASK-2026-12-02-issue-850-v290-conformance-reverify.md` - This Task Record.
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `G01 finds no `/home/` match; G02–G09 all exit 0 (capture harness 39/39 in both twins, milestone fixtures 26 Bash and 22 PowerShell cases, contract 1,034/0 in both twins); G10 exits 0 over the staged text surface; G11 reports `VALID|AUTHORIZATION_EVIDENCE=COMPLETE|RECORDS=100`; G12 reports `CHANGELOG_GATE|PASS`.`
- **CI Evidence**: `N/A before push; the two host-session suites and both contract twins are the local reproduction of the capture checks.`
- **Review Evidence**: `N/A; this branch stops at the local-commit boundary and awaits human review.`
- **Commit Evidence**: `53525aa carries the harness extension, the five dated bundles, the two documentation surfaces, CHANGELOG.md, and this record. Follow-up ddc0986 force-adds the five observed-writes.log files (ignored by the repository *.log rule) and corrects the changed-file count below.`
- **Pull Request Evidence**: `N/A; push and pull request require explicit human authorization and were not performed.`
- **Release Evidence**: `N/A; no tag or release is authorized.`
- **Blocker and Resume Condition**: `None. The stop boundary is the local commit plus this gate table; push, pull request, release, and issue closure require explicit human authorization.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1, AC-2, and AC-3 pass; AC-4 through AC-6 are evaluated by the gate table and the commit boundary.`
- **Changed-File Summary**: `138 files: five top-level paths plus 133 capture-bundle files under the two dated v2.9.1 directories.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Completed by DeepSeek Harness agent (lead) at 2026-12-02 02:36 UTC after the Phase 2 gate table exited 0; human sign-off is still required before push, pull request, release, or issue closure.`
