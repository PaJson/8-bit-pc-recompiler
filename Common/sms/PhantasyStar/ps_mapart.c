/*
 * ps_mapart.c - Phantasy Star (SMS): the pictures of the dungeon map (ps_automap.c), made from the player's ROM.
 *
 * A floor looks on the map as it does in the game: bricks and floor in that floor's own colors, small copies of
 * the game's doors, stairs and treasure chest, and the heads of the people and monsters the party met there. The
 * idea is Will Mallia's (his maps on smspower.org, see CREDITS.md); nothing is copied from them, and no picture
 * is in this file: everything is decoded from the ROM while the game runs.
 *
 * Signs do not depend on colors alone: every sign has a black rim, doors differ by their padlock / lion's head,
 * stairs by an arrow up / down, a secret wall shows only the outlines of its bricks.
 *
 * Tables (addresses of Rev A; each is found through the code that uses it, once in every one of the 18 ROMs):
 *   LABEL_6D7F  $B619 (bank 3)  4 bytes per floor: monsters (word), color set - 1, music
 *               $B5B9           8 bytes per color set = CRAM 8-15: wall in shadow, wall, lines, deep shadow,
 *                               light edge, floor in shadow, floor, the floor's light edge
 *   LABEL_6AED  LABEL_705F      6 bytes per view of the walls: tiles (bank, address), tile map (the same);
 *                               view 6 = a wall right ahead. Tiles: runs of 3 planes, the 4th = their OR.
 *   LABEL_6E38  LABEL_6E75      12 x 18 tile maps of what is in that wall: stairs up, stairs down, door, locked
 *                               door, magic door (Korea: bank $1B, packed: runs of the low bytes, then the high ones)
 *   LABEL_16B2  the chest's 8 colors and tiles; its frames: LABEL_5C63 closed ($3A), LABEL_5C99 open ($3D; Korea $3B)
 *   LABEL_5853  a frame: number of sprites, y of each, then x and tile of each. Table $96F4 (bank 3) for people
 *               and the chest, $8000 (bank $15) for monsters
 *   LABEL_617D  $9540: colors, picture of each person; $95BC: 8 colors; $966C: type, frame, y, x, 0, bank, address
 *   LABEL_5FFE  $867F: 32 bytes per monster: name (8), colors (8), tiles (bank, address), scene, ...
 *   LABEL_60FD  $8FC7: 24 bytes per scene: arm (type, frame, y, x), 9 bytes of its movement, the body's
 *               background tiles (address in bank $18, place in the tile map, rows, columns), body (type, frame,
 *               y, x), 1 byte
 * The tiles of the chest and the figures are four planes of byte runs (LABEL_3FA); the retranslations 2.6.1 have
 * them in Phantasy Star Gaiden's format (tiles_gaiden).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ps_mapart.h"

extern uint8_t *glue_rom_image(size_t *size);

#define CS ART_CS
#define BLACK  0xFF000000u
#define WHITE  0xFFFFFFFFu
#define YELLOW 0xFFFFF05Au

/* ---- the ROM ---- */
static const uint8_t *s_rom; static size_t s_n;
static bool s_ready;
static long s_floors, s_sets, s_views, s_fronts, s_chest_col, s_chest_til;      /* ROM offsets */
static int  s_chest_frame[2];                                                   /* closed, open */
static int  s_front_bank; static bool s_front_packed;
static bool s_gaiden;                                                             /* the figures' tiles: see tiles_figure */
static long s_frames, s_frames2;                                                /* people / chest, monsters */
static long s_person, s_person_col, s_person_pic, s_monster, s_scene;

static int  rb(long o) { return o >= 0 && (size_t)o < s_n ? s_rom[o] : 0; }
static int  rw(long o) { return rb(o) | rb(o + 1) << 8; }
static long at(int bank, int addr) { return bank * 0x4000L + (addr & 0x3FFF); }

/* the first place in the program (32 KB) with these bytes ("??" = any); -1 = none */
static long find(const char *pat)
{
    int b[48], n = 0;
    for (const char *p = pat; *p && n < 48; p += p[2] ? 3 : 2) b[n++] = p[0] == '?' ? -1 : (int)strtol((char[3]){ p[0], p[1], 0 }, NULL, 16);
    for (long o = 0; o + n <= 0x8000 && (size_t)(o + n) <= s_n; o++) {
        int i = 0;
        while (i < n && (b[i] < 0 || s_rom[o + i] == b[i])) i++;
        if (i == n) return o;
    }
    return -1;
}

void ps_mapart_init(void)
{
    s_rom = glue_rom_image(&s_n); s_ready = false;
    if (!s_rom) return;
    long fl = find("11 ?? ?? 19 5E 23 56 ED 53 E3 C2"), co = find("3C 32 15 C3 87 87 87 6F 26 00 11 ?? ?? 19 7E 32 40 C2");
    long vi = find("21 ?? ?? 85 6F 8C 95 67 C5 7E 32 FF FF 23 7E 23 E5 66 6F CB 19");
    long fr = find("36 ?? 87 21 ?? ?? 85 6F 8C 95 67 7E 23 66 6F 11 14 D1 01 18 12");
    long ch = find("36 ?? 21 ?? ?? 11 58 C2 01 08 00 ED B0 21 40 C2 11 20 C2 01 20 00 ED B0 21 ?? ?? 11 00 60 CD");
    long cl = find("FD 36 02 58 FD 36 04 60 FD 36 01 ??"), op = find("FD 7E 01 3C FD 77 01 FE ?? C0 FD 36 0E 17");
    long sp = find("FE 04 3E ?? 01 ?? ?? 38 05 3E ?? 01 ?? ?? 32 FF FF");
    long pe = find("6F 26 00 29 11 ?? ?? 19 7E E5 6F 26 00 29 29 29 11 ?? ?? 19 E5 11 58 C2");
    long pp = find("E1 23 7E 6F 26 00 29 29 29 11 ?? ?? 19 11 00 C8 01 03 00 ED B0 13 ED A0 23 46");
    long mo = find("E6 7F C8 6F 26 00 29 29 29 29 29 11 ?? ?? 19 11 ?? C2 01 08 00 ED B0 11 58 C2");
    long sc = find("29 5D 54 29 19 11 ?? ?? 19 11 80 C8 01 03 00 ED B0 13 ED A0");
    if (fl < 0 || co < 0 || vi < 0 || fr < 0 || ch < 0 || cl < 0 || op < 0 || sp < 0 || pe < 0 || pp < 0 || mo < 0 || sc < 0) {
        fprintf(stderr, "[mapart] picture tables not found in this ROM: the dungeon map uses plain signs\n");
        return;
    }
    s_floors = at(3, rw(fl + 1)); s_sets = at(3, rw(co + 11)); s_views = rw(vi + 1);
    s_front_bank = rb(fr + 1); s_fronts = rw(fr + 4);
    s_chest_col = at(rb(ch + 1), rw(ch + 3)); s_chest_til = at(rb(ch + 1), rw(ch + 25));
    s_chest_frame[0] = rb(cl + 11); s_chest_frame[1] = rb(op + 8);
    s_frames = at(rb(sp + 3), rw(sp + 5)); s_frames2 = at(rb(sp + 10), rw(sp + 12));
    s_person = at(3, rw(pe + 5)); s_person_col = at(3, rw(pe + 17)); s_person_pic = at(3, rw(pp + 10));
    s_monster = at(3, rw(mo + 12)); s_scene = at(3, rw(sc + 6));
    s_front_packed = rw(fr + 21) == 0x39CB;                      /* Korea: srl c, then the unpacker */
    int un = rw(ch + 31);                                        /* the unpacker of the chest's and the figures' tiles */
    s_gaiden = rb(un) == 0xC3;                                   /* 2.6.1: a jump to a new one; else LABEL_3FA (ld b,4 ; push bc ...) */
    if (!s_gaiden && (rw(un) != 0x0406 || rw(un + 2) != 0xD5C5)) { fprintf(stderr, "[mapart] unknown tile format in this ROM: the dungeon map uses plain signs\n"); return; }
    s_ready = true;
}
bool ps_mapart_ready(void) { return s_ready; }

/* ---- colors ---- */
static uint32_t sms_rgb(int c) { return BLACK | (uint32_t)((c & 3) * 85) << 16 | (uint32_t)((c >> 2 & 3) * 85) << 8 | (uint32_t)((c >> 4 & 3) * 85); }
static uint32_t shade(uint32_t c, int f)                /* f / 256 of its brightness */
{
    return BLACK | ((c >> 16 & 255) * (uint32_t)f >> 8) << 16 | ((c >> 8 & 255) * (uint32_t)f >> 8) << 8 | ((c & 255) * (uint32_t)f >> 8);
}
static uint32_t at_least(uint32_t c, int bright)         /* c, made lighter if its brightness (0-255) is lower */
{
    int r = c >> 16 & 255, g = c >> 8 & 255, b = c & 255, add = bright - (r * 77 + g * 150 + b * 29) / 256;
    if (add <= 0) return c;
    r += add; g += add; b += add;
    return BLACK | (uint32_t)(r > 255 ? 255 : r) << 16 | (uint32_t)(g > 255 ? 255 : g) << 8 | (uint32_t)(b > 255 ? 255 : b);
}
int ps_mapart_colors(int floor)
{
    s_rom = glue_rom_image(&s_n);                                /* the SOUND CHIP option can add banks: the image may have moved */
    return s_ready && s_rom ? rb(s_floors + 4 * floor + 2) + 1 : 0;
}

/* ---- the game's packed tiles: 64 pixels (0-15) per tile ---- */
#define MAX_TILES 320
static int put_row(uint8_t (*t)[64], int row, const uint8_t p[4])
{
    if (row >= MAX_TILES * 8) return row;
    for (int x = 0; x < 8; x++) {
        int b = 7 - x;
        t[row >> 3][(row & 7) * 8 + x] = (uint8_t)((p[0] >> b & 1) | (p[1] >> b & 1) << 1 | (p[2] >> b & 1) << 2 | (p[3] >> b & 1) << 3);
    }
    return row + 1;
}
static int tiles_walls(long o, uint8_t (*t)[64])          /* LABEL_6B8E: runs of rows, 3 planes each */
{
    int row = 0;
    for (int n; (n = rb(o)) != 0 && row < MAX_TILES * 8; ) {
        bool raw = n & 0x80; n &= 0x7F; o++;
        for (int i = 0; i < n; i++) {
            uint8_t p[4] = { (uint8_t)rb(o), (uint8_t)rb(o + 1), (uint8_t)rb(o + 2), 0 };
            p[3] = p[0] | p[1] | p[2];
            row = put_row(t, row, p);
            if (raw || i == n - 1) o += 3;
        }
    }
    return row / 8;
}
static int tiles_packed(long o, uint8_t (*t)[64])         /* LABEL_3FA: four planes, one after the other, runs of bytes */
{
    static uint8_t pl[4][MAX_TILES * 8];
    int rows = 0;
    for (int k = 0; k < 4; k++) {
        int m = 0;
        for (int n; (n = rb(o)) != 0; ) {
            bool raw = n & 0x80; n &= 0x7F; o++;
            for (int i = 0; i < n; i++) { if (m < MAX_TILES * 8) pl[k][m++] = (uint8_t)rb(raw ? o + i : o); }
            o += raw ? n : 1;
            if ((size_t)o >= s_n) return 0;
        }
        o++;
        if (!k || m < rows) rows = m;
    }
    for (int r = 0; r < rows; r++) { uint8_t p[4] = { pl[0][r], pl[1][r], pl[2][r], pl[3][r] }; put_row(t, r, p); }
    return rows / 8;
}

/* Phantasy Star Gaiden's format: number of tiles, then per tile 2 bits for each plane (first plane = top bits): 0 all 0,
   1 all 1, 3 its 8 bytes, 2 a method byte: $00-$02 = like plane n, $10-$12 = like plane n inverted, $20-$22 / $40-$42
   = a mask, its 1 bits take plane n's byte (inverted), else a byte follows; any other value is itself a mask, its 1
   bits take the byte after it, the others a byte of their own */
static int tiles_gaiden(long o, uint8_t (*t)[64])
{
    int n = rw(o);
    o += 2;
    if (n > MAX_TILES) return 0;
    for (int i = 0; i < n; i++) {
        uint8_t pl[4][8]; int how = rb(o++);
        for (int k = 0; k < 4; k++, how <<= 2) {
            int m = how >> 6 & 3;
            if (m < 2) { memset(pl[k], m ? 255 : 0, 8); continue; }
            if (m == 3) { for (int y = 0; y < 8; y++) pl[k][y] = (uint8_t)rb(o++); continue; }
            m = rb(o++);
            int from = m & 0x0F, kind = m >> 4, mask = m, same = 0;
            bool copy = from < k && (kind == 0 || kind == 1 || kind == 2 || kind == 4);
            if (copy && kind < 2) mask = 255;
            else if (copy) mask = rb(o++);
            else same = rb(o++);
            for (int y = 0; y < 8; y++) {
                if (!(mask << y & 0x80)) pl[k][y] = (uint8_t)rb(o++);
                else pl[k][y] = (uint8_t)(copy ? pl[from][y] ^ (kind == 1 || kind == 4 ? 255 : 0) : same);
            }
        }
        for (int y = 0; y < 8; y++) { uint8_t p[4] = { pl[0][y], pl[1][y], pl[2][y], pl[3][y] }; put_row(t, i * 8 + y, p); }
        if ((size_t)o >= s_n) return 0;
    }
    return n;
}
static int tiles_figure(long o, uint8_t (*t)[64]) { return s_gaiden ? tiles_gaiden(o, t) : tiles_packed(o, t); }

/* a door's or the stairs' tile map: 12 x 18 words */
static void front_map(int f, uint16_t v[216])
{
    long o = at(s_front_bank, rw(s_fronts + 2 * f));
    if (!s_front_packed) { for (int i = 0; i < 216; i++) v[i] = (uint16_t)rw(o + 2 * i); return; }
    for (int half = 0; half < 2; half++, o++)                    /* low bytes, a 0, high bytes */
        for (int i = 0; i < 216; ) {
            int n = rb(o++); bool raw = n & 0x80; n &= 0x7F;
            if (!n) break;
            for (int k = 0; k < n && i < 216; k++, i++) { int b = rb(raw ? o + k : o); v[i] = (uint16_t)(half ? v[i] | b << 8 : b); }
            o += raw ? n : 1;
        }
}

/* ---- small picture tools ---- */
typedef struct { int w, h; uint32_t *px; } Pic;           /* ARGB, alpha 0 or 255 */

static void blend(uint32_t *d, uint32_t s)                /* s over an opaque d, or over a clear one */
{
    uint32_t a = s >> 24;
    if (a == 255 || !(*d >> 24)) { if (a) *d = s; return; }
    if (!a) return;
    uint32_t r = 0;
    for (int k = 0; k < 24; k += 8) r |= (((s >> k & 255) * a + (*d >> k & 255) * (255 - a) + 127) / 255) << k;
    *d = (*d & BLACK) | r;
}
static void box(uint32_t *c, int x0, int y0, int x1, int y1, uint32_t rgb)          /* in one cell's picture */
{
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > CS) x1 = CS;
    if (y1 > CS) y1 = CS;
    for (int y = y0; y < y1; y++) for (int x = x0; x < x1; x++) c[y * CS + x] = rgb;
}
/* part (x, y, w, h) of a picture reduced (area average) or enlarged into (dx, dy, dw, dh) of a cell */
static void fit(uint32_t *c, const Pic *p, int x, int y, int w, int h, int dx, int dy, int dw, int dh)
{
    for (int j = 0; j < dh; j++) for (int i = 0; i < dw; i++) {
        float x0 = (float)x + (float)i * (float)w / (float)dw, x1 = (float)x + (float)(i + 1) * (float)w / (float)dw;
        float y0 = (float)y + (float)j * (float)h / (float)dh, y1 = (float)y + (float)(j + 1) * (float)h / (float)dh;
        float s[3] = { 0, 0, 0 }, n = 0, t = 0;
        for (int b = (int)y0; b < p->h && (float)b < y1 - 1e-4f; b++) {
            float hy = ((float)b + 1 < y1 ? (float)b + 1 : y1) - ((float)b > y0 ? (float)b : y0);
            for (int a = (int)x0; a < p->w && (float)a < x1 - 1e-4f; a++) {
                float k = hy * (((float)a + 1 < x1 ? (float)a + 1 : x1) - ((float)a > x0 ? (float)a : x0));
                uint32_t v = p->px[b * p->w + a];
                t += k;
                if (v >> 24) { n += k; for (int q = 0; q < 3; q++) s[q] += k * (float)(v >> (8 * q) & 255); }
            }
        }
        if (n <= 0 || dx + i < 0 || dx + i >= CS || dy + j < 0 || dy + j >= CS) continue;
        uint32_t v = (uint32_t)(n / t * 255.f + .5f) << 24;
        for (int q = 0; q < 3; q++) v |= (uint32_t)(s[q] / n + .5f) << (8 * q);
        blend(&c[(dy + j) * CS + dx + i], v);
    }
}
static void turned(uint32_t *dst, const uint32_t *src, int n)    /* a cell's picture turned n x 90 degrees clockwise, over dst */
{
    for (int y = 0; y < CS; y++) for (int x = 0; x < CS; x++) {
        int a = x, b = y;                                        /* where this pixel comes from */
        for (int k = 0; k < n; k++) { int t = a; a = b; b = CS - 1 - t; }
        blend(&dst[y * CS + x], src[b * CS + a]);
    }
}

/* ---- the 256 x 192 screen a figure is put together on ---- */
static uint32_t s_scr[192 * 256];
static uint8_t  s_til[MAX_TILES][64]; static int s_ntil;
static uint32_t s_pal[16];                                       /* sprite colors */

static void put_tile(int x, int y, int t, bool fx, bool fy)
{
    if (t < 0 || t >= s_ntil) return;
    for (int j = 0; j < 8; j++) for (int i = 0; i < 8; i++) {
        int v = s_til[t][(fy ? 7 - j : j) * 8 + (fx ? 7 - i : i)], sx = x + i, sy = y + j;
        if (v && sx >= 0 && sx < 256 && sy >= 0 && sy < 192) s_scr[sy * 256 + sx] = s_pal[v];
    }
}
static void put_frame(long table, int frame, int x, int y)       /* LABEL_5853; the first sprite is on top */
{
    long p = table + 2 * frame, o = table / 0x4000 * 0x4000 + (rw(p) & 0x3FFF);
    int n = rb(o);
    if (n > 64) return;
    for (int i = n - 1; i >= 0; i--)
        put_tile(x + (int8_t)rb(o + 1 + n + 2 * i), y + 1 + (int8_t)rb(o + 1 + i), rb(o + 2 + n + 2 * i), false, false);
}
static void sprite_colors(long o)                                /* 8 colors of the figure after the game's 8 fixed ones (LABEL_6DF7) */
{
    static const uint8_t fixed[8] = { 0, 0x00, 0x3F, 0x30, 0x38, 0x03, 0x0B, 0x0F };
    for (int i = 0; i < 8; i++) { s_pal[i] = sms_rgb(fixed[i]); s_pal[8 + i] = sms_rgb(rb(o + i)); }
}
/* what was drawn, cut to its size (p->px: malloc) */
static bool cut_out(Pic *p)
{
    int x0 = 256, y0 = 192, x1 = 0, y1 = 0;
    for (int y = 0; y < 192; y++) for (int x = 0; x < 256; x++) if (s_scr[y * 256 + x]) {
        if (x < x0) x0 = x;
        if (x >= x1) x1 = x + 1;
        if (y < y0) y0 = y;
        if (y >= y1) y1 = y + 1;
    }
    p->px = NULL;
    if (x1 <= x0 || !(p->px = malloc((size_t)(x1 - x0) * (size_t)(y1 - y0) * 4))) return false;
    p->w = x1 - x0; p->h = y1 - y0;
    for (int y = 0; y < p->h; y++) memcpy(p->px + y * p->w, s_scr + (y0 + y) * 256 + x0, (size_t)p->w * 4);
    return true;
}

/* ---- people and monsters ---- */
#define PERSON 0x80                                              /* who: a monster's number, or PERSON + a person's */
#define N_MONSTERS 0x4A

/* the persons on event cells (no battle): the game's scripts name them, not a table; the floors are the same in every ROM */
static const struct { uint8_t floor, pos, who; } k_people[] = {
    { 0x00, 0xE3, PERSON + 0x3A },                               /* Odin, turned to stone */
    { 0x01, 0xB2, 0x2E }, { 0x14, 0x41, 0x2E }, { 0x21, 0x94, 0x2E },    /* the robots that ask for the pass */
    { 0x01, 0xE9, 0x16 }, { 0x15, 0x55, PERSON + 0x0F }, { 0x15, 0xA1, PERSON + 0x29 }, { 0x15, 0xC8, 0x47 },
    { 0x22, 0x24, 0x31 }, { 0x2A, 0xDB, 0x2B }, { 0x34, 0xC3, 0x1B }, { 0x35, 0xC2, 0x3E } };

/* the part of a figure the map shows: the head, or all of a small one (x, y, w, h in its picture); tall = the height
   of the picture it is for (0 = any): the Korean version has smaller dragons and a smaller Titan */
static const struct { uint8_t who, tall, x, y, w, h; } k_head[] = {
    { 0x47, 0, 4, 0, 22, 22 }, { 0x3E, 0, 4, 0, 22, 22 }, { 0x18, 0, 12, 0, 20, 20 }, { 0x23, 0, 12, 0, 20, 20 }, { 0x2A, 0, 12, 0, 20, 20 },
    { 0x0D, 0, 0, 0, 48, 37 }, { 0x0B, 0, 0, 0, 46, 48 }, { 0x43, 0, 8, 0, 30, 30 }, { 0x12, 0, 2, 0, 26, 26 }, { 0x11, 0, 0, 0, 31, 16 },
    { 0x3C, 0, 0, 18, 38, 38 }, { 0x3C, 80, 0, 13, 28, 28 }, { 0x45, 0, 0, 18, 38, 38 }, { 0x45, 80, 0, 13, 28, 28 }, { 0x08, 0, 6, 0, 24, 24 },
    { 0x2C, 0, 4, 0, 20, 20 }, { 0x22, 0, 6, 0, 24, 24 }, { 0x42, 0, 14, 0, 30, 30 }, { 0x42, 104, 9, 0, 30, 30 }, { 0x2E, 0, 4, 0, 24, 24 },
    { 0x16, 0, 0, 0, 64, 56 }, { 0x31, 0, 4, 0, 24, 24 }, { 0x2B, 0, 2, 0, 20, 24 }, { 0x1B, 0, 2, 0, 20, 24 },
    { PERSON + 0x3A, 0, 9, 0, 22, 22 }, { PERSON + 0x0F, 0, 6, 0, 20, 20 }, { PERSON + 0x29, 0, 6, 0, 20, 20 } };

int ps_mapart_who(int floor, int pos, int monster)
{
    if (!s_ready) return 0;
    if (monster > 0 && monster < N_MONSTERS) return monster;
    for (unsigned i = 0; i < sizeof k_people / sizeof k_people[0]; i++)
        if (k_people[i].floor == floor && k_people[i].pos == pos) return k_people[i].who;
    return 0;
}

static bool figure(int who, Pic *p)
{
    memset(s_scr, 0, sizeof s_scr);
    if (who & PERSON) {                                          /* LABEL_617D */
        long t = s_person + 2 * (who & 0x7F), q = s_person_pic + 8 * rb(t + 1);
        sprite_colors(s_person_col + 8 * rb(t));
        s_ntil = tiles_figure(at(rb(q + 5), rw(q + 6)), s_til);
        put_frame(s_frames, rb(q + 1), rb(q + 3), rb(q + 2));
        return cut_out(p);
    }
    long m = s_monster + 32 * who, sc = s_scene + 24 * rb(m + 19);       /* LABEL_5FFE, LABEL_60FD */
    sprite_colors(m + 8);
    s_ntil = tiles_figure(at(rb(m + 16), rw(m + 17)), s_til);
    int rows = rb(sc + 17), cols = rb(sc + 18), place = rw(sc + 15) - 0xD000;
    if (rows && cols && rows <= 24 && cols <= 32) {              /* the body's background tiles (LABEL_615A) */
        long o = at(0x18, rw(sc + 13));
        for (int j = 0; j < rows; j++) for (int i = 0; i < cols; i++, o += 2) {
            int v = rw(o);
            if (v & 0xFF) put_tile((place / 2 % 32 + i) * 8, (place / 64 + j) * 8, (v & 0x1FF) - 0x100, v >> 9 & 1, v >> 10 & 1);
        }
    }
    put_frame(s_frames2, rb(sc + 20), rb(sc + 22), rb(sc + 21));                            /* body, then the arm in front of it */
    if (rb(sc + 1)) put_frame(s_frames2, rb(sc + 1), rb(sc + 3), rb(sc + 2));
    return cut_out(p);
}

/* the head as a cell's picture on a clear ground, NULL = none; made once */
static const uint32_t *head(int who)
{
    static uint32_t *made[256]; static bool tried[256];
    who &= 0xFF;
    if (tried[who]) return made[who];
    tried[who] = true;
    Pic p;
    if (!figure(who, &p)) return NULL;
    int w = p.w < 24 ? p.w : 24, h = p.h < w ? p.h : w, x = (p.w - w) / 2, y = 0;      /* the top of the figure, if not in the list */
    for (unsigned i = 0; i < sizeof k_head / sizeof k_head[0]; i++)
        if (k_head[i].who == who && (!k_head[i].tall || k_head[i].tall == p.h)) { x = k_head[i].x; y = k_head[i].y; w = k_head[i].w; h = k_head[i].h; }
    if (x + w > p.w) w = p.w - x;
    if (y + h > p.h) h = p.h - y;
    if (w > 0 && h > 0 && (made[who] = calloc(CS * CS, 4)) != NULL) {
        int room = CS - 4, dw = w >= h ? room : room * w / h, dh = h >= w ? room : room * h / w;
        fit(made[who], &p, x, y, w, h, 2 + (CS - 2 - dw) / 2, 2 + (CS - 2 - dh) / 2, dw, dh);
    }
    free(p.px);
    return made[who];
}

/* the treasure chest, closed / open, with a black rim (it is brown, like some floors) */
static const uint32_t *chest(bool open)
{
    static uint32_t made[2][CS * CS]; static bool tried;
    if (!tried) {
        tried = true;
        for (int k = 0; k < 2; k++) {
            Pic p;
            memset(s_scr, 0, sizeof s_scr);
            sprite_colors(s_chest_col);
            s_ntil = tiles_figure(s_chest_til, s_til);
            put_frame(s_frames, s_chest_frame[k], 100, 80);
            if (!cut_out(&p)) continue;
            static uint32_t one[CS * CS]; memset(one, 0, sizeof one);
            int dw = CS - 8, dh = dw * p.h / p.w;
            fit(one, &p, 0, 0, p.w, p.h, 5, CS - 8 - dh, dw, dh);
            for (int y = 0; y < CS; y++) for (int x = 0; x < CS; x++) {
                bool near = false;
                for (int j = -2; j <= 2 && !near; j++) for (int i = -2; i <= 2 && !near; i++)
                    near = y + j >= 0 && y + j < CS && x + i >= 0 && x + i < CS && one[(y + j) * CS + x + i] >> 24 > 127;
                if (near) made[k][y * CS + x] = BLACK;
                blend(&made[k][y * CS + x], one[y * CS + x]);
            }
            free(p.px);
        }
    }
    return made[open];
}

/* ---- the cells that depend on the floor's colors ---- */
enum { C_WALL, C_GHOST, C_SEEN, C_WALKED, C_UP, C_DOWN = C_UP + 4, C_DOOR = C_DOWN + 4, C_LOCKED = C_DOOR + 2, C_MAGIC = C_LOCKED + 2,
       C_N = C_MAGIC + 2 };
typedef struct { int set; unsigned used; uint32_t px[C_N][CS * CS]; } Look;

static void bricks(uint32_t *c, const uint32_t col[8], bool ghost, uint32_t floor)
{
    const int h = CS / 4, w = CS / 2;
    box(c, 0, 0, CS, CS, ghost ? floor : col[1]);
    for (int r = 0; r < 4; r++) {
        int y = r * h;
        if (!ghost) { box(c, 0, y, CS, y + 2, col[4]); box(c, 0, y + h - 4, CS, y + h - 2, col[0]); }
        for (int x = r & 1 ? w / 2 : 0; x < CS; x += w) {
            box(c, x, y, x + 2, y + h, ghost ? col[1] : BLACK);
            if (!ghost) box(c, x + 2, y, x + 4, y + h - 2, col[4]);
        }
        box(c, 0, y + h - 2, CS, y + h, ghost ? col[1] : BLACK);
    }
}
static void arrow(uint32_t *c, bool up)                          /* a triangle with a rim, in the middle */
{
    for (int pass = 0; pass < 2; pass++) {
        int w = pass ? 22 : 32, h = w / 2, y0 = CS / 2 - h / 2 + (pass ? 0 : up ? -1 : 1);
        for (int i = 0; i < h; i++) { int y = up ? y0 + i : y0 + h - 1 - i; box(c, CS / 2 - 1 - i, y, CS / 2 + 1 + i, y + 1, pass ? WHITE : BLACK); }
    }
}
static void padlock(uint32_t *c)
{
    box(c, 17, 11, 31, 25, BLACK); box(c, 19, 13, 29, 25, WHITE); box(c, 22, 16, 26, 25, BLACK);      /* the bow */
    box(c, 13, 21, 35, 37, BLACK); box(c, 15, 23, 33, 35, WHITE); box(c, 23, 26, 25, 32, BLACK);      /* the body, the keyhole */
}

static const Look *look(int floor)
{
    static Look *s_look[2]; static unsigned clock;
    int set = ps_mapart_colors(floor), k;
    for (k = 0; k < 2; k++) if (s_look[k] && s_look[k]->set == set) { s_look[k]->used = ++clock; return s_look[k]; }
    k = !s_look[0] ? 0 : !s_look[1] ? 1 : s_look[1]->used < s_look[0]->used;
    if (!s_look[k] && !(s_look[k] = malloc(sizeof *s_look[k]))) return NULL;
    Look *l = s_look[k];
    l->set = set; l->used = ++clock;
    uint32_t col[8];
    for (int i = 0; i < 8; i++) col[i] = sms_rgb(rb(s_sets + 8 * set + i));
    /* the floor is darker than in the 3D view: the way stands out from walls of the same color (a black
       floor, the ice caves', takes the walls' color); cells only seen are darker still, but never as dark
       as what is unknown (the dark blue caves) */
    uint32_t base = (col[6] & 0xFFFFFF) ? col[6] : shade(col[1], 140), walked = at_least(shade(base, 140), 46), seen = at_least(shade(base, 76), 27);
    bricks(l->px[C_WALL], col, false, 0);
    bricks(l->px[C_GHOST], col, true, seen);
    for (int i = 0; i < 2; i++) {
        uint32_t *c = l->px[i ? C_WALKED : C_SEEN];
        box(c, 0, 0, CS, CS, i ? walked : seen); box(c, 0, 0, CS, 2, BLACK); box(c, 0, 0, 2, CS, BLACK);
    }
    /* what is in the wall: the game's picture in a black frame, its foot towards the way */
    static uint8_t til[MAX_TILES][64];
    int nt = tiles_walls(at(rb(s_views + 36), rw(s_views + 37)), til);
    for (int f = 0; f < 5; f++) {                                /* stairs up, down, door, locked, magic */
        static uint32_t px[144 * 96], up[CS * CS];
        uint16_t map[12 * 18] = { 0 };
        front_map(f, map);
        for (int i = 0; i < 12 * 18; i++) {
            int v = map[i], t = v & 0x1FF;
            for (int y = 0; y < 8; y++) for (int x = 0; x < 8; x++)
                px[(i / 12 * 8 + y) * 96 + i % 12 * 8 + x] = t < nt ? col[til[t][(v & 0x400 ? 7 - y : y) * 8 + (v & 0x200 ? 7 - x : x)] & 7] : BLACK;
        }
        Pic p = { 96, 144, px };
        memset(up, 0, sizeof up);
        box(up, 9, 0, 39, CS, BLACK);
        fit(up, &p, 6, 8, 84, 134, 12, 3, 24, CS - 6);
        for (int n = 0; n < (f < 2 ? 4 : 2); n++) {
            uint32_t *c = l->px[(f == 0 ? C_UP : f == 1 ? C_DOWN : f == 2 ? C_DOOR : f == 3 ? C_LOCKED : C_MAGIC) + n];
            memcpy(c, l->px[C_WALL], sizeof l->px[0]);
            turned(c, up, n);
            if (f < 2) arrow(c, f == 0);
            else if (f == 3) padlock(c);
            else if (f == 4) { box(c, 11, 10, 37, 38, col[1]); fit(c, &p, 17, 38, 22, 24, 12, 11, 24, 26); }    /* one of its two lion's heads, as big as in the game */
        }
    }
    return l;
}

/* ---- the signs on a cell ---- */
static void line_x(uint32_t *c, int r, uint32_t rgb)             /* a cross, 2 r + 1 thick */
{
    for (int i = 10 - (r > 3 ? 2 : 0); i < CS - 8 + (r > 3 ? 2 : 0); i++) { box(c, i - r, i, i + r + 1, i + 1, rgb); box(c, CS + 1 - i - r, i, CS + 2 - i + r, i + 1, rgb); }
}
static void exclamation(uint32_t *c)
{
    box(c, 18, 5, 32, 30, BLACK); box(c, 21, 8, 29, 27, YELLOW);
    box(c, 18, 31, 32, 45, BLACK); box(c, 21, 34, 29, 42, YELLOW);
}
static void check_mark(uint32_t *c, int x, int y, int s)         /* s = its size */
{
    for (int pass = 0; pass < 2; pass++) {
        int r = pass ? 0 : 3;
        for (int i = 0; i < s; i++) {
            int yy = i < s / 3 ? y + s / 2 + i : y + s / 2 + s / 3 - (i - s / 3), t = 5;
            box(c, x + i - r, yy - r, x + i + 2 + r, yy + t + r, pass ? WHITE : BLACK);
        }
    }
}

void ps_mapart_cell(uint32_t *img, int w, int x, int y, int floor, const ArtCell *a)
{
    const Look *l = s_ready ? look(floor) : NULL;
    if (!l) return;
    static uint32_t c[CS * CS];
    int n = a->turn & 3, i = a->walked ? C_WALKED : C_SEEN;
    switch (a->k) {
    case K_WALL:   i = C_WALL; break;
    case K_SECRET: i = C_GHOST; break;
    case K_UP:     i = C_UP + n; break;
    case K_DOWN:   i = C_DOWN + n; break;
    case K_DOOR:   i = C_DOOR + (n & 1); break;                  /* a door has two sides: lying or upright is enough */
    case K_LOCKED: i = C_LOCKED + (n & 1); break;
    case K_MAGIC:  i = C_MAGIC + (n & 1); break;
    default: break;
    }
    memcpy(c, l->px[i], sizeof c);
    if (a->k == K_PIT) { line_x(c, 5, BLACK); line_x(c, 2, YELLOW); }
    else if (a->k == K_CHEST || a->k == K_CHEST_OPEN) { const uint32_t *p = chest(a->k == K_CHEST_OPEN); for (int k = 0; k < CS * CS; k++) blend(&c[k], p[k]); }
    else if (a->k == K_EVENT || a->k == K_EVENT_DONE) {
        const uint32_t *p = a->who ? head(a->who) : NULL;
        bool done = a->k == K_EVENT_DONE;
        if (p) for (int k = 0; k < CS * CS; k++) blend(&c[k], done ? (p[k] >> 24) * 110 / 255 << 24 | (p[k] & 0xFFFFFF) : p[k]);
        else if (!done) exclamation(c);
        if (done) { if (p) check_mark(c, 24, 18, 20); else check_mark(c, 10, 8, 28); }
    }
    if (a->exit) {                                               /* "E" in the corner */
        box(c, 0, 0, 18, 20, BLACK); box(c, 4, 3, 7, 17, WHITE);
        for (int k = 0; k < 3; k++) box(c, 4, 3 + k * 11 / 2, k == 1 ? 13 : 15, 6 + k * 11 / 2, WHITE);
    }
    for (int k = 0; k < CS; k++) memcpy(img + (y + k) * w + x, c + k * CS, CS * 4);
}

void ps_mapart_party(uint32_t *img, int w, int x, int y, int dir)
{
    for (int pass = 0; pass < 2; pass++)
        for (int j = 0; j < CS; j++) for (int i = 0; i < CS; i++) {
            int r = pass ? 0 : 3;                                /* the black rim first */
            int u = dir & 1 ? j : i, v = dir == 0 ? j : dir == 2 ? CS - 1 - j : dir == 3 ? i : CS - 1 - i;     /* across, from the tip */
            int half = v < 25 + r ? v - 6 + r : 7 + r;           /* head, then shaft */
            int d = u < CS / 2 ? CS / 2 - 1 - u : u - CS / 2;
            if (v >= 6 - r && v < 42 + r && d < half && d < 20 + r) img[(y + j) * w + x + i] = pass ? WHITE : BLACK;
        }
}
