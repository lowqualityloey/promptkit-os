# Performance Profiling & Latency Protocol

## Fast Shorthand
Trigger anytime with: `pk:perf` (or `/pk-perf`, `pk:latency`)

> [!NOTE]
> **Alias retirement**: `pk:profile` was historically listed here as an alias. It is now owned exclusively by the runtime profile switcher (`workflows/profile.md`). Use `pk:latency` or `pk:perf` for profiling.

## Mission
Eliminate silent performance regressions (sluggish API responses, slow database queries, memory leaks, event loop lag, React render thrashing, bundle size bloat, and Core Web Vitals degradation) using empirical profiling, hypothesis testing, and verifiable before-and-after delta audits.

Unlike functional bugs handled in `pk:debug`, performance regressions rarely throw red exceptions or stack traces. They degrade latency, user experience, and cloud infrastructure costs silently.

---

## The Non-Negotiable Performance Law
> **No baseline metric, no optimization code.**
> Never refactor code, add database indexes, wrap components in `useMemo`, or alter caching layers based on intuition or guesswork. You must capture an empirical baseline before modifying a single line of production code.

---

## Preconditions
1. Developer reports sluggish behavior, high latency, memory consumption, or bundle bloat, OR a performance regression was detected in automated testing.
2. The target endpoint, database query, background worker, or frontend component is identifiable.
3. Benchmarking or profiling tooling is available (`autocannon`, `k6`, `EXPLAIN ANALYZE`, Lighthouse, Chrome DevTools, or Node.js profilers).
4. Profiling is Level 1; resulting schema, index, or auth changes are Level 2 (Controlled) and require a canonical Task Record at `docs/tasks/<task-id>.md` before implementation (see `workflows/route.md`). Benchmarks run against local or staging targets only — never production URLs.

---

> [!NOTE]
> **Stack Neutrality**: This workflow defines the stack-neutral method — baseline → localize → optimize → verify delta — and the baseline-first law. Select profiling and benchmarking tooling appropriate to the detected project stack (e.g. Rust: `cargo bench` / `criterion` / flamegraph; Go: `pprof` / benchmarks; Python: `py-spy` / `cProfile`; CLI: benchmark harnesses; databases: `EXPLAIN ANALYZE`-style query plans). The web/Node/Postgres tooling in the phases below (Lighthouse, Core Web Vitals, `autocannon`, React profiling) is illustrative for web-stack projects, not a universal requirement.

## 4-Phase Profiling Protocol

### Phase 1: Baseline Quantification
Before analyzing code, establish a repeatable benchmark loop under controlled conditions:

1. **Define the Target Metric & SLA**:
   - What exact metric is degraded? (e.g., p95 API response time, database query execution time, client JavaScript bundle size, RSS memory growth, or Core Web Vitals INP).
   - What is the acceptable target budget? (e.g., p95 `< 150ms` under 100 concurrent requests).

2. **Execute Controlled Baseline Benchmark**:
   - Treat raw profiler output as sensitive. Redirect stdout and stderr to a private, access-restricted file outside the repository; do not display or paste raw output into shared terminals, chat, tool logs, or CI logs. Redact before displaying, sharing, or saving an excerpt, then remove the raw capture (`rm -f -- "$capture_file"`, as `templates/perf-audit-template.md` spells out). On POSIX, create a private capture with `capture_file=$(mktemp "${TMPDIR:-/tmp}/promptkit-perf.XXXXXX")` (which creates an owner-only file); if `TMPDIR` is set, confirm that directory is outside the repository.
   - Run a minimal, reproducible benchmark command with output redirected to that capture:
     ```bash
     capture_file=$(mktemp "${TMPDIR:-/tmp}/promptkit-perf.XXXXXX")   # owner-only 0600, outside the repo
     trap 'rm -f -- "$capture_file"' EXIT INT TERM                # cleanup even on error or early exit
     # API endpoint benchmark:
     autocannon -c 50 -d 20s http://localhost:3000/api/v1/workspaces >"$capture_file" 2>&1

     # Bundle size analysis:
     pnpm build --analyze >"$capture_file" 2>&1
     ```
     `trap` removes the capture on normal exit, error, or interrupt; `mktemp` creates it owner-only, so the redaction rule below is the only remaining exposure. On Windows/PowerShell, create a private directory and restrict its ACL before writing: `$dir = Join-Path $env:TEMP "promptkit-perf-$(New-Guid)"; New-Item -ItemType Directory $dir | Out-Null; icacls $dir /inheritance:r /grant:r "$($env:USERNAME):(OI)(CI)F" | Out-Null; $capture = Join-Path $dir 'capture.log'`. Remove it with `Remove-Item -Recurse -Force $dir` when done, and never write the capture into the repository or a shared/world-readable temp path.
     For a database plan, run this query through the database client with stdout and stderr redirected to `"$capture_file"`:
     ```sql
     EXPLAIN (ANALYZE, BUFFERS, TIMING, COSTS) SELECT ...;
     ```
   - **`EXPLAIN ANALYZE` executes the statement.** It runs the query and discards the rows, so an unguarded `EXPLAIN ANALYZE` on `INSERT`, `UPDATE`, `DELETE`, or any side-effecting function performs the write. Never do it against production or unverified data. Either wrap the statement in a transaction you roll back afterwards (on a non-production target):
     ```sql
     BEGIN;
     EXPLAIN (ANALYZE, BUFFERS) UPDATE ...;
     ROLLBACK;
     ```
     or use plain `EXPLAIN`, which returns the plan without executing the statement. Read-only `SELECT` statements are the only form safe to analyze directly.
   - Record exact initial values: p50, p95, p99 latency, throughput (req/s), memory RSS, or bundle bytes.

---

### Phase 2: Multi-Layer Bottleneck Localization
Isolate the exact layer responsible for the degradation. Do not assume where the bottleneck lies:

1. **Database & Storage Layer**:
   - Run `EXPLAIN (ANALYZE, BUFFERS)` on a read-only statement, or on the rollback-wrapped form above when the statement mutates:
     - Check for `Seq Scan` on large tables (missing composite or covering indexes).
     - Check `Buffers: shared hit vs read` (excessive disk I/O indicates un-indexed filters or un-cached working sets).
     - Check for N+1 query patterns: multiple roundtrips inside loops instead of batch fetching or joins.
     - Check connection pool exhaustion and transaction lock hold times.

2. **Backend Runtime & Network Layer**:
   - Check Node.js event-loop lag and synchronous CPU blocking:
     - Heavy JSON parsing or stringification of oversized payloads.
     - Synchronous cryptographic or regex operations on the main thread.
   - Check sequential asynchronous execution:
     - Sequential `await` calls that can be batched with `Promise.allSettled`.
   - Check caching effectiveness:
     - Missing Cache-Control headers, Redis key misses, or stale-while-revalidate opportunities.

3. **Frontend & Core Web Vitals Layer**:
   - **Interaction to Next Paint (INP $\le 200\text{ms}$)**:
     - Isolate main-thread blocking long tasks ($>50\text{ms}$) triggered by clicks, keyboard inputs, or taps.
     - Yield to the browser main thread during heavy computation using `await scheduler.yield()` or task chunking.
     - Wrap non-urgent client state updates in React `startTransition` to unblock immediate keystroke and click feedback.
     - Eliminate synchronous layout thrashing (interleaved DOM reads like `offsetHeight`/`getBoundingClientRect` with DOM writes).
   - **Largest Contentful Paint (LCP $\le 2.5\text{s}$)**:
     - Priority-hint critical hero elements: `<img fetchpriority="high" ... />` or `<link rel="preload" as="image" ... />`.
     - Eliminate render-blocking synchronous external CSS, webfonts, or script tags in `<head>`.
     - Verify server response time (TTFB $\le 800\text{ms}$) and leverage edge rendering / streaming HTML.
   - **Cumulative Layout Shift (CLS $\le 0.1$)**:
     - Mandate explicit `width` and `height` or CSS `aspect-ratio` on all images, videos, iframes, and canvas embeds.
     - Reserve dimensional skeleton placeholders for dynamically loaded client components and third-party widgets.
     - Enforce `font-display: swap` paired with fallback font metrics (`size-adjust`) to stop FOUT layout shift.
   - **Client Script & Bundle Budgets**:
     - Budget critical-path initial JavaScript payload to $\le 150\text{kB}$ gzipped.
     - Code-split routes, heavy modals, and charts dynamically via `next/dynamic` or `React.lazy`.
     - Audit third-party script overhead; defer analytics, tag managers, and widgets via `next/script` (`strategy="lazyOnload"`).
   - **Render Churn & Hydration**:
     - Prevent unstable object/function references in top-level context providers triggering subtree re-renders.
     - Minimize client-side hydration mismatches and oversized initial React Server Component (RSC) payload serialization.

---

### Phase 3: Targeted Optimization & Invariant Preservation
Apply the single highest-leverage optimization identified in Phase 2:

1. **Enforce Surgical Interventions**:
   - Implement the minimal code change that directly resolves the identified bottleneck.
   - Examples of high-leverage fixes:
     - Adding a targeted composite index with `CONCURRENTLY` (Expand-Contract safe).
     - Converting an offset-based pagination query to cursor-based keyset pagination.
     - Splitting a monolithic client bundle using dynamic `React.lazy` imports.
     - Replacing an N+1 ORM query loop with a batched dataloader.

2. **Preserve Domain & Security Invariants**:
   - **Tenant Isolation**: Never weaken Row-Level Security (RLS) or WHERE clauses to make a query faster.
   - **Data Integrity**: Never downgrade database transaction isolation levels without explicit concurrency audit.
   - **Code Maintainability**: Reject hyper-optimized micro-tweaks that make code unreadable for fractional millisecond gains.

---

### Phase 4: Empirical Delta Verification & Budget Locking
Prove that the optimization succeeded and lock in the result against future regressions:

1. **Re-Run the Identical Benchmark**:
   - Execute the exact same command used in Phase 1 under matching system load.
   - Calculate the percentage delta for all target metrics:
     $$\Delta\% = \frac{\text{Post} - \text{Pre}}{\text{Pre}} \times 100$$

2. **Verify Against SLA Budget**:
   - Did the change achieve the target performance budget?
   - Did any secondary metric regress? (e.g., did memory usage spike after adding an in-memory cache?).

3. **Compile Audit Report**:
   - Scaffold an audit report in `docs/perf/` using `<kit>/templates/perf-audit-template.md`:
     - Path: `docs/perf/<feature-name>-perf-audit.md`
   - Include the Before vs After delta table, sanitized `EXPLAIN ANALYZE` or flamegraph summaries, and regression prevention rules.
   - Before displaying, sharing, or saving evidence, redact credentials, personal or customer identifiers, internal hostnames/IPs, and sensitive schema names. Preserve query-plan structure and relevant measurements, but never copy raw profiling output verbatim into tracked reports.

4. **Lock Regression Guards**:
   - Add automated performance tests or bundle budgets to CI so future commits cannot reintroduce the latency regression.

---

## Diagnostic Triage Questions

When performance issues arise, answer these 3 diagnostic questions:

1. **What layer is dominating elapsed time?**
   - If time is spent waiting on I/O: Inspect database queries and network roundtrips first (`EXPLAIN ANALYZE`, connection pool limits).
   - If time is spent consuming 100% CPU: Inspect event-loop blocking, JSON serialization, or infinite render loops.

2. **Is the degradation constant, or does it degrade with scale ($O(N)$ / $O(N^2)$)?**
   - Constant overhead: Missing cache headers, uncompressed payloads, or excessive client script tags.
   - Scale-dependent degradation: N+1 query loops, missing indexes on foreign keys, or un-virtualized large lists.

3. **Does the fix preserve correctness and security?**
   - Ensure faster code produces the identical output and respects all authorization barriers.

---

## Completion Criteria
- Baseline metric was empirically captured before any code modification.
- Root bottleneck was isolated to a specific database query, runtime operation, or render lifecycle.
- Targeted optimization was applied without violating domain invariants or security boundaries.
- Re-run benchmark proves measurable latency reduction, memory stabilization, or bundle size reduction.
- Performance audit report is documented in `docs/perf/` using `templates/perf-audit-template.md`.
- Close the turn with the Dual-Compatible Telemetry Status Card ([`protocols/telemetry-cards.md`](../protocols/telemetry-cards.md)) when enabled (`status-cards: off` suppresses it; halts still fire).
