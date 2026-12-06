#!/usr/bin/env sh
set -eu

case "$0" in
  */*) script_dir=${0%/*} ;;
  *) script_dir=. ;;
esac
script_dir=$(CDPATH='' cd -- "$script_dir" && pwd)
module="$script_dir/install-human-only-shell-guard.mjs"

if ! command -v node >/dev/null 2>&1; then
  printf '%s\n' 'human-only-shell-guard-install|ERROR|node is required for the opt-in shell guard installer' >&2
  exit 2
fi

exec node "$module" "$@"
