#!/usr/bin/env bash
# PromptKit OS Git Worktree Isolation Utility
# Creates (and seeds), lists, merges, and safely removes isolated Git worktrees
# for risky multi-file tasks, spike explorations, or subagent runs.
set -euo pipefail

ACTION="${1:-list}"
TASK_ID="${2:-}"
FORCE=0

if [[ "${3:-}" == "--force" || "${4:-}" == "--force" ]]; then
    FORCE=1
fi
if [[ "$ACTION" == "--force" ]]; then
    ACTION="${2:-list}"
    TASK_ID="${3:-}"
    FORCE=1
fi
if [[ "$TASK_ID" == "--force" ]]; then
    TASK_ID=""
    FORCE=1
fi

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "$REPO_ROOT" ]]; then
    echo "Error: Not inside a git repository." >&2
    exit 1
fi

WORKTREE_BASE="$REPO_ROOT/.worktrees"
GITIGNORE="$REPO_ROOT/.gitignore"

# Ensure .worktrees/ is ignored. Only 'create' writes here: 'list', 'seed',
# 'merge' and 'remove' must leave the checkout they inspect byte-identical (#848).
ensure_worktrees_ignored() {
    if [[ -f "$GITIGNORE" ]]; then
        if ! grep -q "^\.worktrees/\?$" "$GITIGNORE"; then
            printf '\n# PromptKit OS isolated worktrees\n.worktrees/\n' >> "$GITIGNORE"
            echo "  [+] Added .worktrees/ to .gitignore"
        fi
    else
        printf '# PromptKit OS isolated worktrees\n.worktrees/\n' > "$GITIGNORE"
        echo "  [+] Created .gitignore with .worktrees/"
    fi
}

# ---------------------------------------------------------------------------
# Seeding: a fresh worktree starts empty, so the gitignored PromptKit install
# (engine + docs) and the host directive files would be missing there and
# scripts/check-doctor.sh would resolve outside the project. Copy them from the
# primary checkout. Only this explicit allowlist is seeded, only when the path
# exists in the parent and is ignored by git there, and never via git add.
# ---------------------------------------------------------------------------
SEED_DIRS=(.promptkit)
# The host allowlist mirrors the installer (init.sh host_file): every host a
# PromptKit install can write a managed directive block into, so a seeded
# worktree passes scripts/check-doctor.sh exactly like the parent checkout. The
# sh and ps1 twins keep the same order and membership (#848).
SEED_FILES=(
    PROMPTKIT.md
    AGENTS.md
    CLAUDE.md
    .opencode/rules.md
    .cursorrules
    .cursor/rules/promptkit.mdc
    .github/copilot-instructions.md
    .windsurfrules
    .clinerules
    .clinerules/promptkit.md
    .traerules
    CONVENTIONS.md
    pk
    pk.cmd
)

# Resolve the primary checkout (first entry of 'git worktree list') so seeding
# still works when this script runs from inside a linked worktree.
SEED_SOURCE="$REPO_ROOT"
while IFS= read -r worktree_line; do
    case "$worktree_line" in
        "worktree "*) SEED_SOURCE="${worktree_line#worktree }"; break ;;
    esac
done < <(git -C "$REPO_ROOT" worktree list --porcelain 2>/dev/null || true)

seed_is_ignored() {
    git -C "$SEED_SOURCE" check-ignore -q -- "$1" 2>/dev/null
}

copy_seed_dir() {
    local src="$1" dst="$2" entry base
    mkdir -p "$dst"
    for entry in "$src"/* "$src"/.[!.]* "$src"/..?*; do
        [[ -e "$entry" ]] || continue
        base="${entry##*/}"
        [[ "$base" == ".git" ]] && continue
        cp -pR "$entry" "$dst/" || return 1
    done
}

seed_worktree() {
    local target="$1" rel src dst
    local -a seeded=()
    local failures=0

    if [[ ! -d "$target" ]]; then
        echo "Error: Seed target does not exist: $target" >&2
        return 1
    fi
    if [[ "$SEED_SOURCE" == "$target" ]]; then
        echo "  ℹ️  Nothing to seed: $target is the primary PromptKit checkout."
        return 0
    fi

    for rel in "${SEED_DIRS[@]}"; do
        src="$SEED_SOURCE/$rel"
        dst="$target/$rel"
        [[ -d "$src" ]] || continue
        seed_is_ignored "$rel" || continue
        if copy_seed_dir "$src" "$dst"; then
            seeded+=("$rel/")
        else
            echo "Warning: Failed to seed $rel" >&2
            failures=$((failures + 1))
        fi
    done

    for rel in "${SEED_FILES[@]}"; do
        src="$SEED_SOURCE/$rel"
        dst="$target/$rel"
        [[ -f "$src" ]] || continue
        seed_is_ignored "$rel" || continue
        mkdir -p "$(dirname "$dst")"
        if cp -p "$src" "$dst"; then
            seeded+=("$rel")
        else
            echo "Warning: Failed to seed $rel" >&2
            failures=$((failures + 1))
        fi
    done

    if [[ ${#seeded[@]} -eq 0 ]]; then
        echo "  ℹ️  No gitignored PromptKit files found in $SEED_SOURCE; nothing to seed."
    else
        echo "  🌱 Seeded ${#seeded[@]} gitignored path(s) from $SEED_SOURCE:"
        for rel in "${seeded[@]}"; do
            echo "     + $rel"
        done
        if [[ -f "$target/.promptkit/scripts/check-doctor.sh" ]]; then
            echo "  Verify inside the worktree: bash .promptkit/scripts/check-doctor.sh"
        fi
    fi

    [[ "$failures" -eq 0 ]]
}

case "$ACTION" in
    create)
        if [[ -z "$TASK_ID" ]]; then
            echo "Error: TaskId is required for 'create'. Usage: ./scripts/isolate-worktree.sh create <task-id>" >&2
            exit 1
        fi
        BRANCH_NAME="worktree/$TASK_ID"
        TARGET_PATH="$WORKTREE_BASE/$TASK_ID"

        if [[ -d "$TARGET_PATH" ]]; then
            echo "Warning: Worktree path already exists: $TARGET_PATH"
            exit 0
        fi

        ensure_worktrees_ignored
        mkdir -p "$WORKTREE_BASE"
        echo -e "\033[0;36m🌿 Creating isolated worktree at $TARGET_PATH on branch '$BRANCH_NAME'...\033[0m"
        if ! git worktree add -b "$BRANCH_NAME" "$TARGET_PATH"; then
            echo "Error: Failed to create worktree at $TARGET_PATH." >&2
            exit 1
        fi
        echo -e "\033[0;32m  ✅ Worktree created successfully.\033[0m"
        if ! seed_worktree "$TARGET_PATH"; then
            echo "Warning: Some gitignored PromptKit files could not be seeded." >&2
        fi
        echo "  To enter worktree: cd $TARGET_PATH"
        ;;

    seed)
        if [[ -n "$TASK_ID" ]]; then
            TARGET_PATH="$WORKTREE_BASE/$TASK_ID"
        else
            TARGET_PATH="$(git rev-parse --show-toplevel 2>/dev/null || true)"
            if [[ -z "$TARGET_PATH" ]]; then
                echo "Error: Not inside a git worktree or repository." >&2
                exit 1
            fi
        fi
        if [[ ! -d "$TARGET_PATH" ]]; then
            echo "Error: Worktree to seed does not exist: $TARGET_PATH" >&2
            echo "Create it first with: ./scripts/isolate-worktree.sh create <task-id>" >&2
            exit 1
        fi
        echo -e "\033[0;36m🌱 Seeding gitignored PromptKit files into $TARGET_PATH...\033[0m"
        if ! seed_worktree "$TARGET_PATH"; then
            exit 1
        fi
        ;;

    list|status)
        echo -e "\033[0;36m📋 Active Git Worktrees:\033[0m"
        git worktree list
        ;;

    merge)
        if [[ -z "$TASK_ID" ]]; then
            echo "Error: TaskId is required for 'merge'. Usage: ./scripts/isolate-worktree.sh merge <task-id>" >&2
            exit 1
        fi
        BRANCH_NAME="worktree/$TASK_ID"
        echo -e "\033[0;36m🔀 Merging branch '$BRANCH_NAME' into current branch...\033[0m"
        if ! git merge "$BRANCH_NAME"; then
            echo "Error: Failed to merge branch '$BRANCH_NAME'." >&2
            exit 1
        fi
        echo -e "\033[0;32m  ✅ Merge completed. Remember to remove the worktree with 'remove $TASK_ID' when finished.\033[0m"
        ;;

    remove)
        if [[ -z "$TASK_ID" ]]; then
            echo "Error: TaskId is required for 'remove'. Usage: ./scripts/isolate-worktree.sh remove <task-id> [--force]" >&2
            exit 1
        fi
        BRANCH_NAME="worktree/$TASK_ID"
        TARGET_PATH="$WORKTREE_BASE/$TASK_ID"

        echo -e "\033[0;36m🧹 Removing worktree at $TARGET_PATH...\033[0m"
        if [[ -d "$TARGET_PATH" ]]; then
            if [[ "$FORCE" -eq 1 ]]; then
                if ! git worktree remove "$TARGET_PATH" --force; then
                    echo "Error: Failed to forcefully remove worktree at $TARGET_PATH." >&2
                    exit 1
                fi
            else
                if ! git worktree remove "$TARGET_PATH"; then
                    echo -e "\033[0;31mError: Worktree has uncommitted changes or unmerged branches.\033[0m" >&2
                    echo "Use --force to forcefully remove it." >&2
                    exit 1
                fi
            fi
        else
            if ! git worktree prune; then
                echo "Error: Failed to prune git worktree." >&2
                exit 1
            fi
        fi

        if git show-ref --verify --quiet "refs/heads/$BRANCH_NAME"; then
            if [[ "$FORCE" -eq 1 ]]; then
                if ! git branch -D "$BRANCH_NAME"; then
                    echo "Error: Failed to forcefully delete branch $BRANCH_NAME." >&2
                    exit 1
                fi
                echo "  [-] Force deleted branch $BRANCH_NAME"
            else
                if ! git branch -d "$BRANCH_NAME"; then
                    echo -e "\033[0;31mError: Branch $BRANCH_NAME is not fully merged.\033[0m" >&2
                    echo "Use --force to forcefully delete it." >&2
                    exit 1
                fi
                echo "  [-] Deleted branch $BRANCH_NAME"
            fi
        fi
        echo -e "\033[0;32m  ✅ Worktree cleaned up successfully.\033[0m"
        ;;

    *)
        echo "Usage: ./scripts/isolate-worktree.sh [create|seed|list|merge|remove|status] [task-id] [--force]" >&2
        exit 1
        ;;
esac
