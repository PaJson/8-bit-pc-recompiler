# Phantasy Star in-ROM OPTIONS menu - research and mockup

An options page inside the game itself, so it also works in an emulator or on a console. Decided: all
four stages below, settings per save slot, Rev A only; the in-game map: "The map (MAP in the Pause menu)". Build state: [README.md](README.md). Base: Rev A (USA / Europe). Found with `Tools/sms/z80dis.c`,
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
+------+---- MULTIPLIERS -------+
| STATS|                        |
| MAGIC| >EXPERIENCE       X1   |
| ...  |                        |
|      |  MONEY            X1   |
|      |  ...                   |
|      |                        |
|      |                        |
|      |        < PAGE >        |
|      |                        |
+------+-------- 1 OF 4 --------+
```

The window is 26 x 16 tiles, centered (columns 3-28) at rows 1-16, over the player menu's right side, with
18 characters for the name and 6 for the value. Drawn with the game's own font and frame. A blank row
inside the top and bottom of the frame and between options (the font fills the whole 8-pixel cell). Four
pages (`PageStart`, `PageTitle`), at most 5 options on one; turning the page redraws the window one row per
frame. The last row is always `< PAGE >` (the menu cursor tile `$F0`, mirrored for `<`) with two blank rows
above it, so it does not read as an option; it and `n OF 4` in the bottom frame are centered. Left / Right
on the PAGE row turns the page. The font has no slash, hence `n OF 4`: tiles `$C0-$EB` are blank, digits,
letters and `, ; . ! ? - "`. Rows can be hidden (`OptHidden`: SOUND without FM, LETTERS without PRISTINE, ADD ITEM on the start screen) or only
to read (`OptSkip`: VERSION): the cursor passes them. The PAGE row must be asked for first (`OptRow` = `OPT_PAGE`): its "option number" is the page's
first one + 5, an option of another page. Until 2026-12-26 it was not: on SOUND TEST that sum was LETTERS (hidden), and the cursor never got back to
`< PAGE >`. After any change of the option numbers: `python -I Tools/sms/ps_menu_test.py <outdir> <old exe dir> <new exe dir>`.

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
| MAX LEVEL 99, MAX MESETA | dropped: the original maximums stay (`options-spec.md`) | | |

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
| `$C4EA` | 0 GAME, 1 SET DEFAULTS' row (never set), 2 MAP REVEAL, 3-4 MINI MAP (0 off, 1 north, 2 ahead), 5 free, 6-7 BATTLES (0 normal, 1 double, 2 none, 3 half) |
| `$C4EB` | 0-2 DAMAGE OUT, 3-5 DAMAGE IN, 6 FREE SHOPS, 7 free |
| `$C4EC` | 0-1 WALK SPEED (X1, X2, X4), 2 RUN AWAY, 3 BUG FIXES, 4 INFINITE LIFE, 5 INFINITE MAGIC, 6 DIAGONAL WALKING, 7 HOVERCRAFT ON LAND |
| `$C4ED` | 0-3 EXPERIENCE, 4-7 MONEY |

DAMAGE OUT / IN store 0-7 = X1, X2, X4, X6, X8, X10, X0, X0.5, EXPERIENCE / MONEY 0-10 = X1, X2, X4, X6,
X8, X10, X25, X50, X100, X0, X0.5: Right / Left step through them in that order, so 0 stays the original.
`$C4EE` bits 0-1 are FONT, bit 2 AUTO UNLOCK DOORS; `$C4EF` is free.

## Work RAM

The window routines save what a window covers with `LABEL_3AA6` (VRAM to RAM). All their buffers lie in
`$D700-$DE95`; `$DE96-$DFFB` is never used (no reference in the ROM, no write in the survey; `$DFFC-$DFFF`
mirror the mapper registers). Ours: `$DEB4-$DFC1` the player menu's background (9 x 15 tiles; below it,
`$DE96-$DEB3` belongs to the OPTIONS window's buffer), `$DFC2-$DFCF` the variables listed in the .asm, and
`$D8A4-$D925` (the player menu's own old buffer, free while the menu is open) for the window row being built
and the TELEPORT list.
While the OPTIONS window is open it borrows `$DB74-$DEB3` for its background (16
rows of 26 tiles; it must end before the player menu's buffer at `$DEB4`), the buffers of the windows the other entries open (magic
list, items, character choice, and from `$DE14` the party and save windows): they are closed again before
the menu takes the next choice, and the dialogue box that can stay open under the menu uses `$DA18-$DB73`.
During map play only the boot clear writes there (write watches on `$DB80`, `$DC80`,
`$DD40`, `$DDF0`).

## Stage 2 hooks (Rev A addresses)

| Where | Was | Now |
| --- | --- | --- |
| `$1BFB` | menu count 4 (5 entries) | 5 |
| `$1C08` | `ld hl,PlayerMenu_OptionTbl` | our table at `$4034` (6 entries, a word kept for a seventh) |
| `$36DD`, `$36EF`, `$36FB` | menu window open / redraw / close (11 rows, buffer `$D8A4`) | `ld a,n ; jp Stub_Far`: 13 rows from bank 32, buffer `$DEB4` |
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

## Level-up hooks (GAME = PLUS)

`CalculateExp` (`$1754`, once per living character after a battle) adds the reward, stores it, returns on
overflow and then checks only the next level (`ix` = its 8-byte row in bank 3, `+4` = EXP needed).

| Where | Was | Now |
| --- | --- | --- |
| `$1774` | `jr nc,+ ; ld hl,$FFFF` (after `add hl,de`) | `call c,Stub_ExpCap ; nop ; nop`: on overflow HL = 65535 (`Far_ExpCap`, bank 33) with the carry kept only for NORMAL, so the game's `ret c` at `$177F` skips the level check as it always did; PLUS goes on to the check |
| `$17A2` | `inc (iy+5)` after the "level up" text | `jp Stub_LevelUp`: `inc`; NORMAL goes on to `$17A5` as the game; PLUS: if EXP reaches the next row (level 30 at most) IX moves to it and back to `$1792` (the game's sound and text, then this again), else on to `$17A5` |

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

## AUTO UNLOCK DOORS (Rev A addresses)

A button in a dungeon (`LABEL_6802`) opens the door in front only if it is an unlocked one (cell type 4 of
`LABEL_6BCA`); at any other cell the player menu opens. Types 5 (dungeon key door) and 6 (magically sealed)
are opened by the key items, which set `$C2D8` = 3 / 4 for the same open routine `$681B` (C = the door's
picture; it does nothing at an open door, bit 7 of the cell). `ItemUse_MiracleKey` takes both types.

| Where | Was | Now |
| --- | --- | --- |
| `$680A` | `call $6BCA ; cp $04 ; jr nz,menu ; ld c,$02`, then `call $681B` | `ld a,FAR_DOOR ; call Stub_Far ; jp nz,$6817 ; ld c,a` |

`Far_Door` (bank 32) returns Z and A = 2 / 3 / 4: an unlocked door as before; with the option, a locked
door when the inventory holds the key. The keys are not used up, as in the game. The PC builds do the same
at the `cp $04` (`ps_door`, `$680D`).

## What it means for the PC build

The patched ROM is its own game in the launcher, as Golvellius Plus is (`Games/sms/ps-plus`). The overlay
menu hides the options the ROM offers (one place per option): `ps_qol.c` recognizes the ID block in bank
32 and keeps EXP, MESETA, UNLIMITED MESETA, ENCOUNTERS, DAMAGE DEALT / RECEIVED, RUN AWAY, WALK SPEED and
ORIGINAL BUG FIXES at the original values (their ini lines are kept), and DIAGONAL WALKING and HOVERCRAFT
ON LAND too. The quick hovercraft (Y / V) reads the ROM's setting; `ps_hover_pass` / `ps_hover_board` still
match and return at once for Plus. Our PC hooks on changed bytes are not found by
`Tools/sms/ps_find_hooks.py` and drop out of `game.toml` (walk speed, damage, run away, castle chest, ship
church, unlimited meseta). The text box fix's hooks are still found, so BUG FIXES is forced off for Plus.

## Suggested stages

1. Expand to 1 MB, free room in banks 0 / 1, boot it (PC build and another emulator).
2. The `OPTN` entry and the window, with EXPERIENCE, MESETA, FREE SHOPS, BATTLES and DAMAGE.
3. WALK SPEED, RUN AWAY, BUG FIXES.
4. Stage 4 became the common option pages; MAX LEVEL 99 and MAX MESETA were dropped.

Each stage is playable and testable on its own.

## The map (MAP in the Pause menu)

Built: dungeon floors, planets and towns, a full view for planets and towns and a ZOOM for the floors. The player's view: [README.md](README.md) "The map". Code: bank 34
(`map_code`, the Pause menu moved there from bank 32 to have room for a third entry); data from the user's ROM by
`Tools/sms/ps_map_inc.py` (into `build/moved.inc`): `MapLayouts` (B15_DungeonLayouts, 61 x 128 bytes),
`MapObjects` (B03_ObjectData: floor, cell, flag, kind; bit 7 = the two chests the new game hides, `$C600` and
`$C604`), `MapNameTab` (per floor its names; a floor with several gets a nibble per cell saying which, 15 for a
wall: the parts of the floor named from the TELEPORT table's entrances and spread through stairs and pits, as
`ps_fly.c areas_init`), `MapTiles` / `MapPalette` (our 22 tiles, the last two the planet mark and a spare; told
apart by shape and brightness).
**A floor's page has the cave's own colors** (user, 2026-12-26): floor, bricks and their light edge are the sprite palette's colors 1, 2 and 11, from the
game's color set of that floor (`cave_colors`: byte 2 of the floor's record at `$B619` + 1 = the set at `$B5B9`; 11 sets for 61 floors). `MapLayout`
(bank 35) writes all 16 colors when it fetches the floor (`CavePalettes`, `FloorSet`). The floor's color is picked by hand from the console's 64
(`CAVE_FLOOR`): darker than in the view, or the way would not stand out (some sets have one color for floor and walls). Bricks (`BRICKS`) are 8 x 8 and repeat, so
the ZOOM needs one tile for them; a fake wall has only their outlines. Doors, padlock, gem and the pit's X are drawn on black or in yellow: they show in every cave. Bank 35 (PLANET_BANK, reached through `Call35` in bank 1): `MapLayouts` (copied a
floor at a time to `MapLay`, RAM `$DC00`), the planets' pictures and `PlanetTiles`.

- **Dungeon pages:** a page is a part of a floor (a floor's name: 81 parts on 61 floors, 36 of them on the 16 floors
  that hold several places), page = 3 + part (`FloorPart0`, `PartFloor`, `PartK`; `PartPage` from a floor and a
  cell). A part's page shows only its cells and the walls touching them, also corner to corner (`PartMask`: the
  part's bits grown by a cell, AND the walls, OR the part, AND `MapSeen`); its title is the part's name
  (`PartName`), the party's mark only in its part. A page can be shown (`PartShown`) when the party is in the part,
  or the floor was seen and (a floor of several names) a seen cell is the part's, or with MAP REVEAL = ALL.
- **Order** (`ps_map_inc.py view_inc` / `dungeon_groups`): groups in `MapOrder` (`OrderGroup`, `MapGroups`: first
  place, count, the way in's place): each planet, its towns by name, its dungeons by name (`DUNGEONS` of
  `ps_build_patch.py` gives the planet; a dungeon's floors from the lowest up, by the name's level: B3F < 1F), then
  the Credits Dungeon. Left / Right (`MapNextPage`) go from group to group; a dungeon's page (`GroupLand`) is the
  party's floor (`MapParty`), else the way in's (`DUNGEONS`' first cell, `SCRIPTED`, `SPECIAL`), else the floor
  shown nearest to it (the lower first). Up / Down (`MapUpDown`) go to the next floor shown in the group (none past
  its ends); on a planet's or a town's page to the planet page before / after in `MapOrder` (round).

| Where (Rev A) | Was | Now |
| --- | --- | --- |
| `$6AED` (LABEL_6AED, the dungeon view) | `and $3F ; jr nz,LABEL_6AFC` | `call Stub_View ; nop`: an animation frame jumps on to `$6AFC` (the return dropped), the view at rest (A = 0) calls FAR_MAP_MARK, then the game's code at `$6AF0` |
| `$1D0E-$1D31` (PlayerMenu_Save's copy) | flag 0, copy, flag 1 with `$FFFC` set three times | the same copy written shorter, then FAR_MAP_SAVE, then `pop af` (LABEL_73A's flags: the name entry) |
| Far_Loaded (`$06B9`) | | FAR_MAP_LOAD first (it sums the block as saved) |
| Far_NewGame (`$062E`) | | FAR_MAP_NEW |
| Far_SeenDungeon (`$0F80`, GameMode_LoadDungeon) | | `MapLast` = 0: arrived |
| Far_SeenMap (`$0B14`, every GameMode_Map frame) | | FAR_MAP_WALK: the planet's quarter screens the view covers |

- **Seen** (Map_Mark, at every view at rest; nothing while `$C315` = 0): the 3 x 3 around the party; the view's
  cells (LABEL_6C46 / offsets LABEL_6C06: 1-3 ahead, their left and right while open, the first closed one, a 4th
  ahead if closed); after an arrival (`MapLast` 0, another floor, or the party two cells further in the facing
  direction: stairs and doors move it 2) the 3 x 3 around the passage behind it (types 2-6). Compared with the PC
  build's map (`PS_AUTOMAP_ASCII`) on Medusa Tower 1F / 2F routes with stairs: the same cells.
- **Battery RAM** (`$FFFC` = `$0C`: the second 16 KB page): `$8000` "PSPLUSM1"; record n (0 = the game being
  played, 1-5 = the slots) at `$8800 + $800 n`: 61 x 32 bytes of cells (bit `cell & 7` of byte `cell >> 3`),
  `+$7A0` 8 bytes of floors seen; a slot's `+$7A8` "M" and the 16-bit sum of the saved block (`$C300-$C6FF`): a
  load takes the record only when it matches. A chip of 8 KB (the original cartridge) answers in both pages: the
  first 8 bytes of page 1 equal the game's signature at page 0 `$8000` ("PHANTASY"), and then nothing is written
  (MapReady, every call). Page 0 is unchanged; the MAP screen keeps what it covers at page 0 `$9800-$9DFF` (the
  wide windows' room).
- **Stubs** (bank 1, the last room there: 12 bytes left): `Stub_View`, `SramRd` (B = the byte at HL with `$FFFC` =
  C), `SramOr` (page 1 byte at HL OR B), `SramCopy1` (ldir with page 1).
- **RAM**: `$C4FC` / `$C4FD` (`MapLastPos`, `MapLast` = floor + 1), two more of the save block's unused bytes. The
  screen uses the STATS buffer `$D8A4-$DBA0` (tile backup, the floor's bits, one row).
- **The screen**: the name table rows 0-23 to page 0 `$9800`, tiles `$100-$113` to `MapTileBak`, our tiles there,
  our colors in the sprite palette (CRAM 16-31; the sprites are off meanwhile: `$C900` = `$D0`, scroll `$C300` /
  `$C304` = 0); all put back after. Rows go out through LABEL_3A83 (LETTERS applies to the words). With 32 KB,
  `MapTileBak` is parked in page 1 (`TILEBAK_PARK`, `$8008`) for MAP's whole time (`TbParked`): its room is
  ViewBuild's buffers and then `VCache`. The picture's animation (LABEL_63A5 in the frame interrupt: the sea,
  the beach and other scenes, `Interaction_Type` 3, 4, 7, 11, while `$C2D6` is set) writes tiles from `$040` and
  colors 8-15, which are MAP's meanwhile: `$C2D6` is 0 while MAP is shown (`MapAnim` keeps it), so the scene
  animates again after.
- **Leaving MAP:** all 32 colors black first (`CramBlack`), then the tiles, the dungeon view (FAR_VIEW_RELOAD), the
  name table and the game's picture (LABEL_3D47 decompresses it a bit plane at a time: shown, those frames were a
  dark-red half picture), and the colors from `$C220` last, after a frame interrupt. The frame interrupts meanwhile
  (modes `$08`, `$0C`) do not write the palette. Tested: VRAM, CRAM, `$C900` and the scroll equal before and after,
  in a dungeon and on Palma.
- **MAP REVEAL = ALL** (`$C4EA` bit 2, `REVEAL_BIT`; CHEATS page): after the records are read, `MapFloors` (every
  floor), `MapPlanets` (= 7), `TownShown` (every town) and each page's `MapSeen` (floor cells, planet quarters: in
  `MapDraw`, `ViewDraw` and bank 35's `PlanetTiles`) are filled as if all were seen (`RevealOn` / `RevealSeen` /
  `RevealFill`). The records themselves stay as explored, so SEEN shows them again. Planets and towns still have
  pages only when MAP is opened on a map.
- **Far ids** from FAR_MAP_FIRST (76) go from Far_Call through NameDispatch (bank 33) and Dispatch34 to
  `MapDispatch`; the Pause menu's STATS is FAR_STATS (31, bank 32).

### Planets

- **Picture** (made by the console: `PlanetTiles` in bank 35 after `ViewBuild`, see "Towns and the ZOOM"; the
  patch holds none of it): each planet is 8 x 8 screens of 16 x 12 metatiles; one pixel a metatile = 128 x 96 = 16 x
  12 tiles (two pixels would need 768 tiles). A metatile's color is the most common of its four ROM tiles' two most
  common colors (counted); where the columns alternate (a texture of two metatiles: mountains, Dezoris's ice) the
  tile set's color nearest (L1) to 2 x (its color sums + its left neighbor's), the first one found for that pair of
  colors (`VB_PAIRK` / `VB_PAIRV`; Dezoris has 5358 such pixels but 13 pairs). Maps 2 and 3 (both Dezoris) have the
  same screens. The colors are the tile set's own (background palette); not seen = color 1 (black in every tile set).
- **Seen** (Map_Walk, from Far_SeenMap on every map frame with map and tile set 0-3): the quarter screens (8 x 6
  metatiles = 128 x 96 pixels) the view (256 x 192 from the camera `$C301` / `$C305`) covers, 2 or 3 each way;
  written only when the camera's quarter changes (`MapWalkKey` / `MapWalkY` = `$C4FE` / `$C4FF`). Battery RAM page 1:
  record n at `$B800 + $80 n`: 3 x 32 bytes (bit x & 7 of byte y x 2 + x / 8), `+$60` the planets seen; SAVE and a
  load copy it with the floors' record.
- **Page** (MapDrawPlanet, PlanetTiles): only when MAP was opened over the game's picture on a map (GameMode not
  `$0B`, Interaction_Type 1-`$1F`): the picture goes to tiles `$000-$0BF` (a tile row at a time: `RsRow` reads the
  row's 128 metatiles from the 8 screens of its screen row, going on in each screen's runs from where the row before
  stopped (`VB_RS`, set by `RsInit` every 12 rows); `PlRow` makes their colors (the main colors as they are, then
  only where the color changes the smoothing check); a tile of one color is made without its 8 pixels), its colors
  to the background palette,
  the name table rows 6-17 / columns 8-23 (attribute `$00`) inside a frame. The party's mark (on the planet itself) is sprite 0, tile `$100 + MT_MARK`, at the cell
  (camera + (128, 96)) / 16 (the leader stands there; `$C800` is cleared in the menu), blinking. Afterwards
  FAR_MAP_RELOAD = LABEL_3D47 (it maps its own banks and returns into Stub_Far) loads the game's picture again
  (tiles from `$000`; the 4 tiles `$BC-$BF` it does not use keep ours, nothing shows them, and the map reloads all
  its tiles when the menu closes).
- Tested: picture and mark on Palma; planet -> floor -> planet pages; VRAM / CRAM of the Pause menu before and after
  (only the unused `$BC-$BF` differ); SAVE / CONTINUE of the planets' record; lockstep of the routes.

### Towns and the ZOOM (half size)

- **Areas** (`ps_map_inc.py view_inc`: only facts and our names): an area = a planet (its 8 x 8 screens, round) or
  a town (`TOWN_SCREENS` of `ps_build_patch.py`: tile set + screen rectangle, 20 of them; Skure and Twintown have a
  surface map in tile set 8 and the town in 9). `ViewArea` (16 bytes an area: screens, size, planet, place, tile
  set), `ViewName` and `MapOrder` are in bank 34.
- **The pictures are made by the console** from the user's ROM (the patch holds none of the game's pictures; a patch
  with them baked in grew by 57 KB of SEGA art). `ViewBuild` (FAR_VIEW_BUILD, bank 35):
  - `VbSetup`: the tile set's record (`$0DF1 + 14 ts`): screens table / bank, metatiles' bank, the 17-byte palette;
    the 16 colors (`OutPal`) go to the background palette as they are (the frames' and letters' colors 1 and 2 are
    the same in every tile set), `VSpr` = the first of them that equals the sprite palette's color 0 (town metatiles
    with the sprite palette use only that color).
  - `VbUsed`: the metatiles on the area's screens (decoding their runs; a byte a metatile in `VB_FLAGS` meanwhile,
    then the bits of `VB_USED`), and the ROM tiles they use.
  - `VbTiles`: each ROM tile not made yet, in the order the ROM packs them (LABEL_3FA's format: four streams, one a
    bit plane; tiles not needed are skipped run by run, `SkipStream`). A town's: 4 x 4, each 2 x 2 block its most
    common palette index; equals: one that is not the tile's most common index, then the first (`Blocks` decides it
    from which of the four are equal, the same result for all 16^5 inputs). A planet's: only its two most common
    indices and counts. Kept in the cartridge RAM's first page (MAP needs 32 KB): `VS_TW` (towns, 405 tiles) as bit
    planes (8 bytes), `VS_OWST` (planets, 413 tiles, 3 bytes), `VS_DONE` (bits), `VS_KEY` ("VW" + version). So each
    ROM tile is made once per save file; every town shares the town set's. `$A000-$ACE7` is free (it held the
    planets' 4 x 4s for the half-size planet ZOOM, which the full view replaced).
  - `VbMetas`: a town's metatiles from their four 4 x 4s (mirrored / upside down by `MirrorTab`, a page of its own,
    and the row order; the left and right quarters joined with RLD) into a tile at `$000-` (the same tile once: a
    sum table `VB_TAB` + a VRAM compare); `VS_MAP` = metatile -> tile; for a planet's picture only each metatile's
    main color (`VB_MAINS`, from the quarters' `VS_OWST`). Towns 13-60 tiles: all fit `$000-$0BF` (the build checks
    it).
  - Work RAM: `MapTileBak`'s room (parked in the cartridge RAM's second page while MAP is shown), 704 bytes.
    ROM data is read in slot 1 with the interrupts off (`RomCopy`, `VbSlot1`), bank 1 back before `ei`.
  - **The music:** the frame interrupt plays it, so nothing in MAP keeps the interrupts off for long. The four
    streams' starts come from the build (`VStreams`, `ps_map_inc.py stream_starts`: positions in the ROM), not from
    a scan of the whole set; `SkipAll` skips in pieces of 64 bytes and `VramRaw` copies in pieces of 128 (each
    sets the VRAM address again: the interrupt writes the VDP's), with the interrupts on a moment between them.
    Before, a town's first page, a page change, the full view's way in and out and a floor's ZOOM held the
    interrupt off for up to 5 frames: music ticks were lost (11 on a route through Palma, a town and its full
    view). Measured with the runner's `SMS_IRQ_TRACE` (the time between frame interrupts): on five MAP routes no
    gap of more than 1.5 frames in MAP's code now.
  - Time (PC build, frames from the press until the page is finished): Palma's picture the first time 203 (its 320
    ROM tiles), again 101; Motavia / Dezoris the first time 166 / 175; Camineet the first time 75, again 26
    (measured before the music fix). The frame interrupt takes about 7 %. Measured with a `-DSMS_CYC_WATCH` build
    of the runner (`--cyc-watch <address> <csv>`: the Z80 cycle at each hit of an address; bank 35 addresses can
    collide with other banks' in slot 2).
- **Cells** (`ViewCells`: a screen row, some of its columns): `MtRow` (bank 34; FAR_MT_ROW for bank 35) decodes the
  needed screens' runs in the ROM, each metatile's tile from `VS_MAP` (`MtTile`), into `VCache` (32 x 22 bytes in
  `MapTileBak`'s room: a tile, or `VC_BLACK` = outside the area / not seen); `ViewOut` writes its columns 1-30 to
  rows 1-22 (attribute `$00`; black = tile `$100 + MT_BLACK`, attribute `$09`) and the frame's sides to columns 0
  and 31 (`FRAME_L` / `FRAME_R`, as the planet page's frame).
- **Pages**: 0-2 the planets, 3- the floors' parts, 128- the towns (area = page - 125); Left / Right go through the
  groups of `MapOrder` ("Dungeon pages" above). A town page needs MAP opened on a map (`MapPlanetOk`, as the
  planets: LABEL_3D47 loads the map's tiles again) and its place visited (`Visited`, TELEPORT's bits, marked every map
  frame from `PlaceScreens`). MAP opens on the town the party is in (`TownHere`: the tile set `$C308` and the party's
  metatile, camera + (128, 96), inside the rectangle).
- **Screen** (`ViewDraw`): the name in the top frame, the help line in the bottom one, the frame's sides on columns
  0 and 31; inside, rows 1-22 x columns 1-30 = 30 x 22 metatiles (screen row r / column c shows metatile row
  `ViewOY` + r / column `ViewOX` + c, so a 2 x 2-screen town's outer rows and columns are under the frame: Camineet,
  32 x 24, loses its outer half of a cell each side). `HomeAxis` centers a town on the party (else on its middle) in
  the 30 x 22 inside, kept within the town (origin -1 to size - 31 / - 23: its first and last column / row come out
  from under the frame when the party is there); a town smaller than the inside sits in its middle (negative origin),
  the rest black. The party's mark is sprite 0 (`ViewMark`, inside the frame only). Button 2 is the town's full
  view (below). A planet's and a town's half-size ZOOM (`ViewScroll` moved `VCache` a column / row and made only
  the new one) was removed once the full view replaced it; `ViewScroll` is a floor's ZOOM now.
- **No tearing:** a floor's ZOOM step (`ZoomScroll`) is written into the name table not shown: the second
  one at VRAM `$2800` (register 2 = `$FB`; tiles `$140-$16F`, which MAP does not use; kept in page 1 at `NT2_PARK`
  `$BB00` rows 0-19 and `NT2_PARK2` `$8300` rows 20-23 from the first step on, put back at MAP's end: `NtPrep`,
  `NtRestore`; rows 0 and 23 copied from `$3800`). `NtApply` sets register 2 right after the next frame interrupt
  (`NtPend`, the vertical blank) and the other table is drawn next (`NtDraw`); `NtHome` shows `$3800` again when
  the ZOOM ends or MAP closes, since everything else draws there. The blinking floor cell (`ZoomCell`) goes to the
  table shown. Before, the 22 rows went straight to the screen over about 11 frames a step (Palma).
- An arrow pressed moves one step; held, it goes on by itself after `VIEW_REPEAT` (12) frames (`ViewRep`), so a
  short press is one step.
- **A floor's ZOOM** (`ZoomFloor`): the 22 symbols at 16 x 16 (`ps_map_inc.py BIG`, 73 tiles after deduplication,
  `ZoomTiles` / `ZoomQuarters`) at `$000-`, 16 columns x 11 rows from `ViewOY` (up / down), the party's cell blinks
  as 2 x 2 tiles (`ZoomCell`). The frame's sides (`RowSides`) are on screen columns 0 and 31, over the outer half of
  the first and the last column (the floor in the frame's middle); a blinking edge cell writes only its inner tiles. Only where the tiles can be given back (`FloorZoomOk`): on a map (LABEL_3D47) or in a
  dungeon, where `FAR_VIEW_RELOAD` (bank 35) does `xor a ; jp $6AE5` (the view at rest, as LABEL_6925 after an
  event) before the screen comes back. Every view frame of the game fills 192 tiles (`$000-$0BF` even frames,
  `$100-$1BF` odd ones), so frame 0 gives all of `$000-$0BF` back.
- Tested (PC build): the tiles, background palette and every name table cell equal `ps_map_inc.py view_build` for
  Camineet, Camineet shown from Palma and Scion; the
  planet pictures' seen tiles equal `planet_picture` (Palma, Dezoris); VRAM / both palettes / name table of the Pause
  menu before and after equal (Palma: the unused `$0BC-$0BF` as before; the dungeon: only the menu cursor's blink);
  lockstep of the four routes final SAME (during the long builds the RAM differs at a few checkpoints: interrupts
  taken at other points; the same after); the 56 suite scenarios (dng12 ends on a VRAM-only blip at frame 15000, the
  same at 15060).

### The full view (button 2 on a planet's or a town's page)

- The area at the game's own size (its tiles and metatiles, as when walking), the party's metatile in the middle
  (else the area's). Arrows: a step of a metatile (16 pixels), 4 pixels a frame for the first two, then 8;
  diagonals too. A planet goes round, its quarters not seen are black (MAP REVEAL = ALL: none); a town's camera
  stays inside its rectangle (its screens in `TOWN_SCREENS`; what lies around is black). Standing still for 8
  frames: the frame, the name and the help line over the edge; an arrow takes them away first (column 0 hidden
  while moving: register 0 bit 5). Button 1 / 2: the page again; PAUSE closes MAP. The town pages' help line says
  2 ZOOM now (every town has its full view); the half-size ZOOM is a floor's only. Code: `map_full` (bank 34:
  entering, leaving, the frame's text), `map_full35`, `FvTiles` and `fv_areas` (bank 35).
- The Pause menu's tiles: `$000-$0BB` the picture, `$0BC-$0BF` what MAP's page left, `$0C0-$0FF` the font,
  `$100-$19C` still the set the game walks on (MAP's own `$100-$115`). The area's set is unpacked from `$000` on
  (`FvTiles`: LABEL_3FA's four streams a tile at a time, 32 bytes straight to VRAM): to `$115` when it is the set
  the game walks on, else all of it (the planets' 413, the towns' 405), and on leaving the walking set's
  `$116-$194` again. Kept in the cartridge RAM meanwhile: the font (`FV_PARK_A/B`), the name table's rows 24-27
  (the frames' tiles `$1F0-`, `FV_PARK_C`), `$195-$19C` (`FV_PARK_F`; NtRestore has freed NT2_PARK / NT2_PARK2
  first), in the first page `$0BC-$0BF` (`FV_PARK_E`, after STAT_LAST's 30 bytes) and the mark's 4 tiles
  (`FV_PARK_D`, `$A000`: the room the planets' 4 x 4s had). MAP's own tiles from the ROM again. About 40 frames
  from the press to the picture (55 for a set the game does not walk on).
- The letters (A-Z, 1, 2, the blank), the three frame pieces and a black tile are copied to 33 tiles below `$100`
  that the area's map never uses, the mark to 4 in a row from `$100` on (`FvAreaTab`, made by `ps_map_inc.py
  fv_slots` for every area: tile numbers only); `FvCodeIx` finds a tile's copy.
- The party's mark: a disc filling its 16 x 16 metatile (`MARK16` in `ps_map_inc.py`, `FvMarkTiles`; MAP's sprite
  palette: gray edge, light blue inside), sprites 0-3 as 2 x 2 tiles, blinking. `FvMark` puts its corner on the
  metatile's (`$C900` y, `$C980` x, `$C981` the first tile); `FvTick` writes the four in the vertical blank.
- The scroll: `$C300` = -x, `$C304` = FvVs (moves with y round the name table's 28 rows). The camera is the tile
  set's map pixel (2048 x 1536). The name table holds tile columns c0 + 1 to c0 + 32 and rows r0 to r0 + 24 of the
  camera; each frame the new column / row (25 / 32 cells, from the game's 2 x 2 screens at `$CC00-$CFFF`, made by
  its own LABEL_723D as the camera crosses a screen; black where not seen or outside) is made after the move and
  written in the next vertical blank, the top row first. MAP's frame wait is `$02` meanwhile (the interrupt only
  plays the sound); FvTick writes the scroll registers, sprite 0 (the mark) and reads the pad itself, so the cells
  fit in the blank. The sprite palette's first color is the tile set's 17th (town metatiles with the sprite
  palette use it). Leaving: everything kept, `$C260-$C262` and the game's screens (LABEL_723D for its camera).
  The display is off meanwhile (`ScreenOff`: register 1 = `$A0`, black backdrop), then the page comes behind the
  loading screen (below); PAUSE in the full view leaves it off until MAP's end has made all colors black
  (`ScreenOnNow`).
- **The loading screen** (every change of page or view): the screen shows the frame with black inside while the
  new one is drawn into the name table not shown, which is then shown in a vertical blank (`NtShow1` / `NtShow2`:
  register 2, `NtDraw`, the display on). Before, the new name sat over the old picture, a page came row by row and
  a floor's ZOOM was written over the page in view.
  - Left / Right and back from the full view (`PageLoad`): `LoadScreen` writes the frame without words and
    `MT_BLACK` inside into `$2800` (its tiles parked by `NtPrep`), shown; `ShowPage` draws into `$3800`, and while
    `NtMirror` is set `PutRow` also writes rows 0 and 23 to `$2800`, so the new name and help line appear on the
    loading screen as soon as the page writes them; then `$3800` is shown.
  - A floor's ZOOM: entering, its rows and help line go into the table not shown (`NtPrep`, its tiles at `$000-`,
    which the page does not use) and `NtPend` shows it; leaving (`ZoomLeave`), the ZOOM is copied to `$2800` if
    `$3800` shows it, the page is drawn into `$3800`, then shown. No black at all.
  - Into the full view: its tiles cover the font (so no name), `MT_BLACK` and `$2800`. The loading screen goes to
    `$2800` (shown), then to `$3800` with a frame tile in the sprite palette inside, the sprite palette all black
    (`SprBlack`); `$2800`'s tiles back (`NtRestore`), and the tiles change behind it. Only while the picture is
    written into `$3800` (`FAR_FV_FILL`, the frame, the colors) is the display off. The backdrop of a display
    turned off is the sprite palette's first color, in the full view the tile set's 17th (a town's green): it is
    written only after the display is on, and `FvOff` makes it black in a vertical blank before the full view ends.
  - Checked frame by frame (`Tools/sms/ps_map/chk_frames.py`, `frames_all.sh`: before, black or loading screen, then
    the finished screen, nothing else):
    Palma to Camineet, Camineet to the page before, floor to floor, a floor's ZOOM in and out (out from either
    table), into and out of the full view (Camineet, Palma).
- Tested (PC build): every frame shown while moving and at rest equals the area drawn from the ROM alone, pixel for
  pixel (Palma 8 directions, both speeds, into quarters not seen; Motavia, Dezoris with SEEN and ALL; Camineet and
  Scion, against their edges); 8 pixels a frame each way and diagonally; leaving MAP to the Pause menu after it
  equals `main`'s (VRAM, CRAM, registers; RAM but the stack, the sound driver's and the cursor's blink) for Palma,
  Motavia, Camineet, Scion, a town seen from its planet, Palma and Dezoris seen from a town, and after a ZOOM step on
  a floor or Scion had parked the second name table; lockstep of a full view route and the four MAP routes final
  SAME (isolated one-checkpoint blips); the 55 MAP cases equal `main`'s but the ZOOM ones and the town pages' help
  line.

### MINI MAP: a small map in the dungeon view (bank 36, `src/mini_map.asm`)

TRAVEL page: OFF (default), NORTH (north is up, as on the MAP screen), AHEAD (the way the party looks is up); `$C4EA` bits 3-4.
The 7 x 7 cells around the party in the window frame's tiles, columns 22-30 and rows 1-9 of the view, in MAP's symbols and
the cave's colors, with MAP's idea of what has been seen (REVEAL = ALL counts too). None on a dark floor, in the ending and with a cartridge
of 8 KB. The ending walks through floors `$3C` and `$3B` as a scene (mode `$0D`, script `$AB`); who goes there by TELEPORT
(mode `$0B`) has the map (user's question, 2026-12-26). These two floors have different colors, so every view at rest sets the colors' targets
(`$C258-`) again: they come with the fade of the stairs.

- **Into every picture:** the game puts a picture of the view together at `$D000` (LABEL_6B62 unpacks it, LABEL_6C46 adds
  passages and doors) and a frame interrupt copies all of it (modes `$0C`, `$10`). LABEL_6AED ends with `call $6C46`:
  `Stub_ViewEnd` there lays the box in afterwards (`Mini_View`). At rest (pictures 0 and 6) it is made new; in a step's
  pictures it is the one made before. A step takes 38 instead of 37 frames, a turn 49-50 instead of 48. LABEL_6B3A, which
  builds the view again after a battle or a talk, has no hook on purpose: the map comes back after the last message.
- **Place:** a door's picture, also while it opens, is columns 10-21, rows 4-21 (`$D114`, 12 x 18): 7 cells are the most
  that fit beside it.
- **Tiles:** each of the 38 pictures (table `$705F`, 6 bytes: bank and address of the tiles, of the name table) unpacks
  192 tiles, to `$000-$0BF` (even numbers) or `$100-$1BF` (odd): no room there. The 20 tiles `$0EC-$0FF` behind the font
  are free in a dungeon, and MAP's symbols BLACK to YOU_W are just 20. With LETTERS = SMALL the small letters live there:
  `Mini_Hide` loads them again (`FAR_LOWER_TAIL`).
- **Colors:** windows and letters use the background palette (1 black, 2 white on every screen). Of the sprite palette
  1-7 are the text's (LABEL_6DF7: black, white, blue, light blue, red, orange, yellow) and 8-15 an enemy's, a person's
  or a chest's, which set theirs each time (`$C258-`): free while the map is shown. So the symbols keep MAP's colors:
  1, 2, 5, 6, 7 are the text's (`mini_inc` checks that they are MAP's too), 8-13 our own: the cave's floor, bricks and
  light edge, then the gem's and the exit's (`MiniColors`, a row for each color set; `MiniSet`, the row of a floor).
- **Away and back:** windows and enemies never share the view with it. `Mini_Hide` puts back into `$D000` what the box
  covers (kept when it was laid) and lets the next frame interrupt show it (mode `$10`: the colors and `$D000`): when the
  player menu or the Pause menu opens (FAR_MENU_ENTER), a message (FAR_MSG_OPEN), and before a battle is set up or a
  person appears (`SceneStart`). Back: `MiniIdle` in the dungeon's button test (every frame without an arrow held), when
  `MiniOn` is 0 or the view at `$D000` has not the box's corner (`$11F1`, which no picture has there), or the next view at
  rest while an arrow is held.
- **Faded out** (`$C232`, the text's white, is not `$3F`: a dungeon entered, the end of a scene): only the colors' targets
  (`$C258-`) are set, so the map fades in with the view.
- **Pits:** the fall scrolls the screen (`$C304`) and blanks the frame's tiles (`$7E00-`), so the map goes when the party
  steps on the pit's cell and comes back at the bottom.
- **RAM:** MsgBuf (`$DA18-$DB5B`, free while no message is open) holds the box and what it covers (162 bytes each);
  `MiniOn` is `$DFF1` (TitleBuf's first byte, the start screen's only). `Mini_Seen` (bank 34) sets `MapSeen`, `MapF` and
  `MapHere` as MAP does, so MAP's own `CellTile` tells a chest, an event and a pit apart (a cell of value 8).
- **Room in bank 1:** LABEL_5FFE (a battle's setup) and LABEL_617D (a person) begin alike: bank 3 and two clearing loops, 31
  bytes. `SceneStart` has that done in bank 36; the stubs live in what is left (`$6004`, `$6187`; 8 and 3 bytes free). A
  place where the game clears or copies inline is worth more than squeezing our own stubs.
- **Dispatch:** the ids from `FAR_MINI_FIRST` (95) go on from bank 35 to bank 36 (`Call36`).
- **A dump can show half a map:** the game's copy of `$D000` takes longer than one vertical blank (it stays ahead of the
  beam), so the VRAM at the end of a frame may have the new rows above and the old ones below.
- **Tests:** `Tools/sms/ps_map/mini.py` compares the box cell for cell with a reference made from the floor in RAM and the
  original ROM's tables: random places on all floors, random play (menus, battles, small letters), scans of steps,
  doors, chests, talks, scenes, pits, stairs.

## Font swap (capitals and lowercase built)

The user's wish: ORIGINAL, the new font in capitals, or the new font in capitals and lowercase (Pristine
Bold by DamienG), with full words in place of the 4 and 8 letter ones.

### Where the font lives

- Tiles `$0C0-$0EB` (44: blank, `0-9`, `A-Z`, `, ; . ! ? - "`), 4bpp (colors 1 = background, 2 = letter),
  packed at bank 16 `$BAD8`. The frames and cursor are tiles `$1F0-$1FB`, stored behind the visible name
  table (`$3E00-$3F7F`).
- Loaded by the same three instructions (`ld hl,$BAD8 ; ld de,$5800 ; call LABEL_3FA`) at **five places**:
  ROM `$0664` (load a game), `$0F8C` (dungeon), `$3CBF` (interaction: menus, talk, battles), `$434B`,
  `$4684`. Hooking those five covers every text screen.
- Characters become tiles through the table at `$7D17` (two tiles per character: the row above and the
  letter; the apostrophe is the comma on the row above). It is read at `$3174`, `$33DE` / `$33FA` (dialogue),
  `$358D` (item lists) and `$3961` (shop lists). Numbers are written straight as tiles `$C1-$CA`.
- Menu and status windows are ready-made tile pictures in ROM, not text: they need their own rewrite
  (full words need wider windows too).
- The name-entry screen has its own letters (`$0C1-$0DA` from bank 15) and keeps them in stage 1.

### Free video memory for lowercase

Measured on 484 video memory dumps (the 56 suite scenarios at 8 points each and the intro), 306 with the
font loaded, plus the map data:

- **`$0EC-$0FF`: 20 tiles never on screen while text is up.** The planet and town tile sets put graphics
  there (and in `$0C0-$0EB`), but text never appears over the map: the menu opens over a picture screen, and
  the map is loaded again afterwards (it has to be, the font overwrites `$0C0-$0EB`). So the lowercase can be
  loaded together with the font.
- Nothing else is free: enemies fill `$100-$19E`, effects `$1A0-$1BF`, pictures reach `$0BF`, and
  `$1C0-$1FF` is the name table, the sprite table and the frames.
- 26 letters are needed. In Pristine Bold **`d` is `b` mirrored and `q` is `p` mirrored** (checked pixel by
  pixel), and the name table can mirror a tile: **24 tiles**.
- The last four come from characters mixed case hardly uses: capital `X` (starts no word in the script),
  `;` (4 uses, becomes a comma), `"` (no use found in the script; verify when the script is decoded) and
  one more. Open choice for that one: draw the digit `0` with the capital `O` tile (recommended), or give up
  capital `Z` (`ZE`, `ZEM`, `ZIS` in the Dezorians' speech).

### Upper and lower case (LETTERS = SMALL, `$C4EE` bits 0-1 = 3)

The script stays as it is, in capitals; the case is chosen as each character is drawn, so the patch holds none
of SEGA's text.

- **The draw:** every message character goes through `LABEL_33D6` (messages, full-screen story text, dictionary
  words, inserted names). `$33D6-$340A` now calls `Far_Char` (bank 33) and falls on into `$340B`.
- **A capital** where a sentence starts (`CapState`, set when a message opens and after `. ! ?`), where the
  script byte is marked in `CapMap` (1 bit per byte of banks 2, 3, 12: proper nouns and the word I, found by
  `ps_build_patch.py`'s name lists), or, for a name from elsewhere (character, item, enemy), at each word.
  Lists (`PutName`) use title case and leave `CapState` as it was.
- **Tiles:** `$C0-$FF` hold the blank, digits, capitals but `J`, `, . ! ? -` and 23 small letters (`$D4`, `$E6`,
  `$EB` = the `J ; "` tiles, and `$EC-$FF`); `d` and `q` are `b` and `p` mirrored. `J j ; "` are loaded into
  `$1A0-$1A3` when one is drawn: they occur only outside battle, where nothing shows those tiles. Capital `X`
  and `Q` cannot move: the menu pictures use them.
- Our arrow tile is `$19F` (enemy art ends at `$19E`, Lassic).
- **Ready-made pictures that use font tiles:** the save slots' window (in battery RAM; `Far_SaveList` draws a
  `J` from `$1A0`) and the name-entry keyboard (`Far_NameEntry` loads Pristine's capitals). The credits load
  their own letters.
- The intro plays before the New Game code: `Stub_Intro` applies the title screen's settings first.

### ON / OFF

- Setting: `FONT` = DEFAULT / PRISTINE / PRISTINE Aa, two free bits in `$C4EE`, per save slot like the others.
  It belongs on the EXTRAS page, which has a free row.
- At the five load sites our loader unpacks the game's font or ours into `$0C0-$0EB`, and in mixed mode
  the lowercase into the free tiles. Changing the option reloads the tiles at once, a few per frame.
- The build reads `Fonts/zx-origins/pristine/Pristine Bold.ch8` (the user's own download, never committed).
  Without the file the build should leave the option out and say so.
- Credit in the README: "Pristine font by DamienG <https://damieng.com/zx-origins>".

### Full words

A separate step from the font, and larger: every place that holds 4 or 8 letters. To list and size:
player menu (`STAS MAGC ITEM SRCH SAVE OPTN` -> `STATS MAGIC ITEMS SEARCH SAVE OPTIONS`, the window grows
from 6 to 9 tiles), battle and item menus, status windows (`LV EXP MST` ...), shop windows, the 8-letter
item and enemy names (`SHT. SWD`, `GR.DRAGN`: the tables, the windows that show them and their background
buffers all widen) and the save list.

### Built (stage 6)

FONT = DEFAULT / PRISTINE / POLARIS (Polaris is the font PSRP uses) and LETTERS = CAPITALS / SMALL on the TEXT
page. Both are `$C4EE` bits 0-1: SMALL is value 3 (PRISTINE with bit 1), so LETTERS is bit 1 and its row is there
only while bit 0 is set; another font draws the row blank and the cursor steps over it. The build tool turns the user's `.ch8` into 44 tiles
(background color 1, letter color 2) in bank 32 (`NewFont1`, `NewFont2`); without the file the row and hooks are left
out (`HAS_FONT`). It also copies the game's own packed font from the user's ROM into bank 32
(`GameFontCopy`). Each of the five load sites (`ld hl ; ld de ; call LABEL_3FA`, 9 bytes) is now `ld
a,FAR_FONT ; call Stub_Far ; call nz,LABEL_3FA`: `Far_Font` writes ours and returns Z, or returns the game's
HL / DE, so no fixed-bank bytes are needed. A change in the OPTIONS window shows at once: PRISTINE writes our tiles,
DEFAULT unpacks `GameFontCopy` with the game's loader (`LABEL_3FA`: bank 0, switches no banks, safe with
the display on).

Player menu in full words: the window is 9 x 13 tiles (`MENU_W`, picture made by the build tool), its
background buffer `$DEB4-$DF9D`, our variables `$DFB0-$DFEC`. The OPTIONS window covers the menu's right side.

### Small letters in the windows (LETTERS = SMALL)

Every window reaches the screen through three copy loops (`LABEL_3A68` a row a frame, `LABEL_3A83` at once, our
`CopyToVramNow` for the menu redraw); each calls `Far_Row` after a row, where the game stepped DE to the next
row. It reads the row back from video memory and rewrites it: every letter after a word's first becomes its small
tile (HP, MP, EP stay; "of" is all small). The stats rows come from two routines of their own with the same hook
(`$302A`, `$362D`). Text written straight to the screen calls `FixRow` itself (the item list's money row). On a
change of FONT / LETTERS `Far_Screen` converts the 24 rows on screen (rows 24-27 of the name table hold the
frames' tiles), to capitals before the small tiles are unloaded. `SmallSeen` (`$DFFB`): once small letters have
been on, restored rows are turned back to capitals when the setting is off; before that the hook does nothing,
and a change of FONT skips `Far_Screen`, so the new letters show at once. A FONT change first draws the LETTERS
row (there or blank), then loads the letters, so the row is never seen with the other font.
The hook must not run while cartridge RAM is in slot 2, so windows kept there are restored through work RAM
(`SramLoadRows`, 30 bytes at `$DE96`).

Converting a row takes longer than the screen takes to draw one. `CopyToVramNow` writes several rows without
waiting for frames, so with LETTERS = SMALL it starts when the beam has passed the first row (`WaitRowDrawn`,
the line counter): the beam stays ahead and the next picture shows the whole window. It lets interrupts in
between two rows. Without this a frame could show a menu half in capitals.

Font glyphs (`ps_build_patch.py` `font_rows`): the script's `"` is drawn in the tile row above the letters, so
the font's quote is moved down to the comma's height. The capital map marks the pronoun I before a space, `@`,
and (after a space or line break) before a line break code or a mark.

With FULL WORDS the stats window is our own (`Far_Status`, 15 x 15 at row 3, column 16): 14 rows of its background
in the game's buffer `$DC04-$DDA7`, the last at SRAM `$9E00` (the equipment and spell windows open on top of it).

## TELEPORT

A seventh player-menu entry, `FLY`, shown with `$C4EF` bits 0-1 = 1 (VISITED) or 2 (ALL).

- **Places**: 50 records of 27 bytes (planet, map, y, x, floor, cell, facing, 20 name tiles), built by
  `ps_build_patch.py` (`teleport_places`) from the user's ROM: 17 towns (the Fly spot, else the gate, else the
  spaceship's landing) and 33 dungeons (an entrance record; floor `$FF` = a town). The table's order is the
  list's order **and the visited bit**: never reorder, only append. The entrance lists run into each other up to
  one `$FF`: a record belongs to the list that starts closest before it.
- **SPECIAL** (planet 3, listed with ALL only): record 50, the Credits Dungeon (floor `$3C` cell `$F7`, a
  script-only floor of the ending; way out to Camineet). It has no `PlaceEntrances` row, so its bit is never set.
  The list's RAM has room for 56 places, one per visited bit.
- **The jump** is the Fly spell's own path: the list sets `$C2D8 = 9`, the menu closes (LABEL_1C15, any value
  from 8 up) and its last `jp LABEL_787B` (`$1C79`) goes through `Far_Warp`, which gives HL its own record.
  A dungeon also gets `$C30C` / `$C30D` / `$C30A` and game mode `$0A`. LABEL_787B pops one level, which is right
  from the map and from a dungeon.
- **Visited**: `$C4F1-$C4F7`, one bit per place. The game has no reference to `$C4F1-$C4FF`; over the 56 test
  scenarios they are only read by block copies. Towns are marked every map frame (`$0B14`, the party's screen
  against `PlaceScreens`), dungeons on GameMode_LoadDungeon (`$0F80`, floor and cell against `PlaceEntrances`).
- **Menu**: 13 or 15 rows (`MenuPicture` / `MenuPictureFly`, buffer `$DEB4-$DFC1`); switching the option while
  the menu is open puts the old background back before saving the new size.
- **Stubs**: the freed room of bank 1 is full; TELEPORT's stubs sit in bank 0's padding at `$000F-$0037`.

## Item sorting

A SORT entry in the box for a chosen item; `$C4EF` bits 2-3 = 0 (OFF), 1 (TYPE), 2 (NAME). Display only.

- **The list** draws from `ViewIds` (`$DFD0-$DFE7`), a copy of the inventory made when it opens (LABEL_3521),
  insertion-sorted by a rank table per mode (`RankType`, `RankName`, built by `item_inc`): LABEL_352D's
  `ld hl,$C4C0` (`$354D`) reads it instead.
- **The pick** (`$350F`, the end of LABEL_34D5): the id from `ViewIds`, then its first slot in the real
  inventory goes to `$C29B`. Alike items have no state of their own, so any of their slots is right. Use,
  equip (the old weapon goes back into that slot), drop, sell and the "inventory full" swap follow from it.
- **The box** (`$21D6-$21F4`, replaced in place): 9 x 7 tiles with full words; the game's was 7 x 5 (USE, EQP,
  DRP). Its background and then the sort box's lie in `$D8A4-$D921`. After a choice the item list is closed and
  opened again (`jp PlayerMenu_Item`). The sort box's cursor starts on the mode in force (`$2D60`, into
  CheckOptionSelect after it has zeroed the cursor).
- With more than 8 items, row 0 of the list is the page turn, and left / right turn pages: no button is free
  for sorting, hence the menu entry.
- With GAME = PLUS that row is drawn `<NEXT>`, centered (arrow tile `$19F`): each `NameListPage*` picture holds
  a second pair of rows (`ps_build_patch.py`), which `Far_ListDraw` picks and loads the tile for.

## Full words in the battle menu and spell lists

- Battle menu (LABEL_30C3 / `_30D5` / `_30E1`): 8 x 11 tiles from bank 32; its background goes to `MenuBuf`.
- Spell lists (LABEL_3478 / `_34C9`): 11 x 12 tiles; the six lists (bank 27 `$B6DF`) and the blank rows (`$BA3F`)
  are widened by `words_inc`. The background (264 bytes at `$DB74`) runs into the item list's buffer `$DC04`:
  the two are never open together.

## The Pause menu

- **The interrupt** (`$0066-$0083`, the game's 30 bytes: `MainSetup` starts at `$0084`; plus `$0031-$0037` and
  `$005C-$0065`, free before): on a map or in a dungeon (`$C202` = `$09` / `$0B`) with GAME = PLUS it only sets
  `PauseReq` (`$DFE8`; `Stub_PausePlus` in bank 1 tests the bit); NORMAL, the ship and interaction mode flip
  `$C212` as the game. (Until 2026-12-14 the handler's padding wrote `$00` over `MainSetup`'s `di` at `$0084`:
  harmless, the reset vector has done `di` already, but fixed.) The game's pause is not its pause loop: the frame interrupt stops serving while
  `$C212` is set, so a hook in the loop only fires when the press lands between two frames.
- **Map**: the per-frame hook sets the held button bit once no step is running, so the game opens its menu the
  usual way. **Dungeon**: `$6802` (`ld a,($C205) ; and $30`) calls the menu.
- **The menu** (`$1BE8`, in place of `call $36DD ; call $2ED9`): with `PauseReq` it draws its own 9 x 5 window,
  runs its own loop (`PauseMenu` `$DFE9` = 1, so the interrupt turns PAUSE into a close request) and leaves
  through the game's close path (`$C2D8 = $FF`).
- **STATS**: rows 0-17 are saved to `$D8A4` (1152 bytes, the buffers of windows that are not open then), four
  16 x 9 boxes. The EXP per level is copied from the ROM's level tables (bank 3: `$B8AF`, `$B99F`, `$BA8F`,
  `$BB7F`, 8 bytes per level, word +4 of row `level`) into bank 32 (`stats_inc`).

## AUTO BATTLE

- The battle menu (LABEL_108A) draws the command window (`call LABEL_30D5`, `$1095`), sets the cursor at
  `$7882` with 4 entries and calls `CheckOptionSelect` (`$2D51`), which waits for frame interrupts of type 8
  and returns the entry in A and the buttons in C. So the frame interrupt can answer it: Far_Pad
  (`$01C5`, after ReadPad `$0339`, before the cursor `$2E62`) sets `$C26B` = 0 and `$C205` = button 2, and
  clears `$C268` (no cursor). Far_BattleDraw sets `AutoMenu` (`$DFEC`): only the battle menu is answered.
- The game reads the pad only in some interrupt types (not during texts and animations), so a tap was often
  lost. The interrupt's common end (`$0143`, `xor a ; ld ($C208),a`) also reads port `$DC`: any button sets
  `AutoOff` (`$DFEB`), also set at a battle's start (the 11-byte loop at `$1022`, moved to bank 32).
- PAUSE starts it: at a battle's start, with the option on, `PauseMenu` (`$DFE9`) = 2, so the PAUSE interrupt
  only notes the press (no change to the interrupt); Far_Pad turns `PauseReq` into `AutoOff` = 0. The battle
  is a `call` with many exits, so "over" is the next map or dungeon frame (BattleOver); until then PAUSE does
  not pause.
- Room in bank 1 for that check: the followers' walk-animation stub moved to bank 32 (`Far_WalkAnim`).
- While the party attacks by itself the command window is not drawn (its background is still saved and put
  back).
- Window limit: the OPTIONS window's background buffer (`$DB74-$DEB3`) holds 16 rows, 5 options. A sixth row
  does not fit, so BUG FIXES is on a fifth page.
- The PC build's Y / V auto attack is separate and unchanged.

## Full words: names and wider windows

`FULL WORDS` = `$C4EF` bit 4. The name routines are in bank 33 (`NameCall`, in the room of LABEL_352D / `_356B`,
maps it); each works from one of two layouts (`LayoutShort` = the game's, `LayoutFull`), picked by the bit.

| Window | Game | Full |
| --- | --- | --- |
| Message box (`$31E1`, `$3220`, `$3439`, `$346C`; line starts `$31F4` / `$323A` / `$3425`) | 20 tiles from column 6, 18 letters | 27 from column 3, 25 (below) |
| Item list (LABEL_352D, `$3656`; cursor `$34FC`) | 10 from column 22 | 17 from column 15 |
| Equipment (LABEL_3707, `$374D`) | 10 from column 6 | 17 from column 0 (its right frame meets the stats window) |
| Shop (`$38CD`, `$38D9`, `$393E`, `$3919`, `$3999`; cursor `$3922`) | 16 from column 6 | 23 from column 0 |
| Enemy's name (`$30ED`, `$3105`, `$31AF`) | 10, columns 14-23 | the name + 2, its right edge the same |

The wider backgrounds do not fit in work RAM, so the list, equipment, shop and enemy windows keep theirs in cartridge
RAM from `$9800` (the save slots end at `$97FF`), through `SramSave` / `SramLoad` in the fixed bank; the frame
interrupt saves and restores `$FFFC`. The message box covers `$DA18-$DB5B` in work RAM. The spell lists use the
item list's area (the two are never open together): their 264 bytes in the game's buffer at `$DB74` would reach the
STATS window's at `$DC04` (the game's 144 bytes end just before it). The new names are the
`ITEM_NAMES` / `ENEMY_NAMES` lists of the build script, 15 letters at most.

**Line breaks in messages.** The game's text has no break code where a line is exactly 18 letters ("WILL SAVE THE
GAME" + "IN PROGRESS."): `LABEL_33D6` counts B down from 18 per letter and at 0 starts the second line by itself
(`LABEL_3420`, unless a control code follows). So B stays 18 with FULL WORDS too (`Stub_Line1` / `Stub_Line2` only
move the start), the break at `$3425` also starts in the wide box, and a name (`NameMsg` in the spare bytes of the
`$3279` hook, for `$3267` and `$3279`) adds its letters beyond the game's name to B before it is printed: the
line breaks where the game's does and only grows by the name's extra letters. Those are 7 at most (ZIRCONIUM
ARMOR, LACONIAN SHIELD; enemies 6, GREAT SCORPION), hence 25 letters. The name is copied to `NameBuf` ($65 after
it) also with FULL WORDS off (then the game's 8 letters, no extra). Until 2026-12-14 the box counted 24, which
broke words in every text that relied on the 18-letter break.

## The start screen and GAME (NORMAL / PLUS)

GAME is `OptByte0` bit 0 (`PLUS_BIT`). NORMAL (0) must be the game as released, so everything that was "always
on" asks it: the player menu (`Far_MenuCount` 5 entries, `MenuHeight` the game's 11-row picture
`MenuPictureNormal`, copied by `menu_inc`), the item box (`Far_ItemBox` / `Far_ItemClose` call the game's
`LABEL_3759` / `LABEL_376B`, cursor `$7A72`, three entries), PAUSE (above), the level-ups (above). Everything else
already follows its own option bit, and NORMAL has them all 0.

| Where (Rev A) | Was | Now |
| --- | --- | --- |
| `$05DC` (GameMode_Intro, 12 bytes) | `ld a,1 ; ld (Option_total_num),a ; call CheckOptionSelect ; or a ; jp nz,$0634` | `ld a,FAR_TITLE_MENU ; call Stub_Far ; or a ; ret m ; jp nz,$0634`: three entries; OPTIONS runs in `Far_TitleMenu` (bank 32) and returns `$FF` with GameMode_LoadIntro set |
| `$062E` (LABEL_5E8's end, New Game) | `ld hl,Game_mode ; ld (hl),8 ; ret` | `ld a,FAR_NEW_GAME ; jp Stub_Far`: the start screen's settings into `$C4EA-$C4EF`, mode 8 |
| `$06B9` (a save is loaded, cartridge RAM off again) | `ld a,($C316) ; cp $0B` | `ld a,FAR_LOADED ; call Stub_Far`: all six bytes 0 = the start screen's settings, else `set 0` (a Plus save, also one from before GAME); then the game's `cp` |
| `$07A1` (GameMode_LoadIntro, display off, 7 bytes) | `xor a ; ld ($C304),a ; ld ($C300),a` | `ld a,FAR_TITLE_DRAW ; call Stub_Far ; nop ; nop`: the same, our tiles, the OPTIONS row and the bottom line. The sound off and the title music stay the game's own, also back from OPTIONS: music and intro timer then start together. Choosing OPTIONS asks the driver to stop (`$C004` = `$DA`), so the window has sound effects only |

- **The title's picture**: its name table is unpacked to RAM `$D000` (`LABEL_6B62`, 32 x 24 words) and the frame
  interrupt copies it to the screen (the stars change it), so our entries go into that buffer: row 20 columns 10-16
  OPTIONS, row 22 columns 2-24 `(C) SEGA 1988 (C) PLUS 2026`. Its letters are not the game's font (7 rows, 2-pixel
  strokes, tiles `$C1-$FF` only for the letters on screen, color 2), so P, L, 2, 0, 6 are drawn by hand
  (`TitleGlyphs`, 1 bit a pixel) and the title's own (C), S, U are read back from VRAM (`ReadMask`) and recolored.
  Tiles `$100-$108` (empty on the title screen: register 6 points sprites there, and it has none). The line's
  color: palette 0 index 3 (`$0F`, gold; the user's choice of six mock-ups).
- **START / CONTINUE / OPTIONS in the chosen letters** (`TitleFont`): with GAME = PLUS and FONT not DEFAULT in
  the kept settings, the three words are written from `TitleWords` (bank 33, one 1-bit glyph per cell from the
  `.ch8` file, for PRISTINE, POLARIS and PRISTINE small) to tiles `$109-$11C`, color 2, and into the name buffer
  (rows 16 / 18 / 20 from column 10). The game font cannot be loaded into `$C0-$FF` here: the title's picture
  and letters use those tiles.
- **OPTIONS** (`Far_TitleMenu`): as CONTINUE's questions do (`LABEL_64D`): `FadeOut2`, the name table cleared
  (`$035A`), the game's font and frame tiles loaded from packed copies in bank 32 (`GameFontCopy`, `FrameTilesCopy`:
  bank 16 `$BAD8` / `$BD58`, `font_inc`), `FadeInScreen`; then `OptionsMenu` with `TitleCtx` (`$DFF0`) = 1: the
  first page starts at option 0 (GAME), `AutoPlus` sets PLUS when another row changes. On close the six bytes
  and a check byte (`$5A` + their sum) go to `TITLE_SRAM` (`$9F00`, outside the save slots, which end at `$97FF`,
  and the window buffers `$9800-$9DFF`) through `SramCopy` (bank 1: `$FFFC` = 8, `ldir`, off again; for code in
  our banks, which the cartridge RAM covers meanwhile). The title then loads again; its music goes
  on (notes held for the 20 frames of the load, noise channel off).
- **Room in bank 1**: `ScaleRate` (BATTLES, 33 bytes) moved to bank 33 as `Far_Scale` (B = the chance); that paid
  for `Stub_PausePlus`, `SramCopy`, `Stub_ExpCap` and the level-up test. Bank 1 has 10 bytes left.
- **Far IDs 53 and up** (`FAR_SCALE` ... `FAR_TITLE_DRAW`) go to bank 33 through `NameDispatch` -> `LateDispatch`;
  `FAR_TITLE_MENU` is tested first in `Far_Call` (bank 32: it needs `OptionsMenu`).
- **The OPTIONS window** now: no hint line; SET DEFAULTS is the last row of the last page (button 2 asks; PAUSE
  still does too); `<PAGE>` uses our arrow tile `$19F` (a 3 x 5 triangle, the left one mirrored; loaded by
  `BottomRows`: free while text is up, see "Font swap"), and `n OF m` starts one column further right, so both
  are centered. SET DEFAULTS keeps GAME.
- **Tested**: NORMAL against PS Plus PLUS on the same input (menu, item box, PAUSE, one level vs. 19, 65535 EXP
  stays at level 1 vs. 30); an original save loaded with the start screen at PLUS takes its settings; a Plus save
  under NORMAL keeps its own. A frame-by-frame RAM compare with the original game is not possible: our
  always-on hooks add work per frame, so a lag frame now and then lands elsewhere (the game's fade timer `$C21D`
  shows it first) and the same button timing gives other random battles. Up to the first map load (frame 4400 of
  the suite's base) the RAM is the original's, apart from the menu count of the title (3 entries) and a few
  sound-driver bytes while the title starts.
