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
from gv_build_patch import crc, run, ensure_wla, make_ips, make_bps, patch_version, player_readme, write_version_inc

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

Version:    %(version)s, %(date)s (the number is also in the game: OPTIONS, page OTHER)
Base ROM:   Golden Axe Warrior (USA, Europe, Brazil) (En).sms
            256 KB, CRC32 %(crc_src)08X (No-Intro). Use the original, unpatched ROM.
            MD5   %(md5_src)s
            SHA-1 %(sha1_src)s
Result:     512 KB, CRC32 %(crc_dst)08X, header checksum $%(sum)04X (valid for the real BIOS).

%(how_to_apply)s
Needs battery-backed cartridge RAM (every emulator has it; on hardware a flash cart or board
with 512 KB ROM, the Sega mapper and battery RAM). Saves of the original game load.

WHAT IS NEW
-----------
The title menu has a third entry, OPTIONS. Button 2 or left / right = change, button 1 = back; on - PAGE -
left / right turn the page; PAUSE (START on a controller) asks SET DEFAULTS.
  GAME = NORMAL (the default): the game as released.
  GAME = PLUS: PAUSE pauses as before and the box also shows MAP and OPTIONS. A direction moves the sword
  between them, button 2 chooses; PAUSE or button 1 goes back to the game.
MAP: the rooms you have been in. The world is a square a room, colored by its terrain, with the towns and the
labyrinths you have been inside (yellow once the crystal is yours); a labyrinth's map shows its rooms and doors.
The arrows move the cursor (the line below names a town or an entrance), button 2 shows the next map, button 1
goes back, PAUSE returns to the game. The rooms are kept with each saved game; a save from before has none.
Pages:
  MULTIPLIERS  MONEY (horns), DAMAGE OUT, DAMAGE IN
  TRAVEL       WALK SPEED (X1, X2, X4), TELEPORT (OFF, VISITED, ALL)
  HELPERS      AUTO TORCH (the torch you carry lights a dark room by itself), SWORD WIDTH (4 or 8 pixels more on
               each side), CRYSTAL RETURN (back to the labyrinth's start)
  CHEATS       INFINITE LIFE, INFINITE MAGIC, NO KNOCKBACK, FREE SHOPS, KEEP MONEY ON DEATH, RUST FREE (the
               armor never rusts)
  SOUND TEST   the title screen's only: SONG and EFFECT (left / right pick the number, button 2 plays it), STOP
  OTHER        SET DEFAULTS; below it this patch's VERSION
TELEPORT (VISITED or ALL): on the overworld the pause box has a TELEPORT entry between MAP and OPTIONS. It
lists the towns and, on a second page, the labyrinths (left / right turns). Button 2 goes there, button 1
goes back, PAUSE returns to the game. You arrive in the town, or right below the labyrinth's entrance.
VISITED lists the towns you have walked into and the labyrinths you have been inside, in this saved game.
Every option starts as the original game. A new game takes the title screen's settings; a saved game keeps its
own (a save without one, for example one from the original game, takes the title screen's).
"""


def map_inc(src):
    """the in-ROM MAP's data, derived from the user's ROM (as gaw_map.c decodes it): the terrain of every
    overworld room (from its layout and area tiles), which labyrinth each labyrinth room is in (doors and
    stairs from the start rooms) and its doors, and the map's 8 x 8 tiles (colors: the sprite palette)"""
    def bank(b, a): return b * 0x4000 + (a & 0x3FFF)
    def rle(p, stride, n):              # the game's run-length format, `stride` planes into n bytes
        out = bytearray(n)
        for k in range(stride):
            o = k
            while True:
                c = src[p]; p += 1
                if not c: break
                for i in range(c & 0x7F):
                    if o < n: out[o] = src[p]
                    o += stride
                    if c & 0x80: p += 1
                if not c & 0x80: p += 1
        return p, out
    def layout(r):
        b = 8 + (r * 2 >> 8); o = bank(b, 0x8000 + (r * 2 & 0xFF))
        return rle(bank(b, src[o] | src[o + 1] << 8), 1, 160)[1]
    pal = [src[bank(15, 0x8000 + i)] for i in range(16)]
    p, vram = rle(bank(15, 0x8010), 4, 0x4000)
    meta = rle(p, 2, 0x800)[1]
    def metatile(m):
        n = {}
        for q in range(4):
            w = meta[m * 8 + q * 2] | meta[m * 8 + q * 2 + 1] << 8
            t = w & 0x1FF
            for y in range(8):
                pl = vram[t * 32 + y * 4:t * 32 + y * 4 + 4]
                for x in range(8):
                    c = pal[sum((pl[i] >> x & 1) << i for i in range(4))]
                    n[c] = n.get(c, 0) + 1
        return n
    mts = [metatile(m) for m in range(256)]
    # terrain: 1 grass, 2 forest, 3 water, 4 sand, 5 mountain, 6 snow, 7 stone (the area's colors by share)
    kinds = ((3, (0x3D, 0x38), .45), (6, (0x3F,), .30), (7, (0x2A,), .30), (2, (0x04,), .25),
             (5, (0x01,), .20), (1, (0x0E, 0x09), .35), (4, (0x2F,), .30))
    terrain = bytearray(256)
    for r in range(16, 256):
        n = {}
        for m in layout(r):
            for c, v in mts[m].items(): n[c] = n.get(c, 0) + v
        total = sum(n.values())
        def share(cs): return sum(n.get(c, 0) for c in cs) / total
        for t, cs, least in kinds:
            if share(cs) >= least: break
        else:
            t = max(kinds, key=lambda k: share(k[1]))[0]
        terrain[r] = t
    # labyrinths
    link = [[] for _ in range(256)]
    for i in range(256):
        o = bank(2, 0xB762 + 2 * (256 + i)); t = src[o] | src[o + 1] << 8
        if t < 0x8000 or t == 0xB761: continue
        for k in range(40):
            q = bank(2, t + k)
            if src[q] == 0xC9: break
            if src[q] == 0x1E and src[q + 2:q + 5] == b'\xCD\xFB\x5C':
                to = src[q + 1]; link[i].append(to); link[to].append(i)
    cells = [layout(256 + i) for i in range(256)]
    lab, doors, starts = bytearray(256), bytearray(256), []
    def door(i):       # 1 up, 2 down, 4 left, 8 right: this room's doorways that meet the neighbor's
        c, y, x, m, to = cells[i], i >> 4, i & 15, 0, []
        if c[6] == 0x28 and y > 1 and cells[i - 16][151] in (0x80, 0): m |= 1; to.append(i - 16)
        if c[151] in (0x80, 0) and y < 15 and cells[i + 16][6] == 0x28: m |= 2; to.append(i + 16)
        if c[48] == 0x13 and x > 0 and cells[i - 1][63] == 0x1D: m |= 4; to.append(i - 1)
        if c[63] == 0x1D and x < 14 and cells[i + 1][48] == 0x13: m |= 8; to.append(i + 1)
        return m, to
    for l in range(1, 11):
        start = src[0x6589 + l]; starts.append(start)
        todo = [start]
        while todo:
            i = todo.pop()
            if lab[i]: continue
            lab[i] = l
            doors[i], to = door(i)
            todo += to + link[i]
    # tiles: rows of color digits (sprite palette: 0 black, 3 white, 4 yellow, 5 brown, 8 red, 9 light green,
    # a green, c cyan, e grey)
    def tile(rows):
        assert len(rows) == 8 and all(len(r) == 8 for r in rows), rows
        out = []
        for r in rows:
            v = [int(c, 16) for c in r]
            out += [sum((v[x] >> pl & 1) << (7 - x) for x in range(8)) for pl in range(4)]
        return out
    def square(c): return ['00000000'] + ['0' + c * 7] * 7
    def arch(c): return ['00000000'] + [r.replace('#', c) for r in
                                        ('00####00', '0######0', '0##00##0', '0#0000#0', '0#0000#0', '0#0000#0')] + ['00000000']
    unseen = ['00000000'] * 3 + ['000e0000'] + ['00000000'] * 4
    hero = ['00000000', '00333300', '03888830', '03888830', '03888830', '03888830', '00333300', '00000000']
    cursor = ['33333333'] + ['30000003'] * 6 + ['33333333']
    town = ['00000000', '00088000', '00888800', '08888880', '00333300', '00303300', '00303300', '00000000']
    world = [unseen] + [square(c) for c in '9ac453e'] + [town, arch('e'), arch('4'), hero, cursor]
    def room(m, start=False):
        g = [[0] * 8 for _ in range(8)]
        for y in range(1, 7):
            for x in range(1, 7): g[y][x] = 14
        for bit, pts in ((1, [(3, 0), (4, 0)]), (2, [(3, 7), (4, 7)]), (4, [(0, 3), (0, 4)]), (8, [(7, 3), (7, 4)])):
            if m & bit:
                for x, y in pts: g[y][x] = 14
        if start:
            for y in (3, 4):
                for x in (3, 4): g[y][x] = 4
        return ['%x%x%x%x%x%x%x%x' % tuple(r) for r in g]
    labyrinth = [unseen] + [room(m) for m in range(16)] + [room(0, True), hero, cursor]
    def db(label, data):
        return ['%s:' % label] + ['    .db ' + ','.join('$%02X' % v for v in data[i:i + 16]) for i in range(0, len(data), 16)]
    out = db('Terrain', terrain) + db('LabOf', lab) + db('LabDoors', doors) + db('LabStart', bytes(starts))
    out += db('WorldTiles', sum((tile(t) for t in world), []))
    out += db('LabTiles', sum((tile(t) for t in labyrinth), []))
    out += db('StartTiles', sum((tile(room(doors[i], True)) for i in starts), []))
    return '\n'.join(out) + '\n'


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
    version = patch_version('golden_axe_warrior_plus')
    write_version_inc(OUT_DIR, version)
    shutil.copyfile(os.path.join(SRC_DIR, ASM), os.path.join(OUT_DIR, ASM))
    open(os.path.join(OUT_DIR, 'map.inc'), 'w').write(map_inc(src))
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
            f.write(player_readme(README, 'GoldenAxeWarrior', NAME, version, src, dst, c))
    toml = os.path.join(ROOT, 'Games', 'sms', 'golden-axe-warrior-plus', 'game.toml')
    if os.path.isfile(toml):
        t = open(toml, encoding='utf-8', newline='').read()
        t2 = re.sub(r'# ROM CRC32 [0-9A-F]{8}', '# ROM CRC32 %08X' % crc(dst), t)
        if t2 != t: open(toml, 'w', encoding='utf-8', newline='').write(t2); print('updated %s' % os.path.relpath(toml, ROOT))


if __name__ == '__main__':
    main(sys.argv[1:])
