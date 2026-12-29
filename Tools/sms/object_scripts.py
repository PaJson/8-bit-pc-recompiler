#!/usr/bin/env python3
"""Sonic 2 and Sonic Chaos (one engine, by Aspect): the routines that only data names, read from the ROM for game.toml.

  python -I Tools/sms/object_scripts.py <slug>                 print the [functions] and [jump_tables] lines for game.toml
  python -I Tools/sms/object_scripts.py <slug> --list          one line per routine and per table: where it is used
  python -I Tools/sms/object_scripts.py <slug> --check [LOG]   does game.toml hold all of them, and all that a run's log missed?

An object (ix) has a type (+0) and a state (+1). The type gives a bank and a table of states, a state the address of its script:
  time, picture, dw routine    a step; the routine runs in every frame while the step lasts (0 = none)
  $FF, command, parameters     COMMANDS below: run a routine now, jump, make another object, ...
Nothing in the code says that these words are addresses, so the recompiler cannot find them. All tables are found by the code
that reads them (Sonic 2 Rev 1 has them 3 bytes lower). A state counts only when its whole script is valid: some types are
not used by the game, and their tables point into the wrong bank. No object of a level (the lists at Sonic 2 30:$8135, Sonic
Chaos 28:$8546) has one of these types.

Also listed: all jumps through a table (find_jumps). The recompiler finds many by itself, but not all: some spellings are unknown to
it, others hide the index, and code that only a script leads to must be known first."""
import argparse
import glob
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
# parameters of the commands: . = a byte, r = a routine, j = go on there in the script; end = the script ends here
COMMANDS = {
    10: "end|end|r|end|....|.|......|rr|.|.".split("|"),                                              # Sonic 2 (6 more do nothing)
    16: "end|r|....|.|......|rr|.|j end|rj|..|...|..|..|...r|.|j".split("|"),                         # Sonic Chaos
}


def pattern(text):
    """`7E ?? 23` -> a pattern; every ?? is a group"""
    return re.compile(b"".join(b"(.)" if t == "??" else re.escape(bytes([int(t, 16)])) for t in text.split()), re.S)


class Rom:
    def __init__(self, path):
        self.d = open(path, "rb").read()
        self.routines = {}                              # (bank, address) -> where it is named; bank -1 = slots 0 / 1
        self.tables = {}                                # (bank, address) -> number of entries, where the jump is
        self.find_engine()
        self.find_vectors()
        while True:                                     # a script also ends where a routine begins (its last step removes the object)
            n = len(self.routines)
            self.scripts, self.states, self.unused, self.made, old = {}, {}, [], {}, self.routines
            self.known, self.routines = set(old), {}
            self.walk_types()
            self.walk_set_scripts()
            if len(self.routines) == n and set(self.routines) == set(old):
                break
        self.find_jumps()

    def off(self, bank, a):
        """banks 0 / 1 lie in slots 0 / 1, all others in slot 2 (Sonic Chaos' sound driver in slot 1)"""
        return bank * 0x4000 + (a & 0x3FFF) if bank > 1 else a

    def word(self, o):
        return self.d[o] | self.d[o + 1] << 8

    def at(self, o):
        """file offset -> (bank, address)"""
        b = o // 0x4000
        return b, o if b < 2 else 0x8000 + (o & 0x3FFF)

    def one(self, text, what):
        m = pattern(text).search(self.d, 0x4000, 0x8000)
        if not m:
            sys.exit("not found in this ROM: " + what)
        return m

    # ---- the code that reads the scripts ----
    def find_engine(self):
        m = self.one("DD 7E 00 3D 87 6F 26 00 11 ?? ?? 19 5E 23 56", "the table of types")
        self.types = m[1][0] | m[2][0] << 8
        m = self.one("23 7E 23 DD 75 0E DD 74 0F 87 6F 26 00 11 ?? ?? 19 7E 23 66 6F E9", "the table of commands")
        self.cmd_table = m[1][0] | m[2][0] << 8
        # Sonic 2: the commands from 10 on all go to one place (`jp <next step>`)
        self.commands = COMMANDS[10] + [""] * 6 if len({self.word(self.cmd_table + 2 * i) for i in range(10, 16)}) == 1 else COMMANDS[16]
        # code stands right behind the table of types: it ends at the first address above it that a CALL or JP leads to
        self.types_end = min(a for a in (self.word(o + 1) for o in range(0x7FFD) if self.d[o] in (0xCD, 0xC3, 0xCA)) if a > self.types)
        # the bank of a type: `cp n ; jr nc,..` one after the other, each way with its own `ld a,bank ; call / ld ($D12B),a`
        p = self.d.index(b"\xDD\x7E\x00\xFE", self.one("DD 7E 00 B7 C8 FE F0", "the loop over the objects").end()) + 3
        self.banks = []
        while self.d[p] == 0xFE:
            self.banks.append((self.d[p + 1], self.bank_at(p + 4 + self.d[p + 3])))
            p += 4
        self.banks = sorted([(1, self.bank_at(p))] + self.banks)

    def bank_at(self, p):
        while not (self.d[p] == 0x3E and (self.d[p + 2] == 0xCD or self.d[p + 2:p + 5] == b"\x32\x2B\xD1")):
            p += 1
        return self.d[p + 1]

    def bank_of(self, t):
        return [b for n, b in self.banks if t >= n][-1]

    def find_vectors(self):
        """the entry area in bank 0: `jp nn` every 3 bytes, about 100 of them; the scripts name routines of banks 0 / 1 by it"""
        best = (0, 0)
        for s in range(0x100, 0x500):
            n = 0
            while self.d[s + 3 * n] == 0xC3 and self.word(s + 3 * n + 1) < 0xC000:
                n += 1
            best = max(best, (n, -s))
        self.vectors = {-best[1] + 3 * i for i in range(best[0])}

    # ---- scripts ----
    def is_routine(self, x):
        return x in self.vectors or 0x8000 <= x < 0xC000

    def parse(self, bank, a):
        """(routines, jumps, end, number of steps) of the script at this address, or a text: why it is none"""
        routines, jumps, steps, start = [], [], 0, a
        while True:
            if a != start and (bank, a) in self.known:
                return routines, jumps, a, steps
            if not 0x8000 <= a < 0xBFFC:
                return "leaves the bank"
            o = self.off(bank, a)
            if self.d[o] != 0xFF:
                x = self.word(o + 2)
                if x and not self.is_routine(x):
                    return "no routine: %04X at %04X" % (x, a)
                routines += [x] if x else []
                a, steps = a + 4, steps + 1
                if steps > 120:
                    return "does not end"
                continue
            c = self.d[o + 1]
            if c >= len(self.commands):
                return "no command: %02X at %04X" % (c, a)
            q = a + 2
            if self.commands[c] == "......":                                    # makes an object: type, x, y, parameter
                self.made.setdefault(self.d[o + 2], set()).add(self.d[o + 7])
            for k in self.commands[c].replace("end", ""):
                if k == ".":
                    q += 1
                elif k in "rj":
                    x, q = self.word(self.off(bank, q)), q + 2
                    if k == "r" and not self.is_routine(x) or k == "j" and not 0x8000 <= x < 0xC000:
                        return "command %02X: no address: %04X at %04X" % (c, x, a)
                    (routines if k == "r" else jumps).append(x)
            a = q
            if "end" in self.commands[c]:
                return routines, jumps, a, steps

    def script(self, bank, a, where):
        """read a script and all it jumps to; None, or why it is none"""
        todo, found = [a], {}
        while todo:
            x = todo.pop()
            if (bank, x) in self.scripts or x in found:
                continue
            r = self.parse(bank, x)
            if isinstance(r, str):
                return r
            found[x] = r
            todo += r[1]
        for x, (routines, *_) in found.items():
            self.scripts[(bank, x)] = found[x]
            for y in routines:
                self.routines.setdefault((bank if y >= 0x8000 else -1, y), "%s, script %d:%04X" % (where, bank, x))
        return None

    def walk_types(self):
        types = [(t, self.bank_of(t), self.word(self.types + 2 * (t - 1))) for t in range(1, (self.types_end - self.types) // 2 + 1)]
        starts = {(b, a) for _, b, a in types}
        for t, b, a in types:
            if (b, a) in self.states:
                continue
            p, low, n = a, 0xC000, 0
            why = "no table at %04X" % a
            while 0x8000 <= p < low and (p == a or (b, p) not in starts):      # up to the first script or the next table
                x = self.word(self.off(b, p))
                why = self.script(b, x, "type $%02X state %d" % (t, n)) if 0x8000 <= x < 0xC000 else "no address: %04X" % x
                if why:
                    break
                low, p, n = min(low, x) if x >= a else low, p + 2, n + 1
            if n:
                self.states[(b, a)] = n
            else:
                self.unused.append("$%02X (%s)" % (t, why))

    def type_states(self):
        """{type: its states}, for tests: without the ones that hang the game (a script that starts again before its first step)"""
        out = {}
        for t in range(1, (self.types_end - self.types) // 2 + 1):
            b, a = self.bank_of(t), self.word(self.types + 2 * (t - 1))
            for i in range(self.states.get((b, a), 0)):
                x, seen = self.word(self.off(b, a + 2 * i)), set()
                while x not in seen and not self.scripts[(b, x)][3] and self.scripts[(b, x)][1]:       # (no step: on where it jumps to)
                    seen.add(x)
                    x = self.scripts[(b, x)][1][0]
                if self.scripts[(b, x)][3]:
                    out.setdefault(t, []).append(i)
        return out

    def walk_set_scripts(self):
        """code that gives an object a script itself: `ld hl,script ; ld (ix+$0E),l ; ld (ix+$0F),h`"""
        for m in pattern("21 ?? ?? DD 75 0E DD 74 0F").finditer(self.d):
            b, a = self.at(m.start())
            x = m[1][0] | m[2][0] << 8
            if 0x8000 <= x < 0xC000:
                why = self.script(b, x, "set at %d:%04X" % (b, a))
                if why:
                    sys.exit("the script %d:%04X set at %04X: %s" % (b, x, a, why))

    # ---- jumps through a table ----
    def find_jumps(self):
        """A = index: `ld l,a ; ld h,0 ; ld de,T ; add hl,de` | `ld e,a ; ld d,0 ; ld hl,T ; add hl,de` | `ld hl,T ; add a,l ; ld l,a ; ld a,0 ; adc a,h ;
        ld h,a`, then `ld e,(hl) ; inc hl ; ld d,(hl) ; ex de,hl` | `ld a,(hl) ; inc hl ; ld h,(hl) ; ld l,a` and `jp (hl)`"""
        index = rb"(?:\x6F\x26\x00[\x11\x21](..)\x19|\x5F\x16\x00\x21(..)\x19|\x21(..)\x85\x6F\x3E\x00\x8C\x67)"
        for m in re.finditer(index + rb"(?:\x5E\x23\x56\xEB|\x7E\x23\x66\x6F)\xE9", self.d, re.S):
            s = m.start()
            b, a = self.at(m.end() - 1)
            t = m[1] or m[2] or m[3]
            t = t[0] | t[1] << 8
            n, low = 0, 0xC000
            while t + 2 * n < low:                                          # up to its first target
                x = self.word(self.off(b, t + 2 * n))
                if not 0x40 <= x < 0xC000:
                    break
                low, n = min(low, x) if x >= t else low, n + 1
            if self.d[s - 3] == 0xE6 and self.d[s - 1] == 0x87:             # `and n ; add a,a`
                n = min(n, self.d[s - 2] + 1)
            elif self.d[s - 2] == 0xE6:                                     # `and n`
                n = min(n, self.d[s - 1] // 2 + 1)
            for c in re.finditer(rb"\xFE(.)[\x30\xD2]", self.d[s - 20:s], re.S):   # `cp n ; jr nc` / `jp nc` shortly before
                n = min(n, c[1][0])
            if t == self.cmd_table:
                n = min(n, 16)
            self.tables[(-1 if b < 2 else b, t)] = (n, "jump at %d:%04X" % (b, a))
        # the sound driver's commands: `sub first ; ld hl,T ; call <HL = word at HL + 2 * A> ; jp (hl)`; the 4th of both games is junk ($7000)
        for m in pattern("D6 ?? 21 ?? ?? CD ?? ?? E9").finditer(self.d):
            b, a = self.at(m.end() - 1)
            self.tables[(b, m[2][0] | m[3][0] << 8)] = (3, "sound commands, jump at %d:%04X" % (b, a))
        # Sonic Chaos: 4 tables for the kinds of a thing, each by Sonic's picture: `.. ld l,a ; ld a,(picture) ; sub first ; add a,a ; ld e,a ; ld d,0 ;
        # add hl,de ; ld a,(hl) ; inc hl ; ld h,(hl) ; ld l,a ; ld de,<return> ; push de ; jp (hl)`
        for m in pattern("E6 03 87 5F 16 00 21 ?? ?? 19 7E 23 66 6F 3A ?? ?? D6 ?? 87 5F 16 00 19 7E 23 66 6F 11 ?? ?? D5 E9").finditer(self.d):
            b, a = self.at(m.end() - 1)
            t = m[1][0] | m[2][0] << 8
            subs = [self.word(self.off(b, t + 2 * i)) for i in range(4)]
            for i, x in enumerate(subs):
                self.tables[(b, x)] = ((subs[1] - subs[0]) // 2, "%d of 4, jump at %d:%04X" % (i + 1, b, a))


def lines(name, items, per):
    """`name = [..]`, wrapped"""
    rows = [", ".join(items[i:i + per]) for i in range(0, len(items), per)]
    return "%s = [%s]" % (name, (",\n" + " " * 10).join(rows))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("slug")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--check", nargs="*", metavar="LOG")
    a = ap.parse_args()
    g = glob.glob(os.path.join(ROOT, "Games", "*", a.slug))
    if not g:
        sys.exit("no game folder " + a.slug)
    toml = open(os.path.join(g[0], "game.toml"), encoding="utf-8").read()
    r = Rom(os.path.normpath(os.path.join(g[0], re.search(r'^rom\s*=\s*"([^"]*)"', toml, re.M)[1])))
    fixed = sorted(x for b, x in r.routines if b < 0)
    banked = sorted((b, x) for b, x in r.routines if b >= 0)
    tables = sorted(r.tables.items())
    print("# %d types with %d tables of states and %d scripts: %d routines (%d by the entry area, %s); %d tables of jumps" % (
        (r.types_end - r.types) // 2, len(r.states), len(r.scripts), len(r.routines), len(fixed),
        ", ".join("%d in bank %d" % (sum(1 for x in banked if x[0] == b), b) for b in sorted({b for b, _ in banked})), len(tables)))
    print("# types the game does not use: " + (", ".join(r.unused) or "none"))
    if a.list:
        for (b, x), where in sorted(r.routines.items()):
            print("%2d:%04X  %s" % (b, x, where))
        for (b, x), (n, where) in tables:
            print("%2d:%04X  table of %d, %s" % (b, x, n, where))
        return 0
    if a.check is None:
        print(lines("extra", ["0x%04X" % x for x in fixed], 18))
        print(lines("banked", ["0x%04X, %d" % (x, b) for b, x in banked], 11))
        print("addr  = [%s]" % ", ".join("0x%04X" % x for (_, x), _ in tables))
        print("bank  = [%s]" % ", ".join("%d" % b for (b, _), _ in tables))
        print("count = [%s]" % ", ".join("%d" % n for _, (n, _) in tables))
        return 0
    nums = lambda key: [int(x, 0) for x in re.findall(r"0x[0-9A-Fa-f]+|-?\d+", re.search(r"^%s\s*=\s*\[([^\]]*)\]" % key, toml, re.M)[1])] \
        if re.search(r"^%s\s*=\s*\[" % key, toml, re.M) else []
    pairs = nums("banked")
    have = {(-1, x) for x in nums("extra")} | {(b, x) for x, b in zip(pairs[::2], pairs[1::2])}
    jt = dict(zip(zip(nums("bank"), nums("addr")), nums("count")))
    bad = ["routine %d:%04X is missing" % k for k in sorted(set(r.routines) - have)] + ["routine %d:%04X: nothing names it" % k for k in sorted(have - set(r.routines))]
    bad += ["table %d:%04X: %s entries, the ROM has %d" % (*k, jt.get(k), n) for k, (n, _) in tables if jt.get(k) != n]
    targets = {(b if x >= 0x8000 else -1, x) for (b, t), (n, _) in tables for x in (r.word(r.off(b, t + 2 * i)) for i in range(n))}
    for f in a.check:
        for m in re.finditer(r"miss 0x([0-9A-F]+) \(frame \d+, slot banks \d+/\d+/(\d+)\)", open(f, errors="replace").read()):
            x = int(m[1], 16)
            k = (int(m[2]) if x >= 0x8000 else -1, x)
            if k not in r.routines and k not in targets:
                bad.append("missed in %s, but not listed: %d:%04X" % (f, *k))
    print("\n".join(sorted(set(bad))) or "game.toml: OK")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
