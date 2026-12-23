"""Shared parts of the Phantasy Star Plus MAP tests in Tools/sms/ps_map/ (README.md there): paths, the patch's RAM
names, dump files.

An exe dir is a folder with PsPlusRecomp.exe and the patched ROM it was built for (a build refuses any other ROM).
Keep the current build as one before changing the patch, to compare the next build with it:

  python -I Tools/sms/ps_map/psplus.py save <exe dir>

The runner's --dump-out x.png writes x.png and x.png.vram (16 KB), .cram, .ram (8 KB, $C000-$DFFF), .regs (the VDP
registers), .cpu and .psg. The MAP variables are read by name from the .DEFINE lines of the patch source, so a
variable that moves needs no change in the tools."""
import glob
import os
import re
import shutil
import struct
import sys
import zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
GAME = os.path.join(ROOT, "Games", "sms", "ps-plus")
ASM = os.path.join(ROOT, "Patches", "sms", "PhantasyStar", "phantasy_star_plus.asm")
UCRT = "C:/msys64/ucrt64/bin"          # the build's DLLs (SDL2 ...), for an exe outside its build folder


def game_build():
    """(exe, rom) of the dev tree's PS Plus build (game.toml's rom, the CMakeLists' project())."""
    toml = open(os.path.join(GAME, "game.toml"), encoding="utf-8").read()
    rom = re.search(r'^\s*rom\s*=\s*"([^"]+)"', toml, re.M).group(1)
    cml = open(os.path.join(GAME, "CMakeLists.txt"), encoding="utf-8").read()
    exe = re.search(r"^\s*project\(\s*(\w+)", cml, re.M).group(1) + ".exe"
    return os.path.join(GAME, "build", exe), os.path.normpath(os.path.join(GAME, rom))


def exe_rom(d=None):
    """(exe, rom) of an exe dir; no dir: T_EXEDIR, else T_EXE / T_ROM, else the dev tree's build."""
    d = d or os.environ.get("T_EXEDIR")
    exe, rom = game_build()
    if d:
        exe, rom = os.path.join(d, os.path.basename(exe)), os.path.join(d, os.path.basename(rom))
    else:
        exe, rom = os.environ.get("T_EXE", exe), os.environ.get("T_ROM", rom)
    return os.path.abspath(exe), os.path.abspath(rom)        # absolute: the tools run the game in other folders


def save(d):
    exe, rom = game_build()
    os.makedirs(d, exist_ok=True)
    for f in (exe, rom):
        shutil.copy2(f, d)
    print("saved %s and %s in %s" % (os.path.basename(exe), os.path.basename(rom), d))


def run_env(**extra):
    """The runner's environment: no save file, the MSYS2 DLLs on PATH."""
    e = dict(os.environ, SMS_NO_SAVE="1", PATH=UCRT + ";" + os.environ.get("PATH", ""))
    e.update(extra)
    return e


MOVED = os.path.join(ROOT, "Patches", "sms", "PhantasyStar", "build", "moved.inc")   # made by ps_build_patch.py
_defs = None


def defs():
    """{name: value} of the `.DEFINE NAME $XX` / `.DEFINE NAME 12` lines of the patch source (the main file and its
    parts in src/) and of the build's moved.inc (the frame tiles, MT_BLACK, ...: Tools/sms/ps_build_patch.py)."""
    global _defs
    if _defs is None:
        _defs = {}
        parts = sorted(glob.glob(os.path.join(os.path.dirname(ASM), "src", "*.asm")))
        for f in [ASM] + parts + [MOVED]:
            if os.path.isfile(f):
                for m in re.finditer(r"^\s*\.DEFINE\s+(\w+)\s+(\$[0-9A-Fa-f]+|\d+)\b",
                                     open(f, encoding="utf-8", errors="replace").read(), re.M):
                    v = m.group(2)
                    _defs.setdefault(m.group(1), int(v[1:], 16) if v[0] == "$" else int(v))
    return _defs


def ram(dump):
    """read(name or address, size=1) on a dump's RAM ($C000-$DFFF), little-endian."""
    data = open(dump + ".ram", "rb").read()

    def read(a, n=1):
        a = defs()[a] if isinstance(a, str) else a
        return sum(data[a - 0xC000 + k] << (8 * k) for k in range(n))
    return read


def load_png(p):
    """(width, height, bytes per pixel, rows) of an 8-bit RGB / RGBA PNG (what the runner writes)."""
    d = open(p, "rb").read()
    i = 8
    idat = b""
    while i < len(d):
        n, t = struct.unpack(">I4s", d[i:i + 8])
        c = d[i + 8:i + 8 + n]
        if t == b"IHDR":
            w, h, _, ct = struct.unpack(">IIBB", c[:10])
        if t == b"IDAT":
            idat += c
        i += 12 + n
    raw = zlib.decompress(idat)
    bpp = {2: 3, 6: 4}[ct]
    stride = w * bpp
    rows = []
    prev = bytearray(stride)
    o = 0
    for _ in range(h):
        f = raw[o]
        line = bytearray(raw[o + 1:o + 1 + stride])
        o += 1 + stride
        for x in range(stride):
            a = line[x - bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x - bpp] if x >= bpp else 0
            if f == 1:
                line[x] = (line[x] + a) & 255
            elif f == 2:
                line[x] = (line[x] + b) & 255
            elif f == 3:
                line[x] = (line[x] + (a + b) // 2) & 255
            elif f == 4:
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    return w, h, bpp, rows


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "save":
        save(sys.argv[2])
    else:
        sys.exit("usage: python -I Tools/sms/ps_map/psplus.py save <exe dir>")
