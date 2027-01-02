#!/usr/bin/env python3
"""Wonder Boy III: PASSWORD MEMORY (Common/sms/WonderBoy3/wb3_pass.c): the page PASSWORDS starts the game with a password, CONTINUE offers them.

  python -I Tools/sms/wb3_pass_test.py <outdir> [exe]          about 15 s; needs the ROM and the built game

1. The secret password (WE5T 0NE and seven zeros, the only one in the ROM) typed in as a player would: what it gives.
2. Starting with it from the page, in the middle of every scenario of wb3_scenario.py (shops, fights, fades, the ending, the title ...): the same state as typed in.
3. Three passwords kept in the file: each of them started with (the game then makes the same one again but for its random bits), and picked with X / Y on CONTINUE, where
   the secret one comes last.
4. A wrong password, typed into the file by hand, stays on the password screen. With the Japanese title it works, too. 150 starts in one run.
5. The page itself in a hidden window, with real keys: A, A starts, from the title and in a game; A only once does not.
Facts: the header of wb3_pass.c, Docs/notes/wonder-boy-3.md "The password"."""
import glob
import os
import random
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import wb3_scenario as W  # noqa: E402

ROM_FILE = (glob.glob(os.path.join(ROOT, "ROMs", "sms", "Wonder Boy III*(USA, Europe).sms")) or sys.exit("no Wonder Boy III ROM in ROMs/sms"))[0]
EXE = os.path.join(ROOT, "Games", "sms", "wonder-boy-3", "build", "WonderBoy3Recomp.exe")
SECRET, FULL = "WE5T0NE", "MKWHWBZTY3J0GP"                     # the ROM takes the second one for the first ($3F26)
KEPT = ("3YGUPYWZE7ZPEW", "W9FD8EZZE7AUUF", "TNJP9NXZE6JL1B")   # the newest first (from the game's church, for three states)
WRONG = "WE5T0NE0000001"
START = 1000                                                    # the game is on by then, for sure: resets, title, password screen, fades
LETTERS = "0123456789ABCDEFGHJKLMNPRTUVWXYZ"
OUT = ""


class Result:
    def __init__(self, err, png):
        self.ram = open(png + ".ram", "rb").read() if os.path.exists(png + ".ram") else None
        m = re.search(r"stopped after (\d+) frames; dispatch misses: (\d+)", err)
        self.bad = [q for q in err.splitlines() if "[stack]" in q or "WARNING" in q or "MISS" in q] + ([] if m and m[2] == "0" else ["frames / misses: %s" % (m and m.groups(),)])
        self.went = re.findall(r"continue with (\w+)", err)      # (wb3_map.c: a game goes on with this password)
        self.chosen = re.findall(r"start with (\w+)", err)
        self.again = re.findall(r"\[wb3_pass\] game (\w+), ours", err)[:1]
        self.err = err

    def state(self):
        """what he has, his place, form and life, the room"""
        r = self.ram
        return r[0xF20:0xF5D], r[0x243:0x248], r[0x24F:0x252], r[0xF87:0xF8C], r[0xF5E:0xF64]


def run(name, s, last, kept=(), extra=(), ini=(), **env):
    d = os.path.join(OUT, name)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(os.path.join(d, "saves"))
    if s:
        s.write(os.path.join(d, "in"))
    with open(os.path.join(d, "test.ini"), "w") as f:
        f.write("password_memory = 1\n" + "".join("%s = 1\n" % o for o in ini))
    if kept:
        with open(os.path.join(d, "saves", os.path.basename(ROM_FILE) + ".passwords"), "w") as f:
            f.write("".join("%s 2027-01-0%d 12:00 HU-MAN 1 0\n" % (pw, 9 - i) for i, pw in enumerate(kept)))
    png, log = os.path.join(d, "last.png"), os.path.join(d, "log.txt")
    e = dict(os.environ, SMS_FIXED_R="0", WB3_QOL_INI="test.ini", WB3_PASS_LOG="1", WB3_MAP_LOG="1", PATH="C:/msys64/ucrt64/bin;" + os.environ["PATH"], SMS_SAVE_DIR=os.path.join(d, "saves"), **env)
    files = ("--press-file", os.path.join(d, "in.press.txt"), "--poke-file", os.path.join(d, "in.poke.txt"), *(() if extra else ("--dump-frame", str(last), "--dump-out", png))) if s else ()
    with open(log, "wb") as f:
        subprocess.run([EXE, ROM_FILE, "--frames", str(last + 1), *files, *extra], cwd=d, env=e, stdout=subprocess.DEVNULL, stderr=f, timeout=90)
    with open(log, encoding="utf-8", errors="replace") as f:
        return Result(f.read(), png)


def typed(pw):
    """CONTINUE, the letters one by one from 0, END"""
    s = W.Run(1)
    s.f = 250
    s.key("B", gap=150)
    s.key("B", gap=200)
    for c in pw:
        n = LETTERS.index(c)
        for _ in range(min(n, 32 - n)):
            s.key("U" if n <= 16 else "D", 4, 14)
        s.key("R", 4, 20)
    for _ in range(14 - len(pw)):
        s.key("R", 4, 16)
    s.f += 20
    s.key("B", gap=START)
    return s


def cut(rom, name, at):
    """a scenario up to a frame: then nobody touches anything"""
    fn, n = W.SCEN[name]
    s = fn(rom, n)
    at = min(at, s.f - 60)
    s.press = [p for p in s.press if p[0] < at] + [(at, "")]
    s.poke = [p for p in s.poke if p[0] < at]
    s.f = at
    return s


def go(rom, name, at, n=0, kept=(), **env):
    s = cut(rom, name, at)
    return run("go_%s_%d_%d%s" % (name, at, n, "_" + env["tag"] if "tag" in env else ""), s, s.f + START, kept, ini=env.get("ini", ()), WB3_PASS_GO="%d:%d" % (s.f, n))


def picked(rom, n):
    """on CONTINUE: Y pressed n times, then END"""
    s = W.Run(1)
    s.f = 250
    s.key("B", gap=150)
    s.key("B", gap=100 + 30 * n)
    s.key("B", gap=START)
    return run("pick%d" % n, s, s.f, KEPT, WB3_PASS_KEYS=str(n))


def main():
    global OUT, EXE
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    OUT, EXE = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]) if len(sys.argv) == 3 else EXE
    rom, bad, rnd = W.Rom(ROM_FILE), [], random.Random(7)

    def check(ok, what):
        if not ok:
            bad.append(what)
    with ThreadPoolExecutor(12) as pool:
        t = typed(SECRET)
        ref = pool.submit(run, "typed", t, t.f)
        starts = {(n, at): pool.submit(go, rom, n, at) for n in W.SCEN for at in (rnd.randint(200, 1400), rnd.randint(1500, 7000))}
        late = [pool.submit(go, rom, "dragons_5", at) for at in (9000, 14000, 19000)]                 # the ending
        kept = [pool.submit(go, rom, "rooms_0", 2500, n, KEPT) for n in (1, 2, 3, 0)]
        picks = [pool.submit(picked, rom, n) for n in range(5)]
        wrong = pool.submit(go, rom, "rooms_0", 2000, 1, (WRONG,))
        japan = [pool.submit(go, rom, "demo", at, 0, (), tag="japan", ini=("japan_title",)) for at in (150, 400, 2100, 4000)]      # (the SEGA logo, the title, the demo)
        many = W.Run(1)
        many.f = 150 * 400
        often = pool.submit(run, "often", many, many.f + START, KEPT, WB3_PASS_GO=",".join("%d:%d" % (300 + 400 * i, i % 4) for i in range(150)), SMS_STATS="1")
        window = ["--window", "2", "--hidden", "--speed", "40"]
        ways = ((0, "Return Return Return", KEPT[:1]), (0, "Return Return Down Up Return F1", ()), (0, "Return Down Down Down Down Return Return", (FULL,)),      # (the cursor begins at the newest one)
                (1, "Return Down Down Return Return", KEPT[1:2]))                                                                                          # (in a game: at the password of this moment)
        menu = [pool.submit(run, "menu%d" % k, cut(rom, "rooms_0", 1900) if game else None, 3000, KEPT, window, WB3_HUD_OPEN="2000", WB3_HUD_PAGE="PASSWORDS",
                            SMS_TEST_KEYS=",".join("2000:%s" % q for q in keys.split())) for k, (game, keys, _) in enumerate(ways)]

        ref = ref.result()
        r = ref.ram
        check(ref.went == [FULL] and not ref.bad, "the secret password typed in: %s %s" % (ref.went, ref.bad))
        check(all(q & 1 for q in r[0xF20:0xF3E]) and (r[0x24F], r[0xF54] // 13, r[0xF48], r[0xF5B], r[0xF5C]) == (0, 8, 99, 4, 15) and sum(r[0xF55 + i] * 10 ** i for i in range(6)) == 983040,
              "the secret password gives something else than the page says")
        for (n, at), f in starts.items():
            q = f.result()
            check(q.state() == ref.state() and q.went[-1:] == [FULL] and not q.bad, "started from %s, frame %d: %s %s" % (n, at, q.went[-1:] or "never there", q.bad[:2] or "another state"))
        for f in late:
            check(f.result().state() == ref.state() and not f.result().bad, "started from the ending: %s" % f.result().bad)
        for n, f in zip((1, 2, 3, 0), kept):
            want = KEPT[n - 1] if n else FULL
            check(f.result().went == [want] and not f.result().bad, "number %d of the list: %s, not %s %s" % (n, f.result().went, want, f.result().bad))
        for n, f in enumerate(picks):
            want = (*KEPT, FULL)[n % 4]
            check(f.result().went == [want] and not f.result().bad, "CONTINUE, Y pressed %d times: %s, not %s %s" % (n, f.result().went, want, f.result().bad))
        q = wrong.result()
        check(not q.went and q.chosen == [WRONG] and q.ram[0xD11C - 0xC000] == 14 and bytes(q.ram[0x1137:0x1145]).decode() == WRONG, "a wrong password: %s" % (q.went or q.bad or "not on the screen"))
        for f in japan:
            check(f.result().state() == ref.state() and not f.result().bad, "with the Japanese title: %s" % (f.result().bad or "another state"))
        q = often.result()
        m = re.search(r"cstack_max=(\d+) restarts=(\d+)", q.err)
        check(len(q.went) == 150 and not q.bad, "150 starts: %d arrived %s" % (len(q.went), q.bad))
        for f, (_, keys, want) in zip(menu, ways):
            check(f.result().went == list(want) and not f.result().bad, "on the page, %s: %s, not %s %s" % (keys, f.result().went, list(want), f.result().bad))
    print("%d starts from everywhere, %d from the list, %d picked on CONTINUE, 150 in one run (C stack %s bytes at most, %s times unwound)" % (len(starts) + len(late), len(kept), len(picks), m and m[1], m and m[2]))
    print("; ".join(bad[:12]) or "all as it should be")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
