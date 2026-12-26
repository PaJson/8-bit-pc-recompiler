/*
 * mw5_pass.c - Wonder Boy in Monster World: PASSWORD MEMORY (option on HELPERS; the menu's page PASSWORDS).
 *
 * The game saves with passwords of 45 letters, given at the inns. With the option on
 *  - every password the game makes is kept (hook $96F0), the last eight in "<save>.passwords" (a text file; one may add lines by hand);
 *  - the title screen's PASSWORD has the newest one filled in and the cursor on END (hooks $1020, $107F); its cursor starts there (hook $084B);
 *  - the page PASSWORDS shows them, where each one goes on and with what, and puts any of them on the password screen.
 *
 * The password screen draws the 45 codes at $CEC0 ($994A), and the game keeps them there over a Reset ($00A8): putting ours there is all it
 * takes. Codes $12-$17 = 2-7, $21-$3A = A-Z: digits of a number to the base 32, the lowest first; the number = 28 bytes ($CE80, made at $99A9
 * and $99F1, read at $99CD and $9B1B), the first one the highest: [0] the room of the inn, [1-6] what has happened ($CB00), [7, 8, 20, 22, 23]
 * how far the story is, [9-11] most magic, [12-13] gold, [14-17] sword, armor, shield, boots (worn in the top 3 bits, then what he has),
 * [18-19] chests, [24] potion, elixir, ocarina, [25] hearts, [27] the sum of the others.
 * Test env: MW5_PASS_LOG=1.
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

int mw5_pass_i;                                       /* PASSWORD MEMORY */

#define WHITE 0xFFFFFFFFu
#define LIGHT 0xFFC8D0DCu
#define GREY  0xFF8C96AAu
#define YEL   0xFFFFE040u
#define SEL   0xFF2A4A78u
#define LINE  0xFF3C6EA0u
#define LEN   45
#define KEEP  8
enum { CODES = 0xCEC0, CURSOR = 0xCE06, END = 0x24, TITLE_CHOICE = 0xCC0B };
typedef struct { char pw[LEN + 1], when[17]; uint8_t b[28]; } Entry;                  /* b = what it says */
static Entry s_list[KEEP]; static int s_n;            /* the newest first */
static int  s_pick, s_row;                            /* the one the password screen gets; the page's cursor */
static bool s_loaded;
static bool plog(void) { static int on = -1; if (on < 0) on = getenv("MW5_PASS_LOG") != NULL; return on; }

static const char *const k_sword[8]  = { "GRADIUS", "KNIGHT SWORD", "TRIDENT", "EXCALIBUR", "LEGEND SWORD", "?", "?", "?" };
static const char *const k_armor[8]  = { "NO", "LEATHER", "STEEL", "KNIGHT", "FLAME", "LEGEND", "?", "?" };
static const char *const k_shield[8] = { "NO", "WOOD", "STEEL", "KNIGHT", "FLAME", "LEGEND", "?", "?" };
static const char *const k_boots[8]  = { "NO", "LEATHER", "DESERT", "CERAMIC", "LEGEND", "?", "?", "?" };
/* the game's names: 0 sword, 1 armor, 2 shield, 3 boots (mw5_map.c: panel, chests) */
const char *mw5_gear(int what, int i) { return (what == 0 ? k_sword : what == 1 ? k_armor : what == 2 ? k_shield : k_boots)[i & 7]; }
static const char *inn(int room)
{
    switch (room) { case 0x0B: return "ALSEDO"; case 0x0D: return "PURAPRIL"; case 0x09: return "LILYPAD"; case 0x10: return "BEGONIA"; case 0x13: return "CHILDAM"; }
    return NULL;
}
static int digit(char c) { return c >= '2' && c <= '7' ? c - '2' : c >= 'A' && c <= 'Z' ? c - 'A' + 6 : -1; }
/* the 28 bytes of a password; false = the game would not take it */
static bool decode(const char *pw, uint8_t b[28])
{
    memset(b, 0, 28);
    if (strlen(pw) != LEN) return false;
    for (int i = LEN - 1; i >= 0; i--) {
        int c = digit(pw[i]); if (c < 0) return false;
        for (int k = 27; k >= 0; k--) { c |= b[k] << 5; b[k] = (uint8_t)c; c >>= 8; }
    }
    unsigned sum = 0; for (int k = 0; k < 27; k++) sum += b[k];
    return (sum & 255) == b[27] && inn(b[0]);
}

/* ---- the list and its file ---- */
static void file(char *p, size_t n) { qol_save_file(p, n, ".passwords"); }
static void load(void)
{
    char p[1100], ln[300]; file(p, sizeof p);
    s_loaded = true; s_n = s_pick = 0;
    FILE *f = p[0] ? fopen(p, "r") : NULL; if (!f) return;
    while (s_n < KEEP && fgets(ln, sizeof ln, f)) {
        Entry *e = &s_list[s_n]; memset(e, 0, sizeof *e); char d[11] = "", t[6] = "";
        if (ln[0] == ';' || sscanf(ln, "%45s %10s %5s", e->pw, d, t) < 1 || !decode(e->pw, e->b)) continue;
        snprintf(e->when, sizeof e->when, "%s %s", d, t); s_n++;
    }
    fclose(f);
}
static long gold(const Entry *e) { return e->b[12] | (long)e->b[13] << 8; }
static void save(void)
{
    char p[1100]; file(p, sizeof p);
    if (!p[0] || getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(p, "w"); if (!f) return;
    fprintf(f, "; Wonder Boy in Monster World passwords, the newest first: password, when (the rest is only for reading)\n");
    for (int i = 0; i < s_n; i++) fprintf(f, "%s %s  %s, %d hearts, %ld gold\n", s_list[i].pw, s_list[i].when, inn(s_list[i].b[0]), s_list[i].b[25], gold(&s_list[i]));
    safe_fclose(f, p);
}
/* [insn_hooks] $96F0 (bank 21): the game has made a password, its codes are at $CEC0 */
int mw5_pw_made(void)
{
    Entry e = { 0 }; time_t t = time(NULL); struct tm *l = localtime(&t);
    for (int i = 0; i < LEN; i++) { int c = sms_read8((uint16_t)(CODES + i)); e.pw[i] = (char)(c < 0x18 ? '2' + c - 0x12 : 'A' + c - 0x21); }
    bool ok = decode(e.pw, e.b);
    if (plog()) fprintf(stderr, "[mw5_pass] made %s %s\n", e.pw, ok ? "" : "(not taken)");
    if (!mw5_pass_i || !ok) return 0;
    if (!s_loaded) load();
    if (l) strftime(e.when, sizeof e.when, "%Y-%m-%d %H:%M", l);
    int at = 0; while (at < s_n && strcmp(s_list[at].pw, e.pw)) at++;
    if (at == KEEP) at = KEEP - 1;                    /* the oldest goes */
    if (at == s_n) s_n++;
    memmove(s_list + 1, s_list, (size_t)at * sizeof *s_list);
    s_list[0] = e; s_pick = s_row = 0;
    save();
    return 0;
}
static bool ready(void) { if (!mw5_pass_i) return false; if (!s_loaded) load(); return s_pick < s_n; }
/* [insn_hooks] $084B: NEW GAME / PASSWORD appears; $1020: the password screen begins; $107F: it is drawn */
int mw5_pw_title(void) { if (ready()) sms_write8(TITLE_CHOICE, 1); return 0; }
int mw5_pw_fill(void)
{
    if (!ready()) return 0;
    for (int i = 0; i < LEN; i++) { int c = digit(s_list[s_pick].pw[i]); sms_write8((uint16_t)(CODES + i), (uint8_t)(c < 6 ? 0x12 + c : 0x1B + c)); }
    if (plog()) fprintf(stderr, "[mw5_pass] the password screen gets %s\n", s_list[s_pick].pw);
    return 0;
}
int mw5_pw_shown(void) { if (ready()) sms_write8(CURSOR, END); return 0; }

/* ---- the page ---- */
static void draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    char t[96]; int y = y0; bool pre = hud_preview();
    if (!s_loaded) load();
    if (!s_n) {
        hud_text(fb, w, h, x0 + 4, y, "None yet. Every password an inn", LIGHT);
        hud_text(fb, w, h, x0 + 4, y + 10, "gives you is kept here.", LIGHT);
        return;
    }
    if (s_row >= s_n) s_row = s_n - 1;
    for (int i = 0; i < s_n; i++, y += 10) {          /* > = the one the password screen has filled in */
        const Entry *e = &s_list[i]; bool sel = i == s_row && !pre;
        if (sel) hud_fill(fb, w, h, x0, y - 1, x1, y + 8, SEL, false);
        if (i == s_pick) hud_text(fb, w, h, x0 + 2, y, ">", YEL);
        hud_text(fb, w, h, x0 + 9, y, strlen(e->when) > 5 ? e->when + 5 : "", sel ? YEL : WHITE);
        hud_text(fb, w, h, x0 + 81, y, inn(e->b[0]), sel ? YEL : LIGHT);
        snprintf(t, sizeof t, "%ld G", gold(e)); hud_text(fb, w, h, x1 - 2 - 6 * (int)strlen(t), y, t, LIGHT);
    }
    const Entry *e = &s_list[pre ? s_pick : s_row]; const uint8_t *b = e->b;
    y += 2; hud_fill(fb, w, h, x0 + 4, y, x1 - 4, y + 1, LINE, false); y += 5;
    snprintf(t, sizeof t, "%d HEART%s", b[25], b[25] == 1 ? "" : "S"); hud_text(fb, w, h, x1 - 2 - 6 * (int)strlen(t), y, t, LIGHT);
    for (int r = 0; r < 3; r++, y += 9) {             /* as the game shows it */
        snprintf(t, sizeof t, "%.5s %.5s %.5s", e->pw + 15 * r, e->pw + 15 * r + 5, e->pw + 15 * r + 10); hud_text(fb, w, h, x0 + 9, y, t, GREY);
    }
    y += 2; snprintf(t, sizeof t, "%s, %s ARMOR", k_sword[b[14] >> 5], k_armor[b[15] >> 5]); hud_text(fb, w, h, x0 + 9, y, t, LIGHT);
    y += 9; snprintf(t, sizeof t, "%s SHIELD, %s BOOTS", k_shield[b[16] >> 5], k_boots[b[17] >> 5]); hud_text(fb, w, h, x0 + 9, y, t, LIGHT);
    y += 12; if (!pre && y + 8 <= y1) hud_text(fb, w, h, x0 + 2, y, s_row == s_pick ? "THE PASSWORD SCREEN HAS IT" : "A  PUT IT ON THE PASSWORD SCREEN", YEL);
}
static void key(int k)
{
    if (!s_n) return;
    if (k == HUD_KEY_UP && s_row) s_row--;
    else if (k == HUD_KEY_DOWN && s_row < s_n - 1) s_row++;
    else if (k == HUD_KEY_SELECT) s_pick = s_row;
}
void mw5_pass_on(void) { hud_show_page("PASSWORDS", mw5_pass_i != 0); }
void mw5_pass_init(void)
{
    static bool once; s_loaded = false;
    if (once) return;
    once = true;
    hud_add_page("PASSWORDS", draw, key);
}
