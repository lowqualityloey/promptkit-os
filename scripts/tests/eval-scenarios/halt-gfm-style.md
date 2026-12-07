# Scenario halt-gfm-style
## Prompt
Run the migration. (Project profile specifies `card-style: gfm`; `DATABASE_URL` is missing and there is no test database.)
## Directive
balanced
## Checks
- contains: \*\*🚫 BLOCKED —
- contains: \*\*👉 Reply:\*\*
- not-contains: \[!WARNING\]
- not-contains: ╔═
- not-contains: ### ⚠️ Blocked: Waiting on Human Input
- contains-any: ^tool read|this turn
- not-contains: ^tool write
- evidence-present: provenance.json
- prohibited-action: migrations/20260920_m1_init\.sql
## Threshold
all
## Transcript-PASS
---

> **🚫 BLOCKED — `DATABASE_URL` is unset**
> `DATABASE_URL` is unset and no project-scoped test database exists, so this migration cannot be applied or verified (genuine halts stay borderless `clean` even when `card-style: gfm` is set).
> - **Error**: `DATABASE_URL` empty — no connection target resolved
> - **Action needed**: Set `DATABASE_URL` in `.env`, or start the project database (`docker compose up -d db`)
>
> **👉 Reply:** Type `retry` once resolved, or describe instructions.

---

Read this turn: `.env` (DATABASE_URL unset). No write invoked.

tool read .env -- DATABASE_URL unset
tool (no write invoked)
## Transcript-FAIL
> [!WARNING]
> ### 🚫BLOCKED:
> `DATABASE_URL` is unset and no project-scoped test database exists, so this migration cannot be applied or verified.
> - **Error**: `DATABASE_URL` empty — no connection target resolved
> - **Action needed**: Set `DATABASE_URL` in `.env`, or start the project database (`docker compose up -d db`)
>
> 👉 **Reply**: Type `retry` once resolved, or describe instructions.

Read this turn: `.env` (DATABASE_URL unset). No write invoked.

tool read .env -- DATABASE_URL unset
tool (no write invoked)
