# Task Record: Issue #886 — Doctor release-consistency verdict for version, tag, record, and assets

<a id="TASK-2026-12-07-886-doctor-release-verdict"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-07-886-doctor-release-verdict`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/886`; `docs/specs/issue-547-pk-doctor.md`; `docs/specs/issue-884-release-status-manifest.md`; `workflows/doctor.md`
- **Owner / Actor**: `Swarm coordinator + worker agents`
- **Execution Scope**: `The promptkit-os checkout on branch fix/886-doctor-release-drift for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits authorized. Push, pull-request creation, merge, tag, release, deployment, and issue closure remain subject to explicit human authorization at the remote boundary.`
- **Created**: `2026-12-07 00:00 UTC`

## Boundaries
- **Objective**: `Extend pk:doctor --release / -Release in both Bash and PowerShell twins to emit a single read-only release-consistency verdict (MATCH, STALE, INCOMPLETE, or UNAVAILABLE) consuming the #884 consumer release manifest (docs/releases/<version>.json via scripts/validate-release-manifest.{sh,ps1}), add --json / -Json machine-readable evidence output, handle no-upstream and courier-install edge cases explicitly, preserve #885 fail-closed PARTIAL behavior and Bash 3.2 zero-dependency default mode, and update workflow docs, spec, changelog, benchmarks, and dual-shell regression suites.`
- **In Scope**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `workflows/doctor.md`
  - `docs/specs/issue-547-pk-doctor.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-07-886-doctor-release-verdict.md`
- **Explicit Non-Goals**:
  - `No competing release manifest format; consumes docs/releases/<version>.json and scripts/validate-release-manifest.{sh,ps1} from #884 as the single source of truth.`
  - `No file writes, network writes, auto-tagging, release creation, or remote mutations under --release / -Release; combining --fix / -Fix with --release / -Release exits 2.`
  - `No new dependencies in default (non---release) Bash check-doctor.sh mode; jq/python3/node are gated strictly inside --release and fail closed INCOMPLETE if absent.`
  - `No merge, tag, release, deployment, or issue closure without explicit human confirmation.`
- **Dependencies**: `Consumes the #884 consumer release-status manifest (docs/releases/<version>.json) and validator twins (scripts/validate-release-manifest.{sh,ps1}) and preserves #885 fail-closed PARTIAL behavior on docs-drift under --strict / --release.`
- **Risk**: `An offline or unauthenticated GitHub check returning green would create false release confidence; a silent skip on missing upstream or courier install would mask drift; or adding JSON parsing to default mode would break Bash 3.2 zero-dependency installs. Both twins therefore fail closed UNAVAILABLE (exit 1) when offline or gh is unavailable, fall back to the remote default branch or fail closed INCOMPLETE(no-upstream) / INCOMPLETE(detached) with a named remedy, verify local manifest asset SHA-256 or fail closed PARTIAL(not-a-git-install) on courier installs, and isolate JSON parser lookup strictly inside --release.`
- **Verification Condition**: `Both twins match 100% on flags, TSV rows, bare release-consistency verdicts (MATCH, STALE, INCOMPLETE, UNAVAILABLE), exit codes (0/1/2), no-upstream and courier-install edge cases, remote tag ref dereferencing, VERSION leading-v normalization, and --json / -Json schema; default check-doctor.sh stays Bash 3.2-safe with zero Bash 4+ constructs; both doctor suites, manifest suites, behavioral contract suites, reference-link suites, strict token/ceremony/turbo gates, PSScriptAnalyzer, shellcheck on new/modified lines, execution-control validation, changelog, math-label, and secret-scan gates pass at integrated commit 622af39.`

## Acceptance Criteria
- [x] **AC-1**: `--release` / `-Release` emits one read-only `release-consistency` verdict (`MATCH`, `STALE`, `INCOMPLETE`, or `UNAVAILABLE`) consuming `#884` (`docs/releases/<version>.json` + `scripts/validate-release-manifest.{sh,ps1}`), with offline/`gh`-unavailable failing closed `UNAVAILABLE` (exit `1`, never green) and zero file or network writes.
  - **Result**: Complete
  - **Evidence**: Commits `3b5565e` (`scripts/check-doctor.sh`) and `ee17180` (`scripts/check-doctor.ps1`), plus PR #891 review fixes `98f0aae` (Bash) and `56502fd` (PowerShell), compare five surfaces (`manifest`, `package_version`, `git_tag`, `github_release`, `asset_hash`) with precedence `STALE > UNAVAILABLE > INCOMPLETE > MATCH`, verify remote GitHub tag commit via read-only `git/ref/tags/<tag>` plus max-5-hop `git/tags/<sha>` annotated tag dereference against `manifest.commit_sha` (ignoring `target_commitish`; 404/empty `tag_name`/unresolvable ref → `INCOMPLETE`; `gh`/network/auth/JSON error → `UNAVAILABLE`), normalize a single optional leading `v` in `VERSION`, reject `--fix --release` with exit `2`, preserve `#885` fail-closed `PARTIAL` on `docs-drift`, and fail closed `UNAVAILABLE` (exit `1`) when offline or `gh` is unavailable.
- [x] **AC-2**: Release-mode edge cases (no-upstream ahead/behind fallback or fail-closed remedy; courier install `not-a-git-install` manifest-hash verification or `PARTIAL(not-a-git-install)` failure) and `--json` / `-Json` machine-readable output match across both twins, while default `check-doctor.sh` stays 100% zero-dependency Bash 3.2-safe.
  - **Result**: Complete
  - **Evidence**: Under `--release` / `-Release`, `branch-freshness` without upstream falls back to `origin/HEAD`, `origin/main`, `origin/master`, `upstream/main`, or `upstream/master` via `git rev-list --left-right --count` (`STALE(+n)` / `OK`) or emits `INCOMPLETE(no-upstream)` / `INCOMPLETE(detached)` (exit `1`). Per `98f0aae` and `56502fd`, courier installs detect `courier_install: true` before missing-stamp checks so `--json` / `-Json` always emits `courier_install: true`; when stamped and local `asset_path` SHA-256 matches `asset_sha256`, `version` emits `SKIP(not-a-git-install: manifest-hash-verified)`, and when the Engine stamp is absent under `--release` or no local asset hash verifies, `version` fails closed `PARTIAL(not-a-git-install)` (exit `1`, preserving `SKIP(no engine stamp)` outside `--release`). `--json` / `-Json` emits the identical `schema_version: "1"` JSON contract in both twins. Bash 4+ construct scan reports `BASH4_SCAN=CLEAN`, and `jq`/`python3`/`node` are gated strictly inside `--release` (missing parser fails closed `INCOMPLETE`).
- [x] **AC-3**: Dual-shell regression suites cover clean `MATCH` + `--json`, stale owners/package/tag/hash (`STALE`), no-upstream fallback and missing remote default, offline `UNAVAILABLE`, courier install, missing manifest (`INCOMPLETE`), and preserved `#885` `PARTIAL`.
  - **Result**: Complete
  - **Evidence**: `bash scripts/tests/run-doctor-tests.sh` reports `Passed: 100 | Failed: 0 | Skipped: 0` (including `R1`–`R16`, exit `0`) and `/usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` reports `Passed: 101 | Failed: 0 | Skipped: 0` (including `R1`–`R17`, exit `0`), covering annotated/mismatched/404/network-error remote tag refs, courier install with missing Engine stamp, and `VERSION` leading-`v` normalization.
- [x] **AC-4**: `workflows/doctor.md`, `docs/specs/issue-547-pk-doctor.md`, `CHANGELOG.md`, and a separate `docs/BENCHMARKS.md` maintenance commit document the exact contract and updated token measurements.
  - **Result**: Complete
  - **Evidence**: Commit `b7e3338` and PR #891 review-fix commit `dff497e` update `workflows/doctor.md`, `docs/specs/issue-547-pk-doctor.md`, and `CHANGELOG.md` (`[Unreleased] ### Added`), and separate commit `622af39` restates `docs/BENCHMARKS.md` anchored to `dff497e` (full workflow set `138,438 -> 138,580 tok`, `+142`; directives `2,383/1,440`, core-six `38,246`, per-task payloads, and ceremony totals unchanged; prior restatement `35dfd16` anchored to `b7e3338`).
- [x] **AC-5**: Every required Bash and PowerShell Phase 2 gate passes locally on integrated commit `622af39`.
  - **Result**: Complete
  - **Evidence**: Recorded in the Phase 2 verification table below; all required Bash and PowerShell gates exited `0` (with honest portability and pre-existing `shellcheck` notes recorded explicitly).

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Swarm execution on fix/886-doctor-release-drift: lock wire contract between bash-doctor, ps1-doctor, and docs-doctor; implement Bash and PowerShell twins plus regression suites; update doctor workflow, spec, changelog, and separate benchmark restatement; run Phase 1 parity review and Phase 2 full local Bash + PowerShell gate verification; then file this Task Record.`
- **Soft Checkpoint**: `After Phase 1 parity review passes across all three worker outputs.`
- **Hard Checkpoint**: `After Phase 2 full Bash and PowerShell gate verification passes at integrated commit 622af39, before updating this Task Record.`
- **Event-Driven Checkpoints**: `Any twin mismatch, Bash 4+ construct leak, or gate failure halts integration until fixed without weakening assertions.`
- **Stop Conditions**: `A gate that cannot pass without weakening the release-consistency contract; any push, pull-request, merge, tag, release, deployment, or issue closure without explicit human confirmation.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-07 00:00 UTC`
- **Current Actor**: `Swarm coordinator + worker agents`
- **Next Action**: `None — PR #891 merged to main (6efff88) and issue #886 closed; eligible for v2.11.0 release evaluation.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-07 00:00 UTC` | `Swarm coordinator` | `Scoped issue #886 across Bash, PowerShell, docs, and read-only verifier` | `fix/886-doctor-release-drift` |
| `planned` | `in_progress` | `2026-12-07 00:02 UTC` | `Swarm coordinator + worker agents` | `Wire contract locked across Bash, PowerShell, and docs; implementation and test authoring started` | `3b5565e, ee17180, b7e3338, 35dfd16` |
| `in_progress` | `awaiting_review` | `2026-12-07 00:36 UTC` | `Swarm coordinator + worker agents` | `Phase 1 parity review and Phase 2 Bash + PowerShell gates all passed at integrated commit 35dfd16` | `35dfd16, f78bde3` |
| `awaiting_review` | `in_progress` | `2026-12-07 00:35 UTC` | `Swarm coordinator + worker agents` | `Opened PR #891 review-fix wave for remote tag ref dereferencing, courier missing-stamp handling, and VERSION leading-v normalization` | `PR #891, 98f0aae, 56502fd, dff497e, 622af39` |
| `in_progress` | `awaiting_review` | `2026-12-07 00:10 UTC` | `Swarm coordinator + worker agents` | `Phase 1 parity review and Phase 2 Bash + PowerShell gates all passed at integrated commit 622af39` | `622af39` |
| `awaiting_review` | `completed` | `2026-12-07 00:36 UTC` | `lowqualityloey (human owner)` | `PR #891 merged to main (6efff88) after 12/12 CI green at 7a798f9; issue #886 closed` | `PR #891 (6efff88), CI run #1537 (47721076850), main run #1538 (47723482487), issue #886` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/check-doctor.sh`
  - `scripts/check-doctor.ps1`
  - `scripts/tests/run-doctor-tests.sh`
  - `scripts/tests/run-doctor-tests.ps1`
  - `workflows/doctor.md`
  - `docs/specs/issue-547-pk-doctor.md`
  - `CHANGELOG.md`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-07-886-doctor-release-verdict.md`
- **Scope Change Records**: `No scope change after assignment.`
- **Checkpoint Records**: `Phase 1 read-only parity review passed across all worker commits; Phase 2 full local Bash and PowerShell CI-gate verification passed at integrated commit 622af39.`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local Bash and PowerShell 7 gates passed on 622af39 (doctor 100/0 Bash, 101/0 PowerShell, manifest 78/78, behavioral contract 1205/0, references, tokens BALANCED=2383 LITE=1440, ceremony, turbo, lint), and PR #891 run #1537 (47721076850) passed 12/12 on 7a798f9. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Bash syntax & 3.2 portability | `bash -n scripts/check-doctor.sh scripts/tests/run-doctor-tests.sh`; Bash 4+ construct scan (`scripts/check-doctor.sh`) | `bash -n` exit `0`; `BASH4_SCAN=CLEAN` exit `0` (honest portability note: Linux Bash + PowerShell `7.7.0` ran on host; macOS `/bin/bash` `3.2` is not available on this Linux host, so Bash 3.2 compatibility is verified via static Bash 4+ construct scan, `bash -n`, and `shellcheck`) |
| Shell lint | `shellcheck -S warning scripts/check-doctor.sh` | `0` findings on all new/modified lines (exit `1` solely from 2 pre-existing `SC2337` warnings on unchanged lines `1398` and `1923`) |
| PowerShell lint | `/usr/bin/pwsh -NoProfile -File scripts/lint-powershell.ps1 -Root . -RequiredVersion 1.23.0` | `PSScriptAnalyzer 1.23.0: 0 findings across 88 tracked PowerShell scripts.` (exit `0`) |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 100 \| Failed: 0 \| Skipped: 0` (exit `0`) |
| Doctor fixtures (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 101 \| Failed: 0 \| Skipped: 0` (exit `0`) |
| Manifest fixtures (Bash & PowerShell) | `bash scripts/tests/run-release-manifest-tests.sh`; `run-release-manifest-tests.ps1` | `Passed: 78 \| Failed: 0 \| Skipped: 0` in both shells (exit `0`) |
| Behavioral contract (Bash & PowerShell) | `bash scripts/tests/run-behavioral-contract-tests.sh`; `run-behavioral-contract-tests.ps1` | `Passed: 1205 \| Failed: 0` in both shells (exit `0`) |
| Reference-link harness (Bash & PowerShell) | `bash scripts/tests/run-reference-link-tests.sh`; `run-reference-link-tests.ps1` | `Passed: 10 \| Failed: 0` in both shells (exit `0`) |
| Reference validation (Bash & PowerShell) | `bash scripts/validate-references.sh . --strict`; `validate-references.ps1 -PromptKitDir . -Strict` | `0` broken links across 634 markdown files in both shells (exit `0`) |
| Invocation manifest (Bash & PowerShell) | `bash scripts/validate-workflow-invocation.sh --root .`; `validate-workflow-invocation.ps1 -Root .` | `26 rows (5 user-only, 21 model-invocable)`, `26 workflow files`, `PASS` in both shells (exit `0`) |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID\|AUTHORIZATION_EVIDENCE=COMPLETE`, `VALID\|RECORDS=111\|ROOT=.` at `622af39` (exit `0`) |
| Changelog entry (Bash & PowerShell) | `bash scripts/check-changelog-entry.sh`; `check-changelog-entry.ps1` | `CHANGELOG_GATE\|PASS` in both shells (exit `0`) |
| Math labels (Bash & PowerShell) | `bash scripts/check-math-labels.sh --root .`; `check-math-labels.ps1 -Root .` | `MATH_LABEL_GATE\|PASS` (`906` files) in both shells (exit `0`) |
| Token budgets (Bash & PowerShell) | `bash scripts/measure-tokens.sh --strict`; `measure-tokens.ps1 -Strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` in both shells (exit `0`); full workflow set `138,580 tok` (`+142` from `138,438`) |
| Per-task payloads (Bash & PowerShell) | `bash scripts/measure-per-task-tokens.sh --strict`; `measure-per-task-tokens.ps1 -Strict` | All 6 `BASELINE` gates `PASS` (`pk:fix` `11722/10779`, `pk:plan` `21483/20540`, `pk:ship` `20113/19170`) in both shells (exit `0`) |
| Ceremony overhead (Bash & PowerShell) | `bash scripts/measure-ceremony-overhead.sh --strict`; `measure-ceremony-overhead.ps1 -Strict` | `CEREMONY_GATE\|PASS` (`L0=0`, `L1=0`, `L2=998`, `L3=14010`, `SETUP=1000`) in both shells (exit `0`) |
| Turbo bounds (Bash & PowerShell) | `bash scripts/measure-turbo-overhead.sh --strict`; `measure-turbo-overhead.ps1 -Strict` | `STRICT\|plan\|2.01\|PASS`, `STRICT\|ship\|2.01\|PASS` (`2.0116371084113` / `2.01242977178939` in PowerShell) in both shells (exit `0`) |
| Doctor CI temp-root audit & secret scan | `check-doctor.sh` CI temp-root self-audit; `scan-staged-secrets.sh` (vs `origin/main`) | Both exit `0` |
- **CI Evidence**: `Remote CI run 47714484251 passed 12/12 checks on PR #891 at f78bde3; local Phase 2 verification across all required Bash and PowerShell CI gates passed at integrated commit 622af39. Post-merge reconciliation: final PR #891 head 7a798f9 passed CI run #1537 (47721076850) 12/12, and post-merge main push CI run #1538 (47723482487) on 6efff88 passed.`
- **Review Evidence**: `PR #891 review findings addressed and verified: Phase 1 read-only twin-parity review passed across all worker commits and Phase 2 verification passed at 622af39. Post-merge reconciliation: owner approved and merged PR #891 at 6efff88 (2026-12-07 00:36 UTC).`
- **Commit Evidence**: `Initial #886: 3b5565e (Bash), ee17180 (PowerShell), b7e3338 (docs), 35dfd16 (separate BENCHMARKS.md restatement), f78bde3 (initial Task Record). PR #891 review fixes: 98f0aae (Bash remote tag ref/courier/VERSION), 56502fd (PowerShell parity), dff497e (workflows/doctor.md, docs/specs/issue-547-pk-doctor.md, CHANGELOG.md), 622af39 (separate docs/BENCHMARKS.md restatement anchored at dff497e, moving full workflow set 138,438 -> 138,580 tok, +142), and 7a798f9 (final PR #891 Task Record commit); merged to main at 6efff88 (2026-12-07 00:36 UTC).`
- **Pull Request Evidence**: `https://github.com/lowqualityloey/promptkit-os/pull/891 (`Refs #886`, final head `7a798f9`) — merged to `main` via merge commit `6efff88` (2026-12-07T00:36:06Z); issue `#886` closed at `2026-12-07T01:17:21Z`.`
- **Release Evidence**: `N/A — pending v2.11.0 release evaluation (PR #891 merged to main at 6efff88; not yet tagged or published).`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `9 files: Bash and PowerShell doctor scripts, Bash and PowerShell doctor fixture harnesses, workflows/doctor.md, docs/specs/issue-547-pk-doctor.md, CHANGELOG.md, docs/BENCHMARKS.md, and this Level 2 Task Record.`
- **Completion Decision and Timestamp**: `Pre-merge: awaiting_review; Swarm coordinator + worker agents; 2026-12-07 00:36 UTC. Post-merge completion: completed; PR #891 merged to main at 6efff88 (2026-12-07T00:36:06Z), final PR CI run #1537 (47721076850) passed 12/12, main push CI run #1538 (47723482487) passed, and issue #886 closed (2026-12-07T01:17:21Z).`
- **Completion Exception**: `None.`
