# Task Record: Durable human-approved Engineering Decision Principles (v2.14 Batch 2)
<a id="TASK-2026-12-30-v214-batch2-engineering-principles"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-30-v214-batch2-engineering-principles`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `Maintainer-approved v2.14 Batch 2 Engineering Decision Principles implementation plan and 2026-12-30 refinements; 2026-12-31 focused correction pass accepted; final local preparation, atomic implementation commit, docs-only benchmark-anchor maintenance commit, branch push, PR creation and CI monitoring only; no merge, release, version bump, tag or publishing; Batch 3 excluded; Wave 4 frozen and excluded.`
- **Owner / Actor**: `Freebuff agent (Buffy)`
- **Execution Scope**: `Batch 2 delivered from feat/v2.14-engineering-principles on base 66084ab. Codex completed the authorized merge and isolated this Task Record on docs/967-v214-batch2-closeout.`
- **Approval Boundary**: `Maintainer authorized merging PR #967 at c716c52fa46c2953e56d6b66b13127e3db321292 and a separate docs-only closeout PR through CI monitoring. No closeout merge. Batch 3 planning only.`
- **Created**: `2026-12-30 16:55 UTC`

## Boundaries
- **Objective**: `Implement durable, human-approved Engineering Decision Principles through existing PromptKit OS artifacts, preserving authority boundaries, provenance, legacy compatibility, configuration determinism, dual-shell validation and context economy.`
- **In Scope**:
  - `protocols/discovery-intake.md`
  - `templates/project-profile-template.md`
  - `workflows/plan.md`
  - `workflows/research.md`
  - `workflows/onboard.md`
  - `docs/WORKFLOW-MAP.md`
  - `docs/ADOPTION-GUIDE.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/tests/run-init-safety-tests.sh`
  - `scripts/tests/run-init-safety-tests.ps1`
  - `docs/tasks/TASK-2026-12-30-v214-batch2-engineering-principles.md`
- **Explicit Non-Goals**:
  - `Closeout PR merge, release, version bump, tags, publishing, Batch 3 implementation; any Wave 4 modification, execution, remeasurement, credential access, provider call or spending.`
  - `New mandatory artifacts such as PRINCIPLES.md, new workflows, protocols, templates, intake slots or questions, unconditional context reads, installer rewrite, or changes to Balanced/Lite directives.`
- **Dependencies**: `None; existing PromptKit OS architecture, Bash and PowerShell test harnesses, and working pwsh 7.7.1.`
- **Risk**: `Medium - workflow, protocol and template token growth changes published current benchmark figures; the maintainer narrowly authorized restating only affected current Batch 2 measurements while preserving historical evidence, baselines, thresholds and methodology.`
- **Verification Condition**: `Onboarding provenance-type and active-only §9 corrections pass Bash and PowerShell positive/negative behavioral contracts; Bash full init-safety suite and focused PowerShell Test 43 section-aware fixtures pass with restored Batch 1/Batch 2 guards, negative controls and section-aware fixtures preserved; strict token, tokenizer, token-budget, per-task, ceremony and Turbo gates pass with byte-identical Balanced/Lite directives; reference, onboarding, profile, handoff, projection, playbook, execution-control, authorization, changelog and candidate archive validation pass; disclosed pre-existing PowerShell limitations are preserved; git diff --check exits 0; one focused final read-only review is completed with concrete findings resolved.`

## Acceptance Criteria
- [x] **AC-1**: `Canonical Principle Record authority, schema, provenance, and compact §9 projection are defined in existing artifacts; source wins on conflict; no new mandatory artifact.`
  - **Result**: `Pass`
  - **Evidence**: `protocols/discovery-intake.md §G compact five-rule Principle Records schema with canonical DECISION-*/anchored-policy provenance, templates/project-profile-template.md §9 single-line compact non-authoritative placeholder, docs/WORKFLOW-MAP.md identity/authority row; behavioral contract assertions and verdicts pass in both shells.`
- [x] **AC-2**: `Project-wide and subsystem applicability, mandatory-constraint precedence, authorization precedence, and conflict handling are explicit; unresolved conflicts are surfaced.`
  - **Result**: `Pass`
  - **Evidence**: `protocols/discovery-intake.md authority and conflict rules, workflows/plan.md and research.md conditional usage; behavioral contract checks cover mandatory/authorization precedence, project/subsystem scope, equal-specificity conflict and explicit human-approved supersession with provenance and no timestamp inference.`
- [x] **AC-3**: `Approval is explicit and human-owned; no automatic promotion; candidates remain assumptions or Later-ledger items; no new intake slot or question.`
  - **Result**: `Pass`
  - **Evidence**: `protocols/discovery-intake.md approval/no-auto-promotion rules (explicit human approval may be captured through existing workflows; workflow records provide evidence pointing to a confirmed DECISION-* or anchored policy; generic notes, observations, and assumptions cannot establish approval alone), workflows/onboard.md active-only approved projection with verified canonical provenance and superseded exclusion; behavioral approval/provenance assertions pass in both shells; no new slot or question added.`
- [x] **AC-4**: `Planning/research integration is conditional and does not change Minimal Planning inputs, L0/L1 ceremony, or unconditional context reads; no auto-created ADRs or principles.`
  - **Result**: `Pass`
  - **Evidence**: `workflows/plan.md and workflows/research.md conditional principle integration with conditional owning-record/source verification before applying unclear meaning or status and no identifier-only inference; strict ceremony measurement unchanged for L0/L1; Minimal Planning and no-unconditional-read behavioral verdicts pass; no new phase, workflow or artifact introduced.`
- [x] **AC-5**: `Legacy profiles and Intake Records without principles remain valid; installer updates preserve legacy bytes and preserve existing approved/external entries.`
  - **Result**: `Pass`
  - **Evidence**: `Restored Batch 1 fresh-profile §8 assertions in both Test 43 twins inside section-scoped fresh §8/§9 guards applied to the actual freshly installed profile (non-authoritative empty placeholder, empty-by-default guidance, compact Goal ID/Scope/Source/optional observable signal fields, no unapproved candidates, no seeded GOAL-* entries); focused negative controls reject appended populated GOAL-*/PRINCIPLE-* lines, populated Goal ID/Principle ID fields, and removed placeholder text. Section-aware fixtures cover fresh, legacy, §8-only, §9-only, both populated, approved plus externally authoritative, subsequent §10, user content/footer and EOF; explicit fixture order assertion verifies §9 < §10 < profile/tracking metadata footer; LF byte-identical no-op verified; Bash full init-safety suite exit 0 and focused PowerShell Test 43 harness exit 0.`
- [x] **AC-6**: `Both Test 43 twins are section-aware, preserve §8 and §9 independently, and handle subsequent sections, LF/CRLF fixtures, fresh/legacy/approved/external cases.`
  - **Result**: `Pass`
  - **Evidence**: `Section guards use exact/fixed-string placeholder checks and reject populated field/ID lines with optional bold markers; section helpers delimit by earliest of next ## heading, profile/tracking machine-readable metadata footer or EOF; focused PowerShell Test 43 and Bash full suite pass, including negative controls and slice exclusions for §10, profile/tracking footer, and independent §8/§9 boundaries; CRLF normalization is tested separately with disclosed installer normalization (Bash metadata lines, PowerShell full-file LF), with no claim of arbitrary CRLF byte preservation.`
- [x] **AC-7**: `Bash and PowerShell behavioral contract twins have matched new coverage and pass with zero failures; references, changelog, execution-control, authorization, profile/onboarding gates pass.`
  - **Result**: `Pass`
  - **Evidence**: `Final behavioral results reported by the implementer at c716c52: Bash 1512/0 and PowerShell 1511/0 (six parity cases plus 88 Batch 2 assertions plus 3 verdicts per twin, including positive/negative decision/policy provenance, protocol-checklist canonical policy provenance, canonical provenance preservation, superseded exclusion, stale-projection reconciliation and explicit §9-add authorization coverage); reference-link Bash 76/0 and PowerShell 74/0; strict reference/execution-control/authorization validators rc=0 in both shells; onboarding divergence 4/4 both, provenance 16/16 both, plan handoff 30/0 both, profile matrix 20/0 both, projection parity and playbook contracts pass both, doctor Bash 146/0 and PowerShell 147/0, execution-control fixtures Bash 32+13 and PowerShell 32+13 with properties 5x100 both, authorization fixtures Bash 18 cases and PowerShell 12 scenarios, token-budget Bash 8/0 and PowerShell pre-existing Cleanup trap failure, changelog gate tests 5/0 both, milestone Bash 31 cases; all strict measurements pass in both shells; disclosed pre-existing PowerShell limitations preserved.`
- [x] **AC-8**: `Balanced and Lite directives stay byte-identical; workflow/protocol/template counts stay 26/9/32; no new workflows, intake slots, questions, or unconditional reads.`
  - **Result**: `Pass`
  - **Evidence**: `Balanced sha256 ccd0993e... and Lite sha256 27d462d7... unchanged; strict token gates pass; counts remain 26 workflows, 9 protocols and 32 tracked template files; no new workflow, protocol, template, slot, question or unconditional read.`
- [x] **AC-9**: `docs/WORKFLOW-MAP.md, docs/ADOPTION-GUIDE.md, and Unreleased CHANGELOG.md match the final contract; no version bump, tag, release, or publishing.`
  - **Result**: `Pass`
  - **Evidence**: `Authority/identity docs and illustrative adoption example updated; CHANGELOG.md has only an Unreleased Added entry; no version bump, tag, release or publishing action; candidate changelog gate PASS in Bash and PowerShell.`
- [x] **AC-10**: `Token estimates are replaced by strict measurements; implementation commit followed immediately by docs-only benchmark-anchor commit is authorized with empty measured-input drift.`
  - **Result**: `Pass`
  - **Evidence**: `Strict measurements replace planning estimates: full set 138,063 tok (+758 from last committed c50303d), core-six 33,188, protocol 9,583/8,127/8,086/0.848, template 4,635 -> 4,753 (+118 tok / +474 B), onboard 8,940 -> 9,338 (+398 tokens), protocol 7,887 -> 9,583 (+1,696), plan 9,130/7,508/7,494/0.822, pk:plan 22,877/21,919, Turbo pk:plan 22,877 / 25,532-46,004; docs/BENCHMARKS.md restates only affected current figures with historical measurements, baselines, methodology and thresholds preserved; implementation commit is followed immediately by the docs-only benchmark-anchor maintenance commit, measured-input drift between them is verified empty, and the maintenance SHA is reported in the PR/session and not embedded in itself.`
- [x] **AC-11**: `PowerShell limitations stay disclosed; no test or gate is weakened.`
  - **Result**: `Pass`
  - **Evidence**: `Pre-existing PowerShell token-budget Cleanup trap failure reproduced on base clone and preserved; focused PowerShell Test 43 harness passes with restored fresh §8/§9 guards and negative controls; full PowerShell init-safety remains documented as blocked at pre-existing Test 41e before Test 43; existing PowerShell milestone-halt timeout limitation preserved; no test or gate weakened.`
- [x] **AC-12**: `No Wave 4 changes, execution, remeasurement, credentials, provider calls, or spending.`
  - **Result**: `Pass`
  - **Evidence**: `Wave 4 untouched and absent from all diffs and runs; no credential access, provider call or spending; only Batch 2 scoped paths modified.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Soft Checkpoint**: `Around 60 minutes of active work; review before implementation completion`
- **Hard Checkpoint**: `At or before 90 minutes of active work; stop for maintainer review at completion`
- **Event-Driven Checkpoints**: `Scope expansion, blocker, handoff, compaction or maintainer review request`
- **Stop Conditions**: `Missing approval, failed verification requiring rework, scope expansion, or maintainer review stop`
- **Host Timer Capability**: `No live host timer or forced termination is available in this session; wall-clock limits are advisory and not mechanically enforced.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-30 16:55 UTC`
- **Current Actor**: `Codex`
- **Next Action**: `No implementation remaining. Maintainer review of the separate closeout PR is pending.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-30 16:55 UTC` | `Freebuff agent (Buffy)` | `Created from approved Batch 2 implementation plan and authorization` | `Maintainer 2026-12-30 message` |
| `planned` | `in_progress` | `2026-12-30 16:55 UTC` | `Freebuff agent (Buffy)` | `Local implementation and validation started` | `Clean worktree on feat/v2.14-engineering-principles` |
| `in_progress` | `awaiting_review` | `2026-12-30 16:55 UTC` | `Freebuff agent (Buffy)` | `Local implementation and validation complete; maintainer review requested` | `Verification Evidence below` |
| `awaiting_review` | `completed` | `2026-12-31 03:47 UTC` | `Codex` | `Maintainer accepted Batch 2 and authorized merge` | `PR #967, merge 91f1c91, CI 52896147279` |

## Evidence and Completion
- **Changed Files**:
  - `protocols/discovery-intake.md` - optional §G canonical Principle Records schema with five compact rules covering approval/canonical provenance, conditional source verification, authority/precedence/conflicts/supersession, missing/stale/conflicting source handling with read-only non-mutation, and evidence-based challenges; human-review checklist aligned to canonical project-relative anchored policy provenance
  - `templates/project-profile-template.md` - single-line compact non-authoritative empty §9 Engineering Decision Principles placeholder before footer, defining authorized-edit reconciliation and canonical §G pointer
  - `workflows/plan.md` - compact optional conditional approved-principle reference with conditional owning-source verification, no read-only profile mutation, canonical §G deferral, and no duplicate completion bullet
  - `workflows/research.md` - compact conditional principle compatibility check with conditional source verification, evidence-based reconsideration recommendations and no duplicate completion bullet
  - `workflows/onboard.md` - compact active-only approved §8/§9 projection preserving confirmed-decision versus anchored-policy provenance, excluding superseded records and preserving historical identity, authorized-edit-only stale reconciliation, legacy-profile preservation with explicit-edit-only §9 addition, restored fresh empty-placeholder wording and no new question/slot
  - `docs/WORKFLOW-MAP.md` - PRINCIPLE identity, approval capture via existing workflows, canonical DECISION-*/anchored-policy provenance, compact projection and canonical §G authority summary
  - `docs/ADOPTION-GUIDE.md` - illustrative approval-through-existing-planning-record example pointing to canonical anchored policy, conditional verification, read-only non-mutation and challenge recommendation
  - `CHANGELOG.md` - Unreleased Added Batch 2 entry without version bump covering canonical provenance preservation, active-only approved projection excluding superseded records, conditional verification and restored §8 guards
  - `docs/BENCHMARKS.md` - narrow restatement of final affected current measurements (full set 138,063 tok; onboarding +398; historical evidence, baselines, methodology and thresholds preserved), with implementation-anchor update in the immediately following docs-only commit
  - `scripts/tests/run-behavioral-contract-tests.sh` - Bash Batch 2 behavioral contracts (88 assertions and 3 verdicts) with positive and negative decision/policy provenance, protocol-checklist policy-format, approved/superseded, stale-projection and §9-add authorization coverage
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin Batch 2 behavioral contracts (88 assertions and 3 verdicts) with matching positive and negative decision/policy provenance, protocol-checklist policy-format, approved/superseded, stale-projection and §9-add authorization coverage
  - `scripts/tests/run-init-safety-tests.sh` - section-aware Test 43 helpers, restored Batch 1 fresh §8 assertions, fresh §8/§9 guards with negative controls, and legacy/section/footer/EOF/LF/CRLF fixtures
  - `scripts/tests/run-init-safety-tests.ps1` - PowerShell twin section-aware helpers, restored Batch 1 fresh §8 assertions, fresh §8/§9 guards with negative controls, and fixtures
  - `docs/tasks/TASK-2026-12-30-v214-batch2-engineering-principles.md` - this Task Record
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Before parity fixups, Bash behavioral 1506/0; PowerShell behavioral 1505/0; Bash full init-safety exit 0; focused PowerShell Test 43 harness exit 0 including restored fresh §8 guards, fresh §8/§9 guards and negative controls with explicit §9 < §10 < profile/tracking footer order; strict token gates Bash/PowerShell pass (Balanced 2405 tokens/9621 B sha256 ccd0993e..., Lite 1447/5789 B sha256 27d462d7..., directives byte-identical); strict per-task/ceremony/turbo/tokenizer-delta gates pass both shells, final tokenizer rows plan 9130/7508/7494/0.822 and protocol 9583/8127/8086/0.848, full set 138,063, core-six 33,188, pk:plan 22,877/21,919, pk:fix 12,153/11,195, pk:ship 21,977/21,019, Turbo pk:plan 22,877 / 25,532-46,004, template 4635 -> 4753 (+118), onboard 8940 -> 9338 (+398 tokens), protocol 7887 -> 9583 (+1,696); strict reference validators rc=0 both shells and reference-link tests Bash 76/0, PowerShell 74/0; onboarding divergence 4/4 both; provenance 16/16 both; plan handoff 30/0 both; profile matrix 20/0 both; projection parity and playbook contracts pass both; doctor Bash 146/0, PowerShell 147/0; execution-control fixtures Bash/PowerShell 32+13 rc=0 and properties 5x100 pass both; strict execution-control VALID|RECORDS=145 both shells; authorization fixtures Bash 18 cases and PowerShell 12 scenarios rc=0 with strict authorization evidence validator VALID|AUTHORIZATION_EVIDENCE=COMPLETE both shells; milestone halt fixtures Bash 31 cases rc=0 (PowerShell timed out under existing local limitation); changelog gate tests 5/0 both; token-budget regression Bash 8/0 and PowerShell pre-existing Cleanup trap failure; final candidate archive/changelog validation in an isolated disposable clone from base 66084ab containing the 14 candidate files (13 modified tracked files plus this Task Record) passed: candidate changelog gate PASS Bash/PowerShell, release-archive verification fixtures rc=0, archive export tests 39/0 Bash and 39/0 PowerShell with validate-references strict passing inside extracted tree; git diff --check rc=0; Final parity controls passed 6/6 in each shell. Post-merge comparison from 8e08c84 shows no measured input changes.`
- **CI Evidence**: `PR #967 final head c716c52fa46c2953e56d6b66b13127e3db321292 passed run 52893870908 (12 success, W2.1a skipped). Post-merge main 91f1c91a20f3928c86e1e23827b83e0fb6f93607 passed run 52896147279 (4 success, 9 skipped).`
- **Review Evidence**: `Final focused read-only review of corrected onboarding provenance/projection behavior, benchmark restatement and Task Record completed. One concrete finding resolved: protocols/discovery-intake.md §G human-review checklist used non-canonical policy: <path>#<anchor>; it now uses policy: <project-relative path>#<anchor> with matching positive and negative assertions in both behavioral twins (Bash 1506/0, PowerShell 1505/0; protocol tokenizer 9,583/8,127/8,086/0.848). No blocking findings remain. Optional minor wording/deduplication suggestions were retained deliberately to keep scope narrow. Candidate archive/changelog validation passed in a disposable clone from base 66084ab72dafaca54dbb245795ca4f91bc60cb40: changelog gate PASS Bash/PowerShell, archive verification fixtures rc=0, archive export tests 39/0 in both shells; prior audit resolutions retained (654 B / ~164-token schema block, template +118 tok / +474 B, Batch 1 assertion-preservation inventory, explicit §9 < §10 < footer order, missing/stale/superseded handling, relative Task Record scope path, compact §9 placeholder).`
- **Deferred test hardening**: Bash read skips embedded NUL bytes. Consider rejecting NUL-containing directive fixtures before line normalization. No behavior change in this closeout. The CRLF review thread was resolved.
- **Commit Evidence**: `Implementation 8e08c84, benchmark anchor 915cc20, PowerShell normalization aca2059, Bash normalization and paired regression fixtures c716c52. All are ancestors of 91f1c91a20f3928c86e1e23827b83e0fb6f93607.`
- **Pull Request Evidence**: `https://github.com/lowqualityloey/promptkit-os/pull/967 merged into main at 91f1c91a20f3928c86e1e23827b83e0fb6f93607 on 2026-12-31 03:45:16 UTC (GitHub merge timestamp). Both the approved head and merge have tree 6c497ac02c33d8537e54670f221297b88c9205aa.`
- **Release Evidence**: `N/A - no release, version bump, tag or publishing authorized.`
- **Blocker and Resume Condition**: `None. Closeout PR merge and Batch 3 implementation require separate authorization.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1..AC-10 Pass; AC-11 Pass with disclosed pre-existing PowerShell limitations; AC-12 Pass.`
- **Changed-File Summary**: `14 paths delivered in PR #967. Both follow-up fixes affected behavioral tests only. Closeout changes this record alone.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Codex verified the authorized merge, tree, ancestry, benchmark provenance and main CI at 2026-12-31 03:50 UTC.`

### Durable Authorization Checkpoints

<a id="AUTHZ-v214-batch2-engineering-principles-001"></a>

- **Authorization Checkpoint ID**: `AUTHZ-v214-batch2-engineering-principles-001`
- **Declared Boundary**: `review`
- **Verbatim Human Instruction**: `I approve the Batch 1 post-merge reconciliation and the Batch 2 implementation plan with the refinements below. Authorize merging PR #966, followed by local v2.14 Batch 2 implementation and validation only.`
- **Instruction Source**: `Maintainer message in the current 2026-12-30 agent session approving the Batch 2 plan and refinements, authorizing PR #966 merge and local Batch 2 implementation/validation only.`
- **Frozen Task and Milestone Scope**: `v2.14 Batch 2 Engineering Decision Principles on feat/v2.14-engineering-principles from merged main 66084ab72dafaca54dbb245795ca4f91bc60cb40: implement durable human-approved principle authority, compact §9 projection, evidence-based challenges and section-aware Test 43 fixtures; restate only affected current benchmark measurements; run Bash/PowerShell validation and one read-only audit; stop for maintainer review; no Batch 2 commits, push, PR, merge, release, version bump, tag or publishing; Batch 3 excluded; Wave 4 frozen and excluded.`
- **Batch Authorization Reference**: `N/A`

<a id="AUTHZ-v214-batch2-engineering-principles-002"></a>

- **Authorization Checkpoint ID**: `AUTHZ-v214-batch2-engineering-principles-002`
- **Declared Boundary**: `pr`
- **Verbatim Human Instruction**: `I accept the v2.14 Batch 2 focused correction pass. Authorize final local preparation, implementation commits, benchmark-anchor maintenance, branch push, PR creation and CI monitoring only. No merge authorization. Use the existing feat/v2.14-engineering-principles worktree based on 66084ab. Reverify GitHub main before proceeding and preserve unrelated worktrees. ## 1. Resolve two final onboarding consistency findings A. Correct principle source references. In workflows/onboard.md, distinguish confirmed decisions from authoritative policy documents. - Confirmed decision sources use DECISION-<spec-slug>-<nnn>. - Authoritative policy sources use policy: <project-relative path>#<anchor>. - Preserve the original canonical provenance type. - Never convert a confirmed decision reference into a policy reference simply because it is authoritative. - Preserve read-only source behavior. B. Restrict active §9 projection to active principles. The current instruction to project each Principle Record must exclude superseded records. - Project only active, human-approved principles with verified canonical provenance. - Preserve superseded records and historical identity. - Never reintroduce superseded principles as active guidance during onboarding. - Existing stale projections are surfaced and reconciled only through authorized edits. - Legacy §9-less profiles remain valid. Adding §9 requires an explicitly authorized profile edit. Update matching Bash and PowerShell behavioral contract assertions, including positive and negative coverage for decision/policy provenance and approved/superseded cases. Preserve all restored Batch 1 and Batch 2 Test 43 guards, negative controls and section-aware fixtures. ## 2. Final validation Remeasure affected inputs after the two corrections. I authorize corresponding narrow current benchmark restatements only. Preserve historical measurements, comparison baselines, methodology and thresholds. Run affected Bash/PowerShell behavioral contracts, installer fixtures, profile/onboarding checks, strict references, execution-control, authorization, changelog, tokenizer, token-budget, per-task, ceremony and Turbo measurements. Verify the final candidate archive and changelog. Preserve the existing disclosed PowerShell limitations. Do not expand scope into unrelated installer or test infrastructure repairs. Perform one focused final read-only review of the changed behavior and resolve concrete findings. ## 3. Authorized commit sequence Create the atomic Batch 2 implementation commit. Immediately follow it with a documentation-only benchmark-anchor maintenance commit referencing the actual implementation SHA. Verify measured-input drift between the implementation and maintenance commits is empty. Follow established repository conventions for Task Records, authorization evidence, commit messages, milestone trailers and scoped staging. Confirm no unrelated files are staged or committed. ## 4. Push and PR Push the feature branch and open the Batch 2 PR against main. Include: - Engineering Decision Principles implementation summary. - Canonical authority and compact §9 projection. - Conflict, supersession and missing-source handling. - Conditional source verification. - Batch 1 regression preservation. - Negative controls and cross-shell validation counts. - Final before/after context measurements. - Known local PowerShell limitations. - Explicit Wave 4 exclusion. Monitor all applicable CI jobs through completion. Narrowly scoped CI fixes for Batch 2 are authorized provided they do not weaken tests, gates, authority rules, or broaden the implementation scope. Reverify benchmark provenance after any fixup. If measured inputs change, remeasure and correctly restate the anchor. ## 5. Boundaries Balanced and Lite directives remain byte-identical. No new mandatory artifacts, workflows, protocols, templates, intake slots, questions or unconditional reads. Wave 4 remains completely frozen and excluded. No Wave 4 modifications, execution, remeasurement, credentials, provider calls or spending. No Batch 3 implementation. No merge, release, version bump, tagging or publishing. Return: - Final correction summary. - Implementation and maintenance SHAs. - Any CI fixup SHAs. - PR URL and exact final head. - Final CI run URL and applicable job counts. - Benchmark measurements and provenance verification. - Remaining limitations. - Explicit merge-readiness assessment. Stop for maintainer review.`
- **Instruction Source**: `Maintainer message in the current 2026-12-31 agent session accepting the v2.14 Batch 2 focused correction pass and authorizing final local preparation, implementation commits, benchmark-anchor maintenance, branch push, PR creation and CI monitoring only; no merge.`
- **Frozen Task and Milestone Scope**: `v2.14 Batch 2 Engineering Decision Principles on feat/v2.14-engineering-principles from verified main 66084ab72dafaca54dbb245795ca4f91bc60cb40: resolve onboarding decision/policy provenance preservation and active-only §9 projection excluding superseded records with authorized-edit reconciliation and explicit-edit-only §9 addition; update matching Bash/PowerShell positive/negative assertions; remeasure affected current inputs; narrow benchmark restatement; validate affected Bash/PowerShell suites and final candidate archive/changelog; focused read-only final review; atomic implementation commit immediately followed by docs-only benchmark-anchor maintenance commit with empty measured-input drift; branch push, PR against main, CI monitoring with narrowly scoped Batch 2 fixes only; stop for maintainer review; no merge, release, version bump, tag or publishing; no Batch 3; Wave 4 completely frozen and excluded.`
- **Batch Authorization Reference**: `N/A`

<a id="AUTHZ-v214-batch2-engineering-principles-003"></a>

- **Authorization Checkpoint ID**: `AUTHZ-v214-batch2-engineering-principles-003`
- **Declared Boundary**: `full`
- **Verbatim Human Instruction**: `I explicitly authorize merging PR #967.`
- **Instruction Source**: `Maintainer in this Codex session on 2026-12-31. Approved head c716c52fa46c2953e56d6b66b13127e3db321292. If reconciliation requires a separate docs-only PR, authorize its creation, push and CI monitoring only. Do not merge that separate PR without authorization.`
- **Frozen Task and Milestone Scope**: `Merge PR #967 by merge commit, verify main, reconcile only this Task Record, defer NUL hardening and log once. No release, Wave 4 activity or Batch 3 implementation.`
- **Batch Authorization Reference**: `N/A`

### Commit Evidence Entries

- **Commit Evidence Entry**: `8e08c84 feat(principles): add v2.14 Batch 2 Engineering Decision Principles; Authorization Checkpoint Reference: AUTHZ-v214-batch2-engineering-principles-002; Authorization Source: maintainer 2026-12-31 final Batch 2 authorization (implementation and benchmark-anchor maintenance commits, branch push, PR creation and CI monitoring only; no merge)`
- **Commit Evidence Entry**: `915cc204150ddf2583c9d6adcad10e9a2e5ef291 benchmark maintenance. Authorization Checkpoint Reference: AUTHZ-v214-batch2-engineering-principles-002; Authorization Source: maintainer PR delivery and scoped test fixes`
- **Commit Evidence Entry**: `aca20592be0713146005df7ff40bddf9354d8479 Windows CRLF guard. Authorization Checkpoint Reference: AUTHZ-v214-batch2-engineering-principles-002; Authorization Source: maintainer PR delivery and scoped test fixes`
- **Commit Evidence Entry**: `c716c52fa46c2953e56d6b66b13127e3db321292 Bash parity and paired tests. Authorization Checkpoint Reference: AUTHZ-v214-batch2-engineering-principles-002; Authorization Source: maintainer PR delivery and scoped test fixes`
- **Commit Evidence Entry**: `91f1c91a20f3928c86e1e23827b83e0fb6f93607 Merge PR #967. Authorization Checkpoint Reference: AUTHZ-v214-batch2-engineering-principles-003; Authorization Source: maintainer merge and docs-only reconciliation`
- **Commit Evidence Entry**: `This docs-only closeout commit on docs/967-v214-batch2-closeout, parent 91f1c91, SHA reported in PR. Authorization Checkpoint Reference: AUTHZ-v214-batch2-engineering-principles-003; Authorization Source: maintainer merge and docs-only reconciliation`
