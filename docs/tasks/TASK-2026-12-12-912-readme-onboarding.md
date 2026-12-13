# Task Record: Issue #912 — streamline README Quick Start and first-5-minutes onboarding

<a id="TASK-2026-12-12-912-readme-onboarding"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-12-912-readme-onboarding`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/912`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch docs/912-readme-onboarding cut from origin/main a2da015f40e2881d1449fefdaa3dd84eabbf3913 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, commits, push, pull-request creation, and CI confirmation authorized by the approved plan. Merge, tag, release, deployment, and issue closure require explicit human authorization. Stop before merge.`
- **Status**: `completed`
- **Created**: `2026-12-12 06:15 UTC`

## Boundaries
- **Objective**: `Trim the README Quick Start to a genuine fast path with one recommended beginner install path and the five-command loop, relocate alternate/manual install and complete removal guidance into QUICKSTART.md with progressive disclosure, reconcile QUICKSTART command naming onto the same five-command loop, and preserve every behavioral contract assertion and honest limitation disclosure.`
- **In Scope**:
  - `README.md` (Quick Start section only; later sections, token figures, host tiers, and limitation disclosures unchanged)
  - `QUICKSTART.md` (reconciled beginner command loop, install terminology, relocated removal section)
  - `CHANGELOG.md` (one concise `[Unreleased]` entry)
  - `docs/tasks/TASK-2026-12-12-911-directive-protocol-refs.md` (finalize merged record only)
  - `docs/tasks/TASK-2026-12-12-912-readme-onboarding.md` (this record)
- **Non-Goals**: `Issues #913, #914, #915 are not touched. No change to init.sh, init.ps1, package/bin/promptkit-os.js, workflows/, templates/, or protocols/. No removal of supported install channels. No inflated conformance claims. No merge, tag, release, or issue closure.`
- **Explicit Non-Goals**:
  - `No change to #913, #914, or #915 scope, files, or acceptance criteria.`
  - `No merge, tag, release, deployment, auto-merge, or issue closure without explicit human authorization.`
- **Dependencies**: `origin/main a2da015f40e2881d1449fefdaa3dd84eabbf3913 (includes merged #911 / PR #916); no other open task record is modified.`
- **Risk**: `Low - documentation-only restructure; mitigation is the pre-edit assertion inventory, verbatim preservation of removal safety guidance, and both behavioral suites in both shells.`
- **Verification Condition**: `Both behavioral contract suites report 0 failures; check-math-labels passes in both shells; validate-references --strict, validate-execution-control --strict --authorization-baseline origin/main, scan-staged-secrets, check-changelog-entry, and git diff --check pass; PR exact-head Linux and Windows CI checks pass.`
- **Starting SHA**: `a2da015f40e2881d1449fefdaa3dd84eabbf3913` (`origin/main` at branch creation; `git rev-parse HEAD` and `git rev-parse origin/main` both returned this value)

## Before Measurements (at starting SHA)
- `README.md`: `25,043` UTF-8 bytes, `313` lines; Quick Start section spans `101` lines (issue #912)
- `QUICKSTART.md`: `15,149` UTF-8 bytes, `363` lines

## After Measurements
- `README.md`: `20,698` UTF-8 bytes, `264` lines (Quick Start now 49 lines)
- `QUICKSTART.md`: `20,832` UTF-8 bytes, `416` lines

## Acceptance Criteria
- [x] **AC-912-1**: `README.md` Quick Start trimmed to one recommended beginner install command, one first prompt, and the beginner command loop, linking to QUICKSTART.md for alternate/manual install, updating, and removal.
  - **Result**: `Complete`
  - **Evidence**: `Bash and PowerShell behavioral contracts 1235/0; exact-head CI run 48950058658 success on 6562b826d67c1faa7398b3141722b8358ef7493e (Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; six code shards skipped, not executed).`
- [x] **AC-912-2**: Command grouping reconciled to one consistent named beginner set (`The five-command loop`) in both files, with each command's beginner purpose and Balanced vs Lite availability stated.
  - **Result**: `Complete`
  - **Evidence**: `Bash and PowerShell behavioral contracts 1235/0; exact-head CI run 48950058658 success on 6562b826d67c1faa7398b3141722b8358ef7493e (Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; six code shards skipped, not executed).`
- [x] **AC-912-3**: QUICKSTART.md organizes relocated install/removal material with clear section hierarchy and preserves all safety warnings and uninstall guidance (courier vs submodule, tracked/untracked/ignored inspection, --all history, deinit + git rm, no git -C .promptkit post-deinit, directive stripping, user-owned PROMPTKIT.md / docs/STATE.md).
  - **Result**: `Complete`
  - **Evidence**: `Bash and PowerShell behavioral contracts 1235/0; exact-head CI run 48950058658 success on 6562b826d67c1faa7398b3141722b8358ef7493e (Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; six code shards skipped, not executed).`
- [x] **AC-912-4**: Honest limitation disclosures (HOST-CONFORMANCE, ENFORCEMENT, Tier 1 vs Tier 2/3) and directive token figures (2,369 Balanced / 1,424 Lite) remain intact and accurate.
  - **Result**: `Complete`
  - **Evidence**: `Bash and PowerShell behavioral contracts 1235/0; exact-head CI run 48950058658 success on 6562b826d67c1faa7398b3141722b8358ef7493e (Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; six code shards skipped, not executed).`
- [x] **AC-912-5**: Every README.md and QUICKSTART.md behavioral contract assertion preserved without weakening or deletion; any relocated-content target update applied in both shells without weakening the contract.
  - **Result**: `Complete`
  - **Evidence**: `Bash and PowerShell behavioral contracts 1235/0; exact-head CI run 48950058658 success on 6562b826d67c1faa7398b3141722b8358ef7493e (Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; six code shards skipped, not executed).`
- [x] **AC-912-6**: Before/after bytes and lines recorded for README.md and QUICKSTART.md; strict Bash and PowerShell gates pass with zero failures.
  - **Result**: `Complete`
  - **Evidence**: `Bash and PowerShell behavioral contracts 1235/0; exact-head CI run 48950058658 success on 6562b826d67c1faa7398b3141722b8358ef7493e (Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; six code shards skipped, not executed).`
- [x] **AC-912-7**: Merged #911 Task Record finalized to completed with true merge evidence; this record kept `in_progress` until human merge of the #912 PR.
  - **Result**: `Complete`
  - **Evidence**: `Bash and PowerShell behavioral contracts 1235/0; exact-head CI run 48950058658 success on 6562b826d67c1faa7398b3141722b8358ef7493e (Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; six code shards skipped, not executed).`

## Pre-Edit Assertion Inventory
Method: `rg -n "README.md|QUICKSTART.md" scripts/tests/run-behavioral-contract-tests.sh` and the `.ps1` twin at starting SHA `a2da015`, excluding `docs/stacks/README.md`, `docs/recipes/README.md`, and `package/README.md` targets. Count distinction: per shell there are 21 direct assert lines (15 positive `README.md` asserts, 1 negative `README.md` assert, 4 positive `QUICKSTART.md` asserts, and 1 negative `QUICKSTART.md` assert) plus 3 indirect lines (stale workflow-count scan over both files, FAQ count claim scan over README.md/FAQ.md, recipe-file guard) = 24 path lines per shell. Issue #912 cited 30 direct path-specific assertions per shell, which counts additional README-adjacent lines (stacks/recipes/package README targets and PASS echo lines) that this inventory treats as out-of-scope targets. Every assertion below is preserved verbatim; no assertion is weakened or deleted. At-risk strings when moving removal text: `courier, not a dependency` and `git submodule add` (README.md asserts), kept in the trimmed README Quick Start.

### Bash (`scripts/tests/run-behavioral-contract-tests.sh`) — 21 direct + 3 indirect = 24 lines
- 371: `assert_contains "README.md" "Level 0 — Direct"`
- 372: `assert_contains "README.md" "Task Ceremony Levels \\(Level 0–3 Execution\\)"`
- 373: `assert_contains "README.md" "Level 1 .*does NOT require a Task Record"`
- 374: `assert_contains "README.md" "Level 2 .*Requires a canonical Local Task Record"`
- 375: `assert_contains "README.md" "Level 3 .*Requires Level 2 evidence"`
- 384: `assert_contains "README.md" "Start Here: Most Work Is Level 1"`
- 385: `assert_contains "README.md" "For authoritative Level 0–3 classification.*workflows/route\\.md"`
- 415: `assert_contains "README.md" "### The five-command loop"`
- 488: `assert_contains "README.md" "Divergent Ideation"`
- 1438: `assert_contains "README.md" "courier, not a dependency"`
- 1439: `assert_contains "README.md" "git submodule add"`
- 1440: `assert_contains "QUICKSTART.md" "npx promptkit-os@latest"`
- 2485: `assert_contains "README.md" "eleven host configurations"`
- 3056: `assert_contains "QUICKSTART.md" 'Level 2 — Controlled[*][*] [|] Relational schemas, auth, additive/non-breaking contracts'`
- 3057: `assert_contains "QUICKSTART.md" 'Level 3 — Release-Critical.*breaking/release-coupled contracts'`
- 3060: `assert_contains "README.md" 'read-only by default; its sole opt-in write is `--fix`'`
- 3061: `assert_not_contains "README.md" 'reports drift and never writes'`
- 3062: `assert_contains "README.md" 'additive or non-breaking public contract changes'`
- 3063: `assert_contains "README.md" 'breaking or release-coupled contract changes'`
- 3064: `assert_contains "QUICKSTART.md" 'writes nothing unless you pass `--fix`'`
- 3065: `assert_not_contains "QUICKSTART.md" 'reports rot without writing'`
- 580 indirect: stale workflow-count scan includes both files
- 777 indirect: FAQ count claim scan over README.md and FAQ.md
- 1290 indirect: recipe `README.md` filename guard (excluded target, listed for completeness)

### PowerShell (`scripts/tests/run-behavioral-contract-tests.ps1`) — 21 direct + 3 indirect = 24 lines
- 424: `Assert-Contains "README.md" "Level 0 — Direct"`
- 425: `Assert-Contains "README.md" "Task Ceremony Levels \\(Level 0–3 Execution\\)"`
- 426: `Assert-Contains "README.md" "Level 1 .*does NOT require a Task Record"`
- 427: `Assert-Contains "README.md" "Level 2 .*Requires a canonical Local Task Record"`
- 428: `Assert-Contains "README.md" "Level 3 .*Requires Level 2 evidence"`
- 436: `Assert-Contains "README.md" "Start Here: Most Work Is Level 1"`
- 437: `Assert-Contains "README.md" "For authoritative Level 0–3 classification.*workflows/route\\.md"`
- 464: `Assert-Contains "README.md" "### The five-command loop"`
- 533: `Assert-Contains "README.md" "Divergent Ideation"`
- 1448: `Assert-Contains "README.md" "courier, not a dependency"`
- 1449: `Assert-Contains "README.md" "git submodule add"`
- 1450: `Assert-Contains "QUICKSTART.md" "npx promptkit-os@latest"`
- 2341: `Assert-Contains "README.md" "eleven host configurations"`
- 2824: `Assert-Contains "QUICKSTART.md" 'Level 2 — Controlled[*][*] [|] Relational schemas, auth, additive/non-breaking contracts'`
- 2825: `Assert-Contains "QUICKSTART.md" 'Level 3 — Release-Critical.*breaking/release-coupled contracts'`
- 2828: `Assert-Contains "README.md" "read-only by default; its sole opt-in write is `--fix`"`
- 2829: `Assert-NotContains "README.md" 'reports drift and never writes'`
- 2830: `Assert-Contains "README.md" 'additive or non-breaking public contract changes'`
- 2831: `Assert-Contains "README.md" 'breaking or release-coupled contract changes'`
- 2832: `Assert-Contains "QUICKSTART.md" 'writes nothing unless you pass `--fix`'`
- 2833: `Assert-NotContains "QUICKSTART.md" 'reports rot without writing'`
- 625 indirect: stale workflow-count scan includes both files
- 837 indirect: FAQ count claim scan over README.md and FAQ.md
- 1306 indirect: recipe `README.md` filename guard (excluded target, listed for completeness)

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Issue #912 implementation on docs/912-readme-onboarding: finalize merged #911 record, trim README Quick Start, reconcile QUICKSTART loop/install terminology, relocate full removal guidance, CHANGELOG entry, this Task Record; then local gates, commit, push, PR, exact-head CI, and self-audit. No merge/tag/release/issue closure and no #913-#915 work.`
- **Soft Checkpoint**: `After both behavioral contract suites pass locally.`
- **Hard Checkpoint**: `After validate-execution-control --strict passes for both records, before push.`
- **Event-Driven Checkpoints**: `Any contract failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening a contract assertion or losing removal safety guidance; any merge, tag, release, issue closure, or #913-#915 start without explicit human authorization.`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable; wall-clock checkpoints are advisory.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-12 06:15 UTC`
- **Current Actor**: `Field Engineer (external coding session)`
- **Next Action**: `None. Terminal state reached after human merge authorization; see Transition History.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-12 06:15 UTC` | `Field Engineer` | `Scoped issue #912 from origin/main a2da015` | `docs/912-readme-onboarding` |
| `planned` | `in_progress` | `2026-12-12 06:15 UTC` | `Field Engineer` | `Pre-edit reads and assertion inventory complete; edits starting` | `issue #912; README.md; QUICKSTART.md inventory in this record` |
| `in_progress` | `completed` | `2026-12-12 08:09 UTC` | `Field Engineer` | `Human review complete and separate maintainer merge authorization given; PR #917 merged and issue #912 closed as completed` | `final head 6562b826d67c1faa7398b3141722b8358ef7493e; CI run 48950058658 success (six code shards skipped); merge commit e5fdab408cde5feb07397afec77224081c04faff` |

## Evidence and Completion
- **Changed Files**:
  - `README.md` - `Quick Start trimmed to recommended install, first prompt, and five-command loop`
  - `QUICKSTART.md` - `loop reconciled to five-command loop; full removal section added`
  - `CHANGELOG.md` - `[Unreleased] entry for #912`
  - `docs/tasks/TASK-2026-12-12-911-directive-protocol-refs.md` - `finalized to completed after merged PR #916`
  - `docs/tasks/TASK-2026-12-12-912-readme-onboarding.md` - `this record`
- **Scope Change Records**: `None.`
- **Checkpoint Records**: `See Execution-Control Evidence below.`
- **Handoff Records**: `None.`

## Execution-Control Evidence
- **Checkpoint Records**: `Finalized #911 record validates clean (VALID, 121 records) before #912 edits.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `Bash and PowerShell behavioral contracts 1235/0; check-math-labels PASS both shells; validate-references --strict pass both shells; validate-execution-control VALID 122 records both shells; staged secrets, changelog gate, and cached diff-check pass. README 25,043 B / 313 lines -> 20,698 B / 264 lines; QUICKSTART 15,149 B / 363 lines -> 20,832 B / 416 lines.`
- **CI Evidence**: `PR #917 exact-head CI run 48950058658 on 6562b826d67c1faa7398b3141722b8358ef7493e: success. Linux/Windows Docs & Contracts, lint/validation, Change Classification, and Staged Secret Scan passed; the six code shards were skipped (not executed).`
- **Review Evidence**: `Human review completed and separate maintainer merge authorization given after exact-head CI passed; no formal GitHub PR review submission is claimed. Adversarial self-audit completed on 2712611; gaps fixed in 39428ae and re-verified before merge.`
- **Commit Evidence**: `2712611c1875349f1f89fd07a2a4152e6e219bba (onboarding streamline and finalized #911 record); 39428ae91658b09f90edfd7b8f42088659efd9bb (audit-fix corrections); 6562b826d67c1faa7398b3141722b8358ef7493e (tiny correction: Task Record Completion State awaiting_review); explicit paths, no AI attribution trailer. Merge commit e5fdab408cde5feb07397afec77224081c04faff.`
- **Pull Request Evidence**: `PR #917 MERGED 2026-12-12T08:09:09Z. Final head 6562b826d67c1faa7398b3141722b8358ef7493e; exact-head CI run 48950058658 success (six code shards skipped, not executed); merge commit e5fdab408cde5feb07397afec77224081c04faff; issue #912 CLOSED as COMPLETED. https://github.com/lowqualityloey/promptkit-os/pull/917`
- **Release Evidence**: `N/A - no release action in scope.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-912-1 Complete; AC-912-2 Complete; AC-912-3 Complete; AC-912-4 Complete; AC-912-5 Complete; AC-912-6 Complete; AC-912-7 Complete.`
- **Changed-File Summary**: `5 files: README.md, QUICKSTART.md, CHANGELOG.md, finalized #911 Task Record, and this Task Record.`
- **Completion Exception**: `None.`
- **Completion Decision and Timestamp**: `completed; Field Engineer; 2026-12-12. Closed after human review, separate maintainer merge authorization, PR #917 merge e5fdab408cde5feb07397afec77224081c04faff, and issue #912 closure.`
