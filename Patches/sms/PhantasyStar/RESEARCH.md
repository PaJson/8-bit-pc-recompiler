# Phantasy Star in-ROM OPTIONS menu - research and mockup

An options page inside the game itself, so it also works in an emulator or on a console. Decided: all
four stages below, settings per save slot, Rev A only; an in-game map later (see "Preparing for the
map"). Build state: [README.md](README.md). Base: Rev A (USA / Europe). Found with `Tools/sms/z80dis.c`,
the `[jump_tables]` of `ps-reva` and RAM / video memory dumps.

Exact addresses of every label: assemble a copy of `Disasm/sms/ps1disasm-master` outside the project
with our WLA-DX (`wla-z80`, then `wlalink -s`); it is bit-identical to Rev A. WLA-DX 10.8 needs the
`DungeonID_*:` labels of `banks/bank15.asm` renamed (they collide with definitions).

## Answer in short

It can be done. It is a ROM patch of the same kind as Golvellius Plus, about as large as that one. The hard
part is not the menu but that each option must be rewritten in Z80: our PC options are C code, and only
their addresses carry over.

## The OPTIONS window

```text
+------+ +---- MULTIPLIERS ----+
| STAS | |                     |
| MAGC | |>EXPERIENCE      X1  |
| ITEM | |                     |
| SRCH | | MONEY           X1  |
| SAVE | |                     |
| OPTN | | DAMAGE OUT      X1  |
+------+ |                     |
         | DAMAGE IN       X1  |
         |                     |
         | PAGE        1 OF 4  |
         +---------------------+
```

(The sketch is narrower than the window: since stage 5 it is 27 x 12 tiles at column 1, over the player
menu, with 18 characters for the name and 6 for the value.) Drawn with the game's own font and frame. A blank row between the options, as in all of the
game's menus: the font fills the whole 8-pixel cell, so rows without a gap touch and are hard to read.
Four pages (`PageStart`, `PageTitle`), at most 4 options on one; turning the page redraws the window one
row per frame. The `PAGE` row is always the last, on shorter pages too, and Left / Right on it turns the
page (as in Golvellius Plus). The font has no slash, hence `n OF 4`: tiles `$C0-$EB` are blank, digits,
letters and `, ; . ! ? - "`. The player menu is one row taller than the window: on opening, its last row
gets the background back from the menu's own save (the game redraws the menu after the entry returns).

## How the player menu works (Rev A)

| What | Where |
| --- | --- |
| Menu code | `$1BE1`: opens the windows, cursor at VRAM `$7882`, count `$C26E` = 4 (5 entries) |
| Dispatch table | `$1C97`, 5 pointers: Stats `$1CA1`, Magic `$1D4D`, Items `$2168`, Search `$2839`, Save `$1CDF` |
| Window picture | bank 27 `$BB8B`, 6 x 11 tiles at VRAM `$7842` (draw `$36EF`) |
| What it covers | saved to RAM `$D8A4`, 132 bytes (`$36DD`), put back by `$36FB` |
| Cursor / choice | `$2D51` (returns the buttons; the row is in `$C26B`) |
| Font | name table: blank `$C0`, `0-9` = `$C1-$CA`, `A-Z` = `$CB-$E4`, `, ; . ! ? - "` = `$E5-$EB`, attribute `$10` |

Two things follow for a sixth entry (solved in stage 2, see "Work RAM"):

- The window grows from 11 to 13 rows. The buffer at `$D8A4` ends exactly at `$D928`, where the next one
  starts, so the background save moves to unused RAM.
- The OPTIONS window needs its own background save; it borrows the buffers of the other entries' windows.

The game's cursor (`LABEL_2E62`, drawn in the interrupt) puts entries two rows apart, so the OPTIONS
window (one row per option, as in the mockup) draws and blinks its own cursor the same way.

PSRP 2.6.1 already has a menu of this shape (walk speed, experience, meseta, battles, hair, font, fades,
text speed). We may look at how it behaves, but not copy its code: it has no license.

## Space

- Rev A is 512 KB and nearly full: 17 runs of 64 or more unused bytes, 2.8 KB in total, scattered over
  banks. The fixed banks 0 / 1, where hooks and bank switching must live, have only 41 bytes at `$000F`.
- So, as for Golvellius Plus: expand to 1 MB (size code unchanged, checksum recomputed, as official 1 MB
  games do), put all new code in the new banks, and move one routine out of bank 0 / 1 to make room for the
  switching stubs.

## The options

"Site known" = the PC build already hooks the place, so the address is found and tested. The Z80 code is new
in every case.

| Option | Values | Site | Work |
| --- | --- | --- | --- |
| EXPERIENCE | X0 / X1 / X2 / X4 / X8 / X10 / X25 / X50 / X100 (random battles) | known (reward `$C2D0`) | small |
| MESETA | the same | known (reward `$C2DD`) | small |
| FREE SHOPS | NO / YES | known (8 price checks) | small |
| DAMAGE OUT / IN | X0 / X1 / X2 / X4 / X8 | known (2 places) | small |
| BATTLES | NONE / HALF / NORMAL / DOUBLE | known (overworld rate table bank 3, dungeon `$C2E3`); the ROM version must hook the read | small |
| RUN AWAY | ORIGINAL / ALWAYS | known | small |
| BUG FIXES | NO / YES | known (`ps_fixes.c`) | medium |
| WALK SPEED | X1 / X2 / X4 | known (6 places); vehicles stay at X2 at most | medium |
| MAX LEVEL 99, MAX MESETA | as in the PC build | known (`ps_level.c`) | large: the curve becomes tables (about 830 bytes), the status window needs 7 digits |

Not possible or not worth it in the ROM: volume (no such control on the hardware), sound chip (Rev A has no
FM driver), fast forward, side panel and maps (a map page is a separate, larger project), the item reorder
and fly pages of the PC menu.

## Where the settings are kept

**Decided and built: per save slot.** SAVE copies `$C300-$C6FF` to the slot, loading copies it back, and
New Game (`LABEL_5E8`) clears it, so settings stored there need no new battery RAM layout. `$C4EA-$C4EF`
are free: no instruction in the ROM names them, no non-zero write to `$C4E3-$C4EF` in the 56 suite
scenarios (RAM survey with `SMS_RAM_WATCH=ALL`), and a write watch on `$C4EA` / `$C4EF` sees only the
boot clear (`$00A0`) and New Game's clear (`$05F2`). The options use four bytes, 0 = original in every
field:

| Byte | Bits |
| --- | --- |
| `$C4EA` | 0-5 free (stage 2 kept EXPERIENCE / MONEY here), 6-7 BATTLES (0 normal, 1 double, 2 none, 3 half) |
| `$C4EB` | 0-2 DAMAGE OUT, 3-5 DAMAGE IN, 6 FREE SHOPS, 7 free |
| `$C4EC` | 0-1 WALK SPEED (X1, X2, X4), 2 RUN AWAY, 3 BUG FIXES, 4 INFINITE LIFE, 5 INFINITE MAGIC, 6 DIAGONAL WALKING, 7 HOVERCRAFT ON LAND |
| `$C4ED` | 0-3 EXPERIENCE, 4-7 MONEY |

DAMAGE OUT / IN store 0-7 = X1, X2, X4, X6, X8, X10, X0, X0.5, EXPERIENCE / MONEY 0-10 = X1, X2, X4, X6,
X8, X10, X25, X50, X100, X0, X0.5: Right / Left step through them in that order, so 0 stays the original.
`$C4EE-$C4EF` are free.

## Work RAM

The window routines save what a window covers with `LABEL_3AA6` (VRAM to RAM). All their buffers lie in
`$D700-$DE95`; `$DE96-$DFFB` is never used (no reference in the ROM, no write in the survey; `$DFFC-$DFFF`
mirror the mapper registers). Stage 2 uses `$DE96-$DF49` for the player menu's background (6 x 15 tiles,
room for a seventh entry), `$DF4A-$DF4B` for the OPTIONS cursor, `$DF4C-$DF81` for the window row being
built, `$DF82` for the "random battle" flag, `$DF83` / `$DF84` for the half that X0.5 experience / money
carry to the next battle (not saved), `$DF85-$DF86` for the page and `$DF87-$DF88` for DIAGONAL WALKING;
`$DF89-$DFFB` are free. While the OPTIONS window is open it borrows `$DB74-$DDFB` for its background (12
rows of 27 tiles; it must end before `$DE14`, so a 13th row does not fit), the
buffers of the windows the other entries open (magic list, items, character choice): they are closed
again before the menu takes the next choice, and the dialogue box that can stay open under the menu uses
`$DA18-$DB73`. During map play only the boot clear writes there (write watches on `$DB80`, `$DC80`,
`$DD40`, `$DDF0`).

## Stage 2 hooks (Rev A addresses)

| Where | Was | Now |
| --- | --- | --- |
| `$1BFB` | menu count 4 (5 entries) | 5 |
| `$1C08` | `ld hl,PlayerMenu_OptionTbl` | our table at `$4034` (6 entries, a word kept for a seventh) |
| `$36DD`, `$36EF`, `$36FB` | menu window open / redraw / close (11 rows, buffer `$D8A4`) | `ld a,n ; jp Stub_Far`: 13 rows from bank 32, buffer `$DE96` |
| `$60BC`, `$60D3` | battle setup `ld ($C2DD),hl`, `ld ($C2D0),hl` | `call` = MESETA / EXPERIENCE |
| `$5FA2` | `ld b,(hl) ; ld a,($C30E)` (planet chance) | `call ; nop` = BATTLES, before the vehicle quarter |
| `$0F54` | `ld a,($C2E3) ; ld b,a` (dungeon chance) | `call ; nop` = BATTLES |
| `$1268`, `$15C2` | `add a,(ix+1)` (damage applied) | `call` = DAMAGE OUT / IN by the target's record |
| 8 price checks (`$2A12` ...) | `or a ; sbc hl,de` | `call` = FREE SHOPS |

The menu window, the OPTIONS window and the damage arithmetic run in bank 32. The menu window gets a
blank row and `OPTN` before its bottom frame; the build tool makes that picture and the frame tile
numbers from the ROM (`moved.inc`).

## Stage 3 hooks (Rev A addresses)

Where a hook is shorter than the code it replaces, it ends with a `jp` and the rest is never reached. No
other code jumps into any of the replaced bytes (checked for absolute and relative jumps / calls).

| Where | Was | Now |
| --- | --- | --- |
| `$7166` | step start: `ld a,(VehicleType) ; or a ; ld a,$0F ; jr z ; ld a,$07 ; ld ($C265),a` | `call ; jp $7173` = WALK SPEED frames |
| `$7173` | `ld de,1 ; ld a,(VehicleType) ; or a ; jr z ; inc e` (also entered from `$7159`) | `call ; jp $717D` = pixels per frame |
| `$5AA0` | followers: `or a ; jp z,$5AFC ; cp $0F ; jp nz,$5B30` | `call ; jp z ; jp nc` (Z = 0, carry = the first frame) |
| `$5B3F` | `ld (iy+$0E),7` (animation timer) | `call ; nop` |
| `$5B70`, `$5B7B` | followers' -1 / +1 pixel steps | `jp` to the stub, which returns |
| `$19A5` | BattleMenu_Run's test up to the success path `$19BA` (21 bytes) | `ld a,FAR_RUN ; call Stub_Far ; jp z,$19BA ; jp $19C5` |
| `$169A` | `ld hl,($C2DD)` after a battle, before the chest | `call` = the Air Castle chest |
| `$4E91` | `ld a,7 ; ld ($C504),a` (the Luveno is finished) | `ld a,FAR_SHIP ; call Stub_Far` |
| `$3C1A`, `$0F6F` | `call LABEL_5FFE` (battle setup) of the planet's and the dungeon's random battles | `call Stub_RandomBattle` |

EXPERIENCE / MESETA apply to random battles only (user's decision; the set battles keep their rewards).
LABEL_5FFE has 19 callers: the two random ones above (on a planet `Map_RunRandomBattles` returns `$FF`,
`GameMode_Map` stores it in `$C29D` and switches to the interaction mode, whose `$3B9C` goes to `$3C1A`
while `$C29D` is set; a button press takes the same way with `$C29D` = 0), 15 story scripts (Gold Dragon,
Dr. Mad, Saccubus, Lassic, Dark Falz, Tarzimal, Shadow, Evil Head, Serpent, Tarantula, Dezorian, robot cops,
farmers) and `$6A04`, the dungeons' fixed encounters (`B03_ObjectData` type 2: Medusa, Titan, the red and
blue dragons, Dr. Mad, zombies, skeletons ...). `Stub_RandomBattle` sets `$DF76` only for the length of the
setup call (LABEL_5FFE can return before the rewards when there is no enemy), and the reward routines
scale only while it is set. The multiply (16 x 8 bits, 65535 at most) runs in bank 32.

The `$5AA0` hook starts one instruction later than the PC build's `ps_walk_animcp` (`$5AA4`), because the
`ld a,($C265)` before it ends the byte pattern of the ITEMS page's `ps_items_walk_mark`. The walking
stubs stay in bank 1 (they run every frame, without a bank switch); run away and both fixes run in bank
32 through `Stub_Far`, which returns the routine's A and flags and keeps BC (`UpdateRNGSeed` `$05B1` and
`$687A` / `$6BCA` switch no banks, so bank-32 code may call them). Not taken over from the PC build: the
text box fix (never visible in Rev A) and Myau's level-30 attack (a Japan / Korea table byte).

Bank 1 room: stage 1 freed 471 bytes; the stubs sit in it (`build/link_log.txt` lists what is where).

## Level-up hooks (always on)

`CalculateExp` (`$1754`, once per living character after a battle) adds the reward, stores it, returns on
overflow and then checks only the next level (`ix` = its 8-byte row in bank 3, `+4` = EXP needed).

| Where | Was | Now |
| --- | --- | --- |
| `$177F` | `ret c` after the EXP store | `nop`: EXP is already capped at 65535, the threshold test sets its own flags |
| `$17A2` | `inc (iy+5)` after the "level up" text | `jp Stub_LevelUp`: `inc`, then if EXP reaches the next row (level 30 at most) IX moves to it and back to `$1792` (the game's sound and text, then this again), else on to `$17A5` |

At `$17A5` the game's own spell check compares the last row reached with the known spells, so there is one
spell text for all levels. The PC builds do the same in `ps_level.c`.

## Stage 5 hooks (Rev A addresses)

| Where | Was | Now |
| --- | --- | --- |
| `$1268`, `$15C2` (the damage stub) | DAMAGE IN | a party target with INFINITE LIFE takes none |
| `$151A` | enemy petrification: `ld a,(Odin) ... jp z,$1305` (14 bytes) | `call` = the Mirror Shield's test or INFINITE LIFE; then `jp z,$1305 ; jp $1528` |
| `$2902` | opened chest: `ld a,($C80F) ; cp $3D` | `call` = no trap with INFINITE LIFE |
| `$79E2` | lava / gas: `ld b,0 ; ld a,3` (C = damage each) | `call ; nop` = C = 0 with INFINITE LIFE (the flash stays) |
| `$1B8E` | end of LABEL_1B87: the character's MP - the spell's cost | `jp Stub_Far`: INFINITE MAGIC returns the MP, carry as before |
| `$715E` | step start: `ld a,(Ctrl_1_held)` | `call` = DIAGONAL WALKING (every other step sideways, if `$74E4` says free) |
| `$5B0E` | leader's facing: `ld a,(Ctrl_1_held) ; and $0F` | `call` = the same direction as the step |
| `$7532`, `$753B` | hovercraft's probe points: `call $7764` | `call` = a tile free on foot does not block |
| `$22FD` | ItemUse_Hovercraft: `call $76C1` (water next to the party) | `call` = else the Land Rover's search `$7656` |

The stubs that call the game's map routines stay in bank 1 (LABEL_7764 puts bank 3 in slot 2); the rest
runs in bank 32 through `Stub_Far`. **Bank 1 is nearly full: 7 bytes left** (4 at `$40C1`, 3 at `$42A9`).
A further stub there needs more room moved out first. `Stub_Far` passes A, the routine number, in C, so a
routine that needs the caller's C cannot run behind it.

## What it means for the PC build

The patched ROM is its own game in the launcher, as Golvellius Plus is (`Games/sms/ps-plus`). The overlay
menu hides the options the ROM offers (one place per option): `ps_qol.c` recognizes the ID block in bank
32 and keeps EXP, MESETA, UNLIMITED MESETA, ENCOUNTERS, DAMAGE DEALT / RECEIVED, RUN AWAY, WALK SPEED and
ORIGINAL BUG FIXES at the original values (their ini lines are kept), and MAX LEVEL too (its level-up hook
is not found: the ROM has its own), DIAGONAL WALKING and HOVERCRAFT ON LAND. The quick hovercraft (Y / V)
reads the ROM's setting; `ps_hover_pass` / `ps_hover_board` still match and return at once for Plus. Our PC hooks on changed bytes are not
found by `Tools/sms/ps_find_hooks.py` and drop out of `game.toml` (walk speed, damage, run away, castle
chest, ship church); `ps_pay`, which MAX MESETA still needs, hooks the new `call` instead (group "money
(Plus)"). The text box fix's hooks are still found, so BUG FIXES is forced off for Plus.

## Suggested stages

1. Expand to 1 MB, free room in banks 0 / 1, boot it (PC build and another emulator).
2. The `OPTN` entry and the window, with EXPERIENCE, MESETA, FREE SHOPS, BATTLES and DAMAGE.
3. WALK SPEED, RUN AWAY, BUG FIXES.
4. MAX LEVEL 99 and MAX MESETA, if wanted at all in the ROM.

Each stage is playable and testable on its own.

## Preparing for the map

Not built and not designed in detail. What the earlier stages must leave room for:

| Need | State |
| --- | --- |
| Code and picture space | 1 MB: banks 32-63, plenty |
| Hook stubs in banks 0 / 1 | stage 1 frees 471 bytes; the menu stages use about half |
| A way in | a `MAP` entry in the player menu (7 entries: the window grows to 15 rows, so stage 2 should size the background save for that), or Pause |
| Explored areas, per save slot | **decided: 32 KB battery RAM**, below |

**Decided** (user: not picky about battery RAM if it makes the work easier): the patch may require 32 KB.
Map records go in the second page (`$FFFC` bit 2 with bit 3): 2 KB each (61 floors x 32 bytes = 1952, no
lookup table, + up to 96 bytes for the planets), six of them (the unsaved game + 5 slots) = 12 KB of the
16 KB. The first 8 KB keeps the original layout, so original saves stay valid. The patch must detect an
8 KB chip, where the second page is a mirror of the first, and then record no map. The size figures below
are what keeping to 8 KB would take.

**Size.** Only cells the party can stand on need a bit. Counted in the ROM's 61 floor layouts (bank 15):
4907 non-wall cells = 614 bytes; plain floor and fake walls only (stairs, doors and exits can be drawn
from the floor around them) 4326 cells = **541 bytes per slot**, 2705 for 5 slots.

**Room in the original 8 KB** (first battery-RAM page). A new battery is cleared from `$8000` to `$9FFB`,
then gets the signature (`$8000-$803F`), the slot names (`$8100-$81D7`), the used flags (`$8201-$8205`)
and the slots (1 KB each, `$8400-$97FF`). By that code, free and zero in an original save: `$8040-$80FF`,
`$81D8-$81FF`, `$8206-$83FF`, `$9800-$9FFB` = 2783 bytes. Not yet checked with a write watch.

**Planets** (maps 0-3, each 8 x 8 screens of 16 x 12 metatiles): one bit per screen is 8 bytes per planet,
32 per slot; one bit per quarter screen is 128 per slot.

**Smaller dungeon record.** Sharing one bit between neighboring cells in a straight line (table built
from the user's ROM by the patch tool) needs 292 bytes for pairs, 230 for up to 3 cells, 201 for up to 4.

| Per slot | Bytes | 5 slots (2783 free) |
| --- | --- | --- |
| 1 bit per cell, no planets | 541 | 2705, fits |
| 1 bit per cell + planets by screen | 573 | 2865, **82 short** |
| Pairs + planets by screen | 324 | 1620, fits |
| Pairs + planets by quarter screen | 420 | 2100, fits |

So pairs fit all 5 slots with planets. The game writes its slot only on SAVE, so the **unsaved** game's
record needs a place too: a sixth record in battery RAM, written while walking, needs no work RAM. Six
records of 324 bytes (planets by screen) = 1944 bytes, all in `$9800-$9FFB`.

Other ways:

- one record shared by all slots: fits easily and needs no work RAM, but a New Game sees earlier exploration;
- the second battery-RAM page (`$FFFC` bit 2): 16 KB more, but a 32 KB chip (emulators, flash carts and our
  PC build; the original cartridge had 8 KB, where writes to it would hit the saves, so the patch would
  have to detect that);
- fewer save slots: frees 1 KB each, but hides saves already in slots 4 and 5.

In every case an original save stays valid: the slots keep their layout.
