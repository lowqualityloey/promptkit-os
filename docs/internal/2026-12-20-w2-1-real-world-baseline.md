# W2.1a Offline Real-World Baseline Report

Date: 2026-12-20 (UTC). Baseline: `c4749502dbe13b672dffc64b52b6b4fd30e34435`.
Status: uncommitted implementation in isolated worktree `.git/w2-1a`, awaiting independent
review. Issue #607 remains open.

Related documents:

- [`../roadmaps/engineering-effectiveness-maintainability-roadmap.md`](../roadmaps/engineering-effectiveness-maintainability-roadmap.md)
- [`../BENCHMARK-METHODOLOGY.md`](../BENCHMARK-METHODOLOGY.md)
- [`../BENCHMARKS.md`](../BENCHMARKS.md)
- [`../tasks/TASK-2026-12-20-w2-1a-offline-real-world-baseline.md`](../tasks/TASK-2026-12-20-w2-1a-offline-real-world-baseline.md)

## 1. Scope and Provenance

This pass implements W2.1a offline baseline measurement only. It does not run W2.1b live
observations, paid model sessions, API credentials, W2.2 or W2.3 work, Wave 3 redesign,
junction remediation, or release work. It stops before commit, push, issue mutation, PR
creation, tagging, or publishing. The original checkout remains at `076d200` with its four
unrelated mode-only modifications.

The shared engine is `scripts/measure-w2-baseline.mjs`; Bash and PowerShell wrappers
`scripts/measure-w2-baseline.sh` and `scripts/measure-w2-baseline.ps1` forward to it. The
engine is offline: it reads local Git objects and supplied JSONL files only.

Conventions:

- **Raw bytes**: bytes of the committed Git blob (`git cat-file` blob content) for corpus
  totals. For read-chain edges the `raw_bytes` field is the raw blob size the read was taken
  from, while excerpt edges report their actual normalized excerpt bytes in `normalized_bytes`
  (excerpts slice normalized bytes, not raw blob bytes).
- **Normalized bytes**: the blob with CR bytes removed (UTF-8 text). All 140 corpus files
  at the pinned revision use LF, so raw and normalized totals match there; the CRLF
  fixture proves they remain separate measurements.
- **Proxy tokens**: `floor((normalized_bytes + 2) / 4)` per file or slice.
  **Aggregate proxy tokens are the sum of per-item proxy tokens**, not
  `floor(total_bytes / 4)`. This is why the 133 Task Records total 460,978 tokens and the
  7 scope-change records total 8,103 tokens (combined sum 469,081), not a single rounded
  aggregate.
- **Statistics**: median is the average of the two middle values for even counts; p75 and
  p95 are nearest-rank (`ceil(p*n)`); max is the largest value; total is the sum. Numbers
  are printed as integers or one-decimal halves.
- **Strict mode**: pinned constants are checked only when `--rev` resolves to
  `c4749502dbe13b672dffc64b52b6b4fd30e34435`. Any other revision emits a structural PASS and
  never freezes naturally growing current-main totals against the baseline.
- **Lines**: `split('\n').length - 1` on normalized text, matching the existing corpus
  convention.
- **UNMEASURED**: unavailable benefits or telemetry are printed explicitly, not treated as
  zero or as waste.

## 2. Before / After Summary

| Item | Before W2.1a implementation | After W2.1a implementation |
| :--- | :--- | :--- |
| Shared offline engine and Bash/PowerShell twins | Not present | `scripts/measure-w2-baseline.{mjs,sh,ps1}` |
| Fixture/parity tests | Not present | `scripts/tests/run-w2-baseline-tests.{sh,ps1}` and shared fixtures |
| Pinned baseline report | Not present | This report plus benchmark/methodology sections |
| Durable roadmap draft | Not present | `docs/roadmaps/engineering-effectiveness-maintainability-roadmap.md` |
| Existing strict gates | Passing at baseline | Unchanged; measured inputs were not edited |
| Benchmark provenance anchor | `7508b3c872698bb698e98bbad95566cc7840aff1` | Unchanged; banner and measured inputs unchanged |
| Ordinary PR CI | Existing gates | Adds shared fixture tests to full code lanes; pinned full-corpus job is scheduled/manual only |

Existing static figures were not changed by this pass: Balanced directive 2,403 tok / 9,611 B,
Lite directive 1,445 tok / 5,780 B, ceremony L2 998 tok, L3 14,313 tok, SETUP 1,102 tok.
The W2.1a engine measures a different corpus (Task Records and read chains); it does not
replace the existing token, ceremony, per-task, tokenizer, or Turbo gates.

## 3. Historical Task Record Corpus

Command: `node scripts/measure-w2-baseline.mjs corpus --rev c4749502dbe13b672dffc64b52b6b4fd30e34435 --strict`
(Bash/PowerShell wrappers produce identical output).

Totals: **133 regular Task Records** and **7 scope-change records**. Regular records:
1,843,860 raw bytes, 1,843,860 normalized bytes, **460,978 proxy tokens**, 16,269 lines.
Scope-change records: 32,412 raw/normalized bytes, **8,103 proxy tokens**, 366 lines.
Combined across the 140 files: 1,876,272 bytes and 469,081 summed per-file proxy tokens.

### 3.1 Groups

| Group | n | Median raw/norm B | Median proxy tok | p75 tok | p95 tok | Max tok | Total tok |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| All regular records | 133 | 11,787 | 2,947 | 4,069 | 7,530 | 18,534 | 460,978 |
| Level L1 | 1 | 20,490 | 5,123 | 5,123 | 5,123 | 5,123 | 5,123 |
| Level L2 | 57 | 17,161 | 4,290 | 5,309 | 13,624 | 18,534 | 282,735 |
| Level L3 | 7 | 13,606 | 3,402 | 3,948 | 7,530 | 7,530 | 28,131 |
| Level unspecified | 68 | 7,063.5 | 1,766 | 2,776 | 3,681 | 3,952 | 144,989 |
| Form Lite | 41 | 17,812 | 4,453 | 5,391 | 13,624 | 18,534 | 217,187 |
| Form Full | 7 | 13,606 | 3,402 | 3,948 | 7,530 | 7,530 | 28,131 |
| Form unspecified | 85 | 8,859 | 2,215 | 3,109 | 4,873 | 6,784 | 215,660 |
| Schema current | 48 | 16,095 | 4,024 | 5,309 | 13,624 | 18,534 | 245,318 |
| Schema historical | 85 | 8,859 | 2,215 | 3,109 | 4,873 | 6,784 | 215,660 |
| Completion completed | 62 | 14,857 | 3,714 | 5,076 | 9,015 | 18,534 | 272,748 |
| Completion incomplete | 71 | 10,025 | 2,506 | 3,109 | 4,873 | 7,530 | 188,230 |
| Level L2 + Form Lite | 40 | 17,486.5 | 4,371.5 | 5,391 | 13,624 | 18,534 | 212,064 |
| Level L3 + Form Full | 7 | 13,606 | 3,402 | 3,948 | 7,530 | 7,530 | 28,131 |
| Scope-change records | 7 | 4,478 | 1,120 | 1,509 | 1,587 | 1,587 | 8,103 |

`Record Form` present defines current schema; absent defines historical schema.
`Completion State` starting with `completed` (case-insensitive) defines completed; all other
values define incomplete. Scope-change records are reported separately and are never folded
into regular Task Record counts.

Cross-tabulation (`CORPUS_CROSSTAB`) keeps level/form/schema/completion combinations
explicit; for example L2 Lite current completed is n=29 (713,519 B, 178,382 tok), L2 Lite
current incomplete is n=11 (134,725 B, 33,682 tok), L3 Full current completed is n=5
(70,601 B, 17,652 tok), and historical unspecified incomplete is n=47 (394,442 B, 98,617
tok).

### 3.2 Fields and content

Required labels present: 41/41; 5,453 required slots; present 5,453; substantive 4,621;
policy-null 830; empty 2; placeholder 0; missing 0. Optional labels observed: 60 labels;
7,980 optional slots; present 1,090; substantive 1,079; policy-null 8; empty 3; missing
6,890. Null classification is bounded and field-aware: only exact null tokens (`N/A`,
`None`, `Not applicable`, and short delimited continuations such as `N/A - policy-null`)
count as policy-null, and boundary fields (`Objective`, `In Scope`, `Explicit Non-Goals`,
`Dependencies`, `Risk`, `Verification Condition`) never classify as null because a
negative statement there ("No live work.", "No production deployment is authorized.") is
a substantive non-goal, not an absent value. A policy-null value is a neutral finding, not
waste; substantive negative statements are never counted as null.

Distinct non-empty line text values: 8,265; occurrences 14,291; extra repeated occurrences
6,026; repeated extra bytes 279,687 (neutral, not automatically waste).

### 3.3 Engineering-effectiveness indicators

| Indicator | Observable value |
| :--- | ---: |
| Records with all six evidence fields substantive | 32 |
| Substantive Verification / CI / Review / Commit / PR / Release evidence | 131 / 127 / 121 / 133 / 121 / 34 |
| Acceptance criteria total / checked / unchecked | 721 / 663 / 58 |
| Records with lexical outcome marker / pass marker / fail marker | 127 / 126 / 56 |
| Records with substantive Specification | 133 |
| Local specification links recorded / resolved | 40 / 39 |
| Records with external traceability | 119 |
| Records with Task ID anchor | 120 |
| Records with substantive blocker/resume, scope-change reference, checkpoint reference, handoff reference | 67 / 38 / 24 / 23 |
| Records with substantive In Scope / Explicit Non-Goals / Changed Files | 133 / 133 / 133 |
| Records with recorded AUTHZ checkpoints / unique AUTHZ IDs | 7 / 18 (18 checkpoints) |
| Scope-change files / links recorded / links resolved | 7 / 8 / 8 |

Outcome markers are lexical presence indicators, not semantic proof of truth. Recorded
substantive fields are presence indicators, not semantic scope-compliance proof.

UNMEASURED in this pass: time saved, rework rate, active labor, first-session dropoff,
semantic scope compliance, live token cost, actual human messages, and approval
interruptions. Policy-null fields and repeated content are not classified as waste.

## 4. Reconciliation and Lifecycle

Command: `node scripts/measure-w2-baseline.mjs lifecycle --rev c4749502dbe13b672dffc64b52b6b4fd30e34435 --strict`.

Landed PR file scope is measured first-parent-to-merge (`p1..merge`): the merge commit's
own tree change against its first parent. This avoids the first-parent-versus-branch-head
mistake of classifying scope from `p1..p2`, which would misattribute main-side commits
made between the merge base and the merge as part of the PR. The merge-base-to-branch-head
diff is the correct scope only for proposed (unlanded) branches, which W2.1a does not
measure. A regression fixture proves the distinction: main independently adds an unrelated
file after a Task-Record-only reconciliation branch is cut and before it merges, and the
landed PR still reports exactly one record file and stays dedicated reconciliation.

### 4.1 Reproduced W1.2-W1.5 sample

The pinned sample reproduces **8 PRs, 13 branch commits**:

- PRs: #947, #948, #950, #951, #953, #954, #956, #957.
- 4 initial Task Record creations, 4 bundled updates, 5 dedicated reconciliation updates.
- 4 implementation PRs, 4 dedicated reconciliation PRs.
- 0 unrelated record edits, 0 ambiguous associations in this sample.
- **13 recorded AUTHZ checkpoints** (3 in W1.2, 3 in W1.3, 4 in W1.4, 3 in W1.5; 13 unique
  IDs). These are recorded checkpoint markers, not human interruptions.
- 0 scope-change files in this sample.

| Task | Implementation PR (commits/files) | Reconciliation PR (commits/files) | Merge gap (calendar seconds) |
| :--- | :--- | :--- | ---: |
| W1.2 user-only invocation | #947 (3/27) | #948 (1/1) | 2,010 |
| W1.3 offline router | #950 (1/10) | #951 (1/1) | 3,501 |
| W1.4 Windows .cmd fixture | #953 (1/3) | #954 (2/1) | 4,232 |
| W1.5 P2 docs/validator | #956 (3/38) | #957 (1/1) | 3,704 |

Implementation commits total 8; dedicated commits total 5. The merge gap is labelled
`calendar-gap-not-active-labor`; merge latency is not active labor. Actual human messages
and approval interruptions are UNMEASURED because Git history and Task Records do not
contain the human transcript message list.

### 4.2 Available-history aggregates and topology handling

The local clone is shallow: the measured line reports
`HISTORY|shallow=true|first_parent_commits_available=213|shallow_boundary_roots=4|history_scope=available-shallow-history`
(available history begins 2026-10-21). Full-history aggregates therefore cover available shallow history
only and are not frozen as repository-wide totals. A `fetch-depth: 0` clone can see older
history; the W1 sample above is fully present and pinned. Shallow boundary roots are shallow
cut points, never genuine nested merges; genuine nested branch merges inside PR branches are
counted separately as unsupported.

Available-history totals: 172 PRs, 547 branch commits, 89 PRs with record changes, 270
record-change events: 67 initial creations, 168 bundled updates, 13 dedicated
reconciliation events, 16 unrelated record edits, 6 ambiguous associations. Dedicated
reconciliation PRs: 11; implementation record PRs: 75. Landed PR identity and file scope
are measured first-parent-to-merge (`p1..merge`) and are computed independently of merge
base or branch history availability: a missing or genuinely truncated branch history degrades only
the per-commit branch measurement (disclosed per PR as `branch_history=complete`,
`shallow-cut`, or `unavailable`), never the PR itself. Repository-level shallowness alone
is not evidence of a cut: the engine reads Git's worktree-safe shallow file and discloses a
cut only when a boundary commit is genuinely an ancestor of the measured history. A prior
pass that skipped PRs whose merge base was unavailable undercounted: 169 PRs were previously
counted and three (PRs 651, 652, 656) were omitted, 169 counted vs 172 actual; those three
PRs and their visible branch commits (547 total) are all preserved now, and the historical
event and reconciliation totals (270 record-change events, 11 dedicated PRs, 75
implementation PRs) are unchanged because the omitted PRs contributed no record events that
the corrected attribution does not also produce. Merge-base-to-branch-head applies only to
proposed (unlanded) branches, which W2.1a does not measure.

Branch-history disclosure in this shallow clone (recalculated from corrected
evidence; the previous 166/169 classifications are not forced): the engine
resolves the actual shallow boundary commits from the target repository's own
shallow file (resolved absolutely against the target, not the process working
directory) and marks a PR's branch history partial only when a boundary is a
member of the measured p1..p2 history: reachable from the branch head (p2)
but not from the first parent (p1). A boundary outside p1..p2 is unrelated
main-side or shared older ancestry and never truncates the PR, even when it is
an ancestor of the merge or of p1. Corrected result: **3 incomplete branch
measurements**, all `merge-base-unavailable` (PRs 651, 652, 656), with 169 PRs
measured complete. The earlier 166 "shallow-boundary-cut" PRs were boundaries
that are ancestors of p1: shared older ancestry outside p1..p2, which says
nothing about those PRs' branch measurements. A later iteration briefly
classified unrelated main-side boundaries as truncating feature PRs when the
merge base differed from p1; the measured-history membership test fixes both
directions. Genuine feature-side truncation with an available merge base is
reachable through a **synced feature branch** (main merged into the feature
branch with `--no-ff` before the PR merge): the sync merge gives p2 a second
ancestry path to the merge base while its first-parent feature history is
still cut by the shallow boundary. A permanent dual-shell regression proves
the exact behavior on the reviewer topology (six seed commits plus a
canonical Task Record, six feature commits including a Task Record update, one
independent main commit, the sync merge, and the PR-shaped merge): complete
clone: base available, 7 branch commits, complete; depth 5: base available,
4 branch commits, shallow-cut disclosed; depth 4: base available, 3 branch
commits, shallow-cut disclosed; depth 2: base unavailable, 1 branch commit,
disclosed with the landed PR retained. A mutation proof confirms the suites
fail when the truncation test is disabled. The
three unavailable PRs predate the shallow window and cannot be verified
against complete history from this clone; they are reported as confirmed
unavailable, not guessed complete. An earlier pass that skipped PRs whose
merge base was unavailable undercounted: 169 PRs were previously counted and
three (PRs 651, 652, 656) were omitted, 169 counted vs 172 actual; those three
PRs and their visible branch commits (547 total) are all preserved now, and
the historical event and reconciliation totals (270 record-change events, 11
dedicated PRs, 75 implementation PRs) are unchanged because the omitted PRs
contributed no record events that the corrected attribution does not also
produce. Merge-base-to-branch-head applies only to proposed (unlanded)
branches, which W2.1a does not measure. Unreadable shallow metadata fails
explicitly (exit 2) and is never silently treated as complete history.

Record-event attribution under unavailable ancestry: when branch ancestry is entirely
missing for a PR that landed record changes, the landed record files stay counted (they
come from the merge diff) while the PR is reported as
`kind=record_events_unattributed` with `record_events_unattributed_prs` in the totals, and
a parentless boundary-root branch commit is reported as `branch_commit_unattributable`
rather than being misclassified. In the current pinned clone this counter is 0 because
every visible branch commit still has one parent.

Recorded AUTHZ corpus total: 7 records, 18 checkpoints, 18 unique IDs, 7 scope-change
files.

## 5. Progressive Context Read Chains

Command: `node scripts/measure-w2-baseline.mjs read-chain --rev c4749502dbe13b672dffc64b52b6b4fd30e34435 --strict`
(optional `--tokenizer auto|off`; `--profile balanced|lite|both`).

These are **illustrative static policy-derived read models, not executed read traces**.
The engine emits `READ_CHAIN_PROVENANCE|execution=not-executed` and
`READ_CHAIN_OBSERVED|category=observed-host-telemetry|status=UNMEASURED`. The selected
samples are the median completed L2 Lite record by proxy tokens
(`docs/tasks/TASK-2026-12-02-issue-848-849-v291-hardening-and-docs.md`, 5,012 proxy tok,
29 eligible) and the median completed L3 Full record
(`docs/tasks/TASK-2026-12-12-v2120-release.md`, 3,402 proxy tok, 5 eligible).

Chains: L0 direct (directive); L1 fix (directive, fix workflow, targeted source excerpt,
project/state, verification/commit, context-economy/route, full source overlap); L2 PR
(L1-like with PR workflow, task-record excerpt/full, PR template); L3 release (ship
workflow, task-record excerpt/full, project/protocol/route). Views: minimal (aperture Z0-Z1),
default (Z0-Z2), extended (Z0-Z4). Targets use a small illustrative source fixture
(`scripts/tests/fixtures/ce-capture/ce-escalation/src/auth/session.ts`); task-specific
diff and conditional specification are `READ_CHAIN_UNMEASURED`, and the existing ceremony
spec band remains the separate static measurement.

Cumulative / unique / repeated bytes:

| Chain | Profile | View | Events | Cumulative B | Unique B | Repeated B |
| :--- | :--- | :--- | ---: | ---: | ---: | ---: |
| L0 direct | balanced | minimal/default/extended | 1 | 9,611 | 9,611 | 0 |
| L0 direct | lite | minimal/default/extended | 1 | 5,780 | 5,780 | 0 |
| L1 fix | balanced | minimal | 4 | 33,601 | 33,601 | 0 |
| L1 fix | balanced | default | 6 | 79,270 | 79,270 | 0 |
| L1 fix | balanced | extended | 9 | 127,993 | 127,606 | 387 |
| L1 fix | lite | minimal | 4 | 29,770 | 29,770 | 0 |
| L1 fix | lite | default | 6 | 75,439 | 75,439 | 0 |
| L1 fix | lite | extended | 9 | 124,162 | 123,775 | 387 |
| L2 PR | balanced | minimal | 5 | 36,176 | 36,176 | 0 |
| L2 PR | balanced | default | 7 | 64,041 | 64,041 | 0 |
| L2 PR | balanced | extended | 11 | 132,812 | 129,016 | 3,796 |
| L2 PR | lite | minimal | 5 | 32,345 | 32,345 | 0 |
| L2 PR | lite | default | 7 | 60,210 | 60,210 | 0 |
| L2 PR | lite | extended | 11 | 128,981 | 125,185 | 3,796 |
| L3 release | balanced | minimal | 4 | 63,231 | 63,231 | 0 |
| L3 release | balanced | default | 5 | 86,217 | 86,217 | 0 |
| L3 release | balanced | extended | 8 | 147,762 | 140,398 | 7,364 |
| L3 release | lite | minimal | 4 | 59,400 | 59,400 | 0 |
| L3 release | lite | default | 5 | 82,386 | 82,386 | 0 |
| L3 release | lite | extended | 8 | 143,931 | 136,567 | 7,364 |

Proxy totals for balanced minimal/default/extended: L1 8,401 / 19,819 / 32,000; L2 9,044 /
16,011 / 33,204; L3 15,808 / 21,555 / 36,942. Lite totals: L1 7,443 / 18,861 / 31,042;
L2 8,086 / 15,053 / 32,246; L3 14,850 / 20,597 / 35,984.

L2 PR balanced default detail: 7 events (5 full-file, 2 excerpts; 5 mandatory, 2
conditional; 1 absent conditional edge), 64,041 cumulative bytes, 64,041 unique, 0 repeated,
16,011 proxy tokens, 60,245 full-file B, 3,796 excerpt B, 32,995 mandatory B, 31,046
conditional B, 63,654 non-payload context B, 387 illustrative task-payload B. L2 PR
balanced extended: 11 events (9 full-file, 2 excerpts; 5 mandatory, 6 conditional; 1
absent), 132,812 cumulative, 129,016 unique, 3,796 repeated overlap, 33,204 proxy tokens,
129,016 full-file B, 3,796 excerpt B, 32,995 mandatory B, 99,817 conditional B, 131,641
non-payload context B, 1,171 task-payload B. `ceremony_context_bytes` is defined as
cumulative bytes minus illustrative task-payload bytes; it includes task-record bytes and
all other context. Unique bytes are the sum over paths of the largest read extent; repeated
bytes are cumulative minus unique, exposed by excerpt/full overlap in extended views.

Tokenizer category is distinct from the proxy and optional (`--tokenizer auto` uses
`python3` + tiktoken; `off` or missing module/pre-cached encodings emits
`TOKENIZER_UNMEASURED`). The tokenizer helper blocks Python sockets before loading the
encodings, so it uses only pre-cached tiktoken data and never downloads over the network;
a cold cache fails to `TOKENIZER_UNMEASURED` instead of fetching.
With tiktoken 0.14.0, L2 PR balanced default is 14,741 `cl100k_base` / 14,770 `o200k_base`
tokens (cumulative = unique, repeated 0); extended is 31,453 / 30,413 / 1,040 overlap for
`cl100k_base` and 31,581 / 30,530 / 1,051 for `o200k_base`. L1 balanced default is
17,666 / 17,664; L3 balanced default is 19,341 / 19,423. These are tokenizer measurements
of the same illustrative slices, not observed host telemetry and not the gated proxy.

## 6. Recorded Host-Session Analyzer

The session mode analyzes supplied JSONL offline and emits the observed category separately:

`node scripts/measure-w2-baseline.mjs session --session-dir docs/internal/host-conformance/antigravity`

The 12 existing Antigravity captures are historical fixture evidence, **not W2.1b live
observations or a real-work baseline**. Aggregate usage coverage across the 12 captures is
**partial**: 0 complete, 12 partial, 0 absent sessions. A session classifies as absent
only when zero usage-bearing responses were observed, regardless of how many eligible
responses existed; mixed coverage is partial; full coverage is complete. 1,649 eligible
agent responses of which 383 are usage-bearing (1,266 responses carried no usage object,
so the observed usage rows are a measured subtotal, never presented as a complete total),
and no session with incomplete coverage is reported as fully measured; measured subtotals
are preserved without fabricating missing token values.
383 usage rows; host-reported input 1,278,182, output 197,675, thinking 159,214,
cache-read 17,620,384, total reported 1,475,857 tokens. Read events: 101. One session had
one `read_file` event with no output byte count (a denied read), so aggregate read bytes
are conservatively UNMEASURED; the 11 fully measured sessions give 1,414,226 cumulative
bytes, 1,413,289 unique bytes, and 937 repeated bytes. Read events are split into
full-file vs excerpt ranges, unique/cumulative/repeated bytes, and path classes
(workflow, protocol, template, task-record, spec, state, project, docs, source-or-other)
without emitting raw host paths. `user_input_events` counts recorded user-input events,
not approval interruptions; actual human messages and approval interruptions remain
UNMEASURED. Session mode supports the Antigravity stream-json shape (`init`,
`step_update`, and `result` events). Non-object JSON lines (`[]`, `null`, scalars) fail
with `MALFORMED_JSONL`; missing/unknown events and non-object `init`/`step_update`
payloads fail with `UNSUPPORTED_SESSION_SCHEMA`; empty or blank-lines-only session files
fail with `EMPTY_SESSION_FILE`; usage token values that are negative, fractional,
beyond `Number.MAX_SAFE_INTEGER`, arrays, or carry unknown fields fail with
`INVALID_USAGE_VALUE`; all exit 2. Missing usage fields are UNMEASURED, not zero. Session
unique bytes are exact read-unit uniqueness: distinct read units are keyed by
path + access + StartLine + EndLine, and overlapping different ranges are not
byte-unioned; repeated bytes equal cumulative bytes minus those distinct units. This is
narrower than a line-level union and is stated beside the read output
(`unique_bytes_definition=exact-read-unit-uniqueness-sum-distinct-path-access-start-end-units-not-content-union`).

## 7. Tooling, Runtime, and CI Overhead

- One Node ESM implementation (`scripts/measure-w2-baseline.mjs`) prevents Bash/PowerShell
  drift. Wrappers fail with exit 2 when Node or the engine is missing; engine errors exit 2
  with `W2_ERROR|<code>|...`.
- Shared deterministic fixtures live under `scripts/tests/fixtures/w2-baseline/` (34 files);
  both shells run equivalent tests (`run-w2-baseline-tests.sh`: 130 checks;
  `.ps1`: 123 checks, local single runs), including Bash/PowerShell output parity in
  the Bash suite (skipped with a notice if `pwsh` is unavailable, matching repository
  patterns).
- Runtime (local WSL, single-run observations; host load varies): corpus ~2 s, lifecycle
  ~8-11 s, read-chain ~3 s with tokenizer / ~2-6 s tokenizer-off, session directory <1 s.
- CI: fixture tests are added to `linux-code-b` and `windows-code-d` (full lane only), adding
  their local test runtime to full PR runs. The pinned full-corpus check (corpus, lifecycle,
  read-chain, both shells) is a separate job gated to `schedule` and `workflow_dispatch` with
  `fetch-depth: 0`; it does not run in ordinary PR CI. The job uses the existing Node
  runtime and treats tokenizer measurements as optional when `python3`/`tiktoken` is absent.
  Full clones can have deeper history than this local shallow clone; only pinned constants
  and the W1 sample are compared.
- Existing strict gates and the `7508b3c` provenance anchor are preserved; measured inputs
  are untouched.

## 8. Validation and Review Status

Local validation results for this implementation (post-correction-pass):

- Fixture/parity suites: Bash 232 passed / 0 failed; PowerShell 224 passed / 0 failed,
  including fail-closed fixtures for non-object JSONL, unknown events, bad payloads,
  malformed usage values (arrays, negative, fractional, unsafe, unknown-field), empty and
  blank-lines-only session files, the first-parent-to-merge attribution regression, the
  canonical/non-canonical Task Record path fixtures, and the permanent eight-category
  shallow-topology regression in both shells: (1) identical target measured from inside
  and outside it produces identical output; (2) complete history with available merge
  base is complete; (3) an older shared shallow boundary with complete PR history stays
  complete (shared older ancestry is excluded); (4) genuine branch-exclusive shallow
  truncation is disclosed; (5) unavailable merge base retains the landed PR; (6)
  available merge base different from the first parent (synced branch) is recognized and
  never marked incomplete; (7) linked-worktree shallow path resolution works; (8)
  unreadable boundary metadata fails explicitly (exit 2) instead of silently inferring
  complete history. Coverage sessions are generated synthetically at runtime so the
  shared fixture count is unchanged.
- Pinned baseline strict checks: corpus 18/18, lifecycle 10/10, read-chain 13/13, all PASS
  at `c474950` in both wrappers; Bash/PowerShell outputs are byte-identical (after CR
  normalization) for corpus, lifecycle, read-chain tokenizer-auto, and session directory.
- Shallow/complete-history equivalence: recent-history lifecycle sample results are
  equivalent in complete-history and equivalent-depth shallow fixtures; shallow boundary
  roots are reported as shallow cut points, never genuine nested merges, and PRs with a
  missing or genuinely truncated branch history keep their landed file scope while
  disclosing `TOPOLOGY|branch_measurement_incomplete` per PR with a `branch_history` state
  (`complete`, `shallow-cut`, or `unavailable`). A boundary truncates a PR's branch
  measurement only when it is a member of the measured p1..p2 history: reachable
  from the branch head but not from the first parent. A boundary outside p1..p2
  (unrelated main-side commits, shared older ancestry) never truncates the PR;
  the shallow file is resolved
  absolutely against the target repository, and unreadable boundary metadata fails
  explicitly. Corrected pinned evidence: 3 incomplete measurements (merge-base-unavailable
  PRs 651, 652, 656) and 169 complete PR measurements; the previous 166 shallow-cut
  classifications were shared older ancestry and are not forced back. Permanent
  dual-shell fixtures cover the reviewer reproduction (an unrelated seven-commit
  main-side branch merged before a one-commit feature PR stays complete at depths
  4 and 5, matching the complete clone), genuine feature-side truncation via a
  **synced feature branch** (the sync merge gives p2 a second ancestry path to
  the merge base while its first-parent history is cut: complete 7 commits,
  depth-5 4 commits shallow-cut, depth-4 3 commits shallow-cut, depth-2 base
  unavailable), and a mutation proof showing both suites fail when the
  truncation test is disabled.
- Existing dual-shell gates: reference validation, execution-control strict validation
  (`VALID|RECORDS=141`), behavioral contracts, token budgets, per-task, ceremony,
  tokenizer-delta, Turbo, benchmark task cards/tests, math labels, workflow invocation,
  CI classification tests (PowerShell 109/0), execution-control fixtures, token-budget
  tests, changelog gate, `git diff --check`, and Bash/PowerShell syntax checks all pass.
- Independent audit: one audit pass completed. Its actionable findings were fixed: session
  JSONL shape validation and negative fixtures, socket-blocked pre-cached-only tokenizer,
  one shared read-chain view summarizer, strict missing-key failure, dead-code removal,
  PowerShell probe skip in the Bash parity test, and replacement of unfinished evidence
  with the results above and the exact inventory below. The fixes were rechecked with the
  test suites and pinned checks above.
- Independent source review (second pass): HOLD verdict with one targeted correction
  pass authorized. Corrections applied within the existing scope: first-parent-to-merge
  landed PR attribution with merge-base-to-branch-head documented as the proposed-branch
  rule and an unrelated-main-file regression; canonical `docs/tasks/TASK-YYYY-MM-DD-slug.md`
  Task Record detection with permanent positive/negative fixtures; strict session usage
  validation (malformed, negative, fractional, unsafe, array, unknown-field values and
  empty files rejected) with eligible/usage-bearing/missing-usage coverage categories;
  bounded field-aware policy-null classification that keeps substantive negative
  statements substantive; and separated source-blob vs excerpt byte terminology with
  read-unit uniqueness versus content-coverage clarifications. Pinned corpus field
  totals were recalculated at `c474950` (required substantive 4,621, policy-null 830) and
  the pinned strict constants updated and re-verified. Maintainer review and acceptance
  remain pending; this report does not claim acceptance.

The full uncommitted patch and its SHA-256 are delivered outside the patch because a patch
cannot contain its own digest. Stop before commit, push, issue mutation, PR, tag, or
release.

## 9. Exact File Inventory (45 files)

The original W2.1a patch was 38 files. The authorized correction pass added 7 fixture
files (5 invalid-session usage-validation negatives and 2 canonical Task Record
detection negatives) and modified no additional tracked files, for 45 files total. All
45 files remain inside the W2.1a scope; no tracked file outside this inventory is
touched.

Modified tracked files (4):

- `.github/workflows/ci.yml`
- `CHANGELOG.md`
- `docs/BENCHMARK-METHODOLOGY.md`
- `docs/BENCHMARKS.md`

New documentation and governance files (3):

- `docs/internal/2026-12-20-w2-1-real-world-baseline.md`
- `docs/roadmaps/engineering-effectiveness-maintainability-roadmap.md`
- `docs/tasks/TASK-2026-12-20-w2-1a-offline-real-world-baseline.md`

New engine and wrapper files (3):

- `scripts/measure-w2-baseline.mjs`
- `scripts/measure-w2-baseline.sh`
- `scripts/measure-w2-baseline.ps1`

New test suites (2):

- `scripts/tests/run-w2-baseline-tests.sh`
- `scripts/tests/run-w2-baseline-tests.ps1`

Shared fixtures (33; the original 26 plus 7 added by the authorized correction pass):

- `scripts/tests/fixtures/w2-baseline/mini-repo/PROMPTKIT.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/docs/STATE.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/docs/tasks/TASK-2026-01-01-alpha.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/docs/tasks/TASK-2026-01-01-alpha.scope-1.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/docs/tasks/TASK-2026-01-02-beta.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/docs/tasks/TASK-2026-01-03-gamma.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/docs/tasks/TASK-not-canonical-fixture-name.md` (correction pass: canonical-detection negative fixture, non-canonical basename)
- `scripts/tests/fixtures/w2-baseline/mini-repo/examples/nested-task-records/docs/tasks/TASK-2026-01-01-nested.md` (correction pass: canonical-name file inside a nested example repository, negative fixture)
- `scripts/tests/fixtures/w2-baseline/mini-repo/protocols/code-quality-gate.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/protocols/context-economy.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/scripts/tests/fixtures/ce-capture/ce-escalation/src/auth/session.ts`
- `scripts/tests/fixtures/w2-baseline/mini-repo/templates/agent-directive-lite-template.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/templates/agent-directive-template.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/templates/pull-request-template.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/workflows/commit.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/workflows/fix.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/workflows/pr.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/workflows/route.md`
- `scripts/tests/fixtures/w2-baseline/mini-repo/workflows/ship.md`
- `scripts/tests/fixtures/w2-baseline/sessions/basic/session.jsonl`
- `scripts/tests/fixtures/w2-baseline/sessions/no-usage/session.jsonl`
- `scripts/tests/fixtures/w2-baseline/sessions/partial-usage/session.jsonl`
- `scripts/tests/fixtures/w2-baseline/sessions/unmeasured-read/session.jsonl`
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/array.jsonl`
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/null.jsonl`
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/scalar.jsonl`
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/unsupported-event.jsonl`
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/bad-step-update.jsonl`
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/bad-usage-array.jsonl` (correction pass: array usage payload)
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/negative-tokens.jsonl` (correction pass: negative token value)
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/fractional-tokens.jsonl` (correction pass: fractional token value)
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/unsafe-tokens.jsonl` (correction pass: beyond-safe-integer token value)
- `scripts/tests/fixtures/w2-baseline/invalid-sessions/unknown-usage-field.jsonl` (correction pass: unknown usage field)
