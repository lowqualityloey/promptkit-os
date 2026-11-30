# Task Record: Issues #829–#831 — Level 3 release evidence gates

<a id="TASK-2026-11-30-issue-829-830-831-l3-release-evidence-gates"></a>

## 1. Identity and Authority

- **Record Type**: `Task Record`
- **Task ID**: `TASK-2026-11-30-issue-829-830-831-l3-release-evidence-gates`
- **Ceremony Level**: `Level 2 (Controlled)`
- **PromptKit Adaptation Profile**: `none`
- **Work Type**: `Code Work`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/829`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `Worktree dsh-e968eac2-a147 (branch feat/829-830-831-l3-release-evidence-gates) for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, and release actions are not authorized without explicit human confirmation.`
- **Created**: `2026-11-30 02:00 UTC`

## 2. Objective and Boundaries

- **Objective**: `Ship issues #829, #830, and #831 as one branch: require the canonical Level 2 Task Record and Execution-Control Evidence for every Level 3 release, add lean claim-scoped evidence so narrow mount or sign-in observations cannot support deeper runtime claims, and require a green read-only pk:doctor state-freshness verdict before release closeout without weakening the STATE guard.`
- **In Scope**:
  - `workflows/ship.md`
  - `templates/release-checklist.md`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `docs/BENCHMARKS.md`
  - `CHANGELOG.md`
  - `docs/tasks/TASK-2026-11-30-issue-829-830-831-l3-release-evidence-gates.md`
- **Explicit Non-Goals**:
  - `Do not modify templates/agent-directive-template.md, templates/agent-directive-lite-template.md, templates/execution-task-record*.md, templates/execution-checkpoint*.md, templates/state-tracker-template.md, workflows/route.md, workflows/checkpoint.md, or workflows/doctor.md.`
  - `Do not create a second release authority or a parallel release workflow; the claim-scoped rules integrate into the existing Execution-Control Release Evidence Gate and Pattern C audit.`
  - `Do not add an automatic validator for semantic scope alignment; static checks validate presence and vocabulary only.`
  - `Do not change the default 6,000-token STATE guard, add a silent waiver, or let pk:doctor write docs/STATE.md.`
  - `Do not push, tag, open a pull request, merge, or add AI attribution trailers.`
- **Dependencies**: `origin/main 8cec8b3 contains the #832–#835 doctor worktree/checkpoint batch (including the STALE(bloat: eligible|irreducible) vocabulary, the Pattern C evidence audit, and the existing behavioral contract suites) that these changes build on; no other dependency.`
- **Risk**: `Medium — the release checklist is a measured Level 3 ceremony artifact, so its growth must be restated in both ceremony scripts and docs/BENCHMARKS.md, and the new release gates must align ship.md with route.md without adding a second release authority.`
- **Verification Condition**: `All gates green at HEAD: measure-tokens, measure-tokenizer-delta, measure-per-task-tokens, measure-turbo-overhead, measure-ceremony-overhead (Bash and PowerShell), Bash and PowerShell behavioral contract tests, validate-references, validate-execution-control, scan-staged-secrets, check-changelog-entry, and git diff --check.`

## 3. Acceptance Criteria

- [x] **AC-1**: `A Level 3 release always requires the canonical Level 2 Task Record and its Execution-Control Evidence section; consumer-repository status is not an exemption; N/A remains valid only for L0 and L1; ship.md and the release checklist no longer contradict route.md; Bash and PowerShell contract tests prove the exemption cannot return.`
  - **Result**: `pass`
  - **Evidence**: `workflows/ship.md Step 1 item 3 and Execution-Control Release Evidence Gate; templates/release-checklist.md heading and intro; behavioral contract Scenario AW assertions in both twins.`
- [x] **AC-2**: `Level 3 release records map every user-observable behavior claim to one Claim/Evidence/Scope/Status row with the four permitted status tokens; mount or sign-in evidence cannot support seated or interactive behavior; earlier evidence and not-verified rows stay explicit; code-level claims may cite tests or builds; missing rows or scope block completion; static checks stay presence/vocabulary only while semantic alignment stays with the Pattern C audit; both suites reject a sign-in-only seated claim and accept explicit earlier-evidence or seated evidence.`
  - **Result**: `pass`
  - **Evidence**: `release-checklist claim table and status vocabulary; ship.md gate and Pattern C scope bullet; Scenario AW static assertions and six offline claim-scope fixtures.`
- [x] **AC-3**: `pk:ship Step 1 and Step 5 require a read-only pk:doctor state-freshness verdict; OK, SKIP(no STATE.md), and SKIP(guard off) pass; eligible bloat blocks closeout until the pk:checkpoint archival flush is recorded; irreducible bloat blocks silent closeout until the bounded human-approved Section 1 compaction path is recorded; the 6,000-token guard is never weakened and pk:doctor never writes STATE.md; the release checklist carries the evidence field; both contract suites pin these mappings.`
  - **Result**: `pass`
  - **Evidence**: `workflows/ship.md Step 1 item 4, Step 5 item 3, and Completion Criteria; release-checklist State Freshness field; Scenario AW verdict-to-release assertions.`
- [x] **AC-4**: `The Level 3 ceremony baselines are restated in both ceremony scripts, docs/BENCHMARKS.md carries the re-measured full-set, Level 3, Level 3 band, pk:ship, and turbo figures, and CHANGELOG.md records all three issues under Unreleased.`
  - **Result**: `pass`
  - **Evidence**: `ceremony symbols L3 13847 / REQ:templates/release-checklist.md 3695 / BAND:L3:min 14826 / BAND:L3:max 19327 in both twin scripts; docs/BENCHMARKS.md re-measured figures; CHANGELOG.md Added and Changed bullets.`
- [x] **AC-5**: `All listed verification gates pass at HEAD, the two anchored ship.md lines are unchanged, and no file outside the declared scope or the frozen list was modified.`
  - **Result**: `pass`
  - **Evidence**: `Gate output recorded in Verification Evidence and the final changed-file diff.`

## 4. Execution Policy

- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Authorization Checkpoint Reference**: `N/A`
- **Soft Checkpoint**: `Around 60 minutes`
- **Hard Checkpoint**: `At or before 90 minutes`
- **Event-Driven Checkpoints**: `Milestone, task switch, scope expansion, handoff, compaction, or context drift`
- **Stop Conditions**: `Missing approval, failed verification, blocker, hard checkpoint, or developer stop`
- **Host Timer Capability**: `The host tracks elapsed turn time but cannot mechanically enforce the soft or hard checkpoint; the checkpoints remain operator obligations.`

## 5. State and Active Ownership

- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-11-30 02:00 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Independent review of the two local commits and the recorded gate output; no push, tag, merge, or release action until the reviewer approves.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Supporting Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-11-30 02:00 UTC` | `DeepSeek Harness agent (lead)` | `Record created for issues #829–#831` | `N/A` |
| `planned` | `in_progress` | `2026-11-30 02:01 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-11-30 02:05 UTC` | `DeepSeek Harness agent (lead)` | `All three issues, the mirrored docs, the contract suites, the ceremony restatement, the benchmarks, the changelog and this record are in place; two local commits are prepared.` | `Verification Evidence` |

## 6. Evidence and Completion Gate

- **Changed Files**:
  - `workflows/ship.md` - L3 execution-control requirement, claim-scoped evidence gate and Pattern C scope audit, state-freshness release gate
  - `templates/release-checklist.md` - required L2/L3 heading, State Freshness field, claim-scoped evidence table and vocabulary
  - `scripts/tests/run-behavioral-contract-tests.sh` - Scenario AW static assertions and offline claim-scope fixtures
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin of Scenario AW
  - `scripts/measure-ceremony-overhead.sh` - restated L3 and release-checklist ceremony baselines
  - `scripts/measure-ceremony-overhead.ps1` - PowerShell twin of the restated ceremony baselines
  - `docs/BENCHMARKS.md` - re-measured full set, Level 3 ceremony, pk:ship and turbo figures
  - `CHANGELOG.md` - entries for #829, #830, and #831
  - `docs/tasks/TASK-2026-11-30-issue-829-830-831-l3-release-evidence-gates.md` - this record
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `bash scripts/measure-tokens.sh --strict: BALANCED|2409|2425|PASS and LITE|1431|1450|PASS. bash scripts/measure-tokenizer-delta.sh --strict: TOKENIZER|BALANCED|cl100k_base|2429|2500|PASS, BALANCED|o200k_base|2419|2500|PASS, LITE|cl100k_base|1475|1500|PASS, LITE|o200k_base|1474|1500|PASS. bash scripts/measure-per-task-tokens.sh --strict: all six BASELINE rows PASS (fix 11396/10418, plan 21432/20454, ship 18231/17253 against 12861/24666/24761). bash scripts/measure-turbo-overhead.sh --strict: STRICT|plan|2.01|claim-window 1.00-2.60|PASS and STRICT|ship|2.01|claim-window 1.00-2.60|PASS. bash scripts/measure-ceremony-overhead.sh --strict: CEREMONY_GATE|PASS with L3 13847, REQ:templates/release-checklist.md 3695, BAND:L3:min 14826, BAND:L3:max 19327. pwsh -File scripts/measure-ceremony-overhead.ps1 -Strict: CEREMONY_GATE|PASS with the same figures. bash scripts/tests/run-behavioral-contract-tests.sh: Passed 905 | Failed 0. pwsh scripts/tests/run-behavioral-contract-tests.ps1: Passed 892 | Failed 0. bash scripts/validate-references.sh . --strict: all references valid. bash scripts/validate-execution-control.sh --root . --strict: VALID|RECORDS=93|ROOT=. after this record is added. bash scripts/scan-staged-secrets.sh . exits 0 with no findings. bash scripts/check-changelog-entry.sh: CHANGELOG_GATE|PASS|behavior-surface changes carry a CHANGELOG.md entry. git diff --check clean.`
- **Behavior IDs**: `N/A - TDD Enforcement Mode disabled`
- **TDD Intent Register**: `N/A - TDD Enforcement Mode disabled`
- **TDD Execution Evidence**: `N/A - TDD Enforcement Mode disabled`
- **TDD Exception Verification**: `N/A - Code Work`
- **CI Evidence**: `N/A - local worktree only; the Windows PowerShell legs are left to Windows CI after a pull request.`
- **Review Evidence**: `N/A - awaiting independent reviewer audit before push.`
- **Commit Evidence**: `N/A before commit; the implementation commit and the docs-only provenance commit on branch feat/829-830-831-l3-release-evidence-gates are recorded after this record.`
- **Pull Request Evidence**: `N/A - no PR authorized.`
- **Release Evidence**: `N/A`
- **Blocker and Resume Condition**: `None`

- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 pass; AC-2 pass; AC-3 pass; AC-4 pass; AC-5 pass.`
- **Changed-File Summary**: `Requires the canonical Level 2 Task Record and Execution-Control Evidence for every Level 3 release without a consumer exemption, adds a lean claim-scoped evidence table whose scope must support the claim, and makes a green read-only pk:doctor state-freshness verdict a precondition of release closeout with bounded remediation paths for archivable and irreducible STATE bloat.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Awaiting independent review, DeepSeek Harness agent (lead), 2026-11-30 02:05 UTC`
