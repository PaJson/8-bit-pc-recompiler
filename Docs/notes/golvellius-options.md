# Golvellius: HUD and options

The PC build's options (`Common/sms/Golvellius/gv_qol.c`, hooks in `Games/sms/golvellius/game.toml`).
Every default is the original game. Settings: `gv_qol.ini` in the game folder (or `$GV_QOL_INI`), written
when the HUD closes (not with `SMS_NO_SAVE`), in the menu's order (one option table: `options-spec.md`). RAM / ROM facts used here are in `golvellius.md`.

## HUD

- Menu pages (the scheme of `options-spec.md`): MAP, MULTIPLIERS (GOLD DROPS, DAMAGE DEALT / RECEIVED, DINA'S PAYOUT), TRAVEL (OVERWORLD SPEED, CAVE DOWN SPEED, MAP TELEPORT), HELPERS (SWORD REACH, EASY CAVE ENTRY, PASSWORD SAVE SLOTS), CHEATS (KEEP GOLD), FIXES (TEXT FIXES, MAP FIXES, SWORD HIT FIX), DISPLAY, SOUND, then CONTROLS. DISPLAY = SIDE PANEL, FAST
  FORWARD, DUNGEON MAP, CAVE INFO.
- Keys and pad: `engine.md`. Pad Start = the console's Pause; X / Y (C / V) = save slot; F2 / pad R1 = side
  panel.
- The Golvellius Plus build: the patch's own options (fixes, speeds, KEEP GOLD, multipliers) are set only
  on the ROM's OPTIONS page; its menu has MAP TELEPORT on TRAVEL,
  the usual DISPLAY page, no MULTIPLIERS page, and PASSWORD SAVE SLOTS is hidden and off. `plus_rom()`
  detects the patch by its ID block (bank 16 `$8000` "GOLVELLIUS PLUS\0", format 1, level >= 7). See
  `golvellius-plus.md`.

## Game and DISPLAY options

Same names, values and order as the Golvellius Plus OPTIONS page where both have an option.

| Option | ini key | Values |
| --- | --- | --- |
| TEXT FIXES | `text_fixes` | off / on |
| MAP FIXES | `map_fixes` | off / on |
| SWORD HIT FIX | `sword_hit_fix` | off / on |
| SWORD REACH | `sword_reach` | off / 4 / 8 pixels |
| CAVE DOWN SPEED | `cave_down_fast` | 1X / 1.5X / 2X (0..2) |
| OVERWORLD SPEED | `overworld_speed` | 1X / 1.5X / 2X (0..2) |
| EASY CAVE ENTRY | `easy_cave_entry` | off / HALF / QUARTER (0..2) |
| KEEP GOLD | `keep_gold` | off / on |
| FAST FORWARD | `fast_forward` | x0.5 / x1 / x2 / x4 (default x4) |
| SIDE PANEL | `side_panel` | off / on (`golvellius-maps.md`) |
| DUNGEON MAP | `dungeon_map_whole` | explored part / whole dungeon |
| CAVE INFO | `cave_info_all` | entered caves / all caves (spoiler) |
| PASSWORD SAVE SLOTS | `remember_password` | off / on |
| DINA'S PAYOUT | `dina_2600` | 150 gold / 2600 gold (Alianger's value) |
| MAP TELEPORT | `teleport` | off / visited screens / password caves (0..2) |

- **TEXT FIXES**: our own 5 same-length typo fixes, found by their original bytes at the first start
  (`k_typo`): text `$03` PASSWARD, `$24` "THOU GOLD THE", `$2B` "GO GOLD MORE", `$2F` "HELP THEE GOLD" (GOLD
  -> FIND), credits "DESGINED" (bank 15 `$BC5B / $BC5C`, file `$3FC5B`; space = '@'). Bank-7 bytes: `$99AF`
  O; `$A1E6-8`, `$A665-7`, `$AA24-6` F I N. "PASSWORD" also exists on the password screen, so only the
  original word is searched. The user read all 101 cave texts, intro and ending: nothing else (archaic
  grammar left alone; "PROGRAMED" kept).
- **MAP FIXES** (the SMS Power bug fix): screen 54 = C5 used room 142 (a copy of E1) instead of its own
  unused room 126: record 126 byte 0 (`$15CB9`) `$8E -> $7E`; screen 46 = **H4** (record 175, `$15E16`)
  byte 6 `$94 -> $2B` = the right cave graphic. Patched live in the in-memory ROM (the table is read at every
  screen change).
- **SWORD HIT FIX**: the swing hooks `gv_sword_swing` (`$3F45`, bank 1 `$43AC`, `$4678`) count swings;
  `gv_contact` at `$33D1` (`ld a,(ix+$1F)` in the contact routine `$33BC`, used by the shared enemy code
  `$5235 / $524A` and the big enemies `$64EF / $6529`): the first contact of a new swing with enemy slot n
  starts with the cooldown at 0; later contacts of the same swing and a held sword keep the 12-frame
  rhythm; no other object is touched (Alianger's "clear all 13 `+$1F`" would disturb objects that use it as
  a timer).
- **SWORD REACH**: `gv_sword_reach` at `$3509` (the sword-box test of the collision routine every path to
  `$33BC` calls first): the active sword's box (`+$16..+$19`) is widened by 4 / 8 px on every side whenever
  the game has rewritten it. Works on every enemy, overworld included.
- **CAVE DOWN SPEED**: the top-down cave hero handler does `$4641 ld hl,$466B ; add hl,de ; ld a,(hl) ;
  $4646 call $2F34` (E = `$C801`; `$2F34` = velocity `(ix+6..9)` = unit vector `$2F93[dir]` x speed `(ix+4) &
  $3F`; bit 6 / 7 = x3 / x8); the hero is created with speed 2 (`$45CF`). `gv_cave_down` at bank 1 `$4646`
  sets `$C104` = 3 / 4 for down-left, down, down-right (0 / 3 / 6), else 2. The boss arena (mode `$0A`) has
  its own handler (unchanged).
- **OVERWORLD SPEED**: `gv_step` at `$3ED3` (start of the step handlers' shared tail, `ld a,(ix+$10)`), mode
  6, no scroll: an extra step = the dispatch `$3D40..$3D6A` redone in C (handler `$3D6B[$C801]`, `(ix+5) =
  (ix+$10)`, A / F `$42` / BC `$3D6B` / HL as there) + `call_by_address(handler)`; the handler jumps
  to `$3ED3` again (this hook, nested), whose RET is the real return, so the hook returns **2** (end
  the function without the tail). 1.5X alternates 1 / 2 steps, so 12 frames = 12 / 18 / 24 px exactly. The
  first step's `(ix+5)` is kept and put back before the tail, else a turn in the first step was never seen
  and the sword swung the old way for up to 8 frames.
- **EASY CAVE ENTRY** (same hook): on every step in mode 6 without scroll, the nearest entrance point (and
  the other one when exactly 8 px off on an axis); only if this step brought the hero closer and his
  previous position was within 16 px on both axes: snap onto the point, then the game's own entry writes
  (`$2D06` via `call_game`). HALF = in line with the point on one axis; QUARTER = up to 8 px off on both
  (a quarter of the hero over the entrance). A 4-px step is pointless: the hero turns only on 8-px lines,
  so across his walking direction he is always 0 or 8 px off. The previous position is reset when the
  mode is not 6, during a scroll and at a teleport, so walking out never re-enters.
- **KEEP GOLD**: `gv_keep_gold` at `$1334` / `$136D` (`ld a,$79`) skips the halving and resumes at `$1377`.
- **DINA'S PAYOUT**: `gv_dina` at bank 7 `$914C` (`ld bc,$0015`, gold in BCD tens) loads `$0260` instead.
  Capped at the gold max like any gold.
- **MAP TELEPORT**: on the MAP page, zoom a screen (confirm), confirm again asks "TELEPORT TO xx?", confirm
  = go (the menu closes), an arrow or back = no. Visited screens, or only visited password caves (magenta corner on
  the map and the panel's world map). `gv_frame_top` at `$0435` (main loop head; only on a still
  overworld: mode 6, VDP reg 0 bit 5, no scroll): `$C802 = 6`, `$C80D` = target, **`$C84C` from the
  target's layout id**, then `call $0D1A ; call $1978` (as `$042F`). The whole load (display off ... fade-in)
  runs inside that `call_game`, with frames and the frame hook running; `tp_place_tick` puts the hero the
  frame the display comes back on, at the free cell (attribute `1..$C817`, not the edge, not the entrance
  itself) nearest to the entrance cell (room byte 2; screen center if no cave), below preferred.
- Removed (in git history): 8-WAY WALKING (user: felt random) and the options that applied third-party IPS
  files at run time (CAVE WALL TWEAKS, FREE CRYSTALS, NEW HINTS, the IPS reader `gv_patch.c`, the text
  re-packer `gv_text.c`).

## MULTIPLIERS page

0X..10X each (ini `gold_multiplier`, `damage_dealt`, `damage_received`), in the Plus page's order:

- **GOLD DROPS** `gv_gold_drop` at `$35EA` (resume `$3604`): the 3-byte BCD add repeated n times, carry =
  overflow -> the game's GOLD MAX cap.
- **DAMAGE DEALT** `gv_dmg_dealt` at `$33EE` (`ld e,a`; both damage paths meet there): scaled, capped at the
  enemy HP `(ix+$15)`.
- **DAMAGE RECEIVED** `gv_dmg_recv` at `$37D8` (`ld a,(hl)` of table `$3697`): negatives scaled (magnitude
  max 127), healing untouched.

## SOUND page

- **SOUND CHIP** PSG (original for Western consoles) / FM (ini `fm_sound`): the runner reports the FM
  unit only in FM mode; switched live by `gv_snd_update` at `$6DEF` (the driver's frame update). Why PSG is
  the default: `golvellius.md` Sound.
- **OVERWORLD MUSIC** AUTO / THEME 1-5 (ini `overworld_music`): `gv_ow_music` at `$19FE` (`ld a,(hl)` of
  table `$1A15`); themes `$20 $19 $06 $0C $03` = table indexes 0 / 1 / 3 / 4 / 7, "(LOCKED)" until sword +
  shield reach that index; a change restarts the song from `gv_frame_top`.
- **MUSIC / SOUND EFFECTS** 0..100 % (ini `music_volume`, `sfx_volume`): `sound_frame()` every frame: the
  outputs (+6) of active structures playing an effect (+`$14` >= `$21`) get the effect gain, all others the
  music gain (engine `fm_set_channel_gain` / `psg_set_channel_gain`, host mixing only). Songs use FM 0-4,
  effects structure 6 on FM 5.

## PASSWORD SAVE SLOTS (`gv_slots.c`)

Battery saves that keep the password system untouched (ini `remember_password`; off in the Plus build,
which has its own slots).

- `gv_pw_made` (observes the generator's `ret`, bank 7 `$8553`) saves the 32 symbols `$C170..$C18F`.
  `gv_pw_entry` (bank 7 `$85F6`, the buffer clear, resume `$8603`) fills the buffer instead; `gv_pw_loop`
  (input loop head `$8620`) draws them once with the game's `$87A7` (cursor `$C16F` per position, back to
  0). The game's own decoder then loads the progress.
- Slot 0 = AUTOSAVE = the working files `<save>.password / .gvmap / .gvcave`; slots 1-5 =
  `<save>.slot<n>.password / .gvmap / .gvcave / .info` ("screen n / time t"); `<save>.slot` = last and
  active slot. Nothing is written with `SMS_NO_SAVE` (the runner then has no save path).
- Where the password is made: Winkle's cave (mode `$11`, content `$C168` = 3) and Game Over. In Winkle's
  cave a line between picture and text shows the target slot; X / Y (C / V) change it; leaving the cave
  (or quitting there: atexit) copies the autosave into it (0 = nothing copied).
- Password screen: pre-filled from the slot used last (else any with a password); X / Y step through
  slots (buffer `$C170` rewritten, redrawn with `$87A7`). The game start from the password screen is seen as
  the input loop stopping for 2 frames and `$C80D = $B4` (mode is 6 already on the title); if the buffer
  equals the slot's password, the slot's files replace the autosave (old ones -> `<save>.bak.*`) and maps
  and password are reloaded.
- New Game (`gv_new_game` at `$12C8`): autosave -> `.bak`, emptied.
- The engine has one `hud_set_overlay` callback: `gv_map.c` chains its capture -> `gv_slots_overlay`.

## Test env vars and routes

- `GV_LOG=1` (`[gv] hit / touched / gold drop / overworld song / teleport`), `GV_TP_TEST=<frame>:<screen>`,
  `GV_MUSIC_TEST=<frame>:<0..5>`, `GV_SND_LOG=1|2` (2 = every change of a channel structure),
  `GV_SND_TEST=<frame>:<sound hex>,...` (at the next swing / main-loop pass), `GV_SLOT_LOG=1`,
  `GV_SLOT_KEYS=<frame>:<1 X|2 Y>,...`, `GV_TEST_GENPW=<frame>` (runs `$83D6` with interrupts off),
  `GV_PASSWORD=<64 hex>`, `GV_SPR_LOG=1` (overworld frames without a sprite near the hero),
  `GV_RAM_USE=<file>` (OR of RAM every frame, merged at exit), `GV_RAM_TRACE=<from>-<to>:<hex addr>+<len>,...`.
- HUD: `GV_HUD_OPEN=<frame>`, `GV_HUD_PAGE=<tab>`, `GV_HUD_KEYS`, `GV_HUD_OPTKEYS=<U D ...>`.
- Password route (the start screen is walled in by vines: random input never leaves it): `GV_PASSWORD` +
  `remember_password = 1` (via `GV_QOL_INI`), title presses A 300, D 400, A 450, D 550, A 600 / 640 / 680 /
  720 (more presses type "A"), L 850, A 950 -> L14. Or `--poke <f>:C814=01` = a forced scroll up.
- The user's first-boss password `CTUQ LGPF EZM7 LFL5 KQK2 L4A5 HUJQ 23PP` =
  `GV_PASSWORD=051D121A150D090B19021E0E150B150A141A14041508010A0F12131A04060909` (500 of 1000 gold).
- L13 crystal: password, `GV_TP_TEST=1300:167` (needs L13 visited + `teleport = 1`), Down 1520-1545, gold
  poke `C840=02 C841=00`, Left 2050 + A 2080 = WANT. Without teleport: `--poke 2000:C814=01`, R 2300, D 2330
  (in the cave ~2600), L 2920 + A 2950.
- Winkle F10: `GV_TP_TEST=1300:122`, Right at 1500.
- `--interp` does not apply insn hooks, so routes that need them (password pre-fill) cannot be lockstepped.
