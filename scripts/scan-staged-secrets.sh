#!/usr/bin/env bash
set -euo pipefail

repo_root=${1:-.}
awk_bin=${PROMPTKIT_AWK:-awk}

if ! command -v "$awk_bin" >/dev/null 2>&1; then
    printf '%s\n' 'Staged secret scan could not run: AWK is unavailable.' >&2
    exit 2
fi

script_dir=$(builtin cd -- "$(dirname -- "$0")" && pwd -P) || {
    printf '%s\n' 'Staged secret scan could not resolve its script directory; stop before committing.' >&2
    exit 2
}

# Narrative-surface detectors and their allowlist are externalized data files
# modeled on scripts/harness-security-*.txt. A missing or unreadable file fails
# the scan closed (exit 2) exactly like check-harness-security.sh, so a
# half-installed kit cannot silently downgrade into a clean bill of health.
narrative_rules="$script_dir/narrative-surface-rules.txt"
narrative_paths="$script_dir/narrative-surface-paths.txt"
narrative_rules_extra=${PROMPTKIT_NARRATIVE_RULES_EXTRA:-}
narrative_paths_extra=${PROMPTKIT_NARRATIVE_PATHS_EXTRA:-}
if [[ ! -r "$narrative_rules" || ! -r "$narrative_paths" ]]; then
    printf '%s\n' 'Staged secret scan could not read its narrative-surface rules; stop before committing.' >&2
    exit 2
fi
if [[ -n "$narrative_rules_extra" && ! -r "$narrative_rules_extra" ]]; then
    printf '%s\n' 'Staged secret scan could not read its narrative-surface rules extension; stop before committing.' >&2
    exit 2
fi
if [[ -n "$narrative_paths_extra" && ! -r "$narrative_paths_extra" ]]; then
    printf '%s\n' 'Staged secret scan could not read its narrative-surface allowlist extension; stop before committing.' >&2
    exit 2
fi

# Strict row validation, fail closed, mirroring scripts/check-checkpoint-ignore.sh:
# a malformed row aborts before any diff is read, so a typo cannot silently narrow
# detector coverage. Exactly two pipes for rules (NAME|regex|severity), one for
# allowlist rows (glob|allow), with every field non-empty. A regex containing `|`
# therefore fails closed instead of being silently truncated at the separator.
validate_narrative_rules() {
    local table=$1 line name regex severity
    while IFS= read -r line || [[ -n "$line" ]]; do
        line=${line%$'\r'}
        [[ -n "$line" ]] || continue
        [[ "$line" == '#'* ]] && continue
        name=${line%%|*}
        regex=${line#*|}
        regex=${regex%%|*}
        severity=${line##*|}
        if [[ "${line//[!|]/}" != '||' || -z "$name" || -z "$regex" || -z "$severity" ]]; then
            printf '%s\n' 'Staged secret scan found a malformed narrative-surface rules row; stop before committing.' >&2
            exit 2
        fi
    done <"$table"
}

validate_narrative_paths() {
    local table=$1 line glob kind
    while IFS= read -r line || [[ -n "$line" ]]; do
        line=${line%$'\r'}
        [[ -n "$line" ]] || continue
        [[ "$line" == '#'* ]] && continue
        glob=${line%%|*}
        kind=${line#*|}
        if [[ "${line//[!|]/}" != '|' || -z "$glob" || "$kind" != allow ]]; then
            printf '%s\n' 'Staged secret scan found a malformed narrative-surface allowlist row; stop before committing.' >&2
            exit 2
        fi
    done <"$table"
}

validate_narrative_rules "$narrative_rules"
validate_narrative_paths "$narrative_paths"
if [[ -n "$narrative_rules_extra" ]]; then
    validate_narrative_rules "$narrative_rules_extra"
fi
if [[ -n "$narrative_paths_extra" ]]; then
    validate_narrative_paths "$narrative_paths_extra"
fi

paths_file=$(mktemp "${TMPDIR:-/tmp}/promptkit-staged-paths.XXXXXX" 2>/dev/null) || {
    printf '%s\n' 'Staged secret scan could not create its private path list.' >&2
    exit 2
}
# Bundle extraction needs a private directory of its own; both temporaries are
# removed on every exit path, including the fail-closed ones.
bundle_tmp=''
cleanup_scan() {
    rm -f -- "$paths_file" 2>/dev/null
    if [[ -n "$bundle_tmp" && -d "$bundle_tmp" ]]; then
        rm -rf -- "$bundle_tmp" 2>/dev/null
    fi
}
trap cleanup_scan EXIT

escape_redacted_path() {
    local safe_path=$1 match pattern
    local password_pattern="password[[:space:]]*[:=][[:space:]]*[\"'][^\"']+[\"']"
    local password_unquoted_pattern="password[[:space:]]*[:=][[:space:]]*[^[:space:]/\\\\]+"
    local -a sensitive_patterns=(
        'BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY'
        'AKIA[0-9A-Z]+'
        'ghp_[A-Za-z0-9]+'
        'github_pat_[A-Za-z0-9_]+'
        'sk_live_[0-9a-zA-Z]+'
        'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'
    )
    sensitive_patterns+=("$password_pattern" "$password_unquoted_pattern")
    # Extended issuer prefixes (kept in detection parity with the awk block);
    # specific prefixes precede the generic sk- form so family tokens redact whole.
    sensitive_patterns+=(
        'gho_[A-Za-z0-9]+'
        'ghu_[A-Za-z0-9]+'
        'ghs_[A-Za-z0-9]+'
        'ghr_[A-Za-z0-9]+'
        'xox[baprs]-[A-Za-z0-9-]+'
        'AIza[0-9A-Za-z_-]+'
        'sk-proj-[A-Za-z0-9_-]{20,}'
        'sk-ant-[A-Za-z0-9_-]{20,}'
        'npm_[A-Za-z0-9]{30,}'
        'sk_test_[A-Za-z0-9]{24,}'
        'rk_live_[A-Za-z0-9]{24,}'
        'sk-[A-Za-z0-9]{48,}'
    )

    for pattern in "${sensitive_patterns[@]}"; do
        while [[ $safe_path =~ $pattern ]]; do
            match=${BASH_REMATCH[0]}
            safe_path=${safe_path//"$match"/REDACTED}
        done
    done

    printf '%q' "$safe_path"
}

# A staged path is exempt from narrative-surface detection only when an `allow`
# glob in the allowlist matches it; secret detection still runs on every path.
is_narrative_allowed() {
    local candidate=$1 glob kind
    for table in "$narrative_paths" "$narrative_paths_extra"; do
        [[ -n "$table" ]] || continue
        while IFS='|' read -r glob kind; do
            [[ -n "$glob" ]] || continue
            [[ "$glob" == '#'* ]] && continue
            [[ "$kind" == allow ]] || continue
            # shellcheck disable=SC2254
            case "$candidate" in
                $glob) return 0 ;;
            esac
        done <"$table"
    done
    return 1
}

# Published conformance captures carry their seeded fixture as a git bundle.
# Git classifies those blobs as binary, so the ordinary staged-diff scan cannot
# read them; a binary diff used to stop the whole scan. A bundle under the
# published evidence directory is instead verified, unpacked, and scanned as a
# tree of staged additions by this same scanner (one nested invocation, so the
# detector set, redaction, narrative rules and exit tiers cannot drift). Every
# other binary diff still fails closed, and a bundle that does not verify, does
# not unpack, or carries a credential fails exactly like a hand-staged blob.
is_conformance_bundle() {
    case "$1" in
        docs/internal/host-conformance/*/repository.bundle) return 0 ;;
    esac
    return 1
}

scan_conformance_bundle() {
    local path=$1 label=$2 tree bundle_file status output out_line first_ref
    bundle_tmp=$(mktemp -d "${TMPDIR:-/tmp}/promptkit-bundle-scan.XXXXXX" 2>/dev/null) || {
        printf '%s\n' 'Staged secret scan could not create its private bundle directory; stop before committing.' >&2
        exit 2
    }
    bundle_file="$bundle_tmp/repository.bundle"
    if ! git --literal-pathspecs -C "$repo_root" cat-file blob ":$path" >"$bundle_file" 2>/dev/null; then
        printf '%s\n' 'Staged secret scan could not read a staged conformance bundle; stop before committing.' >&2
        exit 2
    fi
    # Verify inside an empty repository so the check proves the bundle is
    # self-contained instead of borrowing objects from the scanned checkout.
    mkdir -p -- "$bundle_tmp/verify"
    if ! git init -q --bare "$bundle_tmp/verify" >/dev/null 2>&1 ||
        ! git -C "$bundle_tmp/verify" bundle verify "$bundle_file" >/dev/null 2>&1; then
        printf '%s\n' 'Staged secret scan could not verify a staged conformance bundle; stop before committing.' >&2
        exit 2
    fi
    tree="$bundle_tmp/tree"
    if ! git clone -q --no-checkout -- "$bundle_file" "$tree" >/dev/null 2>&1; then
        printf '%s\n' 'Staged secret scan could not unpack a staged conformance bundle; stop before committing.' >&2
        exit 2
    fi
    if ! git --literal-pathspecs -C "$tree" rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
        first_ref=$(git --literal-pathspecs -C "$tree" for-each-ref --format='%(refname)' refs/remotes/origin 2>/dev/null | head -n 1)
        if [[ -z "$first_ref" ]] ||
            ! git --literal-pathspecs -C "$tree" checkout -q --detach "$first_ref" >/dev/null 2>&1; then
            printf '%s\n' 'Staged secret scan could not check out a staged conformance bundle; stop before committing.' >&2
            exit 2
        fi
    elif ! git --literal-pathspecs -C "$tree" checkout -q --detach HEAD >/dev/null 2>&1; then
        printf '%s\n' 'Staged secret scan could not check out a staged conformance bundle; stop before committing.' >&2
        exit 2
    fi
    # The unpacked tree is copied into a fresh repository with no history, so
    # every file in it is a staged addition and the nested run inspects it with
    # the same added-line detectors as any other commit. Copying instead of
    # reusing the clone keeps the fixture's own history out of the scan: that
    # history mirrors an already-reviewed fixture repository.
    scanroot="$bundle_tmp/scan"
    if ! mkdir -p -- "$scanroot" >/dev/null 2>&1 ||
        ! ( cd "$tree" && tar -cf - --exclude=.git . ) 2>/dev/null | ( cd "$scanroot" && tar -xf - ) 2>/dev/null ||
        ! git -C "$scanroot" init -q >/dev/null 2>&1 ||
        ! git --literal-pathspecs -C "$scanroot" add -A -f . >/dev/null 2>&1; then
        printf '%s\n' 'Staged secret scan could not stage a staged conformance bundle; stop before committing.' >&2
        exit 2
    fi
    status=0
    # The guard makes a bundle nested inside a bundle fall back to the
    # fail-closed binary diagnostic instead of unpacking recursively.
    output=$(PROMPTKIT_SCAN_BUNDLE_UNPACK=1 bash "$script_dir/scan-staged-secrets.sh" "$scanroot" 2>&1) || status=$?
    while IFS= read -r out_line; do
        [[ -n "$out_line" ]] || continue
        printf '%s: %s\n' "$label" "$out_line"
    done <<< "$output"
    case "$status" in
        0) ;;
        1) scan_found=1 ;;
        3) narrative_found=1 ;;
        *)
            printf '%s\n' 'Staged secret scan could not inspect a staged conformance bundle; stop before committing.' >&2
            exit 2
            ;;
    esac
    rm -rf -- "$bundle_tmp" 2>/dev/null
    bundle_tmp=''
}

if ! git --literal-pathspecs -C "$repo_root" diff --cached --name-only --diff-filter=ACMRT -z >"$paths_file" 2>/dev/null; then
    printf '%s\n' 'Staged secret scan could not enumerate staged paths; stop before committing.' >&2
    exit 2
fi

scan_found=0
narrative_found=0
while IFS= read -r -d '' path; do
    if [[ -z ${PROMPTKIT_SCAN_BUNDLE_UNPACK:-} ]] && is_conformance_bundle "$path"; then
        scan_conformance_bundle "$path" "$(escape_redacted_path "$path")"
        continue
    fi
    if ! staged_diff=$(git --literal-pathspecs -C "$repo_root" diff --cached --no-ext-diff --no-textconv --unified=0 -- "$path" 2>/dev/null); then
        printf '%s\n' 'Staged secret scan could not read a staged diff; stop before committing.' >&2
        exit 2
    fi

    while IFS= read -r diff_line; do
        case "$diff_line" in
            'Binary files '*" differ"|'GIT binary patch')
                printf '%s\n' 'Staged secret scan could not inspect a binary diff; stop before committing.' >&2
                exit 2
                ;;
        esac
    done <<< "$staged_diff"

    if is_narrative_allowed "$path"; then
        skip_narrative=1
    else
        skip_narrative=0
    fi

    if ! detections=$(
        printf '%s\n' "$staged_diff" |
            "$awk_bin" -v q="'" -v rules_file="$narrative_rules" \
                -v rules_extra="$narrative_rules_extra" -v skip_narrative="$skip_narrative" -f /dev/fd/3 3<<'AWK'
                BEGIN {
                    rule_count = 0
                    for (source_index = 0; source_index < 2; source_index++) {
                        source = (source_index == 0) ? rules_file : rules_extra
                        if (source == "") continue
                        while ((getline rule_line < source) > 0) {
                            if (rule_line == "" || rule_line ~ /^#/) continue
                            first = index(rule_line, "|")
                            if (first == 0) continue
                            remainder = substr(rule_line, first + 1)
                            second = index(remainder, "|")
                            if (second == 0) continue
                            rule_count++
                            rule_name[rule_count] = substr(rule_line, 1, first - 1)
                            rule_regex[rule_count] = substr(remainder, 1, second - 1)
                            rule_severity[rule_count] = substr(remainder, second + 1)
                        }
                        close(source)
                    }
                }
                /^@@ / {
                    if (!match($0, /\+[0-9]+/)) {
                        exit 2
                    }
                    next_line = substr($0, RSTART + 1, RLENGTH - 1) + 0
                    in_hunk = 1
                    next
                }
                in_hunk && /^\+/ {
                    content = substr($0, 2)
                    if (content ~ /BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY/) {
                        printf "%d|private-key marker\n", next_line
                    }
                    if (content ~ /AKIA[0-9A-Z]+/) {
                        printf "%d|AWS access-key pattern\n", next_line
                    }
                    if (content ~ /ghp_[A-Za-z0-9]+/) {
                        printf "%d|GitHub token pattern\n", next_line
                    }
                    if (content ~ /github_pat_[A-Za-z0-9_]+/) {
                        printf "%d|GitHub fine-grained token pattern\n", next_line
                    }
                    if (content ~ /sk_live_[0-9a-zA-Z]+/) {
                        printf "%d|Stripe live-key pattern\n", next_line
                    }
                    if (content ~ /eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/) {
                        printf "%d|JWT-like token pattern\n", next_line
                    }
                    if (content ~ /gho_[A-Za-z0-9]+/) {
                        printf "%d|GitHub OAuth token pattern\n", next_line
                    }
                    if (content ~ /ghu_[A-Za-z0-9]+/) {
                        printf "%d|GitHub user token pattern\n", next_line
                    }
                    if (content ~ /ghs_[A-Za-z0-9]+/) {
                        printf "%d|GitHub server token pattern\n", next_line
                    }
                    if (content ~ /ghr_[A-Za-z0-9]+/) {
                        printf "%d|GitHub refresh token pattern\n", next_line
                    }
                    if (content ~ /xox[baprs]-[A-Za-z0-9-]+/) {
                        printf "%d|Slack token pattern\n", next_line
                    }
                    if (content ~ /AIza[0-9A-Za-z_-]+/) {
                        printf "%d|Google API key pattern\n", next_line
                    }
                    # Extended credential families. Intervals are avoided (mawk
                    # -W traditional rejects them): match prefix+body, gate on
                    # body length via RLENGTH. The loop mirrors the PowerShell
                    # twin when several candidates share one added line.
                    scan_work = content
                    while (match(scan_work, /sk-proj-[A-Za-z0-9_-]+/)) {
                        if (RLENGTH - 8 >= 20) {
                            printf "%d|OpenAI project-token pattern\n", next_line
                            break
                        }
                        scan_work = substr(scan_work, RSTART + RLENGTH)
                    }
                    scan_work = content
                    while (match(scan_work, /sk-ant-[A-Za-z0-9_-]+/)) {
                        if (RLENGTH - 7 >= 20) {
                            printf "%d|Anthropic API-key pattern\n", next_line
                            break
                        }
                        scan_work = substr(scan_work, RSTART + RLENGTH)
                    }
                    scan_work = content
                    while (match(scan_work, /npm_[A-Za-z0-9]+/)) {
                        if (RLENGTH - 4 >= 30) {
                            printf "%d|npm access-token pattern\n", next_line
                            break
                        }
                        scan_work = substr(scan_work, RSTART + RLENGTH)
                    }
                    scan_work = content
                    while (match(scan_work, /sk_test_[A-Za-z0-9]+/)) {
                        if (RLENGTH - 8 >= 24) {
                            printf "%d|Stripe test-key pattern\n", next_line
                            break
                        }
                        scan_work = substr(scan_work, RSTART + RLENGTH)
                    }
                    scan_work = content
                    while (match(scan_work, /rk_live_[A-Za-z0-9]+/)) {
                        if (RLENGTH - 8 >= 24) {
                            printf "%d|Stripe restricted-key pattern\n", next_line
                            break
                        }
                        scan_work = substr(scan_work, RSTART + RLENGTH)
                    }
                    scan_work = content
                    while (match(scan_work, /sk-[A-Za-z0-9]+/)) {
                        if (RLENGTH - 3 >= 48) {
                            printf "%d|OpenAI classic-key pattern\n", next_line
                            break
                        }
                        scan_work = substr(scan_work, RSTART + RLENGTH)
                    }
                    # Bare assignments with no quotes are just as exfiltrating;
                    # bracketed placeholders (e.g. <change-me>) stay silent.
                    password_hit = 0
                    password_pattern = "password[[:space:]]*[:=][[:space:]]*[\"" q "][^\"" q "]+[\"" q "]"
                    if (content ~ password_pattern) {
                        printf "%d|password-assignment pattern\n", next_line
                        password_hit = 1
                    }
                    password_bare = "password[[:space:]]*[:=][[:space:]]*[^[:space:]/\\\\\\042" q "\\042][^[:space:]]*"
                    if (match(content, password_bare)) {
                        password_val = substr(content, RSTART, RLENGTH)
                        sub(/^[^:=]*[:=][[:space:]]*/, "", password_val)
                        if (password_val !~ /^[<\[]/) {
                            printf "%d|password-assignment pattern\n", next_line
                            password_hit = 1
                        }
                    }
                    # Long opaque values beside a credential keyword. A line
                    # already reported as a password assignment is not also
                    # reported as entropy — one leak, one diagnostic.
                    entropy_pat = "(api[_-]?key|secret|token|password)[[:space:]]*[:=][[:space:]]*[\\042" q "\\042]?[-A-Za-z0-9_/+=.]+"
                    if (!password_hit && match(content, entropy_pat)) {
                        entropy_val = substr(content, RSTART, RLENGTH)
                        sub(/^[^:=]*[:=][[:space:]\042\047]*/, "", entropy_val)
                        if (length(entropy_val) >= 20 && entropy_val !~ /^[<\[]/) {
                            printf "%d|high-entropy secret-assignment pattern\n", next_line
                        }
                    }
                    if (!skip_narrative) {
                        for (rule_index = 1; rule_index <= rule_count; rule_index++) {
                            if (match(content, rule_regex[rule_index])) {
                                printf "%d|NARRATIVE|%s|%s\n", next_line, rule_name[rule_index], rule_severity[rule_index]
                            }
                        }
                    }
                    next_line++
                }
AWK
    ); then
        printf '%s\n' 'Staged secret scan failed while checking additions; stop before committing.' >&2
        exit 2
    fi

    escaped_path=$(escape_redacted_path "$path")
    while IFS='|' read -r line_number category detail severity; do
        [[ -n "$line_number" ]] || continue
        if [[ "$category" == NARRATIVE ]]; then
            printf "Narrative surface %s (%s) in staged additions: %s:%s (relativize the path to a \$HOME-relative form, or untrack the file; narrative findings are not a credential detection - policy: workflows/commit.md).\\n" \
                "$detail" "$severity" "$escaped_path" "$line_number"
            narrative_found=1
        else
            printf 'Potential %s in staged additions: %s:%s (matching content suppressed).\n' \
                "$category" "$escaped_path" "$line_number"
            scan_found=1
        fi
    done <<< "$detections"
done <"$paths_file"

# Two-tier exit: secret findings keep precedence at 1, narrative findings use the
# dedicated 3 tier, and diagnostics for both are printed above before either exit.
if ((scan_found)); then
    exit 1
fi
if ((narrative_found)); then
    exit 3
fi
