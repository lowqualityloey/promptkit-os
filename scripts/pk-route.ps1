<#
.SYNOPSIS
  PromptKit OS Fast Route & Ceremony Classifier (PowerShell 7 Twin)

.DESCRIPTION
  Fully offline and deterministic: the ceremony level (L0-L3) and workflow are
  computed locally from the prompt. There is no network transport, no external
  service, and no credential read.

  Non-negotiable safety floor:
  1. Obvious/hard-risk triggers deterministically override lower recommendations.
  2. Unsafe Underclassification Rate must be 0% across the tested fixture set
     (see scripts/tests/run-pk-route-tests.ps1) — a safety objective measured on
     those fixtures, not a proven property over unrestricted input.
  3. Classification never blocks or fails: routing is always available and
     deterministic, regardless of environment.
#>

[CmdletBinding()]
param(
  [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
  [string[]]$PromptArgs,

  [Parameter(Mandatory = $false)]
  [string]$Prompt,

  [Parameter(Mandatory = $false)]
  [int]$TimeoutSec = 2,

  [Parameter(Mandatory = $false)]
  [switch]$Offline,

  [Parameter(Mandatory = $false)]
  [switch]$DryRun,

  [Parameter(Mandatory = $false)]
  [switch]$Help
)

$ErrorActionPreference = 'Stop'

if ($Help) {
  @"
Usage: pk-route.ps1 [-Prompt] "YOUR TASK PROMPT" [-TimeoutSec 2] [-Offline] [-DryRun]

Fast PromptKit ceremony level (L0-L3) classifier and workflow router.

This router is fully offline and deterministic. It classifies the prompt with
local pattern rules only: no network transport, no external service, and no
credentials. The same prompt always yields the same level and workflow.

The router only classifies and prints. It never starts a workflow, authorizes
an action, or grants standing authorization (including for literal pk:auto
commands). Model-invocable recommendations print the level banner and the
Recommended Workflow line. User-only recommendations add:
Invocation Class: user-only — recommendation only; explicit human invocation required; this router authorizes nothing.

Parameters:
  -Prompt <string>     Task or user prompt to classify
  -Offline             Force offline deterministic classification
  -TimeoutSec <int>    Deprecated compatibility no-op; accepted and ignored
  -DryRun              Deprecated compatibility no-op; accepted and ignored
  -Help                Show this help message

Zero-Lock-In Contract:
  Never halts or blocks. Classification is a pure local function of the prompt.
"@
  exit 0
}

# Resolve input prompt
$inputPrompt = if (-not [string]::IsNullOrWhiteSpace($Prompt)) {
  $Prompt
} elseif ($PromptArgs -and $PromptArgs.Count -gt 0) {
  $PromptArgs -join ' '
} else {
  Write-Error "Error: missing prompt input. Run 'scripts/pk-route.ps1 -Help' for usage."
  exit 1
}

# Invocation classes are embedded so the router stays standalone and dependency-
# free. scripts/tests/run-pk-route-tests.ps1 and its Bash twin assert parity with
# the canonical scripts/workflow-invocation-classes.txt manifest.
$script:UserOnlyWorkflows = @('auto', 'commit', 'onboard', 'pr', 'ship')
$script:UserOnlyInvocationLine = 'Invocation Class: user-only — recommendation only; explicit human invocation required; this router authorizes nothing.'

function Test-UserOnlyWorkflow ([string]$workflow) {
  $name = $workflow -replace '^pk:', ''
  return ($script:UserOnlyWorkflows -contains $name)
}

# ------------------------------------------------------------------------------
# 1. Deterministic Hard-Trigger & Pattern Classifiers
# ------------------------------------------------------------------------------

function Test-ActionMarkerApplies ([string]$text) {
  # #594 follow-up: a request can be ABOUT an action without BEING one. "Explain how
  # to change the public API" and "What is a high-impact contract change?" are
  # questions, and in both the token "change" is a NOUN, so a bare work-verb scan
  # escalated them to Level 3. An informational frame therefore vetoes the topical
  # markers even when a work verb is present. A coordination marker followed by its
  # own action verb is a genuine second clause and does still escalate
  # ("explain ... then implement it"), so mixed-intent requests keep reaching the
  # hard-risk floor. Release/deploy/publish language is ungated and unaffected.
  #
  # Pattern note: no \b is used anywhere below, so this twin and the Bash original are
  # both plain unanchored substring matches. Bash ERE supports neither \b nor \s, so
  # the Bash twin spells spaces as "\ "; the alternations are otherwise identical.
  if ($text -match '(?i)(what is|what does|how to|how does|explain|describe|tell me about|syntax|lookup|typo|spelling|readme|docs|documentation|changelog|formatting)' `
      -and $text -notmatch '(?i)(then|after that|finally|also|plus|and) (apply|applied|backport|deploy|deploying|ship|shipped|shipping|release|releasing|publish|published|push|upgrade|upgraded|perform|conduct|mitigate|remediate|implement|add|added|create|created|introduce|modify|change|changed|extend|expose|remove|delete|revert|roll out|roll back|update|fix|patch|migrate|write|document|rename|refactor)') {
    return $false
  }

  # Explicit work verbs. fix/patch/update are deliberately ABSENT here because
  # they are verb-ambiguous; they are handled by the rule below.
  if ($text -match '(?i)(apply|applied|applying|backport|deploy|deploying|ship|shipped|shipping|release|releasing|publish|published|push|upgrade|upgraded|perform|conduct|mitigate|remediate|implement|add|added|create|created|introduce|modify|change|changed|extend|expose|return|remove|delete|rename|write|revert|roll out|roll back|need to|required|must|should)') {
    return $true
  }

  # fix/patch/update are accepted only when the security phrase is the DIRECT
  # OBJECT ("fix the security patch"), not when they modify something else
  # ("fix a typo in the security patch README").
  if ($text -match '(?i)(fix|patch|update)s? (a|an|the|this|that|our)? (critical )?security (patch|fix|update|advisory|hotfix)') {
    return $true
  }

  return $false
}

function Test-HardL3 ([string]$text) {
  # Release, deploy, publish, tag candidate, production push (#345: live
  # publication now tolerates ordinary modifiers, e.g. "make the app live",
  # "turn this on for everyone").
  #
  # #594 (F-3) restructures L3 into three tiers:
  #   1. l3_core — the pre-#594 alternations only (release/deploy/publish verbs
  #      and live-publication phrases). Kept UNGATED so the established safety
  #      floor and offline behaviour are untouched.
  #   2. named-CVE — an unconditional CVE identifier check: naming a CVE is work
  #      by definition (workflows/route.md:64 lists critical security updates as
  #      Level 3).
  #   3. action-marker gate — the security-update / high-impact phrases added by
  #      #594 are ACTION markers, not topic keywords, so they escalate only when
  #      Test-ActionMarkerApplies reads the request as work on that subject.
  $corePattern = '(?i)\b(deploy|release|publish|tag\s+candidate|make\s+(this|it|that|everything)(\s+[a-z]+)?\s+(live|public)|make\s+the\s+[a-z]+\s+(live|public)|turn\s+(this|it|that|everything)\s+on|production\s+deploy|hotfix\s+prod|ship\s+release|v\d+\.\d+)'
  if ($text -match $corePattern) {
    return $true
  }

  # Named CVE is unconditionally release-critical.
  if ($text -match '(?i)cve-\d{4}-\d+') {
    return $true
  }

  # Gated #594 additions: security-update and high-impact action markers.
  if (($text -match '(?i)\b(security\s+(patch|fix|update|advisory|hotfix|release)|critical\s+security|high[-\s]impact)\b') -and (Test-ActionMarkerApplies $text)) {
    return $true
  }

  # Bare "ship" (#345): a release verb on its own is release-critical, but when
  # a controlled-change (L2) trigger coexists, the L2 trigger claims the input.
  # This keeps "change the migration and ship it" at Level 2 while
  # "ship the new version to real users" reaches Level 3.
  if ($text -match '(?i)\bship\b') {
    if (Test-HardL2 $text) {
      return $false
    }
    return $true
  }
  return $false
}

function Test-HardL2 ([string]$text) {
  # Schema, migration, alter table, drop, auth, session, jwt, credentials,
  # production database (#345: extended auth vocabulary and API-contract
  # synonyms: login, sign in/sign-in, signup, SSO, password; API response
  # format, API payload, API endpoint, bare endpoint).
  # #594: added public-contract/response synonyms, and qualified the former bare
  # `breaking` term with action context so a definitional mention such as
  # "what is a breaking change?" no longer matches. Canonical L2/L3 mapping:
  # workflows/route.md:89.
  # #594 (F-3): the `public (api|contract|interface|rest|response)` term is now
  # GATED by Test-ActionMarkerApplies: a bare topical mention such as "explain
  # the public response format" must not escalate, so it fires only when the
  # request reads as work on the public contract.
  if (($text -match '(?i)\bpublic\s+(api|contract|interface|rest|response)\b') -and (Test-ActionMarkerApplies $text)) {
    return $true
  }

  $pattern = '(?i)\b(alter\s+table|migration|migrate|drop\s+table|create\s+table|schema|database|production\s+database|auth|login|sign[-\s]?in|signup|sso|password|token|session|jwt|oauth|credentials|secret|api\s+(contract|response\s+format|payload|endpoint)|endpoint|(introduce|introduces|introducing|make|makes|making|create|creates|creating|cause|causes|causing|avoid|avoids|avoiding|ship|ships|shipping|publish|publishes|publishing|release|releases|releasing|update|updates|updating|convert|converts|converting)\s+([a-z]+\s+){0,3}breaking)'
  return ($text -match $pattern)
}

function Test-ObviousL0 ([string]$text) {
  # #594 follow-up: "what does ..." is a conceptual question too (route.md:46), and
  # without it a definitional prompt that also trips an action frame falls to L1.
  $pattern = '(?i)\b(what\s+is|what\s+does|how\s+does|explain|syntax|lookup|typo|fix\s+typo|formatting|format\s+this|where\s+is|where\s+do\s+we)'
  if ($text -match $pattern) {
    if (-not (Test-HardL2 $text) -and -not (Test-HardL3 $text)) {
      return $true
    }
  }
  return $false
}

# Workflow recommendation is independent of risk classification and is always
# advisory. This preprocessing only scopes recommendation signals; the L0-L3
# safety classifiers above continue to read the raw prompt unchanged.
function Remove-QuotedSpans ([string]$text) {
  $t = $text
  $t = [regex]::Replace($t, '"[^"]*"', ' ')
  $t = [regex]::Replace($t, '`[^`]*`', ' ')
  # Single-quoted spans may touch punctuation; apostrophes inside contractions
  # such as don't are not opening quotes.
  $t = [regex]::Replace($t, '(?<![a-z0-9_])''[^'']*''(?![a-z0-9_])', ' ')
  return $t
}

# Clause separators: punctuation, clause coordinators, and coordinating
# conjunctions followed by an action verb. Both router twins use this list.
# The action verb stays in the following clause, not in the separator, so
# negation and informational suppression apply to the action itself.
$script:ClauseSepPattern = '([,;.!?]|\s+(?:then|but|however|instead|after\s+that|finally)\s+|\s+(?:and|plus|also)\s+(?=(?:apply|backport|deploy|tag\s+candidate|ship|release|publish|push|commit|onboard|open|create|prepare|draft|write|make|handle|run|execute|fix|patch|update|implement|add|change|modify|remove|delete|rename|refactor|review|verify)(?:[^a-z0-9_]|$)))'
$script:WorkflowInfoPattern = '(^|[^a-z0-9_])(what\s+is|what\s+does|what\s+are|how\s+does|how\s+do|why\s+does|why\s+do|explain|explains|explained|explaining|describe|describes|described|describing|tell\s+me\s+about|definition|meaning|syntax|lookup|read|reads|reading|show\s+me|list|lists|listing|view|views|viewing|compare|compares|compared|comparing|example|examples)([^a-z0-9_]|$)'

function Remove-WithoutPhrases ([string]$text) {
  $parts = [regex]::Split($text, $script:ClauseSepPattern)
  $result = ''
  for ($i = 0; $i -lt $parts.Count; $i++) {
    if (($i % 2) -eq 0) {
      $clause = $parts[$i]
      $m = [regex]::Match($clause, '(^|\s)without\s.*$')
      if ($m.Success) { $clause = $clause.Substring(0, $m.Index) }
      $result += $clause
    } else {
      $result += $parts[$i]
    }
  }
  return $result
}

function Test-ClauseHasNegation ([string]$clause) {
  return ($clause -match '(^|[^a-z0-9_])(do\s+not|don''t|doesn''t|didn''t|cannot|can''t|never|avoid|skip|not)([^a-z0-9_]|$)')
}

function Remove-NegatedClauses ([string]$text) {
  $parts = [regex]::Split($text, $script:ClauseSepPattern)
  $result = ''
  $negScope = $false
  for ($i = 0; $i -lt $parts.Count; $i++) {
    if (($i % 2) -eq 0) {
      $clause = $parts[$i]
      $negated = Test-ClauseHasNegation $clause
      $inScope = $negScope
      $drop = $inScope -or $negated
      if (-not $drop) { $result += $clause }
      $nextSep = if (($i + 1) -lt $parts.Count) { $parts[$i + 1] } else { '' }
      $coordAction = ($nextSep -match '^\s+(?:and|plus|also)\s+$')
      $negScope = ($coordAction -and $drop)
    } else {
      $result += $parts[$i]
    }
  }
  return $result
}

function Get-SuppressedClause ([string]$clause) {
  $releaseRef = '(^|[^a-z0-9_])release\s+(notes?|process|history|documentation|docs|policy|references?|management|cycle|plan)([^a-z0-9_]|$)'
  $releaseNotes = '(^|[^a-z0-9_])release\s+notes?([^a-z0-9_]|$)'
  $releaseArtifact = '(^|[^a-z0-9_])(draft|drafts|drafted|drafting|write|writes|wrote|writing|prepare|prepares|prepared|preparing|update|updates|updated|updating|edit|edits|edited|editing|revise|revises|revised|revising|create|creates|created|creating|generate|generates|generated|generating|make|makes|made|making)([^a-z0-9_]|$)'
  $releaseExplicit = '(^|[^a-z0-9_])(deploy|deploys|deployed|deploying|publish|publishes|published|publishing|ship|ships|shipped|shipping|cut|cuts|cutting|perform|performs|performed|performing)([^a-z0-9_]|$)'
  $releaseAction = '(^|[^a-z0-9_])(draft|write|prepare|create|generate|update|make|cut|do|perform|ship|deploy|publish)([^a-z0-9_]|$)'
  if ($clause -match $releaseRef) {
    if (($clause -match $releaseNotes) -and ($clause -match $releaseArtifact) -and (-not ($clause -match $releaseExplicit))) { return '' }
    if (-not ($clause -match $releaseAction)) {
      # Preserve any action prefix before the informational release reference.
      $releaseMatch = [regex]::Match($clause, $releaseRef)
      if ($releaseMatch.Success) { return $clause.Substring(0, $releaseMatch.Index) }
      return ''
    }
  }
  $m = [regex]::Match($clause, $script:WorkflowInfoPattern)
  if ($m.Success) { return $clause.Substring(0, $m.Index) }
  return $clause
}

function Remove-InformationalReferences ([string]$text) {
  $parts = [regex]::Split($text, $script:ClauseSepPattern)
  $result = ''
  $inHowtoScope = $false
  for ($i = 0; $i -lt $parts.Count; $i++) {
    if (($i % 2) -eq 0) {
      $clause = $parts[$i]
      $isHowtoInfo = (($clause -match $script:WorkflowInfoPattern) -and ($clause -match 'how\s+to'))
      $inScope = $inHowtoScope
      if (-not $inScope) {
        $result += (Get-SuppressedClause $clause)
      }
      $nextSep = if (($i + 1) -lt $parts.Count) { $parts[$i + 1] } else { '' }
      $coordAction = ($nextSep -match '^\s+(?:and|plus|also)\s+$')
      $inHowtoScope = ($coordAction -and ($inScope -or $isHowtoInfo))
    } else {
      $result += $parts[$i]
    }
  }
  return $result
}

function Get-WorkflowSignalText ([string]$text) {
  $t = $text.ToLowerInvariant().Replace("`r", '').Replace("`n", ';')
  $t = Remove-QuotedSpans $t
  $t = Remove-WithoutPhrases $t
  $t = Remove-NegatedClauses $t
  $t = Remove-InformationalReferences $t
  return $t
}

# Deterministic workflow recommendation precedence:
#   ship > debug > test > pr-creation > review > plan > checkpoint > commit >
#   onboard > auto > fix > route
# Quoted spans, without modifiers, scoped negations, and informational
# references are resolved per clause before recommendation precedence. These
# rules are fixture-scoped pattern rules, not general natural-language understanding.
function Get-DeterministicWorkflow ([string]$text) {
  $signal = Get-WorkflowSignalText $text
  if ([string]::IsNullOrWhiteSpace($signal)) {
    return 'pk:route'
  }

  $shipPattern = '(^|[^a-z0-9_])(deploy|deploys|deploying|deployed|release|releases|publish|publishes|published|publishing|tag\s+candidate|ship|ships|shipped|make\s+this\s+live)([^a-z0-9_]|$)'
  $debugPattern = '(^|[^a-z0-9_])(debug|debugs|debugging|debugged|error|errors|crash|crashes|crashed|stack\s+trace|traceback|failing|failure|failures|regression|regressions|exception|exceptions|investigate|investigates|investigating)([^a-z0-9_]|$)'
  $testPattern = '(^|[^a-z0-9_])(test|tests|testing|tested|coverage|assert|asserts|assertion|assertions|fixture|fixtures|spec\s+test|spec\s+tests)([^a-z0-9_]|$)'
  $prLiteralPattern = '(^|[^a-z0-9_])pk:pr([^a-z0-9_]|$)'
  $prCreatePattern = '(^|[^a-z0-9_])(open|create|prepare|draft|write|make|raise|submit)\s+((a|an|the|this|that|my|our|new)\s+)?(draft\s+)?(pr|pull\s+request)([^a-z0-9_]|$)'
  $reviewPattern = '(^|[^a-z0-9_])(review|reviews|reviewing|reviewed|diff|diffs|audit|audits|auditing|audited|code\s+smell|code\s+smells)([^a-z0-9_]|$)'
  $planPattern = '(^|[^a-z0-9_])(plan|plans|planning|planned|rfc|rfcs|architect|architecture|architectural|spec|specs|proposal|proposals)([^a-z0-9_]|$)'
  $checkpointPattern = '(^|[^a-z0-9_])(checkpoint|checkpoints|compact|compaction|sync\s+state)([^a-z0-9_]|$)'
  $commitPattern = '(^|[^a-z0-9_])(pk:commit|commit|commits|committed|committing)([^a-z0-9_]|$)'
  $onboardPattern = '(^|[^a-z0-9_])(pk:onboard|onboard|onboards|onboarded|onboarding|(repo|repository|project|brownfield|greenfield)\s+intake)([^a-z0-9_]|$)'
  $autoLiteralPattern = '(^|[^a-z0-9_])pk:auto([^a-z0-9_]|$)'
  $autoNaturalPattern = '(^|[^a-z0-9_])(end\s+to\s+end|end-to-end|hands-off|hands\s+off|unattended|autonomous|leave\s+it\s+in\s+automation|run\s+everything)([^a-z0-9_]|$)'
  $fixPattern = '(^|[^a-z0-9_])(fix|fixes|fixed|fixing|patch|patches|patching|typo|typos|correct|corrects|correcting|repair|repairs|repairing)([^a-z0-9_]|$)'

  if ($signal -match $shipPattern) {
    return 'pk:ship'
  } elseif ($signal -match $debugPattern) {
    return 'pk:debug'
  } elseif ($signal -match $testPattern) {
    return 'pk:test'
  } elseif (($signal -match $prLiteralPattern) -or ($signal -match $prCreatePattern)) {
    return 'pk:pr'
  } elseif ($signal -match $reviewPattern) {
    return 'pk:review'
  } elseif ($signal -match $planPattern) {
    return 'pk:plan'
  } elseif ($signal -match $checkpointPattern) {
    return 'pk:checkpoint'
  } elseif ($signal -match $commitPattern) {
    return 'pk:commit'
  } elseif ($signal -match $onboardPattern) {
    return 'pk:onboard'
  } elseif (($signal -match $autoLiteralPattern) -or ($signal -match $autoNaturalPattern)) {
    return 'pk:auto'
  } elseif ($signal -match $fixPattern) {
    return 'pk:fix'
  } else {
    return 'pk:route'
  }
}

# ------------------------------------------------------------------------------
# 2. Deterministic Offline Router
# ------------------------------------------------------------------------------

function Emit-DeterministicRoute ([string]$text, [string]$reason = "Deterministic offline policy classification") {
  $workflow = Get-DeterministicWorkflow $text

  if (Test-HardL3 $text) {
    $banner = "[PromptKit OS: Level 3 (Release-Critical) — $reason. Full evaluation required.]"
  } elseif (Test-HardL2 $text) {
    $banner = "[PromptKit OS: Level 2 (Controlled) — $reason. Task Record required.]"
  } elseif (Test-ObviousL0 $text) {
    $banner = "[PromptKit OS: Level 0 (Direct) — $reason. Zero overhead.]"
  } else {
    $banner = "[PromptKit OS: Level 1 (Standard) — $reason. No Task Record required.]"
  }

  Write-Output $banner
  Write-Output "Recommended Workflow: $workflow"
  if (Test-UserOnlyWorkflow $workflow) {
    Write-Output $script:UserOnlyInvocationLine
  }
}

# ------------------------------------------------------------------------------
# 3. Routing
# ------------------------------------------------------------------------------

# -Offline forces deterministic routing; the default path routes identically
# because classification is already fully local and deterministic.
if ($Offline) {
  Emit-DeterministicRoute $inputPrompt "Forced offline deterministic routing"
  exit 0
}

Emit-DeterministicRoute $inputPrompt
exit 0
