#!/bin/sh
# A scratch project tree that builds games like the dev tree, e.g. against a changed copy of the engine, or two trees
# (old / new engine) for fair build timings (Tools/time_builds.ps1). Recomp/smsggrecomp (= <engine dir>), Common,
# ROMs, Images and Tools are junctions; each game folder gets copies of its build inputs (game.toml, CMakeLists.txt,
# build/check/play.ps1, dispatch manifests, *.ini). Nothing in the real tree is written.
#   sh Tools/mkproj.sh <proj dir> <engine dir> <slug>...
P="$(cd "$(dirname "$0")/.." && pwd)"
proj="$1"; eng="$2"
[ -n "$eng" ] && [ $# -ge 3 ] || { sed -n '2,6p' "$0"; exit 2; }
shift 2
mkdir -p "$proj/Recomp" "$proj/Games/sms"
j() {   # junction $1 -> $2 (PowerShell: paths with spaces)
  [ -e "$1" ] || powershell -NoProfile -Command "New-Item -ItemType Junction -Path '$(cygpath -w "$1")' -Target '$(cygpath -w "$2")' | Out-Null"
}
j "$proj/Recomp/smsggrecomp" "$eng"
for d in Common ROMs Images Tools; do j "$proj/$d" "$P/$d"; done
for g in "$@"; do
  G=$(ls -d "$P/Games"/*/"$g" | head -1); d="$proj/Games/$(basename "$(dirname "$G")")/$g"; mkdir -p "$d"
  for f in game.toml CMakeLists.txt build.ps1 check.ps1 play.ps1 dispatch_manifest.txt; do [ -f "$G/$f" ] && cp "$G/$f" "$d/"; done
  for f in "$G"/*.ini; do [ -f "$f" ] && cp "$f" "$d/"; done
  [ -f "$G/build/dispatch_manifest.txt" ] && mkdir -p "$d/build" && cp "$G/build/dispatch_manifest.txt" "$d/build/"
done
ls "$proj" "$proj/Games/sms"
