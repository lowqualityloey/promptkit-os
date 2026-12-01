# Task Record: Batch B — Stack-aware rules, execution budgets, and review/commit ordering

<a id="TASK-2026-11-30-stack-aware-budgets-and-ordering"></a>

## 1. Identity and Authority

- **Record Type**: `Task Record`
- **Task ID**: `TASK-2026-11-30-stack-aware-budgets-and-ordering`
- **Ceremony Level**: `Level 2 (Controlled)`
- **PromptKit Adaptation Profile**: `none`
- **Work Type**: `Code Work`
- **Specification**: `N/A - no formal specification preceded implementation; the Batch B session request and the acceptance criteria below governed the work. This is a recorded deviation from the Level 2 ceremony for a documentation-and-contract-test batch, flagged during independent review.`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `Worktree dsh-e968eac2-a147 (branch fix/stack-aware-budgets-and-ordering) for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, and release actions require explicit human confirmation. The 2026-11-30 plan approval confirms push and PR #845; merge, tag, and release remain unauthorized.`
- **Created**: `2026-11-30 06:50 UTC`

## 2. Objective and Boundaries

- **Objective**: `Make workflow guidance engine-authoritative and flow-specific instead of accidentally universal: scope PostgreSQL/Supabase database rules to projects that run PostgreSQL, make real-engine integration testing follow the production database, mark execution timeouts and tool-call caps as defaults that only recorded human authorization can raise, describe tiered verification and review/commit ordering without changing the router, allow flow-specific SameSite cookies and scoped idempotency storage, and narrow the API error envelope to applicable 4xx/5xx responses.`
- **In Scope**:
  - `workflows/data.md`
  - `workflows/test.md`
  - `workflows/auto.md`
  - `workflows/debug.md`
  - `workflows/fix.md`
  - `workflows/refactor.md`
  - `workflows/auth.md`
  - `workflows/api.md`
  - `workflows/route.md`
  - `protocols/context-sync.md`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/measure-turbo-overhead.ps1`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.md`
- **Explicit Non-Goals**:
  - `Do not modify templates/, workflows/checkpoint.md, workflows/ship.md, workflows/doctor.md, workflows/plan.md, workflows/review.md, or package/. The route.md and protocols/ exclusions were lifted only for scope change SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-1; scripts/measure-turbo-overhead.ps1 is admitted only for scope change SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-2.`
  - `Do not change the router's five SHA-256 ceremony anchors or the 3-strike circuit breaker and 6-round aggregate budget in workflows/auto.md.`
  - `Do not weaken the 30-second test timeout or the ≤15 tool-call cap; they become overridable defaults, not universal ceilings, and any override stays recorded.`
  - `Do not claim SameSite alone is complete CSRF defense, and do not require idempotency keys for safe or naturally idempotent mutations.`
  - `Do not tag, release, merge without explicit human authorization, or add AI attribution trailers. The 2026-11-30 plan approval lifts the push and pull-request prohibition only; merge remains a human action with a merge commit.`
- **Dependencies**: `origin/main 149e41a contains the Batch A workflow lifecycle safety gates and the existing benchmark anchors that these edits re-measure; no other dependency.`
- **Risk**: `Medium — workflows/debug.md and workflows/route.md are the edited members of the core-six Lite subset and workflows/fix.md affects the pk:fix per-task payload, so the full-set, core-six, pk:fix, and turbo figures must be restated in docs/BENCHMARKS.md while directives and ceremony baselines remain unchanged.`
- **Verification Condition**: `All gates green at HEAD: measure-tokens, measure-tokenizer-delta, measure-per-task-tokens, measure-turbo-overhead, measure-ceremony-overhead (Bash and PowerShell), Bash and PowerShell behavioral contract tests, validate-references, validate-execution-control, scan-staged-secrets, check-changelog-entry, and git diff --check.`

## 3. Acceptance Criteria

- [x] **AC-1**: `workflows/data.md and workflows/test.md make the production database engine authoritative: PostgreSQL/Supabase FK indexing, RLS, locking, and JSONB guidance is explicitly conditional; MySQL and SQLite projects get engine-native alternatives; integration testing requires a real instance of the project's actual production engine and never substitutes in-memory SQLite for PostgreSQL or MySQL. `workflows/route.md` and `protocols/context-sync.md` present tenant isolation as engine-native rather than as universal Row-Level Security.`
  - **Result**: `pass`
  - **Evidence**: `workflows/data.md engine-authority paragraph, PostgreSQL/Supabase-scoped sections 2, 3, and 6, MySQL/SQLite alternatives, and updated anti-patterns and completion criteria; workflows/test.md Mandatory Production-Engine Database item, Mocking the Database anti-pattern, and completion criterion; workflows/route.md routing-table and auto-route wording; protocols/context-sync.md `pk:data` usage line and locked-invariant example.`
- [x] **AC-2**: `workflows/auto.md keeps the hard timeouts, ≤15 tool-call default, 3-strike breaker, and 6-round aggregate budget while stating that the time and tool-call bounds are defaults overridable per lane by PROMPTKIT.md, verify/, or the Task Record only with recorded human authorization; workflows/debug.md describes tiered verification that starts with the targeted regression and affected lane and escalates to the full suite by risk or L2/L3 blast radius.`
  - **Result**: `pass`
  - **Evidence**: `workflows/auto.md Hard Rail 5 and Default 6 rounds; workflows/debug.md Phase 6 Verify Loop Resolution (Tiered).`
- [x] **AC-3**: `workflows/fix.md and workflows/refactor.md clarify pre-commit versus post-commit review without editing workflows/route.md: L2/L3 controlled changes follow pk:review then pk:commit, already-committed branch or PR review is distinct, L1 fixes may receive an optional post-commit re-audit, and Mikado intermediate commits are authorized execution checkpoints rather than a substitute for working-tree or final-branch review.`
  - **Result**: `pass`
  - **Evidence**: `workflows/fix.md Step 7 ordering bullets and workflows/refactor.md Stage 2 item 3; workflows/route.md and its five ceremony anchors untouched.`
- [x] **AC-4**: `workflows/auth.md keeps SameSite=Lax as the standard example while stating that OAuth/OIDC POST callbacks and cross-site POST federation may require SameSite=None; Secure plus independent CSRF, state, and nonce checks; workflows/api.md narrows the error envelope to applicable 4xx/5xx responses, excludes 3xx and 304, scopes idempotency keys to harmful retry-risk mutations, and generalizes storage to the project's atomic persistence store with a bounded TTL.`
  - **Result**: `pass`
  - **Evidence**: `workflows/auth.md cookie and Step 3 guidance; workflows/api.md Section 2, Section 4, Step 4, and the Missing Mutation Idempotency anti-pattern.`
- [x] **AC-5**: `Scenario AZ pins every rule above in mirrored Bash and PowerShell suites, including the negative assertions for All non-2xx responses, Raw JSONB Dumping, and hardcoded idempotency storage; CHANGELOG.md carries an Unreleased entry; docs/BENCHMARKS.md is re-measured; all listed gates pass at HEAD; no file outside the recorded scope is modified, with the route.md and protocols/ exclusions lifted only under SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-1 and the PowerShell turbo parity fix admitted only under SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-2; both suites also gate the §7 Turbo Balanced cells.`
  - **Result**: `pass`
  - **Evidence**: `Scenario AZ in both behavioral contract suites; the §7 Turbo Balanced-cell gates and the router/context-sync assertions in both suites; approved scope changes SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-1 and SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-2; CHANGELOG.md Unreleased Changed entry; docs/BENCHMARKS.md re-measured totals; Verification Evidence below.`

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

- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-11-30 06:50 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `None — PR #845 is open for human review and CI; merge with a merge commit only, then confirm CI on main.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Supporting Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-11-30 06:50 UTC` | `DeepSeek Harness agent (lead)` | `Record created for the Batch B stack-aware rules, budgets, and ordering work` | `N/A` |
| `planned` | `in_progress` | `2026-11-30 06:51 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-11-30 06:55 UTC` | `DeepSeek Harness agent (lead)` | `All eight workflow edits, the mirrored Scenario AZ assertions, the changelog, the benchmark restatement, and this record are in place; two local commits are prepared.` | `Verification Evidence` |
| `awaiting_review` | `completed` | `2026-11-30 16:18 UTC` | `lowqualityloey (human owner)` | `Human owner approved the push/PR plan and signed off the reviewed commits at 16:18 UTC; PR #845 and CI follow.` | `Pull Request Evidence; CI Evidence` |

## 6. Evidence and Completion Gate

- **Changed Files**:
  - `workflows/data.md` - engine-authoritative database guidance, MySQL/SQLite alternatives, real-engine testing
  - `workflows/test.md` - mandatory production-engine integration database
  - `workflows/auto.md` - overridable execution-budget defaults
  - `workflows/debug.md` - tiered verification escalation
  - `workflows/fix.md` - pre-commit and post-commit review ordering
  - `workflows/refactor.md` - Mikado checkpoint review boundary
  - `workflows/auth.md` - flow-specific SameSite policy
  - `workflows/api.md` - scoped error envelope and idempotency storage
  - `workflows/route.md` - engine-native tenant isolation in the routing table and auto-route list
  - `protocols/context-sync.md` - RLS scoped to engines that support it
  - `scripts/tests/run-behavioral-contract-tests.sh` - Scenario AZ assertions and the §7 Turbo Balanced-cell gate
  - `scripts/tests/run-behavioral-contract-tests.ps1` - PowerShell twin of Scenario AZ and the §7 gate
  - `scripts/measure-turbo-overhead.ps1` - floors the PowerShell token count to match the Bash generator
  - `CHANGELOG.md` - Unreleased Batch B entry
  - `docs/BENCHMARKS.md` - re-measured full set, core-six, pk:fix, and turbo figures
  - `docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.md` - this record
  - `docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.scope-1.md` - approved scope change record for the router, context-sync, and §7 gate
  - `docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.scope-2.md` - approved scope change record for the PowerShell turbo parity fix
- **Scope Change Records**: `docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.scope-1.md (approved 2026-11-30); docs/tasks/TASK-2026-11-30-stack-aware-budgets-and-ordering.scope-2.md (approved 2026-11-30)`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `measure-tokens --strict: BALANCED|2409|2425|PASS; LITE|1431|1450|PASS. measure-tokenizer-delta --strict: Balanced cl100k 2429 / o200k 2419, Lite cl100k 1475 / o200k 1474, all PASS. measure-per-task-tokens --strict: full set 128,027 tok, core-six 36,032 tok, pk:fix 11,557 Balanced / 10,579 Lite, all six BASELINE rows PASS. measure-turbo-overhead --strict: Bash STRICT|plan|2.01|PASS and STRICT|ship|2.01|PASS; PowerShell 2.01166480029862 and 2.01371290658768, both PASS. measure-ceremony-overhead --strict (Bash and PowerShell): CEREMONY_GATE|PASS, L2 998, L3 13,847, SETUP 1,000, all anchors OK. Behavioral contract tests: Bash Passed 1034 | Failed 0; PowerShell 7.7.0 (`pwsh`, WSL) Passed 1021 | Failed 0; Scenario AZ pins 62 assertions in each suite, and both suites also gate the §7 Turbo Balanced cells plus the benchmark banner and diagram totals against the live measurement. validate-references: all 572 Markdown files valid. validate-execution-control: VALID|RECORDS=98|ROOT=. scan-staged-secrets: exit 0, no findings. check-changelog-entry: PASS. git diff --check: clean.`
- **Behavior IDs**: `N/A - TDD Enforcement Mode disabled`
- **TDD Intent Register**: `N/A - TDD Enforcement Mode disabled`
- **TDD Execution Evidence**: `N/A - TDD Enforcement Mode disabled`
- **TDD Exception Verification**: `N/A - Code Work`
- **CI Evidence**: `PR #845 (https://github.com/lowqualityloey/promptkit-os/pull/845) passed all 12 Linux and Windows checks at f646b5d, e5bd135, and 0387d78; the PR checks remain authoritative. Local CI-equivalent suites are green: Bash 1034/0, PowerShell 1021/0, release-record fixtures and grandfather wrapper, benchmark task cards, references strict, execution-control strict against origin/main, bash -n sweep, and a full PowerShell parse sweep. Windows CI uses pwsh 7 on windows-latest, not Windows PowerShell 5.1.`
- **Review Evidence**: `Independent review completed on fix/stack-aware-budgets-and-ordering across four remediation passes (70803fc, 9c02117, a455e46, faea5a8) and the final audit follow-up (c193f0d). The implementation was committed before that review, which does not meet this record's own Level 2 pre-commit ordering; recorded as a process deviation, not a gate pass. Residual follow-up closed under approved scope change SCOPE-2026-11-30-TASK-2026-11-30-stack-aware-budgets-and-ordering-1: the router and context-sync now scope RLS to engines that support it, and the §7 Turbo Balanced cells are gated in both suites. Remaining engine-neutral phrasing outside this request's named files: `protocols/setup.md`, `templates/agent-directive-template.md` (token-gated), and `docs/ARCHITECTURE.md`. The human owner (lowqualityloey) signed off on the reviewed commits and the approved push/PR plan on 2026-11-30 16:18 UTC.`
- **Commit Evidence**: `Implementation d4016f0; review remediation 70803fc, 9c02117, a455e46, faea5a8, c193f0d; docs-only commits 58c4ab3, ed24115, 01b48ff, 5e74bc1, 450bac9, 8ad0982, a4e4304; completion f646b5d; evidence reconciliation e5bd135; chronology correction 0387d78; final record: this commit. Push and PR are authorized by the 2026-11-30 plan approval; merge, tag, and release remain unauthorized.`
- **Pull Request Evidence**: `https://github.com/lowqualityloey/promptkit-os/pull/845 — CI checks on this branch are authoritative; merge requires a merge commit, never squash or rebase.`
- **Release Evidence**: `N/A`
- **Blocker and Resume Condition**: `None`

- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 pass; AC-2 pass; AC-3 pass; AC-4 pass; AC-5 pass.`
- **Changed-File Summary**: `Scopes database guidance and integration testing to the project's actual production engine, turns execution caps into recorded human-authorized overrides with tiered verification, distinguishes pre-commit from post-commit and Mikado review boundaries without changing the router, makes cookie SameSite flow-specific, narrows the API error envelope and idempotency storage scope, extends the engine scoping to the router and context-sync, gates the §7 Turbo Balanced cells, and aligns the PowerShell turbo token floor with the Bash generator.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `Complete — human owner lowqualityloey signed off on the reviewed commits and the approved push/PR plan at 2026-11-30 16:18 UTC; the record was finalized at 2026-11-30 17:32 UTC after the 0387d78 CI run passed all 12 checks. PR #845 is open; merge with a merge commit and confirm CI on main.`
