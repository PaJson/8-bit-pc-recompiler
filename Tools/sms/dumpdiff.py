"""Compare two runner dumps (--dump-out x.png writes x.png.vram / .cram / .regs / .ram): which tiles, name table
bytes, sprite table bytes, colors, VDP registers and RAM bytes differ (as address ranges).

usage: python -I Tools/sms/dumpdiff.py <a.png> <b.png> [--skip LO-HI ...] [--skip-vram LO-HI ...]
  --skip D8A4-DD23        leave out a RAM range (hex, inclusive), e.g. a work buffer that may hold anything
  --skip-vram 3F00-3FFF   leave out a VRAM range (here the sprite table)
The name table is taken as $3800-$3EFF and the sprite table as $3F00-$3FFF (the usual SMS layout); RAM is $C000-$DFFF.
The last line is ALL SAME or DIFFER."""
import sys


def ranges(addrs, limit=12):
    r = []
    for t in addrs:
        if r and t == r[-1][1] + 1:
            r[-1][1] = t
        else:
            r.append([t, t])
    return " ".join("$%04X-$%04X" % (s, e) if s != e else "$%04X" % s for s, e in r[:limit]) + (" ..." if len(r) > limit else "")


def main():
    argv = sys.argv[1:]
    skips, vskips, args = [], [], []
    while argv:
        x = argv.pop(0)
        if x in ("--skip", "--skip-vram") and argv:
            lo, hi = argv.pop(0).split("-")
            (skips if x == "--skip" else vskips).append((int(lo, 16), int(hi, 16)))
        else:
            args.append(x)
    keep = lambda a, sk: not any(lo <= a <= hi for lo, hi in sk)
    if len(args) != 2:
        sys.exit(__doc__)
    a, b = args
    rd = lambda p, ext: open(p + "." + ext, "rb").read()
    va, vb = rd(a, "vram"), rd(b, "vram")
    ca, cb = rd(a, "cram")[:32], rd(b, "cram")[:32]
    ga, gb = rd(a, "regs")[:11], rd(b, "regs")[:11]
    ra, rb = rd(a, "ram"), rd(b, "ram")
    tiles = [t for t in range(448) if any(va[i] != vb[i] and keep(i, vskips) for i in range(t * 32, t * 32 + 32))]
    parts = [("names", [i for i in range(0x3800, 0x3F00) if va[i] != vb[i] and keep(i, vskips)]),
             ("sprites", [i for i in range(0x3F00, 0x4000) if va[i] != vb[i] and keep(i, vskips)]),
             ("cram", [i for i in range(32) if ca[i] != cb[i]]),
             ("regs", [i for i in range(min(len(ga), len(gb))) if ga[i] != gb[i]]),
             ("ram", [0xC000 + i for i in range(min(len(ra), len(rb))) if ra[i] != rb[i] and keep(0xC000 + i, skips)])]
    print("%-8s %s" % ("tiles", "SAME" if not tiles else "%d differ: %s%s" % (
        len(tiles), " ".join("%03X" % t for t in tiles[:24]), " ..." if len(tiles) > 24 else "")))
    for name, d in parts:
        print("%-8s %s" % (name, "SAME" if not d else "%d differ: %s" % (len(d), ranges(d))))
    print("ALL SAME" if not tiles and not any(d for _, d in parts) else "DIFFER")


if __name__ == "__main__":
    main()
