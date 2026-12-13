/*
 * ps_level.c - Phantasy Star: every level the EXP reaches (always on, no option).
 *
 * The original gives a character one level per battle, so with an EXP multiplier the EXP runs past the next
 * thresholds (the church then shows a wrapped number), and an EXP sum over 65535 is stored as 65535 and
 * skips the level check, for good once the EXP is there. Here every level the EXP reaches is given, each
 * with its own "level up" text, and the check runs at 65535 too. Thresholds and stats are the game's own
 * (30 levels). The Plus ROM does both itself.
 *
 * Hooks (Tools/sms/ps_find_hooks.py, group "exp"): ps_exp_add (ps_qol.c -> ps_level_calc_exp) and
 * ps_level_next. Test env: PS_LEVEL_LOG=1.
 */
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include "sms_runtime.h"
#include "z80_ops.h"

#define RAM_STATS  0xC400
#define MAX_LEVEL  30

static int lv_log(void) { static int on = -1; if (on < 0) on = getenv("PS_LEVEL_LOG") != NULL; return on; }
static uint16_t rd16(uint16_t a) { return (uint16_t)(sms_read8(a) | (sms_read8((uint16_t)(a + 1)) << 8)); }

/* ---- level-up: CalculateExp, at its `add hl,de` (reward + EXP); IX = the next level's row, +4 = the EXP it
   needs. 0 = the original code; 1 = a level-up (resume at its "level up" part); 2 = done, returned */
int ps_level_calc_exp(void)
{
    int c = (g_z80.iy - RAM_STATS) / 16;
    if (c < 0 || c > 3) return 0;
    uint8_t level = sms_read8((uint16_t)(g_z80.iy + 5));
    uint32_t sum = (uint32_t)z80_hl(&g_z80) + z80_de(&g_z80);
    if (sum > 0xFFFFu) sum = 0xFFFFu;
    sms_write8((uint16_t)(g_z80.iy + 3), (uint8_t)sum);
    sms_write8((uint16_t)(g_z80.iy + 4), (uint8_t)(sum >> 8));
    bool up = level < MAX_LEVEL && sum >= rd16((uint16_t)(g_z80.ix + 4));
    if (lv_log()) fprintf(stderr, "[level] char %d level %u: exp %u%s\n", c, level, sum, up ? " -> level up" : "");
    if (up) return 1;
    g_z80.sp = (uint16_t)(g_z80.sp + 2);           /* the routine's `ret` */
    return 2;
}

/* ---- the next level: CalculateExp, at the spell check after `inc level` (`ld a,(ix+6)`) ----
   1 = the EXP reaches another level: back to the "level up" part (its text and `inc level` again), IX on
   that level's row; 0 = on to the spell check, which then covers all the levels gained */
int ps_level_next(void)
{
    int c = (g_z80.iy - RAM_STATS) / 16;
    if (c < 0 || c > 3) return 0;
    uint8_t level = sms_read8((uint16_t)(g_z80.iy + 5));
    if (level >= MAX_LEVEL || rd16((uint16_t)(g_z80.iy + 3)) < rd16((uint16_t)(g_z80.ix + 12))) return 0;
    g_z80.ix = (uint16_t)(g_z80.ix + 8);
    if (lv_log()) fprintf(stderr, "[level] char %d level %u: on to %u\n", c, level, level + 1);
    return 1;
}
