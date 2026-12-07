# Project Architectural Profile (`PROMPTKIT.md`)

> **Instructions for AI**: Read this file during every session. Adhere strictly to the project domain boundaries, commands, documentation targets, and non-negotiable architectural rules defined below.
>
> **Scope note**: This file describes the `promptkit-os` repository itself for contributors. It is installed to `.promptkit/PROMPTKIT.md` in consumer projects and never overrides a consumer's own `./PROMPTKIT.md`.

## 0. PromptKit OS Profile
- **Profile**: `balanced` (options: `lite` | `balanced` | `turbo` experimental)
- **Description**:
  - `lite`: 6 utility workflows (route, debug, commit, checkpoint, sync, profile) <1,500 tok, 80% value — onboarding
  - `balanced`: the full 26-workflow set, Level 0-3 adaptive ceremony (default) — teams, production
  - `turbo`: experimental, Balanced + parallel write waves, up to ~2x measured token cost, still requires human L3 approval
- **Preset**: `standard` (default) or `solo-fast` — Solo/Fast bundles the five-command loop, concise routine telemetry and Level 2 Lite records; it never relaxes the push/PR, destructive-operation or Level 3 human-approval gates
- **Upgrade Path**: Run `.promptkit/init.sh --balanced` for full, `--lite` for minimal, `--turbo --experimental` for parallel write waves — or switch in-session with `pk:profile`

profile: balanced

status-cards: on
> `status-cards: on` (default) emits three compact Markdown bullet lines on completion and never a box; genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts always render as borderless `clean` callouts across all profiles, while advisory `NEXT STEPS` respect `card-style:`. `off` suppresses the routine lines only — halts still fire. A missing line means `on`.

state-guard: lines=500 tokens=6000 commits=25
> `state-guard:` caps `docs/STATE.md` before `pk:checkpoint` offers archival: line count, measured tokens (`(bytes + 2) / 4`), and commits since its last change. `pk:doctor` reports the same thresholds as its `state-freshness` row. Missing values fall back to the defaults shown; `off` disables the guard.

card-style: clean
> `card-style: clean` (default) renders advisory `NEXT STEPS` and genuine halts as borderless CommonMark — a `---` divider plus a `>` blockquote; `gfm` (`> [!TIP]`) and `framed` (open-right CLI boxes `╔═` / `╚═`) apply to advisory `NEXT STEPS` and non-halt advisory callouts while genuine `🛑ACTION REQUIRED` and `🚫BLOCKED` halts remain borderless `clean` across all profiles; `off` disables decorative framing while preserving halt text.

preset: standard
> `preset: standard` (default) runs the full ceremony surface. `solo-fast` — a solo maintainer on a small repository — keeps routine progress on concise Markdown lines with halt callouts reserved for ACTION REQUIRED and BLOCKED, and drives the five-command loop (`pk:plan`, `pk:auto`, `pk:review`, `pk:commit`, `pk:checkpoint`). A preset never relaxes a hard gate: push, PR, destructive operations, and Level 3 work still require explicit human approval. A missing line means `standard`.

size: medium
intake-status: legacy-partial
> `size:` and `intake-status:` follow `templates/project-profile-template.md`. `legacy-partial` marks this brownfield profile: the fields predate a `pk:onboard` intake. `intake-record:` is validly omitted — no completed intake record exists for this repository.

---

## 1. Project Overview & Domain
- **Project Name**: PromptKit OS
- **Domain / Purpose**: Markdown-native engineering operating system — structured AI-agent workflows, durable project state, and quality gates with zero lock-in
- **Primary Users**: Developers pairing with AI coding agents; PromptKit OS contributors and maintainers

---

## 2. Active Technology Stack
- **Language & Runtime**: Markdown protocols + Bash/PowerShell test and validation scripts (PowerShell 7, Bash 4+)
- **Testing**: Bash/PowerShell fixture and property harnesses under `scripts/tests/`; behavioral contract twins (`run-behavioral-contract-tests.sh` / `.ps1`); offline behavioral-eval self-test
- **Lint & Format**: ShellCheck-style discipline via `bash -n` parse checks; reference-link validation; token-budget gates

---

## 3. Project Commands (Root / Global)
- **Validate references**: `bash scripts/validate-references.sh .`
- **Static token budget (strict)**: `bash scripts/measure-tokens.sh --strict`
- **Per-task token baselines (strict)**: `bash scripts/measure-per-task-tokens.sh --strict`
- **Behavioral contracts**: `bash scripts/tests/run-behavioral-contract-tests.sh`
- **Execution-control self-validation**: `bash scripts/validate-execution-control.sh --root . --strict`
- **Behavioral eval self-test**: `bash scripts/run-behavioral-eval.sh --self-test`
- **Init safety tests**: `bash scripts/tests/run-init-safety-tests.sh`
- **PowerShell twins**: prefix any of the above with `pwsh -NoProfile -File` (e.g. `pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict`)

---

## 4. Monorepo & Workspace Topology (If Applicable)
N/A (Standalone Repository)

---

## 5. Active MCP Capabilities (Optional)
- **Task Tracking System**: Local Markdown (`docs/tasks/` + `docs/STATE.md`); GitHub Issues as projection (manual import for Jira/Linear equivalents — no auto-push)
- **Task Tracking Selector (machine-readable)**: `tracking: local`

---

## 6. Documentation & Artifact Storage Paths
All artifacts generated by PromptKit workflows must be saved to these host project paths:
- **Architectural Decision Records (ADRs)**: `docs/adrs/`
- **Technical RFC Specs**: `docs/specs/`
- **Local Task Records**: `docs/tasks/`
- **Living project state**: `docs/STATE.md` (generated by the installer on project setup; not versioned in this repository)
- **Test Strategy & Plans**: `docs/tests/`
- **Release Checklists & Reports**: `docs/releases/`

### Standard Root Documentation (Optional / Detected)
- **Architecture Blueprint**: `./docs/ARCHITECTURE.md`
- **Strategic Roadmap**: N/A
- **Operations Runbook**: N/A
- **Code Style Guide**: `./CONTRIBUTING.md`
- **Contributor Quickstart**: `./QUICKSTART.md`
- **Engineering Maxims**: `./docs/MAXIMS.md` (quotable invariants, each linked to its canonical source)

---

## 7. Non-Negotiable Architecture Rules & Guardrails
- [ ] **Locked workflow count (ADR 0002)**: 26 workflows. Additions require the ADR 0002 non-overlap gate; removals/retirements follow the same policy.
- [ ] **Token budgets (ADR 0001)**: Balanced directive ≤ 2,500 tok; Lite directive ≤ 1,500 tok. `measure-tokens.sh --strict` and `measure-per-task-tokens.sh --strict` must pass.
- [ ] **Zero-Lock-In**: Pure markdown protocols; no CLI binary, npm dependency, or daemon. No binaries or generated artifacts committed.
- [ ] **Bash/PowerShell twin parity**: Every validation/test script ships as `.sh` + `.ps1` with identical behavior; contract assertions updated in both twins in the same PR.
- [ ] **Atomic Conventional Commits**: One concern per commit; `feat:`/`fix:`/`docs:`/`test:`/`refactor:`/`perf:`/`chore:` per `workflows/commit.md`.
- [ ] **Absolute Secret Hygiene**: Never paste, expose, or request secrets, API keys, or credentials in chat. Run the local harness preflight (`scripts/check-harness-security.sh` / `.ps1`) before installer writes.
- [ ] **Bounded Oracle Gate**: No self-certified green — executed test/build command returning `exit code 0` required; max 2 auto-repair attempts before hard halt.
- [ ] **Reference Integrity**: `validate-references.sh` exits 0 — every internal link resolves.
- [ ] **No synthetic base**: Never derive a comparison base (review fixed point, PR base, changelog range, drift-audit upstream comparison) from a synthetic workspace commit; run `scripts/check-synthetic-base.sh` and return to the carrying branch on refusal. See `docs/MAXIMS.md`.
- [ ] **Context Window Reset Threshold (~30 Turns)**: When conversation approaches ~30 turns or high token saturation, run `pk:checkpoint` to synchronize `docs/STATE.md` and recommend continuing in a fresh session via `pk:route`.

tracking: local
