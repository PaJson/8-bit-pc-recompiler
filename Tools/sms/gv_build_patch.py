"""Build "Golvellius Plus", our own ROM patch, from the user's ROM with WLA-DX.

    python -I Tools/sms/gv_build_patch.py [<Golvellius ROM>] [--no-rom]

Source: Patches/sms/Golvellius/golvellius_plus.asm (our code only). The ROM (No-Intro "Golvellius -
Valley of Doom (USA, Europe, Brazil) (En)", CRC32 A51376FE; found in ROMs/ by CRC when not given)
is padded to 512 KB with $FF and used as the WLA-DX background image; wla-z80 + wlalink write the
patched ROM (header + checksum by .SMSHEADER). Then:
  - checks: 512 KB, header checksum (Tools/sms/sms_checksum.py, the BIOS rule), and lists every changed
    range inside the original 256 KB (so nothing changes there by accident)
  - writes Patches/sms/Golvellius/build/Golvellius Plus.ips (RLE records for runs) and .bps (checks the
    source ROM's CRC32 when applied), and verifies both by applying them with Tools/apply_patch.py
  - writes the patched ROM to ROMs/sms/Patched/ (not with --no-rom), for the recompiled build
    Games/sms/golvellius-plus
  - copies the .ips / .bps + a player's readme (.txt) to ROMs/sms/Patches/Golvellius - Valley of Doom/
    Golvellius Plus/ (git-ignored), for other emulators and flash carts, and the same three files to
    Patches/sms/Golvellius/dist/ (COMMITTED: the release ships them; built on GitHub without a ROM)
  - keeps "# ROM CRC32 XXXXXXXX" in Games/sms/golvellius-plus/game.toml up to date (make_release.py)
WLA-DX is the git submodule External/wla-dx (the user's fork); it is built on first use into
External/build/wla-dx with the MSYS2 tool chain (C:/msys64/ucrt64).
"""
import sys, os, hashlib, re, shutil, subprocess, textwrap, tomllib, zlib
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.dirname(HERE))   # Tools/sms (sms_checksum), Tools (apply_patch)
import apply_patch, sms_checksum

ROOT = os.path.dirname(os.path.dirname(HERE))
SRC_DIR = os.path.join(ROOT, 'Patches', 'sms', 'Golvellius')
ASM = 'golvellius_plus.asm'
OUT_DIR = os.path.join(SRC_DIR, 'build')
NAME = 'Golvellius Plus'
ROM_NAME = 'Golvellius - Valley of Doom (USA, Europe, Brazil) (En) [Golvellius Plus].sms'
CRC_ORIG = 0xA51376FE
SIZE = 0x80000
WLA_SRC = os.path.join(ROOT, 'External', 'wla-dx')
WLA_BUILD = os.path.join(ROOT, 'External', 'build', 'wla-dx')
MSYS = r'C:\msys64\ucrt64\bin'
REL_DIR = 'Golvellius Plus'
README = """GOLVELLIUS PLUS
===============

A patch for "Golvellius - Valley of Doom" (Sega Master System): save slots, a title menu and an
OPTIONS page. Every option starts at the original game's behavior, and passwords still work.

Version:    %(version)s, %(date)s (the number is also in the game: OPTIONS, page OTHER)
Base ROM:   Golvellius - Valley of Doom (USA, Europe, Brazil) (En).sms
            256 KB, CRC32 %(crc_src)08X (No-Intro). Use the original, unpatched ROM.
            MD5   %(md5_src)s
            SHA-1 %(sha1_src)s
Result:     512 KB, CRC32 %(crc_dst)08X, header checksum $%(sum)04X (valid for the real BIOS).

%(how_to_apply)s
Needs battery-backed cartridge RAM (every emulator has it; on hardware a flash cart or board
with 512 KB ROM, the Sega mapper and battery RAM).

WHAT IS NEW
-----------
GAME = NORMAL / PLUS, the first row of the title screen's OPTIONS:
  NORMAL (the default) is the game as released: every option off, no Pause menu, no AUTO save, no question at
  Game Over, and CONTINUE asks PASSWORD / SAVE only when a game is already saved.
  PLUS turns on everything below. A new game takes the setting; a saved game keeps its own (a save without
  any takes the title screen's).

Title screen: button 1 shows START / OPTIONS. Button 1 = select, button 2 = back.
  START    -> the original NEW GAME / CONTINUE.
  CONTINUE -> PASSWORD (the original password continues) / SAVE (the save slots).
  Once a game is saved, the cursor starts on CONTINUE, then on SAVE, then on the newest save.
Save slots: AUTO + 5.
  - AUTO is written whenever Winkle tells you the password ("GAME SAVED TO AUTO.").
  - The Pause menu's SAVE: SAVE GAME into slot 1-5.
  - Game Over asks "SAVE THIS GAME?" under the password (you continue at the start house).
  - SAVE page: button 1 on a slot = LOAD / DELETE. A loaded game starts where it was saved.
  - Each slot shows its screen, play time, gold, power and crystals.
The Pause menu: PAUSE (START on a controller) on the overworld opens it.
  STATS    the game's inventory screen (button 1 or 2: back to the menu)
  SAVE     SAVE GAME, slots 1-5
  MAP      the world map (below)
  OPTIONS  the OPTIONS pages, while you play
Button 1 = choose, button 2 = back; PAUSE goes straight back to the game from anywhere in it. In caves and
dungeons PAUSE pauses as before.
OPTIONS: pages (SOUND TEST only on the title screen's); * marks the original game's value. The last row is < PAGE >:
left / right there turns the page. Every save slot keeps its own settings. Title screen -> OPTIONS sets what a new
game starts with; OPTIONS opened from the Pause screen changes the game you are playing (save it to keep them).
SET DEFAULTS (on the page OTHER, or PAUSE on any page) asks first: YES puts every option back to the original
game's (GAME stays).
  MULTIPLIERS
    MONEY                 gold dropped by enemies: X0, X0.5, X1 .. X10, X25, X50, X100 (GOLD MAX still counts)
    DAMAGE OUT            your sword's damage: X0, X0.5, X1 .. X10
    DAMAGE IN             the damage you take: the same steps (healing is not changed)
    DINA'S PAYOUT         what Dina pays: 150 (original) or 2600 gold
  TRAVEL
    WALK SPEED            walking on the overworld: X1, X2, X4
    CAVE DOWN SPEED       walking down in top-down caves X2
  HELPERS
    SWORD REACH           the sword's hit area 4 or 8 pixels larger
    EASY CAVE ENTRY       walk into a cave when HALF of you is over the entrance, or already a QUARTER
                          (at a corner); original: only when you are exactly lined up with it
  CHEATS
    INFINITE LIFE         nothing that touches you takes power
    NO KNOCKBACK          a hit in a dungeon does not throw you back or lock the controls
    FREE SHOPS            shops, Randar and Enny take no gold
    KEEP MONEY ON DEATH   continuing no longer halves your gold
  FIXES
    TEXT FIXES            PASSWARD, three "GOLD" that should be "FIND", DESGINED in the credits
    MAP FIXES             screen C5 gets its own room, H4 the right cave picture (SMS Power fix)
    SWORD HIT FIX         every new swing can hurt (original: often only knocks back)
  SOUND TEST              title screen only: SONG and EFFECT (left / right pick the number, button 1 plays), STOP
  OTHER
    OVERWORLD MUSIC       AUTO (the game's own pick) or THEME 1-5: the overworld songs your sword and shield have
                          unlocked
    SET DEFAULTS          asks first
    VERSION               this patch's version

THE MAP (the Pause menu's MAP): every screen you have seen, in its area's color
(a mark in the upper left corner once you have been inside its cave: white = a cave, black =
Winkle's, white with a black center = a dungeon), your screen blinks. Button 1 on a square: a picture of
that screen (half size, drawn from your ROM) and what is there (the cave's person, item and price,
BOUGHT, the advice text; only for caves you have entered).
Button 1 once more: that screen at full size (button 1 or 2 = back).
Arrows on either page jump to the next screen you have seen. Pause on the map = straight back to the
game. The map is saved with each save slot.

Passwords work as before (passwords from the original game too).
"""


def crc(b): return zlib.crc32(b) & 0xFFFFFFFF


def patch_version(key):
    """our patch's version number: app_info.toml [patches] (the app version in which the patch last changed)"""
    with open(os.path.join(ROOT, 'app_info.toml'), 'rb') as f: v = tomllib.load(f)['patches'][key]
    if not re.fullmatch(r'\d+\.\d+\.\d+', v) or len(v) > 6:
        raise SystemExit('app_info.toml [patches] %s: "%s" is not MAJOR.MINOR.PATCH in at most 6 characters (the menus\' room)' % (key, v))
    return v


HOW_TO_APPLY = ('You need your own ROM file of the game. Choose it and %s in a patch program, for example Rom Patcher JS, which '
                'runs in your browser (https://www.marcrobledo.com/RomPatcher.js/), or Flips (https://github.com/Sir-Walrus/Flips). %s'
                'Only this one patch, nothing else to apply first.')


AI_NOTE = 'Made with the help of AI (Claude Code, by Anthropic).'          # user, 2026-12-26: the readmes and the hack sites' entries say so


def player_readme(text, folder, name, version, src, dst, checksum, ips=True):
    """the readme that goes with a patch (dist/, the release, the packages for hack sites): the build script's own text
    with the numbers filled in, then HISTORY and CREDITS from Patches/sms/<folder>/package.toml"""
    with open(os.path.join(ROOT, 'Patches', 'sms', folder, 'package.toml'), 'rb') as f: info = tomllib.load(f)
    news = info['history']
    if news[0]['version'] != version:
        raise SystemExit('Patches/sms/%s/package.toml: the newest history entry is %s, the patch is %s (app_info.toml)' % (folder, news[0]['version'], version))
    fill = lambda t, **k: textwrap.fill(t, 108, break_long_words=False, break_on_hyphens=False, **k) + '\n'
    bullet = lambda t: fill(t, initial_indent='  - ', subsequent_indent='    ')
    apply_text = 'HOW TO APPLY\n------------\n' + fill(HOW_TO_APPLY % (
        ('"%s.bps" (or the .ips)' if ips else '"%s.bps"') % name,
        'The .bps refuses a wrong ROM, the .ips does not check it. ' if ips else 'The .bps refuses a wrong ROM. '))
    out = text % {'crc_src': crc(src), 'md5_src': hashlib.md5(src).hexdigest(), 'sha1_src': hashlib.sha1(src).hexdigest(), 'crc_dst': crc(dst),
                  'sum': checksum, 'version': version, 'date': news[0]['date'], 'how_to_apply': apply_text}
    out += '\nHISTORY\n-------\n'
    for h in news: out += '%s (%s)\n' % (h['version'], h['date']) + ''.join(bullet(t) for t in h['text'])
    out += '\nCREDITS\n-------\n%s by %s. The newest version, the source code and a PC version of the patched game:\n' % (info['title'], ', '.join(info['authors']))
    out += 'https://github.com/PaJson/8-bit-pc-recompiler\n' + ''.join(bullet(t) for t in info['credits'] + [AI_NOTE])
    return out + '\nThe patch holds our own code, not the game. Pass on the patch, never a patched ROM.\n'


def write_version_inc(out_dir, v):
    """build/version.inc: the number as text for the OPTIONS menu's VERSION line"""
    with open(os.path.join(out_dir, 'version.inc'), 'w', newline='\n') as f:
        f.write('; made by the patch build from app_info.toml [patches]\n'
                '.DEFINE PATCH_VERSION "%s"\n.DEFINE PATCH_VERSION_6 "%6s"\n.DEFINE VERSION_LEN %d\n' % (v, v, len(v)))


def run(cmd, cwd=None, env=None):
    r = subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True)
    if r.returncode:
        sys.stdout.write(r.stdout); sys.stdout.write(r.stderr)
        raise SystemExit('failed: %s' % ' '.join(cmd))
    return r.stdout + r.stderr


def ensure_wla():
    """configure (first use, or when the project folder moved) and build wla-z80 + wlalink"""
    if not os.path.isfile(os.path.join(WLA_SRC, 'CMakeLists.txt')):
        raise SystemExit('External/wla-dx is empty: run  git submodule update --init External/wla-dx')
    env = dict(os.environ)
    if os.path.isdir(MSYS): env['PATH'] = MSYS + os.pathsep + env.get('PATH', '')
    cmake = os.path.join(MSYS, 'cmake.exe') if os.path.isfile(os.path.join(MSYS, 'cmake.exe')) else 'cmake'
    cache = os.path.join(WLA_BUILD, 'CMakeCache.txt')
    if os.path.isfile(cache):
        home = [l.split('=', 1)[1].strip() for l in open(cache, encoding='utf-8', errors='replace') if l.startswith('CMAKE_HOME_DIRECTORY:')]
        if not home or os.path.normcase(os.path.abspath(home[0])) != os.path.normcase(os.path.abspath(WLA_SRC)):
            shutil.rmtree(WLA_BUILD)                    # the project moved: configure again
    if not os.path.isfile(cache):
        os.makedirs(WLA_BUILD, exist_ok=True)
        run([cmake, '-S', WLA_SRC, '-B', WLA_BUILD, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release', '-DCMAKE_C_COMPILER=gcc', '-DWLA_BUILD_DOCS=OFF'], env=env)
    run([cmake, '--build', WLA_BUILD, '--target', 'wla-z80', 'wlalink'], env=env)
    b = os.path.join(WLA_BUILD, 'binaries')
    return os.path.join(b, 'wla-z80.exe'), os.path.join(b, 'wlalink.exe')


def find_rom():
    for dp, dn, fn in os.walk(os.path.join(ROOT, 'ROMs')):
        if os.path.basename(dp) in ('Patches',): dn[:] = []; continue
        for f in fn:
            if f.lower().endswith('.sms'):
                p = os.path.join(dp, f)
                if os.path.getsize(p) == 0x40000 and crc(open(p, 'rb').read()) == CRC_ORIG: return p
    raise SystemExit('Golvellius ROM (CRC32 %08X) not found in ROMs/' % CRC_ORIG)


def make_ips(src, dst):
    """records for every changed run; runs of one value >= 16 bytes become RLE records"""
    out = bytearray(b'PATCH')
    def rec(off, data):
        o = 0
        while o < len(data):
            v = data[o]; r = o
            while r < len(data) and data[r] == v and r - o < 0xFFFF: r += 1
            if r - o >= 16:
                out.extend((off + o).to_bytes(3, 'big') + b'\0\0' + (r - o).to_bytes(2, 'big') + bytes([v])); o = r; continue
            e = o                                       # literal up to the next long run
            while e < len(data) and e - o < 0xFFFF:
                v2 = data[e]; r2 = e
                while r2 < len(data) and data[r2] == v2 and r2 - e < 16: r2 += 1
                if r2 - e >= 16: break
                e = r2
            out.extend((off + o).to_bytes(3, 'big') + (e - o).to_bytes(2, 'big') + data[o:e]); o = e
    o = 0
    while o < len(dst):
        if o >= len(src) or src[o] != dst[o]:
            s = o
            while o < len(dst) and (o >= len(src) or src[o] != dst[o]): o += 1
            rec(s, bytes(dst[s:o]))
        else: o += 1
    return bytes(out + b'EOF')                          # (an offset of $454F46 = "EOF" cannot occur below 512 KB)


def make_bps(src, dst):
    """SourceRead where the bytes are unchanged at the same offset; SourceCopy for anything else that the
    source ROM holds elsewhere (code or data a patch moved or copied), so that no game data is stored in the
    patch; an overlapping TargetCopy for runs of one byte; TargetRead for what is left (our own bytes)."""
    MIN = 6                                              # shortest SourceCopy worth its bytes
    def num(n):
        b = bytearray()
        while True:
            x = n & 0x7F; n >>= 7
            if n == 0: b.append(0x80 | x); return bytes(b)
            b.append(x); n -= 1
    index = {}                                           # MIN bytes -> where the source holds them
    for i in range(len(src) - MIN + 1):
        at = index.setdefault(src[i:i + MIN], [])
        if len(at) < 32: at.append(i)
    out = bytearray(b'BPS1') + num(len(src)) + num(len(dst)) + num(0)
    src_rel = dst_rel = 0
    lit = bytearray()
    def flush():
        nonlocal out, lit
        if lit: out += num((len(lit) - 1) << 2 | 1) + lit; lit = bytearray()
    o = 0; end = len(dst)
    while o < end:
        r = o
        while r < len(src) and r < end and src[r] == dst[r]: r += 1
        if r - o >= 4:
            flush(); out += num((r - o - 1) << 2); o = r; continue
        r = o + 1
        while r < end and dst[r] == dst[o]: r += 1
        if r - o >= 16:                                  # one literal byte, then copy it forward
            lit.append(dst[o]); flush()
            d = o - dst_rel
            out += num((r - o - 2) << 2 | 3) + num(abs(d) << 1 | (d < 0))
            dst_rel = o + (r - o - 1); o = r; continue
        best = 0; best_at = 0
        for i in index.get(dst[o:o + MIN], ()):
            n = MIN
            while i + n < len(src) and o + n < end and src[i + n] == dst[o + n]: n += 1
            if n > best: best, best_at = n, i
        if best >= MIN:
            flush()
            d = best_at - src_rel
            out += num((best - 1) << 2 | 2) + num(abs(d) << 1 | (d < 0))
            src_rel = best_at + best; o += best; continue
        lit.append(dst[o]); o += 1
    flush()
    out += crc(src).to_bytes(4, 'little') + crc(dst).to_bytes(4, 'little')
    out += crc(bytes(out)).to_bytes(4, 'little')
    return bytes(out)


def main(argv):
    args = list(argv); write_rom = True
    if '--no-rom' in args: args.remove('--no-rom'); write_rom = False
    rom_path = args[0] if args else find_rom()
    src = open(rom_path, 'rb').read()
    if crc(src) != CRC_ORIG: raise SystemExit('%s: not the expected ROM (CRC32 %08X)' % (rom_path, CRC_ORIG))
    wla, link = ensure_wla()
    os.makedirs(OUT_DIR, exist_ok=True)
    open(os.path.join(OUT_DIR, 'background.sms'), 'wb').write(src + b'\xFF' * (SIZE - len(src)))
    version = patch_version('golvellius_plus')
    write_version_inc(OUT_DIR, version)
    shutil.copyfile(os.path.join(SRC_DIR, ASM), os.path.join(OUT_DIR, ASM))
    run([wla, '-o', 'gvplus.o', ASM], cwd=OUT_DIR)
    open(os.path.join(OUT_DIR, 'link.txt'), 'w').write('[objects]\ngvplus.o\n')
    log = run([link, '-v', '-S', 'link.txt', 'gvplus.sms'], cwd=OUT_DIR)
    open(os.path.join(OUT_DIR, 'link_log.txt'), 'w').write(log)
    dst = open(os.path.join(OUT_DIR, 'gvplus.sms'), 'rb').read()

    # checks
    if len(dst) != SIZE: raise SystemExit('linked ROM is %d bytes, expected %d' % (len(dst), SIZE))
    c = sms_checksum.compute(dst)
    if c != (dst[0x7FFA] | dst[0x7FFB] << 8): raise SystemExit('header checksum wrong: stored %04X computed %04X' % (dst[0x7FFA] | dst[0x7FFB] << 8, c))
    print('header: size code $%X, checksum $%04X (BIOS rule, whole 512 KB) OK' % (dst[0x7FFF] & 15, c))
    ranges = []; o = 0
    while o < len(src):
        if src[o] != dst[o]:
            s = o
            while o < len(src) and src[o] != dst[o]: o += 1
            ranges.append((s, o - 1))
        else: o += 1
    print('changed inside the original 256 KB: ' + (', '.join('$%05X-$%05X' % r for r in ranges) or 'nothing'))
    used = sum(1 for b in dst[0x40000:] if b != 0xFF)
    print('new banks 16-31: %d bytes not $FF' % used)

    # patches
    ips = make_ips(src, dst); bps = make_bps(src, dst)
    pi = os.path.join(OUT_DIR, NAME + '.ips'); pb = os.path.join(OUT_DIR, NAME + '.bps')
    open(pi, 'wb').write(ips); open(pb, 'wb').write(bps)
    if apply_patch.apply_ips(ips, src) != dst: raise SystemExit('IPS check failed')
    if apply_patch.apply_bps(bps, src, False) != dst: raise SystemExit('BPS check failed')
    print('%s: %d bytes, %s: %d bytes (both re-applied = the linked ROM)' % (os.path.relpath(pi, ROOT), len(ips), os.path.basename(pb), len(bps)))
    print('patched ROM: CRC32 %08X' % crc(dst))
    if write_rom:
        d = os.path.join(ROOT, 'ROMs', 'sms', 'Patched'); os.makedirs(d, exist_ok=True)
        p = os.path.join(d, ROM_NAME); open(p, 'wb').write(dst)
        print('wrote %s' % os.path.relpath(p, ROOT))

    # ready-to-use copy for other emulators / flash carts (git-ignored like all of ROMs/)
    rel = os.path.join(ROOT, 'ROMs', 'sms', 'Patches', 'Golvellius - Valley of Doom', REL_DIR)
    os.makedirs(rel, exist_ok=True)
    shutil.copyfile(pi, os.path.join(rel, NAME + '.ips')); shutil.copyfile(pb, os.path.join(rel, NAME + '.bps'))
    with open(os.path.join(rel, NAME + '.txt'), 'w', encoding='utf-8', newline='\r\n') as f:
        f.write(player_readme(README, 'Golvellius', NAME, version, src, dst, c))
    print('wrote %s (.ips, .bps, .txt)' % os.path.relpath(rel, ROOT))

    # committed copy (Patches/sms/Golvellius/dist/): the release ships it (Tools/make_release.py, also on
    # GitHub, where no ROM is there to build the patch from). Our code bytes + the header checksum only.
    dist = os.path.join(SRC_DIR, 'dist')
    os.makedirs(dist, exist_ok=True)
    for ext in ('.ips', '.bps', '.txt'):
        shutil.copyfile(os.path.join(rel, NAME + ext), os.path.join(dist, NAME + ext))
    print('wrote %s (.ips, .bps, .txt)' % os.path.relpath(dist, ROOT))
    # the game folder's ROM CRC32 (header comment read by make_release.py)
    gt = os.path.join(ROOT, 'Games', 'sms', 'golvellius-plus', 'game.toml')
    if os.path.isfile(gt):
        t = open(gt, encoding='utf-8').read()
        line = '# ROM CRC32 %08X (the patched ROM; written by Tools/sms/gv_build_patch.py)' % crc(dst)
        if re.search(r'^# ROM CRC32 ', t, re.M):
            t2 = re.sub(r'^# ROM CRC32 [0-9A-F]{8} .*$', line, t, count=1, flags=re.M)
        else:
            t2 = t.replace('\n[game]', '\n' + line + '\n\n[game]', 1)
        if t2 != t:
            open(gt, 'w', encoding='utf-8', newline='\n').write(t2)
            print('updated %s: %s' % (os.path.relpath(gt, ROOT), line))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
