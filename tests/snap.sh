#!/bin/bash
# tests/snap.sh [map|menu] : the hub with the real UI lib, every tab / page dumped to /tmp/snap (then: python3 tests/ui_render.py)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"; REPO="$HERE/.."
SC="${1:-map}"
HUB="${HUB_SRC:-$REPO/../jewvjs-s-savhas-sh-sahsvsjebebs-wneve/QustahShindo.lua}"
LIB="${LIB_SRC:-}"
for c in "$REPO/../79650/gwanjkcdsjawbdnjascdas-ui-lib" "$REPO/../gwanjkcdsjawbdnjascdas-ui-lib"; do
  [ -z "$LIB" ] && [ -f "$c/qustah-ui-lib/dist/qustah-ui-lib.lua" ] && LIB="$c/qustah-ui-lib/dist/qustah-ui-lib.lua"
done
[ -n "$LIB" ] || { echo "qustah-ui-lib not found (set LIB_SRC)"; exit 1; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
python3 "$HERE/transpile.py" "$HUB" "$TMP/hub.lua" || exit 1
python3 "$HERE/transpile.py" "$LIB" "$TMP/lib.lua" || exit 1
python3 "$HERE/transpile.py" "$REPO/shindo/esp.lua" "$TMP/esp.lua" && export ESP53="$TMP/esp.lua"
python3 "$HERE/transpile.py" "$REPO/shindo/teleports.lua" "$TMP/tp.lua" && export TELEPORTS53="$TMP/tp.lua"
OUT="${SNAP_DIR:-/tmp/snap}/$SC"; rm -rf "$OUT"; mkdir -p "$OUT"
export LIB_ROOT="$(cd "$(dirname "$LIB")/../.." && pwd)"
FONT_WIDTHS="${FONT_WIDTHS:-$HERE/assets/ubuntu_widths.lua}" SNAP_DIR="$OUT" LIB53="$TMP/lib.lua" texlua "$HERE/run.lua" "$TMP/hub.lua" "$SC"
ls "$OUT" | wc -l
