# Ship Workflow (Release Engineering, Migration Sequencing & Rollback Protocols)

## Fast Shorthand
Trigger anytime with: `pk:ship`

## Mission
Guide the developer through safe, reliable production releases, deployment sequencing, and verification.

Reduce preventable production deployment failures: missing or invalid environment variables at runtime, race conditions between database migrations and application code deployments, unverified releases, and panicked rollbacks.

> **Developer-friendly ship guide:** Treat each release step as a recordable decision, not an implicit action. **Required** evidence identifies the exact revision, environment, command or probe, result, and accountable owner. Use **Not applicable** only with a reason, and use `None` only when there is genuinely no item to record. `CI` means Continuous Integration, `QA` means Quality Assurance, `PII` means Personally Identifiable Information, and `SemVer` means Semantic Versioning. **Example:** `Verification: GET /api/health returned HTTP 200 at the release revision` is clearer than `smoke test passed`. These explanations clarify the workflow without changing its human-only approval boundaries.
>
---

## Preconditions
- Code has passed code review (`pk:review`) and testing gates (`pk:test`).
- Target storage directory: `./docs/releases/` in the host project.
- Access to `templates/release-checklist.md`.
- Recipe: see `docs/recipes/dependency-audit.md` for audit-in-CI, reachability triage, and lockfile vs version bumps.

---

## Core Release Engineering Pillars

### 1. Runtime Environment Variable Validation (Fail-Fast Boot)
Never allow an application with missing or malformed secrets to boot into production:

1. **Native Configuration Validation at Startup**:
    - Validate all production configuration and secrets at the application's startup or deployment boundary using the project's native configuration mechanism. Fail before serving production traffic when required configuration is missing or malformed.
    - Web-application example (TypeScript): validate `process.env` using Zod or `@t3-oss/env-nextjs` inside an `env.ts` configuration module imported at the application entrypoint:
     ```typescript
     // src/env.ts
     import { z } from 'zod';

     const serverEnvSchema = z.object({
       NODE_ENV: z.enum(['development', 'test', 'production']),
       DATABASE_URL: z.string().url(),
       SESSION_SECRET: z.string().min(32),
       STRIPE_SECRET_KEY: z.string().startsWith('sk_'),
     });

     const clientEnvSchema = z.object({
       NEXT_PUBLIC_APP_URL: z.string().url(),
     });

     export const env = {
       ...serverEnvSchema.parse(process.env),
       ...clientEnvSchema.parse(process.env),
     };
     ```
2. **Fail-Fast Crash**:
   - If a required secret is missing, the application process crashes immediately during initialization with an explicit error naming the missing variable. It must never fail hours later during an active user transaction.
3. **Client vs Server Boundary** (applications with a browser-built client bundle; otherwise record `N/A - <reason>`):
    - Never prefix server secrets with the client-exposed prefix of the project's framework (e.g. `NEXT_PUBLIC_` for Next.js, `VITE_` for Vite).
    - Audit client bundle outputs to verify zero server secret leakage.

---

### 2. Zero-Downtime Migration Sequencing
For production systems where multiple application revisions may coexist or rollback compatibility matters, evaluate Expand-Contract sequencing. Database schema changes and application code updates do not deploy at the exact same instant. Follow the **Golden Deployment Rule** (default pattern for live or compatibility-sensitive data; if inapplicable — disposable or pre-deployment database, first deploy with no prior version, one-shot migration, or a system where concurrent versions cannot exist — record the reason and applicable compatibility/rollback evidence):

```
EXPAND PHASE (Additive Changes):
Step 1: Human applies backwards-compatible database migration (new nullable columns/tables).
Step 2: Deploy new application code (writes to both old and new columns).
Result: Zero downtime. Both old and new application instances function concurrently.

CONTRACT PHASE (Destructive Cleanups):
Step 1: Deploy application code that completely stops reading/writing old column.
Step 2: Verify all old containers/pods are terminated and zero traffic references old schema.
Step 3: Human applies database migration to drop deprecated column or table.
Result: Zero downtime. No running instance queries a deleted column.
```

- **Hard Rule**: Never combine an additive change (Expand) and a destructive drop (Contract) in the same release or migration script when Expand-Contract applies (live or compatibility-sensitive data).

> **Actor rule for the pattern above** (Planner: agent | Authorizer: Release Coordinator | Executor: human only): the Expand/Contract steps describe human execution order — the agent plans the sequence and records evidence, never executes migrations.

---

### 3. Staging and Preview Environment Parity
1. **Representative Pre-Production Environments**:
    - Validate the release candidate in an environment sufficiently representative of production before production deployment, when such an environment exists. Examples: ephemeral preview deployments (e.g. Vercel previews, Supabase database branches, Railway staging) verified before merging to `main`.
2. **Data Sanitization**:
   - Non-production environments must use synthetic seed fixtures.
   - Never replicate unmasked production customer PII or payment records into staging environments.

---

### 4. Release Pre-Flight and Automated Smoke Testing
Before declaring a release complete, verify production behavior with active probes:

1. **Pre-Flight Sanity Check**:
   - Clean git tag proposed (do not generate or push without human authorization): `vX.Y.Z`.
   - CI pipeline passed: lint, type-check, unit tests, integration tests.
   - Build artifact size verified (check for bundle size regressions).
2. **Automated Smoke Test Verification**:
   - Immediately after traffic shifts to the new release, the authorized human executor runs the approved probes; the agent defines them and records evidence only. Read-only health checks may use approved automation. Any probe that writes production data or triggers external effects requires separate explicit human authorization and must use a synthetic identity/resource, suppress billing and customer-facing notifications, and define cleanup before execution.
     - **Health Check**: `GET /api/health` returns `200 OK` with database ping latency.
     - **Critical Path Probe**: A synthetic test user authenticates, loads the dashboard, and performs a read. A write-path probe is included only under the side-effect safeguards above.
     - **Edge Cache Invalidation**: Verify stale CDN assets are purged only when separately authorized; otherwise record it as a proposed action.

---

### 5. Instant Rollback Protocol
When production metrics degrade post-release, do not guess or attempt complex live debugging in production. Follow the structured rollback protocol:

#### Rollback Decision Criteria
Use release-specific rollback thresholds defined before deployment and recorded in the release record. Where the project has no established thresholds, record explicit human-approved thresholds or state that automatic thresholding is unavailable. Illustrative defaults (calibrate per project — HTTP/latency signals are meaningless for batch, mobile, or low-volume systems without adaptation): request an immediate Release Coordinator rollback decision if within 15 minutes of deployment:
- HTTP 5xx error rate spikes above 1%.
- P99 latency degrades by more than 50% from baseline.
- Core checkout, authentication, or data persistence flows fail in smoke tests.

#### Execution Runbook
1. **Application Code Rollback (human executes)**:
    - If the rollback criteria above are met, record a rollback proposal as an action block (proposed action, bounded scope, reversal action, resume condition) for the Release Coordinator — do not execute it. The prepared command (redeploy the previous verified commit SHA or platform 1-click rollback in Vercel, Railway, or Kubernetes) is recorded so the human can act immediately.
2. **Database Reversion**:
    - Production migrations intended to support rollback must preserve compatibility with the previous application version (Expand phase) — treat this as a verified precondition, not a guaranteed fact. **Do not roll back database schema during an active incident** unless the migration itself is the demonstrated cause and a separately verified database recovery procedure exists.
3. **Transition to Root Cause Analysis**:
   - After production stability is restored, trigger `pk:debug` in local development to reproduce the failure.

---

## Workflow Steps

### Step 1: Pre-Release Verification
1. Confirm all code passed review (`pk:review`) and quality gates (`pk:test`).
2. Verify that all required environment variables are provisioned in the production dashboard.
3. For Level 3 releases, confirm the canonical Level 2 Task Record at `docs/tasks/<task-id>.md` and its completed Execution-Control Evidence section exist; a missing record or section blocks release completion, and consumer repository status is not an exemption (`N/A` applies only to Level 0 or Level 1 work).
4. Run the read-only `bash .promptkit/scripts/check-doctor.sh` (or the PowerShell twin) and record the `state-freshness` row: `OK`, `WARN(near guard)` (advisory, non-blocking), `SKIP(no STATE.md)`, and `SKIP(guard off)` pass; `STALE(bloat: eligible[+n])` blocks closeout until the existing `pk:checkpoint` archival flush is recorded and the row re-run; `STALE(bloat: irreducible[+n])` blocks silent closeout until the bounded human-approved Section 1 compaction path in `workflows/checkpoint.md` Phase 4 Step 0 is recorded and the row re-run. Never weaken the `6,000`-token guard; `pk:doctor` never auto-archives or writes `docs/STATE.md`.

### Step 2: Determine Migration Sequencing (plan only — human executes)
1. Check if the release contains database migrations and record the sequence as a proposal (Planner: agent | Authorizer: Release Coordinator | Executor: human only — never execute here):
   - If Expand phase: Propose the human execute migrations *before* deploying application code.
   - If Contract phase: Verify application code is deployed and verified *before* proposing the human execute cleanup migrations.

### Evidence-First CI Failure Triage and Release Linkage

When a CI Failure is reported for a release candidate or a candidate under evaluation, use the shared [`Canonical Artifact Contract`](../docs/WORKFLOW-MAP.md#canonical-artifact-contract) and create or link the canonical CI Triage Record at `docs/releases/ci-triage/<ci-failure-id>.md`. Scaffold the record from [`templates/ci-triage-template.md`](../templates/ci-triage-template.md). The record exposes the immutable identity `CI-<provider>-<run-id>` and is owned by the CI triage owner. This section adds evidence and release linkage guidance to `pk:ship`; it does not create a second release authority or replace `pk:debug`, the Local Task Record, human approval, or existing rollback ownership.

#### 1. Collect evidence before classification or remediation

- Start the record in `evidence_requested` when the failure is reported. Collect evidence before classifying the failure or recommending a source change.
- The evidence bundle must identify the check, failed job or command, failure output, revision identifier, execution time, and relevant configuration context. Link the provider run or record the copied output and its source in the CI Triage Record.
- GitHub CLI retrieval is conditional and read-only: use it only when it is available and authenticated for the relevant repository, and only to retrieve run metadata or logs. Do not use it to retry a run, change repository configuration, deploy, roll back, or perform any other remote action.
- If GitHub CLI is unavailable, unauthenticated, inaccessible, or insufficient, request the provider run URL or copied output. Platform-neutral collection may use the provider's run page or export facility, the failed check and job names, the command and relevant log excerpt, the revision and execution time, and the configuration or environment context needed to interpret the failure. Never request or record secrets.
- If the evidence bundle is incomplete, keep the record in `evidence_requested`, record the missing evidence and its owner, and produce an evidence request only. Do not classify the failure or recommend a source-code change.

#### 2. Classify only sufficient evidence and bound remediation

- After the required evidence is recorded, set the record to `evidence_sufficient` and classify it as `test`, `static analysis`, `build`, `dependency or environment`, `infrastructure or transient`, `deployment`, or `unknown`.
- `unknown` is valid when the complete evidence bundle is present but the cause remains unresolved. It is not a substitute for missing logs or an inaccessible run.
- A Remediation Plan may be recorded only when the evidence supports one. It must state the classification, suspected cause, affected scope, minimal change, verification command, and rollback or reversal action. A plan is bounded evidence, not approval to execute it.
- Route local reproduction or debugging needs to `pk:debug`. An engineer records any in-scope source fix and its verification in the canonical Local Task Record; `pk:ship` does not edit source or replace the execution authority.

#### 3. Record each remote action as a separate human-confirmation block

For every proposed remote retry, repository configuration change, deployment, or rollback, add one independent action block in the CI Triage Record with identity `ACTION-<ci-id>-<nnn>`. Each block must record:

- Proposed Action.
- Confirmation State: `pending`, `confirmed`, or `declined`.
- Approver and Confirmation Timestamp. For a pending block, use `N/A - awaiting confirmation` for each field rather than implying approval.
- Bounded Scope.
- Reversal or Rollback Action.
- Resume Condition.

A pending action remains blocked until the human approver records a separate confirmation. Recording a confirmation never executes the action, and confirming or declining one action never authorizes or decides another. A declined action closes only that action; the parent CI Triage Record must receive a new bounded plan or become `blocked` with an owner and precise resume condition. No workflow, validator, or CI result may perform the remote action automatically.

#### 4. Link successful verification before release resumption

- Use the canonical CI states `evidence_requested`, `evidence_sufficient`, `classified`, `remediation_planned`, `awaiting_confirmation`, `local_reproduction_or_fix`, `verification_pending`, `verified`, `linked_to_pk_ship`, and `blocked` as defined by the shared contract. A record may become `blocked` from any state when it has an owner and precise resume condition.
- For a release candidate, link the Remediation Plan and successful Verification Evidence to the existing `pk:ship` pre-release record. Keep `pk:ship` release readiness blocked until the CI Triage Record contains Verification Evidence and reaches `verified`, then link `CI-<provider>-<run-id>` from `docs/releases/<release>.md` and record the release's Verification Link, Verified Result, and Resume Condition. The release linkage state is `linked_to_pk_ship` only after the verified result is linked.
- A classification, proposed remediation, empty blocker list, passing unrelated validator, or successful check that is not the recorded verification does not permit release resumption. A CI Triage Record never becomes release approval; Release Coordinator approval and external-action decisions remain separate.

Deferred mechanics (state-transition implementation, declined-action lifecycle, release handoff behavior, valid or invalid fixtures) are out of scope here. Do not implement them.

### Execution-Control Release Evidence Gate

Before Step 3, record the execution evidence needed by the release evaluation:

- Link the canonical Task Record(s), accepted completion evidence, changed-file summary, exact candidate revision, review result, CI evidence, migration sequencing, rollback plan, and any Scope Change or Exception Records.
- A Level 3 release always requires the canonical Level 2 Task Record and its Execution-Control Evidence section; a missing record or section blocks release completion, and consumer repository status is not an exemption.
- Map every user-observable behavior claim in the release record or published release notes to one claim-scoped row (claim, evidence, scope, status). Evidence from a mount or sign-in surface cannot support a deeper runtime-behavior claim such as seated or interactive session behavior; missing rows, missing scope, and contradictory scope block completion. Keep `earlier evidence — not re-run` and `not verified` explicit — never rewrite them as `passed`. Code-level claims may cite tests or builds directly.
- Static checks validate claim-table presence and status vocabulary; scope-versus-claim alignment is enforced by the Pattern C evidence audit below, not by a second validator or release authority.
- Confirm the task and milestone are in a releasable state and that no unresolved blocker, hard checkpoint, stale handoff, scope mismatch, or revision mismatch remains.
- Link the applicable release-impact evaluation and preserve the distinction between a preliminary candidate and an Approved Release Version.
- Record host/timer limitations and any execution-control validator result as evidence only. A passing validator or CI job cannot approve a version or authorize a tag, hosted release, publication, deployment, or rollback.
- Release Coordinator approval remains explicit and separate. Steps 3-5 below prepare proposals, verification plans, and records; executing tag, push, deployment, or rollback commands remains human-only (see Action Authority Model in `protocols/code-quality-gate.md`). Every approval request to the Release Coordinator renders the Decision Card per the Human Decision & Question Comprehensibility Contract in `protocols/code-quality-gate.md` (Type D — always human, card required).
- When the release executes an approved Level 2/3 plan (e.g. a publication plan), verify its recorded (`plan_path`, `plan_sha256`, `plan_bytes`, `approver`, `approval_event`) identity read-only with `scripts/validate-plan-handoff.sh` (or the `.ps1` twin) before proceeding. A `BLOCKED` result halts release preparation until the approved bytes are restored or a new approval is recorded. Level 0/1 work carries no plan-digest ceremony; historical plans without a digest are `legacy-unverified`, never execution authority.

### Human-Only Remote Action Boundary

The Action Authority Model in [`protocols/code-quality-gate.md`](../protocols/code-quality-gate.md) makes tag, push, hosted-release, deploy, rollback, and production-migration execution human-only. `pk:ship` prepares the candidate, evidence, and exact proposed commands; it never executes them. This section states what can mechanically support that boundary and what remains advisory.

**The opt-in shell guard.** The kit ships one host adapter for the narrowest high-risk surface — an agent-issued release command over the `Bash` tool on Claude Code. It is never installed by `init.sh`, `init.ps1`, or the npm courier, and it is fully reversible:

```bash
node scripts/install-human-only-shell-guard.mjs --root . --install   # INSTALLED | UPDATED | UNCHANGED
node scripts/install-human-only-shell-guard.mjs --root . --check     # CURRENT exit 0; ABSENT/DRIFT exit 1; invalid state exit 2
node scripts/install-human-only-shell-guard.mjs --root . --remove    # REMOVED | ABSENT
```

When installed, a matching `Bash` call is denied before it runs: `git tag` write forms, tag or release-ref pushes (including a non-semver local tag, either side of a split `src:dst` refspec, and a `:ref` deletion), `git update-ref refs/tags/...`, `gh release create|edit|delete|upload|delete-asset`, `gh workflow run|enable|disable`, `gh api` writes to release, tag, or workflow-dispatch paths, and configured `deploy`/`rollback`/`productionMigration` prefixes in `.promptkit/human-only-commands.json`. Read-only inspection (`git tag --list`, `gh release view`, `gh workflow list|view`, GET `gh api` reads) and ordinary branch pushes are allowed. A blocked call names the rule and the exact human action. All remote ref deletions (`--delete`/`-d`) are blocked conservatively, including ordinary branch deletions; use a human or trusted CI identity to delete a remote branch. The checker fails closed with exit 2 on invalid JSON, an empty or oversized payload, a missing root, an unreadable policy, an unknown policy key, a failing local git ref inspection inside a repository, or a missing Node.js runtime; the thin `.sh`/`.ps1` forwarders and the installed hook also exit 2 when `node` is absent. The full command surface, fixture coverage, parser limits, and host capability matrix are in [`docs/ENFORCEMENT.md`](../docs/ENFORCEMENT.md#5e-the-human-only-shell-guard-claude-code-pilot).

**Three layers, and only one is a hook.**

1. **Host tool gate, where supported.** On Claude Code with the guard installed, a matching `Bash` call is blocked. Every other host is advisory: no shipped hook intercepts its shell. The guard does not intercept `Write`/`Edit`, and a model can edit `.claude/settings.json` or use another tool; it is not a sandbox.
2. **Explicit human authorization.** Each remote action remains a separate human-confirmed decision with a Decision Card. The guard cannot supply that approval, and no environment variable may distinguish a human from an agent — a model can set any variable it can see, so `PROMPTKIT_HUMAN=1`-style markers would be spoofable by construction.
3. **A trusted release identity.** CI or a dedicated release identity holds the publish/deploy credentials the agent does not have. This is the layer that survives a host-hook bypass; if the agent shares the human owner's credentials, it is not a boundary either, and no combination of layers makes a shared-credential session unbypassable.

**What this does not change.** The guard executes nothing and authorizes nothing. It does not create a tag, push, release, deployment, or approval, and a `--check` result is evidence only, not release authority. Release Coordinator approval, the Pattern C audit, and the execution-control release evidence gate above remain the record of the decision. The guard makes one host path fail closed when the owner opts in; it does not make GitHub rulesets or Environments unbypassable, and direct human terminal execution is intentionally untouched.

### Pattern C Release Evidence Audit

Before Release Coordinator review, a Pattern C **evidence audit** verifies checklist claims:
- Confirm tag proposals are unexecuted proposals for the Release Coordinator (no git tags created or pushed).
- Confirm verification links resolve to valid artifacts, test logs, and CI triage records.
- Confirm rollback records exist with concrete rollback triggers, commands, and reversal procedures.
- Confirm each claim row's scope supports its claim: mount or sign-in evidence cannot support seated or interactive runtime behavior, and a missing row, missing scope, or contradictory scope blocks release-record completion.
- The verifier operates under the single-pass Pattern C contract (recommendation-only report capped at $\le 15$ lines; creates no release or deployment authority).

### Release Evidence Template Cross-Reference

Use the **Execution-Control Evidence** section in `templates/release-checklist.md` for the Task Record path and ID, specification, state, owner/approval boundary, acceptance and changed-file evidence, candidate revision, verification/CI/review/commit/PR links, checkpoint/handoff, scope or exception records, blockers, host/timer limitation, state freshness, claim-scoped evidence, and release-impact evaluation. Level 2 and Level 3 Controlled Work require it; a Level 3 release is incomplete without the canonical Level 2 Task Record and this section, and consumer repository status is not an exemption (`N/A` is valid only for Level 0 or Level 1 work). This evidence evaluates a candidate against the latest approved predecessor release baseline (or the recorded all-history starting point for a First Release); it does not rewrite historical approved baselines or authorize tag, push, publication, deployment, or rollback.

### Canonical Artifact Linkage

Use the shared [`Canonical Artifact Contract`](../docs/WORKFLOW-MAP.md#canonical-artifact-contract) for release linkage. Save the existing release record at `docs/releases/<release>.md`, expose `RELEASE-<release-slug>` as an explicit anchor, and link the verified result and resume condition there. For a CI failure, link the canonical `CI-<provider>-<run-id>` record from `docs/releases/ci-triage/<ci-failure-id>.md#CI-<provider>-<run-id>` only after the CI record is `verified`; the release record then reaches `linked_to_pk_ship` only after that verified result and its Verification Link, Verified Result, and Resume Condition are recorded. A CI record never becomes release approval. Future state-transition and release-handoff mechanics are out of scope here.

### PromptKit OS Internal Release Evaluation

This repository's release-candidate evaluation procedure is maintained separately in [`docs/internal/release-evaluation.md`](https://github.com/lowqualityloey/promptkit-os/blob/main/docs/internal/release-evaluation.md) and applies only to this repository. Load it only when performing a release evaluation **in this repository**; consumer repositories do not inherit this internal governance pack.

- **Evaluation & Baseline**: Any unresolved blocker leaves the evaluation unapproved.
- **QA & Blocker Review**: The QA/Reviewer must conduct a Blocker review; any correction/re-review must be recorded.
- **Release Notes & Records**: Every public contract change requires Public Release Notes with exactly one supported note entry, draft Changelog Entries, and an Approved Release Record aligning the Approved Release Tag with the Approved Release Version.
- **External Actions**: External-action decisions remain data-only records; `pk:ship` must not automatically run tag commands, push refs, publish changelogs, deploy, or execute rollbacks.

`pk:ship` Steps 3–5 below prepare release actions, verification plans, and records; production-safety guidance stays in force as planning the human executor follows.

---

### Step 3: Prepare Production Deployment (human executes)
1. Prepare the version tag command (`git tag -a vX.Y.Z -m "Release message"`) as a proposal for the Release Coordinator — do not run it.
2. Prepare the production deployment plan (pipeline, migration order per Step 2, verification probes per Step 4) as a proposal — do not push, deploy, or publish. Each remote action is recorded as a separate human-confirmation block per the CI-triage action-block pattern.

### Step 4: Define Post-Deploy Smoke Verification (human executor runs after deploy)
Specify the probes the authorized human release executor runs immediately after traffic shifts to the new release (see Pillar 4 definitions above); the agent prepares the plan and records results supplied by the executor. Read-only probes may use previously approved automation. A probe that writes production data or triggers external effects requires separate explicit authorization, a synthetic identity/resource, suppressed billing and customer-facing notifications, and a cleanup plan before execution.
1. Automated health check endpoints and deployment log inspection.
2. Manual or synthetic verification of the primary user journey in production, using only the approved side-effect safeguards above.
Record expected results and pass thresholds now; the human-authorized deploy and probe execution put them into effect.

### Step 5: Monitor Criteria and Release Record
1. Record the monitoring criteria for the 15-minute post-deploy window (error tracking in Sentry / Datadog / CloudWatch; rollback decision criteria above).
2. Draft the release record in `./docs/releases/` with revision, verification evidence, and sign-off status. Committing follows `pk:commit` with human confirmation — drafting the record does not approve the release.
3. Before declaring the release complete, re-run the read-only `state-freshness` row and record `OK`, `WARN(near guard)` (advisory, non-blocking), `SKIP(no STATE.md)`, or `SKIP(guard off)`; a `STALE(bloat: ...)` verdict blocks closeout until its recorded remediation (checkpoint archival flush for eligible bloat; bounded, human-approved Section 1 compaction for irreducible bloat) is complete and the row is green. Only `STALE` on the `state-freshness` row adds a closeout block here; the other steps' blockers still apply.

#### Consumer Release Status Manifest (consumer repositories only)

A consumer repository may keep one machine-readable status projection at `docs/releases/<version>.json`. It records the lifecycle (`candidate` → `approved` → `tagged` → `published`), version, tag, commit SHA, CI run, source and mirror URLs, asset path/size/SHA-256, approval reference, and the Markdown files that project the same status.

- The Markdown release record remains the authoritative evaluation and approval record. The manifest is a reconciled status projection; it never approves, tags, publishes, deploys, or rewrites a historical release record.
- Every path in `status_owners` must carry exactly one `<!-- RELEASE-STATUS:START -->` / `<!-- RELEASE-STATUS:END -->` block whose `version`, `tag`, `commit`, `status`, `asset_size_bytes`, and `asset_sha256` agree with the manifest, and any Markdown file under `--root` carrying `<!-- RELEASE-STATUS:START -->` must be listed in `status_owners` (unregistered blocks fail with `OWNER_UNREGISTERED`). Refresh a block with `--print-block` (`-PrintBlock`), then validate; do not hand-edit one owner out of agreement.
- Mandatory current-status surfaces (issue #897): `README.md`, `docs/STATE.md`, and the active release note (`docs/releases/<version>.md` or `docs/releases/v<version>.md`) must be registered in `status_owners` whenever the file exists — an existing mandatory surface omitted from `status_owners` fails with `OWNER_MISSING`. `CHECKLIST.md`, `docs/CHECKLIST.md`, `docs/README.md`, `docs/index.md`, and `PROMPTKIT.md` are required only when present *and* status-projecting (carrying a `RELEASE-STATUS` block or a visible `Current release:` / `Shipped:` / `Status:` line). Consumer-specific docs (e.g. `AUTOFISH.md`) are never hardcoded: register them in `status_owners`. Historical notes and `docs/STATE-ARCHIVE.md` are never mandatory and never scanned.
- Visible status lines (issue #897): registered owners are also checked for stale visible `Current release:` / `Shipped:` / `Status:` lines outside the managed block, in plain or bold/italic label form (`**Status**:`, `**Status:**`, `__X__`). A fresh block never hides a stale line. Visible lines are only enforced once the manifest status is `published`: while the manifest is `candidate`, `approved`, or `tagged`, owners may still project the last published release, so an older version is not stale merely because a newer candidate exists and `not published` wording is expected. Once `published`, any semantic-version token disagreeing with the manifest `version` fails, and a `Status:` line claiming unpublished fails even when the version agrees (the two signals are evaluated independently) — both fail with `OWNER_FIELD|<owner>|visible-status|` naming the file and old value. Only the three bounded labels are checked, so changelogs and migration prose do not false-positive.
- Validate before closeout with the installed twin, for example `bash .promptkit/scripts/validate-release-manifest.sh --root .` or `pwsh -NoProfile -File .promptkit/scripts/validate-release-manifest.ps1 -Root .`. A source checkout uses `scripts/...`. Exit `0` is `VALID`; exit `1` is a manifest, filename-stem, or owner mismatch (including `OWNER_UNREGISTERED`); exit `2` is usage, discovery, or JSON parse failure. The validator is read-only and offline.
- In a consumer repository using the manifest, validator exit `1` or `2` blocks release completion, and a passing `VALID|MANIFEST=...|STATUS=...|OWNERS=n` result is required completion evidence archived with the release record. A pass proves internal consistency only; it does not change or replace explicit human authorization and cannot authorize a tag, push, hosted release, publish, deploy, or rollback.
- Schema versions (issue #898): `schema_version` `"1"` remains the historical fixed key set and no v1 record is rewritten; `"2"` adds `waivers`, `approval_recorded_at`, `source_published_at`, and `mirror_published_at`. They are optional except where the rules below require one: the two surface timestamps at `published`, and `approval_recorded_at` when `approved_at == tagged_at`; `waivers` is never required. A `schema_version` `"1"` release keeps its exact key set, output, and behavior; version 2 is opt-in, and a published v2 manifest must record `source_published_at` because `source_url` is always recorded there.
- Waived gates (issue #898): each `waivers` entry requires `gate`, `status: "waived"`, `reason`, `approved_by`, `approved_at`, `defer_to` (a semantic version strictly greater than `version`), and `evidence_ref`; duplicate gates, a missing field, and any status other than `waived` fail with the gate and field named. The validator appends `WAIVERS=n|WAIVED_GATES=...|DEFERRED_TO=...` to the `VALID` line, and `doctor --release` emits a distinct `WAIVED` row. A waiver is never counted as a passed gate and never satisfies an "all gates passed" claim; the release checklist renders `WAIVED — deferred to <version>` with the reason and evidence reference.
- Publication provenance (issue #898): `mirror_url` is a downstream replica of `source_url`, so when both surfaces are recorded `mirror_published_at` must be at or after `source_published_at`; every surface timestamp must be at or after `tagged_at` and `approved_at`, and `published_at` must equal the latest declared surface. `approval_ref` must point at human authorization evidence, and when `approved_at == tagged_at` a v2 manifest requires `approval_recorded_at` to equal `approved_at`, making the same-event claim explicit rather than an unrecorded default. The validator enforces the claim; it cannot observe when the value was written, so an unrecorded backfill must not be presented as an observed approval. Both validators stay strictly read-only; a dedicated approval-recording write helper is deferred to a follow-up issue.
- PromptKit OS's own kit releases are out of scope: they remain governed by their Markdown records under `docs/releases/` and `scripts/validate-release-records.{sh,ps1}`. Do not add a manifest to those records.

The schema, lifecycle field rules, output contract, and fixtures are in [`docs/specs/issue-884-release-status-manifest.md`](../docs/specs/issue-884-release-status-manifest.md).

---

## Anti-Patterns to Avoid

| Anti-Pattern | Consequence | Remedy |
| :--- | :--- | :--- |
| **Unvalidated Environment Variables** | Silent crashes hours after deploy when missing secrets are first accessed. | Validate all production configuration with the project's native mechanism at application startup. |
| **Deploying Code and Migration Simultaneously** | Container start races against migration execution, causing broken queries during rolling update. | Follow the Golden Deployment Rule for live data (Expand before deploy; Contract after deploy); document the escape where it does not apply. |
| **Debugging Live in Production** | Extended customer downtime while developers scramble under pressure. | If approved rollback criteria are met, prepare an action proposal for the Release Coordinator; an explicitly authorized human executor performs rollback. Debug safely in local development using `pk:debug`. |
| **Untested Rollbacks** | Rollback fails because new schema broke backwards compatibility with old code. | Ensure every live-data schema migration is backwards-compatible with previous application version (verified precondition, not assumed). |
| **Skipping Smoke Tests** | Broken client bundles or routing errors discovered by customers instead of engineers. | Run automated smoke tests immediately post-deployment. |

---

## Completion Criteria
- Environment variables validated with startup schema checks using the project's native mechanism.
- Migration sequencing planned in correct phase order (human executes; agent records evidence only) (or escape documented with rationale where Expand-Contract does not apply).
- Post-deployment smoke verification defined with expected results and thresholds.
- Release document drafted in `./docs/releases/`.
- CI-triage linkage recorded (`linked_to_pk_ship` only after verified result, where a CI failure exists).
- Release-impact evaluation linked; preliminary candidate distinguished from Approved Release Version.
- **Goal, Principle & Outcome Claims (conditional)**: When release evidence cites approved goals, active principles, or research claims, reuse existing source and evidence links; keep functional implementation/release acceptance separate from goal achievement; a pending external outcome may remain pending only when outside approved acceptance criteria, and explicitly required outcome measurement is not waived or replaced by release completion; recommendations never authorize release actions.
- Level 3 release record carries the canonical Level 2 Task Record and completed Execution-Control Evidence, including the claim-scoped evidence table and a non-stale `pk:doctor` state-freshness verdict (consumer repositories are not exempt).
- In a consumer repository using a release status manifest (`docs/releases/<version>.json`), validator exit `1` or `2` blocks release completion and a passing `VALID|MANIFEST=...` result is required completion evidence (human authorization boundaries and PromptKit OS's own kit-release scope remain unchanged).
- Release Coordinator authorization recorded for every remote action; no tag, push, deploy, rollback, production migration, remote issue creation, or side-effecting production probe is executed by the agent.
