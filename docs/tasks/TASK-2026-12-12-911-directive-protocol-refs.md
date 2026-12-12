# Task Record: Issue #911 — make protocol references explicit without increasing token footprint

<a id="TASK-2026-12-12-911-directive-protocol-refs"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-12-911-directive-protocol-refs`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/911`
- **Owner / Actor**: `Field Engineer (external coding session)`
- **Execution Scope**: `The promptkit-os checkout on branch docs/911-directive-protocol-refs cut from origin/main 076d200ece68c677c36529f9adab07e83030e768 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, commits, push, pull-request creation, and CI confirmation authorized by the approved plan. Merge, tag, release, deployment, and issue closure require explicit human authorization. Stop before merge.`
- **Status**: `in_progress` (until human review and merge)
- **Created**: `2026-12-12`

## Boundaries
- **Objective**: `Make material shorthand-to-authority mappings explicit in both directive templates with net bytes/tokens less than or equal to current baselines, preserving every governance semantic and behavioral contract assertion.`
- **In Scope**:
  - `templates/agent-directive-template.md`
  - `templates/agent-directive-lite-template.md`
  - `docs/BENCHMARKS.md` (restate at exact implementation commit anchor only)
  - `CHANGELOG.md` (one concise `[Unreleased]` entry)
  - `docs/tasks/TASK-2026-12-12-911-directive-protocol-refs.md` (this record)
  - `scripts/measure-ceremony-overhead.sh` / `.ps1` only if a pinned baseline actually moves (expected: no move)
- **Non-Goals**: `Issues #912, #913, #914, #915 are not touched. No governance semantic, ceremony threshold, or halt/approval boundary change. No directive token cap change. No merge, tag, release, or issue closure.`
- **Starting SHA**: `076d200ece68c677c36529f9adab07e83030e768` (`origin/main` at branch creation; `git rev-parse HEAD` and `git rev-parse origin/main` both returned this value)

## Before Measurements (at starting SHA)
- Balanced `templates/agent-directive-template.md`: `9,532` UTF-8 bytes, `2,383` token-proxy (`bytes/4`, cap `2,425`)
- Lite `templates/agent-directive-lite-template.md`: `5,760` UTF-8 bytes, `1,440` token-proxy (`bytes/4`, cap `1,450`)
- Zero-regression target: Balanced <= 9,532 B / 2,383 tok; Lite <= 5,760 B / 1,440 tok

## Acceptance Criteria
- `AC-911-1`: Type A-D routing/when-to-halt points to `protocols/code-quality-gate.md` in both templates.
- `AC-911-2`: Telemetry cards and `card-style:` formatting points to `protocols/telemetry-cards.md` in both templates (existing pointers verified/normalized).
- `AC-911-3`: Context Economy / progressive zoom points to `protocols/context-economy.md`, and `context-economy` joins the protocol index, in both templates.
- `AC-911-4`: L0-L3 classification points to `workflows/route.md` in both templates.
- `AC-911-5`: Strict token budgets pass with no headroom regression (after <= before bytes/tokens).
- `AC-911-6`: Every new reference resolves in source repo and in installed directive context (`$KIT_DIR_REL/...` via `init.sh`/`init.ps1`); zero dangling paths.
- `AC-911-7`: All pre-existing directive behavioral contract assertions preserved without weakening or deletion.
- `AC-911-8`: `docs/BENCHMARKS.md` restated at exact implementation commit anchor; one `[Unreleased]` CHANGELOG entry; this record kept `in_progress`.

## Pre-Edit Assertion Inventory
Method: `rg -n "agent-directive" scripts/tests/run-behavioral-contract-tests.sh` and the `.ps1` twin at starting SHA `076d200`. Each shell has 64 path-specific lines: 58 direct assert lines plus 6 indirect/other lines (duplicate-trigger loop lines 551-552 / twin, `measure-tokens` savings lines 792-793 / twin, savings-assertion file pair lines 884-885 / twin; PowerShell also has the `pk:doctor` trigger count at line 2123). Both shells mirror the same assertion set. Every assertion below is preserved verbatim; no assertion is weakened or deleted. Edits must keep every asserted substring.

### Bash (`scripts/tests/run-behavioral-contract-tests.sh`) — 64 lines
- 337 `Fast-Path \(Zero Overhead\)` (Balanced)
- 404 `Native MCP & Interactive Turn Prompts` (Balanced)
- 408 `protocols/telemetry-cards.md` (Balanced)
- 410 `status-cards: off` (Balanced); 411 same (Lite)
- 460 `Project Database & Harness Isolation` (Balanced)
- 466 `pk:sync` (Balanced); 467 `Disk-First Protocol Loading & Hot-Reload` (Balanced)
- 473 `pk:profile` (Balanced); 474 `pk:profile` (Lite)
- 498 `Lite - 6 workflows` (Lite)
- 499 `Session Endurance`; 500 `STATE.md Untrusted Until Read`; 501 `Telemetry Card Provenance` (Balanced)
- 502 `~15 substantive turns` (Lite); 503 `not measured` (Lite)
- 504 `pk:spike. -> .research\.md` (Balanced)
- 506 `Ties take the higher level` (Balanced)
- 524 `Never cross a milestone.*this task.s.*uncommitted changes` (Lite)
- 525 `Surface pre-existing dirt.*never alter or stall` (Lite)
- 526 `milestone end:.*verify.*atomic .pk:commit.` (Lite)
- 527 `sync .docs/STATE\.md.` (Lite); 528 `request sign-off` (Lite)
- 529 `this task.s.*uncommitted changes` (Balanced)
- 530 Balanced and 531 Lite: `sign-off or resume reply is void unless the closing milestone recorded executed exit-0 verification evidence`
- 536 `A sign-off closes recorded scope only: never invent next-milestone requirements` (Balanced)
- 537 `without a spec with functional requirements and an authorized Task Record` (Balanced)
- 538 `A sign-off closes only its milestone: no next-milestone code without a spec` (Lite)
- 547 `pre-existing dirt.*surfaced.*never a stall reason` (Balanced)
- 551-552 indirect: duplicate `pk:` trigger-token loop over both templates
- 792-793 indirect: `measure-tokens.sh` savings output for both templates
- 884-885 indirect: both templates in savings-assertion file pair
- 1085 `Search Circuit Breaker \(advisory\)`; 1086 `parallel batch`; 1087 `Trivial edits`; 1088 `Read-only` (Balanced)
- Remaining direct Balanced/Lite asserts in the 1085-2330 range mirror the PowerShell twin list below (same substrings, same descriptions): Circuit Breaker lines, `Max 1 callout/turn`, square progress bar, `Context Economy.*Anti-Starvation` (both), `Assumption Records, never guesses` (Lite), `Assert-NotContains state-management.md` / `websocket-realtime.md` (Balanced), `Untrusted Content (Prompt Injection)` set (both), `is a proposal, not policy` (both). Full machine inventory captured at `/tmp/911-inventory.txt` during execution; count verified 64 per shell.

### PowerShell (`scripts/tests/run-behavioral-contract-tests.ps1`) — 64 lines
- Mirrors the Bash set with `Assert-Contains` / `Assert-NotContains`, including:
  - 1191 Lite square progress bar `■■■■■■■■□□`
  - 1204 Balanced / 1205 Lite `Context Economy.*Anti-Starvation`
  - 1382 Lite `Assumption Records, never guesses`
  - 1549-1550 Balanced `Assert-NotContains` `state-management.md`, `websocket-realtime.md`
  - 2123 indirect: `pk:doctor` trigger count in Balanced template
  - 2235-2249 `Untrusted Content (Prompt Injection)` set (both templates)
  - 2328-2329 `is a proposal, not policy` (both templates)

## Human Review Flag
- `protocols/setup.md` states the directive intentionally lists only four always-needed protocols and that `context-economy.md` was not reached through that list in measured cells. This change adds `context-economy` to the directive protocol index per #911 AC1. The historical measurement claim in `setup.md` / `protocols/context-economy.md` §11 is not rewritten here; reviewers should confirm whether a follow-up documentation correction is wanted.

## Verification Plan
- `bash scripts/measure-tokens.sh --strict` and `pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict`
- `measure-per-task-tokens`, `measure-ceremony-overhead`, `measure-turbo-overhead` (`--strict`, both shells)
- `scripts/tests/run-behavioral-contract-tests.sh` and `.ps1`
- `validate-references --strict`, `validate-execution-control --strict --authorization-baseline origin/main`, `scan-staged-secrets`, `check-changelog-entry`, `git diff --check`
- Record exact before/after bytes and token-proxy figures here before closing the milestone commit.

## Evidence
- Pending execution. Recorded below as checks complete.
