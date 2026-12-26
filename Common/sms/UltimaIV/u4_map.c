/*
 * u4_map.c - Ultima IV maps: the menu's MAP page and the side panel (found in the ROM 2026-12-25; details in
 * Docs/notes/ultima-iv.md).
 *
 * A square of every map = 12 x 12 pixels: 128 bytes in banks 6 / 7 (tile n at n * 128): the left 8 columns, then the
 * right 4, each 12 rows of 5 bytes (mask, 4 planes). Tile numbers are the computer original's. Water has a second
 * byte: bit 7, bits 5-6 = 1 deep / 2 medium / 3 shallow, bits 0-3 = the shores; its pictures start in bank 10, 16 per
 * animation step, 3 steps per depth. Colors: 16 at $7C83.
 * World: 256 x 256 squares, banks 4 (at $4000) and 5 (at $8000), in 16 x 16 blocks: 16 row pointers at $4000 +
 * $200 * block x + $20 * block y, each row packed (bit 7 = count, then the value; else one value), value -> tile and
 * second byte at $6000 + 2 * value ($0EE8).
 * Places ($C9A0): 1 = Lord British's castle, 2 = its upper floor (a ladder leads there), 3 .. 17 = the others in the order of
 * k_place; bank 15 $8077 + 2 * place -> 256 bytes of people, then 32 x 32 tiles, packed (0 = end, n < $80 = the next byte
 * n times, else n & $7F bytes as they are); the second byte of a tile at bank 15 $8100 + tile ($0E6C / $116B).
 * Dungeons: place $12 + n; bank and list address at $2A81 + 3 * n -> its first word = 8 floors of 16 x 16 cells, packed the
 * same way ($2A5C), in RAM at $D000 while inside; cell -> picture 0-15 at bank 16 $8200, pictures in bank 14 (512 bytes
 * each: 4 animation steps).
 * What the game shows: the 11 x 11 squares around the party, the ground at $D800, what is in sight at $D900 (2 bytes each, tile
 * $7E = out of sight). Those become "explored", at the moment the game has worked them out: [insn_hooks] $15FA (world, places) and
 * $1311 (dungeons), once for each redraw ($129D). Not once a picture: the party's square changes first, and for some pictures the last
 * view, or that of another map, still stands at $D900. The game state $C600 is $91 / $92 / $93 in the world / a place / a dungeon
 * ($C99F = 0 / 1 / 2); the party is at $C953 / $C954, on floor $C970.
 * Kept per save slot, with the notebook (u4_notes.c), in "<save>.u4map": [insn_hooks] a new party (bank 3 $9724) starts
 * empty, saving (bank 2 $943F) writes the slot's copy, loading (bank 3 $8D9C) takes it back; the slot 0-2 = (IX+$1A).
 * Side panel (F2 / pad R1): the party (level, HP, experience and what the next level needs: 100, 200, 400 .. 6400, Lord
 * British raises it), torches / gems / keys ($C913), the map around the party, Britannia. While a slot is chosen ("Journey
 * onward": state $C600 = $85, its task waits at bank 3 $8CE3; Camp, Save: bank 2 $93BA; the slot = $C31A) it shows that slot
 * from the cartridge RAM: 1196 bytes at $9000 + $500 * slot = $C500 (256 bytes), $C651 (876), $C1C0 (64); empty = 0 at $8040 + $40 * slot.
 * EXPLORED: of a place and of a dungeon's floor counts what can be seen at all (find_can): the game's rules of sight (p_look, d_look) from
 * every square the party can get to. At 100 % the whole map opens, also what nobody can see (corners behind walls). A place with all its floors
 * at 100 % is complete: a check mark at its letter and its name, and one more in the count beside the map of Britannia.
 * Test env: U4_MAP_LOG=1, U4_MAP_KEYS (keys for the page), U4_MAP_WALK (explored squares along a route), U4_MAP_CHECK=1 (at the start:
 * how much of each map can be seen; p_look and d_look against what the game shows, at every redraw), U4_MAP_DUMP=<file> (the explored
 * squares, struct Seen, written anew with every new one).
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "hud.h"
#include "../Shared/qol.h"
#include "safe_file.h"
#include "sms_runtime.h"

extern uint8_t *glue_rom_image(size_t *size);
extern const uint8_t *glue_sram_image(size_t *size);

#define SQ     12                                   /* pixels of a square */
#define WHITE  0xFFFFFFFFu
#define GREY   0xFF8C96AAu
#define CYAN   0xFF60D0FFu
#define YEL    0xFFFFE040u
#define BLACK  0xFF000000u
#define FOG    0xFF161A24u
#define NPLACE 18                                   /* index = $C9A0; 0 = not used */
#define NDUN   8
#define V_WORLD 0                                   /* views of the page: 0 world, 1..17 places, 18..25 dungeons */
#define V_DUN   18
#define NVIEW   (V_DUN + NDUN)

int u4_map_reveal;                                  /* option MAP REVEAL: 0 explored, 1 whole map */

/* the places: name, the world square that leads in, the badge on the world map (letters, not colors) */
static const struct { const char *name; uint8_t x, y; char badge; } k_place[NVIEW] = {
    { "BRITANNIA", 0, 0, 0 }, { "LORD BRITISH'S CASTLE", 0x56, 0x6B, 'C' }, { "LORD BRITISH'S CASTLE, UPPER FLOOR", 0, 0, 0 },
    { "THE LYCAEUM", 0xDA, 0x6B, 'C' }, { "EMPATH ABBEY", 0x1C, 0x32, 'C' }, { "SERPENT'S HOLD", 0x92, 0xF1, 'C' },
    { "MOONGLOW", 0xE8, 0x87, 'T' }, { "BRITAIN", 0x52, 0x6A, 'T' }, { "JHELOM", 0x24, 0xDE, 'T' }, { "YEW", 0x3A, 0x2B, 'T' },
    { "MINOC", 0x9F, 0x14, 'T' }, { "TRINSIC", 0x6A, 0xB8, 'T' }, { "SKARA BRAE", 0x16, 0x80, 'T' }, { "MAGINCIA", 0xBB, 0xA9, 'T' },
    { "PAWS", 0x62, 0x91, 'T' }, { "BUCCANEER'S DEN", 0x88, 0x9E, 'T' }, { "VESPER", 0xC9, 0x3B, 'T' }, { "COVE", 0x88, 0x5A, 'T' },
    { "DECEIT", 0xF0, 0x49, 'D' }, { "DESPISE", 0x5B, 0x43, 'D' }, { "DESTARD", 0x48, 0xA8, 'D' }, { "WRONG", 0x7E, 0x14, 'D' },
    { "COVETOUS", 0x9C, 0x1B, 'D' }, { "SHAME", 0x3A, 0x66, 'D' }, { "HYTHLOTH", 0xEF, 0xF0, 'D' }, { "THE ABYSS", 0xE9, 0xE9, 'D' } };
static const struct { const char *name; uint8_t x, y; } k_shrine[8] = {
    { "SHRINE OF HONESTY", 0xE9, 0x42 }, { "SHRINE OF COMPASSION", 0x80, 0x5C }, { "SHRINE OF VALOR", 0x24, 0xE5 }, { "SHRINE OF JUSTICE", 0x49, 0x0B },
    { "SHRINE OF SACRIFICE", 0xCD, 0x2D }, { "SHRINE OF HONOR", 0x51, 0xCF }, { "SHRINE OF SPIRITUALITY", 0xA6, 0x13 }, { "SHRINE OF HUMILITY", 0xE7, 0xD8 } };
#define TILE_SHRINE 0x1E

/* ---- the ROM's maps and pictures ---- */
static const uint8_t *s_rom; static size_t s_rom_n;
static uint32_t s_pal[16];
static uint8_t  s_gfx[256][SQ * SQ], s_water[3][16][SQ * SQ], s_dgfx[16][SQ * SQ];   /* color numbers */
static uint32_t s_mini[256][16], s_wmini[3][16][16];                                  /* 4 x 4 averages, for the overview */
static uint8_t  w_tile[256][256], w_attr[256][256];
static uint8_t  p_tile[NPLACE][32][32], p_attr[256];
static uint8_t  d_cell[NDUN][8][16][16], d_pic[256];

typedef struct { uint8_t w[8192], p[NPLACE][128], d[NDUN][8][32]; } Seen;           /* explored squares, one bit each */
static Seen s_seen;
static const Seen *s_show = &s_seen; static int s_who;                               /* what is drawn: the game being played, or save slot 1-3 */
static uint32_t s_ver = 1;                          /* changes with every newly explored square */

static uint8_t rb(int bank, int a) { size_t o = (size_t)bank * 0x4000 + (a & 0x3FFF); return o < s_rom_n ? s_rom[o] : 0; }
static int rw(int bank, int a) { return rb(bank, a) | rb(bank, a + 1) << 8; }
static bool bit(const uint8_t *m, unsigned i) { return m[i >> 3] >> (i & 7) & 1; }
static bool set_bit(uint8_t *m, unsigned i) { if (bit(m, i)) return false; m[i >> 3] |= (uint8_t)(1u << (i & 7)); return true; }

static void picture(int bank, int a, uint8_t *out)
{
    for (int y = 0; y < SQ; y++)
        for (int x = 0; x < SQ; x++) {
            int g = a + (x >> 3) * 60 + y * 5, b = 7 - (x & 7), c = 0;
            for (int p = 0; p < 4; p++) c |= (rb(bank, g + 1 + p) >> b & 1) << p;
            out[y * SQ + x] = (uint8_t)c;
        }
}
static void mini(const uint8_t *px, uint32_t *out)
{
    for (int y = 0; y < 4; y++)
        for (int x = 0; x < 4; x++) {
            unsigned r = 0, g = 0, b = 0;
            for (int k = 0; k < 9; k++) {
                uint32_t c = s_pal[px[(y * 3 + k / 3) * SQ + x * 3 + k % 3]];
                r += c >> 16 & 255; g += c >> 8 & 255; b += c & 255;
            }
            out[y * 4 + x] = BLACK | (r / 9) << 16 | (g / 9) << 8 | b / 9;
        }
}
static int unpack(int bank, int p, uint8_t *out, int n)
{
    for (int o = 0;;) {
        int c = rb(bank, p++);
        if (!c) return p;
        if (c & 0x80) { for (int i = 0; i < (c & 0x7F); i++) { uint8_t v = rb(bank, p++); if (o < n) out[o++] = v; } }
        else { uint8_t v = rb(bank, p++); for (int i = 0; i < c; i++) if (o < n) out[o++] = v; }
    }
}
static void decode_rom(void)
{
    for (int i = 0; i < 16; i++) {
        uint8_t v = rb(1, 0x7C83 + i);
        s_pal[i] = BLACK | (uint32_t)((v & 3) * 85) << 16 | (uint32_t)((v >> 2 & 3) * 85) << 8 | (uint32_t)((v >> 4 & 3) * 85);
    }
    for (int t = 0; t < 256; t++) { picture(6 + (t >> 7), (t & 127) * 128, s_gfx[t]); mini(s_gfx[t], s_mini[t]); }
    for (int k = 0; k < 3; k++)
        for (int e = 0; e < 16; e++) { int n = k * 0x30 + e; picture(10 + (n >> 7), (n & 127) * 128, s_water[k][e]); mini(s_water[k][e], s_wmini[k][e]); }
    for (int i = 0; i < 16; i++) picture(14, i * 512, s_dgfx[i]);
    /* $4000-$7FFF = bank 4, $8000-$BFFF = bank 5 */
    #define WB(a) rb(4 + ((a) >> 15), (a))
    for (int bx = 0; bx < 16; bx++)
        for (int by = 0; by < 16; by++)
            for (int r = 0; r < 16; r++) {
                int q = 0x4000 + bx * 0x200 + by * 0x20 + r * 2, p = WB(q) | WB(q + 1) << 8;
                for (int x = 0; x < 16;) {
                    int v = WB(p), n = 1; p++;
                    if (v & 0x80) { n = v & 0x7F; v = WB(p); p++; }
                    for (; n > 0 && x < 16; n--, x++) {
                        w_tile[by * 16 + r][bx * 16 + x] = WB(0x6000 + v * 2);
                        w_attr[by * 16 + r][bx * 16 + x] = WB(0x6001 + v * 2);
                    }
                }
            }
    #undef WB
    for (int t = 0; t < 256; t++) { p_attr[t] = rb(15, 0x8100 + t); d_pic[t] = rb(16, 0x8200 + t) & 15; }
    for (int n = 1; n < NPLACE; n++) unpack(15, rw(15, 0x8077 + 2 * n) + 256, &p_tile[n][0][0], 1024);
    for (int n = 0; n < NDUN; n++) {
        int bank = rb(0, 0x2A81 + 3 * n), list = rw(0, 0x2A82 + 3 * n);
        unpack(bank, rw(bank, list), &d_cell[n][0][0][0], 2048);
    }
}
/* what the party sees in a dungeon ($27E7): eight rays of 5 squares, and from every open square of a ray two more, 45 degrees to its
   sides, as long as what is left of it. Doors, rooms, secret doors and walls (pictures 12-15) stop them. */
static bool d_open(int n, int fl, int x, int y) { int p = d_pic[d_cell[n][fl][y & 15][x & 15]]; return p && p < 12; }
static void d_ray(uint8_t *m, int n, int fl, int x, int y, int dir, int len, bool sides)
{
    static const int8_t dx[8] = { 0, 1, 1, 1, 0, -1, -1, -1 }, dy[8] = { -1, -1, 0, 1, 1, 1, 0, -1 };
    while (len-- > 0) {
        x += dx[dir]; y += dy[dir];
        set_bit(m, (unsigned)((y & 15) * 16 + (x & 15)));
        if (!d_open(n, fl, x, y)) return;
        if (sides) for (int t = -1; t <= 1; t += 2) d_ray(m, n, fl, x, y, (dir + t) & 7, len, false);
    }
}
static void d_look(uint8_t *m, int n, int fl, int x, int y)
{
    set_bit(m, (unsigned)(y * 16 + x));
    for (int dir = 0; dir < 8; dir++) d_ray(m, n, fl, x, y, dir, 5, true);
}
/* ... and in a place ($1931): everything that hangs together with the party's square inside the 11 x 11 window, and what stops
   the view around it. The game's own fill, line by line: standing in a forest or a doorway it does not go up and down from
   the party's square if the left one is open. g: a border around the window; bit 0 = stops the view or done, bit 1 = seen. */
static int p_at(int n, int x, int y) { return x >= 0 && y >= 0 && x < 32 && y < 32 ? p_tile[n][y][x] : 4; }        /* outside: grass */
static int p_fill(uint8_t *g, int l, bool right, int c)       /* c: which lines beside this one are noted; the second fill goes on with the first one's */
{
    int todo[128], k = 0;
    for (;; right = false, l = todo[--k]) {
        if (!right) {                                /* $19EA: to the left end of the line */
            c = 0;
            do l--; while (!(g[l] & 1));
            g[l] = 3; g[l + 13] |= 2; g[l - 13] |= 2; l++;
        }
        for (bool go = !right || !(g[l] & 1); go; go = !(g[l] & 1)) {            /* $1A00: to the right, noting the lines above and below */
            g[l] = 3;
            for (int s = 1, d = 13; s < 3; s++, d = -13) {
                if (g[l + d] & 1) { c &= ~s; g[l + d] |= 2; }
                else if (!(c & s)) { c |= s; if (k < 128) todo[k++] = l + d; }
            }
            l++;
        }
        g[l] |= 2; g[l + 13] |= 2; g[l - 13] |= 2;                                     /* $1A35 */
        if (!k) return c;
    }
}
static void p_look(uint8_t *m, int n, int x, int y)
{
    uint8_t g[13 * 13];
    for (int i = 0; i < 169; i++) {
        int c = i % 13, r = i / 13, t = p_at(n, x + c - 6, y + r - 6);
        g[i] = c % 12 == 0 || r % 12 == 0 || t == 6 || t == 8 || t == 0x49 || t == 0x7E || t == 0x7F || t == 0x3A || t == 0x3B
               || (t == 0x70 && abs(c - 6) + abs(r - 6) != 1);                         /* $70: open from the square beside it */
    }
    p_fill(g, 85, true, p_fill(g, 84, false, 0));
    for (int i = 0; i < 169; i++) {
        int c = i % 13, r = i / 13, X = x + c - 6, Y = y + r - 6;
        if ((g[i] & 2) && c % 12 && r % 12 && X >= 0 && Y >= 0 && X < 32 && Y < 32 && p_tile[n][Y][X] != 0x7E) set_bit(m, (unsigned)(Y * 32 + X));       /* ($7E as ground: black, never "in sight") */
    }
}
/* The squares that can be seen at all, from where the party can really stand (the world: not worked out, the balloon shows all of it).
   Dungeons: every cell but walls and battle rooms (it goes in from the doorway and comes out beside the room); all of them can be reached,
   some only by the spells Up and Down, but for a ring of corridors on the Abyss' floor 3 that nothing leads to. */
static Seen s_can;
static int pct(int v, int fl), unseen(int v, int fl, int *all), kind_count(char badge, int *done);
static void find_can(void)
{
    for (int n = 0; n < NDUN; n++) for (int fl = 0; fl < 8; fl++)
        for (int i = 0; i < 256; i++) {
            int x = i & 15, y = i >> 4, c = d_cell[n][fl][y][x];
            if (c >= 0xF0 || c >> 4 == 0xD || (n == 7 && fl == 2 && (x == 1 || x == 2 || y == 1 || y == 2))) continue;
            d_look(s_can.d[n][fl], n, fl, x, y);
        }
    bool go[256] = { false };                        /* the tiles one can stand on ($3EC8), doors, the field a spell takes away */
    for (int i = 0; i < 39; i++) go[rb(0, 0x3EC8 + i)] = true;
    go[0x3A] = go[0x3B] = go[0x45] = true;
    for (int n = 1; n < NPLACE; n++) {
        static uint8_t in[1024]; static int todo[1024]; int k = 0;
        memset(in, 0, sizeof in);
        for (int i = 0, p = rw(15, 0x8077 + 2 * n); i < 32; i++, p += 8)            /* people who never move (bank 2 $B77E) are in the way */
            if (rb(15, p + 3) && !rb(15, p + 6)) in[(rb(15, p + 2) & 31) * 32 + (rb(15, p + 1) & 31)] = 1;
        int door = n == 2 ? -1 : n <= 5 ? 30 * 32 + 15 : 15 * 32 + 1;       /* the way in: a castle's gate (15, 30), a town's road (1, 15); the upper floor: ladders */
        for (int i = 0; i < 1024; i++) {
            int t = p_tile[n][i >> 5][i & 31];
            if (!in[i] && (i == door || t == 0x1B || t == 0x1C)) { in[i] = 1; todo[k++] = i; }
        }
        while (k) {
            int i = todo[--k], x = i & 31, y = i >> 5;
            p_look(s_can.p[n], n, x, y);
            for (int d = 0; d < 4; d++) {
                int X = x + (d == 0) - (d == 1), Y = y + (d == 2) - (d == 3), j = Y * 32 + X;
                if (X >= 0 && Y >= 0 && X < 32 && Y < 32 && !in[j] && go[p_tile[n][Y][X]]) { in[j] = 1; todo[k++] = j; }
            }
        }
    }
    for (int v = 1; v < NVIEW && getenv("U4_MAP_CHECK"); v++)
        for (int fl = 0, all; fl < (v < V_DUN ? 1 : 8); fl++) {
            unseen(v, fl, &all);
            fprintf(stderr, "[u4_map] %s floor %d: %d squares can be seen\n", k_place[v].name, fl + 1, all);
        }
}
/* the picture of a square: 144 color numbers */
static const uint8_t *tile_px(int tile, int attr)
{
    int k = attr >> 5 & 3;
    return (attr & 0x80) && k ? s_water[k - 1][attr & 15] : s_gfx[tile];
}

/* ---- every frame: what the party sees ---- */
static bool mlog(void) { static int on = -1; if (on < 0) on = getenv("U4_MAP_LOG") != NULL; return on; }
static int s_at = -1, s_floor;                      /* the view the party is on (V_...), the dungeon floor; -1 = not playing */
static int s_px, s_py;                              /* its square there */
static int s_last = -1, s_lx, s_ly, s_lfl;          /* the last such view (battles, shrines: the panel keeps showing it) */
static unsigned explore(uint8_t *m, unsigned i) { return set_bit(m, i); }
/* the view (V_...) of mode $C99F and place $C9A0, -1 = none */
static int view_of(int mode, int place)
{
    if (mode == 0) return V_WORLD;
    if (mode == 1 && place >= 1 && place < NPLACE) return place;
    return mode == 2 && place >= 0x12 && place < 0x12 + NDUN ? V_DUN + place - 0x12 : -1;
}
static void walk_test(void)
{
    const char *e = getenv("U4_MAP_WALK");           /* "x,y x,y ...": squares along the lines between these */
    int x, y, n, lx = -1, ly = -1;
    while (e && sscanf(e, " %d,%d%n", &x, &y, &n) == 2) {
        e += n;
        int dx = lx < 0 ? 0 : x - lx, dy = lx < 0 ? 0 : y - ly, st = abs(dx) > abs(dy) ? abs(dx) : abs(dy);
        if (lx < 0) { lx = x; ly = y; }
        for (int i = 0; i <= st; i++) {
            int cx = lx + (st ? dx * i / st : 0), cy = ly + (st ? dy * i / st : 0);
            for (int j = 0; j < 121; j++) explore(s_seen.w, (unsigned)(((cy + j / 11 - 5) & 255) * 256 + ((cx + j % 11 - 5) & 255)));
        }
        lx = x; ly = y;
    }
}
/* the map the party is on (V_...), its square and floor; -1 = none, or the window at $D800 is not (yet) this map around the party */
static int party_at(int *px, int *py, int *pfl)
{
    if (!s_rom) return -1;
    int mode = sms_read8(0xC99F), place = sms_read8(0xC9A0), x = sms_read8(0xC953), y = sms_read8(0xC954);
    if (mode > 2 || (sms_read8(0xC600) & 0x7F) != 0x11 + mode) return -1;       /* not playing, a battle, a change of place */
    int v = view_of(mode, place);
    if (v < 0) return -1;
    int fl = v >= V_DUN ? sms_read8(0xC970) & 7 : 0;
    int same = 0, known = 0;
    for (int i = 0; i < 121; i++) {
        int t = sms_read8((uint16_t)(0xD800 + 2 * i)), sx = x + i % 11 - 5, sy = y + i / 11 - 5, want;
        if (v == V_WORLD) want = w_tile[sy & 255][sx & 255];
        else if (v < V_DUN) { if (sx < 0 || sy < 0 || sx > 31 || sy > 31) continue; want = p_tile[v][sy][sx]; }
        else want = d_pic[sms_read8((uint16_t)(0xD000 + 256 * fl + (sy & 15) * 16 + (sx & 15)))];
        known++; same += t == want;
    }
    if (same * 4 < known * 3) return -1;
    *px = x; *py = y; *pfl = fl;
    return v;
}
void u4_map_frame(uint64_t frame)
{
    (void)frame;
    if (!s_rom) {
        s_rom = glue_rom_image(&s_rom_n);
        if (!s_rom || s_rom_n < 0x80000) { s_rom = NULL; return; }
        decode_rom();
        find_can();
        walk_test();
    }
    int x, y, fl, v = sms_read8(0xC600) & 0x80 ? party_at(&x, &y, &fl) : -1;
    s_at = v;
    if (v < 0) return;
    s_floor = fl; s_px = x; s_py = y;
    s_last = v; s_lfl = fl; s_lx = x; s_ly = y;
}
/* test: our rules of sight against the game's */
static void look_check(int v, int fl, int x, int y)
{
    static unsigned looks, bad;
    if (v == V_WORLD || !sms_read8(0xC98F) || (v >= V_DUN && !sms_read8(0xC95B))) return;       /* (no torch is lit) */
    uint8_t m[128] = { 0 }; int d = 0, w = v < V_DUN ? 32 : 16;
    for (int i = 0; i < 121; i++) {                  /* a door that is open now, a moongate, a floor changed by a test: not the ROM's map */
        int t = sms_read8((uint16_t)(0xD800 + 2 * i)), X = x + i % 11 - 5, Y = y + i / 11 - 5;
        if (t != (v < V_DUN ? p_at(v, X, Y) : d_pic[d_cell[v - V_DUN][fl][Y & 15][X & 15]])) return;
    }
    if (v < V_DUN) p_look(m, v, x, y); else d_look(m, v - V_DUN, fl, x & 15, y & 15);
    for (int i = 0; i < 121; i++) {
        int X = x + i % 11 - 5, Y = y + i / 11 - 5;
        if (i == 60 || (v < V_DUN && (X < 0 || Y < 0 || X > 31 || Y > 31))) continue;     /* (60 = the party's own square) */
        d += (sms_read8((uint16_t)(0xD900 + 2 * i)) != 0x7E) != bit(m, (unsigned)((Y & (w - 1)) * w + (X & (w - 1))));
    }
    looks++; bad += d != 0;
    if (d || looks % 100 == 0) fprintf(stderr, "[u4_map] check %s floor %d at %d,%d: %d squares wrong (%u of %u looks)\n", k_place[v].name, fl + 1, x, y, d, bad, looks);
}
/* [insn_hooks] $15FA, $1311: the game has just worked out what is in sight */
int u4_view(void)
{
    int x, y, fl, v = party_at(&x, &y, &fl);
    if (v < 0) return 0;
    static int check = -1; if (check < 0) check = getenv("U4_MAP_CHECK") != NULL;
    if (check) look_check(v, fl, x, y);
    unsigned n = 0;
    for (int i = 0; i < 121; i++) {
        if (i != 60 && sms_read8((uint16_t)(0xD900 + 2 * i)) == 0x7E) continue;       /* out of sight; 60 = the party's own square, in dungeons put there later */
        int sx = x + i % 11 - 5, sy = y + i / 11 - 5;
        if (v == V_WORLD) n += explore(s_seen.w, (unsigned)((sy & 255) * 256 + (sx & 255)));
        else if (v < V_DUN) { if (sx >= 0 && sy >= 0 && sx < 32 && sy < 32) n += explore(s_seen.p[v], (unsigned)(sy * 32 + sx)); }
        else n += explore(s_seen.d[v - V_DUN][fl], (unsigned)((sy & 15) * 16 + (sx & 15)));
    }
    const char *dump = n ? getenv("U4_MAP_DUMP") : NULL;
    if (dump) { FILE *f = fopen(dump, "wb"); if (f) { fwrite(&s_seen, 1, sizeof s_seen, f); fclose(f); } }
    if (n) { s_ver++; if (mlog()) fprintf(stderr, "[u4_map] %s floor %d at %d,%d: %u new squares, %d%%\n", k_place[v].name, fl + 1, x, y, n, pct(v, fl)); }
    return 0;
}

/* ---- kept per save slot: "U4M1", then per slot a byte (1 = used), the explored squares, the notebook ---- */
extern uint16_t u4_heard[16][16];
static struct { bool used; Seen seen; uint16_t heard[16][16]; } s_slot[3];
static void keep_save(void)
{
    char p[1100]; qol_save_file(p, sizeof p, ".u4map");
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "wb"); if (!f) return;
    fwrite("U4M1", 1, 4, f);
    for (int n = 0; n < 3; n++) {
        fputc(s_slot[n].used, f);
        fwrite(&s_slot[n].seen, 1, sizeof(Seen), f);
        for (int i = 0; i < 256; i++) { uint16_t v = s_slot[n].heard[i >> 4][i & 15]; fputc(v & 255, f); fputc(v >> 8, f); }
    }
    safe_fclose(f, p);
}
static void keep_load(void)
{
    char p[1100], m[4]; qol_save_file(p, sizeof p, ".u4map");
    FILE *f = p[0] ? fopen(p, "rb") : NULL; if (!f) return;
    if (fread(m, 1, 4, f) == 4 && !memcmp(m, "U4M1", 4))
        for (int n = 0; n < 3; n++) {
            uint8_t h[512]; int u = fgetc(f);
            if (u == EOF || fread(&s_slot[n].seen, 1, sizeof(Seen), f) != sizeof(Seen) || fread(h, 1, 512, f) != 512) break;
            for (int i = 0; i < 256; i++) s_slot[n].heard[i >> 4][i & 15] = (uint16_t)(h[2 * i] | h[2 * i + 1] << 8);
            s_slot[n].used = u != 0;
        }
    fclose(f);
}
static int slot_of(void) { int n = sms_read8((uint16_t)(g_z80.ix + 0x1A)); return n < 3 ? n : -1; }
/* [insn_hooks] bank 2 $943F: the game is saved */
int u4_saved(void)
{
    int n = slot_of(); if (n < 0) return 0;
    s_slot[n].used = true; s_slot[n].seen = s_seen; memcpy(s_slot[n].heard, u4_heard, sizeof u4_heard); s_ver++;
    if (mlog()) fprintf(stderr, "[u4_map] saved with slot %d\n", n + 1);
    keep_save();
    return 0;
}
/* [insn_hooks] bank 3 $8D9C: a saved game is loaded */
int u4_loaded(void)
{
    int n = slot_of(); if (n < 0) return 0;
    if (s_slot[n].used) { s_seen = s_slot[n].seen; memcpy(u4_heard, s_slot[n].heard, sizeof u4_heard); }
    else { memset(&s_seen, 0, sizeof s_seen); memset(u4_heard, 0, sizeof u4_heard); }        /* a save from elsewhere */
    s_ver++;
    if (mlog()) {
        int t, c, d, nt = kind_count('T', &t), nc = kind_count('C', &c), nd = kind_count('D', &d);
        fprintf(stderr, "[u4_map] loaded slot %d%s, complete: %d of %d towns, %d of %d castles, %d of %d dungeons\n", n + 1, s_slot[n].used ? "" : " (no map yet)", t, nt, c, nc, d, nd);
    }
    return 0;
}
/* [insn_hooks] bank 3 $9724: a new party is made */
int u4_new_game(void)
{
    memset(&s_seen, 0, sizeof s_seen); memset(u4_heard, 0, sizeof u4_heard); s_ver++;
    if (mlog()) fprintf(stderr, "[u4_map] new game\n");
    return 0;
}

/* ---- the page ----
   Zoom 0 = the whole map; 1 / 2 (the world: 64 / 22 squares high; a place: 16) = a part around the cursor. Arrows move the
   cursor, confirm / L2 / R2 zoom, X / Y = the other maps seen; in a dungeon the arrows change the floor. */
static int  s_view = -1, s_fl, s_cx, s_cy, s_zoom;
static const uint8_t *map_of(const Seen *s, int v, int fl) { return v == V_WORLD ? s->w : v < V_DUN ? s->p[v] : s->d[v - V_DUN][fl]; }
static int side_of(int v) { return v == V_WORLD ? 256 : v < V_DUN ? 32 : 16; }
static bool seen_sq(int v, int fl, int x, int y) { int m = side_of(v); return u4_map_reveal || bit(map_of(s_show, v, fl), (unsigned)((y & (m - 1)) * m + (x & (m - 1)))); }
static bool any(const uint8_t *m, size_t n) { for (size_t i = 0; i < n; i++) if (m[i]) return true; return false; }
static bool view_ok(int v)
{
    if (v == V_WORLD || v == s_at || u4_map_reveal) return true;
    return v < V_DUN ? any(s_seen.p[v], sizeof s_seen.p[v]) : any(s_seen.d[v - V_DUN][0], sizeof s_seen.d[0]);
}
/* how many squares that can be seen are still missing; 0 = the whole map opens (part) */
static int unseen(int v, int fl, int *all)
{
    const uint8_t *m = map_of(s_show, v, fl), *can = map_of(&s_can, v, fl);
    int left = 0, t = side_of(v) * side_of(v); *all = 0;
    for (int i = 0; i < t; i++) if (v == V_WORLD || bit(can, (unsigned)i)) { ++*all; left += !bit(m, (unsigned)i); }
    return left;
}
static int pct(int v, int fl) { int all, left = unseen(v, fl, &all); return qol_percent(left, all); }
/* the same for a whole place, number p in k_place: Lord British's castle has two floors (views 1 and 2), a dungeon eight */
static int place_left(int p, int *all)
{
    int left = 0; *all = 0;
    for (int fl = 0, n; fl < (p >= V_DUN ? NDUN : p == 1 ? 2 : 1); fl++) { left += unseen(p < V_DUN ? p + fl : p, fl, &n); *all += n; }
    return left;
}
static bool complete(int p) { int all; return p > 0 && !place_left(p, &all); }      /* (0 = a shrine: no map of its own) */
static int kind_count(char badge, int *done)        /* how many places have this letter, and how many of them are complete */
{
    int n = 0; *done = 0;
    for (int p = 1; p < NVIEW; p++) if (k_place[p].badge == badge) { n++; *done += complete(p); }
    return n;
}
static void cursor_home(void)
{
    s_fl = s_view == s_at ? s_floor : 0;
    if (s_view == s_at) { s_cx = s_px; s_cy = s_py; return; }
    if (s_view == V_WORLD && s_at > 0) { int p = s_at == 2 ? 1 : s_at; s_cx = k_place[p].x; s_cy = k_place[p].y; return; }
    s_cx = s_cy = side_of(s_view) / 2;
}
static int zooms(int v) { return v == V_WORLD ? 2 : v < V_DUN ? 1 : 0; }
static void map_key(int key)
{
    if (s_view < 0) return;
    if (key == HUD_KEY_PREV || key == HUD_KEY_NEXT) {
        int d = key == HUD_KEY_NEXT ? 1 : NVIEW - 1;
        for (int i = 1; i <= NVIEW; i++) if (view_ok((s_view + d * i) % NVIEW)) { s_view = (s_view + d * i) % NVIEW; break; }
        s_zoom = 0; cursor_home();
        return;
    }
    if (key == HUD_KEY_SELECT) s_zoom = s_zoom < zooms(s_view) ? s_zoom + 1 : 0;
    else if (key == HUD_KEY_ZOOM_IN) { if (s_zoom < zooms(s_view)) s_zoom++; }
    else if (key == HUD_KEY_ZOOM_OUT) { if (s_zoom) s_zoom--; }
    else if (s_view >= V_DUN) {
        if ((key == HUD_KEY_UP || key == HUD_KEY_LEFT) && s_fl > 0) s_fl--;
        else if ((key == HUD_KEY_DOWN || key == HUD_KEY_RIGHT) && s_fl < 7) s_fl++;
    } else {
        int st = s_view == V_WORLD ? (s_zoom == 0 ? 4 : s_zoom == 1 ? 2 : 1) : 1, m = side_of(s_view) - 1;
        if (key == HUD_KEY_LEFT) s_cx -= st; else if (key == HUD_KEY_RIGHT) s_cx += st;
        else if (key == HUD_KEY_UP) s_cy -= st; else if (key == HUD_KEY_DOWN) s_cy += st;
        if (s_view == V_WORLD) { s_cx &= 255; s_cy &= 255; }          /* the world goes round */
        else { s_cx = s_cx < 0 ? 0 : s_cx > m ? m : s_cx; s_cy = s_cy < 0 ? 0 : s_cy > m ? m : s_cy; }
    }
}
static int map_back(void) { if (!s_zoom) return 0; s_zoom--; return 1; }
void u4_map_hud_closed(void) { s_view = -1; s_zoom = 0; }

static int s_space = HUD_SPACE_GAME;                /* what is drawn into: the page or the panel */
static void blit(uint32_t *b, int bw, int bh, float dx, float dy, float dw, float dh, const uint32_t *pic, int pw, int ph, uint32_t gen)
{
    if (hud_hires()) { hud_image(s_space, dx, dy, dw, dh, pic, pw, ph, 0, 0, pw, ph, false, gen); return; }
    for (int y = 0; y < (int)dh; y++)
        for (int x = 0; x < (int)dw; x++) {
            int X = (int)dx + x, Y = (int)dy + y;
            if (X >= 0 && Y >= 0 && X < bw && Y < bh) b[(size_t)Y * bw + X] = pic[(size_t)(int)(y * ph / dh) * pw + (int)(x * pw / dw)];
        }
}
static void box(float x, float y, float w, float h, float t, uint32_t c)
{
    if (!hud_hires()) return;
    hud_rect(s_space, x, y, w, t, c); hud_rect(s_space, x, y + h - t, w, t, c);
    hud_rect(s_space, x, y, t, h, c); hud_rect(s_space, x + w - t, y, t, h, c);
}
/* a place on the world map: n = 0 ..; false = no more; p = its number in k_place, 0 = a shrine */
static bool spot(int n, const char **name, int *x, int *y, char *b, int *p)
{
    if (n < NVIEW - 2) {
        int i = *p = n ? n + 2 : 1;                   /* (2 = the castle's upper floor) */
        *name = k_place[i].name; *x = k_place[i].x; *y = k_place[i].y; *b = k_place[i].badge;
        return true;
    }
    n -= NVIEW - 2; *p = 0;
    if (n < 8) { *name = k_shrine[n].name; *x = k_shrine[n].x; *y = k_shrine[n].y; *b = 'S'; return true; }
    return false;
}
/* Letters and names are drawn into the pictures (the window lays those over the menu's own text): k = font scale.
   A letter on a dark plate with a light rim, centered on (cx, cy): readable without colors. */
static void badge(uint32_t *pic, int w, int h, int cx, int cy, char c, int k)
{
    char t[2] = { c, 0 };
    int x = cx - 7 * k / 2, y = cy - 9 * k / 2;
    hud_fill(pic, w, h, x - k, y - k, x + 8 * k, y + 10 * k, WHITE, false);
    hud_fill(pic, w, h, x, y, x + 7 * k, y + 9 * k, BLACK, false);
    hud_text_scaled(pic, w, h, x + k, y + k, t, WHITE, k);
}
/* the check mark of a place that is complete: 8 x 7 dots of k pixels on a dark plate (a sign, not a color) */
static void tick(uint32_t *pic, int w, int h, int x, int y, int k)
{
    static const uint8_t k_tick[7] = { 0x01, 0x03, 0x06, 0x8C, 0xD8, 0x70, 0x20 };
    hud_fill(pic, w, h, x - k, y - k, x + 9 * k, y + 8 * k, BLACK, false);
    for (int r = 0; r < 7; r++) for (int c = 0; c < 8; c++)
        if (k_tick[r] >> (7 - c) & 1) hud_fill(pic, w, h, x + c * k, y + r * k, x + (c + 1) * k, y + (r + 1) * k, 0xFF7CF07Cu, false);
}
typedef struct { int x, y, x1, y1; } Rect;
static void name_tag(uint32_t *pic, int w, int h, int cx, int y, const char *t, int k, Rect *used, int *n, bool done)
{
    int tw = 6 * k * (int)strlen(t) + (done ? 10 * k : 0), x = cx - tw / 2;
    if (x < 2 * k) x = 2 * k; if (x + tw > w - 2 * k) x = w - 2 * k - tw;
    if (y > h - 10 * k) y = h - 10 * k;
    for (int i = 0; i < *n; i++)                      /* below another name, not over it */
        if (x - 2 * k < used[i].x1 && x + tw + k > used[i].x && y - k < used[i].y1 && y + 9 * k > used[i].y) { y = used[i].y1 + k; i = -1; }
    used[*n] = (Rect){ x - 2 * k, y - k, x + tw + k, y + 9 * k }; ++*n;
    hud_fill(pic, w, h, x - 2 * k, y - k, x + tw + k, y + 9 * k, BLACK, false);
    if (done) tick(pic, w, h, x + tw - 9 * k, y, k);
    hud_text_scaled(pic, w, h, x, y, t, WHITE, k);
}
typedef struct { uint32_t *pic, ver, gen; int rev, who; } World;                    /* one for the game, one for a save slot */
static World s_live, s_saved;
static uint32_t *overview(World *o, uint32_t *gen)  /* the world, 4 x 4 pixels per square, with a letter on every known place */
{
    if (!o->pic) { o->pic = malloc(1024 * 1024 * 4); o->rev = -1; }
    uint32_t *const pic = o->pic;
    if (!pic) return NULL;
    if (o->ver != s_ver || o->rev != u4_map_reveal || o->who != s_who) {
        for (int y = 0; y < 256; y++)
            for (int x = 0; x < 256; x++) {
                int a = w_attr[y][x], k = a >> 5 & 3;
                const uint32_t *m = (a & 0x80) && k ? s_wmini[k - 1][a & 15] : s_mini[w_tile[y][x]];
                bool on = seen_sq(V_WORLD, 0, x, y);
                for (int j = 0; j < 16; j++) pic[(size_t)(y * 4 + j / 4) * 1024 + x * 4 + j % 4] = on ? m[j] : FOG;
            }
        int bx[NVIEW + 8], by[NVIEW + 8], n = 0, x, y, p; const char *nm; char b;
        for (int i = 0; spot(i, &nm, &x, &y, &b, &p); i++) {
            if (!seen_sq(V_WORLD, 0, x, y)) continue;
            int cx = x * 4 + 2, cy = y * 4 + 2;
            for (int k = 0; k < n; k++)               /* beside, not on top of another one (Britain and the castle) */
                if (abs(cx - bx[k]) < 28 && abs(cy - by[k]) < 34) { cx = bx[k] + (cx >= bx[k] ? 28 : -28); k = -1; if (cx < 0 || cx > 1023) break; }
            bx[n] = cx; by[n++] = cy;
            badge(pic, 1024, 1024, cx, cy, b, 3);
            if (complete(p)) tick(pic, 1024, 1024, cx - 12, cy + 20, 3);
        }
        o->ver = s_ver; o->rev = u4_map_reveal; o->who = s_who; o->gen++;
    }
    *gen = o->gen;
    return pic;
}
#define MAXC 100
#define MAXR 64
typedef struct { uint32_t *px; int k[10]; uint32_t ver, gen; } Part;           /* one for the page, one for the panel */
static uint32_t s_page_px[MAXC * SQ * MAXR * SQ], s_pan_px[20 * SQ * 16 * SQ];
static Part s_page = { .px = s_page_px }, s_pan = { .px = s_pan_px };
/* the squares x0, y0 ... of a view; (mx, my) = where the party's marker goes (-1 = none); returns the picture's gen */
static uint32_t part(Part *p, int v, int fl, int x0, int y0, int cols, int rows, int mx, int my)
{
    uint32_t *const s_part = p->px;
    int now[10] = { v, fl, x0, y0, cols, rows, u4_map_reveal, mx, my, s_who };
    if (p->ver == s_ver && !memcmp(p->k, now, sizeof now)) return p->gen;
    memcpy(p->k, now, sizeof now); p->ver = s_ver; p->gen += 7919;
    int m = side_of(v), all; bool open = v != V_WORLD && !unseen(v, fl, &all);
    for (int r = 0; r < rows; r++)
        for (int c = 0; c < cols; c++) {
            int x = x0 + c, y = y0 + r; const uint8_t *px = NULL; uint32_t fill = BLACK;
            if (v == V_WORLD) { x &= 255; y &= 255; }
            if (x >= 0 && y >= 0 && x < m && y < m) {
                if (!open && !seen_sq(v, fl, x, y)) fill = FOG;
                else if (v == V_WORLD) px = tile_px(w_tile[y][x], w_attr[y][x]);
                else if (v < V_DUN) px = tile_px(p_tile[v][y][x], p_attr[p_tile[v][y][x]]);
                else px = s_dgfx[d_pic[d_cell[v - V_DUN][fl][y][x]]];
            }
            for (int j = 0; j < SQ; j++) {
                uint32_t *d = s_part + (size_t)(r * SQ + j) * cols * SQ + c * SQ;
                for (int i = 0; i < SQ; i++) d[i] = px ? s_pal[px[j * SQ + i]] : fill;
            }
        }
    if (v == V_WORLD) {                               /* the names of the known places */
        int x, y, pl, nr = 0; const char *nm; char b; Rect used[NVIEW + 9];
        if (mx >= 0) {                                /* no name over the party's marker */
            int px = ((mx - x0) & 255) * SQ + SQ / 2, py = ((my - y0) & 255) * SQ + SQ / 2;
            used[nr++] = (Rect){ px - SQ, py - SQ, px + SQ, py + SQ };
        }
        for (int i = 0; spot(i, &nm, &x, &y, &b, &pl); i++) {
            int c = (x - x0) & 255, r = (y - y0) & 255;
            if (c < cols && r < rows && seen_sq(V_WORLD, 0, x, y)) name_tag(s_part, cols * SQ, rows * SQ, c * SQ + SQ / 2, (r + 1) * SQ + 6, nm, rows > 30 ? 3 : 1, used, &nr, complete(pl));
        }
    }
    return p->gen;
}
static void map_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    if (!s_rom) { hud_text(fb, w, h, x0 + 4, y0, "NO MAP", GREY); return; }
    if (s_view < 0) { s_view = s_at >= 0 ? s_at : V_WORLD; cursor_home(); }
    {   static int sent; const char *k = getenv("U4_MAP_KEYS");      /* test: keys for this page (L R U D A X Y) */
        if (k && !sent) { sent = 1; for (; *k; k++) map_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT : *k == 'U' ? HUD_KEY_UP :
                *k == 'D' ? HUD_KEY_DOWN : *k == 'A' ? HUD_KEY_SELECT : *k == 'X' ? HUD_KEY_PREV : *k == 'Y' ? HUD_KEY_NEXT : -1); } }
    int v = s_view, ly = y1 - 9;
    char t[64];
    if (v >= V_DUN) snprintf(t, sizeof t, "%s, FLOOR %d", k_place[v].name, s_fl + 1);
    else {
        const char *n, *near = NULL; int x, y, p, at = 0, best = s_zoom ? 4 : 30; char b;    /* the known place at the cursor */
        for (int i = 0; v == V_WORLD && spot(i, &n, &x, &y, &b, &p); i++) {
            int d = (x - s_cx) * (x - s_cx) + (y - s_cy) * (y - s_cy);
            if (d < best && seen_sq(V_WORLD, 0, x, y)) { best = d; near = n; at = p; }
        }
        snprintf(t, sizeof t, near ? "%s: %s" : "%s", k_place[v].name, near);
        if (at) {                                     /* ... and how much of it is explored, if "99% EXPLORED" still fits beside it */
            char q[16]; int all, left = place_left(at, &all);
            snprintf(q, sizeof q, left ? ", %d%%" : ", COMPLETE", qol_percent(left, all));
            if ((int)(strlen(t) + strlen(q)) + 14 <= (x1 - x0 - 8) / 6) strcat(t, q);
        }
    }
    hud_text(fb, w, h, x0 + 4, y0, t, CYAN);
    int all, left = unseen(v, s_fl, &all);
    qol_explored(t, sizeof t, left, all, "SQUARE", (x1 - x0 - 8) / 6 - (int)strlen(t) - 2);          /* (what fits beside the title) */
    hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    if (!hud_preview())
        hud_text(fb, w, h, x0 + 4, ly, v >= V_DUN ? "ARROWS FLOOR  X/Y OTHER MAPS" : "ARROWS MOVE  A ZOOM  X/Y OTHER MAPS", GREY);
    float bx = (float)x0 + 4, by = (float)y0 + 11, bw = (float)(x1 - x0 - 8), bh = (float)(ly - 2 - by);
    static unsigned blink; blink++;
    bool on = blink / 18 % 2 == 0;

    if (v == V_WORLD && sms_read8(0xC916)) {          /* coordinates as the sextant gives them, once the party has one */
        snprintf(t, sizeof t, "LAT %c'%c\"  LONG %c'%c\"", 'A' + (s_cy >> 4), 'A' + (s_cy & 15), 'A' + (s_cx >> 4), 'A' + (s_cx & 15));
        hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), ly, t, WHITE);
    }
    if (v == V_WORLD && s_zoom == 0) {
        uint32_t gen = 0, *pic = overview(&s_live, &gen);
        if (!pic) return;
        float s = bh / 256.f, ox = bx + (bw - 256 * s) / 2, oy = by;
        hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + 256 * s) + 1, (int)(oy + 256 * s) + 1, BLACK, false);
        blit(fb, w, h, ox, oy, 256 * s, 256 * s, pic, 1024, 1024, gen);
        static const char *const legend[][2] = { { "T", "TOWN" }, { "C", "CASTLE" }, { "D", "DUNGEON" }, { "S", "SHRINE" } };
        for (int i = 0; i < 4 && ox - bx > 50; i++) {
            badge(fb, w, h, (int)bx + 5, (int)by + 8 + 14 * i, legend[i][0][0], 1);
            hud_text(fb, w, h, (int)bx + 13, (int)by + 4 + 14 * i, legend[i][1], GREY);
        }
        if (ox - bx > 50) {                           /* the check mark, and on the other side how many places have one */
            int lx = (int)bx + 13, rx = (int)(ox + 256 * s) + 6, cy = (int)by + 4;
            tick(fb, w, h, lx - 12, cy + 14 * 4, 1); hud_text(fb, w, h, lx, cy + 14 * 4, "DONE", GREY);
            hud_text(fb, w, h, rx, cy, "COMPLETE", CYAN);
            for (int i = 0; i < 3; i++) {
                int done, n = kind_count(legend[i][0][0], &done);
                snprintf(t, sizeof t, "%sS", legend[i][1]); hud_text(fb, w, h, rx, cy + 14 + 22 * i, t, GREY);
                snprintf(t, sizeof t, "%d OF %d", done, n); hud_text(fb, w, h, rx, cy + 24 + 22 * i, t, WHITE);
            }
        }
        if (s_at == V_WORLD && on && hud_hires()) hud_marker(HUD_SPACE_GAME, ox + (s_px + 0.5f) * s, oy + (s_py + 0.5f) * s, 2.f, 1.f, YEL, BLACK);
        box(ox + (s_cx + 0.5f) * s - 5, oy + (s_cy + 0.5f) * s - 5, 10, 10, 1.f, CYAN);
        return;
    }
    int m = side_of(v), rows = v == V_WORLD ? (s_zoom == 1 ? 64 : 22) : s_zoom ? 16 : m;
    float cs = bh / rows;                             /* one square on the canvas */
    int cols = (int)(bw / cs);
    if (v != V_WORLD && cols > m) cols = m;
    if (cols > MAXC) cols = MAXC;
    int sx = 0, sy = 0;
    if (v == V_WORLD) { sx = s_cx - cols / 2; sy = s_cy - rows / 2; }
    else {
        sx = s_cx - cols / 2; sy = s_cy - rows / 2;
        if (sx > m - cols) sx = m - cols; if (sx < 0) sx = 0;
        if (sy > m - rows) sy = m - rows; if (sy < 0) sy = 0;
    }
    uint32_t gen = part(&s_page, v, s_fl, sx, sy, cols, rows, v == s_at ? s_px : -1, v == s_at ? s_py : -1);
    float pw = cols * cs, ph = rows * cs, ox = bx + (bw - pw) / 2, oy = by + (bh - ph) / 2;
    hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + pw) + 1, (int)(oy + ph) + 1, BLACK, false);
    blit(fb, w, h, ox, oy, pw, ph, s_page.px, cols * SQ, rows * SQ, gen);
    #define AT(p, o) (v == V_WORLD ? (((p) - (o)) & 255) : (p) - (o))
    if (v < V_DUN) { int c = AT(s_cx, sx), r = AT(s_cy, sy); box(ox + c * cs - 1, oy + r * cs - 1, cs + 2, cs + 2, 1.f, CYAN); }
    if (v == s_at && s_fl == s_floor && on && hud_hires()) {
        int c = AT(s_px, sx), r = AT(s_py, sy);
        if (c >= 0 && r >= 0 && c < cols && r < rows)
            hud_marker(HUD_SPACE_GAME, ox + (c + 0.5f) * cs, oy + (r + 0.5f) * cs, cs * 0.3f < 1.5f ? 1.5f : cs * 0.3f, 1.f, YEL, BLACK);
    }
}

/* ---- side panel ---- */
#define PBG 0xFF0A1020u
/* title and explored % of a panel box; returns the y of its contents */
static int box_head(uint32_t *b, int w, int h, int y, int ph, const char *t, int percent)
{
    char p[8]; int k = (int)strlen(t) <= 16 ? 2 : 1;
    qol_box(b, w, h, 8, y, w - 8, y + 24 + ph + 8);
    hud_text_scaled(b, w, h, 16, y + (k == 2 ? 6 : 9), t, CYAN, k);
    snprintf(p, sizeof p, "%d%%", percent);
    hud_text(b, w, h, w - 16 - 6 * (int)strlen(p), y + 10, p, GREY);
    return y + 24;
}
static const uint8_t *s_blk;                         /* NULL = the game being played, else a save slot's bytes */
static unsigned g8(int a) { return !s_blk ? sms_read8((uint16_t)a) : a >= 0xC651 && a < 0xC651 + 876 ? s_blk[a - 0xC651 + 256] : 0; }
static unsigned g16(int a) { return g8(a) | g8(a + 1) << 8; }
/* the slot being chosen, 1-3, 0 = none */
static int slot_menu(void)
{
    unsigned at = sms_read16(0xC302), bank = sms_read8(0xC304), n = sms_read8(0xC31A);
    bool load = sms_read8(0xC600) == 0x85 && bank == 3 && at == 0x8CE3, save = bank == 2 && at == 0x93BA;
    return (load || save) && n < 3 ? (int)n + 1 : 0;
}
static int party_box(uint32_t *b, int w, int h, int y)
{
    int n = (int)g8(0xC957); if (n > 8) n = 8;
    qol_box(b, w, h, 8, y, w - 8, y + 11 * n + 24);
    for (int i = 0; i < n; i++) {
        int a = 0xC751 + 29 * i, ly = y + 7 + 11 * i; char t[32];
        unsigned hp = g16(a), top = g16(a + 2), xp = g16(a + 4), lv = g8(a + 10);
        t[0] = 0;
        for (int k = 0; k < 8; k++) { unsigned c = g8(a + 13 + k); t[k] = c >= 32 && c < 127 ? (char)c : 0; if (!t[k]) break; t[k + 1] = 0; }
        hud_text(b, w, h, 16, ly, t, WHITE);
        snprintf(t, sizeof t, "L%u", lv); hud_text(b, w, h, 68, ly, t, WHITE);
        bool low = hp * 4 < top;                      /* (with a sign, not only a color) */
        hud_text(b, w, h, 86, ly, "HP", GREY);
        snprintf(t, sizeof t, "%u/%u%s", hp, top, low ? "!" : ""); hud_text(b, w, h, 100, ly, t, low ? 0xFFFF8060u : WHITE);
        unsigned need = lv && lv < 8 ? 100u << (lv - 1) : 0;                         /* 8 = the highest */
        if (need && xp >= need) { hud_text(b, w, h, 164, ly, "LEVEL UP!", YEL); continue; }                /* Lord British does it */
        hud_text(b, w, h, 164, ly, "EXP", GREY);
        if (need) snprintf(t, sizeof t, "%u/%u", xp, need); else snprintf(t, sizeof t, "%u", xp);
        hud_text(b, w, h, 184, ly, t, WHITE);
    }
    static const char *const what[3] = { "TORCHES", "GEMS", "KEYS" };
    static const int at[3] = { 16, 102, 170 };
    for (int i = 0; i < 3; i++) {
        char t[8]; snprintf(t, sizeof t, "%u", g8(0xC913 + i));
        hud_text(b, w, h, at[i], y + 11 * n + 9, what[i], GREY);
        hud_text(b, w, h, at[i] + 6 * (int)strlen(what[i]) + 6, y + 11 * n + 9, t, WHITE);
    }
    return 11 * n + 24;
}
void u4_map_panel(uint32_t *b, int w, int h)
{
    static unsigned blink; blink++;
    for (int i = 0; i < w * h; i++) b[i] = PBG;
    unsigned st = sms_read8(0xC600) & 0x7F; size_t ram = 0;
    const uint8_t *sr = glue_sram_image(&ram);
    int slot = s_rom && sr && ram >= 0x2000 ? slot_menu() : 0;
    if (slot && !sr[0x40 * slot]) {
        char t[16]; snprintf(t, sizeof t, "SLOT %d", slot);
        qol_box(b, w, h, 8, 8, w - 8, h - 8);
        hud_text_scaled(b, w, h, (w - 6 * 12) / 2, h / 2 - 30, t, CYAN, 2); hud_text_scaled(b, w, h, (w - 5 * 12) / 2, h / 2 - 6, "EMPTY", GREY, 2);
        return;
    }
    if (!slot && (!s_rom || s_last < 0 || st < 0x10)) {          /* title screens, a new party */
        qol_box(b, w, h, 8, 8, w - 8, h - 8);
        if (hud_logo(NULL, NULL)) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 24.f, (float)(h / 2 - 70), (float)(w - 48), 120.f, true);
        else {
            hud_text_scaled(b, w, h, (w - 9 * 18) / 2, h / 2 - 34, "ULTIMA IV", CYAN, 3);
            hud_text(b, w, h, (w - 19 * 6) / 2, h / 2 + 2, "QUEST OF THE AVATAR", GREY);
        }
        return;
    }
    s_space = HUD_SPACE_PANEL;
    int v = s_last, fl = s_lfl, lx = s_lx, ly = s_ly;
    if (slot) {
        s_blk = sr + 0x1000 + 0x500 * (slot - 1); s_who = slot; s_show = &s_slot[slot - 1].seen;
        v = view_of((int)g8(0xC99F), (int)g8(0xC9A0)); lx = (int)g8(0xC953); ly = (int)g8(0xC954); fl = v >= V_DUN ? (int)g8(0xC970) & 7 : 0;
        if (v < 0) { v = V_WORLD; lx = (int)g8(0xC96D); ly = (int)g8(0xC96E); }
    }
    bool logo = !slot && hud_logo(NULL, NULL) != NULL; int y = 8, lh = logo ? 56 : slot ? 46 : 28;
    qol_box(b, w, h, 8, y, w - 8, y + lh);
    if (slot) {
        char t[64]; snprintf(t, sizeof t, "SLOT %d", slot); hud_text_scaled(b, w, h, 16, y + 7, t, CYAN, 2);
        snprintf(t, sizeof t, "GOLD %u  FOOD %u  MOVES %u", g16(0xC909), g16(0xC907), g16(0xC8FD) | g16(0xC8FF) << 16); hud_text(b, w, h, 16, y + 30, t, GREY);
    } else if (logo) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 16.f, (float)y + 5, (float)(w - 32), 46.f, true);
    else hud_text_scaled(b, w, h, (w - 9 * 12) / 2, y + 7, "ULTIMA IV", CYAN, 2);
    y += lh + 8;
    y += party_box(b, w, h, y) + 8;

    int m = side_of(v), cols = v >= V_DUN ? 16 : 20, rows = v >= V_DUN ? 16 : 14, x0 = lx - cols / 2, y0 = ly - rows / 2;
    if (v != V_WORLD) {
        x0 = x0 > m - cols ? m - cols : x0; x0 = x0 < 0 ? 0 : x0;
        y0 = y0 > m - rows ? m - rows : y0; y0 = y0 < 0 ? 0 : y0;
    }
    char t[48];
    if (v >= V_DUN) snprintf(t, sizeof t, "%s, FLOOR %d", k_place[v].name, fl + 1); else snprintf(t, sizeof t, "%s", k_place[v].name);
    int my = box_head(b, w, h, y, rows * SQ, t, pct(v, fl)), mx = (w - cols * SQ) / 2;
    uint32_t gen = part(&s_pan, v, fl, x0, y0, cols, rows, lx, ly);
    blit(b, w, h, (float)mx, (float)my, (float)(cols * SQ), (float)(rows * SQ), s_pan.px, cols * SQ, rows * SQ, gen);
    int px = v == V_WORLD ? (lx - x0) & 255 : lx - x0, py = v == V_WORLD ? (ly - y0) & 255 : ly - y0;
    bool on = (blink / 20) % 3 != 0;
    if (on && hud_hires()) hud_marker(HUD_SPACE_PANEL, mx + (px + 0.5f) * SQ, my + (py + 0.5f) * SQ, SQ * 0.3f, 1.f, YEL, BLACK);
    y = my + rows * SQ + 8 + 8;

    int size = h - 8 - y - 24 - 8; if (size > w - 24) size = w - 24;
    uint32_t og = 0, *ov = size > 40 ? overview(slot ? &s_saved : &s_live, &og) : NULL;
    if (ov) {
        int oy = box_head(b, w, h, y, size, "BRITANNIA", pct(V_WORLD, 0));
        float s = size / 256.f, ox = (w - size) / 2.f; int wx = lx, wy = ly;
        if (v != V_WORLD) { int p = v == 2 ? 1 : v; wx = k_place[p].x; wy = k_place[p].y; }
        blit(b, w, h, ox, (float)oy, (float)size, (float)size, ov, 1024, 1024, og);
        if (v == V_WORLD) box(ox + ((lx - cols / 2) & 255) * s, oy + ((ly - rows / 2) & 255) * s, cols * s, rows * s, 1.f, CYAN);
        if (on && hud_hires()) hud_marker(HUD_SPACE_PANEL, ox + (wx + 0.5f) * s, oy + (wy + 0.5f) * s, 2.f, 1.f, YEL, BLACK);
    }
    s_space = HUD_SPACE_GAME; s_blk = NULL; s_who = 0; s_show = &s_seen;
}

void u4_map_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    keep_load();
    hud_add_map_page("MAP", map_draw, map_key, map_back);
}
