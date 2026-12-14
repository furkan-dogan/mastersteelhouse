#!/usr/bin/env bash
# Saves a dated copy of every CMS document and keeps the last 30 days.
# Installed next to compose.yml by release.sh; meant to run nightly from cron.
set -euo pipefail

root=${MSH_ROOT:-$HOME/apps/msh}
target=${MSH_BACKUP_DIR:-$HOME/backups/msh-cms}
rev=$(cat "$root/current")
mkdir -p "$target"
out=$target/$(date -u +%Y-%m-%d).json.gz

REV=$rev docker compose --file "$root/compose.yml" --project-directory "$root" \
  exec -T admin node scripts/backup-cms.mjs | gzip > "$out.tmp"

# A real backup holds several documents; refuse to keep a truncated one.
if [ "$(stat -c %s "$out.tmp")" -lt 2000 ]; then
  rm -f "$out.tmp"
  echo "backup looks empty, kept nothing" >&2
  exit 1
fi
mv "$out.tmp" "$out"
find "$target" -name '*.json.gz' -mtime +30 -delete
