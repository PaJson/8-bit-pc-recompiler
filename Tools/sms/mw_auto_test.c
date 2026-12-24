/* mw_auto_test - AUTO BATTLE of Miracle Warriors Plus (Z80 code in the patched ROM, run by the engine's reference Z80
 * interpreter) against the PC build's C version (Common/sms/MiracleWarriors/mw_auto.c, linked in): the same choice on
 * random battles, and the rules checked against the game's own damage routines ($1432, $152B). Tools/sms/mw_auto_test.sh
 * builds and runs it.
 *   mw_auto_test <patched ROM> <address of AutoDecide> <SEEN: address of AutoSeen> <Options address> [battles=300000] [seed]
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "sms_runtime.h"
#include "z80.h"

int mw_auto_decide(int mode, int seen, int *why);

static uint8_t rom[0x80000], ram[0x2000];
static int bank2 = 16;
Z80State g_z80;
uint8_t sms_read8(uint16_t a) { return a >= 0xC000 ? ram[a & 0x1FFF] : a >= 0x8000 ? rom[bank2 * 0x4000 + (a & 0x3FFF)] : rom[a]; }
void sms_write8(uint16_t a, uint8_t v) { if (a >= 0xC000) ram[a & 0x1FFF] = v; if (a == 0xFFFF) bank2 = v & 31; }
uint8_t sms_io_in(uint8_t p) { (void)p; return 0xFF; }

static uint8_t rd(void *u, uint16_t a) { (void)u; return sms_read8(a); }
static void wr(void *u, uint16_t a, uint8_t v) { (void)u; sms_write8(a, v); }
static uint8_t in(z80 *z, uint8_t p) { (void)z; (void)p; return 0xFF; }
static void out(z80 *z, uint8_t p, uint8_t v) { (void)z; (void)p; (void)v; }
uint8_t sms_test_r(void) { return 0; }

static z80 cpu;
/* run the routine at pc until it returns; false = it did not */
static bool run(uint16_t pc)
{
    cpu.pc = pc; cpu.sp = 0xDFF0;
    wr(NULL, 0xDFF0, 0x0B); wr(NULL, 0xDFF1, 0x00);          /* return to $000B (never executed) */
    for (int i = 0; i < 200000; i++) { if (cpu.pc == 0x000B && cpu.sp == 0xDFF2) return true; z80_step(&cpu); }
    return false;
}

/* the Plus ROM's DAMAGE OUT / IN and INFINITE LIFE, for the C side */
static const int k_dmg[8] = { 1, 2, 4, 6, 8, 10, 0, -1 };
static unsigned opt;                                          /* the settings block's address */
static unsigned scale(unsigned v, uint8_t i)
{
    if (i == 0 || i >= 8) return v;
    if (k_dmg[i] < 0) return (v + 1) / 2;
    v *= (unsigned)k_dmg[i];
    return v > 0xFFFF ? 0xFFFF : v;
}
unsigned mw_scale_dealt(unsigned v) { return scale(v, sms_read8((uint16_t)(opt + 4))); }
unsigned mw_scale_recv(unsigned v)  { return sms_read8((uint16_t)(opt + 10)) == 1 ? 0 : scale(v, sms_read8((uint16_t)(opt + 5))); }

static uint32_t s = 1;
static uint32_t rnd(uint32_t n) { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s % n; }
static const uint8_t k_level_att[16] = { 0, 3, 4, 5, 6, 7, 8, 10, 12, 14, 16, 19, 22, 25, 28, 32 };
static const uint8_t k_level_def[16] = { 0, 2, 5, 9, 12, 16, 19, 23, 26, 30, 33, 37, 40, 44, 47, 50 };
static const uint8_t k_weapon[5] = { 0, 1, 3, 6, 10 };

static void battle(void)
{
    uint8_t id = (uint8_t)rnd(0x59);
    if (rnd(6) == 0) id = 0x36;                               /* the Skeleton: GUY's exception */
    sms_write8(0xC15D, id);
    memcpy(ram + 0x140, rom + 7 * 0x4000 + 0x2D8 + 32 * id, 24);
    if (rnd(3)) { unsigned hp = 1 + rnd(sms_read16(0xC142)); sms_write16(0xC142, (uint16_t)hp); }
    if (rnd(8) == 0) sms_write8(0xC141, 0);                   /* the stone of protection */
    sms_write16(0xC436, (uint16_t)(rnd(2) ? 31990 + rnd(20) : rnd(64001)));
    int same = rnd(3) == 0 ? 1 + (int)rnd(15) : 0;            /* often the same level: the EXP bar decides */
    for (int m = 0; m < 4; m++) {
        uint16_t b = (uint16_t)(0xC500 + 0x40 * m);
        int lv = same ? same : 1 + (int)rnd(15), max = lv == 15 ? 128 : 8 + 8 * lv;
        memset(ram + (b & 0x1FFF), 0, 64);
        if (m && rnd(5) == 0) continue;                       /* not in the party */
        sms_write8(b, rnd(8) == 0 ? 0 : (uint8_t)(1 | (rnd(5) == 0 ? 0x40 : 0)));
        sms_write8((uint16_t)(b + 1), (uint8_t)lv);
        sms_write16((uint16_t)(b + 2), k_level_att[lv]);
        sms_write8((uint16_t)(b + 4), k_level_def[lv]);
        sms_write16((uint16_t)(b + 6), (uint16_t)(rnd(3) ? rnd(128u * (unsigned)lv) : 64));
        sms_write16((uint16_t)(b + 0x0A), (uint16_t)(rnd(3) ? 1 + rnd((unsigned)max) : 1 + rnd(24)));
        sms_write16((uint16_t)(b + 0x0C), (uint16_t)max);
        sms_write16((uint16_t)(b + 0x10), k_weapon[rnd(5)]);
        sms_write8((uint16_t)(b + 0x16), (uint8_t)(10 * rnd(3)));
        sms_write8((uint16_t)(b + 0x1C), (uint8_t)(10 * rnd(3)));
    }
    for (int i = 0; i < 17; i++) sms_write8((uint16_t)(opt + i), 0);
    if (rnd(4) == 0) sms_write8((uint16_t)(opt + 4), (uint8_t)rnd(8));
    if (rnd(4) == 0) sms_write8((uint16_t)(opt + 5), (uint8_t)rnd(8));
    if (rnd(12) == 0) sms_write8((uint16_t)(opt + 10), 1);
}

int main(int argc, char **argv)
{
    if (argc < 5) { fprintf(stderr, "usage: mw_auto_test <patched ROM> <AutoDecide> <AutoSeen> <Options> [battles] [seed]\n"); return 2; }
    FILE *f = fopen(argv[1], "rb");
    if (!f || fread(rom, 1, sizeof rom, f) != sizeof rom) { fprintf(stderr, "cannot read %s\n", argv[1]); return 2; }
    fclose(f);
    uint16_t decide = (uint16_t)strtoul(argv[2], NULL, 16), seen_at = (uint16_t)strtoul(argv[3], NULL, 16);
    opt = (unsigned)strtoul(argv[4], NULL, 16);
    long n = argc > 5 ? atol(argv[5]) : 300000;
    s = argc > 6 ? (uint32_t)strtoul(argv[6], NULL, 0) | 1 : 1;
    z80_init(&cpu);
    cpu.read_byte = rd; cpu.write_byte = wr; cpu.port_in = in; cpu.port_out = out;

    long bad = 0, count[16] = { 0 }, stop_points = 0, stop_danger = 0, guy = 0;
    for (long i = 0; i < n; i++) {
        battle();
        int mode = 1 + (int)rnd(2), seen = (int)rnd(4), why = 0;
        sms_write8((uint16_t)opt, (uint8_t)mode);
        sms_write8(seen_at, (uint8_t)seen);
        uint8_t before[0x2000];
        memcpy(before, ram, sizeof ram);
        int c = mw_auto_decide(mode, seen, &why);
        if (memcmp(before, ram, sizeof ram)) { printf("the C version changed RAM\n"); return 1; }
        bank2 = 16;
        if (!run(decide)) { printf("battle %ld: AutoDecide did not return\n", i); return 1; }
        if (cpu.a != c || (!c && cpu.b != why)) {
            if (bad++ < 5) printf("battle %ld: monster %02X mode %d seen %d: ROM %02X (why %d), C %02X (why %d)\n",
                                  i, ram[0x15D], mode, seen, cpu.a, cpu.b, c, why);
        }
        /* nothing outside our own work bytes may change */
        for (int a = 0; a < 0x1E00; a++) if (before[a] != ram[a]) { printf("AutoDecide wrote $%04X\n", 0xC000 + a); return 1; }
        if (c) count[c & 15]++; else if (why == 1) stop_points++; else stop_danger++;
        if (ram[0x15D] == 0x36 && c == 0x8D) guy++;
    }

    /* the estimates against the game's own routines: every roll of $1432 (damage) and $152B.. (the enemy's hit) lies
       between what AUTO BATTLE takes as the least and the most. The random number: $243A = seed * 5 + $3211 (+ R = 0) */
    long hits = 0, worse = 0, less = 0;
    static const uint16_t enemy_hit[4] = { 0x152B, 0x15EA, 0x16A1, 0x1758 };
    for (long i = 0; i < 20000; i++) {
        battle();
        for (int k = 0; k < 17; k++) sms_write8((uint16_t)(opt + k), 0);
        int m = (int)rnd(4);
        uint16_t b = (uint16_t)(0xC500 + 0x40 * m);
        if (!sms_read8(b)) continue;
        sms_write16((uint16_t)(b + 0x0A), 60000);             /* so that the whole hit is seen */
        sms_write16((uint16_t)(b + 0x0C), 60000);
        sms_write8((uint16_t)(b + 0x18), 0); sms_write8((uint16_t)(b + 0x1E), 0);   /* no worn shield / armor texts */
        sms_write16(0xC455, (uint16_t)rnd(65536));
        unsigned v = sms_read16(0xC146);
        uint8_t pc[3] = { sms_read8((uint16_t)(b + 4)), sms_read8((uint16_t)(b + 0x16)), sms_read8((uint16_t)(b + 0x1C)) };
        for (int k = 0; k < 3; k++) v = v * (100u - pc[k]) / 100;
        unsigned most = v * 271 / 256, least = v;
        /* stop before the HP is taken off: HL = the hit at $1570 + $BF * m (the patch's hook there) */
        static const uint16_t at[4] = { 0x1570, 0x162F, 0x16E6, 0x179D };
        cpu.pc = enemy_hit[m]; cpu.sp = 0xDFF0;
        int k = 0;
        while (cpu.pc != at[m] && k++ < 100000) z80_step(&cpu);
        unsigned got = (unsigned)cpu.h << 8 | cpu.l;
        hits++;
        if (got > most) worse++;
        if (got < least) less++;
    }
    long blows = 0, low = 0, high = 0;
    for (long i = 0; i < 20000; i++) {
        battle();
        int m = (int)rnd(4);
        uint16_t b = (uint16_t)(0xC500 + 0x40 * m);
        unsigned w = sms_read16((uint16_t)(b + 0x10)), l = sms_read16((uint16_t)(b + 2)), p = w + l;
        cpu.h = (uint8_t)(w >> 8); cpu.l = (uint8_t)w; cpu.d = (uint8_t)(l >> 8); cpu.e = (uint8_t)l;
        sms_write16(0xC455, (uint16_t)rnd(65536));
        cpu.pc = 0x1432; cpu.sp = 0xDFF0;
        int k = 0;
        while (cpu.pc != 0x145A && k++ < 100000) z80_step(&cpu);
        unsigned got = (unsigned)cpu.h << 8 | cpu.l, least = p * (100u - sms_read8(0xC144)) / 100;
        blows++;
        if (got < least) low++;
        if (got > least * 271 / 256) high++;
    }
    printf("%ld battles: %ld differ. Choices: retreat %ld, talk %ld, hero %ld, GUY %ld (%ld at the Skeleton), MEDI %ld, TREO %ld, "
           "warnings: points %ld, danger %ld\n", n, bad, count[8], count[9], count[12], count[13], guy, count[14], count[15],
           stop_points, stop_danger);
    printf("the game's own routines: %ld enemy hits, %ld above the estimate, %ld below its base; %ld blows, %ld below the "
           "estimate, %ld above its largest roll\n", hits, worse, less, blows, low, high);
    return bad || worse || less || low || high;
}
