# Testing and debugging

How we check that a recompiled game is right, and the tools for finding out why it is not. Game-specific
scenarios and test env vars are in each game's notes; engine features in `engine.md`.

## The checks

- **Lockstep = the correctness metric.** `sh Tools/lockstep.sh <slug> <outdir> <frames> <press> [poke]`
  runs the recompiled build and `--interp` on the same input and compares RAM / VRAM / CRAM hashes every N
  frames, every byte, the stack too. **Expected: "differ 0".** Both sides take interrupts at the same instruction
  (since 2026-12-25), so there is no "timing noise" to explain a difference away: look into every one. **Compare every frame**
  (6th argument 1; `scen_suite.sh` does): with every 60th only, mistakes that heal at once stay hidden (2026-12-26: five of them).
- **The random numbers are the console's**: many games read them from R (`LD A,R`). The recompiled code counts R exactly since
  2026-12-26, so `lockstep.sh` sets `SMS_FIXED_R=0` (the real R). `SMS_FIXED_R=1` = `LD A,R` returns a hash of its own execution count
  (`sms_test_r()`): for comparing two builds of which one counts differently (`compare_builds.sh`: an older exe, changed code). With the variable
  set, two undocumented flag bits of `BIT n,(HL)` are taken from H in the interpreter, too (`sms_test_bit_hl`; the real source, MEMPTR, is not
  tracked by the recompiled code).
- **Two builds, same behavior**: `sh Tools/compare_builds.sh <old exe> <new exe> <rom> <outdir> <frames>
  <press file>` runs both on the same input (`SMS_FIXED_R=1`, no save) and compares RAM / VRAM / CRAM hashes
  every 60 frames: "differ 0" = the change did not change what the game does. Copy the old exe away before
  rebuilding. Used for #150 (Golvellius' table fix: rand1-3 x 30000 frames, 0 of 500 differ, both games). For
  every game at once: `Tools/compare_games.sh save <dir>` before the change, `Tools/compare_games.sh <dir> <outdir>
  <frames> <press file>` after it; the scenario suites compare too (`ps_suite.sh compare`, `gaw_suite.sh compare`).
  The option ini (`<GAME>_QOL_INI`) passes through: run it once with an ini that changes every option, and
  check that this run's states differ from the default run's (else the options were never used, e.g. random
  input that never starts a game: Golden Axe Warrior needs `gaw_suite.sh`'s new-game presses and room pokes).
- **Option code changed** (the shared option table, an option's page or ini line): besides `compare_builds.sh`,
  `Tools/sms/option_check.sh shots|save <old exe> <new exe> <slug> <outdir> [ini]` with no ini and with the test
  inis in `Tools/sms/test_ini/` (`<game>_a` every option changed, `_b` / `_c` edge values: out of range, fractions,
  negative). (1) `shots`: pictures of every F1 page (`<GAME>_HUD_OPEN=300 <GAME>_HUD_PAGE=<page name; PS: number>`
  with `SMS_WINDOW_SHOT` / `_GFRAME=300` / `_SKIP=8` / `_EXIT=1` and `--window 3 --hidden --speed 40`); equal
  pictures = equal pages and equal loaded values. (2) `save`: the saved ini (`SMS_TEST_KEYS="300:F1,300:F1"` = open and
  close the menu = save; without `SMS_NO_SAVE`), key = value and the comments compared. (3) `QOL_INI_DUMP=<file>`
  (the options as loaded): dump, load the dump, dump again = the same file.
- **Soaks**: `Tools/test_input/rand{1,2,3}.txt` (random input, ~3900 directives each), 20000-30000 frames,
  headless. Pass = 0 dispatch misses, no `[stack]` line, and "stopped after N frames" = the frames asked
  for (an early stop can leave stale dump files that compare as equal: `verify_game.sh` does not delete old
  PNGs).
- **`[stack] call at 0x.... returned with SP below ...`** (`sms_call_unbalanced`, once per site) = a CALL
  returned with SP below its pre-call value: always a stack-model bug to analyze. "reset routine returned"
  (the stack unwound too far) prints the last 48 function entries and the stack below SP: read those first.
- Engine self-tests: `sh tests/run_selftests.sh [<out dir>]` (engine root; default `build_selftest/`): decoder,
  Z80 ops, front end, PSG, VDP, bus, interrupts, generator bank, native spans, native hooks, GPU jobs, reference
  presenter. `SMS_SELFTEST_SKIP_GPU=1` skips only `gpu_jobs` (GitHub has no GPU). `opcode_diff` runs every instruction, jumps too
  (1335 forms, 200 random states each), as recompiled C and in the interpreter: registers, all flags, memory, ports, R and cycles must agree.
- **State of 2026-12-26: all 33 games are exact**, every byte of every frame with the real R (13 built games: all scenarios + random runs; the 20 other versions: 60 random runs of 15,000 frames).
- After engine changes: self-tests, `sh Tools/sms/regen_all.sh <dir>` + diff against the game folders,
  lockstep of the affected games.
- `sh Tools/verify_game.sh <slug>`: build + recompiled vs `--interp` frames at 250 / 1500 / 2900 with
  `Tools/sms/templates/generic_press.txt`.
- Static check for new games: `Tools/sms/stack_shapes.py` (see `engine.md` "Call contract").

## Test tools

Besides the ones above (each script's first lines say how to run it):

| Tool | For |
| --- | --- |
| `Tools/smoke.sh <frames> [slug...]` | built games run headless: frames reached, misses, `[stack]` lines (after a rebuild) |
| `Tools/build_games.ps1 [slug...]` | build several games one after the other (default: every game with a build folder) |
| `Tools/compare_games.sh` | `compare_builds.sh` for every game (`save` first) |
| `Tools/mkproj.sh` + `Tools/time_builds.ps1` | a scratch project tree (junctions) to build against an engine copy; build times from empty, compiler memory |
| `Tools/time_release_builds.sh <release dir> <slug>...` | the release launcher's build steps timed (recompile, compile, link) |
| `Tools/sms/dumpdiff.py <a.png> <b.png>` | two runner dumps: tiles, name table, sprites, colors, registers, RAM ranges |
| `Tools/ppm2png.py` | a window picture (`SMS_WINDOW_SHOT`, PPM) as PNG |
| `Tools/lint_md.py` (+ `lint_md.js`) | Markdown files against the rules of VS Code's markdownlint extension; runs its code with `Code.exe` as a plain Node, opens no window |
| `Tools/sms/option_check.sh` | F1 pages and saved ini, old exe vs new (above) |
| `Tools/sms/gen_c.py sizes\|func\|dups` | a game's generated C: largest functions, one function's Z80 code, duplicated code |
| `Tools/sms/left_out.py ran\|lost\|kept` | a recompiler change that leaves functions out: none of them ran (coverage), the rest unchanged |
| `Tools/sms/plus_rebuild.sh ps\|gv\|mw\|gaw` | a Plus patch rebuilt, then its PC build (PS Plus: its `[insn_hooks]` too) |
| `Tools/sms/mw_auto_test.sh`, `mw_battles.py` | Miracle Warriors' AUTO BATTLE: the ROM's decisions against the C version (random battles, a stand-alone Z80 run), and battles played in the PC build, Plus and Plus interpreted |
| `Tools/sms/scen_suite.sh <game>` | (default options; `test_ini/<game>_<scenario>.ini` = others for one scenario) the scenario runner behind `u4_suite.sh`, `wb3_suite.sh`, `ys_suite.sh`, `ml_suite.sh`, `mw5_suite.sh` (a new game: one line in it + `<game>_scenario.py`); compares every frame (`EVERY=<n>`: every n-th) |
| `Tools/sms/scen_suite.sh <game> jumps`, `jump_check.py` | do the scenarios' jumps arrive? After every change of a `<game>_scenario.py`: "0 did not arrive" (below, "Coverage") |
| `Tools/sms/code_holes.py <slug>` | a new game: code the recompiler did not find (`engine.md` "Call contract") |
| `Tools/sms/scen_suite.sh sonic2\|sonic2-rev1\|sonicchaos`, `sonic_scenario.py` | Sonic 2 and Chaos, for the engine: 45 / 45 / 58 scenarios (Sonic beside every object of every level, every type of object in each of its states, his own states, every sound, Game Over, demos, ending), about 30 s a game; over 90 % of the routines that only data names run |
| `Tools/sms/object_scripts.py <slug>` | the same games: the routines and jump tables for `game.toml`, read from the ROM; `--check` = is the file complete? (`engine.md` "Sonic") |
| `Tools/sms/wb3_suite.sh`, `wb3_scenario.py` | Wonder Boy III: 56 scenarios (every room in all forms, every door, chest and enemy, the dragons, prologue, ending, passwords), about 32 s |
| `Tools/sms/wb3_map_test.py` | Wonder Boy III's map: every room has a place and none covers another, in all scenarios the marker stands where the hero is, every room behind a door was entered through it, all 14 maps reach 100 % in the running game, all 154 doors open in the scenarios; 10 s |
| `Tools/sms/wb3_cheat_test.py` | Wonder Boy III: the cheats that change his moves (under water with the cheat = on land without it, step by step) the shops and the locked doors, AP / DP / CP in the panel against the status screen, the header with GOLD X100; 10 s |
| `Tools/sms/wb3_form_test.py`, `wb3_pass_test.py` | Wonder Boy III: the hero's form (rooms, X / Y, 2,600 tight places, random changes in all scenarios); the page PASSWORDS starts the game from everywhere; 15 s each |
| `Tools/sms/ml_cheat_test.py`, `mw5_cheat_test.py` | Monster Land / Monster World: INFINITE JUMPS, INFINITE KEYS / NO WATER SLOWDOWN; and can the hero get stuck through them (every place, from the ROM and at random in the running game)? 9 s each |
| `Tools/sms/ys_suite.sh`, `ys_scenario.py` | Ys: 59 scenarios (every place of all maps, houses, fights won and lost, menus, saves, ending), about 60 s |
| `Tools/sms/u4_map_test.py` | Ultima IV: what can be seen of every map (worked out from the ROM, with every way through the dungeons) against the program's count, then every map to 100 % in the running game, and the check marks of complete places with three save slots; 10 s |
| `Tools/sms/mw5_map_test.py` | Monster World: every spot the hero can reach, from the ROM, then he is moved over all of them in the running game: does every cell that counts come onto the screen? 5 s |
| `Tools/sms/ys_test.py` | Ys: the numbers of the doors on the map (worked out from the ROM, then every door gone through) and BUG FIXES; about 10 s |
| `Tools/sms/mw5_suite.sh`, `mw5_scenario.py` | Wonder Boy in Monster World: 59 scenarios (every room and door, shop, inn, password, boss, enemy, chest, the ending), about 40 s |
| `Tools/sms/ml_suite.sh`, `ml_scenario.py` | Wonder Boy in Monster Land: 53 scenarios (every area, door, boss, enemy, thing to buy or pick up, the ending), about 22 s |
| `Tools/sms/u4_suite.sh`, `u4_scenario.py` | Ultima IV: 70 scenarios (the people of every town, shops, dungeons, battles, all spells, items, shrines, the ending ...), recompiled vs `--interp` or old build vs new; about 55 s |
| `Tools/sms/ps_mapart_test.c` | the pictures of the Phantasy Star dungeon map (bricks, doors, stairs, chest, heads) from a ROM, without the game: one line per ROM, the same in 17 of the 18 ROMs (Korea has its own figures); a sheet with everything as PPM |
| `Tools/sms/ps_menu_test.py` | Phantasy Star Plus' own OPTIONS menu (start screen, in a game, without FM): what every row changes, and that the cursor reaches every row and `<PAGE>` both ways; two builds compared by label; about 20 s a build |
| `Tools/sms/patch_shots.py` | 27 pictures of the four Plus patches (titles, menus, maps), each a run of its own with keys and pokes; about 5 s; also a quick look whether all of it still works |
| `Tools/check_patch_versions.py` | our four ROM patches: version numbers, histories, readmes, built files and CRC32s fit together; what changed since the last release (also in the Check workflow) |
| `Tools/sms/ps_map/` | the Phantasy Star Plus MAP tests (55 cases, page / view / frame checks, exits, timing, interrupts, lockstep routes) and MINI MAP's (`mini.py`): its `README.md` |

Shell tools find a game's ROM and exe with `Tools/game_paths.sh` (from `game.toml` and the CMakeLists, as
`Tools/game.ps1` does).

## When the two sides differ

Until 2026-12-25 this section listed "known timing drifts" (Golvellius from frame 127, Sonic 1, single stack bytes, Golden
Axe Warrior's `s_1F8`). They were four inaccuracies of ours, now fixed (`engine.md` "Interrupts and the stack"):
`--interp` ran one instruction too many before every interrupt; a VDP register write that enables a waiting
interrupt was noticed up to a scanline late; a block copy let its first byte pass before a due interrupt; and one
instruction of the main program ran between two waiting interrupts. **Lesson: a small, stable difference is a bug
report, not noise.** How they were found:

- **Not always our code is wrong**: the interpreter is a third-party core (`runner/external/superzazu`, our changes in `VENDORED.txt`). 2026-12-26: it left two undocumented
  flag bits alone in `LD A,I`, `LD A,R` and `IN r,(C)` and counted `OTDR` too short; the recompiled code was right. Check such a case against documentation before changing either.
- Dump both sides at the first differing checkpoint (`--dump-frame N --dump-out x.png`, once with `--interp`) and compare
  the `.ram` files byte by byte: a counter that is one off = one side lost a frame; one byte that heals at once = a
  write that is half done at the frame boundary.
- `--cyc-watch 0x<addr> <csv>` (build with `-DSMS_CYC_WATCH`, below; write the address with `0x`, else it is read as octal)
  records the clock at every pass of an address, on both sides: at the interrupt handler's entry the two lists must be
  equal. The first row that is not shows which interrupt came late, and by how much.
- PS AGES En: lockstep only with `PS_SOUND_CHIP=fm` (see `phantasy-star.md`).

## Coverage

- `SMS_COVERAGE=<file>` = executed function entries; `python -I Tools/coverage.py <slug> <files...>
  [--list]`. Coverage files list "bank offset-in-bank", not the slot address.
- Random soaks reach only ~35 % of PS Rev A's functions; the scripted scenarios (`ps_scenario.py`,
  `ps_suite.sh`) reach ~75 %. Never-run code is mostly location-specific item / spell branches.
- **A cheat that switches off one rule of the game**: look for every place that asks for the rule, not only the obvious one. Water slowed Wonder Boy III's hero in seven places; with the
  walk and the jump alone, springs under water would have been too weak and jumps out of the water far too high. Then compare the whole curve with the one it shall be like (`wb3_cheat_test.py`).
- **A cheat that takes the hero where he could not get before** (INFINITE JUMPS, 2026-12-29): can he always get out again? How solid things work decides it: in Monster Land all of them can be passed from below. So work out
  from the ROM every place he can reach with the cheat, look from each for a way out, and compare with the same for the original. The first design had traps in 33 of 66 areas, the second in 26, the third none. Then buttons at
  random in the running game: he must never be at a place the model does not know. (In plain Python such a search took minutes: put what is asked again and again into tables first, then it takes seconds.)
- **A cheat that changes the hero's size** (Wonder Boy III, 2027-01-02): is there room for the new body? The test of it is the game's own: a hero inside a wall is moved without any speed. So nobody touches a button
  after the change, and his x may only change while he has a speed.
- **A multiplier gives numbers the game never had** (Wonder Boy III, the user's find 2027-01-02: GOLD X100 left a digit in the header): look at every place that shows or stores the number: how many digits are drawn, how many cleared, where does it
  stop? Take a picture while the largest one is on the screen and one after it.
- **Put the fault in on purpose** once a new test is green (2027-01-02: six one-line faults in a copy of the code, built beside the real one): a test that stays green then does not test it.
- **Many runs at a time crawl when Python reads their output through pipes** (it wakes up for every line) or when the game writes a line in many pieces (`fprintf` to stderr: 150 us, `snprintf` + `fputs`: 8): log to a file,
  one `fputs` a line. And one regular expression with `[^\n]*` on both sides of a word took 0.4 s a log, all threads waiting: `wb3_form_test.py` went from 100 s to 13.
- **A cheat that skips a condition** (a key): try it at every place where the game asks. One of Monster Land's 11 gates has no key in the original; opened, it led into an area of the wrong round.
- **A scenario that gets stuck is still "exact"** (Ys, 2026-12-26: the hero was dead, or a menu was open, for most of a run, and every line said
  "differ 0"). For new scenarios look at a sheet of pictures over the whole run and at the coverage list: code that should have run and
  did not shows where the script stands still. Usual reasons: a text waits for a button, a map is still loading (a poked state is
  overwritten when the load ends), the hero has no life left, he was put into a wall and pushed out of the world.
- **"Every room is tested" must be counted**: a jump that comes at such a moment is lost, and often all jumps after it. Two suites said "all rooms" and were wrong: 84 of 377 jumps of Wonder Boy III and
  173 of 697 of Ys never arrived (found 2026-12-26 by the maps check below). `scen_suite.sh <game> jumps` looks at the RAM after every jump.
  Doors are the same: four of Wonder Boy III's never opened (2026-12-29). Count them in the game's own routine that opens a door, not by where the hero stands.
  (Monster Land the same day: two of its 11 gates, he stood beside them.)
- **A state that a test forces needs the values the game would give it** (Sonic, 2026-12-29): a boss with a made-up parameter asked for a state it does not have, and both sides jumped into data: a miss that was the
  test's own. Take type, state and parameter from the game's lists, and leave out what the game cannot enter. The same for taking something away: an object whose type was just set to 0 left the rest of its
  64 bytes to the next one, and that crashed; type `$FF` lets the game remove it.
- **What the hero sets off can eat the next jumps** (Sonic): a death or the end of an act loads a level, a glider carries him along. Hold the byte that tells the main loop what to do at "play" in every frame, and clear the
  place before he goes. Coverage rose from 60 to 92 % with it.
- **The interpreter runs no `[insn_hooks]`** (it is the original game): an option that works through a hook makes the two sides differ from its
  first use on. Lockstep with FM needs the unit plugged in at reset, before the game looks for it (Wonder Boy in Monster Land, 2026-12-26).

## Maps

What a map page shows is checked against the running game in two steps (2026-12-26: this found wrong colors, a room that was not recognized and columns marked that never were on the screen):

- **The drawing**: `--dump-frame` pictures (`.vram`, `.ram`) of every room from every entrance against the ROM drawing, tile words and tile pictures. **Colors too**: compare pixels, not only tiles; the tile
  words' bit `$800` (second palette) and colors a game changes by room are easy to miss.
- **What is marked as seen**: for a test, code in `<game>_map_frame` calls `vdp_render_frame` (`video/sms_vdp.h`) and counts a marked piece as proved once at least 60 % of its pixels have been on the screen at
  the place the scroll says; all scenarios, then the list of what was never proved. Expect nothing but known cases.
- **Mark only what can be seen**: while a game loads or fades, its room number, scroll and hero are already the next ones or still the last ones. `qol_screen_on()` (`Common/sms/Shared/qol.h`: display on, not all
  black) keeps the loading out; a room number that changes before the fade needs a look at the game's state, too (`mw5_map_frame`).
  Two things read together must belong together: Ultima IV moves the party first and works out its view some frames later, so a look once per picture marked the old view
  around the new square. A hook where the game has just finished (`u4_view`) cannot be too early.
- **"Used" comes from the place where the game does it**, not from a value in RAM that looks like it: Wonder Boy III notes the door the hero stands at, whether he goes in or not, so shops counted as visited when he
  walked past (found 2026-12-29). A hook where the door opens cannot be wrong; the test stands in front of every one and does not go in.
- **Every room needs a place** (Wonder Boy III, found by the user 2026-12-29): a map laid out by following the exits lacks the rooms the game puts the hero into by itself (after a boss, in
  the story), and whatever the layout calls "behind a door" is easily neither drawn nor counted, so 100 % came with secret rooms missing. Count the ROM's whole list of rooms: each has a place or
  stands in a list of known exceptions; no room may cover another; and in all scenarios look at what the map says where the hero is (`wb3_map_test.py`).
- **100 % must be possible**: count what the hero can get to, not every block. Ys' ROM has sealed rooms and cliffs nobody can enter, and in the dark only the light around him counts (`find_walk` in
  `ys_map.c`, `reach` in `mw5_map.c`: a flood from every door through what is not solid). In a view with a line of sight, what can be
  seen from there (Ultima IV: `find_can`). Then the proof in the running game: put the party on every such square and read the number. **Only on squares a player
  can get to**: twice "all maps reach 100 %" was wrong because the test stood where nobody can (in battle rooms, on the square of a person who never moves, at a
  town's edge without a road). So trace the ways from the real entrances first (`Tools/sms/u4_map_test.py`), with the hero's real jump where there is one, and look at the **camera's limits**: in Monster
  World it never shows the top ten rows of a room, which counted (`mw5_map_test.py`: measure the jump, trace the ledges, move him over all of them).
- **100 % means all**: never round up to it (Miracle Warriors and Golden Axe Warrior did): `qol_percent`.
- **What a picture seems to say is a guess until the collision data confirms it**: the arches in Ys' tower look like decoration and are ways; "closed" rooms turned out to have a way out.

## Diagnostic build

Reference execution, no GPU, PC tracing (in a game folder):

```text
cmake -S . -B build_diag -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=C:/msys64/ucrt64/bin/gcc.exe
  -DCMAKE_MAKE_PROGRAM=C:/msys64/ucrt64/bin/ninja.exe -DCMAKE_PREFIX_PATH=C:/msys64/ucrt64
  -DSMSGG_ROOT=<abs path to smsggrecomp> -DSMSGG_REGENERATE=OFF -DSMSGG_NATIVE_EXECUTION=OFF
  -DSMSGG_ENABLE_GPU=OFF "-DCMAKE_C_FLAGS=-DSMS_TRACE_PC"
```

- `SMS_RAM_WATCH=<hexaddr>|ALL` + `SMS_RAM_WATCH_FRAME=n`: writes with call chain. `SMS_RAM_WATCH=FFFC` is a
  good bank check (every interrupt epilogue must restore `$80`). `SMS_VRAM_WATCH` / `_FRAME` the same for
  VRAM.
- `SMS_DIFF_ADDR=<hex,...>` (<= 256 functions) + `SMS_DIFF_LO / HI=<frames>` + `SMS_DIFF_MAX=1`:
  per-function recomp-vs-interpreter state diff (`DIVERGES` with registers / RAM); `SMS_DIFF_TRACE=1` finds
  the first divergent instruction. Reliable for leaf functions, noisy for outer ones (interrupt placement).
  Function list: `grep -o -E "func_[0-9A-F]{4}" generated/<prefix>_funcs.h`.
- `-DSMSGG_NATIVE_SPANS=OFF` turns off straight-line span fusion.
- Cycle profile of our ROM code: the same build with `"-DCMAKE_C_FLAGS=-DSMS_CYC_WATCH"` adds `--cyc-watch <addr>
  <csv>` (one address a run: each hit's Z80 cycle count and registers). A scripted run is deterministic, so the
  hit lists of two addresses (a routine's entry and the next step) give its cycles; filter to the window that
  matters, since banks that share a slot share addresses.

## Env vars

- Runs: `SMS_NO_SAVE=1` (no save is written, and none is read: a test that needs one takes `SMS_SAVE_DIR=<dir>` with a copy for each run), `SMS_FIXED_R=1`, `SMS_FM=1`, `SMS_STATS=1`, `SMS_RESET_AT=<frame>,...`
  (Reset held 10 frames), `SMS_TEST_KEYS="<frame>:<SDL key name>,..."` (injects key presses;
  also `pad:<button>` and `axis:<trigger>`, e.g. `pad:leftshoulder,pad:back,axis:lefttrigger`; keys with the
  same frame are sent one after another, also while the menu has the emulation paused). Window shots of a
  menu page: `"<f>:F1,<f>:Down,<f>:Return"` + `SMS_WINDOW_SHOT_GFRAME=<f>` + `SMS_WINDOW_SHOT_SKIP` larger
  than 3 x the number of keys.
- `SMS_CSTACK_LIMIT=<bytes>`: when the C stack of a game that throws its Z80 stack away is unwound (default 256 KB; 0 = at
  every chance: run a game's suite once with it). `SMS_STATS=1` prints `cstack_max` and `restarts`.
- State: `SMS_STATE_LOG=<file>` + `SMS_STATE_EVERY=N` + `SMS_STATE_SKIP=lo-hi` (RAM / VRAM / CRAM hash per N
  frames; works with `--interp`), `SMS_COVERAGE=<file>`.
- Pictures: `SMS_HUD_SHOT=1` (HUD into `--dump-frame` PNGs), `SMS_WINDOW_SHOT=<ppm>` +
  `SMS_WINDOW_SHOT_FRAME=n` (presented frames) / `SMS_WINDOW_SHOT_GFRAME=n` (emulated frame) /
  `SMS_WINDOW_SHOT_SKIP=k` / `SMS_WINDOW_SHOT_EXIT=1` (the composed window incl. panel and hi-res layers;
  works with `--hidden --speed 40`).
- Logs: `SMS_VDPLOG=<file>` (every VDP port write with pc, stack words, last 6 function entries; recomp
  and `--interp`), `SMS_FMLOG=<file>` (FM register writes + pc), `SMS_PSGLOG_IX=<file>` (PSG writes `frame pc
  ix iy value`, FM to `<file>.fm`: finds a sound driver's channel slots), `SMS_SPRITE_SCAN=N` (frames with a
  line of >= N sprites), `SMS_IRQ_TRACE` / `SMS_IRQ_LO` / `SMS_IRQ_HI`, `SMS_IC_TRACE`, `SMS_MISSBANK`,
  `SMS_RING_DUMP_FRAME`.
- Options: `QOL_INI_DUMP=<file>` (our games: the options as each load left them, written in the ini's format,
  also with `SMS_NO_SAVE`), `<GAME>_QOL_INI=<file>` (another ini; GAME = PS, GV, MW, GAW, U4, WB3, YS, ML, MW5).
- Recompiler: `SMSREC_DEFER_LOG=1` (calls into a slot whose bank is unknown), `SMSREC_PUSHJP_LOG=1` (jumps with an own word on the
  stack), `SMSREC_GAP_LOG=1` (fall-through gaps), `SMSREC_TRUNC_LOG=1` (truncated traces),
  `SMSREC_DF_LOG=1` (every stack-dataflow claim), `SMSREC_DF_DUMP=<hex start>` (per-instruction states),
  `SMSREC_DROP_LOG=1` (each function left out because nothing reachable refers to it, with its C size),
  `SMSREC_WHO=<hex addr>:<bank>` (bank -1 = fixed: which traced function registered that entry, at which
  instruction, in which discovery pass), `SMSREC_KEEP_ALL=1` (leave nothing out: compare with an older
  recompiler's output), `SMSREC_OLD_PUSHCALL=1` (`push cont ; call F` read as a call with a continuation
  without proving that F can drop its return address, as before).

## Gotchas

- A crash writes `[runner] CRASH: ...` (kind, frame, Z80 pc / sp, last function entries) to stderr, so to the
  launcher's `run.log` (`runner/main.c crash_report`, Windows). "stack overflow" = recompiled code looping
  without returning: check whether `--interp` hangs on the same input (then the ROM itself loops).
- **One ninja per build folder**: a second start fails with "failed recompaction: Permission denied" (use
  another `-Build <dir>`).
- A PowerShell script that runs a native program with `2>&1` under `$ErrorActionPreference = 'Stop'`: Windows
  PowerShell 5.1 (the launcher's `powershell`) stops at the program's first stderr line (NativeCommandError; the
  runner writes its messages there, so the old `check.ps1` stopped at once), PowerShell 7 does not, and neither
  stops on a failing exit code. Run natives with `'Continue'` and check `$LASTEXITCODE` (`Tools/game.ps1`
  `Invoke-Quiet`); test a script with both `powershell -File` and `pwsh -File`. For regressions run the exe
  directly (`SMS_NO_SAVE=1 <exe> <rom> --frames N --press-file ...`): `check.ps1` filters the output.
- Patched-ROM file names contain `[ ]`: pass them from bash as `cygpath -m` paths (MSYS mangles them).
- A `( ... ) &` wrapper reports "completed" at once while the job keeps running: wait on a log file or
  marker.
- "entry trail" addresses in `dispatch_misses.log` are function entry ids (e.g. `0008` = `rst_08`), not
  where the bad jump came from.
- Bash heredocs turn `\\` into `\` and mangle `\n` in C strings: write scripts with the Write tool.
- `tools/build_game.ps1` (so every `build.ps1`) passes `-DSMSGG_ROOT` = the engine it lives in, whatever a
  game's CMakeLists says: to build against a scratch copy of the engine, run `cmake` directly with
  `-DSMSGG_ROOT=<copy>` (else the "changed" build silently uses the unchanged engine), or build in a scratch
  project tree: `Recomp/smsggrecomp`, `Common`, `ROMs`, `Images`, `Tools` as junctions (`cmd //c mklink /J <link>
  <target>`, the engine one to the copy) and copies of the game folders' build inputs (`game.toml`,
  `CMakeLists.txt`, `build.ps1`, manifests, `*.ini`). Two such trees (old and new engine) give fair timings.
- The Check workflow's MSYS2 has only what `check.yml` installs (gcc, cmake, ninja, SDL2, mesa) plus the base
  (coreutils, sed, grep): no diffutils (`cmp`, `diff`), so `tests/run_selftests.sh` compares with `cksum`. Git
  Bash here has no `bc` (use `awk`).
- The window's CPU use / frame rate: `--window 3 --hidden --frames 3000` paces like play without showing a
  window; read the process's CPU time at the end (PowerShell `Start-Process -PassThru`, `TotalProcessorTime`)
  and check the wall time (3000 frames = 50.1 s at 59.92 fps, + about 1 s start-up).
