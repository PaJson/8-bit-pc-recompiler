/*
 * ml_qol.c - Wonder Boy in Monster Land: options (menu: F1 / gamepad L1; ml_qol.ini in the game folder or $ML_QOL_INI).
 * Every option defaults to the original game.
 *
 *  MAP page    : ml_map.c. CONTINUE page: ml_cont.c (with the option CONTINUE).
 *  MULTIPLIERS page: GOLD (what you find), DAMAGE DEALT / RECEIVED x0 ..
 *  HELPERS page: CONTINUE.
 *  CHEATS page : INFINITE LIFE, INFINITE TIME (the hourglass), INFINITE MAGIC, INFINITE ITEMS (gauntlet, helmet, wing boots and
 *                medicine are not used up), INFINITE KEYS (a round's gate opens without its key), INFINITE JUMPS (jump again in mid-air), FREE SHOPS.
 *  DISPLAY page: SIDE PANEL (ml_map.c), FAST FORWARD (speed while TAB / pad R2 is held), MAP REVEAL (what you have seen or the whole map), LANGUAGE (the game has its Japanese texts, too, and shows them on a
 *                console sold in Japan; asked for at power-on, so it changes with the next start).
 *  SOUND page  : MUSIC / SOUND EFFECTS volume (host mixing only), SOUND CHIP PSG (original: no console sold outside Japan has the FM
 *                unit) / FM (the game looks for the unit on every console and plays all its sounds on it).
 *
 * ROM facts (found in the ROM 2026-12-26, details in Docs/notes/monster-land.md):
 *  - Life $C0BC (4 a heart), most hearts $C0BD; $3891 adds A (signed) to it, the only place that takes any. $0C83 = a hit (A = - the
 *    damage, after armor, shield and helmet), $17F2 = he fell into fire or water. Hourglass: $39FA counts $C19B down (768 steps a
 *    quarter, the fourth costs a heart).
 *  - Gold $C0B9 (4 BCD digits): $0A5F adds entry C of the table $9A2E (bank 6), 9980 = 20 less; a first digit 9 is taken for "less than
 *    nothing" and gives 0, so 8999 is the most. Paid at $3056 (shop), $2DAF / $2E35 (tavern), $338E (hospital); compared at $3045,
 *    $2CEB, $2E1D, $3294 (carry = too expensive).
 *  - Your hit: C at $0C37, the enemy's hit points iy+$37. Magic: pairs kind, count at $CF00, one less at $4AB0. Gauntlet $C1A3 / $C1A4,
 *    helmet $C1A5 / $C1A6, wing boots $C1A7 / $C1A8, medicine $C1AB: used up at $0D91, $0DC8, $187F, $38DA.
 *  - The round's key $C1BF: a gate (door type $FF) asks for it at $2348 and takes it. The gate of area $0E has no key in the game (it lies in $0F, the way leads on to the same
 *    gate in $10): ROUND CLEAR would add 1 to the area and go to $0F, so ml_gate puts him to $10 first, as the game does itself for its gates in the areas 9 and $16 ($2353).
 *  - The hero's state $C401: 1 / 2 stands or walks (odd = to the left), 3 / 4 strikes, 5 / 6 jumps, 7 / 8 falls off an edge; $C402 0 = the state begins. Speed up / down $C410 (word),
 *    $C422 = 1 a jump, $C429 = 1 a fall. The jump button ($C098 bit 5 = just pressed) is asked for on the ground only ($1861). y ($C407) = the line under his feet, he is 24 dots
 *    tall. What is solid he passes from below, walls count only at his feet; the game reads it from the picture itself ($0DFD: bit 5 of the name table's second byte).
 *  - Sound driver (bank 10): $96CC = all off, $DE04 = play this ($81-$90 songs, $91-$B8 effects), $DE00 = FM. Tracks of 32 bytes, bit 7 of
 *    the first byte = playing, second byte = the output: music from $DE4D (PSG, 4) or $DE0D (FM, 6), effects $DECD, $DEED, $DF0D.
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
#include "video/sms_vdp.h"
#include "glue.h"
#include "../Shared/qol.h"

extern int  ml_cont_i;                                /* CONTINUE (ml_cont.c): 0 off, 1 on */
extern void ml_cont_init(void), ml_cont_on(void), ml_cont_tick(void), ml_cont_frame(uint64_t frame);
extern int  ml_map_reveal;                            /* MAP REVEAL (ml_map.c): 0 what was seen, 1 the whole map */
extern void ml_map_init(void), ml_map_frame(uint64_t frame), ml_map_hud_closed(void), ml_map_panel(uint32_t *b, int w, int h);
extern bool ml_map_way_up(void);                      /* there is a way out at the top, right above him */
enum { GOLD = 0xC0B9, GOLD_MOST = 8999, FM = 0xDE00, PLAY = 0xDE04, ALL_OFF = 0x96CC };
static int s_gold_i = 1, s_dealt_i = 1, s_recv_i = 1;                                /* multipliers x0 .. (= index) */
static int s_life_i, s_time_i, s_magic_i, s_item_i, s_jump_i, s_free_i;              /* the cheats, 0 = off */
int ml_key_i;                                         /* ... INFINITE KEYS (the side panel asks for it, too) */
static int s_japan_i;                                 /* LANGUAGE: 0 English, 1 Japanese */
static int s_fm_i;                                    /* SOUND CHIP: 0 PSG (original), 1 FM */
static int s_panel_i;                                 /* SIDE PANEL: 0 off, 1 on */
static uint8_t  s_song;                               /* the last song started ($81-$90) */
static uint64_t s_frame;
static bool mlog(void) { static int on = -1; if (on < 0) on = getenv("ML_LOG") != NULL; return on; }

/* every frame the outputs a playing effect uses get the effect volume, all others the music volume */
static void sound_frame(void)
{
    bool fm = sms_read8(FM) != 0;
    unsigned psg = 0, opll = 0;
    for (uint16_t t = 0xDECD; t <= 0xDF0D; t = (uint16_t)(t + 0x20)) {
        if (!(sms_read8(t) & 0x80)) continue;
        uint8_t o = sms_read8((uint16_t)(t + 1));     /* $80 / $A0 / $C0 / $E0 (noise) or $10 + FM channel */
        if (o & 0x80) psg |= (o >> 5 & 3) == 3 ? 0xCu : 1u << (o >> 5 & 3);          /* the noise takes its pitch from output 2 */
        else if (fm) opll |= 1u << (o & 15);
    }
    qol_psg_gains(psg);
    qol_fm_gains(opll);
}
static void on_volume_changed(void) { sound_frame(); }
static int open_page(void)
{
    const char *t = getenv("ML_HUD_PAGE");                /* test: the page the menu opens on */
    return hud_page_index(t ? t : "MAP");
}

static const char *const k_onoff[] = { "OFF (ORIGINAL)", "ON" };
static const char *const k_chip[] = { "PSG (ORIGINAL)", "FM" };
static const char *const k_lang[] = { "ENGLISH", "JAPANESE" };
static const char *const k_reveal[] = { "WHAT YOU SAW", "WHOLE MAP" };
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
/* the options: the F1 pages (Docs/notes/options-spec.md) and ml_qol.ini (Common/sms/Shared/qol.h) */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "GOLD", qol_mult, 101, &s_gold_i, NULL, "Gold you find." },
      "gold_multiplier", QOL_INT(0, 100, 0), "gold you find x0 .. x100 (1 = original; 8999 at most)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, 11, &s_dealt_i, NULL, "Damage you do." },
      "damage_dealt", QOL_INT(0, 10, 0), "damage you do x0 .. x10 (1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, 11, &s_recv_i, NULL, "Damage you take." },
      "damage_received", QOL_INT(0, 10, 0), "damage you take x0 .. x10 (1 = original)", 0 },
    { "HELPERS", { "CONTINUE", k_onoff, 2, &ml_cont_i, ml_cont_on, "After Game Over you go on where the last area began. A page keeps your rounds." },
      "continue", QOL_BOOL, "1 = after Game Over you go on where the last area began, and the menu's page CONTINUE keeps every round you reached", 0 },
    { "CHEATS", { "INFINITE LIFE", k_onoff, 2, &s_life_i, NULL, "Nothing costs hearts." },
      "infinite_life", QOL_BOOL, "1 = nothing costs hearts", 0 },
    { "CHEATS", { "INFINITE TIME", k_onoff, 2, &s_time_i, NULL, "The hourglass stands still." },
      "infinite_time", QOL_BOOL, "1 = the hourglass stands still", 0 },
    { "CHEATS", { "INFINITE MAGIC", k_onoff, 2, &s_magic_i, NULL, "Magic is not used up." },
      "infinite_magic", QOL_BOOL, "1 = magic is not used up", 0 },
    { "CHEATS", { "INFINITE ITEMS", k_onoff, 2, &s_item_i, NULL, "Gauntlet, helmet, wing boots and medicine are not used up." },
      "infinite_items", QOL_BOOL, "1 = gauntlet, helmet, wing boots and medicine are not used up", 0 },
    { "CHEATS", { "INFINITE KEYS", k_onoff, 2, &ml_key_i, NULL, "The gate at the end of a round opens without its key." },
      "infinite_keys", QOL_BOOL, "1 = the gate at the end of a round opens without its key", 0 },
    { "CHEATS", { "INFINITE JUMPS", k_onoff, 2, &s_jump_i, NULL, "Jump again in mid-air, as often as you like." },
      "infinite_jumps", QOL_BOOL, "1 = you can jump again in mid-air, as often as you like", 0 },
    { "CHEATS", { "FREE SHOPS", k_onoff, 2, &s_free_i, NULL, "You need no gold and pay nothing." },
      "free_shops", QOL_BOOL, "1 = no gold is needed and none is paid (shops, taverns, hospitals)", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "Your values, what you wear and the map. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: your values, what you wear, the map (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &ml_map_reveal, NULL, "What you have seen, or the whole map with all that is hidden." },
      "map_reveal", QOL_BOOL, "MAP page and side panel: 0 = what you have seen, 1 = the whole map with all that is hidden", QO_PLUS },
    { "DISPLAY", { "LANGUAGE", k_lang, 2, &s_japan_i, NULL, "The game's own Japanese texts and title. From the next start on." },
      "japanese", QOL_BOOL, "language: 0 = English (original), 1 = the game's own Japanese texts and title (from the next start on)", QO_PLUS },
    { "SOUND", { "MUSIC", qol_pct, 101, &qol_music_i, on_volume_changed, "Volume of the music." },
      "music_volume", QOL_INT(0, 100, 0), "music volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND EFFECTS", qol_pct, 101, &qol_sfx_i, on_volume_changed, "Volume of the sound effects." },
      "sfx_volume", QOL_INT(0, 100, 0), "sound effects volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND CHIP", k_chip, 2, &s_fm_i, NULL, "FM plays the game's own sounds for the FM sound unit." },     /* switched in ml_tick */
      "fm_sound", QOL_BOOL, "sound chip: 0 = PSG (original: only Japanese consoles have the FM unit), 1 = FM (the game's own FM sound)", QO_PLUS },
};
static QolGame s_qol = {
    .ini = "ml_qol.ini", .ini_env = "ML_QOL_INI", .first_page = "MULTIPLIERS", .opts = k_opts, .nopts = QOL_COUNT(k_opts),
    .title = "Wonder Boy in Monster Land options (also in game: F1 / gamepad L1).",
};
static void on_close(void) { qol_save(&s_qol); ml_map_hud_closed(); }
static void on_panel_toggled(bool on) { s_panel_i = on; qol_save(&s_qol); }   /* F2 / pad R1 */

void ml_call(uint16_t addr)                           /* run a game routine from a hook (its RET pops the dummy) */
{
    g_z80.sp = (uint16_t)(g_z80.sp - 2); sms_write16(g_z80.sp, 0x0000);
    call_by_address(addr);
}
/* SOUND CHIP changed in the menu: silence, the other chip as after the game's own test ($01A7), the song again */
static void chip_switch(void)
{
    bool want = s_fm_i != 0, music = false;
    if (want == (sms_read8(FM) != 0) && fm_attached() == want) return;
    for (uint16_t t = sms_read8(FM) ? 0xDE0D : 0xDE4D; t < 0xDECD; t = (uint16_t)(t + 0x20)) music |= sms_read8(t) >> 7;
    uint8_t bank = sms_read8(0xDFFF);
    sms_write8(0xFFFF, 10);
    ml_call(ALL_OFF);
    fm_set_attached(want);
    sms_write8(FM, want ? 1 : 0);
    sms_io_out(0xF2, want ? 1 : 0);
    ml_call(ALL_OFF);
    sms_write8(0xFFFF, bank);
    if (music && s_song) sms_write8(PLAY, s_song);
    if (mlog()) fprintf(stderr, "[ml] %llu sound chip -> %s, song %02X%s\n", (unsigned long long)s_frame, want ? "FM" : "PSG", s_song, music ? " again" : " (not playing)");
}
/* [insn_hooks] $9065 (bank 10): the driver starts song A ($80 = nothing new) */
int ml_song(void) { if (g_z80.a > 0x80) s_song = g_z80.a; return 0; }

static unsigned scale(unsigned v, int mult, unsigned most, const char *what)
{
    unsigned r = v * (unsigned)mult; if (r > most) r = most;
    if (mlog() && mult != 1) fprintf(stderr, "[ml] %llu %s %u x%d -> %u\n", (unsigned long long)s_frame, what, v, mult, r);
    return r;
}
static unsigned bcd(uint16_t a)
{
    uint8_t lo = sms_read8(a), hi = sms_read8((uint16_t)(a + 1));
    return (hi >> 4) * 1000u + (hi & 15) * 100u + (lo >> 4) * 10u + (lo & 15);
}
/* [insn_hooks] $0A75: HL = the amount (4 BCD digits, 9... = less), DE = the gold */
int ml_gold(void)
{
    unsigned v = bcd((uint16_t)(g_z80.h << 8 | g_z80.l));
    if (s_gold_i == 1 || v >= 9000) return 0;
    v = bcd(GOLD) + scale(v, s_gold_i, GOLD_MOST, "gold");
    if (v > GOLD_MOST) v = GOLD_MOST;
    sms_write8(GOLD, (uint8_t)(v / 10 % 10 << 4 | v % 10)); sms_write8(GOLD + 1, (uint8_t)(v / 1000 << 4 | v / 100 % 10));
    return 1;
}
/* [insn_hooks] $0C37: C = the damage of your hit */
int ml_dealt(void) { if (s_dealt_i != 1) g_z80.c = (uint8_t)scale(g_z80.c, s_dealt_i, 255, "damage dealt"); return 0; }
/* [insn_hooks] $0C83 (a hit), $17F2 (fire, water): A = - the damage */
int ml_received(void)
{
    if (s_recv_i != 1 && g_z80.a & 0x80) g_z80.a = (uint8_t)-(int)scale(256u - g_z80.a, s_recv_i, 100, "damage received");
    return 0;
}
/* [insn_hooks] $3891: A = what is added to the life */
int ml_life(void) { if (s_life_i && g_z80.a & 0x80) g_z80.a = 0; return 0; }
/* [insn_hooks] $3A02: the hourglass runs */
int ml_time(void) { return s_time_i; }
/* [insn_hooks] $4AB0: one magic less (the code behind it wants to see that some is left) */
int ml_magic(void) { if (s_magic_i) g_z80.f &= (uint8_t)~Z80_FLAG_Z; return s_magic_i; }
/* [insn_hooks] $0D91 gauntlet, $0DC8 helmet, $187F wing boots: once less; $38DA: the medicine is gone */
int ml_item(void) { return s_item_i; }
/* [insn_hooks] $3045, $2CEB, $2E1D, $3294: carry = too expensive; $3056, $2DAF, $2E35, $338E `call $0A5F`: you pay */
int ml_afford(void) { if (s_free_i) g_z80.f &= (uint8_t)~Z80_FLAG_C; return 0; }
int ml_pay(void) { return s_free_i; }

/* [insn_hooks] $2348 `jr z`: he goes through a round's gate, Z = he has no key */
int ml_gate(void)
{
    if (!ml_key_i || !(g_z80.f & Z80_FLAG_Z)) return 0;
    if (sms_read8(0xC095) == 0x0E) sms_write8(0xC095, 0x10);
    g_z80.f &= (uint8_t)~Z80_FLAG_Z;
    return 0;
}

/* a tile of the picture is solid; x, y as the hero's place */
static bool solid(int x, int y) { return g_vdp.vram[(0x3801 + (y & 0xF8) * 8 + (((x - sms_read8(0xC10D)) & 0xF8) >> 2)) & 0x3FFF] & 0x20; }
static bool wide(int x, int y) { return solid(x - 8, y) || solid(x + 7, y); }        /* as the game looks for the ground ($1738) */
/* [insn_hooks] $1037: he has moved, now what he does. INFINITE JUMPS: the button in the air begins a new jump, the way the game begins one on the ground ($1861). But a new
   one needs room (nothing solid from his feet to his head) and ends at a ceiling and at the top of the picture: from below he passes through everything, so he could get
   into closed places and on top of the caves' ceilings (worked out for all areas: Tools/sms/ml_cheat_test.py) */
int ml_jump(void)
{
    enum { HEAD = 24, TOP = 24 };
    static bool again;                                /* this jump began in the air */
    uint8_t does = sms_read8(0xC401); int x = sms_read8(0xC40A), y = sms_read8(0xC407);
    bool air = does >= 5 && does <= 8;
    if (!s_jump_i || sms_read8(0xC090) != 1) { again = false; return 0; }            /* (the demo plays as it was recorded) */
    if (!air && !((does == 3 || does == 4) && (sms_read8(0xC422) || sms_read8(0xC429)))) again = false;
    if (again && sms_read8(0xC411) & 0x80) {          /* up */
        bool top = y <= TOP && !ml_map_way_up(), ceiling = y - HEAD > 16 && y < 0xC0 && wide(x, y - HEAD - 1);          /* ($C0 and more: above the picture) */
        if (top || ceiling) {
            sms_write8(0xC407, (uint8_t)(top ? TOP : ((y - HEAD - 1) & ~7) + 8 + HEAD)); sms_write8(0xC406, 0);
            sms_write8(0xC410, 0); sms_write8(0xC411, 0);
        }
    }
    if (air && sms_read8(0xC402) && sms_read8(0xC098) & 0x20 && y > TOP && y < 0xC0 && !wide(x, y - 4) && !wide(x, y - 12) && !wide(x, y - 20) && (y - HEAD < 16 || !wide(x, y - HEAD))) {
        sms_write8(0xC401, does & 1 ? 5 : 6); sms_write8(0xC402, 0); sms_write8(0xC429, 0);
        sms_write8(PLAY, 0x91);
        again = true;
    }
    return 0;
}

/* [insn_hooks] $00D9: the main program waits for the next picture. (Its waiting loop: this runs many times.) */
int ml_tick(void)
{
    static uint64_t last = UINT64_MAX;
    if (last == s_frame) return 0;
    last = s_frame;
    Z80State keep = g_z80;
    chip_switch();
    ml_cont_tick();
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
    return 0;
}

void ml_on_post_reset(void)
{
    qol_load(&s_qol);
    glue_set_export(!s_japan_i);                      /* before the boot code asks ($0184) */
    fm_set_attached(s_fm_i != 0);                     /* the game's own test ($01A7) finds it */
    qol_on_ff();
    hud_set_title("MONSTER LAND - OPTIONS");
    qol_pages(&s_qol);                                /* (once) */
    hud_set_on_close(on_close);
    ml_map_init();                                    /* MAP page (once) */
    hud_set_panel(ml_map_panel);
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
    ml_cont_init();
    ml_cont_on();
    {   static const char *const order[] = { "MAP", "CONTINUE", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "FIXES", "DISPLAY", "SOUND" };
        hud_set_page_order(order, (int)(sizeof order / sizeof order[0])); }
    hud_set_open_page(open_page);
}
void ml_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    sound_frame();
    ml_cont_frame(frame);
    ml_map_frame(frame);
    {   /* test: ML_HUD_OPEN=<frame> opens the menu (window tests: SMS_WINDOW_SHOT + _EXIT; ML_HUD_PAGE = the page) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("ML_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
    {   /* test: ML_POS=1 writes every frame the round, area, step, the camera, the hero's x, y on the screen, his speed (x, y), what he does, his key */
        static int on = -1; if (on < 0) on = getenv("ML_POS") != NULL;
        if (on) fprintf(stderr, "[ml_pos] %llu %d %02X %d %d %d %d %d %d %02X %d\n", (unsigned long long)frame, sms_read8(0xC094), sms_read8(0xC095), sms_read8(0xC091), sms_read8(0xC106), sms_read8(0xC40A),
                        sms_read8(0xC407), (int16_t)sms_read16(0xC413), (int16_t)sms_read16(0xC410), sms_read8(0xC401), sms_read8(0xC1BF));
    }
    {   /* test: ML_SET=<frame>:fm=1,... changes an option at that frame (as the menu would) */
        for (const char *q = getenv("ML_SET"); q && *q; ) {
            unsigned long at = strtoul(q, (char **)&q, 10); char key[32] = ""; int v = 0;
            if (*q == ':' && sscanf(q + 1, "%31[a-z_]=%d", key, &v) == 2 && at == frame && !strcmp(key, "fm")) s_fm_i = v != 0;
            q = strchr(q, ','); if (q) q++;
        } }
}
