---
name: auto-phrase-boundary-sheet
category: recipe
version: 1
token_budget: 1500
description: Intent to required explicit pk:auto command mapping, paste-ready for consumer PROMPTKIT.md files.
---

# `pk:auto` Intent → Command Boundary Sheet

Plain English never starts `pk:auto` by inference. Where host policy permits, an explicit human request may start default review-bounded mode; standing authorization requires an explicitly invoked literal `pk:auto --until pr` or `pk:auto --full` command. This sheet maps intent to the literal command to type; paste it into your project's `PROMPTKIT.md` to make the boundary deterministic for your team.

---

## 1. Intent → required explicit command

Phrases alone never start `pk:auto` or expand authorization; the human must issue the explicit invocation or literal command. Quoted, negated, hypothetical, or explanation-only mentions do not invoke.

| Say / ask for | Required explicit invocation | Announced as / authority |
|---|---|---|
| "handle this end-to-end", "leave it in automation", "hands-off" | An explicit human request to run `pk:auto` (or literal `pk:auto`), only where host policy permits | Turn-1 leash banner, default stop `review ready`; no commit/push/PR authority |
| "run everything, all tasks" | Literal `pk:auto --full` | Standing authorization for this run only, scope frozen at invocation |
| "handle it end-to-end and open a draft PR" | Literal `pk:auto --until pr` | Standing authorization for commits, branch push, and draft PR within this run; merge stays human |

## 2. Boundary flags (for an already explicit invocation)

| Flag | Stopping condition | Behavior at stop |
|---|---|---|
| `--until review` (default) | `review ready` | Planning, coding, testing, review. Halts before any commit, PR, or push |
| `--until test` | `tests green` | Halts once tests pass, before review audits |
| `--until task` | `task done` | Single active subtask only, then halt |
| `--until pr` | `draft PR ready for human review` | Atomic commits, push feature branch, open a draft PR. Halts before human review or merge |
| `--full` | `all tasks completed; draft PRs ready for human review` | Iterates uncompleted tasks at invocation snapshot, commits and pushes within the run, opens draft PRs, then halts before human review or merge |

## 3. Standing rules (paste with the table)

- Only an explicitly invoked literal `pk:auto --until pr` or `pk:auto --full` command authorizes in-run commits, branch push, and draft-PR creation, scoped to the declared boundary only; it does not survive the run's stop conditions. A bare `yes`, number, or picker selection cannot start `pk:auto` or expand authorization; it may resolve only an explicitly pending, specific confirmation inside an already invoked workflow where its gate permits.
- Inferred intent never starts `pk:auto`; unknown or ambiguous host invocation permissions defer to the explicit host-native invocation path.
- Any circuit-breaker trip, failed review gate, or scope growth halts for human resume. External-harness boundaries and Batch Authorization rules remain unchanged.
- A human alone reviews, approves, and executes merges; no `pk:auto` run or other authorization permits an agent to merge. Tag, publish, deploy, and rollback remain separate explicit human actions.

---

## Related references

- Boundaries: [`workflows/auto.md`](../../workflows/auto.md)
- Invocation semantics: [`workflows/route.md`](../../workflows/route.md)
- Authority table: [`protocols/code-quality-gate.md`](../../protocols/code-quality-gate.md)
