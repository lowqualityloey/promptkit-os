# Task Record: Issue #884 — Canonical consumer release status manifest

<a id="TASK-2026-12-06-884-release-status-manifest"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-06-884-release-status-manifest`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/884`; `docs/specs/issue-884-release-status-manifest.md`; `workflows/ship.md`
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch fix/884-release-status-manifest, cut from origin/main 37bd04f (the merge of PR #889 / #880 and #882), for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits authorized on 2026-12-06. Push and pull-request creation were authorized by the owner on 2026-12-07 after two requested edge-case fixes. Merge, tag, release, deployment, and issue closure remain unauthorized without explicit human confirmation at the remote boundary.`
- **Created**: `2026-12-06 13:00 UTC`

## Boundaries
- **Objective**: `Define the canonical consumer release-status manifest for docs/releases/<version>.json, ship matching Bash and PowerShell validators that reconcile status-owner Markdown files against it, and wire the contract into the release workflow, checklist, specification, fixtures, CI, changelog, and benchmarks without changing PromptKit OS's authoritative kit release records.`
- **In Scope**:
  - `scripts/validate-release-manifest.sh`
  - `scripts/validate-release-manifest.ps1`
  - `scripts/tests/run-release-manifest-tests.sh`
  - `scripts/tests/run-release-manifest-tests.ps1`
  - `scripts/tests/run-reference-link-tests.sh`
  - `scripts/tests/run-reference-link-tests.ps1`
  - `scripts/tests/fixtures/release-manifest/`
  - `docs/specs/issue-884-release-status-manifest.md`
  - `workflows/ship.md`
  - `templates/release-checklist.md`
  - `.github/workflows/ci.yml`
  - `CHANGELOG.md`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-06-884-release-status-manifest.md`
- **Explicit Non-Goals**:
  - `No migration of PromptKit OS's five existing Markdown release records; they remain the authoritative evaluation and approval records and are never rewritten by the manifest validator.`
  - `No change to validate-release-records.{sh,ps1} or the kit release-record schema.`
  - `No network access, tag creation, release publication, or GitHub release mutation in either validator.`
  - `No pk:doctor --release consumer verification; that is issue #886 and depends on this manifest.`
  - `No new Node.js, Python, or jq prerequisite; the Bash validator includes a dependency-free flat-JSON parser and the PowerShell validator uses System.Text.Json.`
  - `No merge, tag, release, deployment, or issue closure; push and pull-request creation are authorized only for owner review.`
- **Dependencies**: `Locked Decision 2 makes docs/releases/<version>.json consumer-only and keeps the five kit Markdown release records authoritative. Issue #886 will consume the manifest as its single source of truth. The Bash parser must stay portable across macOS/BSD and Linux without jq, Python, or Node.js.`
- **Risk**: `A permissive owner check could let a stale README or STATE.md pass, an unregistered RELEASE-STATUS block could linger in an unreferenced Markdown file, a manifest filename could drift from its version field, and a hand-edited manifest could be mistaken for approval. The validator therefore enforces filename stem == version, requires exact agreement on six fields per declared owner, scans Markdown files under --root for unregistered RELEASE-STATUS:START blocks (OWNER_UNREGISTERED), treats the manifest as a status projection rather than approval, rejects duplicate or unknown keys, fails closed on unreadable or symlinked inputs, rejects leading-zero integers, resolves the manifest parent before use so a symlinked parent cannot escape the root, and keeps the Markdown release record authoritative for approval evidence.`
- **Verification Condition**: `Both twins accept every valid lifecycle fixture and reject every single stale owner field, filename-stem mismatch, and unregistered RELEASE-STATUS:START block; the manifest covers candidate, approved, tagged, and published lifecycle transitions with all required fields; the Bash validator stays Bash 3.2+ compatible with only POSIX tools and the PowerShell twin needs only PowerShell 7; workflows/ship.md, the specification, the checklist, CHANGELOG.md, and the benchmark restatement agree; validator exit 1 or 2 is documented as a consumer release completion blocker; and every required Bash and PowerShell gate in the verification table passes at the final head, with leading-zero integers and escaping manifest parents rejected with exit 2.`

## Acceptance Criteria
- [x] **AC-1**: The canonical consumer manifest schema covers the candidate -> approved -> tagged -> published lifecycle and every required release-status field.
  - **Result**: Complete
  - **Evidence**: `docs/specs/issue-884-release-status-manifest.md` defines the canonical path `docs/releases/<version>.json` and the 18 required keys: `schema_version`, `repository`, `version`, `tag`, `commit_sha`, `status`, `created_at`, `approved_at`, `tagged_at`, `published_at`, `approval_ref`, `ci_run_url`, `asset_path`, `asset_size_bytes`, `asset_sha256`, `source_url`, `mirror_url`, and `status_owners`. The lifecycle states and timestamp progression are documented, tag must equal `v<version>`, commit and asset hashes are validated, and the manifest is explicitly a status projection rather than approval evidence.
- [x] **AC-2**: Bash and PowerShell validator twins enforce the same contract, stay macOS/BSD-safe (Bash 3.2+), and add no Node.js requirement.
  - **Result**: Complete
  - **Evidence**: `scripts/validate-release-manifest.sh` uses a dependency-free flat-JSON parser, POSIX tools only, and Bash 3.2-safe scalar variables + `case` dispatch (no `declare -A`, `local -A`, or Bash 4+ constructs, empty arrays guarded under `set -u`, octal `%b` escapes for `\u00xx`), with no jq, Python, or Node.js. `scripts/validate-release-manifest.ps1` uses `System.Text.Json.JsonDocument` so timestamps stay strings and duplicate keys remain detectable. Both support `--root`, `--manifest`, `--print-block`, and help; exit 0 means valid, exit 1 means a manifest, filename-stem (`MANIFEST_FIELD|...|version|...`), owner, or unregistered-block (`OWNER_UNREGISTERED`) mismatch, and exit 2 means usage, input, or parse failure. Discovery requires exactly one `docs/releases/<version>.json` manifest; an explicit manifest must be relative and non-symlinked. Both twins check filename stem == `version` before `--print-block`/`-PrintBlock`, check each declared owner's regular, unique, root-relative file for one marked block and six matching fields, and scan `*.md` under `--root`/`-Root` (skipping `.git`, `node_modules`, `.promptkit`, `vendor`, `dist`, `build`, symlinked dirs/files, and escaping paths) for unregistered `<!-- RELEASE-STATUS:START -->` blocks (`OWNER_UNREGISTERED`, skipped on `--print-block`). Both reject leading-zero integers (Bash parser) and escaping manifest parents with exit 2.
- [x] **AC-3**: Dual-shell fixtures prove a valid manifest passes and any single stale status owner, filename mismatch, or unregistered block fails.
  - **Result**: Complete
  - **Evidence**: `scripts/tests/run-release-manifest-tests.sh` reports `Passed: 78 | Failed: 0 | Skipped: 0` and `scripts/tests/run-release-manifest-tests.ps1` reports `Passed: 78 | Failed: 0 | Skipped: 0`. Fixtures under `scripts/tests/fixtures/release-manifest/` cover a published `1.2.3.json` with three owners (including `docs/releases/v1.2.3.md`), a candidate `2.0.0.json`, an approved `2.1.0.json`, a tagged `2.2.0.json`, `filename-mismatch/` (`v1.2.3.json` with `"version": "1.2.3"`), and `unregistered-owner/` (`docs/STALE.md` omitted from `status_owners`). Regressions cover filename stem != `version`, `OWNER_UNREGISTERED`, `--print-block` owner bypass, skipped directories and inline prose mentions, stale version, commit, status, asset size, and SHA-256, missing/duplicate blocks, duplicate and unknown manifest keys, malformed JSON, leading-zero integers, an escaping manifest parent, invalid dates, non-monotonic timestamps, missing/symlinked/traversing owners, absolute or symlinked explicit manifests, zero and multiple discovered manifests, empty owners, and help/usage exit codes.
- [x] **AC-4**: The release workflow, checklist, specification, changelog, and benchmark figures document the consumer-only contract consistently.
  - **Result**: Complete
  - **Evidence**: `workflows/ship.md` carries the "Consumer Release Status Manifest (consumer repositories only)" subsection and Completion Criteria bullet making validator exit `1` or `2` an explicit consumer release blocker and a passing `VALID|MANIFEST=...` result required completion evidence (keeping human authorization and PromptKit OS kit-release scope unchanged). `docs/specs/issue-884-release-status-manifest.md` standardizes `docs/releases/<version>.json`, documents the filename-stem and `OWNER_UNREGISTERED` rules, Bash 3.2+ compatibility, and consumer blocker behavior. `templates/release-checklist.md` uses `docs/releases/<version>.json` and keeps `REQ:templates/release-checklist.md` at `3858` tok. `CHANGELOG.md` carries one updated `[Unreleased] ### Added` bullet for #884. `docs/BENCHMARKS.md` restates the figures in a separate maintenance commit (`0897953`, anchor fixed to `512935a` in `67de2f9`) with the full workflow set at `137,544` tok, core-six at `38,246` tok, `pk:ship` at `20,113/19,170` tok, Turbo `pk:ship` at `22,746–40,476` tok (`1.13x–2.01x`), §9 `workflows/ship.md` at `8,410 / 6,886 / 6,902 / 0.819`, and Level 3 ceremony at `14,010` tok / band `14,989–19,490`. `.github/workflows/ci.yml` runs both fixture harnesses.
- [x] **AC-5**: Every required Bash and PowerShell gate passes locally at the final head, and the branch is pushed with a pull request opened for owner review; no merge, tag, release, deployment, or issue closure.
  - **Result**: Complete
  - **Evidence**: The verification table below records the final Phase 2 CI-gate results at `0897953`, including both manifest suites at `78/0/0`, both behavioral suites at `1205/0`, both doctor suites at `84/0/0`, strict execution-control and reference validation in both shells, token, ceremony, and turbo strict gates, release-record validation, the changelog gate, lint, YAML, attribution, and whitespace checks (with honest notes on Linux-host/worktree-path environment interactions). Pull request #890 (referencing issue #884) is open for owner review; no merge, tag, release, deployment, or issue closure.

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Initial batch: schema, both validators, fixtures and both fixture harnesses, CI wiring, specification, ship and checklist documentation, changelog, benchmark restatement, then this record. Review-fix batch 1: leading-zero rejection in the Bash parser, manifest-parent containment in both twins, matching regressions in both harnesses, then updated record and remote delivery. Review-fix batch 2 (PR #890): Bash 3.2 portability in scripts/validate-release-manifest.sh, filename stem == version and <version>.json fixture standardization, OWNER_UNREGISTERED block scan in both twins, explicit consumer ship-blocker wording in workflows/ship.md and the spec, separate docs/BENCHMARKS.md restatement, full Phase 2 CI-gate verification, then this record update.`
- **Soft Checkpoint**: `After both manifest fixture suites reach 78/78 and both behavioral suites remain at 1205/0.`
- **Hard Checkpoint**: `Before the benchmark and record commits, so the published figures and this record match the committed validators and workflow text.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture or an owner check stops the work rather than being relaxed.`
- **Stop Conditions**: `A gate that cannot pass without weakening the manifest contract; any merge, tag, release, deployment, or issue closure without explicit human confirmation. Push and pull-request creation are authorized for owner review.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-06 13:00 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `None — PR #890 merged to main (f4b2043) and issue #884 closed; eligible for v2.11.0 release evaluation.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-06 13:00 UTC` | `DeepSeek Harness agent (lead)` | `Created from issue #884 and Locked Decision 2` | `origin/main 37bd04f` |
| `planned` | `in_progress` | `2026-12-06 13:05 UTC` | `DeepSeek Harness agent (lead)` | `Schema, validators, fixtures, tests, and documentation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-06 14:45 UTC` | `DeepSeek Harness agent (lead)` | `All acceptance criteria satisfied; both shells and every repository gate green` | `80b44f6, 3190277, 0d17e6d` |
| `awaiting_review` | `in_progress` | `2026-12-06 15:35 UTC` | `DeepSeek Harness agent (lead)` | `Owner requested leading-zero and manifest-parent containment fixes after review` | `b442512` |
| `in_progress` | `awaiting_review` | `2026-12-06 15:45 UTC` | `DeepSeek Harness agent (lead)` | `Both fixes verified; both manifest suites now 70/70` | `b442512` |
| `awaiting_review` | `in_progress` | `2026-12-06 20:47 UTC` | `Swarm coordinator + worker agents` | `PR #890 review requested Bash 3.2 portability, <version>.json filename-stem check, OWNER_UNREGISTERED scan, and consumer ship-blocker wording` | `PR #890 review` |
| `in_progress` | `awaiting_review` | `2026-12-06 21:31 UTC` | `Swarm coordinator + worker agents` | `All 4 PR #890 review fixes, separate benchmark restatement, and full Bash/PowerShell CI gates verified at 0897953` | `e99ebbd, 7c192f3, 512935a, 0897953` |
| `awaiting_review` | `completed` | `2026-12-06 22:13 UTC` | `lowqualityloey (human owner)` | `PR #890 merged to main (f4b2043) after 12/12 CI green at 7b722e5; issue #884 closed` | `PR #890 (f4b2043), CI run #1534 (47706840236), main run #1535 (47708810374), issue #884` |

## Evidence and Completion
- **Changed Files**:
  - `scripts/validate-release-manifest.sh`
  - `scripts/validate-release-manifest.ps1`
  - `scripts/tests/run-release-manifest-tests.sh`
  - `scripts/tests/run-release-manifest-tests.ps1`
  - `scripts/tests/run-reference-link-tests.sh`
  - `scripts/tests/run-reference-link-tests.ps1`
  - `scripts/tests/fixtures/release-manifest/`
  - `docs/specs/issue-884-release-status-manifest.md`
  - `workflows/ship.md`
  - `templates/release-checklist.md`
  - `.github/workflows/ci.yml`
  - `CHANGELOG.md`
  - `scripts/measure-ceremony-overhead.sh`
  - `scripts/measure-ceremony-overhead.ps1`
  - `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-06-884-release-status-manifest.md`
- **Scope Change Records**: `No scope change after the assignment. The implementation stayed within the locked consumer-only decision: no kit release record was rewritten, no network verification was added, and pk:doctor --release was left to PR5 #886.`
- **Checkpoint Records**: `Initial soft checkpoint after both manifest suites reached 66/66; after the first review fixes both suites reached 70/70 and both behavioral suites remained at 1205/0. After PR #890 review fixes (Bash 3.2 portability, filename stem == version, OWNER_UNREGISTERED scan, and consumer ship-blocker wording), both manifest suites reached 78/78, both behavioral suites remained at 1205/0, and the 137,544-token full set, 38,246-token core-six, 20,113/19,170 pk:ship payload, and 14,010-token Level 3 ceremony were measured live and restated in a separate benchmark commit (0897953 / d2875e0).`
- **Handoff Records**: `None.`
- **Verification Evidence**: `All local Bash and PowerShell 7 gates passed (release-manifest 78/78 both shells, Bash 3.2 construct scan CLEAN, behavioral contract 1205/0, doctor 84/84, references, tokens BALANCED=2383 LITE=1440, pk:ship 20113/19170, ceremony, turbo, release-records, lint), and PR #890 run #1534 (47706840236) passed 12/12 on 7b722e5. Itemized results below.`

| Gate | Command | Result |
| :--- | :--- | :--- |
| Bash version & 3.2 portability | `bash --version`, Bash 4+ construct scan (`scripts/validate-release-manifest.sh`), `bash -n` (99 scripts) | `5.2.21(1)-release`; `NO_BASH4_MATCHES`; `bash -n` 99/99 exit 0 (note: macOS `/bin/bash` `3.2` is unavailable on this Linux host and CI; 3.2 compatibility is verified via static Bash 4+ scan, `bash -n`, and `shellcheck`) |
| Manifest fixtures (Bash) | `bash scripts/tests/run-release-manifest-tests.sh` | `Passed: 78 \| Failed: 0 \| Skipped: 0` (exit 0) |
| Manifest fixtures (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-release-manifest-tests.ps1` | `Passed: 78 \| Failed: 0 \| Skipped: 0` (exit 0; PowerShell `7.7.0`) |
| Behavioral contract (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1205 \| Failed: 0` (exit 0) |
| Behavioral contract (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1205 \| Failed: 0` (exit 0) |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 84 \| Failed: 0 \| Skipped: 0` (exit 0) |
| Doctor fixtures (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 84 \| Failed: 0 \| Skipped: 0` (exit 0) |
| Reference-link harness (Bash) | `bash scripts/tests/run-reference-link-tests.sh` | `Passed: 10 \| Failed: 0` (exit 0) |
| Reference-link harness (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-reference-link-tests.ps1` | `Passed: 10 \| Failed: 0` (exit 0) |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID\|RECORDS=110\|ROOT=.` (exit 0) |
| Execution control (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-execution-control.ps1 -Root . -Strict -AuthorizationBaseline origin/main` | exit 1 unshimmed on Linux (`git.exe` missing); `VALID\|RECORDS=110\|ROOT=.` (exit 0) with `git.exe -> /usr/bin/git` shim |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| Reference validation (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | exit 0, all references valid |
| Invocation manifest (Bash) | `bash scripts/validate-workflow-invocation.sh --root .` | `PASS\|26 rows (5 user-only, 21 model-invocable)` (exit 0) |
| Invocation manifest (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-workflow-invocation.ps1 -Root .` | `PASS\|26 rows (5 user-only, 21 model-invocable)` (exit 0) |
| Token budgets (Bash) | `bash scripts/measure-tokens.sh --strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` (exit 0) |
| Token budgets (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` (exit 0) |
| Full workflow set | `bash scripts/measure-tokens.sh` | `137,544 tok` (26 workflows) |
| Core-six and per-task (Bash & PowerShell) | `bash scripts/measure-per-task-tokens.sh --strict`; `measure-per-task-tokens.ps1 -Strict` | `38,246 tok`; `pk:fix` `11,722/10,779`, `pk:plan` `21,483/20,540`, `pk:ship` `20,113/19,170` (`6/6 PASS`, exit 0) |
| Ceremony overhead (Bash) | `bash scripts/measure-ceremony-overhead.sh --strict` | `CEREMONY_GATE\|PASS`, `16` anchors `OK`, `L2=998`, `L3=14,010` (exit 0) |
| Ceremony overhead (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-ceremony-overhead.ps1 -Strict` | `CEREMONY_GATE\|PASS`, `16` anchors `OK`, `L2=998`, `L3=14,010` (exit 0) |
| Turbo bounds (Bash) | `bash scripts/measure-turbo-overhead.sh --strict` | `pk:ship` `22,746–40,476 tok`, `1.13x–2.01x`, `STRICT\|plan\|2.01\|PASS`, `STRICT\|ship\|2.01\|PASS` (exit 0) |
| Turbo bounds (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-turbo-overhead.ps1 -Strict` | `pk:ship` `22,746–40,476 tok`, `1.13x–2.01x`, `STRICT\|plan\|2.01\|PASS`, `STRICT\|ship\|2.01\|PASS` (exit 0) |
| Kit release records (Bash & PowerShell) | `validate-release-records.{sh,ps1}` + `check-release-validation-output.{sh,ps1}` (`valid` `RECORDS=5`, `empty-range-deferred` `RECORDS=1`, `.` grandfather) | all exit 0; `12` properties x `100` iterations `PASS`; `5` examples `PASS`; self-validation `13/0` |
| Playbook & eval self-tests | `run-playbook-contract-tests.{sh,ps1}`, `run-behavioral-eval.{sh,ps1}` | Bash `25/0` + `12/0` + `15/15`, PowerShell `15/15`; eval self-test `132/0` in both shells (exit 0) |
| Benchmark task cards & token-budget tests | `check-benchmark-task-cards`, `run-benchmark-task-card-tests`, `run-benchmark-task-card-hook-tests`, `run-token-budget-tests` | `cards=21\|failed=0` both shells; Bash `12/0`, `27/0`, `8/0` (exit 0); PowerShell `12/0`, `23/0`, `8/0` pass exit 0 with `TEMP=/tmp` (exit 1 on Linux when `$env:TEMP` unset) |
| Remaining CI suites (Bash `linux-code-a`/`b` & PS1 `windows-code-a`–`d`) | `run-consumer-enforcement`, `run-invocation-adapters`, `run-human-only-shell-guard`, `run-ci-triage`, `run-execution-control-*`, `run-release-archive-*`, `run-pk-route`, `run-synthetic-base`, `run-onboarding-*`, `run-lsp-evidence`, `run-cpac-*`, `run-benchmark-*`, `run-init-safety`, `init.{sh,ps1}` | All exit 0 (`57`/`55`, `100`/`100`, `368`/`346`, `38`/`38`, `119`/`119`, `32`/`32`, `12/12` worktree, `26/0` synth-base, etc.); Linux/env exceptions noted below |
| Environment / pre-existing test notes | `run-capture-host-session-tests.{sh,ps1}`, `run-ai-attribution-tests.ps1`, `run-milestone-halt-evidence-fixtures.ps1`, `run-authorization-evidence-fixtures.ps1` | `capture-host-session` `56/1` fail in both shells (pre-existing `/antigravity/` worktree-path match bug at line 603); `run-ai-attribution-tests.ps1` `14/1` fail on H6 due to host `~/.gitconfig` `init.templateDir=$HOME/.git-template` (Bash `16/0`); `milestone-halt` (`26`) and `authorization-evidence` (`12`) pass exit 0 in PS1 with `git.exe -> /usr/bin/git` shim (Bash `31`, `18` pass) |
| Changelog entry & math labels | `bash scripts/check-changelog-entry.sh`; `check-math-labels.{sh,ps1} --root .` | `CHANGELOG_GATE\|PASS` (exit 0); `MATH_LABEL_GATE\|PASS` (`files=905`, exit 0) |
| Shell lint | `shellcheck -S warning scripts/validate-release-manifest.sh scripts/tests/run-release-manifest-tests.sh` | `0` findings (exit 0); repo-wide `ShellCheck 0.12.0` reports 27 pre-existing `SC2336`/`SC2337` warnings on 9 untouched scripts |
| PowerShell syntax & lint | `Parser::ParseFile` (`88` `.ps1` files); `scripts/lint-powershell.ps1 -Root . -RequiredVersion 1.23.0` | `88/88` 0 syntax errors (exit 0); `PSScriptAnalyzer 1.23.0`: `0` findings across `88` tracked scripts (exit 0) |
| Workflow YAML & staged secret scan | `python3 -c 'import yaml; yaml.safe_load(open(".github/workflows/ci.yml"))'`; `scripts/scan-staged-secrets.sh` | `YAML_OK`; secret scan exit 0 |
- **CI Evidence**: `Push and pull-request creation are authorized. CI run 47670311569 failed the reference-link harness on workflows/ship.md:267 because the new docs/specs/issue-884-release-status-manifest.md target was not stubbed in the fixture; both harness stubs were extended (4265325) and now pass 10/10 in both shells. The two manifest fixture harnesses are wired into .github/workflows/ci.yml for both Linux and Windows jobs. Phase 2 local CI-gate verification across linux-docs, linux-code-a/b, windows-docs, and windows-code-a/b/c/d ran at integrated commit 0897953. Post-merge reconciliation: final PR #890 head 7b722e5 passed CI run #1534 (47706840236) 12/12, and post-merge main push CI run #1535 (47708810374) on f4b2043 passed.`
- **Review Evidence**: `PR #890 review findings (Bash 3.2 portability, filename stem == version + <version>.json standardization, OWNER_UNREGISTERED block scan, and explicit consumer ship-blocker wording) are resolved and verified. Post-merge reconciliation: owner approved and merged PR #890 at f4b2043 (2026-12-06 22:13 UTC).`
- **Commit Evidence**: `80b44f6` (schema, both validators, fixtures, both fixture harnesses, CI wiring, specification, ship and checklist documentation, and changelog), `3190277` (benchmark restatement at 137,357 tok, 19,925/18,982 pk:ship, 14,010-token Level 3 ceremony in both shells), `0d17e6d` (trailing-whitespace cleanup in three status-owner fixtures), `8f86df8` (initial Task Record evidence), `b442512` (leading-zero rejection and manifest-parent containment in both twins, with regressions), `4265325` (reference-link harness stubs for the new specification target), `7ec2fad` (prior Task Record update), `34701b3` (reference-harness CI evidence update), `e99ebbd` (PR #890 Bash 3.2 portability, filename-stem check, OWNER_UNREGISTERED scan, and <version>.json + new fixtures; worker commit `eff82a2`), `7c192f3` (PR #890 PowerShell parity for filename-stem check, OWNER_UNREGISTERED scan, and tests; worker commit `d35036e`), `512935a` (PR #890 spec, `workflows/ship.md` consumer blocker, and `CHANGELOG.md`; worker commit `8ef6a88`), `0897953` (separate `docs/BENCHMARKS.md` restatement at 137,544 tok and 20,113/19,170 pk:ship; worker commit `d2875e0`), `8f9d22e` (Task Record update), `67de2f9` (`docs/BENCHMARKS.md` anchor fix replacing `8ef6a88` with `512935a`), `44bca6b` (`docs/BENCHMARKS.md` anchor commit), and `7b722e5` (final PR #890 Task Record commit); merged to `main` at `f4b2043` (2026-12-06 22:13 UTC).
- **Pull Request Evidence**: `PR #890 (https://github.com/lowqualityloey/promptkit-os/pull/890, `Refs #884`, final head `7b722e5`) — merged to `main` via merge commit `f4b2043` (2026-12-06T22:13:55Z); issue `#884` closed at `2026-12-06T22:14:02Z`.`
- **Release Evidence**: `N/A — pending v2.11.0 release evaluation (PR #890 merged to main at f4b2043; not yet tagged or published).`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `27 files (including two new regression fixture directories filename-mismatch/ and unregistered-owner/): two validators, two manifest fixture harnesses, two reference-link harness stubs, twelve fixture files, one specification, the CI workflow, ship and checklist documentation, the changelog, the benchmark restatement and its ceremony baseline, and the Task Record.`
- **Completion Decision and Timestamp**: `Pre-merge: awaiting_review; Swarm coordinator + worker agents; 2026-12-06 21:31 UTC. Post-merge completion: completed; PR #890 merged to main at f4b2043 (2026-12-06T22:13:55Z), final PR CI run #1534 (47706840236) passed 12/12, main push CI run #1535 (47708810374) passed, and issue #884 closed (2026-12-06T22:14:02Z).`
- **Completion Exception**: `None.`
