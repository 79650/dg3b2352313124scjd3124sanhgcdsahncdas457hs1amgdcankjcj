#!/bin/bash
# QustahShindo tests: converts the hub, its raw files and the UI lib to Lua 5.3 and runs them in a mock Roblox.
#   tests/run.sh                 hub tests (map, menu, nofiles scenarios) + real-lib tests
#   tests/run.sh path/hub.lua    the same with a given QustahShindo.lua
#   BENCH=tests/bench.lua tests/run.sh    ESP timing instead of the tests (STRIPE_IMAGE=1: with getcustomasset)
#   ONLY=lib,visual tests/run.sh          only these groups: hub (map / menu / nofiles), lib, icons, tester, lab,
#                                         projspy, spy, stats, minigames, visual (renders + half pixels)
# The page renders run in the background while the other groups run.
# With the lib found, QustahMinigames.lua is tested too (next to QustahShindo.lua, or MG_SRC), and QustahSpy.lua beside it.
# The other repos are looked for next to this one (override with HUB_SRC / LIB_SRC):
#   ../jewvjs-s-savhas-sh-sahsvsjebebs-wneve/QustahShindo.lua
#   ../79650/gwanjkcdsjawbdnjascdas-ui-lib/qustah-ui-lib/dist/qustah-ui-lib.lua  (or ../gwanjkcdsjawbdnjascdas-ui-lib/...)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"; REPO="$HERE/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

HUB_SRC="${1:-${HUB_SRC:-$REPO/../jewvjs-s-savhas-sh-sahsvsjebebs-wneve/QustahShindo.lua}}"
if [ -z "${LIB_SRC:-}" ]; then
  for c in "$REPO/../79650/gwanjkcdsjawbdnjascdas-ui-lib" "$REPO/../gwanjkcdsjawbdnjascdas-ui-lib"; do
    [ -f "$c/qustah-ui-lib/dist/qustah-ui-lib.lua" ] && LIB_SRC="$c/qustah-ui-lib/dist/qustah-ui-lib.lua" && break
  done
fi
MG_SRC="${MG_SRC:-$(dirname "$HUB_SRC")/QustahMinigames.lua}"
[ -f "$HUB_SRC" ] || { echo "hub not found: $HUB_SRC (give it as the first argument or HUB_SRC)"; exit 1; }

want() { [ -z "${ONLY:-}" ] || [[ ",$ONLY," == *",$1,"* ]]; }
convert() { python3 "$HERE/luaparse.py" "$1" >/dev/null || { python3 "$HERE/luaparse.py" "$1"; exit 1; }; python3 "$HERE/transpile.py" "$1" "$2" || exit 1; }

convert "$HUB_SRC" "$TMP/hub53.lua"
# the raw files the hub downloads are served from this repo instead of HttpGet
convert "$REPO/rellauto" "$TMP/rell53.lua" && export RELL53="$TMP/rell53.lua"
convert "$REPO/shindo/esp.lua" "$TMP/esp53.lua" && export ESP53="$TMP/esp53.lua"
convert "$REPO/shindo/teleports.lua" "$TMP/teleports53.lua" && export TELEPORTS53="$TMP/teleports53.lua"

status=0
# every hub page rendered (in the background): compared with the references (tests/visual.py) and scanned for elements
# on a fraction of a pixel (tests/halfpixel.py; the known ones are counted, a new one fails)
visual() {
  local shots="$TMP/shots" bad=0
  if SNAP_DIR="$shots" LIB_SRC="$LIB_SRC" bash "$HERE/snap.sh" map >/dev/null 2>&1 && python3 "$HERE/ui_render.py" "$shots/map" --png >/dev/null 2>&1; then
    python3 "$HERE/visual.py" "$shots/map" | tail -8
    [ "${PIPESTATUS[0]}" -eq 0 ] || bad=1
    python3 "$HERE/halfpixel.py" "$shots/map" --max "${HALFPIXEL_MAX:-122}" | tail -1 | sed 's/^/[halfpixel] /'
    [ "${PIPESTATUS[0]}" -eq 0 ] || bad=1
  else
    echo "[visual] snapshot or render failed"; bad=1
  fi
  # the same pages with the dock on the right (page names in the title row, the floating dock)
  local docked="$TMP/shots-dock"
  if SNAP_PREP="$HERE/dock_prep.lua" SNAP_DIR="$docked" LIB_SRC="$LIB_SRC" bash "$HERE/snap.sh" map >/dev/null 2>&1 && python3 "$HERE/ui_render.py" "$docked/map" --png >/dev/null 2>&1; then
    python3 "$HERE/visual.py" "$docked/map" --ref visual/ref-dock --out /tmp/visual-dock | tail -8 | sed 's/^\[visual\]/[visual dock]/'
    [ "${PIPESTATUS[0]}" -eq 0 ] || bad=1
  else
    echo "[visual dock] snapshot or render failed"; bad=1
  fi
  return $bad
}
VISUAL_PID=""
if [ -z "${BENCH:-}" ] && want visual && [ -n "${LIB_SRC:-}" ] && [ -f "$LIB_SRC" ]; then
  visual >"$TMP/visual.out" 2>&1 &
  VISUAL_PID=$!
fi
if want hub; then
  for sc in map menu nofiles; do
    texlua "$HERE/run.lua" "$TMP/hub53.lua" "$sc" || status=1
  done
fi
[ -n "${BENCH:-}" ] && exit $status
if [ -n "${LIB_SRC:-}" ] && [ -f "$LIB_SRC" ]; then
  convert "$LIB_SRC" "$TMP/lib53.lua"
  export LIB_ROOT="$(cd "$(dirname "$LIB_SRC")/../.." && pwd)" # (the repo: fonts and icon sheets are served from it)
  if want lib; then texlua "$HERE/lib_run.lua" "$TMP/lib53.lua" "$TMP/esp53.lua" || status=1; fi
  if want icons; then python3 "$HERE/icons_check.py" "$HUB_SRC" "$LIB_ROOT/qustah-ui-lib" || status=1; fi
  TESTER_SRC="$(dirname "$MG_SRC")/QustahTester.lua"
  if want tester && [ -f "$TESTER_SRC" ]; then
    convert "$TESTER_SRC" "$TMP/tester53.lua"
    texlua "$HERE/tester_run.lua" "$TMP/tester53.lua" "$TMP/lib53.lua" || status=1
  fi
  LAB_SRC="$(dirname "$MG_SRC")/QustahLab.lua"
  if want lab && [ -f "$LAB_SRC" ]; then
    convert "$LAB_SRC" "$TMP/lab53.lua"
    texlua "$HERE/lab_run.lua" "$TMP/lab53.lua" "$TMP/lib53.lua" || status=1
  fi
  PSPY_SRC="$(dirname "$MG_SRC")/QustahProjectileSpy.lua"
  if want projspy && [ -f "$PSPY_SRC" ]; then
    convert "$PSPY_SRC" "$TMP/pspy53.lua"
    texlua "$HERE/projspy_run.lua" "$TMP/pspy53.lua" || status=1
  fi
  STATS_SRC="$(dirname "$HUB_SRC")/tools/stats.lua"
  if want stats && [ -f "$STATS_SRC" ]; then
    sed -e 's#@@URL@@#https://stats.test/api/log#' -e 's#@@TOKEN@@#test-token-0123456789#' "$STATS_SRC" > "$TMP/stats_on.lua"
    sed -e 's#@@URL@@##' -e 's#@@TOKEN@@##' "$STATS_SRC" > "$TMP/stats_off.lua"
    convert "$TMP/stats_on.lua" "$TMP/stats_on53.lua"
    convert "$TMP/stats_off.lua" "$TMP/stats_off53.lua"
    texlua "$HERE/stats_run.lua" "$TMP/stats_on53.lua" "$TMP/stats_off53.lua" || status=1
  fi
  SPY_SRC="$(dirname "$MG_SRC")/QustahSpy.lua"
  if want spy && [ -f "$SPY_SRC" ]; then
    convert "$SPY_SRC" "$TMP/spy53.lua"
    texlua "$HERE/spy_run.lua" "$TMP/spy53.lua" "$TMP/lib53.lua" "$MG_SRC" || status=1
  fi
  if ! want minigames; then
    :
  elif [ -f "$MG_SRC" ]; then
    convert "$MG_SRC" "$TMP/mg53.lua"
    texlua "$HERE/minigames_run.lua" "$TMP/mg53.lua" "$TMP/lib53.lua" "$MG_SRC" || status=1
  else
    echo "[minigames] skipped: QustahMinigames.lua not found (set MG_SRC)"
  fi
  if [ -n "$VISUAL_PID" ]; then
    wait "$VISUAL_PID" || status=1
    cat "$TMP/visual.out"
  fi
else
  echo "[lib] skipped: qustah-ui-lib not found (set LIB_SRC)"
fi
exit $status
