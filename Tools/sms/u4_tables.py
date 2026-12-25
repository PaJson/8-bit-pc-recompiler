#!/usr/bin/env python3
"""Ultima IV: the jump targets the recompiler cannot see by itself, read from the ROM, as [functions] / [jump_tables].

  python -I Tools/sms/u4_tables.py "ROMs/sms/<Ultima IV>.sms"          print the two blocks for game.toml
  python -I Tools/sms/u4_tables.py "ROMs/sms/<Ultima IV>.sms" --list   one line per find (address, bank, where it is used)

What it looks for in the code banks (0, 1 = fixed; 2, 3 = slot 2; 31 = the sound driver):
  rst     `ld hl,T ; rst $18` / `ld hl,T ; jp $0018`: jump through the word at T + 2 * A
  keys    `ld hl,T ; call $334A` (stub $7E18): T = (key bits, address) x n, ends with $FF; jumps to the match's address
  search  bank 2 $8C76 (world) / $8C07 (inside): (place, x, y, address) per find, jumped to at $8B9A
  task    `ld de,X ; call $0B33` / `$0B35`: a task that starts at X (it runs with the slot-2 bank of its creator)
  main    MAIN_LOOP below
  state   $0D55: (bank, address) per game state ($C600), jumped to at $0D05
  sound   bank 31 $8350: the music commands $80-$AB (`jp (hl)` at $834F)
A table ends where its lowest target begins; COUNT holds the ones that are followed by other code."""
import re
import sys

CODE = (0, 1, 2, 3)
# entries: the word behind the last one is code (`call $5582`, `ld hl,$AC79`, `call $0AB5`) or another table
COUNT = {(2, 0xA4EF): 3, (3, 0xA0B4): 6, (1, 0x7564): 18, (2, 0xB3CF): 4}
# loaded one jump before the dispatch: $12B1 `ld hl,$12C5 ; jr z,$12BC ; ... ; rst $18`, $803D / $8042 the command menus
# $0CD2 = the main loop (`ld sp,$DFF0 ; ...`), which 7 places outside it jump to: known from the start, no other
# routine's trace runs into it (the bank it maps, 31, then looked like the bank of that routine's own calls)
MAIN_LOOP = 0x0CD2
MORE = [(0, 0x12C5, 7, "0:12BC"), (2, 0x804B, 8, "2:8048"), (2, 0x805B, 8, "2:8048"),
        (2, 0x9741, 10, "2:9689")]             # the shops: `ld hl,$9741 ; rst $20 ; push hl ; ... ; ret`
SEARCH = [(2, 0x8C76, "2:8B6A"), (2, 0x8C07, "2:8B70")]     # what "Search" finds: (place, x, y, routine) ... $FF
MORE_KEYS = [(1, 0x4A0C, "1:4A01")]           # $49F4 / $49F9 `ld hl,$4A0C / $4A12 ; ... ; call $334A`: one table inside the other


def base(b):
    return 0 if b == 0 else 0x4000 if b == 1 else 0x8000


class Rom:
    def __init__(self, path):
        self.d = open(path, "rb").read()

    def b(self, bank, a):
        return self.d[a if a < 0x8000 else bank * 0x4000 + a - 0x8000]

    def w(self, bank, a):
        return self.b(bank, a) | self.b(bank, a + 1) << 8

    def scan(self, bank, pattern):
        d = self.d[bank * 0x4000:(bank + 1) * 0x4000]
        for m in re.finditer(pattern, d, re.S):
            yield base(bank) + m.start(), m


def slot_bank(bank, addr):
    """-1 = a fixed address, else the slot-2 bank the code runs in"""
    return -1 if addr < 0x8000 else bank


def finds(rom):
    out = []      # (kind, table address or 0, its bank, [(target, bank)], "used at")
    seen = set()
    for bank in CODE:
        for at, m in rom.scan(bank, rb"\x21(..)(?:\xDF|\xC3\x18\x00)"):
            t = m.group(1)[0] | m.group(1)[1] << 8
            tb = slot_bank(bank, t)
            if (tb, t) in seen:
                continue
            seen.add((tb, t))
            n, lim, tg = 0, 0x10000, []
            while t + 2 * n < lim and n < COUNT.get((bank, t), 256):
                w = rom.w(bank, t + 2 * n)
                if not 0x100 <= w < 0xC000:
                    break
                tg.append((w, slot_bank(bank, w)))
                if w > t:
                    lim = min(lim, w)
                n += 1
            out.append(("rst", t, tb, tg, "%d:%04X" % (bank, at)))
        for b, t, n, at in MORE:
            if b == bank:
                out.append(("rst", t, slot_bank(b, t), [(rom.w(b, t + 2 * i), slot_bank(b, rom.w(b, t + 2 * i))) for i in range(n)], at))
        keys = [(m.group(1)[0] | m.group(1)[1] << 8, "%d:%04X" % (bank, at))
                for at, m in rom.scan(bank, rb"\x21(..)[\xCD\xC3](?:\x4A\x33|\x18\x7E)")]
        for t, at in keys + [(t, at) for b, t, at in MORE_KEYS if b == bank]:
            tb = slot_bank(bank, t)
            if (tb, t) in seen:
                continue
            seen.add((tb, t))
            a, tg = t, []
            while rom.b(bank, a) != 0xFF:
                w = rom.w(bank, a + 1)
                assert 0x100 <= w < 0xC000 and len(tg) < 64, "key table %04X entry %d" % (t, len(tg))
                tg.append((w, slot_bank(bank, w)))
                a += 3
            out.append(("keys", t, tb, tg, at))
        for b, a, at in SEARCH:
            t, tg = a, []
            while b == bank and rom.b(b, a) != 0xFF:
                tg.append((rom.w(b, a + 3), slot_bank(b, rom.w(b, a + 3))))
                a += 5
            if tg:
                out.append(("search", t, slot_bank(b, t), tg, at))
        for at, m in rom.scan(bank, rb"\x11(..)[\xCD\xC3](?:\x33|\x35)\x0B"):
            t = m.group(1)[0] | m.group(1)[1] << 8
            out.append(("task", 0, 0, [(t, slot_bank(bank, t))], "%d:%04X" % (bank, at)))
    st = []
    for i in range(26):
        b, w = rom.b(0, 0xD55 + 3 * i), rom.w(0, 0xD56 + 3 * i)
        if w:
            st.append((w, slot_bank(b, w)))
    out.append(("state", 0xD55, -1, st, "0:0D05"))
    t, tg = 0x8350, []
    while t + 2 * len(tg) < min([w for w, _ in tg] or [0xFFFF]):
        w = rom.w(31, t + 2 * len(tg))
        tg.append((w, 31))
    out.append(("sound", t, 31, tg, "31:834F"))
    return out


def rows(vals, per=12, ind="  "):
    return "".join("%s%s,\n" % (ind, ", ".join(vals[i:i + per])) for i in range(0, len(vals), per))


def main():
    rom = Rom(sys.argv[1])
    f = finds(rom)
    if "--list" in sys.argv:
        for kind, t, tb, tg, at in sorted(f, key=lambda x: (x[0], x[2], x[1])):
            print("%-6s %s used at %-8s -> %s" % (kind, "%04X bank %2d" % (t, tb) if t else " " * 12, at,
                                                  " ".join("%04X%s" % (w, "" if b < 0 else ":%d" % b) for w, b in tg)))
        return
    fixed, banked = {}, {}
    for kind, _, _, tg, _ in f:
        if kind in ("keys", "search", "task", "state"):
            for w, b in tg:
                if b < 0:
                    fixed.setdefault(kind, []).append(w)
                else:
                    banked.setdefault(kind, []).append((w, b))
    fixed["main"] = [MAIN_LOOP]
    names = {"main": "the main loop", "keys": "key tables ($334A)", "search": "what \"Search\" finds ($8B9A)", "task": "task starts ($0B33 / $0B35)", "state": "game states ($0D55)"}
    done = set()
    print("extra = [")
    for k in ("main", "keys", "search", "task", "state"):
        v = [w for w in sorted(set(fixed.get(k, []))) if (w, -1) not in done]
        done |= {(w, -1) for w in v}
        if v:
            print("  # %s\n%s" % (names[k], rows(["0x%04X" % w for w in v])), end="")
    print("]\nbanked = [")
    for k in ("main", "keys", "search", "task", "state"):
        v = [x for x in sorted(set(banked.get(k, [])), key=lambda x: (x[1], x[0])) if x not in done]
        done |= set(v)
        if v:
            print("  # %s\n%s" % (names[k], rows(["0x%04X, %d" % x for x in v], 8)), end="")
    print("]\n\n[jump_tables]")
    t = [(x[1], x[2], len(x[3])) for x in f if x[0] in ("rst", "sound")]
    t.sort(key=lambda x: (x[1], x[0]))
    print("addr  = [%s]" % ", ".join("0x%04X" % x[0] for x in t))
    print("bank  = [%s]" % ", ".join("%d" % x[1] for x in t))
    print("count = [%s]" % ", ".join("%d" % x[2] for x in t))


if __name__ == "__main__":
    main()
