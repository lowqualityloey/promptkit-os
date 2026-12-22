# Universal Agent Setup Protocol

## Purpose
Ensure any modern AI coding assistant or CLI (Claude Code, Gemini CLI, Antigravity, Cursor, Windsurf, GitHub Copilot, Cline, Roo Code, Trae, OpenCode, Aider, and any other `AGENTS.md`-reading host) is equipped with PromptKit OS workflows, protocols, and senior engineering standards by updating the appropriate root briefing configuration file.

---

## Supported AI Ecosystem Files

Three different things are easy to conflate, so they are listed separately here: what the installer can write to, the universal fallback, and what has actually been validated at runtime.

**1. Supported installation targets.** The host ids accepted by `init.sh --host=...` / `init.ps1 -Host ...` — the `KNOWN_HOSTS` set in `init.sh` and `$KnownHostsList` in `init.ps1`. Installer support means the managed block is written to the mapped file; it is **not** a claim that the host has been runtime-validated.

| Installer id | Assistant / Environment | Configuration Target File |
| :--- | :--- | :--- |
| `claude` | Claude Code | `CLAUDE.md` |
| `gemini` | Gemini CLI / Antigravity | `AGENTS.md` |
| `cursor` | Cursor IDE | `.cursorrules` |
| `windsurf` | Windsurf IDE | `.windsurfrules` |
| `copilot` | GitHub Copilot | `.github/copilot-instructions.md` |
| `cline` | Cline / Roo Code | `.clinerules` |
| `trae` | Trae IDE | `.traerules` |
| `opencode` | OpenCode | `.opencode/rules.md` |
| `aider` | Aider | `CONVENTIONS.md` |

**2. Universal fallback.** The `agents` target, which maps to `AGENTS.md`. Assistants that read `AGENTS.md` but have no dedicated installer id — Codex CLI, for example — are served through this fallback, and a fresh install always ensures `AGENTS.md`: with no host selected it also creates `CLAUDE.md`, an explicit `--host=claude` fresh install creates both `AGENTS.md` and `CLAUDE.md`, and `--host=gemini` creates only `AGENTS.md` (see Preconditions below). The `gemini` target also maps to `AGENTS.md`: Antigravity discovers both `AGENTS.md` and `GEMINI.md` and dedupes by resolved path, so writing both would inject the same directive twice (`docs/HOST-CONFORMANCE.md` section 4, issue #764). An existing `GEMINI.md` from an earlier install is left in place and is no longer refreshed at all — it is not a host target and it is not in the installer's existing-config scan, so its managed block goes stale rather than being rewritten. Delete it to halve the static directive cost, or pass `--target=GEMINI.md` if you deliberately want that file maintained.

**3. Runtime-validated hosts.** A separate question from installer support. Per-host live fidelity is tracked in `docs/HOST-CONFORMANCE.md`; as of that matrix three of its eleven rows carry recorded live captures — Antigravity / Gemini CLI, OpenCode, and Command Code CLI, each `PARTIAL` with 5 of 5 probes under single-host capture — and the other eight remain `Untested`. This section documents install targets only — it is not evidence of validated runtime behavior.

---

## Preconditions
1. PromptKit OS is located in `.promptkit/` (recommended) or `promptkit/` relative to the workspace root.
2. Standard shell utilities or file tools are available.

If no known agent configuration file exists in the repository root, fresh install ensures `AGENTS.md` as the universal standard fallback and also creates `CLAUDE.md` when no host is selected. With an explicit host, fresh install creates `AGENTS.md` plus the selected host file (for example, `--host=claude` creates `AGENTS.md` and `CLAUDE.md`; `--host=gemini` creates only `AGENTS.md`).

### Kit-Root & Storage-Mode Convention
All workflows, protocols, templates, and activities use these definitions — never assume one install layout:
- **Resolved kit root (`<kit>`)**: the directory containing the installed kit — `.promptkit/` (recommended) or `promptkit/` relative to the workspace root, resolved at setup. In the standalone PromptKit OS repository itself, `<kit>` is the repo root (`.`).
- **Kit templates and scripts are read-only sources**: reference them as `<kit>/templates/<name>` and `<kit>/scripts/<name>` (both shells accept forward slashes). Never write project records into kit paths.
- **Host-project records are host-owned**: ADRs, specs, RCAs, spikes, and Task Records go to host paths (`./docs/...`, `./docs/tasks/`); personal notes (progress journal, skill matrix, learning plan) go to host `./notes/...`. In *consumer/installed* mode the kit's own `notes/` copy is a read-only reference — never write there; in *standalone vault* mode the repo-root `notes/` is the host directory itself (see Storage modes).
- **Storage modes**: *consumer/installed* (kit lives in `.promptkit/` or `promptkit/`; all writes land in host paths) vs *standalone vault* (repo root is both kit and host, so the repo-root `notes/` and `./docs/` are host-owned and need no prefix — the kit-shipped `notes/` files are starter references the user may keep and edit in place; `activities/` remains read-only exercise material).

#### Notes & Activities: Optional Kit-Side Reference

- **Purpose**: `notes/` is a starter personal knowledge base (`learning-plan.md`, `progress-journal.md`, `skill-matrix.md`, plus `adrs/` and `spikes/` indexes); `activities/` holds self-guided simulation katas from `01-system-design-spike.md` through `05-auto-orchestration.md`.
- **Consumers**: `workflows/tutor.md` and `workflows/reflect.md` read the kit-side reference (kit-relative `../notes/` links) and direct personal records to host `./notes/`; `workflows/debug.md` directs post-mortem takeaways to the host-owned `./notes/progress-journal.md` without reading a kit-side reference; `scripts/validate-references.sh` and `scripts/validate-references.ps1`, plus `scripts/tests/run-reference-link-tests.sh` and `scripts/tests/run-reference-link-tests.ps1`, scan them for resolvable links; `docs/ARCHITECTURE.md` documents the trees.
- **Core vs. optional**: both directories are optional kit-side reference material and are NOT part of the installer required core of four `docs/` dirs.
- **Delivery**: submodule installs carry them read-only at `<kit>/notes/` and `<kit>/activities/`; courier tarball installs carry them in the fetched release tarball extracted to `./.promptkit/`, while the published npm package excludes them because its `files` allowlist ships only `package.json`, `README.md`, and `bin/promptkit-os.js`; standalone vault installs make the repo-root `notes/` host-owned and writable while `activities/` stays read-only; the installers `init.sh` and `init.ps1` never copy either directory, and neither shell references them.
- **Measured cost**: **32,772 B across 12 tracked files** (current tracked tree at `94f2cff`), the sum of per-file Git blob sizes. The earlier **32,012 B across 12 tracked files** measurement — taken at pre-banner parent `31ca8e4` — is retained as the historical anchor. This is a file-size measurement only; no token, latency, or runtime claim is made.
- **Disposition**: **retain and clarify**. Keep both directories as optional read-only reference; no extraction, no deletion.

---

## Execution Steps

### 1. Identify Workspace & Configuration Files
Inspect the repository root for existing agent configuration files:
- Check for: `CLAUDE.md`, `AGENTS.md`, `.cursorrules`, `.cursor/rules/`, `.windsurfrules`, `.github/copilot-instructions.md`, `.clinerules`, `.opencode/rules.md`, `CONVENTIONS.md`. A legacy `GEMINI.md` may also be present from an install predating issue #764; it is no longer a host target.
- Inspect for installed host skill packs: `.claude/skills/`, `.agents/skills/`, `.agents/`, and host-global skill configurations.
- When skill packs are detected, confirm governance primacy with the developer: *"Detected external skill packs. PromptKit OS workflows govern ceremony levels and verification gates, while your skills provide specialized domain knowledge."* Record confirmation in living project state (`docs/STATE.md`).
- If none exist, default to creating `./AGENTS.md` and `./CLAUDE.md`; when a host is selected, create `./AGENTS.md` plus the selected host target (for example, `--host=claude` creates both; `--host=gemini` creates only `./AGENTS.md`).
- **Update & Re-run**: When re-running setup or updating an existing installation, scripts inspect the repository root for existing configured host files and refresh them automatically without prompting for host selection, unless explicitly forced with `--reconfigure` (`-Reconfigure`).

### 2. Verify Existing Integration
Check if the target configuration file already contains `PromptKit OS: Engineering Operating System` or `<!-- PROMPTKIT_START -->`:
- If the configuration is already present and up to date, verify required core files before exiting: `./PROMPTKIT.md` exists and the core host directories from Step 3 (`docs/tasks/`, `docs/specs/`, `docs/adrs/`, `docs/tests/`, `./notes/`) are present. If all check out, report status to the developer and transition immediately to active session mode. If any are missing, proceed to Step 3 instead of exiting.
- If missing or outdated, proceed to Step 3.

### 3. Ensure Project Documentation Directories Exist
Ensure the host repository contains documentation directories so generated artifacts are tracked by Git. Create the core set now (the installer's four docs dirs plus host `./notes/`); create specialized directories on demand when their workflow first needs them:
- Core (always ensure): `docs/tasks/` (Task Breakdowns, Issue Drafts & Milestone Trackers), `docs/specs/` (Technical RFC Specifications), `docs/adrs/` (Architectural Decision Records), `docs/tests/` (Test Plans, Seam Allocations & Test Matrices), `./notes/` (Host-owned personal notes — create if missing; never inside `<kit>/notes/`)
- Specialized (on demand): `docs/rca/` (Root Cause Analysis Incident Post-Mortems), `docs/spikes/` (Technical Spikes & Benchmarks), `docs/design/` (Design Token Specs & UI Architecture), `docs/data/` (Database Models & Schema Specifications), `docs/auth/` (Authentication & Authorization Matrices), `docs/api/` (API Contracts & Error Specifications), `docs/perf/` (Performance Audits, Query Execution Plans & Profiling Reports), `docs/releases/` (Release Checklists, Rollback Decision Logs & Verification Reports)

If `PROMPTKIT.md` does not exist in the project root, copy `<kit>/templates/project-profile-template.md` to `./PROMPTKIT.md` for project-specific rules and commands. If `DESIGN.md` is desired for custom visual identity, copy `<kit>/templates/design-profile-template.md` to `./DESIGN.md`. If `docs/STATE.md` does not exist, copy `<kit>/templates/state-tracker-template.md` to `./docs/STATE.md` for living project state tracking.

### 4. Inject PromptKit OS Core Directives
Run the canonical installer for this step — `<kit>/init.sh` (or `<kit>/init.ps1`) — and let it render the directive. It resolves the kit path and the engine identity itself and rewrites every placeholder in both the directive and `docs/STATE.md`. Hand-rendering is a fallback for hosts the installer cannot write to, and it is only correct when all three placeholders are substituted:

| Placeholder | Substitute with | Source |
| :--- | :--- | :--- |
| `$KIT_DIR_REL` | relative path to the kit directory, e.g. `.promptkit` | where `<kit>` actually sits |
| `$ENGINE_VERSION` | `git -C <kit> describe --tags --match 'v[0-9]*'`, or `unknown` when git is unavailable | on-disk engine |
| `$ENGINE_SHA` | `git -C <kit> rev-parse --short HEAD`, or `unknown` when git is unavailable | on-disk engine |

Never use `describe --abbrev=0`; it discards the commit distance and understates the version. Substitute the engine tokens as literal text — render them into the output, never evaluate them.

**Hard rule: a rendered directive must never contain a literal `$` placeholder.** If any of the three survives into a host configuration file, the directive is broken and the host will read the placeholder as content. Check for `\$KIT_DIR_REL`, `\$ENGINE_VERSION`, and `\$ENGINE_SHA` in the generated block before reporting this step complete.

**Stamp `docs/STATE.md` too.** A fresh install writes `- **Engine Version**: <version> @ <short-sha>` into the seeded `docs/STATE.md`; on a re-run the installer replaces a single existing row (preserving UTF-8 BOM, LF/CRLF/mixed line endings, final-newline state, and unrelated bytes) or inserts one after the first `Last Updated` anchor when the file predates the engine stamp, skips writing altogether (keeping `mtime` unchanged) when the stamp already matches, preserves the file with a warning if encoding is unsupported/malformed UTF-8 or duplicate `Engine Version` rows exist, and reports actual stamp changes only after the installer transaction commits (archive installs lack `.git` metadata, so `unknown` for `$ENGINE_SHA` is expected rather than an error). When you hand-rendered the directive, stamp the same row with the same `$ENGINE_VERSION` / `$ENGINE_SHA` values, inserting it yourself if the row is absent. Leaving a placeholder value untouched is acceptable; leaving a literal `$ENGINE_VERSION` token is not.

### Installed-Instruction Integrity Boundary

PromptKit OS provides governance protocols and workflows read directly by host AI tools. It is a file-based operating framework with no resident daemon, background supervisor, or runtime execution hook. To evaluate integrity protections accurately, distinctions must be maintained across four distinct lifecycle stages:

1. **Distribution & Archive Verification**:
   - **npm courier (`npx promptkit-os@latest`)**: Published couriers (`v2.0.0+`) resolve a version-pinned SHA-256 digest (`TARBALL_SHA256_BY_VERSION` in `package/bin/promptkit-os.js`) before downloading. Missing or malformed pins fail closed (`exit 1`) before network fetch, extraction, or target creation. The downloaded archive buffer is verified via constant-time comparison before extraction. An operator may supply `PROMPTKIT_TARBALL_SHA256` (strictly 64 hexadecimal characters) as a trusted override. Integrity pins detect archive mismatches relative to an expected digest, but do not independently establish publisher trust: a compromised publisher, malicious package release, tampered courier binary, or compromised pin source defeats the trust assumption. Historical `promptkit-os@1.11.0` remains fail-open and immutable on npm.
   - **Git submodule (`git submodule add ... .promptkit`)**: The superproject gitlink (`mode 160000`) records the exact commit hash of `.promptkit`. Git object hashing (commit, tree, blob DAG) cryptographically anchors kit content to the superproject history.
2. **Transport Protection**:
   - Courier downloads use TLS (HTTPS) to the npm registry and GitHub releases, backed by pre-extraction SHA-256 digest verification.
   - Submodule updates use standard SSH or HTTPS transport with Git packfile checksum verification.
3. **Installed-Tree Verification**:
   - **Submodule mode**: Running `git submodule status` reports `+` when the checked-out submodule commit differs from the commit recorded in the superproject index (commit drift). The `+` indicator does **not** detect uncommitted local modifications inside the submodule working tree. To inspect the submodule working tree for local edits, operators must explicitly invoke `git -C .promptkit status --porcelain` (or configure superproject dirty-submodule tracking).
   - **Courier mode**: Once extracted into `.promptkit/`, the kit tree carries no `.git/`. Re-running the courier refuses to overlay a non-empty directory to prevent stale merges, but it never re-verifies the on-disk tree.
   - **Standalone / direct-clone mode**: When PromptKit OS is cloned directly or operated in standalone mode, changes to tracked files can be inspected through Git (`git status`, `git diff`), but runtime instruction integrity is not automatically established or enforced prior to host reads.
   - **Structural assert (`scripts/check-setup-assert.sh`)**: Asserts structural presence for core files (`setup-assert-files.txt`), not cryptographic file hashes. The manifest lists the engine-relative paths the installer and its advertised `--balanced` upgrade **execute or read as a required input** — the picker sourced before any argument is parsed, the directive template the render exits without, the preflight scanner, the assert and its own rules file, and the workflow entry point plus the six Lite workflows the summary tells the user to run — so a copy that is structurally hollow (an empty `scripts/` directory, a missing Lite workflow, a missing template) fails the assert instead of advertising an upgrade command that dies. A coverage guard in both installer-safety test twins keeps the rule mechanical: it extracts every `$SCRIPT_DIR/<path>` reference from `init.sh` and every `Join-Path $ScriptDir`/`$PSScriptRoot` reference from `init.ps1` and fails when one is neither a manifest row nor an exemption carrying a written reason. The assert is also the single owner of the submodule recovery command: `--recovery-command` (`-RecoveryCommand`) prints it, every remedy interpolates it, and the installer's summary asks for it instead of restating a command of its own, so the two surfaces cannot drift apart. Both test twins **execute** the printed command and assert the resulting `git submodule status` prefix — deinitialized, absent-directory, drifted (`+`) and obstructed states — rather than matching the string, because a string assertion cannot tell a working command from a plausible one.
   - **Health auditor (`scripts/check-doctor.sh` / `pk:doctor`)**: Detects engine commit drift against upstream Git, missing host directive blocks, ignore-rule violations, docs/state divergence, intake record-path health, and `.gitmodules` submodule registration (a `.promptkit` gitlink without a mapping is reported `MISSING(.gitmodules)`). It does not hash or sign installed markdown workflows.
4. **Host Runtime-Loaded Instruction Verification**:
   - **Passive ingestion**: When an AI assistant executes, the host application (Claude Code, Cursor, Windsurf, Copilot, etc.) reads workspace files (`AGENTS.md`, `CLAUDE.md`, `.promptkit/workflows/*.md`) directly via standard OS system calls.
   - **No pre-load runtime gate**: PromptKit OS has no mechanism to intercept host filesystem reads, enforce pre-load hashing, or prove which instruction bytes the model ingested into context.

#### Threat Model & Residual Boundaries

- **Accidental local drift**: Mitigated when explicitly audited via `pk:doctor` and `git status`.
- **Authorized customization**: Supported by design. The installer preserves user content outside `<!-- PROMPTKIT_START -->` / `<!-- PROMPTKIT_END -->` markers; `PROMPTKIT.md` is host-owned. Authorized customizations must not be treated as tampering.
- **Malicious post-install file tampering**: Unmitigated at runtime. If an unprivileged local process or compromised build script alters `.promptkit/workflows/*.md` or `AGENTS.md`, PromptKit OS cannot prevent the host AI from ingesting the modified instructions.
- **Compromised distribution / trust root**: Archive pins and gitlinks detect payload mismatches against an expected reference at install time, but depend on the integrity of upstream registries, repository tags, and published courier binaries. A compromised trusted publisher or distribution channel defeats these protections.
- **Compromised AI host or execution environment**: Unmitigated; out of scope for any repository-local file toolkit.
- **Self-referential local manifests**: A checksum manifest stored inside the same repository tree does not create an independent trust root against an attacker with local write access, as the attacker can modify both instructions and the manifest or verification script. While local manifests can assist in diagnosing non-adversarial accidental corruption or partial file copies, they do not constitute a security boundary.

#### Optional Environmental Hardening

Operators requiring defense-in-depth against unauthorized local file modifications may apply environmental controls outside PromptKit OS:
- **Discretionary file permissions**: Setting permissions such as `chmod -R a-w .promptkit` prevents accidental edits, but is **not a security boundary** against malicious code executing under the same user account, which can invoke `chmod +w` or unlink and replace files.
- **Read-only filesystem mounts**: Mounting `.promptkit/` from a read-only volume or container layer provides stronger immutability for kit files, provided the process lacks root/superuser privileges to remount the filesystem. However, a read-only `.promptkit/` mount restricts modifications strictly to that mounted kit directory; it does not automatically protect separate writable host directives (`AGENTS.md`, `CLAUDE.md`, etc.) or project records (`PROMPTKIT.md`, `docs/STATE.md`).
- **Operational tradeoffs**: Updating the kit tree itself (e.g. replacing `.promptkit/` or advancing a submodule) is distinct from running `init.sh`. Running `init.sh` reads the kit and updates or injects directives into those separate writable host-owned files. Read-only kit mounts block in-place kit updates and `pk:sync` repairs until remounted writable.
- These controls are environmental host configurations, not guarantees enforced by PromptKit OS.

### Progressive Loading Policy
To optimize context window efficiency and minimize token overhead, agents must follow this progressive loading sequence:
1. **Initial context**: Load setup/entry guidance. Classify the task using the Task Ceremony Levels table in the injected directive — do not load `<kit>/workflows/route.md` for classification. Load `route.md` only when routing is genuinely ambiguous, or when Level 3 escalation / downgrade guardrails are needed.
2. **After routing**: Load only the workflow or workflows relevant to the routed task.
3. **Artifact-on-demand**: Load templates only when required by the routed level or workflow.
4. **Level-specific behavior**:
   - **Level 0 (Direct)**: Direct execution and verification; do not load formal planning, release, CI, or artifact templates.
   - **Level 1 (Standard)**: Minimal loading path. Load relevant implementation/test/debug workflow; use inline planning; do not load Task Record (`docs/tasks/<task-id>.md`) or release material.
   - **Level 2 (Controlled)**: Load relevant planning/risk workflows and required Task Record/template material.
   - **Level 3 (Release-Critical)**: Load Level-2 material plus release-evidence and `pk:ship` guidance.
5. **Explicit request exception**: Load additional material when the developer explicitly asks for it.

Progressive loading is an instruction-efficiency policy to conserve context, not a runtime guarantee or hidden enforcement mechanism.

Persistent memory is not policy: setup and reinjection must not import session learnings as project rules. Follow the Memory vs Policy Boundary in `protocols/context-sync.md` §3.1; candidate notes remain non-authoritative until explicit human approval, and existing scoped document authorities remain unchanged.

### Workflows & Protocols Reference
- **Route**: `<kit>/workflows/route.md`
- **Tutor**: `<kit>/workflows/tutor.md`
- **Plan**: `<kit>/workflows/plan.md`
- **Onboard**: `<kit>/workflows/onboard.md`
- **Tasks**: `<kit>/workflows/tasks.md`
- **Review**: `<kit>/workflows/review.md`
- **Commit**: `<kit>/workflows/commit.md`
- **Pull Request**: `<kit>/workflows/pr.md`
- **Debug**: `<kit>/workflows/debug.md`
- **Fix**: `<kit>/workflows/fix.md`
- **Refactor**: `<kit>/workflows/refactor.md`
- **Performance**: `<kit>/workflows/perf.md`
- **Data**: `<kit>/workflows/data.md`
- **Auth**: `<kit>/workflows/auth.md`
- **API**: `<kit>/workflows/api.md`
- **Test**: `<kit>/workflows/test.md`
- **Ship**: `<kit>/workflows/ship.md`
- **Research**: `<kit>/workflows/research.md`
- **Design System**: `<kit>/workflows/design-system.md`
- **Reflect**: `<kit>/workflows/reflect.md`
- **Checkpoint**: `<kit>/workflows/checkpoint.md`
- **Sync**: `<kit>/workflows/sync.md`
- **Profile**: `<kit>/workflows/profile.md`
- **Verify-Bootstrap**: `<kit>/workflows/verify-bootstrap.md`
- **Doctor**: `<kit>/workflows/doctor.md`
- **Auto**: `<kit>/workflows/auto.md`
- **Brainstorm**: divergent pre-intake (`pk:brainstorm`), defined inside `<kit>/workflows/plan.md` — no separate workflow file
- **Setup**: `<kit>/protocols/setup.md`
- **Quality Gate (DoD)**: `<kit>/protocols/code-quality-gate.md`
- **Rendered UI Evidence**: `<kit>/protocols/rendered-ui-evidence.md` (lazy-loaded by `<kit>/workflows/design-system.md` and the quality gate when the task changes browser-rendered UI)
- **Context Economy**: `<kit>/protocols/context-economy.md`
- **Context Sync**: `<kit>/protocols/context-sync.md`
- **Subagent Delegation**: `<kit>/protocols/subagent-delegation.md`
- **Discovery Intake**: `<kit>/protocols/discovery-intake.md`
- **Telemetry Cards**: `<kit>/protocols/telemetry-cards.md`
- **Checkpoint Ignore Policy**: `<kit>/protocols/checkpoint-ignore-policy.md`

> Note: `<kit>/templates/agent-directive-template.md` lists the five always-needed protocols (`setup`, `context-sync`, `code-quality-gate`, `context-economy`, `subagent-delegation`); the remaining protocols stay out of the static directive to keep it under the 2500-token Balanced budget (currently 2405/2500). `telemetry-cards.md` is referenced inline by the directive, `discovery-intake.md` and `rendered-ui-evidence.md` are lazy-loaded by their relevant workflows, and `context-economy.md` is now named in that list (#911); at measurement time it was not reached through the list in the six measured cells: the two cells that opened it found it by directory listing and keyword search (`protocols/context-economy.md` §11). Unlisted therefore means "not in the static directive", not "unreachable".
- **Project Profile & Rules**: `./PROMPTKIT.md` (if present)
- **Visual Identity & Brand**: `./DESIGN.md` (if present)
- **Living State & Tracker**: `./docs/STATE.md` (if present)

### Project Artifact Output Paths
All generated project documentation must be saved to the host project:
- State Tracker: `docs/STATE.md`
- ADRs: `docs/adrs/`
- Technical Specs: `docs/specs/`
- Task Breakdowns: `docs/tasks/`
- Post-Mortems: `docs/rca/`
- Spikes: `docs/spikes/`
- Design Specs: `docs/design/`
- Data Models: `docs/data/`
- Auth Specs: `docs/auth/`
- API Contracts: `docs/api/`
- Test Plans: `docs/tests/`
- Performance Audits: `docs/perf/`
- Releases: `docs/releases/`

### 5. Initialize Context & Welcome Developer
After updating configuration:
1. Run `<kit>/protocols/context-sync.md` to detect active technologies, inspect `./PROMPTKIT.md`, and check recent git status.
2. Ask the developer which workflow they wish to activate:
   - `[pk:route]`: Navigate workflows using the engineering lifecycle decision matrix.
   - `[pk:tutor]`: Explore a concept, debug together, or build mental models.
   - `[pk:plan]`: Design an architecture, draft an RFC/spec, or break down a feature.
   - `[pk:onboard]`: Ingest an existing codebase and generate a tailored PROMPTKIT.md.
   - `[pk:tasks]`: Decompose specs into atomic issues with Gherkin AC and GitHub Projects sync.
   - `[pk:review]`: Conduct a Senior-level code & architecture audit on recent changes.
   - `[pk:commit]`: Stage atomic changes, scan for secret leaks, and format Conventional Commits.
   - `[pk:pr]`: Compile high-signal pull request descriptions, verification evidence, and safe rollback plans.
   - `[pk:debug]`: Perform systematic root cause analysis on a defect.
   - `[pk:perf]`: Profile latency, run EXPLAIN ANALYZE, isolate bottlenecks, and verify performance deltas.
   - `[pk:data]`: Design relational schemas, indexes, and tenant isolation.
   - `[pk:auth]`: Architect authentication, cookies, and RBAC matrices.
   - `[pk:api]`: Define frontend-backend contracts and error envelopes.
   - `[pk:test]`: Define upfront testing strategy, pyramid seam allocation, and mock boundaries.
   - `[pk:ship]`: Prepare release checklist, runtime env checks, zero-downtime migration, and rollback plan.
   - `[pk:spike]`: Run a technical spike comparing libraries/patterns.
   - `[pk:design]`: Design accessible UI components with modern tokens.
   - `[pk:retro]`: Run a retro on completed work, capture insights, and generate ADRs.
   - `[pk:checkpoint]`: Compress active session context and generate a handover prompt for a fresh chat.
3. **Surface the five-command loop** on first run — most solo work needs nothing else: `pk:plan` → `pk:auto` → `pk:review` → `pk:commit` → `pk:checkpoint`. Mention `preset: solo-fast` in `./PROMPTKIT.md` for the tight loop (concise routine status, halt callouts reserved for ACTION REQUIRED or BLOCKED, Level 2 Lite records by default). A preset changes presentation and defaults only: push, PR, destructive operations, and Level 3 keep their human-approval gates.

---

### Post-Setup Guidance: The 3-Step Day 1 Experience
1. **Initialize**: From your resolved kit root, run `init.sh` (or `init.ps1` on Windows) to scaffold `./docs/`, `./PROMPTKIT.md`, and inject root agent directives.
2. **Inspect `PROMPTKIT.md`**: Review or customize project-specific commands, test runners, and architectural invariants in `./PROMPTKIT.md` (or ask the human to explicitly invoke user-only `pk:onboard` for passive stack discovery).
3. **Prompt Task**: Start pairing by prompting your task naturally or invoking a workflow (`pk:route`, `pk:debug`, `pk:plan`). The assistant declares its ceremony level upfront and proceeds with lightweight or controlled execution.

---

### Visual Callout Standards for Human Actions
Canonical callout *format* lives in `protocols/telemetry-cards.md`; *when-to-halt and Type A-D routing* lives in `protocols/code-quality-gate.md`. Use the single-callout invariant (at most one human callout per turn) and the exact headers below. To eliminate ambiguity and prevent pairing deadlocks, assistants must use standardized GitHub-Flavored Markdown Alerts at the end of turns requiring human attention:

#### 1. Human Action Required (`> [!IMPORTANT]`)
When halting for user decisions, code review, merge approval, or local credential setup:
```markdown
> [!IMPORTANT]
> ### 🛑ACTION REQUIRED:
> - **[Decision / Task]**: [Concise, concrete explanation of decision or command needed]
```

#### 2. Blocked / Waiting on Input (`> [!WARNING]`)
When halted due to environment errors, missing credentials, or unresolvable test blockers:
```markdown
> [!WARNING]
> ### 🚫BLOCKED:
> - **[Blocker]**: [Specific missing key, access right, or decision needed to resume]
```

---

### MCP Progressive Enhancement & Tool Precedence Matrix
When operating in AI development environments with Model Context Protocol (MCP) server support, assistants prioritize structured, tool-native interactions over terminal CLI execution or text approximations:

| Capability Domain | 1. Native MCP Tool (Highest Priority) | 2. Native IDE Tool (Second Priority) | 3. Terminal CLI (Fallback) | 4. Manual Human Prompt |
| :--- | :--- | :--- | :--- | :--- |
| **Source Control & PRs** | `github-mcp` (`create_pull_request` subject to the PR authorization rule below; `issue_read`; `issue_write` only after explicit human authorization; `list_commits`) | N/A | `gh pr create --draft` for the literal `pk:auto --until pr` / `--full` exception; otherwise `gh pr create` only after explicit human authorization, plus `gh issue view` and `git` | Asking developer to open PR manually |
| **Database Discovery** | `postgres-mcp` / DB MCP (`query`, `list_tables`, `describe_table`) | N/A | `psql`, `sqlite3`, ORM migration CLI | Asking developer for table schemas |
| **Interactive Selection** | Modal Prompt / `ask_question` / prompt picker modal | Native IDE UI Pickers | Terminal CLI input / raw prompt | Free-form conversational text |
| **Codebase Search** | `context-mcp` / Indexing MCP (`context_search`, `expand_chunk`, `related_context`) | `grep_search`, `find_by_name`, `file_search` | `rg`, `grep`, `find`, `fd` | Asking developer for file paths |
| **File Manipulation** | N/A | `view_file`, `replace_file_content`, `write_to_file` | `cat`, `sed`, `awk`, shell redirection | Asking developer to edit code |
| **Diagnostics & Type Integrity** | `lsp-mcp` (`textDocument/diagnostic`, `hover`, `references`) | Native IDE diagnostics panel | `tsc --noEmit`, `biome check`, `eslint` (JSON output) | Manual reviewer inspection |

PR creation authorization: normal PR creation through `create_pull_request` or `gh pr create` requires explicit human authorization. The only exception is draft PR creation within an explicitly invoked literal `pk:auto --until pr` or `pk:auto --full` run: MCP must set `draft: true`, and the CLI must use `gh pr create --draft`. This exception does not authorize ready/non-draft PR creation or merging. It is bounded by that run's terminal boundary, circuit breakers, deny-list, and invocation snapshot. See the [Action Authority Model](code-quality-gate.md#action-authority-model) for the complete boundary.

#### Degradation & Progressive Enhancement Rules
1. **Detect MCP Capabilities**: Assistants inspect available MCP tools at session start.
2. **Graceful Degradation**: If an MCP tool is not configured in the host environment or fails due to missing daemon/connectivity, immediately and silently fall back to Native IDE tools or Terminal CLI commands.
3. **Never Block on Missing MCP**: MCP tooling is a progressive enhancement, never a hard barrier to workflow execution.
4. **Never Block on Missing LSP**: Language-server diagnostics are a progressive enhancement. When no LSP bridge or editor language server is available, assistants fall back to the typecheck and lint commands declared in `PROMPTKIT.md` and record unmeasured evidence as `not measured`.

Tool fallback changes the execution interface, not the authorization boundary; remote writes remain subject to the [Action Authority Model](code-quality-gate.md#action-authority-model).

#### Portable CLI Selection & Semantic Preservation

Rules 2–3 above describe *when* a terminal CLI fallback may run; they do not license changing *what* a command returns. Terminal utilities are not automatically interchangeable, so choose a command whose **effective** behavior — the tool together with its flags, configuration, and execution environment — preserves the requested search, not merely one whose name or unmodified defaults resemble it.

- **Portable baseline.** The dependency-free baseline is environment-specific, not universal: in POSIX-compatible environments (Linux, macOS, WSL, Git Bash) use `grep` for content search and `find` for file discovery, and on native Windows PowerShell use `Select-String` and `Get-ChildItem`. This is not a claim that any one utility is present on every platform or valid for every terminal operation; for other operations use the utility that is semantically equivalent to the request.
- **Optional accelerators.** `rg` (ripgrep), `fd`, `bat`, and similar utilities are optional speed and convenience accelerators — never requirements. Do not assume any of them is installed. When one is available you may select it provided its effective flags, configuration, and execution environment preserve the requested semantics; you are not required to rely on its unmodified defaults. Do not force the portable baseline when a correctly configured accelerator is semantically equivalent and more suitable. This selects a command *within* the terminal tier and does not alter the host-native MCP/IDE precedence above.
- **Portable equivalents.** When an accelerator is absent, degrade *within the same tier*: content search to `grep`, file discovery to `find`, file display to `cat`/`sed`. On native Windows, the equivalent commands are PowerShell's `Select-String`, `Get-ChildItem`, and `Get-Content`.
- **Platform naming.** The same tool may carry a different binary name per platform or distribution: `fd`/`fd.exe` ships as `fdfind` on Debian/Ubuntu, and `bat`/`bat.exe` ships as `batcat`. Probe for the name in use rather than assuming one.
- **Non-interactive, bounded, undecorated output.** Invoke terminal commands non-interactively — no pager (`less`, `more`, or a command's own pager) and no prompts — and bound their output so a single call cannot flood the context or block on a TTY (path limits, `-m`/`--max-count`, `head`; on native Windows, `-First`/`-TotalCount` such as `Select-Object -First` or `Get-Content -TotalCount`). Request undecorated output where a tool decorates by default (for example `bat --style=plain`, or fall back to `cat`). Bounding applies to *exploratory* retrieval only: never let truncation silently omit evidence needed for correctness, security, or a required verification — widen the bound or re-run the scoped query instead.
- **Preserve requested search semantics.** A fallback must not silently change the result set. Keep the request's treatment of hidden and ignored paths, symlink traversal, pattern dialect, case sensitivity, the no-match vs. command-failure exit status, and correct handling of paths that contain spaces or non-ASCII characters. Defaults genuinely differ — `grep` is case-sensitive and does not skip ignored or hidden paths, `rg` is case-sensitive by default but skips hidden and ignored paths, and `fd` skips hidden and ignored paths and applies smart-case by default — so these are different searches, not interchangeable ones.
- **"Silently" means "without nagging."** The graceful, silent fallback in rule 2 means avoiding unnecessary user interruption; it never means silently changing the requested results. When no available tool preserves the requested semantics, surface the substitution and confirm it rather than returning a differently-scoped result. This refines rule 2; it does not change the precedence matrix above or add a mandatory global tool-selection rule over host-native capabilities.

---

## Completion Criteria
- Root agent file (`CLAUDE.md`, `AGENTS.md`, or `.cursorrules`) contains valid PromptKit OS pointers.
- Project `docs/` directories are initialized.
- The assistant is oriented to use `pk:` triggers, Socratic rules, and senior engineering workflows.
