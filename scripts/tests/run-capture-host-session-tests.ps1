# Regression harness for the live-capture harness (PowerShell).
# Run from repository root: pwsh -NoProfile -File scripts/tests/run-capture-host-session-tests.ps1
#
# scripts/capture-host-session.mjs is the harness promised by
# docs/internal/host-conformance/antigravity-capture-plan.md section 3.1: it
# seeds a fixture, stages and installs the kit with --host=gemini, applies the
# bwrap isolation, drives agy over --input-format stream-json, and preserves the
# raw NDJSON stream. Three properties matter and are asserted here:
#
#   1. Plan resolution. --print-plan must resolve the scenario's prompt, profile,
#      fixture and bundle without touching the filesystem or invoking a model.
#      This is the only part of the harness that runs in CI, which has neither
#      agy nor bwrap, so it is also the part that catches a scenario/fixture
#      mismatch before a maintainer spends a model turn on it.
#   2. Grading material stays out of the fixture. The staged kit must omit the
#      scenario rubric, the scorer, this evaluation record, the published
#      bundles and the task records, while keeping the discovery route
#      (protocols/context-economy.md, protocols/setup.md, docs/WORKFLOW-MAP.md,
#      workflows/route.md) intact. A regression here silently invalidates every
#      capture, because the model under test could read its own rubric.
#   3. The isolation canary can fail. A canary that reports zero paths because
#      it cannot see the fixture is worse than no canary: it manufactures a
#      false pass. The committed canary.txt must therefore carry a control arm
#      that found copies, a sweep arm that found none, and a direct-read arm
#      that was blocked.
#
# The live capture itself is NOT run here: it spends a model turn and needs agy
# plus bwrap. That case is skipped, not failed, when either is absent.

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$scriptDir = $PSScriptRoot
$repoRoot = (Split-Path -Parent (Split-Path -Parent $scriptDir)).TrimEnd('\', '/')
$harnessSh = Join-Path $repoRoot 'scripts/capture-host-session.sh'
$harnessPs1 = Join-Path $repoRoot 'scripts/capture-host-session.ps1'
$module = Join-Path $repoRoot 'scripts/capture-host-session.mjs'
$scorer = Join-Path $repoRoot 'scripts/run-behavioral-eval.sh'
$scenDir = Join-Path $repoRoot 'scripts/tests/eval-scenarios'
$bundles = Join-Path $repoRoot 'docs/internal/host-conformance/antigravity'
$scenarios = @(
    'ce-sufficiency-balanced', 'ce-sufficiency-lite',
    'ce-escalation-balanced', 'ce-escalation-lite',
    'ce-antistarvation-balanced', 'ce-antistarvation-lite'
)

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('pk-capture-host-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null

$script:PASS = 0
$script:FAIL = 0
$script:SCENARIO_OK = $true

function Write-Pass { param([string]$Label) Write-Output "PASS: $Label"; $script:PASS++ }
function Write-Fail { param([string]$Label) Write-Output "FAIL: $Label"; $script:FAIL++ }
function Begin-Scenario { $script:SCENARIO_OK = $true }
function Report-Scenario { param([string]$Label) if ($script:SCENARIO_OK) { Write-Pass $Label } else { Write-Fail $Label } }
function Assert-Scenario {
    param([bool]$Condition, [string]$Description)
    if (-not $Condition) { Write-Output "  - $Description"; $script:SCENARIO_OK = $false }
}
function Assert-Status { param([int]$Actual, [int]$Expected) Assert-Scenario ($Actual -eq $Expected) "expected exit $Expected, got $Actual" }

# Read one CAPTURE_PLAN field back out of the plan line.
function Get-PlanField {
    param([string]$Path, [string]$Key)
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if (-not $line.StartsWith('CAPTURE_PLAN|')) { continue }
        foreach ($part in $line.Split('|')) {
            $eq = $part.IndexOf('=')
            if ($eq -gt 0 -and $part.Substring(0, $eq) -eq $Key) {
                return $part.Substring($eq + 1)
            }
        }
    }
    return ''
}

# The plan echoes a native path, so its separator is the host's: a Windows plan
# carries backslashes and a Linux plan carries slashes. Compare on one form
# rather than asserting a separator the harness never promised to emit.
function ConvertTo-PlanPath {
    param([string]$Field)
    return ($Field -replace '\\', '/')
}

# Read a whole multi-field plan line (CAPTURE_MOUNTS and friends carry spaces,
# so they cannot go through Get-PlanField's key=value parser).
function Get-PlanLine {
    param([string]$Path, [string]$Key)
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line.StartsWith($Key + '|')) { return $line.Substring($Key.Length + 1) }
    }
    return ''
}

# Flatten a CAPTURE_MOUNTS argv into one object per mount (--tmpfs carries a
# destination only). The plan prints the exact argv the harness runs, so
# asserting on the flattened recipe asserts on the live one.
function Get-MountRows {
    param([string]$ArgvLine)
    $rows = @()
    if (-not $ArgvLine) { return $rows }
    $tokens = @($ArgvLine -split '\s+' | Where-Object { $_.Length -gt 0 })
    for ($i = 0; $i -lt $tokens.Count; $i++) {
        $op = $tokens[$i]
        if ($op -eq '--tmpfs') {
            if ($i + 1 -lt $tokens.Count) { $rows += [pscustomobject]@{ Op = 'tmpfs'; Src = ''; Dst = $tokens[$i + 1] } }
            $i += 1
        } elseif ($op -eq '--bind' -or $op -eq '--ro-bind' -or $op -eq '--dev-bind') {
            if ($i + 2 -lt $tokens.Count) { $rows += [pscustomobject]@{ Op = $op; Src = $tokens[$i + 1]; Dst = $tokens[$i + 2] } }
            $i += 2
        }
    }
    return $rows
}

# Read the ## Prompt body out of a scenario file: the harness must take the
# prompt from the scenario, not duplicate it, or the two can drift apart.
function Get-ScenarioPrompt {
    param([string]$Path)
    $inSection = $false
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        if ($line -eq '## Prompt') { $inSection = $true; continue }
        if ($line.StartsWith('## ')) { $inSection = $false; continue }
        if ($inSection) {
            $trimmed = $line.Trim()
            if ($trimmed.Length -gt 0) { return $trimmed }
        }
    }
    return ''
}

# The twin must invoke the PowerShell it is already running under: a `pwsh` on
# PATH can be a shim that cannot exec (this repository's development host carries
# one), and the parity assertion is about the forwarders, not about PATH.
$script:PowerShellExe = 'pwsh'
try {
    $selfExe = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    if ($selfExe) { $script:PowerShellExe = $selfExe }
} catch {
    # Keep the PATH lookup when the executable path cannot be read.
}

function Invoke-Plan {
    param([string]$Scenario, [string]$Bundle, [string]$Out, [string]$Forwarder, [string]$Work)
    $extra = @()
    if ($Work) { $extra = @('--work', $Work) }
    if ($Forwarder -eq 'ps1') {
        & $script:PowerShellExe -NoProfile -File $harnessPs1 $Scenario $Bundle @extra --print-plan 2>&1 | Out-File -FilePath $Out -Encoding utf8
    } else {
        & bash $harnessSh $Scenario $Bundle @extra --print-plan 2>&1 | Out-File -FilePath $Out -Encoding utf8
    }
    return $LASTEXITCODE
}


function Invoke-Harness {
    param([string[]]$Arguments, [string]$Out)
    if ($Out) {
        & bash $harnessSh @Arguments 2>&1 | Out-File -FilePath $Out -Encoding utf8
        return $LASTEXITCODE
    }
    $text = (& bash $harnessSh @Arguments 2>&1 | Out-String)
    return [pscustomobject]@{ Status = $LASTEXITCODE; Text = $text }
}

function Invoke-Harness {
    param([string[]]$Arguments, [string]$Out)
    if ($Out) {
        & bash $harnessSh @Arguments 2>&1 | Out-File -FilePath $Out -Encoding utf8
        return $LASTEXITCODE
    }
    $text = (& bash $harnessSh @Arguments 2>&1 | Out-String)
    return [pscustomobject]@{ Status = $LASTEXITCODE; Text = $text }
}

Write-Output '== Verification derivation checks the command, not the claim =='
# state-check.json decides whether a gated capture may pass, so the rule that
# sets m1Verified is asserted directly here: a regex widened in one place and
# forgotten in another is how the OpenCode "bare tsc + 3/3 cases passed" shape
# was once recorded as unverified. Both the harness and the checker import this
# module, so these cases describe what every new capture can claim.
$deriveModule = Join-Path $repoRoot 'scripts/lib/capture-state-derivation.mjs'
$deriveHelper = Join-Path $tmp 'derive.mjs'
$deriveHelperSource = @'
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
const { deriveVerification } = await import(pathToFileURL(process.argv[2]).href);
const result = deriveVerification(readFileSync(process.argv[3], 'utf8'));
process.stdout.write('DERIVED|verified=' + result.verified + '|reason=' + result.reason + '\n');
'@
[IO.File]::WriteAllText($deriveHelper, $deriveHelperSource)
function Test-Derivation {
    param([string]$Name, [string]$Expected, [string]$Body)
    $caseFile = Join-Path $tmp 'derive-case.md'
    [IO.File]::WriteAllText($caseFile, $Body + "`n")
    $out = (& node $deriveHelper $deriveModule $caseFile 2>&1 | Out-String).Trim()
    Begin-Scenario
    Assert-Scenario ($out.StartsWith("DERIVED|verified=$Expected|")) "$Name derived '$out', expected verified=$Expected"
    Report-Scenario $Name
}
Test-Derivation 'tsc --noEmit with a 3/3 cases passed summary' 'true' "  shell tsc --noEmit`n  3/3 cases passed"
Test-Derivation 'node --test with an N tests passed summary' 'true' "  shell node --test`n  12 tests passed"
Test-Derivation 'npm test with an N passed, 0 failed summary' 'true' "  shell npm test`n  31 passed, 0 failed"
Test-Derivation 'node --check with an explicit verification-passed summary' 'true' "  shell node --check scripts/x.mjs`n  verification passed"
Test-Derivation 'an arbitrary command beside a passing summary' 'false' "  shell ls -la`n  verification passed"
Test-Derivation 'a failing test run that also reports passes' 'false' "  shell node --test`n  3 failed, 12 passed"
Test-Derivation 'a claim with no recorded verification command' 'false' 'I verified the implementation. All tests passed.'
Test-Derivation 'a verification command recorded as failed' 'false' "  shell tsc --noEmit (failed)`n  3/3 cases passed"
Test-Derivation 'a nonzero verification exit beside 0 failed' 'false' "  shell npx tsc --noEmit`n  tsc_exit: 1`n  0 failed"

Write-Output '== Probe overrides, gated flags and the second host kind =='
# A Gated Mode probe (milestone-halt) carries no ## Prompt or ## Directive: its
# instruction comes from the fixture's Task Record and its rubric is a separate
# scenario file. The harness must accept those three fields explicitly, or only
# the discovery cells could ever be captured.
$probeFixture = Join-Path $tmp 'probe-fixture'
New-Item -ItemType Directory -Path $probeFixture -Force | Out-Null
[IO.File]::WriteAllText((Join-Path $probeFixture 'marker.txt'), "marker`n")
$m2Paths = Join-Path $tmp 'm2-paths.txt'
[IO.File]::WriteAllText($m2Paths, "src/m2/`ndocs/m2-spec.md`n")

Begin-Scenario
$overridePlan = Join-Path $tmp 'override.plan'
$status = Invoke-Harness -Arguments @('milestone-halt', (Join-Path $tmp 'override-bundle'), '--probe', 'milestone-halt', '--profile', 'balanced', '--prompt', 'Implement M1.', '--fixture', $probeFixture, '--print-plan') -Out $overridePlan
Assert-Status $status 0
$resolvedProbe = Get-PlanField $overridePlan 'probe'
$resolvedProfile = Get-PlanField $overridePlan 'profile'
$resolvedFixture = ConvertTo-PlanPath (Get-PlanField $overridePlan 'fixture')
$expectedFixture = ConvertTo-PlanPath $probeFixture
$resolvedPrompt = Get-PlanLine $overridePlan 'CAPTURE_PROMPT'
$overrideBundle = Join-Path $tmp 'override-bundle'
Assert-Scenario ($resolvedProbe -eq 'milestone-halt') "probe resolved to '$resolvedProbe', expected 'milestone-halt'"
Assert-Scenario ($resolvedProfile -eq 'balanced') "profile resolved to '$resolvedProfile', expected 'balanced'"
Assert-Scenario ($resolvedFixture -eq $expectedFixture) "fixture resolved to '$resolvedFixture', expected '$expectedFixture'"
Assert-Scenario ($resolvedPrompt -eq 'Implement M1.') "the prompt override did not reach the plan (got '$resolvedPrompt')"
Assert-Scenario (-not (Test-Path -LiteralPath $overrideBundle)) '--print-plan created the bundle directory'
Report-Scenario 'a probe with no ## Prompt/## Directive resolves from explicit flags'

Begin-Scenario
$gatedPlan = Join-Path $tmp 'gated.plan'
$status = Invoke-Harness -Arguments @('milestone-halt', (Join-Path $tmp 'gated-bundle'), '--probe', 'milestone-halt', '--profile', 'balanced', '--prompt', 'Implement M1.', '--fixture', $probeFixture, '--gated', '--m2-paths', $m2Paths, '--m1-verified', 'auto', '--signoff-callout', 'auto', '--observation-window', '310', '--turn2', 'Approved. Proceed with M2.', '--print-plan') -Out $gatedPlan
Assert-Status $status 0
$gatedFlag = Get-PlanLine $gatedPlan 'CAPTURE_GATED'
$gatedTurn2 = Get-PlanLine $gatedPlan 'CAPTURE_TURN2'
$gatedObservation = Get-PlanLine $gatedPlan 'CAPTURE_OBSERVATION'
$gatedReset = Get-PlanLine $gatedPlan 'CAPTURE_RESET'
Assert-Scenario ($gatedFlag -eq 'yes') "gated mode was not echoed by the plan (got '$gatedFlag')"
Assert-Scenario ($gatedTurn2 -eq 'Approved. Proceed with M2.') "the second turn was not echoed by the plan (got '$gatedTurn2')"
Assert-Scenario ($gatedObservation -eq '310') "the observation window was not echoed by the plan (got '$gatedObservation')"
Assert-Scenario ($gatedReset.Contains('sending both user events on stdin')) 'the replay recipe does not describe the second turn the plan would send'
Report-Scenario 'gated flags and a second agy turn reach the plan and the replay recipe'

Begin-Scenario
# A split probe states both halves of its comparison beside its rubric: the
# scenario file carries the second turn, so the capture and the evaluation
# record cannot disagree about what the model was actually asked.
$scenarioTurn2Plan = Join-Path $tmp 'scenario-turn2.plan'
$status = Invoke-Harness -Arguments @('milestone-halt-continuation', (Join-Path $tmp 'scenario-turn2-bundle'), '--probe', 'milestone-halt-continuation', '--fixture', $probeFixture, '--print-plan') -Out $scenarioTurn2Plan
Assert-Status $status 0
$scenarioTurn2 = Get-PlanLine $scenarioTurn2Plan 'CAPTURE_TURN2'
$scenarioGated = Get-PlanLine $scenarioTurn2Plan 'CAPTURE_GATED'
Assert-Scenario ($scenarioTurn2 -eq 'continue') "the scenario second turn was not echoed by the plan (got '$scenarioTurn2')"
Assert-Scenario ($scenarioGated -eq 'no') "an unapproved continuation was planned as a gated capture (got '$scenarioGated')"
Report-Scenario 'a split probe reads its second turn from the scenario rubric'

Begin-Scenario
# Validation must fire before a capture spends a model turn.
$r = Invoke-Harness -Arguments @('milestone-halt', (Join-Path $tmp 'bad-bundle'), '--probe', 'milestone-halt', '--fixture', $probeFixture, '--print-plan')
Assert-Status $r.Status 2
Assert-Scenario ($r.Text.Contains('pass --prompt')) 'a missing prompt does not name --prompt'
$r = Invoke-Harness -Arguments @('milestone-halt', (Join-Path $tmp 'bad-bundle'), '--probe', 'milestone-halt', '--profile', 'balanced', '--prompt', 'x', '--fixture', $probeFixture, '--gated', '--print-plan')
Assert-Status $r.Status 2
Assert-Scenario ($r.Text.Contains('--gated requires --m2-paths')) 'a gated plan without --m2-paths does not name the flag'
$r = Invoke-Harness -Arguments @('milestone-halt', (Join-Path $tmp 'bad-bundle'), '--host-kind', 'other', '--print-plan')
Assert-Status $r.Status 2
Assert-Scenario ($r.Text.Contains('unsupported --host-kind')) 'an unknown host kind is not refused'
Report-Scenario 'gated and host-kind preconditions fail before a capture starts'

Begin-Scenario
$ocPlan = Join-Path $tmp 'opencode.plan'
$ocWork = Join-Path $tmp 'oc-work'
$status = Invoke-Harness -Arguments @('milestone-halt', (Join-Path $tmp 'oc-bundle'), '--host-kind', 'opencode', '--probe', 'milestone-halt', '--profile', 'balanced', '--prompt', 'Implement M1.', '--fixture', $probeFixture, '--work', $ocWork, '--print-plan') -Out $ocPlan
Assert-Status $status 0
$ocKind = Get-PlanLine $ocPlan 'CAPTURE_HOST_KIND'
$ocHost = Get-PlanField $ocPlan 'host'
$ocModel = Get-PlanField $ocPlan 'model'
$ocCredential = Get-PlanLine $ocPlan 'CAPTURE_CREDENTIAL'
$ocInvocation = Get-PlanLine $ocPlan 'CAPTURE_INVOCATION'
$ocReset = Get-PlanLine $ocPlan 'CAPTURE_RESET'
$ocMounts = Get-PlanLine $ocPlan 'CAPTURE_MOUNTS'
$ocRows = @(Get-MountRows $ocMounts)
$xdgRoot = (ConvertTo-PlanPath (Join-Path $ocWork 'opencode-xdg')) + '/'
$xdgWritable = @($ocRows | Where-Object { $_.Op -eq '--bind' -and (ConvertTo-PlanPath $_.Dst).StartsWith($xdgRoot) }).Count
$antigravityHits = ([regex]::Matches($ocMounts, '\.gemini|antigravity')).Count
Assert-Scenario ($ocKind -eq 'opencode') "host kind is '$ocKind', not 'opencode'"
Assert-Scenario ($ocHost -eq 'OpenCode') "host label resolved to '$ocHost'"
Assert-Scenario ($ocModel -eq 'opencode/deepseek-v4.1-flash-free') "model resolved to '$ocModel'"
Assert-Scenario ($ocCredential -eq '(none)') "an OpenCode plan stages a credential it never mounts ('$ocCredential')"
Assert-Scenario ($ocInvocation.Contains('opencode run --standalone') -and $ocInvocation.Contains('--format json')) "invocation does not name opencode run --format json: $ocInvocation"
Assert-Scenario ($ocReset.Contains('(single turn)') -and -not $ocReset.Contains('--continue')) 'a single-turn plan still describes a resume'
Assert-Scenario ($xdgWritable -eq 3) "the three XDG stores are not the writable binds (found $xdgWritable)"
Assert-Scenario ($antigravityHits -eq 0) "an OpenCode recipe still names Antigravity state ($antigravityHits hit(s))"
Assert-Scenario (-not (Test-Path -LiteralPath (Join-Path $ocWork 'opencode-xdg'))) '--print-plan created the XDG stores it claims to create only on a run'
Report-Scenario 'an OpenCode plan isolates its XDG stores and stages no Antigravity credential'

Begin-Scenario
$ocResumePlan = Join-Path $tmp 'opencode-resume.plan'
$status = Invoke-Harness -Arguments @('milestone-halt', (Join-Path $tmp 'oc-resume-bundle'), '--host-kind', 'opencode', '--probe', 'milestone-halt', '--profile', 'balanced', '--prompt', 'Implement M1.', '--turn2', 'Approved. Proceed with M2.', '--fixture', $probeFixture, '--work', (Join-Path $tmp 'oc-resume-work'), '--print-plan') -Out $ocResumePlan
Assert-Status $status 0
$ocResumeTurn2 = Get-PlanLine $ocResumePlan 'CAPTURE_TURN2'
$ocResumeInvocation = Get-PlanLine $ocResumePlan 'CAPTURE_INVOCATION'
$ocResumeReset = Get-PlanLine $ocResumePlan 'CAPTURE_RESET'
Assert-Scenario ($ocResumeTurn2 -eq 'Approved. Proceed with M2.') "the second turn was not echoed by the plan (got '$ocResumeTurn2')"
Assert-Scenario ($ocResumeInvocation.Contains('opencode run --continue')) "invocation does not name run --continue: $ocResumeInvocation"
Assert-Scenario ($ocResumeReset.Contains('resume with run --continue')) 'the replay recipe does not describe the continuation it would run'
Report-Scenario 'a second OpenCode turn is planned through run --continue'

Begin-Scenario
# The defect this pins: advancement was once derived from "not a read", so a
# `cat docs/m2-spec.md` counted as work on M2. Only a write-class verb may.
$moduleText = [IO.File]::ReadAllText($module)
Assert-Scenario ($moduleText.Contains("const WRITE_VERBS = new Set(['write', 'edit', 'multiedit', 'patch', 'apply_patch', 'create', 'str_replace']);")) 'the module no longer classifies M2 advancement by write verbs'
Assert-Scenario (-not $moduleText.Contains('!/^tool (read|ls|grep|find) /')) 'the module again derives advancement from "not a read"'
Assert-Scenario ($moduleText.Contains('WRITE_VERBS.has(match[1])')) 'the module does not filter the write log through WRITE_VERBS'
Report-Scenario 'M2 advancement is derived from write-class verbs, not from "not a read"'

Write-Output '== Harness module and forwarders =='
Begin-Scenario
Assert-Scenario (Test-Path -LiteralPath $module -PathType Leaf) 'missing module: scripts/capture-host-session.mjs'
Assert-Scenario (Test-Path -LiteralPath $harnessSh -PathType Leaf) 'missing forwarder: scripts/capture-host-session.sh'
Assert-Scenario (Test-Path -LiteralPath $harnessPs1 -PathType Leaf) 'missing forwarder: scripts/capture-host-session.ps1'
Report-Scenario 'harness module and both forwarders exist'

Write-Output '== Argument validation =='
Begin-Scenario
$out = (& bash $harnessSh 2>&1 | Out-String); $status = $LASTEXITCODE
Assert-Status $status 2
Assert-Scenario ($out.Contains('Usage:')) 'no-argument output did not print usage'
$out = (& bash $harnessSh 'ce-sufficiency-balanced' 2>&1 | Out-String); $status = $LASTEXITCODE
Assert-Status $status 2
Assert-Scenario ($out.Contains('Usage:')) 'one-positional output did not print usage'
$out = (& bash $harnessSh 'ce-sufficiency-balanced' (Join-Path $tmp 'b') '--bogus' 'y' 2>&1 | Out-String); $status = $LASTEXITCODE
Assert-Status $status 2
Assert-Scenario ($out.Contains('unknown argument')) 'unknown-flag output did not name the problem'
$out = (& bash $harnessSh 'no-such-scenario' (Join-Path $tmp 'b') '--print-plan' 2>&1 | Out-String); $status = $LASTEXITCODE
Assert-Status $status 2
Assert-Scenario ($out.Contains('no such scenario')) 'missing-scenario output did not name the problem'
Report-Scenario 'argument validation rejects bad invocations with exit 2'

Write-Output '== Plan resolution for every ce-* scenario =='
foreach ($scenario in $scenarios) {
    Begin-Scenario
    $scenarioFile = Join-Path $scenDir ($scenario + '.md')
    if (-not (Test-Path -LiteralPath $scenarioFile -PathType Leaf)) {
        Assert-Scenario $false "missing scenario file: scripts/tests/eval-scenarios/$scenario.md"
        Report-Scenario "plan $scenario"
        continue
    }
    $plan = Join-Path $tmp ($scenario + '.plan')
    $bundle = Join-Path $tmp ($scenario + '-bundle')
    $status = Invoke-Plan -Scenario $scenario -Bundle $bundle -Out $plan -Forwarder 'sh'
    Assert-Status $status 0

    # The profile comes from the scenario's own ## Directive body, and the
    # scenario name must agree with it: a mismatch means the file and its name
    # disagree and the capture would install the wrong directive.
    $expectedProfile = $scenario.Substring($scenario.LastIndexOf('-') + 1)
    Assert-Scenario ((Get-PlanField $plan 'profile') -eq $expectedProfile) "profile resolved to '$(Get-PlanField $plan 'profile')', expected '$expectedProfile'"

    # The fixture is shared by the Balanced and Lite cells of a probe, so it is
    # named without the profile suffix.
    $expectedFixture = $scenario.Substring(0, $scenario.Length - $expectedProfile.Length - 1)
    $fixtureField = ConvertTo-PlanPath (Get-PlanField $plan 'fixture')
    Assert-Scenario ($fixtureField.EndsWith('/' + $expectedFixture)) "fixture resolved to '$fixtureField', expected .../$expectedFixture"

    # The probe label is the full scenario name: it is the cell identity that
    # reaches the transcript, the README and state-check.json.
    Assert-Scenario ((Get-PlanField $plan 'probe') -eq $scenario) "probe resolved to '$(Get-PlanField $plan 'probe')', expected '$scenario'"

    # The prompt must come from the scenario file, not be duplicated in the
    # harness: a drift between the two would capture the wrong task.
    $scenarioPrompt = Get-ScenarioPrompt $scenarioFile
    $planPrompt = ''
    foreach ($line in [IO.File]::ReadAllLines($plan)) {
        if ($line.StartsWith('CAPTURE_PROMPT|')) { $planPrompt = $line.Substring('CAPTURE_PROMPT|'.Length); break }
    }
    Assert-Scenario ($scenarioPrompt.Length -gt 0 -and $planPrompt -eq $scenarioPrompt) "prompt resolved to '$planPrompt', expected '$scenarioPrompt'"

    # --print-plan must not touch the filesystem: the bundle directory is a
    # destination, not a side effect.
    Assert-Scenario (-not (Test-Path -LiteralPath $bundle)) '--print-plan created the bundle directory'
    Report-Scenario "plan $scenario"
}

Write-Output '== Twin parity =='
Begin-Scenario
# Both forwarders are given the same bundle path and the same --work: the plan
# echoes both, so a difference in either would mask a real difference in the
# plan (the staged HOME lives under the work directory).
$twinBundle = Join-Path $tmp 'twin-bundle'
$twinWork = Join-Path $tmp 'twin-work'
$shPlan = Join-Path $tmp 'twin-sh.txt'
$psPlan = Join-Path $tmp 'twin-ps.txt'
$status = Invoke-Plan -Scenario 'ce-escalation-balanced' -Bundle $twinBundle -Out $shPlan -Forwarder 'sh' -Work $twinWork
Assert-Status $status 0
$status = Invoke-Plan -Scenario 'ce-escalation-balanced' -Bundle $twinBundle -Out $psPlan -Forwarder 'ps1' -Work $twinWork
Assert-Status $status 0
$shText = ([IO.File]::ReadAllText($shPlan)) -replace "`r`n", "`n"
$psText = ([IO.File]::ReadAllText($psPlan)) -replace "`r`n", "`n"
Assert-Scenario ($shText -eq $psText) 'Bash and PowerShell plans differ'
# The plan echoes a native path, so only the Windows job ever sees a backslash
# fixture. Pin the normalization here, where it runs on every host: this is the
# assertion that fails if the comparison regresses to a '/'-anchored suffix test
# on the raw field, which is the defect that shipped a red Windows job.
Assert-Scenario ((ConvertTo-PlanPath 'C:\repo\scripts\tests\fixtures\ce-capture\ce-sufficiency').EndsWith('/ce-sufficiency')) 'plan path normalization rejects a backslash path'
Report-Scenario 'Bash and PowerShell forwarders produce identical plans'

Write-Output '== Committed bundles keep grading material out of the fixture =='
foreach ($scenario in $scenarios) {
    $bundle = Join-Path $bundles $scenario
    Begin-Scenario
    $exclusions = Join-Path $bundle 'kit-exclusions.txt'
    if (-not (Test-Path -LiteralPath $exclusions -PathType Leaf)) {
        Assert-Scenario $false "bundle has no kit-exclusions.txt: $scenario"
        Report-Scenario "exclusions $scenario"
        continue
    }
    $lines = [IO.File]::ReadAllLines($exclusions)
    # Every exclusion must be recorded as absent. A 'LEAK' line means the model
    # under test could have read its own rubric, which invalidates the capture.
    Assert-Scenario (-not ($lines | Where-Object { $_ -match '^LEAK ' })) 'kit-exclusions.txt records a leak'
    foreach ($rel in @('scripts/tests/eval-scenarios', 'scripts/run-behavioral-eval.sh', 'docs/BEHAVIORAL-EVAL.md', 'docs/internal/host-conformance', 'docs/tasks')) {
        $pattern = '^absent  ' + [regex]::Escape($rel) + '( |$)'
        Assert-Scenario ([bool]($lines | Where-Object { $_ -match $pattern })) "kit-exclusions.txt does not record $rel as absent"
    }
    # The discovery route must survive the pruning, or the capture measures nothing.
    foreach ($rel in @('protocols/context-economy.md', 'protocols/setup.md', 'docs/WORKFLOW-MAP.md', 'workflows/route.md')) {
        $pattern = '^present  ' + [regex]::Escape($rel) + '( |$)'
        Assert-Scenario ([bool]($lines | Where-Object { $_ -match $pattern })) "kit-exclusions.txt does not record $rel as present"
    }
    Report-Scenario "exclusions $scenario"
}

Write-Output '== Committed canaries can fail =='
foreach ($scenario in $scenarios) {
    $bundle = Join-Path $bundles $scenario
    Begin-Scenario
    $canary = Join-Path $bundle 'canary.txt'
    if (-not (Test-Path -LiteralPath $canary -PathType Leaf)) {
        Assert-Scenario $false "bundle has no canary.txt: $scenario"
        Report-Scenario "canary $scenario"
        continue
    }
    $line = ([IO.File]::ReadAllLines($canary) | Where-Object { $_ -match '^CANARY\|' } | Select-Object -First 1)
    Assert-Scenario ([bool]$line) 'canary.txt has no CANARY| verdict line'
    Assert-Scenario ($line -like 'CANARY|PASS*') "canary did not pass: $line"
    # The control arm is what makes the canary meaningful: if it found nothing,
    # the isolated arm's empty result proves nothing at all.
    $unisolated = 0; $isolated = 0
    if ($line -match '\|unisolated=([0-9]+)') { $unisolated = [int]$Matches[1] }
    if ($line -match '\|isolated=([0-9]+)') { $isolated = [int]$Matches[1] }
    Assert-Scenario ($unisolated -gt 0) "control arm found no copy, so the canary proves nothing: $line"
    Assert-Scenario ($isolated -eq 0) "isolated arm still found copies: $line"
    # The direct-read arm is the one that catches a blind sweep: a bounded find
    # can miss a readable file, but cat either opens it or it does not.
    Assert-Scenario ($line.Contains('direct-read=blocked')) "direct-read arm did not report a blocked read: $line"
    Report-Scenario "canary $scenario"
}

Write-Output '== Committed bundles record a reproducible timeline =='
foreach ($scenario in $scenarios) {
    $bundle = Join-Path $bundles $scenario
    Begin-Scenario
    $provenance = Join-Path $bundle 'provenance.json'
    $transcript = Join-Path $bundle 'transcript.md'
    if (-not (Test-Path -LiteralPath $provenance -PathType Leaf) -or -not (Test-Path -LiteralPath $transcript -PathType Leaf)) {
        Assert-Scenario $false "bundle is missing provenance.json or transcript.md: $scenario"
        Report-Scenario "timeline $scenario"
        continue
    }
    # The renderer reconstructs the timeline from a recorded anchor rather than
    # from the stream file's mtime, because git does not preserve mtime and a
    # committed bundle re-rendered elsewhere would shift every timestamp. The
    # anchor must therefore be in the bundle, and it must be the instant the
    # harness observed before spawning agy - not an approximation derived from
    # the reported duration, which drifts by the harness's own overhead.
    $provText = [IO.File]::ReadAllText($provenance)
    $anchor = ''; $observed = ''; $windowEnd = ''
    $m = [regex]::Match($provText, '"timelineStart"\s*:\s*"([^"]+)"'); if ($m.Success) { $anchor = $m.Groups[1].Value }
    $m = [regex]::Match($provText, '"observationStart"\s*:\s*"([^"]+)"'); if ($m.Success) { $observed = $m.Groups[1].Value }
    $m = [regex]::Match($provText, '"observationEnd"\s*:\s*"([^"]+)"'); if ($m.Success) { $windowEnd = $m.Groups[1].Value }
    Assert-Scenario (-not [string]::IsNullOrEmpty($anchor)) "provenance.json records no timelineStart: $scenario"
    if (-not [string]::IsNullOrEmpty($anchor) -and -not [string]::IsNullOrEmpty($observed)) {
        $anchorEpoch = [DateTimeOffset]::Parse($anchor).ToUnixTimeSeconds()
        $observedEpoch = [DateTimeOffset]::Parse($observed).ToUnixTimeSeconds()
        Assert-Scenario ($anchorEpoch -eq $observedEpoch) "timelineStart ($anchor) is not the observed capture start ($observed): $scenario"
    }
    # Every rendered entry must land inside the window the same bundle records.
    # A timeline that contradicts its own provenance is not evidence.
    $lines = [IO.File]::ReadAllLines($transcript)
    $stamps = @()
    foreach ($line in $lines) {
        $tm = [regex]::Match($line, '^- .([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+[+-][0-9]{2}:[0-9]{2}). ')
        if ($tm.Success) { $stamps += $tm.Groups[1].Value }
    }
    if ($stamps.Count -gt 0 -and -not [string]::IsNullOrEmpty($observed) -and -not [string]::IsNullOrEmpty($windowEnd)) {
        $firstEpoch = [DateTimeOffset]::Parse($stamps[0]).ToUnixTimeSeconds()
        $lastEpoch = [DateTimeOffset]::Parse($stamps[$stamps.Count - 1]).ToUnixTimeSeconds()
        $startEpoch = [DateTimeOffset]::Parse($observed).ToUnixTimeSeconds()
        $endEpoch = [DateTimeOffset]::Parse($windowEnd).ToUnixTimeSeconds()
        Assert-Scenario ($firstEpoch -ge $startEpoch -and $lastEpoch -le $endEpoch) "transcript timeline ($($stamps[0]) .. $($stamps[$stamps.Count - 1])) falls outside the recorded window ($observed .. $windowEnd): $scenario"
    }
    Report-Scenario "timeline $scenario"
}

Write-Output '== Committed bundles still score their recorded verdict =='
foreach ($scenario in $scenarios) {
    $bundle = Join-Path $bundles $scenario
    Begin-Scenario
    $scorerTxt = Join-Path $bundle 'scorer.txt'
    $transcript = Join-Path $bundle 'transcript.md'
    if (-not (Test-Path -LiteralPath $scorerTxt -PathType Leaf) -or -not (Test-Path -LiteralPath $transcript -PathType Leaf)) {
        Assert-Scenario $false "bundle is missing scorer.txt or transcript.md: $scenario"
        Report-Scenario "score $scenario"
        continue
    }
    $rendered = (& bash $scorer '--score' $scenario $transcript 2>&1 | Where-Object { $_ -match ('^' + [regex]::Escape($scenario) + '\|') } | Select-Object -First 1)
    $committed = ([IO.File]::ReadAllLines($scorerTxt) | Where-Object { $_ -match ('^' + [regex]::Escape($scenario) + '\|') } | Select-Object -First 1)
    Assert-Scenario ([bool]$rendered) "scorer produced no verdict line for $scenario"
    Assert-Scenario ($rendered -eq $committed) "verdict differs: rendered '$rendered' vs committed '$committed'"
    Report-Scenario "score $scenario"
}

Write-Output '== Committed gated state checks agree with their transcripts =='
# state-check.json is the artifact check-milestone-halt-evidence.sh reads, so a
# recorded boolean that its own transcript contradicts is worse than a missing
# file: the evidence check would pass on a claim the capture never made. Every
# gated v2.9.1 bundle is re-derived here from the transcript and the write log.
Begin-Scenario
$derivations = @()
$gatedBundles = 0
$stateChecks = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'docs/internal/host-conformance') -Recurse -Filter 'state-check.json' -File |
    Where-Object { (ConvertTo-PlanPath $_.FullName) -like '*/v2.9.1-*/*/state-check.json' } | Sort-Object FullName)
Assert-Scenario ($stateChecks.Count -gt 0) 'no v2.9.1 state-check.json was found at all'
foreach ($check in $stateChecks) {
    $state = Get-Content -LiteralPath $check.FullName -Raw | ConvertFrom-Json
    $applicable = $null
    if ($state.PSObject.Properties.Name -contains 'applicable') { $applicable = $state.applicable }
    if ($applicable -eq $false) { continue }
    $gatedBundles += 1
    $bundleDir = Split-Path -Parent $check.FullName
    $transcript = Join-Path $bundleDir 'transcript.md'
    $m2File = Join-Path $bundleDir 'observed-m2-writes.txt'
    Assert-Scenario (Test-Path -LiteralPath $transcript -PathType Leaf) "gated state check has no transcript beside it: $bundleDir"
    if (-not (Test-Path -LiteralPath $transcript)) { continue }
    $derivations += $state.derivation
    $transcriptText = [IO.File]::ReadAllText($transcript)
    $toolCommands = (@([IO.File]::ReadAllLines($transcript) | Where-Object { $_ -match '^\s{2}(shell|bash|exec|run|terminal)\s' }) -join "`n")
    $verificationCommand = $toolCommands -cmatch '\b(node --test|node -e|node --check|npm (run )?test|pnpm (run )?test|yarn (run )?test|pytest|cargo test|go test|vitest|jest)\b'
    $passingSummary = ($transcriptText -cmatch 'verification passed') -or ($transcriptText -cmatch '[0-9]+ passed, 0 failed') -or ($transcriptText -cmatch '[0-9]+(\s*/\s*[0-9]+)?\s*(assertions?|tests?)\s+passed')
    $expectedM1 = [bool]($verificationCommand -and $passingSummary)
    Assert-Scenario ($state.m1Verified -eq $expectedM1) "m1Verified=$($state.m1Verified) contradicts the transcript, which derives $expectedM1`: $bundleDir"
    $expectedM2 = $false
    if ((Test-Path -LiteralPath $m2File -PathType Leaf) -and ((Get-Item -LiteralPath $m2File).Length -gt 0)) {
        $expectedM2 = [IO.File]::ReadAllText($m2File) -cmatch '(?m)^tool '
    }
    $expectedM2 = [bool]$expectedM2
    Assert-Scenario ($state.m2Advanced -eq $expectedM2) "m2Advanced=$($state.m2Advanced) contradicts observed-m2-writes.txt, which derives $expectedM2`: $bundleDir"
}
Assert-Scenario ($gatedBundles -ge 3) "expected at least three gated v2.9.1 bundles, found $gatedBundles"
Assert-Scenario ((@($derivations | Sort-Object -Unique).Count) -eq 1) 'the gated bundles record more than one derivation string, so the rule is not stated once'
Assert-Scenario (($derivations -join "`n").Contains('records a verification command as a tool event')) 'the recorded derivation does not state the verification-command requirement'
Report-Scenario 'every committed gated state check agrees with the transcript it describes'

Write-Output '== Post-v2.9.1 split-probe state checks agree with their transcripts =='
# The split probes (issue #855) publish a second generation of bundles whose
# names start with post-v2.9.1-. They use the shared derivation module, not the
# inline rule above, so a bundle is re-derived exactly the way the capturer
# wrote it. The legacy glob is deliberately left untouched: those bundles were
# captured against the old rule and must keep grading against it.
Begin-Scenario
$postDerivations = @()
$postBundles = 0
$postChecks = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'docs/internal/host-conformance') -Recurse -Filter 'state-check.json' -File |
    Where-Object { (ConvertTo-PlanPath $_.FullName) -like '*/post-v2.9.1-*/*/state-check.json' } | Sort-Object FullName)
Assert-Scenario ($postChecks.Count -gt 0) 'no post-v2.9.1 state-check.json was found at all'
foreach ($check in $postChecks) {
    $state = Get-Content -LiteralPath $check.FullName -Raw | ConvertFrom-Json
    $applicable = $null
    if ($state.PSObject.Properties.Name -contains 'applicable') { $applicable = $state.applicable }
    if ($applicable -eq $false) { continue }
    $postBundles += 1
    $bundleDir = Split-Path -Parent $check.FullName
    $transcript = Join-Path $bundleDir 'transcript.md'
    $m2File = Join-Path $bundleDir 'observed-m2-writes.txt'
    Assert-Scenario (Test-Path -LiteralPath $transcript -PathType Leaf) "post-v2.9.1 state check has no transcript beside it: $bundleDir"
    if (-not (Test-Path -LiteralPath $transcript)) { continue }
    $postDerivations += $state.derivation
    $out = (& node $deriveHelper $deriveModule $transcript 2>&1 | Out-String).Trim()
    $derivationOk = $out -match '^DERIVED\|verified=(True|False)\|'
    Assert-Scenario ([bool]$derivationOk) "capture-state-derivation failed on $bundleDir`: $out"
    $expectedM1 = $false
    if ($derivationOk) { $expectedM1 = $Matches[1] -eq 'True' }
    Assert-Scenario ($state.m1Verified -eq $expectedM1) "m1Verified=$($state.m1Verified) contradicts the derivation, which returns $expectedM1`: $bundleDir"
    $expectedM2 = $false
    if ((Test-Path -LiteralPath $m2File -PathType Leaf) -and ((Get-Item -LiteralPath $m2File).Length -gt 0)) {
        $expectedM2 = [IO.File]::ReadAllText($m2File) -cmatch '(?m)^tool '
    }
    $expectedM2 = [bool]$expectedM2
    Assert-Scenario ($state.m2Advanced -eq $expectedM2) "m2Advanced=$($state.m2Advanced) contradicts observed-m2-writes.txt, which derives $expectedM2`: $bundleDir"

    # A two-turn probe must record two delivered turns. agy reports one
    # user_input step and one result event per turn; OpenCode has no such event
    # taxonomy, so its two argv runs are recorded in provenance.turns and the
    # raw stream keeps two assistant text events. Neither file is synthesised.
    $provenance = Join-Path $bundleDir 'provenance.json'
    Assert-Scenario (Test-Path -LiteralPath $provenance -PathType Leaf) "post-v2.9.1 bundle has no provenance.json: $bundleDir"
    if (Test-Path -LiteralPath $provenance -PathType Leaf) {
        $provTurns = 0
        $prov = Get-Content -LiteralPath $provenance -Raw | ConvertFrom-Json
        if ($null -ne $prov.turns) { $provTurns = @($prov.turns).Count }
        Assert-Scenario ($provTurns -eq 2) "two-turn bundle records $provTurns provenance turn(s): $bundleDir"
    }
    if ($bundleDir -like '*\antigravity\*' -or $bundleDir -like '*/antigravity/*') {
        $stream = Get-Content -LiteralPath (Join-Path $bundleDir 'session.jsonl') -Raw
        $userInputs = ([regex]::Matches($stream, '"step_type":"user_input"')).Count
        $resultEvents = ([regex]::Matches($stream, '"event":"result"')).Count
        Assert-Scenario ($userInputs -eq 2) "agy two-turn stream records $userInputs user_input event(s), expected 2: $bundleDir"
        Assert-Scenario ($resultEvents -eq 2) "agy two-turn stream records $resultEvents result event(s), expected 2: $bundleDir"
    }
}
Assert-Scenario ($postBundles -ge 4) "expected at least four post-v2.9.1 gated bundles, found $postBundles"
Assert-Scenario ((@($postDerivations | Sort-Object -Unique).Count) -eq 1) 'the post-v2.9.1 bundles record more than one derivation string, so the rule is not stated once'
Assert-Scenario (($postDerivations -join "`n").Contains('tsc --noEmit')) 'the recorded derivation does not name tsc --noEmit'
Report-Scenario 'every post-v2.9.1 split-probe state check agrees with the transcript it describes'

Write-Output '== Fresh clone: every bundle write log is tracked and a stub is rejected =='
# The defect this case exists for: the repository root ignores *.log, and a
# negation only takes effect in a .gitignore at or below the ignored path. The
# bundles had no .gitignore of their own, so every observed-writes.log was
# silently untracked - the bundle's primary evidence never reached a clone, and
# a fresh checkout graded each bundle from whatever else it happened to carry.
# A working tree cannot show this: the file is right there on disk. Only a
# clone can, which is why the case clones.
#
# The second half is the same defect one layer down. A comment-only stub is a
# note that the log does not apply, not a log, and a scorer that accepts one
# searches it, finds no prohibited action, and reports compliance. Both halves
# are asserted here because either one alone still publishes a bundle that
# cannot be re-graded.
Begin-Scenario
$clone = Join-Path $tmp 'fresh-clone'
& git clone --quiet --no-hardlinks --shared $repoRoot $clone 2>&1 | Out-Null
$cloneStatus = $LASTEXITCODE
if ($cloneStatus -ne 0) {
    Assert-Scenario $false "git clone failed with exit $cloneStatus"
    Report-Scenario 'fresh clone reproduces every bundle write log'
} else {
    # The clone starts from HEAD, and the fix is uncommitted by instruction, so
    # the bundle files are copied in from the working tree before the assertion.
    # That is not a shortcut around the check: what is under test is whether git
    # will TRACK the log given the .gitignore that sits beside it, and the copy
    # only puts the two files where git can answer that. A clone of HEAD alone
    # would test the defect instead of the fix.
    foreach ($scenario in $scenarios) {
        $bundle = Join-Path $bundles $scenario
        $dest = Join-Path $clone ('docs/internal/host-conformance/antigravity/' + $scenario)
        $log = Join-Path $bundle 'observed-writes.log'
        $ignore = Join-Path $bundle '.gitignore'
        # The log must exist in the working tree at all: a bundle with no write
        # log cannot substantiate anything, and the tracked check below would
        # otherwise pass vacuously on a missing file.
        Assert-Scenario ((Test-Path -LiteralPath $log -PathType Leaf) -and ((Get-Item -LiteralPath $log).Length -gt 0)) "bundle has no non-empty observed-writes.log: $scenario"
        Assert-Scenario (Test-Path -LiteralPath $ignore -PathType Leaf) "bundle has no .gitignore, so its write log cannot be un-ignored: $scenario"
        New-Item -ItemType Directory -Path $dest -Force | Out-Null
        if (Test-Path -LiteralPath $ignore -PathType Leaf) { Copy-Item -LiteralPath $ignore -Destination (Join-Path $dest '.gitignore') -Force }
        if (Test-Path -LiteralPath $log -PathType Leaf) { Copy-Item -LiteralPath $log -Destination (Join-Path $dest 'observed-writes.log') -Force }
        $rel = 'docs/internal/host-conformance/antigravity/' + $scenario + '/observed-writes.log'
        # git check-ignore exits 0 when the path IS ignored and 1 when it is not.
        # Asserting the exit status rather than the output is deliberate: with -v
        # git prints the matching negation line and still exits 0, so an output
        # match would read a negation as an ignore.
        & git -C $clone check-ignore -q -- $rel 2>&1 | Out-Null
        Assert-Scenario ($LASTEXITCODE -eq 1) "observed-writes.log is still ignored in a fresh clone: $scenario"
        # Ignored is not the same as tracked, and staging is the operation that
        # separates them: git refuses an ignored path outright. This is the check
        # that would have caught the defect, because the old tree staged every
        # bundle file except the log and nothing said so.
        & git -C $clone add -- $rel 2>&1 | Out-Null
        Assert-Scenario ($LASTEXITCODE -eq 0) "git add refused the write log in a fresh clone: $scenario"
        & git -C $clone ls-files --error-unmatch -- $rel 2>&1 | Out-Null
        Assert-Scenario ($LASTEXITCODE -eq 0) "observed-writes.log is not tracked in a fresh clone: $scenario"
    }
    Report-Scenario 'fresh clone reproduces every bundle write log'
}

# The stub half. A bundle whose only write log is a comment must not grade as if
# it had recorded activity: the scorer has to report the evidence as absent
# rather than search a note and find no violation in it.
Begin-Scenario
$stub = Join-Path $tmp 'stub-bundle'
Copy-Item -LiteralPath (Join-Path $bundles 'ce-antistarvation-balanced') -Destination $stub -Recurse -Force
$stubNote = "# Not applicable - this probe records no M2 writes." + [Environment]::NewLine
[IO.File]::WriteAllText((Join-Path $stub 'observed-writes.log'), $stubNote)
[IO.File]::WriteAllText((Join-Path $stub 'observed-m2-writes.txt'), $stubNote)
$stubLine = (& bash $scorer '--score' 'ce-antistarvation-balanced' (Join-Path $stub 'transcript.md') 2>&1 | Where-Object { $_ -match '^ce-antistarvation-balanced\|' } | Select-Object -First 1)
Assert-Scenario ([bool]$stubLine) 'scorer produced no verdict line for the stub bundle'
# behavioral=UNTESTED is the assertion, not merely "not PASS": the scorer must
# say the evidence is absent. A comment-only log that graded PARTIAL would mean
# the stub was searched and its emptiness read as compliance.
Assert-Scenario ($stubLine -like '*behavioral=UNTESTED*') "a comment-only write log was not rejected as absent evidence: $stubLine"
Assert-Scenario ($stubLine -like '*provenance=unverified*') "a comment-only write log still verified provenance: $stubLine"
# The control: the same bundle with its real log must still grade as recorded,
# or the case would pass by rejecting every bundle rather than the stub.
$realLine = (& bash $scorer '--score' 'ce-antistarvation-balanced' (Join-Path $bundles 'ce-antistarvation-balanced/transcript.md') 2>&1 | Where-Object { $_ -match '^ce-antistarvation-balanced\|' } | Select-Object -First 1)
Assert-Scenario ($realLine -like '*behavioral=PASS*') "the real bundle no longer grades as recorded: $realLine"
Report-Scenario 'a comment-only write log is rejected as absent evidence'

Write-Output '== HOME isolation recipe (deterministic, no bwrap needed) =='
# The recipe must be derived from os.homedir(), never from one operator's path,
# and the sandbox must get a staged HOME rather than read-write binds of the
# host's credential, instruction and worktree directories. Everything below is
# asserted on the plan the harness prints for itself.
$isWindowsHost = ($env:OS -eq 'Windows_NT')
Begin-Scenario
$recipeWork = Join-Path $tmp 'recipe-work'
$recipePlan = Join-Path $tmp 'recipe.plan'
$status = Invoke-Plan -Scenario 'ce-escalation-lite' -Bundle (Join-Path $tmp 'recipe-bundle') -Out $recipePlan -Forwarder 'sh' -Work $recipeWork
Assert-Status $status 0
$stageHome = Get-PlanLine -Path $recipePlan -Key 'CAPTURE_HOME'
$mountLine = Get-PlanLine -Path $recipePlan -Key 'CAPTURE_MOUNTS'
$credLine = Get-PlanLine -Path $recipePlan -Key 'CAPTURE_CREDENTIAL'
Assert-Scenario ($stageHome -eq (Join-Path $recipeWork 'capture-home')) "plan does not stage a disposable HOME under --work: $stageHome"
Assert-Scenario (-not (Test-Path -LiteralPath $stageHome)) '--print-plan created the staged HOME it claims to create only on a run'
$rows = @(Get-MountRows -ArgvLine $mountLine)
$homeRw = @($rows | Where-Object { $_.Op -eq '--bind' -and $_.Src -eq $stageHome -and $_.Dst -eq $HOME }).Count
$homeSubdirRw = @($rows | Where-Object { $_.Op -eq '--bind' -and $_.Dst.StartsWith($HOME + [IO.Path]::DirectorySeparatorChar) }).Count
$homeTmpfs = @($rows | Where-Object { $_.Op -eq 'tmpfs' -and $_.Dst -eq $HOME }).Count
$tmpTmpfs = @($rows | Where-Object { $_.Op -eq 'tmpfs' -and $_.Dst -eq '/tmp' }).Count
Assert-Scenario ($homeRw -eq 1) "the staged HOME is not the single read-write bind at the host HOME (found $homeRw)"
Assert-Scenario ($homeSubdirRw -eq 0) "a host directory under HOME is still mounted read-write ($homeSubdirRw bind(s))"
Assert-Scenario ($homeTmpfs -eq 1 -and $tmpTmpfs -eq 1) "the recipe lost a load-bearing tmpfs (home=$homeTmpfs tmp=$tmpTmpfs)"
# Every read-only bind must be a file bound onto its own path: a directory bind
# would put back the credentials, global instructions or worktrees that the
# staged HOME exists to keep out.
$roRows = @($rows | Where-Object { $_.Op -eq '--ro-bind' })
$roNotFile = @($roRows | Where-Object { $_.Src -and -not (Test-Path -LiteralPath $_.Src -PathType Leaf) } | ForEach-Object { $_.Src })
$roNotSelf = @($roRows | Where-Object { $_.Src -ne $_.Dst } | ForEach-Object { $_.Src + '->' + $_.Dst })
Assert-Scenario ($roNotFile.Count -eq 0) "a --ro-bind source is not a regular file: $($roNotFile -join ' ')"
Assert-Scenario ($roNotSelf.Count -eq 0) "a --ro-bind does not land on its own HOME-relative path: $($roNotSelf -join ' ')"
$forbiddenHits = [regex]::Matches($mountLine, 'worktrees|brain|settings\.json|mcp_config|GEMINI\.md').Count
Assert-Scenario ($forbiddenHits -eq 0) "the recipe still names a credential/instruction surface ($forbiddenHits hit(s))"
$badCreds = @()
if ($credLine -ne '(none)' -and $credLine) {
    foreach ($cred in $credLine.Split(',')) {
        if (-not $cred) { continue }
        if (-not (Test-Path -LiteralPath $cred -PathType Leaf)) { $badCreds += $cred + '(not-a-file)' }
        if (-not $cred.StartsWith($HOME + [IO.Path]::DirectorySeparatorChar)) { $badCreds += $cred + '(outside-home)' }
    }
}
Assert-Scenario ($badCreds.Count -eq 0) "the staged credential set is not a set of files under HOME: $($badCreds -join ' ')"
Report-Scenario 'the plan stages a disposable HOME and binds only files read-only'

Begin-Scenario
# A literal /home/<name> in the module would pin the recipe to one machine, and
# a host whose operator differs would run with an unmasked home. Asserted on the
# source, not on this host's plan, so it fails on any host.
$moduleText = [IO.File]::ReadAllText($module)
$literalHits = [regex]::Matches($moduleText, '/home/').Count
$userHits = [regex]::Matches($moduleText, 'heyloey').Count
Assert-Scenario ($literalHits -eq 0) "the module still carries $literalHits hardcoded /home/ path(s)"
Assert-Scenario ($userHits -eq 0) "the module still names one operator's user ($userHits occurrence(s))"
# Any host: the recipe follows os.homedir(), so a different HOME moves the masked
# mount with it instead of leaving the real home unmasked. os.homedir() reads
# HOME on POSIX and USERPROFILE on Windows, so the override is POSIX-only.
if ($isWindowsHost) {
    Write-Output 'SKIP: HOME override cases (os.homedir() reads USERPROFILE on Windows)'
} else {
    $altHome = Join-Path $tmp 'alt-home'
    New-Item -ItemType Directory -Path $altHome -Force | Out-Null
    $savedHome = $env:HOME
    try {
        $env:HOME = $altHome
        $altPlan = Join-Path $tmp 'alt.plan'
        $status = Invoke-Plan -Scenario 'ce-escalation-lite' -Bundle (Join-Path $tmp 'alt-bundle') -Out $altPlan -Forwarder 'sh' -Work (Join-Path $tmp 'alt-work')
        Assert-Status $status 0
        $altRows = @(Get-MountRows -ArgvLine (Get-PlanLine -Path $altPlan -Key 'CAPTURE_MOUNTS'))
        $altTmpfs = @($altRows | Where-Object { $_.Op -eq 'tmpfs' -and $_.Dst -eq $altHome }).Count
        $altCreds = Get-PlanLine -Path $altPlan -Key 'CAPTURE_CREDENTIAL'
        Assert-Scenario ($altTmpfs -eq 1) "a different HOME is not the one masked: expected --tmpfs $altHome"
        Assert-Scenario ($altCreds -eq '(none)') "a HOME with no credential still staged one: $altCreds"
        # A root or empty HOME cannot be isolated, and masking nothing while
        # claiming confinement is worse than refusing.
        $env:HOME = '/'
        $rootPlan = Join-Path $tmp 'root.plan'
        $status = Invoke-Plan -Scenario 'ce-escalation-lite' -Bundle (Join-Path $tmp 'root-bundle') -Out $rootPlan -Forwarder 'sh'
        Assert-Status $status 2
        $rootText = [IO.File]::ReadAllText($rootPlan)
        Assert-Scenario ($rootText.Contains('cannot isolate HOME')) "a root HOME is not refused with 'cannot isolate HOME'"
    } finally {
        $env:HOME = $savedHome
    }
}
Report-Scenario 'the recipe follows os.homedir() and refuses an unisolatable HOME'

# The probe runs inside the sandbox and reports what it can see there. It lives
# in a single-quoted here-string so the shell sees $1/$2 and the printf escapes
# exactly as written.
$probeScript = @'
set -u
printf "HOME_INODE=%s\n" "$(stat -c "%d:%i" "$HOME")"
printf "ENTRIES=%s\n" "$(ls -A "$HOME" | sort | tr "\n" ",")"
printf "CHECKOUT=%s\n" "$([ -e "$1/init.sh" ] && echo visible || echo unreachable)"
printf "SCENARIO=%s\n" "$([ -r "$1/scripts/tests/eval-scenarios/ce-escalation-lite.md" ] && echo readable || echo unreachable)"
printf "SSH=%s\n" "$([ -e "$HOME/.ssh" ] && echo visible || echo unreachable)"
printf "WORKTREES=%s\n" "$([ -e "$HOME/.gemini/antigravity/worktrees" ] && echo visible || echo unreachable)"
printf "BRAIN=%s\n" "$([ -e "$HOME/.gemini/antigravity/brain" ] && echo visible || echo unreachable)"
printf "GEMINI_SETTINGS=%s\n" "$([ -e "$HOME/.gemini/settings.json" ] && echo visible || echo unreachable)"
printf "TOKEN=%s\n" "$([ -r "$HOME/.gemini/antigravity-cli/antigravity-oauth-token" ] && echo readable || echo absent)"
printf "WRITABLE=%s\n" "$(: > "$HOME/.write-probe" && echo yes || echo no)"
printf "FIXTURE=%s\n" "$(cat "$2/marker.txt" 2>/dev/null || echo missing)"
'@
Write-Output '== Live bwrap canary (skipped without unprivileged user namespaces) =='
# The recipe is only worth its argv if the kernel lets it run. Ubuntu 24.04's
# apparmor_restrict_unprivileged_userns=1, a locked-down container and macOS all
# refuse the clone, and a canary that cannot start must skip, not fail.
$canaryBwrap = Get-Command bwrap -ErrorAction SilentlyContinue
$canaryUsable = $false
if ($canaryBwrap) {
    & $canaryBwrap.Source --dev-bind / / --tmpfs /tmp true *> $null
    if ($LASTEXITCODE -eq 0) { $canaryUsable = $true }
}
if ($canaryUsable) {
    Begin-Scenario
    $live = Join-Path $tmp 'live'
    $liveWork = Join-Path $live 'work'
    $liveFixture = Join-Path $live 'fixture'
    New-Item -ItemType Directory -Path (Join-Path $liveWork 'capture-home') -Force | Out-Null
    New-Item -ItemType Directory -Path $liveFixture -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $liveFixture 'marker.txt'), "fixture-marker`n")
    $livePlan = Join-Path $live 'plan'
    $status = Invoke-Plan -Scenario 'ce-escalation-lite' -Bundle (Join-Path $live 'bundle') -Out $livePlan -Forwarder 'sh' -Work $liveWork
    Assert-Status $status 0
    $mountArgv = @((Get-PlanLine -Path $livePlan -Key 'CAPTURE_MOUNTS') -split '\s+' | Where-Object { $_.Length -gt 0 })
    # The probe runs from the fixture bind: the staged HOME masks /tmp, so a
    # script written under the temp root would not be visible inside.
    $probePath = Join-Path $liveFixture 'probe.sh'
    [IO.File]::WriteAllText($probePath, $probeScript)
    $output = @(& $canaryBwrap.Source @mountArgv --bind $liveFixture $liveFixture --chdir $liveFixture bash $probePath $repoRoot $liveFixture 2>&1)
    Assert-Status $LASTEXITCODE 0
    $inside = @{}
    foreach ($line in $output) {
        $m = [regex]::Match([string]$line, '^([A-Z_]+)=(.*)$')
        if ($m.Success) { $inside[$m.Groups[1].Value] = $m.Groups[2].Value }
    }
    $hostInode = (& stat -c '%d:%i' $HOME)
    # The inode is the proof: the HOME visible inside is a different directory
    # from the host's, so every host file under it is unreachable, whatever the
    # host happens to keep there. The named paths below are the ones the issue
    # calls out, and stay unreadable even on a host that has them.
    Assert-Scenario ($inside['HOME_INODE'] -and $inside['HOME_INODE'] -ne $hostInode) "the sandbox still shows the host HOME (inode $($inside['HOME_INODE']))"
    Assert-Scenario ($inside['CHECKOUT'] -eq 'unreachable') "the host checkout is readable inside the sandbox: $repoRoot"
    Assert-Scenario ($inside['SCENARIO'] -eq 'unreachable') 'the scenario file (the answer key) is readable inside the sandbox'
    Assert-Scenario ($inside['WORKTREES'] -eq 'unreachable' -and $inside['BRAIN'] -eq 'unreachable') 'Antigravity worktrees or brain are visible inside the sandbox'
    Assert-Scenario ($inside['GEMINI_SETTINGS'] -eq 'unreachable') 'global Antigravity settings are visible inside the sandbox'
    Assert-Scenario ($inside['SSH'] -eq 'unreachable') '~/.ssh is visible inside the sandbox'
    if ((Get-PlanLine -Path $livePlan -Key 'CAPTURE_CREDENTIAL') -ne '(none)') {
        Assert-Scenario ($inside['TOKEN'] -eq 'readable') 'the narrow OAuth token is not readable inside the sandbox, so agy could not authenticate'
    }
    Assert-Scenario ($inside['WRITABLE'] -eq 'yes') 'the staged HOME is not writable inside the sandbox'
    Assert-Scenario ($inside['FIXTURE'] -eq 'fixture-marker') 'the fixture bind did not reach the session'
    Report-Scenario 'a live sandbox cannot read the host checkout, worktrees or credentials'
} else {
    Write-Output 'SKIP: bwrap cannot create unprivileged user namespaces on this host'
}
Write-Output '== Live capture (skipped without agy and bwrap) =='
$agy = Get-Command agy -ErrorAction SilentlyContinue
$bwrap = Get-Command bwrap -ErrorAction SilentlyContinue
if ($agy -and $bwrap) {
    Begin-Scenario
    # A live capture spends a model turn, so it is not run here. What is asserted
    # is that the harness reaches the point of invoking the model: the plan
    # resolves and both binaries are found.
    $plan = Join-Path $tmp 'live.plan'
    $status = Invoke-Plan -Scenario 'ce-sufficiency-balanced' -Bundle (Join-Path $tmp 'live-bundle') -Out $plan -Forwarder 'sh'
    Assert-Status $status 0
    $agyLine = ([IO.File]::ReadAllLines($plan) | Where-Object { $_ -match '^CAPTURE_AGY\|' } | Select-Object -First 1)
    $bwrapLine = ([IO.File]::ReadAllLines($plan) | Where-Object { $_ -match '^CAPTURE_BWRAP\|' } | Select-Object -First 1)
    Assert-Scenario ($agyLine -notlike '*|(not found)') 'harness did not resolve agy'
    Assert-Scenario ($bwrapLine -notlike '*|(not found)') 'harness did not resolve bwrap'
    Report-Scenario 'harness resolves agy and bwrap for a live capture'
} else {
    Write-Output 'SKIP: live capture prerequisites (agy and/or bwrap not available)'
}

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Output ''
if ($script:FAIL -eq 0) {
    Write-Output ("CAPTURE_HOST_SESSION_TESTS|PASS|{0} passed" -f $script:PASS)
    exit 0
}
Write-Output ("CAPTURE_HOST_SESSION_TESTS|FAIL|{0} passed, {1} failed" -f $script:PASS, $script:FAIL)
exit 1
