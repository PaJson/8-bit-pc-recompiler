"""Drive Phantasy Star Plus to a place, open MAP and dump the state: boot with Tools/sms/ps_scenario.py (a new game,
the party poked in), warp to a map or a dungeon, walk, PAUSE -> MAP, more presses, dump at the end.

usage: python -I t_map.py <out.png> <map:K | dun:IDX:POS[:DIR]> <moves> [presses] [options]
  map:K          planet or town K (ps_scenario.py --map: 0-2 Palma, Motavia, Dezoris, 4 Camineet, 13 Scion, ...)
  dun:IDX:POS    dungeon IDX at position POS (ps_scenario.py --dungeon), facing DIR (0-3, default 0)
  moves          before MAP, 60 frames apart: U D L R = a step / turn in a dungeon, held 30 frames on a map;
                 '.' = 60 frames
  presses        after MAP opened, 150 frames apart: A = button 1, B = button 2, U D L R, P = PAUSE; '.' = wait
  --no-map       PAUSE only (the Pause menu's MAP is not chosen)
  --hold=R:120[,A:6,...]   held presses after the others        --late=N   N more frames before the dump
  --poke=F:ADDR=VV[,...]   more pokes (frame:address=value; e.g. 4500:C4EA=85 = MAP REVEAL ALL)
Every run pokes GAME = PLUS and BATTLES NONE ($C4EA = $81); a dungeon gets light ($C4C0, $C315).
env: T_EXEDIR (an exe dir, psplus.py) or T_EXE / T_ROM, default the dev tree's build; T_DUMP=F (dump frame F, the
run ends there); T_SAVE_DIR (read and write the save there instead of SMS_NO_SAVE); T_EXTRA (more runner arguments).
Writes <out> and its dump files, <out>.err (the runner's messages) and the input files scn.* next to <out> (two runs
at once need two folders). Prints the runner's exit code, the frames run and its stop / [stack] / miss lines."""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import psplus  # noqa: E402

args = [a for a in sys.argv[1:] if not a.startswith("--")]
if len(args) < 3:
    sys.exit(__doc__)
out, where, moves = os.path.abspath(args[0]), args[1], args[2]
extra = args[3] if len(args) > 3 else ""
EXE, ROM = psplus.exe_rom()
pre = os.path.join(os.path.dirname(out), "scn")
kind, *w = where.split(":")
cmd = [sys.executable, "-I", os.path.join(psplus.ROOT, "Tools", "sms", "ps_scenario.py"), pre, "--seed", "1",
       "--frames", "9000"]
cmd += ["--map", w[0]] if kind == "map" else ["--dungeon", w[0] + ":" + w[1]]
subprocess.run(cmd, check=True, capture_output=True)
press = [p for p in open(pre + ".press.txt").read().split() if int(p.split(":")[0]) < 4500]
poke = [p for p in open(pre + ".poke.txt").read().split() if int(p.split(":")[0]) <= 4502]
poke += ["4500:C4EA=81"]                           # PLUS, BATTLES NONE
for a in sys.argv:
    if a.startswith("--poke="):
        poke += a[7:].split(",")
if kind == "dun":
    poke += ["4501:C4C0=39", "4600:C315=FF", "4502:C30A=%02X" % (int(w[2], 0) if len(w) > 2 else 0)]
f = 4900
for m in moves:
    if m == " ":
        continue
    if m == ".":
        f += 60
        continue
    press += ["%d:%s" % (f, m), "%d:" % (f + (6 if kind == "dun" else 30))]
    f += 60
f += 60
press += ["%d:P" % f, "%d:" % (f + 6)]
f += 250
if "--no-map" not in sys.argv:
    press += ["%d:B" % f, "%d:" % (f + 6)]
f += 300
for m in extra:
    if m != ".":
        press += ["%d:%s" % (f, m), "%d:" % (f + 6)]
    f += 150
for a in sys.argv:                                 # held presses after the others
    if a.startswith("--hold="):
        for h in a[7:].split(","):
            k, n = h.split(":")
            press += ["%d:%s" % (f, k), "%d:" % (f + int(n))]
            f += int(n) + 30
f += 100
for a in sys.argv:
    if a.startswith("--late="):
        f += int(a[7:])
open(pre + ".p2.txt", "w").write("\n".join(press) + "\n")
open(pre + ".k2.txt", "w").write("\n".join(poke) + "\n")
if os.environ.get("T_DUMP"):
    f = int(os.environ["T_DUMP"]) + 2
env = psplus.run_env()
if os.environ.get("T_SAVE_DIR"):
    del env["SMS_NO_SAVE"]
    env["SMS_SAVE_DIR"] = os.environ["T_SAVE_DIR"]
r = subprocess.run([EXE, ROM, "--hidden", "--frames", str(f), "--press-file", pre + ".p2.txt", "--poke-file",
                    pre + ".k2.txt", "--dump-frame", str(f - 2), "--dump-out", out] + os.environ.get("T_EXTRA", "").split(),
                   env=env, capture_output=True, text=True, cwd=os.path.dirname(out))   # runner files land there
open(out + ".err", "w").write(r.stderr)
tail = [ln for ln in r.stderr.splitlines() if "stopped after" in ln or "[stack]" in ln or "miss" in ln.lower()]
print(r.returncode, f, "\n".join(tail[-5:]))
if r.returncode:
    print(r.stderr[-800:])
