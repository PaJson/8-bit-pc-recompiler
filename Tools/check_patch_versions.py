"""Our four ROM patches: do their version numbers, readmes and built files belong together?

usage: python -I Tools/check_patch_versions.py [--since <tag>]      (default: the newest release tag v<x.y.z>)

app_info.toml [patches] holds each patch's version: the app version in which it last changed. The patch builds
(Tools/sms/<x>_build_patch.py) write it into the ROM (OPTIONS, page OTHER: VERSION) and into the readme next to the
built patch (Patches/sms/<Game>/dist/). No ROM is needed here, so the Check workflow can run it on every pull request:
  - the readme names the version of app_info.toml (else the patch was not built again after a change of the number), and
    so does the newest entry of its history (Patches/sms/<Game>/package.toml);
  - the .bps makes the ROM whose CRC32 the readme and the PC build's game.toml name, from the ROM the readme names;
  - no patch is newer than the app on a release (branch release/v... or --release);
  - a patch that differs from the one in the last release has a higher number than that release, and one that does not
    differ kept its number. Skipped without tags (a shallow clone: git fetch --depth=1 origin "refs/tags/*:refs/tags/*").
Prints a line a patch; exit code 1 = something is wrong."""
import os
import re
import subprocess
import sys
import tomllib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATCHES = {   # app_info.toml key: (folder in Patches/sms, name, the PC build's folder in Games/sms)
    "phantasy_star_plus": ("PhantasyStar", "Phantasy Star Plus", "ps-plus"),
    "golvellius_plus": ("Golvellius", "Golvellius Plus", "golvellius-plus"),
    "miracle_warriors_plus": ("MiracleWarriors", "Miracle Warriors Plus", "miracle-warriors-plus"),
    "golden_axe_warrior_plus": ("GoldenAxeWarrior", "Golden Axe Warrior Plus", "golden-axe-warrior-plus"),
}


def num(v):
    return tuple(int(x) for x in v.split("."))


def git(*a):
    r = subprocess.run(["git", "-C", ROOT, *a], capture_output=True)
    return r.stdout if r.returncode == 0 else None


def bps_crcs(b):
    """(source ROM, result) CRC32 of a .bps file: the last 12 bytes are source, target and patch CRC"""
    return int.from_bytes(b[-12:-8], "little"), int.from_bytes(b[-8:-4], "little")


def main(argv):
    release = "--release" in argv
    args = [a for a in argv if a != "--release"]
    since = None
    if args[:1] == ["--since"] and len(args) == 2:
        since = args[1]
    elif args:
        sys.exit(__doc__)
    info = tomllib.load(open(os.path.join(ROOT, "app_info.toml"), "rb"))
    app, versions = info["version"], info.get("patches", {})
    if since is None:
        tags = [t for t in (git("tag", "--list", "v*") or b"").decode().split() if re.fullmatch(r"v\d+\.\d+\.\d+", t)]
        since = max(tags, key=lambda t: num(t[1:])) if tags else None
    old_versions = {}
    if since:
        t = git("show", since + ":app_info.toml")
        if t is None:
            sys.exit("no tag " + since)
        old_versions = tomllib.loads(t.decode("utf-8")).get("patches", {})
    bad = 0
    for key in sorted(set(versions) - set(PATCHES)):
        bad += 1
        print("!! app_info.toml [patches] %s: no such patch" % key)
    for key, (folder, name, slug) in PATCHES.items():
        wrong = []
        v = versions.get(key)
        if not v or not re.fullmatch(r"\d+\.\d+\.\d+", v):
            bad += 1
            print("!! %s: no version in app_info.toml [patches] %s" % (name, key))
            continue
        dist = "Patches/sms/%s/dist/" % folder
        bps = open(os.path.join(ROOT, dist + name + ".bps"), "rb").read()
        txt = open(os.path.join(ROOT, dist + name + ".txt"), encoding="utf-8").read()
        toml = open(os.path.join(ROOT, "Games", "sms", slug, "game.toml"), encoding="utf-8").read()
        src, dst = bps_crcs(bps)
        m = re.search(r"^Version:\s+(\d+\.\d+\.\d+)", txt, re.M)
        if not m or m.group(1) != v:
            wrong.append("the readme says version %s: build it again (sh Tools/sms/plus_rebuild.sh)" % (m.group(1) if m else "-"))
        news = tomllib.load(open(os.path.join(ROOT, "Patches", "sms", folder, "package.toml"), "rb"))["history"][0]["version"]
        if news != v:
            wrong.append("Patches/sms/%s/package.toml: the newest entry of the history is %s" % (folder, news))
        crcs = [int(x, 16) for x in re.findall(r"^(?:Base ROM:.*\n.*?|Result:.*?)CRC32 ([0-9A-F]{8})", txt, re.M)]
        if crcs != [src, dst]:
            wrong.append("the readme's CRC32s are not the .bps file's (%08X -> %08X)" % (src, dst))
        m = re.search(r"^#.*CRC32 ([0-9A-F]{8}) \((?:the patched ROM|the runner)", toml, re.M)
        if not m or int(m.group(1), 16) != dst:
            wrong.append("Games/sms/%s/game.toml names another ROM (%s) than the .bps makes (%08X)" % (slug, m.group(1) if m else "-", dst))
        if release and num(v) > num(app):
            wrong.append("newer than the app (%s)" % app)
        note = ""
        if since:
            old = git("show", "%s:%s%s.bps" % (since, dist, name))
            changed = old != bps
            note = ", %s since %s" % ("changed" if changed else "not changed", since)
            if changed and num(v) <= num(since[1:]):
                wrong.append("changed since %s: it needs a higher number" % since)
            if not changed and key in old_versions and old_versions[key] != v:
                wrong.append("not changed since %s, but the number is another one (%s there)" % (since, old_versions[key]))
        print("%-24s %-7s CRC32 %08X -> %08X%s" % (name, v, src, dst, note))
        for w in wrong:
            print("!! %s: %s" % (name, w))
        bad += len(wrong)
    if not since:
        print("(no release tags here: not compared with the last release)")
    print("patch versions: %s" % ("%d problems" % bad if bad else "OK (app %s)" % app))
    return bad > 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
