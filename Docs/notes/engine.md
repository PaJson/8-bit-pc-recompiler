# Engine (recompiler and runner)

Our fork of mstan's `smsggrecomp` (`Recomp/smsggrecomp`, branch `sms-pc-recompiler` on `PaJson/smsggrecomp`):
what we changed and how it works now. The engine's own `CLAUDE.md` + `PRINCIPLES.md` are the rules for
working in it. Test methods and debug env vars: `testing.md`. Git workflow for engine commits: CLAUDE.md.

## Making a game

```text
python -I Tools/mkgame.py <slug> "<file in ROMs/<platform>/>" "<window title>" [--platform sms]
    [--template ps_reva|sonic1|sms_generic] [--hooks ps|none] [--auto-tables] [--qol-hooks] [--unrolled]
    [--byte-table ADDR:BANK:COUNT:PAGE] [--table-count ADDR=N] [--banked ADDR:BANK]
Games/sms/<slug>/build.ps1 [-Jobs N]    # recompile ROM -> C (generated/), build the exe (build/)
Games/sms/<slug>/check.ps1 [-Frames 20000] [-Press Tools\test_input\rand1.txt]   # headless, SMS_NO_SAVE=1
Games/sms/<slug>/play.ps1 [-Scale 3] [-Speed 1.0]    # saves in Games/sms/<slug>/saves/ (SMS_SAVE_DIR)
```

- The three scripts are the same in every game folder: wrappers of `Tools/game.ps1 build|check|play <game
  folder>` (the launcher runs `build.ps1`), which takes the ROM from `game.toml`'s `rom` and the exe name from the
  CMakeLists' `project()`. A change for all games goes into `Tools/game.ps1`; a game that needs another gcc level
  than O2 passes `-Optimization O3` in its `build.ps1` (`make_release.py` reads it there). `build` stops when the
  recompiler fails (exit code); `check` runs in `build/` (no ini) and shows the runner's timing, exec and stopped
  lines, dispatch misses, `[stack]` lines and crashes; `-Press` is relative to the current folder or the game
  folder. The script works in Windows PowerShell 5.1 (the launcher's `powershell`) and PowerShell 7, and puts the
  caller's folder and environment back (an old `check.ps1` left `SMS_NO_SAVE=1` set, so a `play.ps1` after it in
  the same terminal did not save).

- `--auto-tables` = PS only (`Tools/sms/ps_find_tables.py`); `--qol-hooks` adds the PS `[insn_hooks]`
  block found in the ROM; `--unrolled` registers unrolled block-I/O runs (Golvellius).
- `game.toml` `rom = "../../../ROMs/sms/<file>"`; `CMakeLists` default `SMSGG_ROOT =
  ../../../Recomp/smsggrecomp`. `mkgame.py` writes a header from the ROM (name, file, size, banks, CRC32,
  template). Every build is tied to its ROM's CRC32 (the exe refuses another ROM).
- **`cmake --build` does NOT regenerate** (build folders have `SMSGG_REGENERATE=OFF`): after a `game.toml`
  change run `build.ps1` (or `SmsRecomp.exe <rom> --game game.toml` in the game folder).
- `generated/` = the function bodies in 16 files `<prefix>_full_00.c` .. `_15.c` (whole functions in table
  order, about equal size), `_dispatch.c`, `_layout.c`, `_funcs.h`. The 16 compile at the same time
  (`build.ps1 -Jobs`, default 0 = one compiler per logical processor; the launcher's release build too): from
  an empty build folder on this PC (16 threads) PS Rev A 16 s instead of 69 s with one `_full.c`, Golvellius
  36 s instead of 155 s, PS Plus 45 s instead of 200 s; all compilers together peak at 2-4 GB. A part is as
  slow as its largest function (PS Plus: one 1.2 MB part is never-called code). The count is in three places
  that must match: `SMS_FULL_PARTS` (`recompiler/src/game_config.h`), `SMSGG_FULL_PARTS`
  (`cmake/SmsGame.cmake`), `FULL_PARTS` (`Launcher/release_build.h`). The recompiler deletes a stale
  `_full.c` and parts beyond the count. A config made by hand with `full_parts` 0 (the self-tests) gets one
  `_full.c`.
- Our hook code: `sms_add_hooks(<target> <Family>)` (`Common/sms/hooks.cmake`, included by the game's CMakeLists)
  compiles every `.c` of `Common/sms/<Family>/` and `Common/sms/Shared/` (option table, volume, panel box: see
  `options-spec.md` "PC overlay options in the code"); the release kit builds `libhooks_<Family>.a` from the same
  files, and `make_release.py` reads the family from that call. A new file in the folder needs no CMake change.
- Build folders store absolute paths: `tools/repair_moved_build.ps1 -Build <dir>` (run by every
  `build.ps1` / `Launcher/build.ps1`) repairs a moved one in place; its first build then recompiles fully.
- `Tools/sms/regen_all.sh <outdir> [slug...]` regenerates games into a scratch folder (passes ROMs as
  Windows paths: MSYS does not convert `/d/...` arguments with `[ ]`); compare two recompilers with `diff -r`
  (`SMSREC_EXE=<SmsRecomp.exe>` runs a copy kept from before the change). A change that leaves functions out:
  `Tools/sms/left_out.py` (none of them ran in coverage files, the other bodies unchanged). The generated C's
  largest functions, one function's Z80 code, duplicated code: `Tools/sms/gen_c.py sizes|func|dups <slug>`.

## Recompiler

### `game.toml` keys

- `[game]` `output_prefix`, `display_name` (window title `"<name> - recompiled"`), `platform` (`sms` /
  `gg`), `rom`; `[mapper] kind = "sega"`; `[ram_layout]` (optional per-game RAM addresses).
- `[hooks]` `on_post_reset`, `on_frame_pre`, `on_frame_post` = C functions of the game's hook code, called
  from the runner (`g_game_spec`).
- `[game] crc_mask_bank = N`: the generator also stores the CRC32 with 16 KB bank N filled with `$FF`; the runner accepts a ROM
  whose CRC32 or masked CRC32 matches (a patch with an optional import: Phantasy Star Plus, bank 44). The launcher matches ROMs
  the same way (`mcrc`) and adds the import (`add_fm_driver`).
- `[sound] fm_unit = true`: an FM unit is plugged in from power-on (before `on_post_reset`) and the ROM decides by its
  own `$F2` writes whether to use it (the Plus ROMs with SOUND = FM). Default: no unit (`fm_set_attached`).
- `[jump_tables]` `addr`, `bank`, `count`, optional `page` (>= 0 = a 256-byte **byte table**: target =
  `(page << 8) | byte`). `bank` = the bank mapped at the table: **-1 for fixed-slot targets**, the slot-2
  bank otherwise; a wrong bank makes bogus `func_XXXX_bN` copies. A table in slot 2 may point into slots
  0 / 1 too: those targets are registered as fixed (`main_sms.c`; Golden Axe Warrior's room scripts). At most
  256 tables and 128 `[insn_hooks]` (`GC_MAX_JT` / `GC_MAX_IH`): more is a load error (it was a silent cut at
  64).
- `[functions]` `extra` (entries), `banked = [addr, bank, ...]` (entries in a slot-2 bank), `blacklist`,
  `inline_text = [addr, ...]` (see "Text behind a CALL").
- **Tables the recompiler finds itself** (since 2026-12-25): name the helper that jumps, not every table.
  `inline_table = [0x0020]` = the table stands behind the CALL / RST (`rst $20 ; dw a0, a1, ...`, Wonder Boy III);
  `hl_table = [0x0008]` = HL is the table (`ld hl,TBL ; rst $08`, also `ld hl,TBL ; jp $0008`, Ys; a table counted from 1 is seen or listed
  from its entry 1). List there, too, a routine that takes a table and hands it on (Ys' menus);
  `ix_table = [0x26]` = an object keeps the address of its table of states at (ix+d) (`ld hl,TBL ; ld (ix+d),l ; ld (ix+d+1),h`).
  Each table ends at the index's mask, its first target, known code or the next table; one listed in `[jump_tables]` keeps the count
  given there (data behind it can look like entries). `SMSREC_TABLE_LOG=1` lists all with the reason for their end: read it once.
  "HL is no constant" there = a table that comes from elsewhere (over the stack, out of a list): find it and list it. Tables that stand back to back need
  their counts: read too far in the first pass, one registers data as code. A routine reached through a table starts with the bank its place had mapped in slot 2.
- `[game] region = "export"` (default: none): a console sold outside Japan returns the levels a game puts on the controller pins with
  port `$3F` (`glue_set_export`). Set it for every new game that has `out ($3F),a`; the older games keep the old answer (none, like a Japanese
  console) because their FM unit tests rely on it.
- `[mapper] slot2_bank = N`: the bank that code in slots 0 / 1 expects in slot 2 where it does not map one itself (Ultima
  IV: 2). Calls into slot 2 of an unknown bank are then taken to go there and registered; the generated call still
  checks the live bank, so a wrong guess only makes an unused function. `SMSREC_DEFER_LOG=1` lists the calls whose
  bank is unknown.
- `[insn_hooks]` `addr`, `func`, `resume`, optional `bank`: at that instruction the generated code calls
  `int func(void)`. **0** = run the original instructions; **non-zero** = continue at `resume` (original
  instructions skipped); **2** = return from the current C function at once. **Result 2 does not pop the
  Z80 return address**: a hook that stands for a RET must do `g_z80.sp += 2` itself (`mw_step_gate`).
  An `addr` that is no instruction start of a recompiled function is an error (`[cg_emit] ERROR: ... hook
  NOT applied`). Hooks read / write `g_z80` and memory (`sms_runtime.h`, `z80_ops.h`). Not applied in
  `--interp` or the hybrid interpreter.
- Hook code that runs game routines uses `call_by_address(addr)` (push a dummy return address first when
  the routine is a generated function that pops it) or `call_game`.

### Idioms the analysis handles (`function_finder.c`, `code_generator.c`)

- Mapper writes `ld hl,$FFFx ; ld (hl),n|a` (`BankState.hl_known`); a `jp` / `jp cc` that crosses a 16 KB
  slot is an external tail jump (its target registered as a function, also for `jp cc`).
- Bank state starts with the function's own slot known (`bankstate_init`): its explicit bank, or for a fixed
  (-1) entry the reset mapping (slot 2 = bank 2: it is read from there, and the dispatch runs it only then).
  Before, a slot-2 routine registered with bank -1 (Sonic 1's `[jump_tables]` `$2AF6`) could not resolve its
  own calls into slot 2: they went to `call_by_address` and missed at run time, or were registered only by
  luck (Sonic 1 `$BB84` -> `$BCA5` through bytes decoded as code that wrote bank 2 first in address order).
  Sonic 1 gained 17 functions, Sonic 2 lost 5 of its run-time misses.
- Known imprecision, harmless now: `jp T` to a label of the same function after an unrelated push can be
  taken as a computed call (PS `$10E1 jp $10E7` after `push hl` at `$10D7`), which registers T as an entry;
  nothing calls it, so it is left out (see below).
- **Pagers** (`detect_pager`): a routine that writes the mapper and returns counts only if its
  straight-line walk reaches an unconditional `ret`; an instruction that loads A unpredictably (`ld a,(nn)`)
  makes A unknown until a constant load, and a mapper write of an unknown A cancels the pager.
- Continuations: `ld rr,cont ; push rr ; jp T` = a call to T with continuation; `ld hl,cont ; jp T` where
  `T: push hl` (`trace_trampoline_call`: PS sound driver `$851C`), but not when T's straight-line code pops
  that word again itself (`pops_pushed_word`: a saved register, e.g. PS `LABEL_3A68` `push bc ; ... ; pop bc ;
  djnz ; ret`, so `ld bc,$0918 ; jr $7CF7` is a tail jump, not a call returning to the count); `ld de,cont ; push de ; call F` where F drops its own return
  (`trace_push_call`: PS LABEL_787B `pop hl ; ret`), unless F is proven to return normally
  (`returns_normally`: every path ends in a RET at depth 0 and every routine it calls is proven the same way;
  anything unclear, e.g. a pop at depth 0, a computed jump, a mapper address, slot-2 code of an unknown bank or
  recursion, keeps the old reading). Without that proof the pushed word, often a data pointer (`ld hl,text ;
  push hl ; call print`), was traced as code: Golvellius C -10 %, PS Plus -5 %, Sonic 2 -35 %, the fall-through
  gaps of Golvellius and PS Plus went to 0 (`SMSREC_OLD_PUSHCALL=1`: the old reading, for comparisons). A
  jump to ANOTHER function while this function's own
  constant continuation is on the stack = a call with that continuation (`trace_tail_jump_cont`, MW sound
  driver `$8F60`). Continuations must be < `$C000`.
- Computed jumps: `push hl ; ... ; ret` and `push target ; ... ; ret [cc]` (`trace_ret_jump`, a RET
  reachable without the push stays a plain return at run time); cross-block `push target ; ... ; ret`
  through the forward stack-shape dataflow `ret_dataflow` (only on a complete trace; claims only when all
  paths agree; a RET with a non-constant target only when no path goes through a "callee dropped its
  return" edge and the pushed register is set in the push's own block).
- **Routines that change their caller's stack** (`StackFx`, `ff_stack_fx`: a symbolic walk over all paths of the
  routine). FX_KEEPS: it stores its own return address and jumps there later (a task pauses: Ultima IV `$0B19`); the
  address behind each CALL becomes a function, and code behind a CALL that never comes back is not traced there.
  FX_TAKES: it returns with its CALLER's return address taken off the stack (`$0AA5`; the same shape as a callee that
  removes one argument): the call expects SP 2 higher. FX_LEAVES: it returns with words left on the stack (`$07CE`, the
  old bank): SP lower. No other game of ours has any (their generated C did not change by a byte).
- **Text behind a CALL**: `call PRINT ; db "text",0 ; next`: `inline_text` names PRINT (a `jp PRINT` stub is found by
  itself); the trace and the C go on behind the 0.
- `push rr ; ... ; jp T` with a value from this routine that is no constant, T proven to return (`ff_returns`): T's RET
  goes to the pushed address (`trace_pushed_ret_jump`: Ultima IV's shops, `push hl ; ... ; jp $54CE`). `SMSREC_PUSHJP_LOG=1`
  lists every candidate.
- A function that begins with `ld sp,nn` (a main loop other routines jump to) calls `sms_sp_reset`: see "Runner".
- A new runtime function that the generated C calls: declare it in `runner/include/sms_runtime.h` and use it in the
  release's smoke test ROM (`Tools/make_release.py` `smoke_rom`); developer builds do not show a header the release lacks.
- A path-dependent push before `jp (hl)` (Golvellius `$3D50`): the push records SP in `_ccsp_<jp>` and the
  jump is a computed call only when SP matches (`G_AMB_*`); other path-dependent forms print a WARNING.
- Backward push / pop scans treat `inc sp ; inc sp` as a pop, give up at `dec sp`, `ld sp,..`, `ex
  (sp),hl/ix/iy` and any CALL / RST (a call's result is not the pushed value).
- **Fall-through gaps**: when the next emitted instruction is not the Z80 successor (overlapping decodes
  from data decoded as code), `fallthrough_gap()` emits an explicit jump; `[cg_emit] N fall-through gaps`,
  list with `SMSREC_GAP_LOG=1`. All cases seen were in data decoded as code.
- Discovery uses only the `visible` entries of the trace (an old bug made the function ORDER depend on
  memory layout).
- **Entries nothing reaches are left out.** Discovery never forgets an entry, so one found through code that
  a later pass no longer traces stayed registered and became C nothing could call: 2.1 MB in PS Plus
  (`func_9220_b12` from bank-2 text read as `call c,$9220`, plus what its trace found), and `func_10E7` in
  every PS build (`jp $10E7` was taken as a computed call, which registered its target; the caller holds
  that code anyway). Now `ff_discover` notes in each pass which traced function refers to which entry
  (`ff_ref`, `FuncList.ref_from` / `ref_to`), and `cg_emit` writes only the entries reachable from the roots
  (`FuncEntry.root`: registered before discovery = vectors, `game.toml`, the dispatch manifest) over those
  references and over every name and literal `call_by_address` / `SMS_CALL_BANKED` address in the kept
  functions' C. Kept functions' C stays byte for byte; an `[insn_hooks]` address only in left-out code is an
  ERROR. `SMSREC_DROP_LOG=1` lists what was left out, `SMSREC_WHO` shows what registered an entry,
  `SMSREC_KEEP_ALL=1` keeps everything. Hook code that calls a routine by address the game never reaches
  itself would need it as a root (`[functions] extra`); nothing left out today is such a routine.

### Call contract and its limit

The codegen decides "returned normally / dropped its return / unwound" from SP alone. Routines
that move words of their caller are found by themselves (StackFx, above). `python -I
Tools/sms/stack_shapes.py Games/sms/<slug>/generated/*_full_*.c` lists every pop / `ex (sp)` / `inc sp` of a
word a function did not push itself. **Run it on every new game**, and look for code no function covers:
`python -I Tools/sms/code_holes.py <slug>` lists the parts of the code banks that became no function and look like code (from
`SMSREC_MAP=<file>`, the recompiler's map of what it translated); one that is referred to somewhere is a missing table
(Ultima IV's shops: 6 KB that no test had reached, so no miss was ever logged).

### Dispatch misses and manifests

- A miss = a jump target that is not a recompiled function; the hybrid interpreter runs it and the runner
  logs it in `dispatch_misses.log` (with the slot banks) and appends it to `build/dispatch_manifest.txt`
  (seeds for the next regeneration). Resolve misses by static analysis, never by adding the logged address
  alone. **Delete stale / junk seeds** when the analysis is fixed (early broken builds left bogus
  functions).
- Method for a miss: search the address as a little-endian word in the ROM; it usually sits in a pointer
  table; dump the words around it, add `[jump_tables]`. Helpers: `Tools/sms/find_ptr_tables.py` (GetPtr
  helpers, MW), `Tools/sms/ps_find_tables.py`, `Tools/sms/unrolled_runs.py`, `Tools/sms/z80dis.c`.
- **Check every entry of such a table, not just the missed one** (`z80dis <rom> <addr> 4 <bank>` per entry):
  a loader's table can mix code and data. Golvellius' bank-5 asset table was listed whole after one miss at
  `$A8E7`; 14 of its 15 entries are map data, decoded as 13 MB of C that never ran (fixed in #150 with
  `[functions] banked` for the one code entry). After any `[jump_tables]` / `[functions]` change compare the
  recompile log's function count and `fall-through gaps` and the total size of `<prefix>_full_*.c` with the run before:
  a jump means data decoded as code.
- Calls into banks appended at run time (`glue_add_rom_bank`, PS SOUND CHIP) run in the hybrid interpreter
  silently (no miss log, no seed).
- Generated C has comments like `op $3A` for some opcodes: cosmetic.

## Runner

### Command line (`runner/main.c`)

`--window N`, `--speed N`, `--hidden`, `--frames N`, `--interp` (pure interpreter = ground truth), `--press
FRAME:KEYS`, `--press-file`, `--poke FRAME:ADDR=VAL`, `--poke-file`, `--route`, `--dump-frame N --dump-out
<png>` (+ `.cram / .vram / .ram / .regs` raw siblings), `--report <json>`, `--audio-wav <file>`, `--mute`,
`--sprite-limit N` (display only, default unlimited), `--title-shot <png> [--title-frames N]
[--title-frame F]`, `--internal-scale` (GPU path), `--gg` / `--sms`, plus diagnostics (`--psg-log`,
`--vdp-trace`, `--cyc-watch`, `--benchmark*`, `--gpu-*`). Press keys: A = button 1, B = button 2, S =
Start, P = Pause, UDLR; a directive holds keys until the next one.

A game exe started **without a ROM** plays `<exe name>.sms` / `.gg` beside it (`sibling_rom`): that folder
becomes the working directory (saves, maps, `.ini` files), a window opens, and without a console (GUI
subsystem) stderr / stdout go to `<exe name>.log`. SDL is linked statically into game exes on Windows
(`cmake/SmsGame.cmake` `SMSGG_STATIC_SDL`), so such a folder needs no DLL.

### Interrupts and the stack

- The recompiled code and `--interp` take an interrupt at the same instruction boundary as the console: at the end of
  the instruction during which /INT was raised. `sms_tick` samples before each instruction; a write to VDP register
  0 / 1 that enables an interrupt already waiting syncs at once; a repeating block op (LDIR ...) samples before its first
  iteration and after each one; when a handler returns with the next interrupt waiting, that one is taken first.
- What an interrupt pushes is `g_dbg_pc`, the address of the instruction it came before. `take_irq` / `take_nmi` put it back after the handler (its code leaves the
  address of its own `RET` there): needed for a second interrupt right away (Wonder Boy in Monster World's boss rooms). Out of a HALT it is the address behind it.
- **HALT** = NOPs of 4 cycles each until an interrupt comes; one that waits already is taken at once (also after `ei ; halt`: the interrupt comes after the HALT has begun, so the program goes on behind it). The
  interpreted parts of a game (`hybrid_interpret`) take interrupts by the same rule, at their first and their last instruction, too (2026-12-26: Sonic 2 differed for single frames).
- **R** counts like the console's (2026-12-26): after `sms_tick` (an interrupt there comes before the instruction is fetched), +2 for every round of a repeating block op, +1 for every
  4 cycles of a HALT, +1 for an interrupt. Games take their random numbers from it.
- `glue_extra_cpu_time(cyc)` (`glue.h`, for game hooks): the program's next `cyc` cycles pass without the VDP and the sound chips moving on.
  For work that takes a game several frames (Ultima IV's WALK SPEED, called from `on_frame_post`); interrupts and music keep their time.
- `sms_sp_reset` (called at the entry of functions that begin with `ld sp,nn`): the C frames of a Z80 stack the game threw
  away are unwound once they exceed 256 KB (`SMS_CSTACK_LIMIT=<bytes>`, 0 = always, for tests). `SMS_STATS=1`: `cstack_max`,
  `restarts`.

### Saves

- Battery RAM: `$FFFC` bit 3 maps 16 KB cart RAM over slot 2, bit 2 selects the page; file `<rom>.sav`
  (`SMS_SAVE_DIR`, else next to the ROM), flushed on unmap and at exit. `SMS_NO_SAVE=1` = no save file
  (reproducible test runs); `-DSMS_NO_SRAM` disables the model.
- **Safe writes** (`runner/safe_file.{c,h}`): `safe_fopen_w` writes `<path>.tmp`, `safe_fclose` flushes,
  commits and replaces the target with `MoveFileEx(REPLACE_EXISTING | WRITE_THROUGH)`; on failure the old
  file stays. Used for the battery save (stays dirty: the exit flush tries again), every map / password
  file and the ini files.
- Engine helpers for games: `glue_sram_image()`, `glue_sram_poke(off, v)` (marks the save changed),
  `glue_save_path()`, `glue_rom_path()`, `glue_rom_image()` (writable ROM view), `glue_add_rom_bank()`,
  `glue_is_gg()`.

### Input, Pause, menu keys

- **Pause = NMI** (SMS only): a released -> pressed edge of `SMS_PAD_PAUSE` requests one NMI; recompiled
  path `take_nmi()` in `sms_sync` (IFF1 -> IFF2, push PC, `call_by_address(0x0066)`); hybrid / `--interp`
  via superzazu `z80_gen_nmi`. The `rand*.txt` scripts have no `P`.
- **Gamepad mapping** (every game): D-pad / left stick; A / B = buttons 1 / 2; L1 = overlay menu; R1 = side
  panel; Start = the console's Pause (GG: Start); Select = the menu's map; R2 held = fast forward
  (`hud_set_turbo_speed`, default x4), L2 held = x0.5 (audio follows the speed: resampled, queue capped at
  0.5 s); X / Y = the game's extra buttons (`hud_extra_buttons()`; in a game without `hud_set_shortcuts`
  they double as buttons 1 / 2). Keyboard: arrows, Z / X, F1 menu, F2 panel, Enter = Pause, Tab, C / V =
  extra buttons.
- **In the menu**: D-pad / arrows; A / Z / Enter / Space confirm; B / X / Esc / Backspace back (closes from
  the list); Start / L1 / F1 close; X / Y (Q / E) previous / next, L2 / R2 (- / =) zoom. Hold-to-repeat
  (400 ms, then accelerating; keyboard, D-pad and stick; SDL key repeat ignored). Speed is 1x while open.
- **Esc asks "QUIT THE GAME?"** (`g_quit_ask`, `hud_draw_quit_prompt`; the emulation pauses): Enter / Space
  / Z / pad A quit, Esc / X / Backspace / F1 / pad B / Start / Back / L1 keep playing (the menu's QUIT GAME
  asks the same question). The window's X / Alt+F4
  close at once. Not in the GPU `--internal-scale` path.
- F11 / Alt+Enter = fullscreen (desktop, letterboxed; black behind the letterbox).
- **Frame pacing** (`host_sdl.c` `host_pace`): a wall-clock limiter at the game's frame rate, not vsync (`--speed`,
  turbo and slow motion scale it). Windows 10 1803 and later: a high-resolution waitable timer sleeps to ~0.25 ms
  before each frame's deadline and the rest is spun (PS Rev A in a 3x window: ~12 % of one core; `SDL_Delay` plus
  1-2 ms of spinning was ~19 %); without that timer `SDL_Delay` + spin. The keys / pad are read after the wait,
  right before the next frame runs.
- A game closed by the player (no `--frames`, no route, no `SMS_STATS`) prints one line "game closed after
  N minutes; dispatch misses: n"; test runs print the full statistics. Exit code 0.
- `SMS_FRONTEND_PID`: the runner hands the focus back to the launcher (`AllowSetForegroundWindow`).

### Overlay menu and side panel (`runner/hud.{c,h}`, `host_sdl.c`)

- Layout: a vertical list (RESUME, the pages, QUIT GAME) and the highlighted page in a box to its right.
  A page draws beside the list as a preview (`hud_preview()`: leave out key hints), confirm / Right goes
  inside; a **map page** takes the whole screen inside. Without hi-res layers the box is too narrow for drawn
  pages: they show "A OPEN" and take the whole screen (CONTROLS draws itself at any width).
- Own canvas: the game viewport x 1.5 (384 x 288), solid boxes with the dimmed game around them, shown
  as a hi-res layer; layers a page queues in canvas units are mapped onto the viewport (`s_xf`). Headless /
  GPU path: drawn straight into the frame.
- Pages: `hud_set_options` (the first option page, GAMEPLAY) or `hud_set_options_page(name, ...)` (the same page under a name of the game's choice: TRAVEL in our games), `hud_add_option_page`, `hud_add_page`, `hud_add_map_page(name, draw,
  key, back)`, `hud_set_page_back`, `hud_set_page_order` (by name), `hud_page_index`, `hud_set_open_page`, `hud_show_page(name, on)` (a page
  that is only listed while an option is on: Ultima IV's VIRTUES; works in the open menu, too);
  up to 16 with CONTROLS, which the engine adds. An option page without options is not listed, but its name
  still counts for the list's width (a Plus ROM's empty pages are not added). Options have a help line; lists longer
  than the box scroll (cyan triangles). `hud_set_shortcuts` (the "IN THE GAME" rows of CONTROLS), `hud_set_on_close`,
  `hud_set_overlay` (one callback, drawn on a copy of each presented frame).
- Side panel: `hud_set_panel`, `hud_set_panel_enabled`, `hud_toggle_panel` (+ `hud_set_on_panel_toggle`),
  `hud_has_panel`; 16:9 layout = game x3 + a 256 x 576 panel, the window width follows. The panel texture
  is scaled "sharp bilinear" (nearest to a whole multiple, then linear).
- **Hi-res layers** (plain SDL path only, `hud_set_hires(true)`): `hud_image(space, x, y, w, h, img, iw, ih,
  sx, sy, sw, sh, wrap, gen)`, `hud_image_alpha`, `hud_rect` (alpha blended; edges on whole window pixels,
  never thinner than 1 px), `hud_marker` (one snapped center for rim and fill), `hud_text_scaled`;
  `HUD_SPACE_GAME` / `HUD_SPACE_PANEL`. Drawn at the window's real resolution after the game / panel, then
  cleared; `hud_rect`s come after all images. Enlarging = nearest to a whole multiple, then linear;
  shrinking = software area average; cached per `gen` (16 textures). GPU `--internal-scale` and headless
  keep the software drawing.
- Font ASCII 32..126 with descenders; `hud_set_logo` / `hud_draw_logo`.
- **SCREEN BORDER** (the engine's own option): a black frame around the whole window picture, side panel
  included, so text on the game's last line is not on the screen's edge. OFF / SMALL (default) / MEDIUM /
  LARGE = 0 / 2 / 4 / 8 game pixels (x3 in the side-panel layout). The engine appends the row to each game's
  DISPLAY page (a game without one, e.g. Sonic, gets the page) and saves it as `screen_border` in
  `display.ini` beside the game (not written with `SMS_NO_SAVE`). Test env `SMS_BORDER=<px>`. SDL path only
  (not GPU `--internal-scale`).

### Art and title screens

- `runner/art.c` (shared with the launcher): finds the user's own `<title> (front|logo).*` in `Images/` or
  `Images/<platform>/` (walking up from the ROM folder, or `SMS_IMAGES_DIR`) by a case-insensitive prefix
  of the display name / ROM file name (longest wins); the HUD header shows the logo. `SMS_NO_ART=1`,
  `SMS_ART_LOG=1`. stb_image v2.30 vendored (`runner/external/stb/`, PNG + JPEG).
- `--title-shot`: headless, forces `SMS_NO_SAVE` / `SMS_NO_ART`, picks the longest near-still (< 10 % of
  pixels changed) non-blank (>= 5 % lit, >= 4 colors) stretch in the first 3600 frames and in it the frame
  with the most pixels outside the main background color; of equal ones the brightest (a title fading in has all its pixels
  before its colors: the retranslations' Alis had a green face). ~2 s per game.
- Program icon: `cmake/SmsGame.cmake` embeds `SMSGG_ICON` or `Images/Icon.ico` found in the game folder or
  up to 4 parents.

### Video

- Sprite priority: overlapping sprites show the LOWEST sprite-table index on top (also behind a
  high-priority BG pixel), as on hardware; fixed in all renderers (`sms_vdp.c` reference + line jobs,
  `host_gl.c`).
- Sprite Y is compared in 8 bits: a sprite with Y near 255 continues at line 0 (Golvellius uses this for
  the hero at the top edge and a meter of sprites at Y 252).
- `--sprite-limit N` = the 8-per-line limit (display only, no overflow flag). PS never exceeds 8.

### Sound

- SN76489 (`runner/audio/sn76489.c`): master -6 dB (`SN_MASTER_DIV` 2: full scale was 4 channels = int16),
  `psg_set_channel_gain(ch, 0..256)` (folded into the cached mix), `psg_set_aux_mixer` (mixes the FM
  stream).
- YM2413 (`runner/audio/ym2413.{c,h}` over vendored emu2413, MIT): ports `$F0-$F3` (`$F2` bit 0 = FM on, bit
  1 = PSG off, reads back), generated at the OPLL rate (Z80 / 72) and interpolated into the PSG stream (Z80
  / 16). **No FM unit attached by default** (Western consoles have none): `fm_set_attached(on)` /
  `fm_attached()`; unplugged = writes ignored, `$F2` reads `$FF`, so every game's detection fails; a change
  resets the chip. `SMS_FM=1` = attached until a game decides. Each game's SOUND CHIP option attaches it.
- FM level: `FM_GAIN` 15 / 4 + a soft limiter above 24000 in `fm_mix`; `fm_set_channel_gain(ch 0..13,
  0..256)` (emu2413 `OPLL_setPanFine`, only when a gain != 256; re-applied after reset). Measured at 100 %
  (dBFS RMS, PSG / FM): Golvellius title -18.1 / -19.3, PS AGES title -24.5 / -16.0, MW random play -26.8 /
  -20.4; the ratio differs per game, so one setting cannot match all (MAME bug 5849: real FM only "a bit
  lower" than the PSG).
- Hybrid interpreter (`hybrid_interpret`): every open call frame keeps the address its return was stored
  at; a RET that pops a word above open frames closes them first; a RET below all of them = a
  push-continuation return. **Engine limit**: an interrupt taken while interpreted code runs from a hook
  can unbalance the stack model: hooks that run interpreted code from the main program hold interrupts off
  (`ps_sound.c run_entry`).

### superzazu Z80

`runner/external/superzazu/z80.c` (MIT) is linked into every exe for `--interp` and the hybrid fallback.
`VENDORED.txt` lists our local changes: block-I/O flags (`71f869a`, mstan's), the test hooks for `LD A,R` and `BIT n,(HL)`, the undocumented flags of
`LD A,I` / `LD A,R` / `IN r,(C)`, `OTDR`'s cycles, two undocumented `IM 0`. `tests/opcode_diff_selftest.c` holds it against the recompiler's code, instruction by instruction.

## Sonic (regression only)

Sonic 1, Sonic 2, Sonic 2 Rev 1 and Sonic Chaos are kept to catch engine regressions, not as goals.
`sh Tools/verify_game.sh <slug>` compares recompiled vs `--interp` frames at 250 / 1500 / 2900 with
`Tools/sms/templates/generic_press.txt`. All four have 0 misses (Sonic 2 and Chaos since 2026-12-29), so a miss in any of our games is a real alarm.

- Sonic 1: 0 misses, 100 % static; hand-added tables `$2AF6` (86, object functions), `$58E5` (28), `$1201`
  (4), `$724B` (9: the object routine `$700C`'s script commands; entry 10 = `$0000` never used),
  `[functions] banked = [0x4545, 3]` (art decompressor); manifest seed `$AC96` kept (a real `call $AC96`
  from bank 1 into slot-2 bank 2).
- Sonic 2 (both revs), Sonic Chaos: one engine (by Aspect). About 400 routines a game are named only by data, the **scripts of the objects**: an object (IX) has a type (`+0`) and a state (`+1`);
  the type gives a bank and a table of states (Sonic 2 `$5F81`, Rev 1 `$5F7E`: bank 31, from type `$20` on 28, from `$50` on 30; Sonic Chaos `$65BA`: 12, from `$26` on 30), the state a script.
  Its steps have 4 bytes (time, picture, `dw routine`, which runs every frame: Sonic 2 `$6139`, Sonic Chaos `$5E91`), its commands are `$FF`, number, parameters (tables of handlers: Sonic 2 `$668B`,
  Sonic Chaos `$6696`). `python -I Tools/sms/object_scripts.py <slug>` reads all of them from the ROM and prints the `[functions]` / `[jump_tables]` lines for `game.toml`; `--check` compares the file with
  the ROM, `--list` says where each routine is named. Types the game does not use have tables that point into the wrong bank: only a state whose whole script is valid counts.
  Tests: `scen_suite.sh sonic2|sonic2-rev1|sonicchaos` (`testing.md`).
- **How to get such a game to 0 misses:** not from the log. Random play had shown 80 of these 400 routines. Find the code that reads the addresses, then read all of its data. Then **account for every computed
  jump**: list every `jp (hl)` / `jp (ix)` in the generated C (its comments hold address and instruction) and say for each where the targets come from. That showed what no log had: the sound driver's
  commands, a table of tables (600 bytes of code behind it), six places that give an object a script themselves. Last `code_holes.py`.
- The recompiler's own search for tables (`detect_jump_table`) does not know two spellings of these games: `ld l,a ; ld h,0` in this order (it wants H first), and `ld e,(hl) ; inc hl ; ld d,(hl) ; ex de,hl ;
  jp (hl)`. Such tables must be listed.
- All four are exact since 2026-12-26 (3 x 15,000 random frames each against `--interp`, every frame, the real R): a difference there is an engine bug.

## Upstream (mstan/smsggrecomp) changes not merged

Reviewed for a later decision; nothing of this is in our fork. Range: our fork point `07e2c28` (the
PolyForm license commit) to upstream `main` `52c39cd`: 31 commits (19 without merges, PRs #4-#16).
Re-check: in `Recomp/smsggrecomp`, `git fetch upstream`, then `git log --no-merges $(git merge-base HEAD
upstream/main)..upstream/main` and `git diff --stat` over the same range.

### What upstream did

- **Shared cores (most of the work).** Large parts of the engine moved into submodules, each a repo of
  mstan's (absolute URLs to `github.com/mstan/...`, not relative like our `../z80-recomp-core.git`):
  `z80-recomp-core` (now also the Z80 decoder / frontend: `recompiler/src/z80_decoder.{c,h}` deleted, ~600
  lines out of `code_generator.c`), `sega-psg-core` (the SN76489: `runner/audio/sn76489.c` -430 lines),
  `recomp-presentation-core` (SDL2 presentation: `host_sdl.c` partly rewritten), `recomp-audio-core`,
  `recomp-input-core`, `recomp-persistence-core` (saves), `recomp-diagnostics-core`, `recomp-mod-core`
  (mods: "guarded original-image overlays", "trusted native mod hooks", `runner/content_mods.cpp`),
  `recomp-ui` (launcher UI, `runner/launcher.c`). The game build enables C++ (`enable_language(CXX)`).
  Licenses: all MIT except `sega-psg-core` = PolyForm Noncommercial (like the engine); a merge adds their
  notices to the release.
- `e1365ba` headless capture: `--capture-out / --capture-size / --capture-from / --capture-to /
  --capture-every / --capture-wav`, `--exit-at-frame`, `--input-script` (hidden window, unpaced, no audio
  device). We have our own equivalents (`SMS_WINDOW_SHOT*`, `--audio-wav`, press files).
- `3395c3e` restores a counted Z80 fallback and reports execution shares (native vs interpreted).
- `a76ef1c`, `967b57d` flat-step output fixes (live operands in uploaded code, one function per PC):
  only for upstream's flat-step mode, which none of our games use.
- `0c5d971` screenshot captions name the emulated devices; `32347f7` cartridge views
  (`common/sms_cartridge.h`), native package and coverage paths.
- `7494632` / `967b57d` build paths mapped out of binaries, SmsRecomp linked without a time stamp, and
  release notices (tomlc99, launcher images, MinGW CRT).

### Taken over as our own changes

- Path-free, reproducible binaries: our PR #22 (engine `397be52`).
- MinGW-w64 runtime notice: already shipped (complete MSYS2 packages); our PR #23 credits it and guards it.
- tomlc99 notice: already ours (PR #19).

### Cost of a merge (trial merge, nothing kept)

- 10 files conflict: `cmake/SmsGame.cmake`, `recompiler/src/code_generator.c`, `recompiler/src/game_config.{c,h}`,
  `runner/audio/sn76489.c`, `runner/glue.{c,h}`, `runner/host_sdl.{c,h}`, `runner/main.c`. Each conflicts as
  one block over the whole file (the two sides' line endings differ), so a merge needs renormalizing first.
- They are exactly our work: our side changed `code_generator.c` +1530 / -1288 lines (push-continuation
  calls, ambiguous pushes, insn hooks with result 2, ...), `glue.c` +1655 / -1363, `host_sdl.c` +538 (HUD,
  side panel, hi-res layers, fullscreen), `main.c` +555 / -352, `sn76489.c` (per-channel gain, master
  level). Our PSG changes would have to move into a fork of `sega-psg-core`.
- Submodules: either fork up to 8 more repos or point at mstan's; with his absolute URLs our
  `z80-recomp-core` fork would no longer be used.
- Then the full engine routine: self-tests, regenerate all games and diff, lockstep every build (PS 17,
  Golvellius 2, MW, Sonic).
- Player-visible gain today: none found.

### When to look again

When upstream adds something we want (Game Gear work, accuracy fixes outside flat-step, a mod system
that could replace our insn hooks), or once its shared cores have settled. Until then, take single
ideas over as our own changes, as above.
