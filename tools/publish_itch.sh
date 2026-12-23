#!/usr/bin/env bash
# Uploads the release builds to itch.io with butler (run by the owner).
#   tools/publish_itch.sh <itch-user>/<game-slug>
# Before: build (tools/build_release.sh) and log in once: `butler login`.
# Channels: linux, windows -- itch.io tags their platform automatically.
set -euo pipefail
cd "$(dirname "$0")/.."
TARGET="${1:?usage: tools/publish_itch.sh <itch-user>/<game-slug>}"
VERSION="$(grep -oP '^config/version="\K[^"]+' project.godot)"
command -v butler > /dev/null || { echo "butler not found: https://itch.io/docs/butler/" >&2; exit 1; }
for p in linux windows; do
	[ -d "builds/$p" ] || { echo "builds/$p missing: run tools/build_release.sh first" >&2; exit 1; }
	butler push "builds/$p" "$TARGET:$p" --userversion "$VERSION"
done
butler status "$TARGET"
