"""Compare two cases.py output folders, case by case: the picture (m.png), VRAM $0000-$3EFF (tiles and name tables, not
the sprite table), CRAM and the whole save. usage: python -I cmpcases.py <dir A> <dir B>
A change of a tile or a color that no case shows (a dungeon sign on a planet's page) differs in VRAM / CRAM only: "picture
SAME" says that the player sees nothing of it there."""
import glob
import os
import sys

if len(sys.argv) != 3:
    sys.exit(__doc__)
a, b = sys.argv[1], sys.argv[2]
bad = n = pics = 0
names = lambda d: {x for x in os.listdir(d) if not x.startswith("_") and os.path.isdir(os.path.join(d, x))}
for name in sorted(names(a) ^ names(b)):
    print("%-12s only in %s" % (name, "A" if name in names(a) else "B"))
    bad += 1
for name in sorted(names(a) & names(b)):
    n += 1
    sav = [os.path.basename(p) for p in glob.glob(os.path.join(a, name, "*.sav"))]
    msg = []
    for f, lo, hi in [("m.png.vram", 0, 0x3F00), ("m.png.cram", 0, 32)] + [(s, 0, 0x8000) for s in sav]:
        x = open(os.path.join(a, name, f), "rb").read()[lo:hi]
        y = open(os.path.join(b, name, f), "rb").read()[lo:hi]
        d = [i + lo for i in range(min(len(x), len(y))) if x[i] != y[i]]
        if d or len(x) != len(y):
            msg.append("%s: %d bytes differ, first at $%04X..$%04X" % (f.split(".")[-1], len(d), d[0] if d else 0, d[-1] if d else 0))
    pa, pb = (open(os.path.join(d, name, "m.png"), "rb").read() for d in (a, b))
    pics += pa != pb
    print("%-12s %s" % (name, "SAME" if not msg and pa == pb else "picture %s; %s" % ("SAME" if pa == pb else "DIFFERS", "; ".join(msg))))
    bad += bool(msg)
print("ALL SAME (%d cases)" % n if not bad and n else "%d cases differ or are missing (%d compared), %d pictures differ" % (bad, n, pics))
