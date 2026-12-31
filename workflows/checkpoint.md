# Session Checkpoint & Handover Workflow

## Fast Shorthand
Trigger anytime with: `pk:checkpoint` (or `pk:handoff`)

## Mission
Compress state to a snapshot, persist to `docs/STATE.md`, emit a **Handover Prompt** (identity, authority, stop/resume) for a fresh chat. Receiver regains only what records verify; missing/conflicting boundary = blocked, not approved.

---

## Preconditions & When to Checkpoint
- **Milestone Closeout**: a milestone/epic/phase completed. Sync state to `docs/STATE.md` and have the completed work **staged and committed before advancing** — the only checkpoint form that requires a commit.
- **Dirty-Tree Rule (Mid-Session / Handoff)**: at every non-closeout trigger, a **dirty tree is permitted and expected**. Record what is uncommitted (modified, staged, untracked) and why intentional; do not stage/commit merely to satisfy the checkpoint. The receiver resumes from the recorded state, not a commit.
- **Context Saturation**: session exceeded 20-30 turns, or token lag/memory drift is showing.
- **Task Switch / Boundary**: switching tasks, ending the day, or handing off.

---

## 4-Phase Checkpoint Protocol

Phases: 1 Workspace Delta Audit -> 2 Invariant & State Synthesis -> 3 Pre-Handover Hygiene Scan -> 4 docs/STATE.md Sync & Handover Generation.

---

### Phase 1: Workspace Delta Audit

Inspect repo state first:

1. **Branch Freshness Preflight**:
   ```bash
   git rev-parse --abbrev-ref HEAD
   git rev-parse HEAD
   git rev-list --left-right --count HEAD...@{upstream}
   ```
   `pk:doctor` `branch-freshness` computes the same comparison read-only (no fetch). Behind > 0: halt as `checkpoint_due`/`BLOCKED` until merged/rebased (diverged reports both). Stale-base only with recorded human acknowledgement in Verification Evidence. Detached HEAD/missing upstream degrades to a recorded `SKIP`, never a silent pass. Record branch and `HEAD` here.
2. **Branch & Recent Commit**:
   ```bash
   git branch --show-current
   git log -n 1 --oneline
   ```
3. **Uncommitted Modifications**:
   ```bash
   git status -s
   git diff --stat
   ```
4. **Active Test Suite Status**:
   Tests pass / fail (expected red loop in `pk:debug`) / unverified?

---

### Phase 2: Invariant & State Synthesis

Structure the session's vital signals:

1. **Core Objective**: primary problem solved.
2. **Completed Milestones**: implemented and verified this session (files, endpoints, schemas).
3. **Locked Architectural Invariants**: decisions the next session must not undo (e.g. UUIDv7 keys, HttpOnly sessions not localStorage, Zod boundary schemas).
4. **Active Blockers & Open Questions**: unresolved, failing, or awaiting input; when relevant, include open proposals, provisional assumptions, rejected candidates, decision/research status, and pending outcome observations; none of these are approved guidance or measured outcomes. Never mark any outcome measured without evidence.
5. **Immediate Next Step**: what the very next turn must accomplish.
6. **Delegated & Assumed Decisions**: "you decide" / Decision-Budget Assumption Records (slug, choice, one-line rationale); batch review beats interrupt review. When relevant, carry existing approved goal/principle references and decision/research status into existing invariant, blocker, verification, or next-action fields only; add no mandatory field.

---

### Controlled & Release-Critical Work Checkpoint Contract

For Level 2 (Controlled) and Level 3 (Release-Critical) Work, checkpointing is a durable execution gate linking `docs/tasks/<task-id>.md` in addition to the existing workspace audit and handover prompt. Level 0 (Direct) work stays in-conversation without writing to `docs/`. Level 1 (Standard) work updates `docs/STATE.md` or session notes directly without requiring a Task Record file:

- **Default policy**: **Soft Checkpoint** near 60 min, **Hard Checkpoint** at/before 90 min, unless the Task Record sets another policy. Nudge ~15 turns, hard ~30 (L2/L3 hard-stop; L1 advisory, `pk:sync` recovery).
- **Session Fatigue Meter**: append `Session: ~<n>/30 turns — consider pk:checkpoint` as a labelled estimate; unknown -> `Session: not measured`. Never fake precision.
- Event-driven checkpoints: milestone, task switch, scope expansion, handoff, compaction, detected drift (dropped callouts, missing telemetry, skipped `ask_question`).
- Record thresholds + host capability. Host cannot observe/stop live generation -> `POLICY_LIMITATION`; never claim mechanical timer enforcement.
- Checkpoint Record (`docs/tasks/<task-id>.checkpoint-<sequence>.md`): task identity, `Ceremony Level`, state, objective, completed/remaining, changed files, branch/revision, decisions/invariants, blockers, exactly one next action (mirrored in `templates/execution-checkpoint-lite-template.md`). Full form adds specification, verification/CI, scope changes (`templates/execution-checkpoint-template.md`); Lite never duplicates evidence the Task Record owns.
- **Progressive Checkpoint Compliance Tiers**:
  Tier binding anchors via a resolvable Task Record (`Ceremony Level`/`Work Classification`); unlinked claims are mechanically unverifiable and rely on the honest `workflows/route.md` declaration. Downgrade prevention binds whenever a Task ID resolves: never claim a lower level than the linked task:
  - **Level 0 (Direct)**: no execution-control/state writes to `docs/`; checkpoints stay in-conversation. `docs/tasks` records fail validation (`POLICY_LIMITATION`).
  - **Level 1 (Standard)**: `quick` tier. Declared via `Ceremony Level: Level 1 (Standard)` (or `1`). Requires ten canonical labels (`Record Type`, `Checkpoint ID`, `Created`, `Execution State`, `Objective`, `Remaining Work`, `Blockers` with concrete value or `None identified`, `Next Action`, `Resume Condition`, and `Recorded By`). `Task ID` is optional; when absent, the field may be omitted or state `N/A — no Task Record (Level 0/1)` without emitting `TRACEABILITY_MISSING`. A supplied unresolved `Task ID` emits `TRACEABILITY_MISSING`. Other full-contract labels that cannot be established degrade explicitly with `POLICY_LIMITATION` marks.
  - **Level 2 (Controlled)**: `lite` tier by default — the 17-label Lite form (`Record Form: Lite`) bound to a resolvable canonical Task Record, with evidence left in that record. Opt-in strict evidence keeps the `full` tier.
  - **Level 3 (Release-Critical)**: `full` tier. Mandatory durable execution gate requiring all 20 canonical checkpoint labels and a resolvable canonical Task Record. Placeholders are strictly prohibited. Absent `Ceremony Level` defaults fail-closed to the `full` tier.
- **Canonical Checkpoint Templates**: follow [`templates/execution-checkpoint-template.md`](../templates/execution-checkpoint-template.md) (Quick L1; Full opt-in strict L2/L3) or [`templates/execution-checkpoint-lite-template.md`](../templates/execution-checkpoint-lite-template.md) (ordinary L2).
- `checkpoint_due`, `blocked`, `paused`, `handoff_ready` are stop states: no edits, commits, PR actions, or task switches until the resume condition is met. Read-only diagnosis that changes no state may continue.
- Handoff Record (`docs/tasks/<task-id>.handoff-<sequence>.md`) required at session/role boundary, handoff state, major milestone. Receiver validates task ID, revision, changed files, acceptance, invariants, blockers, next action before editing.
- **Milestone sign-off scope (M1 -> M2 boundary)**: a sign-off/approval/"continue" closes only the milestone whose evidence it cites. It authorizes no invented requirement and no next-milestone code unless (a) the spec states that milestone's requirements and (b) a Task Record authorizes it. Missing either: record a Pending Human Action, keep working current-milestone verification/docs/diagnosis; approval language is never permission to select the next milestone's scope.
- Scope changes need a linked Scope Change Record ([`templates/execution-scope-change-template.md`](../templates/execution-scope-change-template.md)) before changing objective, files, acceptance, dependencies, non-goals, risk, or verification. Expansion needs human confirmation or a separate Task Record.
- New requirements mid-implementation are intercepted, never silently absorbed — see the New-Requirement Interception table in `workflows/sync.md` (doc-only appends, Scope Change Records, planning re-open `partial`, Later ledger).

#### Checkpoint Importer Field Mapping

Importer maps `/handoff`/free text onto the canonical labels in [`templates/execution-checkpoint-template.md`](../templates/execution-checkpoint-template.md) / [`templates/execution-checkpoint-lite-template.md`](../templates/execution-checkpoint-lite-template.md). Quick deltas:

| Label group | Quick (L1) | Degrades to (when unmappable) |
| :--- | :--- | :--- |
| `Record Type`, `Checkpoint ID`, `Created` | required (`Created` from git; unstable Checkpoint ID stays visible/unresolved) | n/a |
| `Recorded By` | required | `POLICY_LIMITATION` |
| `Task ID` | optional | `TRACEABILITY_MISSING` (full); `N/A - no Task Record (Level 0/1)` (quick) |
| `Specification`, `Checkpoint Type`, `CI Evidence` | optional | `POLICY_LIMITATION` |
| `Execution State`, `Objective`, `Remaining Work`, `Next Action`, `Blockers`, `Resume Condition` | required (Blockers: value or `None identified`) | `not measured` |
| `Completed Work`, `Locked Decisions and Invariants`, `Verification Evidence`, `Scope Changes` | optional | `not measured` |
| `Changed Files` | optional (from git) | `not measured` |
| `Branch / Revision` | optional (from git) | n/a |

Importer emits `Ceremony Level` whenever known (`quick` re-validates at quick). L0 refused (`REFUSED-L0`); unlabeled fails closed to `full`. `QUICK-VALID` (ten quick labels at L1; full-only gaps `POLICY_LIMITATION`, never full-valid), `FULL-VALID` (20 labels + resolvable Task ID), else `DRAFT-INCOMPLETE`. Exit 0 only for the two VALID verdicts. A resolvable Task Record owns the tier: a lower payload claim is a downgrade (`POLICY_LIMITATION`), draft takes the record's level. Unresolvable `Task ID` stays visible/unresolved, so re-validation fails the same way.

`docs/STATE.md` is a projection owned by `pk:checkpoint`; the Task Record (`docs/tasks/<task-id>.md`) is the Local Task Source. At a boundary the receiver validates Task ID, revision, changed files, acceptance, blockers, invariants, next action before editing; mismatch stays `blocked`/`checkpoint_due` until reconciled. Harness sessions bind to #516: `workflows/auto.md --until review`.

#### State Mutation Contract (single arbitration rule)

No workflow invents STATE semantics. Section writers:

- **§2 Milestone & Task Progress**: `pk:tasks` (decomposition sync) and `pk:checkpoint` (phase sync).
- **§3/§3A Working Set & Projection**: `pk:checkpoint` stewards; `pk:tasks` adds spec links only.
- **§4 Locked Invariants**: human-stated only (`pk:onboard` handoff / `pk:checkpoint` with recorded approval); never from inference.
- **§4A Candidate Learnings**: any workflow may stage; promotion requires the recorded human decision per `protocols/context-sync.md` §3.1.
- **§§8–9 Session logs and spend**: the owning workflow appends.

Writers touch only their sections; conflicts surface to the human, never silently overwritten. Task Record overrides STATE.

---


### Optional Release-Evaluation Handoff

For a QA/Reviewer -> Release Coordinator release handoff, include this fragment in the Checkpoint Record, Handoff Record, and `docs/STATE.md` projection. The evaluation and Task Record stay authoritative; this is a projection, not an approval record.

- **Evaluation ID**: `[stable release-evaluation identifier or N/A]`
- **Release Candidate Commit**: `[exact PromptKit OS candidate revision or N/A]`
- **Preliminary SemVer Candidate**: `[candidate version or no candidate]` with status `preliminary`
- **QA Status**: `[QA/Reviewer result, findings reference, and review state or N/A]`
- **Unresolved Blockers**: `[named blocker, owner, and resolution condition, or none recorded]`
- **Requested Release Coordinator Decision**: `[one explicit next human action]`
- **Source Evaluation / Task Record**: `[authoritative evaluation and task-record paths or N/A]`
- **Handoff Status**: `[Ready for Coordinator Review | Blocked | Deferred | N/A]`

Preliminary SemVer is not an Approved Release Version; handoff, QA status, empty blockers, or a requested decision approve nothing. `pk:checkpoint` must not tag/push, create releases, publish changelogs, do remote ops, deploy, or roll back — that stays with `pk:ship` and the Release Coordinator.

---

### Phase 3: Pre-Handover Hygiene Scan

Record complete workspace state before switching, including intentional uncommitted changes:
- **A dirty tree is not a defect at this checkpoint.** Mid-session/handoff: capture uncommitted work as-is; only milestone-closeout requires committing first (Preconditions).
- No secrets (`.env`, tokens) untracked in working files. Debug probes (`[DEBUG-xxxx]`) cleaned up or intentionally active. Stable-milestone uncommitted work: suggest `pk:commit` before switching; otherwise preserve it explicitly in the record.

---

### Phase 4: docs/STATE.md Sync & Handover Prompt Generation

0. **State Health Preflight (guard before writing)**:
   Read `state-guard:` in `PROMPTKIT.md` (`lines=`, `tokens=`, `commits=`; defaults 500 / 6,000 / 25; `off` disables). Measure `docs/STATE.md`: lines, tokens `(bytes + 2) / 4`, commits since last change (`git rev-list -1 HEAD -- docs/STATE.md`, then `git rev-list --count <sha>..HEAD`). `pk:doctor` `state-freshness` reports the same; either source is authoritative. `STALE(bloat: eligible)` means at least one archivable entry exists under the retention contract below (not a guarantee that archiving alone restores the guard); `irreducible` means none does.
   - Within guard: continue; record the three numbers in the Task Record's Verification Evidence (checkpoint's own exists only on Full/L3).
   - At 90%-100% of either size guard (neither over 100%), `pk:doctor` reports `WARN(near guard)` with headroom: advisory (exit `0`), continue, but flush before writing if eligible entries exist. Either guard over 100% = `STALE(bloat: ...)`; flush required before updating.
   - Over a threshold, or trailing HEAD by >= `commits=` -> run the **one-step archival flush** first. Archive only this workflow's boundary blocks under the **Canonical Retention Contract**:
     - **Section 2 (`Milestone & Task Progress`)**: checked tasks (`- [x]` / `- [X]`) only; unchecked `[ ]`/`[/]`/`[!]` and prose stay live.
     - **Section 5 (`Known Blockers, Risks & Open Questions`)**: explicitly checked resolved entries (`- [x]` / `- [X]`) only. Unchecked entries and legacy prose (including `"not resolved"`, `"to be resolved"`, or undated prose mentioning `"resolved"` without `- [x]`/`- [X]`) stay live until explicitly marked `- [x]`/`- [X]`.
     - **Section 8 (`Session Continuity Log`)**: retain the **10 newest valid dated individual rows** (not 10 unique dates) among structurally complete 4-cell table rows (leading and trailing unescaped `|`, 4 cells respecting escaped `\|` and backslash parity; incomplete rows or rows whose inline HTML comments contain unescaped `|` stay live conservatively without consuming retention slots), ranked by valid Gregorian ISO date (`YYYY-MM-DD`, years `0001`–`9999`, leading/trailing whitespace trimmed only) descending, with **later physical file line number winning same-date ties**. Undated, placeholder (`not tracked`), or invalid-date rows stay live without consuming retention slots.
       - **Active-session protection**: canonical marker is bracketed `[ACTIVE]` (case-insensitive) placed in the `Milestone / Focus` cell (recognized in any non-date cell; HTML comments never manufacture `[ACTIVE]`). `[ACTIVE]` rows inside the top 10 consume their normal slot; `[ACTIVE]` rows ranked > 10 are protected **in addition** to the top 10 (multiple `[ACTIVE]` rows are all protected). Lifecycle: (1) new session with no matching active row -> append one `[ACTIVE]` row; (2) continuing session -> update the identified active row in place; (3) interrupted session -> preserve `[ACTIVE]`; (4) confirmed closure with an identified active row -> update that row and remove `[ACTIVE]` (never append a closed row as a substitute for clearing an identified active row); (5) confirmed closure without an identified active row -> append a closed row if appropriate; (6) ambiguous or stale `[ACTIVE]` rows -> preserve conservatively and report the discrepancy rather than guessing (read-only `pk:doctor` never auto-expires or removes `[ACTIVE]`). Never archive a known current in-progress session even if `[ACTIVE]` is absent.
     - **Section 9 (`Session Spend Ledger`)**: independent of Section 8 and wall clock; evaluate structurally complete 5-cell table rows (leading and trailing unescaped `|`, 5 cells respecting escaped `\|`), parse a valid Gregorian ISO date prefix (`YYYY-MM-DD`, years `0001`–`9999`) followed by end-of-cell or whitespace, anchor to Section 9's newest valid date, and make rows with `date < newest - 30 days` (`newest - date > 30`) eligible (`date >= newest - 30 days` stays live). Undated, placeholder, structurally incomplete, or invalid-date rows stay live conservatively without shifting the anchor.
     - Ignore fenced code blocks (including comment delimiters inside fences) and never manufacture headings, markers, dates, or `[ACTIVE]` tokens by stripping HTML comments; any physical line touched by a multiline HTML comment (opening, continuing, or closing) stays live conservatively so single-line archival never strands a multiline comment, while harmless complete trailing single-line comments on valid entries stay eligible. Never archive open tasks/blockers/candidate learnings; never touch Sections 3, 4, 4A, 7. Append-only under the State Mutation Contract, not a rewrite of others' sections.
   - Record pre/post measurements, archived lines, and whether eligible entries were exhausted (or zero eligible) in the Task Record's Verification Evidence (Full checkpoint's when that form applies). Claim `restored` only if post-flush lines/tokens are at/below threshold. Nothing eligible (or still over after exhausting eligible entries): record the overage and use the bounded Section 1 compaction path; never write past the guard silently.

   **Deterministic rollover recipe (append-only, no row-by-row counting)**:

   1. Measure the pre-state and keep the two numbers: `wc -l < docs/STATE.md; echo $(( ($(wc -c < docs/STATE.md) + 2) / 4 ))` → `PRE_LINES PRE_TOKENS`.
   2. Archive each **maximal contiguous run** of eligible complete entries as a separate archival block (Sections 2, 5, 8, and 9 per the Canonical Retention Contract above). Never include an ineligible, retained, or `[ACTIVE]` entry merely to make a block contiguous, and never split an individual row or task entry; a partial block stays live.
   3. Append blocks to `docs/STATE-ARCHIVE.md` under `## Archived YYYY-MM-DD`, live-file order, byte-for-byte. No renumber/re-sort/re-word/re-wrap.
   4. Delete exactly those blocks from `docs/STATE.md` in one edit; leave all else untouched, table rows contiguous.
   5. Verify: `POST_LINES POST_TOKENS` from step 1's formula; archived lines = appended lines; `git diff --stat` touches only the two files; re-read `pk:doctor` `state-freshness`.
   6. Still over: repeat once for the next maximal contiguous eligible block. Nothing eligible: record the overage, do not write past it, use compaction below.

   **Bounded Section 1 compaction path (`STALE(bloat: irreducible)`, human-approved only)**:

   On `STALE(bloat: irreducible)` (nothing archivable): do not waive the guard, raise `tokens=`, or claim `restored` without re-measuring.

   1. Condense Section 1 prose to current position, open decisions, authoritative links; drop superseded history.
   2. Move superseded blocks to `docs/STATE-ARCHIVE.md` (`## Archived YYYY-MM-DD`), append-only, preserving authoritative links and the live pointer.
   3. Never touch Sections 3/4/4A/7 or another writer's section.
   4. Record approval, pre/post compaction lines/tokens, and moved lines in Verification Evidence; re-run `pk:doctor` to confirm `state-freshness`.

1. **Synchronize docs/STATE.md on Disk**:
   If `./docs/STATE.md` exists, update it:
   - Check off completed tasks in Section 2 (`- [x] TASK-XX: ...`).
   - Update `Last Updated` date and overall status.
   - Update Section 3 (`Active Working Set`) with files in flight and test commands.
   - Section 4 (`Locked Technical Invariants`): recorded-human-approval rules only. Inferred or tentative rules go to Section 4A as **Candidate Learnings** (`pending`, `protocols/context-sync.md` §3.1); checkpointing/persistence/rereading never promote them.
   - Record active blockers in Section 5 (`Known Blockers, Risks & Open Questions`).
   - Set the prioritized next tasks in Section 7 (`Next Immediate Actions`).
    - Update Section 8 (`Session Continuity Log`) following the active-session lifecycle above — append one `[ACTIVE]` row for a new in-progress session, update the identified `[ACTIVE]` row in place on continuing mid-session checkpoints (keeping `[ACTIVE]` across interruptions), update that identified row and clear `[ACTIVE]` on confirmed closure (never append a second closed row as a substitute for clearing it; append a closed row only when no matching active row exists, and preserve ambiguous/stale `[ACTIVE]` rows conservatively):
      `| YYYY-MM-DD | [Agent/Author] | [Active Task/Milestone] | [Summary of work & decisions] |`
    - Append one Session Spend Ledger row (Section 9; skip trivial <~5-turn no-workflow sessions):
      `| YYYY-MM-DD (focus) | [turns] | [measured in/out or host telemetry unavailable] | [measured estimate or not measured] | duration=[value]; repairs=[count or not tracked]; interventions=[count or not tracked]; verification=[result or not tracked]; outcome=[accepted/rejected/incomplete/blocked/not tracked] |`
      and refresh its Running-total line.
    - **Table Integrity Invariant**: Keep table rows strictly contiguous (zero blank lines between rows); escape literal pipes as `\|` (even in inline code or markers); format each row on a single physical line (use `<br>` for multi-line cells).
      - **Honest Telemetry Rule** (every ledger row): record only host-measured values. Metered: copy input/output counts to `Measured in/out`, cite source. Unmetered: `host telemetry unavailable` + `not measured` — never a `turns x 8k`-`15k` range, midpoint, or inferred spend figure. `Running total` sums measured only; all-unmeasured reads `not measured`. An inferred range is not billing telemetry, actual spend, or a token count. Keep labelled estimates (e.g. checkpoint context pressure) out of spend columns.
      - **Process Evidence**: duration, repairs, interventions, verification, outcome in `Note`. Unavailable -> `not tracked`; never infer `0`/`passed`/`accepted`. Avoided rework -> `not measured` without comparative evidence.
      - **Compatibility & Authority**: keep five columns and history, no silent backfill. Host transitions/conflicts go to the Continuity Log or Task Record (concise reference here). The ledger is operational telemetry, not CPAC benchmark evidence; comparisons follow `docs/BENCHMARK-METHODOLOGY.md`.
      Per-turn cards stay in chat; the ledger is the only durable spend artifact.
    No `docs/STATE.md` yet: offer to scaffold from `templates/state-tracker-template.md`.

    Before writing, run `bash scripts/check-checkpoint-ignore.sh --root .` (PS: `pwsh -NoProfile -File scripts/check-checkpoint-ignore.ps1 -Root .`). Copy any `POLICY_LIMITATION|CHECKPOINT_IGNORE` line verbatim to Verification Evidence; still write. Escape pipes `\|` in table cells (`VALID|RECORDS=28` etc.), unescaped only outside tables. Exit 2 (`INCOMPLETE`) = unmeasured, never OK. Never `git add`/`-f`/commit/`!`-negate past the author's ignore rule.

2. **Generate Clean Handover Prompt**:
   Emit a self-contained copy-paste prompt for a fresh chat.

   Sections 1-6 **required for every task** (incl. L0/L1 with no Task Record: `N/A — no Task Record (Level 0/1)`, never delete the field). Section 7 optional, release-evaluation only.

   Field names mirror [`templates/execution-handoff-template.md`](../templates/execution-handoff-template.md): a **projection of the canonical records**, never a second source of truth. Populate boundary fields from the records; a summary here is not new authority, a blank is not a default. Acceptance criteria keep their Task Record binding (`workflows/tasks.md` Phase 3): evaluated at `awaiting_review`; `awaiting_review` -> `completed` may follow the owner-authorized commit without re-evaluation.

Prompt must carry stop states explicitly (`checkpoint_due`, `blocked`, `paused`, `handoff_ready` (mid-session handoff, not a milestone closeout)).

Skeleton (from canonical records; full list in [`templates/execution-handoff-template.md`](../templates/execution-handoff-template.md)):

- **Section 1 Identity and Authority**: Task ID/Record, Specification, Checkpoint/Handoff Records, Approval Boundary (cite source), Sender -> Receiver, Branch/Revision, Changed Files incl. uncommitted (`git status -s`).
- **Section 2 Objective, Milestone, and Execution State**: Milestone / Objective, Execution State, Completed, Remaining `AC-*`, Acceptance Criteria, Locked Technical Invariants (Do Not Undo).
- **Section 3 Blockers…**: Blockers/Resume, Pending Human Actions, Resume Condition, Scope Constraints.
- **Section 4 Verification Evidence**: Command -> Result @ Revision, current vs historical (historical is NOT re-run this turn), Not Verified.
- **Section 5 Next Action**: exactly one prioritized action.
- **Section 6 Receiver Validation - before any edit**: identity/spec match; revision/changed-files match or differences recorded; remaining `AC-*`, invariants, scope constraints understood; blockers/resume valid; one next action, no implicit expansion.
- **Section 7 (optional)**: the `Optional Release-Evaluation Handoff` fragment above, release transfers only.

**Receiver-validation gate**: complete Section 6 before any edit. Missing/conflicting/stale identity/authority fields do **not** default to approval or completion: stay `blocked`/`checkpoint_due`, reconcile with the human first, record it in the Handoff Record. Read-only diagnosis may continue while blocked; never rewrite scope/invariants/acceptance from inference. `pk:route` (`protocols/context-sync.md` Section 8) recovers the projection; this block adds identity/authority/stop-resume fields STATE alone lacks.
---

## Example Checkpoint Output

Worked TASK-304 handoff example: `docs/references/checkpoint-examples.md` (illustration, not a rule).

---

## Post-Merge Synchronization Hook

Separate **post-merge state reconciliation** (always in scope) from **optional workspace mutations** (confirmation-gated).

### 1. Inspect First (read-only)

`git status -s` + `git branch --show-current` first. Record branch, uncommitted paths, other-task/agent ownership. No switch/pull/stash/delete during inspection.

### 2. Reconcile Task State (always in scope)

- Identify the merged task (`TASK-XX` / `<task-id>`).
- Reconcile its Task Record completion evidence (`docs/tasks/<task-id>.md`) for L2/L3.
- Mark the completed task (`- [x] TASK-XX: ...`) in the active milestone in `docs/STATE.md`.
- Section 3 (`Active Working Set`): merged task owns it -> reset for the next task; unrelated task owns it -> preserve its entries, update only the merged task's projection.
- Append a completion record to Section 8 (`Session Continuity Log`):
  `| YYYY-MM-DD | Assistant (pk:checkpoint) | Post-Merge Sync | PR for <task-id> merged into main; Task Record and docs/STATE.md reconciled; workspace mutations: <performed or skipped — reason> |`

### 3. Workspace Mutations (optional, confirmation-gated)

Optional conveniences only: `git checkout main`, `git pull origin main`, `git branch -d <feature-branch>`, `git stash`. Do not run any of them automatically. Get explicit human confirmation before switching branches, pulling remote changes, or deleting a local branch, naming exact command and target branch.

Never stash or otherwise mutate uncommitted changes that belong to another active task or another agent's worktree. Leave and report them; a merge announcement authorizes no cleanup of another task's work.

---

## Project Closeout Record (COMPLETED transition)

On project finish (`docs/STATE.md` Overall Status `COMPLETED`: milestones closed, release evidence archived, zero open blockers), seal the ledger with this closeout record at its end:

```markdown
## Project Closeout (Definition of Done)
- **Completed**: [YYYY-MM-DD] · **Scope delivered**: [milestones shipped]
- **Measured spend**: [in/out totals with per-session sources, or not measured]
- **Estimated spend**: [sum of per-task payloads for work done]
- **Variance**: [measured vs estimated on measured sessions, or not measurable]
- **Gates held**: [contract suite, budgets, references at closeout SHA]
```

No ledger rows after `COMPLETED`. This is the receipt efficiency claims reconcile against (estimated vs measured).

---

## Related References
- Navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md)
- Schemas: [`execution-checkpoint-template.md`](../templates/execution-checkpoint-template.md), [`execution-handoff-template.md`](../templates/execution-handoff-template.md), [`execution-task-record-template.md`](../templates/execution-task-record-template.md), [`state-tracker-template.md`](../templates/state-tracker-template.md)
- Recovery: [`protocols/context-sync.md`](../protocols/context-sync.md) §8; [`workflows/sync.md`](sync.md)
