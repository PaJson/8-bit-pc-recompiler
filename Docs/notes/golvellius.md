# Golvellius

ROM, recompiling and the game's RAM / ROM facts. The PC features have their own files:

- `golvellius-options.md`: menu pages and every option of the PC build (fixes, speeds, multipliers, password
  save slots, sound)
- `golvellius-maps.md`: MAP page, side panel, dungeon map, area names and cave info
- `golvellius-plus.md`: our ROM patch Golvellius Plus

Code: `Common/sms/Golvellius/` (`gv_qol.c` options + hooks, `gv_map.c`, `gv_panel.c`, `gv_cave.c`,
`gv_info.c`, `gv_slots.c`). Game folders `Games/sms/golvellius` (original ROM) and
`Games/sms/golvellius-plus` (patched ROM).

## ROM

- No-Intro "Golvellius - Valley of Doom (USA, Europe, Brazil)", CRC32 `A51376FE`, 256 KB. Header size code
  `$7FFF` & 15: `$4F` = 128 KB, so the BIOS checksum (`$7FFA`, sum over the size code's range without
  `$7FF0-$7FFF`) leaves out the credits bank.
- Banks 0 / 1 are fixed in slots 0 / 1; the game switches slot 2 with constants 2 / `$0F` and through the
  asset loader (always < 16). Its only free space is bank 1 `$7E99-$7FEF` (343 bytes).
- Third-party patches (SMS Power bug fix, Alianger's hacks, Ichigobankai / LemFliggity's SRAM hack) were
  read to find sites; we never ship or apply them. Our versions are own code (credited in `CREDITS.md`).

## Recompiling

- Builds at `-O2` like every game: the generated file is ~8 MB (Golvellius Plus ~10 MB).
- Bank 5's asset table at `$8000` (see Assets below) is NOT a jump table: 14 of its 15 words point at data
  (the map layouts, the per-screen area table `$9E48`, ...); only asset `$5C` = bank 5 `$A8E7` is code, started from
  the main loop (`ld a,$5C ; call $0E0B ; ld de,$0429 ; push de ; jp (hl)` at `$041F` / `$27EE`):
  `[functions] banked = [..., 0xA8E7, 5]`. Listing the whole table decodes the data as code (21.7 MB of C,
  446 fall-through gaps, same behavior).
- `[jump_tables]` found by hand (the auto-detector misses idioms with extra instructions between `ld l,a`
  and `jp (hl)`): `$2417` (10), `$24A0` (12), `$39C1` (117),
  `$70F8` (12) + `$7110` (27) sound-command tables, bank 7 `$8000` (10), `$1494` (8), `$1537` (4), `$3D6B`
  (18 movement handlers), `$4091` (4 scroll directions `$4099 / $40A5 / $40B1 / $40BD`, index `($C814) -
  1`), bank 7 `$91A7` (11 shop "buy" handlers, index `($C168) - $28`, from `$9195`), bank 1 `$52F9` /
  `$5325` (4 words each, indexed `($CAD7) - 1` WITHOUT doubling; `$CAD7` = 1 / 3 / 5 / 7).
- 10 enemy-script tables of the shared dispatcher `$5C18` (step counter `(ix+$11)` indexes HL; callers
  `ld hl,TABLE ; jp $5C18`): `$59C7 $5BC9 $5CE0 $5E31 $5F3D $6043 $6198 $629D $639A $6505`, 3-7 entries
  each, each ends where its first target starts. ~1350 functions.
- Method for a miss: search the address as a little-endian word in the ROM (`lo hi`); it usually sits in a
  pointer table; dump the words around it. For `ld hl,TABLE ; jp $5C18`: find every such pair and read
  words until the lowest target.
- Unrolled `outi` / `outd` runs (x128 at `$0817` / `$0918`, x16 at `$076F`; Duff's device entered at
  computed offsets, period-6 `dec l ; outi ; outd ; dec l ; dec l`): `mkgame.py --unrolled`
  (`Tools/sms/unrolled_runs.py`) registers every instruction + the byte after the run as a function
  (`[functions] extra`); the tracer stops at the next entry after a single block-I/O instruction and codegen
  emits `call_by_address(next)` (else O(n^2) code).
- `$2B77` (`[functions] extra`): table `$1537` indexed with object type 0 reads `$1635` = `$2B77`, a jump
  the game really makes.
- `[functions] banked = [0x82FA, 7]`: asset `$73` (Game Over + password), reached only by the RET-jump at
  `$2148` (see Game Over below).
- Idioms the engine handles for this game (details in `engine.md`): `push hl ; ... ; ret` computed jumps
  (`trace_ret_jump`); push-continuation calls whose continuation is a separate function entry (main loop
  `ld de,$0429 ; push de ; jp (hl)`); a path-dependent push before `jp (hl)` (`$3D50 jr z,$3D60` skips
  `$3D59 push bc` but both paths reach `$3D6A jp (hl)`: `G_AMB_*`); cross-block `push target ; ... ; ret`
  (`$215F`: `ld hl,$23E4 ; push hl ; call $1E2D ; ... jp z,...`, the four direction bodies end in plain
  RETs `$2233 / $22CD / $235A / $23E3` that "return" into `$23E4`: `ret_dataflow`); `ld hl,$1B74 ; push
  hl ; ... ret c` (constant RET target registered by discovery).
- The main loop re-enters with `ld sp,$DFF0 ; jp $2749`, so C recursion grows with every state change (no
  overflow seen; watch long sessions).
- Recompiled vs `--interp` (`SMS_FIXED_R`) after 30000 frames: ~10 RAM bytes differ (frame counters
  `$C007 / $C83A`, stack, one animation byte) = interrupt-phase drift.
  `Tools/lockstep.sh` therefore ends in DIFF: once the counters are one apart every later hash differs
  (from frame 180 on). Compare `--dump-frame` RAM / VRAM of both builds instead: only those bytes, the
  stack and the sprite table (`$3F00`) should differ.

## RAM and ROM facts

- **Modes** `$C802` (every store is a constant): < 5 title; 5 New Game witch scene; **6 overworld**; 7
  side-view dungeon and the New Game start area (stored only at `$1DD3`); 8 top-down dungeon (only at
  `$1D96`); `$0A` boss fight (`$18A0` top-down, `$145D` side-view); `$11` cave room (person / shop); `$13`
  Game Over. Mode 6 is set already on the title, so "a game runs" needs more than the mode.
- VDP: the game sets reg 0 `$06` -> `$26` (left column blank: the overworld display) -> `$66` (status-bar
  hscroll lock); reg 1 `$E2` constant. The IRQ writes regs 8 / 9 from `$C809 / $C808` only while `$C80C &
  $7F` (`$0718`). Reg 8 shadow `$C057`, reg 9 shadow `$C058`, reg 2 shadow `$C051`.
- **Overworld** = 13 x 14 screens, columns A-M, rows 1-14. `$C80D` = screen = row * 13 + column; a scroll up
  subtracts 13. Password start L14 = 180 (`$B4`, set by `$2028`); New Game uses 182 (`$B6`, `$1309`) = the
  side-view start area, not a grid screen. `$C814` = scroll direction (set at a screen edge, `$3E00` etc.;
  `$3D18` jumps to `$406B` while non-zero). When a scroll starts every sprite is parked at Y 192 for one
  frame (the hero "vanishes" for a frame: original).
- **Assets**: `$0E0B(code)`: bank = code >> 4, pointer = word at `$8000 + (code & 15) * 2` of that bank.
- **Screens / rooms**: screen -> room table `$15890` (asset `$59`, 183 bytes; only read at `$1918`), room
  records `$15947`, 7 bytes, copied to `$CAD0-$CAD6`: 0 layout id, 1 entrance reveal type (`>> 3`, via
  tables `$2417` / `$24A0`; reveal = `$1E3B`), 2 **entrance cell** (row * 15 + col), 3 cave id `$CAD3` (0 ->
  `$AE`), 4-5 ?, 6 **entrance metatile** (placed at cell byte 2 when the entrance is open). Layout id <
  `$5B`: bank 3 `$C000 + id * 180`, else bank 4 `$10000 + (id - $5B) * 180` (15 x 12 metatiles -> RAM
  `$CA00`).
- Per-screen area: asset `$5D` = table `$15E48 + screen` (bank 5 `$9E48`): low nibble = area id `$C819`
  (0 = the previous screen's), high nibble = progress patch index. `$1A77[id]` = palette asset (+1 = the
  area's tiles for VRAM `$2E00`).
- Overworld metatile m = 4 tile numbers at RAM `$CC00 + 4 m` (TL TR BL BR, tile 256 + n, palette 0: `$0E34`
  with `$C047 = 1`). Terrain `$D000[metatile]`: 0 openings (caves, houses), 1 ground, `$40` / `$80` = needs
  the hero's terrain level `$C817` (4, or `$40` / `$80` with items), `$FF` never; the entrance metatile counts
  as 0 (`$2CF3`). Cell (row, col) = hero `y = 8 + 16 * row`, `x = 16 + 16 * col`.
- **Full screen load** `$1978` -> `$1BD8`: VRAM `$2000` <- asset `$D0` (4-plane RLE `$038F`: per plane
  n < `$80` = n literal bytes, n >= `$80` = the next byte (n & `$7F`) times, 0 = end; every 4th byte),
  metatiles `$CC00` <- asset `$84` (`$160` B), terrain `$D000` <- asset `$8B` (RLE `$1AAA`: (last low
  address byte, value) records, 0 = end), `$D000 = $80`; if `$C84C`: VRAM `$2780 / $28E0 / $2AE0` <- asset
  `$8D` (`$60 / $100 / $80` B), metatiles `$CCD8 / $CD14` <- asset `$8E` (`$18 / $20`), terrain <- asset
  `$8F`. Then `$1A3D` / `$1A80` (area: palette `$1A77[id]`, VRAM `$2E00` <- asset `$1A77[id] + 1`, metatiles
  `$CD60` <- asset `$1ABB[id]` (`$2A0`), terrain `$D058` <- (asset `$8C`)[id] RLE). **`$C84C` = 1 for
  screens whose layout id >= `$53`** (set by `$1BC5` when walking in; the full load only reads it). Area 0:
  walking in (`$1A1D`) keeps the loaded set and sets `$C819 = 0`; a full load (`$1A3D`) takes the left
  screen's. Progress patches `$1AC4`: high nibble of `$CAD9` (= `$15E48[screen]`) -> table `$1B03` (4
  entries: L12, K6, J7, C8): a mask byte vs `$C845`, then (cell, metatile) pairs up to `$FF`. The load sequence: display off, `$C819` ~20 frames
  later, area metatiles / terrain ~30, `$CA00` ~85, display on, palette fade-in ~110.
- **Hero** = object `$C100` (`+1` y, `+2` x, `+5` last facing, `+$10` facing: `$01 / $07 / $85 / $83`, bit 7
  = vertical). Poking `$C101 / $C102` breaks movement: walk instead. Sword objects `$C120 / $C140` (type
  `$84` while hitting; box `+$16..+$19`). Enemies from `$C160 + 32 n` (13 slots), `+$15` HP, `+$1A` gold
  drop type, `+$1F` hit cooldown.
- **Movement**: pad `$C806` held / `$C807` pressed (`$0DBB`); `$0DCA` turns 4 bits into 9 directions
  `$C801` (table `$0DDB`: 0 DL, 1 L, 2 UL, 3 D, 4 none, 5 U, 6 DR, 7 R, 8 UR). Dispatch `$3D40-$3D6A`
  (`$3D64` sets `(ix+5)` before every step) -> handlers `$3D6B` (overworld: all left inputs `$3D8F`, all
  right `$3E06`, D `$3E8E`, U `$3E49`, none `$3F0E`; 9 more for other modes incl. diagonal handlers
  `$40C9..$413B`). A direction change is accepted only on an 8-px line (`(ix+$10)` bit 7 + `(ix+1) & 7` /
  `(ix+2) & $0F`); walls are tested when a new 16-px cell is entered (`$2D06` + `$2D01` cell offsets); 1 px
  per frame. The four handlers share the tail `$3ED3` (animation, `$322C / $3425 / $3766`); the sword takes
  its direction from the hero's sprite frame `$C103` (`$4799`, table `$4817`), which the tail updates at
  once only when `(ix+$10)` differs from `(ix+5)`.
- **Cave entry** (all four step handlers end in `$3DC7`): mode != 9, y & 15 = 8, x & 15 = 0 and `$2D06(0)`
  = 0 (an opening) -> `$C813 = 1`, `$C802 = $11`, `+$1D = $FF`, `+$1E = 0`.
- **Power / gold**: power `$C836` (BCD) / max `$C839`, sub-units `$C81A` 0-6 (the hero dies at the NEXT
  touch once both are 0, `$41D5`). Gold = 3 BCD bytes `$C83F-$C841` in TENS (`$C841 = $50` shows 500), max
  `$C842-$C844`; bank 7 `$9482` gold -= BC, `$94A7` gold += BC (only Dina). Sword level `$C848` (1 / 3 / 6),
  shield `$C849`, crystals `$C847` bits 0-6, progress `$C845`, `$C846`, `$C84A / $C84B`, `$C83E`, `$C86E`,
  `$C86F-$C878` (bought / done bits).
- **Hero contact** (object `$C100`, `+$1F` = hit timer): handlers `$4178` overworld, `$4563` side view (mode
  7), `$474A` vertical dungeons (mode 8); what each does: `golvellius-plus.md` NO KNOCKBACK.
- **Damage**: `$33BC` = sword contact (`$C80F` = 4 = the sword): damage only when the enemy's `+$1F` is 0,
  then `+$1F` = 11; it counts down ONLY while the sword touches (`$33D4`), otherwise the hit only knocks back
  (`$3402`). So a leftover count swallows the next swing ("every other hit only stuns"); holding the sword
  out = a hit every 12 contact frames (sound `$28`). Other objects use `+$1F` as their own timers (`$41C2`,
  `$4599`, `$4772` set `$38` / `$20`; bosses bit 7 at `$4520`). Damage amount `$33EE` (`ld e,a`: sword level
  or table `$3421` for enemy types `$50-$5F`). Damage taken `$37D8`: table `$3697[$C80E]`, negative = power
  sub-units lost (shield applied at `$3804`), positive = healing. Enemy gold `$35DC`: `ld e,(ix+$1A)` ->
  table `$3621[e]` (BCD tens, `$FF` none) added at `$35EA`, capped at the max at `$3604`. Swing starts `ld
  a,4 ; ld ($C120),a` (sound 4) at `$3F45`, bank 1 `$43AC`, `$4678`. Collision `$34B0 / $34C0` tests the
  sword box at `$3509` for every enemy, overworld included.
- **Gold halving on continue**: asset `$79` = bank 7 `$8014` halves the BCD gold digit-wise. LAST GAME
  CONTINUE runs it at `$1334` (`ld a,$79 ; call $0E0B ; ld de,$1377 ; push de ; push hl ; ret`), PASSWORD
  CONTINUE at `$136D` (`... ld bc,$1377 ; push bc ; jp (hl)`). The password stores the full gold (`$83E1`).
- **Caves** (bank 7 `$8E17`): cave id < `$10` dungeon (0 = the start house L14); `$10-$4F` content =
  `$8CDA[id >> 4]` (1 Randar power for gold, 2 Enny power for gold, 3 Winkle = password, 4 Dina gold for
  power, 5 L14 start house, 6 L14 after a Game Over); `$50-$AF` `$8C8F[id]` = people with advice (text
  `$967C[code]`); `$B0-$F7` `$8C8F[id]` = offers `$28` potion of life (power), `$29` bible (gold max), `$2A`
  crystal, `$2B` sword, `$2C` shield, `$2D` pendant, `$2E` boots, `$2F` ring that breaks rock, `$30` ring for
  the old woman (free), `$31` herb Mea, `$32` magic mirror, `$33-$35` the old woman. `$C168` = the content.
  Price `$8D87 + (id - $B0) * 2` = digits `[hi & 15][lo >> 4][lo & 15]` x 100 gold (`$9155` compares; high
  nibble of the 2nd byte = crystal number - 1). Bought (`$9456`): n = id - `$B0` minus the herb caves
  before it (list `$944A` = exactly the 11 herb caves, never marked), bit n & 7 of `$C86F + n / 8`.
- Only L14 has no cave entrance (record `05 01 00 00 00 00 00`): `$1F75` makes it cave `$AE` (content 5:
  the old man's sword + boots after the start area) or, once `$C86E` is set, `$AF` (content 6: "thou died
  ... another chance"), scripted.
- Places: Winkle (password) M2 E4 A7 J9 L9 F10; Dina G1 J2 C3 A8 H14; first crystal cave L13 (`$B1`, 1000
  gold); dungeon entrances K13 Despa (1), J10 Rolick (2), K1 Bachular (3), I13 Fosbus (4), B11 Warlic (5), D5
  Crawky (6), G7 Haidee (7), D2 Golvellius (8). Boss names: bank 7 `$933C` (file `$1D33C`).
- **Text** (interpreter bank 7 `$8EC8`, pointer table `$967C`, `$66` real entries; area `$9748..$B7BF`, no
  unused space): letters ASCII, `$FF` new line, `$F0` new page, `$F1` wait, `$F2 a b` yes / no, `$F4 w`,
  `$F5` end, `$F6 w` call (return in `$C169`), `$F7` return, `$F8` gold, `$F9 w` if NO goto, `$FA w` the
  cave's deal (Randar / Enny / Winkle's password / Dina) else goto, `$FB` boss name, `$FC w` price, `$FD w`,
  `$FE w`. Font: A-Z, `$00` space, `$5B` / `$2C` '.', `$5E` ',', `$5D` '!', `$5C` apostrophe, `$5F` '?',
  `$CD` '-', `$DF-$E8` '0'-'9'.
- **Password**: generator `$83D6` (bank 7) collects `$C86F-$C878`, gold, `$C845-$C847`, `$C839`, `$C84A /
  $C84B`, `$C849`, `$C83E`, `$C848`, `$C817` into `$C1B0..$C1C3` (byte 18 = `ld a,r` + `$C836` = salt,
  byte 19 checksum `xor $A5`), XOR-encrypts, `jp $852B` (`$8536`) = 32 five-bit symbols at `$C170..$C18F`.
  **No position**: every password start is L14. Run by Winkle's `$FA` (bank 7 `$90EF`: `$C16B == 4` ->
  `ld hl,$3D0C ; call $8336`) and the Game Over screen (asset `$73`, not when `$CAD7` = 0). Symbols
  (`$8554`): `YAZB2C3D4P5F6G7H8WUJKLXNOEQRSTMV` (symbol 0 = Y). Password screen: `$85F6` clears the buffer,
  input loop head `$8620`, `$C16E` = grid selection (0-`$23`; `$21 / $22` arrows, `$23` enter: `call $8479`
  decodes), `$C16F` = position, `$87A7` draws a symbol.
- **Title flow**: button 1 -> NEW GAME / CONTINUE -> LAST GAME CONTINUE / PASSWORD CONTINUE (both buttons
  select; Start does nothing on the SMS). New Game = `$12C8` (progress cleared, mode 5, screen `$B6`; also
  LAST GAME CONTINUE when `$C817` = 0, `$131B`). LAST GAME CONTINUE continues the game still in RAM (after
  a Game Over) at L14 (`$13DE`).
- **Game Over**: `$212B ld hl,$2149 ; push hl ; ld a,$73 ; call $0E0B ; push hl ; ...; $2148 ret` = a
  RET-jump to asset `$73`'s routine (bank 7 `$82FA`: GAME OVER + password once `$CAD7` != 0) whose RET
  resumes at `$2149`. Reset button: port `$DD` bit 4, polled by the IRQ `$060F` -> `$0405` (no RAM clear;
  `$0114` rewrites all VDP registers, then the title).
- **Frame counters** `$C007 / $C83A` are 8-bit (`$062F / $065F`): the game has no play-time clock.

## Sound

- Sound start `$77A6` -> `$77B6` (bank 1 driver, RAM `$C600-$C64F`): record = bank 2 `$82FF[n]`, byte 0 =
  track count (bit 7 = an FM version follows inline after a 2-byte pointer to the PSG version; chosen by
  `$C646` bit 7 = FM unit found at boot, `$00D0`), per track a structure number (`$7891`, 10 structures
  `$C64B + $26 n`) + 9 (PSG) / 11 (FM) bytes copied into it. Structure +0 status (0 idle; **bit 6 =
  protected**: `$7825 bit 6,a ; ret nz` refuses the WHOLE new sound; bit 5 = `$74AA` mutes the other
  outputs; track command `$90 xx` sets it), +6 output channel (FM 0..8 when FM), +`$14` sound number.
  Sounds `$01-$20` songs / jingles, `$21`+ effects (structure 6).
- FM output stage `$6F20` writes all channels every frame from shadow buffers `$C638..` (one routine, IX =
  `$C77B`); the frame update is `$6DEF`.
- Sound `$35` = the big enemies' death sound (bank 1 `$6523`): FM version 1 track, structure 6 status
  `$61`, 128 frames; PSG version structure 6 `$01` + structure 5 `$63`, 65 frames. So on FM every effect is
  refused for ~2 s; Western consoles (PSG) play them. Other protected effects: `$24 $25 $2B $34 $37 $3A`.
  This is why the PC build defaults to PSG (SOUND CHIP).
- Sound `$0E21` = play sound A from any bank (`ex af,af' ; ld a,($FFFF) ; push af ; ld a,2 ; ld ($FFFF),a ; ex af,af' ; call $77A6 ; pop af ; ld ($FFFF),a ; ret`);
  `$7774` = stop all (statuses of the structures at `$C64B` + `$26 n`, n < 9, cleared; the outputs muted). The bank 2 table `$82FF` has sounds 0-58 (`$3A`).
- Overworld music `$19EE`: song = table `$1A15[$C848 + $C849 - 1]` (8 entries `$20 $19 $19 $06 $0C $06 $0C
  $03`, 5 songs), started via `$77A6`.

## Plans and findings (not built)

- Spell check of all the game's text (user, 2026-12-13; some time). Known: a hint says "DESPA CAVE" for
  "DESPA'S CAVE" (the font has an apostrophe, `$5C`).
- **Possessive names as a BUG FIX option** (user, 2026-12-15; do it the next time the Golvellius Plus patch is
  worked on, not before): fix texts like "DESPA CAVE" -> "DESPA'S CAVE" (same for the other cave / boss names,
  e.g. FOSBUS' CAVE) as a BUG FIX entry in the options, default OFF like every option. These are longer than
  the original, so they are not the same-length `k_typo` fixes (`golvellius-options.md` "TEXT FIXES"): they
  need room in the text (re-pack / shorter wording) or a DrawString hook. First list all affected texts (the
  "read all 101 cave texts, nothing else" check there did not count missing apostrophes).
- Font swap (Pristine Bold, ON / OFF) in Golvellius Plus too (`phantasy-star.md` "Plans").
- **Cave backtracking** (Alianger's "cave scrolls left"): his patch rewrites 171 bytes of the side-view
  scroll code at `$28EB`, adds 327 bytes at `$7EA9` and clears bit 6 in ~30 bytes of the bank-5 cave tables
  (`$40 -> $00`, `$C0 -> $80`, e.g. `$14147..$15049`, likely a per-screen "no scroll back" flag). The engine
  has no left scroll at all: a real new feature.
- **New hints** (Alianger's rewritten hint texts, 13 texts) and his boss / enemy tweaks: not wanted as patch
  files; only as own code if the user asks. His "facts" PUSH -> HIT the blue rock and INVISIBILITY ->
  INVINCIBILITY are not provable from the code yet; EAST -> SOUTH is wrong (the I11 speaker is inside the
  swamp's north part, area 4).
- Dungeon markers: the per-row low bits of the dungeon layouts (enemy waves?); browsing visited dungeons
  from the MAP page outside a dungeon; free turning / a diagonal sword.
- Ichigobankai / LemFliggity's SRAM hack is recommended for playing on other emulators; it is Z80 code and
  cannot run in our build. (It stores the same password data + screen + hero position in cart RAM page 0,
  `$8000`, one save written at Winkle; removes the Game Over password; `$3129` = enemies per screen.)
