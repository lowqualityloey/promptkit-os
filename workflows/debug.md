# Debug Workflow (Hypothesis-Driven Root Cause Analysis & Empirical Feedback Loops)

## Fast Shorthand
Trigger anytime with: `pk:debug`

## Mission
Guide the developer through **Scientific, Hypothesis-Driven Debugging**, empirical feedback loop engineering, and systematic Root Cause Analysis (RCA). 

Eliminate trial-and-error changes ("shotgun debugging") and premature theorizing ("reading code to guess"). Enforce a strict discipline: build a fast, red-capable feedback loop first, minimize the reproduction to its load-bearing core, generate falsifiable hypotheses, instrument cleanly with tagged probes, isolate root causes via the 5 Whys, and lock in regression tests at the correct architectural seam.

---

## Mandatory Pre-Flight Safeguards

### 1. Secret Redaction Policy
Always redact credentials, tokens, passwords, auth headers, and PII before displaying commands, outputs, or error logs:
- Replace sensitive values with `<REDACTED>`.
- Use environment variables rather than inlined credentials (see `docs/recipes/env-validation.md` for fail-fast boot validation and client vs server isolation).
- In network traces (HAR / curl dumps), quote only the specific headers carrying the diagnostic signal.

### 2. Accidental Data Loss Prevention (STOP AND VERIFY)
> [!CAUTION]
> **STOP AND VERIFY**: Never execute commands that cause irreversible data loss without explicit user consent.
>
> When debugging requires environment resets, cache purges, database rollbacks, or disk cleanups:
> 1. **Halt execution**: Do NOT run destructive commands silently.
> 2. **Identify high-risk actions**:
>    - SQL: `DROP TABLE`, `DROP DATABASE`, `TRUNCATE`, or `DELETE` without strict WHERE clauses.
>    - Filesystem: `rm -rf`, deleting build caches containing uncommitted work, or wiping local storage volumes.
>    - Git: `git reset --hard`, `git clean -fdx`, or force pushing (`git push --force`).
>    - Cloud: deleting buckets, secrets, or cloud resources.
> 3. **Request explicit user confirmation**: Detail the exact command, why it is needed, and the impact of the reset. Proceed only upon clear affirmative approval.

---

## The Scientific Debugging Lifecycle

```
┌──────────────────────────────────────────────────────────────────┐
│                   SCIENTIFIC DEBUGGING LIFECYCLE                 │
├──────────────────────────────────────────────────────────────────┤
│ Phase 1: Build a Feedback Loop (Fast, Deterministic, Red-Capable)│
│          No red loop = No Phase 2. Do not hypothesize yet.       │
├──────────────────────────────────────────────────────────────────┤
│ Phase 2: Reproduce & Minimize                                    │
│          Reduce to a smallest stable reproduction and record     │
│          what each retained element contributes to failing.      │
├──────────────────────────────────────────────────────────────────┤
│ Phase 3: Formulate Falsifiable Hypotheses                        │
│          3-5 ranked predictions: "If X is cause, changing Y..."  │
├──────────────────────────────────────────────────────────────────┤
│ Phase 4: Targeted Instrumentation & Isolation                    │
│          Tagged probes [DEBUG-xxxx] or profiling baselines.      │
├──────────────────────────────────────────────────────────────────┤
│ Phase 5: Root Cause Analysis (5 Whys)                            │
│          Trace from immediate symptom to broken invariant.       │
├──────────────────────────────────────────────────────────────────┤
│ Phase 6: Surgical Fix & Regression Lock-in (Correct Seam)        │
│          Turn minimal repro into test at real call-site seam.    │
├──────────────────────────────────────────────────────────────────┤
│ Phase 7: Cleanup & Incident Post-Mortem                          │
│          Grep and strip all tagged probes; record RCA in docs/.  │
└──────────────────────────────────────────────────────────────────┘
```

---

## Workflow Phases

### Phase 1: Build a Feedback Loop (The Core Discipline)

> [!IMPORTANT]
> **This is the skill. Everything else is mechanical.**
> If you have a tight, fast, deterministic command that goes red on *this specific bug*, finding the cause is 90% solved. If you don't, staring at code will only produce false theories.
> 
> **Hard Rule**: Do not form an untested root-cause conclusion from code inspection alone. Brief inspection to locate the seam is permitted; establish a red-capable feedback loop as early as practical. Jumping straight to a hypothesis is the exact failure mode this workflow prevents.

Construct a feedback loop using the first viable option from this hierarchy:
1. **Automated Failing Test**: Unit, integration, or E2E test at whatever seam reaches the bug.
2. **Curl / HTTP Script**: Single command against a running local dev server.
3. **CLI Invocation**: Command with a fixture input, diffing stdout/stderr against a known-good snapshot.
4. **Headless Browser Script**: Playwright / Puppeteer driving UI and asserting on DOM, console, or network.
5. **Replay Captured Trace**: Save network payload / event log to disk; replay through the isolated code path.
6. **Throwaway Harness**: Spin up a minimal subset of the system (single service, mocked dependencies) exercising the bug path with one function call.
7. **Property / Fuzz Loop**: If the bug is intermittent and the target is safe to stress, run 1,000 random inputs to expose the failure mode — never against production, paid-per-call, rate-limited, or shared services (see the stress-safety bound under Tighten the Loop).
8. **Bisection Harness**: If the bug appeared between two known commits or versions, automate `git bisect run`.
9. **Differential Loop**: Run identical input through old vs. new version and diff the outputs.
10. **Human-in-the-Loop Script**: Last resort. A structured shell script prompting the developer for specific manual checks.

#### Tighten the Loop
- **Speed**: Target execution in < 3 seconds (skip unrelated init, narrow test scope).
- **Sharpness**: Assert the exact user-reported symptom, not merely "didn't crash".
- **Determinism**: For flaky or race condition bugs, increase reproduction rate (loop trigger 100x, add load, narrow timing windows).
- **Concurrency Chaos Jitter (seeded and replayable)**: For intermittent async or race-condition defects, widen the timing window with a **recorded delay schedule**, not blind randomness. Prefer deterministic barriers first (`await Promise.all([...])`, explicit ordering promises, a fixed interleaving table); when jitter is genuinely needed, seed it and log the seed so a failing run replays exactly — e.g. `const jitter = mulberry32(seed); await new Promise(r => setTimeout(r, Math.floor(jitter() * 50)))` — and re-run with the recorded seed before declaring the reproduction deterministic. Do **not** use unseeded `Math.random()` in a reproduction loop: it makes the failure unreplayable and the evidence worthless. Parallel stress loops (`Promise.all(Array.from({length: 50}, ...))`) are allowed under the same seeding rule. **Stress-safety bound**: escalate stress volume only when the defect remains intermittent and the target is safe and permitted to stress — never against production, paid or rate-limited third-party APIs, or shared environments.

#### Phase 1 Completion Gate
- [ ] You have identified **one single command** (script path, test run, or curl).
- [ ] You have run it and verified it is **red-capable** (fails with the user's exact symptom).
- [ ] The command runs quickly and deterministically unattended.
- **HALT path**: if no red-capable loop is buildable after exhausting the hierarchy above (including option 10), do not proceed to hypotheses. Halt with the canonical `> [!WARNING]` `### 🚫BLOCKED:` callout per `protocols/telemetry-cards.md`, recording the attempted loop options and their failure modes. When the halt needs a human decision (not just a blocker notice), render the Decision Card per the Human Decision & Question Comprehensibility Contract in `protocols/code-quality-gate.md`. Maximum 3 hypothesis-test iterations per hypothesis before reassessing the loop itself.

---

### Phase 2: Reproduce & Minimize

1. **Verify Exact Symptom**:
   - Confirm the failure mode matches what the user described (correct error message, expected status code, exact visual glitch), not a nearby unrelated error.
2. **Minimize to a Smallest Stable Reproduction**:
   - The bar is **stability plus relevance**, not proof that every line is independently load-bearing. A reproduction qualifies when it (a) fails with the exact reported symptom, (b) produces the same failure on three consecutive runs — or a recorded failure rate for a genuinely nondeterministic bug — and (c) exercises the real code path at the suspected seam rather than a stub that bypasses it.
   - Strip away inputs, parameters, callers, database rows, configuration, and middleware **one at a time**, re-running the Phase 1 loop after each reduction. Keep required scaffolding (bootstrap, schema setup, fixture loading, imports) without proving each line individually necessary: it exists to reach the defect, not to cause it.
   - Stop when every remaining **task-relevant** element is load-bearing: removing it either turns the loop green or replaces the reported failure with a different one. Record what was removed and what each retained element contributes.

---

### Phase 3: Formulate Falsifiable Hypotheses

1. Generate **3 to 5 ranked hypotheses** before modifying any code. Avoid single-hypothesis fixation.
2. Ensure every hypothesis is strictly **falsifiable**:
   > **Prediction Format**:
   > *"If `<Defect X>` is the cause, then `<changing Y>` will make the bug disappear / `<changing Z>` will make it worse."*
3. **Reasoning & Tooling Acceleration (Progressive Enhancement)**:
   - **MCP Tool Available (`sequentialthinking`)**: If the `sequentialthinking` MCP server is active in the host client/environment, invoke it to structure, score, branch (`branchFromThought`), and iteratively revise hypotheses before modifying files.
   - **No MCP / CLI Fallback**: If `sequentialthinking` is absent or unsupported, output the ranked hypotheses directly in structured Markdown.
4. **Checkpoint with Developer**:
   - Present the ranked list to the developer. Domain context often eliminates invalid theories instantly. Proceed with ranking if developer is unavailable.

---

### Phase 4: Targeted Instrumentation & Isolation

1. **Change One Variable at a Time**:
   - Test hypotheses sequentially. Never change multiple moving parts simultaneously.
2. **Tagged Logging Discipline**:
   - Tag every temporary debug probe with a unique run identifier, e.g.:
     ```typescript
     console.log('[DEBUG-b7e1] Token state at refresh:', { tokenExp, isExpired });
     ```
   - Benefit: Cleanup at completion is a single trivial command: `git grep "DEBUG-"`.
3. **Structural State Delta Diffing (Avoid Raw Object Dumps)**:
   - Dumping full objects creates token bloat and obscures mutations.
   - Probe state transitions using **Delta Logging**: emit only the structural difference between `prevState` and `nextState` (e.g. `[DEBUG-b7e1] Delta: { status: 'PENDING' -> 'FAILED' }`).
4. **Performance Regressions (Measure First)**:
   - Never debug performance issues with speculative console logs.
   - Establish a baseline metric first (`performance.now()`, query execution plan, profiler flamegraph).
   - Bisect changes against the baseline measurement.

---

### Phase 5: Root Cause Analysis (5 Whys)

Once the failure point is proven, trace the failure back to the fundamental broken invariant. If `sequentialthinking` MCP is present, utilize multi-step thought revision to track causal seams backward:

1. *Why did the transaction fail?*: Because the inventory count was negative.
2. *Why was inventory negative?*: Because the checkout worker processed order items without an atomic row lock.
3. *Why was the lock omitted?*: Because the ORM query used `.find()` instead of `.findAndLock()`.
4. *Why did the developer use `.find()`?*: Because the repository interface did not expose an explicit transactional locking method.
5. *Why was this not caught in CI?*: Because integration tests used SQLite in-memory which does not simulate PostgreSQL table row locking concurrency.

Close the turn with the Dual-Compatible Telemetry Status Card ([`protocols/telemetry-cards.md`](../protocols/telemetry-cards.md)) when enabled (`status-cards: off` suppresses it; halts still fire).

---

### Phase 6: Surgical Fix & Regression Lock-in (Correct Seam)

1. **Locate the Correct Seam**:
   - The regression test must exercise the **real bug pattern as it occurs at the call site**.
   - *Architectural Finding*: If the only available test seam is too shallow or forces mocking the exact defect away, document this as **architectural testability debt**.
2. **Write the Regression Test First**:
   - Turn the minimized reproduction from Phase 2 into a permanent automated regression test.
   - Verify that the test fails against current code.
3. **Apply Minimal Surgical Fix**:
   - Fix the root cause with the smallest, cleanest change possible. Avoid opportunistic refactoring during a bug fix.
4. **Verify Loop Resolution (Tiered)**:
   - Run the automated regression test $\rightarrow$ must pass (green).
   - Re-run the un-minimized Phase 1 feedback loop $\rightarrow$ must pass.
   - Run the targeted regression test and the affected-package/lane suite first, then escalate to the full project test suite when required by task risk or ceremony level (`L2`/`L3`) or by cross-cutting blast radius. A narrow lane passing is not full-suite evidence when the change crosses package or runtime boundaries.
   - Repeated verification failures sharing an assumption → reassess premise (`protocols/code-quality-gate.md`) before final permitted repair.
5. **Resource Teardown & Listener Leak Verification**:
   - For memory leaks, unclosed WebSockets, or lingering timers, assert that cleanup handlers run completely on unmount or cancellation (e.g. `expect(emitter.listenerCount('event')).toBe(0)` or `expect(abortSignal.aborted).toBe(true)`).
6. **Independent Fresh-Context Verification (Pattern C - Level 2+ Only)**:
   - For Level 2+ fixes, the Pattern C verifier's brief includes an **adversarial pass**: attempt to make the fix fail; try the failure mode the fix claims to close, test edge conditions, and actively attempt to break the fix.
   - Level 0 and Level 1 fixes bypass Pattern C verification completely (zero token impact on the fast path). Single-pass contract applies (max 15-line synthesis, zero child delegation).
7. **Mid-Task Fix = Detour**: if this Phase 6 fix starts inside an unfinished parent task, it is a detour — capture the parent task/milestone, interrupted next action, objective, scope, authorization, and pending stop condition in the existing canonical Task Record before editing, classify the failure as approved-scope remediation / blocking new requirement / unrelated finding, then restore the parent's next action and remaining acceptance criteria on exit. A green detour never completes the parent. Full contract: **Step 5 of `workflows/fix.md`**.

---

### Phase 7: Cleanup & RCA Post-Mortem

Before closing the debugging session:
- [ ] **Purge Instrumentation**: Run `git grep "DEBUG-"` and remove all temporary probes.
- [ ] **Clean Prototypes**: Delete or archive throwaway reproduction scripts and fixtures.
- [ ] **Document Proven Hypothesis**: State the validated root cause and fix mechanism clearly in the commit message or PR description.
- [ ] **Incident Post-Mortem (High-Severity Issues)**:
   - If the bug impacted production, customer data, or availability, draft an RCA document using `<kit>/templates/rca-postmortem-template.md`.
   - Save report to `./docs/rca/YYYY-MM-DD-rca-<incident-name>.md`.
   - Record key takeaways and lessons learned in the host-owned `./notes/progress-journal.md`.

---

## Anti-Patterns to Avoid

| Anti-Pattern | Description | Remedy |
| :--- | :--- | :--- |
| **Shotgun Debugging** | Changing random lines hoping an error disappears. | Halt. Build a tight feedback loop and rank 3 hypotheses first. |
| **Symptom Masking** | Wrapping errors in empty `try/catch` or slapping `?.` null-coalescing. | Identify *why* the value was null via the 5 Whys. |
| **Un-minimized Repro** | Debugging against huge databases or full UI stacks with 50 moving parts. | Reduce to a smallest stable reproduction; strip task-irrelevant inputs and config. |
| **Untagged Probe Leaks** | Scattering ad-hoc `console.log` lines that accidentally get committed. | Mandate `[DEBUG-xxxx]` prefixes and run grep before committing. |
| **Shallow Seam Mocking** | Writing a unit test that mocks out the exact faulty subsystem. | Write the test at the integration boundary where the defect actually manifested. |
| **Destructive Resets** | Running `DROP`, `TRUNCATE`, or `rm -rf` without explicit approval. | Trigger mandatory STOP AND VERIFY procedure. |


---

## Related References
- Canonical workflow navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md)
