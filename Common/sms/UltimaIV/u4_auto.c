/*
 * u4_auto.c - Ultima IV: AUTO BATTLE (OFF / FIGHT ALL / SPARE HARMLESS), found in the ROM 2026-12-25; details in
 * Docs/notes/ultima-iv.md "Battles".
 *
 * It only chooses: a step, whom to attack, or to pass. The hooks hand that to the game as if it came from the pad, and the
 * game does the rest (menus, missiles, hits, damage, virtues). PAUSE in a battle starts it (every battle starts by hand),
 * button 1 or 2 or PAUSE takes over.
 *
 * A battle (bank 3): 11 x 11 squares, $D800 = the ground, $D900 = what is seen (2 bytes each). Heroes on the field $C8B9 +
 * 5 n: x, y, tile (0 = gone), .., the enemy aimed at last; enemies $C839 + 8 n (16): x, y, .., +4 HP, +5 tile (0 = none);
 * the hero whose turn it is $C97F. Weapons by range ($A292): 0 = the 8 squares around, but the halberd (10) only the ring
 * two squares away ($A2A2 / $A2B3); others fly that many steps of 4 pixels (a third of a square) in the direction $2BFE
 * gives, over heroes, until an enemy or something high is in the way ($A190).
 * Rules:
 *   - attack: of the enemies that can be hit from here the one with the fewest HP. A dagger is not thrown (it is lost then).
 *   - else one step towards the nearest square from which somebody can be hit; around poison, fire, lava and swamps if there
 *     is another way; never off the field.
 *   - SPARE HARMLESS: from creatures that are not evil ($430A: rats, bats, spiders, snakes ..., people) the party walks off
 *     the field. The game rewards that (Compassion and Justice +2, $9F15); leaving evil ones costs Valor. Not in the rooms of
 *     a dungeon, and not while somebody sleeps: he would be left behind alone.
 *   - It stops, with a text, when the hero whose turn it is has less than a quarter of his HP, and when nothing happens any
 *     more (nobody can reach anybody). PAUSE goes on, the danger then counts as accepted for this battle.
 * Test env: U4_AUTO=1 (every battle starts by itself, nothing stops it), U4_AUTO_LOG=1.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "hud.h"
#include "sms_runtime.h"
#include "z80_ops.h"

int u4_auto_i;                                        /* AUTO BATTLE: 0 OFF, 1 FIGHT ALL, 2 SPARE HARMLESS */

enum { OFF, FIGHT, SPARE };
enum { UP = 1, DOWN = 2, LEFT = 4, RIGHT = 8, PASS = 0x10, MENU = 0x20 };       /* the pad as the game keeps it */
enum { N = 11, NFOE = 16, FAR = 9999 };
enum { DAGGER = 2, HALBERD = 10 };
typedef struct { int x, y, hp, i; } Foe;

static bool     s_battle, s_on;                       /* in a battle; the party fights by itself */
static int      s_aim = -1;                           /* the enemy to attack (the menu and the aiming answer it) */
static uint8_t  s_ok;                                 /* heroes whose danger was accepted */
static int      s_idle;                               /* turns in a row without a step or an attack */
static int      s_rounds;                             /* rounds since an enemy lost HP */
static unsigned s_foe_hp;
static char     s_msg[48];
static int      s_msg_n;                              /* frames the text stays */
static Foe      s_foe[NFOE];
static int      s_nfoe;

static bool env(const char *n) { const char *e = getenv(n); return e && *e && *e != '0'; }
static bool alog(void) { static int on = -1; if (on < 0) on = env("U4_AUTO_LOG"); return on; }
static bool test_on(void) { static int on = -1; if (on < 0) on = env("U4_AUTO"); return on; }
static unsigned rd8(int a) { return sms_read8((uint16_t)a); }
static unsigned rd16(int a) { return rd8(a) | rd8(a + 1) << 8; }
static bool in_rom(int a, int n, unsigned t) { for (int i = 0; i < n; i++) if (rd8(a + i) == t) return true; return false; }
static bool on_field(int x, int y) { return x >= 0 && y >= 0 && x < N && y < N; }
static unsigned ground(int x, int y) { return rd8(0xD800 + (y * N + x) * 2); }
static bool walkable(unsigned t) { return in_rom(0x3EC8, 0x27, t); }
static bool harmful(unsigned t) { return t == 0x03 || (t >= 0x44 && t <= 0x47) || t == 0x4C; }      /* swamp, fields, lava */
static bool slow(unsigned t) { return t == 0x05 || t == 0x06 || t == 0x07; }                         /* a step can fail ($3EEF) */
static int foe_at(int x, int y) { for (int k = 0; k < s_nfoe; k++) if (s_foe[k].x == x && s_foe[k].y == y) return k; return -1; }
static bool hero_at(int x, int y)
{
    for (int n = 0; n < 8; n++) { int p = 0xC8B9 + 5 * n; if (rd8(p + 2) && (int)rd8(p) == x && (int)rd8(p + 1) == y) return true; }
    return false;
}

/* a missile from (x, y) at (tx, ty), as the game flies it: the enemy it hits (index into s_foe), -1 = nobody */
static int flight(int x, int y, int tx, int ty, int steps)
{
    int dx = tx - x, dy = ty - y, ax = abs(dx), ay = abs(dy);
    bool steep = ay >= ax;                            /* $2BFE: the shorter side / the longer one in 1/64, then sine and cosine */
    int hi = steep ? ay : ax, a = steep ? ax : ay, e = 0;
    if (!hi) return -1;
    for (int i = 0; i < 6; i++) { a *= 2; e *= 2; if (a >= hi) { a -= hi; e++; } }
    int lo = (int)rd8(0x2C7C + e) * 4, full = (int)rd8(0x2CBD + e) * 4, px = x * 12 * 256, py = y * 12 * 256;
    int vx = steep ? lo : full, vy = steep ? full : lo;
    if (dx < 0) vx = -vx;
    if (dy < 0) vy = -vy;
    for (int n = 0; n < steps; n++) {
        px += vx; py += vy;
        int sx = ((px >> 8) + 6) / 12, sy = ((py >> 8) + 6) / 12;
        if ((px >> 8) + 6 < 0 || (py >> 8) + 6 < 0 || !on_field(sx, sy)) return -1;
        int k = foe_at(sx, sy);
        if (k >= 0) return k;
        unsigned t = ground(sx, sy);
        if (!walkable(t) && !in_rom(0x3989, 8, t)) return -1;
    }
    return -1;
}
/* from (x, y) with weapon w: the enemy to aim at (index into s_foe), -1 = nobody can be hit */
static int target(int w, int x, int y)
{
    int best = -1, bhp = 0, bd = 0, steps = w == DAGGER ? 0 : (int)rd8(0xA292 + w);
    for (int k = 0; k < s_nfoe; k++) {
        const Foe *f = &s_foe[k];
        int d = abs(f->x - x) > abs(f->y - y) ? abs(f->x - x) : abs(f->y - y), hit = k;
        if (!steps) { if (d != (w == HALBERD ? 2 : 1)) continue; }
        else if ((hit = flight(x, y, f->x, f->y, steps)) < 0) continue;
        int hp = s_foe[hit].hp;
        if (best < 0 || hp < bhp || (hp == bhp && d < bd)) { best = k; bhp = hp; bd = d; }
    }
    return best;
}
/* the key of the first step on the cheapest way from (hx, hy) to a square from which weapon w hits somebody (w < 0: to the
   field's edge), 0 = there is none */
static int way(int hx, int hy, int w)
{
    static const int DX[4] = { 0, 0, -1, 1 }, DY[4] = { -1, 1, 0, 0 }, KEY[4] = { UP, DOWN, LEFT, RIGHT };
    int cost[N][N], first[N][N]; bool done[N][N] = { { false } };
    for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) { cost[y][x] = FAR; first[y][x] = 0; }
    cost[hy][hx] = 0;
    for (;;) {
        int bx = -1, by = -1;
        for (int y = 0; y < N; y++) for (int x = 0; x < N; x++)
            if (!done[y][x] && cost[y][x] < FAR && (bx < 0 || cost[y][x] < cost[by][bx])) { bx = x; by = y; }
        if (bx < 0) return 0;
        done[by][bx] = true;
        bool here = bx == hx && by == hy;
        if (!here && (w < 0 ? bx == 0 || by == 0 || bx == N - 1 || by == N - 1 : target(w, bx, by) >= 0) && !hero_at(bx, by)) return first[by][bx];
        for (int k = 0; k < 4; k++) {
            int x = bx + DX[k], y = by + DY[k];
            if (!on_field(x, y) || done[y][x] || foe_at(x, y) >= 0) continue;
            unsigned t = ground(x, y);
            bool h = hero_at(x, y);
            if (!walkable(t) || (h && here)) continue;
            int c = cost[by][bx] + (harmful(t) ? 15 : slow(t) ? 2 : 1) + (h ? 4 : 0);    /* (another hero may have moved on by then) */
            if (c < cost[y][x]) { cost[y][x] = c; first[y][x] = here ? KEY[k] : first[by][bx]; }
        }
    }
}
static bool battle_state(void) { unsigned st = rd8(0xC600) & 0x7F; return st >= 0x14 && st <= 0x16; }      /* $16 = a dungeon's room */
static bool evil(void)                                /* the enemies' leader, as $430A decides */
{
    unsigned t = rd8(0xC97D);
    return t >= 0x80 && !in_rom(0x431E, 6, t);
}
static bool may_spare(void)
{
    if (u4_auto_i != SPARE || evil() || rd8(0xC99F) == 5) return false;
    for (int n = 0; n < (int)rd8(0xC957) && n < 8; n++) if (rd8(0xC8B9 + 5 * n + 2) && rd8(0xC751 + 29 * n + 28) == 'S') return false;
    return true;
}
static void take_over(const char *t)                  /* the player's turn; t = why, NULL = he wanted it */
{
    s_on = false; s_aim = -1; s_idle = s_rounds = 0;
    if (t) { snprintf(s_msg, sizeof s_msg, "%s", t); s_msg_n = 300; }
    if (alog()) fprintf(stderr, "[u4_auto] off: %s\n", t ? t : "by the player");
}
/* the hero's turn: the key to press (MENU = attack s_foe[s_aim]) */
static int decide(void)
{
    int h = (int)rd8(0xC97F), pos = 0xC8B9 + 5 * h, rec = 0xC751 + 29 * h, x = (int)rd8(pos), y = (int)rd8(pos + 1), w = (int)rd8(rec + 11) & 15;
    unsigned hp = rd16(rec), top = rd16(rec + 2);
    s_nfoe = 0;
    for (int i = 0; i < NFOE; i++) {
        int f = 0xC839 + 8 * i;
        if (rd8(f + 5)) s_foe[s_nfoe++] = (Foe){ (int)rd8(f), (int)rd8(f + 1), (int)rd8(f + 4), i };
    }
    if (!s_nfoe) { take_over(NULL); return 0; }       /* a dungeon room is empty: where to go is the player's choice */
    if (may_spare()) {
        int k = x == 0 ? LEFT : x == N - 1 ? RIGHT : y == 0 ? UP : y == N - 1 ? DOWN : way(x, y, -1);
        if (k) return k;
    } else {
        if (hp * 4 < top && !(s_ok >> h & 1) && !test_on()) {
            char t[48], name[14]; int n = 0;
            for (; n < 13 && rd8(rec + 13 + n) >= 32; n++) name[n] = (char)rd8(rec + 13 + n);
            name[n] = 0;
            snprintf(t, sizeof t, "%s IS BADLY HURT. PAUSE: GO ON", name);
            take_over(t);
            s_ok |= (uint8_t)(1u << h);
            return 0;
        }
        int k = target(w, x, y);
        if (k >= 0) { s_aim = k; return MENU; }
        k = way(x, y, w);
        if (k) return k;
    }
    return PASS;
}

/* ---- hooks ---- */
/* bank 3 $9D37: a round begins (observe) */
int u4_auto_round(void)
{
    if (!s_battle) {
        s_battle = true; s_on = test_on() && u4_auto_i != OFF;
        s_ok = 0; s_idle = s_rounds = 0; s_foe_hp = 0;
        if (alog()) fprintf(stderr, "[u4_auto] battle: leader %02X %s\n", rd8(0xC97D), evil() ? "evil" : "harmless");
    }
    unsigned hp = 0;
    for (int i = 0; i < NFOE; i++) if (rd8(0xC839 + 8 * i + 5)) hp += 1000 + rd8(0xC839 + 8 * i + 4);
    if (hp != s_foe_hp) { s_foe_hp = hp; s_rounds = 0; } else s_rounds++;
    return 0;
}
/* bank 3 $9DBF: the battle is over (observe) */
int u4_auto_end(void)
{
    if (alog() && s_battle) {
        int here = 0, foes = 0; unsigned hp = 0;
        for (int n = 0; n < 8; n++) { here += rd8(0xC8B9 + 5 * n + 2) != 0; if (n < (int)rd8(0xC957)) hp += rd16(0xC751 + 29 * n); }
        for (int i = 0; i < NFOE; i++) foes += rd8(0xC839 + 8 * i + 5) != 0;
        fprintf(stderr, "[u4_auto] over: %d heroes on the field, %d enemies, the party's HP %u\n", here, foes, hp);
    }
    s_battle = s_on = false; s_aim = -1;
    return 0;
}
/* bank 3 $9D8E `ld a,($C0B0)`: the prompt of the hero whose turn it is */
int u4_auto_turn(void)
{
    if (!s_on || u4_auto_i == OFF) return 0;
    if (rd8(0xC0AF) & 0x30) { take_over(NULL); g_z80.a = 0; return 1; }              /* this press only takes over */
    if ((s_idle >= 16 || s_rounds >= 30) && !test_on()) { take_over("NOBODY GETS AT THEM. PAUSE: GO ON"); g_z80.a = 0; return 1; }
    int k = decide();
    s_idle = k == PASS ? s_idle + 1 : 0;
    if (alog()) {
        static const struct { int k; const char *t; } name[] = { { UP, "up" }, { DOWN, "down" }, { LEFT, "left" }, { RIGHT, "right" }, { PASS, "pass" }, { MENU, "attack" } };
        const char *t = "-"; int p = 0xC8B9 + 5 * (int)rd8(0xC97F);
        for (int i = 0; i < 6; i++) if (name[i].k == k) t = name[i].t;
        fprintf(stderr, "[u4_auto] hero %u at %u,%u: %s\n", rd8(0xC97F) + 1, rd8(p), rd8(p + 1), t);
    }
    g_z80.a = (uint8_t)k;
    return 1;
}
/* bank 3 $A092: the command menu waits: Attack (its first row). Not at $A08F, the CALL that pauses until the next frame: the code
   behind it is a routine of its own, and the address to go on at must be in the same one */
int u4_auto_menu(void)
{
    if (!s_on || s_aim < 0) return 0;
    sms_write8((uint16_t)(g_z80.ix + 0x1A), 0);
    return 1;                                         /* on at $A09E: chosen */
}
/* bank 3 $A0DE `call $7E06`: the player would aim now; the answer is ix+$20 / +$21 = the square, ix+8 = the enemy (a blow
   takes him from there, a missile finds its own), no carry */
int u4_auto_aim(void)
{
    if (!s_on || s_aim < 0) return 0;
    const Foe *f = &s_foe[s_aim];
    sms_write8((uint16_t)(g_z80.ix + 0x20), (uint8_t)f->x);
    sms_write8((uint16_t)(g_z80.ix + 0x21), (uint8_t)f->y);
    sms_write8((uint16_t)(g_z80.ix + 0x08), (uint8_t)f->i);
    sms_write8((uint16_t)(0xC8B9 + 5 * rd8(0xC97F) + 4), (uint8_t)f->i);             /* (where aiming by hand starts next time) */
    g_z80.f &= (uint8_t)~Z80_FLAG_C;
    if (alog()) {
        int h = (int)rd8(0xC97F), w = (int)rd8(0xC751 + 29 * h + 11) & 15, x = (int)rd8(0xC8B9 + 5 * h), y = (int)rd8(0xC8B9 + 5 * h + 1);
        int steps = w == DAGGER ? 0 : (int)rd8(0xA292 + w), hit = steps ? flight(x, y, f->x, f->y, steps) : s_aim;
        fprintf(stderr, "[u4_auto] aims at enemy %d (weapon %d), will hit %d\n", f->i, w, hit < 0 ? -1 : s_foe[hit].i);
    }
    s_aim = -1;
    return 1;
}
/* bank 3 $A1B7 (observe; A = the enemy the attack reached): only for the log */
int u4_auto_hit(void)
{
    if (alog()) fprintf(stderr, "[u4_auto] reached enemy %d\n", g_z80.a);
    return 0;
}
/* $0066: PAUSE. In a battle, with the option on, it starts or stops AUTO BATTLE instead of stopping the game */
int u4_auto_pause(void)
{
    if (!s_battle || u4_auto_i == OFF || !battle_state()) return 0;
    if (s_on) take_over(NULL);
    else {
        s_on = true; s_msg_n = 0; s_idle = s_rounds = 0;
        if (alog()) fprintf(stderr, "[u4_auto] on\n");
    }
    return 1;                                         /* on at the RETN */
}

void u4_auto_reset(void) { s_battle = s_on = false; s_aim = -1; s_msg_n = 0; }
void u4_auto_frame(void)                              /* every frame: button 1 or 2 takes over, also while something moves */
{
    if (s_battle && !battle_state()) u4_auto_reset();                               /* a game was loaded, or the like */
    if (s_on && (u4_auto_i == OFF || rd8(0xC0AF) & 0x30)) take_over(NULL);
    if (s_msg_n) s_msg_n--;
}
void u4_auto_overlay(uint32_t *fb, int w, int h)      /* "AUTO" in the border over the text, or why it stopped */
{
    const char *t = s_on && s_battle ? "AUTO" : s_msg_n ? s_msg : NULL;
    if (!t) return;
    int tw = 6 * (int)strlen(t), x = s_on ? w - 12 - tw : (w - tw) / 2, y = 140;
    hud_fill(fb, w, h, x - 4, y - 2, x + tw + 3, y + 9, 0xFF101830u, false);
    hud_text(fb, w, h, x, y, t, 0xFFFFE040u);
}
