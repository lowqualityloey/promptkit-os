# Project Architectural Profile (`PROMPTKIT.md`)

> **Instructions for AI**: Read this file during every session. Adhere strictly to the project domain boundaries, commands, documentation targets, and non-negotiable architectural rules defined below. Placeholders marked `[e.g. ...]` are **intake questions, not defaults**: when a value is unknown, report it to the user via the bounded intake (`protocols/discovery-intake.md`) instead of inventing a value.

## 0. PromptKit OS Profile
- **Profile**: `balanced` (options: `lite` | `balanced` | `turbo` experimental)
- **Profile written**: [YYYY-MM-DD]
- **Engine**: `<kit>` (resolved kit root: `.promptkit/` recommended, `promptkit/` supported; may be external to this repository, or `not installed` when the engine is absent)
- **Description**:
  - `lite`: 6 utility workflows (route, debug, commit, checkpoint, sync, profile) <1,500 tok, 80% value — onboarding
  - `balanced`: the full 26-workflow set, Level 0-3 adaptive ceremony (default) — teams, production
  - `turbo`: experimental, Balanced + parallel write waves, up to ~2x measured token cost, still requires human L3 approval
- **Preset**: `standard` (default) or `solo-fast` — Solo/Fast bundles the five-command loop, concise routine telemetry and Level 2 Lite records; it never relaxes the push/PR, destructive-operation or Level 3 human-approval gates
- **Upgrade Path**: From your resolved kit root, run `./init.sh --balanced` for full, `--lite` for minimal, `--turbo --experimental` for parallel waves — or switch in-session with `pk:profile`

profile: balanced

status-cards: on
> `status-cards: on` (default) emits three compact Markdown status lines on completion and never a box; genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts always render as borderless `clean` callouts across all profiles, while advisory `NEXT STEPS` respect `card-style:`. `off` suppresses the routine lines only — halts still fire. A missing line means `on`.

state-guard: lines=500 tokens=6000 commits=25
> `state-guard:` caps `docs/STATE.md` before `pk:checkpoint` offers archival: line count, measured tokens (`(bytes + 2) / 4`), and commits since its last change. `pk:doctor` reports the same thresholds as its `state-freshness` row. Missing values fall back to the defaults shown; `off` disables the guard.

preset: standard
> `preset: standard` (default) runs the full ceremony surface. `solo-fast` — a solo maintainer on a small repository — keeps routine progress on concise Markdown lines with halt callouts reserved for ACTION REQUIRED and BLOCKED, and drives the five-command loop (`pk:plan`, `pk:auto`, `pk:review`, `pk:commit`, `pk:checkpoint`). A preset never relaxes a hard gate: push, PR, destructive operations, and Level 3 work still require explicit human approval. A missing line means `standard`.

card-style: clean
> `card-style: clean` (default) renders advisory `NEXT STEPS` and genuine halts as borderless CommonMark — a `---` divider plus a `>` blockquote with a bold label and reply hint — so no alert tokens leak as literal text. `gfm` (opt-in GitHub `[!TIP]` alerts) and `framed` (opt-in open-right CLI boxes `╔═` / `╚═`, no right wall) apply to advisory `NEXT STEPS` and non-halt advisory callouts; genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts remain borderless `clean` across all profiles. `markdown` is a deprecated alias for `gfm`; `off` disables decorative framing while preserving halt text.

ai-attribution: host-default
> `ai-attribution: host-default` (default, and the behavior when the line is missing) leaves attribution to the host harness. `off` instructs PromptKit to omit unsolicited AI co-author trailers, generated-by signatures, and promotional footers from newly prepared commit messages and PR/issue bodies — while preserving legitimate human co-authors, authorship identity, required notices, and repository-mandated disclosures. A conflict between `off` and a required notice is surfaced, never silently resolved. This preference is a PromptKit policy instruction only: it cannot override higher-priority harness instructions, and it does not control publication paths PromptKit does not manage.

size: [small | medium | large]
intake-status: [unanswered | partial | legacy-partial | complete]
intake-record: [docs/specs/YYYY-MM-DD-intake-<project>.md]
verify-surface: [none | path/to/verify]
> `size:` and `intake-status:` are written by `pk:onboard` (greenfield Phase 0 interview, or a brownfield estimate marked `legacy-partial` when fields predate intake). `unanswered` or `partial` instructs `pk:plan` Step 0 to run the bounded intake in `protocols/discovery-intake.md` before proposing architecture. Never guess these values.
> `verify-surface:` names the preferred done-gate target recorded by `workflows/verify-bootstrap.md` Phase 4 — the `verify/` surface that `pk:ship` / `pk:fix` / `pk:review` gates prefer when present. `none` (default) leaves gates on their standard oracles. Never guess this value.
> `Profile written:` records when this profile was authored. It is profile-authoring provenance, not an engine-installation timestamp, and it must never be guessed. The date does not establish installation status: the profile remains valid when the engine is external to or absent from this repository. An existing valid date is preserved when the installer reruns; a rerun does not restamp it. During migration, a legacy `Installed` date is retained rather than replaced with today's date. The field does not track an exact last-modified time. Engine identity and version provenance are separate: the resolved kit root in `Engine:`, the installer's `Engine: <ver> (<sha>)` directive stamp, and the `Engine Version` row in `docs/STATE.md`.
> `intake-record:` is the project-relative path to the Intake Record (`protocols/discovery-intake.md` §G). A missing line is valid for profiles created before this field existed; a completed intake should reference an existing record. Never guess this value.

---

## 1. Project Overview & Domain
- **Project Name**: [e.g. Acme Dashboard]
- **Domain / Purpose**: [e.g. Multi-tenant B2B analytics platform for logistics tracking]
- **Primary Users**: [e.g. Fleet operators, dispatch managers]

---

## 2. Active Technology Stack
- **Language & Runtime**: [e.g. TypeScript (Strict), Node.js v22]
- **Frontend Framework**: [e.g. Next.js 15 (App Router), React 19]
- **Styling & Design System**: [e.g. Tailwind CSS v4, Radix UI Primitives, Lucide Icons]
- **State & Data Fetching**: [e.g. TanStack Query v5, Server Actions]
- **Backend & Database**: [e.g. PostgreSQL 16, Drizzle ORM]
- **Testing**: [e.g. Vitest (Unit), Playwright (E2E)]

> Pin the runtime version from the **project's** version source (`.nvmrc`, `.node-version`, `package.json#engines`, `go.mod`, `rust-toolchain.toml`, `.python-version`) — never from the agent shell's global `node -v`.

---

## 3. Project Commands & Evidence-Gated Verification
PromptKit OS enforces Evidence-Gated Verification. Every completion claim requires executed evidence matching the task ceremony level. The `pnpm` commands below are examples — replace them with the project's native commands once `pk:onboard` observes the host stack:
- **Fast Tier (Level 0/1)**: `pnpm tsc --noEmit` [or cargo check / ruff check . / flutter analyze]
- **Required Tier (Level 1/2)**: `pnpm test` [or cargo test / pytest / go test -race ./...]
- **Extended Tier (Level 2/3)**: `pnpm test:e2e && pnpm lint` [or cargo clippy -- -D warnings / mypy]
- **Isolated Verification (Optional)**: `env -u PROJECT_ENV_VAR TZ=UTC pnpm test` [Bash; or `$env:TZ='UTC'; Remove-Item Env:PROJECT_ENV_VAR -ErrorAction SilentlyContinue; pnpm test` in PowerShell] — declare only variables this project owns, and never hardcode another repository's variable names.
- **Cross-OS Execution Bridge (Optional)**: `N/A` [e.g. wsl bash -c "<command>" when host agent runs on Windows and code runs in WSL]

### 3a. Active Stack Playbooks (JIT Loaded)
> Candidate manifests detected by `pk:onboard` map to bounded playbooks in `docs/stacks/`. Loaded strictly just-in-time; never loaded all at once.
- **Active Playbooks**: `[e.g. docs/stacks/fullstack-nextjs.md, docs/stacks/database-turso.md | N/A]`

- **Standard Commands** (replace with native commands once the stack is known):
  - **Install**: [e.g. `pnpm install`]
  - **Dev Server**: [e.g. `pnpm dev`]

---

## 4. Monorepo & Workspace Topology (If Applicable)
> Set to `N/A (Standalone Repository)` if not operating within a multi-package monorepo.

- **Workspace Manager**: [e.g. Turborepo, pnpm workspaces, Nx, Bun workspaces, or N/A]
- **Package Graph & Directory Map**:
  - `apps/web`: Next.js frontend application (`@repo/web`)
  - `apps/api`: Backend API service (`@repo/api`)
  - `packages/db`: Database client, migrations, and Drizzle/Prisma schemas (`@repo/db`)
  - `packages/ui`: Shared design system and Tailwind components (`@repo/ui`)
  - `packages/auth`: Shared authentication utilities and session policies (`@repo/auth`)

- **Scoped Workspace Commands (`--filter`)**:
  - **Dev Specific App**: `pnpm --filter web dev` (or `turbo run dev --filter=web`)
  - **Test Specific Package**: `pnpm --filter @repo/db test` (or `turbo run test --filter=@repo/db`)
  - **Typecheck Package**: `pnpm --filter web typecheck`
  - **Build Specific Target**: `pnpm --filter web build` (or `turbo run build --filter=web...`)

- **Strict Architectural Import Boundaries**:
  - [ ] **Presentation Isolation**: `packages/ui` must never import from application targets (`apps/*`) or server-only packages (`packages/db`).
  - [ ] **Client / Server Boundary**: Client components in `apps/web` (`"use client"`) must never import directly from `@repo/db` or internal server secrets.
  - [ ] **Public Package Exports Only**: Never reach across workspace boundaries using relative deep paths (for example `../../packages/db/src/internal.ts`). Always consume packages through exports declared in their `package.json` (`@repo/db`).
  - [ ] **Workspace Protocol**: Inter-package dependencies must declare explicit workspace protocols in `package.json` (e.g. `"@repo/ui": "workspace:*"`).

---

## 5. Active MCP Capabilities (Optional)
> Record detected or configured Model Context Protocol (MCP) servers (via Docker Desktop MCP, stdio `npx`, or native client configs). PromptKit OS follows a **Progressive Enhancement** model: MCP tools serve as optional accelerators. When available, assistants prioritize native MCP tool calls; when unavailable, assistants seamlessly fall back to structured Markdown and terminal CLI commands with zero errors.

- **Reasoning / Scratchpad MCP**: [e.g. `sequential-thinking` (`@modelcontextprotocol/server-sequential-thinking`) for `pk:debug` hypothesis branching & `pk:plan` tradeoffs | N/A]
- **Documentation / Web Reader MCP**: [e.g. `fetch` (`@modelcontextprotocol/server-fetch`) or Jina reader for clean primary doc lookups | N/A]
- **Task Tracking System**: [Local Markdown (docs/tasks/ + docs/STATE.md) | GitHub Issues | Jira (manual import, no auto-push) | Linear (manual import, no auto-push)]
- **Task Tracking Selector (machine-readable)**: `tracking: local` (options: `local|github|jira|linear`; Jira/Linear = manual import, board is projection only, Local Task Record authoritative)
- **GitHub MCP**: [e.g. `github-mcp-server` for PR creation, issue reading, commit search | N/A]
- **Database MCP**: [e.g. `postgres-mcp` or `sqlite-mcp` for read-only schema discovery & `pk:data` checks | N/A]
- **Browser / UI MCP**: [e.g. `playwright` for `pk:design` visual and E2E verification | N/A]
- **Execution Precedence**: Native MCP Tools → Native IDE Search/Edit Tools → Terminal CLI Commands → Structured Markdown Fallback

### 5a. LSP Capabilities (Optional)
> Record detected language-server capabilities for range-accurate diagnostics (`file:line:col`) consumed by `pk:review`. Progressive Enhancement applies: LSP is an optional accelerator, disabled by default, with zero token overhead for Lite-profile users. When unavailable, assistants fall back to the Section 3 typecheck/lint commands with zero errors. The assistant never starts or enables a language server; humans configure in-host.

- **LSP Enabled**: [false (default) | true | not measured]
- **LSP Servers**: [e.g. `tsserver`, `pyright`, `rust-analyzer` | none]
- **Evidence Source**: [lsp-mcp | tsc-cli | not measured]

---

## 6. Documentation & Artifact Storage Paths
All artifacts generated by PromptKit workflows must be saved to these host project paths:
- **Architectural Decision Records (ADRs)**: `docs/adrs/`
- **Technical RFC Specs**: `docs/specs/`
- **Incident Post-Mortems (RCAs)**: `docs/rca/`
- **Technical Spikes & Benchmarks**: `docs/spikes/`
- **Design Tokens & UI Specs**: `docs/design/`
- **Data Models & Schemas**: `docs/data/`
- **Authentication & RBAC Matrices**: `docs/auth/`
- **API Contracts & Envelopes**: `docs/api/`
- **Test Strategy & Plans**: `docs/tests/`
- **Release Checklists & Reports**: `docs/releases/`
- **Task Records (Task Breakdowns)**: `docs/tasks/`
- **State Tracker**: `docs/STATE.md`

### Standard Root Documentation (Optional / Detected)
> Pre-existing repository documentation detected during `pk:onboard` or `context-sync`. PromptKit respects these as authoritative references. Set to `N/A` if not present. When a detected document contradicts a confirmed decision, the Intake Record owns one divergence row per contradiction (`protocols/discovery-intake.md` §G); this section links that record and never states a precedence claim without a source reference. The precedence value lives in the divergence row, not in this projection.
- **Architecture Blueprint**: [e.g. `./ARCHITECTURE.md` or N/A]
- **Strategic Roadmap**: [e.g. `./ROADMAP.md` or N/A]
- **Operations Runbook**: [e.g. `./RUNBOOK.md` or `./OPERATIONS.md` or N/A]
- **Code Style Guide**: [e.g. `./STYLE.md` or `./STYLEGUIDE.md` or N/A]
- **Host Documentation Divergence**: [e.g. `docs/specs/YYYY-MM-DD-intake-<project>.md` (1 row: `DIVERGENCE-<spec-slug>-001`) or N/A]

---

## 7. Non-Negotiable Architecture Rules & Guardrails (scope each item to the applicable stack; mark `N/A - <reason>` where not applicable)

> **Provenance**: every seeded item below is a **derived PromptKit baseline**, not a human-approved decision. An item becomes project policy only when its `Source:` tail cites a `DECISION-<spec-slug>-<nnn>` ID or an explicit policy path; keep the tail accurate when editing. An unchecked `[ ]` item is a proposal, never accepted policy.

- [ ] **Zero `any` / Loose Casting** (TypeScript projects): Strict TypeScript at all times. Use native validation (e.g. Zod/Valibot for TypeScript) for boundary parsing; otherwise `N/A - <reason>`. — Source: derived PromptKit baseline
- [ ] **No Business Logic in UI** (projects with a UI layer): Presentation components only render props and dispatch intents; business logic lives in domain hooks or service layers; otherwise `N/A - <reason>`. — Source: derived PromptKit baseline
- [ ] **Database Invariants First** (projects with a relational database): Foreign keys, unique constraints, and check constraints live in the database schema, not just application code; otherwise `N/A - <reason>`. — Source: derived PromptKit baseline
- [ ] **WCAG 2.2 AA Compliance** (projects with a user-facing UI): All interactive elements must support keyboard navigation, visible focus rings, and proper ARIA labels; otherwise `N/A - <reason>`. — Source: derived PromptKit baseline
- [ ] **Deterministic Error Handling**: No silent `catch {}` blocks. Use typed `Result<T, E>` or centralized error boundaries. — Source: derived PromptKit baseline
- [ ] **Anti-Slop & Structured Scannable Output**: Output all status updates, plans, and diffs in structured scannable markdown (tables, checklists, short bullets). Prohibit long narrative conversational essays. — Source: derived PromptKit baseline
- [ ] **Absolute Secret Hygiene & `.env.example`**: Never paste, expose, or request secrets, API keys, or credentials in chat. Maintain `.env.example` with placeholder keys and instruct developers to manage `.env` locally. — Source: derived PromptKit baseline
- [ ] **Context Window Reset Threshold (~30 Turns)**: When conversation approaches ~30 turns or high token saturation, run `pk:checkpoint` to synchronize `docs/STATE.md` and recommend continuing in a fresh session via `pk:route`. — Source: derived PromptKit baseline
- [ ] **Standardized Human Action Callouts**: When terminating a turn that requires user decision, approval, or local action (e.g. merging PR, editing `.env`), terminate with a borderless `clean` halting callout (`protocols/telemetry-cards.md`) styled as `🛑 ACTION REQUIRED`. If blocked, terminate with a borderless `clean` `🚫 BLOCKED` halting callout. — Source: derived PromptKit baseline
- [ ] **Strict Milestone Git Boundaries**: Never start a new milestone or major task phase carrying this task's own uncommitted changes (pre-existing dirt — including fresh `init.sh` scaffold output — is surfaced and recommended for commit, never a stall reason). Upon completing a milestone, run test verification, ask the human to explicitly invoke user-only `pk:commit` for atomic staging (or rely on a literal `pk:auto --until pr` / `--full` run within its declared boundary), update `docs/STATE.md`, and obtain human confirmation with a borderless `clean` halting callout (`protocols/telemetry-cards.md`) before proceeding. — Source: derived PromptKit baseline
<!-- Optional: Uncomment if using GitHub Issues or external issue tracker -->
<!-- - [ ] **Issue Tracker Synchronization**: Decompose all feature milestones and bugs into atomic issues with Gherkin AC via `pk:tasks` before active coding. Commits must reference issue IDs (`Closes #N`). -->

---

## 8. Project Goals & Subsystem Objectives (Optional)

<!-- Non-authoritative projection — compact empty placeholder.
     Leave this section empty unless a human-approved goal exists.
     Approved goals stay owned by their Goal Record (protocols/discovery-intake.md §G) or an existing authoritative source.
     Project only: Goal ID | Scope | Source | Observable Success Signal (optional). Never copy authoritative content.
     Goals guide decisions; they never authorize actions, widen scope, override constraints, or bypass evidence.
     Legacy profiles without this section remain valid. Never add an agent-proposed or unapproved candidate goal. -->

---

## 9. Engineering Decision Principles (Optional)

<!-- Non-authoritative compact placeholder: keep empty unless a human-approved principle exists; project only Principle ID | Scope | Source | optional concise Statement; never seed unapproved candidates; legacy profiles remain valid. Never reconstruct approved content or edit silently; reconcile only by authorized edit from verified source or explicit human correction. Rules: protocols/discovery-intake.md §G. -->

tracking: local
