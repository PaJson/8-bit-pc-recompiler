#!/usr/bin/env python3
"""Ys: the numbers of the doors on the MAP page, and tests for what lockstep cannot see (the interpreter runs none of our hooks).

  python -I Tools/sms/ys_test.py "<ROM>"                      the doors, worked out from the ROM = the table k_end[] in Common/sms/Ys/ys_map.c
  python -I Tools/sms/ys_test.py "<ROM>" "<exe>" <workdir>    the tests, about 10 seconds; expect "OK" in every line:
    table    k_end[] is what the ROM says
    doors    every place that moves the hero, gone through in the scenarios exits_* and fresh_*: the right ends get their number, nothing else
    market   the village market's bug: with BUG FIXES (the default) the game goes on, without it everything since the last save is lost

A door = a place whose routine gives the hero a new position ($2654; Docs/notes/ys.md "Maps and exits"). The walk below follows each routine
through all its branches. Three kinds: with a way back (both ends get the same number); to the tower's outer wall (the maps 22-40, two doors
each: the two doors inside the tower get the same number); one way (mirrors: all that lead to the same spot share a number)."""
import concurrent.futures
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ys_scenario  # noqa: E402

FIRST, LAST, WALL = 4, 21, 22                                   # palace, mine, tower; from 22 on the outer wall
WEST, EAST = (0x5B, 456, 88), (0x1B, 1480, 88)                  # its two doors: the place, and where he stands when he comes out there
SKIP = {(4, 0x244): "to Zepik, has a name", (4, 0x245): "to Zepik, has a name", (9, 0xEBB): "to the fields, has a name",
        (14, 0x106): "a spell, into the cell", (14, 0x147): "a spell, into the cell", (14, 0x186): "a spell, into the cell",
        (17, 0x8F7): "a chest that throws him out", (21, 0x5DF): "the last fight begins", (21, 0x5E0): "the last fight begins",
        (16, 0x307): "inside a wall", (18, 0xDA0): "outside of every room"}
MOVE = {0x4C2B: True, 0x4C26: True, 0x4F17: False, 0x4C37: False, 0x4C3C: False, 0x4C3F: False}       # what moves him; True = to map A
# A sign hangs above its door, where it hides neither the door nor the hero. Most doors are arches, the place is their upper half. The others:
# mirrors ($4C37 moves him, with their sound), two blocks high, and statues, three and a half; the place is in front of both
STATUES = {(4, 0x15C), (4, 0x41C), (7, 0x14B), (7, 0xB29), (7, 0x153), (7, 0x7FC), (7, 0x3FD), (8, 0xA4C), (8, 0xA02), (8, 0xA7E), (8, 0x6B1), (8, 0x3B7)}
LOWER = {(4, 0xF8), (9, 0x179), (10, 0x13A), (9, 0xE7), (10, 0x15F), (11, 0xB73), (11, 0xB47), (18, 0xD6D), (21, 0x11F)}      # their lower half is the place
BELOW = {(5, 0xBB7), (6, 0xB7D), (7, 0xB81), (8, 0xDA7), (18, 0xB36)}                          # he leaves at the lower end of a way: the sign below it
PLACE_X = {(16, 0xBC0): 16, (20, 0x465): 600, (20, 0x468): 648}                                # the left end of a bridge; two mirrors side by side
SIZE = {0x01: 3, 0x11: 3, 0x21: 3, 0x22: 3, 0x2A: 3, 0x32: 3, 0x3A: 3, 0xC4: 3, 0xCC: 3, 0xCD: 3, 0x06: 2, 0x0E: 2, 0x2E: 2, 0x36: 2, 0x3E: 2,
        0xCB: 2, 0xE6: 2, 0xEE: 2, 0xF6: 2, 0xFE: 2}


def runs(src, p):
    """$0BEF, one plane: n = the next byte n times, $80 + n = n bytes as they are, 0 = the end; the bytes, and where the next plane begins"""
    out = bytearray()
    while src[p]:
        n, raw = src[p] & 127, src[p] & 128
        out += src[p + 1:p + 1 + n] if raw else src[p + 1:p + 2] * n
        p += 1 + (n if raw else 1)
    return bytes(out), p + 1


class Rom(ys_scenario.Rom):
    def file(self, bank, a):
        return a if a < 0x8000 else bank * 0x4000 + (a & 0x3FFF)

    def middle(self, m, place):
        """the middle of a door in pixels: the blocks above the place whose tiles say "a place" (bit 14); None: the door comes later in the story"""
        r, tab = self.w(0x2533 + 2 * m), bytearray()
        p = self.file(self.d[r], self.w(r + 1))
        while self.d[p]:                                        # the block table, $0C20: n = the next byte and its followers, $80 + n = n bytes as they are
            n, raw = self.d[p] & 127, self.d[p] & 128
            tab += self.d[p + 1:p + 1 + n] if raw else bytes(self.d[p + 1] + i & 255 for i in range(n))
            p += 1 + (n if raw else 1)
        tab += bytes(2)
        high = runs(tab, runs(tab, 0)[1])[0]                    # its second plane: the high bytes, 4 a block
        blocks = runs(self.d, self.file(self.d[r + 3], self.w(r + 4)))[0]
        col = [c for c in range((place & 63) - 1, (place & 63) + 2) if any(b & 0x40 for b in high[4 * blocks[(place & ~63) - 64 + c]:][:4])]
        return (col[0] + col[-1] + 1) * 8 if col else None

    def moves(self, start):
        """{(map, None = the one he is on; x; y)}: all the ways a routine can move him; and whether it is a mirror"""
        found, mirror, todo, done = set(), False, [(start, None, None, None, None)], set()
        while todo:
            pc, a, hl, de, bc = todo.pop()
            while (pc, a, hl, de, bc) not in done:
                done.add((pc, a, hl, de, bc))
                op, n, word = self.d[pc], self.d[pc + 1], self.w(pc + 1)
                near, goal = pc + 2 + (n ^ 128) - 128, pc if pc in MOVE else word if op == 0xCD else None
                if goal in MOVE:
                    if None in (hl, de, bc) or (MOVE[goal] and a is None):
                        sys.exit("$%04X moves him, but where to?" % pc)
                    found.add((a & 0x7F if MOVE[goal] else None, hl + (bc >> 8) - 8, de + (bc & 255)))
                    mirror |= goal == 0x4C37
                    break
                if op == 0x3E:
                    a = n
                elif op in (0xAF, 0x3A, 0x3C, 0x3D, 0x7E, 0xB6, 0xE6, 0xF6):
                    a = 0 if op == 0xAF else None
                elif op == 0x21:
                    hl = word
                elif op == 0x2E and hl is not None:
                    hl = hl & 0xFF00 | n
                elif op == 0x11:
                    de = word
                elif op == 0x01 or goal == 0x2660:              # ($2660 leaves BC = 0)
                    bc = 0 if goal else word
                if op in (0xC9, 0xE9):
                    break
                if op in (0xCA, 0xC2, 0xDA, 0xD2) or (op == 0xCD and 0x4000 <= word < 0x6100):
                    todo.append((word, a, hl, de, bc))
                    pc += 3
                elif op in (0x10, 0x20, 0x28, 0x30, 0x38):
                    todo.append((near, a, hl, de, bc))
                    pc += 2
                elif op in (0xC3, 0x18):
                    pc = word if op == 0xC3 else near
                    if not 0x4000 <= pc < 0x6100:               # (common code: nothing in it moves him)
                        break
                else:
                    pc += SIZE.get(op, 1) if op != 0xED else 4 if n & 0xC7 == 0x43 else 2
        return found, mirror


def ways(rom):
    """{(map, place): (map, x, y)}: all places that move him; {a door's second block: the first one}; the mirrors"""
    way, mirrors = {}, set()
    for m in range(ys_scenario.MAPS):
        tab = rom.w(ys_scenario.PAIRS + 2 + 4 * m)
        for i, p in enumerate([q for n, q in rom.places() if n == m]):
            go, mirror = rom.moves(rom.w(tab + 2 * i))
            if mirror:
                mirrors.add((m, p))
            if len(go) > 1:
                sys.exit("map %d place $%03X: more than one way" % (m, p))
            for to, x, y in go:
                way[m, p] = (m if to is None else to, x, y)
    second = {(m, p): (m, q) for m, p in way for q in (p - 1, p - 64) if way.get((m, q)) == way[m, p]}
    return way, second, mirrors


def doors(rom):
    """[(number, map, place, x, y, kind)], an entry for each end. x, y: its sign (the middle, the top) in 8 pixels; kind 0 = a door, 22-40 = to the outer
    wall (that map; the west door first), 1 = one way, 2 = where that ends"""
    way, second, mirrors = ways(rom)
    todo = [k for k in way if FIRST <= k[0] <= LAST and k not in SKIP and k not in second]
    out, no = [], 0

    def front(k, x, y):                                         # (x, y) is in front of the door k
        return abs((k[1] & 63) * 16 + 16 - x) <= 56 and -16 <= y - (k[1] >> 6) * 16 <= 80

    def back(k):                                                # the door that he comes out of when he goes through k, if it leads back to k
        to, *at = way[k]
        return next((q for q in todo if q[0] == to and q != k and front(q, *at) and way[q][0] == k[0] and front(k, *way[q][1:])), None)

    def end(k, x, kind):                                        # x = where he stands when he comes out; the sign is 20 pixels high, from 8 y on
        top = 2 * (k[1] >> 6) - (7 if k in mirrors else 10 if k in STATUES else 5 if k in LOWER else 0 if k in BELOW else 3)
        out.append((no, *k, int((PLACE_X.get(k) or rom.middle(*k) or x) / 8 + 0.5), top, kind))

    for k in todo:
        if any(k == e[1:3] for e in out):
            continue
        no += 1
        to, x, y = way[k]
        if to >= WALL:
            for place, *spot in (WEST, EAST):
                inside = [q for q in todo if way[q] == (to, *spot)]
                end(inside[0], way[to, place][1], to)
                if len(inside) != 1 or way[to, place][0] != inside[0][0] or not front(inside[0], *way[to, place][1:]):
                    sys.exit("outer wall %d: its doors" % to)
        elif back(k):
            end(k, way[back(k)][1], 0)
            end(back(k), x, 0)
        else:
            for q in todo:
                if way[q] == way[k] and not back(q):
                    end(q, None, 1)
            out.append((no, to, 0, int(x / 8 + 0.5), int(y / 8 - 0.5), 2))         # (on the floor where he comes out)
    for _, m, p, *_ in out:                                     # ys_map.c is_place: the second block is to the right, at the map's left edge below
        q = m, p + (1 if p % 64 else 64)
        if p and q in rom.places() and second.get(q) != (m, p):
            sys.exit("map %d: $%03X is not the second block of $%03X" % (*q, p))
    return out


def play(exe, rom, folder, scenario, **env):
    """runs a scenario to its end; what the game logged, and its RAM"""
    os.makedirs(folder, exist_ok=True)
    f = os.path.join(folder, "in")
    n = scenario.write(f)
    p = subprocess.run([exe, rom, "--frames", str(n), "--dump-frame", str(n - 1), "--dump-out", f + ".png", "--press-file", f + ".press.txt",
                        "--poke-file", f + ".poke.txt"], cwd=folder, capture_output=True, text=True,
                       env=dict(os.environ, **{"SMS_NO_SAVE": "1", "SMS_FIXED_R": "0", "YS_QOL_INI": os.path.join(folder, "none.ini"), **env}))
    return p.stderr, open(f + ".png.ram", "rb").read()


def main():
    if len(sys.argv) not in (2, 4):
        sys.exit(__doc__)
    path = os.path.abspath(sys.argv[1])
    rom = Rom(path)
    ends = doors(rom)
    rows = ["{ %d, %d, 0x%03X, %d, %d, %d }" % e for e in ends]
    if len(sys.argv) == 2:
        for i in range(0, len(rows), 5):
            print("    " + ", ".join(rows[i:i + 5]) + ("," if i + 5 < len(rows) else " };"))
        print("%d numbers, %d signs" % (ends[-1][0], len(ends)))
        return
    exe, work = os.path.abspath(sys.argv[2]), os.path.abspath(sys.argv[3])
    code = open(os.path.join(HERE, "..", "..", "Common", "sms", "Ys", "ys_map.c"), encoding="utf-8").read()
    table = re.search(r"k_end\[\] = \{(.*?)\};", code, re.S)
    here = re.findall(r"\{ \d+, \d+, 0x\w+, \d+, \d+, \d+ \}", table[1]) if table else []
    good = [here == rows]
    print("table : " + ("OK, %d numbers, %d signs" % (ends[-1][0], len(ends)) if good[0] else "NOT what the ROM says"))

    way, second, _ = ways(rom)
    own = {e[1:3]: i for i, e in enumerate(ends) if e[5] != 2}

    def wanted(k):                                              # the signs that going through place k shows
        if k[0] >= WALL:
            i = next(i for i, e in enumerate(ends) if e[5] == k[0])
            return {i if k[1] == WEST[0] else i + 1}
        i = own.get(second.get(k, k))
        if i is None:
            return set()
        no, kind = ends[i][0], ends[i][5]
        other = {j for j, e in enumerate(ends) if e[0] == no and j != i and (kind == 0 or e[5] == 2)} if kind < 2 else set()
        return {i} | other

    names = [n for n in ys_scenario.NAMES if n.startswith(("exits_", "fresh_"))]
    with concurrent.futures.ThreadPoolExecutor(max(2, (os.cpu_count() or 4) * 3 // 4)) as pool:
        market = [pool.submit(play, exe, path, os.path.join(work, name), ys_scenario.market(rom, 4), **options)
                  for name, options in (("market_fixed", {}), ("market_original", {"YS_QOL_INI": os.path.join(HERE, "test_ini", "ys_market.ini")}))]
        logs = list(pool.map(lambda n: play(exe, path, os.path.join(work, n), ys_scenario.NAMES[n](rom), YS_MAP_LOG="1")[0], names))
    seen, shown, bad = set(), set(), []
    for name, log in zip(names, logs):
        for a in re.findall(r"\[ys_map\] place (\d+) (\w+) -> (\d+) at (\d+),(\d+): signs([ \d]*)", log):
            k, got = (int(a[0]), int(a[1], 16)), {int(i) for i in a[5].split()}
            seen.add(k)
            shown |= got
            if way.get(k) != tuple(int(v) for v in a[2:5]) or got != wanted(k):
                bad.append("%s: map %d place $%03X: signs %s, not %s" % (name, *k, sorted(got), sorted(wanted(k))))
    bad += ["never gone through: map %d place $%03X" % k for k in sorted(set(way) - seen - set(second))]      # (the game finds a door's first block for both)
    bad += ["never shown: door %d, map %d place $%03X" % ends[i][:3] for i in range(len(ends)) if i not in shown]
    good.append(not bad)
    print("\n".join(sorted(set(bad))[:20] + ["doors : " + ("%d WRONG" % len(set(bad)) if bad else "OK, all %d places that move him, %d signs" % (len(seen), len(ends)))]))
    ram = [run.result()[1] for run in market]
    gold = [r[0x225] | r[0x226] << 8 for r in ram]              # (he had 60000 and bought nothing)
    good.append(gold[0] == 60000 and ram[0][0x1F] == 6 and gold[1] != 60000)
    print("market: " + ("OK, he plays on; without the fix %d gold are left of 60000" % gold[1] if good[2] else "WRONG: gold %d with the fix, %d without it" % tuple(gold)))
    sys.exit(0 if all(good) else 1)


if __name__ == "__main__":
    main()
