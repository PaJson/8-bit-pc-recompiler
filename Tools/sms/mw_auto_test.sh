#!/bin/sh
# AUTO BATTLE of Miracle Warriors: the patched ROM's own code against the PC build's C version on random battles, and
# both estimates (the least damage, the hardest hit) against the game's damage routines (Tools/sms/mw_auto_test.c):
#   sh Tools/sms/mw_auto_test.sh [battles=300000]
# Needs the patched ROM and Patches/sms/MiracleWarriors/build/mwplus.sym (Tools/sms/mw_build_patch.py makes both).
# Runs with four seeds at the same time. Last line "all the same" = passed.
P="$(cd "$(dirname "$0")/../.." && pwd)"
export PATH=/c/msys64/ucrt64/bin:$PATH
B="$P/Patches/sms/MiracleWarriors/build"
sym() { awk -v n="$1" '$2 == n { split($1, a, ":"); print a[2]; exit }' "$B/mwplus.sym"; }
def() { sed -n "s/^\.DEFINE $1 *\\\$\([0-9A-F]*\).*/\1/p" "$P/Patches/sms/MiracleWarriors/miracle_warriors_plus.asm" | head -1; }
E="$P/Recomp/smsggrecomp"
exe="$B/mw_auto_test.exe"
gcc -O2 -Wall -Wextra -Wno-unused-parameter -DSMS_RUNTIME_NO_CALL_BY_ADDRESS -I "$E/external/z80-recomp-core/include" \
    -I "$E/runner/external/superzazu" -o "$exe" "$P/Tools/sms/mw_auto_test.c" "$P/Common/sms/MiracleWarriors/mw_auto.c" \
    "$E/runner/external/superzazu/z80.c" || exit 1
rom=$(cygpath -m "$B/mwplus.sms" 2>/dev/null || echo "$B/mwplus.sms")
for seed in 1 22 333 4444; do
  "$exe" "$rom" "$(sym AutoDecide)" "$(def AutoSeen)" "$(def Options)" "${1:-300000}" $seed > "$B/mw_auto_test_$seed.txt" 2>&1 &
  eval "p$seed=\$!"
done
ok=0
for seed in 1 22 333 4444; do
  eval "wait \$p$seed" || ok=1
  echo "seed $seed: $(cat "$B/mw_auto_test_$seed.txt")"
done
[ $ok = 0 ] && echo "all the same" || { echo "FAILED"; exit 1; }
