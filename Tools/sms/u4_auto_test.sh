#!/bin/sh
# Tools/sms/u4_auto_test.sh <outdir> [groups=16] [fights=8]: AUTO BATTLE of Ultima IV on fights without a single key press
# (Tools/sms/u4_auto_test.py): even groups with FIGHT ALL, odd ones with SPARE HARMLESS, 8 groups at a time, about 30 s.
# Expect "problems 0": no fight is lost or stuck, every missile hits the enemy u4_auto.c computed.
P="$(cd "$(dirname "$0")/../.." && pwd)"
. "$P/Tools/game_paths.sh"
out="$1"; groups="${2:-16}"; fights="${3:-8}"
[ -n "$out" ] || { sed -n '2,4p' "$0"; exit 2; }
mkdir -p "$out"; out="$(cd "$out" && pwd)"
rom="$(cygpath -m "$(game_rom ultima-iv)")"; exe="$(game_exe ultima-iv)"
k=0
while [ $k -lt "$groups" ]; do
  d="$out/$k"; rm -rf "$d"; mkdir -p "$d"
  echo "auto_battle = $((1 + k % 2))" > "$d/test.ini"
  ( cd "$d" && n=$(python -I "$P/Tools/sms/u4_auto_test.py" make "$rom" in $k "$fights" | tr -d '\r') &&
    SMS_NO_SAVE=1 SMS_FIXED_R=1 U4_QOL_INI=test.ini U4_AUTO=1 U4_AUTO_LOG=1 \
      "$exe" "$rom" --frames "$n" --press-file in.press.txt --poke-file in.poke.txt > out.txt 2>&1 ) &
  k=$((k + 1))
  [ $((k % 8)) = 0 ] && wait
done
wait
python -I "$P/Tools/sms/u4_auto_test.py" check "$(cygpath -m "$out")"
