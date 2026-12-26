# Ys - The Vanished Omens

ROM facts, the PC build's options, map, tests and plans. Code: `Common/sms/Ys/` (`ys_qol.c` options + hooks, `ys_map.c` MAP page, side panel and
slot preview; the headers repeat the ROM facts they use). Game folder `Games/sms/ys`.

## ROM and recompiling

- No-Intro "Ys - The Vanished Omens (USA, Europe, Brazil) (En)", CRC32 `B33E2827`, 256 KB. Code: banks 0 and 1 (fixed), 2 (sound driver, slot
  2's usual bank) and small parts of 4, 6-10 and 12; the rest is data. No region test.
- 902 functions, 0 dispatch misses, 100 % static. What needed the recompiler's table keys (`engine.md` "Tables the recompiler finds itself"):
  - `$0008` jumps to entry A of the table at HL: `ld hl,TBL ; rst $08`, often as a last step `jp $0008`. `$44A3` (menus), `$3758` and `$36C5`
    (lists in the houses) take a table for it: `hl_table = [0x0008, 0x44A3, 0x3758, 0x36C5]`. `$0018` only reads a word of a table.
  - Lengths the recompiler cannot see are in `[jump_tables]`. The lists of the shops stand back to back; each has `$C533` + 1 entries.
  - The status line (`$60C0`) maps bank 7 and jumps through a table; two of its steps call bank 7.
  - The light in the mine (`$8856`, bank 7) jumps with `push de ; ret` into an unrolled copy, to one of seven places: `banked`.
  - The line interrupt (`$0540`) jumps to the routine in `$C022`; the recompiler finds all seven itself.
- **No FM sound**: the driver has code for the FM unit (`$DE60` not 0), but this version has no FM songs. Their table would start at `$8CFE`, where
  two routine addresses stand: the driver then plays program code and the game crashes. (The Japanese ROM should have them.)

## The program

- Main loop `$00C4`: jumps by `$C01F` through the table `$00D4`: 1 title, 2 new game, 3 / 4 load a map, 5 draw it again, 6 play, 7 a house (`$C119`
  which), 8 a message (`$C118`, texts bank 3 `$9DA3`), 9 menu, `$0A` status, `$0B` equipment, `$0C` book, `$0D` pause, `$0E` the hero is on a place that
  does something, `$0F` Game Over, `$10` a fight begins, `$11` the fight, `$12` won, `$13` ending.
- Play (`$0DC9`): hero `$0FC8`, fights `$476C`, one of eight steps of the status line `$60B5`, objects `$19CC`. `$0042` waits for the next picture.
- Buttons: 2 opens the menu and chooses, 1 uses the worn item and leaves.

## RAM

| Address | What |
| --- | --- |
| `$C180` | the save slot 1-5 (0 = none yet) |
| `$C181` | map 0-40 |
| `$C182` / `$C184` | scroll x / y (words); `$C186` / `$88` / `$8A` / `$8C` its limits: least x, least y, most x, most y |
| `$C193` | does life come back here: 0 no, 1 fast, 2 slower; `$C198` 1 = the dark mine; `$C19A` 1 = the map goes round (the tower's outer wall) |
| `$C1A0` / `$C1A1` | level 1-10 / experience the next one needs (word, 0 = none) |
| `$C1A4`-`$C1A8` | swords: short, long, talwar, silver, flame. Bit 0 owned, bit 7 worn |
| `$C1AA`-`$C1AE`, `$C1B0`-`$C1B4` | shields, armors: five each, the same way (silver = the fourth) |
| `$C1B6`-`$C1BB` | potion, wing, mirror (`$C1E2` = uses left), mask, necklace, hammer |
| `$C1BD`-`$C1C1` | rings: power (hits twice as hard), shield (hits cost half), timer, heal, evil |
| `$C1C2`-`$C1C7` | the six books |
| `$C1CB`-`$C1DF` | what has happened; `$C1DB` bits 0-6 = the seven bosses beaten |
| `$C210` / `$C211` | the hero on the screen: y / x |
| `$C222` / `$C22A` | life / most life |
| `$C223` / `$C224` | strength / defense with everything worn (worked out at `$BEE8`, bank 8) |
| `$C225` / `$C227` | gold / experience (words) |
| `$C230` + `$30` n | objects, 17 of them |
| `$C252` / `$C253` / `$C254` | a boss: life, strength, defense; `$C120` = which one, 1-7 |
| `$C600` | the map: 64 blocks a row, 10-64 rows |

- **Saves**: five slots in the cartridge RAM from `$8C00`, `$400` bytes each = `$C180`-`$C57F` as they are; the first byte 0 = empty. `$8010`
  "Ancient Ys Vanished Omen" = the RAM is in order (else it is cleared). The cartridge RAM also takes the block table of the map (`$8400`).

## Maps and exits

- `$2533` + 2 n: the record of map n: bank + address of its **block table** (packed twice: `$0C20`, then `$0BEF` with 2 planes, to `$8400` in the cartridge
  RAM; 8 bytes a block = 4 words for the name table), bank + address of the **map** (`$0BEF`, 1 plane, to `$C600`), then `$C193`, `$C194` and
  flags (bit 7 dark, bit 6 goes round). 0 = Minea, 1 the fields, 2 the mountain with Zepik, 3 the path above it, 4-8 the shrine, 9-11 the mine, 12-20 the
  Tower of Darm, 21 its top (the last fight), 22-40 its outer wall (one map for all floors). The game changes single blocks after loading (`$2058`: open doors, chests).
- **Tiles and colors** (`$1DB2`): `$1E15` + 3 n (maps 0-11), `$1E39` (the tower), `$1E3C` (map 21): bank + address of 16 colors, then the background tiles from tile 0
  (`$0695` = `$0BEF` with 4 planes, straight into the video memory). The second 16 colors: bank 7 `$B9C3`. `$1E3F` loads the enemies' tiles.
- `$0BEF`: n (1-127) + a byte = the byte n times; `$80` + n = n bytes as they are; 0 = end.
- **Places**: a block with bit 6 in the collision map sets state `$0E`. `$4B63` works out row x 64 + column and looks it up (also one to the left or right)
  in the map's list; `$4ABF` + 4 n = its address and that of the table of routines behind it. The list has no end mark.
- A place's routine loads another map (`$4C2B`: A = map, HL / DE = scroll, BC = hero y / x), opens a house, a chest or begins a fight.

## A bug of the original: the village market

Choosing the sapphire ring or the mirror although you own it leaves two message numbers on the stack (`$2DDA` pushes them before it looks). When you leave
the shop, `$374C` RET takes them for an address: `$6F50` (harmless) or `$7040`, which writes over a lot of RAM. The mirror chosen twice or three times =
the title screen, four times = the console hangs; what was not saved is gone (seen in the interpreter, i.e. the ROM as it is).
Option BUG FIXES (page FIXES) takes the words away. Without it `ys_left_house` runs the harmless case as the Z80 does and turns the others into the title screen.

## MAP page, side panel, slot preview

- 23 views: the maps 0-21 and the outer wall (all its floors are one map). Names = the game's own list of saves (`$42ED`: MINEA, FIELDS, ZEPIK, HILLS, PALACE,
  MINE, TOWER); houses and ways out are named once their door was seen (`k_spot`: map, row x 64 + column).
- **Seen**: in play (`$C01F` = 6), while a picture is to be seen (`qol_screen_on`), every block that is at least half on the screen (248 x 160 pixels from the scroll), in the dark mine only 40 pixels around the
  hero. Checked 2026-12-26: 60,620 blocks marked in all scenarios, 60,512 of them were on the screen as the map draws them, the others lie at the rim of the lamp's light (`testing.md` "Maps").
  The page remembers the block itself (`$C600`), not only a bit: doors and chests look as they did when he saw them last. Not in a fight (`$11`): `$C600`
  holds something else then.
- Kept per save slot in `<save>.ysmap`; hooks: `$0EDE` new game, `$422F` saved, `$418F` loaded (slot = `$C180`).
- The pictures are drawn from the ROM. Check after a change: `YS_MAP_DUMP=<file>` writes the page's picture (first line = its size, then ARGB); it was compared pixel
  by pixel with the maps drawn from the video memory of the running game.
- **Slot preview** in the side panel: LOAD DATA, SAVE DATA and Game Over use the menu `$44A3` with the cursor places `$42CB` (`$C533`), `$C530` = the slot.
- Test env: `YS_MAP_LOG`, `YS_MAP_KEYS` (keys for the page: L R U D A X Y), `YS_MAP_DUMP`.

## Options

Pages MAP, MULTIPLIERS, CHEATS, FIXES, DISPLAY, SOUND; `ys_qol.ini`.

- **MULTIPLIERS**: EXPERIENCE (enemies `$4837`, bosses `$6ABD`, favors `$2FE7`), GOLD (enemies `$4849`), DAMAGE DEALT (`$47EA`, bosses `$4A41`), DAMAGE RECEIVED
  (`$4922`, bosses `$49D5`).
- **CHEATS**: INFINITE LIFE (also the tower's music `$BA2C` and the holes of the last fight `$7C07`), INFINITE ITEMS (potion, wing `$0ED8`, mirror `$0E46`), HEAL
  ANYWHERE (standing still helps on maps with `$C193` = 0, too), FREE SHOPS (`$3EA4`).
- **FIXES**: BUG FIXES (above). DISPLAY: SIDE PANEL (F2 / pad R1), FAST FORWARD, MAP REVEAL. SOUND: MUSIC, SOUND EFFECTS (effects are on the tracks `$DF2F` and `$DF4F` only).

## Tests

- `sh Tools/sms/ys_suite.sh <outdir>`: 59 scenarios from `ys_scenario.py` (every place of all 41 maps twice, walks with fights, houses, all messages,
  the seven fights won and lost, menus, saving and loading, items, sounds, title, ending), about 85 s, "differ 0" everywhere; 97 % of the functions run (what is
  left is mostly the FM code). 697 jumps, checked with `scen_suite.sh ys jumps`.
- A scenario **loads a map before it puts the hero on one of its places**: the lists have no end mark, so a place of another map runs past them and
  jumps anywhere, in the original, too. Button 1 ends texts and leaves houses; button 2 would open the menu.
- **What makes a jump get lost here**: a long text that still waits for button 1 (it writes `$C01F` at its end), Game Over (he needs protection `$C224` and life all the time, but in the mayor's house, which waits
  until his life is full, only the protection), a fight (out of it only victory or death).
- Options: `Tools/sms/option_check.sh` (test inis `ys_a`, `ys_b`). Test env: `YS_LOG` (every changed number), `YS_HUD_OPEN` / `_PAGE`, `YS_QOL_INI`.

## Plans

- Doors on the map: palace and tower are many separate rooms; the page could number the doors the hero has used (the same number = both ends).
- FM sound from the user's own Japanese ROM, as Phantasy Star Plus does it.
