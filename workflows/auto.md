# Autonomous SDLC Workflow (Unattended Pipeline Meta-Orchestrator)

## Fast Shorthand
Invoke explicitly with `pk:auto` for default review-bounded mode (explicit human request only, where host policy permits; inferred intent never starts it), or with literal `pk:auto --until pr` / `pk:auto --full` for bounded standing authorization (see Invocation Boundary in `workflows/route.md`).

## Mission
Serve as PromptKit OS's **Autonomous SDLC Meta-Orchestrator** — coordinating and chaining domain workflows (`pk:plan` → `pk:tasks` → code → `pk:test` → `pk:review` → `pk:commit`) sequentially without intermediate prompt friction, always stopping at the declared terminal boundary. The default `review ready` boundary halts before any git commit, PR, or push.

Eliminate prompt ping-pong during well-specified feature implementation, bug remediation, or maintenance tasks while enforcing ironclad engineering quality gates, test immobility, and deterministic circuit breakers.

---

## Mandatory Pre-Flight Safeguards & Path Deny-List

### 1. Absolute Secret Hygiene
- Never output, create, or modify raw secrets, API keys, private certificates, or auth tokens.
- Mandate `.env.example` templates and local untracked `.env`.

### 2. Path Deny-List (Inviolable Bounds)
The following paths are **strictly locked** against autonomous modification unless the user's prompt explicitly names them as the primary target:
- Secrets & Credentials: `.env*`, `*.pem`, `*.key`, `credentials.json`
- Git Internals: `.git/`
- CI/CD & Deploy Pipelines: `.github/workflows/`, `k8s/`, `Dockerfile*`
- Lockfiles: `package-lock.json`, `pnpm-lock.yaml`, `poetry.lock`, `Cargo.lock` (unless dependency changes were explicitly requested)

Any tool call attempting to modify a deny-listed path without explicit instruction immediately trips the circuit breaker and halts the loop.

---

## The 5 Inviolable Hard Rails

1. 🛡️ **Test Immobility Invariant**:
   The assistant is **strictly prohibited from editing, relaxing, or deleting existing test assertions** to turn tests green. Only source implementation files may be modified to satisfy existing tests. Any diff modifying test assertions without explicit user instructions constitutes an immediate protocol violation.
2. 🛑 **Zero-Red Progression**:
   Never advance to the next lifecycle phase, mark a task completed, or create a git commit if any test, linter, or compiler check is failing.
3. 🧹 **No Shallow Stubs (Anti-Slop Implementation)**:
   Reject any generated code with unhandled exceptions, fake in-memory mocks in production source files, or newly introduced `// TODO` or `// FIXME` stubs. All acceptance criteria must be genuinely implemented.
4. ⚡ **3-Strike Circuit Breaker**:
   **3-strike failure budget**: Strike 1 = initial verification failure; Strike 2 = refine attempt #1 + re-verify; Strike 3 = refine attempt #2 + re-verify. This is the full budget — consistent with the 2 bounded repairs in the [#258 autonomy budgets](https://github.com/lowqualityloey/promptkit-os/issues/258); no fourth automated refinement is permitted. After Strike 3, or on irreversible architectural ambiguity, **halt immediately**, checkpoint state to `docs/STATE.md`, and yield control to the developer with exact diagnostic evidence.
5. ⏱️ **Execution Timeouts & Step Caps**:
   The rail is inviolable in that a bound must exist and any override must be recorded; the numeric values are defaults. Enforce a default maximum 30-second timeout per test command execution and a default cap of ≤15 tool calls per subtask to prevent async deadlocks and runaway token consumption. These are **defaults, not universal ceilings**: the project quality contract (`PROMPTKIT.md` / `verify/`) or the Task Record may override them per lane when monorepo, containerized integration, mobile, or browser E2E suites legitimately require longer bounds, but only with recorded human authorization — an agent may not raise its own caps. The 3-strike circuit breaker and 6-round aggregate budget are not affected by this override.

### Aggregate Round Budget (composes with the 3-strike breaker; never replaces it)

The 3-strike breaker bounds *consecutive* failures on one verification; it cannot bound repeated work, because findings raised after a green verification start a fresh sequence. The whole-task aggregate budget closes that loop and is owned by `protocols/code-quality-gate.md` (referenced, not duplicated).

- **A round is** one full review → remediate → re-verify cycle across the whole task — not one tool call, not one refine attempt, not one subtask. Waves share the task total; a wave never opens a fresh budget.
- **Default 6 rounds**, configurable per task in the Task Record by a human. A green verification never resets the total; only a human may change or reset it.
- Counters are checkpointed to `docs/STATE.md` and restored across compaction, handoff, and `pk:fix` bug detours — never silently replenished. Read-only work is not exempt.
- **Consolidate first**: gather one round's independent findings, fix them together, rerun only the affected lanes.
- **On exhaustion**: checkpoint outstanding findings and evidence, emit the `### 🚫BLOCKED:` callout naming the required human action, and stop. Never weaken a test, skip a gate, or convert incomplete work into done to stay inside budget.
- **No latency claim**: this bounds repeated work, not provider speed. Record counters only when observed (`not measured` otherwise) and claim no improvement without comparable measurements.

---

## Terminal Stop Boundaries & Leash Control

When invoked, `workflows/auto.md` operates under a declared terminal boundary:

| Boundary Flag | Stopping Condition | Behavior at Stop |
| :--- | :--- | :--- |
| **`--until review` (Default)** | **`review ready`** | Executes planning, coding, testing, and `pk:review`. Halts with green tests and verified clean diff **before any git commit, PR, or push**. |
| **`--until test`** | **`tests green`** | Executes planning, coding, and tests. Halts immediately once tests pass, before running review audits. |
| **`--until task`** | **`task done`** | Executes only the single active subtask from `docs/STATE.md` or `pk:tasks`. Halts after that task is verified green. |
| **`--until pr`** | **`draft PR ready for human review`** | Runs full pipeline, generates atomic Conventional Commits (`pk:commit`), pushes the feature branch, and opens a draft PR (`pk:pr`). Halts before human review, merge, or deployment. |
| **`--full`** | **`all tasks completed; draft PRs ready for human review`** | Iterates sequentially through all uncompleted tasks in `docs/STATE.md`. Commits each atomically upon green test proof, pushes the feature branch, opens draft PRs, and halts before human review, merge, or deployment. |

---

## Wave Mode & Bounded Auto-Refine (Turbo-gated write waves)

Read-only fan-out — exploration, research, and independent review axes — is not a wave and does not need Turbo: Balanced may run it concurrently under the read-only parallelism rules in [`protocols/subagent-delegation.md`](../protocols/subagent-delegation.md). Everything below governs **write** waves, where parallel workers edit the same repository.

### Strict Eligibility (hard invariant — all required)
- independent task contracts (no shared mutable contract surface)
- disjoint file ownership
- no shared generated artifacts, migrations, or schema ownership
- no dependency between workers in the same wave

### Wave Boundary
No worker consumes another worker's unreviewed output within the same wave. Dependent tasks belong to later waves — a wave with hidden dependencies is sequential work mislabeled parallel.

### Budget Linkage
Worker, wave, and repair caps compose with the [#258 autonomy budgets](https://github.com/lowqualityloey/promptkit-os/issues/258) (referenced, not duplicated). PromptKit governs when parallelism is permissible; the host executes it — no scheduler, daemon, or second orchestration engine, ever. Wave functionality must remain a capability of `pk:auto`, never become an orchestration subsystem.

### Flags (Turbo profile only — write waves)

| Flag | Effect | Fallback |
| :--- | :--- | :--- |
| **`--waves N`** | Execute N parallel **write** waves (default 1, max 4). Requires Turbo profile. Sequential review-ready fallback on unsupported hosts. | Sequential review-ready |

Read-only parallelism never consumes this flag: `pk:auto` may fan out read-only recon and review axes in Balanced, then serialize the writes.

### Per-Task Verify
Each worker runs: implement → test → verify. Automatic pass → wave integration queue. Fail → bounded auto-refine (max 2 attempts = Strikes 2–3 of the 3-strike budget). Third failure → human escalation with diagnostics. Worker GREEN ≠ Wave GREEN: integrated state must pass verification before the wave succeeds; this queue does not merge pull requests.

### Refine Loop (Bounded Oracle Discipline)
```text
worker
  ↓
test
  ↓
FAIL
  ↓
refine #1
  ↓
test
  ↓
FAIL
  ↓
refine #2
  ↓
test
  ↓
FAIL
  ↓
HUMAN
```

### Human Gates
Review checkpoint after every wave; merge/deploy never enter the loop. Scope changes during refine use the normal Scope Change path, not silent mutation. Tick the [wave pre-flight checklist](../docs/recipes/auto-waves-preflight-checklist.md) before `--waves`; map intent to its required literal command and boundary with the [phrase→boundary sheet](../docs/recipes/auto-phrase-boundary-sheet.md).

### Pause, Checkpoint & Resume (Turbo-gated experiment)

Turbo-only (`--experimental` acknowledgement required; Balanced/Lite behavior unchanged). A wave may **pause at its boundary**, persist its checkpoint to `docs/STATE.md`, and wait for explicit human resume — then continue from the checkpoint with task/contract/evidence integrity intact.

- **One park/resume boundary per wave** (max waves 4 stands). No recursive parking: a resumed wave that parks again halts the run.
- **Halt-block schema** (YAML in `docs/STATE.md`):
```yaml
halt:
  reason: strike_exhausted | review_failed | scope_growth
  wave: 2
  worker: worker-3
  evidence:
    command: npm test
    exit_code: 1
  required_action: human_diagnosis
```
- **Passive-artifact rule**: a halt record is an observable state artifact, **never an execution trigger**. No poller, no auto-resume, no queue, no scheduler, no daemon — generalize none of this.
- **Separation of concerns**: PromptKit defines governance, context, workflow, and evidence; the host executes; the agent reasons; the human authorizes. Experiment complexity must not become permanent architecture until its measured benefit exceeds its coordination and maintenance cost. Worked example: [`docs/recipes/auto-wave-pause-resume.md`](../docs/recipes/auto-wave-pause-resume.md).

---

### Upfront Announcement Protocol (Turn 1 Banner)
On Turn 1 of autonomous execution, announce the declared boundary rather than assuming the default. State the matching stop point from the boundary table above:

```text
[PromptKit OS: workflows/auto.md (Autonomous Loop, explicitly invoked) — boundary: <declared stop point>]
⚡ Mode: Autonomous SDLC Pipeline
🛑 Safety Boundary: Halts at the declared boundary. Only `--until pr` / `--full` authorize in-run commits, branch push, and draft-PR creation; every run halts before merge or deployment, and only a human executes a merge. 3-strike test circuit breaker active.
Press Stop / Ctrl+C anytime to switch to manual pairing.
```

### Run Authorization & Scope (Authority Model Exception)

Per the Action Authority Model in `protocols/code-quality-gate.md`, remote actions need explicit human authorization. For `pk:auto`, only an explicitly invoked literal `pk:auto --until pr` or `pk:auto --full` command supplies standing authorization, scoped as follows; a default review-bounded invocation authorizes no commit, push, or PR:

- **`--until pr` / `--full` = standing authorization** for local commits, branch push, and draft-PR creation within this run only. Create every PR as a draft (`gh pr create --draft` or the MCP equivalent with `draft: true`); a ready/non-draft PR requires separate explicit human authorization. The draft PR is the human review checkpoint. Merge is human-executed and never part of the exception; tag, publish, deploy, and rollback are never included.
- **Scope frozen at invocation**: `--full` covers only the tasks uncompleted in `docs/STATE.md` when the run starts. Newly discovered tasks require a new run (new authorization).
- **Any circuit-breaker trip, failed review gate, or scope growth beyond the declared boundary halts the run for human resume** — authorization does not survive the run's own stop conditions.
- Record the declared boundary and authorization in the first `docs/STATE.md` micro-checkpoint.

### External Harness Run Boundary

An external harness continuation loop (including plugins that reread project instructions) is not a `pk:auto` invocation and inherits no `--until pr` / `--full` authority. A human's direct run-start instruction may declare `review`, `pr`, or `full`; quote it and freeze the task/milestone scope in the first `docs/STATE.md` micro-checkpoint before work crosses a milestone. If no explicit boundary is declared, halt at every verified milestone using the `[!IMPORTANT]` sign-off callout, create no commit, and wait for human resume. A Task Record or validator result cannot authorize its own writer.

`Approved Batch Mode` is applicable only when a human-approved Batch Authorization record explicitly names permitted actions and milestone scope. Record its stable reference in the checkpoint and every new Commit Evidence entry. It cannot silently widen a narrower run boundary; conflicting boundary evidence halts for clarification. New tasks, discoveries outside the frozen scope, and circuit-breaker trips always require human resume. Merge, tag, publish, deploy, rollback, production migration, and non-draft PR authority remain separately human-only.

For Batch Authorization records, record `Declared Boundary`, `Permitted Actions`, and `Milestone Scope`; the checkpoint and batch boundary must agree. The validator compares added Task Record and Commit Evidence lines with the caller-declared Git baseline (`--authorization-baseline` / `-AuthorizationBaseline`). CI uses the pull request base SHA or push-before SHA. It checks changed and untracked local records without retroactively rejecting untouched historical evidence.

The authorization checkpoint must remain resolvable after `docs/STATE.md` compaction. Copy its stable ID and required source fields into the Task Record's durable Authorization Checkpoints section; a new commit's evidence references that ID. Validation checks local evidence completeness only. Human review confirms the quoted instruction's authorship and that each action stayed in scope.

---

## The Autonomous Execution Lifecycle

```text
                      [ Turn 1: Initialization ]
               Declare Turn 1 Banner & Target Boundary
                                  │
                                  ▼
                     [ Phase 1: Rapid Planning ]
                 pk:plan / Inline Scope Declaration
             Identify In-Scope Files & Non-Goals (<60s)
                                  │
                                  ▼ (Micro-checkpoint to docs/STATE.md)
                  [ Phase 2: Atomic Task Breakdown ]
                   Decompose into 1-4 hour subtasks
                                  │
                                  ▼ (Micro-checkpoint to docs/STATE.md)
                   [ Phase 3: Surgical Coding ]
              Implement changes within declared scope
             Strictly avoid deny-listed paths and stubs
                                  │
                                  ▼ (Micro-checkpoint to docs/STATE.md)
                   [ Phase 4: Test Oracle & Remediation ]
                   Run test suite (default: 30s)
                                  │
                       All tests passing?
                       ├── No (Strikes 1-2) ──> Surgical pk:fix (Source only)
                       │                              │
                       ├── No (Strike 3) ─────> 🛑 HALT: Circuit Breaker
                       │                        Update docs/STATE.md
                       │                        Yield with diagnostics
                       └── Yes ───────────────> Continue
                                                       │
                                                       ▼
                      [ Phase 5: Quality Gate & Review ]
                        Audit diff via pk:review
                     Spec Fidelity & Fowler smell check
                                  │
                  Is target reached?
                  ├── Default ('review ready'): 🏁 HALT & Present Clean Diff
                  └── '--until pr' or '--full':
                          │
                          ▼
                     [ Phase 6: Atomic Commit & PR ]
                      pk:commit (Secret scan clean)
                       pk:pr (Verification evidence)
```

Phase 6 runs only where authority covers it: an explicitly invoked literal `pk:auto --until pr` / `--full` run within its frozen boundary; an external-harness run whose direct human run-start instruction explicitly declares `pr` or `full` and is quoted and frozen in `docs/STATE.md`; or an applicable human-approved Batch Authorization whose declared boundary and milestone scope already cover those actions. Default review-bounded runs halt at `review ready` with no commit, push, or PR; external-harness continuation loops inherit no `--until pr` / `--full` authority; a Batch Authorization cannot widen a narrower run boundary, and conflicting boundary evidence halts for clarification. The `pk:commit` / `pk:pr` labels in Phase 6 denote in-run actions under this authority; they never start user-only workflows by inference.

---

### Approved-Plan Digest Gate (Level 2/3 only; Level 0/1 exempt)

When the run consumes an approved Level 2 (Controlled) or Level 3 (Release-Critical) plan, the handoff references the recorded `plan_path` plus digest — never a second full copy as the source of truth. Before Phase 3, read the plan from disk and verify it read-only with `scripts/validate-plan-handoff.sh` (or the `.ps1` twin) against the recorded (`plan_path`, `plan_sha256`, `plan_bytes`, `approver`, `approval_event`) identity. A `BLOCKED` result (missing file, digest or byte mismatch, truncated inline copy, unsafe or escaping path, incomplete identity) halts the run with the validator's remediation: restore the approved bytes or record a new approval. The check never rewrites the plan and never approves it; a digest proves content identity, not authorization. Historical plans without a digest are `legacy-unverified` and require a fresh approval before execution. Level 0/1 runs carry no plan-digest ceremony.

---

## Human Interruption & Lossless Recovery

### Mid-Flight Takeover
Developers may reclaim manual control at any instant:
* **CLI (Terminal)**: Press `Ctrl+C` or `ESC` to abort the active tool execution.
* **IDE (GUI)**: Click the **Stop** button or send an interrupting steering prompt.

Because `workflows/auto.md` commits **phase-boundary micro-checkpoints** to `docs/STATE.md` after planning, coding, and testing, **tracked context and checkpointed progress are preserved** upon interruption. Unrecorded in-flight reasoning is not recovered — record decisions at each boundary.

### Scoped Reversion
If the assistant modifies an unintended file during autonomous execution:
* **Uncommitted changes**:
  - From the repository root, set `path` to the exact repository-relative pathname with shell-safe quoting; never interpolate it unquoted. For a tracked path with no pre-existing worktree edits, restore only its worktree copy with a literal pathspec: `git --literal-pathspecs restore --worktree -- "$path"`; this preserves staged content.
  - Before editing a file with pre-existing worktree edits, save its exact contents in a private, access-restricted snapshot outside the repository; remove the snapshot when it is no longer needed.
  - Before restoring a snapshot, compare it with the current file and isolate the assistant's changes. Restore only if no newer developer edits would be lost.
  - Never use a broad restore, reset, or clean command on a file with changes that predate the assistant's edit. For a newly created untracked file, remove it only if it is unchanged since the assistant created it. If no snapshot exists or ownership is unclear, do not overwrite the file; halt and ask the developer.
* **Committed changes** (under `--full`):
  ```bash
  git revert <commit-hash>
  ```
  *(Atomically rolls back the specific task commit).*

---

## Related References
- Canonical router: [`workflows/route.md`](./route.md)
- Code Quality Gate: [`protocols/code-quality-gate.md`](../protocols/code-quality-gate.md)
- Subagent delegation: [`protocols/subagent-delegation.md`](../protocols/subagent-delegation.md)
- Lifecycle policy: [`docs/adrs/0002-workflow-lifecycle-policy.md`](../docs/adrs/0002-workflow-lifecycle-policy.md)
- Turbo Waves guide: [`docs/TURBO-WAVES-GUIDE.md`](../docs/TURBO-WAVES-GUIDE.md)
