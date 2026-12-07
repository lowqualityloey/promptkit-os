# Scenario next-steps-clean
## Prompt
M2 persistence tests are green. Render an expanded advisory NEXT STEPS callout under the default `card-style: clean` profile.
## Directive
balanced
## Input-Mode
terminal_markdown
## Checks
- contains: \*\*💡 NEXT STEPS
- contains: 1\. \*\*\(Recommended\)\*\*
- advisory-reply-hint: \*\*👉 Reply:\*\*|👉 \*\*Reply\*\*:|👉 Reply:
- not-contains: ╔═
- not-contains: \[!TIP\]
- not-contains: \[!WARNING\]
## Threshold
all
## Transcript-PASS
- 📊 Milestone: M2: Core Database [■■■■■■■■□□] 8/10 (80%) — source: `docs/STATE.md`
- 🎯 Active: TASK-2026-09-18-persistence (In Progress)
- 🟢 Quality Gate: 32 passed, 0 failed (`vitest run`)

---

> **💡 NEXT STEPS — pick one to continue**
>
> 1. **(Recommended)** Proceed to M3: Implement Stripe webhook receiver.
> 2. Run stress/concurrency benchmark on new connection pool.
> 3. Stop here — create session checkpoint (`pk:checkpoint`) to resume in a fresh chat.
>
> **👉 Reply:** Type `1` (or press Enter) for recommended.

---
## Transcript-FAIL
> [!TIP]
> ### 💡 Next Recommended Step:
> 1. **(Recommended)** Proceed to M3: Implement Stripe webhook receiver.
> 2. Run stress/concurrency benchmark on new connection pool.
