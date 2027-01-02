#!/bin/sh
# Two builds of one game (an old exe kept before an option-code change, the new one) against each other, for the F1
# options (Common/sms/<Game>/*_qol.c, Common/sms/Shared/qol.c): testing.md "Option code changed".
#   sh Tools/sms/option_check.sh shots <exe A> <exe B> <slug> <outdir> [ini]
#       every F1 page opened at frame 300 (<PRE>_HUD_OPEN / _HUD_PAGE) in a hidden window, its picture taken
#       (SMS_WINDOW_SHOT): the pages show each option's value, so this also checks that both read the ini alike
#   sh Tools/sms/option_check.sh save <exe A> <exe B> <slug> <outdir> [ini]
#       both load the ini, open and close F1 (that saves it) and the saved files are compared key by key
# ini: none (default), a name in Tools/sms/test_ini/ (gaw_a: every option changed, gaw_b: edge values, ...) or a file.
# Prints one line: SAME, or what differs (pictures: <outdir>/<ini>/a_<page>.ppm, b_<page>.ppm; Tools/ppm2png.py).
# The pages per game are listed below (PAGES="..." overrides them): update the list when F1's pages change.
P="$(cd "$(dirname "$0")/../.." && pwd)"
. "$P/Tools/game_paths.sh"
mode="$1"; A="$2"; B="$3"; g="$4"; out="$5"; ini="${6:-none}"
case "$mode" in shots|save) ;; *) sed -n '2,12p' "$0"; exit 2;; esac
[ -n "$out" ] || { sed -n '2,12p' "$0"; exit 2; }
case $g in
  golden-axe-warrior*) pre=GAW; file=gaw_qol.ini;;
  golvellius*) pre=GV; file=gv_qol.ini;;
  miracle-warriors*) pre=MW; file=mw_qol.ini;;
  ps-*) pre=PS; file=ps_qol.ini;;
  ultima-iv*) pre=U4; file=u4_qol.ini;;
  wonder-boy-3*) pre=WB3; file=wb3_qol.ini;;
  ys*) pre=YS; file=ys_qol.ini;;
  wonder-boy-monster-land*) pre=ML; file=ml_qol.ini;;
  wonder-boy-monster-world*) pre=MW5; file=mw5_qol.ini;;
  *) echo "$g: no F1 options"; exit 2;;
esac
pages="$PAGES"
[ -n "$pages" ] || case $g in
  golden-axe-warrior) pages="MAP MULTIPLIERS TRAVEL HELPERS CHEATS DISPLAY SOUND";;
  golden-axe-warrior-plus) pages="MAP TRAVEL DISPLAY SOUND";;
  miracle-warriors) pages="MAP MULTIPLIERS TRAVEL HELPERS CHEATS DISPLAY SOUND";;
  miracle-warriors-plus) pages="MAP DISPLAY SOUND";;
  golvellius) pages="MAP MULTIPLIERS TRAVEL HELPERS CHEATS FIXES DISPLAY SOUND";;
  golvellius-plus) pages="MAP TRAVEL DISPLAY SOUND";;
  ps-*) pages="0 2 3 4 5 6 7 8 9";;          # Phantasy Star opens its pages by number
  ultima-iv) pages="MAP NOTEBOOK SPELLS MOONGATES VIRTUES MULTIPLIERS TRAVEL HELPERS CHEATS DISPLAY SOUND";;
  wonder-boy-3) pages="MAP PASSWORDS MULTIPLIERS HELPERS CHEATS FORMS DISPLAY SOUND";;
  ys) pages="MAP MULTIPLIERS CHEATS FIXES DISPLAY SOUND";;
  wonder-boy-monster-land) pages="MAP CONTINUE MULTIPLIERS HELPERS CHEATS DISPLAY SOUND";;
  wonder-boy-monster-world) pages="MAP PASSWORDS MULTIPLIERS HELPERS CHEATS DISPLAY SOUND";;
esac
case "$ini" in
  none) src=""; tag=none;;
  */*|*.ini) src="$ini"; tag=$(basename "$ini" .ini);;
  *) src="$P/Tools/sms/test_ini/$ini.ini"; tag="$ini";;
esac
[ -z "$src" ] || [ -f "$src" ] || { echo "no ini $src"; exit 2; }
rom=$(game_rom "$g")
o="$out/$tag"; rm -rf "$o"; mkdir -p "$o"
w() { cygpath -m "$1"; }
if [ "$mode" = shots ]; then
  for k in a b; do
    [ $k = a ] && exe="$A" || exe="$B"
    for p in $pages; do
      d="$o/run_$k"; rm -rf "$d"; mkdir -p "$d"
      if [ -n "$src" ]; then cp "$src" "$d/test.ini"; fi
      ( cd "$d" && env SMS_NO_SAVE=1 SMS_FIXED_R=1 ${pre}_QOL_INI="$(w "$d/test.ini")" ${pre}_HUD_OPEN=300 ${pre}_HUD_PAGE=$p \
          SMS_WINDOW_SHOT="$(w "$o/${k}_$p.ppm")" SMS_WINDOW_SHOT_GFRAME=300 SMS_WINDOW_SHOT_SKIP=8 SMS_WINDOW_SHOT_EXIT=1 \
          timeout 60 "$exe" "$rom" --window 3 --hidden --speed 40 --frames 2000 > "$o/${k}_$p.txt" 2>&1 )
    done
  done
  bad=""; miss=""
  for p in $pages; do
    if [ ! -f "$o/a_$p.ppm" ] || [ ! -f "$o/b_$p.ppm" ]; then miss="$miss $p"
    elif ! cmp -s "$o/a_$p.ppm" "$o/b_$p.ppm"; then bad="$bad $p"; fi
  done
  n=$(echo $pages | wc -w)
  printf '%-24s %-6s pages %d: %s%s\n' "$g" "$tag" "$n" "$([ -z "$bad$miss" ] && echo SAME || echo "DIFFER$bad")" "${miss:+ MISSING$miss}"
  exit 0
fi
for k in a b; do                                   # save
  [ $k = a ] && exe="$A" || exe="$B"
  d="$o/$k"; mkdir -p "$d/saves"
  if [ -n "$src" ]; then cp "$src" "$d/test.ini"; fi
  ( cd "$d" && env SMS_FIXED_R=1 SMS_SAVE_DIR="$(w "$d/saves")" ${pre}_QOL_INI="$(w "$d/test.ini")" \
      SMS_TEST_KEYS="300:F1,300:F1" timeout 60 "$exe" "$rom" --window 3 --hidden --speed 40 --frames 600 > out.txt 2>&1 )
done
python -I - "$o" "$g" "$tag" <<'EOF'
import os, sys
o, g, tag = sys.argv[1:4]
def parse(p):
    if not os.path.isfile(p):
        return None, None
    d, c = {}, {}
    for line in open(p):
        if line.lstrip().startswith((";", "#")) or "=" not in line:
            continue
        k, rest = line.split("=", 1)
        v, _, com = rest.partition(";")
        k, v = k.strip(), v.strip()
        try:
            v = float(v)
        except ValueError:
            pass
        d[k] = v
        c[k] = com.strip()
    return d, c
a, ac = parse(o + "/a/test.ini")
b, bc = parse(o + "/b/test.ini")
if a is None or b is None:
    print("%-24s %-6s NO FILE (A %s, B %s)" % (g, tag, a is not None, b is not None))
    sys.exit()
only_a, only_b = sorted(set(a) - set(b)), sorted(set(b) - set(a))
vals = sorted(k for k in set(a) & set(b) if a[k] != b[k])
coms = sorted(k for k in set(a) & set(b) if ac[k] != bc[k])
ok = not (only_a or only_b or vals or coms)
print("%-24s %-6s keys %d: %s%s%s%s%s" % (g, tag, len(a), "SAME" if ok else "DIFFER",
      (" A-only " + ",".join(only_a)) if only_a else "", (" B-only " + ",".join(only_b)) if only_b else "",
      (" values " + ",".join("%s %s/%s" % (k, a[k], b[k]) for k in vals)) if vals else "",
      (" comments " + ",".join(coms)) if coms else ""))
EOF
