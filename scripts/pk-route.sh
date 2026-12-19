#!/usr/bin/env bash
# ==============================================================================
# scripts/pk-route.sh — PromptKit OS Fast Route & Ceremony Classifier
#
# Fully offline and deterministic: the ceremony level (L0-L3) and workflow are
# computed locally from the prompt. There is no network transport, no external
# service, and no credential read.
#
# Non-negotiable safety floor:
# 1. Obvious/hard-risk triggers deterministically override lower recommendations.
# 2. Unsafe Underclassification Rate must be 0% across the tested fixture set
#    (see scripts/tests/run-pk-route-tests.sh) — a safety objective measured on
#    those fixtures, not a proven property over unrestricted input.
# 3. Classification never blocks or fails: routing is always available and
#    deterministic, regardless of environment.
# ==============================================================================

set -euo pipefail

OFFLINE=0
PROMPT_INPUT=""

print_help() {
  cat << 'EOF'
Usage: pk-route.sh [OPTIONS] "YOUR TASK PROMPT"

Fast PromptKit ceremony level (L0-L3) classifier and workflow router.

This router is fully offline and deterministic. It classifies the prompt with
local pattern rules only: no network transport, no external service, and no
credentials. The same prompt always yields the same level and workflow.

The router only classifies and prints. It never starts a workflow, authorizes
an action, or grants standing authorization (including for literal pk:auto
commands). Model-invocable recommendations print the level banner and the
Recommended Workflow line. User-only recommendations add:
Invocation Class: user-only — recommendation only; explicit human invocation required; this router authorizes nothing.

Options:
  --prompt <text>     Task or user prompt to classify
  --offline           Force offline deterministic classification
  --timeout <sec>     Deprecated compatibility no-op; accepted and ignored
  --dry-run           Deprecated compatibility no-op; accepted and ignored
  --help, -h          Show this help message

Zero-Lock-In Contract:
  Never halts or blocks. Classification is a pure local function of the prompt.
EOF
}

# Parse command line options
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      print_help
      exit 0
      ;;
    --prompt)
      PROMPT_INPUT="$2"
      shift 2
      ;;
    --timeout)
      # Accepted for backward compatibility; ignored (there is no transport).
      shift 2
      ;;
    --offline)
      OFFLINE=1
      shift
      ;;
    --dry-run)
      # Accepted for backward compatibility; ignored (there is no request).
      shift
      ;;
    *)
      if [[ -z "$PROMPT_INPUT" ]]; then
        PROMPT_INPUT="$1"
      else
        PROMPT_INPUT="$PROMPT_INPUT $1"
      fi
      shift
      ;;
  esac
done

if [[ -z "$PROMPT_INPUT" ]]; then
  echo "Error: missing prompt input." >&2
  echo "Run 'scripts/pk-route.sh --help' for usage." >&2
  exit 1
fi

# Invocation classes are embedded so the router stays standalone and dependency-
# free. scripts/tests/run-pk-route-tests.sh and its PowerShell twin assert parity
# with the canonical scripts/workflow-invocation-classes.txt manifest.
USER_ONLY_WORKFLOWS=' auto commit onboard pr ship '
USER_ONLY_INVOCATION_LINE='Invocation Class: user-only — recommendation only; explicit human invocation required; this router authorizes nothing.'

workflow_is_user_only() {
  local workflow="${1#pk:}"
  [[ "$USER_ONLY_WORKFLOWS" == *" ${workflow} "* ]]
}

# ------------------------------------------------------------------------------
# 1. Deterministic Hard-Trigger & Pattern Classifiers
# ------------------------------------------------------------------------------

# #594 (F-3): the security / high-impact / public-contract terms added by this
# batch are ACTION markers, not topic keywords. A bare mention must not escalate:
# "explain what a critical security patch is" is a question, and "fix a typo in
# the security patch README" is a documentation edit. They escalate only when the
# request reads as work on that subject. A named CVE stays unconditional
# (workflows/route.md:64 lists critical security updates as Level 3).
#
# #594 follow-up: a request can be ABOUT an action without BEING one. "Explain how
# to change the public API" and "What is a high-impact contract change?" are
# questions, and in both the token "change" is a NOUN, so a bare work-verb scan
# escalated them to Level 3. An informational frame therefore vetoes the topical
# markers even when a work verb is present. A coordination marker followed by its
# own action verb is a genuine second clause and does still escalate
# ("explain ... then implement it"), so mixed-intent requests keep reaching the
# hard-risk floor. Release/deploy/publish language is ungated and unaffected.
#
# Pattern note: bash ERE in [[ =~ ]] supports neither \b nor \s, so this file uses
# escaped literal spaces. The PowerShell twin carries the same alternation with
# unescaped spaces under (?i) and no \b, so both classifiers are unanchored
# substring matches and stay in step.
action_marker_applies() {
  local t="$1"

  # Informational frame: a question or documentation edit ABOUT the subject never
  # escalates on a topical marker, whatever verb it also contains. "doc" is
  # deliberately NOT a marker on its own -- it is a substring of "Docker" and
  # would suppress a real containerised contract change; "docs" and
  # "documentation" carry the same intent without that false hit. "rename" is a
  # work verb, not a frame marker.
  if [[ "$t" =~ (what\ is|what\ does|how\ to|how\ does|explain|describe|tell\ me\ about|syntax|lookup|typo|spelling|readme|docs|documentation|changelog|formatting) ]] \
     && ! [[ "$t" =~ (then|after\ that|finally|also|plus|and)\ (apply|applied|backport|deploy|deploying|ship|shipped|shipping|release|releasing|publish|published|push|upgrade|upgraded|perform|conduct|mitigate|remediate|implement|add|added|create|created|introduce|modify|change|changed|extend|expose|remove|delete|revert|roll\ out|roll\ back|update|fix|patch|migrate|write|document|rename|refactor) ]]; then
    return 1
  fi

  # Explicit work verbs. fix/patch/update are deliberately ABSENT here because
  # they are verb-ambiguous; they are handled by the rule below.
  if [[ "$t" =~ (apply|applied|applying|backport|deploy|deploying|ship|shipped|shipping|release|releasing|publish|published|push|upgrade|upgraded|perform|conduct|mitigate|remediate|implement|add|added|create|created|introduce|modify|change|changed|extend|expose|return|remove|delete|rename|write|revert|roll\ out|roll\ back|need\ to|required|must|should) ]]; then
    return 0
  fi

  # fix/patch/update are accepted only when the security phrase is the DIRECT
  # OBJECT ("fix the security patch"), not when they modify something else
  # ("fix a typo in the security patch README").
  if [[ "$t" =~ (fix|patch|update)s?\ (a|an|the|this|that|our)?\ (critical\ )?security\ (patch|fix|update|advisory|hotfix) ]]; then
    return 0
  fi

  return 1
}

detect_hard_l3() {
  local input_lower
  input_lower=$(echo "$1" | tr '[:upper:]' '[:lower:]')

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
  #      action_marker_applies() reads the request as work on that subject.
  local l3_core='(deploy|release|publish|tag candidate|make (this|it|that|everything)( [a-z]+)? (live|public)|make the [a-z]+ (live|public)|turn (this|it|that|everything) on|production deploy|hotfix prod|ship release|v[0-9]+\.[0-9]+)'
  if [[ "$input_lower" =~ $l3_core ]]; then
    return 0
  fi

  # Named CVE is unconditionally release-critical.
  if [[ "$input_lower" =~ cve-[0-9]{4}-[0-9]+ ]]; then
    return 0
  fi

  # Gated #594 additions: security-update and high-impact action markers.
  if [[ "$input_lower" =~ (security\ (patch|fix|update|advisory|hotfix|release)|critical\ security|high[ -]impact) ]] \
     && action_marker_applies "$input_lower"; then
    return 0
  fi

  # Bare "ship" (#345): a release verb on its own is release-critical, but when
  # a controlled-change (L2) trigger coexists, the L2 trigger claims the input.
  # This keeps "change the migration and ship it" at Level 2 while
  # "ship the new version to real users" reaches Level 3.
  local ship_re='\bship\b'
  if [[ "$input_lower" =~ $ship_re ]]; then
    if detect_hard_l2 "$input_lower"; then
      return 1
    fi
    return 0
  fi
  return 1
}

detect_hard_l2() {
  local input_lower
  input_lower=$(echo "$1" | tr '[:upper:]' '[:lower:]')

  # Schema, migration, alter table, drop, auth, session, jwt, credentials,
  # production database (#345: extended auth vocabulary and API-contract
  # synonyms: login, sign in/sign-in, signup, SSO, password; API response
  # format, API payload, API endpoint, bare endpoint).
  # #594: added public-contract/response synonyms, and qualified the former bare
  # `breaking` term with action context so a definitional mention such as
  # "what is a breaking change?" no longer matches. Canonical L2/L3 mapping:
  # workflows/route.md:89.
  # #594 (F-3): the `public (api|contract|interface|rest|response)` term is now
  # GATED by action_marker_applies(): a bare topical mention such as "explain
  # the public response format" must not escalate, so it fires only when the
  # request reads as work on the public contract.
  if [[ "$input_lower" =~ public\ (api|contract|interface|rest|response) ]] \
     && action_marker_applies "$input_lower"; then
    return 0
  fi

  if [[ "$input_lower" =~ (alter\ table|migration|migrate|drop\ table|create\ table|schema|database|production\ database|auth|login|sign[-\ ]?in|signup|sso|password|token|session|jwt|oauth|credentials|secret|api\ (contract|response\ format|payload|endpoint)|endpoint|(introduce|introduces|introducing|make|makes|making|create|creates|creating|cause|causes|causing|avoid|avoids|avoiding|ship|ships|shipping|publish|publishes|publishing|release|releases|releasing|update|updates|updating|convert|converts|converting)\ ([a-z]+\ ){0,3}breaking) ]]; then
    return 0
  fi
  return 1
}

detect_obvious_l0() {
  local input_lower
  input_lower=$(echo "$1" | tr '[:upper:]' '[:lower:]')
  
  # Conceptual question, syntax lookup, typo fix, formatting
  # #594 follow-up: "what does ..." is a conceptual question too (route.md:46), and
  # without it a definitional prompt that also trips an action frame falls to L1.
  if [[ "$input_lower" =~ (what\ is|what\ does|how\ does|explain|syntax|lookup|typo|fix\ typo|formatting|format\ this|where\ is|where\ do\ we) ]]; then
    if ! detect_hard_l2 "$input_lower" && ! detect_hard_l3 "$input_lower"; then
      return 0
    fi
  fi
  return 1
}

# Workflow recommendation is independent of risk classification and is always
# advisory. This preprocessing only scopes recommendation signals; the L0-L3
# safety classifiers above continue to read the raw prompt unchanged.
strip_quoted_spans() {
  local text="$1"
  local match prefix suffix
  local dq='"[^"]*"'
  local bt='`[^`]*`'
  # Single-quoted spans may touch punctuation; apostrophes inside contractions
  # such as don't are not opening quotes.
  local sq="(^|[^a-z0-9_])'[^']*'([^a-z0-9_]|$)"
  while [[ "$text" =~ $dq ]]; do
    match="${BASH_REMATCH[0]}"
    text="${text/"$match"/ }"
  done
  while [[ "$text" =~ $bt ]]; do
    match="${BASH_REMATCH[0]}"
    text="${text/"$match"/ }"
  done
  while [[ "$text" =~ $sq ]]; do
    match="${BASH_REMATCH[0]}"
    prefix="${BASH_REMATCH[1]}"
    suffix="${BASH_REMATCH[2]}"
    text="${text/"$match"/"${prefix} ${suffix}"}"
  done
  printf '%s' "$text"
}

# Clause separators: punctuation, clause coordinators, and coordinating
# conjunctions followed by an action verb. Both router twins use this list.
# The action verb stays in the following clause, not in the separator, so
# negation and informational suppression apply to the action itself.
CLAUSE_SEP_RE='[,;.!?]|[[:space:]]+(then|but|however|instead|after[[:space:]]+that|finally)[[:space:]]+|[[:space:]]+(and|plus|also)[[:space:]]+(apply|backport|deploy|tag[[:space:]]+candidate|ship|release|publish|push|commit|onboard|open|create|prepare|draft|write|make|handle|run|execute|fix|patch|update|implement|add|change|modify|remove|delete|rename|refactor|review|verify)([^a-z0-9_]|$)'
WORKFLOW_INFO_RE='(^|[^a-z0-9_])(what[[:space:]]+is|what[[:space:]]+does|what[[:space:]]+are|how[[:space:]]+does|how[[:space:]]+do|why[[:space:]]+does|why[[:space:]]+do|explain|explains|explained|explaining|describe|describes|described|describing|tell[[:space:]]+me[[:space:]]+about|definition|meaning|syntax|lookup|read|reads|reading|show[[:space:]]+me|list|lists|listing|view|views|viewing|compare|compares|compared|comparing|example|examples)([^a-z0-9_]|$)'

# Peel one clause and its following separator from the text. A coordinating
# conjunction followed by an action verb keeps only the conjunction in the
# preserved separator; the action verb moves into the following clause.
peel_clause() {
  local remaining="$1"
  local sep action suffix
  CLAUSE_HEAD=""
  CLAUSE_SEP=""
  CLAUSE_REST=""
  CLAUSE_ACTION_SEP=0
  if [[ "$remaining" =~ $CLAUSE_SEP_RE ]]; then
    sep="${BASH_REMATCH[0]}"
    CLAUSE_HEAD="${remaining%%"$sep"*}"
    if [[ -n "${BASH_REMATCH[2]:-}" && -n "${BASH_REMATCH[3]:-}" ]]; then
      action="${BASH_REMATCH[3]}"
      suffix="${BASH_REMATCH[4]:-}"
      CLAUSE_SEP="${sep%%"$action"*}"
      CLAUSE_REST="${action}${suffix}${remaining#*"$sep"}"
      CLAUSE_ACTION_SEP=1
    else
      CLAUSE_SEP="$sep"
      CLAUSE_REST="${remaining#*"$sep"}"
    fi
    return 0
  fi
  CLAUSE_HEAD="$remaining"
  return 1
}

strip_without_phrases() {
  local remaining="$1"
  local result=""
  local clause sep match
  local without_re='(^|[[:space:]])without[[:space:]].*$'
  while peel_clause "$remaining"; do
    clause="$CLAUSE_HEAD"
    sep="$CLAUSE_SEP"
    remaining="$CLAUSE_REST"
    if [[ "$clause" =~ $without_re ]]; then
      match="${BASH_REMATCH[0]}"
      clause="${clause%%"$match"*}"
    fi
    result="${result}${clause}${sep}"
  done
  if [[ "$remaining" =~ $without_re ]]; then
    match="${BASH_REMATCH[0]}"
    remaining="${remaining%%"$match"*}"
  fi
  result="${result}${remaining}"
  printf '%s' "$result"
}

clause_has_negation() {
  local clause="$1"
  local neg_re="(^|[^a-z0-9_])(do[[:space:]]+not|don't|doesn't|didn't|cannot|can't|never|avoid|skip|not)([^a-z0-9_]|\$)"
  [[ "$clause" =~ $neg_re ]]
}

strip_negated_clauses() {
  local remaining="$1"
  local result=""
  local clause sep action_sep drop scope=0
  while peel_clause "$remaining"; do
    clause="$CLAUSE_HEAD"
    sep="$CLAUSE_SEP"
    action_sep="$CLAUSE_ACTION_SEP"
    remaining="$CLAUSE_REST"
    drop=0
    if [[ "$scope" -eq 1 ]] || clause_has_negation "$clause"; then
      drop=1
    fi
    if [[ "$drop" -eq 0 ]]; then
      result="${result}${clause}"
    fi
    result="${result}${sep}"
    if [[ "$drop" -eq 1 && "$action_sep" -eq 1 ]]; then
      scope=1
    else
      scope=0
    fi
  done
  if [[ "$scope" -eq 0 ]] && ! clause_has_negation "$remaining"; then
    result="${result}${remaining}"
  fi
  printf '%s' "$result"
}

suppress_informational_clause() {
  local clause="$1"
  local match
  local release_ref_re='(^|[^a-z0-9_])release[[:space:]]+(notes?|process|history|documentation|docs|policy|references?|management|cycle|plan)([^a-z0-9_]|$)'
  local release_notes_re='(^|[^a-z0-9_])release[[:space:]]+notes?([^a-z0-9_]|$)'
  local release_artifact_re='(^|[^a-z0-9_])(draft|drafts|drafted|drafting|write|writes|wrote|writing|prepare|prepares|prepared|preparing|update|updates|updated|updating|edit|edits|edited|editing|revise|revises|revised|revising|create|creates|created|creating|generate|generates|generated|generating|make|makes|made|making)([^a-z0-9_]|$)'
  local release_explicit_re='(^|[^a-z0-9_])(deploy|deploys|deployed|deploying|publish|publishes|published|publishing|ship|ships|shipped|shipping|cut|cuts|cutting|perform|performs|performed|performing)([^a-z0-9_]|$)'
  local release_action_re='(^|[^a-z0-9_])(draft|write|prepare|create|generate|update|make|cut|do|perform|ship|deploy|publish)([^a-z0-9_]|$)'
  if [[ "$clause" =~ $release_ref_re ]]; then
    if [[ "$clause" =~ $release_notes_re ]] && [[ "$clause" =~ $release_artifact_re ]] && ! [[ "$clause" =~ $release_explicit_re ]]; then
      return
    fi
    if ! [[ "$clause" =~ $release_action_re ]]; then
      # Preserve any action prefix before the informational release reference.
      if [[ "$clause" =~ $release_ref_re ]]; then
        match="${BASH_REMATCH[0]}"
      fi
      printf '%s' "${clause%%"$match"*}"
      return
    fi
  fi
  if [[ "$clause" =~ $WORKFLOW_INFO_RE ]]; then
    match="${BASH_REMATCH[0]}"
    printf '%s' "${clause%%"$match"*}"
    return
  fi
  printf '%s' "$clause"
}

suppress_informational_references() {
  local remaining="$1"
  local result=""
  local clause sep action_sep suppressed
  local in_scope=0 is_howto_info=0 next_scope
  while peel_clause "$remaining"; do
    clause="$CLAUSE_HEAD"
    sep="$CLAUSE_SEP"
    action_sep="$CLAUSE_ACTION_SEP"
    remaining="$CLAUSE_REST"
    is_howto_info=0
    if [[ "$clause" =~ $WORKFLOW_INFO_RE ]] && [[ "$clause" =~ how[[:space:]]+to ]]; then
      is_howto_info=1
    fi
    if [[ "$in_scope" -eq 0 ]]; then
      suppressed=$(suppress_informational_clause "$clause")
      result="${result}${suppressed}"
    fi
    result="${result}${sep}"
    next_scope=0
    if [[ "$action_sep" -eq 1 ]]; then
      if [[ "$in_scope" -eq 1 || "$is_howto_info" -eq 1 ]]; then
        next_scope=1
      fi
    fi
    in_scope=$next_scope
  done
  if [[ "$in_scope" -eq 0 ]]; then
    suppressed=$(suppress_informational_clause "$remaining")
    result="${result}${suppressed}"
  fi
  printf '%s' "$result"
}

workflow_signal_text() {
  local text
  text=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  text="${text//$'\r'/}"
  text="${text//$'\n'/;}"
  text=$(strip_quoted_spans "$text")
  text=$(strip_without_phrases "$text")
  text=$(strip_negated_clauses "$text")
  text=$(suppress_informational_references "$text")
  printf '%s' "$text"
}

# Deterministic workflow recommendation precedence:
#   ship > debug > test > pr-creation > review > plan > checkpoint > commit >
#   onboard > auto > fix > route
# Quoted spans, without modifiers, scoped negations, and informational
# references are resolved per clause before recommendation precedence. These
# rules are fixture-scoped pattern rules, not general natural-language understanding.
detect_workflow() {
  local input_lower
  input_lower=$(workflow_signal_text "$1")
  if [[ ! "$input_lower" =~ [^[:space:]] ]]; then
    echo "pk:route"
    return
  fi

  local ship_re='(^|[^a-z0-9_])(deploy|deploys|deploying|deployed|release|releases|publish|publishes|published|publishing|tag[[:space:]]+candidate|ship|ships|shipped|make[[:space:]]+this[[:space:]]+live)([^a-z0-9_]|$)'
  local debug_re='(^|[^a-z0-9_])(debug|debugs|debugging|debugged|error|errors|crash|crashes|crashed|stack[[:space:]]+trace|traceback|failing|failure|failures|regression|regressions|exception|exceptions|investigate|investigates|investigating)([^a-z0-9_]|$)'
  local test_re='(^|[^a-z0-9_])(test|tests|testing|tested|coverage|assert|asserts|assertion|assertions|fixture|fixtures|spec[[:space:]]+test|spec[[:space:]]+tests)([^a-z0-9_]|$)'
  local pr_literal_re='(^|[^a-z0-9_])pk:pr([^a-z0-9_]|$)'
  local pr_create_re='(^|[^a-z0-9_])(open|create|prepare|draft|write|make|raise|submit)[[:space:]]+((a|an|the|this|that|my|our|new)[[:space:]]+)?(draft[[:space:]]+)?(pr|pull[[:space:]]+request)([^a-z0-9_]|$)'
  local review_re='(^|[^a-z0-9_])(review|reviews|reviewing|reviewed|diff|diffs|audit|audits|auditing|audited|code[[:space:]]+smell|code[[:space:]]+smells)([^a-z0-9_]|$)'
  local plan_re='(^|[^a-z0-9_])(plan|plans|planning|planned|rfc|rfcs|architect|architecture|architectural|spec|specs|proposal|proposals)([^a-z0-9_]|$)'
  local checkpoint_re='(^|[^a-z0-9_])(checkpoint|checkpoints|compact|compaction|sync[[:space:]]+state)([^a-z0-9_]|$)'
  local commit_re='(^|[^a-z0-9_])(pk:commit|commit|commits|committed|committing)([^a-z0-9_]|$)'
  local onboard_re='(^|[^a-z0-9_])(pk:onboard|onboard|onboards|onboarded|onboarding|(repo|repository|project|brownfield|greenfield)[[:space:]]+intake)([^a-z0-9_]|$)'
  local auto_literal_re='(^|[^a-z0-9_])pk:auto([^a-z0-9_]|$)'
  local auto_natural_re='(^|[^a-z0-9_])(end[[:space:]]+to[[:space:]]+end|end-to-end|hands-off|hands[[:space:]]+off|unattended|autonomous|leave[[:space:]]+it[[:space:]]+in[[:space:]]+automation|run[[:space:]]+everything)([^a-z0-9_]|$)'
  local fix_re='(^|[^a-z0-9_])(fix|fixes|fixed|fixing|patch|patches|patching|typo|typos|correct|corrects|correcting|repair|repairs|repairing)([^a-z0-9_]|$)'

  if [[ "$input_lower" =~ $ship_re ]]; then
    echo "pk:ship"
  elif [[ "$input_lower" =~ $debug_re ]]; then
    echo "pk:debug"
  elif [[ "$input_lower" =~ $test_re ]]; then
    echo "pk:test"
  elif [[ "$input_lower" =~ $pr_literal_re ]] || [[ "$input_lower" =~ $pr_create_re ]]; then
    echo "pk:pr"
  elif [[ "$input_lower" =~ $review_re ]]; then
    echo "pk:review"
  elif [[ "$input_lower" =~ $plan_re ]]; then
    echo "pk:plan"
  elif [[ "$input_lower" =~ $checkpoint_re ]]; then
    echo "pk:checkpoint"
  elif [[ "$input_lower" =~ $commit_re ]]; then
    echo "pk:commit"
  elif [[ "$input_lower" =~ $onboard_re ]]; then
    echo "pk:onboard"
  elif [[ "$input_lower" =~ $auto_literal_re ]] || [[ "$input_lower" =~ $auto_natural_re ]]; then
    echo "pk:auto"
  elif [[ "$input_lower" =~ $fix_re ]]; then
    echo "pk:fix"
  else
    echo "pk:route"
  fi
}

# ------------------------------------------------------------------------------
# 2. Deterministic Offline Router
# ------------------------------------------------------------------------------

emit_deterministic_route() {
  local prompt="$1"
  local reason_suffix="${2:-Deterministic offline policy classification}"
  local workflow banner
  workflow=$(detect_workflow "$prompt")

  if detect_hard_l3 "$prompt"; then
    banner="[PromptKit OS: Level 3 (Release-Critical) — ${reason_suffix}. Full evaluation required.]"
  elif detect_hard_l2 "$prompt"; then
    banner="[PromptKit OS: Level 2 (Controlled) — ${reason_suffix}. Task Record required.]"
  elif detect_obvious_l0 "$prompt"; then
    banner="[PromptKit OS: Level 0 (Direct) — ${reason_suffix}. Zero overhead.]"
  else
    banner="[PromptKit OS: Level 1 (Standard) — ${reason_suffix}. No Task Record required.]"
  fi

  echo "$banner"
  echo "Recommended Workflow: ${workflow}"
  if workflow_is_user_only "$workflow"; then
    echo "$USER_ONLY_INVOCATION_LINE"
  fi
}

# ------------------------------------------------------------------------------
# 3. Routing
# ------------------------------------------------------------------------------

# --offline forces deterministic routing; the default path routes identically
# because classification is already fully local and deterministic.
if [[ "$OFFLINE" -eq 1 ]]; then
  emit_deterministic_route "$PROMPT_INPUT" "Forced offline deterministic routing"
  exit 0
fi

emit_deterministic_route "$PROMPT_INPUT"
exit 0
