#!/usr/bin/env bash
# Read-only pk:doctor health detector for a PromptKit OS install (#547).
#
# Usage: scripts/check-doctor.sh [KIT_ROOT] [--fix] [--strict|--release]
#
# Reports host directive blocks, engine version/drift, managed-path ignore
# state, docs state-store drift, docs/STATE.md freshness and size, intake
# record-path health, and the opt-in host invocation adapters (#857). Read-only by
# default: it never stages, commits, edits, or runs an upgrade. The only
# permitted write is `--fix`, which re-emits a MISSING managed directive block
# into an installed host file (the profile-appropriate template with
# $ENGINE_VERSION/$ENGINE_SHA substituted exactly as init.sh does). No other
# write ever happens.
#
# Machine-readable output: exactly one TAB-separated row per check, stable field
# order `<scope>\t<STATUS>\t<detail>\t<remediation>`. STATUS is the base token,
# optionally qualified in parentheses: OK(<n>/<N>) | PARTIAL(<n>/<N>) |
# STALE(+n) | MISSING | IGNORED(<rule source>) | DIVERGED(<n>/<N>: <fields>) |
# SKIP(<reason>) | INCOMPLETE. The docs-drift row always carries a stable
# `coverage=<n>/<N>` token in its detail for release evidence.
#
# Exit codes (contract):
#   0  every row is OK, PARTIAL (advisory), IGNORED(...), or SKIP(...)
#   1  at least one STALE(...), MISSING, DIVERGED(...), or INCOMPLETE; also
#      PARTIAL when --strict or --release is passed
#   2  doctor could not run at all (no PROMPTKIT.md at KIT_ROOT, or --fix
#      requested while no directive template exists)
# IGNORED never contributes to exit 1. PARTIAL is advisory by default: partial
# docs-drift coverage is reported without failing a normal health run. --strict
# and --release make partial coverage fail closed so release evidence cannot
# claim a complete projection. INCOMPLETE is always fail-closed and does not
# contribute to exit 2. Precedence: 2 only when no check could run.

set -euo pipefail
export LC_ALL=C

script_dir="$(builtin cd -- "$(dirname -- "$0")" && pwd -P)" || exit 2
engine_root="$(builtin cd -- "$script_dir/.." && pwd -P)" || engine_root="$script_dir/.."

kit_root="."
fix=0
strict=0

usage() {
    cat >&2 <<'EOF'
Usage: scripts/check-doctor.sh [KIT_ROOT] [--fix] [--strict|--release]
EOF
}

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        --fix) fix=1; shift ;;
        --strict) strict=1; shift ;;
        --release) strict=1; shift ;;
        -h|--help) usage; exit 0 ;;
        -*) usage; exit 2 ;;
        *) kit_root="$1"; shift ;;
    esac
done

fail=0

# Rows are emitted as they are computed. `fail` tracks only statuses that make
# the overall verdict unhealthy; IGNORED and SKIP never set it.
emit() {
    local scope="$1" status="$2" detail="$3" remediation="$4"
    printf '%s\t%s\t%s\t%s\n' "$scope" "$(san "$status")" "$(san "$detail")" "$(san "$remediation")"
    local base="${status%%(*}"
    case "$base" in
        STALE|MISSING|DIVERGED|INCOMPLETE) fail=1 ;;
        PARTIAL) if [[ "$strict" -eq 1 ]]; then fail=1; fi ;;
    esac
}

san() { printf '%s' "$1" | tr '\r\n\t' '   '; }

if [[ ! -d "$kit_root" ]]; then
    emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    exit 2
fi
kit_root="$(builtin cd -- "$kit_root" && pwd -P)" || exit 2

# Project root vs engine directory (Issue #547 FIX 1). KIT_ROOT is the project
# root: PROMPTKIT.md, the host files, and docs/ live there. The installed engine
# is the directory containing the running script's parent (e.g. <project>/.promptkit).
# Version/ignore-rich git operations and path rendering must target the right one.
project_root="$kit_root"
engine_dir="$engine_root"
engine_outside_project=0
if [[ "$engine_dir" == "$project_root" ]]; then
    engine_relpath="."
elif [[ "$engine_dir" == "$project_root"/* ]]; then
    engine_relpath="${engine_dir#"$project_root"/}"
else
    # Engine is neither the project root nor under it: engine_relpath is only a
    # display fallback. The basename does not exist under the project, so the
    # ignore-state check must not run git check-ignore on this phantom path.
    engine_relpath="$(basename -- "$engine_dir")"
    engine_outside_project=1
fi

# The kit root must carry PROMPTKIT.md; without it no check has a scope to run
# against, so this is the exit-2 "could not run at all" prerequisite.
if [[ ! -f "$kit_root/PROMPTKIT.md" || ! -r "$kit_root/PROMPTKIT.md" ]]; then
    emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    exit 2
fi

# Declared profile: mirror the installer's exact parse (init.sh line ~456).
profile="$(grep -E '^profile:' "$kit_root/PROMPTKIT.md" 2>/dev/null | tail -n 1 | awk '{print $2}' || true)"
[[ -n "$profile" ]] || profile="balanced"

# Known host -> directive file map. Most ids mirror init.sh host_file(); cline
# and cursor resolve to the variant init.sh actually installs (its ensure_target
# and probe logic), so a healthy directory-form cline (.clinerules/promptkit.md)
# or mdc-form cursor (.cursor/rules/promptkit.mdc) install is not misread as an
# unreadable directory or a missing host.
host_relpath() {
    case "$1" in
        agents) printf 'AGENTS.md' ;;
        claude) printf 'CLAUDE.md' ;;
        opencode) printf '.opencode/rules.md' ;;
        cursor)
            if [[ -f "$kit_root/.cursorrules" ]]; then
                printf '.cursorrules'
            elif [[ -f "$kit_root/.cursor/rules/promptkit.mdc" ]]; then
                printf '.cursor/rules/promptkit.mdc'
            else
                printf '.cursorrules'
            fi
            ;;
        # gemini resolves to AGENTS.md (issue #764): agy discovers both files and
        # dedupes by resolved path, so the installer writes only AGENTS.md.
        gemini) printf 'AGENTS.md' ;;
        windsurf) printf '.windsurfrules' ;;
        copilot) printf '.github/copilot-instructions.md' ;;
        cline)
            if [[ -f "$kit_root/.clinerules" ]]; then
                printf '.clinerules'
            elif [[ -d "$kit_root/.clinerules" || -f "$kit_root/.clinerules/promptkit.md" ]]; then
                printf '.clinerules/promptkit.md'
            else
                printf '.clinerules'
            fi
            ;;
        trae) printf '.traerules' ;;
        aider) printf 'CONVENTIONS.md' ;;
        *) printf '' ;;
    esac
}
HOST_IDS="agents claude opencode cursor gemini windsurf copilot cline trae aider"
# Cursor can read both the legacy .cursorrules file and the modern
# .cursor/rules/promptkit.mdc file. The installer writes one target, but doctor
# audits both when both exist so a stale secondary block is never invisible.
CURSOR_MDC_REL=".cursor/rules/promptkit.mdc"

# Exact marker regex from init.sh: `[[:space:]]*` also swallows a trailing CR,
# so CRLF host files match just like LF ones.
has_block() {
    grep -qE '^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*$' -- "$1" 2>/dev/null
}

# Engine stamp extraction is scoped to the managed block. Host prose can carry
# an unrelated `Engine:` line; only the line between PROMPTKIT_START and
# PROMPTKIT_END is authoritative for the version row and the stamp audit.
host_block_engine_line() {
    awk '
        /^[[:space:]]*<!-- PROMPTKIT_START -->[[:space:]]*$/ { inblock = 1; next }
        inblock && /^[[:space:]]*<!-- PROMPTKIT_END -->[[:space:]]*$/ { exit }
        inblock && /^[[:space:]]*Engine:/ { print; exit }
    ' "$1" 2>/dev/null
}

sed_replacement_escape() {
    printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g' | tr '\n' ' '
}

# Engine stamp: first installed host directive carrying an `Engine: <ver> (<sha>)`
# line. This is the reporting authority for the version row.
# Parsed from a variable: a literal `=~` regex containing `)` inside a bracket
# expression trips the Bash conditional parser.
ENGINE_STAMP_RE='^[[:space:]]*Engine:[[:space:]]*([^[:space:]]+)[[:space:]]*\(([^[:space:])]+)\)'
stamp_ver=""
stamp_sha=""
for id in $HOST_IDS; do
    rel="$(host_relpath "$id")"
    path="$kit_root/$rel"
    [[ -f "$path" && -r "$path" ]] || continue
    stamp_line="$(host_block_engine_line "$path")"
    if [[ -n "$stamp_line" && "$stamp_line" =~ $ENGINE_STAMP_RE ]]; then
        stamp_ver="${BASH_REMATCH[1]}"
        stamp_sha="${BASH_REMATCH[2]}"
        break
    fi
done

# STATE.md engine stamp (fallback identity source for --fix; never authoritative).
state_ver=""
state_sha=""
if [[ -f "$kit_root/docs/STATE.md" ]]; then
    state_line="$(grep -m1 -E '^- \*\*Engine Version\*\*:' -- "$kit_root/docs/STATE.md" 2>/dev/null || true)"
    if [[ -n "$state_line" && "$state_line" != *'['* && "$state_line" =~ ^-\ \*\*Engine\ Version\*\*:[[:space:]]*(.+)[[:space:]]@[[:space:]]*([^[:space:]]+) ]]; then
        state_ver="${BASH_REMATCH[1]}"
        state_sha="${BASH_REMATCH[2]}"
        state_ver="${state_ver%"${state_ver##*[![:space:]]}"}"
    fi
fi

# --fix template resolution, mirroring init.sh's lite-fallback behavior.
template=""
if [[ "$fix" -eq 1 ]]; then
    if [[ "$profile" == "lite" ]]; then
        template="$engine_root/templates/agent-directive-lite-template.md"
        [[ -f "$template" ]] || template="$engine_root/templates/agent-directive-template.md"
    else
        template="$engine_root/templates/agent-directive-template.md"
    fi
    if [[ ! -f "$template" ]]; then
        emit 'fix' 'INCOMPLETE' 'directive template unavailable' 'Restore templates/agent-directive-template.md from the kit'
        exit 2
    fi
fi

# Render the managed directive block exactly as init.sh does.
render_directive() {
    local kit_dir_rel ver sha
    kit_dir_rel="$engine_relpath"
    ver="$stamp_ver"
    [[ -n "$ver" ]] || ver="$state_ver"
    sha="$stamp_sha"
    [[ -n "$sha" ]] || sha="$state_sha"
    if [[ -z "$ver" || -z "$sha" ]]; then
        local d s
        d="$(git -C "$engine_dir" describe --tags --match 'v[0-9]*' 2>/dev/null || true)"
        s="$(git -C "$engine_dir" rev-parse --short HEAD 2>/dev/null || true)"
        [[ -n "$ver" ]] || ver="${d:-unknown}"
        [[ -n "$sha" ]] || sha="${s:-unknown}"
    fi
    local sed_kit sed_ver sed_sha
    sed_kit="$(sed_replacement_escape "$kit_dir_rel")"
    sed_ver="$(sed_replacement_escape "$ver")"
    sed_sha="$(sed_replacement_escape "$sha")"
    sed -e "s|\\\$KIT_DIR_REL|$sed_kit|g" \
        -e "s|\\\$ENGINE_VERSION|$sed_ver|g" \
        -e "s|\\\$ENGINE_SHA|$sed_sha|g" "$template"
}

# A re-emitted block is only usable if the engine path it embeds actually
# resolves on disk; otherwise the host row is MISSING rather than OK.
engine_directive_usable() {
    [[ -f "$project_root/$engine_relpath/workflows/route.md" ]]
}

# Resolve an existing path to its physical location, following parent-directory
# links and final-file link chains. Returns non-zero when a component cannot be
# resolved so callers can fail closed rather than treat an unverifiable path as
# inside the project root.
resolve_physical() {
    local p="$1" dir target hops=0
    dir="$(builtin cd -- "$(dirname -- "$p")" 2>/dev/null && pwd -P)" || return 1
    p="$dir/$(basename -- "$p")"
    while [[ -L "$p" ]]; do
        hops=$((hops + 1))
        [[ "$hops" -le 40 ]] || return 1
        target="$(readlink -- "$p" 2>/dev/null)" || return 1
        case "$target" in
            /*) p="$target" ;;
            *)  p="$dir/$target" ;;
        esac
        dir="$(builtin cd -- "$(dirname -- "$p")" 2>/dev/null && pwd -P)" || return 1
        p="$dir/$(basename -- "$p")"
    done
    # Canonicalize away trailing separators so a path that resolves to the root
    # itself compares equal to kit_root instead of looking outside it.
    while [[ "$p" == */ && "$p" != "/" ]]; do
        p="${p%/}"
    done
    printf '%s' "$p"
}

# A host path that is, or is reached through, a symlink is never repaired:
# --fix appends through the resolved target, so a link anywhere on the path can
# write a file outside the project root (#848). Rejecting every symlinked
# component (not just one that provably escapes) keeps the check decidable even
# for a dangling link, whose target cannot be resolved.
host_path_has_symlink() {
    local rel="$1" prefix='' comp old_ifs="$IFS"
    IFS='/'
    for comp in $rel; do
        prefix="${prefix:+$prefix/}$comp"
        if [[ -L "$kit_root/$prefix" ]]; then
            IFS="$old_ifs"
            return 0
        fi
    done
    IFS="$old_ifs"
    return 1
}

# The canonical location of an existing host path must stay under the project
# root; an unresolvable path fails closed.
host_path_resolves_in_root() {
    local real
    real="$(resolve_physical "$1")" || return 1
    [[ "$real" == "$kit_root" || "$real" == "$kit_root"/* ]]
}

fix_host_block() {
    local path="$1" rendered
    rendered="$(render_directive)" || return 1
    if [[ -s "$path" ]]; then
        printf '\n\n%s\n' "$rendered" >> "$path"
    else
        printf '%s\n' "$rendered" > "$path"
    fi
}

# --- Check 1: hosts -------------------------------------------------------
# Enumerate the installer's host_file() map, plus GEMINI.md when it is present
# or an intentional split is declared. Every present directive file carrying a
# managed block gets its own Engine: stamp audit; the first stamp remains the
# reporting authority for the version row only. A file not present is
# SKIP(not installed) and is never flagged MISSING, except AGENTS.md (the
# universal target) and a declared GEMINI.md split target.
#
# Issue #880 split rule: GEMINI.md is a legitimate second host directive when
# PROMPTKIT.md declares it with `gemini-directive: GEMINI.md`, or when adding
# the managed block to AGENTS.md would exceed the documented 24,000-byte host
# cap. The declaration is doctor-only: init still writes AGENTS.md and never
# double-injects. --fix never creates or rewrites GEMINI.md.
HOST_FILE_CAP_BYTES=24000
gemini_rel="GEMINI.md"
gemini_path="$kit_root/$gemini_rel"
gemini_present=0
gemini_has_block=0
gemini_declared=0
gemini_split_valid=0

if [[ -e "$gemini_path" || -L "$gemini_path" ]]; then
    gemini_present=1
fi
if [[ "$gemini_present" -eq 1 && -f "$gemini_path" && -r "$gemini_path" ]] &&
    ! host_path_has_symlink "$gemini_rel" &&
    host_path_resolves_in_root "$gemini_path"; then
    if has_block "$gemini_path"; then
        gemini_has_block=1
    fi
fi

gemini_decl="$(grep -E '^[[:space:]]*gemini-directive:' "$kit_root/PROMPTKIT.md" 2>/dev/null | tail -n 1 | tr -d '\r' | sed -e 's/^[[:space:]]*gemini-directive:[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/^`//' -e 's/`$//' || true)"
gemini_decl_lc="$(printf '%s' "$gemini_decl" | tr '[:upper:]' '[:lower:]')"
if [[ "$gemini_decl_lc" == "gemini.md" ]]; then
    gemini_declared=1
fi

agents_bytes=0
agents_has_block=0
if [[ -f "$kit_root/AGENTS.md" && -r "$kit_root/AGENTS.md" ]]; then
    agents_bytes="$(wc -c < "$kit_root/AGENTS.md" 2>/dev/null | tr -d ' ' || true)"
    if [[ ! "$agents_bytes" =~ ^[0-9]+$ ]]; then
        agents_bytes=0
    fi
    if has_block "$kit_root/AGENTS.md"; then
        agents_has_block=1
    fi
fi

gemini_block_bytes=0
if [[ "$gemini_has_block" -eq 1 ]]; then
    gemini_block_bytes="$(awk '/<!-- PROMPTKIT_START -->/{inblock=1} inblock{print} inblock && /<!-- PROMPTKIT_END -->/{exit}' "$gemini_path" | wc -c | tr -d ' ' || true)"
    if [[ ! "$gemini_block_bytes" =~ ^[0-9]+$ ]]; then
        gemini_block_bytes=0
    fi
fi

# A size-based split is only meaningful while AGENTS.md has no block yet: if it
# already carries one, the duplicate-copy check below governs instead.
if [[ "$gemini_has_block" -eq 1 && "$agents_has_block" -eq 0 ]]; then
    if [[ $((agents_bytes + gemini_block_bytes)) -gt "$HOST_FILE_CAP_BYTES" ]]; then
        gemini_split_valid=1
    fi
fi
if [[ "$gemini_has_block" -eq 1 && "$gemini_declared" -eq 1 ]]; then
    gemini_split_valid=1
fi

# On-disk engine identity for the per-host stamp audit. This is read-only and
# never changes the version row's reporting authority above.
disk_sha=""
disk_ver=""
if command -v git >/dev/null 2>&1; then
    disk_sha="$(git -C "$engine_dir" -c core.fsmonitor=false rev-parse --short HEAD 2>/dev/null || true)"
    disk_ver="$(git -C "$engine_dir" -c core.fsmonitor=false describe --tags --match 'v[0-9]*' 2>/dev/null || true)"
fi
if [[ -z "$disk_ver" ]]; then
    disk_ver="$disk_sha"
fi

# Audit one present host block's Engine: stamp. A stamp matching the on-disk
# short SHA is current. A resolvable older stamp that is an ancestor of HEAD is
# STALE; an unresolvable or non-ancestor stamp is DIVERGED. Without a git engine
# (courier install) every host is compared with the first installed stamp.
audit_host_stamp() {
    local rel="$1" path="$2" line ver sha
    line="$(host_block_engine_line "$path")"
    if [[ -z "$line" || ! "$line" =~ $ENGINE_STAMP_RE ]]; then
        emit "host:$rel" 'INCOMPLETE' 'managed directive block has no Engine: <ver> (<sha>) stamp' 'Re-run the installer to refresh and stamp this host directive block'
        return 0
    fi
    ver="${BASH_REMATCH[1]}"
    sha="${BASH_REMATCH[2]}"
    local disk_detail="${disk_ver:-unknown} (${disk_sha:-unknown})"
    if [[ -n "$disk_sha" ]]; then
        if [[ "$sha" == "$disk_sha"* || "$disk_sha" == "$sha"* ]]; then
            emit "host:$rel" 'OK' "managed directive block present; Engine stamp $ver ($sha) matches on-disk $disk_detail" '-'
        elif ! git -C "$engine_dir" -c core.fsmonitor=false rev-parse --verify --quiet "$sha^{commit}" >/dev/null 2>&1; then
            emit "host:$rel" 'DIVERGED' "host Engine stamp $ver ($sha) does not resolve to a commit in the engine repository (on-disk $disk_detail)" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
        elif git -C "$engine_dir" -c core.fsmonitor=false merge-base --is-ancestor "$sha" HEAD >/dev/null 2>&1; then
            emit "host:$rel" 'STALE' "host Engine stamp $ver ($sha) is behind on-disk engine $disk_detail" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
        else
            emit "host:$rel" 'DIVERGED' "host Engine stamp $ver ($sha) is not an ancestor of on-disk engine $disk_detail" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
        fi
    elif [[ -n "$stamp_sha" ]]; then
        if [[ "$sha" == "$stamp_sha"* || "$stamp_sha" == "$sha"* ]]; then
            emit "host:$rel" 'OK' "managed directive block present; Engine stamp $ver ($sha) matches the first installed host stamp" '-'
        else
            emit "host:$rel" 'DIVERGED' "host Engine stamp $ver ($sha) differs from the first installed host stamp ($stamp_sha) and no git engine is available to compare" 'Re-run the installer to refresh this host directive block; doctor never rewrites it'
        fi
    else
        emit "host:$rel" 'OK' "managed directive block present; Engine stamp $ver ($sha) (engine identity unavailable)" '-'
    fi
}

check_host_rel() {
    local rel="$1" path="$kit_root/$1"
    # Never write through a link (#848). A symlinked host file (including a
    # dangling one) or a symlinked parent directory has no trustworthy
    # in-project target: --fix would append through whatever it resolves to.
    if host_path_has_symlink "$rel"; then
        emit "host:$rel" 'INCOMPLETE' 'host path is or contains a symlink' 'Replace the symlink with a regular directory and file inside the project root'
        INSTALLED_HOSTS+=("$rel")
        return 0
    fi

    # A GEMINI.md block beside an AGENTS.md block is double injection whether
    # or not a split was declared: #764 keeps the default install to AGENTS.md.
    if [[ "$rel" == "AGENTS.md" && "$gemini_has_block" -eq 1 ]] && [[ -f "$path" && -r "$path" ]] && has_block "$path"; then
        emit "host:$rel" 'DIVERGED' 'GEMINI.md and AGENTS.md both carry the managed directive block' 'Remove the duplicate block from GEMINI.md, or remove the AGENTS.md block when a split is intended'
        INSTALLED_HOSTS+=("$rel")
        return 0
    fi
    if [[ "$rel" == "AGENTS.md" && "$gemini_split_valid" -eq 1 ]]; then
        if [[ -e "$path" && ( ! -f "$path" || ! -r "$path" ) ]]; then
            emit "host:$rel" 'INCOMPLETE' 'host file unreadable' 'Restore read access to the host directive file'
        else
            emit "host:$rel" 'SKIP(intentional host split)' 'managed directive block lives in GEMINI.md (split declared or host cap reached)' '-'
        fi
        INSTALLED_HOSTS+=("$rel")
        return 0
    fi

    # --fix must not append a second directive block when an unqualified
    # GEMINI.md block already exists beside an AGENTS.md that has none. Report
    # the conflict and leave AGENTS.md byte-identical.
    if [[ "$rel" == "AGENTS.md" && "$fix" -eq 1 && "$gemini_has_block" -eq 1 && "$gemini_split_valid" -eq 0 ]] &&
        [[ -f "$path" && -r "$path" ]] && ! has_block "$path"; then
        emit "host:$rel" 'DIVERGED' 'GEMINI.md carries a managed directive block but no valid split is declared; refusing to append a second block to AGENTS.md' 'Declare gemini-directive: GEMINI.md, remove the GEMINI.md block, or move the managed block to AGENTS.md manually'
        INSTALLED_HOSTS+=("$rel")
        return 0
    fi

    if [[ "$rel" == "GEMINI.md" ]]; then
        if [[ ! -e "$path" ]]; then
            if [[ "$gemini_declared" -eq 1 ]]; then
                emit "host:$rel" 'MISSING' 'declared host split file absent' 'Create GEMINI.md with the managed directive block, or remove the gemini-directive declaration'
            fi
            return 0
        fi
        if ! host_path_resolves_in_root "$path"; then
            emit "host:$rel" 'INCOMPLETE' 'host path resolves outside the project root' 'Restore a regular host directive file inside the project root'
            INSTALLED_HOSTS+=("$rel")
            return 0
        fi
        if [[ ! -f "$path" || ! -r "$path" ]]; then
            emit "host:$rel" 'INCOMPLETE' 'host file unreadable' 'Restore read access to the host directive file'
            INSTALLED_HOSTS+=("$rel")
            return 0
        fi
        if has_block "$path"; then
            audit_host_stamp "$rel" "$path"
        elif [[ "$gemini_declared" -eq 1 ]]; then
            emit "host:$rel" 'MISSING' 'declared host split has no managed directive block' 'Add the managed directive block to GEMINI.md, or remove the gemini-directive declaration'
        else
            emit "host:$rel" 'SKIP(no managed block)' 'host file present without a managed directive block' '-'
        fi
        INSTALLED_HOSTS+=("$rel")
        return 0
    fi

    if [[ ! -e "$path" ]]; then
        if [[ "$rel" == "AGENTS.md" ]]; then
            emit "host:$rel" 'MISSING' 'universal host file absent' 'Re-run the installer to create AGENTS.md'
        else
            emit "host:$rel" 'SKIP(not installed)' 'host file not present' '-'
        fi
        return 0
    fi
    # Defence in depth: even a link-free path must canonicalize under the
    # project root before --fix is allowed to append to it.
    if ! host_path_resolves_in_root "$path"; then
        emit "host:$rel" 'INCOMPLETE' 'host path resolves outside the project root' 'Restore a regular host directive file inside the project root'
        INSTALLED_HOSTS+=("$rel")
        return 0
    fi
    if [[ ! -f "$path" || ! -r "$path" ]]; then
        emit "host:$rel" 'INCOMPLETE' 'host file unreadable' 'Restore read access to the host directive file'
        INSTALLED_HOSTS+=("$rel")
        return 0
    fi
    if has_block "$path"; then
        audit_host_stamp "$rel" "$path"
    elif [[ "$fix" -eq 1 ]]; then
        # The rendered block embeds the engine path, so a repair that cannot
        # resolve it would write an unusable block into the host file. Verify
        # usability first and leave the host file untouched when it fails.
        if ! engine_directive_usable; then
            emit "host:$rel" 'MISSING' "repaired block would reference a missing engine path ($engine_relpath/workflows/route.md)" 'Restore the engine workflows/ directory or re-run the installer'
        elif ! fix_host_block "$path" || ! has_block "$path"; then
            emit "host:$rel" 'MISSING' 'no PROMPTKIT_START block' 'Run the installer or pk:doctor --fix to re-emit the managed directive block'
        else
            emit "host:$rel" 'OK' 'managed directive block re-emitted by --fix' '-'
        fi
    else
        emit "host:$rel" 'MISSING' 'no PROMPTKIT_START block' 'Run the installer or pk:doctor --fix to re-emit the managed directive block'
    fi
    INSTALLED_HOSTS+=("$rel")
}

INSTALLED_HOSTS=()
audit_rels=()
seen_rels=" "
for id in $HOST_IDS; do
    rel="$(host_relpath "$id")"
    [[ -n "$rel" ]] || continue
    # Several host ids can resolve to the same file (gemini -> AGENTS.md, issue
    # #764). Report each target file once so the row list stays one row per file.
    case "$seen_rels" in
        *" $rel "*) continue ;;
    esac
    seen_rels="$seen_rels$rel "
    audit_rels+=("$rel")
done
if [[ "$gemini_present" -eq 1 || "$gemini_declared" -eq 1 ]]; then
    case "$seen_rels" in
        *" GEMINI.md "*) ;;
        *) audit_rels+=("GEMINI.md") ;;
    esac
fi
if [[ -e "$kit_root/$CURSOR_MDC_REL" || -L "$kit_root/$CURSOR_MDC_REL" ]]; then
    case "$seen_rels" in
        *" $CURSOR_MDC_REL "*) ;;
        *) audit_rels+=("$CURSOR_MDC_REL") ;;
    esac
fi
for rel in "${audit_rels[@]+"${audit_rels[@]}"}"; do
    check_host_rel "$rel"
done

# --- Check 2: version -----------------------------------------------------
# Issue #545's six-state table (workflows/sync.md, Engine Version & Drift
# Audit), implemented as read-only git comparisons. Map: ok->OK (covers a
# current engine and one strictly ahead of upstream), behind(+n)->STALE(+n),
# diverged->DIVERGED (neither side is an ancestor of the other), unknown->
# SKIP(no engine stamp), shallow-or-offline->SKIP(shallow-or-offline),
# not-a-git-install->SKIP(not-a-git-install). Tests run top-to-bottom, first
# match wins.
resolve_upstream() {
    local sym c
    sym="$(git -C "$engine_dir" -c core.fsmonitor=false symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null || true)"
    if [[ -n "$sym" ]] && git -C "$engine_dir" -c core.fsmonitor=false rev-parse --verify --quiet "$sym^{commit}" >/dev/null 2>&1; then
        printf '%s' "$sym"
        return 0
    fi
    for c in refs/remotes/origin/main refs/remotes/origin/master refs/remotes/upstream/main origin/main origin/master; do
        if git -C "$engine_dir" -c core.fsmonitor=false rev-parse --verify --quiet "$c^{commit}" >/dev/null 2>&1; then
            printf '%s' "$c"
            return 0
        fi
    done
    return 0
}

check_version() {
    if [[ -z "$stamp_ver" || -z "$stamp_sha" ]]; then
        emit 'version' 'SKIP(no engine stamp)' 'no Engine: <ver> (<sha>) stamp in any installed host directive' 'Re-run the installer to stamp the engine identity'
        return 0
    fi
    if [[ ! -e "$engine_dir/.git" ]]; then
        emit 'version' 'SKIP(not-a-git-install)' 'no .git in engine dir (courier install)' 'Version comes from the release tarball; no git drift to measure'
        return 0
    fi
    if ! command -v git >/dev/null 2>&1; then
        emit 'version' 'SKIP(shallow-or-offline)' 'git unavailable' 'Install git to enable engine drift checks'
        return 0
    fi
    local is_shallow upstream mb rev count
    is_shallow="$(git -C "$engine_dir" -c core.fsmonitor=false rev-parse --is-shallow-repository 2>/dev/null || true)"
    if [[ "$is_shallow" != "false" ]]; then
        emit 'version' 'SKIP(shallow-or-offline)' 'shallow or offline checkout' 'Fetch full history (git fetch --unshallow) to check drift'
        return 0
    fi
    upstream="$(resolve_upstream)"
    if [[ -z "$upstream" ]]; then
        emit 'version' 'SKIP(shallow-or-offline)' 'upstream ref unresolved' 'Resolve origin/main (or the engine default branch) to enable drift checks'
        return 0
    fi
    if git -C "$engine_dir" -c core.fsmonitor=false merge-base --is-ancestor HEAD "$upstream" >/dev/null 2>&1; then
        mb=0
    else
        mb=$?
    fi
    if [[ "$mb" -eq 1 ]]; then
        # HEAD is not an ancestor of upstream. That is either an engine strictly
        # AHEAD of upstream (every PR branch) or one that has genuinely diverged,
        # and a single is-ancestor call cannot tell them apart. Probe the reverse
        # direction: when upstream IS an ancestor of HEAD the engine is strictly
        # ahead, has nothing to reconcile, and is not drift.
        rev=0
        git -C "$engine_dir" -c core.fsmonitor=false merge-base --is-ancestor "$upstream" HEAD >/dev/null 2>&1 || rev=$?
        if [[ "$rev" -eq 0 ]]; then
            emit 'version' 'OK' "engine $stamp_ver ($stamp_sha) current" '-'
            return 0
        fi
        if [[ "$rev" -ne 1 ]]; then
            emit 'version' 'SKIP(shallow-or-offline)' "merge-base returned unexpected status $rev" 'Resolve the upstream ref and re-run'
            return 0
        fi
        emit 'version' "DIVERGED" "engine $stamp_ver diverged from $upstream" 'Reconcile the engine checkout with upstream manually; doctor never fetches or resets'
        return 0
    fi
    if [[ "$mb" -ne 0 ]]; then
        emit 'version' 'SKIP(shallow-or-offline)' "merge-base returned unexpected status $mb" 'Resolve the upstream ref and re-run'
        return 0
    fi
    count="$(git -C "$engine_dir" -c core.fsmonitor=false rev-list --count "HEAD..$upstream" 2>/dev/null || true)"
    if [[ -z "$count" ]]; then
        emit 'version' 'SKIP(shallow-or-offline)' 'rev-list failed' 'Resolve the upstream ref and re-run'
        return 0
    fi
    if [[ "$count" -gt 0 ]]; then
        emit 'version' "STALE(+$count)" "engine $stamp_ver is $count commit(s) behind $upstream" 'Offer pk:sync upgrade (read-only doctor never upgrades)'
    else
        emit 'version' 'OK' "engine $stamp_ver ($stamp_sha) current" '-'
    fi
    return 0
}

check_version

# --- Check 2b: branch freshness (Issue #834) ------------------------------
# Read-only staleness of the project checkout's current branch against its
# configured upstream, using only `rev-parse` and `rev-list` (the doctor
# allowlist). This reads the local tracking ref and never fetches: a stale
# tracking ref can under-report behindness, never invent it. The row exists so
# pk:checkpoint can refuse to write docs/STATE.md from a stale base.
check_branch_freshness() {
    local branch upstream counts ahead behind detail
    if ! git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --git-dir >/dev/null 2>&1; then
        emit 'branch-freshness' 'SKIP(no-upstream)' 'not a git checkout, so there is no upstream to compare' 'Run pk:checkpoint from the project checkout or work inside git'
        return 0
    fi
    if ! git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
        emit 'branch-freshness' 'SKIP(no-upstream)' 'the project branch has no commits yet, so it has no upstream' 'Commit the initial project state before comparing against an upstream'
        return 0
    fi
    branch="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [[ -z "$branch" || "$branch" == 'HEAD' ]]; then
        emit 'branch-freshness' 'SKIP(detached)' 'HEAD is detached, so there is no branch to compare' 'Check out a branch with a configured upstream before a state write'
        return 0
    fi
    upstream="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
    if [[ -z "$upstream" ]]; then
        emit 'branch-freshness' 'SKIP(no-upstream)' "branch $branch has no configured upstream" 'Configure an upstream (git branch --set-upstream-to=<remote>/<branch>) before a state write'
        return 0
    fi
    counts="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-list --left-right --count 'HEAD...@{upstream}' 2>/dev/null || true)"
    ahead="${counts%%[[:space:]]*}"
    behind="${counts##*[[:space:]]}"
    if [[ ! "$ahead" =~ ^[0-9]+$ || ! "$behind" =~ ^[0-9]+$ ]]; then
        emit 'branch-freshness' 'INCOMPLETE' "could not compare $branch with $upstream" 'Re-run pk:doctor and verify the upstream ref exists'
        return 0
    fi
    if (( behind > 0 )); then
        detail="branch $branch is $behind commit(s) behind $upstream (local tracking ref; no fetch was performed)"
        if (( ahead > 0 )); then detail="$detail and $ahead commit(s) ahead (diverged)"; fi
        emit 'branch-freshness' "STALE(+$behind)" "$detail" 'Merge or rebase onto the upstream before writing or archiving docs/STATE.md'
        return 0
    fi
    detail="branch $branch is level with $upstream (local tracking ref; no fetch was performed)"
    if (( ahead > 0 )); then detail="branch $branch is $ahead commit(s) ahead of $upstream (local tracking ref; no fetch was performed)"; fi
    emit 'branch-freshness' 'OK' "$detail" '-'
}

check_branch_freshness

# --- Check 3: ignore-state ------------------------------------------------
# Three-way status branch from check-harness-security.sh:58-72. `--no-index`
# matches that precedent: it classifies managed paths by the ignore rules that
# apply to them even when they are tracked, which is the question doctor asks.
# exit 0 -> IGNORED(<rule source>); exit 1 -> OK; anything else -> INCOMPLETE.
check_ignore_one() {
    local rel="$1" out st rule
    if out="$(git -C "$kit_root" -c core.fsmonitor=false check-ignore --no-index -v -- "$rel" 2>/dev/null)"; then
        st=0
    else
        st=$?
    fi
    case "$st" in
        0)
            rule="${out%%$'\t'*}"
            [[ -n "$rule" ]] || rule='(unknown rule)'
            emit "ignore:$rel" "IGNORED($rule)" 'managed path is matched by an ignore rule' 'Un-ignore the managed path if it must be tracked, or keep the intentional ignore'
            ;;
        1)
            emit "ignore:$rel" 'OK' 'not ignored' '-'
            ;;
        *)
            emit "ignore:$rel" 'INCOMPLETE' "git check-ignore returned unexpected status $st" 'Investigate why git could not classify the path'
            ;;
    esac
}

check_ignore_state() {
    if [[ ! -e "$project_root/.git" ]]; then
        if [[ "$engine_outside_project" -eq 1 ]]; then
            emit "ignore:$engine_relpath" 'SKIP(engine outside project root)' '-' '-'
        else
            emit "ignore:$engine_relpath" 'SKIP(not-a-git-install)' 'no .git in project root (courier install)' 'Ignore state is not measurable without a git repository'
        fi
        emit 'ignore:PROMPTKIT.md' 'SKIP(not-a-git-install)' 'no .git in project root (courier install)' '-'
        emit 'ignore:docs' 'SKIP(not-a-git-install)' 'no .git in project root (courier install)' '-'
        return 0
    fi
    if ! command -v git >/dev/null 2>&1; then
        if [[ "$engine_outside_project" -eq 1 ]]; then
            emit "ignore:$engine_relpath" 'SKIP(engine outside project root)' '-' '-'
        else
            emit "ignore:$engine_relpath" 'SKIP(git unavailable)' 'git unavailable' 'Install git to inspect ignore state'
        fi
        return 0
    fi
    if [[ "$engine_outside_project" -eq 1 ]]; then
        emit "ignore:$engine_relpath" 'SKIP(engine outside project root)' '-' '-'
    else
        check_ignore_one "$engine_relpath"
    fi
    check_ignore_one 'PROMPTKIT.md'
    check_ignore_one 'docs'
    # Explicit length guard: bash 3.2 errors on an empty array under `set -u`.
    if [[ "${#INSTALLED_HOSTS[@]}" -gt 0 ]]; then
        local hrel
        for hrel in "${INSTALLED_HOSTS[@]}"; do
            check_ignore_one "$hrel"
        done
    fi
    return 0
}

check_ignore_state

# --- Check 3b: submodule registration (Issue #667) -------------------------
# A `.promptkit` installed as a git submodule is recorded in the index as a
# gitlink (mode 160000). Without a matching `.gitmodules` mapping the clone
# that matters — a fresh `git clone` of the consumer project — materializes an
# EMPTY `.promptkit/` (its scripts are absent), so a CI gate that runs kit
# scripts fails unreproducibly while the original checkout keeps working.
# Recovery is non-obvious (`git submodule add` refuses the existing path), so
# the doctor names the exact two-step repair. Purely read-only: `git rev-parse`
# and `git ls-files` plus a file read of `.gitmodules`.
check_submodule() {
    if [[ "$engine_outside_project" -ne 0 ]]; then
        emit 'submodule' 'SKIP(engine outside project)' 'the engine directory is not tracked under the project root' '-'
        return 0
    fi
    if ! command -v git >/dev/null 2>&1; then
        emit 'submodule' 'SKIP(git unavailable)' 'git is not on PATH' 'Install git to enable submodule registration checks'
        return 0
    fi
    local toplevel entry mode engine_from_top
    toplevel="$(git -C "$project_root" rev-parse --show-toplevel 2>/dev/null || true)"
    if [[ -z "$toplevel" ]]; then
        emit 'submodule' 'SKIP(no git repo)' 'the project root is not inside a git work tree' '-'
        return 0
    fi
    engine_from_top="${engine_dir#"$toplevel"/}"
    if [[ "$engine_from_top" == "$engine_dir" ]]; then
        emit 'submodule' 'SKIP(engine outside repo)' 'the engine directory is outside this git work tree' '-'
        return 0
    fi
    entry="$(git -C "$toplevel" ls-files -s -- "$engine_from_top" 2>/dev/null | head -n 1)"
    mode="${entry%% *}"
    if [[ "$mode" != "160000" ]]; then
        emit 'submodule' 'SKIP(not a submodule install)' 'the engine directory is not recorded as a gitlink (mode 160000)' '-'
        return 0
    fi
    # Split on the first '=' and trim both sides for an exact compare: the old
    # ERE escaped only dots, so regex metacharacters (+, (, ), [, ]) in the
    # engine path could silently miss or over-match. Strip a trailing \r first:
    # a CRLF .gitmodules (a core.autocrlf=true checkout) carries one on every
    # line, the [ \t] trims below do not remove it, and the value compare then
    # missed every mapping.
    if [[ -f "$toplevel/.gitmodules" ]] && awk -v want="$engine_from_top" '{
        sub(/\r$/, "", $0)
        eq = index($0, "=")
        if (eq > 0) {
            key = substr($0, 1, eq - 1); sub(/^[ \t]+/, "", key); sub(/[ \t]+$/, "", key)
            val = substr($0, eq + 1); sub(/^[ \t]+/, "", val); sub(/[ \t]+$/, "", val)
            if (key == "path" && val == want) found = 1
        }
    } END { exit found ? 0 : 1 }' "$toplevel/.gitmodules"; then
        emit 'submodule' 'OK' "gitlink $engine_from_top is mapped in .gitmodules" '-'
        return 0
    fi
    emit 'submodule' 'MISSING(.gitmodules)' "gitlink $engine_from_top has no .gitmodules mapping; a fresh clone materializes an empty engine" "Run: git rm --cached $engine_from_top && git submodule add <repo-url> $engine_from_top, then commit the .gitmodules mapping"
    return 0
}

check_submodule

# --- Check 4: docs-drift --------------------------------------------------
# Three-store precedence (protocols/context-sync.md §3.2): the Task Record at
# docs/tasks/<task-id>.md is canonical, STATE.md §3A is a synchronized
# projection that must not override it, and a harness handoff store is
# reference-only and can NEVER introduce a DIVERGED verdict. The comparison is
# deliberately conservative about values, but it now reports coverage: OK(N/N)
# only when every required shared field has a concrete, matching value;
# PARTIAL(n/N) names missing or placeholder fields and is advisory unless
# --strict/--release; DIVERGED(n/N: fields) names concrete disagreements;
# INCOMPLETE(no comparable labels) is the #832 fail-closed fallback when 3A is
# populated but the Task Record exposes none of the canonical headers. Any
# absent store degrades to SKIP(<reason>) and never fails the run.
# Shared fields derived from the shipped state-tracker-template.md section 3A
# and the shipped execution-task-record-template.md. Each entry is
# "<3A label>|<Task Record label>|<class>". Owner is projected as "Owner /
# Current Actor" in 3A and "Current Actor" in the Task Record (the live-actor
# field; the record's "Owner / Actor" header field is the assignment, not the
# projection). No invented fields. The pair list AND the class assignment are
# identical in check-doctor.ps1, validate-execution-control.sh, and
# validate-execution-control.ps1 — enforced by
# scripts/tests/run-projection-parity-tests.sh / .ps1 (#669).
# Classes (#671): machine = byte-exact after extraction; prose = normalized
# (all leading/trailing backticks stripped, internal whitespace runs collapsed)
# so 3A prose may reflow without diverging.
# Asymmetric labels (#824): when a 3A label maps to a differently named Task
# Record label, the detail and remediation name both sides so an operator does
# not hunt for a field that is spelled differently in the other store. The
# DIVERGED status token itself is unchanged.
# Prints "<3A label><TAB><Task Record label>" when the two names differ, and
# prints nothing when they match. Used only to explain a divergence (#824).
field_label_pair() {
    local want="$1" pair p rest r
    for pair in "${SHARED_PROJECTION_FIELDS[@]}"; do
        p="${pair%%|*}"
        rest="${pair#*|}"
        r="${rest%%|*}"
        if [[ "$p" == "$want" && "$p" != "$r" ]]; then
            printf '%s\t%s\n' "$p" "$r"
            return 0
        fi
    done
    return 1
}

# Join arguments with "; " for the compact field lists in docs-drift details.
join_semicolon() {
    local joined="" item
    for item in "$@"; do
        if [[ -z "$joined" ]]; then joined="$item"; else joined="$joined; $item"; fi
    done
    printf '%s' "$joined"
}

SHARED_PROJECTION_FIELDS=(
    'Task ID|Task ID|machine'
    'Execution State|Execution State|machine'
    'Active Task Pointer|Active Task Pointer|machine'
    'Next Action|Next Action|prose'
    'Owner / Current Actor|Current Actor|machine'
    'Ceremony Level|Ceremony Level|level'
    'Specification|Specification|prose'
    'Execution Scope|Execution Scope|prose'
    'Start Time|Start Time|machine'
    "Mapped \`pk:tasks\` Status|Mapped \`pk:tasks\` Status|machine"
)

# Prose-class normalization (#671): strip every leading/trailing backtick
# (deeper than proj_field's single pair), collapse internal whitespace runs to
# single spaces, then trim — byte-exact equality on the normalized form.
normalize_prose() {
    local val="$1"
    while [[ "$val" == \`* ]]; do val="${val#\`}"; done
    while [[ "$val" == *\` ]]; do val="${val%\`}"; done
    val="$(printf '%s' "$val" | tr -s ' \t\n' ' ')"
    val="${val#"${val%%[![:space:]]*}"}"
    val="${val%"${val##*[![:space:]]}"}"
    printf '%s' "$val"
}

# Level-class normalization (#668): records and projections may name the same
# ceremony level with different vocabularies ("Level 2 (Controlled)" vs
# "Level 2 (Controlled Work)" vs "L2" vs "2"); compare the parsed digit, with
# the raw strings kept as the fallback when either side is not parseable.
# Same token grammar as validate-execution-control's parse_ceremony_level.
parse_ceremony_level() {
    local val
    val="$(printf '%s' "$1" | tr -s ' \t\n' ' ')"
    val="${val#"${val%%[![:space:]]*}"}"
    val="${val%"${val##*[![:space:]]}"}"
    [ -z "$val" ] && return 0
    if [[ "$val" =~ ^[[:space:]]*(0|[Ll]evel[[:space:]]*0|[Ll]0)([^0-9]|$) ]]; then
        echo "0"
    elif [[ "$val" =~ ^[[:space:]]*(1|[Ll]evel[[:space:]]*1|[Ll]1)([^0-9]|$) ]]; then
        echo "1"
    elif [[ "$val" =~ ^[[:space:]]*(2|[Ll]evel[[:space:]]*2|[Ll]2)([^0-9]|$) ]]; then
        echo "2"
    elif [[ "$val" =~ ^[[:space:]]*(3|[Ll]evel[[:space:]]*3|[Ll]3)([^0-9]|$) ]]; then
        echo "3"
    else
        echo "invalid"
    fi
}

proj_field() {
    local text="$1" label="$2" line val
    line="$(printf '%s\n' "$text" | grep -m1 -E "^- \*\*${label}\*\*:" 2>/dev/null || true)"
    if [[ -z "$line" ]]; then printf ''; return 0; fi
    val="${line#*:}"
    val="${val#"${val%%[![:space:]]*}"}"
    val="${val%"${val##*[![:space:]]}"}"
    val="${val#\`}"
    val="${val%\`}"
    val="${val%"${val##*[![:space:]]}"}"
    printf '%s' "$val"
}

is_placeholder() {
    local v="$1"
    if [[ -z "$v" || "$v" == '-' || "$v" == 'not tracked' ]]; then return 0; fi
    if [[ "$v" == *'<task-id>'* ]]; then return 0; fi
    if [[ "${v:0:1}" == '[' || "${v:0:1}" == '<' ]]; then return 0; fi
    return 1
}

# A Task ID may only become a path segment when it matches the canonical
# grammar scripts/validate-execution-control.sh enforces: the legacy
# date-prefixed form or the modern slug form. Template prose and free text
# must never reach docs/tasks/<id>.md even when they do not read as
# placeholders.
is_canonical_task_id() {
    local v="$1"
    [[ "$v" =~ ^TASK-[0-9]{4}-[0-9]{2}-[0-9]{2}-[a-z0-9][a-z0-9-]*$ ]] && return 0
    [[ "$v" =~ ^TASK-[a-z0-9]+(-[a-z0-9]+)*$ ]] && return 0
    return 1
}

check_docs_drift() {
    local total_fields="${#SHARED_PROJECTION_FIELDS[@]}"
    local state_file="$kit_root/docs/STATE.md"
    if [[ ! -f "$state_file" ]]; then
        emit 'docs-drift' 'SKIP(no STATE.md)' "no docs/STATE.md (coverage=0/$total_fields)" 'Create docs/STATE.md to enable the projection comparison'
        return 0
    fi
    local section
    section="$(awk '
        /^##[[:space:]]+3A\./ { f=1; next }
        f && /^##[[:space:]]/ { exit }
        f { print }
    ' "$state_file" 2>/dev/null || true)"
    if [[ -z "${section//[[:space:]]/}" ]]; then
        emit 'docs-drift' 'SKIP(no execution-control projection)' "docs/STATE.md has no 3A section (coverage=0/$total_fields)" 'Populate 3A when using Controlled Work'
        return 0
    fi
    local task_id task_record rec_rel rec_path rec_text pair p_label r_label p_val r_val compared
    local concrete_3a=0 missing_detail=""
    task_id="$(proj_field "$section" 'Task ID')"
    task_record="$(proj_field "$section" 'Task Record')"
    if is_placeholder "$task_record" && is_placeholder "$task_id"; then
        emit 'docs-drift' 'SKIP(no task record)' "no canonical Task Record referenced (no handoff.md and no Task Record) (coverage=0/$total_fields)" 'Create docs/tasks/<task-id>.md for Controlled Work'
        return 0
    fi
    rec_rel="$task_record"
    if is_placeholder "$rec_rel" && ! is_placeholder "$task_id"; then
        if is_canonical_task_id "$task_id"; then
            rec_rel="docs/tasks/$task_id.md"
        else
            emit 'docs-drift' 'SKIP(no task record)' "no canonical Task Record referenced (Task ID is not a canonical task identifier) (coverage=0/$total_fields)" 'Create docs/tasks/<task-id>.md for Controlled Work'
            return 0
        fi
    fi
    if is_placeholder "$rec_rel" || [[ "$rec_rel" == /* || "$rec_rel" == *'..'* ]]; then
        emit 'docs-drift' 'SKIP(no task record)' "canonical Task Record path is absent or unusable (coverage=0/$total_fields)" 'Create docs/tasks/<task-id>.md for Controlled Work'
        return 0
    fi
    rec_path="$kit_root/$rec_rel"
    if [[ ! -f "$rec_path" || ! -r "$rec_path" ]]; then
        emit 'docs-drift' 'SKIP(no task record)' "canonical Task Record not found at $rec_rel (coverage=0/$total_fields)" 'Create the referenced Task Record or fix its path'
        return 0
    fi
    rec_text="$(cat -- "$rec_path")"
    local diff_count=0 diff_joined="" gap_joined=""
    local matched=0
    local record_concrete=0 hints="" remedies="" detail remediation
    compared=0
    concrete_3a=0
    missing_detail=""
    for pair in "${SHARED_PROJECTION_FIELDS[@]}"; do
        IFS='|' read -r p_label r_label class <<< "$pair"
        p_val="$(proj_field "$section" "$p_label")"
        r_val="$(proj_field "$rec_text" "$r_label")"
        if [[ "$class" == "prose" ]]; then
            p_val="$(normalize_prose "$p_val")"
            r_val="$(normalize_prose "$r_val")"
        elif [[ "$class" == "level" ]]; then
            p_parse="$(parse_ceremony_level "$p_val")"
            r_parse="$(parse_ceremony_level "$r_val")"
            if [[ -n "$p_parse" && -n "$r_parse" && "$p_parse" != "invalid" && "$r_parse" != "invalid" ]]; then
                p_val="$p_parse"
                r_val="$r_parse"
            fi
        fi
        if ! is_placeholder "$p_val"; then concrete_3a=1; fi
        if ! is_placeholder "$r_val"; then record_concrete=1; fi
        if is_placeholder "$p_val" || is_placeholder "$r_val"; then
            if [[ -z "$p_val" && -z "$r_val" ]]; then
                gap_item="$p_label (missing in both stores)"
            elif [[ -z "$p_val" ]]; then
                gap_item="$p_label (missing in STATE 3A)"
            elif [[ -z "$r_val" ]]; then
                gap_item="$r_label (missing in Task Record)"
            elif is_placeholder "$p_val"; then
                gap_item="$p_label (placeholder in STATE 3A)"
            else
                gap_item="$r_label (placeholder in Task Record)"
            fi
            if [[ -z "$gap_joined" ]]; then gap_joined="$gap_item"; else gap_joined="$gap_joined; $gap_item"; fi
            if is_placeholder "$r_val"; then
                if [[ -z "$missing_detail" ]]; then
                    missing_detail="\`$r_label\`"
                else
                    missing_detail="$missing_detail, \`$r_label\`"
                fi
            fi
            continue
        fi
        compared=$((compared + 1))
        if [[ "$p_val" != "$r_val" ]]; then
            diff_count=$((diff_count + 1))
            if [[ -z "$diff_joined" ]]; then diff_joined="$p_label"; else diff_joined="$diff_joined; $p_label"; fi
            if pair_labels="$(field_label_pair "$p_label")"; then
                p_label_name="$(printf '%s' "$pair_labels" | cut -f1)"
                r_label_name="$(printf '%s' "$pair_labels" | cut -f2)"
                if [[ -z "$hints" ]]; then
                    hints="STATE 3A \"$p_label_name\" maps to Task Record \"$r_label_name\""
                else
                    hints="$hints; STATE 3A \"$p_label_name\" maps to Task Record \"$r_label_name\""
                fi
                if [[ -z "$remedies" ]]; then
                    remedies="Copy the record's \"$r_label_name\" value into 3A's \"$p_label_name\"."
                else
                    remedies="$remedies Copy the record's \"$r_label_name\" value into 3A's \"$p_label_name\"."
                fi
            fi
        else
            matched=$((matched + 1))
        fi
    done
    if [[ "$diff_count" -gt 0 ]]; then
        detail="projection disagrees with the canonical Task Record on $diff_joined (coverage=$compared/$total_fields matched=$matched/$total_fields diverged=$diff_count)"
        if [[ -n "$gap_joined" ]]; then detail="$detail; gaps: $gap_joined"; fi
        if [[ -n "$hints" ]]; then detail="$detail — $hints"; fi
        remediation="Reconcile 3A to the Task Record (the Task Record is authoritative)."
        if [[ -n "$remedies" ]]; then remediation="$remediation $remedies"; fi
        emit 'docs-drift' "DIVERGED($compared/$total_fields: $diff_joined)" "$detail" "$remediation"
    elif [[ "$compared" -eq "$total_fields" ]]; then
        emit 'docs-drift' "OK($compared/$total_fields)" "projection agrees with the canonical Task Record on all $total_fields required shared fields (coverage=$compared/$total_fields)" '-'
    elif [[ "$concrete_3a" -eq 1 && "$record_concrete" -eq 0 ]]; then
        if [[ -z "$missing_detail" ]]; then missing_detail="no canonical label is present"; fi
        emit 'docs-drift' 'INCOMPLETE(no comparable labels)' "STATE 3A carries concrete projection values but the Task Record exposes none of the canonical headers: $missing_detail (coverage=$compared/$total_fields)" "Align the Task Record headers to the canonical labels ($missing_detail); label aliases are not supported."
    elif [[ "$concrete_3a" -eq 0 ]]; then
        emit 'docs-drift' 'SKIP(no comparable field)' "no shared field has concrete values in STATE 3A (coverage=$compared/$total_fields)" 'Populate the 3A projection and the Task Record with concrete, aligned values'
    else
        emit 'docs-drift' "PARTIAL($compared/$total_fields)" "projection covers $compared of $total_fields required shared fields; gaps: $gap_joined (coverage=$compared/$total_fields)" "Populate the missing or placeholder shared fields in both stores so coverage reaches $total_fields/$total_fields; --strict/--release fails closed on partial coverage."
    fi
    return 0
}

check_docs_drift

# --- Check 4b: state freshness & size guard (Issue #791) -------------------
# Bounded live-projection guard. Measures docs/STATE.md in lines and in the
# repository's token convention ((bytes + 2) / 4), then compares against the
# optional `state-guard: lines=.. tokens=.. commits=..` declaration in
# PROMPTKIT.md (defaults 500 / 6000 / 25; `off` disables the row). Staleness is
# the number of commits since the last commit that touched docs/STATE.md,
# computed with rev-list only. A half that cannot be measured degrades to SKIP,
# never to OK.
state_guard_num() {
    local key="$1" fallback="$2"
    if [[ "$state_guard_line" =~ (^|[[:space:]])${key}=([0-9]+)([[:space:]]|$) ]]; then
        printf '%s' "${BASH_REMATCH[2]}"
    else
        printf '%s' "$fallback"
    fi
}


# Deterministic eligibility for the checkpoint rollover contract (#835): can an
# overage be reduced by archiving blocks workflows/checkpoint.md already owns?
#   Section 2 checked tasks, Section 5 resolved blockers, Section 8 rows beyond
#   the retention window (the ten most recent dated rows), and Section 9 ledger
#   rows older than ~30 days relative to the newest dated row in that section.
# The newest recorded row anchors the window instead of the wall clock, so the
# same file always produces the same verdict.
state_section() {
    local file="$1" heading="$2"
    awk -v h="$heading" '
        $0 ~ "^##[[:space:]]+" h { f=1; next }
        f && /^##[[:space:]]/ { exit }
        f { print }
    ' "$file" 2>/dev/null || true
}

state_archivable_count() {
    local file="$1" s2 s5 s8 s9 total=0 rows counted
    s2="$(state_section "$file" '2\.')"
    if [[ -n "$s2" ]]; then
        counted="$(printf '%s\n' "$s2" | grep -Ec '^[[:space:]]*-[[:space:]]*\[[xX]\]' || true)"
        [[ "$counted" =~ ^[0-9]+$ ]] || counted=0
        total=$((total + counted))
    fi
    s5="$(state_section "$file" '5\.')"
    if [[ -n "$s5" ]]; then
        counted="$(printf '%s\n' "$s5" | awk '
            /^[[:space:]]*-[[:space:]]*\[[xX]\]/ { n++; next }
            { l=tolower($0); if (l ~ /resolved/ && l !~ /unresolved/) n++ }
            END { print n+0 }
        ')"
        [[ "$counted" =~ ^[0-9]+$ ]] || counted=0
        total=$((total + counted))
    fi
    s8="$(state_section "$file" '8\.')"
    if [[ -n "$s8" ]]; then
        rows="$(printf '%s\n' "$s8" | awk -F'|' '
            /^[[:space:]]*\|/ {
                d=$2; gsub(/[[:space:]]/, "", d)
                if (d ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) c++
            }
            END { print c+0 }
        ')"
        [[ "$rows" =~ ^[0-9]+$ ]] || rows=0
        if (( rows > 10 )); then total=$((total + rows - 10)); fi
    fi
    s9="$(state_section "$file" '9\.')"
    if [[ -n "$s9" ]]; then
        counted="$(printf '%s\n' "$s9" | awk -F'|' '
            /^[[:space:]]*\|/ {
                d=$2; sub(/^[[:space:]]*/, "", d)
                if (d ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) {
                    split(substr(d,1,10), p, "-")
                    y=p[1]+0; m=p[2]+0; day=p[3]+0
                    if (m<=2) { y--; m+=12 }
                    era=int((y>=0?y:y-399)/400); yoe=y-era*400
                    doy=int((153*(m-3)+2)/5)+day-1
                    doe=yoe*365+int(yoe/4)-int(yoe/100)+doy
                    ord[c++]=era*146097+doe-719468
                }
            }
            END {
                if (c==0) { print 0; exit }
                newest=ord[0]
                for (i=1;i<c;i++) if (ord[i]>newest) newest=ord[i]
                n=0
                for (i=0;i<c;i++) if (ord[i] < newest-30) n++
                print n
            }
        ')"
        [[ "$counted" =~ ^[0-9]+$ ]] || counted=0
        total=$((total + counted))
    fi
    printf '%s' "$total"
}

state_bloat_remediation() {
    local eligible="$1"
    if (( eligible > 0 )); then
        printf '%s' 'Archive completed items to docs/STATE-ARCHIVE.md (pk:checkpoint archival flow)'
    else
        printf '%s' 'No archivable blocks remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval'
    fi
}

check_state_freshness() {
    local state_file="$kit_root/docs/STATE.md"
    if [[ ! -f "$state_file" || ! -r "$state_file" ]]; then
        emit 'state-freshness' 'SKIP(no STATE.md)' 'no readable docs/STATE.md' 'Create docs/STATE.md to enable the freshness guard'
        return 0
    fi
    if [[ "$state_guard_line" =~ ^state-guard:[[:space:]]*(off|disabled)([[:space:]]|$) ]]; then
        emit 'state-freshness' 'SKIP(guard off)' 'state-guard is off in PROMPTKIT.md' 'Remove the off setting to re-enable the freshness guard'
        return 0
    fi
    local max_lines max_tokens max_commits lines bytes tokens
    max_lines="$(state_guard_num lines 500)"
    max_tokens="$(state_guard_num tokens 6000)"
    max_commits="$(state_guard_num commits 25)"
    lines="$(awk 'END { print NR }' "$state_file" 2>/dev/null || true)"
    bytes="$(wc -c < "$state_file" 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ ! "$lines" =~ ^[0-9]+$ || ! "$bytes" =~ ^[0-9]+$ ]]; then
        emit 'state-freshness' 'INCOMPLETE' 'docs/STATE.md could not be measured (line or byte read failed)' 'Check file permissions and re-run pk:doctor'
        return 0
    fi
    tokens=$(( (bytes + 2) / 4 ))
    local state_sha="" commits_since="" history="unverified"
    if command -v git >/dev/null 2>&1; then
        state_sha="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-list -1 HEAD -- docs/STATE.md 2>/dev/null || true)"
        if [[ -n "$state_sha" ]]; then
            commits_since="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-list --count "$state_sha..HEAD" 2>/dev/null || true)"
            if [[ "$commits_since" =~ ^[0-9]+$ ]]; then history="measured"; fi
        fi
    fi
    local over="" status="" detail=""
    if (( lines > max_lines )); then over="lines $lines > $max_lines"; fi
    if (( tokens > max_tokens )); then
        if [[ -n "$over" ]]; then over="$over; "; fi
        over="${over}tokens $tokens > $max_tokens"
    fi
    local eligible=0 bloat_kind="irreducible"
    if [[ -n "$over" ]]; then
        eligible="$(state_archivable_count "$state_file")"
        [[ "$eligible" =~ ^[0-9]+$ ]] || eligible=0
        if (( eligible > 0 )); then bloat_kind="eligible"; fi
    fi
    if [[ "$history" == "unverified" ]]; then
        if [[ -z "$over" ]]; then
            emit 'state-freshness' 'SKIP(staleness unverified)' "within the size guard ($lines lines, $tokens tok); docs/STATE.md has no readable commit history" 'Commit docs/STATE.md or run pk:doctor inside a git repository with history'
            return 0
        fi
        emit 'state-freshness' "STALE(bloat: $bloat_kind)" "docs/STATE.md is over the guard: $over; $eligible archivable block(s) under the checkpoint rollover contract; commit history was unavailable for the staleness half" "$(state_bloat_remediation "$eligible")"
        return 0
    fi
    if (( commits_since >= max_commits )); then
        if [[ -n "$over" ]]; then status="STALE(bloat: $bloat_kind+$commits_since)"; else status="STALE(+$commits_since)"; fi
        detail="docs/STATE.md: $lines lines (guard $max_lines), $tokens tok (guard $max_tokens), $commits_since commits since its last update (guard $max_commits)"
        if [[ -n "$over" ]]; then
            detail="$detail — over: $over; $eligible archivable block(s) under the checkpoint rollover contract"
            emit 'state-freshness' "$status" "$detail" "Refresh docs/STATE.md with pk:checkpoint. $(state_bloat_remediation "$eligible")"
        else
            emit 'state-freshness' "$status" "$detail" 'Refresh docs/STATE.md with pk:checkpoint and archive completed entries to docs/STATE-ARCHIVE.md'
        fi
        return 0
    fi
    if [[ -n "$over" ]]; then
        emit 'state-freshness' "STALE(bloat: $bloat_kind)" "docs/STATE.md is over the guard: $over ($lines lines / $tokens tok; $commits_since commits since its last update; $eligible archivable block(s) under the checkpoint rollover contract)" "$(state_bloat_remediation "$eligible")"
        return 0
    fi
    emit 'state-freshness' 'OK' "within guard: $lines lines / $tokens tok; $commits_since commits since docs/STATE.md last changed" '-'
    return 0
}

state_guard_line="$(grep -m1 -E '^state-guard:' -- "$kit_root/PROMPTKIT.md" 2>/dev/null | tr -d '\r' || true)"
check_state_freshness

# --- Check 5: intake provenance (record-path health only, Issue #641) ------
# Deliberately narrow: it verifies that a completed intake names a resolvable
# project-relative Intake Record. It does not verify human approval, assumption
# transitions, or default scope; those remain manual review obligations in
# protocols/discovery-intake.md.
machine_field() {
    local file="$1" key="$2" line
    line="$(grep -E "^${key}:" -- "$file" 2>/dev/null | tail -n 1 || true)"
    printf '%s' "$line" | tr -d '\r' | sed -E "s/^${key}:[[:space:]]*//; s/[[:space:]]+$//"
}

is_intake_placeholder() {
    local v="$1"
    if is_placeholder "$v"; then return 0; fi
    case "$v" in
        'N/A'|'n/a'|'None'|'none'|'Not applicable'|'not applicable') return 0 ;;
    esac
    return 1
}

check_provenance() {
    local status_raw status rec_raw rel candidate parent_real
    status_raw="$(machine_field "$kit_root/PROMPTKIT.md" 'intake-status')"
    if [[ -z "$status_raw" ]]; then
        emit 'provenance' 'SKIP(no intake-status line)' 'no intake-status declared; resolves to legacy-partial and is never re-interviewed' '-'
        return 0
    fi
    if is_intake_placeholder "$status_raw"; then
        emit 'provenance' 'SKIP(placeholder intake-status)' 'intake-status is an unfilled placeholder; treated as incomplete' 'Replace the placeholder with a confirmed status'
        return 0
    fi
    status="$(printf '%s' "$status_raw" | tr '[:upper:]' '[:lower:]')"
    case "$status" in
        complete) ;;
        unanswered|partial|legacy-partial)
            emit 'provenance' "SKIP(intake-status: $status)" "intake is $status; not a completed intake" '-'
            return 0
            ;;
        *)
            emit 'provenance' "SKIP(unrecognized intake-status: $status)" 'unrecognized intake-status resolves to legacy-partial; nothing to verify' 'Use unanswered, partial, legacy-partial, or complete'
            return 0
            ;;
    esac
    rec_raw="$(machine_field "$kit_root/PROMPTKIT.md" 'intake-record')"
    if [[ -z "$rec_raw" ]]; then
        emit 'provenance' 'SKIP(no intake-record line)' 'intake-status is complete but intake-record is absent; compatibility advisory for pre-#641 profiles' 'Add intake-record: <project-relative path> and point it at the Intake Record'
        return 0
    fi
    if is_intake_placeholder "$rec_raw"; then
        emit 'provenance' 'SKIP(placeholder intake-record)' 'intake-record is an unfilled placeholder' 'Replace it with the project-relative path to the Intake Record'
        return 0
    fi
    rel="${rec_raw//\\//}"
    # Canonical wrapping: strip exactly one backtick pair. Any other backtick
    # usage is left intact and fails resolution, matching the PowerShell twin.
    if [[ "$rel" == '`'*'`' && "${#rel}" -ge 2 ]]; then
        rel="${rel#\`}"
        rel="${rel%\`}"
    fi
    # Absolute, drive-qualified, and traversal forms are rejected before the
    # trailing-separator normalization so `/` stays INCOMPLETE instead of
    # degrading to an empty, "not found" value.
    case "$rel" in
        /*|[A-Za-z]:*|*'..'*)
            emit 'provenance' 'INCOMPLETE' "intake-record is not a project-relative path: $rec_raw" 'Use a project-relative path such as docs/specs/YYYY-MM-DD-intake-<project>.md'
            return 0
            ;;
    esac
    # Trailing separators are not part of a canonical record path; normalize
    # them so `docs/specs/x.md/` and `docs/specs/x.md` classify identically.
    while [[ "$rel" == */ ]]; do
        rel="${rel%/}"
    done
    if [[ -z "$rel" ]]; then
        emit 'provenance' 'MISSING' "intake-record not found at $rel" 'Create the Intake Record or fix the intake-record path'
        return 0
    fi
    candidate="$kit_root/$rel"
    parent_real="$(builtin cd -- "$(dirname -- "$candidate")" 2>/dev/null && pwd -P || true)"
    if [[ -n "$parent_real" && "$parent_real" != "$kit_root" && "$parent_real" != "$kit_root"/* ]]; then
        emit 'provenance' 'INCOMPLETE' "intake-record resolves outside the project root: $rec_raw" 'Use a project-relative path inside the project root'
        return 0
    fi
    if [[ -e "$candidate" || -L "$candidate" ]]; then
        local resolved_real
        if ! resolved_real="$(resolve_physical "$candidate")"; then
            emit 'provenance' 'INCOMPLETE' "intake-record could not be resolved: $rec_raw" 'Use a project-relative path that resolves inside the project root'
            return 0
        fi
        if [[ "$resolved_real" != "$kit_root" && "$resolved_real" != "$kit_root"/* ]]; then
            emit 'provenance' 'INCOMPLETE' "intake-record resolves outside the project root: $rec_raw" 'Use a project-relative path inside the project root'
            return 0
        fi
    fi
    if [[ ! -f "$candidate" ]]; then
        emit 'provenance' 'MISSING' "intake-record not found at $rel" 'Create the Intake Record or fix the intake-record path'
        return 0
    fi
    # Readability is part of record-path health: a record no tool can read is
    # not a usable provenance link. The PowerShell twin mirrors this gate.
    if [[ ! -r "$candidate" ]]; then
        emit 'provenance' 'MISSING' "intake-record is not readable at $rel" 'Make the Intake Record readable or fix the intake-record path'
        return 0
    fi
    emit 'provenance' 'OK' "intake-record resolves to $rel" '-'
    return 0
}

check_provenance

# --- Check 6: invocation adapters (opt-in, Issue #857) ---------------------
# Read-only, and silent-green on a default install: a clone that never opted in
# has no adapters and this check reports the opt-in as absent rather than failing.
# When adapters are present it verifies the four things a hand edit can break --
# symlink containment, the managed marker, the host's own gate, and that only a
# user-only workflow got an adapter. Byte-exact drift is the installer's job
# (`install-invocation-adapters.sh --check`), which re-renders from the manifest;
# this check must not duplicate that rendering or it would drift from it.
INVOCATION_MARKER='<!-- >>> PROMPTKIT_INVOCATION_ADAPTER >>> -->'

invocation_manifest_rel() {
    local candidate
    for candidate in 'scripts/workflow-invocation-classes.txt' '.promptkit/scripts/workflow-invocation-classes.txt'; do
        if [[ -f "$kit_root/$candidate" ]]; then
            printf '%s' "$candidate"
            return 0
        fi
    done
    return 1
}

# Prints the user-only workflow names, one per line, LC_ALL=C sorted. A malformed
# row is ignored here on purpose: scripts/validate-workflow-invocation.mjs is the
# authority that fails closed on a bad manifest, and doctor must not become a
# second, divergent parser.
invocation_user_only_names() {
    awk -F'|' '
        { line = $0; sub(/\r$/, "", line) }
        line ~ /^[[:space:]]*#/ { next }
        line ~ /^[[:space:]]*$/ { next }
        NF != 2 { next }
        {
            name = $1; klass = $2
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", klass)
        }
        klass == "user-only" { print name }
    ' "$1" 2>/dev/null | LC_ALL=C sort
}

invocation_adapter_ok() {
    local rel="$1" host="$2" name="$3" manifest="$4"
    # A symlinked adapter is reported even when the link itself is broken: the
    # -e test below would miss a dangling link, and a dangling link is exactly
    # the shape an escape attempt leaves behind.
    if host_path_has_symlink "$rel"; then
        emit "invocation:$rel" 'DIVERGED' 'adapter path is or contains a symlink' 'Replace the symlink with a regular directory and file inside the project root'
        return 0
    fi
    if ! host_path_resolves_in_root "$kit_root/$rel"; then
        emit "invocation:$rel" 'DIVERGED' 'adapter resolves outside the project root' 'Move the adapter back inside the project root'
        return 0
    fi
    if ! grep -qF -- "$INVOCATION_MARKER" "$kit_root/$rel" 2>/dev/null; then
        emit "invocation:$rel" 'DIVERGED' 'managed marker missing; the file was hand-edited or is not ours' 'Re-run install-invocation-adapters.sh --install, or delete the file if it is yours'
        return 0
    fi
    case "$host" in
        claude|cursor)
            if ! grep -qE '^disable-model-invocation:[[:space:]]*true[[:space:]]*$' -- "$kit_root/$rel" 2>/dev/null; then
                emit "invocation:$rel" 'DIVERGED' 'disable-model-invocation: true is missing from the frontmatter' 'Re-run install-invocation-adapters.sh --install to restore the host gate'
                return 0
            fi
            ;;
        codex)
            local policy="${rel%/SKILL.md}/agents/openai.yaml"
            if [[ ! -f "$kit_root/$policy" ]]; then
                emit "invocation:$rel" 'DIVERGED' 'agents/openai.yaml is missing; the codex gate is not installed' 'Re-run install-invocation-adapters.sh --install to restore the host gate'
                return 0
            fi
            if ! grep -qE '^[[:space:]]*allow_implicit_invocation:[[:space:]]*false[[:space:]]*$' -- "$kit_root/$policy" 2>/dev/null; then
                emit "invocation:$rel" 'DIVERGED' 'allow_implicit_invocation: false is missing from agents/openai.yaml' 'Re-run install-invocation-adapters.sh --install to restore the host gate'
                return 0
            fi
            ;;
    esac
    if [[ -n "$manifest" ]]; then
        if ! invocation_user_only_names "$kit_root/$manifest" | grep -qxF -- "$name"; then
            emit "invocation:$rel" 'DIVERGED' "adapter exists for a workflow that is not user-only: $name" 'Remove the adapter; only user-only workflows may be gated this way'
            return 0
        fi
    fi
    emit "invocation:$rel" 'OK' 'managed adapter present and gated' '-'
    return 0
}

check_invocation_adapters() {
    local host dir abs rel name manifest found=0
    manifest="$(invocation_manifest_rel || true)"
    for host in claude cursor codex; do
        case "$host" in
            claude) dir='.claude/skills' ;;
            cursor) dir='.cursor/skills' ;;
            codex) dir='.agents/skills' ;;
        esac
        # Globbing happens under the project root, so a relative pattern cannot
        # silently match nothing just because doctor was invoked from elsewhere.
        for abs in "$kit_root/$dir"/pk-*/SKILL.md; do
            if [[ ! -e "$abs" && ! -L "$abs" ]]; then
                # A symlinked skills directory still has to be reported, so probe
                # the directory itself before treating the glob as empty.
                if [[ -L "$kit_root/$dir" ]]; then
                    found=$((found + 1))
                    rel="$dir"
                    invocation_adapter_ok "$rel" "$host" '' "$manifest"
                fi
                continue
            fi
            found=$((found + 1))
            rel="${abs#"$kit_root"/}"
            # The directory is pk-<workflow>; the manifest names the workflow.
            name="$(basename -- "$(dirname -- "$abs")")"
            name="${name#pk-}"
            invocation_adapter_ok "$rel" "$host" "$name" "$manifest"
        done
    done
    if [[ "$found" -eq 0 ]]; then
        emit 'invocation' 'SKIP(opt-in absent)' 'no managed invocation adapters installed; host invocation gating is off' '-'
    fi
    return 0
}

check_invocation_adapters

if [[ "$fail" -ne 0 ]]; then
    exit 1
fi
exit 0
