/*
 * mw_qol.c - Miracle Warriors options (menu: F1 / gamepad L1; mw_qol.ini in the game folder or
 * $MW_QOL_INI). Every option defaults to the original game.
 *
 *  GAMEPLAY page: WALK SPEED 1X (original) / 2X / 4X; ENCOUNTERS 0..200 % (random battles per step);
 *               RETREAT ORIGINAL / ALWAYS WORKS; FAST FORWARD = speed while TAB / pad R2 is held
 *               (engine hud_set_turbo_speed; LT = x0.5).
 *  MULTIPLIERS: EXP (the level bar, per hit) / GUILDERS / FANGS / CHARACTER POINTS x0..x100 (x1 = original);
 *               DAMAGE DEALT / DAMAGE RECEIVED x0..x10; MAX LEVEL 15 (original) / 99 (below);
 *               MAX GUILDERS 600000 (original) / 9999990 (below).
 *
 * Battles (found 2026-11-22 from the ROM): after every step ($C44A set) the encounter check $08F4 rolls
 * $243A (0..255): overworld (mode 1) a battle below $18 (24/256), other modes below $20 with the monster
 * table $8050[$C449] (towns: none); zone = bank 7 $8000[cell type] -> 16 monster ids at $8068 + 16 * zone
 * ($63 = none), record = bank 7 $82D8 + 32 * id -> $C140 (24 bytes). Battles placed on the map start at
 * $0962 (record set by the place handler) and are not affected by ENCOUNTERS. Damage the party deals =
 * $1432 ((HL + DE) * (100 - $C144) / 100 * (256 + random & 15) / 256) -> `jp $4878` (enemy HP $C142);
 * enemy hits on member n = $152B / $15EA / $16A1 / $1758 -> $45FD / $4665 / $46CD / $4735 (HP +$0A).
 * RETREAT ($C468 = $88 -> $0C96): away when (random & $7F) >= $C145 (record byte 5, 0..127; bosses 127);
 * else message $28 "THOU ART SURROUNDED!" and the enemy attacks all four ($0EFE). Away = $0F52
 * (battle over, $C474 = 0: no reward). No battle forbids it.
 *  MAP tab / SIDE PANEL: mw_map.c (maps drawn from the ROM, explored cells kept per save slot);
 *               options SIDE PANEL (F2 / pad R1) and MAP REVEAL (explored / whole map).
 *  SOUND tab  : MUSIC / SOUND EFFECTS volume (host mixing only, the game's sound data is untouched),
 *               SOUND CHIP PSG (original: Western consoles have no FM unit) / FM (Japanese FM unit).
 *
 * SOUND CHIP: the boot code ($3D00) detects the unit through port $F2 and keeps the result in $DD00
 * (1 = FM), which the driver reads at every frame update and when a sound starts (FM / PSG record
 * tables $8BED / $8B53). The engine's unit is attached before the boot (mw_on_post_reset); a change
 * in the HUD is done at the driver's frame update (mw_snd_update at bank 15 $89AF, called from the
 * frame interrupt $013B with bank 15 mapped): attach / detach, $DD00, stop all ($9294: every channel
 * slot cleared, PSG + FM silent), then the last song command again through $DD02, which the same
 * update processes ($8AC6).
 *
 * Battle rewards (found 2026-11-18 from the ROM): the status panel's four numbers are 16-bit words
 * $C430 guilders (cap 60000, add $4A41 / sub $4A4F), $C432 (cap 50), $C434 fangs (cap 60000, add $4A81;
 * the shop at $59D0 turns fangs into 5 guilders each), $C436 character points ("C" on the panel, NOT the experience; NPC code at
 * $0F73.. compares it with 32000; cap 64000, shown as the value
 * - 32000 with a sign: add $4AA1 / sub $4AAF); each add = `add hl,bc` then the cap ($494E) and the
 * panel digits. After a won battle ($039A) the game adds the enemy record: `ld bc,($C14D) ; ld b,0 ;
 * call $4A81` (fangs), `ld bc,($C14A) ; call $4A41` (guilders), `ld bc,($C148)`, `bit 7` of $C140
 * -> `call z,$4AA1` (gain) / `call nz,$4AAF` (loss). Observing [insn_hooks] at the three calls scale
 * BC (gains only; losses stay original), clamped so the game's 16-bit add cannot wrap past its cap.
 *
 * Experience = the level bar of each of the 4 party members (block $C500 + $40 n: +1 level (max 15),
 * +6 bar, +8 bar limit). On every hit ($45B9 / $4621 / $4689 / $46F1, from the battle code $1144 /
 * $1366) the gain = table $4769[level * 16 + enemy class $C14C] ($4759) is added to the bar ($495D:
 * `add hl,bc`, compared with the limit); at the limit the level goes up AT ONCE, mid-battle
 * ($4971 / $49A5 / $49D9 / $4A0D: level + 1, new stats, new limit), the rest stays in the bar (one
 * level per hit at most; the rest can level again on the next hit). EXP hooks at the four
 * `call $495D` ($45CA $4632 $469A $4702): BC = the gain, HL = the bar.
 *
 * MAX LEVEL 99 (2026-12-12): the game stops at 15 only because its five level tables have 16 rows
 * ($268B attack add, $26A5 max HP, $26BF defense %, $26D9 EXP limit = 128 * level, $4769 gain by
 * level and enemy class). The four `cp $0F` before the EXP add ($45BC $4624 $468C $46F4) compare with
 * the chosen maximum; after a level-up past 15 ($499D $49D1 $4A05 $4A39, behind the table lookups) our
 * values replace what the lookups read beyond the tables: from the level-15 row linearly to attack add
 * 255 (32), defense 75 % (50) and HP 999 (128) at level 99; the EXP limit stays 1920 (level 15's) and
 * the gains are those of level 10 (class 10+ monsters give 10, weak ones nothing). The stats live in
 * the save, so a higher level keeps them with the option off (no further gains then).
 * The game's status bars are pixels (1 per HP, 1 per 16 EXP) from column 5 to the money box = 128 px,
 * full at level 15: the EXP bar still fits (same limit); a max HP above 128 is drawn as a full bar and
 * the HP as its share of it ($491E max HP bar, $48C1 HP bar).
 *
 * MAX GUILDERS (2026-12-12): the purse $C430 counts tens of guilders (16 bits, cap 60000; the game shows
 * it with a 0 behind it). What does not fit goes into a reserve at $C4FA-$C4FC (24 bits): RAM no instruction of the
 * game addresses, inside the saved block $C400-$C8FF, cleared by us on New Game. Total = purse + reserve,
 * at most 999999 (9999990 guilders, the most the panel's 7 digits show). Gains: $4A44 (HL = purse, BC = gain, before `call $494E`). Prices:
 * the reserve fills the purse before the compare ($20C2) and before a payment ($4A52). Panel: at
 * `jp $4AE6` ($4A5E) the digits $C300-$C304 are replaced and a 6th digit goes into the blank tile $C49A
 * in front of them. With the option off and the reserve empty the original code runs unchanged.
 *
 * WALK SPEED (found 2026-11-18): the frame interrupt counts $C44B 0..15 ($00E7); the three move handlers
 * (map modes $C440 via table $2C28: 1 = $2E24 -> $2F29, 2 = $4F14 -> $5007, 3 = $65D3 -> $682B) start
 * with `ld a,($C44B) ; or a ; ret nz`, i.e. one step (one map cell) every 16 frames. Hook mw_step_gate
 * on those 5 bytes: a step whenever ($C44B & 7) / ($C44B & 3) == 0 (2X / 4X), else the RET (result 2).
 * The other user of $C44B ($020F: something at counts 4 and 12) is unchanged.
 *
 * Sound driver (bank 15; the same 32-byte channel slot scheme as Phantasy Star's Sega driver, found
 * 2026-11-15 with SMS_PSGLOG_IX): slots at $DD0E + $20 n; +0 bit 7 = playing ($C0 = the rhythm
 * slot), +1 = the output: PSG $80 / $A0 / $C0 / $E0 (tone 0-2, noise) or FM $10 + n (FM channel n).
 * Music: $DD0E..$DD8E = FM 0-4, $DDAE = rhythm; sound effects: the three slots $DDCE, $DDEE, $DE0E
 * (random play: effects in $DE0E on FM 5, sometimes 3 / 4). The game plays FM when the FM unit
 * answers on port $F2 (SOUND CHIP = FM). Every frame the outputs used by a playing
 * effect slot get the effect volume, all others the music volume.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "hud.h"
#include "sms_runtime.h"
#include "z80_ops.h"
#include "safe_file.h"
#include "audio/sn76489.h"
#include "audio/ym2413.h"

static const double k_ff_vals[] = { 0.5, 1, 2, 4 };
static const char *const k_ff_names[] = { "X0.5 (SLOW)", "X1", "X2", "X4 (DEFAULT)" };
static int s_ff_i = 3, s_bgm_i = 100, s_sfx_i = 100;
static int s_fm_i;                                    /* SOUND CHIP: 0 PSG (original), 1 FM */
#define N_MULT 101                                    /* multipliers x0 .. x100 (= index) */
static int s_walk_i;                                  /* WALK SPEED: 0 1X (original), 1 2X, 2 4X */
static int s_exp_i = 1, s_gld_i = 1, s_fang_i = 1, s_pts_i = 1;
#define N_DMG 11                                      /* DAMAGE DEALT / RECEIVED x0 .. x10 (= index) */
static int s_dealt_i = 1, s_recv_i = 1;
#define N_ENC 21                                      /* ENCOUNTERS 0 % .. 200 % in steps of 10 (index * 10) */
static int s_enc_i = 10;
static int s_retreat_i;                               /* RETREAT: 0 original, 1 always works */
static int s_freegld_i, s_freefang_i;                 /* UNLIMITED GUILDERS / FANGS: 0 original, 1 on */
static int s_lv99_i;                                  /* MAX LEVEL: 0 15 (original), 1 99 */
static int s_big_i;                                   /* MAX GUILDERS: 0 600000 (original), 1 9999990 */
static uint64_t s_frame;                              /* the emulated frame (mw_on_frame_post) */
static char s_enc_buf[N_ENC][20];
static const char *k_enc[N_ENC];
static int s_panel_i;                                 /* SIDE PANEL: 0 off (default), 1 on */
extern int mw_map_reveal;                             /* MAP REVEAL (mw_map.c): 0 explored, 1 whole map */
extern void mw_map_init(void), mw_map_frame(void), mw_map_test(uint64_t frame), mw_map_hud_closed(void), mw_map_reveal_changed(void);
extern void mw_map_panel(uint32_t *b, int w, int h);
static char s_mult_buf[N_MULT][16];
static const char *k_mult[N_MULT];
static char s_pct_buf[101][6];
static const char *k_pct[101];

static const char *s_ini = "mw_qol.ini";
int mw_max_level(void) { return s_lv99_i ? 99 : 15; }

#define RAM_PURSE    0xC430                           /* tens of guilders */
#define RAM_RESERVE  0xC4FA                           /* what does not fit into the purse (our bytes) */
#define PURSE_MAX    60000u                           /* the game's own cap */
#define BIG_MAX      999999u                          /* 9999990 guilders */
static uint32_t reserve_get(void) { return sms_read16(RAM_RESERVE) | (uint32_t)sms_read8(RAM_RESERVE + 2) << 16; }
static void reserve_set(uint32_t v) { sms_write16(RAM_RESERVE, (uint16_t)v); sms_write8(RAM_RESERVE + 2, (uint8_t)(v >> 16)); }

static void load_config(void)
{
    const char *e = getenv("MW_QOL_INI"); if (e) s_ini = e;
    FILE *f = fopen(s_ini, "r"); if (!f) return;
    char line[256];
    while (fgets(line, sizeof line, f)) {
        char key[64]; double v;
        if (line[0] == ';' || line[0] == '#' || sscanf(line, " %63[a-z_0-9] = %lf", key, &v) != 2) continue;
        if (!strcmp(key, "music_volume")) s_bgm_i = v < 0 ? 0 : v > 100 ? 100 : (int)(v + 0.5);
        else if (!strcmp(key, "fm_sound")) s_fm_i = v != 0;
        else if (!strcmp(key, "side_panel")) s_panel_i = v != 0;
        else if (!strcmp(key, "map_reveal")) mw_map_reveal = v != 0;
        else if (!strcmp(key, "unlimited_guilders")) s_freegld_i = v != 0;
        else if (!strcmp(key, "unlimited_fangs"))    s_freefang_i = v != 0;
        else if (!strcmp(key, "max_level")) s_lv99_i = v > 15;
        else if (!strcmp(key, "max_guilders")) s_big_i = v > 600000;
        else if (!strcmp(key, "walk_speed")) s_walk_i = v >= 3 ? 2 : v >= 1.5 ? 1 : 0;
        else if (!strcmp(key, "exp_multiplier"))      s_exp_i  = v < 0 ? 1 : v > 100 ? 100 : (int)(v + 0.5);
        else if (!strcmp(key, "guilders_multiplier")) s_gld_i  = v < 0 ? 1 : v > 100 ? 100 : (int)(v + 0.5);
        else if (!strcmp(key, "char_points_multiplier")) s_pts_i  = v < 0 ? 1 : v > 100 ? 100 : (int)(v + 0.5);
        else if (!strcmp(key, "fangs_multiplier"))    s_fang_i = v < 0 ? 1 : v > 100 ? 100 : (int)(v + 0.5);
        else if (!strcmp(key, "damage_dealt"))    s_dealt_i = v < 0 ? 1 : v > 10 ? 10 : (int)(v + 0.5);
        else if (!strcmp(key, "damage_received")) s_recv_i  = v < 0 ? 1 : v > 10 ? 10 : (int)(v + 0.5);
        else if (!strcmp(key, "encounter_percent")) s_enc_i = v < 0 ? 10 : v > 200 ? 20 : (int)(v / 10 + 0.5);
        else if (!strcmp(key, "retreat_always")) s_retreat_i = v != 0;
        else if (!strcmp(key, "sfx_volume")) s_sfx_i = v < 0 ? 0 : v > 100 ? 100 : (int)(v + 0.5);
        else if (!strcmp(key, "fast_forward") && v > 0) {
            s_ff_i = 0; for (int i = 1; i < 4; i++) if (fabs(k_ff_vals[i] - v) < fabs(k_ff_vals[s_ff_i] - v)) s_ff_i = i;
        }
    }
    fclose(f);
}
static void save_config(void)
{
    if (getenv("SMS_NO_SAVE")) return;
    FILE *f = safe_fopen_w(s_ini, "w"); if (!f) return;   /* "<ini>.tmp", swapped in when complete */
    fprintf(f, "; Miracle Warriors options (also in game: F1 / gamepad L1).\n");
    fprintf(f, "fm_sound       = %d     ; sound chip: 0 = PSG (original: Western consoles have no FM unit), 1 = FM (Japanese FM Sound Unit)\n", s_fm_i);
    fprintf(f, "music_volume   = %-5d ; music volume in percent (0..100)\n", s_bgm_i);
    fprintf(f, "sfx_volume     = %-5d ; sound effects volume in percent (0..100)\n", s_sfx_i);
    fprintf(f, "walk_speed     = %-5d ; walking speed on the map / in towns: 1 (original), 2 or 4\n", 1 << s_walk_i);
    fprintf(f, "unlimited_guilders  = %-5d ; 1 = paying takes no guilders (what you have stays)\n", s_freegld_i);
    fprintf(f, "unlimited_fangs     = %-5d ; 1 = paying or exchanging takes no fangs (what you have stays)\n", s_freefang_i);
    fprintf(f, "max_level           = %-5d ; highest level: 15 (original) or 99 (stats keep growing up to 99)\n", mw_max_level());
    fprintf(f, "max_guilders        = %-7d ; most guilders you can hold: 600000 (original) or 9999990\n", s_big_i ? 9999990 : 600000);
    fprintf(f, "exp_multiplier      = %-5d ; EXP per hit (the level bar) x N (0..100, 1 = original)\n", s_exp_i);
    fprintf(f, "guilders_multiplier = %-5d ; battle guilders reward x N (0..100, 1 = original)\n", s_gld_i);
    fprintf(f, "fangs_multiplier    = %-5d ; battle fangs reward x N (0..100, 1 = original)\n", s_fang_i);
    fprintf(f, "char_points_multiplier = %-2d ; character points gained in a battle x N (0..100, 1 = original; losses unchanged)\n", s_pts_i);
    fprintf(f, "damage_dealt        = %-5d ; damage the party deals x N (0..10, 1 = original)\n", s_dealt_i);
    fprintf(f, "damage_received     = %-5d ; damage the party receives x N (0..10, 1 = original, 0 = none)\n", s_recv_i);
    fprintf(f, "encounter_percent   = %-5d ; random battle chance per step: 100 = original, 50 = half, 0 = none (0..200)\n", s_enc_i * 10);
    fprintf(f, "retreat_always      = %-5d ; RETREAT in battles: 0 = original (a chance per monster), 1 = always works\n", s_retreat_i);
    fprintf(f, "side_panel     = %d     ; widescreen window with a side panel: the map around the party + the world map (F2 / pad R1)\n", s_panel_i);
    fprintf(f, "map_reveal     = %d     ; maps (MAP tab, side panel): 0 = the explored part, 1 = the whole map\n", mw_map_reveal);
    fprintf(f, "fast_forward   = %-5g ; speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)\n", k_ff_vals[s_ff_i]);
    safe_fclose(f, s_ini);
}

static unsigned vol_gain(int pct) { double g = pct / 100.0; return (unsigned)(g * g * 256.0 + 0.5); }  /* loudness-like curve */
static void sound_frame(void)
{
    static const uint16_t slots[3] = { 0xDDCE, 0xDDEE, 0xDE0E };
    bool sfx_psg[4] = { false }, sfx_fm[9] = { false };
    for (int k = 0; k < 3; k++) {
        if (!(sms_read8(slots[k]) & 0x80)) continue;
        uint8_t c = sms_read8((uint16_t)(slots[k] + 1));
        if (c & 0x80) sfx_psg[(c >> 5) & 3] = true;
        else if ((c & 0xF0) == 0x10 && (c & 0x0F) < 9) sfx_fm[c & 0x0F] = true;
    }
    unsigned gb = vol_gain(s_bgm_i), gs = vol_gain(s_sfx_i);
    for (unsigned i = 0; i < 4; i++) psg_set_channel_gain(i, sfx_psg[i] ? gs : gb);
    for (unsigned i = 0; i < 14; i++) fm_set_channel_gain(i, i < 9 && sfx_fm[i] ? gs : gb);
    {   /* test: MW_SND_LOG=1 prints every change of the effect channel set */
        static int on = -1; static unsigned last;
        if (on < 0) on = getenv("MW_SND_LOG") != NULL;
        unsigned m = 0;
        for (int i = 0; i < 4; i++) m |= (unsigned)sfx_psg[i] << i;
        for (int i = 0; i < 9; i++) m |= (unsigned)sfx_fm[i] << (8 + i);
        if (on && m != last) { fprintf(stderr, "[snd] effects on psg %X fm %03X\n", m & 15, m >> 8); last = m; }
    }
}
static void on_volume_changed(void) { sound_frame(); }
static void on_ff(void) { hud_set_turbo_speed(k_ff_vals[s_ff_i]); }
static void on_close(void) { save_config(); mw_map_hud_closed(); }
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
static void on_panel_toggled(bool on) { s_panel_i = on; save_config(); }   /* F2 / pad R1 */
static int open_page(void)
{
    const char *t = getenv("MW_HUD_PAGE");                /* test: the tab the HUD opens on */
    return hud_page_index(t ? t : "MAP");
}

static const char *const k_walk[] = { "1X (ORIGINAL)", "2X", "4X" };
static const char *const k_onoff[] = { "OFF", "ON" };
static const char *const k_reveal[] = { "EXPLORED PART", "WHOLE MAP" };
static const char *const k_retreat[] = { "ORIGINAL", "ALWAYS WORKS" };
static const char *const k_maxlv[] = { "15 (ORIGINAL)", "99" };
static const char *const k_maxgld[] = { "600000 (ORIGINAL)", "9999990" };
static const HudOption k_opts[] = {          /* GAMEPLAY */
    { "WALK SPEED",   k_walk, 3, &s_walk_i, NULL, "Faster walking." },
    { "ENCOUNTERS",   k_enc, N_ENC, &s_enc_i, NULL, "How often battles start." },
    { "RETREAT",      k_retreat, 2, &s_retreat_i, NULL, "Whether retreating always works." },
    { "UNLIMITED GUILDERS", k_onoff, 2, &s_freegld_i, NULL, "Paying takes no guilders; yours stay." },
    { "UNLIMITED FANGS",    k_onoff, 2, &s_freefang_i, NULL, "Paying takes no fangs; yours stay." },
};
static const HudOption k_display_opts[] = {
    { "SIDE PANEL",   k_onoff, 2, &s_panel_i, on_panel, "Map around the party and the world map. Also R1." },
    { "FAST FORWARD", k_ff_names, 4, &s_ff_i, on_ff, "Speed while R2 (Tab) is held." },
    { "MAP REVEAL",   k_reveal, 2, &mw_map_reveal, mw_map_reveal_changed, "The explored part or the whole map." },
};
static const HudOption k_mult_opts[] = {
    { "EXP",      k_mult, N_MULT, &s_exp_i,  NULL, "Battle experience. X1 is the original game." },
    { "GUILDERS", k_mult, N_MULT, &s_gld_i,  NULL, "Battle guilders. X1 is the original game." },
    { "FANGS",    k_mult, N_MULT, &s_fang_i, NULL, "Fangs from battles. X1 is the original game." },
    { "CHARACTER POINTS", k_mult, N_MULT, &s_pts_i, NULL, "Character points gained (losses unchanged)." },
    { "DAMAGE DEALT",     k_mult, N_DMG, &s_dealt_i, NULL, "Damage your party does." },
    { "DAMAGE RECEIVED",  k_mult, N_DMG, &s_recv_i, NULL, "Damage your party takes." },
    { "MAX LEVEL",        k_maxlv, 2,    &s_lv99_i, NULL, "Level 99 instead of 15." },
    { "MAX GUILDERS",     k_maxgld, 2,   &s_big_i,  NULL, "The most guilders you can hold." },
};
static const char *k_chip[] = { "PSG (ORIGINAL)", "FM" };
static HudOption k_sound_opts[] = {
    { "SOUND CHIP",    k_chip, 2,   &s_fm_i,  NULL, "PSG is the original, FM the Japanese sound unit." },               /* switched in mw_snd_update */
    { "MUSIC",         k_pct, 101, &s_bgm_i, on_volume_changed, "Volume of the music." },
    { "SOUND EFFECTS", k_pct, 101, &s_sfx_i, on_volume_changed, "Volume of the sound effects." },
};

/* [insn_hooks] $03A0 / $03A7 / $03B3: BC = the reward, right before the game's own add (observe: 0) */
static void scale_bc(int mult, uint16_t stat, const char *what)
{
    unsigned bc = (unsigned)g_z80.b << 8 | g_z80.c, cur = sms_read16(stat), v = bc * (unsigned)mult;
    if (cur + v > 0xFFFF) v = 0xFFFF - cur;             /* the add must not wrap: the game caps it below */
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] %s %u x%d -> %u (was %u)\n", what, bc, mult, v, cur);
    g_z80.b = (uint8_t)(v >> 8); g_z80.c = (uint8_t)v;
}
int mw_fangs(void)    { if (s_fang_i != 1) scale_bc(s_fang_i, 0xC434, "fangs");    return 0; }
int mw_guilders(void)
{
    if (s_gld_i == 1) return 0;
    if (!s_big_i && !reserve_get()) { scale_bc(s_gld_i, RAM_PURSE, "guilders"); return 0; }
    unsigned v = ((unsigned)g_z80.b << 8 | g_z80.c) * (unsigned)s_gld_i;   /* mw_gld_add takes the sum */
    if (v > 0xFFFF) v = 0xFFFF;
    g_z80.b = (uint8_t)(v >> 8); g_z80.c = (uint8_t)v;
    return 0;
}

/* ---- MAX GUILDERS (top of the file) ---- */
/* [insn_hooks] $4A44: HL = purse, BC = the gain, before the game's add and cap (observe: HL is set so
 * that the add gives the new purse) */
int mw_gld_add(void)
{
    uint32_t res = reserve_get();
    if (!s_big_i && !res) return 0;
    uint32_t have = sms_read16(RAM_PURSE) + res, bc = (uint32_t)g_z80.b << 8 | g_z80.c, total = have + bc;
    uint32_t top = s_big_i ? BIG_MAX : have > PURSE_MAX ? have : PURSE_MAX;   /* option off: keep what is there */
    if (total > top) total = top;
    uint32_t purse = total > PURSE_MAX ? PURSE_MAX : total;
    reserve_set(total - purse);
    uint16_t hl = (uint16_t)(purse - bc);
    g_z80.h = (uint8_t)(hl >> 8); g_z80.l = (uint8_t)hl;
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] guilders %u + %u -> %u (purse %u)\n", have, bc, total, purse);
    return 0;
}
/* HL = the purse about to be compared or paid from: fill it from the reserve */
static void wallet_topup(void)
{
    uint32_t res = reserve_get(), have = (uint32_t)g_z80.h << 8 | g_z80.l;
    if (!res || have >= PURSE_MAX) return;
    uint32_t t = PURSE_MAX - have;
    if (t > res) t = res;
    reserve_set(res - t);
    have += t;
    sms_write16(RAM_PURSE, (uint16_t)have);
    g_z80.h = (uint8_t)(have >> 8); g_z80.l = (uint8_t)have;
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] purse filled to %u, reserve %u (BC %u, DE %u)\n", have, res - t,
                                  (unsigned)(g_z80.b << 8 | g_z80.c), (unsigned)(g_z80.d << 8 | g_z80.e));
}
/* [insn_hooks] $4A5E (`jp $4AE6`, the panel's guilders row): the digits are in $C300-$C304 (0 = blank,
 * $46 = '0'), copied to $C49B next; $C49A in front of them is a blank tile */
int mw_gld_show(void)
{
    uint32_t res = reserve_get(), total = sms_read16(RAM_PURSE) + res;
    if (!res && !sms_read8(0xC49A)) return 0;                /* the original row */
    uint32_t d = 100000;
    bool lead = false;
    for (int i = 0; i < 6; i++, d /= 10) {
        unsigned digit = total / d % 10;
        lead |= digit != 0;
        sms_write8((uint16_t)(i ? 0xC300 + i - 1 : 0xC49A), lead ? (uint8_t)(0x46 + digit) : 0);
    }
    return 0;
}
void mw_money_new_game(void) { reserve_set(0); }
/* UNLIMITED GUILDERS / FANGS. Prices are checked by `ld hl,($C430) ; or a ; sbc hl,de` ($20BE, fangs
 * $20CC) and taken by `ld hl,(stat) ; call $4969 ; ld (stat),hl` ($4A4F, fangs $4A8F; $4969 = HL - BC,
 * not below 0). The fang exchange $59D0 pays 5 guilders a fang and then zeroes $C434 ($59E6).
 * [insn_hooks] $20C2 / $20D0 (the sbc): no borrow = can pay; $4A52 / $4A92 (the `call $4969`): skipped,
 * so the old amount is stored again; $59E6: the exchange keeps the fangs. */
static int can_pay(int on) { if (on) g_z80.f &= (uint8_t)~1; return on; }
static int keep(int on, const char *what)
{
    if (on && getenv("MW_LOG")) fprintf(stderr, "[mw] %llu %s kept (price %u)\n", (unsigned long long)s_frame, what,
                                        (unsigned)(g_z80.b << 8 | g_z80.c));
    return on;
}
int mw_price_guilders(void) { if (!s_freegld_i) wallet_topup(); return can_pay(s_freegld_i); }
int mw_price_fangs(void)    { return can_pay(s_freefang_i); }
int mw_pay_guilders(void)   { if (!s_freegld_i) wallet_topup(); return keep(s_freegld_i, "guilders"); }
int mw_pay_fangs(void)      { return keep(s_freefang_i, "fangs"); }
int mw_exchange_fangs(void) { return keep(s_freefang_i, "exchanged fangs"); }
/* [insn_hooks] $4DF6 / $4E12: the victory text ("THY FOE HAD n FANGS, n GUILDERS", $4DC0) prints the
 * enemy record with `call $4E78` (5 digits): HL = the reward, scaled like the adds (before the caps,
 * as the original text shows the full reward too) */
static void scale_hl(int mult)
{
    unsigned v = ((unsigned)g_z80.h << 8 | g_z80.l) * (unsigned)mult;
    if (v > 0xFFFF) v = 0xFFFF;
    g_z80.h = (uint8_t)(v >> 8); g_z80.l = (uint8_t)v;
}
int mw_msg_fangs(void)    { if (s_fang_i != 1) scale_hl(s_fang_i); return 0; }
int mw_msg_guilders(void) { if (s_gld_i != 1)  scale_hl(s_gld_i);  return 0; }
/* [insn_hooks] $4E19 (`ld hl,$4EE3 ; ld bc,12 ; ldir`, resume $4E21 = the ret): the text box is 15 characters
 * wide and the guilders line is the digits + "0 GUILDERS." ($4EE3: 10 characters, '.', end mark): 4 digits
 * fill it exactly, 5 digits (only with a multiplier) are one too many -> then the line is copied without the
 * '.' ("300000 GUILDERS"). Fewer digits = the original copy. */
int mw_msg_guilders_end(void)
{
    if (!sms_read8(0xC305)) return 0;                        /* no ten-thousands digit: original */
    uint16_t de = (uint16_t)(g_z80.d << 8 | g_z80.e);
    for (int i = 0; i < 10; i++) sms_write8((uint16_t)(de + i), sms_read8((uint16_t)(0x4EE3 + i)));
    sms_write8((uint16_t)(de + 10), sms_read8(0x4EEE));      /* the end mark */
    de = (uint16_t)(de + 11);
    g_z80.d = (uint8_t)(de >> 8); g_z80.e = (uint8_t)de;     /* registers as after the ldir */
    g_z80.h = 0x4E; g_z80.l = 0xEF; g_z80.b = 0; g_z80.c = 0;
    return 1;
}
int mw_points(void)   { if (s_pts_i != 1 && !(sms_read8(0xC140) & 0x80)) scale_bc(s_pts_i, 0xC436, "character points"); return 0; }
/* [insn_hooks] $2F29 / $5007 / $682B: the move handlers' `ld a,($C44B) ; or a ; ret nz` (resume +5) */
int mw_step_gate(void)
{
    static const uint8_t mask[3] = { 15, 7, 3 };
    {   /* test: MW_TEST_CALL=<frame>:<hex addr>,... runs that game routine at that frame from the overworld's
           step code (main program), then ends this handler: $3AC6 = into the cavern behind overworld cell
           type 59 (as after the menu choice there), $31B9 + $2D n = save to slot n + 1, $6F77 = load slot 1 */
        const char *e = getenv("MW_TEST_CALL");
        for (const char *q = e; q && *q; ) {
            unsigned long at = strtoul(q, (char **)&q, 10); unsigned addr = *q == ':' ? (unsigned)strtoul(q + 1, NULL, 16) : 0;
            static uint64_t done_at[16]; static int nd; bool done = false;
            for (int i = 0; i < nd; i++) done |= done_at[i] == at;
            if (addr && !done && s_frame >= at && nd < 16) {
                done_at[nd++] = at;
                if (getenv("MW_LOG")) fprintf(stderr, "[mw] test call $%04X at frame %llu\n", addr, (unsigned long long)s_frame);
                g_z80.sp = (uint16_t)(g_z80.sp - 2); sms_write16(g_z80.sp, 0x0000);
                call_by_address((uint16_t)addr);
                g_z80.sp = (uint16_t)(g_z80.sp + 2);          /* result 2 = this handler's RET */
                return 2;
            }
            q = strchr(q, ','); if (q) q++;
        }
    }
    if (!s_walk_i) return 0;                                 /* 1X: the original instructions */
    if (sms_read8(0xC44B) & mask[s_walk_i]) {                /* the RET: result 2 only leaves the C function, */
        g_z80.sp = (uint16_t)(g_z80.sp + 2);                 /* so pop the return address as the RET would */
        return 2;
    }
    return 1;                                                /* step (A is not used after the gate) */
}

/* [insn_hooks] $45BC / $4624 / $468C / $46F4: `cp $0F` (A = the member's level; `jr nc` = no EXP; resume +2) */
int mw_level_cp(void)
{
    if (!s_lv99_i) return 0;                             /* the original cp */
    z80_cp8(&g_z80, g_z80.a, 99);
    return 1;
}

/* [insn_hooks] $4759: the gain lookup $4769[level * 16 + enemy class] (A = level; observe). The table ends
 * at level 15, whose row only holds what is left to earn there (nothing) and its higher rows next to
 * nothing: from 15 on the gains of level 10 */
int mw_level_gain(void)
{
    if (g_z80.a >= 15) g_z80.a = 10;
    return 0;
}

/* [insn_hooks] $499D / $49D1 / $4A05 / $4A39: the level-up routines of members 1-4, after their table
 * lookups and before the HP bar is redrawn (observe). Levels above 15 read past the tables: replaced. */
int mw_level_stats(void)
{
    for (int m = 0; m < 4; m++) {
        uint16_t p = (uint16_t)(0xC500 + 0x40 * m);
        int lv = sms_read8((uint16_t)(p + 1));
        if (lv <= 15) continue;
        int t = (lv > 99 ? 99 : lv) - 15, atk = 32 + (255 - 32) * t / 84, def = 50 + 25 * t / 84, hp = 128 + (999 - 128) * t / 84;
        sms_write16((uint16_t)(p + 2), (uint16_t)atk);       /* read as a word ($1134) */
        sms_write8((uint16_t)(p + 4), (uint8_t)def);         /* percent off enemy hits ($152F) */
        sms_write16((uint16_t)(p + 8), 1920);                /* EXP to the next level */
        sms_write16((uint16_t)(p + 0x0C), (uint16_t)hp);
        if (getenv("MW_LOG")) fprintf(stderr, "[mw] %llu member %d level %d: attack %d, defense %d%%, max HP %d\n",
                                      (unsigned long long)s_frame, m + 1, lv, atk, def, hp);
    }
    return 0;
}

/* [insn_hooks] $491E (HL = max HP) / $48C1 (HL = HP): the HP bar in pixels, DE = its name table address
 * ($7C4A + $80 * member). Observe: scaled into the 128 px the panel has when max HP is larger. */
int mw_bar_max(void)
{
    if ((unsigned)(g_z80.h << 8 | g_z80.l) > 128) { g_z80.h = 0; g_z80.l = 128; }
    return 0;
}
int mw_bar_hp(void)
{
    unsigned m = ((unsigned)(g_z80.d << 8 | g_z80.e) - 0x7C4A) / 0x80;
    if (m > 3) return 0;
    unsigned max = sms_read16((uint16_t)(0xC50C + 0x40 * m)), hp = (unsigned)(g_z80.h << 8 | g_z80.l);
    if (max <= 128) return 0;                            /* the original bar */
    unsigned px = hp >= max ? 128 : hp * 128 / max;
    if (hp && !px) px = 1;
    g_z80.h = 0; g_z80.l = (uint8_t)px;
    return 0;
}

/* At level 99 nothing more is earned: the EXP bar is drawn full and red (display only).
 * [insn_hooks] $48BB: HL = the bar about to be drawn (the game divides it by 16 for pixels), DE = its name
 * table address ($7C0A + $80 * member); $C48C = the attribute byte of the tiles (bit 3 = sprite palette).
 * $48CD: the `call` that writes a full tile, L = its number: $98 (the bar background tile) is red in the
 * sprite palette (the fill tile $90 is the same cream in both). $48D3: behind the full tiles (a full bar
 * has no part tile): the attribute back. All observe. */
static bool s_bar_recoloured;
int mw_exp_max(void)
{
    unsigned m = ((unsigned)(g_z80.d << 8 | g_z80.e) - 0x7C0A) / 0x80;
    if (m > 3 || sms_read8((uint16_t)(0xC501 + 0x40 * m)) < 99) return 0;
    uint16_t full = sms_read16((uint16_t)(0xC508 + 0x40 * m));
    g_z80.h = (uint8_t)(full >> 8); g_z80.l = (uint8_t)full;
    sms_write8(0xC48C, (uint8_t)(sms_read8(0xC48C) | 0x08));
    s_bar_recoloured = true;
    return 0;
}
int mw_exp_max_tile(void) { if (s_bar_recoloured) g_z80.l = 0x98; return 0; }
int mw_exp_max_end(void)
{
    if (s_bar_recoloured) sms_write8(0xC48C, (uint8_t)(sms_read8(0xC48C) & ~0x08));
    s_bar_recoloured = false;
    return 0;
}

/* [insn_hooks] $45CA / $4632 / $469A / $4702: BC = the bar gain of this hit, HL = the bar (observe: 0) */
int mw_exp_bar(void)
{
    if (s_exp_i == 1) return 0;
    unsigned bc = (unsigned)g_z80.b << 8 | g_z80.c, hl = (unsigned)g_z80.h << 8 | g_z80.l, v = bc * (unsigned)s_exp_i;
    if (hl + v > 0xFFFF) v = 0xFFFF - hl;               /* `add hl,bc` must not wrap */
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] exp bar %u + %u x%d -> %u\n", hl, bc, s_exp_i, v);
    g_z80.b = (uint8_t)(v >> 8); g_z80.c = (uint8_t)v;
    return 0;
}

/* [insn_hooks] $090D / $0928: `cp $18` / `cp $20` of the encounter check $08F4 (A = the step's roll 0..255,
 * then `ret nc`): the limit scaled by ENCOUNTERS (0 = never). Resume after the cp. */
static int enc_cp(unsigned base)
{
    if (s_enc_i == 10) return 0;                             /* 100 %: the original cp */
    unsigned lim = (base * (unsigned)s_enc_i * 10 + 50) / 100;
    if (lim > 255) lim = 255;
    if (getenv("MW_LOG") && g_z80.a < lim) fprintf(stderr, "[mw] %llu encounter: roll %u < %u (of %u)\n", (unsigned long long)s_frame, g_z80.a, lim, base);
    z80_cp8(&g_z80, g_z80.a, (uint8_t)lim);
    return 1;
}
int mw_enc_world(void) { return enc_cp(0x18); }            /* overworld */
int mw_enc_other(void) { return enc_cp(0x20); }            /* caverns (towns have no monster table) */

/* [insn_hooks] $145A (`ld c,l ; ld b,h ; jp $4878`): HL = the damage the party deals ($1432: every attack
 * and spell on the enemy) right before it is taken off the enemy's HP. Observe: HL scaled. */
static void scale_dmg(int mult, const char *what)
{
    unsigned hl = (unsigned)g_z80.h << 8 | g_z80.l, v = hl * (unsigned)mult;
    if (v > 0xFFFF) v = 0xFFFF;
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] %llu %s %u x%d -> %u\n", (unsigned long long)s_frame, what, hl, mult, v);
    g_z80.h = (uint8_t)(v >> 8); g_z80.l = (uint8_t)v;
}
int mw_dmg_dealt(void) { if (s_dealt_i != 1) scale_dmg(s_dealt_i, "damage dealt"); return 0; }
/* [insn_hooks] $1570 / $162F / $16E6 / $179D (`ld c,l ; ld b,h ; call $45FD` etc.): HL = an enemy hit on
 * party member 1-4 ($152B / $15EA / $16A1 / $1758, used by every enemy action), before the HP subtraction. */
int mw_dmg_recv(void) { if (s_recv_i != 1) scale_dmg(s_recv_i, "damage received"); return 0; }

/* [insn_hooks] $0C96 (`ld a,($C145)`, the RETREAT handler; resume $0C99): $C145 = the monster's block value
 * 0..127; the party gets away when (random & $7F) >= it, else "THOU ART SURROUNDED!" and the enemy
 * attacks everyone. ALWAYS WORKS = a block value of 0. */
int mw_retreat(void)
{
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] %llu retreat: block value %u%s\n", (unsigned long long)s_frame, sms_read8(0xC145), s_retreat_i ? " -> 0" : "");
    if (!s_retreat_i) return 0;
    g_z80.a = 0;
    return 1;
}

/* [insn_hooks] bank 15 $89AF (the sound driver's frame update; observe only) */
static uint8_t s_last_song;                           /* last song command seen in $DD02 */
static bool is_song(uint8_t c) { return c >= 0x81 && c <= 0x88; }   /* priority $80 in $8B2C ($A7 too: not a song) */
int mw_snd_update(void)
{
    uint8_t c = sms_read8(0xDD03);                           /* the game's request ($8A2E moves it to $DD02) */
    if (is_song(c)) s_last_song = c;
    else if (c >= 0xA8) s_last_song = 0;                     /* $8AC6: >= $A8 = stop all */
    {   /* test: MW_SND_LOG=2 prints every command and which channel slots play afterwards */
        static int on = -1; if (on < 0) { const char *e = getenv("MW_SND_LOG"); on = e && e[0] == '2'; }
        static uint8_t pend; static unsigned long fr; fr++;
        if (on && pend) {
            fprintf(stderr, "[snd2] %lu cmd %02X -> slots:", fr, pend);
            for (int k = 0; k < 9; k++) if (sms_read8((uint16_t)(0xDD0E + 0x20 * k)) & 0x80) fprintf(stderr, " %04X", 0xDD0E + 0x20 * k);
            fprintf(stderr, "\n"); pend = 0;
        }
        if (on && c != 0x80) pend = c;
    }
    bool want = s_fm_i != 0, cur = sms_read8(0xDD00) != 0;
    if (want == cur && fm_attached() == want) return 0;
    Z80State keep = g_z80;                                   /* our call must not disturb the driver */
    fm_set_attached(want);
    sms_write8(0xDD00, want ? 1 : 0);                        /* as the boot code's result */
    sms_io_out(0xF2, want ? 1 : 0);                          /* FM output on / off, as the boot code ($3D22) */
    g_z80.sp = (uint16_t)(g_z80.sp - 2); sms_write16(g_z80.sp, 0x0000);
    call_by_address(0x9294);                                 /* stop all (bank 15 is mapped) */
    uint64_t cyc = g_z80.cyc;
    g_z80 = keep;
    g_z80.cyc = cyc;
    if (s_last_song) sms_write8(0xDD02, s_last_song);        /* started by this update ($8AC6) */
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] sound chip -> %s, song %02X restarted\n", want ? "FM" : "PSG", s_last_song);
    return 0;
}

void mw_on_post_reset(void)
{
    load_config();
    fm_set_attached(s_fm_i);                          /* before the boot code looks for the unit */
    hud_set_turbo_speed(k_ff_vals[s_ff_i]);
    hud_set_title("MIRACLE WARRIORS - OPTIONS");
    hud_set_options(k_opts, (int)(sizeof k_opts / sizeof k_opts[0]));
    hud_set_on_close(on_close);
    {   static bool pages;
        if (!pages) { pages = true;
            for (int i = 0; i <= 100; i++) { snprintf(s_pct_buf[i], sizeof s_pct_buf[i], "%d%%", i); k_pct[i] = s_pct_buf[i]; }
            for (int i = 0; i < N_ENC; i++) {
                snprintf(s_enc_buf[i], sizeof s_enc_buf[i], i == 0 ? "0% (NONE)" : i == 10 ? "100% (ORIGINAL)" : "%d%%", i * 10);
                k_enc[i] = s_enc_buf[i]; }
            for (int i = 0; i < N_MULT; i++) {
                snprintf(s_mult_buf[i], sizeof s_mult_buf[i], i == 0 ? "X0 (NONE)" : i == 1 ? "X1 (ORIGINAL)" : "X%d", i);
                k_mult[i] = s_mult_buf[i]; }
            hud_add_option_page("MULTIPLIERS", k_mult_opts, (int)(sizeof k_mult_opts / sizeof k_mult_opts[0]));
            hud_add_option_page("DISPLAY", k_display_opts, (int)(sizeof k_display_opts / sizeof k_display_opts[0]));
            hud_add_option_page("SOUND", k_sound_opts, (int)(sizeof k_sound_opts / sizeof k_sound_opts[0])); } }
    mw_map_init();                                    /* MAP tab (once) */
    {   static const char *const order[] = { "MAP", "GAMEPLAY", "MULTIPLIERS", "DISPLAY", "SOUND" };
        hud_set_page_order(order, 5); }
    hud_set_open_page(open_page);
    hud_set_panel(mw_map_panel);                      /* map around the party + world map (mw_map.c) */
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
}
void mw_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    mw_map_frame();
    mw_map_test(frame);
    {   /* test: MW_HUD_OPEN=<frame> opens the HUD (window tests: SMS_WINDOW_SHOT + _EXIT; MW_HUD_PAGE = the tab,
           MW_HUD_KEYS = keys for the MAP tab) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("MW_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
    {   /* test: MW_FM_SWITCH=<frame>:<0|1>,... sets SOUND CHIP at that frame (as the HUD would) */
        const char *e = getenv("MW_FM_SWITCH");
        for (const char *q = e; q && *q; ) {
            unsigned long at = strtoul(q, (char **)&q, 10); int v = *q == ':' ? atoi(q + 1) : 0;
            if (at == frame) s_fm_i = v != 0;
            q = strchr(q, ','); if (q) q++;
        } }
    {   /* test: MW_RAM_DUMP=<file> + MW_RAM_EVERY=n appends the 8 KB of RAM every n frames */
        static FILE *f; static int on = -1, every = 60;
        if (on < 0) { const char *e = getenv("MW_RAM_DUMP"), *n = getenv("MW_RAM_EVERY");
            on = e && (f = fopen(e, "wb")) != NULL; if (n) every = atoi(n); if (every < 1) every = 1; }
        if (on && frame % (unsigned)every == 0) {
            for (unsigned a = 0xC000; a < 0xE000; a++) fputc(sms_read8((uint16_t)a), f);
            fflush(f);
        } }
    sound_frame();
}
