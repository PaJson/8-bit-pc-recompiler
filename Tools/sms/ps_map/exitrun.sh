#!/bin/sh
# Leaving MAP must give back the game as it was: the same cases with two builds, the state after MAP closed compared
# (Tools/sms/dumpdiff.py: tiles, name table, colors, registers, RAM without MAP's work room StatsBuf $D8A4-$DD23; not
# the sprite table, which the game rebuilds). For a change in MAP: build A = one saved before (psplus.py save). The stack's
# bytes ($CA80-$CAFF) are left out: they hold return addresses, which move with the code; its height (SP) must be the same.
#   sh exitrun.sh <outdir> <exe dir A> [exe dir B = the dev tree's build]
# Cases: planets, a town, Scion (from a dungeon), with REVEAL ALL, PAUSE in MAP, a floor's ZOOM, page switches.
H="$(cd "$(dirname "$0")" && pwd)"
out="$1"; A="$2"; B="$3"
[ -n "$A" ] || { sed -n '2,6p' "$0"; exit 2; }
mkdir -p "$out"
SC="--poke=4502:C301=00,4502:C302=05,4502:C305=00,4502:C306=05"      # Scion: entered from its dungeon
ALL="--poke=4500:C4EA=85"
run() {
  n=$1; w=$2; x=$3; shift 3
  mkdir -p "$out/a" "$out/b"
  T_EXEDIR="$A" python -I "$H/t_map.py" "$out/a/$n.png" $w "" "$x" --late=200 "$@" | grep -v "^0 "
  if [ -n "$B" ]; then T_EXEDIR="$B" python -I "$H/t_map.py" "$out/b/$n.png" $w "" "$x" --late=200 "$@" | grep -v "^0 "
  else python -I "$H/t_map.py" "$out/b/$n.png" $w "" "$x" --late=200 "$@" | grep -v "^0 "; fi
  r=$(python -I "$H/../dumpdiff.py" "$out/a/$n.png" "$out/b/$n.png" --skip D8A4-DD23 --skip CA80-CAFF --skip-vram 3F00-3FFF)
  [ "$(grep '^sp=' "$out/a/$n.png.cpu")" = "$(grep '^sp=' "$out/b/$n.png.cpu")" ] || r="$r (the stack's height differs)"
  case "$r" in *"ALL SAME") printf '%-4s ALL SAME\n' "$n";; *) printf '%-4s DIFFER\n%s\n' "$n" "$r";; esac
}
run E5 map:0 "........B..RRDD..A......A"
run E8 map:4 "........B..RRDD..A......A"
run E9 map:13 "........B..LLUU..A......A" $SC
run E10 map:1 "........B..RRDD..A......A"
run E11 map:0 "RRRRRRRRRRRB..DDRR..A......A" $ALL
run E12 map:4 "LLL.B..UULL..A......A" $ALL
run E14 map:0 "........B..RR..P"
run E15 dun:0:0x50 "....B..D..A....A"
run E16 dun:0:0x50 "....B..A..B..A....A"
run E17 map:0 "....R..R..R..A" $ALL
run E18 map:4 "....L..L..A" $ALL
run E19 map:0 "R.B..A......A" $ALL
