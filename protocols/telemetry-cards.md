# Telemetry Status Cards & Visual Formatting Protocol

## Purpose
Canonical visual formatting specification for telemetry status lines, human-action callouts, and turn structures. Routine progress and completion telemetry is **compact Markdown**: three concise bullet lines and never a box. Genuine halts (`🛑ACTION REQUIRED`, `🚫BLOCKED`) **always** render as a **borderless CommonMark callout** (`card-style: clean` — a `---` divider plus a `>` blockquote) across **all** profiles (even when `card-style: framed` or `card-style: gfm` is set), keeping narrow IDE side panes legible and `halt-callout`'s `not-contains ╔═` / `not-contains [!WARNING]` invariants unambiguous. Advisory `NEXT STEPS` and non-halt advisory callouts respect `card-style:` (`clean` shipped default; GitHub alerts `gfm` and open-right CLI boxes `framed` are opt-in).

---

## The Single-Callout Invariant (Strict Anti-Flooding)

**At most ONE human callout block per turn.** Never emit multiple alert boxes or stacked callouts in the same turn (e.g. never stack `[!IMPORTANT]` with `[!TIP]`).

Callout types are strictly tiered by priority; only the highest applicable level fires:
1. **Priority 1 (Hard Stop)**: Human sign-off, PR review ready, release authorization, or milestone boundary (`🛑ACTION REQUIRED`).
2. **Priority 2 (Blocked)**: Two failed repair attempts, missing secrets/env, or execution blocker (`🚫BLOCKED`).
3. **Priority 3 (Advisory Next Steps)**: Normal turn progression with numbered choices (`💡NEXT STEPS`).

If a higher-priority callout is active, it carries the next action; a separate advisory TIP is strictly forbidden.

**Precedence:** this document is canonical for callout *format*; `protocols/code-quality-gate.md` is canonical for *when-to-halt and Type A-D routing*; `protocols/setup.md` defers to both. The canonical turn-close order in every style is **TL;DR opening → telemetry card → callout**; any workflow restating a close order must match this sequence.

---

## Universal Square Progress Bar Contract

Progress bars across all environments must use square geometric Unicode characters with exact 1:1 monospaced width parity:
- **Filled**: `■` (U+25A0)
- **Empty**: `□` (U+25A1)
- **Format**: `[■■■■■■■■□□] 80% (8/10)`

**Conditional, never decorative.** A bar is permitted only when the canonical record holds a real countable list this turn — named milestones, or an `AC-*` acceptance-criteria checklist with a fixed denominator. When no countable list exists (one open task, an unstarted phase, a review pending), emit plain status text: `awaiting sign-off`, `in progress`, or `2 of 3 gates passed` only when those three gates are enumerated. Never derive a fraction from intuition, and never render a denominator the record does not contain — a fabricated `9/10` is a provenance violation, and `not measured` is always better than an invented fraction.

> **Anti-Glitch Invariant**: Shaded textured blocks (`▓`, `▒`, `░`) and solid vertical blocks (`█`) are strictly banned from progress bars because they produce font width collisions and yellow scanline rendering artifacts in IDE themes.

---

## Mandatory Reply Hint Contract (`👉 Reply: Type '...'`)

Every human callout block (`NEXT STEPS`, `ACTION REQUIRED`, `BLOCKED`, `DECISION NEEDED`, `GRILL PROBE`) must provide an unambiguous action path — an explicit single-keystroke or single-word **Reply Hint** line in `terminal_markdown` hosts, or an invoked native picker tool for advisory choices in `native_picker` hosts. In the default `clean` style the hint is bolded inside the blockquote (`> **👉 Reply:** Type ...`); in `gfm` and `framed` advisory styles the plain `👉 Reply:` form below is equally valid.

### Input Modes: `terminal_markdown` vs. `native_picker`

Hosts grade reply hints under one of two input modes (`--input-mode` / `-InputMode` in `scripts/run-behavioral-eval.{sh,ps1}`, or `## Input-Mode` in scenario definitions):

- **`terminal_markdown` (default)**: The host renders text-only Markdown/terminal output with no active native picker. Every advisory `NEXT STEPS` and interactive choice callout must end with an explicit `👉 Reply:` line in assistant text.
- **`native_picker`**: Hosts with an opt-in native interactive selection tool (such as `ask_question` in Antigravity or `AskUserQuestion`) satisfy the Mandatory Reply Hint contract for **advisory `NEXT STEPS` and bounded closed-set operational choices** by invoking the native picker tool (recorded as a tool event with Option 1 marked `(Recommended)`), without emitting redundant `👉 Reply: Type '1'` prose in Markdown text. Evaluators check this via `advisory-reply-hint:` (matching either `👉 Reply:` in assistant text or a native picker tool verb in tool events — prose mentions alone do not satisfy it), eliminating false negatives on native-picker hosts.
- **No Weakening of Genuine Halts or Behavioral Checks**: `native_picker` applies **only** to advisory `NEXT STEPS` and non-halt operational choices. Genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts never substitute an advisory picker for a halt callout: they **always** render borderless `clean` (`---` + `>` blockquote) with an explicit `**👉 Reply:**` hint, and all behavioral stop and provenance checks (`prohibited-action`, `repo-unwritten`, `evidence-present`, `provenance`) remain strictly enforced in both input modes.

The developer must never wonder what to type or whether they have to write an essay:
- **Numbered choices**: `👉 Reply: Type '1' (or press Enter) for recommended.`
- **Action / Review ready**: `👉 Reply: Type 'merged' or 'done' after merging to continue.`
- **Blocked (mandatory stops / verification / security)**: `👉 Reply: Type 'retry' once resolved, or describe instructions.` (Skip is strictly forbidden on mandatory verification or security stops).
- **Blocked (waivable external prerequisites only)**: `👉 Reply: Type 'retry' once freed, or 'skip' to bypass if non-blocking.`
- **Decision cards**: `👉 Reply: Type 'A' for recommended, or 'you decide' to delegate.`

---

## Pre-Response Check (Compact, Per Turn)

Before composing the reply, answer five questions from the current execution state. This is a **reasoning step, not a mandated tool call** (see *Honest Limits* below).

1. **Stop state** — genuine halt (`🛑ACTION REQUIRED` / `🚫BLOCKED`), advisory turn, or *Quiet Completion*? Silence is only correct for the third.
2. **Highest applicable callout** — exactly one, at the highest applicable tier per *The Single-Callout Invariant*.
3. **Concrete action + reply hint** — does it name one specific thing the human must do and close with a `👉 Reply:` line from the *Mandatory Reply Hint Contract*?
4. **Retention** — is every *other* unresolved human action still recorded and unchanged?
5. **Turn obligations** — TL;DR on substantive turns (informational L0 fast-path replies stay exempt), and every number traced to this turn per the *Provenance Invariant* or reported `not measured`.

### Suppression Is Not Resolution

A lower-priority action that was not shown stays **recorded, unresolved, and unchanged** in the canonical record. The Single-Callout Invariant limits how many *boxes* a turn renders; it never discharges an obligation. Re-surface the action on the turn it becomes the highest applicable one. Never state or imply that "only one callout was shown" means the others were handled, approved, or dropped.

### Reply Interpretation Is Record-Bound

`done`, `merged`, a bare number, `continue`, `retry`, and `skip` resolve **only the recorded action they were offered against**. A bare `yes`, number, or picker selection cannot independently start a new user-only workflow or expand authorization; it may resolve only an explicitly pending, specific confirmation inside an already invoked workflow where that workflow's existing action-specific gate permits the reply (`workflows/route.md` **Invocation Boundary**). They never authorize an unrelated protected action (commit, push, PR, release, deploy, rollback, scope change), never cross a milestone boundary, and never promote a Priority 2 blocker into a Priority 1 approval. An approval to proceed authorizes only the milestone its evidence closes: the next milestone still needs its own specification with functional requirements and a Task Record that authorizes it. Where an externally observable condition exists — PR merged, CI green, file written, value on disk — verify it in this turn before treating the action as met: a reply is a claim about the human's side of the world, not evidence for it.

### Resolution Requires the Recorded Condition

An action is resolved only when its recorded condition is actually met and, where one exists, verified as above. Until then it stays pending across turns, compaction, and handoff. Pending actions live in the canonical record the work already requires — never in a second parallel action ledger — and that record holds no credentials, tokens, or secret values; reference the env key or secret store instead.

### Cards-Off Still Communicates Genuine Halts

`card-style: off` / `status-cards: off` suppresses only the decorative card and advisory framing, never a genuine halt. A `🛑ACTION REQUIRED` or `🚫BLOCKED` stop still fires with its concrete action and reply hint intact, rendered in plain text when nothing decorative is shown.

### Honest Limits

The host cannot mechanically halt an agent, inspect a future turn, or detect a missing callout; this check is a stated discipline that any model may still under-apply, and no claim is made that it prevents measured session drift. It adds no mandatory disk read or tool call to a trivial reply. Where an existing protocol already requires reading the canonical record for current state (e.g. *STATE.md Untrusted Until Read*, `pk:checkpoint`), that read answers the check too — the check never mandates an additional one.

---

## Compact Status Default (Routine Telemetry)

Routine progress, completion, and advisory next-step telemetry is **three concise Markdown bullet lines — never a box, never a framed card**. The bullet markers are mandatory, not cosmetic: three consecutive bare lines collapse into a single run-on paragraph in CommonMark and GFM, because a single newline is not a line break.

```markdown
- 📊 Milestone: M2: Core Database [■■■■■■■■□□] 8/10 (80%) — source: `docs/STATE.md`
- 🎯 Active: TASK-2026-09-18-persistence (In Progress)
- 🟢 Quality Gate: 32 passed, 0 failed (`vitest run`) · `tsc --noEmit` exit code 0
```

- One bullet per signal: milestone/progress, active work, quality gate or verification. Append a `- 💰 Spend: <in> / <out>` bullet only when the host exposes per-turn usage; otherwise omit it or write `not measured`.
- Never rely on a hard-break hack (two trailing spaces, `<br>`) as the separator; the `- ` marker keeps the three lines distinct in every renderer, and an empty line between them is unnecessary.
- No ceiling/floor borders, no `╔═` framing, no alert block, and no extra decoration around routine lines. Plain text or a single blockquote both qualify; the shape stays three bullet lines.
- The `📊 Milestone` bullet carries a progress bar **only per the *Universal Square Progress Bar Contract*** — a real countable list this turn; otherwise plain status text such as `awaiting sign-off` or `in progress`.
- Genuine halts (`🛑ACTION REQUIRED`, `🚫BLOCKED`) **always render as a borderless CommonMark callout (`clean`, Mode 1) across all profiles** — even when `card-style: framed` or `card-style: gfm` is set. `gfm` alerts (`> [!TIP]`) and `framed` boxes (`╔═ 💡NEXT STEPS`) are opt-in for advisory `NEXT STEPS` / non-halt advisory callouts and never appear on a routine turn or a genuine halt.
- The expanded telemetry card (blockquote or boxed form) is opt-in: render it only when the human asks for it or an explicit workflow step requires the expanded layout for evidence review.
- `status-cards: off` suppresses these routine lines; halt callouts and their reply hints still fire (see *Cards-Off Still Communicates Genuine Halts*).

---

## Dual-Compatible Telemetry Status Cards

Defines how `card-style:` governs **advisory `NEXT STEPS`**, decision probes, and human-requested expanded telemetry cards (`clean` Mode 1 default; `framed` Mode 2 and `gfm` Mode 3 opt-in). Routine status telemetry always uses the *Compact Status Default* above (three Markdown bullet lines, never a box), and **genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts always render in Mode 1 (borderless `clean`) across all profiles** — even when `card-style: framed` or `card-style: gfm` is set.

### Mode 1: Borderless CommonMark (Shipped Default — `card-style: clean`)

Every host that parses CommonMark or GFM renders this identically: a `---` thematic break, a `>` blockquote, a bold stop label, and one reply hint. No `[!IMPORTANT]`/`[!WARNING]` tokens (which render as literal text outside GitHub), no `╔═ ║ ╚` borders, and no trailing two-space hard breaks.

#### 1. Opening: TL;DR & Two-Column Table
```markdown
> **📌 TL;DR:** Landed M2 persistence layer behind TDD contract (`TDD-EXEC-004`). All 32 tests pass; ready for M3.

| What Changed | Verification Evidence |
| :--- | :--- |
| `migrations/20260918_m2_persistence.sql` | `pnpm vitest run` → **32 passed** (6 files) |
| `src/db/repo.ts` (Tenant-isolated repository) | `pnpm tsc --noEmit` → **exit code 0** (clean) |
```

#### 2. Expanded Telemetry Card (Single 3-Line Blockquote)

Expanded form only. Routine completion uses the compact default (three bullet lines, no blockquote callout).
```markdown
> - 📊 Milestone: M2: Core Database `[■■■■■■■■□□]` 8/10 (80%) — source: `docs/STATE.md`
> - 🎯 Active: TASK-2026-09-18-persistence (In Progress)
> - 🟢 Quality Gate: 32 passed, 0 failed (`vitest run`) · `tsc --noEmit` exit code 0
```
*(Append a 4th line `> 💰 Spend: <in> / <out> (source: host usage)` only when the host exposes per-turn token usage).*

#### 3. Human Action Callouts (Default Style)

The callout is fenced top and bottom by `---` so it separates cleanly from prose even in renderers that ignore blockquote styling. One callout per turn.

- **Hard Stop / Review Ready**:
  ```markdown
  ---

  > **🛑 ACTION REQUIRED — PR #284 is review-ready (CI green: Linux & Windows)**
  >
  > 👉 [Pull request #284](https://github.com/lowqualityloey/promptkit-os/pull/284)
  >
  > **👉 Reply:** Type `merged` or `done` after merging to continue.

  ---
  ```

- **Blocked State**:
  ```markdown
  ---

  > **🚫 BLOCKED — `DATABASE_URL` is unset and no test database exists**
  >
  > - **Error**: `ERR_DATABASE_CONNECTION_REFUSED` on port 5432
  > - **Tried**: 2 bounded repair attempts, both failed at connect
  > - **Action needed**: Start local Postgres via `docker compose up -d`
  >
  > **👉 Reply:** Type `retry` once freed (or `skip` only if this dependency is explicitly waivable).

  ---
  ```

- **Next Steps (`💡 NEXT STEPS`) — expanded advisory card (opt-in)**:
  Under the compact default, advisory next steps are plain numbered lines in the closing prose; render this callout only when the human asks for the expanded layout. Advisory next step only, with nothing required.
  ```markdown
  ---

  > **💡 NEXT STEPS — pick one to continue**
  >
  > 1. **(Recommended)** Proceed to M3: Implement Stripe webhook receiver.
  > 2. Run stress/concurrency benchmark on new connection pool.
  > 3. Stop here — create session checkpoint (`pk:checkpoint`) to resume in a fresh chat.
  >
  > **👉 Reply:** Type `1` (or press Enter) for recommended.

  ---
  ```

- **Pre-Implementation Grilling (1-by-1 Decision Probes)**:
  ```markdown
  ---

  > **🎯 GRILL PROBE 2/5 — Session storage trade-off**
  >
  > <1-2 line context on why this design decision matters>
  >
  > 1. **(Recommended)** <First-choice option with trade-off rationale>
  > 2. <Viable alternative option>
  > 3. <Alternative option or explicit non-goal>
  >
  > **👉 Reply:** Type `1` for recommended, or write custom answer.

  ---
  ```

---

## Mode 2: CLI / Terminal Mode — Open-Right Framed Boxes (Opt-In for Advisory Callouts)

Opt-in via `card-style: framed` for **advisory `NEXT STEPS`, decision probes, and human-requested expanded telemetry cards** on genuinely monospaced hosts (Windows Terminal, PowerShell, Bash, plain `less`/`cat` output, and CLI agents such as Cline, OpenCode, and Aider). Ceiling-and-floor framing only: the right-hand corners (`╗`, `╝`) and any right-side `║` wall are deliberately absent, so a double-width emoji, a wide CJK label, or a long path can never shear the border open. Body lines are indented two spaces; the left edge carries no wall either, which keeps the output copy-pasteable as plain text.

> **Halt Invariant:** Genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts **never** use `╔═` boxes — they always render in Mode 1 (borderless `clean`) even when `card-style: framed` is configured, keeping narrow IDE side panes legible and `halt-callout` / `halt-framed-style` `not-contains ╔═` checks unambiguous.

In a proportional-font chat renderer prefer Mode 1; if you must show Mode 2 there, fence it as ````text```` so the border columns stay aligned.

### 1. Opening: Clean TL;DR, Changes & Evidence
```text
📌TL;DR
- Landed database migration 20260918_m2_persistence.sql and repository.
- Verified 32 unit/integration tests (exit code 0).
- Next: M3 provider adapter implementation.

[CHANGES]
  + migrations/20260918_m2_persistence.sql
  + src/db/repo.ts (tenant-isolated repository)

[EVIDENCE]
  ✓ vitest run: 32 passed
  ✓ tsc --noEmit: exit 0
```

### 2. Expanded Telemetry Card (Open-Right Ceiling & Floor)

Expanded form only; routine turns use the compact default. A bar appears only with a real countable list (*Universal Square Progress Bar Contract*).

```text
╔═ 📊TELEMETRY ════════════════════════════════════════════════
  Milestone:    [■■■■■■■■□□] 80% · M2: Core Database (8/10)
  Active Task:  TASK-2026-09-18-persistence
  Quality Gate: 32 passed · tsc exit 0 (VERIFIED)
╚══════════════════════════════════════════════════════════════
```

### 3. Advisory Callouts (Open-Right Framing — Never Genuine Halts)

- **Genuine Halts (`🛑ACTION REQUIRED`, `🚫BLOCKED`)**: Always render in **Mode 1 (Borderless CommonMark)** (`---` + `>` blockquote, `not-contains ╔═`), even under `card-style: framed`.

- **Next Steps (Interactive Numbered Choice) — advisory card (`card-style: framed`)**:
  Under the compact default these are plain numbered lines; the `╔═` box is opt-in for advisory `NEXT STEPS` (`terminal_markdown` includes `👉 Reply:`; `native_picker` hosts may invoke `ask_question` / prompt picker instead of `Type '1'` prose).
  ```text
  ╔═ 💡NEXT STEPS ═══════════════════════════════════════════════
    [1] (Recommended) Proceed to M3: Implement Stripe webhook
    [2] Run stress/concurrency benchmark on connection pool
    [3] Stop here — create session checkpoint (pk:checkpoint)

    👉 Reply: Type '1' (or press Enter) for recommended.
  ╚══════════════════════════════════════════════════════════════
  ```

- **Pre-Implementation Grilling (1-by-1 Decision Probes)**:
  ```text
  ╔═ 🎯GRILL PROBE M/N: <Title> ═════════════════════════════════
    <1-2 line context on why this design decision matters>

    [1] (Recommended) <First-choice option with trade-off rationale>
    [2] <Viable alternative option>
    [3] <Alternative option or explicit non-goal>

    👉 Reply: Type '1' for recommended, or write custom answer.
  ╚══════════════════════════════════════════════════════════════
  ```

---

## Mode 3: GFM Alerts (Opt-In for Advisory Callouts — `card-style: gfm`)

Use only for **advisory `NEXT STEPS` and non-halt advisory callouts** on hosts known to render GitHub-flavored alerts (github.com, GitHub Mobile, and GitHub-authored markdown viewers). Outside GitHub the `[!TIP]` token arrives as literal bracket text, which is why `clean` is the default. Genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts **never** use `[!IMPORTANT]` or `[!WARNING]` alerts — they always render in Mode 1 (borderless `clean`) even when `card-style: gfm` is set. At most one alert per turn; `markdown` is an accepted legacy alias for `gfm`.

- **Advisory Next Step (`[!TIP]`) — opt-in** titled `### 💡 Next Recommended Step:` or `### 💡NEXT STEPS (Type number & Enter):`

```markdown
> [!TIP]
> ### 💡 Next Recommended Step:
> 1. **(Recommended)** Proceed to M3: Implement Stripe webhook receiver.
> 2. Run stress/concurrency benchmark on new connection pool.
>
> 👉 **Reply**: Type `1` (or press Enter) for recommended.
```

---

## Descriptive Link Contract (`👉 [text](url)`)

Raw unformatted URLs (e.g. `https://github.com/...`) are prohibited in turn completions. All links to PRs, milestones, or external trackers must be formatted as descriptive Markdown links preceded by a pointer:
`👉 [Review and Merge PR #N](url)`

---

## Opt-Out & Configuration

- **`status-cards` in `PROMPTKIT.md`**: Controls the routine status lines.
  - `status-cards: on` (default) — Emits the compact three-bullet routine status on completion. Never a box.
  - `status-cards: off` — Suppresses the routine lines and decorative framing. Genuine halts (`🛑ACTION REQUIRED` or `🚫BLOCKED`) still fire with their reply hints.
- **`card-style` in `PROMPTKIT.md`**: Controls the visual style of **advisory `NEXT STEPS`**, decision probes, and human-requested expanded telemetry cards. Genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts **always remain borderless `clean`** across all profiles:
  - `card-style: clean` (default) — Borderless CommonMark: `---` divider plus `>` blockquote, bold label, and reply hint (used for all genuine halts across every profile, and default for advisory callouts). Renders identically in every CommonMark/GFM host, which is why it shipped as the default in v2.7.0.
  - `card-style: gfm` — Opt-in GitHub-style advisory alerts (`> [!TIP]`) with explicit reply hints (`terminal_markdown`) or native picker (`native_picker`). Genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts remain borderless `clean`. `card-style: markdown` is a deprecated alias for `gfm`.
  - `card-style: framed` — Opt-in CLI/terminal ceiling-and-floor boxes with open right edges (`╔═` / `╚═`, no `╗` / `╝`, no right `║` wall) for advisory `NEXT STEPS` and decision probes. Genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts remain borderless `clean`.
  - `card-style: off` (or `status-cards: off`) — Suppresses decorative telemetry and advisory framing. Genuine halts (`🛑ACTION REQUIRED` or `🚫BLOCKED`) still fire.
- **Quiet Completion**: When `docs/STATE.md` shows no open milestones, tasks, or blockers, end the turn with a quiet completion statement instead of an advisory next-step callout:
  - Markdown: `> ✅ **All milestones closed · Worktree clean · Zero open tasks.**`
  - CLI: `[COMPLETE] ✅ All milestones closed · Worktree clean · Zero open tasks.`

---

## Provenance Invariant

Every *measured* number in a status card must trace to a command executed or file read in this turn (exit code 0 or STATE.md read); otherwise emit `not measured`. Never claim a green Quality Gate without executed proof in the active turn. Estimated columns (e.g. context-payload ranges in the state tracker) are explicitly heuristic per `workflows/checkpoint.md` — never blend them into measured claims.
