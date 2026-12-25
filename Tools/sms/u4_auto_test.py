#!/usr/bin/env python3
"""AUTO BATTLE of Ultima IV (Common/sms/UltimaIV/u4_auto.c), used by Tools/sms/u4_auto_test.sh.

  python -I Tools/sms/u4_auto_test.py make "<ROM>" <out-prefix> <seed> <fights>    fights without a key: press / poke files
  python -I Tools/sms/u4_auto_test.py check <outdir>                               reads <outdir>/<seed>/out.txt (U4_AUTO_LOG=1)

make: a party of 1 + seed % 8 (another level per seed), in each fight other enemies and weapons; every fourth fight against
harmless ones. Between two fights 9000 frames pass without input: the party has to do everything by itself.
check: no fight may be lost (evil enemies left on the field) or stuck (not over, and nobody attacks any more; a long one
against Balrons may still run), and each missile must hit the enemy that u4_auto.c's flight() said ("will hit N" / "reached
enemy N")."""
import glob
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import u4_scenario as u                                                        # noqa: E402

FRAMES = 9000
MISSILES = (3, 7, 8, 9, 11, 13, 14)
HARMLESS = (0x90, 0x94, 0x98, 0xB4, 0xCC)
SPOTS = [(0x52, 0x6C), (0x3A, 0x2D), (0x60, 0x90), (0x18, 0x7E), (0x9E, 0x16), (0x68, 0xB6), (0x86, 0x9D), (0x24, 0xDC)]


def make(rom, prefix, seed, fights):
    s = u.Run(5000 + seed)
    w = u.Rom(rom).world()
    x, y = SPOTS[seed % 8]
    while w[y][x & 255] in u.BLOCKED or w[y][(x + 1) & 255] in u.BLOCKED:
        x += 1
    s.party(1 + seed % 8, x, y, level=2 + seed % 6)
    hp = 150 + 100 * (seed % 6)
    for f in range(fights):
        t = s.r.choice(HARMLESS) if f % 4 == 3 else 0x90 + 4 * s.r.randrange(28)
        s.put(0xC651, t, x + 1, y, t, x + 1, y)
        s.put(0xC659, *([0] * 24))
        for i in range(8):
            a = u.PARTY + 29 * i
            s.word(a, hp)
            s.word(a + 2, hp)
            s.put(a + 11, s.r.randrange(16))
            s.put(a + 28, 0x47)
        s.keys("A-", 40)
        s.f += FRAMES
        s.put(0xC600, 0x10)
        s.put(0xC953, x, y)
        s.put(0xC9A0, 0)
        s.f += 170
    print(s.write(prefix))


def check(out):
    won = spared = running = bad = right = 0

    def open_end(name, fight, turns):                           # a fight without an end: still attacking, or stuck?
        if any("attack" in t for t in turns[-16:]):
            return 1, 0
        print("%s: STUCK after %d frames: %s" % (name, FRAMES, fight))
        return 0, 1
    for f in sorted(glob.glob(os.path.join(out, "*", "out.txt"))):
        name = os.path.basename(os.path.dirname(f))
        text = open(f, errors="replace").read()
        if "dispatch misses: 0" not in text or "[stack]" in text:
            print("%s: dispatch misses or a [stack] line" % name)
            bad += 1
        fight = want = None                                     # the fight's first line; the enemy a missile should hit
        turns = []
        for line in text.splitlines():
            if "[u4_auto]" not in line:
                continue
            m = re.search(r"will hit (-?\d+)", line)
            if m:
                want = int(m[1]) if int(re.search(r"weapon (\d+)", line)[1]) in MISSILES else None
                continue
            m = re.search(r"reached enemy (\d+)", line)
            if m or "hero " in line:
                if want is not None:
                    ok = m and int(m[1]) == want
                    right += bool(ok)
                    if not ok:
                        print("%s: a missile should hit enemy %d, %s" % (name, want, "it hit %s" % m[1] if m else "it hit nobody"))
                        bad += 1
                want = None
            if "hero " in line:
                turns.append(line)
            if "battle:" in line:
                if fight:
                    a, b = open_end(name, fight, turns)
                    running, bad = running + a, bad + b
                fight, turns = line, []
            m = re.search(r"over: (\d+) heroes on the field, (\d+) enemies", line)
            if m:
                if int(m[2]) == 0:
                    won += 1
                elif fight and "harmless" in fight:
                    spared += 1
                else:
                    print("%s: LOST %s" % (name, fight))
                    bad += 1
                fight = want = None
        if fight:
            a, b = open_end(name, fight, turns)
            running, bad = running + a, bad + b
    print("won %d, spared %d, still running %d, missiles as computed %d, problems %d" % (won, spared, running, right, bad))
    return 1 if bad else 0


if __name__ == "__main__":
    if len(sys.argv) == 6 and sys.argv[1] == "make":
        make(sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5]))
    elif len(sys.argv) == 3 and sys.argv[1] == "check":
        sys.exit(check(sys.argv[2]))
    else:
        sys.exit(__doc__)
