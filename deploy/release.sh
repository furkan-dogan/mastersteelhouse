#!/usr/bin/env bash
# Runs on the server from an unpacked package: builds the three images for
# this revision and switches the running stack to them.
#   release.sh <revision>
# Layout under $MSH_ROOT (default ~/apps/msh):
#   env/{web,profil,admin}.env   provided once, by hand
#   src/<revision>/              the unpacked package
#   compose.yml, current, previous
set -euo pipefail

rev=${1:?usage: release.sh <revision>}
root=${MSH_ROOT:-$HOME/apps/msh}
src=$root/src/$rev

for app in web profil admin; do
  [ -f "$root/env/$app.env" ] || { echo "missing $root/env/$app.env" >&2; exit 1; }
done

exec 9>"$root/.release.lock"
if ! flock -n 9; then
  echo "another release is running" >&2
  exit 4
fi

# The files that run on the server itself. A manual release (TRUSTED=1,
# set by scripts/ship.sh) installs them; an automated release uses the
# installed copies and stops if the package carries different ones.
for file in compose.yml release.sh receive.sh backup-cms.sh backup-media.sh; do
  if [ "${TRUSTED:-0}" = "1" ]; then
    install -m 755 "$src/deploy/$file" "$root/$file"
  elif ! cmp -s "$src/deploy/$file" "$root/$file"; then
    echo "deploy file differs from the installed one: $file" >&2
    exit 3
  fi
done
chmod 644 "$root/compose.yml"

for app in web profil admin; do
  docker build \
    --file "$src/deploy/Dockerfile" \
    --build-arg "APP=$app" \
    --build-arg "ENV_SUM=$(sha256sum "$root/env/$app.env" | cut -c1-16)" \
    --secret "id=buildenv,src=$root/env/$app.env" \
    --tag "msh-$app:$rev" \
    "$src"
done

if [ "${BUILD_ONLY:-0}" = "1" ]; then
  echo "built $rev (not started)"
  exit 0
fi


compose() {
  REV=$rev docker compose --file "$root/compose.yml" --project-directory "$root" "$@"
}

# Replace one app at a time without a gap: start a second container on the
# new image, wait until it is healthy, give the proxy time to see it (it
# re-resolves service names every 10 s), then retire the old one.
for app in web profil admin; do
  old=$(compose ps --quiet "$app" || true)
  if [ -z "$old" ]; then
    compose up --detach --wait --no-deps "$app"
    continue
  fi
  compose up --detach --wait --no-deps --no-recreate --scale "$app=2" "$app"
  sleep 12
  docker stop $old >/dev/null
  docker rm $old >/dev/null
  # The proxy may still hold the retired address for up to 10 s. Wait before
  # the next app starts, so a new container cannot be given that address
  # and receive another site's requests.
  sleep 12
done

if [ -f "$root/current" ] && [ "$(cat "$root/current")" != "$rev" ]; then
  cp "$root/current" "$root/previous"
fi
echo "$rev" > "$root/current"

# Keep this revision and the one before it; drop older sources and images.
keep="$rev $(cat "$root/previous" 2>/dev/null || true)"
for dir in "$root"/src/*/; do
  name=$(basename "$dir")
  case " $keep " in *" $name "*) ;; *) rm -rf "$dir" ;; esac
done
for app in web profil admin; do
  docker images "msh-$app" --format '{{.Tag}}' | while read -r tag; do
    case " $keep " in *" $tag "*) ;; *) docker rmi "msh-$app:$tag" >/dev/null || true ;; esac
  done
done
# Build cache older than a week is not worth its disk space.
docker builder prune --force --filter "until=168h" >/dev/null || true
echo "released $rev"
