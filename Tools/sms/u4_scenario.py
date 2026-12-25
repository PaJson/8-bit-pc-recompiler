#!/usr/bin/env python3
"""Ultima IV test scenarios: press + poke files that start the game at a chosen place with a strong party and drive it.

  python -I Tools/sms/u4_scenario.py "<ROM>" list                     the scenario names
  python -I Tools/sms/u4_scenario.py "<ROM>" <name> <out-prefix>      writes <out-prefix>.press.txt / .poke.txt, prints the frames

Used by Tools/sms/u4_suite.sh (lockstep, compare). A scenario skips the introduction: at frame WARP, on the title, it
writes the party block a saved game would fill ($C500 ... and $C651 ..., as the loader at bank 3 $8DA4 does) and game
state $10. People, maps and shop counters are read from the ROM, so a scenario walks up to everybody in a town.
The point is code coverage with the same input for two builds, not a sensible game: odd states are fine.

Scenarios: town_<0-15> (the people with their topics, the shops; 0 = the ground floor of Lord British's castle), castle_<0-2>
(his floor and he himself, the seer, the ladders), dungeon_<0-7> (each floor, stairs, rooms, spells), finds (balls, fountains,
stones), ride (horse, ship, balloon), saves (three slots, saved and loaded), sound (the hidden sound test),
battle_<0-7> (monsters around the party), world_<0-3> (random walking, ship, horse, balloon, camp), spells_<0-2> (in the
world / a dungeon / a battle), use_<0-3> (every item: world, town, dungeon, the Abyss' altars), chests_<0-1> (traps, attacks on
townspeople), shrine_<0-7>, search_<0-1> (the hidden items), menus (status, ready, order, save), recipes_<0-2> (the two secret
recipes told, a spell mixed), gates (through every moongate), join (the seven companions), title (names, the gypsy), end (the
chamber of the Codex with all its questions, the ending)."""
import random
import sys

WARP = 200          # frame of the jump into the game
READY = 420         # the world is on the screen, input is taken
PARTY = 0xC751
TOWNS = "Lord British's castle,Lycaeum,Empath Abbey,Serpent's Hold,Moonglow,Britain,Jhelom,Yew,Minoc,Trinsic,Skara Brae," \
        "Magincia,Paws,Buccaneer's Den,Vesper,Cove".split(",")
# world position of the place (x, y) and the way in: stand at (x + dx, y + dy), press the key
PLACE_XY = [(0x56, 0x6B), (0xDA, 0x6B), (0x1C, 0x32), (0x92, 0xF1), (0xE8, 0x87), (0x52, 0x6A), (0x24, 0xDE), (0x3A, 0x2B),
            (0x9F, 0x14), (0x6A, 0xB8), (0x16, 0x80), (0xBB, 0xA9), (0x62, 0x91), (0x88, 0x9E), (0xC9, 0x3B), (0x88, 0x5A)]
DUNGEON_XY = [(0xF0, 0x49), (0x5B, 0x43), (0x48, 0xA8), (0x7E, 0x14), (0x9C, 0x1B), (0x3A, 0x66), (0xEF, 0xF0), (0xE9, 0xE9)]
SHRINE_XY = [(0xE9, 0x42), (0x80, 0x5C), (0x24, 0xE5), (0x49, 0x0B), (0xCD, 0x2D), (0x51, 0xCF), (0xA6, 0x13), (0xE7, 0xD8)]
BLOCKED = {0, 1, 2, 8, 9, 10, 11, 12, 13, 14, 15, 0x1E, 0x46}
KEY = {(-1, 0): "R", (1, 0): "L", (0, -1): "D", (0, 1): "U"}       # standing at that offset, the key towards the place


class Rom:
    def __init__(self, path):
        self.d = open(path, "rb").read()

    def b(self, bank, a):
        return self.d[a if a < 0x8000 else bank * 0x4000 + a - 0x8000]

    def w(self, bank, a):
        return self.b(bank, a) | self.b(bank, a + 1) << 8

    def world(self):
        """the 256 x 256 world: tile numbers (banks 4 and 5 at $4000-$BFFF)"""
        m = lambda a: self.d[a - 0x4000 + 4 * 0x4000]
        g = [[0] * 256 for _ in range(256)]
        for bx in range(16):
            for by in range(16):
                for r in range(16):
                    p = 0x4000 + bx * 0x200 + by * 0x20 + 2 * r
                    p = m(p) | m(p + 1) << 8
                    row = []
                    while len(row) < 16:
                        v, n = m(p), 1
                        p += 1
                        if v & 0x80:
                            n, v = v & 0x7F, m(p)
                            p += 1
                        row += [v] * n
                    for i, v in enumerate(row):
                        g[by * 16 + r][bx * 16 + i] = m(0x6000 + 2 * v)
        return g

    def town(self, place):
        """(people, map): people = 32 x (tile, x, y, ..., talk number), map = 32 x 32 tiles (loader $0E6C / $116B)"""
        p = self.w(15, 0x8077 + 2 * (place + 2))
        ppl = [[self.b(15, p + 8 * i + k) for k in range(8)] for i in range(32)]
        p += 256
        out = []
        while len(out) < 1024:
            v = self.b(15, p)
            p += 1
            if v == 0:
                break
            if v & 0x80:
                for _ in range(v & 0x7F):
                    out.append(self.b(15, p))
                    p += 1
            else:
                out += [self.b(15, p)] * v
                p += 1
        out += [0] * (1024 - len(out))
        return ppl, [out[i * 32:i * 32 + 32] for i in range(32)]


class Run:
    def __init__(self, seed):
        self.press, self.poke, self.f = [], [], READY
        self.r = random.Random(seed)

    def key(self, k, hold=5, gap=24):
        self.press += [(self.f, k), (self.f + hold, "")]
        self.f += gap

    def keys(self, s, gap=24):
        for k in s:
            if k == "-":
                self.f += gap
            else:
                self.key(k, gap=gap)

    def put(self, a, *vals):
        self.poke += [(self.f, a + i, v & 255) for i, v in enumerate(vals)]

    def word(self, a, v):
        self.put(a, v & 255, v >> 8)

    def random(self, frames, keys="UDLRUDLRUDLRBBA", gap=(14, 34)):
        end = self.f + frames
        while self.f < end:
            self.key(self.r.choice(keys), gap=self.r.randint(*gap))

    def party(self, n=8, x=0x52, y=0x6B, transport=0x1F, level=5):
        """the party block at WARP, then state $10 (the world)"""
        f, self.f = self.f, WARP
        for i in range(8):
            hp = 100 * level + 50
            name = ("HERO", "ANNA", "BEN", "CARL", "DORA", "EVE", "FINN", "GWEN")[i].encode()
            rec = [hp & 255, hp >> 8, hp & 255, hp >> 8, 0x40, 0x06, 30, 32, 40, 90, level, (6, 10, 14, 7, 5, 8, 12, 15)[i],
                   (3, 4, 5, 6, 2, 7, 1, 3)[i]] + list(name.ljust(13, b"\0")) + [0x1E + (i & 1), i, 0x47]
            self.put(PARTY + 29 * i, *rec)
        self.put(0xC500, *([0] * 256))
        self.put(0xC5E0, 1, 2, 3, 4, 5, 6, 7)                   # Lord British's first topics (new game, bank 3 $8ECF)
        self.put(0xC8FD, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0x50)
        self.word(0xC907, 3000)
        self.word(0xC909, 5000)
        self.put(0xC90B, *([60] * 8))
        self.put(0xC913, 40, 40, 40, 5)                         # torches, gems, keys, sextants
        self.put(0xC917, *([3] * 8))                            # armour
        self.put(0xC91F, *([4] * 16))                           # weapons
        self.put(0xC92F, *([60] * 8))                           # reagents
        self.put(0xC937, *([20] * 26))                          # mixtures
        self.put(0xC951, 0xFF, 0xFF, x, y, 0xFF, 0x0F, n, 0, transport, 0x8A if transport == 0x1F else 0, 0, 0, 0, 0, 2, 0x5A, 50)
        self.put(0xC96D, 0, 0, 2, 0xFF, x, y)
        self.put(0xC9A0, 0)
        self.put(0xC651, *([0] * 256))
        self.put(0xC600, 0x10)
        self.f = f

    def warp_world(self, x, y):
        """another place in the world: the position, then the world state again (it loads the map)"""
        self.put(0xC953, x, y)
        self.put(0xC9A0, 0)
        self.put(0xC600, 0x10)
        self.f += 160

    def write(self, prefix):
        self.press.sort(key=lambda e: e[0])
        with open(prefix + ".press.txt", "w", newline="\n") as f:
            f.write("0:\n" + "".join("%d:%s\n" % e for e in self.press))
        with open(prefix + ".poke.txt", "w", newline="\n") as f:
            f.write("".join("%d:%04X=%02X\n" % e for e in self.poke))
        return self.f + 60


def stand(s, x, y):
    """the party on a square of the place it is in"""
    s.put(0xC953, x, y)
    s.put(0xC985, x, y)


def spell(s, word, gap=17):
    """type a word on the letter grid (5 x 6, the cursor starts on A), then END = the last row from column 3 on"""
    x = y = 0
    for i in [ord(c) - 65 for c in word.upper()] + [28]:
        r, c = divmod(i, 5)
        if i == 28:
            c = max(x, 3)
        s.keys(("D" * (r - y) if r > y else "U" * (y - r)) + ("R" * (c - x) if c > x else "L" * (x - c)) + "B", gap)
        x, y = c, r


def beside(world, x, y):
    """a square next to (x, y) one can stand on, and the key that walks onto (x, y)"""
    if (x, y) == PLACE_XY[0]:                                   # the castle's gate is on its south side
        return x, y + 1, "U"
    for (dx, dy), k in KEY.items():
        if world[(y + dy) & 255][(x + dx) & 255] not in BLOCKED:
            return (x + dx) & 255, (y + dy) & 255, k
    return x, (y + 1) & 255, "U"


def next_to(m, x, y):
    """a square of a place next to (x, y) one can stand on and the key towards (x, y); None = there is none"""
    keys = None
    for (dx, dy), key in KEY.items():
        px, py = x + dx, y + dy
        if 0 <= px < 32 and 0 <= py < 32 and m[py][px] in (4, 5, 6, 0x16, 0x17, 0x3E, 0x3F, 0x44, 0x4A):
            keys = (px, py, key)
    return keys


def people(s, ppl, m, ankh=False):
    """walk up to everybody of a place: every topic, or the shop. The party goes back to its square again and again: a talk
    that did not start must not let the keys walk it out of the place. ankh: person 13 wants a mantra typed (Skara Brae)"""
    for i, p in enumerate(ppl):
        if p[0] == 0:
            continue
        ox, oy, keys = p[1], p[2], None
        if p[3] == 0x52 or p[0] == 0x52:                        # a merchant: over the counter ($60-$7E between)
            for back in (0, 1):                                 # (the seer comes to it from one square further back)
                for (dx, dy), key in KEY.items():
                    cx, cy = ox + (1 + back) * dx, oy + (1 + back) * dy
                    px, py = cx + dx, cy + dy
                    if keys is None and 0 <= px < 32 and 0 <= py < 32 and 0x60 <= m[cy][cx] < 0x7F:
                        ox, oy, keys = ox + back * dx, oy + back * dy, (px, py, key)
        if keys is None and p[7]:
            keys = next_to(m, ox, oy)
        if keys is None:
            continue
        px, py, key = keys

        def meet():
            stand(s, px, py)
            s.put(0xC651 + 8 * i + 1, ox, oy)
            s.put(0xC651 + 8 * i + 4, ox, oy)
        meet()
        s.put(0xC751 + 28, 0x47)
        s.word(0xC909, 5000)
        s.f += 12
        s.keys("BB" + key + "B", 20)
        s.f += 40
        if p[3] == 0x52 or p[0] == 0x52:
            for _ in range(12):
                s.random(75, "BBBBDDUB", (16, 26))              # buy, sell, how many, yes / no
                stand(s, px, py)
        elif ankh and p[7] == 13:
            s.keys("DB----" * 4, 34)                            # name, look, job, health: now the topic is there
            s.keys("D--" * 5, 20)                               # (one more press than lines: the cursor stays on the last)
            for word in ("", "OM"):                             # nothing, then the right one
                s.keys("B----", 30)
                spell(s, word)
                s.f += 90
        else:
            for t in range(1, 9):                               # down the topics, one after the other
                s.keys("B" + "D" * (1 if t < 7 else 2) + "B", 18)
                s.f += 26
                s.keys("BB", 18)
                stand(s, px, py)
        s.keys("AAAA-AA", 20)


def town(rom, n):
    s = Run(100 + n)
    x, y, k = beside(rom.world(), *PLACE_XY[n])
    s.party(8, x, y)
    s.key(k, gap=140)                                           # "Enter towne!"
    people(s, *rom.town(n or -1), ankh=n == 10)                 # (place 1 = the castle's ground floor, 2 = the upper one)
    s.random(600)
    return s


def castle(rom, n):
    """0: up the ladder, everybody on Lord British's floor, down again; 1: Lord British about everything, with the party in
    different states; 2: the seer about all virtues, then the ladder down to Hythloth"""
    s = Run(650 + n)
    s.party(8, 0x56, 0x6C)
    s.key("U", gap=140)
    if n < 2:
        stand(s, 3, 4)
        s.key("U", gap=160)                                     # onto the ladder: "Climb to second floor"
    if n == 0:
        people(s, *rom.town(0))
        for x in (3, 27):
            stand(s, x, 4)
            s.key("U", gap=160)                                 # down, and up on the other side
        s.random(300)
    king = 0xC651 + 8 * 31
    for visit in range(6 if n == 1 else 0):
        s.put(0xC963, 0 if visit in (0, 3) else 0xFF)           # 0 = he has not seen the party yet
        s.put(0xC957, 8 - visit)
        for i in range(8):                                      # hurt, poisoned, asleep, dead; experience for a higher level
            s.word(PARTY + 29 * i, 60 + 40 * i)
            s.word(PARTY + 29 * i + 4, (90, 450, 1700, 9000)[(visit + i) & 3])
            s.put(PARTY + 29 * i + 10, 1 + (visit + i) % 5)
            s.put(PARTY + 29 * i + 28, b"GPSD"[(visit * 3 + i) & 3])
        s.put(0xC90B, *[(60, 0, 99, 20, 5, 0, 45, 80)[(visit + v) & 7] if visit < 5 else 0 for v in range(8)])
        s.put(0xC951, *((0, 0), (0xFF, 0), (0x0F, 0xF0), (0xFF, 0xFF), (0, 0xFF), (0xFF, 0xFF))[visit])
        s.put(0xC955, *((0, 0), (0x0F, 0), (0xFF, 3), (0, 0x0C), (0xFF, 0xFF), (0xFF, 0x0F))[visit])
        stand(s, 19, 8)
        s.put(king + 1, 19, 7)
        s.put(king + 4, 19, 7)
        s.f += 12
        s.keys("AA-BB-U-B", 24)
        s.keys("DB" * 7, 30)                                    # his greeting (never B alone: the first topic is BYE)
        for t in range(34):
            s.keys("D", 18)
            s.keys(("BBB", "BDBB", "BBDB")[t % 3], 36)          # the topic, its pages; "Art thou well?" yes / no
        s.keys("U" * 34 + "B--", 14)                            # BYE
    for visit in range(8 if n == 2 else 0):
        s.put(0xC90B, *[(0, 5, 15, 30, 50, 70, 90, 99)[(visit + v) & 7] for v in range(8)])
        stand(s, 9, 24)
        s.put(0xC651 + 8 * 29 + 1, 9, 26)
        s.put(0xC651 + 8 * 29 + 4, 9, 26)
        s.f += 12
        s.keys("BBDB", 20)
        s.keys("B" * 6, 40)
        for t in range(9):
            s.keys("D" * t + "B", 18)
            s.keys("BBBB", 36)
            stand(s, 9, 24)
        s.keys("AAA-", 30)
    if n == 2:
        stand(s, 8, 2)
        s.key("L", gap=200)                                     # the hidden ladder in the ground floor's corner
        s.random(500)
    return s


def dungeon(rom, n):
    s = Run(200 + n)
    x, y, k = beside(rom.world(), *DUNGEON_XY[n])
    s.party(8, x, y)
    if n == 7:                                                  # the Abyss opens with the ship and the wheel: jump in
        s.put(0xC953, 1, 1)
        s.put(0xC970, 0)
        s.put(0xC9A0, 0x19)
    s.key(k, gap=200)
    for lv in range(8):
        for _ in range(3):
            s.put(0xC95B, 0xFF)                                 # light
            s.put(0xC970, lv)
            s.put(0xC953, s.r.randrange(16), s.r.randrange(16))
            for i in range(8):
                s.word(PARTY + 29 * i, 550)
                s.put(PARTY + 29 * i + 28, 0x47)
            s.random(500, "UDLRUDLRUDLRUDLRBBA", (14, 26))
    return s


def battle(rom, n):
    s = Run(300 + n)
    spots = [(0x52, 0x6C), (0x3A, 0x2D), (0x60, 0x90), (0x18, 0x7E), (0x9E, 0x16), (0x68, 0xB6), (0x86, 0x9D), (0x24, 0xDC)]
    w = rom.world()
    x, y = spots[n]
    while w[y][x & 255] in BLOCKED:
        x += 1
    s.party(1 + n, x, y)
    for r in range(7):
        t = 0x90 + 4 * s.r.randrange(28)
        s.put(0xC651, t, x + 1, y, t, x + 1, y)
        s.put(0xC659, 0x90 + 4 * s.r.randrange(28), x - 1, y)
        for i in range(8):
            s.word(PARTY + 29 * i, 550)
            s.put(PARTY + 29 * i + 9, 90)
            s.put(PARTY + 29 * i + 28, 0x47)
        s.keys("A-A-", 40)
        s.random(1200, "BBBUDLRUDLRB", (14, 24))
        s.put(0xC600, 0x10)                                     # back to the world, whatever happened
        s.put(0xC953, x, y)
        s.put(0xC9A0, 0)
        s.f += 170
    return s


def world(rom, n):
    s = Run(400 + n)
    x, y, tr = [(0x52, 0x6C, 0x1F), (0x48, 0x78, 0x10), (0x60, 0x90, 0x14), (0x70, 0x60, 0x18)][n]
    s.party(8, x, y, tr)
    if n == 1:
        s.put(0xC961, 90)
    for _ in range(8):
        s.random(900, "UDLRUDLRUDLRUDLRBBA" if n != 1 else "UDLRUDLRRRDDBA")
        s.put(0xC961, 90)
        s.put(PARTY, 0x26, 2)
        s.put(0xC95D, s.r.randrange(8))
        s.put(0xC95F, s.r.randrange(8))
    for _ in range(4):
        heal(s, 200)
        menu(s, 7, 0)                                           # Camp, Rest
        s.random(500, "BBA")
    s.keys("AAA", 20)
    menu(s, 7)
    s.random(1200, "BBA")
    return s


def heal(s, hp=550):
    for i in range(8):
        s.word(PARTY + 29 * i, hp)
        s.put(PARTY + 29 * i + 9, 90)
        s.put(PARTY + 29 * i + 28, 0x47)


def menu(s, row, sub=None):
    """open the command menu and choose a row (0 Talk, 1 Attack, 2 Magic, 3 Get Chest, 4 Use, 5 Ready, 6 Search, 7 Camp)"""
    s.keys("A-B" + "D" * row + "B-", 16)
    if sub is not None:
        s.keys("D" * sub + "B-", 16)


def spells(rom, n):
    """every spell the game offers in the world (0), a dungeon (1), a battle (2), twice, with a hero asleep, one poisoned, one dead.
    Only this one is mixed, so it is the list's first line (walking down the list lost presses: seven spells were never cast)"""
    s = Run(500 + n)
    w = rom.world()
    x, y = 0x52, 0x6C
    if n == 1:
        x, y, k = beside(w, *DUNGEON_XY[1])
    s.party(8, x, y)
    for i in range(8):                                          # all mages: the other classes have too few magic points
        s.put(PARTY + 29 * i + 27, 0)
    if n == 1:
        s.key(k, gap=200)
    offered = [i for i in range(26) if rom.b(1, (0x5D80, 0x5D9A, 0x5DB4)[n] + i)]
    for j, sp in enumerate(offered * 2):
        if n == 1:                                              # some floor, the corner next to the ladder
            s.put(0xC95B, 0xFF if sp != 11 else 0)              # (Light: no torch)
            s.put(0xC970, 2 + sp % 4)
            s.put(0xC953, 1, 1)
            s.f += 80                                           # (whatever hurt the party on its last square is over)
        else:                                                   # the world again, away from wherever the last spell led
            s.put(0xC600, 0x10)
            s.put(0xC953, x, y)
            s.put(0xC9A0, 0)
            s.f += 170
        heal(s, 400)
        for hero, status in ((1, "S"), (2, "P"), (3, "D")):
            s.put(PARTY + 29 * hero + 28, ord(status))
        s.word(PARTY + 29 * 3, 0)
        if n == 2:
            t = (0xC0, 0xD0, 0xBC, 0xE4)[j % 4]
            s.put(0xC651, t, x + 1, y, t, x + 1, y)
            s.keys("A-A-", 40)
            s.f += 60
        s.put(0xC976, 0, 0)                                     # no spell lasts from before (Negate would stop this one)
        if sp in (3, 14):                                       # Dispell: a field beside the party; Open: a chest under it
            if n == 2:
                for sq in range(66, 121):
                    s.put(0xD800 + 2 * sq, 0x3C if sp == 14 else 0x44 + j % 4, 0)
            elif n == 1:
                s.put(0xD000 + 256 * (2 + sp % 4) + 17, 0x40 if sp == 14 else 0, 0xA0 + j % 4)
                s.put(0xC990, 0x40 if sp == 14 else 0)
            elif sp == 14:
                s.put(0xC6E9, 0x3C, x, y, 0x3C, x, y)           # (chests of the world: 13 places behind the monsters)
        s.put(0xC937, *[20 if i == sp else 0 for i in range(26)])
        if n == 2:                                              # Cast Spell is the second command
            s.keys("A-BDB--", 16)
        else:
            menu(s, 2, 0)
            s.keys("B--", 20)                                   # the first hero casts
        s.keys("B----", 20)
        s.keys({0: "DB", 2: "DDB", 17: "DDDB", 6: "D" * (1 + j % 8) + "B", 4: "D" * (j % 4) + "B-RB"}.get(sp, "RB" if j % 2 else "B"), 24)
        s.f += 90
        s.random(100, "BUDLRB", (16, 26))
        s.keys("AAA", 20)
    return s


def use(rom, n):
    """Use: the equipment (torch, gem, key, sextant) and the items, in the world / a town / a dungeon / the Abyss"""
    s = Run(550 + n)
    w = rom.world()
    x, y, k = (0x52, 0x6C, "-") if n == 0 else beside(w, *PLACE_XY[7]) if n == 1 else beside(w, *DUNGEON_XY[2])
    s.party(8, x, y)
    s.key(k if k != "-" else "A", gap=200)
    if n == 3:
        s.put(0xC9A0, 0x19)
    for r in range(3):
        for sub in range(12):
            heal(s)
            s.put(0xC913, 40, 40, 40, 5)
            s.put(0xC951, 0xFF, 0xFF)
            s.put(0xC955, 0xFF, 0x0F)
            if n >= 2:
                s.put(0xC95B, 0xFF)
                s.put(0xC970, (sub + r) % 8)
                if n == 3:                                      # an altar under the party, for the stones
                    px, py = 1, 1
                    s.put(0xC953, px, py)
                    s.put(0xD000 + 256 * ((sub + r) % 8) + 16 * py + px, 0xB0)
            menu(s, 4, 0 if sub < 4 else 1)
            s.keys("D" * (sub if sub < 4 else sub - 4) + "B-", 16)
            s.keys(s.r.choice(["B", "UB", "RB", "DB", "DDB", "DDDDB"]) + "-B-", 18)
            s.random(150, "BBUDLR", (14, 24))
            s.keys("AAA", 16)
    return s


def chests(rom, n):
    """Get Chest with every trap (a chest put under the party in a town / a dungeon), attacks on townspeople, Jimmy"""
    s = Run(570 + n)
    w = rom.world()
    x, y, k = beside(w, *(PLACE_XY[5] if n == 0 else DUNGEON_XY[3]))
    s.party(8, x, y)
    s.key(k, gap=200)
    for r in range(26):
        heal(s)
        if n == 0:
            px, py = 2 + r % 5, 15
            s.put(0xC953, px, py)
            s.put(0xC985, px, py)
            s.put(0xD000 + 2 * (32 * py + px), 0x3C, 0)
            if r % 3 == 2:                                      # somebody to attack, right beside
                s.put(0xC651 + 8 * 3, 0x50, px + 1, py, 0x50, px + 1, py)
                menu(s, 1)
                s.keys("R-B-", 20)
                s.random(400, "BBBURDL", (14, 24))
                s.put(0xC600, 0x10)
                s.put(0xC953, x, y)
                s.put(0xC9A0, 0)
                s.f += 170
                s.key(k, gap=200)
                continue
        else:
            s.put(0xC95B, 0xFF)
            s.put(0xC970, 1)
            s.put(0xC953, 5, 5)
            s.put(0xD000 + 256 + 16 * 5 + 5, 0x40)
        menu(s, 3)
        s.keys("D" * (r % 8) + "B-", 14)
        s.random(140, "BBA", (16, 24))
    return s


MANTRA = ("ahm", "mu", "ra", "beh", "cah", "summ", "om", "lum")


def shrine(rom, n):
    """meditate as it should be (the shrine's virtue, three cycles, its mantra; the virtue at 99 = an eighth is reached), then
    with a lower virtue (a hint), then random keys"""
    s = Run(600 + n)
    gate = (rom.b(1, 0x7CA3 + 8), rom.b(1, 0x7CA3 + 9))         # Spirituality: through the moongate when both moons are full
    x, y, k = beside(rom.world(), *(gate if n == 6 else SHRINE_XY[n]))
    s.party(8, x, y)

    def enter():
        if n == 6:
            s.keys("--", 30)
            for i in range(12):                                 # the gate wide open ($C98C), whenever the step is taken
                s.poke += [(s.f + i, a, v) for a, v in ((0xC95D, 4), (0xC95F, 4), (0xC98C, 0x43), (0xC98D, gate[0]), (0xC98E, gate[1]))]
        s.key(k, gap=200)
    for i, level in enumerate((99, 40)):
        s.put(0xC90B, *([level] * 8))
        s.put(0xC951, 0xFF, 0xFF, x, y, 0xFF, 0xFF)             # stones, runes
        s.put(0xC8FD, 0, 0x10 + 8 * i)                          # moves: the last meditation is long ago
        enter()
        s.keys("D" * n + "B---", 40)
        s.keys("D" * (3 - i) + "B---", 40)                      # cycles
        for _ in range(3 - i):
            s.f += 520                                          # the dots of one cycle
            spell(s, MANTRA[n])
        s.keys("B---" * 10, 40)
        s.warp_world(x, y)
    enter()
    s.random(2400, "BBBUDLRB", (16, 40))
    s.warp_world(x, y)
    enter()
    s.random(1800, "BBUDLRBA", (16, 40))
    return s


def search(rom, n):
    s = Run(700 + n)
    w = rom.world()
    s.party(8, 0x52, 0x6C)
    a = (0x8C76, 0x8C07)[n]
    rows = []
    while rom.b(2, a) != 0xFF:
        rows.append((rom.b(2, a), rom.b(2, a + 1), rom.b(2, a + 2)))
        a += 5
    for place, x, y in rows:
        if place == 0:
            s.warp_world(x, y)
            s.put(0xC955, 0, 0)
            s.put(0xC95D, 0)
            s.put(0xC95F, 0)
        elif 2 <= place < 18:
            ex, ey, k = beside(w, *PLACE_XY[place - 2])
            s.warp_world(ex, ey)
            s.key(k, gap=160)
            s.put(0xC953, x, y)
            s.put(0xC985, x, y)
            s.f += 20
        else:
            continue
        menu(s, 6)
        s.f += 60
        s.random(200, "BBUDA", (16, 26))
    return s


def menus(rom, n):
    s = Run(800)
    s.party(8, 0x52, 0x6C)
    for _ in range(14):
        s.random(500, "BBBBDDDUUURLA", (14, 24))
        s.keys("AAAA", 16)
    s.keys("P-P-", 60)
    s.random(1200, "BBDDUUA", (14, 24))
    return s


def title(rom, n):
    s = Run(900)
    s.f = 1200
    for k in "A-A--BBBLUB-B-":
        s.keys(k, 60)
    s.random(4200, "BBBBBUDLR", (40, 60))
    s.random(3000)
    return s


def end(rom, n):
    """the chamber of the Codex: the word of passage and the eleven questions, each wrong once, then the ending"""
    s = Run(950)
    s.party(8, 0xE9, 0xEA)
    s.put(0xC953, 1, 1)
    s.put(0xC970, 7)
    s.put(0xC9A0, 0x19)
    s.put(0xC90B, *([0] * 8))
    s.put(0xC600, 0x18)
    s.f += 220
    s.keys("B--B--", 40)                                        # "There is a sudden darkness ...", "You use your Key ..."
    for i, word in enumerate("veramocor honesty compassion valor justice sacrifice honor spirituality humility truth love courage "
                             "infinity".split()):
        if i % 4 == 0:
            spell(s, "X")
            s.keys("--B--", 40)                                 # "Thy thoughts are not pure. I ask again."
        spell(s, word)
        s.f += 400 if i == 8 else 0                             # (the circle is drawn slowly)
        s.keys("---B---" if i in (0, 8, 11) else "-----", 40)   # "Passage is granted.", "Thou art well versed ..." wait
    s.keys("B-" * 60, 50)
    s.random(1500, "BBBUDLR", (16, 40))
    return s


def finds(rom, n):
    """Search in the dungeons: the magical balls, the five fountains, the altars with the stones"""
    s = Run(1000 + n)
    x, y, k = beside(rom.world(), *DUNGEON_XY[1])
    s.party(8, x, y)
    s.key(k, gap=200)
    for r, t in enumerate([0x70, 0x90, 0x91, 0x92, 0x93, 0x94, 0x70, 0x90] + [0xB0] * 8 + [0x70, 0x91, 0x92, 0x93]):
        heal(s, 300)
        lv = 1 + r % 7
        s.put(0xC95B, 0xFF)
        s.put(0xC9A0, 0x12 + r % 8)                             # every dungeon has another stone
        s.put(0xC970, lv)
        s.put(0xD000 + 256 * lv + 16 * 5 + 5, t)
        s.put(0xD000 + 256 * lv + 16 * 6 + 5, 0)
        s.put(0xC953, 5, 6)
        s.key("A", gap=60)
        s.key("U", gap=70)                                      # onto it
        menu(s, 6)
        s.keys("-" + "D" * (r % 8) + "B--", 20)                 # who
        s.keys("BB-A-A", 30)
    return s


def ride(rom, n):
    """a horse, a ship and a balloon put under the party: Mount / Board, ride, turn, fire, leave them"""
    s = Run(1050 + n)
    s.party(8, 0x52, 0x6C)
    for r, (tile, x, y) in enumerate([(0x14, 0x52, 0x6C), (0x10, 0x60, 0x90), (0x15, 0x58, 0x60), (0x12, 0x60, 0x90), (0x18, 0x52, 0x6C),
                                      (0x11, 0x60, 0x90), (0x13, 0x60, 0x90)]):
        s.put(0xC959, 0x1F, 0x8A)
        s.warp_world(x, y)
        s.put(0xC651 + 8 * 8, tile, x, y, tile, x, y, 0, 0)
        s.key("A", gap=50)
        s.key("B", gap=70)                                      # "Mount horse!"
        s.random(300, "UDLR", (14, 26))
        for d in "UDLR":                                        # a ship's cannons, a rider's attack
            menu(s, 1)
            s.keys(d + "-", 30)
        s.random(200, "UDLR", (14, 26))
        s.key("A", gap=70)                                      # leaves it
        s.random(120, "UDLR", (14, 26))
    return s


def saves(rom, n):
    """Camp, Save into all three slots, then the title and "Journey onward" with each of them"""
    s = Run(1100 + n)
    s.party(8, 0x52, 0x6C)
    for i in range(3):
        s.put(0xC953, 0x52 + i, 0x6C)
        s.word(0xC909, 1000 * (i + 1))
        s.keys("AAA-", 24)
        menu(s, 7, 3)
        s.keys("--" + ("D-" if i else "") + "B----B--AA-", 30)  # (the list starts on the slot used last)
    for i in range(3):
        s.put(0xC600, 1)                                        # the title screens
        s.f += 260
        s.keys("A--B----B---", 60)                              # Journey Onward
        s.keys(("D-" if i else "") + "B------", 40)
        s.random(400, "UDLR", (14, 26))
    return s


def recipes(rom, n):
    """the two secret recipes, which the menu's page SPELLS shows only then (u4_book.c): 0: Mentorian (Cove) tells that of Gate,
    1: Nigel (the Lycaeum) that of Resurrect, once the party has heard of the spell ($C516); 2: Gate mixed, then a wrong mixture"""
    s = Run(1300 + n)
    if n == 2:
        s.party(8, 0x52, 0x6C)
    else:
        x, y, k = beside(rom.world(), *PLACE_XY[(15, 1)[n]])
        s.party(8, x, y)
    s.f = WARP
    s.put(0xC93D, 0)                                            # none of Gate, none of Resurrect
    s.put(0xC948, 0)
    s.put(0xC516, 1)
    s.f = READY
    if n == 2:
        for keys in ("D" * 6 + "-B---B-DDDDD-B-DD-B-D-B---U-B", "B---B-" + "D" * 8 + "-B---U-B"):
            menu(s, 2, 1)
            s.f += 40
            s.keys(keys, 24)                                    # the spell, its reagents, the end of the list, how many
            s.f += 300
        return s
    s.key(k, gap=140)
    slot, x, y = ((27, 3, 8), (6, 29, 29))[n]
    stand(s, x - 1, y)
    s.put(0xC651 + 8 * slot + 1, x, y)
    s.put(0xC651 + 8 * slot + 4, x, y)
    s.f += 12
    s.keys("BBRB---B--", 24)                                    # Talk, East; his name
    s.keys("DDDB---B--", 24)                                    # JOB
    s.keys("DDDDB---B----B----DB----B----", 24)                 # the first topic, his question: "no"
    s.keys("DB-----B--", 24)                                    # the second topic: the recipe
    s.f += 200
    return s


def join(rom, n):
    """alone through seven towns (class c lives in town c + 4, person 1): the companion says no (virtue, then level too low), then joins"""
    s = Run(1400)
    world = rom.world()
    s.party(1, 0x52, 0x6C)
    for c in range(1, 8):
        ppl, m = rom.town(c + 4)
        i = next(i for i, p in enumerate(ppl) if p[7] == 1)
        ox, oy = ppl[i][1:3]
        px, py, key = next_to(m, ox, oy)
        x, y, k = beside(world, *PLACE_XY[c + 4])
        s.warp_world(x, y)
        s.key(k, gap=200)
        for virtue, level in ((20, 8), (60, 1), (60, 8)):
            s.put(0xC90B + c, virtue)
            s.put(PARTY + 10, level)
            stand(s, px, py)
            s.put(0xC651 + 8 * i + 1, ox, oy)
            s.put(0xC651 + 8 * i + 4, ox, oy)
            s.f += 12
            s.keys("BB" + key + "B---B--", 24)                  # Talk; the name
            s.keys("DDDDDB----B--AAA--", 24)                    # JOIN
    return s


def gates(rom, n):
    """through every moongate, open, to another phase's place; both moons full: the Shrine of Spirituality; one that only opens"""
    s = Run(1350)
    world = rom.world()
    s.party(8, 0x52, 0x6C)
    for a, b, step in [(a, (3 * a + 1) & 7, 10) for a in range(8)] + [(4, 4, 10), (0, 3, 1)]:
        x, y, k = beside(world, rom.b(0, 0x7CA3 + 2 * a), rom.b(0, 0x7CA4 + 2 * a))
        s.warp_world(x, y)
        s.put(0xC95E, a << 5 | step)                            # the counters of the two moons: phase and step
        s.put(0xC960, b << 5 | 2)
        s.f += 50
        s.key(k, gap=310)
    return s


def sound(rom, n):
    """the hidden sound test: every number, songs and effects"""
    s = Run(1150)
    s.f = 700
    s.put(0xC600, 9)
    s.f += 200
    for i in range(9):
        s.keys("D-B---", 34)                                    # the songs
    s.keys("D-", 34)
    for i in range(48):
        s.keys("B--R-", 24)                                     # "S.E. 01" and up: left / right change the number
    s.keys("U" * 10 + "B---", 20)                               # (exit)
    return s


SCEN = {}
for i in range(16):
    SCEN["town_%d" % i] = (town, i)
for i in range(8):
    SCEN["dungeon_%d" % i] = (dungeon, i)
    SCEN["battle_%d" % i] = (battle, i)
    SCEN["shrine_%d" % i] = (shrine, i)
for i in range(4):
    SCEN["world_%d" % i] = (world, i)
for i in range(3):
    SCEN["spells_%d" % i] = (spells, i)
    SCEN["castle_%d" % i] = (castle, i)
for i in range(4):
    SCEN["use_%d" % i] = (use, i)
for i in range(2):
    SCEN["search_%d" % i] = (search, i)
    SCEN["chests_%d" % i] = (chests, i)
for i in range(3):
    SCEN["recipes_%d" % i] = (recipes, i)
SCEN["gates"] = (gates, 0)
SCEN["join"] = (join, 0)
SCEN["finds"] = (finds, 0)
SCEN["ride"] = (ride, 0)
SCEN["saves"] = (saves, 0)
SCEN["sound"] = (sound, 0)
SCEN["menus"] = (menus, 0)
SCEN["title"] = (title, 0)
SCEN["end"] = (end, 0)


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
