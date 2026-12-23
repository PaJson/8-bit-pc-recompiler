#!/bin/sh
# Compare two builds of ONE game, state for state: run both on the same scripted input (SMS_FIXED_R=1, no
# save file) and compare their RAM / VRAM / CRAM hashes every N frames. For changes that must not change
# what the game does (a game.toml cleanup, a refactor, an engine change outside the CPU / VDP paths):
# expect "differ 0". (Recompiled vs --interp is Tools/lockstep.sh.)
#
#   sh Tools/compare_builds.sh <exe A> <exe B> <rom> <outdir> <frames> <press-file> [every=60] [poke-file]
#
# Keep a copy of the old exe before rebuilding (e.g. cp build/<Game>Recomp.exe <scratch>/old.exe; for every game:
# Tools/compare_games.sh). The environment passes through (e.g. PS_QOL_INI=<ini> to compare with options on).
# Prints one line: frames run, dispatch misses and [stack] lines of both, checkpoints and how many differ
# (with the first differing frame). Writes <outdir>/a and <outdir>/b (state.log, coverage.txt, out.txt).
a="$1"; b="$2"; rom="$3"; out="$4"; n="$5"; pf="$6"; every="${7:-60}"; kf="${8:--}"
[ -n "$pf" ] || { echo "usage: sh Tools/compare_builds.sh <exe A> <exe B> <rom> <outdir> <frames> <press-file> [every] [poke-file]"; exit 2; }
abspath() { case "$1" in -|/*|?:*) echo "$1";; *) echo "$(pwd)/$1";; esac; }
a=$(abspath "$a"); b=$(abspath "$b"); rom=$(abspath "$rom"); out=$(abspath "$out"); pf=$(abspath "$pf"); kf=$(abspath "$kf")
w() { cygpath -m "$1" 2>/dev/null || echo "$1"; }
set --
[ "$kf" != "-" ] && set -- --poke-file "$(w "$kf")"
mkdir -p "$out/a" "$out/b"
for k in a b; do
  eval exe=\$$k
  ( cd "$out/$k" && rm -f dispatch_misses.log state.log && SMS_FIXED_R=1 SMS_NO_SAVE=1 SMS_STATE_EVERY=$every \
      SMS_STATE_LOG="$(w "$out/$k/state.log")" SMS_COVERAGE="$(w "$out/$k/coverage.txt")" \
      "$exe" "$(w "$rom")" --frames "$n" --press-file "$(w "$pf")" "$@" > out.txt 2>&1 ) &
done
wait
python -I - "$out" <<'EOF'
import os, re, sys
out = sys.argv[1]
ra = [l.split() for l in open(out + "/a/state.log")]
rb = [l.split() for l in open(out + "/b/state.log")]
n = min(len(ra), len(rb)); diff = [k for k in range(n) if ra[k][1:] != rb[k][1:]]
def info(k):
    t = open(out + "/%s/out.txt" % k, errors="replace").read()
    m = re.search(r"dispatch misses: (\d+)", t); s = re.search(r"stopped after (\d+) frames", t)
    return "frames %s, misses %s, stack %d" % (s.group(1) if s else "?", m.group(1) if m else "?", t.count("[stack]"))
print("A: %s | B: %s | checkpoints %d (%d / %d), differ %d%s" % (info("a"), info("b"), n, len(ra), len(rb), len(diff),
      (", first at frame " + ra[diff[0]][0]) if diff else ""))
EOF
