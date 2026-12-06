# PromptKit OS - human-only shell guard fixtures for PowerShell (issue #883).
#
# Twin of run-human-only-shell-guard-tests.sh. Exercises the native .ps1
# forwarders and the shared Node checker/installer. Nothing here installs
# itself into the checkout.

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
$checkerPs1 = Join-Path $repoRoot "scripts/check-human-only-shell-guard.ps1"
$installerPs1 = Join-Path $repoRoot "scripts/install-human-only-shell-guard.ps1"
$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("promptkit-guard-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmpRoot -Force | Out-Null

$script:passed = 0
$script:failed = 0

function Pass([string]$Name) {
    $script:passed++
    Write-Output ("PASS|" + $Name)
}

function Fail([string]$Name, [string]$Detail) {
    $script:failed++
    [Console]::Error.WriteLine("FAIL|$Name ($Detail)")
}

function Expect-Exit([string]$Name, [int]$Want, [int]$Got) {
    if ($Got -eq $Want) { Pass $Name } else { Fail $Name "exit $Got, want $Want" }
}

function Expect-Contains([string]$Name, [string]$Needle, [string]$Haystack) {
    if ($Haystack.Contains($Needle)) { Pass $Name } else { Fail $Name "missing: $Needle" }
}

function Expect-Equal([string]$Name, [string]$Want, [string]$Got) {
    if ($Want -eq $Got) { Pass $Name } else { Fail $Name "got $Got, want $Want" }
}

function Invoke-Guard {
    param(
        [string]$Command,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$Extra = @()
    )
    $payload = @{ hook_event_name = "PreToolUse"; tool_name = "Bash"; tool_input = @{ command = $Command } } | ConvertTo-Json -Compress -Depth 6
    $script:guardOut = ($payload | & $checkerPs1 @Extra 2>&1 | Out-String)
    $script:guardRc = $LASTEXITCODE
}

function Invoke-Raw {
    param(
        [string]$Payload,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$Extra = @()
    )
    $script:rawOut = ($Payload | & $checkerPs1 @Extra 2>&1 | Out-String)
    $script:rawRc = $LASTEXITCODE
}

function Invoke-Installer {
    param(
        [string]$Root,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$Extra = @()
    )
    $script:instOut = (& $installerPs1 --root $Root @Extra 2>&1 | Out-String)
    $script:instRc = $LASTEXITCODE
}

function Invoke-PwshChild {
    param(
        [string]$ScriptPath,
        [string]$Payload,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$ScriptArgs = @()
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $filePath = $ScriptPath -replace '^Microsoft\.PowerShell\.Core\\FileSystem::', ''
    $filePath = [System.IO.Path]::GetFullPath($filePath)
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $filePath + '"'
    foreach ($arg in $ScriptArgs) { $psi.Arguments += ' ' + $arg }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.EnvironmentVariables['PATH'] = ''
    $proc = [System.Diagnostics.Process]::Start($psi)
    $proc.StandardInput.Write($Payload)
    $proc.StandardInput.Close()
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    return @{ rc = $proc.ExitCode; out = ($stdout + $stderr) }
}

function Test-Allowed([string]$Name, [string]$Command) {
    Invoke-Guard $Command
    Expect-Exit $Name 0 $script:guardRc
    Expect-Contains ($Name + " reports ALLOW") "human-only-shell-guard|ALLOW" $script:guardOut
}

function Test-Blocked([string]$Name, [string]$Command) {
    Invoke-Guard $Command
    Expect-Exit $Name 2 $script:guardRc
    Expect-Contains ($Name + " reports BLOCK") "human-only-shell-guard|BLOCK" $script:guardOut
    Expect-Contains ($Name + " names the exact command") ("Command: " + $Command) $script:guardOut
}

# --- read-only inspection is allowed ------------------------------------

@(
    @("bare git tag lists refs", "git tag"),
    @("git tag --list is read-only", "git tag --list"),
    @("git tag -l with a pattern is read-only", "git tag -l v*"),
    @("git tag -n is read-only", "git tag -n"),
    @("git tag --contains is read-only", "git tag --contains HEAD"),
    @("git tag --points-at is read-only", "git tag --points-at HEAD"),
    @("git tag -v verifies only", "git tag -v v1.2.3"),
    @("gh release view is read-only", "gh release view v1"),
    @("gh release list is read-only", "gh release list"),
    @("gh release download is read-only", "gh release download v1"),
    @("gh workflow list is read-only", "gh workflow list"),
    @("gh workflow view is read-only", "gh workflow view deploy.yml"),
    @("gh workflow help is read-only", "gh workflow --help"),
    @("gh api GET releases is read-only", "gh api repos/o/r/releases"),
    @("gh api GET workflow dispatch is read-only", "gh api repos/o/r/actions/workflows/deploy.yml/dispatches"),
    @("gh api explicit GET workflow dispatch is read-only", "gh api -X GET repos/o/r/actions/workflows/deploy.yml/dispatches"),
    @("ordinary branch push is allowed", "git push origin main"),
    @("git status is unrelated", "git status"),
    @("quoted tag text is not executed", "echo git tag v1"),
    @("git log is unrelated", "git log --oneline")
) | ForEach-Object { Test-Allowed $_[0] $_[1] }

# --- tag creation and mutation fail closed -------------------------------

@(
    @("plain git tag write", "git tag v1.2.3"),
    @("annotated tag write", "git tag -a v1.2.3 -m release"),
    @("signed tag write", "git tag -s v1.2.3 -m release"),
    @("tag delete", "git tag -d v1"),
    @("tag force", "git tag -f v1"),
    @("long annotate flag", "git tag --annotate v1"),
    @("long cleanup option", "git tag --cleanup=strip v1"),
    @("combined short annotate flags", "git tag -am release v1")
) | ForEach-Object { Test-Blocked $_[0] $_[1] }

# --- release and tag pushes fail closed ----------------------------------

@(
    @("push an explicit tag ref", "git push origin refs/tags/v1"),
    @("push a tag through HEAD", "git push origin HEAD:refs/tags/v1"),
    @("push --tags", "git push --tags origin"),
    @("push --follow-tags", "git push --follow-tags origin main"),
    @("push --mirror", "git push --mirror"),
    @("push --delete", "git push --delete origin v1"),
    @("push a version-like ref", "git push origin v1.2.3"),
    @("push a bare version tag", "git push origin v1"),
    @("push a deleted tag ref", "git push origin :refs/tags/v1"),
    @("push a deleted version ref", "git push origin :v1.0.0"),
    @("push a version ref through HEAD", "git push origin HEAD:v1.0.0"),
    @("attached git -c before tag", "git -cuser.name=x tag v1.0.0"),
    @("lowercase git -p before tag", "git -p tag v1.0.0"),
    @("gh api attached uppercase field", "gh api repos/o/r/releases -Ftag_name=v1.0.0"),
    @("gh api git tags field", "gh api repos/o/r/git/tags -f tag=v1.0.0"),
    @("push --delete blocks an ordinary branch", "git push origin --delete feat/my-branch")
) | ForEach-Object { Test-Blocked $_[0] $_[1] }

# --- non-semver local tags are resolved from the repository --------------

$tagRepo = Join-Path $tmpRoot "tag-repo"
New-Item -ItemType Directory -Path $tagRepo -Force | Out-Null
& git -C $tagRepo init -q 2>&1 | Out-Null
& git -C $tagRepo config user.email "fixture@example.invalid" 2>&1 | Out-Null
& git -C $tagRepo config user.name "Fixture" 2>&1 | Out-Null
& git -C $tagRepo config commit.gpgsign false 2>&1 | Out-Null
& git -C $tagRepo commit -q --allow-empty -m "fixture commit" 2>&1 | Out-Null
& git -C $tagRepo branch feature/ordinary 2>&1 | Out-Null
& git -C $tagRepo tag nightly 2>&1 | Out-Null
& git -C $tagRepo branch stable 2>&1 | Out-Null
& git -C $tagRepo tag stable 2>&1 | Out-Null
& git -C $tagRepo tag production 2>&1 | Out-Null

Invoke-Guard "git push origin nightly" --root $tagRepo
Expect-Exit "local tag push blocks with the repository root" 2 $script:guardRc
Expect-Contains "local tag push names the tag ref" "Rule: non-semver or ambiguous tag push (nightly)" $script:guardOut
Invoke-Guard "git push origin HEAD:nightly" --root $tagRepo
Expect-Exit "local tag as a split destination blocks" 2 $script:guardRc
Invoke-Guard "git push origin nightly:refs/heads/release" --root $tagRepo
Expect-Exit "local tag as a split source blocks" 2 $script:guardRc
Invoke-Guard "git push origin :nightly" --root $tagRepo
Expect-Exit "local tag deletion blocks" 2 $script:guardRc
Invoke-Guard "git push origin stable" --root $tagRepo
Expect-Exit "ambiguous tag and branch blocks" 2 $script:guardRc
$tagRepoForward = $tagRepo -replace '\\', '/'
Invoke-Guard ("git -C " + $tagRepoForward + " push origin production")
Expect-Exit "git -C resolves the repository for tag detection" 2 $script:guardRc
Invoke-Guard "git push origin feature/ordinary" --root $tagRepo
Expect-Exit "ordinary non-semver branch push is allowed" 0 $script:guardRc
Invoke-Guard "git push origin refs/heads/feature/ordinary" --root $tagRepo
Expect-Exit "explicit ordinary branch ref push is allowed" 0 $script:guardRc
Invoke-Guard ("git -C " + $tagRepoForward + " push origin feature/ordinary")
Expect-Exit "git -C allows an ordinary branch" 0 $script:guardRc

# --- unreadable repository metadata fails closed -------------------------

$brokenRepo = Join-Path $tmpRoot "broken-repo"
New-Item -ItemType Directory -Path (Join-Path $brokenRepo ".git") -Force | Out-Null
Invoke-Guard "git push origin feature/ordinary" --root $brokenRepo
Expect-Exit "unreadable repository metadata fails closed" 2 $script:guardRc
Expect-Contains "unreadable repository metadata is named" "could not inspect local git refs" $script:guardOut

# --- hosted release writes fail closed -----------------------------------

@(
    @("gh release create", "gh release create v1 --notes release"),
    @("gh release edit", "gh release edit v1 --notes updated"),
    @("gh release delete", "gh release delete v1"),
    @("gh release upload", "gh release upload v1 artifact.zip"),
    @("gh api POST release", "gh api -X POST repos/o/r/releases -f tag_name=v1"),
    @("gh api PATCH tag ref", "gh api -X PATCH repos/o/r/git/refs/tags/v1"),
    @("gh api compact POST", "gh api -XPOST repos/o/r/releases"),
    @("gh api graphql mutation", "gh api graphql -f query=mutation"),
    @("gh workflow run", "gh workflow run deploy.yml"),
    @("gh workflow enable", "gh workflow enable deploy.yml"),
    @("gh workflow disable", "gh workflow disable deploy.yml"),
    @("gh workflow option-ordered run", "gh --repo o/r workflow run deploy.yml"),
    @("gh workflow run through a shell", 'bash -c "gh workflow run deploy.yml"'),
    @("gh api POST workflow dispatch", "gh api -X POST repos/o/r/actions/workflows/deploy.yml/dispatches -f ref=main"),
    @("gh api field-bearing workflow dispatch", "gh api repos/o/r/actions/workflows/deploy.yml/dispatches -f ref=main"),
    @("gh api PATCH workflow dispatch", "gh api -X PATCH repos/o/r/actions/workflows/deploy.yml/dispatches")
) | ForEach-Object { Test-Blocked $_[0] $_[1] }

# --- wrappers and nested shells cannot hide a release write --------------

@(
    @("bash -c wrapper", 'bash -c "git tag v1"'),
    @("sh -lc wrapper", 'sh -lc "git tag v1"'),
    @("sudo wrapper", "sudo -u root git tag v1"),
    @("env wrapper", "env FOO=1 git tag v1"),
    @("absolute git path", "/usr/bin/git tag v1"),
    @("timeout wrapper", "timeout 5 git tag v1"),
    @("pwsh -Command wrapper", 'pwsh -Command "git tag v1"'),
    @("cmd /c wrapper", 'cmd /c "git tag v1"'),
    @("leading assignment", "VERSION=1 git tag v1"),
    @("nested gh release", 'bash -c "gh release create v1"')
) | ForEach-Object { Test-Blocked $_[0] $_[1] }


# --- payload contract ----------------------------------------------------

Invoke-Raw ""
Expect-Exit "empty stdin fails closed" 2 $script:rawRc
Expect-Contains "empty stdin explains itself" "hook payload is empty" $script:rawOut

Invoke-Raw "   "
Expect-Exit "whitespace stdin fails closed" 2 $script:rawRc

Invoke-Raw "{"
Expect-Exit "invalid JSON fails closed" 2 $script:rawRc
Expect-Contains "invalid JSON explains itself" "not valid JSON" $script:rawOut

Invoke-Raw "[]"
Expect-Exit "JSON array fails closed" 2 $script:rawRc
Expect-Contains "JSON array must be an object" "must be a JSON object" $script:rawOut

Invoke-Raw "null"
Expect-Exit "JSON null fails closed" 2 $script:rawRc

Invoke-Raw "{}"
Expect-Exit "object without a command fails closed" 2 $script:rawRc

Invoke-Raw '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{}}'
Expect-Exit "Bash without tool_input.command fails closed" 2 $script:rawRc
Expect-Contains "missing command explains itself" "Bash PreToolUse payload has no tool_input.command" $script:rawOut

Invoke-Raw '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":[]}'
Expect-Exit "tool_input array fails closed" 2 $script:rawRc
Expect-Contains "tool_input must be an object" "tool_input must be a JSON object" $script:rawOut

Invoke-Raw '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":42}}'
Expect-Exit "non-string command fails closed" 2 $script:rawRc
Expect-Contains "command must be a string" "tool_input.command must be a string" $script:rawOut

Invoke-Raw '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"   "}}'
Expect-Exit "blank command fails closed" 2 $script:rawRc
Expect-Contains "blank command explains itself" "shell command is empty" $script:rawOut

Invoke-Raw '{"hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"git tag v1"}}'
Expect-Exit "PostToolUse is skipped" 0 $script:rawRc
Expect-Contains "skip names the event" "event=PostToolUse" $script:rawOut

Invoke-Raw '{"hook_event_name":"PreToolUse","tool_name":"Bash","command":"git status"}'
Expect-Exit "top-level command is accepted" 0 $script:rawRc

$big = ('{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"' + ('x' * 1048576) + '"}}')
Invoke-Raw $big
Expect-Exit "oversized payload fails closed" 2 $script:rawRc
Expect-Contains "oversized payload names the limit" "1 MiB limit" $script:rawOut

# --- block message names the rule, command and human action --------------

Invoke-Guard "git tag v9.9.9"
Expect-Exit "tag write is blocked" 2 $script:guardRc
Expect-Contains "block message is labelled" "PROMPTKIT HUMAN-ONLY ACTION BLOCKED" $script:guardOut
Expect-Contains "block message names the rule" "Human-only rule: protocols/code-quality-gate.md" $script:guardOut
Expect-Contains "block message names the ship workflow" "workflows/ship.md" $script:guardOut
Expect-Contains "block message shows the exact command" "Command: git tag v9.9.9" $script:guardOut
Expect-Contains "block message requires a human action" "Required human action:" $script:guardOut
Expect-Contains "block message names the Release Coordinator" "Release Coordinator" $script:guardOut

Invoke-Guard "gh release create v1"
Expect-Contains "hosted release block names release ownership" "hosted release" $script:guardOut

Invoke-Guard "bash scripts/deploy.sh" --root $tmpRoot
Expect-Exit "unconfigured deploy is allowed" 0 $script:guardRc

# --- configured deploy, rollback and migration commands ------------------

$cfgRoot = Join-Path $tmpRoot "config"
New-Item -ItemType Directory -Path (Join-Path $cfgRoot ".promptkit") -Force | Out-Null
$cfg = Join-Path $cfgRoot ".promptkit/human-only-commands.json"
[IO.File]::WriteAllText($cfg, '{"deploy":["npm run deploy"],"rollback":["npm run rollback"],"productionMigration":["npm run migrate:prod"]}')

Invoke-Guard "npm run deploy" --root $cfgRoot
Expect-Exit "configured deploy is blocked" 2 $script:guardRc
Expect-Contains "configured deploy rule is named" "configured deploy, rollback or production-migration command" $script:guardOut
Expect-Contains "configured deploy requires a human operator" "authorized human operator" $script:guardOut

Invoke-Guard "sudo npm run rollback" --root $cfgRoot
Expect-Exit "configured rollback is blocked through sudo" 2 $script:guardRc

Invoke-Guard 'bash -c "npm run migrate:prod"' --root $cfgRoot
Expect-Exit "configured migration is blocked through a shell" 2 $script:guardRc

Invoke-Guard "npm run deploy-status" --root $cfgRoot
Expect-Exit "configured prefix needs a token boundary" 0 $script:guardRc

Invoke-Guard "echo npm run deploy" --root $cfgRoot
Expect-Exit "quoted configured text is allowed" 0 $script:guardRc

$explicitCfg = Join-Path $tmpRoot "explicit-policy.json"
[IO.File]::WriteAllText($explicitCfg, '{"deploy":["ops/ship.sh"]}')
Invoke-Guard "ops/ship.sh now" --root $cfgRoot --config $explicitCfg
Expect-Exit "explicit --config policy is honored" 2 $script:guardRc

Invoke-Guard "ops/ship.sh now" --root $cfgRoot --config (Join-Path $tmpRoot "missing.json")
Expect-Exit "missing explicit policy fails closed" 2 $script:guardRc
Expect-Contains "missing explicit policy explains itself" "configured command policy not found" $script:guardOut

[IO.File]::WriteAllText($cfg, '{"deploy":')
Invoke-Guard "git status" --root $cfgRoot
Expect-Exit "invalid configured policy fails closed" 2 $script:guardRc
Expect-Contains "invalid policy explains itself" "not valid JSON" $script:guardOut

[IO.File]::WriteAllText($cfg, '{"deploy":"npm run deploy"}')
Invoke-Guard "git status" --root $cfgRoot
Expect-Exit "non-array policy value fails closed" 2 $script:guardRc
Expect-Contains "non-array policy value explains itself" "value must be an array" $script:guardOut

[IO.File]::WriteAllText($cfg, '{"deploy":[""]}')
Invoke-Guard "git status" --root $cfgRoot
Expect-Exit "empty policy entry fails closed" 2 $script:guardRc
Expect-Contains "empty policy entry explains itself" "non-empty strings" $script:guardOut

[IO.File]::WriteAllText($cfg, '{"ship":["npm run deploy"]}')
Invoke-Guard "git status" --root $cfgRoot
Expect-Exit "unknown policy key fails closed" 2 $script:guardRc
Expect-Contains "unknown policy key explains itself" "unknown configured command policy key" $script:guardOut

[IO.File]::WriteAllText($cfg, '[]')
Invoke-Guard "git status" --root $cfgRoot
Expect-Exit "array policy fails closed" 2 $script:guardRc
Expect-Contains "array policy explains itself" "must be a JSON object" $script:guardOut


# --- installer lifecycle -------------------------------------------------

$fresh = Join-Path $tmpRoot "fresh"
New-Item -ItemType Directory -Path $fresh -Force | Out-Null
Invoke-Installer $fresh --check
Expect-Exit "check reports ABSENT before install" 1 $script:instRc
Expect-Contains "check names ABSENT" "human-only-shell-guard-install|ABSENT" $script:instOut

Invoke-Installer $fresh --install
Expect-Exit "install succeeds" 0 $script:instRc
Expect-Contains "install names INSTALLED" "human-only-shell-guard-install|INSTALLED" $script:instOut
$freshSettings = Join-Path $fresh ".claude/settings.json"
Expect-Equal "install creates project settings" $true (Test-Path -LiteralPath $freshSettings)

Invoke-Installer $fresh --check
Expect-Exit "check reports CURRENT after install" 0 $script:instRc
Expect-Contains "check names CURRENT" "human-only-shell-guard-install|CURRENT" $script:instOut

Invoke-Installer $fresh --install
Expect-Exit "second install is idempotent" 0 $script:instRc
Expect-Contains "second install is UNCHANGED" "human-only-shell-guard-install|UNCHANGED" $script:instOut

$installed = Get-Content -LiteralPath $freshSettings -Raw | ConvertFrom-Json
$group = @($installed.hooks.PreToolUse)[0]
Expect-Equal "hook matcher is Bash" "Bash" $group.matcher
Expect-Equal "hook type is command" "command" (@($group.hooks)[0].type)
Expect-Contains "hook invokes the guard module" "check-human-only-shell-guard.mjs" (@($group.hooks)[0].command)
Expect-Contains "hook passes the project root" '--root "$pk_root"' (@($group.hooks)[0].command)
Expect-Contains "hook fails closed with exit 2" "|| exit 2" (@($group.hooks)[0].command)
$hookCommand = [string](@($group.hooks)[0].command)
Expect-Contains "hook command checks for node" "command -v node" $hookCommand
Expect-Contains "hook command names the missing runtime" "Node.js is unavailable" $hookCommand
Expect-Contains "hook command names --remove" "--remove" $hookCommand

$bashPath = (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if ($bashPath) {
    $savedPath = $env:PATH
    $savedProject = $env:CLAUDE_PROJECT_DIR
    $nodeHookOut = ""
    $nodeHookRc = 0
    try {
        $env:PATH = ""
        $env:CLAUDE_PROJECT_DIR = $fresh
        $nodeHookOut = (& $bashPath -c $hookCommand 2>&1 | Out-String)
        $nodeHookRc = $LASTEXITCODE
    } finally {
        $env:PATH = $savedPath
        $env:CLAUDE_PROJECT_DIR = $savedProject
    }
    Expect-Exit "hook fails closed when node is absent" 2 $nodeHookRc
    Expect-Contains "hook explains the missing node runtime" "Node.js is unavailable" $nodeHookOut
    Expect-Contains "hook names the removal route" "--remove" $nodeHookOut
} else {
    Write-Output "SKIP|hook no-node execution (bash is unavailable)"
}

Invoke-Installer $fresh --remove
Expect-Exit "remove succeeds" 0 $script:instRc
Expect-Contains "remove names REMOVED" "human-only-shell-guard-install|REMOVED" $script:instOut
Expect-Equal "installer-created settings are deleted" $false (Test-Path -LiteralPath $freshSettings)
Invoke-Installer $fresh --check
Expect-Exit "check is ABSENT after remove" 1 $script:instRc

# --- installer preserves unrelated project settings ----------------------

$preserved = Join-Path $tmpRoot "preserved"
New-Item -ItemType Directory -Path (Join-Path $preserved ".claude") -Force | Out-Null
$preservedSettings = Join-Path $preserved ".claude/settings.json"
$preset = @{
    permissions = @{ allow = @("Bash(git status)") }
    hooks = @{ PreToolUse = @(@{ matcher = "Edit"; hooks = @(@{ type = "command"; command = "echo unrelated" }) }) }
    model = "fixture"
} | ConvertTo-Json -Depth 8
[IO.File]::WriteAllText($preservedSettings, $preset)

Invoke-Installer $preserved --install
Expect-Exit "install into existing settings succeeds" 0 $script:instRc
Expect-Contains "existing settings are UPDATED" "human-only-shell-guard-install|UPDATED" $script:instOut
Invoke-Installer $preserved --check
Expect-Exit "existing settings are CURRENT" 0 $script:instRc

$preservedData = Get-Content -LiteralPath $preservedSettings -Raw | ConvertFrom-Json
Expect-Equal "permissions are preserved" "Bash(git status)" (@($preservedData.permissions.allow)[0])
Expect-Equal "unrelated hook is preserved" "Edit" (@($preservedData.hooks.PreToolUse)[0].matcher)
Expect-Equal "unrelated model field is preserved" "fixture" $preservedData.model
Expect-Equal "both hook groups survive install" 2 (@($preservedData.hooks.PreToolUse).Count)

Invoke-Installer $preserved --remove
Expect-Exit "remove from shared settings succeeds" 0 $script:instRc
$afterRemove = Get-Content -LiteralPath $preservedSettings -Raw
Expect-Equal "pre-existing settings file remains" $true (Test-Path -LiteralPath $preservedSettings)
Expect-Equal "unrelated hook remains after remove" 1 (@((ConvertFrom-Json $afterRemove).hooks.PreToolUse).Count)
Expect-Equal "guard hook is gone after remove" $false ($afterRemove.Contains("check-human-only-shell-guard"))
Invoke-Installer $preserved --check
Expect-Exit "check is ABSENT when only unrelated hooks remain" 1 $script:instRc

# --- installer refuses invalid or edited state ---------------------------

$duplicate = Join-Path $tmpRoot "duplicate"
New-Item -ItemType Directory -Path (Join-Path $duplicate ".claude") -Force | Out-Null
$duplicateSettings = Join-Path $duplicate ".claude/settings.json"
$duplicateData = @{
    hooks = @{ PreToolUse = @(
        @{ matcher = "Bash"; hooks = @(@{ type = "command"; command = "node .promptkit/scripts/check-human-only-shell-guard.mjs" }) },
        @{ matcher = "Bash"; hooks = @(@{ type = "command"; command = "node .promptkit/scripts/check-human-only-shell-guard.mjs" }) }
    ) }
} | ConvertTo-Json -Depth 8
[IO.File]::WriteAllText($duplicateSettings, $duplicateData)
Invoke-Installer $duplicate --check
Expect-Exit "duplicate managed entries are DRIFT" 1 $script:instRc
Expect-Contains "duplicate drift is named" "duplicate" $script:instOut
Invoke-Installer $duplicate --install
Expect-Exit "install refuses duplicate managed entries" 2 $script:instRc
Expect-Contains "duplicate refusal explains itself" "more than one managed human-only shell guard entry" $script:instOut
Invoke-Installer $duplicate --remove
Expect-Exit "remove refuses duplicate managed entries" 2 $script:instRc
Expect-Contains "duplicate removal explains itself" "refusing to remove" $script:instOut

$edited = Join-Path $tmpRoot "edited"
New-Item -ItemType Directory -Path $edited -Force | Out-Null
Invoke-Installer $edited --install
$editedSettings = Join-Path $edited ".claude/settings.json"
$editedData = Get-Content -LiteralPath $editedSettings -Raw | ConvertFrom-Json
@($editedData.hooks.PreToolUse)[0].hooks[0].command = (@($editedData.hooks.PreToolUse)[0].hooks[0].command + " # local edit")
[IO.File]::WriteAllText($editedSettings, ($editedData | ConvertTo-Json -Depth 8))
Invoke-Installer $edited --check
Expect-Exit "edited managed hook is DRIFT" 1 $script:instRc
Expect-Contains "edited drift is named" "modified" $script:instOut
Invoke-Installer $edited --install
Expect-Exit "install refuses an edited managed hook" 2 $script:instRc
Expect-Contains "edited install refusal explains itself" "local edits" $script:instOut
Invoke-Installer $edited --remove
Expect-Exit "remove refuses an edited managed hook" 2 $script:instRc
Expect-Contains "edited removal refusal explains itself" "refusing to remove work" $script:instOut

$invalid = Join-Path $tmpRoot "invalid"
New-Item -ItemType Directory -Path (Join-Path $invalid ".claude") -Force | Out-Null
$invalidSettings = Join-Path $invalid ".claude/settings.json"
[IO.File]::WriteAllText($invalidSettings, "{")
Invoke-Installer $invalid --check
Expect-Exit "invalid settings JSON fails closed" 2 $script:instRc
Expect-Contains "invalid settings JSON explains itself" "not valid JSON" $script:instOut
Expect-Equal "invalid settings JSON is untouched" "{" ([IO.File]::ReadAllText($invalidSettings))

[IO.File]::WriteAllText($invalidSettings, "")
Invoke-Installer $invalid --install
Expect-Exit "empty settings fails closed" 2 $script:instRc
Expect-Contains "empty settings explains itself" "settings file is empty" $script:instOut

[IO.File]::WriteAllText($invalidSettings, "[]")
Invoke-Installer $invalid --check
Expect-Exit "array settings fails closed" 2 $script:instRc
Expect-Contains "array settings explains itself" "settings must be a JSON object" $script:instOut

[IO.File]::WriteAllText($invalidSettings, '{"hooks":[]}')
Invoke-Installer $invalid --check
Expect-Exit "array hooks fails closed" 2 $script:instRc
Expect-Contains "array hooks explains itself" "hooks must be a JSON object" $script:instOut

[IO.File]::WriteAllText($invalidSettings, '{"hooks":{"PreToolUse":{}}}')
Invoke-Installer $invalid --check
Expect-Exit "object PreToolUse fails closed" 2 $script:instRc
Expect-Contains "object PreToolUse explains itself" "PreToolUse must be an array" $script:instOut

[IO.File]::WriteAllText($invalidSettings, '{"hooks":{"PreToolUse":[42]}}')
Invoke-Installer $invalid --check
Expect-Exit "scalar hook group fails closed" 2 $script:instRc
Expect-Contains "scalar hook group explains itself" "entries must be objects" $script:instOut

[IO.File]::WriteAllText($invalidSettings, '{"hooks":{"PreToolUse":[{"hooks":"x"}]}}')
Invoke-Installer $invalid --check
Expect-Exit "non-array hook list fails closed" 2 $script:instRc
Expect-Contains "non-array hook list explains itself" "group hooks must be an array" $script:instOut

[IO.File]::WriteAllText($invalidSettings, '{"hooks":{"PreToolUse":[{"hooks":[{"command":42}]}]}}')
Invoke-Installer $invalid --check
Expect-Exit "non-string hook command fails closed" 2 $script:instRc
Expect-Contains "non-string hook command explains itself" "hook command must be a string" $script:instOut

# --- installer argument and path boundaries ------------------------------

$escape = Join-Path $tmpRoot "escape"
New-Item -ItemType Directory -Path $escape -Force | Out-Null
Invoke-Installer $escape --install --settings "../outside.json"
Expect-Exit "settings path traversal fails closed" 2 $script:instRc
Expect-Contains "traversal refusal explains itself" "escapes --root" $script:instOut
Expect-Equal "traversal writes nothing outside the root" $false (Test-Path -LiteralPath (Join-Path $tmpRoot "outside.json"))

$absoluteSettings = [IO.Path]::GetFullPath((Join-Path $tmpRoot "outside.json"))
Invoke-Installer $escape --install --settings $absoluteSettings
Expect-Exit "absolute settings path fails closed" 2 $script:instRc
Expect-Contains "absolute refusal explains itself" "must be relative" $script:instOut

$link = Join-Path $escape "link"
try {
    New-Item -ItemType SymbolicLink -Path $link -Target $tmpRoot -ErrorAction Stop | Out-Null
    Invoke-Installer $escape --install --settings "link/evil.json"
    Expect-Exit "settings path through a symlink fails closed" 2 $script:instRc
    Expect-Contains "symlink refusal explains itself" "contains a symlink" $script:instOut
} catch {
    Write-Output "SKIP|symlink path test (cannot create a symlink here)"
}

Invoke-Installer (Join-Path $tmpRoot "absent-root") --check
Expect-Exit "missing root fails closed" 2 $script:instRc
Expect-Contains "missing root explains itself" "--root directory does not exist" $script:instOut

Invoke-Installer $fresh
Expect-Exit "missing action fails closed" 2 $script:instRc
Expect-Contains "missing action explains itself" "choose one of --install, --check or --remove" $script:instOut

Invoke-Installer $fresh --install --remove
Expect-Exit "two actions fail closed" 2 $script:instRc
Expect-Contains "two actions explain themselves" "choose exactly one" $script:instOut

Invoke-Installer $fresh --bogus
Expect-Exit "unknown installer argument fails closed" 2 $script:instRc
Expect-Contains "unknown installer argument explains itself" "unknown argument" $script:instOut

$helpOut = (& $installerPs1 --help 2>&1 | Out-String)
$helpRc = $LASTEXITCODE
Expect-Exit "installer help exits zero" 0 $helpRc
Expect-Contains "installer help prints usage" "usage: install-human-only-shell-guard.mjs" $helpOut


# --- no-node forwarders fail closed --------------------------------------

$checkerNoNode = Invoke-PwshChild $checkerPs1 '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"git status"}}'
Expect-Exit "checker forwarder fails closed without node" 2 $checkerNoNode.rc
Expect-Contains "checker forwarder names node" "node is required for the opt-in shell guard" $checkerNoNode.out

$installerNoNode = Invoke-PwshChild $installerPs1 '' --check
Expect-Exit "installer forwarder fails closed without node" 2 $installerNoNode.rc
Expect-Contains "installer forwarder names node" "node is required for the opt-in shell guard installer" $installerNoNode.out

# --- a direct human terminal is not blocked ------------------------------

$human = Join-Path $tmpRoot "human-repo"
New-Item -ItemType Directory -Path $human -Force | Out-Null
& git -C $human init -q 2>&1 | Out-Null
& git -C $human config user.email "fixture@example.invalid" 2>&1 | Out-Null
& git -C $human config user.name "Fixture Human" 2>&1 | Out-Null
Set-Content -LiteralPath (Join-Path $human "README.md") -Value "fixture"
& git -C $human add README.md 2>&1 | Out-Null
& git -C $human commit -q -m "fixture" 2>&1 | Out-Null
& git -C $human tag v1.0.0 2>&1 | Out-Null
$humanTagRc = $LASTEXITCODE
Expect-Exit "direct human-boundary tag succeeds" 0 $humanTagRc
$humanTags = (& git -C $human tag --list 2>&1 | Out-String)
Expect-Contains "direct human-boundary tag exists" "v1.0.0" $humanTags

# --- I3: init and courier never install the guard ------------------------

foreach ($rel in @("init.sh", "init.ps1", "package/package.json", "package/bin/promptkit-os.js")) {
    $candidate = Join-Path $repoRoot $rel
    if (Test-Path -LiteralPath $candidate) {
        $candidateText = Get-Content -LiteralPath $candidate -Raw
        Expect-Equal ("I3: " + $rel + " does not install the guard") $false ($candidateText.Contains("human-only-shell-guard"))
    } else {
        Write-Output ("SKIP|I3 candidate missing: " + $rel)
    }
}
Expect-Equal "I3: checkout has no auto-installed Claude settings" $false (Test-Path -LiteralPath (Join-Path $repoRoot ".claude/settings.json"))

# --- summary -------------------------------------------------------------

Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
$status = if ($script:failed -eq 0) { "PASS" } else { "FAIL" }
Write-Output ("HUMAN_ONLY_SHELL_GUARD_TESTS_PS|" + $status + "|" + $script:passed + " passed, " + $script:failed + " failed")
if ($script:failed -ne 0) { exit 1 }
exit 0

