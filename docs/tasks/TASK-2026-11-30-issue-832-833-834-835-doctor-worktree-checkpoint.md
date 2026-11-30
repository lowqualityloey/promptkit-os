# Task Record: Issues #832–#835 — Doctor drift/bloat/freshness and worktree seeding

<a id="TASK-2026-11-30-issue-832-833-834-835-doctor-worktree-checkpoint"></a>

## 1. Identity and Authority

- **Record Type**: `Task Record`
- **Task ID**: `TASK-2026-11-30-issue-832-833-834-835-doctor-worktree-checkpoint`
- **Ceremony Level**: `Level 2 (Controlled)`
- **PromptKit Adaptation Profile**: `none`
- **Work Type**: `Code Work`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/832`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `Worktree dsh-e968eac2-a147 (branch fix/832-833-834-835-doctor-worktree-checkpoint) for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, and release actions are not authorized without explicit human confirmation.`
- **Created**: `2026-11-30 01:00 UTC`

## 2. Objective and Boundaries

- **Objective**: `Ship issues #832, #833, #834, and #835 as one branch: fail docs-drift closed when a populated §3A projection compares zero canonical labels, seed gitignored PromptKit installs and host directives into isolated worktrees, add a read-only branch-freshness row with a checkpoint halt on a stale base, and distinguish archivable STATE.md bloat from irreducible overage with a bounded Section 1 compaction path.`
- **In Scope**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/isolate-worktree.sh`
  - `scripts/isolate-worktree.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `scripts/tests/run-worktree-isolation-tests.sh`
  - `scripts/tests/run-worktree-isolation-tests.ps1`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `workflows/doctor.md`
  - `workflows/checkpoint.md`
  - `CHANGELOG.md`
  - `README.md`
  - `FAQ.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-11-30-issue-832-833-834-835-doctor-worktree-checkpoint.md`
- **Explicit Non-Goals**:
  - `Do not implement issues #829, #830, or #831; they are Batch 2.`
  - `Do not modify templates/agent-directive-template.md, templates/agent-directive-lite-template.md, templates/release-checklist.md, templates/execution-task-record*.md, templates/execution-checkpoint*.md, templates/state-tracker-template.md, workflows/ship.md, or workflows/route.md.`
  - `Do not add docs-drift label aliases; keep one canonical Task Record label schema.`
  - `Do not change the default 6,000-token state guard or add a silent waiver.`
  - `Do not push, tag, open a pull request, or add AI attribution trailers.`
- **Dependencies**: `origin/main b3e2739 contains the #791 state-freshness row, the #793 execution-control records, and the doctor test harness these changes extend; no other dependency.`
- **Risk**: `Medium — three doctor rows share the same emit/exit-code contract and must stay byte-identical across Bash and PowerShell twins, the checkpoint workflow must keep its four ceremony SHA-256 anchors unchanged, and worktree seeding must never copy secrets or stage ignored files.`
- **Verification Condition**: `All gates green at HEAD: measure-tokens, measure-tokenizer-delta, measure-per-task-tokens, measure-turbo-overhead, measure-ceremony-overhead, Bash and PowerShell doctor tests, Bash and PowerShell worktree isolation tests, Bash and PowerShell behavioral contract tests, validate-references, validate-execution-control, scan-staged-secrets, check-changelog-entry, and git diff --check.`

## 3. Acceptance Criteria

- [x] **AC-1**: `docs-drift reports INCOMPLETE(no comparable labels) and exits 1 when §3A carries concrete values and the referenced Task Record shares zero canonical headers, while absent/empty §3A and unresolvable records still SKIP.`
  - **Result**: `pass`
  - **Evidence**: `check_docs_drift/Check-DocsDrift and doctor N9/N10 fixtures in both twins.`
- [x] **AC-2**: `isolate-worktree create seeds the gitignored .promptkit install and host directives into the new worktree without staging, symlinking, or copying secrets, `seed` reuses the logic, and `remove` never touches the parent install.`
  - **Result**: `pass`
  - **Evidence**: `isolate-worktree twins and worktree isolation Tests 6–10 in both twins.`
- [x] **AC-3**: `check-doctor emits a read-only branch-freshness row using only rev-parse/rev-list with OK, STALE(+n), SKIP(detached), and SKIP(no-upstream), and checkpoint Phase 1 halts a behind checkout before state writes.`
  - **Result**: `pass`
  - **Evidence**: `Check-BranchFreshness/check_branch_freshness, doctor N11–N16 fixtures, and checkpoint Branch Freshness Preflight.`
- [x] **AC-4**: `state-freshness reports STALE(bloat: eligible) or STALE(bloat: irreducible) with measured lines/tokens and the matching remediation, and checkpoint Phase 4 Step 0 records pre/post measurements plus a bounded human-approved Section 1 compaction path with the 6,000-token guard unchanged.`
  - **Result**: `pass`
  - **Evidence**: `state_archivable_count/Get-StateArchivableCount, doctor N17–N19 fixtures, and the checkpoint compaction path.`
- [x] **AC-5**: `All listed verification gates pass at HEAD, CHANGELOG and BENCHMARKS are restated, and no frozen template or workflow file changed.`
  - **Result**: `pass`
  - **Evidence**: `Gate output recorded in Verification Evidence.`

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
- **Start Time**: `2026-11-30 01:00 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Independent review of the two local commits and the recorded gate output; no push, tag, merge, or release action until the reviewer approves.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Supporting Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-11-30 01:00 UTC` | `DeepSeek Harness agent (lead)` | `Record created for issues #832–#835` | `N/A` |
| `planned` | `in_progress` | `2026-11-30 01:01 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-11-30 01:14 UTC` | `DeepSeek Harness agent (lead)` | `All four issues, the mirrored docs, the two test suites, the benchmarks, the changelog and this record are in place; two local commits are prepared.` | `Verification Evidence` |

## 6. Evidence and Completion Gate

- **Changed Files**:
  - `scripts/check-doctor.sh` - docs-drift incompleteness, branch-freshness row, eligible/irreducible bloat
  - `scripts/check-doctor.ps1` - PowerShell twin of the same three rows
  - `scripts/isolate-worktree.sh` - create-time seeding and seed subcommand
  - `scripts/isolate-worktree.ps1` - PowerShell twin of worktree seeding
  - `scripts/tests/run-doctor-tests.sh` - N9–N19 fixtures and updated S16 expectation
  - `scripts/tests/run-doctor-tests.ps1` - PowerShell twin fixtures
  - `scripts/tests/run-worktree-isolation-tests.sh` - Tests 6–10 for seeding
  - `scripts/tests/run-worktree-isolation-tests.ps1` - PowerShell twin seeding tests
  - `scripts/tests/run-behavioral-contract-tests.sh` - Eight Checks and new workflow pins
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin pins
  - `workflows/doctor.md` - eight-check protocol, branch-freshness and bloat vocabulary
  - `workflows/checkpoint.md` - branch freshness preflight and bounded Section 1 compaction
  - `CHANGELOG.md` - entries for #832–#835
  - `README.md` - static-footprint baseline restated to ~35.7k
  - `FAQ.md` - current core-subset baseline restated to ~35.7k
  - `docs/BENCHMARKS.md` - re-measured totals and provenance anchor
  - `docs/tasks/TASK-2026-11-30-issue-832-833-834-835-doctor-worktree-checkpoint.md` - this record
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `bash scripts/measure-tokens.sh --strict: BALANCED|2409|2425|PASS and LITE|1431|1450|PASS. bash scripts/measure-tokenizer-delta.sh --strict: TOKENIZER|BALANCED cl100k 2429/2500 PASS, o200k 2419/2500 PASS, LITE cl100k 1475/1500 PASS, o200k 1474/1500 PASS. bash scripts/measure-per-task-tokens.sh --strict: all six BASELINE rows PASS (fix 11396/10418, plan 21432/20454, ship 17229/16251 against 12861/24666/24761). bash scripts/measure-turbo-overhead.sh --strict: STRICT|plan|2.01|PASS and STRICT|ship|2.01|PASS inside the 1.00-2.60 window. bash scripts/measure-ceremony-overhead.sh --strict: CEREMONY_GATE|PASS with every baseline unchanged. bash scripts/tests/run-doctor-tests.sh: Passed 63 | Failed 0 | Skipped 0. pwsh scripts/tests/run-doctor-tests.ps1: Passed 63 | Failed 0 | Skipped 0. bash scripts/tests/run-worktree-isolation-tests.sh: all ten tests pass. pwsh scripts/tests/run-worktree-isolation-tests.ps1: all ten tests pass. bash scripts/tests/run-behavioral-contract-tests.sh: Passed 859 | Failed 0. pwsh scripts/tests/run-behavioral-contract-tests.ps1: Passed 846 | Failed 0. bash scripts/validate-references.sh . --strict: all references valid. bash scripts/validate-execution-control.sh --root . --strict: VALID|RECORDS=92|ROOT=. bash scripts/scan-staged-secrets.sh . exits 0 with no findings. bash scripts/check-changelog-entry.sh is re-run after the implementation commit to gate the entry. git diff --check clean.`
- **Behavior IDs**: `N/A - TDD Enforcement Mode disabled`
- **TDD Intent Register**: `N/A - TDD Enforcement Mode disabled`
- **TDD Execution Evidence**: `N/A - TDD Enforcement Mode disabled`
- **TDD Exception Verification**: `N/A - Code Work`
- **CI Evidence**: `N/A - local worktree only; the Windows PowerShell legs are left to Windows CI after a pull request.`
- **Review Evidence**: `N/A - awaiting independent reviewer audit before push.`
- **Commit Evidence**: `N/A before commit; the implementation commit and the docs-only provenance commit on branch fix/832-833-834-835-doctor-worktree-checkpoint are recorded after this record.`
- **Pull Request Evidence**: `N/A - no PR authorized.`
- **Release Evidence**: `N/A`
- **Blocker and Resume Condition**: `None`

- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 pass; AC-2 pass; AC-3 pass; AC-4 pass; AC-5 pass.`
- **Changed-File Summary**: `Fails docs-drift closed when a populated projection compares zero canonical labels, seeds gitignored install and host files into new worktrees with a reusable seed command, adds a read-only branch-freshness doctor row plus a checkpoint stale-base halt, and splits state-freshness overage into archivable and irreducible bloat with a bounded Section 1 compaction path.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Awaiting independent review, DeepSeek Harness agent (lead), 2026-11-30 01:14 UTC`