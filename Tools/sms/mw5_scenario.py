#!/usr/bin/env python3
"""Wonder Boy in Monster World test scenarios: press + poke files that take the hero through every room, door, shop and boss fight.

  python -I Tools/sms/mw5_scenario.py "<ROM>" list                    the scenario names
  python -I Tools/sms/mw5_scenario.py "<ROM>" <name> <out-prefix>     writes <out-prefix>.press.txt / .poke.txt, prints the frames

Used by Tools/sms/mw5_suite.sh (lockstep, compare). A scenario starts a new game, writes the state a player would have later (equipment,
magic, hearts, gold) and sends the hero to a room the way the game does it after a night at an inn: $C6F3 = 2 makes the play loop load the
room $C600 again; $C690 = 1 puts him at the place in $C691-$C694. Out of a boss' room only $C6E5 = 1 leads (to the room $C688). Rooms, doors,
enemies and people are read from the ROM (Docs/notes/monster-world.md "Rooms").
The point is code coverage with the same input for two builds, not a sensible game: odd states are fine."""
import random
import sys

START, MENU, PLAY = 300, 380, 500                               # button at the title, NEW GAME, the first room is there
LOAD = 140                                                      # frames a new room needs: fade out (60), load, fade in
BOSS = range(0x2C, 0x32)                                        # the bosses' rooms have a play loop of their own
HOUSE = range(0x14, 0x1A)


class Rom:
    def __init__(self, path):
        self.d = open(path, "rb").read()
        d = self.d
        self.rooms = [Room(self, n) for n in range(0x46)]
        self.doors, p = [], 0x15D6B                             # room, x screen, x column ($80 = any), y screen, flag, new room, side
        while d[p] != 0xFF:
            self.doors.append(tuple(d[p:p + 7]))
            p += 7
        self.people = [tuple(d[p:p + 4]) for p in range(0x5A3BC, 0x5A3BC + 44, 4)]           # way in ($C6E1), text 1, 2, 3
        self.enemies = {}                                       # (kind, picture) -> [(room, entry)]
        for r in self.rooms:
            for e in r.enemies:
                self.enemies.setdefault((e[2], e[3]), []).append((r.n, e))

    def melody(self, door):
        """the keys that open a sealed door ($0E41)"""
        p = 0x0E41 + 8 * door
        return self.d[p:self.d.index(0, p)]

    def b(self, bank, a):
        return self.d[a if a < 0x8000 else bank * 0x4000 + (a & 0x3FFF)]

    def w(self, bank, a):
        return self.b(bank, a) | self.b(bank, a + 1) << 8


class Room:
    """bank 21 $9CDB, 16 bytes each"""

    def __init__(self, rom, n):
        r = 0x9CDB + 16 * n
        self.rom, self.n = rom, n
        self.bank = rom.b(21, r)
        self.attr, self.map = rom.w(21, r + 4), rom.w(21, r + 8)
        self.w, self.h = rom.b(21, r + 10), rom.b(21, r + 11) or 2
        self.places = rom.w(22, 0xA0C4 + 2 * n)
        self.enemies = self.list(0x88D1, 12)
        self.things = [(16 * t[0] + t[2], 16 * t[1] + t[3], t[4]) for t in self.list(0x8A2B, 10)]          # x, y (dots), kind
        self.things += [(16 * t[0] + t[2], 160 * (t[1] >> 4) + 16 * (t[1] & 15) + t[3], t[4]) for t in self.list(0x8D5E, 10)]

    def list(self, table, size):
        p = self.rom.w(22, table + 2 * self.n)
        return [[self.rom.b(22, p + 1 + size * i + j) for j in range(size)] for i in range(self.rom.b(22, p))]

    def place(self, side):
        p = self.places + 4 * side
        return self.rom.w(22, p), self.rom.w(22, p + 2)

    def solid(self, col, row):
        """the block (16 x 16 dots) is a floor or wall"""
        if not (0 <= col < 16 * self.w and 0 <= row < 10 * self.h):
            return False
        return self.attribute(col, row) & 15 in (1, 2, 3, 4, 5, 6)

    def attribute(self, col, row):
        p = self.rom.w(self.bank, self.map + 2 * (row // 10 * self.w + col // 16))
        blk = p & 255 if p < 256 else self.rom.b(self.bank, p + 16 * (row % 10) + col % 16)
        return 0x20 if (self.n, blk) == (0x09, 0x8A) else self.rom.b(self.bank, self.attr + blk)        # (the sea's shrine: $2EAB)

    def blocks(self, kinds):
        """[(column, row)] of the blocks with one of these attributes"""
        return [(c, k) for k in range(10 * self.h) for c in range(16 * self.w) if self.attribute(c, k) in kinds]

    def edge(self, col, screen):
        """the hero's y at the room's left or right end, in a screen: on the lowest floor there"""
        spots = [k for k in range(10 * screen + 1, 10 * screen + 10) if not self.solid(col, k) and not self.solid(col, k - 1) and self.solid(col, k + 1)]
        return 16 * max(spots, default=10 * screen + 5)

    def floor(self, col, row):
        """the first free row above a floor, from row down"""
        for r in range(max(row, 1), 10 * self.h):
            if self.solid(col, r) and not self.solid(col, r - 1):
                return r - 1
        return row


class Run:
    def __init__(self, seed, rom):
        self.press, self.poke, self.f, self.rom = [], [], 0, rom
        self.r = random.Random(seed)

    def key(self, k, hold=5, gap=24):
        self.press += [(self.f, k), (self.f + hold, "")]
        self.f += gap

    def put(self, a, *vals):
        self.poke += [(self.f, a + i, v & 255) for i, v in enumerate(vals)]

    def new_game(self, story=False):
        self.f = START
        self.key("A")
        self.f = MENU
        self.key("B")
        if not story:
            self.put(0xC662, 0)
        self.f = PLAY

    def hero(self, gear=0, gold=5000, all_things=True):
        """a player on the way: sword, armor, shield, boots of a kind, eight hearts, magic, an item"""
        for a, n in ((0xC598, 5), (0xC59E, 6), (0xC5A4, 6), (0xC5AA, 5)):
            k = gear % n
            self.put(a, k, *[1 if all_things or i < k else 0 for i in range(5)])
        self.put(0xC585, *[0x99] * 6)
        self.put(0xC67D, gold & 255, gold >> 8)
        self.life()

    def life(self, quarters=32):
        self.put(0xC58B, 8, 0, quarters)
        self.put(0xC68E, 1)

    def way_out(self, *pokes):
        """out of the play loop, back to the game's states; pokes while the next room is loaded (a few frames, it reads them there)"""
        self.put(0xC662, 0)
        self.put(0xC6E5, 1)
        for k in range(60, 67):
            self.poke += [(self.f + k, a, v & 255) for a, v in pokes]
        self.f += LOAD

    def go(self, room, y=None, x=None, side=0):
        """into a room, at a place (dots) or at one of its entrances"""
        self.texts(3)                                           # (an open text does not see $C6E5: the jump would be lost, and all after it)
        self.put(0xC688, room)
        if y is None:
            self.way_out((0xC672, side))
        else:
            self.way_out((0xC690, 1), (0xC691, y % 160), (0xC692, y // 160), (0xC693, x), (0xC694, x >> 8))
            self.put(0xC690, 0)

    def at(self, room, col, row, dx=8):
        """in a room, on the floor under a block"""
        r = self.rom.rooms[room]
        col = min(max(col, 0), 16 * r.w - 1)
        self.go(room, 16 * r.floor(col, row), 16 * col + dx)

    def texts(self, n=4, k="B"):
        for _ in range(n):
            self.key(k, 5, 36)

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


def rooms(rom, n):
    """every room from every entrance"""
    s = Run(100 + n, rom)
    s.new_game()
    ways = sorted({(d[5], d[6]) for d in rom.doors if d[5] not in BOSS})
    for i, (room, side) in enumerate(ways[16 * n:16 * n + 16]):
        s.hero(n + i)
        s.go(room, side=side)
        s.play(220, ("R", "R", "RA", "RB", "L", "LA", "A", "B", "D", "RB", "DR", "AB"))
        s.texts(2)
    return s


def through(s, d):
    """stand where door d is and go through, the way the game asks for it ($39C1, $4C00, $A29C)"""
    room, xs, col, ys, flag, new, side = d
    r = s.rom.rooms[room]
    for e in s.rom.doors:                                       # (0 = open; two doors at one place: only this one is)
        if e[0] == room and e[4]:
            s.put(0xCB00 + e[4], 0 if e[4] == flag else 0xFF)
    if flag == 1:                                               # the bell tower: only with the legendary sword
        s.put(0xC598, 4, 1, 1, 1, 1, 1)
    here = range(16 * r.w) if xs == 0x80 else range(16 * xs + col, 16 * xs + col + 3)
    if room in HOUSE:                                           # DOWN at the door ($5238), to the place he came from
        way = min((e for e in s.rom.doors if e[5] == room), key=lambda e: e[0] != new)
        s.put(0xC6E1, way[4], way[0])
        c, k = r.blocks((0x21,))[0]
        s.go(room, 16 * k + 16, 16 * c + 16)
        s.key("D", 5, 40)
    elif xs == 0xFF:                                            # left, right: walk out
        s.go(room, r.edge(0, ys), 6)
        s.key("L", 40, 50)
    elif xs == r.w:
        s.go(room, r.edge(16 * r.w - 1, ys), 256 * r.w - 7)
        s.key("R", 40, 50)
    elif ys == 0:                                               # up: a ladder or a rope; without one from the air (he falls a little before the picture is there)
        ropes = [c for c in here if r.attribute(c, 10) & 15 == 8]
        if ropes:
            s.go(room, 160 + 24, 16 * ropes[-1] + 8)
            s.f -= 60                                           # (he must have it before he falls)
            s.key("U", 190, 200)
        else:
            s.go(room, 60, 16 * here[0] + 24)
            s.key("U", 5, 50)
    elif ys >= r.h:                                             # down: a hole; into the water only with the trident
        s.put(0xC598, 2, 1, 1, 1, 1, 1)
        holes = [c for c in here if not any(r.solid(c, k) for k in range(10 * r.h - 4, 10 * r.h))]
        s.go(room, 160 * r.h - 60, 16 * (holes[len(holes) // 2] if holes else here[0]) + 8)
        s.key("D", 60, 70)
    else:                                                       # UP at a door: its block 8 dots left of him, a floor under him (a ladder's top is none)
        spots = [(x, k + 1) for c, k in r.blocks((0x20, 0x50)) for x in (16 * c + 16, 16 * c + 12, 16 * c + 20)
                 if x // 16 in here and (k + 1) // 10 == ys and r.attribute(x // 16, k + 2) & 15 in (1, 2)]
        x, k = spots[0] if spots else (16 * here[0] + 16, 10 * ys + 6)
        s.go(room, 16 * k, x)
        s.key("U", 5, 40)
    s.f += LOAD - 60
    if ys == 0:                                                 # (he falls back, once or twice)
        s.f += 200
    if new in BOSS:                                             # (nothing works before he has said his piece)
        s.texts(4)
    if flag in (0x1F, 0x23, 0x2D):                              # the way to the castle: a picture first
        s.f += 420


def doors(rom, n):
    s = Run(300 + n, rom)
    s.new_game()
    for i, d in enumerate(rom.doors[24 * n:24 * n + 24]):
        if d[0] in BOSS:                                        # (the way out of a boss' room comes when he is beaten: bosses())
            continue
        s.hero(i)
        through(s, d)
        s.f += 40                                               # (no button: he would jump back through a hole he falls out of)
    return s


def signs(rom, n):
    """signs, and the doors that lead to another place of the same room"""
    s = Run(350, rom)
    s.new_game()
    for r in rom.rooms:
        if r.n in BOSS:
            continue
        for c, k in r.blocks((0x40, 0x10)):
            s.hero(1)
            s.go(r.n, 16 * r.floor(c, k), 16 * c + 16)
            s.key("U", 5, 70)
            s.texts(2)
            s.play(40, ("L", "R", "RB"))
    return s


def people(rom, n):
    """the people in the houses, by the door one came in, with everything they may say"""
    s = Run(400 + n, rom)
    s.new_game()
    for i, (way, *_) in enumerate(rom.people):
        if i % 3 != n:
            continue
        for sold in range(3):
            s.hero(1, all_things=sold > 0)
            s.put(0xC6E1, way)
            s.go(0x14 + i % 2, 0x170 % 256 + 160, 0x74)
            s.put(0xC6E4, sold)
            s.key("U", 5, 60)
            s.texts(5)
    return s


def houses(rom, n):
    """the other houses: Sonia, the queen, the princess, the dragons ... before and after what they wait for"""
    s = Run(420 + n, rom)
    s.new_game()
    for flags in range(4):
        for room, x in ((0x16, 0x94), (0x17, 0x74), (0x18, 0x94), (0x3E, 0x90), (0x3F, 0x68), (0x24, 0x48), (0x24, 0x118), (0x1C, 0x158))[n::2]:
            s.hero(flags)
            for f in (0x03, 0x06, 0x0A, 0x25):
                s.put(0xCB00 + f, 0xFF if flags & 1 else 0)
            s.put(0xC582, flags & 2)
            s.go(room, 160 + 0x70, x)
            for _ in range(3):
                s.key("U", 5, 60)
                s.texts(8)
    return s


def talks(rom, n):
    """those one speaks to by walking against them: the queen, the princess, the dragons, the volcano's seal; and the smith"""
    s = Run(430 + n, rom)
    s.new_game()
    for flags in range(4):
        for r in rom.rooms:
            spots = r.blocks((0x41,))
            if r.n == 0x3F:
                spots = [(10, 17)]
            if not spots or r.n % 2 != n:
                continue
            c, k = max(spots, key=lambda e: e[1])
            left = not r.solid(c - 1, k) and c > 3
            s.hero(flags)
            for f in (0x03, 0x1A):
                s.put(0xCB00 + f, 0xFF if flags & 1 else 0)
            s.put(0xC0EF, 1 if flags & 2 else 0)                # the bracelet
            s.put(0xC5BE, 1 if flags & 2 else 0)                # the old axe
            s.put(0xC5AC, 0 if flags & 2 else 1)
            s.put(0xC6FD, 0x94 if flags == 3 else 0)
            s.put(0xC6C9, 2 if r.n == 0x0A else 0)
            s.go(r.n, 16 * r.floor(c, k), 16 * c + (-12 if left else 28) if r.n != 0x3F else 0x68)
            for _ in range(3):
                s.key("U" if r.n == 0x3F else "R" if left else "L", 16, 90)
                s.texts(7)
            s.f += 100
            s.texts(3)
    return s


def water(rom, n):
    """swimming (the trident): the sea, the river, the shrine; the moving belts of the pyramid"""
    s = Run(440, rom)
    s.new_game()
    for room, side in ((0x25, 0), (0x25, 1), (0x21, 0), (0x44, 0)):
        s.hero(2)
        s.go(room, side=side)
        s.play(420, ("R", "UR", "U", "RB", "A", "DR", "D", "L", "UL", "B", "UB"))
    for dx, dy in ((-44, -24), (44, -24), (-44, 24), (44, 24)):                           # a fish, from all sides
        s.hero(2)
        s.go(0x25, 0x15 * 16 + dy, 0x218 + dx)
        s.f += 90
    for room in (0x40, 0x41, 0x42, 0x43, 0x1F):
        r = rom.rooms[room]
        for kind in (3, 4):
            belt = [e for e in ((c, k) for k in range(1, 10 * r.h) for c in range(16 * r.w)) if r.attribute(*e) & 15 == kind and not r.solid(e[0], e[1] - 1)]
            if belt:
                c, k = belt[len(belt) // 2]
                s.hero(3)
                s.go(room, 16 * (k - 1), 16 * c + 8)
                s.play(100, ("", "", "D", "DA", "A", "L", "R"))
    return s


def events(rom, n):
    """the lost child of the dwarfs; the monster that holds the princess, and she herself"""
    s = Run(445, rom)
    s.new_game()
    for flags in range(2):
        s.hero(1)
        s.put(0xC6FF, 0)
        s.go(0x09, 160 + 0x60, 0x6C)
        for _ in range(8):
            for o in range(0xC320, 0xC500, 0x20):
                s.put(o + 0x1B, 1)
            s.key("RA" if flags == 0 else "A", 5, 30)
        s.play(500, ("R", "L", "", "LB", "RB", "R"))
        s.hero(2)
        s.put(0xC6C9, 0)
        s.go(0x0A, 160 + 0x50, 0x70)                            # (it only comes when he is some steps away)
        s.f += 60
        for k in range(16):
            if k > 7:
                for o in range(0xC320, 0xC500, 0x20):
                    s.put(o + 0x1B, 1)
            s.put(0xC304, 0x60, 1, 0xB8 if k % 4 else 0xF0, 0)
            s.key("RA" if k % 4 else "LA", 5, 30)
        s.f += 200
        for _ in range(3):
            s.put(0xC304, 0x40, 1, 0x8C, 0)                     # against the wall in the air she is behind
            s.key("L", 20, 60)
            s.texts(4)
        s.f += 200
    return s


def shops(rom, n):
    """every shop: all things bought, one not, one without the gold"""
    s = Run(450 + n, rom)
    s.new_game()
    for i, (way, *_) in enumerate(rom.people):
        if i % 3 != n:
            continue
        for visit in range(4):
            s.hero(1, gold=60000 if visit < 3 else 5, all_things=False)
            s.put(0xC583, 0, 0, *[0x33 if visit < 3 else 0x60] * 6)
            s.put(0xC6E1, way)
            s.go(0x14 + i % 2, 160 + 0x70, (0x40, 0xA0, 0x60, 0x60)[visit])
            for k in range(2):
                s.key("U", 5, 260)
                if visit == 2:                                  # no; no, then yes
                    s.key("R", 5, 30)
                if visit == 2 and k:
                    s.key("L", 5, 30)
                s.texts(3)
            s.play(60, ("L", "R", "U"))
            s.texts(3)
    return s


def inn(rom, n):
    """a night at an inn: rich, poor, no; with and without a password"""
    s = Run(480, rom)
    s.new_game()
    for i, (gold, first, second) in enumerate(((5000, "RL", ""), (5000, "", "R"), (4, "", ""), (4, "", "R"), (5000, "R", ""))):
        s.hero(i, gold)
        s.life(9)
        s.put(0xC6E1, 0)
        s.put(0xC6E2, (0x0B, 0x0D, 0x09, 0x10, 0x13)[i])
        s.go(0x19, 160 + 0x70, 0x74)
        s.key("U", 5, 260)
        for side in (first, second):
            s.f += 120
            for k in side:
                s.key(k, 5, 30)
            s.key("B", 5, 200)
        s.texts(8)
        s.f += 260
        s.texts(5)
    return s


def password(rom, n):
    """a password: given at the inn, the game begins again, CONTINUE, END; before that a wrong one, and every key of its screen"""
    s = Run(500 + n, rom)
    s.new_game()
    s.hero(3)
    s.put(0xC6E2, 0x0D)
    s.go(0x19, 160 + 0x70, 0x74)
    s.key("U", 5, 380)
    s.key("B", 5, 330)
    s.key("B", 5, 330)
    s.texts(8)
    s.f += 200
    s.texts(4)
    s.way_out((0xC010, 0x0A), (0xC000, 0), (0xC001, 0))         # the end of the game's ending: it begins again
    s.f += 60
    t = s.f
    s.f = t + START
    s.key("A")
    s.f = t + MENU
    s.key("D")
    s.key("B")
    s.f += 60
    if n:                                                       # a wrong one; an empty one = from the beginning
        for k in ("R", "D", "B", "L", "U", "A", "R", "R", "B", "D", "D", "B", "D", "D", "D", "L", "B", "R", "B", "R", "B", "U", "B", "A"):
            s.key(k, 4, 14)
        for codes in (None, 0):
            if codes is not None:
                s.put(0xCEC0, *[codes] * 45)
            s.put(0xCE05, 0, 0x24)
            s.f += 2
            s.key("B", 5, 60)
    else:
        s.put(0xCE05, 0, 0x24)                                  # the cursor on END
        s.f += 2
        s.key("B", 5, 60)
    s.f += LOAD
    s.texts(5)
    s.play(200)
    return s


def magic(rom, n):
    """all six kinds, in the open; potion, elixir, ocarina"""
    s = Run(550, rom)
    s.new_game()
    for room, side in ((0x01, 0), (0x0E, 0), (0x25, 0)):
        for kind in range(1, 7):
            s.hero(kind)
            s.go(room, side=side)
            for _ in range(2):
                s.put(0xC58E, kind, 1)
                s.key("U", 14, 6)
                s.key("UA", 5, 70)
                s.play(70, ("R", "A", "RA"))
    for kind in range(1, 7):                                    # a boss' room; the last one of its kind
        s.hero(kind)
        s.put(0xC585, *[0x91] * 6)
        s.go(0x2C + kind % 2)
        s.texts(2)
        s.put(0xC58E, kind, 1)
        s.key("U", 14, 6)
        s.key("UA", 5, 300 if kind == 2 else 90)
    for potion in range(1, 6):
        s.hero(potion)
        s.life(5)
        s.go(0x01)
        s.put(0xC583, potion)
        s.put(0xC590, 7, 1)
        s.key("U", 14, 6)
        s.key("UB", 5, 120)
    s.put(0xC582, 1)
    s.put(0xC590, 8, 1)
    s.key("U", 14, 6)
    s.key("UB", 5, 200)
    s.texts(3)
    s.put(0xC584, 1)                                            # the elixir: he falls and gets up
    s.life(1)
    s.at(0x3A, 0x0D, 0x10)
    s.play(500, ("L", "R", ""))
    return s


def ocarina(rom, n):
    """the three sealed doors in the cave, a wrong melody and the right one"""
    s = Run(570, rom)
    s.new_game()
    r = rom.rooms[4]
    for i, (c, k) in enumerate(sorted(r.blocks((0x22,)), key=lambda e: (e[0] // 16 == 3, e[1] // 10))):
        door = 1 if c // 16 == 3 else 0 if k // 10 == 1 else 2
        for right in (0, 1):
            s.hero(1)
            s.put(0xC582, 1)
            s.go(4, 16 * r.floor(c, k), 16 * c + 16)
            s.put(0xC590, 8, 1)
            s.key("U", 14, 6)
            s.key("UB", 5, 260)
            for q, note in enumerate(rom.melody(door)):
                s.key("U" if note == 1 else "A" if note == 0x10 else "B", 5, 40)
                if q == 2 and not right:
                    s.key("L", 5, 40)
            s.f += 160
            s.texts(3)
            s.key("U", 5, 100)
    return s


def bosses(rom, n):
    """a boss' room: the fight, then his last hit points; the gold that falls, the chest, the door that comes"""
    s = Run(600 + n, rom)
    s.new_game()
    y, x = ((0x30, 0xB0), (0x38, 0xAA), (0x40, 0xA0), (0x48, 0xB2), (0x50, 0x10), (0x50, 0xAA))[n]
    for again in range(1 if n == 3 else 2):
        s.hero(n + 2 + again)
        s.go(0x2C + n)
        s.texts(3)
        for _ in range(3 - 2 * again):
            s.life()
            s.play(260, ("L", "R", "LA", "RA", "A", "B", "RB", "LB", "D", "AB"))
        for k in range(60 if n == 3 else 48 if n == 1 else 16):         # he stands before him, sword out (the last one is only hurt when his eye is open)
            if n == 1:                                          # (the dragon walks about)
                x = (0xAA, 0x92, 0x7A, 0xC0)[k // 4 % 4]
            s.life()
            for o in range(0xC320, 0xC500, 0x20):
                s.put(o + 0x1B, 1)
            s.put(0xC304, y + 8 * (k % 4), 1, x + 26 if n == 4 else x - 26, 0)
            s.key("LA" if n == 4 else "RA", 5, 24)
        if n == 3:                                              # the ending begins
            s.f += 900
            break
        s.f += 420
        s.texts(4)
        s.play(300, ("R", "L", "RB", "LB"))
        s.life()
        s.f += 20
        s.put(0xC304, 0x60, 1, 0x80, 0)                         # the chest
        s.f += 30
        for _ in range(2):                                      # (one of them has two things in it)
            s.key("U", 5, 230)
            s.texts(3)
        s.f += 120
        s.texts(3)
        ways = [d for d in rom.doors if d[0] == 0x2C + n]       # the door: where it leads depends on where he came from
        for d in ways:
            s.put(0xCB00 + d[4], 0 if d == ways[again % len(ways)] else 0xFF)
        s.put(0xC304, 0x60, 1, 16 * ways[0][2] + 0x20 - 16 * (n == 4), 0)
        s.f += 60
        s.key("U", 5, 60)
        s.f += LOAD + (420 if n == 2 else 0)                    # (behind one of them the picture of the way to the castle)
    return s


def lost(rom, n):
    """he falls: wakes up at the inn"""
    s = Run(650, rom)
    s.new_game()
    for room in (0x3A, 0x2C, 0x33):
        s.hero(0)
        s.put(0xC584, 0)
        if room == 0x3A:
            s.at(room, 0x0D, 0x10)
        else:
            s.go(room)
        s.texts(2 if room == 0x2C else 0)
        s.put(0xC584, 0)
        s.life(1)
        for _ in range(5):
            s.play(150, ("L", "R", "R"))
            s.life(1)
        s.f += 300
        s.texts(5)
    return s


def enemies(rom, n):
    """every kind of enemy, everywhere it stands (twice): fought, then beaten; what they leave behind"""
    s = Run(700 + n, rom)
    s.new_game()
    every = [e for k in sorted(rom.enemies) for e in rom.enemies[k][:2]]
    for i, (room, e) in enumerate(every[9 * n:9 * n + 9]):
        s.hero(n + i)
        s.at(room, max(e[0] - 5, 1), e[1])
        s.play(110, ("R", "RA", "A"))
        s.put(0xC6F9, 60)
        s.life()
        s.play(170, ("RA", "A", "RA", "LA"))
        s.play(50, ("R", "L"))
    return s


def things(rom, n):
    """chests, moving platforms, children, hearts: everything that is there from the start, touched"""
    s = Run(750 + n, rom)
    s.new_game()
    every = [(r.n, t) for r in rom.rooms if r.n not in BOSS and r.n not in HOUSE for t in r.things]
    for i, (room, t) in enumerate(every[20 * n:20 * n + 20]):
        s.hero(i)
        s.put(0xCD00, *[0] * 24)
        s.go(room, t[1] - (24 if t[2] in (0x0D, 0x34, 0x36) else 0), t[0])
        s.key("U", 5, 60)
        s.play(90, ("U", "R", "L", "A", "RB", "LB"))
        s.f += 60
        s.texts(8 if room == 0x24 else 3)                       # (the princess has a lot to say)
    return s


def pause(rom, n):
    """the equipment screen: every page, everything chosen"""
    s = Run(800, rom)
    s.new_game()
    for room in (0x01, 0x2C):
        s.hero(1)
        s.put(0xC582, 1, 3, 1)
        s.go(room)
        s.texts(3 if room == 0x2C else 0)
        for page in range(6):
            s.key("P", 5, 190)
            for k in "DRUL" + "D" * (page // 2) + "R" * (page % 2):
                s.key(k, 4, 24)
            s.key("B", 5, 60)
            for k in "DDDUBRDDBLUBUUBA":
                s.key(k, 4, 26)
            s.key("P", 5, 60)
            s.key("P", 5, 120)
            s.key("A", 5, 60)
            s.play(60, ("RA", "A", "UA", "RB"))
    return s


def story(rom, n):
    """the story at the start; the title, the demos when nobody plays"""
    s = Run(850, rom)
    if n == 0:
        s.new_game(story=True)
        s.f += 200
        for _ in range(8):
            s.key("B", 5, 160)
        s.key("U", 5, 100)
        s.play(300)
        return s
    s.f = 420
    for _ in range(4):
        s.put(0xC000, 2, 0)                                     # the title's time is over
        s.f += 2600
    s.key("A", 5, 200)
    return s


def ending(rom, n):
    """the picture of the way to the other world; the ending, its pictures and its texts"""
    s = Run(870, rom)
    s.new_game()
    s.hero(4)
    if n == 0:
        s.way_out((0xC010, 7))
        s.f += 900
        s.play(200)
        s.way_out((0xC010, 0x10))
        s.f += 300
        return s
    s.way_out((0xC010, 9))
    s.f += 7400
    return s


def finale(rom, n):
    """the last room"""
    s = Run(880, rom)
    s.new_game()
    s.hero(4)
    s.go(0x45)
    for _ in range(10):
        s.texts(2)
        s.play(300, ("L", "R", "U", "B"))
    return s


def sounds(rom, n):
    s = Run(900, rom)
    s.new_game()
    for song in range(0x81, 0x92):
        s.put(0xDE04, song)
        s.f += 260
    for effect in range(0x92, 0xB4):
        s.put(0xDE05, effect)
        s.f += 60
    s.put(0xDE04, 0xB0)
    s.f += 200
    return s


SCENARIOS = {}
for name, f, count in (("rooms", rooms, 9), ("doors", doors, 8), ("signs", signs, 1), ("people", people, 3), ("houses", houses, 2), ("talks", talks, 2), ("water", water, 1), ("events", events, 1),
                       ("shops", shops, 3),
                       ("inn", inn, 1), ("password", password, 2), ("magic", magic, 1), ("ocarina", ocarina, 1), ("boss", bosses, 6), ("lost", lost, 1),
                       ("enemies", enemies, 5), ("things", things, 5), ("pause", pause, 1), ("story", story, 2), ("ending", ending, 2),
                       ("finale", finale, 1), ("sounds", sounds, 1)):
    for i in range(count):
        SCENARIOS[name if count == 1 else "%s_%d" % (name, i)] = (f, i)


def main():
    if len(sys.argv) < 3 or (sys.argv[2] != "list" and len(sys.argv) < 4):
        sys.exit(__doc__)
    if sys.argv[2] == "list":
        print("\n".join(SCENARIOS))
        return
    f, n = SCENARIOS[sys.argv[2]]
    print(f(Rom(sys.argv[1]), n).write(sys.argv[3]))


if __name__ == "__main__":
    main()
