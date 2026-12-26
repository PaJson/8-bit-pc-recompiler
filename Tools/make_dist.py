"""make_dist.py - a release folder with your ROMs and every game already built, to copy to another PC.

    python -I Tools/make_dist.py [<out dir>] [--saves] [--no-titles] [--no-export] [--msys C:/msys64] [--replace]

<out dir> (default Dist/, git-ignored) gets "<name> v<version>/": the release folder that
Tools/make_release.py makes, plus

  ROMs/<platform>/   your ROMs from ROMs/<platform>/ that a game profile is for (by CRC32, also the
                     base ROMs of patched games); ROMs without a profile are left out
  Games/.../build/   every game built by the release's own Launcher.exe (Build all, the same path as on a
                     player's PC: it also makes the patched ROMs in ROMs/<platform>/Patched/)
  Images/<platform>/ the title screens the launcher captures (unless --no-titles)
  Export/<game>/     every game on its own: program with its own icon, ROM, saves, to copy anywhere (the
                     launcher's Export all, unless --no-export; about 10 MB per game)
  with --saves:      each game's saves/ and *.ini (settings) from your Games/<platform>/<slug>/

The folder holds ROMs and programs made from them: it is for your own PCs only, never for git or a
release. Run again to make it anew: the folder is rebuilt from scratch by make_release.py, which needs
--replace for that, because the saves of whoever played there go with it.
"""
import os, shutil, subprocess, sys, tomllib, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def crc_file(p):
    c = 0
    with open(p, "rb") as f:
        while b := f.read(1 << 20):
            c = zlib.crc32(b, c)
    return c & 0xFFFFFFFF


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    unknown = {a for a in sys.argv[1:] if a.startswith("--")} - {"--saves", "--no-titles", "--no-export", "--msys", "--replace"}
    if unknown:
        sys.exit("%s\nunknown option: %s" % (__doc__, " ".join(sorted(unknown))))
    msys = None
    if "--msys" in sys.argv:
        msys = sys.argv[sys.argv.index("--msys") + 1]
        args = [a for a in args if a != msys]
    out_parent = os.path.abspath(args[0]) if args else os.path.join(ROOT, "Dist")
    with open(os.path.join(ROOT, "app_info.toml"), "rb") as f:
        info = tomllib.load(f)
    dist = os.path.join(out_parent, "%s v%s" % (info["name"], info["version"]))

    # 1. the release folder
    cmd = [sys.executable, "-I", os.path.join(ROOT, "Tools", "make_release.py"), out_parent]
    if msys:
        cmd += ["--msys", msys]
    if "--replace" in sys.argv:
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
    if "--saves" in sys.argv:
        for plat in os.listdir(games):
            for slug in os.listdir(os.path.join(games, plat)):
                gd = os.path.join(ROOT, "Games", plat, slug)
                sd = os.path.join(gd, "saves")
                if os.path.isdir(sd):
                    shutil.copytree(sd, os.path.join(games, plat, slug, "saves"), dirs_exist_ok=True)
                for f in os.listdir(gd) if os.path.isdir(gd) else ():
                    if f.lower().endswith(".ini"):
                        shutil.copy2(os.path.join(gd, f), os.path.join(games, plat, slug, f))
        print("saves and settings copied", flush=True)

    # 4. build every game with the release's launcher (Build all), then capture the title screens
    exe = os.path.join(dist, "Launcher.exe")
    env = dict(os.environ, PATH=os.environ.get("SystemRoot", r"C:\Windows") + r"\System32;" + os.environ.get("SystemRoot", r"C:\Windows"),
               LAUNCHER_AUTO="buildall", LAUNCHER_EXIT_AFTER="1", LAUNCHER_NO_TITLES="1")
    print("> Launcher.exe (Build all)", flush=True)
    r = subprocess.run([exe], cwd=dist, env=env)
    if "--no-titles" not in sys.argv:
        env = {k: v for k, v in env.items() if not k.startswith("LAUNCHER_")}
        env["LAUNCHER_CAPTURE_ONLY"] = "1"
        print("> Launcher.exe (title screens)", flush=True)
        subprocess.run([exe], cwd=dist, env=env)

    # 5. every game as a folder of its own
    exported = 0
    if "--no-export" not in sys.argv:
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
