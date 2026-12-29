#!/usr/bin/env python3
"""Wonder Boy III, the map: does every room the hero can be in have a place on it, and can every map reach 100 %?

  python -I Tools/sms/wb3_map_test.py <outdir>          about 10 s; needs the ROM and the built game

1. Places (the program's own list, WB3_MAP_LOG): every room but the ending's village stands on a map; two rooms cover each other only where both
   show the same screen (the pyramid from outside and inside, the castle before and after the dragon); each room behind a door has a number of its own.
2. Played: all scenarios of wb3_scenario.py. Wherever the hero is, there is a map and his marker stands at his block of that room; every room behind
   a door has been entered through its door. (2026-12-29: the map had been laid out over the exits alone. After the first dragon he is put into the
   falling castle: five rooms no exit leads to, so the map stopped there. In the dragons' chambers it did, too.)
3. All of it: one run in which he is moved through every room, so the camera passes over it: the program must say "0 left" for all 14 maps.
4. Doors: the scenarios open every one of them, and a shop, hospital or church he only stands in front of does not count as used. (Until 2026-12-29 it did: the
   game notes the door he is at, whether he goes in or not. And four doors never opened in the scenarios, "every door" was not true.)
Facts: Docs/notes/wonder-boy-3.md "Rooms", "MAP page"."""
import glob
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import wb3_scenario as W  # noqa: E402

ROM_FILE = (glob.glob(os.path.join(ROOT, "ROMs", "sms", "Wonder Boy III*.sms")) or sys.exit("no Wonder Boy III ROM in ROMs/sms"))[0]
EXE = os.path.join(ROOT, "Games", "sms", "wonder-boy-3", "build", "WonderBoy3Recomp.exe")
ROM = W.Rom(ROM_FILE)
ENDING = 0x8C72
ROOMS = [0x8000 + 18 * i for i in range(178)]
ENV = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0", WB3_QOL_INI="none.ini", WB3_MAP_LOG="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])


def screens(room):
    out = []
    while len(out) < 6 and ROM.b(room + 10 + len(out)) != 0xFF:
        out.append(ROM.b(room + 10 + len(out)))
    return out


def leads(ex):
    """the room an exit leads to (a dragon's door has his number before the entry record), None = no room"""
    e = ex[5] + (ex[4] & 31 == 15)
    to = ROM.w(e + 4) if 0x8000 <= e < 0xC000 else 0
    return to if to in ROOMS else None


def play(out, name, s):
    """the scenario played; the lines of its log"""
    d = os.path.join(out, name)
    os.makedirs(d, exist_ok=True)
    n = s.write(os.path.join(d, "in"))
    r = subprocess.run([EXE, ROM_FILE, "--frames", str(n), "--press-file", os.path.join(d, "in.press.txt"), "--poke-file", os.path.join(d, "in.poke.txt")],
                       cwd=d, env=ENV, capture_output=True, text=True, errors="replace")
    if "stopped after %d frames; dispatch misses: 0" % n not in r.stderr:
        sys.exit("%s: did not run to its end: %s" % (name, r.stderr[-300:]))
    return r.stderr.splitlines()


def places(log):
    """{room: (area, x, y, width, number)}"""
    out = {}
    for line in log:
        m = re.match(r"\[wb3_map\] place (\w{4}) area (-?\d+) at (-?\d+),(-?\d+) size (\d+) number (\d+)", line)
        if m:
            out[int(m[1], 16)] = tuple(int(v) for v in m.groups()[1:])
    return out


def check_places(at):
    bad = ["%04X has no place" % r for r in ROOMS if at.get(r, (-1,))[0] < 0 and r != ENDING]
    cells, names = {}, {}
    for r, (area, x, y, width, number) in at.items():
        if area < 0:
            continue
        if number and names.setdefault((area, number), r) != r:
            bad.append("%04X and %04X both have number %d" % (names[area, number], r, number))
        for c in range(width):
            for k in range(11):
                what = (screens(r)[c // 16], c % 16, k)
                old = cells.setdefault((area, x + c, y + k), (r, what))
                if old[1] != what:
                    bad.append("%04X covers %04X" % (r, old[0]))
    return sorted(set(bad))


def check_played(log, at):
    """([what is wrong], {rooms he was in}, {rooms he entered through a door})"""
    bad, been, doors = set(), set(), set()
    for line in log:
        m = re.match(r"\[wb3_map\] exit (\d+) \(type (\d+)\) of room (\w{4}) used", line)
        if m:
            doors.add(leads(ROM.exits(int(m[3], 16))[int(m[1])]))
        m = re.match(r"\[wb3_map\] \d+ room (\w{4}) x (\d+) y (\d+) area (-?\d+) at (-?\d+),(-?\d+)", line)
        if not m:
            continue
        room, hx, hy, area, x, y = int(m[1], 16), *(int(v) for v in m.groups()[1:])
        been.add(room)
        if area < 0:
            if room != ENDING:
                bad.add("%04X: no map there" % room)
        else:
            row = min(max((hy - 40) // 16, 0), 10)
            if (area, x, y) != (at[room][0], at[room][1] + hx // 16, at[room][2] + row):
                bad.add("%04X: he is at %d,%d, the marker at %d,%d of map %d (the room: %d,%d of map %d)" % (room, hx // 16, row, x, y, area, *at[room][1:3], at[room][0]))
    return bad, been, doors


def entries():
    """{room: x, y of a way into it}"""
    out = {room: at[0] for room, at in ROM.rooms().items()}
    out[0x805A] = (96, 128)                                     # (the second entry record of the first dragon's door: where he is after the fight)
    for room in ROOMS:
        for ex in ROM.exits(room):
            e, to = ex[5] + (ex[4] & 31 == 15), leads(ex)
            if to and to not in out and ROM.b(e) != 0xFF:
                out[to] = (ROM.b(e) * 8, min(ROM.b(e + 1), 160))
    return out


def tour():
    """he is moved through every room, 16 pixels every other picture (the game cannot scroll more in one step: it crashes). Held in the
    air all the time: inside a wall the game would push him out of the world"""
    s = W.Run(9)
    s.new_game()

    def hold(x, y, exits=False):
        s.put(0xC243, x & 255, x >> 8, 0, y, 0)
        s.word(0xCF52, 78 * 16)
        s.put(0xC27D, 0 if exits else 8)                        # (8: no exit works)
        s.f += 2
    was = (32, 128)
    for i, (room, (x, y)) in enumerate(sorted(entries().items())):
        s.hero(i % 6)
        s.go(room, x, y)
        s.f -= 170
        for k in range(8):                                      # (first our list of exits, then they work: else the room's own one could be quicker)
            hold(*was, exits=k > 2)
        s.f += 28                                               # (the room is loaded)
        for _ in range(24):
            hold(x, y)
        end = 256 * len(screens(room)) - 24
        while x > 24:
            x = max(x - 16, 24)
            hold(x, y)
        while x < end:
            x = min(x + 16, end)
            hold(x, y)
        for _ in range(4):
            hold(x, y)
        was = (x, y)
    return s


def past():
    """he stands in front of every shop, hospital and church, and goes on"""
    s = W.Run(11)
    s.new_game()
    for i, (room, ex) in enumerate((room, ex) for room in ROM.rooms() for ex in ROM.exits(room) if ex[4] & 31 in (2, 3, 5, 10, 12)):
        s.hero(i % 6)
        s.go(room, ex[0] + 8, max(ex[1] - 16, 16), hover=True)
        s.f += 60
    return s


def check_doors(logs, without_up):
    every = {(room, i) for room in ROOMS for i, ex in enumerate(ROM.exits(room)) if ex[4] & 31 not in W.EDGE + (6, 7, 8, 16, 17, 29)}       # (water, lava, chests ...: not to be opened)
    opened = {(int(m[2], 16), int(m[1])) for log in logs for m in (re.match(r"\[wb3_map\] exit (\d+) \(type \d+\) of room (\w{4}) opens", x) for x in log) if m}
    bad = {"exit %d of room %04X never opened" % (i, room) for room, i in every - opened}
    return bad | {"counts although he only stood there: " + x for x in without_up if x.endswith("opens")}, len(every)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = os.path.abspath(sys.argv[1])
    os.makedirs(out, exist_ok=True)
    wrong = 0

    def say(what, bad, good):
        nonlocal wrong
        wrong += len(bad)
        print("%s: %s" % (what, "; ".join(sorted(bad)[:12]) or good))
    with ThreadPoolExecutor(10) as pool:
        all_of_it, stood = pool.submit(play, out, "tour", tour()), pool.submit(play, out, "past", past())
        runs = {name: pool.submit(play, out, name, fn(ROM, n)) for name, (fn, n) in W.SCEN.items()}
        log = all_of_it.result()
        at = places(log)
        say("1. places", check_places(at), "%d of %d rooms on %d maps, %d behind doors, none hidden by another" % (
            sum(v[0] >= 0 for v in at.values()), len(ROOMS), len({v[0] for v in at.values() if v[0] >= 0}), sum(v[4] > 0 for v in at.values())))
        bad, been, doors = set(), set(), set()
        for name, r in runs.items():
            for a, b in zip((bad, been, doors), check_played(r.result(), at)):
                a |= b
        shut, ndoors = check_doors([r.result() for r in runs.values()], stood.result())
    bad |= {"%04X (number %d of map %d) never entered through its door" % (r, v[4], v[0]) for r, v in at.items() if v[4] and r not in doors}
    say("2. played", bad, "%d scenarios, %d rooms, the marker always at his block, every room behind a door entered through it" % (len(runs), len(been)))
    left = {}
    for line in log:
        m = re.match(r"\[wb3_map\] .* area (\d+) .* (\d+) of (\d+) left", line)
        if m:
            left[int(m[1])] = (int(m[2]), int(m[3]))
    areas = {v[0] for v in at.values() if v[0] >= 0}
    say("3. all of it", ["map %d: %s of %s columns left" % (a, *left.get(a, ("all", "?"))) for a in areas if left.get(a, (1,))[0]],
        "0 left on all %d maps (%d columns)" % (len(areas), sum(v[1] for v in left.values())))
    say("4. doors", shut, "all %d opened, none counts when he only stands there" % ndoors)
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
