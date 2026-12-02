#!/usr/bin/env bash
# PromptKit OS - workflow invocation-class validator (thin forwarder).
#
# The implementation lives in scripts/validate-workflow-invocation.mjs so the Bash
# and PowerShell front doors cannot drift apart. This script only guards the runtime
# and hands the process over; it defines no validation logic.
#
# Exit codes are the module's contract: 0 pass, 1 drift, 2 error. A missing node is
# an error, so it exits 2 rather than silently passing.

set -uo pipefail

SCRIPT_DIR="$(builtin cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MODULE="$SCRIPT_DIR/validate-workflow-invocation.mjs"

if ! command -v node >/dev/null 2>&1; then
    printf '%s\n' 'validate-workflow-invocation: node is required but was not found on PATH' >&2
    exit 2
fi

if [[ ! -f "$MODULE" ]]; then
    printf '%s\n' "validate-workflow-invocation: missing module $MODULE" >&2
    exit 2
fi

exec node "$MODULE" "$@"
