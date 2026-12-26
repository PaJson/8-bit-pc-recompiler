"""Phantasy Star Plus MINI MAP: drive the game to a place in a dungeon, press keys, dump the screen on several frames and
check the map in the corner of the view against a reference made here (README.md in this folder).

usage: python -I mini.py <outdir> <IDX:POS[:DIR]> <keys> [frame ...] [options]
       python -I mini.py <outdir> --places=N[:SEED]      N random places on all floors, both ways up, seen or REVEAL = ALL,
                                                         chests and events at random done or not
  IDX:POS:DIR    dungeon IDX at position POS (ps_scenario.py --dungeon), facing DIR (0 north, 1 east, 2 south, 3 west)
  keys           from frame 4900 on, 60 frames apart: U D L R = a step / turn, A / B = buttons, P = PAUSE, '.' = wait
  frame ...      the frames to dump (default: 30 frames after the last key), one run each, at the same time
  --mini=off|north|ahead   MINI MAP (default north)          --reveal   MAP REVEAL = ALL
  --small        FONT = PRISTINE, LETTERS = SMALL            --dark     no light
  --hold=K:F0:F1 key K held from frame F0 to F1              --battles  random battles on (else NONE)
  --random=SEED  random play (ps_scenario.py) instead of keys: menus, battles, everything
  --walk=SEED    random walking instead of keys, now and then a button or PAUSE
  --poke=F:ADDR=VV[,...]   more pokes                        --quiet    only what is wrong
  --scan=F0:F1:STEP        dump every STEP frames from F0 to F1 and print only the changes
env: T_EXEDIR (an exe dir, psplus.py), default the dev tree's build.
Writes <outdir>/<frame>.png and its dump files. Prints for each frame what the corner of the view shows: `map` (it is
the reference's, cell for cell, its tiles and colors are right), `kept` (the one of the position before, while the party turns
or steps), `fade` (the map while the screen fades), `none` (the view without it), `away` (not in a dungeon),
`copy` (the frame ends while the game copies a new picture to the screen: the rows above are new, those below old), or
what is wrong. A letter on the screen in the tiles $0EC-$0FF (LETTERS = SMALL) that is not the letter is wrong too."""
import os
import random
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import psplus  # noqa: E402
sys.path.insert(0, os.path.join(psplus.ROOT, "Tools", "sms"))
import ps_map_inc as inc  # noqa: E402

ROW, COL, N = 1, 22, 7                   # the box's first row and column in the view, the cells across
KINDS = ["FLOOR", "WALL", "UP", "DOWN", "DOOR", "LOCKED", "MAGIC", "SECRET", None, "WALL", "XUP", "XDOWN", "XDOOR",
         "XDOOR", "XDOOR", "SECRET"]     # a cell's value (map.asm CELL_TYPES); 8 = a chest, an event or a pit
TILE0 = 0xEC
GOOD = ("map", "kept", "fade", "none", "away", "copy")


def symbol(ram, objects, cell):
    """MAP's symbol of a cell of the party's floor (map.asm CellTile)"""
    v = ram(0xCB00 + cell) & 15
    if v != 8:
        return KINDS[v]
    floor = ram(0xC30D)
    for o in objects:
        if (o[0], o[1]) != (floor, cell):
            continue
        flag = o[2] | o[3] << 8
        done = flag >= 0xC000 and ram(flag) == 0xFF
        if o[4] >= 2:
            return "FLOOR" if done else "EVENT"
        if flag in inc.HIDDEN_FLAGS:     # hidden at the start: no chest until a script says so
            return "FLOOR" if done else "CHEST"
        return "OPENED" if done else "CHEST"
    return "PIT"


def pictures(src):
    """the name tables of the dungeon view's 38 pictures (table $705F, LABEL_6B62's format)"""
    res = []
    for i in range(38):
        o = 0x705F + 6 * i + 3
        o = src[o] * 0x4000 + ((src[o + 1] | src[o + 2] << 8) & 0x3FFF)
        part = []
        for _ in range(2):                                   # the low bytes, then the high bytes
            b = bytearray()
            while src[o]:
                n = src[o] & 0x7F
                b += src[o + 1:o + 1 + n] if src[o] & 0x80 else src[o + 1:o + 2] * n
                o += 1 + (n if src[o] & 0x80 else 1)
            part.append(b)
            o += 1
        res.append([a | b << 8 for a, b in zip(*part)])
    return res


def picture(vram, pics):
    """the number of the picture on the screen (0 and 6: the view at rest)"""
    now = [vram[0x3800 + 2 * i] | vram[0x3801 + 2 * i] << 8 for i in range(768)]
    return max(range(38), key=lambda k: sum(1 for a, b in zip(now, pics[k]) if a == b))


def reference(ram, objects, ahead, pos=None, facing=None):
    """the 9 x 9 words of the box (for the party at pos, facing that way: else where it is)"""
    d = psplus.defs()
    names = inc.TILE_ORDER
    pos = ram(0xC30C) if pos is None else pos & 255
    facing = (ram(0xC30A) if facing is None else facing) & 3
    at, up = d["FRAME_ATTR_TOP"], facing if ahead else 0
    px, py = pos & 15, pos >> 4
    seen = [ram(d["MapSeen"] + c // 8) >> (c & 7) & 1 for c in range(256)]
    rows = [[d["FRAME_TL"] | at << 8] + [d["FRAME_H"] | at << 8] * N + [d["FRAME_TR"] | (at | 2) << 8]]
    for r in range(N):
        row = [d["FRAME_L"] | d["FRAME_ATTR_L"] << 8]
        for c in range(N):
            dx, dy = c - N // 2, r - N // 2
            dx, dy = [(dx, dy), (-dy, dx), (-dx, -dy), (dy, -dx)][up]
            x, y = px + dx, py + dy
            s = "BLACK"
            if (dx, dy) == (0, 0):
                s = "YOU_" + "NESW"[(facing - up) & 3]
            elif 0 <= x < 16 and 0 <= y < 16 and seen[y * 16 + x]:
                s = symbol(ram, objects, y * 16 + x)
            row.append(TILE0 + names.index(s) | 0x0800)
        rows.append(row + [d["FRAME_R"] | d["FRAME_ATTR_R"] << 8])
    ab = d["FRAME_ATTR_BOTTOM"]
    rows.append([d["FRAME_BL"] | ab << 8] + [d["FRAME_B"] | ab << 8] * N + [d["FRAME_BR"] | (ab | 2) << 8])
    return rows


def words(data, base):
    return [[data[base + 64 * (ROW + r) + 2 * (COL + c)] | data[base + 64 * (ROW + r) + 2 * (COL + c) + 1] << 8
             for c in range(N + 2)] for r in range(N + 2)]


def check(dump, objects, tiles, letters, pics, before):
    """'map', 'none' ... or what is wrong with the corner of the screen in a dump; before = its words in the dump before"""
    ram = psplus.ram(dump)
    ahead = ram(0xC4EA) & 0x18 == 0x10
    vram = open(dump + ".vram", "rb").read()
    cram = open(dump + ".cram", "rb").read()
    d = psplus.defs()
    n = 0
    for i in range(768):
        w = vram[0x3800 + 2 * i] | vram[0x3801 + 2 * i] << 8
        k = (w & 0x1FF) - TILE0
        n += 0 <= k < len(tiles) and not w & 0x800 and vram[(TILE0 + k) * 32:(TILE0 + k) * 32 + 32] != letters[k]
    if n and ram(0xC4EE) & 3 == 3 and ram(0xC202) in (0x0B, 0x0D):
        return "%d small letters are not letters" % n
    if ram(0xC202) != 0x0B:
        return "away"
    screen = words(vram, 0x3800)
    view = words(open(dump + ".ram", "rb").read(), 0x1000)
    if before and screen not in (view, before):
        s, v, b = (sum(x, []) for x in (screen, view, before))
        if any(s[:k] == v[:k] and s[k:] == b[k:] for k in range(1, len(s))):
            return "copy"
    if screen[0][0] != d["FRAME_TL"] | d["FRAME_ATTR_TOP"] << 8:
        ours = sum(1 for r in screen for w in r if w >> 8 == 8 and TILE0 <= (w & 0xFF))
        return "none" if not ours else "%d cells of a map without its frame" % ours
    if not ram(0xC4EA) & 0x18:
        return "a map with MINI MAP = OFF"
    want = reference(ram, objects, ahead)
    bad = [(r, c) for r in range(N + 2) for c in range(N + 2) if screen[r][c] != want[r][c]]
    out = []
    if bad:                                 # a step or a turn: the map of the position before it
        pos, facing = ram(0xC30C), ram(0xC30A) & 3
        step = [-16, 1, 16, -1][facing]
        was = (pos, facing - 1), (pos, facing + 1), (pos - step, facing), (pos + step, facing)
        moving = picture(vram, pics) not in (0, 6)
        if any(screen == reference(ram, objects, ahead, *s) for s in was):
            return "kept" if moving else "kept?"
        if moving:                          # (the last frames of a step: the cells just seen are noted already)
            return "kept" if screen == before else "ends?"
        r, c = bad[0]
        out.append("%d cells differ, first (%d, %d): %04X, not %04X" % (len(bad), r, c, screen[r][c], want[r][c]))
    n = sum(1 for i, t in enumerate(tiles) if vram[(TILE0 + i) * 32:(TILE0 + i) * 32 + 32] != t)
    if n:
        out.append("%d tiles are not the map's" % n)
    if cram[2] != 0x3F:                      # (the text's white: the screen is fading or black)
        return "; ".join(out) if "tiles" in "".join(out) else "fade"
    colors = cave(ram(0xC30D))
    if list(cram[24:24 + len(colors)]) != colors:
        out.append("colors " + cram[24:24 + len(colors)].hex(" ") + ", not " + bytes(colors).hex(" "))
    return "; ".join(out) or "map"


_caves = []


def cave(floor):
    """the map's colors 8-13 on a floor: the cave's own, from the original ROM"""
    if not _caves:
        import ps_build_patch as b
        _caves.append(inc.cave_colors(open(b.find_rom(), "rb").read()))
    sets, floors = _caves[0]
    return inc.mini_colors(sets[floors[floor]])


def data(rom):
    """(MAP's objects, the 20 tiles) from the original ROM and the generator, and the small letters of these tiles (the
    patch build's LowerFont)"""
    import ps_build_patch as b
    src = open(b.find_rom(), "rb").read()
    sym = open(os.path.join(os.path.dirname(psplus.MOVED), "psplus.sym")).read()
    bank, at = re.search(r"^([0-9a-f]+):([0-9a-f]+) LowerFont$", sym, re.M).groups()
    at = int(bank, 16) * 0x4000 + (int(at, 16) & 0x3FFF) + (TILE0 - 0xC0) * 32
    font = open(rom, "rb").read()[at:at + 20 * 32]
    return (inc.find_objects(src), [bytes(t) for _, t in inc._tiles(inc.MINI_PIX)[:inc.MINI_N_TILES]],
            [font[32 * i:32 * i + 32] for i in range(20)], pictures(src))


def scenario(out, where, keys, opts):
    """the press and poke files; returns the frame after the last key"""
    w = where.split(":")
    pre = os.path.join(out, "scn")
    subprocess.run([sys.executable, "-I", os.path.join(psplus.ROOT, "Tools", "sms", "ps_scenario.py"), pre, "--seed", opts.get("random", "1"),
                    "--frames", "30000", "--dungeon", w[0] + ":" + w[1]], check=True, capture_output=True)
    press = [p for p in open(pre + ".press.txt").read().split() if int(p.split(":")[0]) < 4500 or "random" in opts]
    poke = [p for p in open(pre + ".poke.txt").read().split() if int(p.split(":")[0]) <= 4502]
    v = {"off": 0, "north": 0x08, "ahead": 0x10}[opts.get("mini", "north")]
    poke += ["4500:C4EA=%02X" % (v | 1 | (0 if "battles" in opts else 0x80) | (4 if "reveal" in opts else 0))]
    if "small" in opts:
        poke += ["4500:C4EE=03"]
    poke += ["4502:C30A=%02X" % (int(w[2], 0) if len(w) > 2 else 0)]
    if "dark" not in opts:
        poke += ["4501:C4C0=39", "4600:C315=FF"]
    if "poke" in opts:
        poke += opts["poke"].split(",")
    f = 4900
    for k in keys:
        if k != ".":
            press += ["%d:%s" % (f, k), "%d:" % (f + 6)]
        f += 60
    if "walk" in opts:
        rnd, g = random.Random(int(opts["walk"])), 4700
        while g < 30000:
            k = rnd.choice("UUUUUUULLLRRRDDAABP")
            n = rnd.randint(6, 160) if k in "UDLR" else 6
            press += ["%d:%s" % (g, k), "%d:" % (g + n)]
            g += n + rnd.choice((2, 2, 10, 40))
    if "hold" in opts:
        for h in opts["hold"].split(","):
            k, a, b = h.split(":")
            press += ["%s:%s" % (a, k), "%s:" % b]
    press.sort(key=lambda p: int(p.split(":")[0]))
    open(pre + ".p2.txt", "w").write("\n".join(press) + "\n")
    open(pre + ".k2.txt", "w").write("\n".join(poke) + "\n")
    return f, pre


def run(out, pre, frame, exe, rom):
    """start the game up to a frame -> its process"""
    d = os.path.join(out, "%d" % frame)
    return subprocess.Popen([exe, rom, "--hidden", "--mute", "--frames", str(frame + 2), "--press-file", pre + ".p2.txt", "--poke-file",
                             pre + ".k2.txt", "--dump-frame", str(frame), "--dump-out", d + ".png"],
                            env=psplus.run_env(), stdout=subprocess.DEVNULL, stderr=open(d + ".err", "w"), cwd=out)


def places(out, n, seed, exe, rom, ref):
    """n random places, one dump each -> how many are wrong"""
    rnd = random.Random(seed)
    import ps_build_patch as b
    src = open(b.find_rom(), "rb").read()
    lay = inc.find_layouts(src)
    flags = sorted({o[2] | o[3] << 8 for o in ref[0]})
    end, pre = scenario(out, "0:0", "", {})
    press, poke = open(pre + ".p2.txt").read().split(), open(pre + ".k2.txt").read().split()
    jobs, bad, count = [], 0, {}
    for i in range(n):
        while True:
            floor, cell = rnd.randrange(0x3B), rnd.randrange(256)
            v = src[lay + 128 * floor + cell // 2] >> (0 if cell & 1 else 4) & 15
            if v == 0 or (v == 8 and any((o[0], o[1]) == (floor, cell) for o in ref[0])):
                break
        d = os.path.join(out, "%03d" % i)
        os.makedirs(d, exist_ok=True)
        k = [p for p in poke if p.split(":")[1].split("=")[0] not in ("C30D", "C30C", "C30A", "C4EA", "C202")]
        k += ["4500:C4EA=%02X" % (0x81 | rnd.choice((8, 16)) | rnd.choice((0, 4))), "4502:C202=0A"]
        k += ["4502:C30D=%02X" % floor, "4502:C30C=%02X" % cell, "4502:C30A=%02X" % rnd.randrange(4)]
        k += ["4500:%04X=FF" % f for f in flags if f >= 0xC000 and rnd.random() < 0.5]
        open(os.path.join(d, "scn.p2.txt"), "w").write("\n".join(press) + "\n")
        open(os.path.join(d, "scn.k2.txt"), "w").write("\n".join(k) + "\n")
        jobs.append((d, floor, cell))
    many = min(12, max(4, (os.cpu_count() or 8) - 4))
    for i in range(0, n, many):
        ps = [(j, run(j[0], os.path.join(j[0], "scn"), 4640, exe, rom)) for j in jobs[i:i + many]]
        for (d, floor, cell), p in ps:
            p.wait()
            r = check(os.path.join(d, "4640.png"), *ref, None)
            if r == "none":                                  # an event on the spot opened a window or a battle
                r = "event" if psplus.ram(os.path.join(d, "4640.png"))(psplus.defs()["MiniOn"]) == 0 and picture_busy(d) else "no map"
            count[r] = count.get(r, 0) + 1
            if r not in ("map", "event") or p.returncode:
                bad += 1
                print("%s floor %02X cell %02X: %s" % (os.path.basename(d), floor, cell, r))
    print("%d places, %d wrong: %s" % (n, bad, ", ".join("%s %d" % x for x in sorted(count.items()))))
    return bad


def picture_busy(d):
    """something is drawn over the view: a window (the frame's tiles $1F0-$1F7) or an enemy / a person (sprites)"""
    vram = open(os.path.join(d, "4640.png.vram"), "rb").read()
    return any((vram[0x3800 + 2 * i] | vram[0x3801 + 2 * i] << 8) & 0x1F8 == 0x1F0 for i in range(768)) or vram[0x3F00] != 0xD0


def look(out, pre, frames, exe, rom, ref):
    """dump the frames, many at a time -> [(frame, verdict, its misses / [stack] lines)]"""
    many, screen, res = min(12, max(4, (os.cpu_count() or 8) - 4)), None, []
    for i in range(0, len(frames), many):
        ps = [(f, run(out, pre, f, exe, rom)) for f in frames[i:i + many]]
        for f, p in ps:
            p.wait()
            dump = os.path.join(out, "%d.png" % f)
            err = open(os.path.join(out, "%d.err" % f)).read()
            miss = [ln for ln in err.splitlines() if "[stack]" in ln or ("dispatch misses" in ln and not ln.rstrip().endswith(" 0"))]
            if p.returncode:
                miss.append("exit %d" % p.returncode)
            r = check(dump, *ref, screen)
            screen = words(open(dump + ".vram", "rb").read(), 0x3800)
            res.append((f, r, miss))
    return res


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict((a[2:].split("=", 1) + ["1"])[:2] for a in sys.argv[1:] if a.startswith("--"))
    if len(args) < 3 and not (args and "places" in opts):
        sys.exit(__doc__)
    out = os.path.abspath(args[0])
    os.makedirs(out, exist_ok=True)
    if "places" in opts:
        n, seed = (opts["places"] + ":1").split(":")[:2]
        exe, rom = psplus.exe_rom()
        return places(out, int(n), int(seed), exe, rom, data(rom))
    end, pre = scenario(out, args[1], args[2], opts)
    frames = [int(f) for f in args[3:]] or [end - 30]
    if "scan" in opts:
        f0, f1, step = (int(v) for v in opts["scan"].split(":"))
        frames = list(range(f0, f1 + 1, step))
    exe, rom = psplus.exe_rom()
    ref = data(rom)
    bad, shown, count = 0, None, {}
    seen = look(out, pre, frames, exe, rom, ref)
    # the view at rest with the map of the position before: a step has just begun, a few frames later its picture is up;
    # a step's picture with a map of neither position: it ends, a few frames later the new map is there
    more = {f: r for f, r, _ in look(out, pre, [f + k for f, r, _ in seen if r in ("kept?", "ends?") for k in (3, 7)], exe, rom, ref)}
    for f, r, miss in seen:
        if r == "kept?":
            r = "kept" if more[f + 7] == "kept" else "at rest, but the map of the position before"
        elif r == "ends?":
            r = "kept" if "map" in (more[f + 3], more[f + 7]) else "in a step, but not the map of the position before"
        ok = r in GOOD and not miss
        bad += not ok
        count[r if r in GOOD else "wrong"] = count.get(r if r in GOOD else "wrong", 0) + 1
        if not ok or ("quiet" not in opts and ("scan" not in opts or r != shown)):
            shown = r
            ram = psplus.ram(os.path.join(out, "%d.png" % f))
            print("%d: %s  (floor %02X cell %02X dir %d)%s" % (f, r, ram(0xC30D), ram(0xC30C), ram(0xC30A) & 3, " ".join([""] + miss)))
    if "quiet" in opts:
        print("%s %s: %d frames, %d wrong; %s" % (os.path.basename(out), args[1], len(frames), bad,
                                                  ", ".join("%s %d" % (k, count[k]) for k in GOOD if k in count)))
    return bad


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
