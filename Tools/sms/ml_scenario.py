#!/usr/bin/env python3
"""Wonder Boy in Monster Land test scenarios: press + poke files that take the hero through every area, door and boss fight.

  python -I Tools/sms/ml_scenario.py "<ROM>" list                    the scenario names
  python -I Tools/sms/ml_scenario.py "<ROM>" <name> <out-prefix>     writes <out-prefix>.press.txt / .poke.txt, prints the frames

Used by Tools/sms/ml_suite.sh (lockstep, compare). A scenario starts a new game, writes the state a player would have later (equipment,
magic, hearts, gold) and sends the hero to an area: round $C094 and area $C095 are written and the game's step $C091 is set to 5 ("load the
area"), so the game itself does it. Inside an area he is moved by the end of the equipment screen (step 8), which draws the area again at the
camera's place. Areas, doors and bosses are read from the ROM (Docs/notes/monster-land.md "Areas").
The point is code coverage with the same input for two builds, not a sensible game: odd states are fine.

Scenarios: areas_<0-11> (all 67 areas, at the start, in the middle and at the end), exits_<0-6> (out of each on all sides, ladders), lifts,
doors_<0-5> (every shop, tavern, hospital and person, rich and poor), shops_<0-4> (everything bought), hospital, people (with every special thing), ocarina,
bosses_<0-5> (every boss door, the fight won), lost (a boss fight lost), kills_<0-1> (every enemy), ends (every round's locked door with the key),
items (everything that can be picked up), charm (it shows the way in the castle), magic (all four kinds, in the open and against a boss), status
(the equipment screen, every thing owned; its present after 37 looks), over (death with medicine, by the hourglass, Game Over), title (nobody
plays: the demo; Reset), ending_<0-1> (the last boss, both forms, and what comes after him), sounds (every song and effect)."""
import random
import sys

START, PLAY = 200, 330                                          # button at the title, the new game runs
LOAD = 90                                                       # frames an area gets to load


def bank(area):
    return 11 if area < 0x14 else 12 if area < 0x27 else 9


def round_of(area):
    """areas $0A, $0B / $17, $18 / $1B = other ways through a round; $0E-$10: the pyramid's key lies in $0F, under the sand"""
    return 1 + sum(area >= first for first in (0x02, 0x05, 0x08, 0x0C, 0x11, 0x14, 0x19, 0x1D, 0x20, 0x22, 0x27))


AREAS = list(range(0x01, 0x44))


class Area:
    """an area's record ($41A2: addresses by area; $3FFA reads it)"""

    def __init__(self, d, n):
        base = bank(n) * 0x4000
        p = base + ((d[0x41A2 + 2 * n] | d[0x41A3 + 2 * n] << 8) & 0x3FFF)
        self.n, self.y, self.x = n, d[p], d[p + 1]
        self.cam, self.left, self.right, self.goal, self.exit = d[p + 4:p + 9]
        p += 10
        self.doors = []                                         # (type, number, column, how often, row)
        blocks = base + ((d[p - 8] | d[p - 7] << 8) & 0x3FFF)
        for _ in range(2):
            self.doors += [tuple(d[p + 1 + 5 * i:p + 6 + 5 * i]) for i in range(d[p]) if d[p + 1 + 5 * i]]
            p += 1 + 5 * d[p]
        for size in (4, 4, 3, 7):                               # things, platforms, hidden things, graphics
            p += 1 + size * d[p]
        own = 13 * 0x4000 + ((d[0x416A + 4 * d[p]] | d[0x416B + 4 * d[p]] << 8) & 0x3FFF) - 0xA0          # its blocks from $14 on
        lv, q = [], blocks                                      # columns of 11 blocks, packed ($06F3)
        while d[q]:
            c = d[q]
            lv += d[q + 1:q + 1 + (c & 0x7F)] if c & 0x80 else [d[q + 1]] * c
            q += 1 + (c & 0x7F if c & 0x80 else 1)
        self.tall = self.exit == 9                              # an area that scrolls up and down: rows of 16 blocks
        n = 16 if self.tall else 11
        self.is_door, self.is_ladder = [], []                   # (column, row) of the blocks with door / ladder tiles
        for i, b in enumerate(lv):
            t = (13 * 0x4000 + 0x08A3 if b < 0x14 else own) + 8 * b
            at = (i % n, i // n) if self.tall else (i // n, i % n)
            if d[t + 1] & 0xE0 == 0x40:
                self.is_door.append(at)
            if d[t + 1] & 0xC0 == 0x80:
                self.is_ladder.append(at)

    def spot(self, d):
        """(camera, y, x) of the hero in front of door d. Its column is that of the screen's middle; at the area's ends the camera
        stands still and he is somewhere else on the screen."""
        floors = {0x04: ((0, 0x40), (0x60, 0xA0)), 0x06: ((0, 0x20), (0x40, 0x60), (0x80, 0xA0))}.get(self.n, ((self.left, self.right),))
        left, right = [f for f in floors if d[2] - 16 >= f[0]][-1] if len(floors) > 1 else floors[0]              # (floors stand side by side)
        cam = min(max(d[2] - 14, left), right)
        on = lambda c, r: 0 <= (r - cam if self.tall else 2 * c - cam) < (10 if self.tall else 30)
        others = [e[2] for e in self.doors if e[0] != 0xFF] if d[0] == 0xFF else []                       # the round's gate: not one of these
        at = [(c, r) for c, r in self.is_door if on(c, r) and not any(abs(2 * c - o) < 5 for o in others)]
        if not at:
            sys.exit("area %02X: no door blocks near %02X" % (self.n, d[2]))
        if self.tall:
            r = max(r for c, r in at)
            c = min(c for c, k in at if k == r)
            return cam, 16 + 16 * (r - cam + 1), 16 * c + 16
        low = d[4] // 2 + 1                                     # its lower row: two doors can stand one above the other
        at = [e for e in at if d[4] and e[1] == low] or at
        c = min((c for c, r in at), key=lambda c: (abs(2 * c - d[2]), c))
        if any(k == c - 1 for k, r in at):                      # (its left half; until 2026-12-29 he stood beside the gates of the areas 9 and $B)
            c -= 1
        return cam, 16 + 16 * (max(r for k, r in at if k == c) + 1), (2 * c - cam) * 8 + 16


class Rom:
    def __init__(self, path):
        self.d = open(path, "rb").read()
        self.areas = {n: Area(self.d, n) for n in AREAS}

    def doors(self, kinds):
        """[(area, door)] of the doors whose type (low 4 bits; $FF = the round's end) is one of kinds"""
        return [(a, t) for a in AREAS for t in self.areas[a].doors if (0xFF if t[0] == 0xFF else t[0] & 15) in kinds]


class Run:
    def __init__(self, seed, rom):
        self.press, self.poke, self.f, self.rom = [], [], 0, rom
        self.r = random.Random(seed)

    def key(self, k, hold=5, gap=24):
        self.press += [(self.f, k), (self.f + hold, "")]
        self.f += gap

    def put(self, a, *vals):
        self.poke += [(self.f, a + i, v & 255) for i, v in enumerate(vals)]

    def new_game(self):
        self.f = START
        self.key("A")
        self.f = PLAY

    def hero(self, gear=0, magic=9):
        """a player on the way: boots, armor, shield, sword 0-4, ten hearts, all things, magic, 5000 gold"""
        self.put(0xC19F, gear % 5, (gear + 1) % 6, (gear + 2) % 5, (gear + 3) % 5)
        self.put(0xC1A3, 1, 10, 1, 5, 1, 15)                    # gauntlet, helmet, wing boots
        self.put(0xC1AB, 1)                                     # medicine
        self.put(0xC254, 0)                                     # (he has his sword)
        self.life()
        self.put(0xC0B9, 0x00, 0x50)
        if magic:
            for k in range(4):
                self.put(0xCF76 + 2 * k, (gear + k) % 4 + 1, magic)

    def life(self):
        self.put(0xC0BC, 40, 10)

    def area(self, n, times=1):
        """load area n. While a tall picture scrolls (90 pictures) the game does not see it and writes $C091 at the end: then twice"""
        for k in range(times):
            self.put(0xC094, round_of(n), n)
            self.put(0xC0A0, 0)
            self.put(0xC1F5, 0)
            self.put(0xC1B4, 0)
            self.put(0xC091, 5)
            self.f += LOAD if k == times - 1 else 100
        self.put(0xC091, 0)                                     # (a text at the area's start is skipped)
        self.put(0xC20B, 0)
        self.f += 4

    def at(self, cam, y, x=128):
        """camera column cam, the hero at x, y: the end of the equipment screen draws everything again"""
        self.put(0xC106, cam & 255)
        self.put(0xC189, 1, 1)
        self.put(0xC091, 8)
        self.f += 28
        self.put(0xC407, y)
        self.put(0xC40A, x)
        self.put(0xC401, 1, 0)                                  # standing
        self.f += 6

    def door(self, n, d, life=40):
        """in front of door d of area n, UP; the door as it is on the first visit"""
        self.area(n)
        cam, y, x = self.rom.areas[n].spot(d)
        self.put(0xC10F, cam, cam)                              # (the limits of the floor he is on)
        self.at(cam, y, x)
        self.f += 14
        self.put(0xC0BC, life, 10)
        for k in range(2):                                      # (some doors hang in the air: one comes there on a lift)
            self.poke += [(self.f + k, a, v) for a, v in ((0xC407, y), (0xC40A, x), (0xC401, 1), (0xC402, 1))]
        self.key("U", 6, 40)

    def leave(self):
        """out of a shop or a boss' room, whatever happens there: what the end of the equipment screen does"""
        self.put(0xC189, 1, 1)
        self.put(0xC091, 8)
        self.f += 60                                            # (it writes $C091 itself at the end: a jump before that is lost)

    def play(self, frames, keys=("R", "R", "RA", "RB", "L", "LA", "A", "B", "D", "U", "RB", "DR", "AB")):
        end = self.f + frames
        while self.f < end:
            self.key(self.r.choice(keys), self.r.randint(4, 30), self.r.randint(12, 34))

    def write(self, prefix):
        self.press.sort(key=lambda e: e[0])
        with open(prefix + ".press.txt", "w", newline="\n") as f:
            f.write("0:\n" + "".join("%d:%s\n" % e for e in self.press))
        with open(prefix + ".poke.txt", "w", newline="\n") as f:
            f.write("".join("%d:%04X=%02X\n" % e for e in sorted(self.poke, key=lambda e: e[0])))
        return self.f + 60


def areas(rom, n):
    s = Run(100 + n, rom)
    s.new_game()
    for i, a in enumerate(AREAS[6 * n:6 * n + 6]):
        r = rom.areas[a]
        s.hero(n + i)
        s.area(a)
        s.play(260)
        for cam in (r.left + (r.right - r.left) // 2, r.right):
            s.life()
            s.at(cam, r.y, 128)
            s.play(200)
    return s


def exits(rom, n):
    """out of every area on all four sides, up and down its ladder"""
    s = Run(200 + n, rom)
    s.new_game()
    for i, a in enumerate(AREAS[10 * n:10 * n + 10]):
        r = rom.areas[a]
        for y, x in ((r.y, 0xE6), (0x0C, 0x80), (0xC4, 0x80), (r.y, 0x18), (0xBB, 0x60)):
            s.hero(i, 0)
            s.area(a, 2)
            s.at(r.goal if x != 0x18 else r.left, 0x60)
            s.put(0xC407, y)
            s.put(0xC40A, x)
            s.f += 90                                           # (the next area must be there before the next jump)
        if r.is_ladder:
            c, k = r.is_ladder[len(r.is_ladder) // 2]
            cam = min(max(k - 5 if r.tall else 2 * c - 14, r.left), r.right)
            s.area(a, 2)
            s.at(cam, (k - cam if r.tall else k) * 16 + 24, 16 * c + 8 if r.tall else (2 * c - cam) * 8 + 8)
            s.key("U", 130, 140)
            s.key("D", 50, 60)
            s.key("U", 200, 300)
    return s


def lifts(rom, n):
    """the platforms: all four kinds, narrow and wide, he stands on them"""
    s = Run(250, rom)
    s.new_game()
    for a in (0x05, 0x1E):
        for kind in (0x08, 0x48, 0x88, 0xC8, 0x28, 0x68, 0xA8, 0xE8):
            s.hero(1, 0)
            s.area(a)
            s.at(rom.areas[a].left + 0x10, 0x60)
            s.put(0xC4C0, 6, 0, 0, 0)
            s.put(0xC4F9, 0x80, 0x80, 0, kind)
            s.f += 4
            s.put(0xC407, 0x70)
            s.put(0xC40A, 0x84)
            s.put(0xC401, 1, 0)
            s.f += 90
            s.play(130, ("L", "R", "", "", "B"))
    return s


def kills(rom, n):
    """every kind of enemy, hit twice, then beaten: what they leave behind"""
    s = Run(350 + n, rom)
    s.new_game()
    s.hero(3, 0)
    s.area(0x02)
    for kind in range(0x10, 0x2B):
        s.life()
        s.at(0x18, 0x90)
        for k in range(3):
            o = 0xC680 + 64 * k
            s.put(o, kind, 0, 0, 0)
            s.put(o + 0x38, kind, 0x90, 0xA0 + 24 * k, 0, 1 if n == 1 else 0)
        s.f += 30
        s.play(60, ("RA", "A"))
        for k in range(3):
            s.put(0xC681 + 64 * k, 1)
        s.f += 60
        s.play(60, ("R", "R", "L"))
    return s


def shops(rom, n):
    """everything is bought: left, right, twice"""
    s = Run(380 + n, rom)
    s.new_game()
    every = [e for e in rom.doors((1, 6, 7, 8, 9))]
    for i, (a, d) in enumerate(every[9 * n:9 * n + 9]):
        for visit, side in enumerate("LR"):
            s.hero(n + i + visit, 0)
            s.put(0xC1A3, 0, 0, 0, 0, 0, 0)
            s.put(0xC1AB, 0)
            s.door(a, d)
            s.f += 130
            s.key("A", 5, 50)
            s.key(side, 5, 40)
            for _ in range(6):
                s.key("A", 5, 50)
            s.leave()
    return s


def hospital(rom, n):
    """hurt and rich (three times: the price rises), hurt and poor, healthy; yes and no"""
    s = Run(385, rom)
    s.new_game()
    for a, d in rom.doors((3,)):
        for life, gold, side in ((9, 0x50, "L"), (9, 0x50, "L"), (9, 0x50, "R"), (9, 0, "L"), (40, 0x50, "L")):
            s.hero(1, 0)
            s.put(0xC0BA, gold)
            s.door(a, d, life)
            s.f += 200                                          # (the greeting ends by itself)
            s.key(side, 5, 40)
            s.key("A", 5, 260)
            s.key("A", 5, 80)
            s.key("A", 5, 60)
            s.leave()
    return s


def people(rom, n):
    """the five people one can talk to, with every thing they may ask for"""
    s = Run(390, rom)
    s.new_game()
    for a, d in rom.doors((4,)):
        for thing in range(6):
            s.hero(2, 0)
            s.put(0xC1EC, thing)
            s.put(0xC1BE, thing % 3)
            s.door(a, d)
            for _ in range(6):
                s.f += 40
                s.key(s.r.choice("AABLR"), 5, 20)
            s.leave()
    s.area(0x03)                                                # a text that comes when he walks by
    s.at(0x44, 0x60, 0x90)
    s.key("R", 120, 400)
    s.key("A", 5, 60)
    return s


def ocarina(rom, n):
    """area 16: it opens the way to a hidden door"""
    s = Run(395, rom)
    s.new_game()
    s.hero(2, 0)
    s.put(0xC1BE, 1)
    s.area(0x16)
    s.at(0x40, 0x40)
    for _ in range(4):                                          # (it only works at this height, standing)
        s.put(0xC407, 0x40)
        s.put(0xC401, 1, 0)
        s.f += 1
    s.f += 400
    s.at(0x70, 0x60, 0x80)
    s.play(600, ("R", "R", "U", "RB"))
    return s


def doors(rom, n):
    s = Run(300 + n, rom)
    s.new_game()
    every = [e for e in rom.doors((1, 3, 4, 5, 6, 7, 8, 9)) if e[0] != 0x16]               # ($16: ocarina)
    for i, (a, d) in enumerate(every[9 * n:9 * n + 9]):
        for visit in range(2):
            s.hero(n + i, 0)
            if visit:
                s.put(0xC0B9, 0x04, 0x00)                       # hardly any gold
                s.put(0xC19F, 0, 0, 0, 1)
            s.door(a, d)
            s.play(420 if visit == 0 else 260, ("A", "A", "B", "L", "R", "L", "A"))
            s.leave()
    return s


def bosses(rom, n):
    s = Run(400 + n, rom)
    s.new_game()
    every = rom.doors((2,))
    for i, (a, d) in enumerate(every[3 * n:3 * n + 3]):
        s.hero(n + i)
        s.door(a, d)
        s.f += 60
        for k in range(4):
            s.life()
            s.play(220, ("L", "R", "LA", "RA", "A", "B", "RB", "LB", "D", "AB"))
        for k in range(4):                                      # (his last hit point)
            s.life()
            s.put(0xCA77, 1)
            s.play(70, ("RA", "LA", "A", "AB", "R", "L", "D"))
        s.put(0xCA41, 1)                                        # he is beaten
        s.play(500, ("R", "L", "RB", "LB", "A"))                # what he leaves behind
    return s


def lost(rom, n):
    s = Run(450, rom)
    s.new_game()
    for a, d in rom.doors((2,))[:3]:
        s.hero(1)
        s.put(0xC1AB, 0)
        s.door(a, d)
        s.put(0xC0BC, 1)
        s.play(700, ("L", "R", "A"))
        s.put(0xC0BC, 1)
        s.play(900, ("L", "R"))
        s.put(0xC090, 1)
    return s


def ends(rom, n):
    s = Run(500, rom)
    s.new_game()
    for i, (a, d) in enumerate(rom.doors((0xFF,))):
        s.hero(i)
        s.put(0xC0BC, 40 if i % 2 else 13)                      # with all hearts the round's end gives a bonus
        s.put(0xC1BF, i > 0)                                    # the first time without the key
        s.area(a)
        cam, y, x = rom.areas[a].spot(d)
        s.put(0xC10F, cam, cam)
        s.at(cam, y, x)
        s.put(0xC1BF, i > 0)
        s.f += 20
        s.key("U", 6, 40)
        s.play(620, ("A", "B", "R"))
    return s


def items(rom, n):
    s = Run(550, rom)
    s.new_game()
    s.area(0x02)
    for gear in (0, 3):
        for kind in range(1, 0x17):
            s.hero(gear, 0)
            s.put(0xC0BC, 9)
            s.at(0x20, 0x90)
            s.put(0xC4C0, 7, kind, 0, 0)                        # the thing jumps up where he stands, he waits for it
            s.put(0xC4C7, 0x90, 0, 0, 0x80, 0)
            s.put(0xC4F8, 0)
            s.f += 90
            s.play(40, ("L", "R", "B"))
        for kind in range(5):                                   # coins, bags
            s.put(0xC500, 2 + kind % 2, 1 + kind // 2, 0, 0)    # (how much it is worth: 1 and more; 0 reads in front of the table)
            s.put(0xC507, 0x90, 0, 0, 0x80, 0)
            s.play(90, ("L", "R", "B"))
    return s


def charm(rom, n):
    """the castle with the thing that shows the way"""
    s = Run(580, rom)
    s.new_game()
    for a in (0x27, 0x29, 0x2C, 0x30, 0x36, 0x3B, 0x43):
        s.hero(3, 0)
        s.put(0xC1EC, 5)
        s.area(a)
        s.play(300)
        s.put(0xC907, 0x80, 0, 0, 0x80, 0)                      # it is where he is
        s.put(0xC93B, 0)
        s.put(0xC407, 0x80)
        s.put(0xC40A, 0x80)
        s.f += 60
    return s


def magic(rom, n):
    s = Run(600, rom)
    s.new_game()
    for a in (0x02, 0x0D, 0x14, 0x28):
        for kind in range(1, 5):
            s.hero(kind, 0)
            s.area(a)
            for k in range(4):
                s.put(0xCF76 + 2 * k, kind, 2)
            s.play(120)
            for _ in range(8):
                s.key("D", 5, 30)
                s.life()
            s.play(60)
    a, d = rom.doors((2,))[1]
    for kind in range(1, 5):
        s.hero(kind, 0)
        s.door(a, d)
        for k in range(4):
            s.put(0xCF76 + 2 * k, kind, 3)
        s.f += 60
        for _ in range(6):
            s.key("D", 5, 40)
            s.life()
    return s


def status(rom, n):
    s = Run(650, rom)
    s.new_game()
    s.area(0x02)
    for i in range(12):
        s.hero(i)
        s.put(0xC1EC, i % 6)
        s.put(0xC1BE, i % 3)
        s.put(0xC1BF, i & 1)
        s.put(0xC201, i % 3)
        s.f += 10
        s.key("P", 5, 60)
        s.key("P", 5, 50)
        s.play(50)
    s.put(0xC21B, 0x23)                                         # the 37th look gives gold
    for _ in range(3):
        s.key("P", 5, 50)
        s.key("P", 5, 40)
    s.put(0xC0A0, 0)
    return s


def over(rom, n):
    s = Run(700, rom)
    s.new_game()
    for medicine in (1, 0):
        s.hero(2, 0)
        s.area(0x04)
        s.put(0xC1AB, medicine)
        s.put(0xC0BC, 4)
        s.put(0xC199, 3)                                        # the hourglass runs out
        s.put(0xC19B, 0x20, 0)
        s.f += 60
        if medicine:
            s.key("B", 5, 200)                                  # (he comes back when he jumps)
            s.play(300)
    s.f += 700
    for _ in range(6):
        s.key("A", 5, 120)
    s.play(400)
    return s


def title(rom, n):
    s = Run(750, rom)
    s.f = 3200                                                  # nobody touches anything: the demo, the title again
    s.key("A", 5, 400)
    s.play(400)
    s.put(0xC090, 0)                                            # (what the Reset button does)
    s.f += 300
    s.key("B", 5, 300)
    s.play(300)
    return s


def ending(rom, n):
    s = Run(800, rom)
    s.new_game()
    a, d = [e for e in rom.doors((2,)) if e[0] == 0x43][0]
    s.hero(4)
    s.put(0xC1EC, 4 - n)                                        # with thing 4 his second form is weaker after a hit
    s.door(a, d)
    s.f += 60
    for form in range(2):                                       # the dragon, then what is in him
        for k in range(6):
            s.life()
            s.play(120, ("RA", "LA", "A", "AB", "R", "L"))
        s.life()
        s.put(0xCA61, 1, 2)                                     # a hit
        s.f += 260
        s.put(0xC0B9, 0x18, 0)                                  # (the gold is counted down at the end)
        s.put(0xC1C0, n, 0, 8 * n)                              # (the mantle)
        s.put(0xCA41, 1)
        if form == 0 or n:
            s.play(700, ("RA", "LA", "A", "AB", "R", "L"))
    s.f += 700
    if n:
        s.key("A", 5, 300)                                      # (a button ends it)
    else:
        s.f += 6500
    return s


def sounds(rom, n):
    s = Run(850, rom)
    s.new_game()
    for snd in range(0x81, 0x91):
        s.put(0xDE04, snd)
        s.f += 200
        s.put(0xDE05, 0x91 + (snd * 5) % 0x27)
        s.f += 60
    for snd in range(0x91, 0xB9):                               # ($B9 "stop the effect" and $BA "fade out" are never sent by the game)
        s.put(0xDE04, snd)
        s.f += 50
    return s


SCEN = {}
for i in range(12):
    SCEN["areas_%d" % i] = (areas, i)
for i in range(7):
    SCEN["exits_%d" % i] = (exits, i)
for i in range(6):
    SCEN["doors_%d" % i] = (doors, i)
for i in range(5):
    SCEN["shops_%d" % i] = (shops, i)
for i in range(2):
    SCEN["kills_%d" % i] = (kills, i)
    SCEN["ending_%d" % i] = (ending, i)
for i in range(6):
    SCEN["bosses_%d" % i] = (bosses, i)
for name, fn in (("lifts", lifts), ("hospital", hospital), ("people", people), ("ocarina", ocarina), ("lost", lost), ("ends", ends), ("items", items), ("charm", charm),
                 ("magic", magic), ("status", status), ("over", over), ("title", title), ("sounds", sounds)):
    SCEN[name] = (fn, 0)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    if sys.argv[2] == "list":
        print("\n".join(SCEN))
        return
    fn, n = SCEN[sys.argv[2]]
    print(fn(Rom(sys.argv[1]), n).write(sys.argv[3]))


if __name__ == "__main__":
    main()
