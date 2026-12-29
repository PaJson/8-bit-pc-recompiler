#!/usr/bin/env python3
"""Wonder Boy in Monster World: do INFINITE JUMPS and NO WATER SLOWDOWN do what they say, and can nobody get stuck through them?

  python -I Tools/sms/mw5_cheat_test.py <outdir>          about 20 s; needs the ROM and the built game

1. INFINITE JUMPS: pressed once or held down it is the original's jump, dot for dot; pressed again and again he rises to the top of the picture and no further;
   a second jump works in front of every house, sign and rope of the fairy village, too; through an open way at the top he gets out; the demo is the same.
2. NO WATER SLOWDOWN, with each pair of boots: his top speed in the sea is the one on land and he stops as fast (in the original he drifts on); strokes and diving are as much
   faster; on land and with the cheat off nothing changes.
3. No traps, from the ROM: all he can get to in every room with jumps in mid-air (mw5_jump, mw5_top in mw5_qol.c), and from each of these places a way out.
   A place without one is wrong unless the original has it, too.
4. The running game, all rooms, buttons at random with the cheat on: he is never at a place the model does not know.
Facts: Docs/notes/monster-world.md."""
import glob
import os
import random
import statistics
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import mw5_scenario as M  # noqa: E402

ROM_FILE = (glob.glob(os.path.join(ROOT, "ROMs", "sms", "Wonder Boy in Monster World*.sms")) or sys.exit("no Monster World ROM in ROMs/sms"))[0]
EXE = os.path.join(ROOT, "Games", "sms", "wonder-boy-monster-world", "build", "WonderBoyMonsterWorldRecomp.exe")
ROOMS = [n for n in range(0x45) if n not in M.BOSS and n not in M.HOUSE and n != 0x1A]        # (no way leads to $1A)
WATER = (0x21, 0x25, 0x44)
BOOTS = (336, 384, 416, 512, 592)                               # his top speed on land (bank 22 $A64A), 256 = a dot a picture
TOP, STEP, JUMP = 160, 4, 5
OUT = ""


# ---- the model: a place = (x / 4, y / 8, rows a jump from the ground still rises, steps to the side on this row); his feet are at y + 16 ----
def explore(job):
    """(room, cheat): ({places (x / 4, y / 8)}, {those without a way out})"""
    n, cheat = job
    rom = M.Rom(ROM_FILE)
    r = rom.rooms[n]
    w, h = 16 * r.w, 10 * r.h
    at = [[r.attribute(c, k) for c in range(w)] for k in range(h)]
    doors = [d for d in rom.doors if d[0] == n]
    nx, ny = 4 * w, 2 * h

    def kind(x, y):
        return 1 if not 0 <= x < 16 * w else at[y >> 4][x >> 4] if 0 <= y < 16 * h else 0
    hard = [a in (1, 3, 4) for a in range(256)]                 # (the whole number: $41, a person, is no wall)
    side = {d: [[any(hard[kind(STEP * i + d, 8 * j + dy)] for dy in (13, 0, -12)) for j in range(ny)] for i in range(nx)] for d in (-9, 8)}
    head = [[hard[kind(STEP * i, 8 * j - 12)] for j in range(ny)] for i in range(nx)]
    under = [[kind(STEP * i, 8 * j + 16) for j in range(ny)] for i in range(nx)]
    rope = [[8 in (kind(STEP * i, 8 * j - 8) & 15, kind(STEP * i, 8 * j + 8) & 15) for j in range(ny)] for i in range(nx)]
    ups = {c for d in doors if d[3] == 0 for c in (range(w) if d[1] == 0x80 else range(16 * d[1], 16 * d[1] + 16) if d[2] == 0x80 else range(16 * d[1] + d[2], 16 * d[1] + d[2] + 3))}
    swims = n in WATER

    def stands(i, j):
        u = under[i][j]
        return hard[u] or 5 <= u <= 7 or (u in (2, 8) and not j & 1 and not (u == 8 and rope[i][j]))

    def nexts(q):
        i, j, up, c = q
        o, ground, high = [], stands(i, j), 8 * j < TOP
        if c < 6 or ground or not (high or up):                 # (in a jump and above the picture: a few dots to the side on each row)
            k = c + 1 if (high or up) and not ground else 0
            if i > 1 and not side[-9][i][j]:
                o.append((i - 1, j, up, k))
            if i < nx - 2 and not side[8][i][j]:
                o.append((i + 1, j, up, k))
        if j and (rope[i][j] or swims) and not head[i][j - 1]:
            o.append((i, j - 1, 0, 0))
        if j < ny - 3 and (rope[i][j] or under[i][j] == 8):
            o.append((i, j + 1, 0, 0))
        if up:
            o.append((i, j, 0, c))
            if j and not head[i][j - 1]:
                o.append((i, j - 1, up - 1, 0))
        elif ground:
            o.append((i, j, JUMP, 0))
            if 5 <= under[i][j] <= 7 and j < ny - 3:            # (down a slope)
                o.append((i, j + 1, 0, 0))
        elif j < ny - 1:
            o.append((i, j + 1, 0, 0))
        if cheat and not ground and not up and j and not head[i][j - 1] and (8 * j - 8 >= TOP or i // 4 in ups):
            o.append((i, j - 1, 0, 0))
        return o

    def way_out(i, j):
        x, y = STEP * i, 8 * j
        return (stands(i, j) and any(kind(x - k, y - 8) >> 4 in (1, 2, 5) for k in (7, 9))) or any(
            (d[1] == 0xFF and x <= 8 and y // 160 == d[3]) or (d[1] == r.w and x >= 16 * w - 8 and y // 160 == d[3]) or
            (d[3] == r.h and y >= 16 * h - 16 and x // 256 == d[1]) or (d[3] == 0 and y < TOP + 16 and i // 4 in ups) for d in doors)
    todo = []
    for d in rom.doors:
        if d[5] == n:
            y, x = r.place(d[6])
            todo.append((min(max(x // STEP, 1), nx - 2), min(((y >> 8) * 160 + (y & 255)) // 8, ny - 1), 0, 0))
    seen, back = set(todo), {}
    todo = list(seen)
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
    return {q[:2] for q in seen}, {q[:2] for q in seen - good}


# ---- the running game ----
def alone(s, f0, f1):
    """nobody else in the room from picture f0 to f1"""
    s.poke += [(k, 0xC320 + 32 * i, 0) for k in range(f0, f1, 4) for i in range(15)]


def run(name, s, **options):
    """{frame: (state, room, x, y, speed x, y, what he does, in the water, on a ladder)}"""
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    s.write(os.path.join(d, "in"))
    with open(os.path.join(d, "test.ini"), "w") as f:
        f.write("".join("%s = %d\n" % o for o in options.items()))
    env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0", MW5_QOL_INI="test.ini", MW5_POS="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])
    r = subprocess.run([EXE, ROM_FILE, "--frames", str(s.f), "--press-file", os.path.join(d, "in.press.txt"), "--poke-file", os.path.join(d, "in.poke.txt")],
                       cwd=d, env=env, capture_output=True, text=True, errors="replace")
    if "stopped after %d frames; dispatch misses: 0" % s.f not in r.stderr:
        sys.exit("%s: did not run to its end: %s" % (name, r.stderr[-300:]))
    out = {}
    for line in r.stderr.splitlines():
        if line.startswith("[mw5_pos]"):
            v = line.split()[1:]
            out[int(v[0])] = tuple(int(q, 16 if i in (1, 6) else 10) for i, q in enumerate(v[1:]))
    return out


def way(name, rom, room, x, y, keys, gear=4, frames=200, **options):
    """[(x, y, speed x, y)], picture by picture (a speed can be a half finished sum there)"""
    s = M.Run(1, rom)
    s.new_game()
    s.hero(gear)
    s.go(room, y, x)
    s.f += 30
    at = s.f
    alone(s, at - 60, at + frames)
    for k in keys:
        s.key(*k)
    s.f = at + frames
    r = run(name, s, **options)
    return [r[k][2:6] for k in range(at, at + frames)]


def village(rom, cheat):
    """two presses at every other block of the fairy village: [how high he gets]"""
    s = M.Run(2, rom)
    s.new_game()
    s.hero(4)
    at = []
    for c in range(2, 62, 2):
        s.at(0x0B, c, 11)
        alone(s, s.f - 60, s.f + 70)
        s.f += 10
        at.append(s.f)
        s.key("B", 4, 14)
        s.key("B", 4, 50)
    r = run("village_%d" % cheat, s, infinite_jumps=cheat)
    return [r[f][3] - min(r[k][3] for k in range(f, f + 60)) for f in at]


def leaves(rom, cheat):
    """room $1F, under the shaft in its ceiling: again and again up. The room he is in afterwards"""
    s = M.Run(3, rom)
    s.new_game()
    s.hero(4)
    s.at(0x1F, 7, 14)
    alone(s, s.f - 60, s.f + 300)
    for _ in range(18):
        s.key("B", 4, 14)
    s.f += 200
    return run("leaves_%d" % cheat, s, infinite_jumps=cheat)[s.f - 1][1]


def wild(job):
    """buttons at random, with the cheat: {(room, x, y)} where he was"""
    n, rom = job
    s, r = M.Run(700 + n, rom), random.Random(n)
    s.new_game()
    s.hero(4)
    s.go(n, side=next((d[6] for d in rom.doors if d[5] == n), 0))
    first, end = s.f, s.f + 1500
    alone(s, first - 60, end)
    s.poke += [(k, 0xC662, 0) for k in range(first, end, 8)]    # (no texts)
    while s.f < end:
        side = r.choice("RRLL ")
        side = "" if side == " " else side
        for _ in range(r.randint(2, 14)):
            s.key(side + "B", 4, r.randint(6, 20))
            s.press[-1] = (s.press[-1][0], side)
    s.f = end
    out, room, fresh, last = set(), n, True, None
    for f, v in sorted(run("wild_%02X" % n, s, infinite_jumps=1, infinite_life=1).items()):
        if f < first:
            continue
        if v[1] != room:                                        # ($C600 is the next room while the old one still fades out)
            room, fresh = v[1], False
        fresh |= v[0] == 4
        if fresh and v[0] == 5 and v[6] in (1, 5, 0x21) and last is not None and abs(v[3] - last) < 40:        # (else y is half written: 160 lines a screen)
            out.add((v[1], v[2], v[3]))
        last = v[3]
    return out


def state(cheat):
    d = os.path.join(OUT, "demo_%d" % cheat)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, "test.ini"), "w") as f:
        f.write("infinite_jumps = %d\nno_water_slowdown = %d\n" % (cheat, cheat))
    env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0", MW5_QOL_INI="test.ini", SMS_STATE_EVERY="1", SMS_STATE_LOG=os.path.join(d, "state.log"), PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"])
    subprocess.run([EXE, ROM_FILE, "--frames", "9000"], cwd=d, env=env, capture_output=True)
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
    one, held, many, right = [("B", 6, 6)], [("B", 90, 90)], [("B", 4, 14)] * 10, [("R", 40, 40)]
    strokes = [("B", 4, 12)] * 8
    with ProcessPoolExecutor(12) as model, ThreadPoolExecutor(6) as game:
        go = game.submit
        places = {j: model.submit(explore, j) for j in [(n, c) for n in ROOMS for c in (True, False)]}
        jump = {(k, c): go(way, "jump_%s_%d" % (k, c), rom, 0x00, 200, 272, keys, infinite_jumps=c, no_water_slowdown=c) for k, keys in (("one", one), ("held", held), ("many", many), ("right", right)) for c in (0, 1)}
        doors, out = [go(village, rom, c) for c in (0, 1)], [go(leaves, rom, c) for c in (0, 1)]
        sea = {(k, g, c): go(way, "sea_%s_%d%d" % (k, g, c), rom, 0x25, 600, 200 if k == "down" else 300, keys, g, 100, no_water_slowdown=c)
               for k, keys in (("left", [("L", 30, 30)]), ("strokes", strokes), ("down", [("D", 60, 60)])) for g in range(5) for c in (0, 1)}
        walks, demo = [go(wild, (n, rom)) for n in ROOMS], [go(state, c) for c in (0, 1)]
        bad = {"%s: not the original's" % k for k in ("one", "held", "right") if jump[k, 0].result() != jump[k, 1].result()}
        off, on = (min(v[1] for v in jump["many", c].result()) for c in (0, 1))
        if off != min(v[1] for v in jump["one", 0].result()) or on != TOP or jump["many", 1].result()[-1][1] != 272:
            bad.add("pressed ten times: up to %d (cheat off %d), not %d" % (on, off, TOP))
        a, b = (r.result() for r in doors)
        bad |= {"village, column %d: %d dots high, without the cheat %d" % (2 * i + 2, y, x) for i, (x, y) in enumerate(zip(a, b)) if y < x + 12 and x}
        if [r.result() for r in out] != [0x1F, 0x1D]:
            bad.add("the shaft of room 1F leads to %s" % [("%02X" % r.result()) for r in out])
        if demo[0].result() != demo[1].result() or not demo[0].result():
            bad.add("the demo is not the same")
        say("1. jumps", bad, "once, held and a walk = the original; again and again = up to the top of the picture; in front of all doors, signs and ropes; out at the top; the demo is the same")
        bad = set()
        for g, fast in enumerate(BOOTS):
            for c in (0, 1):
                v = sea["left", g, c].result()
                speed, stop = statistics.mode(-q[2] for q in v[20:30]), next((k for k in range(31, 100) if v[k][2] == 0), 100) - 30
                if speed != (fast if c else 256) or (c and stop > 11) or (not c and stop < 20):
                    bad.add("boots %d, cheat %d: top speed %d, stops after %d pictures" % (g, c, speed, stop))
            dive = [max(q[3] for q in sea["down", g, c].result()) for c in (0, 1)]
            rise = [sea["strokes", g, c].result()[0][1] - sea["strokes", g, c].result()[95][1] for c in (0, 1)]
            if not abs(rise[1] * 256 / fast - rise[0]) <= 4 or dive != [512, 512 * fast // 256]:
                bad.add("boots %d: eight strokes lift him %d dots, with the cheat %d; diving %d, %d" % (g, *rise, *dive))
        say("2. water", bad, "top speed %s instead of 256 (by the boots), he stops as on land; strokes and diving as much faster" % ", ".join(map(str, BOOTS)))
        bad, new, same, known = set(), 0, 0, {}
        for n in ROOMS:
            (seen, stuck), old = places[n, True].result(), places[n, False].result()[1]
            known[n], new, same = seen, new + len(seen), same + len(stuck & old)
            if stuck - old:
                bad.add("room %02X: %d places without a way out, e.g. x %d y %d" % (n, len(stuck - old), STEP * min(stuck - old)[0], 8 * min(stuck - old)[1]))
        say("3. traps", bad, "%d places in %d rooms, none without a way out that the original does not have (%d)" % (new, len(ROOMS), same))
        bad, count = {}, 0
        for w in walks:
            for n, x, y in w.result():
                r = rom.rooms[n]
                if n not in known or not 4 <= x < 256 * r.w - 4 or y >= 160 * r.h - 16:       # (on his way out)
                    continue
                count += 1
                if not any((i, j) in known[n] for i in range(x // 4 - 1, x // 4 + 3) for j in range(y // 8 - 1, y // 8 + 3)):
                    bad.setdefault(n, []).append((x, y))
        say("4. at random", {"room %02X: %d places the model does not know, e.g. %s" % (n, len(v), sorted(v)[:3]) for n, v in bad.items()}, "%d places in the running game, the model knows them all" % count)
    sys.exit(1 if wrong else 0)


if __name__ == "__main__":
    main()
