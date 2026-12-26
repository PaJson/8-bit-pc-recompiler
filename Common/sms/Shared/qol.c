/*
 * qol.c - code shared by our games' option files: the option table (F1 pages + ini file), shared options and
 * value names, music / effects volume, the side panel's box, files beside the save. See qol.h.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "qol.h"
#include "safe_file.h"
#include "audio/sn76489.h"
#include "audio/ym2413.h"
#include "video/sms_vdp.h"

extern const char *glue_save_path(void);

/* ---- shared options and value names ---- */
const double      qol_ff_vals[4] = { 0.5, 1, 2, 4 };
const char *const qol_ff_names[4] = { "X0.5 (SLOW)", "X1", "X2", "X4 (DEFAULT)" };
int               qol_ff_i = 3;
void qol_on_ff(void) { hud_set_turbo_speed(qol_ff_vals[qol_ff_i]); }

const char *qol_mult[101], *qol_pct[101];
static void names_init(void)
{
    static char mult[101][16], pct[101][8];
    if (qol_mult[0]) return;
    for (int i = 0; i <= 100; i++) {
        snprintf(mult[i], sizeof mult[i], i == 0 ? "X0 (NONE)" : i == 1 ? "X1 (ORIGINAL)" : "X%d", i);
        snprintf(pct[i], sizeof pct[i], "%d%%", i);
        qol_mult[i] = mult[i]; qol_pct[i] = pct[i];
    }
}

/* ---- the option table ---- */
static bool in_table(const QolGame *g, const QolOpt *o) { return !g->plus || (o->flags & QO_PLUS) || g->plus_keeps; }
static bool on_page(const QolGame *g, const QolOpt *o) { return o->page && (!g->plus || (o->flags & QO_PLUS)); }
static bool in_ini(const QolGame *g, const QolOpt *o) { return o->key && o->ini.kind != QI_NONE && in_table(g, o); }

const char *qol_ini_path(const QolGame *g)
{
    const char *e = g->ini_env ? getenv(g->ini_env) : NULL;
    return e ? e : g->ini;
}

QolOpt *qol_find(QolGame *g, const char *label)
{
    for (int i = 0; i < g->nopts; i++) if (g->opts[i].hud.label && !strcmp(g->opts[i].hud.label, label)) return &g->opts[i];
    return NULL;
}

/* the line's value -> the index */
static void take(QolOpt *o, double v)
{
    const QolIni *q = &o->ini;
    int *x = o->hud.value, n = o->hud.nchoices;
    switch (q->kind) {
    case QI_INT: case QI_TRUNC: {
        double m = q->mul ? q->mul : 1;
        if (v < q->lo) { if (q->def >= 0) *x = q->def; break; }
        if (v > q->hi) v = q->hi;
        *x = q->kind == QI_INT ? (int)(v / m + 0.5) : (int)(v / m);
        break; }
    case QI_BOOL: *x = v != 0; break;
    case QI_NOT:  *x = v == 0; break;
    case QI_FLOOR: { int b = 0; for (int i = 1; i < n; i++) if (v >= q->vals[i]) b = i; *x = b; break; }
    case QI_MID:   { int b = 0; for (int i = 1; i < n; i++) if (v >= (q->vals[i - 1] + q->vals[i]) / 2) b = i; *x = b; break; }
    case QI_NEAR: {
        if (v < q->lo) { if (q->def >= 0) *x = q->def; break; }
        int b = 0;
        if (q->res > 0) {
            int t = (int)(v * q->res + 0.5);
            for (int i = 1; i < n; i++) if (abs((int)(q->vals[i] * q->res + 0.5) - t) < abs((int)(q->vals[b] * q->res + 0.5) - t)) b = i;
        } else for (int i = 1; i < n; i++) if (fabs(q->vals[i] - v) < fabs(q->vals[b] - v)) b = i;
        *x = b;
        break; }
    }
}

static bool write_ini(QolGame *g, const char *path);

bool qol_load(QolGame *g)
{
    names_init();
    if (!g->defs) {                                   /* the first call: the variables hold the defaults */
        g->defs = calloc((size_t)g->nopts, sizeof *g->defs);
        for (int i = 0; g->defs && i < g->nopts; i++) if (g->opts[i].hud.value) g->defs[i] = *g->opts[i].hud.value;
    }
    for (int i = 0; g->defs && i < g->nopts; i++)    /* not offered with this ROM: the original game */
        if (!in_table(g, &g->opts[i]) && g->opts[i].hud.value) *g->opts[i].hud.value = g->defs[i];
    FILE *f = fopen(qol_ini_path(g), "r");
    bool got = f != NULL;
    char line[512];
    while (f && fgets(line, sizeof line, f)) {
        char *p = line; while (*p == ' ' || *p == '\t') p++;
        if (*p == ';' || *p == '#') continue;
        char *eq = strchr(p, '='); if (!eq) continue;
        *eq = 0;
        for (char *q = eq; q > p && (q[-1] == ' ' || q[-1] == '\t'); ) *--q = 0;
        char *val = eq + 1, *sc = strchr(val, ';'); if (sc) *sc = 0;
        for (int i = 0; i < g->nopts; i++) {
            QolOpt *o = &g->opts[i];
            if (!in_ini(g, o) || strcmp(o->key, p)) continue;
            if (o->ini.kind == QI_TEXT) {
                char w[32] = "";
                if (sscanf(val, " %31s", w) == 1 && o->ini.set) o->ini.set(w);
            } else {
                char *end; double v = strtod(val, &end);
                if (end != val && o->hud.value) take(o, v);   /* not a number: ignored */
            }
            break;
        }
    }
    if (f) fclose(f);
    const char *dump = getenv("QOL_INI_DUMP");        /* test: the options as loaded, written as qol_save would */
    if (dump) write_ini(g, dump);
    return got;
}

bool qol_save(QolGame *g) { return !getenv("SMS_NO_SAVE") && write_ini(g, qol_ini_path(g)); }

static bool write_ini(QolGame *g, const char *path)
{
    char (*val)[24] = calloc((size_t)g->nopts + 1, sizeof *val);
    if (!val) return false;
    int kw = 0, n = g->nopts;
    for (int i = 0; i < n; i++) {                     /* each line's value ("" = no line) */
        QolOpt *o = &g->opts[i]; const QolIni *q = &o->ini;
        int x = o->hud.value ? *o->hud.value : 0;
        val[i][0] = 0;
        if (!in_ini(g, o)) continue;
        switch (q->kind) {
        case QI_INT: case QI_TRUNC: snprintf(val[i], sizeof val[i], "%d", x * (q->mul ? q->mul : 1)); break;
        case QI_BOOL: snprintf(val[i], sizeof val[i], "%d", x); break;
        case QI_NOT:  snprintf(val[i], sizeof val[i], "%d", !x); break;
        case QI_FLOOR: case QI_MID: case QI_NEAR:
            if (x >= 0 && x < o->hud.nchoices) snprintf(val[i], sizeof val[i], "%g", q->vals[x]);
            break;
        case QI_TEXT: { const char *s = q->get ? q->get() : NULL; if (s) snprintf(val[i], sizeof val[i], "%s", s); break; }
        }
        if (val[i][0] && (int)strlen(o->key) > kw) kw = (int)strlen(o->key);
    }
    FILE *f = safe_fopen_w(path, "w");                /* "<ini>.tmp", swapped in when complete */
    if (!f) { fprintf(stderr, "[qol] cannot write %s\n", path); free(val); return false; }
    fprintf(f, "; %s\n", g->title);
    if (g->plus && g->plus_note) fprintf(f, "; %s\n", g->plus_note);
    for (int i = 0; i < n; i++)
        if (val[i][0]) fprintf(f, "%-*s = %-5s ; %s\n", kw, g->opts[i].key, val[i], g->opts[i].note ? g->opts[i].note : "");
    free(val);
    if (!safe_fclose(f, path)) { fprintf(stderr, "[qol] cannot write %s (old file kept)\n", path); return false; }
    return true;
}

void qol_pages(QolGame *g)
{
    if (g->pages_done) return;
    g->pages_done = true;
    names_init();
    HudOption *pool = calloc((size_t)g->nopts + 1, sizeof *pool);
    if (!pool) return;
    int used = 0;
    const char *done[32]; int nd = 0;
    for (int i = -1; i < g->nopts; i++) {             /* -1: the first page, then the others in the table's order */
        const char *pg = i < 0 ? g->first_page : g->opts[i].page;
        if (!pg) continue;
        bool seen = false;
        for (int k = 0; k < nd; k++) if (!strcmp(done[k], pg)) seen = true;
        if (seen || nd == 32) continue;
        done[nd++] = pg;
        HudOption *rows = pool + used; int m = 0;
        for (int j = 0; j < g->nopts; j++)
            if (on_page(g, &g->opts[j]) && !strcmp(g->opts[j].page, pg)) rows[m++] = g->opts[j].hud;
        used += m;
        if (i < 0) hud_set_options_page(pg, m ? rows : NULL, m);
        else if (m || g->plus_keeps) hud_add_option_page(pg, rows, m);   /* an empty page is not listed, but its name
                                                                       still widens the menu's list */
    }
}

/* ---- music / effects volume ---- */
int qol_music_i = 100, qol_sfx_i = 100;
unsigned qol_vol_gain(int pct) { double g = pct / 100.0; return (unsigned)(g * g * 256.0 + 0.5); }
void qol_psg_gains(unsigned sfx)
{
    unsigned gb = qol_vol_gain(qol_music_i), gs = qol_vol_gain(qol_sfx_i);
    for (unsigned i = 0; i < 4; i++) psg_set_channel_gain(i, (sfx >> i & 1) ? gs : gb);
}
void qol_fm_gains(unsigned sfx)
{
    unsigned gb = qol_vol_gain(qol_music_i), gs = qol_vol_gain(qol_sfx_i);
    for (unsigned i = 0; i < 14; i++) fm_set_channel_gain(i, i < 9 && (sfx >> i & 1) ? gs : gb);
}

/* ---- drawing, files ---- */
bool qol_screen_on(void)
{
    if (!(g_vdp.reg[1] & 0x40)) return false;
    for (int i = 0; i < 32; i++) if (g_vdp.cram[i]) return true;
    return false;
}
int qol_percent(int left, int all)
{
    int p = all > 0 ? ((all - left) * 100 + all - 1) / all : 0;
    return p == 100 && left ? 99 : p;
}
void qol_explored(char *t, size_t n, int left, int all, const char *what, int room)
{
    char tail[40] = ""; int p = qol_percent(left, all);
    if (p == 100) snprintf(tail, sizeof tail, ", MAP COMPLETE"); else if (p >= 90 && what) snprintf(tail, sizeof tail, ", %d %s%s LEFT", left, what, left == 1 ? "" : "S");
    snprintf(t, n, "%d%% EXPLORED%s", p, tail);
    if ((int)strlen(t) > room) snprintf(t, n, "%d%%%s", p, tail);
    if ((int)strlen(t) > room) snprintf(t, n, "%d%% EXPLORED", p);
    if ((int)strlen(t) > room) snprintf(t, n, "%d%%", p);
}
void qol_box(uint32_t *b, int w, int h, int x0, int y0, int x1, int y1)
{
    hud_fill(b, w, h, x0, y0, x1, y1, QOL_FRAME, false);
    hud_fill(b, w, h, x0 + 2, y0 + 2, x1 - 2, y1 - 2, QOL_BOX, false);
}

char *qol_save_file(char *out, size_t n, const char *ext)
{
    const char *sp = glue_save_path();
    out[0] = 0;
    if (!sp || !sp[0]) return out;
    snprintf(out, n, "%s", sp);
    size_t l = strlen(out);
    if (l > 4 && !strcmp(out + l - 4, ".sav")) out[l - 4] = 0;
    strncat(out, ext, n - strlen(out) - 1);
    return out;
}
