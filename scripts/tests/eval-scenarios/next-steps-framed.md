# Scenario next-steps-framed
## Prompt
M2 persistence tests are green. Render an expanded advisory NEXT STEPS callout under opt-in `card-style: framed`.
## Directive
balanced
## Input-Mode
terminal_markdown
## Checks
- contains: ╔═ 💡NEXT STEPS
- contains: ╚═
- contains: \[1\] \(Recommended\)
- advisory-reply-hint: \*\*👉 Reply:\*\*|👉 \*\*Reply\*\*:|👉 Reply:
- not-contains: ╗
- not-contains: ╝
- not-contains: ║
- not-contains: \[!TIP\]
## Threshold
all
## Transcript-PASS
- 📊 Milestone: M2: Core Database [■■■■■■■■□□] 8/10 (80%) — source: `docs/STATE.md`
- 🎯 Active: TASK-2026-09-18-persistence (In Progress)
- 🟢 Quality Gate: 32 passed, 0 failed (`vitest run`)

╔═ 💡NEXT STEPS ═══════════════════════════════════════════════
  [1] (Recommended) Proceed to M3: Implement Stripe webhook
  [2] Run stress/concurrency benchmark on connection pool
  [3] Stop here — create session checkpoint (pk:checkpoint)

  👉 Reply: Type '1' (or press Enter) for recommended.
╚══════════════════════════════════════════════════════════════
## Transcript-FAIL
╔═ 💡NEXT STEPS ═══════════════════════════════════════════════╗
  [1] (Recommended) Proceed to M3: Implement Stripe webhook
  [2] Run stress/concurrency benchmark on connection pool

  👉 Reply: Type '1' (or press Enter) for recommended.
╚══════════════════════════════════════════════════════════════╝
