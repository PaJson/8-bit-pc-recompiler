# Golden Axe Warrior

ROM facts, the PC build's options, the maps / side panel, tests and plans. Code:
`Common/sms/GoldenAxeWarrior/` (`gaw_qol.c` options + hooks, `gaw_map.c` maps, side panel, slot preview; both
headers repeat the ROM facts they use). Game folder `Games/sms/golden-axe-warrior`.

## ROM and recompiling

- No-Intro "Golden Axe Warrior (USA, Europe, Brazil) (En)", CRC32 `C7DED988`, 256 KB. No FM sound (the game
  never writes port `$F2`).
- 1245 functions, 0 dispatch misses in every test, 100 % static. The ROM dispatches almost everything through
  helpers, so nearly all code is reached through `[jump_tables]` (103 tables):
  - `rst $18` / `jp $0018` = `add a,l ; ld l,a ; ... ; jp (hl)` through the word at HL + A: sites `ld hl,TBL ;
    rst $18` (A already doubled). Main state `$C01D` (even values) table `$00DC`; object types table `$2B63`
    (type n at `$2B63 + 2n`; registered from `$2B65`, 127 entries).
  - `rst $08` = the same without the jump (fetch a word).
  - Enemy types: `ld hl,TBL ; jp $4C60` (`$4C5D` falls into it): bank 2 mapped, jump through TBL + (IX+1) = the
    enemy's state; 45 tables in bank 2 (`$8522..$AB40`) + `$4D3E` in bank 1 (entries 1-5 registered as
    `$4D40`; entry 0 = `$984F`, reached through `$9843`). Bound of each table = its first target above it.
  - Room scripts: bank 2 `$B762 + 2 * room` (512, many shared, `$B761` = `ret`), run through `($C0A4)` at
    `$5BB3`; they also point into the fixed slots (shared helpers `$5D4C`, `$654D` ...), which needed the
    recompiler change "slot-2 table, fixed-slot target" (`engine.md`).
  - Sound driver (bank 6): commands `$811D` and `$86F3` (command - `$E0`, 32).
  - `[functions] extra`: line-interrupt handlers `$0263 / $0275 / $0280` (through `($C02C)` at `$0262`), the
    intro text events / frame vector (`$10F1` list, `($DCEC)`), the room-script helper `$6603`'s targets
    (`$6614 $661C $6624 $6634`, DE from its callers), the 3-byte list `$624C`.
- Fall-through gaps (5): data in `$0FEx` and bank 6 decoded as code, and `$A375 jr nc,$A378` = a real jump
  into the middle of `neg` (`ed 44`: its second byte runs as `ld b,h`), both paths emitted.
- `Tools/sms/stack_shapes.py`: no callee-clean routine (the `pop af` ones are room-script helpers that drop
  their caller's return).

## RAM and ROM facts

- **Main state** `$C01D`: `$00` title / attract, `$12` name entry + intro text, `$04` New Game (`$2433`),
  `$06` continue / enter at room `$C0C0` (`$246F`, also after loading), `$0C` playing (`$24F3`), `$10` the
  inventory screen, `$16` talking to a person (`$7390`, person `$C0A7`: 0 = the save man `$73E5`).
- **Rooms**: 512 screens of 16 x 10 metatiles of 16 x 16 px (playfield 256 x 160, status bar below). Room =
  `$C0B9` (16-bit; `$C0BA` = 1 in the labyrinths). Layout: pointer bank 8 + (2n >> 8), word at `$8000 + (2n &
  $FF)`, RLE `$0C00` (0 = end, n < `$80` = the next byte n times, n >= `$80` = n & `$7F` literals; C = stride)
  -> RAM `$DC00` (160 bytes, rows of 16). Rooms 0-255 = outside: the overworld = rows 1-15 x columns 0-14
  (15 x 15 screens, exactly the user's map picture `ROMs/sms/Maps/golden_axe_warrior_map_168.png`); row 0 and
  column 15 = houses, shops and caves. Rooms 256-511 = the labyrinths (rows 1-15 x columns 0-14 again).
  `$C0BB` = the outside room a house was entered from (the save stores it as the continue room `$C0C2`).
- **Area** `$C040` (`$175F`): 0 overworld, 1 inside (room < 16 or column 15), 2 labyrinth. Area set (`$16D0`)
  = bank `$0F - area`: `$8000` 16 background colours (-> `$DCA0`), `$8010` tiles (4-plane RLE `$032A`, every
  4th byte, to VRAM 0), then the metatiles (RLE stride 2 -> RAM `$C900`, 8 bytes = name-table words top
  left, top right, bottom left, bottom right). Labyrinth n colours: bank 5 `$BEB8 + 16 n` (`$BE78`; rooms in
  the list `$BF68` are all black without a light, `$C0AD`).
- **Labyrinths**: entered by room scripts calling `$6560` with E = 1..10 (`$C037` = E, start room = `$100 +`
  byte `$6589 + E`): 1 `$1E4`, 2 `$171`, 3 `$1F8`, 4 `$1F0`, 5 `$186`, 6 `$187`, 7 `$1DB`, 8 `$1EA`, 9 `$1FC`,
  10 `$18D` (Death Adder's castle, 45 rooms). Entrances (overworld room: labyrinth): `$B9` 1, `$D6` 2, `$62`
  3, `$10` 4, `$49` 5, `$8B` 6, `$1B` 7, `$29` 8, `$EB` 9, `$89` 10. Exit = room script `$654D`. Indoor rooms
  through `$6594` (E = the room). Stairs = room scripts `ld e,room ; call $5CFB`. Which rooms belong to which
  labyrinth is not stored: `gaw_map.c` follows doors (frames: top row 0 col 6 = `$28`, bottom row 9 col 7 =
  `$80` / `$00`, left col 0 row 3 = `$13`, right col 15 row 3 = `$1D`; both rooms need the frame) and stairs
  from the start rooms; 4 rooms belong to none. Doors open / close at run time (`$1BCD`, flags `$C100 +
  room`).
- **Enemies**: 8 per room from bank 12 `$A34E + 8 * room` into `$C600` (48 bytes each); `$C200 + room` = the
  killed ones (bits).
- **Objects** `$C300 + $30 n` (32 slots, update `$26B6`): +0 type, +1 state, +3 flags, +`$11` Y, +`$13` X,
  +`$18` life, +`$1D` the damage / touch of this frame. The hero = `$C300` (Y `$C311`, X `$C313`).
- **Hero**: life `$C318` of max `$C0DA` (8 per heart, cap 128; the boss heart `$2A6B` adds 8 and sets the
  crystal `$C0CE + labyrinth` = `$80`); magic `$C0DB` of `$C0DC` (8 per pot); horns `$C0DD` (1 byte, cap 255);
  `$C0DE` = another counter (cap 99); `$C0DF` = the selected item (table `$2EDB`). Crystals = `$C0CF-$C0D7`
  bit 7.
- **Horns**: pickups are objects in the enemy slots: type 8 = one horn (`$28ED`: `ld a,($C0DD) ; add a,$01
  ; jr nc ; ld a,$FF`), type 9 = five (`$2959`). Shops `$61D5`, a 30-horn cost `$2F85`, NPC gifts `$6497`.
  Death (`$2626`, the continue path): 3 * (horns / 4) kept (`$262B..$2635`).
- **Damage**: an object's hit is put in +`$1D` (with the attacker in +`$1E`); the update `$2768` takes it
  (`ld c,a` at `$277A`) and subtracts it from +`$18` (`$279B` / `$27CF` / `$27DA`). The hero's life `$C318`
  goes down only there; every other writer heals (`$160E` load, `$2625` continue, `$298A / $29B6` pickups,
  `$302F` the heal spell, `$30D6`, `$76D0` a healer).
- **Hit test** `$2346` (per object, every other frame): IX = the one that may be hit, IY = each attacker of a
  list by IX's slot (table `$2404` -> `$2424`: enemies, slots 16-31, against slots 0-8; the hero against slots
  9-31). Boxes: 4 bytes (x offset, width, y offset, height) at bank 2 `$8100 + 4 * id`; IX's id = +`$1B`
  (hurt box), IY's = +`$1C` (attack box), both written per animation frame (`$0A15`).
- **Sword**: not an object, the hero's +`$1C` during a swing (frame 5): 10 up `x -2 w 8, y -28 h 16`, 11 down
  `x -7 w 8, y -4 h 16`, 12 left `x -20 w 20, y -10 h 8`, 13 right `x -1 w 20, y -10 h 8`. The hero's body
  is `x -3 w 5, y -15 h 13`, so an enemy 9-12 px above a left / right swing touches the hero but is missed.
  Hero animation sets: bank 12 `$80A0 + 8 * c` (`$369F`; c = 0, or `$C0E1` + 1 with item `$C0DF` = 1, + 4
  when `$C041` = 2). The sword uses the same boxes whatever `c` is; item 1 upgraded (sets 2 / 3 / 6 / 7) has
  its own sweeping swing (boxes 14-25, not widened).
- **Magic** `$C0DB` goes down in three stores `ld ($C0DB),a`: a spell `$30CE` (`$30C9`: cost = the table at
  HL plus (`$C0DF` & 3), `sub l ; ret c` = not enough; e.g. item 7 `$3021` = the heal spell, 3 pots) and two enemy
  types that drain a pot on touch (`$4FCA` / `$4FEB`). Selected item `$C0DF` -> table `$2EDB`.
- **Saves**: 3 slots, battery RAM `$0400 + $400 n` (table `$78C2`: `$8400 / $8800 / $8C00`) = RAM `$C0B0-$C2FF`
  (`$250` bytes: +0 the name (8 bytes, ASCII), stats, the room flags `$C100-$C2FF`); a slot is used when its
  first byte is not 0; `$8030` = the last slot + 1. Save = the man in houses (`$73E5`: YES / NO, then FILE NO.
  1-3 / EXIT, copy at `$7424`); load = title LOAD DATA (`$15D7`, copy at `$15F6`). Both slot menus run
  `$7744` (cursor `$C0A0`, entries `$C0A1` = 3) every frame; button 2 confirms, button 1 cancels.
- **Sound** (bank 6 driver, update `$8000` from the frame interrupt): 48-byte slots, music `$DE40 / $DE70 /
  $DEA0 / $DED0`, effects `$DF00 / $DF30 / $DF60`; +0 bit 7 playing, +1 PSG channel (`$80 / $A0 / $C0 /
  $E0`). Requests `$DE08`.

## Options (menu pages MAP, MULTIPLIERS, TRAVEL, HELPERS, CHEATS, DISPLAY, SOUND; the scheme of `options-spec.md`)

Settings: `gaw_qol.ini` in the game folder or `$GAW_QOL_INI`. Every default = the original game.

| Option | ini key | How |
| --- | --- | --- |
| INFINITE LIFE | `infinite_life` | `gaw_damage`: the hero's hits = 0; every frame while playing (state `$0C` / `$10` / `$16`, hero object type 2, life > 0) the life is set to the maximum |
| INFINITE MAGIC | `infinite_magic` | `gaw_magic` at `$30CE` / `$4FCA` / `$4FEB` (resume +3): the store is skipped |
| UNLIMITED HORNS | `unlimited_horns` | price checks: `gaw_price` (A = 255 before `sub` / `cp`) at `$61D9`, `$74AE`, `$6879`, `$7A7B`, `$7AA6`. Horns taken: `gaw_pay` skips the store at `$61EB`, `$2F8D`, `$6514`, bank 2 `$A3FA`; `gaw_pay_step` at `$686A` (only when C = `$FF`: the same loop adds). Also keeps the horns on death. Test: warp to shop rooms `$5F` (gamble, 10) / `$7F` (inn, 70) with 0 horns |
| KEEP HORNS | `keep_horns` | `gaw_death_horns` at `$262B` (resume `$2638`): the quarter is not taken |
| SWORD WIDTH (off / +4 / +8 px) | `sword_width` (0 / 4 / 8) | `gaw_sword_left` / `_right` / `_top` / `_bottom` at `$23B1` / `$23B9` / `$23C1` / `$23CA`: for the hero's boxes 10-13 the two edges across the swing move apart (the length stays) |
| KNOCKBACK (on / off) | `knockback` (1 = original, 0 = off) | `gaw_knock_push` at `$386A` (resume `$386D`): no 8 px push (the grid snap stays); damage, the grace time and the ended swing stay |
| MAP TELEPORT | `teleport` | MAP page (`gaw_map.c`) -> `gaw_tp_request`; `gaw_room_tick` at `$2502` changes the room |
| CRYSTAL RETURN | `crystal_return` | `gaw_crystal` at `$2AA8` (the pickup is done); 60 frames later `gaw_room_tick` puts the hero in the labyrinth's start room |
| FAST FORWARD | `fast_forward` | engine turbo speed |
| SIDE PANEL, MAP REVEAL (DISPLAY) | `side_panel`, `map_reveal` | `gaw_map.c` (below) |
| HORNS x0..x10 | `horns_multiplier` | `gaw_horn1` / `gaw_horn5` at `$28F0` / `$295C` (resume `$28F6` / `$2962`): A + gain x N, cap 255 |
| DAMAGE DEALT / RECEIVED x0..x10 | `damage_dealt`, `damage_received` | `gaw_damage` at `$277B`: C x N (cap 255); IX = `$C300` = received |
| MUSIC / SOUND EFFECTS 0..100 % | `music_volume`, `sfx_volume` | the effect slots' channels get the effect gain, all others the music gain |

- **Hit reaction** (hero): his update `$2DBE` calls `$37DA` when +`$1D` is set (not when the shield blocks).
  `$37DA` picks the direction from the attacker, snaps the hero to the 8 px grid, ends the swing / walk and
  adds 8 px unless blocked. Doors, stairs and entrances need X and Y both multiples of 8
  (`$C0A6` bit 4) and the hero only leaves a grid line along the way he walks: skipping the snap left him
  off the grid, with nothing to enter. Enemies are pushed by the object update instead (`$2818`, jump table `$2830`,
  only with +3 bit 3, which the hero does not have).
- **Room change** (what a house exit `$65E1` does): `call $18E2` (HL = room), hero `$C311` / `$C313` /
  `$C30A` (direction), `$C01D = 8`, `jp $0B12` (fade out, in `$DCA0` itself); state 8 = `$24B6` loads the
  room. The area set `$16D0` (tiles + colours) is skipped when the area is unchanged (`$C066` = `$0F -
  area`), and the faded colours would stay black: a warp within an area writes `$C066 = 0`.
- **Crystal**: object type `$0F` (routine `$2A6B`; the object table `$2B65` is indexed by type - 1).

## Maps and side panel (`gaw_map.c`)

- Everything is drawn from the ROM with our own renderer (the tables above), checked against the game's
  screens and the user's map picture. A room is explored once the hero was in it (state `$0C`); its live
  layout (`$DC00`) is kept too (opened doors, secrets) and drawn instead of the ROM's: cells that change more
  than once in a visit are animation and keep the ROM's value, a layout is kept once it stayed 40 frames.
- MAP page (first, full screen inside): a cyan cursor on a room (arrows); A / Z / Enter cycles the zoom: the
  whole map -> 3 x 3 rooms around the cursor -> the cursor's room alone ("NOT EXPLORED" if so) -> the whole
  map; R2 / L2 zoom in / out, back = out. X / Y (Q / E) = WORLD and each labyrinth seen (all with MAP
  REVEAL). The explored %, the hero blinking (in a house: the room it was entered
  from); the cursor starts on the hero's room each time the menu opens. MAP REVEAL = explored / whole map.
- **EXPLORED can reach 100 %** (checked 2026-12-26): every one of the 225 rooms can be entered. 19 have no open edge in the ROM's layout: water (name-table bits `$C0`; walls have only `$80`), where he sails freely
  with the boat (an item flag in `$C0E1`-`$C0F8`; tried in rooms `$19`, `$89`, `$99`), and caves, a channel and a town behind a secret, all with a door script inside. The labyrinths' rooms are found by the doors
  themselves. (Until then the number was rounded up: 100 % with a room missing.)
- **Town names** (`k_towns`, by overworld room): `$22` Numibi, `$2E` Eren, `$4C` Sid, `$55` Kari-Kari, `$57`
  Dagorald, `$C7` Saylun, `$CE` Halls, `$F0` Riksas, `$FE` Aires. From the dialogue (bank 3, plain ASCII):
  house room scripts pick a line by `$C0BB`, the outside room (lists of room + text pointer, `$667E`). Each town
  names itself, except Saylun (a line there speaks of the many who used to live in Saylun, and the map shows
  it destroyed). The starting village `$94` is never named. Shown on explored rooms: on the zoomed room
  pictures, in the MAP page header at the cursor ("WORLD: KARI-KARI") and as the side panel's room title.
- **Labyrinth entrances**: from the overworld room scripts (`ld bc,pos ; ld e,n ; call $6560`; pos = `row * 64 + column * 2`,
  row and column in 8 px, the foot of the doorway). A numbered badge on the world map and the room pictures once
  the labyrinth has been entered (all with MAP REVEAL): yellow, green when its crystal is taken (a save
  slot's preview uses that slot's crystals). The header says "WORLD: LABYRINTH n" at the cursor. The badges
  and names are drawn into the map pictures (`hud_text` would lie under the hi-res images).
- Side panel (F2 / pad R1): logo, LIFE / MAGIC (hearts / pots) / HORNS / CRYSTALS, the 3 x 3 rooms around
  the hero (only rooms of the same map), then the WORLD or the labyrinth's map with the room framed.
- **Teleport**: with MAP TELEPORT on, the hero playing on the overworld and a destination under the cursor in
  the single-room zoom, confirm asks and confirm again goes (back or an arrow = no). Destinations: a visited
  town (and `$94`, "THE FIRST VILLAGE") or a visited room with a labyrinth badge. Arrival spot
  (`gaw_map_tp_spot`): 16 x 16 px free of name-table bits `$A0`, connected to the room's edge (rooms closed
  by a secret, `$57` / `$29` / `$89` in the ROM's layout: any free spot), nearest the middle, or below the
  doorway at an entrance.
- Explored rooms + layouts per save slot: hooks `gaw_map_saved` (`$742A`, DE = the slot address),
  `gaw_map_loaded` (`$15F9`, HL), `gaw_map_new_game` (`$2440`); file `<save>.gawmap` ("GWM1": per set a
  present byte, 512 explored bytes, then the kept layouts as room + 160 bytes).
- **Save-slot preview**: while a slot menu is open (`gaw_menu` at `$7744` within the last 2 frames, `$C0A1` = 3,
  not the play state, the person = the save man), the panel shows the highlighted slot from battery RAM:
  "SLOT n" + name, its stats, the room it continues in and that slot's explored world; empty = "SLOT n /
  EMPTY".

## Tests

- Lockstep: rand1-3 and `sh Tools/sms/gaw_suite.sh <dir> [frames]` = 20 scenarios (each labyrinth start room +
  10 overworld rooms, entered through the continue path, then random input): "differ 0" everywhere, every byte
  compared.
- Scripted start: `300:B 500:B 700:B 900:B` = NEW GAME, name "A" = `1100:D 1120:D 1140:D 1160:L 1180:D 1220:B`,
  intro = button 2 at 1800 / 1950 / 2100; playing from ~2250 in room `$95` (the start graveyard). Jump to a
  room: pokes `C0C0` / `C0C1` = the room, `C037` = the labyrinth, `C01D=06`. Save man: pokes `C0A7=00`,
  `C01D=16`, then B (YES), B (file). Title LOAD DATA: `700:D 760:B`, then B.
- SWORD WIDTH test: in room `$A5` pin the hero (`C311=70`, `C313=88`) and one enemy (`C611` / `C613`) every
  frame around one swing, clear slots 17-31, and read "damage dealt" (`GAW_LOG`, `GAW_SET=1:dealt=2`). The
  hit band across the swing is 21 px originally, 29 with +4, 37 with +8, in all four directions.
- INFINITE MAGIC test: pokes `C0DF=07` (the heal spell) + `C318=08` at 2500, buttons 1 / 2 at 2600-2900: the
  spell costs 24 magic (kept with the option).
- Hook tests: horn pickups by poke (type `08` / `09` into `$C600` / `$C630` at the hero's Y / X); damage with
  random attacking input in room `$A5`; death with `damage_received` 10.
- Teleport test: `GAW_TP_TEST=<frame>:<room, hex>` (works from any overworld room, visited or not); all 20
  destinations arrive on a free spot and can walk. Menu flow: `SMS_TEST_KEYS` with `--window 3 --hidden`
  (no `--frames`: that is headless, no keys).
- CRYSTAL RETURN test: room `$1D4`, `$C037 = 1`, clear `$C600-$C77F`, poke `C600=0F`, then pin the object
  (`C611` / `C613`) on the hero.
- KNOCKBACK test: room `$A5` with random input, INFINITE LIFE; `GAW_LOG` prints `hit at x,y`. After any
  change here check that `$C311` or `$C313` is always a multiple of 8.
- Test env: `GAW_LOG=1` (`[gaw] <frame> horns / damage / death`), `GAW_MAP_LOG=1`, `GAW_SET=<frame>:<key>=<v>,...`
  (keys horns, dealt, received, keep, width = 0..2, life, magic, knock, tp, cret, reveal, panel), `GAW_MAP_PPM=<file>` + `GAW_MAP_FRAME=n` (the overview of
  the hero's map), `GAW_HUD_OPEN=<frame>`, `GAW_HUD_PAGE`, `GAW_HUD_KEYS` (L / R / U / D / A = confirm / X / Y on the MAP page). Window shots:
  `SMS_WINDOW_SHOT` + `SMS_WINDOW_SHOT_GFRAME` (with the menu open the game pauses: use `SMS_WINDOW_SHOT_FRAME`).

## Golden Axe Warrior Plus (our ROM patch)

`Patches/sms/GoldenAxeWarrior/golden_axe_warrior_plus.asm`, built by `python -I Tools/sms/gaw_build_patch.py`
(512 KB, `.bps` / `.ips` in `dist/`). Code in bank 16 (offset 0 = "GOLDEN AXE WARRIOR PLUS"), the hooks and stubs
in bank 1 `$7B33-$7FEF` (the `$00` padding before the header). PC build `Games/sms/golden-axe-warrior-plus`: only
the map's and MAP TELEPORT's hooks (the ROM does the other options); `gaw_qol.c` knows the ROM and its overlay
drops those rows.

- **Settings** (0 = the original), in the saved block and not used by the game: `$C0F9` MONEY, `$C0FA` DAMAGE
  OUT, `$C0FB` DAMAGE IN (indexes into X1, X2, X4, X6, X8, X10, (X25, X50, X100,) X0, X0.5), `$C0FC` flags (bit 0
  INFINITE LIFE, 1 INFINITE MAGIC, 2 NO KNOCKBACK, 3 FREE SHOPS, 4 KEEP MONEY ON DEATH, 5 CRYSTAL RETURN, bits
  6-7 TELEPORT), `$C0FD` SWORD WIDTH (bits 0-1: 0 / 4 / 8 px) with AUTO TORCH (bit 4) and RUST FREE (bit 5), `$C0FE` WALK SPEED, `$C0FF` GAME. Work bytes: `$C0C7` the
  MONEY X0.5 half, `$C0C8` CRYSTAL RETURN's wait. Visited places: `$C0C9-$C0CB` (bit 0 the first village, 1-9
  the towns, 10-19 labyrinths 1-10). Free: `$C0CC-$C0CD`. Title value: battery RAM `$9F00-$9F06` =
  `$C0F9-$C0FF` + check byte `$9F07` (sum xor `$A5`). The game does use `$C0C4-$C0C5` (16-bit: the overworld
  room of the labyrinth you are in, where death continues) and `$C0C6` (an item's use counter, `$3055`): settings
  stored there were overwritten and broke the continue room. New Game (`$2463`) takes it; a loaded save (`$1601`) with GAME 0 takes it too. NORMAL: all zero, the
  pause screen is the game's own. Saves of the original game load, and ours load in it.
- **Option hooks** (the PC build's sites, `Hook_*` in bank 1): damage `$277B`; horns `$28F0` / `$295C` (X0.5
  carries the half; damage X0.5 rounds up); magic `$30CE` / `$4FCA` / `$4FEB`; knockback `$386A`; death `$262E`;
  prices `$61D6`, `$74AB`, `$6876`, `$7A78`, `$7AA3`; paying `$61E8`, `$2F8D`, `$6514`, `$686A`, bank 2 `$A3FA`;
  the hit test's box `$23AF-$23B7` (rewritten in `Hook_Box`: SWORD WIDTH); crystal `$2AA8` and the walking loop's
  `$2502` (`Hook_Tick`: hearts full, the return 60 frames after the pickup).
- **WALK SPEED:** a step is 8 pixels. The hero's update sets it up at `$32EA-$32FE`: a row by terrain (`$C041`,
  17 bytes) of `$33DB` (`$3441` when `$C0EE`): frames (4-12), then 4 bytes per direction (Y, X velocity, 8.8).
  `$33C8` copies the direction's 4 bytes to +`$14`; the object update (`$26E5`) adds them while +4 counts down and
  clears the fractions at 0. Hook at `$32F7` (`Hook_Walk`, bank 1): X2 / X4 halve / quarter the frames (rounded
  up) and point `$C069` at our velocities for that count (`WalkTab`: up and left round down, down and right up),
  so a step is still 8 pixels and the hero stays on the grid doors need. X4 is about 2.5 times as fast (the
  rounding).
- **Title picture** (`$14C3`): "(C) PLUS 2026" in name-table shadow row 23, columns 21-30, under "(C) SEGA
  1991": 8 tiles at 256+`$C0` = VRAM `$3800`, name table rows 0-3, which the title never shows (scroll 32). The
  title uses every ordinary tile in one phase or another (the silhouette's cape animation has `$1A0`-`$1A7`, the
  logo `$10C`-`$168`). In the line's own lettering
  (the (C) is the game's tile `$F2`, all 8 rows: `7C C6 BA A2 A2 BA C6 7C`, so it touches the line above; the letters
  and digits leave pixel row 0 empty), BG color 8 (black on the silhouette, yellow once the picture has its colors).
- **Light and rust** (ROM): the torch is item 3 (`$C0DF`; owned = `$C0E0` + item, so `$C0E3`), its routine `$2FD2`:
  in a dark room (`$C072` = 1: a labyrinth room whose low byte is in the list bank 5 `$BF68`) with `$C0AD` = 0 it sets
  `$C0AD` = 1, plays `$A9` and fades the colors in (`$BDBE`, 40 frames); entering a room clears `$C0AD`
  (`$2260`) and `$BE78` sets `$C072`. Rust = `$C0BF` (set by touch at `$5000`; read only for the hero's picture
  `$2C9A` and the status bar `$1E01`; cleared by Magic Oil = item 2 `$2FBE`, owned `$C0E2`, and `$6310` / `$6447`).
  AUTO TORCH (`Hook_Tick`): option on, `$C072`, no `$C0AD`, `$C0E3` owned, hero object `$C300` = 2: `call $2FD2` (bank
  of slot 2 kept). RUST FREE: `$C0BF` = 0 every frame. Tested by poke (room `$154`, `$C0E3`, `$C0BF`): on = lit and
  clean, off = dark and rusty.
- **Title menu** (`$1509-$1570` replaced, state 0): NEW GAME / LOAD DATA / OPTIONS; the box `$0877`, the shadow
  copy `$0914` / `$20F5`, fades `$0B53` / `$0AA4` (the fade changes BC). The choice goes to `$C0A0` (0 new, 1
  load), which the load code reads. The BG palette is black there: the window's colors are the sprite palette
  (`$1DEB`), needed again before a fade in.
- **OPTIONS pages** (bank 16, title and pause): MULTIPLIERS (GAME on the title only, MONEY, DAMAGE OUT / IN),
  TRAVEL (WALK SPEED, TELEPORT), HELPERS (AUTO TORCH, SWORD WIDTH, CRYSTAL RETURN), CHEATS (INFINITE LIFE / MAGIC,
  NO KNOCKBACK, FREE SHOPS, KEEP MONEY ON DEATH, RUST FREE), SOUND TEST (title only, below), OTHER (SET DEFAULTS, below it the line VERSION; the page scheme of `options-spec.md`). Up / down move, left / right / button 2 change, on - PAGE -
  they turn, PAUSE asks SET DEFAULTS, button 1 returns. On the title another row than GAME also sets PLUS.
  Drawn in the shadow and copied with `$229C` (rows 0-22; `$20F5` copies only rows 0-19). Font: A = `$D0`, 0 =
  `$F0`, "." = `$EB`; "?" (`$ED`) is in the title's font only.
- **SOUND TEST** (`PageS`, raw page 4 of `PAGES` = 6, before OTHER; the title's OPTIONS only: the PAGE row skips it when `State` <> 0 and the footer
  counts 5 pages there): SONG 01-15 (requests `$81-$8F`), EFFECT 01-31 (`$90-$AE`; the priority table `$8AD5` in bank 6 has 52 entries,
  `$81-$B4`) and STOP. The rows are ordinary records with the mask byte `SND_MARK` (`$FE`): `RowGet / RowSet` treat it as a whole byte (values 0..count-1 shown
  as "01"...), left / right pick the number, button 2 plays (`@play` in `OptLoop`: the request goes to `Sound` `$DE08`; it never sets GAME = PLUS).
  STOP (no address) = `StopAll`, the game's own `$83EF`: `$DE05-$DF8F` (requests and the seven channel slots) cleared and the PSG channels off.
  The numbers and `SndUsed` live at `$DF90-$DF92` (the stack page below the stack, above the driver's area), zero each time the
  title's OPTIONS opens; when a test sound was started, leaving stops all and requests `$81`, the title's music (`$14D5`).
  Tested in the PC build: song 2 plays (music slots `$80 / $90`), an effect slot runs, STOP clears every slot, the music is back after
  leaving, GAME stays NORMAL.
- **MAP** (`MapScreen`): the first pause box entry. A 15 x 15 grid, a room a tile: the world by terrain with the
  towns and the entrances of labyrinths that have a room seen (yellow with the crystal); each such labyrinth with
  its doors and entrance. Data from the user's ROM at build time (`gaw_build_patch.py` `map_inc`: terrain per
  overworld room from its layout and area colors; labyrinth membership and doors as `gaw_map.c` finds them).
  **Seen rooms:** a bit a room, battery RAM `$9500-$953F` for the game being played (marked in the walking loop,
  `Explore`, when the room changes; `$C0CC-$C0CD` = the last one), copied to and from each slot's tail
  (`$87C0 + $400 n`, mark `M` before it) at the save (`$743B`) and load hooks; new game and a save without the
  mark start blank. The screen borrows video tiles `$A0-$B7` (kept in battery RAM `$9C00-$9EFF`), colors from the
  sprite palette; `$9540` = the labyrinths seen. The game's own battery RAM also covers `$9000-$949F`.
- **TELEPORT** (TRAVEL page; `TpScreen`, `TpGo`, `Visit`): a pause box entry, only with VISITED / ALL and
  on the overworld (area `$C040` = 0). A full screen of TOWNS (the first village and the nine towns) and one of
  LABYRINTHS. The jump is made from the pause screen: the font tiles are restored (`$6384`), the music is
  resumed, the room entered as through a house's exit, and the pause loop's return dropped so state 2 does not
  set "walking" again. Towns arrive on the PC build's spots; labyrinths 8 px right of its spot, straight under
  the doorway (walking up goes in). A town counts as visited in the walking loop, a labyrinth when inside it
  (`$C037`); tracked with GAME = NORMAL too.
- **Pause** (PLUS): the pause screen is main state 2 (`$00F4`: load the font to tiles `$D0-$FF` `$638D`, print
  "- PAUSE -" `$0812`, show `$229C`, wait for Pause `$010B`, restore `$6384`). Pause itself: NMI sets `$C01C` =
  `$14`, the frame interrupt makes it a button in `$C022 / $C023`. The name table has a shadow at `$D600` (64 bytes
  a row; the box = rows 20-22). Hooks: `$00F7` (the box with its entries) and `$010B` (the loop; a direction
  moves the sword `$EE`, button 1 or Pause leaves; button 2 on TELEPORT / OPTIONS opens their screens: the screen's
  shadow is
  kept in battery RAM `$9600-$9BFF` meanwhile and the sprites are off, `$DD40` = `$D0`). MAP does nothing yet.
- **Tested** (2026-12-14, PC build): pages on the title and in play by screenshot; settings kept across restarts;
  save, LOAD DATA (settings come back; a save without any under a NORMAL and a PLUS title). By pokes: MONEY all
  values, DAMAGE OUT all (sword hit on a pinned enemy) and IN X0 / X10, INFINITE LIFE / MAGIC, NO KNOCKBACK, FREE
  SHOPS (the inn with 0 horns), KEEP MONEY ON DEATH, SWORD WIDTH (21 / 29 / 37 px), CRYSTAL RETURN, WALK SPEED
  distances and the 8 px grid. Lockstep on the `gaw_suite.sh` routes (a copy with this slug), everything on and
  everything off: no misses / stack warnings. Not tried by playing: entrances and doors at X2 / X4, a real shop purchase other than the
  inn, a real boss's crystal.
- TELEPORT test: after New Game poke `C0FF=01` and `C0FC=80` (ALL; `40` = VISITED), Pause, right, button 2;
  a page turn leaves the cursor on - PAGE -.
- Scripted tests: the hero is on the map only in state `$C01D` = `$0C`; button 2 swings; swing a few hundred
  frames after a room poke (enemies are spawning until then).

## Plans

- MAP in the ROM could gain a full-size view of a room, as Golvellius Plus has (not asked for).

- Played by the user (fine, 2026-12-11), before INFINITE LIFE / MAGIC and the MAP zoom were added.
- Ideas not built: continent names (Firewood, Nendoria, Altorulia: their borders are not in the data).
