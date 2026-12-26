/*
 * mw5_qol.c - Wonder Boy in Monster World: options (menu: F1 / gamepad L1; mw5_qol.ini in the game folder or $MW5_QOL_INI).
 * Every option defaults to the original game. (Wonder Boy V: the prefix mw_ is Miracle Warriors.)
 *
 *  MAP page    : mw5_map.c. PASSWORDS page: mw5_pass.c (with the option PASSWORD MEMORY).
 *  MULTIPLIERS page: GOLD (what you find), DAMAGE DEALT / RECEIVED x0 ..
 *  HELPERS page: PASSWORD MEMORY.
 *  CHEATS page : INFINITE LIFE, INFINITE MAGIC, INFINITE ITEMS (potion and elixir are not used up), FREE SHOPS (and inns).
 *  DISPLAY page: SIDE PANEL (mw5_map.c), FAST FORWARD (speed while TAB / pad R2 is held), MAP REVEAL (what you have seen or the whole map).
 *  SOUND page  : MUSIC / SOUND EFFECTS volume (host mixing only). No SOUND CHIP: the driver knows only the PSG.
 *
 * ROM facts (found in the ROM 2026-12-26, details in Docs/notes/monster-world.md):
 *  - Life $C58C (word: 1/256 of a quarter heart, quarters), hearts $C58B. A hit: $5382, HL = strength $C5C3 - defense $C6FA (at least
 *    $0040), the only place that takes life. Your hit: $9C8A (bank 5), B off the enemy's hit points ix+$1B, bosses too.
 *  - Gold $C67D (word): $5B21 adds BC, $5B77 takes BC off or says "too little" ($C680 = 0); called at $2A72 (shop) and $2B0C (inn).
 *  - Magic $C585-$C58A (low digit = left, high digit = most): $0EEC takes one of the chosen kind ($C58E). Potion $C583 and elixir $C584 are
 *    gone at $0E98, $0EA6 and $53A8, the choice $C590 at $0F0E.
 *  - Sound driver (bank 14): $DE04 = song, $DE05 = effect. Tracks of 48 bytes, bit 7 of the first byte = playing, the second byte = the output:
 *    music from $DE40, effects $DF00, $DF30, $DF60.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "hud.h"
#include "sms_runtime.h"
#include "z80_ops.h"
#include "glue.h"
#include "../Shared/qol.h"

extern int  mw5_pass_i;                               /* PASSWORD MEMORY (mw5_pass.c): 0 off, 1 on */
extern void mw5_pass_init(void), mw5_pass_on(void);
extern int  mw5_map_reveal;                           /* MAP REVEAL (mw5_map.c): 0 what was seen, 1 the whole map */
extern void mw5_map_init(void), mw5_map_frame(uint64_t frame), mw5_map_hud_closed(void), mw5_map_panel(uint32_t *b, int w, int h);
static int s_gold_i = 1, s_dealt_i = 1, s_recv_i = 1;                                /* multipliers x0 .. (= index) */
static int s_life_i, s_magic_i, s_item_i, s_free_i;   /* the cheats, 0 = off */
static int s_panel_i;                                 /* SIDE PANEL: 0 off, 1 on */
static uint64_t s_frame;
static bool qlog(void) { static int on = -1; if (on < 0) on = getenv("MW5_LOG") != NULL; return on; }

/* every frame the outputs a playing effect uses get the effect volume, all others the music volume */
static void sound_frame(void)
{
    unsigned psg = 0;
    for (uint16_t t = 0xDF00; t <= 0xDF60; t = (uint16_t)(t + 0x30)) {
        if (!(sms_read8(t) & 0x80)) continue;
        unsigned k = sms_read8((uint16_t)(t + 1)) >> 5 & 3;
        psg |= k == 3 ? 0xCu : 1u << k;               /* the noise takes its pitch from output 2 */
    }
    qol_psg_gains(psg);
}
static void on_volume_changed(void) { sound_frame(); }
static int open_page(void)
{
    const char *t = getenv("MW5_HUD_PAGE");               /* test: the page the menu opens on */
    return hud_page_index(t ? t : "MULTIPLIERS");
}

static const char *const k_onoff[] = { "OFF (ORIGINAL)", "ON" };
static const char *const k_reveal[] = { "WHAT YOU SAW", "WHOLE MAP" };
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
/* the options: the F1 pages (Docs/notes/options-spec.md) and mw5_qol.ini (Common/sms/Shared/qol.h) */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "GOLD", qol_mult, 101, &s_gold_i, NULL, "Gold you find." },
      "gold_multiplier", QOL_INT(0, 100, 0), "gold you find x0 .. x100 (1 = original; 65535 at most)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, 11, &s_dealt_i, NULL, "Damage you do." },
      "damage_dealt", QOL_INT(0, 10, 0), "damage you do x0 .. x10 (1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, 11, &s_recv_i, NULL, "Damage you take." },
      "damage_received", QOL_INT(0, 10, 0), "damage you take x0 .. x10 (1 = original)", 0 },
    { "HELPERS", { "PASSWORD MEMORY", k_onoff, 2, &mw5_pass_i, mw5_pass_on, "The page PASSWORDS keeps them, and the title's PASSWORD has the last one filled in." },
      "password_memory", QOL_BOOL, "1 = passwords are kept, the menu has a page for them and the title screen's PASSWORD has the last one filled in", 0 },
    { "CHEATS", { "INFINITE LIFE", k_onoff, 2, &s_life_i, NULL, "Hits cost no hearts." },
      "infinite_life", QOL_BOOL, "1 = hits cost no hearts", 0 },
    { "CHEATS", { "INFINITE MAGIC", k_onoff, 2, &s_magic_i, NULL, "Magic is not used up." },
      "infinite_magic", QOL_BOOL, "1 = magic is not used up", 0 },
    { "CHEATS", { "INFINITE ITEMS", k_onoff, 2, &s_item_i, NULL, "Potion and elixir are not used up." },
      "infinite_items", QOL_BOOL, "1 = potion and elixir are not used up", 0 },
    { "CHEATS", { "FREE SHOPS", k_onoff, 2, &s_free_i, NULL, "You need no gold and pay nothing." },
      "free_shops", QOL_BOOL, "1 = no gold is needed and none is paid (shops, inns)", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "Your values, what you wear and the map. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: your values, what you wear, the map (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &mw5_map_reveal, NULL, "What you have seen, or the whole map with what is in the chests. At 100% a map opens whole by itself." },
      "map_reveal", QOL_BOOL, "MAP page and side panel: 0 = what you have seen, 1 = the whole map with what is in the chests", QO_PLUS },
    { "SOUND", { "MUSIC", qol_pct, 101, &qol_music_i, on_volume_changed, "Volume of the music." },
      "music_volume", QOL_INT(0, 100, 0), "music volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND EFFECTS", qol_pct, 101, &qol_sfx_i, on_volume_changed, "Volume of the sound effects." },
      "sfx_volume", QOL_INT(0, 100, 0), "sound effects volume in percent (0..100)", QO_PLUS },
};
static QolGame s_qol = {
    .ini = "mw5_qol.ini", .ini_env = "MW5_QOL_INI", .first_page = "MULTIPLIERS", .opts = k_opts, .nopts = QOL_COUNT(k_opts),
    .title = "Wonder Boy in Monster World options (also in game: F1 / gamepad L1).",
};
static void on_close(void) { qol_save(&s_qol); mw5_map_hud_closed(); }
static void on_panel_toggled(bool on) { s_panel_i = on; qol_save(&s_qol); }   /* F2 / pad R1 */

static unsigned scale(unsigned v, int mult, unsigned most, const char *what)
{
    unsigned r = v * (unsigned)mult; if (r > most) r = most;
    if (qlog() && mult != 1) fprintf(stderr, "[mw5] %llu %s %u x%d -> %u\n", (unsigned long long)s_frame, what, v, mult, r);
    return r;
}
/* [insn_hooks] $5B21: BC = the gold found (0 = only show it) */
int mw5_gold(void)
{
    unsigned v = (unsigned)(g_z80.b << 8 | g_z80.c);
    if (s_gold_i != 1 && v) { v = scale(v, s_gold_i, 0xFFFF, "gold"); g_z80.b = (uint8_t)(v >> 8); g_z80.c = (uint8_t)v; }
    return 0;
}
/* [insn_hooks] $9C8A (bank 5): B = the damage of your hit */
int mw5_dealt(void) { if (s_dealt_i != 1) g_z80.b = (uint8_t)scale(g_z80.b, s_dealt_i, 255, "damage dealt"); return 0; }
/* [insn_hooks] $5382: HL = the life a hit costs */
int mw5_received(void)
{
    if (s_life_i) g_z80.h = g_z80.l = 0;
    else if (s_recv_i != 1) { unsigned v = scale((unsigned)(g_z80.h << 8 | g_z80.l), s_recv_i, 0x7FFF, "damage received"); g_z80.h = (uint8_t)(v >> 8); g_z80.l = (uint8_t)v; }
    return 0;
}
/* [insn_hooks] $0EEC: one of the chosen magic less */
int mw5_magic(void) { return s_magic_i; }
/* [insn_hooks] $0E98, $0EA6 the potion, $53A8 the elixir is gone; $0F0E: nothing is chosen any more */
int mw5_item(void) { return s_item_i; }
/* [insn_hooks] $2A72 (shop), $2B0C (inn) `call $5B77`: BC = the price */
int mw5_pay(void) { if (s_free_i) g_z80.b = g_z80.c = 0; return 0; }

void mw5_on_post_reset(void)
{
    qol_load(&s_qol);
    qol_on_ff();
    hud_set_title("MONSTER WORLD - OPTIONS");
    qol_pages(&s_qol);                                /* (once) */
    hud_set_on_close(on_close);
    mw5_map_init();                                   /* MAP page (once) */
    hud_set_panel(mw5_map_panel);
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
    mw5_pass_init();
    mw5_pass_on();
    {   static const char *const order[] = { "MAP", "PASSWORDS", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "FIXES", "DISPLAY", "SOUND" };
        hud_set_page_order(order, (int)(sizeof order / sizeof order[0])); }
    hud_set_open_page(open_page);
}
void mw5_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    sound_frame();
    mw5_map_frame(frame);
    {   /* test: MW5_HUD_OPEN=<frame> opens the menu (window tests: SMS_WINDOW_SHOT + _EXIT; MW5_HUD_PAGE = the page) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("MW5_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
}
