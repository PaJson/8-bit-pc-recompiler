/*
 * mw_auto.c - Miracle Warriors: AUTO BATTLE (OFF / EVEN / BEST) in the PC build of the original game. Miracle Warriors
 * Plus has the same rules in its own code (Patches/sms/MiracleWarriors/miracle_warriors_plus.asm "AUTO BATTLE"): a
 * change here belongs there too. Tools/sms/mw_auto_test.sh compares the two on random battles.
 *
 * What the ROM says (2026-12-24). ATTACK asks for ONE character ($C468 = $8C-$8F -> $0D6C..: $C475 = his attack, $C476 =
 * the enemy's answer: at him, or with $C141 bit 7 / 6 and a chance ($C151 / $C150 of 128) a flame spell on
 * everybody / a sleep spell; who attacks first is a roll). His damage ($1432) = (weapon +$10 + level bonus +$02) less the enemy's
 * defense $C144 %, times 1 to 1 15/256: the same sum for all four, so no enemy is weak against a character. Two
 * exceptions: GUY against the Skeleton (monster $36, $1186) does eight times as much, and one attack in four of MEDI
 * ($11B7, "CRUSHING ATTACK") has the weapon twice. 1 attack in 16 misses, 1 enemy hit in 8. The enemy's hit ($152B) =
 * its attack $C146 less the level's +$04, the shield's +$16 and the armor's +$1C percentages. The experience of a hit
 * goes to the attacker: table $4769[level * 16 + class $C14C], 10 at most, less the higher his level.
 *   EVEN  the lowest level among those who win the fight alone (his least damage, the enemy's hardest hit in every
 *         round) and still learn from this enemy; the same level: the shorter EXP bar. Nobody: as BEST
 *   BEST  the hardest hitter among those who survive the enemy's next hit
 * White monk, traveller, merchant ($C140 bits 7 and 6: killing them costs character points, TALK is possible): TALK; with
 * the points below zero RETREAT (the monk would hit everybody; their retreat value is 0 = it always works).
 * It stops, with a text, before it attacks another enemy that costs points, and when the next hit could kill somebody;
 * the next PAUSE then goes on. PAUSE in a battle starts it (every battle starts by hand), button 1 or 2 takes over.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "sms_runtime.h"
#include "z80_ops.h"

int mw_auto_i;                                        /* AUTO BATTLE: 0 OFF, 1 EVEN, 2 BEST */
extern unsigned mw_scale_dealt(unsigned v), mw_scale_recv(unsigned v);   /* DAMAGE DEALT / RECEIVED (mw_qol.c) */

enum { OFF, EVEN, BEST };
enum { SEEN_POINTS = 1, SEEN_DANGER = 2 };            /* a warning: it costs character points; the next hit could kill */
enum { RETREAT = 0x88, TALK = 0x89, SPELL = 0x8B, ATTACK = 0x8C };   /* choices as the menus leave them in $C468 */
enum { SKELETON = 0x36, TREO_BATTLE = 0x58 };
static bool    s_on;                                  /* the party fights by itself */
static bool    s_pause;                               /* PAUSE was pressed in this battle */
static bool    s_text;                                /* the next text of a spell is ours ($DB00) */
static bool    s_warn_now;                            /* ... and was just shown */
static uint8_t s_seen, s_warn, s_pad;                 /* warnings gone on after; the last one; buttons 1 / 2 a frame ago */

static uint16_t block(int m) { return (uint16_t)(0xC500 + 0x40 * m); }
/* the game's percentage: 16 bits, rounded down */
static unsigned less(unsigned v, uint8_t percent) { return ((v * (uint8_t)(100 - percent)) & 0xFFFF) / 100; }

static unsigned hardest_hit(int m)
{
    uint16_t b = block(m);
    unsigned v = sms_read16(0xC146);
    v = less(v, sms_read8((uint16_t)(b + 0x04)));
    v = less(v, sms_read8((uint16_t)(b + 0x16)));
    v = less(v, sms_read8((uint16_t)(b + 0x1C)));
    return mw_scale_recv(((v * (256 + 15)) & 0xFFFF) / 256);
}
static unsigned power_of(int m)                       /* what the damage formula starts from */
{
    uint16_t b = block(m);
    unsigned level = sms_read16((uint16_t)(b + 0x02)), p = (sms_read16((uint16_t)(b + 0x10)) + level) & 0xFFFF;
    if (m == 1 && sms_read8(0xC15D) == SKELETON) p = (p * 8 + level) & 0xFFFF;
    return p;
}
static unsigned least_damage(int m) { return mw_scale_dealt(less(power_of(m), sms_read8(0xC144))); }

/* able[m]: 0 cannot attack, 1 the next hit could kill him, 2 can; hit[m] = hardest_hit */
static int pick_even(const int *able, const unsigned *hit)
{
    int who = -1;
    unsigned level = 0, bar = 0;
    for (int m = 0; m < 4; m++) {
        uint16_t b = block(m);
        unsigned l = sms_read8((uint16_t)(b + 1)), x = sms_read16((uint16_t)(b + 6)), dmg;
        if (!able[m] || l >= 15 || !sms_read8((uint16_t)(0x4769 + 16 * l + sms_read8(0xC14C)))) continue;
        if (!(dmg = least_damage(m))) continue;
        unsigned rounds = ((sms_read16(0xC142) + dmg - 1) & 0xFFFF) / dmg;
        if (rounds * hit[m] >= sms_read16((uint16_t)(b + 0x0A))) continue;
        if (who >= 0 && (l > level || (l == level && x >= bar))) continue;
        who = m; level = l; bar = x;
    }
    return who;
}
static int pick_best(const int *able, int least)
{
    int who = -1;
    unsigned most = 0;
    for (int m = 0; m < 4; m++) {
        if (able[m] < least) continue;
        unsigned p = power_of(m) * 4;                 /* MEDI: her average with the crushing attack */
        if (m == 2) p += sms_read16((uint16_t)(block(m) + 0x10));
        p &= 0xFFFF;
        if (who >= 0 && p <= most) continue;
        who = m; most = p;
    }
    return who;
}

/* the choice for this round, or 0 and *why = the warning */
int mw_auto_decide(int mode, int seen, int *why)
{
    uint8_t f0 = sms_read8(0xC140);
    if ((f0 & 0xC0) == 0xC0) return sms_read16(0xC436) >= 32000 ? TALK : RETREAT;   /* 32000 = 0 points */

    int able[4], who = -1;
    unsigned hit[4] = { 0, 0, 0, 0 };
    bool weak = false;
    for (int m = 0; m < 4; m++) {
        uint8_t state = sms_read8(block(m));          /* 0 dead or not in the party, bit 6 asleep */
        unsigned hp = sms_read16((uint16_t)(block(m) + 0x0A));
        able[m] = 0;
        if (!state || !hp) continue;
        hit[m] = hardest_hit(m);
        if (hp <= hit[m]) weak = true;
        if (!(state & 0xC0)) able[m] = hp > hit[m] ? 2 : 1;
    }
    *why = SEEN_POINTS;
    if ((f0 & 0x80) && !(seen & SEEN_POINTS)) return 0;
    *why = SEEN_DANGER;
    if (!(seen & SEEN_DANGER) && weak && (sms_read8(0xC141) & 0xC0)) return 0;   /* an attack on everybody */
    if (mode == EVEN) who = pick_even(able, hit);
    if (who < 0) who = pick_best(able, 2);
    if (who < 0 && (seen & SEEN_DANGER)) who = pick_best(able, 1);
    return who < 0 ? 0 : ATTACK + who;
}

/* four lines of 15 in the game's message box: letters A = 1, '\n' = $62, end = $63, '!' $38, '.' $36 */
static void put_text(const char *t)
{
    uint16_t a = 0xDB00;                              /* the game's place for a text it puts together: its number is 0 */
    for (; *t; t++)
        sms_write8(a++, *t == '\n' ? 0x62 : *t == '!' ? 0x38 : *t == '.' ? 0x36 : *t == ' ' ? 0 : (uint8_t)(*t - 'A' + 1));
    sms_write8(a, 0x63);
}

/* [insn_hooks] $0B3A (`call $40F8`: the battle menu; resume $0B3D): answers it in $C468 */
int mw_battle_menu(void)
{
    if (mw_auto_i == OFF) return 0;
    if (!s_on) {
        if (!s_pause) {                               /* by hand: a danger accepted before does not count any more, a */
            s_seen &= SEEN_POINTS;                    /* warning only while the menu after it is open */
            if (!s_warn_now) s_warn = 0;
            s_warn_now = false;
            return 0;
        }
        s_pause = s_warn_now = false;
        s_seen |= s_warn; s_warn = 0;
        s_on = true;
    }
    int why = 0, c = mw_auto_decide(mw_auto_i, s_seen, &why);
    if (getenv("MW_LOG")) fprintf(stderr, "[mw] auto battle: monster %02X HP %u, choice %02X%s\n", sms_read8(0xC15D),
                                  sms_read16(0xC142), c, c ? "" : why == SEEN_POINTS ? " (costs points)" : " (danger)");
    if (!c) {                                         /* SPELL: "WHAT GOOD WILL A SPELL DO NOW?" and the menu again, */
        s_on = false; s_warn = (uint8_t)why;          /* with our text */
        s_warn_now = s_text = true;
        put_text(why == SEEN_POINTS ? "KILLING IT WILL\nCOST THEE FAME!\nPAUSE AGAIN TO\nFIGHT IT."
                                    : "THE NEXT BLOW\nCOULD KILL!\nPAUSE AGAIN TO\nFIGHT ON.");
        c = SPELL;
    }
    sms_write8(0xC468, (uint8_t)c);
    return 1;
}
/* [insn_hooks] $0B59 (`jp $0B14`: no entry of the battle menu; resume $0B85 = the second menu's checks, A = $C468) */
int mw_battle_member(void) { return (g_z80.a & 0xFC) == ATTACK; }
/* [insn_hooks] $0D45 (`ld de,$0003`, resume $0D48): the text of a spell in a battle */
int mw_battle_text(void)
{
    if (!s_text) return 0;
    s_text = false;
    g_z80.d = g_z80.e = 0;
    return 1;
}
/* [insn_hooks] $4132 (observe; `ld a,($C485)` in the menu loop $412F): PAUSE in a menu of a battle works as button 1.
 * They all go back to the battle menu then ($0B14), but for the one with TREO, which it would end */
int mw_menu_pad(void)
{
    if (mw_auto_i != OFF && s_pause && !s_on && sms_read8(0xCD80) && sms_read8(0xC15D) != TREO_BATTLE) sms_write8(0xC485, 0x10);
    return 0;
}
/* [insn_hooks] $0066 (observe; `retn`): PAUSE, which the game ignores */
int mw_pause(void) { s_pause = true; return 0; }

void mw_auto_reset(void) { s_on = s_pause = s_text = s_warn_now = false; s_seen = s_warn = 0; }

/* every frame. The game does not read the pad while its texts and waits run, so the port is read here */
void mw_auto_frame(void)
{
    if (mw_auto_i == OFF) { mw_auto_reset(); return; }
    uint8_t now = (uint8_t)(~sms_io_in(0xDC) & 0x30), pressed = (uint8_t)(now & ~s_pad);
    s_pad = now;
    if (!sms_read8(0xCD80)) mw_auto_reset();          /* no battle */
    else if (s_on && pressed) s_on = false;           /* the player takes over: the menu is back in the next round */
}
