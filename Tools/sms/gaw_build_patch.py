"""Build "Golden Axe Warrior Plus", our own ROM patch, from the user's ROM with WLA-DX.

    python -I Tools/sms/gaw_build_patch.py [<Golden Axe Warrior ROM>] [--no-rom]

Source: Patches/sms/GoldenAxeWarrior/golden_axe_warrior_plus.asm (our code only). The ROM (No-Intro
"Golden Axe Warrior (USA, Europe, Brazil) (En)", CRC32 C7DED988; found in ROMs/ by CRC when not given)
is padded to 512 KB and used as the WLA-DX background image; the rest is as in gv_build_patch.py.
"""
import sys, os, re, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.dirname(HERE))   # Tools/sms, Tools (apply_patch)
import apply_patch, sms_checksum
from gv_build_patch import crc, run, ensure_wla, make_ips, make_bps

ROOT = os.path.dirname(os.path.dirname(HERE))
SRC_DIR = os.path.join(ROOT, 'Patches', 'sms', 'GoldenAxeWarrior')
ASM = 'golden_axe_warrior_plus.asm'
OUT_DIR = os.path.join(SRC_DIR, 'build')
NAME = 'Golden Axe Warrior Plus'
ROM_NAME = 'Golden Axe Warrior (USA, Europe, Brazil) (En) [Golden Axe Warrior Plus].sms'
CRC_ORIG = 0xC7DED988
ORIG_SIZE = 0x40000
SIZE = 0x80000
README = """GOLDEN AXE WARRIOR PLUS
=======================

A patch for "Golden Axe Warrior" (Sega Master System): the original game plus options of its own.

Base ROM:   Golden Axe Warrior (USA, Europe, Brazil) (En).sms
            256 KB, CRC32 %(crc_src)08X (No-Intro). Use the original, unpatched ROM.
Result:     512 KB, CRC32 %(crc_dst)08X, header checksum $%(sum)04X (valid for the real BIOS).

Apply "Golden Axe Warrior Plus.bps" (it refuses a wrong base ROM) or "Golden Axe Warrior Plus.ips"
with any IPS / BPS patcher (for example Flips). Saves of the original game load.

The title menu has a third entry, OPTIONS. Button 2 or left / right = change, button 1 = back; on - PAGE -
left / right turn the page; PAUSE (START on a controller) asks SET DEFAULTS.
  GAME = NORMAL (the default): the game as released.
  GAME = PLUS: PAUSE pauses as before and the box also shows MAP and OPTIONS. A direction moves the sword
  between them, button 2 chooses; PAUSE or button 1 goes back to the game. MAP does nothing yet.
Pages:
  MULTIPLIERS  MONEY (horns), DAMAGE OUT, DAMAGE IN
  TRAVEL       WALK SPEED (X1, X2, X4), TELEPORT (OFF, VISITED, ALL)
  HELPERS      INFINITE LIFE, INFINITE MAGIC, NO KNOCKBACK, FREE SHOPS, KEEP MONEY ON DEATH
  EXTRAS       SWORD WIDTH (4 or 8 pixels more on each side), CRYSTAL RETURN (back to the labyrinth's start),
               SET DEFAULTS
TELEPORT (VISITED or ALL): on the overworld the pause box has a TELEPORT entry between MAP and OPTIONS. It
lists the towns and, on a second page, the labyrinths (left / right turns). Button 2 goes there, button 1
goes back, PAUSE returns to the game. You arrive in the town, or right below the labyrinth's entrance.
VISITED lists the towns you have walked into and the labyrinths you have been inside, in this saved game.
Every option starts as the original game. A new game takes the title screen's settings; a saved game keeps its
own (a save without one, for example one from the original game, takes the title screen's).
"""


def find_rom():
    for dp, dn, fn in os.walk(os.path.join(ROOT, 'ROMs')):
        if os.path.basename(dp) in ('Patches',): dn[:] = []; continue
        for f in fn:
            if f.lower().endswith('.sms'):
                p = os.path.join(dp, f)
                if os.path.getsize(p) == ORIG_SIZE and crc(open(p, 'rb').read()) == CRC_ORIG: return p
    raise SystemExit('Golden Axe Warrior ROM (CRC32 %08X) not found in ROMs/' % CRC_ORIG)


def main(argv):
    args = list(argv); write_rom = True
    if '--no-rom' in args: args.remove('--no-rom'); write_rom = False
    rom_path = args[0] if args else find_rom()
    src = open(rom_path, 'rb').read()
    if crc(src) != CRC_ORIG: raise SystemExit('%s: not the expected ROM (CRC32 %08X)' % (rom_path, CRC_ORIG))
    wla, link = ensure_wla()
    os.makedirs(OUT_DIR, exist_ok=True)
    open(os.path.join(OUT_DIR, 'background.sms'), 'wb').write(src + b'\xFF' * (SIZE - len(src)))
    shutil.copyfile(os.path.join(SRC_DIR, ASM), os.path.join(OUT_DIR, ASM))
    run([wla, '-o', 'gawplus.o', ASM], cwd=OUT_DIR)
    open(os.path.join(OUT_DIR, 'link.txt'), 'w').write('[objects]\ngawplus.o\n')
    log = run([link, '-v', '-S', 'link.txt', 'gawplus.sms'], cwd=OUT_DIR)
    open(os.path.join(OUT_DIR, 'link_log.txt'), 'w').write(log)
    dst = open(os.path.join(OUT_DIR, 'gawplus.sms'), 'rb').read()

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

    for rel in (os.path.join(ROOT, 'ROMs', 'sms', 'Patches', 'Golden Axe Warrior', NAME), os.path.join(SRC_DIR, 'dist')):
        os.makedirs(rel, exist_ok=True)
        shutil.copyfile(pi, os.path.join(rel, NAME + '.ips')); shutil.copyfile(pb, os.path.join(rel, NAME + '.bps'))
        with open(os.path.join(rel, NAME + '.txt'), 'w', encoding='utf-8', newline='\r\n') as f:
            f.write(README % {'crc_src': CRC_ORIG, 'crc_dst': crc(dst), 'sum': c})
    toml = os.path.join(ROOT, 'Games', 'sms', 'golden-axe-warrior-plus', 'game.toml')
    if os.path.isfile(toml):
        t = open(toml, encoding='utf-8', newline='').read()
        t2 = re.sub(r'# ROM CRC32 [0-9A-F]{8}', '# ROM CRC32 %08X' % crc(dst), t)
        if t2 != t: open(toml, 'w', encoding='utf-8', newline='').write(t2); print('updated %s' % os.path.relpath(toml, ROOT))


if __name__ == '__main__':
    main(sys.argv[1:])
