/*
 * ys_qol.c - Ys - The Vanished Omens: options (menu: F1 / gamepad L1; ys_qol.ini in the game folder or $YS_QOL_INI).
 * Every option defaults to the original game, except BUG FIXES (on: the bug costs everything since the last save; the user, 2026-12-26).
 *
 *  MAP page    : ys_map.c.
 *  MULTIPLIERS page: EXPERIENCE, GOLD (what enemies give), DAMAGE DEALT / RECEIVED x0 ..
 *  CHEATS page : INFINITE LIFE, INFINITE ITEMS (heal potion, wing and mirror are not used up), HEAL ANYWHERE (standing still
 *                brings life back in caves and towers, too), FREE SHOPS.
 *  FIXES page  : BUG FIXES (the village market's crash, see ys_left_house).
 *  DISPLAY page: SIDE PANEL (ys_map.c), FAST FORWARD (speed while TAB / pad R2 is held), MAP REVEAL (what you have seen or the whole map).
 *  SOUND page  : MUSIC / SOUND EFFECTS volume (host mixing only). No SOUND CHIP: the driver can play on the FM unit ($DE60), but this
 *                version of the game has no FM songs (their table would be at $8CFE, where other data stands: it crashes).
 *
 * ROM facts (found in the ROM 2026-12-26, details in Docs/notes/ys.md):
 *  - Hero: HP $C222, most HP $C22A, strength $C223, defense $C224, gold $C225 and experience $C227 (words), level $C1A0, what the next
 *    level needs $C1A1 (word, 0 = level 10). $BEE8 (bank 8) works the values out from the level and the worn things.
 *  - Your hit: $47D7 strength - the enemy's defense = A at $47EA (the ring of power takes it off twice); boss: C at $4A41, its HP $C252.
 *  - A hit on you: C at $4922 (after the shield ring), boss: C at $49D5.
 *  - An enemy is beaten: experience $4837, gold $4849 (DE); boss: experience $6ABD; for a favor in a house: $2FE7.
 *  - Shops and healer: $3E9B, DE = the price ($3EA4 takes it off, carry = too expensive).
 *  - Potion and wing are used up at $0ED8, the mirror (three times) at $0E46.
 *  - Life comes back by itself at $60E7: $C193 = 0 (inside) only with the heal ring worn, 1 fast, 2 slower.
 *  - Sound driver (bank 2): $8803 = all off, a byte with bit 7 in $DE64 = play it ($81-$9F songs, $A0-$B7 effects, $BC fades out), $C02D =
 *    the song of the place. Six tracks of 32 bytes from $DEAF, bit 7 of the first byte = playing; effects are on the last two, $DF2F
 *    and $DF4F, whose second byte names the output ($A0 / $C0 / $E0 = noise).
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

extern int ys_map_reveal;                             /* MAP REVEAL (ys_map.c): 0 what was seen, 1 the whole map */
extern void ys_map_init(void), ys_map_frame(uint64_t frame), ys_map_hud_closed(void), ys_map_panel(uint32_t *b, int w, int h);
static int s_exp_i = 1, s_gold_i = 1, s_dealt_i = 1, s_recv_i = 1;                   /* multipliers x0 .. (= index) */
static int s_life_i, s_item_i, s_heal_i, s_free_i;    /* the cheats, 0 = off */
static int s_fix_i = 1;                               /* BUG FIXES: the one option that is on by default */
static int s_panel_i;                                 /* SIDE PANEL: 0 off, 1 on */
static uint64_t s_frame;
static bool ylog(void) { static int on = -1; if (on < 0) on = getenv("YS_LOG") != NULL; return on; }

/* every frame the outputs a playing effect uses get the effect volume, all others the music volume */
static void sound_frame(void)
{
    unsigned psg = 0;
    for (uint16_t t = 0xDF2F; t <= 0xDF4F; t = (uint16_t)(t + 0x20)) {
        if (!(sms_read8(t) & 0x80)) continue;
        unsigned k = sms_read8((uint16_t)(t + 1)) >> 5 & 3;
        psg |= k == 3 ? 0xCu : 1u << k;               /* the noise takes its pitch from output 2 */
    }
    qol_psg_gains(psg);
}
static void on_volume_changed(void) { sound_frame(); }
static int open_page(void)
{
    const char *t = getenv("YS_HUD_PAGE");                /* test: the page the menu opens on */
    return hud_page_index(t ? t : "MAP");
}

static const char *const k_onoff[] = { "OFF (ORIGINAL)", "ON" };
static const char *const k_fix[] = { "OFF (ORIGINAL)", "ON (DEFAULT)" };
static const char *const k_reveal[] = { "WHAT YOU SAW", "WHOLE MAP" };
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
/* the options: the F1 pages (Docs/notes/options-spec.md) and ys_qol.ini (Common/sms/Shared/qol.h) */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "EXPERIENCE", qol_mult, 101, &s_exp_i, NULL, "Experience you get." },
      "exp_multiplier", QOL_INT(0, 100, 0), "experience you get x0 .. x100 (1 = original; 65535 at most)", 0 },
    { "MULTIPLIERS", { "GOLD", qol_mult, 101, &s_gold_i, NULL, "Gold from enemies." },
      "gold_multiplier", QOL_INT(0, 100, 0), "gold from enemies x0 .. x100 (1 = original; 65535 at most)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, 11, &s_dealt_i, NULL, "Damage you do." },
      "damage_dealt", QOL_INT(0, 10, 0), "damage you do x0 .. x10 (1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, 11, &s_recv_i, NULL, "Damage you take." },
      "damage_received", QOL_INT(0, 10, 0), "damage you take x0 .. x10 (1 = original)", 0 },
    { "CHEATS", { "INFINITE LIFE", k_onoff, 2, &s_life_i, NULL, "Nothing takes your life points." },
      "infinite_life", QOL_BOOL, "1 = nothing takes your life points", 0 },
    { "CHEATS", { "INFINITE ITEMS", k_onoff, 2, &s_item_i, NULL, "Heal potion, wing and mirror are not used up." },
      "infinite_items", QOL_BOOL, "1 = heal potion, wing and mirror are not used up", 0 },
    { "CHEATS", { "HEAL ANYWHERE", k_onoff, 2, &s_heal_i, NULL, "Standing still brings life back in caves and towers, too." },
      "heal_anywhere", QOL_BOOL, "1 = standing still brings life back in caves and towers, too", 0 },
    { "CHEATS", { "FREE SHOPS", k_onoff, 2, &s_free_i, NULL, "You need no gold and pay nothing." },
      "free_shops", QOL_BOOL, "1 = no gold is needed and none is paid (shops, healer)", 0 },
    { "FIXES", { "BUG FIXES", k_fix, 2, &s_fix_i, NULL, "One fix: the original can crash when you leave the village market after picking a ring or mirror you already own." },
      "bug_fixes", QOL_BOOL, "1 = leaving the village market after picking a ring or mirror you already own cannot crash the game (0 = the original)", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "Your values, what you wear and the map. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: your values, what you wear, the map (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &ys_map_reveal, NULL, "What you have seen, or the whole map. At 100% a map opens whole by itself." },
      "map_reveal", QOL_BOOL, "MAP page and side panel: 0 = what you have seen, 1 = the whole map", QO_PLUS },
    { "SOUND", { "MUSIC", qol_pct, 101, &qol_music_i, on_volume_changed, "Volume of the music." },
      "music_volume", QOL_INT(0, 100, 0), "music volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND EFFECTS", qol_pct, 101, &qol_sfx_i, on_volume_changed, "Volume of the sound effects." },
      "sfx_volume", QOL_INT(0, 100, 0), "sound effects volume in percent (0..100)", QO_PLUS },
};
static QolGame s_qol = {
    .ini = "ys_qol.ini", .ini_env = "YS_QOL_INI", .first_page = "MULTIPLIERS", .opts = k_opts, .nopts = QOL_COUNT(k_opts),
    .title = "Ys options (also in game: F1 / gamepad L1).",
};
static void on_close(void) { qol_save(&s_qol); ys_map_hud_closed(); }
static void on_panel_toggled(bool on) { s_panel_i = on; qol_save(&s_qol); }   /* F2 / pad R1 */

static unsigned scale(unsigned v, int mult, unsigned most, const char *what)
{
    unsigned r = v * (unsigned)mult; if (r > most) r = most;
    if (ylog() && mult != 1) fprintf(stderr, "[ys] %llu %s %u x%d -> %u\n", (unsigned long long)s_frame, what, v, mult, r);
    return r;
}
static void scale_de(int mult, const char *what)
{
    unsigned v = scale((unsigned)(g_z80.d << 8 | g_z80.e), mult, 0xFFFF, what);
    g_z80.d = (uint8_t)(v >> 8); g_z80.e = (uint8_t)v;
}
/* [insn_hooks] $4837 (an enemy), $6ABD (a boss), $2FE7 (a favor): DE = the experience; $4849: DE = an enemy's gold */
int ys_exp(void)  { if (s_exp_i != 1) scale_de(s_exp_i, "experience"); return 0; }
int ys_gold(void) { if (s_gold_i != 1) scale_de(s_gold_i, "gold"); return 0; }
/* [insn_hooks] $47EA: A = the damage of your hit; $4A41: C = the same against a boss */
int ys_dealt(void)      { if (s_dealt_i != 1) g_z80.a = (uint8_t)scale(g_z80.a, s_dealt_i, 255, "damage dealt"); return 0; }
int ys_dealt_boss(void) { if (s_dealt_i != 1) g_z80.c = (uint8_t)scale(g_z80.c, s_dealt_i, 255, "damage dealt (boss)"); return 0; }
/* [insn_hooks] $4922, $49D5 (boss): C = the damage of a hit on you */
int ys_received(void)
{
    if (s_life_i) g_z80.c = 0;
    else if (s_recv_i != 1) g_z80.c = (uint8_t)scale(g_z80.c, s_recv_i, 255, "damage received");
    return 0;
}
/* [insn_hooks] $BA2C (bank 7): the music of the tower's corridor takes your life; $7C07: you fall through a hole in the last fight */
int ys_life(void) { return s_life_i; }
/* [insn_hooks] $0ED8: the potion or the wing is gone; $0E46: the mirror can be used once less */
int ys_item(void) { return s_item_i; }
/* [insn_hooks] $60EA: A = how fast life comes back here (0 = not at all) */
int ys_heal(void) { if (s_heal_i && !g_z80.a) g_z80.a = 1; return 0; }
/* [insn_hooks] $3EA4: DE = the price */
int ys_price(void) { if (s_free_i) g_z80.d = g_z80.e = 0; return 0; }

/* [insn_hooks] $374C: the RET that leaves a house. A bug of the game: whoever chooses the sapphire ring or the mirror in the village
 * market although he owns it leaves two message numbers on the stack ($2DDA pushes them before it looks), and this RET takes them
 * for an address. The Z80 then runs the code at $6F50 (harmless) or $7040, and that one's RET takes the next word. $7040 writes over a
 * lot of RAM: once is harmless, the mirror twice or three times = the title screen, four times = the console hangs; what was not
 * saved is lost. BUG FIXES takes the words away. Without it the harmless case runs here as there; the others = the title screen. */
int ys_left_house(void)
{
    enum { MAIN_LOOP = 0x00D1, MIRROR = 0x7040 };
    uint16_t a = sms_read16(g_z80.sp);
    if (a == MAIN_LOOP) return 0;
    int words = 0, mirrors = 0;
    for (uint16_t p = g_z80.sp; words < 64 && sms_read16(p) != MAIN_LOOP; p = (uint16_t)(p + 2)) { words++; mirrors += sms_read16(p) == MIRROR; }
    if (ylog()) fprintf(stderr, "[ys] %llu %d words left on the stack, %d times $7040%s\n", (unsigned long long)s_frame, words, mirrors, s_fix_i ? ": taken away" : "");
    if (s_fix_i && words < 64) { g_z80.sp = (uint16_t)(g_z80.sp + 2 * words); return 0; }
    if (mirrors > 1) call_by_address(0x0000);         /* (does not come back: the game sets SP again) */
    g_z80.r = (uint8_t)((g_z80.r & 0x80) | ((g_z80.r + 1) & 0x7F));
    sms_tick(10);                                     /* this RET */
    g_z80.sp = (uint16_t)(g_z80.sp + 2);
    while (a != MAIN_LOOP) { call_by_address(a); a = sms_read16((uint16_t)(g_z80.sp - 2)); }      /* where its RET went */
    return 2;                                         /* back in the main loop */
}

void ys_on_post_reset(void)
{
    qol_load(&s_qol);
    qol_on_ff();
    hud_set_title("YS - OPTIONS");
    qol_pages(&s_qol);                                /* (once) */
    hud_set_on_close(on_close);
    ys_map_init();                                    /* MAP page (once) */
    hud_set_panel(ys_map_panel);
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
    {   static const char *const order[] = { "MAP", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "FIXES", "DISPLAY", "SOUND" };
        hud_set_page_order(order, (int)(sizeof order / sizeof order[0])); }
    hud_set_open_page(open_page);
}
void ys_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    sound_frame();
    ys_map_frame(frame);
    {   /* test: YS_HUD_OPEN=<frame> opens the menu (window tests: SMS_WINDOW_SHOT + _EXIT; YS_HUD_PAGE = the page) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("YS_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
}
