#!/bin/sh
# Tools/sms/gaw_suite.sh <outdir> [frames=8500] : Golden Axe Warrior lockstep scenarios (recompiled vs --interp).
# Each scenario: New Game (name "A", intro skipped), then at frame 2400 a jump into one room through the game's own
# continue path (pokes: $C0C0/$C0C1 = the room, $C037 = the labyrinth, $C01D = 6), then random input
# (Tools/test_input/rand1-3.txt, shifted) until the end. Rooms: the 10 labyrinth start rooms + 10 overworld rooms.
# Prints one lockstep line per scenario (Tools/lockstep.sh; the stack page $DF00-$DFFF is left out: the
# interrupt-pushed PC differs by timing). Known: s_1F8 drifts by interrupt timing (Docs/notes/golden-axe-warrior.md).
P="$(cd "$(dirname "$0")/../.." && pwd)"
out="$1"; frames="${2:-8500}"
[ -n "$out" ] || { echo "usage: gaw_suite.sh <outdir> [frames]"; exit 2; }
mkdir -p "$out"
base="$out/base.txt"
{   # title: button 2 x3 -> NEW GAME; name "A": button 2, Down x3, Left (wraps to "9"), Down (END), button 2;
    # then button 2 pages through the intro text
    printf "300:B\n310:\n500:B\n510:\n700:B\n710:\n900:B\n910:\n"
    printf "1100:D\n1105:\n1120:D\n1125:\n1140:D\n1145:\n1160:L\n1165:\n1180:D\n1185:\n1220:B\n1225:\n"
    printf "1800:B\n1805:\n1950:B\n1955:\n2100:B\n2105:\n"
} > "$base"
SC="1E4:1 171:2 1F8:3 1F0:4 186:5 187:6 1DB:7 1EA:8 1FC:9 18D:10 A5:0 85:0 96:0 A6:0 47:0 3B:0 C8:0 E9:0 5D:0 2A:0"
k=0
for sc in $SC; do
  room=${sc%%:*}; lab=${sc##*:}; k=$((k+1)); r=$(( (k % 3) + 1 ))
  d="$out/s_$room"; mkdir -p "$d"
  lo=$(printf "%02X" $((0x$room & 255))); hi=$(printf "%02X" $((0x$room >> 8)))
  printf "2400:C0C0=%s\n2400:C0C1=%s\n2400:C037=%02X\n2400:C01D=06\n" $lo $hi $lab > "$d/poke.txt"
  cp "$base" "$d/press.txt"
  awk -F: -v off=$((2500 + k * 37)) -v end="$frames" '/^[0-9]/ { f = $1 + off - 400; if (f >= 2500 && f < end) print f ":" $2 }' \
      "$P/Tools/test_input/rand$r.txt" >> "$d/press.txt"
  ( sh "$P/Tools/lockstep.sh" golden-axe-warrior "$d/ls" "$frames" "$d/press.txt" "$d/poke.txt" 60 DF00-DFFF \
      | sed "s/ ls:/ s_$room:/" > "$d/result.txt" 2>&1 ) &
  while [ $(jobs -r | wc -l) -ge 6 ]; do sleep 1; done
done
wait
cat "$out"/s_*/result.txt
