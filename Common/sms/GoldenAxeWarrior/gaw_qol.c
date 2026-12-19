/*
 * gaw_qol.c - Golden Axe Warrior options (menu: F1 / gamepad L1; gaw_qol.ini in the game folder or
 * $GAW_QOL_INI). Every option defaults to the original game.
 *
 *  GAMEPLAY page: INFINITE LIFE (hits cost nothing, the hearts are kept full), INFINITE MAGIC (spells and the
 *               magic-draining enemies cost nothing), KEEP HORNS (death costs a quarter of the horns: off =
 *               original), SWORD WIDTH (the sword's swing is wider to both sides), KNOCKBACK (off = a hit does not push
 *               the hero), MAP TELEPORT (from the overworld to a visited town or labyrinth entrance, on the MAP
 *               page), CRYSTAL RETURN (taking a crystal puts the hero back in the labyrinth's start room).
 *  DISPLAY page: FAST FORWARD (speed while TAB / pad R2 is held), SIDE PANEL, MAP REVEAL (gaw_map.c).
 *  MULTIPLIERS: HORNS (the horns enemies drop) x0..x10, DAMAGE DEALT / DAMAGE RECEIVED x0..x10
 *               (x0 received = no damage).
 *  SOUND tab  : MUSIC / SOUND EFFECTS volume (host mixing only). The game has no FM sound (it never
 *               writes port $F2), so there is no SOUND CHIP option.
 *
 * ROM facts (found in the ROM, details in Docs/notes/golden-axe-warrior.md):
 *  - Horns = $C0DD (one byte, the game caps it at 255). Enemy drops are objects: type 7 = one horn
 *    ($28ED: `ld a,($C0DD) ; add a,$01 ; jr nc ; ld a,$FF ; ld ($C0DD),a`), type 8 = five horns
 *    ($2959, `add a,$05`). Shops ($61D5), the 30-horn cost ($2F85) and NPC gifts ($6497) are not
 *    multiplied.
 *  - Death: the continue path ($2626) keeps 3 * (horns / 4) ($262B..$2635: `rrca ; rrca ; and $3F ;
 *    ld b,a ; add a,a ; add a,b`).
 *  - Damage: every object with life (player $C300, enemies $C600 ...; 48 bytes each) gets its hit's
 *    damage in +$1D; the object update ($2768) takes it (`ld c,a` at $277A) and subtracts it from the
 *    life +$18 (three paths: $279B / $27CF / $27DA). Player life = $C318 of max $C0DA (8 per heart).
 *    Hook at $277B: C scaled; the object is the player when IX = $C300.
 *  - Magic = $C0DB of $C0DC (8 per pot). It goes down in three places, each a store `ld ($C0DB),a`:
 *    a spell ($30C9: the cost from the table at HL + ($C0DF & 3); `sub l ; ret c` = not enough, the store
 *    at $30CE) and two enemy types that drain a pot on touch ($4FC2 / $4FE3, stores $4FCA / $4FEB).
 *    Life ($C318) goes down only in the damage code above; everything else that writes it heals.
 *  - Sword: the swing is a second box of the hero object ($C300 +$1C, set by the animation frame): 10 up,
 *    11 down, 12 left, 13 right (bank 2 $8100 + 4n: x offset, width, y offset, height), the same for every
 *    sword. The hit test $2346 (IX = the one hit, IY = the attacker) adds the box to IY's position at
 *    $23B1 (left) / $23B9 (+ width) / $23C1 (top) / $23CA (+ height); the swing is 8 px long ways across.
 *  - Knockback: the hero's hit reaction $37DA (called from his own update when +$1D is set) snaps him to
 *    the 8 px grid ($383B..$384A), ends the swing and the walk, and pushes him 8 px away from the attacker
 *    unless blocked ($386A). The snap must stay: doors need both coordinates on the grid. Enemies are pushed elsewhere ($2818, jump table $2830).
 *  - Room change: what a house exit does ($65E1): `call $18E2` (HL = the room; keeps the killed enemies),
 *    hero Y / X / direction, state $C01D = 8, `jp $0B12` (fade to black, in $DCA0 itself); state 8 ($24B6)
 *    loads the room. $16D0 reloads tiles and colours only when the area changes ($C066 = $0F - area), so
 *    a warp within an area clears $C066. Done
 *    from a hook at $2502, right after the room scripts ($5B5A), where the game's own doors change rooms.
 *  - Crystal: the boss heart's pickup ($2A6B) ends with `jp $1CAF` at $2AA8. A labyrinth is entered at
 *    Y $98, X $80, direction 0 ($6560 / $65A4), room $100 + byte $6589 + $C037.
 *  - Sound driver (bank 6, update $8000 from the frame interrupt): 48-byte channel slots, music
 *    $DE40 / $DE70 / $DEA0 / $DED0, effects $DF00 / $DF30 / $DF60; +0 bit 7 = playing, +1 = the PSG
 *    channel ($80 / $A0 / $C0 / $E0). Every frame the channels a playing effect slot uses get the effect
 *    volume, all others the music volume.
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

extern uint8_t *glue_rom_image(size_t *size);

static const double k_ff_vals[] = { 0.5, 1, 2, 4 };
static const char *const k_ff_names[] = { "X0.5 (SLOW)", "X1", "X2", "X4 (DEFAULT)" };
static int s_ff_i = 3, s_bgm_i = 100, s_sfx_i = 100;
#define N_MULT 11                                     /* multipliers x0 .. x10 (= index) */
static int s_horn_i = 1, s_dealt_i = 1, s_recv_i = 1;
static int s_keep_i;                                  /* KEEP HORNS: 0 original, 1 on */
static int s_life_i, s_magic_i;                       /* INFINITE LIFE / MAGIC: 0 original, 1 on */
static int s_freepay_i;                               /* UNLIMITED HORNS: 0 original, 1 on */
static int s_panel_i;                                 /* SIDE PANEL: 0 off (default), 1 on */
static int s_width_i;                                 /* SWORD WIDTH: k_width_px index, 0 = original */
static const int k_width_px[] = { 0, 4, 8 };          /* added on each side of the swing */
static uint64_t s_frame;
static int s_knock_i;                                 /* KNOCKBACK: 0 original (on), 1 off */
static int s_tp_i;                                    /* MAP TELEPORT: 0 off (original), 1 on */
static int s_cret_i;                                  /* CRYSTAL RETURN: 0 off (original), 1 on */
static int s_tp_room = -1;                            /* requested on the MAP page, done at the next $2502 */
static uint64_t s_cret_at;                            /* the frame the crystal return happens, 0 = none */
static bool s_plus;                                   /* the ROM is Golden Axe Warrior Plus */
#define CRYSTAL_WAIT 60                               /* frames between the pickup and the return */
extern bool gaw_map_tp_spot(int room, int *x, int *y);
extern int gaw_map_reveal;                            /* MAP REVEAL (gaw_map.c): 0 explored, 1 whole map */
extern void gaw_map_init(void), gaw_map_frame(uint64_t frame), gaw_map_hud_closed(void), gaw_map_reveal_changed(void);
extern void gaw_map_panel(uint32_t *b, int w, int h);
static char s_mult_buf[N_MULT][16];
static const char *k_mult[N_MULT];
static char s_pct_buf[101][6];
static const char *k_pct[101];

static bool glog(void) { static int on = -1; if (on < 0) on = getenv("GAW_LOG") != NULL; return on; }

static const char *s_ini = "gaw_qol.ini";
static int clampi(double v, int lo, int hi, int def) { return v < lo ? def : v > hi ? hi : (int)(v + 0.5); }
static void load_config(void)
{
    const char *e = getenv("GAW_QOL_INI"); if (e) s_ini = e;
    FILE *f = fopen(s_ini, "r"); if (!f) return;
    char line[256];
    while (fgets(line, sizeof line, f)) {
        char key[64]; double v;
        if (line[0] == ';' || line[0] == '#' || sscanf(line, " %63[a-z_0-9] = %lf", key, &v) != 2) continue;
        if (!strcmp(key, "music_volume")) s_bgm_i = clampi(v, 0, 100, 0);
        else if (!strcmp(key, "sfx_volume")) s_sfx_i = clampi(v, 0, 100, 0);
        else if (!strcmp(key, "side_panel")) s_panel_i = v != 0;
        else if (s_plus && strcmp(key, "map_reveal") && strcmp(key, "teleport") && strcmp(key, "fast_forward"))
            continue;                                 /* the ROM's own options (life_frame must not act) */
        else if (!strcmp(key, "sword_width")) s_width_i = v >= 8 ? 2 : v >= 4 ? 1 : 0;
        else if (!strcmp(key, "map_reveal")) gaw_map_reveal = v != 0;
        else if (!strcmp(key, "knockback")) s_knock_i = v == 0;
        else if (!strcmp(key, "teleport")) s_tp_i = v != 0;
        else if (!strcmp(key, "crystal_return")) s_cret_i = v != 0;
        else if (!strcmp(key, "keep_horns")) s_keep_i = v != 0;
        else if (!strcmp(key, "infinite_life")) s_life_i = v != 0;
        else if (!strcmp(key, "infinite_magic")) s_magic_i = v != 0;
        else if (!strcmp(key, "unlimited_horns")) s_freepay_i = v != 0;
        else if (!strcmp(key, "horns_multiplier")) s_horn_i = clampi(v, 0, 10, 1);
        else if (!strcmp(key, "damage_dealt"))     s_dealt_i = clampi(v, 0, 10, 1);
        else if (!strcmp(key, "damage_received"))  s_recv_i = clampi(v, 0, 10, 1);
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
    fprintf(f, "; Golden Axe Warrior options (also in game: F1 / gamepad L1).\n");
    fprintf(f, "music_volume     = %-5d ; music volume in percent (0..100)\n", s_bgm_i);
    fprintf(f, "sfx_volume       = %-5d ; sound effects volume in percent (0..100)\n", s_sfx_i);
    if (s_plus) fprintf(f, "; Golden Axe Warrior Plus: the game options and multipliers are the ROM's own (Pause -> OPTIONS).\n");
    if (!s_plus) {
    fprintf(f, "infinite_life    = %-5d ; 0 = original, 1 = hits cost no life and the hearts stay full\n", s_life_i);
    fprintf(f, "infinite_magic   = %-5d ; 0 = original, 1 = spells and magic-draining enemies cost no magic\n", s_magic_i);
    fprintf(f, "unlimited_horns  = %-5d ; 0 = original, 1 = nothing takes your horns (shops, fees, dying)\n", s_freepay_i);
    fprintf(f, "keep_horns       = %-5d ; 0 = original (dying costs a quarter of the horns), 1 = keep all horns\n", s_keep_i);
    fprintf(f, "horns_multiplier = %-5d ; horns dropped by enemies x N (0..10, 1 = original; the game caps horns at 255)\n", s_horn_i);
    fprintf(f, "damage_dealt     = %-5d ; damage the hero deals x N (0..10, 1 = original)\n", s_dealt_i);
    fprintf(f, "damage_received  = %-5d ; damage the hero receives x N (0..10, 1 = original, 0 = none)\n", s_recv_i);
    fprintf(f, "sword_width      = %-5d ; pixels added on each side of the sword's swing (0 = original, 4 or 8)\n", k_width_px[s_width_i]);
    fprintf(f, "knockback        = %-5d ; 1 = original (a hit pushes the hero back), 0 = no push\n", !s_knock_i);
    }
    fprintf(f, "teleport         = %-5d ; 0 = original, 1 = MAP tab: teleport from the overworld to a visited town or labyrinth\n", s_tp_i);
    if (!s_plus) fprintf(f, "crystal_return   = %-5d ; 0 = original, 1 = taking a crystal puts you back at the labyrinth's start\n", s_cret_i);
    fprintf(f, "side_panel       = %d     ; widescreen window with a side panel: the rooms around the hero + the world map (F2 / pad R1)\n", s_panel_i);
    fprintf(f, "map_reveal       = %d     ; maps (MAP tab, side panel): 0 = the explored part, 1 = the whole map\n", gaw_map_reveal);
    fprintf(f, "fast_forward     = %-5g ; speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)\n", k_ff_vals[s_ff_i]);
    safe_fclose(f, s_ini);
}

static unsigned vol_gain(int pct) { double g = pct / 100.0; return (unsigned)(g * g * 256.0 + 0.5); }  /* loudness-like curve */
static void sound_frame(void)
{
    static const uint16_t slots[3] = { 0xDF00, 0xDF30, 0xDF60 };
    bool sfx[4] = { false };
    for (int k = 0; k < 3; k++) {
        if (!(sms_read8(slots[k]) & 0x80)) continue;
        uint8_t c = sms_read8((uint16_t)(slots[k] + 1));
        if (c & 0x80) sfx[(c >> 5) & 3] = true;
    }
    unsigned gb = vol_gain(s_bgm_i), gs = vol_gain(s_sfx_i);
    for (unsigned i = 0; i < 4; i++) psg_set_channel_gain(i, sfx[i] ? gs : gb);
}
static void on_volume_changed(void) { sound_frame(); }
static void on_ff(void) { hud_set_turbo_speed(k_ff_vals[s_ff_i]); }
static void on_close(void) { save_config(); gaw_map_hud_closed(); }
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
static void on_panel_toggled(bool on) { s_panel_i = on; save_config(); }   /* F2 / pad R1 */
static int open_page(void)
{
    const char *t = getenv("GAW_HUD_PAGE");               /* test: the tab the HUD opens on */
    return hud_page_index(t ? t : "MAP");
}

static const char *const k_onoff[] = { "OFF", "ON" };
static const char *const k_keep[] = { "OFF (ORIGINAL)", "ON" };
static const char *const k_reveal[] = { "EXPLORED PART", "WHOLE MAP" };
static const char *const k_width[] = { "OFF (ORIGINAL)", "+4 PIXELS", "+8 PIXELS" };
static const char *const k_knock[] = { "ON (ORIGINAL)", "OFF" };
/* the option pages follow Docs/notes/options-spec.md */
static const HudOption k_travel_opts[] = {   /* TRAVEL */
    { "MAP TELEPORT", k_keep, 2, &s_tp_i, NULL, "From the overworld: zoom a town or labyrinth, then A." },
};
static const HudOption k_helper_opts[] = {   /* HELPERS */
    { "SWORD WIDTH",  k_width, 3, &s_width_i, NULL, "Hit enemies a bit to the side of your swing." },
    { "CRYSTAL RETURN", k_keep, 2, &s_cret_i, NULL, "Back to the labyrinth's start with the crystal." },
};
static const HudOption k_cheat_opts[] = {    /* CHEATS */
    { "INFINITE LIFE",  k_keep, 2, &s_life_i, NULL, "Life never runs out." },
    { "INFINITE MAGIC", k_keep, 2, &s_magic_i, NULL, "Magic never runs out." },
    { "UNLIMITED HORNS", k_keep, 2, &s_freepay_i, NULL, "Buying costs nothing; your horns stay." },
    { "KEEP HORNS",   k_keep, 2, &s_keep_i, NULL, "Keep your horns when you continue." },
    { "KNOCKBACK",    k_knock, 2, &s_knock_i, NULL, "Off: a hit does not push you back." },
};
static const HudOption k_display_opts[] = {
    { "SIDE PANEL",     k_onoff, 2, &s_panel_i, on_panel, "Rooms around you and the world map. Also R1." },
    { "FAST FORWARD",   k_ff_names, 4, &s_ff_i, on_ff, "Speed while R2 (Tab) is held." },
    { "MAP REVEAL",   k_reveal, 2, &gaw_map_reveal, gaw_map_reveal_changed, "The explored part or the whole map." },
};
static const HudOption k_mult_opts[] = {
    { "HORNS",           k_mult, N_MULT, &s_horn_i,  NULL, "Horns dropped by enemies. The game caps at 255." },
    { "DAMAGE DEALT",    k_mult, N_MULT, &s_dealt_i, NULL, "Damage you do." },
    { "DAMAGE RECEIVED", k_mult, N_MULT, &s_recv_i,  NULL, "Damage you take." },
};
static HudOption k_sound_opts[] = {
    { "MUSIC",         k_pct, 101, &s_bgm_i, on_volume_changed, "Volume of the music." },
    { "SOUND EFFECTS", k_pct, 101, &s_sfx_i, on_volume_changed, "Volume of the sound effects." },
};

/* [insn_hooks] $28F0 (`add a,$01`, resume $28F6 = `ld ($C0DD),a`) and $295C (`add a,$05`, resume $2962):
   A = the horns before the pickup; the gain scaled, capped at 255 as the game does */
static int horns(unsigned gain)
{
    if (s_horn_i == 1) return 0;                             /* the original add */
    unsigned v = g_z80.a + gain * (unsigned)s_horn_i;
    if (v > 255) v = 255;
    if (glog()) fprintf(stderr, "[gaw] %llu horns %u + %u x%d -> %u\n", (unsigned long long)s_frame, g_z80.a, gain, s_horn_i, v);
    g_z80.a = (uint8_t)v;
    return 1;
}
int gaw_horn1(void) { return horns(1); }
int gaw_horn5(void) { return horns(5); }

/* [insn_hooks] $262B (`ld a,($C0DD)` of the continue path, resume $2638 = after `ld ($C0DD),a`):
   KEEP HORNS skips the loss of a quarter */
int gaw_death_horns(void)
{
    if (glog()) fprintf(stderr, "[gaw] %llu death: horns %u%s\n", (unsigned long long)s_frame, sms_read8(0xC0DD), s_keep_i ? " kept" : "");
    return s_keep_i || s_freepay_i ? 1 : 0;
}

/* UNLIMITED HORNS. Price checks are `ld a,($C0DD)` then `sub price` ($61D9, $74AE) or `cp price`
   ($6879, $7A7B, $7AA6): [insn_hooks] on those, A = 255 so the check passes (the original compare
   follows). Horns are taken by the stores hooked below, which are skipped: $61EB (`dec (hl)`, the shops'
   count-down), $2F8D (a 30-horn loss), $6514 and $686A (the counting loops of the signed costs; $686A
   also counts gains, C = 1), $A3FA in bank 2 (one horn drained on a timer). */
int gaw_price(void)
{
    if (s_freepay_i) g_z80.a = 0xFF;
    return 0;
}
int gaw_pay(void)
{
    if (s_freepay_i && glog()) fprintf(stderr, "[gaw] %llu horns %u kept\n", (unsigned long long)s_frame, sms_read8(0xC0DD));
    return s_freepay_i;
}
int gaw_pay_step(void) { return g_z80.c == 0xFF ? gaw_pay() : 0; }

/* [insn_hooks] $277B (`bit 6,(ix+3)` after `ld c,a`): C = the damage the object IX takes now */
int gaw_damage(void)
{
    bool hero = g_z80.ix == 0xC300;
    int m = hero ? (s_life_i ? 0 : s_recv_i) : s_dealt_i;
    if (m == 1) return 0;
    unsigned v = g_z80.c * (unsigned)m;
    if (v > 255) v = 255;
    if (glog()) fprintf(stderr, "[gaw] %llu damage %s %u x%d -> %u (life %u)\n", (unsigned long long)s_frame,
                        hero ? "received" : "dealt", g_z80.c, m, v, sms_read8((uint16_t)(g_z80.ix + 0x18)));
    g_z80.c = (uint8_t)v;
    return 0;
}

/* [insn_hooks] $30CE / $4FCA / $4FEB (`ld ($C0DB),a` = magic after a spell / a drain; resume after it):
   INFINITE MAGIC skips the store */
int gaw_magic(void)
{
    if (glog()) fprintf(stderr, "[gaw] %llu magic %u -> %u%s\n", (unsigned long long)s_frame, sms_read8(0xC0DB), g_z80.a, s_magic_i ? " (kept)" : "");
    return s_magic_i ? 1 : 0;
}
/* [insn_hooks] in the hit test $2346: A = one edge of the attack box of the object IY, about to be added up.
   SWORD WIDTH moves the two edges along the swing apart (left / right swings: top and bottom; up / down
   swings: left and right). The length of the swing stays. */
static int sword_edge(bool x_axis, int sign)
{
    if (!s_width_i || g_z80.iy != 0xC300) return 0;
    uint8_t box = sms_read8(0xC31C);
    if (box < 10 || box > 13 || (box < 12) != x_axis) return 0;    /* 10 / 11 = up / down, 12 / 13 = left / right */
    g_z80.a = (uint8_t)(g_z80.a + sign * k_width_px[s_width_i]);
    return 0;                                                      /* the original add follows */
}
int gaw_sword_left(void)   { return sword_edge(true, -1); }
int gaw_sword_right(void)  { return sword_edge(true, 2); }         /* left edge + width: both shifts back + N */
int gaw_sword_top(void)    { return sword_edge(false, -1); }
int gaw_sword_bottom(void) { return sword_edge(false, 2); }

/* [insn_hooks] $386A (the 8 px push of the hero's hit reaction, resume $386D = `ret`): KNOCKBACK off =
   no push. The snap to the 8 px grid before it stays: doors and stairs only work on the grid ($C0A6 bit 4
   = X and Y both multiples of 8), and the hero only leaves a grid line along the way he walks. */
int gaw_knock_push(void)
{
    if (glog()) fprintf(stderr, "[gaw] %llu hit at %u,%u%s\n", (unsigned long long)s_frame, sms_read8(0xC313), sms_read8(0xC311), s_knock_i ? " (not pushed)" : "");
    return s_knock_i;
}

/* MAP TELEPORT and CRYSTAL RETURN */
static void call_game(uint16_t addr)          /* run a game routine from a hook (its RET pops the dummy) */
{
    g_z80.sp = (uint16_t)(g_z80.sp - 2); sms_write16(g_z80.sp, 0x0000);
    call_by_address(addr);
}
static void go_room(int room, int x, int y, int dir)
{
    Z80State keep = g_z80;
    g_z80.h = (uint8_t)(room >> 8); g_z80.l = (uint8_t)room;
    call_game(0x18E2);
    sms_write8(0xC311, (uint8_t)y); sms_write8(0xC313, (uint8_t)x); sms_write8(0xC30A, (uint8_t)dir);
    sms_write8(0xC066, 0);                    /* reload the area: $16D0 skips it (and the colours) otherwise */
    sms_write8(0xC01D, 0x08);
    call_game(0x0B12);
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
}
bool gaw_tp_enabled(void) { return s_tp_i != 0; }
void gaw_tp_request(int room) { s_tp_room = room; }
/* [insn_hooks] $2AA8: the crystal's pickup is done */
int gaw_crystal(void)
{
    if (s_cret_i) s_cret_at = s_frame + CRYSTAL_WAIT;
    if (glog()) fprintf(stderr, "[gaw] %llu crystal of labyrinth %u%s\n", (unsigned long long)s_frame, sms_read8(0xC037), s_cret_i ? " (return)" : "");
    return 0;
}
/* [insn_hooks] $2502 (main loop of state $0C, after the room scripts) */
int gaw_room_tick(void)
{
    bool ok = sms_read8(0xC01D) == 0x0C && sms_read8(0xC300) == 2 && sms_read8(0xC318);
    if (s_tp_room >= 0) {                             /* only from the overworld, checked again here */
        int x, y, to = s_tp_room;
        s_tp_room = -1;
        if (ok && sms_read8(0xC040) == 0 && gaw_map_tp_spot(to, &x, &y)) {
            if (glog()) fprintf(stderr, "[gaw] %llu teleport $%02X -> $%02X at %d,%d\n", (unsigned long long)s_frame, sms_read8(0xC0B9), to, x, y);
            go_room(to, x, y, 1);
        }
        return 0;
    }
    if (s_cret_at && s_frame >= s_cret_at) {
        unsigned lab = sms_read8(0xC037);
        if (sms_read8(0xC040) != 2 || lab < 1 || lab > 10) s_cret_at = 0;    /* left the labyrinth meanwhile */
        else if (ok) {
            s_cret_at = 0;
            size_t n = 0; const uint8_t *r = glue_rom_image(&n);
            if (!r || n <= 0x6589 + lab) return 0;
            if (glog()) fprintf(stderr, "[gaw] %llu crystal return $%03X -> $%03X\n", (unsigned long long)s_frame,
                                sms_read8(0xC0B9) | (sms_read8(0xC0BA) & 1) << 8, 0x100 + r[0x6589 + lab]);
            go_room(0x100 + r[0x6589 + lab], 0x80, 0x98, 0);
        }
    }
    return 0;
}

/* INFINITE LIFE: while playing and the hero is alive (object type 2), the hearts are kept full */
static void life_frame(void)
{
    if (!s_life_i) return;
    uint8_t st = sms_read8(0xC01D), life = sms_read8(0xC318), max = sms_read8(0xC0DA);
    if ((st == 0x0C || st == 0x10 || st == 0x16) && sms_read8(0xC300) == 2 && life && life < max) sms_write8(0xC318, max);
}

/* Golden Axe Warrior Plus (our ROM patch, Patches/sms/GoldenAxeWarrior) has the game options on its own OPTIONS
 * pages: the overlay keeps only what the ROM cannot do (map, teleport, display, sound). Its game.toml has none
 * of the option hooks. */
static const HudOption k_travel_plus[] = {
    { "MAP TELEPORT", k_keep, 2, &s_tp_i, NULL, "From the overworld: zoom a town or labyrinth, then A." },
};
static bool plus_rom(void)
{
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    return rom && n >= 0x40019 && !memcmp(rom + 0x40000, "GOLDEN AXE WARRIOR PLUS\0\1", 25);
}

void gaw_on_post_reset(void)
{
    s_tp_room = -1; s_cret_at = 0;
    s_plus = plus_rom();
    load_config();
    hud_set_turbo_speed(k_ff_vals[s_ff_i]);
    hud_set_title("GOLDEN AXE WARRIOR - OPTIONS");
    if (s_plus) hud_set_options_page("TRAVEL", k_travel_plus, (int)(sizeof k_travel_plus / sizeof k_travel_plus[0]));
    else hud_set_options_page("TRAVEL", k_travel_opts, (int)(sizeof k_travel_opts / sizeof k_travel_opts[0]));
    hud_set_on_close(on_close);
    {   static bool pages;
        if (!pages) { pages = true;
            for (int i = 0; i <= 100; i++) { snprintf(s_pct_buf[i], sizeof s_pct_buf[i], "%d%%", i); k_pct[i] = s_pct_buf[i]; }
            for (int i = 0; i < N_MULT; i++) {
                snprintf(s_mult_buf[i], sizeof s_mult_buf[i], i == 0 ? "X0 (NONE)" : i == 1 ? "X1 (ORIGINAL)" : "X%d", i);
                k_mult[i] = s_mult_buf[i]; }
            if (!s_plus) {
                hud_add_option_page("MULTIPLIERS", k_mult_opts, (int)(sizeof k_mult_opts / sizeof k_mult_opts[0]));
                hud_add_option_page("HELPERS", k_helper_opts, (int)(sizeof k_helper_opts / sizeof k_helper_opts[0]));
                hud_add_option_page("CHEATS", k_cheat_opts, (int)(sizeof k_cheat_opts / sizeof k_cheat_opts[0]));
            }
            hud_add_option_page("DISPLAY", k_display_opts, (int)(sizeof k_display_opts / sizeof k_display_opts[0]));
            hud_add_option_page("SOUND", k_sound_opts, (int)(sizeof k_sound_opts / sizeof k_sound_opts[0])); } }
    gaw_map_init();                                   /* MAP tab (once) */
    {   static const char *const order[] = { "MAP", "MULTIPLIERS", "TRAVEL", "HELPERS", "CHEATS", "DISPLAY", "SOUND" };
        static const char *const order_plus[] = { "MAP", "TRAVEL", "DISPLAY", "SOUND" };
        if (s_plus) hud_set_page_order(order_plus, 4); else hud_set_page_order(order, 7); }
    hud_set_open_page(open_page);
    hud_set_panel(gaw_map_panel);                     /* rooms around the hero + world map (gaw_map.c) */
    hud_set_panel_enabled(s_panel_i != 0);
    hud_set_on_panel_toggle(on_panel_toggled);
}
void gaw_on_frame_post(uint64_t frame)
{
    s_frame = frame;
    gaw_map_frame(frame);
    {   /* test: GAW_HUD_OPEN=<frame> opens the HUD (window tests: SMS_WINDOW_SHOT + _EXIT; GAW_HUD_PAGE = the tab,
           GAW_HUD_KEYS = keys for the MAP tab) */
        static long ho = -2;
        if (ho == -2) { const char *e = getenv("GAW_HUD_OPEN"); ho = e ? atol(e) : -1; }
        if (ho >= 0 && frame == (uint64_t)ho && !hud_is_open()) hud_key(HUD_KEY_TOGGLE);
    }
    {   /* test: GAW_SET=<frame>:<key>=<value>,... changes an option at that frame (as the HUD would) */
        const char *e = getenv("GAW_SET");
        for (const char *q = e; q && *q; ) {
            unsigned long at = strtoul(q, (char **)&q, 10); char key[32] = ""; int v = 0;
            if (*q == ':' && sscanf(q + 1, "%31[a-z_]=%d", key, &v) == 2 && at == frame) {
                if (!strcmp(key, "horns")) s_horn_i = v; else if (!strcmp(key, "dealt")) s_dealt_i = v;
                else if (!strcmp(key, "received")) s_recv_i = v; else if (!strcmp(key, "keep")) s_keep_i = v;
                else if (!strcmp(key, "free")) s_freepay_i = v;
                else if (!strcmp(key, "life")) s_life_i = v; else if (!strcmp(key, "magic")) s_magic_i = v;
                else if (!strcmp(key, "width")) s_width_i = v;
                else if (!strcmp(key, "knock")) s_knock_i = !v; else if (!strcmp(key, "tp")) s_tp_i = v;
                else if (!strcmp(key, "cret")) s_cret_i = v;
                else if (!strcmp(key, "reveal")) { gaw_map_reveal = v; gaw_map_reveal_changed(); }
                else if (!strcmp(key, "panel")) { s_panel_i = v; on_panel(); }
            }
            q = strchr(q, ','); if (q) q++;
        } }
    {   /* test: GAW_TP_TEST=<frame>:<room, hex> = a teleport request */
        static long tf = -2; static unsigned to;
        if (tf == -2) { const char *e = getenv("GAW_TP_TEST"); if (!e || sscanf(e, "%ld:%x", &tf, &to) != 2) tf = -1; }
        if (tf >= 0 && frame == (uint64_t)tf) gaw_tp_request((int)to);
    }
    life_frame();
    sound_frame();
}
