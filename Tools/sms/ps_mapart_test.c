/* ps_mapart_test.c - test of the dungeon map's pictures (Common/sms/PhantasyStar/ps_mapart.c) without the game:
 * draws every kind of cell in all 11 color sets, both chests and every head from a ROM.
 *
 *   gcc -O2 -IRecomp/smsggrecomp/runner Tools/sms/ps_mapart_test.c -o ps_mapart_test
 *   ps_mapart_test <Phantasy Star ROM> [<sheet.ppm>] [<folder>]
 *
 * Prints one line: how many pictures, and two hashes (the cells, the figures). 17 of the 18 ROMs give the same line;
 * the Korean version has its own (four figures are drawn differently there). With <sheet.ppm> everything on one picture; with <folder> each
 * figure in full as <who>.ppm (for a comparison with the running game).
 */
#include "../../Common/sms/PhantasyStar/ps_mapart.c"

static uint8_t *g_rom; static size_t g_size;
uint8_t *glue_rom_image(size_t *size) { *size = g_size; return g_rom; }

static uint32_t hash(uint32_t h, const uint32_t *p, size_t n) { for (size_t i = 0; i < n; i++) h = (h ^ p[i]) * 16777619u; return h; }
static void ppm(const char *path, const uint32_t *px, int w, int h, uint32_t ground)
{
    FILE *f = fopen(path, "wb");
    if (!f) { fprintf(stderr, "cannot write %s\n", path); return; }
    fprintf(f, "P6\n%d %d\n255\n", w, h);
    for (int i = 0; i < w * h; i++) { uint32_t v = px[i] >> 24 ? px[i] : ground; fputc(v >> 16 & 255, f); fputc(v >> 8 & 255, f); fputc(v & 255, f); }
    fclose(f);
}

int main(int argc, char **argv)
{
    FILE *f = argc > 1 ? fopen(argv[1], "rb") : NULL;
    if (!f) { fprintf(stderr, "usage: ps_mapart_test <ROM> [<sheet.ppm>] [<folder>]\n"); return 2; }
    fseek(f, 0, SEEK_END); g_size = (size_t)ftell(f); rewind(f);
    g_rom = malloc(g_size);
    if (!g_rom || fread(g_rom, 1, g_size, f) != g_size) return 2;
    fclose(f);
    ps_mapart_init();
    if (!ps_mapart_ready()) { printf("NOT FOUND: %s\n", argv[1]); return 1; }
    enum { COLS = 28 };
    static uint32_t img[15 * CS * COLS * CS];
    int n = 0, w = COLS * CS, bad = 0;
    bool seen[16] = { false };
    for (int fl = 0; fl < 61; fl++) {                            /* one row per color set */
        int set = ps_mapart_colors(fl);
        if (set < 1 || set > 11) { bad++; continue; }
        if (seen[set]) continue;
        seen[set] = true;
        int x = 0;
        for (int k = 0; k < K_N; k++) for (int t = 0; t < (k == K_UP || k == K_DOWN ? 4 : k >= K_DOOR && k <= K_MAGIC ? 2 : 1); t++, n++, x++)
            ps_mapart_cell(img, w, x * CS, (set - 1) * CS, fl, &(ArtCell){ k, t, x & 1, k == K_UP && t == 1, 0 });
        for (int d = 0; d < 4 && x < COLS; d++, x++, n++) { ps_mapart_cell(img, w, x * CS, (set - 1) * CS, fl, &(ArtCell){ K_FLOOR, 0, d & 1, false, 0 }); ps_mapart_party(img, w, x * CS, (set - 1) * CS, d); }
    }
    uint32_t h1 = hash(2166136261u, img, sizeof img / 4), h2 = 2166136261u;
    int m = 0, none = 0;
    for (unsigned i = 0; i < sizeof k_head / sizeof k_head[0]; i++) {
        if (k_head[i].tall) continue;                            /* another version's size of the figure before it */
        for (int done = 0; done < 2; done++)
            ps_mapart_cell(img, w, m % COLS * CS, (11 + 2 * (m / COLS) + done) * CS, 0x0B, &(ArtCell){ done ? K_EVENT_DONE : K_EVENT, 0, true, false, k_head[i].who });
        Pic p;
        if (!figure(k_head[i].who, &p)) { none++; m++; continue; }
        h2 = hash(h2 ^ (uint32_t)(p.w << 8 | p.h), p.px, (size_t)(p.w * p.h));
        if (argc > 3) { char s[600]; snprintf(s, sizeof s, "%s/%02x.ppm", argv[3], k_head[i].who); ppm(s, p.px, p.w, p.h, 0xFF00FE); }
        free(p.px);
        m++;
    }
    if (argc > 2) ppm(argv[2], img, w, 15 * CS, 0x202028);
    printf("%d cells %08X, %d figures %08X%s\n", n, h1, m, h2, bad || none ? "  <- PICTURES MISSING" : "");
    return bad || none;
}
