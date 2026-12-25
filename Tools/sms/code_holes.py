#!/usr/bin/env python3
"""Code nobody found: the parts of a game's code banks that the recompiler did not translate and that look like code.

  python -I Tools/sms/code_holes.py <slug> [--min 12] [--all] [--bank N ...]

Runs the recompiler with SMSREC_MAP (into a scratch folder) and prints for each bank that holds code how much of it was
translated, then the holes. A hole is listed when it decodes as Z80 code up to a RET / JP / JR and does so more plausibly
than data does; `ref` = instructions that load an address inside it (`ld hl,nn`: data, or a table of addresses). --all lists
every hole. 0 dispatch misses in a test are no proof that all code is translated: Ultima IV's shops (6 KB) were missing
that way."""
import argparse
import glob
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
# instruction lengths without a prefix; CB = 2, ED = 2 or 4, DD / FD = the plain length + 1 (+ 1 with a displacement)
LEN = [1, 3, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 2, 1, 2, 3, 1, 1, 1, 1, 2, 1, 2, 1, 1, 1, 1, 1, 2, 1,
       2, 3, 3, 1, 1, 1, 2, 1, 2, 1, 3, 1, 1, 1, 2, 1, 2, 3, 3, 1, 1, 1, 2, 1, 2, 1, 3, 1, 1, 1, 2, 1] + [1] * 128 + \
      [1, 1, 3, 3, 3, 1, 2, 1, 1, 1, 3, 2, 3, 3, 2, 1, 1, 1, 3, 2, 3, 1, 2, 1, 1, 1, 3, 2, 3, 1, 2, 1,
       1, 1, 3, 1, 3, 1, 2, 1, 1, 1, 3, 1, 3, 2, 2, 1, 1, 1, 3, 1, 3, 1, 2, 1, 1, 1, 3, 1, 3, 1, 2, 1]
ED_OK = {0x40, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x4A, 0x4B, 0x4D, 0x4F, 0x50, 0x51, 0x52, 0x53, 0x56, 0x57, 0x58, 0x59, 0x5A, 0x5B,
         0x5F, 0x60, 0x61, 0x62, 0x67, 0x68, 0x69, 0x6A, 0x6F, 0x72, 0x73, 0x78, 0x79, 0x7A, 0x7B, 0xA0, 0xA1, 0xA2, 0xA3, 0xA8, 0xA9,
         0xAA, 0xAB, 0xB0, 0xB1, 0xB2, 0xB3, 0xB8, 0xB9, 0xBA, 0xBB}
ODD = {0x40, 0x49, 0x52, 0x5B, 0x64, 0x6D, 0x7F, 0x76, 0x27, 0xE2, 0xEA, 0xE4, 0xEC, 0xF4, 0xFC, 0xE0, 0xE8, 0x9F, 0xC7, 0xFF}   # hardly ever in real code


def insn(d, p):
    """(length, kind) at d[p]; kind: 0 = goes on, 1 = ends a path, 2 = odd, -1 = illegal"""
    op = d[p]
    if op == 0xCB:
        return 2, 0
    if op == 0xED:
        o = d[p + 1]
        return (4 if o & 0xC7 == 0x43 else 2), (0 if o in ED_OK else -1)
    if op in (0xDD, 0xFD):
        o = d[p + 1]
        if o == 0xCB:
            return 4, 0
        mem = o in (0x34, 0x35, 0x36) or (0x40 <= o < 0xC0 and (o & 7 == 6 or 0x70 <= o < 0x78)) and o != 0x76
        ok = mem or o in (0x09, 0x19, 0x21, 0x22, 0x23, 0x29, 0x2A, 0x2B, 0x39, 0xE1, 0xE3, 0xE5, 0xE9, 0xF9)
        return LEN[o] + 1 + (1 if mem else 0), (1 if o == 0xE9 else 0 if ok else -1)
    return LEN[op], (1 if op in (0xC9, 0xC3, 0x18, 0xE9) else 2 if op in ODD else 0)


def score(d, p, end):
    """how far the bytes from p on look like code: (instructions up to the first path end, odd ones, end position)"""
    n = odd = 0
    while p < end and p + 4 < len(d):
        ln, kind = insn(d, p)
        if kind < 0 or p + ln > end:
            return n, 99, p
        op = d[p]
        if op in (0xCD, 0xC3, 0xC2, 0xCA, 0xD2, 0xDA, 0xC4, 0xCC, 0xD4, 0xDC) and d[p + 2] >= 0xC0:
            return n, 99, p                                      # a jump into RAM
        n += 1
        odd += kind == 2
        p += ln
        if kind == 1:
            break
    else:
        return n, 99, p
    return n, odd, p


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("slug")
    ap.add_argument("--min", type=int, default=12, help="the smallest hole in bytes (default 12)")
    ap.add_argument("--all", action="store_true", help="every hole, also those that look like data")
    ap.add_argument("--bank", type=int, action="append", default=[])
    a = ap.parse_args()
    g = glob.glob(os.path.join(ROOT, "Games", "*", a.slug))[0]
    toml = open(os.path.join(g, "game.toml"), encoding="utf-8").read()
    rom = os.path.normpath(os.path.join(g, re.search(r'^rom\s*=\s*"([^"]*)"', toml, re.M)[1]))
    d = open(rom, "rb").read()
    exe = os.path.join(ROOT, "Recomp", "smsggrecomp", "recompiler", "build", "SmsRecomp.exe")
    with tempfile.TemporaryDirectory() as tmp:
        for n in ("game.toml", "dispatch_manifest.txt"):
            if os.path.isfile(os.path.join(g, n)):
                open(os.path.join(tmp, n), "wb").write(open(os.path.join(g, n), "rb").read())
        m = os.path.join(tmp, "map.txt")
        r = subprocess.run([exe, rom, "--game", os.path.join(tmp, "game.toml")], env=dict(os.environ, SMSREC_MAP=m), capture_output=True, text=True)
        if not os.path.isfile(m):
            sys.exit("the recompiler wrote no map:\n" + r.stderr[-2000:])
        lines = open(m).read().split("\n")
    code, table, refs = {}, {}, {}
    cpu = lambda b, o: o + (0x4000 * b if b < 2 else 0x8000)
    for ln in lines:
        f = ln.split()
        if not f:
            continue
        b = int(f[1])
        if f[0] == "C":
            code.setdefault(b, set()).update(range(int(f[2], 16) & 0x3FFF, (int(f[2], 16) & 0x3FFF) + int(f[3])))
        elif f[0] == "T":
            table.setdefault(b, set()).update(range(int(f[2], 16) & 0x3FFF, (int(f[2], 16) & 0x3FFF) + int(f[3], 16) - int(f[2], 16)))
        else:
            nn = int(f[3], 16)
            if nn < 0xC000:
                rb = nn >> 14 if nn < 0x8000 else b if b > 1 else -1
                refs.setdefault((rb, nn & 0x3FFF), []).append(int(f[2], 16))
    total = 0
    for b in sorted(code):
        if a.bank and b not in a.bank:
            continue
        c, t = code[b], table.get(b, set())
        print("bank %2d: %5d bytes of code, %4d of tables, %5d others" % (b, len(c), len(t), 0x4000 - len(c | t)))
        o = 0
        while o < 0x4000:
            if o in c or o in t:
                o += 1
                continue
            e = o
            while e < 0x4000 and e not in c and e not in t:
                e += 1
            base = b * 0x4000
            if e - o >= a.min and len(set(d[base + o:base + e])) > 2:
                rs = sorted({r for k in range(o, e) for bb in (b, -1) if (bb >= 0 or b > 1) for r in refs.get((bb, k), [])})
                best = None                                       # the most plausible start of code in the hole
                p = o
                while p < e:
                    n, odd, q = score(d, base + p, base + e)
                    prev_end = p == o or d[base + p - 1] in (0xC9, 0xE9) or d[base + p - 2] == 0x18 or d[base + p - 3] == 0xC3
                    if n >= 5 and odd <= n // 12 and (prev_end or (n >= 30 and not odd)) and (best is None or n > best[1]):
                        best = (p, n, q - base)
                    p += 1
                if best or a.all:
                    total += 1
                    print("   %04X-%04X %5d bytes%s%s" % (cpu(b, o), cpu(b, e - 1), e - o,
                          "  code? from %04X, %d instructions to a RET / JP" % (cpu(b, best[0]), best[1]) if best else "",
                          "  ref " + " ".join("%04X" % r for r in rs[:6]) if rs else ""))
            o = e
    print("%d holes listed" % total)


if __name__ == "__main__":
    main()
