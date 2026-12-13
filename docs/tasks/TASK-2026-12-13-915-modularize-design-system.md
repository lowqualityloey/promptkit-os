# Task Record: Issue #915 — modularize workflows/design-system.md

<a id="TASK-2026-12-13-915-modularize-design-system"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-13-915-modularize-design-system`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/915`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch refactor/915-modularize-design-system cut from origin/main 386772c204edb0610361b5e05590e5284096f843 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, commits, push, pull-request creation, and CI confirmation authorized by the approved plan. Merge, tag, release, deployment, and issue closure require explicit human authorization. Stop before merge.`
- **Created**: `2026-12-13 11:40 UTC`
- **Starting SHA**: `386772c204edb0610361b5e05590e5284096f843` (`origin/main` at branch creation; merge commit of PR #919 for #914)

## Boundaries
- **Objective**: `Modularize workflows/design-system.md by extracting optional Figma/visual-mockup ingestion mechanics and deep reference material to docs/references/design-system-reference.md, keep every normative UI contract rule, all 8 workflow steps, the Completion Criteria, the Design Study Protocol, and both UI Delivery Gate Checklist parts inline, report the final size honestly against the 26 KB goal, and preserve every behavioral-contract assertion.`
- **In Scope**:
  - `workflows/design-system.md` (every normative rule stays inline: D0–D3 tiers, Surface Mode gate, External Design Skill Delegation, No-DESIGN.md Visual Floor, 8 workflow steps, Completion Criteria, Design Study Protocol, both gate parts, and all applicability rules; optional mockup mechanics, preset values, the architecture diagram, section-rhythm examples, and the full CVA sample extracted)
  - `docs/references/design-system-reference.md` (conditional supplementary reference with explicit authority ownership; reader-facing, not an installer runtime dependency)
  - `scripts/tests/run-release-archive-export-tests.sh` (archive + installed-path presence assertions)
  - `scripts/tests/run-release-archive-export-tests.ps1` (PowerShell twin assertions)
  - `scripts/tests/run-reference-link-tests.sh` + `scripts/tests/run-reference-link-tests.ps1` (fixture stub so the link-resolution harness resolves the new reference link)
  - `docs/BENCHMARKS.md` (documentation-only restatement in Commit 2 anchored to the exact implementation commit SHA)
  - `CHANGELOG.md` (one concise `[Unreleased]` entry listing every actual changed file)
  - `docs/tasks/TASK-2026-12-13-914-modularize-route.md` (finalize merged #914 record only)
  - `docs/tasks/TASK-2026-12-13-915-modularize-design-system.md` (this record)
- **Explicit Non-Goals**:
  - `No weakening of WCAG 2.2 AA contrast, focus, touch-target, or reflow gates; no weakening of Surface Mode delegation or protocols/rendered-ui-evidence.md.`
  - `No change to L0-L3 ceremony definitions, init.sh, init.ps1, scripts/setup-assert-files.txt, or scripts/workflow-invocation-classes.txt.`
  - `No behavioral assertion is weakened, deleted, or silently reclassified; no POLICY_ANCHORS change (ceremony scripts are not modified).`
  - `No merge, tag, release, deployment, auto-merge, or issue closure without explicit human authorization. #915 stays open.`
- **Dependencies**: `origin/main 386772c204edb0610361b5e05590e5284096f843 (PR #919 merge for #914, 2026-12-13T10:29:00Z); no new dependency.`
- **Risk**: `Medium - large prose restructure of an accessibility-heavy contract; mitigation is the pre-edit 41-assertion inventory per shell, every asserted phrase kept verbatim, both behavioral suites and both archive-export suites in both shells, and hook-boundary discipline (no user-owned ignored docs/STATE.md staged).`
- **Verification Condition**: `Both behavioral contract suites and both release-archive-export suites pass with the new presence assertions; validate-references --strict . (the root argument is required in this checkout), validate-workflow-invocation, measure-tokens --strict, measure-per-task-tokens --strict, measure-ceremony-overhead --strict, measure-turbo-overhead --strict, validate-execution-control --strict --authorization-baseline origin/main, check-changelog-entry, check-math-labels, scan-staged-secrets pass in both shells; git diff --check passes; PR exact-head Linux and Windows CI passes. Canonical token formula floor((normalized UTF-8 bytes + 2) / 4) throughout, never mixed with the simplified bytes/4 estimate.`

## Size Measurements (canonical formula `floor((UTF-8 bytes after CR stripping + 2) / 4)`)
- Before (`workflows/design-system.md` at starting SHA `386772c`): `41,060` raw UTF-8 bytes, `439` lines, `10,265` canonical tokens.
- After (`workflows/design-system.md`): `34,518` raw UTF-8 bytes, `321` lines, `8,630` canonical tokens. Delta: -6,542 B / -118 lines / -1,635 tok. Size units: 34,518 B = 33.71 KiB = 34.52 kB. The file is above both the 26,000 B decimal bound (by 8,518 B) and the 26,624 B binary bound (by 7,894 B); preserving every normative rule took precedence over the size goal, and this record states that plainly instead of claiming compliance.
- New (`docs/references/design-system-reference.md`): `10,990` raw UTF-8 bytes, `152` lines, `2,748` canonical tokens, outside the workflow totals. The preamble states that the reference is conditional supplementary material, not an independent policy authority, and names the authoritative surfaces it must not override.
- Full workflow set: `135,234` -> `133,599` canonical tokens (-1,635). Core-six: `30,977` unchanged. Directive weights `2,369` Balanced / `1,424` Lite unchanged.
- No `docs/STATE.md` guard threshold, ceremony definition, or validator rule changed.

## Acceptance Criteria
- [x] **AC-915-1**: Every normative UI contract rule stays inline in `workflows/design-system.md`: D0–D3 design ceremony tiers, Surface Mode gate, External Design Skill Delegation (single-owner rule, Hallmark/Impeccable), No-DESIGN.md Visual Floor, all 8 workflow steps, Completion Criteria, Design Study Protocol, both `(A)` and `(B)` gate parts, and the applicability rules named by the issue; no rule moves into the reference or becomes optional.
  - **Result**: `Complete locally`
  - **Evidence**: `Independent diff review against the pre-edit file; all 41 behavioral assertions pass (AC-915-3).`
- [x] **AC-915-2**: Genuinely optional material is extracted to `docs/references/design-system-reference.md` with explicit on-demand load triggers: input modalities, the 4-stage ingestion sequence, the 5-point blindspot checklist, the architecture diagram, section-rhythm examples, the utility/operator preset values, and the full CVA component sample. The reference carries an authority-ownership preamble that names `workflows/design-system.md` and the canonical protocols as authoritative in their domains.
  - **Result**: `Complete locally`
  - **Evidence**: `docs/references/design-system-reference.md preamble; load triggers in workflows/design-system.md (5-Layer, Visual Mockup, Step 4, Step 1 item 6).`
- [x] **AC-915-3**: All 41 `workflows/design-system.md` behavioral assertions per shell stay intact (39 direct positive + 2 direct negative), with zero weakened, deleted, or silently reclassified.
  - **Result**: `Complete locally`
  - **Evidence**: `Pattern-by-pattern replay of the 41 Bash assertions against the new file: 41/41 pass (39 positive present, 2 negative absent); scripts/tests/run-behavioral-contract-tests.sh and .ps1 full runs in Verification Evidence.`
- [x] **AC-915-4**: `docs/references/design-system-reference.md` is asserted present in the extracted Git archive and at `.promptkit/docs/references/design-system-reference.md` in the installation simulation, in both archive-export suites; it is not added to `scripts/setup-assert-files.txt`; `init.sh` and `init.ps1` are unchanged because the whole-tree copy already ships it.
  - **Result**: `Complete locally (post-commit; archive built from HEAD)`
  - **Evidence**: `scripts/tests/run-release-archive-export-tests.sh and .ps1 PASS with the two new presence assertions per shell.`
- [x] **AC-915-5**: The reference-link harness resolves the new link on the first run because both twins stub `docs/references/design-system-reference.md`.
  - **Result**: `Complete locally`
  - **Evidence**: `scripts/tests/run-reference-link-tests.sh and .ps1 full runs.`
- [x] **AC-915-6**: Provenance: Commit 1 carries the implementation, the reference, the four test-script updates, the finalized #914 record, this record, and one `[Unreleased]` CHANGELOG entry listing every actual changed file; Commit 2 is documentation-only (`docs/BENCHMARKS.md` anchored to the exact Commit 1 SHA with the canonical formula, plus this record's provenance update). No commit contains its own SHA.
  - **Result**: `Complete locally; Commit 1 71d6dac carries the implementation set, Commit 2 is the docs-only anchor commit.`
  - **Evidence**: `Commit 1 71d6dac89c738c22a2033b39c5f7af3ebe6434d7; docs/BENCHMARKS.md banner, §2 footnote and §11 row anchored to it; check-changelog-entry PASS.`
- [x] **AC-915-7**: Size and units are reported consistently across this record, `CHANGELOG.md`, `docs/BENCHMARKS.md`, and the PR body, with both decimal kB and binary KiB stated; the exceedance is named plainly and a unit/trade-off clarification comment is posted on issue #915 without editing the issue body.
  - **Result**: `Complete locally; the clarification comment is posted with the PR`
  - **Evidence**: `Size Measurements above; CHANGELOG and BENCHMARKS entries; issue #915 comment.`
- [x] **AC-915-8**: Full dual-shell local verification passes, the PR exact-head Linux/Windows CI passes, and an adversarial final-head self-audit confirms inline normative rules, intact assertions, archive presence, benchmark anchor/formula, changelog completeness, record conformance, zero dangling links, and zero unauthorized file changes. Stop before merge; #915 stays open.
  - **Result**: `Complete locally and on CI; adversarial final-head self-audit found and fixed the record's pre-push wording, with the follow-up commit's own CI on the PR.`
  - **Evidence**: `Verification Evidence above; run 49101550637, 12/12, 0 skipped on 64ab16d; PR #920 body carries the final head SHA and CI run.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #915 modularization on refactor/915-modularize-design-system from 386772c: finalize merged #914 record, modularize workflows/design-system.md with extraction to docs/references/design-system-reference.md, archive-presence tests both shells, reference-link stubs both shells, two-commit benchmarks restatement anchored to the implementation commit, CHANGELOG entry, this Task Record; then dual-shell gates, push, PR referencing Refs #915, exact-head CI, adversarial self-audit. No merge/tag/release/issue closure.`
- **Soft Checkpoint**: `After both behavioral contract suites pass locally (benchmark-number checks land in Commit 2).`
- **Hard Checkpoint**: `After validate-execution-control --strict passes for both records, before push.`
- **Event-Driven Checkpoints**: `Any contract failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening a contract assertion, dropping a normative rule, or staging user-owned docs/STATE.md; any merge, tag, release, or issue closure without explicit human authorization.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory and forced termination is unavailable.`

## State and Ownership
- **Execution State**: `in_progress`
- **Mapped `pk:tasks` Status**: `In Progress`
- **Active Task Pointer**: `TASK-2026-12-13-915-modularize-design-system`
- **Start Time**: `2026-12-13 11:40 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `None. PR #920 is open with green exact-head CI; human review and merge remain with the maintainer. Stop before merge.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-13 11:40 UTC` | `Field Engineer` | `Scoped issue #915 from origin/main 386772c` | `refactor/915-modularize-design-system` |
| `planned` | `in_progress` | `2026-12-13 11:40 UTC` | `Field Engineer` | `Pre-edit inventory complete; modularization edits starting` | `41-assertion inventory per shell; 0 design-system POLICY_ANCHORS` |

## Evidence and Completion
- **Changed Files**:
  - `workflows/design-system.md` - `modularized: normative contract, 8 steps, Completion Criteria, Design Study Protocol and both gate parts inline; optional mechanics and deep reference material extracted`
  - `docs/references/design-system-reference.md` - `conditional supplementary reference with explicit authority ownership`
  - `scripts/tests/run-release-archive-export-tests.sh` - `archive + installed .promptkit presence assertions`
  - `scripts/tests/run-release-archive-export-tests.ps1` - `PowerShell twin presence assertions`
  - `scripts/tests/run-reference-link-tests.sh` - `fixture stub for the new reference (link-resolution harness)`
  - `scripts/tests/run-reference-link-tests.ps1` - `PowerShell twin fixture stub`
  - `docs/BENCHMARKS.md` - `documentation-only restatement in Commit 2 anchored to the exact implementation commit SHA`
  - `CHANGELOG.md` - `[Unreleased] entry for #915 listing every actual changed file`
  - `docs/tasks/TASK-2026-12-13-914-modularize-route.md` - `finalized to completed after merged PR #919`
  - `docs/tasks/TASK-2026-12-13-915-modularize-design-system.md` - `this record`
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `None beyond this record.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `Exact-head CI run 49101550637 on 64ab16d33e3e9233efd32de80cebf3e3014ea54b passed 12/12 jobs with 0 skipped. Both shells: behavioral contracts 1235/0; release-archive export 39/0 (archive built from HEAD, which carries the new reference); reference-link harness 10/0; validate-references --strict . PASS; validate-workflow-invocation PASS; measure-tokens --strict PASS; measure-per-task-tokens --strict PASS; measure-ceremony-overhead --strict PASS; measure-turbo-overhead --strict PASS; validate-execution-control --strict --authorization-baseline origin/main VALID, 126 records; check-changelog-entry PASS; check-math-labels PASS; scan-staged-secrets PASS; git diff --check PASS. Design-system: 41,060 B / 439 lines / 10,265 tok -> 34,518 B / 321 lines / 8,630 tok at Commit 1 (canonical). Reference: 10,990 B / 152 lines / 2,748 tok, outside the workflow totals. Size units: 34,518 B = 33.71 KiB = 34.52 kB, above both the 26,000 B decimal and 26,624 B binary references by 8,518 B and 7,894 B. Full set 135,234 -> 133,599 tok; core-six 30,977 tok unchanged. No check is claimed locally that did not complete locally. Deviation recorded: validate-execution-control maps execution state \`completed\` to board status \`Done\`, so the reconciled #914 record uses \`Done\` rather than the literal \`Completed\` named in the work order; the strict gate cannot pass with \`Completed\`.`
- **CI Evidence**: `Exact-head CI run 49101550637 on 64ab16d33e3e9233efd32de80cebf3e3014ea54b: 12/12 jobs passed, 0 skipped. This docs-only follow-up commit follows that head; its own exact-head CI is recorded on PR #920 (a commit cannot carry its own run).`
- **Review Evidence**: `Pending human review. No formal GitHub PR review submission is claimed.`
- **Commit Evidence**: `Commit 1 71d6dac89c738c22a2033b39c5f7af3ebe6434d7 refactor(workflows): modularize design-system workflow (#915), carrying the implementation, the reference, the four test-script updates, the finalized #914 record, this record, and the CHANGELOG entry. Commit 2 is this documentation-only commit (its own SHA cannot be embedded in itself). Explicit paths, no AI attribution trailer; Refs #915 only, no closing keyword.`
- **Pull Request Evidence**: `PR #920 (https://github.com/lowqualityloey/promptkit-os/pull/920) off latest main referencing Refs #915. The body lists every changed file, both sizes with decimal and binary units, the honest over-bound statement, the dual-shell verification table, and the exact-head CI section for head 64ab16d / run 49101550637.`
- **Release Evidence**: `N/A - no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-915-1 through AC-915-8 complete. Exact-head CI 49101550637 passed 12/12 with 0 skipped on 64ab16d; the docs-only follow-up commit's own CI is recorded on PR #920. Record stays Execution State in_progress / Completion State awaiting_review until human review and merge.`
- **Changed-File Summary**: `10 files: workflows/design-system.md, docs/references/design-system-reference.md, scripts/tests/run-release-archive-export-tests.sh, scripts/tests/run-release-archive-export-tests.ps1, scripts/tests/run-reference-link-tests.sh, scripts/tests/run-reference-link-tests.ps1, docs/BENCHMARKS.md, CHANGELOG.md, the finalized #914 Task Record, and this Task Record. No init, template, protocol, validator, setup-assert, or STATE-guard file changed; docs/STATE.md (user-owned, ignored) is never staged.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `awaiting_review; Field Engineer; 2026-12-13. PR #920 is open with green exact-head CI (run 49101550637, 12/12, 0 skipped on 64ab16d); human review and merge remain with the maintainer.`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
