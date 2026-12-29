/*
 * ml_map.c - Wonder Boy in Monster Land maps: the menu's MAP page and the side panel (details in Docs/notes/monster-land.md "Areas", "MAP page").
 *
 * The game is 67 areas in 12 rounds. One page a round: its areas under each other in the order one plays them, tall ones beside them; the
 * castle (round 12) is a maze of 28 rooms that look alike (the record of a 29th, $3D, is never used), so all rooms have a number and every way out says to which one it leads
 * (k_way, from the routines at $45C0). Record of an area: address at $41A2 + 2 * area, bank 11 (areas 1-$13), 12 (-$26), 9 (-$43).
 * Blocks (16 x 16): packed ($06F3), 11 a column, in tall areas 16 a row; four name table words each in bank 13 ($88A3 below $14, else the
 * table of the tile set). Only columns left / 2 .. (right + 32) / 2 are ever shown, behind them stands garbage. Floors of an area are kept side
 * by side ($372E changes between them): here they stand above each other. Tiles: $95E8 (bank 4), $8000 (bank 14), the area's set ($4168 + 4 * n).
 * The area he is in: $C095, its blocks as they are now: $D000. Camera $C106, hero $C40A / $C407 (y = his feet, 16 above the picture's top).
 * "Seen" = the columns (tall: rows) that were on the screen, doors gone through, ways out taken, hidden things found. The game has no
 * saves and every new game begins at round 1, so the map belongs to the player, not to one game: "<save>.mlmap".
 * Test env: ML_MAP_LOG=1, ML_MAP_KEYS (keys for the page), ML_MAP_DUMP=<file> (the page's picture as raw ARGB), ML_MAP_AT=<round>.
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
extern int ml_key_i;                                 /* INFINITE KEYS (ml_qol.c) */
extern const char *ml_gear(int what, int i);         /* ml_cont.c: names of sword, shield, armor, boots */

#define SQ    16
#define WHITE 0xFFFFFFFFu
#define GREY  0xFF8C96AAu
#define CYAN  0xFF60D0FFu
#define YEL   0xFFFFE040u
#define BLACK 0xFF000000u
#define FOG   0xFF161A24u                            /* not seen */
#define PAPER 0xFF0A0D14u                            /* between the areas */
#define NAREA 0x43
#define NROUND 12
#define CASTLE 11
#define UNUSED 0x3D                                  /* the record of an area no way leads to */
#define GAP   3                                      /* rows between two areas: the number stands there */

int ml_map_reveal;                                  /* option MAP REVEAL: 0 what was seen, 1 the whole map */

/* ---- the areas ---- */
typedef struct { uint8_t type, num, list, idx; int16_t x, y; } Door;                 /* x, y = its lower left block, in the area's picture */
typedef struct { uint8_t what, col, many; int16_t x, y; } Hidden;
typedef struct { uint8_t c0, w; int16_t dy; } Floor;                                 /* columns c0 .. of the data, dy rows further down */
typedef struct {
    uint8_t round, set, pal, cols, rows, nfl, ndoor, nhid; bool tall;
    Floor fl[5]; int16_t w, h, bx, by;               /* size as shown, place in the round's picture */
    uint8_t *lv; Door door[14]; Hidden hid[10];
} Area;
static Area s_area[NAREA + 1];                       /* [1 ..] */
static struct { int first, last, w, h; } s_dim[NROUND];
static const uint8_t k_first[NROUND + 1] = { 0x01, 0x02, 0x05, 0x08, 0x0C, 0x11, 0x14, 0x19, 0x1D, 0x20, 0x22, 0x27, 0x44 };
static const struct { uint8_t area; const char *name; } k_name[] = {                  /* what the signs say */
    { 0x09, "THE TOWN OF BARABORO" }, { 0x0E, "THE MAM DESERT" }, { 0x16, "THE SOUTHERN ISLAND OF PORORO" }, { 0x18, "PORORO" } };
/* the castle: corridors in two columns, shafts below them */
static const struct { uint8_t x, y; } k_castle[29] = {
    { 0, 0 }, { 0, 14 }, { 0, 115 }, { 0, 28 }, { 0, 42 }, { 18, 115 }, { 36, 115 }, { 54, 115 }, { 72, 115 }, { 0, 56 }, { 0, 70 }, { 90, 115 }, { 108, 115 }, { 0, 84 }, { 0, 98 },
    { 126, 115 }, { 144, 115 }, { 118, 0 }, { 118, 14 }, { 118, 28 }, { 118, 42 }, { 162, 115 }, { 0, 0 }, { 180, 115 }, { 198, 115 }, { 118, 56 }, { 216, 115 }, { 118, 70 }, { 118, 84 } };
/* the ways out: side, the rows (left, right) or columns (up, down) of the area's data they are in, the area they lead to */
enum { UP, DOWN, LEFT, RIGHT };
static const struct { uint8_t from, side, lo, hi, to; } k_way[] = {
    { 0x02, RIGHT, 0, 10, 0x03 }, { 0x03, RIGHT, 0, 10, 0x04 }, { 0x05, UP, 3, 8, 0x06 }, { 0x06, UP, 2, 6, 0x07 }, { 0x08, LEFT, 0, 10, 0x09 }, { 0x09, DOWN, 0, 60, 0x0A },
    { 0x0A, RIGHT, 0, 10, 0x0B }, { 0x0C, DOWN, 11, 12, 0x0D }, { 0x0D, RIGHT, 0, 10, 0x0E }, { 0x0E, DOWN, 20, 70, 0x0F }, { 0x0F, UP, 4, 12, 0x10 }, { 0x11, RIGHT, 0, 10, 0x12 },
    { 0x12, DOWN, 0, 56, 0x13 }, { 0x14, UP, 50, 55, 0x15 }, { 0x15, DOWN, 30, 60, 0x16 }, { 0x17, LEFT, 0, 10, 0x18 }, { 0x19, DOWN, 0, 63, 0x1A }, { 0x19, RIGHT, 0, 10, 0x1B },
    { 0x1A, RIGHT, 0, 10, 0x1C }, { 0x1B, RIGHT, 0, 10, 0x1C }, { 0x1D, RIGHT, 0, 10, 0x1E }, { 0x1E, RIGHT, 66, 76, 0x1F }, { 0x20, LEFT, 0, 10, 0x21 }, { 0x22, DOWN, 0, 47, 0x23 },
    { 0x23, RIGHT, 0, 10, 0x24 }, { 0x24, DOWN, 0, 63, 0x25 }, { 0x25, RIGHT, 66, 76, 0x26 },
    { 0x27, RIGHT, 0, 3, 0x27 }, { 0x27, RIGHT, 4, 10, 0x28 }, { 0x28, RIGHT, 0, 10, 0x28 }, { 0x28, DOWN, 0, 95, 0x29 }, { 0x29, DOWN, 0, 7, 0x29 }, { 0x29, DOWN, 8, 15, 0x2A },
    { 0x2A, RIGHT, 0, 10, 0x27 }, { 0x2A, DOWN, 0, 111, 0x2C }, { 0x2A, LEFT, 0, 10, 0x2B }, { 0x2B, DOWN, 0, 111, 0x2C }, { 0x2B, LEFT, 0, 10, 0x2B },
    { 0x2C, DOWN, 0, 15, 0x2C }, { 0x2C, RIGHT, 0, 11, 0x2E }, { 0x2C, RIGHT, 12, 32, 0x2F }, { 0x2D, DOWN, 0, 15, 0x2C },
    { 0x2E, LEFT, 0, 32, 0x2D }, { 0x2E, RIGHT, 0, 10, 0x27 }, { 0x2E, RIGHT, 11, 21, 0x30 }, { 0x2E, RIGHT, 22, 32, 0x27 }, { 0x2F, RIGHT, 0, 32, 0x27 },
    { 0x30, UP, 0, 79, 0x32 }, { 0x30, RIGHT, 0, 10, 0x27 }, { 0x31, LEFT, 0, 10, 0x2B }, { 0x31, UP, 0, 79, 0x32 }, { 0x31, RIGHT, 0, 10, 0x27 },
    { 0x32, RIGHT, 11, 21, 0x28 }, { 0x32, RIGHT, 33, 43, 0x28 }, { 0x32, DOWN, 0, 15, 0x33 }, { 0x32, UP, 64, 79, 0x34 }, { 0x33, DOWN, 0, 15, 0x31 },
    { 0x34, DOWN, 0, 79, 0x31 }, { 0x34, LEFT, 0, 3, 0x36 }, { 0x34, LEFT, 4, 10, 0x39 }, { 0x34, RIGHT, 0, 3, 0x27 }, { 0x34, RIGHT, 4, 10, 0x28 },
    { 0x35, DOWN, 0, 79, 0x31 }, { 0x35, RIGHT, 0, 3, 0x27 }, { 0x35, RIGHT, 4, 10, 0x28 }, { 0x35, LEFT, 0, 3, 0x37 },
    { 0x36, DOWN, 0, 15, 0x3A }, { 0x36, LEFT, 0, 32, 0x39 }, { 0x36, RIGHT, 11, 32, 0x35 }, { 0x37, DOWN, 0, 7, 0x38 }, { 0x37, DOWN, 8, 15, 0x3A }, { 0x37, LEFT, 0, 32, 0x39 }, { 0x37, RIGHT, 11, 32, 0x27 },
    { 0x38, LEFT, 0, 10, 0x43 }, { 0x38, RIGHT, 0, 10, 0x27 }, { 0x39, LEFT, 0, 10, 0x3B }, { 0x3A, LEFT, 0, 10, 0x3B }, { 0x3A, RIGHT, 0, 10, 0x27 }, { 0x3B, DOWN, 0, 95, 0x3C }, { 0x3B, LEFT, 0, 10, 0x39 },
    { 0x3C, DOWN, 0, 15, 0x2C }, { 0x3C, RIGHT, 0, 11, 0x3E }, { 0x3C, RIGHT, 12, 32, 0x3F }, { 0x3E, LEFT, 0, 32, 0x39 }, { 0x3E, RIGHT, 0, 21, 0x27 }, { 0x3E, RIGHT, 22, 32, 0x40 }, { 0x3F, RIGHT, 0, 32, 0x40 },
    { 0x40, DOWN, 0, 95, 0x41 }, { 0x40, RIGHT, 0, 10, 0x27 }, { 0x41, DOWN, 0, 15, 0x42 }, { 0x41, RIGHT, 0, 32, 0x27 }, { 0x42, LEFT, 0, 10, 0x43 }, { 0x42, RIGHT, 0, 10, 0x27 } };
#define NWAY ((int)(sizeof k_way / sizeof k_way[0]))
static struct { int16_t x, y; } s_way[NWAY];         /* where it is, in the area's picture; x < 0: nowhere */

typedef struct { uint8_t line[NAREA + 1][14], door[NAREA + 1][2], hid[NAREA + 1][2], way[16]; } Seen;
static Seen s_seen; static uint32_t s_ver = 1; static bool s_dirty;

/* ---- the ROM's blocks and pictures ---- */
static const uint8_t *s_rom; static size_t s_rom_n;
static uint8_t rb(int bank, int a) { size_t o = (size_t)bank * 0x4000 + (a & 0x3FFF); return o < s_rom_n ? s_rom[o] : 0; }
static int rw(int bank, int a) { return rb(bank, a) | rb(bank, a + 1) << 8; }
static int r0(int a) { return s_rom[a] | s_rom[a + 1] << 8; }                         /* banks 0 and 1 stand where they are */
static int area_bank(int a) { return a < 0x14 ? 11 : a < 0x27 ? 12 : 9; }
/* $06F3 / one plane of $0660: n + a byte = the byte n times, $80 + n = n bytes as they are, 0 = end */
static int unpack(int bank, int a, uint8_t *to, int most, int step, int *next)
{
    int n = 0;
    for (int c; (c = rb(bank, a++)) != 0; ) {
        int k = c & 0x7F;
        for (int i = 0; i < k; i++) if (n < most) to[step * n++] = rb(bank, c & 0x80 ? a + i : a);
        a += c & 0x80 ? k : 1;
    }
    if (next) *next = a;
    return n;
}
static void tiles(int bank, int a, uint8_t *v, int at) { for (int p = 0; p < 4; p++) unpack(bank, a, v + at + p, (0x4000 - at - p + 3) / 4, 4, &a); }
#define NSET 48
static struct { uint8_t set, pal; uint32_t *px; uint32_t avg[256]; } s_set[NSET]; static int s_nset;    /* 256 blocks of 16 x 16 */
static int words_at(int set, int b) { return b < 0x14 ? 0x88A3 + 8 * b : r0(0x416A + 4 * set) + 8 * (b - 0x14); }
static uint32_t rgb(uint8_t v) { return BLACK | (uint32_t)((v & 3) * 85) << 16 | (uint32_t)((v >> 2 & 3) * 85) << 8 | (uint32_t)((v >> 4 & 3) * 85); }
static int look(int set, int pal)                     /* the blocks with an area's tiles and colors */
{
    int k = 0; while (k < s_nset && (s_set[k].set != set || s_set[k].pal != pal)) k++;
    if (k < s_nset || k == NSET) return k < NSET ? k : 0;
    s_set[k].set = (uint8_t)set; s_set[k].pal = (uint8_t)pal; s_nset++;
    uint32_t *px = calloc(256 * SQ * SQ, 4), col[16]; static uint8_t v[0x4000];
    if (!px) return k;
    memset(v, 0, sizeof v);
    tiles(4, 0x95E8, v, 0x2000); tiles(14, 0x8000, v, 0x2400);
    tiles(set == 13 ? 13 : set < 6 || set >= 12 ? 14 : 15, r0(0x4168 + 4 * set), v, 0x2900);
    for (int i = 0; i < 16; i++) col[i] = rgb(rb(13, 0xB513 + 16 * pal + i));
    for (int b = 0; b < 256; b++) {
        unsigned r = 0, g = 0, l = 0;
        for (int i = 0; i < SQ * SQ; i++) {
            int x = i % SQ, y = i / SQ, w = rw(13, words_at(set, b) + 2 * ((y >> 3) * 2 + (x >> 3))), X = x & 7, Y = y & 7, c = 0;
            if (w & 0x200) X = 7 - X;
            if (w & 0x400) Y = 7 - Y;
            const uint8_t *t = v + (w & 0x1FF) * 32 + Y * 4;
            for (int q = 0; q < 4; q++) c |= (t[q] >> (7 - X) & 1) << q;
            uint32_t p = col[c]; px[b * SQ * SQ + i] = p; r += p >> 16 & 255; g += p >> 8 & 255; l += p & 255;
        }
        s_set[k].avg[b] = BLACK | (r / 256) << 16 | (g / 256) << 8 | l / 256;
    }
    s_set[k].px = px;
    return k;
}
static int attr(const Area *q, int b) { int a = 0; for (int i = 0; i < 4; i++) a |= rb(13, words_at(q->set, b) + 2 * i + 1); return a; }
static uint8_t blk(const Area *q, int c, int r) { return c < 0 || r < 0 || c >= q->cols || r >= q->rows ? 0 : q->lv[q->tall ? r * 16 + c : c * 11 + r]; }
/* he can be there: not solid, and not the black around the corridors */
static bool open_at(const Area *q, int c, int r) { int b = blk(q, c, r); return !(attr(q, b) & 0x20) && s_set[look(q->set, q->pal)].avg[b] != BLACK; }
/* a place of the data -> of the picture; false = never shown */
static bool shown(const Area *q, int c, int r, int *x, int *y)
{
    for (int i = 0; i < q->nfl; i++) if (c >= q->fl[i].c0 && c < q->fl[i].c0 + q->fl[i].w) { *x = c - q->fl[i].c0; *y = r + q->fl[i].dy; return r < q->rows; }
    return false;
}
static int part_no(int a) { return a - k_first[s_area[a].round] + (a < UNUSED); }
static int parts(int n) { return k_first[n + 1] - k_first[n] - (n == CASTLE); }

static void read_area(int a)
{
    Area *q = &s_area[a]; int b = area_bank(a), p = r0(0x41A2 + 2 * a), left = rb(b, p + 5), right = rb(b, p + 6), goal = rb(b, p + 7), lv = rw(b, p + 2);
    static uint8_t buf[112 * 16]; int n = unpack(b, lv, buf, sizeof buf, 1, NULL);
    q->tall = rb(b, p + 8) == 9;
    for (q->round = 0; a >= k_first[q->round + 1]; q->round++) { }
    q->cols = (uint8_t)(q->tall ? 16 : n / 11); q->rows = (uint8_t)(q->tall ? n / 16 : 11);
    if (!(q->lv = malloc((size_t)n + 1))) return;
    memcpy(q->lv, buf, (size_t)n);
    if (a == 0x16) right = 0x70;                      /* the ocarina opens the rest ($55AE) */
    int w = (right + 32) / 2 - left / 2; if (w > q->cols) w = q->cols;
    q->nfl = 1; q->fl[0] = (Floor){ (uint8_t)(left / 2), (uint8_t)w, 0 };
    if (q->tall) { q->fl[0].w = 16; if (goal + 11 < q->rows) q->rows = (uint8_t)(goal + 11); }
    if (a == 0x04) { q->nfl = 2; q->fl[0] = (Floor){ 0, 48, 11 }; q->fl[1] = (Floor){ 48, 48, 0 }; }
    if (a == 0x06) { q->nfl = 3; for (int i = 0; i < 3; i++) q->fl[i] = (Floor){ (uint8_t)(32 * i), 32, (int16_t)(11 * i) }; }
    if (a == 0x32) { q->nfl = 5; for (int i = 0; i < 5; i++) q->fl[i] = (Floor){ (uint8_t)(16 * i), 16, (int16_t)(11 * (4 - i)) }; }
    q->w = q->fl[0].w; q->h = (int16_t)(q->rows * q->nfl);
    p += 10;
    int doors = p; uint8_t taken[112] = { 0 };        /* columns with a door that has its record */
    for (int gate = 0; gate < 2; gate++) for (int list = 0, d5 = doors; list < 2; list++) {      /* the round's gate last: its record does not say where it is */
        int k = rb(b, d5++);
        for (int i = 0; i < k; i++, d5 += 5) {
            int type = rb(b, d5), col = rb(b, d5 + 2), low = rb(b, d5 + 4) / 2 + 1, best = -1, bx = 0, by = 0;
            if (!type || q->ndoor == 14 || (type == 0xFF) != gate) continue;
            for (int c = 0; c < q->cols; c++) for (int r = 0; r < q->rows; r++) {
                if ((attr(q, blk(q, c, r)) & 0xE0) != 0x40 || (!q->tall && c && (attr(q, blk(q, c - 1, r)) & 0xE0) == 0x40)) continue;      /* its left half */
                int d = q->tall ? abs(r - col) * 4 : abs(2 * c - col) * 4;
                if (rb(b, d5 + 4) && r != low && !q->tall) d += 40;
                if (gate && taken[c]) d += 400;
                if (best < 0 || d < best || (d == best && r > by)) { best = d; bx = c; by = r; }
            }
            int x, y;
            if (best >= 0 && !q->tall) taken[bx] = 1;
            if (best >= 0 && shown(q, bx, by, &x, &y)) q->door[q->ndoor++] = (Door){ (uint8_t)type, rb(b, d5 + 1), (uint8_t)list, (uint8_t)i, (int16_t)x, (int16_t)y };
        }
        p = d5;
    }
    p += 1 + 4 * rb(b, p); p += 1 + 4 * rb(b, p);     /* enemies, platforms */
    int k = rb(b, p++);
    for (int i = 0; i < k && i < 10; i++, p += 3) {
        int col = rb(b, p + 1) / 2, best = 99, bx = -1, by = 0, x, y;
        if (rb(b, p)) for (int c = 0; c < q->cols; c++) for (int r = 0; r < q->rows; r++)
            if ((attr(q, blk(q, c, r)) & 0xE0) == 0xC0) { int d = abs((q->tall ? r : c) - col); if (d < best) { best = d; bx = c; by = r; } }
        if (bx < 0 || best > 4 || !shown(q, bx, by, &x, &y)) x = -1;
        q->hid[q->nhid++] = (Hidden){ rb(b, p), rb(b, p + 1), rb(b, p + 2), (int16_t)x, (int16_t)y };
    }
    if (k > 10) p += 3 * (k - 10);
    p += 1 + 7 * rb(b, p);
    q->set = rb(b, p); q->pal = rb(b, p + 1);
}
static void read_rom(void)
{
    /* the tile set of an area stands behind its lists, the doors are found by its blocks: read twice */
    for (int pass = 0; pass < 2; pass++) for (int a = 1; a <= NAREA; a++) { uint8_t s = s_area[a].set, c = s_area[a].pal; free(s_area[a].lv); s_area[a] = (Area){ .set = s, .pal = c }; read_area(a); }
    for (int n = 0; n < NROUND; n++) {                /* the round's picture */
        int y = 0, w = 0, side = 0;
        s_dim[n].first = k_first[n]; s_dim[n].last = k_first[n + 1] - 1;
        for (int a = s_dim[n].first; a <= s_dim[n].last; a++) {
            Area *q = &s_area[a];
            if (n == CASTLE) { q->bx = k_castle[a - 0x27].x; q->by = (int16_t)(k_castle[a - 0x27].y + GAP); }
            else if (q->tall) side = a;
            else { q->bx = 0; q->by = (int16_t)(y + GAP); y += q->h + GAP; if (q->w > w) w = q->w; }
            if (a == UNUSED) { q->nfl = 0; q->w = q->h = 0; }
        }
        if (side) { s_area[side].bx = (int16_t)(w + 4); s_area[side].by = GAP; }
        for (int a = s_dim[n].first; a <= s_dim[n].last; a++) {
            const Area *q = &s_area[a];
            if (q->bx + q->w > s_dim[n].w) s_dim[n].w = q->bx + q->w;
            if (q->by + q->h > s_dim[n].h) s_dim[n].h = q->by + q->h;
        }
    }
    for (int i = 0; i < NWAY; i++) {                  /* the ways out: the first place in their range one can walk through */
        const Area *q = &s_area[k_way[i].from]; int side = k_way[i].side, x = -1, y = 0; s_way[i].x = -1;
        const Floor *f = &q->fl[q->nfl == 1 ? 0 : side == LEFT || side == RIGHT ? k_way[i].lo / 11 : k_way[i].lo / q->fl[0].w];      /* (rows counted over the floors) */
        if (side == LEFT || side == RIGHT) {
            int up = (int)(f - q->fl) * 11, lo = k_way[i].lo - up, r = k_way[i].hi - up, c = side == LEFT ? f->c0 : f->c0 + f->w - 1;
            if (r >= q->rows) r = q->rows - 1;
            while (r > lo && !open_at(q, c, r)) r--;
            if (shown(q, c, r, &x, &y)) { s_way[i].x = (int16_t)x; s_way[i].y = (int16_t)y; }
        } else {
            int r = side == UP ? 0 : q->rows - 1, c = k_way[i].lo, n = 0;
            while (c < k_way[i].hi && !open_at(q, c, r)) c++;
            while (c + n < k_way[i].hi && open_at(q, c + n, r)) n++;
            if (k_way[i].from == 0x0C) r = 6;             /* the mouth of the well, in the middle of the picture */
            if (shown(q, c + n / 2, r, &x, &y)) { s_way[i].x = (int16_t)x; s_way[i].y = (int16_t)y; }
        }
    }
}

/* ---- the file ---- */
static void seen_save(void)
{
    char p[1100]; qol_save_file(p, sizeof p, ".mlmap");
    s_dirty = false;
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "wb"); if (!f) return;
    fwrite("MLM1", 1, 4, f); fwrite(&s_seen, 1, sizeof s_seen, f);                   /* (bytes only) */
    safe_fclose(f, p);
}
static void seen_load(void)
{
    char p[1100], m[4]; static Seen s; qol_save_file(p, sizeof p, ".mlmap");
    FILE *f = p[0] ? fopen(p, "rb") : NULL; if (!f) return;
    if (fread(m, 1, 4, f) == 4 && !memcmp(m, "MLM1", 4) && fread(&s, 1, sizeof s, f) == sizeof s) { s_seen = s; s_ver++; }
    fclose(f);
}

/* ---- every frame: what the hero sees ---- */
static bool mlog(void) { static int on = -1; if (on < 0) on = getenv("ML_MAP_LOG") != NULL; return on; }
static int s_at, s_hx, s_hy;                        /* the area he is in, 0 = not playing; his block in the round's picture */
static int s_last;                                  /* the last area (the panel keeps showing it) */
static bool bit(const uint8_t *m, int i) { return m[i >> 3] >> (i & 7) & 1; }
static int pct(int n);
static unsigned mark(uint8_t *m, int i) { if (bit(m, i)) return 0; m[i >> 3] |= (uint8_t)(1u << (i & 7)); return 1; }
void ml_map_frame(uint64_t frame)
{
    static int was, was_step;                         /* the area and step before */
    if (!s_rom) {
        s_rom = glue_rom_image(&s_rom_n);
        if (!s_rom || s_rom_n < 0x40000) { s_rom = NULL; return; }
        read_rom();
    }
    int a = sms_read8(0xC095), step = sms_read8(0xC091); unsigned fresh = 0;
    if (sms_read8(0xC090) != 1 || a < 1 || a > NAREA) { s_at = 0; was = 0; return; }  /* title, demo */
    Area *q = &s_area[a];
    if (step == 5 && was_step != 5) {                 /* on to another area (or the same again): which way did he go? */
        int x = sms_read8(0xC40A), y = sms_read8(0xC407);                             /* (the new area is loaded in the next step) */
        int best = -1, side = x < 0x1C ? LEFT : x >= 0xE4 ? RIGHT : y < 0x60 ? UP : DOWN;
        for (int i = 0; was && i < NWAY; i++) {
            if (k_way[i].from != was || k_way[i].to != a || k_way[i].side != side) continue;
            int d = abs(s_way[i].x + s_area[was].bx - s_hx) + abs(s_way[i].y + s_area[was].by - s_hy), b = best < 0 ? 0 : abs(s_way[best].x + s_area[was].bx - s_hx) + abs(s_way[best].y + s_area[was].by - s_hy);
            if (best < 0 || d < b) best = i;
        }
        if (best >= 0) fresh += mark(s_seen.way, best);
        if (mlog() && was) fprintf(stderr, "[ml_map] %llu area %02X -> %02X, side %d: way %d\n", (unsigned long long)frame, was, a, side, best);
    }
    was_step = step;
    if (step == 2 || step == 3 || step == 4 || step == 11 || step == 12) {            /* behind a door: $C12F = its entry in the list */
        int at = sms_read16(0xC12F), list = at >= 0xCFD0, idx = at >= 0xCFA0 ? (at - (list ? 0xCFD0 : 0xCFA0)) / 5 : 99;
        const Area *d = &s_area[was];                 /* (behind a gate, step 4, $C095 can be another area already: 9 -> $0B, $16 -> $18) */
        for (int i = 0; was && i < d->ndoor && (was == a || step == 4); i++) if (d->door[i].list == list && d->door[i].idx == idx) fresh += mark(s_seen.door[was], i);
    }
    if (step == 0 || step == 7 || step == 14) {
        int cam = sms_read8(0xC106), x = sms_read8(0xC40A), y = sms_read8(0xC407), c, r, X, Y;
        if (q->tall) { c = x / SQ; r = cam + (y - 24) / SQ; } else { c = (cam * 8 + x) / SQ; r = (y - 24) / SQ; }
        r = r < 0 ? 0 : r >= q->rows ? q->rows - 1 : r;
        if (step != 14 && shown(q, c, r, &X, &Y)) { s_at = s_last = was = a; s_hx = q->bx + X; s_hy = q->by + Y; }
        if (q->tall) { for (int i = cam; i < cam + 11 && i < q->rows; i++) fresh += mark(s_seen.line[a], i); }
        else for (int i = (cam + 1) / 2; 2 * i + 1 < cam + 32 && i < q->cols; i++) if (shown(q, i, 0, &X, &Y)) fresh += mark(s_seen.line[a], i);
        for (int i = 0; i < q->nhid && step == 0; i++) {                              /* $CF80: what is still hidden here */
            int h = 0xCF80 + 3 * i;
            if (q->hid[i].what && (sms_read8((uint16_t)h) != q->hid[i].what || sms_read8((uint16_t)(h + 2)) != q->hid[i].many)) {
                bool here = sms_read8((uint16_t)h) == 0 || (sms_read8((uint16_t)h) == q->hid[i].what && sms_read8((uint16_t)(h + 1)) == q->hid[i].col);
                if (here) fresh += mark(s_seen.hid[a], i);
            }
        }
    }
    if (fresh) {
        s_ver++; s_dirty = true;
        if (mlog()) fprintf(stderr, "[ml_map] %llu round %d part %d at %d,%d: %u new, %d%%\n", (unsigned long long)frame, q->round + 1, part_no(a), s_hx, s_hy, fresh, pct(q->round));
    }
    if (s_dirty && frame % 300 == 0) seen_save();
}

/* a way out at the top of the area, at his column (INFINITE JUMPS) */
bool ml_map_way_up(void)
{
    int a = sms_read8(0xC095), x = sms_read8(0xC40A);
    if (!s_rom || a < 1 || a > NAREA) return false;
    int c = s_area[a].tall ? x / SQ : (sms_read8(0xC106) * 8 + x) / SQ;
    for (int i = 0; i < NWAY; i++) if (k_way[i].from == a && k_way[i].side == UP && c >= k_way[i].lo && c <= k_way[i].hi) return true;
    return false;
}

/* ---- pictures ---- */
static bool seen_at(int a, int c, int r) { return ml_map_reveal || bit(s_seen.line[a], s_area[a].tall ? r : c); }
/* a block as it is now in the area he is in (doors nailed up), else as in the ROM; ($43: its RAM is used for pictures) */
static uint8_t block(int a, int c, int r)
{
    const Area *q = &s_area[a];
    return a == s_at && a != 0x43 && sms_read8(0xC095) == a && sms_read8(0xC091) == 0 ? sms_read8((uint16_t)(0xD000 + (q->tall ? r * 16 + c : c * 11 + r))) : blk(q, c, r);
}
typedef struct { int x, y, x1, y1; } Rect;
static void name_tag(uint32_t *pic, int w, int h, int cx, int y, const char *t, int k, uint32_t col, Rect *used, int *n, int most)
{
    int tw = 6 * k * (int)strlen(t), x = cx - tw / 2;
    if (*n >= most || cx < -tw || cx >= w + tw || y >= h || y < -10 * k) return;
    if (x < 2 * k) x = 2 * k;
    if (x + tw > w - 2 * k) x = w - 2 * k - tw;
    if (y > h - 10 * k) y = h - 10 * k;
    if (y < k) y = k;
    for (int i = 0; i < *n; i++)                      /* below another name, not over it */
        if (x - 2 * k < used[i].x1 && x + tw + k > used[i].x && y - k < used[i].y1 && y + 9 * k > used[i].y) { y = used[i].y1 + k; i = -1; }
    used[*n] = (Rect){ x - 2 * k, y - k, x + tw + k, y + 9 * k }; ++*n;
    hud_fill(pic, w, h, x - 2 * k, y - k, x + tw + k, y + 9 * k, BLACK, false);
    hud_text_scaled(pic, w, h, x, y, t, col, k);
}
static const char *door_name(int a, const Door *d)
{
    static char to[8];
    static const char *const who[8] = { "HOUSE", "HOUSE", "HOUSE", "CATHERINE", "HOUSE", "OLD MAN", "HOUSE", "HOUSE" };
    if (d->type == 0xFF) return "GATE";
    switch (d->type & 15) {
    case 1: return "MAGIC"; case 2: return "BOSS"; case 3: return "HOSPITAL"; case 4: return who[d->num & 7]; case 5: snprintf(to, sizeof to, "TO %d", part_no(a) + 1); return to;
    case 6: return "ARMOR"; case 7: return "SHIELDS"; case 8: return "BOOTS"; case 9: return "TAVERN"; default: return NULL; }
}
/* what is hidden: gold, a heart, a new hourglass, a whirlwind that lifts him (6 = an arrow that points to something: not shown) */
static const char *hidden_name(const Hidden *e, bool word)
{
    static const char *const t[8] = { NULL, "GOLD", "GOLD", "HEART", "WIND", "TIME", NULL, NULL }; static char s[12];
    if (!t[e->what & 7]) return NULL;
    if (word) snprintf(s, sizeof s, (e->what & 7) < 3 && e->many > 1 ? "%s X%d" : "%s", t[e->what & 7], e->many); else { s[0] = t[e->what & 7][0]; s[1] = 0; }
    return s;
}
#define MOST (112 * 96)                               /* blocks of a picture at full size; larger ones are drawn at a quarter */
typedef struct { uint32_t *px, ver, gen; int k[8], w, h, sq; } Part;
static Part s_part[2];                               /* one for the page, one for the panel */
static uint32_t tick_ver(void) { static uint32_t v; static int at; if (at != s_at) { at = s_at; v++; } return v; }
/* c x r blocks of round n from (x0, y0) on; only = just this area */
static const Part *part(int which, int n, int x0, int y0, int c, int r, int only)
{
    Part *p = &s_part[which];
    if (!p->px && !(p->px = malloc((size_t)MOST * SQ * SQ * 4))) return NULL;
    int sq = c * r <= MOST ? SQ : 4, now[8] = { n, x0, y0, c, r, ml_map_reveal, (int)tick_ver(), only };
    if (p->ver == s_ver && !memcmp(p->k, now, sizeof now)) return p;
    memcpy(p->k, now, sizeof now); p->ver = s_ver; p->gen += 7919; p->w = c * sq; p->h = r * sq; p->sq = sq;
    for (int i = 0; i < p->w * p->h; i++) p->px[i] = PAPER;
    Rect used[80]; int nu = 0, k = sq == 4 ? 1 : r > 40 ? 3 : 2;
    for (int a = s_dim[n].first; a <= s_dim[n].last; a++) {
        const Area *q = &s_area[a]; const uint32_t *b = s_set[look(q->set, q->pal)].px;
        if (!b || (only && a != only) || q->bx >= x0 + c || q->bx + q->w <= x0 || q->by - GAP >= y0 + r || q->by + q->h <= y0) continue;
        bool any = false;
        for (int f = 0; f < q->nfl; f++) for (int j = 0; j < q->rows; j++) for (int i = 0; i < q->fl[f].w; i++) {
            int C = q->fl[f].c0 + i, X = q->bx + i - x0, Y = q->by + j + q->fl[f].dy - y0; bool on = seen_at(a, C, j);
            any |= on;
            if (X < 0 || Y < 0 || X >= c || Y >= r) continue;
            const uint32_t *s = on ? b + (size_t)block(a, C, j) * SQ * SQ : NULL;
            for (int v = 0; v < sq; v++) for (int u = 0; u < sq; u++) {
                uint32_t z = FOG;
                if (s && sq == SQ) z = s[v * SQ + u];
                else if (s) { unsigned R = 0, G = 0, B = 0; for (int e = 0; e < 16; e++) { uint32_t o = s[(v * 4 + e / 4) * SQ + u * 4 + e % 4]; R += o >> 16 & 255; G += o >> 8 & 255; B += o & 255; } z = BLACK | R / 16 << 16 | G / 16 << 8 | B / 16; }
                p->px[(size_t)(Y * sq + v) * p->w + X * sq + u] = z;
            }
        }
        if (!any) {                                   /* never been there: not even that there is something */
            for (int j = 0; j < q->h; j++) for (int i = 0; i < q->w; i++) { int X = q->bx + i - x0, Y = q->by + j - y0; if (X >= 0 && Y >= 0 && X < c && Y < r) hud_fill(p->px, p->w, p->h, X * sq, Y * sq, X * sq + sq, Y * sq + sq, PAPER, false); }
            continue;
        }
        if (!only) {                                  /* its number, and what the sign there says */
            char t[48]; const char *s = NULL;
            for (int i = 0; i < (int)(sizeof k_name / sizeof k_name[0]); i++) if (k_name[i].area == a) s = k_name[i].name;
            snprintf(t, sizeof t, s && sq == SQ ? "%d  %s" : "%d", part_no(a), s);
            int K = sq == 4 ? 1 : 3, X = (q->bx - x0) * sq + 2;
            if (X < 2) X = 2;                         /* (stays in the picture when the area's left end is not) */
            hud_text_scaled(p->px, p->w, p->h, X, (q->by - y0) * sq - 9 * K, t, YEL, K);
        }
    }
    for (int pass = 0; pass < 3 && sq == SQ; pass++)
        for (int a = s_dim[n].first; a <= s_dim[n].last; a++) {
            const Area *q = &s_area[a]; if (only && a != only) continue;
            int ox = q->bx - x0, oy = q->by - y0; char t[12];
            if (pass == 0) for (int i = 0; i < q->ndoor; i++) {
                const char *s = bit(s_seen.door[a], i) || ml_map_reveal ? door_name(a, &q->door[i]) : NULL;
                for (int j = 0; j < i; j++) if (q->door[j].x == q->door[i].x && q->door[j].y == q->door[i].y && ml_map_reveal) s = NULL;      /* (in both lists) */
                if (s && ox + q->door[i].x >= -1 && ox + q->door[i].x <= c && oy + q->door[i].y >= 0 && oy + q->door[i].y < r) name_tag(p->px, p->w, p->h, (ox + q->door[i].x + 1) * SQ, (oy + q->door[i].y - 1) * SQ - 10 * k, s, k, WHITE, used, &nu, 80);
            }
            if (pass == 1) for (int i = 0; i < NWAY; i++) {
                if (k_way[i].from != a || s_way[i].x < 0 || !(ml_map_reveal || bit(s_seen.way, i))) continue;
                int x = ox + s_way[i].x, y = oy + s_way[i].y;
                if (x < 0 || y < 0 || x >= c || y >= r) continue;
                snprintf(t, sizeof t, "TO %d", part_no(k_way[i].to));
                name_tag(p->px, p->w, p->h, x * SQ + 8, y * SQ + (k_way[i].side == UP ? 0 : 4), t, k, CYAN, used, &nu, 80);
            }
            if (pass == 2) for (int i = 0; i < q->nhid; i++) {
                const Hidden *e = &q->hid[i]; const char *s = hidden_name(e, r <= 34);
                if (!s || e->x < 0 || !(ml_map_reveal || bit(s_seen.hid[a], i)) || ox + e->x < 0 || oy + e->y < 0 || ox + e->x >= c || oy + e->y >= r) continue;
                name_tag(p->px, p->w, p->h, (ox + e->x) * SQ + 8, (oy + e->y) * SQ + 4, s, k, YEL, used, &nu, 80);
            }
        }
    return p;
}
static void blit(int space, uint32_t *b, int bw, int bh, float dx, float dy, float dw, float dh, const uint32_t *px, int pw, int ph, uint32_t gen)
{
    if (hud_hires()) { hud_image(space, dx, dy, dw, dh, px, pw, ph, 0, 0, pw, ph, false, gen); return; }
    for (int j = 0; j < (int)dh; j++)
        for (int i = 0; i < (int)dw; i++) {
            int X = (int)dx + i, Y = (int)dy + j;
            if (X >= 0 && Y >= 0 && X < bw && Y < bh) b[(size_t)Y * bw + X] = px[(size_t)(int)(j * ph / dh) * pw + (int)(i * pw / dw)];
        }
}
static void box(int space, float x, float y, float w, float h, float t, uint32_t c)
{
    if (!hud_hires()) return;
    hud_rect(space, x, y, w, t, c); hud_rect(space, x, y + h - t, w, t, c);
    hud_rect(space, x, y, t, h, c); hud_rect(space, x + w - t, y, t, h, c);
}
/* the whole round, one pixel a block, into (x, y, w, h); a frame around the part from (px, py) on, a marker at the hero */
static float strip(int space, uint32_t *b, int bw, int bh, int which, int n, float x, float y, float w, float h, int px, int py, int pc, int pr, bool on)
{
    enum { SW = 256, SH = 180 };
    static struct { uint32_t px[SW * SH], ver, gen; int n, rev; } st[2];
    int W = s_dim[n].w, H = s_dim[n].h;
    if (W * H > SW * SH) return 0;
    if (st[which].n != n + 1 || st[which].ver != s_ver || st[which].rev != ml_map_reveal) {
        st[which].n = n + 1; st[which].ver = s_ver; st[which].rev = ml_map_reveal; st[which].gen++;
        for (int i = 0; i < W * H; i++) st[which].px[i] = PAPER;
        for (int a = s_dim[n].first; a <= s_dim[n].last; a++) {
            const Area *q = &s_area[a]; int k = look(q->set, q->pal); if (!s_set[k].px) continue;
            for (int f = 0; f < q->nfl; f++) for (int j = 0; j < q->rows; j++) for (int i = 0; i < q->fl[f].w; i++)
                if (seen_at(a, q->fl[f].c0 + i, j)) st[which].px[(q->by + j + q->fl[f].dy) * W + q->bx + i] = s_set[k].avg[blk(q, q->fl[f].c0 + i, j)];
        }
    }
    float s = w / W; if (s * H > h) s = h / H;
    float ox = x + (w - s * W) / 2;
    blit(space, b, bw, bh, ox, y, s * W, s * H, st[which].px, W, H, st[which].gen);
    box(space, ox + px * s, y + py * s, pc * s, pr * s, 1.f, CYAN);
    if (on && s_at && s_area[s_at].round == n && hud_hires()) hud_marker(space, ox + (s_hx + 0.5f) * s, y + (s_hy + 0.5f) * s, 2.f, 1.f, YEL, BLACK);
    return s * H;
}

/* ---- the page ----
   Zoom 0 = the whole round, 1 / 2 = three / one and a half screens. Arrows move the cursor, confirm / L2 / R2 zoom, X / Y = the other rounds. */
static int s_view = -1, s_cx, s_cy, s_zoom;
static bool round_ok(int n)
{
    if (ml_map_reveal || (s_at && s_area[s_at].round == n)) return true;
    for (int a = s_dim[n].first; a <= s_dim[n].last; a++) for (int i = 0; i < 14; i++) if (s_seen.line[a][i]) return true;
    return false;
}
/* the columns (tall: rows) of a round not seen yet; everything on the page counts, so at 100 % nothing is dark */
static int left_in(int n, int *all)
{
    int left = 0; *all = 0;
    for (int a = s_dim[n].first; a <= s_dim[n].last; a++) {
        const Area *q = &s_area[a];
        if (!q->nfl) continue;
        if (q->tall) for (int i = 0; i < q->rows; i++) { ++*all; left += !bit(s_seen.line[a], i); }
        else for (int f = 0; f < q->nfl; f++) for (int i = 0; i < q->fl[f].w; i++) { ++*all; left += !bit(s_seen.line[a], q->fl[f].c0 + i); }
    }
    return left;
}
static int pct(int n) { int all, left = left_in(n, &all); return qol_percent(left, all); }
static void cursor_home(void)
{
    if (s_at && s_area[s_at].round == s_view) { s_cx = s_hx; s_cy = s_hy; return; }
    const Area *q = &s_area[s_dim[s_view].first];
    s_cx = q->bx + 8; s_cy = q->by + 5;
}
static int zooms(void) { return s_dim[s_view].h > 34 || s_dim[s_view].w > 60 ? 2 : 1; }
static void map_key(int key)
{
    if (s_view < 0) return;
    if (key == HUD_KEY_PREV || key == HUD_KEY_NEXT) {
        int d = key == HUD_KEY_NEXT ? 1 : NROUND - 1;
        for (int i = 1; i <= NROUND; i++) if (round_ok((s_view + d * i) % NROUND)) { s_view = (s_view + d * i) % NROUND; break; }
        s_zoom = 0; cursor_home();
        return;
    }
    int most = zooms();
    if (key == HUD_KEY_SELECT) s_zoom = s_zoom < most ? s_zoom + 1 : 0;
    else if (key == HUD_KEY_ZOOM_IN) { if (s_zoom < most) s_zoom++; }
    else if (key == HUD_KEY_ZOOM_OUT) { if (s_zoom) s_zoom--; }
    else {
        int st = s_zoom == most ? 2 : 6, mx = s_dim[s_view].w - 1, my = s_dim[s_view].h - 1;
        if (key == HUD_KEY_LEFT) s_cx -= st; else if (key == HUD_KEY_RIGHT) s_cx += st;
        else if (key == HUD_KEY_UP) s_cy -= st; else if (key == HUD_KEY_DOWN) s_cy += st;
        s_cx = s_cx < 0 ? 0 : s_cx > mx ? mx : s_cx; s_cy = s_cy < 0 ? 0 : s_cy > my ? my : s_cy;
    }
}
static int map_back(void) { if (!s_zoom) return 0; s_zoom--; return 1; }
void ml_map_hud_closed(void) { s_view = -1; s_zoom = 0; if (s_dirty) seen_save(); }
static int fit(int at, int n, int most) { int v = at - n / 2; if (v > most - n) v = most - n; return v < 0 ? 0 : v; }
static void map_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    if (!s_rom) { hud_text(fb, w, h, x0 + 4, y0, "NO MAP", GREY); return; }
    if (s_view < 0) { const char *e = getenv("ML_MAP_AT"); int a = s_at ? s_at : s_last; s_view = e ? (atoi(e) - 1) % NROUND : a ? s_area[a].round : 0; if (s_view < 0) s_view = 0; cursor_home(); }
    {   static int sent; const char *k = getenv("ML_MAP_KEYS");      /* test: keys for this page (L R U D A X Y) */
        if (k && !sent) { sent = 1; for (; *k; k++) map_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT : *k == 'U' ? HUD_KEY_UP :
                *k == 'D' ? HUD_KEY_DOWN : *k == 'A' ? HUD_KEY_SELECT : *k == 'X' ? HUD_KEY_PREV : *k == 'Y' ? HUD_KEY_NEXT : -1); } }
    int n = s_view, ly = y1 - 9;
    char t[64];
    snprintf(t, sizeof t, n == CASTLE ? "ROUND %d  THE CASTLE" : "ROUND %d", n + 1);
    hud_text(fb, w, h, x0 + 4, y0, t, CYAN);
    int all, left = left_in(n, &all);
    qol_explored(t, sizeof t, left, all, NULL, (x1 - x0 - 8) / 6 - (int)strlen(t) - 2);
    hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    if (!hud_preview()) hud_text(fb, w, h, x0 + 4, ly, "ARROWS MOVE  A ZOOM  X/Y OTHER ROUNDS", GREY);
    float bx = (float)x0 + 4, by = (float)y0 + 11, bw = (float)(x1 - x0 - 8), bh = (float)(ly - 2 - by);
    static unsigned blink; blink++;
    bool on = blink / 18 % 2 == 0;
    int rows = s_dim[n].h, c = s_dim[n].w, sx = 0, sy = 0; float sh = 0, ph = bh;
    if (s_zoom) {                                     /* a part, and the whole round as a small picture below it */
        rows = s_zoom < zooms() ? 33 : 16;
        if (rows > s_dim[n].h) rows = s_dim[n].h;
        sh = (float)s_dim[n].h * bw / s_dim[n].w; if (sh > 44) sh = 44;
        ph = bh - sh - 6; c = (int)(bw * rows / ph);
        if (c > s_dim[n].w) c = s_dim[n].w;
        sx = fit(s_cx, c, s_dim[n].w); sy = fit(s_cy, rows, s_dim[n].h);
    }
    float cs = ph / rows; if (cs * c > bw) cs = bw / c;
    float pw = c * cs, ox = bx + (bw - pw) / 2, oy = by + (ph - rows * cs) / 2;
    const Part *p = part(0, n, sx, sy, c, rows, 0);
    if (!p) return;
    {   static int sent; const char *f = getenv("ML_MAP_DUMP");      /* test: the picture as it is */
        if (f && !sent) { sent = 1; FILE *o = fopen(f, "wb"); if (o) { fprintf(o, "%d %d %d %d %d\n", p->w, p->h, sx, sy, p->sq); fwrite(p->px, 4, (size_t)p->w * p->h, o); fclose(o); } } }
    hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + pw) + 1, (int)(oy + rows * cs) + 1, BLACK, false);
    blit(HUD_SPACE_GAME, fb, w, h, ox, oy, pw, rows * cs, p->px, p->w, p->h, p->gen);
    if (!hud_preview()) box(HUD_SPACE_GAME, ox + (s_cx - sx) * cs - 1, oy + (s_cy - sy) * cs - 1, cs + 2, cs + 2, 1.f, CYAN);
    int hx = s_hx - sx, hy = s_hy - sy;
    if (s_at && s_area[s_at].round == n && on && hud_hires() && hx >= 0 && hy >= 0 && hx < c && hy < rows)
        hud_marker(HUD_SPACE_GAME, ox + (hx + 0.5f) * cs, oy + (hy + 0.5f) * cs, cs * 0.35f < 2.f ? 2.f : cs * 0.35f, 1.f, YEL, BLACK);
    if (s_zoom) strip(HUD_SPACE_GAME, fb, w, h, 0, n, bx, by + ph + 5, bw, sh, sx, sy, c, rows, on);
}

/* ---- side panel ---- */
#define PBG 0xFF0A1020u
static void label(uint32_t *b, int w, int h, int x, int y, const char *t, const char *v)
{
    hud_text(b, w, h, x, y, t, GREY); hud_text(b, w, h, x + 6 * (int)strlen(t) + 6, y, v, WHITE);
}
static int values_box(uint32_t *b, int w, int h, int y)
{
    static const char *const what[4] = { "SWORD", "SHIELD", "ARMOR", "BOOTS" }, *const magic[4] = { "BOMB", "TORNADO", "FIRE BALL", "THUNDER" };
    static const char *const thing[6] = { "", "SCROLL TO CATHERINE", "CHARM OF STAR", "HERO'S EMBLEM", "RUBY", "BELL" };
    static const uint16_t gear[4] = { 0xC1A2, 0xC1A1, 0xC1A0, 0xC19F };
    char t[40]; unsigned life = sms_read8(0xC0BC), top = sms_read8(0xC0BD), n[4] = { 0 }; int next = 0;
    qol_box(b, w, h, 8, y, w - 8, y + 137);
    snprintf(t, sizeof t, "ROUND %u", sms_read8(0xC094)); hud_text_scaled(b, w, h, 16, y + 6, t, CYAN, 2);
    bool low = life < 5;                              /* the game beeps, too */
    static const char *const q[4] = { "", " 1/4", " 1/2", " 3/4" };
    snprintf(t, sizeof t, "%u%s OF %u%s", life / 4, q[life & 3], top, low ? " !" : "");
    hud_text(b, w, h, 16, y + 28, "HEARTS", GREY); hud_text(b, w, h, 58, y + 28, t, low ? 0xFFFF8060u : WHITE);
    unsigned au = sms_read8(0xC0BA) << 8 | sms_read8(0xC0B9);
    snprintf(t, sizeof t, "%X", au); label(b, w, h, 158, y + 28, "GOLD", t);
    unsigned left = (3u - (sms_read8(0xC199) & 3)) * 768u + sms_read16(0xC19B);       /* one step a picture */
    snprintf(t, sizeof t, "%u SECONDS", left / 60); hud_text(b, w, h, 16, y + 39, "TIME", GREY); hud_text(b, w, h, 58, y + 39, t, left < 600 ? 0xFFFF8060u : WHITE);
    for (int i = 0; i < 4; i++) { hud_text(b, w, h, 16, y + 54 + 11 * i, what[i], GREY); hud_text(b, w, h, 58, y + 54 + 11 * i, ml_gear(i, sms_read8(gear[i])), WHITE); }
    for (int a = 0xCF00; a < 0xCF80; a += 2) { int k = sms_read8((uint16_t)a); if (k >= 1 && k <= 4) { n[k - 1] += sms_read8((uint16_t)(a + 1)); if (!next) next = k; } }
    for (int i = 0; i < 4; i++) {                     /* the one he uses next has an arrow */
        static const int px[4] = { 16, 78, 16, 78 };
        snprintf(t, sizeof t, "%u%s", n[i], next == i + 1 ? " <" : ""); label(b, w, h, px[i] + (i & 1 ? 26 : 0), y + 102 + 11 * (i / 2), magic[i], t);
    }
    int x = 16; const char *s = NULL;
    if (sms_read8(0xC1BF) || ml_key_i) { hud_text(b, w, h, x, y + 125, "KEY", YEL); x += 26; }          /* (INFINITE KEYS: always) */
    if (sms_read8(0xC1AB)) { hud_text(b, w, h, x, y + 125, "POTION", YEL); x += 44; }
    if (sms_read8(0xC201) == 1) s = "LETTER TO BETTY";
    if (sms_read8(0xC1BE)) s = "FLUTE";
    if (sms_read8(0xC1EC) >= 1 && sms_read8(0xC1EC) <= 5) s = thing[sms_read8(0xC1EC)];
    if (s) hud_text(b, w, h, x, y + 125, s, WHITE);
    static const struct { uint16_t a; const char *t; } use[3] = { { 0xC1A3, "GAUNTLET" }, { 0xC1A5, "HELMET" }, { 0xC1A7, "WINGS" } };
    for (int i = 0; i < 3; i++) if (sms_read8(use[i].a)) { snprintf(t, sizeof t, "%u", sms_read8((uint16_t)(use[i].a + 1))); label(b, w, h, 176, y + 54 + 11 * i, use[i].t, t); }
    return 137;
}
void ml_map_panel(uint32_t *b, int w, int h)
{
    static unsigned blink; blink++;
    for (int i = 0; i < w * h; i++) b[i] = PBG;
    if (!s_rom || !s_last || sms_read8(0xC090) != 1) {                                /* title, demo */
        qol_box(b, w, h, 8, 8, w - 8, h - 8);
        if (hud_logo(NULL, NULL)) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 24.f, (float)(h / 2 - 70), (float)(w - 48), 120.f, true);
        else {
            hud_text_scaled(b, w, h, (w - 10 * 12) / 2, h / 2 - 30, "WONDER BOY", CYAN, 2);
            hud_text(b, w, h, (w - 15 * 6) / 2, h / 2, "IN MONSTER LAND", GREY);
        }
        return;
    }
    bool logo = hud_logo(NULL, NULL) != NULL, on = (blink / 20) % 3 != 0; int y = 8, lh = logo ? 56 : 28, a = s_at ? s_at : s_last, n = s_area[a].round;
    const Area *q = &s_area[a];
    qol_box(b, w, h, 8, y, w - 8, y + lh);
    if (logo) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 16.f, (float)y + 5, (float)(w - 32), 46.f, true);
    else hud_text_scaled(b, w, h, (w - 18 * 12) / 2, y + 7, "MONSTER LAND", CYAN, 2);
    y += lh + 8;
    y += values_box(b, w, h, y) + 8;

    enum { CS = 14 };                                 /* 16 blocks wide of the area he is in, up to 16 high */
    int c = q->w < 16 ? q->w : 16, r = q->h < 16 ? q->h : 16; char t[24];
    int x0 = q->bx + fit(s_hx - q->bx, c, q->w), y0 = q->by + fit(s_hy - q->by, r, q->h), ph = r * CS;
    qol_box(b, w, h, 8, y, w - 8, h - 8);
    snprintf(t, sizeof t, "PART %d OF %d", part_no(a), parts(n)); hud_text(b, w, h, 16, y + 8, t, CYAN);
    snprintf(t, sizeof t, "%d%%", pct(n)); hud_text(b, w, h, w - 16 - 6 * (int)strlen(t), y + 8, t, GREY);
    const Part *p = part(1, n, x0, y0, c, r, a);
    if (!p) return;
    int mx = (w - c * CS) / 2, my = y + 21;
    blit(HUD_SPACE_PANEL, b, w, h, (float)mx, (float)my, (float)(c * CS), (float)ph, p->px, p->w, p->h, p->gen);
    if (on && s_at && hud_hires()) hud_marker(HUD_SPACE_PANEL, mx + (s_hx - x0 + 0.5f) * CS, my + (s_hy - y0 + 0.5f) * CS, 5.f, 1.f, YEL, BLACK);
    strip(HUD_SPACE_PANEL, b, w, h, 1, n, 16.f, (float)(my + ph + 6), (float)(w - 32), (float)(h - 16 - my - ph - 8), x0, y0, c, r, on);
}

void ml_map_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    seen_load();
    hud_add_map_page("MAP", map_draw, map_key, map_back);
}
