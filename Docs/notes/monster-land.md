# Wonder Boy in Monster Land

ROM facts, the PC build's options, tests and plans. Code: `Common/sms/MonsterLand/` (`ml_qol.c` options + hooks, `ml_cont.c` CONTINUE; the headers
repeat the ROM facts they use). Game folder `Games/sms/wonder-boy-monster-land`.

## ROM and recompiling

- No-Intro "Wonder Boy in Monster Land (USA, Europe)", CRC32 `8CBEF0C1`, 256 KB. Code: banks 0 and 1 (fixed), 10 (sound driver, slot 2's usual bank); the
  rest is data.
- 542 functions, 0 dispatch misses, 100 % static. `$00E7` jumps to entry A of the table at HL (`hl_table`); five tables need their length
  (`[jump_tables]`): `$0806` what each of the 59 kinds of objects does, `$022C` the steps of the game, `$45C0` the ways out of the castle's areas, `$103E`
  the hero's states, `$34EC` the people (the words behind it are addresses of data).
- A screen address (`$7880`, pushed at `$1ABC`) is read as a possible return address: three functions of garbage (`$7880`, `$932A`, `$2229`) that never run.
- The sound command `$B9` (stop the effect) pushes one address three times and jumps into a routine that takes two of them away (`$8EAD`). The game never sends it; the
  recompiled code would leave the last step out.
- **Region**: tested at `$0184` (port `$3F`; `$C0C8` = 1 sold outside Japan). On a Japanese console the title is "Super Wonder Boy - Monster World", all texts
  are Japanese and a Mark III logo comes first. `region = "export"` in `game.toml`.
- **FM**: `$01A7` looks for the unit on every console (`$DE00` = 1), so it plays FM wherever one is plugged in.
- No battery, no passwords, no continue: Game Over is the title screen.

## The program

- Main loop `$00D9`: waits until the interrupt has shown the picture (`$C096`), then jumps by `$C090` through the table `$00F1`: 0 start again (also the Reset
  button), 1 play, 2 logo, 3 title (`$0563`; after 384 pictures the demo), 4 demo (input from `$D300`), 5 new game (`$0E34`: `$0E46` loads the pictures all areas share).
- Play (`$01D4`): step `$C091`, 0 = in the open, else through the table `$022C`:

| Step | What | Step | What |
| --- | --- | --- | --- |
| 1 | he goes through a door (`$2242`) | 9 | the hearts fill up (`$390B`) |
| 2 | a boss' room (`$237C`) | 10 | he dies (`$54BF`) |
| 3 | shop, tavern, fortune teller (`$28B7`) | 11 | hospital (`$31D6`) |
| 4 | ROUND CLEAR (`$35B9`) | 12 | somebody talks to him (`$33E0`) |
| 5 | an area is loaded (`$3F2C`) | 13 | GAME OVER (`$3695`) |
| 6 | the other half of an area (`$372E`) | 14 | a sign with a text (`$57C2`) |
| 7 | a tall area scrolls down (`$1B2F`) | 15 | the last boss changes (`$7C20`) |
| 8 | the STATUS screen (`$4D8B`; Pause) | 16 | the ending (`$7C70`) |

- Objects of 64 bytes: the hero `$C400`, magic `$C440` / `$C480`, 22 more from `$C4C0` (platforms first, enemies from `$C680`); in a room (step 1-3 ...) 11 from
  `$CA40`, the boss or the cursor first. +0 kind, +1 state, +3 set up, +6 / +7 y, +9 / +`$0A` / +`$0B` x (the last byte 0 = on the screen), +`$37` hit
  points, +`$3F` strength.

## RAM

| Address | What |
| --- | --- |
| `$C088` / `$C099` | high score / score, 3 BCD bytes |
| `$C094` / `$C095` | round 1-12 / area 1-`$43` |
| `$C0B9` | gold, 2 BCD bytes. A first digit 9 is taken for "less than nothing": 9000 and more turns into 0 |
| `$C0BC` / `$C0BD` | life, 4 a heart / hearts (10 most) |
| `$C106` | the first column on the screen (8 pixels each; in tall areas the first row of blocks); `$C10F` / `$C110` its limits, `$C114` the goal |
| `$C118` | how one leaves this area (0-9, table `$43BD`); 9 = a tall area (`$C092` = 1) |
| `$C199` / `$C19B` | hourglass: quarter 0-3 / steps left in it (768); the fourth costs a heart (`$39FA`) |
| `$C19F` / `$C1A0` / `$C1A1` / `$C1A2` | boots 0-4, armor 0-5, shield 0-4, sword 0-4, in the order of the STATUS screen's names |
| `$C1A3`, `$C1A5`, `$C1A7` | gauntlet (hits twice as hard), helmet (halves a hit), wing boots; the byte behind each = uses left (10, 5, 15) |
| `$C1AB` / `$C1C0` | revival potion / the mantle (nothing hurts; `$C1C1` = time left) |
| `$C1BE`, `$C1BF`, `$C201` | ocarina, the round's key, letter |
| `$C1EC` | the special thing: 1 scroll, 2 charm, 3 emblem, 4 ruby (the last boss gets weaker), 5 bell (shows the way in the castle) |
| `$C254` | 1 = he has no sword yet |
| `$CF00`-`$CF7F` | magic, pairs of kind (1 bomb, 2 tornado, 3 fire ball, 4 thunder flash) and count; the first pair that is not 0 is used |
| `$D000` | the area's blocks |

## One place each (for hooks)

- Life: `$3891` adds A (signed), the only place. A hit: `$0C83` (A = - damage; `$0D9C` works it out from the enemy's strength, armor `$0DF2`, shield `$0DF8`), fire and
  water `$17F2`, hourglass `$3A3F`.
- Your hit: `$0C37` takes C off iy+`$37` (`$0D79`: sword + 1, the sword of legend 8, doubled by the gauntlet), bosses too.
- Gold: `$0A5F` adds entry C of the table `$9A2E` (bank 6; 9980 = 20 less). Prices: compared at `$3045` (shop), `$2CEB` / `$2E1D` (tavern), `$3294`
  (hospital); paid at `$3056`, `$2DAF` / `$2E35`, `$338E`.
- Used up: magic `$4AB0`, gauntlet `$0D91`, helmet `$0DC8`, wing boots `$187F`, potion `$38DA`.
- Every 37th look at the STATUS screen gives 45 gold (`$C21B`, `$4DAB`).
- Sound (bank 10): `$96CC` everything off, `$DE04` / `$DE05` = play this (`$81`-`$90` songs, `$91`-`$B8` effects), `$DDFF` = the area's song. Tracks of 32 bytes, bit 7 of the
  first byte = playing, the second byte = the output: music from `$DE4D` (PSG) or `$DE0D` (FM), effects `$DECD`, `$DEED`, `$DF0D`.

## Areas

66 records, their addresses at `$41A2` by area; bank 11 for the areas 1-`$13` (rounds 1-6), 12 for `$14`-`$25` (7-11), 9 for `$27`-`$43` (the castle). `$3FFA` reads one:

- hero y, x; blocks (word); first column, least, most, goal; way out (`$C118`), text; then lists, each with its count first:
- **doors** (two lists: high and low ones), 5 bytes: type, number, column, how often it opens, 2 x the block row (0 = the round's locked door). Low 4 bits of the type: 1, 6-9
  shops and taverns, 2 boss (number = which), 3 hospital, 4 somebody to talk to, 5 = on to the next area; `$FF` = the round's end, needs the key.
- **things** (enemies), 4 bytes: kind, y, x (word); **platforms**, 4 bytes: y, x (word), way it moves; **hidden things**, 3 bytes: what, column, how often;
  graphics, 7 bytes; then the tile set and two palettes.
- **Blocks** (16 x 16 pixels): packed (`$06F3`: n + a byte = n times, `$80` + n = n bytes as they are, 0 = end), 11 a column; tall areas: 16 a row. A block =
  4 name table words in bank 13: `$88A3` + 8 n below `$14`, else from the tile set's table (`$416A` + 4 x set, `$FF60` + 8 n). Bits of the attribute: `$20` solid, `$40` door,
  `$80` ladder.
- Area `$13` has a few blocks whose tiles nobody loads: one sees parts of the ROUND CLEAR picture there, in the original, too.

## Options

Pages CONTINUE (only with its option), MULTIPLIERS, HELPERS, CHEATS, DISPLAY, SOUND; `ml_qol.ini`.

- **MULTIPLIERS**: GOLD (what one finds; 8999 at most), DAMAGE DEALT, DAMAGE RECEIVED.
- **CONTINUE** (HELPERS): each time an area begins the RAM `$C080`-`$DDFF` is kept, one copy a round (the newest), in `<save>.mlcont`. After Game Over he starts again
  there with full hearts; the title screen offers "1 NEW GAME   2 CONTINUE" in its own letters (the newest); the page lists the rounds and starts any of them.
  The way in is the game's own: state 5 loads the shared pictures, then the kept RAM replaces the new game's (`$0E3D`), then step 5 loads the area.
- **CHEATS**: INFINITE LIFE, INFINITE TIME (hourglass), INFINITE MAGIC, INFINITE ITEMS (gauntlet, helmet, wing boots, potion), FREE SHOPS.
- **LANGUAGE** (DISPLAY): JAPANESE = the runner answers the region test like a Japanese console, from the next start on.
- **SOUND CHIP**: FM = the unit is plugged in before the game looks for it; switched while playing: everything off, `$DE00`, the last song again (`chip_switch`).

## Tests

- `sh Tools/sms/ml_suite.sh <outdir>`: 50 scenarios from `ml_scenario.py` (every area and its ways out, ladders, lifts, every door, everything bought, the people with
  every special thing, all bosses, every enemy, round ends, pick-ups, magic, STATUS, Game Over, demo, the last fight and the ending, sounds), about 22 s, "differ 0"
  everywhere, also with FM and in Japanese (`ML_QOL_INI`); 96 % of the functions run, the rest are sound commands no song uses.
- CONTINUE: the area after it against the same area entered normally (video memory, RAM), from 48 moments (shop, boss, STATUS, demo, dying, ending ...).
  Test env: `ML_CONT_LOG`, `ML_CONT_GO=<frame>:<round>`.
- Options: `Tools/sms/option_check.sh` (test inis `ml_a`, `ml_b`). Test env: `ML_LOG` (every changed number), `ML_HUD_OPEN` / `_PAGE`, `ML_SET=<frame>:fm=1`, `ML_QOL_INI`.

## Plans

- MAP page and side panel, as for Wonder Boy III and Ys.
