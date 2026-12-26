/* ps_mapart.h - the pictures of the dungeon map (ps_mapart.c), used by ps_automap.c */
#ifndef PS_MAPART_H
#define PS_MAPART_H
#include <stdint.h>
#include <stdbool.h>

/* what a cell of a dungeon floor is */
enum { K_FLOOR, K_WALL, K_UP, K_DOWN, K_DOOR, K_LOCKED, K_MAGIC, K_SECRET, K_PIT, K_CHEST, K_CHEST_OPEN,
       K_EVENT, K_EVENT_DONE, K_N };

#define ART_CS 48                       /* a cell's picture is 48 x 48 pixels */

void ps_mapart_init(void);              /* after the ROM is loaded: finds the game's picture tables */
bool ps_mapart_ready(void);             /* false = not found in this ROM: the caller draws its plain signs */
int  ps_mapart_colors(int floor);       /* the floor's color set (two floors with the same one look alike) */

/* Who stands on an event cell: 0 = unknown ("!"), else a number for `who` below. `monster` = the
   monster of a battle event (B03_ObjectData), 0 for a person's. */
int  ps_mapart_who(int floor, int pos, int monster);

typedef struct {
    int  k;                             /* K_... */
    int  turn;                          /* doors / stairs: where one stands in front of it: 0 south, 1 west, 2 north, 3 east */
    bool walked;                        /* the party has been here (else only seen) */
    bool exit;                          /* leads out of this dungeon */
    int  who;                           /* event cells: ps_mapart_who, 0 = "!" */
} ArtCell;
/* one cell in the colors of `floor`, its top left corner at (x, y) of a picture w pixels wide */
void ps_mapart_cell(uint32_t *img, int w, int x, int y, int floor, const ArtCell *c);
/* the party on its cell, looking 0 north, 1 east, 2 south, 3 west */
void ps_mapart_party(uint32_t *img, int w, int x, int y, int dir);
#endif
