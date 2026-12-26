# Phantasy Star: maps and side panel

Dungeon map (`ps_automap.c`, its pictures `ps_mapart.c`), overworld / town map (`ps_worldmap.c`), the menu's MAP page
(`map_page_*` in `ps_qol.c`) and the side panel (`ps_panel.c`), all in `Common/sms/PhantasyStar/`. RAM / ROM facts shared
with other features are in `phantasy-star.md`.

Phantasy Star Plus also has a map inside the ROM (MAP in its Pause menu: dungeon floors and planets): its own Z80 code
and battery-RAM records, the same "seen" rule as `ps_automap.c`. Player's view:
`Patches/sms/PhantasyStar/README.md` "The map"; hooks, RAM and layout: `RESEARCH.md` "The map (MAP in the Pause
menu)". The PC overlay's MAP page of the `ps-plus` build is separate (its `.automap` file). Its tests (55 cases,
page / full view / frame-by-frame checks against the original ROM, exits, timing, interrupt gaps, lockstep routes):
`Tools/sms/ps_map/README.md`.

## Dungeon data (ROM)

- `Dungeon_direction` & 3: 0 north (-y), 1 east (+x), 2 south (+y), 3 west (-x) (movement table at
  LABEL_6AE1-2).
- Floor layouts = `B15_DungeonLayouts` (file `$3DF6E` in all 17 ROMs; 4-bit cells, 61 floors, 16 x 16),
  unpacked to RAM `$CB00`. Cell & 7: 0 floor, 1 wall, 2 stairs up (floor + 1), 3 stairs down (floor - 1),
  4 door, 5 locked door (Dungeon Key), 6 magic door (Open / Miracle Key), **7 secret wall** (the 3D view
  draws a wall, but you walk through). Bit 3 = event: on stairs / doors a transition out of the floor via
  `B03_DungeonTransitionData` (another dungeon, a town / the overworld, or LoadMap if not listed); exactly
  `$08` = a chest / event if `B03_ObjectData` has an entry for the cell, else a **pit** (fall to floor - 1).
- `B03_ObjectData` (bank 3, Rev A `$AF5C`, Korea `$AD43`; found by `21 FF FF 36 03 21 lo hi 11 06 00`):
  186 x 7 bytes = floor, position, flag pointer (flag `$FF` = taken / done), kind (0 item, 1 Meseta, 2 / 3
  events), data.
- Hidden-at-start chests: the new-game routine (LABEL_5E8, right after clearing `$C300-$C6FF`) sets flags
  `$C600` (floor `$00` (6,3), item `$35`, enabled when Odin joins) and `$C604` (floor `$02` (7,1), Dungeon
  Key, enabled by the NPC at LABEL_4B9D if you have no key) to `$FF` = "no chest"; the script writes `$00`.
  Rev A clears with `ld (hl),l`, Japan with `ld (hl),0`; the map finds both flags in every build's
  new-game code.
- Stairs and doors move the party 2 cells (`LABEL_6731`, facing kept): it never stands on them, the
  passage is always the cell right behind it after arriving. All 44 entrance records (type `$0A`,
  LABEL_78BD) put the party on a floor cell with the exit directly behind, facing away.
- **3D view** (LABEL_6C46, offsets table LABEL_6C06): 1-3 cells ahead plus their left / right while the
  way is open; the first non-empty cell ahead (types 1-7, stairs too) ends the view; the 4th cell ahead
  only if non-empty.
- **Dark floors**: GameMode_LoadDungeon without the Magic Lamp (`$39`) on a floor not in LABEL_6DFE (lit
  without it: `$01 $02 $14 $15 $16 $21`) -> LABEL_6D7F leaves `$C315` = 0, the screen stays black,
  "CANNOT GO FORWARD, IT'S PITCH BLACK.", the player menu opens (LABEL_1BE1). FLASH (`$27`,
  ItemUse_Flash) sets `$C315 = $FF` and lights the floor, otherwise Game_mode = LoadMap (back outside).
  `$C315` stays non-zero inside a dungeon (stairs keep it), LoadMap clears it. Same code in all 17 ROMs
  (pattern `3E 39 CD .. .. 20 05 3E FF 32 15 C3`).
- Floor names: `DungeonID_*` in `ps1.constants.asm` (`ps_automap_floor_name`). The game text spells
  MAHARU (pscave: "Naharu"); pscave's dungeon pages use fan names, not used.

### Reachability and shared layouts (`Tools/sms/ps_dungeons.py <ROM>`)

The tool splits every floor into 4-connected walkable parts and seeds them from the entrance records,
the scripted entries (every `ld (Dungeon_position),hl` in ps1.asm), stairs (same cell, floor +-1) and pits
(floor - 1). Pictures: `python -I Tools/sms/ps_draw_floors.py <rom> <out.ppm> <floor>[:<cells>] ...`
(whole floors like the HUD map, marked cells framed yellow).

- Every part with 2+ cells is reachable: no hidden areas.
- Scripted entries: `$00 / $DE` LABEL_792A (Gothic Tunnel from the Spaceport side, needs `$C506`),
  `$15 / $9C` (LABEL_534B, the fake-Roadpass robot's jail), `$22 / $E6` + LABEL_661C = the pit "fall" ->
  `$21` (LABEL_4C70, Governor), `$3D / $F7` + fall -> `$3C` (ending).
- Shared layouts (a floor number alone cannot name the dungeon): `$00` = Medusa Cave (compass chest,
  entrance mid-south Palma) + Gothic Tunnel (Gothic <-> Palma Spaceport, NPC room) + Baya Malay Pass (2
  entrances NE Palma), 3 separate parts; `$10-$13` = Naula Cave (north of Scion) + Iala Cave (south of
  Scion); `$15` = Drasgow Warehouse + Dr. Mad's Lab (Abion) + the Roadpass jail; `$21` = Path to the
  Governor (2 Paseo entrances) + Governor's Palace B1F (script only); `$3B / $3C` = credits dungeon (ending
  only, no exit). Medusa Tower 5F-7F = Baya Malay Tower B3F-B1F.
- Oddities: floor `$15` cell `$EE` = an exit staircase walled in on all sides (the only unreachable
  cell). **Pit trap**: Laconian Shield Cave 1F (`$34`) cell `$51` (behind a door, left edge) is a pit,
  B1F-B4F have single-cell shafts at `$51`, so the party falls 4 floors into a closed 8-cell room on B5F
  (`$2F`: `$51-$73`, a chest at `$73`) with no stairs and no exit: only Exit or FLY = FREE gets out.
- Place names per part: `ps_fly.c areas_init()` splits every floor the same way, names each part from the
  dungeon entrance landing in it and spreads names through stairs / pits; `ps_fly_area_name(floor, cell)`
  = the floor-name variant ("Laconian Shield Cave B5F") or the dungeon's name. Used by the panel title and
  the MAP page (on the party's floor; browsing other floors lists every name of that layout).

## Dungeon map (`ps_automap.c`)

- Keyed by floor number. Cells: stairs up / down, door, locked, magic, secret wall, pit, chest /
  opened chest, event / done, an "E" in the corner of stairs and doors that lead out (exit / warp).
- **Events:** the party never steps onto a person or monster: the battle / talk starts when it stands right in front
  (LABEL_6963 with b = 1, also after a turn). The cell then gets the flag MET and shows the head of whoever was there
  instead of "!" (`ps_mapart_who`); a finished event the dimmed head and a check mark. So the map never tells who waits.
- **EXPLORED** counts all cells of the floor one can walk on that belong to the place the party was in (`place_cells`, by `ps_fly_area_name`): also the parts only other stairs
  lead to (32 floors have such parts, e.g. Medusa Tower 2F; until 2026-12-26 only the part one had been in counted, so it said 100 % too early), secret walls and the room below the
  pit trap; not walls, not another place's part of a shared layout, not the shafts one falls through (a single pit). At 100 % the whole floor opens: all walls; another place's part looks like rock.
- **Seen cells = exactly what the 3D view draws** (above), plus the 3 x 3 around the party.
- Recording waits for a settled state: after a floor change until the position moves or 90 frames;
  the layout must be non-zero and stable for 2 frames, and **>= 224 of 256 cells** of `$CB00` (low
  nibble) must equal that floor's ROM layout (`load_layouts()` / `layout_match()`; doors and chests change
  a few). Entering a dungeon sets `Dungeon_index` while `$CB00` still holds the previous dungeon's layout
  for some frames: without the check the map recorded the wrong cells.
- The party counts as in a dungeon only while `$C315` != 0, so a refused dark entry records nothing.
- Passages used are VISITED and their 3 x 3 revealed (`mark_used` / `mark_ahead`): on arrival from
  outside the exit behind (only if it is an exit, cell bit 3); after stairs the stairs behind (only when the
  position changed: a pit keeps it); a door walked through (2-cell jump); when leaving a floor by stairs
  the stairs ahead of the last cell (not when that cell is a pit); when leaving the dungeon the exit ahead.
- Hidden-at-start chests are drawn only after the map saw them available (cell flag AVAIL, persisted),
  else plain floor (as SEGA AGES).
- Options (DISPLAY page): MAP REVEAL = explored / whole floor (ini `map_reveal`), MAP SECRETS = shown / only
  where you stood (ini `map_secrets`, default shown).
- Drawn into a 780 x 780 picture (48-px cells, `map_image`) shown through the engine's hi-res `hud_image`
  (sharp at any window size), for the HUD page (as high as the page), the panel and the save-slot preview (one buffer
  each); redrawn only when what it shows changes (a hash over `art_cell` of the 256 cells, floor, party). Without hi-res
  (GPU `--internal-scale`, headless) and in a ROM without the picture tables `draw_glyph` draws plain signs.
- Legacy: MAP SIDE WINDOW (ini `automap`, default off) = a separate SDL window with 20-px cells; to be
  removed once nobody needs it.

### The pictures (`ps_mapart.c`)

The look comes from Will Mallia's maps (<https://www.smspower.org/Maps/PhantasyStar-SMS>, also on Sega Retro; user, 2026-12-26):
bricks and floor in the floor's own colors, small copies of the game's doors, stairs and chest, X = pit, heads of the people and
monsters. Nothing is copied from them and no picture is in our code: everything is decoded from the player's ROM.

- Tables and formats: header comment of `ps_mapart.c`. Each table is found through the code that uses it; the patterns match
  exactly once in all 18 ROMs (17 builds + Plus).
- 11 color sets for 61 floors (`$B5B9`, chosen by byte 2 of the floor's record `$B619`). The floor is drawn darker than in the 3D view:
  in some sets it has the walls' own color (yellow on yellow), and brightness, not color, must tell the way from the walls. Cells only
  seen are darker, never as dark as unknown ones (`at_least`). A black floor (ice caves) takes the walls' color.
- Signs work without colors: black rims, padlock / lion's head on doors, arrow up / down on stairs, a secret wall shows only the
  outlines of its bricks.
- Doors lie along the way (their two sides), stairs have their foot towards the party's side (`foot()`).
- **Versions differ in the data, not only in addresses:** the retranslations 2.6.1 pack the tiles of figures and chest in
  Phantasy Star Gaiden's format (`tiles_gaiden`; walls and doors as in the original); Korea packs the door pictures (bank `$1B`), has its
  open chest at frame `$3B` and draws four figures smaller or differently (both dragons, Titan, Medusa: own rows in `k_head`).
- Who stands where: battles name the monster in `B03_ObjectData`; the 12 persons are named by the scripts only (`k_people`, found by
  stepping up to each in the game). Monsters = background tiles (bank `$18`) + body sprites + arm; the scene table's address in the
  code already includes "- one record".
- Test: `Tools/sms/ps_mapart_test.c` (header comment): one line per ROM, the same in 17 of 18 (Korea: the same cells, own figures).
  Checked once against the running game: walls, doors, stairs, chest and all 24 figures, every pixel equal.

### Saved per slot (`<save>.automap`)

- File "PSAM\3" (v1 / v2 still load): per slot 1..5 the explored floors (cells + flags), visited maps
  with the last position per map, and the dungeon entrance cells stood on (FLY list).
- The game's save is detected when the battery-RAM slot block changes and equals RAM `$C300-$C6FF`.
  CONTINUE is detected within 10 s after leaving the title: the party block `$C400-$C4FF` equals a used
  slot exactly and >= 85 % of the 1 KB block does (the mode changes before the copy). Nothing is written
  with `SMS_NO_SAVE`.
- Engine helpers: `glue_sram_image()`, `glue_save_path()`.

## Overworld and town maps (`ps_worldmap.c`)

### Format (GameMode_LoadMap `$0B0x`, LABEL_723D, LABEL_744B, LABEL_3FA)

- `$C309` map -> `LABEL_DC1[map]` = tile set `$C308` (0 Palma, 1 Motavia, 2 / 3 Dezoris, >= 4 towns;
  several towns share one). `LABEL_DF1[tileset]`, 14 bytes: +0 screen-table pointer, +2 bank, +9 metatile
  bank, +10 palette pointer (16 BG colors), +12 entrance list.
- Screen table 9 x 9 words (8 x 8 + a wrap column / row; planets wrap); a screen = 16 x 12 metatiles = one
  256 x 192 screen, RLE (n < `$80`: repeat the next byte n times; n >= `$80`: copy n & `$7F` bytes; 0 end).
  The game keeps 2 x 2 screens unpacked at `$CC00-$CFFF`. Planet = 2048 x 1536 px.
- Metatile = 8 bytes at `$8000 + m * 8` in the metatile bank = 2 x 2 name-table words.
- Tiles (LABEL_3FA): 4 bitplanes one after another, each RLE as above, every 4th byte (overworld bank 29
  `$87B8`, towns bank 22 `$8570`).
- LABEL_787B stores the MAP number in `$C308`; LoadMap replaces it with the tile set ~36 frames later
  (mode is already `$09`). So the map takes the tile set from `$C309` (`ps_worldmap_map_tileset`), else
  map 5 (Palma Spaceport) was drawn as tile set 5 (Gothic) after every tube walk / town entry.
- The tables are found by code patterns in all builds; a ROM whose LoadMap calls another unpacker gets
  its tiles copied from VRAM after 30 frames in map mode.

### Drawing

- Planets are rendered once at full size (2048 x 1536, `g_world`, ~8-12 ms); 2 planet and 2-3 town
  pictures are kept (LRU), so panel and HUD showing different maps do not re-render each other.
- The view = a moving window into the picture centered on the party (3 screens wide, as tall as the box),
  pixel-smooth. The render equals the game's frame except sprites and animated tiles (Palma swamp,
  Motavia pits).
- Towns: the tile set's whole 8 x 8 table as one picture. Outside the town = the filler screen (the most
  common table pointer; metatile `$AD`, tiles 2 / 4 / 7 with the SPRITE palette = green grass), which the
  game camera does show beyond the wall; other towns of the same table are drawn as filler too (they are
  not neighbors). Filler screens are otherwise sprite color 0 (differs per town).
- Sprite palette (CRAM 16-31) is taken only after 16 unchanged frames and never from an all-black CRAM
  (LoadMap keeps it black > 16 frames, the fade-in steps CRAM until ~76 frames after LoadMap); it causes a
  re-render only if a tile of that map uses it (no planet does).
- Tile set 4 is ONE group: Palma Spaceport, Camineet and Parolit joined by corridor screens. Town names
  by tile set + screen rectangle (`k_towns`, matched against the pscave town maps); the MAP page lists
  PLACES (0-3 planets, 4 + i = `k_towns[i]`), not map numbers.
- **Road / tube walks** (modes `$0E` load / `$0F` walk): route `$C2E9` -> LABEL_F0C (held input, step
  count, LABEL_787B map / position), a scripted walk on the Palma map with the normal camera; button 1 / 2
  skips it. The map treats `$0F` like `$09`.
- **Ship flights** (`$04` / `$05`, route `$C2E9 & $7F` with bit 7 set): `$C308` = the departure planet
  during take-off and space, the arrival planet from ~110 frames before landing, then LoadMap of the town.
  The marker (`ps_fly_ship_pos`) = the spaceport's gate from the entrance tables (`town_gate`): arrival =
  the route's town record (+6), departure = the town the party was in last (`ps_fly_note_town`); a town
  without a gate takes the first gate of a town with the same tile set (Motavia Spaceport `$10` -> Paseo
  `$0E`, joined by a corridor); the route's planet record (where the take-off / landing cutscene plays) only
  as a fallback.
- The planet pictures fans have ripped (160 x 136 ovals) are half planets: the game shows the upper half
  when taking off and the lower half when arriving; no whole-planet picture exists. Not used.

## MAP page

- A map page (`hud_add_map_page`): preview beside the menu list, full screen inside; pad Select opens it.
- Left / Right or X / Y = places visited: planets, towns, dungeons (= explored floors linked by plain
  stairs: cell 2 on floor f or cell 3 on f + 1; floors shared by several dungeons stay one group). Planet:
  R2 = area, L2 = whole planet (full size + a faint 8 x 8 screen grid), confirm = the other one. Dungeon:
  Up / Down = floor.
- Blinking party marker: engine `hud_marker(space, cx, cy, r, rim, fill, rim_col)` snaps one center and
  both sizes to whole window pixels (two separately rounded rects gave an uneven rim).

## Side panel (`ps_panel.c`)

- DISPLAY page SIDE PANEL (ini `side_panel`, default off); pad R1 / F2 toggle it at run time. 16:9
  window = game x3 + a 256 x 576 panel (engine `hud_set_panel`). Before a game is loaded (mode <= 3, or
  Alis level 0) it shows only the title.
- Party boxes (party = slots 0..`$C4F0`, status bit 0 alive): portrait, name, LV, HP / MP + bars; Meseta
  ("MST"); the map box (surroundings map or the dungeon map; title = place name).
- **Portraits**: the game's cutscene pictures, LABEL_46D1(n) / table LABEL_471E (5-byte {bank, pointer,
  map}: 16 palette bytes + LABEL_3FA-packed tiles at VRAM `$2000`, map in bank 24 = 12 x 20 words = 160 x
  96). 0 Nero hurt, 1 Nero, 2 Alis praying, 3 Alis, 4 Myau, 5 Odin, 6 Noah, 7 / 8 Myau winged. The panel
  shows a 72 x 72 face crop (hi-res layer; dead = darkened). Found in all builds; a ROM whose call target is
  not the standard unpacker gets letter placeholders.
- **HP in step with the game**: an enemy hit lowers HP in RAM at once (LABEL_15C2), but the game redraws
  the box only when the attack animation reaches its hit (LABEL_5E1D: sound `$AE`, LABEL_2FA1), ~60 frames
  later; `$C29F` stays set until the animation ends (~10 frames after). While `$C29F` is set the panel keeps
  a character's old stats until the game rewrites that character's box in VRAM (6 x 16 bytes at `$3C80 +
  $10 n`) or the animation ends.
- Scaled-image cache: panel cost ~0.27 ms / frame.

### Save-slot preview

While the slot menu of CONTINUE / SAVE / delete is open (LABEL_39B1 -> CheckOptionSelect: `$C268 = $FF`,
`Cursor_pos` `$C269 = $78EE`, `$C26E = 4`; cursor `$C26B`), the panel shows the highlighted slot from
battery RAM: party, Meseta, and where it was saved = the town / surroundings map (camera `$C301-$C302` /
`$C305-$C306` + the party cell (128, 96) + 8) or, for a dungeon save (`$C316 = $0B`, LABEL_678), that
slot's stored floor map (`ps_automap_draw_slot`, chest states from the slot copy), or "EMPTY". Japanese
title flows not tested.

## Test env vars

- `PS_AUTOMAP_ASCII=1`: ASCII dump of the floor (same symbols + visited cells).
- `PS_HUD_PAGE=n` (highlight page n), `PS_HUD_OPEN=<frame>`, `PS_HUD_KEYS` (U D L R, `[` `]` previous / next, `-` `+` zoom,
  S confirm, B back, C close; sent after `PS_HUD_OPEN`), `PS_MAP_VIEW=1` (planet view).
- `PS_WORLDMAP_PPM=<file>` (full render), `PS_WORLDMAP_DEBUG=1` (render times, every change of mode /
  `$C308` / `$C2E9`), `PS_WORLDMAP_SELFTEST=1` (render every frame in soaks), `PS_WORLDMAP_DUMPALL=<dir>`
  (every town tile set + its screen groups).
- `PS_PANEL_PPM=<file>` + `PS_PANEL_FRAME=n`, `PS_PANEL_TOGGLE=<frame>` (through `hud_toggle_panel()`).
- `PS_HIT_TRACE=1` (RAM HP / panel HP / box hash per change); `PS_POS_TRACE=1` (map position, camera,
  step counter, `$C311`, `$C2D5`).
- Engine: `SMS_HUD_SHOT=1`, `SMS_WINDOW_SHOT=<ppm>` + `SMS_WINDOW_SHOT_FRAME=n` (presented frames) or
  `SMS_WINDOW_SHOT_GFRAME=n` (emulated frame), `SMS_WINDOW_SHOT_EXIT=1` (quit after the shot; needed when
  the HUD pauses the game); works with `--hidden --speed 40`.
