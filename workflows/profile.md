# Runtime Profile Switcher Workflow (Lite / Balanced / Turbo)

## Fast Shorthand
Trigger anytime with: `pk:profile` (or `/pk-profile`)

## Mission
Switch the workspace's PromptKit OS profile **at runtime, in-session**, without the developer leaving the chat or remembering installer semantics. Detects the active profile, presents the same visual decision as onboarding, then applies the change through the already-tested, idempotent `init.sh` / `init.ps1` re-injection path and verifies the result mechanically.

Profile economics and token budgets are maintained in [`docs/BENCHMARKS.md`](../docs/BENCHMARKS.md) (single source of numeric truth — do not restate measured token values here).

---

## Preset: `standard` / `solo-fast`

The `preset:` machine line in `./PROMPTKIT.md` is independent of the profile. `standard` (the default when the line is missing) runs the full ceremony surface. `solo-fast` — a solo maintainer on a small repository — keeps routine progress on concise Markdown lines, reserves halt callouts for ACTION REQUIRED and BLOCKED, and drives the five-command loop (`pk:plan`, `pk:auto`, `pk:review`, `pk:commit`, `pk:checkpoint`).

Neither preset relaxes a hard gate. Push, PR, destructive operations and Level 3 work keep their explicit human-approval boundaries, and the verification and evidence gates are identical.

---

## Preconditions & When to Switch
- **Onboarded with Lite, growth needs Balanced** (Level 2/3 work appearing: schema, auth, contracts).
- **Experimenting with Turbo** (parallel subagent waves; requires explicit experimental acknowledgement).
- **Backtracking** after an over-powered install (Balanced → Lite to reduce static overhead).
- **Wrong profile inherited** from a template or team default.

---

## 4-Phase Switch Protocol

```text
┌──────────────┬───────────────┬───────────────┬────────────────┐
│ Phase 1:     │ Phase 2:      │ Phase 3:      │ Phase 4:       │
│ Detect       │ Decide        │ Apply         │ Verify & Close │
└──────────────┴───────────────┴───────────────┴────────────────┘
```

### Phase 1: Detect
1. Read `./PROMPTKIT.md`: parse the machine-readable `profile:` line (authoritative) and the `## 0. PromptKit OS Profile` body.
2. If `PROMPTKIT.md` is missing, do not guess: ask the human to explicitly invoke `pk:onboard` (user-only; or run `init.sh` with the desired flag), then re-enter. Never start `pk:onboard` by inference.
3. Report current profile to the developer in one line.

### Phase 2: Decide (flags, picker, or non-interactive default)
1. **Flag form**: `pk:profile --lite | --balanced | --turbo --experimental`. A flag is an explicit instruction — skip the picker.
2. **Turbo guard**: `--turbo` without `--experimental` (or without explicit in-chat acknowledgement) is **refused**, mirroring `init.sh`: Turbo is experimental, carries up to ~2x measured token cost, and **never** removes the Level 3 human-approval boundary. No files are touched on refusal.
2b. **Turbo suitability check (advisory — runs before the acknowledgement is accepted)**:
   - Ask one question: **"Is this milestone's work parallelizable?"** Evidence source: [`docs/recipes/auto-waves-preflight-checklist.md`](../docs/recipes/auto-waves-preflight-checklist.md) — link it, never restate its ticks.
   - On a "no" answer — dependency-ordered milestones, a single active lane, or sequential review chains — state that parallel waves buy **zero benefit on sequential work** while the experimental cost still applies, offer **Balanced** with the rationale, and record the answer.
   - **Advisory, never blocking**: a "no" routes to Balanced only on operator confirmation, and an explicit `--turbo --experimental` instruction is still honored. Refusal semantics and the Balanced/Lite paths are unchanged.
   - Non-interactive / CI: skip the question, keep the existing acknowledgement requirement, and render no prompt.
3. **Interactive, no flag**: invoke the host's native selection tool (`ask_question` / prompt picker) as the final action of this decision step, with the SAME three options as `pk:onboard`:
   - Option 1: current profile — keep unchanged `(Recommended)`
   - Option 2: Lite — 6 workflows, fastest onboarding path
   - Option 3: Balanced — full 26 workflows, Level 0-3 adaptive ceremony
   - Option 4 (only when not already Turbo): Turbo — experimental, requires acknowledgement
   Hosts without native pickers: fall back to `> [!TIP] ### 💡 Choose profile (Type number & Enter):` with the same ordering.
2c. **Preset flags (independent of the profile)**: `pk:profile --solo-fast` or `pk:profile --standard` sets the `preset:` line and leaves the profile untouched. Apply it by editing `./PROMPTKIT.md` directly — the installer rewrites only the profile line, the `## 0.` body and the directive block — then confirm with `grep '^preset:' PROMPTKIT.md`. State the visible effect (routine output density, the five-command loop) and restate that the hard gates are unchanged. Never infer a preset switch from task size.
4. **Non-interactive / CI** (`PROMPTKIT_NO_INTERACTIVE=1` or no interactive host): never prompt. When an explicit profile flag (`--lite`, `--balanced`, `--turbo --experimental`) or preset flag (`--solo-fast`, `--standard`) is provided, apply it without prompting. When **no flag** is provided, do **not** switch the workspace: report the current active profile read-only and make **no changes** — a runtime profile switch requires an explicit target flag. The Balanced default applies only to fresh `init.sh` / `init.ps1` onboarding installs, never to a no-flag runtime invocation.

### Phase 3: Apply (delegate — do not hand-edit directive blocks)
1. Run the platform installer with the chosen flag from your resolved kit root:
   - Linux/macOS: `./init.sh --<profile>` (Turbo: `--turbo --experimental`)
   - Windows: `.\init.ps1 -<Profile>` (Turbo: `-Turbo -Experimental`)
2. The installer idempotently replaces ONLY the `<!-- PROMPTKIT_START -->`-bounded directive block and updates `PROMPTKIT.md` (bottom `profile:` line and `## 0.` body). User-authored content outside the markers is never rewritten.
3. Preset-only switches skip this phase entirely: no installer run, no directive rewrite, `profile:` stays byte-identical.
4. If the installer reports a malformed/orphaned marker error, STOP and surface it (run `pk:sync` after fixing markers manually) — do not append a second block.

### Phase 4: Verify & Close
1. Return to the host project root first (the installer ran inside the kit directory; the checks below read host files). Confirm mechanically:
   - `grep '^profile:' PROMPTKIT.md` shows the new profile;
   - `## 0.` body matches;
   - directive token size moved in the expected direction: `bash <kit>/scripts/measure-tokens.sh` (Windows: `pwsh <kit>/scripts/measure-tokens.ps1`; resolve `<kit>` to your install dir); consult `docs/BENCHMARKS.md` for current measured values.
2. Display the Dual-Compatible Telemetry Status Card (`📊 / 🎯 / 🟢`) with the new profile, then recommend `pk:sync` so the session hot-reloads the new ruleset from disk.
3. Switching to a lower ceremony profile is a **preference change, not a scope downgrade**: any task already at Level 2/3 keeps its Task Record and evidence gates.

---

## Completion Criteria
- [ ] Profile line AND `## 0.` body agree on the new profile; exactly one directive block present in each configured agent file.
- [ ] Turbo refusal honored when experimental acknowledgement is absent.
- [ ] Turbo suitability question asked before the acknowledgement; the advisory outcome is recorded and an explicit override is still honored.
- [ ] A preset-only switch leaves `profile:` and the directive block untouched and restates the hard-gate guarantee.
- [ ] No prompt rendered in non-interactive contexts (`PROMPTKIT_NO_INTERACTIVE=1`, piped stdin, CI).
- [ ] Token measurement shown post-switch matches expectations for the target profile.
- [ ] `pk:sync` recommended (or executed) so the live session adopts the new directive.

> [!TIP]
> ### 💡 Next Recommended Step:
> - Run **`pk:sync`** to hot-reload the switched ruleset, then continue work — `pk:route` will classify under the new profile.

---

## Related References
- Canonical workflow navigation: [`docs/WORKFLOW-MAP.md`](../docs/WORKFLOW-MAP.md)
- Installer behavior & profile storage: [`protocols/setup.md`](../protocols/setup.md), `init.sh` / `init.ps1`
- Profile economics: [`docs/BENCHMARKS.md`](../docs/BENCHMARKS.md), [`templates/lite-profile.md`](../templates/lite-profile.md)
