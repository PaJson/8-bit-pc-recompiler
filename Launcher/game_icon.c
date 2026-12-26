/*
 * game_icon.c - gives an exported game a program icon of its own (launcher.c, export_icon).
 *
 * The icon is a square cut from a picture of the game, normally its title screen, which the game's program takes
 * on the player's PC from the player's ROM: nothing of it is in the project or in a release. Small icons use a
 * closer cut (a face instead of a figure). The corners are round; our Plus versions get a "+" (a sign, so nobody
 * has to tell colors apart). Every size Windows asks for is drawn from the picture itself, so nothing is scaled
 * twice: enlarged pixels stay sharp, reduced ones are averaged.
 *
 * It goes into the .exe with Windows' UpdateResource: the old icons are taken out, everything else of the program
 * stays. A window made by SDL shows the first icon of its program, so the taskbar has it, too.
 */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "game_icon.h"

static const int k_sizes[] = { 256, 128, 96, 64, 48, 40, 32, 24, 20, 16 };
#define N_SIZES ((int)(sizeof k_sizes / sizeof k_sizes[0]))

/* the cut c of the picture as n x n pixels: the average of the area under each one */
static void draw_cut(const uint32_t *px, int w, int h, IconCut c, int n, uint32_t *out)
{
    double f = (double)c.size / n;
    for (int j = 0; j < n; j++) for (int i = 0; i < n; i++) {
        double x0 = c.x + i * f, x1 = x0 + f, y0 = c.y + j * f, y1 = y0 + f, s[3] = { 0, 0, 0 }, a = 0, t = 0;
        for (int y = (int)y0; y < y1 - 1e-6; y++) for (int x = (int)x0; x < x1 - 1e-6; x++) {
            double k = ((x + 1 < x1 ? x + 1 : x1) - (x > x0 ? x : x0)) * ((y + 1 < y1 ? y + 1 : y1) - (y > y0 ? y : y0));
            t += k;
            if (x < 0 || y < 0 || x >= w || y >= h) continue;    /* beside the picture: clear */
            uint32_t v = px[(size_t)y * w + x]; double q = k * (v >> 24);
            a += q;
            for (int b = 0; b < 3; b++) s[b] += q * (v >> (8 * b) & 255);
        }
        uint32_t v = 0;
        if (a > 0) { v = (uint32_t)(a / t + .5) << 24; for (int b = 0; b < 3; b++) v |= (uint32_t)(s[b] / a + .5) << (8 * b); }
        out[j * n + i] = v;
    }
}

/* round corners: 16 points per pixel decide how much of it stays */
static void round_corners(uint32_t *p, int n)
{
    double r = n * .14;
    for (int j = 0; j < n; j++) for (int i = 0; i < n; i++) {
        int in = 0;
        for (int k = 0; k < 16; k++) {
            double x = i + (k % 4 + .5) / 4, y = j + (k / 4 + .5) / 4;
            double dx = x < r ? r - x : x > n - r ? x - (n - r) : 0, dy = y < r ? r - y : y > n - r ? y - (n - r) : 0;
            in += dx * dx + dy * dy <= r * r;
        }
        uint32_t *v = &p[j * n + i];
        *v = ((*v >> 24) * (uint32_t)in / 16) << 24 | (*v & 0xFFFFFF);
    }
}

static void bar(uint32_t *p, int n, int x0, int y0, int x1, int y1, uint32_t c)
{
    for (int y = y0 < 0 ? 0 : y0; y < y1 && y < n; y++) for (int x = x0 < 0 ? 0 : x0; x < x1 && x < n; x++) p[y * n + x] = c;
}
/* a white "+" with a black rim, in the lower right corner */
static void plus_sign(uint32_t *p, int n)
{
    int s = n * 5 / 16 > 7 ? n * 5 / 16 : 7, t = (s * 28 + 50) / 100, rim = n / 32 > 1 ? n / 32 : 1, gap = n / 16 > 1 ? n / 16 : 1;
    if ((s - t) & 1) t++;                                        /* the bars exactly in the middle */
    int x = n - s - gap, y = x, m = (s - t) / 2;
    for (int r = rim; r >= 0; r -= rim) {
        uint32_t c = r ? 0xFF000000u : 0xFFFFFFFFu;
        bar(p, n, x + m - r, y - r, x + m + t + r, y + s + r, c);
        bar(p, n, x - r, y + m - r, x + s + r, y + m + t + r, c);
    }
}

/* one size as an icon resource: header, 32-bit pixels from the last line up, 1-bit mask; malloc */
static uint8_t *icon_image(const uint32_t *p, int n, DWORD *bytes)
{
    int mrow = (n + 31) / 32 * 4; size_t sz = sizeof(BITMAPINFOHEADER) + (size_t)n * n * 4 + (size_t)mrow * n;
    uint8_t *d = calloc(1, sz);
    if (!d) return NULL;
    BITMAPINFOHEADER h; memset(&h, 0, sizeof h);
    h.biSize = sizeof h; h.biWidth = n; h.biHeight = 2 * n; h.biPlanes = 1; h.biBitCount = 32;
    memcpy(d, &h, sizeof h);
    uint8_t *q = d + sizeof h, *mask = q + (size_t)n * n * 4;
    for (int y = 0; y < n; y++) {
        const uint32_t *row = p + (n - 1 - y) * n;
        memcpy(q + (size_t)y * n * 4, row, (size_t)n * 4);
        for (int x = 0; x < n; x++) if (!(row[x] >> 24)) mask[y * mrow + x / 8] |= (uint8_t)(0x80 >> (x & 7));
    }
    *bytes = (DWORD)sz;
    return d;
}

/* ---- the program's old icons ---- */
typedef struct { const char *type; char name[64]; WORD id, lang; } OldRes;     /* name "" = by number */
typedef struct { OldRes r[128]; int n; } OldList;

static BOOL CALLBACK old_lang(HMODULE m, LPCSTR type, LPCSTR name, WORD lang, LONG_PTR lp)
{
    (void)m;
    OldList *l = (OldList *)lp;
    if (l->n < (int)(sizeof l->r / sizeof l->r[0])) {
        OldRes *o = &l->r[l->n++];
        memset(o, 0, sizeof *o); o->type = type; o->lang = lang;
        if (IS_INTRESOURCE(name)) o->id = (WORD)(ULONG_PTR)name; else snprintf(o->name, sizeof o->name, "%s", name);
    }
    return TRUE;
}
static BOOL CALLBACK old_name(HMODULE m, LPCSTR type, LPSTR name, LONG_PTR lp) { EnumResourceLanguagesA(m, type, name, old_lang, lp); return TRUE; }

static bool put_icon(const char *exe, uint8_t *const img[], const DWORD bytes[])
{
    static OldList old; old.n = 0;
    HMODULE m = LoadLibraryExA(exe, NULL, LOAD_LIBRARY_AS_DATAFILE);
    if (!m) return false;
    EnumResourceNamesA(m, (LPCSTR)RT_GROUP_ICON, old_name, (LONG_PTR)&old);
    EnumResourceNamesA(m, (LPCSTR)RT_ICON, old_name, (LONG_PTR)&old);
    FreeLibrary(m);
    HANDLE u = BeginUpdateResourceA(exe, FALSE);
    if (!u) return false;
    const WORD lang = MAKELANGID(LANG_NEUTRAL, SUBLANG_NEUTRAL);
    bool ok = true;
    for (int i = 0; i < old.n; i++)
        ok &= UpdateResourceA(u, old.r[i].type, old.r[i].name[0] ? old.r[i].name : MAKEINTRESOURCEA(old.r[i].id), old.r[i].lang, NULL, 0) != 0;
    uint8_t dir[6 + 14 * N_SIZES] = { 0, 0, 1, 0, N_SIZES, 0 };   /* GRPICONDIR: 0, 1 = icon, how many; then 14 bytes per size */
    for (int i = 0; i < N_SIZES; i++) {
        uint8_t *e = dir + 6 + 14 * i; WORD id = (WORD)(i + 1);
        e[0] = e[1] = (uint8_t)k_sizes[i];                        /* 256 is written as 0 */
        e[4] = 1; e[6] = 32;                                      /* planes, bits */
        memcpy(e + 8, &bytes[i], 4); memcpy(e + 12, &id, 2);
        ok &= UpdateResourceA(u, (LPCSTR)RT_ICON, MAKEINTRESOURCEA(id), lang, img[i], bytes[i]) != 0;
    }
    ok &= UpdateResourceA(u, (LPCSTR)RT_GROUP_ICON, MAKEINTRESOURCEA(1), lang, dir, sizeof dir) != 0;
    return EndUpdateResourceA(u, !ok) && ok;
}

bool game_icon_set(const char *exe, const uint32_t *px, int w, int h, IconCut big, IconCut small, bool rounded, bool plus)
{
    uint8_t *img[N_SIZES] = { 0 }; DWORD bytes[N_SIZES];
    bool ok = px && big.size > 0 && small.size > 0;
    for (int i = 0; ok && i < N_SIZES; i++) {
        int n = k_sizes[i]; uint32_t *p = malloc((size_t)n * n * 4);
        if (!p) { ok = false; break; }
        draw_cut(px, w, h, n >= 48 ? big : small, n, p);
        if (rounded) round_corners(p, n);
        if (plus) plus_sign(p, n);
        ok = (img[i] = icon_image(p, n, &bytes[i])) != NULL;
        free(p);
    }
    if (ok) {
        ok = false;                                              /* a virus scanner may hold the new file for a moment */
        for (int t = 0; t < 15 && !ok; t++) { if (t) Sleep(150); ok = put_icon(exe, img, bytes); }
        if (!ok) fprintf(stderr, "[launcher] no icon for %s (error %lu)\n", exe, (unsigned long)GetLastError());
    }
    for (int i = 0; i < N_SIZES; i++) free(img[i]);
    return ok;
}
