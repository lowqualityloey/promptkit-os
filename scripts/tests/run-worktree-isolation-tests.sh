#!/usr/bin/env bash
# Tests for scripts/isolate-worktree.sh:
# Verifies worktree creation, seeding of gitignored PromptKit files, error handling
# on collisions, merge failure detection, and safe removal.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEST_ROOT="$(mktemp -d)"

cleanup() {
    rm -rf "$TEST_ROOT"
}
trap cleanup EXIT

# Setup test git repo
TEST_REPO="$TEST_ROOT/repo"
mkdir -p "$TEST_REPO"
cd "$TEST_REPO"
git init -b main >/dev/null
git config user.name "PromptKit Test"
git config user.email "test@promptkit.dev"

echo "# Initial" > README.md
git add README.md
git commit -m "initial commit" >/dev/null

# Fixtures: a gitignored PromptKit install + host directives, like a real install.
mkdir -p .promptkit/scripts
cat > .promptkit/scripts/check-doctor.sh <<'EOF'
#!/usr/bin/env bash
# Fixture stand-in for the real doctor: reports the installed engine stamp.
set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
engine_root="$(cd "$script_dir/.." && pwd -P)"
cat "$engine_root/VERSION"
EOF
chmod +x .promptkit/scripts/check-doctor.sh
printf '1.2.3 (deadbee)\n' > .promptkit/VERSION
printf '# PromptKit fixture\nprofile: balanced\n' > PROMPTKIT.md
printf '# Agent directives fixture\n' > AGENTS.md
# Host directive fixtures: the full installer allowlist, so seeding is proven
# against every host file the installer can write (#848).
printf '# Claude directives fixture\n' > CLAUDE.md
mkdir -p .opencode .cursor/rules .clinerules .github
printf '# OpenCode rules fixture\n' > .opencode/rules.md
printf '# Cursor legacy rules fixture\n' > .cursorrules
printf '# Cursor rules fixture\n' > .cursor/rules/promptkit.mdc
printf '# Copilot directives fixture\n' > .github/copilot-instructions.md
printf '# Windsurf rules fixture\n' > .windsurfrules
printf '# Cline directory rules fixture\n' > .clinerules/promptkit.md
printf '# Trae rules fixture\n' > .traerules
printf '# Aider conventions fixture\n' > CONVENTIONS.md
printf '#!/usr/bin/env bash\nexit 0\n' > pk
chmod +x pk
printf 'SECRET=fixture\n' > .env
cat > .gitignore <<'EOF'
.worktrees/
.promptkit/
PROMPTKIT.md
AGENTS.md
CLAUDE.md
.opencode/rules.md
.cursorrules
.cursor/rules/promptkit.mdc
.github/copilot-instructions.md
.windsurfrules
.clinerules/promptkit.md
.traerules
CONVENTIONS.md
pk
.env
EOF
git add .gitignore
git commit -m "ignore promptkit install fixtures" >/dev/null

ISOLATE_SCRIPT="$REPO_ROOT/scripts/isolate-worktree.sh"

echo "🧪 Running Worktree Isolation Bash Tests..."

# Test 1: Successful create
echo "  [Test 1] Create worktree task-1"
out=$(bash "$ISOLATE_SCRIPT" create task-1)
if [[ ! "$out" =~ "Worktree created successfully" ]]; then
    echo "❌ Test 1 failed: Expected success message, got: $out" >&2
    exit 1
fi
if [[ ! -d ".worktrees/task-1" ]]; then
    echo "❌ Test 1 failed: Directory .worktrees/task-1 does not exist" >&2
    exit 1
fi
echo "  ✅ Test 1 passed"

# Test 2: Failed create on existing branch collision
echo "  [Test 2] Failed create when branch already exists elsewhere"
# create conflicting branch
git branch "worktree/task-conflict"
# now try to isolate-worktree create task-conflict
set +e
err_out=$(bash "$ISOLATE_SCRIPT" create task-conflict 2>&1)
exit_code=$?
set -e
if [[ $exit_code -eq 0 ]]; then
    echo "❌ Test 2 failed: Expected nonzero exit code on branch collision, got 0" >&2
    exit 1
fi
if [[ "$err_out" =~ "Worktree created successfully" ]]; then
    echo "❌ Test 2 failed: Found false success output in error case: $err_out" >&2
    exit 1
fi
echo "  ✅ Test 2 passed: Exit code $exit_code, no false success"

# Test 3: Successful merge
echo "  [Test 3] Successful merge"
cd ".worktrees/task-1"
echo "Feature work" > feature.txt
git add feature.txt
git commit -m "add feature" >/dev/null
cd "$TEST_REPO"

merge_out=$(bash "$ISOLATE_SCRIPT" merge task-1)
if [[ ! "$merge_out" =~ "Merge completed" ]]; then
    echo "❌ Test 3 failed: Expected merge completed, got: $merge_out" >&2
    exit 1
fi
if [[ ! -f "feature.txt" ]]; then
    echo "❌ Test 3 failed: feature.txt not present after merge" >&2
    exit 1
fi
echo "  ✅ Test 3 passed"

# Test 4: Failed merge on conflict
echo "  [Test 4] Failed merge on conflict"
# Create task-conflict2
bash "$ISOLATE_SCRIPT" create task-conflict2 >/dev/null
cd ".worktrees/task-conflict2"
echo "Conflict from branch" > README.md
git commit -am "branch conflicting change" >/dev/null
cd "$TEST_REPO"
echo "Conflict on main" > README.md
git commit -am "main conflicting change" >/dev/null

set +e
merge_err_out=$(bash "$ISOLATE_SCRIPT" merge task-conflict2 2>&1)
merge_exit=$?
set -e
if [[ $merge_exit -eq 0 ]]; then
    echo "❌ Test 4 failed: Expected nonzero exit code on merge conflict, got 0" >&2
    exit 1
fi
if [[ "$merge_err_out" =~ "Merge completed" ]]; then
    echo "❌ Test 4 failed: Found false success output on merge conflict: $merge_err_out" >&2
    exit 1
fi
echo "  ✅ Test 4 passed: Merge conflict exited $merge_exit with no false success"

# Abort conflict merge to clean repo state
git merge --abort >/dev/null 2>&1 || true

# Test 5: Remove worktrees
echo "  [Test 5] Remove worktrees"
bash "$ISOLATE_SCRIPT" remove task-1 >/dev/null
if [[ -d ".worktrees/task-1" ]]; then
    echo "❌ Test 5 failed: .worktrees/task-1 still exists" >&2
    exit 1
fi
bash "$ISOLATE_SCRIPT" remove task-conflict2 --force >/dev/null
if [[ -d ".worktrees/task-conflict2" ]]; then
    echo "❌ Test 5 failed: .worktrees/task-conflict2 still exists" >&2
    exit 1
fi
echo "  ✅ Test 5 passed"


# Test 6: Create seeds gitignored PromptKit install and host directives
echo "  [Test 6] Create seeds gitignored PromptKit files"
parent_stamp="$(bash .promptkit/scripts/check-doctor.sh)"
seed_out=$(bash "$ISOLATE_SCRIPT" create task-seed)
if [[ ! "$seed_out" =~ "Seeded" ]]; then
    echo "❌ Test 6 failed: Expected a seeding summary, got: $seed_out" >&2
    exit 1
fi
if [[ ! "$seed_out" =~ "PROMPTKIT.md" || ! "$seed_out" =~ ".promptkit/" ]]; then
    echo "❌ Test 6 failed: Seeding summary does not name the seeded paths: $seed_out" >&2
    exit 1
fi
if [[ ! "$seed_out" =~ "Verify inside the worktree" ]]; then
    echo "❌ Test 6 failed: Seeding summary is missing the verify hint: $seed_out" >&2
    exit 1
fi
for seeded_path in ".promptkit/scripts/check-doctor.sh" ".promptkit/VERSION" "PROMPTKIT.md" "AGENTS.md" "CLAUDE.md" \
    ".opencode/rules.md" ".cursorrules" ".cursor/rules/promptkit.mdc" ".github/copilot-instructions.md" \
    ".windsurfrules" ".clinerules/promptkit.md" ".traerules" "CONVENTIONS.md" "pk"; do
    if [[ ! -e ".worktrees/task-seed/$seeded_path" ]]; then
        echo "❌ Test 6 failed: $seeded_path was not seeded into the worktree" >&2
        exit 1
    fi
done
worktree_stamp="$(bash .worktrees/task-seed/.promptkit/scripts/check-doctor.sh)"
if [[ "$worktree_stamp" != "$parent_stamp" ]]; then
    echo "❌ Test 6 failed: doctor stamp mismatch (parent: $parent_stamp, worktree: $worktree_stamp)" >&2
    exit 1
fi
if [[ -L ".worktrees/task-seed/.promptkit" ]]; then
    echo "❌ Test 6 failed: .promptkit was symlinked instead of copied" >&2
    exit 1
fi
if [[ -e ".worktrees/task-seed/.env" ]]; then
    echo "❌ Test 6 failed: ignored .env was copied into the worktree" >&2
    exit 1
fi
echo "  ✅ Test 6 passed"

# Test 7: Seeded files are neither tracked nor staged
echo "  [Test 7] Seeded files stay untracked and unstaged"
status_out="$(git -C .worktrees/task-seed status --porcelain)"
if [[ -n "$status_out" ]]; then
    echo "❌ Test 7 failed: Expected a clean status in the worktree, got: $status_out" >&2
    exit 1
fi
tracked_out="$(git -C .worktrees/task-seed ls-files -- .promptkit PROMPTKIT.md AGENTS.md CLAUDE.md CONVENTIONS.md pk)"
if [[ -n "$tracked_out" ]]; then
    echo "❌ Test 7 failed: Seeded files are tracked: $tracked_out" >&2
    exit 1
fi
echo "  ✅ Test 7 passed"

# Test 8: Remove keeps the parent install intact
echo "  [Test 8] Remove preserves the parent PromptKit install"
parent_before="$(cksum PROMPTKIT.md .promptkit/VERSION .promptkit/scripts/check-doctor.sh)"
bash "$ISOLATE_SCRIPT" remove task-seed >/dev/null
if [[ -d ".worktrees/task-seed" ]]; then
    echo "❌ Test 8 failed: .worktrees/task-seed still exists" >&2
    exit 1
fi
if [[ ! -f PROMPTKIT.md || ! -f .promptkit/VERSION || ! -f .promptkit/scripts/check-doctor.sh ]]; then
    echo "❌ Test 8 failed: Remove deleted parent PromptKit files" >&2
    exit 1
fi
parent_after="$(cksum PROMPTKIT.md .promptkit/VERSION .promptkit/scripts/check-doctor.sh)"
if [[ "$parent_before" != "$parent_after" ]]; then
    echo "❌ Test 8 failed: Parent PromptKit files changed during remove" >&2
    exit 1
fi
echo "  ✅ Test 8 passed"

# Test 9: Seed an existing worktree by task id and from inside it
echo "  [Test 9] Seed an existing worktree"
bash "$ISOLATE_SCRIPT" create task-seed2 >/dev/null
rm .worktrees/task-seed2/PROMPTKIT.md
rm -rf .worktrees/task-seed2/.promptkit
bash "$ISOLATE_SCRIPT" seed task-seed2 >/dev/null
if [[ ! -f ".worktrees/task-seed2/PROMPTKIT.md" || ! -f ".worktrees/task-seed2/.promptkit/VERSION" ]]; then
    echo "❌ Test 9 failed: 'seed <task-id>' did not restore the PromptKit files" >&2
    exit 1
fi
cd ".worktrees/task-seed2"
rm PROMPTKIT.md
bash "$ISOLATE_SCRIPT" seed >/dev/null
if [[ ! -f "PROMPTKIT.md" ]]; then
    echo "❌ Test 9 failed: 'seed' inside the worktree did not restore the PromptKit files" >&2
    exit 1
fi
cd "$TEST_REPO"
bash "$ISOLATE_SCRIPT" remove task-seed2 >/dev/null
echo "  ✅ Test 9 passed"

# Test 10: Seed refuses a missing target
echo "  [Test 10] Seed refuses a missing worktree"
set +e
seed_missing_out=$(bash "$ISOLATE_SCRIPT" seed missing-task 2>&1)
seed_missing_exit=$?
set -e
if [[ $seed_missing_exit -eq 0 ]]; then
    echo "❌ Test 10 failed: Expected nonzero exit code for a missing seed target, got 0" >&2
    exit 1
fi
if [[ ! "$seed_missing_out" =~ "does not exist" ]]; then
    echo "❌ Test 10 failed: Expected a missing-target error, got: $seed_missing_out" >&2
    exit 1
fi
echo "  ✅ Test 10 passed"

# Test 11: list and seed never mutate the checkout's .gitignore
echo "  [Test 11] list and seed leave .gitignore untouched"
bash "$ISOLATE_SCRIPT" create task-ignore >/dev/null
ignore_before="$(cksum .gitignore)"
bash "$ISOLATE_SCRIPT" list >/dev/null
bash "$ISOLATE_SCRIPT" seed task-ignore >/dev/null
ignore_after="$(cksum .gitignore)"
if [[ "$ignore_before" != "$ignore_after" ]]; then
    echo "❌ Test 11 failed: list/seed mutated .gitignore ($ignore_before -> $ignore_after)" >&2
    exit 1
fi
bash "$ISOLATE_SCRIPT" remove task-ignore >/dev/null
echo "  ✅ Test 11 passed"

# Test 12: create owns the .worktrees/ ignore entry; other actions stay read-only
echo "  [Test 12] create maintains the .worktrees/ ignore entry"
mini="$TEST_ROOT/mini"
mkdir -p "$mini"
git -C "$mini" init -b main >/dev/null
git -C "$mini" config user.name "PromptKit Test"
git -C "$mini" config user.email "test@promptkit.dev"
printf '# mini\n' > "$mini/README.md"
git -C "$mini" add README.md
git -C "$mini" commit -m "initial commit" >/dev/null
( cd "$mini" && bash "$ISOLATE_SCRIPT" list >/dev/null )
if [[ -e "$mini/.gitignore" ]]; then
    echo "❌ Test 12 failed: 'list' created .gitignore" >&2
    exit 1
fi
( cd "$mini" && bash "$ISOLATE_SCRIPT" create task-1 >/dev/null )
if ! grep -qx '\.worktrees/' "$mini/.gitignore"; then
    echo "❌ Test 12 failed: 'create' did not add the .worktrees/ ignore entry" >&2
    exit 1
fi
mini_before="$(cksum "$mini/.gitignore")"
( cd "$mini" && bash "$ISOLATE_SCRIPT" seed task-1 >/dev/null )
( cd "$mini" && bash "$ISOLATE_SCRIPT" list >/dev/null )
if [[ "$mini_before" != "$(cksum "$mini/.gitignore")" ]]; then
    echo "❌ Test 12 failed: seed/list rewrote .gitignore" >&2
    exit 1
fi
echo "  ✅ Test 12 passed"

echo "✅ All Worktree Isolation Bash tests passed!"
