#!/usr/bin/env bash
# Regression tests for non-destructive init.sh directive updates.

set -euo pipefail

# Bash 4 is required for associative arrays and readarray-style builtins; fail with
# an actionable message before Bash 3.2 (macOS /bin/bash) trips over a syntax error.
if (( BASH_VERSINFO[0] < 4 )); then
    echo "Bash 4.0+ required (found $BASH_VERSION)." >&2
    echo "macOS ships Bash 3.2; install a newer Bash (e.g. brew install bash) and run this script explicitly." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEST_ROOT="$(mktemp -d)"
FAKE_BIN="$TEST_ROOT/bin"
PROJECT_ROOT="$TEST_ROOT/project"
MALFORMED_ROOT="$TEST_ROOT/malformed"

cleanup() {
    rm -rf "$TEST_ROOT"
}
trap cleanup EXIT

mkdir -p "$PROJECT_ROOT" "$MALFORMED_ROOT"

cat > "$PROJECT_ROOT/AGENTS.md" <<'EOF'
# User-owned instructions

Keep this content.

<!-- PROMPTKIT_START -->
old directive
<!-- PROMPTKIT_END -->

Keep this content too.
EOF

bash "$REPO_ROOT/init.sh" "$PROJECT_ROOT" >/dev/null

grep -q '^# User-owned instructions$' "$PROJECT_ROOT/AGENTS.md"
grep -q '^Keep this content\.$' "$PROJECT_ROOT/AGENTS.md"
grep -q '^Keep this content too\.$' "$PROJECT_ROOT/AGENTS.md"
grep -q '^## PromptKit OS: Engineering Operating System$' "$PROJECT_ROOT/AGENTS.md"
[[ "$(grep -c '^<!-- PROMPTKIT_START -->$' "$PROJECT_ROOT/AGENTS.md")" -eq 1 ]]
[[ "$(grep -c '^<!-- PROMPTKIT_END -->$' "$PROJECT_ROOT/AGENTS.md")" -eq 1 ]]

# Test: Incomplete marker block fails loudly and preserves file
cat > "$MALFORMED_ROOT/AGENTS.md" <<'EOF'
# User-owned instructions

<!-- PROMPTKIT_START -->
incomplete directive
EOF
before_hash="$(sha256sum "$MALFORMED_ROOT/AGENTS.md" | cut -d' ' -f1)"
if bash "$REPO_ROOT/init.sh" "$MALFORMED_ROOT" >/dev/null 2>&1; then
    echo "Expected malformed directive update to fail." >&2
    exit 1
fi
after_hash="$(sha256sum "$MALFORMED_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$before_hash" == "$after_hash" ]]

# Test: Duplicate START markers fail loudly and preserve file
DUP_START_ROOT="$TEST_ROOT/dupstart"
mkdir -p "$DUP_START_ROOT"
cat > "$DUP_START_ROOT/AGENTS.md" <<'EOF'
Header
<!-- PROMPTKIT_START -->
Block 1
<!-- PROMPTKIT_START -->
Block 2
<!-- PROMPTKIT_END -->
EOF
before_hash="$(sha256sum "$DUP_START_ROOT/AGENTS.md" | cut -d' ' -f1)"
if bash "$REPO_ROOT/init.sh" "$DUP_START_ROOT" >/dev/null 2>&1; then
    echo "Expected duplicate START markers to fail." >&2
    exit 1
fi
after_hash="$(sha256sum "$DUP_START_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$before_hash" == "$after_hash" ]]

# Test: Duplicate END markers fail loudly and preserve file
DUP_END_ROOT="$TEST_ROOT/dupend"
mkdir -p "$DUP_END_ROOT"
cat > "$DUP_END_ROOT/AGENTS.md" <<'EOF'
Header
<!-- PROMPTKIT_START -->
Block 1
<!-- PROMPTKIT_END -->
<!-- PROMPTKIT_END -->
EOF
before_hash="$(sha256sum "$DUP_END_ROOT/AGENTS.md" | cut -d' ' -f1)"
if bash "$REPO_ROOT/init.sh" "$DUP_END_ROOT" >/dev/null 2>&1; then
    echo "Expected duplicate END markers to fail." >&2
    exit 1
fi
after_hash="$(sha256sum "$DUP_END_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$before_hash" == "$after_hash" ]]

# Test: Reversed END-before-START markers fail loudly and preserve file
REVERSED_ROOT="$TEST_ROOT/reversed"
mkdir -p "$REVERSED_ROOT"
cat > "$REVERSED_ROOT/AGENTS.md" <<'EOF'
Header
<!-- PROMPTKIT_END -->
Reversed body
<!-- PROMPTKIT_START -->
Footer
EOF
before_hash="$(sha256sum "$REVERSED_ROOT/AGENTS.md" | cut -d' ' -f1)"
if bash "$REPO_ROOT/init.sh" "$REVERSED_ROOT" >/dev/null 2>&1; then
    echo "Expected reversed markers to fail." >&2
    exit 1
fi
after_hash="$(sha256sum "$REVERSED_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$before_hash" == "$after_hash" ]]

# Test: Orphaned END marker fails loudly and preserves file
ORPHANED_END_ROOT="$TEST_ROOT/orphaned_end"
mkdir -p "$ORPHANED_END_ROOT"
cat > "$ORPHANED_END_ROOT/AGENTS.md" <<'EOF'
Header
<!-- PROMPTKIT_END -->
Footer
EOF
before_hash="$(sha256sum "$ORPHANED_END_ROOT/AGENTS.md" | cut -d' ' -f1)"
if bash "$REPO_ROOT/init.sh" "$ORPHANED_END_ROOT" >/dev/null 2>&1; then
    echo "Expected orphaned END marker to fail." >&2
    exit 1
fi
after_hash="$(sha256sum "$ORPHANED_END_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$before_hash" == "$after_hash" ]]

# Test: Directive replacement tool failure (awk failure) fails loudly and preserves file
AWK_FAIL_ROOT="$TEST_ROOT/awkfail"
mkdir -p "$AWK_FAIL_ROOT" "$FAKE_BIN"
cat > "$AWK_FAIL_ROOT/AGENTS.md" <<'EOF'
Header
<!-- PROMPTKIT_START -->
old directive
<!-- PROMPTKIT_END -->
Footer
EOF
cat > "$FAKE_BIN/awk" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod +x "$FAKE_BIN/awk"

before_hash="$(sha256sum "$AWK_FAIL_ROOT/AGENTS.md" | cut -d' ' -f1)"
if PATH="$FAKE_BIN:$PATH" bash "$REPO_ROOT/init.sh" "$AWK_FAIL_ROOT" >/dev/null 2>&1; then
    echo "Expected init.sh to fail when replacement tool (awk) fails." >&2
    exit 1
fi
after_hash="$(sha256sum "$AWK_FAIL_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$before_hash" == "$after_hash" ]]

# CRLF line ending test
CRLF_ROOT="$TEST_ROOT/crlf"
mkdir -p "$CRLF_ROOT"
printf "Header with \$1 literal dollar reference\r\n\r\nKeep content before.\r\n\r\n<!-- PROMPTKIT_START -->\r\nold directive\r\n<!-- PROMPTKIT_END -->\r\n\r\nKeep content after." > "$CRLF_ROOT/AGENTS.md"
bash "$REPO_ROOT/init.sh" "$CRLF_ROOT" >/dev/null
grep -q "Header with \$1 literal dollar reference" "$CRLF_ROOT/AGENTS.md"
grep -q 'Keep content before\.' "$CRLF_ROOT/AGENTS.md"
grep -q 'Keep content after\.' "$CRLF_ROOT/AGENTS.md"
grep -q '## PromptKit OS: Engineering Operating System' "$CRLF_ROOT/AGENTS.md"

# CRLF EOL purity (init.ps1 parity, issue #666): every line ending in the updated
# file must remain CRLF — the POSIX door must not splice LF-only directive lines
# into a CRLF host file. count(LF) == count(CR) iff no lone LF survives.
crlf_lf_count="$(tr -cd '\n' < "$CRLF_ROOT/AGENTS.md" | wc -c | tr -d ' ')"
crlf_cr_count="$(tr -cd '\r' < "$CRLF_ROOT/AGENTS.md" | wc -c | tr -d ' ')"
if [[ "$crlf_lf_count" -ne "$crlf_cr_count" ]]; then
    echo "CRLF update left mixed line endings (LF=$crlf_lf_count, CR=$crlf_cr_count)." >&2
    exit 1
fi

# CRLF inject (issue #666): a CRLF host file WITHOUT a directive block must
# receive the directive in CRLF as well, matching init.ps1's inject semantics.
CRLF_INJECT_ROOT="$TEST_ROOT/crlf_inject"
mkdir -p "$CRLF_INJECT_ROOT"
printf 'CRLF host file without a directive block.\r\nSecond line.\r\n' > "$CRLF_INJECT_ROOT/AGENTS.md"
bash "$REPO_ROOT/init.sh" "$CRLF_INJECT_ROOT" >/dev/null
grep -q '^## PromptKit OS: Engineering Operating System' "$CRLF_INJECT_ROOT/AGENTS.md"
inject_lf_count="$(tr -cd '\n' < "$CRLF_INJECT_ROOT/AGENTS.md" | wc -c | tr -d ' ')"
inject_cr_count="$(tr -cd '\r' < "$CRLF_INJECT_ROOT/AGENTS.md" | wc -c | tr -d ' ')"
if [[ "$inject_lf_count" -ne "$inject_cr_count" ]]; then
    echo "CRLF inject left mixed line endings (LF=$inject_lf_count, CR=$inject_cr_count)." >&2
    exit 1
fi

# CRLF inject rerun (audit follow-up): the second run takes the update path on a
# file whose END marker sits at EOF — it must be byte-stable, leaving no dangling
# CR (CR == LF, same length as the inject output).
inject_len="$(wc -c < "$CRLF_INJECT_ROOT/AGENTS.md" | tr -d ' ')"
bash "$REPO_ROOT/init.sh" "$CRLF_INJECT_ROOT" >/dev/null
rerun_len="$(wc -c < "$CRLF_INJECT_ROOT/AGENTS.md" | tr -d ' ')"
rerun_cr="$(tr -cd '\r' < "$CRLF_INJECT_ROOT/AGENTS.md" | wc -c | tr -d ' ')"
rerun_lf="$(tr -cd '\n' < "$CRLF_INJECT_ROOT/AGENTS.md" | wc -c | tr -d ' ')"
if [[ "$rerun_len" -ne "$inject_len" || "$rerun_cr" -ne "$inject_cr_count" || "$rerun_lf" -ne "$inject_lf_count" ]]; then
    echo "CRLF inject rerun is not byte-stable (inject len=$inject_len CR=$inject_cr_count LF=$inject_lf_count; rerun len=$rerun_len CR=$rerun_cr LF=$rerun_lf)." >&2
    exit 1
fi
rerun_last="$(tail -c 1 "$CRLF_INJECT_ROOT/AGENTS.md" | od -An -tuC | tr -d ' \n')"
[[ "$rerun_last" != "13" ]] || {
    echo "CRLF inject rerun left a dangling CR at EOF." >&2
    exit 1
}

# Containment: a destination symlink pointing OUTSIDE the project root (sibling
# prefix, not a child) must be refused and the external file must not be touched.
SIBLING_ROOT="$TEST_ROOT/sibling"
SIBLING_EVIL="$TEST_ROOT/sibling-evil"
mkdir -p "$SIBLING_ROOT" "$SIBLING_EVIL"
printf 'PRECIOUS SIBLING FILE\n' > "$SIBLING_EVIL/victim.md"
ln -s "$SIBLING_EVIL/victim.md" "$SIBLING_ROOT/AGENTS.md"
if bash "$REPO_ROOT/init.sh" "$SIBLING_ROOT" >/dev/null 2>&1; then
    echo "Expected refusal for destination symlink escaping the project root (sibling prefix)." >&2
    exit 1
fi
grep -q 'PRECIOUS SIBLING FILE' "$SIBLING_EVIL/victim.md" || {
    echo "External sibling file was modified by refused install." >&2
    exit 1
}

# Containment: a swapped PARENT directory (docs/ -> external symlink) must be
# refused for --target writes into it.
PARENT_SWAP_ROOT="$TEST_ROOT/parent_swap"
mkdir -p "$PARENT_SWAP_ROOT" "$SIBLING_EVIL"
ln -s "$SIBLING_EVIL" "$PARENT_SWAP_ROOT/docs"
if bash "$REPO_ROOT/init.sh" --target=docs/extra.md "$PARENT_SWAP_ROOT" >/dev/null 2>&1; then
    echo "Expected refusal for parent-directory symlink escape." >&2
    exit 1
fi
[ ! -e "$SIBLING_EVIL/extra.md" ] || {
    echo "File was created outside the project root via parent-directory symlink." >&2
    exit 1
}

# Rollback through a CONTAINED symlink must still work: the containment guard
# allows in-root destinations, so a failed update restores the linked file.
INT_LINK_ROOT="$TEST_ROOT/intlink"
mkdir -p "$INT_LINK_ROOT/sub"
printf '# Instructions\n\n<!-- PROMPTKIT_START -->\nold directive\n<!-- PROMPTKIT_END -->\n' > "$INT_LINK_ROOT/sub/real.md"
ln -s sub/real.md "$INT_LINK_ROOT/AGENTS.md"
intlink_before="$(sha256sum "$INT_LINK_ROOT/sub/real.md" | cut -d' ' -f1)"
if PATH="$FAKE_BIN:$PATH" bash "$REPO_ROOT/init.sh" "$INT_LINK_ROOT" >/dev/null 2>&1; then
    echo "Expected awk-failure rollback for contained-symlink target." >&2
    exit 1
fi
intlink_after="$(sha256sum "$INT_LINK_ROOT/sub/real.md" | cut -d' ' -f1)"
[[ "$intlink_before" == "$intlink_after" ]] || {
    echo "Rollback did not restore through a contained symlink." >&2
    exit 1
}

# UTF-8 Emoji/CJK content test
UTF8_ROOT="$TEST_ROOT/utf8"
mkdir -p "$UTF8_ROOT"
printf "Header 🚀 🧪 漢字 テスト\n\n<!-- PROMPTKIT_START -->\nold directive\n<!-- PROMPTKIT_END -->\n\nFooter ✨ 祝日\n" > "$UTF8_ROOT/AGENTS.md"
bash "$REPO_ROOT/init.sh" "$UTF8_ROOT" >/dev/null
grep -q '🚀 🧪 漢字 テスト' "$UTF8_ROOT/AGENTS.md"
grep -q '✨ 祝日' "$UTF8_ROOT/AGENTS.md"

# Directory target test (.clinerules/ folder layout)
DIR_ROOT="$TEST_ROOT/dirlayout"
mkdir -p "$DIR_ROOT/.clinerules"
bash "$REPO_ROOT/init.sh" "$DIR_ROOT" >/dev/null
[[ -f "$DIR_ROOT/.clinerules/promptkit.md" ]]
grep -q '## PromptKit OS: Engineering Operating System' "$DIR_ROOT/.clinerules/promptkit.md"

# Test: File permission parity is preserved on update
PERMISSIONS_ROOT="$TEST_ROOT/permissions"
mkdir -p "$PERMISSIONS_ROOT"
cat > "$PERMISSIONS_ROOT/AGENTS.md" <<'EOF'
Header
<!-- PROMPTKIT_START -->
Block 1
<!-- PROMPTKIT_END -->
Footer
EOF
chmod 600 "$PERMISSIONS_ROOT/AGENTS.md"
bash "$REPO_ROOT/init.sh" "$PERMISSIONS_ROOT" >/dev/null
new_perms="$(stat -c "%a" "$PERMISSIONS_ROOT/AGENTS.md")"
if [[ "$new_perms" != "600" ]]; then
    echo "Expected permissions to remain 600, but got $new_perms." >&2
    exit 1
fi

# Strict byte-for-byte idempotency on repeated runs
IDEMPOTENT_ROOT="$TEST_ROOT/idempotent"
mkdir -p "$IDEMPOTENT_ROOT"
printf "# Instructions\n\nKeep me.\n" > "$IDEMPOTENT_ROOT/AGENTS.md"
bash "$REPO_ROOT/init.sh" "$IDEMPOTENT_ROOT" >/dev/null
first_hash="$(sha256sum "$IDEMPOTENT_ROOT/AGENTS.md" | cut -d' ' -f1)"
bash "$REPO_ROOT/init.sh" "$IDEMPOTENT_ROOT" >/dev/null
second_hash="$(sha256sum "$IDEMPOTENT_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$first_hash" == "$second_hash" ]]

# Host selection: --host=opencode on empty dir (hermetic: clean HOME, tool-free PATH)
HOSTSEL_ROOT="$TEST_ROOT/hostsel"
FAKE_HOME="$TEST_ROOT/fakehome"
mkdir -p "$HOSTSEL_ROOT" "$FAKE_HOME"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=opencode --balanced "$HOSTSEL_ROOT" >/dev/null
[[ -f "$HOSTSEL_ROOT/.opencode/rules.md" ]]
[[ -f "$HOSTSEL_ROOT/AGENTS.md" ]]
[[ ! -f "$HOSTSEL_ROOT/CLAUDE.md" ]]
grep -q '## PromptKit OS: Engineering Operating System' "$HOSTSEL_ROOT/.opencode/rules.md"

# Host selection: --host=cursor writes the managed block into .cursorrules (Scenario 4)
CURSOR_ROOT="$TEST_ROOT/cursorhost"
mkdir -p "$CURSOR_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=cursor --balanced "$CURSOR_ROOT" >/dev/null
[[ -f "$CURSOR_ROOT/.cursorrules" ]]
[[ "$(grep -c 'PROMPTKIT_START' "$CURSOR_ROOT/.cursorrules")" -eq 1 ]]
grep -q '## PromptKit OS: Engineering Operating System' "$CURSOR_ROOT/.cursorrules"

# Host coverage: a multi-host install carries the block in every host file (Scenario 3)
MULTIHOST_ROOT="$TEST_ROOT/multihost"
mkdir -p "$MULTIHOST_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=claude,cursor,opencode,gemini,windsurf,copilot,cline,trae,aider --balanced "$MULTIHOST_ROOT" >/dev/null
for rel in CLAUDE.md .cursorrules .opencode/rules.md .windsurfrules .github/copilot-instructions.md .clinerules/promptkit.md .traerules CONVENTIONS.md; do
    if [[ ! -f "$MULTIHOST_ROOT/$rel" ]]; then
        echo "multi-host install missing $rel" >&2
        exit 1
    fi
    if [[ "$(grep -c 'PROMPTKIT_START' "$MULTIHOST_ROOT/$rel")" -ne 1 ]]; then
        echo "managed block missing or duplicated in $rel" >&2
        exit 1
    fi
done
# Issue #764: the gemini host resolves to AGENTS.md, so a multi-host install must
# not also write GEMINI.md — agy would inject the same directive twice.
if [[ -e "$MULTIHOST_ROOT/GEMINI.md" ]]; then
    echo "multi-host install wrote GEMINI.md; the gemini host must resolve to AGENTS.md" >&2
    exit 1
fi
if [[ "$(grep -c 'PROMPTKIT_START' "$MULTIHOST_ROOT/AGENTS.md")" -ne 1 ]]; then
    echo "managed block missing or duplicated in AGENTS.md" >&2
    exit 1
fi

# Host selection: --host=gemini alone resolves to AGENTS.md and writes no GEMINI.md (Issue #764)
# The multi-host case above would still pass if a single-host install regressed, because the
# gemini entry is one of nine; this asserts the direct case the bug actually shipped in.
GEMINIHOST_ROOT="$TEST_ROOT/geminihost"
mkdir -p "$GEMINIHOST_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=gemini --balanced "$GEMINIHOST_ROOT" >/dev/null
if [[ ! -f "$GEMINIHOST_ROOT/AGENTS.md" ]]; then
    echo "--host=gemini did not write AGENTS.md" >&2
    exit 1
fi
if [[ "$(grep -c 'PROMPTKIT_START' "$GEMINIHOST_ROOT/AGENTS.md")" -ne 1 ]]; then
    echo "--host=gemini wrote a missing or duplicated managed block in AGENTS.md" >&2
    exit 1
fi
if [[ -e "$GEMINIHOST_ROOT/GEMINI.md" ]]; then
    echo "--host=gemini wrote GEMINI.md; the gemini host must resolve to AGENTS.md" >&2
    exit 1
fi

# Issue #764 review: a PRE-EXISTING GEMINI.md must not be picked up as an injection
# target. The scan used to list GEMINI.md among the candidate agent files, so any
# project that already had one got the directive written into it on every install —
# including an unmanaged file the user wrote themselves, which the installer then
# described as "a managed block from an earlier install".
SEEDED_ROOT="$TEST_ROOT/seededgemini"
mkdir -p "$SEEDED_ROOT"
printf '# My own gemini notes\n\nhand-written, never managed by PromptKit\n' > "$SEEDED_ROOT/GEMINI.md"
seeded_before="$(cksum < "$SEEDED_ROOT/GEMINI.md")"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=gemini --balanced "$SEEDED_ROOT" >/dev/null
if [[ "$(cksum < "$SEEDED_ROOT/GEMINI.md")" != "$seeded_before" ]]; then
    echo "an unmanaged pre-existing GEMINI.md was modified by --host=gemini" >&2
    exit 1
fi
if [[ "$(grep -c 'PROMPTKIT_START' "$SEEDED_ROOT/GEMINI.md")" -ne 0 ]]; then
    echo "an unmanaged pre-existing GEMINI.md received a managed block" >&2
    exit 1
fi
if [[ "$(grep -c 'PROMPTKIT_START' "$SEEDED_ROOT/AGENTS.md")" -ne 1 ]]; then
    echo "--host=gemini with a pre-existing GEMINI.md did not write exactly one block to AGENTS.md" >&2
    exit 1
fi
# A managed GEMINI.md from an earlier install is left alone too: it is stale, not
# refreshed, so its old block must survive byte-for-byte rather than be rewritten.
LEGACY_ROOT="$TEST_ROOT/legacygemini"
mkdir -p "$LEGACY_ROOT"
{
    printf '<!-- PROMPTKIT_START -->\n'
    printf '## PromptKit OS\n'
    printf 'stale directive from an earlier install\n'
    printf '<!-- PROMPTKIT_END -->\n'
} > "$LEGACY_ROOT/GEMINI.md"
legacy_before="$(cksum < "$LEGACY_ROOT/GEMINI.md")"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=claude --balanced "$LEGACY_ROOT" >/dev/null
if [[ "$(cksum < "$LEGACY_ROOT/GEMINI.md")" != "$legacy_before" ]]; then
    echo "a legacy managed GEMINI.md was refreshed even though it is not a host target" >&2
    exit 1
fi
if ! grep -q 'stale directive from an earlier install' "$LEGACY_ROOT/GEMINI.md"; then
    echo "a legacy managed GEMINI.md lost its original block" >&2
    exit 1
fi
# The explicit --target escape hatch still reaches GEMINI.md when a project wants it.
TARGETED_ROOT="$TEST_ROOT/targetedgemini"
mkdir -p "$TARGETED_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=claude --balanced --target=GEMINI.md "$TARGETED_ROOT" >/dev/null
if [[ "$(grep -c 'PROMPTKIT_START' "$TARGETED_ROOT/GEMINI.md")" -ne 1 ]]; then
    echo "--target=GEMINI.md no longer writes the managed block" >&2
    exit 1
fi
# A DIRECTORY named GEMINI.md must not fail the install (the PowerShell twin used to
# throw from ReadAllText here, after it had already written every project file).
DIRGEMINI_ROOT="$TEST_ROOT/dirgemini"
mkdir -p "$DIRGEMINI_ROOT/GEMINI.md"
if ! HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=gemini --balanced "$DIRGEMINI_ROOT" >/dev/null 2>&1; then
    echo "a directory named GEMINI.md failed the install" >&2
    exit 1
fi
if [[ "$(grep -c 'PROMPTKIT_START' "$DIRGEMINI_ROOT/AGENTS.md")" -ne 1 ]]; then
    echo "a directory named GEMINI.md prevented the AGENTS.md install" >&2
    exit 1
fi

# Host probing: single unambiguous hit wins without flags (fake opencode only)
PROBE_ROOT="$TEST_ROOT/probehit"
FAKE_BIN="$TEST_ROOT/fakebin"
mkdir -p "$PROBE_ROOT" "$FAKE_BIN"
printf '#!/bin/sh\nexit 0\n' > "$FAKE_BIN/opencode"
chmod +x "$FAKE_BIN/opencode"
HOME="$FAKE_HOME" PATH="$FAKE_BIN:/usr/bin:/bin" PROMPTKIT_NO_INTERACTIVE=1 bash "$REPO_ROOT/init.sh" --balanced "$PROBE_ROOT" >/dev/null
[[ -f "$PROBE_ROOT/.opencode/rules.md" ]]
[[ ! -f "$PROBE_ROOT/CLAUDE.md" ]]

# Host probing: multiple hits fall back to deterministic legacy pair
printf '#!/bin/sh\nexit 0\n' > "$FAKE_BIN/aider"
chmod +x "$FAKE_BIN/aider"
MULTI_ROOT="$TEST_ROOT/probemulti"
mkdir -p "$MULTI_ROOT"
HOME="$FAKE_HOME" PATH="$FAKE_BIN:/usr/bin:/bin" PROMPTKIT_NO_INTERACTIVE=1 bash "$REPO_ROOT/init.sh" --balanced "$MULTI_ROOT" >/dev/null
[[ -f "$MULTI_ROOT/AGENTS.md" ]]
[[ -f "$MULTI_ROOT/CLAUDE.md" ]]
[[ ! -f "$MULTI_ROOT/.opencode/rules.md" ]]

# Add-host on existing install preserves content and injects exactly once
ADDHOST_ROOT="$TEST_ROOT/addhost"
mkdir -p "$ADDHOST_ROOT"
printf "# Mine\n" > "$ADDHOST_ROOT/AGENTS.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced "$ADDHOST_ROOT" >/dev/null
before_hash="$(sha256sum "$ADDHOST_ROOT/AGENTS.md" | cut -d' ' -f1)"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --add-host=claude "$ADDHOST_ROOT" >/dev/null
[[ -f "$ADDHOST_ROOT/CLAUDE.md" ]]
after_hash="$(sha256sum "$ADDHOST_ROOT/AGENTS.md" | cut -d' ' -f1)"
[[ "$before_hash" == "$after_hash" ]]
[[ "$(grep -c 'PROMPTKIT_START' "$ADDHOST_ROOT/CLAUDE.md")" -eq 1 ]]

# Custom target is created, injected once across re-runs, and rejects traversal
TARGET_ROOT="$TEST_ROOT/customtarget"
mkdir -p "$TARGET_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --target=docs/AI.md "$TARGET_ROOT" >/dev/null
[[ -f "$TARGET_ROOT/docs/AI.md" ]]
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --target=docs/AI.md "$TARGET_ROOT" >/dev/null
[[ "$(grep -c 'PROMPTKIT_START' "$TARGET_ROOT/docs/AI.md")" -eq 1 ]]
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --target=../evil "$TARGET_ROOT" >/dev/null 2>&1; then
    echo "Traversal --target=../evil was accepted; expected rejection." >&2
    exit 1
fi
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=bogus "$TARGET_ROOT" >/dev/null 2>&1; then
    echo "Unknown --host=bogus was accepted; expected rejection." >&2
    exit 1
fi

# A file path is rejected as the project root with the friendly error (-d / -PathType Container parity)
touch "$TEST_ROOT/plainfile.txt"
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" "$TEST_ROOT/plainfile.txt" >/dev/null 2>&1; then
    echo "A file path was accepted as the project root; expected rejection." >&2
    exit 1
fi

# '..' inside a legitimate filename is accepted (segment matching, not substring)
DOTDOT_ROOT="$TEST_ROOT/dotdotname"
mkdir -p "$DOTDOT_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --target=docs/v1..v2.md "$DOTDOT_ROOT" >/dev/null
[[ -f "$DOTDOT_ROOT/docs/v1..v2.md" ]]
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --target=docs/v1..v2.md "$DOTDOT_ROOT" >/dev/null
[[ "$(grep -c 'PROMPTKIT_START' "$DOTDOT_ROOT/docs/v1..v2.md")" -eq 1 ]]

# Test: trailing '..' segment is rejected (../evil only pinned the leading segment)
TRAILING_ROOT="$TEST_ROOT/trailingdotdot"
mkdir -p "$TRAILING_ROOT"
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --target=docs/.. "$TRAILING_ROOT" >/dev/null 2>&1; then
    echo "Trailing --target=docs/.. was accepted; expected rejection." >&2
    exit 1
fi

# Test 21a: unknown flag fails closed before any file is created (AC-1)
PARSER_UNKNOWN="$TEST_ROOT/parser_unknown_flag"
mkdir -p "$PARSER_UNKNOWN"
set +e
parser_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --unknown-flag "$PARSER_UNKNOWN" 2>&1)"
parser_status=$?
set -e
[[ "$parser_status" -eq 1 ]]
grep -qF -- 'Unknown flag: --unknown-flag' <<< "$parser_out"
grep -qF -- 'Use --help for usage.' <<< "$parser_out"
[[ -z "$(ls -A "$PARSER_UNKNOWN")" ]]

# Test 21b: unknown tracking value fails closed instead of installing (AC-1)
PARSER_TRACKING="$TEST_ROOT/parser_unknown_tracking"
mkdir -p "$PARSER_TRACKING"
set +e
parser_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --tracking=invalid "$PARSER_TRACKING" 2>&1)"
parser_status=$?
set -e
[[ "$parser_status" -eq 1 ]]
grep -qF -- 'Unknown tracking: invalid (use local|github|jira|linear)' <<< "$parser_out"
[[ -z "$(ls -A "$PARSER_TRACKING")" ]]

# Test 21c: two positional project roots fail closed instead of installing into either (AC-1)
PARSER_MULTI_A="$TEST_ROOT/parser_multi_a"
PARSER_MULTI_B="$TEST_ROOT/parser_multi_b"
mkdir -p "$PARSER_MULTI_A" "$PARSER_MULTI_B"
set +e
parser_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" "$PARSER_MULTI_A" "$PARSER_MULTI_B" 2>&1)"
parser_status=$?
set -e
[[ "$parser_status" -eq 1 ]]
grep -qE 'Multiple project roots provided: .*parser_multi_a and .*parser_multi_b' <<< "$parser_out"
[[ -z "$(ls -A "$PARSER_MULTI_A")" ]]
[[ -z "$(ls -A "$PARSER_MULTI_B")" ]]

# Test 21d: --help and -h are byte-identical and document every option (AC-1)
help_long="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --help)"
help_short="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" -h)"
[[ "$help_long" == "$help_short" ]]
grep -qF -- 'Usage: ./init.sh [options] [project-root]' <<< "$help_long"
for help_option in --lite --balanced --turbo --experimental --tracking= --host= --add-host= --reconfigure --target= --help; do
    grep -qF -- "$help_option" <<< "$help_long"
done
grep -qF -- '-h, --help' <<< "$help_long"

# Test 21e: the two engines document the same option set (init.sh help vs init.ps1 Show-InitHelp)
sh_help_options="$(grep -oE -- '--[a-z][a-z0-9-]*(=[^ ]*)?' <<< "$help_long" | sed 's/=.*//' | sort -u)"
ps1_help_options="$(awk '/^function Show-InitHelp \{/{flag=1;next} flag&&/^\}/{exit} flag' "$REPO_ROOT/init.ps1" | grep -oE -- '--[a-z][a-z0-9-]*(=[^ ]*)?' | sed 's/=.*//' | sort -u)"
[[ -n "$sh_help_options" ]]
[[ -n "$ps1_help_options" ]]
if [[ "$sh_help_options" != "$ps1_help_options" ]]; then
    echo "init.sh and init.ps1 document different option sets." >&2
    diff <(printf '%s\n' "$sh_help_options") <(printf '%s\n' "$ps1_help_options") >&2 || true
    exit 1
fi

# Test: Inline marker example in preamble survives without deleting intervening user prose
INLINE_ROOT="$TEST_ROOT/inlineexample"
mkdir -p "$INLINE_ROOT"
cat > "$INLINE_ROOT/AGENTS.md" <<'EOF'
# Project Instructions

Note: do not remove <!-- PROMPTKIT_START --> manually.

Intervening critical user prose that must be preserved.

<!-- PROMPTKIT_START -->
old directive
<!-- PROMPTKIT_END -->

Trailing footer prose.
EOF
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" "$INLINE_ROOT" >/dev/null
grep -q 'Note: do not remove <!-- PROMPTKIT_START --> manually\.' "$INLINE_ROOT/AGENTS.md"
grep -q '^Intervening critical user prose that must be preserved\.$' "$INLINE_ROOT/AGENTS.md"
grep -q '^Trailing footer prose\.$' "$INLINE_ROOT/AGENTS.md"

# Test: Directive block at the very beginning of the file (line 0)
STARTZERO_ROOT="$TEST_ROOT/startzero"
mkdir -p "$STARTZERO_ROOT"
cat > "$STARTZERO_ROOT/AGENTS.md" <<'EOF'
<!-- PROMPTKIT_START -->
old directive
<!-- PROMPTKIT_END -->

User postamble content.
EOF
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" "$STARTZERO_ROOT" >/dev/null
[[ "$(head -n 1 "$STARTZERO_ROOT/AGENTS.md")" == "<!-- PROMPTKIT_START -->" ]]
grep -q '^User postamble content\.$' "$STARTZERO_ROOT/AGENTS.md"

# Test: Directive block at the very end of the file with no trailing newline
ENDNONL_ROOT="$TEST_ROOT/endnonl"
mkdir -p "$ENDNONL_ROOT"
printf 'User preamble content.\n\n<!-- PROMPTKIT_START -->\nold directive\n<!-- PROMPTKIT_END -->' > "$ENDNONL_ROOT/AGENTS.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" "$ENDNONL_ROOT" >/dev/null
grep -q '^User preamble content\.$' "$ENDNONL_ROOT/AGENTS.md"
[[ "$(tail -n 1 "$ENDNONL_ROOT/AGENTS.md")" == "<!-- PROMPTKIT_END -->" ]]

# Test 22: Destination escape containment (F04 - P2)
ESCAPE_ROOT="$TEST_ROOT/escape_project"
OUTSIDE_DIR="$TEST_ROOT/outside"
mkdir -p "$ESCAPE_ROOT" "$OUTSIDE_DIR"
echo "sensitive external file" > "$OUTSIDE_DIR/secret.md"
ln -s "$OUTSIDE_DIR/secret.md" "$ESCAPE_ROOT/AGENTS.md"
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" "$ESCAPE_ROOT" >/dev/null 2>&1; then
    echo "Expected external symlink destination to be rejected; was accepted." >&2
    exit 1
fi
[[ "$(cat "$OUTSIDE_DIR/secret.md")" == "sensitive external file" ]]

# Test 22b: Linked parent directory with target escaping containment (independent root)
ESCAPE_ROOT_2="$TEST_ROOT/escape_project_2"
OUTSIDE_DIR_2="$TEST_ROOT/outside_2"
mkdir -p "$ESCAPE_ROOT_2/real_docs" "$OUTSIDE_DIR_2"
ln -s "$OUTSIDE_DIR_2" "$ESCAPE_ROOT_2/linked_docs"
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --target=linked_docs/AI.md "$ESCAPE_ROOT_2" >/dev/null 2>&1; then
    echo "Expected target in linked external parent directory to be rejected; was accepted." >&2
    exit 1
fi
[[ ! -f "$OUTSIDE_DIR_2/AI.md" ]]

# Test 22c: Canonicalization fallback without realpath (R2 - P2)
NO_REALPATH_DIR="$TEST_ROOT/bin_no_realpath"
mkdir -p "$NO_REALPATH_DIR"
for cmd in awk sed grep cat cp mv rm touch mkdir chmod date sha256sum cut head tail printf; do
    cmd_path="$(command -v "$cmd" || true)"
    [[ -n "$cmd_path" ]] && ln -s "$cmd_path" "$NO_REALPATH_DIR/$cmd"
done
ESCAPE_ROOT_3="$TEST_ROOT/escape_project_3"
OUTSIDE_DIR_3="$TEST_ROOT/outside_3"
mkdir -p "$ESCAPE_ROOT_3" "$OUTSIDE_DIR_3"
echo "secret" > "$OUTSIDE_DIR_3/secret.md"
ln -s "$OUTSIDE_DIR_3/secret.md" "$ESCAPE_ROOT_3/AGENTS.md"
if HOME="$FAKE_HOME" PATH="$NO_REALPATH_DIR" bash "$REPO_ROOT/init.sh" "$ESCAPE_ROOT_3" >/dev/null 2>&1; then
    echo "Expected escape to be rejected even without realpath command; was accepted." >&2
    exit 1
fi
[[ "$(cat "$OUTSIDE_DIR_3/secret.md")" == "secret" ]]

# Test 23: Multiple custom targets with spaces, brackets, commas, and rejected overlaps (F06, R6, R7, R8, R9)
SPACES_ROOT="$TEST_ROOT/spaces_and_globs"
mkdir -p "$SPACES_ROOT/docs"
# Unmarked file with 3 trailing newlines to verify byte-preservation (R9 - P2)
printf "Header line\n\n\n" > "$SPACES_ROOT/docs/unmarked.md"

HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" \
    --target="docs/path with spaces/custom instructions.md" \
    --target="docs/[special-rules]/ai.md" \
    --target="docs/AI,Rules.md" \
    --target="docs/unmarked.md" \
    "$SPACES_ROOT" >/dev/null

[[ -f "$SPACES_ROOT/docs/path with spaces/custom instructions.md" ]]
[[ -f "$SPACES_ROOT/docs/[special-rules]/ai.md" ]]
[[ -f "$SPACES_ROOT/docs/AI,Rules.md" ]]
grep -q '^<!-- PROMPTKIT_START -->$' "$SPACES_ROOT/docs/path with spaces/custom instructions.md"
grep -q '^<!-- PROMPTKIT_START -->$' "$SPACES_ROOT/docs/[special-rules]/ai.md"
grep -q '^<!-- PROMPTKIT_START -->$' "$SPACES_ROOT/docs/AI,Rules.md"

# Verify unmarked.md preserved its original blank lines (R9 - P2)
head -n 3 "$SPACES_ROOT/docs/unmarked.md" | grep -q '^Header line$'

# Verify managed destination overlap rejection (R6 - P2)
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --target=PROMPTKIT.md "$SPACES_ROOT" >/dev/null 2>&1; then
    echo "Expected --target=PROMPTKIT.md to be rejected; was accepted." >&2
    exit 1
fi

# Verify directory target rejection (R7 - P2)
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --target=docs "$SPACES_ROOT" >/dev/null 2>&1; then
    echo "Expected --target=docs (directory) to be rejected; was accepted." >&2
    exit 1
fi

# Test 24: Cline existing file layout, update, and --add-host=cline rerun (F05 - P2)
CLINE_ROOT="$TEST_ROOT/cline_file_layout"
mkdir -p "$CLINE_ROOT"
cat > "$CLINE_ROOT/.clinerules" <<'EOF'
# Cline instructions
<!-- PROMPTKIT_START -->
old directive
<!-- PROMPTKIT_END -->
EOF
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --add-host=cline "$CLINE_ROOT" >/dev/null
[[ -f "$CLINE_ROOT/.clinerules" ]]
[[ ! -d "$CLINE_ROOT/.clinerules" ]]
grep -q '^# Cline instructions$' "$CLINE_ROOT/.clinerules"
grep -q '## PromptKit OS: Engineering Operating System' "$CLINE_ROOT/.clinerules"

# Test 25: Transactional atomicity: pre-validation failure and commit-time write failure rollback (F07 - P2, R5 - P2)
TX_ROOT="$TEST_ROOT/transactional_preservation"
mkdir -p "$TX_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --lite "$TX_ROOT" >/dev/null
grep -q '^profile: lite$' "$TX_ROOT/PROMPTKIT.md"

# Part A: Pre-validation failure (reversed markers)
cat > "$TX_ROOT/CLAUDE.md" <<'EOF'
# Claude instructions
<!-- PROMPTKIT_END -->
reversed body
<!-- PROMPTKIT_START -->
EOF

agents_before_hash="$(sha256sum "$TX_ROOT/AGENTS.md" | cut -d' ' -f1)"
claude_before_hash="$(sha256sum "$TX_ROOT/CLAUDE.md" | cut -d' ' -f1)"
profile_before_hash="$(sha256sum "$TX_ROOT/PROMPTKIT.md" | cut -d' ' -f1)"

if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced "$TX_ROOT" >/dev/null 2>&1; then
    echo "Expected transactional update to fail on malformed second target; succeeded." >&2
    exit 1
fi

[[ "$agents_before_hash" == "$(sha256sum "$TX_ROOT/AGENTS.md" | cut -d' ' -f1)" ]]
[[ "$claude_before_hash" == "$(sha256sum "$TX_ROOT/CLAUDE.md" | cut -d' ' -f1)" ]]
[[ "$profile_before_hash" == "$(sha256sum "$TX_ROOT/PROMPTKIT.md" | cut -d' ' -f1)" ]]
grep -q '^profile: lite$' "$TX_ROOT/PROMPTKIT.md"

# Part B: Commit-time write failure rollback (R5 - P2)
# Remove the malformed CLAUDE.md and install valid CLAUDE.md
rm -f "$TX_ROOT/CLAUDE.md"
mkdir -p "$TX_ROOT/readonly_dir"
touch "$TX_ROOT/readonly_dir/locked.md"
chmod 555 "$TX_ROOT/readonly_dir" # makes locked.md unwritable / uncreatable on write

agents_pre_hash="$(sha256sum "$TX_ROOT/AGENTS.md" | cut -d' ' -f1)"
profile_pre_hash="$(sha256sum "$TX_ROOT/PROMPTKIT.md" | cut -d' ' -f1)"

# Update with a valid target and a target inside the unwritable directory
if HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --target=readonly_dir/new_target.md "$TX_ROOT" >/dev/null 2>&1; then
    echo "Expected commit-time write failure on unwritable directory; succeeded." >&2
    chmod 755 "$TX_ROOT/readonly_dir"
    exit 1
fi
chmod 755 "$TX_ROOT/readonly_dir"

# Verify rollback restored PROMPTKIT.md and AGENTS.md
[[ "$agents_pre_hash" == "$(sha256sum "$TX_ROOT/AGENTS.md" | cut -d' ' -f1)" ]]
[[ "$profile_pre_hash" == "$(sha256sum "$TX_ROOT/PROMPTKIT.md" | cut -d' ' -f1)" ]]
grep -q '^profile: lite$' "$TX_ROOT/PROMPTKIT.md"

# Test 26: 0600 permissions survive update, including internal symlinks (F10 - P2, R1 - P1)
PERM_ROOT="$TEST_ROOT/perm_test"
mkdir -p "$PERM_ROOT"
cat > "$PERM_ROOT/private_target.md" <<'EOF'
# Private instructions
<!-- PROMPTKIT_START -->
old directive
<!-- PROMPTKIT_END -->
EOF
chmod 600 "$PERM_ROOT/private_target.md"
ln -s "private_target.md" "$PERM_ROOT/AGENTS.md"

HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" "$PERM_ROOT" >/dev/null
perm_after="$(stat -L -c '%a' "$PERM_ROOT/AGENTS.md" 2>/dev/null || stat -L -f '%Lp' "$PERM_ROOT/AGENTS.md" 2>/dev/null)"
target_perm_after="$(stat -c '%a' "$PERM_ROOT/private_target.md" 2>/dev/null || stat -f '%Lp' "$PERM_ROOT/private_target.md" 2>/dev/null)"

[[ "$perm_after" == "600" ]]
[[ "$target_perm_after" == "600" ]]

# --- Install-door structural assert (scripts/check-setup-assert.sh, #549) ---
# A kit copy is a complete engine tree with no .git; each door differs only in
# how that tree is presented. Every scenario asserts the exact ASSERT
# classification line(s), the installer exit code, and the success banner.

ASSERT_KIT_MASTER=""
copy_kit() {
    local dest="$1"
    if [[ -z "$ASSERT_KIT_MASTER" || ! -d "$ASSERT_KIT_MASTER" ]]; then
        ASSERT_KIT_MASTER="$TEST_ROOT/_assert_kit_master"
        mkdir -p "$ASSERT_KIT_MASTER"
        tar -C "$REPO_ROOT" \
            --exclude=.git --exclude=.codegraph \
            --exclude=./docs --exclude=./benchmarks --exclude=./examples --exclude=./scripts/tests \
            --exclude='*/.git' \
            -cf - . | tar -C "$ASSERT_KIT_MASTER" -xf -
    fi
    mkdir -p "$dest"
    cp -R "$ASSERT_KIT_MASTER/." "$dest/"
}

# Stage a COMPLETE kit at <project>/.promptkit: the installer plus every row of
# scripts/setup-assert-files.txt. That manifest is the single definition of a
# complete kit — the installer reads it to decide whether a staged copy is
# usable, and scripts/check-setup-assert.sh validates the same rows — so the
# fixtures derive the staged set from it instead of hard-coding a second list
# that could drift out of step with the installer.
stage_complete_kit() {
    local project="$1" kit="$2" rel kind
    mkdir -p "$project/.promptkit"
    cp "$kit/init.sh" "$project/.promptkit/init.sh"
    while IFS='|' read -r rel kind; do
        rel="${rel%$'\r'}"
        kind="${kind%$'\r'}"
        if [[ -z "$rel" || "$rel" == \#* ]]; then
            continue
        fi
        if [[ "$kind" == "dir" ]]; then
            mkdir -p "$project/.promptkit/$rel"
            cp -R "$kit/$rel/." "$project/.promptkit/$rel/"
        else
            mkdir -p "$project/.promptkit/$(dirname "$rel")"
            cp "$kit/$rel" "$project/.promptkit/$rel"
        fi
    done < "$kit/scripts/setup-assert-files.txt"
}

# The installer and the install-door assert both print a recovery command, and
# these tests EXECUTE it instead of matching it. Six review rounds each found a
# new defect in a hand-written recovery string that a test only pattern-matched,
# so the subject here is the command's effect: run the printed line verbatim and
# assert the resulting submodule state.
printed_recovery_command() {
    sed -n 's/^   Restore it in place: //p' <<<"$1" | head -n 1
}

# The assert prints its command inside a prose remedy, so pull the command out of
# the sentence rather than restating it here.
printed_assert_recovery_command() {
    grep -o 'git submodule update --init --force [^,]*' <<<"$1" | head -n 1
}

# Run the printed command from the project root. GIT_ALLOW_PROTOCOL=file lets a
# fixture submodule whose origin is a local path be fetched without weakening
# the fixture's own configuration.
run_recovery_command() {
    local host="$1" cmd="$2"
    local -a words
    read -r -a words <<<"$cmd"
    ( cd "$host" && env GIT_ALLOW_PROTOCOL=file "${words[@]}" ) >/dev/null 2>&1
}

# The first column of "git submodule status": ' ' in sync, '-' not initialized,
# '+' drifted, 'U' conflicted.
submodule_prefix() {
    local host="$1" out
    out=$(git -C "$host" submodule status -- .promptkit 2>/dev/null) || return 1
    printf '%s' "${out:0:1}"
}

# Test 27: courier door — complete kit tree with no .git classifies as courier
COURIER_PROJ="$TEST_ROOT/assert_courier_project"
COURIER_KIT="$TEST_ROOT/assert_courier_kit"
copy_kit "$COURIER_KIT"
mkdir -p "$COURIER_PROJ"
if courier_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$COURIER_KIT/init.sh" --balanced "$COURIER_PROJ" 2>&1)"; then
    courier_rc=0
else
    courier_rc=$?
fi
[[ "$courier_rc" -eq 0 ]]
grep -q '^ASSERT|courier|tree|OK$' <<<"$courier_out"
grep -q 'PromptKit OS successfully configured' <<<"$courier_out"

# Test 28: partial-copy door — missing manifest files FAIL loudly without rollback
PARTIAL_PROJ="$TEST_ROOT/assert_partial_project"
PARTIAL_KIT="$TEST_ROOT/assert_partial_kit"
copy_kit "$PARTIAL_KIT"
rm -f "$PARTIAL_KIT/workflows/route.md" "$PARTIAL_KIT/templates/project-profile-template.md"
mkdir -p "$PARTIAL_PROJ"
if partial_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$PARTIAL_KIT/init.sh" --balanced "$PARTIAL_PROJ" 2>&1)"; then
    partial_rc=0
else
    partial_rc=$?
fi
[[ "$partial_rc" -eq 1 ]]
grep -q '^ASSERT|partial-copy|missing:templates/project-profile-template.md|FAIL$' <<<"$partial_out"
grep -q '^ASSERT|partial-copy|missing:workflows/route.md|FAIL$' <<<"$partial_out"
grep -q '^ASSERT|partial-copy|remedy|' <<<"$partial_out"
if grep -q 'PromptKit OS successfully configured' <<<"$partial_out"; then
    echo "Expected no success banner on partial-copy failure." >&2
    exit 1
fi
[[ -f "$PARTIAL_PROJ/PROMPTKIT.md" ]]

# Test 29: direct-clone door — kit carrying its own .git resolves to itself
DIRECT_PROJ="$TEST_ROOT/assert_direct_project"
DIRECT_KIT="$TEST_ROOT/assert_direct_kit"
copy_kit "$DIRECT_KIT"
git -C "$DIRECT_KIT" init -q
mkdir -p "$DIRECT_PROJ"
if direct_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$DIRECT_KIT/init.sh" --balanced "$DIRECT_PROJ" 2>&1)"; then
    direct_rc=0
else
    direct_rc=$?
fi
[[ "$direct_rc" -eq 0 ]]
grep -q '^ASSERT|direct-clone|repository|OK$' <<<"$direct_out"
grep -q 'PromptKit OS successfully configured' <<<"$direct_out"

# Test 30: submodule door — host repo with a real .promptkit git submodule
SUB_KITREPO="$TEST_ROOT/assert_sub_kitrepo"
SUB_HOST="$TEST_ROOT/assert_sub_host"
copy_kit "$SUB_KITREPO"
git -C "$SUB_KITREPO" init -q
git -C "$SUB_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$SUB_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$SUB_HOST"
git -C "$SUB_HOST" init -q
git -C "$SUB_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$SUB_KITREPO" .promptkit
if sub_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$SUB_HOST/.promptkit/init.sh" --balanced "$SUB_HOST" 2>&1)"; then
    sub_rc=0
else
    sub_rc=$?
fi
[[ "$sub_rc" -eq 0 ]]
grep -q '^ASSERT|submodule|status|OK$' <<<"$sub_out"
grep -q 'PromptKit OS successfully configured' <<<"$sub_out"
# The submodule door stages the kit at .promptkit/, so the relative upgrade
# hint must still be advertised there (dangling-kit coverage lives in test 36).
grep -qF '.promptkit/init.sh' <<<"$sub_out"

# Test 31: standalone door — kit run in place with PROJECT_ROOT == SCRIPT_DIR
STANDALONE_KIT="$TEST_ROOT/standalone_kit"
copy_kit "$STANDALONE_KIT"
if standalone_out="$(cd "$STANDALONE_KIT" && PROMPTKIT_NO_INTERACTIVE=1 bash ./init.sh --balanced 2>&1)"; then
    standalone_rc=0
else
    standalone_rc=$?
fi
[[ "$standalone_rc" -eq 0 ]]
grep -q '^ASSERT|standalone|tree|OK$' <<<"$standalone_out"
grep -q 'PromptKit OS successfully configured' <<<"$standalone_out"

# Test 31a: kit root == project root renders a relative kit reference. "KIT"
# has no shorter relative form than "."; an absolute value is rendered by the
# template as ".//abs/path", which is not a path.
grep -qF '(`./.`)' "$STANDALONE_KIT/AGENTS.md"
if grep -qF './/' "$STANDALONE_KIT/AGENTS.md" || grep -qF "$STANDALONE_KIT" "$STANDALONE_KIT/AGENTS.md"; then
    echo "Standalone kit rendered an absolute kit reference." >&2
    exit 1
fi

# Test 31b: the kit reference is compared with a path boundary, not a bare
# string prefix. Kit "$X/kitref_project-kit" merely starts with project root
# "$X/kitref_project"; treating that as "kit is inside the project" leaves the
# absolute source path in KIT_DIR_REL, so the directive carries a foreign
# "./abs" path and the banner advertises an external upgrade path.
KITREF_PROJ="$TEST_ROOT/kitref_project"
KITREF_KIT="$TEST_ROOT/kitref_project-kit"
copy_kit "$KITREF_KIT"
mkdir -p "$KITREF_PROJ"
[[ "$KITREF_KIT" == "$KITREF_PROJ"* ]]
if kitref_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$KITREF_KIT/init.sh" --balanced "$KITREF_PROJ" 2>&1)"; then
    kitref_rc=0
else
    kitref_rc=$?
fi
[[ "$kitref_rc" -eq 0 ]]
grep -qF '(`./.promptkit`)' "$KITREF_PROJ/AGENTS.md"
if grep -qF './/' "$KITREF_PROJ/AGENTS.md" || grep -qF "$KITREF_KIT" "$KITREF_PROJ/AGENTS.md"; then
    echo "Sibling kit directory leaked into the directive: kit reference is not path-bounded." >&2
    exit 1
fi
# The sibling-kit scenario leaves .promptkit/ unstaged in the project, so the
# summary warns about the dangling kit reference instead of advertising an
# upgrade path that does not exist there.
grep -qF 'not staged at .promptkit/' <<<"$kitref_out"
if grep -qF "$KITREF_KIT/init.sh" <<<"$kitref_out"; then
    echo "Sibling kit directory leaked into the upgrade hint." >&2
    exit 1
fi

# Test 32: explicit opt-out — PROMPTKIT_NO_PREFLIGHT=1 skips the assert
OPTOUT_PROJ="$TEST_ROOT/assert_optout_project"
OPTOUT_KIT="$TEST_ROOT/assert_optout_kit"
copy_kit "$OPTOUT_KIT"
mkdir -p "$OPTOUT_PROJ"
if optout_out="$(PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash "$OPTOUT_KIT/init.sh" --balanced "$OPTOUT_PROJ" 2>&1)"; then
    optout_rc=0
else
    optout_rc=$?
fi
[[ "$optout_rc" -eq 0 ]]
grep -q '^ASSERT|skipped|USER_OPT_OUT|SKIP$' <<<"$optout_out"
grep -q 'PromptKit OS successfully configured' <<<"$optout_out"

# Test 33: unexpected git status — a failing git probe is INCOMPLETE, not OK
GITFAIL_FAKE="$TEST_ROOT/assert_fake_git_bin"
GITFAIL_PROJ="$TEST_ROOT/assert_gitfail_project"
GITFAIL_KIT="$TEST_ROOT/assert_gitfail_kit"
copy_kit "$GITFAIL_KIT"
git -C "$GITFAIL_KIT" init -q
mkdir -p "$GITFAIL_FAKE" "$GITFAIL_PROJ"
printf '#!/usr/bin/env bash\nexit 42\n' > "$GITFAIL_FAKE/git"
chmod +x "$GITFAIL_FAKE/git"
if gitfail_out="$(PATH="$GITFAIL_FAKE:$PATH" PROMPTKIT_NO_INTERACTIVE=1 bash "$GITFAIL_KIT/init.sh" --balanced "$GITFAIL_PROJ" 2>&1)"; then
    gitfail_rc=0
else
    gitfail_rc=$?
fi
[[ "$gitfail_rc" -eq 2 ]]
grep -q '^ASSERT|unknown|host_git|INCOMPLETE$' <<<"$gitfail_out"
if grep -q 'PromptKit OS successfully configured' <<<"$gitfail_out"; then
    echo "Expected no success banner on INCOMPLETE assert." >&2
    exit 1
fi

# Test 34: GitHub template gate — .github PR/issue templates are created only
# when tracking is GitHub (or GitHub projection); a local-tracking install
# skips them instead of adding .github noise to a non-GitHub project.
GATE_PROJ="$TEST_ROOT/template_gate_project"
GATE_KIT="$TEST_ROOT/template_gate_kit"
copy_kit "$GATE_KIT"
mkdir -p "$GATE_PROJ"
if gate_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$GATE_KIT/init.sh" --balanced "$GATE_PROJ" 2>&1)"; then
    gate_rc=0
else
    gate_rc=$?
fi
[[ "$gate_rc" -eq 0 ]]
[[ ! -e "$GATE_PROJ/.github" ]]
grep -qF 'Skipped: .github PR/issue templates' <<<"$gate_out"
GATE_GH_PROJ="$TEST_ROOT/template_gate_github_project"
GATE_GH_KIT="$TEST_ROOT/template_gate_github_kit"
copy_kit "$GATE_GH_KIT"
mkdir -p "$GATE_GH_PROJ"
if gate_gh_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$GATE_GH_KIT/init.sh" --balanced --tracking=github "$GATE_GH_PROJ" 2>&1)"; then
    gate_gh_rc=0
else
    gate_gh_rc=$?
fi
[[ "$gate_gh_rc" -eq 0 ]]
[[ -f "$GATE_GH_PROJ/.github/pull_request_template.md" ]]
[[ -f "$GATE_GH_PROJ/.github/ISSUE_TEMPLATE/task.md" ]]
grep -qF 'Created: .github/pull_request_template.md' <<<"$gate_gh_out"
grep -qF 'Created: .github/ISSUE_TEMPLATE/task.md' <<<"$gate_gh_out"

# Test 35: freshness-aware hint — a fresh project (no tracked files) is told
# about pk:onboard repo intake; a project with committed code is not.
FRESH_PROJ="$TEST_ROOT/fresh_hint_project"
FRESH_KIT="$TEST_ROOT/fresh_hint_kit"
copy_kit "$FRESH_KIT"
mkdir -p "$FRESH_PROJ"
git -C "$FRESH_PROJ" init -q
if fresh_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$FRESH_KIT/init.sh" --balanced "$FRESH_PROJ" 2>&1)"; then
    fresh_rc=0
else
    fresh_rc=$?
fi
[[ "$fresh_rc" -eq 0 ]]
grep -qF 'Fresh project (no code yet)?' <<<"$fresh_out"
grep -qF 'pk:onboard' <<<"$fresh_out"
BUSY_PROJ="$TEST_ROOT/busy_hint_project"
BUSY_KIT="$TEST_ROOT/busy_hint_kit"
copy_kit "$BUSY_KIT"
mkdir -p "$BUSY_PROJ"
git -C "$BUSY_PROJ" init -q
printf 'fn main() {}\n' > "$BUSY_PROJ/main.rs"
git -C "$BUSY_PROJ" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$BUSY_PROJ" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture code"
if busy_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$BUSY_KIT/init.sh" --balanced "$BUSY_PROJ" 2>&1)"; then
    busy_rc=0
else
    busy_rc=$?
fi
[[ "$busy_rc" -eq 0 ]]
if grep -qF 'Fresh project (no code yet)?' <<<"$busy_out"; then
    echo "Install hint claimed a project with committed code is fresh." >&2
    exit 1
fi

# Test 35b: courier door freshness — the courier extracts the kit into
# .promptkit/ and stages it before running the installer, so the project is
# empty of project content even though .promptkit/ is tracked. The hint must
# still fire; counting the installer-owned tree as "code" would hide it in
# the flow a fresh project actually uses.
COURIER_FRESH_PROJ="$TEST_ROOT/courier_fresh_project"
COURIER_FRESH_KIT="$TEST_ROOT/courier_fresh_kit"
copy_kit "$COURIER_FRESH_KIT"
stage_complete_kit "$COURIER_FRESH_PROJ" "$COURIER_FRESH_KIT"
git -C "$COURIER_FRESH_PROJ" init -q
git -C "$COURIER_FRESH_PROJ" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
if courier_fresh_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$COURIER_FRESH_KIT/init.sh" --balanced "$COURIER_FRESH_PROJ" 2>&1)"; then
    courier_fresh_rc=0
else
    courier_fresh_rc=$?
fi
[[ "$courier_fresh_rc" -eq 0 ]]
grep -qF 'Fresh project (no code yet)?' <<<"$courier_fresh_out"
grep -qF 'pk:onboard' <<<"$courier_fresh_out"

# Test 35c: submodule door freshness — a submodule install adds a .promptkit
# gitlink and a .gitmodules entry, which are installer-owned rather than
# project content. The hint must still fire.
SUB_FRESH_PROJ="$TEST_ROOT/submodule_fresh_project"
SUB_FRESH_KIT="$TEST_ROOT/submodule_fresh_kit"
copy_kit "$SUB_FRESH_KIT"
mkdir -p "$SUB_FRESH_PROJ"
git -C "$SUB_FRESH_PROJ" init -q
git -C "$SUB_FRESH_PROJ" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q --allow-empty -m "fixture root"
sub_fresh_sha="$(git -C "$SUB_FRESH_PROJ" rev-parse HEAD)"
printf '[submodule ".promptkit"]\n\tpath = .promptkit\n\turl = https://example.invalid/kit.git\n' > "$SUB_FRESH_PROJ/.gitmodules"
git -C "$SUB_FRESH_PROJ" add .gitmodules
git -C "$SUB_FRESH_PROJ" update-index --add --cacheinfo "160000,$sub_fresh_sha,.promptkit"
if sub_fresh_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$SUB_FRESH_KIT/init.sh" --balanced "$SUB_FRESH_PROJ" 2>&1)"; then
    sub_fresh_rc=0
else
    sub_fresh_rc=$?
fi
[[ "$sub_fresh_rc" -eq 0 ]]
grep -qF 'Fresh project (no code yet)?' <<<"$sub_fresh_out"
grep -qF 'pk:onboard' <<<"$sub_fresh_out"

# Test 36: dangling-kit warning — when the engine runs from outside the
# project and nothing staged the kit at .promptkit/, the summary warns and
# suppresses the upgrade hint that points at the unstaged path. Lite profile
# is used so the suppressed "Upgrade anytime" hint is genuinely exercised
# (it is a lite-only summary line).
DANGLE_PROJ="$TEST_ROOT/dangle_hint_project"
DANGLE_KIT="$TEST_ROOT/dangle_hint_kit"
copy_kit "$DANGLE_KIT"
mkdir -p "$DANGLE_PROJ"
if dangle_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$DANGLE_KIT/init.sh" --lite "$DANGLE_PROJ" 2>&1)"; then
    dangle_rc=0
else
    dangle_rc=$?
fi
[[ "$dangle_rc" -eq 0 ]]
grep -qF 'not staged at .promptkit/' <<<"$dangle_out"
grep -qF 'Stage the kit:' <<<"$dangle_out"
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$dangle_out"; then
    echo "Upgrade hint points at an unstaged kit path." >&2
    exit 1
fi

# Test 36b: staged kit — when .promptkit/ carries a COMPLETE kit (the
# installer plus every row of scripts/setup-assert-files.txt), the relative
# upgrade hint is advertised and no dangling warning prints. Lite profile so
# the "Upgrade anytime" hint is genuinely exercised.
STAGED_PROJ="$TEST_ROOT/staged_hint_project"
STAGED_KIT="$TEST_ROOT/staged_hint_kit"
copy_kit "$STAGED_KIT"
stage_complete_kit "$STAGED_PROJ" "$STAGED_KIT"
if staged_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$STAGED_KIT/init.sh" --lite "$STAGED_PROJ" 2>&1)"; then
    staged_rc=0
else
    staged_rc=$?
fi
[[ "$staged_rc" -eq 0 ]]
grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$staged_out"
if grep -qF 'not staged at .promptkit/' <<<"$staged_out"; then
    echo "Dangling warning printed for a staged kit." >&2
    exit 1
fi
if grep -qF 'incomplete copy of the kit' <<<"$staged_out"; then
    echo "Incomplete-copy warning printed for a complete kit." >&2
    exit 1
fi

# Test 36c: partial kit — a .promptkit/ holding the installer but not the
# workflow entry point is a partial copy: the upgrade hint would point at
# pk:* commands that cannot resolve, so the warning must fire and the hint
# must be suppressed. The recovery advice must also match the state AND the
# door: this copy has no .git, so it is a courier install, which has no
# upstream to pull from and must be replaced — and the advice must warn that
# the removal deletes local edits and untracked files.
PARTIAL_PROJ="$TEST_ROOT/partial_hint_project"
PARTIAL_KIT="$TEST_ROOT/partial_hint_kit"
copy_kit "$PARTIAL_KIT"
mkdir -p "$PARTIAL_PROJ/.promptkit"
cp "$PARTIAL_KIT/init.sh" "$PARTIAL_PROJ/.promptkit/init.sh"
if partial_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$PARTIAL_KIT/init.sh" --lite "$PARTIAL_PROJ" 2>&1)"; then
    partial_rc=0
else
    partial_rc=$?
fi
[[ "$partial_rc" -eq 0 ]]
grep -qF 'incomplete copy of the kit' <<<"$partial_out"
grep -qF 'Replace it: rm -rf .promptkit' <<<"$partial_out"
grep -qF 'check .promptkit/ for local edits and untracked files first' <<<"$partial_out"
grep -qF -- '--force overlays the existing directory without cleaning it' <<<"$partial_out"
if grep -qF 'Restore it in place:' <<<"$partial_out"; then
    echo "Courier-door partial kit printed the submodule restore advice, which cannot work without a submodule." >&2
    exit 1
fi
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$partial_out"; then
    echo "Upgrade hint advertised from a partial kit copy." >&2
    exit 1
fi
if grep -qF 'Stage the kit:' <<<"$partial_out"; then
    echo "Partial kit printed the stage-from-scratch advice, which cannot succeed on a non-empty .promptkit/." >&2
    exit 1
fi

# Test 36d: the reviewer's tree — .promptkit/ holding exactly the installer and
# the workflow entry point. Both files exist, so a two-file check called this
# staged and advertised an upgrade path whose scripts/ directory was absent;
# the manifest-driven check must call it incomplete.
TWOFILE_PROJ="$TEST_ROOT/twofile_hint_project"
TWOFILE_KIT="$TEST_ROOT/twofile_hint_kit"
copy_kit "$TWOFILE_KIT"
mkdir -p "$TWOFILE_PROJ/.promptkit/workflows"
cp "$TWOFILE_KIT/init.sh" "$TWOFILE_PROJ/.promptkit/init.sh"
cp "$TWOFILE_KIT/workflows/route.md" "$TWOFILE_PROJ/.promptkit/workflows/route.md"
if twofile_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$TWOFILE_KIT/init.sh" --lite "$TWOFILE_PROJ" 2>&1)"; then
    twofile_rc=0
else
    twofile_rc=$?
fi
[[ "$twofile_rc" -eq 0 ]]
grep -qF 'incomplete copy of the kit' <<<"$twofile_out"
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$twofile_out"; then
    echo "Upgrade hint advertised from a two-file kit copy." >&2
    exit 1
fi

# Test 36e: a complete kit minus one manifest row is still incomplete. The
# scripts/ directory is the row a two-file copy misses, so removing it from an
# otherwise complete stage must flip the verdict back to incomplete.
MISSINGROW_PROJ="$TEST_ROOT/missingrow_hint_project"
MISSINGROW_KIT="$TEST_ROOT/missingrow_hint_kit"
copy_kit "$MISSINGROW_KIT"
stage_complete_kit "$MISSINGROW_PROJ" "$MISSINGROW_KIT"
rm -rf "$MISSINGROW_PROJ/.promptkit/scripts"
if missingrow_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$MISSINGROW_KIT/init.sh" --lite "$MISSINGROW_PROJ" 2>&1)"; then
    missingrow_rc=0
else
    missingrow_rc=$?
fi
[[ "$missingrow_rc" -eq 0 ]]
grep -qF 'incomplete copy of the kit' <<<"$missingrow_out"
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$missingrow_out"; then
    echo "Upgrade hint advertised from a kit copy missing a manifest row." >&2
    exit 1
fi

# Test 36f: submodule door — the same incomplete copy, but installed as a git
# submodule. A submodule DOES have an upstream, so the recovery is an in-place
# restore, not a replacement: "git submodule update --init --force" checks the
# recorded commit out again, which brings back deleted kit files. The plain
# "--init" form does nothing once the recorded commit is already checked out,
# which is why the advice carries --force. The scenario runs the advertised
# command and asserts it actually restores the missing file.
SUBDOOR_KITREPO="$TEST_ROOT/subdoor_kitrepo"
SUBDOOR_HOST="$TEST_ROOT/subdoor_host"
SUBDOOR_RUNNER="$TEST_ROOT/subdoor_runner"
copy_kit "$SUBDOOR_KITREPO"
git -C "$SUBDOOR_KITREPO" init -q
git -C "$SUBDOOR_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$SUBDOOR_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$SUBDOOR_HOST"
git -C "$SUBDOOR_HOST" init -q
git -C "$SUBDOOR_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$SUBDOOR_KITREPO" .promptkit
# A real submodule records .git as a file (a gitdir pointer), not a directory.
[[ -f "$SUBDOOR_HOST/.promptkit/.git" ]]
rm -f "$SUBDOOR_HOST/.promptkit/workflows/debug.md"
copy_kit "$SUBDOOR_RUNNER"
if subdoor_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$SUBDOOR_RUNNER/init.sh" --lite "$SUBDOOR_HOST" 2>&1)"; then
    subdoor_rc=0
else
    subdoor_rc=$?
fi
[[ "$subdoor_rc" -eq 0 ]]
grep -qF 'incomplete copy of the kit' <<<"$subdoor_out"
grep -qF 'untracked files elsewhere in the kit are kept' <<<"$subdoor_out"
if grep -qF 'rm -rf .promptkit' <<<"$subdoor_out"; then
    echo "Submodule-door partial kit was told to delete a copy that can be restored in place." >&2
    exit 1
fi
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$subdoor_out"; then
    echo "Upgrade hint advertised from an incomplete submodule kit." >&2
    exit 1
fi
[[ ! -f "$SUBDOOR_HOST/.promptkit/workflows/debug.md" ]]
# Execute the advice instead of matching it: the printed line must restore the
# deleted workflow and leave the submodule in sync with the recorded commit.
SUBDOOR_CMD="$(printed_recovery_command "$subdoor_out")"
[[ -n "$SUBDOOR_CMD" ]]
run_recovery_command "$SUBDOOR_HOST" "$SUBDOOR_CMD"
[[ -f "$SUBDOOR_HOST/.promptkit/workflows/debug.md" ]]
[[ "$(submodule_prefix "$SUBDOOR_HOST")" == " " ]]

# Test 36g: an EMPTY scripts/ directory satisfies the "scripts|dir" row and
# nothing else. The installer sources scripts/terminal-picker.sh before it
# parses an argument, so such a copy cannot run — it must be called incomplete
# instead of advertising an upgrade command that dies.
EMPTYSCRIPTS_PROJ="$TEST_ROOT/emptyscripts_hint_project"
EMPTYSCRIPTS_KIT="$TEST_ROOT/emptyscripts_hint_kit"
copy_kit "$EMPTYSCRIPTS_KIT"
stage_complete_kit "$EMPTYSCRIPTS_PROJ" "$EMPTYSCRIPTS_KIT"
rm -rf "$EMPTYSCRIPTS_PROJ/.promptkit/scripts"
mkdir -p "$EMPTYSCRIPTS_PROJ/.promptkit/scripts"
[[ -d "$EMPTYSCRIPTS_PROJ/.promptkit/scripts" ]]
[[ ! -f "$EMPTYSCRIPTS_PROJ/.promptkit/scripts/terminal-picker.sh" ]]
if emptyscripts_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$EMPTYSCRIPTS_KIT/init.sh" --lite "$EMPTYSCRIPTS_PROJ" 2>&1)"; then
    emptyscripts_rc=0
else
    emptyscripts_rc=$?
fi
[[ "$emptyscripts_rc" -eq 0 ]]
grep -qF 'incomplete copy of the kit' <<<"$emptyscripts_out"
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$emptyscripts_out"; then
    echo "Upgrade hint advertised from a kit copy with an empty scripts/ directory." >&2
    exit 1
fi

# Test 36h: a missing Lite workflow is incomplete too. The summary tells the
# user to run pk:route, pk:debug, pk:commit, pk:checkpoint, pk:sync and
# pk:profile, so a copy without workflows/debug.md cannot deliver what it
# advertises.
MISSINGWF_PROJ="$TEST_ROOT/missingwf_hint_project"
MISSINGWF_KIT="$TEST_ROOT/missingwf_hint_kit"
copy_kit "$MISSINGWF_KIT"
stage_complete_kit "$MISSINGWF_PROJ" "$MISSINGWF_KIT"
rm -f "$MISSINGWF_PROJ/.promptkit/workflows/debug.md"
if missingwf_out="$(PROMPTKIT_NO_INTERACTIVE=1 bash "$MISSINGWF_KIT/init.sh" --lite "$MISSINGWF_PROJ" 2>&1)"; then
    missingwf_rc=0
else
    missingwf_rc=$?
fi
[[ "$missingwf_rc" -eq 0 ]]
grep -qF 'incomplete copy of the kit' <<<"$missingwf_out"
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$missingwf_out"; then
    echo "Upgrade hint advertised from a kit copy missing a Lite workflow." >&2
    exit 1
fi

# Test 36i: a DEINITIALIZED submodule, seen by the install-door assert. "git
# submodule deinit" empties the directory but leaves the gitlink in the parent
# index, so the kit is still REGISTERED even though .promptkit/.git is gone.
# The assert validates the ENGINE tree, so an install run from a separate engine
# still succeeds (test 36j covers that path); point the assert at the staged
# copy to reach the state a user hits when they check .promptkit/ itself. The
# tree check runs before the door classification, so the verdict is
# partial-copy rather than submodule — what matters is that the remedy it
# prints actually restores the kit. The plain "update --remote --merge" form
# does not: it refuses with "Submodule path '.promptkit' not initialized /
# Maybe you want to use 'update --init'?", so the remedy carries --init and
# this scenario runs it.
DEINIT_KITREPO="$TEST_ROOT/deinit_kitrepo"
DEINIT_HOST="$TEST_ROOT/deinit_host"
DEINIT_RUNNER="$TEST_ROOT/deinit_runner"
copy_kit "$DEINIT_KITREPO"
git -C "$DEINIT_KITREPO" init -q
git -C "$DEINIT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$DEINIT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$DEINIT_HOST"
git -C "$DEINIT_HOST" init -q
git -C "$DEINIT_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$DEINIT_KITREPO" .promptkit
git -C "$DEINIT_HOST" submodule deinit -f .promptkit >/dev/null 2>&1
[[ -d "$DEINIT_HOST/.promptkit" ]]
[[ ! -e "$DEINIT_HOST/.promptkit/.git" ]]
[[ ! -f "$DEINIT_HOST/.promptkit/init.sh" ]]
copy_kit "$DEINIT_RUNNER"
if deinit_assert_out="$(bash "$DEINIT_RUNNER/scripts/check-setup-assert.sh" "$DEINIT_HOST" "$DEINIT_HOST/.promptkit" ".promptkit" 2>&1)"; then
    deinit_assert_rc=0
else
    deinit_assert_rc=$?
fi
[[ "$deinit_assert_rc" -eq 1 ]]
grep -q '^ASSERT|partial-copy|missing:workflows/route.md|FAIL$' <<<"$deinit_assert_out"
if grep -qF -- '--remote' <<<"$deinit_assert_out"; then
    echo "The assert remedy still carries --remote, which advances the checkout past the recorded gitlink." >&2
    exit 1
fi
DEINIT_CMD="$(printed_assert_recovery_command "$deinit_assert_out")"
[[ -n "$DEINIT_CMD" ]]
run_recovery_command "$DEINIT_HOST" "$DEINIT_CMD"
[[ -f "$DEINIT_HOST/.promptkit/init.sh" ]]
[[ "$(submodule_prefix "$DEINIT_HOST")" == " " ]]

# Test 36j: the same deinitialized submodule on the install path. The assert
# would exit before the summary, so the preflight is opted out (documented at
# PROMPTKIT_NO_PREFLIGHT) and the summary must classify the state as the
# submodule door and name the in-place restore. Before the door was read from
# the parent repository this printed the courier advice and the removal warning.
git -C "$DEINIT_HOST" submodule deinit -f .promptkit >/dev/null 2>&1
[[ ! -f "$DEINIT_HOST/.promptkit/init.sh" ]]
if deinit_out="$(PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash "$DEINIT_RUNNER/init.sh" --lite "$DEINIT_HOST" 2>&1)"; then
    deinit_rc=0
else
    deinit_rc=$?
fi
[[ "$deinit_rc" -eq 0 ]]
grep -qF 'incomplete copy of the kit' <<<"$deinit_out"
grep -qF 'the parent repository still records it' <<<"$deinit_out"
if grep -qF 'rm -rf .promptkit' <<<"$deinit_out"; then
    echo "A deinitialized submodule was told to delete a copy that can be restored in place." >&2
    exit 1
fi
if grep -qF 'Upgrade anytime: .promptkit/init.sh' <<<"$deinit_out"; then
    echo "Upgrade hint advertised from a deinitialized submodule." >&2
    exit 1
fi
DEINIT_INSTALL_CMD="$(printed_recovery_command "$deinit_out")"
[[ -n "$DEINIT_INSTALL_CMD" ]]
run_recovery_command "$DEINIT_HOST" "$DEINIT_INSTALL_CMD"
[[ -f "$DEINIT_HOST/.promptkit/workflows/debug.md" ]]
[[ "$(submodule_prefix "$DEINIT_HOST")" == " " ]]

# Test 36k: a REGISTERED submodule whose directory was DELETED. Nothing is
# staged, so the summary takes the "not staged" branch - but the parent
# repository still records the gitlink, so the advice is the in-place restore
# ("--init checks it out again"), not "git submodule add", which refuses an
# existing index entry with "fatal: '.promptkit' already exists in the index".
DELDIR_KITREPO="$TEST_ROOT/deldir_kitrepo"
DELDIR_HOST="$TEST_ROOT/deldir_host"
DELDIR_RUNNER="$TEST_ROOT/deldir_runner"
copy_kit "$DELDIR_KITREPO"
git -C "$DELDIR_KITREPO" init -q
git -C "$DELDIR_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$DELDIR_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$DELDIR_HOST"
git -C "$DELDIR_HOST" init -q
git -C "$DELDIR_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$DELDIR_KITREPO" .promptkit
rm -rf "$DELDIR_HOST/.promptkit"
[[ ! -d "$DELDIR_HOST/.promptkit" ]]
copy_kit "$DELDIR_RUNNER"
if deldir_out="$(PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash "$DELDIR_RUNNER/init.sh" --lite "$DELDIR_HOST" 2>&1)"; then
    deldir_rc=0
else
    deldir_rc=$?
fi
[[ "$deldir_rc" -eq 0 ]]
grep -qF 'the kit is not staged at .promptkit/' <<<"$deldir_out"
grep -qF 'the parent repository still records the submodule; --init checks it out again' <<<"$deldir_out"
if grep -qF 'Stage the kit:' <<<"$deldir_out"; then
    echo "A registered submodule with a deleted directory was told to run git submodule add, which refuses the existing index entry." >&2
    exit 1
fi
if grep -qF 'rm -rf .promptkit' <<<"$deldir_out"; then
    echo "A registered submodule with a deleted directory was told to delete nothing." >&2
    exit 1
fi
DELDIR_CMD="$(printed_recovery_command "$deldir_out")"
[[ -n "$DELDIR_CMD" ]]
run_recovery_command "$DELDIR_HOST" "$DELDIR_CMD"
[[ -f "$DELDIR_HOST/.promptkit/init.sh" ]]
[[ "$(submodule_prefix "$DELDIR_HOST")" == " " ]]

# Test 36l: the DRIFTED state ('+'). A submodule whose checkout has moved off
# the recorded gitlink is what "--remote" produces, and the old remedy
# recommended the very command that creates it. The printed command must clear
# the drift and land on the RECORDED commit, not on the remote tip.
#
# The advance also DROPS a manifest row, because the installer only prints
# recovery advice when the staged kit is incomplete: a drifted-but-complete kit
# still resolves every pk:* command, so the drift is the assert's report (36m)
# rather than the installer's. Pairing the two states here keeps the installer
# path exercised while still asserting that the command lands on the recorded
# commit instead of the remote tip.
DRIFT_KITREPO="$TEST_ROOT/drift_kitrepo"
DRIFT_HOST="$TEST_ROOT/drift_host"
DRIFT_RUNNER="$TEST_ROOT/drift_runner"
copy_kit "$DRIFT_KITREPO"
git -C "$DRIFT_KITREPO" init -q
git -C "$DRIFT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$DRIFT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$DRIFT_HOST"
git -C "$DRIFT_HOST" init -q
git -C "$DRIFT_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$DRIFT_KITREPO" .promptkit
# The gitlink is only recorded in a commit, so the host needs one before
# "rev-parse HEAD:.promptkit" can name the recorded commit.
git -C "$DRIFT_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "add kit"
DRIFT_RECORDED="$(git -C "$DRIFT_HOST" rev-parse HEAD:.promptkit)"
# Advance the kit upstream (dropping a manifest row), then move the checkout
# onto the new tip without touching the parent index: exactly the '+' state.
git -C "$DRIFT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid rm -q workflows/debug.md
git -C "$DRIFT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "kit advances"
git -C "$DRIFT_HOST/.promptkit" fetch -q origin
git -C "$DRIFT_HOST/.promptkit" -c advice.detachedHead=false checkout -q origin/HEAD 2>/dev/null || git -C "$DRIFT_HOST/.promptkit" -c advice.detachedHead=false checkout -q FETCH_HEAD
[[ "$(submodule_prefix "$DRIFT_HOST")" == "+" ]]
[[ ! -f "$DRIFT_HOST/.promptkit/workflows/debug.md" ]]
copy_kit "$DRIFT_RUNNER"
if drift_out="$(PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash "$DRIFT_RUNNER/init.sh" --lite "$DRIFT_HOST" 2>&1)"; then
    drift_rc=0
else
    drift_rc=$?
fi
[[ "$drift_rc" -eq 0 ]]
DRIFT_CMD="$(printed_recovery_command "$drift_out")"
[[ -n "$DRIFT_CMD" ]]
if grep -qF -- '--remote' <<<"$DRIFT_CMD"; then
    echo "The recovery command carries --remote, which is what creates the drift it is meant to clear." >&2
    exit 1
fi
run_recovery_command "$DRIFT_HOST" "$DRIFT_CMD"
[[ "$(submodule_prefix "$DRIFT_HOST")" == " " ]]
[[ "$(git -C "$DRIFT_HOST" rev-parse HEAD:.promptkit)" == "$DRIFT_RECORDED" ]]
[[ "$(git -C "$DRIFT_HOST/.promptkit" rev-parse HEAD)" == "$DRIFT_RECORDED" ]]

# Test 36m: the assert's own remedy, on the drifted state. The assert is the
# single owner of the command, so its remedy must be the same one the installer
# prints - and it must clear the drift rather than advance the checkout.
#
# This fixture drifts WITHOUT dropping a manifest row. The assert reports a
# missing file before it classifies the door, so a drifted-but-complete kit is
# the only shape in which the submodule status check is reached at all.
DRIFT2_KITREPO="$TEST_ROOT/drift2_kitrepo"
DRIFT2_HOST="$TEST_ROOT/drift2_host"
copy_kit "$DRIFT2_KITREPO"
git -C "$DRIFT2_KITREPO" init -q
git -C "$DRIFT2_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$DRIFT2_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$DRIFT2_HOST"
git -C "$DRIFT2_HOST" init -q
git -C "$DRIFT2_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$DRIFT2_KITREPO" .promptkit
git -C "$DRIFT2_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "add kit"
DRIFT2_RECORDED="$(git -C "$DRIFT2_HOST" rev-parse HEAD:.promptkit)"
printf '\n<!-- drift -->\n' >> "$DRIFT2_KITREPO/README.md"
git -C "$DRIFT2_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -am "kit advances harmlessly"
git -C "$DRIFT2_HOST/.promptkit" fetch -q origin
git -C "$DRIFT2_HOST/.promptkit" -c advice.detachedHead=false checkout -q origin/HEAD 2>/dev/null || git -C "$DRIFT2_HOST/.promptkit" -c advice.detachedHead=false checkout -q FETCH_HEAD
[[ "$(submodule_prefix "$DRIFT2_HOST")" == "+" ]]
if drift_assert_out="$(bash "$REPO_ROOT/scripts/check-setup-assert.sh" "$DRIFT2_HOST" "$DRIFT2_HOST/.promptkit" ".promptkit" 2>&1)"; then
    drift_assert_rc=0
else
    drift_assert_rc=$?
fi
[[ "$drift_assert_rc" -eq 1 ]]
grep -q '^ASSERT|submodule|status|FAIL$' <<<"$drift_assert_out"
if grep -qF -- '--remote' <<<"$drift_assert_out"; then
    echo "The assert's drift remedy still carries --remote." >&2
    exit 1
fi
DRIFT_ASSERT_CMD="$(printed_assert_recovery_command "$drift_assert_out")"
[[ -n "$DRIFT_ASSERT_CMD" ]]
run_recovery_command "$DRIFT2_HOST" "$DRIFT_ASSERT_CMD"
[[ "$(submodule_prefix "$DRIFT2_HOST")" == " " ]]
[[ "$(git -C "$DRIFT2_HOST/.promptkit" rev-parse HEAD)" == "$DRIFT2_RECORDED" ]]

# Test 36n: the --force warning must be TRUE. An untracked file elsewhere in the
# kit survives, while an untracked file sitting at the path of a missing tracked
# file is replaced. Both halves are asserted, because the previous wording
# claimed untracked files are always kept and that is false.
OBSTRUCT_KITREPO="$TEST_ROOT/obstruct_kitrepo"
OBSTRUCT_HOST="$TEST_ROOT/obstruct_host"
OBSTRUCT_RUNNER="$TEST_ROOT/obstruct_runner"
copy_kit "$OBSTRUCT_KITREPO"
git -C "$OBSTRUCT_KITREPO" init -q
git -C "$OBSTRUCT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$OBSTRUCT_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$OBSTRUCT_HOST"
git -C "$OBSTRUCT_HOST" init -q
git -C "$OBSTRUCT_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$OBSTRUCT_KITREPO" .promptkit
# The installer only prints recovery advice for an INCOMPLETE kit, so the
# incompleteness comes from a manifest row (workflows/debug.md) while the
# obstruction sits on a tracked file the manifest does not list
# (workflows/plan.md): an untracked file at that path satisfies no manifest row,
# so the kit stays incomplete and --force still has to replace it.
rm -f "$OBSTRUCT_HOST/.promptkit/workflows/debug.md"
rm -f "$OBSTRUCT_HOST/.promptkit/workflows/plan.md"
printf 'my own notes\n' > "$OBSTRUCT_HOST/.promptkit/workflows/plan.md"
printf 'keep me\n' > "$OBSTRUCT_HOST/.promptkit/notes.md"
copy_kit "$OBSTRUCT_RUNNER"
if obstruct_out="$(PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash "$OBSTRUCT_RUNNER/init.sh" --lite "$OBSTRUCT_HOST" 2>&1)"; then
    obstruct_rc=0
else
    obstruct_rc=$?
fi
[[ "$obstruct_rc" -eq 0 ]]
grep -qF 'an untracked file sitting where a missing tracked file belongs is replaced' <<<"$obstruct_out"
OBSTRUCT_CMD="$(printed_recovery_command "$obstruct_out")"
[[ -n "$OBSTRUCT_CMD" ]]
run_recovery_command "$OBSTRUCT_HOST" "$OBSTRUCT_CMD"
[[ "$(cat "$OBSTRUCT_HOST/.promptkit/workflows/plan.md")" != "my own notes" ]]
[[ "$(cat "$OBSTRUCT_HOST/.promptkit/notes.md")" == "keep me" ]]
[[ -f "$OBSTRUCT_HOST/.promptkit/workflows/debug.md" ]]

# Test 36o: a project root NESTED inside a monorepo. The kit submodule lives at
# apps/demo/.promptkit, so the project root has no .git and no .gitmodules of its
# own; the registration is recorded in the TOPLEVEL index and .gitmodules. The
# old probe was guarded on "$proj/.git" and skipped both, classifying a
# registered submodule as a courier copy.
NESTED_KITREPO="$TEST_ROOT/nested_kitrepo"
NESTED_HOST="$TEST_ROOT/nested_host"
NESTED_PROJ="$NESTED_HOST/apps/demo"
NESTED_RUNNER="$TEST_ROOT/nested_runner"
copy_kit "$NESTED_KITREPO"
git -C "$NESTED_KITREPO" init -q
git -C "$NESTED_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$NESTED_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$NESTED_PROJ"
git -C "$NESTED_HOST" init -q
git -C "$NESTED_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q "$NESTED_KITREPO" apps/demo/.promptkit
git -C "$NESTED_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "add kit"
[[ ! -e "$NESTED_PROJ/.git" ]]
[[ ! -e "$NESTED_PROJ/.gitmodules" ]]
git -C "$NESTED_HOST" submodule deinit -f apps/demo/.promptkit >/dev/null 2>&1
[[ ! -e "$NESTED_PROJ/.promptkit/.git" ]]
copy_kit "$NESTED_RUNNER"
if nested_out="$(PROMPTKIT_NO_INTERACTIVE=1 PROMPTKIT_NO_PREFLIGHT=1 bash "$NESTED_RUNNER/init.sh" --lite "$NESTED_PROJ" 2>&1)"; then
    nested_rc=0
else
    nested_rc=$?
fi
[[ "$nested_rc" -eq 0 ]]
if grep -qF 'rm -rf .promptkit' <<<"$nested_out"; then
    echo "A submodule registered from a nested project root was classified as a courier copy." >&2
    exit 1
fi
NESTED_CMD="$(printed_recovery_command "$nested_out")"
[[ -n "$NESTED_CMD" ]]
run_recovery_command "$NESTED_PROJ" "$NESTED_CMD"
[[ -f "$NESTED_PROJ/.promptkit/init.sh" ]]
[[ "$(submodule_prefix "$NESTED_PROJ")" == " " ]]

# Test 36p: the QUICKSTART removal recipe, executed. QUICKSTART.md's
# ## Removing PromptKit OS section tells a reader how to take a submodule
# install out, and until now nothing read that section. The previous text
# inspected the kit with `git -C .promptkit log --branches`, which misses a
# commit made on a detached HEAD, and resolved the module name AFTER `git rm`,
# by which point .gitmodules is empty. This fixture pulls the commands out of
# that section and runs them in the order QUICKSTART.md prints them, against a
# kit registered under a name that differs from its path, holds a commit
# reachable from no branch, and ignores a file of its own.
quickstart_removal_commands() {
    # Read only the ## Removing PromptKit OS section: start at its heading and
    # stop at the next level-2 heading, so no other fence in the document can
    # match. Inside it, read the plain (unquoted) bash fence a reader copies.
    awk '/^## Removing PromptKit OS$/ { in_section = 1; next } in_section && /^## / { in_section = 0 } in_section && /^```bash$/ { in_fence = 1; next } in_fence && /^```$/ { in_fence = 0 } in_section && in_fence' "$REPO_ROOT/QUICKSTART.md" | grep -E '^(name=|git --git-dir=|git submodule deinit |git rm )'
}
README_KITREPO="$TEST_ROOT/readme_kitrepo"
README_HOST="$TEST_ROOT/readme_host"
copy_kit "$README_KITREPO"
# The kit ignores a file of its own, the way a real checkout would. The note
# warns that a non-forced deinit deletes such a file without refusing, and that
# a plain `status --short` never mentions it.
printf 'private.env\n' > "$README_KITREPO/.gitignore"
git -C "$README_KITREPO" init -q
git -C "$README_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C "$README_KITREPO" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "fixture kit"
mkdir -p "$README_HOST"
git -C "$README_HOST" init -q
# The name carries a space: the awk lookup the note used to print splits on
# whitespace and returns nothing for it, and an unquoted `modules/$name`
# expansion dies on the second word.
git -C "$README_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid -c protocol.file.allow=always submodule add -q --name 'my kit' "$README_KITREPO" .promptkit
git -C "$README_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "add kit"
git -C "$README_HOST/.promptkit" checkout -q --detach
git -C "$README_HOST/.promptkit" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q --allow-empty -m "kit detached only commit"
README_DETACHED="$(git -C "$README_HOST/.promptkit" rev-parse HEAD)"
# Record the detached commit in the host so the checkout is not itself a local
# modification: the recipe below is the plain one, and a modified gitlink would
# make the non-forced deinit refuse before the inspection is exercised.
git -C "$README_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid add .promptkit
git -C "$README_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "record detached kit"
# The ignored file is the one a reader would lose. It does not dirty the host:
# git reports nothing for it, which is why the note's inspection passes
# --ignored.
printf 'SECRET=1\n' > "$README_HOST/.promptkit/private.env"
[[ -z "$(git -C "$README_HOST" status --porcelain)" ]]
mapfile -t README_CMDS <<<"$(quickstart_removal_commands)"
[[ "${#README_CMDS[@]}" -eq 5 ]]
README_NAME_CMD="${README_CMDS[0]}"
README_LOG_CMD="${README_CMDS[1]}"
README_STATUS_CMD="${README_CMDS[2]}"
README_DEINIT_CMD="${README_CMDS[3]}"
README_RM_CMD="${README_CMDS[4]}"
# QUICKSTART.md carries a PowerShell twin for the same recipe in the same
# section. Nothing here executes it, so pin its shape: a Windows reader must
# get the same inspection and the same removal.
README_PS_BLOCK="$(awk '/^## Removing PromptKit OS$/ { in_section = 1; next } in_section && /^## / { in_section = 0 } in_section && /^```powershell$/ { in_fence = 1; next } in_fence && /^```$/ { in_fence = 0 } in_section && in_fence' "$REPO_ROOT/QUICKSTART.md")"
[[ -n "$README_PS_BLOCK" ]]
grep -q '^\$name = git config --file .gitmodules --list --name-only' <<<"$README_PS_BLOCK"
grep -q '^git "--git-dir=\$gitDir" --work-tree=.promptkit status --short --ignored$' <<<"$README_PS_BLOCK"
grep -q '^git submodule deinit .promptkit$' <<<"$README_PS_BLOCK"
grep -q '^git rm .promptkit$' <<<"$README_PS_BLOCK"
# The name has to be resolved while .gitmodules still records it. A reader runs
# the recipe in one shell, so the resolved name is exported and every later
# command sees it; each command below still runs from the project root, which is
# where QUICKSTART.md says to run it.
README_NAME="$( cd "$README_HOST" && eval "$README_NAME_CMD" && printf '%s' "$name" )"
[[ "$README_NAME" == "my kit" ]]
export name="$README_NAME"
# ...which the awk lookup the note used to print does not: it splits the name on
# whitespace and comes back empty.
README_OLD_NAME="$( cd "$README_HOST" && git config --file .gitmodules --get-regexp '^submodule\..*\.path$' | awk '$2==".promptkit"{sub(/^submodule\./,"",$1); sub(/\.path$/,"",$1); print $1}' )"
[[ -z "$README_OLD_NAME" ]]
# ...and the unquoted `modules/$name` expansion the note used to print splits
# the name into two arguments and dies on the second.
if ( cd "$README_HOST" && git rev-parse --git-path modules/$name ) >/dev/null 2>&1; then
    echo "QUICKSTART.md quotes the module path because an unquoted expansion splits a name containing a space, but it resolved here." >&2
    exit 1
fi
# The inspection has to find a commit that no branch points at.
README_LOG="$( cd "$README_HOST" && eval "$README_LOG_CMD" )"
grep -q "${README_DETACHED:0:7}" <<<"$README_LOG"
# ...which the --branches form QUICKSTART.md used to print does not.
README_OLD_LOG="$( cd "$README_HOST" && git -C .promptkit log --oneline --branches --not --remotes )"
[[ -z "$README_OLD_LOG" ]]
# The kit's ignored file is invisible to a plain status and visible to the
# --ignored form the note prints.
README_PLAIN_STATUS="$( cd "$README_HOST" && git --git-dir="$(git rev-parse --git-path "modules/$name")" --work-tree=.promptkit status --short )"
[[ -z "$README_PLAIN_STATUS" ]]
README_STATUS="$( cd "$README_HOST" && eval "$README_STATUS_CMD" )"
grep -q '^!! private.env$' <<<"$README_STATUS"
# Deinitializing empties the work tree, so `git -C .promptkit` answers about the
# HOST repository from then on; the module-repository form keeps answering about
# the kit.
# A non-forced deinit does not refuse for an ignored file: it exits 0 and the
# file is gone, which is the silent loss the note warns about.
if ! ( cd "$README_HOST" && eval "$README_DEINIT_CMD" ) >/dev/null 2>&1; then
    echo "QUICKSTART.md says a non-forced deinit exits 0 when the kit holds only ignored files, but it refused." >&2
    exit 1
fi
[[ ! -e "$README_HOST/.promptkit/.git" ]]
[[ ! -e "$README_HOST/.promptkit/private.env" ]]
README_TOPOLEVEL="$( cd "$README_HOST" && git -C .promptkit rev-parse --show-toplevel )"
[[ "$README_TOPOLEVEL" != "$README_HOST/.promptkit" ]]
README_LOG_AFTER="$( cd "$README_HOST" && eval "$README_LOG_CMD" )"
grep -q "${README_DETACHED:0:7}" <<<"$README_LOG_AFTER"
# The removal completes, and the leftover module repository is what makes a
# later re-add ask for --force, exactly as QUICKSTART.md says.
( cd "$README_HOST" && eval "$README_RM_CMD" ) >/dev/null 2>&1
git -C "$README_HOST" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "remove kit"
[[ "$(git -C "$README_HOST" ls-files -s -- .promptkit | wc -l)" -eq 0 ]]
[[ ! -s "$README_HOST/.gitmodules" ]]
if git -C "$README_HOST" -c protocol.file.allow=always submodule add -q --name 'my kit' "$README_KITREPO" .promptkit >/dev/null 2>&1; then
    echo "QUICKSTART.md says a leftover module repository makes a later re-add ask for --force, but it succeeded without it." >&2
    exit 1
fi
git -C "$README_HOST" -c protocol.file.allow=always submodule add -q --force --name 'my kit' "$README_KITREPO" .promptkit >/dev/null 2>&1
[[ "$(submodule_prefix "$README_HOST")" == " " ]]
# The name was exported so the later commands see it, the way one shell would.
unset name

# Test 39a: --strip-directives removes only complete directive blocks, deletes a
# host file that held nothing else, and leaves every user-owned PromptKit file
# alone (AC-2, AC-3, AC-4).
STRIP_BASIC="$TEST_ROOT/strip_basic"
mkdir -p "$STRIP_BASIC/docs" "$STRIP_BASIC/.promptkit"
cat > "$STRIP_BASIC/AGENTS.md" <<'EOF'
# Project Instructions

Custom rule one.

<!-- PROMPTKIT_START -->
directive line
<!-- PROMPTKIT_END -->

Trailing custom prose.
EOF
cat > "$STRIP_BASIC/CLAUDE.md" <<'EOF'
<!-- PROMPTKIT_START -->
only the block
<!-- PROMPTKIT_END -->
EOF
printf 'user profile\n' > "$STRIP_BASIC/PROMPTKIT.md"
printf '# State\n' > "$STRIP_BASIC/docs/STATE.md"
printf 'kit file\n' > "$STRIP_BASIC/.promptkit/init.sh"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_BASIC" >/dev/null
grep -qF 'Custom rule one.' "$STRIP_BASIC/AGENTS.md"
grep -qF 'Trailing custom prose.' "$STRIP_BASIC/AGENTS.md"
if grep -q 'PROMPTKIT_START\|PROMPTKIT_END' "$STRIP_BASIC/AGENTS.md"; then
    echo "strip mode left a PromptKit directive marker in AGENTS.md" >&2
    exit 1
fi
[[ ! -e "$STRIP_BASIC/CLAUDE.md" ]]
grep -qF 'user profile' "$STRIP_BASIC/PROMPTKIT.md"
grep -qF '# State' "$STRIP_BASIC/docs/STATE.md"
grep -qF 'kit file' "$STRIP_BASIC/.promptkit/init.sh"

# Test 39b: strip mode preserves CRLF endings and the original EOF state
# byte for byte (AC-2). awk-style line rewriting would fail both checks.
STRIP_BYTES="$TEST_ROOT/strip_bytes"
mkdir -p "$STRIP_BYTES"
printf '# Windows file\r\n\r\n<!-- PROMPTKIT_START -->\r\ndirective\r\n<!-- PROMPTKIT_END -->\r\n\r\nTail.\r\n' > "$STRIP_BYTES/AGENTS.md"
printf 'Keep me\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->' > "$STRIP_BYTES/.cursorrules"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_BYTES" >/dev/null
printf '# Windows file\r\n\r\n\r\nTail.\r\n' > "$TEST_ROOT/strip_bytes_crlf_expected"
printf 'Keep me\n\n' > "$TEST_ROOT/strip_bytes_eof_expected"
cmp -s "$STRIP_BYTES/AGENTS.md" "$TEST_ROOT/strip_bytes_crlf_expected" || {
    echo "strip mode did not preserve CRLF endings byte for byte" >&2
    exit 1
}
cmp -s "$STRIP_BYTES/.cursorrules" "$TEST_ROOT/strip_bytes_eof_expected" || {
    echo "strip mode did not preserve the no-final-newline EOF state" >&2
    exit 1
}

# Test 39c: --dry-run reports the same plan and writes nothing (AC-1)
STRIP_DRY="$TEST_ROOT/strip_dry"
mkdir -p "$STRIP_DRY"
printf 'Before\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_DRY/AGENTS.md"
printf '<!-- PROMPTKIT_START -->\nonly\n<!-- PROMPTKIT_END -->\n' > "$STRIP_DRY/CLAUDE.md"
cp "$STRIP_DRY/AGENTS.md" "$TEST_ROOT/strip_dry_agents_before"
cp "$STRIP_DRY/CLAUDE.md" "$TEST_ROOT/strip_dry_claude_before"
strip_dry_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives --dry-run "$STRIP_DRY")"
cmp -s "$STRIP_DRY/AGENTS.md" "$TEST_ROOT/strip_dry_agents_before"
cmp -s "$STRIP_DRY/CLAUDE.md" "$TEST_ROOT/strip_dry_claude_before"
grep -qF 'would strip AGENTS.md' <<< "$strip_dry_out"
grep -qF 'would delete CLAUDE.md' <<< "$strip_dry_out"
grep -qF 'Nothing was written' <<< "$strip_dry_out"

# Test 39d: a malformed or reversed marker pair is refused before any write (AC-1)
STRIP_MALFORMED="$TEST_ROOT/strip_malformed"
mkdir -p "$STRIP_MALFORMED"
printf 'custom\n\n<!-- PROMPTKIT_START -->\na\n<!-- PROMPTKIT_END -->\n\n<!-- PROMPTKIT_START -->\nb\n<!-- PROMPTKIT_END -->\n' > "$STRIP_MALFORMED/AGENTS.md"
cp "$STRIP_MALFORMED/AGENTS.md" "$TEST_ROOT/strip_malformed_before"
set +e
strip_bad_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_MALFORMED" 2>&1)"
strip_bad_status=$?
set -e
[[ "$strip_bad_status" -eq 1 ]]
grep -qF 'Cannot strip AGENTS.md' <<< "$strip_bad_out"
cmp -s "$STRIP_MALFORMED/AGENTS.md" "$TEST_ROOT/strip_malformed_before"
[[ ! -e "$STRIP_MALFORMED/PROMPTKIT.md" ]]
STRIP_REVERSED="$TEST_ROOT/strip_reversed"
mkdir -p "$STRIP_REVERSED"
printf '<!-- PROMPTKIT_END -->\na\n<!-- PROMPTKIT_START -->\n' > "$STRIP_REVERSED/AGENTS.md"
set +e
strip_rev_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_REVERSED" 2>&1)"
strip_rev_status=$?
set -e
[[ "$strip_rev_status" -eq 1 ]]
grep -qF 'Cannot strip AGENTS.md' <<< "$strip_rev_out"

# Test 39e: the removal hint is door-matched. A courier copy gets the rm
# command; a submodule gets the git commands; neither is guessed when no
# .promptkit/ exists. PROMPTKIT.md and docs/STATE.md stay user-owned (AC-4).
STRIP_HINT_COURIER="$TEST_ROOT/strip_hint_courier"
mkdir -p "$STRIP_HINT_COURIER/.promptkit"
printf '<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_HINT_COURIER/AGENTS.md"
strip_courier_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_HINT_COURIER")"
grep -qF 'rm -rf .promptkit' <<< "$strip_courier_out"
if grep -qF 'git submodule deinit' <<< "$strip_courier_out"; then
    echo "courier removal hint wrongly printed submodule commands" >&2
    exit 1
fi
grep -qF 'PROMPTKIT.md, docs/STATE.md and .promptkit/ are yours' <<< "$strip_courier_out"
STRIP_HINT_SUBMODULE="$TEST_ROOT/strip_hint_submodule"
mkdir -p "$STRIP_HINT_SUBMODULE/.promptkit"
printf '<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_HINT_SUBMODULE/AGENTS.md"
printf 'gitdir: ../.git/modules/promptkit\n' > "$STRIP_HINT_SUBMODULE/.promptkit/.git"
strip_submodule_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_HINT_SUBMODULE")"
grep -qF 'git submodule deinit .promptkit' <<< "$strip_submodule_out"
grep -qF 'git rm .promptkit' <<< "$strip_submodule_out"
if grep -qF 'rm -rf .promptkit' <<< "$strip_submodule_out"; then
    echo "submodule removal hint wrongly printed the courier command" >&2
    exit 1
fi
STRIP_HINT_NONE="$TEST_ROOT/strip_hint_none"
mkdir -p "$STRIP_HINT_NONE"
printf '<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_HINT_NONE/AGENTS.md"
strip_none_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_HINT_NONE")"
if grep -qF 'rm -rf .promptkit' <<< "$strip_none_out" || grep -qF 'git submodule deinit' <<< "$strip_none_out"; then
    echo "strip mode printed a removal command for a project without .promptkit/" >&2
    exit 1
fi

# Test 39f: the PowerShell twin accepts the same switches and produces the same
# bytes. The static assertions always run; execution is skipped only when no
# working pwsh is available on this host (the Windows suite covers it there).
grep -qF '[switch]$StripDirectives' "$REPO_ROOT/init.ps1"
grep -qF '[switch]$DryRun' "$REPO_ROOT/init.ps1"
grep -qF '"--strip-directives"' "$REPO_ROOT/init.ps1"
grep -qF '"--dry-run"' "$REPO_ROOT/init.ps1"
PWSH_BIN=""
for strip_pwsh_candidate in /usr/bin/pwsh pwsh; do
    if command -v "$strip_pwsh_candidate" >/dev/null 2>&1 && "$strip_pwsh_candidate" -NoProfile -Command 'exit 0' >/dev/null 2>&1; then
        PWSH_BIN="$strip_pwsh_candidate"
        break
    fi
done
if [[ -n "$PWSH_BIN" ]]; then
    STRIP_PS1="$TEST_ROOT/strip_ps1"
    mkdir -p "$STRIP_PS1"
    printf '# Windows file\r\n\r\n<!-- PROMPTKIT_START -->\r\ndirective\r\n<!-- PROMPTKIT_END -->\r\n\r\nTail.\r\n' > "$STRIP_PS1/AGENTS.md"
    printf 'Keep me\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->' > "$STRIP_PS1/.cursorrules"
    "$PWSH_BIN" -NoProfile -File "$REPO_ROOT/init.ps1" --strip-directives "$STRIP_PS1" >/dev/null
    cmp -s "$STRIP_PS1/AGENTS.md" "$TEST_ROOT/strip_bytes_crlf_expected" || {
        echo "init.ps1 strip mode did not match init.sh on CRLF content" >&2
        exit 1
    }
    cmp -s "$STRIP_PS1/.cursorrules" "$TEST_ROOT/strip_bytes_eof_expected" || {
        echo "init.ps1 strip mode did not match init.sh on EOF state" >&2
        exit 1
    }
fi

# Test 39g: a protected path is refused by its canonical identity, not by the
# literal candidate string (#814). Each alias carries a complete directive block,
# so a raw-string check would strip a user-owned file instead of refusing.
STRIP_ALIAS="$TEST_ROOT/strip_alias"
mkdir -p "$STRIP_ALIAS/docs"
printf 'user profile\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_ALIAS/PROMPTKIT.md"
printf '# State\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_ALIAS/docs/STATE.md"
cp "$STRIP_ALIAS/PROMPTKIT.md" "$TEST_ROOT/strip_alias_promptkit_expected"
cp "$STRIP_ALIAS/docs/STATE.md" "$TEST_ROOT/strip_alias_state_expected"
for strip_alias_target in './PROMPTKIT.md' 'docs/./STATE.md' 'docs//STATE.md'; do
    set +e
    strip_alias_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_ALIAS" --target="$strip_alias_target" 2>&1)"
    strip_alias_status=$?
    set -e
    if [[ "$strip_alias_status" -ne 1 ]]; then
        echo "Test 39g: protected-path alias '$strip_alias_target' was not refused (exit $strip_alias_status)" >&2
        exit 1
    fi
    grep -qF 'protected PromptKit path' <<< "$strip_alias_out"
done
if ln -s PROMPTKIT.md "$STRIP_ALIAS/alias-rules.md" 2>/dev/null; then
    set +e
    strip_alias_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_ALIAS" --target=alias-rules.md 2>&1)"
    strip_alias_status=$?
    set -e
    if [[ "$strip_alias_status" -ne 1 ]]; then
        echo "Test 39g: in-repo symlink alias to PROMPTKIT.md was not refused (exit $strip_alias_status)" >&2
        exit 1
    fi
    grep -qF 'protected PromptKit path' <<< "$strip_alias_out"
else
    echo "  SKIP: symbolic link creation unsupported on this host (strip alias)"
fi
cmp -s "$STRIP_ALIAS/PROMPTKIT.md" "$TEST_ROOT/strip_alias_promptkit_expected"
cmp -s "$STRIP_ALIAS/docs/STATE.md" "$TEST_ROOT/strip_alias_state_expected"

# Test 39h: a host candidate that is a hard link to a user-owned PromptKit file
# is refused by file identity, not by path (#818). Canonicalisation cannot see a
# hard link, so #814's alias check let this case strip a user-owned file.
strip_hl_index=0
strip_hl_refused=0
strip_hl_skipped=0
for strip_hl_spec in 'AGENTS.md|PROMPTKIT.md|protected PromptKit path' '.cursorrules|docs/STATE.md|protected PromptKit path' 'CLAUDE.md|.promptkit/rules.md|inside the protected .promptkit/ directory'; do
    strip_hl_index=$((strip_hl_index + 1))
    strip_hl_candidate="${strip_hl_spec%%|*}"
    strip_hl_rest="${strip_hl_spec#*|}"
    strip_hl_target="${strip_hl_rest%%|*}"
    strip_hl_expected="${strip_hl_rest#*|}"
    STRIP_HARDLINK="$TEST_ROOT/strip_hardlink_$strip_hl_index"
    mkdir -p "$STRIP_HARDLINK/docs" "$STRIP_HARDLINK/.promptkit"
    printf 'user profile\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_HARDLINK/PROMPTKIT.md"
    printf '# State\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_HARDLINK/docs/STATE.md"
    printf 'kit rules\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n' > "$STRIP_HARDLINK/.promptkit/rules.md"
    cp "$STRIP_HARDLINK/PROMPTKIT.md" "$TEST_ROOT/strip_hardlink_${strip_hl_index}_promptkit_expected"
    cp "$STRIP_HARDLINK/docs/STATE.md" "$TEST_ROOT/strip_hardlink_${strip_hl_index}_state_expected"
    cp "$STRIP_HARDLINK/.promptkit/rules.md" "$TEST_ROOT/strip_hardlink_${strip_hl_index}_kit_expected"
    if ! ln "$STRIP_HARDLINK/$strip_hl_target" "$STRIP_HARDLINK/$strip_hl_candidate" 2>/dev/null; then
        strip_hl_skipped=$((strip_hl_skipped + 1))
        continue
    fi
    set +e
    strip_hl_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_HARDLINK" 2>&1)"
    strip_hl_status=$?
    set -e
    if [[ "$strip_hl_status" -ne 1 ]]; then
        echo "Test 39h: hard link $strip_hl_candidate -> $strip_hl_target was not refused (exit $strip_hl_status)" >&2
        exit 1
    fi
    if ! grep -qF "$strip_hl_expected" <<< "$strip_hl_out"; then
        echo "Test 39h: refusal for $strip_hl_candidate did not name the identity rule" >&2
        exit 1
    fi
    if ! grep -qF "$strip_hl_candidate" <<< "$strip_hl_out"; then
        echo "Test 39h: refusal for $strip_hl_candidate did not name the file" >&2
        exit 1
    fi
    cmp -s "$STRIP_HARDLINK/PROMPTKIT.md" "$TEST_ROOT/strip_hardlink_${strip_hl_index}_promptkit_expected"
    cmp -s "$STRIP_HARDLINK/docs/STATE.md" "$TEST_ROOT/strip_hardlink_${strip_hl_index}_state_expected"
    cmp -s "$STRIP_HARDLINK/.promptkit/rules.md" "$TEST_ROOT/strip_hardlink_${strip_hl_index}_kit_expected"
    strip_hl_refused=$((strip_hl_refused + 1))
done
[[ "$((strip_hl_refused + strip_hl_skipped))" -eq 3 ]]
if [[ "$strip_hl_skipped" -gt 0 ]]; then
    echo "  SKIP: hard link creation unsupported on this host (strip identity)"
fi

# Test 39i: two names for one inode are planned once, so the file is never
# stripped or backed up twice under two names (#818).
STRIP_DEDUPE="$TEST_ROOT/strip_dedupe"
mkdir -p "$STRIP_DEDUPE"
printf 'Before\n\n<!-- PROMPTKIT_START -->\nd\n<!-- PROMPTKIT_END -->\n\nAfter\n' > "$STRIP_DEDUPE/.cursorrules"
printf 'Before\n\n\nAfter\n' > "$TEST_ROOT/strip_dedupe_expected"
if ln "$STRIP_DEDUPE/.cursorrules" "$STRIP_DEDUPE/CONVENTIONS.md" 2>/dev/null; then
    strip_dedupe_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --strip-directives "$STRIP_DEDUPE")"
    if [[ "$(grep -c '^  stripped ' <<< "$strip_dedupe_out")" -ne 1 ]]; then
        echo "Test 39i: a hard-linked pair was stripped more than once" >&2
        exit 1
    fi
    grep -qF '  stripped .cursorrules' <<< "$strip_dedupe_out"
    grep -qF 'Removed PromptKit directives from 1 file(s).' <<< "$strip_dedupe_out"
    cmp -s "$STRIP_DEDUPE/.cursorrules" "$TEST_ROOT/strip_dedupe_expected"
    cmp -s "$STRIP_DEDUPE/CONVENTIONS.md" "$TEST_ROOT/strip_dedupe_expected"
else
    echo "  SKIP: hard link creation unsupported on this host (strip identity)"
fi

# Test 38a: --solo-fast writes the preset machine line and leaves the profile alone
PRESET_ROOT="$TEST_ROOT/preset_solo"
mkdir -p "$PRESET_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --lite --solo-fast "$PRESET_ROOT" >/dev/null
grep -q '^profile: lite$' "$PRESET_ROOT/PROMPTKIT.md"
grep -q '^preset: solo-fast$' "$PRESET_ROOT/PROMPTKIT.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --lite --solo-fast "$PRESET_ROOT" >/dev/null
[[ "$(grep -c '^preset: solo-fast$' "$PRESET_ROOT/PROMPTKIT.md")" -eq 1 ]]

# Test 38b: --host=codex shares the universal AGENTS.md target, like gemini
CODEX_ROOT="$TEST_ROOT/host_codex"
mkdir -p "$CODEX_ROOT"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --host=codex "$CODEX_ROOT" >/dev/null
grep -q 'PROMPTKIT_START' "$CODEX_ROOT/AGENTS.md"
[[ ! -e "$CODEX_ROOT/CODEX.md" ]]

# Test 38c: the interactive picker is disabled below Bash 4. The host running
# this suite has a modern Bash, so the guard is asserted at the source line that
# implements it instead of by downgrading the interpreter.
grep -q 'BASH_VERSINFO\[0\]' "$REPO_ROOT/init.sh"
grep -A2 'BASH_VERSINFO\[0\]' "$REPO_ROOT/init.sh" | grep -q 'PICKER_TTY=0'

# Test 38d: no dead 'back' key binding remains in the terminal picker
if grep -q 'PK_PICKER_KEY=back' "$REPO_ROOT/scripts/terminal-picker.sh"; then
    echo "terminal-picker.sh still binds a 'back' key that neither picker handles." >&2
    exit 1
fi

# Test 38e: a failed Turbo confirmation read cancels instead of continuing
grep -qF 'Acknowledge this and enable Turbo? [y/N]: " choice || cancel_setup' "$REPO_ROOT/init.sh"
# Test 40a: a courier-style install carries no .git, so a later direct run
# without an explicit --engine-version= must keep the identity the project
# already carries instead of stamping "unknown" over it (#819).
ENGINE_KIT="$TEST_ROOT/engine_gitless_kit"
copy_kit "$ENGINE_KIT"
ENGINE_HOST="$TEST_ROOT/engine_gitless_host"
mkdir -p "$ENGINE_HOST"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$ENGINE_KIT/init.sh" --lite --solo-fast --host=agents --add-host=claude --engine-version=v2.6.1 "$ENGINE_HOST" >/dev/null
grep -qF -- '- **Engine Version**: v2.6.1 @ unknown' "$ENGINE_HOST/docs/STATE.md"
grep -qF 'Engine: v2.6.1 (unknown)' "$ENGINE_HOST/AGENTS.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$ENGINE_KIT/init.sh" --lite --solo-fast --host=agents "$ENGINE_HOST" >/dev/null
grep -qF -- '- **Engine Version**: v2.6.1 @ unknown' "$ENGINE_HOST/docs/STATE.md"
grep -qF 'Engine: v2.6.1 (unknown)' "$ENGINE_HOST/AGENTS.md"
if grep -qF 'Engine: unknown' "$ENGINE_HOST/AGENTS.md"; then
    echo "Test 40a: a re-run without --engine-version= degraded the engine identity to unknown" >&2
    exit 1
fi
# A host that already says "unknown" must not shadow a later host that still
# carries a real stamp (#819): neutralize docs/STATE.md and AGENTS.md and let
# the directive scan recover the identity from CLAUDE.md.
sed -i 's/- \*\*Engine Version\*\*: v2.6.1 @ unknown/- **Engine Version**: unknown @ unknown/' "$ENGINE_HOST/docs/STATE.md"
sed -i 's/^Engine: v2.6.1 (unknown)/Engine: unknown (unknown)/' "$ENGINE_HOST/AGENTS.md"
grep -qF 'Engine: v2.6.1 (unknown)' "$ENGINE_HOST/CLAUDE.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$ENGINE_KIT/init.sh" --lite --solo-fast --host=agents --add-host=claude "$ENGINE_HOST" >/dev/null
grep -qF -- '- **Engine Version**: v2.6.1 @ unknown' "$ENGINE_HOST/docs/STATE.md"
grep -qF 'Engine: v2.6.1 (unknown)' "$ENGINE_HOST/AGENTS.md"
grep -qF 'Engine: v2.6.1 (unknown)' "$ENGINE_HOST/CLAUDE.md"
if grep -qF 'Engine: unknown' "$ENGINE_HOST/AGENTS.md"; then
    echo "Test 40a: an unknown host directive shadowed a later valid host" >&2
    exit 1
fi
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$ENGINE_KIT/init.sh" --lite --solo-fast --host=agents --engine-version=v2.6.2 "$ENGINE_HOST" >/dev/null
grep -qF -- '- **Engine Version**: v2.6.2 @ unknown' "$ENGINE_HOST/docs/STATE.md"
grep -qF 'Engine: v2.6.2 (unknown)' "$ENGINE_HOST/AGENTS.md"
ENGINE_FRESH="$TEST_ROOT/engine_gitless_fresh"
mkdir -p "$ENGINE_FRESH"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$ENGINE_KIT/init.sh" --lite --solo-fast --host=agents "$ENGINE_FRESH" >/dev/null
grep -qF 'Engine: unknown' "$ENGINE_FRESH/AGENTS.md"

# Test 41a-f: Issue #925 transaction handshake (PROMPTKIT_TX_STATUS_FILE) & verified rollback.
TX_OK_HOST="$TEST_ROOT/tx_ok_host"
mkdir -p "$TX_OK_HOST"
TX_OK_FILE="$TEST_ROOT/tx_ok.log"
: > "$TX_OK_FILE"
PROMPTKIT_TX_STATUS_FILE="$TX_OK_FILE" HOME="$FAKE_HOME" bash "$REPO_ROOT/init.sh" --lite --host=agents "$TX_OK_HOST" >/dev/null
TX_OK_LINES="$(tr '\n' ',' < "$TX_OK_FILE")"
[[ "$TX_OK_LINES" == "ENTERED,COMMIT_STARTED,COMMITTED," ]] || { echo "Test 41a: unexpected tx log: $TX_OK_LINES" >&2; exit 1; }

TX_ABORT_HOST="$TEST_ROOT/tx_abort_host"
mkdir -p "$TX_ABORT_HOST"
TX_ABORT_FILE="$TEST_ROOT/tx_abort.log"
: > "$TX_ABORT_FILE"
if PROMPTKIT_TX_STATUS_FILE="$TX_ABORT_FILE" HOME="$FAKE_HOME" bash "$REPO_ROOT/init.sh" --lite --host=nonexistent_host "$TX_ABORT_HOST" >/dev/null 2>&1; then
    echo "Test 41b: invalid host unexpectedly succeeded" >&2
    exit 1
fi
TX_ABORT_LINES="$(tr '\n' ',' < "$TX_ABORT_FILE")"
[[ "$TX_ABORT_LINES" == "ENTERED,PRE_MUTATION_ABORT," ]] || { echo "Test 41b: unexpected abort tx log: $TX_ABORT_LINES" >&2; exit 1; }
[[ ! -e "$TX_ABORT_HOST/PROMPTKIT.md" && ! -e "$TX_ABORT_HOST/AGENTS.md" ]] || { echo "Test 41b: pre-mutation abort wrote project files" >&2; exit 1; }

TX_BAD_STATUS_HOST="$TEST_ROOT/tx_bad_status_host"
mkdir -p "$TX_BAD_STATUS_HOST"
if PROMPTKIT_TX_STATUS_FILE="$TEST_ROOT/nonexistent_dir_925/status.log" HOME="$FAKE_HOME" bash "$REPO_ROOT/init.sh" --lite --host=agents "$TX_BAD_STATUS_HOST" >/dev/null 2>&1; then
    echo "Test 41c: unwritable PROMPTKIT_TX_STATUS_FILE unexpectedly succeeded" >&2
    exit 1
fi
[[ ! -e "$TX_BAD_STATUS_HOST/PROMPTKIT.md" && ! -e "$TX_BAD_STATUS_HOST/AGENTS.md" ]] || { echo "Test 41c: unwritable status file mutated consumer files" >&2; exit 1; }

TX_RB_HOST="$TEST_ROOT/tx_rb_host"
mkdir -p "$TX_RB_HOST/ro_dir"
HOME="$FAKE_HOME" bash "$REPO_ROOT/init.sh" --lite --host=agents "$TX_RB_HOST" >/dev/null
tx_rb_prof_before="$(sha256sum "$TX_RB_HOST/PROMPTKIT.md" | cut -d' ' -f1)"
tx_rb_agents_before="$(sha256sum "$TX_RB_HOST/AGENTS.md" | cut -d' ' -f1)"
chmod 555 "$TX_RB_HOST/ro_dir"
TX_RB_FILE="$TEST_ROOT/tx_rb.log"
: > "$TX_RB_FILE"
if PROMPTKIT_TX_STATUS_FILE="$TX_RB_FILE" HOME="$FAKE_HOME" bash "$REPO_ROOT/init.sh" --balanced --host=agents --target=ro_dir/fail.md "$TX_RB_HOST" >/dev/null 2>&1; then
    chmod 755 "$TX_RB_HOST/ro_dir"
    echo "Test 41d: commit-time failure unexpectedly succeeded" >&2
    exit 1
fi
chmod 755 "$TX_RB_HOST/ro_dir"
TX_RB_LINES="$(tr '\n' ',' < "$TX_RB_FILE")"
[[ "$TX_RB_LINES" == "ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED," ]] || { echo "Test 41d: unexpected rollback tx log: $TX_RB_LINES" >&2; exit 1; }
[[ "$tx_rb_prof_before" == "$(sha256sum "$TX_RB_HOST/PROMPTKIT.md" | cut -d' ' -f1)" ]] || { echo "Test 41d: PROMPTKIT.md not restored" >&2; exit 1; }
[[ "$tx_rb_agents_before" == "$(sha256sum "$TX_RB_HOST/AGENTS.md" | cut -d' ' -f1)" ]] || { echo "Test 41d: AGENTS.md not restored" >&2; exit 1; }

# Test 41e: ROLLBACK_FAILED preserves installer backup dir when restore itself fails (non-root).
if [[ "$(id -u)" -ne 0 ]]; then
    TX_RBF_HOST="$TEST_ROOT/tx_rbf_host"
    mkdir -p "$TX_RBF_HOST"
    HOME="$FAKE_HOME" bash "$REPO_ROOT/init.sh" --lite --host=agents "$TX_RBF_HOST" >/dev/null
    chmod 444 "$TX_RBF_HOST/AGENTS.md"
    TX_RBF_FILE="$TEST_ROOT/tx_rbf.log"
    : > "$TX_RBF_FILE"
    set +e
    TX_RBF_ERR="$(PROMPTKIT_TX_STATUS_FILE="$TX_RBF_FILE" HOME="$FAKE_HOME" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$TX_RBF_HOST" 2>&1 >/dev/null)"
    TX_RBF_RC=$?
    set -e
    chmod 644 "$TX_RBF_HOST/AGENTS.md"
    [[ "$TX_RBF_RC" -ne 0 ]] || { echo "Test 41e: read-only AGENTS.md update unexpectedly succeeded" >&2; exit 1; }
    TX_RBF_LINES="$(tr '\n' ',' < "$TX_RBF_FILE")"
    [[ "$TX_RBF_LINES" == "ENTERED,COMMIT_STARTED,ROLLBACK_FAILED," ]] || { echo "Test 41e: expected ROLLBACK_FAILED, got: $TX_RBF_LINES (err: $TX_RBF_ERR)" >&2; exit 1; }
    TX_RBF_BKP="$(printf '%s\n' "$TX_RBF_ERR" | sed -n 's/.*preserved installer backup at: //p' | head -n 1)"
    [[ -n "$TX_RBF_BKP" && -d "$TX_RBF_BKP" && -f "$TX_RBF_BKP/PROMPTKIT.md" && -f "$TX_RBF_BKP/target_0" ]] || { echo "Test 41e: preserved backup dir missing: '$TX_RBF_BKP'" >&2; exit 1; }
    rm -rf "$TX_RBF_BKP"
fi

# Test 41f: Post-commit Step 8 assert failure still records COMMITTED before non-zero exit.
TX_POST_KIT="$TEST_ROOT/tx_post_kit"
TX_POST_HOST="$TEST_ROOT/tx_post_host"
mkdir -p "$TX_POST_HOST"
copy_kit "$TX_POST_KIT"
rm -f "$TX_POST_KIT/workflows/route.md"
TX_POST_FILE="$TEST_ROOT/tx_post.log"
: > "$TX_POST_FILE"
if PROMPTKIT_TX_STATUS_FILE="$TX_POST_FILE" HOME="$FAKE_HOME" bash "$TX_POST_KIT/init.sh" --lite --host=agents "$TX_POST_HOST" >/dev/null 2>&1; then
    echo "Test 41f: partial kit assert unexpectedly exited 0" >&2
    exit 1
fi
TX_POST_LINES="$(tr '\n' ',' < "$TX_POST_FILE")"
[[ "$TX_POST_LINES" == "ENTERED,COMMIT_STARTED,COMMITTED," ]] || { echo "Test 41f: expected COMMITTED on post-commit assert failure, got: $TX_POST_LINES" >&2; exit 1; }

# Test 42a-m (19 shared cases): Issue #927 lossless byte-preserving STATE.md stamping, idempotent no-op,
# encoding/duplicate guards, archive provenance wording, and post-commit/rollback accuracy.
S927_KIT="$TEST_ROOT/s927_archive_kit"
copy_kit "$S927_KIT"
S927_HOST="$TEST_ROOT/s927_host"
mkdir -p "$S927_HOST/docs"

assert_state_case() {
    local name="$1" ver="$2" kit="$3" expect_change="$4" exp_out_regex="$5" exp_err_regex="$6"
    local host="$TEST_ROOT/s927_${name}"
    local state="$host/docs/STATE.md"
    local exp_file="$TEST_ROOT/s927_${name}.exp"
    mkdir -p "$host/docs"
    local before_mtime=""
    if [[ -f "$state" ]]; then
        touch -d "2020-01-02 03:04:05 UTC" "$state"
        before_mtime="$(stat -c %Y "$state" 2>/dev/null || stat -f %m "$state")"
    fi
    local out err_file err rc=0
    err_file="$TEST_ROOT/s927_${name}.err"
    local -a cmd=(bash "$kit/init.sh" --lite --host=agents)
    if [[ -n "$ver" ]]; then cmd+=("--engine-version=$ver"); fi
    cmd+=("$host")
    out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" "${cmd[@]}" 2>"$err_file")" || rc=$?
    err="$(cat "$err_file")"
    [[ "$rc" -eq 0 ]] || { echo "Test 42 ($name): init.sh exited $rc ($err)" >&2; exit 1; }
    if ! cmp -s "$state" "$exp_file"; then
        echo "Test 42 ($name): docs/STATE.md bytes differed from expected fixture" >&2
        exit 1
    fi
    if [[ "$expect_change" == "0" ]]; then
        local after_mtime
        after_mtime="$(stat -c %Y "$state" 2>/dev/null || stat -f %m "$state")"
        [[ "$before_mtime" == "$after_mtime" ]] || { echo "Test 42 ($name): mtime changed on no-op ($before_mtime -> $after_mtime)" >&2; exit 1; }
        if printf '%s' "$out" | grep -qF 'Stamped docs/STATE.md'; then
            echo "Test 42 ($name): unexpected Stamped stdout on no-op: $out" >&2
            exit 1
        fi
    fi
    if [[ -n "$exp_out_regex" ]]; then
        printf '%s' "$out" | grep -qE "$exp_out_regex" || { echo "Test 42 ($name): missing stdout pattern /$exp_out_regex/ in: $out" >&2; exit 1; }
    fi
    if [[ -n "$exp_err_regex" ]]; then
        printf '%s' "$err" | grep -qE "$exp_err_regex" || { echo "Test 42 ($name): missing stderr pattern /$exp_err_regex/ in: $err" >&2; exit 1; }
    fi
}

# 42a: Fresh seed without STATE.md -> created, stamped, archive provenance note printed post-commit.
mkdir -p "$TEST_ROOT/s927_fresh"
fresh_out="$(HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$S927_KIT/init.sh" --lite --host=agents --engine-version=v2.12.1 "$TEST_ROOT/s927_fresh")"
grep -qF 'Created: docs/STATE.md' <<< "$fresh_out" || { echo "Test 42a: missing Created line" >&2; exit 1; }
grep -qF 'Stamped docs/STATE.md Engine Version -> v2.12.1 @ unknown (Git metadata unavailable; unknown SHA is expected for archive installations)' <<< "$fresh_out" || { echo "Test 42a: missing post-commit archive provenance line: $fresh_out" >&2; exit 1; }
grep -qFx -- '- **Engine Version**: v2.12.1 @ unknown' "$TEST_ROOT/s927_fresh/docs/STATE.md"

# 42b: Existing different stamp (LF no BOM, Unicode CJK/emoji + $1/\/&/| prose preserved byte-for-byte).
mkdir -p "$TEST_ROOT/s927_diff/docs"
printf '# State café 中文 🚀\n- Keep: $1 \\1 & |\n- **Last Updated**: 2026-12-01\n- **Engine Version**: v2.12.0 @ deadbee\nTrailing   \n\nEnd\n' > "$TEST_ROOT/s927_diff/docs/STATE.md"
printf '# State café 中文 🚀\n- Keep: $1 \\1 & |\n- **Last Updated**: 2026-12-01\n- **Engine Version**: v2.12.1 @ unknown\nTrailing   \n\nEnd\n' > "$TEST_ROOT/s927_diff.exp"
assert_state_case "diff" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md Engine Version -> v2\.12\.1 @ unknown \(Git metadata unavailable; unknown SHA is expected for archive installations\)' ""

# 42c: Identical stamp no-op -> exact bytes & mtime unchanged, no Stamped stdout line.
mkdir -p "$TEST_ROOT/s927_noop/docs"
cp "$TEST_ROOT/s927_diff.exp" "$TEST_ROOT/s927_noop/docs/STATE.md"
cp "$TEST_ROOT/s927_diff.exp" "$TEST_ROOT/s927_noop.exp"
assert_state_case "noop" "v2.12.1" "$S927_KIT" "0" "" ""

# 42d: UTF-8 BOM + pure CRLF (replace, insert after Last Updated, and identical CRLF no-op).
mkdir -p "$TEST_ROOT/s927_bom_crlf/docs" "$TEST_ROOT/s927_bom_crlf_ins/docs" "$TEST_ROOT/s927_bom_crlf_noop/docs"
printf '\357\273\277# State\r\n- **Last Updated**: 2026-12-01\r\n- **Engine Version**: v2.12.0 @ unknown\r\nTail\r\n' > "$TEST_ROOT/s927_bom_crlf/docs/STATE.md"
printf '\357\273\277# State\r\n- **Last Updated**: 2026-12-01\r\n- **Engine Version**: v2.12.1 @ unknown\r\nTail\r\n' > "$TEST_ROOT/s927_bom_crlf.exp"
assert_state_case "bom_crlf" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md Engine Version -> v2\.12\.1 @ unknown' ""
printf '\357\273\277# State\r\n- **Last Updated**: 2026-12-01\r\nTail\r\n' > "$TEST_ROOT/s927_bom_crlf_ins/docs/STATE.md"
cp "$TEST_ROOT/s927_bom_crlf.exp" "$TEST_ROOT/s927_bom_crlf_ins.exp"
assert_state_case "bom_crlf_ins" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md Engine Version -> v2\.12\.1 @ unknown' ""
cp "$TEST_ROOT/s927_bom_crlf.exp" "$TEST_ROOT/s927_bom_crlf_noop/docs/STATE.md"
cp "$TEST_ROOT/s927_bom_crlf.exp" "$TEST_ROOT/s927_bom_crlf_noop.exp"
assert_state_case "bom_crlf_noop" "v2.12.1" "$S927_KIT" "0" "" ""

# 42e: Mixed LF/CRLF line endings preserved per line.
mkdir -p "$TEST_ROOT/s927_mixed/docs"
printf '# Header\r\n- **Last Updated**: 2026-12-01\n- **Engine Version**: v2.12.0 @ unknown\r\nTail LF\nEnd CRLF\r\n' > "$TEST_ROOT/s927_mixed/docs/STATE.md"
printf '# Header\r\n- **Last Updated**: 2026-12-01\n- **Engine Version**: v2.12.1 @ unknown\r\nTail LF\nEnd CRLF\r\n' > "$TEST_ROOT/s927_mixed.exp"
assert_state_case "mixed" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md' ""

# 42f: Stamp at EOF without trailing newline -> no unwanted trailing newline added.
mkdir -p "$TEST_ROOT/s927_eof_stamp/docs"
printf '# State\r\n- **Last Updated**: 2026-12-01\r\n- **Engine Version**: v2.12.0 @ oldsha' > "$TEST_ROOT/s927_eof_stamp/docs/STATE.md"
printf '# State\r\n- **Last Updated**: 2026-12-01\r\n- **Engine Version**: v2.12.1 @ unknown' > "$TEST_ROOT/s927_eof_stamp.exp"
assert_state_case "eof_stamp" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md' ""

# 42g: Last Updated at EOF without trailing newline (single-line -> LF fallback; CRLF predecessor -> CRLF delimiter), EOF stays newline-free.
mkdir -p "$TEST_ROOT/s927_eof_lu1/docs" "$TEST_ROOT/s927_eof_lu2/docs"
printf '%s' '- **Last Updated**: 2026-12-01' > "$TEST_ROOT/s927_eof_lu1/docs/STATE.md"
printf '%s\n%s' '- **Last Updated**: 2026-12-01' '- **Engine Version**: v2.12.1 @ unknown' > "$TEST_ROOT/s927_eof_lu1.exp"
assert_state_case "eof_lu1" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md' ""
printf '# H\r\n- **Last Updated**: 2026-12-01' > "$TEST_ROOT/s927_eof_lu2/docs/STATE.md"
printf '# H\r\n- **Last Updated**: 2026-12-01\r\n- **Engine Version**: v2.12.1 @ unknown' > "$TEST_ROOT/s927_eof_lu2.exp"
assert_state_case "eof_lu2" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md' ""

# 42h: BOM-prefixed first-line anchor recognized and BOM preserved.
mkdir -p "$TEST_ROOT/s927_bom_line1/docs"
printf '\357\273\277- **Engine Version**: v2.12.0 @ old\nBody\n' > "$TEST_ROOT/s927_bom_line1/docs/STATE.md"
printf '\357\273\277- **Engine Version**: v2.12.1 @ unknown\nBody\n' > "$TEST_ROOT/s927_bom_line1.exp"
assert_state_case "bom_line1" "v2.12.1" "$S927_KIT" "1" 'Stamped docs/STATE\.md' ""

# 42i: Duplicate Engine Version rows -> untouched, unchanged mtime, ambiguity warning on stderr, no Stamped stdout.
mkdir -p "$TEST_ROOT/s927_dup/docs"
printf '# State\n- **Engine Version**: v2.12.0 @ unknown\n## History\n- **Engine Version**: v2.10.0 @ abc1234\n' > "$TEST_ROOT/s927_dup/docs/STATE.md"
cp "$TEST_ROOT/s927_dup/docs/STATE.md" "$TEST_ROOT/s927_dup.exp"
assert_state_case "dup" "v2.12.1" "$S927_KIT" "0" "" 'multiple Engine Version rows'

# 42j: Missing anchors & empty existing file -> untouched, unchanged mtime, no Stamped stdout.
mkdir -p "$TEST_ROOT/s927_noanchor/docs" "$TEST_ROOT/s927_empty/docs"
printf '# Notes only\nNothing to stamp here.\n' > "$TEST_ROOT/s927_noanchor/docs/STATE.md"
cp "$TEST_ROOT/s927_noanchor/docs/STATE.md" "$TEST_ROOT/s927_noanchor.exp"
assert_state_case "noanchor" "v2.12.1" "$S927_KIT" "0" "" ""
: > "$TEST_ROOT/s927_empty/docs/STATE.md"
: > "$TEST_ROOT/s927_empty.exp"
assert_state_case "empty" "v2.12.1" "$S927_KIT" "0" "" ""

# 42k: Unsupported encodings (malformed UTF-8 bytes & UTF-16LE BOM + NUL bytes) -> untouched, encoding warning.
mkdir -p "$TEST_ROOT/s927_badutf8/docs" "$TEST_ROOT/s927_utf16/docs"
printf '# State \300\257\n- **Engine Version**: v2.12.0 @ unknown\n' > "$TEST_ROOT/s927_badutf8/docs/STATE.md"
cp "$TEST_ROOT/s927_badutf8/docs/STATE.md" "$TEST_ROOT/s927_badutf8.exp"
assert_state_case "badutf8" "v2.12.1" "$S927_KIT" "0" "" 'unsupported or malformed UTF-8'
printf '\377\376#\000 \000S\000' > "$TEST_ROOT/s927_utf16/docs/STATE.md"
cp "$TEST_ROOT/s927_utf16/docs/STATE.md" "$TEST_ROOT/s927_utf16.exp"
assert_state_case "utf16" "v2.12.1" "$S927_KIT" "0" "" 'unsupported or malformed UTF-8'

# 42l: Git repo provenance vs unresolved-.git SHA provenance (must NOT falsely blame archive install when .git exists).
S927_GIT_KIT="$TEST_ROOT/s927_git_kit"
copy_kit "$S927_GIT_KIT"
git -C "$S927_GIT_KIT" init -q
git -C "$S927_GIT_KIT" config user.email "test@example.com"
git -C "$S927_GIT_KIT" config user.name "Test"
git -C "$S927_GIT_KIT" add -A
git -C "$S927_GIT_KIT" commit -q -m "seed"
git -C "$S927_GIT_KIT" tag v3.1.4
git_short_sha="$(git -C "$S927_GIT_KIT" rev-parse --short HEAD)"
mkdir -p "$TEST_ROOT/s927_git_host/docs"
printf '# S\n- **Engine Version**: v1.0.0 @ 0000000\n' > "$TEST_ROOT/s927_git_host/docs/STATE.md"
printf '# S\n- **Engine Version**: v3.1.4 @ %s\n' "$git_short_sha" > "$TEST_ROOT/s927_git_host.exp"
assert_state_case "git_host" "" "$S927_GIT_KIT" "1" "Stamped docs/STATE\.md Engine Version -> v3\.1\.4 @ $git_short_sha$" ""
S927_EMPTYGIT_KIT="$TEST_ROOT/s927_emptygit_kit"
copy_kit "$S927_EMPTYGIT_KIT"
git -C "$S927_EMPTYGIT_KIT" init -q
mkdir -p "$TEST_ROOT/s927_emptygit_host/docs"
printf '# S\n- **Engine Version**: v1.0.0 @ 0000000\n' > "$TEST_ROOT/s927_emptygit_host/docs/STATE.md"
printf '# S\n- **Engine Version**: unknown @ unknown\n' > "$TEST_ROOT/s927_emptygit_host.exp"
assert_state_case "emptygit_host" "" "$S927_EMPTYGIT_KIT" "1" 'Stamped docs/STATE\.md Engine Version -> unknown @ unknown \(Git commit SHA unavailable\)$' ""

# 42m: Post-stamp ROLLBACK_CONFIRMED (with BOM+CRLF STATE.md) restores exact bytes and emits ZERO Stamped line;
# ROLLBACK_FAILED preserves #925 backup and emits ZERO Stamped or Rolled back claim;
# Step 8 post-commit failure retains truthful Stamped output.
mkdir -p "$TEST_ROOT/s927_rb_host/docs" "$TEST_ROOT/s927_rb_host/ro_dir"
printf '\357\273\277# State\r\n- **Engine Version**: v2.12.0 @ deadbee\r\n' > "$TEST_ROOT/s927_rb_host/docs/STATE.md"
cp "$TEST_ROOT/s927_rb_host/docs/STATE.md" "$TEST_ROOT/s927_rb_orig.state"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$S927_KIT/init.sh" --lite --host=agents --engine-version=v2.12.0 "$TEST_ROOT/s927_rb_host" >/dev/null
printf '\357\273\277# State\r\n- **Engine Version**: v2.12.0 @ deadbee\r\n' > "$TEST_ROOT/s927_rb_host/docs/STATE.md"
cp "$TEST_ROOT/s927_rb_host/docs/STATE.md" "$TEST_ROOT/s927_rb_orig.state"
chmod 555 "$TEST_ROOT/s927_rb_host/ro_dir"
rb_tx="$TEST_ROOT/s927_rb.tx"
: > "$rb_tx"
rb_out_file="$TEST_ROOT/s927_rb.out"
rb_err_file="$TEST_ROOT/s927_rb.err"
rb_rc=0
PROMPTKIT_TX_STATUS_FILE="$rb_tx" HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$S927_KIT/init.sh" --lite --host=agents --target=ro_dir/fail.md --engine-version=v2.12.1 "$TEST_ROOT/s927_rb_host" >"$rb_out_file" 2>"$rb_err_file" || rb_rc=$?
chmod 755 "$TEST_ROOT/s927_rb_host/ro_dir"
[[ "$rb_rc" -ne 0 ]] || { echo "Test 42m (ROLLBACK_CONFIRMED): unexpectedly succeeded" >&2; exit 1; }
[[ "$(tr '\n' ',' < "$rb_tx")" == "ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED," ]] || { echo "Test 42m: bad tx state $(cat "$rb_tx")" >&2; exit 1; }
cmp -s "$TEST_ROOT/s927_rb_host/docs/STATE.md" "$TEST_ROOT/s927_rb_orig.state" || { echo "Test 42m: STATE.md not restored to exact BOM+CRLF bytes" >&2; exit 1; }
if grep -qF 'Stamped docs/STATE.md' "$rb_out_file" "$rb_err_file"; then
    echo "Test 42m: emitted premature Stamped message on rolled-back install" >&2
    exit 1
fi

if [[ "$(id -u)" -ne 0 ]]; then
    mkdir -p "$TEST_ROOT/s927_rbf_host/docs"
    printf '# State\n- **Engine Version**: v2.12.0 @ deadbee\n' > "$TEST_ROOT/s927_rbf_host/docs/STATE.md"
    HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$S927_KIT/init.sh" --lite --host=agents --engine-version=v2.12.0 "$TEST_ROOT/s927_rbf_host" >/dev/null
    chmod 444 "$TEST_ROOT/s927_rbf_host/AGENTS.md"
    rbf_tx="$TEST_ROOT/s927_rbf.tx"; : > "$rbf_tx"
    rbf_out_file="$TEST_ROOT/s927_rbf.out"; rbf_err_file="$TEST_ROOT/s927_rbf.err"; rbf_rc=0
    PROMPTKIT_TX_STATUS_FILE="$rbf_tx" HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$S927_KIT/init.sh" --balanced --host=agents --engine-version=v2.12.1 "$TEST_ROOT/s927_rbf_host" >"$rbf_out_file" 2>"$rbf_err_file" || rbf_rc=$?
    chmod 644 "$TEST_ROOT/s927_rbf_host/AGENTS.md"
    [[ "$rbf_rc" -ne 0 ]] || { echo "Test 42m (ROLLBACK_FAILED): unexpectedly succeeded" >&2; exit 1; }
    [[ "$(tr '\n' ',' < "$rbf_tx")" == "ENTERED,COMMIT_STARTED,ROLLBACK_FAILED," ]] || { echo "Test 42m: bad rbf tx state $(cat "$rbf_tx")" >&2; exit 1; }
    if grep -qF 'Stamped docs/STATE.md' "$rbf_out_file" "$rbf_err_file"; then
        echo "Test 42m: emitted Stamped message on ROLLBACK_FAILED" >&2
        exit 1
    fi
    rbf_bkp="$(sed -n 's/.*preserved installer backup at: //p' "$rbf_err_file" | head -n 1)"
    [[ -n "$rbf_bkp" && -d "$rbf_bkp" && -f "$rbf_bkp/STATE.md" ]] || { echo "Test 42m: preserved backup missing STATE.md" >&2; exit 1; }
    rm -rf "$rbf_bkp"
fi

step8_out="$(PROMPTKIT_TX_STATUS_FILE="$TEST_ROOT/s927_step8.tx" HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$TX_POST_KIT/init.sh" --lite --host=agents --engine-version=v2.12.1 "$TX_POST_HOST" 2>&1 || true)"
grep -qF 'Stamped docs/STATE.md Engine Version -> v2.12.1 @ unknown' <<< "$step8_out" || { echo "Test 42m (Step 8): missing committed Stamped line: $step8_out" >&2; exit 1; }
grep -qFx -- '- **Engine Version**: v2.12.1 @ unknown' "$TX_POST_HOST/docs/STATE.md" || { echo "Test 42m (Step 8): STATE.md not updated on post-commit Step 8 fail" >&2; exit 1; }

# Test 42n (Bash-specific operational fault-injection cases): od read failure, partial od + non-zero exit,
# awk exit 1/2, empty output exit 0, unexpected token exit 0, INVALID_UTF8 + non-zero exit,
# validation mktemp failure, and ROLLBACK_FAILED backup preservation under operational failure.
FAULT_BIN="$TEST_ROOT/s927_fault_bin"
mkdir -p "$FAULT_BIN"
REAL_OD="$(command -v od)"
REAL_AWK="$(command -v awk)"
REAL_MKTEMP="$(command -v mktemp)"
cat > "$FAULT_BIN/od" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
    if [[ "\$arg" == *"/docs/STATE.md" ]]; then
        if [[ "\${S927_FAULT_MODE:-}" == "od_fail" ]]; then
            echo "mock od I/O error" >&2
            exit 1
        elif [[ "\${S927_FAULT_MODE:-}" == "od_partial_fail" ]]; then
            printf ' 23 20 53 0a\n'
            echo "mock od mid-read EIO" >&2
            exit 1
        fi
    fi
done
exec "$REAL_OD" "\$@"
EOF
cat > "$FAULT_BIN/awk" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
    if [[ "\$arg" == *"VALID_UTF8"* ]]; then
        case "\${S927_FAULT_MODE:-}" in
            awk_exit1) echo "mock awk error" >&2; exit 1 ;;
            awk_exit2) echo "mock awk fatal syntax" >&2; exit 2 ;;
            awk_empty_0) exit 0 ;;
            awk_weird_0) printf 'UNEXPECTED_TOKEN\n'; exit 0 ;;
            awk_invalid_nonzero) printf 'INVALID_UTF8\n'; exit 2 ;;
        esac
    fi
done
exec "$REAL_AWK" "\$@"
EOF
cat > "$FAULT_BIN/mktemp" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
    if [[ "\$arg" == *"state_hex."* && "\${S927_FAULT_MODE:-}" == "mktemp_fail" ]]; then
        echo "mock mktemp failure" >&2
        exit 1
    fi
done
exec "$REAL_MKTEMP" "\$@"
EOF
chmod +x "$FAULT_BIN/od" "$FAULT_BIN/awk" "$FAULT_BIN/mktemp"

for fault_mode in od_fail od_partial_fail awk_exit1 awk_exit2 awk_empty_0 awk_weird_0 awk_invalid_nonzero mktemp_fail; do
    fhost="$TEST_ROOT/s927_op_${fault_mode}"
    mkdir -p "$fhost/docs"
    HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$S927_KIT/init.sh" --lite --host=agents --engine-version=v2.12.0 "$fhost" >/dev/null
    printf '\357\273\277# State\r\n- **Engine Version**: v2.12.0 @ deadbee\r\n' > "$fhost/docs/STATE.md"
    cp "$fhost/docs/STATE.md" "$TEST_ROOT/s927_op_${fault_mode}.orig"
    ftx="$TEST_ROOT/s927_op_${fault_mode}.tx"; : > "$ftx"
    fout="$TEST_ROOT/s927_op_${fault_mode}.out"
    ferr="$TEST_ROOT/s927_op_${fault_mode}.err"
    frc=0
    S927_FAULT_MODE="$fault_mode" PROMPTKIT_TX_STATUS_FILE="$ftx" HOME="$FAKE_HOME" PATH="$FAULT_BIN:/usr/bin:/bin" \
        bash "$S927_KIT/init.sh" --balanced --host=agents --engine-version=v2.12.1 "$fhost" >"$fout" 2>"$ferr" || frc=$?
    [[ "$frc" -ne 0 ]] || { echo "Test 42n ($fault_mode): unexpectedly exited 0" >&2; exit 1; }
    [[ "$(tr '\n' ',' < "$ftx")" == "ENTERED,COMMIT_STARTED,ROLLBACK_CONFIRMED," ]] || { echo "Test 42n ($fault_mode): expected ROLLBACK_CONFIRMED, got $(cat "$ftx")" >&2; exit 1; }
    cmp -s "$fhost/docs/STATE.md" "$TEST_ROOT/s927_op_${fault_mode}.orig" || { echo "Test 42n ($fault_mode): STATE.md bytes not restored on rollback" >&2; exit 1; }
    if grep -qF 'unsupported or malformed UTF-8' "$fout" "$ferr"; then
        echo "Test 42n ($fault_mode): falsely classified operational failure as malformed UTF-8" >&2
        exit 1
    fi
    if grep -qF 'Stamped docs/STATE.md' "$fout" "$ferr"; then
        echo "Test 42n ($fault_mode): emitted Stamped output on rolled-back install" >&2
        exit 1
    fi
done

if [[ "$(id -u)" -ne 0 ]]; then
    frbf="$TEST_ROOT/s927_op_rbf"
    mkdir -p "$frbf/docs"
    HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$S927_KIT/init.sh" --lite --host=agents --engine-version=v2.12.0 "$frbf" >/dev/null
    chmod 444 "$frbf/AGENTS.md"
    frbf_tx="$TEST_ROOT/s927_op_rbf.tx"; : > "$frbf_tx"
    frbf_out="$TEST_ROOT/s927_op_rbf.out"; frbf_err="$TEST_ROOT/s927_op_rbf.err"; frbf_rc=0
    S927_FAULT_MODE="od_fail" PROMPTKIT_TX_STATUS_FILE="$frbf_tx" HOME="$FAKE_HOME" PATH="$FAULT_BIN:/usr/bin:/bin" \
        bash "$S927_KIT/init.sh" --balanced --host=agents --engine-version=v2.12.1 "$frbf" >"$frbf_out" 2>"$frbf_err" || frbf_rc=$?
    chmod 644 "$frbf/AGENTS.md"
    [[ "$frbf_rc" -ne 0 ]] || { echo "Test 42n (op ROLLBACK_FAILED): unexpectedly succeeded" >&2; exit 1; }
    [[ "$(tr '\n' ',' < "$frbf_tx")" == "ENTERED,COMMIT_STARTED,ROLLBACK_FAILED," ]] || { echo "Test 42n (op ROLLBACK_FAILED): expected ROLLBACK_FAILED, got $(cat "$frbf_tx")" >&2; exit 1; }
    if grep -qF 'Rolled back project file changes' "$frbf_out" "$frbf_err" || grep -qF 'Stamped docs/STATE.md' "$frbf_out" "$frbf_err"; then
        echo "Test 42n (op ROLLBACK_FAILED): emitted false restore or Stamped message" >&2
        exit 1
    fi
    frbf_bkp="$(sed -n 's/.*preserved installer backup at: //p' "$frbf_err" | head -n 1)"
    [[ -n "$frbf_bkp" && -d "$frbf_bkp" && -f "$frbf_bkp/STATE.md" ]] || { echo "Test 42n (op ROLLBACK_FAILED): preserved backup missing STATE.md" >&2; exit 1; }
    rm -rf "$frbf_bkp"
fi

# Test 37: manifest coverage guard. Every engine-relative path the installers
# resolve must be a row of scripts/setup-assert-files.txt or sit on the
# exemption list below with a written reason. The manifest is what the installer
# uses to decide whether a staged kit is complete, so a hard dependency that
# escapes it makes the installer call a kit complete and then advertise an
# upgrade command that dies at the first step needing the missing file. The
# guard makes that rule mechanical instead of resting on review.
MANIFEST_EXEMPTIONS=(
    "..|path arithmetic: the project root is derived from the engine directory, not read from it"
    ".git|engine identity probe: distinguishes a direct clone from a staged copy; a staged copy legitimately has none"
    "templates/agent-directive-lite-template.md|optional: the installer falls back to the full directive template with a warning"
    "templates/terminal-banner.txt|cosmetic: guarded by a file test and only drawn on an interactive setup"
    "templates/state-tracker-template.md|existence-guarded: docs/STATE.md is only seeded when the template is present"
    "templates/pull-request-template.md|existence-guarded: the PR template is only copied when present"
    "templates/github-issue-template.md|existence-guarded: the issue template is only copied when present"
)
MANIFEST_ROWS=()
while IFS='|' read -r manifest_rel _; do
    manifest_rel="${manifest_rel%$'\r'}"
    if [[ -z "$manifest_rel" || "$manifest_rel" == \#* ]]; then
        continue
    fi
    MANIFEST_ROWS+=("$manifest_rel")
done < "$REPO_ROOT/scripts/setup-assert-files.txt"
[[ "${#MANIFEST_ROWS[@]}" -ge 10 ]]
manifest_is_row() {
    local candidate="$1" row
    for row in "${MANIFEST_ROWS[@]}"; do
        [[ "$row" == "$candidate" ]] && return 0
    done
    return 1
}
manifest_exempt_reason() {
    local candidate="$1" entry
    for entry in "${MANIFEST_EXEMPTIONS[@]}"; do
        if [[ "${entry%%|*}" == "$candidate" ]]; then
            printf '%s' "${entry#*|}"
            return 0
        fi
    done
    return 1
}
manifest_guard() {
    local engine="$1" refs ref reason found=0
    if [[ "$engine" == *.ps1 ]]; then
        # [$] keeps the dollar literal: "\\$(" would start a command substitution.
        refs="$(grep -oE "Join-Path [$](ScriptDir|PSScriptRoot) [\"'][^\"']+[\"']" "$engine" | sed -E "s/.*[\"']([^\"']+)[\"']/\1/" | sort -u)"
    else
        refs="$(grep -oE '\$SCRIPT_DIR/[^"'"'"' )]+' "$engine" | sed 's|^\$SCRIPT_DIR/||' | sort -u)"
    fi
    [[ -n "$refs" ]]
    while IFS= read -r ref; do
        [[ -z "$ref" ]] && continue
        found=$((found + 1))
        manifest_is_row "$ref" && continue
        if reason="$(manifest_exempt_reason "$ref")"; then
            [[ -n "$reason" ]]
            continue
        fi
        echo "Manifest coverage guard: $(basename "$engine") resolves '$ref', which is neither a row of scripts/setup-assert-files.txt nor an exemption with a written reason." >&2
        echo "Add it to the manifest if the installer or its advertised upgrade needs it, or to MANIFEST_EXEMPTIONS in this test with the reason it is optional." >&2
        exit 1
    done <<< "$refs"
    # A regex that stops matching would make the guard vacuous, so a floor on
    # the number of extracted references is part of the assertion.
    [[ "$found" -ge 10 ]]
}
manifest_guard "$REPO_ROOT/init.sh"
echo "Manifest coverage guard: init.sh ok"
manifest_guard "$REPO_ROOT/init.ps1"
echo "Manifest coverage guard: init.ps1 ok"
# An exemption that no longer matches anything is a stale reason: removing or
# renaming a reference must also retire its exemption.
for manifest_entry in "${MANIFEST_EXEMPTIONS[@]}"; do
    manifest_path="${manifest_entry%%|*}"
    if ! grep -qF -- "$manifest_path" "$REPO_ROOT/init.sh" && ! grep -qF -- "$manifest_path" "$REPO_ROOT/init.ps1"; then
        echo "Manifest coverage guard: exemption '$manifest_path' no longer matches any installer reference; retire it with the reference it excused." >&2
        exit 1
    fi
done

# v2.14 Batch 2: section-aware Test 43 fixtures cover optional §8 and §9
# independently. Section boundaries are always the earliest of the next
# level-two heading, a machine-readable metadata footer, or EOF.
PRINCIPLE_H8='## 8. Project Goals'
PRINCIPLE_H9='## 9. Engineering Decision Principles'

profile_section_slice() { # <file> <heading-prefix>
    awk -v h="$2" '
        { probe = $0; sub(/\r$/, "", probe) }
        !in_sec && index(probe, h) == 1 { in_sec = 1; print; next }
        in_sec {
            if (probe ~ /^## / || probe ~ /^[a-z][a-z0-9_-]*:[[:space:]]/) exit
            print
        }
    ' "$1"
}

profile_section_has() { profile_section_slice "$1" "$2" | grep -qF -- "$3"; }

profile_section_occurrences() {
    profile_section_slice "$1" "$2" | awk -v needle="$3" 'index($0, needle) { n++ } END { print n + 0 }'
}

profile_section_remove() { # <src> <dest> <heading-prefix>
    awk -v h="$3" '
        { probe = $0; sub(/\r$/, "", probe) }
        !skip && index(probe, h) == 1 { skip = 1; next }
        skip {
            if (probe ~ /^## / || probe ~ /^[a-z][a-z0-9_-]*:[[:space:]]/) { skip = 0 } else { next }
        }
        { print }
    ' "$1" > "$2"
}

profile_section_insert() { # <src> <dest> <heading-prefix> <newline-separated entries>
    awk -v h="$3" -v entries="$4" '
        function add_entries() { if (!done) { printf "%s\n", entries; done = 1 } }
        { probe = $0; sub(/\r$/, "", probe) }
        in_sec && (probe ~ /^## / || probe ~ /^[a-z][a-z0-9_-]*:[[:space:]]/) { add_entries(); in_sec = 0 }
        !in_sec && index(probe, h) == 1 { in_sec = 1 }
        { print }
        END { if (in_sec) add_entries() }
    ' "$1" > "$2"
}

profile_insert_before_footer() { # <src> <dest> <newline-separated block>
    awk -v block="$3" '
        /^profile:[[:space:]]/ && !done { printf "%s\n", block; done = 1 }
        { print }
        END { if (!done) exit 1 }
    ' "$1" > "$2"
}

goal_fresh_section_content_valid() { # <section-text>
    local section="$1" needle
    [ -n "$section" ] || return 1
    for needle in \
        '## 8. Project Goals & Subsystem Objectives (Optional)' \
        'Non-authoritative projection — compact empty placeholder.' \
        'Leave this section empty unless a human-approved goal exists.' \
        'Project only: Goal ID | Scope | Source | Observable Success Signal (optional).' \
        'Never add an agent-proposed or unapproved candidate goal.'; do
        printf '%s\n' "$section" | grep -qF -- "$needle" || return 1
    done
    if printf '%s\n' "$section" | grep -qE '^- (\*\*)?Goal ID(\*\*)?:|GOAL-[a-z0-9]'; then return 1; fi
    if printf '%s\n' "$section" | grep -qE '^(profile|tracking):'; then return 1; fi
    return 0
}

principle_fresh_section_content_valid() { # <section-text>
    local section="$1" needle
    [ -n "$section" ] || return 1
    for needle in \
        '## 9. Engineering Decision Principles (Optional)' \
        'Non-authoritative compact placeholder' \
        'keep empty unless a human-approved principle exists' \
        'project only Principle ID | Scope | Source | optional concise Statement' \
        'never seed unapproved candidates' \
        'legacy profiles remain valid' \
        'Never reconstruct approved content or edit silently' \
        'reconcile only by authorized edit from verified source or explicit human correction' \
        'Rules: protocols/discovery-intake.md §G'; do
        printf '%s\n' "$section" | grep -qF -- "$needle" || return 1
    done
    if printf '%s\n' "$section" | grep -qE '^- (\*\*)?(Principle ID|Statement|Scope|Rationale|Source / Provenance|Conflict Handling|Approval Evidence|Status / Supersession)(\*\*)?:|^- PRINCIPLE-[a-z0-9]'; then return 1; fi
    if printf '%s\n' "$section" | grep -qE '^(profile|tracking):'; then return 1; fi
    return 0
}

principle_fresh_root="$TEST_ROOT/principle_fresh_root"
mkdir -p "$principle_fresh_root"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_fresh_root" >/dev/null
principle_fresh_profile="$principle_fresh_root/PROMPTKIT.md"
profile_section_has "$principle_fresh_profile" "$PRINCIPLE_H8" '## 8. Project Goals & Subsystem Objectives (Optional)' || { echo "Test 43: fresh profile missing optional goal section" >&2; exit 1; }
profile_section_has "$principle_fresh_profile" "$PRINCIPLE_H9" '## 9. Engineering Decision Principles (Optional)' || { echo "Test 43: fresh profile missing optional principle section" >&2; exit 1; }
principle_fresh_goal_slice="$(profile_section_slice "$principle_fresh_profile" "$PRINCIPLE_H8")"
principle_fresh_principle_slice="$(profile_section_slice "$principle_fresh_profile" "$PRINCIPLE_H9")"
goal_fresh_section_content_valid "$principle_fresh_goal_slice" || { echo "Test 43: fresh profile section 8 failed Batch 1 placeholder/empty guard" >&2; exit 1; }
principle_fresh_section_content_valid "$principle_fresh_principle_slice" || { echo "Test 43: fresh profile section 9 failed placeholder/empty guard" >&2; exit 1; }
# Negative controls: the fresh-section guards reject invalid section entries.
if goal_fresh_section_content_valid "${principle_fresh_goal_slice}"$'\n- GOAL-demo-001 | Scope: project | Source: DECISION-demo-001'; then
    echo "Test 43: fresh section 8 guard accepted a populated GOAL-* entry" >&2
    exit 1
fi
if goal_fresh_section_content_valid "${principle_fresh_goal_slice}"$'\n- **Goal ID**: GOAL-demo-001'; then
    echo "Test 43: fresh section 8 guard accepted a populated Goal ID field" >&2
    exit 1
fi
if goal_fresh_section_content_valid "$(printf '%s\n' "$principle_fresh_goal_slice" | grep -vF 'Leave this section empty unless a human-approved goal exists.')"; then
    echo "Test 43: fresh section 8 guard accepted missing empty-by-default guidance" >&2
    exit 1
fi
if principle_fresh_section_content_valid "${principle_fresh_principle_slice}"$'\n- PRINCIPLE-demo-001 | Scope: project | Source: DECISION-demo-001'; then
    echo "Test 43: fresh section 9 guard accepted a populated PRINCIPLE-* entry" >&2
    exit 1
fi
if principle_fresh_section_content_valid "${principle_fresh_principle_slice}"$'\n- **Principle ID**: PRINCIPLE-demo-001'; then
    echo "Test 43: fresh section 9 guard accepted a populated Principle ID field" >&2
    exit 1
fi
if principle_fresh_section_content_valid "$(printf '%s\n' "$principle_fresh_principle_slice" | grep -vF 'Non-authoritative compact placeholder')"; then
    echo "Test 43: fresh section 9 guard accepted missing non-authoritative placeholder text" >&2
    exit 1
fi
cp "$principle_fresh_profile" "$TEST_ROOT/principle_fresh_before.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_fresh_root" >/dev/null
cmp -s "$TEST_ROOT/principle_fresh_before.md" "$principle_fresh_profile" || { echo "Test 43: fresh canonical LF profile not byte-identical on no-op rerun" >&2; exit 1; }

# Legacy profile without either optional section stays byte-identical.
principle_legacy_root="$TEST_ROOT/principle_legacy_root"
mkdir -p "$principle_legacy_root"
profile_section_remove "$principle_fresh_profile" "$TEST_ROOT/legacy_step1.md" "$PRINCIPLE_H8"
profile_section_remove "$TEST_ROOT/legacy_step1.md" "$TEST_ROOT/legacy_step2.md" "$PRINCIPLE_H9"
awk '/^profile:/ { print "<!-- B2_LEGACY_MARKER -->"; print "" } { print }' "$TEST_ROOT/legacy_step2.md" > "$principle_legacy_root/PROMPTKIT.md"
grep -qF '## 8. Project Goals' "$principle_legacy_root/PROMPTKIT.md" && { echo "Test 43: legacy fixture still contains goal section" >&2; exit 1; }
grep -qF '## 9. Engineering Decision Principles' "$principle_legacy_root/PROMPTKIT.md" && { echo "Test 43: legacy fixture still contains principle section" >&2; exit 1; }
cp "$principle_legacy_root/PROMPTKIT.md" "$TEST_ROOT/principle_legacy_before.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_legacy_root" >/dev/null
cmp -s "$TEST_ROOT/principle_legacy_before.md" "$principle_legacy_root/PROMPTKIT.md" || { echo "Test 43: legacy profile bytes changed during installer update" >&2; exit 1; }
grep -qF '<!-- B2_LEGACY_MARKER -->' "$principle_legacy_root/PROMPTKIT.md" || { echo "Test 43: legacy marker not preserved" >&2; exit 1; }
grep -qF '## 7. Non-Negotiable Architecture Rules & Guardrails' "$principle_legacy_root/PROMPTKIT.md" || { echo "Test 43: legacy profile was overwritten" >&2; exit 1; }

# Approved and externally authoritative entries in §8 only stay byte-identical.
principle_h8_root="$TEST_ROOT/principle_h8_root"
mkdir -p "$principle_h8_root"
profile_section_remove "$principle_fresh_profile" "$TEST_ROOT/h8_base.md" "$PRINCIPLE_H9"
profile_section_insert "$TEST_ROOT/h8_base.md" "$principle_h8_root/PROMPTKIT.md" "$PRINCIPLE_H8" $'- GOAL-demo-001 | Scope: project | Source: DECISION-demo-001 | Observable Success Signal (optional): reduced manual reports\n- GOAL-demo-002 | Scope: docs | Source: policy: docs/ROADMAP.md#goals | Observable Success Signal (optional): roadmap milestone observed\nUser-maintained goal notes stay untouched.'
cp "$principle_h8_root/PROMPTKIT.md" "$TEST_ROOT/principle_h8_before.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_h8_root" >/dev/null
cmp -s "$TEST_ROOT/principle_h8_before.md" "$principle_h8_root/PROMPTKIT.md" || { echo "Test 43: section 8-only profile bytes changed during installer update" >&2; exit 1; }
[ "$(profile_section_occurrences "$principle_h8_root/PROMPTKIT.md" "$PRINCIPLE_H8" '- GOAL-demo-001 |')" -eq 1 ] || { echo "Test 43: approved goal entry duplicated or lost" >&2; exit 1; }
[ "$(profile_section_occurrences "$principle_h8_root/PROMPTKIT.md" "$PRINCIPLE_H8" '- GOAL-demo-002 |')" -eq 1 ] || { echo "Test 43: external authoritative goal entry duplicated or lost" >&2; exit 1; }
profile_section_has "$principle_h8_root/PROMPTKIT.md" "$PRINCIPLE_H8" 'User-maintained goal notes stay untouched.' || { echo "Test 43: user-written section 8 content lost" >&2; exit 1; }
grep -qF '## 9. Engineering Decision Principles' "$principle_h8_root/PROMPTKIT.md" && { echo "Test 43: installer added section 9 to section 8-only profile" >&2; exit 1; }

# Approved and externally authoritative entries in §9 only stay byte-identical.
principle_h9_root="$TEST_ROOT/principle_h9_root"
mkdir -p "$principle_h9_root"
profile_section_remove "$principle_fresh_profile" "$TEST_ROOT/h9_base.md" "$PRINCIPLE_H8"
profile_section_insert "$TEST_ROOT/h9_base.md" "$principle_h9_root/PROMPTKIT.md" "$PRINCIPLE_H9" $'- PRINCIPLE-demo-001 | Scope: project | Source: DECISION-demo-001 | Statement (optional): extend existing features before automation\n- PRINCIPLE-demo-002 | Scope: auth | Source: policy: docs/ENGINEERING-PRINCIPLES.md#auth | Statement (optional): deny by default\nUser-maintained principle notes stay untouched.'
cp "$principle_h9_root/PROMPTKIT.md" "$TEST_ROOT/principle_h9_before.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_h9_root" >/dev/null
cmp -s "$TEST_ROOT/principle_h9_before.md" "$principle_h9_root/PROMPTKIT.md" || { echo "Test 43: section 9-only profile bytes changed during installer update" >&2; exit 1; }
[ "$(profile_section_occurrences "$principle_h9_root/PROMPTKIT.md" "$PRINCIPLE_H9" '- PRINCIPLE-demo-001 |')" -eq 1 ] || { echo "Test 43: approved principle entry duplicated or lost" >&2; exit 1; }
[ "$(profile_section_occurrences "$principle_h9_root/PROMPTKIT.md" "$PRINCIPLE_H9" '- PRINCIPLE-demo-002 |')" -eq 1 ] || { echo "Test 43: external authoritative principle entry duplicated or lost" >&2; exit 1; }
profile_section_has "$principle_h9_root/PROMPTKIT.md" "$PRINCIPLE_H9" 'User-maintained principle notes stay untouched.' || { echo "Test 43: user-written section 9 content lost" >&2; exit 1; }
grep -qF '## 8. Project Goals' "$principle_h9_root/PROMPTKIT.md" && { echo "Test 43: installer added section 8 to section 9-only profile" >&2; exit 1; }

# Both sections populated independently plus user-written content, footer, and §10.
principle_both_root="$TEST_ROOT/principle_both_root"
mkdir -p "$principle_both_root"
profile_section_insert "$principle_fresh_profile" "$TEST_ROOT/both_step1.md" "$PRINCIPLE_H8" $'- GOAL-demo-001 | Scope: project | Source: DECISION-demo-001 | Observable Success Signal (optional): reduced manual reports\n- GOAL-demo-002 | Scope: docs | Source: policy: docs/ROADMAP.md#goals | Observable Success Signal (optional): roadmap milestone observed\nUser-maintained goal notes stay untouched.'
profile_section_insert "$TEST_ROOT/both_step1.md" "$TEST_ROOT/both_step2.md" "$PRINCIPLE_H9" $'- PRINCIPLE-demo-001 | Scope: project | Source: DECISION-demo-001 | Statement (optional): extend existing features before automation\n- PRINCIPLE-demo-002 | Scope: auth | Source: policy: docs/ENGINEERING-PRINCIPLES.md#auth | Statement (optional): deny by default\nUser-maintained principle notes stay untouched.'
profile_insert_before_footer "$TEST_ROOT/both_step2.md" "$principle_both_root/PROMPTKIT.md" $'---\n\n## 10. Project Notes\n\nUser-authored note with words GOAL-extra-999 and PRINCIPLE-extra-999 that must stay outside sections 8 and 9.' || { echo "Test 43: could not locate profile metadata footer for section 10 fixture" >&2; exit 1; }
principle_both_h9_line="$(grep -nF '## 9. Engineering Decision Principles' "$principle_both_root/PROMPTKIT.md" | head -n1 | cut -d: -f1)"
principle_both_h10_line="$(grep -nF '## 10. Project Notes' "$principle_both_root/PROMPTKIT.md" | head -n1 | cut -d: -f1)"
principle_both_profile_line="$(grep -nE '^profile:[[:space:]]' "$principle_both_root/PROMPTKIT.md" | head -n1 | cut -d: -f1)"
principle_both_footer_line="$(grep -nE '^tracking:[[:space:]]' "$principle_both_root/PROMPTKIT.md" | head -n1 | cut -d: -f1)"
[ -n "$principle_both_h9_line" ] && [ -n "$principle_both_h10_line" ] && [ -n "$principle_both_profile_line" ] && [ -n "$principle_both_footer_line" ] && [ "$principle_both_h9_line" -lt "$principle_both_h10_line" ] && [ "$principle_both_h10_line" -lt "$principle_both_profile_line" ] && [ "$principle_both_profile_line" -lt "$principle_both_footer_line" ] || { echo "Test 43: section 10 fixture must follow section 9 and precede profile/tracking metadata footer" >&2; exit 1; }
cp "$principle_both_root/PROMPTKIT.md" "$TEST_ROOT/principle_both_before.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_both_root" >/dev/null
cmp -s "$TEST_ROOT/principle_both_before.md" "$principle_both_root/PROMPTKIT.md" || { echo "Test 43: both-sections profile bytes changed during installer update" >&2; exit 1; }
for needle in '- GOAL-demo-001 |' '- GOAL-demo-002 |' 'User-maintained goal notes stay untouched.'; do
    [ "$(profile_section_occurrences "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H8" "$needle")" -eq 1 ] || { echo "Test 43: section 8 entry lost or duplicated" >&2; exit 1; }
done
for needle in '- PRINCIPLE-demo-001 |' '- PRINCIPLE-demo-002 |' 'User-maintained principle notes stay untouched.'; do
    [ "$(profile_section_occurrences "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H9" "$needle")" -eq 1 ] || { echo "Test 43: section 9 entry lost or duplicated" >&2; exit 1; }
done
profile_section_has "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H8" '- PRINCIPLE-demo-001 |' && { echo "Test 43: section 8 boundary leaked into section 9" >&2; exit 1; }
profile_section_has "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H9" '- GOAL-demo-001 |' && { echo "Test 43: section 9 boundary leaked into section 8" >&2; exit 1; }
profile_section_has "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H9" 'PRINCIPLE-extra-999' && { echo "Test 43: section 9 did not stop at the next level-two heading" >&2; exit 1; }
profile_section_has "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H9" '## 10. Project Notes' && { echo "Test 43: section 9 slice includes the next heading" >&2; exit 1; }
profile_section_has "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H9" 'profile: balanced' && { echo "Test 43: section 9 did not stop at the machine footer" >&2; exit 1; }
profile_section_has "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H9" 'tracking: local' && { echo "Test 43: section 9 did not stop at the machine footer" >&2; exit 1; }
profile_section_has "$principle_both_root/PROMPTKIT.md" "$PRINCIPLE_H8" 'profile: balanced' && { echo "Test 43: section 8 did not stop at the machine footer" >&2; exit 1; }
grep -qF '## 10. Project Notes' "$principle_both_root/PROMPTKIT.md" || { echo "Test 43: subsequent section 10 was lost" >&2; exit 1; }
grep -qF 'User-authored note with words GOAL-extra-999 and PRINCIPLE-extra-999' "$principle_both_root/PROMPTKIT.md" || { echo "Test 43: user-written section 10 content was lost" >&2; exit 1; }

# EOF delimiter probe (helper-only fixture; canonical profile footer is absent).
printf '%s\n' '## 9. Engineering Decision Principles (Optional)' '- PRINCIPLE-eof-001 | Scope: project | Source: DECISION-eof-001' > "$TEST_ROOT/principle_eof_probe.md"
profile_section_has "$TEST_ROOT/principle_eof_probe.md" "$PRINCIPLE_H9" '- PRINCIPLE-eof-001 |' || { echo "Test 43: section helper failed at EOF boundary" >&2; exit 1; }

# CRLF case is exercised separately: existing init.sh normalizes the four
# profile/tracking metadata lines to LF while preserving CRLF elsewhere. Do not
# claim arbitrary CRLF byte preservation for the whole file.
principle_crlf_root="$TEST_ROOT/principle_crlf_root"
mkdir -p "$principle_crlf_root"
awk '{ printf "%s\r\n", $0 }' "$principle_both_root/PROMPTKIT.md" > "$principle_crlf_root/PROMPTKIT.md"
grep -q $'^profile: balanced\r' "$principle_crlf_root/PROMPTKIT.md" || { echo "Test 43: CRLF fixture was not CRLF" >&2; exit 1; }
profile_section_slice "$principle_crlf_root/PROMPTKIT.md" "$PRINCIPLE_H8" > "$TEST_ROOT/crlf_h8_before.md"
profile_section_slice "$principle_crlf_root/PROMPTKIT.md" "$PRINCIPLE_H9" > "$TEST_ROOT/crlf_h9_before.md"
profile_section_slice "$principle_crlf_root/PROMPTKIT.md" "## 10. Project Notes" > "$TEST_ROOT/crlf_h10_before.md"
cp "$principle_crlf_root/PROMPTKIT.md" "$TEST_ROOT/principle_crlf_before.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_crlf_root" >/dev/null
if cmp -s "$TEST_ROOT/principle_crlf_before.md" "$principle_crlf_root/PROMPTKIT.md"; then
    echo "Test 43: CRLF fixture unexpectedly byte-identical; expected metadata normalization" >&2
    exit 1
fi
profile_section_slice "$principle_crlf_root/PROMPTKIT.md" "$PRINCIPLE_H8" > "$TEST_ROOT/crlf_h8_after.md"
profile_section_slice "$principle_crlf_root/PROMPTKIT.md" "$PRINCIPLE_H9" > "$TEST_ROOT/crlf_h9_after.md"
profile_section_slice "$principle_crlf_root/PROMPTKIT.md" "## 10. Project Notes" > "$TEST_ROOT/crlf_h10_after.md"
cmp -s "$TEST_ROOT/crlf_h8_before.md" "$TEST_ROOT/crlf_h8_after.md" || { echo "Test 43: CRLF section 8 bytes changed beyond metadata normalization" >&2; exit 1; }
cmp -s "$TEST_ROOT/crlf_h9_before.md" "$TEST_ROOT/crlf_h9_after.md" || { echo "Test 43: CRLF section 9 bytes changed beyond metadata normalization" >&2; exit 1; }
cmp -s "$TEST_ROOT/crlf_h10_before.md" "$TEST_ROOT/crlf_h10_after.md" || { echo "Test 43: CRLF section 10 bytes changed beyond metadata normalization" >&2; exit 1; }
grep -q '^profile: balanced$' "$principle_crlf_root/PROMPTKIT.md" || { echo "Test 43: CRLF profile metadata was not normalized to LF" >&2; exit 1; }
grep -q '^tracking: local$' "$principle_crlf_root/PROMPTKIT.md" || { echo "Test 43: CRLF tracking metadata was not normalized to LF" >&2; exit 1; }
cp "$principle_crlf_root/PROMPTKIT.md" "$TEST_ROOT/principle_crlf_after1.md"
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$principle_crlf_root" >/dev/null
cmp -s "$TEST_ROOT/principle_crlf_after1.md" "$principle_crlf_root/PROMPTKIT.md" || { echo "Test 43: normalized CRLF profile is not stable on second rerun" >&2; exit 1; }
# v2.14 Batch 4: synthetic existing-project adoption fixture. An existing project
# keeps a legacy profile without §8/§9 and user-owned content; authorized profile
# edits add only the compact projections, and installer updates neither reinstall,
# auto-migrate, nor rewrite project files or user-owned sections.
adoption_root="$TEST_ROOT/adoption_existing_root"
mkdir -p "$adoption_root/docs"
printf '%s\n' '# Synthetic Existing Project' 'Existing user-owned README content.' > "$adoption_root/README.md"
printf '%s\n' '# Existing notes' 'User-owned project note.' > "$adoption_root/docs/NOTES.md"
cp "$adoption_root/README.md" "$TEST_ROOT/adoption_readme_before.md"
cp "$adoption_root/docs/NOTES.md" "$TEST_ROOT/adoption_notes_before.md"
profile_insert_before_footer "$principle_legacy_root/PROMPTKIT.md" "$TEST_ROOT/adoption_legacy_seed.md" $'---\n\n## 10. Project Notes\n\nUser-authored existing-project note with words GOAL-user-999 and PRINCIPLE-user-999 that must stay outside sections 8 and 9.'
adoption_profile="$adoption_root/PROMPTKIT.md"
adoption_user_text='User-authored existing-project note with words GOAL-user-999 and PRINCIPLE-user-999'
adoption_assert_project_files_unchanged() {
    cmp -s "$TEST_ROOT/adoption_readme_before.md" "$adoption_root/README.md" || { echo "Test 43 adoption: existing project README changed" >&2; exit 1; }
    cmp -s "$TEST_ROOT/adoption_notes_before.md" "$adoption_root/docs/NOTES.md" || { echo "Test 43 adoption: existing project notes changed" >&2; exit 1; }
}
adoption_assert_footer_preserved() {
    grep -qE '^profile:[[:space:]]' "$adoption_profile" || { echo "Test 43 adoption: profile metadata footer lost" >&2; exit 1; }
    grep -qE '^tracking:[[:space:]]' "$adoption_profile" || { echo "Test 43 adoption: tracking metadata footer lost" >&2; exit 1; }
    cmp -s "$TEST_ROOT/adoption_footer_before.txt" <(grep -E '^(profile|tracking):[[:space:]]' "$adoption_profile") || { echo "Test 43 adoption: profile/tracking footer changed" >&2; exit 1; }
}
cp "$TEST_ROOT/adoption_legacy_seed.md" "$adoption_profile"
cp "$adoption_profile" "$TEST_ROOT/adoption_legacy_before.md"
grep -E '^(profile|tracking):[[:space:]]' "$adoption_profile" > "$TEST_ROOT/adoption_footer_before.txt"
[ -z "$(profile_section_slice "$adoption_profile" "$PRINCIPLE_H8")" ] || { echo "Test 43 adoption: legacy fixture unexpectedly has section 8" >&2; exit 1; }
[ -z "$(profile_section_slice "$adoption_profile" "$PRINCIPLE_H9")" ] || { echo "Test 43 adoption: legacy fixture unexpectedly has section 9" >&2; exit 1; }
profile_section_has "$adoption_profile" "## 10. Project Notes" "$adoption_user_text" || { echo "Test 43 adoption: legacy user-owned note missing from section 10" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H8" 'GOAL-user-999' && { echo "Test 43 adoption: misplaced/unrelated GOAL text counted in section 8" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H9" 'PRINCIPLE-user-999' && { echo "Test 43 adoption: misplaced/unrelated PRINCIPLE text counted in section 9" >&2; exit 1; }
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$adoption_root" >/dev/null
cmp -s "$TEST_ROOT/adoption_legacy_before.md" "$adoption_profile" || { echo "Test 43 adoption: legacy profile changed during installer update" >&2; exit 1; }
adoption_assert_footer_preserved
adoption_assert_project_files_unchanged
[ -z "$(profile_section_slice "$adoption_profile" "$PRINCIPLE_H8")" ] || { echo "Test 43 adoption: installer auto-added section 8 to legacy profile" >&2; exit 1; }
[ -z "$(profile_section_slice "$adoption_profile" "$PRINCIPLE_H9")" ] || { echo "Test 43 adoption: installer auto-added section 9 to legacy profile" >&2; exit 1; }
profile_section_has "$adoption_profile" "## 10. Project Notes" "$adoption_user_text" || { echo "Test 43 adoption: user-owned legacy note lost" >&2; exit 1; }
# Authorized partial edit 1: add only the compact §8 projection before §10.
awk -v block=$'## 8. Project Goals & Subsystem Objectives (Optional)\n\n- GOAL-adopt-001 | Scope: project | Source: policy: docs/ROADMAP.md#goals | Observable Success Signal (optional): recurring reports reduced\n' '/^## 10\. Project Notes$/ && !done { printf "%s\n", block; done = 1 } { print }' "$adoption_profile" > "$TEST_ROOT/adoption_h8.md"
cp "$TEST_ROOT/adoption_h8.md" "$adoption_profile"
cp "$adoption_profile" "$TEST_ROOT/adoption_h8_before.md"
[ "$(profile_section_occurrences "$adoption_profile" "$PRINCIPLE_H8" '- GOAL-adopt-001 |')" -eq 1 ] || { echo "Test 43 adoption: approved section 8 entry missing or misplaced" >&2; exit 1; }
[ -z "$(profile_section_slice "$adoption_profile" "$PRINCIPLE_H9")" ] || { echo "Test 43 adoption: unauthorized section 9 appeared after partial edit" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H8" 'PRINCIPLE-adopt-001' && { echo "Test 43 adoption: principle entry misplaced into section 8" >&2; exit 1; }
profile_section_has "$adoption_profile" "## 10. Project Notes" "$adoption_user_text" || { echo "Test 43 adoption: user-owned note missing from section 10 after partial edit" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H8" 'GOAL-user-999' && { echo "Test 43 adoption: unrelated GOAL text counted in section 8 after partial edit" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H9" 'GOAL-user-999' && { echo "Test 43 adoption: unrelated GOAL text counted in section 9 after partial edit" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H8" '## 9. Engineering Decision Principles' && { echo "Test 43 adoption: section 9 heading leaked into section 8" >&2; exit 1; }
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$adoption_root" >/dev/null
cmp -s "$TEST_ROOT/adoption_h8_before.md" "$adoption_profile" || { echo "Test 43 adoption: authorized section 8 profile changed during installer update" >&2; exit 1; }
adoption_assert_footer_preserved
adoption_assert_project_files_unchanged
# Authorized partial edit 2: add only the compact §9 projection before §10.
awk -v block=$'## 9. Engineering Decision Principles (Optional)\n\n- PRINCIPLE-adopt-001 | Scope: project | Source: DECISION-adopt-001 | Statement (optional): extend existing features before automation\n' '/^## 10\. Project Notes$/ && !done { printf "%s\n", block; done = 1 } { print }' "$adoption_profile" > "$TEST_ROOT/adoption_h9.md"
cp "$TEST_ROOT/adoption_h9.md" "$adoption_profile"
profile_section_slice "$adoption_profile" "$PRINCIPLE_H8" > "$TEST_ROOT/adoption_h8_slice_before.md"
profile_section_slice "$adoption_profile" "$PRINCIPLE_H9" > "$TEST_ROOT/adoption_h9_slice_before.md"
cp "$adoption_profile" "$TEST_ROOT/adoption_h9_before.md"
[ "$(profile_section_occurrences "$adoption_profile" "$PRINCIPLE_H8" '- GOAL-adopt-001 |')" -eq 1 ] || { echo "Test 43 adoption: section 8 entry lost or duplicated after authorized section 9 edit" >&2; exit 1; }
[ "$(profile_section_occurrences "$adoption_profile" "$PRINCIPLE_H9" '- PRINCIPLE-adopt-001 |')" -eq 1 ] || { echo "Test 43 adoption: authorized section 9 entry missing or duplicated" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H8" 'PRINCIPLE-adopt-001' && { echo "Test 43 adoption: principle entry leaked into section 8" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H9" 'GOAL-adopt-001' && { echo "Test 43 adoption: goal entry leaked into section 9" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H8" 'GOAL-user-999' && { echo "Test 43 adoption: unrelated GOAL text counted in section 8 after adoption" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H9" 'PRINCIPLE-user-999' && { echo "Test 43 adoption: unrelated PRINCIPLE text counted in section 9 after adoption" >&2; exit 1; }
profile_section_has "$adoption_profile" "## 10. Project Notes" "$adoption_user_text" || { echo "Test 43 adoption: user-owned note missing from subsequent section 10 after authorized adoption" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H9" '## 10. Project Notes' && { echo "Test 43 adoption: section 9 slice includes subsequent section 10" >&2; exit 1; }
profile_section_has "$adoption_profile" "$PRINCIPLE_H9" 'profile: balanced' && { echo "Test 43 adoption: section 9 slice includes metadata footer" >&2; exit 1; }
adoption_h8_line="$(grep -nF '## 8. Project Goals' "$adoption_profile" | head -n1 | cut -d: -f1)"
adoption_h9_line="$(grep -nF '## 9. Engineering Decision Principles' "$adoption_profile" | head -n1 | cut -d: -f1)"
adoption_h10_line="$(grep -nF '## 10. Project Notes' "$adoption_profile" | head -n1 | cut -d: -f1)"
adoption_profile_line="$(grep -nE '^profile:[[:space:]]' "$adoption_profile" | head -n1 | cut -d: -f1)"
adoption_tracking_line="$(grep -nE '^tracking:[[:space:]]' "$adoption_profile" | head -n1 | cut -d: -f1)"
[ -n "$adoption_h8_line" ] && [ -n "$adoption_h9_line" ] && [ -n "$adoption_h10_line" ] && [ -n "$adoption_profile_line" ] && [ -n "$adoption_tracking_line" ] && [ "$adoption_h8_line" -lt "$adoption_h9_line" ] && [ "$adoption_h9_line" -lt "$adoption_h10_line" ] && [ "$adoption_h10_line" -lt "$adoption_profile_line" ] && [ "$adoption_profile_line" -lt "$adoption_tracking_line" ] || { echo "Test 43 adoption: section and footer order changed" >&2; exit 1; }
HOME="$FAKE_HOME" PATH="/usr/bin:/bin" bash "$REPO_ROOT/init.sh" --balanced --host=agents "$adoption_root" >/dev/null
cmp -s "$TEST_ROOT/adoption_h9_before.md" "$adoption_profile" || { echo "Test 43 adoption: authorized adopted profile changed during installer update" >&2; exit 1; }
profile_section_slice "$adoption_profile" "$PRINCIPLE_H8" > "$TEST_ROOT/adoption_h8_slice_after.md"
profile_section_slice "$adoption_profile" "$PRINCIPLE_H9" > "$TEST_ROOT/adoption_h9_slice_after.md"
cmp -s "$TEST_ROOT/adoption_h8_slice_before.md" "$TEST_ROOT/adoption_h8_slice_after.md" || { echo "Test 43 adoption: section 8 bytes changed during installer update" >&2; exit 1; }
cmp -s "$TEST_ROOT/adoption_h9_slice_before.md" "$TEST_ROOT/adoption_h9_slice_after.md" || { echo "Test 43 adoption: section 9 bytes changed during installer update" >&2; exit 1; }
adoption_assert_footer_preserved
adoption_assert_project_files_unchanged
echo "Synthetic existing-project adoption fixture: legacy profile without §8/§9, user-owned content, project files, section-aware §8/§9 placement, subsequent §10 and footer order, and authorized partial §8 then §9 edits preserved without reinstall or automatic migration"

echo "Section-aware goal/principle projection guard: init.sh fresh/empty/legacy/section8-only/section9-only/both/section10/footer/EOF/LF/CRLF profiles ok (CRLF metadata normalization disclosed)"

echo "init.sh non-destructive update, fail-closed CLI parser (unknown flag, unknown tracking, two project roots; nothing created), byte-identical --help/-h with the full option list and option-token parity against init.ps1's Show-InitHelp, CRLF/LF compatibility, duplicate/malformed/reversed markers, literal $, awk failure, UTF-8, directory targets, file permissions, byte-idempotency, kit-reference path-bounding (sibling prefix, root equality), GitHub-template tracking gate, freshness-aware hint (empty, busy, courier-staged, submodule-staged), dangling-kit warning (unstaged, complete, partial, two-file, missing-manifest-row, empty-scripts, missing-lite-workflow, deinitialized-submodule, deleted-submodule-directory, drifted-submodule, obstructed-untracked-file, nested-project-root) with install-door-matched recovery advice (courier replace with a data-loss warning, submodule in-place restore EXECUTED and verified in all four submodule states, deinitialized and deleted-directory submodules restored in place, drifted checkout returned to the recorded commit, nested project root classified from the toplevel index), install-door structural-assert (courier, partial-copy, direct-clone, submodule, standalone, opt-out, incomplete), manifest coverage guard (every engine-relative reference is a manifest row or a reasoned exemption), and QUICKSTART removal recipe (commands extracted from QUICKSTART.md's Removing section bash fence and EXECUTED against a submodule registered under a name containing a space and holding a detached-only commit plus an ignored file: the name resolved before removal where the old awk lookup returns nothing, the quoted module path where the unquoted expansion dies, --all finding the detached commit where --branches finds nothing, --ignored reporting the ignored file where a plain status reports nothing, a non-forced deinit exiting 0 and DELETING that ignored file, the module repository inspected directly instead of through the deinitialized work tree, deinit/rm/commit leaving no gitlink and an empty .gitmodules, the leftover module repository making a plain re-add fail while --force reuses it, the PowerShell twin pinned by shape), directive-block strip mode (complete-block removal preserving custom prose, CRLF and no-final-newline EOF state, whitespace-only host files deleted, --dry-run writing nothing, malformed and reversed markers refused before any write, door-matched .promptkit/ removal hints, user-owned PROMPTKIT.md and docs/STATE.md untouched, canonical protected-path aliases (./PROMPTKIT.md, docs/./STATE.md, docs//STATE.md, and an in-repo symlink to PROMPTKIT.md) refused without mutation, hard-link candidates to PROMPTKIT.md, docs/STATE.md and .promptkit/ refused by file identity with the protected files byte-identical, one inode reachable under two candidate names planned and stripped once, the engine identity of a git-less courier install preserved across a later direct run without an explicit --engine-version= while an explicit value still overrides it, and the init.ps1 twin compared byte for byte whenever pwsh is available) tests passed."
