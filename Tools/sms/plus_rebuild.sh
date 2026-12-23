#!/bin/sh
# Rebuild one of our Plus patches and its PC build after a change to its .asm:
#   sh Tools/sms/plus_rebuild.sh ps|gv|mw|gaw
# 1. Tools/sms/<x>_build_patch.py: the .ips / .bps and the patched ROM in ROMs/sms/Patched/
# 2. Phantasy Star Plus only: the [insn_hooks] of Games/sms/ps-plus/game.toml (Tools/sms/ps_find_hooks.py --update)
# 3. the game folder's build.ps1 (recompile + build)
# Stops at the first failure and shows the end of its log: Patches/sms/<Game>/build/patch_log.txt (1),
# Games/sms/<slug>/build_log.txt (3).
P="$(cd "$(dirname "$0")/../.." && pwd)"
case "$1" in
  ps) pat=PhantasyStar; slug=ps-plus;;
  gv) pat=Golvellius; slug=golvellius-plus;;
  mw) pat=MiracleWarriors; slug=miracle-warriors-plus;;
  gaw) pat=GoldenAxeWarrior; slug=golden-axe-warrior-plus;;
  *) sed -n '2,9p' "$0"; exit 2;;
esac
export PATH=/c/msys64/ucrt64/bin:$PATH
cd "$P" || exit 1
mkdir -p "Patches/sms/$pat/build"
log="Patches/sms/$pat/build/patch_log.txt"
python -I "Tools/sms/$1_build_patch.py" > "$log" 2>&1 || { tail -30 "$log"; echo "patch build FAILED"; exit 1; }
if grep -q "^failed:\|ERROR" "$log"; then tail -10 "$log"; echo "patch build FAILED"; exit 1; fi
grep -i "CRC32" "$log" | tail -2
if [ "$1" = ps ]; then
  rel=$(grep '^rom' "Games/sms/$slug/game.toml" | sed 's/^[^"]*"\(.*\)".*/\1/')
  python -I Tools/sms/ps_find_hooks.py "$(cygpath -m "$P/Games/sms/$slug/$rel")" --update "Games/sms/$slug/game.toml" 2>&1 | tail -3
fi
blog="Games/sms/$slug/build_log.txt"
powershell -NoProfile -ExecutionPolicy Bypass -File "Games/sms/$slug/build.ps1" > "$blog" 2>&1 || { tail -40 "$blog"; echo "PC build FAILED"; exit 1; }
tail -3 "$blog"
