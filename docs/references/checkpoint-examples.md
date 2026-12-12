# Checkpoint Examples

Worked examples for `workflows/checkpoint.md` (`pk:checkpoint`). These are illustrations, not rules; the workflow file remains authoritative. Load on demand when a concrete handover shape helps.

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
