#!/bin/sh
# MAP's full view while it moves: for each held direction, chk_view.py on the picture at rest and on 5 frames during
# the move (each frame against the frame before: the scroll it was drawn with).
#   sh fvdirs.sh <outdir>
# env: MAPK = the page (t_map.py map:K, default 0 = Palma; 4 = Camineet), DIRS (default "R L U D UR DL UL DR"),
# TS = the frames after the start of the move (default "20 53 99 148 201"), PRE = presses before the move (default
# "........B..." = ZOOM), EXTRA = more t_map.py arguments; T_EXEDIR or T_EXE / T_ROM as t_map.py.
H="$(cd "$(dirname "$0")" && pwd)"
out="$1"; [ -n "$out" ] || { sed -n '2,7p' "$0"; exit 2; }
mkdir -p "$out"
PRE=${PRE:-"........B..."}
for h in ${DIRS:-R L U D UR DL UL DR}; do
  F=$(python -I "$H/t_map.py" "$out/fd.png" map:${MAPK:-0} "" "$PRE" --hold=$h:200 $EXTRA | awk '{print $2}'); f0=$((F-330))
  printf '%s rest: ' "$h"; python -I "$H/chk_view.py" "$out/fd.png"
  for t in ${TS:-20 53 99 148 201}; do
    T_DUMP=$((f0+t-1)) python -I "$H/t_map.py" "$out/fda.png" map:${MAPK:-0} "" "$PRE" --hold=$h:200 $EXTRA >/dev/null
    T_DUMP=$((f0+t)) python -I "$H/t_map.py" "$out/fdb.png" map:${MAPK:-0} "" "$PRE" --hold=$h:200 $EXTRA >/dev/null
    printf '  %s +%s: ' "$h" "$t"; python -I "$H/chk_view.py" "$out/fdb.png" "$out/fda.png"
  done
done
