# Miracle Warriors - research for an in-ROM OPTIONS menu

Built 2026-12-14 (STATS, OPTIONS): how it works is in the note below; this is the research before it.
First pass, 2026-12-13. ROM facts and the PC build's hooks: `Docs/notes/miracle-warriors.md`.
The pages and values: `Docs/notes/options-spec.md`.

## Room

256 KB (CRC32 `0E333B6E`). Bank 1 has 327 bytes of `$FF` at `$7EA9` (the spot Golvellius Plus uses). Expand
to 512 KB and put the code in new banks.

## Where the menu can open

- **In the game**: the main menu (definition `$D3F8`: HEAL, STATUS, ITEMS, QUIT, FEATHER) is drawn by one
  generic routine (`$40E5`, definition pointer in `$C166`), so a sixth entry OPTIONS looks like the natural
  way (as on Phantasy Star). The game ignores Pause (NMI = `retn`), which would be the other way.
- **Title screen**: START / CONTINUE; a third entry, or Pause there.

## To find before building

- The menu definition format of `$40E5` (to add an entry) and how windows are saved and put back.
- The font's tiles in play and on the title. Text is not ASCII (`A` = `$01`, digits `$46-$4F`).
- Free bytes in the saved block `$C400-$C8FF` for the settings (3-4 bytes; `$C4FA-$C4FC` are not addressed
  by any instruction of the game).
- Whether there is a magic meter (INFINITE MAGIC) and what death does to money (KEEP MONEY ON DEATH).
- (Answered 2026-12-24: no enemy is weak against a character or a weapon, but for GUY and the Skeleton; AUTO BATTLE is
  built, see the note.)

## The rows and their places

| Row | Site (the PC build's hooks) |
| --- | --- |
| EXPERIENCE | the four `call $495D` (`$45CA $4632 $469A $4702`) |
| GUILDERS / FANGS / CHARACTER POINTS | `$03A7` / `$03A0` / `$03B3` + the victory text `$4DF6`, `$4E12`, `$4E19` |
| DAMAGE OUT / IN | `$145A` / `$1570 $162F $16E6 $179D` |
| WALK SPEED | the gates at `$2F29`, `$5007`, `$682B` |
| BATTLES | the compares at `$090D`, `$0928` |
| RUN AWAY | `$0C96` |
| FREE SHOPS / FREE FANGS | price checks `$20C2`, `$20D0`; payments `$4A52`, `$4A92`; the fang dealer `$59E6` |
| INFINITE LIFE | the enemy-hit places (as DAMAGE IN) |

Every row of pages 1 and 2 has a known place; MW gets the most rows of page 1 and 2 of all four games.

## The Pause menu (planned: STATS, MAP, OPTIONS; `options-spec.md`)

- **Catching Pause:** the handler at `$0066` is only `retn`, and the reset code follows at `$0068` (reached by
  `jr` at `$0006`). Point that `jr` at free bytes (`$003B`: `call $3F2B ; jp $006B`), and `$0066` has room for
  `jp handler`. The handler only notes the press; the menu opens from the main loop.
- **STATS (2 x 2 boxes, one per character):** all values are in the party blocks `$C500 + $40 n` (level +1,
  EXP bar +6 of +8, HP +A of +C; name `$C464` / ROM strings). "EXP to the next level" = limit - bar; level 15
  is the top. No magic meter has been found.
- **MAP:** no map of our own exists in the ROM yet (the PC build draws one): its own job.
- **To find first:** where the menu can open safely (overworld / town / cavern handlers), free work RAM (a read /
  write watch), and how to draw and restore a full screen over the panorama.
