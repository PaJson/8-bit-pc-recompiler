# Phantasy Star Plus MAP tests

Tools that test the in-ROM MAP of Phantasy Star Plus (`Patches/sms/PhantasyStar/RESEARCH.md` "The map") on the PC
build `Games/sms/ps-plus`. They drive the game with `Tools/sms/ps_scenario.py` (a new game with the party poked in)
and the runner's press, poke and dump options, then compare the dumps with the original ROM or with another build.
Run them with `python -I` / `sh` from anywhere; outputs go to the folder you name (a scratch folder, not the repo).

The checks read MAP's RAM variables by name from the patch source (`.DEFINE` lines of
`phantasy_star_plus.asm`, and the patch build's `build/moved.inc` for the frame tiles and `MT_BLACK`), so build
the patch first (`sh Tools/sms/plus_rebuild.sh ps`).

## Two builds

A change to MAP that must not change some of its results is checked against the build before the change. Keep
that build as an exe dir (the exe and the patched ROM it was built for) before rebuilding:

```sh
python -I Tools/sms/ps_map/psplus.py save <exe dir>
```

The tools take an exe dir as an argument or `T_EXEDIR=<exe dir>`; without one they use the dev tree's build.

## The tools

| Tool | What it does |
| --- | --- |
| `t_map.py <out.png> <map:K \| dun:IDX:POS> <moves> [presses] [options]` | drives the game to a place, opens MAP, presses keys, dumps the state (the building block of the others; `--hold`, `--late`, `--poke`, `T_DUMP=<frame>`) |
| `cases.py <outdir> [exe dir] [cases] [--base <sav>]` | the 55 MAP cases (planets, towns, ZOOM, page tours, first time and with the tile cache) from a save the game makes itself |
| `cmpcases.py <dir A> <dir B>` | compares two `cases.py` folders: the picture, VRAM, colors and the save of every case (ALL SAME) |
| `chk_page.py <dump> [area \| planet:K] [pic]` | a town page against the reference made from the original ROM (`Tools/sms/ps_map_inc.py`): tiles, colors, every cell of rows 1-22, the frame's sides; or a planet's picture |
| `chk_view.py <dump> [dump of the frame before]` | the full view pixel for pixel against the area drawn from the original ROM (at rest, or while it scrolls) |
| `fvdirs.sh <outdir>` | the full view moving in each direction: `chk_view.py` at rest and on 5 frames of each move (`MAPK`, `DIRS`, `TS`) |
| `chk_frames.py <outdir> <name> <where> <presses> [frames]` | a page or view change frame by frame: before, black or the loading screen, then the finished screen, nothing half made |
| `frames_all.sh <outdir>` | `chk_frames.py` on every page and view change (11) |
| `exitrun.sh <outdir> <exe dir A> [exe dir B]` | leaving MAP gives back the game as it was: the state after MAP closed, two builds compared (`Tools/sms/dumpdiff.py`) |
| `timing.py <workdir> [exe dir] [cases]` | how many frames MAP takes to open a page (first time and again), Palma's ZOOM, Camineet |
| `irqall.sh <outdir> [exe dir]` | frame interrupts on four MAP routes (`SMS_IRQ_TRACE`, `irqgap.py`): a gap over 1.5 frames is a music tick late |
| `ls_all.sh <outdir>` | lockstep (`Tools/lockstep.sh`, recompiled vs interpreter) of the five routes in `routes/`: a town, Scion, a dungeon floor with ZOOM, a planet, the full view moving |
| `mini.py <outdir> <IDX:POS[:DIR]> <keys> [frames] [options]` | MINI MAP: drives the game to a place in a dungeon, dumps frames (many runs at a time) and compares the box in the corner with a reference made from the floor in RAM and the original ROM; `--scan=F0:F1:STEP` prints the changes over time, `--random=SEED` / `--walk=SEED` with `--quiet` checks random play / walking, `--places=N` random places on all floors |
| `psplus.py save <exe dir>` | keeps the current build as an exe dir; also the shared code (paths, RAM names, PNG reader) |

What the build of 2026-12-24 gives (compare with these): `cases.py` twice from one save ALL SAME; `chk_page.py`
OK on all 51 page cases, `chk_view.py` OK on the 4 ZOOM cases; `frames_all.sh` 11 OK; `fvdirs.sh` 0 pixels wrong;
`timing.py` Palma 172 frames the first time, 101 again, Camineet 73 / 24, Palma's ZOOM 48; `irqall.sh` one gap of
about 1.52 frames about 50 frames after PAUSE (frame ~5015, the interrupt taken at `$0055`-`$0059`), before MAP
opens, none in MAP's own work; `ls_all.sh` final SAME on all five (one to three single checkpoints differ at frame
4440, interrupt timing while the scenario starts).

`mini.py`, the same day: `--places=400` 0 wrong (395 maps compared, 5 places where an event starts at once); random play
and random walking in seven dungeons, 0 wrong. In a scan `kept` is right for the frames of a step or a turn (the map changes when the
party is there) and `copy` for a frame that ends while the game copies a picture to the screen.

The change of 2026-12-26 (floors in the caves' colors, new signs), old build against new: all 55 cases (planets, towns, ZOOM) "picture SAME", with other
bytes in VRAM and CRAM (the signs' tiles `$102`-`$10F` and color 11 are loaded on every page, but shown on floors only); `frames_all.sh` 11 OK, `exitrun.sh`
ALL SAME, `irqall.sh` and `ls_all.sh` as before; `mini.py --places=200:7` 0 wrong.

Typical runs for a MAP change: `cases.py` with the old and the new build + `cmpcases.py` (the cases the change
should not touch stay SAME), `chk_page.py` / `fvdirs.sh` on what changed, `frames_all.sh`, `exitrun.sh`,
`irqall.sh` and `ls_all.sh`. Never run two `t_map.py` in the same output folder at once (they share its `scn.*`
input files).
