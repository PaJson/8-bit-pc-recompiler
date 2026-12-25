/*
 * u4_notes.c - Ultima IV: the menu's NOTEBOOK page, what people have told the party (found in the ROM 2026-12-25; details
 * in Docs/notes/ultima-iv.md).
 *
 * People: 16 places with 16 people each. $351D + 3 * (place - 2, 0 for both floors of the castle) = bank and address of 16
 * pointers; a person's record =
 * 4 bytes, the topic links up to $FF, then texts that end with 0: 1 name, 2 look, 3 job, 4 health, 5 / 6 the answers
 * to the two topics, 7 a question to the party, 8 / 9 the reply to yes / no, 10 / 11 the topics' words.
 * $354D prints text B of the person at $C9A5 (+7 = the person's number, from 1): the hook there notes it as heard. Only
 * heard texts are shown, read from the player's own ROM; nobody is named before giving the name.
 * Test env: U4_NOTES_LOG=1, U4_NOTES_KEYS (keys for the page).
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "hud.h"
#include "sms_runtime.h"

extern uint8_t *glue_rom_image(size_t *size);

#define WHITE 0xFFFFFFFFu
#define GREY  0xFF8C96AAu
#define CYAN  0xFF60D0FFu
#define NTOWN 16
#define NTEXT 11
static const char *const k_town[NTOWN] = { "LORD BRITISH'S CASTLE", "THE LYCAEUM", "EMPATH ABBEY", "SERPENT'S HOLD", "MOONGLOW", "BRITAIN",
    "JHELOM", "YEW", "MINOC", "TRINSIC", "SKARA BRAE", "MAGINCIA", "PAWS", "BUCCANEER'S DEN", "VESPER", "COVE" };

uint16_t u4_heard[NTOWN][16];                       /* bit n = text n was heard (bit 12: u4_book.c); kept per save slot by u4_map.c */
#define TEXTS 0x0FFE
static const uint8_t *s_rom; static size_t s_rom_n;

static uint8_t rb(int bank, int a) { size_t o = (size_t)bank * 0x4000 + (a & 0x3FFF); return o < s_rom_n ? s_rom[o] : 0; }
/* text n (1..11) of a person; "" = none */
static const char *text(int town, int who, int n, char *out, size_t cap)
{
    out[0] = 0;
    if (!s_rom) s_rom = glue_rom_image(&s_rom_n);
    if (!s_rom) return out;
    int e = 0x351D + 3 * town, bank = rb(0, e), list = rb(0, e + 1) | rb(0, e + 2) << 8;
    int p = (rb(bank, list + 2 * who) | rb(bank, list + 2 * who + 1) << 8) + 4;
    for (int g = 0; rb(bank, p) != 0xFF; p++) if (++g > 64) return out;
    p++;
    for (int k = 1; k < n; k++) for (int g = 0; rb(bank, p++); ) if (++g > 512) return out;
    size_t o = 0;
    for (; rb(bank, p) && o + 1 < cap; p++) { uint8_t c = rb(bank, p); out[o++] = c >= 32 && c < 127 ? (char)c : ' '; }
    while (o && out[o - 1] == ' ') o--;
    out[o] = 0;
    return out;
}

/* [insn_hooks] $354D: text B of the person $C9A5 is about to be printed */
int u4_talk_text(void)
{
    int npc = sms_read8(0xC9A5) | sms_read8(0xC9A6) << 8, town = sms_read8(0xC9A0) - 2, who = sms_read8((uint16_t)(npc + 7)) - 1, n = g_z80.b;
    if (town == -1) town = 0;                        /* the castle's ground floor (place 1): one list for both floors ($33EE) */
    if (town < 0 || town >= NTOWN || who < 0 || who > 15 || n < 1 || n > NTEXT) return 0;
    if (!(u4_heard[town][who] >> n & 1)) {
        u4_heard[town][who] |= (uint16_t)(1u << n);
        if (getenv("U4_NOTES_LOG")) { char t[160]; fprintf(stderr, "[u4_notes] %s person %d text %d: %s\n", k_town[town], who + 1, n, text(town, who, n, t, sizeof t)); }
    }
    return 0;
}

/* ---- the page: the people met in one place on the left, on the right what the chosen one has said ---- */
static int s_town = -1, s_sel;
static int met(int town, int *list)
{
    int n = 0;
    for (int i = 0; i < 16; i++) if (u4_heard[town][i] & TEXTS) { if (list) list[n] = i; n++; }
    return n;
}
static void notes_key(int key)
{
    if (s_town < 0) return;
    int n = met(s_town, NULL);
    if (key == HUD_KEY_UP) s_sel = s_sel > 0 ? s_sel - 1 : n ? n - 1 : 0;
    else if (key == HUD_KEY_DOWN) s_sel = s_sel + 1 < n ? s_sel + 1 : 0;
    else if (key == HUD_KEY_LEFT || key == HUD_KEY_RIGHT || key == HUD_KEY_PREV || key == HUD_KEY_NEXT) {
        int d = key == HUD_KEY_RIGHT || key == HUD_KEY_NEXT ? 1 : NTOWN - 1;
        for (int i = 1; i <= NTOWN; i++) if (met((s_town + d * i) % NTOWN, NULL)) { s_town = (s_town + d * i) % NTOWN; s_sel = 0; break; }
    }
}
/* text in lines of `cols` characters at word ends, down to y1; returns the y below it */
int u4_para(uint32_t *fb, int w, int h, int x, int y, int y1, int cols, const char *t, uint32_t c)
{
    while (*t && y + 8 <= y1) {
        int n = (int)strlen(t);
        if (n > cols) { n = cols; while (n > 0 && t[n] != ' ') n--; if (!n) n = cols; }
        char l[96]; if (n > 95) n = 95;
        memcpy(l, t, (size_t)n); l[n] = 0;
        hud_text(fb, w, h, x, y, l, c); y += 9;
        t += n; while (*t == ' ') t++;
    }
    return y;
}
static void upper(char *t) { for (; *t; t++) if (*t >= 'a' && *t <= 'z') *t = (char)(*t - 32); }
static void notes_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    if (s_town < 0) {                                 /* opens on the place the party is in, else the first with notes */
        int here = sms_read8(0xC99F) == 1 ? sms_read8(0xC9A0) - 2 : -1;
        if (here == -1 && sms_read8(0xC99F) == 1) here = 0;
        s_town = here >= 0 && here < NTOWN && met(here, NULL) ? here : 0;
        for (int i = 0; i < NTOWN && !met(s_town, NULL); i++) s_town = (s_town + 1) % NTOWN;
        s_sel = 0;
    }
    {   static int sent; const char *k = getenv("U4_NOTES_KEYS");    /* test: keys for this page (L R U D) */
        if (k && !sent) { sent = 1; for (; *k; k++) notes_key(*k == 'L' ? HUD_KEY_LEFT : *k == 'R' ? HUD_KEY_RIGHT : *k == 'U' ? HUD_KEY_UP : HUD_KEY_DOWN); } }
    int list[16], n = met(s_town, list);
    char t[200], a[180];
    if (!n) {
        hud_text(fb, w, h, x0 + 4, y0, "NOTEBOOK", CYAN);
        hud_text(fb, w, h, x0 + 4, y0 + 20, "What people tell you is written down here.", GREY);
        return;
    }
    if (s_sel >= n) s_sel = n - 1;
    hud_text(fb, w, h, x0 + 4, y0, k_town[s_town], CYAN);
    snprintf(t, sizeof t, n == 1 ? "%d PERSON MET" : "%d PEOPLE MET", n);
    hud_text(fb, w, h, x1 - 4 - 6 * (int)strlen(t), y0, t, GREY);
    if (!hud_preview()) hud_text(fb, w, h, x0 + 4, y1 - 9, "UP/DOWN PERSON  LEFT/RIGHT PLACE", GREY);
    int y = y0 + 14, split = x0 + 4 + 21 * 6 + 4, cols = (x1 - 4 - split - 6) / 6;
    if (hud_preview() && x1 - x0 < 260) { split = x1; cols = 0; }        /* beside the menu's list: only the names */
    for (int i = 0; i < n; i++) {
        int who = list[i]; bool name = u4_heard[s_town][who] >> 1 & 1;
        text(s_town, who, name ? 1 : 2, a, sizeof a);
        size_t l = strlen(a); if (!name && l && a[l - 1] == '.') a[l - 1] = 0;
        a[21] = 0;
        if (i == s_sel) hud_fill(fb, w, h, x0 + 2, y - 2, split - 2, y + 9, 0xFF2A4A78u, false);
        hud_text(fb, w, h, x0 + 5, y, a, i == s_sel ? WHITE : name ? 0xFFC8D0DCu : GREY);
        y += 11;
    }
    if (!cols) return;
    hud_fill(fb, w, h, split, y0 + 12, split + 1, y1 - 12, 0xFF3C6EA0u, false);
    int who = list[s_sel]; uint16_t m = u4_heard[s_town][who]; int x = split + 6;
    y = y0 + 14;
    if (m >> 1 & 1) { text(s_town, who, 1, a, sizeof a); hud_text(fb, w, h, x, y, a, WHITE); y += 10; }
    if (m >> 2 & 1) { text(s_town, who, 2, a, sizeof a); y = u4_para(fb, w, h, x, y, y1, cols, a, GREY) + 4; }
    for (int k = 3; k <= 9; k++) {                    /* (the page has room for everybody's texts, the preview beside the list not) */
        if (!(m >> k & 1) || y + 17 > y1) continue;
        if (k == 5 || k == 6) { text(s_town, who, k + 5, t, 40); upper(t); }        /* the topic's word */
        else snprintf(t, sizeof t, "%s", k == 3 ? "JOB" : k == 4 ? "HEALTH" : k == 7 ? "ASKED YOU" : k == 8 ? "YOU SAID YES" : "YOU SAID NO");
        hud_text(fb, w, h, x, y, t, CYAN); y += 9;
        text(s_town, who, k, a, sizeof a);
        y = u4_para(fb, w, h, x + 6, y, y1, cols - 1, a, WHITE) + 3;
    }
    t[0] = 0;                                         /* what everybody can be asked */
    if (!(m >> 1 & 1)) strcat(t, " NAME"); if (!(m >> 3 & 1)) strcat(t, " JOB"); if (!(m >> 4 & 1)) strcat(t, " HEALTH");
    if (t[0] && y + 10 <= y1) { snprintf(a, sizeof a, "NOT ASKED YET:%s", t); u4_para(fb, w, h, x, y + 2, y1, cols, a, GREY); }
}
void u4_notes_hud_closed(void) { s_town = -1; }
void u4_notes_init(void)
{
    static bool once;
    if (once) return;
    once = true;
    hud_add_map_page("NOTEBOOK", notes_draw, notes_key, NULL);          /* a whole-screen page, like the map */
}
