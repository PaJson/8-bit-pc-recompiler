# Common options: spec

The target for all four main games, agreed on 2026-12-13. Phantasy Star Plus has the pages, values
and `PAGE` row for the rows it had before; what each game does today is in its own note. Where this spec and older plans differ (PS Plus stage 4), this spec wins.

## Direction

- Options go into the games themselves as ROM patches, so they work in any emulator or on a console.
  Golvellius Plus and Phantasy Star Plus exist; Miracle Warriors and Golden Axe Warrior need research.
- The PC overlay is mainly for maps and stats. PC builds without a patch (the other 16 Phantasy Star
  builds) keep the options in the overlay.
- **EXPLORED is the same in every game's PC map** (user, 2026-12-26: "a bonus and a verification that nothing has been missed"): it counts what can be seen or reached by playing, never more; 100 % only for all
  of it; then the whole map opens by itself, also what nobody can see, and the page says MAP COMPLETE. From 90 % on it says what is left where the thing counted has a name (squares, rooms).
  `qol_percent` / `qol_explored` in `Common/sms/Shared/`. A new map needs the proof that 100 % can be reached (`testing.md` "Maps").
- PC and ROM use the same row names, values and order.
- No raised level or money maximums (MAX LEVEL, MAX MESETA and MAX GUILDERS were removed before any
  release).

## Menu rules

- Reachable before the game starts and while playing.
- Settings are stored per save slot. The title screen sets what a new game starts with.
- Every option starts at the original game's behavior. One exception (user, 2026-12-26): BUG FIXES of the Ys PC build is on, because that bug costs everything since the last save.
- Pages, the same order and title in every game (agreed 2026-12-19): MULTIPLIERS, TRAVEL, HELPERS, CHEATS, FIXES,
  SOUND TEST, OTHER. A page with no rows is left out. SOUND TEST is a page of its own, on the start screen only (built in
  Phantasy Star, Miracle Warriors, Golvellius and Golden Axe Warrior Plus; every game has it now); OTHER is in every game and its last row is SET
  DEFAULTS (the game's text / sound rows come before it). In our ROM patches a line VERSION follows it, only to read (below).
- What goes where (the user's rule): a **cheat** adds / enables or removes / disables something (infinite life, free
  shops, an item added, no knockback, no rust, keep the money on death). A **multiplier** only changes an amount or a
  rate (experience, money, damage, the encounter rate). A **helper** changes or automates how something is done (auto
  battle, run away, diagonal walking, auto torch, sword reach). **Travel** is getting around (walk speed, cave down
  speed, TELEPORT). **Fixes** are all bug fixes: level-up, spelling, text, map and hit-test errors.
- The last row of every page is `< PAGE >`; Left / Right on it turns the page. Up / Down moves only
  within the page.
- `< PAGE >` is centered, with a full empty row above it (more than the gap between two options), so it
  is never read as an option.
- `n OF m` is a footer: in the window's bottom frame, centered (Phantasy Star), on the page's bottom line
  at the right (Golvellius, whose pages fill the screen).
- The arrows are the game's menu cursor, mirrored for `<`.
- A window is centered on the screen where the game allows it.
- A row the game has no use for is hidden.
- At most 7 rows on a page. A game that needs more gets a fifth page for its fixes; no cramming.
- Each game uses its own font and its own confirm / back buttons.
- Value order as in PS Plus: the original value first, then upward, the values below the original last,
  so Right / Left wrap with the original between the two directions.

## Values

| Rows | Values (original: X1, NORMAL or off) |
| --- | --- |
| EXPERIENCE, MONEY, GUILDERS, FANGS, CHARACTER POINTS | X0, X0.5, X1, X2, X4, X6, X8, X10, X25, X50, X100 |
| DAMAGE OUT, DAMAGE IN | X0, X0.5, X1, X2, X4, X6, X8, X10 |
| WALK SPEED | X1, X2, X4 (no 1.5X) |
| CAVE DOWN SPEED (Golvellius) | X1, X2 |
| BATTLES | NONE, HALF, NORMAL, DOUBLE |
| RUN AWAY | NORMAL, ALWAYS |
| TELEPORT | OFF, VISITED, ALL |
| MINI MAP | OFF, NORTH (north is up), AHEAD (the way you look is up) |
| AUTO BATTLE | NO, YES (Phantasy Star); OFF, EVEN, BEST (Miracle Warriors: who attacks, `miracle-warriors.md` "AUTO BATTLE"); OFF, FIGHT ALL, SPARE HARMLESS (Ultima IV PC) |

- **X0.5**: carry the half from one time to the next, so two rewards of 1 give 1. Where a single 0 would
  look broken (a hit that does no damage), round up instead. Check each use for side effects.
- Results stop at the game's own limits (for example 255).

## Pages

`x` = the game has the row, empty = hidden. `(plan)` = not built yet.

| Page | Row | GAW | Golvellius | MW | PS |
| --- | --- | :-: | :-: | :-: | :-: |
| 1 Multipliers | EXPERIENCE | | | x | x |
| | MONEY | x | x | | x |
| | GUILDERS | | | x | |
| | FANGS | | | x | |
| | DAMAGE OUT | x | x | x | x |
| | DAMAGE IN | x | x | x | x |
| | CHARACTER POINTS | | | x | |
| | BATTLES (the encounter rate) | | | x | x |
| | DINA'S PAYOUT | | x | | |
| 2 Travel | WALK SPEED | x | x | x | x |
| | CAVE DOWN SPEED | | x | | |
| | TELEPORT | x | x (plan) | x (SEEN / ALL) | x |
| | MINI MAP (in the dungeon view) | | | | x |
| 3 Helpers | AUTO BATTLE (starts on PAUSE in a battle) | | | x (EVEN / BEST) | x |
| | RUN AWAY | | | x | x |
| | DIAGONAL WALKING | | | | x |
| | HOVERCRAFT ON LAND | | | | x |
| | AUTO UNLOCK DOORS | | | | x |
| | AUTO TORCH | x | | | |
| | SWORD WIDTH | x | | | |
| | CRYSTAL RETURN | x | | | |
| | SWORD REACH | | x | | |
| | EASY CAVE ENTRY | | x | | |
| 4 Cheats | INFINITE LIFE | x | x | x | x |
| | INFINITE MAGIC | x | | ? | x |
| | NO KNOCKBACK | x | x | | |
| | FREE SHOPS | x | x | x | x |
| | FREE FANGS | | | x | |
| | KEEP MONEY ON DEATH | x | x | ? | ? |
| | RUST FREE | x | | | |
| | MAP REVEAL (SEEN / ALL: the in-ROM map) | | | | x |
| | ADD ITEM (a list, button 2) | | | | x |
| 5 Fixes | BUG FIXES | | | | x |
| | TEXT FIXES | | x | | |
| | MAP FIXES | | x | | |
| | SWORD HIT FIX | | x | | |
| | FULL WORDS (names and words spelled out) | | | | x |
| 6 Sound test (start screen only) | SONG, EFFECT, STOP (PS: also SOUND) | x | x | x | x |
| 7 Other | game text / sound rows (PS: FONT, LETTERS, SOUND; Golvellius: OVERWORLD MUSIC) | | x | | x |
| | SET DEFAULTS (always last) | x | x | x | x |
| | VERSION (a line to read; the cursor passes it) | x | x | x | x |

- The PC overlay (F1) groups its rows by the same rules: MULTIPLIERS, TRAVEL, HELPERS, CHEATS, FIXES (empty pages are left out), then DISPLAY and SOUND, which are PC-only. Its row names are its own (EXP, UNLIMITED MESETA ...).
- Ultima IV has a PC build only so far (no column above). It has EXPERIENCE, GOLD, DAMAGE DEALT, DAMAGE RECEIVED, BATTLES; WALK SPEED; AUTO
  BATTLE; INFINITE LIFE, INFINITE MAGIC, FREE SHOPS, on the pages of the same names (`ultima-iv.md`). What the original keeps secret (the
  party's virtues) is a page of its own that is not listed until an option on DISPLAY is on.
- Wonder Boy III, PC build only: GOLD, DAMAGE DEALT, DAMAGE RECEIVED; PASSWORD MEMORY (helper); INFINITE LIFE, INFINITE WEAPONS, INFINITE KEYS,
  INFINITE JUMPS, FREE SHOPS (no gold and no charm points: the user joined IGNORE CP to it to make room, 2026-12-29), KEEP WEAPONS (like KEEP MONEY ON DEATH), NO WATER SLOWDOWN (seven cheats: the page
  is full, so ALL FORMS and CHANGE ANYWHERE (X / Y) have a page of their own behind it: FORMS, 2027-01-02); TITLE SCREEN on DISPLAY (`wonder-boy-3.md`). Its MAP REVEAL shows what is missing: dark = not seen yet, yellow = a door not used yet (the other games' WHOLE MAP does not
  tell them apart; user, 2026-12-29: "to see if I have missed a secret room").
- Wonder Boy in Monster Land, PC build only: GOLD, DAMAGE DEALT, DAMAGE RECEIVED; CONTINUE (HELPERS); INFINITE LIFE, INFINITE TIME, INFINITE MAGIC, INFINITE
  ITEMS, INFINITE KEYS (a round's gate), INFINITE JUMPS, FREE SHOPS (seven: the page is full); LANGUAGE (DISPLAY).
- Wonder Boy in Monster World, PC build only: GOLD, DAMAGE DEALT, DAMAGE RECEIVED; PASSWORD MEMORY (HELPERS); INFINITE LIFE, INFINITE MAGIC, INFINITE ITEMS, INFINITE
  JUMPS, FREE SHOPS, NO WATER SLOWDOWN.
- Ys, PC build only: EXPERIENCE, GOLD, DAMAGE DEALT, DAMAGE RECEIVED; INFINITE LIFE, INFINITE ITEMS, HEAL ANYWHERE, FREE SHOPS; BUG FIXES
  (on by default; `ys.md`).
- A row that does not fit a page's definition cleanly stays where the user put it: TELEPORT (adds a function, but it is
  travel; set to ALL it is a cheat), CRYSTAL RETURN (travel or helper: helper), RUN AWAY (helper).
- At most 7 rows a page (Phantasy Star's window holds 5). MW's MULTIPLIERS has 7.
- Phantasy Star Plus keeps BATTLES on TRAVEL for now: its window holds 5 rows and the start screen's first page has GAME
  too, so MULTIPLIERS would need 6 (a taller window needs RAM that OptBuf / MenuBuf do not have). A design decision
  for later: GAME on a page of its own, or a window with 6 rows.
- For the same reason FULL WORDS is on FIXES in Phantasy Star Plus (2026-12-26): with VERSION the OTHER page would have needed 6 rows.
- The sound rows (SOUND = PSG / FM) are on OTHER in Phantasy Star; Golvellius has its own SOUND options (music,
  chip) elsewhere, see `golvellius-options.md`.

- MONEY is horns (GAW), gold drops (Golvellius), meseta (PS). FREE SHOPS covers the same currencies.
- MW keeps its two currencies apart: GUILDERS and FANGS instead of MONEY; FREE SHOPS (guilders) and FREE
  FANGS.
- DAMAGE IN X0 and INFINITE LIFE both stay: the latter also covers damage outside battles.

## The Pause menu (all four games, the user's idea, 2026-12-14)

PAUSE (controller START) opens our own menu inside the game; PAUSE again exits to the game from anywhere in it;
STATS / MAP / OPTIONS close back to the menu. Per game:

| Game | Entries | Notes |
| --- | --- | --- |
| Phantasy Star | MAP, STATS, OPTIONS | built |
| Golvellius | STATS, SAVE, MAP, OPTIONS | built (overworld; caves only freeze, as before). STATS = the inventory screen |
| Miracle Warriors | STATS, (MAP), OPTIONS | built: STATS, OPTIONS (map, town, cavern; title screen: PAUSE = OPTIONS); no in-ROM map yet |
| Golden Axe Warrior | MAP, OPTIONS | built: MAP, TELEPORT (with VISITED / ALL, on the overworld), OPTIONS (all pages). no STATS |

STATS in PS and MW: a box per character, 2 x 2.

## ITEM SORT (Phantasy Star only)

Not an OPTIONS row: a SORT entry beside USE / EQUIP / DROP, choosing TYPE / NAME / OFF. Display only.
Built in PS Plus (`Patches/sms/PhantasyStar/RESEARCH.md`).

## TELEPORT

- VISITED / ALL: an in-game choice of places (towns, caves, dungeons), free of spell and items.
- OFF: the original game (Phantasy Star's Fly spell unchanged).
- Phantasy Star: an in-game list, grouped by planet. It replaces the overlay's FLY LIST and FLY COST. The
  jumps are the ones `ps_fly.c` makes. It opens from its own `FLY` entry in the player menu, shown with
  VISITED / ALL. ALL = every place, whether the story has opened it or not, plus the Credits Dungeon. Built in PS Plus
  (`Patches/sms/PhantasyStar/RESEARCH.md`).
- Golvellius: the Plus map page can carry the choice. MW and GAW: decide after research.

## To check before building

- PS: how many rows its window can take.
- Golvellius: walk speed X4 (too fast to the user's taste, kept for conformity; scrolling and EASY CAVE
  ENTRY need tests).
- MW: is there a magic meter; what happens to money on death.
- PS: is there any money loss on death to switch off.
- GAW: walk speed X2 / X4 is new.
- MW and GAW ROMs: free space, save memory, where the menu opens.

## Order

Phantasy Star Plus first (its menu exists), then Golvellius Plus, then research for MW and GAW.

## SET DEFAULTS (built 2026-12-14)

Every game's OPTIONS: PAUSE (START) there asks "SET DEFAULTS?" NO / YES (NO preselected; the user's choice). PAUSE
then does nothing else in that window: the game's own back button closes it. In Golvellius, Miracle Warriors and
Phantasy Star Plus; Golden Axe Warrior Plus gets it with its OPTIONS. PC overlay menus: no.
Phantasy Star Plus (user, 2026-12-14: the hint line looked bad): no hint line; SET DEFAULTS is a row of its own,
the last of the last page (button 2 asks), PAUSE still works. Golvellius and MW Plus still show a hint.

## VERSION (built 2026-12-26)

The user's wish: the version of the patch in its own menu, under SET DEFAULTS, and in the package for hack sites. The number is the app version
in which **that** patch last changed (so the four may differ), kept in one place: `app_info.toml` `[patches]`. The patch builds write it into
`build/version.inc` (`write_version_inc` in `gv_build_patch.py`: `PATCH_VERSION`, `PATCH_VERSION_6` right-aligned, `VERSION_LEN`; at most 6
characters, the room of a value) and into the player's readme in `dist/`. `Tools/check_patch_versions.py` compares app_info.toml, readme, .bps
and `game.toml`, and asks for a higher number when a patch differs from the last release; the Check workflow runs it on every pull request.

In Golden Axe Warrior, Miracle Warriors and Golvellius Plus the page's drawing routine writes the line after the rows (the row count, and so the
cursor, does not know it). In Phantasy Star Plus it is an option of the table (`OPT_VERSION`) that the cursor passes (`OptSkip`).

## Start screen: NORMAL / PLUS (Phantasy Star Plus, built 2026-12-14)

The user's design: settings chosen on the start screen go into a new game and are saved with it; a loaded save's
own settings win. Our addition: a save without settings (an original save, or a NORMAL one) takes the start
screen's, so an original save can become a Plus game. GAME = NORMAL is the game as released (also our menu
entries, the Pause menu and the every-level level-ups off); PLUS turns those on, and changing any other row sets
PLUS. Kept in the cartridge RAM outside the save slots. The start screen also shows `(C) PLUS 2026` (gold) beside
`(C) SEGA 1988` (user's mock-up and color choice). Golvellius Plus has the same (user, 2026-12-14: all four
games get it; details in `golvellius-plus.md`), and Miracle Warriors Plus (OPTIONS stays on PAUSE there;
`miracle-warriors.md`) and Golden Axe Warrior Plus (OPTIONS is a third entry of NEW GAME / LOAD DATA; its page
has the four pages; `golden-axe-warrior.md`).

## PC overlay options in the code

Each game's options are one table (`QolOpt k_opts[]` in `Common/sms/<Game>/<game>_qol.c`, types and helpers in
`Common/sms/Shared/qol.h`): a row = the F1 page, the `HudOption` (label, value names, the index variable, changed
callback, help line), the ini key, how an ini value maps to the index (`QOL_INT`, `QOL_TRUNC`, `QOL_BOOL`,
`QOL_NOT`, `QOL_FLOOR`, `QOL_MID`, `QOL_NEAR`, `QOL_FF`, `QOL_TEXT`) and the ini line's comment. `qol_load` /
`qol_save` / `qol_pages` do the rest, so a new option is one row. Rules:

- Keep the rows in the menu's order: the ini lists them in the table's order. A row with page `NULL` is only in
  the ini (Phantasy Star's `item_names`, switched on the ITEMS page).
- An option's default is its variable's initial value (the original game).
- `QO_PLUS`: the row also exists with the game's Plus ROM. Without it the row is left off the pages there and,
  unless the game sets `plus_keeps` (Phantasy Star), out of the ini and back at its default.
- Shared: `qol_ff_i` / `qol_ff_names` / `qol_on_ff` (FAST FORWARD), `qol_music_i` / `qol_sfx_i` with
  `qol_psg_gains` / `qol_fm_gains` (volume: the game's `sound_frame` only finds the channels its effects
  use), `qol_mult` / `qol_pct` (value names), `qol_box` (panel box), `qol_save_file` (files beside the save).
- Golvellius keeps its own value names (`1X (ORIGINAL)`, like its Plus OPTIONS page).

## The OPTIONS code in the four Plus patches

The four patches show the same pages, but each has its own copy of the menu code, written one after the other
(PS first). What differs is mostly how a row is described:

| Patch | A row | Pages | Settings at the start screen |
| --- | --- | --- | --- |
| Phantasy Star Plus | `OPTION text, byte, shift, mask, count, names[, width]`, one flat table | `PageStart` ranges of that table, `OptHidden` skips rows | 6 bytes at SRAM `$9F00` + check byte (`$5A` + sum) |
| Golvellius Plus | `OPTION byte index, shift, mask, count, names, label`, one flat table | `OptPages`: per page a list of row numbers (`$FF` = end) | 4 bytes at SRAM `$8010` + check byte (sum xor `$A5`) |
| Miracle Warriors Plus | `[option id, label, names]` (5 bytes); the id gives the byte (`OptAddr`) | `PageTable`: per page a count, a title and its rows | 16 bytes at SRAM `$9A00` + check byte (`$A5` + sum) |
| Golden Axe Warrior Plus | `ROW label, address, mask, count, names` (records reached through IX) | `PAGE_HEAD text, length, count` + row pointers | 7 bytes at SRAM `$9F00` + check byte (sum xor `$A5`) |

The same in all four: a page has a title and rows; a row has a label, where its value lives (a byte, or a bit
field of one), the number of values and their names; GAME (NORMAL / PLUS) leads the start screen's first page;
SET DEFAULTS is the last row (no value; every setting 0 = the original game); SOUND TEST rows have no setting; Left /
Right step a value with wrap, Up / Down move between rows, and a page change redraws; the start screen's settings
sit in the cartridge RAM behind a check byte. What each game must do its own way: drawing (its letters, window
frames and name table), reading the pad, its cursor sounds, where the settings live in RAM and in a save, and how
the Pause menu enters and leaves the page.

Plan (review 2026-12-23): the next Plus patch (Ultima IV, Wonder Boy or Ys) gets a shared include,
`Patches/sms/Shared/options.inc`: macros for one row and page format (label, address, shift, mask, count, names,
flags such as hidden or no value) and the game-independent routines (find a page's rows, get / set / step a value,
skip hidden rows, SET DEFAULTS, the check byte, the cursor's moves), which call a few routines the game supplies
(draw a row, draw the frame and title, read the pad, play a sound) and use RAM the game names with `.DEFINE`s. The
four patches keep their own code: it works and is tested. One of them moves onto the include only together with a
test that its pages look and store the same as before (pictures of every page, the settings bytes after each change).
