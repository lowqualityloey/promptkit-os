#!/usr/bin/env bash
# Validation Script: Verify workflow/template/protocol references, reader-facing
# markdown links and anchors, and script links.
# Run from repository root: ./.promptkit/scripts/validate-references.sh
#
# Parsing notes and documented limitations:
# - Markdown structure is parsed deterministically line by line with one awk
#   pass for headings/explicit HTML anchors (cached once for every markdown
#   target under the root) and one pass for source links/references. Backtick
#   and tilde fences (3+ markers, up to 3 leading spaces) and HTML comments are
#   excluded. Comment delimiters inside complete same-line inline code spans
#   do not start or end comment state. Same-line inline code spans (matching
#   backtick run lengths) are excluded from generic link and HTML-anchor
#   parsing; concrete .promptkit/{workflows,templates,protocols}/...md and
#   relative templates/...md reference checks still run inside inline code.
#   Cross-line inline code spans are not special-cased.
# - ATX headings (# through ######) are indexed with GitHub-style slugs:
#   lowercase, keep Unicode letters/numbers, underscore, hyphen and spaces,
#   turn spaces into hyphens, strip paired underscore emphasis delimiters while
#   preserving literal underscores in identifiers such as foo_bar and all
#   bytes inside inline code spans throughout heading cleanup, decode the
#   basic HTML entities, and allocate collision suffixes -1, -2, ... against
#   already emitted heading slugs in the same file. Setext headings and
#   Markdown reference-style links are not parsed.
# - Unicode slug handling is locale-independent: the parser runs under LC_ALL=C
#   and decodes UTF-8 bytes itself. It supports bounded Latin, Greek, Cyrillic,
#   kana, CJK and Hangul letter/number ranges with explicit case folding and a
#   fixed punctuation/symbol/emoji removal set. Unsupported codepoints or
#   invalid UTF-8 in headings are deferred per target and fail validation only
#   when a required fragment lookup cannot resolve; the diagnostic names the
#   target file and heading line. Missing native byte support still exits 2.
#   This stays Bash 3.2-safe (no associative arrays or ${var,,}) and uses no
#   new runtime dependency.
# - Explicit HTML id/name anchors are indexed exactly (case-sensitive).
#   Heading-slug and explicit-anchor fragments are matched case-sensitively
#   after percent-decoding; percent-decoding applies to fragments only.
# - Link targets checked for existence are relative local markdown links ending
#   in .md/.sh/.ps1/.mjs (plus in-page #fragments). External, root-absolute,
#   Windows-drive, placeholder (<{ $), and other-extension links are skipped.
#   Fragments on non-.md targets (for example .sh#L10) are ignored after the
#   file exists. Path existence uses host filesystem case behavior.
# - Existing historical source-directory link exemptions remain: docs/releases/,
#   docs/tasks/, docs/archive/, docs/internal/, docs/spikes/. Active sources
#   linking into historical targets are still checked, including anchors.
# - Trailing .promptkit/{templates,workflows,protocols}/ references and relative
#   templates/ references are checked on comment/fence-filtered lines with
#   inline code included for concrete references (generic Markdown links stay
#   excluded inside inline code). Trigger scanning (pk: tokens) preserves the
#   existing inline-code behavior and excludes docs/specs/ only.

set +e  # Don't exit on first error
export LC_ALL=C  # Deterministic byte parsing and locale-independent Unicode handling

# Usage: validate-references.sh [--strict] [promptkit-dir]
#   --strict  CI gate mode: exit non-zero when warnings are present. Errors always
#             exit non-zero; without --strict a warning-only tree exits 0.
STRICT_MODE=0
PROMPTKIT_DIR=""
for arg in "$@"; do
    case "$arg" in
        --strict) STRICT_MODE=1 ;;
        -h|--help)
            echo "Usage: validate-references.sh [--strict] [promptkit-dir]"
            exit 0
            ;;
        *)
            if [ -z "$PROMPTKIT_DIR" ]; then
                PROMPTKIT_DIR="$arg"
            else
                echo "Error: unknown argument: $arg" >&2
                exit 2
            fi
            ;;
    esac
done
PROMPTKIT_DIR="${PROMPTKIT_DIR:-.promptkit}"
ERROR_COUNT=0
WARNING_COUNT=0
TMP_AWK_OUT="$(mktemp "${TMPDIR:-/tmp}/pk-ref-validate.XXXXXX")" || {
    echo "❌ ERROR: cannot create temporary parser output file"
    exit 2
}
TMP_ANCHOR_INDEX="$(mktemp "${TMPDIR:-/tmp}/pk-ref-anchors.XXXXXX")" || {
    echo "❌ ERROR: cannot create temporary anchor index file"
    rm -f "$TMP_AWK_OUT"
    exit 2
}
TMP_ISSUES="$(mktemp "${TMPDIR:-/tmp}/pk-ref-issues.XXXXXX")" || {
    echo "❌ ERROR: cannot create temporary issue list file"
    rm -f "$TMP_AWK_OUT" "$TMP_ANCHOR_INDEX"
    exit 2
}
TMP_UNICODE_ISSUES="$(mktemp "${TMPDIR:-/tmp}/pk-ref-unicode.XXXXXX")" || {
    echo "❌ ERROR: cannot create temporary Unicode issue list file"
    rm -f "$TMP_AWK_OUT" "$TMP_ANCHOR_INDEX" "$TMP_ISSUES"
    exit 2
}
trap 'rm -f "$TMP_AWK_OUT" "$TMP_ANCHOR_INDEX" "$TMP_ISSUES" "$TMP_UNICODE_ISSUES"' EXIT

echo ""
echo "🔍 PromptKit OS Reference Validation"
echo ""

# Resolve paths
if [ ! -d "$PROMPTKIT_DIR" ]; then
    echo "❌ ERROR: PromptKit directory not found: $PROMPTKIT_DIR"
    exit 1
fi

PROMPTKIT_ROOT="$(cd "$PROMPTKIT_DIR" && pwd)"
ROOT_PREFIX="$PROMPTKIT_ROOT/"

# Define directories
WORKFLOWS_DIR="$PROMPTKIT_ROOT/workflows"
PROTOCOLS_DIR="$PROMPTKIT_ROOT/protocols"
TEMPLATES_DIR="$PROMPTKIT_ROOT/templates"
ACTIVITIES_DIR="$PROMPTKIT_ROOT/activities"
DOCS_DIR="$PROMPTKIT_ROOT/docs"
EXAMPLES_DIR="$PROMPTKIT_ROOT/examples"
NOTES_DIR="$PROMPTKIT_ROOT/notes"

echo "📂 Scanning directories:"
echo "   - $WORKFLOWS_DIR"
echo "   - $PROTOCOLS_DIR"
echo "   - $TEMPLATES_DIR"
echo "   - $ACTIVITIES_DIR"
echo "   - $DOCS_DIR"
echo "   - $EXAMPLES_DIR"
echo "   - $NOTES_DIR"
echo "   - $PROMPTKIT_ROOT (top level)"
echo ""

# Find all markdown source files deterministically. Content directories are
# scanned recursively; the repository root only at its top level.
ALL_MD_REL=()
while IFS= read -r rel; do
    [ -z "$rel" ] && continue
    ALL_MD_REL+=("$rel")
done < <(
    {
        for dir in "$WORKFLOWS_DIR" "$PROTOCOLS_DIR" "$TEMPLATES_DIR" "$ACTIVITIES_DIR" "$DOCS_DIR" "$EXAMPLES_DIR" "$NOTES_DIR"; do
            [ -d "$dir" ] || continue
            find "$dir" -name "*.md" -type f -print 2>/dev/null
        done
        find "$PROMPTKIT_ROOT" -maxdepth 1 -name "*.md" -type f -print 2>/dev/null
    } | while IFS= read -r abs; do
        printf '%s\n' "${abs#"$ROOT_PREFIX"}"
    done | LC_ALL=C sort -u
)

# All markdown targets under the root (used for the cached heading/anchor index,
# including historical targets that active documents link into).
ALL_TARGET_REL=()
while IFS= read -r rel; do
    [ -z "$rel" ] && continue
    ALL_TARGET_REL+=("$rel")
done < <(
    find "$PROMPTKIT_ROOT" \
        \( -name .git -o -name .worktrees -o -name node_modules \) -prune -o \
        -type f -name "*.md" -print 2>/dev/null | while IFS= read -r abs; do
            printf '%s\n' "${abs#"$ROOT_PREFIX"}"
        done | LC_ALL=C sort -u
)

echo "📄 Found ${#ALL_MD_REL[@]} markdown files to validate"
echo ""

# Anti-typo check for setup script commands
echo "🔍 Checking for setup script typos..."
TYPO_PATTERN="i"" ""nit.ps1"
TYPO_FILES=$(grep -rn "$TYPO_PATTERN" "$PROMPTKIT_ROOT" 2>/dev/null | grep -v "validate-references")
if [ -n "$TYPO_FILES" ]; then
    echo "  ❌ BROKEN: Setup typo found in repository:"
    echo "$TYPO_FILES"
    ((ERROR_COUNT++))
else
    echo "  ✅ No setup script typos found"
fi
echo ""

# Historical source exemptions. Only the generic markdown-link check is
# exempted for these source directories; targets remain indexed/validated and
# active sources linking into them are checked. No directory-wide validator
# bypass exists.
LINK_EXEMPT_DIRS="docs/releases/ docs/tasks/ docs/archive/ docs/internal/ docs/spikes/"
TRIGGER_SCAN_EXEMPT_DIRS="docs/specs/"

is_trigger_scan_exempt() {
    local rel="$1"
    local exempt
    for exempt in $TRIGGER_SCAN_EXEMPT_DIRS; do
        case "$rel" in
            "$exempt"*) return 0 ;;
        esac
    done
    return 1
}

is_link_exempt() {
    local rel="$1"
    local exempt
    for exempt in $LINK_EXEMPT_DIRS; do
        case "$rel" in
            "$exempt"*) return 0 ;;
        esac
    done
    return 1
}

# Shared deterministic Markdown parser. MODE=anchors indexes headings and
# explicit HTML id/name anchors; MODE=scan extracts mutations, references,
# triggers and links from source documents. Output fields use ASCII FS (0x1c)
# so empty fields survive shell `read`.
read -r -d '' AWK_PROGRAM <<'AWK'
BEGIN {
    OFS = "\034"
    CODE_OPEN = sprintf("%c", 1)
    CODE_CLOSE = sprintf("%c", 2)
    for (bi = 1; bi < 256; bi++) BYTE_VAL[sprintf("%c", bi)] = bi
    if (BYTE_VAL[sprintf("%c", 195)] != 195 || BYTE_VAL[sprintf("%c", 169)] != 169) {
        U_UNAVAILABLE = 1
    }
}

END {
    if (U_UNAVAILABLE) print "UNICODE_UNAVAILABLE"
}

function is_ws(c) {
    return c == " " || c == "\t" || c == "\r" || c == "\n"
}

function is_alpha(c) {
    return (c >= "A" && c <= "Z") || (c >= "a" && c <= "z")
}

function is_name_char(c) {
    return is_alpha(c) || (c >= "0" && c <= "9") || c == "-" || c == ":" || c == "_"
}

function trim(s) {
    sub(/^[ \t]+/, "", s)
    sub(/[ \t]+$/, "", s)
    return s
}

function is_fence_open(s,    i, n, spaces, ch, run, rest) {
    n = length(s)
    spaces = 0
    while (spaces < n && substr(s, spaces + 1, 1) == " ") spaces++
    if (spaces > 3 || spaces >= n) return 0
    ch = substr(s, spaces + 1, 1)
    if (ch != "`" && ch != "~") return 0
    i = spaces + 1
    run = 0
    while (substr(s, i + run, 1) == ch) run++
    if (run < 3) return 0
    if (ch == "`") {
        rest = substr(s, i + run)
        if (index(rest, "`") > 0) return 0
    }
    open_fence_char = ch
    open_fence_len = run
    return 1
}

function is_fence_close(s, ch, minlen,    i, spaces, run, tail) {
    spaces = 0
    while (substr(s, spaces + 1, 1) == " ") spaces++
    if (spaces > 3) return 0
    i = spaces + 1
    run = 0
    while (substr(s, i + run, 1) == ch) run++
    if (run < minlen) return 0
    tail = substr(s, i + run)
    return tail ~ /^[ \t]*$/
}

function remove_comments(s,    out, i, n, c, k, run, j, m, found, endpos, close_pos) {
    if (!in_comment && index(s, "<!--") == 0) return s
    out = ""
    i = 1
    n = length(s)
    while (i <= n) {
        if (in_comment) {
            close_pos = index(substr(s, i), "-->")
            if (close_pos == 0) return out
            i = i + close_pos + 2
            in_comment = 0
            continue
        }
        c = substr(s, i, 1)
        if (c == "`") {
            k = i
            while (k <= n && substr(s, k, 1) == "`") k++
            run = k - i
            j = k
            found = 0
            while (j <= n) {
                if (substr(s, j, 1) == "`") {
                    m = j
                    while (m <= n && substr(s, m, 1) == "`") m++
                    if ((m - j) == run) {
                        found = 1
                        endpos = m
                        break
                    }
                    j = m
                } else {
                    j++
                }
            }
            if (found) {
                out = out substr(s, i, endpos - i)
                i = endpos
            } else {
                out = out substr(s, i, run)
                i = k
            }
            continue
        }
        if (substr(s, i, 4) == "<!--") {
            in_comment = 1
            i += 4
            continue
        }
        out = out c
        i++
    }
    return out
}

function mask_code(s, keep,    out, i, n, run, k, j, m, end, found) {
    if (index(s, "`") == 0) return s
    out = ""
    i = 1
    n = length(s)
    while (i <= n) {
        if (substr(s, i, 1) == "`") {
            k = i
            while (k <= n && substr(s, k, 1) == "`") k++
            run = k - i
            j = k
            found = 0
            while (j <= n) {
                if (substr(s, j, 1) == "`") {
                    m = j
                    while (m <= n && substr(s, m, 1) == "`") m++
                    if ((m - j) == run) {
                        found = 1
                        p = j
                        end = m
                        break
                    }
                    j = m
                } else {
                    j++
                }
            }
            if (found) {
                if (keep) out = out substr(s, k, p - k)
                i = end
            } else {
                out = out substr(s, i, run)
                i = k
            }
        } else {
            out = out substr(s, i, 1)
            i++
        }
    }
    return out
}

function protect_code_spans(s,    out, i, n, run, k, j, m, end, found, p) {
    CODE_COUNT = 0
    if (index(s, "`") == 0) return s
    out = ""
    i = 1
    n = length(s)
    while (i <= n) {
        if (substr(s, i, 1) == "`") {
            k = i
            while (k <= n && substr(s, k, 1) == "`") k++
            run = k - i
            j = k
            found = 0
            while (j <= n) {
                if (substr(s, j, 1) == "`") {
                    m = j
                    while (m <= n && substr(s, m, 1) == "`") m++
                    if ((m - j) == run) {
                        found = 1
                        p = j
                        end = m
                        break
                    }
                    j = m
                } else {
                    j++
                }
            }
            if (found) {
                CODE_COUNT++
                CODE_SPAN[CODE_COUNT] = substr(s, k, p - k)
                out = out CODE_OPEN CODE_COUNT CODE_CLOSE
                i = end
            } else {
                out = out substr(s, i, run)
                i = k
            }
        } else {
            out = out substr(s, i, 1)
            i++
        }
    }
    return out
}

function restore_code_spans(s,    out, i, n, c, num, idx) {
    if (CODE_COUNT == 0) return s
    out = ""
    i = 1
    n = length(s)
    while (i <= n) {
        c = substr(s, i, 1)
        if (c == CODE_OPEN) {
            i++
            num = ""
            while (i <= n && substr(s, i, 1) != CODE_CLOSE) {
                num = num substr(s, i, 1)
                i++
            }
            if (i <= n) i++
            idx = num + 0
            if (idx >= 1 && idx <= CODE_COUNT) out = out CODE_SPAN[idx]
        } else {
            out = out c
            i++
        }
    }
    return out
}

function strip_links(s,    out, i, n, c, j, depth, cj, close_pos, label) {
    out = ""
    i = 1
    n = length(s)
    while (i <= n) {
        c = substr(s, i, 1)
        if (c == "!" && substr(s, i + 1, 1) == "[") {
            i++
            continue
        }
        if (c == "[") {
            j = i + 1
            depth = 1
            while (j <= n && depth > 0) {
                cj = substr(s, j, 1)
                if (cj == "\\") { j += 2; continue }
                if (cj == "[") depth++
                else if (cj == "]") depth--
                j++
            }
            if (depth == 0) {
                close_pos = j - 1
                if (substr(s, close_pos + 1, 1) == "(") {
                    j = close_pos + 2
                    depth = 1
                    while (j <= n && depth > 0) {
                        cj = substr(s, j, 1)
                        if (cj == "\\") { j += 2; continue }
                        if (cj == "(") depth++
                        else if (cj == ")") depth--
                        j++
                    }
                    if (depth == 0) {
                        label = substr(s, i + 1, close_pos - i - 1)
                        out = out label
                        i = j
                        continue
                    }
                }
            }
            out = out c
            i++
            continue
        }
        out = out c
        i++
    }
    return out
}

function strip_html_tags(s,    out, i, n, lt, gt) {
    out = ""
    i = 1
    n = length(s)
    while (i <= n) {
        lt = index(substr(s, i), "<")
        if (lt == 0) {
            out = out substr(s, i)
            break
        }
        lt = i + lt - 1
        out = out substr(s, i, lt - i)
        gt = index(substr(s, lt + 1), ">")
        if (gt == 0) {
            out = out substr(s, lt)
            break
        }
        gt = lt + gt
        i = gt + 1
    }
    return out
}

function is_ascii_emph_boundary(c) {
    if (c == "") return 1
    if (c == CODE_OPEN || c == CODE_CLOSE) return 1
    if (is_ws(c)) return 1
    if (c == "_") return 0
    return (c >= "!" && c <= "/") || (c >= ":" && c <= "@") || (c >= "[" && c <= "`") || (c >= "{" && c <= "~")
}

function strip_emphasis(s,    out, i, n, c, j, run, prev, nextc, k, m, run2, prev2, next2, found, endpos) {
    out = ""
    i = 1
    n = length(s)
    while (i <= n) {
        c = substr(s, i, 1)
        if (c == "_") {
            j = i
            while (j <= n && substr(s, j, 1) == "_") j++
            run = j - i
            prev = (i == 1) ? "" : substr(s, i - 1, 1)
            nextc = (j > n) ? "" : substr(s, j, 1)
            if (run <= 3 && is_ascii_emph_boundary(prev) && nextc != "" && !is_ws(nextc) && nextc != "_") {
                k = j
                found = 0
                while (k <= n) {
                    if (substr(s, k, 1) == "_") {
                        m = k
                        while (m <= n && substr(s, m, 1) == "_") m++
                        run2 = m - k
                        if (run2 == run) {
                            prev2 = substr(s, k - 1, 1)
                            next2 = (m > n) ? "" : substr(s, m, 1)
                            if (prev2 != "" && !is_ws(prev2) && prev2 != "_" && is_ascii_emph_boundary(next2)) {
                                found = 1
                                endpos = k
                                break
                            }
                        }
                        k = m
                    } else {
                        k++
                    }
                }
                if (found) {
                    out = out strip_emphasis(substr(s, j, endpos - j))
                    i = endpos + run
                    continue
                }
            }
            out = out substr(s, i, run)
            i = j
            continue
        }
        out = out c
        i++
    }
    return out
}

function byte_at(s, i,    ch) {
    ch = substr(s, i, 1)
    if (ch in BYTE_VAL) return BYTE_VAL[ch]
    return -1
}

function decode_utf8(s, i, n,    b, need, cp, min_cp, k, c) {
    b = byte_at(s, i)
    if (b < 0) { U_ERROR = 1; U_CP = 65533; U_NEXT = i + 1; return }
    if (b < 128) { U_CP = b; U_NEXT = i + 1; return }
    if (b >= 194 && b <= 223) { need = 1; cp = b - 192; min_cp = 128 }
    else if (b >= 224 && b <= 239) { need = 2; cp = b - 224; min_cp = 2048 }
    else if (b >= 240 && b <= 244) { need = 3; cp = b - 240; min_cp = 65536 }
    else { U_ERROR = 1; U_CP = 65533; U_NEXT = i + 1; return }
    if (i + need > n) { U_ERROR = 1; U_CP = 65533; U_NEXT = n + 1; return }
    for (k = 1; k <= need; k++) {
        c = byte_at(s, i + k)
        if (c < 128 || c > 191) { U_ERROR = 1; U_CP = 65533; U_NEXT = i + 1; return }
        cp = cp * 64 + (c - 128)
    }
    if (cp < min_cp || cp > 1114111 || (cp >= 55296 && cp <= 57343)) {
        U_ERROR = 1; U_CP = 65533; U_NEXT = i + 1; return
    }
    U_CP = cp
    U_NEXT = i + need + 1
}

function is_supported_word(cp) {
    if (cp == 170 || cp == 186) return 1
    if (cp == 178 || cp == 179 || cp == 185 || (cp >= 188 && cp <= 190)) return 1
    if (cp >= 192 && cp <= 255) return (cp != 215 && cp != 247)
    if (cp >= 256 && cp <= 383) return 1
    if (cp == 902) return 1
    if ((cp >= 904 && cp <= 906) || cp == 908 || (cp >= 910 && cp <= 929) || (cp >= 931 && cp <= 974)) return 1
    if ((cp >= 1024 && cp <= 1153) || (cp >= 1162 && cp <= 1215)) return 1
    if (cp >= 7680 && cp <= 7829) return 1
    if (cp == 7838) return 1
    if (cp >= 7840 && cp <= 7935) return 1
    if (cp >= 12353 && cp <= 12438) return 1
    if (cp >= 12449 && cp <= 12538) return 1
    if (cp >= 12540 && cp <= 12543) return 1
    if (cp >= 13312 && cp <= 19903) return 1
    if (cp >= 19968 && cp <= 40959) return 1
    if (cp >= 44032 && cp <= 55203) return 1
    if (cp >= 63744 && cp <= 64255) return 1
    if (cp >= 65296 && cp <= 65305) return 1
    if (cp >= 65313 && cp <= 65338) return 1
    if (cp >= 65345 && cp <= 65370) return 1
    return 0
}

function is_ignored_unicode(cp) {
    if (cp >= 128 && cp <= 191) return 1
    if (cp == 215 || cp == 247) return 1
    if (cp >= 8192 && cp <= 8303) return 1
    if (cp >= 8592 && cp <= 11263) return 1
    if (cp >= 12288 && cp <= 12351) return !(cp >= 12293 && cp <= 12294)
    if (cp >= 65024 && cp <= 65039) return 1
    if (cp >= 126976 && cp <= 129791) return 1
    if (cp >= 65281 && cp <= 65295) return 1
    if (cp >= 65306 && cp <= 65312) return 1
    if (cp >= 65339 && cp <= 65344) return 1
    if (cp >= 65371 && cp <= 65381) return 1
    if (cp == 65279) return 1
    return 0
}

function to_lower_cp(cp) {
    if (cp >= 65 && cp <= 90) return cp + 32
    if (cp >= 192 && cp <= 222 && cp != 215) return cp + 32
    if (cp == 376) return 255
    if (cp >= 256 && cp <= 311) return (cp % 2 == 0) ? cp + 1 : cp
    if (cp >= 313 && cp <= 328) return (cp % 2 == 1) ? cp + 1 : cp
    if (cp >= 330 && cp <= 375) return (cp % 2 == 0) ? cp + 1 : cp
    if (cp >= 377 && cp <= 382) return (cp % 2 == 1) ? cp + 1 : cp
    if (cp == 902) return 940
    if (cp >= 904 && cp <= 906) return cp + 37
    if (cp == 908) return 972
    if (cp >= 910 && cp <= 911) return cp + 63
    if (cp >= 913 && cp <= 929) return cp + 32
    if (cp >= 931 && cp <= 939) return cp + 32
    if (cp >= 1024 && cp <= 1039) return cp + 80
    if (cp >= 1040 && cp <= 1071) return cp + 32
    if (cp >= 1120 && cp <= 1153) return (cp % 2 == 0) ? cp + 1 : cp
    if (cp >= 1162 && cp <= 1215) return (cp % 2 == 0) ? cp + 1 : cp
    if (cp >= 7680 && cp <= 7829) return (cp % 2 == 0) ? cp + 1 : cp
    if (cp == 7838) return 223
    if (cp >= 7840 && cp <= 7935) return (cp % 2 == 0) ? cp + 1 : cp
    if (cp >= 65313 && cp <= 65338) return cp + 32
    return cp
}

function append_utf8(acc, cp) {
    if (cp < 128) return acc sprintf("%c", cp)
    if (cp < 2048) return acc sprintf("%c", 192 + int(cp / 64)) sprintf("%c", 128 + cp % 64)
    if (cp < 65536) return acc sprintf("%c", 224 + int(cp / 4096)) sprintf("%c", 128 + int(cp / 64) % 64) sprintf("%c", 128 + cp % 64)
    return acc sprintf("%c", 240 + int(cp / 262144)) sprintf("%c", 128 + int(cp / 4096) % 64) sprintf("%c", 128 + int(cp / 64) % 64) sprintf("%c", 128 + cp % 64)
}

function ascii_slug(t,    i, n, c, out) {
    n = length(t)
    out = ""
    for (i = 1; i <= n; i++) {
        c = substr(t, i, 1)
        if (c >= "A" && c <= "Z") c = tolower(c)
        if ((c >= "a" && c <= "z") || (c >= "0" && c <= "9") || c == "_" || c == "-") {
            out = out c
        } else if (c == " ") {
            out = out "-"
        }
    }
    return out
}

function slugify_text(t,    i, n, b, out, ch, cp) {
    U_ERROR = 0
    U_UNSUPPORTED = 0
    if (t !~ /[^ -~]/) return ascii_slug(t)
    out = ""
    i = 1
    n = length(t)
    while (i <= n) {
        b = byte_at(t, i)
        if (b < 0) { U_ERROR = 1; i++; continue }
        if (b < 128) {
            ch = substr(t, i, 1)
            if (ch >= "A" && ch <= "Z") ch = tolower(ch)
            if ((ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") || ch == "_" || ch == "-") {
                out = out ch
            } else if (ch == " ") {
                out = out "-"
            }
            i++
        } else {
            decode_utf8(t, i, n)
            if (U_ERROR) return ""
            cp = U_CP
            if (is_supported_word(cp)) {
                out = append_utf8(out, to_lower_cp(cp))
            } else if (!is_ignored_unicode(cp)) {
                U_UNSUPPORTED = 1
                return ""
            }
            i = U_NEXT
        }
    }
    return out
}

function clean_heading_text(s) {
    s = protect_code_spans(s)
    s = strip_links(s)
    s = strip_html_tags(s)
    gsub(/&amp;/, "\\&", s)
    gsub(/&lt;/, "<", s)
    gsub(/&gt;/, ">", s)
    gsub(/&quot;/, "\"", s)
    gsub(/&#39;/, "\047", s)
    s = strip_emphasis(s)
    s = restore_code_spans(s)
    return trim(s)
}

function parse_atx_heading(s,    spaces, i, n, hashes, c, rest, tmp) {
    n = length(s)
    spaces = 0
    while (spaces < n && substr(s, spaces + 1, 1) == " ") spaces++
    if (spaces > 3) return 0
    i = spaces + 1
    hashes = 0
    while (hashes < 7 && substr(s, i + hashes, 1) == "#") hashes++
    if (hashes < 1 || hashes > 6) return 0
    c = substr(s, i + hashes, 1)
    if (c != "" && c != " " && c != "\t") return 0
    rest = substr(s, i + hashes)
    rest = trim(rest)
    if (rest ~ /#+$/) {
        tmp = rest
        sub(/#+$/, "", tmp)
        if (tmp == "" || tmp ~ /[ \t]$/) {
            rest = tmp
            rest = trim(rest)
        }
    }
    heading_text = rest
    return 1
}

function process_tag(tag, file,    i, n, c, start, attr, val) {
    n = length(tag)
    if (n < 3) return
    i = 2
    if (!is_alpha(substr(tag, i, 1))) return
    while (i <= n && is_name_char(substr(tag, i, 1))) i++
    while (i <= n) {
        while (i <= n && is_ws(substr(tag, i, 1))) i++
        if (i > n) break
        c = substr(tag, i, 1)
        if (c == ">" || c == "/") break
        start = i
        while (i <= n) {
            c = substr(tag, i, 1)
            if (is_ws(c) || c == "=" || c == "/" || c == ">") break
            i++
        }
        attr = tolower(substr(tag, start, i - start))
        while (i <= n && is_ws(substr(tag, i, 1))) i++
        val = ""
        if (i <= n && substr(tag, i, 1) == "=") {
            i++
            while (i <= n && is_ws(substr(tag, i, 1))) i++
            if (i <= n) {
                c = substr(tag, i, 1)
                if (c == "\"" || c == "\047") {
                    i++
                    start = i
                    while (i <= n && substr(tag, i, 1) != c) i++
                    val = substr(tag, start, i - start)
                    if (i <= n) i++
                } else {
                    start = i
                    while (i <= n) {
                        c = substr(tag, i, 1)
                        if (is_ws(c) || c == ">") break
                        i++
                    }
                    val = substr(tag, start, i - start)
                }
            }
        }
        if (val != "" && (attr == "id" || attr == "name")) {
            gsub(/\t/, " ", val)
            print "ANCHOR_EXACT", file, val
        }
    }
}

function emit_tags(s, file,    i, n, lt, gt, tag) {
    i = 1
    n = length(s)
    while (i <= n) {
        lt = index(substr(s, i), "<")
        if (lt == 0) break
        lt = i + lt - 1
        gt = index(substr(s, lt + 1), ">")
        if (gt == 0) break
        gt = lt + gt
        tag = substr(s, lt, gt - lt + 1)
        process_tag(tag, file)
        i = gt + 1
    }
}

function dirname_of(p,    m, len) {
    m = match(p, /.*\//)
    if (m == 0) return "."
    len = RSTART + RLENGTH - 2
    if (len < 1) return "."
    return substr(p, 1, len)
}

function normalize_rel(base, p,    combined, n, i, top, seg, out) {
    if (base == "" || base == ".") combined = p
    else combined = base "/" p
    n = split(combined, NORM_PARTS, "/")
    top = 0
    for (i = 1; i <= n; i++) {
        seg = NORM_PARTS[i]
        if (seg == "" || seg == ".") continue
        if (seg == "..") {
            if (top > 0 && NORM_STACK[top] != "..") top--
            else NORM_STACK[++top] = ".."
        } else {
            NORM_STACK[++top] = seg
        }
    }
    out = ""
    for (i = 1; i <= top; i++) {
        if (i > 1) out = out "/"
        out = out NORM_STACK[i]
    }
    return out
}

function scan_prefixed_refs(s, file, line, type, prefix, outprefix,    rest, re, token, name, slash, k) {
    rest = s
    re = prefix "[A-Za-z0-9_-]+\\.md"
    while (match(rest, re)) {
        token = substr(rest, RSTART, RLENGTH)
        slash = 0
        for (k = 1; k <= length(token); k++) {
            if (substr(token, k, 1) == "/") slash = k
        }
        name = substr(token, slash + 1)
        print "REF", file, line, type, outprefix name
        rest = substr(rest, RSTART + RLENGTH)
    }
}

function scan_relative_templates(s, file, line,    work, offset, re, token, matchpos, prev, name, advance) {
    if (s ~ /\.promptkit/) return
    work = s
    offset = 1
    re = "templates/[A-Za-z0-9_-]+\\.md"
    while (match(work, re)) {
        token = substr(work, RSTART, RLENGTH)
        matchpos = offset + RSTART - 1
        prev = matchpos == 1 ? "" : substr(s, matchpos - 1, 1)
        if (prev != "." && prev != "/") {
            name = substr(token, 11)
            print "REF", file, line, "Template (relative)", "templates/" name
        }
        advance = RSTART + RLENGTH
        offset += advance - 1
        work = substr(work, RSTART + RLENGTH)
    }
}

function scan_refs(s, file, line) {
    scan_prefixed_refs(s, file, line, "Template", "\\.promptkit/templates/", "templates/")
    scan_prefixed_refs(s, file, line, "Workflow", "\\.promptkit/workflows/", "workflows/")
    scan_prefixed_refs(s, file, line, "Protocol", "\\.promptkit/protocols/", "protocols/")
    scan_relative_templates(s, file, line)
}

function scan_triggers(s, file,    rest, tok, key) {
    rest = s
    while (match(rest, /pk:[a-z][a-z0-9-]*/)) {
        tok = substr(rest, RSTART + 3, RLENGTH - 3)
        key = file SUBSEP tok
        if (!(key in SEEN_TRIGGER)) {
            SEEN_TRIGGER[key] = 1
            print "TRIGGER", file, tok
        }
        rest = substr(rest, RSTART + RLENGTH)
    }
}

function scan_links(s, file, line,    pos, n, idx, openpos, start, q, c, j, depth, esc, found, endpos, content, raw, dest, esc2, pathpart, frag, hasfrag, hidx, lower, base, rel, base1) {
    n = length(s)
    pos = 1
    while (pos <= n) {
        idx = index(substr(s, pos), "](")
        if (idx == 0) break
        openpos = pos + idx - 1
        start = openpos + 2
        if (start > n) break
        q = start
        while (q <= n && (substr(s, q, 1) == " " || substr(s, q, 1) == "\t")) q++
        if (q > n) break
        raw = ""
        endpos = -1
        if (substr(s, q, 1) == "<") {
            c = substr(s, q + 1)
            found = index(c, ">")
            if (found == 0) { pos = openpos + 2; continue }
            found = q + found
            raw = substr(s, q + 1, found - q - 1)
            j = found + 1
            esc = 0
            found = 0
            while (j <= n) {
                c = substr(s, j, 1)
                if (esc) { esc = 0; j++; continue }
                if (c == "\\") { esc = 1; j++; continue }
                if (c == ")") { found = 1; break }
                j++
            }
            if (!found) { pos = openpos + 2; continue }
            endpos = j
        } else {
            j = q
            depth = 1
            esc = 0
            found = 0
            while (j <= n) {
                c = substr(s, j, 1)
                if (esc) { esc = 0; j++; continue }
                if (c == "\\") { esc = 1; j++; continue }
                if (c == "(") depth++
                else if (c == ")") {
                    depth--
                    if (depth == 0) { found = 1; break }
                }
                j++
            }
            if (!found) { pos = openpos + 2; continue }
            endpos = j
            content = substr(s, q, j - q)
            dest = ""
            esc2 = 0
            for (q = 1; q <= length(content); q++) {
                c = substr(content, q, 1)
                if (esc2) { dest = dest c; esc2 = 0; continue }
                if (c == "\\") { esc2 = 1; continue }
                if (c == " " || c == "\t") break
                dest = dest c
            }
            raw = dest
        }
        pos = endpos + 1
        if (raw == "") continue
        if (raw ~ /^[A-Za-z][A-Za-z0-9+.-]*:/) continue
        if (substr(raw, 1, 1) == "/") continue
        if (raw ~ /[<{$>]/) continue
        hasfrag = 0
        frag = ""
        pathpart = raw
        if (substr(raw, 1, 1) == "#") {
            pathpart = ""
            hasfrag = 1
            frag = substr(raw, 2)
        } else {
            hidx = index(raw, "#")
            if (hidx > 0) {
                pathpart = substr(raw, 1, hidx - 1)
                frag = substr(raw, hidx + 1)
                hasfrag = 1
            }
        }
        if (pathpart != "") {
            lower = tolower(pathpart)
            if (!(lower ~ /\.md$/ || lower ~ /\.sh$/ || lower ~ /\.ps1$/ || lower ~ /\.mjs$/)) continue
        }
        base = dirname_of(file)
        if (pathpart == "") rel = file
        else rel = normalize_rel(base, pathpart)
        print "LINK", file, line, raw, rel, frag, hasfrag
    }
}

FNR == 1 {
    in_fence = 0
    fence_char = ""
    fence_len = 0
    in_comment = 0
}

{
    raw_line = $0
    sub(/\r$/, "", raw_line)

    if (in_fence) {
        if (is_fence_close(raw_line, fence_char, fence_len)) {
            in_fence = 0
            fence_char = ""
            fence_len = 0
        }
        next
    }
    if (!in_comment) {
        if (is_fence_open(raw_line)) {
            in_fence = 1
            fence_char = open_fence_char
            fence_len = open_fence_len
            next
        }
    }

    line = remove_comments(raw_line)
    if (line == "") next
    if (!in_comment && is_fence_open(line)) {
        in_fence = 1
        fence_char = open_fence_char
        fence_len = open_fence_len
        next
    }

    if (MODE == "anchors") {
        if (parse_atx_heading(line)) {
            text = clean_heading_text(heading_text)
            gsub(/\t/, " ", text)
            text = trim(text)
            if (text != "") {
                base_slug = slugify_text(text)
                if (U_ERROR) {
                    print "ANCHOR_UNSUPPORTED", FILENAME, FNR, "invalid UTF-8 in heading"
                } else if (U_UNSUPPORTED) {
                    print "ANCHOR_UNSUPPORTED", FILENAME, FNR, "unsupported Unicode codepoint in heading"
                } else if (base_slug != "") {
                    slug = base_slug
                    suffix = 0
                    while ((FILENAME SUBSEP slug) in SEEN_SLUG) {
                        suffix++
                        slug = base_slug "-" suffix
                    }
                    SEEN_SLUG[FILENAME SUBSEP slug] = 1
                    print "ANCHOR_EXACT", FILENAME, slug
                }
            }
        }
        if (index(line, "<") > 0) {
            cm = mask_code(line, 0)
            emit_tags(cm, FILENAME)
        }
    } else {
        scan_triggers(line, FILENAME)
        if (index(line, ".promptkit") > 0 || index(line, "templates/") > 0 || index(line, "](") > 0) {
            # Concrete PromptKit workflow/template/protocol and relative-template
            # references are checked inside inline code too (preserving prior
            # coverage); generic Markdown links stay suppressed inside code.
            if (index(line, ".promptkit") > 0 || index(line, "templates/") > 0) scan_refs(line, FILENAME, FNR)
            if (index(line, "](") > 0) {
                cm = mask_code(line, 0)
                if (index(cm, "](") > 0) scan_links(cm, FILENAME, FNR)
            }
        }
    }
}
AWK

percent_decode() {
    local in="$1" out="" i=0 c hex
    while (( i < ${#in} )); do
        c="${in:i:1}"
        if [ "$c" = "%" ] && [[ "${in:i+1:2}" =~ ^[0-9A-Fa-f]{2}$ ]]; then
            printf -v hex '%b' "\\x${in:i+1:2}"
            out+="$hex"
            i=$((i + 3))
        else
            out+="$c"
            i=$((i + 1))
        fi
    done
    printf '%s' "$out"
}

check_parser_unicode_status() {
    case "$1" in
        UNICODE_UNAVAILABLE)
            echo "❌ ERROR: this awk cannot process raw UTF-8 bytes for deterministic slugs"
            exit 2
            ;;
    esac
}

if [ "${#ALL_TARGET_REL[@]}" -gt 0 ]; then
    if ! (cd "$PROMPTKIT_ROOT" && LC_ALL=C awk -v MODE=anchors "$AWK_PROGRAM" "${ALL_TARGET_REL[@]}") > "$TMP_AWK_OUT"; then
        echo "❌ ERROR: reference parser failed while indexing markdown anchors"
        exit 2
    fi
    while IFS=$'\034' read -r kind file value extra; do
        [ -z "$kind" ] && continue
        check_parser_unicode_status "$kind"
        if [ "$kind" = "ANCHOR_EXACT" ] && [ -n "$value" ]; then
            printf '%s\t%s\n' "$file" "$value" >> "$TMP_ANCHOR_INDEX"
        elif [ "$kind" = "ANCHOR_UNSUPPORTED" ] && [ -n "$file" ] && [ -n "$value" ]; then
            printf '%s\t%s\t%s\n' "$file" "$value" "$extra" >> "$TMP_UNICODE_ISSUES"
        fi
    done < "$TMP_AWK_OUT"
fi

anchor_exists() {
    grep -Fqx -e "$1" "$TMP_ANCHOR_INDEX" 2>/dev/null
}

mark_file_issue() {
    printf '%s\n' "$1" >> "$TMP_ISSUES"
}

report_unsupported_heading() {
    local target="$1" raw_link="$2" source_file="$3"
    local u_file u_line u_reason
    if [ -s "$TMP_UNICODE_ISSUES" ]; then
        while IFS=$'\t' read -r u_file u_line u_reason; do
            if [ "$u_file" = "$target" ]; then
                echo "  ❌ ERROR: $u_file:$u_line: $u_reason; cannot compute a deterministic slug"
                echo "     Link: $raw_link"
                echo ""
                ((ERROR_COUNT++))
                mark_file_issue "$source_file"
                return 0
            fi
        done < "$TMP_UNICODE_ISSUES"
    fi
    return 1
}

file_has_issues() {
    grep -Fqx -e "$1" "$TMP_ISSUES" 2>/dev/null
}

ref_file_exists() {
    local rel="$1"
    case "$rel" in
        ""|/*|../*|..) return 1 ;;
    esac
    [ -f "$PROMPTKIT_ROOT/$rel" ]
}

link_target_exists() {
    local rel="$1"
    case "$rel" in
        ""|/*|../*|..) return 1 ;;
    esac
    [ -f "$PROMPTKIT_ROOT/$rel" ]
}

is_known_alias() {
    case "$1" in
        db|profile|research|reflect|handoff|issue|kanban|scan|latency|grill|spike|retro|design|brainstorm|init|init-repo|task|update|refresh|execution-control)
            return 0
            ;;
        *) return 1 ;;
    esac
}

if [ "${#ALL_MD_REL[@]}" -gt 0 ]; then
    if ! (cd "$PROMPTKIT_ROOT" && LC_ALL=C awk -v MODE=scan "$AWK_PROGRAM" "${ALL_MD_REL[@]}") > "$TMP_AWK_OUT"; then
        echo "❌ ERROR: reference parser failed while scanning source markdown"
        exit 2
    fi
    while IFS=$'\034' read -r kind f1 f2 f3 f4 f5 f6; do
        [ -z "$kind" ] && continue
        check_parser_unicode_status "$kind"
        case "$kind" in
            REF)
                ref_type="$f3"
                ref_path="$f4"
                if ! ref_file_exists "$ref_path"; then
                    echo "  ❌ BROKEN: $f1:$f2"
                    echo "     Type: $ref_type"
                    echo "     Missing: $ref_path"
                    echo ""
                    ((ERROR_COUNT++))
                    mark_file_issue "$f1"
                fi
                ;;
            TRIGGER)
                rel_source="$f1"
                trigger="$f2"
                if ! is_trigger_scan_exempt "$rel_source" && [ ! -f "$WORKFLOWS_DIR/$trigger.md" ] && ! is_known_alias "$trigger"; then
                    echo "  ⚠️  WARNING: $rel_source"
                    echo "     Trigger 'pk:$trigger' may not have matching workflow"
                    echo "     Expected: workflows/$trigger.md"
                    echo ""
                    ((WARNING_COUNT++))
                fi
                ;;
            LINK)
                rel_source="$f1"
                line_num="$f2"
                raw_link="$f3"
                rel_target="$f4"
                frag_raw="$f5"
                has_frag="$f6"
                if is_link_exempt "$rel_source"; then
                    continue
                fi
                if ! link_target_exists "$rel_target"; then
                    echo "  ❌ BROKEN LINK: $rel_source:$line_num"
                    echo "     Link: $raw_link"
                    echo ""
                    ((ERROR_COUNT++))
                    mark_file_issue "$rel_source"
                    continue
                fi
                if [ "$has_frag" = "1" ] && [ -n "$frag_raw" ]; then
                    case "$rel_target" in
                        *.[mM][dD])
                            decoded_frag="$(percent_decode "$frag_raw")"
                            if [ -n "$decoded_frag" ] && ! anchor_exists "$rel_target"$'\t'"$decoded_frag"; then
                                if ! report_unsupported_heading "$rel_target" "$raw_link" "$rel_source"; then
                                    echo "  ❌ BROKEN ANCHOR: $rel_source:$line_num"
                                    echo "     Link: $raw_link"
                                    echo "     Missing anchor: #$decoded_frag"
                                    echo ""
                                    ((ERROR_COUNT++))
                                    mark_file_issue "$rel_source"
                                fi
                            fi
                            ;;
                    esac
                fi
                ;;
        esac
    done < "$TMP_AWK_OUT"
fi

# Report clean source files in deterministic order after processing all scanners.
for rel_path in "${ALL_MD_REL[@]}"; do
    if ! file_has_issues "$rel_path"; then
        echo "  ✅ $rel_path"
    fi
done

# Validate template directory completeness from the filesystem inventory
echo ""
echo "📋 Checking template directory completeness..."

EXPECTED_TEMPLATE_COUNT=31
template_inventory=()
for template_path in "$TEMPLATES_DIR"/*.md; do
    [ -e "$template_path" ] || continue
    template_inventory+=("$(basename "$template_path")")
done

if [ "${#template_inventory[@]}" -ne "$EXPECTED_TEMPLATE_COUNT" ]; then
    echo "  ❌ MISSING templates: expected $EXPECTED_TEMPLATE_COUNT markdown templates, found ${#template_inventory[@]}"
    ((ERROR_COUNT++))
fi

for template in "${template_inventory[@]}"; do
    if [ -s "$TEMPLATES_DIR/$template" ]; then
        echo "  ✅ templates/$template"
    else
        echo "  ❌ EMPTY: templates/$template"
        ((ERROR_COUNT++))
    fi
done

# Workflows: the inventory is the directory itself; ADR 0002 requires each one
# to carry a reference row in protocols/setup.md.
echo ""
echo "🔄 Checking core workflow files..."

EXPECTED_WORKFLOW_COUNT=26
workflow_inventory=()
for workflow_path in "$WORKFLOWS_DIR"/*.md; do
    [ -e "$workflow_path" ] || continue
    workflow_inventory+=("$(basename "$workflow_path")")
done

if [ "${#workflow_inventory[@]}" -ne "$EXPECTED_WORKFLOW_COUNT" ]; then
    echo "  ❌ MISSING workflows: expected $EXPECTED_WORKFLOW_COUNT workflows, found ${#workflow_inventory[@]}"
    ((ERROR_COUNT++))
fi

for workflow in "${workflow_inventory[@]}"; do
    if [ ! -s "$WORKFLOWS_DIR/$workflow" ]; then
        echo "  ❌ EMPTY: workflows/$workflow"
        ((ERROR_COUNT++))
        continue
    fi
    if grep -Fq "workflows/$workflow" "$PROTOCOLS_DIR/setup.md"; then
        echo "  ✅ workflows/$workflow"
    else
        echo "  ❌ UNREGISTERED in protocols/setup.md: workflows/$workflow"
        ((ERROR_COUNT++))
    fi
done

# Protocols: same derivation, same registration requirement, setup.md included.
echo ""
echo "📜 Checking protocol files..."

EXPECTED_PROTOCOL_COUNT=9
protocol_inventory=()
for protocol_path in "$PROTOCOLS_DIR"/*.md; do
    [ -e "$protocol_path" ] || continue
    protocol_inventory+=("$(basename "$protocol_path")")
done

if [ "${#protocol_inventory[@]}" -ne "$EXPECTED_PROTOCOL_COUNT" ]; then
    echo "  ❌ protocols/: expected $EXPECTED_PROTOCOL_COUNT protocols, found ${#protocol_inventory[@]}"
    ((ERROR_COUNT++))
fi

for protocol in "${protocol_inventory[@]}"; do
    if [ ! -s "$PROTOCOLS_DIR/$protocol" ]; then
        echo "  ❌ EMPTY: protocols/$protocol"
        ((ERROR_COUNT++))
        continue
    fi
    if grep -Fq "protocols/$protocol" "$PROTOCOLS_DIR/setup.md"; then
        echo "  ✅ protocols/$protocol"
    else
        echo "  ❌ UNREGISTERED in protocols/setup.md: protocols/$protocol"
        ((ERROR_COUNT++))
    fi
done

# Summary
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📊 Validation Summary"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ $ERROR_COUNT -eq 0 ] && [ $WARNING_COUNT -eq 0 ]; then
    echo ""
    echo -e "\n\033[0;32m✅ All references valid! No broken links found.\033[0m"
    echo "   PromptKit OS is ready for production use."
    echo ""
    exit 0
else
    echo ""
    if [ $ERROR_COUNT -gt 0 ]; then
        echo "  ❌ Errors: $ERROR_COUNT"
    fi
    if [ $WARNING_COUNT -gt 0 ]; then
        echo "  ⚠️  Warnings: $WARNING_COUNT"
    fi
    echo ""

    if [ $ERROR_COUNT -gt 0 ]; then
        echo "❌ Validation failed. Fix broken references before deployment."
        echo ""
        exit 1
    elif [ "$STRICT_MODE" -eq 1 ]; then
        echo "❌ Validation failed (strict): $WARNING_COUNT warning(s). Fix or justify them before deployment."
        echo ""
        exit 1
    else
        echo "⚠️  Validation passed with warnings. Review recommended."
        echo ""
        exit 0
    fi
fi
