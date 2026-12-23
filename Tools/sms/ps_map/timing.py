"""How long MAP takes: the frames from a button 2 press (MAP, ZOOM) until the screen is finished (VRAM $0000-$3EFF and
CRAM as at the end), found by bisection over dumps. SMS_NO_SAVE runs: the first page of a run makes its tiles.

usage: python -I timing.py <workdir> [exe dir|-] [case,...]
Cases: Palma first / again, Motavia, Dezoris, Palma's ZOOM, Camineet first / again. Prints frames and seconds."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import psplus  # noqa: E402

W = "." * 8
CASES = {   # name: (where, presses, which button 2 press counts (0 = the one choosing MAP), more t_map args)
    "Palma, first": ("map:0", W, 0, []),
    "Palma, again": ("map:0", W + "A..B" + W, 1, []),
    "Motavia, first": ("map:1", W, 0, []),
    "Dezoris, first": ("map:2", W, 0, []),
    "Palma ZOOM (tiles made)": ("map:0", W + "B" + W, 1, []),
    "Camineet, first": ("map:4", W, 0, []),
    "Camineet, again": ("map:4", W + "A..B" + W, 1, []),
}


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    work = os.path.abspath(sys.argv[1])
    os.makedirs(work, exist_ok=True)
    exe, rom = psplus.exe_rom(sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] != "-" else None)
    want = sys.argv[3].split(",") if len(sys.argv) > 3 else list(CASES)
    out = os.path.join(work, "tt.png")

    def run(where, presses, extra, dump=None):
        env = dict(os.environ, T_EXE=exe, T_ROM=rom)
        env.pop("T_EXEDIR", None)
        if dump:
            env["T_DUMP"] = str(dump)
        subprocess.run([sys.executable, "-I", os.path.join(HERE, "t_map.py"), out, where, "", presses] + extra,
                       env=env, capture_output=True)
        return open(out + ".vram", "rb").read()[:0x3F00] + open(out + ".cram", "rb").read()[:32]

    for name in want:
        where, presses, k, extra = CASES[name]
        final = run(where, presses, extra)
        bs = [p for p in open(os.path.join(work, "scn.p2.txt")).read().split() if p.endswith(":B")]
        press = int(bs[k].split(":")[0])
        lo, hi = press, press + 900                 # hi: finished
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if run(where, presses, extra, mid) == final:
                hi = mid
            else:
                lo = mid
        print("%-26s %4d frames (%.1f s)" % (name, hi - press, (hi - press) / 60.0))


if __name__ == "__main__":
    main()
