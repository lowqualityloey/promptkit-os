# Task Record: Persist human-approved project and subsystem goals (v2.14 Batch 1)
<a id="TASK-2026-12-30-v214-batch1-project-goals"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-30-v214-batch1-project-goals`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `Maintainer v2.14 Goal-Driven Engineering Batch 1 authorization, 2026-12-30; correction pass accepted 2026-12-30; final Batch 1 preparation, two local commits, branch push, and PR creation only; no merge; Batch 2 remains unauthorized.`
- **Owner / Actor**: `Freebuff agent (Buffy)`
- **Execution Scope**: `promptkit-os worktree /home/heyloey/personal/promptkit-os-v2.14-batch1 on branch feat/v2.14-project-goals; final Batch 1 preparation, two local commits, branch push and PR creation only; no merge.`
- **Approval Boundary**: `Final Batch 1 preparation, two local commits (implementation and docs-only benchmark-anchor maintenance), push of feat/v2.14-project-goals, and PR creation only. No merge, Batch 2 implementation, release, version bump, tagging, publishing, or Wave 4 actions.`
- **Created**: `2026-12-30 11:20 UTC`

## Boundaries
- **Objective**: `Persist human-approved project and subsystem goals with observable success signals through the existing project-profile and discovery-intake architecture, preserving legacy compatibility, governance and context economy.`
- **In Scope**:
  - `templates/project-profile-template.md`
  - `protocols/discovery-intake.md`
  - `workflows/onboard.md`
  - `workflows/plan.md`
  - `docs/WORKFLOW-MAP.md`
  - `docs/ADOPTION-GUIDE.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/tests/run-init-safety-tests.sh`
  - `scripts/tests/run-init-safety-tests.ps1`
  - `docs/tasks/TASK-2026-12-30-v214-batch1-project-goals.md`
- **Explicit Non-Goals**:
  - `Batch 2-4 implementation, merge, version bump, tags, releases, publishing or npm publication.`
  - `New workflows, mandatory artifacts such as GOALS.md or PRINCIPLES.md, new intake slots, default context reads, MCP dependencies, analytics, Wave 4 inspection or modification.`
- **Dependencies**: `None; existing PromptKit OS architecture, Bash/PowerShell test harnesses and working pwsh 7.7.1.`
- **Risk**: `Medium - workflow token growth changed published benchmark measurements; the maintainer authorized a narrow restatement of current Batch 1 measurements after corrections, preserving historical sections, baselines, thresholds, methodology and Wave 4 materials.`
- **Verification Condition**: `Bash and PowerShell Batch 1 assertions pass; fresh, legacy, approved and externally authoritative profile behavior passes; references, changelog, token-budget, ceremony, execution-control, onboarding, installer compatibility and release-archive gates pass; candidate archive/changelog and docs-only benchmark anchor restatement validate in isolated disposable environments; remeasured benchmark figures match published current totals and the provenance guard.`

## Acceptance Criteria
- [x] **AC-1**: `Approved project and subsystem goals are represented durably, subsystem scope needs no separate file, and existing authoritative goal documents are referenced instead of duplicated (B1-AC1, B1-AC2, B1-AC3).`
  - **Result**: `Pass`
  - **Evidence**: `templates/project-profile-template.md section 8; protocols/discovery-intake.md Goal Records; workflows/onboard.md projection rule.`
- [x] **AC-2**: `Unknown baselines, targets and measurements stay unknown; unapproved candidate goals remain non-authoritative; illustrative examples are never seeded as approved goals (B1-AC4, B1-AC5, B1-AC12).`
  - **Result**: `Pass`
  - **Evidence**: `Template section 8 is a compact non-authoritative empty placeholder; protocols/discovery-intake.md Goal Records rules 1-2 preserve unknown values and unapproved candidates; canonical and illustrative Baseline fields allow known qualitative or quantitative observations with evidence; docs/ADOPTION-GUIDE.md keeps an illustrative worked example.`
- [x] **AC-3**: `Legacy profiles without goals remain valid, and Bash/PowerShell profile initialization and upgrade behavior remains compatible (B1-AC6, B1-AC9).`
  - **Result**: `Pass`
  - **Evidence**: `Bash init-safety suite exit 0 with aligned Test 43 goal-section guard PASS. Focused PowerShell Test 43 harness exit 0: fresh compact non-authoritative empty placeholder, legacy profile byte-identical preservation, approved/external-authority byte-identical preservation. Focused PowerShell Test 13h same-host comparison: baseline and candidate both exit=0 blocks=1 PASS. Full PowerShell init-safety -SingleProcess runs in WSL timed out at 900s on both baseline and candidate at the same stage; the sharded 600s run completed for candidate only as RC=124 (documented separately; no Test 13h failure).`
- [x] **AC-4**: `Onboarding question limits, Minimal Planning's three inputs, lightweight ceremony and artifact/workflow counts stay unchanged (B1-AC7, B1-AC8, B1-AC10).`
  - **Result**: `Pass`
  - **Evidence**: `26 workflows, 9 protocols, 31 Markdown templates plus terminal-banner.txt (32 tracked template files); token-budget tests 8 passed; ceremony measurement unchanged; behavioral intake boundary and Minimal Planning assertions pass.`
- [x] **AC-5**: `Canonical identity, authority map, adopted example, references and Unreleased changelog remain aligned (B1-AC11).`
  - **Result**: `Pass`
  - **Evidence**: `docs/WORKFLOW-MAP.md GOAL identity and authority row; docs/ADOPTION-GUIDE.md scheduled-export example; validate-references Bash exit 0 (697 files) and PowerShell exit 0; prior correction-pass candidate archive validation Bash/PowerShell 39/0; prior correction-pass actual changelog gate PASS on candidate snapshot; changelog-gate tests 5/0 in both twins.`
- [x] **AC-6**: `Wave 4 remains untouched and excluded; no merge, Batch 2 implementation, release, version bump, tagging or publishing is performed; Balanced/Lite directives stay byte-identical; validation evidence records the authorized two-commit, push and PR delivery boundary.`
  - **Result**: `Pass`
  - **Evidence**: `Wave 4 absent/frozen with no Wave 4 path touched; Balanced/Lite directives byte-identical; no Batch 2 implementation, merge, release, version bump, tag or publishing action; git diff --check exit 0; authorized final preparation, two local commits, branch push and PR creation only.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - maintainer authorization message 2026-12-30 (AUTHZ-v214-batch1-project-goals-001)`
- **Authorization Checkpoint Reference**: `AUTHZ-v214-batch1-project-goals-001`
- **Soft Checkpoint**: `Around 60 minutes, advisory`
- **Hard Checkpoint**: `At or before 90 minutes, advisory`
- **Event-Driven Checkpoints**: `Milestone, scope expansion, handoff, or compaction`
- **Stop Conditions**: `Missing approval, failed verification, blocker, maintainer review boundary, or stop`
- **Host Timer Capability**: `This host has a timer-enforcement limitation: it does not provide an enforced hard-stop timer; elapsed-time checkpoints are advisory only.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-30 11:20 UTC`
- **Current Actor**: `Freebuff agent (Buffy)`
- **Next Action**: `Maintainer review and merge authorization after CI completes at the exact PR head; Batch 2 remains unauthorized until acceptance.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-30 11:20 UTC` | `Freebuff agent (Buffy)` | `Created` | `Maintainer Batch 1 authorization` |
| `planned` | `in_progress` | `2026-12-30 11:20 UTC` | `Freebuff agent (Buffy)` | `Local implementation started` | `Clean worktree on feat/v2.14-project-goals` |
| `in_progress` | `awaiting_review` | `2026-12-30 11:20 UTC` | `Freebuff agent (Buffy)` | `Local implementation and validation recorded; maintainer review requested` | `Verification Evidence below` |

## Evidence and Completion
- **Changed Files**:
  - `templates/project-profile-template.md` - optional section 8 compact non-authoritative empty goal projection placeholder
  - `protocols/discovery-intake.md` - canonical Goal Record schema, compact four-field projection, slot 2-only prompted discovery with explicit later approval, qualitative-or-quantitative baseline observations, unknown handling and authority rules
  - `workflows/onboard.md` - slot 2 prompted goal discovery, compact non-authoritative projection, existing-document references and legacy preservation
  - `workflows/plan.md` - optional approved-goal compact projection and explicit unknown-value handling without new rounds or artifacts
  - `docs/WORKFLOW-MAP.md` - canonical GOAL identity format and authority row aligned to slot 2-only prompted discovery with explicit later human approval
  - `docs/ADOPTION-GUIDE.md` - compact projection guidance and illustrative scheduled-export example aligned to Goal fields and policy provenance
  - `CHANGELOG.md` - Unreleased Batch 1 entry without version bump
  - `scripts/tests/run-behavioral-contract-tests.sh` - Bash 61 aligned goal-contract assertions/verdicts including projection subset, approval/unknown/external authority, slot 2, baseline observations and intake boundary
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin with the same 61 aligned goal-contract assertions/verdicts and intake boundary
  - `scripts/tests/run-init-safety-tests.sh` - Bash Test 43 empty/approved/unapproved/external-authority and byte-identical legacy preservation guard
  - `scripts/tests/run-init-safety-tests.ps1` - PowerShell twin Test 43 with explicit regex carriage-return escape and byte-identical preservation checks
  - `docs/BENCHMARKS.md` - narrow restatement of current Batch 1 totals, per-task/turbo/tokenizer tables, reductions, banner and anchor note with historical sections preserved; final review alignment updates only the discovery-intake tokenizer row to 7,887 / 6,850 / 6,814 / 0.869
  - `docs/tasks/TASK-2026-12-30-v214-batch1-project-goals.md` - this Task Record
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Base verified against GitHub main 94f1b0dc5c8dbdebef2e3f34e15ef4416aad313a on 2026-12-30; implementation branch HEAD remains 94f1b0dc5c8dbdebef2e3f34e15ef4416aad313a with uncommitted changes. Bash behavioral-contract suite exit 0: 1415 passed / 0 failed (61 aligned goal-contract assertions/verdicts including template section 8 projection guard, empty/approved/unapproved/external-authority cases, slot 2/no-new-budgets boundary, baseline observation wording, workflow-map goal authority and intake-boundary verdict). PowerShell behavioral-contract suite via /usr/bin/pwsh with Git history exit 0: 1414 passed / 0 failed. Bash init-safety suite exit 0 with aligned Test 43 goal-section guard PASS; PowerShell focused Test 43 harness exit 0 with raw-byte legacy and approved/external preservation checks and section 8 fixture placement checks; PowerShell focused Test 13h same-host/invocation comparison baseline exit=0 blocks=1 PASS and candidate exit=0 blocks=1 PASS. Full PowerShell init-safety -SingleProcess timed out at 900s on both baseline and candidate at the same stage in WSL; the sharded 600s candidate-only run completed as RC=124; these full-suite timeouts are recorded separately and are not a Test 13h failure. Strict measurements after all corrections: bash scripts/measure-tokens.sh --strict exit 0 (Balanced 2405/2425, Lite 1447/1450; static reductions 93%/96% and directive sizes 9,621 B / 5,789 B unchanged); bash scripts/measure-per-task-tokens.sh --strict exit 0 (pk:fix 12153/11195, pk:plan Balanced 22704 / Lite 21746 vs baseline 24666, rounded reductions 8%/12%, pk:ship 21977/21019, all PASS); bash scripts/measure-ceremony-overhead.sh exit 0 (L0/L1 0, L2 998, L3 14313, shared 1102); bash scripts/measure-turbo-overhead.sh --strict exit 0 (pk:plan 22704, range 25359-45658, multiplier 1.12x-2.01x); bash scripts/measure-tokenizer-delta.sh exit 0 with tiktoken 0.14.0 (plan.md 8957/7362/7350/0.822; discovery-intake.md 7887/6850/6814/0.869); PowerShell measurement twins measure-tokens.ps1 -Strict, measure-per-task-tokens.ps1 -Strict and measure-turbo-overhead.ps1 -Strict PASS. Full workflow set 137,305 tok vs historical baseline 136,503 tok (pre-correction candidate 137,007; delta +802 vs baseline). Reference validation: Bash validate-references.sh exit 0 (697 files), PowerShell validate-references.ps1 exit 0; reference-link tests Bash 76 passed/0 failed and PowerShell 74 passed/0 failed. Execution-control strict exit 0 (VALID|RECORDS=144|ROOT=.), fixtures exit 0, properties exit 0 (5 examples/100 iterations PASS). Onboarding provenance 16 cases and divergence 4 cases passed in both Bash and PowerShell; plan handoff 30/0 both; profile matrix Bash 20/0 and PowerShell 20/0; projection parity both exit 0; playbook contract tests Bash and PowerShell pass; doctor Bash 146/0. Token-budget regression tests Bash 8 passed/0 failed; PowerShell token-budget regression twin fails identically on baseline and candidate with pre-existing trap Cleanup scope error under pwsh 7.7.1 Linux (not fixed; out of scope; production measure-tokens.ps1 -Strict passes). PowerShell doctor twin exceeded its 120s WSL timeout while Bash doctor passed 146/0. Prior correction-pass candidate archive/changelog validation in isolated disposable clone f5f20d1: release-archive export suite Bash 39/0 and PowerShell 39/0; actual changelog gate PASS (94f1b0d..candidate snapshot); changelog-gate tests 5/0 in both twins. Prior correction-pass docs-only anchor restatement validation in disposable clone commit 3c0f06b: measured-input drift empty and Bash behavioral suite 1411/0 including benchmark provenance anchor check. git diff --check exit 0; Balanced/Lite directive files unchanged; counts unchanged from baseline (26 workflows, 9 protocols, 32 tracked template files); Wave 4 absent/frozen; final preparation pass: actual GitHub main verified via git ls-remote origin refs/heads/main and GitHub API as 94f1b0dc5c8dbdebef2e3f34e15ef4416aad313a (local origin/main stale at 8a1ce6f); minor review wording aligned in docs/WORKFLOW-MAP.md, protocols/discovery-intake.md, CHANGELOG.md and both behavioral twins; Bash behavioral 1415/0 and PowerShell behavioral 1414/0; Bash and PowerShell strict tokenizer gates exit 0 with discovery-intake row 7,887 / 6,850 / 6,814 / 0.869 and plan/directive rows unchanged; Bash and PowerShell validate-references exit 0; git diff --check exit 0; Balanced/Lite directives byte-identical; no Batch 2 implementation, merge, release, version bump, tag or publishing action; Wave 4 absent/frozen. Execution-control strict with --authorization-baseline 94f1b0dc5c8dbdebef2e3f34e15ef4416aad313a exit 0 (VALID|AUTHORIZATION_EVIDENCE=COMPLETE; VALID|RECORDS=144|ROOT=.); authorization-evidence validator exit 0 (VALID|AUTHORIZATION_EVIDENCE=COMPLETE); docs-only benchmark-anchor maintenance commit restates docs/BENCHMARKS.md banner, current tables, and §11 to implementation SHA c50303d763c063ddcc156f6e187179d14650c3d7 and updates Task Record commit evidence without measured-input changes.`
- **CI Evidence**: `Pending PR creation and exact-head CI after the two-commit delivery; no merge authorized.`
- **Review Evidence**: `Prior correction-pass focused read-only auditor review completed with no blocking findings; its worthwhile findings were resolved (current benchmark restatement dates corrected to 2026-12-30; PowerShell Test 43 strengthened to raw-byte legacy and approved/external preservation comparison; approved/external fixture placement anchored to section 8; Task Record template-count and timeout wording reconciled; exact projected bullet shape kept compact to avoid duplicating schema syntax). Final preparation pass aligned the minor review wording findings, added matching Bash/PowerShell assertions, updated only the discovery-intake tokenizer row and reran affected checks. Final read-only auditor review completed with no behavioral blocking findings; worthwhile Task Record findings resolved (AC-6 boundary wording reconciled, prior-pass evidence provenance labeled consistently, review disposition recorded, and final-pass validation wording trimmed). Maintainer review and merge authorization pending.`
- **Commit Evidence**: `Implementation commit c50303d763c063ddcc156f6e187179d14650c3d7 (feat(goals): add v2.14 Batch 1 persistent Goal Records); docs-only benchmark-anchor maintenance commit immediately follows with empty measured-input drift, and its SHA is reported in the PR/session and not embedded in itself.`
- **Pull Request Evidence**: `Pending PR creation after authorized branch push; URL reported in the session and not embedded in this record.`
- **Release Evidence**: `N/A - no release, tag or version bump authorized.`
- **Blocker and Resume Condition**: `No blocker; stop for maintainer merge authorization after CI completes at the exact PR head. Batch 2 remains unauthorized until maintainer acceptance. Docs-only benchmark-anchor maintenance commit immediately follows implementation commit c50303d with empty measured-input drift; branch push and PR creation are authorized next.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass; AC-5 Pass; AC-6 Pass`
- **Changed-File Summary**: `12 tracked files plus this Task Record: compact non-authoritative optional goal projection; canonical Goal Record schema, final review wording alignment, and authority boundaries; onboarding/planning/adoption workflow alignment; remeasured current benchmark figures; Unreleased changelog; aligned Bash/PowerShell behavioral and init-safety test twins; and the execution-control evidence in this record.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Awaiting maintainer review and merge authorization only; no merge authorized. Final Batch 1 preparation pass recorded 2026-12-30 14:08 UTC and updated 2026-12-30 14:18 UTC; final read-only auditor review completed with no behavioral blocking findings and worthwhile findings resolved; authorization-evidence and strict execution-control baseline checks rerun after Task Record edits; PR CI monitoring pending in the handoff.`

Transition rows use the canonical edges from the full template; the last row matches Execution State.


### Durable Authorization Checkpoints

<a id="AUTHZ-v214-batch1-project-goals-001"></a>

- **Authorization Checkpoint ID**: `AUTHZ-v214-batch1-project-goals-001`
- **Declared Boundary**: `pr`
- **Verbatim Human Instruction**: `I accept the v2.14 Batch 1 correction pass. Authorize final Batch 1 preparation, local commits, push and PR creation only. No merge authorization. 1. Resolve the following minor review findings before committing. - Align docs/WORKFLOW-MAP.md and the abbreviated Goal Records description in protocols/discovery-intake.md with the canonical rule that slot 2 is the only prompted discovery opportunity and explicit subsequent human approval remains permissible. - Align the illustrative Baseline field with the canonical qualitative-or-quantitative observation rule. 2. Remeasure affected inputs after these edits. - Update only genuinely affected current measurements. - Preserve historical evidence and thresholds. - Keep Balanced and Lite directives byte-identical. - Rerun affected Bash and PowerShell validation. - Preserve the existing disclosed PowerShell timeout and pre-existing regression limitations. 3. Verify the actual GitHub main reference before proceeding. 4. Execute the normal Batch 1 commit sequence. - Create the atomic implementation commit. - Create the immediately following documentation-only benchmark-anchor maintenance commit referencing the actual implementation SHA. - Verify measured-input drift is empty between those commits. - Include the complete Task Record and execution-control evidence using the repository's established conventions. 5. Push the existing feature branch and open the Batch 1 PR. - Include a concise implementation summary. - Include before/after measurements. - Include validation results and known limitations. - Monitor all applicable CI checks through completion. - Report any failures without weakening tests or gates. 6. Preserve all boundaries. - No Batch 2 implementation yet. - No merge, release, version bump, tagging or publishing. - Wave 4 remains completely frozen and excluded. - No Wave 4 execution, modifications, credential access, live provider calls or spending. Record the following Batch 2 carry-forward requirement: make both Test 43 twins section-aware so adding a subsequent principles section cannot cause goal fixtures to remove, overwrite or accidentally populate that section. Return the implementation SHA, maintenance SHA, PR URL, CI results, final measurements and merge-readiness assessment. Stop for maintainer merge authorization.`
- **Instruction Source**: `Maintainer message in the current 2026-12-30 agent session accepting the v2.14 Batch 1 correction pass and authorizing final Batch 1 preparation, local commits, branch push, and PR creation only; no merge.`
- **Frozen Task and Milestone Scope**: `v2.14 Goal-Driven Engineering Batch 1 final preparation on feat/v2.14-project-goals from actual GitHub main 94f1b0dc5c8dbdebef2e3f34e15ef4416aad313a: resolve minor review wording findings, remeasure only affected current inputs, verify actual GitHub main, create atomic implementation commit followed by docs-only benchmark-anchor maintenance commit with empty measured-input drift, include complete Task Record and execution-control evidence, rerun affected Bash/PowerShell validation, push branch and open PR with summary, before/after measurements, validation results and known limitations, monitor CI; no merge, no Batch 2 implementation, no release/version bump/tag/publishing, and Wave 4 frozen/excluded with no execution, modification, credential access, live provider calls or spending.`
- **Batch Authorization Reference**: `N/A`

### Batch 2 Carry-Forward Requirements

- Make both Test 43 twins section-aware so adding a subsequent principles section cannot cause goal fixtures to remove, overwrite, or accidentally populate that section.

### Commit Evidence Entries

- **Commit Evidence Entry**: `c50303d feat(goals): add v2.14 Batch 1 persistent Goal Records; Authorization Checkpoint Reference: AUTHZ-v214-batch1-project-goals-001; Authorization Source: maintainer 2026-12-30 final Batch 1 authorization (two local commits, push, PR only; no merge)`
