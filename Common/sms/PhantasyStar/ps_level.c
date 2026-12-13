/*
 * ps_level.c - Phantasy Star: MAX LEVEL 99 and MAX MESETA 9,999,999 (both options, default off).
 *
 * The game keeps EXP and Meseta in 16 bits and every stat in one byte. Stats stay bytes (they grow to
 * 255). EXP and Meseta get extra bytes in the saved block, in RAM the game never touches (no
 * instruction of any PS ROM addresses it; the block is copied to the save slot and cleared on New Game):
 *   $C4E3-$C4E6  EXP bits 16-23 of Alis, Myau, Odin, Noah
 *   $C4E7-$C4E9  Meseta reserve: what does not fit into the game's purse $C4E0 (24 bits)
 * With both options off and these bytes zero, every hook leaves the original code alone.
 *
 * Levels 1-30: the game's own thresholds and stats. Levels 31-99: EXP grows from the level-30 value
 * with the last original step (rising slowly) to 1,000,000 at level 99; HP, MP, attack and defense go
 * from their level-30 values in a straight line to what gives 255 at level 99 with the character's best
 * equipment. Spells are those of level 30.
 *
 * Always on: a character gets every level the EXP reaches after a battle (the original gives one, so
 * with an EXP multiplier the church showed a wrapped number), each with its own "level up" text. An EXP
 * that stops at 65535 still has its level check. The Plus ROM does both itself.
 * A level above 30 keeps its stats also with the option off (the original code would read another
 * character's table).
 *
 * The purse $C4E0 stays the game's own 16-bit number: it is filled from the reserve right before the
 * game checks a price (ps_wallet_topup, from ps_pay), and battle / chest money that does not fit goes
 * into the reserve (ps_money_gain). The status window draws 5 digits; where the value needs more, the
 * row is drawn again with 6 or 7 (the label's trailing blank tiles make room, else the label is cut to
 * three letters; the window keeps its size). The side panel shows the total.
 *
 * Hooks (Tools/sms/ps_find_hooks.py): group "exp" ps_exp_add (ps_qol.c -> ps_level_calc_exp), "level"
 * ps_level_stats / ps_level_church, "wallet" ps_money_gain, "big numbers" ps_money_show / ps_num_exp /
 * ps_num_done. The tables are found in the ROM; where one is missing (Korea draws numbers its own way)
 * the options are not offered. Test env: PS_LEVEL_LOG=1.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "sms_runtime.h"
#include "z80_ops.h"

extern uint8_t *glue_rom_image(size_t *size);

#define RAM_STATS    0xC400
#define RAM_MONEY    0xC4E0
#define RAM_EXP_HI   0xC4E3
#define RAM_RESERVE  0xC4E7
#define BIG_MAX      9999999u                  /* 7 digits; the three bytes would hold 16,777,215 */
#define EXP_99       1000000u                  /* threshold of level 99 */

static bool s_ok, s_max99, s_big;
static long s_table, s_items, s_boost;         /* ROM offsets: level tables, ItemData, ItemEquipBoosts */

static int lv_log(void) { static int on = -1; if (on < 0) on = getenv("PS_LEVEL_LOG") != NULL; return on; }

/* first match of a byte pattern ("..", any byte) in the whole ROM image */
static long rom_find(const char *hex, size_t limit)
{
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    int pat[64], np = 0;
    for (const char *p = hex; *p && np < 64; ) {
        while (*p == ' ') p++;
        if (!*p) break;
        pat[np++] = p[0] == '.' ? -1 : (int)strtol((char[3]){ p[0], p[1], 0 }, NULL, 16);
        p += 2;
    }
    if (limit && n > limit) n = limit;
    for (size_t i = 0; rom && i + (size_t)np <= n; i++) {
        int k = 0; while (k < np && (pat[k] < 0 || rom[i + k] == pat[k])) k++;
        if (k == np) return (long)i;
    }
    return -1;
}

void ps_level_init(void)
{
    s_table = rom_find("10 08 08 00 00 00 00 00 14 0a 0b 00 14 00 00 00", 0);
    s_items = rom_find("00 d0 d0 50 d0 20 40 50 50", 0);
    s_boost = rom_find("00 03 04 0c 0a 0a 0a 15 1f 12", 0);
    /* every part must be the kind of code this file knows */
    s_ok = s_table >= 0 && s_items >= 0 && s_boost >= 0
        && rom_find("2a d0 c2 19 30 03 21 ff ff fd 75 .. fd 74 .. d8 fd 7e .. fe 1e c8", 0x8000) >= 0
        && rom_find("dd 7e 00 fd 77 06 fd 6e .. 26 00 11 .. .. 19 7e dd 86 01", 0x8000) >= 0
        && rom_find("eb 2a e0 c4 19 30 03 21 ff ff 22 e0 c4", 0x8000) >= 0
        && rom_find("2a e0 c4 01 10 c0 11 10 27", 0x8000) >= 0
        && rom_find("cf 06 .. 7e d3 be 23 10 fa e1 01 10 c0 11 10 27", 0x8000) >= 0;
}

bool ps_level_available(void) { return s_ok; }
void ps_level_set(bool level99, bool big_wallet) { s_max99 = level99; s_big = big_wallet; }

/* ---- the wider numbers ---- */
static uint16_t rd16(uint16_t a) { return (uint16_t)(sms_read8(a) | (sms_read8((uint16_t)(a + 1)) << 8)); }
static void wr16(uint16_t a, uint16_t v) { sms_write8(a, (uint8_t)v); sms_write8((uint16_t)(a + 1), (uint8_t)(v >> 8)); }
static uint32_t reserve_get(void) { return rd16(RAM_RESERVE) | ((uint32_t)sms_read8(RAM_RESERVE + 2) << 16); }
static void reserve_set(uint32_t v) { wr16(RAM_RESERVE, (uint16_t)v); sms_write8(RAM_RESERVE + 2, (uint8_t)(v >> 16)); }
static uint32_t exp_get(int c) { return rd16((uint16_t)(RAM_STATS + 16 * c + 3)) | ((uint32_t)sms_read8((uint16_t)(RAM_EXP_HI + c)) << 16); }

/* ---- the level curve ---- */
static const uint8_t *row_of(int c, int level)        /* the game's row, level 1..30 */
{
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    return rom + s_table + 240 * c + 8 * (level - 1);
}
static uint32_t threshold(int c, int level)           /* EXP needed to reach `level` (2..99) */
{
    if (level <= 30) { const uint8_t *r = row_of(c, level); return (uint32_t)(r[4] | (r[5] << 8)); }
    const uint8_t *a = row_of(c, 29), *b = row_of(c, 30);
    double t30 = b[4] | (b[5] << 8), step = t30 - (a[4] | (a[5] << 8)), k = level - 30;
    if (step * 69 > EXP_99 - t30) step = (EXP_99 - t30) / 69;
    return (uint32_t)(t30 + step * k + (EXP_99 - t30 - step * 69) * (k * k) / (69.0 * 69.0) + 0.5);
}
/* the largest boost of one equipment kind (0 weapon, 1 armor, 2 shield) character c can wear */
static int best_boost(int c, int kind)
{
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    int best = 0;
    for (int id = 1; id <= 0x20; id++) {
        uint8_t f = rom[s_items + id];
        if ((f & 3) == kind && (f & (0x10 << c)) && rom[s_boost + id] > best) best = rom[s_boost + id];
    }
    return best;
}
/* stat of a level above 30: from the level-30 value straight to `top` at level 99 */
static int grow(int v30, int top, int level)
{
    if (top < v30) top = v30;
    return v30 + ((top - v30) * (level - 30) + 34) / 69;
}

static uint16_t level30_row(int c) { return (uint16_t)(0x8000 + ((s_table + 240 * c + 8 * 29) & 0x3FFF)); }

/* ---- level-up: CalculateExp, at its `add hl,de` (reward + EXP low word) ----
   0 = the original code; 1 = a level-up (resume at its "level up" part); 2 = done, returned */
int ps_level_calc_exp(void)
{
    int c = (g_z80.iy - RAM_STATS) / 16;
    if (c < 0 || c > 3) return 0;
    uint8_t level = sms_read8((uint16_t)(g_z80.iy + 5)), hi = sms_read8((uint16_t)(RAM_EXP_HI + c));
    bool wide = s_ok && (s_max99 || level > 30 || hi);
    uint32_t sum = (uint32_t)z80_hl(&g_z80) + z80_de(&g_z80) + ((uint32_t)hi << 16);
    /* MAX LEVEL 99: EXP stops where level 99 is reached. Option off with a high-level save: nothing grows
       past what is there */
    uint32_t have = (uint32_t)z80_hl(&g_z80) + ((uint32_t)hi << 16);
    uint32_t top = s_ok && s_max99 ? EXP_99 : wide && have > 0xFFFFu ? have : 0xFFFFu;
    if (sum > top) sum = top;
    wr16((uint16_t)(g_z80.iy + 3), (uint16_t)sum);
    if (wide) sms_write8((uint16_t)(RAM_EXP_HI + c), (uint8_t)(sum >> 16));
    int cap = s_ok && s_max99 ? 99 : 30;
    bool up = level < cap && sum >= (s_ok ? threshold(c, level + 1) : (uint32_t)rd16((uint16_t)(g_z80.ix + 4)));
    if (lv_log()) fprintf(stderr, "[level] char %d level %u: exp %u%s\n", c, level, sum, up ? " -> level up" : "");
    if (up) {
        /* the code after `inc level` compares ix+6 / +7 with the known spells: past level 30 give it
           the level-30 row (nothing new to learn). The row is in bank 3, which that code maps in. */
        if (level >= 30) g_z80.ix = level30_row(c);
        return 1;
    }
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
    int cap = s_ok && s_max99 ? 99 : 30;
    if (level >= cap || exp_get(c) < (s_ok ? threshold(c, level + 1) : (uint32_t)rd16((uint16_t)(g_z80.ix + 12)))) return 0;
    if (level < 30) g_z80.ix = (uint16_t)(g_z80.ix + 8);
    else g_z80.ix = level30_row(c);
    if (lv_log()) fprintf(stderr, "[level] char %d level %u: on to %u\n", c, level, level + 1);
    return 1;
}

/* ---- UpdateCharStats, at `ld a,(ix+0)`: the whole body for a level above 30 ---- */
int ps_level_stats(void)
{
    if (!s_ok) return 0;
    int c = (g_z80.iy - RAM_STATS) / 16;
    uint16_t s = g_z80.iy;
    uint8_t level = sms_read8((uint16_t)(s + 5));
    if (c < 0 || c > 3 || level <= 30) return 0;
    if (level > 99) level = 99;
    const uint8_t *r = row_of(c, 30);
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    uint8_t weapon = sms_read8((uint16_t)(s + 10)), armor = sms_read8((uint16_t)(s + 11)), shield = sms_read8((uint16_t)(s + 12));
    int atk = grow(r[1], 255 - best_boost(c, 0), level) + rom[s_boost + weapon];
    int def = grow(r[2], 255 - best_boost(c, 1) - best_boost(c, 2), level) + rom[s_boost + armor] + rom[s_boost + shield];
    sms_write8((uint16_t)(s + 6), (uint8_t)grow(r[0], 255, level));
    sms_write8((uint16_t)(s + 8), (uint8_t)(atk > 255 ? 255 : atk));
    sms_write8((uint16_t)(s + 9), (uint8_t)(def > 255 ? 255 : def));
    sms_write8((uint16_t)(s + 7), (uint8_t)(r[3] ? grow(r[3], 255, level) : 0));
    sms_write8((uint16_t)(s + 14), r[6]);
    sms_write8((uint16_t)(s + 15), r[7]);
    if (lv_log()) fprintf(stderr, "[level] char %d level %u: hp %u mp %u atk %d def %d\n", c, level,
                          sms_read8((uint16_t)(s + 6)), sms_read8((uint16_t)(s + 7)), atk, def);
    g_z80.sp = (uint16_t)(g_z80.sp + 2);           /* the routine's `ret` */
    return 2;
}

/* ---- the church's "you need N more EXP", at its `ld a,(level)`; 1 = HL = N, on to the text ---- */
int ps_level_church(void)
{
    if (!s_ok) return 0;
    int c = (g_z80.iy - RAM_STATS) / 16;
    if (c < 0 || c > 3) return 0;
    uint8_t level = sms_read8((uint16_t)(g_z80.iy + 5));
    if (level >= (s_max99 ? 99 : 30)) return 0;    /* the original then says so itself (level >= 30) */
    if (!s_max99 && !sms_read8((uint16_t)(RAM_EXP_HI + c))) return 0;
    uint32_t need = threshold(c, level + 1), have = exp_get(c);
    need = need > have ? need - have : 0;
    if (lv_log()) fprintf(stderr, "[level] church: char %d level %u needs %u\n", c, level, need);
    z80_set_hl(&g_z80, (uint16_t)(need > 0xFFFF ? 0xFFFF : need));
    return 1;
}

/* ---- Meseta ---- */
/* from ps_pay, HL = the purse about to be compared with a price: fill it from the reserve */
void ps_wallet_topup(void)
{
    uint32_t res = reserve_get();
    uint16_t have = z80_hl(&g_z80);
    if (!res || have == 0xFFFF) return;
    uint32_t t = 0xFFFFu - have;
    if (t > res) t = res;
    reserve_set(res - t);
    wr16(RAM_MONEY, (uint16_t)(have + t));
    if (lv_log()) fprintf(stderr, "[level] pay: purse %u filled to %u, reserve %u, price %u\n", have, have + t, res - t, z80_de(&g_z80));
    z80_set_hl(&g_z80, (uint16_t)(have + t));
}
/* LABEL_297A at `add hl,de` (HL = purse, DE = money received); 1 = HL = the new purse, store it */
int ps_money_gain(void)
{
    uint32_t res = reserve_get();
    if (!s_big && !res) return 0;
    uint32_t have = (uint32_t)z80_hl(&g_z80) + res, total = have + z80_de(&g_z80);
    uint32_t top = s_big ? BIG_MAX : have > 0xFFFFu ? have : 0xFFFFu;   /* option off: keep what is there */
    if (total > top) total = top;
    uint32_t purse = total > 0xFFFFu ? 0xFFFFu : total;
    reserve_set(total - purse);
    z80_set_hl(&g_z80, (uint16_t)purse);
    if (lv_log()) fprintf(stderr, "[level] meseta %u (purse %u)\n", total, purse);
    return 1;
}
uint32_t ps_level_meseta(void) { return rd16(RAM_MONEY) + reserve_get(); }

/* ---- the status window: redraw a row whose value has more than 5 digits ---- */
static struct { bool on; uint16_t vram, label; int bytes; uint32_t value; } s_row;

/* the printers put the label (`ld b,nn` bytes, HL behind them afterwards) and then the digits */
static void row_note(uint16_t vram, uint32_t value)
{
    s_row.on = false;
    if (value <= 0xFFFFu) return;
    s_row.vram = vram; s_row.value = value; s_row.on = true;
}
static int label_bytes(const char *pattern, int at)
{
    long p = rom_find(pattern, 0x8000);
    size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
    return p < 0 ? 0 : rom[p + at];
}
/* the money printer is entered with labels of two widths (the status window's and the shop's), so
   the width is what HL has moved past the label's start (`ld hl,label` of this ROM) */
int ps_money_show(void)                             /* at `ld hl,($C4E0)` */
{
    s_row.on = false;
    if (!s_ok || !reserve_get()) return 0;
    static int label = -1;
    if (label < 0) {
        long p = rom_find("21 .. .. 7e d3 be 23 10 fa 2a e0 c4 01 10 c0", 0x8000);
        size_t n = 0; const uint8_t *rom = glue_rom_image(&n);
        label = p < 0 ? 0 : rom[p + 1] | (rom[p + 2] << 8);
    }
    int bytes = (int)z80_hl(&g_z80) - label;
    if (!label || bytes < 6 || bytes > 40) return 0;
    row_note(z80_de(&g_z80), ps_level_meseta());
    s_row.bytes = bytes; s_row.label = (uint16_t)label;
    return 0;
}
int ps_num_exp(void)                                /* at `pop hl` = the value, screen address below it */
{
    s_row.on = false;
    if (!s_ok) return 0;
    int c = (g_z80.ix - RAM_STATS) / 16;
    if (g_z80.ix < RAM_STATS || c > 3 || g_z80.ix != RAM_STATS + 16 * c) return 0;
    uint16_t value = rd16(g_z80.sp);
    if (value != rd16((uint16_t)(g_z80.ix + 3))) return 0;    /* not the EXP row */
    static int bytes = -1;
    if (bytes < 0) bytes = label_bytes("cf 06 .. 7e d3 be 23 10 fa e1 01 10 c0 11 10 27", 2);
    row_note(rd16((uint16_t)(g_z80.sp + 2)), exp_get(c));
    s_row.bytes = bytes; s_row.label = (uint16_t)(z80_hl(&g_z80) - bytes);
    return 0;
}
int ps_num_done(void)                               /* after a number row: DE = the next row */
{
    if (!s_row.on) return 0;
    s_row.on = false;
    if (z80_de(&g_z80) != (uint16_t)(s_row.vram + 0x40) || s_row.bytes < 6) return 0;
    sms_io_out(0xBF, (uint8_t)s_row.vram);
    sms_io_out(0xBF, (uint8_t)(s_row.vram >> 8));
    /* The row is label tiles + 5 digits + border (two bytes per tile). A longer number takes the
       label's trailing blank tiles; a label without enough of them (PSRP spells "Experience") is cut
       to its first three letters. */
    uint32_t v = s_row.value;
    int digits = v > 999999u ? 7 : v > 99999u ? 6 : 5, tiles = s_row.bytes / 2, blanks = 0;
    while (blanks < tiles - 1 && sms_read8((uint16_t)(s_row.label + 2 * (tiles - 1 - blanks))) == 0xC0) blanks++;
    int keep = tiles - (digits - 5);
    bool cut = digits - 5 > blanks;
    for (int i = 0; i < 2 * keep; i++) {
        if (cut && i >= 2 * 4) sms_io_out(0xBE, (uint8_t)(i & 1 ? 0x10 : 0xC0));   /* border + 3 letters */
        else sms_io_out(0xBE, sms_read8((uint16_t)(s_row.label + i)));
    }
    uint32_t div = digits == 7 ? 1000000u : digits == 6 ? 100000u : 10000u;
    bool lead = true;
    for (int i = 0; i < digits; i++, div /= 10) {
        int d = (int)(v / div % 10);
        if (d || i == digits - 1) lead = false;
        sms_io_out(0xBE, (uint8_t)(lead ? 0xC0 : 0xC1 + d));
        sms_io_out(0xBE, 0x10);
    }
    sms_io_out(0xBE, 0xF3);                         /* the window's right border */
    sms_io_out(0xBE, 0x13);
    return 0;
}
