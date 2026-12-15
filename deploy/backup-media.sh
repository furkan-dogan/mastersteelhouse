#!/usr/bin/env bash
# Mirrors the media bucket to this machine. It only reads from the bucket.
# Installed next to compose.yml by release.sh; meant to run nightly from cron.
#   current/               the bucket as of the last run
#   removed/<date>/        files deleted or replaced since, kept for 90 days
# To restore a file, copy it back to the bucket under the same path.
set -euo pipefail
umask 077

root=${MSH_ROOT:-$HOME/apps/msh}
target=${MSH_MEDIA_BACKUP_DIR:-$HOME/backups/msh-media}
keep_days=90
env_file=$root/env/admin.env
today=$(date -u +%Y-%m-%d)

mkdir -p "$target/current" "$target/removed"
exec 9>"$target/.lock"
flock -n 9 || { echo "$today another backup is running" >&2; exit 1; }

setting() {
  local value
  value=$(sed -n "s/^$1=//p" "$env_file" | tail -n 1 | tr -d "\"'\r" | xargs)
  [ -n "$value" ] || { echo "$today missing setting: $1" >&2; return 1; }
  printf '%s' "$value"
}

account=$(setting R2_ACCOUNT_ID)
bucket=$(setting R2_BUCKET_NAME)
key=$(setting R2_ACCESS_KEY_ID)
secret=$(setting R2_SECRET_ACCESS_KEY)

# Passed through the environment so that no key appears in the process list.
export RCLONE_CONFIG=/dev/null
export RCLONE_CONFIG_MEDIA_TYPE=s3
export RCLONE_CONFIG_MEDIA_PROVIDER=Cloudflare
export RCLONE_CONFIG_MEDIA_REGION=auto
export RCLONE_CONFIG_MEDIA_NO_CHECK_BUCKET=true
export RCLONE_CONFIG_MEDIA_ENDPOINT="https://$account.r2.cloudflarestorage.com"
export RCLONE_CONFIG_MEDIA_ACCESS_KEY_ID="$key"
export RCLONE_CONFIG_MEDIA_SECRET_ACCESS_KEY="$secret"

# A bucket that suddenly looks empty or less than half its size is more
# likely a fault than a clean-up: leave the copy alone and report it.
remote=$(rclone lsf --recursive --files-only "media:$bucket" | wc -l)
local=$(find "$target/current" -type f | wc -l)
if [ "$remote" -eq 0 ] || [ $((remote * 2)) -lt "$local" ]; then
  echo "$today bucket lists $remote files, the copy has $local; nothing changed" >&2
  exit 1
fi

rclone sync "media:$bucket" "$target/current" \
  --backup-dir "$target/removed/$today" \
  --use-server-modtime --transfers 4 --log-level ERROR

# Folder names are dates, so a plain text comparison finds the old ones.
oldest=$(date -u -d "$keep_days days ago" +%Y-%m-%d)
for dir in "$target"/removed/????-??-??; do
  [ -d "$dir" ] || continue
  name=$(basename "$dir")
  if [[ "$name" < "$oldest" ]]; then rm -rf "$dir"; fi
done

echo "$today ok: $(find "$target/current" -type f | wc -l) files, $(du -sh "$target/current" | cut -f1)"
