# Phantasy Star Plus (our own ROM patch, work in progress)

A patch for **Phantasy Star (USA, Europe) (Rev A)** (No-Intro, 512 KB, CRC32 `00BEF1D7`) that adds
an OPTIONS menu inside the game, so it also works in an emulator or on a console. Every option
starts at the original game's behavior.

## The start screen: NORMAL or PLUS

The title screen reads START, CONTINUE, OPTIONS, and the bottom line `(C) SEGA 1988 (C) PLUS 2026` (ours in
gold). OPTIONS opens the OPTIONS window on a screen of its own: the settings a new game starts with. Its first
page begins with **GAME**:

- **NORMAL** (the default): the game as released. Every option is off, the player menu has the game's five
  entries, the item box has no SORT, PAUSE pauses, a battle gives at most one level, and an EXP that reaches
  65535 stops there as in the original.
- **PLUS:** our additions below. Changing any other row of the window sets PLUS.

The settings stay in the cartridge RAM outside the save slots (`$9F00`, also after power off). START begins a
game with them. CONTINUE: a save keeps its own settings; a save that has none (every option byte 0: from the
original game, or played in NORMAL) takes the start screen's. So an original save gets the Plus features by
setting PLUS on the start screen before loading it.

## The OPTIONS window

With GAME = PLUS the player menu (button 2 on a map or in a dungeon) has a sixth entry, OPTIONS. OPTIONS opens
a window in the middle of the screen with six pages (seven on the start screen, which adds SOUND TEST), the page scheme
the same in all our games (`Docs/notes/options-spec.md`):

| Page | Option | Values (first = original) | What it does |
| --- | --- | --- | --- |
| 1 MULTIPLIERS | GAME | NORMAL, PLUS | the start screen's window only (above) |
| 1 | EXPERIENCE | X1, X2, X4, X6, X8, X10, X25, X50, X100, X0, X0.5 | experience from random battles (65535 at most) |
| 1 | MONEY | the same | meseta from random battles (65535 at most); treasure chests stay as they are |
| 1 | DAMAGE OUT | X1, X2, X4, X6, X8, X10, X0, X0.5 | damage the party deals (255 per hit at most) |
| 1 | DAMAGE IN | the same | damage the party takes (X0: none) |
| 2 TRAVEL | WALK SPEED | X1, X2, X4 | faster walking on the planets and in towns (vehicles X2 at most) |
| 2 | BATTLES | NORMAL, DOUBLE, NONE, HALF | how often random battles start (planets and dungeons) |
| 2 | TELEPORT | OFF, VISITED, ALL | a FLY entry in the player menu that takes you to a town, cave or dungeon (below) |
| 2 | MINI MAP | OFF, NORTH, AHEAD | a small map in the corner of the dungeon view (below) |
| 3 HELPERS | AUTO BATTLE | NO, YES | PAUSE in a battle: the party attacks by itself (below) |
| 3 | RUN AWAY | NORMAL, ALWAYS | ALWAYS: RUN always gets away, except from the five bosses the game never lets you flee |
| 3 | DIAGONAL WALKING | NO, YES | two directions held walk a staircase of whole cells (original: up / down first) |
| 3 | HOVERCRAFT ON LAND | NO, YES | the Hovercraft also drives on land; board it anywhere (get out to enter a town) |
| 3 | AUTO UNLOCK DOORS | NO, YES | a button facing a locked door opens it with the DUNGNKEY or MIRCLKEY you carry (magic doors: MIRCLKEY) |
| 4 CHEATS | INFINITE LIFE | NO, YES | the party loses no HP: battles, lava, gas, chest traps; nobody is petrified |
| 4 | INFINITE MAGIC | NO, YES | spells cost no MP (a spell still needs enough MP to be cast) |
| 4 | FREE SHOPS | NO, YES | shops, healers and other fees take no meseta |
| 4 | MAP REVEAL | SEEN, ALL | ALL: MAP shows every floor, planet and town whole, also those not visited (SEEN: what you explored) |
| 4 | ADD ITEM | | in game only: a list of all 64 items by kind, button 2 adds one |
| 5 FIXES | BUG FIXES | NO, YES | two soft locks of the original game, below |
| 5 | FULL WORDS | NO, YES | item, enemy and command names spelled out, with wider windows (below) |
| 6 SOUND TEST | SONG, EFFECT, STOP, SOUND | | the start screen's window only: button 2 plays |
| 7 OTHER | FONT | DEFAULT, PRISTINE, POLARIS | the game's text in Pristine Bold or Polaris |
| 7 | LETTERS | CAPITALS, SMALL | there with FONT = PRISTINE only; SMALL: capitals and small letters (see below) |
| 7 | SOUND | PSG, FM | with the Japanese sound driver in the ROM (below) |
| 7 | SET DEFAULTS | | button 2 asks SET DEFAULTS? NO / YES: every option back to the original (GAME stays) |
| 7 | VERSION | | this patch's version, only to read (`app_info.toml` `[patches]`) |

INFINITE LIFE and MAGIC keep what the party has: they do not heal or refill.

Up / Down picks a row of the page; the last row is `<PAGE>` (our own arrow tile, `$19F`), and `n OF 6` stands
centered under it in the window's bottom frame. Right or button 2 shows the next value (on `<PAGE>`: the next
page), Left the one before, button 1 closes the window. Right goes up, Left goes down, and the lists wrap round,
so the original value always sits between the two directions. PAUSE anywhere in the window also asks SET
DEFAULTS? (no hint on screen). X0.5 experience and money carry the half to the next battle; half damage is
rounded up, so a hit still hurts. Each save slot keeps its own settings (SAVE stores them with the game).

EXPERIENCE and MESETA change only random battles. The set battles keep the game's rewards: the story
battles (Dr. Mad, Saccubus, Lassic, Dark Falz, Tarzimal, Shadow, the Gold Dragon, the robot cops ...)
and the dungeons' fixed encounters (Medusa, Titan, the dragons and the monsters that guard things).

TELEPORT: with VISITED or ALL the player menu has a seventh entry, FLY. It opens a list by planet, five places
a page: Up / Down moves (past the last row: the next page), Left / Right turns the page, button 2 goes there,
button 1 closes. It needs no spell, MP or item and also works inside a dungeon. You arrive at the town, or
inside the dungeon's entrance; walking back out puts you in front of it. VISITED lists the places this save has
been to (noted from now on, whether the option is on or not: an original save starts with an empty list). ALL
lists all 50, also places the story has not opened yet, which can put the story out of order. On its last page,
SPECIAL, ALL also has the Credits Dungeon, the one walked through during the ending: it was never meant to be
played, so the usual spell and item are your way out, with nothing added to it. The Fly spell is unchanged.

AUTO BATTLE: with YES, PAUSE (START on a controller) in a battle makes the party attack by itself: each
character attacks, without the command window. Every battle starts by hand. Button 1 or 2, held or just
pressed, takes over again: the menu is back at the next character's turn, and another PAUSE starts it again.
Messages that wait for a button still wait (that press also takes over). With YES, PAUSE no longer pauses the
game during a battle; with NO it does, as before.

## The Pause menu

With GAME = PLUS, PAUSE (START on a controller) on a map or in a dungeon opens a small menu:

- **MAP:** the planet or the dungeon floor the party is on, as far as it has been seen, on a screen of its own
  (below).
- **STATS:** a box for each character in the party: level, HP and MP (now and maximum), EXP and NEXT, the EXP
  still needed for the next level ("-" at level 30). Button 1 or 2 goes back to the menu.
- **OPTIONS:** the same window as in the player menu. Button 1 goes back to the menu.

Button 1 closes the menu; PAUSE closes it from anywhere inside it. In battles, talks and on the ship PAUSE pauses
the game as before.

## The map

MAP has a page for each planet the game has seen, each town visited and each dungeon floor explored. Left / Right
goes from place to place: each planet, then its towns by name, then its dungeons by name (the Credits Dungeon
last). In a dungeon, Up / Down goes to the floor above / below (floors not explored are skipped); Left / Right
arrives on the floor the party is on, else on the floor with the way in, else on the explored floor nearest to it.
On a planet's or a town's page Up / Down goes to the planet before / after. Button 1 goes back to the menu. MAP
opens on the floor or the town the party is in, else on the planet, else on the floor seen last. Button 2 is ZOOM
(where the bottom frame says 2 ZOOM): the arrows move the picture, button 1 or 2 goes back to the page.

- **ZOOM on a planet or a town** shows it at the game's own size, as when walking, around the party (else around its
  middle). The arrows glide it a map square at a time, faster from the third square on, also diagonally; a planet
  goes round, a town stops at its edges. Parts of a planet not seen are black (MAP REVEAL = ALL: none). While it
  moves the frame is taken away; it comes back with the name and the help line when the picture stands still.
  A blinking disc fills the map square the party stands on. It takes about two thirds of a second to open.

- The music plays on evenly while MAP makes its pictures.

- **A planet** (Palma, Motavia, Dezoris): the whole planet at one pixel a map square (128 x 96, in a frame), the
  parts seen in their colors and the rest black, with a blinking ring where the party is (not in a town). Seen is
  counted in quarter screens (8 x 6 squares): every quarter the view has covered.
- **A town:** the town at half size with the game's own pixels inside a frame (most towns fill the screen and their
  outer edge is under the frame; Scion is larger), its name in the top frame and the party's ring where it stands.
  The page is centered on the party, or on the town's middle when the party is elsewhere. A town has a page once it has been
  visited (TELEPORT's list of places visited). Skure and Twintown have two pages each: the town and its map on the
  surface.
- Planets and towns have pages only when MAP is opened on a planet or in a town: in a dungeon only the floors.
- The pictures of planets and towns are made by the console from your ROM when a page is shown (the patch holds
  none of the game's pictures). The first time a town is shown takes about 1 second, a planet about 3; the console
  keeps what it made in the cartridge RAM, so later a planet takes under 2 seconds and a town under half a second.
- **A dungeon floor:** one tile a cell (16 x 16), its name in the top frame and a key beside it: stairs up and down,
  the exits (stairs and doors that lead out, on gray), doors, locked doors (a padlock) and magic doors (a gem), chests (an
  empty box once opened), events ("!", gone when done), pits (an X) and fake walls (only the outlines of the bricks). Floor and
  bricks have the colors of that cave. The party's mark blinks and points the way it faces.
  ZOOM shows the same symbols at 16 x 16 pixels inside the frame, 11 of the floor's 16 rows (up / down move them);
  the frame's sides cover the outer half of the first and the last column. The game keeps some places on one floor
  (Medusa Tower 5F-7F and Baya Malay Tower B3F-B1F, Iala and Naula Cave, ...): each is a page of its own dungeon,
  showing only its part (and the walls around it).

- **Seen** is what the dungeon view has shown at rest (up to three cells ahead and their sides while the way is
  open, the closed cell that ends it, a fourth cell ahead when closed), the eight cells around the party, and
  after stairs, a door or a dungeon's way in, the eight cells around that passage: the same rule as the PC
  build's map. Nothing is seen on a dark floor until it is lit. Pits and fake walls show as soon as their cell
  is seen (as the PC map's default).
- **MAP REVEAL = ALL** (CHEATS page) shows every floor, planet and town whole, also those not visited yet. What you
  explore is still noted: back on SEEN, MAP shows only that again.
- **Shared floors:** some layouts serve several places (the Medusa Cave, the Gothic Tunnel and the Baya Malay
  Pass are parts of one floor); the name is the part the party is in, or for another floor the part first seen.
- **Kept:** in the second 16 KB of the cartridge RAM, which the game never uses: a record (floors and planets) for
  the game being played and one per save slot. SAVE copies the map to the slot, CONTINUE takes it back (a save from the original
  game, or one changed elsewhere, starts with an empty map), START begins with an empty one. Exploring is noted
  with GAME = NORMAL too, so turning PLUS on later shows it.
- **32 KB of cartridge RAM** are needed (emulators and flash carts have them). The original cartridge has 8 KB,
  which shows up twice: then nothing is written there and MAP says THE MAP NEEDS 32 KB OF CARTRIDGE RAM.

## MINI MAP

With NORTH or AHEAD (TRAVEL page) the dungeon view has a small map in its upper right corner, in a window's frame:
the 7 x 7 cells around the party in MAP's symbols and the cave's colors, as far as the floor has been seen (all of it with MAP
REVEAL = ALL). NORTH: north is up, and the mark points the way the party looks. AHEAD: the way it looks is up, so the
map turns with the party. It stays while the party walks and goes away while a menu, a message, a person or an enemy is
on the screen. As with MAP there is none on a dark floor until it is lit, and none with 8 KB of cartridge RAM. A step
takes one frame more (38 instead of 37).

## The item list's pages

With more than 8 items the game's list has a NEXT row, and Left / Right turn the page too. With GAME = PLUS
the row reads `<NEXT>`, centered, with the OPTIONS window's arrows, to show that.

## Full words

FULL WORDS = NO shows the game's own words and window sizes. With YES:

- the player menu, the item box, the battle menu and the spell lists spell their words out (ATTK, MAGC, EQP, THUN,
  PROT, TELE ... become ATTACK, MAGIC, EQUIP, THUNDER, PROTECT, TELEPATHY);
- items and enemies have their whole names (LAC. SLD is LACONIAN SHIELD, G.SCORPI is GREAT SCORPION), 15 letters
  at most: the item list, the equipment, the shops, the enemy's name in battle and the messages;
- the message box is wider: its lines break where the game's do (18 letters), and a line with a long name
  grows by that name's extra letters (25 at most);
- the item list's money row reads MESETA instead of MST;
- the STATS window is a column wider and reads LEVEL, EXP, ATTACK, DEFENSE, MAX HP, MAX MP and MESETA.

## Item sorting

In ITEMS, the box for a chosen item reads USE, EQUIP, DROP and SORT. SORT opens TYPE / NAME / OFF:

- **TYPE:** key items first (Torch, Nuts, Roadpass, keys and the other story things), then the usable items
  (Cola, Burger, Flute ...), vehicles, weapons, armor and shields.
- **NAME:** alphabetical.
- **OFF:** the order you got them in, as in the original game.

Only the list is sorted: the inventory itself is never rearranged, so OFF brings the old order back at any time and
saves work with the original game both ways. The choice is saved with the game and also applies to the item list
in battle and when selling.

FONT and LETTERS: a change shows at once, also in the intro of a new game. LETTERS = SMALL writes the game in
capitals and small letters. Messages and the story get capitals at the start of a sentence, on names and on "I";
menus, windows and lists get a capital at the start of each word (HP, MP and EP stay as they are). On the start
screen, START, CONTINUE and OPTIONS use the chosen font and letters too (with GAME = PLUS); the line at the
bottom stays. Every character of the original stays.
The name-entry screen shows capitals. The row is there only when the font file
was at hand at build time: `Fonts/zx-origins/pristine/Pristine Bold.ch8`, your own download from
<https://damieng.com/zx-origins> (not in this repository). Pristine font by DamienG.

BUG FIXES also moves one misplaced period: Nero's `"Odin."` reads `"Odin".`, as the script writes its other
quoted words.

The two soft locks (both found by the PS retranslation, PSRP; our own code):

- The Air Castle: leaving it needs the Laerma nuts with Myau alive, else Alis's Fly, Noah's Rise or a
  TranCarpet, and there is no inn up there. If none of them is left, the chest after the Lassic battle (or
  any later battle at the castle) holds a TranCarpet.
- The ship: when the Luveno is finished the spaceports close; with Paseo as the last church, Fly or a
  TranCarpet would leave the party on Motavia and the ship on Palma. The last church becomes Camineet's.

The PC builds' third fix, the text box line count, is never visible in this version of the game, so the
patch leaves it out.

Levels (with GAME = PLUS, no option of its own): a character gets every level the experience reaches after a battle, not only
one as in the original, with a "level up" message for each and at most one about new spells. So the church no
longer shows a wrapped number after a large reward, and a character at 65535 experience still levels up (the
original skips the check then). A save that shows the wrong number catches up after its next battle.

This folder holds only our own source: `phantasy_star_plus.asm` (the memory map, the shared names and macros) and
the parts it includes from `src/`, one source in this order: `hooks` (the hooks in the game's code), `stubs` (the
fixed banks), `menus` (bank 32's windows, the damage arithmetic, OPTIONS), `teleport`, `add_item`, `pause`, `words`
(FULL WORDS), `items` (ITEM SORT), `title` (the start screen), `text_sound` (LOWERCASE, the banked SOUND part),
`map`, `map_views`, `map_full`, `map_planets` (MAP), `mini_map` (MINI MAP). New code goes into the part it belongs to and
always into a `.SECTION` (code outside one lands where the assembler's counter happens to be: `Far_MenuCount` stood
there by luck until another part grew); a new part is cut only between sections (a heading inside a `.SECTION` is no place to
cut), and a pure move is checked by building
before and after: `psplus.sms`, the `.bps` / `.ips` and the patched ROM must be byte for byte the same. No ROM data
is stored here: the patch is always built from your own ROM. Research: [RESEARCH.md](RESEARCH.md).

## Build

```sh
git submodule update --init External/wla-dx          # once: the WLA-DX assembler (the user's fork)
python -I Tools/sms/ps_build_patch.py [<ROM>]        # ROM found in ROMs/ by CRC32 when not given
```

Needs the MSYS2 tool chain (`C:\msys64\ucrt64`: gcc, cmake, ninja). Output (git-ignored):

- `Patches/sms/PhantasyStar/build/Phantasy Star Plus.ips` and `.bps` (the BPS refuses a wrong source ROM)
- `ROMs/sms/Patched/Phantasy Star (USA, Europe) (Rev A) [Phantasy Star Plus].sms`

PC build: `Games/sms/ps-plus`, `Games/sms/ps-plus/build.ps1` after every new patch (`sh Tools/sms/plus_rebuild.sh
ps` = the patch, the hooks below and the PC build in one go). Its `game.toml` is kept by hand: the `[jump_tables]`
entry `0x4034` (the patch's seven-entry player menu table) and the `[insn_hooks]` from `python -I
Tools/sms/ps_find_hooks.py --update Games/sms/ps-plus/game.toml`. The PC overlay menu does not offer the options the
ROM has (EXP, MESETA, UNLIMITED MESETA, ENCOUNTERS, DAMAGE DEALT / RECEIVED, RUN AWAY, WALK SPEED, ORIGINAL BUG
FIXES, DIAGONAL WALKING, HOVERCRAFT ON LAND, AUTO UNLOCK DOORS); they stay at the original values there.

## Status

| Stage | What | State |
| --- | --- | --- |
| 1 | ROM grows to 1 MB (banks 32-63 new), ID block at bank 32 `$8000` ("PHANTASY STAR PLUS"), the name-entry loader moves to bank 32 so banks 0 / 1 have room for stubs | built; plays as the original |
| 2 | `OPTN` entry and window: experience, meseta, free shops, battles, damage | built |
| 3 | Second OPTIONS page; walk speed, run away, bug fixes; EXPERIENCE / MESETA up to X100, random battles only | built |
| 4 | The common options pages (`Docs/notes/options-spec.md`): the rows of stages 2 and 3 on four pages, the common values, a PAGE row | built |
| 5 | INFINITE LIFE / MAGIC, DIAGONAL WALKING, HOVERCRAFT ON LAND, the wider window | built |
| 6 | FONT (DEFAULT / PRISTINE capitals); the player menu in full words | built |
| 7 | TELEPORT | built |
| 8 | Item sorting (SORT in the item box) | built |
| 9 | AUTO BATTLE | built |
| 10 | FULL WORDS: item and enemy names, the wider windows; the option | built |
| 11 | The start screen's OPTIONS and GAME (NORMAL / PLUS); SET DEFAULTS; the `(C) PLUS 2026` line | built |
| 12 | Upper and lower case (LETTERS = SMALL with FONT = PRISTINE) | built |
| 13 | MAP in the Pause menu: the dungeon floors explored, per save slot | built |
| 14 | MAP: the planets (Palma, Motavia, Dezoris), the parts seen | built |
| 15 | MAP: the towns at half size, ZOOM (the floors; planets and Scion until stage 16 replaced it); the pictures made by the console | built |
| 16 | MAP: ZOOM on a planet or a town = the full view (the game's own size, smooth scrolling) | built (draft) |
| 17 | MINI MAP in the dungeon view | built |

## FM sound (optional)

Bank 44 of the Plus ROM is empty (`$FF`); the patch holds none of SEGA's data. With the Japanese sound driver
(the 16 KB bank with CRC32 `CFACAEB8` of Phantasy Star Japan, Japan Rev 1, SEGA AGES English or Japanese, or Korea)
copied into it, the OPTIONS OTHER page has SOUND = PSG / FM. `Tools/sms/ps_fm.py` (the build and a command line),
`Tools/sms/ps_plus_tool.py` (a window) and the launcher do it, and make the same ROM. Details:
`Docs/notes/phantasy-star-options.md`.
