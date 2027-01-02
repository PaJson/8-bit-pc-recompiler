# Changelog

One section per release, newest first. The section `## v<version>` becomes the text of the GitHub
Release for the tag `v<version>` (`.github/workflows/release.yml`); a release branch is checked for it
(`.github/workflows/check.yml`).

## v0.9.4

A small update for Wonder Boy III - The Dragon's Trap: change your form whenever you like, and start the game with any of your passwords right from the menu. The launcher, all other games and our four ROM
patches are the same as in v0.9.3.

- New page FORMS in the F1 menu, with two cheats, both off by default:
  - ALL FORMS: the hidden rooms that change your form offer all six, also Hu-Man and those you do not have yet.
  - CHANGE ANYWHERE: X / Y on the gamepad (keys C / V) change your form wherever you are, also in mid-air and in fights. Without ALL FORMS you get the forms you have so far. Where the bigger body has no room, like in
    Mouse-Man's tunnels, you hear the game's "no" and stay as you are.
- PASSWORDS: pick a password on the page, press A twice, and two seconds later the game goes on with it, without typing. (The page is there with PASSWORD MEMORY on, page HELPERS.)
- PASSWORDS and CONTINUE also offer the game's own secret password, WE5T 0NE: Hu-Man with 8 hearts and everything there is, before the last dragon.
- Fixed: with GOLD at X11 or more, a single digit could stay in the line at the top after you picked up 1000 gold or more at once.

### Upgrading to v0.9.4

Unzip over your old folder; ROMs, saves and settings stay. Then press R (pad Y) on Wonder Boy III in the launcher to build it again.

## v0.9.3

A small update for Sonic the Hedgehog 2 and Sonic Chaos. The launcher, all other games and our four ROM patches are the same as in v0.9.2, so there is no need to update if you do not play these two.

- Sonic the Hedgehog 2 (both versions) and Sonic Chaos: about 400 small routines in each game, which control what Sonic, the enemies and the things in a level do, were not translated and ran in the built-in
  interpreter instead. Now they are translated like the rest. The games play the same as before.
- The files `dispatch_misses.log` and `dispatch_manifest.txt` no longer appear next to these games. You can delete old ones.

### Upgrading to v0.9.3

Unzip over your old folder; ROMs, saves and settings stay. Then press R (pad Y) on the Sonic games in the launcher to build them again.

## v0.9.2

New cheats for the three Wonder Boy games, and a map of Wonder Boy III that goes on to the end of the game and shows every secret room. Your saves, maps and settings from earlier versions
keep working.

### Wonder Boy III - The Dragon's Trap

- Fixed: after the first dragon the map stopped drawing and no longer showed where you are. Now it goes on through the falling castle, and through the chambers of all six dragons.
  Rooms you have already been to appear on your map by themselves.
- MAP: the rooms behind doors (treasure chests, hidden shops, the places where you change your form, the dragons) are on the map, each in a frame of its own. The door and its room carry the same number. They count for
  EXPLORED, so 100 % now also means that no secret room is missing; your percentage may be a little lower than before.
- MAP REVEAL (page DISPLAY), WHOLE MAP: what you have not seen yet is dark, and doors you have not been through are yellow. So you can see at a glance what you missed.
- Fixed: a few places were hidden under others, like the last houses of the village and parts of the pyramid.
- Side panel (F2): AP, DP and CP (attack, defense and charm points), as on the game's status screen. They follow at once when you equip something, change your form or find a charm stone.
- Three new cheats, all off by default:
  - NO WATER SLOWDOWN: you walk and jump in water and lava as fast as on land.
  - INFINITE JUMPS: jump again in mid-air, as often as you like.
  - INFINITE KEYS: locked doors open without a key, and a key is not used up. (A few red doors want 99 charm stones instead of a key; those stay shut.)
- FREE SHOPS: shops now also sell you what you have too few charm points for.
- Fixed: on the map a shop, hospital or church already counted as visited when you only walked past its door. What was marked that way before stays marked.

### Wonder Boy in Monster Land

- Two new cheats, off by default:
  - INFINITE JUMPS: jump again in mid-air, as often as you like. A ceiling or the top of the picture stops you.
  - INFINITE KEYS: the gate at the end of a round opens without its key, so you can leave out the boss who has it.
- Fixed: on the map the gates of two towns never got their name after you had gone through.

### Wonder Boy in Monster World

- Two new cheats, off by default:
  - INFINITE JUMPS: jump again in mid-air, as often as you like, up to the top of the picture.
  - NO WATER SLOWDOWN: you swim, dive and rise in the water as fast as your boots carry you on land, and you stop when you let go.

### Upgrading to v0.9.2

Unzip over your old folder; ROMs, saves and settings stay. Then press R (pad Y) on the three Wonder Boy games in the launcher to build them again with these changes. The other games and
our four ROM patches are the same as in v0.9.1.

## v0.9.1

Better maps in all games, every game as a program of its own with its own icon, and our four ROM patches as small downloads. Your saves, maps and
settings from earlier versions keep working.

The five games that came with v0.9.0 are still young: nobody has played them from start to end yet. If something looks odd, please open an issue on
GitHub.

### Maps

- All games, EXPLORED: 100 % now means that you missed nothing, and it can be reached everywhere by playing.
  - At 100 % the whole map opens by itself, also walls, rock and corners nobody can see or get to (Ultima IV, Ys, Wonder Boy in Monster World, Phantasy Star's caves). The page says MAP COMPLETE.
  - From 90 % on the page says how much is left (squares or rooms) in Ultima IV, Ys, Phantasy Star, Miracle Warriors and Golden Axe Warrior.
  - Ultima IV: solid rock and corners behind walls no longer count. Fixed: when the party moved, a few squares beside its view could be marked as seen although they were not. A map already kept with a save slot
    keeps such squares.
  - Wonder Boy in Monster World: most regions could not reach 100 %, because parts counted that are never on the screen. The rooms of the castle, the desert and the volcano stand closer together now.
  - Phantasy Star: on some floors a cave has parts that only stairs elsewhere lead to. They count now; before, the map said 100 % after the first part.
  - Miracle Warriors, Golden Axe Warrior: 100 % could be shown although something was missing.
- Ultima IV, the map of Britannia: a town, castle or dungeon you have explored completely gets a check mark, on the map and behind its name when you zoom in. Beside the map you see how
  many are complete, like TOWNS 2 OF 12. Move the cursor to a place and the title says how much of it is explored. A place with several floors is complete when all of them are.
- Phantasy Star (all versions), the dungeon map of the F1 menu, the side panel and the save slot preview: a cave now looks on the map like the cave you walk through.
  - Bricks and floor have the colors of that cave, and doors, stairs and treasure chests are small copies of the game's own pictures, made from your ROM while you play.
  - Everything has a sign of its own, so no color has to be told apart: a padlock or a lion's head on doors, an arrow up or down on stairs, an "E" on ways out, a yellow X on a pit,
    open and closed chests, and only the outlines of the bricks for a secret wall.
  - Whoever you met in a cave is shown there with their head, people and monsters. Before you meet them there is only a "!". A check mark means it is done.
  - The map is about twice as big in the menu, and EXPLORED can reach 100 %: it counts the cells one can walk to, not the walls.
  - The preview of a save slot shows the name of the cave instead of a number.
  - The look follows the maps Will Mallia made for SMS Power! (<https://www.smspower.org/Maps/PhantasyStar-SMS>); nothing of them is copied.

### Export: a game as a program of its own

- A game you export with E (pad Start) gets a program icon of its own, cut from its title screen on your PC; our Plus versions have a "+" in the corner. The icon also shows
  in the taskbar while you play. A picture of your own, `<title> (icon).png` in `Images\sms`, is used instead.
- Shift+E exports every game that is built, each into its own folder, ready to copy anywhere or to make a shortcut to.
- Our Plus versions get short names (`Phantasy Star Plus` instead of the ROM's whole name). If you already played in an exported folder of a Plus version, go on there, or copy its save files
  into the new folder and rename them like the ones there.
- Fixed: exporting a game with a long name failed when the launcher was in a folder with a long path. Now the game gets a short name there (`Miracle Warriors`).

### Our ROM patches

- The release page on GitHub now also has each of our four ROM patches as a small zip of its own, with its readme, for playing in another emulator or on a console. The launcher does
  not need them.
- Phantasy Star Plus: MAP and MINI MAP show a cave in its own colors, with walls of bricks.
  - New signs, so no color has to be told apart: a padlock on a locked door, a gem on a magic door, an X on a pit, and only the outlines of the bricks for a secret wall.
  - MINI MAP also works in the Credits Dungeon when you go there with TELEPORT (not in the ending itself).
- All four (Phantasy Star Plus, Golvellius Plus, Miracle Warriors Plus, Golden Axe Warrior Plus): the last page of OPTIONS, OTHER, shows the VERSION of the patch. To make room,
  FULL WORDS of Phantasy Star Plus moved from there to the page FIXES. Saves and settings stay as they are.
- The readme of each ROM patch (`ROMs\sms\Patches\`) now also says how to apply it, and has the checksums of the ROM, the history of the patch and full credits, and says that the patches were made with the help of AI.
- Fixed (Phantasy Star Plus): on the page SOUND TEST the cursor could not go back to `<PAGE>`.

### Small things

- Ultima IV, the page SPELLS: Up and Down now say that they take the party to a random spot. That can also be a part of a dungeon no way leads to.
- Fixed (Golvellius): the text of MAP FIXES in the F1 menu named screen H5; our map calls that screen H4.
- Launcher: Golden Axe Warrior shows its real title screen, and the Phantasy Star retranslations show theirs in the right colors. Pictures already taken stay: to get the new ones, delete the
  `(title).png` files of these games in `Images\sms`.

### Upgrading from an earlier version

Unzip over your old folder; ROMs, saves and settings stay. The Plus games are built again by themselves the next time you play them, because their ROM
patches are new. Press R (pad Y) on your other games to build them again with these changes.

## v0.9.0

Five new games: Ultima IV, Wonder Boy III, Ys, Wonder Boy in Monster Land and Wonder Boy in Monster World. Each has a map that fills in while you
play, a side panel and the options you know from the other games. Your saves and settings from earlier versions keep working.

The new games were tested by program: their rooms, shops, fights and endings, with every picture compared to an emulation of the console. Nobody has
played them from start to end yet. If something looks odd, please open an issue on GitHub.

- New game: **Ultima IV - Quest of the Avatar** (the European / Brazilian version). The F1 menu has:
  - MAP: Britannia, every town and castle and every dungeon floor, drawn with the game's own pictures. It shows what your
    party has seen; A zooms, X / Y show the other maps. Places you know carry their names, and once you own a sextant you
    can read the coordinates of any spot.
  - SIDE PANEL (F2 / R1, off at first): the party with experience and what the next level needs, supplies, the map around you and
    Britannia. While you choose a save slot it shows what is in it.
  - NOTEBOOK: everybody you have met and everything they have told you, by place and by topic.
  - SPELLS: all 26 spells with what they do, where they work, their magic points, the recipe and how many you can mix with the reagents
    you carry. Two recipes are a secret of the game's printed book; the page shows them once somebody has told you.
  - MOONGATES: where a gate opens and where it leads for every phase of the two moons, and which one is open now.
  - VIRTUES, a page you switch on first (DISPLAY, VIRTUES PAGE), because the game keeps it secret: your progress in the eight
    virtues and what raises each.
  - MULTIPLIERS (experience, gold, damage, how often battles come), WALK SPEED X2 / X4 and CHEATS (infinite life, infinite magic,
    free shops), as in the other games. Everything is off until you switch it on.
  - AUTO BATTLE (page HELPERS): PAUSE in a battle lets your party fight by itself, button 1 or 2 takes over. FIGHT ALL attacks
    everything; SPARE HARMLESS fights evil creatures but walks away from the others, as a future Avatar should. It stops when
    somebody is badly hurt.
  - SOUND CHIP: FM plays the second version of the music that is hidden in this game for a sound unit that was only
    sold in Japan. MUSIC and SOUND EFFECTS have their own volume.
  - SOUND TEST opens the game's own hidden sound test (from the title screen).
  - The map, the notebook and the recipes you have learned are kept with each save slot.
- New game: **Wonder Boy III - The Dragon's Trap** (the American / European version). The F1 menu has:
  - MAP: the whole world in one picture, put together from the game's 166 rooms: the village, the forest, the beach, the sea, the desert, the lava, and the
    pyramid, the ship and the castles of the dragons from the inside. It shows what you have seen; A zooms, X / Y show the other areas. Every password keeps its
    own map, so CONTINUE brings it back.
  - SIDE PANEL (F2 / R1, off at first): your form, hearts, gold, what you wear, your special weapons and the map around you.
  - PASSWORD MEMORY (page HELPERS): the passwords the church gives you are kept, the last ten. A page shows the password of this very moment, and
    CONTINUE on the title screen has your last one filled in already; X / Y show the older ones. The original has no other way to save.
  - MULTIPLIERS: gold, damage you do and damage you take.
  - CHEATS: infinite life, infinite weapons (and medicine), free shops, and KEEP WEAPONS (Game Over takes your special weapons away).
  - SOUND CHIP: FM plays the second version of the music that the game only used on Japanese consoles. MUSIC and SOUND EFFECTS have their
    own volume.
  - TITLE SCREEN (page DISPLAY): the game has two names in it. MONSTER WORLD II shows the one Japanese players saw.
- New game: **Ys - The Vanished Omens** (the American / European version). The F1 menu has:
  - MAP: every place from Minea to the top of the tower, drawn with the game's own pictures. It shows what you have seen; A zooms, X / Y show the
    other maps. Shops and houses you have found carry their names. In the palace, the mine and the tower every door you have used gets a number,
    the same one at both ends; `51>` is a mirror that leads one way, and `>51` is where you come out. Put the cursor on a door to read where it
    leads. Each save slot keeps its own map.
  - SIDE PANEL (F2 / R1, off at first): your values, what you wear, the map around you and the whole map. While you choose a save slot it shows what is
    in it.
  - MULTIPLIERS: experience, gold, damage you do and damage you take.
  - CHEATS: infinite life, infinite items (potion, wing, mirror), HEAL ANYWHERE (standing still brings your life back in caves and towers, too) and
    free shops.
  - FIXES, BUG FIXES: the original has a bad bug in the village market. If you pick the mirror a few times although you own it and then leave, the
    game falls back to the title screen and everything since your last save is lost. Here it cannot happen: this fix is on from the start, the only
    option that is. OFF brings the original's behavior back.
  - MUSIC and SOUND EFFECTS have their own volume. (This version of the game has no FM music.)
- New game: **Wonder Boy in Monster Land** (the American / European version). The F1 menu has:
  - MAP: every round in one picture, drawn with the game's own pictures. It shows what you have seen: shops and taverns you went into carry their names, and
    every way out says to which part it leads, also in the castle of round 12, a maze of 28 rooms that look alike. MAP REVEAL (page DISPLAY) shows everything,
    even the hidden gold. The map stays when you start a new game.
  - SIDE PANEL (F2 / R1, off at first): your hearts, gold, how many seconds are left in the hourglass, what you wear, your magic and the map around you.
  - CONTINUE (page HELPERS): the original has no saves, no passwords and no continue; Game Over means the title screen. With this option on, what you
    have is kept each time a part of a round begins. After Game Over you start again there with full hearts, the title screen offers "2 CONTINUE", and the
    page CONTINUE lists every round you have reached and lets you start any of them.
  - MULTIPLIERS: gold, damage you do and damage you take.
  - CHEATS: infinite life, infinite time (the hourglass stands still), infinite magic, infinite items (gauntlet, helmet, wing boots, potion) and free
    shops.
  - LANGUAGE (page DISPLAY): the game has all its Japanese texts in it, too. JAPANESE shows them, with the title Japanese players saw.
  - SOUND CHIP: FM plays the second version of the music for the FM sound unit. MUSIC and SOUND EFFECTS have their own volume.
- New game: **Wonder Boy in Monster World** (the European version). The F1 menu has:
  - MAP: the whole world in nine pictures, from ALSEDO to the Nightmare Castle, put together from the game's rooms: the pyramid stands there as one building with
    all its passages, and the way up the castle as one climb. It shows what you have seen; A zooms, X / Y show the other regions. Doors you went through say
    where they lead, chests you saw and have not opened are marked. MAP REVEAL (page DISPLAY) shows everything, even what is in the chests. The map stays when you
    start a new game or use another password.
  - SIDE PANEL (F2 / R1, off at first): your hearts, gold, what you wear, your magic and things, the room around you and the map of the region.
  - PASSWORD MEMORY (page HELPERS): the original saves with passwords of 45 letters. With this option on, the last eight that the inns give you are kept.
    The title screen's PASSWORD has the newest one filled in already: one more press and you go on. The page PASSWORDS lists them with village, gold, hearts
    and equipment, and lets you go on from an older one.
  - MULTIPLIERS: gold, damage you do and damage you take.
  - CHEATS: infinite life, infinite magic, infinite items (potion and elixir) and free shops.
  - MUSIC and SOUND EFFECTS have their own volume. (This game has no FM music.)
- All games: interrupts now come at exactly the same moment as on the console, and the counter from which many games take their random numbers runs
  exactly as there, too. Golvellius' frame counters were one step off before; you will not notice it, but our tests can now compare every byte of
  every picture.

## v0.8.0

Two new helpers in the Plus games, both off until you switch them on: a small map in Phantasy Star's dungeons, and
battles that fight by themselves in Miracle Warriors. Your saves and settings from earlier versions keep working.

- Phantasy Star Plus: MINI MAP (on the TRAVEL page, off by default), a small map in the upper right corner of the dungeon
  view, also while you walk: the 7 x 7 squares around the party with MAP's symbols, as far as you have seen the floor. NORTH
  keeps north up; AHEAD turns the map, so the way you look is always up. It goes away while a menu, a message, a person or
  an enemy is on the screen. Like MAP it needs 32 KB of cartridge RAM (emulators and flash carts have it).
- Miracle Warriors and Miracle Warriors Plus: AUTO BATTLE (on the HELPERS page, off by default). PAUSE (START on a
  controller, Enter on the keyboard) in a battle makes the party fight by itself; button 1 or 2 takes over again. EVEN
  lets the lowest level attack that can win the fight safely, so everybody levels up; BEST lets the strongest attack.
  Nobody attacks who could die from the enemy's next hit. White monks, travellers and merchants are talked to instead of
  killed, which would cost character points. Before another enemy that costs points, or when the next hit could kill
  somebody, it stops with a message, and PAUSE again goes on.
- The readme files of the Phantasy Star, Golvellius and Golden Axe Warrior patches describe today's option pages (they still had
  the pages from before v0.7.0).

## v0.7.1

Faster to build, smaller and lighter while you play; no new features. Every game plays as before.

- Building a game is about four times faster on a PC with several processor cores: the recompiled program is now
  split into 16 files that are compiled at the same time. On our test PC (8 cores) the launcher builds Phantasy
  Star in about 14 seconds instead of a minute, and Golvellius in about 25 seconds instead of 4 minutes.
- Golvellius and Golvellius Plus programs are about 8 MB smaller: a table of map data was being turned into program
  code that never ran. The games play exactly as before.
- Phantasy Star Plus builds faster (about 23 instead of 45 seconds on our test PC) and its program is about 1 MB
  smaller: 2.5 MB of program code that the game never runs (text read as code) is left out. Golvellius and
  Golvellius Plus lose about 0.9 MB of such code (data the game hands to its routines), the other Phantasy Star
  builds a smaller piece. The games play exactly as before.
- Every game uses less processor time while you play (about 12 instead of 19 % of one core on our test PC) and
  reads the controller right before each frame, so it reacts up to one frame sooner.
- Miracle Warriors: the F1 menu's ENCOUNTERS option shows "100% (ORIGINAL)" and "0% (NONE)" again (the percent
  sign was missing).
- The option files (`ps_qol.ini`, `gv_qol.ini`, `mw_qol.ini`, `gaw_qol.ini`) now list the options in the order of the
  F1 menu; your settings are kept. A value that is not a number is ignored (it used to count as 0 in Phantasy Star
  and Golvellius). Behind it: the four games share one piece of code for their options.

### For building from the source

- The build, check and play scripts in each game folder now call one shared script, `Tools/game.ps1`. `check.ps1`
  now works in Windows PowerShell 5.1 (it stopped at the game's first message) and also shows stack errors and
  crashes; `build.ps1` stops when the recompiler reports an error (in PowerShell 7 it went on and built the previous
  code); the scripts no longer leave the terminal in the game folder, nor with SMS_NO_SAVE set (a `play.ps1` after a
  `check.ps1` in the same terminal did not save).
- The test tools we used are now in `Tools/`: smoke runs, every game old vs new, the F1 options old vs new, the
  Phantasy Star Plus MAP tests (the list is in `Docs/notes/testing.md` "Test tools").
- The Phantasy Star Plus source is split into 14 parts by feature (`Patches/sms/PhantasyStar/src/`); the patch it
  builds is byte for byte the same.

## v0.7.0

Options inside the games themselves: Phantasy Star, Miracle Warriors and Golden Axe Warrior each get a Plus
version (our own patch), and Golvellius Plus grows a lot. The patched games also work in emulators and on flash
carts; the patch files are in `ROMs\sms\Patches\`.

### In all four Plus games

- The title screen has OPTIONS, the settings for a new game, with GAME = NORMAL or PLUS. NORMAL (the default) is
  the game as released; PLUS turns on our features. The title also reads (C) PLUS 2026.
- The same option pages in every game (a page with nothing on it is left out): MULTIPLIERS (amounts and rates), TRAVEL
  (getting around), HELPERS (they change or automate something), CHEATS (they add or remove something), FIXES (bug
  fixes), SOUND TEST (the title screen of all four) and OTHER, whose last row is SET DEFAULTS. Every option starts as the
  original game. The F1 menu of the other builds groups its options the same way.
- With PLUS you can change them while you play, from the menu PAUSE (START on a controller) opens.
- Every saved game keeps its own settings. Saves from the original game load and take the title screen's.
- SET DEFAULTS (a row on the pages, or PAUSE while in them) puts every option back to the original game's.

### Phantasy Star Plus (new)

For "Phantasy Star (USA, Europe) (Rev A)".

- Multipliers for experience, money and damage; walk speed; fewer, more or no battles; RUN AWAY always.
- TELEPORT: a FLY entry in the player menu takes you to towns, caves and dungeons, without spell or item.
- Infinite life and magic, free shops, auto battle, diagonal walking, the hovercraft on land, locked doors that
  open with the key you carry, and fixes for two places where the original game can get stuck.
- PAUSE opens MAP, STATS (level, HP, MP and EXP to the next level for each character) and OPTIONS.
- MAP: the planets you have seen (the parts you have walked through), the towns you have visited and the dungeon
  floors you have explored, with stairs, exits, doors, chests, events, pits and fake walls, and a blinking mark where
  you stand; left / right goes from place to place (each planet with its towns and dungeons), up / down from floor to
  floor in a dungeon (or from planet to planet), each page in a frame. Towns are shown at half size with the game's
  own pixels; button 2 shows a planet or a town at the game's own size (the arrows glide it, the frame comes back
  when it stands still, a blinking disc fills the square you stand on) and a floor with symbols twice as big; going
  to another page or view, the frame (and the new name) is shown while it is made, then the finished page at once.
  The console makes these pictures from your ROM (a planet takes about 3 seconds the first time, under 2 later; a
  town about 1, then under half a second), and the music plays on evenly meanwhile. Each saved game keeps its own
  map. It needs 32 KB of cartridge RAM (emulators and flash carts have that; the original cartridge's 8 KB do not).
- Items can be sorted by type or name.
- FONT: two other fonts, one of them also in capitals and small letters, in the text, the menus and the windows,
  and in START, CONTINUE and OPTIONS on the title screen.
  FULL WORDS: item, enemy, spell, command and status words spelled out, in wider windows.
- A character gets every level earned in a battle at once.
- BUG FIXES also moves a misplaced period: "Odin." reads "Odin".
- SOUND = PSG or FM (the OTHER page of OPTIONS, also on the title screen; kept apart from the saves). FM is the
  Japanese FM sound unit's music. It needs a ROM that has the Japanese sound driver (Phantasy Star Japan, Japan
  Rev 1, SEGA AGES English or Japanese, Korea) beside your Rev A ROM: the launcher then makes the Plus ROM with
  FM, also later, when you add such a ROM (the game is built again). The row is not there without it.
  For people who use an emulator or a cartridge there is a small window tool (`Tools\Phantasy Star Plus ROM
  maker`, Python 3) that makes the same ROM.
- MAP REVEAL (CHEATS page of OPTIONS): ALL shows every dungeon floor, planet and town whole in MAP, also those you
  have not visited; SEEN (the default) shows what you explored.
- ADD ITEM (CHEATS page of OPTIONS, in the game): a list of all 64 items by kind (weapons, armor, shields, vehicles,
  items, quest items); button 2 puts the item in your inventory, one per press, while there is room.
- SOUND TEST (a page of OPTIONS on the title screen): pick any of the 20 songs or 53 sound effects and play it
  with button 2, with the PSG or the FM sound. STOP silences it.

### Golvellius Plus

- PAUSE on the overworld opens a menu: STATS, SAVE, MAP and OPTIONS.
- MAP: press button 1 once more on a screen's page to see that screen at full size.
- New options: infinite life, no knockback in dungeons, free shops, Dina's payout, walk speed X4, and money from
  X0.5 to X100.
- OVERWORLD MUSIC (OTHER page): the game's own pick, or any of the five songs your sword and shield have unlocked. A newly
  unlocked song replaces the current music so you hear it.
- SOUND TEST (a page of OPTIONS on the title screen): play any of the 32 songs or 26 sound effects with button 1; STOP
  silences it, and the title music comes back when you leave.
- Before you play on: set GAME to PLUS and choose your options again on the title screen. Your saves load.

### Miracle Warriors Plus (new)

For "Miracle Warriors - Seal of the Dark Lord".

- PAUSE on the map, in a town or in a cavern opens STATS (level, HP and EXP to the next level for each
  character) and OPTIONS. On the title screen PAUSE opens OPTIONS.
- Multipliers for experience, guilders, fangs, character points and damage; walk speed; fewer, more or no
  battles; RUN AWAY always; infinite life; free shops and fangs.
- SOUND TEST (a page of OPTIONS on the title screen): play any of the 8 songs or 31 sound effects with button 2;
  STOP silences it.

### Golden Axe Warrior Plus (new)

For "Golden Axe Warrior".

- Multipliers for money (horns) and damage; walk speed (X4 is about two and a half times as fast).
- Infinite life and magic, no knockback, free shops, keep your money when you die, a wider sword swing, and
  CRYSTAL RETURN (back to the labyrinth's first room when you take its crystal).
- AUTO TORCH (the torch lights a dark labyrinth room by itself when you carry it) and RUST FREE (the armor never
  rusts, so no Magic Oil is needed).
- TELEPORT: a new entry in the pause box takes you to towns and to the labyrinths' entrances, the ones you
  have visited or all of them.
- MAP in the game: the rooms you have been in, the world by terrain and each labyrinth with its doors, kept with
  your saved game.
- PAUSE shows MAP, TELEPORT and OPTIONS in the box.
- SOUND TEST (a page of OPTIONS on the title screen): play any of the 15 songs or 31 sound effects with button 2;
  STOP silences it, and the title music comes back when you leave.

### Phantasy Star (every build, PC options)

- A character gets every level earned in a battle, each with its own message, so with an EXP multiplier the
  church no longer shows a wrong, huge number. A character whose EXP has reached 65535 still levels up.
- DAMAGE DEALT and DAMAGE RECEIVED now have the steps X0, X1, X2, X4 and X8. If you had set one of them, check
  it again on the MULTIPLIERS page.
- AUTO UNLOCK DOORS (off by default): a button facing a locked door opens it with the key you carry.
- ADD ITEM on the ITEMS page of the F1 menu: pick any of the 64 items by kind (weapons, armor, shields, vehicles,
  items, quest items) and add it to your inventory while there is room; it takes effect when you walk again.

### Launcher

- Export: press E (pad Start) on a game to get a folder with that game as a single program, beside your ROM,
  saves and options. It runs without the launcher and can be moved anywhere.
- Game programs no longer need `SDL2.dll` beside them.
- R (pad Y) on a game whose patched ROM is not made yet (or lacks the FM sound) now makes the ROM and then builds
  the game; before, it only made the ROM.
- The scroll arrows of the game list sit at the panel's right edge, clear of the game count.

### Upgrading

Unzip over your old folder; ROMs, saves and settings stay. Play Golvellius Plus and the launcher makes its new
patched ROM and builds it again. Press R (pad Y) on your other games to rebuild them with these changes.

The bundled C compiler moved to MSYS2's UCRT64 (MSYS2 retired MINGW64): the old `Engine\Compiler\mingw64` folder
is no longer used and can be deleted after unzipping.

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
