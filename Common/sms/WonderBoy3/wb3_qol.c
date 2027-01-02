/*
 * wb3_qol.c - Wonder Boy III - The Dragon's Trap: options (menu: F1 / gamepad L1; wb3_qol.ini in the game folder or
 * $WB3_QOL_INI). Every option defaults to the original game.
 *
 *  MAP page    : wb3_map.c. PASSWORDS page: wb3_pass.c (with the option PASSWORD MEMORY).
 *  MULTIPLIERS page: GOLD (what enemies and chests give), DAMAGE DEALT / RECEIVED x0 ..
 *  HELPERS page: PASSWORD MEMORY.
 *  CHEATS page : INFINITE LIFE, INFINITE WEAPONS (fire balls, arrows ... and the medicine are not used up), INFINITE KEYS (locked doors open without one), INFINITE JUMPS (jump again
 *                in mid-air), FREE SHOPS (no gold, no charm points), KEEP WEAPONS (Game Over takes them away), NO WATER SLOWDOWN (in water and lava he moves as on land).
 *  FORMS page  : wb3_form.c: ALL FORMS (the rooms that change his form offer all six), CHANGE ANYWHERE (pad X / Y). A page of its own: CHEATS has its seven rows.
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
 *  - Gold: $2441 shows and adds DE (4 BCD digits), 999999 at most; $46E5 takes the text away. Shop: $34C4 compares (carry = too expensive), $373F pays; hospital $3AB0 / $38A1.
 *  - In water ($C241 bit 6) and lava (bit 5) he has half the acceleration, 3 instead of 4 pixels a step at most, half the speed at the start of a jump and
 *    a quarter of the gravity (so he jumps as high, but it takes twice as long). Seven places ask for it (wb3_water);
 *    Piranha-Man (form 3) swims and is not slow there.
 *  - CP (charm points: the armor's for his form + the charm stones) is compared in one place only: a shop shows what asks for more ($347E) as "?" and does not
 *    sell it (bit 7 of the thing's code in the list $D133). Equipping never asks for it.
 *  - The key: $CF49 bits 0-6 = how many he has (the game never gives him a second one). A locked door asks for it at $498D (exit types 11 and 12: every time) or $49BD (18-21: once,
 *    then its bit in $CF5C is set and it is a door like any other); $4C89 takes the key when the door opens.
 *  - $CF95 = the buttons newly pressed in this step of the game (bit 5 = jump), $D279 = the ones held. State ($C260) 3 = jumping or falling: $51FB, Mouse-Man $54CB; bit 7
 *    clear = a jump begins (speed, sound). In the air only Hawk-Man (form 5) and Piranha-Man in water react to the jump button: state 8.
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

extern int  wb3_form_all_i, wb3_form_any_i;           /* ALL FORMS, CHANGE ANYWHERE (wb3_form.c): 0 off, 1 on */
extern void wb3_form_init(void), wb3_form_frame(uint64_t frame);
extern int  wb3_pass_i;                               /* PASSWORD MEMORY (wb3_pass.c): 0 off, 1 on */
extern void wb3_pass_init(void), wb3_pass_on(void), wb3_pass_tick(void), wb3_pass_go(void), wb3_pass_frame(uint64_t frame);
extern int  wb3_map_reveal;                           /* MAP REVEAL (wb3_map.c): 0 what was seen, 1 the whole map */
extern void wb3_map_init(void), wb3_map_frame(uint64_t frame), wb3_map_hud_closed(void), wb3_map_panel(uint32_t *b, int w, int h), wb3_points(unsigned *out);
static int s_gold_i = 1, s_dealt_i = 1, s_recv_i = 1;                                /* multipliers x0 .. (= index) */
static int s_life_i, s_weap_i, s_jump_i, s_free_i, s_keep_i, s_water_i;              /* the cheats, 0 = off */
int wb3_key_i;                                        /* ... INFINITE KEYS (the side panel asks for it, too) */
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
static const char *const k_any[] = { "OFF (ORIGINAL)", "ON (X / Y)" };
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
/* the page CONTROLS: what X / Y do in this game (never an empty list: they would be buttons 1 / 2 then) */
static void on_keys(void)
{
    static const HudShortcut keys[] = { { "X / Y", "OTHER PASSWORD", "C / V" }, { "X / Y", "CHANGE FORM", "C / V" } };
    hud_set_shortcuts(keys, wb3_form_any_i ? 2 : 1);
}
/* the options: the F1 pages (Docs/notes/options-spec.md) and wb3_qol.ini (Common/sms/Shared/qol.h) */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "GOLD", qol_mult, 101, &s_gold_i, NULL, "Gold you find." },
      "gold_multiplier", QOL_INT(0, 100, 0), "gold you find x0 .. x100 (1 = original; 9999 at most at a time)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, 11, &s_dealt_i, NULL, "Damage you do." },
      "damage_dealt", QOL_INT(0, 10, 0), "damage you do x0 .. x10 (1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, 11, &s_recv_i, NULL, "Damage you take." },
      "damage_received", QOL_INT(0, 10, 0), "damage you take x0 .. x10 (1 = original)", 0 },
    { "HELPERS", { "PASSWORD MEMORY", k_onoff, 2, &wb3_pass_i, wb3_pass_on, "The page PASSWORDS keeps them and starts the game with any of them. CONTINUE has the last one filled in." },
      "password_memory", QOL_BOOL, "1 = passwords are kept, the menu has a page for them and CONTINUE has the last one filled in", 0 },
    { "CHEATS", { "INFINITE LIFE", k_onoff, 2, &s_life_i, NULL, "Hits cost no hearts." },
      "infinite_life", QOL_BOOL, "1 = hits cost no hearts", 0 },
    { "CHEATS", { "INFINITE WEAPONS", k_onoff, 2, &s_weap_i, NULL, "Special weapons and medicine are not used up." },
      "infinite_weapons", QOL_BOOL, "1 = special weapons and medicine are not used up", 0 },
    { "CHEATS", { "INFINITE KEYS", k_onoff, 2, &wb3_key_i, NULL, "Locked doors open without a key, and a key is not used up. (A few doors want 99 charm stones instead.)" },
      "infinite_keys", QOL_BOOL, "1 = locked doors open without a key, and a key is not used up", 0 },
    { "CHEATS", { "INFINITE JUMPS", k_onoff, 2, &s_jump_i, NULL, "Jump again in mid-air, as often as you like. (Hawk-Man flies anyway.)" },
      "infinite_jumps", QOL_BOOL, "1 = you can jump again in mid-air, as often as you like (Hawk-Man flies anyway)", 0 },
    { "CHEATS", { "FREE SHOPS", k_onoff, 2, &s_free_i, NULL, "Shops sell you everything: you need no gold and no charm points (CP), and pay nothing." },
      "free_shops", QOL_BOOL, "1 = no gold and no charm points (CP) are needed and nothing is paid (shops, hospital)", 0 },
    { "CHEATS", { "KEEP WEAPONS", k_onoff, 2, &s_keep_i, NULL, "Game Over does not take your special weapons." },
      "keep_weapons", QOL_BOOL, "1 = Game Over does not take the special weapons away", 0 },
    { "CHEATS", { "NO WATER SLOWDOWN", k_onoff, 2, &s_water_i, NULL, "You walk and jump in water and lava as fast as on land." },
      "no_water_slowdown", QOL_BOOL, "1 = you walk and jump in water and lava as fast as on land", 0 },
    { "FORMS", { "ALL FORMS", k_onoff, 2, &wb3_form_all_i, NULL, "The rooms that change your form offer all six, also Hu-Man and those you do not have yet." },
      "all_forms", QOL_BOOL, "1 = the rooms that change your form offer all six, also Hu-Man and those you do not have yet", 0 },
    { "FORMS", { "CHANGE ANYWHERE", k_any, 2, &wb3_form_any_i, on_keys, "X / Y (keys C / V) = previous / next form, wherever you are. With ALL FORMS off: only those you have so far." },
      "change_anywhere", QOL_BOOL, "1 = pad X / Y (keys C / V) change your form wherever you are (all_forms = 1: all six, else those you have so far)", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "Your values, what you wear and the map. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: your values, what you wear, the map (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &wb3_map_reveal, NULL, "What you have seen, or the whole map: dark or yellow = not been there yet." },
      "map_reveal", QOL_BOOL, "MAP page and side panel: 0 = what you have seen, 1 = the whole map (dark or yellow = not been there yet)", QO_PLUS },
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
/* [insn_hooks] $2441: DE = the gold found, 4 BCD digits (the game itself gives 99 at most at a time) */
static bool s_four;                                   /* the header says "GET 6400 GOLD" */
int wb3_gold(void)
{
    if (s_gold_i == 1) return 0;
    unsigned v = (g_z80.d >> 4) * 1000u + (g_z80.d & 15) * 100u + (g_z80.e >> 4) * 10u + (g_z80.e & 15);
    v = (unsigned)scale(v, s_gold_i, 9999, "gold");
    g_z80.d = (uint8_t)(v / 1000 << 4 | v / 100 % 10); g_z80.e = (uint8_t)(v / 10 % 10 << 4 | v % 10);
    s_four |= v >= 1000;
    return 0;
}
/* [insn_hooks] $46E5: this text is taken away again. Its four digits begin in column 23 of the header's second line, but the game clears from column 24 on: the first
   digit would stay there alone */
int wb3_gold_gone(void)
{
    if (!s_four) return 0;
    s_four = false;
    sms_io_out(0xBF, 0x6E); sms_io_out(0xBF, 0x78); sms_io_out(0xBE, ' '); sms_io_out(0xBE, 0x19);      /* ($19 = the header's letters) */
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
/* [insn_hooks] $347F: a shop's thing, carry = it asks for more CP than you have: "?", not for sale */
int wb3_charm(void) { if (s_free_i) g_z80.f &= (uint8_t)~Z80_FLAG_C; return 0; }
/* [insn_hooks] $498D, $49BD `ret z`: a locked door, Z = he has no key; $4C89: the key is used up */
int wb3_key(void) { if (wb3_key_i) g_z80.f &= (uint8_t)~Z80_FLAG_Z; return 0; }
int wb3_key_used(void) { return wb3_key_i; }
/* [insn_hooks] $2B1A `call $3ED6`: after Game Over the special weapons are gone */
int wb3_keep(void) { return s_keep_i; }

/* [insn_hooks] his moves ask whether he is in water or lava: $19EC falling, $1A4F walking, $1ABF coming to a stop, $5216 a jump, $54E7 Mouse-Man's jump off a wall,
   $573C a spring; $19CA = he comes up out of it, twice as fast (with the full speed of a jump that would be far too high). Yes = go on as on land */
int wb3_water(void) { return s_water_i && sms_read8(0xC24F) != 3 && sms_read8(0xCF87); }      /* (the demo plays as it was recorded) */
/* [insn_hooks] $5292, $557B (Mouse-Man): he is in the air, and the jump button does nothing there. Yes = go on where one jump follows the other on the ground (state 3 anew) */
int wb3_air_jump(void)
{
    uint8_t form = sms_read8(0xC24F);
    return s_jump_i && (sms_read8(0xCF95) & 0x20) && form != 5 && !(form == 3 && (sms_read8(0xC241) & 0x60)) && sms_read8(0xCF87);
}

/* [insn_hooks] $0FF9: the third place where it waits. Only for what must work everywhere: the pause of a dragon fight passes none of the other two */
int wb3_wait(void) { wb3_pass_go(); return 0; }
/* [insn_hooks] $0FEE, $1004: the main program waits for the next picture. ($0FEE is its waiting loop: this runs many times.) */
int wb3_tick(void)
{
    static uint64_t last = UINT64_MAX;
    wb3_pass_go();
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
    wb3_form_init();
    on_keys();
    {   static const char *const order[] = { "MAP", "PASSWORDS", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "FORMS", "DISPLAY", "SOUND" };
        hud_set_page_order(order, (int)(sizeof order / sizeof order[0])); }
    hud_set_open_page(open_page);
}
void wb3_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    sound_frame();
    wb3_form_frame(frame);
    wb3_pass_frame(frame);
    wb3_map_frame(frame);
    {   /* test: WB3_HUD_OPEN=<frame> opens the menu (window tests: SMS_WINDOW_SHOT + _EXIT; WB3_HUD_PAGE = the page) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("WB3_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
    {   /* test: WB3_POS=1 writes every frame where the hero is, his speed (both x, y), $C241 (bit 6 water, 5 lava), state, form, HP x 16; AP DP CP: the game's, the panel's; the room's list of exits; how Mouse-Man hangs */
        static int on = -1; if (on < 0) on = getenv("WB3_POS") != NULL;
        unsigned p[3]; char t[160]; if (on) { wb3_points(p); snprintf(t, sizeof t, "[wb3_pos] %llu %d %d %d %d %02X %02X %d %d %d %d %d %u %u %u %u %d\n", (unsigned long long)frame, sms_read16(0xC243), (int16_t)sms_read16(0xC246), (int16_t)sms_read16(0xC248),
                        (int16_t)sms_read16(0xC24A), sms_read8(0xC241), sms_read8(0xC260), sms_read8(0xC24F), sms_read16(0xCF52), sms_read8(0xC258), sms_read8(0xC259), sms_read8(0xC25A), p[0], p[1], p[2], sms_read16(0xCF5E), sms_read8(0xC271)); fputs(t, stderr); } }      /* (in one piece: many times as fast) */
    {   /* test: WB3_SET=<frame>:fm=1,... changes an option at that frame (as the menu would) */
        for (const char *q = getenv("WB3_SET"); q && *q; ) {
            unsigned long at = strtoul(q, (char **)&q, 10); char key[32] = ""; int v = 0;
            if (*q == ':' && sscanf(q + 1, "%31[a-z_]=%d", key, &v) == 2 && at == frame && !strcmp(key, "fm")) s_fm_i = v != 0;
            q = strchr(q, ','); if (q) q++;
        } }
}
