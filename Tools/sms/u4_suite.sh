#!/bin/sh
# Tools/sms/u4_suite.sh <outdir> [scenario...]: Ultima IV lockstep scenarios (recompiled vs --interp), 7 at a time.
# The scenarios are made by Tools/sms/u4_scenario.py from the user's ROM (default: all of its `list`): every town with
# everybody in it and its shops, all dungeons, battles, shrines, spells, the hidden items, the menus, the title.
# Every byte of RAM / VRAM / CRAM is compared, the stack too: expect "misses 0, stack 0, differ 0, final SAME" everywhere.
#   sh Tools/sms/u4_suite.sh compare <outdir> <old exe> [ini] [slug=ultima-iv] [scenario...]
# The same scenarios with two builds (an exe kept before a change, the current one), state for state
# (Tools/compare_builds.sh), with the options of ini (a file or a name in Tools/sms/test_ini/; "-" = none): for a
# change that must not change what the game does, expect "differ 0".
P="$(cd "$(dirname "$0")/../.." && pwd)"
. "$P/Tools/game_paths.sh"
mode=lockstep; g=ultima-iv; ini=-
if [ "$1" = compare ]; then
  mode=compare; out="$2"; old="$3"; ini="${4:--}"; g="${5:-ultima-iv}"
  [ $# -ge 5 ] && shift 5 || shift $#
  case "$old" in /*|?:*) ;; *) old="$(pwd)/$old";; esac
  [ -f "$old" ] || { echo "compare: no old exe $old"; exit 2; }
  case "$ini" in -|*/*|*.ini) ;; *) ini="$P/Tools/sms/test_ini/$ini.ini";; esac
else out="$1"; [ $# -ge 1 ] && shift; fi
[ -n "$out" ] || { sed -n '2,11p' "$0"; exit 2; }
mkdir -p "$out"; out="$(cd "$out" && pwd)"
rom="$(game_rom ultima-iv)"
names="$*"; [ -n "$names" ] || names=$(python -I "$P/Tools/sms/u4_scenario.py" "$(cygpath -m "$rom")" list | tr -d '\r')
one() {
  s=$1; d="$out/$s"; mkdir -p "$d"
  n=$(python -I "$P/Tools/sms/u4_scenario.py" "$(cygpath -m "$rom")" "$s" "$(cygpath -m "$d/in")" | tr -d '\r')
  if [ $mode = compare ]; then
    i="$ini"; [ "$i" = - ] && i="$d/none.ini"
    r=$(U4_QOL_INI="$i" sh "$P/Tools/compare_builds.sh" "$old" "$(game_exe "$g")" "$(game_rom "$g")" "$d/cmp" "$n" \
        "$d/in.press.txt" 60 "$d/in.poke.txt" 2>&1 | tail -1)
    echo "$s: $r" > "$d/result.txt"
  else
    sh "$P/Tools/lockstep.sh" "$g" "$d/ls" "$n" "$d/in.press.txt" "$d/in.poke.txt" 60 2>&1 | tail -1 | sed "s/ ls:/ $s:/" > "$d/result.txt"
  fi
  cat "$d/result.txt"
}
for s in $names; do
  one "$s" &
  while [ "$(jobs -r | wc -l)" -ge 7 ]; do sleep 0.3; done
done
wait
echo "== $(cat $(for s in $names; do echo "$out/$s/result.txt"; done) | grep -c "misses 0, stack 0.* differ 0\(,\|\$\)") of $(echo $names | wc -w) scenarios without a difference"
