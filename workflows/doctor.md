# Doctor Workflow (Installed Governance Audit)

## Fast Shorthand
Trigger anytime with: `pk:doctor`

No aliases: the spec registers none, and any bare `pk:` alias would first have to join the alias allowlist in `scripts/validate-references.sh` (and its `.ps1` twin) plus the orphan-trigger check, which requires zero warnings.

## Mission
One command checks hosts × engine version × branch freshness × ignore-state × docs-drift × state-freshness × intake-record provenance × submodule registration, scoped by install-mode, and reports exactly what rotted: a stale engine, missing host directive blocks, a project branch behind its upstream, unexpectedly ignored managed paths, diverged state stores, a bloated or stale state projection, an unresolvable intake record, an unregistered `.promptkit` gitlink. "pk stopped working and nobody noticed" becomes impossible.

`pk:doctor` **diagnoses by default and repairs nothing** except one narrow, explicit case: `--fix` re-emits a *missing managed host directive block*. It never upgrades, stages, commits, edits docs or `docs/STATE.md`, or repairs any other finding. Everything else is reported with its remediation and left to the owning workflow.

## Level
**Level 2 (Controlled).** A new workflow is a public contract surface under [`docs/adrs/0002-workflow-lifecycle-policy.md`](../docs/adrs/0002-workflow-lifecycle-policy.md) (proposed SemVer impact `minor`). The workflow is **read-only by default**: it observes and reports, following the Phase 1 framing of [`workflows/sync.md`](./sync.md). The single opt-in write is the `--fix` directive repair described below.

## Non-Overlap (ADR 0002 Gate Record)
- [`workflows/sync.md`](./sync.md) **repairs/updates** the engine (disk re-read, directive re-injection, upgrade execution per #545); `pk:doctor` never fetches, pulls, or upgrades, and never rewrites an *existing* directive. Its only write is narrower than sync's: `--fix` re-emits a managed directive block that is **missing entirely**. Repairing, refreshing, or upgrading a directive that is present but stale belongs to sync.
- [`workflows/verify-bootstrap.md`](./verify-bootstrap.md) generates a verification surface for the *host application* (greenfield `verify/` scaffolding); `pk:doctor` audits *PromptKit's own installed governance* (engine, host directive files, ignore rules, state stores, intake record paths), not the host app's test coverage.
- [`workflows/route.md`](./route.md) classifies a task and routes to a workflow and ceremony level; `pk:doctor` performs no routing and never reclassifies work.
- `scripts/validate-references.sh` checks markdown reference integrity (files, links, triggers) and runs only in CI; `pk:doctor` runs in-session and audits installation health, not link targets.

## Non-Negotiable Guardrail: Read-Only by Default, `--fix` Is the Only Write
`pk:doctor` **runs read-only unless `--fix` is passed explicitly**. Without the flag it never edits, stages, commits, or writes anything: allowed operations are exactly file reads plus `git check-ignore`, `rev-parse`, `rev-list`, `ls-files`, and `merge-base`. The engine is `scripts/check-doctor.sh` / `scripts/check-doctor.ps1` (twins), and both implement this contract identically.

With `--fix`, exactly one write is permitted, and only on one condition: **append a managed host directive block that is missing from an otherwise usable host file**. `--fix` never upgrades the engine, never stages, commits, pushes, or opens a PR, never edits docs or `docs/STATE.md`, and never repairs any other finding. Missing host *files* are not created, existing directive blocks are not rewritten, and every other check stays report-only even in fix mode. Upgrade execution is owned by `workflows/sync.md` / #545.

**Fail-closed containment (v2.9.1, N01).** The `--fix` write path is guarded, so a repair can never be redirected outside the project root or follow a symlink:

- Every component of the host path is checked; if **any** component is a symlink (including a dangling one), the check reports `INCOMPLETE` and writes nothing.
- The host path is canonicalized and must resolve **inside** the project root (the directory holding `PROMPTKIT.md`, not the `.promptkit/` engine directory). A path that escapes the root — through `..`, a symlinked parent, or a pre-planted link — reports `INCOMPLETE` with the target untouched.
- If the engine directive is not usable (unreadable or absent), no write is attempted and the host file is left as-is.

These guardrails are fail-closed: an ambiguous path is a refusal, never a best-effort write.

---

## Preconditions
- Workspace read access to the engine directory, `PROMPTKIT.md`, `docs/`, and the installed host files.
- The installer-written `profile:` line in `PROMPTKIT.md` is readable; it, together with the courier's `<kit>/.git` discriminator, scopes every expectation below.
- If neither the engine directory nor `PROMPTKIT.md` can be located, `pk:doctor` itself lacks a prerequisite → exit `2`, no rows emitted.
- `git` and the state stores are *soft* preconditions: their absence degrades the owning check to `SKIP(<reason>)`, never to exit `2`.

---

## 3-Phase Diagnostic Protocol

```text
┌───────────────────────────────────────────────────────────────────────┐
│                          PK:DOCTOR LIFECYCLE                          │
├──────────────────────────────┬────────────────────────────────────────┤
│ Phase 1: Scope & Install     │ Phase 2: Eight Checks                  │
│ Mode                         │ (hosts/version/freshness/ignore/docs/  │
│                              │  state/prov/submod)                    │
├───────────────────────────────────────────────────────────────────────┤
│ Phase 3: Machine-Readable Report & Exit Code                          │
└───────────────────────────────────────────────────────────────────────┘
```

### Phase 1: Scope & Install Mode
1. Resolve the engine directory (the `<kit-path>` quoted in the injected directive) and read the installer-written `profile:` from `PROMPTKIT.md`.
2. Classify the install door from the courier's own discriminator, exactly as `package/bin/promptkit-os.js` tests it: `<kit>/.git` exists → submodule/clone; absent → npx courier tarball.
3. Enumerate expected host files and workflows **from the declared mode**: a Lite install expects only its 6 workflows, so no row may report `MISSING` for a Balanced-only workflow (mode-scoping is a correctness rule, not a cosmetic one).

### Phase 2: The Eight Checks

**1. hosts**: audit **every installed** host directive file, not the first readable one: `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `.opencode/rules.md`, `.cursorrules` (or `.cursor/rules/promptkit.mdc`), `.clinerules/promptkit.md` (or `.clinerules`), `.windsurfrules`, `.traerules`, `.github/copilot-instructions.md`, `CONVENTIONS.md`. Each managed block reports `OK`, `STALE` (its stamped commit is behind the on-disk engine), `DIVERGED` (not an ancestor or unresolvable), or `INCOMPLETE` (no readable `Engine:` stamp), so a stale secondary file cannot hide behind a current primary. A normal install keeps the block in `AGENTS.md` only (#764). When `GEMINI.md` carries the block and `PROMPTKIT.md` declares `gemini-directive: GEMINI.md`, or the `GEMINI.md` block would push an unblocked `AGENTS.md` past the documented 24,000-byte host cap, `AGENTS.md` reports `SKIP(intentional host split)` and `GEMINI.md` is audited; both blocks present is `DIVERGED`. Absent expected files report `MISSING` (remediation: re-run the installer, or pass `--fix` to re-emit the missing managed directive block in place). Scope by declared mode per Phase 1. `--fix` applies to this row only; it is a no-op for every other row, never writes `GEMINI.md`, and it refuses — reporting `INCOMPLETE` and writing nothing — when the host path is symlinked, resolves outside the project root, or the engine directive is unusable.

**2. version**: delegate to [`workflows/sync.md`](./sync.md#engine-version-drift-audit)'s six-state table. The table's conditions are authoritative and the doctor implements them as written — including the bidirectional ancestry test that separates `diverged` from a strictly-ahead `ok` — so do not substitute a single `merge-base --is-ancestor` call of your own. Map its states into this workflow's vocabulary:

| Six-state result | Doctor row |
| :--- | :--- |
| `ok` | `OK` |
| `behind(+n)` | `STALE(+n)` |
| `diverged` | `DIVERGED` |
| `unknown` | `SKIP(no engine stamp)` until #545 stamps the engine |
| `shallow-or-offline` | `SKIP(shallow/offline)` |
| `not-a-git-install` | `SKIP(not-a-git-install)`; version comes from the release tarball, not git |

**2a. engine-identity** (issue #901, Option A — archive provenance only): courier installs (`<kit>/.git` absent) carry an installer-owned `.promptkit/engine.json` record with `version`, `channel: "courier"`, `release_tag` (`v<version>`), `tarball_sha256` (the verified digest of the downloaded release tarball), and `installed_at`. Doctor reads it with zero network calls in normal and `--release` modes (human and `--json`) and reports the exact version and hash. Verdicts: `OK` when the record is complete and agrees with the installed host `Engine:` stamp (and, when the reserved `ENGINE_ID_EXPECTED_SHA` / `PK_DOCTOR_ENGINE_ID_EXPECTED_SHA` pin is set, with that pin); `MISSING` when a courier install has no record (fail-closed, exit `1`); `INCOMPLETE` when the record is unreadable or malformed (missing fields, wrong channel, non-`v<version>` tag, or a digest that is not exactly 64 lowercase hex chars); `DIVERGED` when a complete record disagrees with the host stamp or pin. The row is emitted only for courier installs, immediately after `version`; git installs are unchanged. This is **provenance, not integrity**: `tarball_sha256` proves which archive was verified at install time; it does **not** detect edits to extracted files on disk, and extracted-file drift inside `.promptkit` is unmeasured. Do not confuse it with `manifest-hash-verified` (consumer release-asset verification, `asset_sha256` of the downstream project's own release artifact) — the `version` row wording keeps the two separate, and engine archive provenance is reported only in `engine-identity`.

**2b. branch-freshness** (issue #834): report the project checkout's current branch against its configured upstream using only `rev-parse` and `rev-list` — the read-only allowlist above, with no `git fetch`, no `git status`, and no ref writes. Rows: `OK` when the branch is level with or strictly ahead of its upstream; `STALE(+n)` when it is `n` commits behind, with the detail naming the upstream and any diverged ahead count; `SKIP(detached)` for a detached HEAD; `SKIP(no-upstream)` when no upstream is configured, the checkout has no commits, or it is not a git checkout. Behindness comes from the local tracking ref without fetching, so a stale ref can under-report drift but never invent it. Remediation: merge or rebase onto the upstream before writing or archiving `docs/STATE.md`; [`workflows/checkpoint.md`](./checkpoint.md) Phase 1 halts a stale-base checkpoint.

**3. ignore-state**: run `git check-ignore -v` on the kit directory, `PROMPTKIT.md`, `docs/`, and the installed host files, using the three-way status branch pattern from `scripts/check-harness-security.sh`; report `IGNORED(<rule source>)` (naming the rule and its source line) or `OK`. An unexpected git exit status → `INCOMPLETE`, never `OK`.

**4. docs-drift**: compare `docs/STATE.md` §3A ↔ the latest canonical Task Record ↔ the harness handoff store across the ten required shared projection fields (Task ID, Execution State, Active Task Pointer, Next Action, Owner / Current Actor ↔ Current Actor, Ceremony Level, Specification, Execution Scope, Start Time, Mapped `pk:tasks` Status). Every required field is classified as concrete-matching, concrete-diverging, missing, or placeholder. The verdict counts every concrete pair examined as `compared = matched + diverged` against the ten required fields; every detail carries `coverage=<compared>/N`, and a `DIVERGED` detail also carries `matched=<matched>/N` and `diverged=<diverged>`. Verdicts:
- `OK(N/N)` only when every required field is concrete on both sides and agrees; a bare `OK` is never emitted.
- `DIVERGED(<compared>/N: <fields>)` when at least one concrete pair disagrees; `<compared>` is every concrete pair examined, not just the matches, so a fully populated 10/10 projection with one mismatch reports `DIVERGED(10/10: Next Action)` and the detail carries `coverage=10/10 matched=9/10 diverged=1`. The detail names every diverging field and asymmetric labels such as `Owner / Current Actor` ↔ `Current Actor`.
- `PARTIAL(<compared>/N)` when no concrete pair disagrees but at least one required field is missing or a placeholder; `<compared>` equals the matching concrete pairs, and the detail lists each gap with the store that lacks it and carries `coverage=<compared>/N`. PARTIAL is advisory by default (exit `0`) and fails under `--strict` / `--release`.
- `INCOMPLETE(no comparable labels)` when §3A carries concrete projection values but the referenced Task Record exists and exposes none of the canonical headers, naming the expected canonical labels and the header-alignment fix — never `SKIP(no comparable field)`, and never a label alias.
- `SKIP(<reason>)` for a missing store, an absent or empty §3A, an unresolvable Task Record, or a fully placeholder projection; the unsettled three-store precedence contract (#550/#553) also degrades to `SKIP`.

**4b. state-freshness** (issues #791, #902): read the optional `state-guard: lines=<n> tokens=<n> commits=<n>` machine line in `PROMPTKIT.md` (defaults 500 / 6,000 / 25; `off` or `disabled` disables the row), then measure `docs/STATE.md`: line count, tokens as `(bytes + 2) / 4` — the repository's measurement convention — and commits since the last commit that touched the file (`git rev-list -1 HEAD -- docs/STATE.md`, then `git rev-list --count <sha>..HEAD`). Those two `rev-list` calls are the only git operations this row adds to the read-only allowlist above, and it never writes or repairs. Bands: `< 90%` of both size guards is `OK`; `90%–100%` inclusive of either guard (`tokens * 10 >= max_tokens * 9` and `tokens <= max_tokens`, or the line equivalent) is `WARN(near guard)`, advisory and non-blocking, with exact `tokens=<n> guard=<max> headroom=<max-n>` and `lines=<n> guard=<max> headroom=<max-n>` triplets and a `pk:checkpoint` recommendation; `> 100%` keeps the blocking `STALE(bloat: eligible)` when at least one archivable block exists under the checkpoint rollover contract (checked Section 2 tasks, resolved Section 5 blockers, Section 8 session rows beyond the retention window, Section 9 ledger rows beyond ~30 days) or `STALE(bloat: irreducible)` when none exists. A file can be near one guard and over the other; the over-100% verdict wins, so `WARN(near guard)` is emitted only when neither guard is over 100%. Commit staleness takes precedence: `commits_since >= max_commits` reports `STALE(+n)` when size is in the 90%–100% band and `STALE(bloat: eligible+n)` / `STALE(bloat: irreducible+n)` when size is over 100%. When git history is unavailable, a file in the 90%–100% band still reports `WARN(near guard)` and its detail says commit staleness is unverified; below 90% the row keeps `SKIP(staleness unverified)`. `SKIP(no STATE.md)` when the store is absent or unreadable; `SKIP(guard off)` when the guard is disabled; `INCOMPLETE` when the file cannot be measured. Remediation names the one-step archival flow in [`workflows/checkpoint.md`](./checkpoint.md) that moves eligible completed entries to `docs/STATE-ARCHIVE.md` under the State Mutation Contract, plus the bounded, human-approved Section 1 compaction path for an irreducible overage. The check itself never edits, archives, or writes either file and never silently waives the guard; `WARN(near guard)` is advisory (exit `0` unless another row fails) and only `STALE` blocks release closeout.

**5. provenance**: read the `intake-status` and `intake-record` machine fields in `PROMPTKIT.md` and report the intake record's *path health*. `SKIP(<reason>)` when `intake-status` is absent, an unfilled placeholder, unrecognized, or anything other than `complete`, and when the `intake-record` value is absent or an unfilled placeholder; `INCOMPLETE` when the declared path is absolute, drive-qualified, or contains a traversal segment, when the path or its symlink chain resolves outside the project root, or when an existing path or symlink chain cannot be resolved; `MISSING` when the record is absent, is not a regular file, or is not readable; `OK` when `intake-record` resolves to a readable project-relative file inside the project root.

**What the provenance row does not prove.** `OK` means only that the declared record path resolves. It is not evidence that a human approved the intake, that assumption transitions were recorded, or that accepted defaults stayed in scope; those remain manual review obligations in [`protocols/discovery-intake.md`](../protocols/discovery-intake.md). A resolved record cites an intake artifact; it does not certify one. This is a different guarantee from the **Provenance Invariant** below, which governs whether *any* row may read `OK`.

**6. submodule registration** (issue #667): when the engine directory is a gitlink (`160000` index mode) inside the consumer repository, verify a `[submodule]` mapping in `.gitmodules` names the kit path. The parser splits each line on the first `=` after stripping one trailing `\r`, so a CRLF `.gitmodules` (a `core.autocrlf=true` checkout) parses identically to an LF one — the v2.0.1 hardening; the `[ \t]` trims alone do not remove the `\r`. Rows: `OK` when the mapping resolves; `MISSING(.gitmodules)` when the gitlink has no mapping (remediation: re-register the submodule or restore the `.gitmodules` mapping — do not delete the gitlink); `SKIP(engine outside repo)` or `SKIP(not a submodule install)` otherwise. `ls-files` is the one git op this check adds to the read-only allowlist above.

**Release-consistency check (`--release` / `-Release`, issue #886):** opt-in, strictly read-only (zero file writes, zero network writes, zero auto-tagging; combining `--fix` with `--release` exits `2` with `prereq\tINCOMPLETE`). `--offline` / `-Offline` runs the local release surfaces without network; see the offline and timeout contract below. Implies `--strict` (preserving `#885` fail-closed `PARTIAL` on `docs-drift`). Default mode stays 100% zero-dependency Bash 3.2-safe; JSON parsers (`jq`/`python3`/`node`) are gated strictly inside `--release` (missing parser fails closed `INCOMPLETE`, exit `1`). Consumes the `#884` manifest (`docs/releases/<version>.json`, optional `--manifest <path>` / `-Manifest <path>`) via `scripts/validate-release-manifest.{sh,ps1}` — never a competing format — and emits one `release-consistency` row with bare verdict `MATCH` | `STALE` | `INCOMPLETE` | `UNAVAILABLE` (precedence: `STALE` > `UNAVAILABLE` > `INCOMPLETE` > `MATCH`) across five surfaces:
- `manifest`: `validate-release-manifest` exit `0` → `MATCH`, `1` → `STALE` (covers mandatory core surfaces, registered owners, and stale visible lines per issue #897), `2` → `INCOMPLETE`.
- `package_version`: first of `package.json`, `pyproject.toml`, `Cargo.toml`, `VERSION` (stripping a single optional leading `v`, e.g. `v1.2.3` → `1.2.3`) vs manifest `version`.
- `git_tag`: latest local `v[0-9]*` tag and commit SHA vs manifest `tag` and `commit_sha`.
- `github_release`: read-only `gh api repos/<repository>/releases/latest` (`tag_name` vs manifest `tag`, ignoring `target_commitish`) plus read-only `git/ref/tags/<tag>` (dereferencing annotated `tag` objects via `git/tags/<sha>`, max 5 hops, until `commit`) vs manifest `commit_sha`; missing `gh`, unauth, or network/API/JSON error fails closed `UNAVAILABLE` (exit `1`, never green); explicit `--offline` reports `SKIP(network)` and still exits `1` (see the offline contract below); 404, empty `tag_name`, or unresolvable ref/object → `INCOMPLETE`.
- `asset_hash`: manifest `asset_sha256` (and `asset_size_bytes`) vs GitHub release asset `digest` (stripping `sha256:`) and/or local `asset_path` SHA-256.

Release-mode edge cases: (a) `branch-freshness` without an upstream falls back to the remote default branch (`origin/HEAD`, `origin/main`, `origin/master`, `upstream/main`, `upstream/master`) via `rev-list --left-right --count` (`STALE(+n)` if behind, `OK` if level/ahead, else `INCOMPLETE(no-upstream)` or `INCOMPLETE(detached)` with named remedy); (b) courier install (`not-a-git-install`, detected before missing-stamp checks so `--json` always sets `courier_install: true`) never silently skips under `--release` — if an Engine stamp is present, a manifest exists, and local `asset_path` SHA-256 matches `asset_sha256`, `version` reports `SKIP(not-a-git-install: manifest-hash-verified)` warning git drift is unmeasured (this verifies the consumer project's own release asset — `asset_sha256` of the downstream artifact — **not** PromptKit engine provenance, which the separate `engine-identity` row reports); if the Engine stamp is absent under `--release` or no local asset hash verifies, `version` fails closed `PARTIAL(not-a-git-install)` (exit `1`; default non-`--release` mode keeps `SKIP(no engine stamp)`).

**Offline runs, bounded probes, and stage timing (issue #899).** `--release --offline` / `-Release -Offline` run `release-local`, `release-tag`, and `release-assets` locally and never invoke `gh`. `PK_DOCTOR_OFFLINE=1` applies the same offline mode to an explicit `--release` / `-Release` run; it does not imply release mode. The `github_release` surface reports `SKIP(network)` with an explicit unverified detail, and the verdict is forced to `INCOMPLETE` with exit `1`; an offline run can never certify a release or turn a release gate green. Every `gh api` call is hard-bounded by `PK_DOCTOR_GH_TIMEOUT` seconds (default `30`; valid `1`–`600`; invalid values fall back to `30`). GNU `timeout`/`gtimeout` is used when present; otherwise a shell watchdog kills the child. A call that exceeds the bound is killed and fails closed as `UNAVAILABLE` with a `stage=release-github` diagnostic; unparseable JSON produces the same stage-specific failure. Responses are cached per endpoint for one invocation, so an endpoint is never fetched twice. One online run makes 2–3 calls (up to 7 with `max_hops=5` annotated tags). Expected wall time is under 10 seconds online. One online run makes at most 7 sequential `gh api` calls, and each call may take up to `PK_DOCTOR_GH_TIMEOUT` seconds plus a 5-second kill grace, so the worst-case GitHub stage is `7 * (PK_DOCTOR_GH_TIMEOUT + 5)` seconds (245 seconds at the default 30). Size the CI step timeout to that budget plus local-stage overhead; at the default per-call timeout, allow at least 245 seconds plus overhead (for example 300 seconds), or set a lower explicit `PK_DOCTOR_GH_TIMEOUT` in CI and size the step to `7 * (timeout + 5)` plus overhead. A 120-second step budget covers only about four worst-case calls at the default timeout and can kill a legitimate worst-case run. Human mode prints one stderr line per stage before the verdict (`stage <name>: <status> (<n>ms)`); `--json` carries `release.stages`, `release.gh.status`/`calls`/`timeout_seconds`, and `release.offline`.

**Degradation rule.** When an input is absent or a tool is missing (`handoff.md`, Task Records, `git`, `jq`), the owning check reports `SKIP(<reason>)` and does not affect the exit code — except under `--release`, where missing JSON parsers (`INCOMPLETE`) and unavailable `gh` (`UNAVAILABLE`) fail closed with exit `1`. An offline run reports `SKIP(network)` for GitHub and still exits `1` because its verdict is forced to `INCOMPLETE`. Never report `OK` for a check that did not run.

**Provenance Invariant.** No executed proof → no green claim: a row may read `OK` only when its check actually executed this run; anything not executed reads `SKIP(<reason>)`.

### Phase 3: Machine-Readable Report & Exit Code

**Output contract.** One line per check, tab-separated, fields in stable order, parseable by `grep`/`awk`:

```text
<scope>\t<STATUS>\t<detail>\t<remediation>
```

Status vocabulary: `OK` | `MATCH` | `PARTIAL` | `WARN` | `STALE` | `MISSING` | `IGNORED` | `DIVERGED` | `SKIP` | `INCOMPLETE` | `UNAVAILABLE` | `WAIVED`. `WARN` is advisory and never contributes to exit `1`; `state-freshness` is its only current emitter (`WARN(near guard)`). Coverage rows qualify the verdict with `(n/N)`; every docs-drift detail carries `coverage=n/N`. Passing `--json` / `-Json` emits valid JSON only on stdout: `{"schema_version":"1","mode":"default|strict|release","exit_code":<n>,"ok":<bool>,"checks":[{"scope","status","detail","remediation"}],"release":null|{"verdict","manifest_path","surfaces":{"manifest","package_version","git_tag","github_release","asset_hash"},"stages":[{"name","elapsed_ms","status"}],"gh":{"status","calls","timeout_seconds"},"offline":<bool>,"edge_cases":{"branch_freshness","courier_install"}}}` where each surface carries `{"status","expected","actual","detail"}` and `stages` carries the four timed stage names in execution order. Under `--release`, a manifest with structured waivers emits a separate `release-waivers` row with status `WAIVED` (gates and defer targets named) and adds a `waivers` surface carrying `WAIVED`; a waiver is never counted as a passed gate and never supports an "all gates passed" claim. Only entries whose `status` is exactly `waived` are rendered; any other value is a validator error and is never displayed as `WAIVED`. A manifest without waivers keeps the five-surface JSON shape.

**Exit-code contract:**

| Code | Meaning |
| :--- | :--- |
| `0` | Every configured check is `OK`, `MATCH`, `PARTIAL` (default mode), `WARN` (advisory), `IGNORED`, or `SKIP` |
| `1` | At least one `STALE`, `MISSING`, `DIVERGED`, `INCOMPLETE`, or `UNAVAILABLE` finding, or any `PARTIAL` under `--strict` / `--release` |
| `2` | `pk:doctor` could not run at all (missing prerequisite or invalid flag combination such as `--fix --release`) |

- `IGNORED` **never** contributes to exit `1`: a path the developer intentionally ignores is a valid configuration, not a health failure.
- `WARN` **never** contributes to exit `1`, in normal mode, `--strict`, `--release`, or `--json`. `WARN(near guard)` is advisory: it says the file is at 90%–100% of a size guard and recommends `pk:checkpoint` before the guard is exceeded. Only `STALE` on the `state-freshness` row blocks release closeout; `MISSING`, `INCOMPLETE`, and `UNAVAILABLE` findings on any row still fail their own checks.
- `INCOMPLETE` and `UNAVAILABLE` are **fail-closed** and contribute to exit `1`, never `0` and never `2`. Exit `2` means no check ran because `pk:doctor` itself lacked a prerequisite; `INCOMPLETE` means a check *did* run and could not establish its answer; `UNAVAILABLE` means a required read-only release probe (such as `gh` or network) was unavailable.
- Precedence when both apply: `2` only when no check could run at all, otherwise `1`. Both twins must implement this line identically.
- `--strict` promotes advisory `PARTIAL` coverage to exit `1` with zero network or ref operations. `--release` implies `--strict`, adds the `release-consistency` check (read-only `gh` query, zero network/file writes), and enforces fail-closed no-upstream and courier-install checks; use it for release evidence.
- `--release --offline` / `-Release -Offline` (or `PK_DOCTOR_OFFLINE=1` with `--release` / `-Release`) skips GitHub with `SKIP(network)` and forces the verdict to `INCOMPLETE`, so it always exits `1` even when every local surface is `MATCH`. It cannot certify a release.

---

## Completion Criteria
- [ ] Every configured check emitted exactly one TAB-separated row in `<scope>\t<STATUS>\t<detail>\t<remediation>` order.
- [ ] Every `OK` row is backed by a check executed this run (Provenance Invariant); every non-executed check reads `SKIP(<reason>)`.
- [ ] Exit code matches the contract above, including `IGNORED` → `0`, `WARN` → `0` (normal, `--strict`, and `--release`), `INCOMPLETE`/`UNAVAILABLE` → `1`, `PARTIAL` → `0` by default and `1` under `--strict` / `--release`, and `2` only when nothing could run.
- [ ] A `state-freshness` row at 90%–100% of either size guard reports exactly `WARN(near guard)` with headroom, stays read-only, and never turns into `STALE` when neither guard is over 100%; a file over either guard reports `STALE(bloat: ...)`. Only `STALE` on this row blocks release closeout.
- [ ] Under `--release` / `-Release`, `release-consistency` consumes `#884` (`docs/releases/<version>.json` + `scripts/validate-release-manifest.{sh,ps1}`), reports `MATCH`/`STALE`/`INCOMPLETE`/`UNAVAILABLE` (unavailable `gh` fails closed `UNAVAILABLE`), handles no-upstream and courier-install edge cases, and supports `--json` / `-Json` with zero writes.
- [ ] `--release --offline` / `-Release -Offline` (or `PK_DOCTOR_OFFLINE=1` with an explicit `--release` / `-Release`) run every local release surface, never invoke `gh`, report `github_release=SKIP(network)`, and exit `1` with `verdict=INCOMPLETE`; an offline run never certifies a release.
- [ ] Every `gh api` call is bounded by `PK_DOCTOR_GH_TIMEOUT` (default `30`, valid `1`–`600`); a timeout or unparseable response names `stage=release-github` and fails closed `UNAVAILABLE`. Stage lines carry elapsed milliseconds before the verdict, and `--json` carries `release.stages`, `release.gh`, and `release.offline`, with no duplicate endpoint fetch in one invocation.
- [ ] docs-drift coverage is explicit: `OK(N/N)` only at full coverage, `PARTIAL(n/N)` naming every missing or placeholder field, and `DIVERGED(<compared>/N: <fields>)` naming every disagreement with `coverage=<compared>/N matched=<matched>/N diverged=<diverged>`; `<compared>` counts every concrete pair examined, and no partial comparison reports a bare `OK`.
- [ ] Mode-scoped expectations hold: no `MISSING` row for a workflow outside the declared profile.
- [ ] Read-only by default: without `--fix`, zero writes, stages, commits, or upgrades performed; with `--fix`, the only write was re-emitting a missing managed host directive block, and every symlinked or out-of-root host path reported `INCOMPLETE` with nothing written.
- [ ] `scripts/check-doctor.sh` and `scripts/check-doctor.ps1` produce identical rows and exit codes for the same input.

## Related References
- Engine version delegation: [`workflows/sync.md`](./sync.md#engine-version-drift-audit), the Engine Version & Drift Audit six-state table.
- Structural template (the 25th workflow, and the precedent for this one): [`workflows/verify-bootstrap.md`](./verify-bootstrap.md).
- Workflow admission gate: [`docs/adrs/0002-workflow-lifecycle-policy.md`](../docs/adrs/0002-workflow-lifecycle-policy.md) §1.
- Routing boundary: [`workflows/route.md`](./route.md#the-engineering-lifecycle-decision-matrix).
- Canonical workflow navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md).
