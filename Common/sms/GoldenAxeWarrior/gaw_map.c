/*
 * gaw_map.c - Golden Axe Warrior maps: HUD MAP tab, side panel, save-slot preview (found in the ROM
 * 2026-12-10; details in Docs/notes/golden-axe-warrior.md).
 *
 * Rooms: 512 screens of 16 x 10 metatiles (16 x 16 px; the playfield is 256 x 160, the status bar below).
 * Room n (RAM $C0B9, 16-bit): pointer bank 8 + (2n >> 8), word at $8000 + (2n & $FF) -> RLE data ($0C00:
 * byte 0 = end, n < $80 = the next byte n times, n >= $80 = n & $7F literal bytes) -> RAM $DC00 (160
 * bytes, rows of 16). Rooms 0-255 = outside ($C0BA = 0): the overworld = rows 1-15, columns 0-14 (15 x 15
 * screens); row 0 and column 15 = houses, shops and caves (area 1). Rooms 256-511 = the labyrinths, also
 * rows 1-15 x columns 0-14.
 * Area $C040 ($175F): 0 overworld, 1 inside (room < 16 or column 15), 2 labyrinth. Area set = bank $0F - area:
 * $8000 = 16 background colours, $8010 = the tiles (4 planes RLE, $032A, to VRAM 0), then the metatiles
 * (RLE with stride 2, $0C00 C = 2: tile numbers, then the attribute bytes) -> RAM $C900, 8 bytes each =
 * name-table words top left, top right, bottom left, bottom right. Labyrinth n ($C037 = 1..10) colours =
 * bank 5 $BEB8 + 16 n ($BE78; rooms in the list $BF68 are dark (all black) without a light, not drawn so).
 * Labyrinths: entered from the overworld by room scripts (bank 2 $B762 + 2 * room, one per room) calling
 * $6560 with E = 1..10, start room = $100 + byte $6589[E]. The rooms of each labyrinth are found here as
 * the game connects them: doors (frames: top row 0 col 6 = $28, bottom row 9 col 7 = $80 / $00, left col 0
 * row 3 = $13, right col 15 row 3 = $1D; both rooms need the frame) and stairs (room scripts `ld e,room ;
 * call $5CFB`). 4 rooms belong to none (not shown).
 * Explored: a room is explored when the hero has been in it (game state $C01D = $0C, playing). Its live
 * layout ($DC00: opened doors, burnt / cut secrets) is kept too and drawn instead of the ROM's. Kept per
 * save slot (3 slots: RAM $C0B0-$C2FF <-> battery RAM $0400 + $400 n): [insn_hooks] save $742A (DE =
 * $8400 + $400 n), load $15F9 (HL = the same), New Game $2440. File "<save>.gawmap".
 * Hero: object $C300, Y = $C311, X = $C313 (pixels in the room).
 * Slot preview: the slot menus (title LOAD DATA, the save NPC) both run $7744 (cursor $C0A0, entries $C0A1 =
 * 3) every frame; [insn_hooks] $7744 notes the frame. The NPC's menu = state $16 with person $C0A7 = 0.
 * Towns: the nine villages that the dialogue names, by their overworld room (k_towns; the lines are keyed by
 * the room a house was entered from, $C0BB). The starting village is never named.
 * Labyrinth entrances: the overworld room scripts' `ld bc,pos ; ld e,lab ; call $6560` (pos = name-table
 * offset: row pos / 64, column (pos % 64) / 2, in 8 px). A badge with the number is drawn once the labyrinth
 * has been entered (or with MAP REVEAL): yellow, green when its crystal ($C0CE + n bit 7) is taken.
 * Teleport (gaw_qol.c): with the hero playing on the overworld, confirm in the single-room zoom on a
 * visited town or an entrance with a badge (and visited) asks, confirm again goes. The arrival spot
 * (gaw_map_tp_spot) is a 16 x 16 px place free of solid tiles (name-table bits $A0, as the game's own push
 * checks) that connects to the room's edge: nearest the middle, or below the doorway at an entrance.
 * Test env: GAW_MAP_LOG=1, GAW_MAP_PPM=<file> + GAW_MAP_FRAME=n (the world overview), GAW_HUD_KEYS.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "hud.h"
#include "safe_file.h"
#include "sms_runtime.h"

extern uint8_t *glue_rom_image(size_t *size);
extern const char *glue_save_path(void);
extern const uint8_t *glue_sram_image(size_t *size);

#define NROOM   512
#define RW      256                                 /* room picture */
#define RH      160
#define NSET    4                                   /* 0 = the game being played, 1..3 = save slots */
#define NLAB    10
#define OVW     64                                  /* overview: pixels per room (4 x 4 px per metatile) */
#define OVH     40

#define BG      0xFF0A1024u
#define BOX     0xFF141E3Cu
#define FRAME   0xFF3C6EA0u
#define WHITE   0xFFFFFFFFu
#define GREY    0xFF8C96AAu
#define CYAN    0xFF60D0FFu
#define YEL     0xFFFFE040u
#define FOG     0xFF161A24u
#define RED     0xFFFF5050u

int gaw_map_reveal;                                 /* option MAP REVEAL: 0 explored, 1 whole map */

static const uint8_t *s_rom; static size_t s_rom_n;
static uint8_t  s_vram[3][0x4000], s_meta[3][0x800];
static uint32_t s_pal[3][16], s_labpal[NLAB + 1][16];
static uint8_t  s_tpl[NROOM][160];                  /* the ROM layouts */
static int8_t   s_lab[256];                         /* labyrinth room -> labyrinth 1..10, 0 = none */
static struct { int room, x, y; } s_ent[NLAB + 1];  /* labyrinth n's entrance: overworld room (-1 = none), pixel */

typedef struct { uint8_t seen[NROOM]; uint8_t has[NROOM]; uint8_t cells[NROOM][160]; } Set;
static Set      s_set[NSET];
static bool     s_used[NSET];                       /* slot n has map data */
static bool     s_dirty;
static uint32_t s_ver = 1;                          /* changes when a whole set changes (load, new game, save, MAP REVEAL) */
static uint32_t s_rver[NROOM];                      /* changes when room r of the live set changes */

static uint8_t rom(size_t o) { return o < s_rom_n ? s_rom[o] : 0; }
static int bank_off(int bank, int addr) { return bank * 0x4000 + (addr & 0x3FFF); }

/* ---- ROM decoding ---- */
static int rle(int p, uint8_t *out, int n, int stride, int nout)
{
    for (int k = 0; k < stride; k++)
        for (int o = k;;) {
            int c = rom((size_t)p++);
            if (!c) break;
            if (c & 0x80) { for (int i = 0; i < (c & 0x7F); i++, o += stride) { uint8_t b = rom((size_t)p++); if (o < nout) out[o] = b; } }
            else { uint8_t b = rom((size_t)p++); for (int i = 0; i < c; i++, o += stride) if (o < nout) out[o] = b; }
        }
    (void)n;
    return p;
}
static uint32_t sms_col(uint8_t x)
{
    return 0xFF000000u | (uint32_t)((x & 3) * 85) << 16 | (uint32_t)(((x >> 2) & 3) * 85) << 8 | (uint32_t)(((x >> 4) & 3) * 85);
}
static int area_of(int room) { return room >= 256 ? 2 : (room < 16 || (room & 15) == 15) ? 1 : 0; }
static bool on_world(int room) { return room >= 16 && room < 256 && (room & 15) != 15; }
static int lab_of(int room) { return room >= 256 ? s_lab[room - 256] : 0; }

static void decode_rom(void)
{
    for (int a = 0; a < 3; a++) {
        int b = 0x0F - a, p = bank_off(b, 0x8010);
        for (int i = 0; i < 16; i++) s_pal[a][i] = sms_col(rom((size_t)bank_off(b, 0x8000 + i)));
        p = rle(p, s_vram[a], 0, 4, 0x4000);
        rle(p, s_meta[a], 0, 2, 0x800);
    }
    for (int n = 0; n <= NLAB; n++)
        for (int i = 0; i < 16; i++) s_labpal[n][i] = sms_col(rom((size_t)bank_off(5, 0xBEB8 + 16 * n + i)));
    for (int r = 0; r < NROOM; r++) {
        int b = 8 + (r * 2 >> 8), o = bank_off(b, 0x8000 + ((r * 2) & 0xFF));
        int ptr = rom((size_t)o) | rom((size_t)o + 1) << 8;
        memset(s_tpl[r], 0, 160);
        rle(bank_off(b, ptr), s_tpl[r], 0, 1, 160);
    }
    /* labyrinths: doors + stairs from the 10 start rooms */
    static uint16_t link[256][8]; static int nl[256];
    memset(nl, 0, sizeof nl);
    #define ADDLINK(a, b) do { if (nl[a] < 8) link[a][nl[a]++] = (uint16_t)(b); } while (0)
    for (int i = 0; i < 256; i++) {
        int room = 256 + i, t = rom((size_t)bank_off(2, 0xB762 + 2 * room)) | rom((size_t)bank_off(2, 0xB762 + 2 * room + 1)) << 8;
        if (t < 0x8000 || t == 0xB761) continue;
        for (int k = 0; k < 40; k++) {
            int o = bank_off(2, t + k);
            if (rom((size_t)o) == 0xC9) break;
            if (rom((size_t)o) == 0x1E && rom((size_t)o + 2) == 0xCD && rom((size_t)o + 3) == 0xFB && rom((size_t)o + 4) == 0x5C) {
                int to = rom((size_t)o + 1);
                ADDLINK(i, to); ADDLINK(to, i);
            }
        }
    }
    for (int l = 0; l <= NLAB; l++) s_ent[l].room = -1;
    for (int o = 16; o < 256; o++) {
        int t = rom((size_t)bank_off(2, 0xB762 + 2 * o)) | rom((size_t)bank_off(2, 0xB762 + 2 * o + 1)) << 8;
        if (!on_world(o) || t < 0x8000 || t == 0xB761) continue;
        for (int k = 0; k < 40; k++) {
            int q = bank_off(2, t + k);
            if (rom((size_t)q) == 0xC9) break;
            int l = rom((size_t)q + 4);
            if (rom((size_t)q) == 0x01 && rom((size_t)q + 3) == 0x1E && l >= 1 && l <= NLAB && rom((size_t)q + 5) == 0xCD &&
                rom((size_t)q + 6) == 0x60 && rom((size_t)q + 7) == 0x65) {
                int pos = rom((size_t)q + 1) | rom((size_t)q + 2) << 8;
                s_ent[l].room = o; s_ent[l].x = (pos % 64) / 2 * 8 + 8; s_ent[l].y = pos / 64 * 8 + 8;
            }
        }
    }
    memset(s_lab, 0, sizeof s_lab);
    for (int l = 1; l <= NLAB; l++) {
        int start = rom((size_t)0x6589 + l), st[256], ns = 0;
        if (s_lab[start]) continue;
        st[ns++] = start;
        while (ns) {
            int i = st[--ns];
            if (s_lab[i]) continue;
            s_lab[i] = (int8_t)l;
            const uint8_t *c = s_tpl[256 + i];
            int y = i >> 4, x = i & 15;
            bool up = c[6] == 0x28, dn = c[9 * 16 + 7] == 0x80 || c[9 * 16 + 7] == 0, lf = c[3 * 16] == 0x13, rt = c[3 * 16 + 15] == 0x1D;
            int bu = y > 1 ? s_tpl[256 + i - 16][9 * 16 + 7] : 0x11;        /* the room above: its bottom door */
            if (up && (bu == 0x80 || bu == 0) && ns < 255) st[ns++] = i - 16;
            if (dn && y < 15 && s_tpl[256 + i + 16][6] == 0x28 && ns < 255) st[ns++] = i + 16;
            if (lf && x > 0 && s_tpl[256 + i - 1][3 * 16 + 15] == 0x1D && ns < 255) st[ns++] = i - 1;
            if (rt && x < 14 && s_tpl[256 + i + 1][3 * 16] == 0x13 && ns < 255) st[ns++] = i + 1;
            for (int k = 0; k < nl[i] && ns < 255; k++) st[ns++] = link[i][k];
        }
    }
}

/* one room (layout `cells`) into a 256 x 160 picture */
static void render_room(int room, const uint8_t *cells, uint32_t *out, int ostride)
{
    int a = area_of(room), l = lab_of(room);
    const uint32_t *pal = a == 2 && l ? s_labpal[l] : s_pal[a];
    const uint8_t *v = s_vram[a], *m = s_meta[a];
    for (int cy = 0; cy < 10; cy++)
        for (int cx = 0; cx < 16; cx++) {
            const uint8_t *mt = m + cells[cy * 16 + cx] * 8;
            for (int q = 0; q < 4; q++) {
                int lo = mt[q * 2], hi = mt[q * 2 + 1], t = lo | (hi & 1) << 8;
                for (int y = 0; y < 8; y++) {
                    const uint8_t *r = v + ((t * 32 + ((hi & 4) ? 7 - y : y) * 4) & 0x3FFF);
                    uint32_t *d = out + (size_t)(cy * 16 + (q >> 1) * 8 + y) * ostride + cx * 16 + (q & 1) * 8;
                    for (int x = 0; x < 8; x++) {
                        int b = (hi & 2) ? x : 7 - x;
                        d[x] = pal[(r[0] >> b & 1) | (r[1] >> b & 1) << 1 | (r[2] >> b & 1) << 2 | (r[3] >> b & 1) << 3];
                    }
                }
            }
        }
}

/* ---- town names and labyrinth entrances ---- */
static const struct { uint8_t room; const char *name; } k_towns[] = {
    { 0x22, "NUMIBI" }, { 0x2E, "EREN" }, { 0x4C, "SID" }, { 0x55, "KARI-KARI" }, { 0x57, "DAGORALD" },
    { 0xC7, "SAYLUN" }, { 0xCE, "HALLS" }, { 0xF0, "RIKSAS" }, { 0xFE, "AIRES" } };
static const char *town_of(int room)
{
    for (size_t i = 0; i < sizeof k_towns / sizeof k_towns[0]; i++) if (room == k_towns[i].room) return k_towns[i].name;
    return NULL;
}
static bool any_seen(const Set *s, int m)
{
    for (int r = 256; r < NROOM; r++) if (lab_of(r) == m && s->seen[r]) return true;
    return false;
}
/* the crystals of the game the set belongs to (bit n = labyrinth n): live RAM or the save slot's copy */
static unsigned crystals(const Set *s)
{
    unsigned m = 0;
    int slot = s >= &s_set[1] && s < &s_set[NSET] ? (int)(s - s_set) : 0;
    size_t n = 0; const uint8_t *sram = slot ? glue_sram_image(&n) : NULL;
    if (slot && (!sram || n < 0x400u * (unsigned)(slot + 1))) return 0;
    if (!slot && s != &s_set[0]) return 0;
    for (int i = 1; i <= 9; i++)
        if ((slot ? sram[0x400 * slot + 0xC0CE - 0xC0B0 + i] : sms_read8((uint16_t)(0xC0CE + i))) & 0x80) m |= 1u << i;
    return m;
}
/* bit n = labyrinth n's entrance is shown, bit 16 + n = and its crystal is taken */
static uint32_t marks_of(const Set *s)
{
    uint32_t m = 0; unsigned c = crystals(s);
    for (int l = 1; l <= NLAB; l++)
        if (s_ent[l].room >= 0 && (gaw_map_reveal || any_seen(s, l))) m |= 1u << l | ((c >> l & 1u) << (16 + l));
    return m;
}
/* a badge with labyrinth l's number, centred on (cx, cy), text scale k */
static void badge(uint32_t *pix, int w, int h, int cx, int cy, int l, bool done, int k)
{
    char t[4]; snprintf(t, sizeof t, "%d", l);
    int tw = (int)strlen(t) * 6 * k - k, bw = tw + 4 * k, bh = 11 * k;
    int x = cx - bw / 2, y = cy - bh / 2;
    if (x < 0) x = 0; if (x > w - bw) x = w - bw;
    if (y < 0) y = 0; if (y > h - bh) y = h - bh;
    hud_fill(pix, w, h, x, y, x + bw, y + bh, 0xFF000000u, false);
    hud_fill(pix, w, h, x + k / 2 + 1, y + k / 2 + 1, x + bw - k / 2 - 1, y + bh - k / 2 - 1, done ? 0xFF50E070u : YEL, false);
    hud_text_scaled(pix, w, h, x + 2 * k, y + 2 * k, t, 0xFF000000u, k);
}
/* town name and entrance badge on a room picture (256 x 160) */
static void decorate_room(uint32_t *pix, int room, uint32_t marks)
{
    for (int l = 1; l <= NLAB; l++)
        if (s_ent[l].room == room && (marks >> l & 1)) badge(pix, RW, RH, s_ent[l].x + 10, s_ent[l].y + 22, l, marks >> (16 + l) & 1, 2);
    const char *n = town_of(room);
    if (n) {
        int tw = (int)strlen(n) * 12 - 2, x = (RW - tw) / 2;
        hud_fill(pix, RW, RH, x - 6, 2, x + tw + 6, 22, 0xFF000000u, false);
        hud_text_scaled(pix, RW, RH, x, 5, n, WHITE, 2);
    }
}

/* ---- room pictures: a small cache (room, layout version) ---- */
#define NCACHE 48
typedef struct { int room; uint32_t key; uint32_t use; uint32_t gen; uint32_t pix[RW * RH]; } Pic;
static Pic *s_cache[NCACHE]; static uint32_t s_use;
static const uint8_t *layout(const Set *s, int room) { return s && s->has[room] ? s->cells[room] : s_tpl[room]; }
static uint32_t layout_key(const Set *s, int room)
{
    const uint8_t *c = layout(s, room); uint32_t h = 2166136261u;
    for (int i = 0; i < 160; i++) h = (h ^ c[i]) * 16777619u;
    return h ^ (uint32_t)room * 2654435761u;
}
static Pic *room_pic(const Set *s, int room)
{
    uint32_t marks = 0;
    if (room < 256) {                                 /* the marks of this room (entrances are outside) */
        uint32_t all = marks_of(s);
        for (int l = 1; l <= NLAB; l++) if (s_ent[l].room == room) marks |= all & (1u << l | 1u << (16 + l));
    }
    uint32_t key = layout_key(s, room) ^ marks * 40503u;
    int free_i = -1, old = -1;
    for (int i = 0; i < NCACHE; i++) {
        if (!s_cache[i]) { if (free_i < 0) free_i = i; continue; }
        if (s_cache[i]->room == room && s_cache[i]->key == key) { s_cache[i]->use = ++s_use; return s_cache[i]; }
        if (old < 0 || s_cache[i]->use < s_cache[old]->use) old = i;
    }
    int i = free_i >= 0 ? free_i : old;
    if (!s_cache[i]) { s_cache[i] = malloc(sizeof(Pic)); if (!s_cache[i]) return NULL; s_cache[i]->gen = 0; }
    Pic *p = s_cache[i];
    p->room = room; p->key = key; p->use = ++s_use; p->gen += 7919;
    render_room(room, layout(s, room), p->pix, RW);
    decorate_room(p->pix, room, marks);
    return p;
}

/* ---- overviews: 64 x 40 per room (4 x 4 averages); world 15 x 15, labyrinth = its bounding box ---- */
typedef struct { uint32_t *pix; int m, w, h, x0, y0, cols, rows; uint32_t ver, gen; const Set *set; uint32_t rv[NROOM]; uint32_t marks; } Ov;
static Ov s_ov[2][NLAB + 1];                        /* [0] = live set, [1] = slot preview; [.][0] = world */
static uint32_t s_tmp[RW * RH];
static bool shown(const Set *s, int room) { return gaw_map_reveal || s->seen[room]; }
static void lab_box(int l, int *x0, int *y0, int *cols, int *rows)
{
    int ax = 15, ay = 16, bx = -1, by = -1;
    for (int i = 0; i < 256; i++) if (s_lab[i] == l) {
        int x = i & 15, y = i >> 4;
        if (x < ax) ax = x; if (x > bx) bx = x; if (y < ay) ay = y; if (y > by) by = y;
    }
    if (bx < 0) { ax = 0; ay = 1; bx = 0; by = 1; }
    *x0 = ax; *y0 = ay; *cols = bx - ax + 1; *rows = by - ay + 1;
}
static void ov_room(Ov *o, int room, int cx, int cy)
{
    bool in = o->m == 0 ? on_world(room) : room >= 256 && lab_of(room) == o->m;
    uint32_t *d = o->pix + (size_t)cy * OVH * o->w + cx * OVW;
    if (!in || !shown(o->set, room)) {
        for (int y = 0; y < OVH; y++) for (int x = 0; x < OVW; x++) d[(size_t)y * o->w + x] = in ? FOG : 0xFF000000u;
        return;
    }
    render_room(room, layout(o->set, room), s_tmp, RW);
    for (int y = 0; y < OVH; y++)
        for (int x = 0; x < OVW; x++) {
            unsigned r = 0, g = 0, b = 0;
            for (int yy = 0; yy < 4; yy++) for (int xx = 0; xx < 4; xx++) {
                uint32_t p = s_tmp[(y * 4 + yy) * RW + x * 4 + xx]; r += p >> 16 & 255; g += p >> 8 & 255; b += p & 255; }
            d[(size_t)y * o->w + x] = 0xFF000000u | (r / 16) << 16 | (g / 16) << 8 | b / 16;
        }
    if (o->m == 0)
        for (int l = 1; l <= NLAB; l++)
            if (s_ent[l].room == room && (o->marks >> l & 1))
                badge(o->pix, o->w, o->h, cx * OVW + OVW / 2, cy * OVH + OVH / 2, l, o->marks >> (16 + l) & 1, 4);
}
/* map m (0 world, 1..10 labyrinth) of set s; which = 0 live / 1 preview */
static Ov *overview(int which, int m, const Set *s)
{
    Ov *o = &s_ov[which][m];
    uint32_t marks = m == 0 ? marks_of(s) : 0;
    if (o->pix && o->ver == s_ver && o->set == s && o->marks == marks) {         /* only the rooms of the live set that changed */
        if (s != &s_set[0]) return o;
        bool any = false;
        for (int cy = 0; cy < o->rows; cy++)
            for (int cx = 0; cx < o->cols; cx++) {
                int r = (m ? 256 : 0) + (o->y0 + cy) * 16 + o->x0 + cx;
                if (o->rv[r] != s_rver[r]) { ov_room(o, r, cx, cy); o->rv[r] = s_rver[r]; any = true; }
            }
        if (any) o->gen++;
        return o;
    }
    if (!o->pix) {
        o->m = m;
        if (m == 0) { o->x0 = 0; o->y0 = 1; o->cols = 15; o->rows = 15; }
        else lab_box(m, &o->x0, &o->y0, &o->cols, &o->rows);
        o->w = o->cols * OVW; o->h = o->rows * OVH;
        o->pix = malloc((size_t)o->w * o->h * 4);
        if (!o->pix) return NULL;
    }
    o->set = s; o->marks = marks;
    for (int cy = 0; cy < o->rows; cy++)
        for (int cx = 0; cx < o->cols; cx++) ov_room(o, (m ? 256 : 0) + (o->y0 + cy) * 16 + o->x0 + cx, cx, cy);
    o->ver = s_ver; o->gen++;
    memcpy(o->rv, s_rver, sizeof o->rv);
    return o;
}
static int pct(const Set *s, int m)
{
    int n = 0, t = 0;
    for (int r = 0; r < NROOM; r++) {
        bool in = m == 0 ? on_world(r) : r >= 256 && lab_of(r) == m;
        if (!in) continue;
        t++; n += s->seen[r] != 0;
    }
    return t ? (n * 100 + t - 1) / t : 0;
}

/* ---- the file: "GWM1", then per set: present byte, 512 seen bytes, count, (room u16 + 160 cells) ... ---- */
static void map_path(char *out, size_t n)
{
    const char *sp = glue_save_path();
    out[0] = 0;
    if (!sp || !sp[0]) return;
    snprintf(out, n, "%s", sp);
    size_t l = strlen(out);
    if (l > 4 && !strcmp(out + l - 4, ".sav")) out[l - 4] = 0;
    strncat(out, ".gawmap", n - strlen(out) - 1);
}
static void map_save(void)
{
    if (!s_dirty || getenv("SMS_NO_SAVE")) return;
    char p[1100]; map_path(p, sizeof p);
    if (!p[0]) return;
    FILE *f = safe_fopen_w(p, "wb"); if (!f) return;
    fwrite("GWM1", 1, 4, f);
    for (int s = 0; s < NSET; s++) {
        fputc(s == 0 || s_used[s], f);
        fwrite(s_set[s].seen, 1, NROOM, f);
        int n = 0; for (int r = 0; r < NROOM; r++) n += s_set[s].has[r] != 0;
        fputc(n & 255, f); fputc(n >> 8, f);
        for (int r = 0; r < NROOM; r++) if (s_set[s].has[r]) { fputc(r & 255, f); fputc(r >> 8, f); fwrite(s_set[s].cells[r], 1, 160, f); }
    }
    if (safe_fclose(f, p)) s_dirty = false;
}
static void map_load(void)
{
    char p[1100]; map_path(p, sizeof p);
    if (!p[0]) return;
    FILE *f = fopen(p, "rb"); if (!f) return;
    char m[4];
    if (fread(m, 1, 4, f) == 4 && !memcmp(m, "GWM1", 4))
        for (int s = 0; s < NSET; s++) {
            int pr = fgetc(f); if (pr == EOF) break;
            Set *t = &s_set[s];
            if (fread(t->seen, 1, NROOM, f) != NROOM) break;
            int lo = fgetc(f), hi = fgetc(f); if (hi == EOF) break;
            int n = lo | hi << 8;
            memset(t->has, 0, sizeof t->has);
            for (int i = 0; i < n; i++) {
                int a = fgetc(f), b = fgetc(f); uint8_t c[160];
                if (b == EOF || fread(c, 1, 160, f) != 160) break;
                int r = a | b << 8;
                if (r < NROOM) { t->has[r] = 1; memcpy(t->cells[r], c, 160); }
            }
            if (s) s_used[s] = pr != 0;
        }
    fclose(f);
}

static bool mlog(void) { static int on = -1; if (on < 0) on = getenv("GAW_MAP_LOG") != NULL; return on; }
/* [insn_hooks] $742A (save: `ld hl,$C0B0` after `ex de,hl`, DE = $8400 + $400 n) */
int gaw_map_saved(void)
{
    int de = g_z80.d << 8 | g_z80.e, n = (de - 0x8400) / 0x400 + 1;
    if (n < 1 || n > 3 || (de - 0x8400) % 0x400) return 0;
    s_set[n] = s_set[0]; s_used[n] = true; s_dirty = true; s_ver++;
    if (mlog()) fprintf(stderr, "[gaw_map] saved to slot %d (world %d%% explored)\n", n, pct(&s_set[0], 0));
    map_save();
    return 0;
}
/* [insn_hooks] $15F9 (load: `ld de,$C0B0`, HL = $8400 + $400 n) */
int gaw_map_loaded(void)
{
    int hl = g_z80.h << 8 | g_z80.l, n = (hl - 0x8400) / 0x400 + 1;
    if (n < 1 || n > 3 || (hl - 0x8400) % 0x400) return 0;
    if (s_used[n]) { s_set[0] = s_set[n]; s_dirty = true; s_ver++; }
    if (mlog()) fprintf(stderr, "[gaw_map] loaded slot %d (%s; world %d%% explored)\n", n, s_used[n] ? "its map" : "no map data: kept", pct(&s_set[0], 0));
    map_save();
    return 0;
}
/* [insn_hooks] $2440 (New Game: `xor a` before the start stats) */
int gaw_map_new_game(void)
{
    memset(&s_set[0], 0, sizeof s_set[0]); s_dirty = true; s_ver++;
    if (mlog()) fprintf(stderr, "[gaw_map] new game: map emptied\n");
    map_save();
    return 0;
}
/* [insn_hooks] $7744 (the slot menus' cursor routine, every frame while one is open) */
static uint64_t s_frame, s_menu_frame = (uint64_t)-10;
int gaw_menu(void) { s_menu_frame = s_frame; return 0; }

/* ---- every frame: the room the hero is in ---- */
static int s_room = -1;                             /* -1 = not playing */
static int cur_room(void) { return sms_read8(0xC0B9) | (sms_read8(0xC0BA) & 1) << 8; }
void gaw_map_frame(uint64_t frame)
{
    s_frame = frame;
    if (!s_rom) {
        s_rom = glue_rom_image(&s_rom_n);
        if (!s_rom || s_rom_n < 0x40000) { s_rom = NULL; return; }
        decode_rom();
    }
    s_room = -1;
    if (sms_read8(0xC01D) != 0x0C) return;           /* not playing (title, transitions, menus) */
    int r = cur_room();
    if (sms_read8(0xC040) != area_of(r)) return;
    s_room = r;
    Set *s = &s_set[0];
    /* cells that change more than once during a visit are animation (torches, water ...): those keep the
       ROM's value; a single change (a door opened, a secret burnt / cut) is kept */
    static int vroom = -1; static uint8_t last[160], nchg[160];
    static uint8_t pend[160]; static int stable;           /* a layout is kept once it stayed 40 frames */
    uint8_t c[160]; int same = 0;
    if (r != vroom) { vroom = r; memset(nchg, 0, sizeof nchg); memset(pend, 0xFF, sizeof pend); for (int i = 0; i < 160; i++) last[i] = sms_read8((uint16_t)(0xDC00 + i)); }
    for (int i = 0; i < 160; i++) {
        uint8_t v = sms_read8((uint16_t)(0xDC00 + i));
        if (v != last[i]) { last[i] = v; if (nchg[i] < 255) nchg[i]++; }
        c[i] = nchg[i] >= 2 ? s_tpl[r][i] : v;
        same += c[i] == s_tpl[r][i];
    }
    bool changed = false;
    if (!s->seen[r]) { s->seen[r] = 1; changed = true; if (mlog()) fprintf(stderr, "[gaw_map] %llu room $%03X explored\n", (unsigned long long)frame, r); }
    if (memcmp(pend, c, 160)) { memcpy(pend, c, 160); stable = 0; } else if (stable < 1000) stable++;
    if (stable == 40 && same >= 100 && (!s->has[r] || memcmp(s->cells[r], c, 160))) {
        if (mlog() && s->has[r]) fprintf(stderr, "[gaw_map] %llu room $%03X layout changed (%d cells as the ROM)\n", (unsigned long long)frame, r, same);
        memcpy(s->cells[r], c, 160); s->has[r] = 1; changed = true;
    }
    if (changed) { s_dirty = true; s_rver[r]++; }
    {   /* test: GAW_MAP_PPM=<file> + GAW_MAP_FRAME=n writes the world overview (n) */
        const char *p = getenv("GAW_MAP_PPM"), *f = getenv("GAW_MAP_FRAME");
        if (p && f && (uint64_t)atoll(f) == frame) {
            Ov *o = overview(0, r >= 256 ? lab_of(r) : 0, s);
            FILE *q = o ? fopen(p, "wb") : NULL;
            if (q) {
                fprintf(q, "P6\n%d %d\n255\n", o->w, o->h);
                for (int i = 0; i < o->w * o->h; i++) { uint32_t v = o->pix[i]; uint8_t b[3] = { (uint8_t)(v >> 16), (uint8_t)(v >> 8), (uint8_t)v }; fwrite(b, 1, 3, q); }
                fclose(q);
                fprintf(stderr, "[gaw_map] frame %llu room $%03X: overview -> %s\n", (unsigned long long)frame, r, p);
            }
        }
    }
}

/* ---- drawing helpers ---- */
static void blit(uint32_t *b, int bw, int bh, int space, float dx, float dy, float dw, float dh,
                 const uint32_t *pic, int pw, int ph, int sx, int sy, int sw, int sh, uint32_t gen)
{
    if (hud_hires()) { hud_image(space, dx, dy, dw, dh, pic, pw, ph, sx, sy, sw, sh, false, gen); return; }
    for (int y = 0; y < (int)dh; y++)
        for (int x = 0; x < (int)dw; x++) {
            int X = (int)dx + x, Y = (int)dy + y;
            if (X < 0 || Y < 0 || X >= bw || Y >= bh) continue;
            b[(size_t)Y * bw + X] = pic[(size_t)(sy + (int)(y * sh / dh)) * pw + sx + (int)(x * sw / dw)];
        }
}
static void marker(uint32_t *b, int bw, int bh, int space, float cx, float cy, float r)
{
    if (hud_hires()) { hud_marker(space, cx, cy, r, r > 3 ? 1.5f : 1.f, YEL, 0xFF000000u); return; }
    int R = (int)(r + 0.5f); if (R < 1) R = 1;
    hud_fill(b, bw, bh, (int)cx - R - 1, (int)cy - R - 1, (int)cx + R + 1, (int)cy + R + 1, 0xFF000000u, false);
    hud_fill(b, bw, bh, (int)cx - R, (int)cy - R, (int)cx + R, (int)cy + R, YEL, false);
}
static void frame_rect(uint32_t *b, int bw, int bh, int space, float x, float y, float w, float h, float t, uint32_t c)
{
    if (hud_hires()) {
        hud_rect(space, x, y, w, t, c); hud_rect(space, x, y + h - t, w, t, c);
        hud_rect(space, x, y, t, h, c); hud_rect(space, x + w - t, y, t, h, c);
        return;
    }
    hud_fill(b, bw, bh, (int)x, (int)y, (int)(x + w), (int)y + 1, c, false);
    hud_fill(b, bw, bh, (int)x, (int)(y + h) - 1, (int)(x + w), (int)(y + h), c, false);
    hud_fill(b, bw, bh, (int)x, (int)y, (int)x + 1, (int)(y + h), c, false);
    hud_fill(b, bw, bh, (int)(x + w) - 1, (int)y, (int)(x + w), (int)(y + h), c, false);
}
static void box(uint32_t *b, int w, int h, int x0, int y0, int x1, int y1)
{
    hud_fill(b, w, h, x0, y0, x1, y1, FRAME, false);
    hud_fill(b, w, h, x0 + 2, y0 + 2, x1 - 2, y1 - 2, BOX, false);
}
static void map_name(int m, char *t, size_t n)
{
    if (m == 0) snprintf(t, n, "WORLD");
    else if (m == NLAB) snprintf(t, n, "DEATH ADDER'S CASTLE");
    else snprintf(t, n, "LABYRINTH %d", m);
}
/* the map a room is on: 0 world, 1..10 labyrinth, -1 inside (house / shop / cave) or none */
static int map_of(int room) { return on_world(room) ? 0 : room >= 256 && lab_of(room) ? lab_of(room) : -1; }

/* ---- teleport ---- */
extern bool gaw_tp_enabled(void);
extern void gaw_tp_request(int room);
#define START_VILLAGE 0x94                           /* never named by the game */
static int entrance_of(int room)                     /* the labyrinth with a badge here, 0 = none */
{
    uint32_t marks = marks_of(&s_set[0]);
    for (int l = 1; l <= NLAB; l++) if (s_ent[l].room == room && (marks >> l & 1)) return l;
    return 0;
}
static bool tp_name(int room, char *t, size_t n)     /* false = not a destination */
{
    if (!on_world(room) || !s_set[0].seen[room]) return false;
    const char *town = town_of(room);
    int l = entrance_of(room);
    if (town) snprintf(t, n, "%s", town);
    else if (room == START_VILLAGE) snprintf(t, n, "THE FIRST VILLAGE");
    else if (l == NLAB) snprintf(t, n, "THE CASTLE");
    else if (l) snprintf(t, n, "LABYRINTH %d", l);
    else return false;
    return true;
}
static bool tp_allowed(int room)
{
    char t[24];
    return gaw_tp_enabled() && sms_read8(0xC01D) == 0x0C && on_world(cur_room()) && tp_name(room, t, sizeof t);
}
static bool solid_at(const uint8_t *cells, int tx, int ty)   /* tile (8 px) of the playfield */
{
    const uint8_t *mt = s_meta[0] + cells[(ty / 2) * 16 + tx / 2] * 8;
    return (mt[((ty & 1) * 2 + (tx & 1)) * 2 + 1] & 0xA0) != 0;
}
/* the arrival spot in an overworld room: hero X / Y (his 16 x 16 px = x-8 .. x+7, y-16 .. y-1) */
bool gaw_map_tp_spot(int room, int *x, int *y)
{
    if (!s_rom || !on_world(room)) return false;
    const uint8_t *c = layout(&s_set[0], room);
    #define SW 31                                    /* x = 8 (i + 1) */
    #define SH 19                                    /* y = 8 (j + 2) */
    uint8_t st[SH][SW]; int q[SH * SW], nq = 0;      /* 0 solid, 1 free, 2 free and connected to an edge */
    for (int j = 0; j < SH; j++)
        for (int i = 0; i < SW; i++) {
            st[j][i] = !(solid_at(c, i, j) || solid_at(c, i + 1, j) || solid_at(c, i, j + 1) || solid_at(c, i + 1, j + 1));
            if (st[j][i] && (!i || !j || i == SW - 1 || j == SH - 1)) { st[j][i] = 2; q[nq++] = j * SW + i; }
        }
    for (int k = 0; k < nq; k++) {
        static const int d[4][2] = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } };
        for (int n = 0; n < 4; n++) {
            int i = q[k] % SW + d[n][0], j = q[k] / SW + d[n][1];
            if (i >= 0 && j >= 0 && i < SW && j < SH && st[j][i] == 1) { st[j][i] = 2; q[nq++] = j * SW + i; }
        }
    }
    int ent = 0;
    for (int l = 1; l <= NLAB; l++) if (s_ent[l].room == room) ent = l;
    int wx = ent ? s_ent[ent].x : RW / 2, wy = ent ? s_ent[ent].y + 24 : RH / 2 + 8;
    int best = 1 << 30;
    for (int need = 2; need >= 1 && best == 1 << 30; need--)                 /* closed in by a secret: any free spot */
        for (int j = 0; j < SH; j++)
            for (int i = 0; i < SW; i++) {
                int px = 8 * (i + 1), py = 8 * (j + 2);
                if (st[j][i] < need || px < 16 || px > RW - 16 || py < 32 || py > RH - 16) continue;   /* not on the edge: no scroll */
                if (ent && py < s_ent[ent].y + 16) continue;                 /* below the doorway */
                int dd = (px - wx) * (px - wx) + (py - wy) * (py - wy);
                if (dd < best) { best = dd; *x = px; *y = py; }
            }
    return best < 1 << 30;
}

/* ---- HUD MAP page ----
   A cyan cursor on a room (arrows); confirm (A) zooms: the whole map -> 3 x 3 rooms around the
   cursor -> the cursor's room alone -> the whole map (R2 / L2 zoom in / out, Back = out). X / Y
   switch maps (WORLD and the labyrinths seen; all with MAP REVEAL). With MAP TELEPORT, confirm in the
   last zoom on a destination asks to teleport instead (confirm = go; back or an arrow = no). */
static int s_view = -1, s_cx, s_cy, s_zoom;         /* map, cursor (room column / row), 0..2 */
static bool s_tp_ask;
static bool map_ok(int m) { return m == 0 || gaw_map_reveal || any_seen(&s_set[0], m) || (s_room >= 0 && map_of(s_room) == m); }
static int hero_on(int m)                           /* the hero's room on map m (in a house: where it was entered), -1 */
{
    int r = cur_room();
    if (map_of(r) < 0 && m == 0) r = sms_read8(0xC0BB);
    return map_of(r) == m ? r : -1;
}
static void cursor_home(void)
{
    Ov *o = overview(0, s_view, &s_set[0]);
    int r = hero_on(s_view);
    if (r < 0 && s_view) r = 0x100 + rom((size_t)0x6589 + s_view);     /* the labyrinth's start room */
    if (r >= 0) { s_cx = r & 15; s_cy = (r & 255) >> 4; }
    else if (o) { s_cx = o->x0 + o->cols / 2; s_cy = o->y0 + o->rows / 2; }
}
static void map_key(int key)
{
    Ov *o = overview(0, s_view < 0 ? 0 : s_view, &s_set[0]);
    if (!o) return;
    if (s_tp_ask) {
        s_tp_ask = false;
        int r = s_cy * 16 + s_cx;
        if (key == HUD_KEY_SELECT && tp_allowed(r)) { gaw_tp_request(r); hud_key(HUD_KEY_CLOSE); }
        return;
    }
    if (key == HUD_KEY_SELECT && s_zoom == 2 && s_view == 0 && tp_allowed(s_cy * 16 + s_cx)) { s_tp_ask = true; return; }
    if (key == HUD_KEY_PREV || key == HUD_KEY_NEXT) {
        int d = key == HUD_KEY_NEXT ? 1 : -1;
        for (int i = 1; i <= NLAB + 1; i++) {
            int m = ((s_view + d * i) % (NLAB + 1) + NLAB + 1) % (NLAB + 1);
            if (map_ok(m)) { s_view = m; cursor_home(); return; }
        }
        return;
    }
    if (key == HUD_KEY_SELECT) s_zoom = (s_zoom + 1) % 3;
    else if (key == HUD_KEY_ZOOM_IN) { if (s_zoom < 2) s_zoom++; }
    else if (key == HUD_KEY_ZOOM_OUT) { if (s_zoom > 0) s_zoom--; }
    else if (key == HUD_KEY_UP && s_cy > o->y0) s_cy--;
    else if (key == HUD_KEY_DOWN && s_cy < o->y0 + o->rows - 1) s_cy++;
    else if (key == HUD_KEY_LEFT && s_cx > o->x0) s_cx--;
    else if (key == HUD_KEY_RIGHT && s_cx < o->x0 + o->cols - 1) s_cx++;
}
static int map_back(void) { if (s_tp_ask) { s_tp_ask = false; return 1; } if (!s_zoom) return 0; s_zoom--; return 1; }
void gaw_map_hud_closed(void) { s_view = -1; s_zoom = 0; s_tp_ask = false; map_save(); }

/* rooms (cx0, cy0) .. + n - 1 of map m into (x, y, cw x ch each): pictures, fog, black off the map */
static void draw_rooms(uint32_t *fb, int w, int h, int m, int cx0, int cy0, int n, float x, float y, float cw, float ch)
{
    for (int dy = 0; dy < n; dy++)
        for (int dx = 0; dx < n; dx++) {
            int cx = cx0 + dx, cy = cy0 + dy, r = (m ? 0x100 : 0) + cy * 16 + cx;
            float px = x + dx * cw, py = y + dy * ch;
            if (cx < 0 || cx > 14 || cy < 1 || cy > 15 || map_of(r) != m) continue;   /* black backdrop */
            if (!shown(&s_set[0], r)) { hud_fill(fb, w, h, (int)px, (int)py, (int)(px + cw), (int)(py + ch), FOG, false); continue; }
            Pic *p = room_pic(&s_set[0], r);
            if (p) blit(fb, w, h, HUD_SPACE_GAME, px, py, cw, ch, p->pix, RW, RH, 0, 0, RW, RH, p->gen);
        }
}
static void map_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    if (!s_rom) { hud_text(fb, w, h, x0 + 4, y0, "NO MAP", GREY); return; }
    if (s_view < 0) { int m = map_of(cur_room()); s_view = m >= 0 ? m : 0; cursor_home(); }
    {   static int sent; const char *k = getenv("GAW_HUD_KEYS");      /* test: keys for this page (L R U D A X Y) */
        if (k && !sent) { sent = 1; for (; *k; k++) map_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT :
                *k == 'U' ? HUD_KEY_UP : *k == 'D' ? HUD_KEY_DOWN : *k == 'A' ? HUD_KEY_SELECT :
                *k == 'X' ? HUD_KEY_PREV : *k == 'Y' ? HUD_KEY_NEXT : -1); } }
    int m = s_view;
    Ov *o = overview(0, m, &s_set[0]);
    if (!o) return;
    char t[48], n[40];
    map_name(m, t, sizeof t);
    {                                                 /* the world: what is under the cursor */
        int c = s_cy * 16 + s_cx, ent = 0;
        uint32_t marks = m == 0 ? marks_of(&s_set[0]) : 0;
        for (int l = 1; l <= NLAB; l++) if ((marks >> l & 1) && s_ent[l].room == c) ent = l;
        const char *town = m == 0 && shown(&s_set[0], c) ? town_of(c) : NULL;
        if (town) snprintf(n, sizeof n, "WORLD: %s", town);
        else if (ent == NLAB) snprintf(n, sizeof n, "WORLD: CASTLE");
        else if (ent) snprintf(n, sizeof n, "WORLD: LABYRINTH %d", ent);
        else snprintf(n, sizeof n, "%s", t);
    }
    hud_text(fb, w, h, x0 + 4, y0, n, CYAN);
    snprintf(t, sizeof t, "%d%% EXPLORED", pct(&s_set[0], m));
    hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    int ly = y1 - 9;
    if (s_tp_ask) {
        char dn[24] = "", a[56];
        tp_name(s_cy * 16 + s_cx, dn, sizeof dn);
        snprintf(a, sizeof a, "TELEPORT TO %s?  A = YES", dn);
        hud_text(fb, w, h, x0 + 4, ly, a, YEL);
    } else if (!hud_preview())
        hud_text(fb, w, h, x0 + 4, ly, s_zoom < 2 ? "ARROWS ROOM  A ZOOM  X/Y MAP" :
                 m == 0 && tp_allowed(s_cy * 16 + s_cx) ? "ARROWS ROOM  A TELEPORT  X/Y MAP" : "ARROWS ROOM  A WHOLE MAP  X/Y MAP", GREY);
    float bx = (float)x0 + 4, by = (float)y0 + 11, bw = (float)(x1 - x0 - 8), bh = (float)(ly - 2 - by);
    int hr = hero_on(m), cur = (m ? 0x100 : 0) + s_cy * 16 + s_cx;
    static unsigned blink; blink++;
    float hx = hr == cur_room() ? sms_read8(0xC313) / (float)RW : 0.5f, hy = hr == cur_room() ? sms_read8(0xC311) / (float)RH : 0.5f;
    if (hx > 1) hx = 1; if (hy > 1) hy = 1;
    if (s_zoom == 0) {                                /* the whole map */
        float s = bw / o->w < bh / o->h ? bw / o->w : bh / o->h, pw = o->w * s, ph = o->h * s;
        float ox = bx + (bw - pw) / 2, oy = by + (bh - ph) / 2, cw = OVW * s, chh = OVH * s;
        hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + pw) + 1, (int)(oy + ph) + 1, 0xFF000000u, false);
        blit(fb, w, h, HUD_SPACE_GAME, ox, oy, pw, ph, o->pix, o->w, o->h, 0, 0, o->w, o->h, o->gen);
        frame_rect(fb, w, h, HUD_SPACE_GAME, ox + (s_cx - o->x0) * cw, oy + (s_cy - o->y0) * chh, cw, chh, 1.f, CYAN);
        if (hr >= 0 && (blink / 18) % 2 == 0)
            marker(fb, w, h, HUD_SPACE_GAME, ox + ((hr & 15) - o->x0 + hx) * cw, oy + (((hr & 255) >> 4) - o->y0 + hy) * chh,
                   cw * 0.08f < 1.5f ? 1.5f : cw * 0.08f);
        return;
    }
    int nr = s_zoom == 1 ? 3 : 1, c0 = s_cx - (nr - 1) / 2, r0 = s_cy - (nr - 1) / 2;
    float s = bw / (nr * RW) < bh / (nr * RH) ? bw / (nr * RW) : bh / (nr * RH);
    float cw = RW * s, chh = RH * s, ox = bx + (bw - nr * cw) / 2, oy = by + (bh - nr * chh) / 2;
    hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + nr * cw) + 1, (int)(oy + nr * chh) + 1, 0xFF000000u, false);
    draw_rooms(fb, w, h, m, c0, r0, nr, ox, oy, cw, chh);
    if (nr > 1) frame_rect(fb, w, h, HUD_SPACE_GAME, ox + cw, oy + chh, cw, chh, 1.f, CYAN);
    if (nr == 1 && !shown(&s_set[0], cur) && map_of(cur) == m) {
        const char *q = "NOT EXPLORED";
        hud_text(fb, w, h, (int)(ox + cw / 2) - 3 * (int)strlen(q), (int)(oy + chh / 2) - 4, q, GREY);
    }
    if (hr >= 0 && (blink / 18) % 2 == 0) {
        int hc = (hr & 15) - c0, hrw = ((hr & 255) >> 4) - r0;
        if (hc >= 0 && hc < nr && hrw >= 0 && hrw < nr)
            marker(fb, w, h, HUD_SPACE_GAME, ox + (hc + hx) * cw, oy + (hrw + hy) * chh, nr == 1 ? 3.f : 2.f);
    }
}

/* ---- side panel ---- */
/* game RAM $C0B0-$C2FF: live, or a save slot's copy (blk, from battery RAM) */
static uint8_t rd8(const uint8_t *blk, uint16_t a) { return blk && a >= 0xC0B0 && a < 0xC300 ? blk[a - 0xC0B0] : sms_read8(a); }

static void name_of(const uint8_t *blk, char *out)
{
    int n = 0;
    for (int i = 0; i < 8; i++) {
        uint8_t c = rd8(blk, (uint16_t)(0xC0B0 + i));
        if (!c) break;
        out[n++] = c >= 0x20 && c < 0x7F ? (char)c : '?';
    }
    while (n && out[n - 1] == ' ') n--;
    out[n] = 0;
}
/* LIFE / MAGIC (as hearts / pots: 8 = one), HORNS, CRYSTALS; returns the box height */
static int stats_box(uint32_t *b, int w, int h, int y, const uint8_t *blk)
{
    char t[40];
    int life = blk ? rd8(blk, 0xC0D9) : sms_read8(0xC318), mlife = rd8(blk, 0xC0DA);
    int mag = rd8(blk, 0xC0DB), mmag = rd8(blk, 0xC0DC), horn = rd8(blk, 0xC0DD), cr = 0;
    for (int i = 1; i <= 9; i++) cr += (rd8(blk, (uint16_t)(0xC0CE + i)) & 0x80) != 0;
    box(b, w, h, 8, y, w - 8, y + 32);
    int x = 16, ly = y + 7;
    hud_text(b, w, h, x, ly, "LIFE", GREY);
    snprintf(t, sizeof t, "%d.%d/%d", life / 8, (life % 8) * 10 / 8, mlife / 8);
    hud_text(b, w, h, x + 30, ly, t, life * 4 <= mlife ? RED : WHITE);
    x = 128;
    hud_text(b, w, h, x, ly, "MAGIC", GREY);
    snprintf(t, sizeof t, "%d/%d", mag / 8, mmag / 8); hud_text(b, w, h, x + 36, ly, t, WHITE);
    x = 16; ly += 12;
    hud_text(b, w, h, x, ly, "HORNS", GREY);
    snprintf(t, sizeof t, "%d", horn); hud_text(b, w, h, x + 36, ly, t, WHITE);
    x = 128;
    hud_text(b, w, h, x, ly, "CRYSTALS", GREY);
    snprintf(t, sizeof t, "%d/9", cr); hud_text(b, w, h, x + 54, ly, t, WHITE);
    return 32;
}

/* the 3 x 3 rooms around room r (only rooms of the same map; others black), with the hero */
#define VW 240
#define VH 150
static void around(uint32_t *b, int w, int h, int y, const Set *set, int r, bool hero, int hx, int hy, const char *title, int pc)
{
    char t[16];
    box(b, w, h, 8, y, w - 8, y + 24 + VH + 8);
    hud_text_scaled(b, w, h, 16, y + 6, title, CYAN, 2);
    if (pc >= 0) { snprintf(t, sizeof t, "%d%%", pc); hud_text(b, w, h, w - 16 - 6 * (int)strlen(t), y + 10, t, GREY); }
    float mx = 8 + (w - 16 - VW) / 2.f, my = (float)y + 24;
    hud_fill(b, w, h, (int)mx, (int)my, (int)mx + VW, (int)my + VH, 0xFF000000u, false);
    int m = map_of(r);
    float cw = VW / 3.f, ch = VH / 3.f;
    if (m < 0) {                                    /* inside: the room alone, centred */
        Pic *p = room_pic(set, r);
        if (p) blit(b, w, h, HUD_SPACE_PANEL, mx + cw, my + ch, cw, ch, p->pix, RW, RH, 0, 0, RW, RH, p->gen);
    } else
        for (int dy = -1; dy <= 1; dy++)
            for (int dx = -1; dx <= 1; dx++) {
                int x = (r & 15) + dx, yy = ((r & 255) >> 4) + dy;
                if (x < 0 || x > 14 || yy < 1 || yy > 15) continue;
                int n = (r & 0x100) + yy * 16 + x;
                if (map_of(n) != m) continue;
                float px = mx + (dx + 1) * cw, py = my + (dy + 1) * ch;
                if (!shown(set, n)) { hud_fill(b, w, h, (int)px, (int)py, (int)(px + cw), (int)(py + ch), FOG, false); continue; }
                Pic *p = room_pic(set, n);
                if (p) blit(b, w, h, HUD_SPACE_PANEL, px, py, cw, ch, p->pix, RW, RH, 0, 0, RW, RH, p->gen);
            }
    frame_rect(b, w, h, HUD_SPACE_PANEL, mx + cw, my + ch, cw, ch, 1.f, 0x80FFFFFFu);
    static unsigned blink; blink++;
    if (hero && (blink / 20) % 3) marker(b, w, h, HUD_SPACE_PANEL, mx + cw + hx * cw / RW, my + ch + hy * ch / RH, 2.5f);
}
/* the overview of map m with room r framed and the hero (or the room) marked */
static void ov_box(uint32_t *b, int w, int h, int y, int which, const Set *set, int m, int r, bool exact, int hx, int hy)
{
    Ov *o = overview(which, m, set);
    if (!o) return;
    char t[32];
    int avail = h - 8 - y - 24 - 8;
    float maxw = (float)(w - 24), sc = maxw / o->w;
    if (o->h * sc > avail) sc = (float)avail / o->h;
    if (sc <= 0) return;
    float dw = o->w * sc, dh = o->h * sc, ox = 8 + ((w - 16) - dw) / 2, oy = (float)y + 24;
    box(b, w, h, 8, y, w - 8, y + 24 + (int)dh + 8);
    map_name(m, t, sizeof t);
    hud_text_scaled(b, w, h, 16, y + 6, m == NLAB ? "CASTLE" : t, CYAN, 2);
    snprintf(t, sizeof t, "%d%%", pct(set, m));
    hud_text(b, w, h, w - 16 - 6 * (int)strlen(t), y + 10, t, GREY);
    blit(b, w, h, HUD_SPACE_PANEL, ox, oy, dw, dh, o->pix, o->w, o->h, 0, 0, o->w, o->h, o->gen);
    if (map_of(r) != m) return;
    float cw = OVW * sc, chh = OVH * sc, cx = ox + ((r & 15) - o->x0) * cw, cy = oy + (((r & 255) >> 4) - o->y0) * chh;
    frame_rect(b, w, h, HUD_SPACE_PANEL, cx - (m == 0 ? cw : 0), cy - (m == 0 ? chh : 0), cw * (m == 0 ? 3 : 1), chh * (m == 0 ? 3 : 1), 1.f, CYAN);
    static unsigned blink; blink++;
    if ((blink / 20) % 3) marker(b, w, h, HUD_SPACE_PANEL, cx + (exact ? hx / (float)RW : 0.5f) * cw, cy + (exact ? hy / (float)RH : 0.5f) * chh, 2.f);
}

/* the slot menu shown now: 1..3, 0 = none; *blk = the slot's copy of $C0B0-$C2FF, *used = holds a save */
static int slot_menu(const uint8_t **blk, bool *used)
{
    if (s_frame - s_menu_frame > 2 || sms_read8(0xC0A1) != 3) return 0;
    int st = sms_read8(0xC01D);
    if (st == 0x16 && sms_read8(0xC0A7) != 0) return 0;   /* another person's menu */
    if (st == 0x0C) return 0;
    int slot = sms_read8(0xC0A0) + 1;
    size_t n = 0; const uint8_t *sram = glue_sram_image(&n);
    if (slot < 1 || slot > 3 || !sram || n < 0x400u * (unsigned)(slot + 1)) return 0;
    *blk = sram + 0x400 * slot;
    *used = (*blk)[0] != 0;
    return slot;
}

static const Set s_none;
void gaw_map_panel(uint32_t *b, int w, int h)
{
    for (int i = 0; i < w * h; i++) b[i] = BG;
    bool used = false; const uint8_t *blk = NULL;
    int slot = s_rom ? slot_menu(&blk, &used) : 0;
    char t[40];
    if (slot && !used) {                              /* empty slot */
        box(b, w, h, 8, 8, w - 8, h - 8);
        snprintf(t, sizeof t, "SLOT %d", slot);
        hud_text_scaled(b, w, h, (w - 6 * 12) / 2, h / 2 - 30, t, CYAN, 2);
        hud_text_scaled(b, w, h, (w - 5 * 12) / 2, h / 2 - 6, "EMPTY", GREY, 2);
        return;
    }
    int st = sms_read8(0xC01D);
    bool ingame = s_rom && st != 0x00 && st != 0x12 && sms_read8(0xC0B0) != 0;   /* $00 title, $12 name entry / intro */
    if (!slot && !ingame) {                           /* title, name entry, intro */
        box(b, w, h, 8, 8, w - 8, h - 8);
        if (hud_logo(NULL, NULL)) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 24.f, (float)(h / 2 - 70), (float)(w - 48), 120.f, true);
        else {
            hud_text_scaled(b, w, h, (w - 11 * 12) / 2, h / 2 - 30, "GOLDEN AXE", CYAN, 2);
            hud_text_scaled(b, w, h, (w - 7 * 12) / 2, h / 2 - 6, "WARRIOR", CYAN, 2);
        }
        return;
    }
    int y = 8;
    box(b, w, h, 8, y, w - 8, y + 56);
    if (slot) {
        char nm[12]; name_of(blk, nm);
        snprintf(t, sizeof t, "SLOT %d", slot);
        hud_text_scaled(b, w, h, 16, y + 9, t, CYAN, 2);
        hud_text_scaled(b, w, h, 16, y + 31, nm, WHITE, 2);
    } else if (hud_logo(NULL, NULL)) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 16.f, (float)y + 5, (float)(w - 32), 46.f, true);
    else hud_text_scaled(b, w, h, (w - 18 * 12) / 2, y + 21, "GOLDEN AXE WARRIOR", CYAN, 2);
    y += 64;
    y += stats_box(b, w, h, y, blk) + 8;

    const Set *set; int r, which; bool exact; int hx = 0, hy = 0;
    if (slot) {
        set = s_used[slot] ? &s_set[slot] : &s_none; which = 1;
        r = rd8(blk, 0xC0C2) | (rd8(blk, 0xC0C3) & 1) << 8;   /* where the slot continues */
        exact = false;
    } else {
        set = &s_set[0]; which = 0;
        r = cur_room(); exact = true;
        hx = sms_read8(0xC313); hy = sms_read8(0xC311);
    }
    int m = map_of(r);
    char title[24];
    const char *town = town_of(m == 0 ? r : m < 0 && !slot ? sms_read8(0xC0BB) : -1);
    if (town) snprintf(title, sizeof title, "%s", town);
    else if (m < 0) snprintf(title, sizeof title, "INSIDE");
    else if (m == 0) snprintf(title, sizeof title, "WORLD");
    else if (m == NLAB) snprintf(title, sizeof title, "CASTLE");
    else snprintf(title, sizeof title, "LABYRINTH %d", m);
    around(b, w, h, y, set, r, exact || m >= 0, exact ? hx : RW / 2, exact ? hy : RH / 2, title, m > 0 ? pct(set, m) : -1);
    y += 24 + VH + 8 + 8;
    int om = m > 0 ? m : 0, orr = m >= 0 ? r : sms_read8(0xC0BB);
    if (slot && m < 0) orr = r;
    ov_box(b, w, h, y, which, set, om, orr, exact && m >= 0, hx, hy);
}

void gaw_map_reveal_changed(void) { s_ver++; }
void gaw_map_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    map_load();
    hud_add_map_page("MAP", map_draw, map_key, map_back);
    atexit(map_save);
}
