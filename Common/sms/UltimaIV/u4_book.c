/*
 * u4_book.c - Ultima IV: the menu's pages SPELLS, MOONGATES and VIRTUES (found in the ROM 2026-12-25; details in
 * Docs/notes/ultima-iv.md).
 *
 * SPELLS: the 26 spells in the order of the game's own lists. Names at $7BB8 (each ends with 0), magic points $5DE1, recipes bank 2
 * $88F3 (bit 7 = the first reagent of k_reagent .. bit 0 = the last). The party's mixtures $C937 + n (99 at most), its reagents
 * $C92F + n; a mixture takes one of each. What a spell does and where it works: from its routine (table $5DFB) and the lists of what
 * the game offers in a place ($5D72). The game's printed book keeps two recipes secret and people tell them: the page shows
 * those once somebody has (u4_notes.c) or the party has mixed the spell.
 * MOONGATES: the left moon's phase ($C95D; $C95E = 32 steps a phase) says where a gate is ($7CA3 + 2 * phase = x, y), the right
 * moon's ($C95F, three times as fast) where it leads; it works in the steps 6-25 ($1536). Both full: the Shrine of Spirituality.
 * The moons' pictures: bank $13 $AFAF, 32 bytes each.
 * VIRTUES: $C90B + n, 1-99; 0 = that eighth is reached, and a bad deed makes it 99 again ($426F). The original keeps them secret, so
 * the page is only listed with the option VIRTUES PAGE. What changes them: Docs/notes/ultima-iv.md "Virtues, every change".
 * Test env: U4_BOOK_KEYS (keys for the page SPELLS).
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "hud.h"
#include "sms_runtime.h"

extern uint8_t *glue_rom_image(size_t *size);
extern uint16_t u4_heard[16][16];                     /* u4_notes.c */
extern int u4_para(uint32_t *fb, int w, int h, int x, int y, int y1, int cols, const char *t, uint32_t c);

#define WHITE 0xFFFFFFFFu
#define LIGHT 0xFFC8D0DCu
#define GREY  0xFF8C96AAu
#define CYAN  0xFF60D0FFu
#define YEL   0xFFFFE040u
#define SEL   0xFF2A4A78u
#define LINE  0xFF3C6EA0u
#define BLACK 0xFF000000u

static const uint8_t *rom(void) { static const uint8_t *r; if (!r) { size_t n; r = glue_rom_image(&n); } return r; }
/* a party is on its way (not on the title screens or while a hero is made) */
static bool playing(void) { unsigned st = sms_read8(0xC600) & 0x7F, n = sms_read8(0xC957); return st >= 0x10 && n >= 1 && n <= 8; }
static int  num(uint32_t *fb, int w, int h, int x1, int y, int v, uint32_t c)        /* right-aligned; returns its left end */
{
    char t[12]; snprintf(t, sizeof t, "%d", v);
    int x = x1 - 6 * (int)strlen(t); hud_text(fb, w, h, x, y, t, c); return x;
}

/* ---- SPELLS ---- */
enum { OUT = 1, TOWN = 2, DUN = 4, BAT = 8, ALL = 15 };
static const struct { uint8_t where; const char *what; } k_spell[26] = {
    { ALL,             "Wakes a hero who sleeps." },
    { OUT,             "The party jumps far in the direction you choose. Not from a ship or the balloon." },
    { ALL,             "Cures a poisoned hero." },
    { TOWN | DUN | BAT, "Removes a field of poison, lightning, flame or sleep next to you." },
    { DUN | BAT,       "Puts a field next to you: poison, lightning, flame or sleep." },
    { BAT,             "Fire flies at an enemy. Damage 24 to 127." },
    { OUT,             "Takes the party to the moongate you choose, 1 to 8 (page MOONGATES). Not from a ship or the balloon." },
    { ALL,             "Gives a hero 75 to 99 hit points." },
    { BAT,             "Ice flies at an enemy. Damage 32 to 255." },
    { BAT,             "For 10 rounds the enemies also hit each other." },
    { BAT,             "Flies at an enemy. Damage 232: it kills nearly everything." },
    { DUN,             "Lights a dungeon like a torch, for 200 steps." },
    { BAT,             "A small missile flies at an enemy. Damage 16 to 63." },
    { BAT,             "For 10 rounds nobody can cast spells, not even your party." },
    { ALL,             "Opens the chest here. Its trap does no harm, except in battles." },
    { BAT,             "For 10 rounds half of the enemies' blows miss." },
    { BAT,             "For 10 rounds a hero often gets a second turn." },
    { OUT | TOWN | DUN, "Brings a dead hero back to life." },
    { BAT,             "Puts enemies to sleep, the weak ones first. Not the undead." },
    { BAT,             "An earthquake: it kills about half of the enemies, but not the strongest." },
    { BAT,             "About half of the undead run away." },
    { OUT | TOWN | DUN, "Shows the place from above, like a gem." },
    { OUT,             "Turns the wind to the direction you choose." },
    { DUN,             "Takes the party out of the dungeon." },
    { DUN,             "Takes the party one floor up, to a random spot. Not in the Abyss." },
    { DUN,             "Takes the party one floor down, to a random spot. Not in the Abyss." } };
static const char *const k_reagent[8] = { "Sulfur Ash", "Ginseng", "Garlic", "Spider Silk", "Blood Moss", "Black Pearl", "Nightshade", "Mandrake" };
/* the two secret recipes and who tells them: a place and a person of u4_notes.c (Mentorian in Cove, Nigel in the Lycaeum), text 6 */
static const struct { uint8_t spell, town, who; } k_secret[2] = { { 6, 15, 3 }, { 17, 1, 14 } };
#define TOLD  (1u << 6)
#define MIXED (1u << 12)                              /* not a text (they are 1-11): the party has mixed it itself; kept per save slot, too */

static const char *where_text(unsigned m)
{
    return m == ALL ? "ANYWHERE" : m == OUT ? "OUTDOORS ONLY" : m == DUN ? "DUNGEONS ONLY" : m == BAT ? "BATTLES ONLY" : m == (DUN | BAT) ? "DUNGEONS, BATTLES"
         : m & BAT ? "NOT OUTDOORS" : "NOT IN BATTLES";
}
static const char *spell_name(int n) { const char *p = (const char *)rom() + 0x7BB8; while (n--) p += strlen(p) + 1; return p; }
static unsigned recipe(int n) { return rom()[2 * 0x4000 + 0x8F3 + n]; }
static int mixed(int n) { return sms_read8((uint16_t)(0xC937 + n)); }
static int have(int k) { return sms_read8((uint16_t)(0xC92F + k)); }
static bool known(int n)
{
    for (int i = 0; i < 2; i++) if (k_secret[i].spell == n) return (u4_heard[k_secret[i].town][k_secret[i].who] & (TOLD | MIXED)) != 0;
    return true;
}
static int can_mix(int n)                             /* how many more */
{
    int most = 99 - mixed(n); unsigned rec = recipe(n);
    for (int k = 0; k < 8; k++) if (rec >> (7 - k) & 1 && have(k) < most) most = have(k);
    return most;
}
void u4_book_frame(void)
{
    if (!playing()) return;
    for (int i = 0; i < 2; i++) if (mixed(k_secret[i].spell)) u4_heard[k_secret[i].town][k_secret[i].who] |= MIXED;
}

static int s_sp;                                      /* the chosen spell */
static void spells_key(int k)
{
    int d = k == HUD_KEY_UP ? 25 : k == HUD_KEY_DOWN ? 1 : k == HUD_KEY_LEFT || k == HUD_KEY_RIGHT ? 13 : 0;
    s_sp = (s_sp + d) % 26;
}
/* spells from `first` on in columns of `rows`: name, number mixed, + = more can be mixed now */
static void spell_list(uint32_t *fb, int w, int h, int x0, int y0, int cw, int step, int cols, int rows, int first, bool mark)
{
    bool on = playing();
    for (int i = first; i < 26 && i < first + cols * rows; i++) {
        int x = x0 + cw * ((i - first) / rows), y = y0 + step * ((i - first) % rows), n = on ? mixed(i) : 0;
        bool sel = mark && i == s_sp, can = on && known(i) && can_mix(i) > 0;
        if (sel) hud_fill(fb, w, h, x - 3, y - 2, x + cw - 4, y + 9, SEL, false);
        hud_text(fb, w, h, x, y, spell_name(i), sel ? WHITE : can || n || !on ? LIGHT : GREY);
        if (on) num(fb, w, h, x + cw - 13, y, n, n ? WHITE : GREY);
        if (can) hud_text(fb, w, h, x + cw - 12, y, "+", WHITE);
    }
}
static void spell_details(uint32_t *fb, int w, int h, int x, int y, int x1, int y1)
{
    int n = s_sp, cols = (x1 - x) / 6, vx = x + 78; bool on = playing(), tight = y1 - y < 200; unsigned rec = recipe(n);
    hud_text_scaled(fb, w, h, x, y - (tight ? 0 : 2), spell_name(n), WHITE, tight ? 1 : 2); y += tight ? 11 : 22;
    y = u4_para(fb, w, h, x, y, y1, cols, k_spell[n].what, LIGHT) + (tight ? 2 : 8);
    int step = tight ? 9 : 12;
    hud_text(fb, w, h, x, y, "MAGIC POINTS", GREY); num(fb, w, h, vx + 12, y, rom()[0x5DE1 + n], WHITE); y += step;
    hud_text(fb, w, h, x, y, "WORKS", GREY); hud_text(fb, w, h, tight ? x + 36 : vx, y, where_text(k_spell[n].where), WHITE); y += step;
    if (on) { hud_text(fb, w, h, x, y, "MIXED", GREY); num(fb, w, h, vx + 12, y, mixed(n), WHITE); y += step; }
    y += tight ? 2 : 8;
    hud_text(fb, w, h, x, y, "RECIPE", CYAN);
    if (!known(n)) { u4_para(fb, w, h, x, y + step, y1, cols, "Not known yet. The printed book keeps it secret, too: somebody in Britannia can tell you.", LIGHT); return; }
    if (on) hud_text(fb, w, h, x1 - 48, y, "YOU HAVE", GREY);
    y += step;
    for (int k = 0; k < 8; k++) {
        if (!(rec >> (7 - k) & 1)) continue;
        hud_text(fb, w, h, x + 6, y, k_reagent[k], WHITE);
        if (on && have(k)) num(fb, w, h, x1 - 6, y, have(k), WHITE);
        else if (on) hud_text(fb, w, h, x1 - 30, y, "NONE", YEL);
        y += tight ? 9 : 11;
    }
    if (!on || y + 12 > y1) return;
    char t[40]; int m = can_mix(n);
    if (m > 0) snprintf(t, sizeof t, "ENOUGH FOR %d MORE", m);
    else snprintf(t, sizeof t, "%s", mixed(n) >= 99 ? "99 IS THE MOST" : "SOMETHING IS MISSING");
    hud_text(fb, w, h, x, y + 4, t, m > 0 ? GREY : YEL);
}
static void spells_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    {   static bool sent; const char *k = getenv("U4_BOOK_KEYS");    /* test: keys for this page (L R U D) */
        if (k && !sent) { sent = true; for (; *k; k++) spells_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT : *k == 'U' ? HUD_KEY_UP : HUD_KEY_DOWN); } }
    const char *legend = "NUMBER = MIXED   + = YOU CAN MIX MORE"; bool on = playing();
    if (hud_preview()) {                              /* beside the menu's list: the spells and the reagents at a glance */
        int cw = (x1 - x0 - 8) / 2, y = y0;
        if (on) { hud_text(fb, w, h, x0 + 4, y, legend, GREY); y += 13; }
        spell_list(fb, w, h, x0 + 4, y, cw, 11, 2, 13, 0, false); y += 13 * 11 + 3;
        if (!on) return;
        hud_fill(fb, w, h, x0 + 4, y, x1 - 4, y + 1, LINE, false); y += 6;
        for (int k = 0; k < 8 && y + 11 * (k & 3) + 8 <= y1; k++) {
            int x = x0 + 4 + cw * (k >> 2), yy = y + 11 * (k & 3), n = have(k);
            hud_text(fb, w, h, x, yy, k_reagent[k], n ? LIGHT : GREY); num(fb, w, h, x + cw - 13, yy, n, n ? WHITE : GREY);
        }
        return;
    }
    bool wide = x1 - x0 >= 300; int rows = wide ? 13 : (y1 - y0 - 26) / 11, first = 0;
    if (!wide) { first = s_sp - rows / 2; if (first > 26 - rows) first = 26 - rows; if (first < 0) first = 0; }
    hud_text(fb, w, h, x0 + 4, y0, "SPELLS", CYAN);
    if (on && wide) hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(legend), y0, legend, GREY);
    spell_list(fb, w, h, x0 + 5, y0 + 17, 84, wide ? 16 : 11, wide ? 2 : 1, rows, first, true);
    int split = x0 + (wide ? 172 : 88);
    hud_fill(fb, w, h, split, y0 + 12, split + 1, y1 - 12, LINE, false);
    spell_details(fb, w, h, split + 8, y0 + 17, x1 - 4, y1 - 10);
    hud_text(fb, w, h, x0 + 4, y1 - 9, "ARROWS CHOOSE A SPELL", GREY);
}

/* ---- MOONGATES ---- */
static const char *const k_gate[8] = { "MOONGLOW", "BRITAIN", "JHELOM", "YEW", "MINOC", "TRINSIC", "SKARA BRAE", "MAGINCIA" };
/* the game's own picture of a phase (7 x 7 pixels, k times as large) in a black box, like at the top of its screen; the dark moon,
   which the game does not show, as a thin ring */
static void moon(uint32_t *fb, int w, int h, int x, int y, int k, int ph)
{
    const uint8_t *g = rom() + 0x13 * 0x4000 + (0xAFAF & 0x3FFF) + 32 * (ph ? ph : 4);
    uint8_t c[9][9]; memset(c, 0, sizeof c);          /* 1 = white, 2 = grey (color 4), with an empty edge */
    for (int j = 0; j < 7; j++) for (int i = 0; i < 7; i++) {
        int v = 0; for (int p = 0; p < 4; p++) v |= (g[4 * j + p] >> (7 - i) & 1) << p;
        c[j + 1][i + 1] = v == 1 ? 1 : v == 4 ? 2 : 0;
    }
    hud_fill(fb, w, h, x, y, x + 9 * k + 2, y + 9 * k + 2, LINE, false);
    hud_fill(fb, w, h, x + 1, y + 1, x + 9 * k + 1, y + 9 * k + 1, BLACK, false);
    for (int j = 1; j < 8; j++) for (int i = 1; i < 8; i++) {
        if (!c[j][i]) continue;
        bool rim = !c[j][i - 1] || !c[j][i + 1] || !c[j - 1][i] || !c[j + 1][i];
        if (!ph && !rim) continue;
        int X = x + 1 + k * i, Y = y + 1 + k * j;
        hud_fill(fb, w, h, X, Y, X + k, Y + k, !ph ? 0xFF50586Cu : c[j][i] == 1 ? WHITE : 0xFFAAAAAAu, false);
    }
}
static void gates_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    bool pre = hud_preview(), wide = x1 - x0 >= 300, small = y1 - y0 < 200, on = playing(), sextant = on && sms_read8(0xC916);
    const uint8_t *g = rom() + 0x7CA3;
    int a = on ? sms_read8(0xC95D) & 7 : -1, b = on ? sms_read8(0xC95F) & 7 : -1, step = small ? 13 : wide ? 22 : 20, k = small ? 1 : 2, box = 9 * k + 2;
    int xa = x0 + 4, xb = x0 + (wide ? 206 : (x1 - x0) / 2 + 4), y = y0, ty = (box - 8) / 2 + 1;
    char t[96];
    if (!pre) { hud_text(fb, w, h, x0 + 4, y, "MOONGATES", CYAN); y += small ? 11 : 14; }
    hud_text(fb, w, h, xa, y, wide ? "LEFT MOON: A GATE OPENS NEAR" : "LEFT MOON: GATE NEAR", GREY); hud_text(fb, w, h, xb, y, wide ? "RIGHT MOON: IT LEADS TO" : "RIGHT MOON: TO", GREY); y += small ? 10 : 13;
    for (int i = 0; i < 8; i++, y += step) {
        if (i == a) { hud_fill(fb, w, h, xa - 2, y - 1, xb - 8, y + box + 1, SEL, false); hud_text(fb, w, h, xb - 28, y + ty, "NOW", YEL); }
        if (i == b) { hud_fill(fb, w, h, xb - 2, y - 1, x1 - 2, y + box + 1, SEL, false); hud_text(fb, w, h, x1 - 22, y + ty, "NOW", YEL); }
        moon(fb, w, h, xa, y, k, i); moon(fb, w, h, xb, y, k, i);
        bool two = wide && sextant;                   /* coordinates as the game gives them, once the party can measure them (like on the MAP) */
        snprintf(t, sizeof t, "%d %s", i + 1, k_gate[i]); hud_text(fb, w, h, xa + box + 6, two ? y + 1 : y + ty, t, i == a ? WHITE : LIGHT);
        if (two) {
            snprintf(t, sizeof t, "LAT %c'%c\"  LONG %c'%c\"", 'A' + (g[2 * i + 1] >> 4), 'A' + (g[2 * i + 1] & 15), 'A' + (g[2 * i] >> 4), 'A' + (g[2 * i] & 15));
            hud_text(fb, w, h, xa + box + 18, y + 11, t, GREY);
        }
        hud_text(fb, w, h, xb + box + 6, y + ty, k_gate[i], i == b ? WHITE : LIGHT);
    }
    int cols = (x1 - x0 - 8) / 6; y += 3;
    if (on) {
        int st = sms_read8(0xC95E) & 31;              /* steps of 32: 0-5 it opens, 26-31 it closes */
        snprintf(t, sizeof t, "NOW: THE GATE NEAR %s %s. IT LEADS TO %s.", k_gate[a], st < 6 ? "OPENS" : st > 25 ? "CLOSES" : "IS OPEN", a == 4 && b == 4 ? "THE SHRINE OF SPIRITUALITY" : k_gate[b]);
        y = u4_para(fb, w, h, x0 + 4, y, y1, cols, t, YEL) + 2;
    }
    y = u4_para(fb, w, h, x0 + 4, y, y1, cols, "Both moons full: to the Shrine of Spirituality.", LIGHT) + 2;
    if (!pre) u4_para(fb, w, h, x0 + 4, y, y1, cols, "The spell Gate asks for the number.", LIGHT);
}
static void no_key(int k) { (void)k; }                /* nothing to choose; with a key function the page opens over the whole screen */

/* ---- VIRTUES ---- */
static const char *const k_virtue[8] = { "HONESTY", "COMPASSION", "VALOR", "JUSTICE", "SACRIFICE", "HONOR", "SPIRITUALITY", "HUMILITY" };
static const char *const k_how[8] = { "Pay the blind woman the full price.", "Give to beggars. Let harmless ones go.", "Win against evil. Never leave such a fight.",
    "Never attack harmless ones. Pay in full.", "Give blood to a healer.", "Find what the quest needs. No town chests.", "The right mantra at a shrine. Ask the seer.", "Answer humbly when people ask you." };
static void virtues_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    bool pre = hud_preview(), wide = x1 - x0 >= 300; char t[64];
    int y = y0, bx = x0 + 88, step = wide ? 26 : (y1 - y0 - 14) / 8, done = 0, bw = x1 - 46 - bx;
    if (!pre) { hud_text(fb, w, h, x0 + 4, y, "VIRTUES", CYAN); y += 17; if (!wide) step = (y1 - y) / 8; }
    if (!playing()) { hud_text(fb, w, h, x0 + 4, y + 3, "Start or load a game first.", GREY); return; }
    for (int i = 0; i < 8; i++) done += !sms_read8((uint16_t)(0xC90B + i));
    snprintf(t, sizeof t, "%d OF 8 EIGHTHS REACHED", done);
    if (pre) { hud_text(fb, w, h, x0 + 4, y, t, GREY); y += 14; } else hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    for (int i = 0; i < 8; i++, y += step) {
        int v = sms_read8((uint16_t)(0xC90B + i)); if (v > 99) v = 99;
        hud_text(fb, w, h, x0 + 4, y, k_virtue[i], WHITE);
        hud_fill(fb, w, h, bx, y - 1, bx + bw, y + 8, v ? BLACK : 0xFF203050u, false);
        if (v) hud_fill(fb, w, h, bx + 1, y, bx + 1 + (bw - 2) * v / 99, y + 7, v == 99 ? YEL : 0xFF4888D0u, false);
        else hud_text(fb, w, h, bx + bw / 2 - 42, y, "EIGHTH REACHED", WHITE);
        if (v && v < 99) num(fb, w, h, x1 - 28, y, v, WHITE); else hud_text(fb, w, h, x1 - 40, y, v ? "READY" : "DONE", YEL);
        if (wide) hud_text(fb, w, h, bx, y + 11, k_how[i], GREY);
    }
    if (!wide) return;
    hud_text(fb, w, h, x0 + 4, y + 1, "READY  Meditate three cycles at the virtue's shrine.", LIGHT);
    hud_text(fb, w, h, x0 + 4, y + 11, "DONE   A bad deed takes the eighth away again.", LIGHT);
}

void u4_book_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    hud_add_map_page("SPELLS", spells_draw, spells_key, NULL);
    hud_add_map_page("MOONGATES", gates_draw, no_key, NULL);
    hud_add_map_page("VIRTUES", virtues_draw, no_key, NULL);          /* (u4_qol.c shows and hides it) */
}
