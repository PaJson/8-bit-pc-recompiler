"""make_dist.py - a release folder with your ROMs and every game already built, to copy to another PC.

    python -I Tools/make_dist.py [<out dir>] [--zip <release zip>] [--saves] [--saves-from <play folder>]... [--no-titles] [--no-export]
                                 [--msys C:/msys64] [--replace]

<out dir> (default Dist/, git-ignored) gets "<name> v<version>/": the release folder that
Tools/make_release.py makes (with --zip: a finished release zip, e.g. the published one, unpacked), plus

  ROMs/<platform>/   your ROMs from ROMs/<platform>/ that a game profile is for (by CRC32, also the
                     base ROMs of patched games); ROMs without a profile are left out
  Games/.../build/   every game built by the release's own Launcher.exe (Build all, the same path as on a
                     player's PC: it also makes the patched ROMs in ROMs/<platform>/Patched/)
  Images/<platform>/ the title screens the launcher captures (unless --no-titles)
  Export/<game>/     every game on its own: program with its own icon, ROM, saves, to copy anywhere (the
                     launcher's Export all, unless --no-export; about 10 MB per game)
  with --saves:      each game's saves/ and *.ini (settings) from your Games/<platform>/<slug>/
  with --saves-from: the same from a folder somebody played in, e.g. the Dist folder of the last version: its Games/
                     and its Export/. Of all these places the one played last wins, game by game, always with all its files

The folder holds ROMs and programs made from them: it is for your own PCs only, never for git or a
release. Run again to make it anew: the folder is rebuilt from scratch by make_release.py, which needs
--replace for that, because the saves of whoever played there go with it.
"""
import glob, os, shutil, subprocess, sys, time, tomllib, zipfile, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def crc_file(p):
    c = 0
    with open(p, "rb") as f:
        while b := f.read(1 << 20):
            c = zlib.crc32(b, c)
    return c & 0xFFFFFFFF


def export_names(rom, slug):
    """the names the launcher may give a game's folder in Export/ (launcher.c: export_stem, export_short)"""
    stem = os.path.splitext(rom)[0]
    if stem.endswith(" Plus]") and "[" in stem:
        stem = stem[stem.rindex("[") + 1:-1]
    short = stem
    for cut in (" - ", " (", " ["):
        short = short.split(cut)[0]
    return [stem, short, slug]


def played(folder, plat, slug, rom, names):
    """[(what, {name in the game's folder: file})]: the saves and settings of a game in a play folder"""
    out = []
    g = os.path.join(folder, "Games", plat, slug)
    files = {os.path.relpath(os.path.join(d, f), g).replace(os.sep, "/"): os.path.join(d, f) for d, _, fs in os.walk(os.path.join(g, "saves")) for f in fs}
    files.update({os.path.basename(p): p for p in glob.glob(os.path.join(glob.escape(g), "*.ini"))})
    out.append(("Games", files))
    for n in names:
        e = os.path.join(folder, "Export", n)
        old = n + os.path.splitext(rom)[1]                    # the ROM's name there: the saves are named after it
        if not os.path.isfile(os.path.join(e, old)):
            continue
        files = {"saves/" + rom + f[len(old):]: os.path.join(e, f) for f in os.listdir(e) if f.startswith(old + ".")}
        files.update({f: os.path.join(e, f) for f in os.listdir(e) if f.lower().endswith(".ini")})
        out.append(("Export", files))
    return [(w, f) for w, f in out if f]


def copy_played(games, folders):
    """into the new Games/: for every game the files of the place where it was played last"""
    roms = {}
    for t in glob.glob(os.path.join(glob.escape(games), "*", "*", "game.toml")):
        with open(t, "rb") as f:
            plat, slug = os.path.normpath(t).split(os.sep)[-3:-1]
            roms[plat, slug] = tomllib.load(f)["release"]["rom_name"]
    for (plat, slug), rom in sorted(roms.items()):
        names = export_names(rom, slug)
        if sum(export_names(r, s)[1] == names[1] for (p, s), r in roms.items()) > 1:
            del names[1]                                      # "Phantasy Star" is not one game: the launcher takes the slug then
        found = [(max(os.path.getmtime(p) for p in files.values()), "%s of %s" % (what, folder), files)
                 for folder in folders for what, files in played(folder, plat, slug, rom, names)]
        if not found:
            continue
        found.sort(key=lambda x: -x[0])                       # (equal: the first folder named)
        when, where, files = found[0]
        for name, p in files.items():
            to = os.path.join(games, plat, slug, *name.split("/"))
            os.makedirs(os.path.dirname(to), exist_ok=True)
            shutil.copy2(p, to)
        def day(t):
            return time.strftime("%Y-%m-%d %H:%M", time.localtime(t))
        print("  %-26s %2d files, played last %s: %s" % (slug, len(files), day(when), where), flush=True)
        same = {name: crc_file(p) for name, p in files.items()}
        for t, w, other in found[1:]:
            n = sum(same.get(name) != crc_file(p) for name, p in other.items())
            if n:
                print("      left out, older: %s, played last %s, %d of its files are different" % (w, day(t), n), flush=True)


def unpack(path, out_parent):
    """a release zip instead of make_release.py; never over a folder that is there"""
    with zipfile.ZipFile(path) as z:
        dist = os.path.join(out_parent, z.namelist()[0].split("/")[0])
        if os.path.exists(dist):
            sys.exit("%s is there already: move it away first (saves in it?)" % dist)
        z.extractall(out_parent)
    print("%s -> %s" % (path, dist), flush=True)
    return dist


def main():
    argv, froms, zipped = [], [], None
    it = iter(sys.argv[1:])
    for a in it:
        if a == "--saves-from":
            froms.append(os.path.abspath(next(it, "")))
            if not os.path.isdir(os.path.join(froms[-1], "Games")):
                sys.exit("--saves-from: no Games folder in %s" % froms[-1])
        elif a == "--zip":
            zipped = os.path.abspath(next(it, ""))
            if not zipfile.is_zipfile(zipped):
                sys.exit("--zip: %s is no zip" % zipped)
        else:
            argv.append(a)
    args = [a for a in argv if not a.startswith("--")]
    unknown = {a for a in argv if a.startswith("--")} - {"--saves", "--no-titles", "--no-export", "--msys", "--replace"}
    if unknown:
        sys.exit("%s\nunknown option: %s" % (__doc__, " ".join(sorted(unknown))))
    msys = None
    if "--msys" in argv:
        msys = argv[argv.index("--msys") + 1]
        args = [a for a in args if a != msys]
    out_parent = os.path.abspath(args[0]) if args else os.path.join(ROOT, "Dist")

    # 1. the release folder
    if zipped:
        dist = unpack(zipped, out_parent)
    else:
        with open(os.path.join(ROOT, "app_info.toml"), "rb") as f:
            info = tomllib.load(f)
        dist = os.path.join(out_parent, "%s v%s" % (info["name"], info["version"]))
        cmd = [sys.executable, "-I", os.path.join(ROOT, "Tools", "make_release.py"), out_parent]
        if msys:
            cmd += ["--msys", msys]
        if "--replace" in argv:
            cmd += ["--replace"]
        print("> " + " ".join(cmd), flush=True)
        if subprocess.run(cmd).returncode:
            sys.exit("make_release.py failed")

    # 2. the ROMs a profile is for (game.toml crc32 / patch_base_crc32 in the release's [release] sections)
    want = {}                                    # platform -> set of CRC32
    games = os.path.join(dist, "Games")
    for plat in os.listdir(games):
        for slug in os.listdir(os.path.join(games, plat)):
            p = os.path.join(games, plat, slug, "game.toml")
            if not os.path.isfile(p):
                continue
            with open(p, "rb") as f:
                t = tomllib.load(f)
            r = t.get("release", {})
            for k in ("crc32", "patch_base_crc32"):
                v = r.get(k) or t.get("game", {}).get(k)
                if v:
                    want.setdefault(plat, set()).add(int(str(v), 16))
    for plat, crcs in want.items():
        src = os.path.join(ROOT, "ROMs", plat)
        if not os.path.isdir(src):
            continue
        n = 0
        for f in sorted(os.listdir(src)):
            p = os.path.join(src, f)
            if os.path.isfile(p) and crc_file(p) in crcs:
                shutil.copy2(p, os.path.join(dist, "ROMs", plat, f))
                n += 1
        print("ROMs/%s: %d ROM(s) copied" % (plat, n), flush=True)

    # 3. saves and settings
    if "--saves" in argv or froms:
        print("saves and settings:", flush=True)
        copy_played(games, froms + ([ROOT] if "--saves" in argv else []))

    # 4. build every game with the release's launcher (Build all), then capture the title screens
    exe = os.path.join(dist, "Launcher.exe")
    env = dict(os.environ, PATH=os.environ.get("SystemRoot", r"C:\Windows") + r"\System32;" + os.environ.get("SystemRoot", r"C:\Windows"),
               LAUNCHER_AUTO="buildall", LAUNCHER_EXIT_AFTER="1", LAUNCHER_NO_TITLES="1",
               SDL_VIDEODRIVER="dummy")                      # no window: somebody may be working on this PC
    print("> Launcher.exe (Build all)", flush=True)
    r = subprocess.run([exe], cwd=dist, env=env)
    if "--no-titles" not in argv:
        env = {k: v for k, v in env.items() if not k.startswith("LAUNCHER_")}
        env["LAUNCHER_CAPTURE_ONLY"] = "1"
        print("> Launcher.exe (title screens)", flush=True)
        subprocess.run([exe], cwd=dist, env=env)

    # 5. every game as a folder of its own
    exported = 0
    if "--no-export" not in argv:
        env = {k: v for k, v in env.items() if not k.startswith("LAUNCHER_")}
        print("> Launcher.exe --export-all", flush=True)
        exported = subprocess.run([exe, "--export-all"], cwd=dist, env=env).returncode

    # 6. report: every game folder with or without its program
    missing = []
    for plat in sorted(os.listdir(games)):
        for slug in sorted(os.listdir(os.path.join(games, plat))):
            b = os.path.join(games, plat, slug, "build")
            built = os.path.isdir(b) and any(f.lower().endswith(".exe") for f in os.listdir(b))
            print("%-8s %s/%s" % ("built" if built else "-", plat, slug))
            if not built:
                missing.append(slug)
    print("%s\n%d game(s) not built%s" % (dist, len(missing), (": " + ", ".join(missing)) if missing else ""))
    if exported:
        print("Export all: at least one game failed (see above)")
    return 1 if r.returncode or exported else 0


if __name__ == "__main__":
    sys.exit(main())
