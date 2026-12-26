"""Build "Miracle Warriors Plus", our own ROM patch, from the user's ROM with WLA-DX.

    python -I Tools/sms/mw_build_patch.py [<Miracle Warriors ROM>] [--no-rom]

Source: Patches/sms/MiracleWarriors/miracle_warriors_plus.asm (our code only). The ROM (No-Intro "Miracle
Warriors - Seal of The Dark Lord (USA, Europe, Brazil) (En)", CRC32 0E333B6E; found in ROMs/ by CRC when
not given) is padded to 512 KB with $FF and used as the WLA-DX background image. Then, as
gv_build_patch.py does (its functions are used here):
  - checks: 512 KB, header checksum (the BIOS rule), and lists every changed range inside the original 256 KB
  - writes build/Miracle Warriors Plus.ips and .bps and verifies both by applying them
  - writes the patched ROM to ROMs/sms/Patched/ (not with --no-rom), for Games/sms/miracle-warriors-plus
  - copies the .ips / .bps + a player's readme to ROMs/sms/Patches/Miracle Warriors/Miracle Warriors Plus/
    (git-ignored) and to Patches/sms/MiracleWarriors/dist/ (COMMITTED: the release ships them)
  - keeps "# ROM CRC32 XXXXXXXX" in Games/sms/miracle-warriors-plus/game.toml up to date
"""
import sys, os, re, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.dirname(HERE))   # Tools/sms, Tools (apply_patch)
import apply_patch, sms_checksum
from gv_build_patch import crc, run, ensure_wla, make_ips, make_bps, patch_version, write_version_inc

ROOT = os.path.dirname(os.path.dirname(HERE))
SRC_DIR = os.path.join(ROOT, 'Patches', 'sms', 'MiracleWarriors')
ASM = 'miracle_warriors_plus.asm'
OUT_DIR = os.path.join(SRC_DIR, 'build')
NAME = 'Miracle Warriors Plus'
ROM_NAME = 'Miracle Warriors - Seal of The Dark Lord (USA, Europe, Brazil) (En) [Miracle Warriors Plus].sms'
CRC_ORIG = 0x0E333B6E
ORIG_SIZE = 0x40000
SIZE = 0x80000
README = """MIRACLE WARRIORS PLUS
=====================

A patch for "Miracle Warriors - Seal of the Dark Lord" (Sega Master System): a Pause menu with a
party STATS page and an OPTIONS page. Every option starts at the original game's behaviour.

Version:    %(version)s (also in the game: OPTIONS, page OTHER)
Base ROM:   Miracle Warriors - Seal of The Dark Lord (USA, Europe, Brazil) (En).sms
            256 KB, CRC32 %(crc_src)08X (No-Intro). Use the original, unpatched ROM.
Result:     512 KB, CRC32 %(crc_dst)08X, header checksum $%(sum)04X (valid for the real BIOS).

Apply "Miracle Warriors Plus.bps" (it refuses a wrong base ROM) or "Miracle Warriors Plus.ips" with
any IPS / BPS patcher (for example Flips). Only one patch, nothing else to apply first.

Needs battery-backed cartridge RAM (every emulator has it; on hardware a flash cart or board
with 512 KB ROM, the Sega mapper and battery RAM). Saves of the original game load.

WHAT IS NEW
-----------
GAME = NORMAL / PLUS, the first row of the title screen's OPTIONS:
  NORMAL (the default) is the game as released: every option off and no Pause menu.
  PLUS turns on everything below. A new game takes the setting; a saved game keeps its own (a save without
  any, for example one from the original game, takes the title screen's).

PLUS: PAUSE (START on a controller) while walking on the map, in a town or in a cavern opens the menu:
  STATS     one box per character: level, HP, EXP and what is missing to the next level
  OPTIONS   the OPTIONS pages
  TELEPORT  on the overworld, when it is on: a list of places to go to
Button 2 = choose, button 1 = back; PAUSE goes straight back to the game from anywhere in it.

PAUSE on the title screen opens OPTIONS for the games you start from then on (NEW GAME). In a game
the options are your game's own: they are saved and loaded with it.

SET DEFAULTS (on the page OTHER, or PAUSE on any page) asks first: YES puts every option back to the original
game's (on the title screen: those of a new game; GAME stays).

OPTIONS: the first value of a row is the original game's. The last row is < PAGE >: left / right there
turns the page.
  MULTIPLIERS
    EXPERIENCE            X1, X2 .. X10, X25, X50, X100, X0, X0.5
    GUILDERS, FANGS       the reward of a won battle, the same steps
    DAMAGE OUT            your party's damage: X1, X2 .. X10, X0, X0.5
    DAMAGE IN             the damage your party takes, the same steps
    CHARACTER POINTS      points gained (losses are not changed)
    BATTLES               NORMAL, DOUBLE, NONE, HALF: how often random battles start
  TRAVEL
    WALK SPEED            X1, X2, X4
    TELEPORT              OFF, SEEN, ALL: the castle, the towns and the cavern (SEEN: where you have been)
  HELPERS
    AUTO BATTLE           OFF, EVEN, BEST (below)
    RUN AWAY              NORMAL, ALWAYS: retreating always works
  CHEATS
    INFINITE LIFE         enemies take no HP from your party
    FREE SHOPS            buying takes no guilders
    FREE FANGS            paying or exchanging takes no fangs
  SOUND TEST (the title screen's OPTIONS only)
    SONG, EFFECT          left / right pick the number (8 songs, 31 sound effects), button 2 plays it
    STOP                  button 2 silences everything
  OTHER
    SET DEFAULTS          button 2 asks
    VERSION               this patch's version

AUTO BATTLE
-----------
With EVEN or BEST, PAUSE in a battle makes the party fight by itself, without the menus. Every battle starts
by hand. Button 1 or 2 takes over again: the menu is back in the next round, and PAUSE starts it once more.

One character attacks in a round. That one gets the experience and the enemy's answer:
  EVEN    the lowest level that can win the fight safely attacks, so everybody levels up (if nobody can:
          as BEST)
  BEST    the strongest attacks. No enemy is weak against one of the four, so the strongest is the best
          against all of them; only GUY does eight times his damage to the Skeleton.
Nobody attacks who could die from the enemy's next hit.

White monks, travellers and merchants are talked to instead: killing them costs character points. With your
points below zero the party leaves. Before any other enemy that costs points, and when the next hit could
kill somebody, it stops with a message; PAUSE again goes on.
"""


def find_rom():
    for dp, dn, fn in os.walk(os.path.join(ROOT, 'ROMs')):
        if os.path.basename(dp) in ('Patches',): dn[:] = []; continue
        for f in fn:
            if f.lower().endswith('.sms'):
                p = os.path.join(dp, f)
                if os.path.getsize(p) == ORIG_SIZE and crc(open(p, 'rb').read()) == CRC_ORIG: return p
    raise SystemExit('Miracle Warriors ROM (CRC32 %08X) not found in ROMs/' % CRC_ORIG)


def main(argv):
    args = list(argv); write_rom = True
    if '--no-rom' in args: args.remove('--no-rom'); write_rom = False
    rom_path = args[0] if args else find_rom()
    src = open(rom_path, 'rb').read()
    if crc(src) != CRC_ORIG: raise SystemExit('%s: not the expected ROM (CRC32 %08X)' % (rom_path, CRC_ORIG))
    wla, link = ensure_wla()
    os.makedirs(OUT_DIR, exist_ok=True)
    open(os.path.join(OUT_DIR, 'background.sms'), 'wb').write(src + b'\xFF' * (SIZE - len(src)))
    version = patch_version('miracle_warriors_plus')
    write_version_inc(OUT_DIR, version)
    shutil.copyfile(os.path.join(SRC_DIR, ASM), os.path.join(OUT_DIR, ASM))
    run([wla, '-o', 'mwplus.o', ASM], cwd=OUT_DIR)
    open(os.path.join(OUT_DIR, 'link.txt'), 'w').write('[objects]\nmwplus.o\n')
    log = run([link, '-v', '-S', 'link.txt', 'mwplus.sms'], cwd=OUT_DIR)
    open(os.path.join(OUT_DIR, 'link_log.txt'), 'w').write(log)
    dst = open(os.path.join(OUT_DIR, 'mwplus.sms'), 'rb').read()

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
    print('new banks 16-31: %d bytes not $FF' % sum(1 for b in dst[ORIG_SIZE:] if b != 0xFF))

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

    for rel in (os.path.join(ROOT, 'ROMs', 'sms', 'Patches', 'Miracle Warriors', NAME), os.path.join(SRC_DIR, 'dist')):
        os.makedirs(rel, exist_ok=True)
        shutil.copyfile(pi, os.path.join(rel, NAME + '.ips')); shutil.copyfile(pb, os.path.join(rel, NAME + '.bps'))
        with open(os.path.join(rel, NAME + '.txt'), 'w', encoding='utf-8', newline='\r\n') as f:
            f.write(README % {'crc_src': CRC_ORIG, 'crc_dst': crc(dst), 'sum': c, 'version': version})
    toml = os.path.join(ROOT, 'Games', 'sms', 'miracle-warriors-plus', 'game.toml')
    if os.path.isfile(toml):
        t = open(toml, encoding='utf-8', newline='').read()
        t2 = re.sub(r'# ROM CRC32 [0-9A-F]{8}', '# ROM CRC32 %08X' % crc(dst), t)
        if t2 != t: open(toml, 'w', encoding='utf-8', newline='').write(t2); print('updated %s' % os.path.relpath(toml, ROOT))


if __name__ == '__main__':
    main(sys.argv[1:])
