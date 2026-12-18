#!/usr/bin/env bash
# Classify changed repository paths for PromptKit OS CI into two top-level lanes
# (docs | full) plus targeted governance flags for docs/tasks/**, docs/STATE.md,
# and docs/releases/*.json, and resolve an event-appropriate authorization baseline.
#
# Authorization assurance tiers emitted via auth_baseline + baseline_mode:
#   - baseline_mode=exact (auth_baseline=<resolved base SHA>):
#       Used for pull_request and push with a reachable non-zero before SHA.
#       Audits differential authorization across the complete identified change range.
#   - baseline_mode=fallback with non-empty auth_baseline (<HEAD~1>):
#       Used for schedule, workflow_dispatch, or zero/empty push when HEAD~1 exists.
#       Audits differential authorization across the latest commit (HEAD~1..HEAD) only.
#   - baseline_mode=fallback with empty auth_baseline (structural-only fallback):
#       Used for shallow/single-commit fallback where HEAD~1 is unavailable.
#       Enforces strict structural invariants repo-wide with no differential auth check.
#
# Optional release manifest deletion policy:
#   docs/releases/*.json is an optional active release manifest (historical
#   docs/releases/*.md dossiers are governed separately by validate-release-records).
#   Removing the final .json manifest sets gov_release_manifest=true and
#   release_manifest_present=false so CI skips live manifest validation cleanly,
#   while any existing or malformed docs/releases/*.json sets
#   release_manifest_present=true so live validation always runs and fails closed.
#
# Usage:
#   bash scripts/classify-ci-changes.sh [--root PATH] [--event EVENT] \
#     [--base REF] [--head REF] [--github-output PATH]
#
# Exit codes:
#   0  classification succeeded
#   1  empty diff between two resolved endpoints (refuses to guess)
#   2  usage error, unrecognized event, or unavailable required baseline

set -euo pipefail

ROOT="."
EVENT_NAME="${GITHUB_EVENT_NAME:-}"
BASE_SHA="${BASE_SHA:-}"
BEFORE_SHA="${BEFORE_SHA:-}"
HEAD_SHA="${HEAD_SHA:-HEAD}"
GITHUB_OUTPUT_FILE=""

usage() {
  cat <<'EOF'
Usage: classify-ci-changes.sh [--root PATH] [--event EVENT] [--base REF] [--head REF] [--github-output PATH]
EOF
}

die_usage() {
  printf 'CI_CLASSIFIER|ERROR|%s\n' "$1" >&2
  exit 2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --root)
      [ "$#" -ge 2 ] || die_usage "--root requires a path"
      ROOT="$2"
      shift 2
      ;;
    --event)
      [ "$#" -ge 2 ] || die_usage "--event requires a value"
      EVENT_NAME="$2"
      shift 2
      ;;
    --base)
      [ "$#" -ge 2 ] || die_usage "--base requires a git ref"
      BASE_SHA="$2"
      BEFORE_SHA="$2"
      shift 2
      ;;
    --head)
      [ "$#" -ge 2 ] || die_usage "--head requires a git ref"
      HEAD_SHA="$2"
      shift 2
      ;;
    --github-output)
      [ "$#" -ge 2 ] || die_usage "--github-output requires a file path"
      GITHUB_OUTPUT_FILE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die_usage "Unknown argument: $1"
      ;;
  esac
done

[ -n "$EVENT_NAME" ] || die_usage "Event name is required (--event or GITHUB_EVENT_NAME)."
git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 || die_usage "Not a git repository: $ROOT"

has_release_manifest_json() {
  local dir="$1/docs/releases"
  [ -d "$dir" ] || return 1
  local entry
  for entry in "$dir"/*.json; do
    if [ -f "$entry" ] || [ -L "$entry" ]; then
      return 0
    fi
  done
  return 1
}

release_manifest_present="false"
if has_release_manifest_json "$ROOT"; then
  release_manifest_present="true"
fi

is_bool() {
  [ "$1" = "true" ] || [ "$1" = "false" ]
}

validate_and_emit_outputs() {
  local out_lane="$1"
  local out_exec="$2"
  local out_state="$3"
  local out_manifest="$4"
  local out_manifest_present="$5"
  local out_baseline="$6"
  local out_mode="$7"

  case "$out_lane" in
    docs|full) ;;
    *) die_usage "Invalid classified lane '$out_lane'." ;;
  esac
  is_bool "$out_exec" || die_usage "Invalid gov_exec_control output '$out_exec'."
  is_bool "$out_state" || die_usage "Invalid gov_state output '$out_state'."
  is_bool "$out_manifest" || die_usage "Invalid gov_release_manifest output '$out_manifest'."
  is_bool "$out_manifest_present" || die_usage "Invalid release_manifest_present output '$out_manifest_present'."
  case "$out_mode" in
    exact)
      [ -n "$out_baseline" ] || die_usage "Exact baseline mode requires a resolved non-empty auth_baseline."
      ;;
    fallback)
      ;;
    *)
      die_usage "Invalid baseline_mode output '$out_mode'."
      ;;
  esac

  local payload
  payload=$(cat <<EOF
lane=$out_lane
gov_exec_control=$out_exec
gov_state=$out_state
gov_release_manifest=$out_manifest
release_manifest_present=$out_manifest_present
auth_baseline=$out_baseline
baseline_mode=$out_mode
EOF
)
  printf '%s\n' "$payload"
  if [ -n "$GITHUB_OUTPUT_FILE" ]; then
    printf '%s\n' "$payload" >> "$GITHUB_OUTPUT_FILE"
  fi
}

resolve_fallback_parent() {
  if git -C "$ROOT" rev-parse --verify --quiet "${HEAD_SHA}^{commit}" >/dev/null 2>&1 \
     && git -C "$ROOT" rev-parse --verify --quiet "${HEAD_SHA}~1^{commit}" >/dev/null 2>&1; then
    git -C "$ROOT" rev-parse --verify "${HEAD_SHA}~1^{commit}"
  fi
}

zero_sha="0000000000000000000000000000000000000000"
base=""
head=""
fallback_reason=""

case "$EVENT_NAME" in
  pull_request)
    base="$BASE_SHA"
    head="${HEAD_SHA:-HEAD}"
    [ -n "$base" ] || die_usage "Unavailable pull_request base SHA; fetch base ref and re-run."
    [ "$base" != "$zero_sha" ] || die_usage "Invalid all-zero base SHA on pull_request event."
    ;;
  push)
    base="$BEFORE_SHA"
    head="${HEAD_SHA:-HEAD}"
    if [ -z "$base" ] || [ "$base" = "$zero_sha" ]; then
      fallback_reason="No usable push before SHA; defaulting to conservative full lane."
    fi
    ;;
  schedule|workflow_dispatch)
    head="${HEAD_SHA:-HEAD}"
    fallback_reason="Scheduled or manual ($EVENT_NAME) run: conservative full lane."
    ;;
  *)
    die_usage "Unrecognised event '$EVENT_NAME'; refusing to guess a lane."
    ;;
esac

if [ -n "$fallback_reason" ]; then
  fallback_baseline="$(resolve_fallback_parent || true)"
  validate_and_emit_outputs "full" "true" "true" "true" "$release_manifest_present" "$fallback_baseline" "fallback"
  printf '%s\n' "$fallback_reason" >&2
  exit 0
fi

resolved_base="$(git -C "$ROOT" rev-parse --verify --quiet "${base}^{commit}" || true)"
[ -n "$resolved_base" ] || die_usage "Comparison baseline '$base' is unavailable or shallow; fetch full history before classifying."

resolved_head="$(git -C "$ROOT" rev-parse --verify --quiet "${head}^{commit}" || true)"
[ -n "$resolved_head" ] || die_usage "Head revision '$head' is unavailable."

diff_tmp="$(mktemp)" || die_usage "Failed to allocate temporary file for git diff."
trap 'rm -f "$diff_tmp"' EXIT

if ! git -C "$ROOT" diff --name-only -z --no-renames --no-ext-diff "$resolved_base" "$resolved_head" > "$diff_tmp"; then
  die_usage "Failed to compute diff between $resolved_base and $resolved_head."
fi
if [ ! -s "$diff_tmp" ]; then
  printf 'CI_CLASSIFIER|ERROR|Empty diff between %s and %s; refusing to guess a lane.\n' "$resolved_base" "$resolved_head" >&2
  exit 1
fi

lane="docs"
gov_exec_control="false"
gov_state="false"
gov_release_manifest="false"
saw_path=0

while IFS= read -r -d '' raw_path; do
  [ -n "$raw_path" ] || continue
  saw_path=1
  norm_path="${raw_path//\\//}"
  case "$norm_path" in
    docs/tasks/*)
      gov_exec_control="true"
      continue
      ;;
    docs/STATE.md)
      gov_exec_control="true"
      gov_state="true"
      continue
      ;;
    docs/releases/*.json)
      gov_release_manifest="true"
      continue
      ;;
    templates/*|workflows/*|protocols/*|examples/*|package/*|.github/*|scripts/tests/*|PROMPTKIT.md)
      lane="full"
      continue
      ;;
    *.md|docs/*)
      continue
      ;;
    benchmarks/runs/*)
      continue
      ;;
    benchmarks/*/*)
      lane="full"
      continue
      ;;
    benchmarks/*.tsv|benchmarks/*.diff|benchmarks/*.txt|benchmarks/*.json|benchmarks/*.log)
      continue
      ;;
    *)
      lane="full"
      continue
      ;;
  esac
done < "$diff_tmp"

if [ "$saw_path" -eq 0 ]; then
  printf 'CI_CLASSIFIER|ERROR|Empty diff between %s and %s; refusing to guess a lane.\n' "$resolved_base" "$resolved_head" >&2
  exit 1
fi

validate_and_emit_outputs "$lane" "$gov_exec_control" "$gov_state" "$gov_release_manifest" "$release_manifest_present" "$resolved_base" "exact"
