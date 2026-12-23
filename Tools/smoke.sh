#!/bin/sh
# Headless smoke test of built games (after an engine change and a rebuild): each runs N frames without input and
# reports the frames reached, its dispatch misses and [stack] lines (any miss or [stack] line is a bug).
#   sh Tools/smoke.sh <frames> [slug...]      (default: every game with a built exe)
P="$(cd "$(dirname "$0")/.." && pwd)"
. "$P/Tools/game_paths.sh"
frames="$1"; [ -n "$frames" ] || { sed -n '2,4p' "$0"; exit 2; }
shift
export SMS_NO_SAVE=1
for g in ${*:-$(game_slugs)}; do
  exe=$(game_exe "$g"); [ -f "$exe" ] || continue
  b=$(dirname "$exe")
  ( cd "$b" && rm -f dispatch_misses.log && "$exe" "$(game_rom "$g")" --frames "$frames" > smoke.out 2>&1 )
  st=$(grep -o 'stopped after [0-9]* frames' "$b/smoke.out" | head -1)
  mis=0; [ -s "$b/dispatch_misses.log" ] && mis=$(wc -l < "$b/dispatch_misses.log")
  stk=$(grep -c '\[stack\]' "$b/smoke.out")
  echo "$g: ${st:-NO STOP LINE} misses=$mis stack=$stk"
  rm -f "$b/smoke.out"
done
