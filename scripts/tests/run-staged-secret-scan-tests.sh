#!/usr/bin/env bash
set -euo pipefail

repo_root=$(builtin cd -- "$(dirname -- "$0")/../.." && pwd -P)
scanner="$repo_root/scripts/scan-staged-secrets.sh"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

positive="$tmp/positive"
mkdir -p "$positive"
git -C "$positive" init -q
git -C "$positive" config user.name "PromptKit scanner fixture"
git -C "$positive" config user.email "scanner-fixture@example.invalid"
printf '%s\n' one two three four five six seven >"$positive/context.txt"
printf '%s\n' 'ordinary staged baseline' >"$positive/masked.fixture"
printf '%s\n' 'masked.fixture diff=mask' >"$positive/.gitattributes"
git -C "$positive" add -- context.txt
git -C "$positive" add -- masked.fixture .gitattributes
git -C "$positive" commit -q -m baseline
git -C "$positive" config diff.mask.textconv 'printf masked-content'

private_marker='-----BEGIN RSA'
private_marker+=' PRIVATE KEY-----'
aws_key="AKIA$(printf '%016d' 0)"
classic_token="ghp_$(printf '%036d' 0)"
fine_token="github_pat_$(printf '%082d' 0)"
stripe_key="sk_live_$(printf '%024d' 0)"
jwt='eyJ'
jwt+='abcdefghij.'
jwt+='klmnopqrst.'
jwt+='uvwxyzABCD'
password_name=$(printf 'pass%s' 'word')
password_value='synthetic-value-only'
password_assignment="$password_name=\"$password_value\""
# New-prefix fixtures are built by concatenation (like the classics above) so
# this file itself never contains a literal matchable secret.
unquoted_assignment="$password_name=$(printf 's3%s' 'cret')"
oauth_token="gho_$(printf '%036d' 2)"
user_token="ghu_$(printf '%036d' 3)"
server_token="ghs_$(printf '%036d' 4)"
refresh_token="ghr_$(printf '%036d' 5)"
slack_token="xoxb-$(printf '%012d' 6)-$(printf '%020d' 7)"
google_key="AIza$(printf '%035d' 8)"
openai_project_token="sk-proj-$(printf '%044d' 0)"
anthropic_token="sk-ant-$(printf '%050d' 0)"
npm_token="npm_$(printf '%036d' 0)"
stripe_test_key="sk_test_$(printf '%024d' 0)"
stripe_restricted_key="rk_live_$(printf '%024d' 0)"
openai_classic_key="sk-$(printf '%048d' 0)"
below_threshold_classic="sk-$(printf '%047d' 0)"
entropy_value='dGhpcyBpcyBhIHN5bnRoZXRpYyB0b2tlbg=='
entropy_assignment="deploy_token = \"$entropy_value\""
aws_key_on_later_line="AKIA$(printf '%016d' 1)"
printf '%s\n' one two three four "$aws_key_on_later_line" six seven >"$positive/context.txt"
printf '%s\n' \
    "$private_marker" \
    "$aws_key" \
    "$classic_token" \
    "$fine_token" \
    "$stripe_key" \
    "$jwt" \
    "$password_assignment" \
    "$unquoted_assignment" \
    "$oauth_token" \
    "$user_token" \
    "$server_token" \
    "$refresh_token" \
    "$slack_token" \
    "$google_key" \
    "$entropy_assignment" \
    "$openai_project_token" \
    "$anthropic_token" \
    "$npm_token" \
    "$stripe_test_key" \
    "$stripe_restricted_key" \
    "$openai_classic_key" >"$positive/ordinary.txt"

newline_path=$(printf 'staged\ncredential.txt')
printf '%s\n' "$classic_token" >"$positive/$newline_path"
pathspec_path='path[credential].txt'
printf '%s\n' "$classic_token" >"$positive/$pathspec_path"
credential_path="credential-${classic_token}.txt"
printf '%s\n' "$classic_token" >"$positive/$credential_path"
password_path='credential-password=synthetic-value.txt'
printf '%s\n' "$classic_token" >"$positive/$password_path"
npm_path="npmcred-${npm_token}.txt"
printf '%s\n' "$npm_token" >"$positive/$npm_path"
printf '%s\n' "$aws_key" >"$positive/masked.fixture"
git -C "$positive" add -- .
masked_diff=$(git -C "$positive" diff --cached --no-ext-diff --unified=0 -- masked.fixture)
[[ "$masked_diff" != *"$aws_key"* ]] || fail 'textconv regression fixture did not hide the staged addition'
printf -v escaped_newline_path '%q' "$newline_path"
printf -v escaped_pathspec_path '%q' "$pathspec_path"

clean="$tmp/clean"
mkdir -p "$clean"
git -C "$clean" init -q
git -C "$clean" config user.name "PromptKit scanner fixture"
git -C "$clean" config user.email "scanner-fixture@example.invalid"
printf '%s\n' 'ordinary staged content' >"$clean/README.md"
# Bracketed placeholders must stay silent (template-marker exemption).
printf '%s\n' 'password: [ask-your-admin]' 'token: <rotate-me>' >>"$clean/README.md"
printf '%s\n' "$below_threshold_classic" >"$clean/examples.md"
printf '%s\n' \
    'Set your OpenAI project key to sk-proj-<your-key> in the dashboard.' \
    'Anthropic keys look like sk-ant-api03-short in the docs.' \
    'sk-proj-test' 'sk-ant-short' 'npm_ci' 'sk_test_abc' 'rk_live_abc' 'sk-short' \
    'task-sk-follow-up risk-management-report disk-space-summary npm_install' \
    >>"$clean/examples.md"
git -C "$clean" add -- README.md examples.md

negative="$tmp/negative"
mkdir -p "$negative"
git -C "$negative" init -q
git -C "$negative" config user.name "PromptKit scanner fixture"
git -C "$negative" config user.email "scanner-fixture@example.invalid"
printf '%s\n' "$openai_classic_key" >"$negative/todelete.txt"
printf '%s\n' 'ordinary baseline' >"$negative/keep.txt"
git -C "$negative" add -- todelete.txt keep.txt
git -C "$negative" commit -q -m baseline
printf '%s\n' 'harmless documentation text' >"$negative/notes.md"
git -C "$negative" add -- notes.md
printf '%s\n' "$openai_project_token" >"$negative/unstaged.txt"
git -C "$negative" rm -q todelete.txt

invalid_root="$tmp/not-a-git-repository-$aws_key"

unscannable="$tmp/unscannable"
mkdir -p "$unscannable"
git -C "$unscannable" init -q
git -C "$unscannable" config user.name "PromptKit scanner fixture"
git -C "$unscannable" config user.email "scanner-fixture@example.invalid"
printf '%s\n' 'opaque.fixture -diff' >"$unscannable/.gitattributes"
printf '%s\n' 'ordinary staged baseline' >"$unscannable/opaque.fixture"
printf '%s\n' 'ordinary staged baseline' >"$unscannable/nul.fixture"
git -C "$unscannable" add -- .gitattributes opaque.fixture nul.fixture
git -C "$unscannable" commit -q -m baseline
printf '%s\n' "$aws_key" >"$unscannable/opaque.fixture"
printf 'prefix\0%s\n' "$aws_key" >"$unscannable/nul.fixture"
git -C "$unscannable" add -- opaque.fixture nul.fixture
for path in opaque.fixture nul.fixture; do
    binary_diff=$(git -C "$unscannable" diff --cached --no-ext-diff --no-textconv --unified=0 -- "$path")
    [[ "$binary_diff" == *'Binary files '*" differ"* ]] || fail "binary-diff regression fixture did not produce Git binary output for $path"
done

run_engine() {
    local awk_bin="$1"
    local output status category escaped_value

    status=0
    output=$(PROMPTKIT_AWK="$awk_bin" bash "$scanner" "$positive") || status=$?
    [[ "$status" -eq 1 ]] || fail "$awk_bin should return 1 when supported patterns are found"

    for category in \
        'private-key marker' \
        'AWS access-key pattern' \
        'GitHub token pattern' \
        'GitHub fine-grained token pattern' \
        'GitHub OAuth token pattern' \
        'GitHub user token pattern' \
        'GitHub server token pattern' \
        'GitHub refresh token pattern' \
        'Slack token pattern' \
        'Google API key pattern' \
        'Stripe live-key pattern' \
        'JWT-like token pattern' \
        'OpenAI project-token pattern' \
        'Anthropic API-key pattern' \
        'npm access-token pattern' \
        'Stripe test-key pattern' \
        'Stripe restricted-key pattern' \
        'OpenAI classic-key pattern' \
        'password-assignment pattern' \
        'high-entropy secret-assignment pattern'; do
        [[ "$output" == *"$category"* ]] || fail "$awk_bin missed the $category detector"
    done

    [[ $(grep -Fc 'GitHub token pattern' <<< "$output") -eq 5 ]] ||
        fail "$awk_bin missed a pathname positive control"
    [[ "$output" == *"$escaped_newline_path:1"* ]] ||
        fail "$awk_bin did not safely report the escaped newline path"
    [[ "$output" == *"$escaped_pathspec_path:1"* ]] ||
        fail "$awk_bin did not safely report the literal-pathspec path"
    [[ "$output" == *"context.txt:5"* ]] ||
        fail "$awk_bin reported an incorrect line number for a modified file"
    [[ "$output" == *"masked.fixture:1"* ]] ||
        fail "$awk_bin let Git textconv hide a staged credential"
    [[ "$output" == *"credential-REDACTED.txt:1"* ]] ||
        fail "$awk_bin exposed a credential-shaped filename instead of redacting it"
    [[ "$output" == *"credential-REDACTED:1"* && "$output" != *'synthetic-value'* ]] ||
        fail "$awk_bin exposed a password-shaped value in a staged filename"
    [[ "$output" == *"npmcred-REDACTED.txt:1"* && "$output" != *"$npm_token"* ]] ||
        fail "$awk_bin did not redact an extended-family token in a staged filename"

    for expected in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21; do
        [[ "$output" == *"ordinary.txt:$expected"* ]] ||
            fail "$awk_bin reported an incorrect line number for ordinary.txt"
    done

    [[ $(grep -c '^Potential ' <<< "$output") -eq 28 ]] ||
        fail "$awk_bin returned an unexpected detection count"

    for escaped_value in \
        "$private_marker" "$aws_key" "$classic_token" "$fine_token" \
        "$stripe_key" "$jwt" "$password_assignment" "$aws_key_on_later_line" \
        "$unquoted_assignment" "$oauth_token" "$user_token" "$server_token" \
        "$refresh_token" "$slack_token" "$google_key" "$entropy_assignment" \
        "$openai_project_token" "$anthropic_token" "$npm_token" \
        "$stripe_test_key" "$stripe_restricted_key" "$openai_classic_key"; do
        [[ "$output" != *"$escaped_value"* ]] || fail "$awk_bin leaked a matching value"
    done

    status=0
    output=$(PROMPTKIT_AWK="$awk_bin" bash "$scanner" "$clean") || status=$?
    [[ "$status" -eq 0 && -z "$output" ]] ||
        fail "$awk_bin should pass clean staged content without output"

    status=0
    output=$(PROMPTKIT_AWK="$awk_bin" bash "$scanner" "$negative") || status=$?
    [[ "$status" -eq 0 && -z "$output" ]] ||
        fail "$awk_bin should ignore unstaged and removed-only credential content"

    status=0
    output=$(PROMPTKIT_AWK="$awk_bin" bash "$scanner" "$invalid_root" 2>&1) || status=$?
    [[ "$status" -eq 2 ]] || fail "$awk_bin should fail closed when the repository cannot be scanned"
    [[ "$output" == *'stop before committing'* ]] ||
        fail "$awk_bin did not explain that an incomplete scan must stop"
    [[ "$output" != *"$aws_key"* ]] ||
        fail "$awk_bin exposed a raw Git diagnostic for the credential-shaped repository path"

    for path in opaque.fixture nul.fixture; do
        git -C "$unscannable" reset -q HEAD -- opaque.fixture nul.fixture
        git -C "$unscannable" add -- "$path"
        status=0
        output=$(PROMPTKIT_AWK="$awk_bin" bash "$scanner" "$unscannable" 2>&1) || status=$?
        [[ "$status" -eq 2 ]] || fail "$awk_bin should fail closed when Git classifies staged $path as binary"
        [[ "$output" == *'could not inspect a binary diff'* && "$output" != *"$aws_key"* ]] ||
            fail "$awk_bin did not fail closed without exposing binary staged content from $path"
    done

    printf 'PASS: %s detected twenty-eight redacted matches, ignored textconv, handled tricky paths and modified-file lines; clean and unstaged/removed-only input passed and scan errors and binary-classified diffs failed closed.\n' "$awk_bin"
}

run_engine awk
if command -v mawk >/dev/null 2>&1; then
    run_engine mawk

    traditional_awk="$tmp/mawk-traditional"
    printf '%s\n' '#!/usr/bin/env bash' 'exec mawk -W traditional "$@"' >"$traditional_awk"
    chmod +x "$traditional_awk"
    run_engine "$traditional_awk"
fi

# --- Narrative-Surface Staged Scan Tests ---
slash='/'
backslash="\\"
narrative_posix="${slash}home${slash}narrative-fixture${slash}project"
narrative_macos="${slash}Users${slash}narrative-fixture${slash}project"
narrative_windows="C:${backslash}Users${backslash}narrative-fixture"
roadmap_marker=$(printf 'internal%sroadmap' ' ')

narrative_repo="$tmp/narrative"
mkdir -p "$narrative_repo"
git -C "$narrative_repo" init -q
git -C "$narrative_repo" config user.name "PromptKit narrative fixture"
git -C "$narrative_repo" config user.email "narrative-fixture@example.invalid"
printf '%s\n' 'ordinary baseline notes' >"$narrative_repo/notes.md"
git -C "$narrative_repo" add -- notes.md
git -C "$narrative_repo" commit -q -m baseline

# Scenario 1: clean staged content passes silently.
printf '%s\n' 'ordinary staged notes' >"$narrative_repo/clean.md"
git -C "$narrative_repo" add -- clean.md
status=0
output=$(bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 0 && -z "$output" ]] || fail 'a clean staged tree should pass with no narrative output'
git -C "$narrative_repo" reset -q HEAD -- clean.md

# Scenario 2: absolute local path and roadmap markers exit 3 with remediation.
{
    printf 'home path: %s\n' "$narrative_posix"
    printf 'mac path: %s\n' "$narrative_macos"
    printf 'win path: %s\n' "$narrative_windows"
    printf 'plan: %s\n' "$roadmap_marker"
} >"$narrative_repo/notes.md"
git -C "$narrative_repo" add -- notes.md
status=0
output=$(bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 3 ]] || fail "a narrative finding should exit 3, got $status"
for rule in HOME_ABSOLUTE_PATH MACOS_USERS_PATH WINDOWS_USERS_PATH INTERNAL_ROADMAP; do
    [[ "$output" == *"Narrative surface $rule"* ]] || fail "narrative scan missed the $rule detector"
done
[[ "$output" == *'notes.md:1'* && "$output" == *'notes.md:4'* ]] ||
    fail 'narrative scan reported an incorrect or missing file:line'
[[ "$output" == *'relativize'* ]] || fail 'narrative finding omitted the remediation guidance'
[[ "$output" == *'not a credential'* ]] || fail 'narrative finding did not state it is not a credential'
[[ "$output" != *"$narrative_posix"* ]] || fail 'narrative scan leaked the matching absolute path'

# Scenario 3: an allowlisted staged path does not fire.
git -C "$narrative_repo" reset -q HEAD -- notes.md
git -C "$narrative_repo" checkout -q -- notes.md
mkdir -p "$narrative_repo/docs/reviews"
printf 'source %s\n' "$narrative_posix" >"$narrative_repo/docs/reviews/2026-10-02-pr495-review.md"
git -C "$narrative_repo" add -- docs/reviews/2026-10-02-pr495-review.md
status=0
output=$(bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 0 && -z "$output" ]] || fail 'an allowlisted staged path should not raise a narrative finding'

# Scenario 6: pre-existing absolute paths outside the staged diff are not re-flagged.
git -C "$narrative_repo" reset -q HEAD -- docs
rm -rf "$narrative_repo/docs"
printf 'preexisting %s\nsecond line\n' "$narrative_posix" >"$narrative_repo/history.md"
git -C "$narrative_repo" add -- history.md
git -C "$narrative_repo" commit -q -m 'record narrative'
printf 'preexisting %s\nsecond line edited\n' "$narrative_posix" >"$narrative_repo/history.md"
git -C "$narrative_repo" add -- history.md
status=0
output=$(bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 0 && -z "$output" ]] ||
    fail 'an untouched pre-existing absolute path must not be re-flagged by a later edit'

# Scenario 4: secrets keep precedence at exit 1 when a narrative finding co-occurs.
git -C "$narrative_repo" reset -q HEAD -- history.md
git -C "$narrative_repo" checkout -q -- history.md
printf 'leak %s\nkey AKIA%s\n' "$narrative_posix" "$(printf '%016d' 0)" >"$narrative_repo/mixed.md"
git -C "$narrative_repo" add -- mixed.md
status=0
output=$(bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 1 ]] || fail 'a secret must keep precedence at exit 1 over a narrative finding'
[[ "$output" == *'Narrative surface'* && "$output" == *'AWS access-key pattern'* ]] ||
    fail 'a co-occurring secret and narrative finding should both be reported'

# Scenario 5: a missing shipped or overridden rules file is fail-closed at exit 2.
status=0
output=$(PROMPTKIT_NARRATIVE_RULES_EXTRA="$tmp/absent-rules.txt" bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail 'a missing narrative rules extension should fail closed at exit 2'
[[ "$output" == *'narrative-surface rules extension'* ]] ||
    fail 'the missing-extension failure did not name the unreadable rules file'

isolated="$tmp/isolated-scripts"
mkdir -p "$isolated"
cp "$scanner" "$isolated/"
status=0
output=$(bash "$isolated/scan-staged-secrets.sh" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail 'a scanner without its shipped rules files should fail closed at exit 2'

# Scenario 5b: malformed rules or allowlist rows fail closed, never silently narrow coverage.
malformed_rules="$tmp/malformed-rules.txt"
printf '%s\n' 'MALFORMED NO PIPES' >"$malformed_rules"
status=0
output=$(PROMPTKIT_NARRATIVE_RULES_EXTRA="$malformed_rules" bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail 'a malformed extra rules row should fail closed at exit 2'
[[ "$output" == *'malformed narrative-surface rules row'* ]] ||
    fail 'the malformed-rule failure did not name the row violation'

piped_rules="$tmp/piped-rules.txt"
printf '%s\n' 'HOSTNAME|foo|bar|high' >"$piped_rules"
status=0
output=$(PROMPTKIT_NARRATIVE_RULES_EXTRA="$piped_rules" bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail 'a rules row whose regex contains a pipe should fail closed at exit 2'

malformed_paths="$tmp/malformed-paths.txt"
printf '%s\n' 'docs/**' >"$malformed_paths"
status=0
output=$(PROMPTKIT_NARRATIVE_PATHS_EXTRA="$malformed_paths" bash "$scanner" "$narrative_repo" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail 'a malformed extra allowlist row should fail closed at exit 2'
[[ "$output" == *'malformed narrative-surface allowlist row'* ]] ||
    fail 'the malformed-allowlist failure did not name the row violation'

# --- Probe Purge & Credential Filename Gate Tests ---
hygiene_repo="$tmp/hygiene_repo"
mkdir -p "$hygiene_repo"
git -C "$hygiene_repo" init -q
git -C "$hygiene_repo" config user.name "PromptKit hygiene fixture"
git -C "$hygiene_repo" config user.email "hygiene-fixture@example.invalid"

# Baseline commit with an existing debug statement and a secret
echo 'console.log("DEBUG: existing_secret_token=abcd1234efgh");' > "$hygiene_repo/app.js"
git -C "$hygiene_repo" add app.js
git -C "$hygiene_repo" commit -q -m "initial commit with debug"

run_probe_check() {
    local target_repo="$1"
    git -C "$target_repo" diff --cached -U0 --no-ext-diff --no-textconv | awk '/^@@ / { h = 1; next } h && /^\+/ { if (substr($0, 2) ~ /\[DEBUG-|console\.log\("DEBUG|dbg!\(/) p = 1 } END { if (p) exit 10 }'
    local -a s=("${PIPESTATUS[@]}")
    if [ "${s[1]}" -eq 10 ]; then echo "PROBES_FOUND"; elif [ "${s[0]}" -ne 0 ]; then echo "DIFF_FAILED"; else echo "CLEAN"; fi
}

# Case 1: Removing the debug statement (deleted line only)
echo 'console.log("clean app");' > "$hygiene_repo/app.js"
git -C "$hygiene_repo" add app.js

probe_res=$(run_probe_check "$hygiene_repo")
[[ "$probe_res" == "CLEAN" ]] || fail "Deleting a debug probe must be CLEAN, got $probe_res"

# Case 2: Adding a new debug statement
echo 'console.log("DEBUG: new probe");' >> "$hygiene_repo/app.js"
git -C "$hygiene_repo" add app.js

probe_res=$(run_probe_check "$hygiene_repo")
[[ "$probe_res" == "PROBES_FOUND" ]] || fail "Adding a debug probe must be PROBES_FOUND, got $probe_res"

# Case 3: Adding a debug probe with leading plus (e.g. ++counter)
echo '++counter; console.log("DEBUG: leading plus probe");' > "$hygiene_repo/app.js"
git -C "$hygiene_repo" add app.js

probe_res=$(run_probe_check "$hygiene_repo")
[[ "$probe_res" == "PROBES_FOUND" ]] || fail "Adding a leading-plus debug probe must be PROBES_FOUND, got $probe_res"

# Case 4: Large diff with early probe under pipefail (consumes stream without SIGPIPE)
(
    set -o pipefail
    large_repo="$tmp/large_repo"
    mkdir -p "$large_repo"
    git -C "$large_repo" init -q
    git -C "$large_repo" config user.name "PromptKit hygiene fixture"
    git -C "$large_repo" config user.email "hygiene-fixture@example.invalid"
    {
        echo 'console.log("DEBUG: early probe");'
        for i in $(seq 1 30000); do echo "console.log('line $i');"; done
    } > "$large_repo/large.js"
    git -C "$large_repo" add large.js
    p_res=$(run_probe_check "$large_repo")
    [[ "$p_res" == "PROBES_FOUND" ]] || fail "Large diff with early probe under pipefail must be PROBES_FOUND, got $p_res"
)

# Case 5: Failed diff inspection
probe_res=$(run_probe_check "$tmp/nonexistent-repo" 2>/dev/null)
[[ "$probe_res" == "DIFF_FAILED" ]] || fail "Diff failure must be DIFF_FAILED, got $probe_res"

# Case 6: Credential filename gate exact template exclusions and quoted path handling
mkdir -p "$hygiene_repo/subdir"
touch "$hygiene_repo/.env.example" "$hygiene_repo/subdir/.env.template" "$hygiene_repo/.env.sample" "$hygiene_repo/.env.dist"
touch "$hygiene_repo/.env.test" "$hygiene_repo/.env.example.production" "$hygiene_repo/subdir/.env.sample-secret" "$hygiene_repo/id_rsa" "$hygiene_repo/cert.pem" "$hygiene_repo/.env"
touch "$hygiene_repo/.env.local backup" "$hygiene_repo/private key.pem"

flagged_files=$(git -C "$hygiene_repo" status --porcelain -z -uall | awk -v RS='\0' 'NF { p=$0; sub(/^[MADRCU?! ][MADRCU?! ] /, "", p); n=split(p, a, "/"); f=a[n]; if (f ~ /(\.pem|\.key)$|id_rsa|credentials\.json|^\.env/) if (f !~ /^\.env\.(example|template|sample|dist)$/) print p }')

[[ "$flagged_files" == *".env.test"* ]] || fail ".env.test was not flagged"
[[ "$flagged_files" == *".env.example.production"* ]] || fail ".env.example.production was not flagged"
[[ "$flagged_files" == *".env.sample-secret"* ]] || fail ".env.sample-secret was not flagged"
[[ "$flagged_files" == *".env.local backup"* ]] || fail ".env.local backup was not flagged"
[[ "$flagged_files" == *"private key.pem"* ]] || fail "private key.pem was not flagged"
[[ "$flagged_files" == *"id_rsa"* ]] || fail "id_rsa was not flagged"
[[ "$flagged_files" == *"cert.pem"* ]] || fail "cert.pem was not flagged"
[[ "$flagged_files" == *".env"* ]] || fail ".env was not flagged"

# Explicitly assert all 4 safe exemptions are not in flagged_files
while IFS= read -r f; do
    [[ "$f" != ".env.example" ]] || fail ".env.example should be exempted"
    [[ "$f" != "subdir/.env.template" ]] || fail "subdir/.env.template should be exempted"
    [[ "$f" != ".env.sample" ]] || fail ".env.sample should be exempted"
    [[ "$f" != ".env.dist" ]] || fail ".env.dist should be exempted"
done <<< "$flagged_files"

# Bundle fixtures: a published conformance capture carries its seeded fixture as
# a git bundle, which Git classifies as binary. A bundle under
# docs/internal/host-conformance/ is verified, unpacked, and scanned as staged
# additions; every other binary diff still fails closed.
bundle_seed="$tmp/bundle-seed"
mkdir -p "$bundle_seed"
git -C "$bundle_seed" init -q
git -C "$bundle_seed" config user.name "PromptKit scanner fixture"
git -C "$bundle_seed" config user.email "scanner-fixture@example.invalid"
printf '%s\n' 'fixture readme' >"$bundle_seed/README.md"
git -C "$bundle_seed" add -- README.md
git -C "$bundle_seed" commit -q -m baseline

new_bundle_repository() { # $1 repository, $2 directory inside it, $3 seed repository
    mkdir -p "$1/$2"
    git -C "$1" init -q
    git -C "$1" config user.name "PromptKit scanner fixture"
    git -C "$1" config user.email "scanner-fixture@example.invalid"
    git -C "$3" bundle create "$1/$2/repository.bundle" --all >/dev/null 2>&1
    git -C "$1" add -- "$2/repository.bundle"
}

bundle_clean="$tmp/bundle-clean"
new_bundle_repository "$bundle_clean" "docs/internal/host-conformance/clean" "$bundle_seed"
status=0
output=$(bash "$scanner" "$bundle_clean" 2>&1) || status=$?
[[ "$status" -eq 0 ]] || fail "a clean conformance bundle must scan clean, got exit $status: $output"
[[ "$output" != *'Potential '* ]] || fail "a clean conformance bundle produced a false positive: $output"

bundle_secret_seed="$tmp/bundle-secret-seed"
mkdir -p "$bundle_secret_seed"
git -C "$bundle_secret_seed" init -q
git -C "$bundle_secret_seed" config user.name "PromptKit scanner fixture"
git -C "$bundle_secret_seed" config user.email "scanner-fixture@example.invalid"
printf '%s\n' "token = $aws_key" >"$bundle_secret_seed/secret.txt"
git -C "$bundle_secret_seed" add -- secret.txt
git -C "$bundle_secret_seed" commit -q -m baseline

bundle_secret="$tmp/bundle-secret"
new_bundle_repository "$bundle_secret" "docs/internal/host-conformance/secret" "$bundle_secret_seed"
status=0
output=$(bash "$scanner" "$bundle_secret" 2>&1) || status=$?
[[ "$status" -eq 1 ]] || fail "a secret-bearing conformance bundle must be detected, got exit $status: $output"
[[ "$output" == *'repository.bundle: Potential AWS access-key pattern'* ]] || fail "a secret-bearing conformance bundle did not report the AWS access-key pattern against the bundle path"
[[ "$output" == *'secret.txt:1'* ]] || fail "a secret-bearing conformance bundle did not name the bundled file and line"
[[ "$output" != *"$aws_key"* ]] || fail "a secret-bearing conformance bundle leaked the matched content"

bundle_corrupt="$tmp/bundle-corrupt"
mkdir -p "$bundle_corrupt/docs/internal/host-conformance/corrupt"
git -C "$bundle_corrupt" init -q
git -C "$bundle_corrupt" config user.name "PromptKit scanner fixture"
git -C "$bundle_corrupt" config user.email "scanner-fixture@example.invalid"
printf '%s\n' 'not a git bundle' >"$bundle_corrupt/docs/internal/host-conformance/corrupt/repository.bundle"
git -C "$bundle_corrupt" add -- "docs/internal/host-conformance/corrupt/repository.bundle"
status=0
output=$(bash "$scanner" "$bundle_corrupt" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail "a corrupt conformance bundle must fail closed, got exit $status: $output"
[[ "$output" == *'could not verify a staged conformance bundle'* ]] || fail "a corrupt conformance bundle did not fail closed with a verification diagnostic"

bundle_outside="$tmp/bundle-outside"
new_bundle_repository "$bundle_outside" "assets" "$bundle_seed"
status=0
output=$(bash "$scanner" "$bundle_outside" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail "a bundle outside the published evidence directory must fail closed, got exit $status: $output"
[[ "$output" == *'could not inspect a binary diff'* ]] || fail "a bundle outside the published evidence directory did not fail closed as a binary diff"

bundle_nested_seed="$tmp/bundle-nested-seed"
mkdir -p "$bundle_nested_seed/docs/internal/host-conformance/inner"
git -C "$bundle_nested_seed" init -q
git -C "$bundle_nested_seed" config user.name "PromptKit scanner fixture"
git -C "$bundle_nested_seed" config user.email "scanner-fixture@example.invalid"
git -C "$bundle_seed" bundle create "$bundle_nested_seed/docs/internal/host-conformance/inner/repository.bundle" --all >/dev/null 2>&1
git -C "$bundle_nested_seed" add -- "docs/internal/host-conformance/inner/repository.bundle"
git -C "$bundle_nested_seed" commit -q -m baseline

bundle_nested="$tmp/bundle-nested"
new_bundle_repository "$bundle_nested" "docs/internal/host-conformance/nested" "$bundle_nested_seed"
status=0
output=$(bash "$scanner" "$bundle_nested" 2>&1) || status=$?
[[ "$status" -eq 2 ]] || fail "a bundle nested inside a conformance bundle must fail closed, got exit $status: $output"
[[ "$output" == *'could not inspect a staged conformance bundle'* ]] || fail "a nested conformance bundle did not fail closed with an inspection diagnostic"

printf '%s\n' 'Conformance bundle scanning: clean, secret-bearing, corrupt, out-of-scope and nested bundles behaved as specified.'
printf '%s\n' 'Probe purge and credential filename gate tests passed.'
printf '%s\n' 'Staged secret scan regression tests passed.'
