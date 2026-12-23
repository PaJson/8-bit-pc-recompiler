# Phantasy Star

Builds, ROM facts shared by every feature, testing and plans. The features have their own files:

- `phantasy-star-maps.md`: dungeon map, overworld / town map, menu MAP page, side panel, save-slot preview
- `phantasy-star-options.md`: menu pages and every option (multipliers, walking, vehicles, battle, FLY,
  ITEMS, bug fixes, sound)

Addresses are Rev A (ps1disasm labels) unless a build is named; other builds find the same code by byte
pattern (`Tools/sms/ps_find_hooks.py`).

## Decisions

- Base = **Rev A** (`Phantasy Star (USA, Europe) (Rev A).sms`, the official English release). Every other
  build gets the same options where its code allows.
- Options are our own C hooks in `Common/sms/PhantasyStar/` (not the retranslation's Z80 code), so they
  work on every ROM. Each defaults to the original game.
- The launcher lists each ROM as its own game (AGES En = the FM build; Rev A has no FM music of its own,
  but SOUND CHIP can borrow it).
- Sonic is only an engine regression test.

## Builds

All 17: 0 dispatch misses, 100 % static, lockstep `rand1` + `rand2` 20000 frames final SAME.

| Slug | ROM | Notes |
| --- | --- | --- |
| `ps-reva`, `ps-usa`, `ps-brazil` | USA/Europe Rev A, USA/Europe, Brazil | same code addresses and the same 17 jump tables (byte-identical to Rev A) |
| `ps-ages-en` | SEGA AGES En | Rev A + FM sound (below) |
| `ps-japan`, `ps-japan-rev1`, `ps-ages-ja` | Japan, Japan Rev 1, AGES Ja | code shifted; the Japanese cart also drives the YM2413 |
| `ps-korea` | Korea (Unl) | no TMR SEGA header, standard Sega mapper; Hangul text; its own text engine |
| `ps-ja-en261`, `ps-ja-en261-literal` | PSRP 2.6.1 EN / EN literal | made from the Japan ROM (below) |
| `ps-ja-fr261`, `ps-ja-fr261-extended`, `ps-ja-ca261`, `ps-ja-de261`, `ps-ja-es261`, `ps-ja-la261`, `ps-ja-ptbr261` | PSRP 2.6.1 other languages | same code as EN 2.6.1 at other addresses |

- `Tools/sms/ps_find_tables.py` pairs the 12 `GetPtrAndJump` call sites with Rev A's in ROM order
  (conditional `jp cc,$00E6` included), plus the inline VInt table, the `$4769` helper and the two sound
  tables. Entry counts are copied from Rev A.
- `Tools/sms/ps_find_hooks.py <ROM> [--update game.toml]` finds every hook group by byte pattern
  (`..` = any byte) and writes the `[insn_hooks]` block. `--update` replaces lines up to the next blank
  line, so comments after the block stay. Groups and where they are missing:
  - walk speed: not in the 2.6.1 builds (PSRP has its own walk option)
  - text box (Western), text box (Japan): not Korea, not 2.6.1 (PSRP replaced and fixed the engine)
  - ship church: not 2.6.1 (PSRP's own fix sits there)
  - battle: the 2.6.1 builds use "battle (2.5)" (button read through PSRP's `call $3F09`)
  - exp, sound, damage, items, hovercraft, diagonal, fly, fly dungeon, run away, castle chest: all 17
- `GetPtrAndJump` is `$00E6`, in the Japanese ROMs `$0112`.
- Coverage files list "bank offset-in-bank", not the slot address.

### PSRP 2.6.1 builds

- `sh Tools/sms/regen_patched.sh` (EN, EN literal) and `sh Tools/sms/regen_patched_langs.sh` (the other
  languages) apply the official zip's BPS / IPS with `Tools/apply_patch.py` into `ROMs/sms/Patched/`,
  then make the game folders. They need the **original Japan** ROM (BPS checks the CRC; Japan Rev 1 is
  refused). Each language's IPS gives the same ROM as its BPS.
- ROM CRC32: EN `2CD659D4`, EN literal `C5D7BEB0`, FR `C19741E9`, FR extended ("with additional lore")
  `6242B740`, CA `EC563D58`, DE `75F9B664`, ES `04D4E21B`, LA `47882D72`, PT-BR `FE0D37E2`.
  Launcher names "Phantasy Star (Retranslation 2.6.1 xx)".
- Banks 0 / 1 differ from EN in ~1300-1400 bytes per language, but the hook sites are at the same
  addresses as EN's.
- **Three facts to check for every new PSRP release** (2.7 ...), each in `game.toml`:
  1. the options-menu table `$33B8` has 6 entries (stock 5);
  2. the text decompressor `ld a,(hl) ; inc hl ; push hl ; ld l,a ; ld h,TBL>>8 ; ld l,(hl) ; inc h ;
     jp (hl)` (bytes `7E 23 E5 6F 26 xx 6E 24 E9`) is a 256-byte **byte jump table** (`page` in
     `[jump_tables]`), in bank 30 except EN literal (bank 29 `$7800`, page `$79`). Page: EN `$4E`, CA / FR /
     PT-BR `$4F`, DE / ES `$54`, LA `$64`, FR extended `$66`;
  3. one routine reached only by tail jumps (`[functions] banked`), found as the single dispatch miss of
     the first soak: EN bank 30 `$612B`, EN literal 30 `$5377`, FR 30 `$6374`, FR extended 1 `$42DC`, CA 1
     `$42BB`, DE 2 `$7D6E`, ES 15 `$7DEE`, LA 2 `$7E60`, PT-BR 22 `$7A3D`.
- Not supported: the 2.5 retranslation (replaced by 2.6.1) and SMS Power 2.0 / 2.01 "new sprites"
  (`ps-ja-smspower`: a different bank-paging scheme, 5 dispatch misses).
- PSRP has no license file; its README says the files go together unchanged and copyright went to
  SMS Power! (Maxim, Paul Jensen). We may read it to understand the game, never copy its code, script or
  graphics into a shared patch. Their notes (2.6.1 `technical.md`, GitHub issues #48 / #84,
  `psrp/asm/original-game-bug-fixes.asm`, `soft-lock-fixes.asm`) use Japanese ROM addresses.

### SEGA AGES En ROM

`Phantasy Star (World) (En) (Sega Ages).sms` (540,672 B = 33 banks) = Rev A + FM sound, no gameplay
changes (the Switch EXP options are the emulator's):

- banks 0-31 = Rev A except 28 bytes in bank 0: `$0010-$0025` (Rev A `$FF` padding) = a stub that does
  `out ($F2),1` (FM unit on) then `jp $02ED`; `jp $02ED` at `$00A2` became `jp $0010`; the 4 sound shims
  at `$02E9 / $02EB / $02F1 / $02F9` select **bank `$20` (new bank 32), entry `$8052`** instead of bank 12
  `$8043`;
- bank 32 = the Japanese sound driver, byte-identical to bank 12 of the Japanese ROMs (see Sound in
  `phantasy-star-options.md`);
- FM music and FM sound effects (SFX on FM channels 4 / 5); the PSG is never audible in FM mode.
- AGES Ja is the Japanese ROM the same way. The AGES ROMs fail the BIOS checksum rule (emulator releases).

## RAM and ROM facts

- **Game modes** (`Game_mode` `$C202`): title <= 3; `$04` LoadShip, `$05` Ship (space flight); `$08`
  LoadMap, `$09` Map (LoadMap sets `$09` first and unpacks tiles during the fade-out); `$0A` LoadDungeon,
  `$0B` Dungeon (battles and the player menu run inside it); `$0C` player menu; `$0D` Interaction (battles
  on maps, towns' people, pictures); `$0E` / `$0F` Road = the tube walks; `$10` name input.
- **Saved block** = RAM `$C300-$C6FF` per slot (1 KB). Battery RAM: slot n = copy at offset `n * $400`,
  used flag at `$200 + n`. Inside: `$C300 / $C304` VDP scroll shadows (VInt LABEL_15F writes them to VDP
  regs 8 / 9: never touch them), map camera (below), `$C308` tile set (map number briefly, see the maps
  file), `$C309` map, `$C30A` dungeon facing, `$C30C` dungeon position, `$C30D` floor, `$C30E` vehicle (0
  on foot, 4 Land Rover, 8 hovercraft, 12 ice digger), `$C311 / $C313` last saved map position, `$C315`
  dungeon light, `$C316` mode saved with the game (`$0B` = a dungeon save), `$C317` last church, party
  stats `$C400 + $10 * n` (status bit 0 alive, HP, MP, EXP word, level, max HP / MP ...), `$C40F` Alis's
  map spells known (Fly = 2nd), `$C43F` Noah's, `$C440-$C4BF` the current battle's enemies (8 x 16,
  cleared per battle by LABEL_5FFE; HP at `$C441 + 16 n`), inventory `$C4C0-$C4D7` (24 ids,
  `InventoryMaxNum`), Meseta `$C4E0`, item count `$C4E2`, party size `$C4F0`, dialogue flags `$C500`
  (`$C504` ship state, 7 = finished; `$C506` Gothic Tunnel open; `$C516` Lassic beaten), event / chest
  flags `$C600`.
- Never non-zero in 44 RAM dumps of 11 scenarios plus a level-26 save: `$C318-$C3FF` (232 B),
  `$C4D8-$C4DF`, `$C4EA-$C4EF`, `$C4F1-$C4FF`. Candidates for our own per-slot data (the game copies the
  whole block); not yet proven unread (needs a read watch).
- Map camera: x = `$C302:$C301`, y = `$C306 * 192 + $C305` (top-left of the view). Party leader = object
  `$C800` (32-byte objects, LABEL_576A): `+2` screen y, `+4` screen x of its 16 x 16 cell (the sprite is
  drawn 8 px higher); the Land Rover is object `$C800` = 10 with the same fields.
- Other RAM: `Interaction_Type` `$C29E` (0 = random dungeon battle; 1 on plain land too, NOT a shore flag),
  `$C2D0` EXP reward, `$C2DD` Meseta reward (16-bit), `$C2DF` treasure-chest item after a battle,
  `$C2E3` dungeon encounter chance (x / 256 per step), `$C2E6` enemy id (`$48` = Lassic), `$C2E7` run
  chance, `$C265` step frame counter, `$C267` battle character index, `$C26B` menu cursor, `$C29F` hit
  animation running, `$C2D3` text box open, `$C2D7` / `$C810` vehicle / party state copy, `$C2E9` road /
  ship route (bit 7 = ship), `Ctrl_1_held` / `Ctrl_1_pressed` `$C205`, `$C004` sound command, `$C000`
  sound driver FM flag.
- Maps: `LABEL_DC1[map]` = tile set; **24 maps**: 0-3 planets (0 Palma, 1 Motavia, 2 / 3 Dezoris), 4-23 the
  20 towns. Town map numbers: Paseo `$0E`, Uzo `$0F`, Motavia Spaceport `$10`, Casba `$11`, Sopia `$12`,
  Air Castle 23 (the only map of tile set 10); Dezoris's Skure and Twintown exist twice (19 / 20 with gates,
  21 / 22 with the church spots).
- Churches: `LABEL_1C7C` = 9 church landing spots, `$C317` = index (set by the church, LABEL_2A85): 0 = in
  front of Alis's house (a new game's value), 1 = Camineet's church, 4 = Paseo.
- LABEL_787B(record) = put the party on a map: `$C308 = $C309` = map, camera from the cell (y byte: high
  nibble screen row, low nibble cell; x byte: cell 0..127; camera = cell * 16 - `$60`), LABEL_7908 clears
  `$C800-$C8FF` and `$C26F-$C286`, copies `$C810` to `$C2D7`, then `pop hl ; ret`.
- Planet entrance tables: `LABEL_DF1[tileset] + 12`, bank 3, 6-byte records `y, x, type, ...`: type `$08`
  = town gate (`..., map`: LoadMap + a 787B record), type `$0A` = dungeon entrance (`floor, cell,
  facing`, LABEL_78BD). **The lists overlap**: Palma's runs on through Motavia's, Dezoris's and the
  towns' up to one `$FF`; a record belongs to the list that starts closest before it.
- Ship routes `LABEL_ABF` (Rev A `$0ABF`), 9 bytes: departure planet {planet, y, x}, arrival planet
  {planet, y, x}, town {map, y, x}. Route 1 Palma -> Motavia: `00 39 43 | 01 8B 69 | 10 53 17`.
- Tile attributes: LABEL_7764 = metatile under a probe point -> attribute table `B03_BC6F` (+`$100` for
  towns). On foot / Land Rover blocked by bit 0, hovercraft by bits 1 | 3 (LABEL_74E4: A = 2 up / 4 down /
  6 left / 8 right, NZ = blocked). Bit 3 tiles also skip the position save (below).
- LABEL_77AC saves the map position (`$C311 / $C313`) after every completed step on an ordinary tile. A
  battle that starts on a tile with attribute bit 3 does not save, so the party reappears on the last saved
  cell when the map reloads ("the map moves a bit after a battle": original behavior).
- `CalculateExp` does one `inc (iy+level)` per character per battle: max one level per battle.
- Item ids: `$21` Land Rover, `$22` hovercraft, `$27` Flash, `$29` TranCarpet (`ItemID_Transfer`), `$31`
  Laerma nuts, `$35` (Odin's chest item), `$39` Magic Lamp (light).
- Name entry: saving into a used slot skips the name (`PlayerMenu_Save` -> `LABEL_73A` reads the used
  flag; only an empty slot goes to mode `$10`): original behavior.
- The AGES intro story text touches the bottom scanline: original (the window is exactly 6 x 256 x 192).

## Testing

- Lockstep AGES En with `PS_SOUND_CHIP=fm`: its default PSG mode uses less CPU in the driver, so the
  game's loading code paces differently from `--interp` (which plays the ROM's FM path) and every
  checkpoint differs. The Japanese ROMs run the same driver in PSG mode natively and are clean.
- `sh Tools/sms/ps_suite.sh lockstep|qol <outdir> [slug] [ini]`: 56 scripted Rev A scenarios (24 maps /
  towns, 13 dungeons from the FLY entrances, 4 battle runs at 200 % encounters, all 182 NPC scripts, all
  64 items, magic of all 4 characters). `qol` runs the recompiled build only with the multipliers, walk
  x4, diagonal, hovercraft on land, FLY free, sound chip FM, vehicle buttons every 400 frames and the map
  self-test.
- `Tools/sms/ps_scenario.py <out> ...` writes press / poke files: `--map N` (also pokes `$C308`), `--start
  F`, `--level`, `--items 0` (inventory with the lamp), `--npc`, `--boot`, `--menu 2:0x21:0x22:480`
  (use an item), `--dungeon` (needs `0x` hex). Keep press lines below frame 4500 when adding own pokes.
- Warps by poke: poke `$C301 / $C305` (camera, word) and `$C300 / $C304` = 0 before LoadMap; **the camera
  must sit on the 16-px grid** (cell * 16 - `$60`, as LABEL_787B does), else stale metatile rows show at
  the screen edge (identical in `--interp`). Motavia x = y = `$0500` is open desert. Dungeon entry by
  poke: `F:C30D=<floor> F:C30C=<cell> F:C30A=<facing> F:C202=0A` (= what an entrance does), then U
  forward, L / R turn, A opens a door.
- Boarding a vehicle by poke is not faithful: use the item (`--menu 2:0x21:0x22:480 --start 4800`, first
  step off the town tile).
- Y / V outside battles is the quick hovercraft: a random soak with Y presses on a map sits in the
  hovercraft (no encounters).
- Road walk: poke `C2E9=01` + `C202=0E` on a map. Ship flight: `C2E9=81` + `C202=04`.
- `Tools/sms/z80dis.c`: `z80dis <rom> <hexaddr> [count] [bank]` on the recompiler's decoder.
- Test env vars are listed with each feature in the two topic files.

## Plans (not built; discuss before building)

- Font swap (user, 2026-12-13): in every ROM we patch, chosen as ORIGINAL / new capitals / new upper and
  lowercase; full words in place of the 4 and 8 letter ones. Picked: ZX Origins **Pristine Bold**, all
  glyphs as designed; local copy `Fonts/zx-origins/pristine/` (git-ignored; license in
  `Fonts/zx-origins/README.md`, credit "Pristine font by DamienG <https://damieng.com/zx-origins>"). PS
  research (tiles, load sites, casing, plan) and TELEPORT: `Patches/sms/PhantasyStar/RESEARCH.md`.
- Multiple level-ups per battle (loop the level check in `CalculateExp`, keep the 65535 EXP / level-30
  caps); mainly useful with high EXP multipliers.
- Widescreen overworld: render the surrounding screens from the ROM map data so the view is wider than
  256 px.
- AGES-style dungeon map look (big cells, key on locked doors, chest, "!" event, arch stairs, player
  triangle in a circle).
- Per-dungeon stats (chests found / total, from `B03_ObjectData`).
- Text speed; Alisa hair color; audio polish (FM / PSG balance, low-pass, reverb: needs a human listen).
- Item counts in the item window (dropped for sorting): the window (LABEL_34D5 / LABEL_352D / pager
  LABEL_2DA5, cursor -> slot `$C29B`) reads `Inventory_curr_num` in 4 places and writes rows straight to
  VRAM (LABEL_356B: border, 8 name chars from ItemNames in the 2-tile font LABEL_7D17); names use all 8
  chars and the background save buffer `$DC04` is sized for 10 tiles, so a count does not fit.
- Unused pictures: LABEL_3DA6 (Interaction_Type 1..`$1F`: {bank, palette, tiles, map bank, map
  (LABEL_6B62 interleaved RLE into `$D000`)}) decode fine.

### "Phantasy Star Plus" in-ROM patch

Being built: the OPTIONS menu first (`Patches/sms/PhantasyStar/`: README = build, the window and stage
state, RESEARCH = menu design, hooks, RAM and the map). MAP in the Pause menu shows the dungeon floors explored,
the planets seen and the towns visited (towns at half size with the game's pixels, made by the console from the
ROM: the patch holds no SEGA art; button 2 = ZOOM: a planet or a town at the game's own size, a floor at 16 x 16
a cell). Stages 2 and 3 (player-menu
entry `OPTN`, nine options per save slot), stage 4 (the four common pages of `options-spec.md`) and stage 5
(INFINITE LIFE / MAGIC, DIAGONAL WALKING, HOVERCRAFT ON LAND) and stage 6 (FONT DEFAULT / PRISTINE, the player
menu in full words; 14 options) are built; TELEPORT, item sorting, the Pause menu, AUTO BATTLE (starts on
PAUSE), FULL WORDS (names and wider windows) and the start screen's OPTIONS with GAME = NORMAL / PLUS (NORMAL =
the released game) too; next upper and lower case. With every option off the game must look as released (user, 2026-12-14). The other 16 PS builds do not have INFINITE LIFE / MAGIC in
their overlay yet. PC build `Games/sms/ps-plus`, whose overlay
hides the options the ROM has (`ps_qol.c` `s_plus`). Map decisions: base Rev A; dungeon maps first, then planets; MAP is the Pause menu's first entry; explored cells
only, per save slot, in a second 16 KB of battery RAM (32 KB needed; with 8 KB MAP says so). Defaults picked on
2026-12-20 while the user was away (see the README): pits and fake walls show once their cell is seen; the key
leaves out the opened chest; exploring is noted with GAME = NORMAL too.

- Space: Rev A (512 KB) has ~2.7 KB of scraps, only 41 bytes `$FF` at `$000F` in the fixed banks (where
  AGES put its FM stub); AGES En has none. So: expand to 1 MB like Golvellius Plus, and first move a
  routine out of banks 0 / 1 to make room for pagers / hooks. PSRP 2.6.1 freed ~25 KB inside 512 KB (word
  dictionary + adaptive Huffman script, re-packed graphics, password leftovers removed; runs of `$00` /
  `$FF` >= 32 B: Rev A 3.7 KB, Japan 3.2 KB, 2.6.1 25 KB).
- Oversized ROMs (`ROMs/Oversized/`): official 1 MB Sonic Blast (Brazil), Virtua Fighter Animation
  (Brazil) and 800 KB Street Fighter II' (Brazil) keep size code `$0` (256 KB) with a correct checksum
  over that range and select banks >= 16 with constant writes. So a 1 MB PS keeps its size code and only
  the checksum is recomputed. Tails Adventures SMS Deluxe (1 MB, aftermarket) claims 512 KB with a wrong
  checksum; Frontier Force (.bin) has its header at `$1FF0`.
- Dungeons = the 61 floor layouts in bank 15 (16 x 16 cells, ~10 tiles to draw). Explored bits = 32 B per
  floor = ~2 KB per slot; a slot is the 1 KB copy with ~230 unused bytes; slots seem to end ~`$9800`.
  To check: the cart's real battery-RAM size (8 KB -> ~2 KB free), else 2 x 2-cell granularity (~0.5 KB)
  or visited floors only.
- Planets = 128 x 96 metatiles: 2 px per metatile needs 768 unique tiles (VRAM ~448) = no; 1 px per
  metatile = a 128 x 96 picture = 192 tiles fits (a color per metatile, composed at run time), or a
  scrolling close-up.
- Own fixes of the bugs PSRP found (credit them); later a variant of our patch for a PSRP-patched ROM
  (user applies PSRP first; hooks by byte pattern, PSRP's menus left alone, re-check every release).
