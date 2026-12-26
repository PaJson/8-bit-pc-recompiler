#!/usr/bin/env python3
"""Ys test scenarios: press + poke files that take the hero through every exit, house and boss fight.

  python -I Tools/sms/ys_scenario.py "<ROM>" list                    the scenario names
  python -I Tools/sms/ys_scenario.py "<ROM>" <name> <out-prefix>     writes <out-prefix>.press.txt / .poke.txt, prints the frames

Used by Tools/sms/ys_suite.sh (lockstep, compare). A scenario starts a new game, writes the state a player would have later (level,
equipment, items, what has happened) and then puts the hero on a place that does something: map number, scroll and hero
position are written and the game's state $C01F is set to $0E ("he stepped on an exit"), so the game itself looks the place up in the
map's list ($4ABF) and runs its routine. Maps, places and routines are read from the ROM (Docs/notes/ys.md "Maps and exits").
The point is code coverage with the same input for two builds, not a sensible game: odd states are fine.

Scenarios: exits_<0-9> (every exit, chest and door of all 41 maps, with everything done and owned, walking on), fresh_<0-9> (the same
as a new player: locked doors, "you have nothing for this"), maps_<0-7> (a longer walk with fights on every map, levels gained), houses_<0-7> (shops, healer,
the people in the houses, buying and selling), market (its bug), talk_<0-1> (every message), boss_<1-7> (each fight, won), lost_<1-7> (and lost), status (the menus: equipment changed,
books, saved to all slots and loaded), items (potion, wing, mirror, hammer, all rings), over (Game Over, on from a save), sounds (every song and effect), title (the whole
opening, twice), ending."""
import random
import sys

NEW, PLAY = 1200, 1320                                          # button at the title, the new game runs
STEP = 440                                                      # frames an exit gets (texts; it may load another map: up to 170)
MAPS, PAIRS = 41, 0x4ABF


class Rom:
    def __init__(self, path):
        self.d = open(path, "rb").read()

    def w(self, a):                                             # banks 0 and 1 are fixed
        return self.d[a] | self.d[a + 1] << 8

    def places(self):
        """[(map, place)]: every place of every map that does something. A map has a list of places (place = row * 64 + column, blocks
        of 16 pixels) and behind it a table with a routine for each; the maps 22-40 (the tower) share one list."""
        p = [(self.w(PAIRS + 4 * m), self.w(PAIRS + 2 + 4 * m)) for m in range(MAPS)]
        out = []
        for m, (lst, _tab) in enumerate(p):
            n = (min(t for i, t in p if i == lst) - lst) // 2
            out += [(m, self.w(lst + 2 * i)) for i in range(n)]
        return out

    def rows(self, m):
        """how many rows of 64 blocks a map has (its length; packed: n + a byte n times, $80 + n = n bytes, 0 = end)"""
        r = self.w(0x2533 + 2 * m)
        p, n = self.d[r + 3] * 0x4000 + (self.w(r + 4) & 0x3FFF), 0
        while self.d[p]:
            c = self.d[p]
            n += c & 0x7F
            p += 1 + (c & 0x7F if c & 0x80 else 1)
        return n // 64


class Run:
    place = None                                                # where the last jump went

    def __init__(self, seed, rom):
        self.press, self.poke, self.f, self.rom = [], [], 0, rom
        self.r = random.Random(seed)

    def key(self, k, hold=5, gap=24):
        self.press += [(self.f, k), (self.f + hold, "")]
        self.f += gap

    def put(self, a, *vals):
        self.poke += [(self.f, a + i, v & 255) for i, v in enumerate(vals)]

    def word(self, a, v):
        self.put(a, v & 255, v >> 8)

    def new_game(self):
        self.f = NEW
        self.key("B")
        self.f = PLAY

    def hero(self, level=8, own=True, worn=0):
        """a player on the way: level, everything owned (one of each worn) or nothing, gold"""
        self.put(0xC1A0, level)
        self.put(0xC222, 200)
        self.put(0xC22A, 250)
        self.put(0xC223, 150)
        self.put(0xC224, 120)
        self.word(0xC225, 60000 if own else 30)
        for base in (0xC1A4, 0xC1AA, 0xC1B0):                   # swords, shields, armors: bit 0 owned, bit 7 worn
            self.put(base, *[(0x81 if i == worn % 5 else 1) if own else 0 for i in range(5)])
        self.put(0xC1B6, *[1 if own else 0 for _ in range(18)])  # potion .. hammer, rings, books
        self.put(0xC1C8, *[0 for _ in range(24)])

    def at(self, m, place):
        """the hero on a place of a map"""
        x, y = place % 64 * 16, place // 64 * 16
        sx, sy = max(0, min(x - 120, 768)) & ~7, max(0, min(y - 80, self.rom.rows(m) * 16 - 160)) & ~7
        self.put(0xC181, m)
        self.word(0xC182, sx)
        self.word(0xC184, sy)
        self.put(0xC210, y - sy + 4, x - sx + 12)

    def load(self, m, place):
        """the map with the hero near a place (state 3). Always before step_on: the list of places belongs to the map in $C181 and
        has no end mark; with another map's blocks loaded the search runs past it and jumps anywhere, in the original, too"""
        start = self.f
        for k in "AABAAA":                                      # (a long text can still wait for button 1, a house for button 2: they write $C01F at their end)
            self.key(k, 4, 66 if k == "B" else 36)
        self.guard(start, self.f)                               # (from the title screen no jump works)
        self.place = m, place
        self.at(m, place)
        self.put(0xC01F, 3)
        self.f += 150
        self.guard(self.f - 150, self.f)

    def step_on(self, m, place, wait=STEP):
        self.at(m, place)
        self.put(0xC01F, 0x0E)
        end = self.f + wait
        self.guard(self.f, end)
        for _ in range(6):                                      # (button 1 ends a text and leaves a house; button 2 would open the menu)
            self.f += 38
            self.key("A", 4, 0)
        self.f += 20
        self.walk(50)
        self.f = end                                            # (time for one more map: he may have walked onto another exit)

    def alive(self, start, end):
        """his life is full again every few pictures (hits cost up to 200)"""
        self.poke += [(f, a, 250) for f in range(start, end, 2) for a in (0xC222, 0xC224)]        # (life, protection)

    def guard(self, start, end):
        """alive; but in the mayor's house, which waits until his life is full, only the protection"""
        if self.place == MAYOR:
            self.poke += [(f, 0xC224, 250) for f in range(start, end, 2)]
        else:
            self.alive(start, end)

    def walk(self, frames, keys=("U", "D", "L", "R", "U", "D", "L", "R", "UL", "DR", "A")):
        end = self.f + frames
        while self.f < end:
            self.key(self.r.choice(keys), self.r.randint(6, 40), self.r.randint(10, 42))

    def write(self, prefix):
        self.press.sort(key=lambda e: e[0])
        with open(prefix + ".press.txt", "w", newline="\n") as f:
            f.write("0:\n" + "".join("%d:%s\n" % e for e in self.press))
        with open(prefix + ".poke.txt", "w", newline="\n") as f:
            f.write("".join("%d:%04X=%02X\n" % e for e in sorted(self.poke, key=lambda e: e[0])))
        return self.f + 60


MAYOR = (2, 0xC8F)


def exits(rom, n, own):
    r = Run((100 if own else 200) + n, rom)
    r.new_game()
    fights = {(m, p) for m, first, last in BOSS_PLACES for p in range(first, last + 1)}
    for i, (m, p) in list(enumerate(rom.places()))[n::10]:
        r.hero(8 if own else 1, own, i)
        if own:
            r.put(0xC1C8, *[r.r.choice((0, 0x80, 1, 0x81)) for _ in range(24)])       # what has happened, any way
        r.load(m, p)
        r.step_on(m, p)
        if (m, p) == (20, 0x189):                               # Dogi has a lot to say
            for _ in range(14):
                r.key("A", 5, 60)
        if (m, p) in fights:                                    # out of a fight no jump leads: he falls, then a new game
            r.f += 300
            r.put(0xC222, 0)
            r.f += 500
            for _ in range(8):
                r.key("B", 5, 75)
    return r


def maps(rom, n):
    """on the maps themselves: one exit that leads there is not needed, state 3 loads the map in $C181"""
    r = Run(300 + n, rom)
    r.new_game()
    first = {}
    for m, p in rom.places():
        first.setdefault(m, p)
    for m in range(n, MAPS, 8):
        r.hero(3 + n % 5, True, m)
        r.put(0xC1B6, *[0x81 if i in (4, 7 + (m + n) % 5) else 1 for i in range(12)])
        r.load(m, first[m])
        start = r.f
        r.walk(1400, ("U", "D", "L", "R", "U", "D", "L", "R", "UL", "UR", "DL", "DR"))
        r.alive(start, r.f)
    return r


def houses(rom, n):
    """the nine kinds of houses ($C119, state 7): texts, yes / no, lists of things to buy and sell"""
    r = Run(400 + n, rom)
    r.new_game()
    for h in range(9):
        r.hero(5, n % 4 != 1, h + n)
        r.put(0xC1C8, *[(0, 0x80, 1, r.r.choice((0, 0, 1, 0x80, 0x81)))[n % 4] for _ in range(24)])
        r.put(0xC1C2, *[r.r.choice((0, 1)) if n else 0 for _ in range(6)])
        if n >= 4:                                              # something to buy: not everything is owned
            r.put(0xC1A4, *[r.r.choice((0, 1)) for _ in range(29)])
        if h == 8 and n >= 4:                                   # Jeba reads the books
            r.put(0xC1C8, 1)
            r.put(0xC1CE, 1)
            r.put(0xC1C2, n & 1, 1, n >> 1 & 1)
            r.put(0xC1D3, 0)
            r.put(0xC1DA, 1)
        for a in (0xC1A3, 0xC1A9, 0xC1AF):                      # something was bought in each shop: the seer talks
            r.put(a, 0x81 if n % 2 == 0 else 0)
        r.put(0xC119, h)
        r.put(0xC01F, 7)
        r.f += 130
        steps = 45 if h in (1, 3, 4, 5, 6, 8) else 14
        for k in range(steps + 9):                              # a text goes on, a list: some entry (the first one = leave)
            if k < steps:
                for _ in range(r.r.choice((0, 1, 1, 2, 3, 4))):
                    r.key("D", 4, 14)
            if h == 1:                                          # never owned: the market's bug (see market) would end the scenario
                r.put(0xC1D6, 0)
                r.put(0xC1B8, 0)
            r.key("B", 5, 44 if k < steps else 75)              # (at the end only the first entries: out of the house)
            if k < steps and r.r.random() < 0.1:
                r.key("A", 5, 40)
            if k < steps and r.r.random() < 0.1:                # thrown out or left: in again
                r.put(0xC119, h)
                r.put(0xC01F, 7)
                r.f += 40
        r.f += 100
        r.put(0xC01F, 4)
        r.f += 130
    return r


def market(rom, n):
    """the bug of the village market where it is harmless: the ring chosen twice although it is owned; two words stay on the stack and
    run as code on leaving (Common/sms/Ys/ys_qol.c ys_left_house; with BUG FIXES they are gone: Tools/sms/test_ini/ys_market.ini).
    n > 0: the mirror n times. That writes over RAM: not comparable, only for ys_test.py"""
    r = Run(440, rom)
    r.new_game()
    r.hero(5)
    r.put(0xC1D6, 1)
    r.put(0xC119, 1)
    r.put(0xC01F, 7)
    r.f += 250
    for keys in ("DDB", *(("DDDB", "B") * n or ("DB", "B") * 2), "B", "B"):         # want to buy, ring / mirror, text, .., buy nothing, leave
        for k in keys:
            r.key(k, 5, 30 if k == "D" else 150)
    r.f += 300
    r.walk(600)
    return r


def talk(rom, n):
    r = Run(500 + n, rom)
    r.new_game()
    r.hero()
    for k in range(n * 32, n * 32 + 32):
        if k > 0x3B:
            break
        r.put(0xC118, k)
        r.put(0xC01F, 8)
        for _ in range(6):
            r.f += 50
            r.key("B", 4, 0)
        r.f += 60
    return r


BOSS_PLACES = ((4, 0x134, 0x13C), (8, 0x104, 0x10C), (18, 0xEB0, 0xEF0), (15, 0x106, 0x107), (17, 0x137, 0x137), (20, 0x83B, 0x83B), (21, 0x5DF, 0x620))
BOSS_AT = {1: (4, 0x0134), 2: (8, 0x0104), 3: (18, 0x0EB0), 4: (15, 0x0106), 5: (17, 0x0137), 6: (20, 0x083B), 7: (21, 0x05DF)}


def boss(rom, n, won):
    r = Run((600 if won else 700) + n, rom)
    r.new_game()
    r.hero(9, True, 3)
    r.put(0xC1CB, 1)                                            # (the second one waits behind a door)
    if n == 7:
        r.put(0xC1A7, 1, 0x81)                                  # only the flame sword hurts him; every hit takes a piece of the floor
    m, p = BOSS_AT[n]
    r.load(m, p)                                                # its map, then the place where the fight begins
    r.at(m, p)
    r.put(0xC01F, 0x0E)
    start = r.f
    r.f += 330
    if n == 7:                                                  # he speaks when you touch him, then it begins
        r.key("U", 90, 100)
        for k in range(14):
            r.key("U" if k < 4 else "B", 5, 45)
    for k in range((24 if n == 7 else 14) if won else 8):
        r.walk(130, ("U", "D", "L", "R", "UL", "UR", "DL", "DR"))
    end = r.f
    if won:
        r.put(0xC252, 1)
        r.walk(400, ("U", "D", "L", "R"))
        r.put(0xC252, 0)
        end = r.f + 60
        r.f += 900
        for k in range(20 if n == 7 else 10):
            r.key("B", 5, 90)
        r.alive(start, end)
    else:
        r.put(0xC222, 1)
        r.walk(400, ("U", "D", "L", "R"))
        r.put(0xC222, 0)
        r.f += 900
    return r


def status(rom, n):
    r = Run(800, rom)
    r.new_game()
    r.hero(6)

    def menu(row):                                              # 0 exit, status, equipment, read book, load data, 5 save data
        r.key("B", 5, 100)
        for _ in range(row):
            r.key("D", 5, 26)
        r.key("B", 5, 150)
    menu(1)
    r.key("B", 5, 100)
    for load in (False, True):                                  # the five slots
        for s in range(1, 6):
            if not load:
                r.put(0xC1A0, s + 1)
            menu(4 if load else 5)
            for _ in range(5):
                r.key("U", 5, 22)
            for _ in range(s):
                r.key("D", 5, 26)
            r.key("B", 5, 260)
            r.key("B", 5, 100)
            r.key("A", 5, 100)
            r.put(0xC01F, 4)                                    # (out of whatever is open)
            r.f += 130
    r.hero(6)
    for _ in range(4):                                          # equipment: the cursor over everything, much of it worn and taken off
        menu(2)
        for _ in range(40):
            r.key(r.r.choice("DDRRLUB"), 5, 22)
        r.key("A", 5, 120)
    for b in range(13):                                         # the books: none, one, .. all; then with some missing
        have = [b > k for k in range(6)] if b < 7 else [r.r.random() < 0.6 for _ in range(5)] + [False]
        r.put(0xC1C2, *[int(k) for k in have])
        for pick in range(1, 2 + sum(have)) if b < 6 else (1, 2, 3):
            menu(3)
            for _ in range(pick):
                r.key("D", 5, 26)
            for _ in range(7):
                r.key("B", 5, 70)
            r.key("A", 5, 60)
            r.put(0xC01F, 4)
            r.f += 130
    return r


def items(rom, n):
    r = Run(900, rom)
    r.new_game()
    for m in (0, 1, 2, 9, 0x1F, 13):
        for i in range(6):                                      # potion, wing, mirror, mask, necklace, hammer: worn, then button 1
            r.hero(4)
            r.put(0xC1E2, 3)
            r.put(0xC1B6, *[0x81 if k == i or k == 7 + i else 1 for k in range(12)])
            r.at(m, 0x0A20 // 64 * 64 % 2048 + 20)
            r.put(0xC01F, 3)
            r.f += 100
            r.put(0xC222, 40)
            r.guard(r.f, r.f + 20)
            r.key("A", 5, 20)
            r.alive(r.f, r.f + 380)
            r.f += 40
            r.walk(120)
            r.key("A", 5, 200)
    return r


def over(rom, n):
    r = Run(910, rom)
    r.new_game()
    r.hero(3)
    r.key("B", 5, 60)                                           # saved, then beaten
    for _ in range(5):
        r.key("D", 5, 24)
    r.key("B", 5, 80)
    r.key("D", 5, 24)
    r.key("B", 5, 250)
    r.key("B", 5, 90)
    r.key("A", 5, 90)
    for again in range(3):
        r.put(0xC222, 0)
        r.put(0xC01F, 0x0F)
        r.f += 700
        if again < 2:
            r.key("B", 5, 120)
            for _ in range(1 + again):
                r.key("D", 5, 24)
            r.key("B", 5, 300)
        else:
            r.f += 1600
            r.key("B", 5, 300)
    return r


def sounds(rom, n):
    """every song and effect (on the PSG: this version of the game has no songs for the FM unit, $DE60 = 1 crashes it)"""
    r = Run(950, rom)
    r.new_game()
    for k in range(0x81, 0xBF):
        r.put(0xDE64, k)
        r.f += 300 if k < 0xA0 else 70
        if k in (0xA3, 0xAB, 0xB4):                             # (effects while a song plays, not only alone)
            r.put(0xDE64, 0x82 + k % 5)
            r.f += 100
    return r


def title(rom, n):
    r = Run(920, rom)
    r.f = 4000
    r.key("A", 5, 1200)
    return r


def ending(rom, n):
    r = Run(930, rom)
    r.new_game()
    r.hero(10)
    r.put(0xC01F, 0x13)
    r.f += 9000
    r.key("B", 5, 300)
    r.key("B", 5, 1500)
    return r


NAMES = {}
for _k in range(10):
    NAMES["exits_%d" % _k] = lambda rom, k=_k: exits(rom, k, True)
    NAMES["fresh_%d" % _k] = lambda rom, k=_k: exits(rom, k, False)
for _k in range(8):
    NAMES["maps_%d" % _k] = lambda rom, k=_k: maps(rom, k)
for _k in range(8):
    NAMES["houses_%d" % _k] = lambda rom, k=_k: houses(rom, k)
for _k in range(2):
    NAMES["talk_%d" % _k] = lambda rom, k=_k: talk(rom, k)
for _k in range(1, 8):
    NAMES["boss_%d" % _k] = lambda rom, k=_k: boss(rom, k, True)
    NAMES["lost_%d" % _k] = lambda rom, k=_k: boss(rom, k, False)
for _n, _f in (("market", market), ("sounds", sounds), ("status", status), ("items", items), ("over", over), ("title", title), ("ending", ending)):
    NAMES[_n] = lambda rom, f=_f: f(rom, 0)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    if sys.argv[2] == "list":
        print("\n".join(NAMES))
        return
    if len(sys.argv) < 4 or sys.argv[2] not in NAMES:
        sys.exit(__doc__)
    print(NAMES[sys.argv[2]](Rom(sys.argv[1])).write(sys.argv[3]))


if __name__ == "__main__":
    main()
