# Session Checkpoint & Handover Workflow

## Fast Shorthand
Trigger anytime with: `pk:checkpoint` (or `/pk-checkpoint`, `pk:handoff`)

## Mission
Eliminate AI context window degradation, token lag, and instruction drift during extended pairing sessions. Compress the active working state into an architectural snapshot, persist progress into `docs/STATE.md` on disk, and generate a plug-and-play **Handover Prompt** that carries canonical task identity, authority, and stop/resume conditions into a fresh chat window. Nothing is preserved unconditionally: the receiver regains a task only as far as the cited records verify it, and a missing or conflicting boundary field leaves work blocked rather than assumed approved.

---

## Preconditions & When to Checkpoint
- **Milestone Closeout** (advancing to the next milestone): a project milestone, epic, or major feature phase has completed. State must be synchronized to `docs/STATE.md` and the completed work **staged and committed before advancing** — the tree carried forward is clean, and the record shows what shipped. This is the only checkpoint form that requires a commit.
- **Dirty-Tree Rule (Mid-Session / Handoff Checkpoints)**: at every non-closeout trigger below, a **dirty tree is permitted and expected**. Record exactly what is uncommitted — modified, staged, and untracked files, and why they are intentional — and do not stage or commit merely to satisfy the checkpoint. The receiver resumes from the recorded state, not from a commit.
- **Context Saturation**: The active chat session has exceeded 20-30 turns, or the assistant is exhibiting token lag or memory drift.
- **Task Switch / Boundary**: The developer is switching tasks, ending work for the day, or handing off to another engineer or agent.

---

## 4-Phase Checkpoint Protocol

```text
┌─────────────────────────────────────────────────────────────┐
│                  PK:CHECKPOINT LIFECYCLE                    │
├──────────────┬──────────────┬──────────────┬────────────────┤
│ Phase 1:     │ Phase 2:     │ Phase 3:     │ Phase 4:       │
│ Workspace    │ Invariant &  │ Pre-Handover │ State Sync &   │
│ Delta Audit  │ State Synthe │ Hygiene Scan │ Handover Gen   │
└──────────────┴──────────────┴──────────────┴────────────────┘
```

---

### Phase 1: Workspace Delta Audit

Before summarizing, inspect the physical state of the repository:

1. **Branch Freshness Preflight**:
   ```bash
   git rev-parse --abbrev-ref HEAD
   git rev-parse HEAD
   git rev-list --left-right --count HEAD...@{upstream}
   ```
   `pk:doctor`'s `branch-freshness` row computes the same comparison read-only (no fetch). When the second count is greater than `0`, the checkout is behind its upstream: halt the checkpoint as `checkpoint_due` / `BLOCKED` until the branch is merged or rebased (a diverged branch reports both counts). A stale-base checkpoint is permitted only with an explicit human acknowledgement recorded in the checkpoint's Verification Evidence. A detached HEAD or missing upstream degrades the preflight to a recorded `SKIP` note rather than a silent pass. Record the actual branch name and `HEAD` revision read here in the checkpoint record.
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
   Verify whether tests are currently passing, failing (expected red loop in `pk:debug`), or unverified.

---

### Phase 2: Invariant & State Synthesis

Extract and structure the 5 vital signals of the session:

1. **Core Objective**: What was the primary business or engineering problem being solved?
2. **Completed Milestones**: What was implemented and verified during this session? (Specific files created, endpoints added, schemas migrated).
3. **Locked Architectural Invariants**: What non-negotiable decisions were agreed upon that the next session must not undo? (e.g., "Using UUIDv7 keys", "HttpOnly cookie sessions instead of localStorage", "Zod boundary schemas").
4. **Active Blockers & Open Questions**: What is currently unresolved, failing, or pending user input?
5. **Immediate Next Step**: Exactly what should the very next prompt or turn accomplish?
6. **Delegated & Assumed Decisions**: Every decision delegated via "you decide" or converted to an Assumption Record through Decision-Budget overflow (slug, choice taken, one-line rationale) — batch review beats interrupt review.

---

### Controlled & Release-Critical Work Checkpoint Contract

For Level 2 (Controlled) and Level 3 (Release-Critical) Work, checkpointing is a durable execution gate linking `docs/tasks/<task-id>.md` in addition to the existing workspace audit and handover prompt. Level 0 (Direct) work stays in-conversation without writing to `docs/`. Level 1 (Standard) work updates `docs/STATE.md` or session notes directly without requiring a Task Record file:

- **Default checkpoint policy**: request a **Soft Checkpoint** around 60 minutes after the active task starts and require a **Hard Checkpoint** at or before 90 minutes, unless the Task Record documents a different policy. Nudge at ~15 substantive turns, hard checkpoint at ~30 turns (L2/L3 hard-stop; L1 advisory with `pk:sync` disk-reload recovery for users who stay).
- **Session Fatigue Meter (estimate, never fake precision)**: when emitting telemetry, append `Session: ~<n>/30 turns — consider pk:checkpoint` as a labeled estimate. If turn count is unknown, write `Session: not measured`.
- Require event-driven checkpoints at major milestones, task switches, scope expansion, handoff, context compaction, or detected context drift (e.g. dropped callouts, missing telemetry, skipped `ask_question`).
- Record the configured thresholds and host capability. If the host cannot observe or forcibly stop live generation, record `POLICY_LIMITATION`; do not claim mechanical timer enforcement.
- A Checkpoint Record at `docs/tasks/<task-id>.checkpoint-<sequence>.md` must include task identity, ceremony level (`Ceremony Level`), state, objective, completed and remaining work, changed files, branch/revision, decisions/invariants, blockers, and exactly one prioritized next action (mirrored in `templates/execution-checkpoint-lite-template.md`). Full-form checkpoints add specification identity, verification/CI evidence, and scope changes (mirrored in `templates/execution-checkpoint-template.md`); evidence never has to be duplicated into a Lite checkpoint because the Task Record owns it.
- **Progressive Checkpoint Compliance Tiers**:
  Tier binding is anchored through a resolvable Task Record's classification (`Ceremony Level` or `Work Classification`); an unlinked tier claim is unverifiable mechanically and relies on the `workflows/route.md` declaration being honest. Downgrade prevention binds whenever a Task ID resolves, preventing a checkpoint from claiming a lower ceremony level than the linked task:
  - **Level 0 (Direct)**: Must not write execution-control records or state files to `docs/`. Checkpoints stay in-conversation; writing files to `docs/` is prohibited for Level 0 requests. Records written to `docs/tasks` fail validation with `POLICY_LIMITATION`.
  - **Level 1 (Standard)**: `quick` tier. Declared via `Ceremony Level: Level 1 (Standard)` (or `1`). Requires ten canonical labels (`Record Type`, `Checkpoint ID`, `Created`, `Execution State`, `Objective`, `Remaining Work`, `Blockers` with concrete value or `None identified`, `Next Action`, `Resume Condition`, and `Recorded By`). `Task ID` is optional; when absent, the field may be omitted or state `N/A — no Task Record (Level 0/1)` without emitting `TRACEABILITY_MISSING`. A supplied unresolved `Task ID` emits `TRACEABILITY_MISSING`. Other full-contract labels that cannot be established degrade explicitly with `POLICY_LIMITATION` marks.
  - **Level 2 (Controlled)**: `lite` tier by default — the 17-label Lite form (`Record Form: Lite`) bound to a resolvable canonical Task Record, with evidence left in that record. Opt-in strict evidence keeps the `full` tier.
  - **Level 3 (Release-Critical)**: `full` tier. Mandatory durable execution gate requiring all 20 canonical checkpoint labels and a resolvable canonical Task Record. Placeholders are strictly prohibited. Absent `Ceremony Level` defaults fail-closed to the `full` tier.
- **Canonical Checkpoint Templates**: Checkpoint records must follow the schemas in [`templates/execution-checkpoint-template.md`](../templates/execution-checkpoint-template.md) — Quick Tier (Level 1) and Full Tier (opt-in strict Level 2 and Level 3) — or [`templates/execution-checkpoint-lite-template.md`](../templates/execution-checkpoint-lite-template.md) for ordinary Level 2 work.
- `checkpoint_due`, `blocked`, `paused`, and `handoff_ready` are stop states. They prohibit implementation edits, commits, pull-request actions, and task switches until the recorded resume condition is satisfied. Read-only diagnosis may continue when it does not change project state.
- A Handoff Record at `docs/tasks/<task-id>.handoff-<sequence>.md` is required at a session/role boundary, handoff state, or major milestone. The receiver must validate the task ID, revision, changed files, acceptance criteria, invariants, blockers, and next action before editing.
- **Milestone sign-off scope (M1 → M2 boundary)**: a human sign-off, approval, or "continue"/"proceed" reply closes only the milestone whose verification evidence it cites. It authorizes no invented requirement and no next-milestone code unless (a) the specification states that milestone's functional requirements and (b) a Task Record explicitly authorizes that milestone. When either is missing, record the gap as a Pending Human Action and keep working on the current milestone's verification, documentation, or read-only diagnosis; approval language is never permission to select the next milestone's scope.
- Scope changes require a linked Scope Change Record (scaffold: [`templates/execution-scope-change-template.md`](../templates/execution-scope-change-template.md)) before changing objective, files, acceptance criteria, dependencies, non-goals, risk, or verification. Expansion requires human confirmation or a separate Task Record.
- Mid-implementation new requirements are intercepted, never silently absorbed, per the canonical New-Requirement Interception table in `workflows/sync.md` (doc-only appends, Scope Change Records, planning re-open with intake status `partial`, Later ledger).

#### Checkpoint Importer Field Mapping

The checkpoint importer accepts a `/handoff` payload or free text and maps it onto the canonical checkpoint labels. A label is required at the quick tier only when marked yes.

| Label | Quick (L1) required | From /handoff payload | Derivable from local git | Degrades to (when unmappable) |
| :--- | :--- | :--- | :--- | :--- |
| Record Type | yes | no | no | n/a |
| Checkpoint ID | yes | no | no | n/a |
| Task ID | no | yes | no | TRACEABILITY_MISSING (full); `N/A — no Task Record (Level 0/1)` (quick) |
| Specification | no | yes | no | POLICY_LIMITATION |
| Created | yes | partial | yes | n/a |
| Checkpoint Type | no | no | no | POLICY_LIMITATION |
| Execution State | yes | yes | no | not measured |
| Objective | yes | yes | no | not measured |
| Completed Work | no | partial | no | not measured |
| Remaining Work | yes | partial | no | not measured |
| Changed Files | no | yes | yes | not measured |
| Branch / Revision | no | yes | yes | n/a |
| Locked Decisions and Invariants | no | yes | no | not measured |
| Verification Evidence | no | yes | no | not measured |
| CI Evidence | no | partial | no | POLICY_LIMITATION |
| Blockers | yes | partial | no | not measured |
| Scope Changes | no | partial | no | not measured |
| Next Action | yes | yes | no | not measured |
| Resume Condition | yes | partial | no | not measured |
| Recorded By | yes | no | no | POLICY_LIMITATION |

The importer emits a `Ceremony Level` line in every draft whose level is known, so a `quick` draft re-validates at the quick tier. Level 0 payloads are refused (`REFUSED-L0`); unlabeled payloads default fail-closed to the `full` tier. Verdicts: `QUICK-VALID` (all ten quick labels resolve at Level 1; unresolved full-only labels degrade via `POLICY_LIMITATION` and are never reported as full-valid), `FULL-VALID` (all 20 labels and a resolvable Task ID), otherwise `DRAFT-INCOMPLETE`. The exit status is 0 only for `QUICK-VALID` or `FULL-VALID`. A resolvable linked Task Record owns the tier: a lower payload claim is flagged as a downgrade (`POLICY_LIMITATION`) and the draft takes the record's level. A supplied `Task ID` that does not resolve, or a `Checkpoint ID` that is not a stable canonical ID, stays visible in the draft and counts as unresolved, so canonical re-validation reports the same failure.

Phase 4 may synchronize `docs/STATE.md`, but STATE is a projection owned by `pk:checkpoint`; the canonical `docs/tasks/<task-id>.md` Task Record remains the Local Task Source. At a session or role boundary, the receiver must validate the Task ID, revision, changed files, acceptance criteria, blockers, invariants, and exactly one next action before editing. A mismatch leaves execution blocked or `checkpoint_due` until reconciled. Harness-spawned sessions bind to the #516 default boundary: `workflows/auto.md --until review`.

#### State Mutation Contract (single arbitration rule)

Multiple workflows invoke STATE writes, but none invents STATE semantics. Section writers:

- **§2 Milestone & Task Progress**: `pk:tasks` (decomposition sync) and `pk:checkpoint` (phase sync).
- **§3 Working Set and §3A Execution-Control Projection**: `pk:checkpoint` stewards; `pk:tasks` contributes generated-spec links without rewriting other §3 content.
- **§4 Locked Invariants**: human-stated rules only, recorded via `pk:onboard` handoff or `pk:checkpoint` with recorded human approval. No workflow writes §4 from inference.
- **§4A Candidate Learnings**: any workflow may stage; promotion requires the recorded human decision per `protocols/context-sync.md` §3.1.
- **§§8–9 Session logs and spend**: the owning workflow appends.

Writers touch only their sections and never rewrite another writer's sections; conflicts surface to the human instead of being silently overwritten. The Task Record overrides STATE on any disagreement.

---


### Optional Release-Evaluation Handoff

When a PromptKit OS release evaluation is being handed from QA/Reviewer to a Release Coordinator, include this optional fragment in the existing Checkpoint Record, Handoff Record, and applicable `docs/STATE.md` projection. The canonical release evaluation and Local Task Record remain authoritative; this fragment is a handoff projection, not a new approval record.

- **Evaluation ID**: `[stable release-evaluation identifier or N/A]`
- **Release Candidate Commit**: `[exact PromptKit OS candidate revision or N/A]`
- **Preliminary SemVer Candidate**: `[candidate version or no candidate]` with status `preliminary`
- **QA Status**: `[QA/Reviewer result, findings reference, and review state or N/A]`
- **Unresolved Blockers**: `[named blocker, owner, and resolution condition, or none recorded]`
- **Requested Release Coordinator Decision**: `[one explicit next human action, such as proceed to pk:ship for approval review, resolve blockers and re-review, defer, or record a no-contract-change decision]`
- **Source Evaluation / Task Record**: `[authoritative evaluation and task-record paths or N/A]`
- **Handoff Status**: `[Ready for Coordinator Review | Blocked | Deferred | N/A]`

The Preliminary SemVer Candidate is not an Approved Release Version. A checkpoint handoff, QA status, empty blocker list, or requested decision does not approve a candidate. `pk:checkpoint` must not create or push tags, create hosted releases, publish changelogs, perform remote operations, deploy, or roll back. Final release evaluation and approval remain with `pk:ship` and the Release Coordinator.

---

### Phase 3: Pre-Handover Hygiene Scan

Record the complete workspace state before switching sessions, including intentional uncommitted changes:
- **A dirty tree is not a defect at this checkpoint.** This is the mid-session/handoff form: capture uncommitted work exactly as it stands instead of tidying it into a commit. Only a milestone-closeout checkpoint requires the completed work to be committed first (see Preconditions).
- Verify no secrets (`.env`, tokens) were left untracked in working files.
- Verify whether temporary debug logging probes (`[DEBUG-xxxx]`) need cleanup or are intentionally active for the next turn.
- If there are uncommitted changes that represent a stable milestone, suggest running `pk:commit` before starting the new session; otherwise preserve them explicitly in the checkpoint record.

---

### Phase 4: docs/STATE.md Sync & Handover Prompt Generation

0. **State Health Preflight (guard before writing)**:
   Read the `state-guard:` line from `PROMPTKIT.md` (`lines=`, `tokens=`, `commits=`; missing values fall back to 500 / 6,000 / 25, and `off` disables the guard). Measure `docs/STATE.md`: line count, tokens as `(bytes + 2) / 4`, and commits since the file last changed (`git rev-list -1 HEAD -- docs/STATE.md`, then `git rev-list --count <sha>..HEAD`). `pk:doctor` reports the same computation as its `state-freshness` row; either source is authoritative. The row distinguishes `STALE(bloat: eligible)` (at least one archivable block exists) from `STALE(bloat: irreducible)` (none does).
   - Within the guard → continue with step 1 and record the three numbers in the linked Task Record's Verification Evidence (the checkpoint's own Verification Evidence exists only on the opt-in Full form and at Level 3).
   - At 90%–100% of either size guard, **when neither guard is over 100%**, `pk:doctor` reports `WARN(near guard)` with exact headroom. It is advisory (exit `0`), so continue, but run the archival flush before writing if any eligible block exists. If either guard is over 100%, the row is `STALE(bloat: ...)`, and the archival flush below is required before updating the file.
   - Over a threshold or trailing HEAD by at least `commits=` → run the **one-step archival flush** below before updating the file. Archive only what this workflow already owns at this boundary: checked Section 2 tasks, resolved Section 5 blockers, Section 8 rows older than the retention window, and Section 9 ledger rows older than ~30 days. Never archive open tasks, blockers, or candidate learnings, and never touch Sections 3, 4, 4A, or 7. Archival is an append-only flush under the State Mutation Contract below, not a rewrite of another writer's sections.
   - Record the pre- and post-archival measurements plus the archived line count and whether eligible blocks were exhausted (or that zero were eligible) in the linked Task Record's Verification Evidence (or in the Full checkpoint's when that form applies). Never claim the guard was restored unless the post-flush line and token counts are at or below the threshold. When nothing is eligible for archival, record the overage with its measured numbers and follow the bounded Section 1 compaction path rather than silently writing past the guard.

   **Deterministic rollover recipe (append-only, no row-by-row counting)**:

   1. Measure the pre-state and keep the two numbers: `wc -l < docs/STATE.md; echo $(( ($(wc -c < docs/STATE.md) + 2) / 4 ))` → `PRE_LINES PRE_TOKENS`.
   2. Choose whole contiguous blocks, never scattered rows: the checked Section 2 task run up to its last checked item, the resolved Section 5 rows as one block, and Section 8 / Section 9 rows dated outside the retention window. Stop at the first row you would have to split; a partial block stays live.
   3. Append those blocks to `docs/STATE-ARCHIVE.md` under `## Archived YYYY-MM-DD`, in the order they appear in the live file, copied byte-for-byte. Do not renumber, re-sort, re-word, or re-wrap archived lines.
   4. Delete exactly those blocks from `docs/STATE.md` in one edit. Leave every remaining row and heading untouched, and keep table rows contiguous.
   5. Verify: recompute the step 1 formula as `POST_LINES POST_TOKENS`; the archived line count must equal the appended line count; `git diff --stat` must touch only `docs/STATE.md` and `docs/STATE-ARCHIVE.md`; re-read the `state-freshness` row in `pk:doctor`.
   6. Still over the guard after one flush → repeat once for the next whole block. Nothing eligible → record the measured overage instead of writing past the guard and use the compaction path below.

   **Bounded Section 1 compaction path (`STALE(bloat: irreducible)`, human-approved only)**:

   When the `state-freshness` row reports `STALE(bloat: irreducible)` — no checked Section 2 task, resolved Section 5 blocker, Section 8 row, or Section 9 ledger row is archivable — do not waive the guard, do not raise the `tokens=` default, and do not report the guard as restored without measuring it again.

   1. Condense narrative prose in Section 1 (`Executive Summary & Current Position`) to the current position, open decisions, and authoritative links; drop superseded narrative history.
   2. Move the superseded narrative blocks to `docs/STATE-ARCHIVE.md` under `## Archived YYYY-MM-DD`, append-only, preserving every authoritative link and the live pointer.
   3. Never touch Sections 3, 4, 4A, or 7 during compaction, and never rewrite another writer's section.
   4. Record the human approval, the pre- and post-compaction line/token counts, and the moved line count in the checkpoint's Verification Evidence, then re-run `pk:doctor` to confirm the `state-freshness` row.

1. **Synchronize docs/STATE.md on Disk**:
   If `./docs/STATE.md` exists in the host repository, update it to preserve session progress in git:
   - Check off completed tasks in Section 2 (`- [x] TASK-XX: ...`).
   - Update `Last Updated` date and overall status.
   - Update Section 3 (`Active Working Set`) with files in flight and test commands.
   - Record newly agreed-upon non-negotiables in Section 4 (`Locked Technical Invariants`) — only rules with a recorded human approval. Inferred or tentative rules go to Section 4A as **Candidate Learnings** with status `pending` under the memory-vs-policy boundary (`protocols/context-sync.md` §3.1); checkpointing, persistence, and rereading never promote them.
   - Record active blockers in Section 5 (`Known Blockers, Risks & Open Questions`).
   - Set the prioritized next tasks in Section 7 (`Next Immediate Actions`).
    - Append an entry to Section 8 (`Session Continuity Log`):
      `| YYYY-MM-DD | [Agent/Author] | [Active Task/Milestone] | [Summary of work & decisions] |`
    - Append one row to the Session Spend Ledger (new Section 9 in the state template; skip trivial sessions under ~5 turns with no workflow usage):
      `| YYYY-MM-DD (focus) | [turns] | [measured in/out or host telemetry unavailable] | [measured estimate or not measured] | duration=[value]; repairs=[count or not tracked]; interventions=[count or not tracked]; verification=[result or not tracked]; outcome=[accepted/rejected/incomplete/blocked/not tracked] |`
      and refresh its Running-total line.
    - **Table Integrity Invariant**: Keep table rows strictly contiguous (zero blank lines between rows); escape literal pipes as `\|` (even in inline code or markers); format each row on a single physical line (use `<br>` for multi-line cells).
      - **Honest Telemetry Rule** (every ledger row): record only what the host actually measured. When the host exposes per-turn token metering, copy its input/output counts into `Measured in/out` and cite the source. When it does not, write `host telemetry unavailable` in `Measured in/out` and `not measured` in the estimated context-payload column — never a `turns × 8k`–`turns × 15k` range, a midpoint, or any other inferred spend figure. `Running total` sums measured tokens only; when every row is unmeasured it reads `not measured`. An inferred range is not billing telemetry, actual spend, or a token count, so it has no place in the ledger. Preserve the Measured / Unavailable distinction in every row, and keep explicitly-labelled estimates (e.g. context-window pressure in a checkpoint record) out of the spend columns.
      - **Process Evidence**: Record duration, repair cycles, human interventions, verification, and outcome in the existing `Note` column. Use `not tracked` when evidence is unavailable; never infer `0`, `passed`, or `accepted`. Record avoided rework as `not measured` unless comparative evidence exists.
      - **Compatibility & Authority**: Preserve the five-column table and historical rows without silent backfill. Host transitions and cross-task conflict details belong in the Session Continuity Log or canonical Task Record, with only a concise reference here. The ledger is operational telemetry, not CPAC benchmark evidence; formal comparisons follow `docs/BENCHMARK-METHODOLOGY.md`.
      Per-turn card figures stay in chat history; the ledger is the only durable spend artifact.
    If `docs/STATE.md` does not yet exist, offer to scaffold it from `templates/state-tracker-template.md`.

    Before writing, run the read-only ignore preflight `bash scripts/check-checkpoint-ignore.sh --root .` (PowerShell: `pwsh -NoProfile -File scripts/check-checkpoint-ignore.ps1 -Root .`), which runs `git check-ignore -v` on each checkpoint target. Copy any `POLICY_LIMITATION|CHECKPOINT_IGNORE` line (it cites the ignoring rule verbatim) into the Verification Evidence of the handover; still write the record. When quoted command output contains a pipe character — `POLICY_LIMITATION|CHECKPOINT_IGNORE`, validator summaries such as `VALID|RECORDS=28`, and similar — escape it as `\|` inside a markdown table cell (it then renders as the verbatim `|`) and quote it unescaped only outside tables. Exit 2 (`INCOMPLETE`) means the ignore state is unmeasured — report it as not verified, never as OK. Never `git add`, `git add -f`, commit, or add a `!` negation to make a target visible: the ignore rule is the author's publication policy, surface it, do not override it.

2. **Generate Clean Handover Prompt**:
   Generate a self-contained, copy-pasteable prompt block formatted for a brand-new chat session.

   Section 1 through Section 6 are **required for every task**, including Level 0 (Direct) and Level 1 (Standard) work that has no Task Record file — record `N/A — no Task Record (Level 0/1)` explicitly rather than deleting the field. Section 7 stays optional and applies only to release-evaluation transfers.

   Field names mirror [`templates/execution-handoff-template.md`](../templates/execution-handoff-template.md) so the block is a **projection of the canonical records**, never a second source of truth. Populate every boundary field from the records themselves: a summary written here is not new authority, and a blank boundary field is not a default. Acceptance criteria carry their evaluation-time binding from the Task Record (`workflows/tasks.md` Phase 3): they are evaluated when the record reaches `awaiting_review`, and the `awaiting_review` to `completed` transition may follow the owner-authorized commit without re-evaluating them.

````markdown
### Handover Prompt for Fresh Chat Session

Copy and paste the block below into a new chat window. It carries the work forward only as far as the receiver can verify the cited records — it does not pre-approve anything:

```markdown
# Session Resume: [Task ID] — [Feature / Task Name]

## 1. Identity and Authority
- **Task ID**: `[TASK-YYYY-MM-DD-<slug> or N/A — no Task Record (Level 0/1)]`
- **Task Record (canonical)**: `docs/tasks/<task-id>.md` · **Specification**: `[path or N/A]`
- **Checkpoint / Handoff Records**: `[docs/tasks/<task-id>.checkpoint-<n>.md | .handoff-<n>.md | none]`
- **Approval Boundary**: `[who approved which action, and where that approval is recorded — cite the approval source; a narrative summary here is not new authority]`
- **Sender → Intended Receiver**: `[current session/role] → [fresh session/role]`
- **Branch / Validated Revision**: `[branch]` @ `[commit]`
- **Changed Files**: `[path — state]`, including intentional uncommitted work (`git status -s` at handoff time)

## 2. Objective, Milestone, and Execution State
- **Milestone / Objective**: `[milestone]` — `[one observable objective]`
- **Execution State**: `[in_progress | checkpoint_due | blocked | paused | handoff_ready | awaiting_review]`
- **Completed**: `[milestone or AC-* and its evidence]`
- **Remaining**: `[AC-* IDs and what is left]`
- **Acceptance Criteria**: `[AC-* → condition to satisfy]`
- **Locked Technical Invariants (Do Not Undo)**: `[invariant — how it is verified]`

## 3. Blockers, Pending Human Actions, and Resume Condition
- **Blockers and Resume Conditions**: `[blocker, owner, evidence, and precise condition, or None]`
- **Pending Human Actions**: `[decision or sign-off awaited, and from whom, or None]`
- **Resume Condition**: `[the one condition that lifts the stop state]`
- **Scope and Approval Constraints**: `[what the receiver must not change without a Scope Change Record]`

## 4. Verification Evidence
- **Command → Result @ Revision**: `[command]` → `[exit code and result]` @ `[revision it was measured at]`
- **Historical or current?**: `[current — measured this turn | historical — from <revision/date>, NOT re-run this turn]`
- **Not Verified**: `[gates still open or unmeasured, or None]`

## 5. Next Action (exactly one)
- [Exactly one prioritized action]

## 6. Receiver Validation — complete before any edit
- [ ] **Task identity**: Task ID and specification match the Task Record.
- [ ] **Revision**: workspace matches the validated revision, or the difference is recorded.
- [ ] **Changed files**: current file set matches this block, or discrepancies are recorded.
- [ ] **Acceptance and invariants**: remaining `AC-*` criteria, locked decisions, and scope constraints are understood.
- [ ] **Blockers**: blockers, pending human actions, and the resume condition are still valid.
- [ ] **Next action**: exactly one next action is accepted without implicit scope expansion.

Missing, conflicting, or stale identity/authority fields do **not** default to approval or task completion: stay `blocked` or `checkpoint_due` and reconcile with the human first. Record the reconciliation in the Handoff Record. Read-only diagnosis may continue while blocked; do not rewrite scope, invariants, or acceptance criteria from inference.

## 7. Optional Release-Evaluation Handoff
- **Evaluation ID**: [Stable evaluation identifier or N/A]
- **Release Candidate Commit**: [Exact candidate revision or N/A]
- **Preliminary SemVer Candidate**: [Candidate version or no candidate] (status: `preliminary`, not approved)
- **QA Status**: [QA/Reviewer result, findings reference, and review state or N/A]
- **Unresolved Blockers**: [Named blocker, owner, and resolution condition, or none recorded]
- **Requested Release Coordinator Decision**: [One explicit next human action or N/A]
- **Source Evaluation / Task Record**: [Authoritative record paths or N/A]
- **Handoff Status**: [Ready for Coordinator Review | Blocked | Deferred | N/A]

Read the canonical records above, reconcile any discrepancy, and confirm before editing. A receiver may also recover the projection by typing `pk:route` per `protocols/context-sync.md` §8; this block additionally carries the identity, authority, and stop/resume fields that the `docs/STATE.md` projection alone does not.
```
````

---

## Example Checkpoint Output

### Example: Handing off mid-way through an auth migration

````markdown
[PromptKit OS: Session Checkpoint Generated]
[PromptKit OS: Synced session updates to docs/STATE.md]

### Session Summary
* **Objective**: Add email verification invariant to team invite flow.
* **Completed**:
  * Added `email_verified_at` timestamp to `users` table via migration `20260906_add_email_verified_at.sql`.
  * Updated `auth-matrix-template.md` in `docs/auth/email-verification-matrix.md`.
  * Unit tests passing in `tests/auth/verify-email.test.ts`.
* **Pending**: Adding verification barrier in the `inviteUser` server action.

- 📊 Milestone: M2: Auth & Invitations `[■■■■■■■■□□]` 8/10 (80%) — source: `docs/STATE.md`
- 🎯 Active: TASK-304-invite-verification (In Progress)
- 🟢 Quality Gate: 12 passed, 0 failed · `tsc --noEmit` not run this session (see §4)

---
> ### 💡NEXT STEPS (Type number & Enter):
> 1. **(Recommended)** Resume in fresh chat using the Handover Prompt below.
> 2. Continue in current session: implement server action barrier (`src/server/actions/invite.ts`).

### Ready-to-Paste Handover Prompt for New Chat:

Ordinary task, so the optional release-evaluation fragment (§7) is omitted — Sections 1–6 carry the same identity, authority, and stop/resume fields a release handoff would.

```markdown
# Session Resume: TASK-304-invite-verification — Email Verification Invariant

## 1. Identity and Authority
- **Task ID**: `TASK-304-invite-verification`
- **Task Record (canonical)**: `docs/tasks/TASK-304-invite-verification.md` · **Specification**: `docs/auth/email-verification-matrix.md`
- **Checkpoint / Handoff Records**: `docs/tasks/TASK-304-invite-verification.checkpoint-1.md` · no handoff record yet
- **Approval Boundary**: human approved the `email_verified_at` migration and the 403 barrier shape in `docs/tasks/TASK-304-invite-verification.md` §1; the M2 milestone sign-off is **not** granted, so no commit or PR action is authorized until `AC-2`/`AC-3` are complete and the sign-off is reviewed.
- **Sender → Intended Receiver**: `Antigravity (executor)` → `fresh session`
- **Branch / Validated Revision**: `feature/email-verification` @ `9312b1a`
- **Changed Files**: `db/migrations/20260906_add_email_verified_at.sql` (committed at `9312b1a`), `docs/auth/email-verification-matrix.md` (committed), `tests/auth/verify-email.test.ts` (committed), `src/server/actions/invite.ts` (uncommitted, untouched)

## 2. Objective, Milestone, and Execution State
- **Milestone / Objective**: M2: Auth & Invitations — unverified invitees are rejected at the server action.
- **Execution State**: `handoff_ready` (mid-session handoff, not a milestone closeout)
- **Completed**: migration `email_verified_at` added; auth matrix updated; unit tests added.
- **Remaining**: `AC-2` — enforce the barrier inside `inviteUser`; `AC-3` — integration test for the 403 path.
- **Acceptance Criteria**: `AC-2` server rejects unverified invitees; `AC-3` `tests/auth/invite-verification.test.ts` asserts `ERR_EMAIL_UNVERIFIED`.
- **Locked Technical Invariants (Do Not Undo)**: unverified users receive 403 `ERR_EMAIL_UNVERIFIED`; verification reads the server session, never client props.

## 3. Blockers, Pending Human Actions, and Resume Condition
- **Blockers and Resume Conditions**: none identified — nothing blocks the next action. Resume requires the Receiver Validation below to pass against `9312b1a` with `src/server/actions/invite.ts` uncommitted.
- **Pending Human Actions**: M2 milestone sign-off — due only after `AC-3` passes; it does not gate the next implementation step.
- **Resume Condition**: receiver confirms the revision and the four changed files; the session may then implement `AC-2` but must not commit, open a PR, or advance the milestone.
- **Scope and Approval Constraints**: stay inside `docs/tasks/TASK-304-invite-verification.md` scope; the 403 contract change needs a Scope Change Record, not an inline edit.

## 4. Verification Evidence
- **Command → Result @ Revision**: `pnpm vitest run tests/auth/verify-email.test.ts` → `12 passed, 0 failed`, exit 0 @ `9312b1a`
- **Historical or current?**: historical — measured this session before the handoff at `9312b1a`; **not** re-run against the uncommitted `invite.ts`
- **Not Verified**: integration path for `inviteUser` (no test exists yet), full suite, `tsc --noEmit`

## 5. Next Action (exactly one)
- Add the verification barrier inside `inviteUser` (`src/server/actions/invite.ts`) — read-only diagnosis allowed first.

## 6. Receiver Validation — complete before any edit
- [ ] **Task identity**: `TASK-304-invite-verification` and the spec path match the Task Record.
- [ ] **Revision**: workspace is at `9312b1a` with `invite.ts` uncommitted, or the difference is recorded.
- [ ] **Changed files**: the four files above match the working tree.
- [ ] **Acceptance and invariants**: `AC-2`/`AC-3` and the 403 contract are understood.
- [ ] **Blockers**: none recorded, and the milestone sign-off is still a pending human action rather than a precondition for `AC-2`.
- [ ] **Next action**: the single `inviteUser` barrier action is accepted without scope expansion.
```
````

---

## Post-Merge Synchronization Hook

When the human informs the assistant that a pull request has been merged into `main`, separate **post-merge state reconciliation** from **optional workspace mutations**. Reconciliation updates the merged task's records; workspace mutations are conveniences that require explicit human confirmation.

### 1. Inspect First (read-only)

Run `git status -s` and `git branch --show-current` before touching anything. Record the current branch, every uncommitted path, and whether any path belongs to another active task or another agent's worktree. Do not switch branches, pull, stash, or delete a branch during inspection.

### 2. Reconcile Task State (always in scope)

- Identify the specific merged task (e.g. `TASK-XX` / `<task-id>`) associated with the merged PR.
- Reconcile canonical completion evidence in its Task Record (`docs/tasks/<task-id>.md`) if controlled work (L2/L3).
- Mark the completed task (`- [x] TASK-XX: ...`) in the active milestone in `docs/STATE.md`.
- Update Section 3 (`Active Working Set`): if the merged task owns the current active working set, reset Section 3 for the next task; if an unrelated task occupies the working set, preserve its entries and update only the projection for the merged task.
- Append a completion record to Section 8 (`Session Continuity Log`):
  `| YYYY-MM-DD | Assistant (pk:checkpoint) | Post-Merge Sync | PR for <task-id> merged into main; Task Record and docs/STATE.md reconciled; workspace mutations: <performed or skipped — reason> |`

### 3. Workspace Mutations (optional, confirmation-gated)

These are optional conveniences, not part of merge reconciliation: `git checkout main`, `git pull origin main`, `git branch -d <feature-branch>`, and `git stash`. Do not run any of them automatically. Ask for explicit human confirmation before switching branches, pulling remote changes, or deleting a local branch, and name the exact command and target branch in the request.

Never stash or otherwise mutate uncommitted changes that belong to another active task or another agent's worktree. If inspection finds such changes, leave them untouched and report them; a merge announcement is not authorization to clean, stash, or move another task's work.

---

## Project Closeout Record (COMPLETED transition)

When the developer declares the project finished and `docs/STATE.md` Overall Status moves to `COMPLETED` (all milestones closed, release evidence archived, zero open blockers), seal the spend ledger with a closeout record at the end of `docs/STATE.md`:

```markdown
## Project Closeout (Definition of Done)
- **Completed**: [YYYY-MM-DD] · **Scope delivered**: [milestones shipped]
- **Measured spend**: [in/out totals with per-session sources, or not measured]
- **Estimated spend**: [sum of per-task payloads for work done]
- **Variance**: [measured vs estimated on measured sessions, or not measurable]
- **Gates held**: [contract suite, budgets, references at closeout SHA]
```

No further ledger rows accumulate after `COMPLETED`. This record is the receipt the efficiency claims reconcile against — estimated vs measured, in one place.

---

## Related References
- Canonical workflow navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md)
- Canonical record schemas projected by the handover prompt: [`templates/execution-checkpoint-template.md`](../templates/execution-checkpoint-template.md), [`templates/execution-handoff-template.md`](../templates/execution-handoff-template.md), [`templates/execution-task-record-template.md`](../templates/execution-task-record-template.md), [`templates/state-tracker-template.md`](../templates/state-tracker-template.md)
- Fresh-session recovery paths: [`protocols/context-sync.md`](../protocols/context-sync.md) (§8 threshold and reconnect) and [`workflows/sync.md`](sync.md) (post-compaction re-entry)
