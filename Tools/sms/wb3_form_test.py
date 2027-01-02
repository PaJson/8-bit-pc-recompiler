#!/usr/bin/env python3
"""Wonder Boy III: the hero's form (options ALL FORMS and CHANGE ANYWHERE, page FORMS; Common/sms/WonderBoy3/wb3_form.c).

  python -I Tools/sms/wb3_form_test.py <outdir> [exe]          about 15 s; needs the ROM and the built game

1. The six rooms that change his form: without the option the forms up to the one after the last dragon, then Lizard-Man again (as in the original); with
   ALL FORMS all six in turn.
2. X / Y (CHANGE ANYWHERE): both ways round, the same forms as in the rooms; nothing without the option, in the demo, for Hu-Man without ALL FORMS, in the ending.
3. After a change the picture is the same, pixel by pixel, as if he had come in that form, Lizard-Man's flame too; AP / DP / CP are the new form's.
4. Mouse-Man at tight places of all 166 rooms (tunnels, under ceilings, beside walls) and on every kind of climbing wall gets big: the new body is free and as near
   as can be (worked out here from the ROM), or there is no such place and he stays Mouse-Man. Then nobody touches a button, and the game must never move him to the
   side without any speed: that is what it does with a hero inside a wall.
5. All scenarios of wb3_scenario.py with X / Y pressed at random, every cheat on: no dispatch miss, no stack line; in the rooms his body's middle is never inside a wall.
6. The original's own way, hidden: Tasmanian Sword, a strike in the air, button 2 of the second controller (and nothing else): the next form.
Facts: Docs/notes/wonder-boy-3.md "Forms"."""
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

ROM_FILE = (glob.glob(os.path.join(ROOT, "ROMs", "sms", "Wonder Boy III*(USA, Europe).sms")) or sys.exit("no Wonder Boy III ROM in ROMs/sms"))[0]
EXE = os.path.join(ROOT, "Games", "sms", "wonder-boy-3", "build", "WonderBoy3Recomp.exe")
FORM = ("Hu-Man", "Lizard-Man", "Mouse-Man", "Piranha-Man", "Lion-Man", "Hawk-Man")
ROOMS = (0x8B2E, 0x8B40, 0x8B52, 0x8B64, 0x8B76, 0x8B88)       # exit type 17
HIGH, HALF = (23, 28, 13, 22, 26, 23), (7, 7, 6, 7, 7, 7)       # his body: y - high .. y - 1, x - half .. x + half (bank 6, the animations)
LAND = (0x80B4, 360, 176)                                       # level ground
CHEATS = dict(infinite_life=1, infinite_weapons=1, infinite_keys=1, infinite_jumps=1, free_shops=1, keep_weapons=1, no_water_slowdown=1)
BOTH = dict(all_forms=1, change_anywhere=1)
OUT = ""
NEAR = sorted((abs(a) + abs(b), a, b) for a in range(-8, 9) for b in range(-16, 17) if abs(a) + abs(b) <= 16)
X, Y, SPEED, STATE, NOW, EXITS, HANGS = 0, 1, 2, 5, 6, 14, 15    # in a line of WB3_POS
POS = re.compile(rb"\[wb3_pos\] (\d+) ([^\r\n]+)")
CHANGE = re.compile(rb"\[wb3\] (\d+) form (\d) at (-?\d+),(-?\d+)(?: -> (\d) at (-?\d+),(-?\d+)([a-z ]*)|: no room for (\d))")


class Result:
    """pos(frame): the line of WB3_POS (read only when asked for: there are millions); change: [(frame, form, x, y, the new form, None = no room or (x, y, how))]"""
    def __init__(self, err, png):
        self.raw = dict(POS.findall(err))
        self.change = [(int(m[1]), int(m[2]), int(m[3]), int(m[4]), int(m[5] or m[9]), None if m[9] else (int(m[6]), int(m[7]), m[8].decode())) for m in CHANGE.finditer(err)]
        self.bad = [q.decode(errors="replace") for q in err.splitlines() if b"[stack]" in q or b"WARNING" in q] if b"[stack]" in err or b"WARNING" in err else []
        m = re.search(rb"stopped after (\d+) frames; dispatch misses: (\d+)", err)
        if not m or m[2] != b"0":
            self.bad.append("frames / misses: %s" % (m and m.groups(),))
        self.png = png

    def pos(self, frame):
        v = self.raw.get(b"%d" % frame)
        return v and [int(q, 16 if i in (4, 5) else 10) for i, q in enumerate(v.split())]

    def form(self, frame):
        return self.pos(frame)[NOW]


def run(name, s, last, press=(), pos=True, dump=False, **options):
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    s.write(os.path.join(d, "in"))
    with open(os.path.join(d, "test.ini"), "w") as f:
        f.write("".join("%s = %d\n" % o for o in options.items()))
    png = os.path.join(d, "last.png")
    env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0", WB3_QOL_INI="test.ini", WB3_LOG="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"],
               WB3_FORM_PRESS=",".join("%d:%d" % p for p in press))
    if pos:
        env["WB3_POS"] = "1"
    log = os.path.join(d, "log.txt")
    with open(log, "wb") as f:                                  # (not through a pipe: Python would wake up for every line, twelve runs at a time crawl then)
        subprocess.run([EXE, ROM_FILE, "--frames", str(last + 1), "--press-file", os.path.join(d, "in.press.txt"), "--poke-file", os.path.join(d, "in.poke.txt"),
                        *(("--dump-frame", str(last), "--dump-out", png) if dump else ())], cwd=d, env=env, stdout=subprocess.DEVNULL, stderr=f)
    with open(log, "rb") as f:
        return Result(f.read(), png)


def start(form, dragon=4, place=LAND, gear=1):
    s = W.Run(1)
    s.new_game()
    s.hero(form, gear)
    s.put(0xCF5B, dragon)
    s.go(*place)
    s.alone()
    s.f += 30
    s.alone()
    return s


# ---- 1. the rooms ----
def room(k, form, dragon, on):
    """he falls through the place as he comes in, then seven jumps through it: his forms one after the other"""
    s = start(form, dragon, (ROOMS[k], 128, 64))
    s.f += 170
    for _ in range(7):
        s.key("B", 16, 210)
    r = run("room%d_%d%d%d" % (k, form, dragon, on), s, s.f, all_forms=on)
    got = [r.form(f) for f in range(1540, s.f, 4)]
    return [q for i, q in enumerate(got) if i == 0 or q != got[i - 1]], r.bad


def want_room(form, dragon, on):
    out = [form]
    for _ in range(8):
        out.append((out[-1] + 1) % 6 if on else out[-1] + 1 if out[-1] + 1 <= min(dragon + 1, 5) else 1)
    return [q for i, q in enumerate(out) if i == 0 or q != out[i - 1]]


# ---- 2. X / Y ----
def buttons(form, dragon, keys, on, off=False):
    s = start(form, dragon)
    press = [(s.f + 20 + 20 * i, k) for i, k in enumerate(keys)]
    r = run("xy%d%d%d%d%d" % (form, dragon, keys[0], on, off), s, s.f + 40 + 20 * len(keys), press, all_forms=on, change_anywhere=not off)
    return [r.form(f + 14) for f, _ in press], r


def want_buttons(form, dragon, keys, on):
    have = range(6) if on else range(1, dragon + 2) if form and dragon < 5 else [form]
    out = []
    for k in keys:
        for _ in range(6):
            form = (form + (1 if k == 2 else 5)) % 6
            if form in have:
                break
        out.append(form)
    return out


# ---- 3. the picture ----
def picture(form, changed, flame):
    """the last picture, AP DP CP: he came in this form, or as another one and pressed X. flame: 1, 2 = while his flame flies, this picture or the next (a step of the
    game = two pictures, and when a step begins is not the same in both runs)"""
    s = start((form + 1) % 6 if changed else form) if changed or not flame else start(5, 4, (ROOMS[0], 128, 64))
    if flame and not changed:                                   # (written into the RAM, the form has no flame pictures: a room makes him Lizard-Man)
        s.f += 250
        s.go(*LAND)
        s.alone()
        s.f += 30
        s.alone()
    press = [(s.f + 10, 1)] if changed else []
    s.f += 40
    if flame:
        s.key("A", 6, 21 + flame)
    r = run("pic%d%d%d" % (form, changed, flame), s, s.f, press, dump=True, **(BOTH if changed else {}))
    v = r.pos(s.f)
    return open(r.png, "rb").read(), v[NOW], v[8:11], v[11:14], r.bad


# ---- 4. tight places ----
class Map:
    def __init__(self, rom, room):
        self.w = sum(rom.b(room + 10 + i) != 0xFF for i in range(6))
        scr = [rom.screen(rom.b(room + 10 + i)) for i in range(self.w)]
        self.b = [[scr[c // 16][16 * r + c % 16] for c in range(16 * self.w)] for r in range(11)]
        self.edges = [e for e in rom.exits(room) if e[4] & 31 in W.EDGE + (8, 17)]
        self.hurts = [e for e in rom.exits(room) if e[4] & 31 in (6, 7)]

    def solid(self, x, y):
        return not 0 <= x < 256 * self.w or self.b[min(max((y - 16) // 16, 0), 10)][x // 16] < 0x10

    def free(self, form, x, y):
        """is his body (at most 15 pixels wide, so in one or two columns) in no solid block?"""
        a, b = x - HALF[form], x + HALF[form]
        if a < 0 or b >= 256 * self.w:
            return False
        a, b = a >> 4, b >> 4
        for r in range(min(max(y - HIGH[form] - 16 >> 4, 0), 10), min(max(y - 17 >> 4, 0), 10) + 1):
            if self.b[r][a] < 0x10 or self.b[r][b] < 0x10:
                return False
        return True

    def nearest(self, form, x, y):
        """how far the nearest place is where this body is free (None: more than 16 away, or more than 8 to the side)"""
        return next((d for d, dx, dy in NEAR if self.free(form, x + dx, y + dy)), None)

    def inside(self, x, y, exits):
        return any(ex - 8 <= x <= ex + w + 8 and ey - h - 8 <= y <= ey + 8 for ex, ey, w, h, _, _ in exits)


def places(m, rnd, n):
    """(x, y) where Mouse-Man has room and a solid block is near, at no way out"""
    out = []
    for _ in range(4000):
        x, y = rnd.randrange(8, 256 * m.w - 8), rnd.randrange(30, 192)
        if rnd.random() < 0.6:
            y = y // 16 * 16                                    # on the ground (or in the air at that height)
        if m.free(2, x, y) and not m.free(1, x, y) and not m.inside(x, y, m.edges):
            out.append((x, y))
            if len(out) == n:
                break
    return out


def walls(m, rnd, n):
    """[(x, y, the button that makes him hang there)]: free places right beside and under climbing blocks (6)"""
    out = []
    for r in range(1, 11):
        for c in range(16 * m.w):
            if m.b[r][c] == 6:
                for x, y, k in ((16 * c - 7, 16 * r + 28, "R"), (16 * c + 22, 16 * r + 28, "L"), (16 * c + 8, 16 * r + 46, "U")):
                    if m.free(2, x, y) and not m.inside(x, y, m.edges) and not m.inside(x, y, m.hurts):
                        out.append((x, y, k))
    rnd.shuffle(out)
    return out[:n]


def tight(rom, room, hang):
    """one room: to each place as Mouse-Man, X or Y, then hands off for 50 pictures. (changes, moved, refused, off a wall, [what was wrong])"""
    m, rnd = Map(rom, room), random.Random(room + hang)
    todo = walls(m, rnd, 24) if hang else [(x, y, "") for x, y in places(m, rnd, 16)]
    if not todo:
        return 0, 0, 0, 0, []
    s, press = W.Run(1), []
    s.new_game()
    for i, (x, y, k) in enumerate(todo):
        s.hero(2, 1)
        s.put(0xCF5B, 4)
        s.go(room, x, y, hover=True)
        if k:
            s.press.append((s.f, k))
        way = {"R": (0, 1, 0, 0), "L": (0, 0xFF, 0, 0), "U": (0, 0, 0, 0xFC)}.get(k, (0, 0, 0, 0))         # his speed: into the wall, up to the ceiling
        for q in range(0, 1 if k else 8, 2):                    # exactly there
            s.poke += [(s.f + q, a, v) for a, v in ((0xC243, x & 255), (0xC244, x >> 8), (0xC246, y), (0xC271, 0), (0xC260, 0x83), *zip(range(0xC248, 0xC24C), way))]
        s.alone()
        s.f += 12 if k else 6
        s.press.append((s.f, ""))
        press.append((s.f, 1 + (i + room // 18) % 2))
        s.alone()
        s.f += 30
        s.alone()
        s.f += 24
    r = run("tight%d_%04X" % (hang, room), s, s.f, press, **BOTH, **CHEATS)
    wrong, moved, no, off = list(r.bad), 0, 0, 0
    exits = rom.w(room)
    for f, old, x, y, form, to in r.change:
        what = "room %04X, %s at %d,%d" % (room, FORM[old], x, y)
        if r.pos(f)[EXITS] != exits:                            # (he fell out of the room before)
            continue
        far = m.nearest(form, x, y)
        if not to:
            no += 1
            if far is not None:
                wrong.append("%s: no room for %s, but %d pixels away is some" % (what, FORM[form], far))
            continue
        moved += (x, y) != to[:2]
        off += "wall" in to[2]
        if far is None or not m.free(form, *to[:2]) or abs(to[0] - x) + abs(to[1] - y) != far:
            wrong.append("%s -> %s at %d,%d: the nearest place is %s pixels away" % (what, FORM[form], *to[:2], far))
        was = None
        for g in range(f + 1, f + 50):
            p = r.pos(g)
            if not p or p[EXITS] != exits or not p[STATE] & 15 or not 24 < p[Y] < 200:       # (another room or on the way there; lava)
                break
            if was and p[X] != was[X] and not p[SPEED] and not was[SPEED]:
                wrong.append("%s -> %s at %d,%d: the game pushes him from %d,%d to %d,%d" % (what, FORM[form], *to[:2], was[X], was[Y], p[X], p[Y]))
                break
            if p[HANGS]:                                        # (he could not use his special weapons: $4B22)
                wrong.append("%s -> %s: the game still takes him for Mouse-Man on a wall" % (what, FORM[form]))
                break
            was = p
    return len(r.change) - no, moved, no, off, wrong


# ---- 5. everything at random ----
def soak(rom, maps, name, k):
    """k: ALL FORMS; 2 = the scenario as it is, nobody changes him"""
    fn, n = W.SCEN[name]
    s = fn(rom, n)
    rnd, f, press = random.Random("%s%d" % (name, k)), 300, []
    while k < 2 and f < s.f:
        f += rnd.choice((3, 9, 25, 60, 140))
        press.append((f, rnd.choice((1, 2))))
    look = name.startswith(("rooms", "enemies"))
    r = run("soak%d_%s" % (k, name), s, s.f, press, look, **(dict(BOTH, all_forms=k, **CHEATS) if k < 2 else {}))
    inside, jumps, was = 0, {f for f, a, _ in s.poke if a == 0xCF5E}, None
    f = 1500
    while look and f < s.f:
        f += 60 if f in jumps else 2                            # (a jump into the next room: it is loaded; a step = two pictures)
        p = r.pos(f)
        m = maps.get(p[EXITS]) if p else None
        frozen = was and p and p[:4] == was[:4] and (p[2] or p[3] not in (0, 256))       # (he has gone through a way out: he is there already, the room's list of exits is not)
        if m and not frozen and p[STATE] & 15 and 32 <= p[Y] <= 176 and m.solid(p[X], p[Y] - 8):
            inside += 1
        was = p
    return sum(c[5] is not None for c in r.change), sum(c[5] is None for c in r.change), inside, r.bad


# ---- 6. the original's way ----
def second_pad(sword, pad):
    s = start(1)
    s.put(0xCF20, *[0x81 if i == sword else 1 for i in range(10)])
    s.put(0xCF66, sword)
    s.poke += [(s.f + k, 0xCF91, pad) for k in range(360)]      # (read from the port in every picture, so it has to be poked in every one)
    for _ in range(4):
        s.key("B", 14, 14)
        s.key("A", 6, 70)
    return run("pad%d_%02X" % (sword, pad), s, s.f).form(s.f)


def main():
    global OUT, EXE
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    OUT, EXE = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]) if len(sys.argv) == 3 else EXE
    rom, bad = W.Rom(ROM_FILE), []

    def check(ok, what):
        if not ok:
            bad.append(what)
    rooms = list(rom.rooms())
    maps = {rom.w(q): Map(rom, q) for q in rooms}
    with ThreadPoolExecutor(12) as pool:
        go = pool.submit
        place = {(k, f, d, on): go(room, k, f, d, on) for k in range(6) for f, d, on in ((1, k % 5, 0), (k, 4, 0), (k, 0, 1))}
        xy = {(f, d, k, on): go(buttons, f, d, [k] * 7, on) for f in (0, 1, 3) for d in (0, 2, 4) for k in (1, 2) for on in (0, 1)}
        xy.update({(1, 5, 2, 1): go(buttons, 1, 5, [2, 2], 1)})
        nothing = go(buttons, 1, 4, [2, 2, 1], 1, True)
        demo = go(run, "demo", W.demo(rom, 0), 9000, [(f, 2) for f in range(300, 9000, 50)], **BOTH)
        pics = {(f, c, fl): go(picture, f, c, fl) for f in range(6) for c in (0, 1) for fl in ((0, 1, 2) if f == 1 else (0,))}
        spots = [go(tight, rom, q, hang) for q in rooms for hang in (0, 1)]
        random_runs = {(n, k): go(soak, rom, maps, n, k) for n in W.SCEN for k in ((0, 1, 2) if n.startswith("rooms") else (1, 2) if n.startswith("enemies") else (1,))}
        pad = {(s, p): go(second_pad, s, p) for s, p in ((9, 0x20), (9, 0), (9, 0x30), (3, 0x20))}

        for (k, f, d, on), r in place.items():
            got, wrong = r.result()
            want = want_room(f, d, on)
            check(got[:len(want)] == want[:len(got)] and len(got) >= min(len(want), 2) and (not on or set(got) == set(range(6))) and not wrong,
                  "room %04X, %s, dragon %d, ALL FORMS %d: %s, not %s %s" % (ROOMS[k], FORM[f], d, on, got, want, wrong))
        for (f, d, k, on), r in xy.items():
            got, res = r.result()
            want = want_buttons(f, d, [k] * len(got), on) if d < 5 else [f] * len(got)
            check(got == want and not res.bad, "%s, dragon %d, %s, ALL FORMS %d: %s, not %s %s" % (FORM[f], d, " XY"[k], on, got, want, res.bad))
        check(nothing.result()[0] == [1, 1, 1], "X / Y change him without the option")
        check(not demo.result().change, "X / Y change him in the demo")
        for (f, c, fl), r in pics.items():
            shot, form, game, panel, wrong = r.result()
            check(form == f and not wrong, "%s: form %d %s" % (FORM[f], form, wrong))
            if c:                                               # (written into the RAM without a change, his values are still the old form's)
                check(game == panel, "%s: AP DP CP %s, should be %s" % (FORM[f], game, panel))
                if fl < 2:
                    check({shot, pics[f, c, fl and 2].result()[0]} & {pics[f, 0, q].result()[0] for q in {fl, fl and 2}},
                          "%s%s does not look as if he had come in this form" % (FORM[f], ", his flame," if fl else ""))
        done = [r.result() for r in spots]
        n, moved, no, off = (sum(r[i] for r in done) for i in range(4))
        bad += [w for r in done for w in r[4]][:12]
        check(n > 1500 and moved > 800 and no > 60 and off > 200, "too few tight places: %d changes, %d moved, %d refused, %d off a wall" % (n, moved, no, off))
        changes = refused = 0
        for (name, k), r in random_runs.items():
            a, b, c, wrong = r.result()
            changes, refused = changes + a, refused + b
            bad += ["%s: %s" % (name, w) for w in wrong[:3]]
            check(not c or c <= random_runs[name, 2].result()[2], "%s, ALL FORMS %d: %d steps with his middle inside a wall" % (name, k, c))       # (the scenario itself puts him into one)
        for (s, p), r in pad.items():
            check(r.result() == (5 if (s, p) == (9, 0x20) else 1), "the original's way, sword %d, second controller %02X: form %d" % (s, p, r.result()))
    print("rooms %d, buttons %d, pictures %d; tight places: %d changes (%d moved a little, %d off a wall), %d refused; at random: %d changes, %d refused" % (len(place), len(xy), len(pics), n, moved, off, no, changes, refused))
    print("; ".join(bad) or "all as it should be")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
