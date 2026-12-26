#!/usr/bin/env python3
"""Ultima IV, the map's EXPLORED: can every town and every dungeon floor reach 100 % by playing? Do complete places get their check mark?

  python -I Tools/sms/u4_map_test.py <outdir>          about 10 s; needs the ROM and the built game

1. From the ROM alone, without the program's code: where the party can get to (the gates, stairs and ladders, people who never move, battle rooms
   with their switches, the altar rooms between the dungeons, the Abyss' altars, the spells Up, Down and Dispell) and what it sees from there.
2. The program's own count (u4_map.c, U4_MAP_CHECK=1) must be the same for all 81 maps.
3. The running game: the party is put on each of those squares; every map must end at 100 %.
4. The check marks: three save slots, saved by the game, get maps written here (all that can be seen; one square of each place missing; one floor
   of each place missing); the game loads them and must count the complete places right.
Formats: Docs/notes/ultima-iv.md. Directions as in the ROM: 0 left, 1 up, 2 right, 3 down."""
import glob
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import u4_scenario as U  # noqa: E402

NAMES = ["", "LORD BRITISH'S CASTLE", "LORD BRITISH'S CASTLE, UPPER FLOOR", "THE LYCAEUM", "EMPATH ABBEY", "SERPENT'S HOLD", "MOONGLOW", "BRITAIN",
         "JHELOM", "YEW", "MINOC", "TRINSIC", "SKARA BRAE", "MAGINCIA", "PAWS", "BUCCANEER'S DEN", "VESPER", "COVE"]
DUNGEONS = ["DECEIT", "DESPISE", "DESTARD", "WRONG", "COVETOUS", "SHAME", "HYTHLOTH", "THE ABYSS"]
STEP = [(-1, 0), (0, -1), (1, 0), (0, 1)]
RAY = [(0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1)]

ROM_FILE = (glob.glob(os.path.join(ROOT, "ROMs", "sms", "Ultima IV*.sms")) or sys.exit("no Ultima IV ROM in ROMs/sms"))[0]
EXE = os.path.join(ROOT, "Games", "sms", "ultima-iv", "build", "UltimaIvRecomp.exe")
D = open(ROM_FILE, "rb").read()


def rb(bank, a):
    return D[bank * 0x4000 + (a & 0x3FFF)]


def rw(bank, a):
    return rb(bank, a) | rb(bank, a + 1) << 8


def unpack(bank, p, n):
    out = []
    while True:
        c = rb(bank, p)
        if not c:
            return (out + [0] * n)[:n]
        if c & 0x80:
            out += [rb(bank, p + 1 + i) for i in range(c & 0x7F)]
            p += 1 + (c & 0x7F)
        else:
            out += [rb(bank, p + 1)] * c
            p += 2


PLACE = {n: unpack(15, rw(15, 0x8077 + 2 * n) + 256, 1024) for n in range(1, 18)}
BANK = [rb(0, 0x2A81 + 3 * n) for n in range(8)]
LIST = [rw(0, 0x2A82 + 3 * n) for n in range(8)]
CELLS = [unpack(BANK[n], rw(BANK[n], LIST[n]), 2048) for n in range(8)]
PICTURE = [rb(16, 0x8200 + t) & 15 for t in range(256)]
WALK = set(D[0x3EC8:0x3EC8 + 39]) | {0x45}                      # (0x45: the spell Dispell takes a lightning field away)
STOPS = {6, 8, 0x49, 0x7E, 0x7F, 0x3A, 0x3B, 0x70}              # what one cannot look past in a town


# ---- towns and castles ----
def way_in(n):
    return (3, 3) if n == 2 else (15, 30) if n <= 5 else (1, 15)       # (2 = the castle's upper floor: a ladder)


def town_squares(n):
    """where the party can stand: on foot from the way in; people who never move (byte 6 = 0) are in the way"""
    p, wall = rw(15, 0x8077 + 2 * n), set()
    for i in range(32):
        e = [rb(15, p + 8 * i + k) for k in range(8)]
        if e[3] and not e[6]:
            wall.add((e[1], e[2]))
    seen, todo = {way_in(n)}, [way_in(n)]
    while todo:
        x, y = todo.pop()
        for dx, dy in STEP:
            q = (x + dx, y + dy)
            if q not in seen and q not in wall and 0 <= q[0] < 32 and 0 <= q[1] < 32 and PLACE[n][q[1] * 32 + q[0]] in WALK | {0x3A, 0x3B}:
                seen.add(q)
                todo.append(q)
    return seen


def town_view(n, x, y):
    """all that hangs together with the party's square inside the 11 x 11 window, and what stops the view around it"""
    def tile(a, b):
        return PLACE[n][b * 32 + a] if 0 <= a < 32 and 0 <= b < 32 else 4

    def stops(a, b):
        return abs(a - x) > 5 or abs(b - y) > 5 or (tile(a, b) in STOPS and not (tile(a, b) == 0x70 and abs(a - x) + abs(b - y) == 1))
    fill, todo = {(x, y)}, [(x, y)]
    while todo:
        a, b = todo.pop()
        for dx, dy in STEP:
            q = (a + dx, b + dy)
            if q not in fill and not stops(*q):
                fill.add(q)
                todo.append(q)
    view = {(a + i, b + j) for a, b in fill for i in (-1, 0, 1) for j in (-1, 0, 1) if abs(a + i - x) <= 5 and abs(b + j - y) <= 5}
    return {(a, b) for a, b in view if 0 <= a < 32 and 0 <= b < 32 and tile(a, b) != 0x7E}


# ---- dungeons ----
def cell(n, f, x, y):
    return CELLS[n][f * 256 + (y & 15) * 16 + (x & 15)]


def dungeon_view(n, f, x, y):
    """eight rays of 5 cells, and from every open cell of a ray two more, 45 degrees to its sides, for what is left of the 5"""
    view = {(x, y)}

    def ray(x, y, d, left, sides):
        while left:
            left -= 1
            x, y = (x + RAY[d][0]) & 15, (y + RAY[d][1]) & 15
            view.add((x, y))
            if not 0 < PICTURE[cell(n, f, x, y)] < 12:
                return
            if sides:
                ray(x, y, (d - 1) & 7, left, False)
                ray(x, y, (d + 1) & 7, left, False)
    for d in range(8):
        ray(x, y, d, 5, True)
    return view


FULL = (1 << 121) - 1
LEFT = sum(1 << 11 * y for y in range(11))
RIGHT, TOP, BOTTOM = LEFT << 10, (1 << 11) - 1, ((1 << 11) - 1) << 110


def spread(walk, s):
    """the squares of a room (bits, 11 x 11) a hero gets to from s"""
    while True:
        t = s | ((s & ~RIGHT) << 1 | (s & ~LEFT) >> 1 | s << 11 | s >> 11) & walk & FULL
        if t == s:
            return s
        s = t


_exits = {}


def exits(n, num, d):
    """the sides by which all eight heroes can leave room num when they came in with direction d; switches stepped on in any order"""
    if (n, num, d) in _exits:
        return _exits[n, num, d]
    b, p = BANK[n], rw(BANK[n], LIST[n] + 2 * (num + 1))
    tiles = unpack(b, p + 80, 121)
    walk = sum(1 << i for i in range(121) if tiles[i] in WALK and tiles[i] != 0x3C)             # (a room's 3C becomes 92: not walked on)
    switch = {}
    for i in range(4):
        t, a, c, e = (rb(b, p + 4 * i + k) for k in range(4))
        if t:
            switch.setdefault((a >> 4) * 11 + (a & 15), []).extend((t, (v >> 4) * 11 + (v & 15)) for v in (c, e) if v)
    heroes = {rb(b, p + 48 + 8 * ((d + 1) & 3) + i) for i in range(8)}
    todo = [(walk, frozenset(spread(walk, 1 << (v >> 4) * 11 + (v & 15)) for v in heroes))]
    out, done = set(), set()
    while todo and len(out) < 4:
        w, at = todo.pop()
        if (w, at) in done:
            continue
        done.add((w, at))
        out |= {k for k, side in enumerate((LEFT, TOP, RIGHT, BOTTOM)) if all(a & side for a in at)}
        for q, change in switch.items():
            v = w
            for t, i in change:
                v = v | 1 << i if t in WALK else v & ~(1 << i)
            for a in at if v != w else ():
                if a >> q & 1:                                  # this hero on the switch, the others anywhere they could go
                    todo.append((v, frozenset({spread(v, 1 << q)} | {spread(v, c) for c in at if c != a})))
    _exits[n, num, d] = out
    return out


def dungeon_cells():
    """every (dungeon, floor, x, y) the party can stand on, from the entrances"""
    pos, todo, inside, landed = set(), [], set(), set()

    def add(n, f, x, y):
        q = (n, f, x & 15, y & 15)
        if cell(*q) < 0xF0 and q not in pos:
            pos.add(q)
            todo.append(q)

    def enter(n, f, x, y, d):                                   # a room = 2 x 2 cells; the party stands beside it before and after
        c = cell(n, f, x, y)
        x, y = (x - (cell(n, f, x - 1, y) == c)) & 15, (y - (cell(n, f, x, y - 1) == c)) & 15
        if (n, f, x, y, d) in inside:
            return
        inside.add((n, f, x, y, d))
        for s in exits(n, ((f * 8) & 0xF0 if n == 7 else 0) | (c & 15), d):
            if n < 7 and c == 0xDF:                             # an altar room: each side leads to floor 8 of a dungeon ($A037)
                e = 0xA037 + 5 * (4 * (0 if x < 3 else 1 if x < 9 else 2) + s)
                m, g, a, b = rb(3, e + 4) - 0x12, 7, rb(3, e), rb(3, e + 1)
            else:
                m, g, (a, b) = n, f, [(x - 1, y), (x, y - 1), (x + 2, y), (x, y + 2)][s]
                if cell(n, f, a, b) != 0xC0:                    # no door there: the other half of that side
                    a, b = (a, b + 1) if s in (0, 2) else (a + 1, b)
            if cell(m, g, a, b) >> 4 == 0xD:
                enter(m, g, a & 15, b & 15, s)
            else:
                add(m, g, a, b)

    for n in range(8):
        add(n, 0, 2, 2)
    add(6, 0, 10, 10)                                           # (Hythloth, from Lord British's castle)
    while todo:
        n, f, x, y = todo.pop()
        c = cell(n, f, x, y)
        for d, (dx, dy) in enumerate(STEP):
            t = cell(n, f, x + dx, y + dy)
            if t >> 4 == 0xD:
                enter(n, f, x + dx, y + dy, d)
                continue
            add(n, f, x + dx, y + dy)
            if t == 0xC0 and cell(n, f, x + 2 * dx, y + 2 * dy) >> 4 == 0xD:
                enter(n, f, x + 2 * dx, y + 2 * dy, d)
        if c >> 4 in (1, 3) and f:
            add(n, f - 1, x, y)
        if (c >> 4 in (2, 3) or (n == 7 and c == 0xB0)) and f < 7:
            add(n, f + 1, x, y)
        for g in (f - 1, f + 1) if n < 7 else ():               # Up and Down: a random empty cell
            if 0 <= g < 8 and (n, g) not in landed:
                landed.add((n, g))
                for i in range(256):
                    if CELLS[n][g * 256 + i] == 0:
                        add(n, g, i & 15, i >> 4)
    return pos


# ---- the game ----
def play(out, name, s, title, floor):
    d = os.path.join(out, name)
    os.makedirs(d, exist_ok=True)
    s.write(os.path.join(d, "s"))
    open(os.path.join(d, "q.ini"), "w").write("infinite_life = 1\n")
    env = dict(os.environ, SMS_NO_SAVE="1", U4_MAP_LOG="1", U4_QOL_INI="q.ini", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])
    r = subprocess.run([EXE, ROM_FILE, "--frames", str(s.f + 60), "--press-file", "s.press.txt", "--poke-file", "s.poke.txt"], cwd=d, env=env,
                       capture_output=True, text=True, errors="replace")
    last = re.findall(r"\[u4_map\] %s floor %d at \d+,\d+: \d+ new squares, (\d+)%%" % (re.escape(title), floor), r.stderr)
    return title, floor, int(last[-1]) if last else -1


def town_run(out, world, n, squares, turn):
    s, wait = U.Run(300 + n), (140, 300, 200)[turn]
    if n <= 2:
        s.party(8, 0x56, 0x6C)
        s.key("U", gap=wait)
        if n == 2:
            U.stand(s, 3, 4)
            s.key("U", gap=260)
    else:
        x, y, k = U.beside(world, *U.PLACE_XY[n - 2])
        s.party(8, x, y)
        s.key(k, gap=wait + 100)
    for q in sorted(squares, key=lambda q: (PLACE[n][q[1] * 32 + q[0]] in (0x1B, 0x1C), q[1], q[0])):        # (ladders last: they lead away)
        if n > 2:
            s.put(0xC9A0, n)
            s.put(0xC600, 0x92)
        U.stand(s, *q)
        s.key("A", gap=26)
    return play(out, "place_%d" % n, s, NAMES[n], 1)


def dungeon_run(out, world, n, f, cells, turn):
    s, (gap, rounds) = U.Run(200 + n), ((30, 2), (45, 3), (90, 2))[turn]
    x, y, k = U.beside(world, *U.DUNGEON_XY[n])
    s.party(8, x, y)
    if n == 7:                                                  # (the Abyss opens with the ship and the wheel: jump in)
        s.put(0xC953, 1, 1)
        s.put(0xC970, 0)
        s.put(0xC9A0, 0x19)
    s.key(k, gap=260)
    for q in sorted(cells, key=lambda q: (q[1], q[0])) * rounds:
        s.put(0xC600, 0x93)
        s.put(0xC95B, 0xFF)
        s.put(0xC970, f)
        s.put(0xC953, *q)
        s.key("A", gap=gap)
    return play(out, "dungeon_%d_%d" % (n, f + 1), s, DUNGEONS[n], f + 1)


def best(run, *args):
    for turn in range(3):                                       # (traps, monsters or a person in the way hold a run up: other pauses then)
        r = run(*args, turn)
        if r[2] == 100:
            break
    return r


def marks(out, views):
    """views: {(view, floor): squares that can be seen}; returns what is wrong"""
    d = os.path.join(out, "marks")
    os.makedirs(d, exist_ok=True)
    env = dict(os.environ, SMS_SAVE_DIR=d, U4_MAP_LOG="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])
    env.pop("SMS_NO_SAVE", None)

    def run(s, name):
        s.write(os.path.join(d, name))
        return subprocess.run([EXE, ROM_FILE, "--frames", str(s.f + 60), "--press-file", name + ".press.txt", "--poke-file", name + ".poke.txt"],
                              cwd=d, env=env, capture_output=True, text=True, errors="replace").stderr
    s = U.Run(1)
    s.party(8, 0x52, 0x6C)
    for i in range(3):                                          # (Camp, Save; the list starts on the slot used last)
        s.keys("AAA-", 24)
        U.menu(s, 7, 3)
        s.keys("--" + ("D-" if i else "") + "B----B--AA-", 30)
    run(s, "save")

    def bits(squares, side, size):
        b = bytearray(size)
        for x, y in squares:
            b[(y * side + x) >> 3] |= 1 << ((y * side + x) & 7)
        return bytes(b)

    def slot(keep):                                             # "used", struct Seen (u4_map.c), the notebook
        return b"\1" + bytes(8192 + 128) + b"".join(bits(keep(v, 0), 32, 128) for v in range(1, 18)) + \
            b"".join(bits(keep(v, f), 16, 32) for v in range(18, 26) for f in range(8)) + bytes(512)
    kinds = [lambda v, f: views[v, f],
             lambda v, f: sorted(views[v, f])[f == (7 if v >= 18 else 0) and v != 2:],
             lambda v, f: () if v == 2 or (v >= 18 and f == v - 18) else views[v, f]]
    want = [(12, 4, 8), (0, 0, 0), (12, 3, 0)]
    name = os.path.join(d, os.path.basename(ROM_FILE) + ".u4map")
    if not os.path.exists(name):
        return ["the game did not save"]
    with open(name, "wb") as f:
        f.write(b"U4M1" + b"".join(slot(k) for k in kinds))
    got = {}
    for i in range(3):                                          # Journey Onward; the slot below the one used last: 1, 2, 3
        s = U.Run(1)
        s.f = 400
        s.put(0xC600, 1)
        s.f += 260
        s.keys("A--B----B---", 60)
        s.keys("D-B------", 40)
        for n, t, c, k in re.findall(r"loaded slot (\d), complete: (\d+) of 12 towns, (\d+) of 4 castles, (\d+) of 8 dungeons", run(s, "load%d" % i)):
            got[int(n)] = (int(t), int(c), int(k))
    return [(i + 1, got.get(i + 1), want[i]) for i in range(3) if got.get(i + 1) != want[i]]


def main():
    if len(sys.argv) != 2 or sys.argv[1].startswith("-"):
        sys.exit(__doc__)
    out = os.path.abspath(sys.argv[1])
    os.makedirs(out, exist_ok=True)
    stand = {(n, 0): town_squares(n) for n in range(1, 18)}
    for n, f, x, y in dungeon_cells():
        stand.setdefault((18 + n, f), set()).add((x, y))
    views = {(v, f): set().union(*(town_view(v, *p) if v < 18 else dungeon_view(v - 18, f, *p) for p in q)) for (v, f), q in stand.items()}
    can = {(NAMES[v] if v < 18 else DUNGEONS[v - 18], f + 1): len(q) for (v, f), q in views.items()}
    r = subprocess.run([EXE, ROM_FILE, "--frames", "5"], cwd=out, env=dict(os.environ, SMS_NO_SAVE="1", U4_MAP_CHECK="1",
                       PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"]), capture_output=True, text=True, errors="replace")
    own = {(a, int(f)): int(c) for a, f, c in re.findall(r"\[u4_map\] (.+?) floor (\d): (\d+) squares can be seen", r.stderr)}
    wrong = [(k, can.get(k), own.get(k)) for k in sorted(set(can) | set(own)) if can.get(k) != own.get(k)]
    print("what can be seen: %d maps, the program counts %d otherwise %s" % (len(can), len(wrong), wrong or ""))
    world = U.Rom(ROM_FILE).world()
    with ThreadPoolExecutor(max(2, (os.cpu_count() or 4) - 4)) as ex:
        jobs = [ex.submit(best, town_run, out, world, v, q) if v < 18 else ex.submit(best, dungeon_run, out, world, v - 18, f, q)
                for (v, f), q in stand.items()]
        got = [j.result() for j in jobs]
    short = [g for g in got if g[2] != 100]
    print("in the running game: %d of %d maps end at 100 %% %s" % (len(got) - len(short), len(got), short or ""))
    bad = marks(out, views)
    print("check marks: %s" % ("wrong (slot, counted, expected): %s" % bad if bad else "right for 3 of 3 save slots"))
    sys.exit(bool(wrong or short or bad or len(can) != 81))


if __name__ == "__main__":
    main()
