# PromptKit OS Architecture & Token Economics Analysis

**Historical baseline:** 2026-09-14 on `main` (v1.6.0) · **Current measurements:** the last committed anchor is 2026-12-11 at `92a9194` (issue #902 state near-limit warning: `state-freshness` emits an advisory `WARN(near guard)` at 90%-100% of either size guard, with exact token/line headroom, commit-staleness precedence, a history-unavailable disclosure, and read-only `--json` parity; only `STALE` on the `state-freshness` row blocks release closeout), on top of `0bd257a` (issue #901 courier tarball identity: the courier writes `.promptkit/engine.json` atomically on fresh install and `--update` after `extract()`, and both doctor twins report an `engine-identity` row for courier installs (OK exact version+hash, MISSING absent, INCOMPLETE malformed, DIVERGED tampered; fail-closed, zero network); Option A — archive provenance only, extracted-file drift inside `.promptkit` unmeasured; `manifest-hash-verified` clarified as consumer release-asset verification); on top of `4e4ac37` (issue #899 watchdog fallback hardening and CI time-budget correction: the shell-watchdog fallback now terminates the timer subprocess and signals the whole child process tree (TERM then KILL after 5s), PK_DOCTOR_FORCE_WATCHDOG=1 forces the fallback for tests, R25 covers slow and fast calls with no leftover process, and the CI step budget is now stated as 7 * (timeout + 5) plus overhead (245s GitHub-stage worst case at the default 30s timeout, so a 120-second step budget covers only about four worst-case calls); on top of `b79751c` (issue #899 offline switch scoping: `PK_DOCTOR_OFFLINE=1` adds offline mode only to an explicit `--release`/`-Release` run and no longer forces release mode, while the observable, bounded release work from `fb64b4d` stays), on top of `fb64b4d`, `0928354` (PR #905 merge of issue #900 pre-push review hardening) and `91121d5` (issue #900 hardening: legacy symlink-escape ordering, chained-link and ancestor-directory walks, whitespace-only identity rejection, strict Bytes parity, and tests T12–T14); directives stay 2,383 Balanced and 1,440 Lite, the full workflow set moved 142,118 → 142,685 tok (+567), with `pk:plan` at 21,960/21,017 tok (Balanced -11%, Lite -15%) and `pk:ship` at 21,559/20,616 tok (Balanced -13%, Lite -17%), `pk:plan` Turbo range 24,116–43,216 → 24,593–44,170 tok and `pk:ship` Turbo range 24,124–43,232 → 24,192–43,368 tok; directives (2,383/1,440), core-six (38,428), `pk:fix` (11,722/10,779), L3 ceremony (14,313 / band 15,292–19,793), the release checklist (4,161), SETUP (1,000), Level 2 (998 / band 1,977–6,478), and the QA review checklist (1,581) unchanged. Previous anchors `0bd257a` (issue #901), `4e4ac37` (issue #899 watchdog fallback), `fb64b4d` (issue #899 observable release), `0928354` (PR #905), `91121d5` (issue #900), `460a9b5` (issue #898), and `3e1c80e` (PR #903); earlier anchors in §11. · **Method:** `bytes / 4` via `scripts/measure-tokens.sh` · Historical monolithic baseline: core-6 19,794 tok / full set 75,505 tok.

This document provides a factual, mechanically verifiable analysis of the token economics, context window preservation, and engineering ROI of the PromptKit OS architecture. All numbers below can be reproduced via `bash scripts/measure-tokens.sh [file]` and `wc -c workflows/*.md`.

---

## 1. Architectural Model: Monolithic Prompt Inlining vs. Just-In-Time (JIT) Loading

Traditional AI coding packs and mega-prompts attempt to inline extensive guidelines, workflow checklists, and multi-file instructions into the root system prompt or configuration file (`.cursorrules`, `CLAUDE.md`, system instruction headers). 

PromptKit OS uses a **Just-In-Time (JIT) Filesystem Architecture**:

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                    MONOLITHIC MEGA-PROMPT MODEL                         │
│ Every Turn: [26 Inlined Workflows (142,685 tok) + Templates + Protocols] │
│ Context Window Waste: High static token bloat on every single message   │
└─────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────┐
│                   PROMPTKIT OS JIT FILESYSTEM MODEL                     │
│ Baseline Static Injection: Router Directive (1,440 tok Lite / 2,383 Bal)  │
│ On-Demand Loading: Tool loads only target workflow file (e.g. pk:debug) │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Static Injection Footprint (Measured Tokens)

| Profile | Template | UTF-8 Bytes | Est. Tokens (bytes/4) | Reduction vs ~38.3k current core-subset baseline¹ | Use |
| :--- | :--- | ---: | ---: | :--- | :--- |
| **Lite** | `agent-directive-lite-template.md` (6 utility workflows: route, debug, commit, checkpoint, sync, profile) | 5,760 | **1,440 tok** | **96% static** | Onboarding, new users, tiny fixes |
| **Balanced** | `agent-directive-template.md` (26 workflows) | 9,532 | **2,383 tok** | **94% static** | Teams, production, default |
| **Turbo** | same as Balanced + parallel waves | 9,532 | 2,383 tok + subagents (~2x measured total (bounds model, see section 8)) | 94% static, higher total | Experimental, greenfield, accepts cost |

### Current Workflow Inventory

| Inventory | Workflow Files | Measured Tokens |
| :--- | ---: | ---: |
| Core-six Lite subset | 6 | **38,428 tok** |
| Full workflow set | 26 | **142,685 tok** |

¹ Current core-subset baseline is the live sum of the six workflow files loaded by the Lite profile (route, debug, commit, checkpoint, sync, profile); the full-set baseline includes every `workflows/*.md` file. The inventory values above are regenerated from the checked-out source revision. Historical values at the 2026-09-14 measurement were 19,794 and 75,505 tok, respectively; the previous unsourced "18.5k" constant is retired.

> **Lite revision provenance (committed in `3f3f86f123f43e962a3c41ddedb26b323184ddc6`, 2026-10-14, from base `cbe6a7ad15f28113fbcebacaa49c7c87068fb9ca`):** `templates/agent-directive-lite-template.md` moved 5,745 B → 5,824 B (**+79 B**, the single measured file that differs from that base; every other measured input is unchanged). The #788 directive-headroom trim (2026-11-26, sha256 `e74761b5aef554761ac7fe1c15d830d89323a7d960c102c706aceefd298a516a`) moved the file 5,929 B → 5,658 B (**-271 B**: the milestone-evidence precondition plus a set of uncoupled trims). The #855 milestone-scope sentence moved it 5,658 B → 5,760 B (**+102 B**, sha256 `4ba909ebfb717a90d121f7d38d869994eeb44e515622d6224baee75b349c5b4b`); reproduce with `sha256sum templates/agent-directive-lite-template.md`. The intermediate revisions and their SHA-256s remain in git history at `3b895a4`.

> **Clarification:** Static-overhead reductions compare the directive with the current core-six workflow baseline (94% Balanced, 96% Lite). Per-task payload reductions use a separate historical per-task baseline; current results are measured below (9–13% Balanced, 15–17% Lite). Neither measures session token usage, estimates live-model cost, or enforces host runtime limits. Session usage is estimated by the host; `workflows/perf.md` covers application performance profiling, not session metering. The search circuit breaker in the directive templates is advisory instruction, not deterministic tool control. Markdown instructs; it cannot stop tools by itself.

Component rows were re-derived at the current banner anchor. Each row is a contiguous line range of `templates/agent-directive-template.md`, measured with the repository's own convention (`(bytes + 2) / 4`, the same formula `scripts/measure-tokens.sh` applies to the whole file): lines 1-4, 6-33, 35-53, 55-61, 63-69, and 71-73. Those cover **68 of the file's 73 lines**; the five omitted lines (5, 34, 54, 62, and 70) are blank separators and carry no content. The rows sum to 2,383 against the 2,383-token figure the tool reports for the same file: the six ranges total 9,527 B (2,381.75 tokens under a single division), and rounding each range with `(bytes + 2) / 4` lands at 83 + 439 + 1,271 + 198 + 296 + 96 = 2,383, while the five omitted blank lines add 5 B for 9,532 B, the file's full byte count, which `measure-tokens.sh` rounds to 2,383. The `Total Baseline Static Overhead` rows are the CI-gated cells (`scripts/tests/run-behavioral-contract-tests.sh` looks up `Component (Balanced)` / `Approx. Token Weight` / `Total Baseline Static Overhead (Balanced)` by exact string equality) and must continue to match `measure-tokens.sh` output; the component rows are explanatory and are not gated. The #788 trim removed 84 proxy tokens of unpinned prose from the guardrail, reference, ceremony, and artifact-path sections; the contract-pinned sentences were left untouched. The #823–#825 batch added 5 proxy tokens to Balanced and 16 to Lite across the guardrail, reference, and banner lines. The #855 scope sentence added 9 proxy tokens to the guardrail row; the same re-derivation corrected the trigger and reference rows, which had drifted -17 and -18 tokens, for a net 2,409 → 2,383.

| Component (Balanced) | Lines | Approx. Token Weight | Purpose |
| :--- | :---: | :---: | :--- |
| **System Introduction & Scope** | 4 | ~83 tokens | Identifies PromptKit root in workspace (`./.promptkit`) |
| **Fast Shorthand Triggers** | 28 | ~439 tokens | Direct workflow routing shorthand (`pk:debug`, `pk:test`, etc.) |
| **Smart Auto-Route & Guardrails** | 19 | ~1,271 tokens | Secret hygiene, circuit breaker, telemetry provenance, milestone boundaries |
| **Workflows & Protocols Reference** | 7 | ~198 tokens | Lazy-load convention plus trigger-to-file exceptions |
| **Task Ceremony Levels** | 7 | ~296 tokens | Composable 4-level task ceremony engine |
| **Project Artifact Output Paths** | 3 | ~96 tokens | Canonical locations for generated specs, ADRs, and plans |
| **Total Baseline Static Overhead (Balanced)** | **73 lines** | **~2,383 tokens** | **Permanent footprint in system prompt (~94% static saving vs. current ~38.3k core-subset (~98% vs. current full 26-file set))** |
| **Total Baseline Static Overhead (Lite)** | **53 lines** | **~1,440 tokens** | **96% static saving, ~60% of Balanced** |
> **Opt-in add-on — §5a LSP diagnostics (net **~447 tok**):** `workflows/review.md` step 2a (~313 tok) + Diagnostics Evidence table (~134 tok), with the carried comparison figure 3,228 tok from the original row. Additive only when `LSP Enabled: true`; runtime evidence capped at 150 lines. Applies to **Balanced + `pk:review`** on TS repos (Lite stays at 1,440 tok — skipped silently).

By contrast, the measured cost of inlining the complete workflow set is listed in the Current Workflow Inventory above; it would be paid on turn 1 before any user request is processed.

> **Budget semantics:** these gates enforce **static prompt size** (directive + workflow + gate payload, bytes/4). They do not measure session token usage, estimate live-model cost, or enforce host runtime limits. Session usage is estimated by the host; `workflows/perf.md` covers application performance profiling, not session metering. The search circuit breaker in the directive templates is advisory instruction, not deterministic tool control. Markdown instructs; it cannot stop tools by itself.

### CI Budget Gate (Strict Mode)

The budgets above are enforced mechanically on every push and pull request so template edits cannot regress them silently. Both commands emit machine-parseable `NAME|MEASURED|BUDGET|STATUS` lines:

```bash
# Static directives: asserts Balanced <= 2,425 tok AND Lite <= 1,450 tok (proxy ceilings under the 2,500/1,500 caps)
bash scripts/measure-tokens.sh --strict
pwsh -NoProfile -File .\scripts\measure-tokens.ps1 -Strict   # PowerShell parity

# Per-task payloads: asserts pk:fix / pk:plan / pk:ship stay <= baselines 12,861 / 24,666 / 24,761 tok
bash scripts/measure-per-task-tokens.sh --strict
```

Gate coverage: the static dual-profile budget **and** the per-task baseline gate (PowerShell mirror included) run in **both** Linux and Windows CI jobs; the Turbo overhead claim window runs in both jobs as well. Negative-path behavior is covered by `scripts/tests/run-token-budget-tests.sh`. Budget constants are defined once per script; this document is the human reference. The static ceilings sit at 2,425/1,450, below the published 2,500/1,500 caps, so the `bytes/4` proxy cannot pass while a real encoding overruns its cap (#788). If a deliberate contract expansion requires raising a budget, update the constant in `scripts/measure-tokens.sh`, `scripts/measure-tokens.ps1`, and this document in the same change.

---

### Ceremony Artifact Overhead by Task Level (static, measured)

[`workflows/route.md`](../workflows/route.md) decides what each ceremony level must produce; until now nothing recorded what those required artifacts *weigh*. This section closes the deterministic half of that gap — the template set each level requires, measured from the checked-out tree.

Two units are reported separately because they are paid differently:

- **Per-task artifacts** — templates the level obliges the agent to fill for *each* task. Repeated cost.
- **Shared setup** — `docs/STATE.md` from [`templates/state-tracker-template.md`](../templates/state-tracker-template.md), filled once per project and updated in place afterwards. Counted once below, never inside a per-level total.

| Ceremony Level | Per-task required artifacts | Bytes | Est. tokens (bytes/4) |
| :--- | ---: | ---: | ---: |
| **Level 0 (Direct)** | 0 | 0 | **0 tok** |
| **Level 1 (Standard)** | 0 | 0 | **0 tok** (optional quick-tier checkpoint 267 tok) |
| **Level 2 (Controlled)** | 2 | 3,991 | **998 tok** (Lite form default) |
| **Level 3 (Release-Critical)** | 5 | 57,249 | **14,313 tok** (full form) |
| *Shared setup, once per project* | 1 | 3,999 | *1,000 tok* |

> **L3 byte correction:** the checklist line adds 72 B, and the L3 byte cell also corrects a stale 56,307 total that could not have produced the published 14,295 tok. Both L3 cells now come from the same measurement (57,249 B / 14,313 tok).

**Controlled work has two record forms, and the Lite form is the Level 2 default.** [`templates/execution-task-record-lite-template.md`](../templates/execution-task-record-lite-template.md) (3,161 B / 790 tok) keeps all 41 validator labels and drops only the fill-in commentary; [`templates/execution-checkpoint-lite-template.md`](../templates/execution-checkpoint-lite-template.md) (830 B / 208 tok) carries the 17-label checkpoint whose evidence stays in the linked Task Record. Together they are 3,991 B / 998 tok, and `Record Form: Lite` is what the validator reads to accept them. The full forms — [`templates/execution-task-record-template.md`](../templates/execution-task-record-template.md) (19,249 B / 4,812 tok) and the Full Tier checkpoint (560 tok) — stay mandatory for Level 3 and are opt-in for Level 2 work that asks for strict evidence; `Record Form: Lite` is refused, and only at Level 3. A Level 2 task that opts into the full forms therefore carries 5,372 tok, which is the figure the fourth revision published as every Level 2 task's default.

**Planning depth is part of the model, not a footnote.** [`workflows/plan.md`](../workflows/plan.md) makes *Minimal Planning* the Level 2 default and stops "without continuing into the full RFC", so a Level 2 task does **not** necessarily produce a specification file. The per-level totals above are therefore the Minimal Planning set — Lite Task Record plus Lite checkpoint at Level 2, full record plus Full Tier checkpoint at Level 3 — and the specification is published as a band that Full Planning adds:

| Level | Minimal Planning (default) | Full Planning (triggering) |
| :--- | ---: | ---: |
| Level 2 | 998 tok | 1,977–6,478 tok |
| Level 3 | 14,313 tok | 15,292–19,793 tok |

Growth from Level 2 to Level 3 is **+13,315 tok (14.3×)** on the Minimal Planning set, because the Lite forms stop at Level 2. There is no ratio against Level 1, because Level 1 has no per-task template surface: [`workflows/checkpoint.md`](../workflows/checkpoint.md) (anchor: `Level 1 (Standard) work updates`) lets Level 1 work "update `docs/STATE.md` or session notes directly without requiring a Task Record file", so its per-task load is the shared tracker already counted once. Three earlier revisions are superseded and recorded here so the correction trail is auditable: the first (L1 3,021 / L2 8,660 / L3 16,479) charged the shared tracker at every level and omitted the Level 2 specification; the second (L2 11,119 / L3 18,938) charged every Level 2 task for a tech spec that Minimal Planning never writes; the third (L2 5,639 / L3 13,458) charged the whole checkpoint template at both levels, although policy gives Level 2 and Level 3 only its Full Tier and reserves the Quick Tier for Level 1; and the fourth (L2 5,372 / L3 13,561) charged every Level 2 task the full record and full checkpoint, before policy defaulted ordinary controlled work to the Lite forms.

**The checkpoint has three shipped forms, and policy names which level gets which.** [`templates/execution-checkpoint-template.md`](../templates/execution-checkpoint-template.md) ships a shared header (476 B / 119 tok), a Quick Tier section (1,069 B / 267 tok) and a Full Tier section (1,763 B / 441 tok); [`templates/execution-checkpoint-lite-template.md`](../templates/execution-checkpoint-lite-template.md) is a separate 830 B / 208 tok file. [`workflows/checkpoint.md`](../workflows/checkpoint.md) gives Level 1 the `quick` tier (anchor: `Requires ten canonical labels`), Level 2 the `lite` form by default (anchor: `17-label Lite form`) and Level 3 the `full` tier (anchor: `Mandatory durable execution gate requiring all 20 canonical checkpoint labels`). The figures above therefore charge **the Lite template (208 tok) to Level 2 and the shared header plus the Full Tier section (2,239 B / 560 tok) to Level 3**, and publish the Quick Tier section on its own (267 tok) as the Level 1 optional artifact. Charging the whole file at every level, as the third revision did, overstates both; charging the full tier at Level 2, as the fourth did, overstates ordinary controlled work. The tier boundaries are read from the template's own headings, never from line numbers, and the script asserts that header + quick + full section equals the whole file, so a restructured template fails the run with `MEASURE_ERROR|TIER_SPLIT` instead of being silently mis-split.

**Which artifact belongs to which level** — membership is a curated reading of policy, not a parse:

| Level | Required per-task template | Policy source |
| :--- | :--- | :--- |
| L2 | `execution-task-record-lite-template.md` (790 tok) and `execution-checkpoint-lite-template.md` (208 tok); the full record (4,812 tok) and Full Tier checkpoint (560 tok) only under opt-in strict evidence; a specification from the family below only under Full Planning | [`workflows/route.md`](../workflows/route.md) (anchor: `Requires a Local Task Record`) — "Requires a Local Task Record at `docs/tasks/<task-id>.md` and formal specification (`pk:plan`, `pk:data`, `pk:auth`, `pk:api`)"; [`workflows/checkpoint.md`](../workflows/checkpoint.md) (anchor: `17-label Lite form`) — the `lite` form at Level 2 and the `full` tier at Level 3, selected by `Record Form`; [`workflows/plan.md`](../workflows/plan.md) (anchor: `Minimal Planning (Level 2 default)`) — Minimal Planning is the default |
| L3 | Level 2 plus `release-checklist.md` (4,161 tok), `release-evaluation-template.md` (3,533 tok), `contract-impact-evidence-template.md` (1,247 tok) | [`workflows/route.md`](../workflows/route.md) (anchor: `Uses full release candidate evaluation`) — "contract impact evidence (`pk:ship`)", release evaluation; [`workflows/route.md`](../workflows/route.md) (anchor: `as supporting references; do not create a new command`) — names `contract-impact-evidence-template.md` and `release-evaluation-template.md` as the supporting references; [`workflows/ship.md`](../workflows/ship.md) (anchor: `Access to`) — the release checklist as a `pk:ship` precondition |

**One required artifact has no shipped template.** [`workflows/review.md`](../workflows/review.md) gives `pk:review` "one durable two-axis report at `docs/reviews/<review-slug>.md`", and no template for it ships in this repository. It is listed as required at Level 2 and Level 3 and reported as `untemplated` with zero measurable bytes — never silently dropped, never estimated. Its absence is why the totals above are a floor on required artifact text, not a complete account of it.

**The Level 2 specification is a family, not one file.** `pk:plan` selects the generic tech spec; `pk:data`, `pk:auth` and `pk:api` select other templates, and a task uses one of them, not all four:

| Sub-trigger | Template | Tokens | L2 total with it |
| :--- | :--- | ---: | ---: |
| `pk:plan` — pinned baseline | `tech-spec-template.md` | 5,480 | **6,478 tok** |
| `pk:data` | `data-model-spec.md` | 1,825 | 2,823 tok |
| `pk:api` | `api-contract-spec.md` | 1,347 | 2,345 tok |
| `pk:auth` | `auth-matrix-template.md` | 979 | 1,977 tok |

The band **1,977–6,478 tok** is the size of the Level 2 template set *when Full Planning adds one specification member*; it is not what every Level 2 task costs, because the default path writes no specification at all. The gate pins the largest member so the recorded baseline never depends on which sub-trigger a given task happened to use.

**Optional artifacts, measured separately** (required only in the condition named): L1 quick-tier checkpoint 267 tok; L2 handoff 978 tok, scope-change 782 tok, and — only under opt-in strict evidence — the full Task Record 4,812 tok and Full Tier checkpoint 560 tok; L3 additionally CI triage 1,603 tok, conditional on a reported CI failure ([`workflows/ship.md`](../workflows/ship.md), anchor: `Evidence-First CI Failure Triage and Release Linkage`), and the QA review checklist 1,581 tok, which is review evidence rather than a per-task record. An L2 task that both hands off and expands scope carries 1,760 tok beyond its required set; one that also opts into the full record forms carries 7,132 tok.

**Provenance and reproduction.** `bash scripts/measure-ceremony-overhead.sh` prints the policy anchors, every artifact line, the shared-setup total, the per-level totals, the specification band, and a provenance line; `scripts/measure-ceremony-overhead.ps1` is its behavioural twin and prints the same lines with the same verdicts. `--strict` / `-Strict` asserts **equality** — not a ceiling — between every published figure and the baseline recorded in the script, and runs in CI as *Assert Ceremony Artifact Baselines* in both the Linux and Windows jobs. Equality is deliberate: growth and reduction both mean a template changed, and every figure published here must be restated in the same commit, so a one-sided gate would let a shrinking template keep a table that has quietly become wrong. Coverage is every figure the gate can derive from a template file — the four per-level totals, the shared setup, **each required artifact on its own**, all four specification variants, all five optional artifacts, and both band endpoints for Level 2 and Level 3. The per-artifact units matter: without them, offsetting drift inside one level cancels out, so adding 400 bytes to `release-evaluation-template.md` while removing 400 from `contract-impact-evidence-template.md` would leave the Level 3 total unchanged and the gate green. With them, both artifacts fail. Padding an `auth-matrix` or a `code-review-checklist` fails too, even though neither appears in a per-level total. A unit with no recorded baseline fails rather than passing unrecorded. The figures this gate does **not** cover are the ones it cannot derive from a file: the growth ratio and the per-sub-trigger "L2 total with it" column are arithmetic over covered units, and the untemplated review report has no bytes to pin. The measurement is deterministic — same tree, same numbers — and uses the repository convention `floor((bytes after CR stripping + 2) / 4)`.

**What the anchors do and do not catch.** Policy names *commands* (`pk:plan`, `pk:ship`), never template filenames, so no parser can derive the artifact list from the text; the selection is curated and documented as such. What the script can assert is that the policy it rests on has not moved: each of the sixteen cited lines is pinned by the SHA-256 of the **whole line**, so rewriting a cited sentence — or appending a requirement to it, as in "…before implementation begins. A Threat Model Record at `docs/threats/<task-id>.md` is also required." — fails the run with `ANCHOR_ERROR|POLICY_DRIFT` instead of leaving a green gate over a stale list. It does **not** catch a requirement added elsewhere in a workflow file, in a different paragraph or a different file: those edits leave every pinned line untouched and the gate green. The artifact list is therefore only as current as the last human reading of the workflows, and this paragraph is the honest statement of that limit rather than a claim of completeness.

> **What these figures are not.** They are the size of the *selected template set* at each level — the text of the artifacts policy makes mandatory. They are not measured task cost, not the cost of filling a record (filling costs generation; reproducing 998 tokens of template is not the same as writing a Task Record), and not the runtime cost of the ceremony. Live per-level overhead — tool calls, elapsed time, model/host identity, human interventions, revision cycles — is **not measured**: this repository captures no host telemetry, so those fields are reported as `not measured` by the script rather than estimated. Representative L0–L3 tasks profiled at three or more runs per level remain the open acceptance criterion on #607; this section does not claim them.

> **Namespace note.** The bare `CEREMONY|` line prefix is reserved by the benchmark task card [`benchmarks/tasks/TASK-BENCH-L1-02.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/tasks/TASK-BENCH-L1-02.md) for `scripts/measure-per-task-tokens.sh`; this measurement emits `CEREMONY_ANCHOR|`, `CEREMONY_ARTIFACT|`, `CEREMONY_SHARED_SETUP|`, `CEREMONY_TOTAL|`, `CEREMONY_SPEC_BAND|`, `CEREMONY_BASELINE|`, and `CEREMONY_PROVENANCE|` so the two never collide.

## 3. Dynamic Per-Task Context Economics & Runtime Benchmarks

PromptKit OS benchmarks both the **static footprint** (1,440 tok Lite, 2,383 tok Balanced) and the **dynamic per-task runtime context**.

By embedding decision-grade Level 0–3 classification directly into the static directive and adopting lazy convention loading (`$KIT_DIR_REL/workflows/<trigger>.md`), agents classify tasks without a mandatory preload of `workflows/route.md` (6,962 tokens at the archived review's source revision `258cf8c`; 10,122 tokens at the current banner anchor). Change A's modeled saving was 6,915 tokens – the 6,962-token route figure less the 47-token modeled directive growth recorded by the landed Change A record (1,882 → 1,929). That saving belongs to the historical baseline; the current end-to-end payloads are measured below and do not reuse it.

**Methodology for per-task table:**
- Historical comparison anchors: `fc98f2f` (after 2+1 profiles) and `c34be80` (before profiles, Balanced only). These SHAs identify historical inputs; they are not the source of the refreshed current values, and neither is the source of the per-task baseline constants below – those trace to the archived 2026-09-12 review at `258cf8c`, which predates both (see **Historical baseline provenance** below).
- Comparison-input fingerprint: base revision `2b6c9e9db5f0b8fe8e54f8e6f7d7eb4bd80b6e40` plus measured-input diff SHA-256 `8f0f0d2313d6ad3b633f9f156cb6f39966cc4728dce836d596f99589d60e454d`, captured on 2026-10-02 for the prior comparison. The digest is reproducible with `git diff --binary 2b6c9e9db5f0b8fe8e54f8e6f7d7eb4bd80b6e40 -- 'workflows/*.md' protocols/code-quality-gate.md templates/agent-directive-template.md templates/agent-directive-lite-template.md templates/tech-spec-template.md templates/release-checklist.md | sha256sum`; it is not the source of the current figures. Per-task values were re-measured 2026-10-12 at `d41cf10a5157351578d0e66b5a9056c10cef1a00` including the #609/#610 changes with `bash scripts/measure-per-task-tokens.sh` (`pk:fix` and `pk:plan` unchanged at 11,320/10,435 and 20,820/19,935; `pk:ship` moved to 17,118/16,233 with the added workflow-link text); the anchor is restated here from the prior `044c557`, whose sentence is superseded for `pk:ship` but preserved as history in the remainder of this paragraph. The anchor is the commit the figures were measured at, and it DOES move when a measured input changes: `60765c3` compressed the trigger descriptions in `templates/agent-directive-template.md`, which is inside the measured-input set, so every Balanced figure moved with it. Re-measuring at the previous anchor `86d4e24` reproduces the superseded numbers (2,475 / 11,454 / 20,954 / 17,228), which is why the anchor is restated rather than left to drift. **A commit that touches only documentation reproduces these figures exactly; any commit touching `workflows/*.md`, `protocols/code-quality-gate.md`, or a measured template must restate this anchor and re-propagate. (The figures are anchored at `d41cf10a5157351578d0e66b5a9056c10cef1a00`; the earlier `6efe91f` and `60765c3` anchors are retained above only as history and no longer reproduce the current values, because the #609/#610 workflow-link edits and the mode-aware notes-ownership correction changed measured inputs.)** The Lite-column payloads (10,435 / 19,935 / 16,233) were re-measured 2026-10-14 with the Lite revision committed in `3f3f86f123f43e962a3c41ddedb26b323184ddc6`; the Balanced columns reproduce at the stated `d41cf10a5157351578d0e66b5a9056c10cef1a00` anchor. The per-task payloads were re-measured again 2026-10-25 at the then-current banner anchor `7fe881586e69906ad07e822b65a342401162ccf2` after the #668 ceremony-vocabulary normalization moved `pk:plan` to 20,817 / 19,932 tok (Balanced / Lite); `pk:fix` and `pk:ship` reproduce unchanged at 11,320 / 10,435 and 17,118 / 16,233 tok. The per-task payloads moved again 2026-10-25 with the doctor six-check enumeration change: the Balanced directive grew to 2,348 tok (9,393 B), moving `pk:fix` to 11,335 / 10,443, `pk:plan` to 20,824 / 19,932, and `pk:ship` to 17,125 / 16,233 tok (Balanced / Lite). The per-task payloads moved once more 2026-11-12 with the untrusted-content directive: the Balanced directive grew to 2,410 tok (9,640 B) and the Lite directive to 1,491 tok (5,962 B), moving `pk:fix` to 11,397 / 10,478, `pk:plan` to 20,886 / 19,967, and `pk:ship` to 17,187 / 16,268 tok (Balanced / Lite). The 2026-11-13 review fixes then extended the same guardrail bullet with a project-config carve-out: the Balanced directive grew to 2,449 tok (9,797 B) and the Lite directive moved to 1,489 tok (5,957 B), moving `pk:fix` to 11,436 / 10,476, `pk:plan` to 20,925 / 19,965, and `pk:ship` to 17,226 / 16,266 tok (Balanced / Lite).
- Historical baseline payload = directive 1,882 + route 6,962 + workflow + gate (old behavior before Change A), plus the same task template where applicable. All constants are per-file `floor(bytes / 4)` values measured at `258cf8c`; the complete decomposition is in **Historical baseline provenance** below.
- Current JIT payload = directive 1,440-2,383 + workflow + gate + relevant task template (route.md is not loaded by default).
- Current Lite vs Balanced static directive sizes: 1,440 vs 2,383 tokens.

### Historical baseline provenance (source revision `258cf8c`)

The three baseline constants in the table below are the **frozen historical loading-policy baseline**, not a current measurement. Their source revision is `258cf8c` (2026-09-13), the scope commit of the archived review in [`docs/token-efficiency-review.md`](./token-efficiency-review.md) (dated 2026-09-12, "measured, not estimated"). Every component reproduces exactly at that revision under the historical convention, so the decomposition is mechanically checkable rather than asserted:

```text
pk:fix   = directive 1,882 + route 6,962 + fix 2,089 + gate 1,928                                         = 12,861
pk:plan  = directive 1,882 + route 6,962 + plan 5,772 + gate 1,928 + context-sync 2,882 + tech-spec 5,240 = 24,666
pk:ship  = directive 1,882 + route 6,962 + ship 8,292 + gate 1,928 + context-sync 2,882 + checklist 2,815 = 24,761
```

The **2,882-token contribution is [`protocols/context-sync.md`](../protocols/context-sync.md)** (11,531 B), which the old progressive-loading policy pulled into both `pk:plan` and `pk:ship`; it is not part of `pk:fix`. `gate` is `protocols/code-quality-gate.md` (1,928 tok), and the two template terms are `templates/tech-spec-template.md` (5,240 tok) and `templates/release-checklist.md` (2,815 tok).

**Two conventions, and they are not the same.** These historical figures are **per-file `floor(bytes / 4)`** over the raw byte count, with no CR stripping: the directive 7,530 B → 1,882, `route.md` 27,850 B → 6,962, `ship.md` 33,168 B → 8,292. The current tooling is **per-file `floor((bytes + 2) / 4)` after stripping CR bytes** (`scripts/measure-tokens.{sh,ps1}`, `scripts/measure-per-task-tokens.{sh,ps1}`). The `+2` rounding term is not cosmetic, so the two are not interchangeable: the same `258cf8c` directive reads 1,882 historically and 1,883 currently, and `route.md` read 9,473 raw against a 9,474 tool report at the 2026-10-02 comparison revision (the current figure is 10,122 tok at the banner anchor). Baseline constants are therefore stated under the historical convention while current payloads are summed under the current one.

**Three different things, kept distinct:**

- the **archived review** – [`docs/token-efficiency-review.md`](./token-efficiency-review.md), archived 2026-09-14 and scoped to `258cf8c`: an analysis with recommendations, preserved for provenance and never re-measured;
- the **historical baseline** – the frozen constants above, a fixed denominator that does not move when the source tree changes; and
- the **current JIT measurements** – the payload columns and percent reductions, recomputed from the checked-out tree on every run.

`fc98f2f` and `c34be80` anchor the *historical profile comparison* named above. Measured at `fc98f2f`, the directive is 2,075 tok and `route.md` is 6,916 tok under the historical convention: a different tree, and not the source of this baseline.

### Measured Per-Task Context Breakdown (bytes / 4 convention, after Change A + B):

| Workflow Path | Task Type & Loaded Scope | Baseline Payload (before A) | PromptKit OS JIT Payload (Balanced) | PromptKit OS JIT Payload (Lite) | Context Reduction vs Baseline |
| :--- | :--- | :---: | :---: | :---: | :---: |
| **`pk:fix`** | Localized bug fix (Directive + `fix.md` + `code-quality-gate.md`) | 12,861 tok | **11,722 tok** | **10,779 tok** | **-9% Balanced, -16% Lite (-1,139 to -2,082 tok)** |
| **`pk:plan`** | Controlled feature planning (Directive + `plan.md` + `tech-spec` + `gate`) | 24,666 tok | **21,960 tok** | **21,017 tok** | **-11% Balanced, -15% Lite (-2,706 to -3,649 tok)** |
| **`pk:ship`** | Release candidate & verification (Directive + `ship.md` + `code-quality-gate.md` + release checklist) | 24,761 tok | **21,559 tok** | **20,616 tok** | **-13% Balanced, -17% Lite (-3,202 to -4,145 tok)** |

> **How to read the comparison table.** The **numerator** (the Balanced and Lite JIT payload columns, and the percentages derived from them) is a **current deterministic sum** of the selected instruction-file payloads – current directive + workflow + `code-quality-gate.md` + the relevant task template, measured from the checked-out tree. The **denominator** (`Baseline Payload (before A)`: 12,861 / 24,666 / 24,761 tok) is the **fixed historical loading-policy baseline** at `258cf8c` documented above. Each published percentage therefore means **current modeled payload against that frozen historical baseline**. It is **not** a freshly measured contemporaneous baseline, **not** total session-token usage, and **not** measured inference cost or a development-speed improvement. The six absolute payload figures (Balanced 11,722 / 21,960 / 21,559; Lite 10,779 / 21,017 / 20,616 tok) are current measurements; only the denominator is frozen.

> **Budget headroom: the binding constraint was relieved by description compression, not by raising the cap.** The Balanced static directive grew 2,350 tok (#503) → 2,401 tok (#531) → 2,475 tok (#527–#530), leaving **25 tokens of a 2,500 cap** — roughly one rule short of the ~70-75 tokens a new governance or recovery rule costs. Compressing the 26 `pk:` trigger *descriptions* in `templates/agent-directive-template.md` (names and aliases untouched, so discoverability is unchanged) brought the directive to **2,287 tok — 213 tokens of headroom**. The install-time engine stamp then cost 25 tok; the #547 `pk:doctor` trigger line then added 29 tok, the 2026-10-25 doctor six-check enumeration swap added 7 tok, the 2026-11-12 untrusted-content directive added 62 tok, the 2026-11-13 review fixes added 39 tok, and the 2026-11-13 third-review fixes added another 39 tok, so before #788 it sat at **2,488 tok — 12 tokens of headroom**, roughly one rule of room. The #788 headroom trim then removed 79 tok, so it now sits at **2,383 tok — 117 tokens under the unchanged 2,500 cap**. The 2,500 cap was **not** raised. Lite sat at 1,482 of 1,500 (18 headroom) before the same trim and now sits at **1,440 tok — 60 under its unchanged 1,500 cap**. The lesson generalizes: the trigger catalog was carrying ~425 tok of prose that restated what each workflow file already says, and the names alone are cheap. When a rule no longer fits, extract the *detail* to a lazy-loaded protocol and leave a pointer — the pattern #526 and #529 already use — before reaching for the cap. Do not absorb this by silently raising the cap.
>
> **Per-task savings are eroding, and the table above does not show it.** The comparison baseline is a fixed historical constant, so every payload addition shows up as a smaller reduction: `pk:fix` has moved 24% → 9% Balanced on the current `main` baseline (9,785 → 11,722 tok). Most of that erosion is contract text, not overhead regression — the #528 detour discipline in `workflows/fix.md` (+812 tok) and the #530 aggregate round budget in `protocols/code-quality-gate.md` (+783 tok, loaded by all three measured tasks). Compression works in the other direction too: #536 removed 188 tok of trigger-description prose from the directive, which is why all three Balanced payloads dropped by exactly 188 tok and the reductions ticked back up one point each. The absolute figures remain honest and reproducible; read the trend, not only the endpoint, when judging whether a payload change is acceptable.

### Baseline Methodology Decision

**Decision: retain the frozen historical baseline with explicit provenance and scope.**

The alternative considered was replacing the 12,861 / 24,666 / 24,761 denominator with a reconstructed modern counterfactual: re-deriving what the old loading policy would have cost against today's larger workflow files. That was rejected, because a reconstruction models a run that never happened, while the frozen constants are an **observed measurement of a real tree at a named revision**. The two are not equivalent, and publishing a reconstructed denominator would present a model as though it were a measurement. The reductions such a counterfactual model produces are consequently **not** measured current improvements, and they are not published as current results here. Keeping the observed baseline also keeps the trend legible: because the denominator is fixed, a rising payload cannot be masked by a denominator that rises with it.

**Revisit trigger:** reconsider a new baseline only when an equivalent, reproducible and clearly defined comparison can be established – one measured from a named, reachable revision, reproducible by a documented command, and comparable in scope to the current payload definition. Until then the frozen baseline stands, with its scope stated here rather than implied. This decision adds no second denominator and no new CI gate.

### Planning-Intake Cost: One-Time Premium, Zero Steady State

The intake wave adds a bounded one-time cost and no steady-state cost (measured at `db4da7c`, `bytes/4` convention, reproducible via `wc -c protocols/discovery-intake.md workflows/plan.md`):

| Intake cost item | Measurement | Tokens |
| :--- | :--- | ---: |
| `protocols/discovery-intake.md` (12,635 B, lazy-loaded only while intake is incomplete) | new file | 3,159 |
| `workflows/plan.md` Step 0 preflight growth (22,660 → 25,835 B) | +3,175 B | +794 |
| **One-time premium total** | | **~3,953** |
| **Steady state after intake closes** (`complete` or `legacy-partial`) | protocol unloaded | **0 additional** |

### Key Runtime Efficiencies:
1. **Time-to-First-Action (TTFA)**: Eliminates 1 full tool-reading turn on Turn 1 (no longer loads `route.md` 6,962 tok to discover Level 0 is zero overhead), saving modeled latency on every interaction. Measured via Turn 1 file reads before/after Change A.
2. **Context Window Endurance**: Chat conversations maintain high attention reasoning for longer durations (modeled at additional turns) before reaching compaction thresholds (parent thread saves ~98.7% via subagent delegation, see §4).
3. **Pure Host Isolation**: Repository-internal governance (e.g. `docs/internal/release-evaluation.md`) is decoupled from consumer workflows, keeping `ship.md` lean (~6,730 tokens vs 8,292 before extraction; ~4,627 at the time of extraction).

---

## 4. Subagent Context Preservation Mechanics

In complex multi-file tasks (code reviews, multi-package monorepo scans, architecture spikes), dumping raw search results or multi-file contents into the primary conversation window causes severe context window bloat and attention degradation.

PromptKit OS enforces strict **Subagent Delegation with Compact Synthesis** ([`protocols/subagent-delegation.md`](../protocols/subagent-delegation.md)):

```text
[Main Thread] ──(Delegates Scan)──> [Subagent Context]
                                          │
                                     Reads 15 files & tool traces
                                     (~20,000 raw tokens)
                                          │
[Main Thread] <──(5-15 line report)───────┘
  Consumes only ~250 tokens
```

### Mathematical Context Efficiency
- **Raw File Inspection in Main Context**: 15 source files @ 1,300 tokens/file = **~19,500 tokens** added to permanent conversational history.
- **Subagent Delegation**: Subagent absorbs the 19,500 token traversal in an isolated thread and emits an indexed, 12-line synthesized finding with line references = **~250 tokens** returned to main thread.
- **Effective Context Window Preservation**: **~98.7% reduction in parent-thread context payload**. *Note: This preserves parent working memory and reasoning attention; it does not imply an equivalent reduction in total model tokens consumed across both threads combined.*

---

## 5. Engineering ROI & Regressions Prevention

Beyond token counts, PromptKit's structured protocols deliver qualitative engineering improvements:

### 1. Stopping Speculative Guess-and-Patch Loops (`pk:debug`)
- **Unstructured Debugging**: AI repeatedly modifies speculative code without a reproduction mechanism, resulting in 4–8 iterative failure turns (~8,000–15,000 tokens) and broken regressions.
- **PromptKit Protocol**: Mandates building a sub-3-second deterministic reproduction test before writing application patches. Zero code is modified until the failure hypothesis is proven.

### 2. Eliminating Single-Step Destructive Migrations (`pk:data` / `pk:ship`)
- **Unstructured Database Changes**: Direct `DROP COLUMN` or column renaming causing downtime or breaking rolling deployment pods.
- **PromptKit Protocol**: Strict Expand-Contract phased migrations for live or compatibility-sensitive data (add additive column -> backfill -> switch reads -> deprecate -> drop in separate release; one-shot/disposable/pre-deployment may skip with rationale).

### 3. Preventing Session Amnesia (`pk:checkpoint`)
- **Unstructured Multi-Turn Drift**: After 30 turns, LLM forgets locked architectural decisions.
- **PromptKit Protocol**: Compresses state into git-tracked `docs/STATE.md` and generates fresh-session handover prompts intended to mitigate context-loss regressions.

---

## 6. Architectural Comparison: PromptKit OS vs. Autonomous Multi-Agent Swarms

While autonomous multi-agent looping frameworks attempt to solve software engineering via unmonitored background sub-agent loops and complex runtime daemons, they introduce significant token multipliers, harness complexity, and context exhaustion risks.

| Architectural Dimension | PromptKit OS (Disciplined Pairing OS) | Autonomous Multi-Agent Swarms |
| :--- | :--- | :--- |
| **Execution Model** | **Human-in-the-Loop Pairing**: AI proposes, verifies against Gherkin AC, and human reviews/commits. | **Autonomous Looping**: Agents iterate in unmonitored background loops until stopped or timed out. |
| **Token Footprint** | **Lean 1x Baseline**: Just-In-Time filesystem loading (measured token overhead vs monolithic). Unused workflows consume 0 tokens. | **Additional Model Calls**: Multi-agent pipelines (research $\rightarrow$ planning $\rightarrow$ execution waves) introduce additional model calls and aggregate token overhead proportional to pipeline depth and context size. |
| **State Persistence** | **Git-Tracked Plain Markdown**: `docs/STATE.md` and `docs/tasks/` survive session resets and IDE restarts. | **Hidden Local Cache Directories**: Prone to lock-file race conditions and uncommitted state drift. |
| **Context Degradation** | **Proactive Reset Cadence**: `pk:checkpoint` flushes state before context window limits cause attention degradation. | **Exhaustion Vulnerability**: Looping pipelines frequently drive model working memory to limits before persisting state. |
| **Quality & Done-Gates** | **Enforced Verifiable Gates**: Strict Milestone Git Boundaries, automated secret scans, and test verification proof. | **Timeout Heuristics**: Fragile duration or turn heuristics that can stall or abort long-running tasks. |
| **Infrastructure & Lock-In** | **Zero Binaries or Daemons**: Pure markdown protocols running in any AI host without background processes. | **High Complexity Tax**: Requires dedicated runtime adapters, orchestrators, and daemon dependencies. |
| **Secret Hygiene** | **Intended Safeguard**: Enforces `.env.example` templates and aims to block secrets from chat and CLI history. | **Vulnerable**: Unmonitored subagents frequently leak credentials into shell execution history. |

---

## 7. Resource Optimization: Matching Model Tier to Ceremony Level

In addition to static prompt JIT loading, PromptKit OS provides significant token cost savings through **Adaptive Ceremony Model Tiering** ([`workflows/route.md`](../workflows/route.md)):

```
┌─────────────────────────────────────────────────────────────────────────┐
│              CEREMONY-TO-MODEL TIER RESOURCE MAPPING                    │
├─────────────────────────────────────────────────────────────────────────┤
│ Level 0 (Direct / Typos)    ──► Economy Tier (Gemini Flash, Haiku)      │
│ Level 1 (Standard Feature)  ──► Balanced Tier (Sonnet, Flash-High)     │
│ Level 2 (Controlled Schema) ──► Frontier Reasoning Tier (Pro, o3-mini)  │
│ Level 3 (Release-Critical)  ──► Max Reasoning Tier (Opus, o1)           │
└─────────────────────────────────────────────────────────────────────────┘
```

- **Avoid Flagship Burn on L0 Tasks**: Standard coding assistants frequently waste expensive flagship reasoning tokens on basic single-line formatting, regex syntax checks, or documentation typo fixes. Routing Level 0 tasks to economy models reduces token spend significantly on daily ad-hoc queries.
- **Avoid Reasoning Failures on Hard Tasks**: Conversely, under-powering database migrations (Expand-Contract) or authentication boundary redesigns with lightweight models causes expensive defect repair loops. Deploying deep reasoning models exclusively on Level 2/3 work provides a verification standard for intended zero-downtime safety while keeping total aggregate token budgets lean.

---

## 8. Turbo Protocol Economics — Measured Bounds & Decision (Issue #145)

**Measurement provenance:** `bash scripts/measure-turbo-overhead.sh` (deterministic static analysis, bytes/4). Turbo is a **documentation protocol**, not a runtime engine — there is no installed binary to profile. This section measures the *protocol's* fan-out token budget; actual host behavior varies with subagent implementation. "Time saved" figures are **structural upper bounds**, not empirical seconds.

**Model.** A Turbo branch runs in a fresh context. Beyond the first branch, each parallel lane costs either a directive reload + 250-tok synthesis return (lower bound) or a full task-path context reload (upper bound).

**Measured (banner anchor, directive 2,383 tok; re-baselined 2026-12-11 for #902, re-baselined 2026-12-09 for #900, re-baselined 2026-12-02 for #855, itself re-baselined 2026-11-30 for #829–#831, re-baselined 2026-11-28 for #823–#825 from 2,404 tok, earlier re-baselined 2026-11-26 for #788 from `43cb101` at 2,488 tok, itself re-baselined 2026-11-22 from `76e3168` at 2,496 tok):**

| Task path | Balanced tok | Turbo tok (lower–upper) | Multiplier | Time saved (bound) | Fan-out anchor |
| :--- | ---: | :--- | :--- | :--- | :--- |
| `pk:fix` | 11,722 | 11,722–11,722 | **1.00x** | 0% (single-thread) | `route.md` Tier-3 offload only |
| `pk:plan` | 21,960 | 24,593–44,170 | **1.12x–2.01x** | ≤50% of spike segment | Delegation Pattern A (k=2) |
| `pk:ship` | 21,559 | 24,192–43,368 | **1.12x–2.01x** | ≤50% of QA segment | Pattern B (k=2) + Pattern C verifier |

> **These cells are generated, not transcribed.** Every figure above is the literal output of `bash scripts/measure-turbo-overhead.sh` at the stated anchor, and the Balanced column agrees with the §3 per-task table (`11,722 / 21,960 / 21,559`). Only the Balanced column is re-checked on every suite run; the Turbo ranges and Multiplier are restated from the same script output at the anchor. The previous revision of this table was **not reproducible from the script at its own stated anchor**: at `76e3168` the script printed `pk:plan` **15,539** against a published **16,225**, and at `a21ed56` — the commit that wrote those cells — it printed `6,778 / 16,333 / 11,879` against a published `6,722 / 16,225 / 11,879`. The `pk:plan` cell was never a measurement. The cause is a gate gap rather than a typo: `--strict` compares only the *multiplier* against the `1.00–2.60x` claim window and never reads the absolute cells, so a hand-edited Balanced column could not fail the build. This is the first revision of the table whose every cell can be regenerated from the script at the anchor it names.

**Decision (per #145 threshold rule):** **KEEP Turbo experimental — do not promote, do not remove.** Measured overhead tops out near **2x**, materially below the "3-5x" band previously advertised, and the structural time benefit caps at ~50% of only the parallelizable segment. Promotion would require real multi-host wall-clock evidence that a documentation protocol cannot produce; removal would discard a genuinely useful (≤2x) pattern for greenfield spikes. All shipped "3-5x" claims were corrected in this change to "up to ~2x measured" and the claim window is now CI-gated (`--strict`, 1.00–2.60x): widening fan-out without re-baselining this section fails the build.

**Revisit trigger (per #213):** this verdict expires on the earlier of (a) multi-host wall-clock evidence for promotion being presented, or (b) the next minor version release. On expiry, record a new dated verdict entry (promote / keep / remove with rationale and disconfirming evidence) and re-arm this trigger — experimental status never persists by silence.

**2026-10-02 re-confirmation (v1.10.1):** KEEP Turbo experimental. The previous trigger window closed with no multi-host evidence presented; trigger re-armed to the next minor release.

**2026-10-25 re-confirmation (v2.0.1, closing the lapsed v1.11.0 / v2.0.0 / v2.0.1 windows):** KEEP Turbo experimental. The intervening minor and major windows closed with no multi-host wall-clock evidence presented and no change to the measured fan-out patterns; the CI-gated claim window (1.00–2.60x) still bounds every shipped figure. The missed re-arm at v1.11.0 is a recording lapse, not a silent promotion — this entry restores the dated-verdict discipline. Trigger re-armed to the next minor release.

**2026-11-22 re-confirmation (v2.4.0, closing the lapsed v2.1.0 / v2.2.0 / v2.3.0 / v2.4.0 windows):** KEEP Turbo experimental. Four minor releases shipped inside this window — 2.1.0 (2026-11-07), 2.2.0 (2026-11-12), 2.3.0 (2026-11-15), 2.4.0 (2026-11-21) — and the verdict was not re-armed at any of them, so this entry closes all four. The evidence basis is the same three-part test the prior entries used, re-run rather than assumed: **(a) no promotion evidence.** No multi-host wall-clock measurement of Turbo fan-out was presented in the window. `git log --since=2026-10-25` over `docs/TURBO-WAVES-GUIDE.md`, `docs/tasks/TASK-2026-09-19-turbo-benchmark.md`, `scripts/measure-turbo-overhead.sh` and this file returns only anchor restatements and unrelated work, and `CHANGELOG.md` carries no Turbo entry since the 2026-10-25 re-confirmation. The `benchmarks/runs/2026-10-31-*` batches are whole-kit A/B arm comparisons, not fan-out wall-clock evidence, so they do not satisfy trigger (a). **(b) the claim window still holds.** `bash scripts/measure-turbo-overhead.sh --strict` at `43cb101` exits 0 with `STRICT|plan|2.01|claim-window 1.00-2.60|PASS` and `STRICT|ship|2.01|…|PASS`; the measured multipliers are `1.12x–2.01x` (plan) and `1.15x–2.01x` (ship), both inside the window, and the fan-out anchors are unchanged (Pattern A k=2; Pattern B k=2 + Pattern C verifier; `pk:fix` single-thread). **(c) the safety invariant still holds.** AC-3 passes against 3 shipped sources. The table above was re-baselined in the same change, because a re-confirmation that cites cells the script cannot reproduce would repeat the defect this entry exists to prevent — see the provenance note under it. The table was re-baselined once more for #788 (2026-11-26): the Balanced column is now 11,391 / 21,424 / 17,224 and the ship multiplier bound is 1.15x–2.01x, still inside the claim window, so the verdict and the trigger are unchanged. It was re-baselined again for #823–#825 (2026-11-28): the Balanced column is 11,396 / 21,432 / 17,229 and the ship multiplier bound is 1.15x–2.01x, still inside the claim window, so the verdict and the trigger are unchanged. It was re-baselined once more for #829–#831 (2026-11-30): the Balanced column is 11,396 / 21,432 / 18,231 and the ship multiplier bound is 1.15x–2.01x, still inside the claim window, so the verdict and the trigger are unchanged. It has been re-baselined again for #884 and its PR #890 review fixes, #897, #903, and the #898 waiver work (2026-12-08): the Balanced column is 11,722 / 21,483 / 21,361 and the ship multiplier bound is 1.12x–2.01x, still inside the claim window, so the verdict and the trigger are unchanged.

**Safety invariant (AC-3, grep-asserted by the script):** Turbo never removes the human Level-3 approval requirement for releases, tags, deployments, or rollback, in any shipped surface.

---

## 9. Proxy Validation: `bytes/4` vs Real Tokenizers (Issue #194)

The figures in this section use the `bytes/4` proxy. Issue #194 validated that convention against real tokenizers without replacing it; `bytes/4` remained the gated convention and the validation did not change the published figures at that time.

> [!IMPORTANT]
> This section is **not wired into CI** — `scripts/measure-tokenizer-delta.sh` exits 0 and prints `SKIPPED` when `tiktoken` is unavailable, so no CI job fails when these rows go stale. That is a deliberate trade (the check needs network-free BPE data and CI must stay offline-deterministic), but it means staleness is caught by review, not by a gate. `--strict` turns the rows into a failing gate when `tiktoken` is present, which is how #788 verified both directives after the trim; it still prints `SKIPPED` and exits 0 when the module is absent. Re-run it in the same change that touches a measured input, and treat a stale row here as a documentation defect. See `CONTRIBUTING.md` item 4.

**Current measurement:** Re-measured 2026-11-28 at the banner anchor for #823–#825 with `tiktoken 0.14.0`. Both directive rows moved (Balanced 2,404/2,411/2,401 → 2,409/2,429/2,418; Lite 1,415/1,449/1,448 → 1,431/1,475/1,474), as did `plan.md` (8,143/6,676/6,660 → 8,146/6,686/6,670) and `route.md` (9,757/8,501/8,469 → 9,816/8,555/8,523); `fix.md`, `ship.md`, and `protocols/discovery-intake.md` were unchanged. Re-measured again 2026-12-02 for #848/#849: the directive's halt sentence is byte-neutral under the proxy (2,409) but moves the encoded rows 2,429/2,418 → 2,424/2,413, while the other six rows are unchanged. Later the same day, #855 moved the directive rows to 2,383 proxy / 2,393 `cl100k_base` / 2,384 `o200k_base` (Balanced) and 1,440 / 1,469 / 1,469 (Lite); the other six rows are again unchanged. Re-measured 2026-12-09 at the `460a9b5` anchor for #898: `plan.md`, `route.md`, `fix.md`, and `ship.md` are restated from the live strict measurer, while both directive rows and `protocols/discovery-intake.md` are unchanged. Re-measured 2026-12-09 at the `91121d5` anchor for #900: `plan.md` (8,158/6,693/6,679 → 8,635/7,103/7,093) and `ship.md` (9,373/7,775/7,799 → 9,503/7,896/7,920) are restated from the live strict measurer, while both directive rows, `route.md`, `fix.md`, and `protocols/discovery-intake.md` are unchanged. Earlier re-measurements and the rows that moved in each are tabulated in §11.

**Provenance:** `tiktoken 0.14.0`, encodings `cl100k_base` + `o200k_base`; the rows above are regenerated from the checked-out tree by `bash scripts/measure-tokenizer-delta.sh --strict` (offline-safe: prints `SKIPPED` and exits 0 without the module). RATIO = CL100K / BYTES4. Validation only — `bytes/4` remains the gated convention, and this table fails the build only when `--strict` runs with `tiktoken` installed.

| File | BYTES4 | CL100K | O200K | RATIO |
| :--- | ---: | ---: | ---: | ---: |
| `templates/agent-directive-template.md` | 2,383 | 2,393 | 2,384 | 1.004 |
| `templates/agent-directive-lite-template.md` | 1,440 | 1,469 | 1,469 | 1.020 |
| `workflows/plan.md` | 8,635 | 7,103 | 7,093 | 0.823 |
| `workflows/route.md` | 10,122 | 8,797 | 8,770 | 0.869 |
| `workflows/fix.md` | 3,877 | 3,327 | 3,319 | 0.858 |
| `workflows/ship.md` | 9,503 | 7,896 | 7,920 | 0.831 |
| `protocols/discovery-intake.md` | 6,180 | 5,458 | 5,415 | 0.883 |

**Verdict (published as measured):**

- **The gates bound the `bytes/4` proxy, not a tokenizer.** The Balanced directive reads ~0.4% low against `cl100k_base` (2,383 proxy vs 2,393 actual) and Lite ~2.0% low (1,440 vs 1,469). `scripts/measure-tokens.sh` compares `(bytes + 2) / 4` against the 2,425/1,450 ceilings and never invokes a tokenizer, so the ceilings are proxy bounds set below the published 2,500/1,500 caps: the proxy cannot pass while a real encoding overruns. Before #788 the Lite directive passed its 1,500 gate at 1,482 proxy while measuring 1,529 `cl100k_base` tokens, 29 over the cap in that encoding; the headroom trim closed that gap, and both directives now clear their caps in both encodings. Read the gate as "the proxy is under budget", not as "the real token count is under budget".
- **Workflow/protocol figures are conservative.** The proxy overstates real counts by ~13–22% (whitespace, table padding, comments). Published per-task payloads are upper bounds — real costs are lower.
- **Relative savings hold approximately.** Both sides of each reduction ratio were measured in the same convention, so the overstatement largely cancels; absolute tok figures should be read as conservative estimates.
- **Encodings agree.** `cl100k_base` vs `o200k_base` differ by ≤1% on every file (max observed 0.79%) — no per-host restatement is warranted from this data.

---

## 10. Empirical Runtime Economics: The Cost Per Accepted Change (CPAC) Framework (Issue #279)

While sections 1–9 measure the **static and dynamic instruction footprint** of PromptKit OS, the **Cost Per Accepted Change (CPAC)** framework measures real-world economic efficiency during active iterative development.

Unconstrained AI coding agents often appear cheap on turn 1, but incur massive economic waste through the **rework spiral**:
1. Unbounded file searches reading 20+ files across the repo.
2. Formulating incorrect framework or architectural assumptions.
3. Repeated compilation failures, broken tests, and hallucinated API corrections.
4. Violating non-negotiable security or concurrency invariants that require expensive senior human developer triage.

PromptKit OS bounds this waste by coupling JIT Stack Playbooks (`docs/stacks/`), Contract Boundary Recipes (`docs/recipes/`), and the Evidence-Gated Verification Matrix (`protocols/telemetry-cards.md`).

For full mathematical definitions, pricing constants, and the A/B evaluation protocol:
- [`BENCHMARK-METHODOLOGY.md`](./BENCHMARK-METHODOLOGY.md) — Formal CPAC mathematical model and telemetry schema.
- [`specs/SPEC-empirical-benchmark.md`](./specs/SPEC-empirical-benchmark.md) — Multi-ecosystem benchmark scenarios (`WEB-01`, `SYS-02`, `DATA-03`).
- [`../scripts/measure-cpac.sh`](../scripts/measure-cpac.sh) — CPAC formula self-tests, a `--demo`
  SIMULATED demonstration scorecard, and measured scoring of a §5 telemetry record
  (extracted from a Command Code session transcript by `scripts/extract-commandcode-telemetry.sh`;
  invalid records exit `2`). An empirical CPAC result additionally requires records from real
  accepted sessions — the fixtures and self-tests verify mechanics, not outcomes.
- [`../benchmarks/README.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/README.md) — the A/B benchmark harness: frozen task
  specs with rubrics, the paired-run protocol over headless Command Code (PromptKit directive vs
  bare), blind grading, and per-arm aggregation through the §5 pipeline.
- [`../benchmarks/runs/2026-10-26-phase3-deepseek-v4.1-flash/README.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/runs/2026-10-26-phase3-deepseek-v4.1-flash/README.md) — the first published live batch (2026-10-26): 3 tasks × 2 arms × 1 repeat on `deepseek/deepseek-v4.1-flash`; all six runs accepted, with a higher token/CPAC mean for the PromptKit arm and both L2 sessions at the 900-second cap. Six sessions, one model, single-reviewer grading; the two L0 verify packets leaked run paths before the harness scrub, so the L0 grade is reported as only partially blind. Raw transcripts stay local; the key is withheld but derivable from the published stripped diffs. Directional evidence only.
- [`../benchmarks/runs/2026-10-31-phase3b-deepseek-v4.1-flash/README.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/runs/2026-10-31-phase3b-deepseek-v4.1-flash/README.md) — the second published live batch (2026-10-31): 6 tasks × 2 arms × 3 repeats on `deepseek/deepseek-v4.1-flash`, 36 of 36 runs accepted on a sheet the coding agent graded blind. Under §4 that machine grade is a secondary consistency check, not human acceptance, and each §5 record states it (`"grading": {"grader": "machine", "human_accepted": false}`). L1+ median ratios are 1.075 tokens and 1.115 CPAC with a task-cluster interval of 0.869–1.375 tokens; both arms solved every task on every repeat, so the batch measures cost and non-inferiority only and the outcome is Inconclusive. Directional evidence only.
- [`../benchmarks/runs/2026-10-31-phase3c-batch-deepseek-v4.1-flash/README.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/runs/2026-10-31-phase3c-batch-deepseek-v4.1-flash/README.md) — the third batch (2026-10-31), **outcome Tradeoff**: 10 discriminating cards × 2 arms × 3 repeats on a purpose-built seed, 60 primary sessions in 62 minutes for $0.55 reported cost, 59 clean exits with one provider abort retained in the denominator. 48 of 60 packets cleared their frozen rubrics — `promptkit_os` 26 of 30 runs accepted against 22 of 30 for `bare` — at a token-ratio median of 1.115. The pre-registered rule left open whether the cost bar meant both ratios above 1.05 or either; **Amendment A** settles it on the ITT token ratio alone, which makes the outcome **Tradeoff** and opens Phase 4. The primary sheet's first pass was performed by an agent under the owner's authorization, which its grading record states in full — cite it as owner-authorized agent grading, not as an independent human review. A second read of 30 of 60 packets matched the primary sheet 30/30 with no disagreements, but ran in a fresh session of the generating model's family, so it is not an independent review; the §5 records were re-extracted with `--graded-by human` on 2026-11-01, so all 60 read `grader: human` with `human_accepted` true for the 48 accepted packets. The pre-registered slate and decision rule live in [`../benchmarks/PHASE-3C-DESIGN.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/PHASE-3C-DESIGN.md).
- **Calibration runs (not evidence):** the 12-session Phase 3b calibration ([`CALIBRATION.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/runs/2026-10-31-phase3b-calibration-1repeat/CALIBRATION.md)) and the six-session Phase 3c calibration ([`CALIBRATION.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/benchmarks/runs/2026-10-31-phase3c-calibration-1repeat/CALIBRATION.md)) are retained beside the batches with the same per-run packet files. Both are ungraded, were never unblinded, and do not enter either batch's denominator.

---

## 11. Measurement Provenance History

The banner at the top of this file is deliberately short: it names the current anchor and points here. Until #788 it carried the entire accretion chain inline — more than 15 KB on one line — which made the single line the provenance guard parses the largest paragraph in the document. The record is preserved below as tables. Every anchor resolves in this clone; the guard checks clone-resolvability and measured-input drift, deliberately not ancestry, so a squash-merged PR-branch commit is a legitimate anchor.

**Banner contract.** The guard reads the first backticked SHA after `Current measurements:**` on the banner line, requires it to resolve to a commit, and requires `git diff --name-only <anchor> HEAD` over the measured inputs to be empty. Keep that shape when editing the banner. A commit cannot contain its own SHA, which is why the documentation-only commit that follows an implementation commit restates the anchor to it.

### 11.1 Committed measurement anchors

| Date | Anchor | Change | Figures it moved |
| :--- | :--- | :--- | :--- |
| 2026-12-11 | `92a9194` | Issue #902 audit pass: scopes the closeout claim to the `state-freshness` row, states that a file over either guard is `STALE` even when near the other, adds W16 mixed-boundary fixtures in both doctor suites, and records the L3 byte correction | full set 142,534 → 142,685 tok (+151); core-six 38,387 → 38,428; `pk:ship` 21,541/20,598 → 21,559/20,616; `pk:ship` Turbo 24,174–43,332 → 24,192–43,368; L3 ceremony (14,313), `pk:fix`, and `pk:plan` unchanged |
| 2026-12-11 | `b26bc3f` | Issue #902 state near-limit warning: both doctor twins emit advisory `WARN(near guard)` at 90%-100% of either `docs/STATE.md` size guard with exact `tokens`/`lines` headroom and a `pk:checkpoint` hint, keep commit-staleness precedence (`STALE(+n)` / `STALE(bloat: ...+n)`), warn with an unverified-staleness disclosure when git history is unavailable, pass through `--json`, suppress under `state-guard: off`/`disabled`, and stay read-only; doctor/ship/checkpoint/checklist docs and both fixture suites cover the contract | full set 142,118 → 142,534 tok (+416); `pk:ship` 21,491/20,548 → 21,541/20,598; `pk:ship` Turbo 24,124–43,232 → 24,174–43,332; L3 ceremony 14,295 → 14,313 (band 15,274–19,775 → 15,292–19,793); release checklist 4,143 → 4,161; directives (2,383/1,440), `pk:fix` (11,722/10,779), and `pk:plan` (21,960/21,017) unchanged; `workflows/doctor.md`, `workflows/ship.md`, and `workflows/checkpoint.md` are the moved inputs, which also move core-six to 38,387 |
| 2026-12-10 | `0bd257a` | Issue #901 courier tarball identity: courier writes `.promptkit/engine.json` atomically (fresh install and `--update`, after `extract()`) with the verified tarball digest; both doctor twins report `engine-identity` (provenance-only Option A) and `manifest-hash-verified` is clarified as consumer release-asset verification | full set 141,673 → 142,118 tok (+445); directives (2,383/1,440), core-six (38,334), and all other measured inputs unchanged (`workflows/doctor.md` is the only moved input) |
| 2026-12-10 | `4e4ac37` | PR #906 final review fixes for issue #899: Bash watchdog fallback hardening (timer subprocess terminated on early exit; timeout signals the whole child process tree, TERM then KILL after 5s; GNU timeout/gtimeout behavior preserved;  forces the fallback in tests, R25 asserts slow and fast calls leave no watchdog or mock child behind) and CI time-budget correction (max 7 sequential  calls, 30s default per-call timeout, 5s kill grace, so the GitHub-stage worst case is  = 245s at default; a 120-second CI step minimum no longer claims to cover it) | full set 141,534 → 141,673 tok (+139); directives (2,383/1,440), core-six (38,334),  (11,722/10,779),  (21,960/21,017),  (21,491/20,548), Turbo ranges 24,593–44,170 / 24,124–43,232, L3 ceremony (14,295), the release checklist (4,143), SETUP (1,000), and Level 2 (998) unchanged; §3, §8, and §9 unchanged (only  moved) |
| 2026-12-09 | `b79751c` | Issue #899 offline switch scoping: `PK_DOCTOR_OFFLINE=1` applies offline mode only to an explicit `--release`/`-Release` run; env alone stays in normal health mode (and `--fix` does not exit 2), tests R21/R22 cover both, and comments/docs are corrected | full set 141,490 → 141,534 tok (+44); directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), `pk:plan` (21,960/21,017), `pk:ship` (21,491/20,548), Turbo ranges 24,593–44,170 / 24,124–43,232, L3 ceremony (14,295), the release checklist (4,143), SETUP (1,000), and Level 2 (998) unchanged; §3, §8, and §9 unchanged (only `workflows/doctor.md` moved) |
| 2026-12-09 | `fb64b4d` | Issue #899 observable, bounded `pk:doctor --release`: explicit `--offline`/`-Offline` and `PK_DOCTOR_OFFLINE=1` (local surfaces only, `github_release=SKIP(network)`, forced `INCOMPLETE` exit 1), per-call `PK_DOCTOR_GH_TIMEOUT` with stage-specific `UNAVAILABLE`, four timed stages in human/`--json`, and one cached response per endpoint | full set 140,810 → 141,490 tok (+680); directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), `pk:plan` (21,960/21,017), `pk:ship` (21,491/20,548), Turbo ranges 24,593–44,170 / 24,124–43,232, L3 ceremony (14,295), the release checklist (4,143), SETUP (1,000), and Level 2 (998) unchanged; §3, §8, and §9 unchanged (only `workflows/doctor.md` moved) |
| 2026-12-09 | `91121d5` | Issue #900 pre-push review hardening: legacy symlink-escape gate ahead of `--legacy`/`-Legacy` with fail-closed resolution, chained-link and ancestor walk in both twins, whitespace-only identity rejection, strict `^[0-9]+$` Bytes parity in PowerShell, tests T12–T14; `plan.md`/`tasks.md`/`auto.md`/`ship.md` digest-gate documentation | full set 139,765 → 140,810 tok (+1,045); `pk:plan` 21,483/20,540 → 21,960/21,017 (Balanced -11%, Lite -15%); `pk:ship` 21,361/20,418 → 21,491/20,548 (Balanced -13%, Lite -17%); `pk:plan` Turbo 24,116–43,216 → 24,593–44,170; `pk:ship` Turbo 23,994–42,972 → 24,124–43,232; `workflows/plan.md` 8,158 → 8,635 and `workflows/ship.md` 9,373 → 9,503 BYTES4; directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), L3 ceremony (14,295), the release checklist (4,143), SETUP (1,000), Level 2 (998) unchanged |
| 2026-12-08 | `3e1c80e` | PR #903 review fixes on #897: independent unpublished-status detection, pre-publication lifecycle semantics, and bold/italic label support in both validators, tests 40-42, ship/checklist lifecycle-semantics documentation | full set 139,000 → 139,113 tok (+113); `pk:ship` 20,483/19,540 → 20,615/19,672 (Balanced -17%, Lite -21%); `pk:ship` Turbo 23,116–41,216 → 23,248–41,480; L3 ceremony 14,058 → 14,077 (band 15,037–19,538 → 15,056–19,557); L3-required release checklist 3,906 → 3,925; directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), SETUP (1,000), Level 2 (998) unchanged |
| 2026-12-08 | `460a9b5` | Issue #898 strict-number and candidate coverage: JSON number grammar in the waiver-shape skipper, tests 71-72, and the precise v2 optionality sentence in `workflows/ship.md` | full set 139,734 → 139,765 tok (+31); `pk:ship` 21,330/20,387 → 21,361/20,418 (Balanced -14%, Lite -18%); `pk:ship` Turbo 23,963–42,910 → 23,994–42,972; `workflows/ship.md` 9,342 → 9,373 BYTES4; directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), L3 ceremony (14,295), the release checklist (4,143), SETUP (1,000), Level 2 (998) unchanged |
| 2026-12-08 | `f1612f9` | Issue #898 audit hardening: ordinal/case-exact PowerShell waiver parsing, a 50-gate cap in both twins, exact-`waived` doctor filtering, tests 65-68 and R20b/R21b, and scoped v1/same-event documentation | full set 139,619 → 139,734 tok (+115); `pk:ship` 21,249/20,306 → 21,330/20,387 (Balanced -14%, Lite -18%); `pk:ship` Turbo 23,882–42,748 → 23,963–42,910; directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), L3 ceremony (14,295), the release checklist (4,143), SETUP (1,000), Level 2 (998) unchanged |
| 2026-12-08 | `6b7018a` | Issue #898: schema_version 2 waiver evidence, `approval_recorded_at`, source/mirror publication timestamps, doctor WAIVED reporting, ship/checklist/doctor documentation | full set 139,113 → 139,619 tok (+506); `pk:ship` 20,615/19,672 → 21,249/20,306 (Balanced -14%, Lite -18%); `pk:ship` Turbo 23,248–41,480 → 23,882–42,748; L3 ceremony 14,077 → 14,295 (band 15,056–19,557 → 15,274–19,775); L3-required release checklist 3,925 → 4,143; directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), SETUP (1,000), Level 2 (998) unchanged |
| 2026-12-08 | `de796f6` | #897 release-status coverage: OWNER_MISSING mandatory-surface audit and bounded visible-status audit in both validators, tests 33-39 and R17-R20, ship/doctor/checklist documentation | full set 138,667 → 139,000 tok (+333); `pk:ship` 20,113/19,170 → 20,483/19,540 (Balanced -19% to -17%, Lite -23% to -21%); `pk:ship` Turbo 22,746–40,476 → 23,116–41,216; L3 ceremony 14,010 → 14,058 (band 14,989–19,490 → 15,037–19,538); L3-required release checklist 3,858 → 3,906; directives (2,383/1,440), core-six (38,334), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), SETUP (1,000), Level 2 (998) unchanged |
| 2026-12-07 | `0fc6bd0` | #881 Decision 3 telemetry card-style boundaries and `native_picker` vs. `terminal_markdown` grading: `workflows/sync.md` Phase 3 aligns to the 3-bullet routine card and `clean` advisory `NEXT STEPS` default; `protocols/telemetry-cards.md`, `templates/project-profile-template.md`, `PROMPTKIT.md`, `docs/HOST-CONFORMANCE.md`, and `docs/BEHAVIORAL-EVAL.md` keep genuine halts borderless `clean` across all profiles and document `--input-mode`/`-InputMode` plus `advisory-reply-hint` | full set 138,580 → 138,667 tok (+87); core-six 38,246 → 38,334 tok (+88); directives (2,383/1,440), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), `pk:ship` (20,113/19,170), SETUP (1,000), L2 (998) and L3 ceremony (14,010) unchanged |
| 2026-12-07 | `dff497e` | #886 PR #891 review fixes: `workflows/doctor.md` documents read-only `git/ref/tags/<tag>` + annotated tag dereference against `commit_sha`, courier-install detection before missing-stamp checks with fail-closed `PARTIAL(not-a-git-install)` under `--release`, and `VERSION` leading-`v` normalization | full set 138,438 → 138,580 tok (+142); directives (2,383/1,440), core-six (38,246), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), `pk:ship` (20,113/19,170), SETUP (1,000), L2 (998) and L3 ceremony (14,010) unchanged |
| 2026-12-07 | `b7e3338` | #886 doctor release-consistency verdict: `workflows/doctor.md` documents `--release`/`-Release` consuming `docs/releases/<version>.json` via `validate-release-manifest`, five-surface `MATCH`/`STALE`/`INCOMPLETE`/`UNAVAILABLE` verdict, no-upstream and courier-install edge cases, Bash 3.2 default isolation, and `--json`/`-Json` evidence schema | full set 137,544 → 138,438 tok (+894); directives (2,383/1,440), core-six (38,246), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), `pk:ship` (20,113/19,170), SETUP (1,000), L2 (998) and L3 ceremony (14,010) unchanged |
| 2026-12-07 | `512935a` | #884 PR #890 review fixes: standardized `docs/releases/<version>.json` path, documented stem-vs-`version` and `OWNER_UNREGISTERED` contract rules plus Bash 3.2 portability, and made validator exit `1` or `2` an explicit consumer release blocker in `workflows/ship.md` | full set 137,357 → 137,544 tok (+187); `pk:ship` 19,925/18,982 → 20,113/19,170; `pk:ship` Turbo range 22,558–40,100 → 22,746–40,476; directives (2,383/1,440), core-six (38,246), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540), SETUP (1,000), L2 (998) and L3 ceremony (14,010) unchanged |
| 2026-12-06 | `80b44f6` | #884 consumer release-status manifest: canonical `docs/releases/<version>.json` validator twins, six-field status-owner reconciliation, spec, ship/checklist guidance, and both fixture harnesses | full set 136,866 → 137,357 tok (+491); `pk:ship` 19,271/18,328 → 19,925/18,982; L3 ceremony 13,847 → 14,010 (band 14,826–19,327 → 14,989–19,490); directives (2,383/1,440), core-six (38,246), `pk:fix` (11,722/10,779) and `pk:plan` (21,483/20,540) unchanged |
| 2026-12-06 | `f317cf1` | #880/#882 review fixes: `Engine:` lines are read only from the managed block, both `.cursorrules` and `.cursor/rules/promptkit.mdc` are audited when both exist, `--fix` refuses to append a second `AGENTS.md` block under an unqualified `GEMINI.md` split, and N31–N35 regressions run in both shells | full set 136,811 → 136,866 tok (+55); core-six 38,192 → 38,246 tok (+54); directives (2,383/1,440), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540) and `pk:ship` (19,271/18,328) unchanged |
| 2026-12-06 | `d0d9836` | #880/#882 review hardening: empty `Engine: <ver> ()` SHAs are `INCOMPLETE`, a symlinked `GEMINI.md` cannot grant an `AGENTS.md` intentional-split `SKIP`, every rounded core-six reference reads 38.2k, `workflows/test.md` Step 6 is numbered sequentially, and N29/N30 regressions run in both shells | full set 136,811 tok, core-six 38,192 tok, directives (2,383/1,440), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540) and `pk:ship` (19,271/18,328) unchanged |
| 2026-12-06 | `f28302d` | #880/#882 multi-host doctor: every installed host Engine stamp audited instead of first-match, declared or 24,000-byte-cap `GEMINI.md` split accepted without duplication, duplicate blocks rejected, and the full sync host set plus runtime-pin intake documented | full set 136,098 → 136,811 tok (+713); core-six 37,794 → 38,192 tok; directives (2,383/1,440), `pk:fix` (11,722/10,779), `pk:plan` (21,483/20,540) and `pk:ship` (19,271/18,328) unchanged |
| 2026-12-06 | `22f12d1` | #883 review fixes: block `gh workflow` writes and Actions workflow-dispatch API writes, resolve local tag names on split and deletion refspecs, fail closed on local ref inspection, and exit 2 from the installed hook when Node.js is absent | full set 136,031 → 136,098 tok (+67); `pk:ship` 19,204/18,261 → 19,271/18,328; directives (2,383/1,440), core-six (37,794), `pk:fix` (11,722/10,779) and `pk:plan` (21,483/20,540) unchanged |
| 2026-12-06 | `4c4a398` | #883 review fixes rebased on #885: split-refspec and option-prefixed release bypasses closed in the shell guard; remote ref deletions documented as conservatively blocked | full set 135,097 → 136,031 tok (+934); `pk:ship` 18,270/17,327 → 19,204/18,261; directives (2,383/1,440), core-six (37,794), `pk:fix` (11,722/10,779) and `pk:plan` (21,483/20,540) unchanged |
| 2026-12-06 | `5264848` | #883 opt-in human-only shell guard rebased on #885: Claude Code `PreToolUse` Bash adapter, installer lifecycle, configured deploy/rollback/migration policy, fail-closed forwarders, and the three-layer boundary in `docs/ENFORCEMENT.md` §5e and `workflows/ship.md` | full set 135,097 → 135,989 tok (+892); `pk:ship` 18,270/17,327 → 19,161/18,218; directives (2,383/1,440), core-six (37,794), `pk:fix` (11,722/10,779) and `pk:plan` (21,483/20,540) unchanged |
| 2026-12-06 | `d4cbe1a` | #885 docs-drift coverage follow-up: `compared` counts every concrete shared-field pair (`matched + diverged`), `DIVERGED` names the compared total with `coverage=<compared>/N matched=<matched>/N diverged=<diverged>`, every early `SKIP` path carries `coverage=0/10`, and both fixture suites add 10/10 single-divergence plus early-SKIP cases | full set 134,954 → 135,097 tok (+143); directives (2,383/1,440), core-six (37,794), `pk:fix`, `pk:plan`, `pk:ship`, SETUP, Level 2, Level 3 ceremony, and every tracked-template ceremony figure unchanged. |
| 2026-12-06 | `103dbde` | #885 docs-drift explicit coverage: `workflows/doctor.md` documents `OK(N/N)`, `PARTIAL(n/N)`, `DIVERGED(n/N: fields)`, `INCOMPLETE`, and `SKIP`, the `coverage=n/N` detail, and `--strict`/`--release` promotion; `scripts/check-doctor.sh` and `.ps1` classify all ten required shared fields, and both doctor fixture suites add 0/N, 1/N, missing and placeholder partials, diverged, 10/10, and strict/release cases | full set 134,582 → 134,954 tok (+372); directives (2,383/1,440), core-six (37,794), `pk:fix`, `pk:plan`, `pk:ship`, SETUP, Level 2, Level 3 ceremony, and every tracked-template ceremony figure unchanged. |
| 2026-12-04 | `1069c81` | #876 follow-up: `workflows/route.md:66` Level 3 Applicability now reads `breaking or release-coupled public contract/API changes` instead of the undefined `high-impact` phrase, matching the explicit boundary at `workflows/route.md:70`; `protocols/subagent-delegation.md` matrix row, Read-Only Parallelism, and Pattern B all state `Level 2/3 (including substantial multi-subsystem PRs, which classify as Level 2+ under workflows/route.md)`, matching `workflows/review.md:148`; Scenario BD grows 52 → 56 assertions per twin | full set 134,578 → 134,582 tok (+4); core-six 37,790 → 37,794 tok (+4); directives (2,383/1,440), `pk:fix`, `pk:plan`, `pk:ship`, SETUP, Level 2, Level 3 ceremony, and every tracked-template ceremony figure unchanged. |
| 2026-12-04 | `94a5a4c` | pre-v2.10.1 consistency: `workflows/data.md` MySQL `TINYINT GENERATED ALWAYS AS (IF(deleted_at IS NULL, 1, NULL)) STORED` discriminator over `NOT NULL` key columns on 8.0+/8.4 LTS with real-engine cases; `docs/recipes/auth-session.md` cookie ladder and ambient-credential CSRF scope inside the 1,500-token budget; the Level 2/Level 3 public-contract boundary across `workflows/route.md`, `api.md`, `plan.md`, `fix.md`, `docs/WORKFLOW-MAP.md`, `CONTRIBUTING.md`, `QUICKSTART.md`, `docs/COMPARISONS.md`, and `README.md`; `pk:doctor --fix` read-only-by-default wording in `README.md`, `QUICKSTART.md`, and `docs/ENFORCEMENT.md`; `workflows/design-system.md` WCAG SC 1.4.3/1.4.11 split with stack-portable, scope-qualified examples; `protocols/subagent-delegation.md` canonical review axes and the L0/L1 single-reviewer default | full set 133,976 → 134,578 tok (+602); core-six 37,742 → 37,790 tok (+48); `pk:fix` 11,703/10,760 → 11,722/10,779 tok; `pk:plan` 21,471/20,528 → 21,483/20,540 tok; `pk:plan` Turbo range 24,104–43,192 → 24,116–43,216; directives (2,383/1,440), `pk:ship`, SETUP, Level 2, Level 3 ceremony, and every tracked-template ceremony figure unchanged. |
| 2026-12-04 | `0a83a2b` | workflow audit batch 3: `workflows/design-system.md` universal versus aesthetic UI gate split, with upright headings and gradient/glass limits in the aesthetic tier; `workflows/verify-bootstrap.md` reasoned 1–2-check exception with rationale; `workflows/reflect.md` conditional ADR/competency criteria; `workflows/research.md` illustrative-figure labeling | full set 133,390 → 133,976 tok (+586); core-six 37,742 tok, directives (2,383/1,440), `pk:fix`/`pk:plan`/`pk:ship`, SETUP, Level 2, Level 3 ceremony, and every tracked-template ceremony figure unchanged. |
| 2026-12-04 | `a225d17` | workflow audit batch 2: `workflows/api.md` deterministic total order with a `(createdAt, id)` cursor tie-breaker; `workflows/perf.md` `EXPLAIN ANALYZE` execution warning, rollback wrapping, trap cleanup, and a Windows ACL temp directory; `workflows/checkpoint.md` milestone closeout versus dirty-tree checkpoints and a reconciled TASK-304 example; `workflows/route.md` Level 0 informational no-commit rule, Level 2/Level 3 boundary, and sequential `pk:auto`; `workflows/auto.md` overridable 30s timeout; `workflows/debug.md` seeded jitter and smallest stable reproduction; `workflows/fix.md` no-staging handoff; `workflows/refactor.md` conditional dual-run and Stage 4 scope | full set 131,766 → 133,390 tok (+1,624); core-six 36,930 → 37,742 tok (+812); directives (2,383/1,440), `pk:fix`/`pk:plan`/`pk:ship`, SETUP, Level 2, Level 3 ceremony, and every tracked-template ceremony figure unchanged. |
| 2026-12-04 | `b2d085d` | workflow audit batch 1: `workflows/data.md` CUID2 classification, collision wording and engine-scoped SQL; `workflows/auth.md` WebAuthn counter semantics and ambient-credential CSRF scope; `workflows/commit.md` single-staging chronology and staged-index TOCTOU gate; `workflows/doctor.md` read-only-by-default prose reconciled with the shipped `--fix` contract; plus `workflows/route.md`, `docs/WORKFLOW-MAP.md`, `docs/ENFORCEMENT.md`, and `docs/recipes/auth-session.md` consistency edits | full set 129,391 → 131,766 tok (+2,375); core-six 36,233 → 36,930 tok (+697); Balanced static reduction 93% → 94%; directives (2,383/1,440), `pk:fix`/`pk:plan`/`pk:ship`, SETUP, Level 2, Level 3 ceremony, and every tracked-template ceremony figure unchanged. |
| 2026-12-04 | `07aecac` | #863 review report contract, evidence provenance, hunk-scoped diagnostics, consistent L0/L1 vs L2/L3 delegation, and stack-aware heuristics (`workflows/review.md`, `templates/code-review-checklist.md`) | full set 128,229 → 129,391 tok from `review.md` (+1,162); optional review checklist 1,534 → 1,581 tok; directives (2,383/1,440), core-six (36,233), `pk:fix`/`pk:plan`/`pk:ship`, SETUP, Level 2, and Level 3 ceremony unchanged |
| 2026-12-09 | `460a9b5` (#898 strict numbers) | `ship.md` restated (9,373 / 7,775 / 7,799 / 0.830); the other six rows unchanged |
| 2026-12-09 | `f1612f9` (#898 hardening) | `plan.md`, `route.md`, `fix.md`, and `ship.md` restated from the live strict measurer; both directive rows and `protocols/discovery-intake.md` unchanged |
| 2026-12-02 | `b52e64f` | #855 milestone sign-off scope boundary (five agent-facing surfaces), shared `m1Verified` derivation, split continuation probes, the two new capture bundles, and the capture-writer host-path redaction (measured inputs identical to `2dc19d6`) | directives 2,409 → 2,383 Balanced and 1,431 → 1,440 Lite; full set 128,075 → 128,229 and core-six 36,080 → 36,233 from `checkpoint.md`; `pk:fix` 11,557/10,579 → 11,596/10,653; `pk:plan` 21,432/20,454 → 21,471/20,528; `pk:ship` payload 18,231/17,253 → 18,270/17,327; SETUP, Level 2 and Level 3 ceremony unchanged |
| 2026-12-02 | `250fb25` | #848 v2.9.1 contract hardening (doctor host-path safety, eval write detection, worktree seed allowlist, installer remediation text, CI shellcheck and PSScriptAnalyzer gates) and #849 documentation consistency (benchmark rows, README inventory and tiers, host-conformance halt row and tier labels, borderless card default, solo-versus-team rulesets) | directives unchanged at 2,409 Balanced / 1,431 Lite under the proxy, but the Balanced directive re-encodes 2,429/2,418 → 2,424/2,413 (`cl100k_base`/`o200k_base`); full set 128,027 → 128,075 and core-six 36,032 → 36,080 from the `commit.md`/`checkpoint.md` conversions; `pk:fix` 3,751/3,205/3,194 and `pk:ship` 6,730/5,353/5,362 restated to the live strict measurer; SETUP, Level 2, Level 3 ceremony and `pk:ship` payload unchanged |
| 2026-12-01 | `5f77125` | pre-release gap-closing pass: engine-neutral `tenancy` / `tenant isolation` wording replaces the last `RLS` capability summaries in `templates/agent-directive-template.md`, `protocols/setup.md`, and `docs/ARCHITECTURE.md`; the README validation list names the enforced 2,425/1,450 ceilings | directive bytes 9,634 → 9,636 and o200k 2,419 → 2,418; proxy 2,409, cl100k 2,429, full set 128,027, core-six 36,032, SETUP, Level 2, Level 3 ceremony and `pk:ship` payload unchanged |
| 2026-11-30 | `faea5a8` | approved scope closeout: engine scoping extended to `route.md` and `protocols/context-sync.md`, and the §7 Turbo Balanced cells gated in both suites | full set 128,022 → 128,027; core-six 36,026 → 36,032; `pk:fix` 11,557/10,579, directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payload unchanged |
| 2026-11-30 | `a455e46` | third review pass: `fix.md` reviews the resolved working-tree or staged diff per `pk:review` and drops the duplicated review scope, `data.md` stops listing row locking as PostgreSQL-only, `auto.md` rail 5 tightened, and the record's AC-2 and commit evidence are corrected | full set 128,038 → 128,022; `pk:fix` 11,563/10,585 → 11,557/10,579; core-six 36,026; directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payload unchanged |
| 2026-11-30 | `9c02117` | second review pass: residual engine-scoping closed (`data.md` mission and locking list, `test.md` pyramid and Supabase CLI), cap raises now require recorded human authorization (`auto.md`), `fix.md` reviews the working-tree change and names the Level-1 post-commit path as an explicit exception, and benchmark banner/diagram drift is gated in both suites | full set 127,953 → 128,038; `pk:fix` 11,530/10,552 → 11,563/10,585; core-six 36,026; directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payload unchanged |
| 2026-11-30 | `70803fc` | independent-review remediation of the stack-aware budgets batch (`fix.md` duplicate `pk:review` bullet removed and the handoff sequence made sequential, `auto.md` rail 5 states the bound is the inviolable part while its values remain defaults, BENCHMARKS core-six attribution corrected to `debug.md`) | full set 127,923 → 127,953; core-six 36,026, `pk:fix` 11,530/10,552, directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payloads unchanged |
| 2026-11-30 | `d4016f0` | stack-aware rules, configurable execution budgets, and review/commit ordering (`data.md` production-engine guidance, `test.md` real-engine integration, `auto.md` overridable lane defaults, `debug.md` tiered verification, `fix.md`/`refactor.md` review boundaries, `auth.md` flow-specific SameSite, `api.md` scoped envelope and idempotency storage) | full set 126,602 → 127,923; core-six 35,962 → 36,026; `pk:fix` 11,396/10,418 → 11,530/10,552 (turbo 11,530–11,530); directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payloads unchanged |
| 2026-11-30 | `58f85d5` | workflow lifecycle and safety gates (`checkpoint.md` confirmation-gated post-merge workspace mutations, no-flag `profile.md` read-only switch, isolated red/green break tests, and Phase 0 intake persistence deferred to Phase 3) | full set 126,145 → 126,602; core-six 35,666 → 35,962; directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payloads unchanged |
| 2026-11-30 | `316dda8` | pk:design follow-up reconciliation (scoped `:root`, 4-token white exception, source-first reflow, human Brand Primary fallback, structural wiring fixtures) | full set 125,982 → 126,145; core-six 35,666, directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payloads unchanged |
| 2026-11-30 | `42bf0aa` | pk:design token clarity and wiring guards | full set 125,755 → 125,982; core-six 35,666, directives, SETUP, Level 2, Level 3 ceremony and `pk:ship` payloads unchanged |
| 2026-11-30 | `c8815f1` | #829 Level 3 execution-control evidence · #830 claim-scoped evidence · #831 doctor state-freshness release gate | full set 125,039 → 125,755; core-six 35,666 unchanged; L3 ceremony 13,561 → 13,847 (band 14,540–19,041 → 14,826–19,327); `pk:ship` 17,229/16,251 → 18,231/17,253; directives, SETUP and Level 2 unchanged |
| 2026-11-30 | `6334634` | #832 docs-drift incompleteness · #833 worktree install seeding · #834 branch freshness · #835 STATE bloat classification | full set 124,007 → 125,039; core-six 35,096 → 35,666; directives, SETUP 1,000, Level 2 998 / band 1,977–6,478, per-task payloads and ceremony baselines unchanged |
| 2026-11-28 | `2c30de6` | #823 surface-aware `pk:design` + external design skill delegation; #824 consumer workflow friction cleanup; #825 CommonMark callouts, compact status bullets, honest progress bars | directives 2,404 → 2,409 Balanced, 1,415 → 1,431 Lite; full set 122,741 → 124,007; core-six 34,646 → 35,096; `plan.md`/`route.md` §9 rows and the per-task Balanced/Lite payloads moved |
| 2026-11-27 | `3b24d16` | #808 slim consumer STATE template + move checkpoint-importer mapping to checkpoint workflow | SETUP 3,078 → 1,000 tok (12,312 → 3,999 B); full set 122,153 → 122,741; core-six 34,058 → 34,646; L2 band and directives unchanged |
| 2026-11-26 | `692ba38` | #792 divergent pk:brainstorm + Balanced read-only parallelism (rebased on #791) | combined full set 121,208 → 122,153 tok; combined core-six 33,814 → 34,058; `pk:plan` and `plan.md`/`route.md` §9 tokenizer rows moved; directives unchanged |
| 2026-11-26 | `7302872` | #791 compact telemetry + honest checkpoint spend + STATE freshness guard (rebased on #790) | SETUP 3,021 → 3,078 tok (12,084 → 12,312 B); Level 2 requirement stays 998 tok and band 1,977–6,478; combined core-six 33,814 tok and full set 121,208 tok; directives unchanged |
| 2026-11-26 | `b9604e3` | #790 L2 Lite record forms + Solo/Fast preset | L2 ceremony 5,372 → 998 tok; band 6,351–10,852 → 1,977–6,478; core-six 32,985 → 33,475; full set 119,972 → 120,510; directives unchanged |
| 2026-11-26 | `93e902c` | #788 directive-headroom trim | directive 2,488 → 2,404 Balanced, 1,482 → 1,415 Lite; full-set and core-six unchanged |
| 2026-11-26 | `3b895a4` | #787 release-archive export-ignore | full workflow set 119,959 → 119,972 tok; `pk:ship` 17,295/16,289 → 17,308/16,302 |
| 2026-11-21 | `db68dd4` | #787 orphan-recipe backlink fix | 119,905 → 119,959; `pk:ship` 17,265/16,259 → 17,295/16,289 |
| 2026-11-20 | `c94f10f` | #744 acceptance-gap closure | 119,856 → 119,905; core-six 32,935 → 32,985 |
| 2026-11-20 | `705b5c0` | six-state drift-table reconciliation | 119,766 → 119,856; core-six 32,903 → 32,935; Lite 95% → 96% |
| 2026-11-13 | `6435feb` | third-review fixes | directive 2,449 → 2,488 Balanced, 1,489 → 1,482 Lite; per-task payloads; §9 rows |
| 2026-11-13 | `2a30c26` | four review fixes | 2,410 → 2,449 Balanced; 1,491 → 1,489 Lite; per-task payloads |
| 2026-11-12 | `52c09ad` | untrusted-content directive | 2,348 → 2,410 Balanced; 1,456 → 1,491 Lite |
| 2026-11-12 | `de9ca7b` | tracking-gate scope correction | 119,719 → 119,766 |
| 2026-11-12 | `03265ce` | first tracking-gate correction | 119,633 → 119,719 |
| 2026-10-28 | `3cd97fe` | PR-workflow merge-command correction | 119,556 → 119,633 |
| 2026-10-25 | `7ab8b50` | doctor six-check catch-up | 2,341 → 2,348; core-six 32,814 → 32,903; full set 118,832 → 119,556; per-task payloads |
| 2026-10-25 | `7fe8815` | #673/#674 record evidence (merge commit) | 118,506 → 118,832; core-six 32,662 → 32,814 |
| 2026-10-25 | `3d84c38` | #667 gitlink-registration check (merge commit) | 118,503 → 118,506 |
| 2026-10-25 | `c86aa68` | #672 exit-3 follow-up (merge commit) | 118,153 → 118,503; core-six 32,311 → 32,662 |
| 2026-10-24 | `23113db` | #668 ceremony-vocabulary normalization | 118,157 → 118,153; core-six 32,313 → 32,311 |
| 2026-10-24 | `3f0cb51` | #664 self-conformance clarification | 118,124 → 118,157; core-six 32,280 → 32,313 |
| 2026-10-22 | `856fcd2` | #644 onboarding host-document divergence | figures recorded in the banner then in force; no standalone delta stated |
| — | `4f56757` | #646 five-check `pk:doctor` documentation | restatement record, superseded by the #642 anchor |
| — | `0600e4d` | #642 implementation commit | full workflow set 117,290 → 117,590 |

The historical baseline source revision `258cf8c` is not a current-figure anchor; it is the frozen denominator documented in §3. The prior banner did not date the two restatement-era entries above, so no date is invented for them.

### 11.2 Tokenizer validation re-measurements (`cl100k_base` + `o200k_base`)

| Date | Anchor or revision | Rows that moved |
| :--- | :--- | :--- |
| 2026-12-09 | `91121d5` (#900 review hardening) | `plan.md` (8,635 / 7,103 / 7,093 / 0.823) and `ship.md` (9,503 / 7,896 / 7,920 / 0.831) restated from the live strict measurer; the other five rows unchanged |
| 2026-12-07 | `512935a` (#884 PR #890 review fixes) | `workflows/ship.md` restated from the live strict measurer (`8,410` / `6,886` / `6,902` / `0.819`); other six rows as recorded |
| 2026-12-02 | banner anchor (#848/#849) | Balanced directive rows (`cl100k_base` 2,429 → 2,424, `o200k_base` 2,418 → 2,413) after the byte-neutral halt-sentence rewrite; `fix.md` and `ship.md` rows restated from the live strict measurer; Lite directive and the other three rows unchanged |
| 2026-11-26 | banner anchor (#788) | both directive rows after the headroom trim; the five workflow/protocol rows unchanged |
| 2026-11-12 | tracking-gate documentation correction | none |
| 2026-10-25 | doctor six-check catch-up | directive, `workflows/route.md`, `workflows/fix.md` |
| 2026-10-24 | #664 | `workflows/route.md` |
| 2026-10-22 | #644 | `protocols/discovery-intake.md` |
| 2026-10-21 | #646 | `protocols/discovery-intake.md` corrected for a pre-existing #641 discrepancy |
| 2026-10-14 | `3f3f86f` (Lite revision) | Lite directive row |
| 2026-10-12 | `d41cf10` (#609/#610 and mode-aware notes ownership) | `workflows/ship.md`; `workflows/route.md` had moved at the 2026-10-09 snapshot |
| 2026-10-09 | snapshot | `workflows/route.md` |
| 2026-10-05 | `401cc9e` | full re-measurement |
| 2026-10-02 | `2b6c9e9` | full re-measurement |
| 2026-10-01 | `e159c70` | full re-measurement |
| 2026-09-28 | `b7e9c8c` | full re-measurement |

### 11.3 Restatement records

The chain also carried restatement entries for #646, #642, #644, #664, #667, #668, #672, and #673/#674. A restatement exists because a commit cannot contain its own SHA: the implementation commit moves the figures, and the documentation-only commit after it names the anchor. Those anchors are rows in the tables above where the same commit appears; the full wording of each entry remains in git history at `3b895a4`, the last revision before this compaction.
## Related References
- [`BENCHMARK-METHODOLOGY.md`](./BENCHMARK-METHODOLOGY.md) — Cost Per Accepted Change (CPAC) empirical evaluation protocol
- [`protocols/context-economy.md`](../protocols/context-economy.md) — Context Economy, Z0–Z4 progressive zoom, & provider capability contract
- [`protocols/subagent-delegation.md`](../protocols/subagent-delegation.md) — Subagent delegation & context preservation rules
- [`protocols/context-sync.md`](../protocols/context-sync.md) — 30-turn reset threshold & MCP discovery
- [`workflows/route.md`](../workflows/route.md) — Canonical task ceremony levels & model tiering
- [`FAQ.md`](../FAQ.md) — Common adoption questions & setup details
