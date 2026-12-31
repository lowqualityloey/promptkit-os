# PromptKit OS Quickstart (5 Minutes)

Welcome! This guide gets you productive with PromptKit OS in 5 minutes. The recommended beginner install is `npx promptkit-os@latest`. The beginner command set is the same five-command loop named in the README: `pk:plan`, `pk:auto`, `pk:review`, `pk:commit`, and `pk:checkpoint` (plus `pk:route` and `pk:debug` as the first Lite triggers).

---

## Step 1: Installation (10 seconds)

### Install options

Run in your project root:

```bash
# Recommended beginner path (zero prerequisite setup):
npx promptkit-os@latest
```

The Git submodule is the canonical source-controlled integration. Use it when your team wants the kit pinned and versioned in the repository. It is not presented here as a second equally-recommended beginner path.

```bash
# Canonical source-controlled integration (manual):
# macOS / Linux (Bash / Zsh):
git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit && ./.promptkit/init.sh

# Windows (PowerShell):
git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit; .\.promptkit\init.ps1
```

When run in an interactive terminal, `init.sh` / `init.ps1` opens a keyboard-driven setup wizard. Use ↑/↓ and Enter for profile and task-tracker choices, then Space and Enter to toggle AI-host files. The optional GitHub projection is a checkbox under local tracking. A final review lets you edit a choice, install, or cancel. Existing settings are kept on reruns.

Profile is stored in `PROMPTKIT.md` as `profile: lite|balanced|turbo`. Switch anytime: `.promptkit/init.sh --balanced` or `--lite` (PowerShell: `.\.promptkit\init.ps1 --balanced` or `--lite`).

**Fresh project (no code yet)?** Run `pk:onboard` before `pk:plan` — the bounded discovery interview captures MVP intent, surfaces, deployment target, auth & data needs, and design references (Figma, screenshots, docs), then writes `size:` / `intake-status:` into `PROMPTKIT.md`. Both are Balanced-profile workflows: their files ship in every install, but the Lite directive advertises only its six utility triggers, so switch to Balanced first (`.promptkit/init.sh --balanced`, or `.\.promptkit\init.ps1 --balanced` in PowerShell) if you rely on them.  
**Prefer quiet completions?** Routine completion is already three compact Markdown bullet lines, never a box; set `status-cards: off` in `PROMPTKIT.md` to suppress them entirely (halts still fire). Separately, recommendations go quiet on their own when nothing is pending — and a finished project seals with a closeout record (see [`docs/ARCHITECTURE.md`](./docs/ARCHITECTURE.md)).

<details>
<summary>Non-Interactive / CI Flags & Turbo</summary>

In CI or non-interactive environments, pass flags; the wizard does not block on redirected input. Set `PROMPTKIT_NO_INTERACTIVE=1` to skip it even in a terminal:

```bash
# Balanced profile (full 26 workflows)
./.promptkit/init.sh --balanced

# Lite profile (smallest footprint, 6 workflows)
./.promptkit/init.sh --lite

# Turbo experimental (parallel subagent waves, requires --experimental)
./.promptkit/init.sh --turbo --experimental

# Or via npx
npx promptkit-os@latest --balanced
npx promptkit-os@latest --lite
```

The npm package is a **courier, not a dependency**: it fetches the release tarball matching its own version into `.promptkit/` and runs the same `init.sh` / `init.ps1` above, so the resulting tree is identical to the submodule path. It requires Node 18+ (and PowerShell 7 on Windows). A courier update downloads, SHA-verifies, extracts to staging, then swaps with rollback. `npx promptkit-os@X.Y.Z` always resolves to release tag `vX.Y.Z`, never a moving ref. The git submodule path above remains canonical, and it is also how you **update** a submodule install. A courier install updates in place with `npx promptkit-os@latest --update`; for any other non-empty `.promptkit/` the courier refuses to overlay it and prints the update command matching your install type.

**Removal**: see [Removing PromptKit OS](#removing-promptkit-os) below for the full procedure. A courier install deletes `.promptkit/` after stripping directives; a submodule install must unregister the submodule first. There is no `--uninstall` flag.

</details>

<details>
<summary>Or install step-by-step</summary>

```bash
# 1. Add as a git submodule
git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit

# 2. Run platform setup
./.promptkit/init.sh      # macOS/Linux
.\.promptkit\init.ps1     # Windows
```

</details>

**What this does**: Creates core `docs/` directories (`tasks/`, `specs/`, `adrs/`, `tests/`), scaffolds `PROMPTKIT.md` and `docs/STATE.md`, asks where tasks live (`tracking: local|github|jira|linear` — Jira/Linear manual import), advises MCP (or CLI fallback), and injects the lightweight directive router into your AI assistant configuration (`AGENTS.md`, `CLAUDE.md`, `.cursorrules`, etc.).

**Verify the install**: prompt your agent with `pk:doctor` — a read-only audit (host directives, engine version, ignore-state, docs drift, intake provenance, submodule registration) that reports rot. It writes nothing unless you pass `--fix`, whose only effect is re-emitting a missing managed host directive block.

### Updating PromptKit

Pull the latest engine and re-run the installer (idempotent — never overwrites files you own):

```bash
# Installed via git submodule
git submodule update --remote --merge .promptkit
bash .promptkit/init.sh      # macOS/Linux (use --balanced or --lite to switch profile)
.\.promptkit\init.ps1        # Windows

# Installed via npm courier (atomic replace; refuses submodules and --force)
npx promptkit-os@latest --update

# Installed via direct clone
git -C .promptkit pull origin main && bash .promptkit/init.sh
```

Then run `pk:sync` in your next session so the agent hot-reloads the updated rules.
Migrating from the pre-2.0.0 Jev/System One assisted router? See the [migration and upgrade guide](docs/MIGRATION.md).

---

## Step 2: Your First Workflow (1 minute)

> [!NOTE]
> **Optional goals and engineering principles (v2.14):** Approved `GOAL-*` and active `PRINCIPLE-*` entries are optional; nothing is approved, promoted, researched, or written to `PROMPTKIT.md` automatically, and rejected candidates stay out of active guidance. Fresh installs include empty optional §8/§9 placeholders; existing projects and legacy profiles without §8/§9 remain valid and preserved. Adoption needs no reinstall, no mandatory interview, and no unconditional migration — an explicitly authorized profile edit may add only the compact projection while preserving user-owned content. Lite advertises only its six utility triggers (`pk:route`, `pk:debug`, `pk:commit`, `pk:checkpoint`, `pk:sync`, `pk:profile`), Balanced provides the full guided workflow experience, and Turbo remains experimental behind its existing `--experimental` and authorization requirements, including human Level 3 approval. Ready-to-copy read-only inspection, approval/rejection, selective recording, and planning/research/review prompts are in [Optional goals and principles adoption](./docs/ADOPTION-GUIDE.md#optional-goals-and-principles-adoption).

### Scenario: "I want to understand how to use this system"

**Command**: `pk:route`

```
You: pk:route

AI: [Shows decision matrix]
    - New feature? → pk:plan
    - Bug/crash? → pk:debug
    - Remediation of review finding? → pk:fix
    - Structural code refactoring? → pk:refactor
    - Need guidance? → pk:tutor
    - Code review? → pk:review
```

**What it does**: Acts as your workflow GPS, routing you to the right protocol based on your current task. External skills (such as `skills.sh` skills or host `/skill` commands) act as subordinate helpers; PromptKit OS remains authoritative for task routing, evidence rules, safety boundaries, and human authorization.

> [!TIP]
> **Automatic Ecosystem Adaptation**: If you are working in Rust, Go, Python, Expo, Flutter, Next.js, or Supabase, PromptKit OS automatically loads the appropriate JIT Stack Playbook ([`docs/stacks/`](./docs/stacks/)) and Contract Boundary Recipes ([`docs/recipes/`](./docs/recipes/)) with zero static prompt bloat.

---

## Step 3: The five-command loop (3 minutes)

This is the same named beginner set as the README five-command loop. Each command below states its beginner purpose and profile availability. `pk:plan`, `pk:auto`, and `pk:review` are Balanced-profile workflows. `pk:commit` and `pk:checkpoint` work in Balanced and Lite. `pk:debug` and `pk:route` are Lite utility triggers and also ship in Balanced.

| Command | Beginner job | Profile |
|---|---|---|
| `pk:plan` | Shape the change: scope, acceptance criteria, and the implementation plan | Balanced |
| `pk:auto` | Chain plan → tasks → code → tests → review up to the declared terminal boundary | Balanced |
| `pk:review` | Two-axis audit of the change before it lands | Balanced |
| `pk:commit` | Secret scan, gates, and atomic Conventional Commits | Balanced + Lite |
| `pk:checkpoint` | Persist active state and hand off before a context reset | Balanced + Lite |

### 🎯 Scenario 1: Planning a New Feature (`pk:plan`, in the loop)

**Command**: `pk:plan`

```
You: pk:plan - Add user invitation system with email verification

AI: [Guided through 6 phases]
    1. Define problem & non-goals
    2. Design deep modules & seams
    3. Database schema with Expand-Contract migration
    4. FMEA threat modeling
    5. Break into TDD milestones
    6. Generate RFC spec → docs/specs/
```

**Output**: `docs/specs/YYYY-MM-DD-spec-user-invitations.md`

**Key Benefit**: Prevents "code first, regret later" by forcing architectural thinking upfront.

---

### 🐛 Scenario 2: Debugging a Broken Feature (`pk:debug`, Lite utility trigger)

**Command**: `pk:debug`

```
You: pk:debug - Login returns 500 error randomly

AI: [Scientific debugging protocol]
    Phase 1: Build feedback loop (< 3 sec reproduction)
    Phase 2: Minimize to load-bearing core
    Phase 3: Generate 3-5 falsifiable hypotheses
    Phase 4: Tag instrumentation [DEBUG-a4f2]
    Phase 5: 5 Whys root cause analysis
    Phase 6: Write regression test, apply fix
    Phase 7: Clean probes, document RCA
```

**Output**: Fixed code + regression test + optional `docs/rca/YYYY-MM-DD-login-500.md`

**Key Benefit**: Eliminates "shotgun debugging" (random code changes hoping errors disappear).

---

### 🎓 Scenario 3: Learning a New Concept (`pk:tutor`, beyond the loop)

**Command**: `pk:tutor`

```
You: pk:tutor - How does React Server Components streaming work?

AI: [3-tier progressive hints]
    Tier 1: Conceptual model with ASCII diagrams
    Tier 2: Interface contracts & pseudocode
    Tier 3: Only if blocked - minimal syntax snippets

    [No unsolicited code dumps]
    [Requires teach-back verification]
```

**Modes**:
- `pk:tutor beginner` - Fast confidence building
- `pk:tutor` - Default guided builder
- `pk:tutor architect` - Senior edge-case probing
- `pk:grill` - Staff interview defense drill

**Key Benefit**: You write all code yourself and actually learn instead of copy-pasting.

---

### ✅ Scenario 4: Code Review Before PR (`pk:review`, in the loop)

**Command**: `pk:review`

```
You: pk:review - Review my changes against main

AI: [Two-axis audit]
    Axis 1: Spec Fidelity
    - Missing requirements?
    - Scope creep?
    - Implementation bugs?
    
    Axis 2: Technical Standards
    - Fowler's 12 code smells
    - Security (OWASP, data loss prevention)
    - Performance (N+1 queries, indexes)
    - Accessibility (WCAG 2.2 AA)
    - Testing coverage

Severity: 🚨 [BLOCKING] | ⚠️ [IMPORTANT] | 💡 [SUGGEST] | 👏 [PRAISE]
```

**Key Benefit**: Catches issues before CI/CD fails or reviewer feedback.

---

## Step 4: The Magic Commands You'll Use Daily

| When You Need... | Use This | Takes |
|:---|:---|:---|
| **"What workflow do I need?"** | `pk:route` | 10 sec |
| **"Plan a feature properly"** | `pk:plan` | 15-30 min |
| **"Fix this bug scientifically"** | `pk:debug` | Varies |
| **"Learn without code dumps"** | `pk:tutor` | 10-20 min |
| **"Review my code"** | `pk:review` | 5-10 min |
| **"Commit this cleanly"** | `pk:commit` | 2 min |
| **"Pause and hand off session"** | `pk:checkpoint` | 3 min |

---

## Removing PromptKit OS

There is no `--uninstall` flag. How the kit directory comes out depends on how it went in. A courier install just deletes `.promptkit/`. A submodule install must unregister it, and the kit is a real repository that may hold work of its own, so inspect it before you discard anything.

Anything you want to keep should be copied out or pushed first — `deinit -f` discards both tracked work and untracked files. Without `-f`, `git submodule deinit .promptkit` refuses while the kit has modified tracked files or untracked files, but it does **not** refuse for ignored files: it prints `Cleared directory '.promptkit'`, exits 0, and the ignored files are gone. That is why the inspection below passes `--ignored` — a plain `status --short` prints nothing for a file your `.gitignore` covers.

Resolve the submodule **name** first — it need not match the path, and the removal empties `.gitmodules`, so this is the only moment it can be read. Then inspect the module repository directly rather than through the work tree: `--all` is what catches a detached HEAD, which `--branches` misses.

**Git Bash** (or any POSIX shell):

```bash
name=$(git config --file .gitmodules --list --name-only | sed -n 's/^submodule\.\(.*\)\.path$/\1/p' | while IFS= read -r n; do if [ "$(git config --file .gitmodules --get "submodule.$n.path")" = .promptkit ]; then printf '%s' "$n"; fi; done)
git --git-dir="$(git rev-parse --git-path "modules/$name")" log --oneline --all --not --remotes
git --git-dir="$(git rev-parse --git-path "modules/$name")" --work-tree=.promptkit status --short --ignored
git submodule deinit .promptkit
git rm .promptkit
```

**PowerShell 7** (Windows):

```powershell
$name = git config --file .gitmodules --list --name-only | ForEach-Object { if ($_ -match '^submodule\.(.*)\.path$') { $candidate = $Matches[1]; if ((git config --file .gitmodules --get "submodule.$candidate.path") -eq '.promptkit') { $candidate } } } | Select-Object -First 1
$gitDir = git rev-parse --git-path "modules/$name"
git "--git-dir=$gitDir" log --oneline --all --not --remotes
git "--git-dir=$gitDir" --work-tree=.promptkit status --short --ignored
git submodule deinit .promptkit
git rm .promptkit
```

Do not reach for `git -C .promptkit` here: once the kit is deinitialized its directory is empty, so git walks up and answers about the host repository instead. Then commit the `.gitmodules` change; deleting only the directory instead leaves a registered `160000` gitlink behind and the next `git submodule add` fails with `'.promptkit' already exists in the index`. The module repository under `.git/modules/` is optional cleanup, not part of removal: leave it alone if you are unsure — a leftover copy only makes a later re-add ask for `--force`, and `git submodule add --force` reuses it.

Then remove the `<!-- PROMPTKIT_START -->` … `<!-- PROMPTKIT_END -->` block from every host directive file the installer wrote to — leaving it behind points the agent at a `.promptkit/` that no longer exists. `bash .promptkit/init.sh --strip-directives` does this transactionally (add `--dry-run` to preview; PowerShell: `pwsh -File .promptkit/init.ps1 --strip-directives --dry-run`), preserving your own content and line endings and deleting a host file only when the block was all it held.

`PROMPTKIT.md` and `docs/STATE.md` are yours after install, not regenerated files: the installer preserves custom content in `PROMPTKIT.md` and only rewrites its `profile` / `tracking` / `projection` fields, and it creates `docs/STATE.md` only when absent, so delete either one only if you added nothing worth keeping. Also delete `docs/tasks/`, `docs/specs/`, `docs/adrs/`, `docs/tests/`, plus `.github/pull_request_template.md` and `.github/ISSUE_TEMPLATE/task.md` (GitHub tracking only) if the installer created them and you have added nothing of your own. Nothing keeps running afterwards: no daemon, no service, no scheduled task.

For a courier install, delete `.promptkit/` directly (after stripping directives as above). For a submodule install, complete the deinit and `git rm` steps above instead of deleting the folder.

---

## Task Ceremony Levels

PromptKit OS automatically adjusts ceremony to match task risk:

| Level | Scope & Examples | Expected Flow | Required Ceremony |
|:---|:---|:---|:---|
| **Level 0 — Direct** | Questions, explanations, README typos, syntax lookups | `understand → change → verify` | Direct execution; no task record |
| **Level 1 — Standard** | Ordinary bug fixes, localized component changes | `understand → plan → implement → test → review` | Natural workflow (`pk:debug`); inline planning |
| **Level 2 — Controlled** | Relational schemas, auth, additive/non-breaking contracts, risk | `task record → plan → implement → verify` | Task Record (`docs/tasks/`), spec (`pk:plan`) |
| **Level 3 — Release-Critical** | Releases, production deploys, tag generation, breaking/release-coupled contracts | `provenance → evaluation → QA → approval` | Candidate evaluation (`pk:ship`), human approval |

---

## Pro Tips

### 1. **You Don't Need to Memorize Commands**
Just describe what you're doing naturally:

```
You: This checkout endpoint is throwing 500 errors

AI: [PromptKit OS: Level 1 (Standard) — checkout 500 · pk:debug]
    Let's build a feedback loop first...
```

### 2. **Customize for Your Project**
Edit `PROMPTKIT.md` to add:
- Your specific test commands
- Monorepo workspace structure
- Non-negotiable coding standards
- Artifact output paths

### 3. **Session Continuity**
Working on something complex? Use `pk:checkpoint` before ending:
- Syncs progress to `docs/STATE.md`
- Generates handover prompt for fresh chat
- Locks architectural decisions

`pk:checkpoint` reports checkpoint targets hidden behind a repository author's ignore policy (Mode A) via `scripts/check-checkpoint-ignore.sh` (PowerShell twin `pwsh -NoProfile -File scripts/check-checkpoint-ignore.ps1`); see [`protocols/checkpoint-ignore-policy.md`](./protocols/checkpoint-ignore-policy.md). It never stages, commits, force-adds, or edits `.gitignore` to bypass the rule.

### 4. **Visual Brand Identity** (Optional)
Create `DESIGN.md` for UI projects (`cp .promptkit/templates/design-profile-template.md DESIGN.md` or ask your AI: `pk:design`):
- Color tokens & anti-slop rules
- Typography standards
- WCAG accessibility requirements
- Component design patterns

AI assistants are instructed to check these in `pk:design` and `pk:review`.

---

## What Makes PromptKit Different?

| Without PromptKit | With PromptKit |
|:---|:---|
| AI dumps 200 lines of code | AI guides you to write it yourself (`pk:tutor`) |
| Guess-and-patch debugging | Scientific hypothesis testing (`pk:debug`) |
| Code first, architecture never | Spec-driven with RFCs (`pk:plan`) |
| Context lost between sessions | Persistent state tracking (`pk:checkpoint`) |
| Inconsistent commit history | Atomic Conventional Commits (`pk:commit`) |
| Destructive schema changes | Zero-downtime migrations (Expand-Contract) |
| Shallow code reviews | Two-axis audits (`pk:review`) |

---

## Next Steps

### 1. **Try Your First Real Task**
Pick one:
- Planning: `pk:plan - [Describe your feature]`
- Debugging: `pk:debug - [Describe the bug]`
- Learning: `pk:tutor - [What do you want to understand?]`

### 2. **Explore More Workflows**
```
pk:route          # See all 26 workflow files and their named aliases
pk:data           # Database design & migrations
pk:auth           # Authentication & RBAC
pk:api            # API contracts & types
pk:test           # Testing strategy
pk:fix            # Surgical remediation of known findings
pk:ship           # Zero-downtime deployment
pk:spike          # Technical research
pk:profile        # Switch Lite/Balanced/Turbo at runtime
```

### 3. **Read the Philosophy**
- [README.md](./README.md) - Full system overview
- [protocols/](./protocols/) - Core operating rules
- [workflows/](./workflows/) - Detailed workflow guides

---

## Common Questions

**Q: Do I need to use every workflow?**  
A: No. Most developers use 4-5 regularly (`plan`, `debug`, `tutor`, `review`, `commit`).

**Q: Can I customize workflows?**  
A: Yes. Edit `PROMPTKIT.md` for project-specific rules. Workflows adapt automatically.

**Q: Does this work with my IDE's AI?**  
A: Yes. Compatible with Claude Code, Cursor, Cline / Roo Code, Trae, OpenCode, Windsurf, GitHub Copilot, Gemini CLI, and Aider.

**Q: Switching AI hosts later, or need a custom config file?**  
A: Re-run the installer with `--add-host=<name>` (e.g. `claude`) to inject the current profile into the new host without touching anything else, or `--target=<rel/path>` (e.g. `docs/AI.md`) for setups outside the known list. Switching hosts never re-asks intake and never overwrites existing files.

**Q: What if I don't want all the ceremony?**  
A: Simple questions get simple answers (zero overhead). Workflows only activate for substantive tasks.

**Q: Can my team use this?**  
A: Yes. `PROMPTKIT.md` and `docs/STATE.md` are git-tracked, so whole teams stay aligned.

---

## Help & Community

- **Issues**: [GitHub Issues](https://github.com/lowqualityloey/promptkit-os/issues)
- **Philosophy**: See [README.md](./README.md) for the full mental model
- **Stack Playbooks**: See [`docs/stacks/`](./docs/stacks/) for ecosystem invariants
- **Boundary Recipes**: See [`docs/recipes/`](./docs/recipes/) for contract patterns
- **Empirical Benchmarks**: See [`docs/BENCHMARK-METHODOLOGY.md`](./docs/BENCHMARK-METHODOLOGY.md) for CPAC metrics
- **License**: [MIT](./LICENSE)

---

**You're ready! Start with `pk:route` and let the system guide you.**
