# Golvellius Plus (our ROM patch)

Our own patch for the Golvellius ROM (CRC32 `A51376FE`): title menus, save slots in battery RAM, saving
from Pause and Game Over, an OPTIONS page, a map on the Pause screen. Works on hardware with battery RAM,
in other emulators and in our PC build. Every option defaults to the original game.

- `Patches/sms/Golvellius/golvellius_plus.asm`: the source. Its header = what each part does, the memory
  map and the **battery-RAM layout**; its `.DEFINE` block = **every RAM address we use**, with a comment
  each. Keep both current when the code changes.
- `Patches/sms/Golvellius/README.md`: build steps and the status table (user-facing).
- `Patches/sms/Golvellius/RESEARCH.md`: the ROM research behind it (title menu `$27F8-$28E4` + string
  format, font asset `$C0`, pause loop, free RAM, IRQ bank handling, load / continue, Game Over, texts).
- `golvellius.md` has the game's RAM / ROM facts; `golvellius-options.md` the PC build's C versions of the
  same options (same names, values, order).
- PC build: `Games/sms/golvellius-plus` (exe `GolvelliusPlusRecomp`, prefix `golvellius_plus`); the patched
  ROM's CRC32 is in its `game.toml` header. Rebuild the game after every new patch.

## Build

- `python -I Tools/sms/gv_build_patch.py [<ROM>]` (ROM found by CRC32 when not given). WLA-DX = submodule
  `External/wla-dx` (the user's fork, v10.8, GPL-2.0-or-later: a tool; our source and its output are not
  affected), built on first use into `External/build/wla-dx` (git-ignored) with MSYS2 cmake / ninja; the
  tool calls `cmake.exe` by full path (subprocess does not search a PATH given in env).
- The background = the user's ROM padded to 512 KB with `$FF` (`Patches/sms/Golvellius/build/`).
  `.UNBACKGROUND $40000 $7FFFF` + `$07E99 $07FEF`; **`.EMPTYFILL $FF`** (else wlalink fills unbackgrounded
  space with 0). `.SMSHEADER` must get the original values (PRODUCTCODE `$17,$70,$F`, VERSION `$F`,
  REGIONCODE 4, RESERVEDSPACE `$FF,$FF`) or it rewrites them, plus ROMSIZE 1 + CHECKSUMSIZE 512K. Plain
  `.COMPUTESMSCHECKSUM` sums only `$0000-$7FEF` (wrong for 512 KB).
- Header: size code `$41` (512 KB), checksum over `$0000-$7FEF` + `$8000-$7FFFF` (the export BIOS rule);
  only `$7FFA-$7FFB` and `$7FFF` change in the header. Boots in Emulicious with the European and US BIOS.
  `python -I Tools/sms/sms_checksum.py <roms>` checks any ROM (all retail ROMs pass; the AGES ROMs fail;
  PSRP 2.6.1 sets size code `$C` = 32 KB).
- The tool checks size and checksum, lists the changed ranges inside the original 256 KB, writes `Golvellius
  Plus.ips` (RLE runs) and `.bps` (overlapping TargetCopy for runs), re-applies both with
  `Tools/apply_patch.py`, writes `ROMs/sms/Patched/... [Golvellius Plus].sms` and a player's copy in
  `ROMs/sms/Patches/Golvellius - Valley of Doom/Golvellius Plus/` (.ips, .bps, `Golvellius Plus.txt` made
  from the README).
- WLA-DX refuses `jr <address>` in these sections: write `.DB $18, offset`. A quoted `':'` in code is ASCII
  `$3A`, not our colon tile: use `ColonTile`.

## Code layout and rules

- New code in **bank 16** (slot 2); ID block at bank 16 `$8000`: "GOLVELLIUS PLUS\0", format 1, level (7 =
  11 options; `plus_rom()` in `gv_qol.c` needs >= 7).
- Code in slot 2 never switches slot 2 itself. Everything that does (the asset loader `$0E0B`, going back
  into game code, battery RAM via `$FFFC` bit 3) goes through stubs in bank 1 `$7E99-$7FEF`, the ROM's only
  free space. Stubs end at `$7FEC` (3 bytes free): new hooks must be 6-byte `Enter16` stubs or live in bank
  16.
- Every bank switch uses a constant and every jump a fixed target, so the recompiler follows it
  statically. Pagers: `Enter16` (saves the slot-2 bank in `SavedBank` `$C0D0`, maps 16, keeps AF; falls into
  `Map16`), `Map16`, `Map2`, `Leave16` (restores `SavedBank`, keeps AF). A hook = site `call Hook_X` ->
  `Hook_X: call Enter16 ; jp X`, X ends `jp Leave16`. Entries into our menus `call Map16 ; jp X`, exits `call
  Map2 ; jp X`.
- **`SavedBank` is one byte**: a handler must not pass through another Enter16 hook (`Stub_Wait`, the frame
  wait, keeps its bank on the stack instead; DrawString's hook must never run inside another hook).
- Other stubs: `Stub_ReadB` (read a byte from bank A; `Stub_ReadB12` = `ld a,12` + it), `Stub_Unpack` (the
  game's `$038F`), `Stub_Unpause72` (asset `$72`), `Stub_PauseWait`, `Stub_Winkle` (selects bank 7
  explicitly before `call $8336`: without it the recompiler could not bind the call).
- Engine fix this relies on (`function_finder.c detect_pager`): an instruction that loads A unpredictably
  (`ld a,(nn)`) makes A unknown until a constant load, and a mapper write of an unknown A cancels the pager.
- Free RAM: `$C0A1-$C0FF`, buffers `$CB18-$CBFF` and `$D178-$DAE9` (`TitleRows` at `$D200`). The boot
  (`$0000`) clears `$C001-$DFEF`; the Reset button (`$0405`) does not.

## Hook sites

| Site | Was | Our use |
| --- | --- | --- |
| `$27F8` | `ld hl,$3D00` | title button -> START / OPTIONS |
| `$284B` | `ld hl,$28C2` | CONTINUE -> PASSWORD / SAVE |
| `$282B`, `$2871` | `and $30 ; jr nz` | button 1 = select, button 2 = back in the original menus |
| `$07C3` | frame wait | play time (modes 5-`$12`), options load at power-on, AUTO line blink |
| `$12C8` | New Game | play time 0, map cleared |
| `$13E3`, `$1391` | start screen L14, hero x / y | a load starts at the saved screen / position (+ `$C84C`, mode 6 only) |
| `$293F` | `call $0D20` | "1 SAVE" / "2 MAP" under the status screen's frame |
| `$2942` | pause loop `call $07C3` | button 1 = SAVE GAME, 2 = map; no play time while paused |
| `$2156` | Game Over `call $7774` | SAVE THIS GAME? |
| `$1A52` | `ld ($C819),a` | `GfxId` = the area set the game loaded |
| `$193D` | `ld a,($CAD0)` | MAP FIXES; marks the screen seen |
| `$3D05` | hero set-up `ld (ix+$10),$85` | a loaded save between two 8-px columns starts facing right (below) |
| `$3ED3` | step tail `ld a,(ix+$10)` | OVERWORLD SPEED, EASY CAVE ENTRY |
| `$1334`, `$136D` | gold halving | KEEP GOLD (in place, no stub) |
| `$33EE`, `$35EA`, `$37D8` | damage, gold drop, damage taken | multipliers |
| `$33D1`, `$3F45` / bank 1 `$43AC` / `$4678` | contact, swing starts | SWORD HIT FIX |
| `$3509` | sword box test | SWORD REACH (`ReachBox` `$C0DC`) |
| bank 1 `$4646` | `call $2F34` | CAVE DOWN SPEED (`Hook_Cave`) |
| bank 7 `$8EC8`, `$0306` | text / DrawString character fetch | TEXT FIXES (credits in bank 15) |
| bank 7 `$9138` | Winkle's `call $8336` | AUTO save |

The option logic is the same as the C versions in `golvellius-options.md`; ROM-side details below.

## Start facing (`HeroFaceH`)

A Pause save can be made in the middle of a sideways step (x not a multiple of 8), and a slot stores no
facing: the game sets the hero up facing up (`$85`). That state never happens in the original game. A scroll
upwards leaves the facing `$05` (by design, `$4099`), and with x off the grid the up handler `$3E49` then
jumps to itself through `$3D43` for ever (console: freeze; PC build: stack overflow). So on the overworld an
off-grid x starts facing right (`$07`): the step is finished first. y off the grid needs nothing (`$85` is
a vertical facing). Test: poke `LoadY` `$C0A6` / `LoadX` `$C0A7` after choosing LOAD.

## Title menus

- After the title's button: START / OPTIONS; START -> the original NEW GAME / CONTINUE; CONTINUE ->
  PASSWORD / SAVE; PASSWORD -> the original LAST GAME / PASSWORD CONTINUE. Button 1 = select, button 2 =
  back (originally both selected). With a used slot the cursors start on CONTINUE / SAVE, the SAVE page on
  the newest save (the highest save number, +40 word of each slot).
- **Nothing of the title is reloaded**: its unpacking (`$2749`) turns the frame interrupt off (`$0114`, reg 1
  `$82`), which freezes the music. The menus replace only name-table rows 20-23 (`$3D00-$3DFF`, saved to
  `TitleRows` by VRAM reads with `$0208` delays, written back on the way back, then `jp $27AE` = the title's
  wait: music keeps playing, the intro demo still starts after ~2050 frames).
- A page (SAVE, OPTIONS) = a second name table at `$3000` (VDP reg 2 `$FD`, shadow `$C051`; only `$0114`
  rewrites reg 2, the IRQ writes reg 1 only) in title tiles 256 + `$80..$AF` (the font's kana, unused by the
  English title); letters = the title font, digits 256 + `$B0..$B9` unpacked from font asset `$C0` (tiles
  `$DF-$E8`). Fade out, display off, draw, reg 2, on, fade in (`$1C73` from `$C9C0`); back = the same with reg
  2 `$FF`. Menus reuse the game's cursor `$2899` (needs carry clear) and `$C100`; strings via `$030F`.

## Save slots

- Battery RAM page 0: `$8000` "GVPLUS", format, last slot; slot n (0 = AUTO, 1-5) at `$8100 + 64 n`; options
  at `$8010`; each slot's map at `$8300 + 64 n` (layouts in the .asm header).
- A slot = the progress the game keeps in RAM between a Game Over and LAST GAME CONTINUE + screen, hero
  y / x, play time (our own counter: the game has none), `$C84C`. Load = progress into RAM + `jp $131B`
  with the start screen / position replaced, so loads halve the gold like the game's continue (KEEP GOLD
  skips it).
- **AUTO**: written whenever Winkle makes the password (also when another slot was loaded); the hero is
  stored at the entrance cell `$CAD2` (`y = 8 + 16 * row`, `x = 16 + 16 * col`, where the game puts him on
  leaving). Winkle's text stays original; "GAME SAVED TO AUTO." blinks on row 12 (32 / 32 frames,
  `AutoBlink`) until mode `$11` ends.
- **SAVE page** (title): slots with screen, play time, gold, power, crystals; button 1 = LOAD / DELETE,
  DELETE asks NO / YES.
- **Pause save** (overworld status screen + button 1): SAVE GAME, slots 1-5 (+ OPTIONS, below), OVERWRITE?
  NO / YES, "SAVED." for 60 frames; the status screen and the overworld come back unchanged.
  - VRAM on the Pause screen: asset `$71` keeps the overworld name table at `$1800-$1EFF` and the sprite rows
    at `$1F00` (asset `$72` restores them on unpause). So `PauseSave` takes only font tiles `$40-$6F` ->
    tiles `$00-$2F` and the digits -> `$30-$39` (`UnpackFont` over the font's RLE planes; `NtTileOfs` =
    `$C0`), inside the status tiles `$0000-$07FF`; after the menu `Stub_Unpause72` puts the name table back
    before `jp $291F`, because `$71` saves `$3800` again.
  - `UnpackFont` skips RLE records wholly outside `UpLo .. UpEnd` without reading them (else Pause took ~100
    frames instead of ~35).
  - **`NtTileOfs` <> 0 (`$C0`, the Pause font) is the "on the Pause screen" test** (SaveDraw, DrawCursors,
    SaveMenu keys, OptLoop); `GameNt` resets it to 0 for Game Over; `AutoSave` resets it too (a stale
    `$C0` garbled Winkle's line).
  - Text on the game's screens (`GameNt`): column offset `NtColBias` from the reg-8 shadow `$C057`
    (overworld `$F8` / `$08`, status screen 0), `NtTile` wraps column 31 -> 0, `NtPrint` maps digit codes
    `$B0-$B9` to `NtDigit0`.
  - Status screen hint "1 SAVE" / "2 MAP": centered under each half of the frame (x 16-127 / 128-239, lines
    180-186); font A..V + digits unpacked to tiles `$74-$8B`, read back into `HintGlyphs`, columns composed
    in `Tmp` and written to tiles `$74..` (24 tiles); the status screen uses `$00-$73`, unpausing reloads
    `$0000-$13BF` (asset `$B0`).
- **Game Over**: under the password "SAVE THIS GAME?  NO   YES" (NO first); YES -> SAVE GAME with L14 /
  `$98,$88` / flag 0, then `call $7774 ; jp $2159`. `GameOverAsk` sets VDP reg 9 = 0 (`$0048`) before
  `SaveMenu` (which draws rows 0-23), and puts its question on name-table row `(22 + $C058 / 8) mod 28` =
  screen row 22 (the original's GAME OVER box follows the scroll the same way, `$1F33`).
- The Game Over password itself stays original.

## OPTIONS page

- Title -> OPTIONS, and while playing: Pause -> SAVE GAME -> OPTIONS (6th entry on row 20 under slot 5;
  Down from slot 5 / Up from slot 1 wrap to it; not on Game Over's SAVE GAME). Both share `OptBody` and
  `OptLoop` (`WaitPaused` instead of `WaitFrame` when `NtTileOfs` <> 0); `SaveMenu` = `SaveClearNt` +
  `SaveDraw` (redrawn after the page). The '*' is tile `$7A` on the Pause screen (`StarBits`), ':' = `$7B`.
- Two pages (`OptPages`): page 0 = TEXT FIXES, MAP FIXES, SWORD HIT FIX, SWORD REACH, EASY CAVE ENTRY, CAVE
  DOWN SPEED, OVERWORLD SPEED, KEEP GOLD; page 1 = GOLD DROPS, DAMAGE DEALT, DAMAGE RECEIVED (0X..10X). Row 20
  = PAGE (left / right / button 1 flips). Up / down = row, left = previous value, right / button 1 = next,
  button 2 = save + back. '*' after each original value, legend row 23; no RESET TO DEFAULTS (user's choice).
- Stored at `$8010` (`OPT_N` bytes) + check byte (sum xor `$5A`); a missing or damaged block = the
  defaults, an out-of-range value resets only its option. Loaded once at the first
  frame wait after power-on (`PlayTick` -> `OptLoad`), so the intro demo uses them too.
- ROM-side notes: OVERWORLD SPEED `Hook_Step` -> `StepH`: with steps left (`StepLeft`, refilled from
  `OptWalk` on the frame's last pass; `StepFlags` bit 1 = the 1.5X phase) `Step_Again` = `call Leave16 ; pop
  hl ; jp $3D40` (the dispatch again, same `$C801`); a cave entrance sets mode `$11` inside the step, so the
  next pass stops; `StepFace` keeps the first step's `(ix+5)`. EASY CAVE ENTRY = `CaveEasy` from `StepH`
  (`CaveLastX / Y` reset to y `$FF` by `MapH` on every screen load). TEXT FIXES: 10 letters by bank-7
  address in `TypoFix` + the credits bytes in bank 15 (`SavedBank`) via the DrawString hook (the ending draws
  via `$7DAC` -> bank 15 -> `$030F`). MAP FIXES at `$193D`: `$CAD0` `$8E -> $7E` on screen 54, `$CAD6` `$94 ->
  $2B` on screen 46. Not tested: the credits fix (needs the ending).

## Map on the Pause screen

- Pause on the overworld + button 2: a 13 x 14 grid of the screens seen (area colors; marks in a square's
  upper left once its cave was entered: white = a cave, black = Winkle (cave id `$10-$4F` with
  `$8CDA[id >> 4]` = 3), white with a black center = a dungeon; L14 none), the hero's square blinks white,
  the cursor blinks as a frame, hold = repeat. Told apart by brightness / shape (the user is color blind).
- RAM: `MapVis` (screens seen, marked by `MapH` at `$193D`, screens < 182), `MapEnt` (caves entered:
  `PlayTick` marks `$C80D` while mode `$11` / 7 / 8 / `$0A`). Per slot: `SaveSlot` -> `SaveMap`, `LoadSlot` ->
  `LoadMap` (none / damaged = empty), `NewGameH` -> `MapClear`.
- Drawn on the Pause screen's name table `$3800` like SAVE GAME (font -> tiles `$00-$2F`, digits `$30-$39`,
  map squares from `MT0` = `$3A`: per color L / L + mark / R, cursor `MT_CUR`); palette `MapPal` through
  the game's `$0490`; back = `Stub_Unpause72` + `jp $291F` (restores the status palette / tiles).
- **Pause on the grid or a page = straight back to the game**: the loops test `$C005 = $FF` after each
  `WaitPaused`, then `jp $2945` (the pause loop's own test -> its unpause path). The frame waits in
  `PicRestore` clear `$C005`, so `@unpause` sets it to `$FF` again (and the display back on) first.
- Info page (button 1 on a seen square; only for caves entered): screen + area name, `CaveLines` (what
  `gv_info.c` shows: START, DUNGEON + boss's cave, Randar / Enny / Winkle / Dina, ADVICE, offers with price,
  crystal number, FREE, BOUGHT / TAKEN), `MapAdvice` (the text up to its first command; TEXT FIXES applied);
  arrows = the next seen screen that way. Help lines centered by `DrawHelp` / `NtCentre` ("1:OPEN 2:BACK
  PAUSE:EXIT"); `SubDraw` prompts are centered, their two cursor bytes are positions IN the text.
- Picture (`PicDraw`): the screen at half size on rows 1-12, columns 8-22, one low tile (`$3A..$7A`) per
  distinct metatile (2..61 per screen, median 36), every other pixel of its 16 x 16 (`CompactTab`: bits 7 5
  3 1). Source tiles are read back from VRAM `$2000-$37FF` (the Pause screen uses only `$0000-$13BF`). For
  another area / `$C84C` state, `PicGfx` unpacks asset `$D0` -> `$2000` (+ `PicPatch`: asset `$8D` ->
  `$2780 / $28E0 / $2AE0`) and `$1A77[area] + 1` -> `$2E00` with `$038F` (bank-1 `Stub_Unpack`, since `$0E0B`
  maps the asset over slot 2); the game's set comes back in `PicRestore` from `GfxId` (`$C819` can be 0
  while another set is loaded) and `$C84C`. The hero's own screen comes from RAM `$CA00 / $CC00` / palette
  `$C84D`. Text color: `NtAttr` `$08` = sprite palette (color 15 = white).

### Plan: full-size view (decided 2026-12-13, not built; before PS Plus stages 3 / 4)

The user asked for a bigger picture than half size (75-80 %). That does not fit: 18-19 rows leave 4-5 for
the name, the cave lines, the advice and the help line; and at 75 % a metatile is 12 x 12 px, so nearly
every 8 x 8 tile of the picture is new (about 23 x 18 = 400 tiles; the Pause screen has about 65 free)
and the pixels would have to be scaled in Z80 code. Decided instead: the screen at **100 %** as a view of
its own; the info page (half-size picture + text) stays as it is.

- **Open:** button 1 on the info page (unused there now). Help line: "ARROWS:NEXT 2:BACK PAUSE:EXIT" gets
  "1:" too; with all four it is 35 characters (> 32), so take a shorter wording (e.g. "1:BIG 2:BACK
  ARROWS:NEXT", Pause exits on every page) and confirm with the user.
- **Draw:** name table rows 0-23, columns 1-30 (the playfield, x 8..247): cell (row / 2, col / 2), its
  metatile from `PicCellM`, the 4 tile numbers from `PicMeta` (TL TR / BL BR), attribute `$01` (tile
  256 + n, background palette, as `$0E34`); columns 0 and 31 blank. The same data as the half-size picture:
  tiles and palette from `PicGfx` (already loaded by the info page), the hero's own screen live from RAM,
  entrances only for caves entered, MAP FIXES. No text, no sprites (hero, enemies), as the half-size picture.
- **Keys there:** arrows = the next seen screen that way (`MapNext`), drawn full size again; button 1 or 2
  = back to the info page; Pause = back to the game (`PicRestore` as now).
- **Cost:** about 100-150 bytes in bank 16, no new RAM, no new tiles (the game's own at `$2000-$37FF`).
- **Check while building:** what the Pause screen does with sprites and VDP reg 0 bit 5 (column 0
  blanked); the half-size picture's low tiles stay (the info page draws them again anyway).
- **Open question for the user:** a blinking marker (one sprite) for the hero on his own screen?
- **Tests:** route grid -> info -> full view (`--dump-frame`) for the hero's screen, another area's
  screen, a `$C84C` screen (layout id >= `$53`), a screen with an entered cave and the MAP FIXES screens
  46 / 54; compare each with the PC build's capture of that screen walked to (`GV_MAP_PICDUMP`, 240 x 192
  without sprites); lockstep the route; regenerate `Games/sms/golvellius-plus`.

## PC build (`Games/sms/golvellius-plus`)

- `game.toml` keeps only the hooks the ROM does not do itself (password slots hooks, Dina, overworld music,
  teleport / frame top, New Game, sound chip); the ROM's options are set on its own page only (menu:
  `golvellius-options.md`).
- **Maps follow the ROM's slots** (`gv_slots.c`): files `<save>.save<n>.gvmap / .gvcave` (n = 0 AUTO, 1-5).
  A slot record that changes and is valid = saved -> the current maps are copied there; one that becomes
  invalid = deleted -> its maps removed; `LoadPending` `$C0A5` 0 -> 1 = a load from the SAVE page,
  `LastSlot` `$C0AA` = which -> its maps become the current ones (old ones -> `.bak.*`; a slot without map
  files keeps the current maps). New Game empties the maps. Engine `glue_sram_poke(off, v)` exists for
  writes into battery RAM (marks the save changed).

### Save-slot preview (`gv_panel.c slot_preview`)

While one of the ROM's slot lists is open, the side panel shows the slot under the cursor (`SaveCur`
`$C0AB`) from battery RAM: AUTO / SLOT n + play time (h:mm:ss), crystals n / 7, area name + screen (+ its
cave when that slot has been inside), the 3 x 3 screens around the saved screen with the hero at the saved
y / x, GOLD / MAX / POWER, WORLD = that slot's explored screens. Empty / damaged = "SLOT n / EMPTY". The ROM
is unchanged.

- Which list is open is read from the screen, no code addresses: the SAVE page = reg 2 -> name table
  `$3000` with "SAVE" (high tile set) at row 1, column 14; SAVE GAME (Pause, and Game Over + YES) = name
  table `$3800` with "SAVE GAME" on row 1 at any column (it follows the scroll) and one constant tile offset
  (`$C0` on the Pause screen, 0 after Game Over). SAVE GAME uses slots 1-5 only.
- Gold: the SAVE page shows what a load gives (KEEP GOLD `$C0D6` off -> half, rounded down, "(SAVED n)"
  beside it); SAVE GAME shows the saved amount. POWER = the slot's maximum twice (no current power stored;
  a continue starts full).
- Record fields: +1 screen, +2 y, +3 x, +4 frames, +5 seconds (binary), +6 minutes, +7 hours (BCD), +10
  `$C839-$C84B` (power max `$C839`, gold `$C83F`, max `$C842`, progress `$C845`, crystals `$C847` bits 0-6).
  Explored = the ROM's map block OR the PC map files of that slot (`.gvmap` visited flags, `.gvcave`
  entered flags = its last 182 bytes, via `gv_slots_plus_file`); the saved screen always counts. Redrawn
  when slot / record / map block / MAP FIXES / CAVE INFO change, map files re-read every 30 frames
  (`gv_slots.c` copies them a frame after the ROM's save). `GV_PANEL_LOG=1` prints the preview state.

## Testing

- Use `SMS_SAVE_DIR=<copy of the saves>`; options can be poked into `OptVals` after power-on (e.g.
  `--poke 1050:C0D9=01` = DAMAGE RECEIVED x1).
- Press routes (6-frame presses): `300:A 380:A 460:A 540:A 620:A` = the SAVE page; `+ 700:A 760:A` = LOAD;
  then `1100:P 1180:A` = Pause -> SAVE GAME; + 5 x D (`1250..1410`) + `1520:A` = OPTIONS. Game Over:
  `--poke 1050:C836=00 1050:C81A=00 1050:C0D9=01` (power 0) and wait on K13. `--poke 2000:CAD7=01` makes
  the Game Over password show.
- Engine `SMS_RESET_AT=<frame>,...` (Reset held 10 frames). A Reset-button glitch (scrolled title with
  garbage rows 24-27) the user saw in Emulicious was not reproduced in our runner.
- Not checked yet: the credits fix; Game Over's SAVE GAME since the OPTIONS entry was added to the Pause
  one (no death could be triggered in that test); play by the user (save-slot preview, OPTIONS while
  playing).
