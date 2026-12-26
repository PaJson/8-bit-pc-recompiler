# Ultima IV - Quest of the Avatar

ROM facts, the PC build's options and menu pages, tests and plans. Code: `Common/sms/UltimaIV/`
(`u4_qol.c` options + hooks, `u4_map.c` MAP page, side panel and what is kept per save slot, `u4_notes.c` NOTEBOOK page, `u4_book.c`
SPELLS, MOONGATES and VIRTUES pages, `u4_auto.c` AUTO BATTLE; the headers repeat the ROM facts they use). Game folder
`Games/sms/ultima-iv`.

## ROM and recompiling

- No-Intro "Ultima IV - Quest of the Avatar (Europe, Brazil) (En)", CRC32 `B52D60C8`, 512 KB. Code is in banks 0 and 1
  (fixed), 2 (world, places, commands, shops), 3 (title, battles, shrines, the end) and 31 (sound driver); all other
  banks are data. Slot 1 is mapped to other banks only to fetch graphics or the world map, never for code.
- 1679 functions, 0 dispatch misses, 100 % static. `game.toml`'s lists come from `Tools/sms/u4_tables.py "<ROM>"`
  (`--list`: where each table is used): `rst $18` / `jp $0018` tables, key tables for `$334A` ((key bits, address) ...
  `$FF`), task starts (`ld de,X ; call $0B33`), game states (`$0D55`: bank, address), the shops (`$9741`), what
  "Search" finds (`$8C07` / `$8C76`: place, x, y, address), the music commands (`$8350`, bank 31).
- `[mapper] slot2_bank = 2`: the fixed banks call into slot 2 and rely on bank 2 being there.
- Three things no other game of ours does; the recompiler learned them for this one (`engine.md` "Routines that
  change their caller's stack", "Text behind a CALL"):
  - `call $5510 ; db "text",0`: 101 texts stand in the code (also through the stub `$7F74`).
  - **Tasks**: 10 records of 48 bytes at `$C300` (IX), run once a frame by `$0AE5` / `$0B01`: +0 id, +1 delay, +2 / +3
    the address to go on at, +4 bank. `call $0B19` pauses until the next frame (the address behind the CALL is kept; `$0B16`:
    A frames). A routine that pauses in the middle first calls `$0AA5` / `$0AB5` / `$0AC5` / `$0AD5`, which move its own
    return address into the task (+`$24` / `$26` / `$28` / `$2A`), and ends with `jp $0AAE` / `$0ABE` / `$0ACE` / `$0ADE`.
  - `call $07CE` maps bank A and leaves the old bank on the stack; `jp $07DE` maps it again and returns.
- The main loop `$0CD2` starts with `ld sp,$DFF0`, and seven places jump to it from deep inside (every change of place):
  each leaves ~400 bytes of C stack behind; the runner drops them beyond 256 KB (`sms_sp_reset`).
- **Check for code nobody reaches**: the shops and "Search" finds (6 KB) were missing although no run had reported a
  miss, because no test had been there. Comparing the translated addresses with the code banks showed them. Do this for
  every new game before testing by playing.

## RAM

| Address | What |
| --- | --- |
| `$C600` | game state; bit 7 = its tasks run. 1-8 title screens, 9 sound test, `$11` world, `$12` place, `$13` dungeon |
| `$C99F` | 0 world, 1 place, 2 dungeon |
| `$C9A0` | place: 0 world, 1 / 2 Lord British's castle (ground floor / upper floor, by the ladders), 3 Lycaeum, 4 Empath Abbey, 5 Serpent's Hold, 6 Moonglow, 7 Britain, 8 Jhelom, 9 Yew, 10 Minoc, 11 Trinsic, 12 Skara Brae, 13 Magincia, 14 Paws, 15 Buccaneer's Den, 16 Vesper, 17 Cove, `$12`-`$19` dungeons Deceit, Despise, Destard, Wrong, Covetous, Shame, Hythloth, the Abyss |
| `$C953` / `$C954` | the party's square; `$C970` dungeon floor (0-7); `$C985` / `$C986` its square in the loaded window; `$C96D` / `$C96E` the world square kept while in a place |
| `$C751` + 29 n | hero n: HP, max HP, EXP (words), STR, DEX, INT, MP, level, weapon, armour, name (13), sex, class, status (`G` `P` `S` `D`) |
| `$C957` | party size; `$C97F` the hero whose turn it is |
| `$C8FD` | moves (4 bytes); `$C906` food fraction, `$C907` food, `$C909` gold (words) |
| `$C90B`-`$C912` | the virtues Honesty, Compassion, Valor, Justice, Sacrifice, Honor, Spirituality, Humility: 1-99, 0 = that eighth is reached |
| `$C913` | torches, gems, keys, sextants; `$C917` armour (8), `$C91F` weapons (16), `$C92F` reagents (8), `$C937` mixtures (26) |
| `$C959` | transport (`$1F` on foot, `$18` the balloon); `$C95B` torch time; `$C961` ship hull |
| `$C95E` / `$C960` | counters of the left / right moon; bits 7-5 = the phase, also in `$C95D` / `$C95F` |
| `$C98C` | the moongate's picture (`$43` = open), `$C98D` / `$C98E` its square |
| `$C976` / `$C977` | the spell that lasts (`$4A` Jinx, `$4E` Negate, `$50` Protect, `$51` Quickness), its rounds (10 at first) |
| `$C500`-`$C544` | what people have told, one flag each ("Topics" below); `$C580`-`$C59F` the answers of the talk going on |
| `$C651` + 8 n | world: 4 monsters (tile, x, y, tile), from `$C6E9` 13 chests; places: 32 people (+7 = the person's number) |
| `$C002` | 1 = FM unit found; `$C0B8` the song playing; `$DD58` bit 7 = the driver plays FM |

## One place each (for hooks)

- `$0CD5`: the main loop, once per game frame with nothing on the stack: game routines can be called from there.
- EXP is added by `$4205` (kills: `$3A08`), HP by `$4221`, gold by `$4412`; paid by `$4423`, prices checked by `$4439`.
- Virtues go up by `$4255`, down by `$426F` (C = virtue, A = amount).
- New monsters on the world map: bank 2 `$BB17`, 1 in 16 a turn, stronger after 10,000 and 20,000 moves (`$BBD7`); in
  dungeons `$6CB9`.
- Walking has no delay value: the world loop (bank 2 `$ACB1`-`$ACDA`) reads the held pad each time round, and a square
  takes 10 frames because the redraw (`$129D`) needs that long. Faster walking = more CPU time per frame.

## Battles

Bank 3, game state `$14`; `$C99F` = 3 outside, 5 a dungeon room; `$C97D` the tile of the enemies' leader.

- The field is 11 x 11: `$D800` the ground, `$D900` what is seen (creatures, `$7E` = out of sight), offset `(y * 11 + x) * 2`. Heroes on it:
  `$C8B9` + 5 n (x, y, tile, 0 = gone, .., the enemy aimed at last). Enemies: `$C839` + 8 n (16: x, y, .., +4 HP, +5 tile, 0 = none).
- Round `$9D37`, hero `$C97F`; his prompt reads the pad at `$9D8E` (table `$A2F5`: 4 directions, button 1 = pass, button 2 = the menu
  `$A073`, picked at `$A09E`); his turn ends at `$9DA0`, the enemies' turn is `$A493`, the battle ends at `$9DBF`.
- Attack `$A0D8`: `$7E06` lets the player choose an enemy (ix+`$20` / `$21` his square, ix+8 his number). Range by weapon (`$A292`): 0 = the 8
  squares around (`$A2A2`), the halberd only the ring two squares away (`$A2B3`); the others fly that many steps of 4 pixels
  (direction `$2BFE`), over heroes, until an enemy (`$38BD`) or something high is in the way. A dagger thrown is lost, oil is used up.
  A blow hits always with DEX 40, else by chance; damage 0 to (weapon `$AC34` + STR).
- Squares one can walk on: 39 tiles at `$3EC8` (missiles also pass the 8 at `$3989`); slow 5, 6, 7 (`$3EEF`); harmful 3 swamp, `$44`-`$47`
  fields, `$4C` lava.
- **Virtues**: harmless (`$430A`) = tiles below `$80` (people) and `$8A $90 $94 $98 $B4 $CC`. Evil enemies: victory +0 / 1 Valor
  (`$9F64`), a hero who leaves unhurt -2 Valor and Sacrifice (`$A41A`), nobody left on the field -2 Valor. Harmless ones: killing them
  changes nothing, one that flees +1 Compassion and Justice (`$AB9A`), the party off the field +2 each (`$9F21`). A hero killed
  +1 Sacrifice (`$A86B`).

## Virtues, every change

`$C90B` + n = Honesty, Compassion, Valor, Justice, Sacrifice, Honor, Spirituality, Humility (1-99; 0 = that eighth is reached). Besides battles
(above):

| What | Change | Where |
| --- | --- | --- |
| A chest taken in a town or castle | -1 Honesty, Justice, Honor | `$5B48` |
| Reagents: the full price or more | +2 Honesty, Justice, Honor | bank 2 `$A354` |
| Reagents: too little | - (missing gold / 3, at most 4) Honesty, Justice, Honor | bank 2 `$A334` |
| Gold for a beggar (once in 16 moves) | +2 Compassion | `$7093` |
| Attack chosen against somebody harmless, people or beasts (a guard, Lord British: all guards turn hostile) | -5 Compassion, Justice, Honor | bank 2 `$85EE` |
| Blood for a healer (100 HP) / refused | +5 / -5 Sacrifice | bank 2 `$A434` / `$A455` |
| A quest item or a stone found by Search | +5 Honor | bank 2 `$8BE3`, `$921F` |
| The seer asked (once in 100 moves) | +3 Spirituality | bank 2 `$AAE1` |
| Meditation: right / wrong mantra | +3 per cycle / -3 Spirituality | bank 3 `$AFB9` / `$AF86` |
| A person's question answered humbly (once in 16 moves) / with pride | +10 / -5 Humility | `$70DF` / `$70C6` |
| The skull used / destroyed at the Abyss | -5 / +10 all eight | `$67E8` / `$6804` |

At 99 a virtue's shrine gives the eighth (three cycles, the right mantra: 99 -> 0, bank 3 `$AF97`). After that a gain changes nothing and
a loss takes the eighth away ("Thou hast lost an Eighth!", 99 again).

## Spells and moongates

- **Casting** `$5BF1`-`$5D25`. The list shows what the place offers (26 bytes each, pointers `$5D72` by `$C99F`: world and places `$5D80`,
  dungeons `$5D9A`, battles `$5DB4`) and what is mixed. Magic points `$5DE1`, routines `$5DFB`, names `$7BB8`. Some offered spells
  fail: Dispell outdoors, Up and Down in the Abyss, Blink and Gate on a ship or in the balloon. Each class has its own most magic
  points (a mage 2 x INT, a fighter and a shepherd none).
- **Spells that move the party**: Blink (`$5E5F`), outdoors only and not where x and y are both `$C0` or more (the Abyss' isle): as far as the 32 x 32 squares in memory go, then back to
  the first one it can stand on. Up / Down (`$6283` / `$62B1`): 32 tries for a random cell of the next floor, the first empty one (value 0) is
  taken, so they also lead into closed parts. In towns nothing of the kind works.
- **Damage** (`$63F0`-`$6409`): Magic Msl rnd(64) or 16, Fireball rnd(128) or 24, Iceball rnd(224) or 32 ("or" = bits), Kill 232. Heal 75-99.
  Light +200 steps of torch. Tremmor: enemies below 192 HP, half of them die, a quarter keep 23 HP. Undead: half of them get 23 HP, and
  below 24 an enemy flees (bank 3 `$A687`).
- **Mixing** (bank 2 `$87BD`): the player picks the reagents and the number; each mixture takes one of each, a wrong one is lost, 99 is the most.
  Recipes: bank 2 `$88F3`, 26 bytes, bit 7 sulfur ash, ginseng, garlic, spider silk, blood moss, black pearl, nightshade, bit 0 mandrake.
  The printed book keeps those of Gate and Resurrect secret: Mentorian (Cove) and Nigel (the Lycaeum) tell them.
- **Moongates**: the left moon's phase says where a gate is (`$7CA3`, 8 x (x, y)), the right one's (three times as fast) where it leads (bank 2
  `$AD28`); both full (phase 4) = the Shrine of Spirituality. A phase has 32 steps, a step takes about 26 frames; the gate opens in the steps
  0-5, works in 6-25, closes in 26-31 (`$1536`). The moons' pictures: bank `$13` `$AFAF`, a growing moon is lit on its left side.

## ROM data

- **World** (256 x 256, the computer original's, every town, dungeon and shrine at the same square), **places** (32 x
  32), **dungeon floors** (8 x 16 x 16, seen from above), **tiles** (12 x 12 pixels, the original's numbers): formats
  in the header of `u4_map.c`.
- **Sight**: `$C98F` = 0 (in the balloon) = everything. World (`$190D`, `$16DB`): eight rays of 5 squares, from every open square of a ray two more,
  45 degrees to its sides, for what is left of the five; stopped by tiles 6, 8, `$49`, `$7E`, `$7F`. Dungeons (`$27E7`): the same rays, stopped by picture 0
  and 12-15 (door, room, secret door, wall); no torch (`$C95B` = 0) = nothing; the light is a table at bank 15 `$8000`. Towns (`$1931`): everything
  connected with the party inside the 11 x 11 window, and its walls (stopped also by the doors `$3A` / `$3B` and `$70`, which is open from the square
  beside it); outside the town's edge is grass. The redraw `$129D` has it ready at `$15FA` (world, towns) and `$1311` (dungeons); only then does the
  picture belong to the party's square. `U4_MAP_CHECK=1` in the 70 scenarios: 166,100 redraws of towns and dungeons, none different from `p_look` / `d_look`.
- **Ways into a place**: a castle's gate (15, 30), a town's road (1, 15); Lord British's upper floor only by the ladders (3, 3) and (27, 3).
- **Dungeon rooms**: 2 x 2 cells `$D0` + n. The party never stands on them: from the doorway straight into the battle (`$6C07`), and afterwards beside
  the room on the side by which the first hero left (`$C9BA`; at the door, `$9E85`). Room n = word 1 + n of the dungeon's list (the Abyss: 16 for every two floors):
  4 switches (tile, square, two squares that become the tile), 16 enemies (tile, square), 4 x 8 squares of the heroes (going in downward, to the left, upward, to the
  right), then 11 x 11 tiles, packed (`$3D82`); a square = y * 16 + x. `$DF` on floor 8 = an altar room (Truth x < 3, Love x < 9, Courage); its four sides
  lead to floor 8 of other dungeons (bank 3 `$A037`, 5 bytes: x, y, the world's square, the place).
- **What can be reached**: every open cell of all 64 floors, but for a ring of corridors on the Abyss' floor 3. Two closed parts, on Despise's floor 8 and
  Shame's floor 1, only with Down and Up; the way down from the Abyss' floor 5 needs Dispell (a lightning field in a room). The Abyss' altars lead down like ladders.
- **People**: 16 places x 16: format in the header of `u4_notes.c`. Lord British and Hawkwind have their own code. Where they stand: 32 x 8 bytes in front of the
  place's tiles: tile, x, y, tile, x, y, how they move (0 = never, 1 = around, `$80` = to the party, `$FF` = attacks; bank 2 `$B77E`), number.
- **Topics**: behind the first 4 bytes of a person's record stand pairs (flag, what it opens) up to `$FF` (`$3578`). Flag `$81`-`$86` = name,
  look, job, health, first, second topic told in this talk, `$89` / `$8A` = the question answered with yes / no (`$6EE2`); below `$80` = a flag
  of `$C500` that another person has set. It opens `$85` / `$86`, the first / second topic, or sets a flag of `$C500`. So a topic is
  only offered after the right answers, here or elsewhere: Nigel names Resurrect's recipe once Shazom (Moonglow) has told of the spell
  (`$C516`).
- **Joining** (`$6F96`): the companion of class c is person 1 of town c + 4; the virtue c must be 40 or more (or its eighth reached) and the hero's
  level above the number of the party.
- **Save** (cartridge RAM 8 KB, 3 slots): `$C500` (256 bytes), `$C651` (876) and `$C1C0` (64) go to `$9000` / `$9500` / `$9A00`;
  `$8040` / `$8080` / `$80C0` = the lines of the load menu, `$8100` the last slot, `$8010` the text "UltimaIV Quest of the
  Avatar Version D" (without it everything is cleared). Also used: `$8200`-`$82FF`, `$8800`-`$8FFF`.

## Options and pages

Pages MAP, NOTEBOOK, SPELLS, MOONGATES, VIRTUES (only with its option), MULTIPLIERS, TRAVEL, HELPERS, CHEATS, DISPLAY, SOUND, SOUND TEST;
`u4_qol.ini`.

- **MAP** (`u4_map.c`): Britannia, every place and dungeon floor with the game's own tiles. Explored = what the game's
  11 x 11 view has shown (`$D900`, tile `$7E` = out of sight; `$80` = the dim ring around the torch's light, still seen), marked by the hook `u4_view` at the
  moment the view is ready. Names and letters (T C D S, not colors) of the known places are
  drawn into the pictures: the window lays those over the menu's text. The coordinates of the cursor in the
  game's notation (LAT I'H") appear once the party has a sextant.
- **EXPLORED** counts what can be seen at all (`find_can`: the rules of sight from every square the party can get to). 54 of the 81 maps have squares nobody
  can see (corners behind walls, rock, rooms). **At 100 % the whole map opens**, these too (user's idea: a bonus, and the proof that nothing was missed); before that
  they stay dark, and from 90 % on the page says how many squares are left. Britannia can be seen whole (from the balloon).
- **Check marks** (`complete`; the user wanted both, marks and count): a place with all its floors at 100 % (Lord British's castle has two, a dungeon eight) carries a check mark at its
  letter and behind its name, on the page, in the side panel and in the preview of a save slot (with that slot's squares). Beside the map of Britannia stands how many are COMPLETE (TOWNS n OF 12,
  CASTLES n OF 4, DUNGEONS n OF 8), and the title says how much of the place at the cursor is explored (`, 43%` / `, COMPLETE`), where there is room. MAP REVEAL changes none of it. Shrines have no
  map, so no mark. A dungeon can be complete without a mark: Hythloth, if the party only came in from the castle and never saw its entrance.
- **NOTEBOOK** (`u4_notes.c`): the people met, by place, and everything they have said, read from the player's ROM; a name
  only after it was asked for.
- Both are kept per save slot in `<save>.u4map` and follow saving, loading and a new party.
- **SPELLS** (`u4_book.c`): all 26 with the number mixed, `+` = more can be mixed now; inside, what the chosen one does, where it works, magic points,
  recipe and the party's reagents. The recipes of Gate and Resurrect are shown once their teller has told them (NOTEBOOK's flags) or
  the party has mixed the spell (bit 12 of the teller's flags, so it is kept with the save slot, too).
- **MOONGATES**: the eight phases in the game's own pictures, where a gate opens and where it leads, both marked NOW; the numbers are those the
  spell Gate asks for; coordinates with a sextant only, like on the MAP.
- **VIRTUES**: the eight numbers as bars, READY (99) and DONE (0, the eighth is reached), and what raises each. The original keeps them secret, so
  the page is listed only with VIRTUES PAGE on (DISPLAY, off by default; `hud_show_page`).
- **SIDE PANEL** (DISPLAY, F2 / pad R1; `u4_map_panel`): title (or `Images/sms/Ultima IV ... (logo)`), the party with level, HP (`!` below a
  quarter), experience and what the next level needs (100, 200, 400 .. 6400; "LEVEL UP!" = Lord British can raise it), torches / gems /
  keys, the map around the party (20 x 14 squares, a dungeon's whole floor), Britannia. In battles and shrines it keeps the last map.
  While a save slot is chosen ("Journey Onward", Camp - Save) it shows that slot: party, gold, food, moves, the place and the
  map explored with it (from the cartridge RAM and `<save>.u4map`), or EMPTY.
- **MULTIPLIERS**: EXPERIENCE (kills, `$3A08`), GOLD (chests, `$59F1`), DAMAGE DEALT (`$39B5`: blows, missiles, spells), DAMAGE RECEIVED
  (battles, bank 3 `$A845`). BATTLES: one turn in 16 fills every free one of the world's four monster places (`$BB17`), so a smaller
  chance alone changes little; HALF uses two places, two turns out of three, DOUBLE rolls twice: 0.9 / 1.7 / 3.2 battles in 100
  moves (24 walks of 60,000 frames).
- **WALK SPEED** X1 / X2 / X4: a step takes 6 frames, nearly all of it for drawing the field. While a direction is held the program gets
  1 / 3 more frames of processor time per frame (`glue_extra_cpu_time`), the text window does not wait before it scrolls
  (`$54E0`), and at X4 every second pause of the walking loop is skipped (`$ACBA`, `$AF88`, `$6A12`). Measured: X2 = 2.0 to 2.3 times, X4 =
  3.9 to 4.6 times the steps. **Never skip the general wait `$041C`**: the interrupt sends the picture's data only while the program is in it, and
  `$04A1` waits for that (a dungeon hung).
- **CHEATS**: INFINITE LIFE (`$467F`, every loss of HP), INFINITE MAGIC (`$6311`), FREE SHOPS (`$4439` / `$4423`; the weapon and armour shops
  take the gold themselves: bank 2 `$9941`, `$9C47`).
- **AUTO BATTLE** (HELPERS; `u4_auto.c`): OFF / FIGHT ALL / SPARE HARMLESS. PAUSE in a battle starts it (`$0066`; with the option on the
  game does not pause there), button 1 or 2 or PAUSE takes over. The hooks only answer the game's own questions (pad, menu,
  aim); the rules are in the header of `u4_auto.c`: the weakest enemy in reach, else a step towards the nearest one, around harmful
  squares, never off the field; SPARE HARMLESS walks away from creatures that are not evil. It stops with a text when the hero
  whose turn it is has less than a quarter of his HP, and when nobody can reach anybody.
- **SOUND CHIP**: the ROM has an FM version of all music although the game was only sold where no FM unit existed.
  Switched while playing (`chip_switch`). **SOUND TEST**: opens the game's hidden sound test (state 9; also reached by
  naming the hero SOUND) from the title screens.

## Tests

- `sh Tools/sms/u4_suite.sh <outdir>`: 70 scenarios from `u4_scenario.py` (the people of every town, the
  shops, Lord British and the seer, dungeons and their finds, battles, every spell in every place that offers it, mixing, moongates, the
  companions joining, items, riding, saving and loading, a full meditation at every shrine, the ending, the sound test, menus, title),
  about 55 s, "differ 0" everywhere, no byte skipped.
  With `U4_QOL_INI=<path>/Tools/sms/test_ini/u4_fm.ini` exported it runs with FM sound (equally exact).
- 90 % of the functions run (`Tools/coverage.py ultima-iv <outdir>/*/ls/coverage.txt --list` = the rest). **Look at what a
  scenario does** (pictures, `U4_NOTES_LOG=1`: who was heard) and not only at "differ 0": a first version never got into Lord British's
  castle (its gate is on the south side only) and never typed a mantra, another walked down the spell list too fast, so seven of the 26
  spells were never cast, and still every line said "differ 0". The towns hear 1532 of the people's 2243 texts (some topics need a "no" or
  another person first).
  They start on the title and write the party a saved game would load (`Run.party`). `u4_suite.sh compare <outdir> <old exe>
  [ini]`: the same scenarios with two builds; `Tools/sms/option_check.sh` knows the pages (test inis `u4_a`, `u4_b`).
- The map: `python -I Tools/sms/u4_map_test.py <outdir>` (10 s): works out from the ROM alone, with every way through the dungeons, what can be seen of each map, compares it
  with the program's count, then puts the party on all those squares: 81 of 81 maps must end at 100 %. Last the check marks: three save slots with maps written by the test.
- AUTO BATTLE: `sh Tools/sms/u4_auto_test.sh <outdir>`: 128 fights without a key (random enemies, weapons, party sizes): none
  may be lost or stuck, and every missile hits the enemy `u4_auto.c` says (its `flight()` follows `$2BFE` / `$A190` exactly).
- Test env: `U4_AUTO=1` (every battle starts by itself), `U4_AUTO_LOG`, `U4_LOG`, `U4_MAP_LOG`, `U4_NOTES_LOG`, `U4_HUD_OPEN` / `_PAGE`,
  `U4_MAP_KEYS`, `U4_NOTES_KEYS`, `U4_BOOK_KEYS` (SPELLS), `U4_MAP_WALK` (explored squares along a route), `U4_MAP_CHECK=1` (what can be seen of each map; our rules of sight against
  the game's at every redraw), `U4_MAP_DUMP=<file>` (the explored squares), `U4_SET=<frame>:fm=1`,
  `U4_QOL_INI`.

## Plans

- An Ultima IV Plus patch later (the ROM is nearly full: it needs 1 MB).
