# CLAUDE.md — 8-bit PC Recompiler

Native PC builds of 8-bit Sega games (Master System; Game Gear later) by static recompilation of the
Z80 ROM to C (engine `Recomp/smsggrecomp`, fork of mstan/smsggrecomp), plus optional QoL features in
C/SDL2. Main games: Phantasy Star (base = Rev A; 16 more builds incl. PSRP 2.6.1), Golvellius (+ our
ROM patch Golvellius Plus), Miracle Warriors, Golden Axe Warrior; Sonic 1/2/Chaos only as engine
regression tests.
The engine has its own `Recomp/smsggrecomp/CLAUDE.md` + `PRINCIPLES.md`: read them before touching
the recompiler or runner.

## Docs: read what you need

This file holds what applies to any task; details are in `Docs/notes/`. Those files are long (up to
20 KB): search them for the feature, address or option name and read those sections, not the whole file.

| File (in `Docs/notes/`) | Read before working on |
| --- | --- |
| `phantasy-star.md` | PS builds, PSRP, shared RAM / ROM facts, PS testing, PS plans |
| `phantasy-star-maps.md` | PS dungeon / overworld map, MAP page, side panel, save-slot preview |
| `phantasy-star-options.md` | PS menu pages and every option with its hooks, sound chip / volume |
| `golvellius.md` | Golvellius ROM, recompiling, RAM / ROM facts, sound, plans |
| `golvellius-options.md` | Golvellius PC options and their hooks, password save slots, test routes |
| `golvellius-maps.md` | Golvellius MAP page, side panel, dungeon map, area names / cave info |
| `golvellius-plus.md` | Our Golvellius ROM patch (build, bank rules, hooks, saves, options, map), PC build, slot preview |
| `miracle-warriors.md` | MW ROM / RAM facts, options and hooks, map, side panel, slot preview, Plus plan |
| `golden-axe-warrior.md` | GAW ROM / RAM facts (dispatch helpers, rooms, labyrinths), options, maps, slot preview, tests |
| `engine.md` | Recompiler (game.toml keys, insn hooks, idioms, misses), runner (CLI, saves, Pause, HUD, art, video, sound), Sonic, upstream changes |
| `options-spec.md` | The agreed common options menu for all four games (pages, values, rules); before any option work |
| `testing.md` | Lockstep, soaks, known drifts, coverage, diagnostic build, debug env vars, gotchas |
| `launcher-and-release.md` | Launcher, patched ROMs, art / titles, release zip, Sandbox test, workflows, release flow |
| `history.md` | Names, layout decisions, repos, licenses, public repo + `main` ruleset, new PC / moving the project |
| `references.md` | Links (tools, disassemblies, audio references) |

**Keeping docs current:** when behavior changes, edit the matching note in place so it describes how
things work now; no dated build logs (git, the PRs and `CHANGELOG.md` have those). Add to this file
only what every task needs.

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
- Every game option defaults to the original game; features are our own C hooks (`[insn_hooks]`,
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
| `Games/<platform>/<slug>/` | one folder per ROM (made by `Tools/mkgame.py`): game.toml, CMakeLists, build/check/play.ps1 |
| `ROMs/<platform>/` (+ `Patches/`, `Patched/`) | the user's ROMs and patch downloads (git-ignored) |
| `Common/<platform>/<Game>/` | our per-game hook code (PS, Golvellius, MW, GAW) |
| `Patches/<platform>/<Game>/` | our own ROM patches (Golvellius Plus; built files in `dist/`) |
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
Games/sms/<slug>/play.ps1         # or Launcher.cmd
sh Tools/lockstep.sh <slug> <outdir> <frames> Tools/test_input/rand1.txt   # recomp vs --interp
sh Tools/sms/ps_suite.sh lockstep|qol <outdir> [slug] [ini]                # 56 PS scenarios
sh Tools/sms/gaw_suite.sh <outdir> [frames]                                # 20 GAW scenarios
sh Tools/verify_game.sh <slug>
python -I Tools/make_release.py [--zip]                                     # release zip (no ROMs needed)
Tools/sandbox_test.ps1 [-Zip <zip>]                                        # test a release zip in Windows Sandbox
```

## Testing essentials (details: `testing.md`)

- Lockstep (recomp vs `--interp`, `SMS_FIXED_R=1`) with "final SAME" is the correctness metric;
  isolated one-checkpoint blips = interrupt timing. AGES En: lockstep with `PS_SOUND_CHIP=fm`.
- `SMS_NO_SAVE=1` for reproducible runs; run the exe directly (check.ps1 aborts on stderr).
- Any `[stack] call at ...` line or dispatch miss (`dispatch_misses.log`) is a bug to analyze
  statically (no hand-added entries from the log alone). Check "stopped after N frames" = requested.

## Gotchas

- Bash tool: heredocs turn `\\` into `\` (and mangle `\n` in strings): write scripts with the Write tool.
- MSYS mangles `[ ]` in paths: pass ROM paths as `cygpath -m` from bash.
- One ninja per build dir at a time.
- `dispatch_manifest.txt` seeds the recompiler: delete stale/junk seeds when static analysis is fixed.
- `[jump_tables] bank`: -1 for fixed-slot targets, the slot-2 bank otherwise.
- Many `fall-through gaps` in the recompile log (`SMSREC_GAP_LOG=1` lists them) = data decoded as code, e.g. a
  table entry that points at data: check every target's bytes (Golvellius' bank-5 asset table was 14 x data).

## Current state (replace, don't append)

- Latest release v0.7.0 (2026-12-23). What is on `main` since then: `CHANGELOG.md` "Unreleased" (start that
  section with the first change after it). No release or tag until the user says so.
- Decided: common options pages for all four games, patched into the ROMs (`Docs/notes/options-spec.md`); the PC
  overlay is for maps / stats; no raised level / money maximums; vehicle quick-mount (X / Y) stays PC-only.
  Original-game saves must always load in our patched ROMs.
- Built: four Plus patches, all shipped in the release. Golvellius Plus and Phantasy Star Plus have all their
  option pages and a Pause menu; PS Plus also TELEPORT, item sorting, AUTO BATTLE (PAUSE starts it) and FULL WORDS
  (item / enemy names, wider windows), and a start screen OPTIONS entry with GAME = NORMAL (the released game,
  default) / PLUS, `<NEXT>` in the item list with PLUS, LETTERS = SMALL with FONT = PRISTINE (text, menus and windows; STATS window spelled out with FULL WORDS). Miracle Warriors Plus: Pause menu with STATS and OPTIONS (title screen:
  Pause = OPTIONS). Golden Axe Warrior Plus: all four option pages on the start screen and, with
  PLUS, behind the pause box's OPTIONS, plus TELEPORT and MAP (rooms seen, kept with the save). PAUSE in OPTIONS
  asks SET DEFAULTS? (GV, PS, MW). All are 512 KB or more: room for in-ROM maps.
- With every option off a patched game should look and play as released (user, 2026-12-14).
- Option pages (2026-12-19, in all four Plus ROMs and the F1 overlay): MULTIPLIERS, TRAVEL, HELPERS, CHEATS, FIXES, SOUND TEST (title
  only), OTHER (SET DEFAULTS last); rules in `options-spec.md`. PS Plus keeps BATTLES on TRAVEL (5-row window). MW Plus has TELEPORT now
  and Golvellius Plus has OVERWORLD MUSIC (the unlock / theme branches are not played yet).
- Next, in this order:
  1. PS Plus PSG / FM: DONE (2026-12-15, PR pending merge). SOUND = PSG / FM in the OTHER page of OPTIONS (start screen and in-game),
     the Japanese sound driver imported into bank 44 by the launcher (also later, when such a ROM turns up: the game is built
     again), `Tools/sms/ps_fm.py` and the window tool `Tools/sms/ps_plus_tool.py`; details in `phantasy-star-options.md` "Sound of
     Phantasy Star Plus". Engine: `[sound] fm_unit`, `[game] crc_mask_bank`. FM level vs PSG is a guess: the user listens.
  2. SOUND TEST page in the start screen OPTIONS: DONE for PS; MW, Golvellius and GAW too (2026-12-19; GV plays through the game's `$0E21`, no stub needed). Done (2026-12-19, branch `ps-plus/sound-test`; details in
     `phantasy-star-options.md`). Tested by driving the start screen (RAM / audio), the user has not tried it.
  3. PS "add item": ROM side DONE (2026-12-19, branch `ps-plus/add-item`): ADD ITEM row on the CHEATS page of the in-game
     OPTIONS (all 64 items by category, none hidden, one per press, free slot check; `phantasy-star-options.md`); the F1 overlay
     (every PS build) has it on the ITEMS page too (branch `ps-pc/overlay-add-item`).
  4. PS Plus MAP: DONE (2026-12-20, PR #134 / #135): the Pause menu's MAP shows the dungeon floors explored and the planets
     seen (per save slot, in a second 16 KB of battery RAM: 32 KB needed); details in `Patches/sms/PhantasyStar/RESEARCH.md`
     "The map". Built while the user slept; the defaults picked then are in the memory note. Not tried by the user.
     Towns (half size, the game's pixels) and a floor's ZOOM (16 px symbols): DONE 2026-12-21; the console makes those
     pictures from the ROM (no SEGA art in the patch). Full view (button 2: planets and towns at the game's size,
     gliding, the frame at rest), framed pages and a loading screen on every page / view change: DONE 2026-12-23
     (PR #143; the half-size planet ZOOM it replaced was removed in #145). Also 2026-12-23: no lost music ticks while
     MAP makes pictures and a 16 px full-view mark (#146); dungeons as groups: Left / Right = planet, its towns, its
     dungeons, Up / Down = floors (or planets), shared floors split into one page per place (#147). Not tried by the
     user yet. A PiP map in dungeons: researched (RESEARCH.md), mockups shown; the user decides.
  - PS item stacking: the user is undecided; do not build it without a yes.
  - MW AUTO BATTLE: only if enemy weaknesses make it possible to pick the right character.
- Later: in-ROM maps for MW.
- Built, not yet tried by the user in play: everything new in v0.7.0, the Golvellius Plus map page and
  full-size screen. The user is play testing (findings -> fix, PR); PR #99-#107 are such fixes and features. The
  test checklist is a page the user ticks (link in the memory note).
- Not specifically tried by the user: MW unlimited money in a shop (nor in tests); MW Plus FREE SHOPS / FANGS,
  RUN AWAY and a real cavern (nor in tests); PS Plus FULL WORDS when selling in a shop (nor in tests);
  Golvellius Plus save-slot preview; saving from Game Over (also not re-tested since the in-game OPTIONS entry); a
  patched game in the launcher's Build all queue; GAW CRYSTAL RETURN after a real boss fight (tested with a
  spawned heart).
- All game profiles (Sonic too) stay in the release.
- After that (user's plan): new profiles Ultima IV, Wonder Boy, Ys (ROMs are in `ROMs/sms/`; discuss each before
  building). Toolchain is MSYS2 UCRT64 (MINGW64 was retired upstream; mesa is gone from it).
