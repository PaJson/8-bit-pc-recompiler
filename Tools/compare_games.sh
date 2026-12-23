#!/bin/sh
# Compare the games' current builds with saved older ones, state for state (Tools/compare_builds.sh per game, 4 at a
# time): for engine, hook or game.toml changes that must not change what the games do.
#   sh Tools/compare_games.sh save <dir> [slug...]                             keep the current exes as <dir>/<slug>.exe
#   sh Tools/compare_games.sh <dir> <outdir> <frames> <press file> [slug...]   saved vs current: one line per game
# Default slugs: the games with a built exe (save) / with a saved exe (compare). Expect "differ 0" everywhere. The
# environment passes through (e.g. PS_QOL_INI=<ini> to compare with options on).
P="$(cd "$(dirname "$0")/.." && pwd)"
. "$P/Tools/game_paths.sh"
if [ "$1" = save ]; then
  d="$2"; [ -n "$d" ] || { sed -n '4,5p' "$0"; exit 2; }
  shift 2; mkdir -p "$d"
  for g in ${*:-$(game_slugs)}; do
    e=$(game_exe "$g"); [ -f "$e" ] && cp "$e" "$d/$g.exe" && echo "saved $g"
  done
  exit 0
fi
old="$1"; out="$2"; frames="$3"; pf="$4"
[ -n "$pf" ] || { sed -n '2,7p' "$0"; exit 2; }
shift 4
case "$pf" in /*|?:*) ;; *) pf="$(pwd)/$pf";; esac
slugs="$*"; [ -n "$slugs" ] || slugs=$(cd "$old" && ls *.exe | sed 's/\.exe$//')
mkdir -p "$out"
one() {
  g=$1
  r=$(sh "$P/Tools/compare_builds.sh" "$old/$g.exe" "$(game_exe "$g")" "$(game_rom "$g")" "$out/$g" "$frames" "$pf" 2>&1 | tail -1)
  echo "$g: $r"
}
for g in $slugs; do
  one "$g" &
  while [ "$(jobs -r | wc -l)" -ge 4 ]; do sleep 1; done
done
wait
