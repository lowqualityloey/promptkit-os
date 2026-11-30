# Task Record: pk:design token clarity and wiring guards
<a id="TASK-2026-11-30-design-token-clarity-and-wiring-guards"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-11-30-design-token-clarity-and-wiring-guards`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `Direct human request in the DeepSeek Harness session on 2026-11-30; no external issue or spec.`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `Worktree dsh-e968eac2-a147 (branch fix/design-token-clarity-and-wiring-guards) for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, and release actions are not authorized without explicit human confirmation.`
- **Created**: `2026-11-30 04:00 UTC`

## Boundaries
- **Objective**: `Remove green-first and pure-white example bias from the pk:design token documents, add an explicit brand-versus-semantic boundary and a DESIGN.md resolution gate, harden redesign wiring and responsive-reflow rules, and pin every rule in the Bash and PowerShell behavioral contract suites.`
- **In Scope**:
  - `templates/design-profile-template.md`
  - `templates/design-tokens-spec.md`
  - `workflows/design-system.md`
  - `docs/ADOPTION-GUIDE.md`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `docs/BENCHMARKS.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-11-30-design-token-clarity-and-wiring-guards.md`
- **Explicit Non-Goals**:
  - `Do not add new preset palettes or inline HTML color swatches; GitHub strips inline style attributes.`
  - `Do not build a competing visual-direction framework inside pk:design; an active external design skill keeps single ownership of visual direction and DESIGN.md.`
  - `Do not modify templates/agent-directive*.md, templates/release-checklist.md, templates/execution-*.md, templates/state-tracker-template.md, workflows/route.md, workflows/checkpoint.md, workflows/ship.md, workflows/doctor.md, or package/.`
  - `Do not push, tag, open a pull request, merge, or add AI attribution trailers.`
- **Dependencies**: `origin/main d4f6357755b37fd849956b604e773ed326382e53 carries the #829–#831 release-evidence batch and the existing behavioral contract suite; no other dependency.`
- **Risk**: `Low — documentation and test-only changes; the only measured surface is workflows/design-system.md in the 26-workflow token set, so docs/BENCHMARKS.md must be restated.`
- **Verification Condition**: `All listed gates pass at HEAD: measure-tokens, measure-tokenizer-delta, measure-per-task-tokens, measure-turbo-overhead, measure-ceremony-overhead, Bash and PowerShell behavioral contract tests, validate-references, validate-execution-control, scan-staged-secrets, check-changelog-entry, and git diff --check.`

## Acceptance Criteria
- [x] **AC-1**: `The design profile stops leading with Deep Forest Green and Sage, labels bracketed values as illustrations, forbids promoting semantic success green into --primary or brand navigation, scopes the pure-extreme prohibition to canvas and primary ink while permitting #ffffff on elevated and on-accent roles, adds the token-discipline, overflow-x: clip, minmax(0, 1fr), and Built for the Job rules, and names Hallmark alongside Impeccable.`
  - **Result**: `pass`
  - **Evidence**: `templates/design-profile-template.md sections 2, 5, and 8; Scenario AX assertions.`
- [x] **AC-2**: `The token spec labels the Slate scale an illustrative cool baseline, scopes its contrast-verified comments to the listed sample pairs, documents the elevated-surface #ffffff exception, and carries the three-line brand-derived palette recipe beside the presets.`
  - **Result**: `pass`
  - **Evidence**: `templates/design-tokens-spec.md primitive-scale, alias, and preset sections; Scenario AX assertions.`
- [x] **AC-3**: `pk:design resolves Surface Mode, Brand Primary, anchor hue, and Theme Default before component CSS, never copies bracketed examples or defaults to success green, preserves links, inputs, handlers, and headings on redesign, and hard-floors reflow with overflow-x: clip and minmax(0, 1fr); the adoption matrix names Impeccable and Hallmark.`
  - **Result**: `pass`
  - **Evidence**: `workflows/design-system.md requirement and Step 5 sections; docs/ADOPTION-GUIDE.md Design System Skills row; Scenario AX assertions.`
- [x] **AC-4**: `Bash and PowerShell behavioral contract tests pin every rule above, and CHANGELOG.md records the change under Unreleased.`
  - **Result**: `pass`
  - **Evidence**: `Scenario AX in both suites; CHANGELOG.md Unreleased Changed entry.`
- [x] **AC-5**: `The full-set token total is restated, all listed verification gates pass at HEAD, and no frozen or out-of-scope file is modified.`
  - **Result**: `pass`
  - **Evidence**: `docs/BENCHMARKS.md full-set 125,755 → 125,982 with core-six unchanged; gate output recorded under Verification Evidence; changed-file diff reviewed.`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Soft Checkpoint**: `Around 60 minutes`
- **Hard Checkpoint**: `At or before 90 minutes`
- **Event-Driven Checkpoints**: `Milestone, task switch, scope expansion, handoff, or compaction`
- **Stop Conditions**: `Missing approval, failed verification, blocker, hard checkpoint, or developer stop`
- **Host Timer Capability**: `The host tracks elapsed turn time but cannot mechanically enforce the soft or hard checkpoint; the checkpoints remain operator obligations.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-11-30 03:52 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead); Antigravity (independent reviewer)`
- **Next Action**: `None — PR #841 merged into main at d683253 after independent review and coordinator authorization; follow-up refinements tracked separately on fix/design-token-follow-up.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-11-30 04:00 UTC` | `DeepSeek Harness agent (lead)` | `Record created for the design token clarity task` | `N/A` |
| `planned` | `in_progress` | `2026-11-30 04:00 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-11-30 04:05 UTC` | `DeepSeek Harness agent (lead)` | `The four design documents, the mirrored Scenario AX assertions, the benchmark restatement, the changelog, and this record are in place; two local commits are prepared.` | `Verification Evidence` |
| `awaiting_review` | `completed` | `2026-11-30 04:28 UTC` | `Coordinator + Antigravity (reviewer)` | `Independent review passed, coordinator authorized push and merge, 12/12 CI checks green on PR #841, merged to main.` | `CI run 46351570482; PR #841 @ d683253` |

## Evidence and Completion
- **Changed Files**:
  - `templates/design-profile-template.md` - neutral brand examples, brand-versus-semantic boundary, canvas-versus-surface rule, token discipline, reflow hard floor, Built for the Job, Hallmark
  - `templates/design-tokens-spec.md` - illustrative Slate baseline, scoped contrast comments, elevated-surface exception, brand-derived palette recipe
  - `workflows/design-system.md` - DESIGN.md resolution gate, scoped No Pure Extremes, redesign wiring preservation, overflow x rules, Hallmark delegation
  - `docs/ADOPTION-GUIDE.md` - Design System Skills row names Hallmark alongside Impeccable
  - `scripts/tests/run-behavioral-contract-tests.sh` - Scenario AX design-token assertions
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin of Scenario AX
  - `docs/BENCHMARKS.md` - full-set total restated to 125,982 tok
  - `CHANGELOG.md` - Unreleased Changed entry for the design-token clarity polish
  - `docs/tasks/TASK-2026-11-30-design-token-clarity-and-wiring-guards.md` - this record
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `bash scripts/measure-tokens.sh --strict: BALANCED|2409|2425|PASS and LITE|1431|1450|PASS. bash scripts/measure-tokenizer-delta.sh --strict: TOKENIZER|BALANCED|cl100k_base|2429|2500|PASS, BALANCED|o200k_base|2419|2500|PASS, LITE|cl100k_base|1475|1500|PASS, LITE|o200k_base|1474|1500|PASS. bash scripts/measure-per-task-tokens.sh --strict: all six BASELINE rows PASS (fix 11396/10418, plan 21432/20454, ship 18231/17253 against 12861/24666/24761). bash scripts/measure-turbo-overhead.sh --strict: STRICT|plan|2.01|claim-window 1.00-2.60|PASS and STRICT|ship|2.01|claim-window 1.00-2.60|PASS. bash scripts/measure-ceremony-overhead.sh --strict: CEREMONY_GATE|PASS with unchanged L2 and L3 bands. pwsh -File scripts/measure-ceremony-overhead.ps1 -Strict: CEREMONY_GATE|PASS. bash scripts/tests/run-behavioral-contract-tests.sh: Passed 935 | Failed 0. pwsh scripts/tests/run-behavioral-contract-tests.ps1: Passed 922 | Failed 0. bash scripts/validate-references.sh . --strict: all references valid. bash scripts/validate-execution-control.sh --root . --strict: VALID|RECORDS=94|ROOT=. bash scripts/scan-staged-secrets.sh .: exit 0 with no findings after staging. bash scripts/check-changelog-entry.sh: CHANGELOG_GATE|PASS at HEAD. git diff --check: clean.`
- **CI Evidence**: `GitHub Actions PromptKit OS CI run 46351570482 on commit 560b6ac (PR #841): 12/12 checks passed (Linux and Windows Docs & Contracts, code shards, and Lint & Validate).`
- **Review Evidence**: `Independent agent review (Antigravity) approved commits 42bf0aa and 560b6ac; coordinator subsequently requested PR #841 push and merge.`
- **Commit Evidence**: `Implementation commit 42bf0aa and benchmark provenance commit 560b6ac on fix/design-token-clarity-and-wiring-guards, merged via PR #841 merge commit d683253.`
- **Pull Request Evidence**: `PR #841 (https://github.com/lowqualityloey/promptkit-os/pull/841) merged to main at d6832538dc0ac181206de71b75eff7a23c272143 on 2026-11-30T04:28:15Z (authorized retroactively after the original local-only boundary).`
- **Release Evidence**: `N/A`
- **Blocker and Resume Condition**: `None`

- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 pass; AC-2 pass; AC-3 pass; AC-4 pass; AC-5 pass.`
- **Changed-File Summary**: `Removes green-first and pure-white example bias from the pk:design token documents, draws an explicit boundary between brand and semantic color, adds a DESIGN.md resolution gate and redesign wiring-preservation rule, hardens reflow with overflow-x: clip and minmax(0, 1fr), adds an anti-filler Built for the Job rule, names Hallmark alongside Impeccable, and pins every rule in both behavioral contract suites.`
- **Completion Exception**: `Historical note: the initial Approval Boundary recorded local-only execution; coordinator subsequently authorized PR #841 creation and merge at d683253.`
- **Completion Decision and Timestamp**: `Completed via PR #841 merge @ d683253, 2026-11-30 04:28 UTC`
