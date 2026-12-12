# Phantasy Star in-ROM OPTIONS menu - research and mockup

An options page inside the game itself, so it also works in an emulator or on a console. Decided: all
four stages below, settings per save slot, Rev A only; an in-game map later (see "Preparing for the
map"). Build state: [README.md](README.md). Base: Rev A (USA / Europe). Found with `Tools/sms/z80dis.c`,
the `[jump_tables]` of `ps-reva` and RAM / video memory dumps.

Exact addresses of every label: assemble a copy of `Disasm/sms/ps1disasm-master` outside the project
with our WLA-DX (`wla-z80`, then `wlalink -s`); it is bit-identical to Rev A. WLA-DX 10.8 needs the
`DungeonID_*:` labels of `banks/bank15.asm` renamed (they collide with definitions).

## Answer in short

It can be done. It is a ROM patch of the same kind as Golvellius Plus, about as large as that one. The hard
part is not the menu but that each option must be rewritten in Z80: our PC options are C code, and only
their addresses carry over.

## Mockup

A sixth entry `OPTN` in the player menu opens one window. It is drawn with the game's own font and frame:

```text
+------+ +---------------------+
| STAS | | >WALK SPEED      X2 |
| MAGC | |  EXPERIENCE      X4 |
| ITEM | |  MESETA          X2 |
| SRCH | |  BATTLES       HALF |
| SAVE | |  FREE SHOPS      NO |
| OPTN | |  DAMAGE OUT      X1 |
+------+ |  DAMAGE IN       X1 |
         |  MAX LEVEL       30 |
         |  MAX MESETA   65535 |
         |  BUG FIXES       ON |
         +---------------------+
```

Up / Down picks a row, button 2 (or Left / Right) changes the value, button 1 closes. A pixel mockup over a
real frame is in `Bugs/sms/ps-options-menu-mockup.png` on the development PC (it contains SEGA artwork, so
it is not in git).

## How the player menu works (Rev A)

| What | Where |
| --- | --- |
| Menu code | `$1BE1`: opens the windows, cursor at VRAM `$7882`, count `$C26E` = 4 (5 entries) |
| Dispatch table | `$1C97`, 5 pointers: Stats `$1CA1`, Magic `$1D4D`, Items `$2168`, Search `$2839`, Save `$1CDF` |
| Window picture | bank 27 `$BB8B`, 6 x 11 tiles at VRAM `$7842` (draw `$36EF`) |
| What it covers | saved to RAM `$D8A4`, 132 bytes (`$36DD`), put back by `$36FB` |
| Cursor / choice | `$2D51` (returns the buttons; the row is in `$C26B`) |
| Font | name table: blank `$C0`, `0-9` = `$C1-$CA`, `A-Z` = `$CB-$E4`, `, ; . ! ? - "` = `$E5-$EB`, attribute `$10` |

Two things follow for a sixth entry:

- The window grows from 11 to 13 rows. The buffer at `$D8A4` ends exactly at `$D928`, where the next one
  starts, so the background save must move elsewhere.
- The options window itself covers most of the screen (about 1 KB of name table to save and restore). Free
  RAM for that is **not yet found**; the battle window buffers are the first candidate (not in use while the
  player menu is open).

PSRP 2.6.1 already has a menu of this shape (walk speed, experience, meseta, battles, hair, font, fades,
text speed). We may look at how it behaves, but not copy its code: it has no license.

## Space

- Rev A is 512 KB and nearly full: 17 runs of 64 or more unused bytes, 2.8 KB in total, scattered over
  banks. The fixed banks 0 / 1, where hooks and bank switching must live, have only 41 bytes at `$000F`.
- So, as for Golvellius Plus: expand to 1 MB (size code unchanged, checksum recomputed, as official 1 MB
  games do), put all new code in the new banks, and move one routine out of bank 0 / 1 to make room for the
  switching stubs.

## The options

"Site known" = the PC build already hooks the place, so the address is found and tested. The Z80 code is new
in every case.

| Option | Values | Site | Work |
| --- | --- | --- | --- |
| EXPERIENCE | X1 / X2 / X4 / X8 | known (reward `$C2D0`) | small |
| MESETA | X1 / X2 / X4 / X8 | known (reward `$C2DD`) | small |
| FREE SHOPS | NO / YES | known (8 price checks) | small |
| DAMAGE OUT / IN | X0 to X4 | known (2 places) | small |
| BATTLES | ALL / HALF / NONE | known (overworld rate table bank 3, dungeon `$C2E3`); the ROM version must hook the read | small |
| RUN AWAY | ORIGINAL / ALWAYS | known | small |
| BUG FIXES | NO / YES | known (`ps_fixes.c`) | medium |
| WALK SPEED | X1 / X2 / X4 | known (6 places); vehicles stay at X2 at most | medium |
| MAX LEVEL 99, MAX MESETA | as in the PC build | known (`ps_level.c`) | large: the curve becomes tables (about 830 bytes), the status window needs 7 digits |

Not possible or not worth it in the ROM: volume (no such control on the hardware), sound chip (Rev A has no
FM driver), fast forward, side panel and maps (a map page is a separate, larger project), the item reorder
and fly pages of the PC menu.

## Where the settings are kept

- **Per save slot (recommended):** three bytes in the saved block (`$C4EA-$C4EF` are unused). Saved and
  loaded by the game's own code, no new battery RAM layout. A New Game starts with everything off.
- **One setting for all slots:** needs a free place in battery RAM outside the slots. Not verified where
  the slots end.

## What it means for the PC build

The patched ROM would be its own game in the launcher, as Golvellius Plus is. Our PC hooks sit on addresses
the patch partly changes, so they have to be checked again, and the overlay menu should hide the options
the ROM offers (one place per option).

## Suggested stages

1. Expand to 1 MB, free room in banks 0 / 1, boot it (PC build and another emulator).
2. The `OPTN` entry and the window, with EXPERIENCE, MESETA, FREE SHOPS, BATTLES and DAMAGE.
3. WALK SPEED, RUN AWAY, BUG FIXES.
4. MAX LEVEL 99 and MAX MESETA, if wanted at all in the ROM.

Each stage is playable and testable on its own.

## Preparing for the map

Not built and not designed in detail. What the earlier stages must leave room for:

| Need | State |
| --- | --- |
| Code and picture space | 1 MB: banks 32-63, plenty |
| Hook stubs in banks 0 / 1 | stage 1 frees 471 bytes; the menu stages use about half |
| A way in | a `MAP` entry in the player menu (7 entries: the window grows to 15 rows, so stage 2 should size the background save for that), or Pause |
| Explored areas, per save slot | **the tight part**, below |

Battery RAM: the save slots are 1 KB each at `$8400-$97FF` of the first 16 KB page, so an 8 KB chip has
about 2 KB left at `$9800-$9FFF` (and under 500 bytes below the slots). One bit per cell of the 61
dungeon floors is 61 x 32 = 1952 bytes **per slot**. So a map needs one of:

- the second battery-RAM page (`$FFFC` bit 2): 16 KB more, room for everything, but it needs a 32 KB chip
  (emulators, flash carts and our PC build have it; the original cartridge had 8 KB);
- a much coarser record (for example visited 2 x 2 blocks: 488 bytes per slot, still tight for 5 slots);
- no record: the map shows the whole floor.

The planet maps need a few hundred bytes more if explored areas are recorded there too.
