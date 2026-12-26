# Miracle Warriors

ROM facts, the PC build's options, the map / side panel, tests and plans. Code:
`Common/sms/MiracleWarriors/` (`mw_qol.c` options + hooks, `mw_auto.c` AUTO BATTLE, `mw_map.c` map, side panel,
slot preview; the headers repeat the ROM facts they use). Game folder `Games/sms/miracle-warriors`.

## ROM and recompiling

- No-Intro "Miracle Warriors - Seal of The Dark Lord (USA, Europe, Brazil)", CRC32 `0E333B6E`, 256 KB;
  header size code `$40` (256 KB), checksum `$D135`. Free space: bank 1 `$7EA9-$7FEF` (327 B of `$FF`, the
  same spot Golvellius Plus uses), bank 0 only 43 B at `$003B`.
- 0 dispatch misses, 100 % static. 13 `[jump_tables]` found with `Tools/sms/find_ptr_tables.py "<ROM>"`: it
  finds the GetPtr helper at `$0010` (`add a,a ; ld e,a ; ld d,0 ; add hl,de ; ld a,(hl) ; inc hl ; ld
  h,(hl) ; ld l,a ; ret`) and every `ld hl,TBL ; call $0010 ; jp (hl)` site (1-based tables are shifted).
- Recompiler fixes found through MW (`engine.md`): `inc sp ; inc sp` = a pop (divide routine `$249F`), and
  the sound driver's `$8F60` command loop (`ld hl,$9066 ; push hl ; sub $F0 ; jp c,$90D9 ; ... jp (hl)`: the
  `$90D9` path ends in `ret` / `jp $947D` / `jp $8EEA`, all resuming at `$9066`).
- One bogus entry `rst_28` (a mid-instruction vector, never run).

## RAM and ROM facts

- **Main state** `$C481 & $7F`, table `$00BA`: 0 `$7169`, 1 `$6CEA` title, 2 `$5DED`, 3 `$2D4A` game, 4
  `$1AFD`, 5 `$6ED6` CONTINUE. Title: Left / Right moves START / CONTINUE (`$C457`), button 2 confirms;
  CONTINUE sets state 5 (only at `$6D85`). CONTINUE screen "SELECT PLEASE." NO. 1-5: cursor `$C30A` (0 at
  `$6F02`, Up / Down wrap at `$6F21..$6F35`), button 1 or 2 = load `$6F5C` (empty slot -> state 2). New Game
  `$02AE`.
- **Menus**: one generic routine `$40E5` (definition pointer in `$C166`; 7 bytes copied to `$C170..`, cursor
  `$C178`, count `$C179`, loop `$412F`, `$C160-$C17F` zeroed on close at `$4177`). Main menu (`$D3F8`) HEAL
  `$12` / STATUS `$11` / ITEMS `$10` / QUIT `$13` / FEATHER `$1F`; QUIT (`$D3A0`) `$1C` / `$2D`; SAVE slots
  (`$D3D8`) `$27` NO SAVE, `$28-$2C` SAVE 1-5. The choice = code | `$80` in `$C468` (`$A8-$AC` -> `$31B9 +
  $2D n`). Battle menu: `$87` ATTACK (then `$8C-$8F` = the member), `$88` RETREAT, `$89` TALK (needs `$C140`
  bit 6), `$8A`, `$8B`.
- **Party**: 4 members, block `$C500 + $40 n`: +0 alive (0 = dead, `$0414` clears it at HP 0; bit 6 = asleep), +1 level
  (max 15; 0 = not in the party, the blocks are zero until a companion joins, `$2632`), +2 level's attack
  (table `$2694`: 3 at level 1, 16 at 10, 32 at 15), +4 level's defense % (`$26C8`: 2 .. 50),
  +6 EXP bar, +8 bar limit (128 / 256 / 384 ...), +A HP, +C max HP (8 + 8 per level), +10 weapon's attack (1 / 3 / 6 /
  10 for the four kinds; id +30, blows left +12), +16 shield % (10 / 20; id +31, +18), +1C armor % (10 / 20; id +32,
  +1E). A blow wears the weapon by 1, an enemy hit the armor or the shield; at 0 it is gone. Hero name RAM `$C464`
  (4 tiles; `$C460` = accent marks above); companions = ROM strings `$2600` / `$2617` / `$262E` (GUY, MEDI,
  TREO). Status bars: EXP name table `$7C0A + $80 n`, HP `$7C4A + $80 n`.
- **Experience** = the level bar, per hit: each member that lands a hit (`$45B9` / `$4621` / `$4689` / `$46F1`,
  from the battle code `$1144` / `$1366`) gets table `$4769[level * 16 + enemy class $C14C]` (`$4759`) added
  (`$495D`); at the limit the level rises AT ONCE, mid-battle (`$4971` / `$49A5` / `$49D9` / `$4A0D`: level,
  stats, new limit; the rest stays in the bar; max HP grows, HP is NOT refilled). Level 15 = no gain
  (`$45BC`). The gain is 8 - level + class, 0 to 10: the lower the attacker's level, the more he learns.
- **A battle round** (`$0B14`): ATTACK asks for ONE character: `$C475` = his attack (`$0C-$0F`), `$C476` = the enemy's answer
  (`$0DA8`): a hit on the same character, or with a chance a flame spell on everybody (`$C141` bit 7, `$C151` of 128) or a
  sleep spell on everybody (bit 6, `$C150`). Who acts first is a roll (`$0322`: the party 3 times in 4). 1 blow in 16 misses, 1
  enemy hit in 8.
- **No enemy is weak against a character** (checked against `$1432`, 80,000 blows): the damage is weapon + level's attack less the
  enemy's defense, the same sum for all four, so the strongest is the best against everything. Two exceptions: GUY does eight
  times as much to the Skeleton (`$1186`), and one blow in four of MEDI has the weapon twice (`$11B7`, "CRUSHING ATTACK").
- **Money and points** (16-bit, each add = `add hl,bc`, cap `$494E`, digits `$4AF4` / `$4B23` into the panel
  buffer `$C48C`): `$C430` guilders (stored in tens, cap 60000; add `$4A41`, sub `$4A4F`), `$C432` herbs (cap 50, the
  bag row; HEAL `$30AA` takes one for 20 HP), `$C434` fangs (cap 60000; add `$4A81`; the shop `$59D0` turns fangs into 5
  guilders each), `$C436` character points ("C": + for evil monsters, - for killing friendly NPCs and some
  bosses; below zero some towns / NPCs refuse you; cap 64000, a new game starts at 32000 = "+0", shown with
  a sign; add `$4AA1` / sub `$4AAF`; NPC code at `$0F73..` compares with 32000).
- **Enemy record** `$C140..$C157` (from bank 7 `$82D8 + 32 id`): `$C140` bit 7 = the battle COSTS character
  points, bit 6 = TALK possible; `$C142` HP; `$C144` defense %; `$C145` retreat difficulty (0..127; bosses
  127); `$C146` attack; `$C148` character points; `$C14A` guilders; `$C14C` class; `$C14D` fangs (8-bit); `$C14E` != 0 ->
  `call $0660` (an item / event after the battle). `$C15D` = the monster's number, name = text `$65` + number.
- **Who costs character points** (`$C140` bit 7), met at random: White Monk (`$00`, 5000), Traveller (`$09`, 500), Merchant (`$32`,
  100): these three can be talked to, and retreat always works with them; Sea Dragon (`$0B`, 100), Noguda (`$0C`, 1000), Heash
  (`$19`, 100), Senpi (`$54`, 100), Hanj (`$57`, 200). Placed: Senpi `$15 / $52 / $53` (500, the armors), Hanj `$2D / $55 / $56`
  (1000, the shields), Rokhod, Sehod, Ohod (`$20-$22`, 1000, the keys), TREO (`$58`, 2000; a menu of his own, `$0B5C`).
- **TALK** (`$0F5C`) ends the battle and never costs points. White Monk: points >= 0 one time in two everybody's HP to
  the full (24 of 48 tried), else a hint; below 0 he hits everybody once. Traveller, Merchant: a hint, below 0 they beg.
  Black Monk (`$01`, + 200 points when killed): points >= 0 he hits everybody, below 0 one time in four he takes 5000 guilders.
- **Battle won** (`$0388..`): `$039A ld bc,($C14D) ; ld b,0 ; $03A0 call $4A81 ; $03A3 ld bc,($C14A) ;
  $03A7 call $4A41 ; ld bc,($C148) ; bit 7 of $C140 ; $03B3 call z,$4AA1 ; call nz,$4AAF`. Victory text
  `$4DC0` "THY FOE HAD n FANGS, n GUILDERS." with `call $4E78` (5 digits into `$C305..`); the line = digits +
  "0 GUILDERS." (`$4EE3`), the box is 15 characters wide. Shop price line `$4E33` / `$4EFB`.
- **Encounters**: after every step (`$C44A`) `$08F4` rolls `$243A` (`(seed * 5 + $3211)` + R): overworld
  (mode 1) battle below `$18`, other modes below `$20` with table `$8050[$C449]` (towns: none); zone = bank 7
  `$8000[cell type]`, 16 monster ids at `$8068 + 16 zone` (`$63` = none). `$C412` set = monsters of class < 3
  don't attack; `$C3FF` != 0 = no encounters. Battles placed on the map start at `$0962`. Battle loop `$02E4`
  (`$CD80` = 4 while it runs; `$C474` = 2 won).
- **Damage**: dealt = `$1432` (`(HL + DE) * (100 - $C144) / 100 * (256 + rand & 15) / 256`, 8 callers) ->
  `jp $4878` (enemy HP `$C142`); enemy hits on member n = `$152B / $15EA / $16A1 / $1758` (`$C146` less +4, +16 and +1C
  percent, the same roll) -> `$45FD / $4665 / $46CD / $4735` (HP +`$0A`).
- **Retreat** `$0C96`: away when (rand & `$7F`) >= `$C145`, away = `$0F52` (no reward); else message `$28`
  "THOU ART SURROUNDED!" and the enemy attacks all four (`$0EFE`). No battle forbids it.
- **Movement**: one map cell per step; the frame interrupt counts `$C44B` 0..15 (`$00E7`); the move handlers
  (map mode `$C440` via table `$2C28`: 1 overworld `$2E24` -> `$2F29`, 2 towns `$4F14` -> `$5007`, 3 caverns
  `$65D3` -> `$682B`) start with `ld a,($C44B) ; or a ; ret nz` = one step every 16 frames. Pad `$C484` (low
  nibble = directions), `$C485` bit 5 = button 2; `$C422` / `$C423` = the first-person panorama scroll.
- **Text**: not ASCII: letters A = `$01`, digits `$46-$4F`; messages: pointer table bank 4 `$870C` (`$62`
  new line, `$63` end).
- **Sound** (bank 15 driver, the same Sega slot scheme as PS): boot `$3D00` detects the FM unit via port
  `$F2` -> `$DD00` (1 = FM; FM / PSG record tables `$8BED` / `$8B53`); update `$89AF` (from the IRQ `$013B`),
  stop all `$9294`, requests `$DD03` -> `$DD02` via the priority table `$8B2C` (songs `$81-$88`, priority
  `$80`; `>= $A8` = stop all; processed at `$8AC6`). 32-byte slots `$DD0E + $20 n`: +0 bit 7 playing (`$C0`
  rhythm), +1 output (PSG `$80 / $A0 / $C0 / $E0`, FM `$10 + n`); music `$DD0E..$DD8E` = FM 0-4, `$DDAE`
  rhythm, effects `$DDCE / $DDEE / $DE0E`.
- **Pause**: MW ignores it (NMI handler = `retn`).

### Maps (bank 2 byte arrays)

- Overworld (`$C440` = 1) `$8000`, 98 x 76 (playable x 2..95, y 2..73; up / down = -/+98), party `$C441`
  (16-bit cell index), cell under it `$C443`, tile table `$7340`. Cell types: 1-6 water (where one can go:
  `$2F87`: 0 never, 1, 3 and 4 with `$C405` = 1, the rough 2, 5 and 6 only with `$C406` = 1, too), 7 = the start castle (94, 13), 11-19 = the 9 towns (handlers `$3565..$35DF`), 59 = a cavern
  entrance (needs item `$C5C0` + a menu choice, `$3A87` -> `$3AC6`), 32+ land; handlers = table
  `$3C37[type]` (`$3362`), run only when button 2 is pressed while standing on it (`$20A8`).
- Towns (mode 2): 9 maps of 364 bytes = 18 x 20 (inside x 2..17, y 2..17) from `$9D1C`, map `$C44D`, party
  `$C444`, tiles `$7480`, walls < 3. Caverns (mode 3): 9 floors in the same format right after (`$A9E8 + 364
  n`), map `$C44F`, party `$C447`, tiles `$757C`, walls < 2.
- The game's map window = name table rows 0-9, columns 21-30 (5 x 5 cells of 2 x 2 tiles, entry = 256 +
  table byte, buffer `$DC00`); in caverns: own cell only, 3 x 3 with `$C401`, 5 x 5 with `$C402` (`$6600 /
  $6699 / $674A`).
- Map tiles: bank 3 `$8000` / `$9270` / `$AAAB` -> VRAM `$2000` by `$3F60` (PS-style 4-plane RLE); palette =
  the first 16 of `$3E8B` (overworld, towns) / `$3E6B` (caverns).
- Names (matched against the user's own map pictures, not in the game's data): towns 1-9 = Garia, Oruk,
  Doris, Torif, Kadia, Menos, Minos, Tegea, Eratia; caverns 1-9 = Julus, Rokhod, Sehod, Ohod, Iphis,
  Silvius, Gelkis F1 / F2 / F3. Town names occur only in NPC dialogue (bank 4 / 5 text).

### Saves

5 slots: RAM `$C400-$C8FF` -> battery RAM `$100 + $500 (n - 1)`, used = "OK" `$4B4F` at `$20 + 2 (n - 1)`
(32 KB `.sav`). Saved from the menu QUIT -> SAVE -> SAVE n (button 2 confirms, button 1 back); loaded from
the title CONTINUE (`$6F77 / $6FB2 / ...` -> `$6F8C`).

## Options (menu pages MAP, MULTIPLIERS (with ENCOUNTERS), TRAVEL, HELPERS (RETREAT), CHEATS, DISPLAY, SOUND; the scheme of `options-spec.md`)

Settings: `mw_qol.ini` in the game folder or `$MW_QOL_INI`. Every default = the original game.

| Option | ini key | How |
| --- | --- | --- |
| WALK SPEED 1X / 2X / 4X | `walk_speed` (1 / 2 / 4) | `mw_step_gate` on the 5-byte gate of the three move handlers (`$2F29`, `$5007`, `$682B`, resume +5): step when `$C44B & 7` / `& 3` = 0, else result 2 **plus `g_z80.sp += 2`** (it stands for the RET) |
| ENCOUNTERS 0..200 % (steps of 10) | `encounter_percent` | `mw_enc_world` / `mw_enc_other` at the `cp $18` / `cp $20` (`$090D` / `$0928`): the compare redone with the scaled limit |
| AUTO BATTLE OFF / EVEN / BEST | `auto_battle` (0 / 1 / 2) | `mw_auto.c`: `mw_battle_menu` answers the battle menu (`$0B3A`), `mw_battle_member` (`$0B59`) goes on with a character's attack, `mw_battle_text` (`$0D45`) shows the warnings in place of the spell text, `mw_menu_pad` (`$4132`) and `mw_pause` (`$0066`) take PAUSE. Rules: "AUTO BATTLE" below |
| RETREAT ORIGINAL / ALWAYS WORKS | `retreat_always` | `mw_retreat` at `$0C96` (A = 0) |
| FAST FORWARD | `fast_forward` | engine turbo speed |
| UNLIMITED GUILDERS / FANGS (CHEATS) | `unlimited_guilders`, `unlimited_fangs` | price checks `ld hl,(stat) ; or a ; sbc hl,de`: `mw_price_*` at `$20C2` / `$20D0` (carry clear). Payments `call $4969` in `$4A4F` / `$4A8F`: `mw_pay_*` at `$4A52` / `$4A92` skip it. `mw_exchange_fangs` at `$59E6`: the fang dealer pays guilders and keeps the fangs. Not yet tried in a shop (no scripted route into one) |
| SIDE PANEL, MAP REVEAL (DISPLAY) | `side_panel`, `map_reveal` | `mw_map.c` (below) |
| EXP x0..x100 | `exp_multiplier` | `mw_exp_bar` at the four `call $495D` (`$45CA $4632 $469A $4702`: BC = gain, HL = bar) |
| GUILDERS, FANGS, CHARACTER POINTS x0..x100 | `guilders_multiplier`, `fangs_multiplier`, `char_points_multiplier` | `mw_guilders` / `mw_fangs` / `mw_points` at `$03A7` / `$03A0` / `$03B3` scale BC (point gains only; losses unchanged), clamped so the 16-bit add cannot wrap past its cap. The `$C14E` item is not multiplied |
| (victory text) | | `mw_msg_fangs` / `mw_msg_guilders` at `$4DF6` / `$4E12` scale HL the same way (not clamped by the current total, as the original also shows the full reward); `mw_msg_guilders_end` at `$4E19` (resume `$4E21`): with a ten-thousands digit (`$C305` != 0, only with a multiplier) the line is copied without the '.' so it fits |
| DAMAGE DEALT / RECEIVED x0..x10 | `damage_dealt`, `damage_received` | `mw_dmg_dealt` `$145A`, `mw_dmg_recv` `$1570 $162F $16E6 $179D` (HL scaled) |
| SOUND CHIP PSG / FM | `fm_sound` | the unit attached before the boot; live: `mw_snd_update` (bank 15 `$89AF`): attach / detach, `$DD00`, `out ($F2)` (the driver writes `$F2` only at boot / after its PCM samples), `call $9294`, the last song into `$DD02` |
| MUSIC / SOUND EFFECTS 0..100 % | `music_volume`, `sfx_volume` | the effect slots' outputs get the effect gain, all others the music gain (host mixing only) |

Levels and guilders keep the original maximums (15; 600000 in the panel). The level tables have 16 rows
(`$268B` attack add, `$26BF` defense %, `$26D9` EXP limit, `$26A5` max HP, `$4769` gain); the purse `$C430`
counts tens of guilders (cap 60000).

## AUTO BATTLE (both games, 2026-12-24)

PAUSE in a battle starts it, also from the character, spell and item menus (every battle starts by hand, as in Phantasy
Star Plus); button 1 or 2 takes over: the menu is back in the next round. The rules, decision for decision the same in
`mw_auto.c` and in the Plus ROM (`AutoDecide`):

- **EVEN**: the lowest level that wins the fight alone (his least damage against its HP, the enemy's hardest hit every round)
  and still learns from this enemy; the same level: the shorter EXP bar. Nobody can: as BEST.
- **BEST**: the hardest hitter (MEDI's average with the crushing attack; GUY at the Skeleton).
- Nobody attacks whom the enemy's next hit could kill. DAMAGE OUT / IN and INFINITE LIFE count.
- White Monk, Traveller, Merchant: TALK; with the points below 0 RETREAT.
- A warning, then the menu: before another enemy that costs points, and when the next hit could kill the one who would have
  to attack (or anybody, if the enemy has an attack on everybody). PAUSE again goes on: the points for the whole battle,
  the danger until the player takes over. The texts go to `$DB00` (text number 0) and are shown by way of SPELL (`$8B` ->
  `$0D42`, "WHAT GOOD WILL A SPELL DO NOW?").

## Map and side panel (`mw_map.c`)

- MAP page first (full screen inside): Left / Right or X / Y = maps seen; confirm or R2 = 2.5x zoom on the
  party (arrows move, back / L2 / confirm = whole map). Side panel (F2 / pad R1) = the current map, the party box
  and the WORLD overview. MAP REVEAL = explored / whole map.
- **EXPLORED can reach 100 %** (checked 2026-12-26 with a flood fill and the 5 x 5 window): with both water items every cell of the world can be entered, and in every town
  and cavern all 256 cells come into the window (each is one connected part). Until 2026-12-26 the number was rounded up: 100 % with up to 67 cells of the world missing.
- Explored = cells whose name-table entries match the map data (blank 256 allowed in the dark). Kept per
  save slot: hooks `mw_map_saved` (the five save routines `$31D3 / $3200 / $322D / $325A / $3287`),
  `mw_map_loaded` (`$6F8C`), `mw_map_new_game` (`$02AE`); file `<save>.mwmap` ("MWM1", 6 sets of 13928 bits).
- Party box: per member the EXP bar (+6 of +8) and HP bar (+A of +C) as numbers, name, "EXP MAX" at the top level (15),
  HP red at <= 1/4 or DEAD.
- **Save-slot preview**: while a slot choice is open (CONTINUE's "SELECT PLEASE." or the in-game SAVE menu:
  all six entries + count 6), the panel shows the highlighted slot from battery RAM: "SLOT n" + guilders
  (x10) / FANGS / C (character points - 32000, signed), the party box, the map it was saved on with that
  slot's explored set (none for a slot saved before the map existed: fog + marker) and the WORLD overview;
  empty = "SLOT n / EMPTY". Not played by the user yet.

## Tests

- Lockstep: skip the stack bytes too (`sh Tools/lockstep.sh miracle-warriors <dir> 30000
  Tools/test_input/rand1.txt - 60 DFC0-DFFF`; they hold the IRQ-pushed PC): `rand1-3` final SAME.
- Scripted starts: `rand1` lines < 2770 reach the overworld (name entry done); walking without battles in
  `rand1` 5820-7770; `rand1` wins one battle at ~21500 (record: character points 5, guilders 10, fangs 1).
  Town 1 = poke `C441=65 C442=08 C443=20` at 6500, Down at 6520, B at 6560. CONTINUE: `450:R 500:B`, then Up /
  Down. In the game A opens the menu; 3 x D + B = QUIT, B = SAVE.
- AUTO BATTLE: `sh Tools/sms/mw_auto_test.sh` (the ROM's decisions against `mw_auto.c` on 1.2 million random battles, the
  estimates against the game's own damage routines) and `python -I Tools/sms/mw_battles.py <dir>` (16 battles played in the PC
  build, Plus and Plus interpreted; also the way to start any battle: stand on the Skeleton's cell type, `$C443`, and poke
  another record over `$C140` three frames later).
- The game draws no random number while a menu waits: pressing at another frame changes nothing in a run with
  `SMS_FIXED_R=1`. To try a chance often, poke the seed `$C455 / $C456`.
- Every sound in both chips: poke `DD03=81..AF` every 400 frames (`--poke-file`).
- Test env: `MW_LOG=1` (`[mw] <frame> fangs / encounter / damage / retreat ...`), `MW_SND_LOG=1|2`,
  `MW_FM_SWITCH=<frame>:<0|1>,...`, `MW_RAM_DUMP=<file>` + `MW_RAM_EVERY=n` (appends the 8 KB of RAM every n
  frames: diff bytes that change with an event), `MW_TEST_CALL=<frame>:<hex>` (runs a game routine from the
  overworld step hook; only routines that need no insn hooks), `MW_HUD_OPEN`, `MW_HUD_PAGE`, `MW_HUD_KEYS`,
  `MW_MAP_LOG`, `MW_MAP_DEBUG`, `MW_MAP_PPM` + `MW_MAP_FRAME`.

## Miracle Warriors Plus (our ROM patch)

`Patches/sms/MiracleWarriors/miracle_warriors_plus.asm`, built by `python -I Tools/sms/mw_build_patch.py`
(512 KB, `.bps` / `.ips` committed in `dist/`), PC build `Games/sms/miracle-warriors-plus`. Code in bank 16,
stubs in bank 1 `$7EA9-$7FEF` (nearly full), bank 0 `$003B-$0065` and `$2451-$248A` (decimal routines nothing calls;
25 bytes left); bank 16 offset 0 holds the marker
"MIRACLE WARRIORS PLUS" (`mw_qol.c` `plus_rom`: the overlay then keeps only fast forward, side panel, map
reveal and sound).

- **Pause:** NMI `$0066` -> `$0041` (only notes the press and the frame; the reset code that was at `$0068` is
  reached through `$003B`). `$0135` counts frames and watches buttons 1 and 2 (AUTO BATTLE). The menu opens from the walking loops (`$2E35` overworld,
  `$4F18` town, `$65E4` cavern); a press older than 30 frames (made in a menu or battle) is dropped.
- **Menu:** window rows 0-6, columns 21-30 (name table copy at `$D400` by the game's `$3D2D`; sprites under
  it are moved off). STATS / OPTIONS are full screens of name table only (the walking screen's font, window
  tiles and palette), put back with `$3D39`. Button 2 chooses, button 1 goes back, PAUSE leaves.
- **Title:** PAUSE (`$6D26`) opens OPTIONS (font loaded with `$28D4`); "PAUSE: OPTIONS" is written at `$6D1F`
  in the title's own letters (below). The values go to battery RAM `$1A00` (the settings from EXPERIENCE on, the check byte,
  then AUTO BATTLE: v0.7.1's block, with 0 there, stays good) and are copied into the game by New Game (`$02AE`).
- **Sound around it:** OPTIONS on the title is silent: `Silence` mutes the chips and "stop all" (`$DD03` = `$A8`)
  ends the title music as the screen loads. Coming out, the title is drawn again as usual, which starts its music
  and its 24-second clock (`$C482` = `$05A0`) together, so music and attract loop stay in step (resuming the music
  would not: the clock starts over). The in-game Pause menu keeps the music and stalls only about a frame. No sound
  going into or out of OPTIONS / STATS: only moving and choosing inside our screens (and opening the Pause menu)
  blips. "Choose" uses the cursor sound `$2A06`: `$2A0C` is a battle effect (noise).
- **Backdrop:** the title sets VDP register 7 to 0, which is pale yellow (`$2F`) in the game's palette; the title's
  OPTIONS sets it to 2 (black, as in play) before loading that palette, or the blank screen flashes.
  Both changes wait for the vertical blank (`WaitBlank` polls the line counter, so it works with interrupts
  off), or a bar of the old palette flashes; our screens switch the display on there too, else a page appears
  in pieces.
- **OPTIONS pages** (the scheme of `options-spec.md`, `PageTable`): MULTIPLIERS (EXPERIENCE, GUILDERS, FANGS, DAMAGE OUT,
  DAMAGE IN, CHARACTER POINTS, BATTLES; GAME first on the title: 8 rows, so `PAGE_ROW` = 20), TRAVEL (WALK SPEED, TELEPORT), HELPERS
  (AUTO BATTLE, RUN AWAY), CHEATS (INFINITE LIFE, FREE SHOPS, FREE FANGS), SOUND TEST (title only, below), OTHER (SET DEFAULTS; below it the line VERSION, `options-spec.md`). No FIXES page yet (no row).
- **SOUND TEST** (`PageSnd`, raw page 4 of `PAGES` = 6, before OTHER; on the title's OPTIONS only: `OptTurn` skips it when
  `OptPtr` is not `TitleOpts`, and the footer counts 5 pages in game): rows SONG 01-08 (requests `$81-$88`), EFFECT 01-31
  (`$89-$A7`) and STOP (`$A8`, stop all). The rows have no setting byte: their option ids `OPT_SONG / OPT_EFFECT / OPT_STOP`
  (`$FD / $FE / $FC`) send `OptChange` to `SoundRow` and `OptValueA` draws the number; the numbers live in `SndSong / SndEff`
  (`$DEC0 / $DEC1`, not saved). Left / Right pick the number, button 2 writes the request to `$DD03` (the driver runs
  during OPTIONS: the screen is entered with interrupts on). Leaving OPTIONS sends `$A8` and waits two frames, so a test song
  does not run into the title (which then restarts its own music). Tested by driving the title (RAM: slots playing after
  button 2, all zero after STOP, the title music back after leaving); the in-game skip of the page only by reading the code.
- **GAME (NORMAL / PLUS):** `$C4FD`, the first row of the title's OPTIONS only
  (`Page1T`; the title is told apart from Pause by `OptPtr` = `TitleOpts`). Another row changed there sets PLUS;
  SET DEFAULTS (the OTHER page, button 2; PAUSE too) keeps GAME. NORMAL = New Game gets all zeros
  (`TitleToGame`) and `PauseCheck` ignores Pause. A loaded save (`$6FA4`, `LoadedH`): all 17 bytes 0 = the
  title's, else it keeps them and is PLUS.
- **TELEPORT** (TRAVEL page, OFF / SEEN / ALL; a third Pause menu entry on the overworld, never in a town or cavern): a list of
  the start castle, the nine towns and the cavern entrance (SEEN = those the party has stood on, marked every frame by
  `MarkVisited` into `OPT_VIS0 / 1`: castle bit 0, towns 1-9, cavern bit 10). The choice puts the party on the place's
  overworld cell (`$C441` = y * 98 + x, `$C443` = its cell type, read off the map: each place occurs once) and sets the
  walking loop's "moved" flag `$C44A`, so it redraws the map; button 2 there enters the place as the game does. The value is
  SEEN, not VISITED: the value column is 6 letters wide. Test: poke `C4FD=01` (PLUS), `C4FC=02` (TELEPORT ALL) on the overworld, PAUSE,
  Down x 2, button 2, Down, button 2: `$C441` = `$08C7`, a further button 2 enters town 1.
- **Title tag:** row 19 "PAUSE: OPTIONS" (from column 9) in the letters and colors of START / CONTINUE, row 22
  "(C)PLUS 2026" (from column 11) in the copyright lines' letters, in gold; 18 tiles, 4 planes each
  (`TitleGlyphs`). Free tiles there: `$1B4-$1BF` and `$1F0-$1F7` (= name-table rows 24-27, not shown; the game
  clears them with the next screen).
- **Settings:** one byte each at `$C4EF-$C4FF` (0 = original; inside the saved block, never written by the
  game, so original saves load with the original values; `$C4E8-$C4EE` are free too). Order: AUTO BATTLE (added in front, so
  the others keep their bytes and older Plus saves load), EXPERIENCE, GUILDERS, FANGS, DAMAGE OUT,
  DAMAGE IN, CHARACTER POINTS, WALK SPEED, BATTLES, RUN AWAY, INFINITE LIFE, FREE SHOPS, FREE FANGS, TELEPORT, GAME, then two bytes of
  visited places (17 bytes, `OPT_BYTES`; SET DEFAULTS zeroes the settings before GAME only). The
  hook sites are the PC build's (table above).
- **Work RAM:** `$DE40-$DED9` (`$DE2E-$DFAF` is unused in six 30,000-frame runs of both games; the boot code clears it).
- **Tested** (2026-12): STATS / OPTIONS on the overworld, a town and the cavern loop; title OPTIONS into a new
  game; EXP / guilders / X0.5 / walk speed / infinite life; save + CONTINUE, an original save loaded;
  lockstep `rand1-3` (40,000 frames, with and without Pause presses) final SAME: skip `DFA0-DFFF`, not `DFC0-` as
  for the original (our menus call deeper, and the dead stack bytes below differ for long stretches). Not
  tried: a shop (FREE SHOPS / FANGS), RUN AWAY, CHARACTER POINTS, a real cavern.
- Scripted town: poke `C443=0B` on the overworld, then button 2. Without `SMS_FIXED_R=1` two builds take
  different random paths.

## Plans

- **"Miracle Warriors Plus"** (below): built with STATS and OPTIONS. Left: an in-ROM world / cavern map (MAP
  in the Pause menu); older saves will start with a blank map.
- Battle helpers were dropped once (user, 2026-11: an auto attack on the top entries would level only the first
  character) and came back as AUTO BATTLE (2026-12-24) when the ROM showed how to choose.
