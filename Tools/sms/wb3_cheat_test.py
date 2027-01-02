#!/usr/bin/env python3
"""Wonder Boy III: do the cheats that change his moves or the shops do what they say, and nothing else? And the panel's AP / DP / CP.

  python -I Tools/sms/wb3_cheat_test.py <outdir>          about 10 s; needs the ROM and the built game

Reads where the hero is from the log of WB3_POS (wb3_qol.c), step by step of the game (a step = two pictures):
1. NO WATER SLOWDOWN: a walk and a jump under water are the same curve as on land (off: slower, as in the original); a spring under water throws him as
   high as one on land; Piranha-Man, who swims, moves as without the cheat.
2. INFINITE JUMPS: the button pressed six times takes everybody to the top of the screen, Hawk-Man (he flies) as without it; pressed once or held
   down it is one jump, as in the original.
3. FREE SHOPS: the village's Knight Shield (92 CP, 1140 gold), for a hero with and without the gold and the charm: without the cheat he needs both, with it neither.
4. INFINITE KEYS: every locked door of the game, without and with a key: without the cheat it opens only with one and takes it; with it always, and the key count stays.
5. AP / DP / CP in the side panel = the status screen's, for all forms and all 30 pieces of equipment.
6. GOLD X100: "GET 1100 GOLD" in the header goes away without leaving its first digit behind (the game gives 99 at most and clears one column too few for four digits).
(The cheats about his form: wb3_form_test.py; PASSWORD MEMORY: wb3_pass_test.py.)
Facts: Docs/notes/wonder-boy-3.md "One place each"."""
import glob
import os
import random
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
FORM = ("Hu-Man", "Lizard-Man", "Mouse-Man", "Piranha-Man", "Lion-Man", "Hawk-Man")
LAND, SEA = (0x80B4, 360, 176), (0x819E, 296, 176)              # level ground, 20 blocks and more; the same at the bottom of the sea
SKY = (0x8492, 1240, 176)                                       # nothing above him, and no exit there
OPEN_SEA = (0x81C2, 488, 176)                                   # ten free blocks above him (at the top a way out)
SPRINGS = (0x80B4, 1096, 160), (0x82BE, 440, 176)               # on land, under water
OUT, LOG = "", {}


def run(name, steps, frames, **options):
    """{frame after the jump into the room: (x, y, speed x, y, flags, state, form, HP, the game's AP DP CP, the panel's)}, the last RAM"""
    s = W.Run(1)
    s.new_game()
    start = steps(s)
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    s.write(os.path.join(d, "in"))
    with open(os.path.join(d, "test.ini"), "w") as f:
        f.write("".join("%s = %d\n" % o for o in options.items()))
    n, png = start + frames, os.path.join(d, "last.png")
    env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0", WB3_QOL_INI="test.ini", WB3_POS="1", WB3_LOG="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])
    r = subprocess.run([EXE, ROM_FILE, "--frames", str(n + 1), "--dump-frame", str(n), "--dump-out", png, "--press-file", os.path.join(d, "in.press.txt"), "--poke-file",
                        os.path.join(d, "in.poke.txt")], cwd=d, env=env, capture_output=True, text=True, errors="replace")
    out = {}
    LOG[name] = r.stderr
    for line in r.stderr.splitlines():
        if line.startswith("[wb3_pos]"):
            v = line.split()[1:]
            out[int(v[0]) - start] = tuple(int(q, 16 if i in (4, 5) else 10) for i, q in enumerate(v[1:]))
    return out, open(png + ".ram", "rb").read()


def moves(place, form, keys):
    """he stands at the place, nobody else is there; then the keys [(which, held for, until the next)]"""
    def steps(s):
        s.hero(form, 1)
        s.go(*place)
        s.alone()
        s.f += 40
        s.alone()
        at = s.f
        for k in keys:
            s.key(*k)
        return at
    return steps


def curve(name, place, form, keys, frames=150, **options):
    """his way from there, step by step (where he stands still: once)"""
    r, _ = run(name, moves(place, form, keys), frames, **options)
    way = [(r[k][0] - r[0][0], r[k][1] - r[0][1]) for k in range(frames)]
    return [q for k, q in enumerate(way) if k == 0 or q != way[k - 1]]


def top(way):
    return -min(y for _, y in way)


def spring(name, place, form, **options):
    """how high it throws him: he falls onto it"""
    room, x, y = place

    def steps(s):
        s.hero(form, 1)
        s.go(room, x, y - 40)
        s.alone()
        return s.f
    r, _ = run(name, steps, 190, **options)
    ks = [k for k in sorted(r) if k > -150 and r[k][0] == x]
    land = next(k for k in ks if r[k][1] == y)
    return y - min(r[k][1] for k in ks if k >= land)


def shop(name, gold, stones, **options):
    """does he own the Knight Shield afterwards, his gold"""
    def steps(s):
        s.hero(1, 1)
        s.put(0xCF2F, 0)
        s.put(0xCF48, stones)
        s.put(0xCF55, 0, 0, 0, 0, gold, 0)
        s.go(0x80B4, 192, 176)
        s.alone()
        s.key("U", 60, 260)
        for _ in range(3):
            s.key("B", 6, 90)
        return s.f
    _, ram = run(name, steps, 0, **options)
    return ram[0xF2F] & 1, sum(ram[0xF55 + i] * 10 ** i for i in range(6))


def locked(rom):
    """[(room, exit)]: the doors that ask for a key (types 11, 12 every time, 18-21 once: a bit of $CF5C). In all 178 rooms: no exit leads to the
    falling castle ($806C), so rooms() does not have it"""
    return [(room, ex) for room in range(0x8000, 0x8C84, 18) for ex in rom.exits(room) if ex[4] & 31 in (11, 12, 18, 19, 20, 21)]


def door(name, rom, room, ex, keys, **options):
    """he stands at the door and holds UP: (is he in the room behind it, his keys, the open locks)"""
    def steps(s):
        s.hero(1, 1)
        s.put(0xCF49, 0x80 | keys)
        s.put(0xCF5C, 0)
        s.go(room, ex[0] + 8, ex[1] - 16)
        s.door(ex[0] + 8, ex[1] - 8)
        s.f += 110
        return s.f
    _, ram = run(name, steps, 0, **options)
    to = rom.w(ex[5] + 4)
    here = bytes(ram[0xF5E:0xF64])
    where = [r for r in (room, to) if here == bytes(rom.b(r + i) for i in range(6))]
    return (where == [to]) if where else None, ram[0xF49], ram[0xF5C]


def points(form, gear, stones):
    """AP, DP, CP on the open status screen: the game's, the panel's"""
    def steps(s):
        s.hero(form, gear)
        s.put(0xCF48, stones)
        s.go(*LAND)
        s.key("P", 5, 90)
        return s.f
    r, _ = run("pt%d%d" % (form, gear), steps, 0)
    return r[-1][8:11], r[-1][11:14]


def header():
    """the header's second line while he gets 1000 gold or more at once, and after that"""
    rom = W.Rom(ROM_FILE)

    def steps(until):
        def go(s):
            t = W.SCEN["enemies_0"][0](rom, 0)
            s.press, s.poke = ([e for e in q if e[0] <= until] for q in (t.press, t.poke))
            return min(t.f, until)
        return go
    options = dict(gold_multiplier=100, infinite_life=1, damage_dealt=10)
    run("gold", steps(10 ** 9), 0, **options)
    at = next(int(f) for f, v in re.findall(r"\[wb3\] (\d+) gold \d+ x100 -> (\d+)", LOG["gold"]) if int(v) >= 1000)
    out = []
    for k in (20, 90):
        run("gold%d" % k, steps(at), k, **options)
        with open(os.path.join(OUT, "gold%d" % k, "last.png.vram"), "rb") as f:
            out.append("".join(chr(c) for c in f.read()[0x3800 + 64 + 2 * 20:0x3800 + 128:2]))
    return out


def main():
    global OUT
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    OUT = os.path.abspath(sys.argv[1])
    walk, jump = [("R", 44, 100)], [("B", 6, 6)]             # (a longer walk under water ends at a fish)
    six, held = [("B", 5, 14)] * 6, [("B", 120, 120)]
    bad = []

    def check(ok, what):
        if not ok:
            bad.append(what)
    with ThreadPoolExecutor(12) as pool:
        go = pool.submit
        water = {(f, k, w): go(curve, "w%d%s%d" % (f, k, w), LAND if w == 2 else SEA, f, keys, 70, no_water_slowdown=w % 2)
                 for f in range(5) for k, keys in (("walk", walk), ("jump", jump)) for w in (0, 1, 2)}       # off, on, on land
        thrown = {(f, w): go(spring, "s%d%d" % (f, w), SPRINGS[w < 2], f, no_water_slowdown=w % 2) for f in (0, 2, 3) for w in (0, 1, 2)}
        air = {(f, k, on): go(curve, "a%d%s%d" % (f, k, on), SKY, f, keys, infinite_jumps=on) for f in range(6) for k, keys in (("one", jump), ("held", held), ("six", six)) for on in (0, 1)}
        sea = {f: go(curve, "o%d" % f, OPEN_SEA, f, six + six, 260, infinite_jumps=1) for f in (0, 1, 2, 4)}
        shops = {k: go(shop, "b%d%d%d" % k, 5 * k[0], 99 * k[1], free_shops=k[2]) for k in [(g, c, f) for g in (0, 1) for c in (0, 1) for f in (0, 1)]}
        rom = W.Rom(ROM_FILE)
        doors = {(room, ex, k, on): go(door, "k%04X%d%d" % (room, k, on), rom, room, ex, k, infinite_keys=on) for room, ex in locked(rom) for k in (0, 1) for on in (0, 1)}
        rnd = random.Random(3)
        stats = {(f, g): go(points, f, g, rnd.choice((0, 1, 7, 40, 99))) for f in range(6) for g in range(10)}
        gold = go(header)
        for f in range(5):
            for k in ("walk", "jump"):
                off, on, land = (water[f, k, w].result() for w in (0, 1, 2))
                if f == 3:
                    check(on == off, "NO WATER SLOWDOWN changes Piranha-Man's %s" % k)
                else:
                    check(on == land, "%s: a %s under water is not the one on land" % (FORM[f], k))
                    check(off != land or (f, k) == (1, "walk"), "%s: the original is not slower under water (%s)" % (FORM[f], k))       # (Lizard-Man walks as fast there)
        for f in (0, 2):
            check(thrown[f, 1].result() == thrown[f, 2].result(), "%s: a spring under water throws %d pixels high, on land %d" % (FORM[f], thrown[f, 1].result(), thrown[f, 2].result()))
        check(thrown[3, 1].result() == thrown[3, 0].result(), "NO WATER SLOWDOWN changes Piranha-Man's spring")
        high = {}
        for f in range(6):
            for k in ("one", "held", "six"):
                off, on = air[f, k, 0].result(), air[f, k, 1].result()
                high[f, k] = top(on)
                check((on != off) == (k == "six" and f != 5), "INFINITE JUMPS, %s, %s: %s" % (FORM[f], k, "nothing happens" if on == off else "not as in the original"))
            check(f == 5 or high[f, "six"] == 160, "%s: six jumps in the air are only %d pixels" % (FORM[f], high[f, "six"]))
        for f, r in sea.items():
            check(top(r.result()) >= 150, "%s: jumps under water only reach %d pixels" % (FORM[f], top(r.result())))
        for (g, c, f), r in shops.items():
            want = bool(f or (g and c))
            check(r.result() == (int(want), 50000 * g - 1140 * (want and not f)), "shop: gold %d, %d charm stones, FREE SHOPS %d: owned / gold %s" % (50000 * g, 99 * c, f, r.result()))
        check(len(doors) == 28, "%d runs at locked doors, not 7 x 4" % len(doors))
        for (room, ex, k, on), r in doors.items():
            opened, t = bool(k or on), ex[4] & 31
            want = (opened, 0x80 | (k if on else 0), 1 << (t - 18) if opened and t >= 18 else 0)
            check(r.result() == want, "door of room %04X (type %d), keys %d, INFINITE KEYS %d: open / keys / locks %s, not %s" % (room, t, k, on, r.result(), want))
        for (f, g), r in stats.items():
            game, panel = r.result()
            check(game == panel, "%s, equipment %d: the game says AP %d DP %d CP %d, the panel %d %d %d" % (FORM[f], g, *game, *panel))
        get, after = gold.result()
        check(re.fullmatch(r"01 \d{4} GOLD", get) and re.fullmatch(r"01   [ \d]{5}\d ?", after), "GOLD X100: the header says '%s', then '%s'" % (get, after))
        off, on = (water[0, "jump", w].result() for w in (0, 1))
        print("a jump under water: %d pixels high, %d steps; with NO WATER SLOWDOWN %d, %d" % (top(off), len(off), top(on), len(on)))
        print("%d runs: %s" % (len(water) + len(thrown) + len(air) + len(sea) + len(shops) + len(doors) + len(stats), "; ".join(bad) or "all as it should be"))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
