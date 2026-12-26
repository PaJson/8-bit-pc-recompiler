"""Screenshots of our four Plus patches for their packages (Tools/make_patch_packages.py) and for looking at them.

usage: python -I Tools/sms/patch_shots.py <outdir> [ps|gv|mw|gaw ...]

Each picture is a run of its own: the PC build of the patched ROM (Games/sms/<x>-plus, built before), without a window
and without a save file, key presses and RAM pokes from this file, the picture taken at the last frame (256 x 192, the
console's own size; the F1 menu and the side panel are not in it, so it shows what any emulator shows). About 20 seconds
for all. The pokes only put the game into a state worth showing (a party, places seen); what is on the picture is
drawn by the ROM. Pictures of the game are never committed and never go into a release."""
import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.dirname(os.path.dirname(HERE))
UCRT = "C:/msys64/ucrt64/bin"
SLUG = {"ps": "ps-plus", "gv": "golvellius-plus", "mw": "miracle-warriors-plus", "gaw": "golden-axe-warrior-plus"}


class Route:
    """key presses and pokes, one after the other; f = the frame we are at"""

    def __init__(self, f=0, press=(), poke=(), env=None):
        self.f, self.press, self.poke, self.env = f, list(press), list(poke), dict(env or {})

    def copy(self):
        return Route(self.f, self.press, self.poke, self.env)

    def keys(self, text, step=60):
        """one key a step: U D L R, A = button 1, B = button 2, P = PAUSE, '.' = wait"""
        for k in text:
            if k != ".":
                self.press += ["%d:%s" % (self.f, k), "%d:" % (self.f + 6)]
            self.f += step
        return self

    def wait(self, n):
        self.f += n
        return self

    def set(self, addr, *values):
        self.poke += ["%d:%04X=%02X" % (self.f, addr + i, v) for i, v in enumerate(values)]
        return self


# ---- Phantasy Star Plus ----
def ps_game(where, *pokes):
    """in the game (Tools/sms/ps_scenario.py: a new game with a party of level 20), at frame 4960; $C4EA = PLUS, no battles"""
    kind, *w = where.split(":")
    with tempfile.TemporaryDirectory() as d:
        pre = os.path.join(d, "s")
        subprocess.run([sys.executable, "-I", os.path.join(HERE, "ps_scenario.py"), pre, "--seed", "1", "--frames", "9000"]
                       + (["--map", w[0]] if kind == "map" else ["--dungeon", w[0] + ":" + w[1]]), check=True, capture_output=True)
        press = [p for p in open(pre + ".press.txt").read().split() if int(p.split(":")[0]) < 4500]
        poke = [p for p in open(pre + ".poke.txt").read().split() if int(p.split(":")[0]) <= 4502]
    poke += ["4500:%04X=%02X" % p for p in pokes]
    if kind == "dun":
        poke += ["4501:C4C0=39", "4600:C315=FF", "4502:C30A=%02X" % int(w[2], 0)]       # light, the way one looks
    return Route(4960, press, poke)


def ps():
    ALL, OPT, WORDS, FONT = 0x85, 0xC4EA, 0xC4EF, 0xC4EE      # PLUS + BATTLES NONE + MAP REVEAL ALL
    yield "Title screen", Route(395)
    yield "Options", ps_game("map:4", (OPT, 0x81)).keys("P...DDB....URR..").wait(160)
    yield "Map of a cave", ps_game("dun:0x04:0xD8:0", (OPT, ALL)).keys("P...B.....").wait(150)
    yield "Map of a town", ps_game("map:4", (OPT, ALL)).keys("P...B.....").wait(400)
    yield "Map of a planet", ps_game("map:1", (OPT, ALL)).keys("P...B.....").wait(500)
    yield "Mini map", ps_game("dun:0x04:0xD8:0", (OPT, 0x8D)).keys("U").wait(120)
    yield "Teleport", ps_game("map:4", (OPT, 0x81), (WORDS, 0x02)).keys("B..UB..").wait(120)
    yield "Party stats", ps_game("map:4", (OPT, 0x81)).keys("P...DB..").wait(120)
    yield "Full words in another font", ps_game("map:4", (OPT, 0x81), (FONT, 0x03), (WORDS, 0x10)).keys("B..DDB..").wait(120)


# ---- Golvellius Plus ----
def gv_game():
    """on the overworld (L14) by a password: the PC build fills it in (GV_PASSWORD, remember_password); GAME = PLUS"""
    r = Route(400, env={"GV_PASSWORD": "051D121A150D090B19021E0E150B150A141A14041508010A0F12131A04060909"})
    r.press = "400:A 406: 500:A 506: 640:D 646: 700:A 706: 860:A 866: 1000:L 1006: 1100:A 1106:".split()
    r.f = 1500
    return r.set(0xC0D4, 0x02).set(0xC0D2, 0x40).wait(500)                                # (INFINITE LIFE: enemies meanwhile)


def gv():
    yield "Title screen", Route(395)
    yield "Options", Route(400).keys("A").wait(40).keys("D").wait(20).keys("A.").wait(60).keys("R").wait(60)
    yield "Pause menu", gv_game().keys("P...").wait(60)
    r = gv_game()
    for (h, m, gold, crystals), save in zip(((0x01, 0x42, 0x48, 1), (0x05, 0x17, 0x124, 3), (0x07, 0x55, 0x207, 7)), ("P...DA...A....P..", "P...A...DA....P..", "P...A...DDA....")):
        r.set(0xC0A3, m, h).set(0xC840, gold >> 8, gold & 255).set(0xC847, crystals).keys(save, 80)
        if len(save) > 15 and h != 7:
            r.set(0xC814, 1).wait(400)                                                      # one screen up
    yield "Save slots", r.keys("A....", 80)
    seen, been = bytearray(23), bytearray(23)
    for s in range(182):
        y, x = divmod(s, 13)
        if y >= 6 or (y >= 3 and 4 <= x <= 11) or (y == 5 and x >= 2):
            seen[s >> 3] |= 1 << (s & 7)
            if (s * 7) % 5 in (0, 2) or s == 167:
                been[s >> 3] |= 1 << (s & 7)
    r = gv_game().set(0xCB58, *seen).set(0xCB6F, *been).keys("P...DDA...", 80)
    yield "World map", r.copy().wait(80)
    yield "A screen on the map", r.keys("UA...", 80)


# ---- Miracle Warriors Plus ----
def mw_game(auto=0, teleport=0):
    """on the overworld (the start of rand1.txt gives a name and starts the game) with a party of four; GAME = PLUS"""
    import mw_battles
    press = [x.strip() for x in open(os.path.join(ROOT, "Tools", "test_input", "rand1.txt")) if x[:1].isdigit() and int(x.split(":")[0]) < 2770]
    r = Route(mw_battles.START, press + ["2770:"])
    v = {0xC4EF: auto, 0xC4FD: 1, 0xC4FC: teleport}
    for m, a in enumerate(mw_battles.P1):
        v.update(mw_battles.member(m, **a))
    for a, b in v.items():
        r.set(a, b)
    return r


def mw_battle(foe, **k):
    """... and in a battle against monster number foe (as mw_battles.py does it)"""
    import mw_battles
    rom = open(mw_battles.ROM, "rb").read()
    r = mw_game(**k).wait(mw_battles.FIGHT - mw_battles.START)
    cell = next(t for t in range(80) if rom[0x3C37 + 2 * t] | rom[0x3C38 + 2 * t] << 8 == 0x3C1F)
    o = 7 * 0x4000 + 0x2D8 + 32 * foe
    r.set(0xC443, cell).wait(3).set(0xC443, 0x20).set(0xC15D, foe).set(0xC140, *rom[o:o + 24])
    return r


def mw():
    yield "Title screen", Route(400)
    yield "Options", Route(400).keys("P").wait(100).keys("RRR").wait(60)
    yield "Pause menu", mw_game(teleport=2).wait(160).keys("P..").wait(30)
    yield "Party stats", mw_game().wait(160).keys("P..B..").wait(60)
    yield "Teleport", mw_game(teleport=2).wait(160).keys("P..DDB..").wait(60)
    yield "Auto battle", mw_battle(0x0C, auto=2).wait(300).keys("P").wait(60)      # it stops before a foe that costs points


# ---- Golden Axe Warrior Plus ----
GAW_START = """300:B 310: 500:B 510: 700:B 710: 900:B 910: 1100:D 1105: 1120:D 1125: 1140:D 1145: 1160:L 1165: 1180:D 1185:
1220:B 1225: 1800:B 1805: 1950:B 1955: 2100:B 2105:""".split()


def gaw_game(rooms):
    """a new game (as gaw_suite.sh), GAME = PLUS, then a jump into each of the rooms (0-255 the world, 0x100- the labyrinths)"""
    r = Route(2400, GAW_START).set(0xC0FF, 1).set(0xC0FB, 0)
    for room, lab in rooms:
        r.set(0xC0C0, room & 255, room >> 8).set(0xC037, lab).set(0xC01D, 6).set(0xC0FC, 0x81).wait(170)
    return r.wait(100)


def gaw_rooms(lab):
    """rooms to have been in: a good part of the world (lab 0), or most of labyrinth lab (worked out by the patch build)"""
    if not lab:
        return [(16 * y + x, 0) for y in range(4, 16) for x in range(0, 15) if (3 * x + 5 * y) % 11 and not (y < 7 and x > 9) and not (y > 12 and x < 4)]
    import gaw_build_patch
    inc = gaw_build_patch.map_inc(open(gaw_build_patch.find_rom(), "rb").read())
    n = [int(x, 16) for x in re.findall(r"\$([0-9A-F]{2})", re.search(r"^LabOf:([^:]*)", inc, re.M).group(1))]
    return [(0x100 + i, lab) for i, v in enumerate(n[:256]) if v == lab and i % 7]


def gaw():
    yield "Title screen", Route(6200)
    yield "Options", Route(300).keys("A").wait(340).keys("A").wait(40).keys("D").keys("D").keys("A").wait(60).keys("URR").wait(60)
    yield "Pause box", gaw_game([(0xA5, 0)]).set(0xC0FC, 0x81).keys("P").wait(60)
    yield "World map", gaw_game(gaw_rooms(0) + [(0xA5, 0)]).keys("P").wait(30).keys("B").wait(120)
    yield "Labyrinth map", gaw_game(gaw_rooms(6)).keys("P").wait(30).keys("B").wait(120)
    yield "Teleport", gaw_game([(0xA5, 0)]).set(0xC0FC, 0x81).keys("P").wait(30).keys("R").keys("B").wait(120)


GAMES = {"ps": ps, "gv": gv, "mw": mw, "gaw": gaw}


def program(key):
    """(exe, ROM) of the PC build"""
    d = os.path.join(ROOT, "Games", "sms", SLUG[key])
    rom = re.search(r'^\s*rom\s*=\s*"([^"]+)"', open(os.path.join(d, "game.toml"), encoding="utf-8").read(), re.M).group(1)
    exe = re.search(r"^\s*project\(\s*(\w+)", open(os.path.join(d, "CMakeLists.txt"), encoding="utf-8").read(), re.M).group(1)
    return os.path.join(d, "build", exe + ".exe"), os.path.normpath(os.path.join(d, rom))


def shoot(key, n, title, r, out):
    exe, rom = program(key)
    png = os.path.join(out, "%d %s.png" % (n, title))
    with tempfile.TemporaryDirectory() as d:
        for name, lines in (("p.txt", sorted(r.press, key=lambda x: int(x.split(":")[0]))), ("k.txt", r.poke), ("opt.ini", ["remember_password = 1"])):
            with open(os.path.join(d, name), "w") as f:
                f.write("\n".join(lines) + "\n")
        env = dict(os.environ, SMS_NO_SAVE="1", SMS_FIXED_R="1", PATH=UCRT + ";" + os.environ.get("PATH", ""), GV_QOL_INI="opt.ini", MW_QOL_INI="none.ini",
                   GAW_QOL_INI="none.ini", PS_QOL_INI="none.ini", **r.env)
        p = subprocess.run([exe, rom, "--frames", str(r.f + 1), "--press-file", "p.txt", "--poke-file", "k.txt", "--dump-frame", str(r.f), "--dump-out", "m.png"],
                           cwd=d, env=env, capture_output=True, text=True, errors="replace")
        t = p.stdout + p.stderr
        if not os.path.isfile(os.path.join(d, "m.png")) or "misses: 0" not in t or "[stack]" in t:
            raise SystemExit("%s: %s\n%s" % (SLUG[key], title, t[-800:]))
        os.makedirs(out, exist_ok=True)
        with open(os.path.join(d, "m.png"), "rb") as a, open(png, "wb") as b:
            b.write(a.read())
    return png


def make(key, out, pool=None):
    """all pictures of one patch into the folder out; returns their paths"""
    ex = pool or ThreadPoolExecutor(8)
    jobs = [ex.submit(shoot, key, i + 1, title, r, out) for i, (title, r) in enumerate(GAMES[key]())]
    return [j.result() for j in jobs]


def main():
    args = sys.argv[1:]
    if not args or args[0].startswith("-") or any(k not in GAMES for k in args[1:]):
        sys.exit(__doc__)
    with ThreadPoolExecutor(10) as ex:
        for key in args[1:] or GAMES:
            for p in make(key, os.path.join(os.path.abspath(args[0]), key), ex):
                print(p)


if __name__ == "__main__":
    main()
