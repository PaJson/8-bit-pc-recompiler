# Launcher and release

The launcher (`Launcher/`), the release zip (`Tools/make_release.py`), the GitHub workflows and the release
flow. The launcher's behavior is summed up in the header comment of `Launcher/launcher.c`; this note keeps
the rules, decisions and pitfalls.

## Distribution model

- The repo and the release ship **nothing ROM-derived**: no ROMs, game exes, generated C or captured title
  screens. Players put their own ROMs into `ROMs\sms\`; the launcher builds each game on their PC (the
  recompiled exe is a translation of the ROM's program, so it stays on that PC). A single exe with the ROM
  inside is not wanted.
- No SEGA artwork in git or the release: only the app's own art (`Images/*.png|ico`). The user's covers /
  logos and captured titles live in `Images/<platform>/` (git-ignored).

## Launcher (`Launcher/launcher.c`, `release_build.c`)

- Build: `Launcher.cmd` (root) runs a quick `cmake --build Launcher\build`, falls back to
  `Launcher/build.ps1` (repairs a moved build folder first), then starts `Launcher/build/Launcher.exe`. It
  finds the project root from the exe path. Window title = `APP_NAME` from `app_info.toml`; version shown on
  PRESS START.
- Lists every `Games/<platform>/<slug>/game.toml` whose ROM is present plus unknown `.sms` / `.gg` ("no
  build profile"). ROMs are indexed **by CRC32** (3 subfolder levels, never `ROMs/Patches`): file names do
  not matter. A game's CRC32 = `crc32 = "..."` in game.toml (release) or the CRC32 of its `rom` file
  (developer tree).
- **Patched ROMs**: game.toml `patch_base_crc32`, `patch_crc32`, `patch_name`, `patch_from`, `rom_name`. ROM
  missing + base present -> cyan "Play makes the patched ROM first" (patch found in `ROMs/<platform>/Patches`
  by CRC32, any name, loose or inside a .zip) or orange "Needs the patch file ...". Play applies it (own IPS /
  BPS code, zip reader + stb_image's zlib), checks `crc32`, writes `ROMs/<platform>/Patched/<rom_name>`
  (.tmp + MoveFileEx), rescans. If that replaced an older patched ROM (a new
  release's patch), the program in `build\` is deleted, so it is built again.
  **Every BPS file has the same whole-file CRC32 `2144DF1C`** (it ends with the
  CRC32 of everything before it): a BPS is identified by the CRC32 in its last 4 bytes, an IPS by its file
  CRC32.
- Play = like `play.ps1`: working dir = game folder, `SMS_SAVE_DIR = Games/<slug>/saves`, `--window
  <window_scale>`, no console window (`CREATE_NO_WINDOW`, output -> `run.log`). **Focus**: the game exes are
  console programs, so the launcher calls `AllowSetForegroundWindow(game pid)`, stays visible until the
  game's window exists (EnumWindows by pid, console classes skipped), `SetForegroundWindow`s it, then hides
  (15 s timeout); the runner hands the focus back through `SMS_FRONTEND_PID`.
- Not built -> built first. Developer tree: `build.ps1`; release: `Launcher.exe --build "<game dir>"
  "<rom>"` (hidden child, `build_log.txt`; steps [1/4] SmsRecomp, [2/4] gcc `-O<opt>` on the 18 generated
  files (the 16 parts `<prefix>_full_NN.c` first, then `_dispatch.c`, `_layout.c`), as many at a time as the
  PC has logical processors, [3/4] link with `-lhooks_<Family> -lsmsgg_runner` + libs + `app_icon.o`;
  SDL is linked in, no DLL goes next to the exe; each step also in `build_step.txt`). Release build here (8
  cores, 16 logical): PS Rev A 14 s, Golvellius 25 s, PS Plus 34 s, Miracle Warriors 9 s. Progress bar:
  release step 2 estimated by `compile_estimate_ms` (the parts' total spread over the processors, at least
  the largest part, ~12 s / MB per compiler alone on a core, times logical / physical processors), stops at
  97 %; developer builds show ninja's `[n/m]`.
- Every build runs in a **job object** (`JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`, created suspended, assigned
  before it starts): cancelling (`TerminateJobObject`) or closing the launcher ends the whole tree
  (PowerShell, cmake, ninja, gcc). After a cancel an exe written since the build started is deleted (the
  linker may have been cut off).
- **Build all** (key A / pad X): queues the slugs (not indexes: each build rescans and can reorder) of every
  NOT BUILT or PATCH entry; failures do not stop it; the first failed game is selected at the end. Esc / pad
  B during Build all: first press = stop after this game, second = cancel it too. Not tested yet: a PATCH game
  in the queue, the release `--build` path in a queue.
- **Export** (key E / pad Start; Shift+E: every built game, one per round of the main loop, Esc stops; `Launcher.exe --export <slug>`,
  `--export-all`): `Export/<name>/` (git-ignored) gets `<name>.exe` (a copy switched to the Windows GUI subsystem, so a
  double-click opens no console), `<name>.sms`, the game's `saves/<rom file>.*` (renamed to `<name>.sms.*`) and `*.ini`,
  `ps_item_names.txt`, the title logo as `Images/<name> (logo).*` and, for Phantasy Star, a ROM with the other sound driver in
  `sound/`. `<name>` = the ROM's name; a ROM of ours, `<ROM> [<X> Plus]`, is just `<X> Plus` (`export_stem`). The path has the name twice, so
  Windows' 260 characters are reached soon (the user's own folder is 60 long): then `<name>` is the ROM's name up to its first " - ", " (" or " ["
  (`Miracle Warriors`), or the game's folder name when another game has the same (`ps-japan`; `export_short`; ROMs without a profile do not count).
  A message only when that is too long, too. Test: `LAUNCHER_EXPORT_MAX=<n>` = a smaller limit (33 different names, all programs start).
  The exe and ROM are overwritten on a new export; every other file already there is kept (the player's progress).
  An exe that is not built, or still imports `SDL2.dll`, is built first. The runner does the rest (engine
  note "Command line"). A renamed exe + ROM still start, but the saves keep the old ROM's name.
- **Icon of an exported game** (`game_icon.c`, `export_icon`; user, 2026-12-26: "use something from each ROM"): cut from the game's title screen on the
  player's PC, so nothing of it is in the project. `game.toml` `[game]`: `icon = "x y size"` or `"x y size, x y size"` (the second, closer cut for 40
  pixels and less), `icon_frame = N` (that frame of the opening instead: Wonder Boy III's and Monster Land's hero in the demo), `icon_plus = 1` (a
  "+" sign: our Plus versions); without `icon` the middle of the picture. The player's own `Images/<platform>/<title> (icon).png` wins. Ten sizes,
  each drawn from the picture itself; put in with `UpdateResource` (the old icons out, the rest of the program stays byte for byte). SDL
  takes a window's icon from its program, so the taskbar has it, too.
- Keys (help shows only the device used last, `g_pad_ui`): PRESS START screen (Enter / click / pad Start;
  Esc quits; `splash = 0` skips it); list: Enter / pad A / double click play, R / pad Y rebuild, A / pad X
  build all, E / pad Start export, Esc / pad B / Back = back to PRESS START, Left / Right / LB / RB = one page; during a build Esc
  / pad B cancel (quit = the window's close button). F11 / Alt+Enter fullscreen.
- A message clears when the selection changes unless a build / game runs, or the build itself moved the
  selection to its game (`g_msg_sel`). The cover / logo follow the selection only after it rested 120 ms
  with no direction held (`g_art_sel`: holding a direction flickered through every cover).
- `fit_text()` cuts long text with "..": list names and the 2nd name line in the MIDDLE (both ends stay
  readable: "Golvellius - Valle..[Golvellius Plus]"), status lines at the end. Narrow panels get shorter key
  help. The narrowest window (960 x 540) fits 29 characters per help line.
- Art: background = `launcher.ini background=` > `Images/Background.png` > another picture in `Images/` (not
  Logo / Icon / `(kind)` files) > a generated neutral one; over any background but the app's own, PRESS
  START shows `Logo.png`. Transparent borders are trimmed. Covers `<title> (front)` and logos `<title>
  (logo)` (white outline added) are matched by `runner/art.c` (see `engine.md`); `art.<slug> = <title>`
  overrides. Textures are scaled once in software (alpha-weighted area average), LRU 24, one prepared per
  idle frame.
- **Title screens** (no SEGA art shipped): for every built game without a cover and without `Images/<platform>/<display
  name> (title).png`, the launcher runs `<exe> --title-shot` in the background (one at a time, never during
  a game / build, failures not retried per session); a game not built yet uses `Engine\<platform>\SmsInterp.exe`
  in a release. game.toml `title_frame = N` overrides (Golden Axe Warrior: its title comes after the story, at frame 6200, and
  the launcher showed the story's first picture until 2026-12-26). Delete a file to capture it again. Shown
  pixel-sharp.
- App art: `python -I Tools/make_icon.py [<Images dir>]` -> `Images/Icon.ico` (16-96 px from `Icon.png`, 128 +
  256 from `IconLarge.png`). The pictures are real-alpha PNGs (the edge pixels were un-blended from an old
  white background; a yellow color key left a halo).
- `launcher.ini` (root, git-ignored; `Launcher/launcher.ini.sample`): `background`, `panel = right|left`,
  `window_scale`, `fullscreen`, `art.<slug>`, `splash`, `press_start_y`.
- Test env: `LAUNCHER_SHOT=<ppm>` (+ `LAUNCHER_SEL=n`, `LAUNCHER_SPLASH=1`, `LAUNCHER_SIZE=<w>x<h>`),
  `LAUNCHER_SHOT_MS=<ms>[,<ms>]` + `LAUNCHER_SHOT_OUT=<file with %d>` (pictures while running),
  `LAUNCHER_AUTO=play:<slug>|build:<slug>|buildall` (+ `LAUNCHER_AUTO_MS`), `LAUNCHER_KEYS=<ms>:<input>,...`
  (esc, enter, a, r, d, pada, padb, padx, padd, quit; a capital letter = with Shift), `LAUNCHER_EXIT_AFTER=1`, `LAUNCHER_GAME_EXTRA="--hidden
  --frames 300"`, `LAUNCHER_NO_IMAGE=1`, `LAUNCHER_NO_TITLES=1`, `LAUNCHER_CAPTURE_ONLY=1` (every missing
  title, no window, then quit), `SDL_VIDEODRIVER=dummy` (`build` / `buildall` without a window: use it, the user may be working). The launcher logs focus hand-overs on stderr.
- Ideas (not done): the PS side panel's pre-game screen could show the captured title; unknown ROMs could
  get a profile through mkgame; sorting / grouping by series.

## Release zip (`Tools/make_release.py`)

`python -I Tools/make_release.py [<out>] [--zip] [--msys C:/msys64] [--replace]` builds with MSYS2's gcc
(path-free, reproducible binaries) and writes `Release/<name> v<version>/` (~1 min):

- **SDL in game exes is static** (`SMSGG_STATIC_SDL`, `build.txt` `libs` = `-static -lSDL2 -liconv ...`):
  checked with real SDL2 2.32.10 and with sdl2-compat 2.32.74 (its `libSDL2.a` contains SDL3 and needs
  `-liconv`). The DLLs below are the launcher's.
- Top: `Launcher.exe`, `SDL2.dll` + the DLLs it needs (`copy_dlls` follows the import tables: MSYS2's SDL2
  is sdl2-compat, whose SDL2.dll loads SDL3.dll, which needs libiconv-2.dll; one missing = the program hangs
  on an error box), `README.txt`, `LICENSE.txt`, `CREDITS.md`, `launcher.ini.sample`, `Images/*.png|ico`
  (app art only; no covers, no captured titles),
  `release_info.txt` (version, commit, "with local changes" when `git status` lists anything but the script's own
  output folder: the workflows write `out/` inside the checkout, everything else to `$env:RUNNER_TEMP`; only a folder with it is ever deleted by the script).
- `ROMs/README.txt` (one folder per console) + `ROMs/sms/Patches/`: our Golvellius Plus
  (`Patches/sms/Golvellius/dist/`, committed) and the 7 PSRP 2.6.1 zips byte-identical
  (`ThirdParty/sms/Patches/...`; their README's disclaimer allows passing them on unchanged, free of
  charge) + `THIRD-PARTY.md`; empty `ROMs/sms/Patched/`.
- `Games/sms/<slug>/game.toml` = the dev file with `rom` = file name only + `[release]`: `crc32` (from a
  `crc32` key or the header comment), `exe` (CMakeLists `project()`), `hooks` (the family of CMakeLists'
  `sms_add_hooks`; its `libhooks_<Family>.a` holds `Common/sms/<Family>/` + `Common/sms/Shared/`), `optimization` (build.ps1's `-Optimization`, else O2), `rom_name`, the patch recipe from the BPS footers of
  the SHIPPED patch files; plus the family's data files (`ps_item_names.txt`).
- `Engine/SmsRecomp.exe`; `Engine/Compiler/` = **complete MSYS2 packages** (user decision, no trimmed copy):
  `Tools/make_toolchain.py` copies the pacman dependency closure of `mingw-w64-ucrt-x86_64-gcc` + `-SDL2` (21
  packages) to `Engine/Compiler/ucrt64/` (the folder MUST be named `ucrt64`: gcc finds headers via its
  sysroot) + `SOURCES.txt` (versions, where the sources are); self test builds an SDL2 probe with PATH =
  Windows only. The release stops if the runtime's license files are missing.
- `Engine/sms/`: `build.txt` (recompiler, cflags = `-DNDEBUG` + the runner's definitions, libs), `include/`
  (the engine's `runner/include/*.h` + `runner/*.h`, flat; its `sms_runtime.h` and `z80_ops.h` include the core's by
  their place in the engine's tree, so those are in `Engine/external/z80-recomp-core/include/`), `lib/`
  (`libsmsgg_runner.a`, `libhooks_<Family>.a`, `app_icon.o` from `Tools/release_kit/` -> `Release/_kit_build`),
  `SmsInterp.exe` (generic interpreter for title screens). Up to v0.8.0 the core's headers alone were in it: same
  results, but the plain timing code (~10 % slower), and a runtime function declared only in the engine's own header
  (`sms_tick_last`) broke every build a player would start, while all developer builds were fine.
- `Engine/LICENSES/`: smsggrecomp + core (PolyForm NC + PERMISSIONS, core `LICENSES/`), emu2413, superzazu,
  stb_image, tomlc99.
- Ends with `smoke_test()`: a 64 KB test ROM of our own (`smoke_rom()`) built by `Launcher.exe --build` with
  PATH = Windows only, run 120 frames + SmsInterp 120 frames (0 misses), removed again. Its loop uses every kind of
  runtime call the generated C can hold: a new one in `code_generator.c` also goes into this ROM.
- After an engine change build a real game in the release folder too (`Launcher.exe --build <game dir> <rom>`, PATH =
  Windows only) and compare it with the developer build (`Tools/compare_builds.sh`: "differ 0").
  Both arguments are needed, else the launcher opens its menu and waits. A `game.toml` changed for such a test keeps the `[release]` section that `make_release.py` adds.
- Unzipped ~553 MB, zip ~164 MB. Version = semver in `app_info.toml` (name, version, repository; read by
  make_release.py, the workflows and the Launcher CMake).

## Dist folder for the user's other PCs (`Tools/make_dist.py`)

`python -I Tools/make_dist.py [<out>] [--zip <release zip>] [--saves] [--saves-from <play folder>]... [--no-titles] [--no-export] [--replace]` =
`make_release.py Dist` (no zip; with `--zip` a finished release zip, best the published one: then the user plays exactly the release) + the user's
ROMs a profile is for (CRC32, incl. patch bases) + every game built by the release's `Launcher.exe` (Build all via
`LAUNCHER_AUTO=buildall`, PATH = Windows only, so it also tests the release build path and makes the patched ROMs; `SDL_VIDEODRIVER=dummy`: without a window),
then the captured title screens and every game as a folder of its own in `Export/` (`--export-all`; `--no-export` leaves it out, about 10 MB per game);
`--saves` copies each game's `saves/` and `*.ini` from `Games/`, `--saves-from` from a play folder. Of all these places the one played last wins, game by game; the
others are listed. **For a new version name the folder the user played in last:** its exported games (`Export/`) keep saves of their own that nothing copies back (2026-12-26:
three games were further there than anywhere else). Ends with a built / not built list.
`Dist/` is git-ignored: ROMs and game exes, never shared.
**The user plays in it**: a folder with saves, settings or ROMs is only deleted with `--replace` (both scripts, `players_files`); ask first.

## Packages for hack sites (`Tools/make_patch_packages.py`)

The user wants to publish the four ROM patches on hack sites (2026-12-26). `python -I Tools/make_patch_packages.py [<out>] [--no-shots]
[ps] [gv] [mw] [gaw]` writes `Dist/ROM patches/` (6 seconds): "HOW TO PUBLISH.txt" and a folder `<name> v<version>/` for each patch with

- `<name> v<version>.zip`: the patch (`.bps`, and `.ips` where there is one) and `README.txt`; Phantasy Star Plus also its ROM maker (FM
  sound). The same version always gives the same files in it (the zip's own bytes depend on Python's zlib). The packed patch is applied once more and the result's CRC32 compared;
- `readme.txt`: the same text beside the zip, `description.md` (the entry's Description), `entry.txt` (all other fields, checksums, credits);
- `Screenshots/`: made by the PC builds of the patched ROMs (`Tools/sms/patch_shots.py`: key presses and pokes for each picture), 256 x 192.

The texts come from `Patches/sms/<Game>/package.toml` (title, description, credits, history) and from the player's readme that the patch build
writes (`player_readme` in `gv_build_patch.py`: the build script's own text, checksums, how to apply, HISTORY, CREDITS). A new version of a patch needs
an entry on top of the history; `check_patch_versions.py` compares it with `app_info.toml`. Pictures of the game stay in `Dist/` (git-ignored).

**Made with AI** (user, 2026-12-26: "Yes, of course"): the last line of every patch's readme and the field "AI" of `entry.txt` say so (`AI_NOTE` in `gv_build_patch.py`).

**On GitHub** (user's wish, 2026-12-26): from v0.9.1 on, the four zips are downloads of their own beside the release zip, labeled
"... (ROM patch only).zip"; `release.yml` packs them with `--no-shots`. The same
contents as in `Dist/ROM patches/`.

What the sites want (their own help pages, 2026-12-26): Romhack Plaza: only patches; a `readme.txt` uploaded **next to** the zip is shown on the
page; at least one screenshot, native size, three or more are better; no checksums in the description (its form makes them from the original
ROM); no rule against hacks made with AI. SMS Power!: a post in the Development forum, the staff adds hacks to their list. romhacking.net takes no new
hacks since August 2024. romhack.ing could not be read by a program.

Credits belong into the patch's own readme, not only into `CREDITS.md`: until 2026-12-26 Golvellius Plus' readme did not name the three
hacks its fixes and ideas come from.

**In another emulator** (2026-12-26): 21 pictures of Phantasy Star Plus, Miracle Warriors Plus and Golden Axe Warrior Plus were made in Cega (cycle-accurate,
nothing in common with our code) with the same ROMs, keys and pokes: 16 equal to the pixel, 5 differ only in what moves by chance (a title's
color cycling, enemies, a name typed by random keys). Golvellius Plus was not compared: its route needs the PC build's password hook.

## Windows Sandbox test

`Tools/sandbox_test.ps1 [-Zip <file>] [-MemoryMB 8192]` (default: the newest `Release/*.zip`) writes
`Release/_sandbox/test.wsb` + `setup.ps1` and starts the sandbox: no network, the zip's folder and `ROMs/sms`
mapped read-only (`C:\Host\Release`, `C:\Host\ROMs`); the zip is unpacked to the Desktop (`setup.log`). Play
it as a new player: copy ROMs into the release's `ROMs\sms\`, start `Launcher.exe`. A workflow zip: `gh run
download <run id> -D Release/_gh`, then `-Zip` it. The sandbox has no Notepad. PSRP needs the original
Japan ROM (CRC32 `6605D36A`), not Japan Rev 1.

## GitHub workflows

- `.github/workflows/check.yml` ("Check", job `check`): every PR to `main` (+ by hand). Release-branch
  checks (`release/v<version>` = `app_info.toml` version, `CHANGELOG.md` has `## v<version>` (printed),
  tag free), engine self-tests (`SMS_SELFTEST_SKIP_GPU=1`: Mesa's D3D12 path failed `gpu_jobs`, llvmpipe
  hung), `make_release.py out --zip` with the smoke test, the zip attached for 14 days. 45 min limit.
  **Required** by the `main` ruleset.
- `.github/workflows/release.yml`: on a tag `v<version>`; release text = `Tools/release_notes.py` (the
  CHANGELOG section with wrapped lines joined: GitHub shows every line break, + the "unzip, put your ROMs
  ..." line); fails without the section. The zip is uploaded as `8-bit-PC-Recompiler-v<version>.zip`
  (GitHub turns spaces into dots) with the label `8-bit PC Recompiler v<version>.zip` (`"file#label"`), the four ROM patches the
  same way. Everything but the last command also runs when the workflow is started by hand ("Run workflow", or
  `gh workflow run release.yml --ref <branch>`): the five zips as an artifact, no release. So test a change of this file that way.
- Both use `msys2/setup-msys2` (UCRT64, with `release: false` for Check), checkout with submodules, Python
  3.12, actions at v7. MSYS2 deprecated MINGW64 (2026) and dropped mesa / SDL2 from it, so
  everything uses UCRT64 (`mingw-w64-ucrt-x86_64-*`, `C:\msys64\ucrt64`).

## Release flow

Claude does steps 1-3 and 6 only when the user says so.

1. `git switch -c release/v<version>`; set `version` in `app_info.toml`; add `## v<version>` to
   `CHANGELOG.md` (written for players). Engine changes: committed + pushed in the engine first.
   The ROM patches: `python -I Tools/check_patch_versions.py --release`. A patch that changed since the last release carries a number
   (`app_info.toml` `[patches]`) that is not above the app's; if the release gets another number than planned, set the patches' numbers to it and
   build them again (`sh Tools/sms/plus_rebuild.sh ps|gv|mw|gaw`).
2. Locally: engine self-tests, lockstep / soaks of what changed, `python -I Tools/make_release.py --zip`.
3. Commit, push the branch, `gh pr create --base main` (title `"Release v<version>"`).
4. Check passes -> `gh run download <run id> -D Release/_gh` -> `Tools/sandbox_test.ps1 -Zip <zip>`,
   play-test.
5. The user merges the PR on GitHub.
6. `git switch main && git pull`, `git tag v<version> && git push origin v<version>` -> Release workflow ->
   GitHub Release with the zip and the zips of the four ROM patches. Tags are not covered by the ruleset.
7. The user's play folder: `gh release download v<version> -D Release -p "8-bit*"`, then `python -I Tools/make_dist.py --zip <that zip> --saves --saves-from "<the
   Dist folder they played in last>"`. And `python -I Tools/make_patch_packages.py` (`Dist/ROM patches`).

GitHub's zip against the one built here: compare them file by file (CRC32) before anything else. GitHub takes the newest MSYS2 packages, so update this PC's first (`pacman -Syu`). With the same
packages both are the same (2026-12-29: libraries, recompiler, compiler, `Launcher.exe` but for the version), except `release_info.txt` and the line ends of files that were written on this PC and
never checked out again (three then; harmless). `make_release.py` builds all of it anew when the compiler is another one than last time (`compiler.txt` in its build folders): ninja does not notice that, and until
2027-01-02 the libraries of this PC's zip kept objects of the compiler before `pacman -Syu`. The tests of the local zip then count for GitHub's, too, and the play folder can be built from the local one while the check runs (at the end those
few files from the published zip). With other packages (v0.9.1, v0.9.2: a newer gcc there) test the zip of the Check workflow in full, not only the local one: every game built
from it (`make_dist.py <scratch folder> --zip <zip> --no-titles --no-export`) and compared with the developer builds (`Tools/compare_games.sh`).

The same comparison with the zip of the last release shows what a small release really changes (v0.9.3: three profiles), so its text can say who needs it.

Between releases every player-visible change adds a line under `## Unreleased` in `CHANGELOG.md` (the first
change after a release adds that heading). With several PRs open at once, only one of them may add the heading
or a line at the same spot: the others get their lines in a later PR, else the second merge conflicts (the
review PRs #150-#153 did it that way).
