#!/bin/bash
# tests/photo.sh [map|menu] [Page ...] : pictures of the hub as it looks in the game (Ubuntu, the lib's own icon sheet,
# colours, glow), drawn by Chrome (tests/ui_html.py). Page: Combat_Aim, Farm_Daily ... (none: every page).
#   HUB_SRC / LIB_SRC as in run.sh, PHOTO_DIR (default /tmp/photo), SNAP_PREP=file.lua for other example data
# tests/run.sh keeps using ui_render.py: it only looks for changes and overlaps, and its references stay as they are.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SC="${1:-map}"; [ $# -gt 0 ] && shift
: "${HUB_SRC:?set HUB_SRC}" "${LIB_SRC:?set LIB_SRC}"
OUT="${PHOTO_DIR:-/tmp/photo}"
export LIB_ROOT="$(cd "$(dirname "$LIB_SRC")/.." && pwd)" UI_ASSETS="${UI_ASSETS:-/home/claude/uirender}"
[ -f "$UI_ASSETS/icon_ids.json" ] || bash "$HERE/ui_assets.sh"
ONE=""; [ $# -eq 1 ] && ONE="${1%%_*}"
SNAP_PHOTO="$LIB_ROOT/../qustah/icons" SNAP_ONLY="${SNAP_ONLY:-$ONE}" SNAP_WAIT=2 SNAP_INVIEW=1 SNAP_PREP="${SNAP_PREP:-$HERE/preps/photo.lua}" \
  SNAP_DIR="$OUT" bash "$HERE/snap.sh" "$SC" </dev/null >/dev/null
python3 "$HERE/ui_html.py" "$OUT/$SC" "$@" | { grep '^wrote' || true; }
