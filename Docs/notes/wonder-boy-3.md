# Wonder Boy III - The Dragon's Trap

ROM facts, the PC build's options, map, tests and plans. Code: `Common/sms/WonderBoy3/` (`wb3_qol.c` options + hooks, `wb3_map.c` MAP page and
side panel, `wb3_pass.c` PASSWORD MEMORY, `wb3_form.c` the hero's form; the headers repeat the ROM facts they use). Game folder `Games/sms/wonder-boy-3`.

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
| `$C240` | the hero, 64 bytes: +3 / +6 x, y (words, y = the line below his feet, 16 = the picture's top), +`$0F` (`$C24F`) form: 0 Hu, 1 Lizard, 2 Mouse, 3 Piranha, 4 Lion, 5 Hawk; +8 / +`$0A` his speed (words, `$100` = a pixel a step; a step = two pictures) |
| `$C241` | bit 6 = in water, 5 = in lava, 4 = in the air (6 and 5 are set anew in every step by the exits of type 6 / 7; `$C270` = the step before) |
| `$C258`-`$C25A` | AP, DP, CP as last worked out (`$2767`): only when something is equipped or his form changes, CP also in a shop. A charm stone just picked up is not in it yet |
| `$C260` | his state (bit 7 = running): 0 hurt, 1 stands, 2 walks, 3 jumps or falls, 4 crouches, 5 strikes, 6 hangs on a wall (Mouse-Man), 8 strikes crouching (Hu, Lizard) or hanging (Mouse) / swims (Piranha) / flies (Hawk) |
| `$C280` + 64 n | other objects; `$C2C0`, `$C300` his shots; ix+`$1C` / `$1D` an enemy's hit points |
| `$C262` | the damage of the hit under way (HP x 16) |
| `$C26C` / `$C26E` | the door he stands at: its word, its type. Set as soon as he is in front of it, also when he only walks past; it opens at `$4C60` |
| `$CF20` / `$CF2A` / `$CF34` | ten swords, shields, armors: bit 0 owned, bit 7 worn (order = the names in bank 7 `$82A0`) |
| `$CF3E`-`$CF42` | fire balls, tornados, arrows, boomerangs, thunder: how many in bits 0-6 (bit 7 = one was used); `$CF69` the chosen item (`$30`-`$34` these) |
| `$CF48` | charm stones (99 most); `$CF49` bits 0-6 keys (the game never gives him a second one), bit 7 = KEY is the chosen row of the status screen (no special weapon); `$CF4A` medicine |
| `$CF52` / `$CF54` | HP x 16 (word) / most HP, 13 a heart |
| `$CF55`-`$CF5A` | gold, one digit a byte, ones first |
| `$CF5B` / `$CF5C` | the last dragon beaten / opened locks (4 bits) |
| `$CF5E`-`$CF65` | the room's record: exits (word), things in blocks (word), enemies (word), ... ; the game changes `$CF65` (`$FE` while its color program runs, `$FF` at the end). `$CB00` its blocks, 96 a row |
| `$CF87` / `$CF88` / `$CF8A` | 0 = demo / 1 = prologue (the first castle) / 1 = the game goes on after Game Over |
| `$CF89` | leave the main loop |
| `$CF66`-`$CF68` | the sword, shield, armor worn (`$09` = Tasmanian Sword, `$1n`, `$2n`) |
| `$CF90` | the pad now, `$D279` the pad in this step of the game, `$CF95` what was newly pressed in it (bit 5 = jump, 4 = strike) |
| `$CF91` | the **second controller**: bits 0-3 up, down, left, right, 4 / 5 button 1 / 2, 6 = the console's Reset; `$CF96` newly pressed (see "Forms") |
| `$CFF9` | the room's song |
| `$D000` | 1 = the room's hidden door is there (exits of type 9, 10; a certain block has to be broken for it) |
| `$D16A` | the dragon's hit points |

## One place each (for hooks)

- `$2506`: DE (HP x 16) off the hero's life, called only from `$4B49`; `$24DE` adds. `$6793`: HL off an enemy's, `$99CE` off a dragon's.
- `$2441`: gold found (DE = 4 BCD digits; the four callers have one byte, so 99 at most; the total stops at 999999). Prices: compared at `$34C4` (shop) and `$3AB0` (hospital), paid at `$373F` and `$38A1`.
  The header then says "GET 64 GOLD" for 22 steps (`$D02C`), the amount in columns 23-26 of its second line; `$46E5` takes it away, but only from column 24 on: with GOLD X100 the first of four digits
  stayed there alone (the user's find, 2027-01-02; `wb3_gold_gone`).
- `$347E`: **CP** (`$C25A`) against what a shop's thing asks for, the only place in the game: too little = bit 7 of its code in `$D133` = "?", not for sale. Equipping never asks for it.
- `$2767`: works out **AP** (the sword's for his form), **DP** (shield + armor) and **CP** (the armor's charm for his form + the charm stones), 255 at most each. A
  thing's record (bank 7, lists of addresses at `$8000`: swords, shields, armors, special weapons): the CP a shop asks for, the price (4 digits, ones first), from +5 on AP or DP
  for each form, from +11 on an armor's charm for each form.
- **Water and lava** slow him in seven places, each asks for `$C241`: `$19EC` gravity a quarter, 3 instead of 8 pixels a step at most, `$1A4F` acceleration half, 3 instead of 4
  pixels (not Lizard-Man), `$1ABF` friction, `$5216` a jump starts with half the speed (so it is as high, but takes 66 instead of 33 pictures), `$54E7` Mouse-Man's jump off a wall, `$573C` a spring
  (block `$05`); `$19CA` = he comes up out of it: twice as fast. Piranha-Man (form 3) swims.
- **Locked doors**: exit types 11 and 12 (`$4988`) ask for a key every time, 18-21 (`$49AF`-`$49E6`) once: then a bit of `$CF5C` is set (the password keeps it) and they count as type 1. Has he a key:
  `$498D`, `$49BD` (Z = no: nothing happens); `$4C89` takes it. Seven in the game: the upper door of the village's tower (18, room `$80B4`), the sky over the village (19, `$8120`), the ruined castle (20, `$8678`),
  and of type 11 the pyramid (`$8306`), Dragon Zombie's tower (`$8510`), Mecha Dragon's castle (`$86C0`) and the same door while that castle falls (`$806C`: no exit leads to this room, so a search over
  the exits misses it). Keys: chests in the rooms `$8252` and `$834E`, and an enemy shortly before three of the doors (`$84FE`, `$86C0`, `$806C`). Five more red doors (type 28, `$49EF`) look the same but want 99 charm stones.
- **The jump button in the air**: `$526B` (Mouse-Man: `$557B`), only for Hawk-Man and for Piranha-Man in water. State 3 with bit 7 clear = a jump begins.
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
- **Hidden in blocks** (`$6373`), up to `$FF`: x / 16, y / 16 (row 0 = 1), what; 0 = the hidden door, then its place (x word, y). The blocks with the number `$00` break under every strike once he owns the Thunder Saber (`$CF25`,
  worn or not: `$11AE`), also under Lizard-Man's flame.
- **Exits** (`$4810`), 7 bytes each up to `$FF`: x / 8, lowest y, width / 8, height, type (bit 7: with fade out), word. Type 0 and 22-25 =
  the room's edge (at once), 1 and 13 = door, 2 / 10 / 12 = shop, 3 = hospital, 5 = church, 15 = dragon (word = its number, then an entry
  record), 11, 12 and 18-21 = locked (above), 28 = needs 99 charm stones (and sets `$CF5B` to 0: the dragon behind it is there again), 6 / 7 / 9 / 16 / 17 = things in the room (chests, hidden
  doors), 17 = where the form changes (below; until 2027-01-02 this note said 26: those are the ways between the floors of Daimyo Dragon's castle). A door opens after UP has been held
  for ten steps of the game. No exit works in the first eight steps in a room (`$C27D`).
  Type 6 / 7 = water / lava, 9 / 10 = a hidden door (to a room / a shop), 14 = a door to another place of the same room, 30 = the door RETURN to the village.
  **A dragon's door (15) has two entry records behind his number**: his chamber (`$8B9A`, ... `$8BF4`: rooms without exits), then where the hero is put after the fight: the first one the
  falling castle (`$805A`, `$806C`, `$807E`, `$8090`, `$80A2`: no exit leads there), the last one the ending's village (`$8C72`).
- **Enemies** (`$2948`): kind (`$01`-`$45`), x / 8, y, what it leaves; an entry with bit 7 is one byte (pictures the room needs); `$FF` = end. What it leaves (`$67C1`): n = one of the 16 things of list n by
  chance (bank 7 `$8BB0` + 16 n; list 1 is 16 times the key), with bit 7 always this thing (`$C1` = the key), `$FF` = nothing.
- **Chests** (type 16, its word = number, x / 8, y; `$608F`): 1-7 = a heart, only for a hero who has exactly as many hearts as the number, 8 = the key, 9-11 = the swords `$CF25`, `$CF26`, `$CF20`, the others gold and
  special weapons.
- **Entry record** (6 bytes, `$2620`): x / 8, y (`$FF` = as he is), speed x, speed y (`$80` = as fast as he was), word = room record.

**The rooms fit together on a plane** (found 2026-12-26: 196 of 210 edges exactly; the rest are the endless corridors of the castle and the pyramid's inside). A tall
exit (height over 16) leads left or right: the next room stands beside this one. A flat one leads up (y at most 40) or down: 11 blocks higher or lower; the entry
record's x tells how far to the side, in whole screens. Doors lead out of the plane. Where the game bends it, `k_join` says how the rooms stand: the pyramid
(outside `$82F4`, `$8318`, `$832A` and inside `$834E`, `$833C` show the same screens) and part 3 of the vampire's castle (down one shaft, up another).

## MAP page and side panel

- 14 areas (`k_area`: the first room of each; the others are found over the edges), 1008 x 66 blocks the largest one. `k_join`: rooms that belong to one
  picture although no edge joins them (the ship's decks, the castle's floors: half screens to the side, from the two x of the door), and the falling castle: it stands at the place of the
  first castle's corridor and goes on from there.
- **Rooms behind doors** (38: chests, shop halls, RETURN, where the form changes, dragons; also `$80C6`, whose place in the plane is the village's street) stand in a frame at the free place
  nearest to their door (`put_near`); door and room carry the same number, from left to right. They count for EXPLORED.
- **Every room he can be in needs a place** (2026-12-29, the user's find: after the first dragon the map stopped). The map had been laid out over the exits alone, so the falling
  castle and the dragons' chambers had none, and the 31 rooms behind doors were neither drawn nor counted: 100 % although a secret room was missing. Four more rooms were
  hidden under others. Now only the ending's village has no place; `Tools/sms/wb3_map_test.py` checks it, together with the marker and 100 %.
- Two rooms that show the same screen at the same place are **twins** (`twin`): seen in one is seen in the other, it counts once.
- **Names of the areas**: the game names no place, but its credits (bank 7, from `$97D6`) name the dragons: MECHA DRAGON, MUMMY DRAGON, DRAGON ZOMBIE, CAPTAIN DRAGON, DAIMYO DRAGON, "VAMPIER" DRAGON.
  So a dragon's place carries his name (exit type 15: rooms `$8048`, `$8762`, `$883A`, `$88B8`, `$896C`, `$8B1C`, in this order); the others say what one sees there. The first castle is "the
  monster's castle" in the story text (`$9695`).
- **Seen** = the columns of blocks that were on the screen (scroll `$D00F`; a room is always fully high), not while it is dark (`qol_screen_on`: a new room starts with the old scroll). The page shows
  nothing of a room he has not seen, not even that it is there. The room is known by the first 6 bytes at `$CF5E`.
- **MAP REVEAL** (WHOLE MAP) is there to find what one has missed: what was not seen yet is dark, rooms not entered have a yellow frame and a yellow number at their door, shops and ways to
  other maps not used yet a yellow name.
- The color program of the falling castle (number 1, only these five rooms) lets the background pulse between red and black; the map shows the black (`ALARM`).
  Shops, hospitals, the church and doors to other areas are named once he has gone in (`wb3_map_door`, `$4C60`; until 2026-12-29 the map asked `$C26E`, and a shop counted when he only walked past it).
- The game saves with passwords, so **a copy of the map is kept with every password** it shows or PASSWORDS keeps (`<save>.wb3map`, the last 16). Hooks: `$041D` a new game (empty),
  `$0452` CONTINUE (the copy of the password typed, else empty).
- **EXPLORED can reach 100 %** in all 14 areas: a flood fill through every room from its exits and entries (2026-12-26), everything passable but blocks below
  `$10`, brings every column onto the screen; the rooms behind doors are one screen each (one has two), and `wb3_map_test.py` moves him through all of them in the running game: 0 of 8,736 columns left.
  The first castle and its fall can only be seen before the village: a new game has to look at all of it there. Block `$00` is one that can be broken (the hidden way through the right wall of room `$8A56`); an exit's y is its lowest line,
  its height goes up from there. At 100 % the space without a room turns from fog to black: there is nothing (`nothing`).
- The room he is in is drawn from RAM (`$CB00`: opened doors), the others from the ROM. Checked 2026-12-26 pixel by pixel, colors too: 6,995 columns marked in all scenarios, all
  but 5 (blocks the game changes) were on the screen as the map draws them (method: `testing.md` "Maps").
- Test env: `WB3_MAP_LOG` (every room's place, then what is new), `WB3_MAP_KEYS` (keys for the page: L R U D A X Y), `WB3_MAP_DUMP=<file>` (the page's picture: a line with its size and place, then ARGB).

## Forms

- **The six rooms that change him** (exit type 17, a place in the air he jumps through): `$8B2E` (village, number 11 on the map; its door is in number 10 and hidden: break the block up in the left wall, tested 2027-01-02), `$8B40` (the castle in the lava), `$8B52`, `$8B64`, `$8B76`, `$8B88`
  (Vampire Dragon's castle). `$49A9` sets `$CF6A` = 3, the main loop runs `$B6B0` (bank 2): the next form, after `$CF5B` + 1 (or 5) Lizard-Man again; never Hu-Man. `$B6C3` stores it, `$B6CA` changes
  him: his shots `$C2C0`, `$C300` are gone, he flashes, `$1F28` loads Lizard-Man's flame pictures, `$2767` works out AP / DP / CP. It ends with color program 0, which is right in these rooms only.
- **The original can change him anywhere** (`$4EEC`, tested 2027-01-02): Tasmanian Sword worn (one shop, room `$85FA`, 1480 gold, 50 CP), a strike in the air, and on the **second controller** button 2 alone
  (`$CF91` = `$20`): the next of all six forms. It forgets his shots, the flame pictures and AP / DP / CP, so it can go wrong. The second controller does two more things: any direction opens the
  status screen (`$0C88`, the user remembered it), button 1 ends the scene after a dragon (`$B694`). In our program nothing presses it (all pads are the first one).
- **His body** (bank 6: `$8718`, form, animation, pictures of 1 + 8 + 4 bytes: time, body and strike, two addresses): from the line above his feet up, 23, 28, 13, 22, 26, 23 pixels high (Hu ... Hawk) and 15 wide, Mouse-Man 13.
  So only Mouse-Man fits under one block. Each form has its own list of states (`$5069` ...): the same but for 3, 6 and 8.
- A password keeps any form, whatever the last dragon is, and the original takes it.

## The password

14 characters from `$3BC1`, 5 bits each; made at `$3B13`, read at `$3C1F`; the 70 bits are listed in the header of `wb3_pass.c`. Gold is
stored as a 4 bit number and an exponent, so it is rounded down by up to 1/16; every medicine is given back as its price; special
weapons come back as 5, 5, 5, 1, 3 when there were at least that many.

**The secret one**: `WE5T 0NE 0000 000` (Westone made the game; there is no O and no S). `$3F26` compares with `$3F43`, the only password in the ROM, and takes `MKWH WBZ TY3J 0GP` (`$3F51`) for it: Hu-Man, 8 hearts,
99 charm stones, 983040 gold, all equipment, the key, the four locks open, last dragon 4 (only Vampire Dragon is left).

## Options and pages

Pages MAP, PASSWORDS (only with its option), MULTIPLIERS, HELPERS, CHEATS, FORMS, DISPLAY, SOUND; `wb3_qol.ini`.

- **MULTIPLIERS**: GOLD, DAMAGE DEALT (enemies and dragons), DAMAGE RECEIVED.
- **PASSWORD MEMORY** (HELPERS): every password the church shows is kept (the last ten, `<save>.passwords`, a text file); the page PASSWORDS
  shows the one of this moment and keeps it on confirm (`compose` packs the state in C like the game: 24 random states, the same
  as the game's); CONTINUE has the newest one filled in with the cursor on END, X / Y show the others. The secret one stands on both, too (the user's wish, 2027-01-02).
  - **Start with one from the page** (A, A again; the same day): the game begins anew and goes its own way with nothing to wait for, 2 s to the village. `wb3_pass_go`: in the next wait loop
    (`$0FEE`, `$0FF9`, `$1004`: every loop of the game has one of them, the dragon fight's pause only `$0FF9`) `call_by_address(0x0000)`, as after power-on; the logo and the title see a button (`$CF90`),
    CONTINUE / NEW GAME is left out (`$2B30`), the password screen presses END by itself (`$3EEC` -> `$3F06`). So the game checks the password itself, and a wrong one stays on the screen.
- **CHEATS** (seven rows, the most a page takes): INFINITE LIFE, INFINITE WEAPONS (and medicine), INFINITE KEYS, INFINITE JUMPS, FREE SHOPS (and hospital), KEEP WEAPONS (after Game Over), NO WATER
  SLOWDOWN.
  - INFINITE KEYS (`wb3_key`, `wb3_key_used`; the user's wish, 2026-12-29): every locked door opens, with a key or without, and none is taken. His key count stays what it is; the side panel shows KEY all the time. The
    doors that want 99 charm stones stay shut (the help line says so).
  - INFINITE JUMPS (the user's wish, "with any character that can't fly"): one press, one jump, also in mid-air (`wb3_air_jump`: on at `$5248` / `$5558`, where one jump follows the other on
    the ground). The top of the screen stops him as it stops Hawk-Man; no way out of the world was found (eight rooms without an exit at the top).
  - NO WATER SLOWDOWN (`wb3_water`, all seven places): water and lava as air. Only the walk and the jump would not do: a spring would throw him a quarter as high, and coming up out of the water twice as
    fast is meant for the weak jump there. What water does otherwise stays (Hawk-Man is hurt, bubbles, the splash, Piranha-Man swims).
  - FREE SHOPS: no gold, and no charm points either (`wb3_charm`). IGNORE CP was a row of its own at first; the user joined the two to make room for INFINITE KEYS.
  - The demo plays as it was recorded with the last two that change his moves.
- **FORMS** (a page of its own, CHEATS is full; the user's wish, 2027-01-02: "change form freely"): ALL FORMS = the rooms offer all six, Hu-Man too (`wb3_form_room`, `$B6C3`). CHANGE ANYWHERE = X / Y, the form before / after,
  at once, in the air and in fights too (`wb3_form_step`, `$4751`): the same forms as in the rooms, so without ALL FORMS those he has; then Hu-Man stays Hu-Man (he could not come back). Not in the demo, after a hit, at a door, in the ending.
  - **Room for the body**: Mouse-Man in his tunnels or on a wall would get big inside a block, and the game pushes such a hero to the side, out of the world in the end. So `room_for` looks for the nearest free
    place (16 pixels at most, never behind a wall), and where there is none the game's "no" (sound `$1C`) is all that happens.
  - Done by hand, not with the game's `$B6CA`: that one takes 1.7 s, and its last color program is wrong in the 64 rooms that have one of their own. What it does besides is done here, too (shot, pictures, AP / DP / CP).
- **SIDE PANEL** (DISPLAY, F2 / pad R1): form, hearts, gold, what is worn, AP / DP / CP as on the status screen (worked out anew all the time: `wb3_points`), special weapons, the map around the hero.
- **TITLE SCREEN** (DISPLAY): MONSTER WORLD II = the runner answers the region test like a Japanese console, from the next start on.
- **SOUND CHIP**: FM = `$C232`, everything off, the room's song again (`chip_switch`); the original only looks for the unit in Japan.

## Tests

- `sh Tools/sms/wb3_suite.sh <outdir>`: 56 scenarios from `wb3_scenario.py` (all 166 rooms in all forms, every door (154) and chest, all 69 kinds of enemies, the six dragons, the prologue with the curse and the
  way out of the falling castle, the ending, the status screen, five passwords typed in, the demo, Game Over), about 32 s, "differ 0" everywhere; 95 % of the functions run.
  They write the state of a player on the way and send the hero to a room by a list of exits in free RAM (`$DC00`, `$CF5E`); 510 jumps, checked with `scen_suite.sh wb3 jumps`.
- **How a jump gets lost here** (until 2026-12-26 this happened to 84 of 377): put into the ground or a wall he is pushed aside, 8 pixels a picture, at an entrance out of the
  world, and falls for ever; no exit works out there. So: his y from the floor (`floor`), a free column for entries from above and below (`gap`), speed 0. Out of a dragon's room and a shop no exit leads, either.
- **How a door stays shut in a scenario** (until 2026-12-29 four of them never opened, although it said "every door"): some hang in the air and he falls past them, or out of the room; enemies push him away; while
  his form changes no jump works. So `go(hover=True)`, `Run.door` (he is held in place until it opens) and a pause after the rooms that change his form; `wb3_map_test.py` counts the doors where the game opens them.
- **Moving him by pokes**: at most 16 pixels a step. More, and the game's scrolling writes garbage everywhere and hangs (a test's fault, not the recompiler's).
- `python -I Tools/sms/wb3_map_test.py <outdir>` (10 s): the map, see above, and every door opened. `python -I Tools/sms/wb3_cheat_test.py <outdir>` (10 s): NO WATER SLOWDOWN (the curve of a walk and a jump under
  water = the one on land, picture by picture), INFINITE JUMPS, FREE SHOPS, INFINITE KEYS at all seven locked doors, AP / DP / CP against the status screen.
- **Odd jumps to garbage in a scenario** (`$36DD`, `$603A`) were the scenario's fault: the form was changed while Lizard-Man's flame was in the
  air. The original jumps there, too. Look at the state before the miss before blaming the recompiler.
- `python -I Tools/sms/wb3_form_test.py <outdir>` (15 s): the six rooms, X / Y, the picture after a change = the one of a hero who came in that form, Mouse-Man at 2,600 tight places (the ROM's blocks say how far the
  nearest free place is; afterwards the game must not push him), all scenarios with X / Y at random, the original's way with the second controller. Six faults put in on purpose were all found.
- `python -I Tools/sms/wb3_pass_test.py <outdir>` (15 s): the secret password typed in; starting with it from the middle of every scenario gives the same state; the list, CONTINUE, the page with real keys, 150 starts in one run.
- Options: `Tools/sms/option_check.sh` (test inis `wb3_a`, `wb3_b`). Test env: `WB3_LOG`, `WB3_POS` (where he is, his speed, state and values, every picture), `WB3_PASS_LOG` (the game's password against ours),
  `WB3_HUD_OPEN` / `_PAGE`, `WB3_SET=<frame>:fm=1`, `WB3_PASS_KEYS=<n>` (Y pressed n times on the password screen), `WB3_PASS_GO=<frame>:<n>,...` (start with the n-th, 0 = the secret one),
  `WB3_FORM_PRESS=<frame>:1,<frame>:2` (X, Y), `WB3_QOL_INI`.

## Plans

- A Wonder Boy III Plus patch (options in the game), as for the other games: not decided.
