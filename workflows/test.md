# Test Workflow (Testing Strategy, Seam Allocation & Flake Prevention)

## Fast Shorthand
Trigger anytime with: `pk:test`

## Mission
Guide the developer through designing a comprehensive, cost-effective testing strategy before or during feature development.

Move away from brittle mocks and slow, flaky test suites toward disciplined seam allocation, real-database integration testing, modular test data factories, and deterministic contract verification.

---

## Preconditions
- Developer is planning test coverage for a new feature, refactor, or critical subsystem.
- Target storage directory: `./docs/tests/` in the host project.
- Access to `<kit>/templates/test-plan-template.md`.
- Recipe: see `docs/recipes/test-isolation.md` for hermetic network mocking, fake timers, and transactional test isolation.

---

## Core Testing Strategy Pillars

### 1. The Modern Testing Pyramid and Seam Allocation
Allocate test effort where it provides the highest confidence per execution millisecond:

```
         ▲
        / \        E2E Tests (Playwright)
       /   \       Top 5-10 critical user flows; real browser.
      /─────\
     /       \     Integration Tests (Vitest / Jest + Real DB)
    /         \    API routes, DB queries, tenant-isolation checks, external mocks.
   /───────────\
  /             \  Unit Tests (Vitest / Jest / Pytest)
 /               \ Pure domain logic, state reducers, transforms (<1ms).
─────────────────
```

1. **Unit Tests (Fast, In-Memory, High Density)**:
   - Target: Pure functions, financial/tax math, state reducers, validation parsers, and string algorithms.
   - Constraint: Zero network, filesystem, or database I/O. Must execute in sub-milliseconds.
2. **Integration Tests (The Highest Leverage Seam)**:
   - Target: API route handlers, repository queries, service boundaries, and tenant-isolation checks (RLS on engines that support it).
   - **Mandatory Production-Engine Database**: Run integration tests against a real instance of the project's actual production database engine (via Docker, Testcontainers, or Supabase Local CLI for a Supabase or PostgreSQL project). A PostgreSQL project must test against real PostgreSQL and a MySQL project against real MySQL; never substitute in-memory SQLite, because it changes row-lock behavior, JSON handling, index behavior, and RLS availability. A SQLite project may test against real SQLite only when SQLite is genuinely its production engine.
3. **End-to-End Tests (Lean, High Value)**:
   - Target: The top 5 to 10 golden user journeys (for example: Registration $\rightarrow$ Team Invite $\rightarrow$ Checkout).
   - Constraint: Do not write E2E tests for minor edge cases or input validations; test those in unit or integration suites.

---

### 2. Mocking Boundaries: "Don't Mock What You Own"
Mocking the wrong boundaries creates tests that pass in CI while crashing in production.

- **What You Must NOT Mock**:
  - Do not mock your database, ORM (Prisma, Drizzle), or internal repository classes. If you mock the ORM, your test asserts only that your mock returns what you told it to return, not that your SQL is valid.
- **What You MUST Mock**:
  - External third-party APIs and paid networks outside your process boundary: Stripe, Twilio, SendGrid, AWS S3, OpenAI.
- **How to Mock Externals**:
  - Use **Mock Service Worker (MSW)** at the network level, or encapsulate third-party clients behind typed adapter interfaces and inject in-memory fake adapters during tests.

---

### 3. Test Data Strategy: Modular Factories over Shared Seeds
Shared global seed files (`seed.sql`) create invisible dependencies across tests: editing a user record in seed data to satisfy Test A silently breaks Test B.

1. **Modular Test Data Factories**:
   - Define small factory functions that return valid entities with sensible defaults, allowing individual tests to override only what is load-bearing:
     ```typescript
     // test/factories/user.factory.ts
     export function buildUser(overrides: Partial<User> = {}): User {
       const id = crypto.randomUUID();
       return {
         id,
         email: `user-${id.slice(0, 8)}@example.com`,
         name: 'Test User',
         role: 'MEMBER',
         createdAt: new Date(),
         ...overrides,
       };
     }
     ```
2. **Deterministic Test Isolation**:
   - Ensure every test runs in isolation:
     - **Option A (Tenant Isolation)**: Generate a unique `workspaceId` per test suite so concurrent tests never collide on the same rows.
     - **Option B (Transaction Rollback)**: Wrap each test in a database transaction that rolls back at completion.
   - For network mocking (MSW), deterministic clocks, and hermetic DB rollback patterns, see `docs/recipes/test-isolation.md`.

---

### 4. Contract Testing
Prevent frontend and backend drift:
- Share TypeScript validation schemas (Zod) between frontend API client hooks and backend route handlers.
- Write automated schema tests verifying that mock server fixtures parse cleanly against client-side response schemas.

---

### 5. Flake Prevention and Determinism
- **Never Use Arbitrary Timeouts**:
  - Replace `await sleep(1000)` with deterministic condition waiting:
    ```typescript
    // BAD
    await new Promise(r => setTimeout(r, 2000));
    expect(button).toBeEnabled();

    // GOOD
    await expect(button).toBeEnabled({ timeout: 3000 });
    ```
- **Freeze Time for Time-Sensitive Tests**:
  - When testing expiration, TTLs, or billing cycles, use fake timers (`vi.useFakeTimers()`) and advance time deterministically (`vi.advanceTimersByTime(86400000)`).
- **Seed Randomness**:
  - If generating randomized fuzz inputs, log the seed so failed runs can be reproduced deterministically.

---

### 6. Monorepo Seam Allocation & Filtered Execution
In multi-package monorepos (Turborepo, pnpm workspaces, Nx), running full test suites at the root for every code change destroys developer iteration speed and overwhelms context windows:

1. **Scoped Package Execution (`--filter`)**:
   - Always run tests targeted to the impacted package:
     - **Turborepo**: `turbo run test --filter=@repo/package...` (runs the package and its internal dependencies)
     - **pnpm workspaces**: `pnpm --filter @repo/package test`
     - **Nx**: `nx test <project-name>`
2. **Shared Package vs Application Boundary**:
   - When modifying a shared library (`packages/db`, `packages/ui`):
     - First, run the shared package's own isolated unit/integration tests.
     - Second, run downstream consumer tests to detect contract regressions:
       - Turborepo: `turbo run test --filter=...@repo/db` (tests `@repo/db` and all packages that depend on it).
       - pnpm: `pnpm --filter ...@repo/db test`.
3. **Zero Leaked Environment Variables Across Workspaces**:
   - Never assume `.env` in `apps/web` is available inside `packages/db`. Each package must source its own test environment configuration explicitly.

---

## TDD Intent and Task Record Boundary

`pk:test` owns test strategy and the TDD intent register inside `docs/tests/<test-plan>.md`. It does not activate TDD, set execution state, or replace the Local Task Record. Specify intent rows during planning and persist them when generating the plan artifact in Step 7 (create the file if absent). The test plan may propose or reference `TDD Enforcement Mode: disabled | enabled`; the canonical Task Record owns the actual mode, and an absent Task Record field defaults to `disabled`.

The test plan is a supporting intent view. It records the expected behavior and Red evidence before implementation, while the Local Task Record records Red, Green, and Refactor execution results and controls readiness or completion.

### Enabled Code Work Intent Contract

For each enabled Code Work behavior, record all of the following before the intent becomes `ready`:

- `BEHAVIOR-<task-slug>-<nnn>` stable behavior identity;
- `TDD-INTENT-<task-slug>-<nnn>` intent identity;
- the linked canonical Local Task Record;
- the observable test and expected failing assertion;
- the exact runnable Red command; and
- intent state `proposed | ready | superseded`.

The same Behavior ID must be used by the Task Record's `TDD-EXEC-<task-slug>-<behavior-seq>` evidence through Red, Green, and Refactor. Green and Refactor rerun the same Red command and retain the expected behavior without silently changing the acceptance condition.

### Disabled Code Work and Exception Verification

- **Disabled Code Work:** Record `N/A - TDD Enforcement Mode disabled` for the complete intent register and the Task Record's TDD execution evidence. Keep normal dependency-ordered milestones, acceptance criteria, test strategy, review, and verification; disabled Code Work is not an exception path.
- **Documentation, Configuration, or Research Work:** Do not create TDD intent rows. Record `N/A - <reason>` and link an explicit exception verification task with acceptance, evidence, review, and verification.
- **Ambiguous Work:** Follow the Code Work path until Work Type and TDD mode are clarified. Do not grant an automatic TDD exception.

A disagreement between the test plan, Planning Record, and Task Record blocks readiness until reconciled. After reconciliation, the Task Record value controls. `pk:test` preserves the existing test-pyramid, seam, framework, runner, factory, and flake-prevention ownership.

---

## Workflow Steps

### Step 1: Analyze Feature Risk and Surface Area
1. Identify the core user journey, critical business invariants, and external integrations.
2. Determine where defects would cause data loss, financial impact, or security breach.

### Step 2: Map Test Seams
1. Allocate scenarios across the pyramid:
   - What belongs in Unit? (pure algorithms, validation schemas)
   - What belongs in Integration? (database queries, tenant-isolation policies, multi-step services)
   - What belongs in E2E? (happy path browser flow)

### Step 3: Specify the RED Assertion (Planning Stops at RED)
> 🛑 **TDD Enforcement (When Enabled)**: Never write implementation code against a hypothetical test failure — and never write production source code inside `pk:test` at all.
1. **Write the Minimal Failing Test**: Construct a concise test asserting the desired public behavior or reproducing the defect. Test files only; production source files are untouched.
2. **Execute and Observe RED**: Run the test suite before any implementation exists. Confirm:
   - The test fails with the expected assertion error (not a compilation error or missing import).
   - The failure confirms the defect or missing functionality exists.
3. **Hand Off GREEN**: Record the RED evidence in the intent row and stop. GREEN implementation and refactor belong to the owning workflow (`pk:fix` for defects, feature implementation otherwise) — `pk:test` plans the test, it does not write the fix.

### Step 4: Define External Mock Boundaries
1. Identify all third-party dependencies (Stripe, email, S3).
2. Specify MSW handlers or typed fake adapters for each external dependency.

### Step 5: Specify Test Data Factories
1. List required entities and build factory helper signatures.
2. Define boundary fixtures (empty sets, maximum payload sizes, expired tokens).

### Step 6: Establish CI Execution and Coverage Targets
1. Define test execution commands and parallelization strategy.
2. When a suite reads host environment variables or calendar dates, record an optional isolated variant: strip only the variables this project owns (`env -u PROJECT_ENV_VAR ...` in Bash; `Remove-Item Env:PROJECT_ENV_VAR -ErrorAction SilentlyContinue` in PowerShell) and set `TZ=UTC`. Document the variant beside the normal command; never hardcode another repository's variable names in PromptKit core scripts.
3. Establish coverage thresholds for core domain business logic.

### Step 7: Generate Test Plan Artifact
1. Use `templates/test-plan-template.md`.
2. Save specification to `./docs/tests/YYYY-MM-DD-test-<feature-name>.md`.

---

## Anti-Patterns to Avoid

| Anti-Pattern | Consequence | Remedy |
| :--- | :--- | :--- |
| **Post-Hoc Tests (Code First)** | Tests mirror the bugs and assumptions of the implementation, producing false-positive passes. | When TDD mode is enabled in the Task Record, write tests first and observe them fail (`RED`) before implementing code; when disabled, preserve normal test strategy and post-implementation verification without RED-first sequencing. |
| **Mocking the Database** | Tests pass while queries fail on syntax, nullability, or foreign keys in production. | Run integration tests against a real instance of the project's actual production engine (PostgreSQL, MySQL, or SQLite as applicable) via Docker or Testcontainers. |
| **Monolithic Shared Seeds** | Modifying seed data to fix one test breaks dozens of unrelated tests. | Use modular factory functions (`buildUser()`) with per-test overrides. |
| **E2E Over-Testing** | 45-minute CI runs, frequent flaky timeouts, and developer frustration. | Restrict E2E tests to the top 5-10 golden user flows; test edge cases in integration suites. |
| **Arbitrary Sleep Delays** | Slow test execution and intermittent timing flakes under CI load. | Use polling assertions (`waitFor`, `expect(locator).toBeVisible()`). |
| **Testing Implementation Details** | Tests break on internal refactorings even when public behavior is unchanged. | Assert on public outputs, returned responses, and database state. |

---

## Completion Criteria
- Comprehensive test plan generated in `./docs/tests/`.
- **Goal, Principle & Outcome Separation (conditional)**: When verification supports a material goal, active principle, or research claim, record the existing evidence source, method, revision, and limitations in the test plan or Task Record; keep functional acceptance verification separate from later goal outcome observations, and do not treat a passing test as customer-demand or goal-achievement evidence. A pending external outcome may remain pending only when it is outside approved acceptance criteria; if outcome measurement is explicitly required by acceptance criteria, do not silently waive it.
- Scenarios allocated across Unit, Integration, and E2E seams.
- Real production-engine database harness configured for integration tests when the project has a database; record `N/A - no database` otherwise.
- External mock boundaries and test data factories documented.
- **Observable Red-to-Green**: Test failure confirmed and documented prior to writing production code for Code Work under an enabled TDD Enforcement Mode (the canonical Task Record owns the mode; an absent field defaults to `disabled` — record `N/A - TDD Enforcement Mode disabled` otherwise, per Disabled Code Work).
- **Project Database Isolation**: Test harnesses use project-scoped database containers (e.g. `./docker-compose.yml`) and never attach to foreign project instances.
- **Dual-Compatible Telemetry Status Card**: Conclude with a 3-line telemetry status card (`> 📊 **Milestone**: ... \n> 🎯 **Active**: ... \n> 🟢 **Quality Gate**: ...`). Add a `> [!TIP]` recommending implementation of the red-to-green test suite only when no higher-priority `[!IMPORTANT]` or `[!WARNING]` halt is active. Every human callout block must include an explicit action hint (`👉 Reply: Type '...'` or `👉 Action: Press Enter to accept Option 1 ...`). When multiple next steps exist, invoke native interactive selection tools (e.g. `ask_question`) as your final tool call with Option 1 `(Recommended)` so the developer can navigate with arrow keys and confirm with `Enter`. If PROMPTKIT.md declares `status-cards: off`, skip the decorative card; halts still fire. Bounded to closed-set operational choices: for open intent questions (MVP scope, architecture direction, auth or deployment needs), ask in the context window instead — see the Picker routing rule in `workflows/plan.md`.
