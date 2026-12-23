"""A MAP page or view change, frame by frame: every frame from 2 before the last press on is dumped (6 runs at a time)
and named:
  before  the picture before the press (400 pixels or fewer differ: the party mark's blink)
  black   all black
  load    the loading screen: everything inside the frame (x 8-247, y 8-183) black, the frame's top line drawn
  final   the picture at the end (400 pixels or fewer differ)
  OTHER   anything else (a half-made screen)
OK when the order is before* (black|load)* final* with no OTHER.

usage: python -I chk_frames.py <outdir> <name> <where> <presses ending in the press> [frames after=120] [t_map args]
  where / presses / t_map args: as t_map.py (e.g. map:0 '....B' = Palma's page, then ZOOM: the full view)
Writes <outdir>/<name>/ (final.png, f<frame>.png dumps, the input files). Prints the runs of names and OK or BAD.
env: T_EXEDIR or T_EXE / T_ROM as t_map.py."""
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import psplus  # noqa: E402

if len(sys.argv) < 5:
    sys.exit(__doc__)
outdir, name, where, presses = sys.argv[1:5]
after = int(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5].isdigit() else 120
extra = [a for a in sys.argv[5:] if not a.isdigit()]
d = os.path.join(os.path.abspath(outdir), name)
shutil.rmtree(d, ignore_errors=True)
os.makedirs(d)
EXE, ROM = psplus.exe_rom()
subprocess.run([sys.executable, "-I", os.path.join(HERE, "t_map.py"), os.path.join(d, "final.png"), where, "", presses]
               + extra, capture_output=True, text=True, check=True)
pfile, kfile = os.path.join(d, "scn.p2.txt"), os.path.join(d, "scn.k2.txt")
press = int([p for p in open(pfile).read().split() if p.split(":")[1]][-1].split(":")[0])


def run(fr):
    out = os.path.join(d, "f%05d.png" % fr)
    subprocess.run([EXE, ROM, "--hidden", "--frames", str(fr + 2), "--press-file", pfile, "--poke-file", kfile,
                    "--dump-frame", str(fr), "--dump-out", out], env=psplus.run_env(), capture_output=True, cwd=d)
    w, h, bpp, rows = psplus.load_png(out)
    return fr, b"".join(bytes(rows[y][x * bpp:x * bpp + 3]) for y in range(h) for x in range(w))


frames = list(range(press - 2, press + after))
with ThreadPoolExecutor(6) as ex:
    res = dict(ex.map(run, frames))


def diff(p, q):
    return sum(p[i:i + 3] != q[i:i + 3] for i in range(0, len(p), 3))


W = 256
first, last = res[frames[0]], res[frames[-1]]


def inside_black(p):
    return all(p[(y * W + x) * 3:(y * W + x) * 3 + 3] == b"\0\0\0" for y in range(8, 184, 2) for x in range(8, 248, 2))


def top_line(p):
    return any(p[(y * W + x) * 3:(y * W + x) * 3 + 3] != b"\0\0\0" for y in range(0, 8) for x in range(8, 248))


seq = []
for f in frames:
    p = res[f]
    if diff(p, last) <= 400:
        s = "final"
    elif diff(p, first) <= 400:
        s = "before"
    elif not any(p):
        s = "black"
    elif inside_black(p) and top_line(p):
        s = "load"
    else:
        s = "OTHER"
    seq.append(s)
runs = []
for s in seq:
    if runs and runs[-1][0] == s:
        runs[-1][1] += 1
    else:
        runs.append([s, 1])
order = {"before": 0, "black": 1, "load": 1, "final": 2}
ok = "OTHER" not in seq and all(order[x] <= order[y] for x, y in zip(seq, seq[1:])) and seq[-1] == "final"
print("%-14s %s  %s" % (name, " ".join("%s x%d" % (s, n) for s, n in runs), "OK" if ok else "BAD"))
