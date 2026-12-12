# Phantasy Star Plus (our own ROM patch, work in progress)

A patch for **Phantasy Star (USA, Europe) (Rev A)** (No-Intro, 512 KB, CRC32 `00BEF1D7`) that will add
an OPTIONS menu inside the game, so it also works in an emulator or on a console. Every option will
start at the original game's behavior.

This folder holds only our own source (`phantasy_star_plus.asm`). No ROM data is stored here: the
patch is always built from your own ROM. Research: [RESEARCH.md](RESEARCH.md).

## Build

```sh
git submodule update --init External/wla-dx          # once: the WLA-DX assembler (the user's fork)
python -I Tools/sms/ps_build_patch.py [<ROM>]        # ROM found in ROMs/ by CRC32 when not given
```

Needs the MSYS2 tool chain (`C:\msys64\mingw64`: gcc, cmake, ninja). Output (git-ignored):

- `Patches/sms/PhantasyStar/build/Phantasy Star Plus.ips` and `.bps` (the BPS refuses a wrong source ROM)
- `ROMs/sms/Patched/Phantasy Star (USA, Europe) (Rev A) [Phantasy Star Plus].sms`

PC build (local for now, not in git): once, `python -I Tools/mkgame.py ps-plus
"Patched/Phantasy Star (USA, Europe) (Rev A) [Phantasy Star Plus].sms"
"Phantasy Star (USA, Europe, Rev A) [Phantasy Star Plus]"`, then `Games/sms/ps-plus/build.ps1` after
every new patch.

## Status

| Stage | What | State |
| --- | --- | --- |
| 1 | ROM grows to 1 MB (banks 32-63 new), ID block at bank 32 `$8000` ("PHANTASY STAR PLUS"), the name-entry loader moves to bank 32 so banks 0 / 1 have room for stubs | built; plays as the original |
| 2 | `OPTN` entry and window: experience, meseta, free shops, battles, damage | not started |
| 3 | Walk speed, run away, bug fixes | not started |
| 4 | Max level 99 and max meseta | not started |
| Later | In-game map | prepared for, see RESEARCH.md |
