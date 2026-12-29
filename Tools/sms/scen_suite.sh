#!/bin/sh
# Tools/sms/scen_suite.sh <u4|wb3|ys|ml|mw5|sonic2|sonic2-rev1|sonicchaos> <outdir> [scenario...]: a game's lockstep scenarios (recompiled vs
# --interp), 7 at a time.
# The scenarios are made by Tools/sms/<game>_scenario.py from the user's ROM (default: all of its `list`; its first lines say
# what they cover). Every byte of RAM / VRAM / CRAM is compared, the stack too: expect "misses 0, stack 0, differ 0, final SAME"
# everywhere. (u4_suite.sh, wb3_suite.sh, ys_suite.sh, ml_suite.sh, mw5_suite.sh = this with the first argument.)
# The games run with their default options; Tools/sms/test_ini/<game>_<scenario>.ini gives one scenario others (Ys' market: the fix off).
#   sh Tools/sms/scen_suite.sh <game> compare <outdir> <old exe> [ini] [slug] [scenario...]
# The same scenarios with two builds (an exe kept before a change, the current one), state for state
# (Tools/compare_builds.sh), with the options of ini (a file or a name in Tools/sms/test_ini/; "-" = none): for a
# change that must not change what the game does, expect "differ 0".
# Every frame is compared (EVERY=<n>: every n-th): what differs for a moment only is a mistake too.
#   sh Tools/sms/scen_suite.sh <game> jumps <outdir> [scenario...]
# Does every place the scenarios jump to come up? After every change of a scenario file (jump_check.py says why).
# For a new game add it to the list below and to Tools/sms/option_check.sh.
P="$(cd "$(dirname "$0")/../.." && pwd)"
. "$P/Tools/game_paths.sh"
game="$1"; file="$1"; [ $# -ge 1 ] && shift
case "$game" in
  u4) g=ultima-iv; pre=U4;;
  wb3) g=wonder-boy-3; pre=WB3;;
  ys) g=ys; pre=YS;;
  ml) g=wonder-boy-monster-land; pre=ML;;
  mw5) g=wonder-boy-monster-world; pre=MW5;;
  sonic2|sonic2-rev1|sonicchaos) g=$game; pre=SONIC; file=sonic;;          # (no options; the engine's regression games)
  *) sed -n '2,17p' "$0"; exit 2;;
esac
base=$g; mode=lockstep; ini=-; every=${EVERY:-1}
if [ "$1" = compare ]; then
  mode=compare; out="$2"; old="$3"; ini="${4:--}"; g="${5:-$base}"
  [ $# -ge 5 ] && shift 5 || shift $#
  case "$old" in /*|?:*) ;; *) old="$(pwd)/$old";; esac
  [ -f "$old" ] || { echo "compare: no old exe $old"; exit 2; }
  case "$ini" in -|*/*|*.ini) ;; *) ini="$P/Tools/sms/test_ini/$ini.ini";; esac
elif [ "$1" = jumps ]; then mode=jumps; out="$2"; [ $# -ge 2 ] && shift 2 || shift $#
else out="$1"; [ $# -ge 1 ] && shift; fi
[ -n "$out" ] || { sed -n '2,17p' "$0"; exit 2; }
mkdir -p "$out"; out="$(cd "$out" && pwd)"
rom="$(game_rom $base)"; scen="$P/Tools/sms/${file}_scenario.py"
[ $mode = jumps ] && exec python -I "$P/Tools/sms/jump_check.py" "$game" "$(cygpath -m "$(game_exe "$g")")" "$(cygpath -m "$rom")" "$(cygpath -m "$out")" "$@"
names="$*"; [ -n "$names" ] || names=$(python -I "$scen" "$(cygpath -m "$rom")" list | tr -d '\r')
one() {
  s=$1; d="$out/$s"; mkdir -p "$d"
  n=$(python -I "$scen" "$(cygpath -m "$rom")" "$s" "$(cygpath -m "$d/in")" | tr -d '\r')
  [ -n "$n" ] || { echo "$s: NO SCENARIO (${file}_scenario.py stopped)" | tee "$d/result.txt"; return; }        # (without a number of frames the game runs for ever)
  if [ $mode = compare ]; then
    i="$ini"; [ "$i" = - ] && i="$d/none.ini"
    r=$(env ${pre}_QOL_INI="$i" sh "$P/Tools/compare_builds.sh" "$old" "$(game_exe "$g")" "$(game_rom "$g")" "$d/cmp" "$n" \
        "$d/in.press.txt" $every "$d/in.poke.txt" 2>&1 | tail -1)
    echo "$s: $r" > "$d/result.txt"
  else
    i="$P/Tools/sms/test_ini/${game}_$s.ini"; [ -f "$i" ] || i="$d/none.ini"
    env ${pre}_QOL_INI="$(cygpath -m "$i")" sh "$P/Tools/lockstep.sh" "$g" "$d/ls" "$n" "$d/in.press.txt" "$d/in.poke.txt" $every 2>&1 | tail -1 | sed "s/ ls:/ $s:/" > "$d/result.txt"
  fi
  cat "$d/result.txt"
}
for s in $names; do
  one "$s" &
  while [ "$(jobs -r | wc -l)" -ge 7 ]; do sleep 0.3; done
done
wait
echo "== $(cat $(for s in $names; do echo "$out/$s/result.txt"; done) | grep -c "misses 0, stack 0.* differ 0\(,\|\$\)") of $(echo $names | wc -w) scenarios without a difference"
