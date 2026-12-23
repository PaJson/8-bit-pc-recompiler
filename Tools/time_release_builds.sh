#!/bin/sh
# Time the release launcher's build of games, step by step: `Launcher.exe --build <game dir> <rom>` as the launcher
# runs it in a release folder (Tools/make_release.py), with the time of each step from build_step.txt (polled every
# 0.1 s; 15 minutes at most): recompile, compile, link. The ROMs come from the dev tree.
#   sh Tools/time_release_builds.sh <release dir> <slug>...
P="$(cd "$(dirname "$0")/.." && pwd)"
. "$P/Tools/game_paths.sh"
R="$1"; [ -n "$R" ] && [ $# -ge 2 ] || { sed -n '2,5p' "$0"; exit 2; }
shift
now() { date +%s.%N; }
for g in "$@"; do
  gd="$R/Games/sms/$g"
  rom=$(cygpath -w "$(game_rom "$g")")
  rm -rf "$gd/build" "$gd/build_step.txt"
  t0=$(now)
  "$R/Launcher.exe" --build "$(cygpath -w "$gd")" "$rom" > "$gd/build_log.txt" 2>&1 &
  pid=$!
  last=""; t2=""; t3=""; t4=""; n=0
  while kill -0 $pid 2>/dev/null; do
    s=$(head -c 1 "$gd/build_step.txt" 2>/dev/null)
    if [ -n "$s" ] && [ "$s" != "$last" ]; then
      t=$(now); case $s in 2) t2=$t;; 3) t3=$t;; 4) t4=$t;; esac; last=$s
    fi
    n=$((n + 1)); [ $n -gt 9000 ] && { echo "$g: TIMEOUT"; kill $pid; break; }
    sleep 0.1
  done
  wait $pid; code=$?
  t5=$(now); [ -z "$t2" ] && t2=$t5; [ -z "$t3" ] && t3=$t5; [ -z "$t4" ] && t4=$t5
  ncomp=$(grep -c '^> .*gcc\.exe.* -c ' "$gd/build_log.txt")
  sizes=$(wc -c "$gd"/generated/*_full_*.c 2>/dev/null | grep -v total | awk '{t+=$1; if($1>m)m=$1} END{printf "%.2f MB, largest %.2f", t/1e6, m/1e6}')
  awk -v g="$g" -v c="$code" -v t0="$t0" -v t2="$t2" -v t3="$t3" -v t4="$t4" -v t5="$t5" -v nc="$ncomp" -v sz="$sizes" \
    'BEGIN{printf "%-24s exit %s  total %5.1f s  recompile %4.1f  compile %5.1f  link %4.1f | %s gcc -c, parts %s\n", g, c, t5-t0, t2-t0, t3-t2, t4-t3, nc, sz}'
done
