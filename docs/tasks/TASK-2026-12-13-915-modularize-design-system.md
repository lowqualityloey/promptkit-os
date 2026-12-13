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
- After (`workflows/design-system.md` at Commit A `efd9b46`): `34,668` raw UTF-8 bytes, `321` lines, `8,667` canonical tokens. Delta: -6,392 B / -118 lines / -1,598 tok. Size units: 34,668 B = 33.86 KiB = 34.67 kB. The file is above both the 26,000 B decimal bound (by 8,668 B) and the 26,624 B binary bound (by 8,044 B); this is a documented deviation from the size goal, not target compliance, and preserving every normative rule took precedence. Verified per-section breakdown (raw UTF-8 bytes and lines per `## ` section, summing to 34,668 B / 321 lines): preamble 257 B / 4 lines; Fast Shorthand 71 B / 3; Mission 315 B / 5; Requirement Over Implementation 2,145 B / 20; The 5-Layer UI Component Architecture 845 B / 12; Preconditions 581 B / 8; Visual Mockup & Figma Ingestion 1,790 B / 16; Design Ceremony Tiers (D0–D3) 1,214 B / 13; Workflow Steps 19,025 B / 175; Completion Criteria 657 B / 8; No-DESIGN.md Visual Floor 2,287 B / 17; UI Delivery Gate Checklist 5,481 B / 40. Commit A adds +150 B and +37 tok for the explicit conditional section-rhythm trigger; the line count is unchanged.
- New (`docs/references/design-system-reference.md`): `10,990` raw UTF-8 bytes, `152` lines, `2,748` canonical tokens at `71d6dac`; unchanged at Commit A `efd9b46`; `11,213` raw UTF-8 bytes, `152` lines, `2,803` canonical tokens in the final tree after the Commit B preamble broadening (+223 B / +0 lines / +55 tok). The reference is outside the workflow totals. The preamble now matches every extracted category (mockup mechanics, extended architecture diagrams, section-rhythm layout patterns, utility/operator theme presets, deep reference tables, extended component examples) and still states that the reference is conditional supplementary material, not an independent policy authority, naming the authoritative surfaces it must not override. The `11,213` B is gross reference size; it is not the `6,392` B net workflow reduction.
- Full workflow set: `135,234` -> `133,636` canonical tokens (-1,598). Core-six: `30,977` unchanged. Directive weights `2,369` Balanced / `1,424` Lite unchanged.
- No `docs/STATE.md` guard threshold, ceremony definition, or validator rule changed.

## Acceptance Criteria
- [x] **AC-915-1**: Every normative UI contract rule stays inline in `workflows/design-system.md`: D0–D3 design ceremony tiers, Surface Mode gate, External Design Skill Delegation (single-owner rule, Hallmark/Impeccable), No-DESIGN.md Visual Floor, all 8 workflow steps, Completion Criteria, Design Study Protocol, both `(A)` and `(B)` gate parts, and the applicability rules named by the issue; no rule moves into the reference or becomes optional.
  - **Result**: `Complete locally`
  - **Evidence**: `Independent diff review against the pre-edit file; all 41 behavioral assertions pass (AC-915-3).`
- [x] **AC-915-2**: Genuinely optional material is extracted to `docs/references/design-system-reference.md` with explicit on-demand load triggers: input modalities, the 4-stage ingestion sequence, the 5-point blindspot checklist, the architecture diagram, section-rhythm examples, the utility/operator preset values, and the full CVA component sample. The reference carries an authority-ownership preamble that names `workflows/design-system.md` and the canonical protocols as authoritative in their domains.
  - **Result**: `Complete locally`
  - **Evidence**: `docs/references/design-system-reference.md preamble, broadened to every extracted category; load triggers in workflows/design-system.md (5-Layer, Visual Mockup, Step 4, Step 1 item 6, and the explicit #section-rhythm-patterns trigger at the rhythm rule).`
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
  - **Result**: `Complete locally; Commit 1 71d6dac carries the implementation set, Commit 2 64ab16d is the first docs-only anchor commit, Commit 3 a26ba1a refreshes this record, Commit A efd9b46 adds the explicit conditional section-rhythm trigger, Commit B 299aa63 is the docs-only restatement, and Commit C 7458171 is the final docs-only provenance clarification.`
  - **Evidence**: `Commit 1 71d6dac89c738c22a2033b39c5f7af3ebe6434d7; Commit 2 64ab16d33e3e9233efd32de80cebf3e3014ea54b; Commit 3 a26ba1ae8c8846636ab53eccf00d3207c2f10f36; Commit A efd9b464c7e61bc73eeab506d3fa708183a2373f; Commit B 299aa63a658d4378ea2ce500405fd40de7069058; Commit C 745817162c80f11911a7c66bbb6451165ddbf44d; merge commit befea1900065a53878162a0f07a36c6e4dde088b; docs/BENCHMARKS.md banner, footnote and both #915 §11 rows anchored per commit; check-changelog-entry PASS.`
- [x] **AC-915-7**: Size and units are reported consistently across this record, `CHANGELOG.md`, `docs/BENCHMARKS.md`, and the PR body, with both decimal kB and binary KiB stated; the exceedance is named plainly and a unit/trade-off clarification comment is posted on issue #915 without editing the issue body.
  - **Result**: `Complete`
  - **Evidence**: `Size Measurements above, including the verified per-section breakdown; CHANGELOG and BENCHMARKS entries; issue #915 comments (#issuecomment-7671020087 and pre-merge correction #issuecomment-7672282191 separating net workflow reduction from gross reference size).`
- [x] **AC-915-8**: Full dual-shell local verification passes, the PR exact-head Linux/Windows CI passes, and an adversarial final-head self-audit confirms inline normative rules, intact assertions, archive presence, benchmark anchor/formula, changelog completeness, record conformance, zero dangling links, and zero unauthorized file changes. Stop before merge; #915 stays open until authorized merge.
  - **Result**: `Complete; PR #920 merged via --merge and issue #915 closed as completed.`
  - **Evidence**: `Verification Evidence above; exact-head CI run 49111571221 passed 12/12 (0 skipped) on final PR head 745817162c80f11911a7c66bbb6451165ddbf44d; earlier runs 49101550637 (64ab16d), 49102836169 (a26ba1a), and 49109589864 (299aa63) each passed 12/12 with 0 skipped. PR #920 merged via --merge at 2026-12-13T12:59:19Z as befea1900065a53878162a0f07a36c6e4dde088b; main push run 49112532537 succeeded (Docs & Contracts, Change Classification, Staged Secret Scan passed; 6 code shards skipped); remote branch refactor/915-modularize-design-system deleted; issue #915 closed completed.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #915 modularization on refactor/915-modularize-design-system from 386772c: finalize merged #914 record, modularize workflows/design-system.md with extraction to docs/references/design-system-reference.md, archive-presence tests both shells, reference-link stubs both shells, two-commit benchmarks restatement anchored to the implementation commit, CHANGELOG entry, this Task Record; then dual-shell gates, push, PR referencing Refs #915, exact-head CI, adversarial self-audit. No merge/tag/release/issue closure.`
- **Soft Checkpoint**: `After both behavioral contract suites pass locally (benchmark-number checks land in Commit 2).`
- **Hard Checkpoint**: `After validate-execution-control --strict passes for both records, before push.`
- **Event-Driven Checkpoints**: `Any contract failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening a contract assertion, dropping a normative rule, or staging user-owned docs/STATE.md; any merge, tag, release, or issue closure without explicit human authorization.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory and forced termination is unavailable.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-13 11:40 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `None. PR #920 merged via --merge at 2026-12-13T12:59:19Z (befea19) and issue #915 closed as completed, completing the #911–#915 workflow modularization batch.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-13 11:40 UTC` | `Field Engineer` | `Scoped issue #915 from origin/main 386772c` | `refactor/915-modularize-design-system` |
| `planned` | `in_progress` | `2026-12-13 11:40 UTC` | `Field Engineer` | `Pre-edit inventory complete; modularization edits starting` | `41-assertion inventory per shell; 0 design-system POLICY_ANCHORS` |
| `in_progress` | `completed` | `2026-12-13 12:59 UTC` | `Maintainer (separate authorization)` | `PR #920 merged via --merge at 2026-12-13T12:59:19Z; issue #915 closed as completed` | `merge befea19; exact-head run 49111571221 on 7458171` |

## Evidence and Completion
- **Changed Files**:
  - `workflows/design-system.md` - `modularized: normative contract, 8 steps, Completion Criteria, Design Study Protocol and both gate parts inline; optional mechanics and deep reference material extracted`
  - `docs/references/design-system-reference.md` - `conditional supplementary reference with explicit authority ownership; the preamble load trigger covers every extracted category`
  - `scripts/tests/run-release-archive-export-tests.sh` - `archive + installed .promptkit presence assertions`
  - `scripts/tests/run-release-archive-export-tests.ps1` - `PowerShell twin presence assertions`
  - `scripts/tests/run-reference-link-tests.sh` - `fixture stub for the new reference (link-resolution harness)`
  - `scripts/tests/run-reference-link-tests.ps1` - `PowerShell twin fixture stub`
  - `docs/BENCHMARKS.md` - `documentation-only restatements in Commit 2 and Commit B, anchored to 71d6dac and to Commit A`
  - `CHANGELOG.md` - `[Unreleased] entry for #915 listing every actual changed file`
  - `docs/tasks/TASK-2026-12-13-914-modularize-route.md` - `finalized to completed after merged PR #919; CI shard description corrected to six total (2 Linux, 4 Windows)`
  - `docs/tasks/TASK-2026-12-13-915-modularize-design-system.md` - `this record`
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `None beyond this record.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `Runs 49101550637 (64ab16d), 49102836169 (a26ba1a), and 49109589864 (299aa63) each passed 12/12 jobs with 0 skipped. Bash gates ran in Bash and PowerShell gates ran in PowerShell 7.7.1, both in WSL against the native checkout. Results: behavioral contracts 1235/0; release-archive export 39/0 (archive built from HEAD, which carries the new reference); reference-link harness 10/0; validate-references --strict . PASS; validate-workflow-invocation PASS; measure-tokens --strict PASS; measure-per-task-tokens --strict PASS; measure-ceremony-overhead --strict PASS; measure-turbo-overhead --strict PASS; validate-execution-control --strict --authorization-baseline origin/main VALID, 126 records; check-changelog-entry PASS; check-math-labels PASS; scan-staged-secrets PASS; git diff --check PASS. Design-system: 41,060 B / 439 lines / 10,265 tok -> 34,668 B / 321 lines / 8,667 tok at Commit A (canonical); that is a net -6,392 B, not the reference's gross size. Reference: 11,213 B / 152 lines / 2,803 tok, outside the workflow totals. Size units: 34,668 B = 33.86 KiB = 34.67 kB, a documented deviation above both the 26,000 B decimal and 26,624 B binary references by 8,668 B and 8,044 B. Full set 135,234 -> 133,636 tok; core-six 30,977 tok unchanged. Per-section breakdown verified and recorded in Size Measurements. No check is claimed locally that did not complete locally. Deviation recorded: validate-execution-control maps execution state \`completed\` to board status \`Done\`, so the reconciled #914 record uses \`Done\` rather than the literal \`Completed\` named in the work order; the strict gate cannot pass with \`Completed\`.`
- **CI Evidence**: `Exact-head CI run 49111571221 on the final PR head 745817162c80f11911a7c66bbb6451165ddbf44d: 12/12 jobs passed, 0 skipped (Change Classification, Staged Secret Scan, Linux/Windows Docs & Contracts, 2 Linux + 4 Windows code shards = 6 code shards total, Lint & Validate per OS). Earlier exact-head runs each passed 12/12 with 0 skipped: 49101550637 (64ab16d), 49102836169 (a26ba1a), and 49109589864 (299aa63). Main push CI run 49112532537 on befea1900065a53878162a0f07a36c6e4dde088b succeeded (Docs & Contracts, Change Classification, Staged Secret Scan passed; 6 code shards skipped).`
- **Review Evidence**: `Human review of PR #920 completed before merge, and the maintainer gave separate explicit authorization to merge via --merge and close #915. No formal GitHub PR review submission (Approve / Request changes) is claimed. Pre-merge review requested the explicit conditional section-rhythm trigger and provenance corrections carried by efd9b46, 299aa63, and 7458171.`
- **Commit Evidence**: `Commit 1 71d6dac89c738c22a2033b39c5f7af3ebe6434d7 refactor(workflows): modularize design-system workflow (#915); Commit 2 64ab16d33e3e9233efd32de80cebf3e3014ea54b docs(benchmarks): restate design-system figures at 71d6dac (#915); Commit 3 a26ba1ae8c8846636ab53eccf00d3207c2f10f36 docs(tasks): record PR #920 and exact-head CI in the #915 record (#915); Commit A efd9b464c7e61bc73eeab506d3fa708183a2373f docs(workflows): add conditional section-rhythm trigger (#915); Commit B 299aa63a658d4378ea2ce500405fd40de7069058 docs(benchmarks): restate design-system figures at efd9b46 (#915); Commit C 745817162c80f11911a7c66bbb6451165ddbf44d docs(benchmarks): clarify design-system reference provenance (#915). Merge commit befea1900065a53878162a0f07a36c6e4dde088b (Merge pull request #920 from lowqualityloey/refactor/915-modularize-design-system). Explicit paths, no AI attribution trailer; post-merge housekeeping reconciliation follows on docs/reconcile-915-task-record.`
- **Pull Request Evidence**: `PR #920 (https://github.com/lowqualityloey/promptkit-os/pull/920) MERGED via --merge at 2026-12-13T12:59:19Z off main 386772c referencing Refs #915; final PR head 745817162c80f11911a7c66bbb6451165ddbf44d; merge commit befea1900065a53878162a0f07a36c6e4dde088b; remote feature branch refactor/915-modularize-design-system deleted; issue #915 closed as completed.`
- **Release Evidence**: `N/A - no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-915-1 through AC-915-8 all satisfied. Runs 49101550637 (64ab16d), 49102836169 (a26ba1a), 49109589864 (299aa63), and final exact-head CI 49111571221 (7458171) all passed 12/12 with 0 skipped; PR #920 merged via --merge into befea19; issue #915 closed as completed.`
- **Changed-File Summary**: `10 files: workflows/design-system.md, docs/references/design-system-reference.md, scripts/tests/run-release-archive-export-tests.sh, scripts/tests/run-release-archive-export-tests.ps1, scripts/tests/run-reference-link-tests.sh, scripts/tests/run-reference-link-tests.ps1, docs/BENCHMARKS.md, CHANGELOG.md, the finalized #914 Task Record, and this Task Record. No init, template, protocol, validator, setup-assert, or STATE-guard file changed; docs/STATE.md (user-owned, ignored) is never staged.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `completed; maintainer authorization to merge via --merge; 2026-12-13T12:59:19Z (merge befea19, issue #915 closed completed); reconciled post-merge.`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
