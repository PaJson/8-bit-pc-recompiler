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
#include "hud.h"
#include "sms_runtime.h"
#include "z80_ops.h"
#include "../Shared/qol.h"

extern uint8_t *glue_rom_image(size_t *size);

#define N_MULT 11                                     /* multipliers x0 .. x10 (= index) */
static int s_horn_i = 1, s_dealt_i = 1, s_recv_i = 1;
static int s_keep_i;                                  /* KEEP HORNS: 0 original, 1 on */
static int s_life_i, s_magic_i;                       /* INFINITE LIFE / MAGIC: 0 original, 1 on */
static int s_freepay_i;                               /* UNLIMITED HORNS: 0 original, 1 on */
static int s_panel_i;                                 /* SIDE PANEL: 0 off (default), 1 on */
static int s_width_i;                                 /* SWORD WIDTH: k_width_px index, 0 = original */
static const double k_width_px[] = { 0, 4, 8 };       /* added on each side of the swing */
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
static bool glog(void) { static int on = -1; if (on < 0) on = getenv("GAW_LOG") != NULL; return on; }

/* every frame the PSG channels a playing effect slot uses get the effect volume, all others the music volume */
static void sound_frame(void)
{
    static const uint16_t slots[3] = { 0xDF00, 0xDF30, 0xDF60 };
    unsigned sfx = 0;
    for (int k = 0; k < 3; k++) {
        if (!(sms_read8(slots[k]) & 0x80)) continue;
        uint8_t c = sms_read8((uint16_t)(slots[k] + 1));
        if (c & 0x80) sfx |= 1u << ((c >> 5) & 3);
    }
    qol_psg_gains(sfx);
}
static void on_volume_changed(void) { sound_frame(); }
static void on_panel(void) { hud_set_panel_enabled(s_panel_i != 0); }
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
/* the options: the F1 pages (Docs/notes/options-spec.md) and gaw_qol.ini (Common/sms/Shared/qol.h). Golden Axe
   Warrior Plus has the game options on its own OPTIONS pages: the overlay keeps only what the ROM cannot do
   (QO_PLUS: teleport, display, sound), and its game.toml has none of the option hooks. */
static QolOpt k_opts[] = {
    { "MULTIPLIERS", { "HORNS", qol_mult, N_MULT, &s_horn_i, NULL, "Horns dropped by enemies. The game caps at 255." },
      "horns_multiplier", QOL_INT(0, 10, 1), "horns dropped by enemies x N (0..10, 1 = original; the game caps horns at 255)", 0 },
    { "MULTIPLIERS", { "DAMAGE DEALT", qol_mult, N_MULT, &s_dealt_i, NULL, "Damage you do." },
      "damage_dealt", QOL_INT(0, 10, 1), "damage the hero deals x N (0..10, 1 = original)", 0 },
    { "MULTIPLIERS", { "DAMAGE RECEIVED", qol_mult, N_MULT, &s_recv_i, NULL, "Damage you take." },
      "damage_received", QOL_INT(0, 10, 1), "damage the hero receives x N (0..10, 1 = original, 0 = none)", 0 },
    { "TRAVEL", { "MAP TELEPORT", k_keep, 2, &s_tp_i, NULL, "From the overworld: zoom a town or labyrinth, then A." },
      "teleport", QOL_BOOL, "0 = original, 1 = MAP tab: teleport from the overworld to a visited town or labyrinth", QO_PLUS },
    { "HELPERS", { "SWORD WIDTH", k_width, 3, &s_width_i, NULL, "Hit enemies a bit to the side of your swing." },
      "sword_width", QOL_FLOOR(k_width_px), "pixels added on each side of the sword's swing (0 = original, 4 or 8)", 0 },
    { "HELPERS", { "CRYSTAL RETURN", k_keep, 2, &s_cret_i, NULL, "Back to the labyrinth's start with the crystal." },
      "crystal_return", QOL_BOOL, "0 = original, 1 = taking a crystal puts you back at the labyrinth's start", 0 },
    { "CHEATS", { "INFINITE LIFE", k_keep, 2, &s_life_i, NULL, "Life never runs out." },
      "infinite_life", QOL_BOOL, "0 = original, 1 = hits cost no life and the hearts stay full", 0 },
    { "CHEATS", { "INFINITE MAGIC", k_keep, 2, &s_magic_i, NULL, "Magic never runs out." },
      "infinite_magic", QOL_BOOL, "0 = original, 1 = spells and magic-draining enemies cost no magic", 0 },
    { "CHEATS", { "UNLIMITED HORNS", k_keep, 2, &s_freepay_i, NULL, "Buying costs nothing; your horns stay." },
      "unlimited_horns", QOL_BOOL, "0 = original, 1 = nothing takes your horns (shops, fees, dying)", 0 },
    { "CHEATS", { "KEEP HORNS", k_keep, 2, &s_keep_i, NULL, "Keep your horns when you continue." },
      "keep_horns", QOL_BOOL, "0 = original (dying costs a quarter of the horns), 1 = keep all horns", 0 },
    { "CHEATS", { "KNOCKBACK", k_knock, 2, &s_knock_i, NULL, "Off: a hit does not push you back." },
      "knockback", QOL_NOT, "1 = original (a hit pushes the hero back), 0 = no push", 0 },
    { "DISPLAY", { "SIDE PANEL", k_onoff, 2, &s_panel_i, on_panel, "Rooms around you and the world map. Also R1." },
      "side_panel", QOL_BOOL, "widescreen window with a side panel: the rooms around the hero + the world map (F2 / pad R1)", QO_PLUS },
    { "DISPLAY", { "FAST FORWARD", qol_ff_names, 4, &qol_ff_i, qol_on_ff, "Speed while R2 (Tab) is held." },
      "fast_forward", QOL_FF, "speed while TAB / pad R2 is held: 0.5, 1, 2 or 4 (pad L2 = x0.5)", QO_PLUS },
    { "DISPLAY", { "MAP REVEAL", k_reveal, 2, &gaw_map_reveal, gaw_map_reveal_changed, "The explored part or the whole map." },
      "map_reveal", QOL_BOOL, "maps (MAP tab, side panel): 0 = the explored part, 1 = the whole map", QO_PLUS },
    { "SOUND", { "MUSIC", qol_pct, 101, &qol_music_i, on_volume_changed, "Volume of the music." },
      "music_volume", QOL_INT(0, 100, 0), "music volume in percent (0..100)", QO_PLUS },
    { "SOUND", { "SOUND EFFECTS", qol_pct, 101, &qol_sfx_i, on_volume_changed, "Volume of the sound effects." },
      "sfx_volume", QOL_INT(0, 100, 0), "sound effects volume in percent (0..100)", QO_PLUS },
};
static QolGame s_qol = {
    .ini = "gaw_qol.ini", .ini_env = "GAW_QOL_INI", .first_page = "TRAVEL", .opts = k_opts, .nopts = QOL_COUNT(k_opts),
    .title = "Golden Axe Warrior options (also in game: F1 / gamepad L1).",
    .plus_note = "Golden Axe Warrior Plus: the game options and multipliers are the ROM's own (Pause -> OPTIONS).",
};
static void on_close(void) { qol_save(&s_qol); gaw_map_hud_closed(); }
static void on_panel_toggled(bool on) { s_panel_i = on; qol_save(&s_qol); }   /* F2 / pad R1 */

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
    g_z80.a = (uint8_t)(g_z80.a + sign * (int)k_width_px[s_width_i]);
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

static bool plus_rom(void)
{
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    return rom && n >= 0x40019 && !memcmp(rom + 0x40000, "GOLDEN AXE WARRIOR PLUS\0\1", 25);
}

void gaw_on_post_reset(void)
{
    s_tp_room = -1; s_cret_at = 0;
    s_plus = s_qol.plus = plus_rom();
    qol_load(&s_qol);
    qol_on_ff();
    hud_set_title("GOLDEN AXE WARRIOR - OPTIONS");
    qol_pages(&s_qol);                                /* (once) */
    hud_set_on_close(on_close);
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
