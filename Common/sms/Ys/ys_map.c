/*
 * ys_map.c - Ys maps: the menu's MAP page and the side panel (found in the ROM 2026-12-26; details in Docs/notes/ys.md).
 *
 * A map = 64 blocks of 16 x 16 pixels a row, up to 64 rows. $2533 + 2 * map -> record: bank + address of the block table (packed with
 * $0C20, then $0BEF with 2 planes: 8 bytes a block = 4 words for the name table, left top, right top, left bottom, right bottom),
 * bank + address of the map ($0BEF, 1 plane; in RAM at $C600). Colors and tiles: $1E15 + 3 * map (12-20 and the wall: $1E39, 21: $1E3C) ->
 * bank + address of 16 colors, then the tiles ($0695, 4 planes) from tile 0. The second 16 colors: bank 7 $B9C3.
 * Maps 22-40 are the tower's outer wall: one record, 128 blocks round (the second 64 at $CE00), built by the game ($2497).
 * The game changes single blocks (open doors, chests), so the page remembers each block as the hero saw it last.
 * Doors: a block that does something ("a place") -> $4B63 looks it up in the map's list ($4ABF + 4 * map -> the places, their routines); a
 * routine that moves him gives the new position to $2654. Doors he used carry a number, the same one at both ends (k_end).
 * What the hero sees: 248 x 160 pixels from the scroll $C182 / $C184; in the dark mine ($C198) only the light around him. He is at
 * scroll + ($C211 - 8, $C210). States $C01F: 6 play, $11 a fight.
 * Kept per save slot in "<save>.ysmap": [insn_hooks] $0EDE a new game starts empty, $422F the game is saved, $418F a save is loaded
 * (slot 1-5 = $C180). $4BB2 he is on a place, $2654 he is moved.
 * Side panel (F2 / pad R1): the values, what is worn, the map around the hero, the whole map. While a slot is chosen (LOAD DATA, SAVE DATA,
 * Game Over: the list of places of the cursor is $42CB, the row $C530 = the slot) it shows that slot from the cartridge RAM: $0C00 +
 * $400 * (slot - 1) = $C180-$C57F as they were, first byte 0 = empty.
 * Test env: YS_MAP_LOG=1, YS_MAP_KEYS (keys for the page), YS_MAP_DUMP=<file> (the page's picture as raw ARGB).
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

#define SQ    16                                    /* pixels of a block */
#define WHITE 0xFFFFFFFFu
#define GREY  0xFF8C96AAu
#define CYAN  0xFF60D0FFu
#define YEL   0xFFFFE040u
#define BLACK 0xFF000000u
#define FOG   0xFF161A24u
#define NVIEW 23                                    /* the maps 0-21, 22 = the outer wall */
#define WALL  22
#define NSET  14                                    /* tile sets: maps 0-11 their own, 12 = tower and wall, 13 = its top */
#define NSLOT 5

int ys_map_reveal;                                  /* option MAP REVEAL: 0 what was seen, 1 the whole map */

/* the names of the game's own list of saves ($42ED) */
static const char *const k_name[NVIEW] = {
    "MINEA", "THE FIELDS", "ZEPIK", "THE HILLS", "THE PALACE, PART 1", "THE PALACE, PART 2", "THE PALACE, PART 3", "THE PALACE, PART 4", "THE PALACE, PART 5",
    "THE MINE, PART 1", "THE MINE, PART 2", "THE MINE, PART 3", "THE TOWER, PART 1", "THE TOWER, PART 2", "THE TOWER, PART 3", "THE TOWER, PART 4",
    "THE TOWER, PART 5", "THE TOWER, PART 6", "THE TOWER, PART 7", "THE TOWER, PART 8", "THE TOWER, PART 9", "TOP OF THE TOWER", "OUTER WALL OF THE TOWER" };
/* houses and ways out (row * 64 + column of the door), shown once their block was seen */
static const struct { uint8_t map; uint16_t at; const char *name; } k_spot[] = {
    { 0, 0x05F, "TO THE FIELDS" }, { 0, 0x7C7, "SEER'S HOUSE" }, { 0, 0x34A, "MARKET" }, { 0, 0x3F3, "HOSPITAL" }, { 0, 0x7F8, "ARMOR SHOP" },
    { 0, 0x7F1, "WEAPON SHOP" }, { 0, 0x466, "BAR" },
    { 1, 0xEC9, "MINEA" }, { 1, 0x43F, "TO ZEPIK" }, { 1, 0x0F7, "MINE" },
    { 2, 0xE40, "TO THE FIELDS" }, { 2, 0x07D, "TO THE HILLS" }, { 2, 0xC8F, "HOME OF THE MAYOR" }, { 2, 0xEF2, "JEBA'S HOUSE" }, { 2, 0x19B, "PALACE" },
    { 3, 0x583, "TO ZEPIK" }, { 3, 0x37B, "THIEVES' DEN" }, { 4, 0x244, "TO ZEPIK" }, { 9, 0xEBB, "TO THE FIELDS" } };
#define NSPOT ((int)(sizeof k_spot / sizeof k_spot[0]))
/* the doors of palace, mine and tower, one entry an end; from the ROM: python -I Tools/sms/ys_test.py "<ROM>". at = its place (row * 64 + column);
   x, y = its sign (middle, top) in 8 pixels, above the door. kind 0: a door, one number for both ends. 22-40: a door to the outer wall (that map,
   its west door first): the two doors inside share the number. 1: one way (a mirror), "7>"; 2: where that ends, ">7", on the floor */
static const struct { uint8_t no, map; uint16_t at; uint8_t x, y, kind; } k_end[] = {
    { 1, 4, 0x15C, 57, 0, 0 }, { 1, 4, 0x41C, 57, 22, 0 }, { 2, 4, 0x0F8, 114, 1, 0 }, { 2, 5, 0xBB7, 112, 92, 0 }, { 3, 5, 0x0FE, 124, 3, 0 },
    { 3, 6, 0xB7D, 124, 90, 0 }, { 4, 6, 0x082, 4, 1, 0 }, { 4, 7, 0xB81, 4, 92, 0 }, { 5, 7, 0x14B, 23, 0, 0 }, { 5, 7, 0xB29, 83, 78, 0 },
    { 6, 7, 0x153, 39, 0, 0 }, { 6, 7, 0x7FC, 121, 52, 0 }, { 7, 7, 0x0E8, 80, 3, 0 }, { 7, 8, 0xDA7, 80, 108, 0 }, { 8, 7, 0x3FD, 123, 20, 0 },
    { 8, 8, 0xA4C, 25, 72, 0 }, { 9, 8, 0xA02, 5, 70, 0 }, { 9, 8, 0xA7E, 125, 72, 0 }, { 10, 8, 0x6B1, 99, 42, 0 }, { 10, 8, 0x3B7, 111, 18, 0 },
    { 11, 9, 0x179, 115, 5, 0 }, { 11, 10, 0x13A, 117, 3, 0 }, { 12, 9, 0x0E7, 79, 1, 1 }, { 12, 12, 0x000, 23, 45, 2 }, { 13, 10, 0x15F, 63, 5, 0 },
    { 13, 11, 0xB73, 103, 85, 0 }, { 14, 11, 0xB47, 15, 85, 0 }, { 14, 18, 0xD6D, 92, 101, 0 }, { 15, 12, 0x781, 4, 57, 0 }, { 15, 12, 0xA81, 4, 81, 0 },
    { 16, 12, 0x0B6, 110, 1, 23 }, { 16, 12, 0x094, 42, 1, 23 }, { 17, 12, 0x4A5, 76, 33, 22 }, { 17, 13, 0x605, 12, 45, 22 }, { 18, 12, 0x0A9, 82, 1, 0 },
    { 18, 13, 0xC12, 36, 93, 0 }, { 19, 12, 0xC34, 106, 93, 0 }, { 19, 20, 0x0CA, 22, 3, 0 }, { 20, 13, 0x622, 68, 45, 24 }, { 20, 13, 0x7BD, 124, 57, 24 },
    { 21, 13, 0x7A7, 80, 57, 25 }, { 21, 13, 0x13D, 124, 5, 25 }, { 22, 13, 0x1AF, 96, 9, 26 }, { 22, 13, 0x0A1, 68, 1, 26 }, { 23, 13, 0x0A7, 80, 1, 0 },
    { 23, 14, 0x086, 15, 1, 0 }, { 24, 13, 0xD84, 9, 105, 0 }, { 24, 15, 0xBA2, 68, 89, 0 }, { 25, 13, 0xDBB, 119, 105, 0 }, { 25, 18, 0x8AA, 84, 65, 0 },
    { 26, 13, 0xDCF, 32, 107, 0 }, { 26, 15, 0x5BE, 124, 41, 0 }, { 27, 14, 0x09C, 58, 1, 27 }, { 27, 14, 0x0B1, 100, 1, 27 }, { 28, 14, 0x0BD, 124, 1, 28 },
    { 28, 15, 0x0E3, 72, 3, 28 }, { 29, 14, 0xD19, 52, 101, 0 }, { 29, 15, 0x2B1, 98, 17, 0 }, { 30, 15, 0x09C, 58, 1, 29 }, { 30, 14, 0x683, 8, 49, 29 },
    { 31, 14, 0x722, 68, 53, 32 }, { 31, 15, 0xC35, 106, 93, 32 }, { 32, 15, 0x806, 14, 61, 31 }, { 32, 14, 0x73C, 122, 53, 31 }, { 33, 14, 0x485, 10, 33, 0 },
    { 33, 17, 0x0B8, 112, 1, 0 }, { 34, 15, 0x087, 16, 1, 0 }, { 34, 20, 0x348, 16, 23, 0 }, { 35, 15, 0x0BE, 124, 1, 30 }, { 35, 15, 0x89A, 54, 65, 30 },
    { 36, 19, 0x0D7, 46, 3, 35 }, { 36, 16, 0x0BA, 116, 1, 35 }, { 37, 16, 0x3D7, 46, 27, 0 }, { 37, 16, 0x6FD, 123, 51, 0 }, { 38, 16, 0x082, 4, 1, 36 },
    { 38, 17, 0x818, 48, 61, 36 }, { 39, 16, 0xBC0, 2, 91, 0 }, { 39, 17, 0x09D, 58, 1, 0 }, { 40, 19, 0x0D3, 40, 3, 34 }, { 40, 17, 0x0A3, 70, 1, 34 },
    { 41, 17, 0x801, 4, 61, 37 }, { 41, 18, 0x5CF, 32, 43, 37 }, { 42, 18, 0x59D, 60, 41, 38 }, { 42, 17, 0x6E2, 70, 51, 38 }, { 43, 18, 0xB36, 112, 88, 0 },
    { 43, 20, 0x805, 10, 61, 0 }, { 44, 18, 0x5E6, 76, 43, 33 }, { 44, 19, 0x0CA, 22, 3, 33 }, { 45, 18, 0x582, 4, 41, 39 }, { 45, 18, 0x0AD, 92, 1, 39 },
    { 46, 18, 0x082, 4, 1, 40 }, { 46, 20, 0x0BD, 124, 1, 40 }, { 47, 18, 0x0B8, 112, 1, 0 }, { 47, 21, 0x11F, 64, 3, 0 }, { 48, 18, 0x2DB, 56, 19, 0 },
    { 48, 18, 0xD99, 52, 105, 0 }, { 49, 19, 0x5CE, 30, 39, 0 }, { 49, 19, 0x742, 6, 51, 0 }, { 50, 19, 0xA41, 4, 75, 1 }, { 50, 19, 0x000, 54, 11, 2 },
    { 51, 19, 0x8CC, 24, 63, 1 }, { 51, 19, 0x8F5, 106, 63, 1 }, { 51, 19, 0x000, 106, 71, 2 }, { 52, 19, 0x15A, 52, 3, 1 }, { 52, 19, 0x000, 122, 11, 2 },
    { 53, 19, 0x15D, 58, 3, 1 }, { 53, 19, 0x000, 100, 27, 2 }, { 54, 19, 0x372, 100, 19, 0 }, { 54, 19, 0xB53, 38, 83, 0 }, { 55, 19, 0x739, 114, 49, 1 },
    { 55, 19, 0x6E3, 70, 47, 1 }, { 55, 19, 0x8D1, 34, 63, 1 }, { 55, 19, 0x000, 22, 35, 2 }, { 56, 19, 0x9AA, 86, 69, 1 }, { 56, 19, 0x000, 70, 55, 2 },
    { 57, 19, 0x8A1, 68, 61, 1 }, { 57, 19, 0x000, 49, 46, 2 }, { 58, 19, 0x5D3, 38, 39, 1 }, { 58, 19, 0x000, 34, 71, 2 }, { 59, 20, 0x37B, 118, 19, 1 },
    { 59, 20, 0x645, 12, 43, 1 }, { 59, 20, 0x115, 44, 1, 1 }, { 59, 20, 0x000, 62, 9, 2 }, { 60, 20, 0x468, 81, 27, 1 }, { 60, 20, 0x000, 87, 68, 2 },
    { 61, 20, 0x130, 98, 1, 1 }, { 61, 20, 0x000, 104, 67, 2 }, { 62, 20, 0x83B, 118, 57, 1 }, { 62, 20, 0x000, 16, 69, 2 }, { 63, 20, 0x88A, 22, 61, 1 },
    { 63, 20, 0x4D8, 48, 31, 1 }, { 63, 20, 0x000, 48, 39, 2 }, { 64, 20, 0x465, 75, 27, 1 }, { 64, 20, 0x000, 15, 51, 2 }, { 65, 20, 0x2A6, 76, 13, 1 },
    { 65, 20, 0x000, 44, 8, 2 }, { 66, 20, 0x956, 44, 67, 1 }, { 66, 20, 0x000, 114, 36, 2 } };
#define NEND  ((int)(sizeof k_end / sizeof k_end[0]))
#define DOORB 24                                    /* bytes for a bit an end */
_Static_assert(sizeof k_end / sizeof k_end[0] <= 8 * DOORB, "DOORB is too small");

/* ---- the ROM's maps and pictures ---- */
static const uint8_t *s_rom; static size_t s_rom_n;
static uint32_t s_pal[NSET][32];
static uint8_t  s_tile[NSET][512][64];              /* color numbers */
static uint16_t s_def[NVIEW][256][4];               /* the four tiles of a block */
static uint8_t  s_map[NVIEW][4096];                  /* as in the ROM */
static uint8_t  s_walk[NVIEW][512];                 /* the blocks he can walk on, one bit each */
static int      s_rows[NVIEW];

typedef struct { uint8_t seen[NVIEW][512], blk[NVIEW][4096], door[DOORB]; } Seen;   /* seen: one bit a block; blk: the block as last seen; door: the ends used */
static Seen s_seen;
static const Seen *s_show = &s_seen; static int s_who;                               /* what is drawn: the game being played, or save slot 1-5 */
static uint32_t s_ver = 1;                          /* changes with every newly seen block */

static uint8_t rb(int bank, int a) { size_t o = a < 0x8000 ? (size_t)a : (size_t)bank * 0x4000 + (a & 0x3FFF); return o < s_rom_n ? s_rom[o] : 0; }
static int rw(int bank, int a) { return rb(bank, a) | rb(bank, a + 1) << 8; }
static bool bit(const uint8_t *m, unsigned i) { return m[i >> 3] >> (i & 7) & 1; }
static bool mlog(void) { static int on = -1; if (on < 0) on = getenv("YS_MAP_LOG") != NULL; return on; }
static int set_of(int v) { return v < 12 ? v : v == 21 ? 13 : 12; }
static int cols_of(int v) { return v == WALL ? 128 : 64; }
/* a block's place in RAM and in our tables (the wall's second half stands 32 rows lower) */
static unsigned cell(int x, int y) { return (unsigned)(y * 64 + (x & 63) + (x & 64 ? 0x800 : 0)); }

/* $0BEF: `planes` runs, each every planes-th byte: n = the next byte n times, $80 + n = n bytes as they are, 0 = end; returns the length */
static int unpack(const uint8_t *src, int bank, int p, int planes, uint8_t *out, int n)
{
    int top = 0;
    for (int k = 0; k < planes; k++)
        for (int o = k;;) {
            int c = src ? src[p++] : rb(bank, p++);
            if (!c) break;
            uint8_t v = 0; int cnt = c & 0x7F;
            if (!(c & 0x80)) v = src ? src[p++] : rb(bank, p++);
            for (int i = 0; i < cnt; i++, o += planes) {
                if (c & 0x80) v = src ? src[p++] : rb(bank, p++);
                if (o < n) { out[o] = v; if (o >= top) top = o + 1; }
            }
        }
    return top;
}
static uint32_t rgb(uint8_t v) { return BLACK | (uint32_t)((v & 3) * 85) << 16 | (uint32_t)((v >> 2 & 3) * 85) << 8 | (uint32_t)((v >> 4 & 3) * 85); }
/* he can be at tile x, y: he is two tiles wide; bit 15 of a tile's word = solid */
static bool is_free(int v, int x, int y)
{
    if (x < 0 || y < 0 || x > 126 || y >= 2 * s_rows[v]) return false;
    for (int i = x; i <= x + 1; i++) if (s_def[v][s_map[v][(y >> 1) * 64 + (i >> 1)]][(y & 1) * 2 + (i & 1)] & 0x8000) return false;
    return true;
}
/* all he can walk to: from every place of the map (3 blocks up and 3 down: what is behind and in front of a door that opens later) and from where
   one way ends. There are rooms and cliffs nobody can get to */
static void find_walk(int v)
{
    static uint8_t been[128][128]; static uint16_t todo[128 * 128]; int n = 0;
    memset(been, 0, sizeof been);
    #define TRY(a, b) do { int X = (a), Y = (b); if (is_free(v, X, Y) && !been[Y][X]) { been[Y][X] = 1; todo[n++] = (uint16_t)(Y << 7 | X); } } while (0)
    for (int a = rw(0, 0x4ABF + 4 * v); a < rw(0, 0x4AC1 + 4 * v); a += 2)              /* (the list, right behind it the routines) */
        for (int i = 0; i < 48; i++) TRY((rw(0, a) & 63) * 2 - 1 + i % 4, (rw(0, a) >> 6) * 2 - 6 + i / 4);
    for (int i = 0; i < NEND; i++) if (k_end[i].kind == 2 && k_end[i].map == v) { TRY(k_end[i].x - 1, k_end[i].y); TRY(k_end[i].x - 1, k_end[i].y + 1); }
    while (n) {
        int y = todo[--n] >> 7, x = todo[n] & 127;
        for (int i = 0; i < 2; i++) { unsigned at = (unsigned)((y >> 1) * 64 + ((x + i) >> 1)); s_walk[v][at >> 3] |= (uint8_t)(1u << (at & 7)); }
        TRY(x + 1, y); TRY(x - 1, y); TRY(x, y + 1); TRY(x, y - 1);
    }
    #undef TRY
}
static uint32_t pixel(int v, int b, int x, int y)
{
    int w = s_def[v][b][(y >> 3) * 2 + (x >> 3)], X = x & 7, Y = y & 7, st = set_of(v);
    if (w & 0x200) X = 7 - X;
    if (w & 0x400) Y = 7 - Y;
    return s_pal[st][s_tile[st][w & 0x1FF][Y * 8 + X] + (w & 0x800 ? 16 : 0)];
}
static void decode_rom(void)
{
    static uint8_t a[4096], b[16384 + 64];
    for (int t = 0; t < NSET; t++) {
        int e = t < 12 ? 0x1E15 + 3 * t : t == 13 ? 0x1E3C : 0x1E39, bank = rb(0, e), p = rw(0, e + 1);
        for (int i = 0; i < 16; i++) { s_pal[t][i] = rgb(rb(bank, p + i)); s_pal[t][16 + i] = rgb(rb(7, 0xB9C3 + i)); }
        memset(b, 0, sizeof b);
        unpack(NULL, bank, p + 16, 4, b, 512 * 32);
        for (int n = 0; n < 512 * 64; n++) {
            const uint8_t *g = b + (n >> 6) * 32 + (n >> 3 & 7) * 4; int c = 0;
            for (int k = 0; k < 4; k++) c |= (g[k] >> (7 - (n & 7)) & 1) << k;
            s_tile[t][n >> 6][n & 63] = (uint8_t)c;
        }
    }
    for (int v = 0; v < NVIEW; v++) {
        int r = rw(0, 0x2533 + 2 * v), bank = rb(0, r), p = rw(0, r + 1), n = 0;
        memset(a, 0, sizeof a); memset(b, 0, 2048);
        for (;;) {                                    /* $0C20: n = the next byte and its n - 1 followers, $80 + n = n bytes as they are */
            int c = rb(bank, p++);
            if (!c) break;
            int cnt = c & 0x7F; uint8_t w = 0;
            if (!(c & 0x80)) w = rb(bank, p++);
            for (int i = 0; i < cnt; i++) { uint8_t q = c & 0x80 ? rb(bank, p++) : (uint8_t)(w + i); if (n < (int)sizeof a) a[n++] = q; }
        }
        unpack(a, 0, 0, 2, b, 2048);
        for (int i = 0; i < 1024; i++) s_def[v][i >> 2][i & 3] = (uint16_t)(b[2 * i] | b[2 * i + 1] << 8);
        s_rows[v] = unpack(NULL, rb(0, r + 3), rw(0, r + 4), 1, s_map[v], 4096) / 64;
        if (s_rows[v] > 64) s_rows[v] = 64;
        for (int y = 0; v == WALL && y < s_rows[v]; y++) {                             /* $2497: 16 parts of 8 blocks, two of them with a door */
            uint8_t part[16]; memcpy(part, s_map[v] + y * 64, 16);
            for (int i = 0; i < 16; i++) memcpy(s_map[v] + y * 64 + (i & 7) * 8 + (i & 8 ? 0x800 : 0), part + ((i & 7) == 3 ? 8 : 0), 8);
        }
        if (v != WALL) find_walk(v);
        else for (int i = 0; i < s_rows[v] * 8; i++) s_walk[v][i] = s_walk[v][0x100 + i] = 0xFF;         /* (seen from top to bottom) */
        if (mlog()) { int n = 0; for (unsigned i = 0; i < 4096; i++) n += bit(s_walk[v], i); fprintf(stderr, "[ys_map] map %d: he can walk on %d blocks\n", v, n); }
    }
}

/* what he can walk on and has not seen yet, and how much there is */
static int left_in(int v, int *all)
{
    int left = 0; *all = 0;
    for (unsigned i = 0; i < 4096; i++) if (bit(s_walk[v], i)) { ++*all; left += !bit(s_show->seen[v], i); }
    return left;
}
static int pct(int v) { int all, left = left_in(v, &all); return qol_percent(left, all); }
/* nothing is missing: the whole map opens, also the rock and the rooms nobody can get to */
static bool opened(int v)
{
    static struct { uint32_t ver; const Seen *who; bool on; } o[NVIEW]; int all;
    if (o[v].ver != s_ver || o[v].who != s_show) { o[v].ver = s_ver; o[v].who = s_show; o[v].on = !left_in(v, &all) && all; }
    return o[v].on;
}

/* ---- every frame: what the hero sees ---- */
static int s_at = -1, s_px, s_py;                   /* the view he is on, his block; -1 = not playing */
static int s_last = -1, s_lx, s_ly;                 /* the last such view (the panel keeps showing it) */
static int view_of(int m) { return m < WALL ? m : m <= 40 ? WALL : -1; }
void ys_map_frame(uint64_t frame)
{
    if (!s_rom) {
        s_rom = glue_rom_image(&s_rom_n);
        if (!s_rom || s_rom_n < 0x40000) { s_rom = NULL; return; }
        decode_rom();
    }
    s_at = -1;
    int st = sms_read8(0xC01F), v = view_of(sms_read8(0xC181) & 0x7F);
    if ((st != 6 && st != 0x11) || v < 0) return;
    int sx = sms_read16(0xC182), sy = sms_read16(0xC184), wx = sx + sms_read8(0xC211) - 8, wy = sy + sms_read8(0xC210), cols = cols_of(v);
    s_at = s_last = v; s_px = s_lx = (wx / SQ) & (cols - 1); s_py = s_ly = wy / SQ;
    if (st != 6 || !qol_screen_on()) return;          /* (in a fight $C600 holds something else) */
    bool dark = sms_read8(0xC198) != 0; unsigned n = 0;
    for (int y = sy / SQ; y <= (sy + 159) / SQ; y++)
        for (int x = sx / SQ; x <= (sx + 247) / SQ; x++) {
            int cx = x * SQ + 8, cy = y * SQ + 8;     /* half of the block must be in the picture */
            if (cx < sx || cy < sy || cx > sx + 247 || cy > sy + 159 || y >= s_rows[v] || (cols == 64 && x > 63)) continue;
            if (dark && (cx - wx) * (cx - wx) + (cy - wy + 8) * (cy - wy + 8) > 40 * 40) continue;
            unsigned i = cell(x & (cols - 1), y); uint8_t b = sms_read8((uint16_t)(0xC600 + i));
            if (bit(s_seen.seen[v], i) && s_seen.blk[v][i] == b) continue;
            s_seen.seen[v][i >> 3] |= (uint8_t)(1u << (i & 7)); s_seen.blk[v][i] = b; n++;
        }
    if (n) { s_ver++; if (mlog()) fprintf(stderr, "[ys_map] %llu %s at %d,%d: %u new blocks, %d%%\n", (unsigned long long)frame, k_name[v], s_px, s_py, n, pct(v)); }
}

/* ---- the doors he uses ---- */
static int s_from = -1;                             /* the place he stepped on: map << 12 | row * 64 + column */
/* [insn_hooks] $4BB2: he stepped on a place (state $0E), A = which one of the map's list */
int ys_place(void)
{
    int m = sms_read8(0xC181) & 0x7F;
    if (s_rom && m <= 40) s_from = m << 12 | (rw(0, rw(0, 0x4ABF + 4 * m) + 2 * g_z80.a) & 0xFFF);
    return 0;
}
/* p is the place of end i: the block itself or its second one, to the right (or below, where the map ends at the left) */
static bool is_place(int i, int p) { int at = k_end[i].at, d = p - at; return at && (!d || d == (at & 63 ? 1 : 64)); }
static bool second(int i) { return i && k_end[i - 1].no == k_end[i].no; }
/* the other end of a door; of one way: where it ends */
static int other(int i)
{
    if (k_end[i].kind != 1) return second(i) ? i - 1 : i + 1;
    while (k_end[i].kind != 2) i++;
    return i;
}
static void mark_door(int i)
{
    if (mlog()) fprintf(stderr, " %d", i);
    if (!bit(s_seen.door, (unsigned)i)) { s_seen.door[i >> 3] |= (uint8_t)(1u << (i & 7)); s_ver++; }
}
/* [insn_hooks] $2654: he is moved: HL / DE = scroll x / y, B / C = his x / y on the screen; the map is $C181 already */
int ys_moved(void)
{
    int m = s_from >> 12, p = s_from & 0xFFF, i = 0;
    if (s_from < 0 || sms_read8(0xC01F) != 0x0E) return 0;                             /* (a new game, the wing, sent away in a house) */
    s_from = -1;
    while (i < NEND && !(m < WALL ? k_end[i].map == m && is_place(i, p) : k_end[i].kind == m && second(i) == (p != 0x5B))) i++;      /* (on the wall $5B = west, $1B = east) */
    if (mlog()) fprintf(stderr, "[ys_map] place %d %03X -> %d at %d,%d: signs", m, (unsigned)p, sms_read8(0xC181) & 0x7F,
                        (g_z80.h << 8 | g_z80.l) + g_z80.b - 8, (g_z80.d << 8 | g_z80.e) + g_z80.c);
    if (i < NEND) {
        mark_door(i);
        if (k_end[i].kind < 2) mark_door(other(i));   /* (out on the wall he does not know yet where the other door leads) */
    }
    if (mlog()) fprintf(stderr, "\n");
    return 0;
}

/* ---- kept per save slot: "YSM2", then per slot a byte (1 = used), for each map the seen bits and the blocks seen; the doors ---- */
static struct { bool used; Seen seen; } s_slot[NSLOT];
static void keep_save(void)
{
    char p[1100]; qol_save_file(p, sizeof p, ".ysmap");
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "wb"); if (!f) return;
    fwrite("YSM2", 1, 4, f);
    for (int n = 0; n < NSLOT; n++) {
        fputc(s_slot[n].used, f);
        for (int v = 0; s_slot[n].used && v < NVIEW; v++) {
            const Seen *s = &s_slot[n].seen;
            fwrite(s->seen[v], 1, 512, f);
            for (unsigned i = 0; i < 4096; i++) if (bit(s->seen[v], i)) fputc(s->blk[v][i], f);
        }
        if (s_slot[n].used) fwrite(s_slot[n].seen.door, 1, DOORB, f);
    }
    safe_fclose(f, p);
}
static void keep_load(void)
{
    char p[1100], m[4]; qol_save_file(p, sizeof p, ".ysmap");
    FILE *f = p[0] ? fopen(p, "rb") : NULL; if (!f) return;
    bool ok = fread(m, 1, 4, f) == 4 && !memcmp(m, "YSM2", 4);
    for (int n = 0; n < NSLOT && ok; n++) {
        int u = fgetc(f); Seen *s = &s_slot[n].seen;
        if (u == EOF) break;
        for (int v = 0; u && v < NVIEW && ok; v++) {
            ok = fread(s->seen[v], 1, 512, f) == 512;
            for (unsigned i = 0; ok && i < 4096; i++) if (bit(s->seen[v], i)) { int c = fgetc(f); ok = c != EOF; s->blk[v][i] = (uint8_t)c; }
        }
        if (u && ok) ok = fread(s->door, 1, DOORB, f) == DOORB;
        s_slot[n].used = u && ok;
    }
    fclose(f);
}
/* [insn_hooks] $422F: the game is saved, $418F: a save is loaded (its slot = $C180) */
int ys_saved(void)
{
    int n = sms_read8(0xC180) - 1; if (n < 0 || n >= NSLOT) return 0;
    s_slot[n].used = true; s_slot[n].seen = s_seen; s_ver++;
    if (mlog()) fprintf(stderr, "[ys_map] saved with slot %d\n", n + 1);
    keep_save();
    return 0;
}
int ys_loaded(void)
{
    int n = sms_read8(0xC180) - 1; if (n < 0 || n >= NSLOT) return 0;
    if (s_slot[n].used) s_seen = s_slot[n].seen; else memset(&s_seen, 0, sizeof s_seen);          /* (a save from elsewhere) */
    s_ver++;
    if (mlog()) fprintf(stderr, "[ys_map] loaded slot %d%s\n", n + 1, s_slot[n].used ? "" : " (no map yet)");
    return 0;
}
/* [insn_hooks] $0EDE: a new game */
int ys_new_game(void)
{
    memset(&s_seen, 0, sizeof s_seen); s_ver++;
    if (mlog()) fprintf(stderr, "[ys_map] new game\n");
    return 0;
}

static const uint8_t *s_blk;                         /* what is drawn: NULL = the game being played, else a save slot's bytes */
static unsigned g8(int a) { return !s_blk ? sms_read8((uint16_t)a) : s_blk[a - 0xC180]; }
static unsigned g16(int a) { return g8(a) | g8(a + 1) << 8; }

/* ---- the picture of a map: 16 x 16 pixels a block, names at the known places, numbers at the doors he used ---- */
static bool seen_sq(int v, int x, int y) { return ys_map_reveal || bit(s_show->seen[v], cell(x, y)) || opened(v); }
static uint8_t block(int v, int x, int y) { unsigned i = cell(x, y); return bit(s_show->seen[v], i) ? s_show->blk[v][i] : s_map[v][i]; }
static bool went(int i) { return ys_map_reveal || bit(s_show->door, (unsigned)i); }          /* he went through this end of a door */
static int wall(void) { int m = (int)g8(0xC181) & 0x7F; return m >= WALL && m <= 40 ? m : -1; }        /* the floor of the outer wall he is on */
/* is there a sign for end i on view v, and where (8 pixels)? The wall is one picture for all floors: the two doors of the one he is on, once seen */
static bool sign(int v, int i, int *x, int *y)
{
    *x = k_end[i].x; *y = k_end[i].y;
    if (v != WALL) return k_end[i].map == v && went(i);
    *x = second(i) ? 185 : 57; *y = 3;
    return k_end[i].kind == wall() && seen_sq(v, *x / 2, 4);
}
/* where the door leads whose sign is at the cursor (in blocks), in words; NULL = no door there */
static const char *door_text(int v, int cx, int cy)
{
    static char t[64]; int i = -1, near = 33, x, y, X = cx * SQ + SQ / 2, Y = cy * SQ + SQ / 2;
    for (int k = 0; k < NEND; k++) if (sign(v, k, &x, &y)) {                           /* anywhere from the sign down to the door's place */
        int y0 = y * 8, y1 = v == WALL ? 96 : k_end[k].at ? (k_end[k].at >> 6) * SQ + SQ : y0 + 20, d = abs(x * 8 - X) + (Y < y0 ? y0 - Y : Y > y1 ? Y - y1 : 0);
        if (d < near) { near = d; i = k; }
    }
    if (i < 0) return NULL;
    int no = k_end[i].no, kind = k_end[i].kind, j = kind == 2 ? i : other(i);
    const char *to = k_name[k_end[j].map]; bool here = k_end[j].map == k_end[i].map;
    if (v == WALL) snprintf(t, sizeof t, went(i) ? "DOOR %d: TO %s" : "DOOR %d", no, k_name[k_end[i].map]);
    else if (kind == 2) snprintf(t, sizeof t, "DOOR %d ENDS HERE, NO WAY BACK", no);
    else if (kind == 1) { if (here) snprintf(t, sizeof t, "DOOR %d, ONE WAY: TO >%d ON THIS MAP", no, no); else snprintf(t, sizeof t, "DOOR %d, ONE WAY: TO %s", no, to); }
    else if (kind && !went(j)) snprintf(t, sizeof t, "DOOR %d: TO THE OUTER WALL", no);
    else if (here) snprintf(t, sizeof t, "DOOR %d: %sTO THE OTHER %d ON THIS MAP", no, kind ? "ALONG THE OUTER WALL " : "", no);
    else snprintf(t, sizeof t, "DOOR %d: %sTO %s", no, kind ? "ALONG THE OUTER WALL " : "", to);
    return t;
}
typedef struct { uint32_t *px, *blk, ver, gen; int v, w, h, rev, who, wall; } Pic;    /* blk: the map's 256 blocks, 16 x 16 pixels each */
static Pic s_pic[2];                                /* one for the page, one for the panel */
typedef struct { int x, y, x1, y1; } Rect;
static void name_tag(uint32_t *pic, int w, int h, int cx, int y, const char *t, uint32_t ink, uint32_t paper, Rect *used, int *n)
{
    enum { K = 2 };                                   /* font scale: the picture is shown at about its own size */
    int tw = 6 * K * (int)strlen(t), x = cx - tw / 2;
    if (x < 2 * K) x = 2 * K;
    if (x + tw > w - 2 * K) x = w - 2 * K - tw;
    if (y > h - 10 * K) y = h - 10 * K;
    for (int i = 0; i < *n; i++)                      /* below another name, not over it */
        if (x - 2 * K < used[i].x1 && x + tw + K > used[i].x && y - K < used[i].y1 && y + 9 * K > used[i].y) { y = used[i].y1 + K; i = -1; }
    used[*n] = (Rect){ x - 2 * K, y - K, x + tw + K, y + 9 * K }; ++*n;
    hud_fill(pic, w, h, x - 2 * K, y - K, x + tw + K, y + 9 * K, paper, false);
    hud_text_scaled(pic, w, h, x, y, t, ink, K);
}
static const Pic *picture(int which, int v)
{
    Pic *p = &s_pic[which];
    if (!p->px) { p->px = malloc(1024 * 1024 * 4 + 256 * SQ * SQ * 4); p->blk = p->px ? p->px + 1024 * 1024 : NULL; p->v = -1; }
    if (!p->px) return NULL;
    if (p->v == v && p->ver == s_ver && p->rev == ys_map_reveal && p->who == s_who && p->wall == wall()) return p;
    if (p->v != v) for (int i = 0; i < 256 * SQ * SQ; i++) p->blk[i] = pixel(v, i / (SQ * SQ), i % SQ, i / SQ % SQ);
    p->v = v; p->ver = s_ver; p->rev = ys_map_reveal; p->who = s_who; p->wall = wall(); p->gen++;
    int cols = cols_of(v), rows = s_rows[v];
    p->w = cols * SQ; p->h = rows * SQ;
    for (int y = 0; y < rows; y++)
        for (int x = 0; x < cols; x++) {
            bool on = seen_sq(v, x, y); int b = on ? block(v, x, y) : 0;
            for (int j = 0; j < SQ; j++) {
                uint32_t *d = p->px + (size_t)(y * SQ + j) * p->w + x * SQ;
                if (on) memcpy(d, p->blk + (b * SQ + j) * SQ, SQ * 4); else for (int i = 0; i < SQ; i++) d[i] = FOG;
            }
        }
    Rect tag[NEND + NSPOT]; int n = 0, x, y;
    for (int last = 0; last < 2; last++)              /* (where one way ends: below the doors that are there) */
        for (int i = 0; i < NEND; i++) if ((k_end[i].kind == 2) == last && sign(v, i, &x, &y)) {
            char t[8]; snprintf(t, sizeof t, "%s%d%s", last ? ">" : "", k_end[i].no, k_end[i].kind == 1 ? ">" : "");
            name_tag(p->px, p->w, p->h, x * 8, y * 8 + 2, t, BLACK, WHITE, tag, &n);
        }
    for (int i = 0; i < NSPOT; i++) {
        x = k_spot[i].at & 63; y = k_spot[i].at >> 6;
        if (k_spot[i].map == v && seen_sq(v, x, y)) name_tag(p->px, p->w, p->h, x * SQ + SQ / 2, (y + 1) * SQ + 6, k_spot[i].name, WHITE, BLACK, tag, &n);
    }
    return p;
}

/* ---- the page ----
   Zoom 0 = the whole map; 1 / 2 = 32 / 16 rows around the cursor. Arrows move it, confirm / L2 / R2 zoom, X / Y = the other maps seen. */
static int s_view = -1, s_cx, s_cy, s_zoom;
static bool view_ok(int v)
{
    if (v == s_at || ys_map_reveal) return true;
    for (int i = 0; i < 512; i++) if (s_seen.seen[v][i]) return true;
    return false;
}
static void cursor_home(void)
{
    if (s_view == s_at) { s_cx = s_px; s_cy = s_py; }
    else { s_cx = cols_of(s_view) / 2; s_cy = s_rows[s_view] / 2; }
}
static void map_key(int key)
{
    if (s_view < 0) return;
    if (key == HUD_KEY_PREV || key == HUD_KEY_NEXT) {
        int d = key == HUD_KEY_NEXT ? 1 : NVIEW - 1;
        for (int i = 1; i <= NVIEW; i++) if (view_ok((s_view + d * i) % NVIEW)) { s_view = (s_view + d * i) % NVIEW; break; }
        s_zoom = 0; cursor_home();
        return;
    }
    int most = s_view == WALL ? 0 : s_rows[s_view] > 32 ? 2 : 1;                      /* (a low map fills the page at once) */
    if (key == HUD_KEY_SELECT) s_zoom = s_zoom < most ? s_zoom + 1 : 0;
    else if (key == HUD_KEY_ZOOM_IN) { if (s_zoom < most) s_zoom++; }
    else if (key == HUD_KEY_ZOOM_OUT) { if (s_zoom) s_zoom--; }
    else {
        int st = s_zoom ? 1 : 2, mx = cols_of(s_view) - 1, my = s_rows[s_view] - 1;
        if (key == HUD_KEY_LEFT) s_cx -= st; else if (key == HUD_KEY_RIGHT) s_cx += st;
        else if (key == HUD_KEY_UP) s_cy -= st; else if (key == HUD_KEY_DOWN) s_cy += st;
        s_cx = s_cx < 0 ? 0 : s_cx > mx ? mx : s_cx; s_cy = s_cy < 0 ? 0 : s_cy > my ? my : s_cy;
    }
}
static int map_back(void) { if (!s_zoom) return 0; s_zoom--; return 1; }
void ys_map_hud_closed(void) { s_view = -1; s_zoom = 0; }

/* a part of a map's picture (in blocks) into (dx, dy, dw, dh) of the page or the panel */
static void blit(int space, uint32_t *b, int bw, int bh, float dx, float dy, float dw, float dh, const Pic *p, int x, int y, int c, int r)
{
    if (hud_hires()) { hud_image(space, dx, dy, dw, dh, p->px, p->w, p->h, x * SQ, y * SQ, c * SQ, r * SQ, false, p->gen); return; }
    for (int j = 0; j < (int)dh; j++)
        for (int i = 0; i < (int)dw; i++) {
            int X = (int)dx + i, Y = (int)dy + j;
            if (X >= 0 && Y >= 0 && X < bw && Y < bh) b[(size_t)Y * bw + X] = p->px[(size_t)(y * SQ + (int)(j * (r * SQ) / dh)) * p->w + x * SQ + (int)(i * (c * SQ) / dw)];
        }
}
static void box(int space, float x, float y, float w, float h, float t, uint32_t c)
{
    if (!hud_hires()) return;
    hud_rect(space, x, y, w, t, c); hud_rect(space, x, y + h - t, w, t, c);
    hud_rect(space, x, y, t, h, c); hud_rect(space, x + w - t, y, t, h, c);
}
/* the part of a map with at most c x r blocks around (cx, cy) */
static void window_of(int v, int cx, int cy, int *c, int *r, int *x0, int *y0)
{
    if (*c > cols_of(v)) *c = cols_of(v);
    if (*r > s_rows[v]) *r = s_rows[v];
    int mx = cols_of(v) - *c, my = s_rows[v] - *r;
    *x0 = cx - *c / 2; *y0 = cy - *r / 2;
    *x0 = *x0 > mx ? mx : *x0; *x0 = *x0 < 0 ? 0 : *x0;
    *y0 = *y0 > my ? my : *y0; *y0 = *y0 < 0 ? 0 : *y0;
}
static void map_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    if (!s_rom) { hud_text(fb, w, h, x0 + 4, y0, "NO MAP", GREY); return; }
    if (s_view < 0) { s_view = s_at >= 0 ? s_at : s_last >= 0 ? s_last : 0; cursor_home(); }
    {   static int sent; const char *k = getenv("YS_MAP_KEYS");      /* test: keys for this page (L R U D A X Y) */
        if (k && !sent) { sent = 1; for (; *k; k++) map_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT : *k == 'U' ? HUD_KEY_UP :
                *k == 'D' ? HUD_KEY_DOWN : *k == 'A' ? HUD_KEY_SELECT : *k == 'X' ? HUD_KEY_PREV : *k == 'Y' ? HUD_KEY_NEXT : -1); } }
    int v = s_view, ly = y1 - 9;
    char t[64];
    hud_text(fb, w, h, x0 + 4, y0, k_name[v], CYAN);
    int all, left = left_in(v, &all);
    qol_explored(t, sizeof t, left, all, "SQUARE", (x1 - x0 - 8) / 6 - (int)strlen(k_name[v]) - 2);
    hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    if (!hud_preview()) { const char *door = door_text(v, s_cx, s_cy); hud_text(fb, w, h, x0 + 4, ly, door ? door : "ARROWS MOVE  A ZOOM  X/Y OTHER MAPS", door ? WHITE : GREY); }
    const Pic *p = picture(0, v);
    if (!p) return;
    {   static int sent; const char *f = getenv("YS_MAP_DUMP");      /* test: the picture as it is */
        if (f && !sent) { sent = 1; FILE *o = fopen(f, "wb"); if (o) { fprintf(o, "%d %d\n", p->w, p->h); fwrite(p->px, 4, (size_t)p->w * p->h, o); fclose(o); } } }
    float bx = (float)x0 + 4, by = (float)y0 + 11, bw = (float)(x1 - x0 - 8), bh = (float)(ly - 2 - by);
    static unsigned blink; blink++;
    int cols = cols_of(v), rows = s_rows[v], sx, sy;
    if (s_zoom) { rows = s_zoom == 1 ? 32 : 16; cols = (int)(bw * rows / bh); }
    window_of(v, s_cx, s_cy, &cols, &rows, &sx, &sy);
    float cs = bh / rows; if (cs * cols > bw) cs = bw / cols;                          /* one block on the canvas */
    float pw = cols * cs, ph = rows * cs, ox = bx + (bw - pw) / 2, oy = by + (bh - ph) / 2;
    hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + pw) + 1, (int)(oy + ph) + 1, BLACK, false);
    blit(HUD_SPACE_GAME, fb, w, h, ox, oy, pw, ph, p, sx, sy, cols, rows);
    if (!hud_preview()) box(HUD_SPACE_GAME, ox + (s_cx - sx) * cs - 1, oy + (s_cy - sy) * cs - 1, cs + 2, cs + 2, 1.f, CYAN);
    int hx = s_px - sx, hy = s_py - sy;
    if (v == s_at && blink / 18 % 2 == 0 && hud_hires() && hx >= 0 && hy >= 0 && hx < cols && hy < rows)
        hud_marker(HUD_SPACE_GAME, ox + (hx + 0.5f) * cs, oy + (hy + 0.5f) * cs, cs * 0.3f < 2.f ? 2.f : cs * 0.3f, 1.f, YEL, BLACK);
}

/* ---- side panel ---- */
#define PBG 0xFF0A1020u
/* the slot being chosen, 1-5, 0 = none */
static int slot_menu(void)
{
    int st = sms_read8(0xC01F), n = sms_read8(0xC530);
    return (st == 9 || st == 0x0F) && sms_read16(0xC533) == 0x42CB && sms_read8(0xC531) == NSLOT && n <= NSLOT ? n : 0;
}
static void label(uint32_t *b, int w, int h, int x, int y, const char *t, const char *v)
{
    hud_text(b, w, h, x, y, t, GREY); hud_text(b, w, h, x + 6 * (int)strlen(t) + 6, y, v, WHITE);
}
/* the worn one (bit 7) of n things at a */
static int worn(int a, int n) { for (int i = 0; i < n; i++) if (g8(a + i) & 0x80) return i; return -1; }
static int values_box(uint32_t *b, int w, int h, int y)
{
    static const char *const sword[] = { "SHORT SWORD", "LONG SWORD", "TALWAR", "SILVER SWORD", "FLAME SWORD" };
    static const char *const shield[] = { "SMALL SHIELD", "MIDDLE SHIELD", "LARGE SHIELD", "SILVER SHIELD", "BATTLE SHIELD" };
    static const char *const armor[] = { "CHAIN MAIL", "PLATE MAIL", "REFLEX", "SILVER ARMOR", "BATTLE ARMOR" };
    static const char *const item[] = { "HEAL POTION", "WING", "MIRROR", "MASK", "NECKLACE", "HAMMER" };
    static const char *const ring[] = { "POWER RING", "SHIELD RING", "TIMER RING", "HEAL RING", "EVIL RING" };
    static const struct { const char *t; int a, n; const char *const *names; } row[5] = {
        { "SWORD", 0xC1A4, 5, sword }, { "SHIELD", 0xC1AA, 5, shield }, { "ARMOR", 0xC1B0, 5, armor }, { "ITEM", 0xC1B6, 6, item }, { "RING", 0xC1BD, 5, ring } };
    char t[40]; unsigned hp = g8(0xC222), top = g8(0xC22A), need = g16(0xC1A1), xp = g16(0xC227);
    qol_box(b, w, h, 8, y, w - 8, y + 118);
    snprintf(t, sizeof t, "%u", g8(0xC1A0)); label(b, w, h, 16, y + 7, "LEVEL", t);
    bool low = hp * 4 < top;                          /* (with a sign, not only a color) */
    hud_text(b, w, h, 80, y + 7, "LIFE", GREY);
    snprintf(t, sizeof t, "%u/%u%s", hp, top, low ? "!" : ""); hud_text(b, w, h, 110, y + 7, t, low ? 0xFFFF8060u : WHITE);
    if (need) snprintf(t, sizeof t, "%u/%u", xp, need); else snprintf(t, sizeof t, "%u", xp);
    label(b, w, h, 16, y + 18, "EXPERIENCE", t);
    snprintf(t, sizeof t, "%u", g16(0xC225)); label(b, w, h, 160, y + 18, "GOLD", t);
    snprintf(t, sizeof t, "%u", g8(0xC223)); label(b, w, h, 16, y + 29, "STRENGTH", t);
    snprintf(t, sizeof t, "%u", g8(0xC224)); label(b, w, h, 100, y + 29, "DEFENSE", t);
    int books = 0; for (int i = 0; i < 6; i++) books += g8(0xC1C2 + i) != 0;
    snprintf(t, sizeof t, "%d/6", books); label(b, w, h, 178, y + 29, "BOOKS", t);
    for (int i = 0; i < 5; i++) {
        int k = worn(row[i].a, row[i].n), ry = y + 46 + 13 * i;
        hud_text(b, w, h, 16, ry, row[i].t, GREY);
        if (i == 3 && k == 2) { unsigned n = g8(0xC1E2); snprintf(t, sizeof t, "MIRROR (%u MORE TIME%s)", n, n == 1 ? "" : "S"); }
        else snprintf(t, sizeof t, "%s", k < 0 ? "-" : row[i].names[k]);
        hud_text(b, w, h, 64, ry, t, WHITE);
    }
    return 118;
}
static void head(uint32_t *b, int w, int h, int y, int ph, const char *t, int percent)
{
    char p[8]; int k = (int)strlen(t) <= 16 ? 2 : 1;
    qol_box(b, w, h, 8, y, w - 8, y + 22 + ph + 7);
    hud_text_scaled(b, w, h, 16, y + (k == 2 ? 4 : 8), t, CYAN, k);
    snprintf(p, sizeof p, "%d%%", percent);
    hud_text(b, w, h, w - 16 - 6 * (int)strlen(p), y + 8, p, GREY);
}
void ys_map_panel(uint32_t *b, int w, int h)
{
    static unsigned blink; blink++;
    for (int i = 0; i < w * h; i++) b[i] = PBG;
    int st = sms_read8(0xC01F); size_t ram = 0;
    const uint8_t *sr = glue_sram_image(&ram);
    int slot = s_rom && sr && ram >= 0x2000 ? slot_menu() : 0;
    const uint8_t *data = slot ? sr + 0x0C00 + 0x400 * (slot - 1) : NULL;
    if (slot && !data[0]) {
        char t[16]; snprintf(t, sizeof t, "SLOT %d", slot);
        qol_box(b, w, h, 8, 8, w - 8, h - 8);
        hud_text_scaled(b, w, h, (w - 6 * 12) / 2, h / 2 - 30, t, CYAN, 2); hud_text_scaled(b, w, h, (w - 5 * 12) / 2, h / 2 - 6, "EMPTY", GREY, 2);
        return;
    }
    if (!slot && (!s_rom || s_last < 0 || st <= 2 || st == 0x13)) {                   /* title, a new game, the ending */
        qol_box(b, w, h, 8, 8, w - 8, h - 8);
        if (hud_logo(NULL, NULL)) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 24.f, (float)(h / 2 - 70), (float)(w - 48), 120.f, true);
        else {
            hud_text_scaled(b, w, h, (w - 2 * 24) / 2, h / 2 - 40, "YS", CYAN, 4);
            hud_text(b, w, h, (w - 18 * 6) / 2, h / 2 + 4, "THE VANISHED OMENS", GREY);
        }
        return;
    }
    int v = s_last, lx = s_lx, ly = s_ly;
    if (slot) {
        s_blk = data; s_who = slot; s_show = &s_slot[slot - 1].seen;
        v = view_of((int)g8(0xC181) & 0x7F); if (v < 0) v = 0;
        lx = (((int)g16(0xC182) + (int)g8(0xC211) - 8) / SQ) & (cols_of(v) - 1); ly = ((int)g16(0xC184) + (int)g8(0xC210)) / SQ;
    }
    bool logo = !slot && hud_logo(NULL, NULL) != NULL; int y = 8, lh = logo ? 56 : 28;
    qol_box(b, w, h, 8, y, w - 8, y + lh);
    if (slot) { char t[16]; snprintf(t, sizeof t, "SLOT %d", slot); hud_text_scaled(b, w, h, 16, y + 7, t, CYAN, 2); }
    else if (logo) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 16.f, (float)y + 5, (float)(w - 32), 46.f, true);
    else hud_text_scaled(b, w, h, (w - 2 * 12) / 2, y + 7, "YS", CYAN, 2);
    y += lh + 8;
    y += values_box(b, w, h, y) + 8;

    const Pic *p = picture(1, v);
    if (p) {
        enum { CS = 14 };                              /* the part around the hero: 16 x 11 blocks */
        bool on = (blink / 20) % 3 != 0;
        int cols = 16, rows = 11, x0, y0;
        window_of(v, lx, ly, &cols, &rows, &x0, &y0);
        head(b, w, h, y, rows * CS, k_name[v], pct(v));
        int mx = (w - cols * CS) / 2, my = y + 22;
        blit(HUD_SPACE_PANEL, b, w, h, (float)mx, (float)my, (float)(cols * CS), (float)(rows * CS), p, x0, y0, cols, rows);
        if (on && hud_hires()) hud_marker(HUD_SPACE_PANEL, mx + (lx - x0 + 0.5f) * CS, my + (ly - y0 + 0.5f) * CS, 4.f, 1.f, YEL, BLACK);
        y = my + rows * CS + 7 + 8;
        /* the whole map below it */
        int room = h - 8 - y - 16; float s = (float)room / s_rows[v];
        if (s * cols_of(v) > w - 32) s = (float)(w - 32) / cols_of(v);
        float pw = s * cols_of(v), ph = s * s_rows[v], ox = (w - pw) / 2, oy = y + 8 + (room - ph) / 2;
        qol_box(b, w, h, 8, y, w - 8, h - 8);
        blit(HUD_SPACE_PANEL, b, w, h, ox, oy, pw, ph, p, 0, 0, cols_of(v), s_rows[v]);
        box(HUD_SPACE_PANEL, ox + x0 * s, oy + y0 * s, cols * s, rows * s, 1.f, CYAN);
        if (on && hud_hires()) hud_marker(HUD_SPACE_PANEL, ox + (lx + 0.5f) * s, oy + (ly + 0.5f) * s, 2.f, 1.f, YEL, BLACK);
    }
    s_blk = NULL; s_who = 0; s_show = &s_seen;
}

void ys_map_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    keep_load();
    hud_add_map_page("MAP", map_draw, map_key, map_back);
}
