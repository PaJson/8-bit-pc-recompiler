/*
 * wb3_pass.c - Wonder Boy III: PASSWORD MEMORY (option on HELPERS; the menu's page PASSWORDS).
 *
 * The game saves with passwords: 14 characters, shown in the church and at Game Over. With the option on
 *  - every password the game shows is kept (hook $3BE1), the last ten in "<save>.passwords" (a text file);
 *  - the page PASSWORDS shows the one of this moment and keeps it on confirm, so nobody has to walk to the church; it starts the game with any of those kept;
 *  - CONTINUE has the newest one filled in and the cursor on END (hooks $2B44, $3EE9); pad X / Y (keys C / V) step through the
 *    others (hook $3EEC);
 *  - both also offer the game's own secret password, WE5T 0NE (Westone made the game) and seven zeros: the only one the ROM knows ($3F26 compares it with $3F43 and takes the full one
 *    at $3F51 for it): Hu-Man, 8 hearts, 99 charm stones, 983040 gold, all equipment, five of the six dragons beaten.
 *
 * Starting with one from the page = the way a player would go, without waiting: the game begins at $0000, as after power-on (from any place: the wait loops, wb3_tick), the logo and the
 * title see a button pressed ($CF90), the menu CONTINUE / NEW GAME is left out (hook $2B30), and the password screen goes on by itself as if END was pressed (hook $3EEC -> $3F06).
 *
 * The password (made at $3B13, read at $3C1F) = 70 bits, first to last: for swords, shields, armors ($CF20, $CF2A, $CF34) bit 0 of
 * item 0 and of items 2-9 (item 1 is always owned); the five special weapons ($CF3E: at least 5, 5, 5, 1, 3 = that many again);
 * bit 0 of $CF49; $CF5C (4); two random bits; hearts - 1 (3); charm stones $CF48 (7); gold as a 4 bit number and a 4 bit
 * exponent (so it is rounded down; every medicine is given back as its price, bank 7 $8200); form (3); $CF5B (3); 7 bits for the
 * sum of all nine bytes. The random bits choose one of four 9 byte keys at $3E89 the whole is XORed with. 5 bits a character
 * from $3BC1.
 * No password in the prologue ($CF88) and the demo ($CF87 = 0): the game has none there.
 * Test env: WB3_PASS_LOG=1, WB3_PASS_GO=<frame>:<n>,... = starting with the n-th of the list there (1 = the newest, 0 = the secret one).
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

extern uint8_t *glue_rom_image(size_t *size);
extern void wb3_call(uint16_t addr);                  /* wb3_qol.c */
extern void wb3_map_keep(const char *pw);             /* wb3_map.c: the map of this moment belongs to the password */
int wb3_pass_i;                                       /* PASSWORD MEMORY */

#define WHITE 0xFFFFFFFFu
#define LIGHT 0xFFC8D0DCu
#define GREY  0xFF8C96AAu
#define CYAN  0xFF60D0FFu
#define YEL   0xFFFFE040u
#define SEL   0xFF2A4A78u
#define LINE  0xFF3C6EA0u
#define LEN   14
#define KEEP  10
typedef struct { char pw[LEN + 1], when[17], form[12]; int hearts; long gold; } Entry;
static Entry s_list[KEEP]; static int s_n;            /* the newest first */
static const Entry k_secret = { "WE5T0NE0000000", "", "HU-MAN", 8, 983040 };                 /* number s_n: behind those kept */
static const Entry *entry(int i) { return i < s_n ? &s_list[i] : &k_secret; }
static int  s_pick = -1;                              /* CONTINUE: the one filled in, -1 = none */
static int  s_go = -1, s_run;                         /* chosen on the page to start with; 1 = the game begins anew, 2 = the title is over */
static bool s_loaded; static int s_on_screen;         /* frames since the password screen was seen, counts down */
static bool plog(void) { static int on = -1; if (on < 0) on = getenv("WB3_PASS_LOG") != NULL; return on; }

static const uint8_t *rom(void) { static const uint8_t *r; if (!r) { size_t n; r = glue_rom_image(&n); } return r; }
static const char *const k_form[8] = { "HU-MAN", "LIZARD-MAN", "MOUSE-MAN", "PIRANHA-MAN", "LION-MAN", "HAWK-MAN", "?", "?" };
static bool playing(void) { return sms_read8(0xCF87) && !sms_read8(0xCF88) && sms_read8(0xCF54) >= 13; }
static long gold(void) { long g = 0; for (int i = 5; i >= 0; i--) g = g * 10 + sms_read8((uint16_t)(0xCF55 + i)) % 10; return g; }
static int  hearts(void) { return sms_read8(0xCF54) / 13; }

/* ---- the password of this moment, as $3B13 makes it (key = the two random bits) ---- */
static uint8_t s_b[9];                                /* 72 bits, s_b[0] the lowest byte ($D145) */
static void bit(int v) { int c = v != 0; for (int i = 0; i < 9; i++) { int n = s_b[i] >> 7; s_b[i] = (uint8_t)(s_b[i] << 1 | c); c = n; } }
static void bits(unsigned v, int n) { while (n--) bit(v >> n & 1); }
static bool compose(char *out, int key)
{
    if (!playing()) return false;
    memset(s_b, 0, sizeof s_b);
    for (int c = 0; c < 3; c++) for (int i = 0; i < 10; i++) if (i != 1) bit(sms_read8((uint16_t)(0xCF20 + 10 * c + i)) & 1);
    for (int i = 0; i < 5; i++) bit(sms_read8((uint16_t)(0xCF3E + i)) >= rom()[0x3E58 + i]);
    bit(sms_read8(0xCF49) & 1);
    bits(sms_read8(0xCF5C), 4);
    bits((unsigned)key, 2);
    int h = 0; for (int v = sms_read8(0xCF54); v > 13; v -= 13) h++;
    bits((unsigned)h, 3);
    bits(sms_read8(0xCF48), 7);
    long g = gold(), price = 0;
    const uint8_t *p = rom() + 7 * 0x4000 + 0x200 + 4 * h;
    for (int i = 3; i >= 0; i--) price = price * 10 + p[i];
    g += price * sms_read8(0xCF4A); if (g > 999999) g = 999999;
    int e = 0; for (g >>= 1; g > 15; g >>= 1) e++;
    bits((unsigned)(e << 4 | (int)g), 8);
    bits(sms_read8(0xC24F), 3);
    bits(sms_read8(0xCF5B), 3);
    bits(0, 7);
    s_b[8] &= 0x3F; s_b[0] &= 0x80;                   /* $3BFA: the sum */
    unsigned sum = 0; for (int i = 0; i < 9; i++) sum += s_b[i];
    s_b[0] |= sum & 0x7F;
    int k = (s_b[3] >> 7 & 1) | (s_b[4] & 1) << 1;    /* $3E5D: the key */
    for (int i = 0; i < 9; i++) s_b[i] ^= rom()[0x3E89 + 9 * k + i];
    for (int i = 0; i < LEN; i++) {                   /* $3B87: 5 bits a character from the top */
        int v = 0; for (int j = 0; j < 5; j++) { int n = 69 - 5 * i - j; v = v << 1 | (s_b[n >> 3] >> (n & 7) & 1); }
        out[i] = (char)rom()[0x3BC1 + v];
    }
    out[LEN] = 0;
    return true;
}

/* ---- the list and its file ---- */
static void file(char *p, size_t n) { qol_save_file(p, n, ".passwords"); }
static void load(void)
{
    char p[1100], ln[160]; file(p, sizeof p);
    s_loaded = true; s_n = 0;
    FILE *f = p[0] ? fopen(p, "r") : NULL; if (!f) return;
    while (s_n < KEEP && fgets(ln, sizeof ln, f)) {
        Entry *e = &s_list[s_n]; memset(e, 0, sizeof *e); char d[11] = "", t[6] = "";
        if (ln[0] == ';' || sscanf(ln, "%14s %10s %5s %11s %d %ld", e->pw, d, t, e->form, &e->hearts, &e->gold) < 1) continue;
        bool ok = strlen(e->pw) == LEN; for (int i = 0; ok && i < LEN; i++) ok = memchr(rom() + 0x3BC1, e->pw[i], 32) != NULL;
        if (!ok) continue;
        snprintf(e->when, sizeof e->when, "%s %s", d, t); s_n++;
    }
    fclose(f);
}
static void save(void)
{
    char p[1100]; file(p, sizeof p);
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "w"); if (!f) return;
    fprintf(f, "; Wonder Boy III passwords, the newest first: password, when, form, hearts, gold\n");
    for (int i = 0; i < s_n; i++) fprintf(f, "%s %s %s %d %ld\n", s_list[i].pw, s_list[i].when, s_list[i].form, s_list[i].hearts, s_list[i].gold);
    safe_fclose(f, p);
}
static void remember(const char *pw)
{
    Entry e = { 0 }; time_t t = time(NULL); struct tm *l = localtime(&t);
    snprintf(e.pw, sizeof e.pw, "%s", pw);
    if (l) strftime(e.when, sizeof e.when, "%Y-%m-%d %H:%M", l);
    snprintf(e.form, sizeof e.form, "%s", k_form[sms_read8(0xC24F) & 7]); e.hearts = hearts(); e.gold = gold();
    int at = 0; while (at < s_n && strcmp(s_list[at].pw, pw)) at++;
    if (at == KEEP) at = KEEP - 1;                    /* the oldest goes */
    if (at == s_n && s_n < KEEP) s_n++;
    memmove(s_list + 1, s_list, (size_t)at * sizeof *s_list);
    s_list[0] = e; s_pick = 0;
    save();
    if (plog()) fprintf(stderr, "[wb3_pass] kept %s (%s, %d hearts, %ld gold), %d in the list\n", pw, e.form, e.hearts, e.gold, s_n);
}

/* ---- in the game ---- */
static void put(int i) { for (int k = 0; k < LEN; k++) sms_write8((uint16_t)(0xD137 + k), (uint8_t)entry(i)->pw[k]); }
/* [insn_hooks] $3BE1: the game writes the password it made ($D137) on the screen */
int wb3_pw_made(void)
{
    char pw[LEN + 1]; for (int i = 0; i < LEN; i++) pw[i] = (char)sms_read8((uint16_t)(0xD137 + i));
    pw[LEN] = 0;
    if (plog()) for (int k = 0; k < 4; k++) { char c[LEN + 1]; if (compose(c, k)) fprintf(stderr, "[wb3_pass] game %s, ours (key %d) %s%s\n", pw, k, c, strcmp(c, pw) ? "" : "  SAME"); }
    wb3_map_keep(pw);
    if (wb3_pass_i) { if (!s_loaded) load(); remember(pw); }
    return 0;
}
/* [insn_hooks] $2B44: CONTINUE, the 14 zeros are in $D137 */
int wb3_pw_fill(void)
{
    s_pick = -1;
    if (!wb3_pass_i) return 0;
    if (!s_loaded) load();
    s_pick = s_go >= 0 && s_go <= s_n ? s_go : s_n ? 0 : -1;
    if (s_pick >= 0) put(s_pick);
    return 0;
}
/* [insn_hooks] $2B30: the menu CONTINUE / NEW GAME. Yes = it is left out, CONTINUE ($CF88 = 0) */
int wb3_pw_menu(void)
{
    if (s_go < 0) return 0;
    s_run = 2; sms_write8(0xCF88, 0);
    return 1;
}
/* [insn_hooks] $3EE9: the password screen is drawn: the cursor goes to END ($41DA = redraw the old and the new place) */
int wb3_pw_shown(void)
{
    if (!wb3_pass_i || s_pick < 0) return 0;
    Z80State keep = g_z80;
    sms_write8(0xD11D, 0); sms_write8(0xD11C, LEN);
    wb3_call(0x41DA);
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
    return 0;
}
/* number i goes onto the password screen that is there ($4201 draws a character: color 1 = the cursor) */
static void show(int i)
{
    s_pick = i; put(i);
    Z80State keep = g_z80; int cur = sms_read8(0xD11C);
    for (int k = 0; k < LEN; k++) { g_z80.a = (uint8_t)k; g_z80.b = k == cur ? 1 : 9; wb3_call(0x4201); }
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
}
/* [insn_hooks] $3EEC: the password screen, once a frame while nothing is pressed. Yes = END is pressed ($3F06) */
int wb3_pw_loop(void)
{
    static uint8_t last;
    uint8_t m = hud_extra_buttons(), rise = (uint8_t)(m & ~last); last = m;
    {   static long at = -2; const char *e = getenv("WB3_PASS_KEYS");      /* test: Y pressed n times, one every 20 loops */
        if (at == -2) at = e ? atol(e) * 20 : 0;
        if (at > 0 && --at % 20 == 0) rise |= HUD_EXTRA_2; }
    if (s_go >= 0) { show(s_go); s_go = -1; s_run = 0; return 1; }         /* chosen on the page (the screen may have been there already); a wrong one, typed into the file by hand, stays */
    s_on_screen = 4;
    if (wb3_pass_i && rise) show(s_pick < 0 ? s_n : (s_pick + (rise & HUD_EXTRA_2 ? 1 : s_n)) % (s_n + 1));
    return 0;
}
void wb3_pass_tick(void) { if (s_on_screen > 0) s_on_screen--; }
/* the program waits for the next picture, many times a frame: a password was chosen on the page */
void wb3_pass_go(void)
{
    if (s_go < 0) return;
    if (s_run == 1) sms_write8(0xCF90, 0x10);         /* the logo, the title: a button */
    if (s_run) return;
    s_run = 1;
    if (plog()) fprintf(stderr, "[wb3_pass] start with %s\n", entry(s_go)->pw);
    sms_sp_reset(0x0000);                             /* (what the game was doing is given up: nothing returns here) */
    call_by_address(0x0000);
}
void wb3_pass_frame(uint64_t frame)
{
    static const char *test; static bool asked; if (!asked) { asked = true; test = getenv("WB3_PASS_GO"); }
    for (const char *p = test; p && *p; ) {
        unsigned long long at = strtoull(p, (char **)&p, 10); int n = *p == ':' ? atoi(p + 1) : 0;
        if (at == frame) { if (!s_loaded) load(); if (n <= s_n) { s_go = n ? n - 1 : s_n; s_run = 0; } }
        while (*p && *p != ',') p++;
        if (*p) p++;
    }
}

static void spaced(const char *pw, char *out) { snprintf(out, 24, "%.4s %.3s  %.4s %.3s", pw, pw + 4, pw + 7, pw + 11); }      /* as the game groups it */
static void note(const Entry *e, char *t, size_t n)
{
    if (e == &k_secret) snprintf(t, n, "%s  ALL EQUIPMENT  %ld GOLD", e->form, e->gold);
    else snprintf(t, n, "%s  %s  %ld GOLD", strlen(e->when) > 5 ? e->when + 5 : "", e->form, e->gold);
}
static void overlay(uint32_t *fb, int w, int h)
{
    if (s_on_screen <= 0 || !wb3_pass_i) return;
    char t[80]; int y = h - 26;
    hud_fill(fb, w, h, 0, y - 3, w, h - 4, 0xFF10183Cu, false);
    if (s_pick < 0) snprintf(t, sizeof t, "X / Y  THE GAME'S SECRET PASSWORD");
    else if (s_pick == s_n) snprintf(t, sizeof t, "X / Y  THE SECRET PASSWORD (%d OF %d)", s_n + 1, s_n + 1);
    else snprintf(t, sizeof t, "X / Y  PASSWORD %d OF %d", s_pick + 1, s_n + 1);
    hud_text(fb, w, h, 12, y, t, YEL);
    note(entry(s_pick < 0 ? s_n : s_pick), t, sizeof t);
    hud_text(fb, w, h, 12, y + 10, t, LIGHT);
}

/* ---- the page ----
   Rows: 0 = the password of this moment, 1 .. s_n = those kept, s_n + 1 = the secret one. */
static int s_row, s_top;                              /* the selected one; the first of those kept that is shown */
static int s_ask;                                     /* A was pressed once */
static int s_said;                                    /* drawings left for "KEPT" */
static void line(uint32_t *fb, int w, int h, int x0, int x1, int y, int i, bool sel)
{
    const Entry *e = entry(i); char t[96];
    if (sel) hud_fill(fb, w, h, x0, y - 2, x1, y + 17, SEL, false);
    spaced(e->pw, t); hud_text(fb, w, h, x0 + 4, y, t, sel ? YEL : WHITE);
    snprintf(t, sizeof t, "%d HEART%s", e->hearts, e->hearts == 1 ? "" : "S"); hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y, t, sel ? LIGHT : GREY);
    note(e, t, sizeof t); hud_text(fb, w, h, x0 + 10, y + 9, t, sel ? LIGHT : GREY);
}
static void draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    enum { ROW = 20 };
    char pw[LEN + 1], t[96]; int y = y0; bool pre = hud_preview(), now = compose(pw, 0);
    if (!s_loaded) load();
    if (pre) s_ask = 0;
    if (s_row > s_n + 1) s_row = s_n + 1;
    if (!s_row && !now) s_row = 1;
    hud_text(fb, w, h, x0 + 4, y, "THE PASSWORD OF THIS MOMENT", GREY); y += 12;
    if (now) {
        if (!s_row && !pre) hud_fill(fb, w, h, x0, y - 2, x1, y + 16, SEL, false);
        spaced(pw, t); hud_text_scaled(fb, w, h, x0 + 4, y, t, !s_row && !pre ? YEL : WHITE, x1 - x0 >= 236 ? 2 : 1); y += 19;
    } else { hud_text(fb, w, h, x0 + 4, y, "There is none yet: the adventure begins", LIGHT); hud_text(fb, w, h, x0 + 4, y + 9, "behind the first castle.", LIGHT); y += 19; }
    hud_fill(fb, w, h, x0 + 4, y, x1 - 4, y + 1, LINE, false); y += 5;
    int end = y1 - (pre ? 0 : 11), low = end - 12 - ROW, vis = (low - 5 - y - 12) / ROW;      /* the help line, above it the secret one */
    if (vis < 1) vis = 1;
    if (s_row >= 1 && s_row <= s_n) { if (s_row - 1 < s_top) s_top = s_row - 1; if (s_row - 1 >= s_top + vis) s_top = s_row - vis; }
    if (s_top > s_n - vis) s_top = s_n > vis ? s_n - vis : 0;
    hud_text(fb, w, h, x0 + 4, y, s_n ? "KEPT, THE NEWEST FIRST" : "KEPT: NONE YET", GREY);
    if (s_n > vis) { snprintf(t, sizeof t, "%d-%d OF %d", s_top + 1, s_top + vis, s_n); hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y, t, GREY); }
    y += 12;
    for (int i = s_top; i < s_n && i < s_top + vis; i++, y += ROW) line(fb, w, h, x0, x1, y, i, i == s_row - 1 && !pre);
    hud_fill(fb, w, h, x0 + 4, low - 5, x1 - 4, low - 4, LINE, false);
    hud_text(fb, w, h, x0 + 4, low, "THE GAME'S OWN SECRET PASSWORD", GREY);
    line(fb, w, h, x0, x1, low + 12, s_n, s_row == s_n + 1 && !pre);
    if (pre) return;
    if (s_said > 0) s_said--;
    hud_text(fb, w, h, x0 + 4, y1 - 8, !s_row ? s_said > 0 ? "KEPT: CONTINUE HAS IT FILLED IN" : "A  KEEP IT"
             : !s_ask ? "A  START THE GAME WITH IT" : now ? "A AGAIN  START WITH IT, THIS GAME ENDS" : "A AGAIN  START WITH IT", YEL);
}
static void key(int k)
{
    char pw[LEN + 1]; bool now = compose(pw, 0);
    if (!s_row && !now) s_row = 1;
    if (k == HUD_KEY_UP || k == HUD_KEY_DOWN) {
        int to = s_row + (k == HUD_KEY_UP ? -1 : 1);
        if (to >= (now ? 0 : 1) && to <= s_n + 1) s_row = to;
        s_ask = s_said = 0;
    }
    else if (k != HUD_KEY_SELECT) s_ask = 0;
    else if (!s_row) { if (now) { remember(pw); wb3_map_keep(pw); s_said = 90; } }
    else if (!s_ask) s_ask = 1;
    else { s_ask = 0; s_go = s_row - 1; s_run = 0; s_row = 0; hud_key(HUD_KEY_CLOSE); }
}
void wb3_pass_on(void) { hud_show_page("PASSWORDS", wb3_pass_i != 0); }
void wb3_pass_init(void)
{
    static bool once; s_loaded = false; s_on_screen = 0; s_go = -1; s_run = 0;
    if (once) return;
    once = true;
    hud_add_page("PASSWORDS", draw, key);
    hud_set_overlay(overlay);
}
