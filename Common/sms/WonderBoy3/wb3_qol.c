/*
 * wb3_qol.c - Wonder Boy III - The Dragon's Trap: options (menu: F1 / gamepad L1; wb3_qol.ini in the game folder or
 * $WB3_QOL_INI). Every option defaults to the original game.
 *
 *  MAP page    : wb3_map.c. PASSWORDS page: wb3_pass.c (with the option PASSWORD MEMORY).
 *  MULTIPLIERS page: GOLD (what enemies and chests give), DAMAGE DEALT / RECEIVED x0 ..
 *  HELPERS page: PASSWORD MEMORY.
 *  CHEATS page : INFINITE LIFE, INFINITE WEAPONS (fire balls, arrows ... and the medicine are not used up), FREE SHOPS,
 *                KEEP WEAPONS (Game Over takes them away).
 *  DISPLAY page: SIDE PANEL (wb3_map.c), FAST FORWARD (speed while TAB / pad R2 is held), MAP REVEAL (what you have seen or the whole map), TITLE SCREEN (the game has two: it is "Monster World II" on a
 *                console sold in Japan; asked for at power-on, so it changes with the next start).
 *  SOUND page  : MUSIC / SOUND EFFECTS volume (host mixing only), SOUND CHIP PSG (original: the game looks for the FM unit only
 *                on a Japanese console) / FM (the game plays all its sounds on it).
 *
 * ROM facts (found in the ROM 2026-12-25, details in Docs/notes/wonder-boy-3.md):
 *  - Player $C240: +3 / +6 = x, y, +$0F ($C24F) = form 0-5 (Hu, Lizard, Mouse, Piranha, Lion, Hawk). HP x 16 = $CF52 (word), most HP
 *    $CF54 (13 a heart), gold = 6 digits $CF55-$CF5A, medicine $CF4A, special weapons $CF3E-$CF42.
 *  - A hit: the damage waits in $C262, $4B49 `call $2506` takes DE off the HP (the only place). Enemies: HP ix+$1C, $6793 takes HL
 *    off; bosses: HP $D16A, $99CE.
 *  - Gold: $2441 shows and adds DE (4 BCD digits). Shop: $34C4 compares (carry = too expensive), $373F pays; hospital $3AB0 / $38A1.
 *  - $0FEE / $1004 = wait for the next picture (the main program is there once a frame at least, whatever it does).
 *  - Sound driver (bank 3): $8000 = all off, $8003 = play sound C, both through $105C / $104B; tracks of 32 bytes at $C100: 0-3
 *    music, 4-7 effects, bit 0 = playing; track n and n + 4 share output n (3 tones, noise). $C232 bit 0 = FM.
 *    The song of the room: $CFF9.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "hud.h"
#include "sms_runtime.h"
#include "z80_ops.h"
#include "audio/ym2413.h"
#include "glue.h"
#include "../Shared/qol.h"

extern int  wb3_pass_i;                               /* PASSWORD MEMORY (wb3_pass.c): 0 off, 1 on */
extern void wb3_pass_init(void), wb3_pass_on(void), wb3_pass_tick(void);
extern int  wb3_map_reveal;                           /* MAP REVEAL (wb3_map.c): 0 what was seen, 1 the whole map */
extern void wb3_map_init(void), wb3_map_frame(uint64_t frame), wb3_map_hud_closed(void), wb3_map_panel(uint32_t *b, int w, int h);
static int s_gold_i = 1, s_dealt_i = 1, s_recv_i = 1;                                /* multipliers x0 .. (= index) */
static int s_life_i, s_weap_i, s_free_i, s_keep_i;    /* the cheats, 0 = off */
static int s_japan_i;                                 /* TITLE SCREEN: 0 Wonder Boy III, 1 Monster World II */
static int s_fm_i;                                    /* SOUND CHIP: 0 PSG (original), 1 FM */
static int s_panel_i;                                 /* SIDE PANEL: 0 off, 1 on */
static uint64_t s_frame;
static bool wlog(void) { static int on = -1; if (on < 0) on = getenv("WB3_LOG") != NULL; return on; }

/* every frame the outputs a playing effect uses get the effect volume, all others the music volume */
static void sound_frame(void)
{
    unsigned sfx = 0;
    for (int k = 0; k < 4; k++) if (sms_read8((uint16_t)(0xC180 + 32 * k)) & 1) sfx |= 1u << k;
    bool fm = sms_read8(0xC232) & 1;
    qol_psg_gains(fm ? 0 : sfx);
    qol_fm_gains(fm ? sfx & 7 : 0);
}
static void on_volume_changed(void) { sound_frame(); }
static int open_page(void)
{
    const char *t = getenv("WB3_HUD_PAGE");               /* test: the page the menu opens on */
    return hud_page_index(t ? t : "MAP");
}

static const char *const k_onoff[] = { "OFF (ORIGINAL)", "ON" };
static const char *const k_chip[] = { "PSG (ORIGINAL)", "FM" };
static const char *const k_title[] = { "WONDER BOY III", "MONSTER WORLD II" };
static const char *const k_reveal[] = { "WHAT YOU SAW", "WHOLE MAP" };
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
/* the options: the F1 pages (Docs/notes/options-spec.md) and wb3_qol.ini (Common/sms/Shared/qol.h) */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "GOLD", qol_mult, 101, &s_gold_i, NULL, "Gold you find." },
      "gold_multiplier", QOL_INT(0, 100, 0), "gold you find x0 .. x100 (1 = original; 9999 at most at a time)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, 11, &s_dealt_i, NULL, "Damage you do." },
      "damage_dealt", QOL_INT(0, 10, 0), "damage you do x0 .. x10 (1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, 11, &s_recv_i, NULL, "Damage you take." },
      "damage_received", QOL_INT(0, 10, 0), "damage you take x0 .. x10 (1 = original)", 0 },
    { "HELPERS", { "PASSWORD MEMORY", k_onoff, 2, &wb3_pass_i, wb3_pass_on, "The page PASSWORDS keeps them, and CONTINUE has the last one filled in." },
      "password_memory", QOL_BOOL, "1 = passwords are kept, the menu has a page for them and CONTINUE has the last one filled in", 0 },
    { "CHEATS", { "INFINITE LIFE", k_onoff, 2, &s_life_i, NULL, "Hits cost no hearts." },
      "infinite_life", QOL_BOOL, "1 = hits cost no hearts", 0 },
    { "CHEATS", { "INFINITE WEAPONS", k_onoff, 2, &s_weap_i, NULL, "Special weapons and medicine are not used up." },
      "infinite_weapons", QOL_BOOL, "1 = special weapons and medicine are not used up", 0 },
    { "CHEATS", { "FREE SHOPS", k_onoff, 2, &s_free_i, NULL, "You need no gold and pay nothing." },
      "free_shops", QOL_BOOL, "1 = no gold is needed and none is paid (shops, hospital)", 0 },
    { "CHEATS", { "KEEP WEAPONS", k_onoff, 2, &s_keep_i, NULL, "Game Over does not take your special weapons." },
      "keep_weapons", QOL_BOOL, "1 = Game Over does not take the special weapons away", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "Your values, what you wear and the map. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: your values, what you wear, the map (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &wb3_map_reveal, NULL, "What you have seen, or the whole map." },
      "map_reveal", QOL_BOOL, "MAP page and side panel: 0 = what you have seen, 1 = the whole map", QO_PLUS },
    { "DISPLAY", { "TITLE SCREEN", k_title, 2, &s_japan_i, NULL, "The game's name in Japan. From the next start on." },
      "japan_title", QOL_BOOL, "title screen: 0 = Wonder Boy III (original), 1 = Monster World II, the game's name in Japan (from the next start on)", QO_PLUS },
    { "SOUND", { "MUSIC", qol_pct, 101, &qol_music_i, on_volume_changed, "Volume of the music." },
      "music_volume", QOL_INT(0, 100, 0), "music volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND EFFECTS", qol_pct, 101, &qol_sfx_i, on_volume_changed, "Volume of the sound effects." },
      "sfx_volume", QOL_INT(0, 100, 0), "sound effects volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND CHIP", k_chip, 2, &s_fm_i, NULL, "FM plays the game's own sounds for the FM sound unit." },     /* switched in wb3_tick */
      "fm_sound", QOL_BOOL, "sound chip: 0 = PSG (original: only Japanese consoles have the FM unit), 1 = FM (the game's own FM sound)", QO_PLUS },
};
static QolGame s_qol = {
    .ini = "wb3_qol.ini", .ini_env = "WB3_QOL_INI", .first_page = "MULTIPLIERS", .opts = k_opts, .nopts = QOL_COUNT(k_opts),
    .title = "Wonder Boy III options (also in game: F1 / gamepad L1).",
};
static void on_close(void) { qol_save(&s_qol); wb3_map_hud_closed(); }
static void on_panel_toggled(bool on) { s_panel_i = on; qol_save(&s_qol); }   /* F2 / pad R1 */

void wb3_call(uint16_t addr)                          /* run a game routine from a hook (its RET pops the dummy) */
{
    g_z80.sp = (uint16_t)(g_z80.sp - 2); sms_write16(g_z80.sp, 0x0000);
    call_by_address(addr);
}
/* SOUND CHIP changed in the menu: silence, the other chip as after the game's own test ($0286), the room's song again */
static void chip_switch(void)
{
    bool want = s_fm_i != 0, music = false;
    if (want == ((sms_read8(0xC232) & 1) != 0) && fm_attached() == want) return;
    for (int k = 0; k < 4; k++) music |= sms_read8((uint16_t)(0xC100 + 32 * k)) & 1;
    uint8_t song = sms_read8(0xCFF9), bank = sms_read8(0xDFFF);
    wb3_call(0x105C);
    for (int k = 0; k < 8; k++) sms_write8((uint16_t)(0xC100 + 32 * k), 0);
    fm_set_attached(want);
    sms_write8(0xC232, want ? 1 : 0);
    sms_io_out(0xF2, want ? 1 : 0);
    wb3_call(0x105C);
    sms_write8(0xFFFF, bank);                         /* ($105C leaves bank 3 there) */
    if (music) { g_z80.a = song; wb3_call(0x104B); }
    if (wlog()) fprintf(stderr, "[wb3] %llu sound chip -> %s, song %02X%s\n", (unsigned long long)s_frame, want ? "FM" : "PSG", song, music ? " again" : " (not playing)");
}

static int scale(unsigned v, int mult, unsigned most, const char *what)
{
    unsigned r = v * (unsigned)mult; if (r > most) r = most;
    if (wlog() && mult != 1) fprintf(stderr, "[wb3] %llu %s %u x%d -> %u\n", (unsigned long long)s_frame, what, v, mult, r);
    return (int)r;
}
/* [insn_hooks] $2441: DE = the gold found, 4 BCD digits */
int wb3_gold(void)
{
    if (s_gold_i == 1) return 0;
    unsigned v = (g_z80.d >> 4) * 1000u + (g_z80.d & 15) * 100u + (g_z80.e >> 4) * 10u + (g_z80.e & 15);
    v = (unsigned)scale(v, s_gold_i, 9999, "gold");
    g_z80.d = (uint8_t)(v / 1000 << 4 | v / 100 % 10); g_z80.e = (uint8_t)(v / 10 % 10 << 4 | v % 10);
    return 0;
}
/* [insn_hooks] $4B49 `call $2506`: DE = HP x 16 the hit costs */
int wb3_received(void)
{
    if (s_life_i) return 1;
    if (s_recv_i != 1) { unsigned v = (unsigned)scale((unsigned)(g_z80.d << 8 | g_z80.e), s_recv_i, 0xFFF0, "damage received"); g_z80.d = (uint8_t)(v >> 8); g_z80.e = (uint8_t)v; }
    return 0;
}
/* [insn_hooks] $6793 (enemies), $99CE (bosses): HL = the damage of your hit */
int wb3_dealt(void)
{
    if (s_dealt_i != 1) { unsigned v = (unsigned)scale((unsigned)(g_z80.h << 8 | g_z80.l), s_dealt_i, 0x7FFF, "damage dealt"); g_z80.h = (uint8_t)(v >> 8); g_z80.l = (uint8_t)v; }
    return 0;
}
/* [insn_hooks] $57EB: one special weapon less; $5A32: a boomerang is caught, one more; $4BB8: the medicine is used */
int wb3_weapon(void) { return s_weap_i; }
/* [insn_hooks] $34C7, $3AB3: carry = you cannot afford it; $373F, $38A1 `call $0BE7`: you pay */
int wb3_afford(void) { if (s_free_i) g_z80.f &= (uint8_t)~Z80_FLAG_C; return 0; }
int wb3_pay(void) { return s_free_i; }
/* [insn_hooks] $2B1A `call $3ED6`: after Game Over the special weapons are gone */
int wb3_keep(void) { return s_keep_i; }

/* [insn_hooks] $0FEE, $1004: the main program waits for the next picture. ($0FEE is its waiting loop: this runs many times.) */
int wb3_tick(void)
{
    static uint64_t last = UINT64_MAX;
    if (last == s_frame) return 0;
    last = s_frame;
    Z80State keep = g_z80;
    chip_switch();
    wb3_pass_tick();
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
    return 0;
}

void wb3_on_post_reset(void)
{
    qol_load(&s_qol);
    glue_set_export(!s_japan_i);                      /* before the boot code asks ($0237) */
    fm_set_attached(false);                           /* (chip_switch plugs it in: also with the Japanese title the option decides) */
    qol_on_ff();
    hud_set_title("WONDER BOY III - OPTIONS");
    qol_pages(&s_qol);                                /* (once) */
    hud_set_on_close(on_close);
    wb3_map_init();                                   /* MAP page (once) */
    hud_set_panel(wb3_map_panel);
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
    wb3_pass_init();
    wb3_pass_on();
    {   static const char *const order[] = { "MAP", "PASSWORDS", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "DISPLAY", "SOUND" };
        hud_set_page_order(order, (int)(sizeof order / sizeof order[0])); }
    hud_set_open_page(open_page);
}
void wb3_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    sound_frame();
    wb3_map_frame(frame);
    {   /* test: WB3_HUD_OPEN=<frame> opens the menu (window tests: SMS_WINDOW_SHOT + _EXIT; WB3_HUD_PAGE = the page) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("WB3_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
    {   /* test: WB3_SET=<frame>:fm=1,... changes an option at that frame (as the menu would) */
        for (const char *q = getenv("WB3_SET"); q && *q; ) {
            unsigned long at = strtoul(q, (char **)&q, 10); char key[32] = ""; int v = 0;
            if (*q == ':' && sscanf(q + 1, "%31[a-z_]=%d", key, &v) == 2 && at == frame && !strcmp(key, "fm")) s_fm_i = v != 0;
            q = strchr(q, ','); if (q) q++;
        } }
}
