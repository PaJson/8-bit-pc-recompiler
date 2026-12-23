#!/bin/sh
# Frame-interrupt gaps (music ticks late or lost, irqgap.py) on four MAP routes: a planet page and its full view, a
# town, a dungeon floor's ZOOM, closing MAP. A good build shows no gap over 1.5 frames.
#   sh irqall.sh <outdir> [exe dir = the dev tree's build]
H="$(cd "$(dirname "$0")" && pwd)"
out="$1"; E="$2"
[ -n "$out" ] || { sed -n '2,4p' "$0"; exit 2; }
mkdir -p "$out"
VIS='--poke=4502:C4F1=FF,4502:C4F2=FF,4502:C4F3=FF,4502:C4F4=FF,4502:C4F5=FF,4502:C4F6=FF,4502:C4F7=FF'
ALL='--poke=4500:C4EA=85'
run() {
  name=$1; shift
  mkdir -p "$out/$name"
  if [ -n "$E" ]; then export T_EXEDIR="$E"; fi
  SMS_IRQ_TRACE=1 SMS_IRQ_LO=4900 python -I "$H/t_map.py" "$out/$name/m.png" "$@" > /dev/null
  echo "== $name"; python -I "$H/irqgap.py" "$out/$name/m.png.err" 4900 | head -8
}
run town_fv map:0 '' 'RB..A..LL' $VIS
run cam map:4 '' 'RLB..A..' $VIS
run dun dun:0:0x50 '' 'B..D..A..RRL' $ALL
run close map:2 '' 'RRRA' $VIS
