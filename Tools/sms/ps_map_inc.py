"""Phantasy Star Plus: the data of the in-game dungeon map (MAP in the Pause menu), from the user's ROM.

Called by ps_build_patch.py; writes assembler for bank 34 (MAP_BANK):
  MapLayouts   the 61 floor layouts of B15_DungeonLayouts (128 bytes a floor, a nibble a cell: high = even cell)
  MapObjects   B03_ObjectData as floor, cell, flag (word), kind (bit 7: a chest hidden at the start, so a
               flag of $FF draws nothing); $FF ends
  MapNameTab   a word per floor -> its names: count, then (count > 1) 128 bytes of a name index a cell (a
               nibble, high = even cell), then each name as length + tiles
  MapTiles     our 20 map tiles (4 bits a pixel, the sprite palette) and MapPalette (16 colors)
The names: every floor is split into 4-connected walkable parts; each dungeon entrance of the TELEPORT
table names the part it lands in, the names spread through stairs and pits (as ps_fly.c areas_init), and a
part's name is the floor-name variant that starts with the dungeon's name, else that name. Parts no
entrance reaches take the floor's first variant.
"""
import re

MAP_BANK = 34
N_FLOORS = 61
# the floor names (ps_automap.c k_floor_name, in the game's font: no apostrophe); variants split by |
FLOOR_NAMES = [
    "Medusa Cave|Gothic Tunnel|Baya Malay Pass", "Triada Prison", "Camineet Warehouse|Abion Warehouse",
    "Medusa Tower B1F", "Medusa Tower 1F", "Medusa Tower 2F", "Medusa Tower 3F", "Medusa Tower 4F",
    "Medusa Tower 5F|Baya Malay Tower B3F", "Medusa Tower 6F|Baya Malay Tower B2F", "Medusa Tower 7F|Baya Malay Tower B1F",
    "Baya Malay Tower 1F", "Baya Malay Tower 2F", "Baya Malay Tower 3F", "Baya Malay Tower 4F", "Baya Malay Tower 5F",
    "Iala Cave B3F|Naula Cave B3F", "Iala Cave B2F|Naula Cave B2F", "Iala Cave B1F|Naula Cave B1F", "Iala Cave 1F|Naula Cave 1F",
    "Baya Malay Prison", "Drasgow Warehouse|Dr. Mads Lab", "Bortevo Pass",
    "Island Tower 1F", "Island Tower 2F", "Island Tower 3F", "Island Tower 4F", "Island Tower 5F",
    "Maharu Cave B2F", "Maharu Cave B1F", "Maharu Cave 1F",
    "Governors Palace B3F", "Governors Palace B2F", "Governors Palace B1F|Path to Governor",
    "Tarzimal Cave B2F", "Tarzimal Cave B1F", "Tarzimal Cave 1F", "Casba Cave B2F", "Casba Cave B1F", "Casba Cave 1F",
    "Skure Tunnel|Twintown Tunnel", "Fort Guaron B1F", "Fort Guaron 1F",
    "Corona Tower 1F", "Corona Tower 2F", "Corona Tower 3F", "Corona Tower 4F",
    "Dezoris Path 1|Dezoris Path 5 B1F|Laconian Shield Cave B5F", "Dezoris Path 2|Dezoris Path 5 1F|Laconian Shield Cave B4F",
    "Dezoris Path 4|Laconian Shield Cave B3F", "Dezoris Path 3|Laconian Shield Cave B2F",
    "Laconian Shield Cave B1F", "Laconian Shield Cave 1F",
    "Air Castle B4F", "Air Castle B3F", "Air Castle B2F", "Air Castle B1F", "Air Castle 1F", "Aeroprism Cave",
    "Credits Dungeon B1F", "Credits Dungeon 1F",
]
HIDDEN_FLAGS = (0xC600, 0xC604)     # chests the new-game routine hides ($FF = no chest until a script says so)
TITLE_MAX = 28                      # the name sits in the top frame of the 32-tile screen

# Palette (sprite palette, CRAM 16-31; SMS colors --BBGGRR) and the tiles. The user is color blind: the
# symbols differ by shape and brightness, not by color alone.
PALETTE = [0x00, 0x15, 0x39, 0x3F, 0x0B, 0x06, 0x3C, 0x0F, 0x2A, 0x03, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00]
PIX = {'k': 0, '.': 1, '#': 2, 'W': 3, 'o': 4, 'b': 5, 'm': 6, 'y': 7, 'g': 8, 'R': 9, 'r': 10}
E = 'kkkkkkkk'                      # every cell keeps a black right column and bottom row: a grid
TILES = {                           # name: 7 rows of 7 pixels (the right column and bottom row are added)
    'BLACK':  ['kkkkkkk'] * 7,
    'FLOOR':  ['.......'] * 7,
    'WALL':   None,                 # solid, no grid line (walls join)
    'SECRET': ['##..##.', '##..##.', '..##..#', '..##..#', '##..##.', '##..##.', '..##..#'],
    'UP':     ['...W...', '..WWW..', '.WWWWW.', 'WWWWWWW', '..WWW..', '..WWW..', '..WWW..'],
    'DOWN':   None,                 # UP upside down
    'DOOR':   ['.ooooo.', '.ooooo.', '.ooooo.', '.ooooW.', '.ooooo.', '.ooooo.', '.ooooo.'],
    'LOCKED': ['.bbbbb.', '.bbkbb.', '.bkkkb.', '.bbkbb.', '.bbkbb.', '.bbbbb.', '.bbbbb.'],
    'MAGIC':  ['.mmmmm.', '.mmWmm.', '.mWWWm.', '.WWWWW.', '.mWWWm.', '.mmWmm.', '.mmmmm.'],
    'XUP':    None,                 # exits (stairs / doors that lead out of the dungeon): on gray
    'XDOWN':  None,
    'XDOOR':  None,
    'CHEST':  ['.......', '.yyyyy.', '.yyyyy.', '.kkykk.', '.yyyyy.', '.yyyyy.', '.......'],
    'OPENED': ['.......', '.......', '.g...g.', '.g...g.', '.g...g.', '.ggggg.', '.......'],
    'EVENT':  ['...W...', '..WWW..', '..WWW..', '...W...', '...W...', '.......', '...W...'],
    'PIT':    ['.......', '..rrr..', '.rkkkr.', '.rkkkr.', '.rkkkr.', '..rrr..', '.......'],
    'YOU_N':  ['WWWWWWW', 'WWWRWWW', 'WWRRRWW', 'WRRRRRW', 'WWRRRWW', 'WWRRRWW', 'WWWWWWW'],
    'YOU_E': None, 'YOU_S': None, 'YOU_W': None,
}
TILE_ORDER = ['BLACK', 'FLOOR', 'WALL', 'SECRET', 'UP', 'DOWN', 'DOOR', 'LOCKED', 'MAGIC', 'XUP', 'XDOWN', 'XDOOR',
              'CHEST', 'OPENED', 'EVENT', 'PIT', 'YOU_N', 'YOU_E', 'YOU_S', 'YOU_W']


def _tiles():
    t = dict(TILES)
    t['DOWN'] = t['UP'][::-1]
    gray = lambda rows: [r.replace('.', 'g') for r in rows]
    t['XUP'], t['XDOWN'], t['XDOOR'] = gray(t['UP']), gray(t['DOWN']), gray(t['DOOR'])
    rot = lambda rows: [''.join(rows[6 - x][y] for x in range(7)) for y in range(7)]     # clockwise
    t['YOU_E'] = rot(t['YOU_N']); t['YOU_S'] = rot(t['YOU_E']); t['YOU_W'] = rot(t['YOU_S'])
    out = []
    for name in TILE_ORDER:
        if name == 'WALL': rows = ['#' * 8] * 8
        else: rows = [r + 'k' for r in t[name]] + [E]
        assert len(rows) == 8 and all(len(r) == 8 for r in rows), name
        data = []
        for r in rows:
            px = [PIX[c] for c in r]
            for plane in range(4):
                data.append(sum(((px[x] >> plane) & 1) << (7 - x) for x in range(8)))
        out.append((name, data))
    return out


def text_tiles(s):
    s = s.upper()
    out = []
    for c in s:
        if c == ' ': out.append(0xC0)
        elif c == '.': out.append(0xE7)
        elif c == '-': out.append(0xEA)
        elif c.isdigit(): out.append(0xC1 + int(c))
        elif 'A' <= c <= 'Z': out.append(0xCB + ord(c) - 65)
        else: raise SystemExit('map name: no tile for %r in %r' % (c, s))
    return out


def find_layouts(src):
    lay0 = bytes.fromhex("11111111111111111111A000010111A1")
    lo = src.find(lay0, 15 * 0x4000, 16 * 0x4000)
    if lo < 0: raise SystemExit('map: dungeon layouts not found')
    return lo


def find_objects(src):
    m = re.search(rb"\x21\xFF\xFF\x36\x03\x21(..)\x11\x06\x00", bytes(src[:0x8000]), re.S)
    if not m: raise SystemExit('map: B03_ObjectData not found')
    o = 3 * 0x4000 + (m.group(1)[0] | m.group(1)[1] << 8) - 0x8000
    objs = []
    while src[o] != 0xFF:
        objs.append(tuple(src[o:o + 7])); o += 7
    return objs


def part_names(src, lo, objs, dungeons, scripted, special):
    """per floor: a name index per cell and the names"""
    def cells(f):
        b = src[lo + 128 * f: lo + 128 * f + 128]
        return [n for x in b for n in (x >> 4, x & 15)]
    has_obj = {(o[0], o[1]) for o in objs}
    part = {}
    for f in range(N_FLOORS):
        c = cells(f); lab = [-1] * 256; n = 0
        for p in range(256):
            if c[p] == 1 or lab[p] >= 0: continue
            st = [p]; lab[p] = n
            while st:
                q = st.pop(); y, x = q >> 4, q & 15
                for ok, d in ((y > 0, -16), (y < 15, 16), (x > 0, -1), (x < 15, 1)):
                    if ok and c[q + d] != 1 and lab[q + d] < 0: lab[q + d] = n; st.append(q + d)
            n += 1
        part[f] = (lab, n, c)
    seeds = []
    for name, (_, cl) in dungeons.items():
        if name in scripted:
            floor, cell, _, _, extra = scripted[name]
            cl = [(floor, cell)] + list(extra)
        for floor, cell in cl: seeds.append((floor, cell, name))
    for name, floor, cell, _, _ in special: seeds.append((floor, cell, name))
    base = {}
    work = []
    for f, p, name in seeds:
        if f >= N_FLOORS or part[f][2][p] == 1: continue
        k = (f, part[f][0][p])
        if k not in base: base[k] = name; work.append(k)
    i = 0
    while i < len(work):                        # breadth first, in table order
        f, pt = work[i]; i += 1
        lab, n, c = part[f]
        for p in range(256):
            if lab[p] != pt: continue
            t = c[p]
            tf = f + 1 if t == 2 else f - 1 if t == 3 or (t == 8 and (f, p) not in has_obj) else None
            if tf is None or not (0 <= tf < N_FLOORS) or part[tf][2][p] == 1: continue
            k = (tf, part[tf][0][p])
            if k not in base: base[k] = base[(f, pt)]; work.append(k)
    result = []
    for f in range(N_FLOORS):
        lab, n, c = part[f]
        variants = FLOOR_NAMES[f].split('|')
        def shown(b):
            for v in variants:
                if v.upper() == b.upper() or v.upper().startswith(b.upper() + ' '): return v
            return b
        names = []
        idx = [0] * 256
        for p in range(256):
            if lab[p] < 0: continue
            nm = shown(base[(f, lab[p])]) if (f, lab[p]) in base else variants[0]
            if nm not in names: names.append(nm)
            idx[p] = names.index(nm)
        if not names: names = [variants[0]]
        if len(names) > 16: raise SystemExit('map: floor %02X has %d names' % (f, len(names)))
        for nm in names:
            if len(nm) > TITLE_MAX: raise SystemExit('map: name too long: %s' % nm)
        result.append((names, idx))
    return result


def map_inc(src, dungeons, scripted, special):
    lo = find_layouts(src)
    objs = find_objects(src)
    out = ['.DEFINE MAP_FLOORS %d' % N_FLOORS, '.DEFINE MAP_TILES %d' % len(TILE_ORDER)]
    for i, name in enumerate(TILE_ORDER): out.append('.DEFINE MT_%s %d' % (name, i))
    out += ['.BANK %d SLOT 2' % MAP_BANK, '.SECTION "map_data" FREE', 'MapLayouts:']
    for f in range(N_FLOORS):
        b = src[lo + 128 * f: lo + 128 * f + 128]
        for r in range(0, 128, 32): out.append('    .DB ' + ','.join('$%02X' % v for v in b[r:r + 32]))
    out.append('MapObjects:                         ; floor, cell, flag (word), kind (bit 7: hidden at the start)')
    for o in objs:
        flag = o[2] | o[3] << 8
        kind = o[4] | (0x80 if flag in HIDDEN_FLAGS else 0)
        out.append('    .DB $%02X,$%02X,$%02X,$%02X,$%02X' % (o[0], o[1], o[2], o[3], kind))
    out.append('    .DB $FF')
    names = part_names(src, lo, objs, dungeons, scripted, special)
    out.append('MapNameTab:')
    out.append('    .DW ' + ','.join('MapNames%02X' % f for f in range(N_FLOORS)))
    for f, (nl, idx) in enumerate(names):
        out.append('MapNames%02X:                         ; %s' % (f, ' / '.join(nl)))
        out.append('    .DB %d' % len(nl))
        if len(nl) > 1:
            packed = [idx[2 * i] << 4 | idx[2 * i + 1] for i in range(128)]
            for r in range(0, 128, 32): out.append('    .DB ' + ','.join('$%02X' % v for v in packed[r:r + 32]))
        for nm in nl:
            t = text_tiles(nm)
            out.append('    .DB %d,' % len(t) + ','.join('$%02X' % v for v in t))
    out.append('MapPalette:')
    out.append('    .DB ' + ','.join('$%02X' % v for v in PALETTE))
    out.append('MapTiles:')
    for name, data in _tiles():
        out.append('    .DB ' + ','.join('$%02X' % v for v in data) + '   ; %s' % name)
    out.append('.ENDS')
    return '\n'.join(out) + '\n'
