"""The 55 MAP cases of Phantasy Star Plus with one build: each case opens MAP somewhere (t_map.py) from a crafted
save and dumps VRAM, CRAM and the save at the end into <outdir>/<case>/ (m.png and its dump files, the .sav).
Compare two builds' folders with cmpcases.py: a change that must not change MAP's pictures gives ALL SAME.

usage: python -I cases.py <outdir> [exe dir|-] [case,...] [--base <sav>]
The save the cases start from is <outdir>/base.sav: the given one, or made by this build (a run with a new save on
Palma's MAP, then one in Camineet: the half-size tiles of both tile sets cached in cartridge RAM). For a second build
give the first build's base.sav, so both start from the same bytes. Each case: every planet quarter seen; the cases
marked first clear the cache key (the tiles are made again), the others use the cache. 4 cases run at a time."""
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import psplus  # noqa: E402

T_MAP = os.path.join(HERE, "t_map.py")
W = "." * 8
CASES = {   # name: (where, presses after MAP opened, first, more t_map arguments)
    "palma1": ("map:0", W, True, []),
    "palma2": ("map:0", W + "A..B" + W, True, []),
    "palma_c": ("map:0", W, False, []),
    "motavia1": ("map:1", W, True, []),
    "dezoris1": ("map:2", W, True, []),
    "palmazoom": ("map:0", W + "B" + W, True, []),
    "motzoom": ("map:1", W + "B" + W, False, []),
    "camineet1": ("map:4", W, True, []),
    "camineet_c": ("map:4", W, False, []),
    "scion1": ("map:13", W, True, ["--poke=4502:C301=00,4502:C302=05,4502:C305=00,4502:C306=05"]),
}
for _k in range(5, 24):
    CASES["map%d" % _k] = ("map:%d" % _k, W, True, [])
_VIS = ["--poke=" + ",".join("4502:C4F%d=FF" % i for i in range(1, 8))]      # every place visited
for _p in range(3):
    for _k in range(1, 9):
        CASES["tour%d_%d" % (_p, _k)] = ("map:%d" % _p, "...." + "R.." * _k + "....", True, _VIS)
CASES["dezzoom"] = ("map:2", W + "B" + W, True, [])
CASES["motzoom1"] = ("map:1", W + "B" + W, True, [])


def t_map(out, where, presses, extra, exe, rom, save_dir):
    env = dict(os.environ, T_EXE=exe, T_ROM=rom, T_SAVE_DIR=save_dir)
    env.pop("T_EXEDIR", None)
    r = subprocess.run([sys.executable, "-I", T_MAP, out, where, "", presses] + extra, env=env,
                       capture_output=True, text=True)
    return r.stdout.strip().replace("\n", " | ")


def main():
    argv, base_arg, args = sys.argv[1:], None, []
    while argv:
        x = argv.pop(0)
        if x == "--base" and argv:
            base_arg = argv.pop(0)
        else:
            args.append(x)
    if not args:
        sys.exit(__doc__)
    out = os.path.abspath(args[0])
    exe, rom = psplus.exe_rom(args[1] if len(args) > 1 and args[1] != "-" else None)
    want = args[2].split(",") if len(args) > 2 else list(CASES)
    sav = os.path.basename(rom) + ".sav"
    os.makedirs(out, exist_ok=True)
    base_file = os.path.join(out, "base.sav")
    if base_arg:
        if os.path.abspath(base_arg) != base_file:
            shutil.copy(base_arg, base_file)
    else:
        d = os.path.join(out, "_base")
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
        for where in ("map:0", "map:4"):
            print("base", where, t_map(os.path.join(d, "m.png"), where, W, [], exe, rom, d))
        shutil.copy(os.path.join(d, sav), base_file)
    base = open(base_file, "rb").read()

    def one(name):
        where, presses, first, extra = CASES[name]
        d = os.path.join(out, name)
        os.makedirs(d, exist_ok=True)
        s = bytearray(base)
        s[0x7800:0x7860] = b"\xff" * 0x60          # the planet records (page 1 $3800-): every quarter seen
        s[0x7860] = 0x07
        if first:
            s[0x3EF0:0x3EF3] = b"\0\0\0"           # the tile cache's key: make the tiles again
        open(os.path.join(d, sav), "wb").write(s)
        return name, t_map(os.path.join(d, "m.png"), where, presses, extra, exe, rom, d)

    with ThreadPoolExecutor(4) as ex:
        for name, res in ex.map(one, want):
            print(name, res)


if __name__ == "__main__":
    main()
