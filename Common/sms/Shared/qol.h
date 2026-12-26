/*
 * qol.h - code shared by our games' option files (Common/sms/<Game>/<game>_qol.c): one table of options per game
 * drives both the F1 overlay's option pages and the game's ini file. Also here: the fast-forward option, the
 * multiplier and percent value names, the music / effects volume, the side panel's box and the names of the
 * files kept beside the save. Compiled into every game with hook code (Common/sms/hooks.cmake, release kit).
 *
 * A row (QolOpt) is one option: its page and HudOption (label, value names, the index variable, changed
 * callback, help), its ini key, how an ini value maps to the index, and the ini line's comment. The ini lists
 * the options in the table's order (keep the rows in the order of the pages). A missing file or key leaves an
 * option as it is; each option's default (the original game) is its variable's value at the first qol_load.
 *
 * Plus ROMs (our patches) offer most options themselves: rows without QO_PLUS are then left off the pages and
 * out of the ini (not read, not written, set back to the default), and a page left without rows is not
 * added, unless the game sets plus_keeps (Phantasy Star keeps those lines in its ini, its code ignores them on
 * the Plus ROM, and its empty pages stay: test tools open its pages by number).
 *
 * Test: QOL_INI_DUMP=<file> writes the options as each qol_load left them (in the ini's format, also with
 * SMS_NO_SAVE), e.g. to check what a hand-edited ini gives.
 */
#ifndef COMMON_SMS_QOL_H
#define COMMON_SMS_QOL_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <float.h>
#include "hud.h"

/* ---- the option table ---- */
enum {                      /* how an ini value v maps to the option's index */
    QI_NONE,                /* no ini line */
    QI_INT,                 /* index = v / mul, rounded (mul 0 = 1); v < lo: index def (-1 = unchanged); v > hi: v = hi */
    QI_TRUNC,               /* the same, cut off instead of rounded */
    QI_BOOL,                /* 0 / 1: any other number is 1 */
    QI_NOT,                 /* 0 / 1, written inverted (the index 0 = on = the original, e.g. KNOCKBACK) */
    QI_FLOOR,               /* vals[]: the last value v reaches (below vals[1]: 0) */
    QI_MID,                 /* vals[]: the nearest value, a tie goes to the larger one */
    QI_NEAR,                /* vals[]: the nearest value, a tie to the smaller; v < lo: def (-1 = unchanged);
                               res > 0: v and vals compared in whole 1/res steps */
    QI_TEXT,                /* a word: get() gives it (NULL = no line), set() takes it */
};
#define QOL_POSITIVE DBL_MIN   /* lo for "any value above 0" */

typedef struct {
    int           kind;
    double        lo, hi;
    int           def;
    int           mul;      /* QI_INT / QI_TRUNC: the value of index 1 (encounters in 10 % steps: 10) */
    int           res;      /* QI_NEAR */
    const double *vals;     /* QI_FLOOR / QI_MID / QI_NEAR: the value of each index (hud.nchoices of them) */
    const char *(*get)(void);
    void        (*set)(const char *word);
} QolIni;
/* the QolIni of a row (designated, so -Wextra has no missing fields to report) */
#define QOL_INT(l, h, d)        { .kind = QI_INT, .lo = (l), .hi = (h), .def = (d) }
#define QOL_INT_MUL(l, h, d, m) { .kind = QI_INT, .lo = (l), .hi = (h), .def = (d), .mul = (m) }
#define QOL_TRUNC(l, h, d)      { .kind = QI_TRUNC, .lo = (l), .hi = (h), .def = (d) }
#define QOL_BOOL                { .kind = QI_BOOL }
#define QOL_NOT                 { .kind = QI_NOT }
#define QOL_FLOOR(v)            { .kind = QI_FLOOR, .vals = (v) }
#define QOL_MID(v)              { .kind = QI_MID, .vals = (v) }
#define QOL_NEAR(v, l, d, r)    { .kind = QI_NEAR, .lo = (l), .def = (d), .res = (r), .vals = (v) }
#define QOL_FF                  QOL_NEAR(qol_ff_vals, QOL_POSITIVE, -1, 0)   /* fast_forward */
#define QOL_TEXT(g, s)          { .kind = QI_TEXT, .get = (g), .set = (s) }
#define QOL_NO_INI              { .kind = QI_NONE }

enum { QO_PLUS = 1 };       /* the row is also offered with the Plus ROM */

typedef struct {
    const char *page;       /* the F1 page; NULL = only in the ini (also to hide a row before qol_pages) */
    HudOption   hud;        /* hud.value = the option's index (also for a row only in the ini) */
    const char *key;        /* the ini key; NULL = none */
    QolIni      ini;
    const char *note;       /* the ini line's comment */
    unsigned    flags;      /* 0 or QO_PLUS */
} QolOpt;

typedef struct {
    const char *ini;        /* the file, in the folder the game runs from (e.g. "gaw_qol.ini") */
    const char *ini_env;    /* an environment variable naming another file (tests) */
    const char *title;      /* the ini's first line */
    const char *plus_note;  /* with the Plus ROM: the ini's second line (NULL = none) */
    const char *first_page; /* the page that takes the engine's GAMEPLAY place (hud_set_options_page) */
    QolOpt     *opts;
    int         nopts;
    bool        plus;       /* the ROM is our Plus patch (set before qol_load) */
    bool        plus_keeps;
    int        *defs;       /* (qol: each row's default) */
    bool        pages_done; /* (qol) */
} QolGame;

#define QOL_COUNT(a) ((int)(sizeof (a) / sizeof (a)[0]))

bool        qol_load(QolGame *g);                     /* read the ini (at every reset); false = no file */
bool        qol_save(QolGame *g);                     /* write it ("<ini>.tmp", then swapped in); SMS_NO_SAVE: not */
void        qol_pages(QolGame *g);                    /* once: the option pages from the table */
QolOpt     *qol_find(QolGame *g, const char *label);  /* a row by its label (to change it before qol_pages) */
const char *qol_ini_path(const QolGame *g);

/* ---- shared options and value names ---- */
extern const double      qol_ff_vals[4];              /* FAST FORWARD: 0.5, 1, 2, 4 (the default) */
extern const char *const qol_ff_names[4];             /* "X0.5 (SLOW)" .. "X4 (DEFAULT)" */
extern int               qol_ff_i;                    /* FAST FORWARD index, default 3 */
void                     qol_on_ff(void);             /* HudOption changed: the speed to the runner */
extern const char       *qol_mult[101];               /* "X0 (NONE)", "X1 (ORIGINAL)", "X2" .. "X100" */
extern const char       *qol_pct[101];                /* "0%" .. "100%" */

/* MUSIC / SOUND EFFECTS volume (host mixing only): every frame the game tells which outputs a playing sound
   effect drives (bit n = channel n); those get the effects volume, all the others the music volume */
extern int qol_music_i, qol_sfx_i;                    /* percent, default 100 */
unsigned   qol_vol_gain(int pct);                     /* loudness-like curve, 256 = full */
void       qol_psg_gains(unsigned sfx);               /* PSG channels 0-3 */
void       qol_fm_gains(unsigned sfx);                /* FM channels 0-8 (9-13 the rhythm: music) */

/* ---- drawing, files ---- */
/* a picture is to be seen: the display is on and not everything is black. While a game loads or fades, its room number and its
   camera can already be the next ones or still the last ones: a map must not count that as seen */
bool qol_screen_on(void);
/* EXPLORED, the same in every game's map. all = what can be seen or reached at all, left = what of it is still missing. In percent: rounded
   up, but 100 only for all of it. At 100 the whole map opens (each map does that itself), also what nobody can see: nothing was missed */
int  qol_percent(int left, int all);
/* the text at the top right of a MAP page, at most `room` letters: "43% EXPLORED", from 90 % on "99% EXPLORED, 4 SQUARES LEFT" (what: one of
   the things counted, "SQUARE"; NULL = without that part), at the end "100% EXPLORED, MAP COMPLETE"; shorter when there is less room */
void qol_explored(char *t, size_t n, int left, int all, const char *what, int room);
#define QOL_BOX   0xFF141E3Cu                         /* side panel / map pages: box inside */
#define QOL_FRAME 0xFF3C6EA0u                         /* its 2-pixel frame */
void qol_box(uint32_t *b, int w, int h, int x0, int y0, int x1, int y1);
/* "<save file without .sav><ext>", e.g. ".gvmap"; "" when the game has no save file (SMS_NO_SAVE) */
char *qol_save_file(char *out, size_t n, const char *ext);

#endif
