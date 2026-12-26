/*
 * wb3_map.c - Wonder Boy III maps: the menu's MAP page and the side panel (details in Docs/notes/wonder-boy-3.md "Rooms", "MAP page").
 *
 * The world is 178 rooms, each one screen high (11 blocks of 16 pixels) and 1-6 screens wide: records of 18 bytes from bank 4 $8000 (exits,
 * objects, 4 bytes, list of tiles, six screens, colors, music). Here the rooms are laid side by side: an exit at a room's edge (type 0,
 * 22-25) leads to the room next to it - tall exits left / right, flat ones up / down - so every area can be put together from its first
 * room; floors joined by doors (the ship, the castle) are put on top of each other (k_join). 13 areas are pages of the map; the other
 * rooms (behind a door: a chamber, a dragon) count as the place of the door that leads there.
 * Screens: bank 5, addresses at $8000, packed (below $E3 a block, $E3-$FE the next byte n - $E0 times, $FF the count follows); blocks: bank 6
 * $8000 + 8 * n (4 words for the name table: left top, left bottom, right top, right bottom); list of tiles: (count, first tile, its
 * number in the ROM / 32) .. 0, $FFFF = go on ($08FB), on top of the list all rooms share (bank 0 $2A55); colors: bank 7 $85B0 + 16 * n.
 * The room he is in = the record whose first 8 bytes are at $CF5E (no two are the same). Its blocks: $CB00, 96 a row. Scroll x $D00F, the
 * hero $C243 / $C246, the exit he used $C26E (type) / $C26C.
 * "Seen" = the columns of blocks that were on the screen. The game saves with passwords, so a copy of the map is kept with every password
 * it shows (or PASSWORDS keeps): [insn_hooks] $041D a new game starts empty, $0452 CONTINUE takes the copy of the password typed ($D137);
 * the last 16 are in "<save>.wb3map".
 * Test env: WB3_MAP_LOG=1, WB3_MAP_KEYS (keys for the page), WB3_MAP_DUMP=<file> (the page's picture as raw ARGB).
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

#define SQ    16
#define WHITE 0xFFFFFFFFu
#define GREY  0xFF8C96AAu
#define CYAN  0xFF60D0FFu
#define YEL   0xFFFFE040u
#define BLACK 0xFF000000u
#define FOG   0xFF161A24u                            /* not seen, or no room there: the page does not tell which */
#define NROOM 178
#define ROWS  11
#define KEY   6                                      /* bytes of a room's record that tell it from all others */
#define MAXX  32                                     /* exits a room */

int wb3_map_reveal;                                 /* option MAP REVEAL: 0 what was seen, 1 the whole map */

/* the areas: the room each begins with. The dragons' names are the game's own (its credits, bank 7 $9985; it writes "VAMPIER"), its places have none */
static const struct { uint16_t first; const char *name; } k_area[] = {
    { 0x80B4, "THE VILLAGE AND AROUND IT" }, { 0x80EA, "INSIDE THE VILLAGE TOWER" }, { 0x8264, "THE DESERT AND THE LAVA" }, { 0x8396, "UNDER THE SPHINX" },
    { 0x871A, "MUMMY DRAGON'S PYRAMID" }, { 0x8438, "THE CASTLE IN THE LAVA" }, { 0x8798, "DRAGON ZOMBIE'S TOWER" }, { 0x885E, "CAPTAIN DRAGON'S SHIP" },
    { 0x88CA, "DAIMYO DRAGON'S CASTLE" }, { 0x8990, "VAMPIRE DRAGON'S CASTLE, PART 1" }, { 0x8A44, "VAMPIRE DRAGON'S CASTLE, PART 2" }, { 0x8AC2, "VAMPIRE DRAGON'S CASTLE, PART 3" },
    { 0x8000, "MECHA DRAGON'S CASTLE, PART 1" }, { 0x868A, "MECHA DRAGON'S CASTLE, PART 2" } };
#define NAREA ((int)(sizeof k_area / sizeof k_area[0]))
/* rooms joined by a door that belong to one picture: the second stands `up` rows of rooms above the first */
static const struct { uint16_t from, to; int8_t up; } k_join[] = {
    { 0x8870, 0x8882, -1 }, { 0x8894, 0x88A6, -1 }, { 0x88EE, 0x8900, 1 }, { 0x8900, 0x8912, 1 }, { 0x8912, 0x8924, 1 }, { 0x8924, 0x8936, 1 }, { 0x8936, 0x8948, 1 },
    { 0x8948, 0x895A, 1 }, { 0x895A, 0x896C, 1 }, { 0x8438, 0x844A, -1 }, { 0x86C0, 0x86E4, -1 } };

/* ---- the ROM's rooms and pictures ---- */
static const uint8_t *s_rom; static size_t s_rom_n;
typedef struct { uint8_t type, y, h; int16_t x, w; uint16_t word; int16_t to; int16_t tx; uint8_t ty; } Exit;      /* to = room, -1 = none; tx < 0: keeps x */
typedef struct {
    uint8_t key[KEY], scr[6], nscr, set, nexit;     /* key = what the game copies to $CF5E; it changes the last two bytes later */
    int8_t  area; int16_t bx, by;                    /* its place in the area, in blocks; area -1 = a chamber */
    int8_t  harea; int16_t hx, hy;                   /* a chamber: where its door is */
    Exit    ex[MAXX];
} Room;
static Room s_room[NROOM];
static struct { int w, h; } s_dim[NAREA];           /* in blocks */
#define NSET 64
static struct { uint16_t tiles; uint8_t pal, prog; uint32_t *px; uint32_t avg[256]; } s_set[NSET]; static int s_nset;    /* 256 blocks of 16 x 16 */
static uint8_t s_scr[256][ROWS * 16]; static bool s_scr_ok[256];

typedef struct { uint8_t col[NROOM][12]; uint32_t used[NROOM]; } Seen;               /* columns seen, exits used */
static Seen s_seen;
static uint32_t s_ver = 1;

static uint8_t rb(int bank, int a) { size_t o = (size_t)bank * 0x4000 + (a & 0x3FFF); return o < s_rom_n ? s_rom[o] : 0; }
static int rw(int bank, int a) { return rb(bank, a) | rb(bank, a + 1) << 8; }
static int room_of(int a) { return a >= 0x8000 && a < 0x8000 + 18 * NROOM && (a - 0x8000) % 18 == 0 ? (a - 0x8000) / 18 : -1; }
static const uint8_t *screen(int n)
{
    if (!s_scr_ok[n]) {
        int p = rw(5, 0x8000 + 2 * n), o = 0; s_scr_ok[n] = true;
        while (o < ROWS * 16) {
            int c = rb(5, p++), cnt = 1;
            if (c >= 0xE3) {
                cnt = c - 0xE0;
                if (c == 0xFF && (cnt = rb(5, p++)) == 0xFF) break;
                c = rb(5, p++);
            }
            for (; cnt > 0 && o < ROWS * 16; cnt--) s_scr[n][o++] = (uint8_t)c;
        }
    }
    return s_scr[n];
}
static uint32_t rgb(uint8_t v) { return BLACK | (uint32_t)((v & 3) * 85) << 16 | (uint32_t)((v >> 2 & 3) * 85) << 8 | (uint32_t)((v >> 4 & 3) * 85); }
/* the 256 blocks with the tiles and colors of a room */
static const uint32_t *blocks(int set)
{
    if (s_set[set].px) return s_set[set].px;
    uint32_t *px = malloc(256 * SQ * SQ * 4), pal[32]; if (!px) return NULL;
    static uint16_t map[512]; memset(map, 0, sizeof map);
    for (int k = 0; k < 2; k++) {                     /* $08FB: the tiles all rooms share ($2A55), then the room's own */
        int bank = k ? 4 : 0, p = k ? s_set[set].tiles : 0x2A55, dst = 0, src = 0;
        for (int n; (n = rb(bank, p)) != 0; p += 5) {
            int a = rw(bank, p + 1), b = rw(bank, p + 3);
            if (a != 0xFFFF) dst = a;
            if (b != 0xFFFF) src = b;
            for (; n > 0; n--, dst++, src++) if (dst < 512) map[dst] = (uint16_t)src;
        }
    }
    for (int i = 0; i < 16; i++) { pal[i] = rgb(rb(7, 0x85B0 + 16 * s_set[set].pal + i)); pal[16 + i] = rgb(rb(7, 0x85C0 + i)); }       /* the room's own, the sprites' */
    if (s_set[set].prog != 0xFF)                      /* its color program ($10BC: the sky, water ...): what it sets before its first pause; $FF = end, $F0 = go on at */
        for (int q = rw(7, 0x8800 + 2 * s_set[set].prog), c = 0; !(c & 0x80) && (c = rb(7, q)) < 0xF0; q += 2) pal[c & 31] = rgb(rb(7, q + 1));
    for (int b = 0; b < 256; b++) {
        unsigned r = 0, g = 0, l = 0;
        for (int k = 0; k < SQ * SQ; k++) {
            int x = k % SQ, y = k / SQ, w = rw(6, 0x8000 + 8 * b + 2 * ((x >> 3) * 2 + (y >> 3))), X = x & 7, Y = y & 7, c = 0;
            if (w & 0x200) X = 7 - X;
            if (w & 0x400) Y = 7 - Y;
            size_t o = (size_t)map[w & 0x1FF] * 32 + (size_t)Y * 4;
            for (int q = 0; q < 4 && o + 4 <= s_rom_n; q++) c |= (s_rom[o + (size_t)q] >> (7 - X) & 1) << q;
            uint32_t v = pal[c + (w & 0x800 ? 16 : 0)]; px[b * SQ * SQ + k] = v; r += v >> 16 & 255; g += v >> 8 & 255; l += v & 255;
        }
        s_set[set].avg[b] = BLACK | (r / 256) << 16 | (g / 256) << 8 | l / 256;
    }
    return s_set[set].px = px;
}
static bool edge(int type) { return type == 0 || (type >= 22 && type <= 25); }
static int cols(const Room *r) { return 16 * r->nscr; }
static int blk(int v, int unit) { int k = v >= 0 ? (v + unit / 2) / unit : -((-v + unit / 2) / unit); return k * unit; }
/* put room `to` beside room `from`, at whose exit e it is */
static bool beside(const Room *r, const Exit *e, int *dx, int *dy)
{
    const Room *t = &s_room[e->to];
    *dy = 0;
    if (e->h > 16) { *dx = e->x < cols(r) * SQ / 2 ? -cols(t) : cols(r); return true; }                 /* left, right */
    *dy = e->y <= 40 ? -ROWS : ROWS;
    if (e->tx < 0) *dx = 0;
    else if (e->w >= 256) *dx = e->tx == 0 ? e->x / SQ : e->x / 256 * 16 - e->tx / 256 * 16;            /* whole screens fit onto each other */
    else *dx = blk(e->x + e->w / 2 - e->tx, 256) / SQ;
    return true;
}
static void lay_out(void)
{
    for (int i = 0; i < NROOM; i++) { s_room[i].area = s_room[i].harea = -1; }
    for (int a = 0; a < NAREA; a++) {
        int todo[NROOM], n = 0, k = 0, x0 = 0, y0 = 0, x1 = 0, y1 = 0;
        Room *f = &s_room[room_of(k_area[a].first)];
        f->area = (int8_t)a; f->bx = f->by = 0; todo[n++] = (int)(f - s_room);
        while (k < n) {
            Room *r = &s_room[todo[k++]];
            if (r->bx < x0) x0 = r->bx;
            if (r->by < y0) y0 = r->by;
            if (r->bx + cols(r) > x1) x1 = r->bx + cols(r);
            if (r->by + ROWS > y1) y1 = r->by + ROWS;
            for (int i = 0; i < r->nexit; i++) {
                const Exit *e = &r->ex[i]; int dx, dy = 0; bool ok = false;
                if (e->to < 0 || s_room[e->to].area >= 0) continue;
                if (edge(e->type)) ok = beside(r, e, &dx, &dy);
                else for (int j = 0; j < (int)(sizeof k_join / sizeof k_join[0]) && !ok; j++)
                    if (room_of(k_join[j].from) == (int)(r - s_room) && room_of(k_join[j].to) == e->to) { dx = blk(e->x - (e->tx < 0 ? e->x : e->tx), 128) / SQ; dy = -ROWS * k_join[j].up; ok = true; }
                if (!ok) continue;
                Room *t = &s_room[e->to];
                t->area = (int8_t)a; t->bx = (int16_t)(r->bx + dx); t->by = (int16_t)(r->by + dy); todo[n++] = e->to;
            }
        }
        for (int i = 0; i < n; i++) { s_room[todo[i]].bx = (int16_t)(s_room[todo[i]].bx - x0); s_room[todo[i]].by = (int16_t)(s_room[todo[i]].by - y0); }
        s_dim[a].w = x1 - x0; s_dim[a].h = y1 - y0;
    }
    for (int pass = 0; pass < 4; pass++)              /* the chambers: where the door to them is, also through another chamber */
        for (int i = 0; i < NROOM; i++)
            for (int k = 0; k < s_room[i].nexit; k++) {
                const Room *r = &s_room[i]; const Exit *e = &r->ex[k]; Room *t;
                if (e->to < 0 || (t = &s_room[e->to])->area >= 0 || t->harea >= 0 || (r->area < 0 && r->harea < 0) || e->type == 30) continue;
                if (r->area >= 0) { t->harea = r->area; t->hx = (int16_t)(r->bx + (e->x + e->w / 2) / SQ); t->hy = (int16_t)(r->by + (e->y - 32) / SQ); }
                else if (pass) { t->harea = r->harea; t->hx = r->hx; t->hy = r->hy; }
            }
}
static void decode_rom(void)
{
    for (int i = 0; i < NROOM; i++) {
        Room *r = &s_room[i]; int p = 0x8000 + 18 * i, tiles = rw(4, p + 8), pal = rb(4, p + 16) & 0x3F, prog = rb(4, p + 7), k = 0;
        for (int j = 0; j < KEY; j++) r->key[j] = rb(4, p + j);
        for (r->nscr = 0; r->nscr < 6 && rb(4, p + 10 + r->nscr) != 0xFF; r->nscr++) r->scr[r->nscr] = rb(4, p + 10 + r->nscr);
        while (k < s_nset && (s_set[k].tiles != tiles || s_set[k].pal != pal || s_set[k].prog != prog)) k++;
        if (k == s_nset && s_nset < NSET) { s_set[s_nset].tiles = (uint16_t)tiles; s_set[s_nset].prog = (uint8_t)prog; s_set[s_nset++].pal = (uint8_t)pal; }
        r->set = (uint8_t)(k < NSET ? k : 0);
        for (int q = rw(4, p); r->nexit < MAXX && rb(4, q) != 0xFF; q += 7) {
            Exit *e = &r->ex[r->nexit++];
            *e = (Exit){ .type = rb(4, q + 4) & 0x1F, .y = rb(4, q + 1), .h = rb(4, q + 3), .x = (int16_t)(rb(4, q) * 8), .w = (int16_t)(rb(4, q + 2) * 8), .word = (uint16_t)rw(4, q + 5), .to = -1, .tx = -1 };
            if (e->word >= 0x8000 && e->word < 0xC000 && (e->to = (int16_t)room_of(rw(4, e->word + 4))) >= 0) {
                if (rb(4, e->word) != 0xFF) e->tx = (int16_t)(rb(4, e->word) * 8);
                e->ty = rb(4, e->word + 1);
            }
        }
    }
    lay_out();
}

/* ---- every frame: what the hero sees ---- */
static bool mlog(void) { static int on = -1; if (on < 0) on = getenv("WB3_MAP_LOG") != NULL; return on; }
static int s_at = -1, s_ha = -1, s_hx, s_hy;        /* the room he is in, -1 = not playing; his area and block there */
static int s_last = -1;                             /* the last such area (the panel keeps showing it) */
static bool bit(const uint8_t *m, int i) { return m[i >> 3] >> (i & 7) & 1; }
void wb3_map_frame(uint64_t frame)
{
    if (!s_rom) {
        s_rom = glue_rom_image(&s_rom_n);
        if (!s_rom || s_rom_n < 0x40000) { s_rom = NULL; return; }
        decode_rom();
    }
    static int was = -1;                              /* the last room he was in */
    s_at = -1;
    if (!sms_read8(0xCF87) || sms_read8(0xCF54) < 13) { was = -1; return; }           /* the demo, the title */
    uint8_t key[KEY]; for (int i = 0; i < KEY; i++) key[i] = sms_read8((uint16_t)(0xCF5E + i));
    int n = was >= 0 && !memcmp(s_room[was].key, key, KEY) ? was : 0;
    while (n < NROOM && memcmp(s_room[n].key, key, KEY)) n++;
    if (n == NROOM || !s_room[n].nscr) return;
    const Room *r = &s_room[n];
    /* the blocks in RAM must be this room's: not while the game changes from one to another */
    int same = 0; for (int y = 0; y < ROWS; y++) for (int x = 0; x < 16; x++) same += sms_read8((uint16_t)(0xCB00 + 96 * y + x)) == screen(r->scr[0])[y * 16 + x];
    if (same < ROWS * 16 * 3 / 4) return;
    int hx = sms_read16(0xC243), hy = sms_read8(0xC246), sx = sms_read16(0xD00F);
    if (hx >= cols(r) * SQ) return;
    s_at = n;
    if (r->area >= 0) { s_ha = r->area; s_hx = r->bx + hx / SQ; s_hy = r->by + (hy >= 40 ? (hy - 40) / SQ : 0); if (s_hy > r->by + ROWS - 1) s_hy = r->by + ROWS - 1; }
    else { s_ha = r->harea; s_hx = r->hx; s_hy = r->hy; }
    if (s_ha >= 0) s_last = s_ha;
    unsigned fresh = 0;
    for (int x = (sx + 8) / SQ; qol_screen_on() && x * SQ + 8 < sx + 256 && x < cols(r); x++)            /* half of the column must be in the picture */
        if (!bit(s_seen.col[n], x)) { s_seen.col[n][x >> 3] |= (uint8_t)(1u << (x & 7)); fresh++; }
    int t = sms_read8(0xC26E) & 0x1F, word = sms_read16(0xC26C);                      /* the exit he used, still in this room (a shop) */
    for (int i = 0; i < r->nexit; i++) {
        const Exit *e = &r->ex[i];
        if (e->type != t || e->word != word || edge(t) || hx < e->x - 8 || hx > e->x + e->w + 8 || (s_seen.used[n] >> i & 1)) continue;
        if (t == 2 || t == 3 || t == 5 || t == 10 || t == 12) { s_seen.used[n] |= 1u << i; fresh++; if (mlog()) fprintf(stderr, "[wb3_map] exit %d (type %d) of room %04X used\n", i, t, 0x8000 + 18 * n); }
    }
    if (was >= 0 && was != n)                         /* a door from the room before: known from now on, on both sides */
        for (int side = 0; side < 2; side++) {
            const Room *a = &s_room[side ? n : was]; int b = side ? was : n;
            for (int i = 0; i < a->nexit; i++)
                if (a->ex[i].to == b && !edge(a->ex[i].type) && !(s_seen.used[a - s_room] >> i & 1)) { s_seen.used[a - s_room] |= 1u << i; fresh++; if (mlog()) fprintf(stderr, "[wb3_map] exit %d (type %d) of room %04X used\n", i, a->ex[i].type, 0x8000 + 18 * (int)(a - s_room)); }
        }
    was = n;
    if (fresh) { s_ver++; if (mlog()) fprintf(stderr, "[wb3_map] %llu room %04X area %d at %d,%d scroll %d: %u new\n", (unsigned long long)frame, 0x8000 + 18 * n, s_ha, s_hx, s_hy, sx, fresh); }
}

/* ---- kept with the passwords: "W3M1", then for each its 14 characters and the map ---- */
#define LEN  14
#define KEEP 16
static struct { char pw[LEN + 1]; Seen seen; } s_kept[KEEP]; static int s_nkept;      /* the newest first */
static void keep_save(void)
{
    char p[1100]; qol_save_file(p, sizeof p, ".wb3map");
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "wb"); if (!f) return;
    fwrite("W3M1", 1, 4, f);
    for (int i = 0; i < s_nkept; i++) {
        fwrite(s_kept[i].pw, 1, LEN, f); fwrite(s_kept[i].seen.col, 1, sizeof s_kept[i].seen.col, f);
        for (int n = 0; n < NROOM; n++) for (int b = 0; b < 4; b++) fputc((int)(s_kept[i].seen.used[n] >> 8 * b & 255), f);
    }
    safe_fclose(f, p);
}
static void keep_load(void)
{
    char p[1100], m[4]; qol_save_file(p, sizeof p, ".wb3map");
    FILE *f = p[0] ? fopen(p, "rb") : NULL; if (!f) return;
    bool ok = fread(m, 1, 4, f) == 4 && !memcmp(m, "W3M1", 4);
    while (ok && s_nkept < KEEP) {
        uint8_t u[NROOM * 4]; Seen *s = &s_kept[s_nkept].seen;
        ok = fread(s_kept[s_nkept].pw, 1, LEN, f) == LEN && fread(s->col, 1, sizeof s->col, f) == sizeof s->col && fread(u, 1, sizeof u, f) == sizeof u;
        for (int n = 0; ok && n < NROOM; n++) s->used[n] = u[4 * n] | (uint32_t)u[4 * n + 1] << 8 | (uint32_t)u[4 * n + 2] << 16 | (uint32_t)u[4 * n + 3] << 24;
        if (ok) s_kept[s_nkept++].pw[LEN] = 0;
    }
    fclose(f);
}
/* a password was shown or kept (wb3_pass.c): this map belongs to it */
void wb3_map_keep(const char *pw)
{
    int at = 0; while (at < s_nkept && strcmp(s_kept[at].pw, pw)) at++;
    if (at == KEEP) at = KEEP - 1;
    if (at == s_nkept && s_nkept < KEEP) s_nkept++;
    memmove(s_kept + 1, s_kept, (size_t)at * sizeof *s_kept);
    snprintf(s_kept[0].pw, sizeof s_kept[0].pw, "%s", pw); s_kept[0].seen = s_seen;
    if (mlog()) fprintf(stderr, "[wb3_map] kept with %s, %d in the file\n", pw, s_nkept);
    keep_save();
}
/* [insn_hooks] $041D: a new game; $0452: CONTINUE, the password is at $D137 */
int wb3_map_new(void)
{
    memset(&s_seen, 0, sizeof s_seen); s_ver++;
    if (mlog()) fprintf(stderr, "[wb3_map] new game\n");
    return 0;
}
int wb3_map_continue(void)
{
    char pw[LEN + 1]; for (int i = 0; i < LEN; i++) pw[i] = (char)sms_read8((uint16_t)(0xD137 + i));
    pw[LEN] = 0;
    int at = 0; while (at < s_nkept && strcmp(s_kept[at].pw, pw)) at++;
    if (at < s_nkept) s_seen = s_kept[at].seen; else memset(&s_seen, 0, sizeof s_seen);
    s_ver++;
    if (mlog()) fprintf(stderr, "[wb3_map] continue with %s: %s\n", pw, at < s_nkept ? "its map" : "no map yet");
    return 0;
}

/* the columns of an area's rooms not seen yet, and all of them (he can get along every one of them) */
static int left_in(int a, int *all)
{
    int left = 0; *all = 0;
    for (int k = 0; k < NROOM; k++) if (s_room[k].area == a) for (int x = 0; x < cols(&s_room[k]); x++) { ++*all; left += !bit(s_seen.col[k], x); }
    return left;
}
static int pct(int a) { int all, left = left_in(a, &all); return qol_percent(left, all); }
/* where there is no picture: fog, for not seen and for no room there alike; once nothing is missing it is plain black: there is nothing */
static uint32_t nothing(int a) { static uint32_t ver[NAREA]; static bool on[NAREA]; int all; if (ver[a] != s_ver) { ver[a] = s_ver; on[a] = !left_in(a, &all); } return on[a] ? BLACK : FOG; }

/* ---- pictures ---- */
static bool seen_col(int n, int x) { return wb3_map_reveal || bit(s_seen.col[n], x); }
/* a block of a room: as it is now in the room he is in (opened doors), else as in the ROM */
static uint8_t block(int n, int x, int y) { return n == s_at ? sms_read8((uint16_t)(0xCB00 + 96 * y + x)) : screen(s_room[n].scr[x >> 4])[y * 16 + (x & 15)]; }
typedef struct { int x, y, x1, y1; } Rect;
static void name_tag(uint32_t *pic, int w, int h, int cx, int y, const char *t, int k, Rect *used, int *n, int most)
{
    int tw = 6 * k * (int)strlen(t), x = cx - tw / 2;
    if (*n >= most || cx < 0 || cx >= w || y >= h) return;
    if (x < 2 * k) x = 2 * k;
    if (x + tw > w - 2 * k) x = w - 2 * k - tw;
    if (y > h - 10 * k) y = h - 10 * k;
    if (y < k) y = k;
    for (int i = 0; i < *n; i++)                      /* below another name, not over it */
        if (x - 2 * k < used[i].x1 && x + tw + k > used[i].x && y - k < used[i].y1 && y + 9 * k > used[i].y) { y = used[i].y1 + k; i = -1; }
    used[*n] = (Rect){ x - 2 * k, y - k, x + tw + k, y + 9 * k }; ++*n;
    hud_fill(pic, w, h, x - 2 * k, y - k, x + tw + k, y + 9 * k, BLACK, false);
    hud_text_scaled(pic, w, h, x, y, t, WHITE, k);
}
static const char *exit_name(const Room *r, const Exit *e)
{
    switch (e->type) { case 2: case 10: case 12: return "SHOP"; case 3: return "HOSPITAL"; case 5: return "CHURCH"; default: break; }
    if (e->to < 0) return NULL;
    int a = s_room[e->to].area;                       /* (a chamber has no name) */
    return a >= 0 && a != r->area ? k_area[a].name : NULL;
}
#define MAXC 110                                      /* the largest part shown, in blocks */
#define MAXR 90
typedef struct { uint32_t *px, ver, gen; int k[7], w, h; } Part;
static Part s_part[2];                               /* one for the page, one for the panel */
static uint32_t tick_ver(void) { static uint32_t v; static int at; if (at != s_at) { at = s_at; v++; } return v; }
/* c x r blocks of area a from (x0, y0) on */
static const Part *part(int which, int a, int x0, int y0, int c, int r)
{
    Part *p = &s_part[which];
    if (!p->px && !(p->px = malloc((size_t)MAXC * MAXR * SQ * SQ * 4))) return NULL;
    int now[7] = { a, x0, y0, c, r, wb3_map_reveal, (int)tick_ver() };
    if (p->ver == s_ver && !memcmp(p->k, now, sizeof now)) return p;
    memcpy(p->k, now, sizeof now); p->ver = s_ver; p->gen += 7919; p->w = c * SQ; p->h = r * SQ;
    const uint32_t none = nothing(a);
    for (int i = 0; i < p->w * p->h; i++) p->px[i] = none;
    for (int pass = 0; pass < 2; pass++)              /* the room he is in last: it stands over others that share its place */
        for (int n = 0; n < NROOM; n++) {
            const Room *q = &s_room[n]; const uint32_t *b;
            if (q->area != a || (n == s_at) != pass || q->bx >= x0 + c || q->bx + cols(q) <= x0 || q->by >= y0 + r || q->by + ROWS <= y0 || !(b = blocks(q->set))) continue;
            for (int y = 0; y < ROWS; y++)
                for (int x = 0; x < cols(q); x++) {
                    int X = q->bx + x - x0, Y = q->by + y - y0;
                    if (X < 0 || Y < 0 || X >= c || Y >= r) continue;
                    bool on = seen_col(n, x); const uint32_t *s = on ? b + (size_t)block(n, x, y) * SQ * SQ : NULL;
                    for (int j = 0; j < SQ; j++) {
                        uint32_t *d = p->px + (size_t)(Y * SQ + j) * p->w + X * SQ;
                        if (s) memcpy(d, s + j * SQ, SQ * 4); else if (pass) for (int i = 0; i < SQ; i++) d[i] = FOG;
                    }
                }
        }
    Rect used[24]; int nu = 0;
    for (int n = 0; n < NROOM; n++) {
        const Room *q = &s_room[n];
        for (int i = 0; q->area == a && i < q->nexit; i++) {
            const char *t = s_seen.used[n] >> i & 1 || (wb3_map_reveal && (q->ex[i].type == 2 || q->ex[i].type == 3 || q->ex[i].type == 5 || q->ex[i].type == 10)) ? exit_name(q, &q->ex[i]) : NULL;
            int X = (q->bx - x0) * SQ + q->ex[i].x + q->ex[i].w / 2, Y = (q->by - y0) * SQ + q->ex[i].y - 24;
            if (t && Y >= -SQ) name_tag(p->px, p->w, p->h, X, Y, t, r > 40 ? 3 : 2, used, &nu, 24);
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
/* the whole area, one pixel a block, into (x, y, w, h); a frame around the part from (px, py) on, a marker at the hero */
static float strip(int space, uint32_t *b, int bw, int bh, int which, int a, float x, float y, float w, float h, int px, int py, int pc, int pr, bool on)
{
    static struct { uint32_t *px, ver, gen; int a, rev; } st[2];
    if (!st[which].px) { st[which].px = malloc(1100 * 90 * 4); st[which].a = -1; if (!st[which].px) return 0; }
    int W = s_dim[a].w, H = s_dim[a].h;
    if (W > 1100 || H > 90) return 0;
    if (st[which].a != a || st[which].ver != s_ver || st[which].rev != wb3_map_reveal) {
        st[which].a = a; st[which].ver = s_ver; st[which].rev = wb3_map_reveal; st[which].gen++;
        for (int i = 0; i < W * H; i++) st[which].px[i] = nothing(a);
        for (int n = 0; n < NROOM; n++) {
            const Room *q = &s_room[n]; if (q->area != a || !blocks(q->set)) continue;
            for (int i = 0; i < ROWS * cols(q); i++) {
                int X = i % cols(q), Y = i / cols(q); uint32_t *d = &st[which].px[(q->by + Y) * W + q->bx + X];
                if (seen_col(n, X)) *d = s_set[q->set].avg[screen(q->scr[X >> 4])[Y * 16 + (X & 15)]];
            }
        }
    }
    float s = w / W; if (s * H > h) s = h / H;
    float ox = x + (w - s * W) / 2;
    blit(space, b, bw, bh, ox, y, s * W, s * H, st[which].px, W, H, st[which].gen);
    box(space, ox + px * s, y + py * s, pc * s, pr * s, 1.f, CYAN);
    if (on && a == s_ha && s_at >= 0 && hud_hires()) hud_marker(space, ox + (s_hx + 0.5f) * s, y + (s_hy + 0.5f) * s, 2.f, 1.f, YEL, BLACK);
    return s * H;
}

/* ---- the page ----
   Zoom 0 = the area's full height, 1 / 2 = three / one and a half rooms. Arrows move the cursor, confirm / L2 / R2 zoom, X / Y = the other areas. */
static int s_view = -1, s_cx, s_cy, s_zoom;
static bool area_ok(int a)
{
    if (a == s_ha || wb3_map_reveal) return true;
    for (int n = 0; n < NROOM; n++) if (s_room[n].area == a) for (int i = 0; i < 12; i++) if (s_seen.col[n][i]) return true;
    return false;
}
static void cursor_home(void)
{
    if (s_view == s_ha) { s_cx = s_hx; s_cy = s_hy; return; }
    s_cx = s_dim[s_view].w / 2; s_cy = s_dim[s_view].h / 2;
    for (int n = 0; n < NROOM; n++) if (s_room[n].area == s_view) for (int x = 0; x < cols(&s_room[n]); x++) if (bit(s_seen.col[n], x)) { s_cx = s_room[n].bx + x + 8; s_cy = s_room[n].by + 5; return; }
}
static void map_key(int key)
{
    if (s_view < 0) return;
    if (key == HUD_KEY_PREV || key == HUD_KEY_NEXT) {
        int d = key == HUD_KEY_NEXT ? 1 : NAREA - 1;
        for (int i = 1; i <= NAREA; i++) if (area_ok((s_view + d * i) % NAREA)) { s_view = (s_view + d * i) % NAREA; break; }
        s_zoom = 0; cursor_home();
        return;
    }
    int most = s_dim[s_view].h > 33 ? 2 : s_dim[s_view].h > 16 ? 1 : 0;
    if (key == HUD_KEY_SELECT) s_zoom = s_zoom < most ? s_zoom + 1 : 0;
    else if (key == HUD_KEY_ZOOM_IN) { if (s_zoom < most) s_zoom++; }
    else if (key == HUD_KEY_ZOOM_OUT) { if (s_zoom) s_zoom--; }
    else {
        int st = s_zoom == most && most ? 2 : 6, mx = s_dim[s_view].w - 1, my = s_dim[s_view].h - 1;
        if (key == HUD_KEY_LEFT) s_cx -= st; else if (key == HUD_KEY_RIGHT) s_cx += st;
        else if (key == HUD_KEY_UP) s_cy -= st / 2; else if (key == HUD_KEY_DOWN) s_cy += st / 2;
        s_cx = s_cx < 0 ? 0 : s_cx > mx ? mx : s_cx; s_cy = s_cy < 0 ? 0 : s_cy > my ? my : s_cy;
    }
}
static int map_back(void) { if (!s_zoom) return 0; s_zoom--; return 1; }
void wb3_map_hud_closed(void) { s_view = -1; s_zoom = 0; }
/* the part of an area with at most c x r blocks around (cx, cy) */
static void window_of(int a, int cx, int cy, int *c, int *r, int *x0, int *y0)
{
    if (*c > MAXC) *c = MAXC;
    if (*c > s_dim[a].w) *c = s_dim[a].w;
    if (*r > s_dim[a].h) *r = s_dim[a].h;
    int mx = s_dim[a].w - *c, my = s_dim[a].h - *r;
    *x0 = cx - *c / 2; *y0 = cy - *r / 2;
    *x0 = *x0 > mx ? mx : *x0; *x0 = *x0 < 0 ? 0 : *x0;
    *y0 = *y0 > my ? my : *y0; *y0 = *y0 < 0 ? 0 : *y0;
}
static void map_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    if (!s_rom) { hud_text(fb, w, h, x0 + 4, y0, "NO MAP", GREY); return; }
    if (s_view < 0) { s_view = s_ha >= 0 ? s_ha : s_last >= 0 ? s_last : 0; cursor_home(); }
    {   static int sent; const char *k = getenv("WB3_MAP_KEYS");     /* test: keys for this page (L R U D A X Y) */
        if (k && !sent) { sent = 1; for (; *k; k++) map_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT : *k == 'U' ? HUD_KEY_UP :
                *k == 'D' ? HUD_KEY_DOWN : *k == 'A' ? HUD_KEY_SELECT : *k == 'X' ? HUD_KEY_PREV : *k == 'Y' ? HUD_KEY_NEXT : -1); } }
    int a = s_view, ly = y1 - 9;
    char t[64];
    hud_text(fb, w, h, x0 + 4, y0, k_area[a].name, CYAN);
    int total, left = left_in(a, &total);
    qol_explored(t, sizeof t, left, total, NULL, (x1 - x0 - 8) / 6 - (int)strlen(k_area[a].name) - 2);
    hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    if (!hud_preview()) hud_text(fb, w, h, x0 + 4, ly, "ARROWS MOVE  A ZOOM  X/Y OTHER MAPS", GREY);
    float bx = (float)x0 + 4, by = (float)y0 + 11, bw = (float)(x1 - x0 - 8), bh = (float)(ly - 2 - by);
    static unsigned blink; blink++;
    bool on = blink / 18 % 2 == 0;
    int rows = s_dim[a].h, c, sx, sy;
    if (s_zoom) rows = s_zoom == 1 ? 33 : 16;
    if (rows < 16) rows = 16;
    /* a wide area: the whole of it as a strip below the part */
    float sh = (float)s_dim[a].h * bw / s_dim[a].w; if (sh > 40) sh = 40;
    c = (int)(bw * rows / (bh - sh - 6));
    bool all = c >= s_dim[a].w && !s_zoom;
    if (all) { sh = 0; c = s_dim[a].w; }
    float ph = all ? bh : bh - sh - 6;
    window_of(a, s_cx, s_cy, &c, &rows, &sx, &sy);
    float cs = ph / rows; if (cs * c > bw) cs = bw / c;
    float pw = c * cs, ox = bx + (bw - pw) / 2, oy = by + (ph - rows * cs) / 2;
    const Part *p = part(0, a, sx, sy, c, rows);
    if (!p) return;
    {   static int sent; const char *f = getenv("WB3_MAP_DUMP");     /* test: the picture as it is */
        if (f && !sent) { sent = 1; FILE *o = fopen(f, "wb"); if (o) { fprintf(o, "%d %d %d %d\n", p->w, p->h, sx, sy); fwrite(p->px, 4, (size_t)p->w * p->h, o); fclose(o); } } }
    hud_fill(fb, w, h, (int)ox - 1, (int)oy - 1, (int)(ox + pw) + 1, (int)(oy + rows * cs) + 1, BLACK, false);
    blit(HUD_SPACE_GAME, fb, w, h, ox, oy, pw, rows * cs, p->px, p->w, p->h, p->gen);
    if (!hud_preview()) box(HUD_SPACE_GAME, ox + (s_cx - sx) * cs - 1, oy + (s_cy - sy) * cs - 1, cs + 2, cs + 2, 1.f, CYAN);
    int hx = s_hx - sx, hy = s_hy - sy;
    if (a == s_ha && s_at >= 0 && on && hud_hires() && hx >= 0 && hy >= 0 && hx < c && hy < rows)
        hud_marker(HUD_SPACE_GAME, ox + (hx + 0.5f) * cs, oy + (hy + 0.5f) * cs, cs * 0.35f < 2.f ? 2.f : cs * 0.35f, 1.f, YEL, BLACK);
    if (!all) strip(HUD_SPACE_GAME, fb, w, h, 0, a, bx, by + ph + 5, bw, sh, sx, sy, c, rows, on);
}

/* ---- side panel ---- */
#define PBG 0xFF0A1020u
static void label(uint32_t *b, int w, int h, int x, int y, const char *t, const char *v)
{
    hud_text(b, w, h, x, y, t, GREY); hud_text(b, w, h, x + 6 * (int)strlen(t) + 6, y, v, WHITE);
}
static int values_box(uint32_t *b, int w, int h, int y)
{
    static const char *const form[8] = { "HU-MAN", "LIZARD-MAN", "MOUSE-MAN", "PIRANHA-MAN", "LION-MAN", "HAWK-MAN", "?", "?" };
    static const char *const gear[3][10] = {          /* the game's own names (bank 7 $82A0) */
        { "LEGENDARY SWORD", "IVORY SWORD", "MITHRIL SWORD", "SHOGUN BLADE", "CRYSTAL SWORD", "THUNDER SABER", "MAGICAL SABER", "LUCKY SWORD", "MURAMASA BLADE", "TASMANIAN SWORD" },
        { "LEGENDARY SHIELD", "IVORY SHIELD", "MITHRIL SHIELD", "SHOGUN SHIELD", "CRYSTAL SHIELD", "KNIGHT SHIELD", "DANCING SHIELD", "AQUA SHIELD", "MASTER SHIELD", "HEAVENLY SHIELD" },
        { "LEGENDARY ARMOR", "IVORY ARMOR", "MITHRIL ARMOR", "SHOGUN LAMELLAR", "CRYSTAL ARMOR", "GOBLIN MAIL", "SAMURAI ARMOR", "DRAGON MAIL", "PRINCE ARMOR", "HADES ARMOR" } };
    static const char *const what[3] = { "SWORD", "SHIELD", "ARMOR" };
    static const char *const weapon[5] = { "FIRE BALL", "TORNADO", "ARROW", "BOOMERANG", "THUNDER" };
    char t[40]; unsigned hp = sms_read16(0xCF52), top = sms_read8(0xCF54); long g = 0;
    for (int i = 5; i >= 0; i--) g = g * 10 + sms_read8((uint16_t)(0xCF55 + i)) % 10;
    qol_box(b, w, h, 8, y, w - 8, y + 121);
    hud_text_scaled(b, w, h, 16, y + 6, form[sms_read8(0xC24F) & 7], CYAN, 2);
    unsigned q = (hp + 15) / 16; bool low = q * 4 < top;                              /* hearts of 13 points, shown with one digit behind the point */
    if (q % 13) snprintf(t, sizeof t, "%u.%u/%u%s", q / 13, q % 13 * 10 / 13, top / 13, low ? "!" : "");
    else snprintf(t, sizeof t, "%u/%u%s", q / 13, top / 13, low ? "!" : "");
    hud_text(b, w, h, 16, y + 28, "HEARTS", GREY); hud_text(b, w, h, 58, y + 28, t, low ? 0xFFFF8060u : WHITE);
    snprintf(t, sizeof t, "%ld", g); label(b, w, h, 122, y + 28, "GOLD", t);
    for (int c = 0; c < 3; c++) {
        int k = 0; while (k < 10 && !(sms_read8((uint16_t)(0xCF20 + 10 * c + k)) & 0x80)) k++;
        hud_text(b, w, h, 16, y + 43 + 11 * c, what[c], GREY); hud_text(b, w, h, 58, y + 43 + 11 * c, k < 10 ? gear[c][k] : "-", WHITE);
    }
    for (int i = 0; i < 5; i++) {
        static const int px[5] = { 16, 96, 170, 16, 96 };
        snprintf(t, sizeof t, "%d", sms_read8((uint16_t)(0xCF3E + i)) & 0x7F); label(b, w, h, px[i], y + 80 + 11 * (i / 3), weapon[i], t);
    }
    snprintf(t, sizeof t, "%u", sms_read8(0xCF48)); label(b, w, h, 16, y + 105, "CHARM STONES", t);
    snprintf(t, sizeof t, "%u", sms_read8(0xCF4A)); label(b, w, h, 122, y + 105, "MEDICINE", t);
    if (sms_read8(0xCF49) & 1) hud_text(b, w, h, 196, y + 105, "KEY", YEL);
    return 121;
}
void wb3_map_panel(uint32_t *b, int w, int h)
{
    static unsigned blink; blink++;
    for (int i = 0; i < w * h; i++) b[i] = PBG;
    if (!s_rom || s_last < 0 || !sms_read8(0xCF87) || sms_read8(0xCF54) < 13) {       /* title, demo */
        qol_box(b, w, h, 8, 8, w - 8, h - 8);
        if (hud_logo(NULL, NULL)) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 24.f, (float)(h / 2 - 70), (float)(w - 48), 120.f, true);
        else {
            hud_text_scaled(b, w, h, (w - 14 * 12) / 2, h / 2 - 30, "WONDER BOY III", CYAN, 2);
            hud_text(b, w, h, (w - 17 * 6) / 2, h / 2, "THE DRAGON'S TRAP", GREY);
        }
        return;
    }
    bool logo = hud_logo(NULL, NULL) != NULL, on = (blink / 20) % 3 != 0; int y = 8, lh = logo ? 56 : 28, a = s_ha >= 0 ? s_ha : s_last;
    qol_box(b, w, h, 8, y, w - 8, y + lh);
    if (logo) hud_draw_logo(b, w, h, HUD_SPACE_PANEL, 16.f, (float)y + 5, (float)(w - 32), 46.f, true);
    else hud_text_scaled(b, w, h, (w - 14 * 12) / 2, y + 7, "WONDER BOY III", CYAN, 2);
    y += lh + 8;
    y += values_box(b, w, h, y) + 8;

    enum { CS = 14 };                                 /* 16 blocks wide, two rooms high (or what there is room for) */
    int c = 16, r = logo ? 21 : 22, x0, y0; char t[8];
    window_of(a, s_hx, s_hy, &c, &r, &x0, &y0);
    int ph = r * CS;
    qol_box(b, w, h, 8, y, w - 8, h - 8);
    hud_text(b, w, h, 16, y + 8, k_area[a].name, CYAN);
    snprintf(t, sizeof t, "%d%%", pct(a)); hud_text(b, w, h, w - 16 - 6 * (int)strlen(t), y + 8, t, GREY);
    const Part *p = part(1, a, x0, y0, c, r);
    if (!p) return;
    int mx = (w - c * CS) / 2, my = y + 21;
    blit(HUD_SPACE_PANEL, b, w, h, (float)mx, (float)my, (float)(c * CS), (float)ph, p->px, p->w, p->h, p->gen);
    if (on && s_at >= 0 && hud_hires()) hud_marker(HUD_SPACE_PANEL, mx + (s_hx - x0 + 0.5f) * CS, my + (s_hy - y0 + 0.5f) * CS, 5.f, 1.f, YEL, BLACK);
    strip(HUD_SPACE_PANEL, b, w, h, 1, a, 16.f, (float)(my + ph + 6), (float)(w - 32), (float)(h - 16 - my - ph - 8), x0, y0, c, r, on);
}

void wb3_map_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    keep_load();
    hud_add_map_page("MAP", map_draw, map_key, map_back);
}
