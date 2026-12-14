# Changelog

One section per release, newest first. The section `## v<version>` becomes the text of the GitHub
Release for the tag `v<version>` (`.github/workflows/release.yml`); a release branch is checked for it
(`.github/workflows/check.yml`).

## Unreleased

- Phantasy Star Plus: FONT has a fourth value, LOWERCASE: the story, messages and the names in lists and battles
  in capitals and small letters (Pristine). Menus and save names stay in capitals.
- Phantasy Star Plus: the title screen has OPTIONS, the settings for a new game, kept also after power off. Its
  first row, GAME, is NORMAL (the game as released, the default) or PLUS (our features). A save keeps its own
  settings; a save from the original game takes the title screen's, so it can be played with PLUS. The title
  also reads (C) PLUS 2026.
- Phantasy Star Plus: with GAME = NORMAL the player menu, the item box, PAUSE and level-ups are the original
  game's; the OPTN and SORT entries, the Pause menu and every-level level-ups belong to PLUS.
- Phantasy Star Plus: with GAME = PLUS the item list's NEXT row has arrows: Left / Right turn its pages (as in
  the original game).
- Phantasy Star Plus: SET DEFAULTS is now the last row of the OPTIONS window (PAUSE still works there too); the
  hint line is gone and the PAGE row is tidier.
- Golvellius Plus, Phantasy Star Plus, Miracle Warriors Plus: PAUSE (START) in OPTIONS asks SET DEFAULTS?; YES puts
  every option back to the original game's.
- Phantasy Star Plus: AUTO BATTLE (EXTRAS page, off by default): PAUSE (START) in a battle makes the party
  attack by itself; button 1 or 2 takes over again.
- Phantasy Star Plus: FULL WORDS (TEXT page, off by default): item and enemy names spelled out (LACONIAN
  SHIELD, GREAT SCORPION), wider windows, MESETA in the item list, and a wider message box whose lines break
  where the game's do (a line with a long name grows, up to 25 letters). The full words in the player,
  item, battle and spell menus belong to it too, so with it off they are the game's own again.
- Golvellius Plus: the title screen's OPTIONS starts with GAME, NORMAL (the game as released, the default) or PLUS
  (our features: the Pause menu, AUTO save, SAVE THIS GAME? at Game Over). A save keeps its own settings; one
  without any takes the title screen's. The title also reads (C) PLUS 2026. SET DEFAULTS is now the last row of
  EXTRAS. After updating, set GAME to PLUS once.
- Miracle Warriors Plus: the same GAME = NORMAL (default) / PLUS as the first row of the title screen's OPTIONS
  (PAUSE there); NORMAL has no Pause menu and no option on. The title also reads (C) PLUS 2026, and SET DEFAULTS
  is now the last row of HELPERS. After updating, set the title screen's options again.
- New: Golden Axe Warrior Plus, our own patch for "Golden Axe Warrior": the title menu has OPTIONS, with GAME =
  NORMAL (the game as released, the default) or PLUS, and the title reads (C) PLUS 2026. Pages for MONEY and
  damage multipliers, WALK SPEED, infinite life and magic, no knockback, free shops, keep money on death, sword
  width and crystal return; with PLUS, PAUSE opens the same pages while playing (MAP does nothing yet). The PC
  build of the patched game keeps the map, teleport, display and sound options.
- New: Miracle Warriors Plus, our own patch for "Miracle Warriors - Seal of the Dark Lord". PAUSE (START on a
  controller) on the map, in a town or in a cavern opens a menu: STATS (a box for each character: level, HP,
  EXP and the EXP left to the next level) and OPTIONS (multipliers, walk speed, battles, run away, infinite
  life, free shops and fangs). PAUSE on the title screen sets the options of a new game. Saves from the
  original game load.
- Export: press E (pad Start) on a game in the launcher to get a folder with the game as a single program,
  beside your ROM, saves and options. It runs without the launcher and can be moved anywhere.
- Game programs no longer need `SDL2.dll` beside them.
- Phantasy Star: a character now gets every level earned in a battle, not only one, each with its own
  message, so with an EXP multiplier the church no longer shows a wrong, huge number. A character whose EXP
  has reached 65535 still levels up.
- Phantasy Star: DAMAGE DEALT and DAMAGE RECEIVED now have the steps X0, X1, X2, X4 and X8. If you had set
  one of them, check it again on the MULTIPLIERS page.
- New: Phantasy Star Plus, our own patch for "Phantasy Star (USA, Europe) (Rev A)": an OPTIONS window inside
  the game (the same four pages as Golvellius Plus), full words in the player menu, two optional fonts, and
  every earned level in one battle. Saves from the original game load. The patch file is in ROMs\sms\Patches\
  and also works in emulators and on flash carts.
- Phantasy Star Plus: TELEPORT (TRAVEL page: OFF, VISITED, ALL): a FLY entry in the player menu lists the
  towns, caves and dungeons by planet and takes you there, without spell or item. Saves from before start with
  an empty VISITED list. ALL also lists places the story has not opened yet, and the Credits Dungeon.
- Phantasy Star Plus: item sorting. The box for a chosen item has a SORT entry (TYPE: key items first; NAME;
  OFF). Only the list is sorted, not the inventory. The box spells USE, EQUIP, DROP in full.
- Phantasy Star Plus: the battle menu and the spell lists are in full words (ATTACK, MAGIC, THUNDER, PROTECT,
  TELEPATHY, TERROR).
- Phantasy Star Plus: PAUSE (START on a controller) on a map or in a dungeon opens a menu: STATS (a box for
  each character: level, HP, MP, EXP and the EXP left to the next level) and OPTIONS. PAUSE again goes back
  to the game. In battles and talks it pauses as before.
- Golvellius Plus: PAUSE on the overworld opens a menu: STATS (the inventory screen), SAVE, MAP, OPTIONS.
  PAUSE leaves it from anywhere. It replaces "1:SAVE  2:MAP" under the inventory screen.
- Phantasy Star: AUTO UNLOCK DOORS (off by default): a button facing a locked door opens it with the
  DUNGNKEY or MIRCLKEY you carry, without the item menu.
- Golvellius Plus: the OPTIONS page is now the four pages all our patched games share (MULTIPLIERS, TRAVEL,
  HELPERS, EXTRAS). New: INFINITE LIFE, FREE SHOPS, DINA'S PAYOUT, WALK SPEED X4, MONEY up to X100 and X0.5.
  Every save slot now keeps its own settings; the title screen's OPTIONS sets what a new game starts with.
  Settings you had before are back at the original values: set them once again.
- Golvellius Plus: NO KNOCKBACK (HELPERS page): a hit in a dungeon no longer throws you back or locks the
  controls. Every page now ends with a `< PAGE >` row and its number at the bottom.

## v0.6.2

A fix for the Phantasy Star Retranslation builds.

- The retranslations keep some of their own code where the original game has none. Some PC options could also act
  inside that code (one case found: UNLIMITED MESETA). They now stay in the game code they were made for.
- Upgrading: unzip over your old folder (ROMs, saves and settings stay), then rebuild your Phantasy Star
  Retranslation builds (R / pad Y in the launcher).

## v0.6.1

A fix for Golvellius Plus.

- Golvellius Plus: loading a game saved from Pause in the middle of a sideways step could hang the game when
  you then walked north to the next screen (it simply closed). Existing saves work as they are.
- If a game crashes, its `run.log` (in the game's folder) now says so and where. Built games get this when you
  rebuild them (R / pad Y).
- Upgrading: unzip over your old folder (ROMs, saves and settings stay). Play Golvellius Plus: the launcher
  makes the new patched ROM and builds the game again.

## v0.6.0

A new in-game menu and new gamepad buttons in every game, plus new options.

- The options overlay is now a menu: a list on the left and the highlighted page beside it, with a short
  description of each option, a QUIT GAME entry and a CONTROLS page that lists every button. Maps fill the
  whole screen once you open them.
- Gamepad buttons changed: L1 = menu (was Start), R1 = side panel (was Back), Start = the console's Pause
  button, Select = straight to the map, R2 = fast forward, L2 = half speed.
- X and Y are the game shortcuts (were LB and RB): Phantasy Star's vehicles and auto attack, Golvellius'
  save slots. In the other games they are a second pair of buttons 1 and 2.
- On the maps: L2 / R2 zoom, X / Y switch map, B goes back. Miracle Warriors' map can now be zoomed.
- Golden Axe Warrior: SWORD WIDTH (GAMEPLAY page) makes the sword's swing 4 or 8 pixels wider on each side,
  so an enemy half a square off your line can be hit.
- Golden Axe Warrior, three more options on the GAMEPLAY page (all off by default): KNOCKBACK OFF, so a hit
  no longer pushes you back; MAP TELEPORT, to jump from the overworld to a town or labyrinth you have
  visited (zoom in on it on the map, press A, then A again); and CRYSTAL RETURN, which takes you back to the
  labyrinth's first room when you pick up its crystal.
- Money that stays (GAMEPLAY page, off by default): UNLIMITED MESETA in Phantasy Star, UNLIMITED HORNS in
  Golden Axe Warrior, UNLIMITED GUILDERS and UNLIMITED FANGS in Miracle Warriors. You can pay for anything,
  and the amount you have does not change.
- SCREEN BORDER (DISPLAY page, every game): a thin black frame around the picture, so text on the bottom line
  no longer sits on the edge of the screen. SMALL by default; OFF gives the old picture.

## v0.5.0

A new game: Golden Axe Warrior.

- Golden Axe Warrior (needs your own ROM, "Golden Axe Warrior (USA, Europe, Brazil)"). Every option starts
  as the original game; press F1 (gamepad Start) to change them.
- Golden Axe Warrior maps: the whole world and all ten labyrinths, filled in as you explore (or shown whole
  with MAP REVEAL). Move the cursor to a room and press A to zoom in. Town names are on the map, and each
  labyrinth you have been in is marked at its entrance, in green once you have its crystal.
- Golden Axe Warrior side panel (F2, gamepad Back): life, magic, horns, crystals and the map around you.
  When you load or save, it shows what is in the highlighted file.
- Golden Axe Warrior options: infinite life, infinite magic, keep your horns when you die, multipliers for
  horns and for damage dealt and received, music and sound effects volume, fast forward.
- Sonic The Hedgehog: a few parts of the game that were not recompiled now are.

## v0.4.0

Golvellius Plus: change the options while you play.

- Golvellius Plus: Pause on the overworld, press button 1 (SAVE GAME), and move down past slot 5 to the new
  OPTIONS entry. Button 1 opens the same OPTIONS pages as the title screen, so every option (fixes, sword
  reach, easy cave entry, speeds, keep gold, multipliers) can be changed during the game. Button 2 saves
  the options and returns to the SAVE GAME page. The Game Over save page is unchanged.
- Golvellius Plus patch: the SAVE GAME page on the Pause screen sits two rows higher to make room for the
  entry. The launcher makes the new patched ROM the first time you play it; saves from the earlier patch
  still work.

## v0.3.0

A save-slot preview in Golvellius Plus, and a fix for its SAVE GAME page after a Game Over.

- Golvellius Plus: when loading (SAVE on the title screen's CONTINUE) or saving (Pause + button 1, or
  YES after a Game Over), the side panel shows the highlighted save slot: play time, crystals, where you
  saved (the area's name and the screens around it), gold, maximum gold, power, and the part of the
  world you had explored in that save. When loading, the gold shown is what you will have after loading
  (half, unless KEEP GOLD is on). Empty slots say so.
- Golvellius Plus patch: after a Game Over, the SAVE GAME page was shifted up by the overworld's
  scrolling (its heading off the top of the screen, part of the overworld still at the bottom). It is
  now drawn in place, and the "SAVE THIS GAME?" question always shows at the bottom of the screen. The
  launcher makes the new patched ROM the first time you play it; saves from the earlier patch still work.

## v0.2.0

Two new features: Build all in the launcher, and a save-slot preview in Miracle Warriors.

- Launcher: A (pad X) builds every game that is not built yet, one after the other (patched games get
  their patched ROM first). Esc (pad B) stops after the current game, a second press cancels that one
  too. If a build fails, the others still run, and at the end the first failed game is selected (see
  its `build_log.txt`).
- Launcher: Esc (pad B) during a build now cancels it and keeps the launcher open (before, Esc closed
  the launcher). Cancelling or closing the launcher during a build now also ends the C compiler, which
  before kept running in the background.
- Launcher: the key help shows the keys of what you used last, keyboard or pad (A is Build all on the
  keyboard but Play on a pad).
- Miracle Warriors: when loading (CONTINUE on the title screen) or saving (QUIT, SAVE in the game), the
  side panel shows the highlighted save slot: guilders, fangs, character points, the party, and where
  you saved on that save's own map, plus the world overview. Empty slots say so.

## v0.1.4

A clearer README on GitHub; the zip is the same as v0.1.3 apart from the version number.

- `README.md` (GitHub page): the "Patched games" section explains the included patches, which original
  ROM each needs and how the launcher applies them; maintainer-only text moved to the notes.

## v0.1.3

American spelling in the texts of the zip; the launcher and the games work as in v0.1.2.

- `README.txt`, `CREDITS.md` and `Engine\Compiler\SOURCES.txt`: "license" instead of "licence".

## v0.1.2

The project is now public on GitHub. The launcher and the games work as in v0.1.1.

- `README.txt`: describes the project as a recompiler for 8-bit console games (so far Sega Master
  System games).

## v0.1.1

Corrected credits; the launcher and the games work as in v0.1.0.

- `CREDITS.md`: the license of the recompiler engine (PolyForm Noncommercial 1.0.0 with additional
  permissions: donations and advertising are allowed, payment must never buy access), the patch files
  that come with the zip (Golvellius Plus, the Phantasy Star Retranslation 2.6.1 zips), the bundled C
  compiler (MSYS2 MinGW-w64 packages) and SDL2 with their licenses, and the original smssum repository.

## v0.1.0

First release (private test release).

**How it works:** unzip, put your own ROMs into `ROMs\sms\` (see `ROMs\README.txt`) and start
`Launcher.exe`. The launcher recognises each ROM by its checksum, shows its title screen, and builds the
game on your PC the first time you play it (1-2 minutes, Golvellius about 5). Everything needed is in
the zip, including the C compiler. No games or ROMs are included.

### Games

- Phantasy Star: Rev A (English), the first USA / Europe version, Japan, Japan Rev 1, Brazil, Korea,
  Sega Ages (English and Japanese), and the Phantasy Star Retranslation 2.6.1 by SMS Power! (Catalan,
  German, English, English literal, Spanish, French, French extended, Latin, Brazilian Portuguese).
  The retranslation patches are included, unchanged; they need the first Japanese ROM.
- Golvellius - Valley of Doom, and Golvellius Plus (our own ROM patch, included).
- Miracle Warriors - Seal of the Dark Lord.
- Sonic the Hedgehog, Sonic the Hedgehog 2 (both versions) and Sonic Chaos, used to test the engine.

### Extras

All off or at the original game's setting unless you change them in the F1 overlay.

- Phantasy Star: maps of the overworlds, towns and dungeons (filled in as you explore), side panel,
  walk speed, EXP / meseta / encounter options, FM or PSG sound, typo fixes.
- Golvellius: overworld and cave maps, side panel, options. Golvellius Plus adds its own options page.
- Miracle Warriors: map and panel.
- All games: F1 (pad Start) options overlay, Tab fast forward, F11 fullscreen, Esc asks before quitting.
