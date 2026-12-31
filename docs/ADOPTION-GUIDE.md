# Incremental Adoption Guide for Existing Projects

How to adopt PromptKit OS gradually in legacy codebases, established teams, and production systems **without disrupting active development**.

---

## Philosophy: No Big Bang

PromptKit OS is designed for **gradual adoption**. You don't need to:
- Halt development to "set up PromptKit"
- Refactor existing code to meet new standards
- Force the entire team to switch overnight
- Generate documentation for every past decision

**Start small. Prove value. Expand organically.**

---

<a id="optional-goals-and-principles-adoption"></a>
## Optional Goals and Principles Adoption (v2.14)

Goals and engineering principles are optional, human-approved guidance. They add no required interview, workflow, command, artifact, or profile migration, and no agent may infer approval, promote a candidate, or edit `PROMPTKIT.md` on its own. Projects without goals or principles — including existing projects and legacy profiles — remain fully valid.

**Profile availability:** Lite advertises only its six utility triggers (`pk:route`, `pk:debug`, `pk:commit`, `pk:checkpoint`, `pk:sync`, `pk:profile`); do not assume all 26 shipped workflow files are advertised or triggered by Lite. Balanced is the default and provides the full guided workflow experience, including planning, research (`pk:spike`), review, and release workflows. Turbo remains experimental, keeps its Balanced base plus parallel subagent waves, and keeps its existing `--experimental` install selection and authorization requirements; it still requires human Level 3 approval for releases, tags, deployments, and rollback.

**Canonical provenance:** preserve each record's existing source type; do not convert one type into another or generalize optional anchors across record types.

- **Approved Goal** (`GOAL-*`): source is a confirmed `DECISION-*` (retaining that type) or a policy reference written exactly as `policy: <project-relative path>[#<anchor>]` — the anchor is optional for Goal policy references.
- **Approved Principle** (`PRINCIPLE-*`): source is a confirmed `DECISION-*` (retaining that type) or a policy reference written exactly as `policy: <project-relative path>#<anchor>` — the anchor is required for Principle policy references; do not generalize the Goal form's optional anchor to Principles.
- **Confirmed `DECISION-*` references retain their type** in both records and compact projections.

Rejected candidates stay out of active guidance. A rejected candidate is distinct from an open proposal (still awaiting a decision) and from a provisional assumption (an owned `ASSUMPTION-*` record with a validation action); none of them is an approved goal or active principle. Only explicit human approval creates an approved record, and only approved, active entries may appear in `PROMPTKIT.md` §8/§9 and guide planning, research, or review.

**Fresh and existing projects:** fresh installs include compact empty §8/§9 placeholders that need not be filled. Existing projects can adopt optional goals/principles without reinstalling, without a mandatory interview, and without unconditional profile migration. Legacy profiles without §8 and §9 remain valid and are preserved. Approval may be captured through existing workflows (the existing slot 2 answer during intake, or explicit subsequent human approval within an existing workflow), and canonical records stay in the existing Intake Record or an approved authoritative source. A policy reference must point to an existing project-relative document and follow the anchor rule for that record type; never copy or edit the source document. Only an explicitly authorized profile edit adds or updates the compact `PROMPTKIT.md` §8/§9 projection, and it preserves all user-owned content. No automatic approval, promotion, or profile mutation occurs.

**Illustrative ready-to-copy prompts** (these examples use placeholder IDs and are illustrative only; they create no approval or file change until you explicitly approve and authorize a specific write):

*Read-only inspection and proposal:*
```text
Read-only inspection only: inspect this existing project and its documentation for evidence of human-approved project goals and engineering principles. Do not edit any file, do not create or promote records, and do not treat workflow notes, agent observations, suggested preferences, assumptions, or rejected candidates as approved. Propose candidate entries separately, show each documented decision or policy source, and label any inferred preference or open proposal as unapproved. Stop and ask for my explicit approval or rejection.
```

*Explicit approval or rejection:*
```text
I approve GOAL-example-001 and PRINCIPLE-example-001. I reject PRINCIPLE-example-002 and GOAL-example-002. Treat the rejected candidates as rejected, not as open proposals or provisional assumptions. Do not record anything yet.
```

*Selective authorization to record approved entries:*
```text
Using the existing workflow and records, record only GOAL-example-001 and PRINCIPLE-example-001 with their approved source references. Do not record rejected candidates or unapproved proposals. Do not change PROMPTKIT.md unless I separately authorize a profile edit; if I authorize it, update only the compact §8/§9 projection and preserve every user-owned section and sentence.
```

*Subsequent use during planning, research, and review:*
```text
Apply the approved GOAL-example-001 and active PRINCIPLE-example-001 only when relevant to the material decision in this planning, research, or review task. Follow their existing source links, consult the owning record only when approved meaning or active status is unclear, keep challenges as recommendations only, and do not change goals, principles, or PROMPTKIT.md.
```

No automatic research, approval, promotion, or profile mutation happens when you copy these prompts. See [`protocols/discovery-intake.md` §G](../protocols/discovery-intake.md#g-artifacts-and-authority) for canonical record fields, approval, provenance, conflict, and supersession rules, [`workflows/plan.md`](../workflows/plan.md), [`workflows/research.md`](../workflows/research.md), and [`workflows/review.md`](../workflows/review.md) for conditional use, and [`templates/lite-profile.md`](../templates/lite-profile.md) for profile details.

---

## Adoption Stages 0–4 (Choose Your Starting Point)

These are organizational rollout stages, not task-ceremony Levels 0–3; the model recommendations below concern task-ceremony levels.

### OpenCode + OmO install-time setup

Install PromptKit OS using the OpenCode host target so its generated `.opencode/rules.md` is loaded by OpenCode. Install and configure OmO separately in OpenCode, then set its agent-to-model mapping in `omo.jsonc`. These are setup facts only; consult [`docs/HOST-CONFORMANCE.md`](HOST-CONFORMANCE.md) for measured runtime fidelity. OmO is a plugin on the OpenCode row, not a separate installer host.

### Model Floor Guidance Note

- **Task Ceremony Level 0 (Direct) & Task Ceremony Level 1 (Standard)**: Fast-tier / smaller models (e.g. Flash, Haiku, GPT-4o-mini, local models) are adequate for direct execution, exploratory debugging, and minimal `quick`-tier checkpoint projections without Task Record files.
- **Task Ceremony Level 2 (Controlled)**: Frontier reasoning models are recommended to maintain multi-step traceability and invariant tracking. The Lite Task Record and the 17-label Lite checkpoint are the default; the full 20-label record and checkpoint are an opt-in for strict evidence.
- **Task Ceremony Level 3 (Release-Critical)**: Frontier reasoning models are recommended to satisfy the mandatory full 20-label checkpoint gate and produce release evidence.
- *Note*: This is operational guidance, not an automated runtime restriction; PromptKit OS does not enforce runtime model gating.


## Install Doors: Submodule (Canonical) and npm Courier

The git submodule flow used in the stages below is canonical. The npm package `promptkit-os` is a **courier, not a dependency**: `npx promptkit-os@latest` fetches the release tarball matching its version into `.promptkit/` and runs the same `init.sh` / `init.ps1`, producing an identical tree (Node 18+ required; PowerShell 7 on Windows). Published couriers `v2.0.0+` pin a per-version SHA-256 digest before download and fail closed on mismatch (trust model: [`protocols/setup.md`](../protocols/setup.md)).

**Updating an existing install:**

- **Submodule install**: `git submodule update --remote --merge .promptkit`, rerun `./.promptkit/init.sh` (Windows: `.\.promptkit\init.ps1`), then run `pk:sync` in your next session so the agent hot-reloads the updated rules.
- **Courier-made `.promptkit/`**: run `npx promptkit-os@latest --update` to replace the courier copy in place (the replacement is atomic, so a file removed upstream cannot survive). The courier refuses `--update` on a git-submodule install, and a plain `npx promptkit-os@latest` refuses to overlay a non-empty `.promptkit/` and prints the update command that matches how the existing install was made.

### Vendoring Kit Validators When `.promptkit/` Is Gitignored

When `.promptkit/` is gitignored (common for courier or personal installs), CI runners do not receive `.promptkit/scripts/*`. Because `pk:sync` is read-only by default (`workflows/sync.md`) and `npx promptkit-os@latest --update` only replaces `.promptkit/`, any tracked script copied into your repo will stay frozen across upgrades until you refresh and commit it manually.

- **Scope carefully and verify dependencies:** Copy only self-contained, read-only validators needed by CI (for example `scripts/validate-release-manifest.sh` or `.ps1`). Before vendoring any script, verify that it does not rely on sibling scripts, schemas, templates, configuration files, or `.promptkit/`-relative paths; avoid vendoring `.promptkit/` wholesale or making unrecorded local edits that future refreshes will overwrite.
- **Keep updating distinct from verifying:**

| Operation | Authoritative source | Semantics |
| :--- | :--- | :--- |
| **Intentional upgrade** | `npx promptkit-os@latest --update` (or submodule update) | Moves `.promptkit/` to the target release |
| **Local drift check** | Installed `.promptkit/scripts/<name>` on disk | Compares raw bytes locally where `.promptkit/` is present |
| **Independent CI check** | Pinned PromptKit release version + independently trusted SHA-256 digest | **Never use `@latest`**; fail closed if the archive is unavailable, its digest mismatches, or vendored bytes differ |
| **Manual refresh** | Reviewed copy from the upgraded `.promptkit/` version | Re-copy, inspect `git diff`, verify byte-for-byte + tests, and commit |

- **Preserve raw-byte comparison and pin line endings:** Because `cmp -s` and `Get-FileHash` compare raw bytes, Git LF/CRLF conversion across Windows and Unix checkouts can trigger false drift failures. Keep byte-identical comparison semantics (do not normalize CRLF/LF inside the check), ensure your reference copy uses the expected release archive LF bytes, and pin vendored copies — both Bash and PowerShell — in your **downstream** repository's `.gitattributes`:

```gitattributes
/scripts/validate-release-manifest.sh text eol=lf
/scripts/validate-release-manifest.ps1 text eol=lf
```

- **Detect drift and fail closed on mismatch:** Run byte or SHA-256 checks in local tests, pre-push hooks, or pinned CI verification (failing the build with the explicit one-line refresh command when drifted; also update any pinned CI release/digest when upgrading). For independent CI verification when `.promptkit/` is absent, download the pinned release archive into a temporary directory, verify its SHA-256 against the independently trusted digest before extraction, then use the extracted validator as the reference path in the examples below (fail the build if any step fails):

```bash
# Bash (fails build on drift or missing files and prints the one-line refresh command)
cmp -s .promptkit/scripts/validate-release-manifest.sh scripts/validate-release-manifest.sh || {
  echo "DRIFT: scripts/validate-release-manifest.sh differs from (or is missing against) .promptkit; refresh with:"
  echo "  cp .promptkit/scripts/validate-release-manifest.sh scripts/validate-release-manifest.sh"
  exit 1
}
```

```powershell
# PowerShell 7 (Windows; -LiteralPath + -ErrorAction Stop prevent fail-open on missing files)
$kitHash = (Get-FileHash -LiteralPath '.promptkit\scripts\validate-release-manifest.ps1' -Algorithm SHA256 -ErrorAction Stop).Hash
$repoHash = (Get-FileHash -LiteralPath 'scripts\validate-release-manifest.ps1' -Algorithm SHA256 -ErrorAction Stop).Hash
if ($kitHash -ne $repoHash) {
  Write-Error "DRIFT: scripts/validate-release-manifest.ps1 differs from .promptkit; run: Copy-Item -LiteralPath '.promptkit\scripts\validate-release-manifest.ps1' -Destination 'scripts\validate-release-manifest.ps1' -ErrorAction Stop"
  exit 1
}
```

- **Refresh, review, and commit after every upgrade:** After updating `.promptkit/`, copy the updated validator, inspect the diff against the upgraded version (check `.promptkit/engine.json` for courier installs or the submodule commit), verify tests pass, and commit:

```bash
cp .promptkit/scripts/validate-release-manifest.sh scripts/validate-release-manifest.sh && git diff -- scripts/validate-release-manifest.sh
```

```powershell
Copy-Item -LiteralPath '.promptkit\scripts\validate-release-manifest.ps1' -Destination 'scripts\validate-release-manifest.ps1' -ErrorAction Stop; git diff -- scripts/validate-release-manifest.ps1
```

### Adoption Stage 0: Zero Installation (Try Before You Buy)
**Time**: 5 minutes  
**Commitment**: None  
**Goal**: Experience PromptKit workflows without touching your codebase

**Steps**:
1. In your AI assistant, paste this directive:
   ```
   I want to try PromptKit OS workflows. When I ask for help:
   - Debugging → use hypothesis-driven scientific debugging (pk:debug principles)
   - Code review → use two-axis review (spec fidelity + technical standards)
   - Learning → use 3-tier Socratic hints (no code dumps)
   - Planning → require failure analysis before implementation
   ```

2. Try a workflow naturally:
   ```
   You: This login endpoint is randomly failing
   AI: [Applies pk:debug methodology]
       Let's build a tight feedback loop first...
   ```

**Value Delivered**: Structured workflows without configuration  
**Next Step**: If helpful, move to Adoption Stage 1

---

### Adoption Stage 1: Personal Usage (One Developer)
**Time**: 10 minutes  
**Commitment**: Optional `.promptkit/` submodule (can be personal, not tracked)  
**Goal**: Use PromptKit for your own work without affecting team

**Steps**:
1. Add PromptKit to your local repo (don't commit yet):
   ```bash
   git clone https://github.com/lowqualityloey/promptkit-os .promptkit
   echo ".promptkit/" >> .git/info/exclude  # Personal gitignore
   ```

2. Configure your AI assistant. Commit the universal `AGENTS.md` as the **tracked default** so a fresh clone receives working rules; per-host files are optional local overrides and may stay untracked:
   - **Claude Code**: `CLAUDE.md` (optional override)
   - **Cursor**: `.cursorrules` or `.cursor/rules/promptkit.mdc` (optional override)
   - **Or**: keep per-host files untracked and rely on the committed `AGENTS.md`

3. Use workflows in your local branches:
   ```bash
   # Your workflow (hidden from team)
   pk:debug - Fix this race condition
   pk:review - Review my changes before pushing
   pk:commit - Help stage these changes atomically
   ```

**Value Delivered**:
- Better debugging (scientific method)
- Cleaner commits (atomic, conventional)
- Self-code reviews before teammates see code

**When to Advance**: After 1-2 weeks, if you find it valuable, propose Adoption Stage 2 to your team

---

### Adoption Stage 2: Team-Shared Standards (Whole Team)
**Time**: 30 minutes  
**Commitment**: Commit `.promptkit/` and `PROMPTKIT.md`  
**Goal**: Align team on standards without disrupting existing workflows

**Steps**:
1. Add PromptKit as a tracked submodule and initialize:
   ```bash
   # Initialize with Balanced (default) or Lite (minimal utility-workflow onboarding footprint):
   git submodule add https://github.com/lowqualityloey/promptkit-os .promptkit && ./.promptkit/init.sh --balanced
   # On Windows PowerShell:
   # git submodule add https://github.com/lowqualityloey/promptkit-os .promptkit; .\.promptkit\init.ps1 --balanced

    git add .promptkit/ PROMPTKIT.md
    # Also stage whichever agent config file init created or updated (AGENTS.md is always the
    # universal fallback; host-specific files are probed or passed with --host / --add-host / --target):
    # AGENTS.md (fallback), CLAUDE.md, .cursorrules,
    # .cursor/rules/promptkit.mdc, .windsurfrules, .clinerules,
    # .traerules, .opencode/rules.md, .github/copilot-instructions.md, or CONVENTIONS.md (Aider)
   git commit -m "chore: add promptkit-os for engineering standards"
   ```

2. Customize `PROMPTKIT.md` for your project:
   - Document **existing** test commands (don't change them)
   - Document **current** tech stack (don't migrate yet)
   - Add non-negotiables you're **already enforcing**

3. **Critically**: Frame as **documentation**, not process change:
   ```markdown
   # In your PR introducing PromptKit:
   
   This PR adds PromptKit OS to document our existing practices:
   - Test commands: `npm test`, `npm run test:e2e`
   - Stack: Next.js 14, PostgreSQL, Drizzle ORM
   - Standards: TypeScript strict mode, HttpOnly cookies, RLS
   
   No workflow changes required. This helps AI assistants understand
   our project conventions automatically.
   ```

**Value Delivered**:
- AI assistants auto-detect your stack
- New team members onboard faster
- Consistent code review standards

**Adoption Strategy**:
- **Opt-in**: Team members can use workflows (pk:debug, pk:review) but aren't required to
- **Passive benefit**: Even non-users benefit from improved AI context

**When to Advance**: After 1 month, if team wants deeper integration, move to Adoption Stage 3

---

### Adoption Stage 3: Living Documentation (docs/ artifacts)
**Time**: 1 hour initial + ongoing  
**Commitment**: Track planning artifacts in `docs/`  
**Goal**: Replace scattered Notion/Confluence docs with git-tracked specs

**Steps**:
1. Start tracking **new** decisions only (don't backfill):
   ```bash
   # Next feature planned?
   pk:plan - Design user notification system
   # Output: docs/specs/2024-12-15-notification-system.md
   
   # Made an architecture choice?
   pk:retro - Document why we chose Redis over in-memory cache
   # Output: docs/adrs/0001-redis-cache.md
   ```

2. Use workflows for **new work**:
   - New features: `pk:plan` → spec in `docs/specs/`
   - Bug fixes: `pk:debug` → optional RCA in `docs/rca/`
   - Code reviews: `pk:review` on all new PRs
   - Performance work: `pk:perf` → audit in `docs/perf/`

3. **Do NOT**:
   - ❌ Backfill documentation for old features
   - ❌ Force workflow usage on existing work-in-progress
   - ❌ Require all PR reviews to use pk:review format

**Value Delivered**:
- Searchable decision history (`git log docs/adrs/`)
- Onboarding docs that stay up-to-date
- Audit trail for compliance (SOC2, ISO)

**When to Advance**: After 2-3 months, if team wants full process integration, move to Adoption Stage 4

---

### Adoption Stage 4: Full Process Integration (STATE.md + Milestones)
**Time**: 2 hours initial + weekly updates  
**Commitment**: Active `docs/STATE.md` tracking  
**Goal**: PromptKit OS becomes your team's operating system

**Steps**:
1. Initialize `docs/STATE.md`:
   ```bash
   pk:onboard - Scan this codebase and generate STATE.md
   # Reviews git history, tech stack, active branches
   # Generates initial STATE.md with current position
   ```

2. Break upcoming work into milestones:
   ```bash
   pk:tasks - Break "Q1 2024 Roadmap" into milestones and tasks
   # Output: docs/tasks/2024-q1-roadmap.md
   # Optionally sync to GitHub Projects or Jira
   ```

3. Update STATE.md at key checkpoints:
   - **Weekly**: Update task progress, blockers, metrics
   - **End of Sprint**: Run `pk:checkpoint` to compress session
   - **Milestone Complete**: Run `pk:retro` to capture learnings

4. Use handover prompts for collaboration:
   ```bash
   # Developer A ending work:
   pk:checkpoint - Generate handover for team
   
   # Developer B resuming:
   # [Pastes handover prompt into fresh AI chat]
   # AI: "I see you're working on the notification system..."
   ```

**Value Delivered**:
- Zero-loss context across sessions and people
- Persistent project memory (survives AI context resets)
- Metrics-driven retrospectives

---

### If Your Project Predates Intake: the `legacy-partial` Guarantee

The project-profile template now carries two machine-readable lines, written by `pk:onboard` (`workflows/onboard.md` (anchor: `Write the machine-readable`)):

- `size: small|medium|large` — the bounded-interview class
- `intake-status: unanswered|partial|complete|legacy-partial`

**Guarantee for existing installs:** if those fields are absent or unrecognized, they resolve to `legacy-partial` — and `legacy-partial` is **never re-interviewed**. `pk:plan` Step 0 treats your codebase and its docs as the intake record and files gaps as Assumption Records instead (`workflows/plan.md:124`). Adopting a newer PromptKit OS therefore cannot ambush your team with a discovery interview.

---

## Solo vs. Team: GitHub Rulesets & Defense-in-Depth

PromptKit's commit and PR workflows assume a pull request exists, but they do not assume a reviewer does. Configure GitHub branch protection to match the size of the team actually reviewing, or the workflow deadlocks on the first solo commit.

| Control | Solo maintainer | Team (2+) |
| :--- | :--- | :--- |
| `required_approving_review_count` | **0** — GitHub forbids approving your own PR, so `1` blocks every solo PR forever | **≥ 1**, from someone other than the author |
| `dismiss_stale_reviews` | n/a at 0 approvals | `true` — a new push invalidates the old approval |
| `require_code_owner_reviews` | `false` | `true` for `templates/`, `scripts/`, `.github/` via `CODEOWNERS` |
| `required_status_checks` | The CI jobs you actually run (`linux-code-a`, `windows-code-d`, plus any repo-specific gate) | Same, plus any integration suite the team owns |
| `required_conversation_resolution` | Optional — useful even solo as a self-review checklist | `true` |
| `allow_force_pushes` | `false` | `false` |
| `allow_deletions` | `false` | `false` |
| `required_linear_history` | `true` — keeps `pk:commit` atomic history bisectable | `true` |
| Release protection | Environment with required reviewers for tag/publish workflows | Environment with required reviewers **and** a second approver for production |

**Why solo keeps zero required approvals.** GitHub rejects an approval from the pull request author, so a solo maintainer who sets `required_approving_review_count: 1` can never merge without an admin bypass. Once bypass becomes routine, the ruleset stops meaning anything and every other control inherits the habit. The honest solo configuration is zero required approvals, a required passing CI check, no force pushes, and linear history: the merge button is gated by evidence the machine can verify, and the review conversation is recorded on the PR instead of being simulated by a checkbox.

**Teams raise the floor.** With two or more maintainers, require at least one non-author approval, dismiss stale approvals on new pushes, require conversation resolution, and route protected paths through `CODEOWNERS`. Keep required checks identical to the solo set so a review never substitutes for a failing build.

**Defense-in-depth is not a ruleset setting.** Branch protection governs what reaches the main branch; it does not govern what an AI host does on a developer's machine. Pair the ruleset with:

- **Host-level tool restrictions** — allowlist shell commands and deny write access outside the workspace where the host supports it (see [`docs/HOST-CONFORMANCE.md`](./HOST-CONFORMANCE.md) for which hosts actually enforce anything).
- **Least-privilege tokens** — default `GITHUB_TOKEN` to `contents: read`, and grant `pull-requests: write` or `contents: write` only to the workflow step that needs it.
- **Attribution policy** — `ai-attribution: off` plus the read-only detector and opt-in `commit-msg` hook from `pk:commit`; a ruleset cannot inspect commit trailers for you.
- **Audit trail** — retain capture bundles and scoring output per release; a green ruleset badge is not evidence that a host behaved correctly.

These are recommendations for adopting PromptKit OS in **your** repository. PromptKit OS does not modify its own ruleset as part of adoption, and nothing in this guide runs `gh api` against `lowqualityloey/promptkit-os`.

---
## Migration Strategies for Common Scenarios

### Scenario 1: You Already Have Linter/Formatter Standards
**Problem**: PromptKit's code quality gate might conflict with ESLint/Prettier

**Solution**: Customize `<kit>/protocols/code-quality-gate.md` in your own kit checkout or fork
1. Edit the protocol copy you maintain (with `<kit>` = your kit directory — `.promptkit/` or `promptkit/`) to reference **your** linter commands; do not edit a managed kit in place if updates overwrite it
2. Keep PromptKit's high-level principles (type safety, security, accessibility)

**Or**: Just document in `PROMPTKIT.md` and ignore the protocol:
```markdown
## Active Commands
- Linter: `npm run lint` (ESLint + Prettier)
- See .eslintrc.json for our existing standards
```

---

### Scenario 2: You Already Use Conventional Commits
**Problem**: Team already follows Conventional Commits, don't need pk:commit

**Solution**: Keep using your existing process
- PromptKit's `pk:commit` is **optional**
- Document in `PROMPTKIT.md` that team already follows Conventional Commits
- Use `pk:commit` only for secret scanning and atomic staging guidance

---

### Scenario 3: You Have Existing ADR/RFC Processes
**Problem**: Team already writes ADRs in a different format or location

**Solution**: Adapt PromptKit templates to your format
1. Keep your existing ADR location (e.g., `docs/architecture/decisions/`)
2. Update `PROMPTKIT.md`:
   ```markdown
   ## Project Artifact Output Paths
   - ADRs: docs/architecture/decisions/ (existing format)
   - Specs: docs/rfcs/ (existing RFC template)
   ```
3. Tell AI assistant:
   ```
   pk:retro - Generate ADR using our existing template in docs/architecture/decisions/
   ```

**Key Insight**: PromptKit is a **workflow system**, not a file format mandate

---

### Scenario 4: Working with Microservices / Multiple Repos
**Problem**: PromptKit is per-repo, but you work across 10+ services

**Solution**: Install in each repo, share common rules
1. Create a shared config repo:
   ```
   company-eng-standards/
   ├── promptkit-shared/
   │   ├── PROMPTKIT-template.md
   │   ├── code-quality-gate.md
   │   └── README.md
   ```

2. In each service repo:
   ```bash
   git submodule add https://github.com/lowqualityloey/promptkit-os .promptkit
   cp ../company-eng-standards/promptkit-shared/PROMPTKIT-template.md ./PROMPTKIT.md
   # Customize per-service
   ```

3. Use `pk:onboard` in each repo:
   ```bash
   pk:onboard - Understand this service's architecture
   # AI learns service-specific context while respecting company standards
   ```

---

### Scenario 5: CI/CD Already Enforces Quality Gates
**Problem**: GitHub Actions already runs tests, linters, security scans

**Solution**: PromptKit complements CI/CD (doesn't replace it)
- **CI/CD**: Automated enforcement (blocks merge on failure)
- **PromptKit**: Pre-commit guidance (catches issues before CI/CD)

**Workflow**:
1. Developer uses `pk:review` locally before pushing
2. Developer fixes issues found by AI assistant
3. Developer pushes to GitHub
4. CI/CD runs as final validation

**Value**: Reduce CI/CD feedback cycles (find issues in seconds, not minutes)

---

### Scenario 6: Supercharging with Model Context Protocol (MCP) Servers
**Problem**: You want your AI assistants (OpenCode, Antigravity, Claude Code, Cursor) to interact directly with GitHub or databases without manual copy-pasting or CLI fragility.

**Solution**: Configure native MCP servers in your assistant environment and document them in `PROMPTKIT.md`. PromptKit OS will automatically prioritize native MCP tool execution:
- **GitHub MCP (`github-mcp-server`)**: PR creation, issue triage, review comments, commit history inspection.
- **Postgres MCP (`@modelcontextprotocol/server-postgres`)**: Live schema introspection, read-only query analysis for `pk:data` and `pk:perf`.

**Precedence Hierarchy**:
$$\text{Native MCP Tools} \rightarrow \text{Native IDE Tools} \rightarrow \text{Terminal CLI Commands} \rightarrow \text{Manual Human Prompt}$$

If an MCP server is missing or disconnected, PromptKit OS gracefully and silently falls back to standard terminal CLI tools (`gh`, `psql`, `git`).

---

### Scenario 7: Supercharging `pk:review` with LSP/CLI Diagnostics
**Problem**: Review findings quote prose like "the auth check is missing in the service layer" instead of verifiable `file:line:col` locations, so authors waste turns re-locating the issue.

**Solution**: Opt in via `PROMPTKIT.md` Section 5a (`LSP Enabled: true`). `pk:review` then runs a read-only diagnostics pull (Pre-Flight step 2a) before Axis 2 and injects a `Diagnostics Evidence` table into `docs/reviews/<slug>.md`:

```markdown
| Location | Severity | Source | Message |
|----------|----------|--------|---------|
| `src/foo.ts:42:5` | 🚨 [BLOCKING] | tsc-cli | `Type 'string' is not assignable to type 'number'.` |
```

**Bridge Priority** (Progressive Enhancement — same 4-tier rule as MCP):
$$\text{lsp-mcp (future)} \rightarrow \text{Native IDE tools} \rightarrow \text{CLI JSON } (tsc, biome, eslint) \rightarrow \text{Manual}$$

- **Filtering**: only diagnostics inside the fixed-point diff are cited; `error → 🚨 [BLOCKING]`, `warning → ⚠️ [IMPORTANT]`.
- **Fallback**: no typecheck command configured, or tool missing? The section records `not measured` and the review proceeds via the standards audit — zero block, zero errors. Lite profile skips this with no token cost.
- **Provenance**: verify citations mechanically with `bash scripts/validate-lsp-evidence.sh --root . --diff-file <fixed-point.diff>` (exit `1` only on hallucinated/out-of-diff locations; absence passes). A PowerShell parity port runs via `scripts/tests/run-lsp-evidence-fixtures.ps1`.

---

### Scenario 8: Keep Narrative Files Off the Public Branch

**Problem**: `handoff.md`, `memory.md`, and session notes narrate work — absolute local paths, machine names, and unreleased roadmaps. `.gitignore` protects only *untracked* files, so a tracked narrative file publishes everything it contains the moment it is pushed. A tracked `memory.md` leaking an absolute path, or a `handoff.md` narrating an unreleased plan, is invisible to a secrets-only scan.

**Solution**: Treat narrative files as local-only unless their content is deliberately public, and let the staged scan catch what slips through. `pk:commit` runs `scripts/scan-staged-secrets.sh` (+ `.ps1` twin), which also flags tracked narrative surface on the **staged index only** (added lines), printing `file:line` and a remediation and exiting `3`. That tier is separate from credential findings (`1`) and scan failures (`2`).

- **Keep it local**: add `handoff.md`, `memory.md`, and session notes to `.gitignore`, or keep them in a local-only directory. `docs/STATE.md` is intentionally tracked — keep its content project state, not session narration.
- **Relativize paths**: replace an absolute workstation path with a `$HOME`-relative form or a `<placeholder>` before staging.
- **Externalized rules**: detectors live in `scripts/narrative-surface-rules.txt` (`RULE|regex|severity`) and the allowlist in `scripts/narrative-surface-paths.txt` (`glob|kind`). Rows are validated strictly — a missing, unreadable, or malformed row fails the scan closed (`2`) rather than passing silently, so a typo cannot narrow coverage. The `severity` field is reported for triage; every narrative finding shares the single `3` tier.
- **Project override**: supply your own hostname and roadmap patterns with `PROMPTKIT_NARRATIVE_RULES_EXTRA=/path/to/extra-rules.txt` and narrow the allowlist with `PROMPTKIT_NARRATIVE_PATHS_EXTRA=/path/to/extra-paths.txt` (both fail closed if unreadable) instead of editing the shipped files.
- **Credential coverage is shape-based, not proof**: the same added-lines scan also flags credential-shaped strings — AWS keys, GitHub tokens (`ghp_`, `gho_`, `ghu_`, `ghs_`, `ghr_`, `github_pat_`), Stripe keys (`sk_live_`, `sk_test_`, `rk_live_`), OpenAI (`sk-proj-` and classic `sk-`), Anthropic (`sk-ant-`), npm (`npm_`), Slack tokens, Google API keys, JWTs, private-key markers, and `password`/high-entropy assignments. Each detector is a conservative prefix-plus-minimum-length shape with no entropy scoring, external lookup, or secret upload, so a match is a candidate to inspect, never proof the repository is secret-free, and short or malformed look-alikes stay deliberately silent.
- **Boundary is staged additions only**: only added lines in the staged index are scanned. Unstaged working-tree edits are invisible and a deleted credential line is not an addition, so a secret already committed, or one present only in the working tree, is not reported here.
- **No history rewrite**: the scan sees only staged additions. Already-published paths are the owner's decision — surface them as guidance, do not rewrite history here.

---

### Scenario 9: Never Derive a Base from a Synthetic Workspace Commit

**Problem**: Some agent workspaces check out a *synthetic* commit rather than a branch tip — a tool-owned snapshot that no branch carries. Deriving a review fixed point, a PR base, a changelog range, or a drift-audit upstream comparison from that commit silently compares against the wrong thing; the usual symptom is an unexpectedly empty diff.

**Solution**: Run the read-only preflight before any base-deriving step, and refuse when it finds positive evidence:

```bash
bash scripts/check-synthetic-base.sh          # or scripts/check-synthetic-base.ps1
```

- **Evidence-based, never fail-closed on a healthy repo**: the preflight refuses (`exit 1`) only when the inspected commit is positively tool-owned — it is the **tip of** a tool-namespace ref (e.g. `refs/gitbutler/*`, `refs/orca/*`, `refs/codex/*`, `refs/cline/*`) and carried by no branch, **or** it is the **tip of** a tool-owned workspace branch (e.g. GitButler's `refs/heads/gitbutler/workspace`, or its fetched `refs/remotes/<remote>/gitbutler/workspace`; the name is matched only at a path-component boundary, so the ordinary `gitbutler/target` and `gitbutler/workspace-backup` names are deliberately not matched). An earlier commit that merely sits behind such a tip, and any commit with an ordinary carrying branch, are ordinary and are not refused. A detached real commit, an unpushed branch, and an ordinary branch tip all report `UNKNOWN` or `OK` and proceed; "unpushed" alone is never a fault. The changelog gate inspects both range endpoints, and any preflight that cannot measure — or is missing — fails the caller closed rather than passing silently.
- **Recovery on refusal**: return to the carrying branch or rebase onto a real branch tip. The preflight never stages, commits, fetches, rebases, or writes tool-managed state.
- **Externalized namespaces**: the recognized tool namespaces live in `scripts/synthetic-base-signals.txt` — `ref-namespace|<prefix>` (the inspected commit is the tip of that ref) and `branch-namespace|<prefix>` (the inspected commit is the tip of that workspace branch — local or fetched remote-tracking, matched at a path-component boundary — and no ordinary branch carries it); a malformed row fails the preflight closed (`2`). Extend the ref set with `PROMPTKIT_SYNTHETIC_REFS_EXTRA` or either set with a custom `--signals-file`.
- **Where it runs**: the guard is wired into the changelog range gate and the milestone-halt seed-ancestry check, and `pk:sync`, `pk:review`, and `pk:pr` instruct it before deriving their base. It never gates committing or staging.

See [`docs/MAXIMS.md`](./MAXIMS.md).

---

### Scenario 10: Control AI Attribution in Commits, PRs, and Issues

**Problem**: unsolicited AI co-author trailers and promotional footers ("Generated with …") appear in commits, PRs, and issues, and their presence depends on the harness and version rather than on the model.

**Solution**: declare `ai-attribution: off` in `PROMPTKIT.md`. A missing line means `host-default`, so nothing is newly blocked.

- **Read-only detector**: `bash scripts/check-ai-attribution.sh --message-file <draft>` (commit) or `--body-file <pr-body.md>` (PR/issue). Exit `1` names the matched prohibited rule and remediation; `2` fails closed on a malformed rules file or unreadable payload. The `.ps1` twin is equivalent.
- **Preserves humans**: human co-authors, authorship identity, required notices, and ordinary discussion of AI tools do not match; only unsolicited AI trailers and generated-by footers do.
- **Externalized rules**: `scripts/ai-attribution-patterns.txt` (`RULE|regex|tier`); extend per project with `PROMPTKIT_AI_ATTRIBUTION_RULES_EXTRA=/path/to/extra-rules.txt`.
- **Opt-in enforcement**: install the reversible `commit-msg` hook with `bash scripts/install-attribution-hook.sh` (or `.ps1`), and remove it with `--remove`. Existing hook content is preserved and still runs (chained); `pk:commit` and `pk:pr` run the same check on the prepared payload.
- **Honest limits**: a repository instruction cannot override higher-priority harness rules or control publication paths PromptKit does not manage; those are surfaced as limitations, never as guaranteed protection. No history is rewritten.

---

## Handling Resistance & Common Objections

### "This Looks Like Bureaucracy"
**Response**: Start at Adoption Stage 1 (personal usage). Show value through results, not mandates.

**Evidence**:
- "My bug fixes are 40% faster now with pk:debug"
- "Code reviews catch security issues I used to miss"
- "Onboarding new devs takes 2 days instead of 2 weeks"

### "We Don't Have Time to Learn This"
**Response**: You already use AI assistants. PromptKit just makes them better.

**Quick Win**: Run one workflow today
```bash
# Next time you're debugging:
pk:debug - [Describe the bug]
# AI applies scientific method automatically
```

### "Our Process Is Already Working"
**Response**: PromptKit documents your existing process (Adoption Stage 2) before changing anything.

**Safe First Step**:
1. Create `PROMPTKIT.md` documenting current state
2. Use for 2 weeks
3. Decide if you want Adoption Stage 3

### "This Won't Scale to Our Team Size"
**Response**: PromptKit is used by solo devs and 50-person teams.

**Scaling Strategy**:
- **Solo/Small (1-5)**: Adoption Stages 1–3, informal adoption
- **Medium (5-20)**: Adoption Stages 2–4, opt-in workflows
- **Large (20+)**: Adoption Stage 2 (standards), Adoption Stage 3 (docs), optional Adoption Stage 4 per-team

---

## Success Metrics to Track

### Adoption Stage 1 (Personal)
- Bugs fixed per day (before/after pk:debug)
- Time to isolate root cause (average)
- Commits reverted due to issues (count)

### Adoption Stage 2 (Team Standards)
- New developer onboarding time (days)
- Code review cycle time (submission → approval)
- Production incidents per month (trending)

### Adoption Stage 3 (Living Docs)
- Architecture decisions documented (count)
- Time spent searching for "why did we choose X?" (minutes)
- Spec-to-implementation alignment (% of features with specs)

### Adoption Stage 4 (Full Integration)
- Context handover success rate (smooth vs. restart-from-scratch)
- Sprint predictability (planned vs. completed tasks)
- Technical debt reduction (tracked via STATE.md)

### Worked example — An export request with uncertain demand

> This worked example is illustrative only; it does not seed an approved goal or preference into any project. All IDs, dates, paths, and outcomes in this example are illustrative, not customer data or measured evidence.

1. **Approved goal and observable success signal.** A customer asks for scheduled CSV exports. Suppose this project's maintainer has approved a project goal to reduce recurring manual reporting effort. Its canonical Goal Record keeps `Scope: project`, `Observable Success Signal: less time spent on recurring manual reports`, `Baseline: unknown`, `Target / Direction: unknown`, `Measurement / Evidence: unknown`, and `Source: policy: <project-relative path>[#<anchor>]` (illustrative example: `policy: docs/ROADMAP.md#reporting-goals`; the anchor is optional for Goal policy references, and a confirmed `DECISION-*` source would retain its type). The optional `PROMPTKIT.md` §8 projection carries only the Goal ID, scope, stable source reference, and that concise observable signal; it does not duplicate the canonical source content or unknown fields.
2. **Approved engineering principle.** Suppose the maintainer also approved an engineering decision principle through an existing planning record to extend existing features before adding automation. Its owning Principle Record keeps the full statement, scope, rationale, conflict handling, approval evidence, and `Source: policy: <project-relative path>#<anchor>` (illustrative example: `policy: docs/ENGINEERING-PRINCIPLES.md#extend-before-automate`; the anchor is required for Principle policy references, and a confirmed `DECISION-*` source would retain its type); the planning record holds explicit approval evidence and points to that policy. The optional `PROMPTKIT.md` §9 projection carries only its Principle ID, scope, source, and a concise statement, not the rationale or conflict handling. Planning consults the owning record when it needs that detail or approved meaning or status is unclear, never infers approved meaning from the ID alone, and records any conflict or justified deviation in the existing Planning Record or Assumption Record; the principle never authorizes work or overrides constraints, and read-only planning does not edit `PROMPTKIT.md`.
3. **Existing manual export baseline.** The manual export already works and is the existing solution (Candidate A); no scheduled automation exists. The supplied request shows interest, but gives no recurrence or effort evidence, so the goal's baseline, target, and measurement remain `unknown`.
4. **Viable alternatives.** In [planning](../workflows/plan.md#step-1-define-problem-statement-metrics--explicit-non-goals), compare the baseline with 2–4 realistic options, for example: A, retain the manual export; B, add a scheduled CSV export job with delivery; and C, add an on-demand export API or shared report. A technical spike evaluates only a supported use-case constraint, not customer demand.
5. **Authorized empirical investigation.** If a supported use case later depends on generating large exports within a time limit, [run a technical spike](../workflows/research.md#workflow-steps) only after the applicable explicit human authorization; starting `pk:spike` grants no authority, and missing approval leaves the spike Blocked or Deferred, never Completed. Already-permitted local read-only work and ordinary permitted local verification remain permitted within their existing limits; network access, external services, installs, credentials, spending, environment changes, destructive actions, remote operations, and experiments need the applicable explicit approval. No external research or experiment runs automatically.
6. **Evidence source, method, and limitations.** The authorized spike tests only that limit in a minimal sandbox: it records the evidence source, method, revision/environment, observed or unmeasured/contradictory status, and limitations (for example synthetic data, a single environment, and no customer-demand evidence). It never presents an assumed, estimated, historical, unexecuted, or illustrative result as verified. If evidence is missing, stale, inaccessible, insufficient, or contradictory, record the decision, uncertainty, impact, and next action: defer, run an authorized spike, or proceed only with an explicitly accepted assumption (named decision maker, impact-if-wrong, validation action; agent-assigned ownership is not acceptance; a record is not approval, evidence, or authorization).
7. **Trade-offs and recommendation.** Compare maintenance, delivery-failure handling, security, and cost of A/B/C against the approved goal's observable signal and the active principle. Record evidence-based trade-offs and a recommendation in existing records. If the spike's technical-feasibility result is positive but demand evidence is insufficient, retain the manual export and recommend deferring scheduled delivery until the owner confirms a recurring need; if a spike result challenges the approved principle, record it as a reconsideration recommendation with supporting evidence in the existing spike; do not rewrite, retire, or promote the principle.
8. **Insufficient demand or evidence.** Technical feasibility is distinct from demonstrated customer demand. The supplied request establishes interest, not recurring need or effort cost; demand evidence is insufficient, so the recommended disposition is no automation decision now (defer), with the open demand assumption recorded in the existing planning record. No implementation is authorized.
9. **Retaining the existing solution.** Retaining the existing manual export is a valid decision when demand is unproven or evidence is inconclusive. Record the recommendation to keep the current solution; the spike may validly conclude Retain Baseline or No Decision, and a recommendation is not approval, evidence, or authorization.
10. **Explicit human implementation authorization.** If the owner later confirms a recurring need, implementation still requires an explicit human implementation authorization recorded through the existing approval process. A planning recommendation, spike result, or approval of a goal or principle never authorizes implementation by itself. If an in-progress plan assumes weekly delivery and the owner confirms monthly delivery, update the existing assumption and identify the affected acceptance criteria; pause work that depends on the old cadence and use the existing scope-change and approval process before resuming.
11. **Functional acceptance verification.** After explicit authorization and implementation, run the approved functional acceptance checks (for example export contents, schedule trigger, and delivery) and record executed evidence at the reviewed revision. Implementation acceptance is distinct from goal achievement: a passing functional check proves the feature works as accepted, not that recurring manual reporting effort decreased.
12. **Pending outcome observations.** If functional acceptance criteria are met and the expected reduction in manual work is still pending because field measurement is outside the approved acceptance criteria, record the pending external outcome observation in the existing evidence and link it when closing the task; it may remain pending after implementation completion only when it is outside those approved criteria. If outcome measurement is explicitly required by approved acceptance criteria, do not silently waive it: completion remains pending until the measurement is recorded. Never present a pending observation as a verified outcome.
13. **Later outcome evaluation.** When sufficient field observations exist, evaluate the outcome later against the goal's observable success signal (for example in `pk:retro` or the existing review/planning record), recording observed, pending, inconclusive, or contradicted evidence with source and limitations. Record follow-up or any goal/principle reconsideration recommendation in existing records for human decision; do not silently change goals, principles, assumptions, or `PROMPTKIT.md`, and do not start new work automatically.

---

## Model Context Protocol (MCP) Acceleration (Optional)

PromptKit OS supports **Model Context Protocol (MCP)** tools as optional accelerators through a strict **Progressive Enhancement** model. If your assistant environment has MCP configured (via Docker Desktop or direct stdio), PromptKit OS leverages it automatically; if not, workflows seamlessly fall back to Markdown and standard CLI tools without disruption.

### Recommended 100% Free / Zero-Cost MCP Stack

| Tool | Protocol Command / Repo | Role in PromptKit OS |
| :--- | :--- | :--- |
| **Sequential Thinking** | `npx -y @modelcontextprotocol/server-sequential-thinking` | **Reasoning Scratchpad**: Powers `pk:debug` hypothesis branching and `pk:plan` architectural tradeoff evaluations. (Free & Open Source / MIT). |
| **Fetch** | `npx -y @modelcontextprotocol/server-fetch` | **Primary Doc Reader**: Fetches clean Markdown of official library documentation during `pk:plan` and `pk:onboard` with zero HTML clutter. |
| **Database MCP** | `@modelcontextprotocol/server-postgres` / `server-sqlite` | **Schema Inspector**: Safe read-only schema discovery for `pk:data` (Expand-Contract migrations). |
| **Playwright MCP** | `@executeautomation/playwright-mcp-server` | **UI / E2E Inspector**: Visual verification against `DESIGN.md` tokens and responsive breakpoints during `pk:design`. |

### Client Setup Examples

#### 1. Standard Client Configuration (Antigravity, Cursor, Claude Code, Cline)
Add to your client's MCP configuration settings (`mcpServers` object):

```json
{
  "mcpServers": {
    "sequential-thinking": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-sequential-thinking"]
    },
    "fetch": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-fetch"]
    }
  }
}
```

#### 2. Docker Desktop MCP Toolkit
1. Open **Docker Desktop** $\rightarrow$ **MCP Toolkit**.
2. Select the **AI coding** template (or add **Sequential Thinking** from the Catalog).
3. Switch to the **Clients** tab and click **Connect** on your preferred editor.

> [!TIP]
> **Token Economics Best Practice**: Keep active MCP servers lean (2 to 4 servers max, ~350 static schema tokens). Loading large monolithic packs (30+ tools) bloats your context window on every prompt and degrades attention on your codebase rules.

---

## External Skill Coexistence & Deduplication Matrix

When using PromptKit OS alongside agent environments with rich skill ecosystems (such as Antigravity, Claude Code, Cursor, or Windsurf):

| External Skill Type | Skill's Role (Keep) | PromptKit's Role (Governs) | Coexistence Pattern |
| :--- | :--- | :--- | :--- |
| **Git Commit Skills** | Message analysis, diff staging logic | `pk:commit` (Secret hygiene, gate check, atomic boundaries) | Let skill stage changes; require PromptKit oracle gate verification before commit. |
| **TDD / Testing Skills** | Test generation, assertion synthesis | `pk:test` (Pyramid allocation, seam boundaries, TDD mode) | Skill generates unit tests; `pk:test` defines seam allocation and test plans. |
| **Task / Issue Managers** | Board sync, backlog manipulation | `pk:tasks` (Local Task Record authority, Gherkin AC) | Local `docs/tasks/` remains authoritative; skill syncs external board as projection. |
| **Design System Skills** (e.g. Impeccable, Hallmark) | Visual direction, component code, typography/palette, CSS/Tailwind tokens, `DESIGN.md` authorship | `pk:design` (Ceremony tier, WCAG 2.2 AA, responsive reflow, applicability-based state contracts, rendered-UI evidence) | When the user invokes the design skill, it is the **single owner** of `./DESIGN.md` and of taste decisions; PromptKit verifies accessibility, reflow, states, and rendered evidence instead of writing a competing token file. Without an active design skill, `pk:design` authors `./DESIGN.md` itself. |
| **Architecture / Spikes** | Deep domain lookups, library comparisons | `pk:spike` / `pk:plan` (Trade-off matrix, Expand-Contract) | Skill executes technical probes; PromptKit structures the durable spec. |

---

## Rollback Plan (If It's Not Working)

PromptKit is **zero lock-in**. To remove:

```bash
# Remove submodule
git submodule deinit .promptkit
git rm .promptkit
rm -rf .git/modules/.promptkit

# Remove configuration
git rm PROMPTKIT.md AGENTS.md .cursorrules  # or whichever you added

# Keep docs/ if valuable
# Or delete: git rm -r docs/specs docs/adrs docs/STATE.md

git commit -m "chore: remove promptkit-os"
```

**What you keep**:
- Knowledge gained about your codebase
- Any valuable specs/ADRs written
- Improved AI assistant habits (Socratic learning, scientific debugging)

**What you lose**:
- Workflow structure
- Auto-detected stack context
- Persistent state tracking

---

## Next Steps Based on Your Adoption Stage

### Currently at Adoption Stage 0 (Trying it out)?
→ **Action**: Use pk:debug or pk:tutor once this week  
→ **If valuable**: Move to Adoption Stage 1 (personal usage)

### Currently at Adoption Stage 1 (Personal)?
→ **Action**: Show 1-2 teammates a workflow in action  
→ **If interested**: Propose Adoption Stage 2 (team standards)

### Currently at Adoption Stage 2 (Team standards)?
→ **Action**: Generate 1 ADR or spec using pk:plan or pk:retro  
→ **If useful**: Expand to Adoption Stage 3 (living docs)

### Currently at Adoption Stage 3 (Living docs)?
→ **Action**: Initialize docs/STATE.md and track 1 milestone  
→ **If helpful**: Full integration at Adoption Stage 4

---

## Questions?

- **"Can I adopt partially?"** Yes. Use only the workflows you find valuable.
- **"Do I need all the files?"** No. At minimum, just reference workflows in your AI prompts.
- **"Can I customize workflows?"** Yes. Edit a local checkout or fork of the kit under `<kit>/workflows/` (or reference your own workflow files from `PROMPTKIT.md`).
- **"What if my team uses VS Code Live Share / Cursor?"** Each dev can configure PromptKit in their own assistant.

---

**Remember**: PromptKit OS is a **framework**, not a mandate. Start with what helps you today, expand when you're ready.
