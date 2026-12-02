#!/usr/bin/env bash
# Thin forwarder for the opt-in PromptKit OS host invocation-adapter installer.
#
# This script defines no install logic. scripts/install-invocation-adapters.mjs is
# the single implementation; this forwarder exists so the Bash front door and the
# PowerShell front door cannot drift (T1 invariant I5).
#
# Nothing calls this by default. init.sh, init.ps1 and the npm courier never install
# an invocation adapter (T1 invariant I3).
set -uo pipefail

SCRIPT_DIR="$(builtin cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MODULE="$SCRIPT_DIR/install-invocation-adapters.mjs"

if ! command -v node >/dev/null 2>&1; then
  printf '%s\n' 'install-invocation-adapters: node is required but was not found on PATH' >&2
  exit 2
fi

if [[ ! -f "$MODULE" ]]; then
  printf '%s\n' "install-invocation-adapters: missing module $MODULE" >&2
  exit 2
fi

exec node "$MODULE" "$@"
