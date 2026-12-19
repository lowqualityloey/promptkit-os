# Atomic Conventional Commit Workflow

## Fast Shorthand
Trigger anytime with: `pk:commit` (or `/pk-commit`)

## Mission
Transform uncommitted workspace diffs into clean, atomic, high-signal Conventional Commits. Prevent accidental secret leaks, purge temporary debug probes, and enforce single-concern commit boundaries.

---

## Preconditions
- Active Git repository with uncommitted changes (`git status -s` shows modifications).
- The relevant quality checks for the changed artifact and ceremony tier are available per `protocols/code-quality-gate.md` — docs-only changes use the artifact-appropriate gate (e.g. reference/markdown checks), not a compile/typecheck gate.

---

## 5-Phase Commit Protocol

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│                           PK:COMMIT LIFECYCLE                                │
├──────────────┬──────────────┬──────────────┬───────────────┬─────────────────┤
│ Phase 1:     │ Phase 2:     │ Phase 3:     │ Phase 4:      │ Phase 5:        │
│ Context      │ Atomic Group │ Conventional │ Examples &    │ Developer       │
│ Preparation  │ & Staging    │ Message Spec │ Rubric        │ Confirmation    │
│              │ (+ staged    │              │ (reference    │ & Execution     │
│              │ index scan)  │              │ only)         │                 │
└──────────────┴──────────────┴──────────────┴───────────────┴─────────────────┘
```

Phases 1–3 produce and inspect the commit; Phase 4 is reference material (no action); Phase 5 is the only phase that writes the commit. Staging happens exactly once, in Phase 2 — Phase 5 never re-stages.

---

### Phase 1: Context Preparation

1. **Review Local Modifications**: Use `git diff` to review all current changes.
2. **Review Untracked Files**: Inspect untracked files (`??` in `git status -s`). Ensure scratch scripts or build output folders are added to `.gitignore` rather than accidentally committed.
3. **Quality Gate Verification (Evidence-Gated Oracle Gate)**: 
   - You MUST physically execute the project verification command matching the task ceremony tier (`fast` for Level 0, `fast` + `required` for Level 1, full tiers for Level 2/3) and observe `exit code 0` before staging.
   - These commands run against the **working tree**, not the index: when a file has staged and unstaged edits at once, a green run proves nothing about the staged subset. Either verify the exact staged snapshot separately, or state plainly that the evidence covers the working tree only and does not attest the commit's contents.
   - **Bounded Retry & Escape Hatch**: If verification fails, apply a maximum of 2 automated repairs. If prerequisites are unavailable or the 3rd attempt fails, trigger the Escape Hatch: log the blocker as a halting callout (borderless `---` + `>` blockquote by default; `[!WARNING]` only when `card-style: gfm`) and HALT immediately without staging or committing.

### Controlled & Release-Critical Work Commit Gate

After the existing hygiene checks and before staging, Level 2 (Controlled) and Level 3 (Release-Critical) Work must pass this evidence gate linking `docs/tasks/<task-id>.md`. Level 0 (Direct) and Level 1 (Standard) work require clean Conventional Commit syntax and hygiene without mandatory Task Record links:

- Confirm the active `docs/tasks/<task-id>.md` Task Record exists, is in an editable state, and owns the current execution scope. `checkpoint_due`, `blocked`, `paused`, `handoff_ready`, and `aborted` tasks cannot proceed to commit.
- Confirm changed files remain within the recorded scope and every scope expansion has a linked Scope Change Record and required approval or separate Task Record.
- Confirm acceptance-criteria results, verification evidence, changed-file summary, blockers/resume condition, and review prerequisites are recorded. A commit link is not required before the first commit exists; it is added after the human-confirmed commit.
- Confirm the current revision and checkpoint/handoff state are consistent. A hard checkpoint blocks staging and commit actions until explicit resume evidence is recorded.
- Route commit construction, Conventional Commit formatting, staging, and developer confirmation through the rest of this workflow. Validation does not grant commit authority: staging is reversible local preparation, while creating the commit requires developer confirmation (see also the Action Authority Model in `protocols/code-quality-gate.md`).
- After the human confirms the commit, record the exact revision and commit evidence in the canonical Task Record. A record cannot contain the hash of the commit that carries it: the Commit Evidence Entry for a confirmed commit is added in a later commit — for a milestone commit, a docs-only follow-up commit directly on top carries the entry citing the confirmed SHA (the two-commit pattern; a commit cannot contain its own SHA). Validator success proves evidence consistency only; it does not approve the commit.

---

### Phase 2: Atomic Staging (Prefer One Concern Per Commit)

Prefer atomic commits: each commit should represent one coherent, reversible logical change. Avoid bundling unrelated concerns into a single massive commit; if splitting would produce misleading or incomplete history, document the reason instead of force-splitting.

If a session touched multiple layers, propose splitting into sequential commits:

| Layer / Concern | Included Changes | Example Scope |
| :--- | :--- | :--- |
| **Data & Migrations** | Schema files, migrations, RLS policies, seed fixtures | `db`, `schema`, `migration` |
| **Backend & Contracts**| Server actions, endpoints, API contracts, domain services | `api`, `auth`, `server` |
| **Frontend & UI** | Components, hooks, design tokens, responsive styles | `ui`, `design`, `client` |
| **Testing & Fixtures** | Unit tests, Playwright specs, mock factories | `test`, `e2e` |
| **Infrastructure & CI**| GitHub Actions, Dockerfiles, package dependencies | `ci`, `deps`, `config` |
| **Documentation** | RFC specs, ADRs, post-mortems, README updates | `docs`, `adr`, `spec` |

**Staging Rule**:
Explicitly stage only the files relevant to the active atomic concern. Avoid blind `git add .` when multi-concern changes are present.

Stage exactly once, here in Phase 2. Staging is local and reversible, so it does not need developer confirmation; it is also the moment the index snapshot the scans run against is fixed. Do not stage again later — if the index changes after inspection, the Phase 5 gate halts and sends you back to this phase.

**Pre-Commit Secret & Hygiene Scan:**
Run the local harness preflight first: `bash <kit>/scripts/check-harness-security.sh <project>` (PowerShell: `pwsh -File <kit>/scripts/check-harness-security.ps1 -Root <project>`), resolving `<kit>` from `PROMPTKIT.md`. Review its redacted advisory findings; missing/incomplete checks are not a clean bill of health. See `docs/HARNESS-PREFLIGHT.md` in the kit. This working-tree scan does not replace the staged-index checks below.

Immediately after staging and before commit construction, perform a mandatory scan of the staged index for accidental secrets or debug probes, and record the index identity so Phase 5 can prove nothing changed after inspection (Time-of-Check to Time-of-Use safety). These checks inspect the **staged index** (`git diff --cached`), not the working tree — with unstaged modifications present, a clean working-tree check says nothing about what would actually be committed:

```bash
git write-tree
```

Record the printed tree hash. It is the fingerprint of exactly what the commit would contain: if the index is unchanged at Phase 5, `git write-tree` reproduces this hash; if anything was staged, unstaged out of the index, or re-staged since, the hash differs, and the staged-index scans must be re-run before committing.

1. **Staged Content Secret Scan** (known credential-pattern checks — advisory coverage, not proof of absence):
   From the project root, run the kit scanner for your shell:
   ```bash
   bash <kit>/scripts/scan-staged-secrets.sh <project-root>
   ```
   ```powershell
   pwsh -NoProfile -File <kit>/scripts/scan-staged-secrets.ps1 -Root <project-root>
   ```
   It scans added lines using NUL-safe staged paths, disables Git external diff and text-conversion filters, and reports only an escaped file path, added-line number, and detector category. Supported credential-shaped substrings in reported paths are replaced with `REDACTED`; matching content and detected credential values are never printed. Raw Git diagnostics are suppressed so repository paths or other Git error details cannot leak; failures use generic stop guidance. If Git classifies a staged change as binary, the scanner cannot inspect its added lines and fails closed with exit `2`.

   - Exit `0`: no supported patterns were detected; continue.
   - Exit `1`: potential credential patterns were detected; halt and ask the developer to inspect and remove them locally.
   - Exit `2`: the scan could not complete; halt and resolve the scan failure before committing.
   - Exit `3`: narrative-surface findings were detected; halt. These are NOT credential detections — a narrative rule matched prose (for example an absolute home path in a record). Resolve before committing by the first applicable remedy: relativize the path to a `$HOME`-relative (`~/`) or repository-relative form when the file genuinely leaks the local environment; or, when the finding sits in a record or specification surface (`docs/tasks/`, `docs/specs/`, `docs/STATE.md`, `docs/reviews/`) where an absolute path is legitimate evidence, add that exact path to the scanner's externalized allowlist — in consumer projects set the `PROMPTKIT_NARRATIVE_PATHS_EXTRA` environment variable to a project-owned paths file (editing `<kit>/scripts/narrative-surface-paths.txt` inside the installed kit dirties the pinned `.promptkit/` submodule and is wiped on upgrade), while commits inside the PromptKit repository itself append to `scripts/narrative-surface-paths.txt` — instead of rewriting already-written records; or untrack the file. Do not rewrite record or review evidence purely to silence this gate.

   Detectors use portable regular expressions and broad credential prefixes, so false positives are possible. These checks are advisory and do not prove that staged content is free of secrets. Never copy matching content or credential values into terminal output, logs, chat, or the commit.

2. **Suspicious Credential Filename Scan**:
   Verify no credential or environment files are staged or untracked (excluding exact approved public templates like `.env.example`, `.env.template`, `.env.sample`, or `.env.dist`):
   ```bash
   git status --porcelain -z -uall | awk -v RS='\0' 'NF { p=$0; sub(/^[MADRCU?! ][MADRCU?! ] /, "", p); n=split(p, a, "/"); f=a[n]; if (f ~ /(\.pem|\.key)$|id_rsa|credentials\.json|^\.env/) if (f !~ /^\.env\.(example|template|sample|dist)$/) print p }'
   ```
   If any secret files are modified, staged, or untracked, halt immediately and alert the developer to add them to `.gitignore`.

3. **Temporary Probe Purge**:
   Verify that temporary debug logs or probes (`[DEBUG-xxxx]`) from `pk:debug` are removed from staged additions without emitting raw line contents or matching on deleted lines:
   ```bash
   git diff --cached -U0 --no-ext-diff --no-textconv | awk '/^@@ / { h = 1; next } h && /^\+/ { if (substr($0, 2) ~ /\[DEBUG-|console\.log\("DEBUG|dbg!\(/) p = 1 } END { if (p) exit 10 }'; s=(${PIPESTATUS[@]}); if [ ${s[1]} -eq 10 ]; then echo "PROBES_FOUND"; elif [ ${s[0]} -ne 0 ]; then echo "DIFF_FAILED"; else echo "CLEAN"; fi
   ```
   If temporary probes are detected in staged additions (`PROBES_FOUND`), halt and remove them before committing. Never copy matching content or credential values into terminal output, logs, or chat. If the diff inspection fails (`DIFF_FAILED`), halt and resolve the Git failure before proceeding.

---

### Phase 3: Conventional Commit Specification (v1.0.0)

Format all commit messages strictly according to the Conventional Commits specification:

```text
<type>(<scope>): <imperative summary in lowercase, max 72 chars>

- <Context: Why was this change necessary?>
- <Mechanism: Key architectural decision or implementation detail>
- <Impact: Any side effects, schema shifts, or follow-ups required>

[BREAKING CHANGE: <explanation of breaking change and migration path>]
[Closes #<issue-number>]
```


#### Contract Impact Evidence or Maintenance Classification

**Scope — PromptKit OS repository commits only.** This classification exists so PromptKit's own release evaluation can trace contract movement. A consumer repository running `pk:commit` keeps the Conventional Commit format, secret scanning, and probe hygiene above; it is not expected to reproduce PromptKit's internal release-evaluation rubric.

Before developer confirmation, classify every eligible **PromptKit OS repository** commit using one of the two paths below. The classification may be recorded in the commit body or in a stable linked planning or review record. It provides traceability for later QA and release evaluation; it does not approve a version or release. No public contract impact → Maintenance classification; potential public contract impact → Contract Impact Evidence.

##### Public PromptKit Contract Impact

Use this path when a PromptKit OS repository commit intentionally changes a user-observable PromptKit OS workflow, template, protocol, command trigger, documented output schema, required artifact, or documented behavior (otherwise use Maintenance Commit). Record all of the following in the commit body or linked record:

- **Evidence ID**: A stable evidence reference such as `EVIDENCE-YYYY-MM-DD-slug`.
- **Commit Evidence Location**: The commit-body field or linked planning/review record path and anchor containing this evidence.
- **Affected Public PromptKit Contract**: The workflow, template, protocol, trigger, output schema, required artifact, or behavior that changes.
- **User-Observable Before Behavior**: What a PromptKit OS user or maintainer observes before the change.
- **User-Observable After Behavior**: What the user or maintainer observes after the change.
- **Impact Classification**: `User-Facing Additive Contract Change`, `User-Facing Corrective Contract Change`, or `Breaking Contract Change`.
- **Proposed SemVer Candidate Impact**: `minor` for additive, `patch` for corrective, `major` for breaking with complete guidance, or `blocked` when required guidance is missing.
- **Impact Rationale**: Why the proposed impact follows the observable contract evidence.
- **Supporting Planning / Review Record**: The linked record when the evidence is not complete in the commit body, or `N/A` when the body is complete.
- **Migration and Upgrade Guidance**: For a breaking change, identify affected consumers, required consumer actions, and the supported transition path. Missing guidance is a release blocker. Use `N/A` only for non-breaking changes.

The Conventional Commit label is informational, not the versioning authority. A `feat`, `fix`, or `perf` label does not determine SemVer impact by itself. The evidence and later effective-range review determine the candidate.

##### Maintenance Commit

Use this path when a PromptKit OS repository commit has no intentional Public PromptKit Contract change. Record an explicit declaration in the commit body or linked planning/review record:

- **Maintenance Commit**: `Yes`
- **No Intentional Public PromptKit Contract Change**: State this explicitly.
- **Maintenance Rationale**: Explain the documentation, test, refactor, style, chore, or internal evidence purpose.
- **Proposed SemVer Candidate Impact**: `none`
- **Supporting Planning / Review Record**: `[record path or N/A]`

A `docs`, `test`, `refactor`, `style`, or `chore` label does not silently establish the maintenance classification; the explicit declaration is required. A passing evidence check does not authorize staging, committing, pushing, merging, tagging, releasing, publishing, deploying, or rolling back.

---

#### Valid Commit Types:
* `feat`: New user-facing capability or API feature
* `fix`: Bug fix, defect resolution, or regression patch
* `refactor`: Structural rewrite that neither fixes a bug nor adds a feature
* `test`: Adding missing tests or correcting existing test suites
* `docs`: Documentation-only updates (ADRs, RFCs, READMEs)
* `perf`: Code change that improves runtime performance or reduces memory usage
* `style`: White-space, formatting, semicolon, or lint fixes (no production logic change)
* `chore`: Build tasks, package updates, configuration tweaks, or tooling maintenance

#### Summary Rules:
* Use the imperative, present tense: "add" not "added", "fix" not "fixing".
* No trailing period in the first line.
* Keep the first line under 72 characters.
* Always lowercase type and scope.

---

### Phase 4: High-Signal Commit Examples

#### Example 1: Database Migration with Invariant
```text
feat(data): add composite index and RLS policy for organization workspaces

- Add composite index on (org_id, created_at DESC) to speed up workspace queries
- Add Postgres RLS policy restricting workspace access to active organization members
- Scaffold migration file using Expand-Contract pattern
```

#### Example 2: Bug Fix with Root Cause Context
```text
fix(auth): handle expired OAuth refresh token race condition

- Wrap token refresh logic in a mutex lock to prevent concurrent token invalidation
- Add 5-second leeway buffer to token expiration validation
- Purge stale session cookies on refresh failure to force clean re-login

Closes #128
```

#### Example 3: Documentation and ADR
```text
docs(adrs): record decision to adopt UUIDv7 for primary keys

- Document performance benchmark against UUIDv4 in docs/adrs/0003-uuidv7.md
- Record trade-offs on B-tree index fragmentation and sequential sorting
```

---

### Phase 5: Developer Confirmation & Execution

1. Present the staged files and the complete proposed commit message to the developer.
2. If multiple concerns exist, explain the proposed commit sequence.
3. **Staged-Index Integrity Gate (TOCTOU)**: before committing, prove the index still holds what Phase 2 inspected. Recompute the fingerprint and compare it with the recorded value:
    ```bash
    git write-tree   # must equal the hash recorded in Phase 2
    git diff --cached --stat   # must show only the reviewed files
    ```
    - **Identical fingerprint**: the reviewed index is what will be committed; continue.
    - **Different fingerprint**: something was staged or unstaged after inspection. Do not commit. Return to Phase 2, re-run all three staged-index scans against the new index, record the new fingerprint, and repeat this gate.
    - Never "fix" a mismatch by re-staging at this point: that would commit unscanned content.
4. Upon developer confirmation, run the commit command — no staging, because the index was already verified in Phase 2 and re-verified above:
    ```bash
    git commit -m "<subject>" -m "<body-paragraphs>"
    ```
    Exception: inside an explicitly invoked literal `pk:auto --until pr` or `pk:auto --full` run, the declared run boundary satisfies the confirmation requirement for commits within that run; commit evidence is recorded and the draft PR serves as the human review checkpoint (see Action Authority Model in `protocols/code-quality-gate.md`). A bare yes/number/picker reply resolves only the pending commit confirmation offered inside this already invoked `pk:commit` run.

    **AI attribution gate** (only when `PROMPTKIT.md` declares `ai-attribution: off`): before committing, validate the exact message with `bash scripts/check-ai-attribution.sh --root . --message-file <draft>` (or `.ps1`). Exit `1` names the matched prohibited AI signature and remediation — rewrite the message, or surface the conflict with a required notice rather than silently dropping it. Read-only; the opt-in `commit-msg` hook (`scripts/install-attribution-hook.sh`) enforces the same check at commit time. A missing or `host-default` preference skips this gate.
5. Confirm commit creation with `git log -n 1 --stat`.
6. **Dual-Compatible Telemetry Status Card & Interactive Handoff**: Conclude the turn by displaying the status card and invoking the native interactive selection tool (skip the decorative card only when PROMPTKIT.md declares `status-cards: off`; halts still fire):
   - 📊 Milestone: `M2: Core Features` `[■■■■■□□□□□]` 42% (5/12)
   - 🎯 Active: `TASK-04: Tenant CRUD` (Committed)
   - 🟢 Quality Gate: Clean (`5/5 ACs ✓` · `🔒 7 Invariants`)

    ---
    > ### 💡 Next Recommended Step
    > - If completing a task or milestone: run **`pk:checkpoint`** (compact session state & sync `docs/STATE.md`)
    > - If ready to open a pull request for review: ask the human to explicitly invoke **`pk:pr`** (user-only)
    > - If continuing work on the next issue: run **`pk:tasks`**

    Single-callout rule (`protocols/telemetry-cards.md`): this borderless `---` + `>` callout is the clean default; `gfm` renders it as a `[!TIP]` alert only when `card-style: gfm` is declared, and it is never paired with a higher-priority halt callout — at most one human callout per turn. When a negative halt callout is active, it carries the next action and no next-step callout is emitted. Close order follows `protocols/telemetry-cards.md`: TL;DR opening, then the card, then the callout.

   *(You MUST invoke the host's native interactive selection tool e.g. `ask_question` / prompt picker as your final action with Option 1 marked `(Recommended)` so the developer can navigate with arrow keys and confirm with `Enter`; Bounded to closed-set operational choices — for open intent questions (MVP scope, architecture direction, auth or deployment needs), ask in the context window instead, see the Picker routing rule in `workflows/plan.md`)*


---

## Related References
- Canonical workflow navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md)
