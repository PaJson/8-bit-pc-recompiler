# Phantasy Star: HUD and options

Every option is a C hook (`[insn_hooks]` found by `Tools/sms/ps_find_hooks.py`) or a RAM / in-memory ROM
change in `Common/sms/PhantasyStar/`; the default is the original game. Settings: `ps_qol.ini` in the
folder the game runs from (`Games/sms/<slug>/`, or `$PS_QOL_INI`), written when the HUD closes (not with
`SMS_NO_SAVE`) in the menu's order (one option table: `options-spec.md`); keys and comments in `ps_qol.ini.sample`. RAM / ROM facts are in `phantasy-star.md`, maps in
`phantasy-star-maps.md`.

## Menu

- Pages (`hud_set_page_order`; the scheme of `options-spec.md`): MAP, FLY, ITEMS, MULTIPLIERS (EXP, MESETA, DAMAGE, ENCOUNTERS), TRAVEL
  (WALK SPEED, FLY LIST), HELPERS (RUN AWAY, HOVERCRAFT ON LAND, DIAGONAL WALKING, AUTO UNLOCK DOORS), CHEATS (FLY COST, UNLIMITED
  MESETA), FIXES (ORIGINAL BUG FIXES), DISPLAY, SOUND, then the engine's CONTROLS. The menu always opens with MAP highlighted. DISPLAY = SIDE PANEL, MAP SIDE WINDOW, FAST FORWARD,
  MAP REVEAL, MAP SECRETS.
- Keys and pad: `engine.md`. F2 / pad R1 toggle the side panel (`hud_toggle_panel()`, PS saves
  `side_panel` in the ini).
- FAST FORWARD (DISPLAY, ini `fast_forward` = 0.5 / 1 / 2 / 4, default 4): speed while TAB / pad R2 is
  held (engine `hud_set_turbo_speed`); pad L2 = always x0.5.
- Pad X / key C and Y / key V: quick vehicles on maps, auto attack in battles (below; engine
  `hud_extra_buttons()`, cleared while the menu is open).

## MULTIPLIERS page

- **EXP** x0..x100 (ini `exp_multiplier`): the reward `$C2D0` is scaled at battle setup (clamped to 16
  bits). `CalculateExp` returns on 16-bit overflow BEFORE the level check (`ret c`), so hook `ps_exp_add`
  (group "exp": `ld hl,(CurrentBattle_EXPReward) ; add hl,de`, resume at the store) adds with saturation at
  65535 and no carry: every character gets the full reward and its level check runs (at x1 too).
- **MESETA** x0..x100 (ini `meseta_multiplier`): reward `$C2DD` (16-bit). `$C2DF` is the chest ITEM, not
  part of the money. The money add clamps at 65535 itself (`LABEL_297A`).
- **UNLIMITED MESETA** (CHEATS, ini `unlimited_meseta`): every purchase and fee is `ld hl,($C4E0) ; or a ;
  sbc hl,de` (8 sites in all 17 builds: shops, healers, tolls, passport ...). Hook `ps_pay` (group "money",
  an `all8` pattern in `ps_find_hooks.py`) at each `sbc`: no subtraction, carry clear, so the check passes
  and the old amount is stored again. Test env `PS_PAY_LOG=1`; test with `ps_scenario.py --npc` runs and a
  poke of `$C4E0` to 0 (fees 280 / 400 / 1000 are paid in `--npc 104:130` / `130:156`).
- **AUTO UNLOCK DOORS** (ini `auto_unlock_doors`): a button facing a locked door opens it with the key in the
  inventory (DUNGNKEY `$2D` / MIRCLKEY `$3E`; magic doors MIRCLKEY only). Hook `ps_door` (group "doors") at
  the `cp $04` behind the cell in front (Rev A `$680D`), resume = `call open` with C = 3 / 4, as the key items.
  PS Plus has its own (`Patches/sms/PhantasyStar/RESEARCH.md`). Test env `PS_DOOR_LOG=1`.
- **DAMAGE DEALT / RECEIVED** x0, x1, x2, x4, x8 (ini `damage_dealt`, `damage_received`; the steps of PS
  Plus's DAMAGE OUT / IN): HP is lowered in
  exactly two places, both `add a,(ix+1)` with A = 256 - damage, ix = the target: LABEL_125E (Rev A `$1268`;
  party attacks LABEL_121D + party attack magic, e.g. `$1EC6`) and LABEL_15C2 (enemy attacks LABEL_1579 /
  15B2 + enemy magic LABEL_1443 / 1505). Hook `ps_damage` (group "damage") does the add with the scaled
  damage (same flags; 0 = HP unchanged, carry set) and resumes at the `jr c`.

## Level-up (always on, `ps_level.c`)

The original checks one level per character after a battle, so EXP above the next thresholds stays and the
church's "you need N" (threshold - EXP, 16 bits) wraps; and an EXP sum over 65535 returns before the check.
Now every level the EXP reaches is gained, each with its own "advanced a level" text, then at most one spell
text for all of them: hook `ps_level_next` (group "exp") at the spell check `ld a,(ix+6)` after `inc level`
moves IX to the next row and resumes 19 bytes back, at the sound and text (`ps_find_hooks.py`: an entry's
resume offset counts from the hook). A save that already shows the wrapped number catches up after its next
battle with EXP.
The Plus ROM does the same itself (`hook_exp_overflow`, `hook_level_up`), so `ps_exp_add` is not found
there. Levels and money keep the original maximums (30, 65535). Test env `PS_LEVEL_LOG=1`.

## Game rows (the TRAVEL, HELPERS, CHEATS and FIXES pages)

- **ENCOUNTERS** none / 25 .. 200 % (ini `encounter_percent`): the overworld rate table (ROM file `$C000`
  = bank 3 `$8000`, 3 maps x 64 areas x (rate, zone); same offset in every PS ROM, a 16-byte signature is
  checked) is scaled in the in-memory ROM from a saved original; the dungeon chance `$C2E3` is scaled
  while mode `$0B` runs and put back when leaving. Vehicles: a quarter of the rate (the game's own rule).
- **RUN AWAY** = ORIGINAL / ALWAYS (NOT BOSSES) (ini `run_away`): BattleMenu_Run (Rev A `$19A5`) succeeds
  if a random byte < `$C2E7` (enemy record byte 32) and, in random dungeon battles (`Interaction_Type` 0),
  a cell behind / beside the party is open (LABEL_687A); else "`<ENEMY>` BLOCKS YOUR RETREAT." Hook
  `ps_run_away` (resume +21 = the success path). Run chance 0 = Tarzimal, Gold Dragon, Lassic, Dark Falz,
  Saccubus: never escapable, kept (user's decision; the Escaper item cannot flee them either). Others
  76..255 (Barbarian lowest).
- **WALK SPEED** x1 / x2 / x4 (ini `walk_speed`): the map engine moves 16 px per step: on foot 1 px x 16
  frames, vehicles 2 px x 8 frames (counter `$C265` from 15 / 7). x4 on foot = 4 px x 4 frames. **Vehicles
  capped at x2** (4 px / frame): the map engine draws a new tile column in two halves on consecutive
  frames, so at 8 px / frame the top half stayed stale. Followers' animation (counter value `$0F`, timer
  7) and their +-1 px per frame are scaled to match. Hooks (Rev A): `ps_walk_frames` `$7166`,
  `ps_walk_pixels` `$7173`, `ps_walk_animcp` `$5AA4`, `ps_walk_animtmr` `$5B3F`, `ps_walk_follow_x`
  `$5B70`, `ps_walk_follow_y` `$5B7B`. Not in the 2.6.1 builds.
- **DIAGONAL WALKING** (ini `diagonal_walking`): the step start (Rev A `$715A`, `ld a,(Ctrl_1_held)` before
  `and $0F ; or $80 ; ld c,a`) takes the pad bits for the whole step; the step code moves up / down if set
  and free (LABEL_74E4, pattern `c5 e5 4f 3a e9 c2 b7 20 .. 3a 0e c3 b7 20`), else left / right, so with
  two directions held the original walks vertically until blocked. `ps_diag_step`: every other step
  sideways if the game's own test says free (else that step stays vertical) = a staircase of whole cells;
  encounters, followers, streaming unchanged (a true two-axis step would need two-way streaming per frame).
  `ps_diag_face` (LABEL_5AFC, Rev A `$5B0E`) gives the leader's facing the same mask.
- **HOVERCRAFT ON LAND** (ini `hovercraft_land`): hook `ps_hover_pass` at both `and $0A` of LABEL_74E4's
  hovercraft branch: blocked only if both the land and the water rule block (over town tiles like the Land
  Rover; get out to enter a town). Boarding (`ps_hover_board` at ItemUse_Hovercraft's `ld
  a,(Interaction_Type)`): the game's water search LABEL_76C1 by `call_by_address` (push a dummy return
  address first: generated functions pop it), else the Land Rover's search LABEL_7656 (shifts the party up
  to one cell); both fail -> original "will do no good here".
- **Quick vehicles** (no option; X / C = Land Rover, or the Ice Digger on Dezoris if owned; in a land
  vehicle = get out; Y / V = hovercraft / get out): `ps_vehicle_go`, called first in the `ps_fly_go` hook
  (standing still on a map). The game's own rules of `ItemUse_LandRover` / `_Hovercraft` / `_IceDigger` and the
  get-out branch of PlayerMenu_Item (planet only, item owned, LABEL_7656 / LABEL_76C1 (+7656 with
  HOVERCRAFT ON LAND) / exit LABEL_7732, found by `3a d7 c2 e6 03 4f 87 81 87 4f 06 08`; `$C2D7 = $C810`
  first), then the menu's RAM writes -> LoadInteraction -> Interaction exit path and GameMode_LoadMap (one
  fade, no text box). Using another vehicle's item while driving = the game's direct switch. **Never zero
  `$C300 / $C304`** (LoadInteraction does, but they are the VDP scroll shadows: the picture jumps during
  the fade); LoadMap sets them itself.
- **FLY LIST** = VISITED / ALL (ini `fly_list_all`), **FLY COST** = SPELL / FREE (ini `fly_free`): see FLY page.
- **ORIGINAL BUG FIXES** (ini `bug_fixes`): see below.
- SIDE PANEL, MAP REVEAL, MAP SECRETS, MAP SIDE WINDOW: `phantasy-star-maps.md`.

## Battle auto attack

In a battle Y / V = auto attack on, X / C = off; overlay "AUTO ATTACK: ON" top left (engine
`hud_set_overlay()`). Hooks, groups "battle" / "battle (2.5)":

- `ps_battle_begin` at LABEL_100F (observe: in battle, auto off).
- `ps_battle_cmd` at LABEL_108A's first window call (`call LABEL_3105`, Rev A `$1092`): with auto on store
  BattleMenu_Attack's command {1,0,0} at `$C2AC + 4 * $C267`, `$C267++`, resume LABEL_10B7 = next
  character, no menu drawn. If auto attack was switched off inside a round, it opens both round windows
  (game_call, registers kept) before the next menu.
- `ps_battle_select` at CheckOptionSelect's button read (Rev A `$2D8B`; PSRP: its `call $3F09`): answers a
  battle command menu that is already open (cursor `$C26B` = 0, `Ctrl_1_pressed` `$C205` = `$20`). The
  battle menu is told apart by the return address of its `call CheckOptionSelect` on the stack
  (`s_cmd_ret`); the map player menu uses the same cursor `$7882` and count 4.
- `ps_battle_round_open` at `call 30C3 ; call 2ED9` (LABEL_1055 opens the command window, saving the name
  table under it to `$D8A4`, and the party window, `$D724`; pattern `af 32 67 c2 32 d4 c2 cd .. .. cd ..
  ..`) skips both with auto attack on; `ps_battle_round_close` at `call 30B7 ; call 30E1` (pattern `af 32
  67 c2 cd .. .. cd .. .. cd .. .. 21 a0 c2 06 0c`) skips the matching restore (restoring buffers not
  saved this round would draw stale tiles).
- Off when all 8 enemy HP bytes (`$C441 + 16 n`, the battle loop's own victory test) are 0, before the
  victory texts; X / Y do nothing until the next battle. Running away / defeat: off at the next walking
  step (`ps_items_walk_mark` calls `ps_battle_walking`). Victory messages still wait for a button.

## FLY page (`ps_fly.c`)

- The game's Fly = Alis's 2nd map spell (known if `$C40F` >= 2), MP cost `MPCostData[$12]` = 8; LABEL_2140
  refuses if `Interaction_Type` = 0, else `$C2D8 = 8` -> menu exit LABEL_1C15: Game_mode 8, `$C30E` = 0,
  sound `$BF`, LABEL_787B(LABEL_1C7C[`$C317`]).
- The page: one scrolling list with planet headers (PALMA / MOTAVIA / DEZORIS / SPECIAL), alphabetical,
  "Name (type)", visited white / not visited gray; Left / Right jump between planets. VISITED = towns this
  save has been to + dungeons whose entrance cell the party has stood on (`ps_automap_cell_visited`); ALL =
  every place incl. script-only ones.
- Town landing = the church spot, else the town gate, else the ship route's town record (LABEL_ABF), else
  the last position (Air Castle). Hook `ps_fly_go` at the end of GameMode_Map (`ld a,(Ctrl_1_held) ; and
  $30 ; ret z`, Rev A `$0B35`, where the player menu opens, standing still after the battle check): the
  game's own RAM writes, sets Z -> `ret z`.
- Dungeon warp = LABEL_78BD's writes: Game_mode `$0A`, `$C30C / $C30D / $C30A`, and the map camera (`$C305
  / $C301` = `$C311 / $C313`) = the cell one step outside the entrance (against the facing), so leaving
  through a passage without a transition entry puts the party in front of the real entrance.
- SPELL = the spell's rules (MP, refusals, "only while walking on a map"). FREE = no spell, no MP, also
  from inside a dungeon: group "fly dungeon" `ps_fly_dungeon_go` at GameMode_Dungeon's `call LABEL_65EE`
  (Rev A `$0F48`, resume `ret z` `$0F4F`).
- Names per entrance in `k_dng`; script-only places in `k_script`: Governor's Palace basement (`$21` /
  `$E6`), Roadpass Jail (`$15` / `$9C`), Credits Dungeon (`$3C` / `$F7`). Not checked: the names of the
  Dezoris paths 2 / 5 (guessed from the layout parts).

## ITEMS page (`ps_items.c`)

- Sort (by item id or name) and move (confirm = pick up / put down) the 24 inventory slots; only the order
  changes, so saves stay compatible; equipped items are not in the inventory.
- Editable only if the HUD opened during a walking wait: hooks `ps_items_walk_mark` (GameMode_Map `ld
  a,$0E` / GameMode_Dungeon `ld a,$08`, right before their `call WaitForVInt`) and `ps_items_vwait`
  (WaitForVInt entry `ld ($C208),a`, the map handler's call target). The game keeps `$C29B` = a pointer
  into the inventory while its item list is open. The new order is written by the WaitForVInt hook at the
  next walking wait, only if the inventory is unchanged; otherwise the page says VIEW ONLY.
- **ADD ITEM** (action row, after the two sorts): a picker over all 64 items by category (WEAPONS .. QUEST ITEMS as in
  PS Plus; none hidden), LEFT / RIGHT = category, UP / DOWN = item, confirm = add at the end of the staged list (the
  message line says ADDED or INVENTORY FULL), back = leave the picker. Same safety rule as sorting: editable only when
  the HUD opened during a walking wait, applied at the next walking wait together with the count `$C4E2` (`s_base_n` =
  the count when the HUD opened; the apply is dropped if the inventory changed meanwhile). Test: `PS_HUD_OPEN=6000
  PS_HUD_PAGE=2 PS_HUD_KEYS="SDDDDDRRSDDSRSBC" PS_ITEMS_LOG=1` on a scenario with `$C4E2` poked to 5.
- Names: the ROM's ItemNames (found by `"        WOODCANE"`; English ROMs) or `ps_item_names.txt` (game
  folder, else `Common/sms/PhantasyStar/`, or `$PS_ITEM_NAMES`); toggled on the page (ini `item_names`),
  HUD only.

## ORIGINAL BUG FIXES (`ps_fixes.c`)

One option, four parts (all hooks only observe):

- **Text box line count**: the engine keeps its state in BC / DE (C != 0 = cursor on line 2);
  `ShowDialogue` with the box still open (`$C2D3`) continues at LABEL_31CB with whatever BC holds. Five
  sites run a menu between two texts without keeping BC: Rev A `$1CE5` save slot menu, `$29A3` hospital,
  `$2AA5` church, `$2C9E` second-hand shop, `$2CB7` sell list (Japan `$1E41 $2AFF $2C01 $2DFA $2E13`).
  Invisible in Rev A (every text before those menus ends on line 2 and the menus return the button in C,
  non-zero); PSRP needed the fix because its texts end on line 1. Hooks `ps_fix_text_char` (LABEL_31FA,
  every character read: records C) + `ps_fix_text_reopen` (LABEL_31CB: puts C back). Groups "text box"
  and "text box (Japan)" (Japan `$3365 / $3336`, Rev 1 / AGES Ja `$3370 / $3341`; AGES Ja reads with `rst
  $18`). Every restore seen was non-zero -> 1: no visible change, as predicted.
- **Air Castle soft lock** (map `$17`): leaving needs Laerma nuts (`$31`, ItemUse_Nuts) with Myau alive,
  else Alis's Fly, a TranCarpet or reviving Myau; no inn there. After Lassic (LABEL_54FB: `$C516 = 1`,
  dialogue `$02AA`) without them the game cannot continue. `ps_fix_battle_chest` (LABEL_1688 `ld
  hl,($C2DD)`, before the treasure check): if the battle is Lassic's (`$C2E6 = $48`) or any later one at
  the castle (map `$C309 = $17` or floor `$C30D` `$35-$39`) and the party is stuck (Myau dead; Alis cannot
  Fly: alive, `$C40F` >= 2, MP >= 8; Noah cannot Rise: alive, `$C43F` >= 5, MP >= 12; no item `$29`), the
  chest item `$C2DF` = TranCarpet: the game's own "HAD A TREASURE CHEST" / "OPEN IT?" / "YOU FOUND TRANSFER"
  / full-inventory drop prompt.
- **Ship soft lock**: when the Luveno is finished (LABEL_4DFB: `ld a,$07 ; ld ($C504),a`, dialogue `$0294`;
  Japan `$50F9`) the spaceports close (LABEL_4A8C); with the last church `$C317` = 4 (Paseo) Fly / a
  TranCarpet strands the party on Motavia while the ship is on Palma. `ps_fix_ship_church` sets 4 -> 1.
- **Myau level 30**: `B03_MyauLevelTable` row 30 byte 1 (file `$0FA87`, Korea `$0F86E`) is `$24` after
  `$55` at level 29 only in Japan and Korea (`$56` everywhere else); patched in the in-memory ROM (found by
  rows 1-2 + row 29 / 30); `UpdateCharStats` recomputes after every won battle.
- Not a Rev A bug: the "liar villages". Both Dezorian villages use script `$68` (bank 3 `$EEC9`) ->
  LABEL_5014 -> dialogue `$01C8` "THE NEIBORING VILLAGE ARE ALL LIARS!": neutral in English; the Japanese
  line names the West (wrong in one village).
- FLY COST = FREE also gets out of both soft locks.

## Sound of Phantasy Star Plus (in the ROM)

- The Plus ROM has its own SOUND = PSG / FM row (OTHER page, option byte `SndByte` = `$C4F8` bit 0; start screen and
  in-game OPTIONS; kept in the cartridge RAM at `TITLE_SRAM + 7` as `$50 | FM`, global, read again after a New Game
  or a load; bit 7 = FM possible; SET DEFAULTS = PSG; changing it does not set GAME = PLUS). Not per save.
- The three sound shims (`$02E5 / $02ED / $02F5`) map the driver bank named by `$C000` (0 = the game's, bank 12;
  `$20` = bank 44 = the Japanese driver, which reads any nonzero `$C000` as "FM unit") and jump in. `Snd_Update` (fixed
  bank, in the room freed by moving the name screen's cursor routines to bank 33) compares `SndByte` with `$C000` every
  update: a change mutes the old driver, `Far_SndSet` sets `$C000` and port `$F2`, the new one starts and the last song
  is started again (`SndLast / SndPrev / SndCmd` = `$C4F9-$C4FB`, `Far_SndNote` follows `$C004` as `ps_sound.c` does).
  The driver's init clears `$C004`: `Snd_Switch` keeps a command the game gave since the last update (the start screen's
  music, SndCmd differs) and only else re-issues `SndLast`. LETTERS = SMALL (`FixRow`) keeps HP, MP, EP, FM and PSG
  in capitals (`IsKeep`; add a word there if an option text gets another initialism).
- Bank 44 is `$FF` in the patch (the .bps has no SEGA data); `Tools/sms/ps_fm.py` (the build tool, the launcher in C,
  `Tools/sms/ps_plus_tool.py` in a window) copy the bank (CRC32 `CFACAEB8`) into it: byte-identical ROMs. The header
  checksum covers 256 KB and does not change. `Far_SndLoad` finds the bank by its first byte not being `$FF` and the unit
  by the JP code's test (`$F2` written and read back 7 times, `$3E` bit 2 set meanwhile); without either the row is hidden
  (`OptHidden`) and the setting is PSG. Without FM is what most players of the patch have: test the menu that way too (`ps_menu_test.py` does).
- PC build `ps-plus`: `game.toml` `[sound] fm_unit = true` (engine: unit plugged in from power-on, the ROM decides by its
  `$F2` writes), `[game] crc_mask_bank = 44` (the runner accepts the ROM with or without the bank), `banked` entries and
  jump tables for banks 12 and 44; generate from the ROM WITH FM. The `ps_sound.c` hooks stay off there (the shims no
  longer match). The launcher builds the program again when it adds the driver to a ROM.

- **SOUND TEST** (page 6, before OTHER, of the start screen's OPTIONS only; not in the in-game window, where the game's own
  music plays): rows SONG 01-20 (commands `$81-$94`), EFFECT 01-53 (`$A0-$D4`), STOP and SOUND (the same
  PSG / FM setting as on the OTHER page). Left / Right pick the number, button 2 on SONG / EFFECT writes the command to
  `$C004`, button 2 on STOP writes `$DA` (stop all). Nothing starts by itself; the test sound is stopped when the
  window closes. The numbers are not a table: `ValueText` builds "NN" in `ListIdx` when an option's value pointer is 0.
  The two numbers live in `$DFCC / $DFCD` (`SndTestSong / SndTestEff`, shared with TELEPORT's `WarpPlace / WarpRec`,
  which are not in use on the start screen) and are 0 each time the window opens. These rows never set GAME = PLUS
  (`AutoPlus`); `PageTotal` = 6 pages in game, 7 on the start screen (the SOUND TEST page, raw page 5, is skipped in game by `@turn`; the footer counts without it). Bank 32 is nearly full: `Far_Petrify`,
  `Far_SpellCost`, `Far_ChestTrap`, `Far_DiagStep / Face`, `Far_CastleChest` and `Far_ShipDone` moved to bank 33 (reached
  by `Far_Call` -> `NameCall` -> `NameDispatch`).

- **MAP REVEAL** (CHEATS page, fourth row: SEEN / ALL, `$C4EA` bit 2): ALL shows every floor, planet and town whole in
  the Pause menu's MAP (`Patches/sms/PhantasyStar/RESEARCH.md` "The map"). The F1 overlay's MAP REVEAL is the PC map's.
- **ADD ITEM** (CHEATS page, last row, in game only: hidden on the start screen): button 2 opens a list over the
  OPTIONS window (the TELEPORT list's layout): all 64 items in 14 pages of five, under the category's name
  (WEAPONS `$01-$0F`, ARMOR `$10-$18`, SHIELDS `$19-$20`, VEHICLES `$21-$23`, ITEMS `$24-$2C`, QUEST ITEMS `$2D-$40`),
  nothing hidden. Up / down move (past the end: the next page), left / right turn the page, button 2 puts the item
  in the next free inventory place (one per press; the title says ADDED, or FULL when all 24 places are taken, until
  the next key), button 1 closes and the options page comes back. Names: the game's 8 letters, or the full words with
  FULL WORDS (`Far_AddName`, bank 33, `FAR_ITEMNAME`). Code: `AddItemMenu` and its helpers, `ItemPages` / `ItemTitleOf` in
  the patch. The PC overlay (F1) has its own ADD ITEM on the ITEMS page (below).
- Bank space (the patch's banks 32 and 33 are full): the sorted item view (`Far_BuildView`, `RankType / RankName / RankNameFull`,
  generated into bank 33 by `ps_build_patch.py`), the diagonal / petrify / chest / door / run-away routines and the item
  names live in bank 33; the sound routines (`FAR_SND_*`) and their `Dispatch34` are in bank 34, reached from bank 33's
  `NameDispatch` through the fixed stub `NameCall34` (bank 1).

## Sound (`ps_sound.c`)

- PS's sound system is one self-contained 16 KB bank (driver + music) reached through 3 shims in bank 0
  (`ld hl,$FFFF ; ld (hl),BANK ; jp ENTRY`: update, init, mute; Rev A `$02E5`, Japan `$0329`, Korea
  `$0333`, Japan Rev 1 / AGES Ja `$0327`) and the command byte `$C004` (music `$81-$94`, SFX `$A0-$D4`,
  `$D5-$D9` special, no bit 7 = reset).
- Two driver families by CRC32 of the bank: **WEST** `E3B31E57` (Rev A, USA, AGES En bank 12; PSG; entries
  `$8043 / $8000 / $801F`) and **JP** `CFACAEB8` (bank 12 of Japan, Japan Rev 1, AGES Ja, Korea, all
  Japan-based patches, and AGES En bank 32; entries `$8052 / $8000 / $801F`; FM or PSG by RAM `$C000`,
  which the Japanese boot code sets from its FM detection via port `$F2` at `$03A4`). Brazil's bank 12 is
  its own WEST variant (native only).
- **SOUND CHIP** (SOUND page, ini `sound_chip = fm | psg | psg_western`; absent = the ROM's own: Western
  ROMs PSG WEST, Japanese / AGES FM): FM (JP, `$C000` = 1, port `$F2` = 1), PSG (JP, `$C000` = 0, `$F2` =
  0), PSG WEST (WEST, `$F2` = 0). A mode is offered if its bank is in the ROM or in another .sms in the ROM's
  folder (or one level of subfolders, e.g. `ROMs/sms/Patched`); the ROM's own is marked ORIGINAL; the row
  shows only with 2+ modes. The engine has no FM unit unless a mode turns it on.
- Borrowed banks: engine `glue_add_rom_bank()` appends the bank to the ROM image (bank 32 / 33 ...); calls
  into appended banks run in the hybrid interpreter silently (no miss log, no manifest seed). A family bank
  that is in the ROM but not called by the shims (AGES En's WEST bank 12) is appended as a copy, because
  this build did not recompile it.
- Hooks `ps_snd_update / _init / _mute` (group "sound") at the shims: native mode = original shim (0),
  else map the chosen bank, run the entry (its RET pops the shim's return) and **return 2** (insn-hook
  result "return from this function now").
- `run_entry` holds interrupts off during the driver call (the VDP keeps its flag, so the interrupt
  follows right after): a frame interrupt inside an interpreted driver broke the call-stack bookkeeping.
  It warns (`[snd] driver entry ... returned with SP`, 5 times max) if an entry does not return exactly
  once.
- Switching takes effect at the next VBlank update: old driver muted, `$C000` / `$F2` set, new driver
  init, the last song re-issued. Song tracking (`note_command`): `$81-$94` = song (previous kept), `$D9`
  resumes the previous one, `$D7` / `$D8` (fades), no bit 7, `$95-$9F`, `$DA+` forget it, `$80` /
  `$A0-$D6` keep it (`$D5` / `$D6` = stop SFX, which towns send all the time).
- **MUSIC / SOUND EFFECTS** 0..100 % (ini `music_volume`, `sfx_volume`; gain = (pct / 100)^2): `sound_frame`
  every frame: the driver's SFX slots `$C0EE / $C10E / $C12E` (+0 bit 7 playing, +1 output: PSG `$80 / $A0
  / $C0 / $E0`, FM `$10 + n`) get the SFX gain, all other channels the music gain (engine
  `psg_set_channel_gain`, `fm_set_channel_gain`: host mixing only, not chip state). Rev A music slots
  `$C06E-$C0CE` + jingle set `$C14E-$C1CE`; FM drivers: music `$C00E-$C0AE` = FM 0-5, `$C0CE` rhythm, SFX
  on FM 4 / 5. Rev A SFX `$B8` starts in the music slots (stops the music) = music volume.
- Not checked by ear: FM vs PSG level (`FM_GAIN_*` in the engine's `ym2413.c` is a guess).

## Test env vars

- `PS_DAMAGE_LOG=1` (`[dmg]` per hook call, `[hp]` per HP change), `PS_RUN_LOG=1` (the verdict one frame
  later: `$C267` = 5 got away), `PS_FIX_LOG=1`, `PS_HOVER_LOG=1`, `PS_VEH_LOG=1`, `PS_VEH_PRESS=frame:n,...`
  (1 = X, 2 = Y), `PS_BATTLE_LOG=1`, `PS_ITEMS_LOG=1`, `PS_FLY_DEBUG=1` (FLY table, flights, the route
  record during a ship flight).
- `PS_SND_LOG=1`, `PS_SND_DEBUG=1`, `PS_SOUND_CHIP=fm|psg|psg_western`, `PS_SOUND_SWITCH=<vblank n>:<mode>`.
- Engine: `SMS_FMLOG=<file>` (every FM register write + pc), `SMS_PSGLOG_IX=<file>` (PSG writes `frame pc
  ix iy value`; FM writes to `<file>.fm`), `--audio-wav out.wav`.
