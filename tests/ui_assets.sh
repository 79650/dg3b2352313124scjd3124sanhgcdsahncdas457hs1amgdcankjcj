#!/bin/bash
# tests/ui_assets.sh : gets what tests/ui_html.py draws with (Ubuntu, Lucide, Solar) into $UI_ASSETS (default
# /home/claude/uirender). Needs npm and the UI lib's folder (LIB_ROOT, the one with src/ and icons/).
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
ASSETS="${UI_ASSETS:-/home/claude/uirender}"
LIB_ROOT="${LIB_ROOT:?set LIB_ROOT to the qustah-ui-lib folder}"
mkdir -p "$ASSETS"; cd "$ASSETS"
[ -d node_modules/lucide-static ] || npm i --silent lucide-static @fontsource/ubuntu @iconify-json/solar
cp node_modules/@fontsource/ubuntu/files/ubuntu-latin*-normal.woff2 .
ln -sfn node_modules/lucide-static lucide-static
ln -sfn node_modules/@iconify-json/solar iconify-solar
cp "$HERE/assets/ubuntu_widths.lua" .
python3 - "$LIB_ROOT" <<'PY'
import json, re, sys
root = sys.argv[1]
ids = {}
for name, num in re.findall(r'"([\w-]+)",(\d+)', open(root + "/src/icons_lucide.lua").read()): ids[num] = ["lucide", name]
for name, num in re.findall(r'\["([\w-]+)"\] = "rbxassetid://(\d+)"', open(root + "/icons/solar.lua").read()): ids[num] = ["solar", name]
json.dump(ids, open("icon_ids.json", "w"))
print(len(ids), "icon ids")
PY
