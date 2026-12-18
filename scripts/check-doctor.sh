#!/usr/bin/env bash
# Read-only pk:doctor health detector for a PromptKit OS install (#547).
#
# Usage: scripts/check-doctor.sh [KIT_ROOT] [--fix] [--strict|--release] [--offline] [--manifest PATH] [--json]
#
# Reports host directive blocks, engine version/drift, managed-path ignore
# state, docs state-store drift, docs/STATE.md freshness and size, intake
# record-path health, the opt-in host invocation adapters (#857), and (under
# --release) a release-consistency verdict (#886) consuming the #884 manifest.
# Issue #901: on a courier install (no engine .git), doctor also reads the
# installer-owned .promptkit/engine.json record and reports its exact version
# and tarball_sha256, or clearly reports missing/malformed/mismatched identity.
# tarball_sha256 is recorded install-time archive provenance: a release tarball
# cannot carry its own digest, so an offline doctor run cannot independently
# verify it without an external pin. OK therefore means the record is readable,
# complete, syntactically valid, and internally consistent with
# .promptkit/VERSION (when that file exists) and the host Engine stamp. Only
# ENGINE_ID_EXPECTED_SHA turns the row into an independent archive cross-check
# (mismatch => DIVERGED); the record does not prove the extracted files on disk
# are unchanged, and this wording says so. It is a different signal from
# manifest asset_sha256, which verifies the consumer project's own release
# artifact under --release. Zero network calls: the record is a local file read
# in every mode.
#
# --release --offline (issue #899) runs every local release surface
# (release-local, release-tag, release-assets) without invoking `gh`. The
# github_release surface reports SKIP(network) and the verdict is forced to
# INCOMPLETE (exit 1), so an offline run never certifies a release.
# PK_DOCTOR_OFFLINE=1 applies offline mode when --release is active; it does
# not imply --release. Every `gh api` call is
# bounded by PK_DOCTOR_GH_TIMEOUT seconds (default 30, max 600; GNU timeout
# sends TERM, then KILL after 5s). The shell-watchdog fallback sends the same
# TERM-then-KILL pair to the child process tree. A timeout or
# unparseable response fails the release-github stage closed as UNAVAILABLE.
# Four timed stages print one stderr progress line each (human mode) and are
# reported in --json under release.stages with release.gh status/call count.
# Read-only by default: it never stages, commits, edits, or runs an upgrade.
# The only permitted write is `--fix`, which re-emits a MISSING managed
# directive block into an installed host file (the profile-appropriate template
# with $ENGINE_VERSION/$ENGINE_SHA substituted exactly as init.sh does). `--fix`
# cannot be combined with `--release`. No other write ever happens.
#
# Machine-readable output: exactly one TAB-separated row per check, stable field
# order `<scope>\t<STATUS>\t<detail>\t<remediation>`, or a single JSON object
# when `--json` is passed. STATUS is the base token, optionally qualified in
# parentheses: OK(<n>/<N>) | MATCH | PARTIAL(<n>/<N>) | WARN(near guard) |
# STALE(+n) | MISSING | IGNORED(<rule source>) | DIVERGED(<n>/<N>: <fields>) |
# SKIP(<reason>) | INCOMPLETE | UNAVAILABLE. The docs-drift row always carries
# a stable `coverage=<n>/<N>` token in its detail for release evidence.
#
# Exit codes (contract):
#   0  every row is OK, MATCH, WARN (advisory), PARTIAL (advisory), IGNORED(...),
#      or SKIP(...)
#   1  at least one STALE(...), MISSING, DIVERGED(...), INCOMPLETE, or
#      UNAVAILABLE; also PARTIAL when --strict or --release is passed
#   2  doctor could not run at all (no PROMPTKIT.md at KIT_ROOT, invalid flags,
#      --fix combined with --release, or --fix while no directive template exists)
# IGNORED never contributes to exit 1. PARTIAL is advisory by default: partial
# docs-drift coverage is reported without failing a normal health run. --strict
# and --release make partial coverage fail closed so release evidence cannot
# claim a complete projection. INCOMPLETE and UNAVAILABLE are always fail-closed
# and do not contribute to exit 2. Precedence: 2 only when no check could run.

set -euo pipefail
export LC_ALL=C

script_dir="$(builtin cd -- "$(dirname -- "$0")" && pwd -P)" || exit 2
engine_root="$(builtin cd -- "$script_dir/.." && pwd -P)" || engine_root="$script_dir/.."

kit_root="."
fix=0
strict=0
release=0
json_out=0
manifest_arg=""
offline=0

usage() {
    cat >&2 <<'EOF'
Usage: scripts/check-doctor.sh [KIT_ROOT] [--fix] [--strict|--release] [--offline] [--manifest PATH] [--json]
EOF
}

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        --fix) fix=1; shift ;;
        --strict) strict=1; shift ;;
        --release) strict=1; release=1; shift ;;
        --offline) strict=1; release=1; offline=1; shift ;;
        --json) json_out=1; shift ;;
        --manifest)
            if [[ "$#" -lt 2 ]]; then usage; exit 2; fi
            manifest_arg="$2"
            shift 2
            ;;
        -h|--help) usage; exit 0 ;;
        -*) usage; exit 2 ;;
        *) kit_root="$1"; shift ;;
    esac
done

# PK_DOCTOR_OFFLINE=1 only selects offline mode for an explicit --release run.
if [[ "${PK_DOCTOR_OFFLINE:-0}" == "1" ]]; then
    offline=1
fi

fail=0
CHECK_SCOPES=()
CHECK_STATUSES=()
CHECK_DETAILS=()
CHECK_REMEDIATIONS=()

BRANCH_FRESHNESS_STATUS=""
COURIER_INSTALL=0

REL_POPULATED=0
REL_VERDICT=""
REL_MANIFEST_PATH=""
REL_S_MANIFEST_STATUS=""
REL_S_MANIFEST_EXPECTED=""
REL_S_MANIFEST_ACTUAL=""
REL_S_MANIFEST_DETAIL=""
REL_S_PKG_STATUS=""
REL_S_PKG_EXPECTED=""
REL_S_PKG_ACTUAL=""
REL_S_PKG_DETAIL=""
REL_S_TAG_STATUS=""
REL_S_TAG_EXPECTED=""
REL_S_TAG_ACTUAL=""
REL_S_TAG_DETAIL=""
REL_S_GH_STATUS=""
REL_S_GH_EXPECTED=""
REL_S_GH_ACTUAL=""
REL_S_GH_DETAIL=""
REL_S_ASSET_STATUS=""
REL_S_ASSET_EXPECTED=""
REL_S_ASSET_ACTUAL=""
REL_S_ASSET_DETAIL=""
# Issue #898: waived gates are reported as a distinct WAIVED signal and are
# never counted as passed gates.
REL_WAIVERS_STATUS="NONE"
REL_WAIVERS_COUNT=0
REL_WAIVERS_GATES=""
REL_WAIVERS_DEFER=""
REL_WAIVERS_DETAIL="no waived gates"

# Issue #899: per-stage timing and gh-call observability. Stages run in order:
# release-local -> release-tag -> release-github -> release-assets.
REL_STAGE_LOCAL_MS=0; REL_STAGE_LOCAL_STATUS="skipped"
REL_STAGE_TAG_MS=0; REL_STAGE_TAG_STATUS="skipped"
REL_STAGE_GH_MS=0; REL_STAGE_GH_STATUS="skipped"
REL_STAGE_ASSET_MS=0; REL_STAGE_ASSET_STATUS="skipped"
REL_STAGE_T0=0
REL_GH_CALLS=0
REL_GH_TIMEOUT_SEC=30
REL_OFFLINE=0
if [[ "$offline" -eq 1 || "${PK_DOCTOR_OFFLINE:-0}" == "1" ]]; then REL_OFFLINE=1; fi
GH_CACHE_COUNT=0
GH_CACHE_ENDPOINTS=()
GH_CACHE_OUT=()
GH_CACHE_ERR=()
GH_CACHE_RC=()

san() { printf '%s' "$1" | tr '\r\n\t' '   '; }

json_escape() {
    printf '%s' "$1" | LC_ALL=C tr '\001-\037\177' '                                ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

emit_json_surface() {
    local name="$1" st="$2" exp="$3" act="$4" det="$5" comma="$6"
    printf '      "%s": {"status": "%s", "expected": "%s", "actual": "%s", "detail": "%s"}%s\n' \
        "$name" "$(json_escape "$st")" "$(json_escape "$exp")" "$(json_escape "$act")" "$(json_escape "$det")" "$comma"
}

now_ms() {
    local ms=""
    ms="$(date +%s%3N 2>/dev/null || true)"
    if [[ "$ms" =~ ^[0-9]+$ ]]; then
        printf '%s' "$ms"
    else
        printf '%s' "$((SECONDS * 1000))"
    fi
}

rel_stage_set() {
    local name="$1" ms="$2" status="$3"
    case "$name" in
        release-local) REL_STAGE_LOCAL_MS="$ms"; REL_STAGE_LOCAL_STATUS="$status" ;;
        release-tag) REL_STAGE_TAG_MS="$ms"; REL_STAGE_TAG_STATUS="$status" ;;
        release-github) REL_STAGE_GH_MS="$ms"; REL_STAGE_GH_STATUS="$status" ;;
        release-assets) REL_STAGE_ASSET_MS="$ms"; REL_STAGE_ASSET_STATUS="$status" ;;
    esac
    # In --json mode the structured release.stages array is the progress
    # surface; keep stdout a single JSON object and stderr quiet.
    if [[ "$json_out" -eq 0 ]]; then
        printf 'stage %s: %s (%sms)\n' "$name" "$status" "$ms" >&2
    fi
}

rel_stage_start() { REL_STAGE_T0="$(now_ms)"; }

rel_stage_finish() {
    local name="$1" status="$2" elapsed
    elapsed=$(( $(now_ms) - REL_STAGE_T0 ))
    if [[ "$elapsed" -lt 0 ]]; then elapsed=0; fi
    rel_stage_set "$name" "$elapsed" "$status"
}

rel_stage_skip() { rel_stage_set "$1" 0 skipped; }

rel_status_for_surface() {
    case "$1" in
        MATCH) printf 'match' ;;
        STALE) printf 'stale' ;;
        UNAVAILABLE) printf 'unavailable' ;;
        SKIP*) printf 'skipped' ;;
        *) printf 'incomplete' ;;
    esac
}

# An offline early return never contacted GitHub. Report that surface as
# SKIP(network) so gh.status and the release-github stage agree.
rel_gh_offline_skip() {
    if [[ "$REL_OFFLINE" -eq 1 ]]; then
        REL_S_GH_STATUS="SKIP(network)"
        REL_S_GH_DETAIL="offline mode (--offline or PK_DOCTOR_OFFLINE=1); $1; GitHub release and tag not contacted"
    fi
}

emit_json_report() {
    local rc="$1" mode="default" ok_bool="false" courier_bool="false" i n comma
    if [[ "$release" -eq 1 ]]; then
        mode="release"
    elif [[ "$strict" -eq 1 ]]; then
        mode="strict"
    fi
    if [[ "$rc" -eq 0 ]]; then ok_bool="true"; fi
    if [[ "$COURIER_INSTALL" -eq 1 ]]; then courier_bool="true"; fi
    printf '{\n'
    printf '  "schema_version": "1",\n'
    printf '  "mode": "%s",\n' "$mode"
    printf '  "exit_code": %s,\n' "$rc"
    printf '  "ok": %s,\n' "$ok_bool"
    printf '  "checks": [\n'
    n="${#CHECK_SCOPES[@]}"
    if [[ "$n" -gt 0 ]]; then
        for (( i = 0; i < n; i++ )); do
            if (( i + 1 < n )); then comma=","; else comma=""; fi
            printf '    {"scope": "%s", "status": "%s", "detail": "%s", "remediation": "%s"}%s\n' \
                "$(json_escape "${CHECK_SCOPES[$i]}")" \
                "$(json_escape "${CHECK_STATUSES[$i]}")" \
                "$(json_escape "${CHECK_DETAILS[$i]}")" \
                "$(json_escape "${CHECK_REMEDIATIONS[$i]}")" \
                "$comma"
        done
    fi
    printf '  ],\n'
    if [[ "$release" -eq 1 && "$REL_POPULATED" -eq 1 ]]; then
        printf '  "release": {\n'
        printf '    "verdict": "%s",\n' "$(json_escape "$REL_VERDICT")"
        printf '    "manifest_path": "%s",\n' "$(json_escape "$REL_MANIFEST_PATH")"
        printf '    "surfaces": {\n'
        emit_json_surface 'manifest' "$REL_S_MANIFEST_STATUS" "$REL_S_MANIFEST_EXPECTED" "$REL_S_MANIFEST_ACTUAL" "$REL_S_MANIFEST_DETAIL" ','
        emit_json_surface 'package_version' "$REL_S_PKG_STATUS" "$REL_S_PKG_EXPECTED" "$REL_S_PKG_ACTUAL" "$REL_S_PKG_DETAIL" ','
        emit_json_surface 'git_tag' "$REL_S_TAG_STATUS" "$REL_S_TAG_EXPECTED" "$REL_S_TAG_ACTUAL" "$REL_S_TAG_DETAIL" ','
        emit_json_surface 'github_release' "$REL_S_GH_STATUS" "$REL_S_GH_EXPECTED" "$REL_S_GH_ACTUAL" "$REL_S_GH_DETAIL" ','
        if (( REL_WAIVERS_COUNT > 0 )); then
            emit_json_surface 'asset_hash' "$REL_S_ASSET_STATUS" "$REL_S_ASSET_EXPECTED" "$REL_S_ASSET_ACTUAL" "$REL_S_ASSET_DETAIL" ','
            emit_json_surface 'waivers' "$REL_WAIVERS_STATUS" "$REL_WAIVERS_GATES" "$REL_WAIVERS_DEFER" "$REL_WAIVERS_DETAIL" ''
        else
            emit_json_surface 'asset_hash' "$REL_S_ASSET_STATUS" "$REL_S_ASSET_EXPECTED" "$REL_S_ASSET_ACTUAL" "$REL_S_ASSET_DETAIL" ''
        fi
        printf '    },\n'
        printf '    "stages": [\n'
        printf '      {"name": "release-local", "elapsed_ms": %s, "status": "%s"},\n' "$REL_STAGE_LOCAL_MS" "$(json_escape "$REL_STAGE_LOCAL_STATUS")"
        printf '      {"name": "release-tag", "elapsed_ms": %s, "status": "%s"},\n' "$REL_STAGE_TAG_MS" "$(json_escape "$REL_STAGE_TAG_STATUS")"
        printf '      {"name": "release-github", "elapsed_ms": %s, "status": "%s"},\n' "$REL_STAGE_GH_MS" "$(json_escape "$REL_STAGE_GH_STATUS")"
        printf '      {"name": "release-assets", "elapsed_ms": %s, "status": "%s"}\n' "$REL_STAGE_ASSET_MS" "$(json_escape "$REL_STAGE_ASSET_STATUS")"
        printf '    ],\n'
        printf '    "gh": {"status": "%s", "calls": %s, "timeout_seconds": %s},\n' \
            "$(json_escape "$REL_S_GH_STATUS")" "$REL_GH_CALLS" "$REL_GH_TIMEOUT_SEC"
        if [[ "$REL_OFFLINE" -eq 1 ]]; then
            printf '    "offline": true,\n'
        else
            printf '    "offline": false,\n'
        fi
        printf '    "edge_cases": {\n'
        printf '      "branch_freshness": "%s",\n' "$(json_escape "$BRANCH_FRESHNESS_STATUS")"
        printf '      "courier_install": %s\n' "$courier_bool"
        printf '    }\n'
        printf '  }\n'
    else
        printf '  "release": null\n'
    fi
    printf '}\n'
}

finish_run() {
    local rc="$1"
    if [[ "$json_out" -eq 1 ]]; then
        emit_json_report "$rc"
    fi
    exit "$rc"
}

# Rows are emitted as they are computed (or buffered when --json is active).
# `fail` tracks only statuses that make the overall verdict unhealthy;
# OK, MATCH, WARN, IGNORED, and SKIP never set it. WARN is advisory by design
# (exit 0 unless another row fails) and passes through --json verbatim.
emit() {
    local scope="$1" status="$2" detail="$3" remediation="$4"
    local s_status s_detail s_remediation
    s_status="$(san "$status")"
    s_detail="$(san "$detail")"
    s_remediation="$(san "$remediation")"
    if [[ "$scope" == "branch-freshness" ]]; then
        BRANCH_FRESHNESS_STATUS="$s_status"
    fi
    if [[ "$json_out" -eq 1 ]]; then
        CHECK_SCOPES+=("$scope")
        CHECK_STATUSES+=("$s_status")
        CHECK_DETAILS+=("$s_detail")
        CHECK_REMEDIATIONS+=("$s_remediation")
    else
        printf '%s\t%s\t%s\t%s\n' "$scope" "$s_status" "$s_detail" "$s_remediation"
    fi
    local base="${status%%(*}"
    case "$base" in
        STALE|MISSING|DIVERGED|INCOMPLETE|UNAVAILABLE) fail=1 ;;
        PARTIAL) if [[ "$strict" -eq 1 ]]; then fail=1; fi ;;
        WARN) : ;; # advisory: never sets fail, even under --strict/--release
    esac
}

if [[ "$fix" -eq 1 && "$release" -eq 1 ]]; then
    emit 'prereq' 'INCOMPLETE' '--fix cannot be combined with --release' 'Run pk:doctor --release read-only without --fix'
    finish_run 2
fi

if [[ ! -d "$kit_root" ]]; then
    emit 'prereq' 'INCOMPLETE' 'no PROMPTKIT.md at KIT_ROOT' 'Run pk:doctor from the project root that contains PROMPTKIT.md'
    finish_run 2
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
    finish_run 2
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
        finish_run 2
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

# On-disk engine identity for the per-host stamp audit. Only query git when
# engine_dir itself carries .git; otherwise a nested courier install inside a
# consumer git repo would walk up to the consumer's HEAD and falsely diverge.
disk_sha=""
disk_ver=""
if [[ -e "$engine_dir/.git" ]] && command -v git >/dev/null 2>&1; then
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

# --- Release-mode helpers (strictly gated inside --release, Issue #886) ---
# Default pk:doctor (without --release) never invokes jq, python3, node, gh,
# or sha256 tools and stays 100% zero-dependency Bash 3.2-safe.
JSON_PARSER=""

detect_json_parser() {
    local pref="${PK_DOCTOR_JSON_PARSER:-auto}" candidate
    JSON_PARSER=""
    if [[ "$pref" == "none" ]]; then
        return 1
    fi
    if [[ "$pref" != "auto" ]]; then
        if command -v "$pref" >/dev/null 2>&1; then
            JSON_PARSER="$pref"
            return 0
        fi
        return 1
    fi
    for candidate in jq python3 node; do
        if command -v "$candidate" >/dev/null 2>&1; then
            JSON_PARSER="$candidate"
            return 0
        fi
    done
    return 1
}

json_get_str() {
    local file="$1" key="$2"
    case "$JSON_PARSER" in
        jq)
            jq -r --arg k "$key" 'if (type == "object" and has($k) and .[$k] != null) then (.[$k] | tostring) else "" end' "$file" 2>/dev/null || true
            ;;
        python3)
            python3 -c 'import json,sys
try:
    with open(sys.argv[1],"r",encoding="utf-8") as f:
        d=json.load(f)
    if isinstance(d,dict):
        v=d.get(sys.argv[2],"")
        print("" if v is None else str(v))
except Exception:
    pass' "$file" "$key" 2>/dev/null || true
            ;;
        node)
            node -e 'const fs=require("fs");
try {
  const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));
  if (d && typeof d === "object" && !Array.isArray(d)) {
    const v=d[process.argv[2]];
    process.stdout.write(v===undefined||v===null?"":String(v));
  }
} catch (_) {}' "$file" "$key" 2>/dev/null || true
            ;;
        *)
            printf ''
            ;;
    esac
}

# Issue #898: prints one TAB-separated line per waiver: gate, defer_to,
# reason, evidence_ref. Reading the waivers array stays inside --release mode.
json_get_waivers() {
    local file="$1"
    case "$JSON_PARSER" in
        jq)
            jq -r '(.waivers // []) | if type == "array" then .[] | select(type == "object" and ((.status // "") == "waived")) | [(.gate // ""), (.defer_to // ""), (.reason // ""), (.evidence_ref // "")] | @tsv else empty end' "$file" 2>/dev/null || true
            ;;
        python3)
            python3 -c 'import json,sys
try:
    with open(sys.argv[1],"r",encoding="utf-8") as f:
        d=json.load(f)
except Exception:
    sys.exit(0)
w=d.get("waivers") if isinstance(d,dict) else None
if not isinstance(w,list):
    sys.exit(0)
for item in w:
    if not isinstance(item,dict):
        continue
    if item.get("status") != "waived":
        continue
    print("\t".join(str(item.get(k,"") or "").replace("\t"," ").replace("\n"," ") for k in ("gate","defer_to","reason","evidence_ref")))' "$file" 2>/dev/null || true
            ;;
        node)
            node -e 'const fs=require("fs");
try {
  const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));
  const w=d && typeof d==="object" && Array.isArray(d.waivers) ? d.waivers : [];
  for (const item of w) {
    if (!item || typeof item !== "object" || item.status !== "waived") continue;
    const c=k => String(item[k]===undefined||item[k]===null?"":item[k]).replace(/[\t\r\n]/g," ");
    console.log([c("gate"),c("defer_to"),c("reason"),c("evidence_ref")].join("\t"));
  }
} catch (_) {}' "$file" 2>/dev/null || true
            ;;
        *)
            printf ''
            ;;
    esac
}

# Prints 6 lines from a GitHub release JSON payload on stdin:
# 1: parse_status (OK|INVALID_JSON), 2: tag_name, 3: target_commitish,
# 4: asset digest, 5: asset size, 6: asset_found (1|0)
json_parse_gh_release() {
    local asset_name="$1"
    case "$JSON_PARSER" in
        jq)
            jq -r --arg name "$asset_name" '
                def clean(v): if v == null then "" else (v | tostring) end;
                if type != "object" then
                    "INVALID_JSON", "", "", "", "", "0"
                else
                    (.assets // []) as $assets |
                    (if $name != "" then ($assets | map(select(.name == $name)) | .[0]) else ($assets | .[0]) end) as $a |
                    "OK",
                    clean(.tag_name),
                    clean(.target_commitish),
                    (if $a != null then clean($a.digest) else "" end),
                    (if $a != null then clean($a.size) else "" end),
                    (if $a != null then "1" else "0" end)
                end
            ' 2>/dev/null || printf 'INVALID_JSON\n\n\n\n\n0\n'
            ;;
        python3)
            python3 -c 'import json,sys
name=sys.argv[1]
try:
    d=json.load(sys.stdin)
except Exception:
    print("INVALID_JSON")
    sys.exit(0)
if not isinstance(d,dict):
    print("INVALID_JSON")
    sys.exit(0)
assets=d.get("assets") or []
if not isinstance(assets,list):
    assets=[]
found=None
if name:
    for a in assets:
        if isinstance(a,dict) and a.get("name")==name:
            found=a
            break
elif assets and isinstance(assets[0],dict):
    found=assets[0]
def clean(v): return "" if v is None else str(v)
print("OK")
print(clean(d.get("tag_name")))
print(clean(d.get("target_commitish")))
print(clean(found.get("digest")) if found else "")
print(clean(found.get("size")) if found else "")
print("1" if found else "0")' "$asset_name" 2>/dev/null || printf 'INVALID_JSON\n\n\n\n\n0\n'
            ;;
        node)
            node -e 'const fs=require("fs");
const name=process.argv[1];
try {
  const raw=fs.readFileSync(0,"utf8");
  const d=JSON.parse(raw);
  if (!d || typeof d !== "object" || Array.isArray(d)) {
    console.log("INVALID_JSON");
    process.exit(0);
  }
  const assets=Array.isArray(d.assets)?d.assets:[];
  let found=null;
  if (name) {
    found=assets.find(a => a && typeof a === "object" && a.name === name) || null;
  } else if (assets.length > 0 && assets[0] && typeof assets[0] === "object") {
    found=assets[0];
  }
  const clean=v => (v===undefined||v===null)?"":String(v);
  console.log("OK");
  console.log(clean(d.tag_name));
  console.log(clean(d.target_commitish));
  console.log(found ? clean(found.digest) : "");
  console.log(found ? clean(found.size) : "");
  console.log(found ? "1" : "0");
} catch (_) {
  console.log("INVALID_JSON");
}' "$asset_name" 2>/dev/null || printf 'INVALID_JSON\n\n\n\n\n0\n'
            ;;
        *)
            printf 'INVALID_JSON\n\n\n\n\n0\n'
            ;;
    esac
}

# Prints 3 lines from a GitHub git/ref/tags/<tag> or git/tags/<sha> payload on stdin:
# 1: parse_status (OK|MISSING|INVALID_JSON), 2: object.type, 3: object.sha
json_parse_git_object() {
    case "$JSON_PARSER" in
        jq)
            jq -r '
                if type == "object" and (.object | type) == "object"
                    and (.object.type | type) == "string" and (.object.sha | type) == "string"
                    and (.object.type | length) > 0 and (.object.sha | length) > 0 then
                    "OK", .object.type, .object.sha
                else
                    "MISSING", "", ""
                end
            ' 2>/dev/null || printf 'INVALID_JSON\n\n\n'
            ;;
        python3)
            python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
except Exception:
    print("INVALID_JSON")
    sys.exit(0)
obj=d.get("object") if isinstance(d,dict) else None
t=obj.get("type") if isinstance(obj,dict) else None
s=obj.get("sha") if isinstance(obj,dict) else None
if isinstance(t,str) and isinstance(s,str) and t.strip() and s.strip():
    print("OK")
    print(t.strip())
    print(s.strip())
else:
    print("MISSING")' 2>/dev/null || printf 'INVALID_JSON\n\n\n'
            ;;
        node)
            node -e 'const fs=require("fs");
try {
  const d=JSON.parse(fs.readFileSync(0,"utf8"));
  const obj=d && typeof d === "object" && !Array.isArray(d) ? d.object : null;
  const t=obj && typeof obj === "object" && typeof obj.type === "string" ? obj.type.trim() : "";
  const s=obj && typeof obj === "object" && typeof obj.sha === "string" ? obj.sha.trim() : "";
  if (t && s) {
    console.log("OK");
    console.log(t);
    console.log(s);
  } else {
    console.log("MISSING");
  }
} catch (_) {
  console.log("INVALID_JSON");
}' 2>/dev/null || printf 'INVALID_JSON\n\n\n'
            ;;
        *)
            printf 'INVALID_JSON\n\n\n'
            ;;
    esac
}

file_sha256() {
    local target="$1" out=""
    if command -v sha256sum >/dev/null 2>&1; then
        out="$(sha256sum -- "$target" 2>/dev/null | awk '{print $1}' || true)"
    elif command -v shasum >/dev/null 2>&1; then
        out="$(shasum -a 256 -- "$target" 2>/dev/null | awk '{print $1}' || true)"
    elif command -v openssl >/dev/null 2>&1; then
        out="$(openssl dgst -sha256 -- "$target" 2>/dev/null | awk '{print $NF}' || true)"
    fi
    printf '%s' "$out" | tr '[:upper:]' '[:lower:]'
}

is_safe_rel_path() {
    local p="$1"
    [[ -n "$p" ]] || return 1
    case "$p" in
        /*|[A-Za-z]:*|*\\*|*..*|*'|'*) return 1 ;;
    esac
    return 0
}

# Discover the single docs/releases/*.json manifest (or honor --manifest) for
# courier asset-hash verification before Check 7 runs.
discover_manifest_rel() {
    if [[ -n "$manifest_arg" ]]; then
        if is_safe_rel_path "$manifest_arg" && [[ "$manifest_arg" == *.json && -f "$kit_root/$manifest_arg" && ! -L "$kit_root/$manifest_arg" ]]; then
            printf '%s' "${manifest_arg#./}"
        fi
        return 0
    fi
    local f count=0 found=""
    for f in "$kit_root"/docs/releases/*.json; do
        [[ -f "$f" && ! -L "$f" ]] || continue
        count=$((count + 1))
        found="${f#"$kit_root"/}"
    done
    if [[ "$count" -eq 1 ]]; then
        printf '%s' "$found"
    fi
    return 0
}

resolve_project_remote_default() {
    local sym c
    sym="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null || true)"
    if [[ -n "$sym" ]] && git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --verify --quiet "$sym^{commit}" >/dev/null 2>&1; then
        printf '%s' "$sym"
        return 0
    fi
    for c in refs/remotes/origin/main refs/remotes/origin/master refs/remotes/upstream/main refs/remotes/upstream/master; do
        if git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --verify --quiet "$c^{commit}" >/dev/null 2>&1; then
            printf '%s' "$c"
            return 0
        fi
    done
    return 0
}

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

# --- Courier engine identity record (issue #901, Option A: archive
# provenance only) ---------------------------------------------------------
# .promptkit/engine.json is written atomically by package/bin/promptkit-os.js
# at install and --update time. It carries version, channel, release_tag,
# tarball_sha256 (the verified digest of the downloaded release tarball), and
# installed_at. Doctor checks schema/completeness, the 64-hex digest shape,
# and consistency with the host Engine stamp, .promptkit/VERSION when present,
# and the ENGINE_ID_EXPECTED_SHA pin when set; only the pin is an independent
# archive cross-check, because a tarball cannot carry its own digest. It NEVER
# claims tarball_sha256 proves the extracted .promptkit/ files on disk are
# unmodified: installed-tree drift stays unmeasured and every verdict wording
# says so. Manifest asset_sha256 (consumer project release
# artifact) is a separate signal, consumed only under --release.
# JSON syntax gate for engine.json. Targeted field extraction is not JSON
# validation: a record that carries all five fields but has a missing closing
# brace or trailing garbage must fail closed exactly like the PowerShell twin's
# strict System.Text.Json parse. Framing and string-aware delimiter matching are
# checked with awk so the normal-mode zero-dependency contract holds; when jq,
# python3, or node is present the whole document must also parse as one JSON
# object. The gate keeps an opener/closer stack, not a bare depth counter, so
# mismatched delimiters such as [..} or {..] fail even with no parser installed.
engine_identity_syntax_ok() {
    local raw="$1" saved_parser="${JSON_PARSER:-}" ok=1
    printf '%s' "$raw" | awk '
        { buf = buf $0 "\n" }
        END {
            if (buf !~ /^[ \t\r\n]*\{/) { exit 1 }
            if (buf !~ /\}[ \t\r\n]*$/) { exit 1 }
            depth = 0; instr = 0; esc = 0; endpos = 0; pend_comma = 0
            n = length(buf)
            for (i = 1; i <= n; i++) {
                c = substr(buf, i, 1)
                if (instr) {
                    if (esc) { esc = 0 }
                    else if (c == "\\") { esc = 1 }
                    else if (c == "\"") { instr = 0 }
                    continue
                }
                # A comma may not precede a closing brace or bracket, so a
                # trailing comma fails here even with no JSON parser installed.
                if (pend_comma) {
                    if (c == " " || c == "\t" || c == "\r" || c == "\n") { continue }
                    if (c == "}" || c == "]") { exit 1 }
                    pend_comma = 0
                }
                if (c == "\"") { instr = 1; continue }
                # Delimiter stack: each opener records the closer it needs, so
                # [..} or {..] is rejected instead of merely keeping the depth
                # balanced. This is the parserless JSON contract.
                if (c == "{" || c == "[") {
                    depth++
                    stack[depth] = (c == "{") ? "}" : "]"
                    continue
                }
                if (c == "}" || c == "]") {
                    if (depth == 0 || stack[depth] != c) { exit 1 }
                    depth--
                    if (depth == 0 && endpos == 0) { endpos = i }
                    continue
                }
                if (c == ",") { pend_comma = 1 }
            }
            if (instr || depth != 0 || endpos == 0) { exit 1 }
            if (substr(buf, endpos + 1) !~ /^[ \t\r\n]*$/) { exit 1 }
            exit 0
        }
    ' 2>/dev/null || ok=0
    if [[ "$ok" -eq 1 ]] && detect_json_parser 2>/dev/null; then
        case "$JSON_PARSER" in
            jq)
                printf '%s' "$raw" | jq -e 'type == "object"' >/dev/null 2>&1 || ok=0
                ;;
            python3)
                printf '%s' "$raw" | python3 -c 'import json, sys
try:
    doc = json.load(sys.stdin)
except Exception:
    sys.exit(1)
sys.exit(0 if isinstance(doc, dict) else 1)' >/dev/null 2>&1 || ok=0
                ;;
            node)
                printf '%s' "$raw" | node -e 'try { const d = JSON.parse(require("fs").readFileSync(0, "utf8")); process.exit(d && typeof d === "object" && !Array.isArray(d) ? 0 : 1); } catch (e) { process.exit(1); }' >/dev/null 2>&1 || ok=0
                ;;
        esac
    fi
    # Restore the caller's parser selection: this gate must not change what a
    # later release-mode check sees.
    JSON_PARSER="$saved_parser"
    [[ "$ok" -eq 1 ]]
}

read_engine_identity() {
    # Sets ENGINE_ID_* globals and emits the `engine-identity` row. Pure local
    # file read: no network, no writes, no JSON parser dependency in normal
    # mode (targeted extraction plus an awk framing/balance gate; a parser is
    # used only as an optional cross-check, never as a hard requirement).
    ENGINE_ID_STATUS=""
    ENGINE_ID_VERSION=""
    ENGINE_ID_TAG=""
    ENGINE_ID_SHA=""
    local rec="$engine_dir/engine.json"
    if [[ ! -e "$rec" ]]; then
        ENGINE_ID_STATUS="missing"
        return 0
    fi
    if [[ -L "$rec" || ! -f "$rec" || ! -r "$rec" ]]; then
        ENGINE_ID_STATUS="incomplete"
        return 0
    fi
    local raw ver chan tag sha at
    raw="$(cat -- "$rec" 2>/dev/null || true)"
    if [[ -z "$raw" ]]; then
        ENGINE_ID_STATUS="malformed"
        return 0
    fi
    ver="$(printf '%s' "$raw" | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    chan="$(printf '%s' "$raw" | sed -n 's/.*"channel"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    tag="$(printf '%s' "$raw" | sed -n 's/.*"release_tag"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    sha="$(printf '%s' "$raw" | sed -n 's/.*"tarball_sha256"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    at="$(printf '%s' "$raw" | sed -n 's/.*"installed_at"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    ENGINE_ID_VERSION="$ver"
    ENGINE_ID_TAG="$tag"
    ENGINE_ID_SHA="$sha"
    # Syntax gate before the field checks: all five fields can be extractable
    # from syntactically broken JSON, which must still be INCOMPLETE.
    if ! engine_identity_syntax_ok "$raw"; then
        ENGINE_ID_STATUS="malformed"
        return 0
    fi
    if [[ -z "$ver" || -z "$chan" || -z "$tag" || -z "$sha" || -z "$at" ]] ||
       [[ ! "$sha" =~ ^[0-9a-f]{64}$ ]] ||
       [[ "$chan" != "courier" ]] ||
       [[ "$tag" != "v${ver}" ]]; then
        ENGINE_ID_STATUS="malformed"
        return 0
    fi
    # External pin: the only independent archive cross-check. A release tarball
    # cannot carry its own SHA-256, so the recorded digest is trusted as
    # install-time provenance unless a caller supplies the expected digest. A
    # mismatch is DIVERGED, never OK.
    if [[ -n "${ENGINE_ID_EXPECTED_SHA:-}" && "$sha" != "$ENGINE_ID_EXPECTED_SHA" ]]; then
        ENGINE_ID_STATUS="mismatched"
        return 0
    fi
    if [[ -n "$stamp_ver" && "$stamp_ver" == v* && "$stamp_ver" != "$tag" ]]; then
        ENGINE_ID_STATUS="mismatched"
        return 0
    fi
    # Extended cross-check when the extracted tree ships .promptkit/VERSION
    # (first token is the version, optionally prefixed with v; a short sha may
    # follow). The record must agree with the tree it describes, which catches
    # a stale or hand-edited record. It is still not an archive check: both
    # files are local and neither measures extracted-file drift.
    local vfile="$engine_dir/VERSION" vtok=""
    if [[ -f "$vfile" && ! -L "$vfile" && -r "$vfile" ]]; then
        vtok="$(awk 'NF { sub(/\r$/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, ""); print; exit }' "$vfile" 2>/dev/null || true)"
        vtok="${vtok%%[[:space:]]*}"
        vtok="${vtok#v}"
        if [[ -n "$vtok" && "$vtok" != "$ENGINE_ID_VERSION" ]]; then
            ENGINE_ID_STATUS="mismatched"
            return 0
        fi
    fi
    ENGINE_ID_STATUS="ok"
    return 0
}

check_engine_identity() {
    # Only courier installs carry engine.json. Git installs keep the version
    # row's git drift verdict; no extra row is emitted for them.
    if [[ "$COURIER_INSTALL" -ne 1 ]]; then
        return 0
    fi
    read_engine_identity
    case "$ENGINE_ID_STATUS" in
        ok)
            emit 'engine-identity' 'OK' "courier archive provenance: version $ENGINE_ID_VERSION, release_tag $ENGINE_ID_TAG, tarball_sha256 $ENGINE_ID_SHA (recorded install-time digest of the verified release tarball; a tarball cannot carry its own hash, so OK is not an independent archive check unless ENGINE_ID_EXPECTED_SHA pins it; extracted-file drift inside .promptkit is unmeasured)" '-'
            ;;
        missing)
            emit 'engine-identity' 'MISSING' 'courier install (.promptkit/engine.json absent): archive provenance unmeasured; tarball identity unknown' 'Reinstall or update with the courier (npx promptkit-os@latest --update) to write .promptkit/engine.json'
            ;;
        malformed)
            emit 'engine-identity' 'INCOMPLETE' "courier identity record malformed (version '${ENGINE_ID_VERSION:-<missing>}', tarball_sha256 '${ENGINE_ID_SHA:-<missing>}'): archive provenance unverified" 'Reinstall or update with the courier to rewrite .promptkit/engine.json'
            ;;
        mismatched)
            emit 'engine-identity' 'DIVERGED' "courier identity mismatch: engine.json version ${ENGINE_ID_VERSION:-<missing>} release_tag ${ENGINE_ID_TAG:-<missing>} tarball_sha256 ${ENGINE_ID_SHA:-<missing>} disagrees with the installed stamp, .promptkit/VERSION, or ENGINE_ID_EXPECTED_SHA; archive provenance unverified" 'Reinstall or update with the courier to rewrite .promptkit/engine.json'
            ;;
        *)
            emit 'engine-identity' 'INCOMPLETE' 'courier identity record unreadable: archive provenance unverified' 'Reinstall or update with the courier to rewrite .promptkit/engine.json'
            ;;
    esac
}

check_version() {
    if [[ ! -e "$engine_dir/.git" ]]; then
        COURIER_INSTALL=1
    fi
    if [[ "$COURIER_INSTALL" -eq 1 ]]; then
        if [[ "$release" -eq 1 ]]; then
            local mrel mpath apath asha lsha asset_ok=0 asset_note="no local release asset hash verified"
            mrel="$(discover_manifest_rel)"
            if [[ -n "$mrel" ]] && detect_json_parser; then
                mpath="$kit_root/$mrel"
                apath="$(json_get_str "$mpath" 'asset_path')"
                asha="$(json_get_str "$mpath" 'asset_sha256' | tr '[:upper:]' '[:lower:]')"
                if [[ -n "$apath" && "$asha" =~ ^[0-9a-f]{64}$ ]] && is_safe_rel_path "$apath" &&
                    [[ -f "$kit_root/$apath" && ! -L "$kit_root/$apath" ]] &&
                    host_path_resolves_in_root "$kit_root/$apath"; then
                    lsha="$(file_sha256 "$kit_root/$apath")"
                    if [[ "$lsha" == "$asha" ]]; then
                        asset_ok=1
                        asset_note="local release asset $apath matches manifest asset_sha256 (${asha:0:12}...)"
                    fi
                fi
            fi
            if [[ -z "$stamp_ver" || -z "$stamp_sha" ]]; then
                emit 'version' 'PARTIAL(not-a-git-install)' "courier install (no .git in engine dir): no Engine: <ver> (<sha>) stamp in any installed host directive; git version drift unmeasured ($asset_note)" 'Re-run the installer to stamp the engine identity or use a git-backed install'
                return 0
            fi
            if [[ "$asset_ok" -eq 1 ]]; then
                # #901 wording clarity: manifest-hash-verified checks the
                # CONSUMER PROJECT's release artifact (asset_sha256 in the
                # project's release manifest). It is not engine provenance;
                # the engine identity is the engine-identity row above.
                emit 'version' 'SKIP(not-a-git-install: manifest-hash-verified)' "courier install (no .git in engine dir): git version drift unmeasured; consumer release asset verified ($asset_note); engine archive provenance is reported separately in the engine-identity row" 'Install via git submodule/clone to measure git engine drift; consumer manifest asset hash verified (not engine provenance)'
                return 0
            fi
            emit 'version' 'PARTIAL(not-a-git-install)' 'courier install (no .git in engine dir): git version drift unmeasured and no local release asset hash verified in --release mode' 'Use a git-backed install or provide the published release asset matching manifest asset_sha256'
            return 0
        fi
        if [[ -z "$stamp_ver" || -z "$stamp_sha" ]]; then
            emit 'version' 'SKIP(no engine stamp)' 'no Engine: <ver> (<sha>) stamp in any installed host directive' 'Re-run the installer to stamp the engine identity'
            return 0
        fi
        emit 'version' 'SKIP(not-a-git-install)' 'no .git in engine dir (courier install)' 'Version comes from the release tarball; no git drift to measure'
        return 0
    fi
    if [[ -z "$stamp_ver" || -z "$stamp_sha" ]]; then
        emit 'version' 'SKIP(no engine stamp)' 'no Engine: <ver> (<sha>) stamp in any installed host directive' 'Re-run the installer to stamp the engine identity'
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
check_engine_identity

# --- Check 2b: branch freshness (Issue #834) ------------------------------
# Read-only staleness of the project checkout's current branch against its
# configured upstream, using only `rev-parse` and `rev-list` (the doctor
# allowlist). This reads the local tracking ref and never fetches: a stale
# tracking ref can under-report behindness, never invent it. The row exists so
# pk:checkpoint can refuse to write docs/STATE.md from a stale base.
check_branch_freshness() {
    local branch upstream fallback_ref counts ahead behind detail
    if ! git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --git-dir >/dev/null 2>&1; then
        if [[ "$release" -eq 1 ]]; then
            emit 'branch-freshness' 'INCOMPLETE(no-upstream)' 'not a git checkout, so there is no upstream or remote default branch to compare in --release mode' 'Run pk:doctor --release inside a git checkout with a configured upstream or remote default branch'
        else
            emit 'branch-freshness' 'SKIP(no-upstream)' 'not a git checkout, so there is no upstream to compare' 'Run pk:checkpoint from the project checkout or work inside git'
        fi
        return 0
    fi
    if ! git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
        if [[ "$release" -eq 1 ]]; then
            emit 'branch-freshness' 'INCOMPLETE(no-upstream)' 'the project branch has no commits yet, so there is no upstream or remote default branch to compare in --release mode' 'Commit the release state and configure an upstream before running pk:doctor --release'
        else
            emit 'branch-freshness' 'SKIP(no-upstream)' 'the project branch has no commits yet, so it has no upstream' 'Commit the initial project state before comparing against an upstream'
        fi
        return 0
    fi
    branch="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [[ -z "$branch" || "$branch" == 'HEAD' ]]; then
        if [[ "$release" -eq 1 ]]; then
            emit 'branch-freshness' 'INCOMPLETE(detached)' 'HEAD is detached, so there is no branch to compare in --release mode' 'Check out a release branch with a configured upstream before running pk:doctor --release'
        else
            emit 'branch-freshness' 'SKIP(detached)' 'HEAD is detached, so there is no branch to compare' 'Check out a branch with a configured upstream before a state write'
        fi
        return 0
    fi
    upstream="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
    if [[ -z "$upstream" ]]; then
        if [[ "$release" -eq 0 ]]; then
            emit 'branch-freshness' 'SKIP(no-upstream)' "branch $branch has no configured upstream" 'Configure an upstream (git branch --set-upstream-to=<remote>/<branch>) before a state write'
            return 0
        fi
        fallback_ref="$(resolve_project_remote_default)"
        if [[ -z "$fallback_ref" ]]; then
            emit 'branch-freshness' 'INCOMPLETE(no-upstream)' "branch $branch has no configured upstream and no remote default branch (origin/HEAD, origin/main, origin/master) was found" "Configure an upstream (git branch --set-upstream-to=origin/$branch) or fetch the remote default branch before running pk:doctor --release"
            return 0
        fi
        counts="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-list --left-right --count "HEAD...$fallback_ref" 2>/dev/null || true)"
        ahead="${counts%%[[:space:]]*}"
        behind="${counts##*[[:space:]]}"
        if [[ ! "$ahead" =~ ^[0-9]+$ || ! "$behind" =~ ^[0-9]+$ ]]; then
            emit 'branch-freshness' 'INCOMPLETE(no-upstream)' "could not compare $branch with remote default $fallback_ref" "Configure an upstream (git branch --set-upstream-to=$fallback_ref) and re-run pk:doctor --release"
            return 0
        fi
        if (( behind > 0 )); then
            detail="branch $branch has no configured upstream; $behind commit(s) behind remote default $fallback_ref (local tracking ref; no fetch was performed)"
            if (( ahead > 0 )); then detail="$detail and $ahead commit(s) ahead (diverged)"; fi
            emit 'branch-freshness' "STALE(+$behind)" "$detail" "Configure an upstream (git branch --set-upstream-to=$fallback_ref) and merge or rebase onto $fallback_ref before release"
            return 0
        fi
        detail="branch $branch has no configured upstream; level with remote default $fallback_ref (0 ahead, 0 behind; local tracking ref; no fetch was performed)"
        if (( ahead > 0 )); then detail="branch $branch has no configured upstream; $ahead commit(s) ahead and 0 behind remote default $fallback_ref (local tracking ref; no fetch was performed)"; fi
        emit 'branch-freshness' 'OK' "$detail" '-'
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
# Deterministic eligibility for the checkpoint rollover contract (#835, #926):
# counts both eligible entries and maximal contiguous archival blocks across:
#   - Section 2: checked tasks (- [x] / - [X])
#   - Section 5: explicitly checked resolved blockers (- [x] / - [X] only)
#   - Section 8: valid Gregorian YYYY-MM-DD rows (0001-9999) beyond the 10
#     newest individual rows ordered by (date DESC, line DESC), with
#     case-insensitive [ACTIVE] rows protected additionally
#   - Section 9: valid Gregorian YYYY-MM-DD date-prefix rows (followed by
#     end-of-cell or whitespace) with (newest_ord - ord) > 30, anchored to
#     Section 9's newest valid date (independent of Section 8 and wall clock)
# HTML comments and fenced code blocks are ignored while preserving physical
# line numbers for contiguous-block detection.
state_archivable_stats() {
    local file="$1"
    LC_ALL=C awk '
        function is_leap(y) {
            return (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0))
        }
        function parse_iso_ord(s,    p, y, m, d, dim, yy, mm, era, yoe, doy, doe) {
            if (s !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) return ""
            split(s, p, "-")
            y = p[1] + 0; m = p[2] + 0; d = p[3] + 0
            if (y < 1 || y > 9999 || m < 1 || m > 12 || d < 1) return ""
            if (m == 2) dim = is_leap(y) ? 29 : 28
            else if (m == 4 || m == 6 || m == 9 || m == 11) dim = 30
            else dim = 31
            if (d > dim) return ""
            yy = y; mm = m
            if (mm <= 2) { yy--; mm += 12 }
            era = int(yy / 400)
            yoe = yy - era * 400
            doy = int((153 * (mm - 3) + 2) / 5) + d - 1
            doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
            return era * 146097 + doe - 719468
        }
        function trim_ws(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        # Split a trimmed physical table line on unescaped | (respecting \| and
        # backslash parity so \\| is an unescaped pipe after a literal backslash).
        # Returns cell count if the line starts and ends with an unescaped |,
        # otherwise returns 0 (structurally incomplete / malformed).
        function split_table_row(raw_line, cells,    t, n, i, ch, bs, cur, cnt, started, ended) {
            delete cells
            t = trim_ws(raw_line)
            n = length(t)
            if (n < 2 || substr(t, 1, 1) != "|") return 0
            cnt = 0; cur = ""; bs = 0; started = 0; ended = 0
            for (i = 1; i <= n; i++) {
                ch = substr(t, i, 1)
                if (ch == "\\") {
                    cur = cur ch
                    bs++
                } else if (ch == "|" && (bs % 2) == 0) {
                    if (!started) {
                        started = 1
                    } else {
                        cnt++
                        cells[cnt] = cur
                        cur = ""
                    }
                    bs = 0
                    if (i == n) ended = 1
                } else {
                    cur = cur ch
                    bs = 0
                }
            }
            if (!ended || cur != "") return 0
            return cnt
        }
        # Replace complete single-line <!-- ... --> spans with a single space
        # (never empty string) so comments cannot manufacture [ACTIVE] tokens.
        function strip_inline_comments_to_space(s,    out, sp, after, ep) {
            out = s
            while (1) {
                sp = index(out, "<!--")
                if (sp == 0) break
                after = substr(out, sp + 4)
                ep = index(after, "-->")
                if (ep == 0) break
                out = substr(out, 1, sp - 1) " " substr(after, ep + 3)
            }
            return out
        }
        function count_blocks(arr, cnt,    i, prev, blks) {
            blks = 0; prev = -1
            for (i = 1; i <= cnt; i++) {
                if (blks == 0 || arr[i] != prev + 1) blks++
                prev = arr[i]
            }
            return blks
        }
        BEGIN {
            in_fence = 0; fence_char = ""; fence_len = 0
            in_comment = 0
            sec = 0
            s2_n = 0; s5_n = 0; s8_n = 0; s9_n = 0
        }
        {
            raw = $0
            sub(/\r$/, "", raw)
            # Track CommonMark fenced code blocks (``` or ~~~); comment markers
            # inside fenced blocks are ignored and do not alter in_comment.
            if (in_fence) {
                t = raw
                sub(/^[ \t]+/, "", t)
                sub(/[ \t]+$/, "", t)
                if (length(t) >= fence_len && substr(t, 1, 1) == fence_char) {
                    ok = 1
                    for (ci = 1; ci <= length(t); ci++) {
                        if (substr(t, ci, 1) != fence_char) { ok = 0; break }
                    }
                    if (ok) { in_fence = 0; fence_char = ""; fence_len = 0 }
                }
                next
            }
            if (!in_comment) {
                t = raw
                sub(/^[ \t]+/, "", t)
                if (substr(t, 1, 3) == "```" || substr(t, 1, 3) == "~~~") {
                    fc = substr(t, 1, 1)
                    fl = 0
                    while (fl < length(t) && substr(t, fl + 1, 1) == fc) fl++
                    rest = substr(t, fl + 1)
                    if (fc != "`" || index(rest, "`") == 0) {
                        in_fence = 1; fence_char = fc; fence_len = fl
                        next
                    }
                }
            }
            # Track multiline HTML comments without concatenating fragments across
            # removed inline comments. Any physical line touched by a multiline
            # comment (continuing, closing, or opening an unclosed comment) is
            # skipped conservatively so headings, markers, dates, and partial
            # multiline entries are never manufactured or split.
            touched_ml = 0
            scan = raw
            if (in_comment) {
                touched_ml = 1
                ep = index(scan, "-->")
                if (ep == 0) {
                    next
                }
                scan = substr(scan, ep + 3)
                in_comment = 0
            }
            while (1) {
                sp = index(scan, "<!--")
                if (sp == 0) break
                after = substr(scan, sp + 4)
                ep = index(after, "-->")
                if (ep == 0) {
                    in_comment = 1
                    touched_ml = 1
                    break
                }
                scan = substr(after, ep + 3)
            }
            if (touched_ml) next

            # Match section headings and eligibility directly on the raw physical line.
            if (raw ~ /^##[ \t]+2\./) { sec = 2; next }
            if (raw ~ /^##[ \t]+5\./) { sec = 5; next }
            if (raw ~ /^##[ \t]+8\./) { sec = 8; next }
            if (raw ~ /^##[ \t]+9\./) { sec = 9; next }
            if (raw ~ /^##[ \t]+/)    { sec = 0; next }

            if (sec == 2) {
                if (raw ~ /^[ \t]*-[ \t]*\[[xX]\]/) { s2_n++; s2_ln[s2_n] = NR }
            } else if (sec == 5) {
                if (raw ~ /^[ \t]*-[ \t]*\[[xX]\]/) { s5_n++; s5_ln[s5_n] = NR }
            } else if (sec == 8) {
                nc = split_table_row(raw, row_cells)
                if (nc == 4) {
                    c1 = trim_ws(row_cells[1])
                    ord = parse_iso_ord(c1)
                    if (ord != "") {
                        non_date = strip_inline_comments_to_space(row_cells[2] " " row_cells[3] " " row_cells[4])
                        s8_n++
                        s8_ord[s8_n] = ord + 0
                        s8_ln[s8_n] = NR
                        s8_act[s8_n] = (index(tolower(non_date), "[active]") > 0 ? 1 : 0)
                    }
                }
            } else if (sec == 9) {
                nc = split_table_row(raw, row_cells)
                if (nc == 5) {
                    c1 = trim_ws(row_cells[1])
                    if (c1 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]($|[ \t])/) {
                        ord = parse_iso_ord(substr(c1, 1, 10))
                        if (ord != "") {
                            s9_n++
                            s9_ord[s9_n] = ord + 0
                            s9_ln[s9_n] = NR
                        }
                    }
                }
            }
        }
        END {
            entries = s2_n + s5_n
            blocks = count_blocks(s2_ln, s2_n) + count_blocks(s5_ln, s5_n)

            # Section 8: sort valid dated rows by (ord DESC, line DESC)
            for (i = 1; i <= s8_n; i++) idx[i] = i
            for (i = 2; i <= s8_n; i++) {
                key = idx[i]
                j = i - 1
                while (j >= 1 && (s8_ord[idx[j]] < s8_ord[key] || (s8_ord[idx[j]] == s8_ord[key] && s8_ln[idx[j]] < s8_ln[key]))) {
                    idx[j + 1] = idx[j]
                    j--
                }
                idx[j + 1] = key
            }
            s8_en = 0
            for (r = 11; r <= s8_n; r++) {
                k = idx[r]
                if (!s8_act[k]) {
                    s8_en++
                    s8_elig[s8_en] = s8_ln[k]
                }
            }
            # Sort eligible Section 8 line numbers ascending for contiguous-block counting
            for (i = 2; i <= s8_en; i++) {
                v = s8_elig[i]; j = i - 1
                while (j >= 1 && s8_elig[j] > v) { s8_elig[j + 1] = s8_elig[j]; j-- }
                s8_elig[j + 1] = v
            }
            entries += s8_en
            blocks += count_blocks(s8_elig, s8_en)

            # Section 9: anchor to newest valid Section 9 ordinal; (newest - ord) > 30
            if (s9_n > 0) {
                newest = s9_ord[1]
                for (i = 2; i <= s9_n; i++) if (s9_ord[i] > newest) newest = s9_ord[i]
                s9_en = 0
                for (i = 1; i <= s9_n; i++) {
                    if ((newest - s9_ord[i]) > 30) {
                        s9_en++
                        s9_elig[s9_en] = s9_ln[i]
                    }
                }
                entries += s9_en
                blocks += count_blocks(s9_elig, s9_en)
            }

            printf "%d %d\n", entries, blocks
        }
    ' "$file" 2>/dev/null || printf '0 0\n'
}

state_bloat_remediation() {
    local eligible="$1"
    if (( eligible > 0 )); then
        printf '%s' 'Archive eligible entries to docs/STATE-ARCHIVE.md (pk:checkpoint archival flow; re-measure afterward - if still over guard with 0 eligible, use bounded Section 1 compaction)'
    else
        printf '%s' 'No archivable entries remain: run the bounded Section 1 compaction path in workflows/checkpoint.md Phase 4 Step 0 (condense narrative prose or move superseded history to docs/STATE-ARCHIVE.md) with explicit human approval'
    fi
}

state_warn_remediation() {
    local eligible="$1"
    if (( eligible > 0 )); then
        printf '%s' 'Run pk:checkpoint to archive eligible entries to docs/STATE-ARCHIVE.md (advisory; only STALE on this row blocks release closeout)'
    else
        printf '%s' 'No archivable entries remain. Monitor guard headroom; run pk:checkpoint if completed work appears (bounded Section 1 compaction in workflows/checkpoint.md Phase 4 Step 0 applies only if over-guard irreducible bloat occurs and requires explicit human approval; advisory; only STALE on this row blocks release closeout)'
    fi
}

# Issue #935: compute per-section line/token breakdown directly from actual
# docs/STATE.md ## headings while ignoring headings inside fenced code blocks
# or multiline HTML comments. Counts exact raw bytes per physical line so total
# section bytes match `wc -c` and `(bytes + 2) / 4` matches whole-file tokens.
state_section_summary() {
    local file="$1" file_bytes="$2"
    LC_ALL=C awk -v file_bytes="$file_bytes" '
        function trim_ws(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        function strip_inline_comments_to_space(s,    out, sp, after, ep) {
            out = s
            while (1) {
                sp = index(out, "<!--")
                if (sp == 0) break
                after = substr(out, sp + 4)
                ep = index(after, "-->")
                if (ep == 0) break
                out = substr(out, 1, sp - 1) " " substr(after, ep + 3)
            }
            return out
        }
        function norm_heading(s) {
            gsub(/[\000-\037\177]/, " ", s)
            gsub(/[ ]+/, " ", s)
            return trim_ws(s)
        }
        function strip_fence_indent(s,    sp) {
            sp = 0
            while (sp < 3 && substr(s, sp + 1, 1) == " ") sp++
            return substr(s, sp + 1)
        }
        BEGIN {
            RS = "\n"
            in_fence = 0; fence_char = ""; fence_len = 0
            in_comment = 0
            cur_sec = 0; sec_max = 0; last_sec = 0
            sec_label[0] = "(preamble)"
            sec_bytes[0] = 0; sec_lines[0] = 0
            total_with_nl = 0
        }
        {
            raw_orig = $0
            line_bytes = length(raw_orig) + 1
            raw = raw_orig
            sub(/\r$/, "", raw)
            can_split = 1

            if (in_fence) {
                can_split = 0
                t = strip_fence_indent(raw)
                sub(/[ \t]+$/, "", t)
                if (length(t) >= fence_len && substr(t, 1, 1) == fence_char) {
                    ok = 1
                    for (ci = 1; ci <= length(t); ci++) {
                        if (substr(t, ci, 1) != fence_char) { ok = 0; break }
                    }
                    if (ok) { in_fence = 0; fence_char = ""; fence_len = 0 }
                }
            } else {
                if (!in_comment) {
                    t = strip_fence_indent(raw)
                    if (substr(t, 1, 3) == "```" || substr(t, 1, 3) == "~~~") {
                        fc = substr(t, 1, 1)
                        fl = 0
                        while (fl < length(t) && substr(t, fl + 1, 1) == fc) fl++
                        rest = substr(t, fl + 1)
                        if (fc != "`" || index(rest, "`") == 0) {
                            in_fence = 1; fence_char = fc; fence_len = fl
                            can_split = 0
                        }
                    }
                }
                if (can_split) {
                    touched_ml = 0
                    scan = raw
                    if (in_comment) {
                        touched_ml = 1
                        ep = index(scan, "-->")
                        if (ep == 0) {
                            can_split = 0
                        } else {
                            scan = substr(scan, ep + 3)
                            in_comment = 0
                        }
                    }
                    if (can_split) {
                        while (1) {
                            sp = index(scan, "<!--")
                            if (sp == 0) break
                            after = substr(scan, sp + 4)
                            ep = index(after, "-->")
                            if (ep == 0) {
                                in_comment = 1
                                touched_ml = 1
                                break
                            }
                            scan = substr(after, ep + 3)
                        }
                        if (touched_ml) can_split = 0
                    }
                }
            }

            if (can_split && match(raw, /^##[ \t]+/)) {
                raw_tail = substr(raw, RLENGTH + 1)
                lbl = norm_heading(strip_inline_comments_to_space(raw_tail))
                if (lbl == "") lbl = "(untitled)"
                sec_max++
                cur_sec = sec_max
                sec_label[cur_sec] = lbl
                sec_bytes[cur_sec] = 0
                sec_lines[cur_sec] = 0
            }

            sec_bytes[cur_sec] += line_bytes
            sec_lines[cur_sec] += 1
            total_with_nl += line_bytes
            last_sec = cur_sec
        }
        END {
            fb = file_bytes + 0
            if (NR == 0 || fb <= 0) exit 0
            diff_nl = total_with_nl - fb
            if (diff_nl > 0 && last_sec >= 0 && sec_bytes[last_sec] >= diff_nl) {
                sec_bytes[last_sec] -= diff_nl
            }
            cn = 0
            for (k = 0; k <= sec_max; k++) {
                if (sec_bytes[k] > 0 || sec_lines[k] > 0) {
                    cn++
                    cand[cn] = k
                }
            }
            for (i = 2; i <= cn; i++) {
                key = cand[i]
                j = i - 1
                while (j >= 1) {
                    ck = cand[j]
                    swap = 0
                    if (sec_bytes[ck] < sec_bytes[key]) swap = 1
                    else if (sec_bytes[ck] == sec_bytes[key] && sec_lines[ck] < sec_lines[key]) swap = 1
                    else if (sec_bytes[ck] == sec_bytes[key] && sec_lines[ck] == sec_lines[key] && ck > key) swap = 1
                    if (!swap) break
                    cand[j + 1] = ck
                    j--
                }
                cand[j + 1] = key
            }
            top = (cn < 3 ? cn : 3)
            out = ""
            for (i = 1; i <= top; i++) {
                k = cand[i]
                sb = sec_bytes[k]
                sl = sec_lines[k]
                st = int((sb + 2) / 4)
                tenths = int((sb * 1000 + int(fb / 2)) / fb)
                pct = sprintf("%d.%d%%", int(tenths / 10), tenths % 10)
                lword = (sl == 1 ? "line" : "lines")
                item = sec_label[k] ": " st " tok (" pct ", " sl " " lword ")"
                out = (out == "" ? item : out ", " item)
            }
            printf "%s", out
        }
    ' "$file" 2>/dev/null || true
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
    # Near-guard band (#902): 90%-100% inclusive of either size guard is an
    # advisory WARN. The strict `>` above keeps >100% as the sole blocking
    # bloat verdict, so exactly-at-guard stays WARN, never STALE.
    local near=0 tok_headroom=0 line_headroom=0
    if (( tokens <= max_tokens )); then tok_headroom=$((max_tokens - tokens)); fi
    if (( lines <= max_lines )); then line_headroom=$((max_lines - lines)); fi
    if (( tokens <= max_tokens && tokens * 10 >= max_tokens * 9 )); then near=1; fi
    if (( lines <= max_lines && lines * 10 >= max_lines * 9 )); then near=1; fi
    local eligible=0 eligible_blocks=0 bloat_kind="irreducible" sec_summary="" sec_suffix=""
    local need_size_diag=0
    if [[ -n "$over" ]]; then
        need_size_diag=1
    elif (( near == 1 )) && { [[ "$history" == "unverified" ]] || (( commits_since < max_commits )); }; then
        need_size_diag=1
    fi
    if (( need_size_diag == 1 )); then
        read -r eligible eligible_blocks <<< "$(state_archivable_stats "$state_file")"
        [[ "$eligible" =~ ^[0-9]+$ ]] || eligible=0
        [[ "$eligible_blocks" =~ ^[0-9]+$ ]] || eligible_blocks=0
        if (( eligible > 0 )); then bloat_kind="eligible"; fi
        sec_summary="$(state_section_summary "$state_file" "$bytes")"
        if [[ -n "$sec_summary" ]]; then sec_suffix="; top section(s): $sec_summary"; fi
    fi
    local warn_remediation
    warn_remediation="$(state_warn_remediation "$eligible")"
    if [[ "$history" == "unverified" ]]; then
        if [[ -z "$over" ]]; then
            if (( near == 1 )); then
                emit 'state-freshness' 'WARN(near guard)' "near guard: tokens=$tokens guard=$max_tokens headroom=$tok_headroom; lines=$lines guard=$max_lines headroom=$line_headroom; commit staleness unverified (git history unavailable); $eligible archivable entry(ies) in $eligible_blocks contiguous block(s)${sec_suffix}; run pk:checkpoint before the guard is exceeded" "$warn_remediation"
                return 0
            fi
            emit 'state-freshness' 'SKIP(staleness unverified)' "within the size guard ($lines lines, $tokens tok); docs/STATE.md has no readable commit history" 'Commit docs/STATE.md or run pk:doctor inside a git repository with history'
            return 0
        fi
        emit 'state-freshness' "STALE(bloat: $bloat_kind)" "docs/STATE.md is over the guard: $over; $eligible archivable entry(ies) in $eligible_blocks contiguous block(s) under the checkpoint rollover contract${sec_suffix}; commit history was unavailable for the staleness half" "$(state_bloat_remediation "$eligible")"
        return 0
    fi
    if (( commits_since >= max_commits )); then
        if [[ -n "$over" ]]; then status="STALE(bloat: $bloat_kind+$commits_since)"; else status="STALE(+$commits_since)"; fi
        detail="docs/STATE.md: $lines lines (guard $max_lines), $tokens tok (guard $max_tokens), $commits_since commits since its last update (guard $max_commits)"
        if [[ -n "$over" ]]; then
            detail="$detail - over: $over; $eligible archivable entry(ies) in $eligible_blocks contiguous block(s) under the checkpoint rollover contract${sec_suffix}"
            emit 'state-freshness' "$status" "$detail" "Refresh docs/STATE.md with pk:checkpoint. $(state_bloat_remediation "$eligible")"
        else
            emit 'state-freshness' "$status" "$detail" 'Refresh docs/STATE.md with pk:checkpoint and archive completed entries to docs/STATE-ARCHIVE.md'
        fi
        return 0
    fi
    if [[ -n "$over" ]]; then
        emit 'state-freshness' "STALE(bloat: $bloat_kind)" "docs/STATE.md is over the guard: $over ($lines lines / $tokens tok; $commits_since commits since its last update; $eligible archivable entry(ies) in $eligible_blocks contiguous block(s) under the checkpoint rollover contract${sec_suffix})" "$(state_bloat_remediation "$eligible")"
        return 0
    fi
    if (( near == 1 )); then
        emit 'state-freshness' 'WARN(near guard)' "near guard: tokens=$tokens guard=$max_tokens headroom=$tok_headroom; lines=$lines guard=$max_lines headroom=$line_headroom; $commits_since commits since docs/STATE.md last changed; $eligible archivable entry(ies) in $eligible_blocks contiguous block(s)${sec_suffix}; run pk:checkpoint before the guard is exceeded" "$warn_remediation"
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

# --- Check 7: release-consistency (Issue #886, --release only) ------------
# Consumes the #884 consumer release manifest (`docs/releases/<version>.json`
# and `scripts/validate-release-manifest.sh`) as the single source of truth,
# then compares package version, latest local git tag, latest GitHub release
# (read-only via `gh`), README / STATE.md / release note status owners, and
# asset hash into one explicit verdict: MATCH | STALE | INCOMPLETE | UNAVAILABLE.
# Strictly read-only: zero file writes, zero network writes, zero auto-tagging.
read_package_version() {
    local ver=""
    PKG_SOURCE=""
    PKG_VERSION=""
    if [[ -f "$kit_root/package.json" && -r "$kit_root/package.json" ]]; then
        PKG_SOURCE="package.json"
        ver="$(json_get_str "$kit_root/package.json" 'version')"
        PKG_VERSION="$ver"
        return 0
    fi
    if [[ -f "$kit_root/pyproject.toml" && -r "$kit_root/pyproject.toml" ]]; then
        PKG_SOURCE="pyproject.toml"
        ver="$(awk '
            /^[[:space:]]*\[project\][[:space:]]*$/ { sec=1; next }
            /^[[:space:]]*\[tool\.poetry\][[:space:]]*$/ { sec=1; next }
            /^[[:space:]]*\[/ { sec=0; next }
            sec && /^[[:space:]]*version[[:space:]]*=/ {
                line=$0; sub(/\r$/, "", line)
                sub(/^[^=]*=[[:space:]]*/, "", line)
                sub(/[[:space:]]*(#.*)?$/, "", line)
                gsub(/^["'\'']|["'\'']$/, "", line)
                print line; exit
            }
        ' "$kit_root/pyproject.toml" 2>/dev/null || true)"
        PKG_VERSION="$ver"
        return 0
    fi
    if [[ -f "$kit_root/Cargo.toml" && -r "$kit_root/Cargo.toml" ]]; then
        PKG_SOURCE="Cargo.toml"
        ver="$(awk '
            /^[[:space:]]*\[package\][[:space:]]*$/ { sec=1; next }
            /^[[:space:]]*\[/ { sec=0; next }
            sec && /^[[:space:]]*version[[:space:]]*=/ {
                line=$0; sub(/\r$/, "", line)
                sub(/^[^=]*=[[:space:]]*/, "", line)
                sub(/[[:space:]]*(#.*)?$/, "", line)
                gsub(/^["'\'']|["'\'']$/, "", line)
                print line; exit
            }
        ' "$kit_root/Cargo.toml" 2>/dev/null || true)"
        PKG_VERSION="$ver"
        return 0
    fi
    if [[ -f "$kit_root/VERSION" && -r "$kit_root/VERSION" ]]; then
        PKG_SOURCE="VERSION"
        ver="$(awk 'NF { sub(/\r$/, ""); gsub(/^[[:space:]]+|[[:space:]]+$/, ""); print; exit }' "$kit_root/VERSION" 2>/dev/null || true)"
        ver="${ver#v}"
        PKG_VERSION="$ver"
        return 0
    fi
    return 1
}

GH_API_OUT=""
GH_API_ERR=""
GH_API_RC=0

gh_timeout_sec() {
    local t="${PK_DOCTOR_GH_TIMEOUT:-30}"
    case "$t" in
        ''|*[!0-9]*) t=30 ;;
    esac
    # 10# avoids octal interpretation of a leading zero.
    t=$((10#$t))
    if [[ "$t" -lt 1 || "$t" -gt 600 ]]; then t=30; fi
    printf '%s' "$t"
}

# Reuse one response per endpoint inside a single run: the GitHub release probe
# must never fetch the same read-only URL twice.
gh_cache_lookup() {
    local endpoint="$1" i
    for (( i = 0; i < GH_CACHE_COUNT; i++ )); do
        if [[ "${GH_CACHE_ENDPOINTS[$i]}" == "$endpoint" ]]; then
            GH_API_OUT="${GH_CACHE_OUT[$i]}"
            GH_API_ERR="${GH_CACHE_ERR[$i]}"
            GH_API_RC="${GH_CACHE_RC[$i]}"
            return 0
        fi
    done
    return 1
}

gh_cache_store() {
    local endpoint="$1"
    GH_CACHE_ENDPOINTS+=("$endpoint")
    GH_CACHE_OUT+=("$GH_API_OUT")
    GH_CACHE_ERR+=("$GH_API_ERR")
    GH_CACHE_RC+=("$GH_API_RC")
    GH_CACHE_COUNT=$((GH_CACHE_COUNT + 1))
}

# Terminate a process tree: signal the root, then every descendant found by a
# ps-tree walk, so a wrapper cannot orphan its own children. The tree is
# re-walked before the KILL pass, so a descendant spawned during the TERM
# grace is still caught. PIDs are also re-checked before each signal. This
# function is called only from the watchdog subshell or after the command
# has exited (the root may already be gone; descendants are still reaped).
gh_kill_tree() {
    local root_pid="$1" grace="$2"
    local sig walked pid kids waited
    for sig in TERM KILL; do
        walked=""
        local queue="$root_pid" seen=" $root_pid " child
        while [[ -n "$queue" ]]; do
            local rest=""
            for pid in $queue; do
                kids="$(ps -o pid= --no-headers --ppid "$pid" 2>/dev/null || true)"
                for child in $kids; do
                    case "$seen" in
                        *" $child "*) continue ;;
                    esac
                    seen="$seen$child "
                    walked="$walked $child"
                    rest="$rest $child"
                done
            done
            queue="$rest"
        done
        for pid in $root_pid $walked; do
            kill -"$sig" "$pid" 2>/dev/null || true
        done
        waited=0
        while [[ "$waited" -lt "$grace" ]] && { kill -0 "$root_pid" 2>/dev/null || [[ -n "$walked" ]]; }; do
            # Wait until the root is gone and the walked tree is drained.
            local alive=0 probe
            for probe in $root_pid $walked; do
                if kill -0 "$probe" 2>/dev/null; then alive=1; fi
            done
            if [[ "$alive" -eq 0 ]]; then break; fi
            sleep 1
            waited=$((waited + 1))
        done
        if ! kill -0 "$root_pid" 2>/dev/null; then
            local any_alive=0 probe
            for probe in $walked; do
                if kill -0 "$probe" 2>/dev/null; then any_alive=1; fi
            done
            if [[ "$any_alive" -eq 0 ]]; then return 0; fi
        fi
    done
}

# One bounded read-only gh api call. GNU timeout/gtimeout is preferred; without
# it a shell watchdog enforces the same hard limit, so a hung gh can never hang
# doctor. Output is file-backed so a killed child cannot block the run.
# PK_DOCTOR_FORCE_WATCHDOG=1 forces the watchdog path (test seam: lets the
# regression suite exercise the fallback on hosts that have GNU timeout).
gh_api_get() {
    local gh_cmd="$1" endpoint="$2" timeout_sec out_file err_file flag_file
    local timeout_bin="" rc=0 pid watchdog
    if gh_cache_lookup "$endpoint"; then
        return 0
    fi
    GH_API_OUT=""
    GH_API_ERR=""
    GH_API_RC=0
    timeout_sec="$(gh_timeout_sec)"
    REL_GH_TIMEOUT_SEC="$timeout_sec"
    out_file="$(mktemp "${TMPDIR:-/tmp}/pk-doctor-gh-out.XXXXXX" 2>/dev/null || true)"
    err_file="$(mktemp "${TMPDIR:-/tmp}/pk-doctor-gh-err.XXXXXX" 2>/dev/null || true)"
    if [[ -z "$out_file" || -z "$err_file" ]]; then
        [[ -n "$out_file" ]] && rm -f -- "$out_file"
        [[ -n "$err_file" ]] && rm -f -- "$err_file"
        GH_API_RC=1
        GH_API_ERR="cannot create temp files for bounded gh api call (stage=release-github)"
        gh_cache_store "$endpoint"
        return 0
    fi
    if [[ "${PK_DOCTOR_FORCE_WATCHDOG:-0}" != "1" ]]; then
        if command -v gtimeout >/dev/null 2>&1; then
            timeout_bin="gtimeout"
        elif command -v timeout >/dev/null 2>&1 && timeout --version 2>/dev/null | grep -q 'GNU coreutils'; then
            timeout_bin="timeout"
        fi
    fi
    REL_GH_CALLS=$((REL_GH_CALLS + 1))
    if [[ -n "$timeout_bin" ]]; then
        rc=0
        "$timeout_bin" --kill-after=5 "${timeout_sec}s" "$gh_cmd" api "$endpoint" >"$out_file" 2>"$err_file" || rc=$?
    else
        # Launch in a new session when setsid is available so the command and
        # every descendant it spawns share one process group (-$pid); group
        # signalling still reaches descendants after the wrapper exits and
        # they are reparented. Without setsid, fall back to the tree walk.
        local use_setsid=0
        if command -v setsid >/dev/null 2>&1; then use_setsid=1; fi
        if [[ "$use_setsid" -eq 1 ]]; then
            setsid "$gh_cmd" api "$endpoint" >"$out_file" 2>"$err_file" &
        else
            "$gh_cmd" api "$endpoint" >"$out_file" 2>"$err_file" &
        fi
        pid=$!
        flag_file="${out_file}.timeout"
        (
            sleep "$timeout_sec"
            : > "$flag_file"
            if [[ "$use_setsid" -eq 1 ]]; then
                kill -TERM -- "-$pid" 2>/dev/null || true
                sleep 5
                kill -KILL -- "-$pid" 2>/dev/null || true
            else
                gh_kill_tree "$pid" 5
            fi
        ) &
        watchdog=$!
        rc=0
        wait "$pid" || rc=$?
        # The command exited first or the watchdog fired: reclaim the timer
        # so no watchdog or timer-sleep process survives the call. kill -TERM
        # to a subshell that is running `sleep` only downs the timer itself;
        # its sleep child is reparented and must be cleared too.
        local wd_kids=""
        wd_kids="$(ps -o pid= --no-headers --ppid "$watchdog" 2>/dev/null || true)"
        kill -TERM "$watchdog" 2>/dev/null || true
        for kid in $wd_kids; do
            kill -TERM "$kid" 2>/dev/null || true
        done
        wait "$watchdog" 2>/dev/null || true
        for kid in $wd_kids; do
            # A second TERM covers a sleep that started after the probe.
            kill -TERM "$kid" 2>/dev/null || true
        done
        if [[ -f "$flag_file" ]]; then
            rc=124
        elif [[ "$use_setsid" -eq 1 ]]; then
            # Sweep any descendant the exited wrapper left in its group.
            local sweep=0
            kill -TERM -- "-$pid" 2>/dev/null || true
            while kill -0 -- "-$pid" 2>/dev/null && [[ "$sweep" -lt 2 ]]; do
                sleep 1
                sweep=$((sweep + 1))
            done
            kill -KILL -- "-$pid" 2>/dev/null || true
        else
            gh_kill_tree "$pid" 2
        fi
        rm -f -- "$flag_file"
    fi
    GH_API_OUT="$(cat -- "$out_file" 2>/dev/null || true)"
    GH_API_ERR="$(head -n 1 -- "$err_file" 2>/dev/null || true)"
    rm -f -- "$out_file" "$err_file"
    if [[ "$rc" -eq 124 || "$rc" -eq 137 ]]; then
        GH_API_RC=124
        GH_API_ERR="timed out after ${timeout_sec}s (stage=release-github, endpoint=$endpoint)"
    else
        GH_API_RC="$rc"
    fi
    gh_cache_store "$endpoint"
}

gh_is_not_found_err() {
    local err_lc
    err_lc="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    case "$err_lc" in
        *auth*|*login*|*token*|*network*|*dns*|*connect*|*"timed out"*|*offline*)
            return 1
            ;;
    esac
    case "$err_lc" in
        *404*|*"not found"*)
            return 0
            ;;
    esac
    return 1
}

check_release_consistency() {
    REL_POPULATED=1
    REL_VERDICT="INCOMPLETE"
    REL_MANIFEST_PATH=""
    REL_S_MANIFEST_STATUS="INCOMPLETE"; REL_S_MANIFEST_EXPECTED=""; REL_S_MANIFEST_ACTUAL=""; REL_S_MANIFEST_DETAIL=""
    REL_S_PKG_STATUS="INCOMPLETE"; REL_S_PKG_EXPECTED=""; REL_S_PKG_ACTUAL=""; REL_S_PKG_DETAIL=""
    REL_S_TAG_STATUS="INCOMPLETE"; REL_S_TAG_EXPECTED=""; REL_S_TAG_ACTUAL=""; REL_S_TAG_DETAIL=""
    REL_S_GH_STATUS="INCOMPLETE"; REL_S_GH_EXPECTED=""; REL_S_GH_ACTUAL=""; REL_S_GH_DETAIL=""
    REL_S_ASSET_STATUS="INCOMPLETE"; REL_S_ASSET_EXPECTED=""; REL_S_ASSET_ACTUAL=""; REL_S_ASSET_DETAIL=""
    local offline_mode="$REL_OFFLINE"
    rel_stage_start

    if ! detect_json_parser; then
        REL_WAIVERS_STATUS="SKIP"
        REL_WAIVERS_DETAIL="json parser unavailable; waivers not evaluated"
        REL_S_MANIFEST_DETAIL="no JSON parser available (jq, python3, or node required for --release)"
        REL_S_PKG_DETAIL="skipped: no JSON parser available"
        REL_S_TAG_DETAIL="skipped: no JSON parser available"
        REL_S_GH_DETAIL="skipped: no JSON parser available"
        rel_gh_offline_skip "JSON parser unavailable"
        REL_S_ASSET_DETAIL="skipped: no JSON parser available"
        rel_stage_finish 'release-local' 'incomplete'
        rel_stage_skip 'release-tag'
        rel_stage_skip 'release-github'
        rel_stage_skip 'release-assets'
        emit 'release-consistency' 'INCOMPLETE' 'verdict=INCOMPLETE no JSON parser available (jq, python3, or node required for --release)' 'Install jq, python3, or node and re-run pk:doctor --release'
        return 0
    fi

    local validator="$engine_dir/scripts/validate-release-manifest.sh"
    if [[ ! -f "$validator" ]]; then
        validator="$kit_root/scripts/validate-release-manifest.sh"
    fi
    if [[ ! -f "$validator" ]]; then
        REL_WAIVERS_STATUS="SKIP"
        REL_WAIVERS_DETAIL="validator unavailable; waivers not evaluated"
        REL_S_MANIFEST_DETAIL="scripts/validate-release-manifest.sh not found"
        REL_S_PKG_DETAIL="skipped: validator unavailable"
        REL_S_TAG_DETAIL="skipped: validator unavailable"
        REL_S_GH_DETAIL="skipped: validator unavailable"
        rel_gh_offline_skip "validator unavailable"
        REL_S_ASSET_DETAIL="skipped: validator unavailable"
        rel_stage_finish 'release-local' 'incomplete'
        rel_stage_skip 'release-tag'
        rel_stage_skip 'release-github'
        rel_stage_skip 'release-assets'
        emit 'release-consistency' 'INCOMPLETE' 'verdict=INCOMPLETE scripts/validate-release-manifest.sh not found' 'Restore scripts/validate-release-manifest.sh from the kit and re-run pk:doctor --release'
        return 0
    fi

    local v_out="" v_rc=0 v_first="" v_last=""
    if [[ -n "$manifest_arg" ]]; then
        v_out="$(bash "$validator" --root "$kit_root" --manifest "$manifest_arg" 2>&1)" || v_rc=$?
    else
        v_out="$(bash "$validator" --root "$kit_root" 2>&1)" || v_rc=$?
    fi
    v_first="$(printf '%s\n' "$v_out" | head -n 1)"
    v_last="$(printf '%s\n' "$v_out" | tail -n 1)"

    if [[ "$v_last" =~ MANIFEST=([^|]+) ]]; then
        REL_MANIFEST_PATH="${BASH_REMATCH[1]}"
    fi

    if [[ "$v_rc" -eq 2 ]]; then
        REL_WAIVERS_STATUS="SKIP"
        REL_WAIVERS_DETAIL="manifest incomplete; waivers not evaluated"
        REL_S_MANIFEST_STATUS="INCOMPLETE"
        REL_S_MANIFEST_DETAIL="${v_first:-release manifest missing or unreadable}"
        REL_S_PKG_DETAIL="skipped: manifest incomplete"
        REL_S_TAG_DETAIL="skipped: manifest incomplete"
        REL_S_GH_DETAIL="skipped: manifest incomplete"
        rel_gh_offline_skip "manifest incomplete"
        REL_S_ASSET_DETAIL="skipped: manifest incomplete"
        rel_stage_finish 'release-local' 'incomplete'
        rel_stage_skip 'release-tag'
        rel_stage_skip 'release-github'
        rel_stage_skip 'release-assets'
        emit 'release-consistency' 'INCOMPLETE' "verdict=INCOMPLETE manifest=$REL_S_MANIFEST_STATUS (${REL_S_MANIFEST_DETAIL})" 'Create or fix docs/releases/<version>.json and re-run pk:doctor --release'
        return 0
    fi

    if [[ "$v_rc" -eq 0 ]]; then
        REL_S_MANIFEST_STATUS="MATCH"
        REL_S_MANIFEST_EXPECTED="valid"
        REL_S_MANIFEST_ACTUAL="valid"
        REL_S_MANIFEST_DETAIL="${v_last:-manifest and all status owners agree}"
    else
        REL_S_MANIFEST_STATUS="STALE"
        REL_S_MANIFEST_EXPECTED="valid"
        REL_S_MANIFEST_ACTUAL="invalid"
        REL_S_MANIFEST_DETAIL="${v_first:-manifest or status owner disagrees}"
    fi

    if [[ -z "$REL_MANIFEST_PATH" || ! -f "$kit_root/$REL_MANIFEST_PATH" ]]; then
        rel_gh_offline_skip "manifest missing"
        REL_VERDICT="$REL_S_MANIFEST_STATUS"
        rel_stage_finish 'release-local' "$(rel_status_for_surface "$REL_S_MANIFEST_STATUS")"
        rel_stage_skip 'release-tag'
        rel_stage_skip 'release-github'
        rel_stage_skip 'release-assets'
        emit 'release-consistency' "$REL_VERDICT" "verdict=$REL_VERDICT manifest=$REL_S_MANIFEST_STATUS ($REL_S_MANIFEST_DETAIL)" 'Fix docs/releases/<version>.json and re-run pk:doctor --release'
        return 0
    fi

    local mfile="$kit_root/$REL_MANIFEST_PATH"
    local m_version m_tag m_commit m_status m_repo m_asset_path m_asset_size m_asset_sha256
    m_version="$(json_get_str "$mfile" 'version')"
    m_tag="$(json_get_str "$mfile" 'tag')"
    m_commit="$(json_get_str "$mfile" 'commit_sha' | tr '[:upper:]' '[:lower:]')"
    m_status="$(json_get_str "$mfile" 'status')"
    m_repo="$(json_get_str "$mfile" 'repository')"
    m_asset_path="$(json_get_str "$mfile" 'asset_path')"
    m_asset_size="$(json_get_str "$mfile" 'asset_size_bytes')"
    m_asset_sha256="$(json_get_str "$mfile" 'asset_sha256' | tr '[:upper:]' '[:lower:]')"

    # Issue #898: report waived gates distinctly. A waiver is never a passing
    # gate: it appears as WAIVED with its defer target and never contributes
    # to any passed-gate count or an "all gates passed" claim.
    local w_gate w_defer
    while IFS=$'\t' read -r w_gate w_defer _; do
        [[ -z "$w_gate" ]] && continue
        REL_WAIVERS_COUNT=$((REL_WAIVERS_COUNT + 1))
        REL_WAIVERS_GATES="${REL_WAIVERS_GATES:+$REL_WAIVERS_GATES,}$w_gate"
        REL_WAIVERS_DEFER="${REL_WAIVERS_DEFER:+$REL_WAIVERS_DEFER,}$w_defer"
    done <<< "$(json_get_waivers "$mfile")"
    if (( REL_WAIVERS_COUNT > 0 )); then
        REL_WAIVERS_STATUS="WAIVED"
        REL_WAIVERS_DETAIL="waived=$REL_WAIVERS_COUNT gates=$REL_WAIVERS_GATES deferred_to=$REL_WAIVERS_DEFER (waived gates are not passed)"
        emit 'release-waivers' 'WAIVED' "$REL_WAIVERS_DETAIL" 'Record the deferred verification evidence before the defer target; never report waived gates as passed'
    fi

    # Surface 2: package_version
    PKG_SOURCE=""
    PKG_VERSION=""
    REL_S_PKG_EXPECTED="$m_version"
    if read_package_version && [[ -n "$PKG_VERSION" ]]; then
        REL_S_PKG_ACTUAL="$PKG_VERSION"
        if [[ -z "$m_version" ]]; then
            REL_S_PKG_STATUS="INCOMPLETE"
            REL_S_PKG_DETAIL="manifest version is empty ($PKG_SOURCE has $PKG_VERSION)"
        elif [[ "$PKG_VERSION" == "$m_version" ]]; then
            REL_S_PKG_STATUS="MATCH"
            REL_S_PKG_DETAIL="$PKG_SOURCE version $PKG_VERSION matches manifest"
        else
            REL_S_PKG_STATUS="STALE"
            REL_S_PKG_DETAIL="$PKG_SOURCE version $PKG_VERSION != manifest version $m_version"
        fi
    else
        REL_S_PKG_STATUS="INCOMPLETE"
        REL_S_PKG_ACTUAL=""
        if [[ -n "$PKG_SOURCE" ]]; then
            REL_S_PKG_DETAIL="$PKG_SOURCE has no readable version field"
        else
            REL_S_PKG_DETAIL="no package version found (checked package.json, pyproject.toml, Cargo.toml, VERSION)"
        fi
    fi

    local local_stage_status="incomplete"
    if [[ "$REL_S_MANIFEST_STATUS" == "STALE" || "$REL_S_PKG_STATUS" == "STALE" ]]; then
        local_stage_status="stale"
    elif [[ "$REL_S_MANIFEST_STATUS" == "MATCH" && "$REL_S_PKG_STATUS" == "MATCH" ]]; then
        local_stage_status="match"
    fi
    rel_stage_finish 'release-local' "$local_stage_status"

    # Surface 3: git_tag
    rel_stage_start
    local local_tag="" tag_commit=""
    REL_S_TAG_EXPECTED="$m_tag"
    if [[ -z "$m_tag" ]]; then
        REL_S_TAG_STATUS="INCOMPLETE"
        REL_S_TAG_ACTUAL=""
        REL_S_TAG_DETAIL="manifest tag is empty (status=$m_status)"
    elif ! command -v git >/dev/null 2>&1 || ! git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-parse --git-dir >/dev/null 2>&1; then
        REL_S_TAG_STATUS="INCOMPLETE"
        REL_S_TAG_ACTUAL=""
        REL_S_TAG_DETAIL="not a git repository; cannot verify local tag"
    else
        local_tag="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false tag -l 'v[0-9]*' --sort=-v:refname 2>/dev/null | head -n 1 || true)"
        if [[ -z "$local_tag" ]]; then
            local_tag="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false describe --tags --abbrev=0 2>/dev/null || true)"
        fi
        REL_S_TAG_ACTUAL="$local_tag"
        if [[ -z "$local_tag" ]]; then
            REL_S_TAG_STATUS="INCOMPLETE"
            REL_S_TAG_DETAIL="no local git tag found"
        elif [[ "$local_tag" != "$m_tag" ]]; then
            REL_S_TAG_STATUS="STALE"
            REL_S_TAG_DETAIL="latest local tag $local_tag != manifest tag $m_tag"
        else
            tag_commit="$(git -C "$kit_root" --no-optional-locks -c core.fsmonitor=false rev-list -n 1 "$local_tag" 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
            if [[ -n "$m_commit" && -n "$tag_commit" && "$tag_commit" != "$m_commit" ]]; then
                REL_S_TAG_STATUS="STALE"
                REL_S_TAG_DETAIL="local tag $local_tag points to $tag_commit, manifest commit_sha is $m_commit"
            else
                REL_S_TAG_STATUS="MATCH"
                REL_S_TAG_DETAIL="latest local tag $local_tag matches manifest tag and commit"
            fi
        fi
    fi

    rel_stage_finish 'release-tag' "$(rel_status_for_surface "$REL_S_TAG_STATUS")"

    # Surface 4: github_release (read-only via gh; fail-closed UNAVAILABLE)
    rel_stage_start
    local gh_cmd="${PK_DOCTOR_GH_CMD:-gh}"
    local gh_tag="" gh_asset_digest="" gh_asset_size="" gh_asset_found="0"
    local gh_parsed="" gh_parse_status=""
    local asset_name=""
    if [[ -n "$m_asset_path" ]]; then
        asset_name="$(basename -- "$m_asset_path")"
    fi
    REL_S_GH_EXPECTED="$m_tag"
    if [[ "$offline_mode" -eq 1 ]]; then
        REL_S_GH_STATUS="SKIP(network)"
        REL_S_GH_ACTUAL=""
        REL_S_GH_DETAIL="offline mode (--offline or PK_DOCTOR_OFFLINE=1); GitHub release and tag skipped and unverified"
    elif [[ ! -x "$gh_cmd" ]] && ! command -v "$gh_cmd" >/dev/null 2>&1; then
        REL_S_GH_STATUS="UNAVAILABLE"
        REL_S_GH_ACTUAL=""
        REL_S_GH_DETAIL="gh CLI unavailable; GitHub release unverified"
    elif [[ -z "$m_repo" ]]; then
        REL_S_GH_STATUS="INCOMPLETE"
        REL_S_GH_ACTUAL=""
        REL_S_GH_DETAIL="manifest repository is empty"
    else
        gh_api_get "$gh_cmd" "repos/$m_repo/releases/latest"
        if [[ "$GH_API_RC" -ne 0 ]]; then
            if gh_is_not_found_err "$GH_API_ERR"; then
                REL_S_GH_STATUS="INCOMPLETE"
                REL_S_GH_ACTUAL=""
                REL_S_GH_DETAIL="no GitHub release found for $m_repo"
            else
                REL_S_GH_STATUS="UNAVAILABLE"
                REL_S_GH_ACTUAL=""
                REL_S_GH_DETAIL="GitHub API unreachable or gh unauthenticated${GH_API_ERR:+ ($GH_API_ERR)}"
            fi
        elif [[ -z "${GH_API_OUT//[[:space:]]/}" ]]; then
            REL_S_GH_STATUS="UNAVAILABLE"
            REL_S_GH_ACTUAL=""
            REL_S_GH_DETAIL="gh api returned empty response for releases/latest"
        else
            gh_parsed="$(printf '%s' "$GH_API_OUT" | json_parse_gh_release "$asset_name")"
            gh_parse_status="$(printf '%s\n' "$gh_parsed" | sed -n '1p')"
            gh_tag="$(printf '%s\n' "$gh_parsed" | sed -n '2p')"
            gh_asset_digest="$(printf '%s\n' "$gh_parsed" | sed -n '4p')"
            gh_asset_size="$(printf '%s\n' "$gh_parsed" | sed -n '5p')"
            gh_asset_found="$(printf '%s\n' "$gh_parsed" | sed -n '6p')"
            REL_S_GH_ACTUAL="$gh_tag"
            if [[ "$gh_parse_status" != "OK" ]]; then
                REL_S_GH_STATUS="UNAVAILABLE"
                REL_S_GH_ACTUAL=""
                REL_S_GH_DETAIL="gh api returned unparseable JSON for releases/latest (stage=release-github)"
            elif [[ -z "$gh_tag" ]]; then
                REL_S_GH_STATUS="INCOMPLETE"
                REL_S_GH_DETAIL="GitHub release response missing tag_name"
            elif [[ -z "$m_tag" ]]; then
                REL_S_GH_STATUS="INCOMPLETE"
                REL_S_GH_DETAIL="manifest tag is empty (GitHub latest is $gh_tag)"
            elif [[ "$gh_tag" != "$m_tag" ]]; then
                REL_S_GH_STATUS="STALE"
                REL_S_GH_DETAIL="GitHub latest release tag $gh_tag != manifest tag $m_tag"
            else
                # Verify the actual remote Git tag commit via read-only Git References API
                # (do not treat releases/latest target_commitish as proof of tag target).
                local obj_parsed="" obj_status="" obj_type="" obj_sha=""
                local hops=0 max_hops=5 deref_fail=0 resolved_sha=""
                gh_api_get "$gh_cmd" "repos/$m_repo/git/ref/tags/$m_tag"
                if [[ "$GH_API_RC" -ne 0 ]]; then
                    if gh_is_not_found_err "$GH_API_ERR"; then
                        REL_S_GH_STATUS="INCOMPLETE"
                        REL_S_GH_DETAIL="remote GitHub tag ref $m_tag not found on $m_repo"
                    else
                        REL_S_GH_STATUS="UNAVAILABLE"
                        REL_S_GH_DETAIL="GitHub API unreachable or gh unauthenticated while reading tag ref $m_tag${GH_API_ERR:+ ($GH_API_ERR)}"
                    fi
                elif [[ -z "${GH_API_OUT//[[:space:]]/}" ]]; then
                    REL_S_GH_STATUS="UNAVAILABLE"
                    REL_S_GH_DETAIL="gh api returned empty response for git/ref/tags/$m_tag"
                else
                    obj_parsed="$(printf '%s' "$GH_API_OUT" | json_parse_git_object)"
                    obj_status="$(printf '%s\n' "$obj_parsed" | sed -n '1p')"
                    obj_type="$(printf '%s\n' "$obj_parsed" | sed -n '2p' | tr -d '[:space:]')"
                    obj_sha="$(printf '%s\n' "$obj_parsed" | sed -n '3p' | tr -d '[:space:]')"
                    if [[ "$obj_status" == "INVALID_JSON" ]]; then
                        REL_S_GH_STATUS="UNAVAILABLE"
                        REL_S_GH_DETAIL="gh api returned unparseable JSON for git/ref/tags/$m_tag (stage=release-github)"
                    elif [[ "$obj_status" != "OK" ]]; then
                        REL_S_GH_STATUS="INCOMPLETE"
                        REL_S_GH_DETAIL="remote GitHub tag ref $m_tag returned unresolvable object"
                    else
                        while [[ "$obj_type" == "tag" && "$hops" -lt "$max_hops" ]]; do
                            if [[ ! "$obj_sha" =~ ^[0-9a-fA-F]{40}([0-9a-fA-F]{24})?$ ]]; then
                                REL_S_GH_STATUS="INCOMPLETE"
                                REL_S_GH_DETAIL="remote GitHub tag $m_tag has invalid tag object SHA '$obj_sha'"
                                deref_fail=1
                                break
                            fi
                            gh_api_get "$gh_cmd" "repos/$m_repo/git/tags/$obj_sha"
                            if [[ "$GH_API_RC" -ne 0 ]]; then
                                if gh_is_not_found_err "$GH_API_ERR"; then
                                    REL_S_GH_STATUS="INCOMPLETE"
                                    REL_S_GH_DETAIL="remote GitHub annotated tag object $obj_sha not found for $m_tag"
                                else
                                    REL_S_GH_STATUS="UNAVAILABLE"
                                    REL_S_GH_DETAIL="GitHub API unreachable or gh unauthenticated while dereferencing tag $m_tag ($obj_sha)${GH_API_ERR:+ ($GH_API_ERR)}"
                                fi
                                deref_fail=1
                                break
                            fi
                            if [[ -z "${GH_API_OUT//[[:space:]]/}" ]]; then
                                REL_S_GH_STATUS="UNAVAILABLE"
                                REL_S_GH_DETAIL="gh api returned empty response for git/tags/$obj_sha"
                                deref_fail=1
                                break
                            fi
                            obj_parsed="$(printf '%s' "$GH_API_OUT" | json_parse_git_object)"
                            obj_status="$(printf '%s\n' "$obj_parsed" | sed -n '1p')"
                            obj_type="$(printf '%s\n' "$obj_parsed" | sed -n '2p' | tr -d '[:space:]')"
                            obj_sha="$(printf '%s\n' "$obj_parsed" | sed -n '3p' | tr -d '[:space:]')"
                            if [[ "$obj_status" == "INVALID_JSON" ]]; then
                                REL_S_GH_STATUS="UNAVAILABLE"
                                REL_S_GH_DETAIL="gh api returned unparseable JSON for git/tags/$obj_sha (stage=release-github)"
                                deref_fail=1
                                break
                            fi
                            if [[ "$obj_status" != "OK" ]]; then
                                REL_S_GH_STATUS="INCOMPLETE"
                                REL_S_GH_DETAIL="remote GitHub tag object $obj_sha returned unresolvable object"
                                deref_fail=1
                                break
                            fi
                            hops=$((hops + 1))
                        done
                        if [[ "$deref_fail" -eq 0 ]]; then
                            if [[ "$obj_type" != "commit" || ! "$obj_sha" =~ ^[0-9a-fA-F]{40}([0-9a-fA-F]{24})?$ ]]; then
                                REL_S_GH_STATUS="INCOMPLETE"
                                REL_S_GH_DETAIL="remote GitHub tag $m_tag did not resolve to a commit object (type=${obj_type:-unknown}, hops=$hops)"
                            else
                                resolved_sha="$(printf '%s' "$obj_sha" | tr '[:upper:]' '[:lower:]')"
                                if [[ -n "$m_commit" && "$resolved_sha" != "$m_commit" ]]; then
                                    REL_S_GH_STATUS="STALE"
                                    REL_S_GH_EXPECTED="$m_tag@$m_commit"
                                    REL_S_GH_ACTUAL="$gh_tag@$resolved_sha"
                                    REL_S_GH_DETAIL="GitHub remote tag $gh_tag resolves to commit $resolved_sha != manifest commit_sha $m_commit"
                                else
                                    REL_S_GH_STATUS="MATCH"
                                    if [[ -n "$m_commit" ]]; then
                                        REL_S_GH_EXPECTED="$m_tag@$m_commit"
                                    fi
                                    REL_S_GH_ACTUAL="$gh_tag@$resolved_sha"
                                    REL_S_GH_DETAIL="GitHub latest release $gh_tag resolves to commit $resolved_sha matching manifest"
                                fi
                            fi
                        fi
                    fi
                fi
            fi
        fi
    fi

    rel_stage_finish 'release-github' "$(rel_status_for_surface "$REL_S_GH_STATUS")"

    # Surface 5: asset_hash
    rel_stage_start
    local gh_asset_sha="" local_sha="" local_size="" asset_stale="" asset_verified="" asset_actual=""
    REL_S_ASSET_EXPECTED="$m_asset_sha256"
    if [[ -z "$m_asset_sha256" ]]; then
        REL_S_ASSET_STATUS="INCOMPLETE"
        REL_S_ASSET_ACTUAL=""
        REL_S_ASSET_DETAIL="manifest asset_sha256 is empty (status=$m_status)"
    else
        if [[ -n "$gh_asset_digest" ]]; then
            gh_asset_sha="${gh_asset_digest#sha256:}"
            gh_asset_sha="$(printf '%s' "$gh_asset_sha" | tr '[:upper:]' '[:lower:]')"
        fi
        if [[ -n "$m_asset_path" ]] && is_safe_rel_path "$m_asset_path" &&
            [[ -f "$kit_root/$m_asset_path" && ! -L "$kit_root/$m_asset_path" ]] &&
            host_path_resolves_in_root "$kit_root/$m_asset_path"; then
            local_sha="$(file_sha256 "$kit_root/$m_asset_path")"
            local_size="$(wc -c < "$kit_root/$m_asset_path" 2>/dev/null | tr -d '[:space:]' || true)"
        fi
        if [[ -n "$gh_asset_sha" ]]; then
            asset_actual="$gh_asset_sha"
            if [[ "$gh_asset_sha" != "$m_asset_sha256" ]]; then
                asset_stale="GitHub asset digest $gh_asset_sha != manifest asset_sha256 $m_asset_sha256"
            elif [[ -n "$m_asset_size" && -n "$gh_asset_size" && "$gh_asset_size" != "$m_asset_size" ]]; then
                asset_stale="GitHub asset size $gh_asset_size != manifest asset_size_bytes $m_asset_size"
            else
                asset_verified="github"
            fi
        elif [[ "$gh_asset_found" == "1" && -n "$m_asset_size" && -n "$gh_asset_size" && "$gh_asset_size" != "$m_asset_size" ]]; then
            asset_stale="GitHub asset size $gh_asset_size != manifest asset_size_bytes $m_asset_size"
        fi
        if [[ -n "$local_sha" ]]; then
            [[ -n "$asset_actual" ]] || asset_actual="$local_sha"
            if [[ "$local_sha" != "$m_asset_sha256" ]]; then
                asset_actual="$local_sha"
                asset_stale="${asset_stale:+$asset_stale; }local asset $m_asset_path sha256 $local_sha != manifest asset_sha256 $m_asset_sha256"
            elif [[ -n "$m_asset_size" && -n "$local_size" && "$local_size" != "$m_asset_size" ]]; then
                asset_stale="${asset_stale:+$asset_stale; }local asset $m_asset_path size $local_size != manifest asset_size_bytes $m_asset_size"
            else
                asset_verified="${asset_verified:+$asset_verified+}local"
            fi
        fi
        REL_S_ASSET_ACTUAL="$asset_actual"
        if [[ -n "$asset_stale" ]]; then
            REL_S_ASSET_STATUS="STALE"
            REL_S_ASSET_DETAIL="$asset_stale"
        elif [[ -n "$asset_verified" ]]; then
            REL_S_ASSET_STATUS="MATCH"
            REL_S_ASSET_DETAIL="asset_sha256 verified ($asset_verified)"
        elif [[ "$offline_mode" -eq 1 ]]; then
            REL_S_ASSET_STATUS="SKIP(network)"
            REL_S_ASSET_DETAIL="GitHub asset digest skipped (offline) and local asset ${m_asset_path:-<none>} not present; asset hash unverified"
        elif [[ "$REL_S_GH_STATUS" == "UNAVAILABLE" ]]; then
            REL_S_ASSET_STATUS="UNAVAILABLE"
            REL_S_ASSET_DETAIL="GitHub unavailable and local asset ${m_asset_path:-<none>} not present"
        else
            REL_S_ASSET_STATUS="INCOMPLETE"
            REL_S_ASSET_DETAIL="no GitHub asset digest and local asset ${m_asset_path:-<none>} not present"
        fi
    fi

    rel_stage_finish 'release-assets' "$(rel_status_for_surface "$REL_S_ASSET_STATUS")"

    # Precedence: STALE > UNAVAILABLE > INCOMPLETE > MATCH. An offline run can
    # never certify: a clean local result degrades to INCOMPLETE (exit 1).
    local st has_stale=0 has_unavail=0 has_incomp=0
    for st in "$REL_S_MANIFEST_STATUS" "$REL_S_PKG_STATUS" "$REL_S_TAG_STATUS" "$REL_S_GH_STATUS" "$REL_S_ASSET_STATUS"; do
        case "$st" in
            STALE) has_stale=1 ;;
            UNAVAILABLE) has_unavail=1 ;;
            INCOMPLETE) has_incomp=1 ;;
        esac
    done
    if [[ "$has_stale" -eq 1 ]]; then
        REL_VERDICT="STALE"
    elif [[ "$has_unavail" -eq 1 ]]; then
        REL_VERDICT="UNAVAILABLE"
    elif [[ "$has_incomp" -eq 1 ]]; then
        REL_VERDICT="INCOMPLETE"
    elif [[ "$offline_mode" -eq 1 ]]; then
        REL_VERDICT="INCOMPLETE"
    else
        REL_VERDICT="MATCH"
    fi

    local reasons="" rel_detail rel_remediation
    if [[ "$REL_S_MANIFEST_STATUS" != "MATCH" ]]; then reasons="${reasons:+$reasons; }manifest: $REL_S_MANIFEST_DETAIL"; fi
    if [[ "$REL_S_PKG_STATUS" != "MATCH" ]]; then reasons="${reasons:+$reasons; }package_version: $REL_S_PKG_DETAIL"; fi
    if [[ "$REL_S_TAG_STATUS" != "MATCH" ]]; then reasons="${reasons:+$reasons; }git_tag: $REL_S_TAG_DETAIL"; fi
    if [[ "$REL_S_GH_STATUS" != "MATCH" ]]; then reasons="${reasons:+$reasons; }github_release: $REL_S_GH_DETAIL"; fi
    if [[ "$REL_S_ASSET_STATUS" != "MATCH" ]]; then reasons="${reasons:+$reasons; }asset_hash: $REL_S_ASSET_DETAIL"; fi

    rel_detail="verdict=$REL_VERDICT manifest=$REL_S_MANIFEST_STATUS package_version=$REL_S_PKG_STATUS git_tag=$REL_S_TAG_STATUS github_release=$REL_S_GH_STATUS asset_hash=$REL_S_ASSET_STATUS"
    if [[ "$offline_mode" -eq 1 ]]; then
        rel_detail="$rel_detail offline=1"
    fi
    if (( REL_WAIVERS_COUNT > 0 )); then
        rel_detail="$rel_detail waived=$REL_WAIVERS_COUNT not_passed=$REL_WAIVERS_GATES"
    fi
    if [[ -n "$reasons" ]]; then
        rel_detail="$rel_detail ($reasons)"
    fi
    case "$REL_VERDICT" in
        MATCH)
            rel_remediation="-"
            ;;
        STALE)
            rel_remediation="Reconcile disagreeing release surfaces against $REL_MANIFEST_PATH and re-run pk:doctor --release"
            ;;
        UNAVAILABLE)
            rel_remediation="Ensure network access and an authenticated gh CLI, then re-run pk:doctor --release"
            ;;
        *)
            if [[ "$offline_mode" -eq 1 ]]; then
                rel_remediation="Local surfaces checked with GitHub skipped; re-run pk:doctor --release without --offline (network plus authenticated gh) to certify"
            else
                rel_remediation="Provide the missing release manifest, package version, local tag, or asset evidence and re-run pk:doctor --release"
            fi
            ;;
    esac
    emit 'release-consistency' "$REL_VERDICT" "$rel_detail" "$rel_remediation"
    return 0
}

if [[ "$release" -eq 1 ]]; then
    check_release_consistency
fi

if [[ "$fail" -ne 0 ]]; then
    finish_run 1
fi
finish_run 0
