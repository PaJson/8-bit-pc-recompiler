/*
 * ml_cont.c - Wonder Boy in Monster Land: CONTINUE (option on HELPERS; the menu's page CONTINUE).
 *
 * The game has no battery, no passwords and no continue: Game Over is the title screen. With the option on
 *  - what the player has is kept each time an area begins (hook $3F2C), for every round the newest area, in "<save>.mlcont";
 *  - after Game Over he starts again where his last area began, with full hearts (hook $36EB);
 *  - the title screen offers "1 NEW GAME   2 CONTINUE" (hooks $05DD, $0650): button 2 = the newest area;
 *  - the page CONTINUE lists the rounds he has reached and starts any of them, also from the title screen.
 *
 * How: a round has several areas, step 5 of the game ($C091 = 5, $3F2C) loads one and needs nothing but the RAM. So the RAM
 * $C080-$DDFF at that moment is the whole state (below is the stack, above the sound driver). Going back = the game's own way into a
 * new game ($C090 = 5: $0E46 loads the pictures all areas share), and behind it (hook $0E3D) the kept RAM instead of the new game's.
 * It is recorded without the option, too, but only in memory: whoever switches it on at Game Over can go on.
 * Test env: ML_CONT_LOG=1; ML_CONT_GO=<frame>:<round> = choosing that round on the page.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "hud.h"
#include "sms_runtime.h"
#include "safe_file.h"
#include "../Shared/qol.h"

extern void ml_call(uint16_t addr);                   /* ml_qol.c */
int ml_cont_i;                                        /* CONTINUE */

enum { LO = 0xC080, HI = 0xDE00, SIZE = HI - LO, ROUNDS = 12,
       STATE = 0xC090, STEP = 0xC091, ROUND = 0xC094, AREA = 0xC095, LIFE = 0xC0BC, HEARTS = 0xC0BD, PLAY = 1, NEW_GAME = 5, LOAD_AREA = 5 };
#define WHITE 0xFFFFFFFFu
#define LIGHT 0xFFC8D0DCu
#define GREY  0xFF8C96AAu
#define YEL   0xFFFFE040u
#define SEL   0xFF2A4A78u
#define LINE  0xFF3C6EA0u
typedef struct { uint8_t have, area; char when[22]; uint8_t ram[SIZE]; } Kept;
static Kept s_kept[ROUNDS];                           /* [round - 1] */
static int  s_now = -1;                               /* the one Game Over goes back to */
static int  s_go = -1;                                /* chosen: the main loop takes it from here */
static bool s_loaded, s_same;                         /* s_same: this area was just taken from the list, no need to keep it again */
static int  s_row = -1, s_ask;                        /* the page: the selected round, A was pressed once */
static bool clog_(void) { static int on = -1; if (on < 0) on = getenv("ML_CONT_LOG") != NULL; return on; }
static uint8_t of(const Kept *k, uint16_t a) { return k->ram[a - LO]; }

/* ---- the file ---- */
static const char k_magic[8] = "MLCONT1";
static void file(char *p, size_t n) { qol_save_file(p, n, ".mlcont"); }
static void load(void)
{
    char p[1100], m[8]; file(p, sizeof p);
    s_loaded = true;
    FILE *f = p[0] ? fopen(p, "rb") : NULL; if (!f) return;
    static Kept r[ROUNDS];
    if (fread(m, 1, 8, f) == 8 && !memcmp(m, k_magic, 8) && fread(r, sizeof *r, ROUNDS, f) == ROUNDS)
        for (int i = 0; i < ROUNDS; i++) {
            Kept *k = &r[i]; k->when[sizeof k->when - 1] = 0;
            if (k->have == 1 && of(k, ROUND) == i + 1 && of(k, AREA) >= 1 && of(k, AREA) <= 0x43 && !s_kept[i].have) s_kept[i] = *k;
        }
    fclose(f);
}
static void save(void)
{
    char p[1100]; file(p, sizeof p);
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "wb"); if (!f) return;
    fwrite(k_magic, 1, 8, f); fwrite(s_kept, sizeof *s_kept, ROUNDS, f);
    safe_fclose(f, p);
}

/* ---- in the game ---- */
/* [insn_hooks] $3F2C: an area is about to be loaded */
int ml_cont_area(void)
{
    int r = sms_read8(ROUND) - 1;
    if (sms_read8(STATE) != PLAY || r < 0 || r >= ROUNDS) return 0;      /* (not in the demo) */
    s_now = r;
    if (s_same) { s_same = false; return 0; }
    if (!s_loaded) load();
    Kept *k = &s_kept[r]; time_t t = time(NULL); struct tm *l = localtime(&t);
    for (int i = 0; i < SIZE; i++) k->ram[i] = sms_read8((uint16_t)(LO + i));
    k->have = 1; k->area = sms_read8(AREA); k->when[0] = 0;
    if (l) strftime(k->when, sizeof k->when, "%Y-%m-%d %H:%M:%S", l);
    if (ml_cont_i) save();
    if (clog_()) fprintf(stderr, "[ml_cont] kept round %d, area %02X\n", r + 1, k->area);
    return 0;
}
/* [insn_hooks] $36EB: the Game Over screen is left */
int ml_cont_over(void)
{
    if (!ml_cont_i || s_now < 0 || !s_kept[s_now].have) return 0;
    s_go = s_now;
    return 1;
}
static int newest(void)
{
    int b = -1; if (!s_loaded) load();
    for (int i = 0; i < ROUNDS; i++) if (s_kept[i].have && (b < 0 || strcmp(s_kept[i].when, s_kept[b].when) >= 0)) b = i;
    return b;
}
/* [insn_hooks] $05DD: the title screen is drawn, the picture still off. Its letters: tile 0 = space, 1-9 = 0-8, $10 = A */
int ml_cont_title(void)
{
    if (!ml_cont_i || newest() < 0) return 0;
    uint16_t at = 0x7800 + 64 * 15 + 2 * 4;           /* over PUSH START BUTTON (line 15, column 8) */
    sms_io_out(0xBF, (uint8_t)at); sms_io_out(0xBF, (uint8_t)(at >> 8));
    for (const char *t = "1 NEW GAME   2 CONTINUE"; *t; t++) {
        sms_io_out(0xBE, (uint8_t)(*t == ' ' ? 0 : *t < 'A' ? *t - '0' + 1 : *t - 'A' + 0x10));
        sms_io_out(0xBE, 0x08);
    }
    return 0;
}
/* [insn_hooks] $0650: a button at the title screen: 2 = CONTINUE */
int ml_cont_start(void) { if (ml_cont_i && sms_read8(0xC097) & 0x20) s_go = newest(); return 0; }
/* the main program waits for the next picture (ml_tick): the way into a new game begins */
void ml_cont_tick(void) { if (s_go >= 0) sms_write8(STATE, NEW_GAME); }
/* [insn_hooks] $0E3D: a new game is set up, its first area comes next: what was kept instead */
int ml_cont_new(void)
{
    if (s_go < 0) return 0;
    const Kept *k = &s_kept[s_go]; s_go = -1;
    if (!k->have) return 0;
    for (int i = 0; i < SIZE; i++) {
        uint16_t a = (uint16_t)(LO + i);
        if ((a >= 0xC088 && a <= 0xC08D) || (a >= 0xC096 && a <= 0xC098) || a == 0xC0C8) continue;      /* high score, chance; pads; which console */
        sms_write8(a, k->ram[i]);
    }
    sms_write8(LIFE, (uint8_t)(4 * sms_read8(HEARTS)));
    sms_write8(STATE, PLAY); sms_write8(STEP, LOAD_AREA);
    s_same = true;
    Z80State keep = g_z80;                            /* the picture of ROUND CLEAR / GAME OVER ($36FD, bank 4): some areas show leftovers of its tiles */
    sms_write8(0xFFFF, 4);
    ml_call(0x36FD);
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
    if (clog_()) fprintf(stderr, "[ml_cont] on at round %d, area %02X\n", sms_read8(ROUND), sms_read8(AREA));
    return 0;
}
void ml_cont_frame(uint64_t frame)
{
    static long at = -2, r; const char *e = getenv("ML_CONT_GO");
    if (at == -2) at = e && sscanf(e, "%ld:%ld", &at, &r) == 2 ? at : -1;
    if (at >= 0 && frame == (uint64_t)at && r >= 1 && r <= ROUNDS) { if (!s_loaded) load(); if (s_kept[r - 1].have) s_go = (int)r - 1; }
}

/* ---- the page (the names are those of the game's own STATUS screen) ---- */
static const char *const k_sword[5]  = { "GRADIUS", "BROAD SWORD", "GREAT SWORD", "EXCALIBUR", "SWORD OF LEGEND" };
static const char *const k_shield[5] = { "NO SHIELD", "LIGHT SHIELD", "KNIGHT SHIELD", "HARD SHIELD", "SHIELD OF LEGEND" };
static const char *const k_armor[6]  = { "LEATHER ARMOR", "LIGHT ARMOR", "KNIGHT ARMOR", "HEAVY ARMOR", "HARD ARMOR", "ARMOR OF LEGEND" };
static const char *const k_boots[5]  = { "NO BOOTS", "CLOTH BOOTS", "LEATHER BOOTS", "CERAMIC BOOTS", "BOOTS OF LEGEND" };
static const char *name(const char *const *t, int n, int i) { return i < n ? t[i] : "?"; }
const char *ml_gear(int what, int i) { return what == 0 ? name(k_sword, 5, i) : what == 1 ? name(k_shield, 5, i) : what == 2 ? name(k_armor, 6, i) : name(k_boots, 5, i); }      /* (also for ml_map.c) */
static int next(int from, int d) { for (int i = from + d; i >= 0 && i < ROUNDS; i += d) if (s_kept[i].have) return i; return from; }
static void draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    char t[96]; int y = y0; bool pre = hud_preview();
    if (!s_loaded) load();
    if (pre) s_ask = 0;
    if (s_row < 0 || !s_kept[s_row].have) { s_row = s_now >= 0 && s_kept[s_now].have ? s_now : next(ROUNDS, -1); if (s_row == ROUNDS) s_row = -1; }
    if (s_row < 0) {
        hud_text(fb, w, h, x0 + 4, y, "Nothing yet. What you have is kept", LIGHT);
        hud_text(fb, w, h, x0 + 4, y + 10, "each time a part of a round begins.", LIGHT);
        return;
    }
    int n = 0; for (int i = 0; i < ROUNDS; i++) n += s_kept[i].have != 0;
    for (int i = 0; i < ROUNDS; i++) {
        const Kept *k = &s_kept[i]; if (!k->have) continue;
        bool sel = i == s_row;
        if (sel && !pre) hud_fill(fb, w, h, x0, y - 1, x1, y + 8, SEL, false);
        snprintf(t, sizeof t, "ROUND %d", i + 1); hud_text(fb, w, h, x0 + 4, y, t, sel && !pre ? YEL : WHITE);
        snprintf(t, sizeof t, "%d HEARTS", of(k, HEARTS)); hud_text(fb, w, h, x0 + 64, y, t, LIGHT);
        snprintf(t, sizeof t, "%X GOLD", of(k, 0xC0BA) << 8 | of(k, 0xC0B9)); hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y, t, LIGHT);
        y += n > 10 ? 9 : 11;
    }
    const Kept *k = &s_kept[s_row];
    y += 3; hud_fill(fb, w, h, x0 + 4, y, x1 - 4, y + 1, LINE, false); y += 4;
    if (y + 26 > y1) y = y1 - 26;
    snprintf(t, sizeof t, "%s, %s", ml_gear(0, of(k, 0xC1A2)), ml_gear(1, of(k, 0xC1A1))); hud_text(fb, w, h, x0 + 4, y, t, GREY); y += 9;
    snprintf(t, sizeof t, "%s, %s", ml_gear(2, of(k, 0xC1A0)), ml_gear(3, of(k, 0xC19F))); hud_text(fb, w, h, x0 + 4, y, t, GREY); y += 9;
    if (pre) { snprintf(t, sizeof t, "%.16s", k->when); hud_text(fb, w, h, x0 + 4, y, t, GREY); }
    else hud_text(fb, w, h, x0 + 4, y, s_ask ? "A AGAIN  START THERE" : "A  START THERE", YEL);
}
static void key(int k)
{
    if (s_row < 0) return;
    if (k == HUD_KEY_UP || k == HUD_KEY_DOWN) { s_row = next(s_row, k == HUD_KEY_UP ? -1 : 1); s_ask = 0; }
    else if (k == HUD_KEY_SELECT && s_ask) { s_ask = 0; s_go = s_row; hud_key(HUD_KEY_CLOSE); }
    else s_ask = k == HUD_KEY_SELECT;
}
void ml_cont_on(void) { hud_show_page("CONTINUE", ml_cont_i != 0); }
void ml_cont_init(void)
{
    static bool once; s_go = -1; s_same = false;
    if (once) return;
    once = true;
    hud_add_page("CONTINUE", draw, key);
}
