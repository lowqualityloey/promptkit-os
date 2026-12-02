#!/usr/bin/env bash
# PromptKit OS - thin forwarder for the opt-in consumer enforcement hook pack.
#
# This script defines no install logic. scripts/install-enforcement-hook.mjs is
# the single implementation; this forwarder exists so the Bash front door and
# the PowerShell front door cannot drift (T1 invariant I5).
#
# Nothing calls this by default. init.sh, init.ps1 and the npm courier never
# install the hook (T1 invariant I3).

set -uo pipefail

SCRIPT_DIR="$(builtin cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MODULE="$SCRIPT_DIR/install-enforcement-hook.mjs"

if ! command -v node >/dev/null 2>&1; then
    printf '%s\n' "install-enforcement-hook: node is required but was not found on PATH" >&2
    exit 2
fi

if [ ! -f "$MODULE" ]; then
    printf '%s\n' "install-enforcement-hook: missing module $MODULE" >&2
    exit 2
fi

exec node "$MODULE" "$@"
