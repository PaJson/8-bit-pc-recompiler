/*
 * mw5_map.c - Wonder Boy in Monster World maps: the menu's MAP page and the side panel (details in Docs/notes/monster-world.md "Rooms", "MAP page").
 *
 * The world is 70 rooms that join at their edges or by doors. One page a region (k_region): its rooms stand where they join, so the pyramid
 * is one picture and the tower climbs to the castle; every room has a number, and a way out that does not simply go on says where it leads.
 * Record of a room: bank 21 $9CDB + 16 n: bank of the level, bank of the tiles, ..., attributes, blocks (8 bytes: 4 name table words),
 * screens (16 x 10 blocks; an address below $100 = one block everywhere), width, height (0 = two rows of screens, only the lower one is seen),
 * 16 colors + packed tiles ($052B; from tile $40). Doors: bank 5 $9D6B. Where he comes in: bank 22 $A0C4. Chests: bank 22 $8D5E, bank 8 $A04E.
 * Now: room $C600, hero $C304 - $C307 (y, screen, x, screen), camera $C610 - $C613 (x screen, x, y screen, y).
 * "Seen" = what was on the screen, in cells of 4 x 5 blocks, and the doors gone through. The world is the same in every game, so the map belongs to
 * the player, not to one password: "<save>.mw5map".
 * Test env: MW5_MAP_LOG=1, MW5_MAP_KEYS (keys for the page), MW5_MAP_DUMP=<file> (the page's picture as raw ARGB), MW5_MAP_AT=<page>.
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
#include "z80_ops.h"

extern uint8_t *glue_rom_image(size_t *size);
extern const char *mw5_gear(int what, int i);        /* mw5_pass.c: names of sword, armor, shield, boots */

#define SQ    16
#define WHITE 0xFFFFFFFFu
#define GREY  0xFF8C96AAu
#define CYAN  0xFF60D0FFu
#define YEL   0xFFFFE040u
#define BLACK 0xFF000000u
#define FOG   0xFF161A24u                            /* not seen */
#define PAPER 0xFF0A0D14u                            /* between the rooms */
#define NROOM 0x46
#define GAP   3                                      /* rows above a room: its number stands there */

int mw5_map_reveal;                                  /* option MAP REVEAL: 0 what was seen, 1 the whole map */

/* ---- the regions; x, y = where the room's first block (column 0, row 0) would be, in blocks; c0, n, r0, rows = the part that stands there (n = 0:
   all columns, rows = 0: what one can get to). Rooms of 16 screens take two rows ---- */
static const char *const k_region[] = { "ALSEDO", "PURAPRIL", "LILYPAD", "MAUGHAM DESERT", "THE PYRAMID", "BEGONIA", "THE SEA", "CHILDAM", "NIGHTMARE CASTLE" };
#define NREG ((int)(sizeof k_region / sizeof k_region[0]))
#define PYRAMID 4
#define SEA 6
static const struct { uint8_t reg, room; int16_t x, y; uint8_t c0, n, r0, rows; } k_at[] = {      /* in the order of their numbers */
    { 0, 0x00, 0, -7, 0, 0, 0, 0 }, { 0, 0x1B, 16, -7, 0, 0, 0, 0 }, { 0, 0x1C, 64, -7, 0, 0, 0, 0 }, { 0, 0x01, 0, 6, 0, 0, 0, 0 }, { 0, 0x0B, 0, 19, 0, 0, 0, 0 },
    { 0, 0x02, 64, 19, 0, 0, 0, 0 }, { 0, 0x0C, 72, 32, 0, 0, 0, 0 }, { 0, 0x04, 0, 31, 0, 0, 0, 0 }, { 0, 0x29, 96, 44, 0, 0, 0, 0 }, { 0, 0x31, 72, 45, 0, 0, 0, 0 },
    { 1, 0x0D, 0, 6, 0, 0, 0, 0 }, { 1, 0x26, 64, 6, 0, 0, 0, 0 }, { 1, 0x23, 32, -7, 0, 0, 0, 0 }, { 1, 0x24, 96, -7, 0, 0, 0, 0 }, { 1, 0x03, 0, -7, 0, 0, 0, 0 },
    { 2, 0x08, 0, -7, 0, 128, 0, 0 }, { 2, 0x08, -128, 6, 128, 128, 0, 0 }, { 2, 0x09, 0, 19, 0, 128, 0, 0 }, { 2, 0x09, -128, 32, 128, 128, 0, 0 }, { 2, 0x07, 16, 45, 0, 0, 0, 0 },
    { 2, 0x37, 64, 45, 0, 0, 0, 0 }, { 2, 0x39, 0, 75, 0, 0, 0, 0 }, { 2, 0x38, 64, 85, 0, 0, 0, 0 }, { 2, 0x30, 150, 85, 0, 0, 0, 0 },
    { 3, 0x06, 0, -7, 0, 0, 0, 0 }, { 3, 0x1D, 0, 6, 0, 0, 0, 0 }, { 3, 0x1E, 112, 6, 0, 0, 0, 0 }, { 3, 0x1F, 47, 19, 0, 0, 0, 0 }, { 3, 0x20, 128, 19, 0, 0, 0, 0 }, { 3, 0x21, 20, 19, 0, 0, 0, 0 },
    { 4, 0x43, 0, 63, 0, 0, 0, 0 }, { 4, 0x42, 0, 53, 0, 0, 0, 0 }, { 4, 0x41, 0, 23, 0, 0, 0, 0 }, { 4, 0x40, 32, 3, 0, 0, 0, 0 }, { 4, 0x05, 32, -7, 0, 0, 0, 0 }, { 4, 0x2D, 96, -7, 0, 0, 0, 0 },
    { 5, 0x0F, 0, 64, 0, 0, 12, 28 }, { 5, 0x0E, 0, 23, 0, 104, 28, 22 }, { 5, 0x0E, -104, 10, 104, 104, 16, 22 }, { 5, 0x10, 0, -7, 0, 0, 0, 0 }, { 5, 0x3E, 40, -7, 0, 0, 0, 0 }, { 5, 0x3F, 64, -7, 0, 0, 0, 0 },
    { 6, 0x0A, 0, -6, 0, 0, 0, 0 }, { 6, 0x3B, 32, -6, 0, 0, 0, 0 }, { 6, 0x3C, 96, -6, 0, 0, 0, 0 }, { 6, 0x3D, 0, 16, 0, 0, 0, 0 }, { 6, 0x22, 0, 29, 0, 0, 0, 0 }, { 6, 0x25, 0, 39, 0, 0, 0, 0 }, { 6, 0x44, 128, 49, 0, 0, 0, 0 },
    { 7, 0x11, 0, -7, 0, 128, 0, 0 }, { 7, 0x11, -128, 6, 128, 128, 0, 0 }, { 7, 0x12, 0, 19, 0, 0, 0, 0 }, { 7, 0x13, 64, 19, 0, 0, 0, 0 }, { 7, 0x2A, 0, 32, 0, 0, 0, 0 }, { 7, 0x2B, 64, 32, 0, 0, 0, 0 }, { 7, 0x2C, 112, 32, 0, 0, 0, 0 },
    { 8, 0x32, 0, 102, 0, 0, 0, 0 }, { 8, 0x33, 96, 92, 0, 0, 0, 0 }, { 8, 0x34, 64, 72, 0, 0, 0, 0 }, { 8, 0x35, 64, 32, 0, 0, 0, 0 }, { 8, 0x36, 144, -8, 0, 0, 0, 0 }, { 8, 0x2E, 208, 18, 0, 0, 0, 0 }, { 8, 0x27, 176, -8, 0, 0, 0, 0 },
    { 8, 0x28, 184, 2, 0, 0, 0, 0 }, { 8, 0x3A, 176, 37, 0, 0, 0, 0 }, { 8, 0x2F, 208, 4, 0, 0, 0, 0 } };
#define NAT ((int)(sizeof k_at / sizeof k_at[0]))
/* all names, the regions' too, as the game's signs and people say them (texts 6-12, 53, 72, 95, 115, 125, 130 "NIGHTMEAR CASTLE", 145, 148) */
static const struct { uint8_t room; const char *name; } k_name[] = {
    { 0x0B, "THE FAIRY VILLAGE" }, { 0x0C, "QUEEN ELEANORA" }, { 0x04, "THE CAVE" }, { 0x0D, "THE AQUA CAPITAL" }, { 0x23, "PURAPRIL CASTLE" }, { 0x24, "PRINCESS SHIELA" },
    { 0x03, "THE BELL TOWER" }, { 0x09, "THE DWARF VILLAGE" }, { 0x07, "THE SHRINE" }, { 0x10, "THE DRAGON VILLAGE" }, { 0x3E, "THE ELDER DRAGON" }, { 0x3F, "THE BLACKSMITH" },
    { 0x0A, "THE UNDERGROUND WATERWAY" }, { 0x44, "POSEIDON" }, { 0x11, "THE ICE WORLD" }, { 0x13, "THE DARKWORLD VILLAGE" }, { 0x2B, "THE ICE CAPITAL" } };
/* doors to another place of the same room: pairs of row, column ($C60E: $1751, $176D, $1777, $177D) */
static const struct { uint8_t room, row, col; } k_pair[] = {
    { 0x04, 14, 28 }, { 0x04, 16, 34 }, { 0x04, 19, 60 }, { 0x04, 24, 60 }, { 0x04, 26, 21 }, { 0x04, 26, 13 }, { 0x35, 16, 86 }, { 0x35, 18, 96 }, { 0x35, 18, 98 }, { 0x35, 13, 98 },
    { 0x39, 12, 2 }, { 0x39, 36, 2 }, { 0x22, 15, 115 }, { 0x22, 15, 122 } };

typedef struct { int16_t x, y; uint8_t num; } Chest;                                  /* x, y = blocks in the room */
typedef struct {
    int8_t reg; uint8_t no, w, h, r0, rows, set, nchest; int16_t cols; uint16_t map; uint8_t bank; int first;            /* first = its first byte in Seen.cell */
    uint8_t *reach;                                  /* one bit a cell like Seen.cell: what counts for EXPLORED */
    Chest chest[4];
} Room;
static Room s_room[NROOM];
static struct { int x, y, w, h, c, r; } s_seg[NAT];  /* the parts in the region's picture: place, size, first column and row of the room */
#define NDOOR 189
static struct { uint8_t from, xs, col, ys, num, to, side; bool plain; int16_t x, y; } s_door[NDOOR]; static int s_ndoor;      /* plain = the next room stands right there */
static struct { int w, h; } s_dim[sizeof k_region / sizeof k_region[0]];
#define NCELL 800                                    /* a byte a screen: 743 in all rooms */
typedef struct { uint8_t cell[NCELL], door[24]; } Seen;
static Seen s_seen; static uint32_t s_ver = 1; static bool s_dirty;

/* ---- the ROM ---- */
static const uint8_t *s_rom; static size_t s_rom_n;
static uint8_t rb(int bank, int a) { size_t o = (size_t)bank * 0x4000 + (a & 0x3FFF); return o < s_rom_n ? s_rom[o] : 0; }
static int rw(int bank, int a) { return rb(bank, a) | rb(bank, a + 1) << 8; }
static uint32_t rgb(uint8_t v) { return BLACK | (uint32_t)((v & 3) * 85) << 16 | (uint32_t)((v >> 2 & 3) * 85) << 8 | (uint32_t)((v >> 4 & 3) * 85); }
static uint8_t blk(const Room *q, int c, int r)
{
    int s = rw(q->bank, q->map + 2 * (r / 10 * q->w + c / 16));
    return (uint8_t)(s < 0x100 ? s : rb(q->bank, s + 16 * (r % 10) + c % 16));
}
#define NSET 40
static struct { int lb, bl, tb, pal; uint32_t *px, avg[256]; } s_set[NSET]; static int s_nset;                /* 256 blocks of 16 x 16 */
static int look(int lb, int bl, int tb, int pal)      /* the blocks of a room with its tiles and colors */
{
    int k = 0; while (k < s_nset && (s_set[k].lb != lb || s_set[k].bl != bl || s_set[k].tb != tb || s_set[k].pal != pal)) k++;
    if (k < s_nset || k == NSET) return k < NSET ? k : 0;
    s_set[k].lb = lb; s_set[k].bl = bl; s_set[k].tb = tb; s_set[k].pal = pal; s_nset++;
    uint32_t *px = calloc(256 * SQ * SQ, 4), col[32]; static uint8_t v[0x4000];
    if (!px) return k;
    memset(v, 0, sizeof v);
    for (int i = 0; i < 0x800; i++) v[i] = rb(2, 0x821F + i);
    for (int i = 0; i < 0x200; i++) v[0x1E00 + i] = rb(2, 0x8A1F + i);
    for (int p = 0, a = pal + 16; p < 4; p++)         /* four planes, one after the other: n + a byte = n times, 256 - n = n bytes as they are, 0 = end */
        for (int e = 0x800 + p, c; (c = rb(tb, a++)) != 0; )
            for (int n = c < 0x80 ? c : 256 - c, i = 0; i < n; i++, e += 4) { if (e < 0x4000) v[e] = rb(tb, a); if (c >= 0x80 || i == n - 1) a++; }
    for (int i = 0; i < 16; i++) { col[i] = rgb(rb(tb, pal + i)); col[16 + i] = rgb(rb(22, 0xA296 + i)); }
    for (int b = 0; b < 256; b++) {
        unsigned r = 0, g = 0, l = 0;
        for (int i = 0; i < SQ * SQ; i++) {
            int x = i % SQ, y = i / SQ, w = rw(lb, bl + 8 * b + 2 * ((y >> 3) * 2 + (x >> 3))), X = x & 7, Y = y & 7, c = 0;
            if (w & 0x200) X = 7 - X;
            if (w & 0x400) Y = 7 - Y;
            const uint8_t *t = v + (w & 0x1FF) * 32 + Y * 4;
            for (int q = 0; q < 4; q++) c |= (t[q] >> (7 - X) & 1) << q;
            uint32_t p = col[c + (w & 0x800 ? 16 : 0)]; px[b * SQ * SQ + i] = p; r += p >> 16 & 255; g += p >> 8 & 255; l += p & 255;
        }
        s_set[k].avg[b] = BLACK | (r / 256) << 16 | (g / 256) << 8 | l / 256;
    }
    s_set[k].px = px;
    return k;
}
static int cell_of(const Room *q, int c, int r) { return (q->first + r / 10 * q->w + c / 16) * 8 + r % 10 / 5 * 4 + c % 16 / 4; }
static bool bit(const uint8_t *m, int i) { return m[i >> 3] >> (i & 7) & 1; }
/* where block c, r of a room is in its region's picture; the part it stands in, -1 = the room is on no page */
static int seg_of(int room, int c, int r, int *X, int *Y)
{
    int k = -1;
    for (int i = 0; i < NAT; i++) if (k_at[i].room == room && (k < 0 || c >= s_seg[i].c)) k = i;
    if (k >= 0) { *X = k_at[k].x + c; *Y = k_at[k].y + r; }
    return k;
}
static unsigned mark(uint8_t *m, int i) { if (bit(m, i)) return 0; m[i >> 3] |= (uint8_t)(1u << (i & 7)); return 1; }
static void place_of(int room, int side, int *c, int *r) { int p = rw(22, 0xA0C4 + 2 * room) + 4 * side; *c = rw(22, p + 2) >> 4; *r = rb(22, p + 1) * 10 + (rb(22, p) >> 4); }

/* The part of a room he can get to, from every entrance and door through everything that is not solid. EXPLORED counts of it what he is sure to see:
   the camera never goes above row 10, and in a room higher than two screens it only follows him (its top is 2 to 8 rows above his), so there a cell
   counts beside a spot where he stands, climbs or swims, not the open sky far above him (a jump lifts him two blocks) */
static void flood(Room *q, int n, int attr)
{
    int W = 16 * q->w, H = 10 * q->h, top = 0, lo = H, hi = 0; static int st[8000]; bool sea = false; uint8_t *been = calloc((size_t)W * H, 1);
    q->reach = calloc((size_t)q->w * q->h, 1);
    if (!been || !q->reach) { free(been); return; }
    #define AT(c, r) rb(q->bank, attr + blk(q, c, r))
    #define PUSH(c, r) do { int C = (c), R = (r); if (C >= 0 && R >= q->r0 && C < W && R < H && !been[R * W + C] && (AT(C, R) & 15) != 1 && top < 8000) { been[R * W + C] = 1; st[top++] = R * W + C; } } while (0)
    for (int i = 0; i < s_ndoor; i++) if (s_door[i].to == n) { int c, r; place_of(n, s_door[i].side, &c, &r); PUSH(c < W ? c : W - 1, r < H ? r : H - 1); }
    for (int r = q->r0; r < H; r++) for (int c = 0; c < W; c++) { int a = AT(c, r) >> 4; if (a == 1 || a == 2 || a == 5) PUSH(c, r); }
    while (top) {
        int at = st[--top], c = at % W, r = at / W; if (r < lo) lo = r; if (r > hi) hi = r;
        PUSH(c + 1, r); PUSH(c - 1, r); PUSH(c, r + 1); PUSH(c, r - 1);
    }
    for (int i = 0; i < NAT; i++) sea |= k_at[i].room == n && k_at[i].reg == SEA;
    for (int y = 0; y < 2 * q->h; y++) for (int x = 0; x < 4 * q->w; x++) {
        bool in = false, spot = q->h == 2;
        for (int i = 0; i < 20; i++) in |= been[(5 * y + i / 4) * W + 4 * x + i % 4];
        for (int r = 5 * y + 1; r <= 5 * y + 4 && in && !spot; r++) for (int c = 4 * x - 4; c <= 4 * x + 8; c++)
            if (c >= 0 && c < W && been[r * W + c]) { int under = r + 1 < H ? AT(c, r + 1) & 15 : 0; spot |= sea || (AT(c, r) & 15) == 8 || (under >= 1 && under <= 8); }
        static const struct { uint8_t room, x, y; } k_never[] = { { 0x10, 7, 2 }, { 0x24, 7, 2 }, { 0x24, 7, 3 }, { 0x32, 0, 3 } };        /* behind a wall he cannot pass, on one he cannot climb */
        for (int i = 0; i < (int)(sizeof k_never / sizeof k_never[0]); i++) in &= k_never[i].room != n || k_never[i].x != x || k_never[i].y != y;
        if (in && spot) { int i = cell_of(q, 4 * x, 5 * y) - q->first * 8; q->reach[i >> 3] |= (uint8_t)(1u << (i & 7)); }
    }
    #undef PUSH
    #undef AT
    free(been);
    if (lo > hi) return;
    lo = lo > q->r0 ? lo - 1 : lo; hi = hi + 2 < H ? hi + 2 : H - 1;                   /* with its ceiling and floor */
    q->r0 = (uint8_t)lo; q->rows = (uint8_t)(hi - lo + 1);
}
static void read_rom(void)
{
    for (int a = 0x9D6B; rb(5, a) != 0xFF && s_ndoor < NDOOR; a += 7, s_ndoor++) {
        uint8_t *d = &s_door[s_ndoor].from; for (int i = 0; i < 7; i++) d[i] = rb(5, a + i);
    }
    for (int n = 0, first = 0; n < NROOM; n++) {
        Room *q = &s_room[n]; int a = 0x9CDB + 16 * n;
        q->reg = -1; q->bank = rb(21, a); q->map = (uint16_t)rw(21, a + 8); q->w = rb(21, a + 10); q->h = rb(21, a + 11);
        q->r0 = 10; if (!q->h) q->h = 2;
        q->rows = (uint8_t)(10 * q->h - q->r0); q->cols = (int16_t)(16 * q->w); q->first = first; first += q->w * q->h;
        if (first > NCELL) { q->first = q->w = q->h = q->cols = 0; continue; }             /* (never: the ROM is checked) */
        flood(q, n, rw(21, a + 4));
        for (int p = rw(22, 0x8D5E + 2 * n), i = rb(22, p++); i > 0; i--, p += 10) if (rb(22, p + 4) == 0x1D && q->nchest < 4) {
            Chest *c = &q->chest[q->nchest++]; c->x = (int16_t)((16 * rb(22, p) + rb(22, p + 2)) / 16); c->y = (int16_t)((rb(22, p + 1) >> 4) * 10 + (rb(22, p + 1) & 15) + rb(22, p + 3) / 16); c->num = rb(22, p + 9); }
    }
    for (int i = 0, no = 0; i < NAT; i++) {
        Room *q = &s_room[k_at[i].room]; int a = 0x9CDB + 16 * k_at[i].room; no = !i || k_at[i].reg != k_at[i - 1].reg ? 1 : no + (k_at[i].room != k_at[i - 1].room);
        q->reg = (int8_t)k_at[i].reg; q->no = (uint8_t)no;
        q->set = (uint8_t)look(q->bank, rw(21, a + 6), rb(21, a + 1), rw(21, a + 12));
        s_seg[i].c = k_at[i].c0; s_seg[i].w = k_at[i].n ? k_at[i].n : q->cols; s_seg[i].r = k_at[i].rows ? k_at[i].r0 : q->r0; s_seg[i].h = k_at[i].rows ? k_at[i].rows : q->rows;
        s_seg[i].x = k_at[i].x + s_seg[i].c; s_seg[i].y = k_at[i].y + s_seg[i].r;
        if (s_seg[i].x + s_seg[i].w > s_dim[q->reg].w) s_dim[q->reg].w = s_seg[i].x + s_seg[i].w;
        if (s_seg[i].y + s_seg[i].h > s_dim[q->reg].h) s_dim[q->reg].h = s_seg[i].y + s_seg[i].h;
    }
    for (int i = 0; i < s_ndoor; i++) {               /* where each door is, in blocks of its room */
        const Room *q = &s_room[s_door[i].from], *t = &s_room[s_door[i].to]; int xs = s_door[i].xs, ys = s_door[i].ys, attr = rw(21, 0x9CDB + 16 * s_door[i].from + 4), tc, tr;
        int c = 16 * xs + s_door[i].col + 1, r = 10 * ys + 5; bool edge = xs == 0xFF || xs == q->w || xs == 0x80 || !ys || ys >= q->h;
        place_of(s_door[i].to, s_door[i].side, &tc, &tr);
        if (xs == 0xFF) c = 0; else if (xs == q->w) c = q->cols - 1; else if (xs == 0x80) c = q->cols / 2;
        if (!ys) r = q->r0; else if (ys >= q->h) r = 10 * q->h - 1;
        else if (edge) {                              /* out to the side: where one comes in on that side (a slope can take two screens) */
            for (int j = 0, best = 99; j < s_ndoor; j++) if (s_door[j].to == s_door[i].from) { int pc, pr; place_of(s_door[i].from, s_door[j].side, &pc, &pr); if (abs(pc - c) < 3 && abs(pr - 10 * ys - 5) < best && abs(pr - 10 * ys - 5) < 16) { best = abs(pr - 10 * ys - 5); r = pr; } }
        } else for (int y = 10 * ys - 2; y < 10 * ys + 10; y++) for (int x = c - 2; x <= c; x++) {
            int at = x >= 0 && x < q->cols && y < 10 * q->h ? rb(q->bank, attr + blk(q, x, y)) : 0;
            if (at == 0x20 || at == 0x21 || at == 0x50) { c = x; r = y; x = c + 1; y = 999; }
        }
        s_door[i].x = (int16_t)c; s_door[i].y = (int16_t)r;
        int X, Y, tX, tY;
        if (xs == 0x80) tc = c < t->cols ? c : t->cols - 1;                            /* (over the whole width: up out of the water, down into it) */
        s_door[i].plain = edge && q->reg == t->reg && seg_of(s_door[i].from, c, r, &X, &Y) >= 0 && seg_of(s_door[i].to, tc, tr, &tX, &tY) >= 0 && abs(X - tX) < 6 && abs(Y - tY) < 8;
    }
}

/* ---- the file ---- */
static void seen_save(void)
{
    char p[1100]; qol_save_file(p, sizeof p, ".mw5map");
    s_dirty = false;
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "wb"); if (!f) return;
    fwrite("MW51", 1, 4, f); fwrite(&s_seen, 1, sizeof s_seen, f);                   /* (bytes only) */
    safe_fclose(f, p);
}
static void seen_load(void)
{
    char p[1100], m[4]; static Seen s; qol_save_file(p, sizeof p, ".mw5map");
    FILE *f = p[0] ? fopen(p, "rb") : NULL; if (!f) return;
    if (fread(m, 1, 4, f) == 4 && !memcmp(m, "MW51", 4) && fread(&s, 1, sizeof s, f) == sizeof s) { s_seen = s; s_ver++; }
    fclose(f);
}

/* ---- every frame: what the hero sees ---- */
static bool mlog(void) { static int on = -1; if (on < 0) on = getenv("MW5_MAP_LOG") != NULL; return on; }
static int pct(int n), left_in(int n, int *all);
static int s_at = -1, s_hx, s_hy, s_part_of;         /* the room he is in (in a house: the one its door is in), -1 = not playing; his block in the region's picture, the part */
static int s_last = -1;                              /* the last room (the panel keeps showing it) */
/* [insn_hooks] $A343 (bank 5): he goes through a door; HL = its byte 5, the new room */
int mw5_map_door(void)
{
    int i = ((g_z80.h << 8 | g_z80.l) - 5 - 0x9D6B) / 7;
    if (!s_rom || i < 0 || i >= s_ndoor || sms_read8(0xC0DC)) return 0;                /* (the demo) */
    if (mark(s_seen.door, i)) { s_ver++; s_dirty = true; }
    if (mlog()) fprintf(stderr, "[mw5_map] room %02X -> %02X: door %d\n", sms_read8(0xC600), g_z80.b, i);
    return 0;
}
/* an open door at the top of the room, at his column (INFINITE JUMPS) */
bool mw5_map_way_up(void)
{
    int n = sms_read8(0xC600), xs = sms_read8(0xC307), col = sms_read8(0xC306) >> 4;
    for (int i = 0; i < s_ndoor; i++)
        if (s_door[i].from == n && !s_door[i].ys && (s_door[i].xs == xs || s_door[i].xs == 0x80) && (s_door[i].col == 0x80 || s_door[i].xs == 0x80 || (col >= s_door[i].col && col <= s_door[i].col + 2)) &&
            !sms_read8((uint16_t)(0xCB00 + s_door[i].num))) return true;
    return false;
}
void mw5_map_frame(uint64_t frame)
{
    if (!s_rom) {
        s_rom = glue_rom_image(&s_rom_n);
        if (!s_rom || s_rom_n < 0x80000) { s_rom = NULL; return; }
        read_rom();
        for (int i = 0, all; i < NREG && mlog(); i++) { int left = left_in(i, &all); fprintf(stderr, "[mw5_map] %s: %d of %d cells to see\n", k_region[i], left, all); }
    }
    static int there = -1;                            /* the room on the screen */
    int st = sms_read8(0xC010), n = sms_read8(0xC600); unsigned fresh = 0;
    if (st < 5 || st > 7) there = -1;
    if (st < 4 || st > 9 || sms_read8(0xC0DC) || n >= NROOM) { s_at = -1; return; }                     /* title, demo, password, ending */
    if (st < 5 || st > 7) return;                     /* a room is being loaded, a picture */
    if (there < 0) there = n;
    if (n != there) return;                           /* $C600 is the next room already, the old one still fades out */
    const Room *q = &s_room[n];
    int c = (sms_read8(0xC307) * 256 + sms_read8(0xC306)) >> 4, r = (sms_read8(0xC305) * 160 + sms_read8(0xC304)) >> 4;
    if (sms_read8(0xC307) == 0xFF) c = 0;
    c = c >= q->cols ? q->cols - 1 : c; r = r >= 10 * q->h ? 10 * q->h - 1 : r;
    if (q->reg >= 0) {                                /* (a house has no map: he stays at its door) */
        s_at = s_last = n; s_part_of = seg_of(n, c, r, &s_hx, &s_hy);
        int x0 = sms_read8(0xC610) * 16 + (sms_read8(0xC611) >> 4), y0 = sms_read8(0xC612) * 10 + ((sms_read8(0xC613) + 32) >> 4);       /* (the values cover the top two rows) */
        bool dark = true; for (int i = 0; i < 32 && dark; i++) dark = !sms_read8((uint16_t)(0xC020 + i));                                 /* the colors on the screen: a new room is still black while its camera slides into place */
        if (!dark) for (int y = 0; y < q->h * 2; y++) for (int x = 0; x < q->w * 4; x++)          /* a cell counts when its middle is on the screen */
            if (4 * x + 2 >= x0 && 4 * x + 2 < x0 + 16 && 5 * y + 2 >= y0 && 5 * y + 2 < y0 + 10) fresh += mark(s_seen.cell, cell_of(q, 4 * x, 5 * y));
    }
    if (fresh) {
        s_ver++; s_dirty = true;
        if (mlog()) fprintf(stderr, "[mw5_map] %llu room %02X at %d,%d: %u new, %d%% of %s\n", (unsigned long long)frame, n, c, r, fresh, pct(q->reg), k_region[q->reg]);
    }
    if (s_dirty && frame % 300 == 0) seen_save();
}

/* what is still missing of a region, and of how much */
static int left_in(int n, int *all)
{
    int left = 0; *all = 0;
    for (int i = 0; i < NAT; i++) if (k_at[i].reg == n && !s_seg[i].c) {
        const Room *q = &s_room[k_at[i].room];
        for (int j = 0; q->reach && j < 8 * q->w * q->h; j++) if (bit(q->reach, j)) { ++*all; left += !bit(s_seen.cell, 8 * q->first + j); }
    }
    return left;
}
/* nothing is missing: the region's whole map opens */
static bool opened(int n) { static uint32_t ver[NREG]; static bool on[NREG]; int all; if (ver[n] != s_ver) { ver[n] = s_ver; on[n] = !left_in(n, &all); } return on[n]; }

/* ---- pictures ---- */
static bool seen_at(const Room *q, int c, int r) { return mw5_map_reveal || bit(s_seen.cell, cell_of(q, c, r)) || opened(q->reg); }
static bool been_in(const Room *q) { if (mw5_map_reveal) return true; for (int i = 0; i < q->w * q->h; i++) if (s_seen.cell[q->first + i]) return true; return false; }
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
static const char *door_name(int i)
{
    static const char *const house[6] = { "ITEMS", "WEAPONS", "DWARF", "MERMAID", "SONIA", "INN" }; static char to[24];
    int n = s_door[i].to; const Room *t = n < NROOM ? &s_room[n] : NULL;
    if (n >= 0x14 && n <= 0x19) return house[n - 0x14];
    if (n >= 0x2C && n <= 0x31) return n == 0x30 ? "PRINCE" : "BOSS";
    if (!t || t->reg < 0) return NULL;
    if (t->reg != s_room[s_door[i].from].reg) snprintf(to, sizeof to, "%s %d", k_region[t->reg], t->no); else snprintf(to, sizeof to, "TO %d", t->no);
    return to;
}
static const char *chest_name(int num, bool word)     /* what is in it: bank 8 $A04E */
{
    static const char *const magic[6] = { "FIRE STORM", "QUAKE", "THUNDER", "POWER", "SHIELD", "RETURN" }; static char s[24];
    int p = rw(8, 0xA04E + 2 * num), sort = rb(8, p + 1), n = rb(8, p + 2);
    if (!word || rb(8, p) == 0xFF) return "CHEST";
    if (sort == 0) return n ? "HEART CASE" : "HEART";
    if (sort == 1) return n == 2 ? "MERMAID'S TEARS" : "CHEST";
    if (sort == 2) return n < 6 ? magic[n] : "CHEST";
    const char *g = mw5_gear(sort - 3, n), *const kind[4] = { "", " ARMOR", " SHIELD", " BOOTS" };
    snprintf(s, sizeof s, "%s%s", g, sort <= 6 ? kind[sort - 3] : ""); return s;
}
static bool closed(int num) { return s_at >= 0 && !sms_read8((uint16_t)(0xCD00 + num)); }
#define MOST (160 * 128)                              /* blocks of a picture at full size; larger ones are drawn at a quarter */
typedef struct { uint32_t *px, ver, gen; int k[8], w, h, sq; } Part;
static Part s_part[2];                               /* one for the page, one for the panel */
static uint32_t tick_ver(void)                        /* changes with the room and the chests */
{
    static uint32_t v; static int at = -2, ch; int now = 0;
    for (int i = 0; i < 16; i++) now |= closed(i) << i;
    if (at != s_at || ch != now) { at = s_at; ch = now; v++; }
    return v;
}
/* c x r blocks of region n from (x0, y0) on; only = just this room */
static const Part *part(int which, int n, int x0, int y0, int c, int r, int only)
{
    Part *p = &s_part[which];
    if (!p->px && !(p->px = malloc((size_t)(which ? 16 * 16 : MOST) * SQ * SQ * 4))) return NULL;        /* (the panel: 16 x 16 blocks) */
    int sq = c * r <= MOST ? SQ : 4, now[8] = { n, x0, y0, c, r, mw5_map_reveal, (int)tick_ver(), only };
    if (p->ver == s_ver && !memcmp(p->k, now, sizeof now)) return p;
    memcpy(p->k, now, sizeof now); p->ver = s_ver; p->gen += 7919; p->w = c * sq; p->h = r * sq; p->sq = sq;
    for (int i = 0; i < p->w * p->h; i++) p->px[i] = PAPER;
    Rect used[120]; int nu = 0, k = sq == 4 ? 1 : r > 40 ? 3 : 2, X, Y;
    #define EACH for (int i = 0; i < NAT; i++) if (k_at[i].reg == n && (only < 0 || only == k_at[i].room) && been_in(&s_room[k_at[i].room]))
    for (int pass = 0; pass < 2; pass++) EACH {       /* first what is not seen: rooms can lie over each other (the pyramid) */
        const Room *q = &s_room[k_at[i].room]; const uint32_t *b = s_set[q->set].px; if (!b) continue;
        for (int j = 0; j < s_seg[i].h; j++) for (int e = 0; e < s_seg[i].w; e++) {
            X = s_seg[i].x + e - x0; Y = s_seg[i].y + j - y0;
            if (X < 0 || Y < 0 || X >= c || Y >= r || seen_at(q, s_seg[i].c + e, s_seg[i].r + j) != (pass == 1)) continue;
            const uint32_t *s = pass ? b + (size_t)blk(q, s_seg[i].c + e, s_seg[i].r + j) * SQ * SQ : NULL;
            for (int v = 0; v < sq; v++) for (int u = 0; u < sq; u++) {
                uint32_t z = FOG;
                if (s && sq == SQ) z = s[v * SQ + u];
                else if (s) { unsigned R = 0, G = 0, B = 0; for (int m = 0; m < 16; m++) { uint32_t o = s[(v * 4 + m / 4) * SQ + u * 4 + m % 4]; R += o >> 16 & 255; G += o >> 8 & 255; B += o & 255; } z = BLACK | R / 16 << 16 | G / 16 << 8 | B / 16; }
                p->px[(size_t)(Y * sq + v) * p->w + X * sq + u] = z;
            }
        }
    }
    if (only < 0) EACH {                              /* its number, and what it is */
        const Room *q = &s_room[k_at[i].room]; char t[48]; const char *s = NULL;
        for (int j = 0; j < (int)(sizeof k_name / sizeof k_name[0]); j++) if (k_name[j].room == k_at[i].room) s = k_name[j].name;
        if (s_seg[i].c) snprintf(t, sizeof t, "%d ...", q->no); else snprintf(t, sizeof t, s && sq == SQ ? "%d  %s" : "%d", q->no, s);         /* (its second half) */
        int K = sq == 4 ? 1 : 3; X = (s_seg[i].x - x0) * sq + 2; Y = (s_seg[i].y - y0) * sq - 9 * K;
        if (s_seg[i].x + s_seg[i].w <= x0 || s_seg[i].x >= x0 + c) continue;
        if (X < 2) X = 2;                             /* (stays in the picture when the room's left end is not) */
        if (n == PYRAMID && k_at[i].room != 0x2D && k_at[i].room != 0x05) Y += 11 * K;                    /* (its rooms have nothing between them) */
        hud_fill(p->px, p->w, p->h, X - 2, Y - 1, X + 6 * K * (int)strlen(t) + 1, Y + 8 * K, BLACK, false);
        hud_text_scaled(p->px, p->w, p->h, X, Y, t, YEL, K);
        if (nu < 120) used[nu++] = (Rect){ X - 2, Y - 1, X + 6 * K * (int)strlen(t) + 1, Y + 8 * K };
    }
    #define IN(a, col, row) (seg_of(a, col, row, &X, &Y) >= 0 && (X -= x0) >= -1 && X <= c && (Y -= y0) >= -1 && Y <= r)
    if (sq == SQ) {
        for (int i = 0; i < s_ndoor; i++) {           /* doors gone through; what goes on right there needs no sign */
            const Room *q = &s_room[s_door[i].from]; const char *s;
            if (q->reg != n || (only >= 0 && only != s_door[i].from) || s_door[i].plain || !(mw5_map_reveal || bit(s_seen.door, i)) || !(s = door_name(i))) continue;
            bool again = false; for (int j = 0; j < i; j++) again |= s_door[j].from == s_door[i].from && s_door[j].to == s_door[i].to && abs(s_door[j].x - s_door[i].x) < 4 && abs(s_door[j].y - s_door[i].y) < 8 && (mw5_map_reveal || bit(s_seen.door, j));
            int to = s_door[i].to;
            if (!again && IN(s_door[i].from, s_door[i].x, s_door[i].y)) name_tag(p->px, p->w, p->h, X * SQ + 8, (Y - 1) * SQ - 4 * k, s, k, (to >= 0x14 && to <= 0x19) || (to >= 0x2C && to <= 0x31) ? WHITE : CYAN, used, &nu, 120);
        }
        for (int i = 0; i < (int)(sizeof k_pair / sizeof k_pair[0]); i++) {            /* A and A, B and B ... belong together */
            const Room *q = &s_room[k_pair[i].room]; char t[2] = { 'A', 0 };
            for (int j = 0; j < i / 2 * 2; j += 2) t[0] = (char)(t[0] + (k_pair[j].room == k_pair[i].room));
            if (q->reg == n && (only < 0 || only == k_pair[i].room) && seen_at(q, k_pair[i].col, k_pair[i].row) && IN(k_pair[i].room, k_pair[i].col, k_pair[i].row)) name_tag(p->px, p->w, p->h, X * SQ + 8, Y * SQ - 4 * k, t, k, CYAN, used, &nu, 120);
        }
        EACH { const Room *q = &s_room[k_at[i].room]; if (s_seg[i].c) continue;
            for (int j = 0; j < q->nchest; j++) {     /* chests seen and not yet opened (in this game) */
                const Chest *e = &q->chest[j];
                if (e->x < q->cols && e->y < 10 * q->h && seen_at(q, e->x, e->y) && closed(e->num) && IN(k_at[i].room, e->x, e->y)) name_tag(p->px, p->w, p->h, X * SQ + 8, Y * SQ + 6, chest_name(e->num, mw5_map_reveal != 0), k, YEL, used, &nu, 120);
            } }
    }
    #undef IN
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
/* the whole region, one pixel a block, into (x, y, w, h); a frame around the part from (px, py) on, a marker at the hero */
static float strip(int space, uint32_t *b, int bw, int bh, int which, int n, float x, float y, float w, float h, int px, int py, int pc, int pr, bool on)
{
    enum { MANY = 48000 };
    static struct { uint32_t px[MANY], ver, gen; int n, rev; } st[2];
    int W = s_dim[n].w, H = s_dim[n].h, only = -1;
    if (W * H > MANY) return 0;
    if (st[which].n != n + 1 || st[which].ver != s_ver || st[which].rev != mw5_map_reveal) {
        st[which].n = n + 1; st[which].ver = s_ver; st[which].rev = mw5_map_reveal; st[which].gen++;
        for (int i = 0; i < W * H; i++) st[which].px[i] = PAPER;
        EACH { const Room *q = &s_room[k_at[i].room]; if (!s_set[q->set].px) continue;
            for (int j = 0; j < s_seg[i].h; j++) for (int e = 0; e < s_seg[i].w; e++)
                if (seen_at(q, s_seg[i].c + e, s_seg[i].r + j)) st[which].px[(s_seg[i].y + j) * W + s_seg[i].x + e] = s_set[q->set].avg[blk(q, s_seg[i].c + e, s_seg[i].r + j)]; }
    }
    float s = w / W; if (s * H > h) s = h / H;
    float ox = x + (w - s * W) / 2;
    blit(space, b, bw, bh, ox, y, s * W, s * H, st[which].px, W, H, st[which].gen);
    box(space, ox + px * s, y + py * s, pc * s, pr * s, 1.f, CYAN);
    if (on && s_at >= 0 && s_room[s_at].reg == n && hud_hires()) hud_marker(space, ox + (s_hx + 0.5f) * s, y + (s_hy + 0.5f) * s, 2.f, 1.f, YEL, BLACK);
    return s * H;
}

/* ---- the page ----
   Zoom 0 = the whole region, 1 / 2 = three / one and a half screens. Arrows move the cursor, confirm / L2 / R2 zoom, X / Y = the other regions. */
static int s_view = -1, s_cx, s_cy, s_zoom;
static bool region_ok(int n)
{
    if (mw5_map_reveal || (s_at >= 0 && s_room[s_at].reg == n)) return true;
    for (int i = 0; i < NAT; i++) if (k_at[i].reg == n && been_in(&s_room[k_at[i].room])) return true;
    return false;
}
static int pct(int n) { int all, left = left_in(n, &all); return qol_percent(left, all); }
static void cursor_home(void)
{
    if (s_at >= 0 && s_room[s_at].reg == s_view) { s_cx = s_hx; s_cy = s_hy; return; }
    int a = 0; while (k_at[a].reg != s_view) a++;
    for (int i = a; i < NAT && k_at[i].reg == s_view; i++) if (been_in(&s_room[k_at[i].room])) { a = i; break; }
    s_cx = s_seg[a].x + 8; s_cy = s_seg[a].y + 5;
}
static void map_key(int key)
{
    if (s_view < 0) return;
    if (key == HUD_KEY_PREV || key == HUD_KEY_NEXT) {
        int d = key == HUD_KEY_NEXT ? 1 : NREG - 1;
        for (int i = 1; i <= NREG; i++) if (region_ok((s_view + d * i) % NREG)) { s_view = (s_view + d * i) % NREG; break; }
        s_zoom = 0; cursor_home();
        return;
    }
    if (key == HUD_KEY_SELECT) s_zoom = s_zoom < 2 ? s_zoom + 1 : 0;
    else if (key == HUD_KEY_ZOOM_IN) { if (s_zoom < 2) s_zoom++; }
    else if (key == HUD_KEY_ZOOM_OUT) { if (s_zoom) s_zoom--; }
    else {
        int st = s_zoom == 2 ? 2 : 6, mx = s_dim[s_view].w - 1, my = s_dim[s_view].h - 1;
        if (key == HUD_KEY_LEFT) s_cx -= st; else if (key == HUD_KEY_RIGHT) s_cx += st;
        else if (key == HUD_KEY_UP) s_cy -= st; else if (key == HUD_KEY_DOWN) s_cy += st;
        s_cx = s_cx < 0 ? 0 : s_cx > mx ? mx : s_cx; s_cy = s_cy < 0 ? 0 : s_cy > my ? my : s_cy;
    }
}
static int map_back(void) { if (!s_zoom) return 0; s_zoom--; return 1; }
void mw5_map_hud_closed(void) { s_view = -1; s_zoom = 0; if (s_dirty) seen_save(); }
static int fit(int at, int n, int most) { int v = at - n / 2; if (v > most - n) v = most - n; return v < 0 ? 0 : v; }
static void map_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    if (!s_rom) { hud_text(fb, w, h, x0 + 4, y0, "NO MAP", GREY); return; }
    if (s_view < 0) { const char *e = getenv("MW5_MAP_AT"); int a = s_at >= 0 ? s_at : s_last; s_view = e ? (atoi(e) - 1) % NREG : a >= 0 ? s_room[a].reg : 0; if (s_view < 0) s_view = 0; cursor_home(); }
    {   static int sent; const char *k = getenv("MW5_MAP_KEYS");     /* test: keys for this page (L R U D A X Y) */
        if (k && !sent) { sent = 1; for (; *k; k++) map_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT : *k == 'U' ? HUD_KEY_UP :
                *k == 'D' ? HUD_KEY_DOWN : *k == 'A' ? HUD_KEY_SELECT : *k == 'X' ? HUD_KEY_PREV : *k == 'Y' ? HUD_KEY_NEXT : -1); } }
    int n = s_view, ly = y1 - 9;
    char t[64];
    hud_text(fb, w, h, x0 + 4, y0, k_region[n], CYAN);
    int all, left = left_in(n, &all);
    qol_explored(t, sizeof t, left, all, NULL, (x1 - x0 - 8) / 6 - (int)strlen(k_region[n]) - 2);
    hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    if (!hud_preview()) hud_text(fb, w, h, x0 + 4, ly, "ARROWS MOVE  A ZOOM  X/Y OTHER MAPS", GREY);
    float bx = (float)x0 + 4, by = (float)y0 + 11, bw = (float)(x1 - x0 - 8), bh = (float)(ly - 2 - by);
    static unsigned blink; blink++;
    bool on = blink / 18 % 2 == 0;
    int rows = s_dim[n].h, c = s_dim[n].w, sx = 0, sy = 0; float sh = 0, ph = bh;
    if (s_zoom) {                                     /* a part, and the whole region as a small picture below it */
        rows = s_zoom < 2 ? 33 : 16;
        if (rows > s_dim[n].h) rows = s_dim[n].h;
        sh = (float)s_dim[n].h * bw / s_dim[n].w; if (sh > 44) sh = 44;
        ph = bh - sh - 6; c = (int)(bw * rows / ph);
        if (c > s_dim[n].w) c = s_dim[n].w;
        sx = fit(s_cx, c, s_dim[n].w); sy = fit(s_cy, rows, s_dim[n].h);
    }
    float cs = ph / rows; if (cs * c > bw) cs = bw / c;
    float pw = c * cs, ox = bx + (bw - pw) / 2, oy = by + (ph - rows * cs) / 2;
    const Part *p = part(0, n, sx, sy, c, rows, -1);
    if (!p) return;
    {   static int sent; const char *f = getenv("MW5_MAP_DUMP");     /* test: the picture as it is */
        if (f && !sent) { sent = 1; FILE *o = fopen(f, "wb"); if (o) { fprintf(o, "%d %d %d %d %d\n", p->w, p->h, sx, sy, p->sq); fwrite(p->px, 4, (size_t)p->w * p->h, o); fclose(o); } } }
    hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + pw) + 1, (int)(oy + rows * cs) + 1, BLACK, false);
    blit(HUD_SPACE_GAME, fb, w, h, ox, oy, pw, rows * cs, p->px, p->w, p->h, p->gen);
    if (!hud_preview()) box(HUD_SPACE_GAME, ox + (s_cx - sx) * cs - 1, oy + (s_cy - sy) * cs - 1, cs + 2, cs + 2, 1.f, CYAN);
    int hx = s_hx - sx, hy = s_hy - sy;
    if (s_at >= 0 && s_room[s_at].reg == n && on && hud_hires() && hx >= 0 && hy >= 0 && hx < c && hy < rows)
        hud_marker(HUD_SPACE_GAME, ox + (hx + 0.5f) * cs, oy + (hy + 0.5f) * cs, cs * 0.35f < 2.f ? 2.f : cs * 0.35f, 1.f, YEL, BLACK);
    if (s_zoom) strip(HUD_SPACE_GAME, fb, w, h, 0, n, bx, by + ph + 5, bw, sh, sx, sy, c, rows, on);
}

/* ---- side panel ---- */
#define PBG 0xFF0A1020u
#define LOW 0xFFFF8060u
static void label(uint32_t *b, int w, int h, int x, int y, const char *t, const char *v)
{
    hud_text(b, w, h, x, y, t, GREY); hud_text(b, w, h, x + 6 * (int)strlen(t) + 6, y, v, WHITE);
}
static int values_box(uint32_t *b, int w, int h, int y)
{
    static const char *const what[4] = { "SWORD", "ARMOR", "SHIELD", "BOOTS" }, *const magic[6] = { "FIRE STORM", "QUAKE", "THUNDER", "POWER", "SHIELD", "RETURN" };
    static const char *const potion[6] = { NULL, "HEALING", "HEALING", "HEALING", "HEALMORE", "HEALALL" };
    static const uint16_t gear[4] = { 0xC598, 0xC59E, 0xC5A4, 0xC5AA };
    char t[40]; unsigned life = sms_read8(0xC58D), top = sms_read8(0xC58B);
    qol_box(b, w, h, 8, y, w - 8, y + 137);
    const Room *q = &s_room[s_at >= 0 ? s_at : s_last];
    hud_text_scaled(b, w, h, 16, y + 6, k_region[q->reg], CYAN, 2);
    bool low = life < 5;
    static const char *const part4[4] = { "", " 1/4", " 1/2", " 3/4" };
    snprintf(t, sizeof t, "%u%s OF %u%s", life / 4, part4[life & 3], top, low ? " !" : "");
    hud_text(b, w, h, 16, y + 28, "HEARTS", GREY); hud_text(b, w, h, 58, y + 28, t, low ? LOW : WHITE);
    snprintf(t, sizeof t, "%u", sms_read16(0xC67D)); label(b, w, h, 158, y + 28, "GOLD", t);
    for (int i = 0; i < 4; i++) { hud_text(b, w, h, 16, y + 43 + 11 * i, what[i], GREY); hud_text(b, w, h, 58, y + 43 + 11 * i, mw5_gear(i, sms_read8(gear[i]) & 7), WHITE); }
    int now = sms_read8(0xC58E), thing = sms_read8(0xC590);
    for (int i = 0; i < 6; i++) {                     /* left of how many; < = the one UP + 1 uses */
        int v = sms_read8((uint16_t)(0xC585 + i)), x = i % 2 ? 130 : 16, X = x + 66;
        hud_text(b, w, h, x, y + 91 + 11 * (i / 2), magic[i], v >> 4 ? GREY : 0xFF3C4454u);
        if (v >> 4) { snprintf(t, sizeof t, "%d/%d%s", v & 15, v >> 4, now == i + 1 ? " <" : ""); hud_text(b, w, h, X, y + 91 + 11 * (i / 2), t, WHITE); }
    }
    int x = 16, p = sms_read8(0xC583);
    if (p >= 1 && p <= 5) { snprintf(t, sizeof t, "%s%s", potion[p], thing == 7 ? " <" : ""); hud_text(b, w, h, x, y + 125, t, YEL); x += 6 * (int)strlen(t) + 8; }
    if (sms_read8(0xC584)) { hud_text(b, w, h, x, y + 125, "ELIXIR", YEL); x += 44; }
    if (sms_read8(0xC582)) { snprintf(t, sizeof t, "OCARINA%s", thing == 8 ? " <" : ""); hud_text(b, w, h, x, y + 125, t, WHITE); }
    return 137;
}
void mw5_map_panel(uint32_t *b, int w, int h)
{
    static unsigned blink; blink++;
    for (int i = 0; i < w * h; i++) b[i] = PBG;
    int st = sms_read8(0xC010);
    if (!s_rom || s_last < 0 || st < 4 || st > 9 || sms_read8(0xC0DC)) {                /* title, demo, ending */
        qol_box(b, w, h, 8, 8, w - 8, h - 8);
        if (hud_logo(NULL, NULL)) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 24.f, (float)(h / 2 - 70), (float)(w - 48), 120.f, true);
        else {
            hud_text_scaled(b, w, h, (w - 10 * 12) / 2, h / 2 - 30, "WONDER BOY", CYAN, 2);
            hud_text(b, w, h, (w - 16 * 6) / 2, h / 2, "IN MONSTER WORLD", GREY);
        }
        return;
    }
    bool logo = hud_logo(NULL, NULL) != NULL, on = (blink / 20) % 3 != 0; int y = 8, lh = logo ? 56 : 28, a = s_at >= 0 ? s_at : s_last, n = s_room[a].reg;
    const Room *q = &s_room[a];
    qol_box(b, w, h, 8, y, w - 8, y + lh);
    if (logo) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 16.f, (float)y + 5, (float)(w - 32), 46.f, true);
    else hud_text_scaled(b, w, h, (w - 13 * 12) / 2, y + 7, "MONSTER WORLD", CYAN, 2);
    y += lh + 8;
    y += values_box(b, w, h, y) + 8;

    enum { CS = 14 };                                 /* 16 blocks wide of the room he is in, up to 16 high */
    int sx = s_seg[s_part_of].x, sy = s_seg[s_part_of].y, sw = s_seg[s_part_of].w, sh = s_seg[s_part_of].h;
    int c = sw < 16 ? sw : 16, r = sh < 16 ? sh : 16, count = 0; char t[24];
    int x0 = sx + fit(s_hx - sx, c, sw), y0 = sy + fit(s_hy - sy, r, sh), ph = r * CS;
    qol_box(b, w, h, 8, y, w - 8, h - 8);
    for (int i = 0; i < NAT; i++) count += k_at[i].reg == n && !s_seg[i].c;
    snprintf(t, sizeof t, "ROOM %d OF %d", q->no, count); hud_text(b, w, h, 16, y + 8, t, CYAN);
    snprintf(t, sizeof t, "%d%%", pct(n)); hud_text(b, w, h, w - 16 - 6 * (int)strlen(t), y + 8, t, GREY);
    const Part *p = part(1, n, x0, y0, c, r, a);
    if (!p) return;
    int mx = (w - c * CS) / 2, my = y + 21;
    blit(HUD_SPACE_PANEL, b, w, h, (float)mx, (float)my, (float)(c * CS), (float)ph, p->px, p->w, p->h, p->gen);
    if (on && s_at >= 0 && hud_hires()) hud_marker(HUD_SPACE_PANEL, mx + (s_hx - x0 + 0.5f) * CS, my + (s_hy - y0 + 0.5f) * CS, 5.f, 1.f, YEL, BLACK);
    strip(HUD_SPACE_PANEL, b, w, h, 1, n, 16.f, (float)(my + ph + 6), (float)(w - 32), (float)(h - 16 - my - ph - 8), x0, y0, c, r, on);
}

void mw5_map_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    seen_load();
    hud_add_map_page("MAP", map_draw, map_key, map_back);
}
