# Task Record: W2.1b Batch 1 governance remediation (directive risk-first wording, Git-availability clause, dual-shell regressions)

<a id="TASK-2026-12-22-w2-1b-batch1-governance-remediation"></a>

## 1. Identity and Authority

- **Record Type**: `Task Record`
- **Created**: `2026-12-22 05:55 UTC`
- **Task ID**: `TASK-2026-12-22-w2-1b-batch1-governance-remediation`
- **Ceremony Level**: `Level 2 (Controlled)`
- **PromptKit Adaptation Profile**: `none`
- **Specification**: `~/.local/state/promptkit/w2-batch1/BATCH1-REMEDIATION-DESIGN-REV3.md` (independently reviewed and conditionally approved; RV cohort reference: the implementation revision delivered by this record, superseding the Rev 2 reference in earlier design revisions)
- **External Reference (Optional)**: `#607 (kept open; no issue mutation authorized)`
- **Owner / Actor**: `Saffron (coordinator/operator agent), supervised by loey (maintainer)`
- **Execution Scope**: `Isolated worktree .worktrees/w2b1-remediation on dedicated branch fix/607-w2-1b-batch1-governance-remediation from verified origin/main e86744f0d9cdc469ad11259ac8b2df2239dc38d7, which is also the frozen Batch 1 fixture baseline; original checkout and all pre-existing unrelated modifications preserved`
- **Approval Boundary**: `Independent review accepted the v4 implementation patch; maintainer message of 2026-12-22 authorized controlled two-commit delivery, push, and PR creation (Refs #607) for the W2.1b Batch 1 governance remediation only. Commit 1 preserves the reviewed implementation patch byte-for-byte (SHA-256 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258); Commit 2 is documentation-only; the maintainer subsequently authorized a scope expansion of documentation-only Commit 2 from three to exactly four paths to include `CHANGELOG.md` for the duplicate-heading correction and removal of temporary delivery-state commentary (AUTHZ-w2-1b-batch1-governance-remediation-003), with Commit 1 unchanged. No merge, issue closure, live validation session, Batch 2, router change, W2.2/W2.3 execution, Wave 3, tagging, publishing or release work.`

## 2. Objective and Boundaries

- **Objective**: Apply the approved Rev 3 governance remediation to the directive templates and code-quality-gate protocol in an isolated worktree, with dual-shell behavioral-contract regressions and observable ordering-contract tests; the v4 patch was independently reviewed and accepted, then delivered as reviewed Commit 1 plus documentation-only Commit 2.
- **In Scope**:
  - `templates/agent-directive-template.md` — approved Rev 3 Balanced L2/Escalate replacement lines (single-line discipline).
  - `templates/agent-directive-lite-template.md` — Lite L-A replacement line.
  - `protocols/code-quality-gate.md` — item 8 Git-availability clause (linked worktrees and nested repositories preserved).
  - `scripts/tests/run-behavioral-contract-tests.sh` and `scripts/tests/run-behavioral-contract-tests.ps1` — Scenario BG regressions (textual-policy class) and Scenario BH ordered-event regressions (synthetic contract evidence with mutation proofs; not live host enforcement).
  - `CHANGELOG.md` — accurate Unreleased entry (behavior-surface gate); Commit 1 added the entry, and authorized Commit 2 removes the duplicate `### Added` heading introduced by Commit 1, moves the remediation bullet under the existing `[Unreleased]` `### Added` heading, and removes temporary delivery-state commentary while preserving the substantive remediation description, limitations, historical entries and unrelated content.
  - `docs/BENCHMARKS.md` — Commit 1 carried the reviewed appended pre-commit remediation measurement entry; documentation-only Commit 2 anchors the current banner, tables, and §11 to Commit 1 `94599948efdfa403f6f619a0c82f4f1f3022f7fa` while preserving ALL historical rows (including 553cd4b W1.2 and 7508b3c disclosures) byte-for-byte.
  - `protocols/setup.md` — documentation-only Commit 2 updates the current Balanced static-budget figure 2403 -> 2405; no measured input is changed.
  - `docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md` — this Task Record.
- **Explicit Non-Goals**:
  - Deterministic router (`pk-route.sh`/`.ps1`) remediation — separate optional track; known incorrect P01/P03 router outputs are NOT encoded as desired behavior.
  - Production enforcement of the L2 ordering contract (validator instrumentation or record-schema changes) — deferred to a separately designed track per independent review P0-B; this record ships synthetic regression evidence only.
  - Historical Task Record edits, diagnostic suppression, exception lists, or CI weakening (P0-A: none performed).
  - `workflows/route.md`, frozen collector/reducer, Batch 1 fixtures, first prompts, strict token budgets, global configuration.
  - Merge, issue closure, issue mutation, live validation session, RV execution, Batch 2, router change, W2.2/W2.3, Wave 3, tag, publish, release. Push is limited to the dedicated delivery branch and PR creation uses Refs #607 only.
- **Dependencies**: `Independent review acceptance of the v4 implementation patch; maintainer authorization message of 2026-12-22 for controlled two-commit delivery, push, and PR creation (Refs #607).`
- **Risk**: `Medium` — directive wording changes are behavior-surface and budget-gated; mitigated by strict token gates, tokenizer delta, dual-shell contract suites, and single-line discipline verification.
- **Verification Condition**: `Both behavioral suites green with zero failures; both full-root strict execution-control validators green; authorization evidence complete against exact baseline e86744f0d9cdc469ad11259ac8b2df2239dc38d7; measured-input provenance guard green at Commit 2; strict token and tokenizer-delta gates green; fixture, router, reference, ceremony, per-task, Turbo, and diff-hygiene checks green; Commit 2 contains no measured-input changes.`

## 3. Acceptance Criteria

- [x] **AC-1**: Balanced directive carries the approved Rev 3 L2 and Escalate lines verbatim, single-line discipline preserved, strict budget PASS (≤2425).
  - **Result**: `Pass`
  - **Evidence**: `measure-tokens.sh: BALANCED|2405|2425|PASS on the edited tree`
- [x] **AC-2**: Lite directive carries the L-A line, strict budget PASS (≤1450).
  - **Result**: `Pass`
  - **Evidence**: `measure-tokens.sh: LITE|1447|1450|PASS on the edited tree`
- [x] **AC-3**: Tokenizer delta gates PASS for both profiles and encodings on the edited tree.
  - **Result**: `Pass`
  - **Evidence**: `measure-tokenizer-delta.sh --strict: cl100k 2450/2500, o200k 2443/2500 Balanced; Lite 1498/1500, 1497/1500`
- [x] **AC-4**: code-quality-gate item 8 carries the Git-availability clause preserving linked-worktree and nested-repository behavior; existing risk triggers, L3 precedence, downgrade safeguards and L0/L1 proportionality unchanged elsewhere.
  - **Result**: `Pass`
  - **Evidence**: `CQG item 8 clause present (grep-verified); Scenario BG green in both shells; route.md diff empty`
- [x] **AC-5**: New behavioral-contract regressions pass in both shells; known router false positives are not asserted as desired behavior.
  - **Result**: `Pass`
  - **Evidence**: `Scenario BG 19/19 assertions green in Bash and PowerShell; router suites 415/415 both shells`
- [x] **AC-6**: Ordering-contract evidence is bounded and honestly scoped (corrected per independent review P0-B).
  - **Result**: `Pass`
  - **Evidence**: `Production INVALID_TRANSITION_ORDERING validator changes and their timestamp fixtures REMOVED (they verified internal chronological consistency, not record-before-implementation ordering). Replaced by dual-shell Scenario BH ordered-event regressions: synthetic event logs mapping to PASS/FAIL/UNMEASURED/EXEMPT with mutation proofs for reversed/missing/unobserved evidence (16/16 Bash, 15/15 PowerShell after the multiple-classification fix: five contract cases, three mutation proofs, four hardening cases, three multiple-classification cases). Synthetic regression evidence only; not live host enforcement; no filesystem mtimes as creation-order proof; production enforcement deferred to a separately designed track`
- [x] **AC-7**: Complete uncommitted patch delivered with SHA-256, forward and reverse application checks, applied-tree content verification; independent implementation audits; changed-file inventory with diff statistics.
  - **Result**: `Pass`
  - **Evidence**: `Patch delivered and re-verified on the corrected tree after P0-A/P0-B/P1/P2 corrections: external SHA-256 identity in PATCH-SHA256.txt beside the patch (no embedded final-patch hash; superseded embedded claims withdrawn); forward apply, reverse apply, and applied-tree content identity verified on a fresh baseline worktree; diff path inventory equals the recorded changed-file set; two independent implementation audits completed 2026-12-22 (second audit findings D1/D2 fixed and the patch regenerated); independent review accepted the v4 implementation patch and authorized controlled two-commit delivery; Commit 1 preserves the patch byte-for-byte and this Task Record remains at awaiting_review`

## 4. Execution Policy

- **Mode**: `Gated Mode`
- **TDD Enforcement Mode**: `N/A - exception work type`
- **Batch Authorization**: `N/A`
- **Authorization Checkpoint Reference**: `AUTHZ-w2-1b-batch1-governance-remediation-001`
- **Soft Checkpoint**: `N/A - bounded single-pass implementation in one worktree session`
- **Hard Checkpoint**: `N/A - bounded single-pass implementation in one worktree session`
- **Event-Driven Checkpoints**: `Milestone, scope expansion, handoff, compaction`
- **Stop Conditions**: `Missing approval/context, failed verification/gate, blocker, developer stop`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable in this session; no mechanical enforcement is claimed; manual discipline only`

## 5. State and Active Ownership

- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-22 06:22 UTC`
- **Current Actor**: `Saffron (coordinator), supervised by loey`
- **Next Action**: `Push the dedicated delivery branch, open the PR using Refs #607, monitor CI at the exact PR head, and hand off for maintainer review`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Supporting Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-22 05:55 UTC` | `Saffron` | `Scoped the bounded uncommitted remediation pass from verified origin/main baseline e86744f after conditional independent review approval of Rev 3` | `AUTHZ-w2-1b-batch1-governance-remediation-001; worktree baseline e86744f; record file created 2026-12-22 05:55 UTC, before the first implementation edit` |
| `planned` | `in_progress` | `2026-12-22 06:22 UTC` | `Saffron` | `Readiness fields complete; implementation authorized to proceed in the isolated worktree` | `First implementation write (directive templates) observed at 06:22 UTC via worktree file mtimes` |
| `in_progress` | `awaiting_review` | `2026-12-22 19:55 UTC` | `Saffron` | `Uncommitted patch complete; awaiting independent review before any commit` | `Patch packaged with SHA-256; forward/reverse apply verified; independent audit completed` |

### Pending Human Actions (Optional)

| Pending Action ID | Reason and Required Condition | Owner | Status | Authority Scope | Resume Condition |
|---|---|---|---|---|---|
| `PENDING-w2-1b-batch1-governance-remediation-01` | `Maintainer review and merge of the two-commit delivery PR (Refs #607) after CI completes; merge and issue closure require separate explicit authorization` | `loey` | `pending` | `Review/merge for this remediation only; nothing else` | `CI green at the exact PR head and maintainer review` |

## 6. Evidence and Completion Gate

- **Changed Files**:
  - `templates/agent-directive-template.md` - `Rev 3 L2/Escalate replacement lines (2 lines, single-line discipline)` (Commit 1)
  - `templates/agent-directive-lite-template.md` - `Lite L-A replacement line (1 line)` (Commit 1)
  - `protocols/code-quality-gate.md` - `item 8 Git-availability precondition clause` (Commit 1)
  - `scripts/tests/run-behavioral-contract-tests.sh` / `.ps1` - `Scenario BG textual regressions + Scenario BH ordered-event regressions (both shells)` (Commit 1)
  - `CHANGELOG.md` - `Unreleased entry (Added), rewritten per P2` (Commit 1); `duplicate Added heading removed, bullet moved under existing Unreleased Added heading, temporary delivery-state commentary removed` (Commit 2, authorized scope expansion)
  - `docs/BENCHMARKS.md` - `Commit 1: reviewed appended pre-commit remediation measurement entry; Commit 2: current banner/tables/§11 anchored to 9459994, historical rows preserved` (Commit 1 + Commit 2)
  - `docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md` - `this record` (Commit 1 + Commit 2 reconciliation)
  - `protocols/setup.md` - `Commit 2 documentation-only current Balanced static-budget figure 2403 -> 2405` (Commit 2)
- **Scope Change Records**: `Authorized expansion (2026-12-22, maintainer message in active Freebuff session; AUTHZ-w2-1b-batch1-governance-remediation-003): documentation-only Commit 2 expanded from three to exactly four paths to include CHANGELOG.md — remove the duplicate ### Added heading introduced by Commit 1, move the remediation bullet under the existing Unreleased ### Added heading, and remove temporary delivery-state commentary (uncommitted status, pending authorization, external patch packaging details); Commit 1 94599948efdfa403f6f619a0c82f4f1f3022f7fa remains unchanged and no measured input changes.`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `Commit 2 checks (final tree): bash scripts/tests/run-behavioral-contract-tests.sh => 1354 passed / 0 failed; pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1 => 1353 passed / 0 failed; both full-root strict execution-control validators exit 0 (VALID|RECORDS=142; Bash and PowerShell); authorization evidence VALID|AUTHORIZATION_EVIDENCE=COMPLETE against exact baseline e86744f0d9cdc469ad11259ac8b2df2239dc38d7; measured-input provenance anchor `9459994` PASS (measured-input diff empty at Commit 2); measure-tokens.sh --strict PASS (2405/2425, 1447/1450) and PowerShell twin PASS; measure-tokenizer-delta.sh --strict PASS (2450/2500 cl100k, 2443/2500 o200k Balanced; Lite 1498/1500, 1497/1500); execution-control fixtures PASS both shells; pk-route 415/415 both shells; validate-references both shells; ceremony/per-task/turbo gates PASS; git diff --check PASS; Commit 2 changed-file set is exactly docs/BENCHMARKS.md, protocols/setup.md, CHANGELOG.md, and this Task Record (no measured-input changes); both changelog gates are verified against the committed baseline-to-HEAD range and recorded in PR/CI evidence. Historical pre-commit runs retained: earlier v2 correction-pass 1330/17 (Bash) and 1329/17 (PowerShell); v3 1334/17 and 1333/17; pre-commit final 1337/17 and 1336/17 — all 17 failures were the documented pre-commit published-vs-measured provenance limitation (public BENCHMARKS figures 2403/1445 vs live tree 2405/1447 and re-derived payloads), resolved by the docs-only Commit 2; earlier dry-run citation is reconciled to the final results: Bash 1354 passed / 0 failed, PowerShell 1353 passed / 0 failed, zero failures remain. Patch identity carried externally in PATCH-SHA256.txt (SHA-256 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258; no embedded self-referential hash); forward/reverse apply and applied-tree verification completed on the reviewed patch.` Production execution-control validators and their fixture harness are UNCHANGED from baseline; protocols/setup.md changes only the printed current Balanced figure in Commit 2.
- **Behavior IDs**: `N/A - exception work type`
- **TDD Intent Register**: `N/A - exception work type`
- **TDD Execution Evidence**: `N/A - exception work type`
- **TDD Exception Verification**: `Exception work type: governance documentation/test edits verified by the repository's own dual-shell gate suites, recorded under Verification Evidence`
- **CI Evidence**: `Pending push/PR; monitor CI through completion at the exact PR head. Local pre-push checks above are green.`
- **Review Evidence**: `Independent implementation audit completed 2026-12-22 (read-only agent): 12-item checklist; sandbox-blocked items (patch bytes, git state, validators, fixtures) closed by coordinator shell verification; two audit-found record defects fixed (date-only timestamps -> ordered HH:MM UTC; AC Pass-vs-Pending consistency); no scope violations remaining (setup.md added to In Scope); independent review accepted the v4 implementation patch (SHA-256 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258) and authorized controlled two-commit delivery`
- **Commit Evidence**: `Commit 1 94599948efdfa403f6f619a0c82f4f1f3022f7fa — reviewed implementation patch preserved byte-for-byte (diff SHA-256 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258; eight reviewed paths). Commit 2 (this documentation-only commit, four paths per AUTHZ-w2-1b-batch1-governance-remediation-003) — BENCHMARKS published-figure/anchor restatement, protocols/setup.md current Balanced static-budget figure (2403 -> 2405), CHANGELOG.md duplicate-heading fix and removal of temporary delivery-state commentary (entry moved under existing Unreleased ### Added heading), and this Task Record reconciliation; no measured-input changes. Commit 2 SHA is recorded in the PR/CI evidence, not inside this commit.`
- **Commit Evidence Entry**: `Commit 1 94599948efdfa403f6f619a0c82f4f1f3022f7fa feat(governance): remediate W2.1b Batch 1 directive risk-first wording and ordering regressions; eight reviewed paths; approved diff SHA-256 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258; Authorization Checkpoint Reference: AUTHZ-w2-1b-batch1-governance-remediation-002; Authorization Source: maintainer message 2026-12-22 authorizing controlled two-commit delivery, push, and PR creation (Refs #607)`
- **Pull Request Evidence**: `Pending PR creation using Refs #607 after Commit 2; CI monitored through completion at the exact PR head.`
- **Release Evidence**: `N/A`
- **Acceptance Results**: `AC-1 Pass (Balanced 2405/2425 strict PASS); AC-2 Pass (Lite 1447/1450 strict PASS); AC-3 Pass (tokenizer delta cl100k 2450/2500, o200k 2443/2500 Balanced; Lite 1498/1500, 1497/1500); AC-4 Pass (CQG item 8 clause present; BG assertions green in both shells); AC-5 Pass (Scenario BG textual regressions green in both twins; Scenario BH ordered-event regressions green in both twins (16/16 Bash, 15/15 PowerShell at the final run), including mutation proofs for reversed/missing/unobserved evidence, four P2 hardening cases (no/late/contradictory classification -> UNMEASURED, never PASS or silent EXEMPT; duplicate record events) and three multiple-classification cases (cross-level and same-level duplicates -> UNMEASURED; Bash levels>1 fall-through defect fixed to return immediately, matching PowerShell); router suites 415/415 unchanged in both shells; known router false positives not asserted); AC-6 Pass (corrected per independent review P0-B): the production INVALID_TRANSITION_ORDERING validator changes and their timestamp fixtures were REMOVED (they verified internal chronological consistency, not record-before-implementation ordering; the review's 13:10/13:20 reproduction proved the gap). Replaced by bounded ordered-event regressions in the dual-shell harness twins (Scenario BH): synthetic event logs mapping to PASS/FAIL/UNMEASURED/EXEMPT with mutation proofs. Synthetic evidence only; not live host enforcement; production enforcement deferred to a separately designed track; AC-7 Pass (patch delivered and re-verified on the corrected tree: external PATCH-SHA256.txt identity, forward/reverse apply and applied-tree content verified on a fresh baseline worktree, path inventory equals the changed-file set, two independent audits completed with findings fixed; independent review accepted the v4 patch; Commit 1 preserves it byte-for-byte and Commit 2 reconciles documentation only; Task Record remains awaiting_review)`
- **Changed-File Summary**: `Commit 1 (9459994, 8 reviewed paths): templates/agent-directive-template.md (2 lines), templates/agent-directive-lite-template.md (1 line), protocols/code-quality-gate.md (item 8 Git-availability clause), scripts/tests/run-behavioral-contract-tests.sh + .ps1 (Scenario BG textual regressions + Scenario BH ordered-event regressions), CHANGELOG.md (Unreleased entry), docs/BENCHMARKS.md (reviewed pre-commit remediation entry), docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md (this record). Commit 2 (documentation only, 4 paths per authorized scope expansion): docs/BENCHMARKS.md (current figures and anchor at 9459994; historical rows preserved), protocols/setup.md (current Balanced figure 2403 -> 2405), CHANGELOG.md (duplicate Added heading removed, bullet moved under existing Unreleased Added heading, temporary delivery-state commentary removed), docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md (this reconciliation). Production validators (scripts/validate-execution-control.sh/.ps1) and execution-control fixtures are UNCHANGED from baseline. External delivery report BH assertion counts corrected to 16 Bash / 15 PowerShell (16/16 and 15/15 BH cases). Original checkout and unrelated modifications untouched.`
- **Completion State**: awaiting_review
- **Completion Exception**: None
- **Completion Decision and Timestamp**: Pending: delivered as a two-commit PR for CI and maintainer review; no merge or completion decision has been made, and this Task Record remains at awaiting_review.
- **Blocker and Resume Condition**: `None`

### Durable Authorization Checkpoints

<a id="AUTHZ-w2-1b-batch1-governance-remediation-001"></a>

- **Authorization Checkpoint ID**: `AUTHZ-w2-1b-batch1-governance-remediation-001`
- **Declared Boundary**: `review`
- **Verbatim Human Instruction**: `"Authorize a bounded, uncommitted implementation pass for the W2.1b Batch 1 governance remediation only. ... STOP after the uncommitted patch is ready for independent review."` (full maintainer message of 2026-12-22; key clauses quoted)
- **Instruction Source**: `User message in thread 7011de43-622f-4e24-b871-af64d5e4f51c (Perch Desktop), 2026-12-22`
- **Frozen Task and Milestone Scope**: `The scope corrections and implementation list of the authorizing message: Rev 3 Balanced lines, Lite L-A, CQG item 8 Git-availability, dual-shell regressions, ordering contracts with observable ordered evidence, Task Record before implementation at awaiting_review, CHANGELOG and BENCHMARKS provenance handling, no commit/push/issue/PR/live actions.`

<a id="AUTHZ-w2-1b-batch1-governance-remediation-002"></a>

- **Authorization Checkpoint ID**: `AUTHZ-w2-1b-batch1-governance-remediation-002`
- **Declared Boundary**: `pr`
- **Verbatim Human Instruction**: `Independent review accepted the v4 implementation patch. I authorize controlled two-commit delivery, push and PR creation for the W2.1b Batch 1 governance remediation. 1. Verify the reviewed baseline e86744f and exact patch SHA-256: 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258 2. Create a dedicated branch from that baseline. Stage the eight reviewed paths explicitly. Verify staged-diff identity against the approved patch. Commit 1 must preserve the reviewed implementation exactly. 3. Commit 2 is documentation-only: docs/BENCHMARKS.md; protocols/setup.md; the remediation Task Record. Anchor current measurements to the actual Commit 1 SHA. Reconcile every published figure and reduction percentage. Update setup.md's current Balanced figure 2403 -> 2405. Preserve historical measurement disclosures. Reconcile earlier dry-run citations to the final results: Bash 1354/0, PowerShell 1353/0. Correct the external delivery report's BH counts to 16/15. Keep the Task Record awaiting_review. 4. Before pushing, require both behavioral suites green with zero failures; both full-root strict execution-control validators green; authorization evidence complete against the exact baseline; measured-input provenance guard green; strict token and tokenizer-delta gates green; relevant fixture, router, reference, ceremony, per-task, turbo and diff-hygiene checks green; Commit 2 contains no measured-input changes. 5. Push the dedicated branch and open a PR using Refs #607. Explain the observed P-04 classification failure, the bounded remediation, synthetic ordering evidence and limitations. 6. Monitor CI through completion at the exact PR head. Report both commit SHAs, PR URL, CI evidence, changed-file inventory, provenance verification and remaining limitations. Stop on unexpected baseline drift, patch mismatch, unexplained failure or scope expansion. No merge, issue closure, live validation sessions, Batch 2, router changes, W2.2/W2.3, tagging or release work. Preserve the original checkout and unrelated modifications.`
- **Instruction Source**: `Maintainer message in active Freebuff session on 2026-12-22 (W2.1b Batch 1 governance remediation delivery authorization)`
- **Frozen Task and Milestone Scope**: `W2.1b Batch 1 governance remediation only: verified baseline e86744f0d9cdc469ad11259ac8b2df2239dc38d7, approved v4 patch SHA-256 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258, dedicated branch fix/607-w2-1b-batch1-governance-remediation, Commit 1 preserving the eight reviewed paths exactly, documentation-only Commit 2 for docs/BENCHMARKS.md, protocols/setup.md (2403 -> 2405), and this Task Record anchored to Commit 1 with historical disclosures preserved and dry-run citations reconciled to Bash 1354/0 and PowerShell 1353/0, external delivery report BH counts corrected to 16/15, pre-push gate and provenance verification, push, PR creation using Refs #607, exact-head CI monitoring through completion, and reporting; Task Record remains awaiting_review. Stop before merge, issue closure, live validation sessions, Batch 2, router changes, W2.2/W2.3, tagging or release work; preserve original checkout and unrelated modifications.`

<a id="AUTHZ-w2-1b-batch1-governance-remediation-003"></a>

- **Authorization Checkpoint ID**: `AUTHZ-w2-1b-batch1-governance-remediation-003`
- **Declared Boundary**: `pr`
- **Verbatim Human Instruction**: `Authorized. Expand documentation-only Commit 2 to exactly four paths: docs/BENCHMARKS.md; protocols/setup.md; docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md; CHANGELOG.md. For CHANGELOG.md: remove the duplicate ### Added heading introduced by Commit 1; move the remediation bullet under the existing Unreleased ### Added heading; remove temporary delivery-state commentary, including uncommitted status, pending authorization and external patch packaging details; preserve the substantive remediation description, limitations, historical entries and unrelated content. Record this authorized scope expansion in the Task Record. Preserve Commit 1 exactly: 94599948efdfa403f6f619a0c82f4f1f3022f7fa. Do not amend, rebase or squash it. Preserve its benchmark anchor. Complete Commit 2, then run both changelog gates against the committed baseline-to-HEAD range; both gates read the committed CHANGELOG blob, so working-tree verification alone is insufficient. Require the previously authorized gates to pass, including both behavioral suites, strict validators, authorization evidence, provenance and measured-input identity. Once green, continue the previously authorized push and PR creation using Refs #607. Monitor CI through completion at the exact PR head. Stop before merge. No issue closure, live sessions, Batch 2, roadmap changes, tagging or release work.` (full maintainer message of 2026-12-22)
- **Instruction Source**: `Maintainer message in active Freebuff session on 2026-12-22 (W2.1b Batch 1 governance remediation delivery authorization scope expansion)`
- **Frozen Task and Milestone Scope**: `Expansion of documentation-only Commit 2 to exactly four paths — docs/BENCHMARKS.md, protocols/setup.md, docs/tasks/TASK-2026-12-22-w2-1b-batch1-governance-remediation.md, CHANGELOG.md — with CHANGELOG.md limited to removing the duplicate ### Added heading introduced by Commit 1, moving the remediation bullet under the existing Unreleased ### Added heading, and removing temporary delivery-state commentary while preserving the substantive remediation description, limitations, historical entries and unrelated content; Commit 1 94599948efdfa403f6f619a0c82f4f1f3022f7fa preserved exactly without amend, rebase or squash; both changelog gates verified against the committed baseline-to-HEAD range; previously authorized gates, push, PR creation using Refs #607, and exact-head CI monitoring retained; stop before merge, with no issue closure, live sessions, Batch 2, roadmap changes, tagging or release work.`

### Commit Evidence Entries

- `Commit 1 94599948efdfa403f6f619a0c82f4f1f3022f7fa — feat(governance): remediate W2.1b Batch 1 directive risk-first wording and ordering regressions; eight reviewed paths; diff SHA-256 48497f12c955e5edd9dd457bfd647f8c4e46e3e357de71bf49cf7963f6aed258 (Authorization Checkpoint Reference: AUTHZ-w2-1b-batch1-governance-remediation-002; Authorization Source: maintainer message 2026-12-22).`
- `Commit 2 — documentation-only provenance reconciliation and authorized CHANGELOG.md heading correction (docs/BENCHMARKS.md, protocols/setup.md, CHANGELOG.md, this Task Record; four paths per AUTHZ-w2-1b-batch1-governance-remediation-003); no measured-input changes; its SHA is recorded in the PR/CI evidence and not inside this commit.`
