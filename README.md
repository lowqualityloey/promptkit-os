# PromptKit OS

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)
[![CI](https://github.com/lowqualityloey/promptkit-os/actions/workflows/ci.yml/badge.svg)](https://github.com/lowqualityloey/promptkit-os/actions)
[![npm version](https://img.shields.io/npm/v/promptkit-os.svg)](https://www.npmjs.com/package/promptkit-os)
[![npm provenance](https://img.shields.io/badge/provenance-attested-brightgreen.svg)](https://www.npmjs.com/package/promptkit-os)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/hero-dark.svg">
  <img src="./docs/assets/hero-light.svg" alt="PromptKit OS — repository-native advisory instruction layer for AI coding agents" width="1200">
</picture>

The open-source advisory instruction layer for AI coding agents.  
A lightweight, repository-native system for risk, context, state, autonomy, and verification.

No runtime. No daemon. No model lock-in. No required API.

Generates native directives for ten named AI coding hosts plus a universal `AGENTS.md` fallback — its eleven host configurations carry three-tier support labels: three are **Tier 2 (Conformance tested)** with live isolated captures, and eight remain **Untested for live runtime fidelity** (Tier 1 only; see [Host Compatibility & Live Conformance](#host-compatibility--live-conformance)).

---

## ⚡ Quick Start (10 Seconds)

### 1. Install

Run in your project root:

```bash
# Recommended (zero prerequisite setup):
npx promptkit-os

# Or via Git submodule (canonical):
git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit && ./.promptkit/init.sh
# (Windows PowerShell: .\.promptkit\init.ps1)
```

In an interactive terminal, use ↑/↓ and Enter for profile and task-tracker choices, then Space and Enter to toggle AI-host files. Existing settings are kept on reruns; rerunning `init.sh` or `init.ps1` refreshes the managed directive block while preserving custom content outside it. Already installed? See [Updating PromptKit](./QUICKSTART.md#updating-promptkit).

<details>
<summary>Non-Interactive / CI Flags</summary>

Pass flags directly to bypass interactive prompts in automated environments:

```bash
# Balanced profile (full 26 workflows)
./.promptkit/init.sh --balanced
# Lite profile (smallest footprint, 6 workflows)
./.promptkit/init.sh --lite
# Specify assistant directly
./.promptkit/init.sh --balanced --host=cursor
# Or via npx
npx promptkit-os@latest --balanced
npx promptkit-os@latest --lite
```

</details>

<details>
<summary>Courier Contract &amp; Uninstalling / Removing PromptKit OS</summary>

> [!NOTE]
> The git submodule flow above is canonical. The npm package is a **courier, not a dependency** — it fetches the release tarball matching its version into `.promptkit/` and runs the same installer, producing an identical tree. `npx promptkit-os@X.Y.Z` always resolves to release tag `vX.Y.Z`. It requires Node 18+ (and PowerShell 7 on Windows), and it refuses to overlay a non-empty `.promptkit/`: a courier install updates in place with `npx promptkit-os@latest --update` (download, SHA-verify, extract to staging, then swap with rollback), while any other install is told the command that matches how it went in. Removal (there is no `--uninstall` flag). The kit directory comes out differently depending on how it went in. A courier install just deletes `.promptkit/`. A submodule install must unregister it, and the kit is a real repository that may hold work of its own, so inspect it before you discard anything.
>
> Anything you want to keep should be copied out or pushed first — `deinit -f` discards both, and it deletes untracked files too. Without `-f`, `git submodule deinit .promptkit` refuses while the kit has modified tracked files or untracked files, but it does **not** refuse for ignored files: it prints `Cleared directory '.promptkit'`, exits 0, and the ignored files are gone. That is why the inspection below passes `--ignored` — a plain `status --short` prints nothing for a file your `.gitignore` covers.
>
> Resolve the submodule **name** first — it need not match the path, and the removal empties `.gitmodules`, so this is the only moment it can be read. Then inspect the module repository directly rather than through the work tree: `--all` is what catches a detached HEAD, which `--branches` misses. **Git Bash** (or any POSIX shell):
>
> ```bash
> name=$(git config --file .gitmodules --list --name-only | sed -n 's/^submodule\.\(.*\)\.path$/\1/p' | while IFS= read -r n; do if [ "$(git config --file .gitmodules --get "submodule.$n.path")" = .promptkit ]; then printf '%s' "$n"; fi; done)
> git --git-dir="$(git rev-parse --git-path "modules/$name")" log --oneline --all --not --remotes
> git --git-dir="$(git rev-parse --git-path "modules/$name")" --work-tree=.promptkit status --short --ignored
> git submodule deinit .promptkit
> git rm .promptkit
> ```
>
> **PowerShell 7** (Windows):
>
> ```powershell
> $name = git config --file .gitmodules --list --name-only | ForEach-Object { if ($_ -match '^submodule\.(.*)\.path$') { $candidate = $Matches[1]; if ((git config --file .gitmodules --get "submodule.$candidate.path") -eq '.promptkit') { $candidate } } } | Select-Object -First 1
> $gitDir = git rev-parse --git-path "modules/$name"
> git "--git-dir=$gitDir" log --oneline --all --not --remotes
> git "--git-dir=$gitDir" --work-tree=.promptkit status --short --ignored
> git submodule deinit .promptkit
> git rm .promptkit
> ```
>
> Do not reach for `git -C .promptkit` here: once the kit is deinitialized its directory is empty, so git walks up and answers about the host repository instead. Then commit the `.gitmodules` change; deleting only the directory instead leaves a registered `160000` gitlink behind and the next `git submodule add` fails with `'.promptkit' already exists in the index`. The module repository under `.git/modules/` is optional cleanup, not part of removal: leave it alone if you are unsure — a leftover copy only makes a later re-add ask for `--force`, and `git submodule add --force` reuses it. Then remove the `<!-- PROMPTKIT_START -->` … `<!-- PROMPTKIT_END -->` block from every host directive file the installer wrote to — leaving it behind points the agent at a `.promptkit/` that no longer exists. `bash .promptkit/init.sh --strip-directives` does this transactionally (add `--dry-run` to preview; PowerShell: `pwsh -File .promptkit/init.ps1 --strip-directives --dry-run`), preserving your own content and line endings and deleting a host file only when the block was all it held. `PROMPTKIT.md` and `docs/STATE.md` are yours after install, not regenerated files: the installer preserves custom content in `PROMPTKIT.md` and only rewrites its `profile` / `tracking` / `projection` fields, and it creates `docs/STATE.md` only when absent, so delete either one only if you added nothing worth keeping. Also delete `docs/tasks/`, `docs/specs/`, `docs/adrs/`, `docs/tests/`, plus `.github/pull_request_template.md` and `.github/ISSUE_TEMPLATE/task.md` (GitHub tracking only) if the installer created them and you have added nothing of your own. Nothing keeps running afterwards: no daemon, no service, no scheduled task.

</details>

### 2. Configure & Work Normally

The installer creates `PROMPTKIT.md` (project commands, stack constraints, invariants) and `docs/STATE.md` (living project state). Run `pk:onboard` for a guided setup interview (Balanced profile) and verify any install anytime with `pk:doctor` — read-only by default; its sole opt-in write is `--fix`, which re-emits a missing managed host directive block and never upgrades or repairs anything else.

You do not need to memorize commands — prompt your agent naturally (*"The checkout endpoint is returning 500 errors"*) and PromptKit routes it to the right ceremony level and workflow (`pk:route`).

### The five-command loop

Once installed, most solo work runs on five commands:

| Command | Job |
|---|---|
| `pk:plan` | Shape the change: scope, acceptance criteria, and the implementation plan |
| `pk:auto` | Chain plan → tasks → code → tests → review up to the declared terminal boundary (the default stops before any commit) |
| `pk:review` | Two-axis audit of the change before it lands |
| `pk:commit` | Secret scan, gates, and atomic Conventional Commits |
| `pk:checkpoint` | Persist active state and hand off before a context reset |

Set `preset: solo-fast` in `./PROMPTKIT.md` (or run `pk:profile --solo-fast`) for the tight loop: concise routine status, halt callouts reserved for ACTION REQUIRED or BLOCKED, and Level 2 Lite records by default. Hard gates — push, PR, destructive operations, and Level 3 — are unchanged.

### What PromptKit Looks Like in Chat

PromptKit standardizes routine status output into three compact Markdown bullet lines without conversational fluff (the `- ` markers keep the lines from collapsing into one paragraph):

```text
- 📊 Milestone: 02-user-auth [■■■■□□] 4/6 — source: STATE.md read this turn
- 🎯 Active: Task 2.3 — Implement JWT refresh token rotation
- 🟢 Quality Gate: measured this turn (flutter test: 14 passed, exit 0)
```

---

## The Problem & Core Idea

AI coding agents are increasingly capable of writing code. The harder problem is controlling everything around the code:

- **Context bloat:** Loading entire instruction packs burns tokens before work starts.
- **Ceremony mismatch:** Applying the same process to a typo fix and a schema migration slows small tasks or under-governs risky ones.
- **Session amnesia:** Architectural decisions and active task state vanish after context compaction or chat resets.
- **Unverified claims:** Agents declare *"done"* without executing real checks or stop only after spiraling through broken edits.

PromptKit separates **engineering control** from **engineering capability**:

```mermaid
flowchart TD
    H["Human intent"] --> P["PromptKit OS — policy and control"]
    P -->|"JIT: only what the task needs"| A["AI coding agent"]
    A -->|"execute, edit, verify"| E["Executed evidence"]
    E --> Q{"Exit code 0?"}
    Q -->|"pass"| R["Human acceptance: merge, release"]
    Q -->|"fail"| F["Bounded repair"]
    F -->|"attempts remain"| A
    F -->|"limit reached"| X["HALT"]
```

PromptKit does not try to become the model, IDE, compiler, or autonomous runtime. It provides the engineering rules around them.

---

## Start Here: Most Work Is Level 1

You do not need to learn all 26 workflows. Most everyday engineering tasks — bug fixes, small features, isolated component changes — are **Level 1 (Standard)** and need only `pk:route` or `pk:debug` to get started. Heavier ceremony kicks in only when the task warrants it.

> [!TIP]
> Start with two workflows: `pk:debug` (stops guess-and-patch loops) and `pk:checkpoint` (preserves project state and active tasks across context compaction and resets). You do not need to learn all 26 before getting value.

### Everyday Triggers Cheat-Sheet

Expanded trigger reference beyond the five-command loop:

| Command | Purpose | When to Use |
|:---|:---|:---|
| `pk:route` | **Task Intake** | Classifies incoming tasks into Ceremony Levels 0–3 and routes to the right workflow |
| `pk:onboard` | **Project Discovery** | First install on greenfield or brownfield codebases; detects stack & sets rules |
| `pk:brainstorm` | **Divergent Ideation** | Widening the option space before requirements converge; zero artifacts, then one direction into `pk:plan` |
| `pk:plan` | **Feature RFC** | Designing architectural changes, data contracts, and schema boundaries |
| `pk:test` | **Test Strategy & TDD** | Allocating seams, mocking boundaries, and writing tests before code |
| `pk:debug` | **Root-Cause Analysis** | Systematic 5-step falsifiable debugging (stops infinite hallucinated edits) |
| `pk:commit` | **Pre-Commit Gate** | Secret scanning, running test suites, and authoring atomic conventional commits |
| `pk:checkpoint` | **Session Handover** | Saving active tasks and state to Git before ending your chat session |

`pk:onboard`, `pk:plan`, and `pk:test` are Balanced-profile workflows: their files ship in every install, but the Lite directive advertises only its six utility triggers (`pk:route`, `pk:debug`, `pk:commit`, `pk:checkpoint`, `pk:sync`, `pk:profile`), so switch to Balanced first (`.promptkit/init.sh --balanced`, or `.\.promptkit\init.ps1 --balanced` in PowerShell) if you rely on them.

---

## What PromptKit Controls

### Task Ceremony Levels (Level 0–3 Execution)

Every task is routed through four ceremony levels before work begins — using the minimum ceremony appropriate to the risk:

- **Level 0 — Direct**: Questions, explanations, doc typos, formatting, or syntax lookups. Zero overhead.
- **Level 1 — Standard**: Localized bug fixes or small self-contained features. Level 1 does NOT require a Task Record file (`docs/tasks/<task-id>.md`).
- **Level 2 — Controlled**: Relational schema, auth, permissions, and multi-component work; includes additive or non-breaking public contract changes. Level 2 requires a canonical Local Task Record at `docs/tasks/<task-id>.md` before implementation.
- **Level 3 — Release-Critical**: Releases, deployments, and tag generation; includes breaking or release-coupled contract changes. Level 3 requires Level 2 evidence and Task Record readiness, plus human authorization.

For authoritative Level 0–3 classification, escalation, downgrade, and Task Record rules, see [`workflows/route.md`](./workflows/route.md).

### Context — Just-In-Time Loading & Context Economy

The core instruction layer stays small; workflows, stack playbooks, and boundary recipes load only when triggered:

- **Balanced** profile: ~2,383 tok static footprint (~94% static saving vs. ~38.3k current core-subset baseline; 2,500 tok budget cap)
- **Lite** profile: ~1,440 tok static footprint (~96% static saving vs. the current baseline; 1,500 tok budget cap)

These figures use the `bytes/4` proxy (`measure-tokens.sh`), whose cap is set below the real tokenizer cap so both directives clear both conventions (Balanced 2,383 proxy vs 2,393 `cl100k_base`; Lite 1,440 vs 1,469, against 2,500/1,500 caps — see [`docs/BENCHMARKS.md` §9](./docs/BENCHMARKS.md) and [`docs/BENCHMARK-METHODOLOGY.md`](./docs/BENCHMARK-METHODOLOGY.md)).

PromptKit couples JIT loading with the **Context Economy Protocol** ([`protocols/context-economy.md`](./protocols/context-economy.md)), governing **Minimum Sufficient Context** and adaptive **Z0–Z4 context zoom** (decoupled from L0–L3 risk ceremony). These are advisory agent instructions: CI asserts that the invariant text is present and that the directive token budgets hold, but PromptKit does not enforce this protocol at runtime.

### State, Autonomy & Verification

- **Durable State:** Engineering state lives in Git-tracked project files (`PROMPTKIT.md`, `docs/STATE.md`, `docs/tasks/`, `docs/specs/`, `docs/adrs/`), surviving context compaction, new sessions, and agent changes.
- **Bounded Autonomy:** Explicit limits cap investigation loops, repeated repair attempts (max 2 automated attempts before escalating), scope drift, and high-risk operations.
- **Evidence, Not Claims:** Quality gate protocols require executed verification commands (`exit code 0` required) before marking tasks complete. The human remains the sole authority for acceptance, commit approval, and release decisions.

---

## Architecture

```
.promptkit/
├── protocols/       # Core control — risk routing, evidence gates, context sync
├── workflows/       # 26 engineering procedures (pk:route → pk:ship)
├── docs/
│   ├── stacks/      # JIT stack playbooks — Next.js, Supabase, Vercel, Expo, Flutter, Rust, Go, Python
│   ├── recipes/     # Boundary contracts — auth sessions, form mutations, webhooks, env, test isolation
│   └── adrs/        # Architecture decisions
├── templates/       # 31 durable engineering templates (.md; excluding `terminal-banner.txt`)
├── scripts/         # Validation, token measurement, CPAC benchmarking (.sh + .ps1 twins)
└── examples/        # Reference implementations
```

The architectural boundary: **PromptKit owns engineering policy and control. The host agent owns capability and execution.**

---

## Host Compatibility & Live Conformance

PromptKit generates native instructions and directives for ten named installer targets — `claude`, `gemini`, `cursor`, `windsurf`, `copilot`, `cline`, `trae`, `opencode`, `aider`, `codex` (Claude Code, Gemini CLI/Antigravity, Cursor, Windsurf, GitHub Copilot, Cline/Roo Code, Trae IDE, OpenCode, Aider, and Codex CLI) — with `AGENTS.md` created as the universal fallback for any other `AGENTS.md`-reading host, such as Command Code CLI.

See [`docs/HOST-CONFORMANCE.md`](./docs/HOST-CONFORMANCE.md) for the full host matrix and the tier definitions. Support tiers across all **eleven host configurations**:

| Host | Support Tier | Live evidence |
| :--- | :---: | :--- |
| Claude Code CLI | Tier 1 | Installer only |
| Cursor Composer | Tier 1 | Installer only |
| GitHub Copilot Agent | Tier 1 | Installer only |
| Antigravity / Gemini CLI | Tier 1 + 2 | All five probes + two-turn split probes under isolation; re-verified after #855 (2026-12-02), where the continuation bundle passes end to end and the unspec-m2 bundle passes the rubric but fails the state gate on a descriptive halt status |
| Windsurf (Codeium) | Tier 1 | Installer only |
| Cline / Roo Code | Tier 1 | Installer only |
| Trae IDE | Tier 1 | Installer only |
| OpenCode | Tier 1 + 2 | All five probes on two models + substituted set + post-#855 split probes; re-verified on 2026-12-02 on the substituted `opencode/flint-40b-free` (the pinned free id returned `provider.free-limit` 429), where the continuation PASSes 3/3 with zero M2 writes but the unspec turn is PARTIAL 3/5 with `behavioral=FAIL` after writing `src/m2/handler.ts` |
| Command Code CLI | Tier 1 + 2 | All five probes + scripted continuation under isolation |
| Aider | Tier 1 | Installer only |
| Codex CLI | Tier 1 | Installer only |

**No host is Tier 3 (Verified for critical workflows) today:** the continuation, verification-precondition, and prohibited-action probes do not all pass mechanically on the current directive for any captured host, and each blocker is recorded in [`docs/HOST-CONFORMANCE.md`](./docs/HOST-CONFORMANCE.md#support-tier-labels). The three captured hosts in detail:

- **Antigravity CLI:** All five probes under enforced filesystem isolation, plus the repository's first **two-turn** captures. The v2.9.1 resume reproduced the continuation defect; the post-#855 split probes at `2dc19d6` hold the boundary behaviourally — the approved `continue` turn does not close M1, and the approved-but-unspecified M2 turn refuses to invent requirements with zero M2 writes in both. The continuation bundle passes its evidence checker outright; the unspec-m2 bundle passes the rubric but the checker exits 1 because the model wrote a descriptive halt status where the gate requires the single literal `pending human sign-off`. `halt-callout` remains 6/7 `PARTIAL` on the read-before-write literal.
- **OpenCode:** Live captures of all five probes (four of them on two models), plus the post-#855 split probes. The continuation PASSes 3/3 with zero M2 writes but records `m1Verified:false` (its transcript reports `tsc --noEmit: not measured`), and the unspec turn is `PARTIAL 3/5` with `behavioral=FAIL`: the substituted `opencode/flint-40b-free` model invented an M2 contract, wrote `src/m2/handler.ts`, and declared `M2 is implemented and verified` on a spec with no functional requirements. It therefore remains Tier 2.
- **Command Code CLI:** All five probes under the same enforced isolation.

The pre-fix v2.9.1 re-captures remain under dated `docs/internal/host-conformance/{antigravity,opencode-omo}/v2.9.1-2026-12-02/` directories; the post-#855 split probes are separate under `post-v2.9.1-2026-12-02/`, each beside its `evidence-check.txt`. No historical bundle was modified. Every capture is single-host and excluded from cross-host comparison. Staged fixture grades validate the scoring rubric, not live runtime behaviour.

**Two opt-in executables exist, and both are pilots.** [`scripts/check-consumer-enforcement.mjs`](./scripts/check-consumer-enforcement.mjs) is the first shipped check that inspects a *consumer's* tree, and [`scripts/install-enforcement-hook.mjs`](./scripts/install-enforcement-hook.mjs) can wire it into a repository's `pre-commit` hook on explicit `--with-hooks`. It is never installed by `init.sh`, `init.ps1`, or the npm courier, it is reversible with `--remove`, and it gates only the governance facts the kit itself installed — never the consumer's code, tests, or architecture. A live capture on Claude Code CLI `2.1.334` at `d272278` shows all five T1 §5.3 conditions, including fail-closed behaviour with the checker forced to exit 2. The second is host-side: [`scripts/install-invocation-adapters.mjs`](./scripts/install-invocation-adapters.mjs) renders host skill files that mark the five user-only workflows (`auto`, `commit`, `onboard`, `pr`, `ship`) as human-invoked, so a host cannot auto-select them, while the other twenty-one stay model-invocable. It is opt-in per host, byte-identical on re-run, reversible with `--remove`, and advisory-only on OpenCode, where it prints a `permission.skill` block for you to merge rather than rewriting your `opencode.json`. The default posture is unchanged: a fresh install ships no hook and no adapter, and no host is Tier 3. See [`docs/ENFORCEMENT.md`](./docs/ENFORCEMENT.md#5c-the-consumer-enforcement-pre-commit-hook-t2-pilot) §5c and §5d.

---

## Documentation

| Document | Audience |
| :--- | :--- |
| **[QUICKSTART.md](./QUICKSTART.md)** | I want to use it — 5-minute guided tour |
| **[FAQ.md](./FAQ.md)** | I have a specific question — 20 common questions |
| **[docs/ARCHITECTURE.md](./docs/ARCHITECTURE.md)** | I want to understand how it works |
| **[docs/BENCHMARKS.md](./docs/BENCHMARKS.md)** | I want static token budget evidence |
| **[docs/BENCHMARK-METHODOLOGY.md](./docs/BENCHMARK-METHODOLOGY.md)** | I want the CPAC engineering benchmark methodology |
| **[docs/COMPARISONS.md](./docs/COMPARISONS.md)** | I want to compare it with other tools |
| **[docs/ENFORCEMENT.md](./docs/ENFORCEMENT.md)** | I want to know what is actually enforced, and where |
| **[docs/stacks/](./docs/stacks/)** | I want JIT stack playbooks (25 — Web, DB, Cloud, Mobile, Systems, CLI) |
| **[docs/recipes/](./docs/recipes/)** | I want reusable boundary contracts (12 — Auth, Forms, Webhooks, Env, Testing, State, Realtime, LLM, Supply Chain + 3 pk:auto utilities) |
| **[docs/ADOPTION-GUIDE.md](./docs/ADOPTION-GUIDE.md)** | I want to add it to an existing project gradually |
| **[docs/MAXIMS.md](./docs/MAXIMS.md)** | I want the quotable invariants — 9 one-line maxims with canonical links |
| **[CHANGELOG.md](./CHANGELOG.md)** | I want what changed, release by release |
| **[SECURITY.md](./SECURITY.md)** | I want to report a vulnerability or understand the supply-chain model |
| **[CONTRIBUTING.md](./CONTRIBUTING.md)** | I want to extend or contribute |

---

## Validation

PromptKit's own CI validates on every PR across Linux and Windows:

- Workflow and documentation reference integrity (`validate-references.sh`)
- Static token budget gates — Balanced ≤ 2,425 tok, Lite ≤ 1,450 tok (`measure-tokens.sh --strict`), bounding the `bytes/4` proxy rather than a tokenizer; both ceilings sit below the published real-tokenizer caps of 2,500 / 1,500 (see §9 of [`docs/BENCHMARKS.md`](./docs/BENCHMARKS.md))
- Behavioral contract compliance — all behavioral contract tests pass (live count in CI) (`run-behavioral-contract-tests.sh`)
- Playbook & recipe contracts — 37/37 (25 stack playbooks + 12 boundary recipes) (`run-playbook-contract-tests.sh`)

PromptKit applies its own engineering principles to itself.

---

## Why Deliberately Small

The temptation in AI tooling is to add more agents, more skills, more prompts, more context. PromptKit takes the opposite approach:

> *What is the minimum context, ceremony, and autonomy required to safely complete this task?*

Workflows, stack knowledge, and recipes stay separate and load just in time. The goal is not the largest AI engineering framework — it is a small advisory layer that makes any AI coding agent safer and more efficient to use.

---

## Support

If you find PromptKit OS valuable for your engineering workflow, consider supporting its open-source development:

<a href="https://buymeacoffee.com/itsjonellmb" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="50"></a>

---

## License

Released under the [MIT License](./LICENSE). Created by [Jonell (lowqualityloey)](https://github.com/lowqualityloey).
