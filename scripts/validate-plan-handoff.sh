#!/usr/bin/env bash
# validate-plan-handoff.sh - verify a digest-backed approved-plan handoff (#900).
#
# Usage:
#   bash scripts/validate-plan-handoff.sh --root PATH --plan RELPATH \
#     --sha256 HEX --bytes N [--inline-bytes M] \
#     [--approver NAME --approval-event TEXT]
#   bash scripts/validate-plan-handoff.sh --root PATH --plan RELPATH --legacy
#
# Exit codes:
#   0  plan handoff VALID (intact), or LEGACY-UNVERIFIED advisory with --legacy
#   1  handoff BLOCKED (missing, digest/byte mismatch, truncated inline copy,
#      unsafe path, symlink escape, or incomplete approval identity)
#   2  usage, input, unreadable file, or no digest tooling
#
# Read-only: this script never writes, approves, or rewrites a plan.
# A digest proves exact content identity, not authorization by itself:
# authorization comes from the recorded approver + approval event, which the
# validator requires (unless --legacy) but cannot itself confer.
set -u

export LC_ALL=C

ROOT_ARG="."
PLAN_ARG=""
SHA_ARG=""
BYTES_ARG=""
INLINE_BYTES_ARG=""
APPROVER_ARG=""
APPROVAL_EVENT_ARG=""
LEGACY_MODE=0

usage() {
  cat <<'EOF'
Usage: validate-plan-handoff.sh --root PATH --plan RELPATH --sha256 HEX --bytes N [options]

  --root PATH          Repository root (default: current directory).
  --plan RELPATH       Repository-relative plan path (e.g. docs/specs/2026-12-08-spec-foo.md).
  --sha256 HEX         Expected SHA-256 of the approved plan bytes (64 hex chars).
  --bytes N            Expected approved plan byte length (non-negative integer).
  --inline-bytes M     Byte length of the inline handoff copy, when one is supplied.
                       A value below --bytes is BLOCKED as a truncated handoff.
  --approver NAME      Human or role that approved the plan (required unless --legacy).
  --approval-event TEXT  Approval record reference (required unless --legacy).
  --legacy             Historical plan without a recorded digest. Emits
                       LEGACY-UNVERIFIED (advisory, exit 0); never VALID.
  --help               Show this help.

Exit codes: 0 valid or legacy-unverified, 1 blocked, 2 usage/input error.
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --root) [[ $# -lt 2 ]] && { echo "ERROR: --root requires a value" >&2; exit 2; }; ROOT_ARG="$2"; shift 2 ;;
    --plan) [[ $# -lt 2 ]] && { echo "ERROR: --plan requires a value" >&2; exit 2; }; PLAN_ARG="$2"; shift 2 ;;
    --sha256) [[ $# -lt 2 ]] && { echo "ERROR: --sha256 requires a value" >&2; exit 2; }; SHA_ARG="$2"; shift 2 ;;
    --bytes) [[ $# -lt 2 ]] && { echo "ERROR: --bytes requires a value" >&2; exit 2; }; BYTES_ARG="$2"; shift 2 ;;
    --inline-bytes) [[ $# -lt 2 ]] && { echo "ERROR: --inline-bytes requires a value" >&2; exit 2; }; INLINE_BYTES_ARG="$2"; shift 2 ;;
    --approver) [[ $# -lt 2 ]] && { echo "ERROR: --approver requires a value" >&2; exit 2; }; APPROVER_ARG="$2"; shift 2 ;;
    --approval-event) [[ $# -lt 2 ]] && { echo "ERROR: --approval-event requires a value" >&2; exit 2; }; APPROVAL_EVENT_ARG="$2"; shift 2 ;;
    --legacy) LEGACY_MODE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

blocked() {
  printf 'PLAN-HANDOFF|BLOCKED|plan=%s|reason=%s|remediation=%s\n' "$1" "$2" "$3"
  exit 1
}

if [[ ! -d "$ROOT_ARG" ]]; then
  printf 'ERROR: root not found: %s\n' "$ROOT_ARG" >&2
  exit 2
fi
ROOT_ABS="$(cd "$ROOT_ARG" && pwd -P)"

if [[ -z "$PLAN_ARG" ]]; then
  echo "ERROR: --plan is required" >&2
  exit 2
fi

# --- Safe repo-relative path validation (reject .. traversal, absolute paths) ---
case "$PLAN_ARG" in
  ""|"."|".."|"../"*|*"../"*".."*|"/"*|"\\"*|*"\\"*) blocked "$PLAN_ARG" "unsafe-path" "record a repo-relative path with no .. segments, no leading slash, and no backslashes" ;;
esac
if [[ "$PLAN_ARG" == *".."* ]]; then
  # Reject any dot-dot segment (covers a/../b, trailing /.., embedded ..).
  _old_ifs="$IFS"; IFS='/'; _parts="$PLAN_ARG"; unset _seg
  for _seg in $_parts; do
    if [[ "$_seg" == ".." ]]; then IFS="$_old_ifs"; blocked "$PLAN_ARG" "unsafe-path" "record a repo-relative path with no .. segments, no leading slash, and no backslashes"; fi
  done
  IFS="$_old_ifs"
fi
case "$PLAN_ARG" in
  [A-Za-z]:[/\\]*|\\\\*) blocked "$PLAN_ARG" "unsafe-path" "record a repo-relative path with no .. segments, no leading slash, and no backslashes" ;;
esac

CAND="$ROOT_ABS/$PLAN_ARG"
case "$CAND" in
  "$ROOT_ABS"/*) ;;
  *) blocked "$PLAN_ARG" "unsafe-path" "record a path that resolves inside the repository root" ;;
esac

# --- Symlink escape: the resolved file must stay inside the root ---
# Runs before --legacy so a historical path that escapes via a symlink is
# BLOCKED, never LEGACY-UNVERIFIED. Fails closed when resolution fails.
REAL_CAND=""
if command -v realpath >/dev/null 2>&1; then
  REAL_CAND="$(realpath -m "$CAND" 2>/dev/null || true)"
elif command -v readlink >/dev/null 2>&1; then
  REAL_CAND="$(readlink -f "$CAND" 2>/dev/null || true)"
elif command -v python3 >/dev/null 2>&1; then
  REAL_CAND="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$CAND" 2>/dev/null || true)"
fi
if [[ -z "$REAL_CAND" ]]; then
  blocked "$PLAN_ARG" "symlink-escape" "cannot resolve the plan path to a canonical location; record a plan_path that resolves inside the repository root"
fi
case "$REAL_CAND" in
  "$ROOT_ABS"/*) ;;
  *) blocked "$PLAN_ARG" "symlink-escape" "record a plan_path that resolves inside the repository root; the current path escapes via a symlink" ;;
esac

# --- Legacy historical plans: readable, never silently upgraded ---
if (( LEGACY_MODE == 1 )); then
  if [[ -n "$SHA_ARG" || -n "$BYTES_ARG" ]]; then
    echo "ERROR: --legacy takes no --sha256/--bytes; record a fresh approval instead" >&2
    exit 2
  fi
  if [[ ! -f "$CAND" ]]; then
    blocked "$PLAN_ARG" "missing-file" "restore the historical plan file or record a new approved plan"
  fi
  printf 'PLAN-HANDOFF|LEGACY-UNVERIFIED|plan=%s|note=%s\n' "$PLAN_ARG" "historical plan without a recorded digest; readable but never execution authority — record a fresh (plan_path, plan_sha256, plan_bytes, approver, approval_event) approval before executing Level 2/3 work"
  exit 0
fi

# --- Approval identity completeness (digest alone is not authorization) ---
if [[ -z "$SHA_ARG" || -z "$BYTES_ARG" ]]; then
  blocked "$PLAN_ARG" "incomplete-identity" "record plan_path, plan_sha256, plan_bytes, approver, and approval_event together; a digest without the full identity cannot authorize execution"
fi
if [[ "$APPROVER_ARG" =~ ^[[:space:]]*$ || "$APPROVAL_EVENT_ARG" =~ ^[[:space:]]*$ ]]; then
  blocked "$PLAN_ARG" "incomplete-identity" "record the approver and approval event alongside plan_path, plan_sha256, and plan_bytes; a digest proves content identity, not authorization by itself"
fi
case "$SHA_ARG" in
  *[^0-9a-fA-F]*|"") blocked "$PLAN_ARG" "bad-digest" "record the SHA-256 hex (64 chars, case-insensitive input; canonical output is lowercase) of the exact approved bytes" ;;
esac
if [[ "${#SHA_ARG}" -ne 64 ]]; then
  blocked "$PLAN_ARG" "bad-digest" "record the SHA-256 hex (64 chars, case-insensitive input; canonical output is lowercase) of the exact approved bytes"
fi
case "$BYTES_ARG" in
  ""|*[!0-9]*) blocked "$PLAN_ARG" "bad-bytes" "record the approved plan byte length as a non-negative integer" ;;
esac
if [[ -n "$INLINE_BYTES_ARG" ]]; then
  case "$INLINE_BYTES_ARG" in
    ""|*[!0-9]*) blocked "$PLAN_ARG" "bad-inline-bytes" "pass --inline-bytes as the byte length of the supplied inline copy" ;;
  esac
  if (( INLINE_BYTES_ARG < BYTES_ARG )); then
    blocked "$PLAN_ARG" "truncated-inline" "re-send the handoff with the recorded plan_path and digest and read the file from disk instead of relying on the inline copy (inline $INLINE_BYTES_ARG < approved $BYTES_ARG bytes)"
  fi
fi

if [[ ! -e "$CAND" ]]; then
  blocked "$PLAN_ARG" "missing-file" "restore the approved plan at the recorded path or record a new approval; never execute from an inline copy alone"
fi
if [[ ! -f "$CAND" ]]; then
  blocked "$PLAN_ARG" "not-a-file" "record a plan_path that names a regular file inside the repository"
fi

# --- Byte length check (catches truncation/append before hashing) ---
ACTUAL_BYTES=""
if command -v wc >/dev/null 2>&1; then
  ACTUAL_BYTES="$(wc -c < "$CAND" 2>/dev/null | tr -d ' ' || true)"
fi
if [[ -z "$ACTUAL_BYTES" ]]; then
  echo "ERROR: cannot measure plan bytes (wc unavailable)" >&2
  exit 2
fi
if [[ "$ACTUAL_BYTES" != "$BYTES_ARG" ]]; then
  if (( ACTUAL_BYTES < BYTES_ARG )); then
    blocked "$PLAN_ARG" "byte-mismatch" "the plan file is shorter than approved ($ACTUAL_BYTES < $BYTES_ARG bytes); re-fetch the approved bytes or record a new approval — never execute a truncated plan"
  else
    blocked "$PLAN_ARG" "byte-mismatch" "the plan file changed after approval ($ACTUAL_BYTES != $BYTES_ARG bytes); record a new approval for the edited plan before executing"
  fi
fi

# --- Digest check (read-only; never rewrites or auto-approves) ---
ACTUAL_SHA=""
if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL_SHA="$(sha256sum "$CAND" 2>/dev/null | awk '{print $1}' || true)"
elif command -v shasum >/dev/null 2>&1; then
  ACTUAL_SHA="$(shasum -a 256 "$CAND" 2>/dev/null | awk '{print $1}' || true)"
elif command -v python3 >/dev/null 2>&1; then
  ACTUAL_SHA="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$CAND" 2>/dev/null || true)"
elif command -v node >/dev/null 2>&1; then
  ACTUAL_SHA="$(node -e 'const{createHash}=require("crypto");const{readFileSync}=require("fs");process.stdout.write(createHash("sha256").update(readFileSync(process.argv[1])).digest("hex"))' "$CAND" 2>/dev/null || true)"
fi
if [[ -z "$ACTUAL_SHA" ]]; then
  echo "ERROR: no SHA-256 tool available (need sha256sum, shasum, python3, or node)" >&2
  exit 2
fi

_lower_expected="$(printf '%s' "$SHA_ARG" | tr 'A-F' 'a-f')"
_lower_actual="$(printf '%s' "$ACTUAL_SHA" | tr 'A-F' 'a-f')"
if [[ "$_lower_actual" != "$_lower_expected" ]]; then
  blocked "$PLAN_ARG" "digest-mismatch" "the plan file differs from the approved bytes (sha256 mismatch); record a new approval for the edited plan before executing"
fi

printf 'PLAN-HANDOFF|VALID|plan=%s|sha256=%s|bytes=%s|approver=%s\n' "$PLAN_ARG" "$_lower_actual" "$ACTUAL_BYTES" "$APPROVER_ARG"
exit 0
