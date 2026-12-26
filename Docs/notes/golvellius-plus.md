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

- New code in **bank 16** (slot 2); ID block at bank 16 `$8000`: "GOLVELLIUS PLUS\0", format 1, level 9 (NO
  KNOCKBACK).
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
| `$293F` | `call $0D20` | the status screen is turned on only for the Pause menu's STATS |
| `$2942` | pause loop `call $07C3` | the Pause menu (`PauseTick`); no play time while paused |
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

## The Pause menu

Overworld Pause: STATS / SAVE / MAP / OPTIONS on the game's name table (`PauseMenuPage`, cursor `PauseCur`
`$C0DB`); button 2 = back to the game. The status screen is still drawn first, with the display left off, and
is shown only as STATS (`PauseView` `$C0DA` = 1; a button = the menu). SAVE, MAP and OPTIONS are the pages
described below; their "back" redraws the status screen at `$291F`, which opens the menu again. PAUSE on any
of them ends the pause loop (`PauseHit`; `PauseQuit` -> `$2945`). Side view and caves (modes 7-9) only freeze,
as in the original.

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

## Start screen: NORMAL / PLUS

- GAME = `OptB3` bit 1 (`PLUS_BIT`), option 15, the first row of the title's OPTIONS only (`OptPage0T`; the title
  is told apart from Pause by `NtTileOfs` = 0). Changing another row there sets PLUS. SET DEFAULTS (option 16,
  last row of the OTHER page, button 1 asks; PAUSE too) keeps GAME.
- NORMAL = every setting off (`OptLoad` = `OptLoadRaw` + `OptZero` unless PLUS; the page itself shows the kept
  values) and our in-game additions off (`IsPlus`): `PauseHintH` / `PauseTick` (original pause), `AutoSave`,
  `GameOverAsk`. CONTINUE is the game's own LAST GAME / PASSWORD CONTINUE when no slot is used (`NoSaveMenu`).
- A loaded slot whose 4 setting bytes are all 0 takes the title's; else it keeps them and is PLUS.
- Title tag "(C) PLUS 2026" (`TitleTag`, from `PlayTick` while `$C802` = 1, no hook site: bank 1 is full): while
  name-table row 20 column 8 is the game's (C) tile, 11 tiles go to 256+`$63..$6D` and the row is rewritten at
  columns 1-30, "(C) COMPILE 1988 (C) PLUS 2026". Ours is in COMPILE's lettering (its own P and L, U and S made
  from its O and E; gold, color 11, with the white offset, color 15) and the digits of 1988. Tiles are two masks a
  pixel line (lit, white). The menus save and restore that row.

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
- **Pause save** (the Pause menu's SAVE): SAVE GAME, slots 1-5, OVERWRITE?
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

The common pages (`options-spec.md`), 18 rows: MULTIPLIERS (MONEY, DAMAGE OUT, DAMAGE IN, DINA'S PAYOUT), TRAVEL (WALK
SPEED, CAVE DOWN SPEED), HELPERS (SWORD REACH, EASY CAVE ENTRY), CHEATS (INFINITE LIFE, NO KNOCKBACK, FREE SHOPS, KEEP
MONEY ON DEATH), FIXES (TEXT FIXES, MAP FIXES, SWORD HIT FIX), SOUND TEST (title only, below), OTHER (OVERWORLD MUSIC, SET DEFAULTS; below them the line VERSION, `options-spec.md`).

**SOUND TEST** (`OptPageS`, raw page 5 of `OPT_PAGES` = 7, before OTHER; the title's OPTIONS only: the PAGE row skips it when `NtTileOfs` <> 0, and the
footer counts 6 pages there): SONG 01-32 (sounds `$01-$20`), EFFECT 01-26 (`$21-$3A`; the sound table in bank 2 has entries 0-58) and STOP. The rows are
`OptTable` entries 18-20 with no setting (`OPT_SONG / OPT_EFFECT / OPT_STOP`; `OPT_COUNT` stays 18, so `OptApply` never sees them): `OptLoop`
sends them to `SoundRow`, `OptDrawRow` draws the number; the numbers are `SndSong / SndEff` (`$C0F8 / $C0F9`, not saved). Left / right pick the number,
button 1 plays it with the game's own `$0E21` (play sound A from any bank: bank 2 in slot 2 for `$77A6`, the caller's bank back, so no bank 1 stub is
needed; bank 1 has 3 free bytes); STOP = `$7774`, the game's "stop all" (clears the ten channel structures at `$C64B`). `SndUsed` (`$C0FA`): when
any test sound was started, leaving OPTIONS stops all and starts sound 1 again, the title's music. Tested in the PC build: song 2 replaces the
title music (structure +`$14` = 2), effect `$22` runs in structure 5, STOP leaves every status 0, the title music is back after leaving.

**OVERWORLD MUSIC** (`OptB3` bits 3-5: AUTO, THEME 1-5; hook `$19FE` -> `Hook_OwMusic` in the last 13 bytes of bank 1 -> `OwMusicH`): the game picks the
overworld song from `$1A15[$C848 + $C849 - 1]` (five different songs, first at entry 0 / 1 / 3 / 4 / 7); THEME n plays song n
once the equipment has reached it, else the game's pick. When the equipment unlocks a theme the game had not unlocked at the last pick
(`OwLastN`, cleared at every game start) and the setting is not AUTO, the setting moves to the newest theme, so the music changes
and the player hears the new one. It takes effect where the game picks the song (entering the overworld). The PC build's own
OVERWORLD MUSIC row and `gv_ow_music` hook are off for this ROM. Tested: the hook runs at a game start (`OwLastN` = 1), the game
goes on; the unlock and theme branches are reviewed, not played (the start of the game is a cave). TELEPORT is still to be built (TRAVEL).

- Title -> OPTIONS, and while playing: the Pause menu's OPTIONS. Both share `OptBody` and
  `OptLoop` (`WaitPaused` instead of `WaitFrame` when `NtTileOfs` <> 0). Title on row 0, labels from column 3,
  values from column 23, `*` (original) at column 31, `< PAGE >` centered on row 20 (the cursor's glyph,
  mirrored for `<`), `n OF 7` on row 23 at column 25. Left / right on PAGE turns the page.
- **Settings**: 4 bytes `OptB0-OptB3` (`$C0D1-$C0D4`; `OptB3` bit 0 = NO KNOCKBACK), every field 0 = original; described by `OptTable`
  (byte, shift, mask, count, value texts, label), read with `OptGet`, written with `OptPut`. `OptApply`
  clamps bad values and keeps `DinaBC` (`$C0D8`) and `OptKeepRam` (`$C0D7`) for the in-place patches.
- **Per slot**: record `+42..+45`; older saves have zeros there = all original. Load = the slot's settings;
  New Game = the title's (`OptLoad` in `NewGameH`); LAST GAME / PASSWORD CONTINUE keep what is in RAM. Saved
  bits include GAME (above).
- **Title's settings**: battery RAM `$8010-$8013` + check byte `$8014` (sum xor `$A5`); loaded at the first
  frame wait after power-on (so the intro demo uses them), written when the title's OPTIONS is left.
- **NO KNOCKBACK** (no stubs: two sites in bank 1 long enough for `call Enter16`). The hero has one contact
  handler per view. Side view (`$4563`, mode 7): sets the timer `(ix+$1F)` = `$20` and an x velocity, and
  while bit 7 of the timer is clear the pad is ignored (`$42DF`). `KnockSideH` (site `$4599`) sets `$A0`
  instead, the game's own "push ended" state (`$452C`): same invulnerable time, no velocity, the pad works.
  Vertical dungeons (`$474A`, mode 8): timer `$38`, and while it is >= `$30` the hero is pushed 2 px down a
  frame, pad ignored (`$4729`): `KnockVertH` (site `$4736`) goes on to the normal walk `$45F2`. The
  overworld (`$4178`) only stops the hero for 8 frames: left as it is.
- **FREE SHOPS / DINA'S PAYOUT** need no stubs: bank 7's code is rewritten in place, shorter. `$9106`
  (Randar / Enny enough-gold test), `$9155` (a shop's price becomes 0 when free), `$9482` (gold subtract,
  returns at once when free), `$94A7` (gold add, only Dina: `ld bc,(DinaBC)`). Shops still show their
  prices.
- ROM-side notes: WALK SPEED `Hook_Step` -> `StepH`: with steps left (`StepLeft`, 1 for X2, 3 for X4)
  `Step_Again` = `call Leave16 ; pop hl ; jp $3D40` (the dispatch again, same `$C801`); a cave entrance sets
  mode `$11` inside the step, so the next pass stops; `StepFace` keeps the first step's `(ix+5)`. EASY CAVE
  ENTRY = `CaveEasy` from `StepH` (`CaveLastX / Y` reset to y `$FF` by `MapH` on every screen load). MONEY
  X0.5 carries the half in `HalfGold`; half damage is rounded up. TEXT FIXES: 10 letters by bank-7 address in
  `TypoFix` + the credits bytes in bank 15 (`SavedBank`) via the DrawString hook (the ending draws via `$7DAC`
  -> bank 15 -> `$030F`). MAP FIXES at `$193D`: `$CAD0` `$8E -> $7E` on screen 54, `$CAD6` `$94 -> $2B` on
  screen 46. Not tested: the credits fix (needs the ending).
- Tested 2026-12-13: the changed bank-7 routines and the multiplier hooks against the original ROM on a Z80
  core (181,000 random cases); all pages by picture; title -> new game, pause menu -> save -> load (old save
  loads); walk speed X4; 6 x 40,000 frames of random input. **Not yet tried by the user.**

## Map on the Pause screen

- The Pause menu's MAP: a 13 x 14 grid of the screens seen (area colors; marks in a square's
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
  arrows = the next seen screen that way, button 1 = the full-size view (below). Help lines centered by
  `DrawHelp` / `NtCentre` (grid "1:OPEN 2:BACK PAUSE:EXIT", info page "1:BIG 2:BACK ARROWS:NEXT": 4
  hints would be > 32 characters, and Pause exits on every page); `SubDraw` prompts are centered, their two
  cursor bytes are positions IN the text.
- Picture (`PicDraw`): the screen at half size on rows 1-12, columns 8-22, one low tile (`$3A..$7A`) per
  distinct metatile (2..61 per screen, median 36), every other pixel of its 16 x 16 (`CompactTab`: bits 7 5
  3 1). Source tiles are read back from VRAM `$2000-$37FF` (the Pause screen uses only `$0000-$13BF`). For
  another area / `$C84C` state, `PicGfx` unpacks asset `$D0` -> `$2000` (+ `PicPatch`: asset `$8D` ->
  `$2780 / $28E0 / $2AE0`) and `$1A77[area] + 1` -> `$2E00` with `$038F` (bank-1 `Stub_Unpack`, since `$0E0B`
  maps the asset over slot 2); the game's set comes back in `PicRestore` from `GfxId` (`$C819` can be 0
  while another set is loaded) and `$C84C`. The hero's own screen comes from RAM `$CA00 / $CC00` / palette
  `$C84D`. Text color: `NtAttr` `$08` = sprite palette (color 15 = white).
- Other screens get the game's **progress patches** (`$1AC4`, done by `PicRoom` / `PicCellM`): the high
  nibble of `$9E48[screen]` (1-4 = L12, K6, J7, C8) -> table `$1B03` -> a mask of `$C845`, then (cell,
  metatile) pairs up to `$FF` (`PicProgP`, 0 = none), e.g. the opened wall on J7.
- **Full-size view** (`MapFull`, button 1 on the info page): the screen at 100 % on name table rows 0-23,
  columns 1-30 (x 8-247, where the game draws it; columns 0 and 31 stay blank like the game's): per cell
  `PicCellM` -> `PicMeta` -> 2 of its 4 tile numbers per row (`PicH` = top / bottom half), attribute `$01`
  (tile 256 + n, background palette, as `$0E34`). `PicPrep` (`PicDraw`'s first half) loads the screen's
  tiles and palette, so it uses the same data as the half-size picture; no text, no sprites (no hero marker:
  user's choice). Arrows = `MapNext`, drawn again; button 1 / 2 = back to the info page of the screen shown
  last; Pause = carry -> the info page's `PicRestore` path.
- Why not 75-80 % (the user's first wish): 18-19 rows leave too few for the text, and at 75 % nearly every
  8 x 8 tile is new (~400; the Pause screen has ~65 free), scaled in Z80 code.

Tested (2026-12-13, PC build, route SAVE page -> LOAD -> Pause -> map with `MapVis` / `MapEnt` / `$C845` /
`MapCur` poked): full view vs the PC build's captures in the `.gvmap` files (240 x 192, no sprites) pixel for
pixel on the hero's screen (sprites aside) and on 8, 33, 46, 75, 87, 92 (`$C84C`), 93, 150, 154; every
difference was a cave entrance or progress state the capture was made with. Arrows / button 1 / 2 / Pause
work; recompiled vs `--interp` dumps along the route: VRAM / CRAM equal, RAM only `$C007` + stack.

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
- Gold: the SAVE page shows what a load gives (the slot's KEEP MONEY ON DEATH, record +44 bit 0, off -> half, rounded down, "(SAVED n)"
  beside it); SAVE GAME shows the saved amount. POWER = the slot's maximum twice (no current power stored;
  a continue starts full).
- Record fields: +1 screen, +2 y, +3 x, +4 frames, +5 seconds (binary), +6 minutes, +7 hours (BCD), +10
  `$C839-$C84B` (power max `$C839`, gold `$C83F`, max `$C842`, progress `$C845`, crystals `$C847` bits 0-6).
  Explored = the ROM's map block OR the PC map files of that slot (`.gvmap` visited flags, `.gvcave`
  entered flags = its last 182 bytes, via `gv_slots_plus_file`); the saved screen always counts. Redrawn
  when slot / record / map block / MAP FIXES / CAVE INFO change, map files re-read every 30 frames
  (`gv_slots.c` copies them a frame after the ROM's save). `GV_PANEL_LOG=1` prints the preview state.

## Testing

- Use `SMS_SAVE_DIR=<copy of the saves>`; options can be poked into `OptB0-2` after a load (e.g.
  `--poke 1050:C0D2=40` = INFINITE LIFE).
- Press routes (6-frame presses): `300:A 380:A 460:A 540:A 620:A` = the SAVE page; `+ 700:A 760:A` = LOAD;
  then `1100:P` = the Pause menu; `1300:A` = STATS, `1250:D 1300:A` = SAVE, 2 x D = MAP, `1250:U 1300:A` =
  OPTIONS; button 2 = `B`. Game Over:
  `--poke 1050:C836=00 1050:C81A=00` (power 0) and wait on K13. `--poke 2000:CAD7=01` makes
  the Game Over password show.
- Engine `SMS_RESET_AT=<frame>,...` (Reset held 10 frames). A Reset-button glitch (scrolled title with
  garbage rows 24-27) the user saw in Emulicious was not reproduced in our runner.
- Not checked yet: the credits fix; Game Over's SAVE GAME since the OPTIONS entry was added to the Pause
  one (no death could be triggered in that test); play by the user (save-slot preview, OPTIONS while
  playing).
