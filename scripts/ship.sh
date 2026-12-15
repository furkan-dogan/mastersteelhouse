#!/usr/bin/env bash
# Packages the committed tree, copies it to the server and releases it.
#   DEPLOY_HOST=user@host scripts/ship.sh
# BUILD_ONLY=1 builds the images without switching the running stack.
set -euo pipefail

host=${DEPLOY_HOST:?set DEPLOY_HOST to user@host}
cd "$(git rev-parse --show-toplevel)"
rev=$(git rev-parse --short=12 HEAD)
root=apps/msh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

scripts/package.sh "$work/$rev.tar.gz"

ssh "$host" "mkdir -p $root/src/$rev"
ssh "$host" "tar -xzf - -C $root/src/$rev" < "$work/$rev.tar.gz"
# A release started by hand is trusted to update the deploy files too.
ssh "$host" "TRUSTED=1 BUILD_ONLY=${BUILD_ONLY:-0} bash $root/src/$rev/deploy/release.sh $rev"
