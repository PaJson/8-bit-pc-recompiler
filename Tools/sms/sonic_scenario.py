#!/usr/bin/env python3
"""Sonic 2 / Sonic Chaos test scenarios: press + poke files that take Sonic to every object of every level.

  python -I Tools/sms/sonic_scenario.py "<ROM>" list                    the scenario names
  python -I Tools/sms/sonic_scenario.py "<ROM>" <name> <out-prefix>     writes <out-prefix>.press.txt / .poke.txt, prints the frames

Used by Tools/sms/scen_suite.sh (sonic2, sonic2-rev1, sonicchaos): random input alone never leaves the first level. A scenario starts a
game, writes zone and act and sets the byte $D293 to "load the level" (the main loop looks at its bits: Sonic 2 $0690, Sonic Chaos
$1333). Then Sonic is put beside one object of the level after the other (the lists that place them: Sonic 2 30:$8135, Sonic Chaos
28:$8546: zone -> act -> records of 9 bytes: type, x, y, flags, parameter, ...) and plays on by chance until the next one.
The point is code coverage with the same input for two builds, not a sensible game: odd states are fine.

Scenarios: level_<zone>_<act> (every object once, the end of the act; Sonic Chaos: zones 8-12 are the special stages), tails_<zone> (Sonic Chaos, as Tails),
walk_<zone> (a longer random walk from the start of each act), states_<0-11> (every type of object in each of its states beside Sonic: bosses,
what appears only late), moves_<0-1> (Sonic, Tails in each state), sounds (every song, effect and command of the sound driver), over (Game
Over, a new game), title (all demos), ending."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import object_scripts                                           # noqa: E402  (which types and states there are)

GAMES = {   # by the instruction that loads the table of lists: (offset, bytes)
    (30 * 0x4000 + 0x0A, b"\x21\x35\x81"): dict(level=0xD295, load=0x44, lives=0xD298, bank=30, lists=0x8135, high=0, zones=range(7), play=1100, wait=380, keys=[],
                                                sound=0xDD03, sounds=range(0x81, 0xC3)),
    (28 * 0x4000 + 0x07, b"\x21\x46\x85"): dict(level=0xD297, load=0x42, lives=0xD299, bank=28, lists=0x8546, high=0x100, zones=[0, 1, 2, 3, 4, 5, 8, 9, 10, 11, 12],
                                                play=1460, wait=440, keys=[(900, "B")], sound=0xDE03, sounds=[*range(0x81, 0xC5), 0xD0, 0xD1, 0xD2]),
}
MODE, SONIC = 0xD293, 0xD500                                    # what the main loop does; Sonic's object (+$11 x, +$14 y)
STEP = 110                                                      # frames per object


class Rom:
    def __init__(self, path):
        self.path, self.d = path, open(path, "rb").read()
        self.g = next((g for (o, b), g in GAMES.items() if self.d[o:o + 3] == b), None)
        if not self.g:
            sys.exit("neither Sonic 2 nor Sonic Chaos")

    def b(self, a):
        return self.d[self.g["bank"] * 0x4000 + (a & 0x3FFF)]

    def w(self, a):
        return self.b(a) | self.b(a + 1) << 8

    def objects(self, zone, act):
        """[(type, x, y, flags, parameter, +8, +9)] of a level, from left to right"""
        a, out = self.w(self.w(self.g["lists"] + 2 * zone) + 2 * act), []
        while self.b(a) != 0xFF:
            out.append((self.b(a), max(0, self.w(a + 1) - self.g["high"]), max(0, self.w(a + 3) - self.g["high"]), *[self.b(a + i) for i in (5, 6, 7, 8)]))
            a += 9
        return sorted(out, key=lambda o: o[1:3])


class Run:
    def __init__(self, rom, seed, tails=False):
        self.rom, self.g, self.r, self.who, self.loads = rom, rom.g, random.Random(seed), 2 if tails else 1, 0
        self.press, self.poke = [], []
        for f, k in [(400, "A"), (620, "A")] + ([(800, "R")] if tails else []) + self.g["keys"]:
            self.press += [(f, k), (f + 6, "")]
        self.f = self.g["play"]

    def put(self, a, *vals):
        """twice: in a busy scene the game still works on its last frame at this moment and writes over a part of it"""
        self.poke += [(self.f + again, a + i, v & 255) for again in (0, 2) for i, v in enumerate(vals)]

    def load(self, zone, act):
        self.put(self.g["level"], zone, act)
        self.put(self.g["lives"], 9)
        self.put(SONIC + 0x1D, 2)                               # (if he is dying: the fall is over, the game goes on)
        self.put(MODE, self.g["load"])
        self.loads += 1
        self.f += self.g["wait"] if self.loads == 1 else 700    # (when he has just died the game first ends that)

    def play(self, frames, hold=False):
        """random input: mostly running, with jumps. hold: whatever happens to him, the main loop goes on playing (it looks at MODE once a
        frame): a death would load the level again, and the next jumps would be lost"""
        end = self.f + frames
        if hold:
            self.poke += [(f, MODE, 0x40) for f in range(self.f, end)]
        while self.f < end:
            k = self.r.choice(["R", "R", "RA", "RB", "A", "L", "LA", "D", "DA", "UA", "U", ""])
            n = min(self.r.choice([4, 9, 16, 30]), end - self.f)
            self.press += [(self.f, k)]
            self.f += n
        self.press += [(self.f, "")]

    def buttons(self, frames):
        """nothing but a button now and then: screens that wait for one"""
        for f in range(self.f, self.f + frames - 60, 90):
            self.press += [(f, "B" if f // 90 % 3 == 0 else "A"), (f + 6, "")]
        self.f += frames

    def at(self, x, y):
        """Sonic to a place (standing, not dying), the camera with him. The objects of the place before go (a glider would carry him on):
        type $FF = the game's own way to remove one (just writing 0 leaves the rest of the 64 bytes to the next object: it crashes)"""
        for i in range(19):
            self.put(0xD540 + 64 * i, 0xFF)
        self.put(MODE, 0x40)
        self.put(SONIC, self.who, 1, 1)
        self.put(SONIC + 0x10, 0, x, x >> 8, 0, y, y >> 8)
        cx, cy = max(0, x - 128), max(0, y - 96)
        self.put(0xD174, cx, cx >> 8, cy, cy >> 8)
        self.put(self.g["lives"], 9)

    def write(self, prefix):
        with open(prefix + ".press.txt", "w", newline="\n") as f:
            f.writelines("%d:%s\n" % p for p in sorted(self.press, key=lambda p: p[0]))
        with open(prefix + ".poke.txt", "w", newline="\n") as f:
            f.writelines("%d:%04X=%02X\n" % p for p in sorted(self.poke, key=lambda p: p[0]))
        return self.f


def level(rom, zone, act, tails=False):
    r = Run(rom, 100 * zone + act, tails)
    r.load(zone, act)
    r.play(200)
    for _, x, y, *_ in rom.objects(zone, act):
        r.at(max(16, x - r.r.choice([40, 24, 8, 0])), max(16, y - r.r.choice([0, 8, 24])))
        r.play(STEP, True)
    r.play(300)                                                 # (the last object is the sign at the end, or the boss)
    r.buttons(2200)                                             # the points are counted, the next act loads
    r.play(200)
    return r


def tails(rom, zone):
    r = level(rom, zone, 1, True)
    return r


def states(rom, k):
    """each type of object in every state, in the third place for objects of a level ($D780): with the values the levels or the scripts
    that make it give it (others ask for states it does not have), in a level that has it"""
    s = object_scripts.Rom(rom.path)
    home, kinds = {}, {}
    for zone in rom.g["zones"]:
        for act in range(3):
            for t, x, y, *kind in rom.objects(zone, act):
                home.setdefault(t, (zone, act, x, y))
                if kind not in kinds.setdefault(t, []):
                    kinds[t].append(kind)
    r = Run(rom, 920 + k)
    for t, n in [i for i in sorted(s.type_states().items()) if i[0] > 2][k::12]:
        zone, act, x, y = home.get(t, (0, 0, 0x180, 0xA0))
        r.load(zone, act)
        for kind in (kinds.get(t) or [[0, p, 0, 0] for p in sorted(s.made.get(t, [0]))])[:4]:
            for state in n:
                r.at(max(16, x - 32), max(16, y - 8))
                r.put(0xD780, t, state, state, 0, kind[0] | 0x40, 0, 0, 0, kind[2], kind[3], *[0] * 6)
                r.put(0xD790, 0, x, x >> 8, 0, y, y >> 8, *[0] * 42)
                r.put(0xD7BA, x, x >> 8, y, y >> 8, 0, kind[1])
                r.play(60, True)
    return r


def moves(rom, k):
    """Sonic (Sonic Chaos: Tails, too) in every state"""
    s = object_scripts.Rom(rom.path)
    r = Run(rom, 940 + k, k == 1)
    for zone in (0, 1):
        r.load(zone, 0)
        x, y = rom.objects(zone, 0)[3][1:3]
        for state in s.type_states()[k + 1]:
            r.at(x, max(16, y - 40))
            r.put(SONIC + 1, state, state)
            r.play(70, True)
    return r


def sounds(rom):
    r = Run(rom, 945)
    r.load(0, 0)
    for n in rom.g["sounds"]:
        r.put(rom.g["sound"], n)
        r.play(240 if n < 0x9A else 70)
    return r


def walk(rom, zone):
    r = Run(rom, 900 + zone)
    for act in range(3):
        r.load(zone, act)
        r.play(1500)
    return r


def over(rom):
    r = Run(rom, 960)
    for again in (0, 1):
        r.load(0, 0)
        r.play(200)
        r.put(rom.g["lives"], 0)
        r.put(MODE, 0x00)                                       # bit 6 off: the game is over
        r.buttons(3000)                                         # title screen, a new game (twice: with other timing)
        r.play(400 + 37 * again)
    return r


def title(rom):
    r = Run(rom, 970)
    r.press, r.f = [], 16000
    return r


def ending(rom):
    r = Run(rom, 980)
    r.load(5, 2)
    r.play(100)
    r.put(rom.g["level"], 7 if rom.g["high"] == 0 else 6, 0)
    r.put(MODE, 0xC0)
    r.f += 9000
    return r


def names(rom):
    n = {"level_%d_%d" % (z, a): (level, z, a) for z in rom.g["zones"] for a in range(3 if z < 8 else 1)}
    if rom.g["keys"]:
        n.update({"tails_%d" % z: (tails, z) for z in rom.g["zones"] if z < 8})
    n.update({"walk_%d" % z: (walk, z) for z in rom.g["zones"]})
    n.update({"states_%d" % k: (states, k) for k in range(12)})
    n.update({"moves_%d" % k: (moves, k) for k in range(2 if rom.g["keys"] else 1)})
    n.update(sounds=(sounds,), over=(over,), title=(title,), ending=(ending,))
    return n


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    rom = Rom(sys.argv[1])
    all_names = names(rom)
    if sys.argv[2] == "list":
        print("\n".join(all_names))
        return
    if len(sys.argv) < 4 or sys.argv[2] not in all_names:
        sys.exit(__doc__)
    f, *args = all_names[sys.argv[2]]
    print(f(rom, *args).write(sys.argv[3]))


if __name__ == "__main__":
    main()
