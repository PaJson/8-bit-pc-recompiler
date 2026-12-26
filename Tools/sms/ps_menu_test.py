"""Phantasy Star Plus: every row of the ROM's own OPTIONS menu, on the title screen and in a game.

usage: python -I Tools/sms/ps_menu_test.py <outdir> [exe dir A] [exe dir B]
  (an exe dir: Tools/sms/ps_map/psplus.py save <dir>; without one the dev tree's build)
One build:  a line for each row the cursor stops at: page, row, label, value before -> after Right, the setting bits
            that changed. Then the rows met going up: they must be the same ones.
Two builds: the rows compared by their label (page and row may differ: those are listed), so a change of the menu's
            order or of the option numbers must leave every label with its own setting.
What a page shows but the cursor passes (VERSION) is listed as "read only". On every page the cursor must get back to
the PAGE row both ways (2026-12-26: it did not on SOUND TEST, the row test took the PAGE row for an option).
Three menus: the title screen's, the one in a game, and the title screen's without the FM driver (no SOUND rows).
Each row is a run of its own (key presses from the start, a dump at the end); 10 at a time, about 20 seconds a build."""
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "ps_map"))
import psplus  # noqa: E402

PAGES = {"title": 7, "game": 6, "nofm": 7}
ROWS = 5                                # OPT_PAGE: the option rows of the window; the PAGE row's number, too
WATCH = {0xC4EA: "C4EA", 0xC4EB: "C4EB", 0xC4EC: "C4EC", 0xC4ED: "C4ED", 0xC4EE: "C4EE", 0xC4EF: "C4EF", 0xC4F8: "C4F8",
         0xDFCC: "song", 0xDFCD: "effect"}
CHARS = {0xC0: " ", 0xE5: ",", 0xE7: ".", 0xEA: "-", 0xE9: "?"}
CHARS.update({0xC1 + i: chr(48 + i) for i in range(10)})
CHARS.update({0xCB + i: chr(65 + i) for i in range(26)})
STEP = 40                               # frames between two presses (a page is drawn a row a frame)


def start(where, out):
    """the presses that open OPTIONS, and the frame it is open at"""
    if where != "game":
        return ["400:D", "406:", "430:D", "436:", "460:B", "466:"], ["555:C4F8=00"] if where == "nofm" else [], 560
    pre = os.path.join(out, "scn")
    subprocess.run([sys.executable, "-I", os.path.join(HERE, "ps_scenario.py"), pre, "--seed", "1", "--frames", "9000", "--map", "4"],
                   check=True, capture_output=True)
    press = [p for p in open(pre + ".press.txt").read().split() if int(p.split(":")[0]) < 4500]
    poke = [p for p in open(pre + ".poke.txt").read().split() if int(p.split(":")[0]) <= 4502] + ["4500:C4EA=81"]
    press += ["4960:P", "4966:", "5210:D", "5216:", "5250:D", "5256:", "5290:B", "5296:"]
    return press, poke, 5400


def run(job):
    exe, rom, out, name, press, poke, f, keys = job
    for k in keys:
        if k == "|":                    # (a page is being drawn)
            f += STEP
            continue
        press = press + ["%d:%s" % (f, k), "%d:" % (f + 6)]
        f += STEP
    d = os.path.join(out, name)
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "p.txt"), "w").write("\n".join(press) + "\n")
    open(os.path.join(d, "k.txt"), "w").write("\n".join(poke) + "\n")
    env = dict(psplus.run_env(), SMS_FIXED_R="1")
    cmd = [exe, rom, "--frames", str(f + 1), "--press-file", "p.txt", "--poke-file", "k.txt", "--dump-frame", str(f), "--dump-out", "m.png"]
    r = subprocess.run(cmd, cwd=d, env=env, capture_output=True, text=True)
    if not os.path.isfile(os.path.join(d, "m.png.ram")):
        sys.exit("%s: no dump\n%s" % (name, r.stderr[-600:]))
    ram = open(os.path.join(d, "m.png.ram"), "rb").read()
    vram = open(os.path.join(d, "m.png.vram"), "rb").read()
    line = lambda y: "".join(CHARS.get(vram[0x3800 + y * 64 + x * 2], "#") for x in range(4, 28))
    return {"page": ram[0x1FC8], "row": ram[0x1FC2], "set": {a: ram[a - 0xC000] for a in WATCH},
            "text": [line(3 + 2 * r) for r in range(ROWS)], "title": line(1).replace("#", "").strip(),
            "miss": [x for x in r.stderr.splitlines() if "[stack]" in x or ("misses" in x and "misses: 0" not in x)]}


def walk(exe, rom, out):
    res = {}
    for where, pages in PAGES.items():
        o = os.path.join(out, where)
        os.makedirs(o, exist_ok=True)
        press, poke, f = start(where, o)
        jobs = {}
        for p in range(pages):
            head = "U" + "R|" * p       # to the PAGE row, then page p
            for n in range(1, ROWS + 2):    # the n-th row down, then changed. The first one stays changed (FONT:
                before = "DR" + "DRL" * (n - 2) if n > 1 else ""        # LETTERS is there with PRISTINE only), the
                jobs[p, n, "a"] = head + before + "D"                   # others not (small letters cannot be read here)
                jobs[p, n, "b"] = head + before + "DR"
                jobs[p, n, "u"] = head + "U" * n                  # the n-th row up
        with ThreadPoolExecutor(10) as ex:
            got = dict(zip(jobs, ex.map(run, [(exe, rom, o, "%d_%d%s" % k, press, poke, f, v) for k, v in jobs.items()])))
        for p in range(pages):
            down, seen, wrong = [], set(), []
            for n in range(1, ROWS + 2):
                a, b = got[p, n, "a"], got[p, n, "b"]
                if a["row"] == ROWS:
                    break
                t, u = [(re.split(r"\s{2,}", x["text"][a["row"]].strip()) + [""])[:2] for x in (a, b)]
                ch = ["%s %02X" % (WATCH[x], a["set"][x] ^ b["set"][x]) for x in WATCH if a["set"][x] != b["set"][x]]
                down.append((a["row"], t[0], t[1], u[1], ", ".join(ch) or "-"))
                seen.add(a["row"])
                if b["row"] != a["row"]:
                    wrong.append("Right moved the cursor from row %d to %d" % (a["row"], b["row"]))
            else:
                wrong.append("Down never gets to the PAGE row")
            up = []
            for n in range(1, ROWS + 2):
                r = got[p, n, "u"]["row"]
                if r == ROWS:
                    break
                up.append(r)
            else:
                wrong.append("Up never gets to the PAGE row")
            first = got[p, 1, "a"]
            read = [(r, first["text"][r]) for r in range(ROWS) if first["text"][r].strip() and r not in seen]
            hidden = [d[0] for d in down if d[0] not in up]       # (LETTERS: there only after FONT was changed)
            res[where, p] = {"title": first["title"], "down": down, "up": up, "read": read, "hidden": hidden, "wrong": wrong,
                             "miss": sum((got[p, n, s]["miss"] for n in range(1, ROWS + 2) for s in "abu"), [])}
    return res


def show(res):
    bad = 0
    for (where, p), r in res.items():
        print("%-5s %d %s" % (where, p + 1, r["title"]))
        for row, label, v0, v1, ch in r["down"]:
            print("        %d  %-19s%-9s -> %-9s %s" % (row, label, v0, v1, ch))
        for row, text in r["read"]:
            print("        %d  %s   read only" % (row, " ".join(text.split())))
        want = [d[0] for d in r["down"] if d[0] not in r["hidden"]][::-1]
        if r["up"] != want:
            bad += 1
            print("        !! going up: rows %s, expected %s" % (r["up"], want))
        for m in r["wrong"] + r["miss"]:
            bad += 1
            print("        !! " + m)
    return bad


def main():
    if not 2 <= len(sys.argv) <= 4 or sys.argv[1].startswith("-"):
        sys.exit(__doc__)
    out, dirs = os.path.abspath(sys.argv[1]), sys.argv[2:] or [None]
    all_res = []
    bad = 0
    for i, d in enumerate(dirs):
        if d:
            os.environ["T_EXEDIR"] = d
        exe, rom = psplus.exe_rom()
        print("== %s" % (d or "the dev tree's build"))
        all_res.append(walk(exe, rom, os.path.join(out, "AB"[i])))
        bad += show(all_res[-1])
    if len(all_res) == 2:
        rows = [{(w, d[1]) if d[1] != "SOUND" else (w, "SOUND", r["title"]): (r["title"], d[0], d[2:]) for (w, p), r in x.items() for d in r["down"]} for x in all_res]
        a, b = rows
        print("== compared by label")
        for k in sorted(set(a) | set(b)):
            if k not in a or k not in b:
                bad += 1
                print("!! only in %s: %s" % ("A" if k in a else "B", k))
            elif a[k][2] != b[k][2]:
                bad += 1
                print("!! %s: %s | %s" % (k, a[k][2], b[k][2]))
            elif a[k][:2] != b[k][:2]:
                print("moved: %s %s: %s row %d -> %s row %d" % (k[0], k[1], a[k][0], a[k][1], b[k][0], b[k][1]))
        print("%d rows in A, %d in B" % (len(a), len(b)))
    print("menu test: %s" % ("%d problems" % bad if bad else "OK"))
    return bad > 0


if __name__ == "__main__":
    sys.exit(main())
