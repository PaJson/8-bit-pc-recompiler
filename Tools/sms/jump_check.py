#!/usr/bin/env python3
"""Do the jumps of a game's test scenarios arrive? (sh Tools/sms/scen_suite.sh <game> jumps <outdir> [scenario...] calls this)

  python -I Tools/sms/jump_check.py <wb3|ys|ml|mw5|u4|sonic2|sonic2-rev1|sonicchaos> "<exe>" "<ROM>" <workdir> [scenario...]

A scenario sends the hero to a place by pokes. When the game is busy at that moment (a text waits for a button, a room is being loaded, the
hero has died or fallen out of the world) it does not see them or writes over them: the place is not tested, and often every place after it is
lost as well. Lockstep does not notice: both sides do the same nothing. So after a change of a <game>_scenario.py: "0 did not arrive", else
"all rooms" is not true. (Found 2026-12-26: a quarter of the jumps in the Wonder Boy III and Ys scenarios had never arrived.)
For every jump the RAM is looked at a little later. A hero who has walked on into the next room by then counts as not arrived: look at the
few lines printed, they should be neighbors."""
import collections
import concurrent.futures
import os
import re
import subprocess
import sys


def wb3(pokes, rom):
    """$CF5E = our list of exits; the entry record at $DC10 ends with the room; there: the first 6 bytes of the room's record in $CF5E"""
    if 0xCF5E not in pokes or 0xDC14 not in pokes:
        return None
    room = pokes[0xDC14] | pokes[0xDC15] << 8
    key = rom[0x10000 + room - 0x8000:][:6]
    return "%04X" % room, (80, 120, 168), lambda ram: ram[0xF5E:0xF64] == key


def ys(pokes, rom):
    """$C01F = 3 loads the map $C181; there: the game plays (6), fights or shows something, no longer 3, on that map"""
    if pokes.get(0xC01F) != 3 or 0xC181 not in pokes:
        return None
    m = pokes[0xC181]
    return "map %d" % m, (100, 145), lambda ram: ram[0x181] & 0x7F == m and ram[0x1F] not in (1, 2, 3, 0x0F)


def ml(pokes, rom):
    """$C091 = 5 loads the area $C095, which takes 12 pictures and more; written over it is 0 at once"""
    if pokes.get(0xC091) != 5 or 0xC095 not in pokes:
        return None
    a = pokes[0xC095]
    return "area %02X" % a, (9,), lambda ram: ram[0x95] == a and ram[0x91] in (5, 6)


def mw5(pokes, rom):
    """$C6E5 = 1 leads to the room $C688"""
    if pokes.get(0xC6E5) != 1 or 0xC688 not in pokes:
        return None
    r = pokes[0xC688]
    return "room %02X" % r, (110, 139), lambda ram: ram[0x600] == r


def u4(pokes, rom):
    """$C600 = the state the game shall go to; there: the next one, its tasks run (bit 7)"""
    if 0xC600 not in pokes:
        return None
    n = pokes[0xC600]
    return "state %02X" % n, (60, 110), lambda ram: ram[0x600] & 0x80 and ram[0x600] & 0x7F >= n


def sonic(pokes, rom):
    """Sonic's place at $D511 / $D514, or zone and act with $D293 = load the level; there: he is near it, or that level plays.
    (3 of the places in each game count as lost: something there, like a glider, takes him along in the very next picture)"""
    if 0xD514 in pokes:
        x, y = (pokes[a] | pokes[a + 1] << 8 for a in (0xD511, 0xD514))
        return "%04X %04X" % (x, y), (1, 4), lambda ram: abs((ram[0x1511] | ram[0x1512] << 8) - x) < 80 and abs((ram[0x1514] | ram[0x1515] << 8) - y) < 80
    level = next((a for a in (0xD295, 0xD297) if a in pokes and a + 1 in pokes), None)
    if level is None or pokes.get(0xD293) not in (0x42, 0x44):
        return None
    return "zone %d act %d" % (pokes[level], pokes[level + 1]), (370, 430, 690), \
        lambda ram: ram[0x1293] & 0xC6 == 0x40 and (ram[level - 0xC000], ram[level - 0xBFFF]) == (pokes[level], pokes[level + 1])


GAMES = {"wb3": wb3, "ys": ys, "ml": ml, "mw5": mw5, "u4": u4, "sonic2": sonic, "sonic2-rev1": sonic, "sonicchaos": sonic}


def main():
    if len(sys.argv) < 5 or sys.argv[1] not in GAMES:
        sys.exit(__doc__)
    game, exe, rom, out = sys.argv[1:5]
    data, scen = open(rom, "rb").read(), os.path.join(os.path.dirname(os.path.abspath(__file__)), ("sonic" if game.startswith("sonic") else game) + "_scenario.py")
    env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="0")

    def make(*args):
        return subprocess.run([sys.executable, "-I", scen, rom, *args], capture_output=True, text=True, check=True).stdout.split()

    def jumps(name):
        """[(scenario, picture, where, when to look, test)]"""
        make(name, os.path.join(out, name))
        at = collections.defaultdict(dict)
        for line in open(os.path.join(out, name + ".poke.txt")):
            m = re.match(r"(\d+):(\w{4})=(\w\w)", line)
            at[int(m[1])].setdefault(int(m[2], 16), int(m[3], 16))
        found = [(name, f, GAMES[game](p, data)) for f, p in sorted(at.items())]
        found = [(s, f, *j) for s, f, j in found if j]
        return [j for j, k in zip(found, found[1:] + [None]) if not (k and k[2] == j[2] and k[1] - j[1] <= 120)]       # (sent twice: the last one counts)

    def look(job):
        name, frame, _, when, arrived = job
        p = os.path.join(out, name)
        for t in when:
            png = "%s_%d.png" % (p, frame + t)
            subprocess.run([exe, rom, "--frames", str(frame + t + 1), "--dump-frame", str(frame + t), "--dump-out", png,
                            "--press-file", p + ".press.txt", "--poke-file", p + ".poke.txt"], cwd=out, env=env, capture_output=True)
            try:
                ram = open(png + ".ram", "rb").read()
            except OSError:
                return False
            for ext in ("", ".ram", ".vram", ".cram", ".regs", ".cpu", ".psg"):
                if os.path.exists(png + ext):
                    os.remove(png + ext)
            if arrived(ram):
                return True
        return False

    with concurrent.futures.ThreadPoolExecutor(max(2, (os.cpu_count() or 4) * 3 // 4)) as pool:
        jobs = [j for js in pool.map(jumps, sys.argv[5:] or make("list")) for j in js]
        lost = [j for j, ok in zip(jobs, pool.map(look, jobs)) if not ok]
    for name, frame, where, *_ in lost:
        print("%s: the jump to %s at picture %d did not arrive" % (name, where, frame))
    print("== %s: %d jumps, %d did not arrive" % (game, len(jobs), len(lost)))


if __name__ == "__main__":
    main()
