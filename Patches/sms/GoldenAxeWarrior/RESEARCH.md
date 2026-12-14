# Golden Axe Warrior - research for an in-ROM OPTIONS menu

The pause menu and the start screen (GAME = NORMAL / PLUS, title OPTIONS) are built (2026-12-14,
`golden_axe_warrior_plus.asm`); the OPTIONS rows and the map are not. Facts found for the start screen are in
`Docs/notes/golden-axe-warrior.md`; more settings can take the saved bytes `$C0C5-$C0CD` (no instruction names
them; `$C0CB` is used).
First pass, 2026-12-13. ROM facts and the PC build's hooks: `Docs/notes/golden-axe-warrior.md`.
The pages and values: `Docs/notes/options-spec.md`.

## Decided (user, 2026-12-14)

- The OPTIONS rows come before the in-ROM MAP. Rows: `options-spec.md` (the GAW column + sword width and crystal
  return).
- **WALK SPEED:** look into it. Try X2 / X4 once the hero's step code is found; drop the row only if it cannot be made
  reliable (doors and entrances need X and Y both multiples of 8, `golden-axe-warrior.md` "Hit reaction").
- **TELEPORT:** a list of places (towns and labyrinths), opened from its own TELEPORT entry in the pause box when the
  option is VISITED or ALL; it does not wait for the MAP. VISITED needs saved bits: about 19 places = 3 bytes of the
  free `$C0C5-$C0CD`. Destinations and arrival spots: the PC build's (`gaw_map.c`, "Teleport" in the notes).

## Room

- 256 KB (CRC32 `C7DED988`), no FM. Bank 1 has 1,213 bytes of `$00` at `$7B33`, up to the header: enough for
  stubs, if a read / write watch confirms nothing uses them. Other banks have large `$FF` runs. As for the
  other games: expand to 512 KB and put the code in new banks.
- The recompiler reaches almost all code through `[jump_tables]` (103 of them), so new code should use plain
  calls and jumps.

## Where the menu can open (to decide)

- **Inventory screen** (state `$10`, code `$70F2`): a full screen built in RAM, then a loop (`$71DB-$71F7`)
  that waits a frame, moves the item cursor and leaves on button 1 (`$C021` bit 4). OPTIONS could open from
  here by a new key or a new cursor position. Recommended: **Pause while on the inventory screen** (the game
  records Pause in `$C01C`; what it does with it there is not checked).
- **Title screen**: needed too ("reachable before the game starts"); not looked at yet.

## To find before building

- The text routine and which font tiles (letters, digits) are loaded on the inventory screen (`$0818`,
  `$085B` print text and numbers there; tiles from `$B7B5`).
- What Pause does in play and on the inventory screen.
- The title menu's loop.
- Free bytes in the saved block `$C0B0-$C2FF` (3 bytes are enough for all settings) - a read watch.

## The rows and their places

Built 2026-12-14 (all but TELEPORT; `golden-axe-warrior.md` has the sites as built).

| Row | Site (the PC build's hooks) | Note |
| --- | --- | --- |
| MONEY (horns) | `$28F0`, `$295C` | cap 255 |
| DAMAGE OUT / IN | `$277B` (IX = `$C300` = the hero) | one place |
| WALK SPEED | `$32F7` | built: `golden-axe-warrior.md` |
| INFINITE LIFE | the same damage place; the PC build also refills each frame | |
| INFINITE MAGIC | `$30CE`, `$4FCA`, `$4FEB` | three stores |
| NO KNOCKBACK | `$386A` | keeps the grid snap |
| FREE SHOPS | five price checks and five stores (`$61D9` ...) | |
| KEEP MONEY ON DEATH | `$262B` | |
| sword width | `$23B1`, `$23B9`, `$23C1`, `$23CA` | |
| crystal return | `$2AA8` + a delayed room change | the largest row |

## Size

About as Golvellius Plus: a menu (window, text, cursor, save) plus ten small hooks. The menu part is the
unknown; the hooks are known and tested in the PC build.

## The Pause menu (planned: MAP, OPTIONS; `options-spec.md`)

- **Catching Pause:** the handler at `$0066` sets `$C01C` = `$14` if it is 0 (the "-PAUSE-" the game shows); `$0067`
  and `$01A5` read it. 26 free bytes (`$00`) follow the handler at `$0075`.
- There is nothing for a STATS page (the inventory screen shows it all). MAP and OPTIONS are both new in-ROM
  screens, so the menu needs at least one of them built to be worth opening.
