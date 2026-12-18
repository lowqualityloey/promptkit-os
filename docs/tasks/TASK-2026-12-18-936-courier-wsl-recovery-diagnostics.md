# Task Record: Actionable Native WSL Recovery Commands for Recognized UNC Paths (#936)
<a id="TASK-2026-12-18-936-courier-wsl-recovery-diagnostics"></a>

## Identity
- **Record Type**: `Task Record`
- **Record Form**: `Lite`
- **Task ID**: `TASK-2026-12-18-936-courier-wsl-recovery-diagnostics`
- **Ceremony Level**: `Level 2 (Controlled)`
- **Specification**: `https://github.com/lowqualityloey/promptkit-os/issues/936#issuecomment-7806903169 (superseding P2 triage amendment plus six approved implementation refinements anchored to main 730e92c581db094fb0a1d9bd809a86867f37deae)`
- **Owner / Actor**: `Maintainer @lowqualityloey (task owner and approver); Antigravity (implementation and post-merge reconciliation)`
- **Execution Scope**: `Five authorized files off verified baseline 730e92c581db094fb0a1d9bd809a86867f37deae: package/bin/promptkit-os.js, package/README.md, scripts/tests/run-courier-integrity-pin-fixtures.sh, CHANGELOG.md, and docs/tasks/TASK-2026-12-18-936-courier-wsl-recovery-diagnostics.md.`
- **Approval Boundary**: `Authorized by @lowqualityloey for implementation, PR #942 creation, merge on eafbd7293a4106c0df9f6e8a40a8227edcf64865 (merged 2026-12-18 12:48 UTC as 5bb7b275ee8a108c7565ba471f1b31e633c3684e), #936 closure, and local post-merge Task Record reconciliation. Further housekeeping PRs, new feature work, tagging, publishing, and release preparation remain held.`
- **Created**: `2026-12-18 10:45 UTC`

## Boundaries
- **Objective**: Replace the `<wsl-linux-project-path>` placeholder in `#924` (`formatSystemRootRefusal()`) and `#925` (`formatPreflightFailure()`) diagnostics inside `package/bin/promptkit-os.js` with the identified WSL distribution and a single-shell-quoted native POSIX recovery command (`npx promptkit-os@<resolved-version> ... <linux-path>`) whenever raw, unnormalized diagnostic inputs reliably derive a WSL2 distro and project path, while keeping all `#924` and `#925` safety contracts unchanged.
- **In Scope**:
  - `package/bin/promptkit-os.js` - `add pure parseWslUncPath() and formatPreflightFailure(); preserve raw unnormalized inputs via classifyInitCwd().rawInput and resolveProjectRoot().rawTargetInput; wire concrete WSL distro/POSIX path recovery into formatSystemRootRefusal() and PREFLIGHT_FAILED handling while preserving resolved PKG.version and all #924/#925 safety guards`
  - `package/README.md` - `document concrete WSL UNC recovery command derivation (\\wsl.localhost\ and \\wsl$\) vs generic non-WSL/ambiguous fallback and resolved-version preservation`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `add unit, subprocess, raw control-char/traversal/relative-positional fallback, and disposable npx stub argument-capturing round-trip fixtures`
  - `CHANGELOG.md` - `[Unreleased] Added entry for #936 noting mandatory pre-release release-npm.yml dry_run=true`
  - `docs/tasks/TASK-2026-12-18-936-courier-wsl-recovery-diagnostics.md` - `this Level 2 Task Record`
- **Explicit Non-Goals**:
  - `No automatic ExecutionPolicy bypass; no automatic bash fallback after PowerShell failures; no auto-execution of wsl.exe or recovery commands; no auto-adoption of INIT_CWD; no speculative npm specifier reconstruction beyond resolved PKG.version; no silent path traversal collapse via path.posix.resolve; no changes to package/package.json files allowlist, init.sh, init.ps1, workflows, or templates; no commits, pushes, PRs, tags, or releases.`
- **Dependencies**: `Verified post-PR-#941 origin/main baseline 730e92c581db094fb0a1d9bd809a86867f37deae; mandatory manual .github/workflows/release-npm.yml (dry_run=true) gate carried forward ahead of next release.`
- **Risk**: `Medium` - `Diagnostic commands include user-originated paths and flags and touch the published npm courier binary (package/bin/promptkit-os.js); raw input validation, traversal rejection, and literal POSIX shell quoting must hold under untrusted characters.`
- **Verification Condition**: `run-courier-integrity-pin-fixtures.sh (Linux/WSL and native Windows hosts), bash -n & shellcheck -S warning, npm pack --dry-run (3-entry package.json files allowlist producing exact 4-file npm tarball: LICENSE, README.md, bin/promptkit-os.js, package.json), dual-shell validate-execution-control.{sh,ps1} --strict, validate-references.{sh,ps1} --strict ., validate-workflow-invocation.{sh,ps1}, check-math-labels.{sh,ps1}, strict measure-tokens.{sh,ps1} & measure-ceremony-overhead.{sh,ps1}, run-behavioral-contract-tests.{sh,ps1}, check-changelog-entry.{sh,ps1} against non-empty origin/main...HEAD range, and git diff --check.`

## Acceptance Criteria
- [x] **AC-1 Supported WSL UNC format & raw-input validation**: `parseWslUncPath()` recognizes case-insensitive `\\wsl.localhost\<distro>\<path>` and `\\wsl$\<distro>\<path>` (plus `//...` and single-trailing-slash forms) from original, unnormalized inputs (`rawInput` before `.trim()`, `rawTargetInput` before `pathImpl.resolve()`), without altering installation-root resolution.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js (parseWslUncPath, classifyInitCwd, resolveProjectRoot); scripts/tests/run-courier-integrity-pin-fixtures.sh`
- [x] **AC-2 Concrete distro/path in both #924 & #925 contexts**: `formatSystemRootRefusal()` (`INIT_CWD unc_dir` strictly when `rawPositional == null`) and `formatPreflightFailure()` (`PREFLIGHT_FAILED`) identify the WSL distro and replace `<wsl-linux-project-path>` with a POSIX-quoted recovery command; when an explicit ambiguous positional arg (`rawPositional != null`, including `""`) is given, both Option 1 (`<wsl-linux-project-path>`) and Option 2 (`'\\server\share\project'`) use generic placeholders and never emit `INIT_CWD` alone, while leaving explicit-UNC Option 2 on implicit invocations and all `#924`/`#925` safeguards intact.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js (formatSystemRootRefusal, formatPreflightFailure); scripts/tests/run-courier-integrity-pin-fixtures.sh`
- [x] **AC-3 Resolved `PKG.version` & argument preservation**: Recovery commands emit the exact resolved courier package version (`promptkit-os@${version}`, matching `PKG.version` — e.g. `@latest` resolving to `2.12.2` emits `promptkit-os@2.12.2` for reproducible retry without speculative npm specifier reconstruction) plus mode (`--update`/`--force`) and forwarded flags.
  - **Result**: `Pass`
  - **Evidence**: `package/bin/promptkit-os.js; package/README.md; scripts/tests/run-courier-integrity-pin-fixtures.sh`
- [x] **AC-4 Conservative generic fallback & relative positional boundary**: Non-WSL SMB shares (`\\server\share\...`, spoofed hosts), share roots (`/`), `.`/`..` traversal segments, whitespace-padded or control-char inputs (including trailing newline in `INIT_CWD`), malformed/missing/inaccessible UNCs, and explicit relative/drive-relative/empty/whitespace positional targets under `%SystemRoot%` (`rawPositional != null`) retain generic placeholders across Option 1 and Option 2 without suggesting `INIT_CWD` alone.
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-courier-integrity-pin-fixtures.sh`
- [x] **AC-5 Literal argument round-trip via disposable stub & non-execution**: Copy-pasteable recovery commands for spaces, quotes, `$()`, `$HOME`, backticks, `;`, `&`, and Unicode pass exact literal arguments through a disposable `npx` stub in `sh -c` without executing the real courier or auto-running `wsl.exe`.
  - **Result**: `Pass`
  - **Evidence**: `scripts/tests/run-courier-integrity-pin-fixtures.sh (924-stub-roundtrip, 925-stub-roundtrip)`

## Execution Policy
- **Mode**: `Gated Mode`
- **Batch Authorization**: `N/A - single-issue implementation (#936) authorized by @lowqualityloey on 2026-12-18 10:39 UTC (5-file scope; stop before commit, push, PR, closure, tag, publish, or release)`
- **Soft Checkpoint**: `After parseWslUncPath() and formatPreflightFailure() pass prototype courier fixtures`
- **Hard Checkpoint**: `After all courier, packaging, documentation, execution-control, behavioral, and dual-shell gates pass against exact 5-file diff; stop before commit/push/PR`
- **Event-Driven Checkpoints**: `Any failing courier fixture, package allowlist mismatch, or unexpected scope dependency`
- **Stop Conditions**: `Any failing gate or human review boundary reached`
- **Host Timer Capability**: `Live host timing and forced termination are unavailable inside the kit; commands use host harness timeouts.`

## State and Ownership
- **Execution State**: `completed`
- **Mapped `pk:tasks` Status**: `Done`
- **Active Task Pointer**: `None`
- **Start Time**: `2026-12-18 10:45 UTC`
- **Current Actor**: `Maintainer @lowqualityloey (task closed; local post-merge reconciliation complete)`
- **Next Action**: `Task completed via PR #942 and Issue #936 closure; local Task Record reconciliation held uncommitted/unpushed pending maintainer housekeeping direction.`

### Transition History
| Previous State | New State | Timestamp | Actor | Reason | Evidence |
|---|---|---|---|---|---|
| `N/A` | `planned` | `2026-12-18 10:45 UTC` | `Antigravity` | `Created after @lowqualityloey authorized Level 2 #936 implementation off post-PR-#941 baseline 730e92c581db094fb0a1d9bd809a86867f37deae` | `origin/main @ 730e92c581db094fb0a1d9bd809a86867f37deae; issue #936 comment 7806903169` |
| `planned` | `in_progress` | `2026-12-18 10:45 UTC` | `Antigravity` | `Implemented parseWslUncPath(), formatPreflightFailure(), raw input preservation, package/README.md update, and #936 courier + stub round-trip fixtures` | `package/bin/promptkit-os.js; package/README.md; scripts/tests/run-courier-integrity-pin-fixtures.sh` |
| `in_progress` | `awaiting_review` | `2026-12-18 10:56 UTC` | `Antigravity` | `Verified all courier, packaging allowlist, documentation, execution-control, behavioral, and dual-shell gates; opened PR #942 through Commit 2 (eafbd72)` | `PR #942 (eafbd7293a4106c0df9f6e8a40a8227edcf64865); CI run 50295742878 12/12 PASS; CHECK2_CORRECTED_WIN32=PASS; baseline 730e92c pwsh-reject.cmd reproduced` |
| `awaiting_review` | `completed` | `2026-12-18 12:48 UTC` | `@lowqualityloey / Antigravity` | `PR #942 merged to main (--merge --match-head-commit); Issue #936 closed as COMPLETED; post-merge main CI passed` | `Merge 5bb7b275ee8a108c7565ba471f1b31e633c3684e; issue #936 comment 7840840395; post-merge CI run 50298543324 (4 passed, 8 PR-only skips)` |

## Evidence and Completion
- **Changed Files**:
  - `package/bin/promptkit-os.js` - `add parseWslUncPath() and formatPreflightFailure(); preserve rawInput/rawTargetInput before normalization; upgrade #924 and #925 WSL recovery commands while keeping #924/#925 safeguards and resolved PKG.version`
  - `package/README.md` - `document concrete WSL UNC recovery command derivation, non-WSL/ambiguous generic fallback, and resolved PKG.version behavior`
  - `scripts/tests/run-courier-integrity-pin-fixtures.sh` - `add #936 WSL UNC unit, fallback, relative-positional, stub round-trip, and live Windows host assertions`
  - `CHANGELOG.md` - `[Unreleased] Added entry for #936`
  - `docs/tasks/TASK-2026-12-18-936-courier-wsl-recovery-diagnostics.md` - `this Level 2 Task Record`
- **Scope Change Records**: `None`
- **Checkpoint Records**: `None`
- **Handoff Records**: `None`
- **Verification Evidence**: `WSL Ubuntu LF clone (Node v18.19.1): node -c PASS, bash -n & shellcheck -S warning PASS, run-courier-integrity-pin-fixtures.sh 46/46 PASS (including #936 parser, fallback, no-positional vs 6 ambiguous positional checks across Options 1-3, rawPositional == null check, stub round-trip), validate-execution-control.sh --strict VALID|RECORDS=136|ROOT=., validate-references.sh . --strict PASS (682 md files), validate-workflow-invocation.sh PASS (26 workflows), check-math-labels.sh PASS (960 files), strict measure-tokens.sh (BALANCED=2369/LITE=1424 PASS) & measure-ceremony-overhead.sh PASS, run-behavioral-contract-tests.sh 1253/0 PASS, git diff --check PASS. Windows host (Node v26.15.0): node -c PASS, npm pack ./package --dry-run exact 4-file tarball (LICENSE, README.md, bin/promptkit-os.js, package.json) from 3-entry package.json files allowlist, isolated win32 #936 + live %SystemRoot%/\\wsl.localhost\Ubuntu\tmp subprocess suite CHECK2_CORRECTED_WIN32=PASS, baseline 730e92c reproduction confirmed pre-existing pwsh-reject.cmd EINVAL after 44 passes (BASELINE_730_RC=1, unrelated to #936), validate-execution-control.ps1 -Strict VALID|RECORDS=136|ROOT=., validate-references.ps1 . -Strict PASS (682 md files), validate-workflow-invocation.ps1 PASS, check-math-labels.ps1 PASS, strict measure-tokens.ps1 & measure-ceremony-overhead.ps1 PASS, run-behavioral-contract-tests.ps1 1252/0 PASS (1 Scenario AQ chmod skip).`
- **CI Evidence**: `Pre-merge exact-head PR #942 CI run 50295742878 (head eafbd7293a4106c0df9f6e8a40a8227edcf64865): 12/12 passed, 0 failed, 0 skipped (lane=full; Staged Secret Scan pass; Linux Code Shard ran run-courier-integrity-pin-fixtures.sh 46/46 + #936 matrix pass; Windows Doctor 146/0/1 with expected P20 skip). Post-merge main CI run 50298543324 (commit 5bb7b275ee8a108c7565ba471f1b31e633c3684e): 4 passed (Change Classification, Staged Secret Scan, Linux Docs & Contracts, Windows Docs & Contracts), 8 expected PR-only skips, 0 failed.`
- **Review Evidence**: `Patch source and final PR #942 diff reviewed against baseline 730e92c; Commit 1 applied P2 Option 2 generic placeholder and explicit rawPositional != null presence fix; Commit 2 replaced synthetic /home/ fixture strings with /workspaces/ in scripts/tests/run-courier-integrity-pin-fixtures.sh after initial CI run 50293934430 Staged Secret Scan flagged HOME_ABSOLUTE_PATH (package/bin/promptkit-os.js, package/README.md, and CHANGELOG.md unchanged since Commit 1)`
- **Commit Evidence**: `PR #942 commits 110e8cba3f7c897e126a6ee4706f2a4fb9c08ae5 & eafbd7293a4106c0df9f6e8a40a8227edcf64865; main merge commit 5bb7b275ee8a108c7565ba471f1b31e633c3684e (parents 730e92c581db094fb0a1d9bd809a86867f37deae + eafbd7293a4106c0df9f6e8a40a8227edcf64865)`
- **Pull Request Evidence**: `PR #942 (https://github.com/lowqualityloey/promptkit-os/pull/942) merged cleanly via --merge --match-head-commit at 2026-12-18 12:48:28 UTC; Issue #936 closed as COMPLETED (comment 7840840395); feat/936-wsl-recovery-diagnostics deleted locally and remotely`
- **Release Evidence**: `N/A (mandatory manual release-npm.yml dry_run=true carried forward before next npm publication)`
- **Blocker and Resume Condition**: `None`
- **Completion State**: `completed`
- **Acceptance Results**: `AC-1 Pass; AC-2 Pass; AC-3 Pass; AC-4 Pass; AC-5 Pass`
- **Changed-File Summary**: `Five authorized files delivered on main via PR #942 (package/bin/promptkit-os.js, package/README.md, scripts/tests/run-courier-integrity-pin-fixtures.sh, CHANGELOG.md, and this Level 2 Task Record; +422/-25 across origin/main); post-merge reconciliation updated only this local Task Record.`
- **Completion Exception**: `None (pre-existing Windows .cmd mock EINVAL incompatibility confirmed on baseline 730e92c as a separate maintenance item)`
- **Completion Decision and Timestamp**: `Completed via PR #942 merge and Issue #936 closure at 2026-12-18 12:48 UTC`

Transition rows use the canonical edges from the full template; the last row matches Execution State.
