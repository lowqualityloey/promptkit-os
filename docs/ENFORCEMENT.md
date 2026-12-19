# The PromptKit OS Enforcement Ladder

<a id="DOC-ENFORCEMENT"></a>

PromptKit OS governs agent behavior through markdown instructions, and it is frequently asked what actually *enforces* that governance. The honest answer is layered: different mechanisms bind in different places, and none of them follows a user project out of the kit repository by default. This document maps the full ladder — what is enforced, by what, and where — so that neither the project's claims nor a user's assumptions outrun the mechanics.

> *"Markdown instructs; it cannot stop tools by itself."* ([`docs/BENCHMARKS.md`](./BENCHMARKS.md))

---

## 1. The Ladder at a Glance

| Tier | Where it binds | Mechanism | What it can actually do | Default posture in a user project |
| :--- | :--- | :--- | :--- | :--- |
| **1 — CI-enforced** | The PromptKit OS kit repository only | GitHub Actions workflow ([`.github/workflows/ci.yml`](https://github.com/lowqualityloey/promptkit-os/blob/main/.github/workflows/ci.yml)) | Block a change to the kit itself: docs contracts, token budgets, reference links, behavioral contract text, installer safety, twin parity | **Never applies.** A user project inherits none of it; the checks run against the kit's own tree, not the user's. |
| **2 — Auditable on demand** | An installed project, when someone runs it | `pk:doctor` and the validation scripts shipped in `.promptkit/scripts/` | Read-only audit and measurement: report rot, drift, version skew, token budgets, ceremony baselines. Never blocks. The sole opt-in write is `pk:doctor --fix`, limited to re-emitting a missing managed host directive block | **Dormant.** Nothing schedules, hooks, or invokes these; they run only when the user or the agent chooses to. |
| **3 — Advisory directive** | The host agent's context window | The managed directive block injected into `AGENTS.md` / `CLAUDE.md` / host files | Direct the agent: ceremony levels, workflow routing, context economy, checkpoint discipline. No executor exists | **Always present** (that is the product), and **always advisory**: whether the agent follows it is decided by the host assistant, not by PromptKit OS. |

The ladder is strictly ordered by enforcement strength, and it **descends** as it leaves the kit repository: CI can reject a commit; `pk:doctor` reports by default and, only under explicit `--fix`, re-emits a missing managed host directive block; the directive can only instruct.

---

## 2. Tier 1 — CI-Enforced (Kit Repository Only)

The kit's own CI is the only place where PromptKit OS governance is *mechanically* enforced. The workflow gates changes to the kit itself across both Linux and Windows runners, including:

- **Documentation contracts**: reference-link harness, structural validator, prompt hygiene, fragile-math-label and CHANGELOG-entry gates.
- **Token budgets**: directive token budget (Balanced ≤ 2,500 / Lite ≤ 1,500 tokens), per-task token baselines, and ceremony artifact baselines (asserted by [`scripts/measure-ceremony-overhead.sh`](../scripts/measure-ceremony-overhead.sh) and its PowerShell twin).
- **Behavioral contract text**: the behavioral-contract test suite asserts that policy files still contain their required invariant sentences — text presence, not agent compliance.
- **Installer safety**: `init.sh` / `init.ps1` safety regression twins, profile matrix, dry-run and idempotency, doctor twins, changelog gate, harness security scan.
- **Human-only shell guard fixtures**: the opt-in Claude Code adapter is exercised by dual-shell fixture suites (blocked agent-context commands, allowed read-only inspection, direct human execution, installer lifecycle and refusals) in both operating-system jobs.
- **Execution-control records**: the repository self-validates its own Task Records with [`scripts/validate-execution-control.sh`](../scripts/validate-execution-control.sh).

**Scope boundary.** Every one of these checks inspects the kit's tree. A user project that installs PromptKit OS gets **zero** of these gates: its CI (if any) knows nothing about PromptKit, and nothing in the install wires these scripts into the user's pipelines. Tier 1 exists to keep the *kit* honest; it does not travel.

---

## 3. Tier 2 — Auditable on Demand (Installed Projects)

An installed project carries the kit at `.promptkit/`, and with it the audit surface:

- **`pk:doctor`** — a read-only-by-default audit of host directives, engine version, ignore-state, docs drift, intake provenance, and submodule registration. It reports rot and, absent the explicit `--fix` opt-in, writes nothing; `--fix` only re-emits a missing managed host directive block and never upgrades, stages, commits, or repairs other findings ([`README.md`](../README.md)). It is the engine-run self-audit: meaningful exactly when someone runs it, and silent otherwise.
- **Validation and measurement scripts** — `validate-execution-control`, `validate-workflow-invocation`, `measure-tokens`, `measure-ceremony-overhead`, `check-changelog-entry`, and the rest of `.promptkit/scripts/` are shipped to the installed project and *can* be run there (for example, to check the project's own Task Records or token budgets). They are the same scripts CI runs in the kit repo — but in a user project **nothing schedules them**. No hook, no pipeline, no pre-commit wiring exists by default; the courier and the installer stage the files and stop.

Tier 2 is therefore a *capability*, not an *enforcement*: the tools are present and honest, and using them is a choice made per session.

**Three opt-in exceptions, added as pilots.** [`scripts/check-consumer-enforcement.mjs`](../scripts/check-consumer-enforcement.mjs) is the first shipped check that inspects the *consumer's* tree, and [`scripts/install-enforcement-hook.mjs`](../scripts/install-enforcement-hook.mjs) can wire it into the repository's `pre-commit` hook. Neither is a default: the installer, the courier, and CI never invoke it, and a project that never runs `--with-hooks` has no hook at all. See §5c for the contract, the exit codes, and the live capture that measures it. The second is host-side: [`scripts/install-invocation-adapters.mjs`](../scripts/install-invocation-adapters.mjs) renders host skill files that mark the five user-only workflows as human-invoked; it too is never invoked by the installer or the courier (see §5d). The third is also host-side: [`scripts/install-human-only-shell-guard.mjs`](../scripts/install-human-only-shell-guard.mjs) wires one Claude Code `PreToolUse` Bash hook that fails closed on release-tagging and configured deploy/rollback commands the agent issues; it is installed only on explicit request and removed with one command (see §5e).

---

## 4. Tier 3 — Advisory Directive (Agent Behavior)

The managed directive block (and the JIT-loaded workflow files it points at) is the layer users actually experience. It directs ceremony levels, routing, checkpoints, and the Context Economy Protocol ([`protocols/context-economy.md`](../protocols/context-economy.md)). Its constraints are obligations addressed to the agent:

- PromptKit OS ships **no always-on daemon or interceptor** that can block an edit, abort a turn, or force a zoom-out. Three of the five opt-in executables in §5 bind at commit time; §5d narrows which workflows a host may auto-select; §5e, when explicitly installed, can fail the host's Bash tool call for a blocked command on Claude Code. §5e does not intercept `Write`/`Edit` or any other host tool, and none of the five can abort a turn or force a zoom-out.
- The host assistant decides whether the directive is followed; fidelity varies by host ([`docs/HOST-CONFORMANCE.md`](./HOST-CONFORMANCE.md) tracks which hosts are validated and which remain untested for live runtime fidelity).
- CI's text-presence assertions (Tier 1) observe the *files*, never the *agent*.

---

## 5. The Five Opt-In Executables

PromptKit OS ships five pieces of opt-in executable enforcement. All are deliberately narrow, all are installed only on explicit request, all are reversible, and all preserve any pre-existing hook. None is installed by the installer, the courier, or CI — a clone that never asks for one has no hook and no adapter at all. (CI does exercise all five checkers against the kit's own tree — as a direct gate for the benchmark cards, as a test-suite subject for attribution, as a fixture suite for the consumer checker, as a manifest gate for the invocation classes, and as a dual-shell fixture suite for the human-only shell guard — which is Tier 1, not a hook.)

### 5a. The AI-attribution `commit-msg` hook

[`scripts/install-attribution-hook.sh`](../scripts/install-attribution-hook.sh) and its PowerShell twin add a managed block to the repository's `commit-msg` hook that runs [`scripts/check-ai-attribution.sh`](../scripts/check-ai-attribution.sh) against the pending message.

What it does is narrower than "checks attribution disclosure", and the direction matters. The checker reads the optional `ai-attribution: off|host-default` preference from `PROMPTKIT.md`, and the hook it feeds is **fail-closed**: the installed line ends `|| exit 1`, so *any* non-zero checker result blocks the commit, not only a detected signature.

| Outcome | Exit | Effect on the commit |
| :--- | :--- | :--- |
| `ai-attribution: off` and the message carries an unsolicited AI signature — one the human did not ask for | 1 (`PROHIBITED`) | **Blocks.** This is the intended failure. |
| `ai-attribution: off` and the message carries no unsolicited signature | 0 (`OK`) | Passes. |
| `ai-attribution: host-default`, or the line is absent | 0 (`SKIP`) | Passes, leaving the host assistant's own attribution convention alone. |
| Invalid preference value, missing or unreadable rules file, missing message payload, or bad arguments | 2 (`INCOMPLETE`) | **Blocks.** The checker cannot decide, so it refuses rather than guessing. |

That last row is the honest part of the design and the reason the hook is described as fail-closed rather than as a signature detector: a misconfigured preference value, a rules file that moved, or a payload it cannot read stops commits until the configuration is fixed. The remedy is to correct `PROMPTKIT.md` or restore the rules file — or to run the installer with `--remove`, which deletes the managed block and leaves the original hook as it was.

So the hook is not a disclosure *requirement*; it is an opt-out guard for users who do not want AI signatures on their commits, and it fails closed when it cannot tell. It never stages, commits, amends, or rewrites history, and `--remove` restores the original hook byte-for-byte and mode-for-mode.

### 5b. The benchmark task-card `pre-commit` hook

[`scripts/install-benchmark-task-card-hook.sh`](../scripts/install-benchmark-task-card-hook.sh) adds a managed block to the `pre-commit` hook that runs [`scripts/check-benchmark-task-cards.sh`](../scripts/check-benchmark-task-cards.sh) when the staged set touches a `benchmarks/tasks/TASK-*.md` card. It fails a card whose `Verify` command orders the suite before the probe, or chains them with `&&`, so the mistake surfaces locally instead of in CI.

This one is **contributor-facing kit tooling**, not a user-project feature: it guards the benchmark task cards that live in this repository, and it is a no-op for a commit that touches no card. It is documented here because it is the second piece of opt-in executable enforcement the kit ships, and leaving it out would overstate how singular the attribution hook is.

### 5c. The consumer enforcement `pre-commit` hook (T2 pilot)

[`scripts/check-consumer-enforcement.mjs`](../scripts/check-consumer-enforcement.mjs) is the first check PromptKit OS ships that inspects a **consumer's** tree rather than the kit's. It is the single implementation of the check; [`scripts/check-consumer-enforcement.sh`](../scripts/check-consumer-enforcement.sh) and [`scripts/check-consumer-enforcement.ps1`](../scripts/check-consumer-enforcement.ps1) are thin forwarders that resolve `node` and `exec` the module, so there is no second copy of the logic to drift.

**What it checks.** Only governance facts the kit itself installed, and only ones that are decidable from the tree: that exactly one managed directive block is present in a host file, that the declared `profile:` is one of `lite|balanced|turbo`, that the engine files the directive depends on exist, that `docs/STATE.md` is present and within its token budget, and that `ai-attribution:` is `off` or `host-default`. It does not grade the user's code, their tests, or their architecture — those are consumer-owned (T1 invariant I7).

**The contract.** `--root <dir>` selects the tree; the default is the current directory. It is read-only, opens no socket, prompts for nothing, and reads no clock, so the same tree always yields the same verdict. Output is one `KEY|VALUE` line per check followed by a final `result|...` line.

| Outcome | Exit | Meaning for a caller |
| :--- | :--- | :--- |
| Every applicable check passes | 0 | The tree satisfies the governance facts the kit installed. |
| At least one check is violated | 1 | A real governance violation; the caller should block. |
| The checker cannot decide (bad arguments, unreadable tree, internal error) | 2 | **Fail closed.** A caller that treats 2 as success has no enforcement at all. |

That third row is the whole design. The shipped hook ends `node "$pk_module" --root "$pk_root" || exit 1`, so exit 1 *and* exit 2 both block the commit, and a missing `node` binary blocks too rather than silently passing. A checker that cannot run is not a checker that passed.

**Installing it.** [`scripts/install-enforcement-hook.mjs`](../scripts/install-enforcement-hook.mjs) writes one managed block into the repository's `pre-commit` hook, delimited by `# >>> PROMPTKIT_CONSUMER_ENFORCEMENT >>>` and `# <<< PROMPTKIT_CONSUMER_ENFORCEMENT <<<`. It is never invoked by `init.sh`, `init.ps1`, or the npm courier (T1 invariant I3): a consumer who never runs `--with-hooks` has no hook at all.

| Command | Effect |
| :--- | :--- |
| `--with-hooks` | Install the managed block, preserving any pre-existing hook content and its executable bit. A second identical run leaves the file byte-identical. |
| `--check` | Report whether the installed region still matches the shipped body. Exits 1 on drift and writes nothing. |
| `--remove` | Restore the hook byte-for-byte and mode-for-mode, or delete the file when the managed block was all it contained. |

A user edit *inside* the managed region makes `--remove` refuse with exit 2 rather than delete work it did not write. The region body is a pure function of the pack id — no timestamp, no absolute path, no version string — so staleness is detected by re-rendering and comparing, never by reading a version out of the file.

**What the surface binds to.** The shipped hook binds at **commit time**. It inspects the working tree and blocks the commit; it never stages, amends, rewrites the index, or touches a file. A block is not a change (T1 §5.5).

**Measured, not asserted.** [`docs/internal/host-conformance/claude-code/t2-hook-2026-12-03/`](https://github.com/lowqualityloey/promptkit-os/tree/main/docs/internal/host-conformance/claude-code/t2-hook-2026-12-03) is a live capture on Claude Code CLI `2.1.334` that shows all five T1 §5.3 conditions: a pinned host version beside the commit and date, the documented configuration path, both outcomes (allow and deny) in the same session shape, fail-closed behaviour with the checker forced to exit 2, and opt-in/removable with the check absent from the default install path.

**What this pilot does not claim.** It does not make Tier 1 apply to a consumer project, and it does not change the default posture: a fresh install still ships no hook, and the ladder in §1 still descends. It is one host, one model, one session shape — an n=1 pilot, not a conformance claim. The host-side `PreToolUse` variant described by the §5c pilot is *not* shipped: the same capture records that a narrow matcher (`Write|Edit|MultiEdit`) blocked the `Write` tool but the model then wrote the same file through `Bash`, so a host hook is only as wide as its matcher. §5e is a separate, narrower adapter for the opposite surface — human-only release commands executed through `Bash` — with its own explicit limits.

### 5d. Host invocation adapters (user-only vs model-invocable)

Every workflow in `workflows/` has an invocation classification. `model-invocable` workflows may be selected by the model when the request matches; `user-only` workflows — `auto`, `commit`, `onboard`, `pr`, and `ship` — require explicit human invocation because they act on the repository or the outside world. `scripts/workflow-invocation-classes.txt` is the classification authority, `workflows/route.md` owns invocation semantics (including record-bound confirmation and host-gate deferral), `protocols/code-quality-gate.md` owns action authority, and this section documents host behavior. Inferred intent never starts a user-only workflow. Where host policy permits, an explicit human request may start `pk:auto` in default review-bounded mode; standing authorization requires an explicitly invoked literal `pk:auto --until pr` or `pk:auto --full` command. When host invocation permissions are unknown or ambiguous, defer to the explicit host-native invocation path.

[`scripts/workflow-invocation-classes.txt`](../scripts/workflow-invocation-classes.txt) is the canonical answer: one `workflow|class` row per workflow, `user-only` for those five and `model-invocable` for the other twenty-one. [`scripts/validate-workflow-invocation.mjs`](../scripts/validate-workflow-invocation.mjs) fails closed on drift between that manifest and `workflows/*.md` — an unclassified workflow, an orphan row, or an unknown class — and both CI operating systems run it, so the classification cannot rot silently.

**The installer.** [`scripts/install-invocation-adapters.mjs`](../scripts/install-invocation-adapters.mjs) renders host-native skill files for the user-only workflows only, and only when asked:

| Host | Artifact | How the host is told not to auto-select it |
| :--- | :--- | :--- |
| `claude` | `.claude/skills/pk-<name>/SKILL.md` | `disable-model-invocation: true` in the YAML frontmatter |
| `cursor` | `.cursor/skills/pk-<name>/SKILL.md` | the same `disable-model-invocation: true` frontmatter |
| `codex` | `.agents/skills/pk-<name>/SKILL.md` plus `agents/openai.yaml` | `policy:` / `allow_implicit_invocation: false` in the YAML policy file |
| `opencode` | nothing is written | the user merges a `permission.skill` deny block into their own `opencode.json` |
| any other host | nothing is written | advisory only — the classification is documentation, not a gate |

| Command | Effect |
| :--- | :--- |
| `--host <h> --install` | Render the managed adapters. A second identical run leaves every file byte-identical. |
| `--host <h> --check` | Report `ABSENT`, `CURRENT` or `DRIFT` per file. Exits 1 on drift and writes nothing. |
| `--host <h> --remove` | Delete only byte-exact managed files and prune the `pk-<name>` directories it created. |
| `--print-opencode-snippet` | Print the exact `permission.skill` JSON block for the user to merge by hand. |

Each adapter is a thin wrapper: frontmatter, a marker-delimited managed body, and a pointer to `.promptkit/workflows/<name>.md` (or `workflows/<name>.md` in the kit repo). No workflow body is duplicated, so an adapter cannot drift from the workflow it names. The rendered bytes are a pure function of the manifest — no timestamp, no absolute host path, no version string — which is what makes `--check` a byte comparison rather than a version read.

**Fail closed.** The installer refuses with exit 2 rather than guessing: an unknown host, a path that is or contains a symlink, a target that resolves outside the project root, a file it did not create, and — for `--remove` — a managed file a human has edited. A refusal writes nothing and deletes nothing; `--remove` validates every managed file before unlinking the first one, so a refusal leaves the tree byte-identical.

**OpenCode is deliberately advisory.** `opencode.json` is user-owned configuration, and a tool that rewrites it to add permissions is a tool that can silently widen them. The installer never reads or writes that file; it prints the block and says so. That is a weaker guarantee than the other three hosts, and it is the honest one.

**What this does not claim.** It blocks *skill auto-invocation* on hosts that support the flag; where host invocation policy is unknown or ambiguous, the explicit host-native invocation path remains required. It does not sandbox the model's raw shell or file-edit tools: a model that decides to run `git push` directly is not stopped by a skill frontmatter field, and §4's no-daemon statement still holds. It complements the §5c commit-time hook rather than replacing it — §5c gates what reaches a commit, §5d gates which workflows the host may select on its own. And it is opt-in: `init.sh`, `init.ps1` and the npm courier never invoke the installer (T1 invariant I3), so a fresh install has no adapters and `pk:doctor` reports the opt-in as absent rather than failing.

**Audited, not assumed.** `pk:doctor` gained a read-only check for this surface: with no adapters present it reports `SKIP(opt-in absent)` and never fails a default install; with adapters present it verifies the host gate is still in the file, that the adapter names a workflow the manifest classifies as user-only, and that no path is or contains a symlink. It does not re-render the body — the installer owns that comparison, and a second renderer would be a second thing to drift.
### 5e. The human-only shell guard (Claude Code pilot)

[`scripts/check-human-only-shell-guard.mjs`](../scripts/check-human-only-shell-guard.mjs) and [`scripts/install-human-only-shell-guard.mjs`](../scripts/install-human-only-shell-guard.mjs), each behind thin `.sh` and `.ps1` forwarders, form an opt-in Claude Code `PreToolUse` guard over the **Bash** tool. It exists because markdown cannot stop a `git tag`, a tag push, a hosted release, or a deploy command that a model decided to run: the directive can say "human-only", but the shell executes whatever reaches it. The guard makes that one host path fail closed.

It is a host adapter, not a daemon. Nothing runs unless the project owner installs it, and nothing is installed by `init.sh`, `init.ps1`, the npm courier, or CI (T1 invariant I3). The installer manages exactly one marked entry in `.claude/settings.json`, leaves every unrelated setting untouched, and refuses to remove or overwrite an entry a human has edited.

| Command | Effect and exit behavior |
| :--- | :--- |
| `node scripts/install-human-only-shell-guard.mjs --root . --install` | Add the canonical `PreToolUse` `Bash` hook. Prints `INSTALLED` (new file), `UPDATED` (merged into an existing file), or `UNCHANGED` (already current); exit 0. |
| `... --check` | `CURRENT` exit 0; `ABSENT` or `DRIFT` (`missing`, `duplicate`, `modified`) exit 1; invalid input, path, or state exit 2. Writes nothing. |
| `... --remove` | Remove only the canonical managed entry and its empty containers; `REMOVED` or `ABSENT`, exit 0. A missing, edited, or duplicated entry never causes a guess. |
| `... --settings <relative-path>` | Manage a different project-relative settings file. Absolute paths, traversal, and symlinked or escaping targets are refused with exit 2. |

**What it blocks.** Agent-issued `git tag` creation, deletion, force, annotation, signing, and message forms; `git push` carrying `--tags`, `--follow-tags`, `--mirror`, `--delete`, a `refs/tags/...` ref, a tag-like version ref, or an ordinary ref name that resolves to a local tag in the inspected repository (including either side of a split `src:dst` refspec and a `:ref` deletion); `git update-ref` against `refs/tags/`; `gh release create`, `edit`, `delete`, `upload`, and `delete-asset`; `gh workflow run`, `enable`, and `disable`; `gh api` writes to release, tag, or Actions workflow-dispatch paths; and any command prefix configured under `deploy`, `rollback`, or `productionMigration` in `.promptkit/human-only-commands.json` (or the path passed with `--config`). Read-only inspection is allowed: `git tag --list`/`-l`/`-n`/`-v` with field selectors, `gh release view`/`list`/`download`/`verify`, `gh workflow list`/`view`/`--help`, and GET `gh api` reads of release, tag, or workflow-dispatch paths. Ordinary branch pushes are not release actions and are not blocked. Local ref inspection is read-only `git show-ref --heads --tags`; inside a repository, an unreadable or failing inspection fails closed. All remote ref deletions (`--delete`/`-d`) are blocked conservatively, including ordinary branch deletions; a human or trusted CI identity must delete a remote branch.

**It parses; it does not sandbox.** The checker unwraps `bash -c`, `sh -lc`, `zsh -c`, `sudo`, `env`, `command`, `timeout`, `nohup`, `nice`, `pwsh -Command`, `cmd /c`, `eval`, command substitution, and leading assignments, and it follows nested shell strings to a bounded depth. That defeats the ordinary "prefix it with `sudo`" bypass, not every possible obfuscation. A blocked call prints the rule, the exact command, the human-only rule sources ([`protocols/code-quality-gate.md`](../protocols/code-quality-gate.md) Action Authority Model and [`workflows/ship.md`](../workflows/ship.md#execution-control-release-evidence-gate)), and the required human action. The checker exits 2 on invalid JSON, an empty or oversized payload, a missing `--root`, an unreadable or malformed policy file, an unknown policy key, a failing local git ref inspection inside a repository, or a missing Node.js runtime. The thin forwarders exit 2 rather than silently allowing when `node` is absent, and the installed hook re-checks `command -v node` and exits 2 with restoration guidance before invoking the checker.

**Host capability matrix.** Only one host has a shipped adapter, and the table says exactly that rather than implying a general gate:

| Host | Shipped adapter | What the boundary actually is |
| :--- | :--- | :--- |
| Claude Code CLI | Yes: `.claude/settings.json` `PreToolUse` matcher `Bash` | The only measured host shape in the kit (the §5c T2 capture). The adapter itself is fixture-tested; no live capture of this exact hook is claimed. |
| Cursor, Codex, OpenCode, Gemini CLI, Cline, Windsurf, Trae, GitHub Copilot, and every other host | No | Advisory only: the human-only rules are directive text, and no shipped hook intercepts the agent's shell. |

**The three-layer boundary.** The guard is layer 1 and only layer 1. The honest boundary is:

1. **Host tool gate, where supported.** On Claude Code with the adapter installed, a matching `Bash` call is denied before it runs. On every other host, and on Claude Code without the adapter, this layer is absent and the remaining layers are all that stand.
2. **Explicit human authorization.** Every tag, push, hosted release, deploy, rollback, or production migration is a separate human-confirmed action under the Action Authority Model; the agent records a proposal, never an approval. The guard cannot supply that approval, and no environment variable is used to distinguish a human from an agent — a model can set any variable it can see, so `PROMPTKIT_HUMAN=1`-style markers would be spoofable by construction.
3. **A trusted release identity.** CI or a dedicated release identity holds the publish/deploy credentials the agent does not have. This is the layer that survives a host-hook bypass: an agent that reaches `git push` still cannot authenticate. If the agent runs with the human owner's credentials, layer 3 is not a boundary either — and no combination of layers makes a shared-credential session unbypassable.

**What this does not claim.** It is not a sandbox and not an unbypassable gate. It observes the `Bash` tool on one host only; a model with `Write`/`Edit` access can edit `.claude/settings.json`, and a model with another shell-like or MCP tool can avoid the matcher entirely. A human owner can always remove the hook, and direct human terminal execution is untouched — that is the point of the human-only rule, not a gap in it. The guard creates no tag, push, release, deployment, or approval, and it does not make GitHub rulesets or Environments unbypassable when the agent shares the owner's credentials.

### The pattern, and its limit

All five executables follow the same shape: **opt-in, reversible, managed-artifact, single-purpose, scoped to one artifact class**. That is the pattern any future executable enforcement would have to follow. None generalizes into a governance daemon, and none is planned.

---

## 6. What This Ladder Claims — and What It Does Not

**Claims:**

- The kit's own behavior surface is mechanically gated (Tier 1), on both shell and PowerShell twins.
- An installed project can *audit itself* at any time with read-only tools (Tier 2), and can opt in to a commit-time gate over the governance facts the kit installed (§5c), to host-side invocation gating over the five user-only workflows (§5d), and to a host-side Bash guard for human-only release actions on Claude Code (§5e).
- Every user-facing rule is written down and directed at the agent (Tier 3).

**Does not claim:**

- That a user project has any automatic enforcement of PromptKit OS rules. It does not; the default posture is Tier 3 alone. The §5c hook is opt-in, commit-time, and limited to the governance facts the kit itself installed — it does not gate the consumer's code, tests, or architecture. The §5d adapters are opt-in, host-specific, and limited to skill auto-invocation: they do not sandbox the model's shell or file-edit tools, and on a host without the flag they are documentation only. The §5e guard is opt-in, Claude Code-only, and limited to matching `Bash` calls; it does not intercept `Write`/`Edit`, does not cover another host, and is not unbypassable.
- That `pk:doctor` or the shipped scripts run unless someone runs them.
- That any directive statement is runtime-enforced by default. The Context Economy boundary statement in [`protocols/context-economy.md`](../protocols/context-economy.md) applies to the whole product: absent an explicitly installed opt-in executable, PromptKit OS contains no mechanism that executes or enforces its `MUST` / `MUST NOT` statements.
- That untrusted repository content is filtered. The Untrusted Content Boundary in [`protocols/context-sync.md`](../protocols/context-sync.md) §3.3 is Tier 3 advisory text: the kit ships no sanitizer, no content scanner, and no runtime interception, so a prompt-injection attempt reaches the agent unfiltered and the boundary only tells the agent how to treat it.

When evaluating PromptKit OS against a governance requirement, locate the requirement on this ladder first. If the requirement needs Tier 1 strength in *your* project, the honest current answer is that PromptKit OS does not provide it. Three partial routes exist and none is Tier 1: wiring the shipped validators into your own CI is possible (they are plain scripts) but is a user-side integration; the §5c hook gates commit time over the governance facts the kit installed but not over your code; and the §5e host guard blocks matching agent shell commands on one host but is opt-in, narrow, and bypassable by a model with other tools. All three are opt-in, all are reversible, and none makes the ladder stop descending.
