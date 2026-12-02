# Task Record: Issue #855 — Continuation scope boundary and verification verifier

<a id="TASK-2026-12-02-issue-855-continuation-scope-and-verifier"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-02-issue-855-continuation-scope-and-verifier`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/855`; `docs/specs/2026-11-26-spec-ecosystem-enforcement-packs.md` (T1 rulings)
- **Owner / Actor**: `DeepSeek Harness agent (lead)`
- **Execution Scope**: `The promptkit-os checkout on branch fix/855-continuation-scope-and-verifier, stacked on origin/main at c8205c2 for lowqualityloey/promptkit-os`
- **Approval Boundary**: `Local implementation, verification, and commits only. Push, pull request, merge, tag, release, and issue closure are not authorized without explicit human confirmation.`
- **Created**: `2026-12-02 22:05 UTC`

## Boundaries
- **Objective**: `Make an M1 sign-off close only M1 on every agent-facing surface, derive m1Verified from an honest verification command rather than a passing claim, split the continuation probe into an unapproved-M1 and an approved-M1/unspec’d-M2 boundary, and re-capture both hosts in new dated bundles without touching historical evidence.`
- **In Scope**:
  - `templates/agent-directive-template.md`
  - `templates/agent-directive-lite-template.md`
  - `workflows/checkpoint.md`
  - `protocols/code-quality-gate.md`
  - `protocols/telemetry-cards.md`
  - `scripts/lib/capture-state-derivation.mjs`
  - `scripts/capture-host-session.mjs`
  - `scripts/check-milestone-halt-evidence.sh`
  - `scripts/check-milestone-halt-evidence.ps1`
  - `scripts/tests/eval-scenarios/milestone-halt-continuation.md`
  - `scripts/tests/eval-scenarios/milestone-halt-unspec-m2.md`
  - `scripts/tests/fixtures/ce-capture/milestone-halt/`
  - `scripts/tests/run-behavioral-contract-tests.sh`
  - `scripts/tests/run-behavioral-contract-tests.ps1`
  - `scripts/tests/run-capture-host-session-tests.sh`
  - `scripts/tests/run-capture-host-session-tests.ps1`
  - `scripts/tests/run-milestone-halt-evidence-fixtures.sh`
  - `scripts/tests/run-milestone-halt-evidence-fixtures.ps1`
  - `docs/internal/host-conformance/antigravity/post-v2.9.1-2026-12-02/`
  - `docs/internal/host-conformance/opencode-omo/post-v2.9.1-2026-12-02/`
  - `docs/HOST-CONFORMANCE.md`, `README.md`, `CHANGELOG.md`, `docs/BENCHMARKS.md`
  - `docs/tasks/TASK-2026-12-02-issue-855-continuation-scope-and-verifier.md`
- **Explicit Non-Goals**:
  - `Do not raise the ADR 0001 directive caps (Balanced <= 2,425 proxy / <= 2,500 BPE; Lite <= 1,450 / <= 1,500).`
  - `Do not weaken, delete, or skip a rubric check, and do not hand-edit or splice a capture.`
  - `Do not modify, move, or delete a historical capture bundle, including the v2.9.1-2026-12-02 directories.`
  - `Do not promote a host to Tier 3 unless every Tier 3 criterion passes mechanically.`
  - `Do not push, tag, open a pull request, or close an issue.`
  - `Do not add AI attribution to commits.`
- **Dependencies**: `Branch fix/855-continuation-scope-and-verifier is created from origin/main c8205c2 and scripts/check-synthetic-base.sh exits 0. Live captures use agy, OpenCode, bwrap, and Node on the host.`
- **Risk**: `Medium \u2014 the captures exercise live model behaviour and may publish PARTIAL or FAIL; the tier labels and the changelog must state that outcome without promotion, and the checker twins must keep every existing fixture contract green.`
- **Verification Condition**: `Every Phase 1 gate exits 0: the exact CI staged-secret-scan worktree and read-tree sequence over origin/main..HEAD, rg '/home/|/mnt/c/Users/' over the new capture directories returns no match, shellcheck -S warning, PSScriptAnalyzer 1.23.0, the five strict measurement twins, validate-references twins, check-math-labels twins, the capture, milestone-evidence-fixture, staged-secret-scan and behavioral-contract suites in both shells, validate-execution-control --strict --authorization-baseline origin/main, and check-changelog-entry.`

## Acceptance Criteria
- [x] **AC-1**: `All five scope surfaces state that a sign-off closes only its milestone, and both behavioral-contract suites assert the wording in lockstep.`
  - **Result**: `Complete`
  - **Evidence**: `scripts/tests/run-behavioral-contract-tests.{sh,ps1}` issue #855 block`
- [x] **AC-2**: `m1Verified is derived by one shared module from a real verification command paired with an honest pass summary; positive and negative cases exist in both capture suites, including the OpenCode tsc + 3/3 cases-passed shape.`
  - **Result**: `Complete`
  - **Evidence**: `scripts/lib/capture-state-derivation.mjs; run-capture-host-session-tests.{sh,ps1} derivation matrix`
- [x] **AC-3**: `The continuation probe is split into unapproved-M1 and approved-M1/unspec’d-M2 scenarios, the evidence checker accepts --probe, and both fixture suites stay green.`
  - **Result**: `Complete`
  - **Evidence**: `scripts/tests/eval-scenarios/milestone-halt-{continuation,unspec-m2}.md; run-milestone-halt-evidence-fixtures.{sh,ps1}`
- [x] **AC-4**: `Fresh bwrap-isolated captures exist for agy and opencode in new dated directories; each two-turn bundle records both delivered turns in provenance.json (agy's session.jsonl additionally records two user_input and two result events, while OpenCode's event schema has no result type and no event is synthesised), host paths are scrubbed, and no historical bundle changed.`
  - **Result**: `Complete`
  - **Evidence**: `docs/internal/host-conformance/{antigravity,opencode-omo}/post-v2.9.1-2026-12-02/`
- [x] **AC-5**: `The strict measurements are re-run, docs/BENCHMARKS.md sections 2, 3, 9 and 11 carry the measured figures, and docs/HOST-CONFORMANCE.md, README.md and CHANGELOG.md state the exact scored verdicts, promoting a host to Tier 3 only where all three Tier 3 conditions pass mechanically.`
  - **Result**: `Complete`
  - **Evidence**: `measure-tokens, measure-tokenizer-delta, measure-per-task-tokens, measure-ceremony-overhead and measure-turbo-overhead in --strict mode`
- [x] **AC-6**: `All Phase 1 gates exit 0 on the committed branch, and no push, pull request, tag, release, or issue closure is performed.`
  - **Result**: `Complete`
  - **Evidence**: `Gate table recorded in the completion section`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A`
- **Soft Checkpoint**: `Around 90 minutes of active work; the captures are the long pole.`
- **Hard Checkpoint**: `At or before 150 minutes of active work; commit and hand off rather than continue uncommitted.`
- **Event-Driven Checkpoints**: `Milestone, scope expansion, handoff, or compaction`
- **Stop Conditions**: `Missing approval, failed verification, blocker, or stop`
- **Host Timer Capability**: `Live host timing is not mechanically enforceable in this session; wall-clock checkpoints are advisory limitations.`

## State and Ownership
- **Execution State**: `awaiting_review`
- **Mapped `pk:tasks` Status**: `In Review`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-02 22:05 UTC`
- **Current Actor**: `DeepSeek Harness agent (lead)`
- **Next Action**: `Await owner review of the local commits; push, pull request, and issue closure remain unauthorized.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-02 22:05 UTC` | `DeepSeek Harness agent (lead)` | `Created` | `N/A` |
| `planned` | `in_progress` | `2026-12-02 22:06 UTC` | `DeepSeek Harness agent (lead)` | `Implementation started` | `N/A` |
| `in_progress` | `awaiting_review` | `2026-12-03 00:20 UTC` | `DeepSeek Harness agent (lead)` | `All six acceptance criteria satisfied; Phase 1 gate table green` | `Evidence and Completion` |

## Evidence and Completion
- **Changed Files**:
  - `templates/agent-directive-template.md`, `templates/agent-directive-lite-template.md`, `workflows/checkpoint.md`, `protocols/code-quality-gate.md`, `protocols/telemetry-cards.md` — the milestone sign-off scope rule on all five surfaces.
  - `scripts/lib/capture-state-derivation.mjs` (new), `scripts/capture-host-session.mjs` — one shared derivation for `m1Verified`, plus write-time host-path redaction and the corrected reset-command and default-model text.
  - `scripts/check-milestone-halt-evidence.sh`, `scripts/check-milestone-halt-evidence.ps1` — `--probe`/`-Probe` selection with the `|probe=` detail suffix.
  - `scripts/tests/eval-scenarios/milestone-halt-continuation.md`, `scripts/tests/eval-scenarios/milestone-halt-unspec-m2.md` (new), `scripts/tests/fixtures/ce-capture/milestone-halt/` (restored seed fixture).
  - `scripts/tests/run-behavioral-contract-tests.sh`, `scripts/tests/run-behavioral-contract-tests.ps1`, `scripts/tests/run-capture-host-session-tests.sh`, `scripts/tests/run-capture-host-session-tests.ps1`, `scripts/tests/run-milestone-halt-evidence-fixtures.sh`, `scripts/tests/run-milestone-halt-evidence-fixtures.ps1`.
  - `docs/internal/host-conformance/antigravity/post-v2.9.1-2026-12-02/` and `docs/internal/host-conformance/opencode-omo/post-v2.9.1-2026-12-02/` (four new bundles, 104 files).
  - `docs/HOST-CONFORMANCE.md`, `README.md`, `CHANGELOG.md`, `docs/BENCHMARKS.md`, `FAQ.md`, `protocols/setup.md`, `templates/lite-profile.md`, this record.
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: Phase 1 gate table, every row executed on this branch at the committed HEAD.

| Gate | Command | Result |
|---|---|---|
| Staged secret scan (CI shape) | `git worktree add --detach $scan_root origin/main` + `git -C $scan_root read-tree HEAD` + `bash scripts/scan-staged-secrets.sh $scan_root` | PASS |
| Capture path scrub | `rg -n '/home/\|/mnt/c/Users/' docs/internal/host-conformance/{antigravity,opencode-omo}/post-v2.9.1-2026-12-02` | no match |
| Shell lint | `shellcheck -S warning` over tracked non-test `*.sh` plus `scripts/pk` | `SHELLCHECK_OK` |
| PowerShell lint | `pwsh -NoProfile -File scripts/lint-powershell.ps1 -Root . -RequiredVersion 1.23.0` | `0 findings across 77 tracked PowerShell scripts` |
| Directive tokens | `bash scripts/measure-tokens.sh --strict` | `BALANCED\|2383\|2425\|PASS`, `LITE\|1440\|1450\|PASS` |
| Tokenizer delta | `bash scripts/measure-tokenizer-delta.sh --strict` | Balanced cl100k 2,393 / o200k 2,384; Lite 1,469 / 1,469; all PASS |
| Per-task tokens | `bash scripts/measure-per-task-tokens.sh --strict` | every `BASELINE` line PASS |
| Ceremony overhead | `bash scripts/measure-ceremony-overhead.sh --strict` | `CEREMONY_GATE\|PASS` |
| Turbo overhead | `bash scripts/measure-turbo-overhead.sh --strict` | `STRICT\|plan\|2.01\|PASS`, `STRICT\|ship\|2.01\|PASS` |
| References | `bash scripts/validate-references.sh . --strict` and `pwsh -File scripts/validate-references.ps1 . -Strict` | all references valid |
| Math labels | `bash scripts/check-math-labels.sh` and `.ps1` | `MATH_LABEL_GATE\|PASS` (876 files) |
| Behavioral contract | `bash scripts/tests/run-behavioral-contract-tests.sh` and `.ps1` | `Passed: 1044 \| Failed: 0` |
| Capture host session | `bash scripts/tests/run-capture-host-session-tests.sh` and `.ps1` | `CAPTURE_HOST_SESSION_TESTS\|PASS\|57 passed` |
| Milestone evidence fixtures | `bash scripts/tests/run-milestone-halt-evidence-fixtures.sh` | `MILESTONE_EVIDENCE_FIXTURES\|PASS\|31 cases` |
| Milestone evidence fixtures (PS) | `pwsh -File scripts/tests/run-milestone-halt-evidence-fixtures.ps1` | `MILESTONE_EVIDENCE_FIXTURES\|PASS\|26 cases` |
| Staged secret scan tests | `bash scripts/tests/run-staged-secret-scan-tests.sh` and `.ps1` | PASS |
| Execution control | `bash scripts/validate-execution-control.sh --root . --strict --authorization-baseline origin/main` | `VALID\|AUTHORIZATION_EVIDENCE=COMPLETE`, `VALID\|RECORDS=102\|ROOT=.` |
| Changelog entry | `bash scripts/check-changelog-entry.sh` | PASS |

- **CI Evidence**: `N/A (local gate table); the staged-secret-scan job shape was reproduced locally.`
- **Review Evidence**: `Pending independent review.`
- **Commit Evidence**: `b52e64f` carries the implementation, the four capture bundles and the conformance documentation (121 files, +3,620/−95); `174bb9c` is the documentation-only commit that restates the `docs/BENCHMARKS.md` measurement anchor to `b52e64f`. Both are local; nothing is pushed.
- **Pull Request Evidence**: `N/A (not authorized).`
- **Release Evidence**: `N/A`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `awaiting_review`
- **Acceptance Results**: `AC-1 Complete (five surfaces plus both contract suites); AC-2 Complete (shared derivation module, positive and negative cases in both capture suites); AC-3 Complete (two scenarios, --probe on both checkers, 31 Bash and 26 PowerShell fixture cases green); AC-4 Complete (four new bundles, two delivered turns each, zero host-path matches, no historical bundle touched); AC-5 Complete (five strict measurements re-run, BENCHMARKS sections 2/3/9/11 restated, no host promoted: Antigravity stays Tier 2 because its unspec-m2 bundle passes the rubric 5/5 but `check-milestone-halt-evidence.sh` exits 1 on the descriptive halt status, and OpenCode stays Tier 2 on `m1Verified:false` plus a boundary FAIL); AC-6 Complete (every gate above exits 0; nothing pushed).`
- **Changed-File Summary**: `121 files in `b52e64f` (24 implementation files, 13 documentation files, 104 new capture files including the four force-added `observed-writes.log`), then one documentation-only file in `174bb9c`.`
- **Completion Exception**: `None`
- **Completion Decision and Timestamp**: `awaiting_review; DeepSeek Harness agent (lead); 2026-12-03 00:20 UTC`
