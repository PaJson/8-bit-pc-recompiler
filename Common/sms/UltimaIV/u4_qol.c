/*
 * u4_qol.c - Ultima IV options (menu: F1 / gamepad L1; u4_qol.ini in the game folder or $U4_QOL_INI). Every option
 * defaults to the original game.
 *
 *  MAP / NOTEBOOK pages: u4_map.c, u4_notes.c. SPELLS / MOONGATES / VIRTUES pages: u4_book.c.
 *  MULTIPLIERS page: EXPERIENCE (for kills), GOLD (from chests), DAMAGE DEALT / RECEIVED x0 .., BATTLES (how often monsters
 *                appear in the world and in dungeons: none, half, normal, double).
 *  TRAVEL page : WALK SPEED x1 / x2 / x4: a step takes 10 frames because the game needs that long to draw the field; more
 *                processor time per frame while a direction is held (glue_extra_cpu_time) makes it shorter.
 *  CHEATS page : INFINITE LIFE, INFINITE MAGIC (spells cost no points), FREE SHOPS (nothing is paid; gold is not needed).
 *  HELPERS page: AUTO BATTLE (u4_auto.c): PAUSE in a battle lets the party fight by itself.
 *  DISPLAY page: SIDE PANEL (u4_map.c), FAST FORWARD (speed while TAB / pad R2 is held), MAP REVEAL (the explored part or the whole map),
 *                VIRTUES PAGE (lists the page VIRTUES; the original keeps the party's progress secret).
 *  SOUND page  : MUSIC / SOUND EFFECTS volume (host mixing only), SOUND CHIP PSG (original: Western consoles have no
 *                FM unit, and the game was only sold in Europe and Brazil) / FM (the ROM holds a second version of
 *                all its music for the FM unit).
 *  SOUND TEST page: opens the game's own hidden sound test (it also comes up when the hero is named SOUND), from the
 *                title screens only: it replaces what is running.
 *
 * ROM facts (found in the ROM, details in Docs/notes/ultima-iv.md):
 *  - Main loop $0CD2: `ld sp,$DFF0`, frame counter, pad, then the state $C600 (or its tasks). $0CD5 is passed once per
 *    game frame with nothing on the stack: the place for our work that calls game routines.
 *  - Sound chip: the boot code ($0110) looks for the unit through port $F2 and keeps the result in $C002; $05C7
 *    starts the driver (bank 31) for the chip in $C002, all channels off, and forgets the song ($C0B8 = $FF);
 *    $0621 plays song A unless it is the one in $C0B8. Each song has a PSG and an FM version ($8BA0).
 *  - Title screens = states 1-8 of $C600 (bit 7 = the state's tasks run); 9 = the sound test, which ends in the title.
 *  - Driver: 8 channel records of 40 bytes at $DD5D: +0 = playing, +6 = output (PSG channel, or FM channel when
 *    $DD58 bit 7), +$14 = the sound that owns it: 1-9 songs, $0A and up effects.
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

extern int u4_map_reveal;                             /* MAP REVEAL (u4_map.c): 0 explored, 1 whole map */
extern void u4_map_init(void), u4_map_frame(uint64_t frame), u4_map_hud_closed(void), u4_map_panel(uint32_t *b, int w, int h);
extern void u4_notes_init(void), u4_notes_hud_closed(void);
extern void u4_book_init(void), u4_book_frame(void);
extern int u4_auto_i;                                 /* AUTO BATTLE (u4_auto.c): 0 OFF, 1 FIGHT ALL, 2 SPARE HARMLESS */
extern void u4_auto_reset(void), u4_auto_frame(void), u4_auto_overlay(uint32_t *fb, int w, int h);
static int s_fm_i;                                    /* SOUND CHIP: 0 PSG (original), 1 FM */
static uint64_t s_frame;
static int s_exp_i = 1, s_gold_i = 1, s_dealt_i = 1, s_recv_i = 1;                  /* multipliers x0 .. (= index) */
static int s_bat_i = 2, s_walk_i;                     /* BATTLES (k_battles), WALK SPEED: 0 x1, 1 x2, 2 x4 */
static int s_life_i, s_magic_i, s_free_i;             /* the cheats, 0 = off */
static int s_panel_i;                                 /* SIDE PANEL: 0 off, 1 on */
static int s_virtues_i;                               /* VIRTUES PAGE: 0 not listed, 1 listed */
static bool s_want_test;                              /* SOUND TEST chosen, done at the next main loop */
static bool ulog(void) { static int on = -1; if (on < 0) on = getenv("U4_LOG") != NULL; return on; }

/* every frame the outputs a playing effect uses get the effect volume, all others the music volume */
static void sound_frame(void)
{
    unsigned psg = 0, fm = 0;
    bool on_fm = (sms_read8(0xDD58) & 0x80) != 0;
    for (int k = 0; k < 8; k++) {
        uint16_t a = (uint16_t)(0xDD5D + 40 * k);
        if (!sms_read8(a) || sms_read8((uint16_t)(a + 0x14)) < 0x0A) continue;
        unsigned ch = sms_read8((uint16_t)(a + 6));
        if (on_fm) { if (ch < 9) fm |= 1u << ch; }
        else psg |= 1u << (ch & 3);
    }
    qol_psg_gains(psg);
    qol_fm_gains(fm);
}
static void on_volume_changed(void) { sound_frame(); }
static int open_page(void)
{
    const char *t = getenv("U4_HUD_PAGE");                /* test: the page the menu opens on */
    return hud_page_index(t ? t : "MAP");
}

static const char *const k_chip[] = { "PSG (ORIGINAL)", "FM" };
static const char *const k_reveal[] = { "EXPLORED PART", "WHOLE MAP" };
static const char *const k_battles[] = { "NONE", "HALF", "NORMAL (ORIGINAL)", "DOUBLE" };
static const double v_battles[] = { 0, 50, 100, 200 };
static const char *const k_walk[] = { "X1 (ORIGINAL)", "X2", "X4" };
static const double v_walk[] = { 1, 2, 4 };
static const char *const k_onoff[] = { "OFF (ORIGINAL)", "ON" };
static const char *const k_auto[] = { "OFF (ORIGINAL)", "FIGHT ALL", "SPARE HARMLESS" };
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
static void on_virtues(void) { hud_show_page("VIRTUES", s_virtues_i != 0); }
/* the options: the F1 pages (Docs/notes/options-spec.md) and u4_qol.ini (Common/sms/Shared/qol.h) */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "EXPERIENCE", qol_mult, 101, &s_exp_i, NULL, "Experience for a killed enemy." },
      "exp_multiplier", QOL_INT(0, 100, 0), "experience for a killed enemy x0 .. x100 (1 = original)", 0 },
    { "MULTIPLIERS", { "GOLD", qol_mult, 101, &s_gold_i, NULL, "Gold found in chests." },
      "gold_multiplier", QOL_INT(0, 100, 0), "gold from chests x0 .. x100 (1 = original; the game keeps 9999 at most)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, 11, &s_dealt_i, NULL, "Damage your party does." },
      "damage_dealt", QOL_INT(0, 10, 0), "damage your party does x0 .. x10 (1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, 11, &s_recv_i, NULL, "Damage your party takes in battles." },
      "damage_received", QOL_INT(0, 10, 0), "damage your party takes in battles x0 .. x10 (1 = original)", 0 },
    { "MULTIPLIERS", { "BATTLES", k_battles, 4, &s_bat_i, NULL, "How often new monsters appear in the world and in dungeons." },
      "battles", QOL_NEAR(v_battles, 0, 2, 0), "how often new monsters appear in percent: 0, 50, 100 (original) or 200", 0 },
    { "TRAVEL", { "WALK SPEED", k_walk, 3, &s_walk_i, NULL, "Faster walking, riding and sailing." },
      "walk_speed", QOL_NEAR(v_walk, 1, 0, 0), "walking speed: 1 (original), 2 or 4", 0 },
    { "HELPERS", { "AUTO BATTLE", k_auto, 3, &u4_auto_i, NULL, "PAUSE in a battle starts it. SPARE: leaves creatures that are not evil in peace." },
      "auto_battle", QOL_INT(0, 2, 0), "0 = off (original), 1 = fight all, 2 = spare the harmless; PAUSE in a battle starts it, button 1 / 2 takes over", 0 },
    { "CHEATS", { "INFINITE LIFE", k_onoff, 2, &s_life_i, NULL, "Nobody in the party loses hit points." },
      "infinite_life", QOL_BOOL, "1 = nobody in the party loses hit points", 0 },
    { "CHEATS", { "INFINITE MAGIC", k_onoff, 2, &s_magic_i, NULL, "Spells cost no magic points." },
      "infinite_magic", QOL_BOOL, "1 = spells cost no magic points", 0 },
    { "CHEATS", { "FREE SHOPS", k_onoff, 2, &s_free_i, NULL, "You need no gold and pay nothing." },
      "free_shops", QOL_BOOL, "1 = no gold is needed and none is paid (shops, healers, inns ...)", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "The party, the map around it and Britannia. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: the party, the map around it, Britannia (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &u4_map_reveal, NULL, "The explored part or the whole map. A map also opens whole once everything that can be seen there was seen." },
      "map_reveal", QOL_BOOL, "MAP page: 0 = the explored part, 1 = the whole map", QO_PLUS },
    { "DISPLAY", { "VIRTUES PAGE", k_onoff, 2, &s_virtues_i, on_virtues, "A page with your progress in the eight virtues. The game keeps it secret." },
      "virtues_page", QOL_BOOL, "1 = the menu has a page with the party's progress in the eight virtues (the game keeps it secret)", QO_PLUS },
    { "SOUND", { "MUSIC", qol_pct, 101, &qol_music_i, on_volume_changed, "Volume of the music." },
      "music_volume", QOL_INT(0, 100, 0), "music volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND EFFECTS", qol_pct, 101, &qol_sfx_i, on_volume_changed, "Volume of the sound effects." },
      "sfx_volume", QOL_INT(0, 100, 0), "sound effects volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND CHIP", k_chip, 2, &s_fm_i, NULL, "FM plays the game's own music for the FM sound unit." },   /* switched in u4_main_tick */
      "fm_sound", QOL_BOOL, "sound chip: 0 = PSG (original: Western consoles have no FM unit), 1 = FM (the game's own FM music)", QO_PLUS },
};
static QolGame s_qol = {
    .ini = "u4_qol.ini", .ini_env = "U4_QOL_INI", .first_page = "TRAVEL", .opts = k_opts, .nopts = QOL_COUNT(k_opts),
    .title = "Ultima IV options (also in game: F1 / gamepad L1).",
};
static void on_panel_toggled(bool on) { s_panel_i = on; qol_save(&s_qol); }   /* F2 / pad R1 */
static void on_close(void) { qol_save(&s_qol); u4_map_hud_closed(); u4_notes_hud_closed(); }

static void call_game(uint16_t addr)          /* run a game routine from a hook (its RET pops the dummy) */
{
    g_z80.sp = (uint16_t)(g_z80.sp - 2); sms_write16(g_z80.sp, 0x0000);
    call_by_address(addr);
}
/* SOUND CHIP changed in the menu: what the boot code does for the other chip, then the playing song again */
static void chip_switch(void)
{
    bool want = s_fm_i != 0;
    if (want == (sms_read8(0xC002) != 0) && fm_attached() == want) return;
    uint8_t song = sms_read8(0xC0B8);
    fm_set_attached(want);
    sms_write8(0xC002, want ? 1 : 0);
    sms_io_out(0xF2, want ? 1 : 0);
    call_game(0x05C7);
    if (song != 0xFF) { g_z80.a = song; call_game(0x0621); }
    if (ulog()) fprintf(stderr, "[u4] %llu sound chip -> %s, song %02X again\n", (unsigned long long)s_frame, want ? "FM" : "PSG", song);
}

/* ---- the common options ---- */
static unsigned hl(void) { return (unsigned)g_z80.h << 8 | g_z80.l; }
static void set_hl(unsigned v) { g_z80.h = (uint8_t)(v >> 8); g_z80.l = (uint8_t)v; }
static int scale_hl(int mult, const char *what)
{
    if (mult == 1) return 0;
    unsigned v = hl() * (unsigned)mult; if (v > 9999) v = 9999;                     /* (the game's own limit) */
    if (ulog()) fprintf(stderr, "[u4] %llu %s %u x%d -> %u\n", (unsigned long long)s_frame, what, hl(), mult, v);
    set_hl(v);
    return 0;
}
/* [insn_hooks] $3A08: hero B killed an enemy, HL = the experience ($3A0B prints it, too) */
int u4_exp(void) { return scale_hl(s_exp_i, "experience"); }
/* [insn_hooks] $59F1: HL = the gold in a chest */
int u4_gold(void) { return scale_hl(s_gold_i, "gold"); }
/* [insn_hooks] bank 3 $A845: an enemy hits hero C, HL = the damage */
int u4_received(void) { return scale_hl(s_recv_i, "damage received"); }
/* [insn_hooks] $39B5: an enemy is hit, A = the damage (blow, missile, spell) */
int u4_dealt(void)
{
    if (s_dealt_i == 1) return 0;
    unsigned v = g_z80.a * (unsigned)s_dealt_i; if (v > 255) v = 255;
    if (ulog()) fprintf(stderr, "[u4] %llu damage dealt %u x%d -> %u\n", (unsigned long long)s_frame, g_z80.a, s_dealt_i, v);
    g_z80.a = (uint8_t)v;
    return 0;
}
/* [insn_hooks] $467F: hero C loses HL hit points (battles, fields, poison, hunger) */
int u4_hp_loss(void) { if (s_life_i) set_hl(0); return 0; }
/* [insn_hooks] $6311: the points of a spell are taken off */
int u4_magic(void) { return s_magic_i; }
/* [insn_hooks] $4439: can HL gold be paid (no carry)? $4423: it is paid. The weapon and the armour shop take the price of B
   pieces off HL = the gold themselves (bank 2 $9941, $9C47; on at $994A / $9C50, which store HL) */
int u4_price(void) { if (s_free_i) g_z80.f &= (uint8_t)~Z80_FLAG_C; return s_free_i; }
int u4_pay(void) { return s_free_i; }
/* [insn_hooks] bank 2 $B4DE `call $BB17` / $6AF6 `call $6CB9`: maybe new monsters near the party, once a turn. In the world one
   turn in 16 fills every free one of the four places at $C651, so there are nearly always four around: a smaller chance changes
   little. HALF fills only two of the places, two turns out of three, DOUBLE rolls once more (0.9 / 1.7 / 3.2 battles in 100 moves, counted
   on 24 long walks). In a dungeon there
   is only one place: HALF = every second turn. */
int u4_spawn(void)
{
    if (s_bat_i == 2) return 0;
    if (s_bat_i == 3) { call_game(0xBB17); return 0; }
    static unsigned turn;
    if (s_bat_i == 1 && ++turn % 3) {
        bool empty[4] = { false };
        for (int k = 2; k < 4; k++) if (!sms_read8((uint16_t)(0xC651 + 8 * k + 3))) { empty[k] = true; sms_write8((uint16_t)(0xC651 + 8 * k + 3), 1); }
        call_game(0xBB17);                            /* (they look taken while it runs) */
        for (int k = 2; k < 4; k++) if (empty[k]) sms_write8((uint16_t)(0xC651 + 8 * k + 3), 0);
    }
    return 1;
}
int u4_spawn_deep(void)
{
    static bool odd;
    if (s_bat_i == 3) call_game(0x6CB9);
    return s_bat_i == 0 || (s_bat_i == 1 && (odd = !odd));
}
/* WALK SPEED, while a direction is held in the world, a place, a dungeon. A step takes 6 frames: most of it draws the field, once
   the text window waits for the next picture before it scrolls ("West", a new line), once the walking loop itself pauses.
   X2 = one more frame of processor time in every frame, no wait before scrolling: 2.0 to 2.3 times the steps (measured in the
   world, the castle, a dungeon). X4 = three more and every second pause skipped: 3.9 to 4.6 times.
   Only that one wait: the general one ($041C) cannot be skipped, the interrupt sends the picture's data only while the program
   is in it, and $04A1 waits for that (a dungeon hung). */
static bool fast_walk(void)
{
    unsigned st = sms_read8(0xC600);
    return s_walk_i && st >= 0x91 && st <= 0x93 && (sms_read8(0xC0AF) & 0x0F);
}
static void walk_frame(void) { if (fast_walk()) glue_extra_cpu_time((s_walk_i == 1 ? 1u : 3u) * 228 * 262); }
/* [insn_hooks] $54E0 `call $041C`: the text window is full, a wait before it scrolls */
int u4_scroll(void) { return fast_walk(); }
/* [insn_hooks] bank 2 $ACBA, $AF88, $6A12 `call $0B19`: the walking loop pauses until the next picture, once a step */
int u4_step(void)
{
    static unsigned n;
    return fast_walk() && s_walk_i == 2 && (++n & 1);
}

/* the SOUND TEST page: confirm opens the game's own screen, on the title screens */
static bool at_title(void) { unsigned st = sms_read8(0xC600) & 0x7F; return st >= 1 && st <= 8; }
static void test_draw(uint32_t *fb, int w, int h, int x0, int y0, int x1, int y1)
{
    static const char *const t[] = { "The game has a hidden sound test: all its", "songs and sound effects on one screen." };
    for (int i = 0; i < 2; i++) hud_text(fb, w, h, x0 + 4, y0 + 2 + 11 * i, t[i], 0xFFC8D0DCu);
    hud_text(fb, w, h, x0 + 4, y0 + 34, at_title() ? "A  OPEN IT" : "Open this page on the title screen.", at_title() ? 0xFFFFE040u : 0xFF8C96AAu);
}
static void test_key(int key)
{
    if (key != HUD_KEY_SELECT || !at_title()) return;
    s_want_test = true;
    hud_key(HUD_KEY_CLOSE);
}

/* [insn_hooks] $0CD5: the main loop, once per game frame, the stack empty */
int u4_main_tick(void)
{
    if (s_want_test) {
        if (at_title()) sms_write8(0xC600, 9);
        s_want_test = false;
    }
    Z80State keep = g_z80;
    chip_switch();
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
    return 0;
}

void u4_on_post_reset(void)
{
    s_want_test = false;
    u4_auto_reset();
    qol_load(&s_qol);
    fm_set_attached(s_fm_i);                          /* before the boot code looks for the unit */
    qol_on_ff();
    hud_set_title("ULTIMA IV - OPTIONS");
    qol_pages(&s_qol);                                /* (once) */
    hud_set_on_close(on_close);
    u4_map_init();                                    /* MAP, NOTEBOOK, SPELLS, MOONGATES, VIRTUES pages (once) */
    u4_notes_init();
    u4_book_init();
    on_virtues();
    {   static bool once;
        if (!once) { once = true; hud_add_page("SOUND TEST", test_draw, test_key); } }
    {   static const char *const order[] = { "MAP", "NOTEBOOK", "SPELLS", "MOONGATES", "VIRTUES", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "DISPLAY", "SOUND", "SOUND TEST" };
        hud_set_page_order(order, (int)(sizeof order / sizeof order[0])); }
    hud_set_overlay(u4_auto_overlay);
    hud_set_panel(u4_map_panel);
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
    hud_set_open_page(open_page);
}
void u4_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    u4_map_frame(frame);
    u4_book_frame();
    u4_auto_frame();
    walk_frame();
    {   /* test: U4_HUD_OPEN=<frame> opens the menu (window tests: SMS_WINDOW_SHOT + _EXIT; U4_HUD_PAGE = the page) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("U4_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
    {   /* test: U4_SET=<frame>:<key>=<value>,... changes an option at that frame (as the menu would) */
        const char *e = getenv("U4_SET");
        for (const char *q = e; q && *q; ) {
            unsigned long at = strtoul(q, (char **)&q, 10); char key[32] = ""; int v = 0;
            if (*q == ':' && sscanf(q + 1, "%31[a-z_]=%d", key, &v) == 2 && at == frame) {
                if (!strcmp(key, "fm")) s_fm_i = v != 0;
                else if (!strcmp(key, "auto")) u4_auto_i = v;
                else if (!strcmp(key, "walk")) s_walk_i = v;
            }
            q = strchr(q, ','); if (q) q++;
        } }
    sound_frame();
}
