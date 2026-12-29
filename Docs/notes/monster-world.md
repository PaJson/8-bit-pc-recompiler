# Wonder Boy in Monster World

ROM facts, the PC build's options, tests and plans. Code: `Common/sms/MonsterWorld/` (`mw5_qol.c` options + hooks, `mw5_map.c` MAP page and side panel, `mw5_pass.c` PASSWORD
MEMORY; the headers repeat the ROM facts they use; `mw5_` = Wonder Boy V, `mw_` is Miracle Warriors). Game folder `Games/sms/wonder-boy-monster-world`.

## ROM and recompiling

- No-Intro "Wonder Boy in Monster World (Europe)", CRC32 `7D7CE80B`, 512 KB, 1993. Code: banks 0 and 1 (fixed), 5 (doors, damage), 7, 8 (panel, fades), 10, 14 (sound), 16, 21
  (panel, passwords), 22 (rooms, enemies), 25 (pictures of the hero); the rest is data.
- 538 functions, 0 dispatch misses, 100 % static. `$0028` jumps to entry A of the table at HL (`hl_table`); four tables need their length (`[jump_tables]`): `$0B1E`, `$1EC6`,
  `$4988`, `$813B`. `$59CB` jumps to one of two routines (`extra`).
- No FM sound: the driver knows only the PSG. No battery: passwords.
- **Two interrupts in a row** (2026-12-26): in a boss' room a line interrupt is often waiting when the picture's handler ends (`$026D` `ei ; ret`). The engine then pushed the address of that
  `ret` for the second one; found because the suite compares the unused stack bytes too (`engine.md` "Interrupts and the stack").

## The program

- Main loop `$00E0`: jumps by `$C010` through the table `$00E9`: 0 new values, 1 logo, 2 / 3 title (after 2400 pictures the demo), 4 a room is loaded (`$2C35`), 5 play
  (`$3209`), 6 / 7 play in a boss' room (`$3A0C`), 8 / 9 a picture with a text, `$A` / `$B` the ending, `$C` demo (`$C0E0` = which, input from the ROM), `$D` / `$E` the password screen,
  `$F` / `$10` NEW GAME / PASSWORD (`$CC0B`), `$11` room `$45`: nothing leads there and nothing out of it.
- States 5 to 7 never return to the main loop by themselves: doors (`$A29C`), death and the inn do it. `$C6E5` = 1 leads from any of them to the room `$C688` (the tests use it).
- `$002C` = wait for A kinds of pictures (`$C011`). Reset = port `$DD` bit 4: jump to 0; `$CE00`-`$CEFF` (the password) survives it.
- Text: bank 9, addresses by number at `$B871`; `$C697` = number, `$C662` = 1 shows it (`$27E6`). Letters = ASCII - `$20`, with `$3F` = `.`, `$3D` = `,`, `$3B` = `'`, `$20` = `!`,
  2 = space. `$FF` new line, `$FE` page, `$FB` yes / no, `$FC` price, `$FA` / `$F9` on / end.

## RAM

| Address | What |
| --- | --- |
| `$C004` / `$C005` | buttons held / just pressed (up, down, left, right, 1, 2) |
| `$C300` | the hero, 32 bytes: +0 what he does, +4 / +5 y and screen (160 lines each), +6 / +7 x and screen, `$D` / `$E` speed; 15 more objects from `$C320` |
| `$C583` / `$C584` / `$C582` | potion 1-5 / elixir / ocarina |
| `$C585`-`$C58A` | magic: fire storm, quake, thunder, power, shield, return; low digit = left, high digit = most |
| `$C58B`, `$C58C` | hearts (8 most), life as a word: 1/256 of a quarter heart, quarters. `$C68E` = 1 draws it again |
| `$C58E` / `$C590` | the magic (1-6) / thing (7 potion, 8 ocarina) chosen for UP + button 1 / 2 |
| `$C598`, `$C59E`, `$C5A4`, `$C5AA` | sword 0-4, armor 0-5, shield 0-5, boots 0-4 in use; the 5 bytes behind each: which he has |
| `$C600`, `$C672`, `$C6E1`, `$C6E2` | room, side he comes in, number of the door he took, room he came from |
| `$C67D` | gold (word) |
| `$C6F9` / `$C6FA` | attack / defense (word), worked out when a room is loaded (`$B2B2`, bank 21); with the trident (sword 2) the shield does not count |
| `$C6C3`-`$C6C8` | how often each boss is beaten (0-2) |
| `$C6C9`, `$C6F6`-`$C6F8`, `$C6FD`-`$C6FF` | how far the story is: princess, queen, Shiela, Sonia, the dragon, the smith, the dwarfs' child |
| `$CB00`-`$CB2F` | doors by number: 0 = open; `$D000` + number = the text of a shut one |
| `$CD00`-`$CD0F` | chests opened |
| `$C0E3` | not 0: nothing hurts him (the demo) |

## One place each (for hooks)

- A hit: `$5382` (HL = strength `$C5C3` - defense, at least `$0040`), the only place that takes life. Your hit: `$9C8A` (bank 5; B off +`$1B`), bosses too.
- Gold: `$5B21` adds BC, `$5B77` takes BC off or says "too little" (`$C680` = 0): shops `$2A72`, inns `$2B0C`. One who cannot pay an inn sleeps there all the same.
- **Jump**: button 2 at `$479C`, `$5171`: only with something under his feet (`$51BE` = in the air: nothing), `$51F8` begins it (4 dots a picture up; gravity `$5152`). **Water** (`$C695` = 1, rooms `$21`, `$25`, `$44`): sideways
  1 dot a picture at most (`$4EA2`, `$4F75`), on land 1.3 to 2.3 (`$D100`, by the boots); he sinks slowly (`$6443`), every press is a stroke up (`$6404`); without left or right he drifts on for ever.
- **Ground under his feet** (`$493E`, `$5171`): the whole attribute counts, not its low digit: 1, 3, 4 solid, 2 and 8 at their top, 5-7 slopes; `$41` (a person) is no wall for his feet. A solid block stops his head.
- **He falls** (`$75C3`): back to the inn he slept in last, hearts and magic full (`$2D6D`); no gold and no thing is taken (played 2026-12-29).
- Used up: magic `$0EEC`; potion `$0E98`, `$0EA6`; elixir `$53A8` (when he falls); the choice `$0F0E`.
- Sound (bank 14): `$DE04` = song (`$81`-`$91`; `$B0`-`$B3` commands), `$DE05` = effect (`$92`-`$AE`). Tracks of 48 bytes, bit 7 of the first byte = playing, the second byte = the output: music from
  `$DE40`, effects `$DF00`, `$DF30`, `$DF60`.

## Rooms

- 70 records of 16 bytes at `$9CDB` (bank 21): bank of the level, of the tiles, of the objects' pictures; attributes (one byte a block), blocks (8 bytes: four name table words, top left, top right,
  bottom left, bottom right), screens; width, height in screens of 256 x 160 (height 0 = two rows, no scrolling up or down); palette and packed tiles; objects' pictures.
- A screen = the address of 16 x 10 blocks (16 x 16 dots); high byte 0 = that one block everywhere. The attributes are copied to `$CA00`; `$2E32` changes some by room (open
  gates, the shrine in the sea).
- **Attributes**, low digit: 1 solid, 2 from above only, 3 / 4 moving belt, 5 / 6 slope, 8 ladder or rope. High digit: 1 a door to another place of the room (`$C60E` = the list of
  places), 2 a door, `$22` a sealed door (room 4, ocarina), 3 hurts, 4 a sign (bank 7 `$A5B2`) or `$41` somebody one walks against, 5 a gate.
- **Doors**: `$A29C` (bank 5), 7 bytes each at `$9D6B`: room, x screen (`$FF` / width = the left / right end), x / 16 (`$80` = any), y screen (0 / height = above / below), number,
  new room, side. The first one that is open counts; behind one door can be a boss first and another room later. x / 16 may be up to 2 more than in the list; seven of the 189 are a second entry for the
  same doorway. At `$A343` HL points to the door's new room (the map takes the door from there).
- **What opens a door**: at the room's ends at once (`$39C1`); UP (`$4C00`): his x - 7 or - 9, y - 8 is in the door's block, and he stands on a block with 1 or 2 (a ladder's top is none). Out of a house
  DOWN at its `$21` (`$5238`), to the room he came from (`$C6E2`). Into the water only with the trident.
- **A new room**: `$C600` is the next room as soon as he goes through a door, while the old picture fades out with the old camera; then state 4 loads it, and in state 5 the camera still slides into place while
  everything is black (`$C020`-`$C03F`, the colors on the screen, all 0). What looks at the camera must wait for both (`mw5_map_frame`).
- **Places** he starts at: `$A0C4` (bank 22) by room, 4 bytes a side: y, x (words). `$C690` = 1 takes `$C691`-`$C694` instead.
- **Lists** by room (bank 22), the number first: enemies `$88D1`, 12 bytes (x: screen and column; y: row, 10 a screen; kind, picture, ..., [7] gold, [10] hit points); later ones `$8A2B` and
  things that are there from the start `$8D5E`, 10 bytes (x, y, + x, + y, kind, picture, ..., [9] number of the chest; here y = screen and row as two digits).
- An enemy appears when its place is on the screen and he is at least three columns away. Room `$1F`'s list is one too long: its seventh entry is the start of the next list
  (kind `$0F`, unseen).
- **Chests** (kind `$1D`): `$A04E` (bank 8) by number, entries of 3 bytes: picture, sort, number; `$FF` = end. Sorts: 0 hearts full / 1 more heart, 1 a thing of the story, 2 magic, 3
  sword, 4 armor, 5 shield, 6 boots.

| Room | What | Room | What |
| --- | --- | --- | --- |
| 0, `$1B`, `$1C` | the start, the way to the first village | `$1D`-`$21` | the pyramid's cave, the shrine |
| 1, `$22` | the coast | `$25`, `$3B`-`$3D`, `$44`, `$0A` | under water: the sea, the castle's canals, Poseidon |
| 2, `$0B`, `$0C` | the forest, ALSEDO (fairies), the queen | `$27`, `$28`, `$3A` | the end of the castle, Biomeka's part |
| 3, `$23`, `$24`, `$26` | the castle's garden, its halls | `$2C`-`$31` | the bosses: ice bomber, tyrant dragon, demon king, the last one (Biomeka), sphinx, mushroom spirit |
| 4, `$29` | the monsters' cave behind ALSEDO | `$30` | the prince |
| 5, `$40`-`$43` | the pyramid | `$32`-`$36` | the Nightmare Castle |
| 6 | the desert | `$11`-`$13`, `$2A`, `$2B` | the ice world, CHILDAM (`$13`) |
| 7, `$37`-`$39` | the shrine under LILYPAD | `$14`-`$19` | insides of houses: shops, inn, people |
| 8, 9 | the jungle, LILYPAD (dwarfs) | `$3E`, `$3F` | the elder dragon, the smith |
| `$0D` | PURAPRIL (the castle's town) | `$45` | not used |
| `$0E`, `$0F`, `$10` | the volcano, BEGONIA (dragons) | | |

- **Shops** (`$8DEA`, bank 22, by the door's number; prices bank 21 `$89FA`):

| Village | Sells |
| --- | --- |
| ALSEDO | leather armor 30, wood shield 50; healing potion 10, leather boots 30 |
| PURAPRIL | knight sword 250; Excalibur 2500, flame shield 8000; healmore 200, healall 5000, elixir 3000 |
| LILYPAD | steel armor 800; power 500, healmore 200 |
| BEGONIA | flame armor 10000, steel shield 2000; healmore 200 |
| CHILDAM | knight armor 5000, knight shield 3500; healall 5000, ceramic boots 4000 |

- **Bosses**: object kind `$33` (`$2F`: `$30`, only hurt while his eye is open), hit points from `$8BFE` (bank 21); `$C6AD` = 1 when beaten. Then gold falls (4 each) and a chest: the old axe, thunder, the
  legend armor, the trident, the fire storm; the second time a full set of hearts. The last one leads to the ending.
- **Story**: the ocarina opens three doors of the cave (melodies `$0E41`), the queen is in room `$0C`, a knight holds princess Shiela in room `$0A` (beat him, then walk to her), the dwarfs'
  child is inside an enemy of room 9, the mermaid's tears let the shrine of room 9 appear, Poseidon gives the desert boots, the dragon the bracelet that opens the way to the ice world (room `$11`), the smith makes the
  legend sword, which opens the bell tower of room 3.

## Passwords

- 45 letters (2-7, A-Z) = the digits of a number to the base 32, the lowest first; the number = 28 bytes at `$CE80`, the first one the highest. Codes on the screen: `$12`-`$17`, `$21`-`$3A` at `$CEC0`.
- Made at `$9692` (bank 21; `$96F0` = ready), read at `$96F4`, put into the RAM at `$99CD` and `$9B1B`. The game takes one when the sum fits and byte 0 is one of its five inns (`$B263`).

| Byte | What | Byte | What |
| --- | --- | --- | --- |
| 0 | the inn: room `$0B`, `$0D`, 9, `$10`, `$13` | 14-17 | sword, armor, shield, boots: top 3 bits in use, then what he has |
| 1-6 | `$CB00`-`$CB2F` (doors) | 18, 19 | chests |
| 7, 8, 20 | how far the story is | 22, 23 | bosses beaten, 2 bits each |
| 9-11 | most magic of each kind | 24 | potion (3 bits), elixir (8), ocarina (high digit) |
| 12, 13 | gold | 25 / 27 | hearts / the sum of bytes 0-26 |

- An empty screen starts from the beginning. The story's things (axe, bracelet ...) follow from the bosses' numbers.

## MAP page and side panel

- Nine regions (`k_region`), a page each; the rooms stand where they join (`k_at`: their places, by hand), so the pyramid is one picture and the castle one climb. **All names are the game's**: its signs
  ("ALSEDO, THE FAIRY VILLAGE", "PURAPRIL, THE AQUA CAPITAL": texts 6-12) and its people ("THE UNDERGROUND WATERWAY" 95, "THE ICE CAPITAL" 125, "NIGHTMEAR CASTLE" 130, "THE BELL TOWER" 148). They also
  speak of going into a volcano (143, 149): here there are only slopes with fire pits (rooms `$0E`, `$0F`); the Mega Drive version has more places. Rooms of 16 screens take
  two rows ("8 ..." = its second half). Every room has a number; a door that does not simply go on says where it leads: ITEMS, WEAPONS, DWARF, MERMAID, SONIA, INN, BOSS, PRINCE, "TO 5", "THE SEA 2". Doors
  that belong together inside a room: A and A, B and B.
- **Seen** = what was on the screen, in cells of 4 x 5 blocks, and the doors gone through. The world is the same in every game, so there is one map for all games and passwords, `<save>.mw5map`. The
  percentage counts only what one is sure to see (next point).
- **EXPLORED** (`flood`): from every entrance and door through everything that is not solid, but only what the camera shows. **The camera never goes above row 10** (`$37FC`), so the top
  screen of a room does not exist for the player, and in rooms higher than two screens it follows him (`$378E`: he stays between the lines 64 and 160 of the screen; it moves only while he is
  within one screen of it): there a cell counts beside a spot where he stands, climbs or swims. Four cells behind a wall he cannot pass do not count (`k_never`). Until 2026-12-26 the rows
  above 10 and the open sky counted, so seven of the nine regions could not reach 100 %. At 100 % the region's whole map opens.
- **His jump**: 34 pixels up, 34 frames long with the boots 0, 2 and 4; sideways about 45 pixels with the first, 77 with the best. With that every ledge of all rooms can be reached; rooms 9 and `$2B` need their
  moving platforms (thing `$0D`).
- **Chests** seen and not yet opened in this game: CHEST; with MAP REVEAL their contents.
- **Side panel**: hearts, gold, what he wears, magic left / most (`<` = the one UP + button 1 uses), potion, elixir, ocarina, the room around him and the region.
- **Checked** 2026-12-26: 565 pictures of the running game, every tile of all rooms like the drawing from the ROM (only the queen's tree in room `$0C` opens and closes with the story); 5,118 cells marked in all
  scenarios, each of them was on the screen with its own tiles (method: `testing.md` "Maps").
- Test env: `MW5_MAP_LOG`, `MW5_MAP_AT=<page>`, `MW5_MAP_KEYS` (keys for the page: L R U D A X Y), `MW5_MAP_DUMP=<file>` (the page's picture: a line with its size and place, then ARGB).

## Options

Pages MAP, PASSWORDS (only with its option), MULTIPLIERS, HELPERS, CHEATS, DISPLAY, SOUND; `mw5_qol.ini`.

- **MULTIPLIERS**: GOLD (what one finds), DAMAGE DEALT, DAMAGE RECEIVED.
- **PASSWORD MEMORY** (HELPERS): every password an inn gives is kept (the last eight, `<save>.passwords`, a text file: a line may be added by hand); the title screen's PASSWORD has the newest one
  filled in, one press of button 2 goes on there. The page shows the village, gold, hearts and equipment of each (read from the password) and puts any of them on the password screen.
- **CHEATS**: INFINITE LIFE, INFINITE MAGIC, INFINITE ITEMS (potion, elixir), INFINITE JUMPS, FREE SHOPS (inns too), NO WATER SLOWDOWN.
  - INFINITE JUMPS (`mw5_jump`, `$519A`): one press, one jump, also in mid-air. A jump begun there ends at the top of the picture (`mw5_top`, `$493E`; line 160 of the room: the screen above it is never shown, and walls end
    there), unless an open way out is right above him (`mw5_map_way_up`).
  - NO WATER SLOWDOWN: `mw5_water` takes away the limit of one dot a picture, `mw5_swim` (`$643C`) makes strokes, sinking and diving as much faster as his boots make him on land, and he stops as on land.
- **SIDE PANEL**, **FAST FORWARD**, **MAP REVEAL** (DISPLAY), **MUSIC** and **SOUND EFFECTS** volume.

## Tests

- The map: `python -I Tools/sms/mw5_map_test.py <outdir>` (5 s): every spot he can reach, worked out from the ROM; then he is moved over all of them in the running game: no cell that
  counts stays unseen, and with the map files of all 62 rooms together the program says 0 to see in all nine regions.
- `sh Tools/sms/mw5_suite.sh <outdir>`: 59 scenarios from `mw5_scenario.py` (every room from every side, all doors, signs, people, shops, inns, passwords, magic, ocarina, all bosses and
  their chests, every enemy, chest and platform, the equipment screen, demos, the ending, sounds), about 40 s, "differ 0" at every frame. "All doors" is counted with `MW5_MAP_LOG` ("room 05 -> 2D: door 14"); the
  677 jumps with `scen_suite.sh mw5 jumps`.
- **Jumps that get lost**: an open text, a boss before he has said his piece and the picture of the way to the castle do not look at `$C6E5`.
- 95 % of the functions run. The rest: kinds of objects nothing makes (`$27`, `$35`, `$44`, `$4E`), fades and sound commands no data uses, one direction of a fish.
- PASSWORD MEMORY: a night at each of the five inns, then the page's list against the RAM; continue with the third one.
- `python -I Tools/sms/mw5_cheat_test.py <outdir>` (9 s): the jumps, the speeds in the water with all boots, from the ROM every place he can get to with INFINITE JUMPS and a way out of each, and all rooms in the running game
  with buttons at random. `MW5_POS` writes where he is.
- Options: `Tools/sms/option_check.sh` (test inis `mw5_a`, `mw5_b`). Test env: `MW5_LOG` (every changed number), `MW5_PASS_LOG`, `MW5_HUD_OPEN` / `_PAGE`, `MW5_QOL_INI`.

## Plans

- A Plus patch: not decided.
- Idea for later, not decided (user, 2026-12-29: "Maybe the other Wonder Boy games could/should have use for it"): MAP REVEAL = WHOLE MAP that shows what is still missing, as
  in Wonder Boy III (dark = not seen yet, yellow = a door not used yet; `wb3_map.c` `part`, `dark`). Here WHOLE MAP counts as seen in `seen_at`, `been_in` and at the
  doors (`s_seen.door`); chests not opened yet are known, too (`closed`).
