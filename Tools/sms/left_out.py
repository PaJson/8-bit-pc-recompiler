"""Checks for a recompiler change that leaves functions out of the generated C (code nothing reachable refers to):
nothing left out may ever run, and what stays must be emitted exactly as before.

  python -I Tools/sms/left_out.py ran <recomp.log> <coverage.txt>...
      the functions a recompile left out (its SMSREC_DROP_LOG=1 lines "[cg_emit] dropped func_XXXX (N bytes ...") that
      ran in any coverage file
  python -I Tools/sms/left_out.py lost <old _dispatch.c> <new _dispatch.c> <coverage.txt>...
      the functions in the old dispatch but not in the new one, and whether each ran
  python -I Tools/sms/left_out.py kept <old regen dir> <new regen dir>
      per game (Tools/sms/regen_all.sh folders, the new one recompiled with SMSREC_DROP_LOG=1): the new function bodies
      equal the old ones with the dropped functions taken out, byte for byte; the dispatch lists the old entries
      minus the dropped ones
Coverage files: SMS_COVERAGE=<file> on a run (Tools/lockstep.sh and Tools/compare_builds.sh write coverage.txt), one
"BANK OFFSET" line per function entry that ran. func_XXXX below $8000 = the bank its slot holds at reset, func_XXXX_bN
= bank N; a slot-2 func_XXXX without a bank matches that offset in any bank."""
import glob
import os
import re
import sys


def coverage(files):
    hit = {}
    for c in files:
        for line in open(c):
            b, o = line.split()
            hit.setdefault((int(b), int(o, 16)), set()).add(c)
    return hit


def keys_of(addr, bank, hit):
    if bank is not None:
        return [(bank, addr & 0x3FFF)]
    if addr < 0x8000:
        return [(addr >> 14, addr & 0x3FFF)]
    return [k for k in hit if k[1] == (addr & 0x3FFF)]


def ran(log, covs):
    hit = coverage(covs)
    n = runs = 0
    for line in open(log, encoding="utf-8", errors="replace"):
        m = re.match(r"\[cg_emit\] dropped (func_([0-9A-F]{4})(?:_b(\d+))?) \((\d+) bytes", line)
        if not m:
            continue
        n += 1
        where = [k for k in keys_of(int(m.group(2), 16), int(m.group(3)) if m.group(3) else None, hit) if k in hit]
        if where:
            runs += 1
            print("RAN  %-16s %7s bytes  in %d coverage files (bank %d)" % (m.group(1), m.group(4), len(hit[where[0]]), where[0][0]))
    print("%d dropped functions, %d of them ran in %d coverage files" % (n, runs, len(covs)))
    return runs == 0


def lost(old, new, covs):
    names = lambda f: set(re.findall(r"(func_[0-9A-F]{4}(?:_b\d+)?)\(\);", open(f, encoding="utf-8").read()))
    gone = sorted(names(old) - names(new))
    hit = coverage(covs)
    runs = 0
    for n in gone:
        m = re.match(r"func_([0-9A-F]{4})(?:_b(\d+))?", n)
        files = set()
        for k in keys_of(int(m.group(1), 16), int(m.group(2)) if m.group(2) else None, hit):
            files |= hit.get(k, set())
        runs += bool(files)
        print("%-16s %s" % (n, ("RAN in %d of %d coverage files" % (len(files), len(covs))) if files else "never ran"))
    print("lost %d, ran %d" % (len(gone), runs))
    return runs == 0


def kept(a, b):
    bad = 0
    for g in sorted(os.listdir(b)):
        log = os.path.join(b, g, "recomp.log")
        if not os.path.isfile(log) or not os.path.isdir(os.path.join(a, g)):
            continue
        dropped = set(re.findall(r"^\[cg_emit\] dropped (\S+) \(", open(log, encoding="utf-8", errors="replace").read(), re.M))

        def bodies(d):
            out = []
            for f in sorted(glob.glob(os.path.join(d, g, "generated", "*_full_*.c"))) or \
                    glob.glob(os.path.join(d, g, "generated", "*_full.c")):
                t = open(f, "rb").read().decode("utf-8", "replace")
                starts = [mm.start() for mm in re.finditer(r"^void (\w+)\(void\)\{", t, re.M)]
                for i, s in enumerate(starts):
                    e = starts[i + 1] if i + 1 < len(starts) else len(t)
                    out.append((re.match(r"void (\w+)", t[s:]).group(1), t[s:e]))
            return out

        def entries(d):
            f = glob.glob(os.path.join(d, g, "generated", "*_dispatch.c"))[0]
            return set(re.findall(r"(func_\w+|vec_\w+|rst_\w+)\(\);", open(f, encoding="utf-8").read()))

        same = [(n, x) for n, x in bodies(a) if n not in dropped] == bodies(b)
        dis = entries(a) - dropped == entries(b)
        bad += not (same and dis)
        print("%-24s dropped %3d  kept bodies %s  dispatch %s" % (g, len(dropped), "same" if same else "DIFFER", "ok" if dis else "DIFFER"))
    print("games with a problem:", bad)
    return bad == 0


def main():
    a = sys.argv[1:]
    if len(a) >= 3 and a[0] == "ran":
        ok = ran(a[1], a[2:])
    elif len(a) >= 4 and a[0] == "lost":
        ok = lost(a[1], a[2], a[3:])
    elif len(a) == 3 and a[0] == "kept":
        ok = kept(a[1], a[2])
    else:
        sys.exit(__doc__)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
