#!/usr/bin/env python3
"""Wonder Boy III test scenarios: press + poke files that put the hero into every room and through every door.

  python -I Tools/sms/wb3_scenario.py "<ROM>" list                    the scenario names
  python -I Tools/sms/wb3_scenario.py "<ROM>" <name> <out-prefix>     writes <out-prefix>.press.txt / .poke.txt, prints the frames

Used by Tools/sms/wb3_suite.sh (lockstep, compare). A scenario starts a new game, writes the state a player would have later
(form, equipment, hearts, gold) and sends the hero to a room: the room's list of exits ($CF5E) is replaced by one in free RAM that
covers the whole room and leads to an entry record of ours, so the game itself changes the room at the next frame. The
rooms, exits and positions are read from the ROM (format: Docs/notes/wonder-boy-3.md "Rooms").
The point is code coverage with the same input for two builds, not a sensible game: odd states are fine.

Scenarios: rooms_<0-13> (all 166 rooms, walking, jumping, hitting, special weapons, in all forms), doors_<0-9> (every door: shops,
hospital, church, locked doors, chests), dragons_<0-5> (the six dragon fights, won), status (PAUSE: equipment changed, in all forms),
title (CONTINUE, a password typed, a wrong one, NEW GAME), demo (the game plays by itself), over (Game Over with and without
medicine, playing on), prologue (the first castle up to the dragon)."""
import random
import sys

PLAY = 1500                                                     # the new game runs
BUF, REC = 0xDC00, 0xDC10                                       # free RAM: our list of exits, our entry record
EDGE = (0, 22, 23, 24, 25)


class Rom:
    def __init__(self, path):
        self.d = open(path, "rb").read()

    def b(self, a, bank=4):
        return self.d[bank * 0x4000 + (a & 0x3FFF)]

    def w(self, a, bank=4):
        return self.b(a, bank) | self.b(a + 1, bank) << 8

    def exits(self, room):
        """[(x, y, width, height, type, word)] of a room; the hero is at one when x <= his x <= x + width, y - height <= his y <= y"""
        p, out = self.w(room), []
        while self.b(p) != 0xFF and len(out) < 64:
            out.append((self.b(p) * 8, self.b(p + 1), self.b(p + 2) * 8, self.b(p + 3), self.b(p + 4), self.w(p + 5)))
            p += 7
        return out

    def screen(self, n):
        """its 16 x 11 blocks, row by row (packed in bank 5: Docs/notes/wonder-boy-3.md "Rooms")"""
        p, out = self.w(0x8000 + 2 * n, 5), []
        while len(out) < 176:
            c, k = self.b(p, 5), 1
            p += 1
            if c >= 0xE3:
                k = c - 0xE0
                if c == 0xFF:
                    k = self.b(p, 5)
                    p += 1
                    if k == 0xFF:
                        break
                c = self.b(p, 5)
                p += 1
            out += [c] * k
        return (out + [0] * 176)[:176]

    def floor(self, room, x):
        """his y on the lowest floor at x (blocks below $10 are solid: `call $141F ; cp $10`). Inside the ground the game pushes him
        to the side, at an entrance out of the world"""
        s, c = self.screen(self.b(room + 10 + x // 256)), x // 16 % 16
        rows = [r for r in range(2, 11) if s[16 * r + c] < 0x10 <= min(s[16 * r - 16 + c], s[16 * r - 32 + c])]
        return 16 * max(rows) + 16 if rows else 0xB0

    def gap(self, room, x0, x1, y):
        """an x between x0 and x1 where nothing solid is, coming in from above or below at y"""
        rows = (0, 1) if y <= 0x20 else (9, 10) if y >= 0xC0 else (y // 16 - 2, y // 16 - 3)
        for x in range(x0 + 8, min(x1, 256 * sum(self.b(room + 10 + i) != 0xFF for i in range(6))), 16):
            s = self.screen(self.b(room + 10 + x // 256))
            if all(s[16 * r + x // 16 % 16] >= 0x10 for r in rows):
                return x
        return x0 + 8

    def enemies(self):
        """{kind: [(room, x, y)]} (the room's third word: kind, x / 8, y, a byte; bit 7 = no place, which pictures the room needs; $FF)"""
        out = {}
        for room in self.rooms():
            p = self.w(room + 4)
            while self.b(p) != 0xFF:
                if self.b(p) < 0x80:
                    out.setdefault(self.b(p), []).append((room, self.b(p + 1) * 8, self.b(p + 2)))
                    p += 3
                p += 1
        return out

    def rooms(self):
        """{room record: [a position to enter it at]} of all rooms one can reach"""
        ok = lambda r: 0x8000 <= r < 0x8C90 and (r - 0x8000) % 18 == 0
        seen, todo = {}, [(0x8000, 32, 128), (0x80B4, 0x5D0, 0xB0)]
        while todo:
            room, x, y = todo.pop()
            new = room not in seen
            seen.setdefault(room, [])
            if (x, y) not in seen[room]:
                seen[room].append((x, y))
            if not new:
                continue
            for ex in self.exits(room):
                e = ex[5]
                if 0x8000 <= e < 0xC000 and ok(self.w(e + 4)):
                    nx, ny, to = self.b(e), self.b(e + 1), self.w(e + 4)
                    nx = nx * 8 if nx != 0xFF else ex[0] if ex[3] > 16 else self.gap(to, ex[0], ex[0] + ex[2], ny)
                    todo.append((to, nx, self.floor(to, nx) if ny == 0xFF else ny))
        return dict(sorted(seen.items()))


class Run:
    def __init__(self, seed):
        self.press, self.poke, self.f = [], [], 0
        self.r = random.Random(seed)

    def key(self, k, hold=5, gap=24):
        self.press += [(self.f, k), (self.f + hold, "")]
        self.f += gap

    def put(self, a, *vals):
        self.poke += [(self.f, a + i, v & 255) for i, v in enumerate(vals)]

    def word(self, a, v):
        self.put(a, v & 255, v >> 8)

    def new_game(self):
        for f, k in ((250, "B"), (400, "D"), (450, "B")):
            self.f = f
            self.key(k)
        self.f = PLAY

    def hero(self, form, gear=0):
        """the state of a player on the way: form 0-5, some or all equipment, 6 hearts"""
        self.put(0xC24F, form)
        self.put(0xC260, 0x83)                                  # standing, no shot in the air (the game never changes the form in a move)
        self.put(0xC2C0, 0)
        self.put(0xC300, 0)
        self.put(0xCF88, 0)                                     # (the prologue is over; after Game Over the game goes on)
        self.put(0xCF8A, 1)
        for k in range(3):                                      # swords, shields, armors: one worn; owned: all, two or half
            worn = (gear + k) % 10
            self.put(0xCF20 + 10 * k, *[0x81 if i == worn else (1, i == 1, self.r.random() < 0.5)[gear % 3] for i in range(10)])
        self.put(0xCF3E, 30, 30, 30, 5, 30)                     # special weapons, one of them chosen
        self.put(0xCF69, 0x30 + gear % 5)
        self.put(0xCF48, 99, 0x83, 3)                           # charm stones, key and stone, medicine
        self.word(0xCF52, 78 * 16)
        self.put(0xCF54, 78)
        self.put(0xCF55, 0, 0, 0, 0, 5, 0)                      # 50000 gold

    def go(self, room, x, y, hover=False):
        """into a room: the exit list that covers everything (type 0 = at once), our entry record. hover: he does not fall while the room comes up"""
        self.put(REC, (x // 8) & 255, y, 0, 0xFA if y >= 0xD0 else 0, room & 255, room >> 8)      # (standing, from below: jumping; with $80, $80 = "as fast as he was" he can fly out of the world)
        self.put(BUF, 0, 0xFF, 0xFF, 0xFF, 0, REC & 255, REC >> 8, 0xFF)
        self.word(0xCF5E, BUF)
        if hover:                                               # (a step = two pictures: his speed down is taken away in each)
            self.poke += [(self.f + k, a, 0) for k in range(4, 170, 2) for a in (0xC24A, 0xC24B)]
        self.f += 170                                           # (fades out and in)

    def door(self, x, y):
        """UP at a door until it opens (ten steps of the game); held in place: one door hangs in the air, and at others he is pushed away"""
        self.key("U", 50, 0)
        self.put(0xC260, 0x83)
        for _ in range(11):
            self.word(0xC243, x)
            self.put(0xC246, y)
            self.put(0xC248, 0, 0, 0, 0)
            self.alone()
            self.f += 2
        self.f += 128

    def alone(self):
        """no enemies for a moment: all objects but the hero and his shots are taken away"""
        for i in range(17):
            self.put(0xC340 + 64 * i, 0)

    def play(self, frames):
        """walk, jump, hit, special weapon (down + 2), climb"""
        end = self.f + frames
        while self.f < end:
            k = self.r.choice(("R", "R", "L", "RB", "LB", "RA", "LA", "A", "B", "DB", "U", "D", "RAB", "UB"))
            self.key(k, self.r.randint(4, 30), self.r.randint(12, 34))

    def write(self, prefix):
        self.press.sort(key=lambda e: e[0])
        with open(prefix + ".press.txt", "w", newline="\n") as f:
            f.write("0:\n" + "".join("%d:%s\n" % e for e in self.press))
        with open(prefix + ".poke.txt", "w", newline="\n") as f:
            f.write("".join("%d:%04X=%02X\n" % e for e in sorted(self.poke, key=lambda e: e[0])))
        return self.f + 60


def rooms(rom, n):
    """twelve rooms, the hero's form changes from room to room"""
    s = Run(100 + n)
    s.new_game()
    for i, (room, at) in enumerate(list(rom.rooms().items())[12 * n:12 * n + 12]):
        x, y = at[(n + i) % len(at)]
        s.hero((n + i) % 6, n + i)
        s.go(room, x, y)
        s.play(330)
    return s


def doors(rom, n):
    """every exit that is no edge: stand there and press up; then buttons (shops, church, chests); 21 a scenario. Without the dragons'
    doors (15): out of their rooms no jump leads (dragons())"""
    s = Run(300 + n)
    s.new_game()
    rooms = rom.rooms()
    every = [(room, ex) for room in rooms for ex in rom.exits(room) if ex[4] & 31 not in EDGE + (6, 7, 15)]
    for i, (room, ex) in enumerate(every[21 * n:21 * n + 21]):
        x, y = ex[0] + min(ex[2] // 2, 8), ex[1]
        s.hero((n + i) % 6, n + i)
        if ex[4] & 31 == 16:                                    # a chest ($608F): 1-7 a heart for one who has as many, 8 the key, 9-11 a sword, the others gold and weapons
            chest = rom.b(ex[5])
            if chest < 8:
                s.word(0xCF52, 13 * 16 * chest)
                s.put(0xCF54, 13 * chest)
            elif chest < 12:
                s.put((0xCF49, 0xCF25, 0xCF26, 0xCF20)[chest - 8], 0)
        s.go(room, x, max(y - 16, 16), hover=True)              # (his y is 16 above the ground, inside the exit; some doors hang in the air: he would fall out of the room)
        if ex[4] & 31 in (9, 10):                               # a hidden door: it is there once a certain block is broken
            s.put(0xD000, 1)
        s.door(x, max(y - 8, 16))
        end = s.f + 400
        for k in ("L", "RB", "R", "LB", "L", "R") if ex[4] & 31 == 16 else ():     # a chest: what is in it flies out, he has to touch it
            s.key(k, 34, 40)
        while s.f < end:
            s.key(s.r.choice("BBBBUDLRA"), 5, s.r.randint(14, 30))
        for k in "ABAB" if ex[4] & 31 in (2, 3, 5, 10, 12) else "":        # (out of the shop)
            s.key(k, 5, 50)
        near = {room, rom.w(ex[5] + 4) if ex[5] >= 0x8000 else 0} & rooms.keys()
        if any(e[4] & 31 == 17 for r in near for e in rom.exits(r)):       # he may have stepped on the place that changes his form: until that is over no jump works
            s.f += 300
    return s


def enemies(rom, n):
    """every kind of enemy at two of its places: it acts, he fights, then its hit points are gone"""
    s = Run(700 + n)
    s.new_game()
    every = [(kind, e) for kind, places in sorted(rom.enemies().items()) for e in (places[0], places[-1])]
    for i, (kind, (room, x, y)) in enumerate(every[12 * n:12 * n + 12]):
        x = max(x - 72, 24)
        s.hero((n + i) % 6, n + i)
        s.go(room, x, rom.floor(room, x))
        s.play(260)
        for k in range(17):
            s.word(0xC340 + 64 * k + 0x1C, 1)
        s.play(200)
    return s


PASSWORDS = ("WE5T0NE", "3YGUPYWZE7ZPEW", "W9FD8EZZE7AUUF", "W1Z5R6W7E7KN9D", "TNJP9NXZE6JL1B")       # the game's own one; four its church gave for four states


def title(rom, n):
    """CONTINUE with a password: first a wrong one, then the right one, then on in the game"""
    s = Run(500 + n)
    s.f = 250
    s.key("B", gap=150)                                         # CONTINUE / NEW GAME
    s.key("B", gap=200)                                         # CONTINUE: the password
    s.key("L", gap=40)                                          # END: a wrong one
    s.key("B", gap=80)
    s.key("R", gap=40)
    for want in PASSWORDS[n]:
        steps = "0123456789ABCDEFGHJKLMNPRTUVWXYZ".index(want)
        for _ in range(min(steps, 32 - steps)):
            s.key("U" if steps <= 16 else "D", 4, 14)
        s.key("R", 4, 20)
    for _ in range(14 - len(PASSWORDS[n])):                     # to END
        s.key("R", 4, 16)
    s.f += 20
    s.key("B", gap=400)
    s.play(1500)
    return s


def demo(rom, n):
    s = Run(510)
    s.f = 9000                                                  # nobody touches anything
    return s


def dragons(rom, n, fight=False):
    """to the door of dragon n, a fight, his last hit points taken away, what comes after it: the curse (0, as in the prologue), the ending (5).
    fight: only that, but long (each dragon has moves it seldom makes)"""
    s = Run(540 + n)
    s.new_game()
    room, ex = [(room, ex) for room in rom.rooms() for ex in rom.exits(room) if ex[4] & 31 == 15][n]
    s.hero(n, n)
    s.put(0xCF5B, 0)                                            # (no dragon beaten yet)
    if n == 0:
        s.put(0xCF88, 1)
    s.go(room, ex[0] + 8, ex[1] - 16)
    end = s.f + 24
    for s.f in range(end - 124, end, 6):                        # (nobody may push him away from the door)
        s.alone()
    s.f = end
    s.key("U", 60, 420)
    for k in range(56 if fight else 0):
        s.word(0xCF52, 78 * 16)
        s.play(105)
    if fight:
        return s
    for k in range(5):
        s.word(0xCF52, 78 * 16)
        s.put(0xCF69, 0x30 + k)
        s.play(420)
    for k in range(6):
        s.word(0xCF52, 78 * 16)
        s.word(0xD16A, 0x10)                                    # the dragon's hit points
        s.play(400)
    s.play(1500)
    if n == 0:                                                  # out of the falling castle: to the right, back to the door there; over the roof to the left
        for way in "RRRLL":
            for _ in range(36):
                s.word(0xCF52, 78 * 16)
                s.key(way, 50, 50)
                s.key(way + "B", 20, 30)
            for _ in range(8 if way == "R" else 0):
                s.key("L", 10, 16)
                s.key("U", 50, 80)
        s.f += 300
    elif n == 5:                                                # the ending with everybody in it
        s.f += 12500
    return s


def status(rom, n):
    s = Run(560)
    s.new_game()
    for form in range(6):
        s.hero(form, 3 * form)
        s.go(0x80B4, 300, 176)
        s.key("P", 5, 120)
        for _ in range(22):
            s.key(s.r.choice("UDUDLRBBA"), 5, 22)
        s.key("P", 5, 160)
        s.play(300)
        for item in range(0x30, 0x35):                          # every special weapon
            s.put(0xCF69, item)
            s.key("DB", 8, 60)
    return s


def over(rom, n):
    """a deadly hit with medicine, then without: Game Over; the game goes on in the town"""
    s = Run(520)
    s.new_game()
    for form, medicine in ((1, 1), (1, 0), (4, 0)):
        s.hero(form, 3)
        s.go(0x80D8, 300, 100)
        s.put(0xCF4A, medicine)
        s.word(0xCF52, 16)
        s.play(300)
        s.word(0xCF52, 1)
        s.word(0xC262, 0x0400)                                  # a hit: state 0, the damage
        s.put(0xC260, 0)
        s.f += 500
        for _ in range(16):
            s.key("B", 5, 70)
        s.play(600)
    return s


def prologue(rom, n):
    """the first castle to the right, up to the dragon"""
    s = Run(530)
    s.new_game()
    for i in range(5):
        s.go(0x8000 + 18 * i, 40, 128)
        s.play(700)
    return s


SCEN = {}
for i in range(14):
    SCEN["rooms_%d" % i] = (rooms, i)
for i in range(10):
    SCEN["doors_%d" % i] = (doors, i)
for i in range(12):
    SCEN["enemies_%d" % i] = (enemies, i)
for i in range(6):
    SCEN["dragons_%d" % i] = (dragons, i)
for i in range(1, 6):
    SCEN["fights_%d" % i] = (lambda rom, n: dragons(rom, n, True), i)
SCEN["status"] = (status, 0)
for i in range(5):
    SCEN["title_%d" % i] = (title, i)
SCEN["demo"] = (demo, 0)
SCEN["over"] = (over, 0)
SCEN["prologue"] = (prologue, 0)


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
