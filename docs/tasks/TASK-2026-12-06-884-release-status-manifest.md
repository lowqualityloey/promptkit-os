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
- **Risk**: `A permissive owner check could let a stale README or STATE.md pass, and a hand-edited manifest could be mistaken for approval. The validator therefore requires exact agreement on six fields per owner, treats the manifest as a status projection rather than approval, rejects duplicate or unknown keys, fails closed on unreadable or symlinked inputs, rejects leading-zero integers, resolves the manifest parent before use so a symlinked parent cannot escape the root, and keeps the Markdown release record authoritative for approval evidence.`
- **Verification Condition**: `Both twins accept every valid lifecycle fixture and reject every single stale owner field; the manifest covers candidate, approved, tagged, and published lifecycle transitions with all required fields; the Bash validator needs only POSIX tools and the PowerShell twin needs only PowerShell 7; workflows/ship.md, the specification, the checklist, CHANGELOG.md, and the benchmark restatement agree; and every required Bash and PowerShell gate in the verification table passes at the final head, and leading-zero integers and escaping manifest parents are rejected with exit 2.`

## Acceptance Criteria
- [x] **AC-1**: The canonical consumer manifest schema covers the candidate -> approved -> tagged -> published lifecycle and every required release-status field.
  - **Result**: Complete
  - **Evidence**: `docs/specs/issue-884-release-status-manifest.md` defines the canonical path `docs/releases/<version>.json` and the 18 required keys: `schema_version`, `repository`, `version`, `tag`, `commit_sha`, `status`, `created_at`, `approved_at`, `tagged_at`, `published_at`, `approval_ref`, `ci_run_url`, `asset_path`, `asset_size_bytes`, `asset_sha256`, `source_url`, `mirror_url`, and `status_owners`. The lifecycle states and timestamp progression are documented, tag must equal `v<version>`, commit and asset hashes are validated, and the manifest is explicitly a status projection rather than approval evidence.
- [x] **AC-2**: Bash and PowerShell validator twins enforce the same contract, stay macOS/BSD-safe, and add no Node.js requirement.
  - **Result**: Complete
  - **Evidence**: `scripts/validate-release-manifest.sh` uses a dependency-free flat-JSON parser and POSIX tools only, with no jq, Python, or Node.js. `scripts/validate-release-manifest.ps1` uses `System.Text.Json.JsonDocument` so timestamps stay strings and duplicate keys remain detectable. Both support `--root`, `--manifest`, `--print-block`, and help; exit 0 means valid, exit 1 means a manifest or owner mismatch, and exit 2 means usage, input, or parse failure. Discovery requires exactly one manifest; an explicit manifest must be relative and non-symlinked. Each owner must be a regular, unique, root-relative file with one marked block and six matching fields: version, tag, commit, status, asset_size_bytes, and asset_sha256. The Bash parser rejects JSON integers with a leading zero, and both twins resolve every component of the manifest's parent directory before use so a symlinked parent cannot escape `--root`; both conditions fail closed with exit 2.
- [x] **AC-3**: Dual-shell fixtures prove a valid manifest passes and any single stale status owner fails.
  - **Result**: Complete
  - **Evidence**: `scripts/tests/run-release-manifest-tests.sh` reports `Passed: 70 | Failed: 0 | Skipped: 0` and `scripts/tests/run-release-manifest-tests.ps1` reports `Passed: 70 | Failed: 0 | Skipped: 0`. Fixtures under `scripts/tests/fixtures/release-manifest/` cover a published 1.2.3 manifest with three owners, a candidate 2.0.0, an approved 2.1.0, and a tagged 2.2.0. Regressions cover a stale version, stale commit, stale status, stale asset size, stale SHA-256, a missing block, duplicate blocks, duplicate and unknown manifest keys, malformed JSON, leading-zero integers, an escaping manifest parent, invalid dates, non-monotonic timestamps, missing owners, symlinked owners, path traversal, an absolute or symlinked explicit manifest, zero and multiple discovered manifests, empty owners, and help/usage exit codes.
- [x] **AC-4**: The release workflow, checklist, specification, changelog, and benchmark figures document the consumer-only contract consistently.
  - **Result**: Complete
  - **Evidence**: `workflows/ship.md` carries a "Consumer Release Status Manifest (consumer repositories only)" subsection with the lifecycle, owner reconciliation, `--print-block` workflow, installed and source-checkout commands, exit codes, and the statement that kit Markdown records remain authoritative. `templates/release-checklist.md` adds the consumer manifest and validation checklist items. `CHANGELOG.md` carries one `[Unreleased] ### Added` bullet for #884. `docs/BENCHMARKS.md` anchors at `80b44f6` with the full workflow set at 137,357 tok, core-six at 38,246 tok, `pk:ship` at 19,925/18,982 tok, and Level 3 ceremony at 14,010 tok / band 14,989–19,490. `.github/workflows/ci.yml` runs both fixture harnesses.
- [x] **AC-5**: Every required Bash and PowerShell gate passes locally at the final head, and the branch is pushed with a pull request opened for owner review; no merge, tag, release, deployment, or issue closure.
  - **Result**: Complete
  - **Evidence**: The verification table below records the final local results, including both manifest suites at 70/70, both behavioral suites at 1205/0, both doctor suites at 84/84, strict execution-control and reference validation in both shells, token, ceremony, and turbo strict gates, release-record validation, the changelog gate, lint, YAML, attribution, and whitespace checks. The branch is pushed and pull request #890 (referencing issue #884) is open for owner review; both reference-link harnesses pass 10/10 after stubbing the new specification target; no merge, tag, release, deployment, or issue closure.

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `Initial batch: schema, both validators, fixtures and both fixture harnesses, CI wiring, specification, ship and checklist documentation, changelog, benchmark restatement, then this record. Review-fix batch: leading-zero rejection in the Bash parser, manifest-parent containment in both twins, matching regressions in both harnesses, then updated record and remote delivery.`
- **Soft Checkpoint**: `After both manifest fixture suites reach 70/70 and both behavioral suites remain at 1205/0.`
- **Hard Checkpoint**: `Before the benchmark and record commits, so the published figures and this record match the committed validators.`
- **Event-Driven Checkpoints**: `A gate that cannot pass without weakening a fixture or an owner check stops the work rather than being relaxed.`
- **Stop Conditions**: `A gate that cannot pass without weakening the manifest contract; any merge, tag, release, deployment, or issue closure without explicit human confirmation. Push and pull-request creation are authorized for owner review.`
- **Host Timer Capability**: `Live host timing and forced termination are not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-06 13:00 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Report the branch head, commit list, Bash-versus-PowerShell gate table, pull-request URL, and CI result, then stop for merge approval. Merge, tag, release, deployment, and issue closure remain unauthorized.`

### Transition History

| Previous State | New State | Timestamp | Actor | Reason | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `N/A` | `planned` | `2026-12-06 13:00 UTC` | `DeepSeek Harness agent (lead)` | `Created from issue #884 and Locked Decision 2` | `origin/main 37bd04f` |
| `planned` | `in_progress` | `2026-12-06 13:05 UTC` | `DeepSeek Harness agent (lead)` | `Schema, validators, fixtures, tests, and documentation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-06 14:45 UTC` | `DeepSeek Harness agent (lead)` | `All acceptance criteria satisfied; both shells and every repository gate green` | `80b44f6, 3190277, 0d17e6d` |
| `awaiting_review` | `in_progress` | `2026-12-06 15:35 UTC` | `DeepSeek Harness agent (lead)` | `Owner requested leading-zero and manifest-parent containment fixes after review` | `b442512` |
| `in_progress` | `awaiting_review` | `2026-12-06 15:45 UTC` | `DeepSeek Harness agent (lead)` | `Both fixes verified; both manifest suites now 70/70` | `b442512` |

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
- **Checkpoint Records**: `Initial soft checkpoint after both manifest suites reached 66/66; after the review fixes both suites reached 70/70 and both behavioral suites remained at 1205/0. Hard checkpoint before the benchmark and record commits: the 137,357-token full set, 38,246-token core-six, 19,925/18,982 pk:ship payload, and 14,010-token Level 3 ceremony were measured live and restated in a separate benchmark commit.`
- **Handoff Records**: `None.`
- **Verification Evidence**:

| Gate | Command | Result |
| :--- | :--- | :--- |
| Manifest fixtures (Bash) | `bash scripts/tests/run-release-manifest-tests.sh` | `Passed: 70 \| Failed: 0 \| Skipped: 0` |
| Manifest fixtures (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-release-manifest-tests.ps1` | `Passed: 70 \| Failed: 0 \| Skipped: 0` |
| Behavioral contract (Bash) | `bash scripts/tests/run-behavioral-contract-tests.sh` | `Passed: 1205 \| Failed: 0` |
| Behavioral contract (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-behavioral-contract-tests.ps1` | `Passed: 1205 \| Failed: 0` |
| Doctor fixtures (Bash) | `bash scripts/tests/run-doctor-tests.sh` | `Passed: 84 \| Failed: 0 \| Skipped: 0` |
| Doctor fixtures (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-doctor-tests.ps1` | `Passed: 84 \| Failed: 0 \| Skipped: 0` |
| Reference-link harness (Bash) | `bash scripts/tests/run-reference-link-tests.sh` | `Passed: 10 \| Failed: 0` |
| Reference-link harness (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/tests/run-reference-link-tests.ps1` | `Passed: 10 \| Failed: 0` |
| Execution control (Bash) | `bash scripts/validate-execution-control.sh --root . --strict` | `VALID\|RECORDS=110\|ROOT=.` |
| Execution control (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-execution-control.ps1 -Root . -Strict` | `VALID\|RECORDS=110\|ROOT=.` |
| Reference validation (Bash) | `bash scripts/validate-references.sh . --strict` | exit 0, all references valid |
| Reference validation (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-references.ps1 -PromptKitDir . -Strict` | exit 0, all references valid |
| Invocation manifest (Bash) | `bash scripts/validate-workflow-invocation.sh --root .` | `PASS\|26 rows (5 user-only, 21 model-invocable)` |
| Invocation manifest (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-workflow-invocation.ps1 -Root .` | `PASS\|26 rows (5 user-only, 21 model-invocable)` |
| Token budgets (Bash) | `bash scripts/measure-tokens.sh --strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Token budgets (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-tokens.ps1 -Strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Full workflow set | `bash scripts/measure-tokens.sh` | 137,357 tok |
| Core-six and per-task | `bash scripts/measure-per-task-tokens.sh` | 38,246 tok; `pk:fix` 11,722/10,779, `pk:plan` 21,483/20,540, `pk:ship` 19,925/18,982 |
| Ceremony overhead (Bash) | `bash scripts/measure-ceremony-overhead.sh --strict` | `CEREMONY_GATE\|PASS`, L3 14,010 tok |
| Ceremony overhead (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-ceremony-overhead.ps1 -Strict` | `CEREMONY_GATE\|PASS`, L3 14,010 tok |
| Turbo bounds (Bash) | `bash scripts/measure-turbo-overhead.sh --strict` | `pk:ship` 22,558–40,100 tok, 1.13x–2.01x, PASS |
| Turbo bounds (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/measure-turbo-overhead.ps1 -Strict` | `pk:ship` 22,558–40,100 tok, 1.13x–2.01x, PASS |
| Kit release records (Bash) | `bash scripts/validate-release-records.sh --root .` | exit 1; `FAILED\|ERRORS=37\|RECORDS=141`, all 37 diagnostics grandfathered historical records |
| Kit release records (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/validate-release-records.ps1 -Root .` | exit 1; `FAILED\|ERRORS=37\|RECORDS=141`, all 37 diagnostics grandfathered historical records |
| Release validation output (Bash) | `bash scripts/check-release-validation-output.sh --exit-code 1 --input-file /tmp/pr4-rr-sh.txt` | exit 0; `All non-grandfathered release records passed validation (all diagnostics grandfathered).` |
| Release validation output (PowerShell) | `/usr/bin/pwsh -NoProfile -File scripts/check-release-validation-output.ps1 -ExitCode 1 -InputPath /tmp/pr4-rr-ps.txt` | exit 0; `All non-grandfathered release records passed validation (all diagnostics grandfathered).` |
| Changelog entry | `bash scripts/check-changelog-entry.sh --base origin/main --head HEAD` | `CHANGELOG_GATE\|PASS` |
| AI attribution | `git log --format=%B origin/main..HEAD \| bash scripts/check-ai-attribution.sh --root . --stdin` | `AI_ATTRIBUTION\|SKIP\|host-default\|./PROMPTKIT.md` |
| Shell lint | `shellcheck -S warning scripts/validate-release-manifest.sh scripts/tests/run-release-manifest-tests.sh scripts/measure-ceremony-overhead.sh` | no findings; exit 0 |
| PowerShell lint | `Invoke-ScriptAnalyzer` with `PSScriptAnalyzerSettings.psd1` | 0 findings |
| Workflow YAML | `python3 -c 'import yaml; yaml.safe_load(open(".github/workflows/ci.yml"))'` | `YAML_OK` |
| Whitespace | `git diff origin/main...HEAD --check` | exit 0 |
- **CI Evidence**: `Push and pull-request creation are authorized. CI run 47670311569 failed the reference-link harness on workflows/ship.md:267 because the new docs/specs/issue-884-release-status-manifest.md target was not stubbed in the fixture; both harness stubs were extended (4265325) and now pass 10/10 in both shells. The rerun result is reported in the final handoff. The two manifest fixture harnesses are wired into .github/workflows/ci.yml for both Linux and Windows jobs.`
- **Review Evidence**: `Owner review is pending. No merge, tag, release, deployment, or issue closure was performed.`
- **Commit Evidence**: `80b44f6` (schema, both validators, fixtures, both fixture harnesses, CI wiring, specification, ship and checklist documentation, and changelog), `3190277` (benchmark restatement at 137,357 tok, 19,925/18,982 pk:ship, 14,010-token Level 3 ceremony in both shells), `0d17e6d` (trailing-whitespace cleanup in three status-owner fixtures), `8f86df8` (initial Task Record evidence), `b442512` (leading-zero rejection and manifest-parent containment in both twins, with regressions), `4265325` (reference-link harness stubs for the new specification target), and this evidence-update record commit.
- **Pull Request Evidence**: `Pull request #890 (https://github.com/lowqualityloey/promptkit-os/pull/890) is open for owner review. No merge, tag, release, deployment, or issue closure.`
- **Release Evidence**: `Not authorized.`
- **Blocker and Resume Condition**: `None.`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Complete; AC-2 Complete; AC-3 Complete; AC-4 Complete; AC-5 Complete.`
- **Changed-File Summary**: `25 files across eight commits, including two Task Record updates: two validators, two manifest fixture harnesses, two reference-link harness stubs, ten fixture files, one specification, the CI workflow, ship and checklist documentation, the changelog, the benchmark restatement and its ceremony baseline, the fixture whitespace cleanup, and the Task Record.`
- **Completion Decision and Timestamp**: `awaiting_review; DeepSeek Harness agent (lead); 2026-12-06 16:15 UTC`
- **Completion Exception**: `None.`
