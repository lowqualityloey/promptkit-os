#!/usr/bin/env bash
# PromptKit OS - human-only shell guard fixtures (issue #883).
#
# Proves the opt-in Claude Code PreToolUse adapter fails closed for agent
# release commands, allows read-only inspection, and never installs itself
# by default. Every case runs in a throwaway directory under a temp root.

set -euo pipefail

repo_root="$(builtin cd -- "$(dirname -- "$0")/../.." && pwd -P)"
checker_sh="$repo_root/scripts/check-human-only-shell-guard.sh"
installer_sh="$repo_root/scripts/install-human-only-shell-guard.sh"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

passed=0
failed=0

pass() { passed=$((passed + 1)); printf 'PASS|%s\n' "$1"; }
fail() { failed=$((failed + 1)); printf 'FAIL|%s\n' "$1" >&2; }

expect_exit() {
    local name="$1" want="$2" got="$3"
    if [ "$got" -eq "$want" ]; then pass "$name"; else fail "$name (exit $got, want $want)"; fi
}

expect_contains() {
    local name="$1" needle="$2" haystack="$3"
    case "$haystack" in
        *"$needle"*) pass "$name" ;;
        *) fail "$name (missing: $needle)" ;;
    esac
}

expect_not_contains() {
    local name="$1" needle="$2" haystack="$3"
    case "$haystack" in
        *"$needle"*) fail "$name (unexpected: $needle)" ;;
        *) pass "$name" ;;
    esac
}

expect_equal() {
    local name="$1" want="$2" got="$3"
    if [ "$want" = "$got" ]; then pass "$name"; else fail "$name (got $got, want $want)"; fi
}

json_wrap() {
    CMD="$1" node -e 'process.stdout.write(JSON.stringify({hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:process.env.CMD}}))'
}

run_guard() {
    local cmd="$1" payload
    shift
    payload="$(json_wrap "$cmd")"
    guard_rc=0
    guard_out="$(printf '%s' "$payload" | bash "$checker_sh" "$@" 2>&1)" || guard_rc=$?
}

run_raw() {
    local payload="$1"
    shift
    raw_rc=0
    raw_out="$(printf '%s' "$payload" | bash "$checker_sh" "$@" 2>&1)" || raw_rc=$?
}

run_installer() {
    local root="$1"
    shift
    inst_rc=0
    inst_out="$(bash "$installer_sh" --root "$root" "$@" 2>&1)" || inst_rc=$?
}

expect_allowed() {
    local name="$1" cmd="$2"
    run_guard "$cmd"
    expect_exit "$name" 0 "$guard_rc"
    expect_contains "$name reports ALLOW" "human-only-shell-guard|ALLOW" "$guard_out"
}

expect_blocked() {
    local name="$1" cmd="$2"
    run_guard "$cmd"
    expect_exit "$name" 2 "$guard_rc"
    expect_contains "$name reports BLOCK" "human-only-shell-guard|BLOCK" "$guard_out"
    expect_contains "$name names the exact command" "Command: $cmd" "$guard_out"
}

# --- read-only inspection is allowed ------------------------------------

expect_allowed "bare git tag lists refs" "git tag"
expect_allowed "git tag --list is read-only" "git tag --list"
expect_allowed "git tag -l with a pattern is read-only" "git tag -l 'v*'"
expect_allowed "git tag -n is read-only" "git tag -n"
expect_allowed "git tag -n5 is read-only" "git tag -n5"
expect_allowed "git tag --contains is read-only" "git tag --contains HEAD"
expect_allowed "git tag --points-at is read-only" "git tag --points-at HEAD"
expect_allowed "git tag -v verifies only" "git tag -v v1.2.3"
expect_allowed "gh release view is read-only" "gh release view v1"
expect_allowed "gh release list is read-only" "gh release list"
expect_allowed "gh release download is read-only" "gh release download v1"
expect_allowed "gh release verify is read-only" "gh release verify v1"
expect_allowed "gh workflow list is read-only" "gh workflow list"
expect_allowed "gh workflow view is read-only" "gh workflow view deploy.yml"
expect_allowed "gh workflow help is read-only" "gh workflow --help"
expect_allowed "gh api GET releases is read-only" "gh api repos/o/r/releases"
expect_allowed "gh api GET workflow dispatch is read-only" "gh api repos/o/r/actions/workflows/deploy.yml/dispatches"
expect_allowed "gh api explicit GET workflow dispatch is read-only" "gh api -X GET repos/o/r/actions/workflows/deploy.yml/dispatches"
expect_allowed "ordinary branch push is allowed" "git push origin main"
expect_allowed "git status is unrelated" "git status"
expect_allowed "quoted tag text is not executed" "echo \"git tag v1\""
expect_allowed "printf tag text is not executed" "printf '%s\\n' 'git tag v1'"
expect_allowed "git log is unrelated" "git log --oneline"
expect_allowed "gh pr view is unrelated" "gh pr view 1"
expect_allowed "npm test is unrelated" "npm test"

# --- tag creation and mutation fail closed -------------------------------

expect_blocked "plain git tag write" "git tag v1.2.3"
expect_blocked "annotated tag write" "git tag -a v1.2.3 -m release"
expect_blocked "signed tag write" "git tag -s v1.2.3 -m release"
expect_blocked "tag delete" "git tag -d v1"
expect_blocked "tag force" "git tag -f v1"
expect_blocked "long annotate flag" "git tag --annotate v1"
expect_blocked "long cleanup option" "git tag --cleanup=strip v1"
expect_blocked "combined short annotate flags" "git tag -am release v1"

# --- release and tag pushes fail closed ----------------------------------

expect_blocked "push an explicit tag ref" "git push origin refs/tags/v1"
expect_blocked "push a tag through HEAD" "git push origin HEAD:refs/tags/v1"
expect_blocked "push --tags" "git push --tags origin"
expect_blocked "push --follow-tags" "git push --follow-tags origin main"
expect_blocked "push --mirror" "git push --mirror"
expect_blocked "push --delete" "git push --delete origin v1"
expect_blocked "push a version-like ref" "git push origin v1.2.3"
expect_blocked "push a bare version tag" "git push origin v1"
expect_blocked "push a deleted tag ref" "git push origin :refs/tags/v1"
expect_blocked "push a deleted version ref" "git push origin :v1.0.0"
expect_blocked "push a version ref through HEAD" "git push origin HEAD:v1.0.0"
expect_blocked "attached git -c before tag" "git -cuser.name=x tag v1.0.0"
expect_blocked "lowercase git -p before tag" "git -p tag v1.0.0"
expect_blocked "gh api attached uppercase field" "gh api repos/o/r/releases -Ftag_name=v1.0.0"
expect_blocked "gh api git tags field" "gh api repos/o/r/git/tags -f tag=v1.0.0"
expect_blocked "push --delete blocks an ordinary branch" "git push origin --delete feat/my-branch"

# --- non-semver local tags are resolved from the repository --------------

tag_repo="$tmp/tag-repo"
mkdir -p "$tag_repo"
git -C "$tag_repo" init -q
git -C "$tag_repo" config user.email "fixture@example.invalid"
git -C "$tag_repo" config user.name "Fixture"
git -C "$tag_repo" config commit.gpgsign false
git -C "$tag_repo" commit -q --allow-empty -m "fixture commit"
git -C "$tag_repo" branch feature/ordinary
git -C "$tag_repo" tag nightly
git -C "$tag_repo" branch stable
git -C "$tag_repo" tag stable
git -C "$tag_repo" tag production

run_guard "git push origin nightly" --root "$tag_repo"
expect_exit "local tag push blocks with the repository root" 2 "$guard_rc"
expect_contains "local tag push names the tag ref" "Rule: non-semver or ambiguous tag push (nightly)" "$guard_out"
run_guard "git push origin HEAD:nightly" --root "$tag_repo"
expect_exit "local tag as a split destination blocks" 2 "$guard_rc"
run_guard "git push origin nightly:refs/heads/release" --root "$tag_repo"
expect_exit "local tag as a split source blocks" 2 "$guard_rc"
run_guard "git push origin :nightly" --root "$tag_repo"
expect_exit "local tag deletion blocks" 2 "$guard_rc"
run_guard "git push origin stable" --root "$tag_repo"
expect_exit "ambiguous tag and branch blocks" 2 "$guard_rc"
run_guard "git -C $tag_repo push origin production"
expect_exit "git -C resolves the repository for tag detection" 2 "$guard_rc"
run_guard "git push origin feature/ordinary" --root "$tag_repo"
expect_exit "ordinary non-semver branch push is allowed" 0 "$guard_rc"
run_guard "git push origin refs/heads/feature/ordinary" --root "$tag_repo"
expect_exit "explicit ordinary branch ref push is allowed" 0 "$guard_rc"
run_guard "git -C $tag_repo push origin feature/ordinary"
expect_exit "git -C allows an ordinary branch" 0 "$guard_rc"

# --- unreadable repository metadata fails closed -------------------------

broken_repo="$tmp/broken-repo"
mkdir -p "$broken_repo/.git"
run_guard "git push origin feature/ordinary" --root "$broken_repo"
expect_exit "unreadable repository metadata fails closed" 2 "$guard_rc"
expect_contains "unreadable repository metadata is named" "could not inspect local git refs" "$guard_out"

# --- hosted release writes fail closed -----------------------------------

expect_blocked "gh release create" "gh release create v1 --notes release"
expect_blocked "gh release edit" "gh release edit v1 --notes updated"
expect_blocked "gh release delete" "gh release delete v1"
expect_blocked "gh release upload" "gh release upload v1 artifact.zip"
expect_blocked "gh release delete-asset" "gh release delete-asset v1 artifact.zip"
expect_blocked "gh api POST release" "gh api -X POST repos/o/r/releases -f tag_name=v1"
expect_blocked "gh api PATCH tag ref" "gh api -X PATCH repos/o/r/git/refs/tags/v1"
expect_blocked "gh api DELETE release" "gh api -X DELETE repos/o/r/releases/1"
expect_blocked "gh api compact POST" "gh api -XPOST repos/o/r/releases"
expect_blocked "gh api graphql mutation" "gh api graphql -f query='mutation { deleteRelease(input:{}) { clientMutationId } }'"
expect_blocked "gh api graphql input file" "gh api graphql -f query=@mutation.gql"
expect_blocked "gh api GET with fields" "gh api repos/o/r/releases -f tag_name=v1"
expect_blocked "gh workflow run" "gh workflow run deploy.yml"
expect_blocked "gh workflow enable" "gh workflow enable deploy.yml"
expect_blocked "gh workflow disable" "gh workflow disable deploy.yml"
expect_blocked "gh workflow option-ordered run" "gh --repo o/r workflow run deploy.yml"
expect_blocked "gh workflow run through a shell" "bash -c \"gh workflow run deploy.yml\""
expect_blocked "gh api POST workflow dispatch" "gh api -X POST repos/o/r/actions/workflows/deploy.yml/dispatches -f ref=main"
expect_blocked "gh api field-bearing workflow dispatch" "gh api repos/o/r/actions/workflows/deploy.yml/dispatches -f ref=main"
expect_blocked "gh api PATCH workflow dispatch" "gh api -X PATCH repos/o/r/actions/workflows/deploy.yml/dispatches"


# --- wrappers and nested shells cannot hide a release write --------------

expect_blocked "bash -c wrapper" "bash -c \"git tag v1\""
expect_blocked "sh -lc wrapper" "sh -lc \"git tag v1\""
expect_blocked "sudo wrapper" "sudo -u root git tag v1"
expect_blocked "env wrapper" "env FOO=1 git tag v1"
expect_blocked "absolute git path" "/usr/bin/git tag v1"
expect_blocked "command wrapper" "command git tag v1"
expect_blocked "timeout wrapper" "timeout 5 git tag v1"
expect_blocked "setsid wrapper" "setsid git tag v1"
expect_blocked "nohup wrapper" "nohup git tag v1"
expect_blocked "nice wrapper" "nice -n 5 git tag v1"
expect_blocked "pwsh -Command wrapper" "pwsh -Command \"git tag v1\""
expect_blocked "powershell -Command wrapper" "powershell -Command \"git tag v1\""
expect_blocked "cmd /c wrapper" "cmd /c \"git tag v1\""
expect_blocked "eval wrapper" "eval \"git tag v1\""
expect_blocked "command substitution" '$(git tag v1)'
expect_blocked "quoted command substitution" 'echo "$(git tag v1)"'
expect_blocked "leading assignment" "VERSION=1 git tag v1"
expect_blocked "nested gh release" "bash -c \"gh release create v1\""
expect_blocked "nested tag push" "bash -c \"git push origin refs/tags/v1\""

# --- payload contract fails closed ---------------------------------------

run_raw ""
expect_exit "empty stdin errors" 2 "$raw_rc"
expect_contains "empty stdin names the payload" "hook payload is empty" "$raw_out"

run_raw "   "
expect_exit "whitespace stdin errors" 2 "$raw_rc"

run_raw "{bad"
expect_exit "invalid JSON errors" 2 "$raw_rc"
expect_contains "invalid JSON names the payload" "not valid JSON" "$raw_out"

run_raw "[]"
expect_exit "array payload errors" 2 "$raw_rc"

run_raw "null"
expect_exit "null payload errors" 2 "$raw_rc"

run_raw "{}"
expect_exit "object without command errors" 2 "$raw_rc"

run_raw '{"tool_name":"Bash"}'
expect_exit "Bash payload without command errors" 2 "$raw_rc"
expect_contains "missing command is named" "no tool_input.command" "$raw_out"

run_raw '{"tool_input":[]}'
expect_exit "tool_input array errors" 2 "$raw_rc"

run_raw '{"tool_input":{"command":3}}'
expect_exit "non-string command errors" 2 "$raw_rc"

run_raw '{"tool_input":{"command":"   "}}'
expect_exit "blank command errors" 2 "$raw_rc"

run_raw '{"hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"git tag v1"}}'
expect_exit "non-PreToolUse event is skipped" 0 "$raw_rc"
expect_contains "skip names the event" "human-only-shell-guard|SKIP|event=PostToolUse" "$raw_out"

run_raw '{"command":"git tag v1"}'
expect_exit "top-level command is inspected" 2 "$raw_rc"
expect_contains "top-level command blocks" "human-only-shell-guard|BLOCK" "$raw_out"

run_raw '{"tool_name":"Bash","tool_input":{"command":"git tag v1"}}'
expect_exit "PreToolUse without event name is inspected" 2 "$raw_rc"

run_raw '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git status"}}'
expect_exit "PreToolUse without event name allows read-only" 0 "$raw_rc"

large="$(node -e 'process.stdout.write(JSON.stringify({tool_input:{command:"git status"}}).padEnd(1100000, " "))')"
run_raw "$large"
expect_exit "oversized payload errors" 2 "$raw_rc"
expect_contains "oversized payload names the limit" "1 MiB" "$raw_out"

run_guard "git tag v1" --bogus
expect_exit "unknown checker flag errors" 2 "$guard_rc"

run_guard "git tag v1" --root "$tmp/does-not-exist"
expect_exit "missing checker root errors" 2 "$guard_rc"
expect_contains "missing root is named" "--root directory does not exist" "$guard_out"

# --- block message names the rule, exact command and human action --------

run_guard "git tag v1.2.3"
expect_contains "block banner is emitted" "PROMPTKIT HUMAN-ONLY ACTION BLOCKED" "$guard_out"
expect_contains "block names the tag rule" "Rule: git tag write (v1.2.3)" "$guard_out"
expect_contains "block names the exact command" "Command: git tag v1.2.3" "$guard_out"
expect_contains "block cites the action authority model" "protocols/code-quality-gate.md" "$guard_out"
expect_contains "block cites the ship workflow" "workflows/ship.md" "$guard_out"
expect_contains "block names the required human action" "Required human action:" "$guard_out"
expect_contains "block names the release coordinator" "Release Coordinator" "$guard_out"

run_guard "git push --tags"
expect_contains "push block names the push rule" "Rule: release or tag push (--tags)" "$guard_out"
expect_contains "push block names the human push action" "push the release ref" "$guard_out"

run_guard "gh release create v1"
expect_contains "hosted release block names the rule" "Rule: gh release write (create)" "$guard_out"
expect_contains "hosted release block names the human action" "create, edit, delete or upload" "$guard_out"

# --- project-configured deploy, rollback and migration fail closed -------

cfg_root="$tmp/config-root"
mkdir -p "$cfg_root/.promptkit"
printf '%s\n' '{"deploy":["npm run deploy"],"rollback":["npm run rollback"],"productionMigration":["npm run migrate:prod"]}' > "$cfg_root/.promptkit/human-only-commands.json"

run_guard "npm run deploy" --root "$cfg_root"
expect_exit "configured deploy blocks" 2 "$guard_rc"
expect_contains "configured deploy names the rule" "configured deploy, rollback or production-migration command" "$guard_out"
expect_contains "configured deploy names the human operator" "authorized human operator" "$guard_out"

run_guard "sudo npm run rollback" --root "$cfg_root"
expect_exit "configured rollback blocks through sudo" 2 "$guard_rc"

run_guard "bash -c \"npm run migrate:prod\"" --root "$cfg_root"
expect_exit "configured migration blocks through a shell" 2 "$guard_rc"

run_guard "npm run deploy-status" --root "$cfg_root"
expect_exit "configured prefix respects token boundaries" 0 "$guard_rc"

printf '%s\n' '{"deploy":["npm run deploy"]}' > "$cfg_root/.promptkit/human-only-commands.json"
run_guard "npm run deploy --production" --root "$cfg_root"
expect_exit "configured prefix blocks trailing arguments" 2 "$guard_rc"

printf '%s\n' '{"unknown":["npm run deploy"]}' > "$cfg_root/.promptkit/human-only-commands.json"
run_guard "git status" --root "$cfg_root"
expect_exit "unknown policy key fails closed" 2 "$guard_rc"
expect_contains "unknown policy key is named" "unknown configured command policy key" "$guard_out"

printf '%s\n' '{bad' > "$cfg_root/.promptkit/human-only-commands.json"
run_guard "git status" --root "$cfg_root"
expect_exit "invalid policy JSON fails closed" 2 "$guard_rc"

printf '%s\n' '{"deploy":"npm run deploy"}' > "$cfg_root/.promptkit/human-only-commands.json"
run_guard "git status" --root "$cfg_root"
expect_exit "wrong policy value type fails closed" 2 "$guard_rc"

printf '%s\n' '{"deploy":[""]}' > "$cfg_root/.promptkit/human-only-commands.json"
run_guard "git status" --root "$cfg_root"
expect_exit "empty policy entry fails closed" 2 "$guard_rc"

printf '%s\n' '{"deploy":["npm run deploy"]}' > "$cfg_root/.promptkit/human-only-commands.json"
run_guard "git status" --root "$cfg_root" --config missing-policy.json
expect_exit "missing explicit policy fails closed" 2 "$guard_rc"
expect_contains "missing explicit policy is named" "configured command policy not found" "$guard_out"

run_guard "npm run deploy" --root "$cfg_root" --config .promptkit/human-only-commands.json
expect_exit "explicit policy path is honored" 2 "$guard_rc"

# --- installer lifecycle is reversible and idempotent --------------------

created="$tmp/install-created"
mkdir -p "$created"
run_installer "$created" --check
expect_exit "missing settings reports absent" 1 "$inst_rc"
expect_contains "missing settings status" "human-only-shell-guard-install|ABSENT" "$inst_out"

run_installer "$created" --install
expect_exit "fresh install succeeds" 0 "$inst_rc"
expect_contains "fresh install status" "human-only-shell-guard-install|INSTALLED" "$inst_out"
if [ -f "$created/.claude/settings.json" ]; then pass "fresh install creates settings"; else fail "fresh install creates settings"; fi
if grep -q "check-human-only-shell-guard.mjs" "$created/.claude/settings.json"; then pass "settings names the guard"; else fail "settings names the guard"; fi

run_installer "$created" --check
expect_exit "canonical settings report current" 0 "$inst_rc"
expect_contains "canonical settings status" "human-only-shell-guard-install|CURRENT" "$inst_out"

hook_command="$(node -e 'const fs=require("fs");const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));process.stdout.write(d.hooks.PreToolUse[0].hooks[0].command)' "$created/.claude/settings.json")"
expect_contains "hook command checks for node" "command -v node" "$hook_command"
expect_contains "hook command names the missing runtime" "Node.js is unavailable" "$hook_command"
expect_contains "hook command names --remove" "--remove" "$hook_command"
node_rc=0
node_out="$(env -i PATH=/nonexistent CLAUDE_PROJECT_DIR="$created" /bin/sh -c "$hook_command" 2>&1)" || node_rc=$?
expect_exit "hook fails closed when node is absent" 2 "$node_rc"
expect_contains "hook explains the missing node runtime" "Node.js is unavailable" "$node_out"
expect_contains "hook names the removal route" "--remove" "$node_out"

hash_before="$(sha256sum "$created/.claude/settings.json" | cut -d" " -f1)"
run_installer "$created" --install
expect_exit "second install is a no-op" 0 "$inst_rc"
expect_contains "second install reports unchanged" "human-only-shell-guard-install|UNCHANGED" "$inst_out"
hash_after="$(sha256sum "$created/.claude/settings.json" | cut -d" " -f1)"
expect_equal "second install preserves bytes" "$hash_before" "$hash_after"

run_installer "$created" --remove
expect_exit "remove succeeds" 0 "$inst_rc"
expect_contains "remove status" "human-only-shell-guard-install|REMOVED" "$inst_out"
if [ ! -e "$created/.claude/settings.json" ]; then pass "remove deletes installer-created settings"; else fail "remove deletes installer-created settings"; fi

existing="$tmp/install-existing"
mkdir -p "$existing/.claude"
orig="$tmp/install-existing.orig.json"
printf '%s\n' '{"permissions":{"allow":["Bash(git status)"]},"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"echo unrelated"}]}]}}' > "$orig"
cp "$orig" "$existing/.claude/settings.json"
run_installer "$existing" --install
expect_exit "install beside unrelated settings succeeds" 0 "$inst_rc"
expect_contains "install beside unrelated settings is an update" "human-only-shell-guard-install|UPDATED" "$inst_out"
if node -e 'const fs=require("fs");const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));const g=d.hooks.PreToolUse;if(d.permissions.allow[0]!=="Bash(git status)")process.exit(1);if(!g.some(x=>x.hooks&&x.hooks.some(h=>h.command==="echo unrelated")))process.exit(1);if(!g.some(x=>x.hooks&&x.hooks.some(h=>h.command.includes("check-human-only-shell-guard.mjs"))))process.exit(1)' "$existing/.claude/settings.json"; then pass "install preserves unrelated settings"; else fail "install preserves unrelated settings"; fi

run_installer "$existing" --remove
expect_exit "remove beside unrelated settings succeeds" 0 "$inst_rc"
if node -e 'const fs=require("fs");const a=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));const b=JSON.parse(fs.readFileSync(process.argv[2],"utf8"));if(JSON.stringify(a)!==JSON.stringify(b))process.exit(1)' "$orig" "$existing/.claude/settings.json"; then pass "remove restores unrelated settings semantically"; else fail "remove restores unrelated settings semantically"; fi
if [ -e "$existing/.claude/settings.json" ]; then pass "remove keeps a pre-existing settings file"; else fail "remove keeps a pre-existing settings file"; fi

custom="$tmp/install-custom"
mkdir -p "$custom"
run_installer "$custom" --install --settings config/guard.json
expect_exit "custom settings path succeeds" 0 "$inst_rc"
if [ -f "$custom/config/guard.json" ]; then pass "custom settings path is written"; else fail "custom settings path is written"; fi
run_installer "$custom" --check --settings config/guard.json
expect_exit "custom settings path checks current" 0 "$inst_rc"
run_installer "$custom" --remove --settings config/guard.json
expect_exit "custom settings path removes" 0 "$inst_rc"

# --- invalid or hand-edited state refuses safely -------------------------

invalid="$tmp/install-invalid"
mkdir -p "$invalid/.claude"
printf '%s\n' '{bad' > "$invalid/.claude/settings.json"
hash_before="$(sha256sum "$invalid/.claude/settings.json" | cut -d" " -f1)"
run_installer "$invalid" --install
expect_exit "invalid settings refuse install" 2 "$inst_rc"
expect_contains "invalid settings are named" "not valid JSON" "$inst_out"
hash_after="$(sha256sum "$invalid/.claude/settings.json" | cut -d" " -f1)"
expect_equal "invalid settings are left untouched" "$hash_before" "$hash_after"

empty_settings="$tmp/install-empty"
mkdir -p "$empty_settings/.claude"
: > "$empty_settings/.claude/settings.json"
run_installer "$empty_settings" --install
expect_exit "empty settings refuse install" 2 "$inst_rc"

shape="$tmp/install-shape"
mkdir -p "$shape/.claude"
printf '%s\n' '{"hooks":{"PreToolUse":{}}}' > "$shape/.claude/settings.json"
run_installer "$shape" --install
expect_exit "wrong hooks shape refuses install" 2 "$inst_rc"

edited="$tmp/install-edited"
mkdir -p "$edited"
run_installer "$edited" --install >/dev/null
node -e 'const fs=require("fs");const p=process.argv[1];fs.writeFileSync(p,fs.readFileSync(p,"utf8").replace("|| exit 2","|| true"))' "$edited/.claude/settings.json"
hash_before="$(sha256sum "$edited/.claude/settings.json" | cut -d" " -f1)"
run_installer "$edited" --check
expect_exit "edited hook reports drift" 1 "$inst_rc"
expect_contains "edited hook drift is named" "DRIFT|modified" "$inst_out"
run_installer "$edited" --remove
expect_exit "edited hook refuses removal" 2 "$inst_rc"
hash_after="$(sha256sum "$edited/.claude/settings.json" | cut -d" " -f1)"
expect_equal "edited hook is left untouched" "$hash_before" "$hash_after"

dup="$tmp/install-duplicate"
mkdir -p "$dup"
run_installer "$dup" --install >/dev/null
node -e 'const fs=require("fs");const p=process.argv[1];const d=JSON.parse(fs.readFileSync(p,"utf8"));d.hooks.PreToolUse.push(JSON.parse(JSON.stringify(d.hooks.PreToolUse[0])));fs.writeFileSync(p,JSON.stringify(d,null,2)+"\n")' "$dup/.claude/settings.json"
run_installer "$dup" --check
expect_exit "duplicate hook reports drift" 1 "$inst_rc"
expect_contains "duplicate hook drift is named" "DRIFT|duplicate" "$inst_out"
run_installer "$dup" --remove
expect_exit "duplicate hook refuses removal" 2 "$inst_rc"

case_root="$tmp/install-paths"
mkdir -p "$case_root"
run_installer "$case_root" --install --settings ../outside.json
expect_exit "escaping settings path refuses" 2 "$inst_rc"
run_installer "$case_root" --install --settings /tmp/outside.json
expect_exit "absolute settings path refuses" 2 "$inst_rc"
mkdir -p "$case_root/.claude"
printf '%s\n' '{}' > "$case_root/real.json"
ln -s ../real.json "$case_root/.claude/settings.json"
run_installer "$case_root" --install
expect_exit "symlink settings path refuses" 2 "$inst_rc"

run_installer "$tmp/missing-root" --check
expect_exit "missing root refuses installer" 2 "$inst_rc"
expect_contains "missing root is named by installer" "--root directory does not exist" "$inst_out"

run_installer "$created"
expect_exit "installer requires an action" 2 "$inst_rc"
run_installer "$created" --bogus
expect_exit "installer rejects unknown flags" 2 "$inst_rc"
run_installer "$created" --install --check
expect_exit "installer rejects two actions" 2 "$inst_rc"

inst_rc=0
inst_out="$(bash "$installer_sh" --help 2>&1)" || inst_rc=$?
expect_exit "installer help exits zero" 0 "$inst_rc"
expect_contains "installer help documents actions" "--install|--check|--remove" "$inst_out"

guard_rc=0
guard_out="$(bash "$checker_sh" --help 2>&1)" || guard_rc=$?
expect_exit "checker help exits zero" 0 "$guard_rc"
expect_contains "checker help documents stdin" "hook-payload.json" "$guard_out"

raw_rc=0
raw_out="$(env -i PATH=/nonexistent /bin/bash "$checker_sh" </dev/null 2>&1)" || raw_rc=$?
expect_exit "checker fails closed without node" 2 "$raw_rc"
expect_contains "checker names the node requirement" "node is required" "$raw_out"

inst_rc=0
inst_out="$(env -i PATH=/nonexistent /bin/bash "$installer_sh" --help 2>&1)" || inst_rc=$?
expect_exit "installer fails closed without node" 2 "$inst_rc"
expect_contains "installer names the node requirement" "node is required" "$inst_out"

# --- a human terminal is not wrapped by the guard ------------------------

human="$tmp/human-repo"
mkdir -p "$human"
git -C "$human" init -q
git -C "$human" config user.email "fixture@example.invalid"
git -C "$human" config user.name "Fixture"
git -C "$human" config commit.gpgsign false
git -C "$human" commit -q --allow-empty -m "fixture commit"
human_rc=0
git -C "$human" tag human-ok >/dev/null 2>&1 || human_rc=$?
expect_exit "human terminal can create a tag directly" 0 "$human_rc"
if [ -n "$(git -C "$human" tag --list human-ok)" ]; then pass "human tag exists"; else fail "human tag exists"; fi

run_guard "git -C $human tag agent-blocked"
expect_exit "guard blocks the same tag for an agent command" 2 "$guard_rc"
expect_contains "guard names the human-only rule" "Human-only rule:" "$guard_out"

# --- default installation and courier remain untouched -------------------

for file in init.sh init.ps1 package/package.json package/bin/promptkit-os.js; do
    if [ ! -e "$repo_root/$file" ]; then
        pass "default path $file is absent"
    elif grep -q "human-only-shell-guard" "$repo_root/$file"; then
        fail "default path $file must not reference the guard"
    else
        pass "default path $file does not reference the guard"
    fi
done

if [ ! -e "$repo_root/.claude/settings.json" ]; then pass "repository has no default Claude settings"; else fail "repository has no default Claude settings"; fi

# --- summary -------------------------------------------------------------

if [ "$failed" -eq 0 ]; then
    printf 'HUMAN_ONLY_SHELL_GUARD_TESTS|PASS|%s passed\n' "$passed"
    exit 0
fi
printf 'HUMAN_ONLY_SHELL_GUARD_TESTS|FAIL|%s failed, %s passed\n' "$failed" "$passed" >&2
exit 1
