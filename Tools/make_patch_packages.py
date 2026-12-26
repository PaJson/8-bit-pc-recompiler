"""Our four ROM patches, packed for hack sites (Romhack Plaza, romhack.ing, SMS Power! ...).

usage: python -I Tools/make_patch_packages.py [<out dir>] [--no-shots] [ps] [gv] [mw] [gaw]

<out dir> (default Dist/ROM patches/, git-ignored) gets "HOW TO PUBLISH.txt" and a folder "<name> v<version>/" for each patch:
  <name> v<version>.zip   the download: the patch (.bps, and .ips where there is one) and README.txt; Phantasy Star Plus also
                          its ROM maker for the FM sound (Python)
  readme.txt              the same README beside the zip: Romhack Plaza shows it on the entry's page
  description.md          the text for the entry's field Description (Markdown)
  entry.txt               the entry's other fields: title, game, kind, version, date, the ROM's checksums, credits
  Screenshots/            256 x 192 pictures, the title screen first (Tools/sms/patch_shots.py: needs the ROMs and the PC
                          builds of the patched games)
Everything comes from the built patches (Patches/sms/<Game>/dist/), app_info.toml [patches] and Patches/sms/<Game>/package.toml:
run Tools/sms/plus_rebuild.sh first if a patch changed. The zip holds no game data; the same version always gives the same files in it (its
own bytes depend on the zlib of the Python that packs it).
With the original ROM in ROMs/ the packed patch is applied once more and the result compared with the readme's CRC32.
A second run writes the files again and removes pictures that are no longer made; anything else in the folders stays."""
import hashlib
import io
import os
import re
import sys
import textwrap
import tomllib
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "Tools"))
sys.path.insert(0, os.path.join(ROOT, "Tools", "sms"))
import apply_patch  # noqa: E402
import check_patch_versions  # noqa: E402
from gv_build_patch import AI_NOTE  # noqa: E402

KEYS = {"ps": "phantasy_star_plus", "gv": "golvellius_plus", "mw": "miracle_warriors_plus", "gaw": "golden_axe_warrior_plus"}
LINK = "https://github.com/PaJson/8-bit-pc-recompiler"
ROM_MAKER = "ROM maker for FM sound"
PUBLISH = """OUR ROM PATCHES, READY FOR HACK SITES
=====================================

Every folder here is one patch, one entry on a site:

  <name> v<version>.zip   the file people download (the patch and its README)
  readme.txt              the same README once more
  description.md          the text for "Description"
  entry.txt               everything else a site asks for, field by field
  Screenshots             pictures in the console's own size, the title screen first

Romhack Plaza (https://romhackplaza.org/) takes hacks for all consoles. You need an account.
  - Upload the zip, and readme.txt as a second file beside it: the site shows it on the page.
  - Three or more screenshots are welcome, in the console's own size (as they are here).
  - No checksums in the description. The site makes them itself: its form asks for your original ROM. Its help does
    not say whether the file leaves your PC for that, so ask there first (entry.txt has the checksums).
  - The download is always the zip, never a patched ROM.
  - Rules: https://community.romhackplaza.org/help/terms/

SMS Power! (https://www.smspower.org/) is the site for Master System fans.
  - Write a post in its Development forum: the description, two or three pictures, the zip as an attachment.
    The people there add good hacks to their list, https://www.smspower.org/Hacks

romhack.ing is another site that takes new hacks: look at its rules there.
romhacking.net keeps its old hacks, but takes no new ones since August 2024.

These patches were made with the help of AI (Claude Code); every readme and entry.txt say so. Romhack Plaza has no rule
against that and marks such entries as "AI-assisted"; SMS Power! has a forum of its own for things made with AI.

A new version of a patch: put the new zip into the same entry, change version and date, and add what is new
(HISTORY in the README).
"""


def crc(b):
    return "%08X" % apply_patch.crc(b)


def find_rom(want):
    for dp, dn, fn in os.walk(os.path.join(ROOT, "ROMs")):
        dn[:] = [d for d in dn if d not in ("Patches", "Patched")]
        for f in fn:
            if f.lower().endswith(".sms"):
                b = open(os.path.join(dp, f), "rb").read()
                if crc(b) == want:
                    return f, b
    return None, None


def make_zip(files, date):
    """a zip in memory with (name, bytes) in this order; the same bytes every time with the same Python (fixed date, fixed attributes)"""
    out = io.BytesIO()
    y, m, d = (int(x) for x in date.split("-"))
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name, data in files:
            i = zipfile.ZipInfo(name, (y, m, d, 12, 0, 0))
            i.compress_type, i.create_system, i.external_attr = zipfile.ZIP_DEFLATED, 0, 0x20
            z.writestr(i, data)
    return out.getvalue()


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data.replace("\r\n", "\n").replace("\n", "\r\n").encode("utf-8") if isinstance(data, str) else data)


def entry_text(info, version, readme, src_name, src, dst, zip_name):
    base = re.search(r"Base ROM:\s+(.+)\n\s+(\d+ \w+), CRC32 (\w+).*\n\s+MD5\s+(\w+)\n\s+SHA-1 (\w+)\nResult:\s+(\d+ \w+), CRC32 (\w+)", readme)
    f = [("Title", info["title"]), ("Game", info["game"]), ("Platform", info["platform"]), ("Genre", info["genre"]), ("Language", info["language"]),
         ("Kind of hack", info["kind"]), ("Status", info["status"]), ("Version", version), ("Release date", info["history"][0]["date"]),
         ("Made by", ", ".join(info["authors"])), ("AI", AI_NOTE), ("Link", LINK), ("In one sentence", info["summary"])]
    wrap = lambda a, b: textwrap.fill(b, 108, initial_indent="%-17s" % a, subsequent_indent=" " * 17, break_long_words=False, break_on_hyphens=False)
    t = "%s v%s\n%s\n\nThe fields of an entry on a hack site. The text for \"Description\" is in description.md.\n\n" % (info["title"], version, "=" * (len(info["title"] + version) + 2))
    t += "\n".join(wrap(a, b) for a, b in f) + "\n\n"
    t += "THE ROM IT IS FOR (\"ROM information\", \"hashes\")\n"
    t += "".join("  %-15s%s\n" % x for x in (("File name", base[1] + "   (No-Intro)"), ("Size", base[2]), ("CRC32", base[3]), ("MD5", base[4]), ("SHA-1", base[5])))
    t += "\nTHE PATCHED ROM\n"
    if dst:
        t += "".join("  %-15s%s\n" % x for x in (("Size", base[6]), ("CRC32", crc(dst)), ("MD5", hashlib.md5(dst).hexdigest()), ("SHA-1", hashlib.sha1(dst).hexdigest())))
    else:
        t += "  %-15s%s\n  %-15s%s\n" % ("Size", base[6], "CRC32", base[7])
    t += "\nCREDITS\n" + "".join(textwrap.fill(c, 108, initial_indent="  - ", subsequent_indent="    ", break_long_words=False, break_on_hyphens=False) + "\n" for c in info["credits"])
    t += "\nWHAT IS NEW IN %s\n" % version
    return t + "".join(textwrap.fill(c, 108, initial_indent="  - ", subsequent_indent="    ", break_long_words=False, break_on_hyphens=False) + "\n" for c in info["history"][0]["text"])


def package(key, out, shots):
    folder, name, _slug = check_patch_versions.PATCHES[KEYS[key]]
    version = tomllib.load(open(os.path.join(ROOT, "app_info.toml"), "rb"))["patches"][KEYS[key]]
    info = tomllib.load(open(os.path.join(ROOT, "Patches", "sms", folder, "package.toml"), "rb"))
    dist = os.path.join(ROOT, "Patches", "sms", folder, "dist")
    readme = open(os.path.join(dist, name + ".txt"), encoding="utf-8").read()
    patches = [(name + e, open(os.path.join(dist, name + e), "rb").read()) for e in (".bps", ".ips") if os.path.isfile(os.path.join(dist, name + e))]
    files = patches + [("README.txt", readme.replace("\n", "\r\n").encode("utf-8"))]
    if info.get("rom_maker"):
        rd = lambda *p: open(os.path.join(ROOT, *p), "rb").read().replace(b"\r\n", b"\n")
        files += [(ROM_MAKER + "/Start.cmd", b'@echo off\r\npython "%~dp0ps_plus_tool.py"\r\nif errorlevel 1 pause\r\n'),
                  (ROM_MAKER + "/ps_plus_tool.py", rd("Tools", "sms", "ps_plus_tool.py")), (ROM_MAKER + "/ps_fm.py", rd("Tools", "sms", "ps_fm.py")),
                  (ROM_MAKER + "/apply_patch.py", rd("Tools", "apply_patch.py"))]
    want_src, want_dst = re.findall(r"^(?:Base ROM:.*\n.*?|Result:.*?)CRC32 ([0-9A-F]{8})", readme, re.M)
    title = "%s v%s" % (name, version)
    d = os.path.join(out, title)
    write(os.path.join(d, title + ".zip"), make_zip(files, info["history"][0]["date"]))

    # the packed patches once more: do they make the ROM that the readme names?
    src_name, src = find_rom(want_src)
    dst, note = None, "the original ROM is not in ROMs/: not applied"
    if src:
        with zipfile.ZipFile(os.path.join(d, title + ".zip")) as z:
            for n, _ in patches:
                p = z.read(n)
                dst = apply_patch.apply_bps(p, src, False) if n.endswith(".bps") else apply_patch.apply_ips(p, src)
                if crc(dst) != want_dst:
                    sys.exit("%s: %s makes CRC32 %s, the readme says %s" % (title, n, crc(dst), want_dst))
        note = "applied from the zip = CRC32 " + want_dst
    write(os.path.join(d, "readme.txt"), readme)
    write(os.path.join(d, "description.md"), info["description"].strip() + "\n")
    write(os.path.join(d, "entry.txt"), entry_text(info, version, readme, src_name, src, dst, title + ".zip"))
    print("%s: zip %d bytes (%s); %s" % (title, os.path.getsize(os.path.join(d, title + ".zip")), ", ".join(n for n, _ in files), note))
    if shots:
        import patch_shots
        s = os.path.join(d, "Screenshots")
        made = {os.path.basename(p) for p in patch_shots.make(key, s)}
        for f in os.listdir(s):
            if f not in made and re.fullmatch(r"\d+ .*\.png", f):
                os.remove(os.path.join(s, f))
        print("  %d pictures: %s" % (len(made), ", ".join(sorted(made))))


def main():
    opts = {a for a in sys.argv[1:] if a.startswith("--")}
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if opts - {"--no-shots"}:
        sys.exit(__doc__)
    keys = [a for a in args if a in KEYS]
    outs = [a for a in args if a not in KEYS]
    if len(outs) > 1:
        sys.exit(__doc__)
    if check_patch_versions.main([]):
        sys.exit("the patches' versions, readmes and files do not fit together: see above")
    out = os.path.abspath(outs[0]) if outs else os.path.join(ROOT, "Dist", "ROM patches")
    write(os.path.join(out, "HOW TO PUBLISH.txt"), PUBLISH)
    for k in keys or KEYS:
        package(k, out, "--no-shots" not in opts)
    print("wrote " + out)


if __name__ == "__main__":
    main()
