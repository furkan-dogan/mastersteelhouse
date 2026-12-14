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

cp "$src/deploy/compose.yml" "$root/compose.yml"
REV=$rev docker compose --file "$root/compose.yml" --project-directory "$root" up --detach --wait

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
echo "released $rev"
