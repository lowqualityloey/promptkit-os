#!/usr/bin/env bash
# PromptKit OS - consumer enforcement entry point (thin forwarder).
#
# The implementation lives in scripts/check-consumer-enforcement.mjs so the Bash
# and PowerShell front doors cannot drift apart. This script only guards the
# runtime and hands the process over; it defines no check logic.
#
# Exit codes are the module's contract: 0 pass, 1 violation, 2 error. A missing
# node is an error, so it exits 2 rather than silently passing.

set -uo pipefail

SCRIPT_DIR="$(builtin cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MODULE="$SCRIPT_DIR/check-consumer-enforcement.mjs"

if ! command -v node >/dev/null 2>&1; then
    printf '%s\n' 'check-consumer-enforcement: node is required but was not found on PATH' >&2
    exit 2
fi

if [[ ! -f "$MODULE" ]]; then
    printf '%s\n' "check-consumer-enforcement: missing module $MODULE" >&2
    exit 2
fi

exec node "$MODULE" "$@"
