"""Look into a game's generated C (the recompiler's output: generated/<prefix>_full_00.c .. _15.c, or one _full.c).

  python -I Tools/sms/gen_c.py sizes <slug | generated folder> [--top N]
      the largest functions (bytes, lines, labels, memory accesses) and how much of the code the largest ones hold.
      One function far larger than the others is often data decoded as code (Golvellius' asset table) or code the
      game never calls; a part file compiles as slowly as its largest function.
  python -I Tools/sms/gen_c.py func <slug | generated folder> <function> [--max N]
      the Z80 instructions one function emits, in address order, with its address runs (what is that big function?)
  python -I Tools/sms/gen_c.py dups <slug | generated folder>
      how often the same Z80 instruction is emitted in more than one function (a shared tail inlined into callers)
A slug means Games/<platform>/<slug>/generated; a folder can also be one that Tools/sms/regen_all.sh wrote."""
import glob
import os
import re
import sys
from collections import Counter

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))


def files_of(what):
    d = what if os.path.isdir(what) else (glob.glob(os.path.join(ROOT, "Games", "*", what, "generated")) or [what])[0]
    fs = sorted(glob.glob(os.path.join(d, "*_full_*.c"))) or sorted(glob.glob(os.path.join(d, "*_full.c")))
    if not fs:
        sys.exit("no *_full_*.c in %s" % d)
    return fs


def functions(fs):
    """[(name, body)] of every top-level function, in file order."""
    out = []
    for f in fs:
        text = open(f, encoding="utf-8", errors="replace").read()
        starts = [(m.start(), m.group(1)) for m in re.finditer(r"^void (\w+)\(void\)\{", text, re.M)]
        for i, (pos, name) in enumerate(starts):
            end = starts[i + 1][0] if i + 1 < len(starts) else len(text)
            out.append((name, text[pos:end]))
    return out


def sizes(fs, top):
    fns = functions(fs)
    rows = sorted(((len(b), b.count("\n"), b.count("\nL_"), b.count("sms_read8") + b.count("sms_write8"), n)
                   for n, b in fns), reverse=True)
    total = sum(r[0] for r in rows)
    print("%d files, %d functions, %.2f MB of function bodies" % (len(fs), len(rows), total / 1e6))
    acc = 0
    for r in rows[:top]:
        acc += r[0]
        print("%9d B %7d lines %5d labels %6d mem  %-24s cum %5.1f%%" % (r[0], r[1], r[2], r[3], r[4], 100.0 * acc / total))
    for frac in (0.5, 0.8, 0.9):
        acc = 0
        for k, r in enumerate(rows):
            acc += r[0]
            if acc >= frac * total:
                print("%d%% of the bytes in the %d largest functions" % (int(frac * 100), k + 1))
                break


def func(fs, name, limit):
    body = dict(functions(fs)).get(name)
    if body is None:
        sys.exit("no function %s" % name)
    ins = {}
    for a, t in re.findall(r"^\s+/\* ([0-9A-F]{4})  (.*?) \*/", body, re.M):
        ins.setdefault(int(a, 16), t)
    addrs = sorted(ins)
    if not addrs:
        sys.exit("%s: no instruction comments" % name)
    print("%s: %d bytes of C, %d distinct instructions, $%04X..$%04X" % (name, len(body), len(addrs), addrs[0], addrs[-1]))
    runs = []
    for a in addrs:
        if runs and a - runs[-1][1] <= 4:
            runs[-1][1] = a
        else:
            runs.append([a, a])
    print("runs:", " ".join("%04X-%04X" % (r[0], r[1]) for r in runs[:40]), "..." if len(runs) > 40 else "")
    for a in addrs[:limit]:
        print("%04X  %s" % (a, ins[a]))


def dups(fs):
    total = 0
    seen = Counter()
    fns = functions(fs)
    for name, body in fns:
        m = re.search(r"_b(\d+)$", name)
        bank = int(m.group(1)) if m else -1
        keyed = {(bank if a >= 0x8000 else -1, a)                # slot 2 code belongs to the function's bank
                 for a in (int(x, 16) for x in re.findall(r"^\s+/\* ([0-9A-F]{4})  ", body, re.M))}
        total += len(keyed)
        seen.update(keyed)
    extra = sum(v - 1 for v in seen.values())
    print("%d functions, %d instruction copies emitted, %d distinct instructions, factor %.2f"
          % (len(fns), total, len(seen), total / max(1, len(seen))))
    print("extra copies (emitted more than once): %d = %.0f%% of all emitted" % (extra, 100.0 * extra / max(1, total)))
    hist = Counter(min(v, 20) for v in seen.values())
    print("copies per instruction:", ", ".join("%s%d: %d" % ("" if c < 20 else ">=", c, hist[c]) for c in sorted(hist)))


def main():
    a = sys.argv[1:]
    opt = lambda k, d: int(a[a.index(k) + 1]) if k in a else d
    pos = [x for i, x in enumerate(a) if not x.startswith("--") and (i == 0 or not a[i - 1].startswith("--"))]
    if len(pos) < 2 or pos[0] not in ("sizes", "func", "dups") or (pos[0] == "func" and len(pos) < 3):
        sys.exit(__doc__)
    fs = files_of(pos[1])
    if pos[0] == "sizes":
        sizes(fs, opt("--top", 25))
    elif pos[0] == "func":
        func(fs, pos[2], opt("--max", 200))
    else:
        dups(fs)


if __name__ == "__main__":
    main()
