# Senior Code Quality Gate Protocol

## Purpose
Define the non-negotiable definition-of-done (DoD) and engineering quality bar for all code written, reviewed, or mentored within PromptKit OS. This protocol acts as a pre-flight checklist before any code is committed, submitted for PR, or marked complete.

---

## The 8 Pillars of Senior Code Quality

```
┌─────────────────────────────────────────────────────────────┐
│                  SENIOR CODE QUALITY GATE                   │
├──────────────┬──────────────┬──────────────┬────────────────┤
│ 1. Type      │ 2. Testing   │ 3. Security  │ 4. Performance │
│    Safety    │    Pyramid   │    Hygiene   │    & Latency   │
├──────────────┼──────────────┼──────────────┼────────────────┤
│ 5. Clean     │ 6. Accessi-  │ 7. Resilience│ 8. Observabi-  │
│    Arch & DX │    bility    │    & Errors  │    lity & Logs │
└──────────────┴──────────────┴──────────────┴────────────────┘
```

---

## Pre-Commit Verification Checklist

### 1. Type Safety & Contract Integrity
- [ ] Zero `any` or loose casting without explicit type guards (`isType`) or Zod/Valibot schema validation.
- [ ] Discriminated unions used for polymorphic states (e.g., `Idle | Loading | Success<T> | Error<E>`).
- [ ] API responses and external inputs validated at boundary layers using runtime schemas.
- [ ] Immutable data structures favored (`readonly`, `as const`, immutable update patterns).

### 2. Testing Pyramid & Test Quality
- [ ] **Observable Red-to-Green Execution (When TDD Enabled)**: For new features and bug fixes where TDD is enabled in the Task Record, test failure (RED) with the expected assertion error was observed before writing production code.
- [ ] **Unit Tests**: Pure business logic, utilities, state reducers, and domain algorithms tested in isolation with 100% path coverage for edge cases (null, empty, boundary numbers, unexpected types).
- [ ] **Integration Tests**: Database queries, API handlers, service boundaries tested with realistic fixtures or testcontainers.
- [ ] **E2E / Component Tests**: Critical user flows and interaction states verified with tools like Playwright or React Testing Library (testing behavior, not implementation details).
- [ ] Tests are deterministic (no flaky time/race dependencies) and cleanly isolated.

### 3. Security Hygiene & Defense-in-Depth
- [ ] **Injection Prevention**: Parameterized queries / ORM bindings used; zero raw SQL or unescaped HTML string interpolation.
- [ ] **Authentication & Authorization**: Explicit RBAC / ABAC checks on every server endpoint / mutation.
- [ ] **Local Harness Preflight**: Run the kit's `scripts/check-harness-security.sh` (or `.ps1 -Root`) against the project as described in `docs/HARNESS-PREFLIGHT.md`. Review redacted advisory findings; incomplete/fixed-scope results do not certify security or replace staged-secret checks.
- [ ] **Secrets & Sensitive Data**: Zero hardcoded API keys, tokens, or PII; environment variables validated at startup. Never ask the user to paste real secrets into chat.
- [ ] **Environment Template Hygiene (`.env.example`)**: Any feature requiring new environment variables must update or generate `.env.example` with sanitized placeholder keys, directing the human to populate their local untracked `.env`.
- [ ] **Input Sanitization & Rate Limiting**: All public endpoints bounded by rate limiters and payload size limits.
- [ ] **Zero Data Loss & Safe Migrations**: Database schema modifications follow the Expand-Contract pattern (no single-step destructive drops or truncates); all delete queries are strictly bounded.

### 4. Performance & Efficiency
- [ ] **Frontend**: Zero unnecessary re-renders; proper memoization (`useMemo`, `useCallback`, atomic selectors); images optimized (modern formats, responsive sizes); Core Web Vitals (LCP, INP, CLS) respected.
- [ ] **Backend**: N+1 query problems eliminated via eager loading or dataloaders; database queries indexed; expensive operations cached (Redis/Memory) with explicit TTLs.
- [ ] **Bundle & Memory**: Tree-shaking verified; event listeners, intervals, and WebSocket subscriptions cleaned up on teardown.

### 5. Clean Architecture & Maintainability
- [ ] **Separation of Concerns**: UI components are presentation-focused; business logic resides in hooks/services/domain entities; data fetching resides in query hooks or repository adapters.
- [ ] **DRY vs. WET**: Duplication abstracted only when domain semantics match; premature abstractions avoided.
- [ ] **Self-Documenting Code**: Clear, intent-revealing naming for variables and functions. Comments explain *why*, not *what*.

### 6. Accessibility (a11y) & UX Standards
- [ ] Semantic HTML tags used (`<main>`, `<nav>`, `<article>`, `<button>`, `<dialog>`).
- [ ] Full keyboard navigability (focus states visible via `focus-visible`, tab traps avoided, escape keys handled).
- [ ] ARIA attributes applied accurately according to WAI-ARIA 1.2 patterns (Radix/Aria primitives preferred).
- [ ] Color contrast meets WCAG 2.2 Level AA (minimum 4.5:1 for normal text).
- [ ] **Applicability-Based State Contract**: Interactive elements explicitly implement all states applicable to their role — `default`, `hover`, `:focus-visible`, `:active` for pointer-interactive controls, plus `disabled` when disableable and `loading`/`error`/`success` for async/stateful controls.
- [ ] **Honest Copy & Data Integrity**: Zero hallucinated marketing claims, fake customer counts ("Join 100,000+ engineers"), synthetic logos, or generic AI buzzwords in user-facing UI.
- [ ] **Unified Icon Family**: Icons drawn from a single cohesive family (Iconify catalog, Lucide/Tabler/Heroicons); `simple-icons` used strictly for brand logos; no mismatched weights.

For browser-rendered UI changes, also follow
`protocols/rendered-ui-evidence.md` before claiming the UI work complete.
Static checks and source review do not satisfy rendered UI verification.


### 7. Resilience & Error Handling
- [ ] Errors handled gracefully with informative user feedback, not silent failures or cryptic crashes.
- [ ] Network requests and async tasks protected by timeout abort controllers and retry policies with jittered backoff.
- [ ] Error boundaries in place to catch runtime UI failures without crashing the entire app.

### 8. Observability & Telemetry
- [ ] Structured logging used (contextual JSON logs with correlation IDs, not raw `console.log`).
- [ ] Clean instrumentation: All temporary debug probes (`[DEBUG-xxxx]`) verified removed (`git grep "DEBUG-"`).
- [ ] Metrics or audit events dispatched for critical business actions (e.g., checkout, role change, data export).

---

## Human Decision & Question Comprehensibility Contract

Gates govern *when* the agent must halt for a human. This contract governs *how* the question is presented and *what happens when the owner cannot evaluate it*. A gate the human cannot evaluate is a rubber stamp; a random answer recorded as a decision is worse than an assumption.

### Decision Card (halt points)

Every human decision halt (blocker callouts, L-level gates, escalation points) renders the canonical human callout per `protocols/telemetry-cards.md` (format authority) — a single `> [!IMPORTANT]` titled `### 🛑ACTION REQUIRED — DECISION NEEDED — <slug> (irreversible: yes/no)` as a parameterized instance of the canonical IMPORTANT halt, containing this Decision Card body (this protocol remains authority for when-to-halt and Type A-D routing):

```
> [!IMPORTANT]
> ### 🛑ACTION REQUIRED — DECISION NEEDED — <slug> (irreversible: yes/no)
> CONTEXT: <one line — why this decision exists>
> OPTIONS:
>   A) <plain-language option> — consequence: <speed/cost/risk>, reversible: <yes/no, ~time-to-revert>
>   B) ...
> RECOMMENDATION: <letter> — <one-sentence why>
> DEFAULT (Type A/B only): Reply "you decide" to execute <letter>; rationale recorded in the Task Record. Omit on Type C/D — human decision required, no delegation.
> 👉 Reply: Type 'A', 'B', or 'you decide' (or invoke native picker tool)
```

- **Recommendation mandatory** — never present unfenced options. Option A / 1 must be marked `(Recommended)`.
- **"You decide" default conditional** — declared only on Type A/B cards as a recorded delegated decision owned by the agent with rationale logged; strictly forbidden on Type C/D cards.
- **Reply hint mandatory** — conclude with `👉 Reply: Type '...'` so the human is never left guessing valid input strings. When multiple next steps exist, invoke native interactive selection tools (e.g. `ask_question`) as your final tool call.

### Decision routing (presentation follows decision type)

- **Type A — discoverable right answer exists** (regex choice, equivalence check): resolve from available authoritative evidence, decide and report; ask only for unavailable/uncertain evidence or human-owned decisions.
- **Type B — taste among acceptable options** (library, naming, approach): 2–3 options + mandatory recommendation; human picks or delegates.
- **Type C — consequences the human owns** (cost, data loss, security exposure, irreversible): human decides; card required.
- **Type D — accountability** (ship, publish, license, privacy): always human; card required regardless of technical content.

### Decision Budget (caps Type B volume per session)

Even well-framed questions exhaust evaluative capacity — fifteen perfect cards are still fifteen interruptions. Per session (or milestone), interactive **Type B** decision cards and clarification questions are capped:

- **Budget default: 3** (provisional — calibrate against real sessions; configurable in the Task Record, same conditional-control shape as TDD Enforcement Mode). The agent states the remaining budget when asking.
- **Types C and D are never capped** — cost, data loss, security exposure, and accountability decisions always reach the human regardless of budget state. The budget limits fatigue-driven delegation mistakes, not human authority.
- **Overflow behavior**: when the budget is exhausted, further Type B questions are not asked interactively; they convert to owned Assumption Records with the recommended default under the existing Missing Inputs mechanics. Delegated items join the session-end delegation summary (`pk:checkpoint` Phase 2 signal 6) for batch review instead of interrupt review.

---

## Action Authority Model

Single source for which actions an agent may take alone and which require explicit human authorization. Workflows reference this table instead of restating their own rules.

| Action | Agent may execute alone | Requires explicit human authorization |
| :--- | :---: | :---: |
| Read repository, edit local files, run verification | ✓ | |
| Write Task Record / STATE evidence | ✓ | |
| Local commit (with confirmation) | ✓ (confirmed) | |
| Push branch | | ✓ human — see run-authorization exception |
| Create (draft) PR | | ✓ human — see run-authorization exception |
| Merge, tag, publish, deploy, rollback | | ✓ human, no exception; the human executes the merge, and an agent never merges |
| Execute production migration (Expand/Contract DDL/DML against prod) | | ✓ human, no exception |
| Create/retarget remote issue or work item | | ✓ human, no exception |
| Mutate remote repo config, labels, or project boards | | ✓ human, no exception |
| Run a production probe that creates or changes persisted data or triggers external effects | | ✓ human, explicit authorization and bounded synthetic-safe probe |

---

- **Invocation vs authorization**: starting a workflow does not authorize its actions. Classification lives in `scripts/workflow-invocation-classes.txt`; invocation semantics (explicit human invocation, quoted/negated/explanation-only exclusions, host-gate deferral, and record-bound confirmation) live in `workflows/route.md`. A bare `yes`, number, or picker selection cannot independently start a new user-only workflow or expand authorization; it may resolve only an explicitly pending, specific confirmation inside an already invoked workflow where that action's existing gate permits that reply (`workflows/route.md` **Invocation Boundary**).
- **No implicit remote authority**: no workflow may grant push/PR/merge/deploy/rollback, production-migration, remote issue/repo-configuration, or side-effecting production-probe authority by implication, default, or convenience. Silence is denial; listing a tool or recording a tracker preference grants no remote-write authorization.
- **Run-authorization exception (only)**: an explicitly invoked, literal `pk:auto --until pr` or `pk:auto --full` command (human-issued where host policy permits) carries standing authorization for its local commits, branch push, and draft-PR creation **within that run only** — bounded by its declared terminal boundary, circuit breakers, deny-list, and invocation snapshot. A default review-bounded `pk:auto` invocation, an external harness continuation loop, or a Task Record/validator result is not a `pk:auto` standing-authorization invocation and has no such authority. Without a direct human-declared run boundary or applicable human-approved Batch Authorization, it halts at each milestone before committing. Merge is always human-executed; no `pk:auto` run or separate authorization permits an agent to merge. Tag, publish, deploy, rollback, production migration execution, remote issue creation, remote repo-config/label/board mutation, and side-effecting production probes are never included and always require a separate explicit human action.
- **Authorization provenance**: every external-harness run authorized past `review` records the verbatim human instruction, source, boundary, and frozen task/milestone scope in the first `docs/STATE.md` checkpoint, with a stable ID copied into the Task Record for resolution after STATE compaction. Each new Commit Evidence Entry cites that ID and its authorization source. Approved Batch Mode also cites a human-approved record with explicit permitted actions and milestone scope; it cannot widen a narrower declared boundary. Validation checks local evidence shape and resolution only; it does not authenticate authorship, grant authority, or prove scope compliance. Human review must verify those facts. Historical evidence is grandfathered; newly added commit evidence is not.
- **Contract cutover**: begin requiring authorization checkpoint fields on new Task Records and new Commit Evidence Entries with release `v1.12.0`. CI passes the pull-request base SHA or push-before SHA as the comparison baseline. Unchanged historical entries remain accepted; added entries are checked even inside a legacy Task Record.

---

## Evidence and Agent Shell Safety
- **Quantitative evidence**: For material quantitative comparisons, see "Quantitative Evidence Interpretation" in `workflows/research.md`; routine test counts/exact checks/incidental numbers need no full workflow read.
- **Safeguards**: Use `workflows/reflect.md` Step 4 for recurring corrections/material first-time incidents.
- **Temporary directories (agent shell commands)**: Use a dedicated uniquely created working directory with an independent ownership variable—never `TMP`, `TEMP`, or `TMPDIR` as the work-directory variable. Scope environment overrides to child processes; validate the exact created target before cleanup; refuse to delete empty, shared-root, uncertain, redirected, or unexpected targets, leave them intact, and report them. Repository tests cannot enforce arbitrary external agent commands.

## Protocol Execution in Pair-Programming
Before completing any coding task or finishing a PromptKit OS session:
1a. Pull optional diagnostics evidence (read-only, when `./PROMPTKIT.md` Section 5a enables LSP): capture `tsc --noEmit --pretty false` / `biome check --json` / `eslint --format json` locations for the review report. Never auto-fix; record `not measured` when unavailable.
1b. Run mandatory static verification (blocking): `tsc --noEmit`, `eslint`, `biome check`, or commands in `./PROMPTKIT.md`. The task is not done until these pass.
2. Run test suites (`npm test`, `pytest`, `cargo test`, or commands in `./PROMPTKIT.md`).
3. Verify all scenario acceptance criteria (`AC-*`) are completely met with concrete test evidence.
4. Audit against the 8 pillars checklist above.
5. **Bounded Oracle Verification (Machine-Verified Quality Gate)**:
   - You **MUST NOT** emit a green telemetry card (`> 🟢 Quality Gate: passed`) unless an applicable verification command (tests, build, typecheck, or artifact-appropriate validator per the project quality contract) physically executed and returned `exit code 0` in this active turn. Passing this gate proves technical verification; full task completion additionally requires satisfying all acceptance criteria (`AC-*`) and human intent.
   - **Oracle Test Integrity Guard**: You are strictly forbidden from modifying, disabling, commenting out, or deleting pre-existing tests, or authoring vacuous/tautological assertions (e.g. `expect(true).toBe(true)`), to bypass failures or manufacture a green `exit code 0`. If a test suite legitimately requires updating due to an approved requirement change or contract migration, the modification must be explicitly documented with rationale in the task evidence and commit description.
   - **Bounded Repair Rule**: If the verification command fails (`exit code != 0`), you are allowed a maximum of **2 automated self-repair attempts**.
    - If the 3rd consecutive verification attempt fails, you MUST halt execution, print the failure output, and emit the canonical Blocked callout per `protocols/telemetry-cards.md` (`> [!WARNING]` titled `### 🚫BLOCKED:` with waiting-on-human input details) to prevent infinite token-burning loops.
    - **Premise reassessment (conditional)**: Repeated verification failures sharing an assumption → reassess before final permitted repair: distinguish observations from inference, consider a plausible alternative, and seek disconfirming evidence through existing observations or a narrowly authorized check within the remaining budget; never a disguised repair/verification. Contradicted → change strategy; insufficient evidence → state uncertainty, same budget. Hypothesis changes never reset counts.
   - **Aggregate Round Budget (whole-task bound, composes with the Bounded Repair Rule)**: The Bounded Repair Rule caps *consecutive* failures on one verification command; this rule caps *total* review and remediation work across the whole task, so findings that recur after a green verification cannot open a fresh unbounded cycle. It is a sibling rule: it never replaces, relaxes, or lengthens the 2-repair / 3rd-consecutive-failure halt.
     - **A round is one full review → remediate → re-verify cycle over the whole task** — not one tool call, not one repair attempt, not one subtask. The round is counted when its re-verification completes, green or red; work that never re-verifies is recorded as outstanding, not as a round.
     - **Budget default: 6 rounds per task** — a configured default, not a hard ceiling. A human may set a lower or higher limit in the Task Record, using their actual time and quota constraints when those are provided. Only a human may change or reset the limit; a passing verification may clear the *consecutive*-failure counter but never resets the total.
     - **Durable counters**: the running total, the configured limit, observed tool work and elapsed time where the host exposes them, current progress, and the stop/resume condition live in the existing control records (Task Record counters and the `docs/STATE.md` checkpoint). Per `protocols/context-sync.md`, compaction, session handoff, and bug detours restore the recorded total rather than silently replenishing it. Read-only review work consumes budget the same as edit-and-verify work.
     - **Consolidate before fixing**: collect the independent findings of one round, fix them together, then rerun only the verification and review lanes whose inputs changed or whose concerns remain unresolved. Reused evidence keeps its original revision and coverage binding and is labeled historical; reused or prior-round evidence is never presented as a current-turn green result.
     - **On exhaustion**: checkpoint the outstanding findings and the evidence already gathered, emit the canonical Blocked callout per `protocols/telemetry-cards.md` naming the required human action (raise the limit, narrow scope, or re-scope the task), and stop implementation. Exhaustion cannot weaken a test, skip a mandatory gate, or convert incomplete work into done.
     - **Diagnostics honesty**: repeated-work counters and tool/network/model latency are separate diagnostics. Record timings and counters only when observed; report unavailable token, quota, or timing data as `not measured`. No speed improvement may be claimed without comparable recorded measurements, and unresolved provider latency is never attributed to kit policy.
     - **Host enforceability**: the host cannot mechanically count rounds or force a stop — the same limitation recorded as `Host Timer Capability`. This rule is protocol discipline plus durable evidence. Where a higher-priority host or plugin policy prevents honoring the configured limit, surface that conflict and the remaining work instead of silently ignoring the policy or promising enforcement.
   - **Structured Verification Evidence Contract (`evidence:verification`)**:
     Task Records and automated harnesses (CI, pre-commit, Sureflow, OmO) emit machine-verifiable proof:
     ```evidence:verification
     status: PASS
     exit_code: 0
     checks_passed: <N>
     checks_failed: 0
     suite: <command>
     diff_digest: <sha256>
     timestamp: <iso8601>
     ```
     `status: PASS` and `exit_code: 0` are mandatory to complete work; `diff_digest` records verified tree SHA-256. Legacy freeform text remains supported for backward compatibility.
6. When ready to stage and commit, ask the human to explicitly invoke `workflows/commit.md` (`pk:commit`, user-only) to ensure atomic single-concern staging, Conventional Commit formatting, and secret leak prevention. Never start `pk:commit` from inference; a bare reply resolves only the pending commit confirmation offered by an already invoked `pk:commit` run.
7. Ask the human to explicitly invoke `workflows/pr.md` (`pk:pr`, user-only), which compiles the verified AC checklist for human review and merge. Before creating it, require `git status -s` clean for this task, `git fetch origin` plus a rebase check against base, and `Quality Gate: measured this turn`. In the ordinary flow, do not auto-push; an explicitly invoked literal `pk:auto --until pr` / `--full` run may push only its branch and create draft PRs within that run's boundary. A human alone executes a merge.
8. **Milestone Git Boundary & Working Tree Verification**: A **milestone boundary** is the turn after a `pk:plan`/`pk:tasks` milestone or a Task Record closes. At milestone conclusion, verify working tree status with `git status`: all changes produced **by the current task** must be cleanly committed via a human-invoked `pk:commit` (user-only; literal `pk:auto --until pr` / `--full` run excepted) and synchronized to `docs/STATE.md` before beginning the next milestone. A sign-off closes only the milestone it records: it never authorizes inventing the next milestone's requirements or writing its code without a spec stating functional requirements and a Task Record authorizing that milestone — halt with the gap named instead. Files that were already untracked/dirty **before the task started** (including fresh `init.sh` scaffold output) are a documented exception: surface them to the developer and recommend human-invoked `pk:commit` or ignores — do not stall the session on dirt you did not create. **Git-availability precondition**: these Git-dependent checks apply only inside a Git repository; detect availability with `git rev-parse --is-inside-work-tree` (a linked worktree's `.git` file and nested repositories both count as inside). Outside a repository (e.g. experimental fixtures, extracted archives), record the working-tree state by directory inspection and skip Git operations — a non-repository is not an error and must not stall the milestone.
