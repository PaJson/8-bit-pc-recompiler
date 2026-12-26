/* game_icon.h - an exported game's own program icon (game_icon.c) */
#ifndef GAME_ICON_H
#define GAME_ICON_H
#include <stdint.h>
#include <stdbool.h>

typedef struct { int x, y, size; } IconCut;      /* a square of the picture */

/* Gives the program `exe` an icon cut from the picture px (w x h, ARGB): `big` for 48 pixels and more, `small`
   for the smaller sizes. rounded: round corners (a cut from a screen); plus: a "+" in the corner. The program
   must not be running. false = it keeps the icon it had. */
bool game_icon_set(const char *exe, const uint32_t *px, int w, int h, IconCut big, IconCut small, bool rounded, bool plus);
#endif
