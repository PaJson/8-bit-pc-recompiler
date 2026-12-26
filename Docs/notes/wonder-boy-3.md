# Wonder Boy III - The Dragon's Trap

ROM facts, the PC build's options, map, tests and plans. Code: `Common/sms/WonderBoy3/` (`wb3_qol.c` options + hooks, `wb3_map.c` MAP page and
side panel, `wb3_pass.c` PASSWORD MEMORY; the headers repeat the ROM facts they use). Game folder `Games/sms/wonder-boy-3`.

## ROM and recompiling

- No-Intro "Wonder Boy III - The Dragon's Trap (USA, Europe)", CRC32 `679E1676`, 256 KB. Code: banks 0 and 1 (fixed), 2 (slot 2's
  usual bank: dragons, events, big enemies), 3 (sound driver) and a little of 7 (Game Over); the rest is data.
- 756 functions, 0 dispatch misses, 100 % static. What needed new recompiler keys (`engine.md` "game.toml keys"):
  - `rst $20 ; dw a0, a1, ...` jumps to entry A of the table behind it (39 tables): `inline_table = [0x0020]`.
  - An object keeps the address of its table of states at (ix+`$26`), its state is (ix+`$20`), `$6667` jumps: `ix_table = [0x26]` (28 places).
  - `$1023` / `$1036` map bank A in slot 2 / the old one again (a list of banks at `$D121`).
- **Region**: the ROM tests it at `$0237` (port `$3F`; `$CF85` = 1 sold outside Japan). On a Japanese console it is "Monster World
  II", shows a SEGA logo of its own, looks for the FM unit and ignores the Reset button. `region = "export"` in `game.toml`.
- No battery: the game saves with passwords.

## RAM

| Address | What |
| --- | --- |
| `$C240` | the hero, 64 bytes: +3 / +6 x, y (words, y = the line below his feet, 16 = the picture's top), +`$0F` (`$C24F`) form: 0 Hu, 1 Lizard, 2 Mouse, 3 Piranha, 4 Lion, 5 Hawk; `$C260` his state (bit 7 = running) |
| `$C280` + 64 n | other objects; `$C2C0`, `$C300` his shots; ix+`$1C` / `$1D` an enemy's hit points |
| `$C262` | the damage of the hit under way (HP x 16) |
| `$C26C` / `$C26E` | the exit he uses: its word, its type |
| `$CF20` / `$CF2A` / `$CF34` | ten swords, shields, armors: bit 0 owned, bit 7 worn (order = the names in bank 7 `$82A0`) |
| `$CF3E`-`$CF42` | fire balls, tornados, arrows, boomerangs, thunder: how many in bits 0-6 (bit 7 = one was used); `$CF69` the chosen item (`$30`-`$34` these) |
| `$CF48` | charm stones (99 most); `$CF49` bit 7 the potion place, bit 0 the key; `$CF4A` medicine |
| `$CF52` / `$CF54` | HP x 16 (word) / most HP, 13 a heart |
| `$CF55`-`$CF5A` | gold, one digit a byte, ones first |
| `$CF5B` / `$CF5C` | the last dragon beaten / opened locks (4 bits) |
| `$CF5E`-`$CF65` | the room's record: exits (word), things in blocks (word), enemies (word), ... ; the game changes `$CF65` (`$FE` while its color program runs, `$FF` at the end). `$CB00` its blocks, 96 a row |
| `$CF87` / `$CF88` / `$CF8A` | 0 = demo / 1 = prologue (the first castle) / 1 = the game goes on after Game Over |
| `$CF89` | leave the main loop; `$CF90` buttons pressed now, `$CF95` held |
| `$CFF9` | the room's song |
| `$D16A` | the dragon's hit points |

## One place each (for hooks)

- `$2506`: DE (HP x 16) off the hero's life, called only from `$4B49`; `$24DE` adds. `$6793`: HL off an enemy's, `$99CE` off a dragon's.
- `$2441`: gold found (DE = 4 BCD digits). Prices: compared at `$34C4` (shop) and `$3AB0` (hospital), paid at `$373F` and `$38A1`.
- `$57EB`: a special weapon less; Hu-Man with 99 charm stones uses all of them for free but the boomerang (type 3, `$57D9`). `$5A32`: the
  boomerang is caught.
- `$4BB8`: death with medicine: one less, the hearts roll like a slot machine (`$38AD`). `$2B1A`: after Game Over the weapons are gone.
- `$0FEE` / `$1004`: wait for the next picture (every loop of the game passes one of them).
- Sound (bank 3): `$105C` everything off, `$104B` play sound A. Eight tracks of 32 bytes from `$C100` (0-3 music, 4-7 effects, bit 0 =
  playing); tracks n and n + 4 share output n. `$C232` bit 0 = FM.

## Rooms

178 records of 18 bytes from bank 4 `$8000`, 166 can be reached:

- 8 bytes for `$CF5E` (word: exits, word: what is hidden in blocks one can break, word: enemies - no two rooms have the same first 6 bytes -, the block that is put where one is broken, number of the color program), word: list of tiles,
  six screen numbers (`$FF` = no more), flags (bits 0-5 = colors), music.
- **List of tiles** (`$08FB`): count, first tile (word), its number in the ROM / 32 (word), up to a 0; `$FFFF` = go on after the last one. The tiles stand in the ROM
  as they are. Under it lies the list all rooms share (bank 0 `$2A55`, loaded once): without it some tiles are garbage.
- **Colors**: bank 7 `$85B0` + 16 n; the second half (tile words with bit `$800`: gray walls, red doors, ...) is always `$85C0`, the sprites' colors. Then the room's **color program** (`$10BC`; bank 7,
  addresses at `$8800`, `$FF` = none; 70 rooms have one: the sky, water, dojo walls): color number (bit 7: a pause follows, bit 6: at once, without the fade), value, pause; `$F0` = go on at, `$FF` = end.
- **Screens** (16 x 11 blocks): bank 5, addresses at `$8000`; packed: below `$E3` a block, `$E3`-`$FE` = the next byte (n - `$E0`) times, `$FF` = the
  next byte is the count (`$FF` = end).
- **Blocks** (16 x 16 pixels): bank 6 `$8000` + 8 n: name table words left top, left bottom, right top, right bottom. Numbers below `$10` are solid (`$141F`, `cp $10`).
- **Exits** (`$4810`), 7 bytes each up to `$FF`: x / 8, lowest y, width / 8, height, type (bit 7: with fade out), word. Type 0 and 22-25 =
  the room's edge (at once), 1 and 13 = door, 2 / 10 / 12 = shop, 3 = hospital, 5 = church, 15 = dragon (word = its number, then an entry
  record), 18-21 = locked, 28 = needs 99 charm stones, 6 / 7 / 9 / 16 / 17 = things in the room (chests, hidden doors), 26 = where the
  form changes. A door opens after UP has been held for ten steps of the game. No exit works in the first eight steps in a room (`$C27D`).
- **Enemies** (`$2948`): kind (`$01`-`$45`), x / 8, y, a byte; an entry with bit 7 is one byte (pictures the room needs); `$FF` = end.
- **Chests** (type 16, its word = number, x / 8, y; `$608F`): 1-7 = a heart, only for a hero who has exactly as many hearts as the number, 8 = the key, 9-11 = the swords `$CF25`, `$CF26`, `$CF20`, the others gold and
  special weapons.
- **Entry record** (6 bytes, `$2620`): x / 8, y (`$FF` = as he is), speed x, speed y (`$80` = as fast as he was), word = room record.

**The rooms fit together on a plane** (found 2026-12-26: 196 of 210 edges exactly; the rest are the endless corridors of the castle and the pyramid's inside). A tall
exit (height over 16) leads left or right: the next room stands beside this one. A flat one leads up (y at most 40) or down: 11 blocks higher or lower; the entry
record's x tells how far to the side, in whole screens. Doors lead out of the plane.

## MAP page and side panel

- 14 areas (`k_area`: the first room of each; the others are found over the edges), 1008 x 66 blocks the largest one. `k_join`: floors joined by a door that belong to one
  picture (the ship's decks, the castle's floors: half screens to the side, from the two x of the door). The other rooms are chambers: the hero is shown at the door that leads there.
- **Names of the areas**: the game names no place, but its credits (bank 7, from `$97D6`) name the dragons: MECHA DRAGON, MUMMY DRAGON, DRAGON ZOMBIE, CAPTAIN DRAGON, DAIMYO DRAGON, "VAMPIER" DRAGON.
  So a dragon's place carries his name (exit type 15: rooms `$8048`, `$8762`, `$883A`, `$88B8`, `$896C`, `$8B1C`, in this order); the others say what one sees there. The first castle is "the
  monster's castle" in the story text (`$9695`).
- **Seen** = the columns of blocks that were on the screen (scroll `$D00F`; a room is always fully high), not while it is dark (`qol_screen_on`: a new room starts with the old scroll). The page shows
  nothing of a room he has not seen, not even that it is there. The room is known by the first 6 bytes at `$CF5E`.
  Shops, hospitals, the church and doors to other areas are named once he has used them (`$C26E` / `$C26C` = the exit he used).
- The game saves with passwords, so **a copy of the map is kept with every password** it shows or PASSWORDS keeps (`<save>.wb3map`, the last 16). Hooks: `$041D` a new game (empty),
  `$0452` CONTINUE (the copy of the password typed, else empty).
- **EXPLORED can reach 100 %** in all 14 areas (checked 2026-12-26): a flood fill through every room from its exits and entries, everything passable but blocks below
  `$10`, brings every column onto the screen. Block `$00` is one that can be broken (the hidden way through the right wall of room `$8A56`); an exit's y is its lowest line,
  its height goes up from there. At 100 % the space without a room turns from fog to black: there is nothing (`nothing`).
- The room he is in is drawn from RAM (`$CB00`: opened doors), the others from the ROM. Checked 2026-12-26 pixel by pixel, colors too: 6,995 columns marked in all scenarios, all
  but 5 (blocks the game changes) were on the screen as the map draws them (method: `testing.md` "Maps").
- Test env: `WB3_MAP_LOG`, `WB3_MAP_KEYS` (keys for the page: L R U D A X Y), `WB3_MAP_DUMP=<file>` (the page's picture: a line with its size and place, then ARGB).

## The password

14 characters from `$3BC1`, 5 bits each; made at `$3B13`, read at `$3C1F`; the 70 bits are listed in the header of `wb3_pass.c`. Gold is
stored as a 4 bit number and an exponent, so it is rounded down by up to 1/16; every medicine is given back as its price; special
weapons come back as 5, 5, 5, 1, 3 when there were at least that many. `WE5T 0NE 0000 000` (`$3F43`) is turned into a full one.

## Options and pages

Pages MAP, PASSWORDS (only with its option), MULTIPLIERS, HELPERS, CHEATS, DISPLAY, SOUND; `wb3_qol.ini`.

- **MULTIPLIERS**: GOLD, DAMAGE DEALT (enemies and dragons), DAMAGE RECEIVED.
- **PASSWORD MEMORY** (HELPERS): every password the church shows is kept (the last ten, `<save>.passwords`, a text file); the page PASSWORDS
  shows the one of this moment and keeps it on confirm (`compose` packs the state in C like the game: 24 random states, the same
  as the game's); CONTINUE has the newest one filled in with the cursor on END, X / Y show the others.
- **CHEATS**: INFINITE LIFE, INFINITE WEAPONS (and medicine), FREE SHOPS (and hospital), KEEP WEAPONS (after Game Over).
- **SIDE PANEL** (DISPLAY, F2 / pad R1): form, hearts, gold, what is worn, special weapons, the map around the hero. **MAP REVEAL**: the whole map.
- **TITLE SCREEN** (DISPLAY): MONSTER WORLD II = the runner answers the region test like a Japanese console, from the next start on.
- **SOUND CHIP**: FM = `$C232`, everything off, the room's song again (`chip_switch`); the original only looks for the unit in Japan.

## Tests

- `sh Tools/sms/wb3_suite.sh <outdir>`: 56 scenarios from `wb3_scenario.py` (all 166 rooms in all forms, every door and chest, all 69 kinds of enemies, the six dragons, the prologue with the curse and the
  way out of the falling castle, the ending, the status screen, five passwords typed in, the demo, Game Over), about 32 s, "differ 0" everywhere; 95 % of the functions run.
  They write the state of a player on the way and send the hero to a room by a list of exits in free RAM (`$DC00`, `$CF5E`); 510 jumps, checked with `scen_suite.sh wb3 jumps`.
- **How a jump gets lost here** (until 2026-12-26 this happened to 84 of 377): put into the ground or a wall he is pushed aside, 8 pixels a picture, at an entrance out of the
  world, and falls for ever; no exit works out there. So: his y from the floor (`floor`), a free column for entries from above and below (`gap`), speed 0. Out of a dragon's room and a shop no exit leads, either.
- **Odd jumps to garbage in a scenario** (`$36DD`, `$603A`) were the scenario's fault: the form was changed while Lizard-Man's flame was in the
  air. The original jumps there, too. Look at the state before the miss before blaming the recompiler.
- Options: `Tools/sms/option_check.sh` (test inis `wb3_a`, `wb3_b`). Test env: `WB3_LOG`, `WB3_PASS_LOG` (the game's password against ours),
  `WB3_HUD_OPEN` / `_PAGE`, `WB3_SET=<frame>:fm=1`, `WB3_PASS_KEYS=<n>` (Y pressed n times on the password screen), `WB3_QOL_INI`.

## Plans

- A Wonder Boy III Plus patch (options in the game), as for the other games: not decided.
