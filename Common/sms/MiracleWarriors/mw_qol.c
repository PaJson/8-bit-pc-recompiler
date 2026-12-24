/*
 * mw_qol.c - Miracle Warriors options (menu: F1 / gamepad L1; mw_qol.ini in the game folder or
 * $MW_QOL_INI). Every option defaults to the original game.
 *
 *  GAMEPLAY page: WALK SPEED 1X (original) / 2X / 4X; ENCOUNTERS 0..200 % (random battles per step);
 *               RETREAT ORIGINAL / ALWAYS WORKS; FAST FORWARD = speed while TAB / pad R2 is held
 *               (engine hud_set_turbo_speed; LT = x0.5). AUTO BATTLE: mw_auto.c.
 *  MULTIPLIERS: EXP (the level bar, per hit) / GUILDERS / FANGS / CHARACTER POINTS x0..x100 (x1 = original);
 *               DAMAGE DEALT / DAMAGE RECEIVED x0..x10.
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
#include "hud.h"
#include "sms_runtime.h"
#include "z80_ops.h"
#include "audio/ym2413.h"
#include "../Shared/qol.h"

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
extern int mw_auto_i;                                 /* AUTO BATTLE (mw_auto.c): 0 OFF, 1 EVEN, 2 BEST */
extern void mw_auto_frame(void), mw_auto_reset(void);
static uint64_t s_frame;                              /* the emulated frame (mw_on_frame_post) */
static char s_enc_buf[N_ENC][20];
static const char *k_enc[N_ENC];
static int s_panel_i;                                 /* SIDE PANEL: 0 off (default), 1 on */
extern int mw_map_reveal;                             /* MAP REVEAL (mw_map.c): 0 explored, 1 whole map */
extern void mw_map_init(void), mw_map_frame(void), mw_map_test(uint64_t frame), mw_map_hud_closed(void), mw_map_reveal_changed(void);
extern void mw_map_panel(uint32_t *b, int w, int h);

extern uint8_t *glue_rom_image(size_t *size);
static bool s_plus;                                   /* the ROM is Miracle Warriors Plus */

static void sound_frame(void)
{
    static const uint16_t slots[3] = { 0xDDCE, 0xDDEE, 0xDE0E };
    unsigned psg = 0, fm = 0;                         /* bit n: an effect plays on channel n */
    for (int k = 0; k < 3; k++) {
        if (!(sms_read8(slots[k]) & 0x80)) continue;
        uint8_t c = sms_read8((uint16_t)(slots[k] + 1));
        if (c & 0x80) psg |= 1u << ((c >> 5) & 3);
        else if ((c & 0xF0) == 0x10 && (c & 0x0F) < 9) fm |= 1u << (c & 0x0F);
    }
    qol_psg_gains(psg);
    qol_fm_gains(fm);
    {   /* test: MW_SND_LOG=1 prints every change of the effect channel set */
        static int on = -1; static unsigned last;
        if (on < 0) on = getenv("MW_SND_LOG") != NULL;
        unsigned m = psg | fm << 8;
        if (on && m != last) { fprintf(stderr, "[snd] effects on psg %X fm %03X\n", m & 15, m >> 8); last = m; }
    }
}
static void on_volume_changed(void) { sound_frame(); }
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
static int open_page(void)
{
    const char *t = getenv("MW_HUD_PAGE");                /* test: the tab the HUD opens on */
    return hud_page_index(t ? t : "MAP");
}

static const char *const k_walk[] = { "1X (ORIGINAL)", "2X", "4X" };
static const double k_walk_vals[] = { 1, 2, 4 };
static const char *const k_onoff[] = { "OFF", "ON" };
static const char *const k_reveal[] = { "EXPLORED PART", "WHOLE MAP" };
static const char *const k_retreat[] = { "ORIGINAL", "ALWAYS WORKS" };
static const char *const k_auto[] = { "OFF", "EVEN", "BEST" };
static const char *k_chip[] = { "PSG (ORIGINAL)", "FM" };
/* the options: the F1 pages (Docs/notes/options-spec.md) and mw_qol.ini (Common/sms/Shared/qol.h). Miracle
   Warriors Plus has the game options on its own OPTIONS pages: the overlay keeps only what the ROM cannot do
   (QO_PLUS: display, map, sound), and its game.toml has none of the option hooks. */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "EXP", qol_mult, N_MULT, &s_exp_i, NULL, "Battle experience. X1 is the original game." },
      "exp_multiplier", QOL_INT(0, 100, 1), "EXP per hit (the level bar) x N (0..100, 1 = original)", 0 },
    { "MULTIPLIERS", { "GUILDERS", qol_mult, N_MULT, &s_gld_i, NULL, "Battle guilders. X1 is the original game." },
      "guilders_multiplier", QOL_INT(0, 100, 1), "battle guilders reward x N (0..100, 1 = original)", 0 },
    { "MULTIPLIERS", { "FANGS", qol_mult, N_MULT, &s_fang_i, NULL, "Fangs from battles. X1 is the original game." },
      "fangs_multiplier", QOL_INT(0, 100, 1), "battle fangs reward x N (0..100, 1 = original)", 0 },
    { "MULTIPLIERS", { "CHARACTER POINTS", qol_mult, N_MULT, &s_pts_i, NULL, "Character points gained (losses unchanged)." },
      "char_points_multiplier", QOL_INT(0, 100, 1), "character points gained in a battle x N (0..100, 1 = original; losses unchanged)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, N_DMG, &s_dealt_i, NULL, "Damage your party does." },
      "damage_dealt", QOL_INT(0, 10, 1), "damage the party deals x N (0..10, 1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, N_DMG, &s_recv_i, NULL, "Damage your party takes." },
      "damage_received", QOL_INT(0, 10, 1), "damage the party receives x N (0..10, 1 = original, 0 = none)", 0 },
    { "MULTIPLIERS", { "ENCOUNTERS", k_enc, N_ENC, &s_enc_i, NULL, "How often battles start." },
      "encounter_percent", QOL_INT_MUL(0, 200, 10, 10), "random battle chance per step: 100 = original, 50 = half, 0 = none (0..200)", 0 },
    { "TRAVEL", { "WALK SPEED", k_walk, 3, &s_walk_i, NULL, "Faster walking." },
      "walk_speed", QOL_MID(k_walk_vals), "walking speed on the map / in towns: 1 (original), 2 or 4", 0 },
    { "HELPERS", { "AUTO BATTLE", k_auto, 3, &mw_auto_i, NULL, "PAUSE in a battle starts it. EVEN: low levels fight first. BEST: the strongest." },
      "auto_battle", QOL_INT(0, 2, 0), "PAUSE in a battle = the party fights by itself: 0 = off, 1 = EVEN (the lowest level that can win), 2 = BEST (the strongest)", 0 },
    { "HELPERS", { "RETREAT", k_retreat, 2, &s_retreat_i, NULL, "Whether retreating always works." },
      "retreat_always", QOL_BOOL, "RETREAT in battles: 0 = original (a chance per monster), 1 = always works", 0 },
    { "CHEATS", { "UNLIMITED GUILDERS", k_onoff, 2, &s_freegld_i, NULL, "Paying takes no guilders; yours stay." },
      "unlimited_guilders", QOL_BOOL, "1 = paying takes no guilders (what you have stays)", 0 },
    { "CHEATS", { "UNLIMITED FANGS", k_onoff, 2, &s_freefang_i, NULL, "Paying takes no fangs; yours stay." },
      "unlimited_fangs", QOL_BOOL, "1 = paying or exchanging takes no fangs (what you have stays)", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "Map around the party and the world map. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: the map around the party + the world map (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &mw_map_reveal, mw_map_reveal_changed, "The explored part or the whole map." },
      "map_reveal", QOL_BOOL, "maps (MAP tab, side panel): 0 = the explored part, 1 = the whole map", QO_PLUS },
    { "SOUND", { "SOUND CHIP", k_chip, 2, &s_fm_i, NULL, "PSG is the original, FM the Japanese sound unit." },   /* switched in mw_snd_update */
      "fm_sound", QOL_BOOL, "sound chip: 0 = PSG (original: Western consoles have no FM unit), 1 = FM (Japanese FM Sound Unit)", QO_PLUS },
    { "SOUND", { "MUSIC", qol_pct, 101, &qol_music_i, on_volume_changed, "Volume of the music." },
      "music_volume", QOL_INT(0, 100, 0), "music volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND EFFECTS", qol_pct, 101, &qol_sfx_i, on_volume_changed, "Volume of the sound effects." },
      "sfx_volume", QOL_INT(0, 100, 0), "sound effects volume in percent (0..100)", QO_PLUS },
};
static QolGame s_qol = {
    .ini = "mw_qol.ini", .ini_env = "MW_QOL_INI", .first_page = "TRAVEL", .opts = k_opts, .nopts = QOL_COUNT(k_opts),
    .title = "Miracle Warriors options (also in game: F1 / gamepad L1).",
    .plus_note = "Miracle Warriors Plus: the game options and multipliers are the ROM's own (Pause -> OPTIONS).",
};
static void on_close(void) { qol_save(&s_qol); mw_map_hud_closed(); }
static void on_panel_toggled(bool on) { s_panel_i = on; qol_save(&s_qol); }   /* F2 / pad R1 */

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
    if (s_gld_i != 1) scale_bc(s_gld_i, 0xC430, "guilders");
    return 0;
}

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
int mw_price_guilders(void) { return can_pay(s_freegld_i); }
int mw_price_fangs(void)    { return can_pay(s_freefang_i); }
int mw_pay_guilders(void)   { return keep(s_freegld_i, "guilders"); }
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
static unsigned scaled(unsigned v, int mult) { v *= (unsigned)mult; return v > 0xFFFF ? 0xFFFF : v; }
unsigned mw_scale_dealt(unsigned v) { return scaled(v, s_dealt_i); }   /* (also for AUTO BATTLE's estimates) */
unsigned mw_scale_recv(unsigned v)  { return scaled(v, s_recv_i); }
static void scale_dmg(int mult, const char *what)
{
    unsigned hl = (unsigned)g_z80.h << 8 | g_z80.l, v = scaled(hl, mult);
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

static bool plus_rom(void)
{
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    return rom && n >= 0x40017 && !memcmp(rom + 0x40000, "MIRACLE WARRIORS PLUS\0\1", 23);
}

void mw_on_post_reset(void)
{
    s_plus = s_qol.plus = plus_rom();
    qol_load(&s_qol);
    mw_auto_reset();
    fm_set_attached(s_fm_i);                          /* before the boot code looks for the unit */
    qol_on_ff();
    hud_set_title("MIRACLE WARRIORS - OPTIONS");
    {   static bool names;
        if (!names) { names = true;
            for (int i = 0; i < N_ENC; i++) {
                snprintf(s_enc_buf[i], sizeof s_enc_buf[i], "%d%%%s", i * 10, i == 0 ? " (NONE)" : i == 10 ? " (ORIGINAL)" : "");
                k_enc[i] = s_enc_buf[i]; } } }
    qol_pages(&s_qol);                                /* (once) */
    hud_set_on_close(on_close);
    mw_map_init();                                    /* MAP tab (once) */
    {   static const char *const order[] = { "MAP", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "DISPLAY", "SOUND" };
        static const char *const order_plus[] = { "MAP", "TRAVEL", "DISPLAY", "SOUND" };
        if (s_plus) hud_set_page_order(order_plus, 4); else hud_set_page_order(order, 7); }
    hud_set_open_page(open_page);
    hud_set_panel(mw_map_panel);                      /* map around the party + world map (mw_map.c) */
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
}
void mw_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    if (!s_plus) mw_auto_frame();                     /* (the Plus ROM has AUTO BATTLE itself) */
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
