# Engineering Effectiveness & Maintainability Roadmap (Proposed)

Status: **proposed durable roadmap document for W2.1a review; not an approval of future work.**

This document separates three things that must not be mixed:

1. roadmap commitments recovered from the maintainer's W2.1 review message;
2. refinements approved by the maintainer for W2.1a offline implementation;
3. future work proposed here for review, which requires separate authorization.

The original roadmap attachment was not available to the implementation session. This
document records only the confirmed titles and scopes stated in the maintainer's message
and does not invent missing historical approvals, dates, acceptance criteria, or issue
decisions.

## 1. Recovered Roadmap Commitments

These items are recovered from the maintainer's W2.1 review message. They are commitments
for future roadmap work, not approvals to start any of them.

| Wave / item | Commitments stated in the review message |
| :--- | :--- |
| W2.1 | Actual Ceremony & Workflow Context Telemetry Audit (issue #607). Offline baseline implementation is authorized as W2.1a only. |
| W2.2 | Thin Live Cross-Host Conformance Sweep (issue #793; consolidate issue #600). Not authorized in W2.1a. |
| W2.3 | 48-session, four-condition baseline calibration (issue #214 or a calibration child issue). Not authorized in W2.1a. |
| Wave 3 | UX and governance simplification. Not authorized in W2.1a. |
| Wave 4 | Shared fixtures, CI-only utility evaluation, and the follow-up comparative benchmark. Not authorized in W2.1a. |

## 2. Approved W2.1a Refinements

The maintainer approved these refinements for W2.1a offline implementation at baseline
`c4749502dbe13b672dffc64b52b6b4fd30e34435`:

1. **Historical corpus measurement**: separate L2/L3, Lite/Full, historical/current schema,
   completed/incomplete, and scope-change records; report counts, median, p75, p95, maximum,
   and totals; preserve raw committed bytes separately from normalized text bytes; document
   proxy-token rounding and aggregation rules.
2. **Reconciliation measurement**: separate dedicated reconciliation, bundled updates,
   initial Task Record creation, and unrelated record edits; distinguish commits, PRs,
   recorded AUTHZ checkpoints, human messages, and approval interruptions; do not equate
   merge latency with active labor; handle unsupported merge topologies, shallow history,
   and ambiguous associations explicitly; reproduce the W1.2-W1.5 sample of 8 PRs and
   13 commits.
3. **Progressive context measurement**: report unique, cumulative, and repeated read bytes;
   separate full-file reads from targeted excerpts; separate mandatory and conditional
   context; keep static, tokenizer, and observed host telemetry as separate measurement
   categories; do not assume illustrative read chains were executed.
4. **Engineering effectiveness**: include evidence completeness, verification outcomes,
   traceability, recovery, and scope compliance where observable; mark unavailable benefits
   and telemetry UNMEASURED; do not classify policy-null fields or repeated content
   automatically as waste.
5. **Tooling architecture**: use shared deterministic fixture data where practical; avoid
   duplicating existing measurement logic; preserve standalone operation and existing strict
   gates; keep historical full-corpus analysis out of ordinary unrelated PR CI where
   practical; verify Bash/PowerShell parity and failure behavior; keep the `7508b3c`
   benchmark provenance anchor unchanged; do not freeze naturally growing corpus totals
   against current main, and use the pinned `--rev` baseline.
6. **Roadmap**: include a proposed durable roadmap document in the implementation inventory
   for review; distinguish recovered commitments, approved refinements, and proposed future
   work; do not invent missing historical approvals.
7. **Validation**: run all affected dual-shell gates and fixture tests; report script runtime
   and CI overhead implications; provide exact file inventory, full review patch, SHA-256,
   before/after results, and independent audit; keep issue #607 open until its actual
   acceptance criteria are satisfied.

## 3. W2.1a Implementation Status (Uncommitted, Awaiting Review)

W2.1a offline implementation is in an isolated worktree at the verified baseline
`c4749502dbe13b672dffc64b52b6b4fd30e34435`. The implementation is uncommitted and awaits
independent review. Issue #607 remains open. No W2.1b live observations, paid model
sessions, API credentials, W2.2 or W2.3 implementation, Wave 3 redesign, junction
remediation, or release work was started.

Delivered for review:

- shared Node engine `scripts/measure-w2-baseline.mjs` with Bash and PowerShell forwarders;
- offline modes for corpus, lifecycle reconciliation, progressive read chains, and recorded
  host-session analysis;
- deterministic shared fixtures and dual-shell fixture/parity tests;
- pinned baseline `--strict` checks at `c4749502dbe13b672dffc64b52b6b4fd30e34435` only;
  non-pinned revisions emit structural PASS and never freeze current-main totals;
- methodology, benchmark summary, detailed baseline report, Task Record, CHANGELOG entry,
  and CI scheduling for pinned full-corpus checks outside ordinary PR CI.

Detailed results are in the internal W2.1a baseline report
(`docs/internal/2026-12-20-w2-1-real-world-baseline.md`, a maintainer-repository location
outside the shipped consumer archive, stated here rather than linked), with methodology in
[`../BENCHMARK-METHODOLOGY.md`](../BENCHMARK-METHODOLOGY.md) and benchmark summary in
[`../BENCHMARKS.md`](../BENCHMARKS.md).

## 4. Open Acceptance Questions for W2.1 / #607

These are open questions for maintainer review; none is marked approved here.

- Confirm that the W2.1a offline baseline outputs and report satisfy the first part of
  issue #607 acceptance, or record the remaining gaps in the issue.
- Define the acceptance criteria for W2.1b live telemetry observation, including explicit
  session count, host scope, consent, cost, and credential boundaries.
- Decide whether the proposed read-chain models (chains, apertures, profiles, and sample
  selection) match the intended audit questions before W2.1b uses them.
- Decide how observed host telemetry from existing historical captures should be retained
  and whether the 12 Antigravity captures remain fixture evidence only.

## 5. Proposed Future Work (Not Approved)

Everything in this section is **proposed only** and requires separate maintainer
authorization. No item below is authorized by W2.1a.

1. **W2.1a acceptance and delivery** (proposed next): maintainer review of the uncommitted
   patch, patch SHA-256, exact inventory, runtime/CI overhead, and independent audit; then
   an explicit decision on commit, push, issue updates, PR, or closure.
2. **W2.1b live observation design** (proposed, not authorized): define a minimal live
   telemetry protocol that keeps static, tokenizer, and observed categories separate, uses
   explicit consent and host boundaries, avoids paid model sessions unless separately
   authorized, and records unavailable fields as UNMEASURED.
3. **W2.2 thin live cross-host conformance sweep** (proposed roadmap item #793, consolidate
   #600): wait for W2.1 findings; define thin cross-host conformance checks and host scope.
4. **W2.3 48-session, four-condition calibration** (proposed roadmap item #214 or
   calibration child): keep the session count and four conditions explicit; do not reuse
   W2.1a offline figures as live calibration results.
5. **Wave 3 UX and governance simplification** (proposed roadmap wave): consume measured
   ceremony and field redundancy findings; do not change policy or public contracts without
   separate approval.
6. **Wave 4 shared fixtures, CI-only utility evaluation, and comparative benchmark**
   (proposed roadmap wave): reuse the shared fixture approach and keep expensive analysis
   out of ordinary unrelated PR CI where practical.
7. **Measurement maintenance** (proposed): add future pinned baseline revisions only through
   explicit review; keep the `7508b3c` provenance anchor and existing strict gates intact;
   keep full-history/shallow caveats visible in every report; revise schemas only with
   versioned compatibility rules.

## 6. Known Limitations and Disclosures

- The local implementation clone is shallow (`history_scope=available-shallow-history`,
  213 first-parent commits available, history begins 2026-10-21). The W1.2-W1.5 sample is
  fully reconstructable from the available history. Full-history aggregates in this report
  cover available shallow history only; a `fetch-depth: 0` CI run can see more history.
- The 12 existing Antigravity captures under `docs/internal/host-conformance/antigravity/`
  are historical fixture evidence, not W2.1b live observations or a real-work baseline.
- Read-chain views are illustrative static policy-derived models. They were not executed by
  an agent, and observed host telemetry is a separate, currently UNMEASURED category.
- The tokenizer category is optional and separate from the gated proxy; when `python3` or
  `tiktoken` is unavailable it emits `TOKENIZER_UNMEASURED`.
- Merge gaps and commit timestamps are calendar time, not active labor. Human messages and
  approval interruptions are not recorded in Git history or Task Records and are
  UNMEASURED.
- This roadmap does not reconstruct approvals that are not present in the available record.
