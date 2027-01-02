# CLAUDE.md — 8-bit PC Recompiler

Native PC builds of 8-bit Sega games (Master System; Game Gear later) by static recompilation of the
Z80 ROM to C (engine `Recomp/smsggrecomp`, fork of mstan/smsggrecomp), plus optional QoL features in
C/SDL2. Main games: Phantasy Star (base = Rev A; 16 more builds incl. PSRP 2.6.1), Golvellius (+ our
ROM patch Golvellius Plus), Miracle Warriors, Golden Axe Warrior, Ultima IV, Wonder Boy III, Wonder Boy in Monster Land, Wonder Boy in Monster World, Ys; Sonic 1/2/Chaos only as
engine regression tests.
The engine has its own `Recomp/smsggrecomp/CLAUDE.md` + `PRINCIPLES.md`: read them before touching
the recompiler or runner.

## Docs: read what you need

This file holds what applies to any task; details are in `Docs/notes/`. Those files are long (up to
20 KB): search them for the feature, address or option name and read those sections, not the whole file.

| File (in `Docs/notes/`) | Read before working on |
| --- | --- |
| `phantasy-star.md` | PS builds, PSRP, shared RAM / ROM facts, PS testing, PS plans |
| `phantasy-star-maps.md` | PS dungeon map and its pictures from the ROM, overworld map, MAP page, side panel, save-slot preview |
| `phantasy-star-options.md` | PS menu pages and every option with its hooks, sound chip / volume |
| `golvellius.md` | Golvellius ROM, recompiling, RAM / ROM facts, sound, plans |
| `golvellius-options.md` | Golvellius PC options and their hooks, password save slots, test routes |
| `golvellius-maps.md` | Golvellius MAP page, side panel, dungeon map, area names / cave info |
| `golvellius-plus.md` | Our Golvellius ROM patch (build, bank rules, hooks, saves, options, map), PC build, slot preview |
| `miracle-warriors.md` | MW ROM / RAM facts, options and hooks, map, side panel, slot preview, Plus plan |
| `golden-axe-warrior.md` | GAW ROM / RAM facts (dispatch helpers, rooms, labyrinths), options, maps, slot preview, tests |
| `ultima-iv.md` | Ultima IV ROM / RAM facts (tasks, texts in the code, maps, people, spells, moongates, virtues, saves), options, menu pages, tests |
| `wonder-boy-3.md` | Wonder Boy III ROM / RAM facts (rooms, exits, passwords, sound), MAP page, side panel, options, PASSWORD MEMORY, tests, plans |
| `monster-land.md` | Wonder Boy in Monster Land ROM / RAM facts (steps, areas and rounds, doors, sound), MAP page, side panel, options, CONTINUE, tests, plans |
| `monster-world.md` | Wonder Boy in Monster World ROM / RAM facts (rooms, doors, chests, shops, passwords, bosses, story), MAP page, side panel, options, PASSWORD MEMORY, tests, plans |
| `ys.md` | Ys ROM / RAM facts (states, items, saves, maps and exits, the market's bug), MAP page, side panel, options, tests, plans |
| `engine.md` | Recompiler (game.toml keys, insn hooks, idioms, misses), runner (CLI, saves, Pause, HUD, art, video, sound), Sonic, upstream changes |
| `options-spec.md` | The agreed common options menu for all four games (pages, values, rules); before any option work |
| `testing.md` | Lockstep, soaks, what to do when the two sides differ, coverage, diagnostic build, debug env vars, gotchas |
| `launcher-and-release.md` | Launcher, patched ROMs, art / titles, Export and the games' icons, release zip, packages for hack sites, Sandbox test, workflows, release flow |
| `history.md` | Names, layout decisions, repos, licenses, public repo + `main` ruleset, new PC / moving the project |
| `references.md` | Links (tools, disassemblies, audio references) |

**Keeping docs current:** when behavior changes, edit the matching note in place so it describes how
things work now; no dated build logs (git, the PRs and `CHANGELOG.md` have those). Add to this file
only what every task needs.

**Lessons (user, 2026-12-23):** every fix also records its lesson where the next task will look, so the
same mistake is not made twice: a ROM fact in the game's note, a method in `engine.md` / `testing.md`, a
trap any task can hit in Gotchas below.

## Rules for every task

- **Never commit or push without the user's explicit go-ahead.** Engine first: in `Recomp/smsggrecomp` a
  branch + PR to `sms-pc-recompiler` (that repo is a fork: GitHub's "new PR" link targets mstan's upstream,
  so give a compare link with `PaJson/smsggrecomp` as base); after the user merged it,
  `git add Recomp/smsggrecomp` + commit here.
- **`main` takes no direct pushes** (ruleset, no bypass): every change here, even a one-line doc fix,
  goes on a branch + PR; the user merges once the required status check `check` has passed. No force
  push, no deleting `main`. Tags are not covered.
- Releases (repo is public): follow "Release flow" in `launcher-and-release.md`; tag only on the
  user's word.
- Nothing ROM-derived or SEGA artwork in git or in a release: no ROMs, `generated/`, game exes,
  captured `(title)` pictures, `Images/<platform>/`. Only `Images/*.png|ico` (the app's own art).
- Every game option defaults to the original game (one exception, the user's word: Ys' BUG FIXES is on); features are our own C hooks (`[insn_hooks]`,
  frame hooks), not third-party patch files at run time.
- Never edit generated C: fix the recompiler, regenerate.
- After engine changes: `sh tests/run_selftests.sh` (engine root); regenerate all games into a scratch
  folder and diff (`sh Tools/sms/regen_all.sh <dir>`); lockstep the affected games.
- Claim "verified" only with a test (lockstep / soak / screenshot); the user verifies by playing.
- Discuss big features with the user before building them.

## Toolchain

MSYS2 `C:\msys64` (UCRT64 gcc, cmake, ninja, SDL2; MINGW64 is deprecated upstream), not on the normal PATH: bash
`export PATH=/c/msys64/ucrt64/bin:$PATH`, PowerShell `$env:PATH="C:\msys64\ucrt64\bin;$env:PATH"`.
Python scripts: `python -I`.

## Layout

| Path | What |
| --- | --- |
| `Games/<platform>/<slug>/` | one folder per ROM (made by `Tools/mkgame.py`): game.toml, CMakeLists, build/check/play.ps1 (wrappers of `Tools/game.ps1`) |
| `ROMs/<platform>/` (+ `Patches/`, `Patched/`) | the user's ROMs and patch downloads (git-ignored) |
| `Common/<platform>/<Game>/` | our per-game hook code (PS, Golvellius, MW, GAW, Ultima IV, Wonder Boy III, Monster Land, Monster World, Ys) |
| `Common/<platform>/Shared/`, `hooks.cmake` | code all our games share (option table: F1 pages + ini, volume, panel box); `sms_add_hooks` |
| `Patches/<platform>/<Game>/` | our own ROM patches (the four Plus patches; PS Plus's source in parts: `src/`; built files in `dist/`) |
| `Recomp/smsggrecomp/` | engine submodule (recompiler + runner); `External/wla-dx` assembler submodule |
| `Launcher/` | the launcher (`launcher.c`, `release_build.c`) |
| `Tools/` shared, `Tools/<platform>/` game-specific | scripts; `Tools/test_input/rand{1,2,3}.txt` soak inputs |
| `ThirdParty/` | files passed on unchanged (PSRP 2.6.1 zips) |
| `Images/` | app art at top level (committed); `Images/<platform>/` = user's art (never commit) |
| `Fonts/` | downloaded 8x8 fonts for the ROM patches (git-ignored, never re-host) |
| `Release/` | output of `Tools/make_release.py` (git-ignored) |

Paths from a game folder: ROM `../../../ROMs/sms/<file>`, engine `../../../Recomp/smsggrecomp`.

## Everyday commands

```sh
python -I Tools/mkgame.py <slug> "<ROM file>" "<title>" [--platform sms] [--template ...] [--hooks ps|none]
Games/sms/<slug>/build.ps1        # recompile + build (cmake --build alone does NOT regenerate)
Games/sms/<slug>/check.ps1        # headless soak: misses, [stack] lines (all three = Tools/game.ps1)
Games/sms/<slug>/play.ps1         # or Launcher.cmd
sh Tools/lockstep.sh <slug> <outdir> <frames> Tools/test_input/rand1.txt   # recomp vs --interp
sh Tools/sms/ps_suite.sh lockstep|qol <outdir> [slug] [ini]                # 56 PS scenarios (dungeon map pictures: Tools/sms/ps_mapart_test.c)
sh Tools/sms/gaw_suite.sh <outdir> [frames]                                # 20 GAW scenarios
sh Tools/sms/u4_suite.sh <outdir> [scenario...]                            # 70 Ultima IV scenarios (+ u4_map_test.py: can every map reach 100 %, check marks)
sh Tools/sms/wb3_suite.sh <outdir> [scenario...]                           # 56 Wonder Boy III scenarios (+ wb3_map_test.py: every room on the map, 100 %; wb3_cheat_test.py: moves, shops; wb3_form_test.py: his form; wb3_pass_test.py: PASSWORDS)
sh Tools/sms/ys_suite.sh <outdir> [scenario...]                            # 59 Ys scenarios (+ ys_test.py: doors on the map, BUG FIXES)
sh Tools/sms/ml_suite.sh <outdir> [scenario...]                            # 53 Wonder Boy in Monster Land scenarios (+ ml_cheat_test.py: gates, jumps, no traps)
sh Tools/sms/mw5_suite.sh <outdir> [scenario...]                           # 59 Wonder Boy in Monster World scenarios (+ mw5_map_test.py: can every region reach 100 %; mw5_cheat_test.py: jumps, water, no traps)
sh Tools/sms/scen_suite.sh <sonic2|sonic2-rev1|sonicchaos> <outdir>         # 45 / 45 / 58 Sonic scenarios, after an engine change (their routines: object_scripts.py <slug> --check)
sh Tools/sms/scen_suite.sh <u4|wb3|ys|ml|mw5|sonic..> jumps <outdir>        # after a change of a scenario file: does every jump arrive?
sh Tools/verify_game.sh <slug>
python -I Tools/sms/ps_menu_test.py <outdir> [old exe dir] [new exe dir]    # every row of Phantasy Star Plus' own OPTIONS menu
python -I Tools/lint_md.py [file.md...]                                     # Markdown: the rules of VS Code's markdownlint, before every commit
python -I Tools/check_patch_versions.py                                     # our ROM patches: numbers (app_info.toml), readmes, built files
python -I Tools/make_patch_packages.py                                      # Dist/ROM patches: the four patches packed for hack sites, with pictures
python -I Tools/make_release.py [--zip]                                     # release zip (no ROMs needed)
Tools/sandbox_test.ps1 [-Zip <zip>]                                        # test a release zip in Windows Sandbox
```

## Testing essentials (details: `testing.md`)

- Lockstep (recomp vs `--interp`) is the correctness metric: "differ 0", every byte of every frame, the stack too (both
  sides are exact since 2026-12-26, random numbers from R too; no difference is "timing"). AGES En: lockstep with `PS_SOUND_CHIP=fm`.
- `SMS_NO_SAVE=1` for reproducible runs; for scripted tests run the exe directly (`check.ps1` filters the output).
- More test tools (smoke runs, all games old vs new, F1 options old vs new, the PS Plus MAP tests): `testing.md`
  "Test tools".
- Any `[stack] call at ...` line or dispatch miss (`dispatch_misses.log`) is a bug to analyze
  statically (no hand-added entries from the log alone). Check "stopped after N frames" = requested.

## Gotchas

- Bash tool: heredocs turn `\\` into `\` (and mangle `\n` in strings): write scripts with the Write tool.
- MSYS mangles `[ ]` in paths: pass ROM paths as `cygpath -m` from bash.
- One ninja per build dir at a time.
- Our scripts have no `--help`: read the first lines instead. An option a script does not know can start it (2026-12-26: `make_release.py --help` deleted and refilled a release folder; it refuses unknown options now).
- `dispatch_manifest.txt` seeds the recompiler: delete stale/junk seeds when static analysis is fixed.
- `[jump_tables] bank`: -1 for fixed-slot targets, the slot-2 bank otherwise.
- "differ 0" is not proof that a test did anything: a jump the game does not see is lost, often with all after it (`testing.md` "Coverage"); count what was reached.
- A new game with 0 misses is not proof that all code is translated: code no test reached logs nothing. Compare the
  translated addresses with the code banks (Ultima IV's shops were missing that way; `engine.md` "Call contract").
- Many `fall-through gaps` in the recompile log (`SMSREC_GAP_LOG=1` lists them) = data decoded as code, e.g. a
  table entry that points at data: check every target's bytes (Golvellius' bank-5 asset table was 14 x data).
- C text with a `%` is never a printf format (`snprintf(b, n, label)`; MW's ENCOUNTERS showed "100(ORIGINAL)"):
  use `"%s"` or `%%`. Check new C with `gcc -fsyntax-only -Wall -Wextra -Wno-unused-parameter
  -Wno-misleading-indentation` (+ the game's `-D` / `-I` flags); over hook code, runner and launcher it reports
  only `s_pages` in `hud.c` (a missing initializer, harmless).
- A change that must not change behavior (cleanup, refactor, host code): prove it with
  `Tools/compare_builds.sh` (old exe vs new, state for state), not only with "0 misses".
- A VS Code tab holding a file's old text can be saved back over Claude's change (autosave; `CHANGELOG.md`
  lost two lines that way): run `git diff --stat` before every commit.
- **No windows in the user's way:** never open a file in VS Code (`code <file>` takes the focus away, whatever the user is doing; no setting stops it): `python -I
  Tools/lint_md.py` checks every new or changed `.md` with the editor's own extension, without a window. Games in tests run with `--hidden`, the launcher with `SDL_VIDEODRIVER=dummy`.

## Current state (replace, don't append)

- Latest release v0.9.4 (2027-01-02, on the user's word): Wonder Boy III's page FORMS and starting the game with a password. v0.9.3 (2026-12-29): Sonic 2 / Sonic Chaos without dispatch misses, all else
  as in v0.9.2 of the same day: Wonder Boy III's map to the end of the game, cheats for the three Wonder Boy games. v0.9.1 (2026-12-26): every PC map can really reach 100 % EXPLORED and then opens whole, Phantasy Star's caves on the map, Export with an icon per game, the ROM patches'
  zips as downloads of their own. v0.9.0 the same day: five new games, the ones below, released before the user played them. No release or tag until the user says so.
- The four ROM patches are packed for hack sites (user's wish, 2026-12-26): `Dist/ROM patches/` with "HOW TO PUBLISH.txt" (`launcher-and-release.md` "Packages for hack
  sites"). Where and when to publish is the user's decision; they carry the number 0.9.1 (not changed since). The GitHub release has them, too, each as a zip of its own (`release.yml`). In another emulator (Cega) three of
  the four were compared, Golvellius Plus not.
- **Ultima IV**, PC build (user, 2026-12-25; a Plus patch later): the game (70 scenarios exact), FM sound, MAP, NOTEBOOK, SPELLS,
  MOONGATES, VIRTUES (hidden unless switched on), SOUND TEST, AUTO BATTLE (FIGHT ALL / SPARE HARMLESS), the common options, the side panel.
  The user has begun to play it (2026-12-26; first finding: the map of Britain, fixed).
- **Wonder Boy III**, PC build (2026-12-25): the game (56 scenarios exact, all rooms, enemies, the ending), MAP (the whole world), side panel, FM sound, the common
  options, PASSWORD MEMORY, the other title screen. The user plays it since 2026-12-29. New in v0.9.2, from that: the map goes on after the first dragon, rooms behind doors are on it and
  count, WHOLE MAP shows what is missing, AP / DP / CP in the panel, INFINITE JUMPS, INFINITE KEYS, NO WATER SLOWDOWN; FREE SHOPS
  asks for no CP either. New in v0.9.4 (the user's wishes of 2027-01-02): page FORMS (ALL FORMS, CHANGE ANYWHERE with X / Y), PASSWORDS starts the game with any password, the secret one too.
- **Ys**, PC build (2026-12-26): the game (59 scenarios exact), MAP (doors he used carry numbers), side panel with slot preview, the common options, HEAL ANYWHERE, BUG FIXES (a
  crash of the original in the village market; on by default). No FM sound (not in this ROM). Not played yet.
- **Wonder Boy in Monster Land**, PC build (2026-12-26): the game (53 scenarios exact), MAP (all rounds, the castle's ways), side panel, the common options, FM sound, its
  Japanese texts, CONTINUE (after Game Over, from the title screen, a page with every round reached). New in v0.9.2: INFINITE JUMPS, INFINITE KEYS (the user's wish). Not played yet.
- **Wonder Boy in Monster World**, PC build (2026-12-26): the game (59 scenarios exact), MAP (the whole world), side panel, the common options, PASSWORD MEMORY.
  New in v0.9.2: INFINITE JUMPS, NO WATER SLOWDOWN (the user's wish). Not played yet.
- Decided: common options pages for all four games, patched into the ROMs (`Docs/notes/options-spec.md`); the PC
  overlay is for maps / stats; no raised level / money maximums; vehicle quick-mount (X / Y) stays PC-only.
  Original-game saves must always load in our patched ROMs; with every option off a patched game looks and plays
  as released (user, 2026-12-14). All game profiles (Sonic too) stay in the release.
- Built (in v0.7.0): four Plus patches (512 KB or more), each with GAME = NORMAL (default) / PLUS in the title
  screen's OPTIONS, the pages MULTIPLIERS, TRAVEL, HELPERS, CHEATS, FIXES, SOUND TEST (title only) and OTHER (SET
  DEFAULTS last), and a Pause menu; the F1 overlay groups its options the same way. PS Plus (BATTLES stays on
  TRAVEL): TELEPORT, item sorting, AUTO BATTLE, FULL WORDS, LETTERS / FONT, ADD ITEM, SOUND = PSG / FM (the
  Japanese driver imported into bank 44 by the launcher; FM level vs PSG is a guess, the user listens) and MAP
  (floors, planets, towns, full view, dungeons grouped by planet; `Patches/sms/PhantasyStar/RESEARCH.md` "The
  map"). GAW Plus: TELEPORT and MAP. MW Plus: STATS and TELEPORT. GV Plus: OVERWORLD MUSIC (the unlock / theme
  branches are not played yet).
- Built in v0.8.0: MW AUTO BATTLE (OFF / EVEN / BEST, `miracle-warriors.md` "AUTO BATTLE") and MINI MAP in PS Plus dungeons
  (OFF / NORTH / AHEAD, `Patches/sms/PhantasyStar/RESEARCH.md` "MINI MAP"). PS item stacking is dropped (SORT is enough).
- The user's play test goes on (findings -> fix, PR); the checklist is a page the user ticks (link in the memory note).
- Not tried by the user yet: MW AUTO BATTLE; PS Plus MINI MAP; everything new in v0.7.0 (PS Plus MAP, SOUND TEST and ADD ITEM were tested by
  driving the game), the Golvellius Plus map page and full-size screen; MW unlimited money in a shop (nor in
  tests); MW Plus FREE SHOPS / FANGS, RUN AWAY and a real cavern (nor in tests); PS Plus FULL WORDS when selling
  in a shop (nor in tests); Golvellius Plus save-slot preview; saving from Game Over; a patched game in the
  launcher's Build all queue (worked in the Dist builds); GAW CRYSTAL RETURN after a real boss fight (tested with a
  spawned heart).
- The 2026-12-23 review is done (v0.7.1: #150-#161, PaJson/smsggrecomp#6-#10). Kept for later: a shared options
  include with the next Plus patch (plan in `options-spec.md` "The OPTIONS code in the four Plus patches").
- Later: in-ROM maps for MW.
