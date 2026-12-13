# Phantasy Star Plus (our own ROM patch, work in progress)

A patch for **Phantasy Star (USA, Europe) (Rev A)** (No-Intro, 512 KB, CRC32 `00BEF1D7`) that adds
an OPTIONS menu inside the game, so it also works in an emulator or on a console. Every option
starts at the original game's behavior.

## The OPTIONS window

The player menu (button 2 on a map or in a dungeon) has a sixth entry, `OPTN`. It opens a window
beside the menu:

| Option | Values (first = original) | What it does |
| --- | --- | --- |
| EXPERIENCE | X1, X2, X4, X8, X0 | experience from battles (65535 at most) |
| MESETA | X1, X2, X4, X8, X0 | meseta from battles (65535 at most); treasure chests stay as they are |
| FREE SHOPS | NO, YES | shops, healers and other fees take no meseta |
| BATTLES | NORMAL, DOUBLE, NONE, HALF | how often random battles start (planets and dungeons) |
| DAMAGE OUT | X1, X2, X4, X8, X0 | damage the party deals (255 per hit at most) |
| DAMAGE IN | the same | damage the party takes (X0: none) |

Up / Down picks a row, Right or button 2 shows the next value, Left the one before, button 1 closes the
window. Right goes up, Left goes down, and past the highest value Right wraps round to the lowest
(X0, NONE), so the original value always sits between the two directions. Each save slot keeps its own settings (SAVE stores them with the game); a New Game starts
with the original values, and saves from the original game load with them too.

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

PC build: `Games/sms/ps-plus` (local for now, not in git), `Games/sms/ps-plus/build.ps1` after every new
patch. Its `game.toml` is kept by hand: the `[jump_tables]` entry `0x4034` (the patch's six-entry player
menu table) and the `[insn_hooks]` from `python -I Tools/sms/ps_find_hooks.py --update
Games/sms/ps-plus/game.toml`. The PC overlay menu does not offer the options the ROM has (EXP,
MESETA, UNLIMITED MESETA, ENCOUNTERS, DAMAGE DEALT / RECEIVED); they stay at the original values there.

## Status

| Stage | What | State |
| --- | --- | --- |
| 1 | ROM grows to 1 MB (banks 32-63 new), ID block at bank 32 `$8000` ("PHANTASY STAR PLUS"), the name-entry loader moves to bank 32 so banks 0 / 1 have room for stubs | built; plays as the original |
| 2 | `OPTN` entry and window: experience, meseta, free shops, battles, damage | built |
| 3 | Walk speed, run away, bug fixes | not started |
| 4 | Max level 99 and max meseta | not started |
| Later | In-game map | prepared for, see RESEARCH.md |
