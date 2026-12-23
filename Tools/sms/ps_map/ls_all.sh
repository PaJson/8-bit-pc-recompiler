#!/bin/sh
# Lockstep (Tools/lockstep.sh: the recompiled build vs --interp) of the five MAP routes in routes/: a town page, Scion
# from its dungeon, a dungeon floor with ZOOM, a planet page, the full view moving. Each should end "final SAME"; during
# MAP's long work a few checkpoints may differ by interrupt timing (single blips that come back together).
#   sh ls_all.sh <outdir>          (the dev tree's build of ps-plus; takes a few minutes)
H="$(cd "$(dirname "$0")" && pwd)"; P="$(cd "$H/../../.." && pwd)"
out="$1"; [ -n "$out" ] || { sed -n '2,5p' "$0"; exit 2; }
r() { sh "$P/Tools/lockstep.sh" ps-plus "$out/$1" "$2" "$H/routes/$1.press.txt" "$H/routes/$1.poke.txt" | tail -1; }
r town 7866
r scion 8766
r dun 10266
r planet 11136
r fv 10206
