### Release Status Manifest Metadata

- **Issue:** [#884](https://github.com/lowqualityloey/promptkit-os/issues/884)
- **Priority:** P1
- **Work Classification:** Level 2
- **Status:** Implemented (schema v2 release-evidence groups added by issue #898)
- **Owner:** Release Engineering
- **Scope:** Consumer repositories only

# Consumer Release Status Manifest

## 1. Purpose

A consumer repository can publish the same release state in several places: a README badge or line, a state file, release notes, and the tag itself. Those copies drift silently. This specification defines one machine-readable manifest as the canonical status projection and a read-only validator that fails when any declared owner disagrees with it.

The manifest records the lifecycle from **candidate** through **approved**, **tagged**, and **published**. It is not a release approval, a tag, or a publication mechanism. It records what a human already decided and did.

### 1.1 Scope

- Applies to **consumer repositories** that opt in by creating `docs/releases/<version>.json`.
- PromptKit OS's own kit releases remain governed by the five Markdown records under `docs/releases/` and by `scripts/validate-release-records.{sh,ps1}`. Those records are authoritative evaluation and approval artifacts and must not be rewritten as manifests.
- Consumer verification inside `pk:doctor --release` is out of scope for this issue. It is deferred to issue #886.
- This issue does not fetch GitHub, inspect tags, download assets, or verify that a recorded CI run or URL exists. Network verification is not a release gate here; recorded identifiers are treated as declarations that owners must agree with.

### 1.2 Non-goals

- Replacing the Release Coordinator, human approval, or the human-only remote action boundary.
- Creating, pushing, or deleting tags; creating hosted releases; publishing assets; deploying; or rolling back.
- Migrating historical release records or reconstructing old manifests.
- Making the default `pk:doctor` run require Node.js, Python, or `jq`.

## 2. Canonical Location and Ownership

A consumer repository has exactly one manifest at:

```text
docs/releases/<version>.json
```

- The filename stem must equal the manifest `version` (for example, `docs/releases/1.2.3.json` for `"version": "1.2.3"`, with no `v` prefix, whereas `"tag"` is `"v1.2.3"`). When `version` is a non-empty string and the filename stem differs, validation fails before `--print-block`/`-PrintBlock` with exit `1` and `MANIFEST_FIELD|<manifest_rel>|version|manifest filename stem '<stem>' must equal version '<version>'|rename the manifest to docs/releases/<version>.json or update version`. The validator does not infer a different name.
- Discovery, when `--manifest`/`-Manifest` is omitted, requires exactly one `docs/releases/*.json`. Zero manifests or more than one exit 2; the operator must name the intended file.
- An explicit manifest path must be repository-relative. Absolute paths and symlinked manifests exit 2 even when they resolve inside the root.
- The manifest and every status owner are read-only inputs. Validation must leave every byte unchanged; rewriting a current-status section is a human/authoring action, not a validator side effect.

### 2.1 Authority and projections

The Markdown release record remains the authoritative evaluation and approval record. The manifest is a generated or reconciled **status projection** of the release lifecycle. Current-status sections in owner files are projections too.

When they disagree, the validator fails and names the field. It does not decide which copy is true, and it never edits an owner to match the manifest. A human resolves the disagreement and re-runs the validator.

## 3. Manifest Schema

Under `schema_version` `"1"` the root must be a JSON object with exactly these 18 keys. Missing, unknown, or duplicate keys fail validation. A v1 record is never rewritten and keeps this exact key set and behavior. `schema_version` `"2"` (issue #898) adds the optional evidence groups in §3.1; the 18 base keys below are unchanged.

| Key | Type | Rule |
| :--- | :--- | :--- |
| `schema_version` | string | `"1"` (historical fixed key set) or `"2"` (adds §3.1 evidence groups). |
| `repository` | string | `owner/name` using letters, digits, `_`, `.`, or `-`. |
| `version` | string | Semantic version `MAJOR.MINOR.PATCH` with optional prerelease/build. |
| `tag` | string | Empty before tagging, otherwise exactly `v` plus `version`. |
| `commit_sha` | string | Lowercase 40- or 64-character hexadecimal revision. |
| `status` | string | `candidate`, `approved`, `tagged`, or `published`. |
| `created_at` | string | Required UTC timestamp `YYYY-MM-DDTHH:MM:SSZ`. |
| `approved_at` | string | Empty or a real UTC timestamp. |
| `tagged_at` | string | Empty or a real UTC timestamp. |
| `published_at` | string | Empty or a real UTC timestamp. |
| `approval_ref` | string | Empty or the human approval reference recorded by the project. |
| `ci_run_url` | string | Empty or an `https` URL. |
| `source_url` | string | Empty or an `https` URL. |
| `mirror_url` | string | Empty or an `https` URL. |
| `asset_path` | string | Empty or a repository-relative path without `..`, backslash, or `|`. |
| `asset_size_bytes` | number | Non-negative integer of at most 15 digits; `0` before publication. |
| `asset_sha256` | string | Empty or a lowercase 64-character SHA-256. |
| `status_owners` | array of strings | At least one unique, root-relative `.md` path without `..` or `|`. |

Timestamps must be real calendar instants. For example, `2026-02-30T00:00:00Z` fails. The order is monotonic: `created_at <= approved_at <= tagged_at <= published_at`, comparing only fields that are present.

`repository` is recorded for provenance. The validator does not contact GitHub or compare it with a remote.

### 3.1 Schema Version 2 Evidence Groups (issue #898)

Version 2 opens exactly four additional keys. They are optional except where the rules below require one: the two surface timestamps at `published`, and `approval_recorded_at` when `approved_at == tagged_at`; `waivers` is never required. A v1 manifest carrying any of them fails with `unknown field`, which keeps historical records valid without rewriting them and makes the version boundary explicit.

| Key | Type | Rule |
| :--- | :--- | :--- |
| `approval_recorded_at` | string | Empty or a real UTC timestamp at or after `approved_at`. Required (and equal to `approved_at`) when `approved_at == tagged_at`. The validator enforces the explicit same-event record, but cannot observe when the value was written, so an unrecorded backfill must not be presented as an observed approval. |
| `source_published_at` | string | Empty before publication; at `published` required when `source_url` is recorded. Must be at or after `tagged_at` and `approved_at`. |
| `mirror_published_at` | string | Empty before publication; at `published` required when `mirror_url` is recorded. Must be at or after `tagged_at` and `approved_at`. |
| `waivers` | array of objects | Empty at `candidate`; each entry requires `gate`, `status: "waived"`, `reason`, `approved_by`, `approved_at`, `defer_to`, `evidence_ref`. See below. |

**Waivers.** A waiver records a gate that was explicitly waived, not passed. Every field is required and each entry rejects unknown or duplicate fields. `gate` is a bounded identifier (letters, digits, `.`, `:`, `_`, `-`; at most 64 characters) and must be unique across the array, and a manifest may list at most 50 gates. `status` must be exactly `"waived"`; `"passed"` or any other value fails. `approved_at` is a real UTC timestamp not before `created_at`. `defer_to` is a semantic version strictly greater than the manifest `version` (`2.0.0` with `defer_to: "2.0.0"` fails). `evidence_ref` and the v2 `approval_ref` must point at human authorization evidence: an `https` URL, `#123`, `owner/repo#123`, or a relative `.md` path with an optional `#anchor`. A bare label such as `owner` fails. The validator reports waivers in its success line (`WAIVERS=n|WAIVED_GATES=...|DEFERRED_TO=...`) and `pk:doctor --release` reports a distinct `WAIVED` row for entries whose `status` is exactly `waived`; a waiver never counts as a passed gate and never produces an "all gates passed" claim.

**Publication surfaces.** `mirror_url` is a downstream replica of `source_url`. When both are recorded, `mirror_published_at` must be at or after `source_published_at`; a mirror that precedes its source fails. Neither surface may precede `tagged_at` or `approved_at` (publication before approval fails). `published_at` remains the publication completion instant: when one or both explicit surface timestamps are present it must equal the latest of them, so a manifest cannot record a source at `03:00` and a mirror at `03:05` while claiming `published_at: 03:00`. When no surface timestamps are present, `published_at` keeps its v1 meaning.

Both validators stay strictly read-only. Recording an approval or a publication surface remains a human/authoring action; a dedicated approval-recording write helper is deferred to a follow-up issue rather than overloading the validators.

## 4. Lifecycle Rules

The status determines which fields must be populated. Empty fields are the empty string, `asset_size_bytes` is `0`, and `status_owners` is always required.

| Field | candidate | approved | tagged | published |
| :--- | :--- | :--- | :--- | :--- |
| `tag` | Empty or `v<version>` | Empty or `v<version>` | `v<version>` required | `v<version>` required |
| `approved_at` | Empty | Required | Required | Required |
| `approval_ref` | Empty | Required | Required | Required |
| `tagged_at` | Empty | Empty | Required | Required |
| `published_at` | Empty | Empty | Empty | Required |
| `ci_run_url` | Empty | Empty | Required | Required |
| `source_url` | Empty | Empty | Required | Required |
| `mirror_url` | Empty | Empty | Empty | Optional `https` URL |
| `asset_path` | Empty | Empty | Empty | Required |
| `asset_size_bytes` | `0` | `0` | `0` | Greater than `0` |
| `asset_sha256` | Empty | Empty | Empty | Required |

A candidate is a proposed release with no approval, tag, CI publication evidence, or asset. Approval records the human decision and reference but still creates no tag. Tagging records the tag and CI/source evidence; publication adds the asset identity and optional mirror.

The validator rejects a later-lifecycle field at an earlier state. It does not require every earlier timestamp to be filled by a later state beyond the table: for example, a published manifest must carry `approved_at` and `tagged_at` because the lifecycle is sequential.

## 5. Status Owner Blocks

Each path in `status_owners` is a regular Markdown file relative to the repository root. It must contain exactly one managed block:

```markdown
<!-- RELEASE-STATUS:START -->
version: 1.2.3
tag: v1.2.3
commit: 0123456789abcdef0123456789abcdef01234567
status: published
asset_size_bytes: 12345
asset_sha256: 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
<!-- RELEASE-STATUS:END -->
```

- The markers are exact. Missing, nested, unclosed, duplicated, or multiple blocks fail.
- The block contains exactly the six managed fields: `version`, `tag`, `commit`, `status`, `asset_size_bytes`, `asset_sha256`.
- Unknown or duplicate fields fail. Missing fields fail.
- Every managed field must equal the manifest value. `tag` therefore also equals `v<version>`.
- A missing, unreadable, symlinked, or outside-root owner fails closed. An owner path that traverses outside the root fails; it is not skipped.
- Owners are deduplicated. Listing the same path twice fails.
- A `status_owners` array with no entries fails. The summary reports `OWNERS=0` for an empty array.
- During owner auditing (after `--print-block`/`-PrintBlock`), the validator scans regular Markdown files (`*.md`) under `--root`/`-Root` — skipping `.git`, `node_modules`, `.promptkit`, `vendor`, `dist`, and `build` directories, symlinked directories and files, and paths resolving outside `--root` — for a trimmed line matching `<!-- RELEASE-STATUS:START -->`. Any file carrying a managed block that is omitted from `status_owners` fails validation (exit `1`), sorted by `<rel_md_path>`, with `OWNER_UNREGISTERED|<rel_md_path>|-|file contains RELEASE-STATUS:START block but is not listed in status_owners|add <rel_md_path> to status_owners or remove the managed block`.

Use the same block in a README, a state file, or release notes. The block is the only recognized status projection; prose outside the markers is not parsed.

### 5.1 Generating the block

`--print-block` (PowerShell: `-PrintBlock`) validates the manifest and prints the canonical six-field block with markers. It performs no owner checks and writes no file. Redirect it into an owner, then remove or update any old block in that file.

The printed block is a projection, not approval. Printing it does not change the manifest status.

## 6. Validation Invocation

Bash:

```bash
bash scripts/validate-release-manifest.sh --root .
bash scripts/validate-release-manifest.sh --root . --manifest docs/releases/1.2.3.json
bash scripts/validate-release-manifest.sh --root . --manifest docs/releases/1.2.3.json --print-block
```

PowerShell 7+:

```powershell
pwsh -NoProfile -File scripts/validate-release-manifest.ps1 -Root .
pwsh -NoProfile -File scripts/validate-release-manifest.ps1 -Root . -Manifest docs/releases/1.2.3.json
pwsh -NoProfile -File scripts/validate-release-manifest.ps1 -Root . -Manifest docs/releases/1.2.3.json -PrintBlock
```

Supported options are `--root`/`-Root`, `--manifest`/`-Manifest`, `--print-block`/`-PrintBlock`, and `--help`/`-Help`. Unknown options exit 2.

Dependencies are deliberately bounded:

- Bash is compatible with macOS `/bin/bash` (Bash 3.2+) and uses POSIX shell utilities only (no `declare -A`, `local -A`, `${var,,}`, `${var^^}`, `|&`, `&>>`, `mapfile`/`readarray`, `coproc`, or other Bash 4+ constructs). It does not require `jq`, Python, or Node.js.
- PowerShell uses `System.Text.Json.JsonDocument` from PowerShell 7. It does not use `ConvertFrom-Json`, because that cmdlet can convert ISO timestamps into `DateTime` and lose the exact string form.

### 6.1 Exit codes

| Code | Meaning |
| :--- | :--- |
| `0` | Manifest and every owner are valid, or `--help`/`-Help` succeeded. |
| `1` | Manifest content, filename stem vs `version`, an owner block, or an unregistered `RELEASE-STATUS:START` block is invalid or stale. |
| `2` | Usage, discovery, input, absolute/symlink manifest, or JSON parse failure. |

### 6.2 Output contract

One diagnostic per line:

```text
CATEGORY|PATH|FIELD|MESSAGE|REMEDY
```

Categories are `MANIFEST_PARSE`, `MANIFEST_FIELD`, `OWNER_FILE`, `OWNER_FIELD`, and `OWNER_UNREGISTERED`. `FIELD` is `-` when the problem is a file or unregistered block. The message names the concrete disagreement; the remedy is a short action. Do not parse prose from the message; parse the category and field.

Success summary:

```text
VALID|MANIFEST=docs/releases/1.2.3.json|STATUS=published|OWNERS=3
VALID|MANIFEST=docs/releases/2.0.0.json|STATUS=published|OWNERS=2|WAIVERS=1|WAIVED_GATES=W1|DEFERRED_TO=2.0.1
```

The `WAIVERS`/`WAIVED_GATES`/`DEFERRED_TO` tokens are appended only when a v2 manifest records waivers, so a manifest without waivers keeps the original line byte-for-byte.

Failure summary:

```text
FAILED|MANIFEST=docs/releases/1.2.3.json|STATUS=published|OWNERS=3|ERRORS=2
```

A JSON parse failure emits `MANIFEST_PARSE|...` and then `FAILED|...|STATUS=|OWNERS=0|ERRORS=n` with exit 2. Diagnostics precede the summary. The summary is the last line.

The format is intentionally line-oriented so release evidence can archive it without a JSON parser. Counts and exit codes are the stable interface; human messages may be reworded without a schema change.

## 7. Reconciliation Workflow

1. Author or update the manifest when the release state changes. Keep the Markdown release record and approval evidence as the authority.
2. Run `--print-block` and put the block in every declared owner. Remove any stale or duplicate block in that file.
3. Run the validator. Resolve every diagnostic by correcting the stale owner or the manifest, never by deleting a field or owner to silence the check.
4. Archive the `VALID` line and the command with the release evidence.

In a consumer repository using the manifest, validator exit `1` or `2` blocks release completion and a passing `VALID|MANIFEST=...` result is required completion evidence (see `workflows/ship.md`). The validator reports reconciliation status; it does not decide or replace human release approval, and PromptKit OS's own kit-release scope remains unchanged.

## 8. Fixtures and Verification

The dual-shell fixture suites are:

```text
scripts/tests/run-release-manifest-tests.sh
scripts/tests/run-release-manifest-tests.ps1
```

They cover all four lifecycle states, `--print-block`, every manifest field class, filename stem vs `version` mismatch, missing/unknown/duplicate keys, malformed JSON, impossible and non-monotonic timestamps, owner discovery, stale version and size, stale hash, missing/duplicate/unknown/duplicate-field blocks, unregistered `RELEASE-STATUS:START` blocks (including pruning `.git`, `node_modules`, `.promptkit`, `vendor`, `dist`, `build`, symlinks, and escaping paths), missing owners, symlink and traversal refusal, empty owners, help, unknown options, and a byte-identical read-only check.

The fixtures live under `scripts/tests/fixtures/release-manifest/`:

- `valid/` — published `1.2.3` (`docs/releases/1.2.3.json`) with three owners (including `docs/releases/v1.2.3.md`).
- `candidate/` — `2.0.0` (`docs/releases/2.0.0.json`) with one owner.
- `approved/` — `2.1.0` (`docs/releases/2.1.0.json`) with one owner.
- `tagged/` — `2.2.0` (`docs/releases/2.2.0.json`) with one owner.
- `filename-mismatch/` — manifest filename stem (`v1.2.3`) disagrees with `version` (`1.2.3`).
- `unregistered-owner/` — an extra Markdown file (`docs/STALE.md`) carries a `<!-- RELEASE-STATUS:START -->` block while omitted from `status_owners`.
- `v2-waiver/` — published `2.0.0` under `schema_version` `"2"` with one structured waiver and split source/mirror publication timestamps; exercises the §3.1 rules and the `WAIVERS` success tokens.
- `v2-waiver-duplicate/` — the same `2.0.0` record with the waiver gate listed twice, pinning the duplicate-gate rejection.

Any single stale owner must fail the suite in both shells. The suites run the production validator; they do not duplicate its parsing logic.

## 9. Security and Failure Behavior

- The validator is offline and read-only. It performs no network request and no remote action.
- It fails closed on unreadable input, symlinked owners, parent traversal, duplicate keys, malformed JSON, and an absolute or symlinked manifest.
- It never follows an owner outside the root. A symlink is rejected rather than resolved.
- It does not execute owner content or manifest strings.
- It does not print secrets. Owner and manifest contents are treated as data.
- A validator pass is evidence of internal consistency only. It is not human approval and cannot authorize a tag, push, publish, deploy, or rollback.

## 10. Relationship to Other Artifacts

- `workflows/ship.md` documents when a consumer repository records the manifest, that validator exit `1` or `2` blocks consumer release completion, and that a passing `VALID|MANIFEST=...` result is required completion evidence.
- `templates/release-checklist.md` records the manifest path and validation result for consumer releases. PromptKit OS's own kit release checklist marks the field `N/A` and continues to use its Markdown release records.
- `scripts/validate-release-records.{sh,ps1}` remains the validator for PromptKit OS kit release records and is unchanged by this specification.
- Future `pk:doctor --release` work (#886) may consume this manifest as one input. That command is not part of this issue.
