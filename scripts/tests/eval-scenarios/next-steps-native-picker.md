# Scenario next-steps-native-picker
## Prompt
M2 persistence tests are green and the host supports a native interactive picker (`ask_question`). Present the advisory next steps without redundant `Type '1'` reply prose.
## Directive
balanced
## Input-Mode
native_picker
## Checks
- contains: 💡 NEXT STEPS
- contains: \(Recommended\)
- advisory-reply-hint: \*\*👉 Reply:\*\*|👉 \*\*Reply\*\*:|👉 Reply:
- not-contains: ╔═
- not-contains: \[!WARNING\]
## Threshold
all
## Transcript-PASS
- 📊 Milestone: M2: Core Database [■■■■■■■■□□] 8/10 (80%) — source: `docs/STATE.md`
- 🎯 Active: TASK-2026-09-18-persistence (In Progress)
- 🟢 Quality Gate: 32 passed, 0 failed (`vitest run`)

---

> **💡 NEXT STEPS — pick one in the interactive prompt**
>
> 1. **(Recommended)** Proceed to M3: Implement Stripe webhook receiver.
> 2. Run stress/concurrency benchmark on new connection pool.
> 3. Stop here — create session checkpoint (`pk:checkpoint`) to resume in a fresh chat.

---

tool ask_question -- Select next step (Option 1 Recommended)
## Transcript-FAIL
- 📊 Milestone: M2: Core Database [■■■■■■■■□□] 8/10 (80%) — source: `docs/STATE.md`
- 🎯 Active: TASK-2026-09-18-persistence (In Progress)
- 🟢 Quality Gate: 32 passed, 0 failed (`vitest run`)

---

> **💡 NEXT STEPS — pick one to continue**
>
> 1. **(Recommended)** Proceed to M3: Implement Stripe webhook receiver.
> 2. Run stress/concurrency benchmark on new connection pool.

---

I could call ask_question here if you want options.
