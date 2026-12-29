#!/usr/bin/env python3
"""Wonder Boy in Monster Land: do INFINITE JUMPS and INFINITE KEYS do what they say, and can nobody get stuck through them?

  python -I Tools/sms/ml_cheat_test.py <outdir>          about 20 s; needs the ROM and the built game

1. INFINITE KEYS: every gate (the end of a round), without and with its key: without the cheat it opens only with the key; with it always, and the next round
   begins in its own first area (the pyramid's gate in area $0E has no key in the game: without a correction it led to round 6 in an area of round 5).
2. INFINITE JUMPS: pressed once or held down it is the original's jump, dot for dot; pressed again and again he rises to the top of the picture, but not
   through a ceiling; the demo plays as it was recorded.
3. No traps, from the ROM: solid things can be passed from below, so a jump in mid-air could lead into closed places. For every area: all he can get to (the rule of
   ml_jump in ml_qol.c, written again), and from each of these places a way out. A place without one is wrong unless the original has it, too.
4. The running game, all areas, buttons at random with the cheat on: he is never at a place the model does not know (he does get above the picture for a
   moment, with a normal jump off something high; y counts on from 255 there).
Facts: Docs/notes/monster-land.md."""
import glob
import os
import random
import re
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import ml_scenario as M  # noqa: E402

ROM_FILE = (glob.glob(os.path.join(ROOT, "ROMs", "sms", "Wonder Boy in Monster Land*.sms")) or sys.exit("no Monster Land ROM in ROMs/sms"))[0]
EXE = os.path.join(ROOT, "Games", "sms", "wonder-boy-monster-land", "build", "WonderBoyMonsterLandRecomp.exe")
SRC = open(os.path.join(ROOT, "Common", "sms", "MonsterLand", "ml_map.c"), encoding="utf-8").read()
SIDE = {"UP": 0, "DOWN": 1, "LEFT": 2, "RIGHT": 3}
WAYS = [(int(a, 16), SIDE[s], int(lo), int(hi)) for a, s, lo, hi in re.findall(r"\{ (0x[0-9A-F]+), (UP|DOWN|LEFT|RIGHT), (\d+), (\d+), 0x[0-9A-F]+ \}", SRC)]
AREAS = [n for n in M.AREAS if n != 0x3D]                       # (its record is never used)
FLOORS = {0x04: [(0, 48), (48, 48)], 0x06: [(0, 32), (32, 32), (64, 32)], 0x32: [(16 * k, 16) for k in range(5)]}     # first column, columns
TOP, HEAD, STEP = 24, 24, 4
OUT = ""


# ---- the model: a place = (x / 4, y / 8, rows the jump from the ground still rises); y = the line under his feet, 16 = the picture's top ----
def load(n):
    """[(floor, attributes of the 8 x 8 tiles by row and column, x0, x1, bottom, rows above it, entry)]"""
    d = M.Rom(ROM_FILE).d
    a, base = M.Area(d, n), M.bank(n) * 0x4000
    p = base + ((d[0x41A2 + 2 * n] | d[0x41A3 + 2 * n] << 8) & 0x3FFF)
    q, lv = base + ((d[p + 2] | d[p + 3] << 8) & 0x3FFF), []
    while d[q]:
        c = d[q]
        lv += d[q + 1:q + 1 + (c & 0x7F)] if c & 0x80 else [d[q + 1]] * c
        q += 1 + (c & 0x7F if c & 0x80 else 1)
    r = p + 10
    for _ in range(2):
        r += 1 + 5 * d[r]
    for size in (4, 4, 3, 7):
        r += 1 + size * d[r]
    own = 13 * 0x4000 + ((d[0x416A + 4 * d[r]] | d[0x416B + 4 * d[r]] << 8) & 0x3FFF) - 0xA0
    n1 = 16 if a.tall else 11
    k = len(lv) // n1
    cols, rows = (16, k) if a.tall else (k, 11)
    at = [[0] * (2 * cols) for _ in range(2 * rows)]
    for i, b in enumerate(lv[:k * n1]):
        c, w = (i % n1, i // n1) if a.tall else (i // n1, i % n1)
        t = (13 * 0x4000 + 0x08A3 if b < 0x14 else own) + 8 * b
        for y in (0, 1):
            for x in (0, 1):
                at[2 * w + y][2 * c + x] = d[t + 2 * (2 * y + x) + 1]
    first, last = (a.left + 1) // 2, (a.right + 32) // 2
    floors = FLOORS.get(n) or [(0, 16) if a.tall else (first, last - first)]
    sx, sy = (a.x, 16 * a.cam + a.y) if a.tall else (8 * a.cam + a.x, a.y)
    return [(at, 16 * c0 + 12, 16 * (c0 + w) - 12, 16 + 16 * rows, 11 * (len(floors) - 1 - f if n == 0x32 else f) if len(floors) > 1 else 0, (sx, sy)) for f, (c0, w) in enumerate(floors)]


def explore(job):
    """(area, cheat, jump): [({places (x / 4, y / 8)}, {those without a way out})] by floor"""
    n, cheat, jump = job
    ways, out = [w[1:] for w in WAYS if w[0] == n], []
    ups = {c for s, lo, hi in ways if s == 0 for c in range(lo, hi + 1)}
    for at, x0, x1, bottom, above, (sx, sy) in load(n):
        height, ny = len(at), bottom // 8 + 3

        def tile(x, y):
            r, c = (y - 16) >> 3, x >> 3
            return at[r][c] if 0 <= r < height and 0 <= c < len(at[0]) else 0
        xs = range(x0 // STEP, x1 // STEP + 1)
        wide = {i: [bool((tile(STEP * i - 8, 8 * j) | tile(STEP * i + 7, 8 * j)) & 0x20) for j in range(ny)] for i in xs}       # the row that begins at 8 j
        left = {i: [bool(tile(STEP * i - 10, 8 * j - 4) & 0x20) for j in range(ny)] for i in xs}
        right = {i: [bool(tile(STEP * i + 9, 8 * j - 4) & 0x20) for j in range(ny)] for i in xs}
        ladder = {i: [tile(STEP * i, 8 * j - 4) & 0xC0 == 0x80 for j in range(ny)] for i in xs}

        def nexts(q):
            i, j, h = q
            o, w = [], wide[i]
            if not left[i][j] and i - 1 in wide:
                o.append((i - 1, j, h))
            if not right[i][j] and i + 1 in wide:
                o.append((i + 1, j, h))
            if ladder[i][j] and j > 2:
                o.append((i, j - 1, 0))
            if h:                                               # the jump from the ground: up through everything
                o.append((i, j, 0))
                if j > 2:
                    o.append((i, j - 1, h - 1))
            elif w[j]:
                o.append((i, j, jump))
                return o
            elif j < ny - 2:
                o.append((i, j + 1, 0))
            if cheat and not (w[j - 1] or w[j - 2] or w[j - 3] or w[j - 4]) and (8 * j - 8 >= TOP or (i * STEP // 16 in ups and j > 1)):
                o.append((i, j - 1, 0))
            return o

        def way_out(i, j):
            x, y, w = STEP * i, 8 * j, wide[i]
            row, col = (y - 17) // 16 + above, x // 16
            return ((w[j] and tile(x, y - 12) & 0xE0 == 0x40) or ladder[i][j] or (n in FLOORS and y >= bottom) or any(
                (s == 3 and i >= xs[-1] - 1 and lo <= row <= hi) or (s == 2 and i <= xs[0] + 1 and lo <= row <= hi) or
                (s == 1 and y >= bottom and lo <= col <= hi) or (s == 0 and y <= TOP + 8 and lo <= col <= hi) for s, lo, hi in ways))
        if n not in FLOORS or x0 - 12 <= sx < x1 + 12:
            todo = [(min(max(sx // STEP, xs[0]), xs[-1]), (sy + 4) // 8, 0)]
        else:                                                   # another floor: from above, or up a ladder
            todo = [(i, 4, 0) for i in xs if not wide[i][3] and not wide[i][4]] + [(i, bottom // 8 - 1, jump) for i in xs if ladder[i][bottom // 8 - 1]]
        seen, back = set(todo), {}
        while todo:
            q = todo.pop()
            for z in nexts(q):
                back.setdefault(z, []).append(q)
                if z not in seen:
                    seen.add(z)
                    todo.append(z)
        good = {q for q in seen if way_out(q[0], q[1])}
        todo = list(good)
        while todo:
            for q in back.get(todo.pop(), ()):
                if q not in good:
                    good.add(q)
                    todo.append(q)
        out.append(({q[:2] for q in seen}, {q[:2] for q in seen - good}))
    return out


# ---- the running game ----
def alone(s, f0, f1):
    """no enemies from picture f0 to f1"""
    s.poke += [(k, 0xC683 + 64 * i, 0) for k in range(f0, f1, 4) for i in range(15)]


def run(name, s, extra=0, **options):
    """{frame: (round, area, step, camera, x, y on the screen, speed x, y, what he does, key)}"""
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    s.write(os.path.join(d, "in"))
    with open(os.path.join(d, "test.ini"), "w") as f:
        f.write("".join("%s = %d\n" % o for o in options.items()))
    env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0", ML_QOL_INI="test.ini", ML_POS="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])
    r = subprocess.run([EXE, ROM_FILE, "--frames", str(s.f + extra), "--press-file", os.path.join(d, "in.press.txt"), "--poke-file", os.path.join(d, "in.poke.txt")],
                       cwd=d, env=env, capture_output=True, text=True, errors="replace")
    if "stopped after %d frames; dispatch misses: 0" % (s.f + extra) not in r.stderr:
        sys.exit("%s: did not run to its end: %s" % (name, r.stderr[-300:]))
    out = {}
    for line in r.stderr.splitlines():
        if line.startswith("[ml_pos]"):
            v = line.split()[1:]
            out[int(v[0])] = tuple(int(q, 16 if i in (1, 8) else 10) for i, q in enumerate(v[1:]))
    return out


def gate(rom, area, d, key, cheat):
    """what comes after UP at the gate: (round, area), None = still there"""
    s = M.Run(1, rom)
    s.new_game()
    s.hero(4)
    s.area(area)
    cam, y, x = rom.areas[area].spot(d)
    s.put(0xC10F, cam, cam)
    s.put(0xC1C0, 1, 0, 2)                                      # (the mantle: nothing hurts him)
    s.at(cam, y, x)
    s.f += 14
    s.put(0xC1BF, key)
    s.life()
    s.key("U", 6, 40)
    s.f += 700
    last = run("gate_%02X_%d%d" % (area, key, cheat), s, infinite_keys=cheat)[s.f - 1]
    return None if last[1] == area and last[2] == 0 else last[:2]


def jumps(name, rom, area, keys, gear=4, **options):
    s = M.Run(1, rom)
    s.new_game()
    s.hero(gear, 0)
    s.put(0xC1A7, 0, 0)
    s.area(area)
    s.f += 40
    at = s.f
    alone(s, at - 30, at + 200)
    for k in keys:
        s.key(*k)
    s.f = at + 200
    r = run(name, s, **options)
    return [(8 * r[k][3] + r[k][4], *r[k][5:9]) for k in range(at, at + 200)]


def wild(job):
    """buttons at random in one area, with the cheat: [(area, x, y, y on the screen)] where he was while he played"""
    n, rom = job
    s = M.Run(900 + n, rom)
    s.new_game()
    s.hero(4, 0)
    s.area(n)
    a, r = rom.areas[n], random.Random(n)
    if a.tall:
        s.put(0xC106, a.cam)                                    # (the way into the area sets it in the game: the jump of a test does not)
    end = s.f + 1500
    alone(s, s.f - 20, end)
    s.poke += [(k, a, 0) for k in range(s.f - 20, end, 8) for a in (0xC1A7, 0xC1C0)]                    # (no wing boots, no mantle)
    way = "L" if a.goal < a.left + (a.right - a.left) // 2 else "R"
    while s.f < end:
        side = r.choice((way, way, way, "L", "R", ""))
        for _ in range(r.randint(1, 9)):
            s.key(side + "B", 4, r.randint(6, 20))
            s.press[-1] = (s.press[-1][0], side)                # (he keeps walking)
    s.f = end
    return sorted({(v[1], v[4], 16 * v[3] + v[5], v[5]) if rom.areas[v[1]].tall else (v[1], 8 * v[3] + v[4], v[5], v[5]) for f, v in run("wild_%02X" % n, s, infinite_jumps=1, infinite_life=1, infinite_time=1).items() if f > end - 1480 and v[2] == 0 and v[0]})


def state(name, cheat):
    """the demo, state for state"""
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "test.ini"), "w") as f:
        f.write("infinite_jumps = %d\ninfinite_keys = %d\n" % (cheat, cheat))
    env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0", ML_QOL_INI="test.ini", SMS_STATE_EVERY="1", SMS_STATE_LOG=os.path.join(d, "state.log"), PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])
    subprocess.run([EXE, ROM_FILE, "--frames", "5000"], cwd=d, env=env, capture_output=True)
    return open(os.path.join(d, "state.log")).read()


def main():
    global OUT
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    OUT = os.path.abspath(sys.argv[1])
    os.makedirs(OUT, exist_ok=True)
    rom, wrong = M.Rom(ROM_FILE), 0

    def say(what, bad, good):
        nonlocal wrong
        wrong += len(bad)
        print("%s: %s" % (what, "; ".join(sorted(bad)[:12]) or good))
    with ProcessPoolExecutor(12) as model, ThreadPoolExecutor(6) as game:
        places = {j: model.submit(explore, j) for j in [(n, c, h) for n in AREAS for c in (True, False) for h in (5, 7)]}
        gates = {(a, d, k, c): game.submit(gate, rom, a, d, k, c) for a, d in rom.doors((0xFF,)) for k in (0, 1) for c in (0, 1)}
        one, held, many = [("B", 6, 6)], [("B", 90, 90)], [("B", 4, 14)] * 8
        curves = {(a, k, g, c): game.submit(jumps, "jump_%02X_%s_%d%d" % (a, k, g, c), rom, a, keys, g, infinite_jumps=c)
                  for a in (0x01, 0x27) for k, keys in (("one", one), ("held", held), ("many", many)) for g in (0, 4) for c in (0, 1)}
        walks = [game.submit(wild, (n, rom)) for n in AREAS]
        demo = [game.submit(state, "demo_%d" % c, c) for c in (0, 1)]
        bad = set()
        for (a, d, k, c), r in gates.items():
            first = {n: min(x for x in M.AREAS if M.round_of(x) == n) for n in range(1, 13)}
            want = (M.round_of(a) + 1, first[M.round_of(a) + 1]) if k or c else None
            if r.result() != want and (a, k, c) not in ((0x0E, 1, 0), (0x0E, 1, 1)):           # (the pyramid's gate with a key: that cannot be)
                bad.add("gate of area %02X, key %d, cheat %d: %s, not %s" % (a, k, c, r.result(), want))
        say("1. gates", bad, "%d gates, each opens with its key or with the cheat and leads to the next round" % len({q[0] for q in gates}))
        bad = set()
        for a, floor, least in ((0x01, 176, TOP), (0x27, 144, 80 + HEAD)):
            for g in (0, 4):
                for k in ("one", "held"):
                    if curves[a, k, g, 0].result() != curves[a, k, g, 1].result():
                        bad.add("area %02X, boots %d, %s: not the original's jump" % (a, g, k))
                off, on = (min(v[1] for v in curves[a, "many", g, c].result()) for c in (0, 1))
                top = min(v[1] for v in curves[a, "one", g, 0].result())
                if off != top or on != min(least, top) or curves[a, "many", g, 1].result()[-1][1] != floor:
                    bad.add("area %02X, boots %d, pressed eight times: up to %d (cheat off %d), not %d" % (a, g, on, off, min(least, top)))
        if demo[0].result() != demo[1].result() or not demo[0].result():
            bad.add("the demo is not the same")
        say("2. jumps", bad, "once or held = the original; again and again = up to the top of the picture, in the castle up to the ceiling; the demo is the same")
        bad, new, same, known = set(), 0, 0, {}
        for (n, c, h), r in places.items():
            for f, (seen, stuck) in enumerate(r.result()):
                if c:
                    known.setdefault(n, set()).update(seen)
                    more = stuck - places[n, False, h].result()[f][1]
                    new, same = new + len(seen), same + len(stuck) - len(more)
                    if more:
                        bad.add("area %02X floor %d, jump of %d rows: %d places without a way out, e.g. x %d y %d" % (n, f, h, len(more), STEP * min(more)[0], 8 * min(more)[1]))
        say("3. traps", bad, "%d places in %d areas, none without a way out that the original does not have (%d)" % (new, len(AREAS), same))
        bad, count = {}, 0
        for r in walks:
            for n, x, y, sy in r.result():
                count += 16 <= sy < 0xC0                        # (from a cloud he jumps out of the picture for a moment)
                if 16 <= sy < 0xC0 and not any((i, j) in known[n] for i in (x // 4 - 1, x // 4, x // 4 + 1, x // 4 + 2) for j in (y // 8, y // 8 + 1)):
                    bad.setdefault(n, []).append((x, y))
        say("4. at random", {"area %02X: %d places the model does not know, e.g. %s" % (n, len(v), v[:3]) for n, v in bad.items()}, "%d places in the running game, the model knows them all" % count)
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
