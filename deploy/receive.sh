#!/usr/bin/env bash
# Entry point for the automated deploy key; it is the only command that key
# may run. The caller passes the revision as the command and the package on
# standard input. The package supplies application code only: the release
# script and the service definition used here are the copies already
# installed on the server by a manual release, never the ones in the package.
# Details go to a log on the server; the caller gets one status line.
set -uo pipefail

root=${MSH_ROOT:-$HOME/apps/msh}
rev=${SSH_ORIGINAL_COMMAND:-}
log=$root/release.log

if ! printf '%s' "$rev" | grep -Eq '^[0-9a-f]{12}$'; then
  echo "rejected: the revision is not valid"
  exit 2
fi

src=$root/src/$rev
{
  echo "=== $(date -u +%Y-%m-%dT%H:%M:%SZ) $rev"
  rm -rf "$src" && mkdir -p "$src" && tar -xzf - -C "$src" && bash "$root/release.sh" "$rev"
} >>"$log" 2>&1
status=$?

tail -n 4000 "$log" > "$log.tmp" && mv "$log.tmp" "$log"

case $status in
  0) echo "released $rev" ;;
  3) echo "not released: deploy files changed in $rev, a manual release is needed" ;;
  4) echo "not released: another release is running" ;;
  *) echo "release of $rev failed; the details are in the server log" ;;
esac
exit $status
