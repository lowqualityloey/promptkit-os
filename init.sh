#!/usr/bin/env bash
# PromptKit OS 1-Click Setup Script for Linux/macOS
# Supports profiles: --lite, --balanced (default), --turbo --experimental
# Includes interactive TTY picker when no flag provided (visual decision)
set -euo pipefail

# Issue #925: optional courier-owned transaction status file. Direct installer runs
# leave PROMPTKIT_TX_STATUS_FILE unset and perform zero status-file I/O.
TX_STATUS_FILE="${PROMPTKIT_TX_STATUS_FILE:-}"
TX_STAGE="INIT"
tx_write_state() {
    local state="$1"
    if [[ -z "$TX_STATUS_FILE" ]]; then
        TX_STAGE="$state"
        return 0
    fi
    if ! printf '%s\n' "$state" >> "$TX_STATUS_FILE" 2>/dev/null; then
        echo "Warning: unable to write transaction state '$state' to PROMPTKIT_TX_STATUS_FILE ($TX_STATUS_FILE)" >&2
        return 1
    fi
    TX_STAGE="$state"
    return 0
}
early_exit_handler() {
    local rc=$?
    if [[ "$rc" -ne 0 && "$TX_STAGE" == "ENTERED" ]]; then
        tx_write_state "PRE_MUTATION_ABORT" || true
    fi
}
trap early_exit_handler EXIT
tx_write_state "ENTERED" || true

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_NAME="$(basename "$SCRIPT_DIR")"
source "$SCRIPT_DIR/scripts/terminal-picker.sh"

# Stamp the installed engine identity (#545). Must never fail the install: unresolved
# values degrade to "unknown", which pk:sync reports as its own state, not an error.
# Never add --abbrev=0 here: it discards commit distance (measured: v1.10.1 vs
# v1.10.1-12-ge78fde0), hiding exactly the drift the stamp exists to expose. --match
# excludes the repo's non-release backup/* tags, which describe would otherwise pick.
ENGINE_VERSION="unknown"
ENGINE_SHA="unknown"
# An explicit --engine-version= from the npx courier, recorded during arg parsing and
# only consulted when the kit carries no .git (#819). See the resolver below.
ENGINE_VERSION_EXPLICIT=""
resolve_engine_identity() {
    if [[ -e "$SCRIPT_DIR/.git" ]] && command -v git >/dev/null 2>&1; then
        local described short_sha
        described="$(git -C "$SCRIPT_DIR" describe --tags --match 'v[0-9]*' 2>/dev/null || true)"
        short_sha="$(git -C "$SCRIPT_DIR" rev-parse --short HEAD 2>/dev/null || true)"
        if [[ -n "$described" ]]; then ENGINE_VERSION="$described"; fi
        if [[ -n "$short_sha" ]]; then ENGINE_SHA="$short_sha"; fi
    fi
    validate_engine_identity
    return 0
}

# `git describe` output is influenced by any tag an attacker can push to the kit repo,
# and both values below are interpolated into sed replacement text. A legal git ref may
# contain '|' (the s|...| delimiter), '&' (sed's whole-match) and '\'; those either abort
# the install or silently splice text into the rendered directive. Legitimate describe and
# short-SHA output only ever uses [A-Za-z0-9._+-], so anything else is rejected at the
# source and degrades to "unknown" like any other unresolved value — the stamp stays
# display-only and an install is never aborted by a hostile tag name.
validate_engine_identity() {
    if [[ ! "$ENGINE_VERSION" =~ ^[A-Za-z0-9._+-]+$ ]]; then ENGINE_VERSION="unknown"; fi
    if [[ ! "$ENGINE_SHA" =~ ^[A-Za-z0-9._+-]+$ ]]; then ENGINE_SHA="unknown"; fi
}

# Escape an arbitrary value for use as sed REPLACEMENT text. Backslash must be doubled
# first, or it would re-escape the metacharacters handled after it.
sed_replacement_escape() {
    printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g' | tr '\n' ' '
}

# #819: a courier install carries no .promptkit/.git, so a later direct run of this
# script (--solo-fast, --lite, --add-host, --reconfigure, a bare rerun) has no git
# metadata to resolve and used to stamp "unknown" over a valid v2.6.x identity. When
# .git is absent and --engine-version= was not passed, reuse the identity the project
# already carries instead of degrading it. This is display-only: a project with no
# usable stamp still installs, stamped "unknown" exactly as before.
state_stamp_engine_identity() {
    local state_file="$1" version_line version sha
    [[ -f "$state_file" ]] || return 0
    version_line="$(grep -m 1 -E '^- \*\*Engine Version\*\*:' "$state_file" 2>/dev/null || true)"
    [[ -n "$version_line" ]] || return 0
    # A template placeholder row ("[YYYY-MM-DD]") is not an installed stamp.
    if [[ "$version_line" == *'['* ]]; then return 0; fi
    version="$(printf '%s\n' "$version_line" | sed -n 's/^-[[:space:]]*\*\*Engine Version\*\*:[[:space:]]*\([^[:space:]]*\)[[:space:]]*@.*/\1/p')"
    sha="$(printf '%s\n' "$version_line" | sed -n 's/.*@[[:space:]]*\([^[:space:]]*\).*/\1/p')"
    [[ -n "$version" ]] || return 0
    ENGINE_VERSION="$version"
    ENGINE_SHA="${sha:-unknown}"
    return 0
}

directive_stamp_engine_identity() {
    local host rel host_path version_line version sha
    for host in agents $KNOWN_HOSTS; do
        rel="$(host_file "$host")"
        [[ -n "$rel" ]] || continue
        host_path="$PROJECT_ROOT/$rel"
        [[ -f "$host_path" ]] || continue
        version_line="$(grep -m 1 -E '^[[:space:]]*Engine:[[:space:]]*' "$host_path" 2>/dev/null || true)"
        [[ -n "$version_line" ]] || continue
        if [[ "$version_line" == *'['* ]]; then continue; fi
        version="$(printf '%s\n' "$version_line" | sed -n 's/^[[:space:]]*Engine:[[:space:]]*\([^[:space:]]*\)[[:space:]]*(\([^)]*\)).*/\1/p')"
        sha="$(printf '%s\n' "$version_line" | sed -n 's/^[[:space:]]*Engine:[[:space:]]*\([^[:space:]]*\)[[:space:]]*(\([^)]*\)).*/\2/p')"
        # A host that already says "unknown" (or a value the identity grammar
        # would reject) must not stop the scan: a later host file can still
        # hold a recoverable stamp (#819).
        if [[ -z "$version" || "$version" == "unknown" ]]; then continue; fi
        if [[ ! "$version" =~ ^[A-Za-z0-9._+-]+$ ]]; then continue; fi
        ENGINE_VERSION="$version"
        ENGINE_SHA="${sha:-unknown}"
        return 0
    done
    return 0
}

# Precedence: git metadata in the kit checkout (already resolved above), then an
# explicit --engine-version= from the courier, then whatever identity this project is
# already stamped with. The flag stays ignored when .git exists, exactly as before: a
# real checkout is authoritative, and a hostile tag inside it must degrade to
# "unknown" rather than be overridable by a caller (#819). Runs after PROJECT_ROOT is
# known and after --strip-directives exits, because strip mode must never read a stamp.
resolve_engine_identity_after_args() {
    if [[ "$ENGINE_VERSION" == "unknown" && ! -e "$SCRIPT_DIR/.git" && -n "$ENGINE_VERSION_EXPLICIT" ]]; then
        ENGINE_VERSION="$ENGINE_VERSION_EXPLICIT"
        validate_engine_identity
    fi
    if [[ "$ENGINE_VERSION" != "unknown" || -e "$SCRIPT_DIR/.git" ]]; then
        return 0
    fi
    state_stamp_engine_identity "$PROJECT_ROOT/docs/STATE.md"
    validate_engine_identity
    if [[ "$ENGINE_VERSION" == "unknown" ]]; then
        directive_stamp_engine_identity
        validate_engine_identity
    fi
    return 0
}
resolve_engine_identity

show_setup_banner() {
    [[ "$PICKER_TTY" -eq 1 ]] || return 0
    PK_PICKER_BANNER_PATH="$SCRIPT_DIR/templates/terminal-banner.txt"
    PK_PICKER_BANNER_ACTIVE=1
}

PICKER_TTY=0
if [[ -t 0 && -t 1 && -z "${PROMPTKIT_NO_INTERACTIVE:-}" && "${TERM:-}" != "dumb" ]]; then
    PICKER_TTY=1
fi
# terminal-picker.sh reads keys with `read -N`, which only exists in Bash 4+.
# macOS still ships Bash 3.2 as /bin/bash, where the picker cannot read input;
# fall back to the numbered menu rather than showing an unresponsive picker.
if [[ "${BASH_VERSINFO[0]}" -lt 4 ]]; then
    PICKER_TTY=0
fi
PROFILE_INTERACTIVE=0
TRACKING_INTERACTIVE=0
HOST_INTERACTIVE=0

cancel_setup() {
    tx_write_state "PRE_MUTATION_CANCEL" || true
    printf '\nSetup cancelled before any project files were changed.\n'
    exit 130
}

choose_profile() {
    local choice attempts=0 default_index=0
    case "$PROFILE" in lite) default_index=1 ;; turbo) default_index=2 ;; esac
    if [[ "$PICKER_TTY" -eq 1 ]]; then
        pk_picker_single "Choose your profile" "Balanced is the recommended default. Turbo needs a second confirmation." "$default_index" \
            "Balanced — Recommended default; full workflow set" \
            "Lite — Six core workflows for a lighter setup" \
            "Turbo — Experimental parallel workflows; higher token cost"
        [[ "$PK_PICKER_ACTION" == cancel ]] && cancel_setup
        case "$PK_PICKER_RESULT" in
            0) PROFILE="balanced" ;;
            1) PROFILE="lite" ;;
            2)
                printf '\nTurbo is experimental and can use up to ~2x measured token cost.\n'
                read -r -p "Acknowledge this and enable Turbo? [y/N]: " choice || cancel_setup
                [[ "$choice" =~ ^[Yy]$ ]] || { PROFILE="balanced"; PROFILE_SET=1; PROFILE_INTERACTIVE=1; return 0; }
                PROFILE="turbo"; EXPERIMENTAL=1 ;;
        esac
    else
        while true; do
            printf '\n◉ Profile\n  1) Balanced — Recommended default; full workflow set\n  2) Lite — Six core workflows\n  3) Turbo — Experimental; higher token cost\n'
            read -r -p "Choose 1-3 (Enter for Balanced, q to cancel): " choice
            [[ "$choice" =~ ^[Qq]$ ]] && cancel_setup
            case "$choice" in
                ""|1) PROFILE="balanced"; break ;;
                2) PROFILE="lite"; break ;;
                3)
                    read -r -p "Turbo is experimental and costs more. Continue? [y/N]: " choice
                    if [[ "$choice" =~ ^[Yy]$ ]]; then PROFILE="turbo"; EXPERIMENTAL=1; else PROFILE="balanced"; fi
                    break ;;
                *) attempts=$((attempts + 1)); printf 'Please enter 1, 2, or 3.\n'; [[ "$attempts" -lt 3 ]] || cancel_setup ;;
            esac
        done
    fi
    PROFILE_SET=1
    PROFILE_INTERACTIVE=1
}

choose_tracking() {
    local choice attempts=0 default_index=0
    case "$TRACKING" in github) default_index=1 ;; jira) default_index=2 ;; linear) default_index=3 ;; esac
    if [[ "$PICKER_TTY" -eq 1 ]]; then
        pk_picker_single "Choose task tracking" "Local works offline. GitHub can mirror local task records." "$default_index" \
            "Local Markdown — Recommended; stored in docs/tasks/" \
            "GitHub Issues — Requires GitHub setup" \
            "Jira — Manual import; no automatic push" \
            "Linear — Manual import; no automatic push"
        [[ "$PK_PICKER_ACTION" == cancel ]] && cancel_setup
        case "$PK_PICKER_RESULT" in
            0) TRACKING="local" ;;
            1) TRACKING="github" ;;
            2) TRACKING="jira" ;;
            3) TRACKING="linear" ;;
        esac
        if [[ "$TRACKING" == "local" ]]; then
            local defaults=""
            [[ "$TRACKING_PROJECTION" == "github" ]] && defaults=github
            pk_picker_multi "Local task projection" "Optional checkbox. Space toggles it; Enter keeps the setting." "$defaults" \
                github "Also project local tasks to GitHub Issues"
            [[ "$PK_PICKER_ACTION" == cancel ]] && cancel_setup
            TRACKING_PROJECTION="$PK_PICKER_RESULT"
        else
            TRACKING_PROJECTION=""
        fi
    else
        while true; do
            printf '\n▣ Task tracking\n  1) Local Markdown — Recommended; docs/tasks/\n  2) GitHub Issues\n  3) Jira — manual import\n  4) Linear — manual import\n  1,2) Local Markdown + GitHub projection\n'
            read -r -p "Choose 1-4 or 1,2 (Enter for Local, q to cancel): " choice
            [[ "$choice" =~ ^[Qq]$ ]] && cancel_setup
            case "$choice" in
                ""|1) TRACKING=local; TRACKING_PROJECTION=""; break ;;
                1,2|2,1) TRACKING=local; TRACKING_PROJECTION=github; break ;;
                2) TRACKING=github; TRACKING_PROJECTION=""; break ;;
                3) TRACKING=jira; TRACKING_PROJECTION=""; break ;;
                4) TRACKING=linear; TRACKING_PROJECTION=""; break ;;
                *) attempts=$((attempts + 1)); printf 'Please enter one of the listed choices exactly.\n'; [[ "$attempts" -lt 3 ]] || cancel_setup ;;
            esac
        done
    fi
    TRACKING_SET=1
    TRACKING_INTERACTIVE=1
}

choose_hosts() {
    local choice attempts=0 token invalid
    local -a ids=(claude opencode cursor gemini windsurf copilot cline trae aider codex)
    local -a labels=("Claude Code" "OpenCode" "Cursor" "Gemini CLI" "Windsurf" "GitHub Copilot" "Cline" "Trae" "Aider" "Codex CLI")
    if [[ "$PICKER_TTY" -eq 1 ]]; then
        local defaults
        if [[ "$HOST_INTERACTIVE" -eq 1 ]]; then
            defaults="$HOSTS"
            [[ "$defaults" == agents ]] && defaults=""
        else
            defaults="${DETECTED_HOSTS// /,}"
            [[ -n "$defaults" ]] || defaults=claude
        fi
        local picker_args=() i
        for i in "${!ids[@]}"; do picker_args+=("${ids[$i]}" "${labels[$i]}"); done
        pk_picker_multi "Choose AI hosts" "Space toggles host-specific files. Select none for universal AGENTS.md only." "$defaults" "${picker_args[@]}"
        [[ "$PK_PICKER_ACTION" == cancel ]] && cancel_setup
        HOSTS="$PK_PICKER_RESULT"
        [[ -n "$HOSTS" ]] || HOSTS=agents
    else
        while true; do
            printf '\n◆ AI hosts (comma-separated numbers; 0 = universal AGENTS.md only)\n'
            local i=0
            for token in "${ids[@]}"; do i=$((i + 1)); printf '  %s) %s\n' "$i" "${labels[$((i - 1))]}"; done
            printf '  Enter keeps detected hosts; if none are detected, Claude Code is the default.\n'
            read -r -p "Choose hosts (q to cancel): " choice
            [[ "$choice" =~ ^[Qq]$ ]] && cancel_setup
            if [[ -z "$choice" ]]; then HOSTS="${DETECTED_HOSTS// /,}"; [[ -n "$HOSTS" ]] || HOSTS=claude; break; fi
            if [[ "$choice" == 0 ]]; then HOSTS=agents; break; fi
            invalid=0; HOSTS=""
            IFS=',' read -r -a selected_numbers <<< "$choice"
            for token in "${selected_numbers[@]}"; do
                token="${token//[[:space:]]/}"
                if [[ ! "$token" =~ ^[1-9]$ ]] || [[ "$token" -gt "${#ids[@]}" ]]; then invalid=1; break; fi
                local host="${ids[$((token - 1))]}"
                [[ ",$HOSTS," == *",$host,"* ]] || HOSTS="${HOSTS:+$HOSTS,}$host"
            done
            [[ "$invalid" -eq 0 ]] && break
            attempts=$((attempts + 1)); printf 'Invalid choice. Enter only host numbers from 1 to %s.\n' "${#ids[@]}"
            [[ "$attempts" -lt 3 ]] || cancel_setup
        done
    fi
    HOST_SET=1
    HOST_INTERACTIVE=1
}

review_setup() {
    local selection selected_profile selected_tracking selected_hosts
    local -a items=() actions=()
    [[ "$PROFILE_INTERACTIVE" -eq 1 ]] && { items+=("Edit profile"); actions+=(profile); }
    [[ "$TRACKING_INTERACTIVE" -eq 1 ]] && { items+=("Edit task tracking"); actions+=(tracking); }
    [[ "$HOST_INTERACTIVE" -eq 1 ]] && { items+=("Edit AI hosts"); actions+=(hosts); }
    items+=("Install with these settings" "Cancel setup")
    actions+=(install cancel)
    while true; do
        selected_profile="$PROFILE"
        selected_tracking="$TRACKING${TRACKING_PROJECTION:+ + GitHub projection}"
        selected_hosts="${HOSTS//,/ · }"
        [[ "$HOSTS" == agents ]] && selected_hosts="Universal AGENTS.md only"
        if [[ "$PICKER_TTY" -eq 1 ]]; then
            local subtitle
            printf -v subtitle 'Profile: %s\nTask tracking: %s\nAI hosts: %s\n\nChoose a setting to edit, install, or cancel.' \
                "$selected_profile" "$selected_tracking" "$selected_hosts"
            pk_picker_single "Review setup" "$subtitle" "$((${#items[@]} - 2))" "${items[@]}"
            [[ "$PK_PICKER_ACTION" == cancel ]] && cancel_setup
            selection="${actions[$PK_PICKER_RESULT]}"
        else
            printf '\n◇ Review setup\n  Profile: %s\n  Task tracking: %s\n  AI hosts: %s\n' "$selected_profile" "$selected_tracking" "$selected_hosts"
            for selection in "${!items[@]}"; do printf '  %s) %s\n' "$((selection + 1))" "${items[$selection]}"; done
            read -r -p "Choose an option, or q to cancel: " selection
            [[ "$selection" =~ ^[Qq]$ ]] && cancel_setup
            if [[ ! "$selection" =~ ^[0-9]+$ ]] || [[ "$selection" -lt 1 ]] || [[ "$selection" -gt "${#items[@]}" ]]; then
                printf 'Please choose one of the listed options.\n'
                continue
            fi
            selection="${actions[$((selection - 1))]}"
        fi
        case "$selection" in
            profile) PROFILE_SET=0; choose_profile ;;
            tracking) TRACKING_SET=0; choose_tracking ;;
            hosts) HOST_SET=0; choose_hosts ;;
            install) return 0 ;;
            cancel) cancel_setup ;;
        esac
    done
}

# Default profile
PROFILE="balanced"
PROFILE_SET=0
EXPERIMENTAL=0
TRACKING="local"
TRACKING_SET=0
TRACKING_PROJECTION=""
HOSTS=""
HOST_SET=0
PRESET=""
PRESET_SET=0
STRIP_DIRECTIVES=0
DRY_RUN=0
RECONFIGURE=0
EXTRA_TARGETS=()
PROJECT_ROOT=""

# Canonical path resolution and containment verification (F04 - P2)
resolve_canonical_path() {
    local target="$1"
    if command -v realpath >/dev/null 2>&1; then
        local rp
        rp=$(realpath -m "$target" 2>/dev/null) && [[ -n "$rp" ]] && { echo "$rp"; return 0; }
    fi
    local p="$target"
    [[ "$p" != /* ]] && p="$PWD/$p"

    local hops=0
    while [[ $hops -lt 25 ]]; do
        hops=$((hops + 1))
        if [[ -L "$p" ]]; then
            local link parent
            link=$(readlink "$p") || break
            parent=$(dirname "$p")
            case "$link" in
                /*) p="$link" ;;
                *) p="$parent/$link" ;;
            esac
        else
            local parent base phys_parent
            parent=$(dirname "$p")
            base=$(basename "$p")
            if [[ -d "$parent" ]]; then
                phys_parent=$(builtin cd "$parent" 2>/dev/null && pwd -P)
                if [[ -n "$phys_parent" ]]; then
                    p="$phys_parent/$base"
                    [[ -L "$p" ]] && continue
                fi
            fi
            break
        fi
    done

    local IFS="/"
    read -r -a raw_parts <<< "$p"
    local norm_parts=()
    for part in "${raw_parts[@]}"; do
        if [[ -z "$part" || "$part" == "." ]]; then
            continue
        elif [[ "$part" == ".." ]]; then
            if [[ ${#norm_parts[@]} -gt 0 ]]; then
                unset 'norm_parts[${#norm_parts[@]}-1]'
                norm_parts=("${norm_parts[@]}")
            fi
        else
            norm_parts+=("$part")
        fi
    done
    local result=""
    for part in "${norm_parts[@]}"; do
        result="$result/$part"
    done
    echo "${result:-/}"
}

is_path_contained() {
    local root="$1"
    local target="$2"
    local canon_root canon_target
    canon_root=$(resolve_canonical_path "$root")
    canon_target=$(resolve_canonical_path "$target")
    canon_root="${canon_root%/}"
    if [[ "$canon_target" == "$canon_root" || "$canon_target" == "$canon_root"/* ]]; then
        return 0
    fi
    return 1
}

get_file_mode() {
    stat -L -c '%a' "$1" 2>/dev/null || stat -L -f '%Lp' "$1" 2>/dev/null || true
}

# File identity (device:inode) — the only way to detect a hard link: canonicalization
# resolves symlinks, but a hard link has no link target to resolve (#818). GNU and
# BSD/macOS stat differ only in the flag; an empty result skips the identity checks
# instead of failing the strip, so an exotic stat degrades to the path-only behaviour.
get_file_identity() {
    stat -L -c '%d:%i' "$1" 2>/dev/null || stat -L -f '%d:%i' "$1" 2>/dev/null || true
}

# Known host -> directive file map (defined early: arg parsing validates against it).
# Probes are best-effort suggestions only; the TTY menu (or --host=) is authoritative.
host_file() {
    case "$1" in
        agents) echo "AGENTS.md" ;;
        claude) echo "CLAUDE.md" ;;
        opencode) echo ".opencode/rules.md" ;;
        cursor) echo ".cursorrules" ;;
        # gemini shares AGENTS.md: agy discovers both AGENTS.md and GEMINI.md and
        # dedupes by resolved path, so writing both injects the directive twice
        # (docs/HOST-CONFORMANCE.md section 4, issue #764).
        gemini) echo "AGENTS.md" ;;
        # codex reads AGENTS.md too (OpenAI Codex CLI), so it has no separate
        # host file; the universal target already covers it.
        codex) echo "AGENTS.md" ;;
        windsurf) echo ".windsurfrules" ;;
        copilot) echo ".github/copilot-instructions.md" ;;
        cline) echo ".clinerules" ;;
        trae) echo ".traerules" ;;
        aider) echo "CONVENTIONS.md" ;;
        *) echo "" ;;
    esac
}
KNOWN_HOSTS="claude opencode cursor gemini codex windsurf copilot cline trae aider"

# Parse args: flags + optional positional project root
for arg in "$@"; do
    case "$arg" in
        --lite)
            PROFILE="lite"
            PROFILE_SET=1
            ;;
        --balanced)
            PROFILE="balanced"
            PROFILE_SET=1
            ;;
        --turbo)
            PROFILE="turbo"
            PROFILE_SET=1
            ;;
        --solo-fast)
            PRESET="solo-fast"
            PRESET_SET=1
            ;;
        --experimental)
            EXPERIMENTAL=1
            ;;
        --tracking=*)
            TRACKING="${arg#--tracking=}"
            case "$TRACKING" in
                local|github|jira|linear) TRACKING_SET=1 ;;
                *) echo -e "\033[0;31m[!] Unknown tracking: $TRACKING (use local|github|jira|linear)\033[0m" >&2; exit 1 ;;
            esac
            ;;
        --engine-version=*)
            # Recorded, not applied: precedence is git metadata, then this flag, then
            # the identity the project already carries (#819).
            ENGINE_VERSION_EXPLICIT="${arg#--engine-version=}"
            ;;
        --host=*)
            HOSTS="${arg#--host=}"
            HOST_SET=1
            ;;
        --add-host=*)
            ADD_HOST="${arg#--add-host=}"
            if [[ -z "$(host_file "$ADD_HOST")" ]]; then
                echo -e "\033[0;31m[!] Unknown host: $ADD_HOST (use one of: agents,${KNOWN_HOSTS// /,})\033[0m" >&2; exit 1
            fi
            HOSTS="agents,$ADD_HOST"
            HOST_SET=1
            if [[ "$(host_file "$ADD_HOST")" == "AGENTS.md" ]]; then
                echo -e "  \033[0;90m$ADD_HOST reads AGENTS.md, which the universal target already covers — no separate host file is written\033[0m"
            fi
            ;;
        --target=*)
            TARGET_PATH="${arg#--target=}"
            case "$TARGET_PATH" in
                /*|..|../*|..\\*|*/..|*\\..|*/../*|*\\..\\*|*/..\\*|*\\../*)
                    echo -e "\033[0;31m[!] --target must be a project-relative path without '..': $TARGET_PATH\033[0m" >&2; exit 1
                    ;;
            esac
            EXTRA_TARGETS+=("$TARGET_PATH")
            ;;
        --reconfigure)
            RECONFIGURE=1
            ;;
        --strip-directives)
            STRIP_DIRECTIVES=1
            ;;
        --dry-run)
            DRY_RUN=1
            ;;
        --help|-h)
            echo -e "\nPromptKit OS init.sh — 1-Click Setup\n"
            echo -e "Usage: ./init.sh [options] [project-root]\n"
            echo -e "Options:"
            echo -e "  --lite              Lite profile: 6 utility workflows (route, debug, commit, checkpoint, sync, profile) <1,500 tok, 80% value"
            echo -e "  --balanced          Balanced profile: the full workflow set, Level 0-3 adaptive ceremony (default)"
            echo -e "  --turbo             Turbo profile: Balanced + parallel subagent waves, up to ~2x measured token cost"
            echo -e "  --experimental      Required for --turbo, acknowledges experimental cost and warnings"
            echo -e "  --solo-fast         Solo/Fast preset: five-command loop, terse status lines, Level 2 Lite task records"
            echo -e "  --tracking=local|github|jira|linear  Task tracker (default: local; jira/linear = manual import, no auto-push)"
            echo -e "  --host=a,b,c        AI hosts to configure (comma-separated from: ${KNOWN_HOSTS// /,})"
            echo -e "  --add-host=name     Add one host to an existing install (agents = universal AGENTS.md)"
            echo -e "  --reconfigure       Force interactive host re-selection on existing installations"
            echo -e "  --target=rel/path  Custom directive file (project-relative, repeatable; e.g. docs/AI.md)"
            echo -e "  --strip-directives  Remove PromptKit directive blocks from host files and exit; keeps PROMPTKIT.md, docs/STATE.md and .promptkit/"
            echo -e "  --dry-run           With --strip-directives: report files that would change, write nothing"
            echo -e "  -h, --help          Show this help\n"
            echo -e "Profiles stored in PROMPTKIT.md as 'profile: lite|balanced|turbo'"
            echo -e "Interactive: Arrow keys move, Enter selects, Space toggles checkboxes, q cancels; final review lets you edit choices."
            echo -e "Preflight opt-out: PROMPTKIT_NO_PREFLIGHT=1 skips advisory local security inspection (independent of picker)"
            echo -e "Env escape hatch: PROMPTKIT_NO_INTERACTIVE=1 skips the picker even in a TTY (use flags or Balanced default)"
            echo -e "Examples:"
            echo -e "  ./init.sh --lite"
            echo -e "  ./init.sh --balanced /path/to/project"
            echo -e "  ./init.sh --turbo --experimental\n"
            exit 0
            ;;
        --*)
            echo -e "\033[0;31m[!] Unknown flag: $arg\033[0m" >&2
            echo "Use --help for usage." >&2
            exit 1
            ;;
        *)
            if [[ -z "$PROJECT_ROOT" ]]; then
                if [[ -d "$arg" ]]; then
                    PROJECT_ROOT="$(cd "$arg" && pwd -P)"
                else
                    echo -e "\033[0;31m[!] Project root not found: $arg\033[0m" >&2
                    exit 1
                fi
            else
                echo -e "\033[0;31m[!] Multiple project roots provided: $PROJECT_ROOT and $arg\033[0m" >&2
                exit 1
            fi
            ;;
    esac
done

if [[ "$DRY_RUN" -eq 1 && "$STRIP_DIRECTIVES" -eq 0 ]]; then
    echo -e "\033[0;31m[!] --dry-run only applies to --strip-directives\033[0m" >&2
    exit 1
fi

# --strip-directives: remove complete PromptKit directive blocks from host
# files while preserving every other byte (line endings and EOF state
# included). Staging happens before any write, so a malformed marker aborts
# with nothing changed; backups live in the work dir so a failed write rolls
# back the files already touched. PROMPTKIT.md, docs/STATE.md and .promptkit/
# are user-owned and are never modified here.
strip_block_lines() {
    local file="$1" start_line="$2" end_line="$3" output="$4"
    : > "$output"
    if [[ "$start_line" -gt 1 ]]; then
        head -n "$((start_line - 1))" "$file" >> "$output"
    fi
    tail -n "+$((end_line + 1))" "$file" >> "$output" 2>/dev/null || true
}

restore_stripped_files() {
    local limit="$1" i=0
    while [[ "$i" -lt "$limit" ]]; do
        if [[ -f "${STRIP_BACKUPS[$i]}" ]]; then
            cp -p "${STRIP_BACKUPS[$i]}" "${STRIP_FILES[$i]}" 2>/dev/null || true
        fi
        i=$((i + 1))
    done
}

print_strip_removal_hint() {
    echo ""
    echo "PROMPTKIT.md, docs/STATE.md and .promptkit/ are yours and were not modified."
    if [[ -e "$PROJECT_ROOT/.promptkit/.git" ]]; then
        echo "This install is a git submodule. To remove the engine directory:"
        echo "  git submodule deinit .promptkit"
        echo "  git rm .promptkit"
    elif [[ -e "$PROJECT_ROOT/.promptkit" ]]; then
        echo "This install is a courier copy. To remove the engine directory:"
        echo "  rm -rf .promptkit"
    fi
}

strip_directives() {
    local work_dir
    work_dir="$(mktemp -d)"
    local CR=$'\r'
    local -a candidates=(
        "AGENTS.md"
        "CLAUDE.md"
        "GEMINI.md"
        ".cursorrules"
        ".cursor/rules/promptkit.mdc"
        ".windsurfrules"
        ".github/copilot-instructions.md"
        ".clinerules"
        ".clinerules/promptkit.md"
        ".traerules"
        ".opencode/rules.md"
        "CONVENTIONS.md"
    )
    local rel full canon canon_root canon_promptkit canon_state canon_kit seen index start_count end_count first_start first_end staged_file action
    local identity protected_ids seen_ids protected_path protected_identity kit_file
    if [[ ${#EXTRA_TARGETS[@]} -gt 0 ]]; then
        for rel in "${EXTRA_TARGETS[@]}"; do
            candidates+=("$rel")
        done
    fi

    # Canonicalize the project root and the user-owned paths before inspecting
    # any candidate, so an alias (./PROMPTKIT.md, docs/./STATE.md, docs//STATE.md,
    # a Windows separator variant, or an in-repo symlink) cannot slip past the
    # protection check into the strip path.
    canon_root="$(resolve_canonical_path "$PROJECT_ROOT")"
    canon_promptkit="$(resolve_canonical_path "$canon_root/PROMPTKIT.md")"
    canon_state="$(resolve_canonical_path "$canon_root/docs/STATE.md")"
    canon_kit="$(resolve_canonical_path "$canon_root/.promptkit")"

    # Hard-link protection (#818): a canonical path cannot distinguish a hard link from
    # its twin, so record the identity of every path strip mode must never rewrite — the
    # two protected files plus everything inside the kit. Empty stat output leaves the
    # list empty and degrades to the path-only checks instead of failing the strip.
    protected_ids=$'\n'
    for protected_path in "$canon_promptkit" "$canon_state"; do
        if [[ -f "$protected_path" ]]; then
            protected_identity="$(get_file_identity "$protected_path")"
            if [[ -n "$protected_identity" ]]; then
                protected_ids="$protected_ids$protected_identity"$'\n'
            fi
        fi
    done
    if [[ -d "$canon_kit" ]]; then
        while IFS= read -r -d '' kit_file; do
            protected_identity="$(get_file_identity "$kit_file")"
            if [[ -n "$protected_identity" ]]; then
                protected_ids="$protected_ids$protected_identity"$'\n'
            fi
        done < <(find "$canon_kit" -type f -print0 2>/dev/null)
    fi
    seen_ids=$'\n'

    STRIP_FILES=()
    STRIP_ACTIONS=()
    STRIP_STAGED=()
    STRIP_BACKUPS=()
    seen=$'\n'
    index=0
    for rel in "${candidates[@]}"; do
        full="$PROJECT_ROOT/$rel"
        [[ -f "$full" ]] || continue
        canon="$(resolve_canonical_path "$full")"
        if [[ "$canon" == "$canon_promptkit" || "$canon" == "$canon_state" ]]; then
            echo "Error: --strip-directives never modifies $rel: it resolves to a protected PromptKit path that is user-owned. Nothing was changed." >&2
            rm -rf "$work_dir"
            exit 1
        fi
        if [[ "$canon" == "$canon_kit" || "$canon" == "$canon_kit"/* ]]; then
            echo "Error: --strip-directives never modifies $rel: it resolves inside the protected .promptkit/ directory. Nothing was changed." >&2
            rm -rf "$work_dir"
            exit 1
        fi
        if ! is_path_contained "$PROJECT_ROOT" "$full"; then
            echo "Error: Refusing to strip $rel: it resolves outside the project root. Nothing was changed." >&2
            rm -rf "$work_dir"
            exit 1
        fi
        # A hard link shares the inode, not the path: canonicalization cannot see it, so
        # compare the underlying file identity before planning any write (#818).
        if [[ -f "$canon_promptkit" && "$full" -ef "$canon_promptkit" ]] \
            || [[ -f "$canon_state" && "$full" -ef "$canon_state" ]]; then
            echo "Error: --strip-directives never modifies $rel: it is a hard link to a protected PromptKit path that is user-owned. Nothing was changed." >&2
            rm -rf "$work_dir"
            exit 1
        fi
        identity="$(get_file_identity "$full")"
        if [[ -n "$identity" ]]; then
            case "$protected_ids" in
                *$'\n'"$identity"$'\n'*)
                    echo "Error: --strip-directives never modifies $rel: it is a hard link inside the protected .promptkit/ directory. Nothing was changed." >&2
                    rm -rf "$work_dir"
                    exit 1
                    ;;
            esac
            # Two host names hard-linked to one file are one file: strip and back it up
            # once, never twice under two names.
            case "$seen_ids" in
                *$'\n'"$identity"$'\n'*) continue ;;
            esac
            seen_ids="$seen_ids$identity"$'\n'
        fi
        case "$seen" in
            *$'\n'"$canon"$'\n'*) continue ;;
        esac
        seen="$seen$canon"$'\n'

        start_count="$(grep -E -c "^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*${CR}?$" "$full" 2>/dev/null || true)"
        end_count="$(grep -E -c "^[[:space:]]*<!-- PROMPTKIT_END -->[[:space:]]*${CR}?$" "$full" 2>/dev/null || true)"
        if [[ "$start_count" -eq 0 && "$end_count" -eq 0 ]]; then
            continue
        fi
        if [[ "$start_count" -ne 1 || "$end_count" -ne 1 ]]; then
            echo "Error: Cannot strip $rel: expected exactly one complete PromptKit directive block with START before END. Nothing was changed." >&2
            rm -rf "$work_dir"
            exit 1
        fi
        first_start="$(grep -n -E "^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*${CR}?$" "$full" | head -n 1 | cut -d: -f1)"
        first_end="$(grep -n -E "^[[:space:]]*<!-- PROMPTKIT_END -->[[:space:]]*${CR}?$" "$full" | head -n 1 | cut -d: -f1)"
        if [[ "$first_start" -ge "$first_end" ]]; then
            echo "Error: Cannot strip $rel: expected exactly one complete PromptKit directive block with START before END. Nothing was changed." >&2
            rm -rf "$work_dir"
            exit 1
        fi

        staged_file="$work_dir/staged_$index"
        strip_block_lines "$full" "$first_start" "$first_end" "$staged_file"
        if grep -q '[^[:space:]]' "$staged_file"; then
            action="strip"
        else
            action="delete"
        fi
        STRIP_FILES+=("$full")
        STRIP_ACTIONS+=("$action")
        STRIP_STAGED+=("$staged_file")
        index=$((index + 1))
    done

    local total=${#STRIP_FILES[@]} i
    if [[ "$total" -eq 0 ]]; then
        echo "No PromptKit directive blocks found in this project."
        print_strip_removal_hint
        rm -rf "$work_dir"
        return 0
    fi

    if [[ "$DRY_RUN" -eq 1 ]]; then
        for (( i=0; i<total; i++ )); do
            rel="${STRIP_FILES[$i]#"$PROJECT_ROOT"/}"
            if [[ "${STRIP_ACTIONS[$i]}" == "delete" ]]; then
                printf '  would delete %s (holds only the PromptKit block)\n' "$rel"
            else
                printf '  would strip %s\n' "$rel"
            fi
        done
        printf 'Dry run: %d file(s) would change. Nothing was written.\n' "$total"
        print_strip_removal_hint
        rm -rf "$work_dir"
        return 0
    fi

    for (( i=0; i<total; i++ )); do
        STRIP_BACKUPS[$i]="$work_dir/backup_$i"
        if ! cp -p "${STRIP_FILES[$i]}" "${STRIP_BACKUPS[$i]}"; then
            echo "Error: Could not back up ${STRIP_FILES[$i]#"$PROJECT_ROOT"/}; nothing was changed." >&2
            rm -rf "$work_dir"
            exit 1
        fi
    done

    for (( i=0; i<total; i++ )); do
        rel="${STRIP_FILES[$i]#"$PROJECT_ROOT"/}"
        if [[ "${STRIP_ACTIONS[$i]}" == "delete" ]]; then
            if ! rm -f "${STRIP_FILES[$i]}"; then
                echo "Error: Could not delete $rel; restoring the files already changed." >&2
                restore_stripped_files $((i + 1))
                rm -rf "$work_dir"
                exit 1
            fi
            printf '  deleted %s (held only the PromptKit block)\n' "$rel"
        else
            if ! cat "${STRIP_STAGED[$i]}" > "${STRIP_FILES[$i]}"; then
                echo "Error: Could not write $rel; restoring the files already changed." >&2
                restore_stripped_files $((i + 1))
                rm -rf "$work_dir"
                exit 1
            fi
            printf '  stripped %s\n' "$rel"
        fi
    done
    printf 'Removed PromptKit directives from %d file(s).\n' "$total"
    print_strip_removal_hint
    rm -rf "$work_dir"
}


# Resolve PROJECT_ROOT if not provided via positional arg
if [[ -z "$PROJECT_ROOT" ]]; then
    if [[ "$DIR_NAME" == ".promptkit" || "$DIR_NAME" == "promptkit" ]]; then
        PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"
    else
        PROJECT_ROOT="$(pwd -P)"
    fi
fi

# Strip mode writes only host files, never PROMPTKIT.md/docs/STATE.md/.promptkit,
# and exits before any install staging or generation runs.
if [[ "$STRIP_DIRECTIVES" -eq 1 ]]; then
    strip_directives
    exit 0
fi

# Install mode only: settle the engine identity once PROJECT_ROOT and the flags are
# known (#819). Strip mode must never read docs/STATE.md or host files, so this call
# stays below that exit.
resolve_engine_identity_after_args

# Fresh-project detection (before any writes): a project with no tracked files
# (git) or no non-hidden top-level entries (non-git) has no code yet, so the
# install hint should point at pk:onboard repo intake instead of assuming an
# existing codebase. A missing or failing git probe degrades to the non-git
# check, so a broken git binary can never fail the install here.
#
# Installer-owned paths are not project content: the courier extracts the kit
# into .promptkit/ before running the installer, and a submodule install adds a
# .promptkit gitlink plus .gitmodules. Counting either as "the project has code"
# would suppress the hint in exactly the two flows a fresh project uses, so both
# are excluded from the tracked, dirty, and non-git entry counts.
FRESH_PROJECT=0
if git -C "$PROJECT_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if [[ -z "$(git -C "$PROJECT_ROOT" ls-files -- . ':!.promptkit' ':!.gitmodules' 2>/dev/null | head -n 1)" ]] \
        && [[ -z "$(git -C "$PROJECT_ROOT" status --porcelain -- . ':!.promptkit' ':!.gitmodules' 2>/dev/null | head -n 1)" ]]; then
        FRESH_PROJECT=1
    fi
else
    shopt -s nullglob dotglob
    fresh_entries=("$PROJECT_ROOT"/*)
    shopt -u dotglob nullglob
    fresh_count=0
    for fresh_entry in "${fresh_entries[@]}"; do
        case "${fresh_entry##*/}" in
            .promptkit|.gitmodules) continue ;;
        esac
        fresh_count=$((fresh_count + 1))
    done
    if [[ "$fresh_count" -eq 0 ]]; then
        FRESH_PROJECT=1
    fi
fi

# Keep installed settings on update re-runs (flags always win over installed values)
if [[ "$PROFILE_SET" -eq 0 ]]; then
    installed_profile="$(grep -E '^profile:[[:space:]]' "$PROJECT_ROOT/PROMPTKIT.md" 2>/dev/null | tail -n 1 | awk '{print $2}' || true)"
    case "$installed_profile" in
        lite|balanced)
            PROFILE="$installed_profile"; PROFILE_SET=1
            echo -e "  Keeping installed profile: $PROFILE (pass --lite/--balanced/--turbo to change)" ;;
        turbo)
            PROFILE="turbo"; EXPERIMENTAL=1; PROFILE_SET=1
            echo -e "  Keeping installed profile: turbo (previously acknowledged --experimental)" ;;
    esac
fi
if [[ "$TRACKING_SET" -eq 0 ]]; then
    installed_tracking="$(grep -E '^tracking:[[:space:]]' "$PROJECT_ROOT/PROMPTKIT.md" 2>/dev/null | tail -n 1 | awk '{print $2}' || true)"
    case "$installed_tracking" in
        local|github|jira|linear)
            TRACKING="$installed_tracking"; TRACKING_SET=1
            if [[ "$TRACKING" == "local" ]]; then
                TRACKING_PROJECTION="$(grep -E '^projection:[[:space:]]' "$PROJECT_ROOT/PROMPTKIT.md" 2>/dev/null | tail -n 1 | awk '{print $2}' || true)"
                [[ "$TRACKING_PROJECTION" != "github" ]] && TRACKING_PROJECTION=""
            fi
            echo -e "  Keeping installed tracker: $TRACKING${TRACKING_PROJECTION:+ + $TRACKING_PROJECTION projection} (pass --tracking= to change)" ;;
    esac
fi
if [[ "$HOST_SET" -eq 0 && "$RECONFIGURE" -eq 0 && -f "$PROJECT_ROOT/PROMPTKIT.md" ]]; then
    installed_hosts=""
    for h in $KNOWN_HOSTS; do
        # gemini and codex map to AGENTS.md, so an AGENTS.md-only install would
        # otherwise re-detect as one of them instead of the universal target.
        if [[ "$h" == "gemini" || "$h" == "codex" ]]; then
            continue
        fi
        hf="$(host_file "$h")"
        if [[ -n "$hf" && -f "$PROJECT_ROOT/$hf" ]]; then
            installed_hosts="$installed_hosts $h"
        elif [[ "$h" == "cline" && (-f "$PROJECT_ROOT/.clinerules" || -f "$PROJECT_ROOT/.clinerules/promptkit.md") ]]; then
            installed_hosts="$installed_hosts $h"
        elif [[ "$h" == "cursor" && (-f "$PROJECT_ROOT/.cursorrules" || -f "$PROJECT_ROOT/.cursor/rules/promptkit.mdc") ]]; then
            installed_hosts="$installed_hosts $h"
        fi
    done
    installed_hosts="${installed_hosts# }"
    if [[ -z "$installed_hosts" && -f "$PROJECT_ROOT/AGENTS.md" ]]; then
        installed_hosts="agents"
    fi
    if [[ -n "$installed_hosts" ]]; then
        HOSTS="$(echo "$installed_hosts" | tr ' ' ',')"
        HOST_SET=1
        echo -e "  Keeping installed hosts: $HOSTS (pass --host= or --reconfigure to change)"
    fi
fi

# Interactive TTY picker when no profile flag provided (visual decision for onboarding)
if [[ "$PROFILE_SET" -eq 0 && "$EXPERIMENTAL" -eq 0 || "$TRACKING_SET" -eq 0 ]]; then
    show_setup_banner
fi
if [[ "$PROFILE_SET" -eq 0 && "$EXPERIMENTAL" -eq 0 && "$PICKER_TTY" -eq 1 ]]; then
    choose_profile
fi

# Interactive tracker picker (visual decision for onboarding, step 2)
if [[ "$TRACKING_SET" -eq 0 && "$PICKER_TTY" -eq 1 ]]; then
    choose_tracking
fi

# Validate turbo requires experimental
if [[ "$PROFILE" == "turbo" && "$EXPERIMENTAL" -eq 0 ]]; then
    echo -e "\n\033[0;31m[!] --turbo requires --experimental flag\033[0m" >&2
    echo -e "   Turbo uses parallel subagent waves (up to ~2x measured token cost) and is experimental." >&2
    echo -e "   It still requires human approval for Level 3 (releases/tags/deploys)." >&2
    echo -e "   Run: ./init.sh --turbo --experimental [project-root]\n" >&2
    exit 1
fi

DOC_DIRS=(
    "docs/tasks"
    "docs/specs"
    "docs/adrs"
    "docs/tests"
)

PROJECT_PROFILE="$PROJECT_ROOT/PROMPTKIT.md"
TEMPLATE_PROFILE="$SCRIPT_DIR/templates/project-profile-template.md"
DESIGN_PROFILE="$PROJECT_ROOT/DESIGN.md"
DOCS_DIR="$PROJECT_ROOT/docs"
STATE_TRACKER="$DOCS_DIR/STATE.md"
TEMPLATE_STATE="$SCRIPT_DIR/templates/state-tracker-template.md"
GITHUB_DIR="$PROJECT_ROOT/.github"
PR_TEMPLATE_TARGET="$GITHUB_DIR/pull_request_template.md"
TEMPLATE_PR="$SCRIPT_DIR/templates/pull-request-template.md"
ISSUE_TEMPLATE_DIR="$GITHUB_DIR/ISSUE_TEMPLATE"
TASK_TEMPLATE_TARGET="$ISSUE_TEMPLATE_DIR/task.md"
TEMPLATE_TASK="$SCRIPT_DIR/templates/github-issue-template.md"

if [[ -f "$DESIGN_PROFILE" ]]; then
    echo -e "  \033[0;90m[✓] DESIGN.md detected (brand identity & anti-slop rules)\\033[0m"
fi

# 2. Host probing + selection (which AI assistants get directive files)
if [[ "$HOST_SET" -eq 1 ]]; then
    for h in ${HOSTS//,/ }; do
        if [[ -z "$(host_file "$h")" ]]; then
            echo -e "\033[0;31m[!] Unknown host: $h (use comma-separated from: ${KNOWN_HOSTS// /,}) \033[0m" >&2; exit 1
        fi
    done
fi
DETECTED_HOSTS=""
probe_host() {
    local hf
    hf="$(host_file "$1")"
    if [[ -n "$hf" && -f "$PROJECT_ROOT/$hf" ]]; then
        return 0
    fi
    if [[ "$1" == "cline" && (-f "$PROJECT_ROOT/.clinerules" || -f "$PROJECT_ROOT/.clinerules/promptkit.md") ]]; then
        return 0
    fi
    if [[ "$1" == "cursor" && (-f "$PROJECT_ROOT/.cursorrules" || -f "$PROJECT_ROOT/.cursor/rules/promptkit.mdc") ]]; then
        return 0
    fi
    case "$1" in
        claude) command -v claude >/dev/null 2>&1 ;;
        opencode) command -v opencode >/dev/null 2>&1 || [[ -d "$HOME/.config/opencode" ]] ;;
        cursor) command -v cursor >/dev/null 2>&1 || [[ -d "$HOME/.cursor" ]] ;;
        gemini) command -v gemini >/dev/null 2>&1 ;;
        codex) command -v codex >/dev/null 2>&1 ;;
        windsurf) command -v windsurf >/dev/null 2>&1 || [[ -d "$HOME/.windsurf" ]] ;;
        copilot) command -v copilot >/dev/null 2>&1 ;;
        cline) [[ -d "$HOME/.config/cline" ]] || [[ -d "$HOME/.cline" ]] ;;
        trae) command -v trae >/dev/null 2>&1 ;;
        aider) command -v aider >/dev/null 2>&1 ;;
    esac
}
if [[ "$HOST_SET" -eq 0 ]]; then
    for h in $KNOWN_HOSTS; do
        if probe_host "$h"; then
            DETECTED_HOSTS="$DETECTED_HOSTS $h"
        fi
    done
    DETECTED_HOSTS="${DETECTED_HOSTS# }"
fi
if [[ "$HOST_SET" -eq 0 && "$PICKER_TTY" -eq 0 ]]; then
    if [[ "$(echo "$DETECTED_HOSTS" | wc -w)" -eq 1 ]]; then
        HOSTS="$DETECTED_HOSTS"
        HOST_SET=1
    fi
fi
if [[ "$HOST_SET" -eq 0 && "$PICKER_TTY" -eq 1 ]]; then
    choose_hosts
fi

if [[ "$PROFILE_INTERACTIVE" -eq 1 || "$TRACKING_INTERACTIVE" -eq 1 || "$HOST_INTERACTIVE" -eq 1 ]]; then
    review_setup
fi

echo -e "\n\033[0;36m🚀 Initializing PromptKit OS ($PROFILE profile)...\033[0m"
echo -e "   Host Project: $PROJECT_ROOT"
echo -e "   Engine Path:  $SCRIPT_DIR"
echo -e "   Profile:      $PROFILE"
echo -e "   Tracking:     $TRACKING"
if [[ "$PROFILE" == "turbo" ]]; then
    echo -e "   \033[0;33m⚠️  Turbo: up to ~2x measured token cost, experimental, parallel waves. Human approval still required for L3.\033[0m"
fi
if [[ "$PROFILE" == "lite" ]]; then
    echo -e "   \033[0;32m✨ Lite: 6 utility workflows, <1,500 tok, 80% value — perfect for onboarding\033[0m"
fi
echo ""

if [[ "${PROMPTKIT_NO_PREFLIGHT:-}" == "1" ]]; then
    printf '%s\n' 'PREFLIGHT|SKIPPED|USER_OPT_OUT'
else
    if bash "$SCRIPT_DIR/scripts/check-harness-security.sh" "$PROJECT_ROOT"; then
        :
    else
        printf '%s\n' 'PREFLIGHT|ADVISORY|Review findings or incomplete checks; installation continues'
    fi
fi

# 3. Detect Agent Files or Default to AGENTS.md
AGENT_FILES=(
    "AGENTS.md"
    "CLAUDE.md"
    # GEMINI.md is deliberately absent: gemini resolves to AGENTS.md, and a
    # pre-existing GEMINI.md must not be picked up as an injection target or the
    # directive lands in both files again (issue #764). --target=GEMINI.md still
    # works when a project deliberately wants that file.
    ".cursorrules"
    ".cursor/rules/promptkit.mdc"
    ".windsurfrules"
    ".github/copilot-instructions.md"
    ".clinerules"
    ".clinerules/promptkit.md"
    ".traerules"
    ".opencode/rules.md"
    "CONVENTIONS.md"
)

is_managed_destination() {
    local candidate="$1"
    local canon_cand canon_m m
    canon_cand=$(resolve_canonical_path "$candidate")
    for m in "$PROJECT_PROFILE" "$STATE_TRACKER" "$PR_TEMPLATE_TARGET" "$TASK_TEMPLATE_TARGET"; do
        canon_m=$(resolve_canonical_path "$m")
        if [[ "$canon_cand" == "$canon_m" ]]; then
            return 0
        fi
    done
    return 1
}

add_target_unique() {
    local want="$1"
    local canon_want canon_t t
    canon_want=$(resolve_canonical_path "$want")
    for t in "${TARGETS_FOUND[@]}"; do
        canon_t=$(resolve_canonical_path "$t")
        if [[ "$canon_t" == "$canon_want" ]]; then
            return 1
        fi
    done
    TARGETS_FOUND+=("$want")
    return 0
}

TARGETS_FOUND=()
for file in "${AGENT_FILES[@]}"; do
    target_path="$PROJECT_ROOT/$file"
    if [[ -d "$target_path" ]]; then
        if [[ "$file" == ".clinerules" ]]; then
            add_target_unique "$target_path/promptkit.md" || true
        fi
    elif [[ -f "$target_path" ]]; then
        add_target_unique "$target_path" || true
    fi
done

# Custom --target paths (F06 - P2)
if [[ ${#EXTRA_TARGETS[@]} -gt 0 ]]; then
    for xp in "${EXTRA_TARGETS[@]}"; do
        xfull="$PROJECT_ROOT/$xp"
        if is_managed_destination "$xfull"; then
            echo "Error: Custom target cannot be a managed PromptKit OS file: $xp" >&2
            exit 1
        fi
        if [[ -d "$xfull" ]]; then
            echo "Error: Target destination cannot be a directory: $xp" >&2
            exit 1
        fi
        if add_target_unique "$xfull"; then
            echo -e "  \033[0;32m[+]\\033[0m Added custom target: $xp"
        fi
    done
fi

ensure_target() {
    local rel="$1"
    local want="$PROJECT_ROOT/$rel"
    if [[ "$rel" == ".clinerules" ]]; then
        if [[ -f "$want" ]]; then
            :
        elif [[ -d "$want" ]]; then
            want="$want/promptkit.md"
        else
            want="$want/promptkit.md"
        fi
    fi
    add_target_unique "$want"
}

FRESH=0
if [[ ${#TARGETS_FOUND[@]} -eq 0 ]]; then
    FRESH=1
fi
if [[ "$HOST_SET" -eq 1 && -n "$HOSTS" ]]; then
    for h in ${HOSTS//,/ }; do
        if ensure_target "$(host_file "$h")"; then
            echo -e "  \033[0;32m[+]\\033[0m Added host configuration: $(host_file "$h")"
        fi
    done
fi
if [[ "$FRESH" -eq 1 ]]; then
    ensure_target "AGENTS.md" >/dev/null || true
    if [[ "$HOST_SET" -eq 1 && -n "$HOSTS" ]]; then
        for h in ${HOSTS//,/ }; do
            rel="$(host_file "$h")"
            [[ "$rel" == "AGENTS.md" ]] && continue
            ensure_target "$rel" >/dev/null || true
        done
    else
        ensure_target "CLAUDE.md" >/dev/null || true
    fi
    created=""
    for t in "${TARGETS_FOUND[@]}"; do
        created="$created ${t#"$PROJECT_ROOT"/}"
    done
    echo -e "  \033[0;32m[+]\\033[0m Created default agent configurations:$created"
fi

# 4. Containment Verification (F04 - P2)
ALL_DESTINATIONS=("$PROJECT_PROFILE" "$STATE_TRACKER" "$PR_TEMPLATE_TARGET" "$TASK_TEMPLATE_TARGET" "${TARGETS_FOUND[@]}")
for dest in "${ALL_DESTINATIONS[@]}"; do
    if ! is_path_contained "$PROJECT_ROOT" "$dest"; then
        rel_dest="${dest#"$PROJECT_ROOT"/}"
        echo "Error: Target destination escapes project root: $rel_dest" >&2
        exit 1
    fi
done

# 5. Directive Block Template Preparation
# The kit reference is project-relative only when the kit sits strictly inside
# the project. A bare string prefix also matches a sibling directory (project
# "$X/pro", kit "$X/project"), which leaves the absolute source path in
# KIT_DIR_REL: the template then renders it as ".//abs/path" and the banner
# advertises a foreign checkout. When the kit root IS the project root, "." is
# the only truthful relative reference.
KIT_DIR_REL=".promptkit"
if [[ "$SCRIPT_DIR" == "$PROJECT_ROOT" ]]; then
    KIT_DIR_REL="."
elif [[ "$SCRIPT_DIR" == "$PROJECT_ROOT"/* ]]; then
    KIT_DIR_REL="${SCRIPT_DIR#"$PROJECT_ROOT"/}"
fi

# Kit staging awareness: the directive references $KIT_DIR_REL/workflows/...;
# when the engine ran from outside the project and nothing staged the kit at
# .promptkit/ (courier or submodule), those references dangle. The upgrade
# hints must not point at a path that does not exist in the project, so the
# summary warns and names the staging commands instead.
#
# "Staged" means a COMPLETE kit, not merely the files this summary happens to
# name: anywhere the directive, the workflows, and the shipped scripts are used
# together, a copy missing one of them fails at the first command that needs it.
# Completeness is defined by scripts/setup-assert-files.txt — the same manifest
# the install-door assert (scripts/check-setup-assert.sh) validates — so there
# stays one definition of "a complete kit" instead of a third hand-maintained
# list that drifts. A missing manifest is itself an incomplete kit, so this
# check fails toward the warning rather than advertising an upgrade path it
# cannot verify.
KIT_DANGLING=0
# KIT_PARTIAL separates the two dangling cases, because the recovery differs:
# nothing at .promptkit/ can be staged by the documented commands, while an
# incomplete copy must be removed first — the courier refuses a non-empty
# destination without --force, and "git submodule add" refuses an existing
# directory outright.
KIT_PARTIAL=0
# KIT_DOOR records which delivery door produced the copy at .promptkit/, because
# the recovery command differs per door: a registered git submodule is restored
# in place by "git submodule update --init --force", while a courier tarball has
# no upstream to pull from and must be replaced.
#
# Registration is a property of the PARENT repository, not of the kit directory:
# a submodule that was never initialized, or whose directory was deleted, still
# has a gitlink recorded in the parent index and a path in .gitmodules, but no
# .promptkit/.git to find. Testing only for that entry mislabels both states as
# a courier copy and then advises "rm -rf .promptkit" for a checkout that
# "git submodule update --init --force" restores in place.
#
# Both probes run from the project root WITHOUT a .git guard: git resolves the
# enclosing work tree from any subdirectory, so a project root nested inside a
# monorepo (apps/demo) has no .git and no .gitmodules of its own while
# "git -C apps/demo ls-files -s -- .promptkit" still reports the gitlink. The
# .gitmodules fallback resolves the TOPLEVEL file and compares against the
# toplevel-relative path (prefix + rel), because a nested .gitmodules records
# "submodule.apps/demo/.promptkit.path apps/demo/.promptkit".
kit_registered_submodule() {
    local proj="$1" rel="$2" out meta path line top prefix full
    command -v git >/dev/null 2>&1 || return 1
    out=$(GIT_OPTIONAL_LOCKS=0 git -C "$proj" -c core.fsmonitor=false ls-files -s -- "$rel" 2>/dev/null) || out=""
    while IFS=$'\t' read -r meta path; do
        [[ -z "$path" || "$path" != "$rel" ]] && continue
        [[ "${meta%% *}" == "160000" ]] && return 0
    done <<< "$out"
    top=$(GIT_OPTIONAL_LOCKS=0 git -C "$proj" -c core.fsmonitor=false rev-parse --show-toplevel 2>/dev/null) || top=""
    [[ -z "$top" || ! -f "$top/.gitmodules" ]] && return 1
    prefix=$(GIT_OPTIONAL_LOCKS=0 git -C "$proj" -c core.fsmonitor=false rev-parse --show-prefix 2>/dev/null) || prefix=""
    full="${prefix}${rel}"
    out=$(git config -f "$top/.gitmodules" --get-regexp '^submodule\..*\.path$' 2>/dev/null) || out=""
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        [[ "${line##* }" == "$full" ]] && return 0
    done <<< "$out"
    return 1
}

KIT_DOOR="none"
if [[ "$KIT_DIR_REL" == ".promptkit" ]]; then
    KIT_MANIFEST="$SCRIPT_DIR/scripts/setup-assert-files.txt"
    if [[ -d "$PROJECT_ROOT/.promptkit" ]]; then
        KIT_PARTIAL=1
    fi
    if [[ -e "$PROJECT_ROOT/.promptkit/.git" ]] || kit_registered_submodule "$PROJECT_ROOT" ".promptkit"; then
        KIT_DOOR="submodule"
    elif [[ "$KIT_PARTIAL" == "1" ]]; then
        KIT_DOOR="courier"
    fi
    if [[ ! -f "$PROJECT_ROOT/.promptkit/init.sh" || ! -f "$KIT_MANIFEST" ]]; then
        KIT_DANGLING=1
    else
        while IFS='|' read -r kit_rel kit_kind; do
            kit_rel="${kit_rel%$'\r'}"
            kit_kind="${kit_kind%$'\r'}"
            if [[ -z "$kit_rel" || "$kit_rel" == \#* ]]; then
                continue
            fi
            if [[ "$kit_kind" == "dir" ]]; then
                if [[ ! -d "$PROJECT_ROOT/.promptkit/$kit_rel" ]]; then
                    KIT_DANGLING=1
                fi
            elif [[ ! -f "$PROJECT_ROOT/.promptkit/$kit_rel" ]]; then
                KIT_DANGLING=1
            fi
        done < "$KIT_MANIFEST"
    fi
fi

if [[ "$PROFILE" == "lite" ]]; then
    TEMPLATE_DIRECTIVE="$SCRIPT_DIR/templates/agent-directive-lite-template.md"
    if [[ ! -f "$TEMPLATE_DIRECTIVE" ]]; then
        echo "Warning: Lite template not found, falling back to full template" >&2
        TEMPLATE_DIRECTIVE="$SCRIPT_DIR/templates/agent-directive-template.md"
    fi
else
    TEMPLATE_DIRECTIVE="$SCRIPT_DIR/templates/agent-directive-template.md"
fi

if [[ -f "$TEMPLATE_DIRECTIVE" ]]; then
    KIT_DIR_REL_SED="$(sed_replacement_escape "$KIT_DIR_REL")"
    ENGINE_VERSION_SED="$(sed_replacement_escape "$ENGINE_VERSION")"
    ENGINE_SHA_SED="$(sed_replacement_escape "$ENGINE_SHA")"
    DIRECTIVE="$(sed \
        -e "s|\\\$KIT_DIR_REL|$KIT_DIR_REL_SED|g" \
        -e "s|\\\$ENGINE_VERSION|$ENGINE_VERSION_SED|g" \
        -e "s|\\\$ENGINE_SHA|$ENGINE_SHA_SED|g" \
        "$TEMPLATE_DIRECTIVE")"
else
    echo "Error: Canonical directive template not found at $TEMPLATE_DIRECTIVE" >&2
    exit 1
fi

# 6. Pre-validation and Transformation Staging (F07 - P2)
STAGING_DIR="$(mktemp -d)"
cleanup_staging_only() {
    local rc=$?
    rm -rf "$STAGING_DIR"
    if [[ "$rc" -ne 0 && "$TX_STAGE" == "ENTERED" ]]; then
        tx_write_state "PRE_MUTATION_ABORT" || true
    fi
}
trap cleanup_staging_only EXIT

declare -a STAGED_TARGET_PATHS=()
declare -a STAGED_TARGET_MODES=()

target_idx=0
for target in "${TARGETS_FOUND[@]}"; do
    REL_TARGET="${target#"$PROJECT_ROOT"/}"
    CR=$'\r'
    LF=$'\n'
    CRLF=$'\r\n'
    has_start=0
    has_end=0
    if [[ -f "$target" ]]; then
        if grep -qE "^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*${CR}?$" "$target" 2>/dev/null; then has_start=1; fi
        if grep -qE "^[[:space:]]*<!-- PROMPTKIT_END -->[[:space:]]*${CR}?$" "$target" 2>/dev/null; then has_end=1; fi
    fi

    staged_target="$STAGING_DIR/target_$target_idx"
    target_idx=$((target_idx + 1))

    if [[ "$has_start" -eq 1 || "$has_end" -eq 1 ]]; then
        start_count="$(grep -E -c "^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*${CR}?$" "$target" 2>/dev/null || true)"
        end_count="$(grep -E -c "^[[:space:]]*<!-- PROMPTKIT_END -->[[:space:]]*${CR}?$" "$target" 2>/dev/null || true)"
        if [[ "$start_count" -ne 1 || "$end_count" -ne 1 ]]; then
            echo "Error: Cannot safely update $REL_TARGET: expected exactly one complete PromptKit directive block with START before END." >&2
            exit 1
        fi
        first_start="$(grep -n -E "^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*${CR}?$" "$target" | head -n 1 | cut -d: -f1)"
        first_end="$(grep -n -E "^[[:space:]]*<!-- PROMPTKIT_END -->[[:space:]]*${CR}?$" "$target" | head -n 1 | cut -d: -f1)"
        if [[ "$first_start" -ge "$first_end" ]]; then
            echo "Error: Cannot safely update $REL_TARGET: expected exactly one complete PromptKit directive block with START before END." >&2
            exit 1
        fi

        directive_file="$(mktemp "$STAGING_DIR/directive.XXXXXX")"
        # EOL parity with init.ps1 (issue #666): a CRLF host file must receive a
        # CRLF directive block. CR is embedded as a literal byte (BSD sed does
        # not interpret \r in a replacement), and every directive line keeps its
        # LF terminator so the awk splice preserves count(LF) == count(CR).
        if grep -q "$CR" "$target"; then
            # The '\r\n' suffix also terminates the FINAL directive line with CR
            # (the expansion only converts internal newlines), so the awk splice
            # ends the replaced block "END\r\n" exactly like init.ps1's update.
            printf '%s\r\n' "${DIRECTIVE//$LF/$CRLF}" > "$directive_file"
        else
            printf '%s\n' "$DIRECTIVE" > "$directive_file"
        fi

        if ! awk -v directive_file="$directive_file" '
            BEGIN {
                first = 1
                while ((getline line < directive_file) > 0) {
                    if (first) {
                        directive = line
                        first = 0
                    } else {
                        directive = directive ORS line
                    }
                }
                close(directive_file)
            }
            /^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*\r?$/ {
                print directive
                inside = 1
                next
            }
            /^[[:space:]]*<!-- PROMPTKIT_END -->[[:space:]]*\r?$/ && inside {
                inside = 0
                next
            }
            !inside { print }
            END {
                if (inside) exit 1
            }
        ' "$target" > "$staged_target"; then
            rm -f "$staged_target" "$directive_file"
            echo "Error: Unable to safely update $REL_TARGET; the original file was preserved. Update it manually." >&2
            exit 1
        fi
        rm -f "$directive_file"
        # Preserve EOF state exactly (cross-door parity with init.ps1's offset
        # surgery): awk's print appends ORS unconditionally, so if the original
        # file did not end with a newline, drop what awk added — bytes outside
        # the managed block must not change. When the replaced block sits at EOF
        # (e.g. a rerun over a previous CRLF inject), the staged file ends with
        # the directive's own "\r\n", so BOTH bytes must go; a genuine original
        # trailing CR keeps its CR and only loses the awk-added "\n".
        target_last="$(tail -c 1 "$target" | od -An -tuC | tr -d ' \n')"
        if [ "$target_last" != "10" ]; then
            staged_bytes="$(wc -c < "$staged_target" | tr -d ' ')"
            trim_n=1
            if [ "$staged_bytes" -ge 2 ] && [ "$target_last" != "13" ] \
                && [ "$(tail -c 2 "$staged_target" | head -c 1 | od -An -tuC | tr -d ' \n')" = "13" ]; then
                trim_n=2
            fi
            if [ "$staged_bytes" -ge "$trim_n" ]; then
                head -c $((staged_bytes - trim_n)) "$staged_target" > "$staged_target.trim" \
                    && mv "$staged_target.trim" "$staged_target"
            fi
        fi
        STAGED_TARGET_PATHS+=("$staged_target")
        STAGED_TARGET_MODES+=("update")
    elif [[ -f "$target" ]]; then
        cp "$target" "$staged_target"
        if [[ -s "$staged_target" ]]; then
            # EOL parity with init.ps1 (issue #666): match the host file's line
            # endings and its trailing-newline state. A file already ending in a
            # newline gets one separator; a file with no trailing newline gets
            # two (a blank line); a CRLF host gets CRLF throughout.
            if grep -q $'\r' "$staged_target"; then
                eol=$'\r\n'
            else
                eol=$'\n'
            fi
            last_byte="$(tail -c 1 "$staged_target" | od -An -tuC | tr -d ' \n')"
            prev_byte="$(tail -c 2 "$staged_target" | head -c 1 | od -An -tuC | tr -d ' \n')"
            if [[ "$last_byte" == "10" && "$prev_byte" == "13" ]]; then
                prefix_sep="$eol"
            elif [[ "$last_byte" == "10" ]]; then
                prefix_sep=$'\n'
            else
                prefix_sep="$eol$eol"
            fi
            if [[ "$eol" == "$CRLF" ]]; then
                # Match init.ps1's inject byte-for-byte: CRLF-joined directive,
                # no trailing newline after the END marker line.
                printf '%s' "$prefix_sep" >> "$staged_target"
                printf '%s' "${DIRECTIVE//$LF/$CRLF}" >> "$staged_target"
            else
                printf '%s%s' "$prefix_sep" "$DIRECTIVE" >> "$staged_target"
            fi
        else
            printf "%s\n" "$DIRECTIVE" > "$staged_target"
        fi
        STAGED_TARGET_PATHS+=("$staged_target")
        STAGED_TARGET_MODES+=("inject")
    else
        printf "%s\n" "$DIRECTIVE" > "$staged_target"
        STAGED_TARGET_PATHS+=("$staged_target")
        STAGED_TARGET_MODES+=("create")
    fi
done

# Stage PROMPTKIT.md
STAGED_PROFILE="$STAGING_DIR/PROMPTKIT.md"
if [[ -f "$PROJECT_PROFILE" ]]; then
    cp "$PROJECT_PROFILE" "$STAGED_PROFILE"
elif [[ -f "$TEMPLATE_PROFILE" ]]; then
    cp "$TEMPLATE_PROFILE" "$STAGED_PROFILE"
else
    touch "$STAGED_PROFILE"
fi

set_staged_machine_field() {
    local target_file="$1" field_name="$2" field_value="$3" tmp_file
    tmp_file=$(mktemp "$STAGING_DIR/tmp_field.XXXXXX")
    grep -v "^${field_name}:" "$target_file" > "$tmp_file" || true
    printf '%s: %s\n' "$field_name" "$field_value" >> "$tmp_file"
    cat "$tmp_file" > "$target_file" && rm -f "$tmp_file"
}

# Issue #643: normalize the profile date metadata. An existing Profile written value
# wins over the legacy Installed field; every Installed line is dropped; exactly one
# date line remains, so reruns are idempotent and never restamp a resolved date.
# Runs before the profile: branch so a legacy label is migrated even when the profile
# has no `profile:` machine line.
normalize_profile_written_metadata() {
    local target_file="$1" today="$2" tmp_file
    tmp_file=$(mktemp "$STAGING_DIR/tmp_profile_date.XXXXXX")
    if ! awk -v today="$today" '
        { line[NR] = $0 }
        END {
            have_written = 0; written_value = ""
            have_legacy = 0; legacy_value = ""
            for (i = 1; i <= NR; i++) {
                if (!have_written && line[i] ~ /^- \*\*Profile written\*\*: /) {
                    have_written = 1
                    written_value = line[i]
                    sub(/^- \*\*Profile written\*\*: /, "", written_value)
                }
                if (!have_legacy && line[i] ~ /^- \*\*Installed\*\*: /) {
                    have_legacy = 1
                    legacy_value = line[i]
                    sub(/^- \*\*Installed\*\*: /, "", legacy_value)
                }
            }
            if (have_written) {
                keep = "written"
                resolved = written_value
            } else if (have_legacy) {
                keep = "legacy"
                resolved = legacy_value
            } else {
                for (i = 1; i <= NR; i++) print line[i]
                exit
            }
            if (resolved !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) resolved = today
            emitted = 0
            for (i = 1; i <= NR; i++) {
                if (line[i] ~ /^- \*\*Installed\*\*: /) {
                    if (keep == "legacy" && !emitted) {
                        print "- **Profile written**: " resolved
                        emitted = 1
                    }
                    continue
                }
                if (line[i] ~ /^- \*\*Profile written\*\*: /) {
                    if (!emitted) {
                        print "- **Profile written**: " resolved
                        emitted = 1
                    }
                    continue
                }
                print line[i]
            }
        }
    ' "$target_file" > "$tmp_file"; then
        rm -f "$tmp_file"
        return 1
    fi
    cat "$tmp_file" > "$target_file" && rm -f "$tmp_file"
}

PROFILE_WRITTEN_DATE="$(date +%Y-%m-%d)"
if ! normalize_profile_written_metadata "$STAGED_PROFILE" "$PROFILE_WRITTEN_DATE"; then
    echo "ERROR: could not normalize the profile date metadata in $STAGED_PROFILE" >&2
    exit 1
fi

if grep -q "^profile:" "$STAGED_PROFILE" 2>/dev/null; then
    set_staged_machine_field "$STAGED_PROFILE" "profile" "$PROFILE"
    if grep -q '^- \*\*Profile\*\*:' "$STAGED_PROFILE" 2>/dev/null; then
        if sed --version >/dev/null 2>&1; then
            sed -i "s/^- \*\*Profile\*\*:.*/- **Profile**: $PROFILE/" "$STAGED_PROFILE"
        else
            sed -i.bak "s/^- \*\*Profile\*\*:.*/- **Profile**: $PROFILE/" "$STAGED_PROFILE" && rm -f "$STAGED_PROFILE.bak"
        fi
    fi
else
    TMP_P=$(mktemp "$STAGING_DIR/prof_sec.XXXXXX")
    {
        head -n 1 "$STAGED_PROFILE"
        echo ""
        echo "## 0. PromptKit OS Profile"
        echo "- **Profile**: $PROFILE"
        if ! grep -q '^- \*\*Profile written\*\*:' "$STAGED_PROFILE" 2>/dev/null; then
            echo "- **Profile written**: $PROFILE_WRITTEN_DATE"
        fi
        echo "- **Engine**: \`$DIR_NAME\`"
        echo "- **Upgrade**: Run \`$DIR_NAME/init.sh --balanced\` for the full Balanced profile, or \`--turbo --experimental\` for parallel waves"
        echo ""
        tail -n +2 "$STAGED_PROFILE"
        echo ""
    } > "$TMP_P"
    mv "$TMP_P" "$STAGED_PROFILE"
    set_staged_machine_field "$STAGED_PROFILE" "profile" "$PROFILE"
fi
set_staged_machine_field "$STAGED_PROFILE" "tracking" "$TRACKING"
if [ -n "$TRACKING_PROJECTION" ]; then
    set_staged_machine_field "$STAGED_PROFILE" "projection" "$TRACKING_PROJECTION"
else
    if grep -q "^projection:" "$STAGED_PROFILE" 2>/dev/null; then
        PROJ_TMP=$(mktemp "$STAGING_DIR/proj.XXXXXX")
        grep -v "^projection:" "$STAGED_PROFILE" > "$PROJ_TMP" || true
        cat "$PROJ_TMP" > "$STAGED_PROFILE" && rm -f "$PROJ_TMP"
    fi
fi
if [[ "$PRESET_SET" -eq 1 ]]; then
    set_staged_machine_field "$STAGED_PROFILE" "preset" "$PRESET"
fi

# 7. Transactional Commit with Rollback (F07 - P2, F10 - P2, R5 - P2)
BACKUP_DIR="$(mktemp -d)"
declare -a CREATED_FILES=()
declare -a BACKED_UP_FILES=()
declare -a BACKUP_SOURCES=()

rollback() {
    local i rollback_ok=1
    local -a failed_items=()
    for (( i=${#CREATED_FILES[@]}-1; i>=0; i-- )); do
        # Containment guard: a path swapped to a symlink after staging must not
        # be deleted through, and the restore below must not write through, a
        # destination that escapes the project root.
        local created="${CREATED_FILES[i]}"
        if is_path_contained "$PROJECT_ROOT" "$created"; then
            if ! rm -f "$created" 2>/dev/null || [[ -e "$created" || -L "$created" ]]; then
                rollback_ok=0
                failed_items+=("$created")
            fi
        elif [[ -e "$created" || -L "$created" ]]; then
            rollback_ok=0
            failed_items+=("$created")
        fi
    done
    for (( i=0; i<${#BACKED_UP_FILES[@]}; i++ )); do
        local orig="${BACKED_UP_FILES[i]}"
        local bkp="${BACKUP_SOURCES[i]}"
        if [[ -f "$bkp" ]] && is_path_contained "$PROJECT_ROOT" "$orig"; then
            if ! cp -p "$bkp" "$orig" 2>/dev/null; then
                rollback_ok=0
                failed_items+=("$orig")
            fi
        else
            rollback_ok=0
            failed_items+=("$orig")
        fi
    done
    rm -rf "$STAGING_DIR" || true
    if [[ "$rollback_ok" -eq 1 ]]; then
        tx_write_state "ROLLBACK_CONFIRMED" || true
        rm -rf "$BACKUP_DIR" || true
        echo "[init] Rolled back project file changes after setup failure." >&2
    else
        tx_write_state "ROLLBACK_FAILED" || true
        echo "[init] Rollback incomplete (${failed_items[*]}) — preserved installer backup at: $BACKUP_DIR" >&2
    fi
}

COMMIT_SUCCESS=0
step7_exit_handler() {
    local rc=$?
    if [[ "$COMMIT_SUCCESS" -eq 0 ]]; then
        if [[ "$TX_STAGE" == "COMMIT_STARTED" ]]; then
            rollback
        else
            rm -rf "$BACKUP_DIR" "$STAGING_DIR"
            if [[ "$rc" -ne 0 && "$TX_STAGE" == "ENTERED" ]]; then
                tx_write_state "PRE_MUTATION_ABORT" || true
            fi
        fi
    else
        rm -rf "$BACKUP_DIR" "$STAGING_DIR"
    fi
}
trap step7_exit_handler EXIT

# Snapshot all existing destinations ONCE before ANY disk mutation begins (R5 - P2)
if [[ -f "$PROJECT_PROFILE" ]]; then
    bkp="$BACKUP_DIR/PROMPTKIT.md"
    cp -p "$PROJECT_PROFILE" "$bkp"
    BACKED_UP_FILES+=("$PROJECT_PROFILE")
    BACKUP_SOURCES+=("$bkp")
fi

for (( i=0; i<${#TARGETS_FOUND[@]}; i++ )); do
    target="${TARGETS_FOUND[i]}"
    if [[ -f "$target" || -L "$target" ]]; then
        canon_t=$(resolve_canonical_path "$target")
        already_snapshotted=0
        for (( j=0; j<${#BACKED_UP_FILES[@]}; j++ )); do
            if [[ "$(resolve_canonical_path "${BACKED_UP_FILES[j]}")" == "$canon_t" ]]; then
                already_snapshotted=1
                break
            fi
        done
        if [[ "$already_snapshotted" -eq 0 ]]; then
            bkp="$BACKUP_DIR/target_$i"
            cp -p "$target" "$bkp"
            BACKED_UP_FILES+=("$target")
            BACKUP_SOURCES+=("$bkp")
        fi
    fi
done

# STATE.md is mutated in place rather than staged, so it belongs in the transaction even
# though it is not a staged target. Without this, a failure after the stamp pass restores
# PROMPTKIT.md and the host targets but leaves an already-stamped STATE.md behind.
if [[ -f "$STATE_TRACKER" ]]; then
    already_snapshotted=0
    state_canon="$(resolve_canonical_path "$STATE_TRACKER")"
    for (( j=0; j<${#BACKED_UP_FILES[@]}; j++ )); do
        if [[ "$(resolve_canonical_path "${BACKED_UP_FILES[j]}")" == "$state_canon" ]]; then
            already_snapshotted=1
            break
        fi
    done
    if [[ "$already_snapshotted" -eq 0 ]]; then
        bkp="$BACKUP_DIR/STATE.md"
        cp -p "$STATE_TRACKER" "$bkp"
        BACKED_UP_FILES+=("$STATE_TRACKER")
        BACKUP_SOURCES+=("$bkp")
    fi
fi

# Mark commit start only after all pre-mutation snapshots succeed and immediately
# before any project directory or file write begins.
if ! tx_write_state "COMMIT_STARTED"; then
    echo "Error: cannot record transaction start in PROMPTKIT_TX_STATUS_FILE before mutating files." >&2
    exit 1
fi

# Ensure doc directories exist
for dir in "${DOC_DIRS[@]}"; do
    if [[ ! -d "$PROJECT_ROOT/$dir" ]]; then
        mkdir -p "$PROJECT_ROOT/$dir"
        echo -e "  \033[0;32m[+]\\033[0m Created directory: $dir"
    fi
done

# Commit PROMPTKIT.md
if [[ -f "$PROJECT_PROFILE" ]]; then
    prof_mode="$(get_file_mode "$PROJECT_PROFILE")"
    cp "$STAGED_PROFILE" "$PROJECT_PROFILE"
    if [[ -n "$prof_mode" ]]; then chmod "$prof_mode" "$PROJECT_PROFILE" 2>/dev/null || true; fi
    echo -e "  \033[0;33m[✓]\\033[0m Updated PROMPTKIT.md profile: $PROFILE"
    echo -e "  \033[0;33m[✓]\\033[0m Updated PROMPTKIT.md tracking: $TRACKING"
    if [ -n "$TRACKING_PROJECTION" ]; then
        echo -e "  \033[0;33m[✓]\\033[0m Updated PROMPTKIT.md projection: $TRACKING_PROJECTION"
    fi
else
    CREATED_FILES+=("$PROJECT_PROFILE")
    cp "$STAGED_PROFILE" "$PROJECT_PROFILE"
    echo -e "  \033[0;32m[+]\\033[0m Created: PROMPTKIT.md (project profile & guardrails)"
    echo -e "  \033[0;32m[+]\\033[0m Set PROMPTKIT.md profile: $PROFILE"
    echo -e "  \033[0;33m[✓]\\033[0m Updated PROMPTKIT.md tracking: $TRACKING"
fi

# Commit scaffolds
if [[ ! -f "$STATE_TRACKER" && -f "$TEMPLATE_STATE" ]]; then
    mkdir -p "$DOCS_DIR"
    CREATED_FILES+=("$STATE_TRACKER")
    cp "$TEMPLATE_STATE" "$STATE_TRACKER"
    echo -e "  \033[0;32m[+]\\033[0m Created: docs/STATE.md (living project & state tracker)"
fi
# STATE.md is copied verbatim, not substituted, so it needs its own stamp pass (#927):
# validate strict UTF-8 (reject NUL/UTF-16/malformed UTF-8), preserve BOM, line endings
# (LF/CRLF/mixed), final-newline state, and unrelated bytes, treat duplicate Engine
# Version rows conservatively as ambiguous, and skip writes on identical bytes to keep mtime.
STATE_STAMP_ACTION="unchanged"
STATE_STAMP_WARNING=""
if [[ -f "$STATE_TRACKER" && -s "$STATE_TRACKER" ]]; then
    if [[ ! -r "$STATE_TRACKER" ]]; then
        echo "Error: cannot read $STATE_TRACKER for Engine Version stamp." >&2
        exit 1
    fi
    STAMP_ROW="- **Engine Version**: $ENGINE_VERSION @ $ENGINE_SHA"
    STATE_HEX_TMP="$(mktemp "$STAGING_DIR/state_hex.XXXXXX")"
    if ! od -An -v -tx1 "$STATE_TRACKER" > "$STATE_HEX_TMP"; then
        rm -f "$STATE_HEX_TMP"
        echo "Error: failed to read $STATE_TRACKER for UTF-8 validation." >&2
        exit 1
    fi
    utf8_verdict=""
    utf8_awk_rc=0
    utf8_verdict="$(LC_ALL=C awk '
        BEGIN { need = 0; idx = 0; b0 = ""; b1 = ""; verdict = "VALID_UTF8" }
        {
            for (i = 1; i <= NF; i++) {
                h = tolower($i)
                if (h == "") continue
                if (idx == 0) b0 = h
                else if (idx == 1) {
                    b1 = h
                    if ((b0 == "ff" && b1 == "fe") || (b0 == "fe" && b1 == "ff")) { verdict = "INVALID_UTF8"; exit 0 }
                }
                idx++
                v = hexbyte(h)
                if (v < 0 || v == 0) { verdict = "INVALID_UTF8"; exit 0 }
                if (need == 0) {
                    if (v <= 127) {
                        need = 0
                    } else if (v >= 194 && v <= 223) {
                        need = 1; lead = v; pos = 1
                    } else if (v >= 224 && v <= 239) {
                        need = 2; lead = v; pos = 1
                    } else if (v >= 240 && v <= 244) {
                        need = 3; lead = v; pos = 1
                    } else {
                        verdict = "INVALID_UTF8"; exit 0
                    }
                } else {
                    if (v < 128 || v > 191) { verdict = "INVALID_UTF8"; exit 0 }
                    if (pos == 1) {
                        if (lead == 224 && v < 160) { verdict = "INVALID_UTF8"; exit 0 }
                        if (lead == 237 && v > 159) { verdict = "INVALID_UTF8"; exit 0 }
                        if (lead == 240 && v < 144) { verdict = "INVALID_UTF8"; exit 0 }
                        if (lead == 244 && v > 143) { verdict = "INVALID_UTF8"; exit 0 }
                    }
                    pos++
                    need--
                }
            }
        }
        function hexbyte(s,    d1, d2) {
            if (length(s) != 2) return -1
            d1 = index("0123456789abcdef", substr(s, 1, 1)) - 1
            d2 = index("0123456789abcdef", substr(s, 2, 1)) - 1
            if (d1 < 0 || d2 < 0) return -1
            return d1 * 16 + d2
        }
        END {
            if (verdict == "VALID_UTF8" && (idx == 0 || need != 0)) verdict = "INVALID_UTF8"
            printf "%s\n", verdict
        }
    ' "$STATE_HEX_TMP")" || utf8_awk_rc=$?
    rm -f "$STATE_HEX_TMP"
    if [[ "$utf8_awk_rc" -ne 0 ]]; then
        echo "Error: UTF-8 validator failed while inspecting $STATE_TRACKER (exit $utf8_awk_rc)." >&2
        exit 1
    fi
    case "$utf8_verdict" in
        VALID_UTF8)
            ;;
        INVALID_UTF8)
            STATE_STAMP_ACTION="skipped_encoding"
            STATE_STAMP_WARNING="[init] Warning: skipped docs/STATE.md Engine Version stamp — unsupported or malformed UTF-8 encoding (existing file preserved)."
            ;;
        *)
            echo "Error: UTF-8 validator returned unexpected result '$utf8_verdict' for $STATE_TRACKER." >&2
            exit 1
            ;;
    esac
    if [[ "$STATE_STAMP_ACTION" != "skipped_encoding" ]]; then
        state_bom_hex="$(head -c 3 "$STATE_TRACKER" | od -An -v -tx1 | tr -d ' \r\n\t')"
        state_has_bom=0
        if [[ "$state_bom_hex" == "efbbbf" ]]; then state_has_bom=1; fi
        state_last_byte="$(tail -c 1 "$STATE_TRACKER" | od -An -tuC | tr -d ' \r\n\t')"
        state_ends_lf=0
        if [[ "$state_last_byte" == "10" ]]; then state_ends_lf=1; fi

        STATE_BODY_TMP="$(mktemp "$STAGING_DIR/state_body.XXXXXX")"
        STATE_CAND_BODY="$(mktemp "$STAGING_DIR/state_cand.XXXXXX")"
        STATE_STAGE_TMP="$(mktemp "$STAGING_DIR/state_stage.XXXXXX")"
        if [[ "$state_has_bom" -eq 1 ]]; then
            tail -c +4 "$STATE_TRACKER" > "$STATE_BODY_TMP"
        else
            cp "$STATE_TRACKER" "$STATE_BODY_TMP"
        fi

        if ! read -r state_eng_count state_last_count state_total_lines < <(LC_ALL=C awk '
            BEGIN { eng = 0; lu = 0 }
            {
                line = $0
                sub(/\r$/, "", line)
                if (line ~ /^- \*\*Engine Version\*\*:/) eng++
                if (line ~ /^- \*\*Last Updated\*\*:/) lu++
            }
            END { printf "%d %d %d\n", eng, lu, NR }
        ' "$STATE_BODY_TMP"); then
            rm -f "$STATE_BODY_TMP" "$STATE_CAND_BODY" "$STATE_STAGE_TMP"
            echo "Error: failed to inspect $STATE_TRACKER anchors." >&2
            exit 1
        fi

        if [[ "$state_eng_count" -gt 1 ]]; then
            STATE_STAMP_ACTION="skipped_ambiguous"
            STATE_STAMP_WARNING="[init] Warning: skipped docs/STATE.md Engine Version stamp — found multiple Engine Version rows (existing file preserved)."
            rm -f "$STATE_BODY_TMP" "$STATE_CAND_BODY" "$STATE_STAGE_TMP"
        elif [[ "$state_eng_count" -eq 1 || "$state_last_count" -ge 1 ]]; then
            state_mode="replace"
            if [[ "$state_eng_count" -eq 0 ]]; then state_mode="insert"; fi
            if ! LC_ALL=C PK_STAMP_ROW="$STAMP_ROW" PK_STAMP_MODE="$state_mode" PK_ENDS_LF="$state_ends_lf" PK_TOTAL_LINES="$state_total_lines" awk '
                BEGIN {
                    row = ENVIRON["PK_STAMP_ROW"]
                    mode = ENVIRON["PK_STAMP_MODE"]
                    ends_lf = ENVIRON["PK_ENDS_LF"] + 0
                    total_lines = ENVIRON["PK_TOTAL_LINES"] + 0
                    inserted = 0
                    prev_eol = ""
                }
                {
                    line = $0
                    had_cr = sub(/\r$/, "", line)
                    cr = (had_cr ? "\r" : "")
                    eol = cr "\n"
                    if (mode == "replace" && line ~ /^- \*\*Engine Version\*\*:/) {
                        printf "%s%s\n", row, cr
                    } else if (mode == "insert" && !inserted && line ~ /^- \*\*Last Updated\*\*:/) {
                        inserted = 1
                        if (NR < total_lines || ends_lf == 1) {
                            printf "%s%s%s%s", line, eol, row, eol
                        } else {
                            sep = (prev_eol != "" ? prev_eol : "\n")
                            printf "%s%s%s%s\n", line, cr, sep, row
                        }
                    } else {
                        printf "%s%s\n", line, cr
                    }
                    prev_eol = eol
                }
            ' "$STATE_BODY_TMP" > "$STATE_CAND_BODY"; then
                rm -f "$STATE_BODY_TMP" "$STATE_CAND_BODY" "$STATE_STAGE_TMP"
                echo "Error: failed to stage docs/STATE.md Engine Version stamp." >&2
                exit 1
            fi

            if [[ "$state_ends_lf" -eq 0 ]]; then
                cand_bytes="$(wc -c < "$STATE_CAND_BODY" | tr -d ' ')"
                if [[ "$cand_bytes" -ge 1 ]]; then
                    head -c $((cand_bytes - 1)) "$STATE_CAND_BODY" > "$STATE_CAND_BODY.trim"
                    mv "$STATE_CAND_BODY.trim" "$STATE_CAND_BODY"
                fi
            fi

            if [[ "$state_has_bom" -eq 1 ]]; then
                printf '\357\273\277' > "$STATE_STAGE_TMP"
                cat "$STATE_CAND_BODY" >> "$STATE_STAGE_TMP"
            else
                cp "$STATE_CAND_BODY" "$STATE_STAGE_TMP"
            fi

            cmp_rc=0
            cmp -s "$STATE_TRACKER" "$STATE_STAGE_TMP" || cmp_rc=$?
            if [[ "$cmp_rc" -eq 0 ]]; then
                STATE_STAMP_ACTION="unchanged"
            elif [[ "$cmp_rc" -eq 1 ]]; then
                cat "$STATE_STAGE_TMP" > "$STATE_TRACKER"
                if [[ "$state_eng_count" -eq 1 ]]; then
                    STATE_STAMP_ACTION="updated"
                else
                    STATE_STAMP_ACTION="inserted"
                fi
            else
                rm -f "$STATE_BODY_TMP" "$STATE_CAND_BODY" "$STATE_STAGE_TMP"
                echo "Error: failed to compare staged docs/STATE.md against original file." >&2
                exit 1
            fi
            rm -f "$STATE_BODY_TMP" "$STATE_CAND_BODY" "$STATE_STAGE_TMP"
        else
            rm -f "$STATE_BODY_TMP" "$STATE_CAND_BODY" "$STATE_STAGE_TMP"
        fi
    fi
fi
# GitHub PR/issue templates mirror the GitHub tracker: they are only useful
# when tasks are tracked on GitHub (or projected there), so a local/jira/linear
# install skips them instead of adding .github noise to a non-GitHub project.
if [[ "$TRACKING" == "github" || "$TRACKING_PROJECTION" == "github" ]]; then
    if [[ ! -f "$PR_TEMPLATE_TARGET" && -f "$TEMPLATE_PR" ]]; then
        mkdir -p "$GITHUB_DIR"
        CREATED_FILES+=("$PR_TEMPLATE_TARGET")
        cp "$TEMPLATE_PR" "$PR_TEMPLATE_TARGET"
        echo -e "  \033[0;32m[+]\\033[0m Created: .github/pull_request_template.md (staff-level PR specification)"
    fi
    if [[ ! -f "$TASK_TEMPLATE_TARGET" && -f "$TEMPLATE_TASK" ]]; then
        mkdir -p "$ISSUE_TEMPLATE_DIR"
        CREATED_FILES+=("$TASK_TEMPLATE_TARGET")
        cp "$TEMPLATE_TASK" "$TASK_TEMPLATE_TARGET"
        echo -e "  \033[0;32m[+]\\033[0m Created: .github/ISSUE_TEMPLATE/task.md (standard task specification)"
    fi
else
    echo -e "  \033[0;33m[-]\\033[0m Skipped: .github PR/issue templates (task tracking is '$TRACKING'; they are created when tracking is GitHub or GitHub projection)"
fi

# Commit targets
for (( i=0; i<${#TARGETS_FOUND[@]}; i++ )); do
    target="${TARGETS_FOUND[i]}"
    staged_file="${STAGED_TARGET_PATHS[i]}"
    mode="${STAGED_TARGET_MODES[i]}"
    REL_TARGET="${target#"$PROJECT_ROOT"/}"

    # Containment re-verification immediately before any disk mutation: the
    # earlier step-4 check can be raced (TOCTOU), and a swapped destination
    # symlink or parent directory would let the write escape the project root.
    # Covers the update/inject and create branches alike.
    if ! is_path_contained "$PROJECT_ROOT" "$target"; then
        echo "Error: refusing to write outside the project root: $REL_TARGET" >&2
        exit 1
    fi

    mkdir -p "$(dirname "$target")"
    if [[ -f "$target" || -L "$target" ]]; then
        t_mode="$(get_file_mode "$target")"
        cp "$staged_file" "$target"
        if [[ -n "$t_mode" ]]; then chmod "$t_mode" "$target" 2>/dev/null || true; fi
    else
        CREATED_FILES+=("$target")
        cp "$staged_file" "$target"
    fi

    if [[ "$mode" == "update" ]]; then
        echo -e "  \033[0;33m[✓]\\033[0m Updated PromptKit OS directives in: $REL_TARGET (profile: $PROFILE)"
    else
        echo -e "  \033[0;32m[+]\\033[0m Injected PromptKit OS directives into: $REL_TARGET (profile: $PROFILE)"
    fi
done

COMMIT_SUCCESS=1
tx_write_state "COMMITTED" || true
if [[ -n "$STATE_STAMP_WARNING" ]]; then
    echo "$STATE_STAMP_WARNING" >&2
fi
if [[ "$STATE_STAMP_ACTION" == "updated" || "$STATE_STAMP_ACTION" == "inserted" ]]; then
    stamp_sha_note=""
    if [[ "$ENGINE_SHA" == "unknown" ]]; then
        if [[ ! -e "$SCRIPT_DIR/.git" ]]; then
            stamp_sha_note=" (Git metadata unavailable; unknown SHA is expected for archive installations)"
        else
            stamp_sha_note=" (Git commit SHA unavailable)"
        fi
    fi
    if [[ "$STATE_STAMP_ACTION" == "inserted" ]]; then
        echo -e "  \033[0;32m[+]\\033[0m Stamped docs/STATE.md Engine Version -> $ENGINE_VERSION @ $ENGINE_SHA$stamp_sha_note"
    else
        echo -e "  \033[0;33m[✓]\\033[0m Stamped docs/STATE.md Engine Version -> $ENGINE_VERSION @ $ENGINE_SHA$stamp_sha_note"
    fi
fi

# 8. Install-door structural assert (#549). Must stay after COMMIT_SUCCESS=1 and
# before the banner: a non-zero result fails the install without rolling back.
ASSERT_RC=0
bash "$SCRIPT_DIR/scripts/check-setup-assert.sh" "$PROJECT_ROOT" "$SCRIPT_DIR" "$KIT_DIR_REL" || ASSERT_RC=$?
if [[ "$ASSERT_RC" -eq 1 ]]; then
    exit 1
fi
if [[ "$ASSERT_RC" -ne 0 ]]; then
    if [[ "$ASSERT_RC" -ne 2 ]]; then
        printf 'ASSERT|unknown|checker|INCOMPLETE\n'
    fi
    exit 2
fi

# The submodule recovery command is owned by the install-door assert, not
# restated here: two hand-written copies of it disagreed, and the copy in the
# assert was the wrong one. Ask the assert for the string it prints in its own
# remedies so the summary and the assert can never drift apart again.
KIT_RECOVERY_COMMAND=""
if [[ "$KIT_DOOR" == "submodule" ]]; then
    KIT_RECOVERY_COMMAND=$(bash "$SCRIPT_DIR/scripts/check-setup-assert.sh" --recovery-command "$KIT_DIR_REL" 2>/dev/null) || KIT_RECOVERY_COMMAND=""
    if [[ -z "$KIT_RECOVERY_COMMAND" ]]; then
        KIT_RECOVERY_COMMAND="git submodule update --init --force $KIT_DIR_REL"
    fi
fi

echo -e "\n\033[0;36m✨ PromptKit OS successfully configured for $PROJECT_ROOT! ($PROFILE profile)\033[0m"
if [[ "$KIT_DANGLING" == "1" ]]; then
    if [[ "$KIT_PARTIAL" == "1" ]]; then
        echo -e "   \033[0;33mNote: .promptkit/ in this project is an incomplete copy of the kit — the directive references workflows there, so pk:* commands cannot load until the kit is complete.\033[0m"
        if [[ "$KIT_DOOR" == "submodule" ]]; then
            echo -e "   Restore it in place: $KIT_RECOVERY_COMMAND"
            echo -e "   (--force restores the files the submodule commit records and reverts local edits to tracked kit files; untracked files elsewhere in the kit are kept, but an untracked file sitting where a missing tracked file belongs is replaced)"
            echo -e "   (--init is required when the submodule was never initialized or its directory was deleted; the parent repository still records it)"
        else
            echo -e "   Replace it: rm -rf .promptkit, then npx promptkit-os@latest (courier) or git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit"
            echo -e "   (a courier copy has no upstream to pull from, so it must be replaced; check .promptkit/ for local edits and untracked files first — rm -rf deletes them)"
            echo -e "   (npx promptkit-os@latest --force overlays the existing directory without cleaning it, so stale files survive)"
        fi
    else
        echo -e "   \033[0;33mNote: the kit is not staged at .promptkit/ in this project — the directive references workflows there, so pk:* commands cannot load until you stage it.\033[0m"
        if [[ "$KIT_DOOR" == "submodule" ]]; then
            echo -e "   Restore it in place: $KIT_RECOVERY_COMMAND"
            echo -e "   (the parent repository still records the submodule; --init checks it out again)"
        else
            echo -e "   Stage the kit: npx promptkit-os@latest (courier) or git submodule add https://github.com/lowqualityloey/promptkit-os.git .promptkit"
        fi
    fi
fi
if [[ -f "$PROJECT_ROOT/GEMINI.md" ]] && grep -q 'PROMPTKIT_START' "$PROJECT_ROOT/GEMINI.md" 2>/dev/null; then
    echo -e "   \033[0;33mNote: GEMINI.md still carries a managed block from an earlier install. Gemini CLI / Antigravity read AGENTS.md, so the gemini host no longer targets GEMINI.md and this file is no longer refreshed — the stale block stays until you delete the file, and it doubles the static directive cost while it is there.\033[0m"
fi
if [[ "$PROFILE" == "lite" ]]; then
    echo -e "   \033[0;32mLite: 6 utility workflows (route, debug, commit, checkpoint, sync, profile) — 80% value, <1,500 tok\033[0m"
    if [[ "$KIT_DANGLING" == "0" ]]; then
        echo -e "   Upgrade anytime: $KIT_DIR_REL/init.sh --balanced for the full Balanced profile"
    fi
elif [[ "$PROFILE" == "balanced" ]]; then
    echo -e "   Balanced: 26 workflows, Level 0-3 adaptive ceremony — full power"
    if [[ "$KIT_DANGLING" == "0" ]]; then
        echo -e "   For onboarding: $KIT_DIR_REL/init.sh --lite for minimal setup"
    fi
else
    echo -e "   \033[0;33mTurbo (Experimental): Balanced + parallel waves, up to ~2x measured token cost\033[0m"
    echo -e "   Human approval still required for Level 3 (releases/tags/deploys)"
fi
if [[ "$FRESH_PROJECT" == "1" ]]; then
    if [[ "$PROFILE" == "lite" && "$KIT_DANGLING" == "1" ]]; then
        echo -e "   Fresh project (no code yet)? Ask your AI: pk:onboard for repo intake before planning (Balanced-profile workflow — stage the kit first, see above)"
    elif [[ "$PROFILE" == "lite" ]]; then
        echo -e "   Fresh project (no code yet)? Ask your AI: pk:onboard for repo intake before planning (Balanced-profile workflow; upgrade: $KIT_DIR_REL/init.sh --balanced)"
    else
        echo -e "   Fresh project (no code yet)? Ask your AI: pk:onboard for repo intake before planning"
    fi
fi
echo -e "   Start by asking your AI: 'pk:route', 'pk:debug', 'pk:commit', 'pk:checkpoint'\n"
