"""Phantasy Star Plus: the data of the in-game dungeon map (MAP in the Pause menu), from the user's ROM.

Called by ps_build_patch.py; writes assembler for bank 34 (MAP_BANK) and 35 (PLANET_BANK):
  MapLayouts   (bank 35) the 61 floor layouts of B15_DungeonLayouts (128 bytes a floor, a nibble a cell: high = even cell)
  MapObjects   B03_ObjectData as floor, cell, flag (word), kind (bit 7: a chest hidden at the start, so a
               flag of $FF draws nothing); $FF ends
  MapNameTab   a word per floor -> its names: count, then (count > 1) 128 bytes of a name index a cell (a
               nibble, high = even cell), then each name as length + tiles
  MapTiles     our 22 map tiles (4 bits a pixel, the sprite palette) and MapPalette (16 colors)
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
PIX = {'k': 0, '.': 1, '#': 2, 'W': 3, 'o': 4, 'b': 5, 'm': 6, 'y': 7, 'g': 8, 'R': 9, 'r': 10, '1': 1, '2': 2}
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
    # the party on a planet: a sprite in the planet's palette (1 white, 2 red; 0 = transparent)
    'MARK':   ['kk111kk', 'k12221k', '1222221', '1222221', '1222221', 'k12221k', 'kk111kk'],
    'SPARE':  ['kkkkkkk'] * 7,                    # (the tiles are kept in pairs: an even count)
}
TILE_ORDER = ['BLACK', 'FLOOR', 'WALL', 'SECRET', 'UP', 'DOWN', 'DOOR', 'LOCKED', 'MAGIC', 'XUP', 'XDOWN', 'XDOOR',
              'CHEST', 'OPENED', 'EVENT', 'PIT', 'YOU_N', 'YOU_E', 'YOU_S', 'YOU_W', 'MARK', 'SPARE']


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
    out.append('MapPalette:')
    out.append('    .DB ' + ','.join('$%02X' % v for v in PALETTE))
    out.append('MapTiles:')
    for name, data in _tiles():
        out.append('    .DB ' + ','.join('$%02X' % v for v in data) + '   ; %s' % name)
    out.append('.ENDS')
    return '\n'.join(out) + '\n'


# --- planets (the world map) ------------------------------------------------------------------------
# A picture per planet at one pixel a metatile (128 x 96 = 16 x 12 tiles): the metatile's most common color;
# where the columns alternate (a texture made of two metatiles, as the mountains and Dezoris's ice), the
# smoothed average of the three, snapped to the planet's palette. Maps 2 and 3 are both Dezoris (the same
# screens): one picture. PlanetPal: index 0 black (not seen), 1 white and 2 red (the party's mark), then the
# planet's other colors. PlanetRle: a byte a run, (length - 1) << 4 | color, row after row.
PLANET_BANK = 35
PLANETS = [('Palma', 0), ('Motavia', 1), ('Dezoris', 2)]
MAP_PLANET = [0, 1, 2, 2] + [None] * 20       # map -> planet; towns below (TOWNS: name -> (planet, map))
OW_TILES = (29, 0x87B8)                       # GameMode_LoadMap: the planets' tiles (LABEL_3FA format)


def _rgb(c): return ((c & 3) * 85, (c >> 2 & 3) * 85, (c >> 4 & 3) * 85)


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


def planet_picture(src, m, tiles):
    """(palette of the tile set, 96 rows of 128 SMS colors)"""
    bo = lambda bank, a: bank * 0x4000 + a - 0x8000
    ts = src[0x0DC1 + m]
    e = src[0x0DF1 + ts * 14: 0x0DF1 + ts * 14 + 14]
    tbl = bo(e[2], e[0] | e[1] << 8)
    pal = [src[(e[10] | e[11] << 8) + k] & 0x3F for k in range(16)]
    mt = bo(e[9], 0x8000)
    cell = [[None] * 128 for _ in range(96)]
    for sy in range(8):
        for sx in range(8):
            o = tbl + (sy * 9 + sx) * 2
            p = bo(e[2], src[o] | src[o + 1] << 8)
            scr = []
            while True:
                c = src[p]; p += 1
                if not c: break
                if c & 0x80: scr += list(src[p:p + (c & 0x7F)]); p += c & 0x7F
                else: scr += [src[p]] * c; p += 1
            if len(scr) != 192: raise SystemExit('map: planet %d screen %d,%d: %d metatiles' % (m, sx, sy, len(scr)))
            for my in range(12):
                for mx in range(16):
                    m8 = mt + scr[my * 16 + mx] * 8
                    cnt = {}
                    for q in range(4):
                        lo, hi = src[m8 + 2 * q], src[m8 + 2 * q + 1]
                        tile = lo | (hi & 1) << 8
                        for y in range(8):
                            ro = tile * 32 + ((7 - y) if hi & 4 else y) * 4
                            row = tiles[ro:ro + 4]
                            for x in range(8):
                                bb = x if hi & 2 else 7 - x
                                col = pal[sum(((row[k] >> bb) & 1) << k for k in range(4))]
                                cnt[col] = cnt.get(col, 0) + 1
                    tot = [sum(_rgb(c)[k] * n for c, n in cnt.items()) / 256 for k in range(3)]
                    mode = max(sorted(cnt), key=lambda c: cnt[c])
                    cell[sy * 12 + my][sx * 16 + mx] = (tot, mode)
    cand = sorted(set(pal))
    near = lambda av: min(cand, key=lambda c: sum((p - q) ** 2 for p, q in zip(av, _rgb(c))))
    img = [[0] * 128 for _ in range(96)]
    for y in range(96):
        for x in range(128):
            M = lambda d: cell[y][(x + d) % 128][1]
            if M(-1) == M(1) != M(0) and (M(-2) == M(0) or M(2) == M(0)):
                a, l, r = cell[y][x][0], cell[y][(x - 1) % 128][0], cell[y][(x + 1) % 128][0]
                img[y][x] = near([(2 * a[k] + l[k] + r[k]) / 4 for k in range(3)])
            else: img[y][x] = M(0)
    return img


def planet_inc(src, towns):
    tiles = _unpack_tiles(src, *OW_TILES)
    out = ['.DEFINE N_PLANETS %d' % len(PLANETS), '.BANK %d SLOT 2' % PLANET_BANK, '.SECTION "planet_data" FREE']
    pals, rles = [], []
    if planet_picture(src, 2, tiles) != planet_picture(src, 3, tiles): raise SystemExit('map: maps 2 and 3 differ')
    for name, m in PLANETS:
        img = planet_picture(src, m, tiles)
        cols = [0x00, 0x3F, 0x03] + sorted({c for r in img for c in r} - {0x00, 0x3F, 0x03})
        if len(cols) > 16: raise SystemExit('map: %s has %d colors' % (name, len(cols)))
        pals.append(cols + [0] * (16 - len(cols)))
        idx = [cols.index(c) for r in img for c in r]
        rle, i = [], 0
        while i < len(idx):
            n = 1
            while n < 16 and i + n < len(idx) and idx[i + n] == idx[i]: n += 1
            rle.append((n - 1) << 4 | idx[i]); i += n
        rles.append(rle)
    out.append('PlanetPal:')
    for p in pals: out.append('    .DB ' + ','.join('$%02X' % v for v in p))
    out.append('PlanetRle:')
    out.append('    .DW ' + ','.join('PlanetRle%d' % k for k in range(len(PLANETS))))
    for k, rle in enumerate(rles):
        out.append('PlanetRle%d:                          ; %s, %d bytes' % (k, PLANETS[k][0], len(rle)))
        for r in range(0, len(rle), 32): out.append('    .DB ' + ','.join('$%02X' % v for v in rle[r:r + 32]))
    out.append('.ENDS')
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
