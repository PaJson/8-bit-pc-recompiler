#!/usr/bin/env python3
"""Wonder Boy in Monster World, the map's EXPLORED: can every region reach 100 % by playing?

  python -I Tools/sms/mw5_map_test.py <outdir>          about 5 s; needs the ROM and the built game

1. From the ROM: where the hero can stand, climb or swim in every room, from the doors that lead there (a jump lifts him two blocks and carries
   him five; falls, ladders, water, doors inside a room), and which cells of the map count (the rule of flood() in mw5_map.c, written again).
2. The running game: he is moved over all those spots in small steps, so the camera follows; every cell that counts must have been on the screen.
3. The map files of all rooms together: the program itself must say "0 to see" for all nine regions.
Facts: Docs/notes/monster-world.md "Rooms", "MAP page". Rooms 09 and 2B are crossed on moving platforms: there every ledge is taken as reached."""
import glob
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import mw5_scenario as M  # noqa: E402

ROM_FILE = (glob.glob(os.path.join(ROOT, "ROMs", "sms", "Wonder Boy in Monster World*.sms")) or sys.exit("no Monster World ROM in ROMs/sms"))[0]
EXE = os.path.join(ROOT, "Games", "sms", "wonder-boy-monster-world", "build", "WonderBoyMonsterWorldRecomp.exe")
SRC = open(os.path.join(ROOT, "Common", "sms", "MonsterWorld", "mw5_map.c"), encoding="utf-8").read()
ROM = M.Rom(ROM_FILE)
SEA = {0x0A, 0x22, 0x25, 0x3B, 0x3C, 0x3D, 0x44}
PLATFORMS = {0x09, 0x2B}
NEVER = {tuple(int(v, 0) for v in m) for m in re.findall(r"\{ (0x[0-9A-F]+), (\d+), (\d+) \}", re.search(r"k_never\[\] = \{(.*?)\};", SRC)[1])}
PAIRS = [tuple(int(v, 0) for v in m) for m in re.findall(r"\{ (0x[0-9A-F]+), (\d+), (\d+) \}", re.search(r"k_pair\[\] = \{(.*?)\};", SRC, re.S)[1])]
RISE = [0, -1, -2, -2, -1, 0]                                   # his row in a jump; one step = the time for one block sideways with the best boots
ENV = dict({k: v for k, v in os.environ.items() if k != "SMS_NO_SAVE"}, MW5_MAP_LOG="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])


def places(n):
    r = ROM.rooms[n]
    out = []
    for d in ROM.doors:
        if d[5] == n:
            y, x = r.place(d[6])
            out.append((min(x >> 4, 16 * r.w - 1), min((y >> 8) * 10 + ((y & 255) >> 4), 10 * r.h - 1)))
    return out


def flood(n):
    """(all he can get to through what is not solid, below row 10; the attributes by row and column)"""
    r = ROM.rooms[n]
    w, h = 16 * r.w, 10 * r.h
    at = [[r.attribute(c, k) for c in range(w)] for k in range(h)]
    been, todo = set(), []

    def push(c, k):
        if 0 <= c < w and 10 <= k < h and (c, k) not in been and at[k][c] & 15 != 1:
            been.add((c, k))
            todo.append((c, k))
    for q in places(n) + [(c, k) for k in range(h) for c in range(w) if at[k][c] >> 4 in (1, 2, 5)]:
        push(*q)
    while todo:
        c, k = todo.pop()
        for q in ((c + 1, k), (c - 1, k), (c, k + 1), (c, k - 1)):
            push(*q)
    return been, at


def is_spot(n, at, c, k):
    return n in SEA or at[k][c] & 15 == 8 or (k + 1 < len(at) and 1 <= at[k + 1][c] & 15 <= 8)


def counted(n):
    """the cells (4 x 5 blocks) that count"""
    been, at = flood(n)
    h, w, out = len(at), len(at[0]), set()
    for y in range(h // 5):
        for x in range(w // 4):
            if any((4 * x + i, 5 * y + j) in been for i in range(4) for j in range(5)) and (n, x, y) not in NEVER and (
                    h == 20 or any((c, k) in been and is_spot(n, at, c, k) for k in range(5 * y + 1, 5 * y + 5) for c in range(4 * x - 4, 4 * x + 9))):
                out.add((x, y))
    return out


def reached(n):
    """the spots he really gets to"""
    been, at = flood(n)
    h, w = len(at), len(at[0])
    if n in SEA or n in PLATFORMS:
        return {q for q in been if is_spot(n, at, *q)}
    low = [[v & 15 for v in row] for row in at]
    seen, todo, air = set(), [], set()

    def free(c, k):                                             # he is two blocks tall
        return 0 <= c < w and 0 <= k < h and (k < 10 or (low[k][c] != 1 and (k < 11 or low[k - 1][c] != 1)))

    def floor(c, k):
        return k >= 10 and k + 1 < h and low[k + 1][c] in (1, 2, 3, 4, 5, 6, 8)

    def land(c, k):
        if 0 <= k < h and (c, k) not in seen and free(c, k):
            seen.add((c, k))
            todo.append((c, k))

    def fly(c, k, t):                                           # t: the step of the jump; from 5 on he falls, faster and faster
        way = [(c, k, t)]
        while way:
            c, k, t = way.pop()
            if (c, k, t) in air:
                continue
            air.add((c, k, t))
            if k >= 10 and low[k][c] == 8:
                land(c, k)
            if t >= 3 and floor(c, k):
                land(c, k)
                continue
            dk = RISE[t + 1] - RISE[t] if t < 5 else min(3, t - 4)
            for x in (c - 1, c, c + 1):
                if not free(x, k):
                    continue
                y, down, stop = k, dk > 0, False
                for _ in range(abs(dk)):
                    if down and floor(x, y):
                        land(x, y)
                        stop = True
                        break
                    if not free(x, y + (1 if down else -1)):
                        stop = down
                        break
                    y += 1 if down else -1
                if not stop and y < h - 1:
                    way.append((x, y, min(t + 1, 9)))
                elif not stop or not down:
                    way.append((x, y, max(t + 1, 4)))

    for q in places(n):
        land(*q)
        fly(*q, 5)
    while todo:
        c, k = todo.pop()
        for x in (c - 1, c + 1):
            if free(x, k):
                land(x, k) if floor(x, k) else fly(x, k, 5)
            for y in (k - 1, k + 1):                            # slopes
                if 0 <= x < w and 0 <= y < h - 1 and low[y + 1][x] in (5, 6):
                    land(x, y)
        for y in (k - 1, k + 1):                                # ladders
            if 0 <= y < h and (low[k][c] == 8 or (k + 1 < h and low[k + 1][c] == 8)) and (low[y][c] == 8 or (y + 1 < h and low[y + 1][c] == 8)):
                land(c, y)
        if k + 1 < h and low[k + 1][c] == 2:
            fly(c, k + 1, 5)
        pairs = [p for p in PAIRS if p[0] == n]                 # a door to another place of the room
        for i, p in enumerate(pairs):
            if abs(p[1] - k) <= 2 and abs(p[2] - c) <= 2:
                land(pairs[i ^ 1][2], pairs[i ^ 1][1])
                fly(pairs[i ^ 1][2], pairs[i ^ 1][1], 5)
        fly(c, k, 0)
    return {q for q in seen if q[1] >= 10}


FIRST, a = {}, 0
for i in range(0x46):
    FIRST[i] = a
    a += ROM.rooms[i].w * ROM.rooms[i].h


def walk(out, n, near):
    """the hero over all his spots; near: also beside the ways out above and below (he may leave the room there). The map file's bytes"""
    r, spots = ROM.rooms[n], reached(n)
    w, h = 16 * r.w, 10 * r.h
    want = {q for q in spots if 1 <= q[0] <= w - 2 and q[1] < h - 1 and (q[0] % 3 == 1 or (q[0] + 1, q[1]) not in spots or (q[0] - 1, q[1]) not in spots)}
    for d in ROM.doors:
        if not near and d[0] == n and (d[3] == 0 or d[3] >= r.h):
            col = 16 * d[1] + d[2] + 1
            want = {q for q in want if (d[1] != 0x80 and abs(q[0] - col) > 4) or (q[1] > 12 if d[3] == 0 else q[1] < h - 4)}
    if not want:
        return None
    at = (places(n) or [(5, 15)])[0]
    order = []
    while want:                                                 # always the nearest one next
        at = min(want, key=lambda q: (abs(q[0] - at[0]) + 2 * abs(q[1] - at[1]), q))
        want.discard(at)
        order.append(at)
    s = M.Run(5, ROM)
    s.new_game()
    s.hero(4)
    x, y = 16 * order[0][0] + 8, 16 * order[0][1]
    s.go(n, y, x)
    for c, k in order + order[::-1]:
        steps = 0
        while (x, y) != (16 * c + 8, 16 * k) or steps < 4:      # (the camera follows only while he is within one screen of it)
            steps += (x, y) == (16 * c + 8, 16 * k)
            x += max(-10, min(10, 16 * c + 8 - x))
            y += max(-10, min(10, 16 * k - y))
            s.f += 2
            s.put(0xC304, y % 160, y // 160, x & 255, x >> 8)
            s.put(0xC58D, 32)
    s.f += 330                                                  # (the map file is written every 300 pictures)
    return play(os.path.join(out, "room_%02X%s" % (n, "_near" if near else "")), s)[0]


def play(d, s, start=None):
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    shutil.copy(ROM_FILE, os.path.join(d, "g.sms"))
    frames = s.write(os.path.join(d, "s"))
    if start:
        os.makedirs(os.path.join(d, os.path.dirname(start[0])), exist_ok=True)
        open(os.path.join(d, start[0]), "wb").write(start[1])
    r = subprocess.run([EXE, "g.sms", "--frames", str(frames), "--press-file", "s.press.txt", "--poke-file", "s.poke.txt"], cwd=d, env=ENV,
                       capture_output=True, text=True, errors="replace")
    m = glob.glob(os.path.join(d, "**", "*.mw5map"), recursive=True)
    return (open(m[0], "rb").read() if m else None), r.stderr


def test(out, n):
    both = [walk(out, n, near) for near in (False, True)]
    both = [b for b in both if b]
    if not both:
        return n, counted(n), None
    return n, counted(n), bytes(x | y for x, y in zip(both[0], both[-1]))


def main():
    if len(sys.argv) != 2 or sys.argv[1].startswith("-"):
        sys.exit(__doc__)
    out = os.path.abspath(sys.argv[1])
    os.makedirs(out, exist_ok=True)
    rooms = sorted({int(r, 16) for r in re.findall(r"\{ \d, (0x[0-9A-F]{2}), -?\d+, -?\d+, ", SRC)})
    with ThreadPoolExecutor(max(2, (os.cpu_count() or 4) - 4)) as ex:
        res = list(ex.map(lambda n: test(out, n), rooms))
    together, bad = None, []
    for n, want, got in res:
        w = ROM.rooms[n].w

        def seen(x, y):
            i = (FIRST[n] + y // 2 * w + x // 4) * 8 + y % 2 * 4 + x % 4
            return got and got[4 + (i >> 3)] >> (i & 7) & 1
        bad += [("%02X" % n, q) for q in sorted(want) if not seen(*q)]
        if got:
            together = got if together is None else bytes(a | b for a, b in zip(together, got))
    print("%d rooms, %d cells count, never on the screen: %s" % (len(res), sum(len(w) for _, w, _ in res), bad or 0))
    s = M.Run(1, ROM)
    s.new_game()
    one = glob.glob(os.path.join(out, "room_00", "**", "*.mw5map"), recursive=True)[0]                  # (where the game keeps its map file)
    log = play(os.path.join(out, "all"), s, (os.path.relpath(one, os.path.join(out, "room_00")), together))[1]
    left = re.findall(r"\[mw5_map\] ([A-Z ]+): (\d+) of (\d+) cells to see", log)
    print("the program: %d cells count; regions with something left: %s" % (sum(int(t) for _, _, t in left), [x for x in left if x[1] != "0"] or 0))
    sys.exit(bool(bad) or len(left) != 9 or any(x[1] != "0" for x in left) or sum(int(t) for _, _, t in left) != sum(len(w) for _, w, _ in res))


if __name__ == "__main__":
    main()
