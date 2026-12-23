#!/bin/sh
# Every MAP page / view change, frame by frame (chk_frames.py): page switches, a floor's ZOOM in and out (also after
# moving), the full view in and out on a planet and a town. usage: sh frames_all.sh <outdir>
# env: T_EXEDIR (an exe dir, psplus.py) or T_EXE / T_ROM, default the dev tree's build. Takes a few minutes.
H="$(cd "$(dirname "$0")" && pwd)"
out="$1"; [ -n "$out" ] || { sed -n '2,4p' "$0"; exit 2; }
ALL=--poke=4500:C4EA=85                     # MAP REVEAL = ALL
t() { python -I "$H/chk_frames.py" "$out" "$@" 2>&1 | tail -1; }
t sw_pal_cam map:0 '....R' 110
t sw_cam_left map:4 '....L' 260 $ALL
t sw_floor dun:0:0x50 '....R' 60 $ALL
t zoom_in dun:0:0x50 '....B' 40
t zoom_out dun:0:0x50 '....B..A' 40
t zoom_out_d1 dun:0:0x50 '....B..D..A' 40
t zoom_out_d2 dun:0:0x50 '....B..D..D..A' 40
t fv_in_cam map:4 '....B' 100
t fv_in_pal map:0 '....B' 120
t fv_out_cam map:4 '....B...A' 150
t fv_out_pal map:0 '....B...A' 250
