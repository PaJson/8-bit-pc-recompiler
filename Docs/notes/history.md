# Project decisions, repos and setup

Why the project is laid out and named as it is, the repos, licenses and GitHub settings, and how to set up
or move the development tree. Dated session logs are gone: git, the PRs and `CHANGELOG.md` have them.

## Origin and goal

Started as a native PC build of Phantasy Star (SMS, Rev A) by static recompilation with mstan's
`smsggrecomp`, plus SEGA-AGES-style quality-of-life features in C / SDL2. Grew into "8-bit PC Recompiler":
several Master System games (Game Gear later), each with optional features as our own C hooks, a launcher,
and a release zip that builds the games on the player's PC.

## Names

- App / window / repo: **"8-bit PC Recompiler"** (`PaJson/8-bit-pc-recompiler`; earlier names "SEGA Master
  System PC Re-compiler", "SMS PC Recompiler"). No "SEGA" in the product name, only descriptive text.
- The engine branch stays `sms-pc-recompiler` (the engine is SMS / GG only).
- Sister projects next to this folder: "16-bit PC Recompiler" (Genesis, `PaJson/16-bit-pc-recompiler`, fork
  `PaJson/segagenesisrecomp`, `PaJson/m68k-recomp-core`; mstan's branch `feature/segacd-ordered-z80-bus` is
  copied into `PaJson/z80-recomp-core` because that framework pins `4dfc5fc` from it) and `Algol-MD` (an
  SGDK program porting "our" Phantasy Star to the Mega Drive; reads this project's knowledge of the Rev A
  ROM, `ps_worldmap.c` etc. as templates; fork `PaJson/SGDK`). Each has its own CLAUDE.md.

## Layout decisions

- One folder level per console (`sms`, `gg`, later `nes`, `gb`; lower case = game.toml `platform`):
  `Games/<platform>/<slug>/`, `ROMs/<platform>/` (+ `Patched/`, `Patches/`), `Common/<platform>/<Game>/`,
  `Patches/<platform>/<Game>/`, `Tools/<platform>/` (game / CPU-specific scripts), `Images/<platform>/`,
  `Disasm/<platform>/`, `Bugs/<platform>/`. Shared tools stay in `Tools/`; `Launcher/` is shared.
- **Not split by platform:** `Recomp/` (one engine folder per CPU family: `smsggrecomp` serves sms AND gg; a
  NES engine would be `Recomp/nesrecomp`) and `External/` (`wla-dx` is a multi-CPU assembler).
- Adding a console: engine submodule in `Recomp/`, an `ENGINES` entry + templates in `mkgame.py`, then the
  same folders. Candidate engines (the user's forks, not checked): `PaJson/nesrecomp`,
  `PaJson/gb-recompiled`. `PaJson/RetroRecomp` (MIT front-end + packager over many recompilers, with
  netplay) is a reference, not a dependency.
- Paths from a game folder: ROM `../../../ROMs/sms/<file>`, engine `../../../Recomp/smsggrecomp`, hooks
  `../../../Common/sms/<Game>/`. The project path has no spaces or `#` (still quote paths in scripts).

## Repos

| Repo | Where | Branch |
| --- | --- | --- |
| Project (this folder) | public `PaJson/8-bit-pc-recompiler` | `main` (ruleset below) |
| Engine `Recomp/smsggrecomp` (submodule) | fork `PaJson/smsggrecomp` of `mstan/smsggrecomp` | `sms-pc-recompiler` (our work); the fork's `main` = mstan's upstream |
| Core `Recomp/smsggrecomp/external/z80-recomp-core` (the engine's submodule, relative URL) | `PaJson/z80-recomp-core` | pinned `bdd1c30` |
| `External/wla-dx` (submodule, Golvellius Plus assembler) | `PaJson/wla-dx` | `fceeb84` |

- Each project commit pins the engine commit. After engine changes: commit + push in `Recomp/smsggrecomp`
  first, then `git add Recomp/smsggrecomp` + commit in the project (see CLAUDE.md).
- Upstream: `git remote upstream` = `https://github.com/mstan/smsggrecomp.git`. mstan welcomes issues / PRs
  upstream; we never sent our changes as PRs (they mix generic fixes with our features; small PRs, VDP fixes
  first, would be the way). What upstream changed since our fork point and what a merge would cost:
  `engine.md` "Upstream ... not merged".

## Licenses

- Engine `smsggrecomp` and `z80-recomp-core`: **PolyForm Noncommercial 1.0.0** + `PERMISSIONS.md`
  (voluntary donations / advertising allowed, payment must never buy access). mstan: publishing is fine as
  long as the games are not sold. Merged into our branch with his license commit `07e2c28`.
- Our own code (`Common/`, `Launcher/`, `Tools/`, `Patches/`): **MIT** (root `LICENSE`). The whole stays
  non-commercial because of the engine.
- Vendored / bundled: superzazu Z80 (MIT), emu2413 (MIT), stb_image (public domain / MIT), tomlc99 (MIT),
  the MSYS2 compiler packages (GPL-3.0 + runtime exceptions; mingw-w64 runtime), SDL2 / SDL3 (zlib), libiconv
  (LGPL). wla-dx is GPL-2.0-or-later (a tool: our source and its output are not affected). Credits and
  license locations: `CREDITS.md`.
- PSRP (Phantasy Star retranslation) has no license; its README allows passing the files on unchanged and
  free of charge: we ship the official zips byte-identical and never copy its code, script or graphics.

## Public repo and GitHub settings

- Public since v0.1.x. Checked before: no ROM, ROM-derived file, exe, captured picture, `generated/` or
  `Images/<platform>/` in any commit or tag; the only binaries are the app art in `Images/`, our Golvellius
  Plus `.ips` / `.bps` and the PSRP zips; no tokens / keys. Personal details were shortened in the notes;
  `.claude/` is not tracked. Commit email stays as is (no history rewrite).
- Description: "Static recompilation of 8-bit console games to native PC builds, with optional
  quality-of-life features".
- **Ruleset "Protect main branch"** (copied from `PaJson/GHAADD`): active on the default branch, **no bypass
  actors**; restrict deletions, block force pushes, require a pull request (0 approvals; merge, squash and
  rebase allowed), require status check **`check`** (the Check workflow's job, GitHub Actions app id 15368).
  So every change to `main` goes through a PR and merges only after Check passes; Check runs on every PR
  (no path filter). Tags are not covered. Classic branch protection stays unset (the GitHub banner may
  still show). The wiki is on.
- Merged PR branches are deleted on GitHub (by hand; the repo's auto-delete setting is off).

## Patch downloads (`ROMs/sms/Patches/`, git-ignored)

The authors' original downloads only (zip / rar + their .txt; links in `CREDITS.md`), one folder per hack
`<hack> <version> (<author>)`. Phantasy Star: `Retranslation 2.6.1 (PSRP, SMS Power)` (the 7 language
zips; base = the original Japan ROM). Golvellius: Alianger's and Ichigobankai's hacks were read for research
and are no longer needed (no project file refers to them). Nothing reads fixed paths there: patches are
found by CRC32. Dropped with the user: PSRP source snapshots (wait for an official 2.7), fan forks, pre-patched
ROMs, old SMS Power releases and the sprite makeovers (the user wants only dialogue / name changes).
`Tools/apply_patch.py` (IPS + BPS, CRC32s checked, `"<zip>::<file>"`, several patches in a row) replaced
FLIPS; output byte-identical.

## Setting up a new PC / fresh clone

1. MSYS2 in `C:\msys64` with `mingw-w64-ucrt-x86_64-gcc cmake ninja SDL2`; Python 3 for `Tools/`; `gh` for
   GitHub.
2. `git config --global core.longpaths true` (a wla-dx test file has a 140-character name).
3. `git clone --recursive https://github.com/PaJson/8-bit-pc-recompiler.git` (or `git submodule update
   --init --recursive` after a plain clone).
4. Recompiler: in `Recomp/smsggrecomp/recompiler`: `cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
   -DCMAKE_C_COMPILER=C:/msys64/ucrt64/bin/gcc.exe -DCMAKE_MAKE_PROGRAM=C:/msys64/ucrt64/bin/ninja.exe`,
   then `cmake --build build` (PATH with `C:\msys64\ucrt64\bin` first).
5. ROMs into `ROMs/sms/` (matched by CRC32), then `Games/sms/<slug>/build.ps1` or `Launcher.cmd`.

### Moving the development setup to another PC

Git-ignored, so copy these by hand:

| What | Where |
| --- | --- |
| ROMs, patched ROMs, the patch authors' downloads | `ROMs/`, `ROMs/sms/Patched/`, `ROMs/sms/Patches/` |
| Saves (battery saves, map files, passwords) | `Games/*/*/saves/` |
| Personal settings | `Games/*/*/ps_qol.ini`, `gv_qol.ini`, `mw_qol.ini`, `launcher.ini` |
| Game cover / logo art (SEGA material: never commit) | `Images/<platform>/` |
| Phantasy Star disassembly (only `Tools/sms/ps_scenario.py` reads it) | `Disasm/sms/ps1disasm-master/` |
| Claude Code helper agents (personal) | `.claude/` |
| Build output, generated C, release folder (rebuilt, no need to copy) | `build*/`, `Games/*/*/generated/`, `Release/` |

### Moving or renaming the project folder

- The exes contain no absolute paths and find everything relative to themselves / the working folder, so
  playing works from anywhere. Only CMake build folders store the path: every `build.ps1` and
  `Launcher/build.ps1` repairs a moved one first (engine `tools/repair_moved_build.ps1`); the first build
  of each game afterwards recompiles fully.
- `Tools/rename_project.ps1` (from a plain PowerShell window, with VS Code, Claude Code, the launcher and
  all games closed) renames the folder, copies Claude Code's project data
  (`%USERPROFILE%\.claude\projects\<path with non-alphanumerics as '-'>`: memory + conversations) and repairs
  every build folder (`-RepairOnly` after a move done by hand; `-Rebuild` builds all).
