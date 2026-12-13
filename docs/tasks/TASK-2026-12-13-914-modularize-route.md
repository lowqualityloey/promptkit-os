# Task Record: Issue #914 — modularize workflows/route.md

<a id="TASK-2026-12-13-914-modularize-route"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-13-914-modularize-route`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/914`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch refactor/914-modularize-route cut from origin/main d0a5f2d06ea4883f8da6cd640639df788521b6c3 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, commits, push, pull-request creation, and CI confirmation authorized by the approved plan. Merge, tag, release, deployment, and issue closure require explicit human authorization. Stop before merge.`
- **Created**: `2026-12-13 04:00 UTC`
- **Starting SHA**: `d0a5f2d06ea4883f8da6cd640639df788521b6c3` (`origin/main` at branch creation; includes merged #913 / PR #918)

## Boundaries
- **Objective**: `Modularize workflows/route.md by extracting verbose boundary deep-dives to a conditional edge-case reference, restore every normative routing guardrail that the initial extraction omitted, keep ordinary routing independent of the reference, report the final size honestly against the 25 KB reference, and preserve every behavioral-contract assertion.`
- **In Scope**:
  - `workflows/route.md` (normative rules stay inline, including the restored release-evidence, Tier 2, and Tier 3 guardrails; model-tier table, visual flow, diagnostic detail, and extended commentary extracted)
  - `docs/references/route-matrix-reference.md` (conditional supplementary reference with explicit authority ownership, reader-facing, not an installer runtime dependency; duplicated Tier 2 routing table removed in the restoration pass)
  - `scripts/tests/run-release-archive-export-tests.sh` (archive + installed-path presence assertions)
  - `scripts/tests/run-release-archive-export-tests.ps1` (PowerShell twin assertions)
  - `scripts/tests/run-reference-link-tests.sh` + `scripts/tests/run-reference-link-tests.ps1` (fixture stub so the link-resolution harness resolves the new reference link)
  - `scripts/measure-ceremony-overhead.sh` + `scripts/measure-ceremony-overhead.ps1` (POLICY_ANCHORS hashes restated for the lines whose wording was trimmed; no anchor phrase changed)
  - `docs/BENCHMARKS.md` (documentation-only restatement in Commit 2 anchored to the exact implementation commit SHA)
  - `CHANGELOG.md` (one concise `[Unreleased]` entry listing every actual changed file)
  - `docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.md` (finalize merged #913 record only)
  - `docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.scope-001.md` (finalize completed outcome only)
  - `docs/tasks/TASK-2026-12-13-914-modularize-route.md` (this record)
- **Explicit Non-Goals**:
  - `Issue #915 is not touched. Issues #911-#913 are not reworked (the #913 records are finalized post-merge only).`
  - `No change to L0-L3 ceremony definitions, escalation triggers, scripts/workflow-invocation-classes.txt, init.sh, init.ps1, or scripts/setup-assert-files.txt.`
  - `No normative routing rule moves into the extra-loaded reference; every required decision and guardrail stays inline in workflows/route.md, and the reference never owns ordinary routing.`
  - `No merge, tag, release, deployment, auto-merge, or issue closure without explicit human authorization.`
- **Dependencies**: `origin/main d0a5f2d06ea4883f8da6cd640639df788521b6c3 (includes merged #913 / PR #918); no new dependency.`
- **Risk**: `Medium - large prose restructure; mitigation is the pre-edit assertion inventory, verbatim POLICY_ANCHOR phrases with restated hashes where wording trimmed, both behavioral suites and both archive-export suites in both shells, and hook-boundary discipline (no user-owned ignored docs/STATE.md staged).`
- **Verification Condition**: `Both behavioral contract suites and both release-archive-export suites pass with the new presence assertions; validate-references --strict . (the root argument is required in this checkout; without it the script looks for the .promptkit directory and exits 1), validate-workflow-invocation, measure-tokens --strict, measure-per-task-tokens --strict, measure-ceremony-overhead --strict, measure-turbo-overhead --strict, validate-execution-control --strict --authorization-baseline origin/main, check-changelog-entry, check-math-labels, scan-staged-secrets pass in both shells; git diff --check passes; PR exact-head Linux and Windows CI checks pass. Canonical token formula floor((normalized UTF-8 bytes + 2) / 4) throughout, never mixed with the simplified bytes/4 estimate.`

## Size Measurements (canonical formula `floor((UTF-8 bytes after CR stripping + 2) / 4)`)
- Before (`workflows/route.md` at starting SHA): `40,487` raw UTF-8 bytes, `398` lines, `10,122` canonical tokens.
- After (`workflows/route.md`): `26,614` raw UTF-8 bytes, `261` lines, `6,654` canonical tokens (initial modularization at `01b617a`: 25,440 B / 272 lines / 6,360 tok; first seam cleanup at `c71336b`: 25,218 B / 265 lines / 6,305 tok; final extraction-seam deduplication at `7ba3647`: 24,540 B / 245 lines / 6,135 tok; inline-guardrail restoration at `0efb8fe`: 26,933 B / 263 lines / 6,733 tok; edge-case-reference trim at `519ba21`: 26,614 B / 261 lines / 6,654 tok). Size units: 26,614 B = 25.99 KiB = 26.61 kB. After the restoration the file is above both the 25,000 B decimal bound (by 1,614 B) and the 25,600 B binary bound (by 1,014 B); this record states that plainly and does not claim compliance. Delta vs original: -13,873 B / -137 lines / -3,468 tok. Full set 138,702 -> 135,234 tok; core-six 34,446 -> 30,977 tok.
- New (`docs/references/route-matrix-reference.md`): `12,319` raw UTF-8 bytes, `147` lines, `3,080` canonical tokens (`floor((12,319 + 2) / 4)`), up `408` B / `+4` lines / `+102` tok from `11,911` B / `143` lines / `2,978` tok at `519ba21` after the final docs-only authority-wording pass. The preamble now states authority ownership: `workflows/route.md` stays authoritative for Level 0–3 classification, risk assessment, workflow selection, routing guardrails, and release-evidence boundaries; each canonical protocol stays authoritative for its own domain, such as subagent delegation and context acquisition; the reference may summarize or illustrate those requirements but must not introduce, override, or replace them, and ordinary routing never requires it.
- No `docs/STATE.md` guard threshold, ceremony definition, escalation trigger, or validator rule changed.

## Acceptance Criteria
- [x] **AC-914-1**: Every normative routing decision rule and required guardrail remains inline in `workflows/route.md` (L0-L3 criteria + risk-before-size, tie-break, escalation precedence, Level 2 vs Level 3 boundary, Level 3 downgrade guardrails, release-evidence routing including the `pushes` prohibition, milestone/human-authorization boundaries, proactive level-fit, decision matrix, diagnostic questions, Smart Auto-Route guardrails including all 18 Tier 2 targets and the Tier 3 write-wave safeguards); no decision logic moves to `docs/references/route-matrix-reference.md`, which is a conditional supplementary reference (not an independent policy authority) with no full-text normative mirrors.
  - **Result**: `Complete locally`
  - **Evidence**: `Independent diff review this record; behavioral contracts in both shells (Verification Evidence).`
- [x] **AC-914-2**: Verbose edge-case walkthroughs extracted to `docs/references/route-matrix-reference.md` as strictly conditional load; the duplicated Tier 2 routing table is removed, so `workflows/route.md` alone owns ordinary routing and all required guardrails. Final `workflows/route.md` is 26,614 B / 261 lines / 6,654 canonical tokens (25,440 B / 272 / 6,360 at `01b617a`; 25,218 B / 265 / 6,305 at `c71336b`; 24,540 B / 245 / 6,135 at `7ba3647`; restored guardrails at `0efb8fe`: 26,933 B / 263 / 6,733; reference trim at `519ba21`: 26,614 B / 261 / 6,654). The final size is above both the 25,000 B decimal and 25,600 B binary references by 1,614 B and 1,014 B; restoring the omitted guardrails took precedence over the earlier size target, and the record does not claim compliance. Reference: 12,319 B / 147 lines / 3,080 tok (up 408 B / +4 lines / +102 tok from 11,911 B / 143 lines / 2,978 tok at `519ba21`), supplementary and conditional only, with `workflows/route.md` and each canonical protocol authoritative in their own domains.
  - **Result**: `Complete locally; final size is above the 25 kB decimal and 25 KiB binary references because the guardrail restoration took precedence`
  - **Evidence**: `wc -c -l this turn; canonical token computation recorded above.`
- [x] **AC-914-3**: All 47 `workflows/route.md` behavioral assertion lines per shell preserved without weakening, deletion, or silent reclassification (44 direct positive + 2 direct negative + 1 cross-file README link = 47; the 48th textual match per shell is a scenario banner/log line, not an assertion; see inventory).
  - **Result**: `Complete locally`
  - **Evidence**: `scripts/tests/run-behavioral-contract-tests.sh and .ps1 full runs (Verification Evidence).`
- [x] **AC-914-4**: All 5 `workflows/route.md` `POLICY_ANCHORS` valid in both `scripts/measure-ceremony-overhead.sh` and `.ps1` (phrases unchanged; hashes restated in both twins for the three trimmed Ceremony lines: `1ef831f18e2af969`, `efd50327cbaaf6b3`, `3e745f9ba8fa0ce7`; the Level 3 and release-tail anchors unchanged).
  - **Result**: `Complete locally`
  - **Evidence**: `bash scripts/measure-ceremony-overhead.sh --strict -> CEREMONY_GATE|PASS; PowerShell twin same.`
- [x] **AC-914-5**: `docs/references/route-matrix-reference.md` asserted present in the extracted Git archive and at `.promptkit/docs/references/route-matrix-reference.md` in the installation simulation, in both archive-export suites; file not added to `scripts/setup-assert-files.txt`; no `init.sh`/`init.ps1` change (whole-tree copy already ships it).
  - **Result**: `Complete locally (post-commit; archive built from HEAD)`
  - **Evidence**: `scripts/tests/run-release-archive-export-tests.sh and .ps1 on the documentation commit, archive built from HEAD (Verification Evidence).`
- [x] **AC-914-6**: Provenance: the original implementation and review-fix commits remain intact; restoration Commit A (`workflows/route.md`) is followed by documentation-only Commit B (`docs/references/route-matrix-reference.md` boundary cleanup, `docs/BENCHMARKS.md` restatement anchored to the exact Commit A SHA, `CHANGELOG.md`, this record). The audit follow-up Commit C (`workflows/route.md` pointer removal + reference boundary trim) is followed by documentation-only Commit D restating the figures at Commit C. A final provenance-only Commit E records the verified head `f78aead` and fresh CI run `49088805931`; because a commit cannot contain its own SHA, Commit E's exact-head CI is recorded on PR #919. The measurement restatements use the canonical formula with raw bytes and line counts. A final docs-only authority-wording commit follows the provenance commit; it changes only the reference preamble, `docs/BENCHMARKS.md`, `CHANGELOG.md`, and this record, and leaves `workflows/route.md`, the `POLICY_ANCHORS`, the benchmark anchor `519ba21`, route 26,614 B, the full-set 135,234 tok and core-six 30,977 tok totals, and the 2,369 Balanced / 1,424 Lite directive weights unchanged. One `[Unreleased]` CHANGELOG entry lists every actual changed file.
  - **Result**: `Complete locally; Commit A through D, the final provenance commit, and the docs-only authority-wording pass are recorded.`
  - **Evidence**: `Commit A and Commit B SHAs in Commit Evidence; check-changelog-entry PASS both shells; runs 49088805931 (f78aead), 49090597275 (9de011b), and 49095265583 (14cfea2) each passed 12/12 with 0 skipped; this record-refresh commit's exact-head CI is on PR #919 (no self-referencing SHA).`
- [x] **AC-914-7**: Merged #913 Task Record and Scope Change Record finalized truthfully (PR #918 merged `d0a5f2d`, final head `a9ebeb3`, CI run `49060081332` 12/12 with 0 skipped, issue #913 closed completed; Maintainer Exception preserved; human review and separate maintainer authorization without claiming a formal GitHub PR review) and kept out of any `docs/STATE.md` staging (user-owned ignored file, Section 8 continuity entry only, Section 3 untouched as #913 does not own the active working set).
  - **Result**: `Complete locally`
  - **Evidence**: `docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.md and .scope-001.md diffs; git check-ignore docs/STATE.md -> .git/info/exclude.`
- [x] **AC-914-8**: Full dual-shell local verification passes (see Verification Condition) and the PR exact-head Linux/Windows CI passes; adversarial self-audit on the final head confirms inline normative rules, intact assertions, archive presence, anchors, benchmark anchor/formula, changelog completeness, record conformance, zero dangling links, and zero unauthorized file changes. Merge then executed under separate maintainer authorization, and #914 closed as completed.
  - **Result**: `Complete. Both shells 1235/0 behavioral, 37/0 archive-export, and 10/0 reference-link at review time; exact-head CI run 49097614051 on the final PR head 1f538aeb1643ad9ef2655e6bb32dcc6bdb2e203d passed 12/12 jobs with 0 skipped. PR #919 then merged via --merge at 2026-12-13T10:29:00Z into merge commit 386772c204edb0610361b5e05590e5284096f843; the remote feature branch refactor/914-modularize-route was deleted, and issue #914 closed as completed at 2026-12-13T10:29:42Z. Earlier heads 788f285 (run 49086773269), f78aead (run 49088805931), 9de011b (run 49090597275), and 14cfea2 (run 49095265583) each passed 12/12 with 0 skipped.`
  - **Evidence**: `Local dual-shell gates in Verification Evidence; gh run view 49097614051 (12/12 success, 0 skipped) on 1f538ae; gh pr view 919 (MERGED, mergeCommit 386772c, mergedAt 2026-12-13T10:29:00Z); git ls-remote --heads origin refs/heads/refactor/914* returned nothing (branch deleted); gh issue view 914 (CLOSED, COMPLETED, closedAt 2026-12-13T10:29:42Z).`

## Pre-Edit Assertion Inventory (at starting SHA `d0a5f2d`)
Method: `rg -n "workflows/route.md" scripts/tests/run-behavioral-contract-tests.sh` and the `.ps1` twin (48 textual matches each). Measured split: **44 direct positive + 2 direct negative + 1 cross-file (README.md link) = 47 actual assertion lines**, plus 1 scenario banner/log line = 48 total matches, identical in both shells. No indirect check touches `workflows/route.md` beyond these lines (the cross-file line asserts `README.md` contains the route link). No assertion was weakened, deleted, or silently reclassified.

### Bash (`scripts/tests/run-behavioral-contract-tests.sh`) — 44 positive + 2 negative + 1 cross-file = 47 assertions (+1 banner = 48 matches)
Positive (asserted pattern -> line):
- 335: `Level 0 — Direct`
- 336: `understand → change → verify`
- 341: `Level 1 — Standard`
- 342: `does .*not.* trigger Level 2 \(Controlled\) requirements`
- 348: `Level 2 — Controlled`
- 349: `docs/tasks/<task-id>\.md`
- 357: `human authorization`
- 361: `Level 3 Downgrade Guardrails`
- 362: `no tag creation, release publication, production deployment`
- 363: `Release Coordinator approval`
- 364: `closure record for any existing release evidence`
- 368: `Canonical Mapping & Legacy Compatibility`
- 369: `sole authority for Level`
- 376: `treat release and evidence work as Level 3`
- 386: `workflows/route\.md.*is the canonical authority`
- 390: `pk:fix`
- 478: `Wrong Profile / Mode Upgrade`
- 484: `Unshaped Option Space`
- 505: `Tie-Break`
- 699: `New Project / Greenfield Inception`
- 1105: `workflows/auto.md`
- 1206: `Proactive Level-Fit Check`
- 1207: `Milestone Boundaries`
- 1208: `Proposed, never forced`
- 1209: `Verification is not downgraded`
- 1210: `Checkpoint Cadence by Project Size`
- 1211: `record-keeping is not progress`
- 1212: `workflows/checkpoint.md`
- 1216: `never reclassifies work`
- 1217: `yield to PromptKit Hard Gates`
- 1218: `collide with PromptKit`
- 2515: `Explicitly User-Invoked External Craft Skills`
- 2516: `Never emit a second .*Auto-routed`
- 2933: `Read-only-by-default audit`
- 2969: `informational-only request`
- 2970: `no commit at all`
- 2971: `Level 2 vs Level 3 boundary [(]public contracts[)]`
- 2972: `Sequential Orchestration`
- 2973: `never two competing primary workflows at once`
- 3042: `Breaking or release-coupled public contract changes, releases, tags`
- 3043: `additive or non-breaking contract work to Level 2 [(]Controlled[)]`
- 3044: `or multi-component changes .*Level 2 [(]Controlled[)]`
- 3045: `Schema, auth, additive or otherwise non-breaking public contract`
- 3080: `breaking or release-coupled public contract/API changes`

Negative assertions (forbidden substring must stay absent):
- 2876: `RLS policies`
- 3081: `high-impact public contract/API changes`

Cross-file assertion:
- 385: `README.md` contains `For authoritative Level 0–3 classification.*workflows/route\.md`

Banner/log line (not an assertion):
- 1215: Scenario Y echo line

### PowerShell (`scripts/tests/run-behavioral-contract-tests.ps1`) — 44 positive + 2 negative + 1 cross-file = 47 assertions (+1 banner = 48 matches)
Positive (asserted pattern -> line):
- 393: `Level 0 — Direct`
- 394: `understand → change → verify`
- 398: `Level 1 — Standard`
- 399: `does .*not.* trigger Level 2 \(Controlled\) requirements`
- 404: `Level 2 — Controlled`
- 405: `docs/tasks/<task-id>\.md`
- 412: `human authorization`
- 415: `Level 3 Downgrade Guardrails`
- 416: `no tag creation, release publication, production deployment`
- 417: `Release Coordinator approval`
- 418: `closure record for any existing release evidence`
- 421: `Canonical Mapping & Legacy Compatibility`
- 422: `sole authority for Level`
- 429: `treat release and evidence work as Level 3`
- 438: `workflows/route\.md.*is the canonical authority`
- 441: `pk:fix`
- 524: `Wrong Profile / Mode Upgrade`
- 529: `Unshaped Option Space`
- 551: `Tie-Break`
- 760: `New Project / Greenfield Inception`
- 1143: `workflows/auto.md`
- 1237: `Proactive Level-Fit Check`
- 1238: `Milestone Boundaries`
- 1239: `Proposed, never forced`
- 1240: `Verification is not downgraded`
- 1241: `Checkpoint Cadence by Project Size`
- 1242: `record-keeping is not progress`
- 1243: `workflows/checkpoint.md`
- 1246: `never reclassifies work`
- 1247: `yield to PromptKit Hard Gates`
- 1248: `collide with PromptKit`
- 2372: `Explicitly User-Invoked External Craft Skills`
- 2373: `Never emit a second .*Auto-routed`
- 2717: `Read-only-by-default audit`
- 2744: `informational-only request`
- 2745: `no commit at all`
- 2746: `Level 2 vs Level 3 boundary [(]public contracts[)]`
- 2747: `Sequential Orchestration`
- 2748: `never two competing primary workflows at once`
- 2810: `Breaking or release-coupled public contract changes, releases, tags`
- 2811: `additive or non-breaking contract work to Level 2 [(]Controlled[)]`
- 2812: `or multi-component changes .*Level 2 [(]Controlled[)]`
- 2813: `Schema, auth, additive or otherwise non-breaking public contract`
- 2848: `breaking or release-coupled public contract/API changes`

Negative assertions:
- 2669: `RLS policies`
- 2849: `high-impact public contract/API changes`

Cross-file assertion:
- 437: `README.md` contains `For authoritative Level 0–3 classification.*workflows/route\.md`

Banner/log line (not an assertion):
- 1245: Scenario Y Write-Host line

### POLICY_ANCHORS (5 route anchors)
Mechanism in both `scripts/measure-ceremony-overhead.sh` (lines 161-165) and `.ps1` (lines 118-122): first line containing the phrase, whole-line SHA-256 (CR-stripped), first 16 hex chars. Phrases unchanged by this task; three Ceremony lines were trimmed, so their hashes were restated in both twins (see AC-914-4).
- `Direct execution. Zero task records` -> `33400d7a9b1552bb` at d0a5f2d (restated `1ef831f18e2af969`)
- `Natural workflow routing` -> `164e9e3470607701` at d0a5f2d (restated `efd50327cbaaf6b3`)
- `Requires a Local Task Record` -> `cef964ae7430feb8` at d0a5f2d (restated `3e745f9ba8fa0ce7`)
- `Uses full release candidate evaluation` -> `8edb52f8602095c1` (unchanged)
- `as supporting references; do not create a new command` -> `1ca0c1e74ad58f05` (unchanged)

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #914 modularization on refactor/914-modularize-route from d0a5f2d: finalize merged #913 records, modularize workflows/route.md with extraction to docs/references/route-matrix-reference.md, archive-presence tests both shells, POLICY_ANCHORS hash restatement both twins, two-commit benchmarks restatement anchored to implementation commit, CHANGELOG entry, this Task Record; then dual-shell gates, push, PR referencing Refs #914, exact-head CI, adversarial self-audit. No merge/tag/release/issue closure and no #915 work.`
- **Soft Checkpoint**: `After both behavioral contract suites pass locally (benchmark-number failures expected until Commit 2).`
- **Hard Checkpoint**: `After validate-execution-control --strict passes for both records, before push.`
- **Event-Driven Checkpoints**: `Any contract failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening a contract assertion, dropping a normative rule, or staging user-owned docs/STATE.md; any merge, tag, release, issue closure, or #915 start without explicit human authorization.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-13 04:00 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `None. PR #919 merged via --merge and issue #914 closed as completed; #915 continues under docs/tasks/TASK-2026-12-13-915-modularize-design-system.md.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-13 04:00 UTC` | `Field Engineer` | `Scoped issue #914 from origin/main d0a5f2d` | `refactor/914-modularize-route` |
| `planned` | `in_progress` | `2026-12-13 04:00 UTC` | `Field Engineer` | `Pre-edit inventory complete; modularization edits starting` | `47-line inventory per shell in this record; 5 POLICY_ANCHORS confirmed` |
| `in_progress` | `completed` | `2026-12-13 10:29 UTC` | `Maintainer (separate authorization)` | `PR #919 merged via --merge at 2026-12-13T10:29:00Z; issue #914 closed as completed` | `merge 386772c; exact-head run 49097614051 on 1f538ae` |

## Evidence and Completion
- **Changed Files**:
  - `workflows/route.md` - `modularized with decision rules inline; release-evidence, Tier 2 (all 18 targets), and Tier 3 guardrails restored; model-tier table, visual flow, diagnostic detail, extended commentary extracted`
  - `docs/references/route-matrix-reference.md` - `conditional supplementary reference with explicit authority ownership; duplicated Tier 2 routing table and all full-text normative mirrors removed so ordinary routing never loads it; it may summarize or illustrate, but never overrides the authoritative sources`
  - `scripts/tests/run-release-archive-export-tests.sh` - `archive + installed .promptkit presence assertions for docs/references/route-matrix-reference.md`
  - `scripts/tests/run-reference-link-tests.sh` - `fixture stub for docs/references/route-matrix-reference.md (link-resolution harness)`
  - `scripts/tests/run-release-archive-export-tests.ps1` - `PowerShell twin presence assertions`
  - `scripts/tests/run-reference-link-tests.ps1` - `PowerShell twin fixture stub for docs/references/route-matrix-reference.md`
  - `scripts/measure-ceremony-overhead.sh` - `POLICY_ANCHORS hashes restated for trimmed Ceremony lines`
  - `scripts/measure-ceremony-overhead.ps1` - `PowerShell twin hash restatement`
  - `docs/BENCHMARKS.md` - `documentation-only restatement in Commit 2 anchored to the exact implementation commit SHA`
  - `CHANGELOG.md` - `[Unreleased] entry for #914 listing every actual changed file`
  - `docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.md` - `finalized to completed after merged PR #918`
  - `docs/tasks/TASK-2026-12-13-913-modularize-checkpoint.scope-001.md` - `finalized to completed outcome`
  - `docs/tasks/TASK-2026-12-13-914-modularize-route.md` - `this record`
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `See Execution-Control Evidence below.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `Both shells: behavioral contracts 1235/0; release-archive export 37/0 (archive built from HEAD); reference-link harness 10/0; validate-references --strict . PASS; validate-workflow-invocation PASS; measure-tokens --strict PASS; measure-per-task-tokens --strict PASS; measure-ceremony-overhead --strict PASS (5 route POLICY_ANCHORS OK, no hash restatement needed by the restoration); measure-turbo-overhead --strict PASS; validate-execution-control --strict --authorization-baseline origin/main VALID, 125 records; check-changelog-entry PASS; check-math-labels PASS; scan-staged-secrets PASS on the full 13-file PR diff; git diff --check PASS. Route: 40,487 B / 398 lines / 10,122 tok -> 26,614 B / 261 lines / 6,654 tok at `519ba21` (canonical). Reference: 33,599 B / 338 lines / 8,400 tok -> 11,911 B / 143 lines / 2,978 tok at `519ba21` -> 12,319 B / 147 lines / 3,080 tok after the docs-only authority-wording pass (the reference is outside the workflow totals, so no published total moves). Size units: 26,614 B = 25.99 KiB = 26.61 kB, above both the 25,000 B decimal and 25,600 B binary references by 1,614 B and 1,014 B. Full set 138,702 -> 135,234 tok; core-six 34,446 -> 30,977 tok. No check is claimed locally that did not complete locally.`
- **CI Evidence**: `Exact-head CI run 49097614051 on the final PR head 1f538aeb1643ad9ef2655e6bb32dcc6bdb2e203d: 12/12 jobs passed, 0 skipped (Staged Secret Scan, Change Classification, Linux/Windows Docs & Contracts, six code shards total (2 Linux, 4 Windows), Lint & Validate per OS). Earlier exact-head runs each passed 12/12 with 0 skipped: 49086773269 (788f285), 49088805931 (f78aead), 49090597275 (9de011b), 49095265583 (14cfea2). PR #919 merged via --merge at 2026-12-13T10:29:00Z as merge commit 386772c204edb0610361b5e05590e5284096f843.`
- **Review Evidence**: `Human review of PR #919 completed before merge, and the maintainer gave separate explicit authorization to merge via --merge. No formal GitHub PR review submission (Approve / Request changes) is claimed. Independent review of head 938ca37 found four defects: stale benchmark anchor/cells, single conflated §11 row, non-compliant CHANGELOG units, and eight remaining extraction seams; 7ba3647, 9d2a746, and aef6636 fixed them. A later review found that the initial extraction had omitted pre-existing normative guardrails. 0efb8fe restores the release-evidence pushes prohibition, the full Tier 2 quality-gate obligation with all 18 targets, and the Tier 3 write-wave safeguards inline; the documentation-only commit that follows removes the duplicated Tier 2 routing table from the reference. The audit follow-up 519ba21 then removes the reference's remaining full-text normative mirrors and the three route.md pointers to them, so the reference is supplementary edge-case material only. A final docs-only pass replaces the earlier absolute no-authority framing with explicit authority ownership in the reference preamble, `docs/BENCHMARKS.md`, `CHANGELOG.md`, and this record, without changing any routing rule. This pass does not claim that no normative rule moved or changed.`
- **Commit Evidence**: `01b617a615c0269685e946fb4d7e289ef3bbb309 refactor(workflows): modularize route workflow (#914) -> b8999496cca214bf1c3cac330cd5f6467f70c57c docs(benchmarks): restate route figures at 01b617a -> 160e3925840c4d6940db9c980be52bdc9d814c74 fix(tests): stub route reference in link harness (#914) -> c71336b5ae2e327bddbddf2dd3294eeb3eaadd65 refactor(workflows): remove extraction seams from route (#914) -> 938ca375c82a76ac6aa1206882fa29cf46e8f890 docs(benchmarks): restate route figures at c71336b (#914) -> 7ba3647e2aefdb9c26b132610f0791c809b3bd56 refactor(workflows): dedupe remaining route extraction seams (#914) -> 9d2a7464ff8ca3b6ad811ea3eb471ae7d1918cf2 docs(benchmarks): restate route figures at 7ba3647 (#914) -> aef6636a835f633fa8b07a13adbde27e9482af79 docs(tasks): correct #914 verification evidence (#914) -> 0efb8feaa4fc1c89ae3d55b01d8216d1d5bc13bf refactor(workflows): restore inline route guardrails (#914) -> 788f285ccb7072a72a5f1923f8d55abde7eb52e7 docs(benchmarks): restate route figures at 0efb8fe (#914) -> 519ba21df621a8a278d81432cb92d2a24743d1e2 refactor(workflows): make route reference edge-case-only (#914) -> f78aead571a31a5bd92732e39106cc27d832f7e8 docs(benchmarks): restate route figures at 519ba21 (#914). A final provenance-only commit follows; it cites the verified head and fresh CI in this record, and its own SHA cannot be embedded in itself. The branch has seven commits in this round (0efb8fe, 788f285, 519ba21, f78aead, 9de011b, 14cfea2, and 1f538ae), not the original two. The final docs-only commit cites 9de011b / run 49090597275 as the preceding verified head and changes only the reference preamble, `docs/BENCHMARKS.md`, `CHANGELOG.md`, and this record. Final record-refresh commit 1f538aeb1643ad9ef2655e6bb32dcc6bdb2e203d docs(tasks): refresh #914 record for authority pass (#914); merge commit 386772c204edb0610361b5e05590e5284096f843 (Merge pull request #919 from lowqualityloey/refactor/914-modularize-route). Explicit paths, no AI attribution trailer; Refs #914 only, no closing keyword.`
- **Pull Request Evidence**: `PR #919 (https://github.com/lowqualityloey/promptkit-os/pull/919) off latest main referencing Refs #914. Merged via --merge at 2026-12-13T10:29:00Z; final PR head 1f538aeb1643ad9ef2655e6bb32dcc6bdb2e203d; merge commit 386772c204edb0610361b5e05590e5284096f843; remote feature branch refactor/914-modularize-route deleted; issue #914 closed as completed at 2026-12-13T10:29:42Z. Body lists the final changed files, route 26,614 B / 261 lines / 6,654 tok, reference 12,319 B / 147 lines / 3,080 tok with authority ownership stated, the honest over-bound units, and the restored-guardrail note. The body names this record's exact final head and exact-head CI run (a commit cannot name its own SHA). Preceding verified heads 9de011b1557c79685291e51f9139e2fe76dbf3df (run 49090597275) and 14cfea27bf6c2a27745dd912ab894dfba3bd97cd (run 49095265583), each 12/12 with 0 skipped.`
- **Release Evidence**: `N/A - no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-914-1 through AC-914-8 all satisfied. Local dual-shell gates passed, the final-head self-audit found no remaining gap, exact-head CI run 49097614051 passed 12/12 with 0 skipped on 1f538ae, human review completed, and the maintainer authorized the merge. PR #919 merged via --merge into 386772c; issue #914 closed as completed.`
- **Changed-File Summary**: `13 files: workflows/route.md, docs/references/route-matrix-reference.md, scripts/tests/run-release-archive-export-tests.sh, scripts/tests/run-release-archive-export-tests.ps1, scripts/tests/run-reference-link-tests.sh, scripts/tests/run-reference-link-tests.ps1, scripts/measure-ceremony-overhead.sh, scripts/measure-ceremony-overhead.ps1, docs/BENCHMARKS.md, CHANGELOG.md, finalized #913 Task Record, finalized #913 Scope Change Record, this Task Record. The final docs-only authority-wording commit touches only four files already in that list: docs/references/route-matrix-reference.md, docs/BENCHMARKS.md, CHANGELOG.md, and this Task Record. No init, template, protocol, workflow, validator, setup-assert, or STATE-guard file changed; docs/STATE.md (user-owned, ignored) is never staged.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `completed; maintainer authorization to merge via --merge; 2026-12-13 10:29 UTC (merge 2026-12-13T10:29:00Z, issue closed 2026-12-13T10:29:42Z).`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
