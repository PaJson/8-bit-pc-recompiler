"""Phantasy Star Plus: the data of the in-game dungeon map (MAP in the Pause menu), from the user's ROM.

Called by ps_build_patch.py; writes assembler for bank 34 (MAP_BANK) and 35 (PLANET_BANK):
  MapLayouts   (bank 35) the 61 floor layouts of B15_DungeonLayouts (128 bytes a floor, a nibble a cell: high = even cell)
  MapObjects   B03_ObjectData as floor, cell, flag (word), kind (bit 7: a chest hidden at the start, so a
               flag of $FF draws nothing); $FF ends
  MapNameTab   a word per floor -> its names: count, then (count > 1) 128 bytes of a name index a cell (a
               nibble, high = even cell), then each name as length + tiles
  MapTiles     our 22 map tiles (4 bits a pixel, the sprite palette) and MapPalette (16 colors: planets and towns)
  CavePalettes (bank 35) the same palette with the floor and the bricks in a cave's own colors, one for each of the
               game's 11 color sets, and FloorSet: a floor's palette
  MiniTiles    (bank 36) the first 20 of them for the dungeon view's sprite palette, and MiniColors / MiniSet (the same
               for MINI MAP)
  FvMarkTiles  our 16 x 16 mark of the full view (4 tiles)
  VStreams     (bank 35) where the planets' and the towns' packed tiles' four bit-plane streams start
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
# symbols differ by shape and brightness, not by color alone. On a floor's page the colors '.', '#' and 'h' are the
# cave's (cave_colors); a door, a lock and a pit are drawn so that they show on any of them.
PALETTE = [0x00, 0x15, 0x39, 0x3F, 0x0B, 0x06, 0x3C, 0x0F, 0x2A, 0x03, 0x02, 0x3F, 0x00, 0x00, 0x00, 0x00]
PIX = {'k': 0, '.': 1, '#': 2, 'W': 3, 'o': 4, 'm': 6, 'y': 7, 'g': 8, 'R': 9, 'h': 11, '1': 1, '2': 2}
# MINI MAP: the same symbols in the dungeon view, where the sprite palette's colors 1-7 are the text's (VIEW_TEXT) and
# 8-15 an enemy's, a person's or a chest's: free while the map is shown (the game's 14 and 15 stay)
MINI_BANK = 36
MINI_PIX = {'k': 1, 'W': 2, 'R': 5, 'o': 6, 'y': 7, '.': 8, '#': 9, 'h': 10, 'm': 11, 'g': 12}
MINI_COLORS = 6                     # colors 8-13, 13 unused
# The colors of a cave (LABEL_6D7F): byte 2 of a floor's 4 bytes at $B619 (bank 3) + 1 = its set of 8 colors at $B5B9:
# 1 the wall, 4 its light edge, 6 the floor. The floor on the map is darker than in the view, or the way would not stand
# out from the walls (some sets have the same color for both); picked by hand from the console's 64 colors, one a set
FLOOR_REC, COLOR_SETS, N_SETS = 3 * 0x4000 + 0x3619, 3 * 0x4000 + 0x35B9, 11
CAVE_FLOOR = [0x02, 0x04, 0x24, 0x20, 0x25, 0x05, 0x06, 0x01, 0x14, 0x24, 0x04]
MINI_N_TILES = 20                   # TILE_ORDER up to YOU_W
VIEW_TEXT = 0x6DF7                  # LABEL_6DF7: the colors 1-7 ($C251-$C257)
E = 'kkkkkkkk'                      # every cell keeps a black right column and bottom row: a grid
TILES = {                           # name: 7 rows of 7 pixels (the right column and bottom row are added)
    'BLACK':  ['kkkkkkk'] * 7,
    'FLOOR':  ['.......'] * 7,
    'WALL':   None,                 # bricks (BRICKS), no grid line: walls join
    'SECRET': None,                 # only the outlines of the bricks
    'UP':     ['...W...', '..WWW..', '.WWWWW.', 'WWWWWWW', '..WWW..', '..WWW..', '..WWW..'],
    'DOWN':   None,                 # UP upside down
    'DOOR':   ['kkkkkkk', 'kookook', 'kookook', 'kokkkok', 'kookook', 'kookook', 'kookook'],     # two wings and their handles
    'LOCKED': ['kkkkkkk', 'kkWWWkk', 'kkWkWkk', 'kWWWWWk', 'kWWkWWk', 'kWWWWWk', 'kkkkkkk'],     # a padlock
    'MAGIC':  ['kkkkkkk', 'kkkmkkk', 'kkmmmkk', 'kmmWmmk', 'kkmmmkk', 'kkkmkkk', 'kkkkkkk'],     # a gem
    'XUP':    None,                 # exits (stairs / doors that lead out of the dungeon): on gray, a door in a gray frame
    'XDOWN':  None,
    'XDOOR':  ['ggggggg', 'gookoog', 'gookoog', 'gokkkog', 'gookoog', 'gookoog', 'gookoog'],
    'CHEST':  ['.......', '.yyyyy.', '.yyyyy.', '.kkykk.', '.yyyyy.', '.yyyyy.', '.......'],
    'OPENED': ['.......', '.......', '.g...g.', '.g...g.', '.g...g.', '.ggggg.', '.......'],
    'EVENT':  ['...W...', '..WWW..', '..WWW..', '...W...', '...W...', '.......', '...W...'],
    'PIT':    ['y.....y', '.y...y.', '..y.y..', '...y...', '..y.y..', '.y...y.', 'y.....y'],
    'YOU_N':  ['WWWWWWW', 'WWWRWWW', 'WWRRRWW', 'WRRRRRW', 'WWRRRWW', 'WWRRRWW', 'WWWWWWW'],
    'YOU_E': None, 'YOU_S': None, 'YOU_W': None,
    # the party on a planet: a sprite in the planet's palette (1 white, 2 red; 0 = transparent)
    'MARK':   ['kk111kk', 'k12221k', '1222221', '1222221', '1222221', 'k12221k', 'kk111kk'],
    'SPARE':  ['kkkkkkk'] * 7,                    # (the tiles are kept in pairs: an even count)
}
TILE_ORDER = ['BLACK', 'FLOOR', 'WALL', 'SECRET', 'UP', 'DOWN', 'DOOR', 'LOCKED', 'MAGIC', 'XUP', 'XDOWN', 'XDOOR',
              'CHEST', 'OPENED', 'EVENT', 'PIT', 'YOU_N', 'YOU_E', 'YOU_S', 'YOU_W', 'MARK', 'SPARE']


# 8 x 8 pixels of a wall: a brick and two halves with a light upper edge, black joints; the ZOOM's cells have four of it
BRICKS = ['khhhhhhh', 'k#######', 'k#######', 'kkkkkkkk', 'hhhhkhhh', '####k###', '####k###', 'kkkkkkkk']
GHOST = [''.join('#' if c == 'k' else '.' for c in r) for r in BRICKS]     # a fake wall


def cave_colors(src):
    """[(floor, wall, light edge)] of the game's 11 color sets, and the set of each floor"""
    sets = [src[COLOR_SETS + 8 * (k + 1):COLOR_SETS + 8 * (k + 1) + 8] for k in range(N_SETS)]
    floors = [src[FLOOR_REC + 4 * f + 2] for f in range(N_FLOORS)]
    if max(floors) >= N_SETS: raise SystemExit('map: a floor has color set %d' % max(floors))
    return [(CAVE_FLOOR[k], s[1], s[4]) for k, s in enumerate(sets)], floors


def cave_inc(src):
    """CavePalettes and FloorSet (bank 35)"""
    sets, floors = cave_colors(src)
    out = ['.BANK %d SLOT 2' % PLANET_BANK, '.SECTION "cave_colors" FREE', 'CavePalettes:                       ; MapPalette with a cave\'s floor, bricks and their light edge']
    for fl, wall, light in sets:
        pal = list(PALETTE); pal[PIX['.']], pal[PIX['#']], pal[PIX['h']] = fl, wall, light
        out.append('    .DB ' + ','.join('$%02X' % v for v in pal))
    out.append('FloorSet:                           ; a floor\'s palette')
    for r in range(0, N_FLOORS, 32): out.append('    .DB ' + ','.join('%d' % v for v in floors[r:r + 32]))
    return '\n'.join(out + ['.ENDS']) + '\n'


def _tiles(pix=PIX):
    t = dict(TILES)
    t['DOWN'] = t['UP'][::-1]
    gray = lambda rows: [r.replace('.', 'g') for r in rows]
    t['XUP'], t['XDOWN'] = gray(t['UP']), gray(t['DOWN'])
    rot = lambda rows: [''.join(rows[6 - x][y] for x in range(7)) for y in range(7)]     # clockwise
    t['YOU_E'] = rot(t['YOU_N']); t['YOU_S'] = rot(t['YOU_E']); t['YOU_W'] = rot(t['YOU_S'])
    out = []
    for name in TILE_ORDER:
        if name in ('WALL', 'SECRET'): rows = BRICKS if name == 'WALL' else GHOST
        else: rows = [r + 'k' for r in t[name]] + [E]
        assert len(rows) == 8 and all(len(r) == 8 for r in rows), name
        data = []
        for r in rows:
            px = [pix.get(c, 0) for c in r]
            for plane in range(4):
                data.append(sum(((px[x] >> plane) & 1) << (7 - x) for x in range(8)))
        out.append((name, data))
    return out


def mini_colors(cave):
    """MINI MAP's colors 8-13 in a cave (one of cave_colors' sets)"""
    c = {'.': cave[0], '#': cave[1], 'h': cave[2]}
    at = {i: ch for ch, i in MINI_PIX.items()}
    return [c.get(at.get(i), PALETTE[PIX[at[i]]] if i in at else 0) for i in range(8, 8 + MINI_COLORS)]


def mini_inc(src):
    """MINI MAP's tiles and colors (MINI_PIX); the text's colors it uses must be MAP's"""
    for c, i in MINI_PIX.items():
        if i < 8 and src[VIEW_TEXT + i - 1] != PALETTE[PIX[c]]:
            raise SystemExit('mini map: color %d of the dungeon view is $%02X, not MAP\'s $%02X' % (i, src[VIEW_TEXT + i - 1], PALETTE[PIX[c]]))
    used = {c for n in TILE_ORDER[:MINI_N_TILES] for r in (TILES[n] or BRICKS) for c in r}
    if used - set(MINI_PIX): raise SystemExit('mini map: no color for %s' % sorted(used - set(MINI_PIX)))
    out = ['.BANK %d SLOT 2' % MINI_BANK, '.SECTION "mini_data" FREE', '.DEFINE MINI_COLORS %d' % MINI_COLORS, 'MiniColors:                         ; colors 8-13 for each of the game\'s color sets']
    sets, floors = cave_colors(src)
    for s in sets: out.append('    .DB ' + ','.join('$%02X' % v for v in mini_colors(s)))
    out.append('MiniSet:                            ; a floor\'s colors: from MiniColors on')
    for r in range(0, N_FLOORS, 32): out.append('    .DB ' + ','.join('%d' % (MINI_COLORS * v) for v in floors[r:r + 32]))
    out.append('MiniTiles:')
    for name, data in _tiles(MINI_PIX)[:MINI_N_TILES]:
        out.append('    .DB ' + ','.join('$%02X' % v for v in data) + '   ; %s' % name)
    return '\n'.join(out + ['.ENDS']) + '\n'


# The ZOOM of a floor: the same symbols at 16 x 16 (15 x 15 drawn, a black right column and bottom row: the grid),
# 2 x 2 tiles a cell, the same palette; identical quarters share a tile.
BIG = {
    'BLACK':  ['k' * 15] * 15,
    'FLOOR':  ['.' * 15] * 15,
    'UP':     ['...............', '.......W.......', '......WWW......', '.....WWWWW.....', '....WWWWWWW....',
               '...WWWWWWWWW...', '..WWWWWWWWWWW..', '.WWWWWWWWWWWWW.', '.....WWWWW.....', '.....WWWWW.....',
               '.....WWWWW.....', '.....WWWWW.....', '.....WWWWW.....', '.....WWWWW.....', '...............'],
    'DOOR':   ['k' * 15] + ['kooooookoooooo' + 'k'] * 6 + ['kooookkkkkooook'] * 2 + ['kooooookoooooo' + 'k'] * 6,
    'XDOOR':  ['g' * 15] + ['gooooookoooooog'] * 6 + ['gooookkkkkoooog'] * 2 + ['gooooookoooooog'] * 6,
    'LOCKED': ['k' * 15, 'k' * 15, 'kkkkkWWWWWkkkkk', 'kkkkWWkkkWWkkkk', 'kkkkWWkkkWWkkkk',
               'kkkkWWkkkWWkkkk', 'kkWWWWWWWWWWWkk', 'kkWWWWWWWWWWWkk', 'kkWWWWkkkWWWWkk', 'kkWWWWkkkWWWWkk',
               'kkWWWWWkWWWWWkk', 'kkWWWWWkWWWWWkk', 'kkWWWWWWWWWWWkk', 'k' * 15, 'k' * 15],
    'MAGIC':  ['k' * 15, 'kkkkkkkmkkkkkkk', 'kkkkkkmmmkkkkkk', 'kkkkkmmmmmkkkkk', 'kkkkmmmmmmmkkkk',
               'kkkmmmmWmmmmkkk', 'kkmmmmWWWmmmmkk', 'kmmmmWWWWWmmmmk', 'kkmmmmWWWmmmmkk', 'kkkmmmmWmmmmkkk',
               'kkkkmmmmmmmkkkk', 'kkkkkmmmmmkkkkk', 'kkkkkkmmmkkkkkk', 'kkkkkkkmkkkkkkk', 'k' * 15],
    'CHEST':  ['...............', '...............', '...yyyyyyyyy...', '..yyyyyyyyyyy..', '..yyyyyyyyyyy..',
               '..yyyyyyyyyyy..', '..kkkkkWkkkkk..', '..yyyyyWyyyyy..', '..yyyyyyyyyyy..', '..yyyyyyyyyyy..',
               '..yyyyyyyyyyy..', '..yyyyyyyyyyy..', '...............', '...............', '...............'],
    'OPENED': ['...............'] * 4 + ['..g.........g..'] * 7 + ['..ggggggggggg..'] + ['...............'] * 3,
    'EVENT':  ['...............'] + ['......WWW......'] * 8 + ['...............'] + ['......WWW......'] * 3 + ['...............'] * 2,
    'PIT':    [''.join('y' if 1 <= y <= 13 and 1 <= x <= 13 and (abs(x - y) < 2 or abs(x + y - 14) < 2) else '.' for x in range(15)) for y in range(15)],
    'YOU_N':  ['WWWWWWWWWWWWWWW', 'WWWWWWWRWWWWWWW', 'WWWWWWRRRWWWWWW', 'WWWWWRRRRRWWWWW', 'WWWWRRRRRRRWWWW',
               'WWWRRRRRRRRRWWW', 'WWRRRRRRRRRRRWW', 'WWWWWRRRRRWWWWW', 'WWWWWRRRRRWWWWW', 'WWWWWRRRRRWWWWW',
               'WWWWWRRRRRWWWWW', 'WWWWWRRRRRWWWWW', 'WWWWWRRRRRWWWWW', 'WWWWWWWWWWWWWWW', 'WWWWWWWWWWWWWWW'],
}


# The party's mark in a planet's or a town's full view: a disc filling its 16 x 16 metatile, 4 sprites (2 x 2 tiles:
# top left, top right, bottom left, bottom right), in MAP's sprite palette (1 the edge, 2 inside, k transparent).
MARK16 = ['kkkkk111111kkkkk', 'kkk1122222211kkk', 'kk122222222221kk', 'k12222222222221k', 'k12222222222221k',
          '1222222222222221', '1222222222222221', '1222222222222221', '1222222222222221', '1222222222222221',
          '1222222222222221', 'k12222222222221k', 'k12222222222221k', 'kk122222222221kk', 'kkk1122222211kkk',
          'kkkkk111111kkkkk']


def _mark16_tiles():
    """the full view's mark: 4 tiles (128 bytes)"""
    out = []
    for ty, tx in ((0, 0), (0, 8), (8, 0), (8, 8)):
        for y in range(8):
            px = [PIX[c] for c in MARK16[ty + y][tx:tx + 8]]
            for plane in range(4):
                out.append(sum(((px[x] >> plane) & 1) << (7 - x) for x in range(8)))
    return out


def _big_tiles():
    """(tiles [32 bytes each], quarters [4 tile numbers per TILE_ORDER entry]) of the ZOOM symbols"""
    t = dict(BIG)
    t['DOWN'] = t['UP'][::-1]
    gray = lambda rows: [r.replace('.', 'g') for r in rows]
    t['XUP'], t['XDOWN'] = gray(t['UP']), gray(t['DOWN'])
    rot = lambda rows: [''.join(rows[14 - x][y] for x in range(15)) for y in range(15)]     # clockwise
    t['YOU_E'] = rot(t['YOU_N']); t['YOU_S'] = rot(t['YOU_E']); t['YOU_W'] = rot(t['YOU_S'])
    tiles, quarters = [], []
    for name in TILE_ORDER:
        if name in ('WALL', 'SECRET'): rows = [r * 2 for r in (BRICKS if name == 'WALL' else GHOST) * 2]
        elif name in t: rows = [r + 'k' for r in t[name]] + ['k' * 16]
        else: rows = ['k' * 16] * 16                 # (MARK, SPARE: not on a floor)
        assert len(rows) == 16 and all(len(r) == 16 for r in rows), name
        for q in range(4):
            data = []
            for y in range(8):
                px = [PIX[c] for c in rows[(q >> 1) * 8 + y][(q & 1) * 8:(q & 1) * 8 + 8]]
                for plane in range(4):
                    data.append(sum(((px[x] >> plane) & 1) << (7 - x) for x in range(8)))
            if data not in tiles: tiles.append(data)
            quarters.append(tiles.index(data))
    return tiles, quarters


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


WALL_PART = 15                      # a wall's name index (walls belong to no part)


def part_names(src, lo, objs, dungeons, scripted, special):
    """per floor: a name index per cell (WALL_PART for a wall) and the names"""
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
        idx = [WALL_PART] * 256
        for p in range(256):
            if lab[p] < 0: continue
            nm = shown(base[(f, lab[p])]) if (f, lab[p]) in base else variants[0]
            if nm not in names: names.append(nm)
            idx[p] = names.index(nm)
        if not names: names = [variants[0]]
        if len(names) > WALL_PART: raise SystemExit('map: floor %02X has %d names' % (f, len(names)))
        for nm in names:
            if len(nm) > TITLE_MAX: raise SystemExit('map: name too long: %s' % nm)
        result.append((names, idx))
    return result


def floor_parts(names):
    """the dungeon pages: [(floor, name index, name)], a floor's names in order"""
    return [(f, k, nm) for f, (nl, idx) in enumerate(names) for k, nm in enumerate(nl)]


def split_level(name):
    """'Medusa Tower B2F' -> ('Medusa Tower', -2); a name without a floor -> (name, 0)"""
    m = re.match(r'(.*?) (B?)(\d+)F$', name)
    return (m[1], (-1 if m[2] else 1) * int(m[3])) if m else (name, 0)


def dungeon_groups(src, dungeons, scripted, special):
    """{planet (3: SPECIAL): [(dungeon, [parts from the lowest floor up], the part of its way in)] by name}"""
    lo = find_layouts(src)
    names = part_names(src, lo, find_objects(src), dungeons, scripted, special)
    parts = floor_parts(names)
    groups = {}
    for i, (f, k, nm) in enumerate(parts):
        d, lv = split_level(nm)
        groups.setdefault(d, []).append((lv, i))
    way_in = {n: c[0] for n, (_, c) in dungeons.items() if c}
    way_in.update({n: (s[0], s[1]) for n, s in scripted.items()})
    way_in.update({s[0]: (s[1], s[2]) for s in special})
    planet = {n: p for n, (p, _) in dungeons.items()}
    planet.update({s[0]: 3 for s in special})
    out = {}
    for d, l in groups.items():
        if d not in planet: raise SystemExit('map: the floors of %s belong to no dungeon' % d)
        l.sort()
        if len({lv for lv, _ in l}) != len(l): raise SystemExit('map: %s has two floors of one level' % d)
        f, cell = way_in[d]
        entry = [i for _, i in l].index(next(i for i, p in enumerate(parts) if p[0] == f and p[1] == names[f][1][cell]))
        out.setdefault(planet[d], []).append((d, [i for _, i in l], entry))
    for p in out: out[p].sort()
    return out


def map_inc(src, dungeons, scripted, special):
    lo = find_layouts(src)
    objs = find_objects(src)
    out = ['.DEFINE MAP_FLOORS %d' % N_FLOORS, '.DEFINE MAP_TILES %d' % len(TILE_ORDER)]
    for i, name in enumerate(TILE_ORDER): out.append('.DEFINE MT_%s %d' % (name, i))
    out += ['.BANK %d SLOT 2' % PLANET_BANK, '.SECTION "map_layouts" FREE', 'MapLayouts:   ; (bank 35: MapLayout copies one to RAM)']
    for f in range(N_FLOORS):
        b = src[lo + 128 * f: lo + 128 * f + 128]
        for r in range(0, 128, 32): out.append('    .DB ' + ','.join('$%02X' % v for v in b[r:r + 32]))
    out += ['.ENDS', '.BANK %d SLOT 2' % MAP_BANK, '.SECTION "map_data" FREE']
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
    parts = floor_parts(names)
    out.append('.DEFINE MAP_PARTS %d' % len(parts))
    out.append('FloorPart0:                         ; a floor\'s first part (its parts: one a name; page = 3 + part)')
    first = [next(i for i, p in enumerate(parts) if p[0] == f) for f in range(N_FLOORS)]
    for r in range(0, N_FLOORS, 32): out.append('    .DB ' + ','.join('%d' % v for v in first[r:r + 32]))
    out.append('PartFloor:                          ; a part\'s floor ...')
    for r in range(0, len(parts), 32): out.append('    .DB ' + ','.join('$%02X' % p[0] for p in parts[r:r + 32]))
    out.append('PartK:                              ; ... and its name index on it')
    for r in range(0, len(parts), 32): out.append('    .DB ' + ','.join('%d' % p[1] for p in parts[r:r + 32]))
    out.append('MapPalette:')
    out.append('    .DB ' + ','.join('$%02X' % v for v in PALETTE))
    out.append('MapTiles:')
    for name, data in _tiles():
        out.append('    .DB ' + ','.join('$%02X' % v for v in data) + '   ; %s' % name)
    big, quarters = _big_tiles()
    out.append('.DEFINE ZOOM_TILES %d' % len(big))
    out.append('ZoomQuarters:                       ; 4 tile numbers a symbol (top left, top right, bottom left, right)')
    for i, name in enumerate(TILE_ORDER):
        out.append('    .DB ' + ','.join('%d' % v for v in quarters[4 * i:4 * i + 4]) + '   ; %s' % name)
    out.append('ZoomTiles:')
    for data in big: out.append('    .DB ' + ','.join('$%02X' % v for v in data))
    m = _mark16_tiles()
    out.append('FvMarkTiles:                        ; the full view\'s mark (MARK16: 2 x 2 tiles)')
    for r in range(0, 128, 32): out.append('    .DB ' + ','.join('$%02X' % v for v in m[r:r + 32]))
    out.append('.ENDS')
    return '\n'.join(out) + '\n' + cave_inc(src)


# --- planets (the world map) ------------------------------------------------------------------------
# A picture per planet at one pixel a metatile (128 x 96 = 16 x 12 tiles), made by the console (PlanetTiles in
# bank 35; planet_picture below is the same calculation). Maps 2 and 3 are both Dezoris (the same screens).
PLANET_BANK = 35
PLANETS = [('Palma', 0), ('Motavia', 1), ('Dezoris', 2)]
MAP_PLANET = [0, 1, 2, 2] + [None] * 20       # map -> planet; towns below (TOWNS: name -> (planet, map))
OW_TILES = (29, 0x87B8)                       # GameMode_LoadMap: the planets' tiles (LABEL_3FA format)


def _unpack_tiles(src, bank, addr):
    o = bank * 0x4000 + addr - 0x8000; t = bytearray(0x4000)
    for plane in range(4):
        a = plane
        while True:
            c = src[o]; o += 1
            if not c: break
            n = c & 0x7F
            if c & 0x80:
                for _ in range(n): t[a] = src[o]; o += 1; a += 4
            else:
                v = src[o]; o += 1
                for _ in range(n): t[a] = v; a += 4
    return t


def stream_starts(src, bank, addr):
    """the four bit planes' streams of a tile set in LABEL_3FA's format -> their starts (slot 2 addresses)"""
    o = bank * 0x4000 + addr - 0x8000; starts = []
    for plane in range(4):
        starts.append(o - bank * 0x4000 + 0x8000)
        while True:
            c = src[o]; o += 1
            if not c: break
            o += (c & 0x7F) if c & 0x80 else 1
    return starts


def planet_inc(src, towns):
    out = ['.DEFINE N_PLANETS %d' % len(PLANETS)]
    # bank 34: the names and map -> planet
    mp = list(MAP_PLANET)
    for name, (planet, m) in towns.items(): mp[m] = planet
    mp[19] = mp[21]; mp[20] = mp[22]            # Skure and Twintown have two maps each (gates / church spots)
    mp[23] = 0                                  # the Air Castle (above Palma)
    out += ['.BANK %d SLOT 2' % MAP_BANK, '.SECTION "planet_names" FREE', 'MapPlanetOf:                        ; map -> planet']
    out.append('    .DB ' + ','.join('%d' % (v if v is not None else 0) for v in mp))
    out.append('PlanetNames:')
    for name, _ in PLANETS:
        t = text_tiles(name)
        out.append('    .DB %d,' % len(t) + ','.join('$%02X' % v for v in t))
    out.append('.ENDS')
    return '\n'.join(out) + '\n'


# --- the pictures at half size (MAP's town pages, the planets' ZOOM and their pictures) ----------------------------
# Made by the console from your ROM when a page is shown (bank 35 ViewBuild, PlanetTiles); the patch holds none of
# the game's pictures. This is the same calculation, for the build's checks and the tests.
# One 8 x 8 tile per 16 x 16 metatile. Each of the metatile's four ROM tiles is made 4 x 4 on its own, once (the
# console keeps them): each 2 x 2 block becomes its most common palette index; equals: one that is not the tile's
# most common index (thin lines stay), then the first. The colors are the tile set's own 16 (the background
# palette); the sprite palette's first color is the first of them that equals it.
TOWN_TILES = (22, 0x8570)                     # GameMode_LoadMap: the towns' tiles (LABEL_3FA format)
VIEW_MAX_TILES = 192                          # tiles $000-$0BF
VIEW_ROM_TILES = (412, 404)                   # the last ROM tile the cartridge RAM has room for (planets, towns)


def _ch(c): return (c & 3, c >> 2 & 3, c >> 4 & 3)


def _dist(a, b): return sum((p - q) ** 2 for p, q in zip(_ch(a), _ch(b)))


def _tileset(src, ts):
    return src[0x0DF1 + ts * 14: 0x0DF1 + ts * 14 + 14]


def _screen(src, ts, sx, sy):
    """the 192 metatiles of screen (sx, sy) of tile set ts"""
    bo = lambda bank, a: bank * 0x4000 + a - 0x8000
    e = _tileset(src, ts)
    o = bo(e[2], e[0] | e[1] << 8) + (sy * 9 + sx) * 2
    p = bo(e[2], src[o] | src[o + 1] << 8)
    scr = []
    while True:
        c = src[p]; p += 1
        if not c: break
        if c & 0x80: scr += list(src[p:p + (c & 0x7F)]); p += c & 0x7F
        else: scr += [src[p]] * c; p += 1
    if len(scr) != 192: raise SystemExit('map: tile set %d screen %d,%d: %d metatiles' % (ts, sx, sy, len(scr)))
    return scr


def view_colors(src, ts):
    """(the tile set's 16 colors, the first of them that is the sprite palette's first color)"""
    e = _tileset(src, ts)
    pal = [src[(e[10] | e[11] << 8) + k] & 0x3F for k in range(17)]
    if pal[16] not in pal[:16]: raise SystemExit('map: tile set %d: the sprite color is not in its palette' % ts)
    if pal[1] != 0x00: raise SystemExit('map: tile set %d: color 1 is not black' % ts)
    return pal[:16], pal.index(pal[16])


def shrink_tile(raw, t):
    """ROM tile t (unpacked) -> (its 4 x 4 palette indices, (main index, count), (second index, count)): each 2 x 2
    block its most common index; equals: one that is not the tile's main index, then the first (left to right, top
    to bottom). The main index: the most common of the 64 (the lowest of equals); the second likewise (0, 0: none)."""
    px = [[sum(((raw[t * 32 + y * 4 + k] >> (7 - x)) & 1) << k for k in range(4)) for x in range(8)] for y in range(8)]
    hist = [0] * 16
    for r in px:
        for v in r: hist[v] += 1
    main = hist.index(max(hist))
    c2, n2 = 0, 0
    for i in range(16):
        if i != main and hist[i] > n2: c2, n2 = i, hist[i]
    s = []
    for by in range(4):
        row = []
        for bx in range(4):
            p = [px[2 * by][2 * bx], px[2 * by][2 * bx + 1], px[2 * by + 1][2 * bx], px[2 * by + 1][2 * bx + 1]]
            best, res = -1, 0
            for v in p:
                key = p.count(v) * 2 + (v != main)
                if key > best: best, res = key, v
            row.append(res)
        s.append(row)
    return s, (main, hist[main]), (c2, n2)


def view_build(src, area):
    """area = (name, tile set, x0, y0, x1, y1, ...) in screens -> dict: colors, tiles (32 bytes each, in VRAM
    order), mtmap (metatile -> tile), info (metatile -> (main color, red, green, blue sums / 4)): the main color is
    the most common of the four tiles' two most common colors (counted), the sums are of those counts"""
    name, ts, x0, y0, x1, y1 = area[:6]
    e = _tileset(src, ts)
    colors, spr = view_colors(src, ts)
    used = set()
    for sy in range(y0, y1 + 1):
        for sx in range(x0, x1 + 1): used |= set(_screen(src, ts, sx, sy))
    mt = e[9] * 0x4000                        # the metatiles: bank e[9] at $8000
    desc = {m: [(src[mt + m * 8 + 2 * q], src[mt + m * 8 + 2 * q + 1]) for q in range(4)] for m in used}
    raw = _unpack_tiles(src, *(OW_TILES if ts < 4 else TOWN_TILES))
    shrunk = {}
    for m in used:
        for lo, hi in desc[m]:
            t = lo | (hi & 1) << 8
            if not hi & 8 and t not in shrunk: shrunk[t] = shrink_tile(raw, t)
    tiles, mtmap, info, seen = [], {}, {}, {}
    for m in sorted(used):
        pix = [[0] * 8 for _ in range(8)]
        hist, sums = [0] * 16, [0, 0, 0]
        for q, (lo, hi) in enumerate(desc[m]):
            ox, oy = (q & 1) * 4, (q >> 1) * 4
            if hi & 8: s, top = [[spr] * 4] * 4, ((spr, 64), (0, 0))     # the sprite palette's first color
            else: s, *top = shrunk[lo | (hi & 1) << 8]
            for y in range(4):
                for x in range(4):
                    pix[oy + y][ox + x] = s[3 - y if hi & 4 else y][3 - x if hi & 2 else x]
            for c, n in top:
                hist[c] += n
                for k in range(3): sums[k] += n * _ch(colors[c])[k]
        data = bytes(sum(((pix[y][x] >> k) & 1) << (7 - x) for x in range(8)) for y in range(8) for k in range(4))
        if data not in seen:
            seen[data] = len(tiles); tiles.append(data)
        mtmap[m] = seen[data]
        info[m] = (hist.index(max(hist)),) + tuple(v >> 2 for v in sums)
    if len(tiles) > VIEW_MAX_TILES: raise SystemExit('map: %s needs %d tiles' % (name, len(tiles)))
    if max(shrunk) > VIEW_ROM_TILES[ts >= 4]: raise SystemExit('map: %s uses ROM tile %d' % (name, max(shrunk)))
    return {'colors': colors, 'spr': spr, 'tiles': tiles, 'mtmap': mtmap, 'info': info, 'ts': ts}


def planet_picture(src, b):
    """a planet's picture at one pixel a metatile (128 x 96 color numbers) from view_build b: a metatile's main
    color; where the columns alternate (a texture of two metatiles: mountains, Dezoris's ice) the color of the
    tile set's 16 nearest to 2 x (its sums + its left neighbor's) (L1 distance; the first that is nearest), the
    first one found for that pair of main colors (left, this one; rows from the top, each from the left)"""
    img, pair = [], {}
    for y in range(96):
        sy, my = divmod(y, 12)
        row = []
        for sx in range(8): row += _screen(src, b['ts'], sx, sy)[my * 16: my * 16 + 16]
        M = lambda x: b['info'][row[x % 128]][0]
        out = []
        for x in range(128):
            if M(x - 1) == M(x + 1) != M(x) and (M(x - 2) == M(x) or M(x + 2) == M(x)):
                key = (M(x - 1), M(x))
                if key not in pair:
                    t = [2 * (b['info'][row[x]][k + 1] + b['info'][row[(x - 1) % 128]][k + 1]) for k in range(3)]
                    best, res = None, 0
                    for i in range(16):
                        d = sum(abs(t[k] - 256 * _ch(b['colors'][i])[k]) for k in range(3))
                        if best is None or d < best: best, res = d, i
                    pair[key] = res
                out.append(pair[key])
            else: out.append(M(x))
        img.append(out)
    return img


def view_areas(src, towns):
    """[(name, tile set, x0, y0, x1, y1, planet, place, wrap)]: the planets, then the towns"""
    areas = [(name, src[0x0DC1 + m], 0, 0, 7, 7, k, 0xFF, 1) for k, (name, m) in enumerate(PLANETS)]
    areas += [(name, ts, x0, y0, x1, y1, planet, place, 0) for ts, x0, y0, x1, y1, name, place, planet in towns]
    return areas


TOWN_PAGE0 = 128                              # MAP's pages: 0-2 the planets, 3 + part (a floor's name), 128 + town


def view_inc(src, towns, dungeons, scripted, special):
    """towns: [(tile set, x0, y0, x1, y1, name, place, planet)] (screens). Writes (bank 34):
      ViewArea  16 bytes an area (0-2 the planets, then the towns): 0, first screen column and row, width, height
                (metatiles), 0, 0, 0, 0, flags (bit 0: a planet, it wraps), planet, place (TELEPORT's visited bit; $FF a planet), tile set,
                the first metatile column and row on the tile set's map, 0
      ViewName  a word an area -> length, tiles
      MapOrder  the pages in the order Left / Right go through them (0-2 planets, 3 + part, TOWN_PAGE0 + town),
                N_ORDER; OrderGroup (a place's group), MapGroups (N_GROUPS x first place, count, way in)
    Nothing of the ROM's pictures: the console makes them (view_build checks they fit)."""
    areas = view_areas(src, towns)
    for a in areas: view_build(src, a)
    out = ['.DEFINE N_AREAS %d' % len(areas), '.DEFINE VIEW_OW_BANK %d' % OW_TILES[0], '.DEFINE VIEW_OW_TILES $%04X' % OW_TILES[1],
           '.DEFINE VIEW_TOWN_BANK %d' % TOWN_TILES[0], '.DEFINE VIEW_TOWN_TILES $%04X' % TOWN_TILES[1],
           '.BANK %d SLOT 2' % MAP_BANK, '.SECTION "view_areas" FREE',
           'ViewArea:                           ; 16 bytes an area (view_inc)']
    for name, ts, x0, y0, x1, y1, planet, place, wrap in areas:
        w, h = (x1 - x0 + 1) * 16, (y1 - y0 + 1) * 12
        out.append('    .DB 0,%d,%d,%d,%d,0,0,0,0,%d,%d,$%02X,%d,%d,%d,0   ; %s' % (x0, y0, w, h, wrap, planet, place, ts, x0 * 16, y0 * 12, name))
    out.append('ViewName:')
    out.append('    .DW ' + ','.join('ViewName%d' % k for k in range(len(areas))))
    for k, a in enumerate(areas):
        t = text_tiles(a[0])
        out.append('ViewName%d: .DB %d,' % (k, len(t)) + ','.join('$%02X' % v for v in t))
    # Left / Right go from group to group: each planet, its towns by name, its dungeons by name (a group of
    # floors, from the lowest up: Up / Down); then the dungeons of no planet (the Credits Dungeon)
    dg = dungeon_groups(src, dungeons, scripted, special)
    if 3 + sum(len(d[1]) for l in dg.values() for d in l) > TOWN_PAGE0: raise SystemExit('map: too many floors')
    order, groups = [], []                    # groups: (first place in MapOrder, how many, the way in's place)
    def add(pages, entry=0):
        groups.append((len(order), len(pages), entry)); order.extend(pages)
    for p in range(len(PLANETS) + 1):
        if p < len(PLANETS):
            add([p])
            for k in sorted(range(len(PLANETS), len(areas)), key=lambda k: (areas[k][0], areas[k][1])):
                if areas[k][6] == p: add([TOWN_PAGE0 + k - len(PLANETS)])
        for d, pl, entry in dg.get(p, []): add([3 + i for i in pl], entry)
    out += ['.DEFINE N_ORDER %d' % len(order), '.DEFINE N_GROUPS %d' % len(groups), 'MapOrder:']
    for r in range(0, len(order), 32): out.append('    .DB ' + ','.join('%d' % v for v in order[r:r + 32]))
    out.append('OrderGroup:                         ; each place in MapOrder: its group')
    og = [g for g, (s, n, e) in enumerate(groups) for _ in range(n)]
    for r in range(0, len(og), 32): out.append('    .DB ' + ','.join('%d' % v for v in og[r:r + 32]))
    out.append('MapGroups:                          ; first place, how many, the way in (a dungeon\'s: its floor)')
    for s, n, e in groups: out.append('    .DB %d,%d,%d' % (s, n, e))
    out.append('.ENDS')
    out += ['.BANK %d SLOT 2' % PLANET_BANK, '.SECTION "fv_areas" FREE',
            'VStreams:                           ; the planets\' and the towns\' tiles: where their four streams start (slot 1)']
    for t in (OW_TILES, TOWN_TILES):
        out.append('    .DW ' + ','.join('$%04X' % (s - 0x4000) for s in stream_starts(src, *t)))
    out += ['FvAreaTab:                          ; the full view: each area\'s FV_SLOTS tiles and its mark\'s tiles (fv_slots)']
    out.append('    .DW ' + ','.join('FvArea%d' % k for k in range(len(areas))))
    for k, a in enumerate(areas):
        slots, mark = fv_slots(src, a)
        out.append('FvArea%d: .DW $%03X\n    .DB ' % (k, mark) + ','.join('$%02X' % t for t in slots) + '   ; ' + a[0])
    out.append('.ENDS')
    return '\n'.join(out) + '\n'


FV_SLOTS = 33                                 # the full view's letters, 1, 2, blank (29), frame pieces (3), black (1)


def fv_slots(src, area):
    """the full-size view: tiles its screens never use (the area's rectangle: what lies around it is black) ->
    (FV_SLOTS tiles below $100 for the letters, the frame and black; the first of 4 in a row from $100 on for the
    mark (4 sprites: $100-$1A9, kept and put back))"""
    name, ts, x0, y0, x1, y1 = area[:6]
    e = _tileset(src, ts)
    used = set()
    for sy in range(y0, y1 + 1):
        for sx in range(x0, x1 + 1): used |= set(_screen(src, ts, sx, sy))
    mt = e[9] * 0x4000
    tiles = {src[mt + m * 8 + 2 * q] | (src[mt + m * 8 + 2 * q + 1] & 1) << 8 for m in used for q in range(4)}
    free = [t for t in range(1, 0x100) if t not in tiles]
    run = next((t for t in range(0x100, 0x1A9 - 3) if not any(t + k in tiles for k in range(4))), None)
    if len(free) < FV_SLOTS or run is None: raise SystemExit('map: the full view of %s has too few free tiles' % name)
    return free[:FV_SLOTS], run
