# Golvellius: maps, side panel, area names

The MAP page (`gv_map.c`), side panel (`gv_panel.c`), dungeon map (`gv_cave.c`) and area names / cave
info (`gv_info.c`) in `Common/sms/Golvellius/`. Each file's header comment has the full detail; this note
keeps the rules and the pitfalls. ROM facts (screens, rooms, assets, full load, caves) are in
`golvellius.md`.

## MAP page: screens visited (`gv_map.c`)

- 13 x 14 = 182 screens. Screen 182 (`$B6`) is the side-view New Game start area, not on the map.
- Capture: once the overworld picture has been still for 30 frames on a screen (no scroll `$C814`,
  palette unchanged = no half-faded picture), the BACKGROUND layer (no sprites) of the playfield is drawn
  from VRAM / CRAM with our own mode-4 renderer (VDP rules incl. scroll locks) at full size, 240 x 192 (x
  8..247 = 15 metatiles, y 0..191 = 12; the overworld has no status bar, the left column is blanked, the
  last 8 px are black); refreshed every 60 still frames (animated tiles). Called from the engine overlay
  callback (once per presented frame), so window mode only.
- "Overworld picture on screen" = mode 6 / 7 AND VDP reg 0 bit 5 (`$26`, left column blanked) AND >= 85 %
  of the pixels equal to the presented frame AND not (nearly) black. The game sets the mode and the screen
  while the previous picture is still shown: after a password, mode 6 + screen 180 appear while the
  password screen (reg 0 `$06`) is up.
- File `<save>.gvmap`: "GVM3" + 182 visited flags + 182 full-size flags + per visited screen a 60 x 48
  overview cell (ARGB) and the PackBits-packed picture. Any other file (or a damaged one) = an empty map.
  Written when the menu closes and at exit, not with `SMS_NO_SAVE`.
- A map page (full screen inside; pad Select opens it); R2 / L2 zoom in / out, back = zoom out; arrows move a cyan cursor, your screen blinks
  yellow; confirm = the screen big (arrows step to neighbors), confirm again = the overview (or the teleport
  question with MAP TELEPORT on). The cursor starts on your screen each time the menu opens. Header = "`<area>`
  (`<screen>`)" + the cave line; the zoom shows a person's advice text under the picture.
- Hidden cave entrances (under a bush / rock / sand, revealed by `$1E3B`) close again on every visit, so a
  capture shows a cave only if it was open then. A KNOWN cave (CAVE INFO rules) is drawn from the ROM on
  the zoom and the overview: `gv_panel_entrance()` = room byte 6 at the cell of byte 2 with the screen's
  area set + palette (Golvellius Plus: H4's `$94 -> $2B` when its MAP FIXES option, RAM `$C0D2`, is on).
- Drawing: the black backdrop is a 1 x 1 black `hud_image` exactly 1 frame px around the picture (the host
  draws `hud_rect`s AFTER all images, so a rect would cover it); the host keeps every non-empty `hud_rect`
  at least 1 px wide / high (0.25-px grid lines vanished otherwise).

## Side panel (`gv_panel.c`)

Option SIDE PANEL (F2). Logo, area name and "SCREEN L13" (+ PASSWORD / cave line), a 3 x 3 window of
screens (720 x 576 picture, hi-res layer) with the hero blinking, GOLD / MAX / POWER (bar), and WORLD =
`gv_map`'s overview with the window framed and password caves marked.

- The window is centered on the hero's screen but clamped to the grid (edges / corners stay at the edge).
- Reach: a screen is drawn only when a flood fill from the hero's cell over the window plus one ring of
  screens reaches it (passable = terrain `1..$C817`, the test of `$2D06 / $3DB9`; openings lead into caves,
  not across the map), or when it was visited before. Rivers / rock lines hide what is behind until the
  item that crosses them. Not modeled: bushes the sword clears.
- **Area sets**: every screen but the hero's is rebuilt from the ROM with its area's tiles, metatiles and
  terrain (the full-load rule in `golvellius.md`: common part, `$C84C` part for layout id >= `$53`, area
  part, progress patches `$1AC4`); the hero's own screen uses the live tables (`$CA00`: opened caves, cut
  bushes). Drawing other areas with the live tables scrambled them.
- Re-render only on a **still overworld screen** (`on_overworld()`): mode 6 / 7, reg 0 bit 5, display on
  (reg 1 bit 6), no scroll, `$CA00` = the ROM layout of `$C80D` in >= 160 of 180 cells, CRAM = the palette
  of area `$C819`; otherwise keep the last picture (hero marker hidden). `$C80D` keeps the overworld screen
  inside caves and dungeons while `$CA00 / $CC00 / $D000` hold the cave's data, and during a scroll the
  hero's sprite sweeps across the new screen while `$C80D` already names it.
- Inside a dungeon the panel shows the dungeon map (below); it stays (sticky) until the overworld is really
  shown (`gv_panel_overworld_shown()`), a cave room `$11` or the title (< 5).
- Golvellius Plus slot preview (the ROM's SAVE lists): `golvellius-plus.md`.

## Dungeon map (`gv_cave.c`)

- Entering a cave (`$1D11`): `$CAD3` < `$10` = a dungeon, `$CAD7` = its id 0..8 (0 = the New Game start
  area; written only at `$1D18` / `$202F`). **Odd ids = top-down** (mode 8, `$1709`), **even = side-view**
  (mode 7, `$103E`). Boss fight = mode `$0A`: when the step after the next one is the `$FFFF` end, the stream
  code sets it (`$18A0` / `$145D`). Inside = mode 8 / 7 / `$0A` (kind from the id's parity). Do not use the
  hero object type `$C100 & $7F`: it changes while the hero is hit.
- Per dungeon: palette asset `$60 + id` (`$5B` for 8), metatiles asset `$C1 + id` -> `$CC00` (1 KB), floor
  tile pattern asset `$CA` -> list per id -> `$D100` (rows of 10 tiles `$30-$3B`; `$17EF` wraps each in
  `$1A` / `$1B`).
- **Layout** = asset `$10D3[id]` = `$50 + id` (bank 5, file `$1401E / $14130 / $14292 / $1441A / $145AE /
  $1499C / $14C66 / $15026 / $15392`), 2 bytes per step, **big-endian**, ends with `$FFFF`. Top-down: one
  row per step, bottom (entrance) first, bits 15..6 = 10 cells (1 = wall), bits 2..0 = a per-row marker
  (values 2-5, 7; enemy waves?). Side-view: one column per step, left first, bits 15..7 = 9 cells top to
  bottom. IX walks the data; `$CADA` = the current pointer (2 steps ahead: k = `($CADA - start) / 2`).
  Rows: cave 1 176, 3 201, 5 356, 7 437; the longest has 639 steps; the last open rows = the boss arena.
- Walls: a wall cell gets the code left 8 | below 4 | right 2 | above 1 of its wall neighbors (`$1774`
  top-down, `$1115` side-view) if that metatile is not empty, else the solid wall `$10 + cell`. Floor: the
  step's pattern, then the shadow of walls left / above / above-left (`$0E71` top-down, wall = metatile <
  `$30`; `$0EB6` side-view, < `$20`; table `$0EFB`). Every tile matches the game's name table.
- Position: top-down row r at name-table line `16 * ((11 - r) mod 14)`, ring rows k-15..k-2, screen line s
  shows line `(reg9 + s) mod 224`, hero center = sprite y - 16 / x. Side-view: column c in band `c mod 16`
  (ring k-17..k-2), screen x shows `(x - reg8) mod 256`, cells from name row 2 (status bar above), hero
  center = picture y - 32 / x (fitted over 1352 random-play positions).
- On entering `$0A` every step from the ring's oldest to the end is marked explored (the boss room's last
  rows are partly never on screen). EXPLORED counts the steps, so whoever reached the boss has 100 % and nothing is dark.
- Panel: top-down = a 1:1 window around the hero + the whole dungeon as a strip; side-view = the whole
  dungeon in stacked strips (the game's view framed). The MAP page inside a dungeon: wrapped segments.
- Option DUNGEON MAP = explored part / whole. Explored steps + a VRAM `$2000-$3FFF` snapshot per dungeon
  in `<save>.gvcave` ("GVC2", then 182 entered-cave flags), saved when the menu closes and at exit.
- Names "Despa's Cave", "Fosbus' Cave" (`gv_cave_title`; the game's boss list bank 7 `$933C`: DESPA ROLICK
  BACHULAR FOSBUS WARLIC CRAWKY HAIDEE; 8 = GOLVELLIUS, 0 = START AREA): "DUNGEON 1: Despa's Cave" on the
  MAP page, "DUNGEON: Despa's Cave" as the entrance's cave line. User's style: names in title case, labels
  in capitals.

## Area names and cave info (`gv_info.c`)

- Areas (`$15E48` low nibble, 0 = previous screen's) = 7 regions: id 1 rows 12-14 Despa's Valley (K-M
  12-14, the start), id 1 rows 4-11 Rolick's Desert (J-M, incl. J10), 3 Bachular's Graveyard, 4 + 5 Fosbus'
  Swamp, 6 Warlic's Lake (incl. G10 / G11), 7 Crawky's Forest, 8 Haidee's Forest. Matched against
  shrines.rpgclassics.com's area maps (fan names there; ours = the game's boss name + 's, user's choice).
- Panel header = area name + "L13  CRYSTAL 1: 1000 GOLD  BOUGHT"; MAP page header + cave line; the zoom
  shows advice texts (up to the first command).
- Option CAVE INFO: ENTERED CAVES (default: area names only for visited screens, cave lines and advice only
  for caves the hero has been inside, else "?") / ALL CAVES (SPOILER). Entered = the screen while in a cave
  room (mode `$11`) or its dungeon, kept in `.gvcave`. L14 counts as known once seen (`gv_cave_known`).
  L14's line is "START".

## Test env vars and routes

- `GV_MAP_LOG=1` (captures + entrance check), `GV_MAP_DUMP=<ppm>`, `GV_MAP_PICDUMP=<dir>`,
  `GV_MAP_ENTCHECK=1`, `GV_HUD_KEYS=<U D L R S ...>`.
- `GV_PANEL_PPM=<file>` + `GV_PANEL_FRAME=n[,n...]` (`%d` in the file name = frame), `GV_PANEL_LOG=1`
  (every re-render with hero cell and reach), `GV_PANEL_SELFTEST=1` (after 60 still frames draws the hero's
  screen both ways and prints differing pixels).
- `GV_CAVE_LOG=1`, `GV_CAVE_PPM=<file>` + `GV_CAVE_FRAME=n` (picture + name-table check),
  `GV_CAVE_TRACE=1`, `GV_CAVE_OPEN=1` (clears the inner walls of the dungeon's layout in the in-memory
  ROM), `GV_INFO_DUMP=<frame>` (all 182 labels + advice texts).
- Despa's cave: teleport `GV_TP_TEST=1300:166` (K13) + `--poke 1500:CA5C=2B` (the entrance metatile into the
  bush cell `$5C`) + Left -> inside at ~1800 (mode 8); `damage_received = 0` against the snakes. With
  `GV_CAVE_OPEN=1`, Up and A every 20 frames reach the boss (08 -> 0A -> 06 on K13); or poke
  `$CADA` = start + 2 x 173 (`$828A`).
- Side-view: New Game = A every 50 frames 300-1900, then R with B (jump) every 40 frames.
- Engine: `SMS_WINDOW_SHOT_SKIP=k` (shot k presented frames after `SMS_WINDOW_SHOT_GFRAME`, e.g. inside the
  HUD where the emulated frame stands still).
