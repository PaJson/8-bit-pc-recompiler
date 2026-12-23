"""Check MAP's full view (ZOOM on a planet or town page) in a dump pixel for pixel: the picture shown against the area
drawn from the original ROM alone (tiles, metatiles, screens), with the scroll it was drawn with and the dump's colors.
Black where a planet's quarter is not seen (MapSeen) or outside a town's rectangle. Sprites (their 8 x 8 boxes) and
the hidden column 0 are left out, the frame's edge too while FvFrame is 1.

usage: python -I chk_view.py <dump.png> [dump of the frame before.png]
While the view moves, the picture of frame N was drawn with frame N-1's scroll registers: give both dumps (T_DUMP=N-1
and T_DUMP=N with t_map.py); at rest one dump is enough. Prints the camera, the black pixels and the wrong ones
(none = OK). RAM names (FvCX, FvCY, FvVs, ViewTs, FvTown, FvArea*, MapSeen, FvFrame) come from the patch source."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
import psplus  # noqa: E402
import ps_map_inc as M  # noqa: E402
import ps_build_patch as B  # noqa: E402

if len(sys.argv) < 2:
    sys.exit(__doc__)
Bd = sys.argv[1]
A = sys.argv[2] if len(sys.argv) > 2 else Bd
src = open(B.find_rom(), "rb").read()
RA, RB = psplus.ram(A), psplus.ram(Bd)
regs = open(A + ".regs", "rb").read()
cram = open(Bd + ".cram", "rb").read()
w, h, bpp, rows = psplus.load_png(Bd)
cx, cy, vs = RA("FvCX", 2), RA("FvCY", 2), RA("FvVs")
if A != Bd:                                    # the camera of frame N-1's registers
    lo = (-regs[8]) & 255
    cx = min((((cx & ~255) + k * 256 + lo) & 2047 for k in (-1, 0, 1)),
             key=lambda v: min(abs(v - cx), 2048 - abs(v - cx)))
    dv = ((vs - regs[9] + 112) % 224) - 112
    cy = (cy - dv) % 1536
ts, town = RA("ViewTs"), RA("FvTown")
x0, w2, y0, h2 = RA("FvAreaX0"), RA("FvAreaW2"), RA("FvAreaY0"), RA("FvAreaH2")
seen = [RA(psplus.defs()["MapSeen"] + i) for i in range(32)]
e = M._tileset(src, ts)
mt = e[9] * 0x4000
raw = M._unpack_tiles(src, *(M.OW_TILES if ts < 4 else M.TOWN_TILES))
grid = {}


def meta(mx, my):
    sx, sy = mx >> 4, my // 12
    if (sx, sy) not in grid:
        grid[(sx, sy)] = M._screen(src, ts, sx, sy)
    return grid[(sx, sy)][(my % 12) * 16 + (mx & 15)]


boxes = []
for dmp in (A, Bd):
    v = open(dmp + ".vram", "rb").read()
    for s in range(64):
        y = v[0x3F00 + s]
        if y == 0xD0:
            break
        boxes.append((v[0x3F80 + 2 * s], y + 1))
frame = RB("FvFrame")


def c6(r, g, b):
    return (r * 3 + 127) // 255 | ((g * 3 + 127) // 255) << 2 | ((b * 3 + 127) // 255) << 4


bad = []
nblack = 0
for y in range(192):
    if frame and (y < 8 or y >= 184):
        continue
    for x in range(8, 256):
        if frame and x >= 248:
            continue
        if any(bx <= x < bx + 8 and by <= y < by + 8 for bx, by in boxes):
            continue
        px, py = (cx + x) % 2048, (cy + y) % 1536
        tc, tr = px >> 3, py >> 3
        if town:
            black = not (0 <= tc - x0 < w2 and 0 <= tr - y0 < h2)
        else:
            qx, qy = tc >> 4, (tr >> 1) // 6
            black = not (seen[qy * 2 + qx // 8] >> (qx & 7) & 1)
        if black:
            want = cram[1] & 0x3F
            nblack += 1
        else:
            m = meta(tc >> 1, tr >> 1)
            q = (tr & 1) * 2 + (tc & 1)
            lo_, hi = src[mt + m * 8 + 2 * q], src[mt + m * 8 + 2 * q + 1]
            t = lo_ | (hi & 1) << 8
            yy, xx = py & 7, px & 7
            if hi & 4:
                yy = 7 - yy
            if hi & 2:
                xx = 7 - xx
            o = t * 32 + yy * 4
            idx = sum(((raw[o + k] >> (7 - xx)) & 1) << k for k in range(4))
            want = cram[(16 if hi & 8 else 0) + idx] & 0x3F
        p = rows[y][x * bpp:x * bpp + 3]
        if c6(*p) != want:
            bad.append((x, y))
print("tile set %d %s camera %d %d: black %d, pixels wrong %d %s%s" % (
    ts, "town" if town else "planet", cx, cy, nblack, len(bad), bad[:4], "" if bad else "  OK"))
