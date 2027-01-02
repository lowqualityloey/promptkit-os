# Research Workflow (Technical Spikes & Trade-Off Evaluation)

## Fast Shorthand
Trigger anytime with: `pk:spike` or `pk:research`

## Mission
Guide the developer through evidence-based **Technical Spikes**, empirical library evaluations, and trade-off analyses.

Eliminate "paper research" (summarizing marketing blogs or hype) and avoid building toy "Hello World" prototypes that fail under production constraints. Enforce rigorous, timeboxed investigations that isolate the sharpest risk, benchmark against the boring baseline, audit licensing and longevity, and transition vetted, owner-approved outcomes into permanent Architectural Decision Records (ADRs) — gated, see Step 6.

---

## Core Spike Principles

### 1. Test the "Sharpest Risk" First
- **Avoid Toy Prototypes**: Most spikes fail because they prove a library works on simple scenarios, while ignoring the complex edge case that kills the project in production.
- **Isolate the Hardest Constraint**: Identify the single highest-risk bottleneck upfront (e.g., SSR hydration streaming, nested dynamic routing, high-concurrency connection pools, complex TypeScript recursive type inference).
- **Fail Fast**: If Candidate A cannot handle the sharpest constraint, disqualify it immediately. Do not waste time benchmarking the easy features.

### 2. The "Choose Boring Technology" Baseline
- Every new external dependency costs an **Innovation Token** (Dan McKinley).
- **Candidate A must always be the existing stack or standard library** (the "Boring Baseline").
- Any new candidate must demonstrate compelling, measurable leverage to justify the adoption tax, maintenance overhead, and mental overhead.

### 3. Strict Timeboxing & Stop-Loss Rule
- Spikes are notorious for expanding into indefinite rabbit holes.
- Every spike must have a strict timebox (typically **2 to 4 hours**, max 1 day) and an explicit **Stop-Loss Condition**:
  > *"If we cannot get Candidate B to serialize nested state within 3 hours, we terminate the spike and declare Candidate B non-viable."*

---

## The Spike Lifecycle

```
┌──────────────────────────────────────────────────────────────────┐
│                   TECHNICAL SPIKE LIFECYCLE                      │
├──────────────────────────────────┬───────────────────────────────┤
│ 1. Sharpest Risk & Timebox       │ 2. Candidate Selection        │
│    Specific hypothesis & stop-loss│   Boring baseline vs. rivals │
├──────────────────────────────────┼───────────────────────────────┤
│ 3. Multi-Vector Matrix           │ 4. Empirical PoC & Benchmark  │
│    DX, Perf, Licenses, Longevity │    Stress-test hardest seam   │
├──────────────────────────────────┼───────────────────────────────┤
│ 5. Synthesis & Trade-Offs        │ 6. Actionable ADR Handoff     │
│    Honest costs and consequences │    Generate docs/adrs/ record │
└──────────────────────────────────┴───────────────────────────────┘
```

---

## Workflow Steps

### Step 1: Formulate the Core Question, Sharpest Risk & Timebox
1. **Core Spike Question**:
   - Frame as an unambiguous, testable decision question:
     > *"Can TanStack Router replace Next.js App Router for our complex multi-tab workspace, while supporting SSR, type-safe search params, and keeping initial JS bundle growth under 15kB?"*
2. **Identify the Sharpest Risk**:
   - What is the single constraint most likely to break this approach?
3. **Establish Timebox & Stop-Loss**:
   - Time budget (e.g., 3 hours).
   - Concrete exit criteria if stuck.

### Step 2: Select Candidate Approaches
Evaluate 2 to 4 realistic options, always including the baseline:
- **Candidate A (The Boring Baseline)**: The existing stack, native APIs, or standard library.
- **Candidate B (Leading Modern Standard)**: The most widely adopted modern solution.
- **Candidate C (Lightweight / Specialized Alternative)**: A high-performance or minimal alternative.

> **Principle compatibility (conditional)**: For a material decision touching a human-approved principle in `PROMPTKIT.md` §9 or named by the task, cite its `PRINCIPLE-*` ID. If approved meaning or active status is unclear from authoritative context, consult the owning record or source before applying it; never infer meaning from the ID alone, and open sources only when needed. Record compatibility, conflicts, justified deviations, and evidence-based challenges in existing Step 3/Step 5 artifacts as recommendations; never silently rewrite, retire, or promote a principle or auto-create an ADR or Principle Record. Mandatory constraints, approvals, and `protocols/discovery-intake.md` §G stay in force; never edit `PROMPTKIT.md` read-only.

> **Goal-aware evaluation (conditional)**: Weigh 2–4 baseline-first candidates for material work against approved goals/success signals, active principles, constraints, measured evidence, trade-offs, and uncertainty. Retain a sufficient existing solution; inconclusive/no-decision outcomes stay valid; routine work needs no research/alternatives/PoC; legacy projects stay valid; use owning sources conditionally.

> [!TIP]
> **Subagent Parallel Fan-Out (`protocols/subagent-delegation.md`)**:
> Check the active profile first: fan out read-only evaluation whenever the host supports concurrent subagents — Balanced may do this. Reserve Turbo for candidates whose benchmark must write a scaffold into the workspace, and evaluate those sequentially in-thread until Turbo is active. When fanning out (e.g. Subagent 1 evaluates Candidate A, Subagent 2 benchmarks Candidate B), require each subagent to return a compact 10-line synthesis adhering to the Multi-Vector Evaluation Dimensions below.

### Step 3: Multi-Vector Comparative Matrix
Audit all candidates across engineering dimensions:

> [!NOTE]
> **Illustrative cells, not evidence.** The figures below — star counts such as `50k+ stars`, license labels such as `Approved (Apache 2.0)`, and migration estimates such as `2-3 days per engineer` — are placeholders showing the shape of the matrix. Replace each with a cited source plus access date, or label it explicitly as an estimate or unverified. An uncited figure is an unverified claim, not a finding.

| Evaluation Dimension | Candidate A (Baseline) | Candidate B: [Name] | Candidate C: [Name] |
| :--- | :--- | :--- | :--- |
| **Type Safety & DX** | Partial / Manual | End-to-end inferred | High / Strict |
| **Runtime Performance & Memory** | Baseline | Measure (p95 latency) | Measure (p95 latency) |
| **Bundle Size Impact (Gzip)** | 0 kB (already paid) | Measure via Bundlephobia | Measure via Bundlephobia |
| **TS Compiler Latency** | Baseline | Measure (`tsc --extendedDiagnostics`) | Measure |
| **Ecosystem & Bus Factor** | Internal standard | Active team, 50k+ stars | Solo maintainer |
| **Licensing Safety** | Approved (MIT) | Approved (Apache 2.0) | ⚠️ Risk (AGPL / BSL / Seat) |
| **Migration & Learning Curve** | None | 2-3 days per engineer | High paradigm shift |

---

> **Authorization gate (before empirical execution)**: Per the Action Authority Model in `protocols/code-quality-gate.md`, already-authorized actions may proceed within their explicit approved scope. Already-permitted local read-only work may proceed; ordinary permitted local verification remains permitted, and already explicitly authorized actions need no duplicate approval. Starting `pk:spike` does not itself grant authority. Recommendations and missing evidence never grant authorization or authorize execution or external research. Actions outside existing authority, including network, external services, installs, credentials, spending, environment changes, destructive actions, remote operations, and experiments, need the applicable explicit approval. If approval is unavailable, record the spike Blocked or Deferred with unresolved risk and next permitted action; preserve completion criteria; never mark blocked, deferred, or unexecuted investigations Completed, and never mark unexecuted measurements verified. Blocked means a required permission, dependency, or prerequisite is unavailable; Deferred means intentionally postponed; Completed means applicable investigation completion requirements are satisfied; Abandoned means discontinued. Authorized work may end inconclusive; never auto-invoke external research, APIs, paid services, or experiments.

### Step 4: Build Empirical Proof of Concept (PoC)
Build a minimal sandbox or branch targeting exclusively the **sharpest risk**:

1. **Measure, Don't Guess**:
   - **Bundle Overhead**: Check minified and gzipped bundle size delta.
   - **Throughput / Latency**: Benchmark operations/sec or millisecond response times under load.
   - **Type Ergonomics**: Test whether types infer cleanly without triggering `Type instantiation is excessively deep and possibly infinite`.
2. **Inspect Failure Modes**:
   - What happens when network disconnects?
   - How clear and actionable are error messages during misconfiguration?

#### Quantitative Evidence Interpretation
- Set decision-relevant success signals/thresholds before measuring; missing/unavailable thresholds remain unknown—never invent them for pass/fail outcomes; post-hoc thresholds are exploratory, not predeclared.
- Record provenance and comparable baselines/workloads/conditions; justify and document incompatible-evidence normalization; report missing/contradictory/inconclusive evidence; preserve inconclusive conclusions when evidence is insufficient; avoid unsupported causal claims.
- Deterministic exact checks: one exact result suffices; no mandatory repeated measurements/statistics or unauthorized experiments; preserve exact checks and all mandatory gate/failure/acceptance/rollback outcomes; never weaken thresholds, validation failures, rollback rules or acceptance criteria.
- Noisy empirical measurements: report variability/uncertainty; one noisy observation or a difference indistinguishable from noise cannot independently establish reliable comparative improvement or regression.

---

### Step 5: Document Findings & Verify Claims
1. Cross-reference vendor claims against your empirical PoC results.
2. Flag undocumented gotchas, missing TypeScript generics, or fragile peer dependencies.
3. Check package deprecation history and upcoming vNext breaking roadmaps.
4. **Evidence, uncertainty, authorization**: Label evidence observed/inferred/assumed/unknown/unmeasured/contradictory per spike template with source, method, revision/environment, result, limitations; never present illustrative, assumed, estimated, historical, or unexecuted results as verified, or functional tests as performance proof. On missing/stale/inaccessible/insufficient/contradictory evidence, record decision/uncertainty/impact/next action: defer, run an authorized spike, or proceed only with an explicitly accepted assumption (named decision maker, impact-if-wrong, validation action; agent-assigned ownership is not acceptance; a record is not approval/evidence/authorization). Preserve conflicts; reject convenient evidence/unsupported verification; pause only that decision. Record challenges (ID/scope, goal, evidence, conflict/limitation, trade-offs/proposed deviation, recommendation) per §G as recommendations only; recommendations never authorize execution; never silently change goals/principles or auto-create ADRs/profile edits/source reconciliation.

---

### Step 6: Generate Spike Artifact & ADR Handoff
1. Save the full research spike document to `./docs/spikes/YYYY-MM-DD-spike-<topic-slug>.md` using `<kit>/templates/spike-template.md`.
2. **Immediate ADR Generation** (gated — a spike recommends; only a decision record decides):
    - Transition to an ADR only when the decision-policy requirements are recorded (exact selected versions, citations with access dates, Planning Record link, and named-owner approval — see Technology Version-Selection Policy in `docs/WORKFLOW-MAP.md`). Incomplete evidence may proceed only as an explicitly accepted assumption owned by the decision maker, recorded with impact-if-wrong and a validation action. Otherwise record the spike verdict as a recommendation with open assumptions.
    - Use `<kit>/templates/adr-template.md` to record the decision in `./docs/adrs/YYYY-MM-DD-adr-<decision-slug>.md`.
   - Document: Context, Decision, Considered Alternatives, and Consequences (both positive and negative).

---

## Anti-Patterns to Avoid

| Anti-Pattern | Description | Remedy |
| :--- | :--- | :--- |
| **Paper Research** | Quoting marketing sites without building runnable code. | Mandate an empirical PoC measuring the sharpest risk. |
| **Toy PoC Fallacy** | Testing a trivial "Hello World" and assuming it works at scale. | Test only the hardest edge case or bottleneck. |
| **Ignoring the Baseline** | Forgetting to compare the shiny new tool against the existing stack. | Always evaluate Candidate A (Boring Baseline). |
| **License Blindness** | Adopting libraries with AGPL, SSPL, or commercial restrictions. | Run licensing audit in Step 3 before writing code. |
| **Infinite Spike** | Spending weeks prototyping without a stopping condition. | Enforce strict timebox and stop-loss criteria. |

---

## Completion Criteria
- Sharpest risk empirically tested in a minimal sandbox.
- **Alternatives, Baseline & Evidence (conditional)**: Viable alternatives, baseline retention, source/method/revision/environment, limitations, and evidence labels are recorded; a sufficient existing solution may be retained, and inconclusive or no-decision outcomes remain valid.
- **Missing or Inconclusive Evidence (conditional)**: Missing, stale, inaccessible, insufficient, or contradictory evidence is deferred, targeted-spiked, or recorded as an explicitly accepted assumption with a named decision maker, impact-if-wrong, and validation action; unsupported claims are never marked verified.
- **Goal & Principle Applicability (conditional)**: Applicable approved goals and active principles are checked against the existing source links, with conflicts, justified deviations, and challenges recorded as recommendations only; no silent goal/principle change or profile edit occurs. Technical feasibility is distinct from demonstrated customer demand and goal achievement.
- **Authorization (conditional)**: The authorization gate is satisfied before empirical execution; starting `pk:spike` grants no authority, and missing authorization leaves the spike Blocked or Deferred, never Completed.
- Multi-vector comparison matrix completed with real benchmark data — or disqualified candidates recorded with their remaining measures marked `N/A`.
- License and maintenance longevity verified.
- Research spike saved to `./docs/spikes/`.
- Architectural Decision Record (ADR) recorded in `./docs/adrs/` only if a decision was made with the Step 6 decision-policy evidence recorded; otherwise the spike verdict stands as a recommendation.
- Close the turn with the Dual-Compatible Telemetry Status Card ([`protocols/telemetry-cards.md`](../protocols/telemetry-cards.md)) when enabled (`status-cards: off` suppresses it; halts still fire).
