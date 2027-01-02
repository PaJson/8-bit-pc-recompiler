/*
 * wb3_form.c - Wonder Boy III: the hero's form (options on the page FORMS; details in Docs/notes/wonder-boy-3.md "Forms").
 *
 *  ALL FORMS       : the six rooms that change his form offer all six, Hu-Man too. (Original: Lizard-Man up to the form after the last dragon beaten.)
 *  CHANGE ANYWHERE : pad X / Y (keys C / V) = the previous / next form wherever he is, at once; the same forms as in the rooms.
 *
 * ROM facts:
 *  - $C24F = form: 0 Hu, 1 Lizard, 2 Mouse, 3 Piranha, 4 Lion, 5 Hawk. $CF5B = the last dragon beaten (0-5).
 *  - The rooms (exit type 17): $49A9 sets $CF6A = 3, the main loop then runs $B6B0 (bank 2): the next form, 1 again after $CF5B + 1 or 5; $B6C3 stores it, $B6CA
 *    changes him (his shots are gone, he flashes, Lizard-Man's flame pictures $1F28, AP / DP / CP $2767). It ends with color program 0, which is right in these rooms only.
 *  - The original has a way to change anywhere, too ($4EEC): with the Tasmanian Sword ($CF66 = 9) a strike in the air makes it the next form of all six while button 2
 *    of the SECOND controller is held ($CF91 = $20; nothing in this program presses it). It forgets his shots, the flame pictures and AP / DP / CP.
 *  - $4746 = a step of the hero, called by the main loop and in the dragon fights; $4751 = he lives. His state ($C260): 0 hit, 1 stands, 2 walks, 3 in the air, 4 crouches, 5 strikes,
 *    6 hangs on a wall (Mouse-Man), 7 at a door, 8 swims / flies / strikes hanging or crouching, 9 Mouse-Man goes round a corner; bit 7 = it has begun. Each form has its own list of states.
 *  - His body (bank 6, the animations): from the line above his feet (y = $C246) up, 13 pixels high and wide for Mouse-Man, 22-28 high and 15 wide for the others, so they need
 *    two blocks where he needs one. Inside a block the game pushes him to the side, out of the world in the end. So a change looks for the nearest place where the new body is free
 *    (Mouse-Man hangs on walls and ceilings) and is refused where there is none: his tunnels.
 *  - Blocks: $CB00, 96 a row, below $10 = solid ($141F; y 16 = the picture's top). In a dragon's chamber ($CF8B) the game asks for none ($16E2).
 *  - The second shot $C300 is the flame while he is Lizard-Man, else a special weapon: one kind taken for the other jumps into data, so it has to go.
 * Test env: WB3_FORM_PRESS=<frame>:1,<frame>:2,... (X / Y pressed there), WB3_LOG=1.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include "hud.h"
#include "sms_runtime.h"
#include "z80_ops.h"

extern void wb3_call(uint16_t addr);                  /* wb3_qol.c */
int wb3_form_all_i, wb3_form_any_i;                   /* ALL FORMS, CHANGE ANYWHERE: 0 off, 1 on */

enum { HU, LIZARD, MOUSE, PIRANHA, LION, HAWK, NFORM };
static const uint8_t k_high[NFORM] = { 23, 28, 13, 22, 26, 23 }, k_half[NFORM] = { 7, 7, 6, 7, 7, 7 };      /* his body: y - high .. y - 1, x - half .. x + half */
static int s_want, s_age;                             /* X / Y was pressed: -1 / 1; frames since */
static uint64_t s_frame;
static bool flog(void) { static int on = -1; if (on < 0) on = getenv("WB3_LOG") != NULL; return on; }

/* the forms the rooms offer */
static bool has(int form) { return wb3_form_all_i || (form != HU && form <= sms_read8(0xCF5B) + 1); }

static bool solid(int x, int y)
{
    if (x < 0 || x >> 8 > sms_read8(0xD01A)) return true;                                   /* (the room's ends) */
    int row = (y - 16) / 16; row = y < 16 ? 0 : row > 10 ? 10 : row;
    return sms_read8((uint16_t)(0xCB00 + 96 * row + x / 16)) < 0x10;
}
static bool fits(int form, int x, int y)
{
    int x1 = x + k_half[form], top = y - k_high[form];
    for (int r = y - 1; ; r = r - 16 > top ? r - 16 : top) {
        for (int c = x - k_half[form]; ; c = c + 16 < x1 ? c + 16 : x1) { if (solid(c, r)) return false; if (c == x1) break; }
        if (r == top) return true;
    }
}
/* the place nearest to (x, y) where his new body is free: never on the other side of a wall, no block fits between the two bodies */
static bool room_for(int form, int *x, int *y)
{
    if (sms_read8(0xCF8B)) return true;
    for (int d = 0; d <= 16; d++)
        for (int a = 0; a <= d && a <= 8; a++)        /* rather up or down than to the side */
            for (int k = 0; k < 4; k++) {
                int nx = *x + (k & 1 ? a : -a), ny = *y + (k & 2 ? a - d : d - a);
                if (fits(form, nx, ny)) { *x = nx; *y = ny; return true; }
            }
    return false;
}

static void no(void) { g_z80.a = 0x1C; wb3_call(0x104B); }                                /* the game's own sound for it (too expensive, wrong password) */
static void change(int form)
{
    int old = sms_read8(0xC24F), st = sms_read8(0xC260), x = sms_read16(0xC243), y = (int16_t)sms_read16(0xC246), x0 = x, y0 = y;
    bool hung = sms_read8(0xC271) != 0;               /* Mouse-Man on a wall or a ceiling */
    bool stood = sms_read8(0xC25B) & 1 && !hung;
    if (!room_for(form, &x, &y)) {
        if (flog()) fprintf(stderr, "[wb3] %llu form %d at %d,%d: no room for %d\n", (unsigned long long)s_frame, old, x0, y0, form);
        no();
        return;
    }
    sms_write16(0xC243, (uint16_t)x); sms_write16(0xC246, (uint16_t)y);
    sms_write8(0xC24F, (uint8_t)form);
    if (old == LIZARD || form == LIZARD) sms_write8(0xC300, 0);
    sms_write8(0xC241, sms_read8(0xC241) & 0xFE);     /* (no strike any more) */
    sms_write8(0xC271, 0);
    if (hung) { sms_write16(0xC248, 0); sms_write16(0xC24A, 0); }                            /* (his speed along the wall) */
    if (stood && y == y0) { if (st != 3) sms_write8(0xC260, 1); }      /* on the ground: he stands, as after a change in the rooms; a jump that begins now (3) does */
    else {                                            /* in the air: the jump goes on */
        sms_write8(0xC260, 0x83); sms_write8(0xC241, sms_read8(0xC241) | 0x10);
        g_z80.a = (uint8_t)(4 + (sms_read8(0xC251) & 1)); wb3_call(0x137C);
    }
    wb3_call(0x1F28);
    wb3_call(0x2767);
    g_z80.a = 0x26; wb3_call(0x104B);                 /* the sound of the rooms */
    if (flog()) fprintf(stderr, "[wb3] %llu form %d at %d,%d -> %d at %d,%d%s%s\n", (unsigned long long)s_frame, old, x0, y0, form, x, y, stood && y == y0 ? "" : " in the air", hung ? " off a wall" : "");
}

/* [insn_hooks] $B6C3: a room changes his form, A = the one he gets */
int wb3_form_room(void)
{
    if (wb3_form_all_i) g_z80.a = (uint8_t)((sms_read8(0xC24F) + 1) % NFORM);
    return 0;
}
/* [insn_hooks] $4751: a step of the hero begins, he lives. Not in the demo, after a hit, at a door, round a corner, in the ending */
int wb3_form_step(void)
{
    int d = s_want, form = sms_read8(0xC24F), st = sms_read8(0xC260) & 15, to = form;
    if (!d || !wb3_form_any_i || !sms_read8(0xCF87) || sms_read8(0xCF5B) > 4 || st == 0 || st == 7 || st == 9) return 0;
    s_want = 0;
    if (form >= NFORM) return 0;
    if (form != HU || wb3_form_all_i) do to = (to + d + NFORM) % NFORM; while (to != form && !has(to));      /* (without ALL FORMS Hu-Man could not come back) */
    Z80State keep = g_z80;
    if (to == form) no(); else change(to);
    keep.cyc = g_z80.cyc; keep.r = g_z80.r; g_z80 = keep;
    return 0;
}

/* every frame: a press waits half a second at most (after a hit, while a room comes up) */
void wb3_form_frame(uint64_t frame)
{
    static uint8_t last;
    uint8_t m = hud_extra_buttons(), rise = (uint8_t)(m & ~last); last = m;
    static const char *test; static bool asked; if (!asked) { asked = true; test = getenv("WB3_FORM_PRESS"); }
    for (const char *p = test; p && *p; ) {
        unsigned long long at = strtoull(p, (char **)&p, 10); int k = *p == ':' ? atoi(p + 1) : 0;
        if (at == frame) rise |= (uint8_t)(k & 3);
        while (*p && *p != ',') p++;
        if (*p) p++;
    }
    s_frame = frame;
    if (rise & (HUD_EXTRA_1 | HUD_EXTRA_2)) { s_want = rise & HUD_EXTRA_2 ? 1 : -1; s_age = 0; }
    else if (s_want && ++s_age > 30) s_want = 0;
}
void wb3_form_init(void) { s_want = 0; }
