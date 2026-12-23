#!/usr/bin/env bash
# Builds Ashen Crowns for Linux and Windows (x86_64, one file each, the game
# data embedded) and zips them into builds/.
#   tools/build_release.sh [path/to/godot]
# Needs the Godot 4.7.2 export templates (Editor → Manage Export Templates).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${1:-${GODOT:-godot}}"
VERSION="$(grep -oP '^config/version="\K[^"]+' project.godot)"
cp tools/export_presets.template.cfg export_presets.cfg
mkdir -p builds/linux builds/windows
"$GODOT" --headless --path . --import > /dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release "Linux" builds/linux/AshenCrowns.x86_64
"$GODOT" --headless --path . --export-release "Windows" builds/windows/AshenCrowns.exe
chmod +x builds/linux/AshenCrowns.x86_64
"$GODOT" --headless --path . --script res://tools/write_licenses.gd -- builds/THIRD_PARTY_LICENSES.txt
rm -f builds/linux/README.md builds/windows/README.md
for p in linux windows; do
	cp docs/itch/README_PLAYER.txt "builds/$p/README.txt"
	cp builds/THIRD_PARTY_LICENSES.txt "builds/$p/THIRD_PARTY_LICENSES.txt"
	(cd builds && rm -f "AshenCrowns-$VERSION-$p.zip" && zip -qr "AshenCrowns-$VERSION-$p.zip" "$p")
done
ls -lh builds/*.zip
