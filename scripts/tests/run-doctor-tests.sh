#!/usr/bin/env bash
# Regression harness for the read-only pk:doctor detector (#547).
# Run from repository root: bash scripts/tests/run-doctor-tests.sh
#
# Every fixture is a real nested install: the project root ($root) holds
# PROMPTKIT.md, docs/, host files and the project git repo, while the engine
# lives at $root/.promptkit (a copy of the real checker plus the templates and
# workflows it references). Git-init the engine for version fixtures and the
# project for ignore fixtures. S10 asserts the default (no --fix) run leaves the
# tree byte-identical.

set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(builtin cd -- "$(dirname -- "$0")" && pwd -P)"
REPO_ROOT="$(builtin cd -- "$SCRIPT_DIR/../.." && pwd -P)"
SRC_CHECKER="$REPO_ROOT/scripts/check-doctor.sh"

TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

PASS=0
FAIL=0
SKIPPED=0
SCENARIO_OK=1

pass() { printf 'PASS: %s\n' "$1"; PASS=$((PASS + 1)); }
fail() { printf 'FAIL: %s\n' "$1"; FAIL=$((FAIL + 1)); }
skip() { printf 'SKIP: %s\n' "$1"; SKIPPED=$((SKIPPED + 1)); }
begin() { SCENARIO_OK=1; }
report() { if [[ "$SCENARIO_OK" -eq 1 ]]; then pass "$1"; else fail "$1"; fi; }
scenario_check() {
    if [[ "$1" -ne 1 ]]; then
        printf '  - %s\n' "$2"
        SCENARIO_OK=0
    fi
}
want_status() { scenario_check "$([[ "$STATUS" -eq "$1" ]] && printf 1 || printf 0)" "expected exit $1, got $STATUS"; }
want_contains() { scenario_check "$([[ "$OUT" == *"$1"* ]] && printf 1 || printf 0)" "stdout missing: $1"; }
want_not_contains() { scenario_check "$([[ "$OUT" != *"$1"* ]] && printf 1 || printf 0)" "stdout unexpectedly contains: $1"; }
want_all_ok() {
    local bad
    # SKIP rows are non-failing by the doctor's own exit contract (exit 0 for
    # OK/IGNORED/SKIP), so only non-OK, non-SKIP rows offend.
    bad="$(printf '%s\n' "$OUT" | awk -F'\t' 'NF >= 2 && $2 !~ /^OK(\([0-9]+\/[0-9]+\))?$/ && $2 !~ /^SKIP/ { print }')"
    scenario_check "$([[ -z "$bad" ]] && printf 1 || printf 0)" "expected every row OK; offending rows: $bad"
}

STATUS=0
OUT=""
run_doctor() {
    local root="$1"
    shift
    local checker="$root/.promptkit/scripts/check-doctor.sh"
    [[ -f "$checker" ]] || checker="$SRC_CHECKER"
    STATUS=0
    OUT="$(bash "$checker" "$root" "$@" 2>&1)" || STATUS=$?
}

snapshot_tree() { (builtin cd -- "$1" && tar --exclude=.git -cf - . 2>/dev/null | sha1sum); }

HOST_RELS="AGENTS.md CLAUDE.md .opencode/rules.md .cursorrules GEMINI.md .windsurfrules .github/copilot-instructions.md .clinerules .traerules CONVENTIONS.md"

# Lay down the engine copy at $dir/.promptkit: the real checker plus the
# templates and the route workflow its rendered block references.
install_engine() {
    local dir="$1"
    mkdir -p "$dir/.promptkit/scripts" "$dir/.promptkit/templates" "$dir/.promptkit/workflows"
    cp "$SRC_CHECKER" "$dir/.promptkit/scripts/check-doctor.sh"
    cp "$REPO_ROOT/scripts/validate-release-manifest.sh" "$dir/.promptkit/scripts/validate-release-manifest.sh"
    cp "$REPO_ROOT/templates/agent-directive-template.md" "$dir/.promptkit/templates/"
    cp "$REPO_ROOT/templates/agent-directive-lite-template.md" "$dir/.promptkit/templates/"
    cp "$REPO_ROOT/workflows/route.md" "$dir/.promptkit/workflows/"
}

init_engine_repo() {
    local dir="$1"
    git -C "$dir/.promptkit" init -q
    git -C "$dir/.promptkit" config user.name Fixture
    git -C "$dir/.promptkit" config user.email fixture@example.invalid
    printf '# engine\n' > "$dir/.promptkit/ENGINE.md"
    git -C "$dir/.promptkit" add -A
    git -C "$dir/.promptkit" commit -qm 'engine base'
    git -C "$dir/.promptkit" branch -M main 2>/dev/null || true
    git -C "$dir/.promptkit" update-ref refs/remotes/origin/main HEAD
}

TEMPLATE_KIT=""
make_kit() {
    local name="$1" profile="${2:-balanced}"
    local dir="$TMP/$name"
    cp -R "$TEMPLATE_KIT" "$dir"
    if [[ "$profile" != balanced ]]; then
        printf 'profile: %s\n' "$profile" > "$dir/PROMPTKIT.md"
    fi
    printf '%s' "$dir"
}

write_host() {
    local dir="$1" rel="$2" sha="$3"
    mkdir -p "$dir/$(dirname -- "$rel")"
    {
        printf '<!-- PROMPTKIT_START -->\n'
        printf '## PromptKit OS\n'
        printf 'Engine: v1.2.3 (%s) - stamped at install time\n' "$sha"
        printf 'Lite - 6 workflows\n'
        printf '<!-- PROMPTKIT_END -->\n'
    } > "$dir/$rel"
}

write_hosts() {
    local dir="$1" sha="$2" rel
    for rel in $HOST_RELS; do
        # #764: a normal install writes the managed block to AGENTS.md only.
        # GEMINI.md is written explicitly by the split fixtures below.
        [[ "$rel" == "GEMINI.md" ]] && continue
        write_host "$dir" "$rel" "$sha"
    done
}

write_state() {
    local dir="$1" sha="$2" exec_state="${3:-completed}" id="${4:-TASK-2026-01-01-fixture}"
    cat > "$dir/docs/STATE.md" <<EOF
# Project State & Living Execution Tracker

## 1. Executive Summary & Current Position
- **Engine Version**: v1.2.3 @ $sha

---

## 3A. Execution-Control Projection (Optional)

- **Task ID**: \`$id\`
- **Task Record**: \`docs/tasks/$id.md\`
- **Execution State**: \`$exec_state\`
- **Active Task Pointer**: \`docs/tasks/$id.md\`
- **Next Action**: \`Complete fixture\`
- **Owner / Current Actor**: \`Implementor\`
- **Ceremony Level**: \`Level 2 (Controlled)\`
- **Specification**: \`Fixture specification\`
- **Execution Scope**: \`fixture scope\`
- **Start Time**: \`2026-01-01T00:00:00Z\`
- **Mapped \`pk:tasks\` Status**: \`$exec_state\`

---

## 4. Locked Technical Invariants (Do Not Undo)
- none
EOF
}

write_task() {
    local dir="$1" id="$2" exec_state="${3:-completed}"
    cat > "$dir/docs/tasks/$id.md" <<EOF
# Task Record: fixture

- **Task ID**: \`$id\`
- **Owner / Actor**: \`Implementor\`
- **Current Actor**: \`Implementor\`
- **Active Task Pointer**: \`docs/tasks/$id.md\`
- **Next Action**: \`Complete fixture\`
- **Ceremony Level**: \`Level 2 (Controlled)\`
- **Specification**: \`Fixture specification\`
- **Execution Scope**: \`fixture scope\`
- **Start Time**: \`2026-01-01T00:00:00Z\`
- **Mapped \`pk:tasks\` Status**: \`$exec_state\`

## 5. State and Active Ownership
- **Execution State**: \`$exec_state\`
EOF
}

INTAKE_RECORD_REL="docs/specs/2026-01-01-intake-fixture.md"

write_intake_complete() {
    local dir="$1"
    mkdir -p "$dir/docs/specs"
    printf '# Intake Record\n\n- **close_reason**: complete\n' > "$dir/$INTAKE_RECORD_REL"
    printf 'intake-status: complete\nintake-record: %s\n' "$INTAKE_RECORD_REL" >> "$dir/PROMPTKIT.md"
}

set_intake_lines() {
    local dir="$1" status="${2-}" record="${3-}"
    {
        printf 'profile: balanced\n'
        [[ -n "$status" ]] && printf 'intake-status: %s\n' "$status"
        [[ -n "$record" ]] && printf 'intake-record: %s\n' "$record"
    } > "$dir/PROMPTKIT.md"
}

make_healthy() {
    local name="$1" profile="${2:-balanced}"
    local dir sha
    dir="$(make_kit "$name" "$profile")"
    sha="$(git -C "$dir/.promptkit" rev-parse --short HEAD)"
    write_hosts "$dir" "$sha" "$profile"
    write_state "$dir" "$sha"
    write_task "$dir" "TASK-2026-01-01-fixture" "completed"
    write_intake_complete "$dir"
    printf '%s' "$dir"
}

# S1 (Scenario 1): a healthy Balanced install reports every row OK, exit 0.
s1() {
    local root
    root="$(make_healthy s1 balanced)"
    run_doctor "$root"
    want_status 0
    want_all_ok
}

# S2 (Scenario 2, the loey_space replay): stale engine, an ignored managed
# path, and a STATE 3A projection diverging from the canonical Task Record.
s2() {
    local root tip i sha
    root="$(make_healthy s2 balanced)"
    git -C "$root/.promptkit" checkout -q -b stale
    i=1
    while [[ "$i" -le 8 ]]; do
        printf 'stale %s\n' "$i" >> "$root/.promptkit/stale.txt"
        git -C "$root/.promptkit" add stale.txt
        git -C "$root/.promptkit" commit -qm "stale $i"
        i=$((i + 1))
    done
    tip="$(git -C "$root/.promptkit" rev-parse HEAD)"
    git -C "$root/.promptkit" checkout -q main
    git -C "$root/.promptkit" update-ref refs/remotes/origin/main "$tip"
    printf 'docs/\n' > "$root/.gitignore"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_state "$root" "$sha" "in_progress"
    run_doctor "$root"
    want_status 1
    want_contains $'version\tSTALE(+8)'
    want_contains 'engine v1.2.3 is 8 commit(s) behind'
    want_contains $'ignore:docs\tIGNORED('
    want_contains '.gitignore:1:docs/'
    want_contains $'docs-drift\tDIVERGED('
    want_contains 'Execution State'
}

# S3 (Scenario 3): an intentional ignore alone does not fail health.
s3() {
    local root
    root="$(make_healthy s3 balanced)"
    printf 'docs/\n' > "$root/.gitignore"
    run_doctor "$root"
    want_status 0
    want_contains $'ignore:docs\tIGNORED(.gitignore:1:docs/)'
    want_not_contains 'STALE'
    want_not_contains $'\tMISSING'
    want_not_contains 'DIVERGED'
}

# S4 (Scenario 4): no handoff.md and no canonical Task Record degrades to SKIP.
s4() {
    local root sha
    root="$(make_kit s4 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-<task-id>\`
- **Task Record**: \`docs/tasks/<task-id>.md\`
- **Execution State**: \`[planned]\`
EOF
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tSKIP(no task record)'
    want_contains 'coverage=0/10'
    want_not_contains 'DIVERGED'
}

# S5 (Scenario 5): a Lite install expects only the 6 Lite workflows; no row is
# flagged MISSING for Balanced-only workflows.
s5() {
    local root
    root="$(make_healthy s5 lite)"
    run_doctor "$root"
    want_status 0
    want_all_ok
    want_not_contains $'\tMISSING'
}

# S6 (Scenario 6): an unexpected git exit status is fail-closed INCOMPLETE and
# exit 1, never OK and never 2.
s6() {
    local root fakebin
    root="$(make_healthy s6 balanced)"
    fakebin="$TMP/s6-bin"
    mkdir -p "$fakebin"
    printf '#!/bin/sh\nexit 3\n' > "$fakebin/git"
    chmod +x "$fakebin/git"
    STATUS=0
    OUT="$(PATH="$fakebin:$PATH" bash "$root/.promptkit/scripts/check-doctor.sh" "$root" 2>&1)" || STATUS=$?
    want_status 1
    want_contains $'ignore:.promptkit\tINCOMPLETE'
    want_contains 'unexpected status 3'
    want_not_contains $'ignore:.promptkit\tOK'
}

# S7 (Scenario 7): a host file present but missing the block is MISSING.
s7() {
    local root sha
    root="$(make_kit s7 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    printf '# Agent notes without the managed block\n' > "$root/AGENTS.md"
    run_doctor "$root"
    want_status 1
    want_contains $'host:AGENTS.md\tMISSING'
}

# S8 (Scenario 8): absent PROMPTKIT.md is the exit-2 could-not-run prerequisite.
s8() {
    local root
    root="$TMP/s8"
    mkdir -p "$root"
    run_doctor "$root"
    want_status 2
    want_contains $'prereq\tINCOMPLETE'
    want_contains 'no PROMPTKIT.md at KIT_ROOT'
}

# S9 (--fix): re-emits the missing block and leaves a healthy run.
s9() {
    local root sha
    root="$(make_kit s9 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    printf '# Agent notes without the managed block\n' > "$root/AGENTS.md"
    run_doctor "$root"
    want_status 1
    want_contains $'host:AGENTS.md\tMISSING'
    run_doctor "$root" --fix
    want_status 0
    want_contains 're-emitted by --fix'
    want_contains $'host:AGENTS.md\tOK'
    if ! grep -qE '^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*$' "$root/AGENTS.md"; then
        scenario_check 0 'AGENTS.md does not contain the managed block after --fix'
    fi
}

# S10: without --fix the doctor is read-only; the tree is byte-identical.
s10() {
    local root before after
    root="$(make_healthy s10 balanced)"
    before="$(snapshot_tree "$root")"
    run_doctor "$root"
    after="$(snapshot_tree "$root")"
    want_status 0
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'tree changed across a default (no --fix) run'
}

# N1: a nested engine one commit behind its OWN origin/main is STALE(+1), and a
# project ignore rule on the engine directory is reported against .promptkit.
n1() {
    local root sha tip
    root="$(make_healthy n1 balanced)"
    printf 'engine +1\n' > "$root/.promptkit/extra.txt"
    git -C "$root/.promptkit" add extra.txt
    git -C "$root/.promptkit" commit -qm 'engine +1'
    tip="$(git -C "$root/.promptkit" rev-parse HEAD)"
    git -C "$root/.promptkit" reset -q --hard HEAD~1
    git -C "$root/.promptkit" update-ref refs/remotes/origin/main "$tip"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    write_state "$root" "$sha"
    printf '.promptkit/\n' > "$root/.gitignore"
    run_doctor "$root"
    want_status 1
    want_contains $'version\tSTALE(+1)'
    want_contains 'engine v1.2.3 is 1 commit(s) behind'
    want_contains $'ignore:.promptkit\tIGNORED('
    want_contains '.gitignore:1:.promptkit/'
    want_not_contains $'ignore:.\t'
}

# N2: --fix renders <engine_relpath>/workflows/... and that path exists.
n2() {
    local root
    root="$(make_kit n2 balanced)"
    printf '# Agent notes without the managed block\n' > "$root/AGENTS.md"
    run_doctor "$root" --fix
    want_status 0
    want_contains 're-emitted by --fix'
    scenario_check "$([[ -f "$root/.promptkit/workflows/route.md" ]] && printf 1 || printf 0)" 'engine route.md missing before --fix check'
    if ! grep -q '\.promptkit/workflows/route.md' "$root/AGENTS.md"; then
        scenario_check 0 'rendered block does not reference .promptkit/workflows/route.md'
    fi
    if grep -q 'KIT_DIR_REL' "$root/AGENTS.md"; then
        scenario_check 0 "rendered block left an unsubstituted \$KIT_DIR_REL token"
    fi
}

# N3: docs-drift reports coverage (OK(N/N), PARTIAL(n/N), DIVERGED(n/N: fields))
# and never bare-OKs a partial comparison (#885).
n3() {
    local root sha
    root="$(make_kit n3 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced

    # (a) one concrete pair disagrees -> DIVERGED(1/10): coverage counts the pair
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-2026-01-01-n3\`
- **Task Record**: \`docs/tasks/TASK-2026-01-01-n3.md\`
EOF
    cat > "$root/docs/tasks/TASK-2026-01-01-n3.md" <<'EOF'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3-other`
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'docs-drift\tDIVERGED(1/10: Task ID)'
    want_contains 'coverage=1/10 matched=0/10 diverged=1'

    # (b) two concrete pairs, one disagrees -> DIVERGED(2/10)
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-2026-01-01-n3\`
- **Task Record**: \`docs/tasks/TASK-2026-01-01-n3.md\`
- **Execution State**: \`in_progress\`
EOF
    cat > "$root/docs/tasks/TASK-2026-01-01-n3.md" <<'EOF'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `blocked`
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'docs-drift\tDIVERGED(2/10: Execution State)'
    want_contains 'coverage=2/10 matched=1/10 diverged=1'

    # (c) no shared field concrete on either side -> SKIP, never OK
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-<task-id>\`
- **Task Record**: \`docs/tasks/TASK-2026-01-01-n3-ph.md\`
- **Execution State**: \`[planned]\`
EOF
    cat > "$root/docs/tasks/TASK-2026-01-01-n3-ph.md" <<'EOF'
# Task Record: n3-ph
- **Task ID**: `TASK-<task-id>`
- **Execution State**: `[planned]`
- **Next Action**: `[action]`
EOF
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tSKIP(no comparable field)'
    want_contains 'coverage=0/10'
    want_not_contains $'docs-drift\tOK'
    want_not_contains 'DIVERGED'

    # (d) two concrete fields diverge -> one verdict naming every field (#670)
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-2026-01-01-n3\`
- **Task Record**: \`docs/tasks/TASK-2026-01-01-n3.md\`
- **Execution State**: \`in_progress\`
- **Next Action**: \`Finalize the fixture\`
- **Owner / Current Actor**: \`Implementor\`
EOF
    cat > "$root/docs/tasks/TASK-2026-01-01-n3.md" <<'EOF'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Next Action**: `Ship the different action`
- **Current Actor**: `Reviewer`
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'docs-drift\tDIVERGED(4/10: Next Action; Owner / Current Actor)'
    want_contains 'coverage=4/10 matched=2/10 diverged=2'
    want_not_contains $'docs-drift\tDIVERGED(4/10: Task ID)'
    # (#824) asymmetric labels name both sides in the detail and remediation
    want_contains "STATE 3A \"Owner / Current Actor\" maps to Task Record \"Current Actor\""
    want_contains "Copy the record's \"Current Actor\" value into 3A's \"Owner / Current Actor\""

    # (e) prose normalization: reflowed whitespace and extra backticks agree (#671)
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-2026-01-01-n3\`
- **Task Record**: \`docs/tasks/TASK-2026-01-01-n3.md\`
- **Execution State**: \`in_progress\`
- **Next Action**: \`\`  Finalize   the   fixture  \`\`
EOF
    cat > "$root/docs/tasks/TASK-2026-01-01-n3.md" <<'EOF'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Next Action**: `Finalize the fixture`
EOF
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tPARTIAL(3/10)'
    want_contains 'coverage=3/10'
    want_not_contains 'DIVERGED'
    want_not_contains 'Next Action ('

    # (f) ceremony vocabulary: record uses the legacy "Controlled Work" prose, 3A the
    # canonical enum — same level, so the projection agrees (#668)
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-2026-01-01-n3\`
- **Task Record**: \`docs/tasks/TASK-2026-01-01-n3.md\`
- **Execution State**: \`in_progress\`
- **Ceremony Level**: \`Level 2 (Controlled)\`
EOF
    cat > "$root/docs/tasks/TASK-2026-01-01-n3.md" <<'EOF'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Ceremony Level**: `Level 2 (Controlled Work)`
EOF
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tPARTIAL(3/10)'
    want_not_contains 'DIVERGED'

    # (g) ceremony level 1 vs 2 still diverges after normalization
    cat > "$root/docs/tasks/TASK-2026-01-01-n3.md" <<'EOF'
# Task Record: n3
- **Task ID**: `TASK-2026-01-01-n3`
- **Execution State**: `in_progress`
- **Ceremony Level**: `Level 1 (Standard)`
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'docs-drift\tDIVERGED(3/10: Ceremony Level)'
    want_contains 'coverage=3/10 matched=2/10 diverged=1'
}

# N20: coverage verdicts — OK only at 10/10; a missing or placeholder record
# field is PARTIAL(9/10) (advisory by default, failing under --strict/--release) (#885).
n20() {
    local root sha id
    id="TASK-2026-01-01-n20"
    root="$(make_kit n20 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    write_state "$root" "$sha" in_progress "$id"
    write_task "$root" "$id" in_progress

    # N/N: every required shared field is concrete and agrees.
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tOK(10/10)'
    want_contains 'coverage=10/10'

    # 9/N: a missing record header is reported, not skipped.
    awk '!/Start Time/' "$root/docs/tasks/$id.md" > "$root/docs/tasks/$id.tmp"
    mv "$root/docs/tasks/$id.tmp" "$root/docs/tasks/$id.md"
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tPARTIAL(9/10)'
    want_contains 'Start Time (missing in Task Record)'
    want_contains 'coverage=9/10'
    run_doctor "$root" --strict
    want_status 1
    want_contains $'docs-drift\tPARTIAL(9/10)'
    run_doctor "$root" --release
    want_status 1
    want_contains $'docs-drift\tPARTIAL(9/10)'

    # 9/N: a placeholder record value is reported the same way.
    write_task "$root" "$id" in_progress
    awk '/Start Time/ { print "- **Start Time**: `[pending]`"; next } { print }' \
        "$root/docs/tasks/$id.md" > "$root/docs/tasks/$id.tmp"
    mv "$root/docs/tasks/$id.tmp" "$root/docs/tasks/$id.md"
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tPARTIAL(9/10)'
    want_contains 'Start Time (placeholder in Task Record)'

    # 10/10 with exactly one concrete divergence: coverage stays 10/10 (#885).
    write_state "$root" "$sha" completed "$id"
    write_task "$root" "$id" completed
    awk '/^- \*\*Next Action\*\*: `Complete fixture`$/ { print "- **Next Action**: `Ship something else`"; next } { print }' \
        "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'docs-drift\tDIVERGED(10/10: Next Action)'
    want_contains 'coverage=10/10 matched=9/10 diverged=1'
}

# N21: every early-return docs-drift SKIP names coverage=0/10 (#885).
n21() {
    local root sha id
    id="TASK-2026-01-01-n21"
    root="$(make_kit n21 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced

    rm -f "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tSKIP(no STATE.md)'
    want_contains 'coverage=0/10'

    write_state "$root" "$sha" in_progress "$id"
    awk '
        /^- \*\*Task ID\*\*/ { print "- **Task ID**: `not-a-task-id`"; next }
        /^- \*\*Task Record\*\*/ { print "- **Task Record**: `docs/tasks/<task-id>.md`"; next }
        { print }
    ' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tSKIP(no task record)'
    want_contains 'Task ID is not a canonical task identifier'
    want_contains 'coverage=0/10'

    write_state "$root" "$sha" in_progress "$id"
    awk '
        /^- \*\*Task Record\*\*/ { print "- **Task Record**: `../outside.md`"; next }
        { print }
    ' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 0
    want_contains 'canonical Task Record path is absent or unusable'
    want_contains 'coverage=0/10'
}

# N4: a deleted universal AGENTS.md is MISSING (re-run the installer), exit 1.
n4() {
    local root
    root="$(make_healthy n4 balanced)"
    rm -f "$root/AGENTS.md"
    run_doctor "$root"
    want_status 1
    want_contains $'host:AGENTS.md\tMISSING'
    want_contains 'universal host file absent'
}

# N5: the engine lives OUTSIDE the project root (a project that does not contain
# the running kit). The kit-directory ignore row must degrade to
# SKIP(engine outside project root); the phantom basename must never report OK.
n5() {
    local root engine sha base
    root="$TMP/n5-project"
    engine="$TMP/n5-engine"
    base="$(basename -- "$engine")"
    mkdir -p "$root/docs/tasks" "$root/.opencode" "$root/.github"
    printf 'profile: balanced\n' > "$root/PROMPTKIT.md"
    mkdir -p "$engine/scripts" "$engine/templates" "$engine/workflows"
    cp "$SRC_CHECKER" "$engine/scripts/check-doctor.sh"
    cp "$REPO_ROOT/templates/agent-directive-template.md" "$engine/templates/"
    cp "$REPO_ROOT/templates/agent-directive-lite-template.md" "$engine/templates/"
    cp "$REPO_ROOT/workflows/route.md" "$engine/workflows/"
    git -C "$engine" init -q
    git -C "$engine" config user.name Fixture
    git -C "$engine" config user.email fixture@example.invalid
    printf '# engine\n' > "$engine/ENGINE.md"
    git -C "$engine" add -A
    git -C "$engine" commit -qm 'engine base'
    git -C "$engine" branch -M main 2>/dev/null || true
    git -C "$engine" update-ref refs/remotes/origin/main HEAD
    git -C "$root" init -q
    sha="$(git -C "$engine" rev-parse --short HEAD)"
    write_hosts "$root" "$sha"
    write_state "$root" "$sha"
    write_task "$root" "TASK-2026-01-01-fixture" "completed"
    STATUS=0
    OUT="$(bash "$engine/scripts/check-doctor.sh" "$root" 2>&1)" || STATUS=$?
    want_status 0
    want_contains "ignore:$base"$'\tSKIP(engine outside project root)\t-\t-'
    want_not_contains "ignore:$base"$'\tOK'
    want_not_contains "ignore:$base"$'\tINCOMPLETE'
}

# N6: an engine strictly AHEAD of its own origin/main is not drift. A single
# is-ancestor probe cannot tell "ahead" from "diverged", so the doctor probes the
# reverse direction and reports the existing OK status instead of DIVERGED.
n6() {
    local root sha
    root="$(make_healthy n6 balanced)"
    printf 'engine +1\n' > "$root/.promptkit/extra.txt"
    git -C "$root/.promptkit" add extra.txt
    git -C "$root/.promptkit" commit -qm 'engine +1'
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    write_state "$root" "$sha"
    run_doctor "$root"
    want_status 0
    want_contains $'version\tOK'
    want_not_contains $'version\tDIVERGED'
    want_not_contains $'version\tSTALE'
}

# N7: an engine that has genuinely DIVERGED from its own origin/main still
# reports DIVERGED and exits 1 — the ahead probe must not mask real drift.
n7() {
    local root sha base tree other
    root="$(make_healthy n7 balanced)"
    base="$(git -C "$root/.promptkit" rev-parse HEAD)"
    printf 'engine +1\n' > "$root/.promptkit/extra.txt"
    git -C "$root/.promptkit" add extra.txt
    git -C "$root/.promptkit" commit -qm 'engine +1'
    tree="$(git -C "$root/.promptkit" rev-parse 'HEAD^{tree}')"
    other="$(printf 'diverged\n' | git -C "$root/.promptkit" commit-tree "$tree" -p "$base")"
    git -C "$root/.promptkit" update-ref refs/remotes/origin/main "$other"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    write_state "$root" "$sha"
    run_doctor "$root"
    want_status 1
    want_contains $'version\tDIVERGED'
    want_not_contains $'version\tOK'
}

# P1: a completed intake with a resolvable record path is OK.
p1() {
    local root
    root="$(make_healthy p1 balanced)"
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
    want_contains 'intake-record resolves to'
}

# P2: complete without intake-record is a non-fatal compatibility advisory (#641).
p2() {
    local root
    root="$(make_healthy p2 balanced)"
    set_intake_lines "$root" complete
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tSKIP(no intake-record line)'
}

# P3: a placeholder record path is an advisory, never a completed-intake OK.
p3() {
    local root
    root="$(make_healthy p3 balanced)"
    set_intake_lines "$root" complete '[docs/specs/YYYY-MM-DD-intake-<project>.md]'
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tSKIP(placeholder intake-record)'
}

# P4: a record path that does not exist is MISSING, exit 1.
p4() {
    local root
    root="$(make_healthy p4 balanced)"
    set_intake_lines "$root" complete 'docs/specs/missing.md'
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tMISSING'
    want_contains 'intake-record not found at docs/specs/missing.md'
}

# P5: parent-directory traversal is rejected as INCOMPLETE, exit 1.
p5() {
    local root
    root="$(make_healthy p5 balanced)"
    set_intake_lines "$root" complete '../../outside.md'
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tINCOMPLETE'
    want_contains 'not a project-relative path'
}

# P6: an absolute path is rejected as INCOMPLETE, exit 1.
p6() {
    local root
    root="$(make_healthy p6 balanced)"
    set_intake_lines "$root" complete '/etc/passwd'
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tINCOMPLETE'
}

# P7: every non-complete status stays compatible and is never treated as complete.
p7() {
    local root st
    root="$(make_healthy p7 balanced)"
    for st in unanswered partial legacy-partial invented-value; do
        set_intake_lines "$root" "$st"
        run_doctor "$root"
        want_status 0
        want_contains $'provenance\tSKIP('
        want_not_contains $'provenance\tOK'
    done
    set_intake_lines "$root" ''
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tSKIP(no intake-status line)'
}

# P8: a Windows-separator record path resolves on both twins.
p8() {
    local root
    root="$(make_healthy p8 balanced)"
    mkdir -p "$root/docs/specs"
    printf '# Intake Record\n' > "$root/$INTAKE_RECORD_REL"
    set_intake_lines "$root" complete 'docs\specs\2026-01-01-intake-fixture.md'
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P9: trailing spaces on intake-status are trimmed, not reclassified.
p9() {
    local root
    root="$(make_healthy p9 balanced)"
    set_intake_lines "$root" "complete   " "$INTAKE_RECORD_REL"
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P10: trailing spaces on intake-record are trimmed.
p10() {
    local root
    root="$(make_healthy p10 balanced)"
    set_intake_lines "$root" complete 'docs/specs/2026-01-01-intake-fixture.md   '
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P11: trailing tabs on intake-record are trimmed.
p11() {
    local root
    root="$(make_healthy p11 balanced)"
    set_intake_lines "$root" complete "docs/specs/2026-01-01-intake-fixture.md"$'\t\t'
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P12: a parent-directory symlink that escapes the root is rejected.
p12() {
    local root outside
    root="$(make_healthy p12 balanced)"
    outside="$TMP/p12-outside"
    mkdir -p "$outside"
    printf '# outside record\n' > "$outside/rec.md"
    ln -s "$outside" "$root/linked"
    set_intake_lines "$root" complete 'linked/rec.md'
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tINCOMPLETE'
    want_contains 'outside the project root'
}

# P13: a final-file symlink that escapes the root is rejected.
p13() {
    local root outside
    root="$(make_healthy p13 balanced)"
    outside="$TMP/p13-outside"
    mkdir -p "$outside"
    printf '# outside record\n' > "$outside/rec.md"
    ln -s "$outside/rec.md" "$root/docs/specs/outlink.md"
    set_intake_lines "$root" complete 'docs/specs/outlink.md'
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tINCOMPLETE'
    want_contains 'outside the project root'
}

# P14: an in-root final-file symlink resolves and stays OK.
p14() {
    local root
    root="$(make_healthy p14 balanced)"
    ln -s "$root/$INTAKE_RECORD_REL" "$root/docs/specs/inlink.md"
    set_intake_lines "$root" complete 'docs/specs/inlink.md'
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P15: an in-root parent-directory symlink stays OK.
p15() {
    local root
    root="$(make_healthy p15 balanced)"
    mkdir -p "$root/docs/alias-target"
    printf '# intake\n' > "$root/docs/alias-target/rec.md"
    ln -s "$root/docs/alias-target" "$root/docs/alias-parent"
    set_intake_lines "$root" complete 'docs/alias-parent/rec.md'
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P16: a dangling link to a missing in-root target is MISSING, exit 1.
p16() {
    local root
    root="$(make_healthy p16 balanced)"
    ln -s "$root/docs/specs/ghost.md" "$root/docs/specs/dangling-in.md"
    set_intake_lines "$root" complete 'docs/specs/dangling-in.md'
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tMISSING'
}

# P17: a link whose target directory does not exist fails closed, exit 1.
p17() {
    local root
    root="$(make_healthy p17 balanced)"
    ln -s "$root/no-such-dir/ghost.md" "$root/docs/specs/dangling-noparent.md"
    set_intake_lines "$root" complete 'docs/specs/dangling-noparent.md'
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tINCOMPLETE'
    want_contains 'could not be resolved'
}

# P18: the scaffold's own placeholder intake-status is an advisory skip.
p18() {
    local root
    root="$(make_healthy p18 balanced)"
    set_intake_lines "$root" '[unanswered | partial | legacy-partial | complete]' "$INTAKE_RECORD_REL"
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tSKIP(placeholder intake-status)'
    want_not_contains $'provenance\tOK'
}

# P19: an unreadable PROMPTKIT.md is the exit-2 prerequisite, never a partial report.
p19() {
    local root mode
    root="$(make_healthy p19 balanced)"
    mode="$(stat -c %a "$root/PROMPTKIT.md")"
    chmod 000 "$root/PROMPTKIT.md"
    if [[ -r "$root/PROMPTKIT.md" ]]; then
        chmod "$mode" "$root/PROMPTKIT.md"
        skip 'P19 unreadable PROMPTKIT.md (cannot deny read on this platform/user)'
        return 0
    fi
    run_doctor "$root"
    chmod "$mode" "$root/PROMPTKIT.md"
    want_status 2
    want_contains $'prereq\tINCOMPLETE'
    want_not_contains $'provenance\tOK'
}

# P20: an inaccessible record directory fails closed, never healthy.
p20() {
    local root mode
    root="$(make_healthy p20 balanced)"
    mode="$(stat -c %a "$root/docs/specs")"
    chmod 000 "$root/docs/specs"
    if [[ -r "$root/docs/specs" ]]; then
        chmod "$mode" "$root/docs/specs"
        skip 'P20 inaccessible docs/specs (cannot deny read on this platform/user)'
        return 0
    fi
    run_doctor "$root"
    chmod "$mode" "$root/docs/specs"
    want_status 1
    want_contains $'provenance\tMISSING'
    want_not_contains $'provenance\tOK'
}

# P21: a component beyond the platform name limit cannot exist -> MISSING.
p21() {
    local root long
    root="$(make_healthy p21 balanced)"
    long="$(printf 'a%.0s' $(seq 1 260))"
    set_intake_lines "$root" complete "$long"
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tMISSING'
}

# P22: canonical single-backtick wrapping is unwrapped, matching the PS twin.
p22() {
    local root
    root="$(make_healthy p22 balanced)"
    set_intake_lines "$root" complete "\`$INTAKE_RECORD_REL\`"
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P23: non-canonical double-backtick wrapping resolves to nothing -> MISSING.
p23() {
    local root
    root="$(make_healthy p23 balanced)"
    set_intake_lines "$root" complete "\`\`$INTAKE_RECORD_REL\`\`"
    run_doctor "$root"
    want_status 1
    want_contains $'provenance\tMISSING'
    want_not_contains $'provenance\tOK'
}

# P24: a trailing separator is normalized instead of changing the classification.
p24() {
    local root
    root="$(make_healthy p24 balanced)"
    set_intake_lines "$root" complete "$INTAKE_RECORD_REL/"
    run_doctor "$root"
    want_status 0
    want_contains $'provenance\tOK'
}

# P25: an existing but unreadable record is not path-healthy.
p25() {
    local root mode
    root="$(make_healthy p25 balanced)"
    mode="$(stat -c %a "$root/$INTAKE_RECORD_REL")"
    chmod 000 "$root/$INTAKE_RECORD_REL"
    if [[ -r "$root/$INTAKE_RECORD_REL" ]]; then
        chmod "$mode" "$root/$INTAKE_RECORD_REL"
        skip 'P25 unreadable record file (cannot deny read on this platform/user)'
        return 0
    fi
    run_doctor "$root"
    chmod "$mode" "$root/$INTAKE_RECORD_REL"
    want_status 1
    want_contains $'provenance\tMISSING'
    want_contains 'is not readable at'
    want_not_contains $'provenance\tOK'
}

# S11: a directory-form cline install (.clinerules/promptkit.md, the shape
# init.sh ensure_target writes) is OK, not INCOMPLETE host file unreadable.
s11() {
    local root sha
    root="$(make_healthy s11 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    rm -f "$root/.clinerules"
    mkdir -p "$root/.clinerules"
    {
        printf '<!-- PROMPTKIT_START -->\n'
        printf '## PromptKit OS\n'
        printf 'Engine: v1.2.3 (%s) - stamped at install time\n' "$sha"
        printf '<!-- PROMPTKIT_END -->\n'
    } > "$root/.clinerules/promptkit.md"
    run_doctor "$root"
    want_status 0
    want_contains $'host:.clinerules/promptkit.md\tOK'
    want_not_contains 'host file unreadable'
}

# S12: a cursor mdc-only install (.cursor/rules/promptkit.mdc, no .cursorrules)
# is OK, not SKIP(not installed).
s12() {
    local root sha
    root="$(make_healthy s12 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    rm -f "$root/.cursorrules"
    mkdir -p "$root/.cursor/rules"
    {
        printf '<!-- PROMPTKIT_START -->\n'
        printf '## PromptKit OS\n'
        printf 'Engine: v1.2.3 (%s) - stamped at install time\n' "$sha"
        printf '<!-- PROMPTKIT_END -->\n'
    } > "$root/.cursor/rules/promptkit.mdc"
    run_doctor "$root"
    want_status 0
    want_contains $'host:.cursor/rules/promptkit.mdc\tOK'
}

# S13: the shipped state-tracker template writes the 3A Task ID with trailing
# prose after the backticked value; the doctor must treat the whole value as a
# placeholder and emit the clean SKIP, never deriving a Task Record path from
# template prose.
s13() {
    local root sha
    root="$(make_kit s13 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-<task-slug>\` (preserve \`TASK-YYYY-MM-DD-<slug>\` for legacy/\`none\`-profile records)
- **Task Record**: \`docs/tasks/<task-id>.md\`
- **Execution State**: \`[planned]\`
EOF
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tSKIP(no task record)'
    want_contains 'coverage=0/10'
    want_not_contains 'preserve'
    want_not_contains 'TASK-<task-slug>'
    want_not_contains 'DIVERGED'
}

# S14: a canonical Task ID with a placeholder Task Record path still derives
# the canonical record path and reports it truthfully when the file is absent
# — the grammar wall must not over-broaden into rejecting real Task IDs.
s14() {
    local root sha
    root="$(make_kit s14 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-2026-11-10-example\`
- **Task Record**: \`docs/tasks/<task-id>.md\`
- **Execution State**: \`[planned]\`
EOF
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tSKIP(no task record)'
    want_contains 'canonical Task Record not found at docs/tasks/TASK-2026-11-10-example.md'
    want_contains 'coverage=0/10'
    want_not_contains 'DIVERGED'
}

# S15: concrete record prose may legitimately contain angle tokens (an HTML
# element such as <button>); placeholder detection stays scoped to the literal
# <task-id> token, so such values are still compared and a real divergence is
# reported instead of being silently skipped as a placeholder.
s15() {
    local root sha
    root="$(make_kit s15 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$sha" balanced
    cat > "$root/docs/STATE.md" <<EOF
# Project State
- **Engine Version**: v1.2.3 @ $sha

## 3A. Execution-Control Projection (Optional)
- **Task ID**: \`TASK-2026-01-01-s15\`
- **Task Record**: \`docs/tasks/TASK-2026-01-01-s15.md\`
- **Execution State**: \`in_progress\`
- **Next Action**: \`Deploy the application\`
EOF
    cat > "$root/docs/tasks/TASK-2026-01-01-s15.md" <<'EOF'
# Task Record: s15
- **Task ID**: `TASK-2026-01-01-s15`
- **Execution State**: `in_progress`
- **Next Action**: `Fix rendering of <button> before deployment`
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'docs-drift\tDIVERGED(3/10: Next Action)'
}

# N8: a .promptkit gitlink without a .gitmodules mapping is MISSING, exit 1 (#667);
# with the mapping it is OK, exit 0 — including compact `path=.promptkit` syntax and
# CRLF line endings (a core.autocrlf=true checkout), which must parse identically.
n8() {
    local root
    root="$(make_healthy n8 balanced)"
    git -C "$root" init -q
    git -C "$root" update-index --add --cacheinfo 160000,0cfa09390e4f6f0ffe090a6ba193db912b9a3c6d,.promptkit
    run_doctor "$root"
    want_status 1
    want_contains $'submodule\tMISSING(.gitmodules)'
    printf '[submodule "promptkit"]\n\tpath = .promptkit\n\turl = https://github.com/lowqualityloey/promptkit-os.git\n' > "$root/.gitmodules"
    run_doctor "$root"
    want_status 0
    want_contains $'submodule\tOK'
    want_not_contains $'submodule\tMISSING'
    printf '[submodule "promptkit"]\n\tpath=.promptkit\n\turl = https://github.com/lowqualityloey/promptkit-os.git\n' > "$root/.gitmodules"
    run_doctor "$root"
    want_status 0
    want_contains $'submodule\tOK'
    printf '[submodule "promptkit"]\r\n\tpath=.promptkit\r\n\turl = https://github.com/lowqualityloey/promptkit-os.git\r\n' > "$root/.gitmodules"
    run_doctor "$root"
    want_status 0
    want_contains $'submodule\tOK'
    want_not_contains $'submodule\tMISSING'
}

# S16: docs/STATE.md over the size guard -> STALE(bloat), exit 1.
s16() {
    local root i
    root="$(make_healthy s16 balanced)"
    printf 'state-guard: lines=10 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    i=1
    while [[ "$i" -le 15 ]]; do
        printf -- '- filler row %s\n' "$i" >> "$root/docs/STATE.md"
        i=$((i + 1))
    done
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains 'Section 1 compaction'
}

# S17: docs/STATE.md trailing HEAD past the commits guard -> STALE(+n), exit 1.
s17() {
    local root i
    root="$(make_healthy s17 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=2\n' >> "$root/PROMPTKIT.md"
    git -C "$root" config user.name Fixture
    git -C "$root" config user.email fixture@example.invalid
    git -C "$root" add PROMPTKIT.md docs
    git -C "$root" commit -qm 'state baseline'
    i=1
    while [[ "$i" -le 3 ]]; do
        printf 'note %s\n' "$i" >> "$root/notes.txt"
        git -C "$root" add notes.txt
        git -C "$root" commit -qm "note $i"
        i=$((i + 1))
    done
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(+3)'
}

# S18: a fresh committed STATE.md inside the guard -> state-freshness OK, exit 0.
s18() {
    local root
    root="$(make_healthy s18 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    git -C "$root" config user.name Fixture
    git -C "$root" config user.email fixture@example.invalid
    git -C "$root" add PROMPTKIT.md docs
    git -C "$root" commit -qm 'healthy baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tOK'
}

# S19: state-guard: off disables the row -> SKIP(guard off), exit 0.
s19() {
    local root
    root="$(make_healthy s19 balanced)"
    printf 'state-guard: off\n' >> "$root/PROMPTKIT.md"
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tSKIP(guard off)'
}

# --- Issue #902: advisory WARN(near guard) band --------------------------
pad_state_to_lines() {
    local file="$1" target="$2" cur
    cur="$(awk 'END { print NR }' "$file")"
    while [[ "$cur" -lt "$target" ]]; do
        printf -- '- filler row\n' >> "$file"
        cur=$((cur + 1))
    done
}

# Pad with one long filler line so (bytes + 2) / 4 equals the target tokens
# exactly, while keeping the line count far below 90% of the 500-line guard.
pad_state_to_tokens() {
    local file="$1" target_tokens="$2" target_bytes current pad
    target_bytes=$((target_tokens * 4 - 2))
    current="$(wc -c < "$file" | tr -d '[:space:]')"
    if [[ ! "$current" =~ ^[0-9]+$ ]] || (( current >= target_bytes )); then
        scenario_check 0 "cannot pad $file from $current bytes to $target_bytes bytes"
        return 0
    fi
    pad=$((target_bytes - current - 1))
    if (( pad > 0 )); then
        head -c "$pad" /dev/zero | tr '\0' 'x' >> "$file"
    fi
    printf '\n' >> "$file"
}

commit_fixture() {
    local root="$1" msg="$2"
    git -C "$root" config user.name Fixture
    git -C "$root" config user.email fixture@example.invalid
    git -C "$root" add PROMPTKIT.md docs >/dev/null 2>&1
    git -C "$root" commit -qm "$msg"
}

json_freshness_status() {
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
print(next(c["status"] for c in d["checks"] if c["scope"] == "state-freshness"))' 2>/dev/null || true
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -r '.checks[] | select(.scope == "state-freshness") | .status' 2>/dev/null || true
    fi
}

# W1 (#902): 5,399/6,000 tokens (89%) stays below the WARN band -> OK.
w1() {
    local root
    root="$(make_healthy w1 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 5399
    commit_fixture "$root" 'w1 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tOK'
    want_not_contains 'WARN(near guard)'
}

# W2 (#902): 5,400/6,000 tokens (90%) enters WARN with exact triplets.
w2() {
    local root
    root="$(make_healthy w2 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 5400
    commit_fixture "$root" 'w2 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    want_contains 'tokens=5400 guard=6000 headroom=600'
    want_contains 'pk:checkpoint'
    want_contains 'advisory; only STALE on this row blocks release closeout'
}

# W3 (#902): 5,940/6,000 tokens (99%) -> WARN, exit 0.
w3() {
    local root
    root="$(make_healthy w3 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 5940
    commit_fixture "$root" 'w3 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    want_contains 'tokens=5940 guard=6000 headroom=60'
}

# W4 (#902): exactly 6,000/6,000 tokens (100%) is WARN, never STALE, and
# --json carries the exact status string.
w4() {
    local root status_json
    root="$(make_healthy w4 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 6000
    commit_fixture "$root" 'w4 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    want_contains 'tokens=6000 guard=6000 headroom=0'
    want_not_contains 'STALE(bloat'
    run_doctor "$root" --json
    want_status 0
    status_json="$(json_freshness_status)"
    if [[ -n "$status_json" ]]; then
        scenario_check "$([[ "$status_json" == 'WARN(near guard)' ]] && printf 1 || printf 0)" "--json status was $status_json, expected WARN(near guard)"
    else
        want_contains 'WARN(near guard)'
    fi
}

# W5 (#902): 6,001/6,000 tokens preserves the blocking STALE verdict.
w5() {
    local root
    root="$(make_healthy w5 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 6001
    commit_fixture "$root" 'w5 baseline'
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains 'tokens 6001 > 6000'
    want_not_contains 'WARN(near guard)'
}

# W6 (#902): 449/500 lines (89%) stays below the WARN band -> OK.
w6() {
    local root
    root="$(make_healthy w6 balanced)"
    pad_state_to_lines "$root/docs/STATE.md" 449
    commit_fixture "$root" 'w6 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tOK'
    want_not_contains 'WARN(near guard)'
}

# W7 (#902): 450/500 lines (90%) -> WARN with exact line triplets.
w7() {
    local root
    root="$(make_healthy w7 balanced)"
    pad_state_to_lines "$root/docs/STATE.md" 450
    commit_fixture "$root" 'w7 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    want_contains 'lines=450 guard=500 headroom=50'
}

# W8 (#902): exactly 500/500 lines is WARN, never STALE.
w8() {
    local root
    root="$(make_healthy w8 balanced)"
    pad_state_to_lines "$root/docs/STATE.md" 500
    commit_fixture "$root" 'w8 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    want_contains 'lines=500 guard=500 headroom=0'
    want_not_contains 'STALE(bloat'
}

# W9 (#902): 501/500 lines preserves the blocking STALE verdict.
w9() {
    local root
    root="$(make_healthy w9 balanced)"
    pad_state_to_lines "$root/docs/STATE.md" 501
    commit_fixture "$root" 'w9 baseline'
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains 'lines 501 > 500'
    want_not_contains 'WARN(near guard)'
}

# W10 (#902): 90%-100% with no commit history still WARNs and says so.
w10() {
    local root
    root="$(make_healthy w10 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 5400
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    want_contains 'commit staleness unverified (git history unavailable)'
}

# W11 (#902): below 90% with no history keeps the existing SKIP.
w11() {
    local root
    root="$(make_healthy w11 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 5399
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tSKIP(staleness unverified)'
    want_not_contains 'WARN(near guard)'
}

# W12 (#902): commit staleness outranks the near-band WARN -> STALE(+n).
w12() {
    local root i
    root="$(make_healthy w12 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=2\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 5400
    commit_fixture "$root" 'w12 baseline'
    i=1
    while [[ "$i" -le 3 ]]; do
        printf 'note %s\n' "$i" >> "$root/notes.txt"
        git -C "$root" add notes.txt
        git -C "$root" commit -qm "note $i"
        i=$((i + 1))
    done
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(+3)'
    want_not_contains 'WARN(near guard)'
}

# W13 (#902): over-100% plus commit staleness keeps the bloat+count verdict.
w13() {
    local root i
    root="$(make_healthy w13 balanced)"
    printf 'state-guard: lines=100 tokens=100000 commits=2\n' >> "$root/PROMPTKIT.md"
    pad_state_to_lines "$root/docs/STATE.md" 101
    commit_fixture "$root" 'w13 baseline'
    i=1
    while [[ "$i" -le 3 ]]; do
        printf 'note %s\n' "$i" >> "$root/notes.txt"
        git -C "$root" add notes.txt
        git -C "$root" commit -qm "note $i"
        i=$((i + 1))
    done
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible+3)'
    want_not_contains 'WARN(near guard)'
}

# W14 (#902): WARN is advisory in normal, --strict, and --release (a healthy
# release fixture), passes through --json, and never modifies STATE.md.
w14() {
    local root mock before after status_json
    root="$(make_release_kit w14)"
    mock="$TMP/w14-mock-gh"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_lines "$root/docs/STATE.md" 450
    before="$(sha256sum "$root/docs/STATE.md" | awk '{print $1}')"

    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    after="$(sha256sum "$root/docs/STATE.md" | awk '{print $1}')"
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'normal run modified docs/STATE.md'

    run_doctor "$root" --strict
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)'
    after="$(sha256sum "$root/docs/STATE.md" | awk '{print $1}')"
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" '--strict run modified docs/STATE.md'

    PK_DOCTOR_GH_CMD="$mock" run_doctor_env "$root" --release
    want_status 0
    want_contains $'release-consistency\tMATCH\t'
    want_contains $'state-freshness\tWARN(near guard)'
    after="$(sha256sum "$root/docs/STATE.md" | awk '{print $1}')"
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" '--release run modified docs/STATE.md'

    run_doctor "$root" --json
    want_status 0
    status_json="$(json_freshness_status)"
    if [[ -n "$status_json" ]]; then
        scenario_check "$([[ "$status_json" == 'WARN(near guard)' ]] && printf 1 || printf 0)" "--json status was $status_json, expected WARN(near guard)"
    else
        want_contains 'WARN(near guard)'
    fi
    after="$(sha256sum "$root/docs/STATE.md" | awk '{print $1}')"
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" '--json run modified docs/STATE.md'
}

# W15 (#902): both disablement spellings suppress the warning.
w15() {
    local root
    root="$(make_healthy w15 balanced)"
    printf 'state-guard: off\n' >> "$root/PROMPTKIT.md"
    pad_state_to_lines "$root/docs/STATE.md" 450
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tSKIP(guard off)'
    want_not_contains 'WARN(near guard)'
    sed -i 's/^state-guard: off$/state-guard: disabled/' "$root/PROMPTKIT.md"
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tSKIP(guard off)'
    want_not_contains 'WARN(near guard)'
}

# W16 (#902): near one guard but over the other is STALE, never WARN.
w16() {
    local root
    root="$(make_healthy w16 balanced)"
    printf 'state-guard: lines=500 tokens=6000 commits=25\n' >> "$root/PROMPTKIT.md"
    pad_state_to_tokens "$root/docs/STATE.md" 6001
    pad_state_to_lines "$root/docs/STATE.md" 450
    commit_fixture "$root" 'w16 baseline'
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '> 6000'
    want_not_contains 'WARN(near guard)'
}

# N9 (#832): a populated 3A projection, a real Task Record, and zero comparable
# labels must fail closed with INCOMPLETE instead of SKIP(no comparable field).
n9() {
    local root
    root="$(make_healthy n9 balanced)"
    cat > "$root/docs/tasks/TASK-2026-01-01-fixture.md" <<'EOF'
# Task Record: header-mismatch fixture

- **Status**: `in_progress`
- **Owner / Approver**: `Implementor`
- **Level**: `2`
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'docs-drift\tINCOMPLETE(no comparable labels)'
    want_contains 'Mapped `pk:tasks` Status'
    want_contains 'Ceremony Level'
    want_contains 'Current Actor'
    want_not_contains $'docs-drift\tSKIP(no comparable field)'
}

# N10 (#832): a genuinely absent 3A section still degrades to SKIP.
n10() {
    local root
    root="$(make_healthy n10 balanced)"
    sed -i '/^## 3A\./,$d' "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 0
    want_contains $'docs-drift\tSKIP(no execution-control projection)'
    want_contains 'coverage=0/10'
    want_not_contains 'INCOMPLETE(no comparable labels)'
}

# Tracked-project fixture for the branch-freshness rows (#834): one commit on
# the current branch, a local origin/main ref, and the upstream configured by
# ref only. No remote is contacted and no fetch happens.
make_tracked() {
    local name="$1" root br
    root="$(make_healthy "$name" balanced)"
    git -C "$root" config user.name Fixture
    git -C "$root" config user.email fixture@example.invalid
    printf '.promptkit/\n' > "$root/.gitignore"
    git -C "$root" add -A >/dev/null 2>&1
    git -C "$root" commit -qm 'tracked baseline'
    br="$(git -C "$root" symbolic-ref --short HEAD)"
    git -C "$root" remote add origin https://example.invalid/promptkit.git
    git -C "$root" update-ref refs/remotes/origin/main HEAD
    git -C "$root" config "branch.$br.remote" origin
    git -C "$root" config "branch.$br.merge" refs/heads/main
    printf '%s' "$root"
}

# Build a commit that exists only on the upstream side: same tree, parent is the
# current HEAD, written straight into refs/remotes/origin/main.
upstream_ahead_commit() {
    local root="$1" base tree
    base="$(git -C "$root" rev-parse HEAD)"
    tree="$(git -C "$root" rev-parse "$base^{tree}")"
    printf 'upstream\n' | git -C "$root" commit-tree "$tree" -p "$base"
}

# N11 (#834): branch level with its upstream -> OK.
n11() {
    local root
    root="$(make_tracked n11)"
    run_doctor "$root"
    want_status 0
    want_contains $'branch-freshness\tOK'
    want_contains 'level with origin/main'
}

# N12 (#834): strictly ahead -> OK (nothing to reconcile).
n12() {
    local root
    root="$(make_tracked n12)"
    printf 'local\n' > "$root/local.txt"
    git -C "$root" add local.txt
    git -C "$root" commit -qm 'local only'
    run_doctor "$root"
    want_status 0
    want_contains $'branch-freshness\tOK'
    want_contains 'ahead of origin/main'
}

# N13 (#834): strictly behind -> STALE(+1), exit 1.
n13() {
    local root extra
    root="$(make_tracked n13)"
    extra="$(upstream_ahead_commit "$root")"
    git -C "$root" update-ref refs/remotes/origin/main "$extra"
    run_doctor "$root"
    want_status 1
    want_contains $'branch-freshness\tSTALE(+1)'
    want_contains 'behind origin/main'
}

# N14 (#834): diverged (ahead and behind) -> STALE(+n) naming the divergence.
n14() {
    local root extra
    root="$(make_tracked n14)"
    printf 'local\n' > "$root/local.txt"
    git -C "$root" add local.txt
    git -C "$root" commit -qm 'local only'
    extra="$(git -C "$root" rev-parse HEAD~1 | while read -r base; do tree="$(git -C "$root" rev-parse "$base^{tree}")"; printf 'upstream\n' | git -C "$root" commit-tree "$tree" -p "$base"; done)"
    git -C "$root" update-ref refs/remotes/origin/main "$extra"
    run_doctor "$root"
    want_status 1
    want_contains $'branch-freshness\tSTALE(+1)'
    want_contains 'diverged'
}

# N15 (#834): detached HEAD -> SKIP(detached).
n15() {
    local root
    root="$(make_tracked n15)"
    git -C "$root" checkout -q --detach HEAD
    run_doctor "$root"
    want_status 0
    want_contains $'branch-freshness\tSKIP(detached)'
}

# N16 (#834): a branch with no configured upstream -> SKIP(no-upstream).
n16() {
    local root
    root="$(make_healthy n16 balanced)"
    git -C "$root" config user.name Fixture
    git -C "$root" config user.email fixture@example.invalid
    printf '.promptkit/\n' > "$root/.gitignore"
    git -C "$root" add -A >/dev/null 2>&1
    git -C "$root" commit -qm 'no upstream'
    run_doctor "$root"
    want_status 0
    want_contains $'branch-freshness\tSKIP(no-upstream)'
}

# N17 (#835): an oversized Section 8 with rows beyond the retention window is
# archivable bloat -> STALE(bloat: eligible).
n17() {
    local root i
    root="$(make_healthy n17 balanced)"
    printf 'state-guard: lines=10 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    {
        printf '\n## 8. Session Continuity Log\n'
        printf '| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n'
        printf '| --- | --- | --- | --- |\n'
        i=1
        while [[ "$i" -le 12 ]]; do
            printf '| 2026-01-%02d | Fixture | filler | filler |\n' "$i"
            i=$((i + 1))
        done
    } >> "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 1 contiguous block(s)'
    want_contains 'docs/STATE-ARCHIVE.md'
}

# K1-K10 (#926): Canonical state-retention boundaries, active-session protection,
# Gregorian date parity, contiguous archival blocks, and #835 guard-restoration limits.
make_overguard_926() {
    local name="$1"
    local root
    root="$(make_healthy "$name" balanced)"
    printf 'state-guard: lines=10 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    printf '%s' "$root"
}

k1() {
    local root
    root="$(make_overguard_926 k1)"
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- filler line 1
- filler line 2
- filler line 3
- filler line 4
- filler line 5
- filler line 6
## 2. Milestone & Task Progress
- [x] TASK-1 done
- [ ] TASK-2 open
- [/] TASK-3 in progress
- [!] TASK-4 blocked
- [X] TASK-5 done uppercase
<!-- - [x] TASK-6 commented -->
```markdown
- [x] TASK-7 fenced
```
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 2 contiguous block(s)'
}

k2() {
    local root
    root="$(make_overguard_926 k2)"
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- filler 1
- filler 2
- filler 3
- filler 4
## 5. Known Blockers, Risks & Open Questions
- [ ] Open blocker not resolved yet
- **Blockers**: Auth timeout to be resolved in next sprint
- **Risks**: Partially resolved cache issue; unresolved migration
- Legacy prose: fixed and resolved 2026-01-01 without checkbox
<!-- - [x] Commented resolved blocker -->
```text
- [x] Fenced resolved blocker
```
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    cat >> "$root/docs/STATE.md" <<'EOF'
- [x] Blocker A resolved explicitly
- [ ] Blocker B still open
- [X] Blocker C resolved uppercase
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 2 contiguous block(s)'
}

k3() {
    local root i
    root="$(make_overguard_926 k3)"
    {
        printf '# Project State\n## 1. Executive Summary\n- filler 1\n- filler 2\n'
        printf '## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        for i in 1 2 3 4 5 6 7 8 9; do
            printf '| 2026-01-%02d | Fixture | s%d | work |\n' "$i" "$i"
        done
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    # Add 10th valid date + undated/invalid calendar dates + internal whitespace -> still 0 eligible
    cat >> "$root/docs/STATE.md" <<'EOF'
| 2024-02-29 | Fixture | leap-valid | work |
| not tracked | Fixture | placeholder | work |
| 2026-02-30 | Fixture | bad-feb30 | work |
| 2026-02-29 | Fixture | bad-nonleap | work |
| 1900-02-29 | Fixture | bad-century | work |
| 2026-04-31 | Fixture | bad-apr31 | work |
| 2026-00-01 | Fixture | bad-month0 | work |
| 0000-01-01 | Fixture | bad-year0 | work |
| 2026- 12-14 | Fixture | bad-internal-ws | work |
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    # Add 11th valid date (2000-02-29 century leap year) -> 1 eligible
    printf '| 2000-02-29 | Fixture | valid-century-leap | work |\n' >> "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'
}

k4() {
    local root i
    root="$(make_overguard_926 k4)"
    # 12 same-date rows -> 2 eligible (rows 1 and 2) in 1 contiguous block
    {
        printf '# Project State\n## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        for i in $(seq 1 12); do
            printf '| 2026-06-01 | Fixture | row-%d | work |\n' "$i"
        done
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 1 contiguous block(s)'

    # [ACTIVE] on row 1 (earliest physical line, rank 12) -> protects row 1, leaves 1 eligible
    {
        printf '# Project State\n## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        printf '| 2026-06-01 | Fixture | [ACTIVE] row-1 | work |\n'
        for i in $(seq 2 12); do
            printf '| 2026-06-01 | Fixture | row-%d | work |\n' "$i"
        done
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'

    # [ACTIVE] on row 12 (latest physical line, rank 1 inside top 10) -> still 2 eligible (proves tie-breaker + no duplicate allowance)
    {
        printf '# Project State\n## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        for i in $(seq 1 11); do
            printf '| 2026-06-01 | Fixture | row-%d | work |\n' "$i"
        done
        printf '| 2026-06-01 | Fixture | [ACTIVE] row-12 | work |\n'
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 1 contiguous block(s)'
}

k5() {
    local root
    root="$(make_overguard_926 k5)"
    # Unsorted dates with the 2 oldest rows physically separated -> 2 entries in 2 contiguous blocks
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 8. Session Continuity Log
| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |
| --- | --- | --- | --- |
| 2026-12-05 | Fixture | r1 | work |
| 2025-01-01 | Fixture | old-1 | work |
| 2026-12-14 | Fixture | r2 | work |
| 2025-01-02 | Fixture | old-2 | work |
| 2026-12-01 | Fixture | r3 | work |
| 2026-12-08 | Fixture | r4 | work |
| 2026-12-02 | Fixture | r5 | work |
| 2026-12-09 | Fixture | r6 | work |
| 2026-12-03 | Fixture | r7 | work |
| 2026-12-10 | Fixture | r8 | work |
| 2026-12-04 | Fixture | r9 | work |
| 2026-12-11 | Fixture | r10 | work |
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 2 contiguous block(s)'
}

k6() {
    local root i
    root="$(make_overguard_926 k6)"
    # Multiple stale [ACTIVE]/[active] rows outside top 10 -> all protected (0 eligible)
    {
        printf '# Project State\n## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        printf '| 2024-01-01 | Fixture | [ACTIVE] stale-1 | work |\n'
        printf '| 2024-01-02 | Fixture | [active] stale-2 | work |\n'
        for i in $(seq 1 10); do
            printf '| 2026-12-%02d | Fixture | recent-%d | work |\n' "$i" "$i"
        done
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    # Remove [ACTIVE] on row 1 (session close) -> 1 eligible
    sed 's/\[ACTIVE\] //' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'

    # Replace [active] with loose prose "active" -> 2 eligible in 1 contiguous block
    sed 's/\[active\]/refactored active dir/' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 1 contiguous block(s)'
}

k7() {
    local root
    root="$(make_overguard_926 k7)"
    # Exact 30-day boundary (2026-03-31 vs 2026-03-01 = 30d retained; 2026-02-28 = 31d eligible) + malformed/glued suffix parity
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- filler 1
- filler 2
- filler 3
- filler 4
## 9. Session Spend Ledger
| Session | Turns | Measured in/out | Estimated context payload | Note |
| --- | --- | --- | --- | --- |
| 2026-03-01 (exactly-30d) | 5 | host telemetry unavailable | not measured | ok |
| 2026-03-31 (newest) | 5 | host telemetry unavailable | not measured | ok |
| 2026-99-99 (bad-month) | 5 | host telemetry unavailable | not measured | ok |
| 2026-02-30 (bad-day) | 5 | host telemetry unavailable | not measured | ok |
| 2026-12-14foo | 5 | host telemetry unavailable | not measured | ok |
| 2026- 12-14 (bad-ws) | 5 | host telemetry unavailable | not measured | ok |
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    printf '| 2026-02-28 (31d-old) | 5 | host telemetry unavailable | not measured | ok |\n' >> "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'

    # Leap-year exact 30d vs 31d
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- filler 1
- filler 2
- filler 3
- filler 4
- filler 5
- filler 6
## 9. Session Spend Ledger
| Session | Turns | Measured in/out | Estimated context payload | Note |
| --- | --- | --- | --- | --- |
| 2024-02-29 | 5 | host telemetry unavailable | not measured | ok |
| 2024-03-30 (leap-anchor) | 5 | host telemetry unavailable | not measured | ok |
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    printf '| 2024-02-28 (leap-31d) | 5 | host telemetry unavailable | not measured | ok |\n' >> "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'

    # Minimum supported year 0001-01-01 (no arithmetic underflow)
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- filler 1
- filler 2
- filler 3
- filler 4
- filler 5
- filler 6
## 9. Session Spend Ledger
| Session | Turns | Measured in/out | Estimated context payload | Note |
| --- | --- | --- | --- | --- |
| 0001-01-01 (min-date) | 5 | host telemetry unavailable | not measured | ok |
| 0001-01-15 (within-30d) | 5 | host telemetry unavailable | not measured | ok |
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    printf '| 0001-02-02 (32d-after-min) | 5 | host telemetry unavailable | not measured | ok |\n' >> "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'
}

k8() {
    local root
    root="$(make_overguard_926 k8)"
    # Section 9 anchor is independent of Section 8's much newer date
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- filler 1
- filler 2
- filler 3
- filler 4
## 8. Session Continuity Log
| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |
| --- | --- | --- | --- |
| 2026-12-14 | Fixture | latest-s8 | work |
## 9. Session Spend Ledger
| Session | Turns | Measured in/out | Estimated context payload | Note |
| --- | --- | --- | --- | --- |
| 2026-01-01 (s9-old) | 5 | host telemetry unavailable | not measured | ok |
| 2026-01-15 (s9-newest) | 5 | host telemetry unavailable | not measured | ok |
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'
}

k9() {
    local root i
    root="$(make_overguard_926 k9)"
    # Mixed eligible + ineligible across Sections 2, 5, 8, 9 -> 4 entries in 4 contiguous blocks
    {
        printf '# Project State\n## 2. Milestone & Task Progress\n- [x] Done task\n- [ ] Open task\n'
        printf '## 5. Known Blockers, Risks & Open Questions\n- [x] Resolved blocker\n- [ ] Not resolved blocker\n'
        printf '## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        for i in $(seq 1 11); do
            printf '| 2026-05-%02d | Fixture | s%d | work |\n' "$i" "$i"
        done
        printf '## 9. Session Spend Ledger\n| Session | Turns | Measured in/out | Estimated context payload | Note |\n| --- | --- | --- | --- | --- |\n'
        printf '| 2026-01-01 (old) | 5 | host telemetry unavailable | not measured | ok |\n'
        printf '| 2026-03-15 (new) | 5 | host telemetry unavailable | not measured | ok |\n'
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '4 archivable entry(ies) in 4 contiguous block(s)'
}

k10() {
    local root i
    root="$(make_overguard_926 k10)"
    # #835: archival eligibility insufficient to restore guard -> eligible before flush, irreducible after
    {
        printf '# Project State\n## 1. Executive Summary\n'
        for i in $(seq 1 15); do printf -- '- oversized narrative line %d\n' "$i"; done
        printf '## 2. Milestone & Task Progress\n- [x] Single archivable task\n'
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'
    want_contains 're-measure afterward'

    # Flush that single task; Section 1 still exceeds guard -> STALE(bloat: irreducible), never OK
    grep -v 'Single archivable task' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'
    want_not_contains $'state-freshness\tOK'
}

k11() {
    local root i
    root="$(make_overguard_926 k11)"
    # Structural completeness: incomplete 1-cell, 3-cell no-endpipe, and unescaped pipe inside inline comment do not consume S8 slots
    {
        printf '# Project State\n## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        for i in $(seq 1 10); do printf '| 2026-01-%02d | Ag | F | S |\n' "$i"; done
        printf '| 2026-12-14 |\n'
        printf '| 2026-12-15 | Ag | F\n'
        printf '| 2026-12-16 | Ag | Fix <!-- A | B --> | S |\n'
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    # Valid escaped pipes (\|) and literal backslash before pipe (\\|) remain valid 4-cell rows; discriminating [ACTIVE] proves row 1 is the eligible row
    {
        printf '# Project State\n## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        for i in $(seq 1 11); do printf '| 2026-01-%02d | Ag | A \\| B | C \\\\|\n' "$i"; done
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'

    sed '0,/| 2026-01-01 | Ag | A \\| B |/s/| 2026-01-01 | Ag | A \\| B |/| 2026-01-01 | Ag | [ACTIVE] A \\| B |/' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    # Section 9: incomplete 1-cell and 4-cell rows do not shift newest anchor; valid 5-cell escaped-pipe row does
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- filler 1
- filler 2
- filler 3
- filler 4
## 9. Session Spend Ledger
| Session | Turns | Measured in/out | Estimated context payload | Note |
| --- | --- | --- | --- | --- |
| 2026-01-01 (a) | 5 | host telemetry unavailable | not measured | ok |
| 2026-01-15 (b) | 5 | host telemetry unavailable | not measured | ok |
| 2026-12-14 |
| 2026-12-15 | 5 | x | y
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    printf '| 2026-03-01 (c) | 5 | in \\| out | not measured | ok |\n' >> "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 1 contiguous block(s)'
}

k12() {
    local root i
    root="$(make_overguard_926 k12)"
    # Non-manufacturing: split checkbox, split date, multiline comment open/close/multi-inline, heading in multiline comment -> 0 eligible
    {
        printf '# Project State\n## 1. Executive Summary\n- f1\n- f2\n'
        printf '<!--\n## 2. Milestone & Task Progress\n-->\n- [x] Outside section\n'
        printf '## 2. Milestone & Task Progress\n'
        printf -- '- [<!-- instructional -->x] Split task\n'
        printf -- '- [x] Opens multiline <!-- start\ncontinues -->\n'
        printf '<!-- open\nclose --> - [x] Trailing after close\n'
        printf -- '- [x] Multi <!-- a --> <!-- b --> <!-- unclosed\nclose2 -->\n'
        printf '## 5. Known Blockers, Risks & Open Questions\n'
        printf -- '- [<!-- instructional -->x] Split blocker\n'
        printf '## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        for i in $(seq 1 10); do printf '| 2026-01-%02d | Ag | F | S |\n' "$i"; done
        printf '| 2026-<!-- note -->12-14 | Ag | F | S |\n'
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains '0 archivable entry(ies) in 0 contiguous block(s)'

    # Discriminating [ACTIVE] comment tests: <!-- [ACTIVE] --> and [<!-- x -->ACTIVE] do not protect rank 11
    {
        printf '# Project State\n## 8. Session Continuity Log\n| Date | Engineer / Agent | Milestone / Focus | Key Changes & Artifacts |\n| --- | --- | --- | --- |\n'
        printf '| 2025-01-01 | Ag | <!-- [ACTIVE] --> old | S |\n'
        for i in $(seq 1 10); do printf '| 2026-01-%02d | Ag | F | S |\n' "$i"; done
    } > "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'

    sed 's/<!-- \[ACTIVE\] -->/[<!-- x -->ACTIVE]/' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '1 archivable entry(ies) in 1 contiguous block(s)'

    # Positive controls: comment delimiter inside fenced code block does not poison state; harmless trailing comment & post-multiline resume stay eligible
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 1. Executive Summary
- f1
- f2
- f3
- f4
## 2. Milestone & Task Progress
```text
<!-- unclosed comment inside fence
```
- [x] Task after fence <!-- harmless trailing note -->
<!-- multiline
closing cleanly -->
- [x] Task after multiline close
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains '2 archivable entry(ies) in 2 contiguous block(s)'
}

# N18 (#835): overage confined to Section 1 with no eligible Section 2/5/8/9
# blocks is irreducible -> STALE(bloat: irreducible) and the compaction path.
n18() {
    local root
    root="$(make_healthy n18 balanced)"
    printf 'state-guard: lines=10 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    awk '
        { print }
        /^- \*\*Engine Version\*\*/ {
            for (i = 1; i <= 15; i++) print "- narrative filler line " i
        }
    ' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains 'Section 1 compaction'
    want_not_contains 'STALE(bloat: eligible)'
}

# N19 (#835): after the bounded Section 1 compaction the row returns to OK.
n19() {
    local root
    root="$(make_healthy n19 balanced)"
    printf 'state-guard: lines=40 tokens=5000 commits=25\n' >> "$root/PROMPTKIT.md"
    printf '.promptkit/\n' > "$root/.gitignore"
    git -C "$root" config user.name Fixture
    git -C "$root" config user.email fixture@example.invalid
    git -C "$root" add -A >/dev/null 2>&1
    git -C "$root" commit -qm 'state baseline'
    cp "$root/docs/STATE.md" "$TMP/n19-state.md"
    awk '
        { print }
        /^- \*\*Engine Version\*\*/ {
            for (i = 1; i <= 40; i++) print "- narrative filler line " i
        }
    ' "$root/docs/STATE.md" > "$root/docs/STATE.md.tmp"
    mv "$root/docs/STATE.md.tmp" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    cp "$TMP/n19-state.md" "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tOK'
}

# H1: a dangling symlinked host file is INCOMPLETE and --fix writes nothing.
h1() {
    local root before after
    root="$(make_healthy h1 balanced)"
    rm -f "$root/AGENTS.md"
    ln -s "$TMP/h1-missing-target.md" "$root/AGENTS.md"
    before="$(snapshot_tree "$root")"
    run_doctor "$root" --fix
    after="$(snapshot_tree "$root")"
    want_status 1
    want_contains $'host:AGENTS.md\tINCOMPLETE'
    want_contains 'host path is or contains a symlink'
    want_not_contains 're-emitted by --fix'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'tree changed under --fix for a dangling symlinked host file'
}

# H2: a symlinked host file that escapes the root is INCOMPLETE; the external
# target stays byte-identical under --fix.
h2() {
    local root outside before after
    root="$(make_healthy h2 balanced)"
    outside="$TMP/h2-outside.md"
    printf '# outside host file\n' > "$outside"
    before="$(sha1sum < "$outside")"
    rm -f "$root/CLAUDE.md"
    ln -s "$outside" "$root/CLAUDE.md"
    run_doctor "$root" --fix
    after="$(sha1sum < "$outside")"
    want_status 1
    want_contains $'host:CLAUDE.md\tINCOMPLETE'
    want_contains 'host path is or contains a symlink'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'external target mutated through a symlinked host file'
}

# H3: even an in-root symlinked host file is INCOMPLETE (no write-through).
h3() {
    local root before after
    root="$(make_healthy h3 balanced)"
    mv "$root/CLAUDE.md" "$root/CLAUDE.real.md"
    ln -s "$root/CLAUDE.real.md" "$root/CLAUDE.md"
    before="$(sha1sum < "$root/CLAUDE.real.md")"
    run_doctor "$root" --fix
    after="$(sha1sum < "$root/CLAUDE.real.md")"
    want_status 1
    want_contains $'host:CLAUDE.md\tINCOMPLETE'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'in-root symlink target mutated under --fix'
}

# H4: a symlinked parent directory (.opencode) is INCOMPLETE, zero writes.
h4() {
    local root outside before after
    root="$(make_healthy h4 balanced)"
    outside="$TMP/h4-opencode"
    mkdir -p "$outside"
    mv "$root/.opencode/rules.md" "$outside/rules.md"
    rm -rf "$root/.opencode"
    ln -s "$outside" "$root/.opencode"
    before="$(sha1sum < "$outside/rules.md")"
    run_doctor "$root" --fix
    after="$(sha1sum < "$outside/rules.md")"
    want_status 1
    want_contains $'host:.opencode/rules.md\tINCOMPLETE'
    want_contains 'host path is or contains a symlink'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'external target mutated through a symlinked parent directory'
}

# N22: every installed host directive is audited, not just the first match.
# A stale secondary stamp is STALE; an unresolvable stamp is DIVERGED.
n22() {
    local root oldsha newsha
    root="$(make_healthy n22 balanced)"
    oldsha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    printf 'engine refresh\n' >> "$root/.promptkit/ENGINE.md"
    git -C "$root/.promptkit" add ENGINE.md
    git -C "$root/.promptkit" commit -qm 'engine refresh'
    newsha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$newsha" balanced
    write_host "$root" GEMINI.md "$newsha"
    write_host "$root" CLAUDE.md "$oldsha"
    write_host "$root" .cursorrules "deadbeef"
    write_state "$root" "$newsha"
    run_doctor "$root"
    want_status 1
    want_contains $'host:CLAUDE.md\tSTALE'
    want_contains $'host:.cursorrules\tDIVERGED'
    want_contains $'host:GEMINI.md\tOK'
}

# N23: an explicit split declaration makes a GEMINI-only install valid while
# AGENTS.md intentionally carries no managed block.
n23() {
    local root sha
    root="$(make_healthy n23 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_host "$root" GEMINI.md "$sha"
    printf '  gemini-directive: `GEMINI.md`\n' >> "$root/PROMPTKIT.md"
    printf '# Agent notes without a managed block\n' > "$root/AGENTS.md"
    run_doctor "$root"
    want_status 0
    want_contains $'host:AGENTS.md\tSKIP(intentional host split)'
    want_contains $'host:GEMINI.md\tOK'
}

# N24: a declared split does not excuse a stale GEMINI.md stamp.
n24() {
    local root oldsha newsha
    root="$(make_healthy n24 balanced)"
    oldsha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    printf 'engine refresh\n' >> "$root/.promptkit/ENGINE.md"
    git -C "$root/.promptkit" add ENGINE.md
    git -C "$root/.promptkit" commit -qm 'engine refresh'
    newsha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$newsha" balanced
    printf 'gemini-directive: GEMINI.md\n' >> "$root/PROMPTKIT.md"
    printf '# Agent notes without a managed block\n' > "$root/AGENTS.md"
    write_host "$root" GEMINI.md "$oldsha"
    write_state "$root" "$newsha"
    run_doctor "$root"
    want_status 1
    want_contains $'host:GEMINI.md\tSTALE'
    want_contains $'host:AGENTS.md\tSKIP(intentional host split)'
}

# N25: the documented 24,000-byte host cap is a second valid split signal.
# AGENTS.md is just under the cap, but its size plus the GEMINI block exceeds it.
n25() {
    local root sha
    root="$(make_healthy n25 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_host "$root" GEMINI.md "$sha"
    awk 'BEGIN { for (i = 0; i < 23990; i++) printf "x"; printf "\n" }' > "$root/AGENTS.md"
    run_doctor "$root"
    want_status 0
    want_contains $'host:AGENTS.md\tSKIP(intentional host split)'
    want_contains $'host:GEMINI.md\tOK'
}

# N26: a split declaration with both managed blocks is a duplicate install.
n26() {
    local root sha
    root="$(make_healthy n26 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_host "$root" GEMINI.md "$sha"
    printf 'gemini-directive: GEMINI.md\n' >> "$root/PROMPTKIT.md"
    run_doctor "$root"
    want_status 1
    want_contains $'host:AGENTS.md\tDIVERGED'
    want_contains $'host:GEMINI.md\tOK'
}

# N27: a managed block without an Engine stamp is INCOMPLETE.
n27() {
    local root
    root="$(make_healthy n27 balanced)"
    cat > "$root/CLAUDE.md" <<'EOF'
<!-- PROMPTKIT_START -->
## PromptKit OS
No Engine stamp here
<!-- PROMPTKIT_END -->
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'host:CLAUDE.md\tINCOMPLETE'
}

# N28: the #764 default is one block in AGENTS.md; an undeclared GEMINI.md
# duplicate is double injection and fails even without a split declaration.
n28() {
    local root sha
    root="$(make_healthy n28 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_host "$root" GEMINI.md "$sha"
    run_doctor "$root"
    want_status 1
    want_contains $'host:AGENTS.md\tDIVERGED'
    want_contains $'host:GEMINI.md\tOK'
}

# N29: an empty Engine SHA is not a match and must be INCOMPLETE.
n29() {
    local root
    root="$(make_healthy n29 balanced)"
    cat > "$root/CLAUDE.md" <<'EOF'
<!-- PROMPTKIT_START -->
## PromptKit OS
Engine: v1.2.3 () - stamped at install time
Lite - 6 workflows
<!-- PROMPTKIT_END -->
EOF
    run_doctor "$root"
    want_status 1
    want_contains $'host:CLAUDE.md\tINCOMPLETE'
}

# N30: a symlinked GEMINI.md never grants AGENTS.md an intentional-split SKIP.
n30() {
    local root sha
    root="$(make_healthy n30 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_host "$root" GEMINI.real.md "$sha"
    ln -s "$root/GEMINI.real.md" "$root/GEMINI.md"
    printf 'gemini-directive: GEMINI.md\n' >> "$root/PROMPTKIT.md"
    printf '# Agent notes without a managed block\n' > "$root/AGENTS.md"
    run_doctor "$root"
    want_status 1
    want_contains $'host:GEMINI.md\tINCOMPLETE'
    want_contains 'host path is or contains a symlink'
    want_not_contains $'host:AGENTS.md\tSKIP(intentional host split)'
}

# N31: --fix refuses to append a second block when an unqualified GEMINI.md
# block already exists, and leaves AGENTS.md byte-identical.
n31() {
    local root sha before after
    root="$(make_healthy n31 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_host "$root" GEMINI.md "$sha"
    printf '# Agent notes without a managed block\n' > "$root/AGENTS.md"
    before="$(sha1sum < "$root/AGENTS.md")"
    run_doctor "$root" --fix
    after="$(sha1sum < "$root/AGENTS.md")"
    want_status 1
    want_contains $'host:AGENTS.md\tDIVERGED'
    want_contains 'refusing to append a second block'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'AGENTS.md mutated under --fix'
}

# N32: an Engine line in host prose outside the managed block must not hijack
# the version row or the host stamp audit.
n32() {
    local root sha
    root="$(make_healthy n32 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    cat > "$root/AGENTS.md" <<EOF
Engine: v9.9.9 (deadbeef)
# Host prose before the managed block
<!-- PROMPTKIT_START -->
## PromptKit OS
Engine: v1.2.3 ($sha) - stamped at install time
<!-- PROMPTKIT_END -->
EOF
    run_doctor "$root"
    want_status 0
    want_contains $'host:AGENTS.md\tOK'
    want_contains $'version\tOK\tengine v1.2.3'
    want_not_contains 'v9.9.9'
}

# N33: both Cursor directive files matching the engine are audited as OK.
n33() {
    local root sha
    root="$(make_healthy n33 balanced)"
    sha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_host "$root" .cursor/rules/promptkit.mdc "$sha"
    run_doctor "$root"
    want_status 0
    want_contains $'host:.cursorrules\tOK'
    want_contains $'host:.cursor/rules/promptkit.mdc\tOK'
}

# N34: a stale modern Cursor file is STALE even when .cursorrules is current.
n34() {
    local root oldsha newsha
    root="$(make_healthy n34 balanced)"
    oldsha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    printf 'engine refresh\n' >> "$root/.promptkit/ENGINE.md"
    git -C "$root/.promptkit" add ENGINE.md
    git -C "$root/.promptkit" commit -qm 'engine refresh'
    newsha="$(git -C "$root/.promptkit" rev-parse --short HEAD)"
    write_hosts "$root" "$newsha"
    write_state "$root" "$newsha"
    write_host "$root" .cursor/rules/promptkit.mdc "$oldsha"
    run_doctor "$root"
    want_status 1
    want_contains $'host:.cursorrules\tOK'
    want_contains $'host:.cursor/rules/promptkit.mdc\tSTALE'
}

# N35: an unresolvable modern Cursor stamp is DIVERGED, not silently ignored.
n35() {
    local root
    root="$(make_healthy n35 balanced)"
    write_host "$root" .cursor/rules/promptkit.mdc "deadbeef"
    run_doctor "$root"
    want_status 1
    want_contains $'host:.cursorrules\tOK'
    want_contains $'host:.cursor/rules/promptkit.mdc\tDIVERGED'
}

# H5: --fix verifies engine usability before touching the host file.
h5() {
    local root before after
    root="$(make_healthy h5 balanced)"
    printf '# Agent notes without the managed block\n' > "$root/AGENTS.md"
    rm -f "$root/.promptkit/workflows/route.md"
    before="$(sha1sum < "$root/AGENTS.md")"
    run_doctor "$root" --fix
    after="$(sha1sum < "$root/AGENTS.md")"
    want_status 1
    want_contains 'repaired block would reference a missing engine path'
    want_not_contains 're-emitted by --fix'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" 'host file mutated even though the engine path was unusable'
}

# --- Issue #886: --release consistency verdict & --json fixtures ----------
write_mock_gh() {
    local path="$1" mode="$2" tag="${3:-v1.2.3}" commit="${4:-}" asset_name="${5:-app-1.2.3.tar.gz}" asset_size="${6:-0}" asset_sha="${7:-}"
    local tag_commit="${8:-$commit}" tag_mode="${9:-commit}" target_commitish="${10:-$commit}"
    local tag_obj_sha="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    cat > "$path" <<EOF
#!/usr/bin/env bash
mode="$mode"
tag_mode="$tag_mode"
endpoint="\${2:-}"
if [[ -n "\${GH_CALL_LOG:-}" ]]; then printf '%s\\n' "\$endpoint" >> "\$GH_CALL_LOG"; fi
if [[ -n "\${GH_CHILD_PID_FILE:-}" ]]; then sleep 30 & printf '%s\\n' "\$!" >> "\$GH_CHILD_PID_FILE"; fi
case "\$mode" in
  slow)
    sleep 5
    exit 0
    ;;
  malformed)
    printf '{"tag_name": broken\\n'
    exit 0
    ;;
  ok)
    case "\$endpoint" in
      */releases/latest)
        printf '{"tag_name":"%s","target_commitish":"%s","assets":[{"name":"%s","size":%s,"digest":"sha256:%s"}]}\n' \
          "$tag" "$target_commitish" "$asset_name" "$asset_size" "$asset_sha"
        exit 0
        ;;
      */git/ref/tags/*)
        case "\$tag_mode" in
          commit)
            printf '{"ref":"refs/tags/%s","object":{"type":"commit","sha":"%s"}}\n' "$tag" "$tag_commit"
            exit 0
            ;;
          annotated|ref_loop)
            printf '{"ref":"refs/tags/%s","object":{"type":"tag","sha":"%s"}}\n' "$tag" "$tag_obj_sha"
            exit 0
            ;;
          ref_tree)
            printf '{"ref":"refs/tags/%s","object":{"type":"tree","sha":"%s"}}\n' "$tag" "$tag_commit"
            exit 0
            ;;
          ref_notfound)
            printf 'gh: Not Found (HTTP 404)\n' >&2
            exit 1
            ;;
          ref_unauth)
            printf 'HTTP 401: Bad credentials\n' >&2
            exit 1
            ;;
        esac
        ;;
      */git/tags/*)
        case "\$tag_mode" in
          annotated)
            printf '{"sha":"%s","object":{"type":"commit","sha":"%s"}}\n' "$tag_obj_sha" "$tag_commit"
            exit 0
            ;;
          ref_loop)
            printf '{"sha":"%s","object":{"type":"tag","sha":"%s"}}\n' "$tag_obj_sha" "$tag_obj_sha"
            exit 0
            ;;
        esac
        ;;
    esac
    printf 'unexpected mock gh endpoint: %s\n' "\$endpoint" >&2
    exit 1
    ;;
  unauth)
    printf 'HTTP 401: Bad credentials\n' >&2
    exit 1
    ;;
  notfound)
    printf 'gh: Not Found (HTTP 404)\n' >&2
    exit 1
    ;;
esac
EOF
    chmod +x "$path"
}

write_release_status_block() {
    local ver="$1" tag="$2" commit="$3" status="$4" size="$5" sha="$6"
    cat <<EOF
<!-- RELEASE-STATUS:START -->
version: $ver
tag: $tag
commit: $commit
status: $status
asset_size_bytes: $size
asset_sha256: $sha
<!-- RELEASE-STATUS:END -->
EOF
}

# Build a clean, fully consistent release fixture:
# - healthy nested install (hosts, version, branch-freshness with upstream, docs-drift 10/10, state-freshness OK)
# - package.json version 1.2.3
# - dist/app-1.2.3.tar.gz with real SHA-256 & byte size
# - docs/releases/1.2.3.json (#884 published manifest)
# - README.md, docs/STATE.md, docs/releases/v1.2.3.md carrying matching RELEASE-STATUS blocks
# - git tag v1.2.3 pointing to the manifest commit_sha
# - mock gh at $root/.mock-gh (kept outside kit_root in $TMP)
make_release_kit() {
    local name="$1"
    local root commit_sha asset_sha asset_size
    root="$(make_healthy "$name" balanced)"

    mkdir -p "$root/dist" "$root/docs/releases"
    printf 'promptkit-release-artifact-1.2.3\n' > "$root/dist/app-1.2.3.tar.gz"
    asset_sha="$(sha256sum "$root/dist/app-1.2.3.tar.gz" | awk '{print $1}')"
    asset_size="$(wc -c < "$root/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"

    printf '{"name":"demo-app","version":"1.2.3"}\n' > "$root/package.json"

    git -C "$root" config user.name Fixture
    git -C "$root" config user.email fixture@example.invalid
    git -C "$root" add PROMPTKIT.md package.json docs/STATE.md docs/tasks/
    git -C "$root" commit -qm 'release base'
    git -C "$root" branch -M main 2>/dev/null || true
    git -C "$root" update-ref refs/remotes/origin/main HEAD
    git -C "$root" config branch.main.remote origin
    git -C "$root" config branch.main.merge refs/heads/main
    commit_sha="$(git -C "$root" rev-parse HEAD)"
    git -C "$root" tag v1.2.3 "$commit_sha"

    cat > "$root/docs/releases/1.2.3.json" <<EOF
{
  "schema_version": "1",
  "repository": "acme/demo-app",
  "version": "1.2.3",
  "tag": "v1.2.3",
  "commit_sha": "$commit_sha",
  "status": "published",
  "created_at": "2026-12-01T10:00:00Z",
  "approved_at": "2026-12-01T11:00:00Z",
  "tagged_at": "2026-12-01T12:00:00Z",
  "published_at": "2026-12-01T13:00:00Z",
  "approval_ref": "PR #100",
  "ci_run_url": "https://github.com/acme/demo-app/actions/runs/1001",
  "source_url": "https://github.com/acme/demo-app/releases/tag/v1.2.3",
  "mirror_url": "",
  "asset_path": "dist/app-1.2.3.tar.gz",
  "asset_size_bytes": $asset_size,
  "asset_sha256": "$asset_sha",
  "status_owners": [
    "README.md",
    "docs/STATE.md",
    "docs/releases/v1.2.3.md"
  ]
}
EOF

    {
        printf '# Demo App\n\n'
        write_release_status_block '1.2.3' 'v1.2.3' "$commit_sha" 'published' "$asset_size" "$asset_sha"
    } > "$root/README.md"

    {
        printf '\n'
        write_release_status_block '1.2.3' 'v1.2.3' "$commit_sha" 'published' "$asset_size" "$asset_sha"
    } >> "$root/docs/STATE.md"

    {
        printf '# Release v1.2.3\n\n'
        write_release_status_block '1.2.3' 'v1.2.3' "$commit_sha" 'published' "$asset_size" "$asset_sha"
    } > "$root/docs/releases/v1.2.3.md"

    write_mock_gh "$TMP/${name}-mock-gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha"
    printf '%s' "$root"
}

run_doctor_env() {
    local root="$1"
    shift
    local checker="$root/.promptkit/scripts/check-doctor.sh"
    [[ -f "$checker" ]] || checker="$SRC_CHECKER"
    STATUS=0
    OUT="$(bash "$checker" "$root" "$@" 2>&1)" || STATUS=$?
}

# R1: clean release -> release-consistency MATCH (exit 0), read-only, valid --json.
r1() {
    local root before after mock_gh
    root="$(make_release_kit r1)"
    mock_gh="$TMP/r1-mock-gh"
    before="$(snapshot_tree "$root")"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    after="$(snapshot_tree "$root")"
    want_status 0
    want_contains $'release-consistency\tMATCH\t'
    want_contains 'verdict=MATCH'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" '--release mutated the project tree'

    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 0
    local json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
assert d["schema_version"] == "1"
assert d["mode"] == "release"
assert d["exit_code"] == 0
assert d["ok"] is True
assert isinstance(d["checks"], list) and len(d["checks"]) > 0
r=d["release"]
assert r["verdict"] == "MATCH"
assert r["manifest_path"] == "docs/releases/1.2.3.json"
for k in ("manifest","package_version","git_tag","github_release","asset_hash"):
    assert r["surfaces"][k]["status"] == "MATCH", f"surface {k} != MATCH"
assert "waivers" not in r["surfaces"], "no-waiver manifest must keep the five-surface JSON shape"
assert r["edge_cases"]["courier_install"] is False
assert r["edge_cases"]["branch_freshness"] == "OK"
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e ' .schema_version=="1" and .mode=="release" and .exit_code==0 and .ok==true and .release.verdict=="MATCH" and .release.surfaces.manifest.status=="MATCH" and .release.surfaces.asset_hash.status=="MATCH" and .release.surfaces.waivers==null' >/dev/null && json_ok=1
    fi
    scenario_check "$json_ok" "invalid or mismatched --release --json output: $OUT"
}

# R2: stale README / STATE.md / release note status owner -> STALE (exit 1).
r2() {
    local root mock_gh
    root="$(make_release_kit r2)"
    mock_gh="$TMP/r2-mock-gh"
    sed 's/^version: 1\.2\.3$/version: 1.2.2/' "$root/README.md" > "$root/README.md.tmp"
    mv "$root/README.md.tmp" "$root/README.md"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'manifest=STALE'
}

# R3: package.json version mismatch -> STALE (exit 1).
r3() {
    local root mock_gh
    root="$(make_release_kit r3)"
    mock_gh="$TMP/r3-mock-gh"
    printf '{"name":"demo-app","version":"1.2.4"}\n' > "$root/package.json"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'package_version=STALE'
}

# R4: local git tag mismatch -> STALE (exit 1).
r4() {
    local root mock_gh
    root="$(make_release_kit r4)"
    mock_gh="$TMP/r4-mock-gh"
    git -C "$root" tag v1.3.0 HEAD
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'git_tag=STALE'
}

# R5: asset hash mismatch (GitHub digest & local asset) -> STALE (exit 1).
r5() {
    local root mock_gh commit_sha asset_size
    root="$(make_release_kit r5)"
    commit_sha="$(git -C "$root" rev-parse HEAD)"
    asset_size="$(wc -c < "$root/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"
    mock_gh="$TMP/r5-bad-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" '0000000000000000000000000000000000000000000000000000000000000000'
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'asset_hash=STALE'
}

# R6: no-upstream edge case under --release:
# (a) falls back to remote default branch (level/ahead -> OK, behind -> STALE)
# (b) missing remote default branch -> INCOMPLETE(no-upstream), exit 1 with named remedy.
r6() {
    local root mock_gh
    root="$(make_release_kit r6)"
    mock_gh="$TMP/r6-mock-gh"
    git -C "$root" config --unset branch.main.remote
    git -C "$root" config --unset branch.main.merge

    # (a1) level with origin/main -> OK
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 0
    want_contains $'branch-freshness\tOK\t'
    want_contains 'remote default refs/remotes/origin/main'

    # (a2) behind origin/main -> STALE(+1), exit 1
    git -C "$root" checkout -q -b behind-branch HEAD
    printf 'ahead\n' > "$root/extra.txt"
    git -C "$root" add extra.txt
    git -C "$root" commit -qm 'remote advance'
    git -C "$root" update-ref refs/remotes/origin/main HEAD
    git -C "$root" checkout -q main
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'branch-freshness\tSTALE(+1)\t'
    want_contains 'remote default refs/remotes/origin/main'

    # (b) no remote default branch at all -> INCOMPLETE(no-upstream), exit 1
    git -C "$root" update-ref -d refs/remotes/origin/main
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'branch-freshness\tINCOMPLETE(no-upstream)\t'
    want_contains 'git branch --set-upstream-to='
}

# R7: offline / missing gh / unauthenticated gh -> UNAVAILABLE (exit 1, NEVER green).
r7() {
    local root mock_gh
    root="$(make_release_kit r7)"

    # (a) PK_DOCTOR_OFFLINE=1 runs local checks, reports GitHub as SKIP(network),
    # and still exits 1 (an offline run can never certify a release).
    PK_DOCTOR_OFFLINE=1 run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tINCOMPLETE\t'
    want_contains 'github_release=SKIP(network)'
    want_contains 'offline=1'

    # (b) missing gh binary
    PK_DOCTOR_GH_CMD="$TMP/no-such-gh-binary" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tUNAVAILABLE\t'
    want_contains 'gh CLI unavailable'

    # (c) unauthenticated gh
    mock_gh="$TMP/r7-unauth-gh"
    write_mock_gh "$mock_gh" unauth
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tUNAVAILABLE\t'
    want_contains 'GitHub API unreachable or gh unauthenticated'
}

# R8: courier install (not-a-git-install) under --release:
# (a) with local release asset matching manifest asset_sha256 -> explicit warning/manifest-hash check
# (b) without local release asset -> PARTIAL(not-a-git-install), exit 1.
r8() {
    local root mock_gh
    root="$(make_release_kit r8)"
    mock_gh="$TMP/r8-mock-gh"
    rm -rf "$root/.promptkit/.git"
    write_engine_identity "$root" 1.2.3 "$(printf 'a%.0s' $(seq 64))"

    # (a) local asset present and matches manifest -> explicit limitation + hash verified
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 0
    want_contains $'version\tSKIP(not-a-git-install: manifest-hash-verified)\t'
    want_contains 'git version drift unmeasured'

    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 0
    want_contains '"courier_install": true'

    # (b) local asset absent -> fails closed PARTIAL(not-a-git-install), exit 1
    rm -f "$root/dist/app-1.2.3.tar.gz"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'version\tPARTIAL(not-a-git-install)\t'
    want_contains 'git version drift unmeasured'
}

# R9: missing manifest & missing JSON parser -> INCOMPLETE (exit 1).
r9() {
    local root mock_gh
    root="$(make_release_kit r9)"
    mock_gh="$TMP/r9-mock-gh"

    # (a) missing JSON parser -> INCOMPLETE, exit 1 (and --json still valid)
    PK_DOCTOR_JSON_PARSER=none PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tINCOMPLETE\t'
    want_contains 'no JSON parser available'

    PK_DOCTOR_JSON_PARSER=none PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 1
    want_contains '"verdict": "INCOMPLETE"'

    # (b) missing manifest -> INCOMPLETE, exit 1
    rm -f "$root/docs/releases/1.2.3.json"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tINCOMPLETE\t'
    want_contains 'manifest=INCOMPLETE'
}

# R10: #885 fail-closed PARTIAL on docs-drift preserved under --release even when release-consistency is MATCH.
r10() {
    local root mock_gh
    root="$(make_release_kit r10)"
    mock_gh="$TMP/r10-mock-gh"
    awk '!/Start Time/' "$root/docs/tasks/TASK-2026-01-01-fixture.md" > "$root/docs/tasks/TASK-2026-01-01-fixture.tmp"
    mv "$root/docs/tasks/TASK-2026-01-01-fixture.tmp" "$root/docs/tasks/TASK-2026-01-01-fixture.md"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'docs-drift\tPARTIAL(9/10)\t'
    want_contains $'release-consistency\tMATCH\t'
}

# R11: --fix combined with --release is rejected with exit 2 and zero writes.
r11() {
    local root before after
    root="$(make_release_kit r11)"
    printf '# no block\n' > "$root/AGENTS.md"
    before="$(sha1sum < "$root/AGENTS.md")"
    run_doctor_env "$root" --fix --release
    after="$(sha1sum < "$root/AGENTS.md")"
    want_status 2
    want_contains '--fix cannot be combined with --release'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" '--fix --release mutated AGENTS.md'
}

# R12: GitHub release tag mismatch -> STALE (exit 1).
r12() {
    local root mock_gh commit_sha asset_size asset_sha
    root="$(make_release_kit r12)"
    commit_sha="$(git -C "$root" rev-parse HEAD)"
    asset_size="$(wc -c < "$root/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"
    asset_sha="$(sha256sum "$root/dist/app-1.2.3.tar.gz" | awk '{print $1}')"
    mock_gh="$TMP/r12-stale-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.2' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'github_release=STALE'
}

# R13: Annotated remote GitHub tag dereference (object.type == tag -> git/tags/<sha> -> commit) -> MATCH (exit 0),
# plus tag-ref error/unresolvable cases (404/tree/loop -> INCOMPLETE, auth error -> UNAVAILABLE).
r13() {
    local root mock_gh commit_sha asset_size asset_sha
    root="$(make_release_kit r13)"
    commit_sha="$(git -C "$root" rev-parse HEAD)"
    asset_size="$(wc -c < "$root/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"
    asset_sha="$(sha256sum "$root/dist/app-1.2.3.tar.gz" | awk '{print $1}')"

    mock_gh="$TMP/r13-annotated-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha" "$commit_sha" annotated 'main'
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 0
    want_contains $'release-consistency\tMATCH\t'
    want_contains 'github_release=MATCH'

    mock_gh="$TMP/r13-404-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha" "$commit_sha" ref_notfound 'main'
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tINCOMPLETE\t'
    want_contains 'github_release=INCOMPLETE'

    mock_gh="$TMP/r13-tree-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha" "$commit_sha" ref_tree 'main'
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tINCOMPLETE\t'
    want_contains 'github_release=INCOMPLETE'

    mock_gh="$TMP/r13-loop-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha" "$commit_sha" ref_loop 'main'
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tINCOMPLETE\t'
    want_contains 'github_release=INCOMPLETE'

    mock_gh="$TMP/r13-unauth-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha" "$commit_sha" ref_unauth 'main'
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tUNAVAILABLE\t'
    want_contains 'github_release=UNAVAILABLE'
}

# R14: Remote GitHub tag points to a different commit even when local tag matches
# and releases/latest tag_name matches with target_commitish="main" -> STALE (exit 1).
r14() {
    local root mock_gh commit_sha other_sha asset_size asset_sha
    root="$(make_release_kit r14)"
    commit_sha="$(git -C "$root" rev-parse HEAD)"
    other_sha="9999999999999999999999999999999999999999"
    asset_size="$(wc -c < "$root/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"
    asset_sha="$(sha256sum "$root/dist/app-1.2.3.tar.gz" | awk '{print $1}')"
    mock_gh="$TMP/r14-drift-gh"
    write_mock_gh "$mock_gh" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha" "$other_sha" commit 'main'

    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'github_release=STALE'

    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 1
    local json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | EXPECTED_EXP="v1.2.3@$commit_sha" EXPECTED_ACT="v1.2.3@$other_sha" python3 -c 'import json,os,sys
d=json.load(sys.stdin)
assert d["exit_code"] == 1
assert d["release"]["verdict"] == "STALE"
gh=d["release"]["surfaces"]["github_release"]
assert gh["status"] == "STALE"
assert gh["expected"] == os.environ["EXPECTED_EXP"], gh
assert gh["actual"] == os.environ["EXPECTED_ACT"], gh
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e --arg e "v1.2.3@$commit_sha" --arg a "v1.2.3@$other_sha" '.exit_code==1 and .release.verdict=="STALE" and .release.surfaces.github_release.status=="STALE" and .release.surfaces.github_release.expected==$e and .release.surfaces.github_release.actual==$a' >/dev/null && json_ok=1
    fi
    scenario_check "$json_ok" "invalid R14 --release --json output: $OUT"
}

# R15: Courier install with NO Engine stamp in --release --json mode ->
# courier_install=true, version=PARTIAL(not-a-git-install) (never SKIP(no engine stamp)), fail-closed exit 1.
r15() {
    local root mock_gh hf
    root="$(make_release_kit r15)"
    mock_gh="$TMP/r15-mock-gh"
    rm -rf "$root/.promptkit/.git"
    for hf in AGENTS.md CLAUDE.md .opencode/rules.md .cursorrules .windsurfrules .github/copilot-instructions.md .clinerules .traerules CONVENTIONS.md; do
        if [[ -f "$root/$hf" ]]; then
            grep -v '^Engine:' "$root/$hf" > "$root/${hf}.tmp" && mv "$root/${hf}.tmp" "$root/$hf"
        fi
    done
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 1
    want_not_contains 'SKIP(no engine stamp)'
    local json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
assert d["exit_code"] == 1
assert d["ok"] is False
assert d["release"]["edge_cases"]["courier_install"] is True
v=[c for c in d["checks"] if c["scope"] == "version"]
assert len(v) == 1 and v[0]["status"] == "PARTIAL(not-a-git-install)", v
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e '.exit_code==1 and .ok==false and .release.edge_cases.courier_install==true and any(.checks[]; .scope=="version" and .status=="PARTIAL(not-a-git-install)")' >/dev/null && json_ok=1
    fi
    scenario_check "$json_ok" "invalid R15 --release --json output: $OUT"
}

# R16: VERSION file leading-v normalization parity (v1.2.3 -> MATCH, v9.9.9 -> STALE).
r16() {
    local root mock_gh
    root="$(make_release_kit r16)"
    mock_gh="$TMP/r16-mock-gh"
    rm -f "$root/package.json"
    printf 'v1.2.3\n' > "$root/VERSION"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 0
    want_contains $'release-consistency\tMATCH\t'
    want_contains 'package_version=MATCH'

    printf 'v9.9.9\n' > "$root/VERSION"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'package_version=STALE'
}

# R17 (#897): a stale visible README Shipped line behind a fresh managed block
# fails --release and names README.md plus the old value; read-only.
r17() {
    local root mock_gh before after
    root="$(make_release_kit r17)"
    mock_gh="$TMP/r17-mock-gh"
    printf '\nShipped: 1.2.2\n' >> "$root/README.md"
    before="$(snapshot_tree "$root")"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    after="$(snapshot_tree "$root")"
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'manifest=STALE'
    want_contains 'README.md'
    want_contains '1.2.2'
    scenario_check "$([[ "$before" == "$after" ]] && printf 1 || printf 0)" '--release mutated the project tree'
}

# R18 (#897): an existing mandatory surface (README.md) omitted from
# status_owners fails --release with OWNER_MISSING.
r18() {
    local root mock_gh
    root="$(make_release_kit r18)"
    mock_gh="$TMP/r18-mock-gh"
    grep -v '"README.md",' "$root/docs/releases/1.2.3.json" > "$root/docs/releases/1.2.3.json.tmp"
    mv "$root/docs/releases/1.2.3.json.tmp" "$root/docs/releases/1.2.3.json"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'OWNER_MISSING|README.md'
}

# R19 (#897): a registered CHECKLIST with a stale visible line fails; a
# historical release note and docs/STATE-ARCHIVE with old text stay MATCH.
r19() {
    local root mock_gh commit_sha asset_size asset_sha
    root="$(make_release_kit r19)"
    mock_gh="$TMP/r19-mock-gh"
    commit_sha="$(git -C "$root" rev-parse HEAD)"
    asset_size="$(wc -c < "$root/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"
    asset_sha="$(sha256sum "$root/dist/app-1.2.3.tar.gz" | awk '{print $1}')"
    {
        printf '# Checklist\n\n'
        write_release_status_block '1.2.3' 'v1.2.3' "$commit_sha" 'published' "$asset_size" "$asset_sha"
        printf '\nStatus: SHIPPED 1.2.2\n'
    } > "$root/CHECKLIST.md"
    python3 - "$root/docs/releases/1.2.3.json" <<'EOF'
import json,sys
p = sys.argv[1]
d = json.load(open(p))
if 'CHECKLIST.md' not in d['status_owners']:
    d['status_owners'].append('CHECKLIST.md')
json.dump(d, open(p, 'w'), indent=2)
open(p, 'a').write('\n')
EOF
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tSTALE\t'
    want_contains 'CHECKLIST.md'

    # Historical mentions must not fail: old note + archive with stale text stay MATCH.
    root="$(make_release_kit r19b)"
    mock_gh="$TMP/r19b-mock-gh"
    printf '# Release 1.2.2\n\nCurrent release: 1.2.2\nShipped: 1.2.2\n' > "$root/docs/releases/1.2.2.md"
    printf '# Archive\n\nStatus: PUBLISHED 1.2.2\n' > "$root/docs/STATE-ARCHIVE.md"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 0
    want_contains $'release-consistency\tMATCH\t'
}

# R21 (#899): --release --offline runs all local surfaces without gh, reports
# github_release SKIP(network), and exits 1; PK_DOCTOR_OFFLINE=1 adds offline
# mode only when --release is explicit and does not force release mode alone.
r21() {
    local root root2 root3 mock_gh log json_ok json_ok2
    root="$(make_release_kit r21)"
    mock_gh="$TMP/r21-mock-gh"
    write_mock_gh "$mock_gh" ok
    log="$TMP/r21-gh.log"
    : > "$log"
    export GH_CALL_LOG="$log"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --offline
    unset GH_CALL_LOG
    want_status 1
    want_contains $'release-consistency\tINCOMPLETE\t'
    want_contains 'github_release=SKIP(network)'
    want_contains 'offline=1'
    want_contains 'stage release-local: match'
    want_contains 'stage release-tag: match'
    want_contains 'stage release-github: skipped'
    want_contains 'stage release-assets: match'
    scenario_check "$([[ ! -s "$log" ]] && printf 1 || printf 0)" '--release --offline invoked gh'

    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --offline --json
    want_status 1
    json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
assert d["exit_code"] == 1 and d["ok"] is False
r=d["release"]
assert r["offline"] is True
assert r["verdict"] == "INCOMPLETE"
assert r["gh"]["status"] == "SKIP(network)", r["gh"]
assert r["gh"]["calls"] == 0, r["gh"]
assert [s["name"] for s in r["stages"]] == ["release-local","release-tag","release-github","release-assets"]
assert all(isinstance(s["elapsed_ms"], int) and s["elapsed_ms"] >= 0 for s in r["stages"])
assert [s["status"] for s in r["stages"]] == ["match","match","skipped","match"]
' && json_ok=1
    fi
    scenario_check "$json_ok" "offline --release --json is missing offline/stage evidence: $OUT"

    # The documented environment switch behaves identically.
    : > "$log"
    export GH_CALL_LOG="$log"
    PK_DOCTOR_OFFLINE=1 PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    unset GH_CALL_LOG
    want_status 1
    want_contains 'github_release=SKIP(network)'
    want_contains 'offline=1'
    scenario_check "$([[ ! -s "$log" ]] && printf 1 || printf 0)" 'PK_DOCTOR_OFFLINE=1 invoked gh'

    # Alone, the env switch must leave normal health mode (and --fix) intact.
    root3="$(make_healthy r21-healthy balanced)"
    PK_DOCTOR_OFFLINE=1 run_doctor_env "$root3"
    want_status 0
    want_not_contains 'release-consistency'
    PK_DOCTOR_OFFLINE=1 run_doctor_env "$root3" --fix
    want_status 0
    want_not_contains $'prereq\tINCOMPLETE'

    # Offline with no manifest must still name the network surface as skipped,
    # never as INCOMPLETE, so gh.status and the release-github stage agree.
    root2="$(make_healthy r21-nomanifest balanced)"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root2" --offline --json
    want_status 1
    json_ok2=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
r=d["release"]
assert r["gh"]["status"] == "SKIP(network)", r["gh"]
assert r["stages"][2]["status"] == "skipped", r["stages"]
assert r["offline"] is True
' && json_ok2=1
    fi
    scenario_check "$json_ok2" "offline missing-manifest JSON is inconsistent: $OUT"
}

# R22 (#899): human stage lines with elapsed ms precede the verdict; --json
# carries the same four stages plus gh status/calls; no endpoint is fetched twice.
r22() {
    local root mock_gh log calls duplicates stage_line row_line name json_ok
    root="$(make_release_kit r22)"
    mock_gh="$TMP/r22-mock-gh"
    log="$TMP/r22-gh.log"
    : > "$log"
    export GH_CALL_LOG="$log"
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    unset GH_CALL_LOG
    want_status 0
    for name in release-local release-tag release-github release-assets; do
        if printf '%s\n' "$OUT" | grep -Eq "stage $name: (match|stale|incomplete|unavailable|skipped) \\([0-9]+ms\\)"; then
            scenario_check 1 "stage $name"
        else
            scenario_check 0 "missing or malformed stage line for $name: $OUT"
        fi
    done
    stage_line="$(printf '%s\n' "$OUT" | grep -n '^stage ' | tail -n 1 | cut -d: -f1)"
    row_line="$(printf '%s\n' "$OUT" | grep -n '^release-consistency' | head -n 1 | cut -d: -f1)"
    scenario_check "$([[ -n "$stage_line" && -n "$row_line" && "$stage_line" -lt "$row_line" ]] && printf 1 || printf 0)" 'stage lines did not precede the release verdict'
    calls="$(wc -l < "$log" | tr -d '[:space:]')"
    duplicates="$(sort "$log" | uniq -d)"
    scenario_check "$([[ "$calls" -eq 2 && -z "$duplicates" ]] && printf 1 || printf 0)" "expected 2 unique gh calls, got $calls with duplicates: $duplicates"

    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 0
    json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
r=d["release"]
assert r["verdict"] == "MATCH"
assert r["offline"] is False
assert r["gh"]["status"] == "MATCH", r["gh"]
assert r["gh"]["calls"] == 2, r["gh"]
assert isinstance(r["gh"]["timeout_seconds"], int) and r["gh"]["timeout_seconds"] >= 1
assert [s["name"] for s in r["stages"]] == ["release-local","release-tag","release-github","release-assets"]
assert all(isinstance(s["elapsed_ms"], int) and s["elapsed_ms"] >= 0 for s in r["stages"])
assert [s["status"] for s in r["stages"]] == ["match","match","match","match"]
' && json_ok=1
    fi
    scenario_check "$json_ok" "--release --json is missing stage or gh evidence: $OUT"
}

# R23 (#899): a gh call that outlives PK_DOCTOR_GH_TIMEOUT is killed and fails
# closed as a stage-specific UNAVAILABLE instead of hanging.
r23() {
    local root mock_gh started elapsed
    root="$(make_release_kit r23)"
    mock_gh="$TMP/r23-slow-gh"
    write_mock_gh "$mock_gh" slow
    started="$(date +%s)"
    PK_DOCTOR_GH_TIMEOUT=1 PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    elapsed=$(( $(date +%s) - started ))
    want_status 1
    want_contains $'release-consistency\tUNAVAILABLE\t'
    want_contains 'github_release=UNAVAILABLE'
    want_contains 'timed out after 1s'
    want_contains 'stage=release-github'
    want_contains 'stage release-github: unavailable'
    scenario_check "$([[ "$elapsed" -le 15 ]] && printf 1 || printf 0)" "bounded gh timeout took ${elapsed}s (expected <= 15s)"
}

# R24 (#899): malformed gh JSON fails closed as a stage-specific UNAVAILABLE.
r24() {
    local root mock_gh
    root="$(make_release_kit r24)"
    mock_gh="$TMP/r24-malformed-gh"
    write_mock_gh "$mock_gh" malformed
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    want_contains $'release-consistency\tUNAVAILABLE\t'
    want_contains 'unparseable JSON'
    want_contains 'stage=release-github'
    want_contains 'stage release-github: unavailable'
}

# R25 (#899): the forced shell-watchdog fallback (PK_DOCTOR_FORCE_WATCHDOG=1
# bypasses GNU timeout even when it is installed) still bounds a slow gh,
# kills its descendant sleep, and leaves no watchdog or mock child behind;
# a fast gh under the same fallback also leaves nothing behind.
r25() {
    local root mock_gh started elapsed child_file child_pid waited alive
    root="$(make_release_kit r25)"
    mock_gh="$TMP/r25-slow-gh"
    write_mock_gh "$mock_gh" slow
    child_file="$TMP/r25-child-pids.txt"
    : > "$child_file"
    started="$(date +%s)"
    GH_CHILD_PID_FILE="$child_file" PK_DOCTOR_GH_TIMEOUT=1 PK_DOCTOR_FORCE_WATCHDOG=1 PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    elapsed=$(( $(date +%s) - started ))
    want_status 1
    want_contains $'release-consistency\tUNAVAILABLE\t'
    want_contains 'timed out after 1s'
    want_contains 'stage=release-github'
    scenario_check "$([[ "$elapsed" -le 15 ]] && printf 1 || printf 0)" "watchdog fallback timeout took ${elapsed}s (expected <= 15s)"
    # No watchdog timer (sleep 1) or mock child (sleep 30) may survive.
    waited=0
    alive=1
    while [[ "$waited" -lt 3 ]]; do
        alive=0
        while read -r child_pid; do
            [[ -n "$child_pid" ]] || continue
            if kill -0 "$child_pid" 2>/dev/null; then alive=1; fi
        done < "$child_file"
        if ps ax -o args= 2>/dev/null | grep -q '^sleep 30$'; then alive=1; fi
        if [[ "$alive" -eq 0 ]]; then break; fi
        sleep 1
        waited=$((waited + 1))
    done
    scenario_check "$([[ "$alive" -eq 0 ]] && printf 1 || printf 0)" "watchdog fallback left a mock child process behind"
    # Fast path: a returning gh under the forced fallback leaves nothing too.
    local root2 mock_gh2 child_file2 child_pid2 waited2 alive2 commit_sha asset_size asset_sha
    root2="$(make_release_kit r25fast)"
    commit_sha="$(git -C "$root2" rev-parse HEAD)"
    asset_size="$(wc -c < "$root2/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"
    asset_sha="$(sha256sum "$root2/dist/app-1.2.3.tar.gz" | awk '{print $1}')"
    mock_gh2="$TMP/r25-fast-gh"
    write_mock_gh "$mock_gh2" ok 'v1.2.3' "$commit_sha" 'app-1.2.3.tar.gz' "$asset_size" "$asset_sha"
    child_file2="$TMP/r25-fast-child-pids.txt"
    : > "$child_file2"
    GH_CHILD_PID_FILE="$child_file2" PK_DOCTOR_GH_TIMEOUT=30 PK_DOCTOR_FORCE_WATCHDOG=1 PK_DOCTOR_GH_CMD="$mock_gh2" run_doctor_env "$root2" --release
    want_status 0
    want_contains $'release-consistency\tMATCH\t'
    waited2=0
    alive2=1
    while [[ "$waited2" -lt 3 ]]; do
        alive2=0
        while read -r child_pid2; do
            [[ -n "$child_pid2" ]] || continue
            if kill -0 "$child_pid2" 2>/dev/null; then alive2=1; fi
        done < "$child_file2"
        if ps ax -o args= 2>/dev/null | grep -q '^sleep 30$'; then alive2=1; fi
        if [[ "$alive2" -eq 0 ]]; then break; fi
        sleep 1
        waited2=$((waited2 + 1))
    done
    scenario_check "$([[ "$alive2" -eq 0 ]] && printf 1 || printf 0)" "watchdog fallback fast path left a mock child process behind"
}

# R20 (#898): a waived gate is a distinct WAIVED signal, never a pass.
# R26 (#901): courier engine identity record (.promptkit/engine.json).
# Option A contract: the record is archive provenance only. Doctor reports the
# exact version and tarball_sha256 and states that extracted-file drift inside
# .promptkit is unmeasured; manifest-hash-verified stays a consumer-asset
# signal, distinct from engine provenance. Covers valid (normal + --release +
# --json), missing, malformed, and mismatched identity, all with zero network
# (the gh call log must stay empty in normal mode).
write_engine_identity() {
    local dir="$1" ver="$2" sha="$3"
    cat > "$dir/.promptkit/engine.json" <<EOF
{
  "version": "$ver",
  "channel": "courier",
  "release_tag": "v$ver",
  "tarball_sha256": "$sha",
  "installed_at": "2026-12-10T00:00:00.000Z"
}
EOF
}

r26() {
    local root mock_gh good_sha
    good_sha="$(printf 'a%.0s' $(seq 64))"
    root="$(make_release_kit r26)"
    mock_gh="$TMP/r26-mock-gh"

    # (a0) a git install emits no engine-identity row: the new row is scoped to
    # courier installs and must not change git-install output.
    run_doctor "$root"
    want_not_contains $'engine-identity\t'

    rm -rf "$root/.promptkit/.git"

    # (a) valid identity in normal mode: engine-identity OK naming the exact
    # version and hash, no network call (no gh command exists in normal mode).
    write_engine_identity "$root" 1.2.3 "$good_sha"
    run_doctor "$root"
    want_status 0
    want_contains $'engine-identity\tOK\t'
    want_contains "version 1.2.3"
    want_contains "tarball_sha256 $good_sha"
    want_contains 'a tarball cannot carry its own hash'
    want_contains 'ENGINE_ID_EXPECTED_SHA'
    want_contains 'extracted-file drift inside .promptkit is unmeasured'
    want_contains $'version\tSKIP(not-a-git-install)\t'

    # (b) valid identity under --release with the consumer asset present:
    # manifest-hash-verified stays distinct from engine provenance.
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 0
    want_contains $'engine-identity\tOK\t'
    want_contains $'version\tSKIP(not-a-git-install: manifest-hash-verified)\t'
    want_contains 'engine archive provenance is reported separately in the engine-identity row'

    # (c) valid identity under --json: the row detail carries the exact hash.
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 0
    want_contains "\"scope\": \"engine-identity\""
    want_contains "$good_sha"

    # (d) missing identity: MISSING, fail-closed exit 1.
    rm -f "$root/.promptkit/engine.json"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tMISSING\t'
    want_contains 'archive provenance unmeasured'

    # (e) malformed identity (non-JSON): INCOMPLETE naming what was found.
    printf 'not json at all\n' > "$root/.promptkit/engine.json"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'
    want_contains 'archive provenance unverified'

    # (e2) malformed syntax with all five fields present: field extraction
    # alone cannot see a missing closing brace, so the JSON syntax gate must
    # still report INCOMPLETE (the PowerShell twin rejects it too).
    write_engine_identity "$root" 1.2.3 "$good_sha"
    grep -v '^}$' "$root/.promptkit/engine.json" > "$root/.promptkit/engine.json.tmp"
    mv "$root/.promptkit/engine.json.tmp" "$root/.promptkit/engine.json"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'
    want_contains "tarball_sha256 '$good_sha'"

    # (e3) trailing garbage after a complete object: also INCOMPLETE, never OK.
    write_engine_identity "$root" 1.2.3 "$good_sha"
    printf 'garbage\n' >> "$root/.promptkit/engine.json"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'

    # (e4) trailing comma: invalid JSON even though all five fields extract.
    # The dependency-free awk gate rejects it, matching the strict PowerShell
    # parser (ConvertFrom-Json alone would accept it).
    write_engine_identity "$root" 1.2.3 "$good_sha"
    sed '$d' "$root/.promptkit/engine.json" > "$root/.promptkit/engine.json.tmp"
    printf ',\n}\n' >> "$root/.promptkit/engine.json.tmp"
    mv "$root/.promptkit/engine.json.tmp" "$root/.promptkit/engine.json"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'

    # (e5) a leading UTF-8 BOM is invalid JSON in both twins.
    write_engine_identity "$root" 1.2.3 "$good_sha"
    { printf '\357\273\277'; cat "$root/.promptkit/engine.json"; } > "$root/.promptkit/engine.json.tmp"
    mv "$root/.promptkit/engine.json.tmp" "$root/.promptkit/engine.json"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'

    # (f) malformed identity (short digest): INCOMPLETE naming the bad digest.
    write_engine_identity "$root" 1.2.3 "abc123"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'
    want_contains "tarball_sha256 'abc123'"

    # (g) tampered identity: record version disagrees with the host Engine
    # stamp (v1.2.3) -> DIVERGED naming expected stamp and actual record.
    write_engine_identity "$root" 9.9.9 "$good_sha"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tDIVERGED\t'
    want_contains 'version 9.9.9'
    want_contains "tarball_sha256 $good_sha"

    # (h) the reserved expected-sha pin disagrees with a valid record:
    # DIVERGED, so the documented cross-check path can never report OK.
    write_engine_identity "$root" 1.2.3 "$good_sha"
    ENGINE_ID_EXPECTED_SHA="$(printf 'b%.0s' $(seq 64))" run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tDIVERGED\t'

    # (i) engine VERSION cross-check: when .promptkit/VERSION exists, its
    # first token (optional leading v, optional trailing short sha) must agree
    # with engine.json.version, so a stale or hand-edited record cannot say OK.
    write_engine_identity "$root" 1.2.3 "$good_sha"
    printf 'v1.2.3 (deadbee)\n' > "$root/.promptkit/VERSION"
    run_doctor "$root"
    want_status 0
    want_contains $'engine-identity\tOK\t'
    printf 'v9.9.9 (deadbee)\n' > "$root/.promptkit/VERSION"
    run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tDIVERGED\t'
    rm -f "$root/.promptkit/VERSION"

    # (j) mismatched nested delimiters with all five fields present must fail
    # closed with no JSON parser installed: a bare depth counter returns to
    # zero for [..} and {..], so the awk gate keeps an opener/closer stack.
    cat > "$root/.promptkit/engine.json" <<EOF
{
  "version": "1.2.3",
  "channel": "courier",
  "release_tag": "v1.2.3",
  "tarball_sha256": "$good_sha",
  "installed_at": "2026-12-10T00:00:00.000Z",
  "extra": [1, 2}
}
EOF
    PK_DOCTOR_JSON_PARSER=none run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'
    cat > "$root/.promptkit/engine.json" <<EOF
{
  "version": "1.2.3",
  "channel": "courier",
  "release_tag": "v1.2.3",
  "tarball_sha256": "$good_sha",
  "installed_at": "2026-12-10T00:00:00.000Z",
  "extra": {"a": 1]
}
EOF
    PK_DOCTOR_JSON_PARSER=none run_doctor "$root"
    want_status 1
    want_contains $'engine-identity\tINCOMPLETE\t'
}

r20() {
    local root mock_gh commit_sha asset_size asset_sha
    root="$(make_release_kit r20)"
    mock_gh="$TMP/r20-mock-gh"
    commit_sha="$(git -C "$root" rev-parse HEAD)"
    asset_size="$(wc -c < "$root/dist/app-1.2.3.tar.gz" | tr -d '[:space:]')"
    asset_sha="$(sha256sum "$root/dist/app-1.2.3.tar.gz" | awk '{print $1}')"
    python3 - "$root/docs/releases/1.2.3.json" "$commit_sha" "$asset_size" "$asset_sha" <<'EOF'
import json,sys
p, commit, size, sha = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
d = json.load(open(p))
d["schema_version"] = "2"
d["commit_sha"] = commit
d["asset_size_bytes"] = size
d["asset_sha256"] = sha
d["approval_ref"] = "#100"
d["approval_recorded_at"] = d["approved_at"]
d["source_published_at"] = d["published_at"]
d["mirror_url"] = ""
d["waivers"] = [{
    "gate": "W1",
    "status": "waived",
    "reason": "signed-in Firefox benchmark blocked at sign-in",
    "approved_by": "owner",
    "approved_at": d["approved_at"],
    "defer_to": "1.2.4",
    "evidence_ref": "docs/releases/1.2.3-publication-plan.md#gate-1",
}]
json.dump(d, open(p, "w"), indent=2)
open(p, "a").write("\n")
EOF
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 0
    want_contains $'release-consistency\tMATCH\t'
    want_contains $'release-waivers\tWAIVED\t'
    want_contains 'waived=1'
    want_contains 'W1'
    if grep -Fqi 'all gates passed' <<< "$OUT"; then
        scenario_check 0 'doctor claimed all gates passed despite a waiver'
    else
        scenario_check 1 'no all-gates-passed claim under a waiver'
    fi

    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release --json
    want_status 0
    local json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
r=d["release"]
assert r["verdict"] == "MATCH", r["verdict"]
w=r["surfaces"]["waivers"]
assert w["status"] == "WAIVED", w
assert w["expected"] == "W1", w
assert "waived=1" in w["detail"], w
assert "all gates passed" not in json.dumps(d).lower()
' && json_ok=1
    fi
    scenario_check "$json_ok" "waiver --release --json missing WAIVED evidence: $OUT"

    # A non-waived entry is invalid evidence and must not be advertised as
    # WAIVED by the doctor.
    python3 - "$root/docs/releases/1.2.3.json" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1]))
d["waivers"][0]["status"] = "passed"
json.dump(d, open(sys.argv[1], "w"), indent=2)
open(sys.argv[1], "a").write("\n")
EOF
    PK_DOCTOR_GH_CMD="$mock_gh" run_doctor_env "$root" --release
    want_status 1
    if grep -Fq 'release-waivers' <<< "$OUT"; then
        scenario_check 0 'doctor advertised a non-waived entry as WAIVED'
    else
        scenario_check 1 'non-waived entry is not advertised as WAIVED'
    fi
}

# D1 (#935): exact 90% near-guard (90/100 tokens) with custom STATE.md headings,
# 0 archivable entries, verified Git history, and fence/comment heading isolation.
d1() {
    local root
    root="$(make_healthy d1 balanced)"
    printf 'state-guard: lines=500 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State & Living Execution Tracker

## 1. Executive Summary & Current Position
- Note: prose in section 1 aaaa cccc
```markdown
## 99. Fake Fenced Heading
```
<!--
## 98. Fake Multiline Comment
-->
- More prose in section 1 bbbb

## 3. Active Working Set
- Files in flight: src/app.ts src/lib.ts
## 8. Session Continuity Log
| 2026-12-18 | E | F | G |
EOF
    commit_fixture "$root" 'd1 baseline'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)\tnear guard: tokens=90 guard=100 headroom=10; lines=16 guard=500 headroom=484; 0 commits since docs/STATE.md last changed; 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Executive Summary & Current Position: 49 tok (53.9%, 10 lines), 3. Active Working Set: 17 tok (18.3%, 2 lines), 8. Session Continuity Log: 14 tok (15.6%, 2 lines); run pk:checkpoint before the guard is exceeded\tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'
    want_not_contains '99. Fake Fenced Heading'
    want_not_contains '98. Fake Multiline Comment'
    want_not_contains 'STALE(bloat'
}

# D2 (#935): exact 100% boundary with archivable entry (>0), CRLF + UTF-8 multibyte
# bytes, --strict mode, and backward-compatible --json schema & detail prefixes.
d2() {
    local root json_ok
    root="$(make_healthy d2 balanced)"
    printf 'state-guard: lines=500 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    # Build exact 398-byte CRLF + UTF-8 multibyte file -> (398 + 2) / 4 = 100 tok (100%).
    awk 'BEGIN {
        printf "# Tracker\r\n\r\n"
        printf "## 1. Executive Summary & Current — Position\r\n"
        printf "- Note: §1 holds prose and check ✅ aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\r\n"
        printf "## 2. Milestone & Task Progress\r\n"
        printf "- [x] Done task one bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\r\n"
        printf "## 3. Active Working Set\r\n"
        printf "- Workspace: cccccccccccccccccccccccccccccccccccccccc\r\n"
    }' > "$root/docs/STATE.md"
    local fbytes pad
    fbytes="$(wc -c < "$root/docs/STATE.md" | tr -d '[:space:]')"
    pad=$((398 - fbytes))
    awk -v n="$pad" 'BEGIN { for (i = 0; i < n - 2; i++) printf "x"; printf "\r\n" }' >> "$root/docs/STATE.md"
    commit_fixture "$root" 'd2 exact 100'

    run_doctor "$root" --strict
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)\tnear guard: tokens=100 guard=100 headroom=0; lines=9 guard=500 headroom=491; 0 commits since docs/STATE.md last changed; 1 archivable entry(ies) in 1 contiguous block(s); top section(s): 1. Executive Summary & Current — Position: 36 tok (36.2%, 2 lines), 3. Active Working Set: 33 tok (32.9%, 3 lines), 2. Milestone & Task Progress: 28 tok (27.6%, 2 lines); run pk:checkpoint before the guard is exceeded\tRun pk:checkpoint to archive eligible entries to docs/STATE-ARCHIVE.md (advisory; only STALE on this row blocks release closeout)'
    want_not_contains 'STALE(bloat'

    run_doctor "$root" --json
    want_status 0
    json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
assert d["schema_version"] == "1", d
assert d["exit_code"] == 0, d
assert d["ok"] is True, d
row = next(c for c in d["checks"] if c["scope"] == "state-freshness")
assert row["status"] == "WARN(near guard)", row
assert row["detail"] == "near guard: tokens=100 guard=100 headroom=0; lines=9 guard=500 headroom=491; 0 commits since docs/STATE.md last changed; 1 archivable entry(ies) in 1 contiguous block(s); top section(s): 1. Executive Summary & Current \u2014 Position: 36 tok (36.2%, 2 lines), 3. Active Working Set: 33 tok (32.9%, 3 lines), 2. Milestone & Task Progress: 28 tok (27.6%, 2 lines); run pk:checkpoint before the guard is exceeded", row
assert row["remediation"] == "Run pk:checkpoint to archive eligible entries to docs/STATE-ARCHIVE.md (advisory; only STALE on this row blocks release closeout)", row
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e '.schema_version == "1" and .exit_code == 0 and .ok == true and (.checks[] | select(.scope == "state-freshness") | .status == "WARN(near guard)" and .detail == "near guard: tokens=100 guard=100 headroom=0; lines=9 guard=500 headroom=491; 0 commits since docs/STATE.md last changed; 1 archivable entry(ies) in 1 contiguous block(s); top section(s): 1. Executive Summary & Current — Position: 36 tok (36.2%, 2 lines), 3. Active Working Set: 33 tok (32.9%, 3 lines), 2. Milestone & Task Progress: 28 tok (27.6%, 2 lines); run pk:checkpoint before the guard is exceeded")' >/dev/null && json_ok=1
    else
        want_contains '"status": "WARN(near guard)"'
        want_contains 'top section(s): '
        json_ok=1
    fi
    scenario_check "$json_ok" "d2 --json contract failed: $OUT"
}

# D3 (#935): >100% guard (both token bloat and line bloat, irreducible + eligible,
# including combined +25 commit staleness) with verified Git history and --json.
d3() {
    local root json_ok i
    root="$(make_healthy d3 balanced)"
    printf 'state-guard: lines=12 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State

## 1. Release Bloat Section
- line 1 over 100 tok aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
- line 2 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
- line 3 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
- line 4 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
## 3. Active Working Set
- short
EOF
    commit_fixture "$root" 'd3 over irreducible'
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)'
    want_contains 'docs/STATE.md is over the guard: tokens '
    want_contains '0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): 1. Release Bloat Section:'
    want_not_contains 'WARN(near guard)'

    run_doctor "$root" --json
    want_status 1
    json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
assert d["schema_version"] == "1" and d["exit_code"] == 1 and d["ok"] is False, d
row = next(c for c in d["checks"] if c["scope"] == "state-freshness")
assert row["status"] == "STALE(bloat: irreducible)", row
assert row["detail"].startswith("docs/STATE.md is over the guard:"), row
assert "top section(s): 1. Release Bloat Section:" in row["detail"], row
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e '.schema_version == "1" and .exit_code == 1 and .ok == false and (.checks[] | select(.scope == "state-freshness") | .status == "STALE(bloat: irreducible)" and (.detail | contains("top section(s): 1. Release Bloat Section:")))' >/dev/null && json_ok=1
    else
        json_ok=1
    fi
    scenario_check "$json_ok" "d3 --json STALE contract failed: $OUT"

    # Combined commit staleness (+25) + irreducible bloat -> STALE(bloat: irreducible+25).
    i=1
    while [[ "$i" -le 25 ]]; do
        printf 'n%s\n' "$i" >> "$root/notes.txt"
        git -C "$root" add notes.txt
        git -C "$root" commit -qm "d3 stale $i"
        i=$((i + 1))
    done
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible+25)\tdocs/STATE.md: 9 lines (guard 12), 115 tok (guard 100), 25 commits since its last update (guard 25) - over: tokens 115 > 100; 0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): 1. Release Bloat Section: 102 tok (89.1%, 5 lines), 3. Active Working Set: 8 tok (7.2%, 2 lines), (preamble): 4 tok (3.7%, 2 lines)\tRefresh docs/STATE.md with pk:checkpoint. No archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval'

    # Also test eligible line bloat >100% alone and combined with +25 staleness.
    cat > "$root/docs/STATE.md" <<'EOF'
# Project State
## 2. Milestone & Task Progress
- [x] t1
- [x] t2
- [x] t3
- [x] t4
- [x] t5
- [x] t6
- [x] t7
- [x] t8
- [x] t9
- [x] t10
- [x] t11
EOF
    commit_fixture "$root" 'd3 line bloat eligible'
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible)'
    want_contains 'lines 13 > 12'
    want_contains '11 archivable entry(ies) in 1 contiguous block(s) under the checkpoint rollover contract; top section(s): 2. Milestone & Task Progress: 33 tok (89.3%, 12 lines), (preamble): 4 tok (10.7%, 1 line)'

    i=1
    while [[ "$i" -le 25 ]]; do
        printf 'e%s\n' "$i" >> "$root/notes.txt"
        git -C "$root" add notes.txt
        git -C "$root" commit -qm "d3 eligible stale $i"
        i=$((i + 1))
    done
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: eligible+25)\tdocs/STATE.md: 13 lines (guard 12), 37 tok (guard 100), 25 commits since its last update (guard 25) - over: lines 13 > 12; 11 archivable entry(ies) in 1 contiguous block(s) under the checkpoint rollover contract; top section(s): 2. Milestone & Task Progress: 33 tok (89.3%, 12 lines), (preamble): 4 tok (10.7%, 1 line)\tRefresh docs/STATE.md with pk:checkpoint. Archive eligible entries to docs/STATE-ARCHIVE.md (pk:checkpoint archival flow; re-measure afterward - if still over guard with 0 eligible, use bounded Section 1 compaction)'
}

# D4 (#935): unavailable Git history across <90%, 90%, 100%, and >100%.
d4() {
    local root
    root="$(make_healthy d4 balanced)"
    printf 'state-guard: lines=500 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    # Note: make_healthy leaves docs/STATE.md uncommitted, so Git history is unavailable.
    printf '# Tracker\n## 1. Summary Section\n- short\n' > "$root/docs/STATE.md"
    pad_state_to_tokens "$root/docs/STATE.md" 89
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tSKIP(staleness unverified)\twithin the size guard (4 lines, 89 tok); docs/STATE.md has no readable commit history\tCommit docs/STATE.md or run pk:doctor inside a git repository with history'
    want_not_contains 'top section(s):'

    printf '# Tracker\n## 1. Summary Section\n- short\n' > "$root/docs/STATE.md"
    pad_state_to_tokens "$root/docs/STATE.md" 90
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)\tnear guard: tokens=90 guard=100 headroom=10; lines=4 guard=500 headroom=496; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Summary Section: 87 tok (97.2%, 3 lines), (preamble): 3 tok (2.8%, 1 line); run pk:checkpoint before the guard is exceeded\tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'

    printf '# Tracker\n## 1. Summary Section\n- short\n' > "$root/docs/STATE.md"
    pad_state_to_tokens "$root/docs/STATE.md" 100
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)\tnear guard: tokens=100 guard=100 headroom=0; lines=4 guard=500 headroom=496; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Summary Section: 97 tok (97.5%, 3 lines), (preamble): 3 tok (2.5%, 1 line); run pk:checkpoint before the guard is exceeded\tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'

    printf '# Tracker\n## 1. Summary Section\n- short\n' > "$root/docs/STATE.md"
    pad_state_to_tokens "$root/docs/STATE.md" 105
    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)\tdocs/STATE.md is over the guard: tokens 105 > 100; 0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): 1. Summary Section: 102 tok (97.6%, 3 lines), (preamble): 3 tok (2.4%, 1 line); commit history was unavailable for the staleness half\tNo archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval'
}

# D5 (#935): edge cases (special/control chars U+000C & U+001B in headings,
# inline comments, unterminated EOF, preamble-only STATE.md, TSV+JSON safety, and absent STATE.md).
d5() {
    local root json_ok
    root="$(make_healthy d5 balanced)"
    printf 'state-guard: lines=500 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    local d5_hdr_bytes d5_pad
    printf '## 1. Heading "Quoted" & Back\\Slash\tTab\fForm\033Esc <!-- ignore me -->\n' > "$root/docs/STATE.md"
    d5_hdr_bytes="$(wc -c < "$root/docs/STATE.md" | tr -d '[:space:]')"
    d5_pad=$((366 - d5_hdr_bytes))
    awk -v n="$d5_pad" 'BEGIN { for (i = 0; i < n; i++) printf "a"; }' >> "$root/docs/STATE.md"

    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)\tnear guard: tokens=92 guard=100 headroom=8; lines=2 guard=500 headroom=498; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Heading "Quoted" & Back\\Slash Tab Form Esc: 92 tok (100.0%, 2 lines); run pk:checkpoint before the guard is exceeded\tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'
    want_not_contains $'\f'
    want_not_contains $'\033'
    want_not_contains 'ignore me'

    run_doctor "$root" --json
    want_status 0
    json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
row = next(c for c in d["checks"] if c["scope"] == "state-freshness")
assert row["status"] == "WARN(near guard)", row
assert "1. Heading \"Quoted\" & Back\\Slash Tab Form Esc: 92 tok (100.0%, 2 lines)" in row["detail"], row
assert "ignore me" not in row["detail"], row
assert "\f" not in row["detail"] and "\x1b" not in row["detail"], row
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e '.checks[] | select(.scope == "state-freshness") | .status == "WARN(near guard)" and (.detail | contains("1. Heading \"Quoted\" & Back\\Slash Tab Form Esc: 92 tok (100.0%, 2 lines)")) and ((.detail | contains("ignore me")) | not)' >/dev/null && json_ok=1
    else
        json_ok=1
    fi
    scenario_check "$json_ok" "d5 --json special heading failed: $OUT"

    # Embedded NUL byte in heading matches PowerShell normalization (U+0000 -> space),
    # produces valid JSON, emits zero command-substitution null-byte warnings, and preserves UTF-8 + raw bytes.
    local d5_nul_bytes d5_nul_pad
    printf '## 1. Null\000Split — UTF8\n' > "$root/docs/STATE.md"
    d5_nul_bytes="$(wc -c < "$root/docs/STATE.md" | tr -d '[:space:]')"
    d5_nul_pad=$((366 - d5_nul_bytes))
    awk -v n="$d5_nul_pad" 'BEGIN { for (i = 0; i < n; i++) printf "a"; }' >> "$root/docs/STATE.md"

    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)\tnear guard: tokens=92 guard=100 headroom=8; lines=2 guard=500 headroom=498; commit staleness unverified (git history unavailable); 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Null Split — UTF8: 92 tok (100.0%, 2 lines); run pk:checkpoint before the guard is exceeded\tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'
    want_not_contains 'ignored null byte'
    want_not_contains 'warning:'

    run_doctor "$root" --json
    want_status 0
    json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
row = next(c for c in d["checks"] if c["scope"] == "state-freshness")
assert row["status"] == "WARN(near guard)", row
assert "top section(s): 1. Null Split \u2014 UTF8: 92 tok (100.0%, 2 lines)" in row["detail"], row
assert "\x00" not in row["detail"], row
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e '.checks[] | select(.scope == "state-freshness") | .status == "WARN(near guard)" and (.detail | contains("1. Null Split — UTF8: 92 tok (100.0%, 2 lines)"))' >/dev/null && json_ok=1
    else
        json_ok=1
    fi
    scenario_check "$json_ok" "d5 --json NUL heading failed: $OUT"

    # Preamble-only oversized STATE.md with zero ## headings.
    printf 'Unsectioned narrative text\n' > "$root/docs/STATE.md"
    pad_state_to_tokens "$root/docs/STATE.md" 95
    run_doctor "$root"
    want_status 0
    want_contains 'top section(s): (preamble): 95 tok (100.0%,'

    # Missing docs/STATE.md degrades safely.
    rm -f "$root/docs/STATE.md"
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tSKIP(no STATE.md)'
}

# D6 (#935): read-only non-mutation check across WARN and STALE runs.
d6() {
    local root b_state b_prof a_state a_prof
    root="$(make_healthy d6 balanced)"
    printf 'state-guard: lines=500 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    printf '## 1. Summary\n' > "$root/docs/STATE.md"
    pad_state_to_tokens "$root/docs/STATE.md" 95
    commit_fixture "$root" 'd6 baseline'
    b_state="$(sha256sum "$root/docs/STATE.md" | awk '{print $1}')"
    b_prof="$(sha256sum "$root/PROMPTKIT.md" | awk '{print $1}')"

    run_doctor "$root"
    want_status 0
    want_contains 'WARN(near guard)'
    run_doctor "$root" --json
    want_status 0

    a_state="$(sha256sum "$root/docs/STATE.md" | awk '{print $1}')"
    a_prof="$(sha256sum "$root/PROMPTKIT.md" | awk '{print $1}')"
    scenario_check "$([[ "$b_state" == "$a_state" && "$b_prof" == "$a_prof" ]] && printf 1 || printf 0)" 'd6 modified docs/STATE.md or PROMPTKIT.md'
}

# D7 (#935): duplicate headings, deterministic tie-breaking (bytes DESC -> lines DESC
# -> appearance ASC), raw-byte reconciliation across >3 sections, and exact parity.
d7() {
    local root bytes_total
    root="$(make_healthy d7 balanced)"
    printf 'state-guard: lines=500 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    cat > "$root/docs/STATE.md" <<'EOF'
# Tracker
## 1. Duplicate Section
- l1 aaa
- l2 bbb
- pad ccccccccccccccccccccccccccccccccccccccccccccccc
## 1. Duplicate Section
- second duplicate line dddddddddddddddddddddddddd
- third eeeeeeeeeeee
## 2. Tie Alpha
- equal bytes test line 1111111111111111111111111111111111111111111
## 3. Tie Beta!
- equal bytes test line 2222222222222222222222222222222222222222222
EOF
    bytes_total="$(wc -c < "$root/docs/STATE.md" | tr -d '[:space:]')"
    scenario_check "$([[ "$bytes_total" -eq 370 ]] && printf 1 || printf 0)" "d7 fixture bytes=$bytes_total, expected 370 (10+96+96+84+84)"
    commit_fixture "$root" 'd7 ties and duplicates'
    run_doctor "$root"
    want_status 0
    want_contains $'state-freshness\tWARN(near guard)\tnear guard: tokens=93 guard=100 headroom=7; lines=12 guard=500 headroom=488; 0 commits since docs/STATE.md last changed; 0 archivable entry(ies) in 0 contiguous block(s); top section(s): 1. Duplicate Section: 24 tok (25.9%, 4 lines), 1. Duplicate Section: 24 tok (25.9%, 3 lines), 2. Tie Alpha: 21 tok (22.7%, 2 lines); run pk:checkpoint before the guard is exceeded\tNo archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'
    want_not_contains '3. Tie Beta!'
}

# D8 (#935): CommonMark 0-3 space fence indentation vs 4-space/tab indented code,
# and comment-only headings masking hidden comments as (untitled).
d8() {
    local root bytes_total json_ok
    root="$(make_healthy d8 balanced)"
    printf 'state-guard: lines=500 tokens=100 commits=25\n' >> "$root/PROMPTKIT.md"
    cat > "$root/docs/STATE.md" <<'EOF'
# Tracker
## A - Indented Code
    ~~~
	```
## B - After Indented Code
- bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
- b2
## C - Real 3-Space Fence
   ~~~
## 97. Fake Three Space Fenced
    ~~~
## 96. Fake Still Inside Fence
   ~~~
## <!-- hidden secret -->
- cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc
- cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc
EOF
    bytes_total="$(wc -c < "$root/docs/STATE.md" | tr -d '[:space:]')"
    scenario_check "$([[ "$bytes_total" -eq 447 ]] && printf 1 || printf 0)" "d8 fixture bytes=$bytes_total, expected 447"
    commit_fixture "$root" 'd8 fence indent and comment heading'

    run_doctor "$root"
    want_status 1
    want_contains $'state-freshness\tSTALE(bloat: irreducible)\tdocs/STATE.md is over the guard: tokens 112 > 100 (16 lines / 112 tok; 0 commits since its last update; 0 archivable entry(ies) in 0 contiguous block(s) under the checkpoint rollover contract; top section(s): (untitled): 52 tok (46.5%, 3 lines), C - Real 3-Space Fence: 28 tok (24.6%, 6 lines), B - After Indented Code: 21 tok (19.0%, 3 lines))\tNo archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval'
    want_not_contains '97. Fake Three Space Fenced'
    want_not_contains '96. Fake Still Inside Fence'
    want_not_contains 'hidden'
    want_not_contains 'secret'

    run_doctor "$root" --json
    want_status 1
    json_ok=0
    if command -v python3 >/dev/null 2>&1; then
        printf '%s' "$OUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
row = next(c for c in d["checks"] if c["scope"] == "state-freshness")
assert row["status"] == "STALE(bloat: irreducible)", row
assert "top section(s): (untitled): 52 tok (46.5%, 3 lines), C - Real 3-Space Fence: 28 tok (24.6%, 6 lines), B - After Indented Code: 21 tok (19.0%, 3 lines)" in row["detail"], row
assert "hidden" not in row["detail"] and "secret" not in row["detail"], row
' && json_ok=1
    elif command -v jq >/dev/null 2>&1; then
        printf '%s' "$OUT" | jq -e '.checks[] | select(.scope == "state-freshness") | .status == "STALE(bloat: irreducible)" and (.detail | contains("(untitled): 52 tok (46.5%, 3 lines)")) and ((.detail | contains("hidden")) | not)' >/dev/null && json_ok=1
    else
        json_ok=1
    fi
    scenario_check "$json_ok" "d8 --json fence/comment test failed: $OUT"
}

run_cases=(
    's1|S1 healthy Balanced install -> all OK, exit 0'
    's2|S2 stale engine + ignored path + diverged projection -> exit 1'
    's3|S3 intentional ignore alone -> IGNORED, exit 0'
    's4|S4 no handoff and no Task Record -> docs-drift SKIP'
    's5|S5 Lite install -> no MISSING for Balanced-only'
    's6|S6 unexpected git status -> INCOMPLETE, exit 1'
    's7|S7 host file missing the block -> MISSING'
    's8|S8 absent PROMPTKIT.md -> exit 2'
    's9|S9 --fix re-emits the missing block'
    's10|S10 default run is read-only (tree unchanged)'
    'n1|N1 nested engine STALE(+1) against its own origin/main + engine ignore'
    'n2|N2 --fix renders <engine_relpath>/workflows/... and path exists'
    'n3|N3 docs-drift reports coverage: DIVERGED(n/N), SKIP, PARTIAL(n/N)'
    'n20|N20 docs-drift coverage N/N -> OK, missing/placeholder -> PARTIAL + strict fail, 10/10 divergence -> DIVERGED'
    'n21|N21 early docs-drift SKIP paths name coverage=0/10'
    'n4|N4 deleted AGENTS.md -> MISSING, exit 1'
    'n5|N5 engine outside project root -> kit-dir ignore SKIP, no phantom OK'
    'n6|N6 engine strictly ahead of origin/main -> version OK, exit 0'
    'n7|N7 engine genuinely diverged from origin/main -> version DIVERGED, exit 1'
    's11|S11 cline directory-form install -> host OK'
    's12|S12 cursor mdc-only install -> host OK'
    's13|S13 template-prose Task ID -> clean docs-drift SKIP'
    's14|S14 canonical-but-missing Task ID -> truthful not-found path'
    's15|S15 angle-token record prose still compared -> DIVERGED(Next Action)'
    'p1|P1 completed intake with resolvable record -> provenance OK'
    'p2|P2 complete without intake-record -> non-fatal advisory'
    'p3|P3 placeholder intake-record -> non-fatal advisory'
    'p4|P4 nonexistent intake-record -> MISSING, exit 1'
    'p5|P5 parent-traversal intake-record -> INCOMPLETE, exit 1'
    'p6|P6 absolute intake-record -> INCOMPLETE, exit 1'
    'p7|P7 non-complete intake statuses -> SKIP, never OK'
    'p8|P8 Windows-separator intake-record -> OK on both twins'
    'p9|P9 trailing spaces on intake-status -> OK'
    'p10|P10 trailing spaces on intake-record -> OK'
    'p11|P11 trailing tabs on intake-record -> OK'
    'p12|P12 parent-directory symlink escape -> INCOMPLETE, exit 1'
    'p13|P13 final-file symlink escape -> INCOMPLETE, exit 1'
    'p14|P14 in-root final-file symlink -> OK'
    'p15|P15 in-root parent-directory symlink -> OK'
    'p16|P16 dangling in-root link -> MISSING, exit 1'
    'p17|P17 link with missing target directory -> INCOMPLETE, exit 1'
    'p18|P18 scaffold placeholder intake-status -> SKIP, exit 0'
    'p19|P19 unreadable PROMPTKIT.md -> exit 2 prerequisite'
    'p20|P20 inaccessible docs/specs -> MISSING, exit 1'
    'p21|P21 overlong record component -> MISSING, exit 1'
    'p22|P22 single-backtick wrapping -> OK'
    'p23|P23 double-backtick wrapping -> MISSING, exit 1'
    'p24|P24 trailing-separator record -> OK'
    'p25|P25 unreadable record file -> MISSING, exit 1'
    'n8|N8 gitlink registration -> MISSING(.gitmodules) without mapping, OK with'
    'n9|N9 populated 3A + unlabeled Task Record -> INCOMPLETE(no comparable labels)'
    'n10|N10 absent 3A section -> docs-drift SKIP'
    'n11|N11 branch level with upstream -> branch-freshness OK'
    'n12|N12 branch strictly ahead -> branch-freshness OK'
    'n13|N13 branch strictly behind -> STALE(+1), exit 1'
    'n14|N14 branch diverged -> STALE(+1) naming divergence, exit 1'
    'n15|N15 detached HEAD -> SKIP(detached), exit 0'
    'n16|N16 no configured upstream -> SKIP(no-upstream), exit 0'
    'n17|N17 oversized Section 8 -> STALE(bloat: eligible)'
    'n18|N18 oversized Section 1 only -> STALE(bloat: irreducible)'
    'n19|N19 post-compaction STATE.md -> state-freshness OK'
    's16|S16 STATE.md over the size guard -> STALE(bloat: irreducible), exit 1'
    's17|S17 STATE.md stale against HEAD -> STALE(+3), exit 1'
    's18|S18 fresh committed STATE.md -> state-freshness OK, exit 0'
    's19|S19 state-guard: off -> SKIP(guard off), exit 0'
    'w1|W1 5,399/6,000 tokens (89%) -> OK, exit 0'
    'w2|W2 5,400/6,000 tokens (90%) -> WARN(near guard) with exact triplets'
    'w3|W3 5,940/6,000 tokens (99%) -> WARN(near guard)'
    'w4|W4 6,000/6,000 tokens (100%) -> WARN(near guard), headroom 0, not STALE'
    'w5|W5 6,001/6,000 tokens (101%) -> STALE(bloat: irreducible), exit 1'
    'w6|W6 449/500 lines (89%) -> OK, exit 0'
    'w7|W7 450/500 lines (90%) -> WARN(near guard) with exact triplets'
    'w8|W8 500/500 lines (100%) -> WARN(near guard), headroom 0, not STALE'
    'w9|W9 501/500 lines (101%) -> STALE(bloat: irreducible), exit 1'
    'w10|W10 near guard without git history -> WARN, staleness unverified, exit 0'
    'w11|W11 below 90% without git history -> SKIP(staleness unverified)'
    'w12|W12 near band + commit staleness -> STALE(+3), exit 1'
    'w13|W13 over guard + commit staleness -> STALE(bloat: irreducible+3), exit 1'
    'w14|W14 WARN advisory in normal/strict/release/json, read-only SHA-256'
    'w15|W15 state-guard off and disabled -> SKIP(guard off), no warning'
    'w16|W16 450/500 lines + over-token guard -> STALE(bloat), no WARN'
    'h1|H1 dangling symlinked host file -> INCOMPLETE, zero writes'
    'h2|H2 symlinked host file escape -> INCOMPLETE, target unchanged'
    'h3|H3 in-root symlinked host file -> INCOMPLETE, no write-through'
    'h4|H4 symlinked parent directory -> INCOMPLETE, zero writes'
    'h5|H5 unusable engine path -> MISSING, host file untouched'
    'n22|N22 all host stamps audited: stale and diverged secondary hosts'
    'n23|N23 declared split GEMINI.md -> AGENTS SKIP, GEMINI OK'
    'n24|N24 declared split with stale GEMINI stamp -> STALE, exit 1'
    'n25|N25 24,000-byte host-cap split -> AGENTS SKIP, GEMINI OK'
    'n26|N26 declared split with duplicate blocks -> DIVERGED'
    'n27|N27 host block without Engine stamp -> INCOMPLETE'
    'n28|N28 undeclared duplicate GEMINI.md block -> AGENTS DIVERGED'
    'n29|N29 empty Engine SHA -> INCOMPLETE'
    'n30|N30 symlinked GEMINI.md -> no intentional-split SKIP'
    'n31|N31 --fix refuses unqualified GEMINI split -> AGENTS unchanged'
    'n32|N32 Engine line outside the managed block is ignored'
    'n33|N33 dual Cursor files both current -> both OK'
    'n34|N34 stale modern Cursor file -> STALE, .cursorrules OK'
    'n35|N35 unresolvable modern Cursor stamp -> DIVERGED'
    'r1|R1 clean release -> MATCH, read-only, valid --release --json'
    'r2|R2 stale README/STATE/release-note owner -> STALE, exit 1'
    'r3|R3 package.json version mismatch -> STALE, exit 1'
    'r4|R4 local git tag mismatch -> STALE, exit 1'
    'r5|R5 asset hash mismatch -> STALE, exit 1'
    'r6|R6 no-upstream fallback to remote default + missing remote default fail-closed'
    'r7|R7 offline / missing gh / unauth gh -> UNAVAILABLE, exit 1'
    'r8|R8 courier install in --release -> manifest-hash-verified or PARTIAL fail-closed'
    'r9|R9 missing manifest / missing JSON parser -> INCOMPLETE, exit 1'
    'r10|R10 #885 fail-closed PARTIAL on docs-drift preserved under --release'
    'r11|R11 --fix combined with --release rejected exit 2, zero writes'
    'r12|R12 GitHub release tag mismatch -> STALE, exit 1'
    'r13|R13 annotated GitHub tag dereference MATCH + tag-ref error handling'
    'r14|R14 remote tag commit mismatch with target_commitish=main -> STALE, exit 1'
    'r15|R15 courier install missing Engine stamp -> courier_install=true, fail-closed exit 1'
    'r16|R16 VERSION leading-v normalization -> v1.2.3 MATCH, v9.9.9 STALE'
    'r17|R17 stale visible README Shipped line behind a fresh block -> STALE naming README + old value'
    'r18|R18 mandatory README omitted from status_owners -> STALE with OWNER_MISSING'
    'r19|R19 stale CHECKLIST visible line -> STALE; historical note + STATE-ARCHIVE stay MATCH'
    'r20|R20 waived gate -> distinct WAIVED row, never a pass'
    'r21|R21 --release --offline runs local checks, skips gh, exits 1; env offline needs --release, env alone stays normal'
    'r22|R22 stage lines + elapsed ms in human/--json, gh status, no duplicate calls'
    'r23|R23 slow gh is killed at PK_DOCTOR_GH_TIMEOUT -> stage-specific UNAVAILABLE, no hang'
    'r24|R24 malformed gh JSON -> stage-specific UNAVAILABLE'
    'r25|R25 forced watchdog fallback bounds slow gh, kills descendants, leaves no process behind; fast gh clean'
    'r26|R26 courier engine.json identity -> OK valid (normal/release/json), MISSING, INCOMPLETE malformed, DIVERGED tampered; provenance-only wording'
    'k1|K1 #926 Section 2 checked vs unchecked, comments, and code fences'
    'k2|K2 #926 Section 5 canonical - [x]/- [X] vs legacy/not-resolved prose and comments/fences'
    'k3|K3 #926 Section 8 9/10/11 boundary + invalid Gregorian dates and internal whitespace'
    'k4|K4 #926 Section 8 same-date tie-breaking proven via [ACTIVE] placement'
    'k5|K5 #926 Section 8 unsorted dates + interspersed eligible -> separate contiguous blocks'
    'k6|K6 #926 Section 8 [ACTIVE] lifecycle: multiple active, stale preservation, close removal, loose prose'
    'k7|K7 #926 Section 9 exact 30d/31d boundary, leap years, year 0001 min-date, suffix/malformed parity'
    'k8|K8 #926 Section 9 independent date anchor from Section 8'
    'k9|K9 #926 Mixed eligible and ineligible across Sections 2, 5, 8, and 9'
    'k10|K10 #926/#835 Archival eligibility insufficient to restore guard -> eligible then irreducible'
    'k11|K11 #926 Structural table-row validation, escaped-pipe parity, and comment-contained pipes'
    'k12|K12 #926 Comment state machine, non-manufacturing markers/dates/[ACTIVE], and fence isolation'
    'd1|D1 #935 90% near-guard custom headings, 0 archivable, verified Git history, fence/comment isolation'
    'd2|D2 #935 Exact 100% CRLF + UTF-8 multibyte, >0 archivable, --strict and --json schema compatibility'
    'd3|D3 #935 >100% irreducible token and eligible line bloat with Git history and --json compatibility'
    'd4|D4 #935 Unavailable Git history across <90%, 90%, 100%, and >100%'
    'd5|D5 #935 Special-character headings, unterminated EOF, preamble-only, JSON escaping, and absent STATE.md'
    'd6|D6 #935 Read-only non-mutation across normal and --json runs'
    'd7|D7 #935 Duplicate headings, deterministic tie-breaking, raw-byte reconciliation, and exact parity'
    'd8|D8 #935 Fence indentation boundaries (0-3 spaces vs 4-space/tab) and comment-only headings (untitled)'
)

TEMPLATE_KIT="$TMP/_template_kit"
mkdir -p "$TEMPLATE_KIT/docs/tasks" "$TEMPLATE_KIT/.opencode" "$TEMPLATE_KIT/.github"
printf 'profile: balanced\n' > "$TEMPLATE_KIT/PROMPTKIT.md"
install_engine "$TEMPLATE_KIT"
init_engine_repo "$TEMPLATE_KIT"
git -C "$TEMPLATE_KIT" init -q

worker_count="${PROMPTKIT_DOCTOR_JOBS:-4}"
if ! [[ "$worker_count" =~ ^[0-9]+$ ]] || [[ "$worker_count" -lt 1 ]]; then
    worker_count=4
fi
total_cases="${#run_cases[@]}"
results_dir="$TMP/_results"
mkdir -p "$results_dir"

if [[ "$worker_count" -le 1 ]]; then
    i=0
    while [[ "$i" -lt "$total_cases" ]]; do
        entry="${run_cases[$i]}"
        fn="${entry%%|*}"
        label="${entry#*|}"
        begin
        "$fn"
        report "$label"
        i=$((i + 1))
    done
else
    pids=()
    w=0
    while [[ "$w" -lt "$worker_count" ]]; do
        (
            i="$w"
            base_tmp="$TMP"
            while [[ "$i" -lt "$total_cases" ]]; do
                entry="${run_cases[$i]}"
                fn="${entry%%|*}"
                label="${entry#*|}"
                TMP="$base_tmp/_case_$i"
                mkdir -p "$TMP"
                PASS=0
                FAIL=0
                SKIPPED=0
                begin
                {
                    "$fn"
                    report "$label"
                } > "$results_dir/$i.out" 2>&1
                printf '%s %s %s\n' "$PASS" "$FAIL" "$SKIPPED" > "$results_dir/$i.st"
                i=$((i + worker_count))
            done
        ) &
        pids+=("$!")
        w=$((w + 1))
    done
    for pid in "${pids[@]}"; do
        wait "$pid" || true
    done
    i=0
    while [[ "$i" -lt "$total_cases" ]]; do
        if [[ -f "$results_dir/$i.out" ]]; then
            cat "$results_dir/$i.out"
        fi
        if [[ -f "$results_dir/$i.st" ]]; then
            read -r c_pass c_fail c_skip < "$results_dir/$i.st"
            PASS=$((PASS + c_pass))
            FAIL=$((FAIL + c_fail))
            SKIPPED=$((SKIPPED + c_skip))
        else
            printf 'FAIL: missing worker result for case %s\n' "$i"
            FAIL=$((FAIL + 1))
        fi
        i=$((i + 1))
    done
fi

printf 'Passed: %s | Failed: %s | Skipped: %s\n' "$PASS" "$FAIL" "$SKIPPED"
[[ "$FAIL" -eq 0 ]] || exit 1
exit 0
