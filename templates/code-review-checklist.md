# Senior Developer Pull Request Review Checklist

Stack-conditional pass aid for **Spec Fidelity** and **Standards & Code Quality**. Prioritize `PROMPTKIT.md` and active `docs/stacks/` playbooks first; mark any *(if ...)* item or section `N/A - <reason>` when the change does not touch that stack or runtime surface.

---

## 1. Spec Fidelity & Scope Control
- [ ] **Requirements Complete**: Implements all functional requirements and acceptance criteria from the spec or issue.
- [ ] **No Scope Creep**: Changes stay directly relevant without speculative hooks, unrequested refactors, or unrelated edits.
- [ ] **Contract Integrity** *(if APIs, CLI flags, schemas, or events change)*: Routes, payloads, flags, and schemas match specs.
- [ ] **Edge Cases Handled**: Empty states, boundary inputs, timeouts, and error/unauthorized paths fail gracefully.

## 2. Accidental Data Loss Prevention (Zero-Destruction Gate)
*(Mark persistence items `N/A - no database or storage mutations` when untouched.)*
- [ ] **No Irreversible Schema Drops**: Migrations avoid unguarded `DROP TABLE`, `DROP COLUMN`, or `TRUNCATE`.
- [ ] **Expand-Contract Pattern** *(if live/compatibility-sensitive data exists; one-shot/pre-deploy changes may skip with rationale)*: Column/table renames use multi-phase backward-compatible rollout.
- [ ] **Bounded Deletions**: SQL `DELETE`, ORM, or bulk store deletes carry strict filter conditions.
- [ ] **Safe Storage Operations**: Destructive file or bucket mutations require soft-delete, confirmation, or backup guards.

## 3. Architectural & Domain Design
- [ ] **Single Responsibility**: Each module, class, function, or component holds a cohesive responsibility.
- [ ] **Layered Separation**: Domain logic is separated from transport/UI presentation and persistence adapters.
- [ ] **Domain Boundaries & YAGNI**: Entities/boundaries stay encapsulated without leaking state or unrequested abstractions.

## 4. Code Smell Signals (Martin Fowler Investigation Heuristics)
*(Signals only — investigate whether the smell causes concrete maintenance, readability, coupling, or correctness harm before recommending a refactor; never demand refactoring for stylistic symmetry alone.)*
- [ ] **Clarity & Naming**: Identifiers reveal domain intent (`Mysterious Name`) without risking misuse.
- [ ] **Duplication & Coupling**: Repeated logic (`Duplicated Code`, `Repeated Switches`) or cross-module reach (`Feature Envy`, `Message Chains`) is flagged only when it risks bug drift or brittle coupling.
- [ ] **Cohesion & Boundaries**: Scatter (`Shotgun Surgery`), mixed reasons to change (`Divergent Change`), or repeating parameters (`Data Clumps`) are flagged when harming maintainability.
- [ ] **Abstraction & Type Risk**: Unused hooks (`Speculative Generality`), pass-through wrappers (`Middle Man`), broken inheritance (`Refused Bequest`), or raw primitives (`Primitive Obsession`) are flagged when introducing real defect risk.

## 5. Type Safety & Schema Contracts
- [ ] **Type / Boundary Safety** *(if typed language applies)*: Types are sound without unsafe casts, `any`, or unguarded escapes.
- [ ] **Runtime Validation** *(if untrusted external inputs exist)*: External inputs (API params, webhooks, CLI/env, client storage) validate via the project's native mechanism (e.g., Zod/Valibot, Pydantic, typed decoders).
- [ ] **Polymorphic State & Mutations** *(if multi-variant/shared state exists)*: Multi-state flows use tagged unions/enums and explicit, predictable updates.

## 6. Concurrency, Async & Error Resilience
- [ ] **Race & Cancellation Safety** *(if async/concurrent flows exist)*: Concurrent requests, timers, and triggers guard against races/stale results (e.g., `AbortController` in JS/TS, `context.Context` in Go, cancellation tokens/locks).
- [ ] **Resource Cleanup** *(if long-lived handles exist)*: Intervals, listeners, file handles, streams, and sockets tear down reliably.
- [ ] **Graceful Degradation**: External dependency failures surface actionable errors rather than silent failure or crashes.
- [ ] **Transaction Atomicity** *(if multi-write persistence exists)*: Dependent writes run in atomic transactions or compensating boundaries.

## 7. Security Hygiene & Defense-in-Depth (OWASP)
- [ ] **AuthN & AuthZ** *(if endpoints/privileged actions exist)*: Protected paths enforce session/permission checks; public/service endpoints declare their intended access contract.
- [ ] **Injection Prevention**: DB queries are parameterized and process/shell calls avoid raw command or SQL interpolation.
- [ ] **Output Sanitization** *(if rendering HTML, Markdown, or templates)*: Untrusted content is escaped/sanitized against XSS/injection.
- [ ] **Secrets & PII Hygiene**: Credentials, tokens, and PII are excluded from client payloads, fixtures, and logs.

## 8. Performance & Resource Efficiency
- [ ] **DB & Query Indexing** *(if DB queries exist)*: Foreign keys (when not auto-indexed by the engine) and filtered columns are indexed; N+1 queries are eliminated.
- [ ] **Frontend Rendering & Bundles** *(if UI/client bundles exist)*: Expensive work is bounded/memoized, unnecessary re-renders avoided, and heavy client dependencies/assets optimized.
- [ ] **Hot-Path Complexity** *(if loops/I/O paths exist)*: Unbounded reads, excess allocations, and quadratic scans are avoided on large inputs.

## 9. Accessibility (a11y) & UX Integrity
*(Applies to user-facing UI, HTML, or native interactive views; otherwise mark section `N/A - no UI surface`.)*
- [ ] **Semantic Markup / Native Controls**: Uses semantic HTML (`<button>`, `<nav>`, `<main>`, `<dialog>`) or native platform accessibility primitives.
- [ ] **Keyboard & Focus**: All actions work via keyboard with visible focus indicators (`:focus-visible`) and WCAG 2.2 AA contrast.
- [ ] **Screen Reader Support**: Icon-only controls, inputs, and status updates expose accurate accessible names and roles.

## 10. Testing & Observability
- [ ] **Correct Seams & Coverage**: Tests exercise real call-site behavior (no mocking out the core defect) across edge cases and error paths.
- [ ] **Behavioral Assertions**: Tests verify observable outcomes rather than private implementation details.
- [ ] **Clean Instrumentation**: Temporary debug logs (`[DEBUG-xxxx]`) are removed and new logging carries structured context.
