# Project Intake & Onboarding Workflow (Greenfield & Brownfield)

## Fast Shorthand
Trigger anytime with: `pk:onboard` (or `pk:scan`, `pk:init-repo`)

## Mission
Bring any project into the PromptKit OS engineering operating system: interview a greenfield repository that has no code yet, or rapidly ingest an existing repository through bounded discovery. For brownfield work, inspect package manifests, active developer scripts, database schemas, and architectural boundaries. For greenfield work, run the bounded Project Discovery Intake to establish MVP intent, surfaces, deployment target, constraints, and design inputs before any architecture is proposed. Auto-populate `./PROMPTKIT.md` (and `./DESIGN.md` if frontend surfaces exist), establish a concrete baseline for code quality gates, and index existing technical debt into `docs/tasks/`.

Eliminate day-one setup friction. Replace manual configuration chores with deterministic discovery for existing code, and with a bounded low-technical interview for new projects. Brownfield keeps the passive read-only discovery path; greenfield asks instead of assuming.

## Core Principle: Ask Before Assuming
For a greenfield repository there is nothing to inspect, so the assistant asks instead of inventing. The bounded interview in [`discovery-intake.md`](../protocols/discovery-intake.md) collects only what the human can answer, and every unanswered slot becomes an owned assumption rather than a silent agent default. This is the intake that prevents an agent's preferred architecture from becoming the project's architecture by default.

---

## Core Principle: Zero Manual Boilerplate on Day One
The assistant must perform the investigative heavy lifting: reading manifests, configs, and directory structures directly. The developer should never have to manually type out test commands, linter flags, or stack details that are already committed to the repository.

---

## Non-Negotiable Guardrail: Passive Discovery, Human-Authorized Generation
Phases 0–2 perform passive non-destructive discovery: scanning manifests, tooling, and directory structures without modifying host application source or configuration files. The assistant must **never** create, modify, or delete host application source files unprompted. A detected project document (`ARCHITECTURE.md`, `ROADMAP.md`, `RUNBOOK.md`/`OPERATIONS.md`, `STYLE.md`/`STYLEGUIDE.md`) stays read-only in every phase: never rewrite, reformat, normalize, or delete it, not even to resolve a contradiction with a confirmed decision.

Phase 3+ may create or update PromptKit-managed artifacts (`PROMPTKIT.md`, `DESIGN.md`, `docs/STATE.md`) and the Intake Record under `docs/specs/` only after explicit human confirmation of the Phase 2 findings summary — the single pre-write authorization artifact, presented at the end of Phase 2. A refusal, an adjustment request, an ambiguous reply, or absent confirmation is not approval. Explicit confirmation authorizes only the managed-artifact generation scope above, including Intake Record amendments that record interview answers and divergence rows; it never authorizes host application source/configuration changes, and it never authorizes a rewrite of a detected project document, which stays byte-identical. The Executive Architecture Scorecard is not this precondition: it is a Phase 4 deliverable, emitted after the artifacts it evaluates.

---

## Preconditions
- **Brownfield**: the repository contains existing application code, manifests, or configuration files.
- **Greenfield**: the repository is empty or contains only documentation, licence, and git metadata — Phase 0 applies.
- PromptKit OS is installed in `.promptkit/` or `promptkit/`.
- Access to `<kit>/templates/project-profile-template.md` and `<kit>/templates/design-profile-template.md`.
- Greenfield only: access to `<kit>/protocols/discovery-intake.md` (the bounded interview protocol).

---

## 5-Phase Onboarding Protocol

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                              PK:ONBOARD LIFECYCLE                            │
├────────────────┬──────────────┬───────────────┬──────────────┬──────────────┤
│ Phase 0:       │ Phase 1:     │ Phase 2:      │ Phase 3:     │ Phase 4:     │
│ Greenfield     │ Manifest &   │ Architecture  │ Profile &    │ Health Score-│
│ Intake (cond.) │ Tooling Scan │ & Boundaries  │ Guardrail Gen│ card & Backlog│
└────────────────┴──────────────┴───────────────┴──────────────┴──────────────┘
```

> Phase 0 is **conditional**: it activates only for greenfield repositories. If any application code, manifest, or lockfile is detected, skip Phase 0 entirely and run Phases 1–4 unchanged.

---

### Phase 0: Greenfield Discovery Intake (Greenfield Only)

**Activation gate**: run this phase only when the repository has no application code, no package manifests, and no lockfiles (documentation, licence, and git metadata are acceptable). Otherwise proceed directly to Phase 1.

1. **Load the bounded interview protocol**: read [`discovery-intake.md`](../protocols/discovery-intake.md) and propose a size class from the user's first description — then obtain explicit human confirmation before proceeding (the human states the size per §A of the protocol). Never load the protocol for brownfield runs.
2. **Ask in the context window, never in choice menus**: every intake question is asked as plain conversation so the human can paste Figma links, screenshots, `ARCHITECTURE.md`/`STYLE.md`/`DESIGN.md` references, or Jira/GitHub board links as answers. Modal pickers are permitted only for genuinely closed-set questions (≤4 options, no attachment expected, evidence-based or explicitly marked "no recommendation").
3. **Cover the 7 canonical intake slots within the size-class round cap** (S ≤ 1 round / ≤ 5 questions, M ≤ 2 / ≤ 8, L ≤ 3 / ≤ 12), using the protocol's slot names: outcome and MVP floor, users and success signal, surfaces in scope, deployment target, existing artifacts, design inputs, constraints. Accept "not sure" and record it as an open question. Slot 2 is the only prompted goal discovery opportunity: if the human states an approved objective and observable success signal, or confirms an existing authoritative goal reference, keep it in that answer and record it later as an optional Goal Record (`protocols/discovery-intake.md` §G); explicit subsequent human approval within existing workflows remains permissible, and no new goal question, slot, round, artifact, or automatic promotion is added.
4. **Close the loop**: after each round ask exactly one open-ended invitation — *"Anything to add — text, links, screenshots, or files? Or say "enough for now".* — and close on explicit user signal, all slots covered, round cap reached, or no new information in a round. Record the `close_reason`.
5. **Never propose architecture during intake**: unanswered slots become owned `ASSUMPTION-*` entries with a validation owner — never silent agent defaults. Any AI-suggested capability that lacks a user-stated requirement goes to the **Later ledger**, not the plan.
6. **Propose tooling accept-or-change, never default it**: only after the intent slots are answered, offer at most three stack proposals (package manager, data-fetching, runner). Each names its rationale and vintage (e.g. "2026-era default: pnpm — compatible and fast"). Nothing is written, installed, or assumed until the human explicitly accepts; changing any line overturns that slot, and unanswered proposals stay open questions.
7. **Product-shaped requests get questions, never a stack**: when slot 3 reports two or more surfaces (a SaaS-class request: accounts plus data plus auth or billing), also ask the five Product-Shape Cover Questions in [`discovery-intake.md`](../protocols/discovery-intake.md), folded into the same size-class question budget. The first response to such a request is questions, not files: never name, choose, install, or announce a stack, generator, or starter template — tooling stays accept-or-change under step 6, and an unattended build still requires `pk:plan`/`pk:tasks` plus milestone approval.
8. **Persist**: interview answers and the draft Intake Record are assembled **in memory** during Phase 0; Phases 0–2 stay strictly passive and read-only. The Intake Record under `docs/specs/` and the `PROMPTKIT.md` projection (`size:` and `intake-status:` lines) are persisted to disk only in Phase 3, after explicit human confirmation of the Phase 2 findings summary.

---

### Phase 1: Manifest & Tooling Discovery

> [!IMPORTANT]
> **Passive Inspection Directive**: Phases 1 & 2 are strictly read-only scanning operations. The AI assistant must not create, edit, or delete any host application source files. After Phases 1 and 2 scan manifests and architecture, the assistant presents the Phase 2 findings summary and halts to request explicit human confirmation of that summary before any Phase 3 file generation: `👉 Reply: Type 'proceed' or 'yes' to continue, or describe adjustments.` No managed artifact is written before that confirmation; an adjustment request or an ambiguous reply is not approval.

1. **Package Manager & Ecosystem Detection**:
   Inspect the repository root for lockfiles and manifests:
   - Node.js / TypeScript: `pnpm-lock.yaml` (pnpm), `bun.lockb` / `bun.lock` (bun), `package-lock.json` (npm), `yarn.lock` (yarn).
   - Python: `uv.lock` (uv), `poetry.lock` (poetry), `Pipfile.lock` (pipenv), `requirements.txt`.
   - Rust / Go / Java: `Cargo.lock` (cargo), `go.mod` (go), `pom.xml` / `build.gradle`.
   - Record the detected toolchain as ground truth. Never propose switching package managers, runners, or frameworks on brownfield runs; the only stack question permitted is a missing capability the task requires.

2. **Monorepo & Workspace Manifest Detection**:
   Inspect root directory for multi-package monorepo managers:
   - Turborepo: `turbo.json`.
   - pnpm Workspaces: `pnpm-workspace.yaml`.
   - Nx: `nx.json`.
   - Lerna: `lerna.json`.
   - Bun / npm / yarn workspaces: `"workspaces"` field in root `package.json` or `bunfig.toml`.
   - Parse workspace target globs (e.g. `apps/*`, `packages/*`, `libs/*`).

3. **Developer Script Extraction**:
   Parse project scripts (e.g. `scripts` in `package.json`, `Makefile`, `justfile`, `pyproject.toml`) to identify exact commands:
   - **Unit Tests**: e.g., `pnpm test`, `npm run test:unit`, `pytest`, `cargo test`.
   - **Integration / E2E Tests**: e.g., `pnpm test:e2e`, `playwright test`, `cypress run`.
   - **Typecheck**: e.g., `pnpm tsc --noEmit`, `mypy .`, `pyright`.
   - **Linter & Formatter**: e.g., `pnpm lint`, `biome check`, `eslint .`, `ruff check`.
   - **Dev Server & Build**: e.g., `pnpm dev`, `pnpm build`.
   - Treat extracted commands as *discovered and mapped (unverified until executed under a quality gate)*. Do not execute them during passive onboarding inspection.

---

### Phase 2: Architecture & Boundary Mapping

1. **Structural Layering & Pattern Detection**:
   Detect architecture from repository evidence; do not assume a known framework pattern. Representative patterns include (treat as examples, not an exhaustive checklist):
   - **Web — Next.js App Router**: `app/` directory, Server Components, Route Handlers.
   - **Web — Next.js Pages Router**: `pages/` directory, `pages/api/`.
   - **Web — Astro**: `astro.config.*`, `src/content/` or `src/pages/`, islands architecture.
   - **Deploy — Docker**: `Dockerfile`, `docker-compose.yml`, `compose.yml`, multi-stage containerization.
   - **API — FastAPI**: `main.py`, `app/main.py`, `pyproject.toml` (FastAPI dependency), Pydantic schemas, async endpoints.
   - **API — Node.js Server**: `package.json` (Express/Fastify/Hono/Nest), `tsconfig.json`, route handlers, runtime validation schemas.
   - **CMS — WordPress**: `wp-config.php`, `wp-content/`, themes/plugins, Bedrock `composer.json`.
   - **Mobile — Kotlin Multiplatform**: Gradle settings/build files are candidates only. Confirm `org.jetbrains.kotlin.multiplatform` is applied directly, or resolve an applied version-catalog alias to that plugin ID. Include Kotlin DSL and Groovy; if activation is hidden behind an unresolved convention plugin, report unconfirmed. Do not activate for plain Android/JVM or an unused catalog alias. Mount [`mobile-kmp.md`](../docs/stacks/mobile-kmp.md) only after confirmation.
   - **Backend — Java / Spring Boot**: `pom.xml` or Gradle build files plus Spring Boot dependency/plugin evidence; mount [`systems-java-spring.md`](../docs/stacks/systems-java-spring.md).
   - **Backend — C# / .NET**: `.csproj` is a candidate only. Confirm `Microsoft.NET.Sdk.Web`, `Microsoft.NET.Sdk.Worker`, or an EF Core package reference such as `Microsoft.EntityFrameworkCore` or `Microsoft.EntityFrameworkCore.*`. Resolve inherited SDK properties and central package versions through `Directory.Build.props/targets`, `Directory.Packages.props`, and imported files. An unresolved indirect signal is unconfirmed; a plain class library without EF Core stays unselected. Mount [`systems-csharp-dotnet.md`](../docs/stacks/systems-csharp-dotnet.md) for confirmed web, worker, or EF Core backend projects.
   - **Database — PostgreSQL / MySQL**: candidates include datasource configuration, ORM dialect/provider, migration dialect, and the project's integration-service image. Confirm an active module configuration (for example `postgresql://`, `jdbc:postgresql:`, Prisma `provider = "postgresql"`; or the corresponding MySQL URL/provider) or an active PostgreSQL/MySQL test service. A driver dependency or generic migration folder alone is insufficient. If active signals conflict, report the datasource as unconfirmed; select both only for separate confirmed modules and record their scope. Mount only the matching [`database-postgres.md`](../docs/stacks/database-postgres.md) or [`database-mysql.md`](../docs/stacks/database-mysql.md).
   - **Deploy — AWS**: `cdk.json`, SAM config/template, or CloudFormation evidence; mount [`deploy-aws.md`](../docs/stacks/deploy-aws.md).
   - **Deploy — Google Cloud**: manifests are candidates only. Confirm Cloud Run with a `serving.knative.dev/v1` `Service` carrying Google-specific `run.googleapis.com/*` configuration, a separate `run.googleapis.com` service config, or a command explicitly targeting Cloud Run; a generic Knative Service alone is not Google-specific evidence. Also confirm Cloud Functions deployment config/commands naming Functions, or Terraform `provider "google"` plus Cloud Run/Functions resources. Cloud Build must contain an explicit step that deploys one of those services; generic `cloudbuild.yaml`, `*.tf`, Dockerfiles, language manifests, or Google SDK dependencies alone do not activate the playbook. Report unresolved targets as unconfirmed and record module/deployment scope; mount [`deploy-gcp.md`](../docs/stacks/deploy-gcp.md) only after confirmation.
   - **Backend — Clean / Hexagonal**: `domain/`, `application/`, `infrastructure/`, `adapters/`.
   - **Frontend — Feature-Sliced / Component**: `src/features/*`, `src/modules/*`.
   - **Monorepo Multi-Package Topology**:
     If monorepo manifests are detected:
     - Scan all packages matching workspace globs (`apps/*`, `packages/*`, `libs/*`).
     - Catalog each package's `name` and domain responsibility (e.g. `@repo/web` $\rightarrow$ Frontend, `@repo/api` $\rightarrow$ API server, `@repo/db` $\rightarrow$ Database & ORM, `@repo/ui` $\rightarrow$ Shared component library).
     - Inspect inter-package dependencies (`dependencies` using `workspace:*`).
     - Map boundary rules: identify server vs client packages and verify that shared UI packages do not depend on backend services.

2. **Data & Persistence Inspection** (representative examples; detect from evidence):
   Identify database engine and ORM layers:
   - Prisma: `prisma/schema.prisma`.
   - Drizzle: `drizzle.config.ts`, `schema/`.
   - Supabase: `supabase/migrations/`, `supabase/config.toml`.
   - SQL / Raw: `migrations/`, `db/`.

3. **Authentication & Authorization Model** (representative providers; detect from evidence):
   Detect identity providers and session strategies:
   - Web-auth examples: Supabase Auth, NextAuth / Auth.js, Clerk, Lucia, Better-Auth, Stytch, Firebase.
   - Session storage mechanism: HttpOnly cookies, JWT headers, or server sessions.

4. **API Communication Style** (representative styles; detect from evidence):
   Identify communication conventions:
   - Examples: tRPC (`server/routers/`), Server Actions (`"use server"`), GraphQL, RESTful endpoints (`app/api/*`).

5. **Standard Root Documentation Scan**:
   Passively check for pre-existing repository documentation:
   - `ARCHITECTURE.md`: System design blueprints and domain boundaries.
   - `ROADMAP.md`: Strategic product milestones and sequencing.
   - `RUNBOOK.md` / `OPERATIONS.md`: Operational SRE manuals and rollback procedures.
   - `STYLE.md` / `STYLEGUIDE.md`: Repository-specific code style conventions.
   - If detected, record these files for linkage in `PROMPTKIT.md`. If absent, silently continue with zero warnings.
   - Existing authoritative goal documents stay authoritative and read-only: when the human confirms an existing roadmap, strategy, specification, or policy as the source of a goal, record only a stable path/section reference (never copy its content or edit it).
   - Existing authoritative principle documents stay authoritative and read-only: a human-confirmed policy source uses `policy: <project-relative path>#<anchor>`, and a confirmed decision uses `DECISION-<spec-slug>-<nnn>` in a Principle Record; preserve the original provenance type, never convert a decision reference to `policy:`, and never copy or edit the source.
   - When a detected document contradicts a confirmed intake decision, record one divergence row per contradiction in the Intake Record (`protocols/discovery-intake.md` §G, *Host Documentation Divergence*): document path, one-based line number, decision ID, precedence, who designated that precedence, owner, and next action. Default the precedence to `unresolved`; record `host-doc-authority` or `decision-authority` only from an explicit human designation. Never edit the detected document, and never emit a precedence claim that cites no source.

6. **Environment & Configuration Validation**:
   Passively detect configuration schema files (`.env.example`, `env.ts`, `t3-env`, `pydantic-settings`). For fail-fast boot validation and client vs. server secret isolation patterns, see `docs/recipes/env-validation.md`.

7. **End-of-Phase-2 Findings Summary (single pre-write authorization artifact)**:
   Present a concise findings summary in the conversation — detected manifests and tooling, extracted commands (marked *unverified until executed*), architecture/boundary patterns, data, auth, and API conventions, standard root documentation, and environment-config observations — then halt for explicit human confirmation of that summary before any Phase 3 managed-artifact write. This summary is the only artifact Phase 3 confirmation covers; the Executive Architecture Scorecard stays a Phase 4 deliverable and is never the pre-write precondition. Include every recorded divergence row (document, line, decision, precedence, designation) so the human can designate precedence in the Intake Record (`docs/specs/`) before any managed-artifact write.

---

### Phase 3: Profile & Guardrail Generation

> [!TIP]
> **Profile Selection — Visual Decision (2+1 Modes):** PromptKit OS now ships with 2 official + 1 experimental profiles. For onboarding, you MUST use native interactive selection tools (e.g. `ask_question` / prompt picker) to let the developer choose visually, not just via flags. This is the agent-level equivalent of the shell TTY picker in `init.sh`.

1. **Profile Selection via Native Interactive Tools (Visual Decision):**
   - Check `PROMPTKIT.md` for existing `profile: lite|balanced|turbo` line. If present, respect it and skip prompt.
   - If missing and running in interactive host (Claude Code, Cursor, OpenCode, etc.), invoke native selection tool as final action of Phase 2 / first action of Phase 3:
      ```
      ask_question:
        question: "Choose PromptKit OS profile for this project"
        header: "Profile"
        options:
          - label: "Lite (Recommended for new users)"
            description: "6 utility workflows (route, debug, commit, checkpoint, sync, profile), 80% of value, fastest onboarding, fits the <1,500 tok lite budget"
          - label: "Balanced (default for teams/production)"
            description: "Full 26-workflow set, Level 0-3 adaptive ceremony, teams/production, default"
         - label: "Turbo (Experimental)"
           description: "Balanced + parallel subagent waves, up to ~2x measured token cost, still requires human L3 approval, needs --experimental acknowledgement"
       multiSelect: false
     ```
   - Hosts without `ask_question` support: fallback to `> [!TIP] ### 💡 Choose profile (Type number & Enter):` with Option 1 prefixed `(Recommended)` and Option 2 as default. Include explicit hint: `👉 Reply: Type '1' for Lite (Recommended for new users), '2' for Balanced (default), or '3' for Turbo`.
   - If developer chooses Turbo, run the advisory suitability check first (sequential or dependency-ordered work pays the experimental cost with **zero benefit on sequential work** — evidence source: `docs/recipes/auto-waves-preflight-checklist.md`), then require explicit experimental acknowledgement: second confirmation `Acknowledge Turbo experimental cost (up to ~2x measured tokens) and that human approval still required for L3? [y/N]`. The suitability answer is advisory and never blocks an explicit Turbo choice.
   - Store choice as machine-readable `profile: lite|balanced|turbo` in `PROMPTKIT.md` (both human section `## 0. PromptKit OS Profile` and bottom `profile:` line) so future sessions don't re-ask.
    - Non-interactive / CI: respect flags passed to `init.sh` (`--lite`, `--balanced`, `--turbo --experimental`) or to `init.ps1` (`-Lite`, `-Balanced`, `-Turbo -Experimental` — PowerShell switches, not `--` tokens), or `PROMPTKIT.md` existing profile, or default to `balanced`. When `PROMPTKIT_NO_INTERACTIVE=1` is set, skip any picker (this agent-level prompt and the shell-level TTY picker in `init.sh` / `init.ps1`) and apply flags/default only.

1b. **Task Tracker Selection via Native Interactive Tools (Visual Decision):**
    - Check `PROMPTKIT.md` for existing `tracking: local|github|jira|linear` line. If present, respect it and skip prompt.
    - If missing and running in interactive host, invoke native selection tool immediately after profile selection:
      ```
      ask_question:
        question: "Where should PromptKit tasks live for this project?"
        header: "Tracker"
        options:
          - label: "Local Markdown (Recommended for solo / offline)"
            description: "Writes docs/tasks/*.md + docs/STATE.md only, offline, import to GitHub/Jira later, reversible"
          - label: "GitHub Issues"
            description: "Selects GitHub as the tracker; issue creation remains proposal-only until explicit human authorization, needs gh auth + labels, reversible"
          - label: "Jira"
            description: "Formats to Jira schema, manual import / copy-paste, no auto-push, needs project key"
          - label: "Linear"
            description: "Formats to Linear schema, manual import / copy-paste, no auto-push, needs project key"
        multiSelect: false
      ```
    - Hosts without `ask_question` support: fallback to `> [!TIP] ### 💡 Choose tracker (Type number & Enter):` with Option 1 prefixed `(Recommended)`. Include explicit hint: `👉 Reply: Type '1' for Local Markdown (Recommended), '2' for GitHub Issues, etc`. A single-number reply records the selected tracker only; it does not authorize creating remote issues or changing repository configuration.
    - Store choice as machine-readable `tracking: local|github|jira|linear` in `PROMPTKIT.md` (Section 5 + bottom machine line) so future sessions don't re-ask.
    - Non-interactive / CI: respect `--tracking=<value>` (`init.sh`) / `-Tracking <value>` (`init.ps1`), or existing `tracking:` line, or default to `local`. When `PROMPTKIT_NO_INTERACTIVE=1` is set, skip picker and apply flags/default only.

2. **Auto-Populate or Update `PROMPTKIT.md`**:
   - **When `./PROMPTKIT.md` does not exist**: Copy `<kit>/templates/project-profile-template.md` to `./PROMPTKIT.md` and populate all sections using findings from Phases 1 and 2. Fill §8 and §9 only from human-approved Goal and Principle Records captured through explicit human approval in existing workflows; otherwise keep each template's compact empty non-authoritative placeholder untouched and never add a populated goal entry. No new onboarding question or slot.
   - **When `./PROMPTKIT.md` already exists (Brownfield)**: Update detected fields (toolchain commands, monorepo topology, missing machine-readable `tracking:`, `size:`, or `intake-status:` lines) while **strictly preserving all existing user-written rules, architectural invariants, custom notes, and human overrides**. If detected commands or topology conflict with explicit human overrides, **human overrides take precedence**. If `size:` or `intake-status:` are already set to confirmed values, **strictly preserves existing confirmed values**; only fill missing or placeholder fields. Never overwrite an existing `PROMPTKIT.md` with a blank template. Do not add or migrate §8 merely because the template has it; leave existing goal entries and legacy profiles without §8 valid and unchanged, and never populate §8 automatically or from an unapproved candidate. Apply the same rule to §9: never add, migrate, or auto-populate it; legacy §9-less profiles remain valid, and adding §9 requires an explicitly authorized profile edit.
   - Project Name inferred from directory or manifest `name`.
   - Active commands configured to the exact detected package manager and runner scripts (labeled as discovered/unverified until executed under a quality gate).
   - If monorepo detected, populate Section 4 (`Monorepo & Workspace Topology`) with the mapped workspace manager, package table, filtered command conventions (`pnpm --filter <pkg>`, `turbo run <cmd> --filter=<pkg>`), and boundary guardrails. If single-package repo, set Section 4 to `N/A (Standalone Repository)`.
   - Document paths set to standard defaults (`docs/specs/`, `docs/tasks/`, `docs/data/`, etc.) and link any detected root documentation (`ARCHITECTURE.md`, `ROADMAP.md`, `RUNBOOK.md`, `STYLE.md`).
   - When the Intake Record holds host-document divergence rows, add one pointer line under *Standard Root Documentation* naming the Intake Record path, the row count, and the `DIVERGENCE-*` IDs. That pointer carries the source; a precedence claim without a source reference is not policy.
   - Task tracking system recorded in Section 5 from Step 1b picker (`Local Markdown (docs/tasks/)` default, or `GitHub Issues` / `Jira` / `Linear`). Jira/Linear are manual import / copy-paste with no auto-push; Local Task Record at `docs/tasks/<task-id>.md` remains authoritative and board status is a projection only.
   - Tailored architectural invariants added (e.g. strict TypeScript, zero loose casting, database check constraints, RLS enforcement), preserving existing custom invariants.
   - Ensure `## 0. PromptKit OS Profile` section exists with chosen profile (`lite|balanced|turbo`), machine-readable `profile:` line, and machine-readable `tracking: local|github|jira|linear` line at bottom for agent parsing (from Steps 1 and 1b).
   - Write the machine-readable `size: small|medium|large` and `intake-status: unanswered|partial|legacy-partial|complete` lines below `profile:`: greenfield copies them from the Phase 0 Intake Record (`complete` when closed); brownfield **strictly preserves existing confirmed values** (never overwriting a human-confirmed `size:` or completed `intake-status:`). If `size:` or `intake-status:` is absent or unset, write best-effort estimated `size:` and initialize `intake-status: legacy-partial` (never `complete` — an initial passive scan cannot answer intent slots).
   - When the Intake Record has Goal Records, project each human-approved goal into §8 using only its Goal ID, Scope, stable Source reference, and optional concise Observable Success Signal. Do not copy the Intended Outcome, Baseline, Target / Direction, or Measurement / Evidence from the Goal Record or authoritative source into §8; unknown baselines, targets, and measurements stay `unknown` in the canonical Goal Record or authoritative source. If no approved Goal Record exists, leave the template's compact empty placeholder untouched and add no goal entry.
   - With Principle Records, project only active, human-approved principles with verified canonical provenance into §9 using only Principle ID, Scope, stable Source reference (`DECISION-*` for confirmed decisions, `policy: <project-relative path>#<anchor>` for policy sources), and optional concise Statement. Exclude superseded records while preserving their records and historical identity; never reintroduce them as active guidance, and surface stale projections for reconciliation only through authorized edits. Never copy Rationale, Conflict Handling, or Approval Evidence; surface missing, stale, superseded, or conflicting references in an existing record or the response; never reconstruct by assumption or edit `PROMPTKIT.md` silently — reconciliation needs an authorized edit from verified source or explicit human correction. If none exist, keep the placeholder; add no principle question, slot, round, or automatic promotion.

3. **Auto-Populate or Preserve `DESIGN.md` (If Frontend Surfaces Exist)**:
   If UI components are detected (`.tsx`, `.jsx`, `.vue`, `.svelte`):
   - **When `./DESIGN.md` already exists**: Strictly preserve existing design tokens, themes, brand assets, and custom styling rules; **never overwrite an existing `DESIGN.md` without explicit human confirmation**.
   - **When `./DESIGN.md` does not exist**:
     - Inspect styling configurations: `tailwind.config.*`, `globals.css`, `components.json` (Shadcn UI).
     - Extract primary brand colors, font families, base radius (`rounded-md`), and typography tokens.
     - Scaffold `./DESIGN.md` incorporating PromptKit OS anti-slop directives and detected tokens.

4. **Auto-Populate `docs/STATE.md` (Living Project Tracker — Initialization-Only)**:
   `docs/STATE.md` is pre-seeded by `init.sh` / `init.ps1` from `templates/state-tracker-template.md` (or copied from the template if missing). During onboarding, `pk:onboard` obeys the State Mutation Contract in `workflows/checkpoint.md` as an **initialization-only** writer: it may seed §§2/8/9 and stage §4A candidates, and must preserve all 9 canonical sections intact (never truncate or drop Sections 8 and 9). Subsequent mutations follow the contract's section owners (`pk:tasks`/`pk:checkpoint`):
   - Populate project name, current branch, and active status (Section 2).
   - If monorepo, set initial Target Workspace / Package in Section 3 (`Active Working Set`) — initialization only; later Section 3 mutations belong to `pk:checkpoint`/`pk:tasks`.
   - Record existing documented policies and explicitly human-approved rules in Section 4 with source references. Stage manifest-derived observations and inferred rules in Section 4A (`Candidate Learnings`) with status `pending`; they are not locked invariants.
   - Never write host-document divergence rows into `docs/STATE.md`; the Intake Record owns them. A precedence statement about a detected project document belongs in Section 4 only when a human approved it and it cites its `DIVERGENCE-*` row or policy path; otherwise it stays in Section 4A as a pending candidate.
   - Seed Section 8 (`Session Continuity Log`) with an initial onboarding entry:
     `| YYYY-MM-DD | Assistant (pk:onboard) | Project Intake (Greenfield or Brownfield) | Generated PROMPTKIT.md and initialized docs/STATE.md |`
   - Preserve Section 9 (`Session Spend Ledger`) with its starting placeholder table ready for subsequent `pk:checkpoint` spend tracking.

---

### Phase 4: Architecture Health Scorecard & Backlog Ingestion

1. **Emit Executive Architecture Scorecard**:
   Present the developer with a concise summary table in the conversation:
   - **Stack & Tooling**: Confirmed runtime, framework, ORM, and test runners.
   - **Task Tracking System**: Confirmed task lifecycle backend from Step 1b (`tracking: local|github|jira|linear`). Jira/Linear are manual import with no auto-push.
   - **Active MCP Capabilities**: Catalog detected Model Context Protocol servers (e.g. GitHub MCP, Postgres MCP, Linear) or record `N/A (Standard CLI Fallback)`. This step is non-blocking advise only — the agent cannot enable MCP; the human configures it in-host. Relevant MCP capabilities may be recommended when supported by the detected project and host (e.g. tracker=github → `github-mcp-server`; `pk:data` planned → `postgres-mcp` read-only; frontend → `playwright`). Always add fallback line: `No MCP? Zero errors — falls back to gh CLI + markdown.` Store in `PROMPTKIT.md §5`. Alongside detected state, record intended MCP (`intended: <servers or CLI-only>`) so a later enablement is a planned change, not silent drift.
   - **Existing System Documentation**: Catalog detected standard root documentation (`ARCHITECTURE.md`, `ROADMAP.md`, `RUNBOOK.md`, `STYLE.md`) or record `N/A (None Detected)`.
   - **Host Documentation Divergence**: Report the Intake Record row count and the precedence state of each row (`unresolved` unless a human designated it).
   - **Architectural Strengths** (examples of evidence to report): High test coverage, strict typing, clean modular boundaries.
   - **Vulnerabilities & Missing Seams** (examples of evidence to report): Zero integration tests, unindexed foreign keys, loose `any` types, missing error boundaries.

2. **Technical Debt Indexing (Optional Backlog Scaffolding)**:
   Search for existing codebase debt markers:
   - `git grep -in "TODO:"` or `git grep -in "FIXME:"`.
   - Unmigrated database drafts or missing test suites.
   - Offer to run `pk:tasks` to structure high-priority debt items into atomic task cards in `docs/tasks/`.
   - Record discovered debt tasks in `docs/STATE.md` under initial remediation items (initialization-only; later remediation tracking follows the State Mutation Contract).

3. **Invariant Handoff (Sync to STATE.md)**:
   Copy existing documented policies into Section 4 (`Locked Technical Invariants`) with their sources. New inferred rules and manifest observations belong only in Section 4A (`Candidate Learnings`) with status `pending`. Promote them only after recording explicit human approval, approver, date, decision evidence, and destination under `protocols/context-sync.md` §3.1; a human-stated tentative idea is not approval.

4. **Announce Ready State**:
   Confirm that `./PROMPTKIT.md` and `./docs/STATE.md` are active and suggest the immediate next workflow:
   - Use `pk:plan` for upcoming new features.
   - Use `pk:tasks` to break down existing backlog items.
   - Use `pk:debug` for active defects.

---

## Completion Criteria
- Greenfield: bounded intake closed with a recorded `close_reason`; `size:` and `intake-status:` written to `PROMPTKIT.md`; unanswered slots carry owned `ASSUMPTION-*` entries.
- Manifests and scripts inspected; package manager verified.
- `./PROMPTKIT.md` populated with non-generic project commands discovered from manifests (labeled as discovered/unverified until executed under a quality gate); existing human rules and invariants preserved. Approved goals, when any, are projected into §8 as a compact non-authoritative reference only (Goal ID, scope, source, optional concise observable success signal); unknown measures remain explicit in the canonical Goal Record.
- `./DESIGN.md` generated or preserved (skipped if no frontend surfaces exist with explicit rationale).
- `./docs/STATE.md` initialized with project baseline and active branch.
- **Invariant Handoff**: Human-stated rules persisted to `docs/STATE.md` Section 4; manifest-derived observations staged as pending Candidate Learnings per the memory-vs-policy boundary.
- Executive Architecture Scorecard delivered to developer.
- Host-document contradictions recorded as Intake Record divergence rows (`DIVERGENCE-*`) with a designated precedence and an accountable next action; the detected document left byte-identical.
- Workspace ready for immediate `pk:` workflow pairing.
