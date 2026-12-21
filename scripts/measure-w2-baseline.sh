#!/usr/bin/env bash
# W2.1a offline real-world baseline measurement forwarder.
#
# Usage:
#   measure-w2-baseline.sh <corpus|lifecycle|read-chain|session> [options]
#
# Thin forwarder. The implementation lives in scripts/measure-w2-baseline.mjs,
# which the PowerShell twin (scripts/measure-w2-baseline.ps1) invokes as well.
# One implementation keeps Bash and PowerShell output identical by construction.
# Offline only: no network, model, GitHub API, or credentials are used.

set -uo pipefail

SCRIPT_DIR="$(builtin cd -- "$(dirname -- "$0")" && pwd -P)"
ENGINE="$SCRIPT_DIR/measure-w2-baseline.mjs"

if ! command -v node >/dev/null 2>&1; then
    echo "measure-w2-baseline: node is required but was not found on PATH" >&2
    exit 2
fi

if [ ! -f "$ENGINE" ]; then
    echo "measure-w2-baseline: engine module not found: $ENGINE" >&2
    exit 2
fi

exec node "$ENGINE" "$@"
