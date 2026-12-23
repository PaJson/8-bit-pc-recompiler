"""Check a MAP page in a dump (t_map.py) against Tools/sms/ps_map_inc.py's reference, made from the original ROM alone.

usage: python -I chk_page.py <dump.png> [area name | planet:K] [pic]
  no area: the one the dump shows (ViewA; a planet = its picture)
  a town page (default): the half-size tiles at $000-, the background colors and every cell of rows 1-22 of the name
      table the VDP shows (register 2): the area's metatiles (attribute 0), MT_BLACK / MAP_ATTR outside the area, the
      frame's sides (FRAME_L / FRAME_R) in columns 0 and 31
  pic: a planet page's picture tiles (a quarter not seen is black: only the tiles that are not all color 0 count)
Prints OK or BAD with the first differences. The RAM names (ViewOX, ViewOY, MapSeen) and the tile names come from
the patch source and the patch build's moved.inc (psplus.py)."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
import psplus  # noqa: E402
import ps_map_inc as M  # noqa: E402
import ps_build_patch as B  # noqa: E402

args = sys.argv[1:]
if not args:
    sys.exit(__doc__)
dump = args[0]
which = args[1] if len(args) > 1 else "-"
mode = args[2] if len(args) > 2 else "town"
D = psplus.defs()
src = open(B.find_rom(), "rb").read()
vram = open(dump + ".vram", "rb").read()
cram = open(dump + ".cram", "rb").read()
regs = open(dump + ".regs", "rb").read()
R = psplus.ram(dump)
areas = M.view_areas(src, B.view_towns(src))
if which == "-":
    k = R("ViewA")
    mode = "pic" if k < 3 else "town"
else:
    k = int(which[7:]) if which.startswith("planet:") else [i for i, a in enumerate(areas) if a[0] == which][0]
a = areas[k]
print("area %d %s, %s" % (k, a[0], "its picture" if mode == "pic" else "the page"))
b = M.view_build(src, a)
bad = []
if list(cram[0:16]) != list(b["colors"]):
    bad.append("colors %s, want %s" % (list(cram[0:16]), list(b["colors"])))
seen = bytes(R(D["MapSeen"] + i) for i in range(32))
if mode == "pic":
    img = M.planet_picture(src, b)
    for y in range(96):
        for x in range(128):
            tx = x // 8
            if not (seen[(y // 6) * 2 + tx // 8] >> (tx & 7)) & 1:
                img[y][x] = 1
    shown = diff = 0
    for ty in range(12):
        for tx in range(16):
            t = ty * 16 + tx
            data = vram[t * 32:t * 32 + 32]
            if data == bytes([255, 0, 0, 0] * 8):
                continue
            shown += 1
            exp = bytes(sum(((img[ty * 8 + y][tx * 8 + x] >> p) & 1) << (7 - x) for x in range(8))
                        for y in range(8) for p in range(4))
            if data != exp:
                diff += 1
                if diff <= 4:
                    bad.append("picture tile %d" % t)
    print("picture tiles shown %d, differ %d" % (shown, diff))
else:
    for i, t in enumerate(b["tiles"]):
        if vram[i * 32:i * 32 + 32] != t:
            bad.append("tile %d" % i)
    nt = (regs[2] & 0x0E) << 10
    s8 = lambda v: v - 256 if v > 127 else v
    ox, oy = s8(R("ViewOX")), s8(R("ViewOY"))
    name, ts, x0, y0, x1, y1, planet, place, wrap = a
    W, H = (x1 - x0 + 1) * 16, (y1 - y0 + 1) * 12
    scr = {}

    def mt(mx, my):
        sx, sy = x0 + mx // 16, y0 + my // 12
        if (sx, sy) not in scr:
            scr[sx, sy] = M._screen(src, ts, sx, sy)
        return scr[sx, sy][(my % 12) * 16 + mx % 16]
    cells = black = wrong = 0
    for r in range(1, 23):
        for c in range(32):
            got = (vram[nt + r * 64 + c * 2], vram[nt + r * 64 + c * 2 + 1])
            mx, my = ox + c, oy + r
            if c in (0, 31):
                exp = (D["FRAME_L"], D["FRAME_ATTR_L"]) if c == 0 else (D["FRAME_R"], D["FRAME_ATTR_R"])
            elif 0 <= mx < W and 0 <= my < H:
                exp = (b["mtmap"][mt(mx, my)], 0)
                cells += 1
            else:
                exp = (D["MT_BLACK"], D["MAP_ATTR"])
                black += 1
            if got != exp:
                wrong += 1
                if wrong <= 5:
                    print("  row %d column %d: %s, want %s" % (r, c, got, exp))
    print("name table $%04X  ViewOX %d ViewOY %d  cells: %d of the area, %d black, %d wrong" % (nt, ox, oy, cells, black, wrong))
    print("tiles %d checked" % len(b["tiles"]))
    if wrong:
        bad.append("%d cells wrong" % wrong)
print("OK" if not bad else "BAD: " + "; ".join(bad[:8]))
