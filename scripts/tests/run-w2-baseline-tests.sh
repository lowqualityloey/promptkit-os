#!/usr/bin/env bash
# Fixture and parity tests for the W2.1a offline baseline engine.
# Run from repository root: bash scripts/tests/run-w2-baseline-tests.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
FIXTURES="$REPO_ROOT/scripts/tests/fixtures/w2-baseline"
BASH_WRAPPER="$REPO_ROOT/scripts/measure-w2-baseline.sh"
PS_WRAPPER="$REPO_ROOT/scripts/measure-w2-baseline.ps1"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0
ok() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
notok() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); }

expect_contains() {
    local name="$1" haystack="$2" needle="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        ok "$name"
    else
        notok "$name (missing: $needle)"
        printf '%s\n' "$haystack" | tail -8 | sed 's/^/    /'
    fi
}

expect_not_contains() {
    local name="$1" haystack="$2" needle="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        ok "$name"
    else
        notok "$name (unexpected: $needle)"
    fi
}

expect_rc() {
    local name="$1" got="$2" want="$3"
    if [[ "$got" -eq "$want" ]]; then ok "$name"; else notok "$name (rc=$got want=$want)"; fi
}

line() {
    local pattern="$1" text="$2"
    printf '%s\n' "$text" | grep -F "$pattern" | head -1
}

field() {
    local name="$1" line="$2"
    printf '%s\n' "$line" | tr '|' '\n' | sed -n "s/^${name}=//p" | head -1
}

git_fixture() {
    local dir="$1"
    git -C "$dir" init -q -b main
    git -C "$dir" config user.email fixture@example.test
    git -C "$dir" config user.name Fixture
    git -C "$dir" config commit.gpgsign false
}

commit_all() {
    local dir="$1" message="$2"
    git -C "$dir" add -A
    git -C "$dir" commit -q -m "$message"
}

echo "🧪 W2.1a Baseline Fixture & Parity Tests"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# ---------------------------------------------------------------------------
# Shared mini repository and corpus checks.
# ---------------------------------------------------------------------------
MINI="$TMP_DIR/mini"
cp -R "$FIXTURES/mini-repo" "$MINI"
git_fixture "$MINI"
commit_all "$MINI" "fixture: seed mini repo"

out=$(bash "$BASH_WRAPPER" corpus --repo "$MINI" --rev HEAD 2>&1); rc=$?
expect_rc "corpus mini repo exits 0" "$rc" 0
expect_contains "corpus separates task and scope records" "$out" "CORPUS_TOTAL|task_records=3|scope_change_records=1|"
expect_contains "corpus reports L2 stats" "$out" "CORPUS_STAT|group=level=L2|metric=proxy_tokens|n=1|"
expect_contains "corpus reports L3 stats" "$out" "CORPUS_STAT|group=level=L3|metric=proxy_tokens|n=1|"
expect_contains "corpus reports historical schema split" "$out" "CORPUS_STAT|group=schema=historical|metric=proxy_tokens|n=1|"
expect_contains "corpus reports current schema split" "$out" "CORPUS_STAT|group=schema=current|metric=proxy_tokens|n=2|"
expect_contains "corpus reports completion split" "$out" "CORPUS_STAT|group=completion=completed|metric=proxy_tokens|n=2|"
expect_contains "corpus reports L2 Lite cross-classification" "$out" "CORPUS_STAT|group=level=L2|form=Lite|metric=proxy_tokens|n=1|"
expect_contains "corpus reports scope change stats" "$out" "CORPUS_STAT|group=scope_change|metric=proxy_tokens|n=1|"
expect_contains "corpus crosstab includes scope-compatible categories" "$out" "CORPUS_CROSSTAB|level=L2|form=Lite|schema=current|completion=completed|n=1|"
expect_contains "corpus reports field summary" "$out" "FIELD_SUMMARY|records=3|required_labels=41|"
expect_contains "corpus marks unavailable benefits UNMEASURED" "$out" "ENGINEERING_UNMEASURED|metric=time_saved|status=not-measured|"
expect_not_contains "corpus has no NaN stats" "$out" "NaN"
expect_not_contains "corpus has no undefined stats" "$out" "undefined"

out=$(bash "$BASH_WRAPPER" corpus --repo "$MINI" --rev HEAD --strict 2>&1); rc=$?
expect_rc "corpus strict non-pinned exits 0" "$rc" 0
expect_contains "corpus strict non-pinned is structural" "$out" "STRICT|scope=corpus|status=PASS|mode=structural|"

# Raw committed bytes stay separate from CR-stripped normalized bytes.
CRLF="$TMP_DIR/crlf"
mkdir -p "$CRLF/docs/tasks"
git_fixture "$CRLF"
printf '# CRLF fixture\r\n\r\n- **Record Form**: Lite\r\n- **Completion State**: Completed\r\n' > "$CRLF/docs/tasks/TASK-2026-01-01-crlf.md"
commit_all "$CRLF" "fixture: crlf record"
out=$(bash "$BASH_WRAPPER" corpus --repo "$CRLF" --rev HEAD 2>&1); rc=$?
expect_rc "CRLF corpus exits 0" "$rc" 0
total_line=$(line "CORPUS_TOTAL|" "$out")
raw_bytes=$(field raw_bytes "$total_line")
norm_bytes=$(field normalized_bytes "$total_line")
proxy_tokens=$(field proxy_tokens "$total_line")
if [[ -n "$raw_bytes" && -n "$norm_bytes" && "$raw_bytes" -gt "$norm_bytes" && "$proxy_tokens" -eq $(( (norm_bytes + 2) / 4 )) ]]; then
    ok "raw bytes are preserved separately and proxy tokens use normalized bytes"
else
    notok "raw/normalized/proxy convention mismatch (raw=$raw_bytes norm=$norm_bytes proxy=$proxy_tokens)"
fi

# ---------------------------------------------------------------------------
# Lifecycle fixture: creation, bundled, dedicated, unrelated, ambiguous,
# direct commit, unsupported merge, and shallow history.
# ---------------------------------------------------------------------------
LIFE="$TMP_DIR/life"
cp -R "$FIXTURES/mini-repo" "$LIFE"
git_fixture "$LIFE"
commit_all "$LIFE" "fixture: seed lifecycle repo"

git -C "$LIFE" checkout -q -b pr-101
printf '# Delta\n\n- **Completion State**: Completed\n' > "$LIFE/docs/tasks/TASK-2026-01-10-delta.md"
printf 'code 101\n' > "$LIFE/src-101.txt"
commit_all "$LIFE" "feat: add delta fixture (#101)"
git -C "$LIFE" checkout -q main
git -C "$LIFE" merge --no-ff -q -m "Merge pull request #101 from fixture/pr-101" pr-101

git -C "$LIFE" checkout -q -b pr-102
printf '\n- bundled line\n' >> "$LIFE/docs/tasks/TASK-2026-01-10-delta.md"
printf 'code 102\n' > "$LIFE/src-102.txt"
commit_all "$LIFE" "feat: bundled update (#102)"
git -C "$LIFE" checkout -q main
git -C "$LIFE" merge --no-ff -q -m "Merge pull request #102 from fixture/pr-102" pr-102

git -C "$LIFE" checkout -q -b pr-103
printf '\n- dedicated line\n' >> "$LIFE/docs/tasks/TASK-2026-01-10-delta.md"
commit_all "$LIFE" "docs: dedicated reconciliation (#103)"
git -C "$LIFE" checkout -q main
git -C "$LIFE" merge --no-ff -q -m "Merge pull request #103 from fixture/pr-103" pr-103

git -C "$LIFE" checkout -q -b pr-104
printf '# Epsilon\n\n- **Completion State**: Completed\n' > "$LIFE/docs/tasks/TASK-2026-01-11-epsilon.md"
printf '\n- unrelated edit in alpha\n' >> "$LIFE/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$LIFE" "docs: create epsilon and edit alpha (#104)"
git -C "$LIFE" checkout -q main
git -C "$LIFE" merge --no-ff -q -m "Merge pull request #104 from fixture/pr-104" pr-104

git -C "$LIFE" checkout -q -b pr-105
git -C "$LIFE" rm -q docs/tasks/TASK-2026-01-01-alpha.md
commit_all "$LIFE" "docs: remove alpha record (#105)"
git -C "$LIFE" checkout -q main
git -C "$LIFE" merge --no-ff -q -m "Merge pull request #105 from fixture/pr-105" pr-105

printf '\n- direct edit in beta\n' >> "$LIFE/docs/tasks/TASK-2026-01-02-beta.md"
commit_all "$LIFE" "direct: edit beta record"

git -C "$LIFE" checkout -q -b tmp-merge
printf 'tmp\n' > "$LIFE/tmp-merge.txt"
commit_all "$LIFE" "chore: tmp merge content"
git -C "$LIFE" checkout -q main
git -C "$LIFE" merge --no-ff -q -m "Merge branch 'fixture/tmp-merge' into main" tmp-merge

out=$(bash "$BASH_WRAPPER" lifecycle --repo "$LIFE" --rev HEAD 2>&1); rc=$?
expect_rc "lifecycle fixture exits 0" "$rc" 0
expect_contains "lifecycle reports full available history" "$out" "HISTORY|shallow=false|first_parent_commits_available="
expect_contains "lifecycle identifies initial creation PR" "$out" "PR|number=101|"
expect_contains "PR101 is implementation with record creation" "$out" "kind=implementation_with_record_creation|commits=1|files=2|non_record_files=1|record_files=1|record_additions=1|record_updates=0"
expect_contains "PR102 is bundled update" "$out" "PR|number=102|"
expect_contains "PR102 has bundled record update" "$out" "kind=mixed_with_record_update|commits=1|files=2|non_record_files=1|record_files=1|record_additions=0|record_updates=1"
expect_contains "PR103 is dedicated reconciliation" "$out" "PR|number=103|"
expect_contains "PR103 changes only the primary record" "$out" "kind=dedicated_reconciliation|commits=1|files=1|non_record_files=0|record_files=1|record_additions=0|record_updates=1"
expect_contains "lifecycle totals separate all record categories" "$out" "LIFECYCLE_TOTAL|history_scope=full-available-history|all_prs=5|all_branch_commits=5|prs_with_record_changes=5|record_change_events=6|initial_creation=2|bundled_updates=1|dedicated_reconciliation_events=1|unrelated_record_edits=1|ambiguous_associations=1|dedicated_reconciliation_prs=1|implementation_record_prs=2|record_events_unattributed_prs=0|unsupported_merge_no_pr_subject=1|unsupported_merge_octopus=0|unsupported_direct_commits_with_record_changes=1|unsupported_nested_branch_merges=0"
expect_contains "lifecycle explicitly flags unsupported merge topology" "$out" "TOPOLOGY|unsupported_merge|"
expect_contains "lifecycle explicitly flags direct record commit" "$out" "TOPOLOGY|direct_commit_record_change|"
expect_contains "lifecycle marks human messages and interruptions UNMEASURED" "$out" "INTERACTION_UNMEASURED|metric=approval_interruptions|status=not-measured|"
expect_contains "lifecycle labels PR commit span as calendar time" "$out" "first_commit_to_merge_label=calendar-span-not-active-labor"
expect_contains "lifecycle W1 sample is measured separately" "$out" "SAMPLE|w1.2-w1.5|prs=0|commits=0|"

SHALLOW="$TMP_DIR/shallow"
git clone -q --depth 1 "file://$LIFE" "$SHALLOW"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$SHALLOW" --rev HEAD 2>&1); rc=$?
expect_rc "lifecycle shallow clone still exits 0" "$rc" 0
expect_contains "lifecycle explicitly reports shallow history" "$out" "HISTORY|shallow=true|"
expect_contains "lifecycle marks shallow aggregate scope" "$out" "history_scope=available-shallow-history"
expect_contains "lifecycle labels boundary roots as shallow cut points" "$out" "boundary roots are shallow cut points, not genuine nested merges"

# Attribution regression: main independently adds an unrelated file after the
# PR branch was cut and before a Task-Record-only reconciliation PR merges.
# Landed PR file scope must be first-parent-to-merge, so the unrelated
# main-side file must not be attributed to the PR, and the PR must remain
# dedicated reconciliation.
ATTR="$TMP_DIR/attr"
cp -R "$FIXTURES/mini-repo" "$ATTR"
git_fixture "$ATTR"
commit_all "$ATTR" "fixture: seed attribution repo"
git -C "$ATTR" checkout -q -b pr-101
printf '\n- dedicated reconciliation line\n' >> "$ATTR/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$ATTR" "docs: dedicated reconciliation for alpha (#101)"
git -C "$ATTR" checkout -q main
echo "unrelated main work" > "$ATTR/unrelated-main.txt"
commit_all "$ATTR" "chore: unrelated main-side file"
git -C "$ATTR" merge --no-ff -q -m "Merge pull request #101 from fixture/pr-101" pr-101
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$ATTR" --rev HEAD 2>&1); rc=$?
expect_rc "attribution regression exits 0" "$rc" 0
expect_contains "attribution regression keeps record-only PR dedicated" "$out" "PR|number=101|"
expect_contains "attribution regression PR is dedicated reconciliation with one record file" "$out" "kind=dedicated_reconciliation|commits=1|files=1|non_record_files=0|record_files=1|record_additions=0|record_updates=1"
expect_not_contains "attribution regression does not misattribute main-side file" "$out" "unrelated-main.txt"
expect_contains "attribution regression totals stay record-only" "$out" "LIFECYCLE_TOTAL|history_scope=full-available-history|all_prs=1|all_branch_commits=1|prs_with_record_changes=1|record_change_events=1|initial_creation=0|bundled_updates=0|dedicated_reconciliation_events=1|unrelated_record_edits=0|ambiguous_associations=0|dedicated_reconciliation_prs=1|implementation_record_prs=0"

# Canonical Task Record detection fixtures: a non-canonical basename under
# docs/tasks/ and a canonical-name file inside a nested example repository
# must both be excluded; the three canonical mini-repo records are the only
# positive matches.
out=$(bash "$BASH_WRAPPER" corpus --repo "$MINI" --rev HEAD 2>&1)
expect_contains "corpus excludes non-canonical and nested fixtures" "$out" "CORPUS_TOTAL|task_records=3|scope_change_records=1|"
expect_not_contains "corpus never counts the non-canonical fixture name" "$out" "TASK-not-canonical-fixture-name"
expect_not_contains "corpus never counts the nested example record" "$out" "TASK-2026-01-01-nested"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$ATTR" --rev HEAD 2>&1)
expect_not_contains "lifecycle never counts the non-canonical fixture name" "$out" "TASK-not-canonical-fixture-name"
expect_not_contains "lifecycle never counts the nested example record" "$out" "TASK-2026-01-01-nested"

# Shallow-preservation regression: the SAME merge topology cloned three ways.
# Complete clone: complete, incomplete counter 0.
# Depth-five clone whose shallow boundary sits older than the PR branch
# commit (outside p1..p2): the relevant branch history is fully present, so
# the PR stays complete with incomplete counter 0 even though the repository
# is shallow.
# Depth-two clone with missing ancestry: unavailable, incomplete counter 1,
# visible PR and landed Task Record file retained.
# A genuine truncated boundary (boundary ancestor of the measured history)
# remains disclosed.
DEEP_SRC="$TMP_DIR/deep-src"
cp -R "$FIXTURES/mini-repo" "$DEEP_SRC"
git_fixture "$DEEP_SRC"
commit_all "$DEEP_SRC" "fixture: seed deep repo"
for i in 1 2 3; do
    echo "w$i" > "$DEEP_SRC/w$i.txt"
    commit_all "$DEEP_SRC" "chore: w$i"
done
git -C "$DEEP_SRC" checkout -q -b older-branch
echo "older work" > "$DEEP_SRC/older.txt"
commit_all "$DEEP_SRC" "chore: older branch work"
git -C "$DEEP_SRC" checkout -q main
git -C "$DEEP_SRC" merge --no-ff -q -m "Merge branch 'older-branch'" older-branch
git -C "$DEEP_SRC" checkout -q -b pr-101
printf '\n- dedicated reconciliation line\n' >> "$DEEP_SRC/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$DEEP_SRC" "docs: dedicated reconciliation for alpha (#101)"
git -C "$DEEP_SRC" checkout -q main
git -C "$DEEP_SRC" merge --no-ff -q -m "Merge pull request #101 from fixture/pr-101" pr-101
deep_url="file://$DEEP_SRC"
for spec in "complete:full" "depth5:5" "depth2:2"; do
    clone_name="${spec%%:*}"; depth="${spec##*:}"
    clone_dir="$TMP_DIR/three-clone-$clone_name"
    if [ "$depth" = "full" ]; then
        git clone -q "$deep_url" "$clone_dir"
    else
        git clone -q --depth "$depth" "$deep_url" "$clone_dir"
    fi
    out=$(bash "$BASH_WRAPPER" lifecycle --repo "$clone_dir" --rev HEAD 2>&1); rc=$?
    expect_rc "three-clone $clone_name lifecycle exits 0" "$rc" 0
    total=$(line "LIFECYCLE_TOTAL|" "$out")
    incomplete=$(field branch_measurements_incomplete "$total")
    if [ "$clone_name" = "complete" ]; then
        expect_contains "three-clone complete reports full history" "$out" "HISTORY|shallow=false|"
        expect_contains "three-clone complete counts the PR" "$out" "PR|number=101|"
        expect_contains "three-clone complete branch history is complete" "$out" "branch_history=complete|"
        expect_rc "three-clone complete incomplete counter is 0" "${incomplete:-x}" 0
    elif [ "$clone_name" = "depth5" ]; then
        # Boundary older than the PR branch commit: relevant history present.
        expect_contains "three-clone depth-five reports shallow repository" "$out" "HISTORY|shallow=true|"
        expect_contains "three-clone depth-five still counts the PR" "$out" "PR|number=101|"
        expect_contains "three-clone depth-five boundary below branch stays complete" "$out" "branch_history=complete|"
        expect_not_contains "three-clone depth-five emits no shallow-cut disclosure" "$out" "branch_measurement_incomplete"
        expect_rc "three-clone depth-five incomplete counter is 0" "${incomplete:-x}" 0
    else
        expect_contains "three-clone depth-two reports shallow repository" "$out" "HISTORY|shallow=true|"
        expect_contains "three-clone depth-two still counts the visible merge" "$out" "PR|number=101|"
        expect_contains "three-clone depth-two keeps the landed Task Record file" "$out" "record_files=1"
        expect_contains "three-clone depth-two discloses missing branch ancestry" "$out" "TOPOLOGY|branch_measurement_incomplete|pr=101|"
        expect_contains "three-clone depth-two branch history is unavailable" "$out" "branch_history=unavailable|"
        expect_rc "three-clone depth-two incomplete counter is exactly 1" "${incomplete:-x}" 1
        expect_contains "three-clone depth-two keeps landed PR count at 1" "$out" "all_prs=1|"
        expect_contains "three-clone depth-two keeps record PR count at 1" "$out" "prs_with_record_changes=1|"
        expect_contains "three-clone depth-two discloses unattributed record events honestly" "$out" "record_events_unattributed_prs=1|"
    fi
done
# Genuine truncated boundary: depth-two on the short PR-only history puts the
# boundary on the PR branch commit, genuinely truncating branch history.
TRUNC_SRC="$TMP_DIR/trunc-src"
cp -R "$FIXTURES/mini-repo" "$TRUNC_SRC"
git_fixture "$TRUNC_SRC"
commit_all "$TRUNC_SRC" "fixture: seed trunc repo"
git -C "$TRUNC_SRC" checkout -q -b pr-102
printf '\n- dedicated reconciliation line\n' >> "$TRUNC_SRC/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$TRUNC_SRC" "docs: dedicated reconciliation for alpha (#102)"
git -C "$TRUNC_SRC" checkout -q main
git -C "$TRUNC_SRC" merge --no-ff -q -m "Merge pull request #102 from fixture/pr-102" pr-102
TRUNC="$TMP_DIR/trunc-shallow"
git clone -q --depth 2 "file://$TRUNC_SRC" "$TRUNC"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$TRUNC" --rev HEAD 2>&1); rc=$?
expect_rc "truncated-boundary lifecycle exits 0" "$rc" 0
expect_contains "truncated-boundary still counts the visible merge" "$out" "PR|number=102|"
trunc_total=$(line "LIFECYCLE_TOTAL|" "$out")
trunc_incomplete=$(field branch_measurements_incomplete "$trunc_total")
expect_rc "truncated-boundary discloses the truncation" "${trunc_incomplete:-x}" 1
expect_not_contains "truncated-boundary never counts a boundary root as a nested merge" "$out" "unsupported_nested_branch_merges=1"

# False-incomplete regression: complete history where a feature branch
# commits, main advances independently, main is merged into the feature
# branch, then the feature branch is merged into main. The available merge
# base must be recognized and the complete ancestry must NOT be marked
# incomplete.
SYNC="$TMP_DIR/sync"
mkdir -p "$SYNC/docs/tasks"
git_fixture "$SYNC"
printf '# Sync fixture\n' > "$SYNC/README.md"
commit_all "$SYNC" "fixture: seed sync repo"
git -C "$SYNC" checkout -q -b feature
printf 'feature work\n' > "$SYNC/feature.txt"
commit_all "$SYNC" "feat: feature work"
git -C "$SYNC" checkout -q main
printf 'main work\n' > "$SYNC/main-side.txt"
commit_all "$SYNC" "chore: main advances"
git -C "$SYNC" checkout -q feature
git -C "$SYNC" merge -q --no-edit main
git -C "$SYNC" checkout -q main
git -C "$SYNC" merge --no-ff -q -m "Merge pull request #1 from fixture/feature" feature
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$SYNC" --rev HEAD 2>&1); rc=$?
expect_rc "synced-branch lifecycle exits 0" "$rc" 0
expect_contains "synced-branch reports full history" "$out" "HISTORY|shallow=false|"
sync_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_contains "synced-branch counts the PR" "$out" "all_prs=1|"
sync_incomplete=$(field branch_measurements_incomplete "$sync_total")
expect_rc "synced-branch ancestry is not falsely marked incomplete" "${sync_incomplete:-x}" 0
expect_not_contains "synced-branch emits no incomplete-branch disclosure" "$out" "branch_measurement_incomplete"

# Inside/outside-target parity: the identical shallow target must classify
# identically whether measured from inside the repository or from outside.
# (Depth-5 above is shared-ancestry complete; this proves CWD independence.)
out_inside=$(cd "$TMP_DIR/three-clone-depth5" && bash "$BASH_WRAPPER" lifecycle --repo . --rev HEAD 2>&1)
expect_contains "depth-five from inside target still counts the PR" "$out_inside" "PR|number=101|"
expect_contains "depth-five from inside target stays complete" "$out_inside" "branch_history=complete|"
expect_not_contains "depth-five from inside target emits no false shallow-cut" "$out_inside" "branch_measurement_incomplete"
out_outside=$(cd /tmp && bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/three-clone-depth5" --rev HEAD 2>&1)
if [ "$out_inside" = "$out_outside" ]; then
    ok "depth-five inside/outside-target outputs identical"
else
    notok "depth-five inside/outside-target outputs differ"
fi

# Genuine branch-exclusive truncation: a deeper PR branch cut at the boundary
# leaves the branch commits below the cut unmeasurable while the landed scope
# stays complete.
EXCL_SRC="$TMP_DIR/excl-src"
cp -R "$FIXTURES/mini-repo" "$EXCL_SRC"
git_fixture "$EXCL_SRC"
commit_all "$EXCL_SRC" "fixture: seed exclusive repo"
git -C "$EXCL_SRC" checkout -q -b pr-201
printf 'branch file 1\n' > "$EXCL_SRC/branch-1.txt"
commit_all "$EXCL_SRC" "feat: branch work 1 (#201)"
printf 'branch file 2\n' > "$EXCL_SRC/branch-2.txt"
commit_all "$EXCL_SRC" "feat: branch work 2 (#201)"
printf '\n- dedicated reconciliation line\n' >> "$EXCL_SRC/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$EXCL_SRC" "docs: dedicated reconciliation for alpha (#201)"
git -C "$EXCL_SRC" checkout -q main
git -C "$EXCL_SRC" merge --no-ff -q -m "Merge pull request #201 from fixture/pr-201" pr-201
EXCL="$TMP_DIR/excl-shallow"
git clone -q --depth 2 "file://$EXCL_SRC" "$EXCL"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$EXCL" --rev HEAD 2>&1); rc=$?
expect_rc "branch-exclusive truncation exits 0" "$rc" 0
expect_contains "branch-exclusive truncation retains landed PR" "$out" "PR|number=201|"
expect_contains "branch-exclusive truncation retains landed record file" "$out" "record_files=1"
excl_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_rc "branch-exclusive truncation discloses incomplete measurement" "$(field branch_measurements_incomplete "$excl_total")" 1
expect_contains "branch-exclusive truncation marks boundary root unattributable" "$out" "branch_commits_unattributable=1"

# Available merge base different from the first parent in a complete clone:
# a synced branch (main merged into the feature branch) whose merge base sits
# inside the second-parent chain, not equal to p1. The available base must be
# recognized and complete ancestry never marked incomplete.
SYNC2="$TMP_DIR/sync2"
mkdir -p "$SYNC2/docs/tasks"
git_fixture "$SYNC2"
printf '# Sync2 fixture\n' > "$SYNC2/README.md"
commit_all "$SYNC2" "fixture: seed sync2 repo"
git -C "$SYNC2" checkout -q -b feature
printf 'feature work\n' > "$SYNC2/feature.txt"
commit_all "$SYNC2" "feat: feature work"
git -C "$SYNC2" checkout -q main
printf 'main work\n' > "$SYNC2/main-side.txt"
commit_all "$SYNC2" "chore: main advances"
git -C "$SYNC2" checkout -q feature
git -C "$SYNC2" merge -q --no-edit main
git -C "$SYNC2" checkout -q main
printf 'post-sync main work\n' > "$SYNC2/post-sync.txt"
commit_all "$SYNC2" "chore: post-sync main work"
git -C "$SYNC2" merge --no-ff -q -m "Merge pull request #1 from fixture/feature" feature
sync2_base=$(git -C "$SYNC2" merge-base HEAD^1 HEAD^2)
sync2_p1=$(git -C "$SYNC2" rev-parse HEAD^1)
if [ "$sync2_base" != "$sync2_p1" ]; then
    ok "sync2 merge base differs from first parent (base=${sync2_base:0:8} p1=${sync2_p1:0:8})"
else
    notok "sync2 topology did not produce base != p1"
fi
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$SYNC2" --rev HEAD 2>&1); rc=$?
expect_rc "sync2 lifecycle exits 0" "$rc" 0
sync2_total=$(line "LIFECYCLE_TOTAL|" "$out")
sync2_incomplete=$(field branch_measurements_incomplete "$sync2_total")
expect_rc "sync2 ancestry is not falsely marked incomplete" "${sync2_incomplete:-x}" 0
expect_not_contains "sync2 emits no incomplete-branch disclosure" "$out" "branch_measurement_incomplete"

# Linked-worktree path resolution: a worktree of the shallow clone must read
# the shallow metadata of its own git dir, resolving the target-relative path
# without crashing or silently inferring complete history.
WT_LINK="$TMP_DIR/wt-link"
git -C "$TMP_DIR/three-clone-depth2" worktree add -q "$WT_LINK" HEAD 2>/dev/null
if [ -d "$WT_LINK" ]; then
    out=$(bash "$BASH_WRAPPER" lifecycle --repo "$WT_LINK" --rev HEAD 2>&1); rc=$?
    expect_rc "linked-worktree lifecycle exits 0" "$rc" 0
    expect_contains "linked-worktree retains the visible merge" "$out" "PR|number=101|"
    expect_contains "linked-worktree discloses unavailable branch ancestry" "$out" "branch_history=unavailable|"
else
    notok "linked-worktree creation failed"
fi

# Unreadable boundary metadata fails explicitly: a shallow repository whose
# shallow file cannot be read must never be silently treated as complete
# history. (Simulated by a directory where a regular file is expected.)
UNREAD="$TMP_DIR/unreadable-meta"
git clone -q --depth 5 "file://$DEEP_SRC" "$UNREAD"
SHALLOW_PATH=$(git -C "$UNREAD" rev-parse --path-format=absolute --git-path shallow)
if [ -f "$SHALLOW_PATH" ]; then
    # Make the boundary metadata unreadable. Git itself reads the shallow file
    # for traversal and is-shallow detection, so the failure surfaces
    # explicitly (exit 2 with a W2_ERROR diagnostic) rather than the engine
    # silently inferring complete history. Either the shallow-metadata error
    # or a git traversal error is an acceptable explicit failure; silently
    # succeeding is not.
    chmod 000 "$SHALLOW_PATH"
    out=$(bash "$BASH_WRAPPER" lifecycle --repo "$UNREAD" --rev HEAD 2>&1); rc=$?
    expect_rc "unreadable shallow metadata fails explicitly (exit 2)" "$rc" 2
    if [[ "$out" == *"W2_ERROR|SHALLOW_METADATA_UNREADABLE|"* || "$out" == *"W2_ERROR|GIT_FAILED|"* ]]; then
        ok "unreadable shallow metadata names an explicit error"
    else
        notok "unreadable shallow metadata produced no explicit W2_ERROR"
    fi
    chmod 644 "$SHALLOW_PATH"
else
    notok "unreadable-meta fixture: no shallow file to disturb"
fi

# ---------------------------------------------------------------------------
# Boundary-measured-history regression fixtures. The measured PR branch
# history is p1..p2; a shallow boundary outside that range (unrelated
# main-side commits) never truncates the PR, while a boundary inside it does.
# Each topology is compared complete vs shallow on the same source.
# ---------------------------------------------------------------------------
build_unrelated_main_src() {
    local dir="$1"
    mkdir -p "$dir/docs/tasks"
    git_fixture "$dir"
    printf '# Seed\n' > "$dir/README.md"
    printf '# Alpha\n\n- **Completion State**: Completed\n' > "$dir/docs/tasks/TASK-2026-01-01-alpha.md"
    commit_all "$dir" "fixture: seed unrelated-main repo"
    git -C "$dir" checkout -q -b feature
    printf '\n- feature reconciliation line\n' >> "$dir/docs/tasks/TASK-2026-01-01-alpha.md"
    commit_all "$dir" "docs: feature record update (#101)"
    git -C "$dir" checkout -q main
    git -C "$dir" checkout -q -b unrelated
    local i
    for i in 1 2 3 4 5 6 7; do
        echo "unrelated $i" > "$dir/unrelated-$i.txt"
        commit_all "$dir" "chore: unrelated $i"
    done
    git -C "$dir" checkout -q main
    git -C "$dir" merge --no-ff -q -m "Merge branch 'unrelated'" unrelated
    git -C "$dir" merge --no-ff -q -m "Merge pull request #101 from fixture/feature" feature
}

# 1. Unrelated main-side truncation with available base: the seven unrelated
# commits land on main before the feature PR, so at depths 4 and 5 the shallow
# boundaries sit on unrelated main-side ancestry outside p1..p2. The feature
# history is complete and the merge base is available: the PR must stay
# complete, matching the complete-clone classification.
UM_SRC="$TMP_DIR/unrelated-main-src"
build_unrelated_main_src "$UM_SRC"
um_url="file://$UM_SRC"
for spec in "full:complete" "4:shallow" "5:shallow"; do
    depth="${spec%%:*}"; label="${spec##*:}"
    clone="$TMP_DIR/unrelated-main-$label-$depth"
    if [ "$depth" = "full" ]; then
        git clone -q "$um_url" "$clone"
    else
        git clone -q --depth "$depth" "$um_url" "$clone"
    fi
    out=$(bash "$BASH_WRAPPER" lifecycle --repo "$clone" --rev HEAD 2>&1); rc=$?
    expect_rc "unrelated-main $label(depth-$depth) lifecycle exits 0" "$rc" 0
    expect_contains "unrelated-main $label(depth-$depth) counts the feature PR" "$out" "PR|number=101|"
    expect_contains "unrelated-main $label(depth-$depth) feature history stays complete" "$out" "branch_history=complete|"
    um_total=$(line "LIFECYCLE_TOTAL|" "$out")
    expect_rc "unrelated-main $label(depth-$depth) incomplete counter is 0" "$(field branch_measurements_incomplete "$um_total")" 0
    expect_not_contains "unrelated-main $label(depth-$depth) emits no false shallow-cut" "$out" "branch_measurement_incomplete"
done

# 2/3. Genuine feature-side truncation with available base vs complete
# comparison: a two-commit feature branch where the shallow cut lands inside
# the feature branch history (boundary member of p1..p2, not of p1). Depth 5
# keeps the whole feature history (complete); a depth that cuts the feature
# branch below its first commit discloses the truncation while retaining the
# landed PR.
FS_SRC="$TMP_DIR/feature-cut-src"
mkdir -p "$FS_SRC/docs/tasks"
git_fixture "$FS_SRC"
printf '# Seed\n' > "$FS_SRC/README.md"
printf '# Alpha\n\n- **Completion State**: Completed\n' > "$FS_SRC/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$FS_SRC" "fixture: seed feature-cut repo"
for i in 1 2 3; do
    echo "u$i" > "$FS_SRC/u$i.txt"
    commit_all "$FS_SRC" "chore: u$i"
done
git -C "$FS_SRC" checkout -q -b feature
echo "f1" > "$FS_SRC/f1.txt"
commit_all "$FS_SRC" "feat: f1 (#101)"
printf '\n- feature reconciliation line\n' >> "$FS_SRC/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$FS_SRC" "docs: f2 (#101)"
git -C "$FS_SRC" checkout -q main
git -C "$FS_SRC" merge --no-ff -q -m "Merge pull request #101 from fixture/feature" feature
fs_url="file://$FS_SRC"
# Complete clone: the reference classification.
git clone -q "$fs_url" "$TMP_DIR/feature-cut-complete"
fs_complete=$(bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/feature-cut-complete" --rev HEAD 2>&1)
expect_contains "feature-cut complete stays complete" "$fs_complete" "branch_history=complete|"
# Depth 5 retains the complete feature history (7-commit topology): complete.
git clone -q --depth 5 "$fs_url" "$TMP_DIR/feature-cut-d5"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/feature-cut-d5" --rev HEAD 2>&1); rc=$?
expect_rc "feature-cut depth-five lifecycle exits 0" "$rc" 0
expect_contains "feature-cut depth-five feature history stays complete" "$out" "branch_history=complete|"
fs5_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_rc "feature-cut depth-five incomplete counter is 0" "$(field branch_measurements_incomplete "$fs5_total")" 0
# Depth 4 of this linear topology is deterministic: the boundary lands below
# the feature branch's first commit while the merge base stays available, so
# the PR must classify complete with incomplete counter 0.
git clone -q --depth 4 "$fs_url" "$TMP_DIR/feature-cut-d4"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/feature-cut-d4" --rev HEAD 2>&1); rc=$?
expect_rc "feature-cut depth-four lifecycle exits 0" "$rc" 0
expect_contains "feature-cut depth-four retains the landed PR" "$out" "PR|number=101|"
expect_contains "feature-cut depth-four retains the landed record file" "$out" "record_files=1"
fs4_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_contains "feature-cut depth-four stays complete" "$out" "branch_history=complete|"
expect_rc "feature-cut depth-four incomplete counter is 0" "$(field branch_measurements_incomplete "$fs4_total")" 0
expect_not_contains "feature-cut depth-four emits no shallow-cut disclosure" "$out" "branch_measurement_incomplete"

# Synced-branch genuine truncation with available base: the reviewer
# topology. A feature branch synced with main (main merged into the feature
# branch with --no-ff) gives p2 a second ancestry path to the merge base
# while its first-parent feature history can still be truncated by a shallow
# cut inside the feature commits. Complete: 7 branch commits, complete.
# Depth 5 and 4: base available, truncated first-parent history, shallow-cut
# disclosed. Depth 2: base unavailable, disclosed with the landed PR
# retained.
SYNC_SRC="$TMP_DIR/synced-cut-src"
mkdir -p "$SYNC_SRC/docs/tasks"
git_fixture "$SYNC_SRC"
printf '# Seed\n' > "$SYNC_SRC/README.md"
commit_all "$SYNC_SRC" "chore: seed 1"
for i in 2 3 4 5; do
    echo "s$i" > "$SYNC_SRC/s$i.txt"
    commit_all "$SYNC_SRC" "chore: seed $i"
done
printf '# Task Record: Alpha\n\n- **Completion State**: In Progress\n' > "$SYNC_SRC/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$SYNC_SRC" "docs: add alpha task record"
git -C "$SYNC_SRC" checkout -q -b feature
for i in 1 2 3 4 5; do
    echo "f$i" > "$SYNC_SRC/f$i.txt"
    commit_all "$SYNC_SRC" "feat: feature $i"
done
printf '\n- **Completion State**: Completed\n' >> "$SYNC_SRC/docs/tasks/TASK-2026-01-01-alpha.md"
commit_all "$SYNC_SRC" "docs: complete alpha task record"
git -C "$SYNC_SRC" checkout -q main
echo "independent" > "$SYNC_SRC/indep.txt"
commit_all "$SYNC_SRC" "chore: independent main commit"
git -C "$SYNC_SRC" checkout -q feature
git -C "$SYNC_SRC" merge --no-ff -q -m "sync main into feature" main
git -C "$SYNC_SRC" checkout -q main
git -C "$SYNC_SRC" merge --no-ff -q -m "Merge pull request #101 from fixture/feature" feature
sync_url="file://$SYNC_SRC"
# Complete clone: 7 branch commits, complete.
git clone -q "$sync_url" "$TMP_DIR/synced-cut-complete"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/synced-cut-complete" --rev HEAD 2>&1); rc=$?
expect_rc "synced-cut complete lifecycle exits 0" "$rc" 0
expect_contains "synced-cut complete counts 7 branch commits" "$out" "PR|number=101|"
sync_complete_pr=$(line "PR|number=101|" "$out")
expect_rc "synced-cut complete has 7 branch commits" "$(field commits "$sync_complete_pr")" 7
expect_contains "synced-cut complete stays complete" "$out" "branch_history=complete|"
sync_complete_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_rc "synced-cut complete incomplete counter is 0" "$(field branch_measurements_incomplete "$sync_complete_total")" 0
# Depth 5: base available, 4 branch commits visible, first-parent feature
# history truncated: shallow-cut disclosed.
git clone -q --depth 5 "$sync_url" "$TMP_DIR/synced-cut-d5"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/synced-cut-d5" --rev HEAD 2>&1); rc=$?
expect_rc "synced-cut depth-five lifecycle exits 0" "$rc" 0
expect_contains "synced-cut depth-five retains the landed PR" "$out" "PR|number=101|"
sync_d5_pr=$(line "PR|number=101|" "$out")
expect_rc "synced-cut depth-five has 4 branch commits" "$(field commits "$sync_d5_pr")" 4
expect_contains "synced-cut depth-five discloses the feature-side truncation" "$out" "branch_history=shallow-cut|"
expect_contains "synced-cut depth-five names the truncating boundary" "$out" "reason=shallow-boundary-truncates-branch-history"
sync_d5_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_rc "synced-cut depth-five incomplete counter is exactly 1" "$(field branch_measurements_incomplete "$sync_d5_total")" 1
# Depth 4: same topology one commit deeper cut.
git clone -q --depth 4 "$sync_url" "$TMP_DIR/synced-cut-d4"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/synced-cut-d4" --rev HEAD 2>&1); rc=$?
expect_rc "synced-cut depth-four lifecycle exits 0" "$rc" 0
expect_contains "synced-cut depth-four retains the landed PR" "$out" "PR|number=101|"
sync_d4_pr=$(line "PR|number=101|" "$out")
expect_rc "synced-cut depth-four has 3 branch commits" "$(field commits "$sync_d4_pr")" 3
expect_contains "synced-cut depth-four discloses the feature-side truncation" "$out" "branch_history=shallow-cut|"
sync_d4_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_rc "synced-cut depth-four incomplete counter is exactly 1" "$(field branch_measurements_incomplete "$sync_d4_total")" 1
# Depth 2: base unavailable, 1 branch commit, disclosed with PR retained.
git clone -q --depth 2 "$sync_url" "$TMP_DIR/synced-cut-d2"
out=$(bash "$BASH_WRAPPER" lifecycle --repo "$TMP_DIR/synced-cut-d2" --rev HEAD 2>&1); rc=$?
expect_rc "synced-cut depth-two lifecycle exits 0" "$rc" 0
expect_contains "synced-cut depth-two retains the landed PR" "$out" "PR|number=101|"
sync_d2_total=$(line "LIFECYCLE_TOTAL|" "$out")
expect_rc "synced-cut depth-two incomplete counter is exactly 1" "$(field branch_measurements_incomplete "$sync_d2_total")" 1
expect_contains "synced-cut depth-two discloses unavailable ancestry" "$out" "branch_history=unavailable|"

# ---------------------------------------------------------------------------
# Read-chain fixture.
# ---------------------------------------------------------------------------
BAL_BYTES=$(tr -d '\r' < "$FIXTURES/mini-repo/templates/agent-directive-template.md" | wc -c | tr -d ' ')
LITE_BYTES=$(tr -d '\r' < "$FIXTURES/mini-repo/templates/agent-directive-lite-template.md" | wc -c | tr -d ' ')

out=$(bash "$BASH_WRAPPER" read-chain --repo "$MINI" --rev HEAD --tokenizer off --strict 2>&1); rc=$?
expect_rc "read-chain fixture exits 0" "$rc" 0
expect_contains "read-chain selects median L2 Lite record" "$out" "READ_CHAIN_SAMPLE|chain=L2-pr|level=L2|selection=median-completed-Lite-median-proxy-tokens|path=docs/tasks/TASK-2026-01-01-alpha.md|"
expect_contains "read-chain selects median L3 Full record" "$out" "READ_CHAIN_SAMPLE|chain=L3-release|level=L3|selection=median-completed-Full-median-proxy-tokens|path=docs/tasks/TASK-2026-01-02-beta.md|"
expect_contains "read-chain keeps observed telemetry separate and UNMEASURED" "$out" "READ_CHAIN_OBSERVED|category=observed-host-telemetry|status=UNMEASURED|"
expect_contains "read-chain tokenizer-off emits UNMEASURED category" "$out" "TOKENIZER_UNMEASURED|status=UNMEASURED|reason=disabled-by-flag"
expect_contains "read-chain L0 balanced equals directive normalized bytes" "$out" "READ_CHAIN|chain=L0-direct|level=L0|scenario=direct|profile=balanced|view=minimal|events=1|full_file_events=1|excerpt_events=0|mandatory_events=1|conditional_events=0|absent_edges=0|cumulative_bytes=${BAL_BYTES}|unique_bytes=${BAL_BYTES}|repeated_bytes=0|"
expect_contains "read-chain L0 lite equals lite directive normalized bytes" "$out" "READ_CHAIN|chain=L0-direct|level=L0|scenario=direct|profile=lite|view=minimal|events=1|full_file_events=1|excerpt_events=0|mandatory_events=1|conditional_events=0|absent_edges=0|cumulative_bytes=${LITE_BYTES}|unique_bytes=${LITE_BYTES}|repeated_bytes=0|"
l2_min=$(line "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=balanced|view=minimal|" "$out")
l2_def=$(line "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=balanced|view=default|" "$out")
l2_ext=$(line "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=balanced|view=extended|" "$out")
if [[ -n "$l2_min" && -n "$l2_def" && -n "$l2_ext" ]]; then
    if (( $(field cumulative_bytes "$l2_def") > $(field cumulative_bytes "$l2_min") && $(field cumulative_bytes "$l2_ext") > $(field cumulative_bytes "$l2_def") )); then
        ok "read-chain apertures grow cumulative bytes minimal < default < extended"
    else
        notok "read-chain cumulative order did not grow"
    fi
    if (( $(field repeated_bytes "$l2_ext") > 0 && $(field unique_bytes "$l2_ext") < $(field cumulative_bytes "$l2_ext") )); then
        ok "read-chain extended view reports repeated overlap separately from unique bytes"
    else
        notok "read-chain extended view should expose repeated overlap"
    fi
    if (( $(field mandatory_bytes "$l2_def") > 0 && $(field conditional_bytes "$l2_def") > 0 && $(field ceremony_context_bytes "$l2_def") > $(field task_payload_bytes "$l2_def") )); then
        ok "read-chain separates mandatory/conditional and ceremony/task payload bytes"
    else
        notok "read-chain mandatory/conditional/payload separation failed"
    fi
    if (( $(field full_file_events "$l2_def") > 0 && $(field excerpt_events "$l2_def") > 0 )); then
        ok "read-chain separates full-file reads from targeted excerpts"
    else
        notok "read-chain should report both full-file and excerpt events"
    fi
else
    notok "read-chain L2 balanced views missing"
fi

out=$(bash "$BASH_WRAPPER" read-chain --repo "$MINI" --rev HEAD --profile lite --tokenizer auto --strict 2>&1); rc=$?
expect_rc "read-chain optional tokenizer run exits 0" "$rc" 0
if [[ "$out" == *"TOKENIZER_PROVENANCE|status=measured|"* && "$out" == *"TOKENIZER_VIEW|"* ]] || [[ "$out" == *"TOKENIZER_UNMEASURED|status=UNMEASURED|"* ]]; then
    ok "read-chain optional tokenizer preserves static/tokenizer separation"
else
    notok "read-chain tokenizer auto must emit measured or UNMEASURED category"
fi
expect_contains "read-chain --profile lite only emits lite rows" "$out" "READ_CHAIN|chain=L2-pr|level=L2|scenario=pull-request|profile=lite|view=minimal|"
expect_not_contains "read-chain --profile lite excludes balanced rows" "$out" "profile=balanced|view=default|"

MISSING="$TMP_DIR/missing-read"
cp -R "$FIXTURES/mini-repo" "$MISSING"
git_fixture "$MISSING"
rm "$MISSING/workflows/fix.md"
commit_all "$MISSING" "fixture: remove mandatory fix workflow"
out=$(bash "$BASH_WRAPPER" read-chain --repo "$MISSING" --rev HEAD --tokenizer off 2>&1); rc=$?
expect_rc "read-chain missing mandatory file fails closed" "$rc" 2
expect_contains "read-chain missing mandatory file names error" "$out" "W2_ERROR|MISSING_REQUIRED_READ_CHAIN_FILE|"
out=$(bash "$BASH_WRAPPER" read-chain --repo "$MINI" --rev HEAD --profile nope 2>&1); rc=$?
expect_rc "read-chain bad profile exits 2" "$rc" 2
expect_contains "read-chain bad profile names error" "$out" "W2_ERROR|BAD_ARGS|"

# ---------------------------------------------------------------------------
# Session fixtures.
# ---------------------------------------------------------------------------
out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/basic/session.jsonl" --label basic 2>&1); rc=$?
expect_rc "session basic exits 0" "$rc" 0
expect_contains "session basic parses usage and counts user input separately" "$out" "SESSION|label=basic|model=fixture-model|usage_rows=1|agent_response_steps=2|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|user_input_events=1|input_tokens=10|output_tokens=5|thinking_tokens=2|cache_read_tokens=3|total_tokens_reported=15|coverage_note=usage_rows_are_measured_subtotals_not_complete_totals|user_input_note=user-input-events-not-approval-interruptions"
expect_contains "session basic computes read bytes unique and repeated" "$out" "SESSION_READS|label=basic|read_events=4|full_file_reads=2|excerpt_reads=2|full_file_bytes=200|excerpt_bytes=100|cumulative_read_bytes=300|unique_read_bytes=200|repeated_read_bytes=100|distinct_paths=2|reread_path_calls=2|unmeasured_reads=0|unique_bytes_definition=exact-read-unit-uniqueness-sum-distinct-path-access-start-end-units-not-content-union"
expect_contains "session basic classifies state reads" "$out" "SESSION_READ_CLASS|label=basic|class=state|reads=3|full_reads=2|excerpt_reads=1|bytes=260|unmeasured_reads=0"
expect_contains "session basic classifies workflow reads" "$out" "SESSION_READ_CLASS|label=basic|class=workflow|reads=1|full_reads=0|excerpt_reads=1|bytes=40|unmeasured_reads=0"
expect_contains "session basic labels observed aggregate as historical fixture" "$out" "note=historical-fixture-captures-are-not-W2.1b-real-work-baseline"
# Permanent aggregate-coverage regression: the basic fixture has exactly two
# eligible responses, one usage-bearing response, so its aggregate coverage
# must be partial, with the observed subtotal preserved and the incomplete
# session never reported as fully measured.
expect_contains "session basic aggregate coverage is partial" "$out" "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|coverage=partial|"
expect_contains "session basic aggregate carries coverage categories" "$out" "OBSERVED_AGGREGATE|sessions=1|usage_rows=1|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|usage_coverage=partial|"

out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/no-usage/session.jsonl" --label no-usage 2>&1); rc=$?
expect_rc "session no-usage exits 0" "$rc" 0
expect_contains "session no-usage leaves token fields UNMEASURED" "$out" "SESSION|label=no-usage|model=fixture-model|usage_rows=0|agent_response_steps=0|eligible_responses=0|usage_bearing_responses=0|responses_missing_usage=0|user_input_events=1|input_tokens=UNMEASURED|output_tokens=UNMEASURED|thinking_tokens=UNMEASURED|cache_read_tokens=UNMEASURED|total_tokens_reported=UNMEASURED|"
expect_contains "session no-usage emits explicit unmeasured telemetry line" "$out" "SESSION_UNMEASURED|label=no-usage|field=host_token_usage|status=not-measured|reason=no-agent-response-usage-events"
expect_contains "session no-usage reports zero read events" "$out" "SESSION_READS|label=no-usage|read_events=0|full_file_reads=0|excerpt_reads=0|full_file_bytes=0|excerpt_bytes=0|cumulative_read_bytes=0|unique_read_bytes=0|repeated_read_bytes=0|distinct_paths=0|reread_path_calls=0|unmeasured_reads=0"

out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/partial-usage/session.jsonl" --label partial 2>&1); rc=$?
expect_rc "session partial usage exits 0" "$rc" 0
expect_contains "session partial usage preserves measured fields and marks missing fields" "$out" "SESSION|label=partial|model=fixture-model|usage_rows=1|agent_response_steps=1|eligible_responses=1|usage_bearing_responses=1|responses_missing_usage=0|user_input_events=0|input_tokens=7|output_tokens=UNMEASURED|thinking_tokens=UNMEASURED|cache_read_tokens=UNMEASURED|total_tokens_reported=UNMEASURED|"
expect_contains "session partial usage names missing fields" "$out" "SESSION_UNMEASURED|label=partial|field=output_tokens,thinking_tokens,cache_read_tokens,total_tokens|status=not-measured|"

out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/unmeasured-read/session.jsonl" --label unmeasured-read 2>&1); rc=$?
expect_rc "session unmeasured read exits 0" "$rc" 0
expect_contains "session unmeasured read marks read bytes UNMEASURED" "$out" "SESSION_READS|label=unmeasured-read|read_events=1|full_file_reads=1|excerpt_reads=0|full_file_bytes=UNMEASURED|excerpt_bytes=UNMEASURED|cumulative_read_bytes=UNMEASURED|unique_read_bytes=UNMEASURED|repeated_read_bytes=UNMEASURED|distinct_paths=1|reread_path_calls=0|unmeasured_reads=1"
expect_contains "session unmeasured read explains missing output" "$out" "SESSION_UNMEASURED|label=unmeasured-read|field=read_bytes|status=not-measured|"

out=$(bash "$BASH_WRAPPER" session --session-dir "$FIXTURES/sessions" 2>&1); rc=$?
expect_rc "session directory aggregate exits 0" "$rc" 0
expect_contains "session directory aggregate counts sessions and unmeasured rows" "$out" "OBSERVED_AGGREGATE|sessions=4|usage_rows=2|eligible_responses=3|usage_bearing_responses=2|responses_missing_usage=1|complete_usage_sessions=0|partial_usage_sessions=2|absent_usage_sessions=2|usage_coverage=partial|input_tokens=UNMEASURED|"
expect_contains "session directory aggregate exposes measured-session read subtotal" "$out" "measured_read_sessions=3|measured_sessions_cumulative_read_bytes=300|measured_sessions_unique_read_bytes=200|measured_sessions_repeated_read_bytes=100|unmeasured_sessions=3|"

printf '{broken json\n' > "$TMP_DIR/malformed.jsonl"
out=$(bash "$BASH_WRAPPER" session --session "$TMP_DIR/malformed.jsonl" 2>&1); rc=$?
expect_rc "session malformed JSONL exits 2" "$rc" 2
expect_contains "session malformed JSONL names error" "$out" "W2_ERROR|MALFORMED_JSONL|"
for invalid_spec in "array.jsonl|MALFORMED_JSONL" "null.jsonl|MALFORMED_JSONL" "scalar.jsonl|MALFORMED_JSONL" "unsupported-event.jsonl|UNSUPPORTED_SESSION_SCHEMA" "bad-step-update.jsonl|UNSUPPORTED_SESSION_SCHEMA" "bad-usage-array.jsonl|UNSUPPORTED_SESSION_SCHEMA" "negative-tokens.jsonl|INVALID_USAGE_VALUE" "fractional-tokens.jsonl|INVALID_USAGE_VALUE" "unsafe-tokens.jsonl|INVALID_USAGE_VALUE" "unknown-usage-field.jsonl|INVALID_USAGE_VALUE"; do
    invalid_file="${invalid_spec%%|*}"
    invalid_code="${invalid_spec##*|}"
    out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/invalid-sessions/$invalid_file" 2>&1); rc=$?
    expect_rc "session invalid fixture $invalid_file exits 2" "$rc" 2
    expect_contains "session invalid fixture $invalid_file names error" "$out" "W2_ERROR|$invalid_code|"
done
: > "$TMP_DIR/empty-session.jsonl"
out=$(bash "$BASH_WRAPPER" session --session "$TMP_DIR/empty-session.jsonl" 2>&1); rc=$?
expect_rc "session empty file exits 2" "$rc" 2
expect_contains "session empty file names error" "$out" "W2_ERROR|EMPTY_SESSION_FILE|"
printf '\n\n' > "$TMP_DIR/blank-session.jsonl"
out=$(bash "$BASH_WRAPPER" session --session "$TMP_DIR/blank-session.jsonl" 2>&1); rc=$?
expect_rc "session blank-lines-only file exits 2" "$rc" 2
expect_contains "session blank-lines-only file names error" "$out" "W2_ERROR|EMPTY_SESSION_FILE|"
# Partial-coverage distinction: usage-bearing vs eligible responses must stay
# distinct and an observed subtotal must never be presented as a complete total.
out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/basic/session.jsonl" --label basic 2>&1)
expect_contains "session distinguishes eligible vs usage-bearing responses" "$out" "eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1"
expect_contains "session marks observed usage subtotal as not a complete total" "$out" "coverage_note=usage_rows_are_measured_subtotals_not_complete_totals"
expect_contains "session partial coverage emits explicit completeness UNMEASURED" "$out" "SESSION_UNMEASURED|label=basic|field=host_token_usage_completeness|status=not-measured|reason=1-of-2-eligible-responses-carried-no-usage-object"

# Permanent absent/partial/complete coverage regression. Zero usage-bearing
# responses classify as absent regardless of eligible-response count; mixed
# coverage is partial; full coverage is complete. Coverage sessions are
# generated synthetically in the temp directory so the shared fixture set
# keeps its exact file count. Measured subtotals and UNMEASURED semantics
# are preserved.
COV="$TMP_DIR/coverage-sessions"
mkdir -p "$COV"
printf '{"event":"init","init":{"model":"m"}}\n{"event":"step_update","step_update":{"step_type":"agent_response","state":"DONE"}}\n{"event":"step_update","step_update":{"step_type":"agent_response","state":"DONE"}}\n{"event":"step_update","step_update":{"step_type":"agent_response","state":"DONE"}}\n' > "$COV/multi-eligible-no-usage.jsonl"
printf '{"event":"init","init":{"model":"m"}}\n{"event":"step_update","step_update":{"step_type":"agent_response","state":"DONE","usage":{"input_tokens":4,"output_tokens":2,"thinking_tokens":1,"cache_read_tokens":1,"total_tokens":6}}}\n' > "$COV/complete-coverage.jsonl"
out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/no-usage/session.jsonl" --label no-usage 2>&1)
expect_contains "zero-eligible zero-usage classifies absent" "$out" "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=0|absent_usage_sessions=1|eligible_responses=0|usage_bearing_responses=0|responses_missing_usage=0|coverage=absent|"
out=$(bash "$BASH_WRAPPER" session --session "$COV/multi-eligible-no-usage.jsonl" --label multi-no-usage 2>&1)
expect_contains "multi-eligible zero-usage classifies absent" "$out" "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=0|absent_usage_sessions=1|eligible_responses=3|usage_bearing_responses=0|responses_missing_usage=3|coverage=absent|"
expect_contains "multi-eligible zero-usage keeps token fields UNMEASURED" "$out" "input_tokens=UNMEASURED|output_tokens=UNMEASURED|thinking_tokens=UNMEASURED|cache_read_tokens=UNMEASURED|total_tokens_reported=UNMEASURED|"
out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/basic/session.jsonl" --label basic 2>&1)
expect_contains "mixed coverage classifies partial" "$out" "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|eligible_responses=2|usage_bearing_responses=1|responses_missing_usage=1|coverage=partial|"
out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/partial-usage/session.jsonl" --label partial 2>&1)
expect_contains "partial-usage keeps measured subtotal and missing fields UNMEASURED" "$out" "input_tokens=7|output_tokens=UNMEASURED"
expect_contains "partial-usage classifies partial (usage-bearing present, fields incomplete)" "$out" "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=0|partial_usage_sessions=1|absent_usage_sessions=0|eligible_responses=1|usage_bearing_responses=1|responses_missing_usage=0|coverage=partial|"
out=$(bash "$BASH_WRAPPER" session --session "$COV/complete-coverage.jsonl" --label complete 2>&1)
expect_contains "complete coverage classifies complete" "$out" "USAGE_COVERAGE_AGGREGATE|sessions=1|complete_usage_sessions=1|partial_usage_sessions=0|absent_usage_sessions=0|eligible_responses=1|usage_bearing_responses=1|responses_missing_usage=0|coverage=complete|"
out=$(bash "$BASH_WRAPPER" session --session "$TMP_DIR/not-there.jsonl" 2>&1); rc=$?
expect_rc "session missing file exits 2" "$rc" 2
expect_contains "session missing file names error" "$out" "W2_ERROR|SESSION_UNREADABLE|"
out=$(bash "$BASH_WRAPPER" session --session "$FIXTURES/sessions/basic/session.jsonl" --session-dir "$FIXTURES/sessions" 2>&1); rc=$?
expect_rc "session both file and dir exits 2" "$rc" 2
expect_contains "session both file and dir names error" "$out" "W2_ERROR|BAD_ARGS|"
mkdir -p "$TMP_DIR/empty-sessions"
out=$(bash "$BASH_WRAPPER" session --session-dir "$TMP_DIR/empty-sessions" 2>&1); rc=$?
expect_rc "session empty directory exits 2" "$rc" 2
expect_contains "session empty directory names error" "$out" "W2_ERROR|NO_SESSIONS|"

# ---------------------------------------------------------------------------
# Failure behavior and wrapper checks.
# ---------------------------------------------------------------------------
out=$(bash "$BASH_WRAPPER" bogus-mode 2>&1); rc=$?
expect_rc "unknown mode exits 2" "$rc" 2
expect_contains "unknown mode names error" "$out" "W2_ERROR|BAD_MODE|"
out=$(bash "$BASH_WRAPPER" corpus --bogus 2>&1); rc=$?
expect_rc "unknown option exits 2" "$rc" 2
expect_contains "unknown option names error" "$out" "W2_ERROR|BAD_ARGS|"
out=$(bash "$BASH_WRAPPER" corpus --rev 2>&1); rc=$?
expect_rc "missing option value exits 2" "$rc" 2
expect_contains "missing option value names error" "$out" "W2_ERROR|BAD_ARGS|"

NO_NODE_BIN="$TMP_DIR/no-node-bin"
mkdir -p "$NO_NODE_BIN"
ln -s "$(command -v dirname)" "$NO_NODE_BIN/dirname"
BASH_BIN="$(command -v bash)"
out=$(PATH="$NO_NODE_BIN" "$BASH_BIN" "$BASH_WRAPPER" --help 2>&1); rc=$?
expect_rc "Bash wrapper missing node exits 2" "$rc" 2
expect_contains "Bash wrapper missing node explains failure" "$out" "measure-w2-baseline: node is required but was not found on PATH"

# Bash/PowerShell parity across all modes on shared fixtures.
if command -v pwsh >/dev/null 2>&1; then
    for spec in "corpus --repo $MINI --rev HEAD" "read-chain --repo $MINI --rev HEAD --tokenizer off --strict" "session --session $FIXTURES/sessions/basic/session.jsonl --label basic"; do
        # shellcheck disable=SC2086
        out_b=$(bash "$BASH_WRAPPER" $spec 2>&1); rc_b=$?
        # shellcheck disable=SC2086
        out_p=$(pwsh -NoProfile -File "$PS_WRAPPER" $spec 2>&1); rc_p=$?
        out_p=$(printf '%s' "$out_p" | tr -d '\r')
        if [[ "$rc_b" -eq 0 && "$rc_p" -eq 0 && "$out_b" == "$out_p" ]]; then
            ok "Bash/PowerShell parity: $spec"
        else
            notok "Bash/PowerShell parity failed: $spec (rc_b=$rc_b rc_p=$rc_p)"
        fi
    done
else
    echo "  SKIP: pwsh not available; Bash/PowerShell parity not checked"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Passed: $PASS | Failed: $FAIL"
if [[ "$FAIL" -gt 0 ]]; then
    echo "❌ W2.1a baseline fixture tests FAILED"
    exit 1
fi
echo "✅ W2.1a baseline fixture tests passed"
exit 0
