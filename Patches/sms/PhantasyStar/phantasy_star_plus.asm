; Phantasy Star Plus - our own ROM patch for Phantasy Star (USA, Europe) (Rev A)
; (512 KB, CRC32 00BEF1D7). Built by Tools/sms/ps_build_patch.py with WLA-DX (External/wla-dx):
; the user's ROM, padded to 1 MB with $FF, is the background image; this file only says what
; changes. No ROM content is stored here. ROM facts: RESEARCH.md.
;
; Stage 1: the ROM grows to 1 MB (banks 32-63 = new space), bank 32 starts with an ID block, and
;   the name-entry screen's loader moves from bank 1 to bank 32, which frees room in the two
;   fixed banks for the stubs of the next stages. The game plays exactly as before.
; Stage 2: a sixth player-menu entry OPTN opens the OPTIONS window: EXPERIENCE, MESETA, FREE SHOPS,
;   BATTLES, DAMAGE OUT, DAMAGE IN. The settings are kept in the save block, so each save slot has
;   its own; 0 = the original game in every field, so a New Game and an original save start with
;   everything as in the original.
; Stage 3: a second OPTIONS page (the cursor runs over from one page to the other) and WALK SPEED,
;   RUN AWAY, BUG FIXES (the Air Castle and the ship soft locks); EXPERIENCE and MESETA up to X100.
; Stage 4: the four pages and value lists all our games share (Docs/notes/options-spec.md): a title
;   in the top frame, a PAGE row (Left / Right turns the page), X0.5 and X6, MESETA is now MONEY.
;
; Stage 5 (first part): INFINITE LIFE, INFINITE MAGIC, DIAGONAL WALKING, HOVERCRAFT ON LAND; a
;   wider window for the longer names.
;
; Font and words: FONT on the EXTRAS page (DEFAULT / PRISTINE / POLARIS = Pristine Bold and Polaris by DamienG,
;   https://damieng.com/zx-origins (PRISTINE), capitals and digits; built only when the font file is there), and the
;   player menu in full words (STATS MAGIC ITEMS SEARCH SAVE OPTIONS).
;
; AUTO UNLOCK DOORS (EXTRAS page): a button facing a locked door opens it with the key in the inventory,
;   without the item menu (DUNGNKEY / MIRCLKEY: dungeon doors; MIRCLKEY: magic doors too).
;
; TELEPORT (TRAVEL page: OFF / VISITED / ALL): a seventh player-menu entry FLY opens a list of the towns,
;   caves and dungeons by planet; the jump takes the game's own Fly path (LABEL_787B). The places a save
;   has been to are kept as bits in the save block (marked whether the option is on or not).
;
; Level-up (always on): a character gets every level the EXP reaches after a battle, not one, each with
;   its own "level up" text, and an EXP that stops at 65535 still has its level check.
;
; Memory: banks 0 and 1 are always in slots 0 / 1 ($0000-$7FFF), slot 2 ($8000-$BFFF) is switched
; by the game (register $FFFF, readable in the RAM mirror) and also shows the battery RAM when
; $FFFC bit 3 is set. Our code lives in the new banks (slot 2): code there must never switch slot 2
; or map the battery RAM itself; that goes through stubs in the freed room of bank 1. Every bank
; switch uses a constant and every jump has a fixed target, so the PC recompiler can follow it.
;
; Freed room (the build tool moves what was there to bank 32, see moved.inc):
;   $4034-$40C4  GameMode_LoadNameInput + its sprite data (145 bytes)
;   $4166-$42AB  the name screen's layout code, palettes and tile map (326 bytes)

.MEMORYMAP
DEFAULTSLOT 2
SLOT 0 $0000 $4000
SLOT 1 $4000 $4000
SLOT 2 $8000 $4000
.ENDME

.ROMBANKSIZE $4000
.ROMBANKS 64
.EMPTYFILL $FF

.BACKGROUND "background.sms"       ; written by ps_build_patch.py into the build folder
.UNBACKGROUND $80000 $FFFFF        ; banks 32-63: free for our sections
.UNBACKGROUND $04034 $040C4        ; bank 1: GameMode_LoadNameInput (moved)
.UNBACKGROUND $04166 $042AB        ; bank 1: the name screen layout (moved)
.UNBACKGROUND $040CA $04116        ; bank 1: the name screen's cursor sprites (moved: three entry stubs stay, at
.UNBACKGROUND $0411C $0414E        ; $40C5, $4117 and $414F; the rest is room for our stubs)
.UNBACKGROUND $04157 $04165

; Header: the original values (export SMS, size code $0 = 256 KB, which is what Rev A declares:
; the BIOS only checks that range, so the new banks do not change the size code). WLA writes the
; new checksum.
.SMSHEADER
    PRODUCTCODE $00, $95, $0
    VERSION $3
    REGIONCODE 4
    RESERVEDSPACE $FF, $FF
    ROMSIZE $0
    CHECKSUMSIZE 256*1024
.ENDSMS

; --- the game's routines and RAM (Rev A addresses, names from ps1disasm-master) ------------------
.DEFINE GameModeLoadNameEntry $00DE   ; GameModeTbl entry $10 (LoadNameInput)
.DEFINE FadeInScreen          $02FD   ; clears the sprites and fades in; LoadNameInput ended here
.DEFINE WaitForVInt           $0052   ; A = VInt mode; returns after the next frame
.DEFINE PlayerMenu_Stats      $1CA1
.DEFINE PlayerMenu_Save       $1CDF
.DEFINE PlayerMenu_Magic      $1D4D
.DEFINE PlayerMenu_Item       $2168
.DEFINE PlayerMenu_Search     $2839
.DEFINE ItemActionTbl         $21FB   ; USE, EQUIP, DROP
.DEFINE DrawFromBank27        $3A57   ; LABEL_3A57: as CopyToVramAnimated, the source in bank 27
.DEFINE DrawFromBank27Now     $3A83   ; LABEL_3A83: the same without the frame waits
.DEFINE GetPtrAndJump         $00E6
.DEFINE CloseItemList         $3656
.DEFINE CheckOptionSelect     $2D51
.DEFINE OptionSelectLoop      $2D60   ; ... after it has put the cursor on the first entry
.DEFINE CursorPos             $C269
.DEFINE CursorShown           $C268
.DEFINE CursorEntry           $C26B   ; word: now, before
.DEFINE CursorCount           $C26D
.DEFINE ListTop               $C299   ; the first inventory slot of the page shown
.DEFINE PickedSlot            $C29B   ; word: where the chosen item is
.DEFINE CurrentItem           $C2C4
.DEFINE Paused                $C212   ; the game's flag: the PAUSE interrupt flips it
.DEFINE PlayerMenu            $1BE1
.DEFINE DrawPartyBoxes        $2ED9
.DEFINE CopyToVramAnimated    $3A68   ; LABEL_3A68: HL = source, DE = VRAM, B rows of C bytes, one frame per row
.DEFINE CopyFromVram          $3AA6   ; LABEL_3AA6: DE = VRAM, HL = RAM buffer, B rows of C bytes
.DEFINE UpdateRNGSeed         $05B1   ; A = a random byte
.DEFINE BattleSetup           $5FFE   ; LABEL_5FFE: the enemies of encounter $C2E6, the rewards
.DEFINE RetreatBlocked        $687A   ; NZ = no open cell behind / beside the party (dungeon battles)
.DEFINE Ctrl_1_pressed        $C205
.DEFINE MoveCounter           $C265   ; frames left of the step on the map (counts down from 15 / 7)
.DEFINE InteractionType       $C29E   ; 0 = a random battle (also the picture of a map's menu: 1-$1F)
.DEFINE CurrentBattle_EXPReward $C2D0
.DEFINE BattleMeseta          $C2DD   ; meseta of the battle (and of treasure chests)
.DEFINE BattleChestItem       $C2DF   ; the item in the battle's chest
.DEFINE DungeonEncounterRate  $C2E3   ; x / 256 per step
.DEFINE BattleEnemy           $C2E6   ; the encounter ($48 = Lassic)
.DEFINE RunChance             $C2E7   ; x / 256 (0 = the five bosses: never)
.DEFINE MapNumber             $C309   ; $17 = the Air Castle
.DEFINE DungeonNumber         $C30D   ; $35-$39 = the Air Castle's floors
.DEFINE VehicleType           $C30E
.DEFINE CellAhead             $6BCA   ; B = 1: A = the type of the dungeon cell in front (bank 0 / 1 only)
.DEFINE ITEM_DUNGEONKEY       $2D
.DEFINE ITEM_MIRACLEKEY       $3E
.DEFINE LastChurch            $C317   ; where Fly / a TranCarpet take the party (4 = Paseo)
.DEFINE Alis                  $C400   ; character records, $10 bytes: +0 bit 0 alive, +2 MP,
.DEFINE Myau                  $C410   ; +$0F map spells known
.DEFINE Odin                  $C420
.DEFINE Noah                  $C430
.DEFINE Inventory             $C4C0
.DEFINE InventoryCount        $C4E2
.DEFINE ShipProgress          $C504   ; 7 = the Luveno is finished
.DEFINE LassicBeaten          $C516
.DEFINE ITEM_TRANCARPET       $29
.DEFINE MAX_LEVEL             30
.DEFINE LevelUpText           $1792   ; CalculateExp: the sound, the "level up" text, inc (iy+5)
.DEFINE LevelSpellCheck       $17A5   ; ... then the spell text if the row has more spells, and ret
.DEFINE PetrifyBlocked        $1305   ; the enemy's turn when the Mirror Shield stops a petrification
.DEFINE PetrifyDoes           $1528   ; the petrification itself
.DEFINE ChestTrap             $2950   ; the trap of a chest: an arrow (one) or a blast (all)
.DEFINE PassTest              $74E4   ; can the party move? A = 2 up, 4 down, 6 left, 8 right; NZ = no
.DEFINE RoverSearch           $7656   ; board a land vehicle: find land next to the party; Z = done
.DEFINE WaterSearch           $76C1   ; board the hovercraft: find water next to the party; Z = done
.DEFINE TileAttr              $7764   ; A = probe point -> the tile's attribute (bank 3 into slot 2)
.DEFINE Ctrl_1_held           $C204
.DEFINE LandOnRecord          $787B   ; LABEL_787B: the party on the map at (HL) = map, y, x; pops a level
.DEFINE MapFrame              $576A   ; LABEL_576A, called by GameMode_Map each frame
.DEFINE DungeonSetup          $6DE2   ; LABEL_6DE2, called by GameMode_LoadDungeon
.DEFINE OptionTotal           $C26E   ; Option_total_num
.DEFINE GameMode              $C202

; --- our settings, inside the save block ($C300-$C6FF is copied to / from the save slot) ----------
; $C4EA-$C4EF are never used by the game (RESEARCH.md: no reference in the ROM, no write in the
; 56 test scenarios). Cleared by New Game (LABEL_5E8 clears $C300-$C6FF). 0 = original everywhere.
; DAMAGE OUT / IN store 0-7 = X1, X2, X4, X6, X8, X10, X0, X0.5; EXPERIENCE and MONEY 0-10 = X1, X2,
; X4, X6, X8, X10, X25, X50, X100, X0, X0.5.
.DEFINE OptByte0 $C4EA   ; bit 0 GAME (NORMAL / PLUS), bit 1 SET DEFAULTS' row (never set), 2 MAP REVEAL, 3-5 free,
                         ; 6-7 BATTLES (NORMAL / DOUBLE / NONE / HALF)
.DEFINE OptByte1 $C4EB   ; bits 0-2 DAMAGE OUT, 3-5 DAMAGE IN, 6 FREE SHOPS, 7 AUTO BATTLE
.DEFINE OptByte2 $C4EC   ; bits 0-1 WALK SPEED (X1 / X2 / X4), 2 RUN AWAY, 3 BUG FIXES,
                         ; 4 INFINITE LIFE, 5 INFINITE MAGIC, 6 DIAGONAL WALKING, 7 HOVERCRAFT
.DEFINE OptByte3 $C4ED   ; bits 0-3 EXPERIENCE, 4-7 MONEY
.DEFINE OptByte4 $C4EE   ; bits 0-1 FONT (DEFAULT / PRISTINE / POLARIS), 2 AUTO UNLOCK DOORS
.DEFINE OptByte5 $C4EF   ; bits 0-1 TELEPORT (OFF / VISITED / ALL), 2-3 SORT (items)
.DEFINE Visited  $C4F1   ; TELEPORT: a bit per place, 7 bytes ($C4F1-$C4F7). The game never uses
                         ; $C4F1-$C4FF (RESEARCH.md); it only copies them with the save block
; MAP (bank 34): two more of the bytes the game never uses, in the save block (a save keeps them)
.DEFINE MapLastPos $C4FC  ; the party's cell at the last view at rest
.DEFINE MapLast    $C4FD  ; and its floor + 1; 0 = it has just arrived (entered a dungeon, New Game, a load)
.DEFINE MapWalkKey $C4FE  ; the last planet quarter marked: planet << 4 | x, + 1 (0 = none) ...
.DEFINE MapWalkY   $C4FF  ; ... and its y
.DEFINE SndByte $C4F8   ; SOUND (global: read from the cartridge RAM again after a New Game or a load): bit 0 = FM, bit 7 =
                         ; FM can be played (the driver bank is in this ROM and a unit answers)
.DEFINE SndLast  $C4F9   ; the song that plays ($81-$94, 0 = none), for the driver switch
.DEFINE SndPrev  $C4FA   ; the one before it (command $D9 plays it again)
.DEFINE SndCmd   $C4FB   ; the last command seen in $C004
.DEFINE FM_BANK  44      ; the Japanese sound driver: copied into this bank from another ROM (Tools/ps_fm.py), $FF without
.DEFINE REVEAL_BIT $04   ; OptByte0: MAP REVEAL = ALL (MAP shows every floor, planet and town whole)
.DEFINE PLUS_BIT $01     ; OptByte0: GAME = PLUS (our menu entries, the Pause menu, every level the EXP
                         ; reaches). Clear = NORMAL: the game as released, every option off
; The start screen's settings (its OPTIONS entry) are kept in the cartridge RAM outside the save slots: the
; six option bytes and a check byte. A New Game takes them, and so does a save with every option byte 0 (an
; original save or a NORMAL one); a Plus save keeps its own. Zeros (an empty cartridge) = NORMAL.
.DEFINE TITLE_SRAM $9F00
.DEFINE TITLE_CHECK $5A  ; the check byte = $5A + the six bytes
.DEFINE SORT_MASK $0C    ; OptByte5: how the item list is shown
.DEFINE SORT_TYPE $04    ; (0 = OFF)
.DEFINE SORT_NAME $08
.DEFINE ITEM_ROWS  9     ; the item box: USE EQUIP DROP SORT
.DEFINE SORT_ROWS  7     ; the sort box: TYPE NAME OFF
.DEFINE ITEM_BYTES 14    ; both 7 tiles wide
.DEFINE ITEM_VRAM  $7800 + 8 * 64 + 23 * 2
.DEFINE TP_VISITED 1
.DEFINE TP_ALL     2
.DEFINE OPT_DOORS $04    ; OptByte4: AUTO UNLOCK DOORS = YES
.DEFINE MULT_X0    6     ; the stored values of X0 and X0.5 (DAMAGE OUT / IN)
.DEFINE MULT_HALF  7
.DEFINE REW_HALF   10    ; the stored value of X0.5 (EXPERIENCE / MONEY)
.DEFINE N_REWARD   11    ; EXPERIENCE / MONEY values
.DEFINE OPT_RUN   $04    ; OptByte2: RUN AWAY = ALWAYS
.DEFINE OPT_FIXES $08    ; OptByte2: BUG FIXES = YES
.DEFINE OPT_LIFE  $10    ; OptByte2: INFINITE LIFE = YES
.DEFINE OPT_MAGIC $20    ; OptByte2: INFINITE MAGIC = YES
.DEFINE OPT_DIAG  $40    ; OptByte2: DIAGONAL WALKING = YES
.DEFINE OPT_HOVER $80    ; OptByte2: HOVERCRAFT ON LAND = YES

; --- work RAM (RESEARCH.md "Work RAM") ------------------------------------------------------------
; $DE96-$DFFB is never used by the game: ours. $D8A4-$D927 was the player menu's own background
; buffer (ours is larger and elsewhere), so it is free while the menu is open.
.DEFINE RowBuf   $D8A4   ; one window row being built (52 bytes, $D8A4-$D8D7)
.DEFINE ListLen  $D8D8   ; TELEPORT list: how many places, then their numbers
.DEFINE ListIdx  $D8D9   ; N_PLACE bytes (room for 56, one per visited bit: $D8D9-$D910)
.DEFINE ListPages $D911  ; how many pages
.DEFINE PageAt   $D912   ; where each page starts in ListIdx (20 bytes: $D912-$D925)
.DEFINE MenuBuf  $DEB4   ; what the player menu covers: 9 x 15 tiles = 270 bytes ($DEB4-$DFC1), behind
                         ; the OPTIONS window's buffer
.DEFINE MENU_ROWS 13     ; 6 entries
.DEFINE MENU_ROWS_FLY 15 ; with FLY
.DEFINE MENU_ROWS_NORMAL 11 ; GAME = NORMAL: the game's five entries
.DEFINE MENU_W    9      ; tiles: the frame and 7 letters ("OPTIONS")
.DEFINE MENU_W_SHORT 6   ; FULL WORDS off: the game's width
.DEFINE OptRow   $DFC2   ; the window cursor's row on the page (OPT_PAGE = the PAGE row)
.DEFINE OptBlink $DFC3   ; its blink counter
.DEFINE RandomBattle $DFC4 ; 1 while a random battle is set up (EXPERIENCE / MESETA apply), else 0
.DEFINE HalfExp  $DFC5   ; X0.5: the half (0 / 1) carried to the next reward
.DEFINE HalfMeseta $DFC6
.DEFINE PageEnd  $DFC7   ; while a page is drawn: the first option after it
.DEFINE OptPage  $DFC8   ; the page shown (0 ...)
.DEFINE DiagTurn $DFC9   ; DIAGONAL WALKING: flips at every step with two directions held
.DEFINE DiagSide $DFCA   ; 1 = this step goes sideways (the pad's up / down are dropped)
.DEFINE MenuShown $DFCB  ; the height of the player menu on screen (MENU_ROWS / MENU_ROWS_FLY)
.DEFINE WarpPlace $DFCC  ; TELEPORT: the chosen place
.DEFINE WarpRec  $DFCD   ; its (map, y, x) for LABEL_787B ($DFCD-$DFCF)
.DEFINE SndTestSong $DFCC ; SOUND TEST (start screen only, where TELEPORT is not in use): the song's number, 0-19
.DEFINE SndTestEff  $DFCD ; and the effect's, 0-52
.DEFINE ViewIds  $DFD0   ; the item list as shown: a copy of the inventory, sorted when SORT is on
                         ; ($DFD0-$DFE7)
.DEFINE PauseReq $DFE8   ; 1 = the next player menu is the Pause menu
.DEFINE PauseMenu $DFE9  ; not 0: PAUSE is only noted in PauseReq. 1 = the Pause menu is open (PAUSE
                         ; closes it), 2 = a battle with AUTO BATTLE on (PAUSE starts it)
.DEFINE PauseRow $DFEA   ; its cursor
.DEFINE AutoOff  $DFEB   ; AUTO BATTLE: 0 = the party attacks by itself (PAUSE; until a button or
                         ; the next battle)
.DEFINE AutoMenu $DFEC   ; 1 = the battle menu was drawn and waits: the frame interrupt answers it
                         ; $DFF8-$DFFA: LOWERCASE (below)
.DEFINE OptRowSave $DFED ; the cursor's row while "SET DEFAULTS?" is asked
.DEFINE TitleCtx $DFF0   ; 1 while the start screen's OPTIONS window is open (its first page has GAME)
.DEFINE TitleBuf $DFF1   ; the start screen's settings as read from the cartridge RAM (7 bytes, $DFF1-$DFF7)
.DEFINE StatsBuf $D8A4   ; the STATS boxes: what rows 0-17 showed (1152 bytes, $D8A4-$DD23; the buffers of
.DEFINE StatRow  $DD30   ; windows that are not open with them), one row being built ($DD30-$DD6F)
.DEFINE CursorCell $DD70 ; and the menu's cursor tile (2 bytes)
.DEFINE STATS_ROWS 18    ; two rows of boxes, 9 high and 16 wide, over the party's boxes
.DEFINE BOX_W    16
.DEFINE BOX_H    9
.DEFINE PAUSE_ROWS 7     ; MAP, STATS, OPTIONS
.DEFINE PAUSE_ENTRIES 3
.DEFINE PAUSE_CURSOR $7882   ; the first entry's cursor cell
.DEFINE ActBuf   $D8A4   ; what the item box covers (and then the sort box): 9 x 14 bytes, $D8A4-$D921
; Borrowed while the OPTIONS window is open: the buffers of the windows the other menu entries open
; (magic $DB74, items $DC04, character choice $DDA8, and from $DE14 the party / save windows), all closed
; again by then.
.DEFINE OptBuf   $DB74   ; what the OPTIONS window covers: OPT_ROWS x 52 bytes (16 rows: $DB74-$DEB3;
                         ; they must end before MenuBuf)

; the routines in bank 32 that the fixed banks call through Stub_Far (A = one of these)
.DEFINE MENU_OPEN    0               ; LABEL_36DD: save the background, draw the window
.DEFINE MENU_REDRAW  1               ; LABEL_36EF: draw it again at once (after an entry's windows)
.DEFINE MENU_CLOSE   2               ; LABEL_36FB: put the background back
.DEFINE MENU_OPTIONS 3               ; the OPTN entry
.DEFINE FAR_RUN      4               ; RUN AWAY
.DEFINE FAR_CHEST    5               ; BUG FIXES: the Air Castle
.DEFINE FAR_SHIP     6               ; BUG FIXES: the ship
.DEFINE FAR_EXP      7               ; EXPERIENCE
.DEFINE FAR_MESETA   8               ; MESETA
.DEFINE FAR_PETRIFY  9               ; INFINITE LIFE: petrification
.DEFINE FAR_MAGIC    10              ; INFINITE MAGIC: the cost of a spell
.DEFINE FAR_TRAP     11              ; INFINITE LIFE: chest traps
.DEFINE FAR_DIAG     12              ; DIAGONAL WALKING: a step starts
.DEFINE FAR_FACE     13              ; DIAGONAL WALKING: the leader's facing
.DEFINE FAR_FONT     14              ; FONT: the text screens load their letters
.DEFINE FAR_DOOR     15              ; AUTO UNLOCK DOORS: a button in a dungeon
.DEFINE MENU_FLY     16              ; the FLY entry
.DEFINE FAR_WARP     17              ; TELEPORT: the jump, as the menu closes
.DEFINE FAR_SEEN_MAP 18              ; TELEPORT: mark the town the party is in
.DEFINE FAR_SEEN_DNG 19              ; TELEPORT: mark the dungeon the party enters
.DEFINE FAR_COUNT    20              ; TELEPORT: how many entries the player menu has
.DEFINE FAR_ITEM_BOX   21            ; SORT: the USE / EQUIP / DROP / SORT box
.DEFINE FAR_ITEM_CLOSE 22            ; SORT: put its background back
.DEFINE FAR_ITEM_OPEN  23            ; SORT: the item list opens
.DEFINE FAR_ITEM_PICK  24            ; SORT: an item is chosen in it
.DEFINE FAR_BATTLE_OPEN  25          ; full words: the battle menu ...
.DEFINE FAR_BATTLE_DRAW  26
.DEFINE FAR_BATTLE_CLOSE 27
.DEFINE FAR_SPELL_OPEN   28          ; ... and the spell lists (E = the list, B = its spells)
.DEFINE FAR_SPELL_CLOSE  29
.DEFINE FAR_DNG_BUTTON   30          ; the dungeon's button test (PAUSE opens the menu there)
.DEFINE FAR_STATS        31          ; the Pause menu's STATS (bank 32; the Pause menu itself is in bank 34)
.DEFINE FAR_PAD          32          ; AUTO BATTLE: the frame interrupt's pad read and menu cursor
.DEFINE FAR_BATTLE_BEGIN 33          ; ... and a battle starts
.DEFINE FAR_WALK_ANIM    34          ; WALK SPEED: the followers' animation (moved here: room in bank 1)
.DEFINE FAR_MSG_OPEN     35          ; full names: the message box, 25 letters a line ...
.DEFINE FAR_MSG_CLEAR    36
.DEFINE FAR_MSG_SCROLL   37
.DEFINE FAR_MSG_CLOSE    38
.DEFINE FAR_ENEMY_NAME   39          ; ... a name inside a message (HL = its text, A = the most letters)
.DEFINE FAR_ITEM_NAME    40
.DEFINE FAR_LIST_DRAW    41          ; ... the item list
.DEFINE FAR_LIST_CLOSE   42
.DEFINE FAR_EQUIP        43          ; ... what a character wears (E = the character)
.DEFINE FAR_EQUIP_CLOSE  44
.DEFINE FAR_SHOP_SAVE    45          ; ... the shop's list
.DEFINE FAR_SHOP_TOP     46
.DEFINE FAR_SHOP_ROW     47          ; (B = the item, D = the tile row)
.DEFINE FAR_SHOP_BOTTOM  48
.DEFINE FAR_SHOP_CLOSE   49
.DEFINE FAR_FOE_SAVE     50          ; ... the enemy's name in a battle
.DEFINE FAR_FOE_DRAW     51
.DEFINE FAR_FOE_CLOSE    52
.DEFINE FAR_SCALE        53          ; BATTLES: B = the chance of a battle -> A (bank 33, as the ones above)
.DEFINE FAR_EXP_CAP      54          ; an EXP sum over 65535: HL = 65535, carry = NORMAL (no level check)
.DEFINE FAR_NEW_GAME     55          ; the start screen's settings into a New Game ...
.DEFINE FAR_LOADED       56          ; ... and into a loaded save with every option byte 0
.DEFINE FAR_TITLE_DRAW   57          ; the start screen: the OPTIONS entry and our line under it
.DEFINE FAR_CHAR       59              ; a character of the game's text (FONT)
.DEFINE FAR_SAVE_LIST  60              ; the save slots' window
.DEFINE FAR_APPLY      61              ; the start screen's settings, already for the intro
.DEFINE FAR_ROW        62              ; a window row has reached the screen: its letters' case (LETTERS)
.DEFINE FAR_SCREEN     63              ; LETTERS or FONT changed: every letter on screen
.DEFINE FAR_ROW12      64              ; a stats row (its template and number) has reached the screen
.DEFINE FAR_STATUS     65              ; the stats window: NZ = drawn here (FULL WORDS)
.DEFINE FAR_STATUS_END 66              ; ... and taken away (both layouts)
.DEFINE FAR_SND_NOTE     70          ; SOUND: a command is seen in $C004 (the song to play again after a switch)
.DEFINE FAR_SND_SET      71          ; ... the driver (West / Japanese) and port $F2 for the setting
.DEFINE FAR_SND_LOAD     72          ; ... the setting from the cartridge RAM, and whether FM can be played
.DEFINE FAR_BUILDVIEW    75          ; SORT: ViewIds = the inventory, sorted when SORT is on (bank 33)
.DEFINE FAR_ITEMNAME     74          ; ADD ITEM: B = an item, its name into RowBuf (bank 33 has the full names)
.DEFINE FAR_SND_SAVE     73          ; ... the setting to the cartridge RAM
.DEFINE FAR_CUR_A        67          ; the name screen's cursor: Moved_NameCursor's three entries (stubs at $40C5, $4117, $414F)
.DEFINE FAR_CUR_B        68
.DEFINE FAR_CUR_C        69
.DEFINE FAR_TITLE_MENU   58          ; START / CONTINUE / OPTIONS (bank 32: the OPTIONS window)
; from here up: bank 34 (MAP_BANK), through NameDispatch and Dispatch34
.DEFINE FAR_MAP_FIRST    76
.DEFINE FAR_MENU_ENTER   76          ; the player menu opens (or the Pause menu: MAP, STATS, OPTIONS)
.DEFINE FAR_MAP_MARK     77          ; MAP: the dungeon view is drawn: note the cells it shows
.DEFINE FAR_MAP_SAVE     78          ; ... the game was saved into slot ($C2C5): the record goes with it
.DEFINE FAR_MAP_LOAD     79          ; ... a slot was loaded: its record back (none: empty)
.DEFINE FAR_MAP_NEW      80          ; ... New Game: empty
.DEFINE FAR_MAP_WALK     81          ; ... a map frame: note the quarter screens around the party (planets)
.DEFINE FAR_MAP_RELOAD   82          ; ... the planet page has used tiles $000-$0BF: the game's picture again
.DEFINE FAR_PLANET_FIRST 83          ; from here up: bank 35 (PLANET_BANK, through Call35)
.DEFINE FAR_PLANET_TILES 83          ; ... the planet's picture into tiles $000-$0BF, its colors (MapPage)
.DEFINE FAR_MAP_LAYOUT   84          ; ... the floor MapF's layout (bank 35) -> MapLay
.DEFINE FAR_VIEW_RELOAD  85          ; ... a floor's ZOOM has used tiles $000-: the dungeon view again (LABEL_6AE5)
.DEFINE FAR_VIEW_BUILD   86          ; ... the area's picture at half size from the ROM (ViewBuild)
.DEFINE FAR_MT_ROW       87          ; (bank 34: MapDispatch tests it first) a row of the map's metatiles (MtRow)
.DEFINE FadeOut2         $7B05
.DEFINE ClearNames       $035A       ; LABEL_35A: the name table all 0
.DEFINE FrameTilesVram   $7E00       ; the frames' and cursor's tiles ($1F0-)
.DEFINE ItemBoxOpen      $3759       ; LABEL_3759: the game's USE / EQP / DRP box ...
.DEFINE ItemBoxClose     $376B       ; ... and its close
.DEFINE ARROW_TILE       $19F        ; our arrows: no enemy's art reaches it (RESEARCH.md "Font swap")
.DEFINE CharCode         $DFF8       ; the character being drawn, its source's bank
.DEFINE CharBank         $DFF9
.DEFINE CapState         $DFFA       ; LOWERCASE: bit 0 a sentence starts, bit 1 a word starts
.DEFINE SmallSeen        $DFFB       ; 1 = small letters have been on: capitals are put back where needed
.DEFINE LastSrc          $DEA6       ; ... where the last character came from (2 bytes)
.DEFINE SetVramWrite     $0008       ; rst $08: DE = the VRAM write address
.DEFINE NameTiles        $7D17       ; 2 tiles a character from $20: the row above, the letter
.DEFINE Money            $C4E0
.DEFINE EnemyId          $C2E6
.DEFINE NameBuf          $DE96       ; a name inside a message (16 bytes; OptBuf's end: OPTIONS is closed)
; The wider windows' backgrounds do not fit in work RAM: they go to the cartridge RAM the game leaves free
; ($9800 and up: its save slots end at $97FF), through SramSave / SramLoad in the fixed bank.
.DEFINE ListSave         $9800       ; 21 rows x 34
.DEFINE EquipSave        $9AE0       ; 8 rows x 34
.DEFINE ShopSave         $9C00       ; 8 rows x 44
.DEFINE FoeSave          $9D80       ; 4 rows x 32
.DEFINE LIST_ROWS        21
.DEFINE EQUIP_ROWS       8
.DEFINE SHOP_ROWS        8
.DEFINE MSG_ROWS         6
.DEFINE MSG_W            25          ; FULL WORDS: 18 as the game's lines, and up to 7 more for a long name
.DEFINE NAME_LEN         15
.DEFINE WORDS_BIT        $10         ; OptByte5: FULL WORDS. Clear = the game's own words and window sizes
.DEFINE MenuShownW       $DFEE       ; the bytes per row of the player menu on screen
.DEFINE OptPauseSave     $DFEF       ; PauseMenu as it was when the OPTIONS window opened
.DEFINE DEF_TOP          $7800 + 2 * 64 + (32 - OPT_W) / 2 * 2  ; the window's first inner row
.DEFINE MsgBuf           $DA18       ; what the message box covers: 6 x 54 = 324 bytes ($DA18-$DB5B)
.DEFINE FOE_VRAM         $7800 + 8 * 2
.DEFINE FOE_BYTES        32          ; columns 8-23
.DEFINE FOE_END          24          ; the box's right edge (the enemies' HP starts there)
.DEFINE ReadPad          $0339
.DEFINE CursorFrame      $2E62
.DEFINE BATTLE_BYTES 16              ; 8 tiles, 11 rows
.DEFINE BATTLE_ROWS  11
.DEFINE SPELL_BYTES  22              ; 11 tiles, 12 rows
.DEFINE SPELL_ROWS   12
.DEFINE SPELL_VRAM   $7A0C
.DEFINE SpellSave    ListSave        ; what a spell list covers: 264 bytes of cartridge RAM (the item list,
                                     ; which saves there too, is not open with it). The game's own buffer
                                     ; $DB74 takes 144; past $DC04 it is the STATS window's
.DEFINE LoadTiles    $03FA           ; LABEL_3FA: packed tiles HL -> VRAM DE
.DEFINE GameFont     $BAD8           ; the game's font, bank 16
.DEFINE FONT_TILES   44

; --- the OPTIONS window (name table at $3800, VRAM write address $7800 + row * 64 + column * 2) ----
.DEFINE OPT_PAGE  5                       ; option rows of the window: as many as the longest page has
.DEFINE N_PAGE    6                       ; pages in game (+ 1: SOUND TEST on the start screen, PageTotal)
.DEFINE N_RAWPAGE 7                       ; the pages of the tables, the SOUND TEST page (5) included
.DEFINE PG_SOUNDTEST 5                    ; its place: after FIXES, before OTHER (options-spec.md)
.DEFINE OPT_SPACING 2                     ; rows per option: the game's font fills its 8 pixels, so its
                                          ; menus leave a blank row between entries (1 = the mockup)
.DEFINE OPT_ROWS  (OPT_PAGE - 1) * OPT_SPACING + 8   ; + the frames, a blank row inside each of them,
                                                     ; and the PAGE row under two blank rows
.DEFINE OPT_LABEL 18                      ; "HOVERCRAFT ON LAND"
.DEFINE OPT_VALUE 6                       ; "NORMAL"
.DEFINE OPT_W     OPT_LABEL + OPT_VALUE + 2   ; + the frames (values are padded on the left)
.DEFINE OPT_VALCOL OPT_LABEL + 1          ; the value's column in the window
.DEFINE OPT_VRAM  $7800 + 1 * 64 + (32 - OPT_W) / 2 * 2  ; row 1, centered
.DEFINE CURSOR    $F0                     ; the game's menu cursor tile (LABEL_2E62); it points right
.DEFINE PAGE_COL  (OPT_W - 6) / 2         ; the column of "<PAGE>" and of "n OF m" below it: centered

; text in the game's font (name table tile numbers, attribute $10)
.ASCIITABLE
MAP " " = $C0
MAP "0" TO "9" = $C1
MAP "A" TO "Z" = $CB
MAP "," = $E5
MAP "." = $E7
MAP "-" = $EA
MAP "?" = $E9
.ENDA

; a small triangle, pointing right, into tile ARROW_TILE, in the font's colors (a routine in each
; bank that needs it)
.MACRO ARROW_LOAD
    push bc
    push de
    push hl
    ld de, $4000 + ARROW_TILE * 32
    ld hl, @tile
    ld b, 32
    di
    rst $08
    ld c, $BE
-   outi
    jr nz, -                         ; (28 cycles a byte: safe with the display on)
    ei
    pop hl
    pop de
    pop bc
    ret
@tile:
    .DB $FF, $00, $00, $00,  $BF, $40, $00, $00,  $9F, $60, $00, $00,  $8F, $70, $00, $00
    .DB $9F, $60, $00, $00,  $BF, $40, $00, $00,  $FF, $00, $00, $00,  $FF, $00, $00, $00
.ENDM

.BANK 44 SLOT 2
.ORG $0000
.SECTION "fm_driver_bank" FORCE      ; room for the Japanese sound driver (the FM import writes it; empty = no FM)
    .DSB $4000, $FF
.ENDS

.BANK 32 SLOT 2
.ORG $0000
.SECTION "id_block" FORCE
    .DB "PHANTASY STAR PLUS", 0
    .DB 1                           ; format
    .DB 5                           ; level = the stage built
.ENDS

; the moved code and data, and the tiles of the player-menu window with OPTN (generated from the
; user's ROM into the build folder): Moved_*, MenuPicture, FRAME_* tile defines
.INCLUDE "moved.inc"

.DEFINE OPT_GAME  0                       ; GAME: only on the start screen's first page
.DEFINE OPT_ADDITEM 17                    ; ADD ITEM: the CHEATS page's last row, in game only
.DEFINE OPT_SONG  19                      ; SOUND TEST (start screen only): button 2 plays the song / effect, or stops
.DEFINE OPT_EFFECT 20
.DEFINE OPT_STOP  21
.DEFINE OPT_SOUND2 22                     ; SOUND again (the same setting), hidden without FM
.IFDEF HAS_FONT
.DEFINE OPT_FONT  23                      ; FONT's number in OptionTable (OTHER page)
.DEFINE OPT_LETTERS 24                    ; LETTERS: the row is there only with FONT = PRISTINE
.DEFINE N_OPT     28                      ; options (the table PageStart says which page has which)
.ELSE
.DEFINE N_OPT     26
.ENDIF
.DEFINE OPT_SOUND N_OPT - 2               ; SOUND: the row before SET DEFAULTS, hidden without FM
.DEFINE OPT_DEFAULTS N_OPT - 1            ; SET DEFAULTS: the last row of the OTHER page

; =================================================================================================
; Hooks in the game's code (each the same length as what it replaces)
; =================================================================================================

; --- the game-mode table now enters name entry through our stub ---------------------------------
.BANK 0 SLOT 0
.ORGA GameModeLoadNameEntry
.SECTION "hook_load_name_entry" OVERWRITE
    .DW Stub_LoadNameEntry
.ENDS

; --- player menu: six entries, the sixth (OPTN) through our table ---------------------------------
.ORGA $1BFA                          ; LABEL_1BEE: ld a,$04 ; ld (Option_total_num),a
.SECTION "hook_menu_count" OVERWRITE
    call Stub_MenuCount
    nop
    nop
.ENDS
.ORGA $1C08                          ; ld hl,PlayerMenu_OptionTbl ; call GetPtrAndJump
.SECTION "hook_menu_table" OVERWRITE
    .DW PlayerMenuTable
.ENDS
; the menu window's open / redraw / close (LABEL_36DD / _36EF / _36FB: 11 rows, buffer $D8A4)
.ORGA $36DD
.SECTION "hook_menu_open" OVERWRITE
    ld a, MENU_OPEN
    jp Stub_Far
.ENDS
.ORGA $36EF
.SECTION "hook_menu_redraw" OVERWRITE
    ld a, MENU_REDRAW
    jp Stub_Far
.ENDS
.ORGA $36FB
.SECTION "hook_menu_close" OVERWRITE
    ld a, MENU_CLOSE
    jp Stub_Far
.ENDS

; --- PAUSE ---------------------------------------------------------------------------------------
; The game's PAUSE interrupt flips Paused, and the frame interrupt then draws nothing: that is the pause.
; On a map or in a dungeon (GAME = PLUS) ours only notes the press (PauseReq) and the game keeps running,
; until the map / dungeon code opens the Pause menu; a PAUSE while that menu is open asks it to close. The
; handler takes the game's 30 bytes ($0066-$0083: MainSetup starts at $0084) and two gaps before it.
.BANK 0 SLOT 0
.ORGA $0031                          ; 7 unused bytes before the frame interrupt's vector
.SECTION "stub_pause_note" OVERWRITE
PauseNote:
    ld (PauseReq), a                 ; (A is never 0 here)
PauseOut:
    pop af
    retn
.ENDS
.ORGA $005C                          ; 10 unused bytes before the PAUSE interrupt
.SECTION "stub_pause_toggle" OVERWRITE
PauseToggle:
    ld a, (Paused)                   ; the game's own pause
    cpl
    ld (Paused), a
    pop af
    retn
.ENDS
.ORGA $0066
.SECTION "pause_interrupt" OVERWRITE
    push af
    ld a, (PauseMenu)
    or a
    jr nz, PauseNote
    ld a, (GameMode)
    cp $05                           ; ship
    jr z, PauseToggle
    cp $0D                           ; interaction (talk, battle)
    jr z, PauseToggle
    cp $09                           ; map
    jr z, +
    cp $0B                           ; dungeon
    jr nz, PauseOut
+   jp Stub_PausePlus                ; PLUS: noted, NORMAL: the game's pause
.ENDS
.ORGA $1BE8                          ; LABEL_1BE1: call LABEL_36DD ; call LABEL_2ED9
.SECTION "hook_menu_enter" OVERWRITE
    ld a, FAR_MENU_ENTER
    call Stub_Far
    nop
.ENDS

.BANK 1 SLOT 1
.ORGA $6802                          ; the dungeon's buttons: ld a,(Ctrl_1_pressed) ; and $30
.SECTION "hook_dungeon_button" OVERWRITE
    ld a, FAR_DNG_BUTTON
    call Stub_Far
.ENDS
.BANK 0 SLOT 0

; --- full words: the battle menu and the spell lists ------------------------------------------
; The battle menu's open / redraw / close (LABEL_30C3 / _30D5 / _30E1: 6 tiles wide) and the spell
; list's open / close (LABEL_3478 / _34C9: A = the list, B = its spells).
.BANK 0 SLOT 0
.ORGA $30C3
.SECTION "hook_battle_open" OVERWRITE
    ld a, FAR_BATTLE_OPEN
    jp Stub_Far
.ENDS
.ORGA $30D5
.SECTION "hook_battle_draw" OVERWRITE
    ld a, FAR_BATTLE_DRAW
    jp Stub_Far
.ENDS
.ORGA $30E1
.SECTION "hook_battle_close" OVERWRITE
    ld a, FAR_BATTLE_CLOSE
    jp Stub_Far
.ENDS
.ORGA $3478
.SECTION "hook_spell_open" OVERWRITE
    ld e, a
    ld a, FAR_SPELL_OPEN
    jp Stub_Far
.ENDS
.ORGA $34C9
.SECTION "hook_spell_close" OVERWRITE
    ld a, FAR_SPELL_CLOSE
    jp Stub_Far
.ENDS

; --- AUTO BATTLE -------------------------------------------------------------------------------
; The frame interrupt of the plain waits ($C208 = 8, the one the menus use) reads the pad and moves the
; menu cursor: Far_Pad does both, and answers the battle menu with ATTACK. A battle's start: the loop
; that numbers $C2A0-$C2AB (LABEL_100F, 11 bytes) is in Far_BattleBegin.
.BANK 0 SLOT 0
.ORGA $01C5                          ; call ReadPad ; call LABEL_2E62
.SECTION "hook_frame_pad" OVERWRITE
    ld a, FAR_PAD
    call Stub_Far
    nop
.ENDS
.ORGA $1022                          ; ld hl,$C2AB ; ld b,12 ; - : ld a,b ; dec a ; ld (hl),a ; dec hl ; djnz -
.SECTION "hook_battle_begin" OVERWRITE
    ld a, FAR_BATTLE_BEGIN
    call Stub_Far
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS

.ORGA $0143                          ; the frame interrupt's end, every kind of frame: xor a ; ld ($C208),a
.SECTION "hook_frame_end" OVERWRITE
    call Stub_FrameEnd
    nop
.ENDS
.BANK 1 SLOT 1
.SECTION "stub_namecall34" FREE
NameCall34:                          ; from NameDispatch (bank 33): on to bank 34 (C = the FAR_* id); Stub_Far puts the bank back
    ld a, :Dispatch34
    ld ($FFFF), a
    ld a, c
    jp Dispatch34
.ENDS
.SECTION "stub_frame_end" FREE
Stub_FrameEnd:                       ; a button down = AUTO BATTLE is taken over (until the next battle;
    in a, ($DC)                      ; the game itself does not read the pad during texts and animations)
    cpl
    and $30
    jr z, +
    ld (AutoOff), a
+   xor a
    ld ($C208), a
    ret
.ENDS

; --- ITEM SORT ---------------------------------------------------------------------------------
; The list shows ViewIds (the inventory itself is never reordered); a chosen item is looked up again.
.BANK 0 SLOT 0
.ORGA $21D6                          ; PlayerMenu_Item: the USE / EQP / DRP box, 31 bytes to $21F5
.SECTION "hook_item_box" OVERWRITE
    ld a, FAR_ITEM_BOX
    call Stub_Far                    ; A = 0-2 the action, 3 = SORT was used, $FF = button 1
    cp 3
    jr z, @sorted
    jr nc, @close
    ld hl, ItemActionTbl
    call GetPtrAndJump
@close:
    ld a, FAR_ITEM_CLOSE
    call Stub_Far
    jr @end
@sorted:
    call CloseItemList               ; and open it again, in its new order
    jp PlayerMenu_Item
    nop
@end:
.ENDS
.ORGA $350F                          ; LABEL_34D5, after the cursor: slot = ListTop + A -> PickedSlot,
.SECTION "hook_item_pick" OVERWRITE  ; CurrentItem (18 bytes)
    ld l, a
    ld a, FAR_ITEM_PICK
    jp Stub_Far
    .DSB 12, $00
.ENDS
.ORGA $3521                          ; LABEL_3521: save what the list covers, then into LABEL_352D
.SECTION "hook_item_open" OVERWRITE
    ld a, FAR_ITEM_OPEN
    call Stub_Far
    jr @draw
    .DSB 5, $00
@draw:
.ENDS
.ORGA $34FC                          ; LABEL_34D5: the list's cursor (the wider list's first column)
.SECTION "hook_item_cursor" OVERWRITE
    call Stub_ListCursor
.ENDS

; --- LETTERS in the windows ------------------------------------------------------------------------
; Every window reaches the screen through one of these two loops, a row at a time. In place of the game's
; "ex de,hl ; ld bc,$40 ; add hl,bc ; ex de,hl" (DE on to the next row): the same, after the row's letters
; got the case chosen. Interrupts are off at both places.
.IFDEF HAS_FONT
.ORGA $3A73                          ; LABEL_3A68: a row per frame
.SECTION "hook_row_slow" OVERWRITE
    ld a, FAR_ROW
    call Stub_Far
    nop
.ENDS
.ORGA $3A97                          ; LABEL_3A83: all rows at once
.SECTION "hook_row_now" OVERWRITE
    ld a, FAR_ROW
    call Stub_Far
    nop
.ENDS
.ENDIF

; The stats window's rows come from two routines of their own; the same hook at their "DE on to the next row"
.IFDEF HAS_FONT
.ORGA $302A                          ; ld hl,$40 ; add hl,de ; ex de,hl
.SECTION "hook_stat_row_byte" OVERWRITE
    ld a, FAR_ROW12
    call Stub_Far
.ENDS
.ORGA $362D
.SECTION "hook_stat_row_word" OVERWRITE
    ld a, FAR_ROW12
    call Stub_Far
.ENDS
.ENDIF
; FULL WORDS: a wider stats window of our own, with the words spelled out
.ORGA $37DE                          ; ld hl,$DC04 ; ld de,$7920 ; ld bc,$0E18 ; call LABEL_3AA6
.SECTION "hook_status" OVERWRITE
    ld a, FAR_STATUS
    call Stub_Far                    ; (IX = the character)
    ret nz
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS
.ORGA $38C1                          ; ld hl,$DC04 ; ld de,$7920 ; ld bc,$0E18 ; jp $3A57
.SECTION "hook_status_end" OVERWRITE
    ld a, FAR_STATUS_END
    jp Stub_Far
    nop
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS

; --- full names: the item list, the equipment, the shop, the message box, the enemy --------------
.ORGA $352D                          ; LABEL_352D: draw the list (LABEL_356B, its rows, has no caller left)
.SECTION "hook_list_draw" OVERWRITE
    ld a, FAR_LIST_DRAW
    jp Stub_Far
.ENDS
.ORGA $3540                          ; the freed room of LABEL_352D / _356B
.SECTION "stub_sram" OVERWRITE       ; HL = cartridge RAM, DE = VRAM, B rows of C bytes
SramSave:
    ld a, $08
    ld ($FFFC), a
    call CopyFromVram
    jr SramDone
SramDone:
    ld a, $80
    ld ($FFFC), a
    ret
NameCall:                            ; from Far_Call (bank 32): on to bank 33; Stub_Far puts the bank back
    ld a, :NameDispatch
    ld ($FFFF), a
    ld a, c
    jp NameDispatch
; the constants that depend on FULL WORDS: the message's two lines, the two list cursors
Stub_Line1:
    ld de, $7CCE
    ld bc, $1200
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld de, $7800 + 19 * 64 + 4 * 2   ; (B stays 18: the game's text breaks a full line by that count; a
    ret                              ; long name adds its extra letters, NameMsg)
Stub_Line2:
    ld de, $7D4E
    ld bc, $1201
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld de, $7800 + 21 * 64 + 4 * 2
    ret
Stub_ListCursor:
    ld hl, $796C
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld l, $5E
    ret
Stub_ShopCursor:
    ld hl, $788C
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld l, $80
    ret
.ENDS
.ORGA $3656                          ; CloseItemList
.SECTION "hook_list_close" OVERWRITE
    ld a, FAR_LIST_CLOSE
    jp Stub_Far
.ENDS
.ORGA $3707                          ; LABEL_3707: A = the character, kept
.SECTION "hook_equip" OVERWRITE
    ld e, a
    ld a, FAR_EQUIP
    call Stub_Far
    ld hl, $FFFF                     ; (the game leaves bank 2 here)
    ld (hl), $02
    ret
.ENDS
.ORGA $374D
.SECTION "hook_equip_close" OVERWRITE
    ld a, FAR_EQUIP_CLOSE
    jp Stub_Far
.ENDS
.ORGA $38CD
.SECTION "hook_shop_save" OVERWRITE
    ld a, FAR_SHOP_SAVE
    jp Stub_Far
.ENDS
.ORGA $38D9
.SECTION "hook_shop_top" OVERWRITE
    ld a, FAR_SHOP_TOP
    call Stub_Far
    jr @name_skip1
    .DSB 5, $00
@name_skip1:
.ENDS
.ORGA $3919
.SECTION "hook_shop_bottom" OVERWRITE
    ld a, FAR_SHOP_BOTTOM
    call Stub_Far
    .DSB 4, $00
.ENDS
.ORGA $3922
.SECTION "hook_shop_cursor" OVERWRITE
    call Stub_ShopCursor
.ENDS
.ORGA $393E                          ; a shop row, after rst $08 (HL = the item), C = the tile row
.SECTION "hook_shop_row" OVERWRITE
    ld d, c                          ; (DE is on the stack)
    ld a, (hl)
    or a
    jr nz, +
    ld c, a                          ; no item: no price either
+   ld b, a
    ld a, FAR_SHOP_ROW
    call Stub_Far
    jr @name_end2
    .DSB $3975 - $393E - 14, $00
@name_end2:
.ENDS
.ORGA $3999
.SECTION "hook_shop_close" OVERWRITE
    ld a, FAR_SHOP_CLOSE
    jp Stub_Far
.ENDS
.ORGA $31E1                          ; a message opens: save, draw the box (18 bytes)
.SECTION "hook_msg_open" OVERWRITE
    ld a, FAR_MSG_OPEN
    call Stub_Far
    jr @name_skip3
    .DSB 11, $00
@name_skip3:
.ENDS
.ORGA $31F4                          ; the text's first line: ld de,$7CCE ; ld bc,$1200
.SECTION "hook_msg_line1" OVERWRITE
    call Stub_Line1
    nop
    nop
    nop
.ENDS
.ORGA $3220                          ; code $5F: the box again, empty
.SECTION "hook_msg_clear" OVERWRITE
    ld a, FAR_MSG_CLEAR
    call Stub_Far
    jr @name_skip4
    .DSB 5, $00
@name_skip4:
.ENDS
.ORGA $323A                          ; the second line: ld de,$7D4E ; ld bc,$1201
.SECTION "hook_msg_line2" OVERWRITE
    call Stub_Line2
    nop
    nop
    nop
.ENDS
.ORGA $3267                          ; ld hl,CurrentBattle_EnemyName ; ld a,8
.SECTION "hook_msg_enemy" OVERWRITE
    ld a, FAR_ENEMY_NAME
    call NameMsg
.ENDS
.ORGA $3279                          ; ld a,(CurrentItem) ... ld a,8 (17 bytes)
.SECTION "hook_msg_item" OVERWRITE
    ld a, FAR_ITEM_NAME
    call NameMsg
    jr NameMsgEnd
NameMsg:                             ; the name in NameBuf ($65 after it), for Display65TerminatedString:
    call Stub_Far                    ; A = its letters beyond the game's name, added to the line's count
    add a, b                         ; (B), so the line still breaks where the game's would
    ld b, a
    ld a, 16
    ret
    .DSB 2, $00
NameMsgEnd:
.ENDS
.ORGA $3425                          ; LABEL_3420, a full line breaks by itself: ld de,$7D4E ; ld bc,$1201
.SECTION "hook_msg_wrap" OVERWRITE   ; (then ret)
    jp Stub_Line2
    nop
    nop
    nop
.ENDS
.ORGA $3439                          ; LABEL_3439: scroll (twice per new line)
.SECTION "hook_msg_scroll" OVERWRITE
    ld a, FAR_MSG_SCROLL
    jp Stub_Far
.ENDS
.ORGA $346C                          ; LABEL_3464, when a box is open
.SECTION "hook_msg_close" OVERWRITE
    ld a, FAR_MSG_CLOSE
    jp Stub_Far
.ENDS
.ORGA $30ED                          ; save under the enemy's name and HP (24 bytes)
.SECTION "hook_foe_save" OVERWRITE
    ld a, FAR_FOE_SAVE
    call Stub_Far
    jr @name_skip6
    .DSB 17, $00
@name_skip6:
.ENDS
.ORGA $3105                          ; LABEL_3105: the name's window (34 bytes)
.SECTION "hook_foe_draw" OVERWRITE
    ld a, FAR_FOE_DRAW
    call Stub_Far
    jr @name_skip7
    .DSB 27, $00
@name_skip7:
.ENDS
.ORGA $31AF                          ; LABEL_319E's end: restore under the name
.SECTION "hook_foe_close" OVERWRITE
    ld a, FAR_FOE_CLOSE
    jp Stub_Far
.ENDS

; --- TELEPORT: the jump, and the two places where a visit is noted -----------------------------
.BANK 0 SLOT 0
.ORGA $1C79                          ; the end of Fly: jp LABEL_787B (HL = the last church's record)
.SECTION "hook_warp" OVERWRITE
    jp Stub_Warp
.ENDS
.ORGA $0B14                          ; GameMode_Map, each frame: call LABEL_576A
.SECTION "hook_seen_map" OVERWRITE
    call Stub_SeenMap
.ENDS
.ORGA $0F80                          ; GameMode_LoadDungeon: call LABEL_6DE2
.SECTION "hook_seen_dungeon" OVERWRITE
    call Stub_SeenDungeon
.ENDS

; --- EXPERIENCE / MESETA: battle setup (LABEL_5FFE) stores the rewards ----------------------------
.BANK 1 SLOT 1
.ORGA $60BC                          ; ld ($C2DD),hl
.SECTION "hook_store_meseta" OVERWRITE
    call Stub_StoreMeseta
.ENDS
.ORGA $60D3                          ; ld (CurrentBattle_EXPReward),hl
.SECTION "hook_store_exp" OVERWRITE
    call Stub_StoreExp
.ENDS
; Only random battles get the multipliers; the set battles (story scripts, dungeon events: the bosses
; and their guards) keep their rewards. The two random-battle setups mark theirs:
.BANK 0 SLOT 0
.ORGA $3C1A                          ; GameMode_Interaction with $C29D set (Map_RunRandomBattles chose one)
.SECTION "hook_map_battle" OVERWRITE
    call Stub_RandomBattle
.ENDS
.ORGA $0F6F                          ; GameMode_Dungeon, after the encounter chance
.SECTION "hook_dungeon_battle" OVERWRITE
    call Stub_RandomBattle
.ENDS
.BANK 1 SLOT 1

; --- BATTLES: the encounter chance per step -------------------------------------------------------
.ORGA $5FA2                          ; Map_RunRandomBattles: ld b,(hl) ; ld a,(VehicleType)
.SECTION "hook_map_rate" OVERWRITE
    call Stub_MapRate
    nop
.ENDS
.BANK 0 SLOT 0
.ORGA $0F54                          ; GameMode_Dungeon: ld a,($C2E3) ; ld b,a
.SECTION "hook_dungeon_rate" OVERWRITE
    call Stub_DungeonRate
    nop
.ENDS

; --- DAMAGE OUT / IN: both places where battle damage is applied (add a,(ix+1)) -------------------
.ORGA $1268                          ; LABEL_125E: party attacks, party magic on enemies
.SECTION "hook_damage_1" OVERWRITE
    call Stub_Damage
.ENDS
.ORGA $15C2                          ; LABEL_15C2: enemy attacks and magic on the party
.SECTION "hook_damage_2" OVERWRITE
    call Stub_Damage
.ENDS

; --- FREE SHOPS: every price check, ld hl,(Current_money) ; or a ; sbc hl,de (8 places) -----------
.MACRO PAY_HOOK ARGS at
.ORGA at
.SECTION "hook_pay_\@" OVERWRITE
    call Stub_Pay
.ENDS
.ENDM
    PAY_HOOK $2A12
    PAY_HOOK $2AE8
    PAY_HOOK $2BFD
.BANK 1 SLOT 1
    PAY_HOOK $4B23
    PAY_HOOK $4E42
    PAY_HOOK $4FB8
    PAY_HOOK $508D
    PAY_HOOK $512A

; --- WALK SPEED: the map step (LABEL_7140) and the followers (LABEL_5A98 ...) ---------------------
; Where a hook is shorter than what it replaces, the rest stays as it was: it is never reached.
.ORGA $7166                          ; ld a,(VehicleType) ; or a ; ld a,$0F ; jr z,+ ; ld a,$07 ;
.SECTION "hook_walk_frames" OVERWRITE ; + ld (MoveCounter),a  (13 bytes)
    call Stub_WalkFrames
    jp $7173
.ENDS
.ORGA $7173                          ; ld de,1 ; ld a,(VehicleType) ; or a ; jr z,+ ; inc e  (10 bytes;
.SECTION "hook_walk_pixels" OVERWRITE ; also entered from $7159, the rest of a step)
    call Stub_WalkPixels
    jp $717D
.ENDS
.ORGA $5AA0                          ; (after ld a,(MoveCounter)) or a ; jp z,$5AFC ; cp $0F ; jp nz,$5B30
.SECTION "hook_walk_anim" OVERWRITE
    call Stub_WalkAnim               ; Z = counter 0, else carry = the step's first frame
    jp z, $5AFC
    jp nc, $5B30
.ENDS
.ORGA $5B3F                          ; ld (iy+$0E),7: the followers' animation timer
.SECTION "hook_walk_anim_timer" OVERWRITE
    call Stub_WalkAnimTimer
    nop
.ENDS
.ORGA $5B70                          ; or a ; jr nz,+ ; dec a ; + add a,(iy+2) ; ld (iy+2),a ; ret
.SECTION "hook_walk_follow_x" OVERWRITE
    jp Stub_WalkFollowX
.ENDS
.ORGA $5B7B                          ; sub 2 ; jr nz,+ ; dec a ; + add a,(iy+4) ; ld (iy+4),a ; ret
.SECTION "hook_walk_follow_y" OVERWRITE
    jp Stub_WalkFollowY
.ENDS

; --- RUN AWAY: BattleMenu_Run, from its chance test to the success path $19BA (21 bytes) ----------
.BANK 0 SLOT 0
.ORGA $19A5                          ; ld a,(RunChance) ; ld b,a ; call UpdateRNGSeed ; cp b ; jr nc,$19C5 ;
.SECTION "hook_run_away" OVERWRITE   ; ld a,(InteractionType) ; or a ; jr nz,$19BA ; call RetreatBlocked ; jr nz,$19C5
    ld a, FAR_RUN
    call Stub_Far                    ; Z = got away
    jp z, $19BA
    jp $19C5                         ; "... BLOCKS YOUR RETREAT."
.ENDS

; --- level-up: CalculateExp (LABEL_1754), once per living character after a battle ------------------
; The original gives one level per battle, so with EXPERIENCE above X1 the EXP runs past the next
; thresholds (the church then shows a wrapped number); and an EXP sum over 65535 is stored as 65535
; and skips the level check (ret c), for good once the EXP is there. Both stay as they were with
; GAME = NORMAL.
.BANK 0 SLOT 0
.ORGA $1774                          ; add hl,de ; jr nc,+ ; ld hl,$FFFF ; + ld (iy+exp),hl ; ret c
.SECTION "hook_exp_overflow" OVERWRITE
    call c, Stub_ExpCap              ; HL = 65535, carry kept only for NORMAL
    nop
    nop
.ENDS
; --- the start screen: START / CONTINUE / OPTIONS, and its settings into the game ---------------------
.ORGA $05DC                          ; GameMode_Intro: ld a,1 ; ld (Option_total_num),a ; call CheckOptionSelect ;
.SECTION "hook_title_menu" OVERWRITE ; or a ; jp nz,LABEL_634 (12 bytes)
    ld a, FAR_TITLE_MENU
    call Stub_Far                    ; 0 START, 1 CONTINUE, $FF = after OPTIONS (GameMode_LoadIntro is set)
    or a
    ret m
    jp nz, $0634
    nop
    nop
.ENDS
.ORGA $062B                          ; a New Game: call $42AC, the intro
.SECTION "hook_intro" OVERWRITE
    call Stub_Intro
.ENDS
.ORGA $062E                          ; LABEL_5E8's end (New Game): ld hl,Game_mode ; ld (hl),8 ; ret
.SECTION "hook_new_game" OVERWRITE
    ld a, FAR_NEW_GAME
    jp Stub_Far
.ENDS
.ORGA $06B9                          ; a save is loaded (the cartridge RAM is off again): ld a,($C316) ; cp $0B
.SECTION "hook_game_loaded" OVERWRITE
    ld a, FAR_LOADED
    call Stub_Far                    ; A and the flags of the game's cp
.ENDS
.ORGA $07A1                          ; GameMode_LoadIntro, display off: xor a ; ld ($C304),a ; ld ($C300),a
.SECTION "hook_title_draw" OVERWRITE  ; (the title's music follows, the game's own)
    ld a, FAR_TITLE_DRAW
    call Stub_Far
    nop
    nop
.ENDS

.ORGA $17A2                          ; inc (iy+level), after the "level up" text; bank 3 in slot 2
.SECTION "hook_level_up" OVERWRITE
    jp Stub_LevelUp                  ; on to LevelSpellCheck, or back to LevelUpText for one more level
.ENDS
.BANK 0 SLOT 0

; --- BUG FIXES ------------------------------------------------------------------------------------
.ORGA $169A                          ; after a battle, before the chest: ld hl,(BattleMeseta)
.SECTION "hook_battle_chest" OVERWRITE
    call Stub_BattleChest
.ENDS
.BANK 1 SLOT 1
.ORGA $4E91                          ; the Luveno is finished: ld a,7 ; ld (ShipProgress),a
.SECTION "hook_ship_done" OVERWRITE
    ld a, FAR_SHIP
    call Stub_Far
.ENDS

; --- INFINITE LIFE / MAGIC: with DAMAGE IN's place (Far_Damage), the other ways HP and MP go -----
.BANK 0 SLOT 0
.ORGA $151A                          ; an enemy's petrification (Medusa): ld a,(Odin) ... jp z,$1305
.SECTION "hook_petrify" OVERWRITE
    ld a, FAR_PETRIFY
    call Stub_Far                    ; Z = stopped, the enemy attacks instead
    jp z, PetrifyBlocked
    jp PetrifyDoes
.ENDS
.ORGA $1B8E                          ; LABEL_1B87: ld a,(character) ... ld a,(de) ; sub (hl) ; ret
.SECTION "hook_spell_cost" OVERWRITE
    ld a, FAR_MAGIC
    jp Stub_Far                      ; DE = the character's MP, A = the MP after the spell, carry = no
.ENDS
.ORGA $2902                          ; an opened chest: ld a,($C80F) ; cp $3D ; call nz,ChestTrap
.SECTION "hook_chest_trap" OVERWRITE
    ld a, FAR_TRAP
    call Stub_Far                    ; Z = no trap
    call nz, ChestTrap
.ENDS
.BANK 1 SLOT 1
.ORGA $79E2                          ; lava and gas: ld b,0 ; ld a,3 (C = the damage)
.SECTION "hook_field_damage" OVERWRITE
    call Stub_FieldDamage
    nop
.ENDS

; --- DIAGONAL WALKING: the pad bits of the step that starts, and the leader's facing ----------------
.ORGA $715E                          ; ld a,(Ctrl_1_held), before and $0F ; or $80 ; ld c,a
.SECTION "hook_diag_step" OVERWRITE
    call Stub_DiagStep
.ENDS
.ORGA $5B0E                          ; LABEL_5AFC: ld a,(Ctrl_1_held) ; and $0F
.SECTION "hook_diag_face" OVERWRITE
    ld a, FAR_FACE
    call Stub_Far
.ENDS

; --- HOVERCRAFT ON LAND: what blocks it, and boarding it -------------------------------------------
.ORGA $7532                          ; LABEL_74E4, the hovercraft's two probe points: call TileAttr,
.SECTION "hook_hover_probe_1" OVERWRITE  ; then and $0A
    call Stub_HoverAttr
.ENDS
.ORGA $753B
.SECTION "hook_hover_probe_2" OVERWRITE
    call Stub_HoverAttr
.ENDS
.BANK 0 SLOT 0
.ORGA $22FD                          ; ItemUse_Hovercraft: call WaterSearch
.SECTION "hook_hover_board" OVERWRITE
    call Stub_HoverBoard
.ENDS

; --- AUTO UNLOCK DOORS: a button in a dungeon: ld b,1 ; call CellAhead ; cp 4 ; jr nz,menu ; ld c,2 ;
; call open ($681B) ; ret z ; call the player menu. Far_Door returns Z and the door's picture for `open`.
.BANK 1 SLOT 1
.ORGA $680A                          ; call $6BCA ; cp $04 ; jr nz,$6817 ; ld c,$02
.SECTION "hook_door" OVERWRITE
    ld a, FAR_DOOR
    call Stub_Far
    jp nz, $6817                     ; nothing to open: the player menu
    ld c, a                          ; then the game's own call $681B
.ENDS

; --- FONT: the five places that load the game's letters (ld hl,GameFont ; ld de,$5800 ; call LoadTiles),
; each before a text screen. Far_Font loads ours and returns Z, or returns HL / DE for the game's own.
.IFDEF HAS_FONT
.MACRO FONT_HOOK ARGS at
.ORGA at
.SECTION "hook_font_\@" OVERWRITE
    ld a, FAR_FONT
    call Stub_Far
    call nz, LoadTiles
    nop
.ENDS
.ENDM
.BANK 0 SLOT 0
    FONT_HOOK $0664                       ; a game is loaded
    FONT_HOOK $0F8C                       ; a dungeon
    FONT_HOOK $3CBF                       ; menus, talk, battles
.BANK 1 SLOT 1
    FONT_HOOK $434B
    FONT_HOOK $4684

; the game draws its text a character at a time (LABEL_33D6): ours writes its two tiles, then on at $340B
.BANK 0 SLOT 0
.ORGA $33D6
.SECTION "hook_char" OVERWRITE
    di
    push bc
    push de
    ld a, ($FFFF)
    ld (CharBank), a
    ld a, (hl)
    ld (CharCode), a
    ld a, FAR_CHAR
    call Stub_Far
    jp $340B
Stub_LowerFont:                      ; from bank 32: the LOWERCASE tiles, which are in bank 33
    ld a, :LoadLowerFont
    ld ($FFFF), a
    call LoadLowerFont
    ld a, :Far_Font
    ld ($FFFF), a
    ret
    .DSB 18, $00
.ENDS
.ORGA $39B1                          ; the save slots' window (a picture in the cartridge RAM), 22 bytes
.SECTION "hook_save_list" OVERWRITE
    ld a, FAR_SAVE_LIST
    call Stub_Far
    jr @drawn
    .DSB 15, $00
@drawn:
.ENDS
.ENDIF

; =================================================================================================
; TELEPORT's stubs: in the padding of bank 0 between the rst $08 routine and the interrupt ($000F-$0037,
; $FF in the original), as the freed room of bank 1 is full. The menu has its seventh entry only with the
; option on; Far_Warp keeps HL unless our list chose a place; the two Seen stubs run the routine they
; replaced after marking.
.BANK 0 SLOT 0
.BANK 1 SLOT 1
.ORGA $40C5
.SECTION "stub_cursor_a" OVERWRITE
    ld a, FAR_CUR_A
    jp Stub_Far
.ENDS
.ORGA $4117
.SECTION "stub_cursor_b" OVERWRITE
    ld a, FAR_CUR_B
    jp Stub_Far
.ENDS
.ORGA $414F
.SECTION "stub_cursor_c" OVERWRITE
    push af                          ; this one takes A: Far_CurC reads it from the stack
    ld a, FAR_CUR_C
    call Stub_Far
    pop af
    ret
.ENDS

.BANK 0 SLOT 0
.ORGA $000F
.SECTION "stub_teleport" OVERWRITE
Stub_Fly:
    ld a, MENU_FLY
    jp Stub_Far

Stub_MenuCount:                      ; for ld a,$05 ; ld (Option_total_num),a
    ld a, FAR_COUNT
    jp Stub_Far

Stub_Warp:                           ; for the end of Fly: jp LandOnRecord
    ld a, FAR_WARP
    call Stub_Far
    jp LandOnRecord

Stub_SeenMap:
    ld a, FAR_SEEN_MAP
    call Stub_Far
    jp MapFrame

Stub_SeenDungeon:
    ld a, FAR_SEEN_DNG
    call Stub_Far
    jp DungeonSetup
.ENDS

; =================================================================================================
; Stubs in the freed room of bank 1 (fixed: they run whatever bank slot 2 holds)
; =================================================================================================
.BANK 1 SLOT 1
.SECTION "stub_load_name_entry" FREE
Stub_LoadNameEntry:
    ld a, ($FFFF)
    push af
    ld a, :Far_NameEntry
    ld ($FFFF), a
    call Far_NameEntry
    pop af
    ld ($FFFF), a
    jp FadeInScreen
.ENDS

; the player menu's entries (the game's table at $1C97 has five). At a fixed address: the PC build's
; game.toml lists it ([jump_tables] $4034, 7 entries).
.ORGA $4034
.SECTION "player_menu_table" FORCE
PlayerMenuTable:
    .DW PlayerMenu_Stats, PlayerMenu_Magic, PlayerMenu_Item, PlayerMenu_Search, PlayerMenu_Save
    .DW Stub_Options
    .DW Stub_Fly
.ENDS

; A routine in bank 32: A = MENU_* / FAR_* -> Far_Call. Returns the routine's A and flags; BC kept.
; (The player menu window, now 6 x 13 tiles, the OPTIONS window, RUN AWAY, BUG FIXES.)
.SECTION "stub_intro" FREE            ; the intro's text already in the chosen FONT
Stub_Intro:
    ld a, FAR_APPLY
    call Stub_Far
    jp $42AC
.ENDS
.SECTION "stub_far" FREE
Stub_Options:
    ld a, MENU_OPTIONS
Stub_Far:
    push bc
    ld c, a
    ld a, ($FFFF)
    push af
    ld a, :Far_Call
    ld ($FFFF), a
    ld a, c
    call Far_Call
    push af
    pop bc                           ; B = A, C = flags of the result
    pop af
    ld ($FFFF), a
    push bc
    pop af
    pop bc
    ret
.ENDS

; Every level the EXP reaches, after its "level up" text (for inc (iy+5)): IY = the character (+3 EXP,
; +5 level), IX = the row of the level table (bank 3, 8 bytes per level, +4 = the EXP it needs) for the
; level just gained. While the EXP reaches the next row too: back to the game's text for one more level.
; Then the game checks the last row for new spells (one text). A, F and DE are free here.
.SECTION "stub_level_up" FREE
Stub_LevelUp:
    inc (iy+5)
    ld a, (OptByte0)
    rrca                             ; carry = PLUS_BIT
    jp nc, LevelSpellCheck           ; NORMAL: one level, as the game
    ld a, (iy+5)
    cp MAX_LEVEL
    jp nc, LevelSpellCheck
    ld a, (iy+4)                     ; EXP against the next row's
    cp (ix+13)
    jp c, LevelSpellCheck
    jr nz, +
    ld a, (iy+3)
    cp (ix+12)
    jp c, LevelSpellCheck
+   ld de, 8
    add ix, de
    jp LevelUpText
.ENDS

; INFINITE LIFE, lava and gas: for ld b,0 ; ld a,3, with C = the damage each character takes
.SECTION "stub_field_damage" FREE
Stub_FieldDamage:
    ld a, (OptByte2)
    and OPT_LIFE
    jr z, +
    ld c, 0
+   ld b, 0
    ld a, 3
    ret
.ENDS

; DIAGONAL WALKING, for ld a,(Ctrl_1_held) at the start of a step (here in bank 1: PassTest reads the
; map through slot 2). The game moves up / down when that bit is set and the way is free, else
; sideways; with two directions held every other step goes sideways, if the game's own test says that
; way is free: a staircase of whole cells.
.SECTION "stub_diag_step" FREE
Stub_DiagStep:
    ld a, FAR_DIAG
    call Stub_Far                    ; Z = no sideways step to try, else A = 6 (left) / 8 (right)
    jr z, +
    push bc
    ld b, a
    ld a, ($FFFF)
    ld c, a
    ld a, b
    call PassTest                    ; NZ = blocked: up / down now, sideways the next time
    ld a, c
    ld ($FFFF), a
    pop bc
    ld a, 1
    jr z, ++
    xor a
    ld (DiagTurn), a
    jr +
++  ld (DiagSide), a
+   ld a, (DiagSide)
    or a
    ld a, (Ctrl_1_held)
    ret z
    and $FC                          ; left / right only
    ret
.ENDS

; HOVERCRAFT ON LAND. Stub_HoverAttr, for call TileAttr before the hovercraft's and $0A (bits 1, 3:
; land, town): with the option a tile that is free on foot (bit 0 clear) does not block it either.
; Stub_HoverBoard, for call WaterSearch: where there is no water next to the party, the option boards
; it on land, as the Land Rover.
.SECTION "stub_hover" FREE
Stub_HoverAttr:
    call TileAttr
    ld b, a
    ld a, (OptByte2)
    and OPT_HOVER
    jr z, +
    bit 0, b
    jr nz, +
    ld b, 0
+   ld a, b
    ret

Stub_HoverBoard:
    call WaterSearch
    ret z
    ld a, (OptByte2)
    and OPT_HOVER
    jp nz, RoverSearch
    or 1
    ret
.ENDS

; BUG FIXES: the Air Castle chest, for ld hl,(BattleMeseta)
.SECTION "stub_battle_chest" FREE
Stub_BattleChest:
    ld a, FAR_CHEST
    call Stub_Far
    ld hl, (BattleMeseta)
    ret
.ENDS

; WALK SPEED X1 / X2 / X4 (as the PC option): on foot 16 / 8 / 4 frames of 1 / 2 / 4 pixels per step,
; vehicles 8 / 4 / 4 frames of 2 / 4 / 4 pixels (X2 at most: the map engine draws a new tile column in
; two halves on two frames, so at 8 pixels per frame the top half would stay old). The followers'
; animation (its first frame, its timer) and their steps are scaled the same way, by the on-foot speed.
; X1 gives the game's own values. Here in bank 1: the walking code runs every frame.
.SECTION "stub_walk" FREE
WalkFrames:  .DB 15, 7, 3,  7, 3, 3      ; MoveCounter at the step's start: on foot, in a vehicle
WalkPixels:  .DB 1, 2, 4,   2, 4, 4      ; pixels per frame: on foot, in a vehicle
WalkTimer:   .DB 7, 3, 1                 ; the followers' animation timer

WalkPickVeh:                         ; A = byte WALK SPEED of the table at HL, 3 bytes further in a vehicle
    ld a, (VehicleType)
    or a
    jr z, WalkPick
    inc hl
    inc hl
    inc hl
WalkPick:                            ; A = byte WALK SPEED (0-2) of the table at HL; changes F, HL
    ld a, (OptByte2)
    and $03
    cp 3
    jr c, +
    xor a                            ; (not stored by the menu: as the original)
+   add a, l
    ld l, a
    jr nc, +
    inc h
+   ld a, (hl)
    ret

Stub_WalkFrames:                     ; A = MoveCounter = the step's frames - 1
    push hl
    ld hl, WalkFrames
    call WalkPickVeh
    ld (MoveCounter), a
    pop hl
    ret

Stub_WalkPixels:                     ; DE = pixels per frame, A = VehicleType
    push hl
    ld hl, WalkPixels
    call WalkPickVeh
    ld e, a
    ld d, 0
    ld a, (VehicleType)
    pop hl
    ret

Stub_WalkAnim:                       ; Z = MoveCounter 0, else carry = the step's first frame
    ld a, FAR_WALK_ANIM
    jp Stub_Far

Stub_WalkAnimTimer:                  ; ld (iy+$0E),7
    push hl
    ld hl, WalkTimer
    call WalkPick
    ld (iy+$0E), a
    pop hl
    ret

Stub_WalkFollowX:                    ; A = 0 left, 1 right: (iy+2) -/+ pixels
    call WalkFollowStep
    add a, (iy+2)
    ld (iy+2), a
    ret

Stub_WalkFollowY:                    ; A = 2 up, 3 down: (iy+4) -/+ pixels
    sub 2
    call WalkFollowStep
    add a, (iy+4)
    ld (iy+4), a
    ret

WalkFollowStep:                      ; A = 0 -> -pixels, else +pixels (on foot); HL kept
    push hl
    push af
    ld hl, WalkPixels
    call WalkPick
    ld l, a
    pop af
    or a
    ld a, l
    pop hl
    ret nz
    neg
    ret
.ENDS

; DAMAGE OUT / IN -> Far_Damage in bank 32 (A in; A and the flags out, the other registers kept)
.SECTION "stub_damage" FREE
Stub_Damage:
    push bc
    ld b, a
    ld a, ($FFFF)
    push af
    ld a, :Far_Damage
    ld ($FFFF), a
    ld a, b
    call Far_Damage
    push af
    pop bc                           ; B = A, C = flags of the result
    pop af
    ld ($FFFF), a
    push bc
    pop af
    pop bc
    ret
.ENDS

; EXPERIENCE and MESETA: HL = the reward the battle setup computed (Far_StoreExp / Far_StoreMeseta in
; bank 32 scale and store it); it continues with pop hl, so A, the flags and HL are free.
.SECTION "stub_rewards" FREE
Stub_StoreMeseta:
    ld a, FAR_MESETA
    jp Stub_Far

Stub_StoreExp:
    ld a, FAR_EXP
    jp Stub_Far

; for call BattleSetup in the two random-battle paths: RandomBattle = 1 only while it runs (the setup
; can return before the rewards, when there is no enemy)
Stub_RandomBattle:
    ld a, 1
    ld (RandomBattle), a
    call BattleSetup
    push af
    xor a
    ld (RandomBattle), a
    pop af
    ret
.ENDS

; BATTLES: NORMAL = the original chance, DOUBLE = chance x 2 (255 at most), NONE = 0 (the random
; byte is never below it), HALF = (chance + 1) / 2; as the PC option at 200 / 0 / 50 %, rounded the
; same way. The map scales before the vehicle quarter, as the PC build scales the table.
.SECTION "stub_battles" FREE
Stub_MapRate:                        ; for ld b,(hl) ; ld a,(VehicleType)
    ld b, (hl)
    ld a, FAR_SCALE
    call Stub_Far
    ld b, a
    ld a, (VehicleType)
    ret

Stub_DungeonRate:                    ; for ld a,($C2E3) ; ld b,a
    ld a, (DungeonEncounterRate)
    ld b, a
    ld a, FAR_SCALE
    call Stub_Far
    ld b, a
    ret
.ENDS

; PAUSE on a map or in a dungeon: GAME = PLUS notes it (A is not 0 after the rrca), NORMAL pauses
.SECTION "stub_pause_plus" FREE
Stub_PausePlus:
    ld a, (OptByte0)
    rrca
    jp nc, PauseToggle
    jp PauseNote
.ENDS

; BC bytes from HL to DE with the cartridge RAM in slot 2 (for code in our banks: they are out of sight
; meanwhile, and this runs from the fixed bank)
.SECTION "stub_sram_copy" FREE
SramCopy:
    ld a, $08
    ld ($FFFC), a
    ldir
    jp SramDone
.ENDS

; an EXP sum over 65535 (CalculateExp, with the carry of the add): HL = 65535; carry = NORMAL, so the game's
; ret c skips the level check as it always did
.SECTION "stub_exp_cap" FREE
Stub_ExpCap:
    ld a, FAR_EXP_CAP
    jp Stub_Far
.ENDS

; FREE SHOPS, for or a ; sbc hl,de (HL = meseta, DE = price; A may be in use): YES = no subtraction
; and no borrow, so the price check passes and the game stores the meseta you had (as the PC
; option UNLIMITED MESETA).
.SECTION "stub_pay" FREE
Stub_Pay:
    push af
    ld a, (OptByte1)
    and $40
    jr nz, +
    pop af
    or a
    sbc hl, de
    ret
+   pop af
    or a
    ret
.ENDS


; =================================================================================================
; SOUND: PSG (the game's own driver, bank 12) or FM (the Japanese driver, FM_BANK, copied in from another
; ROM by the build tool). The three sound shims at $02E5 (update), $02ED (init) and $02F5 (mute) map the
; driver that $C000 names and jump into it: $C000 = 0 is the game's driver; $20 is FM, and as the Japanese
; driver reads its $C000 as "an FM unit is there" (nonzero), no other byte tells it. The setting is SndByte
; (bit 0); every update compares it with $C000, and a change mutes the driver that plays, switches the
; unit (port $F2) and starts the new one with the song that was playing. The shims are called from the
; interrupt (update) and from the main program; the drivers keep their own registers as before.
; =================================================================================================
.BANK 0 SLOT 0
.ORGA $02E5
.SECTION "shim_snd_update" OVERWRITE
    jp Snd_Update
.ENDS
.ORGA $02ED
.SECTION "shim_snd_init" OVERWRITE
    call SndMap
    jp $8000
.ENDS
.ORGA $02F5
.SECTION "shim_snd_mute" OVERWRITE
    call SndMap
    jp $801F
.ENDS

.BANK 1 SLOT 1
.SECTION "snd_map" FREE
SndMap:                              ; the playing driver's bank into slot 2 (12, or 12 + $20); A = the bank
    ld a, ($C000)
    add a, 12
    ld ($FFFF), a
    ret
.ENDS

.SECTION "snd_update" FREE
Snd_Update:
    ld a, (SndByte)
    and 1
    rrca
    rrca
    rrca                             ; A = $20 for FM, 0 for the game's driver
    ld hl, $C000
    cp (hl)
    call nz, Snd_Switch
    ld a, ($C004)
    ld hl, SndCmd
    cp (hl)
    jr z, +
    ld (hl), a
    ld a, FAR_SND_NOTE
    call Stub_Far
+   call SndMap
    cp 12
    jp z, $8043                      ; the game's driver
    jp $8052                         ; the Japanese one

Snd_Switch:                          ; the driver in $C000 stops, the one in SndByte starts (from the song it played)
    ld a, ($C004)
    push af
    call $02F5
    ld a, FAR_SND_SET
    call Stub_Far
    call $02ED
    pop bc                           ; B = the command in $C004 before: the init clears it
    ld a, (SndCmd)
    cp b
    jr z, +
    ld a, b                          ; a new one the game has just given (the start screen's music): keep it
    ld ($C004), a
    ret
+   ld a, (SndLast)
    or a
    ret z
    ld ($C004), a
    ret
.ENDS

; =================================================================================================
; MAP (the Pause menu's dungeon map, bank 34): the hooks in the fixed banks
; =================================================================================================
; The dungeon view (LABEL_6AED): A & $3F = the frame of a step's animation, 0 = the view at rest. At rest the
; cells it shows are noted (FAR_MAP_MARK), then on into the game's code for 0 (at $6AF0).
.BANK 1 SLOT 1
.ORGA $6AED                          ; and $3F ; jr nz,LABEL_6AFC
.SECTION "hook_map_view" OVERWRITE
    call Stub_View
    nop
.ENDS
; PlayerMenu_Save ($1D0E-$1D31): the game's copy of the block into the slot, written shorter, and the map's
; record goes with it. The used flag is still cleared before the copy and set after it, and the flags of
; LABEL_73A (Z = the slot was empty: the name entry) come back last, as in the game.
.BANK 0 SLOT 0
.ORGA $1D0E
.SECTION "hook_map_save" OVERWRITE
    push af
    push hl
    ld a, $08
    ld ($FFFC), a
    ld (hl), $00
    ld hl, $C300
    ld bc, $0400
    ldir
    pop hl
    ld (hl), $01
    ld a, $80
    ld ($FFFC), a
    ld a, FAR_MAP_SAVE
    call Stub_Far
    pop af
    nop
    nop
    nop
    nop
    nop
.ENDS
.BANK 1 SLOT 1
.SECTION "stub_map_view" FREE
Stub_View:
    and $3F
    jr z, +
    inc sp                           ; a frame of the animation: the game's jr nz
    inc sp
    jp $6AFC
+   ld a, FAR_MAP_MARK
    jp Stub_Far                      ; back to $6AF0 (A = 0 is not needed there)
.ENDS
; the second 16 KB of the cartridge RAM ($FFFC bit 2), where the map's records are, for code in our banks
.SECTION "stub_sram_rd" FREE
SramRd:                              ; B = the byte at HL with $FFFC = C ($08 the first page, $0C the second)
    ld a, c
    ld ($FFFC), a
    ld b, (hl)
    jp SramDone
.ENDS
.SECTION "stub_sram_or" FREE
SramOr:                              ; the byte at HL of the second page OR B
    ld a, $0C
    ld ($FFFC), a
    ld a, (hl)
    or b
    ld (hl), a
    jp SramDone
.ENDS
.SECTION "stub_call35" FREE
Call35:                              ; from MapDispatch (bank 34): on to bank 35 (C = the FAR_* id); Stub_Far puts the bank back
    ld a, :PlanetDispatch
    ld ($FFFF), a
    ld a, c
    jp PlanetDispatch
.ENDS
.SECTION "stub_sram_copy1" FREE
SramCopy1:                           ; BC bytes from HL to DE with the second page in slot 2
    ld a, $0C
    jp SramCopy + 2
.ENDS

; =================================================================================================
; Bank 32: the menu windows and the damage arithmetic (called through the stubs, bank 32 in slot 2)
; =================================================================================================
.BANK 32 SLOT 2

; --- A = MENU_* / FAR_* (from Stub_Far, bank 32 in slot 2) ----------------------------------------
.SECTION "far_menu" FREE
Far_Call:
    cp FAR_PAD                       ; (every frame: first)
    jp z, Far_Pad
    cp FAR_STATS
    jp z, StatsScreen
    cp FAR_TITLE_MENU
    jp z, Far_TitleMenu
    cp FAR_STATUS
    jp z, Far_Status
    cp FAR_STATUS_END
    jp z, Far_StatusEnd
    cp FAR_MSG_OPEN                  ; full names and the rest from there: bank 33
    jp nc, NameCall
    cp FAR_BATTLE_BEGIN
    jp z, Far_BattleBegin
    cp FAR_WALK_ANIM
    jp z, Far_WalkAnim
    cp FAR_SEEN_MAP
    jp z, Far_SeenMap
    cp FAR_SEEN_DNG
    jp z, Far_SeenDungeon
    cp MENU_FLY
    jp z, FlyMenu
    cp FAR_WARP
    jp z, Far_Warp
    cp FAR_COUNT
    jp z, Far_MenuCount
    cp FAR_ITEM_BOX
    jp z, Far_ItemBox
    cp FAR_ITEM_CLOSE
    jp z, Far_ItemClose
    cp FAR_ITEM_OPEN
    jp z, Far_ItemOpen
    cp FAR_ITEM_PICK
    jp z, Far_ItemPick
    cp FAR_DNG_BUTTON
    jp z, Far_DungeonButton
    cp FAR_BATTLE_OPEN
    jp z, Far_BattleOpen
    cp FAR_BATTLE_DRAW
    jp z, Far_BattleDraw
    cp FAR_BATTLE_CLOSE
    jp z, Far_BattleClose
    cp FAR_SPELL_OPEN
    jp z, Far_SpellOpen
    cp FAR_SPELL_CLOSE
    jp z, Far_SpellClose
    cp FAR_RUN
    jp z, NameCall                   ; (Far_RunAway: in bank 33, to make room here)
    cp FAR_CHEST
    jp z, NameCall                   ; (Far_CastleChest: in bank 33, to make room here)
    cp FAR_SHIP
    jp z, NameCall                   ; (Far_ShipDone: in bank 33, to make room here)
    cp FAR_EXP
    jp z, Far_StoreExp
    cp FAR_MESETA
    jp z, Far_StoreMeseta
    cp MENU_OPTIONS
    jp z, OptionsMenu
    cp FAR_PETRIFY
    jp z, NameCall                   ; (Far_Petrify: in bank 33, to make room here)
    cp FAR_MAGIC
    jp z, NameCall                   ; (Far_SpellCost: in bank 33, to make room here)
    cp FAR_TRAP
    jp z, NameCall                   ; (Far_ChestTrap: in bank 33, to make room here)
    cp FAR_DIAG
    jp z, NameCall                   ; (Far_DiagStep: in bank 33, to make room here)
    cp FAR_FACE
    jp z, NameCall                   ; (Far_DiagFace: in bank 33, to make room here)
    cp FAR_DOOR
    jp z, NameCall                   ; (Far_Door: in bank 33, to make room here)
.IFDEF HAS_FONT
    cp FAR_FONT
    jp z, Far_Font
.ENDIF
    cp MENU_CLOSE
    jr z, @close
    cp MENU_REDRAW
    jr z, @redraw
    call MenuHeight                  ; open: B = rows, HL = picture
    ld a, b
    ld (MenuShown), a
    ld a, c
    ld (MenuShownW), a
    push hl
    call SaveUnderMenu               ; one row per frame, as the game's windows
    pop hl
    ld de, $7842
    call CopyToVramAnimated
    ret
@redraw:
    call MenuHeight
    ld a, (MenuShownW)
    cp c
    jr nz, @resize
    ld a, (MenuShown)
    cp b
    jr z, +
@resize:
    push bc                          ; TELEPORT or FULL WORDS was switched: put the old background back,
    push hl                          ; save the new size
    ld a, (MenuShownW)
    ld c, a
    ld a, (MenuShown)
    ld b, a
    ld hl, MenuBuf
    ld de, $7842
    call CopyToVramNow
    pop hl
    pop bc
    ld a, b
    ld (MenuShown), a
    ld a, c
    ld (MenuShownW), a
    push bc
    push hl
    call SaveUnderMenu
    pop hl
    pop bc
+   ld de, $7842
    jp CopyToVramNow
@close:
    xor a                            ; (a PAUSE during the player menu is spent)
    ld (PauseReq), a
    ld a, (MenuShownW)
    ld c, a
    ld a, (MenuShown)
    ld b, a
    ld hl, MenuBuf
    ld de, $7842
    call CopyToVramAnimated
    ret

MenuHeight:                          ; B = the menu's rows, C = its bytes per row, HL = its picture
    ld a, (OptByte0)
    rrca
    jr c, +
    ld bc, MENU_ROWS_NORMAL << 8 | (MENU_W_SHORT * 2)
    ld hl, MenuPictureNormal         ; NORMAL: the game's window, five entries
    ret
+   ld a, (OptByte5)
    and WORDS_BIT
    jr nz, @full
    ld bc, MENU_ROWS << 8 | (MENU_W_SHORT * 2)
    ld hl, MenuPictureShort
    ld a, (OptByte5)
    and $03
    ret z
    ld b, MENU_ROWS_FLY
    ld hl, MenuPictureFlyShort
    ret
@full:
    ld bc, MENU_ROWS << 8 | (MENU_W * 2)
    ld hl, MenuPicture
    ld a, (OptByte5)
    and $03
    ret z
    ld b, MENU_ROWS_FLY
    ld hl, MenuPictureFly
    ret

SaveUnderMenu:                       ; B rows of C bytes under the menu -> MenuBuf
    ld de, $7842                     ; row 1, column 1
    ld hl, MenuBuf
    call CopyFromVram
    ret

; (CopyToVramAnimated starts with push bc: a `ld bc,n ; jp` to it would look to the PC recompiler like
; a jump with the continuation n pushed, so our code calls it.)
CopyToVramNow:                       ; HL = source, DE = VRAM write address, B rows of C bytes
.IFDEF HAS_FONT
    ld a, (OptByte4)                 ; small letters take longer a row than the screen takes to draw one:
    and $03                          ; start when the beam has passed the first row, so it stays ahead and
    cp 3                             ; the next picture shows the whole window, never capitals
    jr nz, +
    ld a, b
    cp 2
    call nc, WaitRowDrawn
+
.ENDIF
    di
-   push bc
    rst $08
    ld b, c
    ld c, $BE
--  outi
    jp nz, --
.IFDEF HAS_FONT
    ld a, FAR_ROW                    ; the row's letters (LETTERS), then DE on to the next row
    call Stub_Far
    ld a, (OptByte4)                 ; (so long with interrupts off would delay the frame's: let it in
    and $03                          ; between two rows)
    cp 3
    jr nz, +
    ei
    nop
    di
+
.ELSE
    ex de, hl
    ld bc, $0040
    add hl, bc
    ex de, hl
.ENDIF
    pop bc
    djnz -
    ei
    ret

.IFDEF HAS_FONT
WaitRowDrawn:                        ; DE = a VRAM write address: waits until the beam has left its row
    push hl
    ld a, e
    rlca
    rlca
    and $03
    ld l, a
    ld a, d
    and $07
    add a, a
    add a, a
    or l                             ; the screen row
    add a, a
    add a, a
    add a, a
    add a, 8                         ; the line below it
    ld l, a
-   in a, ($7E)
    cp l
    jr nz, -
    pop hl
    ret
.ENDIF
.ENDS

; DAMAGE OUT / IN, for add a,(ix+1) with A = 256 - damage and IX = the target's record: the party
; $C400-$C43F (DAMAGE IN), the enemies $C440-$C4BF (DAMAGE OUT). X2 ... X10 = damage x N, 255 at
; most; X0.5 = half, rounded up (a hit of 1 stays 1); X0 leaves the HP as it is (A = HP, carry set:
; the game stores it). Then the game's own `jr c` / 0 HP handling follows.
.BANK 33 SLOT 2
.SECTION "far_damage" FREE
Far_Damage:
    or a
    jr z, @orig                      ; (no damage byte: as the original)
    push hl
    push bc
    ld c, a                          ; C = 256 - damage
    push ix
    pop hl
    ld a, h
    cp $C4
    jr nz, @plain
    ld a, (OptByte1)
    ld b, a
    ld a, l
    cp $40
    jr c, @in
    cp $C0
    jr nc, @plain
    ld a, b                          ; an enemy: DAMAGE OUT
    jr @have
@in:
    ld a, (OptByte2)                 ; the party: INFINITE LIFE, else DAMAGE IN
    and OPT_LIFE
    jr nz, @none
    ld a, b
    rrca
    rrca
    rrca
@have:
    and $07
    jr z, @plain                     ; X1
    cp MULT_X0
    jr z, @none
    cp MULT_HALF
    jr z, @half
    ld l, a
    ld h, 0
    push de
    ld de, DamageFactors
    add hl, de
    pop de
    ld b, (hl)                       ; B = the factor
    ld a, c
    neg
    ld c, a                          ; C = damage (1-255)
    xor a
-   add a, c
    jr c, +
    djnz -
    jr @apply
+   ld a, $FF                        ; 255 at most
    jr @apply
@half:
    ld a, c
    neg
    srl a
    adc a, 0                         ; (damage + 1) / 2
@apply:
    neg
    pop bc
    pop hl
    add a, (ix+1)
    ret
@none:
    pop bc
    pop hl
    ld a, (ix+1)
    add a, 0                         ; Z = HP already 0
    scf
    ret
@plain:
    ld a, c
    pop bc
    pop hl
@orig:
    add a, (ix+1)
    ret

DamageFactors:                       ; by stored value, below X0
    .DB 1, 2, 4, 6, 8, 10
.ENDS
.BANK 32 SLOT 2

; INFINITE LIFE, petrification: Z = stopped, as by Odin's Mirror Shield (the game's own test)
.BANK 33 SLOT 2
.SECTION "far_infinite" FREE
Far_Petrify:
    ld a, (OptByte2)
    and OPT_LIFE
    jr z, +
    xor a
    ret
+   ld a, (Odin)
    or a
    jr z, +
    ld a, (Odin + $0C)               ; his shield
    cp $1F                           ; the Mirror Shield
    ret
+   or 1
    ret

; INFINITE MAGIC: DE = the character's MP, A = MP - cost with the carry of the subtraction, as the
; end of LABEL_1B87; YES: A = MP (the caller stores it), carry still set when the MP is too low.
; HL = the spell's cost.
Far_SpellCost:
    ld a, ($C267)                    ; the character
    add a, a
    add a, a
    add a, a
    add a, a
    ld de, Alis + 2
    add a, e
    ld e, a
    ld a, (OptByte2)
    and OPT_MAGIC
    jr nz, +
    ld a, (de)
    sub (hl)
    ret
+   ld a, (de)
    cp (hl)
    ret

; INFINITE LIFE, a chest: Z = no trap ($3D = none, as the game's own test)
Far_ChestTrap:
    ld a, (OptByte2)
    and OPT_LIFE
    jr z, +
    xor a
    ret
+   ld a, ($C80F)
    cp $3D
    ret
.ENDS
.BANK 32 SLOT 2

.SECTION "far_name_entry" FREE         ; the name screen shows capitals, J ; " too: under LOWERCASE their
Far_NameEntry:                        ; tiles hold small letters, so it gets Pristine's capitals
    call Moved_LoadNameEntry
.IFDEF HAS_FONT
    ld a, (OptByte4)
    and $03
    cp 3
    ret nz
    ld a, 1
    jp ShowFont
.ELSE
    ret
.ENDIF
.ENDS
.IFDEF HAS_FONT
.SECTION "far_font" FREE
Far_Font:
    ld a, 3                          ; a text screen: a sentence starts
    ld (CapState), a
    ld a, (OptByte4)
    and $03
    jr z, +
    call LoadNewFont
    xor a                            ; Z: nothing left to load
    ret
+   ld hl, GameFont                  ; NZ: the game's own load (its bank is in slot 2 again by then)
    ld de, $5800
    or 1
    ret

ShowFont:                            ; A = FONT, chosen in the OPTIONS window; keeps BC
    or a
    jr nz, LoadNewFont
    push bc
    ld hl, GameFontCopy              ; the game's own is in bank 16, out of reach from here
    ld de, $5800
    call LoadTiles                   ; (bank 0, switches no banks)
    pop bc
    ret

LoadNewFont:                         ; font A: 1, 2 into the letters' tiles $C0-$EB; 3 also into $EC-$FF
    cp 3
    jp z, Stub_LowerFont
    push bc                          ; (keeps BC)
    ld b, FONT_TILES
    ld hl, NewFont1
    cp 2
    jr nz, +
    ld hl, NewFont2
+
    ld de, $5800
-   push bc
    di
    rst $08                          ; VRAM write address DE
    ld bc, $20BE                     ; 32 bytes to the data port
--  outi
    jr nz, --                        ; 28 cycles a byte: safe with the display on
    ei
    ld bc, $0020
    ex de, hl
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    pop bc
    ret
.ENDS
.ENDIF

; DIAGONAL WALKING: Z = the step is as the game's (one direction held, or the up / down step's turn),
; NZ = try A = 6 (left) / 8 (right). Keeps HL.
.BANK 33 SLOT 2
.SECTION "far_diagonal" FREE
Far_DiagStep:
    xor a
    ld (DiagSide), a
    ld a, (OptByte2)
    and OPT_DIAG
    jr z, @off
    ld a, (Ctrl_1_held)
    and $03
    jr z, @off
    ld a, (Ctrl_1_held)
    and $0C
    jr z, @off
    ld a, (DiagTurn)
    xor 1
    ld (DiagTurn), a
    ret z
    ld a, (Ctrl_1_held)
    and $04                          ; left
    ld a, 6
    jr nz, +
    ld a, 8
+   or a
    ret
@off:
    xor a
    ld (DiagTurn), a
    ret

; for ld a,(Ctrl_1_held) ; and $0F: on a sideways step with two directions still held, the leader
; faces sideways
Far_DiagFace:
    ld a, (DiagSide)
    or a
    jr z, @pad
    ld a, (Ctrl_1_held)
    and $03
    jr z, @pad
    ld a, (Ctrl_1_held)
    and $0C
    ret nz
@pad:
    ld a, (Ctrl_1_held)
    and $0F
    ret
.ENDS
.BANK 32 SLOT 2

; EXPERIENCE and MONEY x1 / 2 / 4 / 6 / 8 / 10 / 25 / 50 / 100 (65535 at most, as the game's own
; 16-bit values), x0 or x0.5, for ld (CurrentBattle_EXPReward),hl / ld (BattleMeseta),hl with HL =
; the reward; only in random battles (RandomBattle), the set battles keep theirs. Meseta 0 is a
; battle without a chest (unless the enemy drops an item), as in the original. X0.5 carries the
; half to the next reward, so two rewards of 1 give 1. Keeps DE.
.SECTION "far_rewards" FREE
Far_StoreExp:
    ld bc, HalfExp
    ld a, (RandomBattle)
    or a
    ld a, (OptByte3)
    call nz, ScaleReward
    ld (CurrentBattle_EXPReward), hl
    ret

Far_StoreMeseta:
    ld bc, HalfMeseta
    ld a, (RandomBattle)
    or a
    ld a, (OptByte3)
    rrca
    rrca
    rrca
    rrca
    call nz, ScaleReward
    ld (BattleMeseta), hl
    ret

RewardFactors:
    .DB 1, 2, 4, 6, 8, 10, 25, 50, 100, 0

ScaleReward:                         ; HL x the factor of value A bits 0-3 (65535 at most); BC = the
    and $0F                          ; reward's carried half; keeps DE
    cp N_REWARD
    ret nc                           ; (not stored by the menu: as the original)
    cp REW_HALF
    jr z, @half
    push de
    ex de, hl                        ; DE = the reward
    ld l, a
    ld h, 0
    push de
    ld de, RewardFactors
    add hl, de
    pop de
    ld a, (hl)                       ; A = the factor
    ld hl, 0
    ld b, 8                          ; shift and add, highest bit first (Stub_Far keeps BC)
-   add hl, hl
    jr c, @max
    rla
    jr nc, +
    add hl, de
    jr c, @max
+   djnz -
    pop de
    ret
@max:
    ld hl, $FFFF
    pop de
    ret
@half:                               ; (reward + carried half) / 2, the remainder is carried on
    push de
    ld a, (bc)
    ld e, a
    ld d, 0
    add hl, de                       ; 17 bits: rr h takes the carry in
    rr h
    rr l
    ld a, d
    rla
    ld (bc), a
    pop de
    ret
.ENDS

; RUN AWAY. Z = the party gets away, NZ = "... BLOCKS YOUR RETREAT." NORMAL is the game's own test
; (a random byte below the enemy's chance, and in a random dungeon battle an open cell behind or
; beside the party); ALWAYS gets away, except from the five bosses with chance 0 (the game never lets
; the party flee them, the Escaper item neither), which keep the game's test.
.BANK 33 SLOT 2
.SECTION "far_run_away" FREE
Far_RunAway:
    ld a, (OptByte2)
    and OPT_RUN
    jr z, @test
    ld a, (RunChance)
    or a
    jr nz, @away
@test:
    ld a, (RunChance)
    ld b, a
    call UpdateRNGSeed
    cp b
    jr nc, @blocked
    ld a, (InteractionType)
    or a
    jr nz, @away
    call RetreatBlocked
    ret
@away:
    xor a
    ret
@blocked:
    ld a, 1
    or a
    ret
.ENDS
.BANK 32 SLOT 2

; AUTO UNLOCK DOORS: Z = open the door ahead, A = what the game's open routine takes (2 = unlocked, as the
; original; 3 = dungeon key door, 4 = magically sealed door, as the key items set $C2D8); NZ = no door to
; open. The keys are not used up, as in the game.
.BANK 33 SLOT 2
.SECTION "far_door" FREE
Far_Door:
    ld b, 1
    call CellAhead                   ; (switches no banks)
    ld b, 2
    cp 4
    jr z, @open
    ld c, a
    ld a, (OptByte4)
    and OPT_DOORS
    jr z, @no
    ld a, c
    ld d, ITEM_DUNGEONKEY            ; D, E = the keys that open this door
    ld e, ITEM_MIRACLEKEY
    ld b, 3
    cp 5
    jr z, @keys
    ld d, ITEM_MIRACLEKEY
    ld b, 4
    cp 6
    jr nz, @no
@keys:
    ld a, (InventoryCount)
    or a
    jr z, @no
    ld c, a
    ld hl, Inventory
-   ld a, (hl)
    cp d
    jr z, @open
    cp e
    jr z, @open
    inc hl
    dec c
    jr nz, -
@no:
    or 1
    ret
@open:
    ld a, b
    cp a                             ; Z
    ret
.ENDS
.BANK 32 SLOT 2

; BUG FIXES, both found by the PS retranslation (PSRP) and redone here.
; The Air Castle: leaving it needs the Laerma nuts with Myau alive, else Alis's Fly, Noah's Rise or a
; TranCarpet, and there is no inn up there. If none of them is left, the chest of the Lassic battle,
; or of any later battle at the castle, holds a TranCarpet (the game's own chest texts and full-
; inventory prompt follow). Keeps DE.
.BANK 33 SLOT 2
.SECTION "far_castle_chest" FREE
Far_CastleChest:
    ld a, (OptByte2)
    and OPT_FIXES
    ret z
    ld a, (BattleEnemy)
    cp $48                           ; Lassic
    jr z, @castle
    ld a, (LassicBeaten)
    or a
    ret z
    ld a, (MapNumber)
    cp $17
    jr z, @castle
    ld a, (DungeonNumber)
    sub $35
    cp 5
    ret nc
@castle:
    ld a, (Myau)
    rrca
    ret c                            ; Myau alive: the nuts
    ld a, (Alis)
    rrca
    jr nc, +
    ld a, (Alis + $0F)
    cp 2
    jr c, +
    ld a, (Alis + 2)
    cp 8
    ret nc                           ; Alis can cast Fly
+   ld a, (Noah)
    rrca
    jr nc, +
    ld a, (Noah + $0F)
    cp 5
    jr c, +
    ld a, (Noah + 2)
    cp 12
    ret nc                           ; Noah can cast Rise
+   ld a, (InventoryCount)
    cp 25
    jr c, +
    ld a, 24
+   or a
    jr z, @give
    ld b, a
    ld hl, Inventory
-   ld a, (hl)
    cp ITEM_TRANCARPET
    ret z
    inc hl
    djnz -
@give:
    ld a, ITEM_TRANCARPET
    ld (BattleChestItem), a
    ret
.ENDS
.BANK 32 SLOT 2

; The ship: when the Luveno is finished the spaceports close, so with Paseo (Motavia) as the last
; church, Fly or a TranCarpet would leave the party on Motavia and the ship on Palma. The last church
; becomes Camineet's. Then the game's own ld a,7 ; ld (ShipProgress),a.
.BANK 33 SLOT 2
.SECTION "far_ship_done" FREE
Far_ShipDone:
    ld a, (OptByte2)
    and OPT_FIXES
    jr z, +
    ld a, (LastChurch)
    cp 4
    jr nz, +
    ld a, 1
    ld (LastChurch), a
+   ld a, 7
    ld (ShipProgress), a
    ret
.ENDS
.BANK 32 SLOT 2


; one option: label (18 characters, less when the values are wider than OPT_VALUE), settings byte, shift,
; mask, number of values, value width, value texts (by stored value)
.MACRO OPTION ARGS label, byte, shift, mask, count, values, width
    .DW label
    .DW byte
    .IF NARGS == 7
    .DB shift, mask, count, width
    .ELSE
    .DB shift, mask, count, OPT_VALUE
    .ENDIF
    .DW values
.ENDM
.DEFINE OPT_SIZE 10

.SECTION "options_data" FREE
OptionTable:                         ; page 1 MULTIPLIERS: GAME (on the start screen), EXPERIENCE ...
    OPTION TxtGame,    OptByte0, 0, $01, 2, ValGame
    OPTION TxtExp,     OptByte3, 0, $0F, N_REWARD, ValReward
    OPTION TxtMoney,   OptByte3, 4, $0F, N_REWARD, ValReward
    OPTION TxtDmgOut,  OptByte1, 0, $07, 8, ValMult
    OPTION TxtDmgIn,   OptByte1, 3, $07, 8, ValMult
                                     ; page 2 TRAVEL (BATTLES stays here: with GAME the first page would have 6 rows)
    OPTION TxtWalk,    OptByte2, 0, $03, 3, ValWalk
    OPTION TxtBattles, OptByte0, 6, $03, 4, ValBattles
    OPTION TxtTeleport, OptByte5, 0, $03, 3, ValTeleport, 8
                                     ; page 3 HELPERS
    OPTION TxtAuto,    OptByte1, 7, $01, 2, ValNoYes
    OPTION TxtRun,     OptByte2, 2, $01, 2, ValRun
    OPTION TxtDiag,    OptByte2, 6, $01, 2, ValNoYes
    OPTION TxtHover,   OptByte2, 7, $01, 2, ValNoYes
    OPTION TxtDoors,   OptByte4, 2, $01, 2, ValNoYes
                                     ; page 4 CHEATS
    OPTION TxtLife,    OptByte2, 4, $01, 2, ValNoYes
    OPTION TxtMagic,   OptByte2, 5, $01, 2, ValNoYes
    OPTION TxtShops,   OptByte1, 6, $01, 2, ValNoYes
    OPTION TxtReveal,  OptByte0, 2, $01, 2, ValReveal     ; MAP: SEEN = what you explored, ALL = everything
    OPTION TxtAddItem, OptByte0, 1, $01, 1, ValBlank      ; button 2: the item list (no value of its own)
                                     ; page 5 FIXES
    OPTION TxtFixes,   OptByte2, 3, $01, 2, ValNoYes
                                     ; page 6 SOUND TEST (start screen only)
    OPTION TxtSong,    SndTestSong, 0, $FF, 20, 0         ; (values 0 = shown as the number 01-20)
    OPTION TxtEffect,  SndTestEff, 0, $FF, 53, 0         ; (01-53)
    OPTION TxtStop,    SndTestSong, 0, $00, 1, ValBlank     ; button 2: all sound off (no value)
    OPTION TxtSound,   SndByte, 0, $01, 2, ValSound
                                     ; page 7 OTHER
.IFDEF HAS_FONT
    OPTION TxtFont,    OptByte4, 0, $03, 3, ValFont, 9    ; 3 = PRISTINE with LETTERS = SMALL
    OPTION TxtLetters, OptByte4, 1, $01, 2, ValLetters, 8  ; FONT's bit 1, with PRISTINE (bit 0) only
.ENDIF
    OPTION TxtWords,   OptByte5, 4, $01, 2, ValNoYes
    OPTION TxtSound,   SndByte, 0, $01, 2, ValSound      ; only with the FM driver in the ROM (OptHidden)
    OPTION TxtDefaults, OptByte0, 1, $01, 1, ValBlank    ; button 2: "SET DEFAULTS?" (no value of its own)

PageStart:  .DB 1, 5, 8, 13, 18, 19, 23, N_OPT   ; the first option of each page, and the end of the last (the
                                         ; start screen's first page starts with GAME, option 0)
PageTitle:  .DW TxtMult, TxtTravel, TxtHelp, TxtCheats, TxtFixesPage, TxtSoundTest, TxtOther
TxtSoundTest: .DB 12
            .ASC " SOUND TEST "
TxtOther:   .DB 7
            .ASC " OTHER "
TxtFixesPage: .DB 7
            .ASC " FIXES "
TxtMult:    .DB 13                  ; in the top frame: length, text
            .ASC " MULTIPLIERS "
TxtTravel:  .DB 8
            .ASC " TRAVEL "
TxtHelp:    .DB 9
            .ASC " HELPERS "
TxtCheats:  .DB 8
            .ASC " CHEATS "
TxtPalma:   .DB 7
            .ASC " PALMA "
TxtMotavia: .DB 9
            .ASC " MOTAVIA "
TxtDezoris: .DB 9
            .ASC " DEZORIS "
TxtSpecial: .DB 9
            .ASC " SPECIAL "
TxtFly:     .DB 10
            .ASC " TELEPORT "
PlanetTitle: .DW TxtPalma, TxtMotavia, TxtDezoris, TxtSpecial
TxtNone:    .ASC "NO PLACES VISITED YET"

TxtExp:     .ASC "EXPERIENCE        "
TxtMoney:   .ASC "MONEY             "
TxtBattles: .ASC "BATTLES           "
TxtRun:     .ASC "RUN AWAY          "
TxtDmgOut:  .ASC "DAMAGE OUT        "
TxtDmgIn:   .ASC "DAMAGE IN         "
TxtWalk:    .ASC "WALK SPEED        "
TxtLife:    .ASC "INFINITE LIFE     "
TxtMagic:   .ASC "INFINITE MAGIC    "
TxtShops:   .ASC "FREE SHOPS        "
TxtDoors:   .ASC "AUTO UNLOCK DOORS "
TxtFixes:   .ASC "BUG FIXES         "
TxtAuto:    .ASC "AUTO BATTLE       "
TxtDiag:    .ASC "DIAGONAL WALKING  "
TxtHover:   .ASC "HOVERCRAFT ON LAND"
TxtFont:    .ASC "FONT              "
TxtLetters: .ASC "LETTERS           "
ValLetters: .ASC "CAPITALS", "   SMALL"
TxtSound:   .ASC "SOUND             "
ValSound:   .ASC "   PSG", "    FM"
TxtWords:   .ASC "FULL WORDS        "
TxtAddItem: .ASC "ADD ITEM          "
TxtReveal:  .ASC "MAP REVEAL        "
ValReveal:  .ASC "  SEEN", "   ALL"
TxtSong:    .ASC "SONG              "
TxtEffect:  .ASC "EFFECT            "
TxtStop:    .ASC "STOP              "
TxtTeleport: .ASC "TELEPORT          "
TxtGame:    .ASC "GAME              "
TxtDefaults: .ASC "SET DEFAULTS      "
ValGame:    .ASC "NORMAL", "  PLUS"
ValBlank:   .ASC "      "
ValTeleport: .ASC "     OFF", " VISITED", "     ALL"
ValFont:    .ASC "  DEFAULT", " PRISTINE", "  POLARIS"
TxtPage:    .ASC "PAGE"                  ; the last row: <PAGE>
.DEFINE DEF_COL  (OPT_W - 14) / 2       ; (whole cells: WLA does not round)
TxtAsk:     .ASC "SET DEFAULTS?"
TxtNo:      .ASC "     NO      "
TxtYes:     .ASC "     YES     "
TxtBlank:   .ASC "             "

; the original first, then upward, the values below it last: Right goes up, Left goes down, and the
; list wraps round, so the original sits between the two directions
ValMult:    .ASC "    X1", "    X2", "    X4", "    X6", "    X8", "   X10", "    X0", "  X0.5"
ValReward:  .ASC "    X1", "    X2", "    X4", "    X6", "    X8", "   X10", "   X25", "   X50"
            .ASC "  X100", "    X0", "  X0.5"
ValNoYes:   .ASC "    NO", "   YES"
ValBattles: .ASC "NORMAL", "DOUBLE", "  NONE", "  HALF"
ValRun:     .ASC "NORMAL", "ALWAYS"
ValWalk:    .ASC "    X1", "    X2", "    X4"
.ENDS

.SECTION "options_menu" FREE
OptionsMenu:
    ld a, (PauseMenu)                ; in this window PAUSE is SET DEFAULTS: only noted
    ld (OptPauseSave), a
    ld a, 1
    ld (PauseMenu), a
    xor a
    ld (PauseReq), a
    ld hl, OptBuf                    ; save what the window covers
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyFromVram
    xor a
    ld (OptRow), a
    ld (OptPage), a
    ld (OptBlink), a
    ld de, OPT_VRAM                  ; draw it one row per frame, as the game's windows open
    call DrawPage

@loop:
    ld a, $08
    call WaitForVInt
    call DrawCursor
    ld a, (PauseReq)
    or a
    jr z, +
    xor a
    ld (PauseReq), a
    call AskDefaults
    jp @loop
+   ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: close
    jp nz, @close
    ld c, a
    and $03                          ; up / down: the page's options and the PAGE row, round
    jp z, @value
    ld a, FRAME_L                    ; take the cursor off the old row
    call PutCursorTile
    call PageCount
    ld b, a                          ; B = options on this page
@step:
    ld a, (OptRow)
    bit 0, c
    jr z, @down
    or a
    jr z, @toPage                    ; up from the first option
    cp OPT_PAGE
    jr z, @toLast
    dec a
    jr @move
@down:
    cp OPT_PAGE
    jr z, @toFirst
    inc a
    cp b
    jr c, @move
@toPage:
    ld a, OPT_PAGE
    jr @move
@toLast:
    ld a, b
    dec a
    jr @move
@toFirst:
    xor a
@move:
    ld (OptRow), a
    call SelOption
    call OptHidden
    jr z, @step                      ; hidden: on to the next row
    xor a
    ld (OptBlink), a                 ; the cursor shows at once on the new row
    jp @loop
@value:
    ld a, c
    and $2C                          ; left, right, button 2: change the value
    jp z, @loop
    ld a, (OptRow)
    cp OPT_PAGE
    jr z, @turn
    call SelOption
    cp OPT_DEFAULTS
    jr nz, +
    bit 5, c                         ; SET DEFAULTS: button 2 asks
    jp z, @loop
    call AskDefaults
    jp @loop
+   cp OPT_ADDITEM
    jr nz, +
    bit 5, c                         ; ADD ITEM: button 2 opens the list
    jp z, @loop
    call AddItemMenu
    jp @loop
+   cp OPT_SONG
    jr c, @normal
    cp OPT_SOUND2
    jr nc, @normal                   ; (SOUND again: as on the TEXT page)
    bit 5, c
    jr nz, @play                     ; SOUND TEST: button 2 plays, Left / Right pick the number
    cp OPT_STOP
    jp z, @loop                      ; (nothing to turn on STOP)
    jr @normal
@play:                               ; A = SONG, EFFECT or STOP
    ld hl, SndTestSong
    ld b, $81                        ; songs $81-$94
    cp OPT_SONG
    jr z, +
    ld hl, SndTestEff
    ld b, $A0                        ; effects $A0-$D4
    cp OPT_EFFECT
    jr z, +
    ld a, $DA                        ; STOP: the driver's "stop all"
    jr @send
+   ld a, (hl)
    add a, b
@send:
    ld ($C004), a
    jp @loop
@normal:
    call OptionDesc                  ; IX = the option
    call GetValue                    ; A = value
    bit 2, c
    jr nz, @prev
    inc a                            ; right / button 2: the next value
    cp (ix+6)
    jr c, +
    xor a
    jr +
@prev:
    sub 1
    jr nc, +
    ld a, (ix+6)
    dec a
+   call SetValue
    call DrawValue
.IFDEF HAS_FONT
    call FontChanged
.ENDIF
    call AutoPlus
    jp @loop
@turn:                               ; on PAGE: left = the page before, else the next one
    ld a, (OptPage)
    bit 2, c
    jr nz, @before
    inc a
    cp N_RAWPAGE
    jr c, @skip
    xor a
    jr @skip
@before:
    or a
    jr nz, +
    ld a, N_RAWPAGE
+   dec a
@skip:
    cp PG_SOUNDTEST                  ; the sound test is on the start screen only: in game on past it
    jr nz, +
    ld b, a
    ld a, (TitleCtx)
    or a
    ld a, b
    jr nz, +
    bit 2, c
    jr nz, @back
    inc a
    jr +
@back:
    dec a
+   ld (OptPage), a
    ld de, OPT_VRAM                  ; title, rows and page number, one row per frame
    call DrawPage
    xor a
    ld (OptBlink), a
    jp @loop

@close:
    ld a, FRAME_L                    ; no cursor in the picture we put back
    call PutCursorTile
    ld hl, OptBuf                    ; put the background back, one row per frame
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyToVramAnimated
    ld a, (OptPauseSave)
    ld (PauseMenu), a
    xor a
    ld (PauseReq), a
    ld a, FAR_SND_SAVE               ; SOUND is kept apart from the game's options
    jp Stub_Far

; SET DEFAULTS (its row, or PAUSE in the window): "SET DEFAULTS?" NO / YES (button 2 chooses, button 1 or
; PAUSE = no). YES puts every option back to the original game's value. Then the page again, the cursor
; where it was.
AskDefaults:
    ld a, (OptRow)
    ld (OptRowSave), a
    ld de, DEF_TOP
    ld b, OPT_ROWS - 2
-   push bc
    ld a, b
    ld hl, TxtAsk
    cp OPT_ROWS - 2 - 3              ; rows 4, 7, 9 of the window have text
    jr z, +
    ld hl, TxtNo
    cp OPT_ROWS - 2 - 6
    jr z, +
    ld hl, TxtYes
    cp OPT_ROWS - 2 - 8
    jr z, +
    ld hl, TxtBlank
+   push de
    push hl
    call BuildBlankRow
    pop de                           ; the row's 13 letters
    ld hl, RowBuf + DEF_COL * 2
    ld b, 13
    call PutText
    pop de
    call DrawRow
    pop bc
    djnz -
    xor a
    ld (OptRow), a                   ; 0 = NO
@loop:
    ld a, CURSOR
    call @cursor
    ld a, $08
    call WaitForVInt
    ld a, (PauseReq)
    or a
    jr nz, @no
    ld a, (Ctrl_1_pressed)
    bit 4, a
    jr nz, @no
    bit 5, a
    jr nz, @chosen
    and $03
    jr z, @loop
    ld a, $C0
    call @cursor
    ld a, (OptRow)
    xor 1
    ld (OptRow), a
    jr @loop
@cursor:                             ; tile A left of the choice in OptRow
    push af
    ld a, (OptRow)
    ld de, DEF_TOP + 6 * 64 + (DEF_COL + 4) * 2
    or a
    jr z, +
    ld de, DEF_TOP + 8 * 64 + (DEF_COL + 4) * 2
+   pop af
    ld b, FRAME_ATTR_L
    cp $C0                           ; the blank is a font tile, the cursor a frame one
    jr nz, +
    ld b, $10
+   di
    push af
    rst $08
    pop af
    out ($BE), a
    push af
    pop af
    ld a, b
    out ($BE), a
    ei
    ret
@chosen:
    ld a, (OptRow)
    or a
    call nz, SetDefaults
@no:
    xor a
    ld (PauseReq), a
    ld (OptBlink), a
    ld a, (OptRowSave)
    ld (OptRow), a
    ld de, OPT_VRAM
    call DrawPage
    ret

SetDefaults:                         ; every option = 0 = the original; GAME stays as it is
    ld hl, OptByte0
    ld a, (hl)
    and PLUS_BIT
    ld (hl), a
    inc hl
    xor a
    ld b, 5
-   ld (hl), a
    inc hl
    djnz -
    ld hl, SndByte
    res 0, (hl)                      ; SOUND = PSG
.IFDEF HAS_FONT
    call LettersChanged              ; (FONT 0: the game's letters again)
.ENDIF
    ret

; the whole window (DE = its VRAM address): the top frame with the page's title, the page's options
; with blank rows between them, the PAGE row, the bottom frame; one row per frame
DrawPage:
    ld a, (OptPage)
    add a, a
    ld c, a
    ld b, 0
    ld hl, PageTitle
    add hl, bc
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call TopRows
    call PageCount
    ld b, a
    call SelPage                     ; A = the page's first option
    ld c, a
    add a, b
    ld (PageEnd), a
    ld a, c
    ld b, OPT_PAGE
@row:
    push bc
    push af
    push de                          ; DE = the next window row in VRAM
    ld hl, PageEnd
    cp (hl)
    jr nc, +
    call BuildOptionRow
    jr ++
+   call BuildBlankRow               ; (a shorter page)
++  pop de
    call DrawRow
    pop af
    pop bc
.IF OPT_SPACING == 2
    dec b
    jr z, @pageRow
    push bc                          ; a blank row between two options, as in the game's menus
    push af
    call BuildBlankRow
    call DrawRow
    pop af
    pop bc
    inc a
    jr @row
.ELSE
    inc a
    djnz @row
.ENDIF
@pageRow:
    ld a, (OptPage)
    inc a
    ld b, a                          ; B = the page's number: in game the SOUND TEST page is not counted
    ld a, (TitleCtx)
    or a
    jr nz, +
    ld a, b
    cp PG_SOUNDTEST + 2
    jr c, +
    dec b
+   call PageTotal
    ld c, a
    jp BottomRows

; A = the number of pages: the SOUND TEST page is there on the start screen only
PageTotal:
    ld a, (TitleCtx)
    add a, N_PAGE
    ret

; the rows below a page's entries: two blank rows, "<PAGE>" (our arrow tile, the left one mirrored), a
; blank row and the bottom frame with " B OF C " (DE = the VRAM row). Both 6 cells wide, centered.
BottomRows:
    push bc
    call LoadArrow
    call BuildBlankRow
    call DrawRow
    call BuildBlankRow
    call DrawRow
    call BuildBlankRow
    push de
    ld de, TxtPage
    ld hl, RowBuf + (PAGE_COL + 1) * 2
    ld b, 4
    call PutText
    ld hl, RowBuf + PAGE_COL * 2
    ld (hl), ARROW_TILE & $FF
    inc hl
    ld (hl), $11 | $02
    ld hl, RowBuf + (PAGE_COL + 5) * 2
    ld (hl), ARROW_TILE & $FF
    inc hl
    ld (hl), $11
    pop de
    call DrawRow
    call BuildBlankRow
    call DrawRow
    ld a, FRAME_BL
    ld b, FRAME_B
    ld c, FRAME_BR
    ld l, FRAME_ATTR_BOTTOM
    call BuildFrameRow
    pop bc
    push de
    ld hl, RowBuf + (PAGE_COL - 1) * 2
    ld a, $C0
    call PutChar
    ld a, b
    call PutNumber
    ld a, $C0
    call PutChar
    ld a, $D9                        ; O
    call PutChar
    ld a, $D0                        ; F
    call PutChar
    ld a, $C0
    call PutChar
    ld a, c
    call PutNumber
    ld a, $C0
    call PutChar
    pop de
    jp DrawRow

PutChar:                             ; tile A at HL, attribute $10
    ld (hl), a
    inc hl
    ld (hl), $10
    inc hl
    ret

PutNumber:                           ; A (0-99) at HL, one or two digits
    cp 10
    jr c, ++
    ld d, $C0                        ; "0" - 1
-   inc d
    sub 10
    jr nc, -
    add a, 10
    push af
    ld a, d
    add a, 0
    call PutChar
    pop af
++  add a, $C1                       ; "0"
    jp PutChar

; DE = the window's first row, HL = the title (length, text): the top frame and the blank row under it
TopRows:
    push hl
    ld a, FRAME_TL
    ld b, FRAME_H
    ld c, FRAME_TR
    ld l, FRAME_ATTR_TOP
    call BuildFrameRow
    pop hl
    push de
    ld b, (hl)
    inc hl
    ex de, hl
    ld hl, RowBuf + 2 * 2            ; after the corner and one piece of frame
    call PutText
    pop de
    call DrawRow
    call BuildBlankRow
    jp DrawRow

; A = the first option of the page shown (the start screen's first page: GAME, option 0)
SelPage:
    ld a, (OptPage)
    or a
    jr nz, PageEntry
    ld a, (TitleCtx)
    or a
    ld a, OPT_GAME
    ret nz
    xor a
PageEntry:                           ; A = PageStart[A]
    push hl
    push de
    ld e, a
    ld d, 0
    ld hl, PageStart
    add hl, de
    ld a, (hl)
    pop de
    pop hl
    ret

; A = the number of options on the page shown
PageCount:
    push bc
    call SelPage
    ld c, a
    ld a, (OptPage)
    inc a
    call PageEntry
    sub c
    pop bc
    ret

; the PAGE row's arrow, loaded here (bank 32); the item list's NEXT row loads it in bank 33
LoadArrow:
    ARROW_LOAD

; the start screen: another option than GAME makes the game PLUS (else it would not apply); the GAME row
; on the first page shows it at once
AutoPlus:
    ld a, (TitleCtx)
    or a
    ret z
    call SelOption
    or a                             ; (OPT_GAME)
    ret z
    cp OPT_SOUND                     ; (the sound is the console's, not a Plus feature)
    ret z
    cp OPT_SONG                      ; (nor is the sound test)
    jr c, +
    cp OPT_SOUND2 + 1
    ret c
+
    ld hl, OptByte0
    bit 0, (hl)
    ret nz
    set 0, (hl)
    ld a, (OptPage)
    or a
    ret nz
    ld a, (OptRow)
    push af
    xor a
    ld (OptRow), a
    call OptionDesc                  ; IX = GAME
    call GetValue
    call DrawValue
    pop af
    ld (OptRow), a
    ret

; A = the option under the cursor (not on the PAGE row)
SelOption:
    push bc
    call SelPage
    ld b, a
    ld a, (OptRow)
    add a, b
    pop bc
    ret

; A = the cursor's row on the page
SelRow:
    ld a, (OptRow)
    ret

; RowBuf = a frame row: A left corner, B middle, C right corner (tiles), L attribute
BuildFrameRow:
    ld ix, RowBuf
    ld (ix+0), a
    ld (ix+1), l
    ld a, b
    ld b, OPT_W - 2
-   ld (ix+2), a
    ld (ix+3), l
    inc ix
    inc ix
    djnz -
    ld (ix+2), c
    ld a, l
    or $02                           ; the right corner is the left one flipped
    ld (ix+3), a
    ret

; RowBuf = a row with only the frame
BuildBlankRow:
    ld hl, RowBuf
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    inc hl
    ld b, OPT_W - 2
-   ld (hl), $C0
    inc hl
    ld (hl), $10
    inc hl
    djnz -
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    ret

; RowBuf = option A's row: frame, label, value, frame
BuildOptionRow:
    push af
    call OptionDesc
    ld hl, RowBuf
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    inc hl
    ld e, (ix+0)
    ld d, (ix+1)
    ld a, OPT_W - 2
    sub (ix+7)
    ld b, a                          ; the name's room
    call PutText
    push hl
    call GetValue
    call ValueText                   ; DE = its text
    pop hl
    ld b, (ix+7)
    call PutText
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    pop af
    push af
    call OptHidden
    call z, BuildBlankRow            ; no small letters in this font, no FM driver: no row
    pop af
    ret

; Z = option A is not there: LETTERS with a font that has no small letters, SOUND with no FM
OptHidden:
.IFDEF HAS_FONT
    cp OPT_LETTERS
    jp z, LettersOn
.ENDIF
    cp OPT_ADDITEM
    jr nz, +++
    ld a, (TitleCtx)                 ; no items to add before a game: hidden on the start screen
    xor 1
    ret
+++ cp OPT_SOUND
    jr z, +
    cp OPT_SOUND2
    jr nz, ++
+   ld a, (SndByte)
    and $80
    ret
++  or 1
    ret

PutText:                             ; B characters from DE to HL as tile, attribute $10
-   ld a, (de)
    ld (hl), a
    inc hl
    ld (hl), $10
    inc hl
    inc de
    djnz -
    ret

DrawRow:                             ; RowBuf to the next window row (DE), one frame
    ld hl, RowBuf
    ld bc, 1 << 8 | (OPT_W * 2)
    call CopyToVramAnimated          ; DE moves on to the row below
    ret

; IX = the descriptor of option A
OptionDesc:
    push de
    ld e, a
    ld d, 0
    ld ix, OptionTable
    add ix, de
    add ix, de                       ; x 10 = x 2 + x 8
    sla e
    sla e
    sla e
    add ix, de
    pop de
    ret

; A = the stored value of option IX
GetValue:
    push bc
    ld l, (ix+2)
    ld h, (ix+3)
    ld a, (hl)
    ld b, (ix+4)
    inc b
    jr +
-   rrca
+   djnz -
    and (ix+5)
.IFDEF HAS_FONT
    call FontValue
.ENDIF
    pop bc
    ret

.IFDEF HAS_FONT
; NZ = LETTERS is there: FONT is PRISTINE (1, or 3 with small letters)
LettersOn:
    ld a, (OptByte4)
    and $01
    ret

; A = option IX's stored value -> the one shown: FONT 3 is PRISTINE
FontValue:
    ld c, a
    ld a, (ix+0)
    cp <TxtFont
    jr nz, +
    ld a, (ix+1)
    cp >TxtFont
    jr nz, +
    ld a, c
    cp 3
    ret nz
    ld a, 1
    ret
+   ld a, c
    ret

; after a change on the screen: FONT and LETTERS load their letters at once and set the case of everything
; on screen. FONT: the LETTERS row (the one below) comes or goes first, so it is never seen with the other
; font
FontChanged:
    call SelOption
    cp OPT_LETTERS
    jr z, LettersChanged
    cp OPT_FONT
    ret nz
    ld a, OPT_LETTERS
    call BuildOptionRow              ; (blank with no small letters in this font)
    ld a, (OptRow)
    inc a
    call DrawRowAt

; load the letters of the setting and set the case of what is on screen: to small letters after their tiles
; are there, to capitals before those go (no scan of the screen when there never were small ones)
LettersChanged:
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, ++
    ld a, (SmallSeen)
    or a
    jr z, +
    ld a, FAR_SCREEN
    call Stub_Far
+   ld a, (OptByte4)
    and $03
    jp ShowFont
++  ld (SmallSeen), a                ; (A = 3: not 0)
    call ShowFont
    ld a, FAR_SCREEN
    jp Stub_Far
.ENDIF

; store A as the value of option IX
SetValue:
    push bc
    push af
    ld b, (ix+4)
    ld c, (ix+5)                     ; C = mask << shift
    inc b
    jr +
-   rlca
    sla c
+   djnz -
    ld b, a                          ; B = value << shift
    ld l, (ix+2)
    ld h, (ix+3)
    ld a, c
    cpl
    and (hl)
    or b
    ld (hl), a
    pop af
    pop bc
    ret

; DE = the text ((ix+7) characters) of value A of option IX
ValueText:
    push hl
    push bc
    ld c, a
    ld a, (ix+9)
    or a
    ld a, c
    jr nz, +
    inc a                            ; no text list (SOUND TEST): the number A + 1, "    NN", in ListIdx
    ld b, 0
-   cp 10
    jr c, ++
    sub 10
    inc b
    jr -
++  ld c, a
    ld hl, ListIdx
    ld a, $C0
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld a, b
    add a, $C1                       ; (two digits always: 01)
    ld (hl), a
    inc hl
    ld a, c
    add a, $C1
    ld (hl), a
    ld de, ListIdx
    pop bc
    pop hl
    ret
+   ld e, (ix+7)
    ld d, 0
    ld hl, 0
    or a
    jr z, +
    ld b, a
-   add hl, de
    djnz -
+   ld e, (ix+8)
    ld d, (ix+9)
    add hl, de
    ex de, hl
    pop bc
    pop hl
    ret

; write the value of the cursor's option (A = value, IX = option) into the window at once
DrawValue:                           ; the cursor's row again (IX = its option), through the window copy
    push ix
    call SelOption
    call BuildOptionRow
    ld a, (OptRow)
    call DrawRowAt
    pop ix
    xor a
    ld (OptBlink), a                 ; the cursor shows at once
    ret

DrawRowAt:                           ; RowBuf to the page's row A
    ld de, OPT_VRAM + 2 * 64
    or a
    jr z, +
-   ld hl, OPT_SPACING * 64
    add hl, de
    ex de, hl
    dec a
    jr nz, -
+   jp DrawRow

; HL = VRAM write address of row A of the page (left frame column)
RowAddress:
.IF OPT_SPACING == 2
    add a, a
    cp OPT_PAGE * 2
    jr nz, +
    inc a                            ; the PAGE row: a blank row more above it
.ENDIF
+   add a, 2                         ; below the top frame and its blank row
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                       ; x 64
    ld de, OPT_VRAM
    add hl, de
    ret

; the cursor blinks as the game's (LABEL_2E62: 8 frames on, 8 frames off)
DrawCursor:
    ld a, (OptBlink)
    dec a
    and $0F
    ld (OptBlink), a
    bit 3, a
    ld a, CURSOR
    jr nz, PutCursorTile
    ld a, FRAME_L

PutCursorTile:                       ; tile A at the left frame of the cursor's row
    push af
    call SelRow
    call RowAddress
    ex de, hl
    pop hl                           ; H = tile
    di
    rst $08
    ld a, h
    out ($BE), a
    ei
    ret
.ENDS

; --- TELEPORT --------------------------------------------------------------------------------------
; The list: the OPTIONS window's layout with 5 places a page under the planet's name; up / down move
; (past the last row: the next page), left / right turn the page, button 2 goes there, button 1 closes.
; Places: N_PLACE records of PLACE_SIZE bytes (moved.inc), in planet order.
.DEFINE PLACE_SIZE 27                ; planet, map, y, x, floor, cell, facing, 20 name tiles

.SECTION "teleport_menu" FREE
FlyMenu:
    ld hl, OptBuf
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyFromVram
    call BuildList
    xor a
    ld (OptRow), a
    ld (OptPage), a
    ld (OptBlink), a
    ld de, OPT_VRAM
    call DrawList

@loop:
    ld a, $08
    call WaitForVInt
    ld a, (ListLen)
    or a
    call nz, DrawCursor
    ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: close
    jp nz, @close
    ld c, a
    ld a, (ListLen)
    or a
    jp z, @loop
    ld a, c
    and $2F
    jp z, @loop
    bit 5, c                         ; button 2: go
    jr nz, @go
    bit 2, c
    jr nz, @left
    bit 3, c
    jr nz, @right
    ld a, FRAME_L
    call PutCursorTile
    call ListCount
    ld b, a                          ; B = places on this page
    ld a, (OptRow)
    bit 0, c
    jr z, @down
    or a
    jr z, @upPage
    dec a
    jr @move
@down:
    inc a
    cp b
    jr c, @move
    call NextPage                    ; past the last row: the next page's first
    xor a
    ld (OptRow), a
    jr @draw
@upPage:
    call PrevPage
    call ListCount
    dec a
    ld (OptRow), a
    jr @draw
@move:
    ld (OptRow), a
    xor a
    ld (OptBlink), a
    jp @loop
@left:
    call PrevPage
    jr +
@right:
    call NextPage
+   xor a
    ld (OptRow), a
@draw:
    ld de, OPT_VRAM
    call DrawList
    xor a
    ld (OptBlink), a
    jp @loop
@go:
    call ListEntry                   ; A = the place under the cursor
    ld (WarpPlace), a
    ld a, 9                          ; the menu closes and takes the Fly path (Stub_Warp)
    ld ($C2D8), a
@close:
    ld a, (ListLen)
    or a
    jr z, +
    ld a, FRAME_L
    call PutCursorTile
+   ld hl, OptBuf
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyToVramAnimated
    ret

NextPage:
    ld a, (ListPages)
    ld b, a
    ld a, (OptPage)
    inc a
    cp b
    jr c, +
    xor a
+   ld (OptPage), a
    ret

PrevPage:
    ld a, (OptPage)
    or a
    jr nz, +
    ld a, (ListPages)
+   dec a
    ld (OptPage), a
    ret

; the list of places to show (VISITED: those with their bit set) and where its pages start
BuildList:
    xor a
    ld (ListLen), a
    ld (ListPages), a
    ld c, 0                          ; C = place number
    ld d, $FF                        ; D = the planet of the page being filled
    ld e, 0                          ; E = places on it
@next:
    ld a, (OptByte5)
    and $03
    cp TP_ALL
    jr z, +
    ld a, c
    call VisitedBit                  ; HL, B = the bit's byte and mask
    ld a, (hl)
    and b
    jr z, @skip
+   ld a, c
    call PlaceAddress
    ld a, (hl)                       ; its planet
    cp d
    jr nz, @newPage
    ld a, e
    cp OPT_PAGE
    jr c, @add
@newPage:
    ld a, (hl)
    ld d, a
    ld e, 0
    ld a, (ListPages)
    ld l, a
    ld h, 0
    push de
    ld de, PageAt
    add hl, de
    pop de
    inc a
    ld (ListPages), a
    ld a, (ListLen)
    ld (hl), a
@add:
    inc e
    ld a, (ListLen)
    ld l, a
    ld h, 0
    push de
    ld de, ListIdx
    add hl, de
    pop de
    ld (hl), c
    inc a
    ld (ListLen), a
@skip:
    inc c
    ld a, c
    cp N_PLACE
    jr c, @next
    ret

; A = places on the page shown (OptPage)
ListCount:
    push hl
    push de
    ld a, (OptPage)
    ld e, a
    ld d, 0
    ld hl, PageAt
    add hl, de
    ld e, (hl)                       ; E = its first
    inc a
    ld d, a
    ld a, (ListPages)
    cp d
    jr z, @last
    inc hl
    ld a, (hl)
    jr +
@last:
    ld a, (ListLen)
+   sub e
    pop de
    pop hl
    ret

; A = the place in row OptRow of the page shown
ListEntry:
    ld a, (OptRow)
    push hl
    push de
    ld d, a
    ld a, (OptPage)
    ld l, a
    ld h, 0
    ld a, d
    ld de, PageAt
    add hl, de
    add a, (hl)
    ld l, a
    ld h, 0
    ld de, ListIdx
    add hl, de
    ld a, (hl)
    pop de
    pop hl
    ret

; HL = the record of place A
PlaceAddress:
    push de
    ld e, a
    ld d, 0
    ld h, d
    ld l, e
    add hl, hl
    add hl, de                       ; x 3
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, hl                       ; x 24
    add hl, de                       ; x 27
    ld de, Places
    add hl, de
    pop de
    ret

; HL = the byte of place A's visited bit, B = its mask; changes A
VisitedBit:
    push de
    ld e, a
    and $07
    ld b, a
    ld a, e
    rrca
    rrca
    rrca
    and $1F
    ld e, a
    ld d, 0
    ld hl, Visited
    add hl, de
    ld a, 1
    inc b
    jr +
-   rlca
+   djnz -
    ld b, a
    pop de
    ret

MarkVisited:                         ; place A
    call VisitedBit
    ld a, (hl)
    or b
    ld (hl), a
    ret

; the window (DE = its VRAM address): the top frame with the planet, the page's places with blank rows
; between them, "< PAGE >", the page number in the bottom frame; one row per frame
DrawList:
    ld hl, TxtFly                    ; an empty list: " TELEPORT "
    ld a, (ListLen)
    or a
    jr z, @title
    ld a, (OptRow)                   ; else the planet of the page's first place
    push af
    xor a
    ld (OptRow), a
    call ListEntry
    call PlaceAddress
    ld a, (hl)
    add a, a
    ld c, a
    ld b, 0
    ld hl, PlanetTitle
    add hl, bc
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    pop af
    ld (OptRow), a
@title:
    call TopRows                     ; HL = the title
    ld c, 0                          ; C = the row on the page
@row:
    push bc
    push de
    ld a, (ListLen)
    or a
    jr z, @empty
    call ListCount
    ld b, a
    ld a, c
    cp b
    jr nc, @blank
    call BuildBlankRow
    ld a, (OptRow)
    push af
    ld a, c
    ld (OptRow), a
    call ListEntry
    call PlaceAddress
    ld bc, 7
    add hl, bc
    ex de, hl                        ; DE = the name
    pop af
    ld (OptRow), a
    ld hl, RowBuf + 2                ; after the frame
    ld b, 20
    call PutText
    jr @drawn
@empty:
    ld a, c
    or a
    jr nz, @blank
    call BuildBlankRow
    ld de, TxtNone
    ld hl, RowBuf + 2 * 2
    ld b, 21
    call PutText
    jr @drawn
@blank:
    call BuildBlankRow
@drawn:
    pop de
    call DrawRow
    pop bc
    inc c
    ld a, c
    cp OPT_PAGE
    jr z, @done
    push bc
    call BuildBlankRow
    call DrawRow
    pop bc
    jr @row
@done:
    ld a, (OptPage)                  ; "n OF m", both up to two digits
    inc a
    ld b, a
    ld a, (ListPages)
    ld c, a
    or a
    jr nz, +
    ld b, 0
+   jp BottomRows
.ENDS

; --- ADD ITEM (OPTIONS, HELPERS page, in game only) ------------------------------------------------
; The list over the OPTIONS window, as TELEPORT's: five items a page under the category's name, up / down
; move (past the last row: the next page), left / right turn the page, button 2 puts the item in the
; inventory (one per press; the title says ADDED, or FULL with all 24 places taken), button 1 closes and the options page
; comes back. All 64 items, in the game's order, which is by kind: weapons $01-$0F, armor $10-$18, shields
; $19-$20, vehicles $21-$23, items $24-$2C, quest items $2D-$40. Names: the game's, or FULL WORDS' own.
.DEFINE ITEM_MAX     24              ; the inventory's places ($C4C0-$C4D7)
.DEFINE N_ITEMPAGE   14
.DEFINE ItemMsg      OptRowSave      ; 1 = the title shows ITEM ADDED / INVENTORY FULL (not in use otherwise
                                     ; while this list is open)

.SECTION "additem_menu" FREE
AddItemMenu:
    ld a, (OptPage)
    push af
    ld a, (OptRow)
    push af
    xor a
    ld (OptRow), a
    ld (OptPage), a
    ld (OptBlink), a
    ld (ItemMsg), a
    ld a, N_ITEMPAGE
    ld (ListPages), a
    call DrawItems
@loop:
    ld a, $08
    call WaitForVInt
    call DrawCursor
    ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: close
    jp nz, @close
    ld c, a
    and $2F
    jp z, @loop
    ld a, (ItemMsg)
    or a
    jr z, +
    xor a                            ; the category's name comes back
    ld (ItemMsg), a
    push bc
    call ItemTitle
    pop bc
+   bit 5, c                         ; button 2: add
    jr nz, @add
    bit 2, c
    jr nz, @left
    bit 3, c
    jr nz, @right
    ld a, FRAME_L
    call PutCursorTile
    call ItemCount
    ld b, a                          ; B = items on this page
    ld a, (OptRow)
    bit 0, c
    jr z, @down
    or a
    jr z, @upPage
    dec a
    jr @move
@down:
    inc a
    cp b
    jr c, @move
    call NextPage                    ; past the last row: the next page's first
    xor a
    ld (OptRow), a
    jr @draw
@upPage:
    call PrevPage
    call ItemCount
    dec a
    ld (OptRow), a
    jr @draw
@move:
    ld (OptRow), a
    xor a
    ld (OptBlink), a
    jp @loop
@left:
    call PrevPage
    jr +
@right:
    call NextPage
+   xor a
    ld (OptRow), a
@draw:
    call DrawItems
    xor a
    ld (OptBlink), a
    jp @loop
@add:
    ld a, (OptRow)
    call ItemEntry                   ; A = the item
    ld e, a
    ld a, (InventoryCount)
    ld hl, TxtFull
    cp ITEM_MAX
    jr nc, +
    ld c, a
    ld b, 0
    ld hl, Inventory
    add hl, bc
    ld (hl), e
    inc a
    ld (InventoryCount), a
    ld hl, TxtAdded
+   ld a, 1
    ld (ItemMsg), a
    ld de, OPT_VRAM
    call TopRows
    xor a
    ld (OptBlink), a
    jp @loop
@close:
    xor a
    ld (PauseReq), a                 ; (a PAUSE pressed here is not SET DEFAULTS)
    ld (ItemMsg), a
    pop af
    ld (OptRow), a
    pop af
    ld (OptPage), a
    ld de, OPT_VRAM                  ; the options page again
    call DrawPage
    xor a
    ld (OptBlink), a
    ret

; A = the items on the page shown
ItemCount:
    push hl
    push de
    ld a, (OptPage)
    ld e, a
    ld d, 0
    ld hl, ItemPages
    add hl, de
    ld a, (hl)
    inc hl
    sub (hl)
    neg
    pop de
    pop hl
    ret

; A = the item in row A of the page shown (keeps the other registers)
ItemEntry:
    push hl
    push de
    ld e, a
    ld a, (OptPage)
    ld d, 0
    ld l, a
    ld h, d
    ld a, e
    ld de, ItemPages
    add hl, de
    add a, (hl)
    pop de
    pop hl
    ret

; the category's name in the top frame
ItemTitle:
    ld a, (OptPage)
    ld e, a
    ld d, 0
    ld hl, ItemTitleOf
    add hl, de
    ld a, (hl)
    add a, a
    ld e, a
    ld hl, ItemTitles
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld de, OPT_VRAM
    jp TopRows

; the window: the title, the page's items with blank rows between them, "< PAGE >", "n OF m"; one row per frame
DrawItems:
    call ItemTitle                   ; DE = the first row under it
    ld c, 0                          ; C = the row on the page
@row:
    push bc
    push de
    call BuildBlankRow
    call ItemCount
    ld b, a
    ld a, c
    cp b
    jr nc, +
    call ItemEntry
    call PutItemName
+   pop de
    call DrawRow
    pop bc
    inc c
    ld a, c
    cp OPT_PAGE
    jr z, @done
    push bc
    call BuildBlankRow
    call DrawRow
    pop bc
    jr @row
@done:
    ld a, (OptPage)
    inc a
    ld b, a
    ld c, N_ITEMPAGE
    jp BottomRows

; A = an item: its name at the start of RowBuf's text (in bank 33, which has the full names)
PutItemName:
    ld b, a
    ld a, FAR_ITEMNAME
    jp Stub_Far

; the first item of each page (and the end), the category of each page, the categories' names
ItemPages:   .DB 1, 6, 11, 16, 21, 25, 30, 33, 36, 41, 45, 50, 55, 60, 65
ItemTitleOf: .DB 0, 0, 0, 1, 1, 2, 2, 3, 4, 4, 5, 5, 5, 5
ItemTitles:  .DW TxtWeapons, TxtArmor, TxtShields, TxtVehicles, TxtUsable, TxtQuest
TxtWeapons:  .DB 9
             .ASC " WEAPONS "
TxtArmor:    .DB 7
             .ASC " ARMOR "
TxtShields:  .DB 9
             .ASC " SHIELDS "
TxtVehicles: .DB 10
             .ASC " VEHICLES "
TxtUsable:   .DB 7
             .ASC " ITEMS "
TxtQuest:    .DB 13
             .ASC " QUEST ITEMS "
TxtAdded:    .DB 7
             .ASC " ADDED "
TxtFull:     .DB 6
             .ASC " FULL "
.ENDS

; the jump (Stub_Warp, as the menu closes; the game has set GameMode_LoadMap). Returns HL = the record
; LABEL_787B takes: (map, y, x) = a town's landing, or the spot outside a dungeon's entrance, where the
; party comes out again. A dungeon also gets its floor, cell and facing, and GameMode_LoadDungeon.
.SECTION "far_warp" FREE
Far_Warp:
    ld a, ($C2D8)                    ; 9 = our list (8 = the Fly spell: HL = the game's record)
    cp 9
    ret nz
    ld a, (WarpPlace)
    call PlaceAddress
    inc hl                           ; map, y, x
    ld de, WarpRec
    ld bc, 3
    ldir
    ld a, (hl)                       ; floor ($FF = a town)
    cp $FF
    jr z, +
    ld ($C30D), a
    inc hl
    ld a, (hl)
    ld ($C30C), a
    inc hl
    ld a, (hl)
    ld ($C30A), a
    ld a, $0A
    ld (GameMode), a
+   ld hl, WarpRec
    ret
.ENDS

; --- the Pause menu --------------------------------------------------------------------------------
.SECTION "far_pause" FREE
Far_DungeonButton:                   ; Z = no button: the dungeon goes on
    call BattleOver
    ld a, (PauseReq)
    or a
    jr z, +
    call PlayerMenu                  ; (the Pause menu)
    xor a
    ret
+   ld a, (Ctrl_1_pressed)
    and $30
    ret

; STATS: a box for each character who has joined, over rows 0-17; button 1 or 2 or PAUSE ends it
StatsScreen:
    ld bc, STATS_ROWS << 8 | 64
    ld de, $7800
    ld hl, StatsBuf
    call CopyFromVram
    ld de, $7800
    ld c, 0                          ; C = the screen row
@row:
    push bc
    push de
    ld a, c                          ; StatRow = what the row showed
    call RowSaved
    ld de, StatRow
    ld bc, 64
    ldir
    pop de
    pop bc
    push bc
    push de
    ld a, c
    ld b, 0                          ; B = the box's row 0-8, A = the first character of the row
    cp BOX_H
    jr c, +
    sub BOX_H
    ld b, 2
+   ld c, a                          ; C = the row in the box, B = the left character
    ld hl, StatRow
    call BoxRow
    inc b
    ld hl, StatRow + BOX_W * 2
    call BoxRow
    pop de
    ld hl, StatRow
    ld bc, 1 << 8 | 64
    call CopyToVramAnimated          ; DE: the next row
    pop bc
    inc c
    ld a, c
    cp STATS_ROWS
    jr c, @row
@wait:
    ld a, $08
    call WaitForVInt
    ld a, (PauseReq)
    or a
    jr nz, +
    ld a, (Ctrl_1_pressed)
    and $30
    jr z, @wait
+   ld hl, StatsBuf
    ld de, $7800
    ld bc, STATS_ROWS << 8 | 64
    call CopyToVramAnimated
    ret

RowSaved:                            ; HL = the saved copy of screen row A
    ld h, a
    ld l, 0
    srl h
    rr l
    srl h
    rr l                             ; x 64
    ld de, StatsBuf
    add hl, de
    ret

; row C (0-8) of character B's box at HL (32 bytes of StatRow); nothing if not joined. Keeps BC.
BoxRow:
    ld a, ($C4F0)                    ; party size: characters 0 .. this have joined
    cp b
    ret c
    push bc
    push hl
    ld a, b
    add a, a
    add a, a
    add a, a
    add a, a
    ld e, a
    ld d, $C4                        ; DE = the record $C400 + 16 n
    push de
    pop ix
    ld a, c
    or a
    jr z, @top
    cp BOX_H - 1
    jr z, @bottom
    ld a, FRAME_L
    ld b, $C0
    ld c, FRAME_R
    ld e, FRAME_ATTR_L
    ld d, FRAME_ATTR_R
    call BoxFrame
    jr @text
@top:
    ld a, FRAME_TL
    ld b, FRAME_H
    ld c, FRAME_TR
    ld e, FRAME_ATTR_TOP
    ld d, FRAME_ATTR_TOP | 2
    call BoxFrame
    pop hl
    pop bc
    ret
@bottom:
    ld a, FRAME_BL
    ld b, FRAME_B
    ld c, FRAME_BR
    ld e, FRAME_ATTR_BOTTOM
    ld d, FRAME_ATTR_BOTTOM | 2
    call BoxFrame
    pop hl
    pop bc
    ret
@text:
    pop hl                           ; the box's left edge in StatRow
    pop bc
    push bc
    ld a, c
    cp 1
    jp z, @name
    cp 3
    jp z, @hp
    cp 4
    jp z, @mp
    cp 6
    jp z, @exp
    cp 7
    jp z, @next
    pop bc
    ret
@name:
    push hl
    ld a, b
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, TxtNames
    add hl, de
    ex de, hl
    pop hl
    push hl
    ld bc, 2 * 2
    add hl, bc
    ld b, 4
    call PutText
    pop hl
    push hl
    ld bc, 10 * 2
    add hl, bc
    ld de, TxtLevel
    ld b, 2
    call PutText
    pop hl
    ld de, 14 * 2
    add hl, de
    ex de, hl
    ld l, (ix+5)
    ld h, 0
    call PutDecimal
    pop bc
    ret
@hp:
    ld de, TxtHp
    ld b, (ix+1)
    ld c, (ix+6)
    jr @pair
@mp:
    ld de, TxtMp
    ld b, (ix+2)
    ld c, (ix+7)
@pair:                               ; "HP  182 OF 182"
    push bc
    push hl
    ld bc, 2 * 2
    add hl, bc
    ld b, 2
    call PutText
    pop hl
    push hl
    ld bc, 9 * 2
    add hl, bc
    ld de, TxtOf
    ld b, 2
    call PutText
    pop hl
    pop bc
    push hl
    push bc
    ld de, 7 * 2
    add hl, de
    ex de, hl
    ld l, b
    ld h, 0
    call PutDecimal
    pop bc
    pop hl
    ld de, 14 * 2
    add hl, de
    ex de, hl
    ld l, c
    ld h, 0
    call PutDecimal
    pop bc
    ret
@exp:
    push hl
    ld bc, 2 * 2
    add hl, bc
    ld de, TxtExpShort
    ld b, 3
    call PutText
    pop hl
    ld de, 14 * 2
    add hl, de
    ex de, hl
    ld l, (ix+3)
    ld h, (ix+4)
    call PutDecimal
    pop bc
    ret
@next:                               ; the EXP still needed; "-" at the top level
    push hl
    ld bc, 2 * 2
    add hl, bc
    ld de, TxtNext
    ld b, 4
    call PutText
    pop hl
    ld de, 14 * 2
    add hl, de
    pop bc
    push bc
    ld a, (ix+5)
    cp MAX_LEVEL
    jr nc, @topLevel
    push hl
    ld a, b                          ; NextExp + character * 62 + level * 2
    ld hl, NextExp
    or a
    jr z, +
    ld de, 62
-   add hl, de
    dec a
    jr nz, -
+   ld e, (ix+5)
    ld d, 0
    add hl, de
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                        ; HL = needed
    ld e, (ix+3)
    ld d, (ix+4)
    or a
    sbc hl, de
    jr nc, +
    ld hl, 0
+   pop de
    call PutDecimal
    pop bc
    ret
@topLevel:
    ld (hl), $EA                     ; "-"
    pop bc
    ret

; a row of a box at HL: A = left tile, B = middle, C = right; E = left and middle attribute, D = right
BoxFrame:
    ld (hl), a
    inc hl
    ld (hl), e
    inc hl
    ld a, b
    ld b, BOX_W - 2
    cp $C0
    jr nz, @mid
-   ld (hl), a                       ; the inside: blanks in the text's attribute
    inc hl
    ld (hl), $10
    inc hl
    djnz -
    jr @end
@mid:
    ld (hl), a
    inc hl
    ld (hl), e
    inc hl
    djnz @mid
@end:
    ld (hl), c
    inc hl
    ld (hl), d
    ret

PutDecimal:                          ; HL = a number, DE = the tile of its last digit (leftwards)
-   ld b, 16                         ; HL / 10, A = the remainder
    xor a
--  add hl, hl
    rla
    cp 10
    jr c, +
    sub 10
    inc l
+   djnz --
    add a, $C1
    ld (de), a
    dec de
    dec de
    ld a, h
    or l
    jr nz, -
    ret

TxtNames:    .ASC "ALISMYAUODINNOAH"
TxtLevel:    .ASC "LV"
TxtHp:       .ASC "HP"
TxtMp:       .ASC "MP"
TxtOf:       .ASC "OF"
TxtExpShort: .ASC "EXP"
TxtNext:     .ASC "NEXT"
.ENDS

; --- the stats window with FULL WORDS ------------------------------------------------------------------
; 15 x 15 tiles from row 3, column 16 (the game's: 12 x 14 from row 4). What it covers: 14 rows to the game's
; own buffer for this window ($DC04-$DDA7, all of it), the last to cartridge RAM (the equipment and spell
; windows, open on top of this one, have their own places).
.DEFINE STAT_W     15
.DEFINE STAT_H     15
.DEFINE STAT_VRAM  $7800 + 3 * 64 + 16 * 2
.DEFINE STAT_BUF   $DC04
.DEFINE STAT_LAST  $9E00                  ; its last row (30 bytes of $9E00-$9EFF, free)
.DEFINE STAT_RAM   14                     ; rows in STAT_BUF
.DEFINE SV_NONE    0                     ; a row's number: none, a byte or a word of the character, the money
.DEFINE SV_BYTE    1
.DEFINE SV_WORD    2
.DEFINE SV_MONEY   3
.SECTION "far_status" FREE
Far_Status:                          ; IX = the character. NZ = drawn here; Z = the game's own window follows
    ld a, (OptByte5)
    and WORDS_BIT
    jr nz, +
    ld hl, STAT_BUF                  ; the game's save of its window
    ld de, $7920
    ld bc, $0E18
    call CopyFromVram
    xor a
    ret
+   ld hl, STAT_BUF
    ld de, STAT_VRAM
    ld bc, STAT_RAM << 8 | (STAT_W * 2)
    call CopyFromVram
    ld hl, STAT_LAST
    ld de, STAT_VRAM + STAT_RAM * 64
    ld bc, 1 << 8 | (STAT_W * 2)
    call SramSave
    ld de, STAT_VRAM
    push de
    ld a, FRAME_TL
    ld b, FRAME_H
    ld c, FRAME_TR
    ld l, FRAME_ATTR_TOP
    call StatFrame
    pop de
    call @draw
    ld hl, StatusRows
    ld b, STAT_H - 2
@row:
    push bc
    push hl
    push de
    ld e, (hl)                       ; the label (10 letters)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    call StatBlank
    ld hl, RowBuf + 2 * 2
    ld b, 10
    call PutText
    pop hl
    ld a, (hl)                       ; the number's kind
    inc hl
    ld c, (hl)                       ; and where it is in the character's block
    or a
    jr z, @plain
    cp SV_MONEY
    jr z, @money
    push ix
    pop hl
    ld e, c
    ld d, 0
    add hl, de
    ld e, (hl)
    cp SV_WORD
    jr nz, +
    inc hl
    ld d, (hl)
+   ex de, hl
    jr @number
@money:
    ld hl, ($C4E0)
@number:
    ld de, RowBuf + (STAT_W - 2) * 2 ; the last digit: left of the right frame
    call PutDecimal
@plain:
    pop de
    call @draw
    pop hl
    inc hl
    inc hl
    inc hl
    inc hl
    pop bc
    djnz @row
    ld a, FRAME_BL
    ld b, FRAME_B
    ld c, FRAME_BR
    ld l, FRAME_ATTR_BOTTOM
    push de
    call StatFrame
    pop de
    call @draw
    or 1
    ret
@draw:                               ; RowBuf to the row at DE; DE on to the next
    ld hl, RowBuf
    ld bc, 1 << 8 | (STAT_W * 2)
    jp CopyToVramAnimated

Far_StatusEnd:
    ld a, (OptByte5)
    and WORDS_BIT
    jr nz, +
    ld hl, STAT_BUF
    ld de, $7920
    ld bc, $0E18
    jp CopyToVramAnimated
+   ld hl, STAT_BUF
    ld de, STAT_VRAM
    ld bc, STAT_RAM << 8 | (STAT_W * 2)
    call CopyToVramAnimated          ; DE: the last row
    ld hl, STAT_LAST
    ld bc, 1 << 8 | (STAT_W * 2)
    jp SramLoadRows32

StatBlank:                           ; RowBuf = the frame's sides and blanks; keeps DE
    ld hl, RowBuf
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    inc hl
    ld b, STAT_W - 2
-   ld (hl), $C0
    inc hl
    ld (hl), $10
    inc hl
    djnz -
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    ret

StatFrame:                           ; RowBuf = a frame row: A left, B middle, C right (tiles), L attribute
    ld h, l
    ld de, RowBuf
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    ld l, STAT_W - 2
-   ld a, b
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    dec l
    jr nz, -
    ld a, c
    ld (de), a
    inc de
    ld a, h
    or $02                           ; the right corner is the left one flipped
    ld (de), a
    ret

StatusRows:                          ; label, number, offset
    .DW TxtStLevel
    .DB SV_BYTE, 5
    .DW TxtStNone
    .DB SV_NONE, 0
    .DW TxtStExp
    .DB SV_WORD, 3
    .DW TxtStNone
    .DB SV_NONE, 0
    .DW TxtStAttack
    .DB SV_BYTE, 8
    .DW TxtStNone
    .DB SV_NONE, 0
    .DW TxtStDefense
    .DB SV_BYTE, 9
    .DW TxtStNone
    .DB SV_NONE, 0
    .DW TxtStMaxHp
    .DB SV_BYTE, 6
    .DW TxtStNone
    .DB SV_NONE, 0
    .DW TxtStMaxMp
    .DB SV_BYTE, 7
    .DW TxtStNone
    .DB SV_NONE, 0
    .DW TxtStMoney
    .DB SV_MONEY, 0
TxtStNone:    .ASC "          "
TxtStLevel:   .ASC "LEVEL     "
TxtStExp:     .ASC "EXP       "
TxtStAttack:  .ASC "ATTACK    "
TxtStDefense: .ASC "DEFENSE   "
TxtStMaxHp:   .ASC "MAX HP    "
TxtStMaxMp:   .ASC "MAX MP    "
TxtStMoney:   .ASC "MESETA    "
.ENDS

; --- full words ------------------------------------------------------------------------------------
.SECTION "far_words" FREE
Far_BattleOpen:                      ; (the player menu's buffer: that menu is not open in a battle)
    xor a
    ld (PauseReq), a
    ld bc, BATTLE_ROWS << 8 | BATTLE_BYTES
    ld de, $7842
    ld hl, MenuBuf
    call CopyFromVram
    call AutoOn                      ; (saved all the same: the close puts it back)
    ret nz
    ld de, $7842
    ld a, (OptByte5)
    and WORDS_BIT
    jr nz, +
    ld bc, BATTLE_ROWS << 8 | 12
    ld hl, OrigBattlePic
    jp DrawFromBank27
+   ld bc, BATTLE_ROWS << 8 | BATTLE_BYTES
    ld hl, BattleMenuPic
    call CopyToVramAnimated
    ret
Far_BattleDraw:                      ; before each character's choice
    ld a, 1
    ld (AutoMenu), a
    call AutoOn                      ; no command window while the party attacks by itself
    ret nz
    ld de, $7842
    ld a, (OptByte5)
    and WORDS_BIT
    jr nz, +
    ld bc, BATTLE_ROWS << 8 | 12
    ld hl, OrigBattlePic
    jp DrawFromBank27Now
+   ld bc, BATTLE_ROWS << 8 | BATTLE_BYTES
    ld hl, BattleMenuPic
    call CopyToVramNow
    ret

; NZ = AUTO BATTLE is on and the player has not taken over
AutoOn:
    ld a, (OptByte1)
    and $80
    ret z
    ld a, (AutoOff)
    or a
    jr nz, +
    or 1
    ret
+   xor a
    ret

Far_WalkAnim:
    ld a, (MoveCounter)
    or a
    ret z
    push hl
    push bc
    ld b, a
    ld hl, WalkFrames
    call WalkPick                    ; the on-foot value, as the game compares with $0F in vehicles too
    cp b
    pop bc
    pop hl
    ld a, 1
    jr z, +
    or a                             ; NZ, no carry
    ret
+   or a
    scf                              ; NZ, carry
    ret

Far_BattleBegin:
    ld hl, $C2AB                     ; the game's own loop: $C2A0-$C2AB = 0-11
    ld b, 12
-   ld a, b
    dec a
    ld (hl), a
    dec hl
    djnz -
    xor a
    ld (AutoMenu), a
    inc a
    ld (AutoOff), a                  ; every battle starts by hand
    ld a, (OptByte1)
    and $80
    ret z                            ; off: PAUSE is the game's own pause
    xor a
    ld (PauseReq), a
    ld a, 2
    ld (PauseMenu), a
    ret

; a map / dungeon frame: the battle is over
BattleOver:
    ld a, (PauseMenu)
    cp 2
    ret nz
    xor a
    ld (PauseMenu), a
    ld (PauseReq), a
    ret

; From the frame interrupt: the pad, AUTO BATTLE, the menu cursor. The battle menu (cursor at $7882, 4 entries) is answered before
; its cursor is drawn: entry 0 = ATTACK, "button 2 pressed".
Far_Pad:
    call ReadPad
    ld a, (PauseMenu)
    cp 2
    jr nz, +
    ld a, (PauseReq)                 ; PAUSE in the battle: start
    or a
    jr z, +
    xor a
    ld (PauseReq), a
    ld (AutoOff), a
+   call AutoOn
    jr z, @cursor
    ld a, (AutoMenu)
    or a
    jr z, @cursor
    ld a, ($C268)                    ; the menu waits for a choice
    or a
    jr z, @cursor
    ld hl, ($C269)
    ld de, $7882
    or a
    sbc hl, de
    jr nz, @cursor
    ld a, (OptionTotal)
    cp 4
    jr nz, @cursor
    xor a
    ld (AutoMenu), a
    ld ($C268), a                    ; no cursor
    ld ($C26B), a                    ; ATTACK
    ld a, $20
    ld (Ctrl_1_pressed), a
@cursor:
    jp CursorFrame

Far_BattleClose:
    ld bc, BATTLE_ROWS << 8 | BATTLE_BYTES
    ld hl, MenuBuf
    ld de, $7842
    call CopyToVramAnimated
    ret

Far_SpellOpen:                       ; E = the list, B = how many spells it has
    push de
    push bc
    ld bc, SPELL_ROWS << 8 | SPELL_BYTES
    ld de, SPELL_VRAM
    ld hl, SpellSave
    call SramSave
    pop bc
    pop de
    ld a, b
    or a
    jr z, @empty
    add a, a
    inc a
    ld b, a                          ; B = rows from the list: the frame and two a spell
    ld a, (OptByte5)
    and WORDS_BIT
    ld hl, SpellPics
    ld c, SPELL_BYTES
    jr nz, +
    ld hl, OrigSpellPics
    ld c, 12
+   ld a, e
    or a
    jr z, +
    push bc
    push af                          ; the list
    ld b, SPELL_ROWS                 ; DE = a list's bytes: SPELL_ROWS rows of C
    ld de, 0
-   ld a, e
    add a, c
    ld e, a
    jr nc, ++
    inc d
++  djnz -
    pop af
-   add hl, de
    dec a
    jr nz, -
    pop bc
+   push bc
    ld de, SPELL_VRAM
    call DrawSpellRows               ; DE: past the rows drawn
    pop bc
    ld a, SPELL_ROWS
    sub b
    ret z
    push af                          ; the rows left: the empty window's rows from the same height on, so
    ld a, (OptByte5)                 ; that the last is its bottom (as the game)
    and WORDS_BIT
    ld hl, SpellBlank
    jr nz, +
    ld hl, OrigSpellBlank
+   push de
    ld e, c
    ld d, 0
-   add hl, de
    djnz -
    pop de
    pop af
    ld b, a
    jr DrawSpellRows
@empty:
    ld de, SPELL_VRAM
    ld a, (OptByte5)
    and WORDS_BIT
    ld hl, SpellBlank
    ld bc, SPELL_ROWS << 8 | SPELL_BYTES
    jr nz, DrawSpellRows
    ld hl, OrigSpellBlank
    ld c, 12
DrawSpellRows:                       ; B rows of C bytes from HL: ours, or (off) the game's in bank 27
    ld a, c
    cp 12
    jp z, DrawFromBank27
    call CopyToVramAnimated
    ret

Far_SpellClose:
    ld bc, SPELL_ROWS << 8 | SPELL_BYTES
    ld hl, SpellSave
    ld de, SPELL_VRAM
    jp SramLoadRows32
.ENDS

; --- windows kept in cartridge RAM -------------------------------------------------------------------
; HL = cartridge RAM, DE = VRAM, B rows of C bytes (at most 60), a frame per row: each row comes to work
; RAM first, so that the window copy (and its hook, which lives in the slot the cartridge RAM takes) runs with
; the ROM. In pieces of SRAM_CHUNK bytes: $DE96-$DEB3 is what we have that no window's background is in (it
; is the OPTIONS window's while that is open).
.DEFINE SramRow     $DE96
.DEFINE SRAM_CHUNK  30
.MACRO SRAM_LOAD_ROWS
@row:
    push bc
    push hl
    push de
    ld a, c
    cp SRAM_CHUNK + 1
    jr c, +
    ld bc, SRAM_CHUNK                ; a wide row: its left part at once
    ld de, SramRow
    call SramCopy                    ; HL: on to the rest
    pop de
    push de
    push hl
    ld hl, SramRow
    ld bc, 1 << 8 | SRAM_CHUNK
    call $3A83                       ; the game's copy at once (fixed bank; ours is in bank 32)
    pop hl
    pop de
    ex de, hl
    ld bc, SRAM_CHUNK
    add hl, bc
    ex de, hl
    pop bc                           ; (the row's source, not needed)
    pop bc
    push bc
    ld a, c
    sub SRAM_CHUNK
    ld c, a
    push bc
    ld b, 0
    push de
    ld de, SramRow
    call SramCopy
    pop de
    pop bc
    ld b, 1
    push hl
    ld hl, SramRow
    call CopyToVramAnimated          ; DE: a row down from the right part
    ex de, hl
    ld bc, -SRAM_CHUNK
    add hl, bc
    ex de, hl
    pop hl
    pop bc
    jr ++
+   ld c, a
    ld b, 0
    ld de, SramRow
    call SramCopy
    pop de
    pop hl
    pop bc
    push bc
    push hl
    ld hl, SramRow
    ld b, 1
    call CopyToVramAnimated          ; DE: the next row
    pop hl
    ld b, 0
    add hl, bc
    pop bc
++  djnz @row
    ret
.ENDM
.SECTION "sram_rows_32" FREE
SramLoadRows32:
    SRAM_LOAD_ROWS
.ENDS

; --- full words: the names, and the windows that show them -----------------------------------------
; Two layouts: the game's own (FULL WORDS off: its 8-letter names, its window sizes) and the wider one.
.DEFINE L_MSGV    0                  ; message box: VRAM, bytes per row, the first text line, letters a line
.DEFINE L_MSGB    2
.DEFINE L_TEXT    3
.DEFINE L_MSGW    5
.DEFINE L_MSGP    6                  ; its picture
.DEFINE L_LISTV   8                  ; item list and equipment: VRAM, bytes per row, blanks before the money
.DEFINE L_LISTB   10
.DEFINE L_MONEY   11
.DEFINE L_NAME    12                 ; letters of a name
.DEFINE L_SIZE    13                 ; bytes of a name's record
.DEFINE L_ITEMS   14                 ; the item names
.DEFINE L_TOP     16                 ; the list's top, page and bottom rows
.DEFINE L_PAGE    18
.DEFINE L_BOTTOM  20
.DEFINE L_SHOPV   22                 ; shop list: VRAM, bytes per row, top and bottom rows
.DEFINE L_SHOPB   24
.DEFINE L_STOP    25
.DEFINE L_SBOT    27
.DEFINE L_EQUIPV  29                 ; equipment: VRAM
.DEFINE ItemNames $7DA3              ; the game's: 64 x 8 letters, in bank 1
.DEFINE GameEnemyName $C2C8

.BANK 33 SLOT 2
.SECTION "far_names" FREE
Far_CurC:                            ; the stub at $414F pushed AF (A = the character): above our return, the far call's
    push ix                          ; saved bank and BC, and the stub's return
    ld ix, 0
    add ix, sp
    ld a, (ix+11)
    pop ix
    jp Moved_NameCursor + $414F - $40C5
NameDispatch:                        ; A = FAR_* from FAR_MSG_OPEN up, and the routines moved here (from NameCall)
    cp FAR_MAP_FIRST
    jp nc, NameCall34
    cp FAR_ITEMNAME
    jp z, Far_AddName
    cp FAR_BUILDVIEW
    jp z, Far_BuildView
    cp FAR_RUN
    jp z, Far_RunAway
    cp FAR_DOOR
    jp z, Far_Door
    cp FAR_CHEST
    jp z, Far_CastleChest
    cp FAR_SHIP
    jp z, Far_ShipDone
    cp FAR_PETRIFY
    jp z, Far_Petrify
    cp FAR_MAGIC
    jp z, Far_SpellCost
    cp FAR_TRAP
    jp z, Far_ChestTrap
    cp FAR_DIAG
    jp z, Far_DiagStep
    cp FAR_FACE
    jp z, Far_DiagFace
    cp FAR_SND_NOTE
    jp z, NameCall34
    cp FAR_SND_SET
    jp z, NameCall34
    cp FAR_SND_LOAD
    jp z, NameCall34
    cp FAR_SND_SAVE
    jp z, NameCall34
    cp FAR_CUR_A                     ; the name screen's cursor (its routines are in this bank): A, HL, DE as called
    jp z, Moved_NameCursor
    cp FAR_CUR_B
    jp z, Moved_NameCursor + $4117 - $40C5
    cp FAR_CUR_C
    jp z, Far_CurC
.IFDEF HAS_FONT
    cp FAR_ROW                       ; (first: it reads the stack)
    jp z, Far_Row
    cp FAR_SCREEN
    jp z, Far_Screen
    cp FAR_ROW12
    jp z, Far_Row12
.ENDIF
    push ix
    ld ix, LayoutShort
    ld c, a
    ld a, (OptByte5)
    and WORDS_BIT
    jr z, +
    ld ix, LayoutFull
+   ld a, c
    call @go
    pop ix
    ret
@go:
    cp FAR_SCALE
    jp nc, LateDispatch
    cp FAR_SHOP_ROW
    jp z, Far_ShopRow
    cp FAR_MSG_OPEN
    jp z, Far_MsgOpen
    cp FAR_MSG_CLEAR
    jp z, Far_MsgClear
    cp FAR_MSG_SCROLL
    jp z, Far_MsgScroll
    cp FAR_MSG_CLOSE
    jp z, Far_MsgClose
    cp FAR_ENEMY_NAME
    jp z, Far_EnemyName
    cp FAR_ITEM_NAME
    jp z, Far_ItemName
    cp FAR_LIST_DRAW
    jp z, Far_ListDraw
    cp FAR_LIST_CLOSE
    jp z, Far_ListClose
    cp FAR_EQUIP
    jp z, Far_Equip
    cp FAR_EQUIP_CLOSE
    jp z, Far_EquipClose
    cp FAR_SHOP_SAVE
    jp z, Far_ShopSave
    cp FAR_SHOP_TOP
    jp z, Far_ShopTop
    cp FAR_SHOP_BOTTOM
    jp z, Far_ShopBottom
    cp FAR_SHOP_CLOSE
    jp z, Far_ShopClose
    cp FAR_FOE_SAVE
    jp z, Far_FoeSave
    cp FAR_FOE_DRAW
    jp z, Far_FoeDraw
    jp Far_FoeClose

LayoutShort:
    .DW $7800 + 18 * 64 + 6 * 2
    .DB 40
    .DW $7800 + 19 * 64 + 7 * 2
    .DB 18
    .DW NameMsgShort
    .DW $7800 + 2 * 64 + 22 * 2
    .DB 20, 0, 8, 8
    .DW ItemNames, NameListTopShort, NameListPageShort, NameListBottomShort
    .DW $7800 + 6 * 2
    .DB 32
    .DW NameShopTopShort, NameShopBottomShort
    .DW $7800 + 10 * 64 + 6 * 2
LayoutFull:
    .DW $7800 + 18 * 64 + 3 * 2
    .DB (MSG_W + 2) * 2
    .DW $7800 + 19 * 64 + 4 * 2
    .DB MSG_W
    .DW NameMsgBox
    .DW $7800 + 2 * 64 + 15 * 2
    .DB 34, 7, NAME_LEN, 16
    .DW LongItems, NameListTop, NameListPage, NameListBottom
    .DW $7800
    .DB 46
    .DW NameShopTop, NameShopBottom
    .DW $7800 + 10 * 64              ; column 0: its right frame meets the stats window at column 16

; DE = (IX + o), HL = (IX + o)
.MACRO LDE ARGS o
    ld e, (ix+o)
    ld d, (ix+o+1)
.ENDM
.MACRO LHL ARGS o
    ld l, (ix+o)
    ld h, (ix+o+1)
.ENDM

MsgRows:                             ; -> B rows, C bytes, DE = the box
    ld b, MSG_ROWS
    ld c, (ix+L_MSGB)
    LDE L_MSGV
    ret

Far_MsgOpen:
    ld a, 3                          ; LOWERCASE: a message starts a sentence
    ld (CapState), a
    push hl                          ; the message
    call MsgRows
    ld hl, MsgBuf
    call CopyFromVram
    call MsgRows
    LHL L_MSGP
    call CopyToVramAnimated
    pop hl
    ret

Far_MsgClear:                        ; at once, without frame waits
    push hl
    call MsgRows
    LHL L_MSGP
    di
-   push bc
    rst SetVramWrite
    ld b, c
    ld c, $BE
--  outi
    jp nz, --
    ex de, hl
    ld bc, $0040
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    ei
    pop hl
    ret

Far_MsgClose:
    call MsgRows
    ld hl, MsgBuf
    jp CopyToVramAnimated

; the text one row up (LABEL_3439, which a new line calls twice: rows 20-22 to 19-21, a blank row 22, a
; short wait), VRAM to VRAM
Far_MsgScroll:
    LDE L_TEXT                       ; DE = write
    ld hl, 64 - $4000                ; HL = read: the row below, as a read address
    add hl, de
    ld c, 3
@row:
    ld b, (ix+L_MSGW)
    sla b
    di
@byte:
    ld a, l
    out ($BF), a
    ld a, h
    out ($BF), a
    push af
    pop af
    in a, ($BE)
    push af
    ld a, e
    out ($BF), a
    ld a, d
    out ($BF), a
    pop af
    out ($BE), a
    inc hl
    inc de
    djnz @byte
    ei
    push bc
    ld a, (ix+L_MSGW)                ; 64 - 2 * the width, to the next row
    add a, a
    neg
    add a, 64
    ld c, a
    ld b, 0
    add hl, bc
    ex de, hl
    add hl, bc
    ex de, hl
    pop bc
    dec c
    jr nz, @row
    di
    rst SetVramWrite                 ; DE = row 22
    ld b, (ix+L_MSGW)
-   ld a, $C0
    out ($BE), a
    push af
    pop af
    ld a, $10
    out ($BE), a
    push af
    pop af
    djnz -
    ei
    ld b, 4
-   ld a, $0A
    call WaitForVInt
    djnz -
    ret

; a name inside a message (NameMsg): HL = NameBuf with the name and $65 after it (the message's bank is in
; slot 2 while it is printed), A = its letters beyond the game's name (0 with FULL WORDS off: the game's own)
Far_EnemyName:
    push bc
    push de
    call EnemyRecord                 ; HL = ours
    ld de, GameEnemyName             ; DE = the game's
    jr NameOut
Far_ItemName:
    push bc
    push de
    ld a, (CurrentItem)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, ItemNames
    add hl, de
    push hl
    ld a, (CurrentItem)
    ld hl, LongItems
    call NameRecord
    pop de
NameOut:                             ; HL = our name, DE = the game's (8 letters at most)
    ld a, (OptByte5)
    and WORDS_BIT
    jr nz, +
    ex de, hl
    ld b, 8
    call CopyName
    xor a
    jr ++
+   push hl
    ex de, hl
    ld b, 8
    call CopyName                    ; C = the game's letters
    pop hl
    ld a, c
    push af
    ld b, NAME_LEN
    call CopyName                    ; C = ours
    pop af
    neg
    add a, c
++  ld hl, NameBuf
    pop de
    pop bc
    ret

CopyName:                            ; B letters at most from HL (up to a $65) -> NameBuf, $65 after; C = letters
    ld de, NameBuf
    ld c, 0
-   ld a, (hl)
    cp $65
    jr z, +
    ld (de), a
    inc hl
    inc de
    inc c
    djnz -
+   ld a, $65
    ld (de), a
    ret

EnemyRecord:                         ; HL = the enemy's name, FULL WORDS
    ld a, (EnemyId)
    and $7F
    ld hl, LongEnemies
    ; fall through
NameRecord:                          ; HL = a name table, A = the id -> HL = its record (L_SIZE bytes)
    push de
    ex de, hl
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    bit 4, (ix+L_SIZE)
    jr z, +
    add hl, hl
+   add hl, de
    pop de
    ret

; B characters of the name at HL (blanks after its end) in tile row C (0 above, 1 the letters) to the
; VRAM address already set; A, B, HL, flags
PutName:
.IFDEF HAS_FONT
    ld a, (OptByte4)
    and $03
    cp 3
    jp z, PutNameLower
.ENDIF
PutNameCaps:
    ld a, (hl)
    cp $65
    jr z, @blank
    inc hl
    jr +
@blank:
    ld a, $20
+   push hl
    push de
    sub $20
    add a, a
    add a, c
    ld e, a
    ld d, 0
    ld hl, NameTiles
    add hl, de
    ld a, (hl)
    out ($BE), a
    pop de
    pop hl
    push af
    pop af
    ld a, $10
    out ($BE), a
    push af
    pop af
    djnz PutNameCaps
    ret

PutWord:                             ; HL = a name-table word -> VRAM
    ld a, l
    out ($BE), a
    push af
    pop af
    ld a, h
    out ($BE), a
    push af
    pop af
    ret

PutMoney:                            ; HL in 5 cells, blanks before it (as the game's money)
    ld c, 0                          ; a digit was shown
    ld de, -10000
    call @digit
    ld de, -1000
    call @digit
    ld de, -100
    call @digit
    ld de, -10
    call @digit
    ld a, l
    jr @show
@digit:
    ld a, -1
-   inc a
    add hl, de
    jr c, -
    sbc hl, de                       ; (carry is clear)
    or a
    jr nz, @show
    or c
    jr nz, @zero
    push hl
    ld hl, $10C0
    call PutWord
    pop hl
    ret
@zero:
    xor a
@show:
    add a, $C1
    ld c, 1
    push hl
    ld h, $10
    ld l, a
    call PutWord
    pop hl
    ret

NextRow:                             ; DE + 64
    push hl
    ld hl, $0040
    add hl, de
    ex de, hl
    pop hl
    ret

ListRow1:                            ; one row of a list's frame: HL = picture, DE = VRAM (-> next row)
    ld b, 1
    ld c, (ix+L_LISTB)
    jp CopyToVramAnimated

; one tile row of a list: the left frame, the item (HL = its id), the right frame. C = the tile row,
; DE = VRAM (-> the next row). Keeps HL, BC.
ItemRow:
    push bc
    push hl
    di
    push de
    rst SetVramWrite
    push hl
    ld hl, $11F3
    call PutWord
    pop hl
    ld a, (hl)
    LHL L_ITEMS
    call NameRecord
    ld b, (ix+L_NAME)
    call PutName
    ld hl, $13F3
    call PutWord
    pop de
    call NextRow
    ei
    ld a, $0A
    call WaitForVInt
    pop hl
    pop bc
    ret

Far_ListDraw:                        ; LABEL_352D (the list opens, or turns a page)
    LDE L_LISTV
    LHL L_TOP
    call ListRow1
    di                               ; the money's row
    push de
    rst SetVramWrite
    ld hl, $11F3
    call PutWord
    ld a, (ix+L_MONEY)
    or a
    jr nz, @meseta
    ld hl, $10D7                     ; MST
    call PutWord
    ld hl, $10DD
    call PutWord
    ld hl, $10DE
    call PutWord
    xor a                            ; (the game's width: no blanks)
    jr +
@meseta:                             ; FULL WORDS: MESETA, in 3 of the blanks after MST
    ld hl, TxtMesetaTiles
    ld b, 6
-   push hl
    ld l, (hl)
    ld h, $10
    call PutWord
    pop hl
    inc hl
    djnz -
    ld a, (ix+L_MONEY)
    sub 3
+   or a
    jr z, +
    ld b, a
-   ld hl, $10C0
    call PutWord
    djnz -
+   ld hl, (Money)
    call PutMoney
    ld hl, $13F3
    call PutWord
    pop de
.IFDEF HAS_FONT
    ld a, (OptByte4)                 ; the row went straight to the screen: its letters as the windows'
    and $03
    cp 3
    jr nz, +
    ld h, d
    ld l, e
    ld b, 8                          ; the frame and the word
    call FixRow
+
.ENDIF
    call NextRow
    ei
    ld a, $0A
    call WaitForVInt
    ld a, (InventoryCount)
    cp 9
    jr c, +
    LHL L_PAGE
    ld a, (OptByte0)
    rrca
    jr nc, @page
    call LoadListArrow               ; PLUS: the picture's second pair of rows, NEXT between arrows
    ld a, (ix+L_LISTB)
    add a, a
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
@page:
    ld b, 2
    ld c, (ix+L_LISTB)
    call CopyToVramAnimated
+   ld a, ($C299)
    ld hl, ViewIds
    add a, l
    ld l, a
    ld b, 8
-   ld c, 0
    call ItemRow
    ld c, 1
    call ItemRow
    inc hl
    djnz -
    LHL L_BOTTOM
    jp ListRow1

LoadListArrow:
    ARROW_LOAD

Far_ListClose:
    ld hl, ListSave
    LDE L_LISTV
    ld b, LIST_ROWS
    ld c, (ix+L_LISTB)
    jp SramLoadRows

Far_Equip:                           ; LABEL_3707, E = the character; returns A = E
    push de
    ld hl, EquipSave
    LDE L_EQUIPV
    ld b, EQUIP_ROWS
    ld c, (ix+L_LISTB)
    call SramSave
    LHL L_TOP
    LDE L_EQUIPV
    call ListRow1
    pop bc
    push bc                          ; C = the character
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, a
    ld hl, $C40A                     ; its weapon, armor, shield
    add a, l
    ld l, a
    ld b, 3
-   ld c, 0
    call ItemRow
    ld c, 1
    call ItemRow
    inc hl
    djnz -
    LHL L_BOTTOM
    call ListRow1
    pop de
    ld a, e
    ret

Far_EquipClose:
    ld hl, EquipSave
    LDE L_EQUIPV
    ld b, EQUIP_ROWS
    ld c, (ix+L_LISTB)
    jp SramLoadRows

ShopRegion:                          ; -> HL, DE, BC of the shop's background
    ld hl, ShopSave
    LDE L_SHOPV
    ld b, SHOP_ROWS
    ld c, (ix+L_SHOPB)
    ret

Far_ShopSave:
    call ShopRegion
    jp SramSave

Far_ShopClose:
    call ShopRegion
    jp SramLoadRows

Far_ShopTop:
    LDE L_SHOPV
    LHL L_STOP
    ld b, 1
    ld c, (ix+L_SHOPB)
    jp CopyToVramAnimated            ; DE -> the first item's row

; B = the item, D = the tile row, the VRAM address set (the caller's rst $08), interrupts off: the left
; frame and the name; the price follows.
Far_ShopRow:
    push hl
    push bc
    ld c, d
    ld hl, $11F3
    call PutWord
    ld a, b
    LHL L_ITEMS
    call NameRecord
    ld b, (ix+L_NAME)
    call PutName
    pop bc
    pop hl
    ret

Far_ShopBottom:                      ; DE = the row after the last item
    LHL L_SBOT
    ld b, 1
    ld c, (ix+L_SHOPB)
    jp CopyToVramAnimated

; the enemy's name, top of the screen: 10 tiles as the game's, wider when the name needs it, the right
; edge where it was
Far_FoeSave:                         ; LABEL_30ED: what the name and the enemies' HP cover
    ld hl, FoeSave
    ld de, FOE_VRAM
    ld bc, 4 << 8 | FOE_BYTES
    call SramSave
    ld bc, 10 << 8 | 16
    ld de, $7830
    ld hl, $D978
    jp CopyFromVram

Far_FoeClose:                        ; LABEL_319E's end
    ld hl, FoeSave
    ld de, FOE_VRAM
    ld bc, 4 << 8 | FOE_BYTES
    jp SramLoadRows

Far_FoeDraw:                         ; LABEL_3105
    ld hl, GameEnemyName
    ld a, (OptByte5)
    and WORDS_BIT
    call nz, EnemyRecord
    push hl
    ld b, (ix+L_NAME)
    ld c, 0                          ; C = the name's length
-   ld a, (hl)
    cp $65
    jr z, +
    inc hl
    inc c
    djnz -
+   ld a, c
    cp 8
    jr nc, +
    ld c, 8
+   ld a, FOE_END - 2                ; the left frame's column
    sub c
    add a, a
    ld e, a
    ld d, $78
    pop hl                           ; HL = the name, DE = VRAM, C = the letters inside the frame
    push hl
    ld hl, $11F1                     ; the top: corner, edge, corner
    call FoeEdge
    pop hl
    ld b, 0
    call FoeText
    ld b, 1
    call FoeText
    ld hl, $15F1
    ; fall through
; a frame row from the left corner HL: C edge tiles (the corner's + 1), the right corner (mirrored)
FoeEdge:
    di
    push de
    rst SetVramWrite
    call PutWord
    inc l
    ld b, c
-   call PutWord
    djnz -
    dec l
    set 1, h
    call PutWord
    jr FoeNext

FoeText:                             ; B = the tile row
    di
    push de
    rst SetVramWrite
    push hl
    push bc
    ld a, b                          ; (rst $08 uses A)
    ld b, c
    ld c, a
    push hl
    ld hl, $11F3
    call PutWord
    pop hl
    call PutName
    ld hl, $13F3
    call PutWord
    pop bc
    pop hl
FoeNext:
    pop de
    call NextRow
    ei
    ret
.ENDS
.BANK 32 SLOT 2

; --- ITEM SORT -------------------------------------------------------------------------------------
.SECTION "far_items" FREE
Far_ItemOpen:
    ld hl, ListSave                  ; what LABEL_3521 did, the wider list
    ld de, $7800 + 2 * 64 + 22 * 2
    ld bc, LIST_ROWS << 8 | 20
    ld a, (OptByte5)
    and WORDS_BIT
    jr z, +
    ld de, $7800 + 2 * 64 + 15 * 2
    ld c, 34
+   call SramSave
    ld a, FAR_BUILDVIEW              ; the sorted copy of the inventory (bank 33: the rank tables are there)
    jp Stub_Far

Far_ItemPick:                        ; L = the row on the page; returns A = the item
    ld a, (ListTop)
    add a, l
    ld e, a
    ld d, 0
    ld hl, ViewIds
    add hl, de
    ld a, (hl)
    ld (CurrentItem), a
    ld hl, Inventory                 ; its (first) slot: alike items are the same
    ld d, 24
-   cp (hl)
    jr z, +
    inc hl
    dec d
    jr nz, -
+   ld (PickedSlot), hl
    ret

Far_ItemBox:
    ld a, (OptByte0)
    rrca
    jr c, +
    call ItemBoxOpen                 ; NORMAL: the game's box and its choice (no SORT)
    ld hl, $7A72
    ld (CursorPos), hl
    ld a, 2
    ld (OptionTotal), a
    call CheckOptionSelect
    bit 4, c
    ret z
    ld a, $FF
    ret
+   ld b, ITEM_ROWS
    ld hl, ItemBox
    ld a, (OptByte5)
    and WORDS_BIT
    jr nz, +
    ld hl, ItemBoxShort
+   call ShowBox
    ld a, 3
    ld (OptionTotal), a
    call CheckOptionSelect
    bit 4, c
    jr z, +
    ld a, $FF
    ret
+   cp 3
    ret c
    call Far_ItemClose
    ld b, SORT_ROWS
    ld hl, SortBox
    ld a, (OptByte5)
    and WORDS_BIT
    jr nz, +
    ld hl, SortBoxShort
+   call ShowBox
    ld a, 2
    ld (OptionTotal), a
    ld a, (OptByte5)                 ; the cursor starts on the choice in force: TYPE, NAME, OFF
    and SORT_MASK
    rrca
    rrca
    dec a
    jp p, +
    ld a, 2
+   ld l, a
    ld h, a
    ld (CursorEntry), hl
    xor a
    ld (CursorCount), a
    dec a
    ld (CursorShown), a
    call OptionSelectLoop
    bit 4, c
    jr nz, ++
    inc a                            ; TYPE 1, NAME 2, OFF 0
    cp 3
    jr c, +
    xor a
+   add a, a
    add a, a
    ld e, a
    ld a, (OptByte5)
    and $FF ~ SORT_MASK
    or e
    ld (OptByte5), a
++  ld b, SORT_ROWS
    call HideBox
    ld a, 3
    ret

ShowBox:                             ; B rows, HL = the picture: save what it covers, draw it
    push hl
    push bc
    call BoxPlace
    ld hl, ActBuf
    call CopyFromVram
    pop bc
    pop hl
    call BoxPlace
    call CopyToVramAnimated
    call BoxPlace
    ld hl, 64                        ; the cursor: on the frame, beside the first word
    add hl, de
    ld (CursorPos), hl
    ret

Far_ItemClose:
    ld a, (OptByte0)
    rrca
    jp nc, ItemBoxClose
    ld b, ITEM_ROWS
HideBox:                             ; B rows back
    call BoxPlace
    ld hl, ActBuf
    call CopyToVramAnimated
    ret

BoxPlace:                            ; -> DE = the box's VRAM, C = its bytes per row (the game's when off)
    ld de, ITEM_VRAM
    ld c, ITEM_BYTES
    ld a, (OptByte5)
    and WORDS_BIT
    ret nz
    ld de, ITEM_VRAM + 2
    ld c, 12
    ret
.ENDS

Far_MenuCount:
    ld a, (OptByte0)
    rrca
    ld a, 4                          ; NORMAL: the game's five entries (the last one's number)
    jr nc, +
    ld a, (OptByte5)
    and $03
    ld a, 5
    jr z, +
    inc a
+   ld (OptionTotal), a
    ret

; visits: the town around the party (each frame on a map: $C308 = the tile set, 4 and up = a town map;
; the party's screen from the camera) and the dungeon it enters ($C30D floor, $C30C cell)
.SECTION "far_seen" FREE
Far_SeenMap:
    call BattleOver
    ld a, (PauseReq)                 ; PAUSE: once the step has ended, as if a button were held, so the
    or a                             ; game opens its menu the usual way
    jr z, +
    ld a, (MoveCounter)
    or a
    jr nz, +
    ld a, (Ctrl_1_held)
    or $10
    ld (Ctrl_1_held), a
+   ld a, FAR_MAP_WALK               ; MAP: the planet around the party has been seen
    call Stub_Far
    ld a, ($C308)
    cp 4
    ret c                            ; a planet
    ld c, a                          ; C = the tile set
    ld hl, ($C301)                   ; camera x: the party is 128 pixels right of it
    ld de, $0080
    add hl, de
    ld a, h
    and $07
    ld d, a                          ; D = screen column
    ld a, ($C305)                    ; camera y: 192 lines a screen (the low byte skips $C0-$FF)
    ld e, a
    ld a, ($C306)
    ld b, a
    ld a, e
    add a, $60
    jr c, +
    cp $C0
    jr c, ++
+   inc b
++  ld a, b
    and $07
    ld e, a                          ; E = screen row
    ld hl, PlaceScreens
@next:
    ld a, (hl)
    cp $FF
    ret z
    cp c
    jr nz, @skip
    push hl
    inc hl
    ld a, d
    cp (hl)                          ; x0
    jr c, @no
    inc hl
    ld a, e
    cp (hl)                          ; y0
    jr c, @no
    inc hl
    ld a, (hl)                       ; x1
    cp d
    jr c, @no
    inc hl
    ld a, (hl)                       ; y1
    cp e
    jr c, @no
    inc hl
    ld a, (hl)
    pop hl
    jp MarkVisited
@no:
    pop hl
@skip:
    push de
    ld de, 6
    add hl, de
    pop de
    jr @next

Far_SeenDungeon:
    xor a
    ld (PauseReq), a
    ld (MapLast), a                  ; MAP: the party has just arrived
    ld a, ($C30D)
    ld d, a
    ld a, ($C30C)
    ld e, a
    ld hl, PlaceEntrances
-   ld a, (hl)
    cp $FF
    ret z
    inc hl
    ld b, (hl)
    inc hl
    ld c, (hl)
    inc hl
    cp d
    jr nz, -
    ld a, b
    cp e
    jr nz, -
    ld a, c
    jp MarkVisited
.ENDS

; =================================================================================================
; The start screen: START / CONTINUE / OPTIONS. OPTIONS opens our OPTIONS window on a screen of its own
; (as CONTINUE's questions: the game's letters and frames on black), with GAME (NORMAL / PLUS) at the top
; of its first page; the settings go to the cartridge RAM (TITLE_SRAM), and the start screen comes again.
; =================================================================================================
; the check byte of the six bytes at HL (A = TITLE_CHECK + their sum)
.MACRO TITLE_SUM
    push hl
    push bc
    ld b, 6
    ld a, TITLE_CHECK
-   add a, (hl)
    inc hl
    djnz -
    pop bc
    pop hl
.ENDM

.BANK 32 SLOT 2
.SECTION "far_title_menu" FREE
Far_TitleMenu:
    ld a, 2
    ld (OptionTotal), a
    call CheckOptionSelect
    cp 2
    ret c                            ; START, CONTINUE: the game's own way
    ld a, $DA                        ; the driver's "stop all": our window is silent but for its effects (the
    ld ($C004), a                    ; start screen loads again after it, with its music)
    call FadeOut2
    di
    call ClearNames
    ei
    ld hl, GameFontCopy
    ld de, $5800
    call LoadTiles
    ld hl, FrameTilesCopy
    ld de, FrameTilesVram
    call LoadTiles
    ld hl, TITLE_SRAM                ; the settings: as kept, or all off
    ld de, TitleBuf
    ld bc, 7
    call SramCopy
    ld hl, TitleBuf
    TITLE_SUM
    ld de, TitleBuf + 6
    ex de, hl
    cp (hl)
    ex de, hl
    ld de, OptByte0
    ld bc, 6
    jr nz, +
    ldir
    jr ++
+   ld b, 6
    xor a
-   ld (de), a
    inc de
    djnz -
++
.IFDEF HAS_FONT
    ld a, (OptByte4)                 ; the letters chosen
    and $03
    call nz, ShowFont
.ENDIF
    call FadeInScreen
    xor a
    ld (SndTestSong), a              ; SOUND TEST: SONG 01, EFFECT 01
    ld (SndTestEff), a
    inc a
    ld (TitleCtx), a
    call OptionsMenu
    xor a
    ld (TitleCtx), a
    ld a, $DA                        ; a test sound must not play on into the start screen
    ld ($C004), a
    ld hl, OptByte0                  ; kept for the next start (and the next power-on)
    ld de, TitleBuf
    ld bc, 6
    ldir
    ld hl, TitleBuf
    TITLE_SUM
    ld (TitleBuf + 6), a
    ld hl, TitleBuf
    ld de, TITLE_SRAM
    ld bc, 7
    call SramCopy
    call FadeOut2
    ld a, 2                          ; GameMode_LoadIntro: the start screen again
    ld (GameMode), a
    ld a, $FF
    ret
.ENDS

; --- LOWERCASE (FONT = 3) ------------------------------------------------------------------------
; The script is in capitals. A letter is drawn as a capital when a sentence starts (CapState, kept as the
; text is drawn), when the script's byte is marked in CapMap (names, the word I: banks 2, 3, 12), or, for
; a name put into the text from elsewhere, when a word starts. Otherwise the small letter.
.BANK 33 SLOT 2

; --- SOUND (the fixed part is above) ---------------------------------------------------------------
; FAR_SND_NOTE: the command in $C004. Songs $81-$94 are remembered (the one before it too: $D9 plays it again),
; $80 and the effects ($A0-$D6) change nothing, anything else (stop, fade, a reset) forgets the song.
.BANK 34 SLOT 2
.SECTION "far_dispatch34" FREE
Dispatch34:                          ; A = FAR_* (from NameCall34)
    cp FAR_MAP_FIRST
    jp nc, MapDispatch
    cp FAR_SND_NOTE
    jp z, Far_SndNote
    cp FAR_SND_SET
    jp z, Far_SndSet
    cp FAR_SND_LOAD
    jp z, Far_SndLoad
    jp Far_SndSave
.ENDS
.SECTION "far_sound" FREE
Far_SndNote:
    ld a, ($C004)
    cp $80
    ret z
    jr c, @forget
    cp $95
    jr c, @song
    cp $A0
    jr c, @forget
    cp $D7
    ret c
    cp $D9
    jr z, @swap
@forget:
    xor a
    ld (SndLast), a
    ret
@song:
    ld hl, SndLast
    cp (hl)
    ret z
    ld b, (hl)
    ld (hl), a
    ld a, b
    ld (SndPrev), a
    ret
@swap:
    ld a, (SndLast)
    ld hl, SndPrev
    ld b, (hl)
    ld (hl), a
    ld a, b
    ld (SndLast), a
    ret

; FAR_SND_SET: $C000 and port $F2 for SndByte (bit 0 is only ever set when the unit is there: Far_SndLoad)
Far_SndSet:
    ld a, (SndByte)
    and 1
    rrca
    rrca
    rrca                             ; $20 for FM, else 0
    ld ($C000), a
    rlca
    rlca
    rlca                             ; $20 -> 1
    and 1
    out ($F2), a                     ; bit 0 = the unit sounds, bit 1 (PSG off) stays clear
    ret

; FAR_SND_LOAD: the setting from the cartridge RAM (a byte $50 | FM; anything else = PSG), bit 7 = FM can be
; played: the driver's bank holds code and a unit answers on port $F2 (without one the setting is PSG)
Far_SndLoad:
    xor a
    ld (SndByte), a
    ld hl, TITLE_SRAM + 7
    ld de, SndByte
    ld bc, 1
    call SramCopy
    ld a, (SndByte)
    ld b, a
    and $F0
    cp $50
    ld a, 0
    jr nz, +
    ld a, b
    and 1
+   ld (SndByte), a
    ld a, i                          ; is the driver in this ROM? slot 1 shows its first byte for a moment
    push af
    di
    ld a, FM_BANK
    ld ($FFFE), a
    ld a, ($4000)
    ld b, a
    ld a, 1
    ld ($FFFE), a
    pop af
    jp po, +
    ei
+   ld a, b
    inc a                            ; $FF = empty
    jr z, @none
    call FmDetect
    jr nz, @none
    ld hl, SndByte
    set 7, (hl)
    ret
@none:
    ld hl, SndByte
    res 0, (hl)
    ret

; FAR_SND_SAVE: SndByte's bit 0 to the cartridge RAM
Far_SndSave:
    ld a, (SndByte)
    and 1
    or $50
    ld c, a
    push bc                          ; the byte, on the stack (work RAM: SramCopy reads it with the cartridge RAM in)
    ld hl, 0
    add hl, sp
    ld de, TITLE_SRAM + 7
    ld bc, 1
    call SramCopy
    pop bc
    ret

; Z = something answers on port $F2 as the FM unit does (all 7 tries read back; NZ = no unit): what is written to it is read back. The console's own
; ports answer there too unless its I/O chip is off for the moment ($3E bit 2; the other bits as a game that
; set them itself would: cartridge and RAM on, the rest off).
FmDetect:
    ld a, i
    push af
    di
    ld a, $AC
    out ($3E), a
    ld bc, 7 << 8                    ; B = tries, C = matches
-   ld a, b
    and 1
    ld d, a
    out ($F2), a
    in a, ($F2)
    and 7
    cp d
    jr nz, +
    inc c
+   djnz -
    ld a, $A8
    out ($3E), a
    ld a, ($C000)                    ; the unit as it was: on while the Japanese driver plays ($C000 = $20), else off
    or a
    jr z, +
    ld a, 1
+   out ($F2), a
    pop af
    jp po, +
    ei
+   ld a, c
    cp 7
    ret
.ENDS
.BANK 33 SLOT 2
.SECTION "sram_rows_33" FREE
SramLoadRows:
    SRAM_LOAD_ROWS
.ENDS

.IFDEF HAS_FONT
.SECTION "far_case" FREE
; One window row is on screen: DE = its VRAM address, the game's BC (rows, bytes) on the stack above the far
; call. Then DE on to the next row, as the code this replaces did.
Far_Row:
    push hl
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, @small
    ld a, (SmallSeen)
    or a
    jr z, @next                      ; never small: the game's rows stay as they are
    jr @fix
@small:
    ld a, 1
    ld (SmallSeen), a
@fix:
    ld hl, 10                        ; our push, the far call's two words and the two returns
    add hl, sp
    ld a, (hl)                       ; the row's bytes
    srl a
    ld b, a
    ld h, d
    ld l, e
    call FixRow
@next:
    ld hl, 64
    add hl, de
    ex de, hl
    pop hl
    ret

; a stats row is on screen (DE = its VRAM address, 12 cells or fewer of ours): DE on to the next row
Far_Row12:
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, @small
    ld a, (SmallSeen)
    or a
    jr z, @next
    jr @fix
@small:
    ld a, 1
    ld (SmallSeen), a
@fix:
    ld h, d
    ld l, e
    ld b, 12
    call FixRow
@next:
    ld hl, 64
    add hl, de
    ex de, hl
    ret

; the 24 rows of the screen (the name table's last four hold the frames' tiles), two per frame
Far_Screen:
    push bc
    push de
    push hl
    ld hl, $7800
    ld c, 24
-   push bc
    push hl
    ld b, 32
    di
    call FixRow
    ei
    pop hl
    ld de, 64
    add hl, de
    pop bc
    bit 0, c
    jr z, +
    ld a, $08
    call WaitForVInt
+   dec c
    jr nz, -
    pop hl
    pop de
    pop bc
    ret

; HL = a row's VRAM write address, B = cells; interrupts off. With LETTERS = SMALL every letter after a
; word's first becomes small (HP, MP and EP stay; "of" is all small), else small ones become capitals. Keeps DE.
FixRow:
    ld a, b
    or a
    ret z
    push de
    ld c, 0                          ; C = the word's letters before this cell
@cell:
    call ReadCell                    ; DE = tile, attribute
    call IsLetter
    jr nc, @none
    ld a, (OptByte4)
    and $03
    cp 3
    jr nz, @upper
    ld a, e
    and $06
    jr nz, @count                    ; a flipped or small one already
    ld a, d
    cp $CB
    jr c, @count
    cp $E5
    jr nc, @count
    cp $D4
    jr z, @count                     ; (J has no tile of its own among the small ones here)
    ld a, c
    or a
    jr z, @first
    call IsKeep                      ; HP, MP, EP, FM, PSG stay capitals
    jr z, @count
@lower:
    call ToSmall
    jr @count
@first:
    ld a, d
    cp $D9                           ; "OF": the O too
    jr nz, @count
    call IsOf
    jr nz, @count
    jr @lower
@upper:
    ld a, c
    or a
    jr nz, +
    ld a, d                          ; at a word's start only the other small tiles: $D4 is J there
    cp $EC
    jr c, @count
+   call ToCapital
@count:
    inc c
    jr nz, @advance
    dec c
    jr @advance
@none:
    ld c, 0
@advance:
    inc hl
    inc hl
    djnz @cell
    pop de
    ret

; Z = the letter at HL (D = its tile, C = the letters before it in the word, B = cells left, this one too) is a
; capital that stays: the P of HP, MP, EP, the M of FM, the S and the G of PSG. Keeps HL, DE, B, C.
IsKeep:
    ld a, c
    cp 2
    jr z, @third
    cp 1
    ret nz
    ld a, d
    cp $DA
    jp z, IsAcronym
    push de
    cp $D7                           ; M
    jr z, @m
    cp $DD                           ; S
    jr nz, @no
    ld a, b                          ; PSG: a P before, a G after it, then no letter
    cp 2
    jr c, @no
    ld a, -1
    call TileAt
    ld a, d
    cp $DA
    jr nz, @no
    ld a, 1
    call TileAt
    ld a, d
    cp $D1
    jr nz, @no
    ld a, 2
    call NoLetterAt
    jr @out
@m:                                  ; FM: an F before, no letter after
    ld a, -1
    call TileAt
    ld a, d
    cp $D0
    jr nz, @no
    ld a, 1
    call NoLetterAt
    jr @out
@third:                              ; PSG's G: an S, a P before, no letter after
    ld a, d
    cp $D1
    ret nz
    push de
    ld a, -1
    call TileAt
    ld a, d
    cp $DD
    jr nz, @no
    ld a, -2
    call TileAt
    ld a, d
    cp $DA
    jr nz, @no
    ld a, 1
    call NoLetterAt
    jr @out
@no:
    or 1
@out:
    pop de                           ; (the flags stay)
    ret

; D = tile, E = attribute of the cell A cells from HL (-2 to 2). Keeps HL, BC.
TileAt:
    push hl
    add a, a
    ld e, a
    add a, a                         ; the sign
    sbc a, a
    ld d, a
    add hl, de
    call ReadCell
    pop hl
    ret

; Z = the cell A cells on (1 or 2) holds no letter, or is past the row's end (B cells left). Keeps HL, BC.
NoLetterAt:
    cp b
    jr c, +
    xor a
    ret
+   call TileAt
    call IsLetter
    sbc a, a                         ; $FF = a letter
    or a
    ret

; HL = a cell's write address -> D = tile, E = attribute
ReadCell:
    ld a, l
    out ($BF), a
    ld a, h
    and $3F
    out ($BF), a
    push af
    pop af
    in a, ($BE)
    ld d, a
    push af
    pop af
    in a, ($BE)
    ld e, a
    ret

; carry = the cell DE holds a letter of the font (capital or small)
IsLetter:
    bit 0, e
    jr nz, @no                       ; frames, cursor: tiles $1xx
    ld a, d
    cp $CB
    jr c, @no
    cp $E5
    ret c                            ; A-Z
    cp $E6
    jr z, @yes
    cp $EB
    jr z, @yes
    cp $EC
    jr c, @no
@yes:
    scf
    ret
@no:
    or a
    ret

; Z = the P at HL ends a word of two letters that starts with H, M or E. Keeps HL, DE, B, C.
IsAcronym:
    ld a, b
    cp 2
    jr c, +                          ; the row's last cell
    push de
    inc hl
    inc hl
    call ReadCell
    dec hl
    dec hl
    call IsLetter
    pop de
    jr c, @no
+   push de
    dec hl
    dec hl
    call ReadCell
    inc hl
    inc hl
    ld a, d
    pop de
    cp $D2                           ; H
    ret z
    cp $D7                           ; M
    ret z
    cp $CF                           ; E
    ret
@no:
    or 1
    ret

; Z = "OF" starts at HL. Keeps HL, DE, B, C.
IsOf:
    ld a, b
    cp 2
    jr c, @no
    push de
    inc hl
    inc hl
    call ReadCell
    dec hl
    dec hl
    ld a, d
    pop de
    cp $D0                           ; F
    ret nz
    ld a, b
    cp 3
    jr c, @yes
    push de
    inc hl
    inc hl
    inc hl
    inc hl
    call ReadCell
    dec hl
    dec hl
    dec hl
    dec hl
    call IsLetter
    pop de
    jr c, @no
@yes:
    xor a
    ret
@no:
    or 1
    ret

; the capital D at HL (attribute E) -> its small letter (LowerWords). Keeps HL, B, C.
ToSmall:
    push hl
    ld a, d
    sub $CB
    add a, a
    ld l, a
    ld h, 0
    push de
    ld de, LowerWords
    add hl, de
    pop de
    ld a, e
    and $FD
    ld e, a
    ld d, (hl)
    inc hl
    ld a, (hl)
    and $02                          ; d and q are b and p mirrored
    or e
    ld e, a
    pop hl
    jp WriteCell

; the small letter DE at HL -> its capital (the word of LowerWords it is). Keeps HL, B, C.
ToCapital:
    push hl
    push bc
    ld hl, LowerWords
    ld b, 26
    ld c, $CB
@letter:
    ld a, (hl)
    inc hl
    cp d
    jr nz, +
    ld a, (hl)
    bit 0, a
    jr nz, +                         ; (j: a tile of its own)
    xor e
    and $02
    jr z, @found
+   inc hl
    inc c
    djnz @letter
    pop bc
    pop hl
    ret
@found:
    ld d, c
    ld a, e
    and $FD
    ld e, a
    pop bc
    pop hl
    jp WriteCell

; D = tile, E = attribute to the cell at HL. Keeps them.
WriteCell:
    ld a, l
    out ($BF), a
    ld a, h
    out ($BF), a
    push af
    pop af
    ld a, d
    out ($BE), a
    push af
    pop af
    ld a, e
    out ($BE), a
    ret
.ENDS

.SECTION "far_lowercase" FREE
LoadLowerFont:                       ; the 64 tiles $C0-$FF; keeps BC
    push bc
    ld hl, LowerFont
    ld de, $5800
    ld b, 64
-   push bc
    di
    rst SetVramWrite
    ld bc, $20BE
--  outi
    jr nz, --                        ; (28 cycles a byte: safe with the display on)
    ei
    ld bc, $0020
    ex de, hl
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    pop bc
    ret

; LABEL_33D6's two tiles: the character CharCode, from HL; DE = VRAM; interrupts off. Keeps HL.
Far_Char:
    push hl
    push de
    call TextFix                     ; (BUG FIXES: may change CharCode)
    ld a, (CharCode)
    sub $20
    add a, a
    ld e, a
    ld d, 0
    push hl
    ld hl, NameTiles
    add hl, de
    ld b, (hl)                       ; the row above
    inc hl
    ld c, (hl)                       ; the letter
    pop hl
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, @lower
    ld l, c
    ld h, $10
    push hl
    ld l, b
    push hl
    jr @write
@lower:
    call LowerLetter                 ; HL = the letter row's word
    push hl
    ld a, b
    call TileWord
    push hl
@write:
    pop bc                           ; the upper word
    pop hl                           ; the letter word
    pop de
    push hl
    ld h, b
    ld l, c
    rst SetVramWrite
    call PutWord
    call NextRow
    rst SetVramWrite
    pop hl
    call PutWord
    pop hl
    ret

; BUG FIXES: Nero's speech ends a sentence on a quoted name as "ODIN." (bank 2); the script writes a
; quoted word and its period as "NO". elsewhere, so the two characters change places. HL = the source.
.DEFINE OdinPeriod $B591             ; the '.' in "ODIN." ; the '"' follows
TextFix:
    ld a, (OptByte2)
    and OPT_FIXES
    ret z
    ld a, (CharBank)
    cp 2
    ret nz
    ld a, h
    cp >OdinPeriod
    ret nz
    ld a, l
    cp <OdinPeriod
    ld a, '"'
    jr z, +
    ld a, l
    cp <(OdinPeriod + 1)
    ret nz
    ld a, '.'
+   ld (CharCode), a
    ret

; HL = the source, C = the game's tile of the letter row -> HL = the name-table word; keeps BC
LowerLetter:
    ld a, (CharCode)
    sub 'A'
    cp 26
    jr nc, @other
    call IsCapital
    ld (LastSrc), hl
    ld a, (CapState)                 ; (keeps the carry)
    ld a, 0
    ld (CapState), a
    jr c, @asIs
    ld a, (CharCode)
    sub 'A'
    add a, a
    ld e, a
    ld d, 0
    ld hl, LowerWords
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    bit 0, h                         ; tile $1xx: one of the extra ones (j)
    ret z
    jp LoadExtra
@other:
    ld (LastSrc), hl
    ld a, (CharCode)
    cp '.'
    jr z, @sentence
    cp '!'
    jr z, @sentence
    cp '?'
    jr z, @sentence
    cp ' '
    jr z, @word
    sub '0'
    cp 10
    jr nc, @asIs                     ; quotes, commas ...: as before
    xor a
    ld (CapState), a
    jr @asIs
@sentence:
    ld a, 3
    ld (CapState), a
    jr @asIs
@word:
    ld a, (CapState)
    or 2
    ld (CapState), a
@asIs:
    ld a, c
    jp TileWord

; HL = the source of a letter -> carry = a capital; keeps BC, HL
IsCapital:
    ld a, (CapState)
    rrca
    ret c                            ; a sentence starts
    ld a, h
    cp $80
    jr c, @name
    cp $C0
    jr nc, @name
    ld de, CapMap
    ld a, (CharBank)
    cp 2
    jr z, +
    ld de, CapMap + $800
    cp 3
    jr z, +
    ld de, CapMap + $1000
    cp 12
    jr nz, @no
+   push hl
    ld a, h
    and $3F
    ld h, a
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    add hl, de
    ld d, (hl)
    pop hl
    ld a, l
    and 7
    inc a
    ld e, a
    ld a, d
-   rrca                             ; bit (address & 7) -> carry
    dec e
    jr nz, -
    ret
@name:                               ; a character, item or enemy name: each word
    ld a, (CapState)
    and 2
    jr nz, @yes
    push hl
    ld de, (LastSrc)
    inc de
    or a
    sbc hl, de
    pop hl
    jr nz, @yes                      ; not the character after the last one: a name starts
@no:
    or a
    ret
@yes:
    scf
    ret

; A = a tile of the game's font -> HL = its word here: J ; " live in the extra tiles; keeps BC, DE
TileWord:
    ld l, $A0
    cp $D4
    jr z, LoadExtra1
    ld l, $A2
    cp $E6
    jr z, LoadExtra1
    ld l, $A3
    cp $EB
    jr z, LoadExtra1
    ld l, a
    ld h, $10
    ret
LoadExtra1:
    ld h, $11
; HL = the word of an extra tile ($11A0-$11A3): its 32 bytes into VRAM (interrupts off); keeps all but A
LoadExtra:
    push bc
    push de
    push hl
    ld a, l
    sub $A0
    rrca
    rrca
    rrca                             ; x 32
    ld e, a
    ld d, 0
    ld hl, OverFont
    add hl, de
    ld de, $4000 + $1A0 * 32
    add a, e
    ld e, a
    rst SetVramWrite
    ld bc, $20BE
-   outi
    jr nz, -                         ; (28 cycles a byte: safe with the display on)
    pop hl
    pop de
    pop bc
    ret

; PutName in LOWERCASE: a capital at the start of each word. B, C, HL as PutName's; keeps DE
PutNameLower:
    ld a, (CapState)                 ; the message's: a list drawn between two sentences keeps it
    push af
    ld a, 2
    ld (CapState), a
@next:
    ld a, (hl)
    cp $65
    jr z, @blank
    inc hl
    jr +
@blank:
    ld a, $20
+   push hl
    push de
    ld d, a                          ; D = the character
    sub $20
    add a, a
    add a, c
    ld e, a
    push de
    ld d, 0
    ld hl, NameTiles
    add hl, de
    ld a, (hl)                       ; the game's tile
    pop de
    ld l, a
    ld h, $10
    bit 0, c
    jr z, @put                       ; the row above: as the game's
    ld a, d
    sub 'A'
    cp 26
    jr nc, @put
    ld e, a
    ld a, (CapState)
    and 2
    jr nz, @put
    ld a, e
    add a, a
    ld e, a
    ld a, d                          ; (the character, for the state below)
    ld d, 0
    ld hl, LowerWords
    add hl, de
    ld d, a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
@put:
    call PutWord
    ld a, d
    cp ' '
    ld a, 2
    jr z, +
    ld a, d
    cp '.'
    ld a, 2
    jr z, +
    xor a
+   ld (CapState), a
    pop de
    pop hl
    djnz @next
    pop af
    ld (CapState), a
    ret

; the save slots' window (LABEL_39B1): as the game's, then a J in a name from its own tile
Far_SaveList:
    ld hl, $8100
    ld de, $786E
    ld bc, $0C12
    call SramLoadRows
    ld a, (OptByte4)
    and $03
    cp 3
    ret nz
    ld hl, $8100
    ld de, $786E
    ld b, 12
@row:
    push bc
    push hl
    push de
    ld de, StatRow
    ld bc, 18
    call SramCopy
    pop de
    push de
    ld hl, StatRow
    ld b, 9
@cell:
    ld a, (hl)
    inc hl
    cp $D4
    jr nz, @skip
    ld a, (hl)
    cp $10
    jr nz, @skip
    push hl
    di
    ld hl, $11A0
    call LoadExtra
    rst SetVramWrite
    call PutWord
    ei
    pop hl
@skip:
    inc hl
    inc de
    inc de
    djnz @cell
    pop de
    call NextRow
    pop hl
    ld bc, 18
    add hl, bc
    pop bc
    djnz @row
    ret
.ENDS
.ENDIF


.BANK 33 SLOT 2
.SECTION "far_buildview" FREE
Far_BuildView:
    ld hl, Inventory
    ld de, ViewIds
    ld bc, 24
    ldir
    ld a, (OptByte5)
    and SORT_MASK
    ret z
    push ix
    ld ix, RankType
    cp SORT_TYPE
    jr z, +
    ld ix, RankName
    ld a, (OptByte5)
    and WORDS_BIT
    jr z, +
    ld ix, RankNameFull
+   ld b, 1                          ; insertion sort: B = the entry to place
@next:
    ld a, (InventoryCount)
    ld c, a
    ld a, b
    cp c
    jr nc, @done
    ld e, b
    ld d, 0
    ld hl, ViewIds
    add hl, de
    ld a, (hl)
    push af                          ; the item
    call Rank
    ld c, a                          ; C = its rank
    ld a, b                          ; D = entries before it still to look at
    ld d, a
@back:
    dec hl
    ld a, (hl)
    call Rank
    cp c
    jr z, @here                      ; the same item: keep the order
    jr c, @here
    ld a, (hl)
    inc hl
    ld (hl), a
    dec hl
    dec d
    jr nz, @back
    dec hl
@here:
    inc hl
    pop af
    ld (hl), a
    inc b
    jr @next
@done:
    pop ix
    ret

Rank:                                ; A = item -> its rank (IX = the table); keeps HL, BC, D
    push ix
    push de
    ld e, a
    ld d, 0
    add ix, de
    ld a, (ix+0)
    pop de
    pop ix
    ret
.ENDS

.BANK 33 SLOT 2
.SECTION "far_itemname" FREE
; the item's name at the start of RowBuf's text (the game's 8 letters, or FULL WORDS' 15). Letters, space
; and "." only; the lower case "e" ends a name.
Far_AddName:                        ; B = the item (Stub_Far keeps B, DE and HL)
    ld a, b
    ld e, a
    ld d, 0
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    add hl, hl                       ; x 8
    ld bc, ItemNames
    ld a, (OptByte5)
    and WORDS_BIT
    ld a, 8
    jr z, +
    add hl, hl                       ; x 16
    ld bc, LongItems
    ld a, NAME_LEN
+   add hl, bc
    ld b, a
    ld de, RowBuf + 2 * 2
@char:
    ld a, (hl)
    inc hl
    cp $65
    ret z
    ld c, $C0                        ; a space
    cp $20
    jr z, +
    ld c, $E7                        ; "."
    cp $2E
    jr z, +
    add a, $8A                       ; "A" -> $CB
    ld c, a
+   ld a, c
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    inc de
    djnz @char
    ret
.ENDS

; --- bank 33: the rest (from NameDispatch: FAR_SCALE and up) ---------------------------------------
.BANK 33 SLOT 2
.SECTION "far_late" FREE
LateDispatch:
.IFDEF HAS_FONT
    cp FAR_CHAR
    jp z, Far_Char
    cp FAR_SAVE_LIST
    jp z, Far_SaveList
.ENDIF
    cp FAR_APPLY
    jp z, TitleToGame
    cp FAR_SCALE
    jr z, Far_Scale
    cp FAR_EXP_CAP
    jr z, Far_ExpCap
    cp FAR_NEW_GAME
    jr z, Far_NewGame
    cp FAR_LOADED
    jr z, Far_Loaded
    jp Far_TitleDraw

; BATTLES: B = the chance of a battle (x / 256) -> A. DOUBLE = x 2, 255 at most; NONE = 0; HALF =
; (chance + 1) / 2 (255 -> 128); as the PC option at 200 / 0 / 50 %, rounded the same way.
Far_Scale:
    ld a, (OptByte0)
    rlca
    rlca
    and $03                          ; bits 6-7
    jr z, @normal
    dec a
    jr z, @double
    dec a
    jr z, @none
    ld a, b
    add a, 1
    rra
    ret
@double:
    ld a, b
    add a, a
    ret nc
    ld a, $FF
    ret
@none:
    xor a
    ret
@normal:
    ld a, b
    ret

; an EXP sum over 65535: HL = 65535 (the game's value); carry = NORMAL
Far_ExpCap:
    ld hl, $FFFF
    ld a, (OptByte0)
    rrca
    ccf
    ret

Far_NewGame:                         ; LABEL_5E8 has cleared the save block
    ld a, FAR_MAP_NEW
    call Stub_Far
    ld a, FAR_SND_LOAD
    call Stub_Far
    call TitleToGame
    ld a, $08                        ; GameMode_LoadMap, as the game
    ld (GameMode), a
    ret

; a save has been loaded: every option byte 0 (an original save, or a NORMAL one) = the start screen's
; settings; else it is a Plus save (also one from before GAME) and keeps its own, as PLUS. Then the game's
; ld a,($C316) ; cp $0B.
Far_Loaded:
    ld a, FAR_MAP_LOAD               ; (first: it compares the block as saved)
    call Stub_Far
    ld a, FAR_SND_LOAD
    call Stub_Far
    ld hl, OptByte0
    ld b, 6
    xor a
-   or (hl)
    inc hl
    djnz -
    jr nz, +
    call TitleToGame
    jr ++
+   ld hl, OptByte0
    set 0, (hl)
++  ld a, ($C316)
    cp $0B
    ret

; the start screen's settings -> OptByte0-5: all 0 for NORMAL or when none are kept
TitleToGame:
    ld hl, TITLE_SRAM
    ld de, TitleBuf
    ld bc, 7
    call SramCopy
    ld hl, TitleBuf
    TITLE_SUM
    ld hl, TitleBuf + 6
    cp (hl)
    jr nz, @off
    ld a, (TitleBuf)
    rrca
    jr nc, @off
    ld hl, TitleBuf
    ld de, OptByte0
    ld bc, 6
    ldir
    ret
@off:
    ld hl, OptByte0
    ld b, 6
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ret

; GameMode_LoadIntro, display off and interrupts off: the game's three instructions, then our tiles ($100
; and up: nothing uses them on the start screen) and the name table's OPTIONS entry and bottom line
.DEFINE TAG_COLOR 3                  ; "(C) PLUS 2026": a color of the start screen's palette 0 ...
.DEFINE TAG_PAL   $00                ; ... (or $08: palette 1, as "(C) SEGA 1988")
.DEFINE TAG_ATTR  $01 | TAG_PAL      ; (tiles $100-)
.DEFINE TitleNames $D000             ; the start screen's name table, unpacked by LABEL_6B62
Far_TitleDraw:
    ld a, FAR_SND_LOAD
    call Stub_Far
    xor a
    ld ($C304), a
    ld ($C300), a
    ld hl, TitleGlyphs
    ld de, $4000 | ($100 * 32)
    ld b, (TitleCopies - TitleGlyphs) / 9
-   push bc
    ld c, (hl)
    inc hl
    call PutGlyph
    pop bc
    djnz -
    ld b, 3                          ; the start screen's own (C), S and U in the line's color
-   push bc
    ld a, (hl)
    inc hl
    push hl
    call ReadMask
    ld hl, RowBuf
    ld c, TAG_COLOR
    call PutGlyph
    pop hl
    pop bc
    djnz -
    ld de, TitleNames + 20 * 64 + 10 * 2    ; (the frame interrupt copies the buffer to the screen)
    ld hl, TitleOptionsRow
    ld bc, 7 * 2
    ldir
    ld de, TitleNames + 22 * 64 + 2 * 2
    ld bc, 23 * 2
    ldir
.IFDEF HAS_FONT
    call TitleFont
.ENDIF
    ret

.IFDEF HAS_FONT
; with FONT = PRISTINE or POLARIS kept for the start screen (and GAME = PLUS, as for a New Game), START,
; CONTINUE and OPTIONS are drawn in those letters, one tile per cell from $109; else the title's own stay
TitleFont:
    ld hl, TITLE_SRAM
    ld de, TitleBuf
    ld bc, 7
    call SramCopy
    ld hl, TitleBuf
    TITLE_SUM
    ld hl, TitleBuf + 6
    cp (hl)
    ret nz
    ld a, (TitleBuf)
    rrca
    ret nc
    ld a, (TitleBuf + 4)             ; OptByte4: FONT
    and $03
    ret z
    ld hl, TitleWords - 20 * 8
    ld de, 20 * 8
-   add hl, de
    dec a
    jr nz, -
    ld de, $4000 | ($109 * 32)
    ld b, 20
-   push bc
    ld c, 2                          ; the color of the title's own letters
    call PutGlyph
    pop bc
    djnz -
    ld de, TitleNames + 16 * 64 + 10 * 2
    ld a, $09                        ; tile $109
    ld b, 5                          ; START
    call @word
    ld de, TitleNames + 18 * 64 + 10 * 2
    ld b, 8                          ; CONTINUE
    call @word
    ld de, TitleNames + 20 * 64 + 10 * 2
    ld b, 7                          ; OPTIONS
@word:                               ; B cells from DE: tiles $100 + A and up
-   ld (de), a
    inc de
    inc a
    ld l, a
    ld a, $01
    ld (de), a
    inc de
    ld a, l
    djnz -
    ret
.ENDIF

PutGlyph:                            ; HL = 8 rows of pixels, C = their color: one tile at VRAM DE; DE += 32
    rst $08
    ld b, 8
@row:
    push bc
    ld a, (hl)
    inc hl
    push de
    ld d, a
    ld b, 4
@plane:
    xor a
    rrc c
    jr nc, +
    ld a, d
+   out ($BE), a
    djnz @plane
    pop de
    pop bc
    djnz @row
    push hl
    ld hl, 32
    add hl, de
    ex de, hl
    pop hl
    ret

ReadMask:                            ; tile A's letter pixels (color 2 = plane 1) -> RowBuf; keeps DE
    push de
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    rst $08                          ; (a read address: bits 14-15 clear)
    ld hl, RowBuf
    ld b, 8
-   in a, ($BE)
    in a, ($BE)
    ld (hl), a
    inc hl
    in a, ($BE)
    in a, ($BE)
    djnz -
    pop de
    ret

; our letters in the start screen's style (7 rows, 2-pixel strokes): the color, then 8 rows
TitleGlyphs:
    .DB 2,         $FC, $C6, $C6, $FC, $C0, $C0, $C0, $00   ; $100 P (OPTIONS)
    .DB TAG_COLOR, $FC, $C6, $C6, $FC, $C0, $C0, $C0, $00   ; $101 P
    .DB TAG_COLOR, $C0, $C0, $C0, $C0, $C0, $C0, $FE, $00   ; $102 L
    .DB TAG_COLOR, $3C, $66, $06, $1C, $30, $60, $7E, $00   ; $103 2
    .DB TAG_COLOR, $3C, $66, $66, $66, $66, $66, $3C, $00   ; $104 0
    .DB TAG_COLOR, $3C, $66, $60, $7C, $66, $66, $3C, $00   ; $105 6
TitleCopies:
    .DB $CB, $C1, $F2                                        ; $106 (C), $107 S, $108 U
TxtMesetaTiles:                      ; FULL WORDS: the item list's money row (the game's MST)
    .DB $D7, $CF, $DD, $CF, $DE, $CB
TitleOptionsRow:                     ; row 20, columns 10-16: OPTIONS under CONTINUE
    .DB $C6, 0, $00, 1, $C2, 0, $C8, 0, $C6, 0, $C7, 0, $C1, 0
TitleBottomRow:                      ; row 22, columns 2-24: (C) SEGA 1988  (C) PLUS 2026
    .DB $CB, $08, 0, 0, $C1, $08, $CC, $08, $CD, $08, $C3, $08, 0, 0, $CE, $08, $FC, $08, $FD, $08, $FD, $08
    .DB 0, 0
    .DB $06, TAG_ATTR, 0, 0, $01, TAG_ATTR, $02, TAG_ATTR, $08, TAG_ATTR, $07, TAG_ATTR, 0, 0
    .DB $03, TAG_ATTR, $04, TAG_ATTR, $03, TAG_ATTR, $05, TAG_ATTR
.ENDS

; =================================================================================================
; MAP: the dungeon map of the Pause menu (bank 34; data from your ROM in build/moved.inc: MapLayouts,
; MapObjects, MapNameTab, MapTiles, MapPalette)
;
; Explored cells are bits in the second 16 KB page of the cartridge RAM ($FFFC bit 2), which the game's own
; 8 KB never touches: a record of 32 bytes a floor (61 floors) + 8 bytes of floors seen, for the game being
; played (record 0) and for each save slot (1-5). SAVE copies record 0 to the slot's record with a sum of the
; saved block; a load takes it back when that sum matches (else, and on New Game, record 0 starts empty). A
; cartridge with 8 KB shows the same chip in both pages: then nothing is written and MAP says so.
; Seen = the cells the dungeon view shows at rest (LABEL_6C46) and the 3 x 3 around the party (as the PC
; build's map, ps_automap.c), and after a passage (stairs, a door, a dungeon's way in) the 3 x 3 around it.
; =================================================================================================
.DEFINE MAP_REC0    $8800            ; record n at MAP_REC0 + n * $800 (second page)
.DEFINE REC_FLOORS  $7A0             ; + the floors seen (8 bytes)
.DEFINE REC_LEN     $7A8             ; cells and floors: what is copied
.DEFINE MAP_MARK    $4D              ; + REC_LEN: "M" and the saved block's sum (slots 1-5)
.DEFINE MAP_TILE0   $100             ; our tiles go to $100- (what they cover is kept in MapTileBak)
.DEFINE MAP_ATTR    $09              ; tile $100 + n, the sprite palette (no sprite is shown meanwhile)
.DEFINE MAP_TOP     4                ; the map's first screen row
.DEFINE MAP_LEFT    2                ; and column
.DEFINE MAP_KEYS    10               ; the key's entries (MapKey; the opened chest is left out: no room)
.DEFINE MAP_SAVE    $9800            ; the screen while MAP is shown: the wide windows' room in the cartridge
                                     ; RAM (24 rows of 64 bytes, to $9DFF; none of those windows is open)
; work RAM while MAP is shown: the STATS screen's buffer (StatsBuf, $D8A4-$DD23)
.DEFINE MapTileBak  $D8A4            ; MAP_TILES x 32 bytes (704: $D8A4-$DB63)
.DEFINE MapSeen     $DB70            ; the floor's 32 bytes of seen cells (a planet's quarters)
.DEFINE MapFloors   $DB90            ; the floors seen (8 bytes)
.DEFINE MapF        $DB98            ; the floor shown
.DEFINE MapBlink    $DB99
.DEFINE MapSc0      $DB9A            ; the two scroll registers, as they were
.DEFINE MapSc4      $DB9B
.DEFINE MapHere     $DB9C            ; 1 = the party is on the floor / planet shown
.DEFINE MapPos      $DB9D            ; its cell
.DEFINE MapShown    $DB9E            ; 1 = the party's mark is on screen (it blinks)
.DEFINE MapScr      $DB9F            ; the screen row being built
.DEFINE MapRow      $DBA0            ; one screen row being built (64 bytes, $DBA0-$DBDF)
.DEFINE MapPage     $DBE0            ; the page shown: 0-2 the planets, 3 + floor
.DEFINE MapPlanets  $DBE1            ; the planets that can be shown (bits)
.DEFINE MapPlanetOk $DBE2            ; 1 = opened on a planet or in a town: planet pages (the game's picture
                                     ; can be loaded again afterwards)
.DEFINE MapDrawn    $DBE3            ; 1 = a planet page has used tiles $000-$0BF
.DEFINE MapSprY     $DBE4            ; the party's mark (a sprite): its y
.DEFINE MapSat      $DBE5            ; $C900, $C901, $C980, $C981 as they were (4 bytes)
.DEFINE PlY         $DBE9            ; bank 35: the picture's row, the quarter row and its countdown, the
.DEFINE PlQ         $DBEA            ; next tile's VRAM address, the quarter row's seen bits (shifted out a
.DEFINE PlQn        $DBEB            ; tile at a time), the rows left of the screen row, the next screen row
.DEFINE PlAddr      $DBEC            ; (2 bytes)
.DEFINE PlMask      $DBEE            ; (2 bytes)
.DEFINE PlSc        $DBF0
.DEFINE PlSy        $DBF1
.DEFINE MapLay      $DC00            ; the floor shown, from the ROM's layouts (128 bytes, $DC00-$DC7F)
.DEFINE PREC0       $B800            ; the planets: record n at PREC0 + $80 n (second page): 3 x 32 bytes of
.DEFINE PREC_LEN    $61              ; quarter screens (bit x & 7 of byte y * 2 + x / 8) and a byte of planets
.DEFINE PLAN_SEEN   $60              ; seen (bits)
.DEFINE PIC_ROW     6                ; the planet's picture: screen rows 6-17, columns 8-23
.DEFINE PIC_COL     8
.DEFINE TOWN_PAGE0  128              ; pages 3 + part (MAP_PARTS: a floor's name), 128-: the towns (area = page -
                                     ; TOWN_AREA); ps_map_inc.py TOWN_PAGE0 is the same
.DEFINE MapK        $DC8C            ; the part of the floor shown (its name index; a page: PartFloor / PartK)
.DEFINE MapParty    $DC8D            ; the party's page in a dungeon ($FF: none)
.DEFINE PartTmpK    $DBF2            ; PartShown: the part's name index
.DEFINE WALL_PART   15               ; a wall's name index in MapNameTab's nibbles
.DEFINE GrpFirst    $DCB2            ; GroupSet: a group's first place in MapOrder, how many, its way in's place
.DEFINE GrpCount    $DCB3            ; (a dungeon's floor; from the first)
.DEFINE GrpEntry    $DCB4
.DEFINE GrpDist     $DCB5            ; GroupLand: the distance from the way in; MapUpDown: the place in the group
.DEFINE TOWN_AREA   TOWN_PAGE0 - 3
; the pictures at half size (a town's page; ViewSetup also for the full view): the rest of the STATS buffer
.DEFINE ViewA       $DC80            ; the area shown (ViewArea: 0-2 the planets, 3- the towns)
.DEFINE ViewLook    $DC81            ; 1 = a floor's ZOOM: the arrows move the picture
.DEFINE ViewOX      $DC82            ; the metatile at screen column 0 (signed)
.DEFINE ViewOY      $DC83            ; the metatile row at screen row 0 (rows 1-22 show the picture)
.DEFINE ViewW       $DC84            ; the area's size in metatiles
.DEFINE ViewH       $DC85
.DEFINE ViewWrap    $DC86            ; 1 = a planet (128 x 96, round)
.DEFINE ViewTs      $DC87            ; its tile set
.DEFINE ViewSx      $DC88            ; its first screen column and row on the tile set's map
.DEFINE ViewSy      $DC89
.DEFINE ViewPX      $DC8A            ; the party's metatile in the area ($FF: not in it)
.DEFINE ViewPY      $DC8B
.DEFINE ViewS       $DC8E            ; the screen row being drawn
.DEFINE MapSprMode  $DC8F            ; 1 = the party's mark is a sprite (a planet or a town)
.DEFINE ViewBuf     $DC90            ; a row's metatiles (32 bytes, $DC90-$DCAF)
.DEFINE MapDunDrawn $DCB0            ; 1 = a floor's ZOOM has used tiles $000- in a dungeon (FAR_VIEW_RELOAD)
.DEFINE VSpr        $DCB1            ; the tile set's color (0-15) that the sprite palette's first is
.DEFINE OutPal      $DCC2            ; the tile set's 16 colors (the background palette meanwhile)
.DEFINE VIntOn      $DCD3            ; ViewBuild: 1 = the interrupts were on (VbSlot1)
; a ZOOM step is drawn into the name table not shown (the second one at VRAM $2800, tiles $140-$16F, kept in the
; cartridge RAM's second page meanwhile: NT2_PARK, NT2_PARK2) and shown from the next frame interrupt on (NtApply)
.DEFINE NtDraw      $DCD4            ; the name table not shown (VDP address high byte): $68 ($2800) or $78 ($3800)
.DEFINE NtPend      $DCD5            ; 1 = NtDraw holds a finished picture: show it after the next frame interrupt
.DEFINE NtRows      $DCD6            ; 1 = the second table has rows 0 and 23 (the name, the help line)
.DEFINE NtSaved     $DCD7            ; 1 = VRAM $2800-$2DFF is kept in NT2_PARK / NT2_PARK2 (NtRestore at the end)
.DEFINE TbParked    $DCD8            ; 1 = MapTileBak is in TILEBAK_PARK (MAP's whole time, with 32 KB)
.DEFINE NtOut       $DCD9            ; the name table rows go to (VDP address high byte; $78 but in a ZOOM step)
.DEFINE VcC0        $DCDA            ; ViewCells: the first screen column and how many
.DEFINE VcN         $DCDB
.DEFINE ViewRep     $DCDC            ; ZOOM: the frames an arrow must still be held before it moves on by itself
.DEFINE VIEW_REPEAT 12
.DEFINE MapAnim     $DCDD            ; $C2D6 as it was: the picture's animation (LABEL_63A5) is off while MAP is shown
.DEFINE SceneAnim   $C2D6            ; not 0: the frame interrupt animates the picture behind the menu (the sea, ...)
.DEFINE NT2         $68              ; the second name table at VRAM $2800 (register 2 = $FB; $3800: $FF)
.DEFINE NT2_PARK    $BB00            ; (second page, after the planets' records: rows 0-19, 1280 bytes)
.DEFINE NT2_PARK2   $8300            ; (second page, after TILEBAK_PARK: rows 20-23)
; the full view (button 2 on a planet's or a town's page): the game's own tiles and metatiles at full size, moved
; with the scroll registers; the frame and the help line are drawn over the edge when it stands still. The area's
; tile set goes to $000- (the font, the frame rows 24-27 and the mark's tile are kept in the cartridge RAM
; meanwhile: NtRestore has freed NT2_PARK / NT2_PARK2 first); the letters, the frame pieces and black go to tiles
; its map never uses (FvAreaTab, made by the build); the game's 2 x 2 screens around the camera are at
; $CC00-$CFFF (LABEL_723D), as when walking.
.DEFINE FvOn        $DCDE            ; 1 = the full view is shown
.DEFINE FvCX        $DCDF            ; (2) the camera: the map's pixel at the screen's top left (0-2047)
.DEFINE FvCY        $DCE1            ; (2) (0-1535)
.DEFINE FvVs        $DCE3            ; the vertical scroll register (0-223; the name table's 28 rows)
.DEFINE FvDX        $DCE4            ; a step under way: -1 / 0 / 1 each way
.DEFINE FvDY        $DCE5
.DEFINE FvSpd       $DCE6            ; its pixels a frame
.DEFINE FvSteps     $DCE7            ; the steps since an arrow was pressed
.DEFINE FvIdle      $DCE8            ; the frames without an arrow
.DEFINE FvFrame     $DCE9            ; 1 = the frame is drawn (column 0 not hidden)
.DEFINE FvSx        $DCEA            ; the screens at $CC00: the camera's screen ($FF: none yet)
.DEFINE FvSy        $DCEB
.DEFINE FvPendC     $DCEC            ; 1 = a column waits for the vertical blank: its name table column, its
.DEFINE FvColNt     $DCED            ; first row (FvColBuf: 25 cells)
.DEFINE FvColR0     $DCEE
.DEFINE FvPendR     $DCEF            ; 1 = a row waits: its name table row, its first column (FvRowBuf: 32 cells)
.DEFINE FvRowNt     $DCF0
.DEFINE FvRowC0     $DCF1
.DEFINE FvSave      $DCF2            ; $C260-$C262, $C302, $C306 as they were (5 bytes)
.DEFINE FvMask      $DCF7            ; register 0 for the next vertical blank ($FF: none)
.DEFINE FvMtBank    $DCF8            ; the metatiles' bank (at $4000 + 8 n in slot 1)
.DEFINE FvT         $DCF9            ; (2 bytes) scratch: the side's tile / a column's seen byte and bit
.DEFINE NtMirror    $DCFB            ; 1 = a page is drawn behind the loading screen: rows 0 / 23 also to $2800
.DEFINE FvDst       $DCFD            ; (2) where the next cell goes
.DEFINE FvPc        $DCFF            ; FvPutRow / FvPutCol: the name table column, row
.DEFINE FvPr        $DD00
.DEFINE FvWant      $DD01            ; 1 = draw the frame (bank 35 asks, bank 34 has the text routines)
.DEFINE FvOldC      $DD02            ; FvMove: the tile column and row before the move
.DEFINE FvOldR      $DD03
.DEFINE FvQ         $DD04            ; FvRowMake / FvColMake: the quarter's byte in a metatile, the metatile's row
.DEFINE FvIr        $DD05            ; (x 16) / column in its screen, the screens' page ($CC-$CF)
.DEFINE FvHb        $DD06
.DEFINE MapVMode    $DD07            ; MAP's frame wait: $08 (the game's menus: scroll, sprites, pad), the full
                                     ; view $02 (sound only: it does the rest itself, the blank is its)
.DEFINE FvRowTop    $DD08            ; 1 = the row waiting is the screen's top one (written before the column)
.DEFINE FvAreaP     $DD09            ; (2) the area's FV_N free tiles (FvAreaTab)
.DEFINE FvMarkT     $DD0B            ; (2) the first of the 4 tiles the mark is copied to ($100-; the sprites' tile
                                     ; = - $100)
.DEFINE FvBlack     $DD0D            ; the black tile (the last of the FV_N)
.DEFINE FvTSet      $DD0E            ; FvTiles: the set (0 the planets', 1 the towns'), the first tile, how many
.DEFINE FvTFirst    $DD0F            ; (2)
.DEFINE FvTN        $DD11            ; (2)
.DEFINE FvTown      $DD13            ; 1 = a town (bounds, no seen quarters), 0 = a planet (round)
.DEFINE FvAreaX0    $DD14            ; a town's first tile column, its width in tiles, first tile row, height
.DEFINE FvAreaW2    $DD15
.DEFINE FvAreaY0    $DD16
.DEFINE FvAreaH2    $DD17
.DEFINE FvMinX      $DD18            ; (2 each) a town: the camera's first and last x, y
.DEFINE FvMaxX      $DD1A
.DEFINE FvMinY      $DD1C
.DEFINE FvMaxY      $DD1E
.DEFINE FvPal       $DD20            ; (2) the tile set's 17 colors
.DEFINE FvSeenP     $DD22            ; (2) FvRowMake: the quarter row's bytes in MapSeen ($DD23: StatsBuf's end)
.DEFINE FV_N        33               ; the tiles copied to each area's free ones (FvCodes)
.DEFINE FV_PARK_D   $A000            ; (the first page, 128 bytes: the room the planets' 4 x 4s had) the mark's 4
                                     ; tiles ($9E20-$9E5F after STAT_LAST's 30 bytes: free)
.DEFINE FV_PARK_E   $9E60            ; (the first page) tiles $0BC-$0BF (128 bytes, to $9EDF)
.DEFINE FV_PARK_F   $BF00            ; tiles $195-$19C (256 bytes: past the towns' set, the planets' go on)
.DEFINE FvPg        $DCFC            ; FvPark / FvUnpark: the cartridge RAM's page ($08 the first, $0C the second)
.DEFINE FAR_FV_PREP    93            ; bank 35: the area's free tiles, bounds, tile set, camera (FvEnter)
.DEFINE FAR_FV_GLYPHS  94            ; ... the letters, frame pieces, black to its free tiles
.DEFINE FAR_FV_TICK    90            ; bank 35: a frame of the full view
.DEFINE FAR_FV_FILL    91            ; ... the whole screen from the camera
.DEFINE FAR_FV_FRAME   92            ; ... the frame rows / sides FvFrameOn made, to the screen
.DEFINE FvColBuf    $D8A4            ; (VCache's room, unused on a planet page; 50 bytes)
.DEFINE FvRowBuf    $D8E0            ; (64 bytes; VB_STR / VB_TILE share the room, but only while the tiles load)
.DEFINE FvGlyph     $D940            ; (32 bytes) a tile on its way
.DEFINE FV_PARK_A   $8300            ; the font (tiles $0C0-$0FF): 1280 bytes here ...
.DEFINE FV_PARK_B   $BB00            ; ... 768 here
.DEFINE FV_PARK_C   $BE00            ; the name table's rows 24-27 (the frames' tiles $1F0-$1F7)
.DEFINE FV_IDLE     8                ; frames standing still before the frame is drawn
.DEFINE FV_REG0     $06              ; register 0 as the game has it; + $20 hides column 0 (while moving)
.DEFINE FAR_FV_TILES   88            ; bank 35: the planet's tiles $000-$0FF from the ROM
.DEFINE FAR_FV_SCREENS 89            ; bank 34: LABEL_723D (the 2 x 2 screens around $C302 / $C306)
; the cells of rows 1-22 as shown on a town's page (32 x 22: a tile $000-$0BF, or VC_BLACK), in MapTileBak's
; room (parked)
.DEFINE VCache      $D8A4            ; ($D8A4-$DB63)
.DEFINE VC_BLACK    $FF
; ViewBuild (bank 35): the area's banks; mapped in slot 1 with the interrupts off
.DEFINE VSlots      $DB64            ; the tiles made so far
.DEFINE VNoTiles    $DB65            ; 1 = only the metatiles' main colors (a planet's picture), no tiles
.DEFINE VScrBank    $DB66            ; the screens' bank and their table (slot 1)
.DEFINE VScrTab     $DB67            ; (2 bytes)
.DEFINE VMtBank     $DB69            ; the metatiles' bank (at $4000 in slot 1)
.DEFINE VM          $DB6A            ; the metatile / the ROM tiles' bank (first part)
.DEFINE VT          $DB6B            ; (2 bytes) the ROM tile (first part)
.DEFINE VTmax       $DB6D            ; (2 bytes) the last ROM tile to make
.DEFINE VCnt        $DB6F
; MtRow (bank 34): MrN metatiles of the map's row MrY from column MrX (round at 128) -> (MrDst)
.DEFINE MrY         $DBF3
.DEFINE MrX         $DBF4
.DEFINE MrN         $DBF5
.DEFINE MrDst       $DBF6            ; (2 bytes)
.DEFINE MrSkip      $DBF8            ; the cells before the first one wanted on the screen
.DEFINE MrTake      $DBF9            ; the cells taken from it
.DEFINE MrSy        $DBFA            ; the screen's row
.DEFINE VBlk        $DBFB            ; a 2 x 2 block (4 bytes, $DBFB-$DBFE)
.DEFINE VMain       $DBFF            ; the ROM tile's main index
; while MAP is shown (with 32 KB), MapTileBak is parked in the cartridge RAM (second page, TILEBAK_PARK): its
; room ($D8A4-$DB63) is ViewBuild's and PlanetTiles' buffers, and then VCache
.DEFINE TILEBAK_PARK $8008           ; (second page: free before the records at $8800)
.DEFINE VB_USED     $D8A4            ; the metatiles on the area's screens (bits, 32 bytes)
.DEFINE VB_REF      $D8C4            ; first part: the ROM tiles they use, then those not made yet (bits, 64 bytes)
.DEFINE VB_STR      $D904            ; ... the four bit planes' streams, 5 bytes each: address (slot 1), count,
                                     ; value, literal
.DEFINE VB_TILE     $D918            ; ... a ROM tile (32 bytes, 4 planes a row)
.DEFINE VB_PIX      $D938            ; first part: 8 x 8 palette indices (64 bytes)
.DEFINE VB_QN       $D940            ; second part: the four quarters as shown (Straight; 32 bytes; bit 3 of the
                                     ; address: a right quarter)
.DEFINE VB_HIST     $D978            ; 16 counts
.DEFINE VB_REC      $D988            ; ... the ROM tile's 4 x 4 (8 bytes: a row, plane 0 + 16 x plane 1, plane 2 +
                                     ; 16 x plane 3) and its two most common indices and counts (3, as VS_OWST)
.DEFINE VB_DONE     $D994            ; ... the ROM tiles made before (bits, 64 bytes; from VS_DONE)
.DEFINE VB_QUAD     $D994            ; second part: the metatile's four ROM tiles (12 bytes each, as VB_REC)
.DEFINE VB_OUT      $D9C4            ; ... the tile made (32 bytes)
.DEFINE VB_DESC     $D9E4            ; ... the metatile: 4 x (tile, flags) (8 bytes)
.DEFINE VB_TAB      $DA00            ; ... a tile's sum -> tile + 1 (0: none; open addressing), or (VNoTiles)
                                     ; metatile -> its main color (VB_MAINS, kept for PlanetTiles) (256 bytes)
.DEFINE VB_MAINS    VB_TAB
.DEFINE VB_FLAGS    VB_TAB           ; VbUsed meanwhile: a byte a metatile (not 0: on the area's screens)
.DEFINE VB_TH       VB_TAB           ; first part: a ROM tile's 16 counts (PixHist, TopTwo)
.DEFINE VB_PAD      $D8A4            ; PlanetTiles: the row's last two main colors (round at 128) ...
.DEFINE VB_IDS      $D8A6            ; ... the row's metatiles, then their main colors (128 bytes), then its first
                                     ; two again ($D926-$D927)
.DEFINE VB_PAIRK    $D928            ; ... the pairs of main colors (left x 16 + this) smoothed already (bits)
.DEFINE VB_PAIRV    $D948            ; ... their colors (nibbles, 128 bytes)
.DEFINE VB_RS       $D9C8            ; ... the 8 screens of the screen row: where their runs are (5 bytes each:
                                     ; address (slot 1), left of the run, its value, 1 = a literal; to $D9EF)
.DEFINE VB_SDESC    $DB00            ; ... a metatile again (MtSums): its quarters (8 bytes), their two indices'
.DEFINE VB_SST      $DB08            ; counts (4 x 3 bytes), the sums (3 words) and the nearest color's search
.DEFINE VB_SSUM     $DB18            ; (VB_SSUM: 16 bytes)
; the cartridge RAM's first page above the save slots and window buffers (MAP needs 32 KB: MapReady): each ROM
; tile made once (kept: VS_DONE), in palette indices, so every area of its set uses it: a town's 4 x 4, a planet's
; two main colors ($A000-$ACE7 held the planets' 4 x 4s for the half-size planet ZOOM, gone: FV_PARK_D is there)
.DEFINE VS_OWST     $ACE8            ; the planets' ROM tiles 0-412: two most common indices (+ 16 x the second) and counts (3 bytes)
.DEFINE VS_TW       $B1BF            ; the towns' ROM tiles 0-404: 4 x 4 indices (as VB_REC, 8 bytes each)
.DEFINE VS_DONE     $BE67            ; the ROM tiles made (bits): the planets' (52 bytes), the towns' (+ 52)
.DEFINE OW_TILES_N  413
.DEFINE TW_TILES_N  405
.DEFINE VS_KEY      $BEF0            ; "VW", VS_VERSION: the made tiles are of this code
.DEFINE VS_MAP      $BF00            ; metatile -> its tile ($000-$0BF): the area shown
.DEFINE VS_VERSION  2
.DEFINE ZOOM_ROWS   11              ; a floor's ZOOM: 11 of its 16 rows (2 x 2 tiles a cell), 16 columns
.DEFINE MK_X  0                      ; Map_Mark's frame on the stack (IX)
.DEFINE MK_Y  1
.DEFINE MK_DX 2
.DEFINE MK_DY 3
.DEFINE MK_LX 4
.DEFINE MK_LY 5
.DEFINE MK_N  6

.BANK 34 SLOT 2
.SECTION "map_code" FREE
MapDispatch:                         ; A = FAR_MAP_FIRST and up (Dispatch34)
    cp FAR_MT_ROW
    jp z, MtRow
    cp FAR_FV_SCREENS
    jp z, $723D                      ; LABEL_723D (it maps its own bank; it returns into Stub_Far)
    cp FAR_PLANET_FIRST
    jp nc, Call35
    cp FAR_MAP_RELOAD
    jp z, $3D47                      ; LABEL_3D47 (it maps its own banks; it returns into Stub_Far)
    cp FAR_MAP_WALK
    jp z, Map_Walk
    cp FAR_MENU_ENTER
    jp z, Far_MenuEnter
    cp FAR_MAP_MARK
    jp z, Map_Mark
    cp FAR_MAP_SAVE
    jp z, Map_Save
    cp FAR_MAP_LOAD
    jp z, Map_Load
    jp Map_New

MapHeader:   .DB $50, $53, $50, $4C, $55, $53, $4D, $32   ; "PSPLUSM2" at the second page's start
MapDX:       .DB 0, 1, 0, $FF        ; a step north, east, south, west (Dungeon_direction)
MapDY:       .DB $FF, 0, 1, 0
CellTiles:   .DB MT_FLOOR, MT_WALL, MT_UP, MT_DOWN, MT_DOOR, MT_LOCKED, MT_MAGIC, MT_SECRET
             .DB MT_PIT, MT_WALL, MT_XUP, MT_XDOWN, MT_XDOOR, MT_XDOOR, MT_XDOOR, MT_SECRET

; carry = the records can be used: the second page is not the first one seen again (a chip of 8 KB); a new
; one is set up first. Changes everything but IX, IY.
MapReady:
    ld hl, $8000                     ; the game's signature ("PHANTASY STAR ...") in the first page
    ld e, 8
-   ld c, $08
    call SramRd
    ld d, b
    ld c, $0C
    call SramRd
    ld a, b
    cp d
    jr nz, @own
    inc hl
    dec e
    jr nz, -
    or a
    ret
@own:
    ld hl, $8000
    ld de, MapHeader
    ld c, $0C
-   call SramRd
    ld a, (de)
    cp b
    jr nz, @new
    inc hl
    inc de
    ld a, l
    cp 8
    jr c, -
    scf
    ret
@new:                                ; first use: every record empty, then the header
    ld de, MAP_REC0
    ld bc, 6 * $800 + 6 * $80        ; the floors' records and the planets' (to $BAFF)
    call ZeroSram
    ld hl, -8
    add hl, sp
    ld sp, hl
    ex de, hl
    ld hl, MapHeader
    ld bc, 8
    ldir
    ld hl, 0
    add hl, sp
    ld de, $8000
    ld bc, 8
    call SramCopy1
    ld hl, 8
    add hl, sp
    ld sp, hl
    scf
    ret

ZeroSram:                            ; BC (2 or more) bytes of the second page from DE = 0
    push bc
    push de
    ld hl, 0
    push hl
    add hl, sp                       ; HL = a zero on the stack
    ld bc, 1
    call SramCopy1
    pop hl
    pop hl
    pop bc
    dec bc
    ld d, h
    ld e, l
    inc de
    jp SramCopy1

RecAddr:                             ; A = record 0-5 -> HL
    add a, a
    add a, a
    add a, a
    add a, MAP_REC0 >> 8
    ld h, a
    ld l, 0
    ret

FloorBase:                           ; A = floor -> HL = its 32 bytes in record 0
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, MAP_REC0
    add hl, de
    ret

BitAddr:                             ; HL = bits, A = a bit's number -> HL = its byte, B = its mask; keeps C, DE
    push af
    rrca
    rrca
    rrca
    and $1F
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    pop af
    and 7
    ld b, 1
    ret z
-   sla b
    dec a
    jr nz, -
    ret

BlockSum:                            ; DE = the sum of the save block's bytes ($C300-$C6FF)
    ld hl, $C300
    ld de, 0
    ld bc, $0400
-   ld a, e
    add a, (hl)
    ld e, a
    jr nc, +
    inc d
+   inc hl
    dec bc
    ld a, b
    or c
    jr nz, -
    ret

; --- the game was saved into slot ($C2C5): its record = record 0, with the block's sum ---------------
Map_Save:
    call MapReady
    ret nc
    ld a, ($C2C5)                    ; the planets' record
    call PRecAddr
    ex de, hl
    ld hl, PREC0
    ld bc, PREC_LEN
    call SramCopy1
    ld a, ($C2C5)
    call RecAddr
    ex de, hl
    ld hl, MAP_REC0
    ld bc, REC_LEN
    call SramCopy1                   ; DE: on to the record's mark
    push de
    call BlockSum
    ld hl, -4
    add hl, sp
    ld sp, hl
    ld (hl), MAP_MARK
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
    ld hl, 4
    add hl, sp
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld hl, 0
    add hl, sp
    ld bc, 3
    call SramCopy1
    ld hl, 6
    add hl, sp
    ld sp, hl
    ret

; --- a slot ($C2C5) was loaded: its record back if it was saved with this very block -----------------
Map_Load:
    call BlockSum
    push de
    xor a
    ld (MapLast), a
    ld (MapWalkKey), a
    call MapReady
    pop de
    ret nc
    ld a, ($C2C5)
    call RecAddr
    push hl
    ld bc, REC_LEN
    add hl, bc
    ld c, $0C
    call SramRd
    ld a, b
    cp MAP_MARK
    jr nz, @none
    inc hl
    call SramRd
    ld a, b
    cp e
    jr nz, @none
    inc hl
    call SramRd
    ld a, b
    cp d
    jr nz, @none
    pop hl
    ld de, MAP_REC0
    ld bc, REC_LEN
    call SramCopy1
    ld a, ($C2C5)
    call PRecAddr
    ld de, PREC0
    ld bc, PREC_LEN
    jp SramCopy1
@none:
    pop hl
MapClear:
    ld de, MAP_REC0
    ld bc, REC_LEN
    call ZeroSram
    ld de, PREC0
    ld bc, PREC_LEN
    jp ZeroSram

PRecAddr:                            ; A = record 0-5 -> HL = its planets (PREC0 + $80 A)
    ld h, a
    xor a
    srl h
    rra
    ld l, a
    ld a, h
    add a, PREC0 >> 8
    ld h, a
    ret

Map_New:
    xor a
    ld (MapWalkKey), a
    call MapReady
    ret nc
    jr MapClear

; --- a map frame (GameMode_Map): on a planet, the quarter screens the view covers have been seen --------
; A quarter = 8 x 6 metatiles = 128 x 96 pixels; the view (256 x 192 from the camera) covers 2 or 3 of them
; each way. Written only when the camera's quarter changes.
.DEFINE WK_QX 0
.DEFINE WK_QY 1
.DEFINE WK_NX 2
.DEFINE WK_NY 3
.DEFINE WK_P  4
Map_Walk:
    ld a, ($C309)                    ; a planet (map 0-3) with its own tiles loaded
    cp 4
    ret nc
    ld a, ($C308)
    cp 4
    ret nc
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld c, (hl)                       ; C = the planet
    ld a, ($C301)                    ; camera x / 128
    rlca
    and 1
    ld b, a
    ld a, ($C302)
    add a, a
    or b
    and $0F
    ld d, a                          ; D = its quarter x
    ld a, ($C305)                    ; camera y / 96 ($C306 screens of 192 lines)
    cp 96
    ld a, ($C306)
    rla                              ; x 2, + 1 when the line was 96 or more (no carry)
    xor 1                            ; (cp 96 left the carry set below 96: undo that)
    and $0F
    ld e, a                          ; E = its quarter y
    ld a, c
    rlca
    rlca
    rlca
    rlca
    or d
    inc a
    ld hl, MapWalkKey
    cp (hl)
    jr nz, +
    ld a, (MapWalkY)
    cp e
    ret z
+   ld (hl), a
    ld a, e
    ld (MapWalkY), a
    push ix
    ld hl, -6
    add hl, sp
    ld sp, hl
    push hl
    pop ix
    ld (ix+WK_QX), d
    ld (ix+WK_QY), e
    ld (ix+WK_P), c
    ld b, 2                          ; 3 quarters across when the camera is not on a quarter's edge
    ld a, ($C301)
    and $7F
    jr z, +
    inc b
+   ld (ix+WK_NX), b
    ld b, 2
    ld a, ($C305)
    or a
    jr z, +
    cp 96
    jr z, +
    inc b
+   ld (ix+WK_NY), b
    call MapReady
    jr nc, @done
    ld hl, PREC0 + PLAN_SEEN         ; the planet has been seen
    ld a, (ix+WK_P)
    call BitAddr
    call SramOr
    ld e, (ix+WK_QY)
    ld c, (ix+WK_NY)
@rows:
    ld d, (ix+WK_QX)
    ld b, (ix+WK_NX)
-   push bc
    push de
    ld a, (ix+WK_P)                  ; HL = the planet's 32 bytes
    rrca
    rrca
    rrca
    ld l, a
    ld h, PREC0 >> 8
    ld a, e
    and $0F
    rlca
    rlca
    rlca
    rlca
    ld b, a
    ld a, d
    and $0F
    or b                             ; the bit: y * 16 + x
    call BitAddr
    call SramOr
    pop de
    pop bc
    inc d
    djnz -
    inc e
    dec c
    jr nz, @rows
@done:
    ld hl, 6
    add hl, sp
    ld sp, hl
    pop ix
    ret

; --- the dungeon view is at rest: note what it shows --------------------------------------------------
Map_Mark:
    ld a, ($C315)                    ; a dark floor shows nothing
    or a
    ret z
    ld a, ($C30D)
    cp MAP_FLOORS
    ret nc
    call MapReady
    ret nc
    push ix
    push iy
    ld hl, -8
    add hl, sp
    ld sp, hl
    push hl
    pop ix
    ld a, ($C30D)
    call FloorBase
    push hl
    pop iy                           ; IY = the floor's bits in record 0
    ld hl, MAP_REC0 + REC_FLOORS
    ld a, ($C30D)
    call BitAddr
    call SramOr                      ; the floor has been seen
    ld a, ($C30A)
    and 3
    ld e, a
    ld d, 0
    ld hl, MapDX
    add hl, de
    ld a, (hl)
    ld (ix+MK_DX), a
    neg
    ld (ix+MK_LY), a                 ; left of the way it faces = (DY, -DX)
    ld hl, MapDY
    add hl, de
    ld a, (hl)
    ld (ix+MK_DY), a
    ld (ix+MK_LX), a
    ld a, ($C30C)
    and $0F
    ld (ix+MK_X), a
    ld a, ($C30C)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld (ix+MK_Y), a
    ; arrived (a dungeon entered, a load), another floor (stairs, a pit) or two cells in one move (a door,
    ; stairs): the passage behind and the cells around it have been seen
    ld a, (MapLast)
    or a
    jr z, @arrived
    dec a
    ld b, a
    ld a, ($C30D)
    cp b
    jr nz, @arrived
    ld a, (ix+MK_DY)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, (ix+MK_DX)
    add a, a
    ld b, a
    ld a, (MapLastPos)
    add a, b
    ld b, a
    ld a, ($C30C)
    cp b
    jr nz, @walked
@arrived:
    ld a, (ix+MK_X)
    sub (ix+MK_DX)
    ld d, a
    ld a, (ix+MK_Y)
    sub (ix+MK_DY)
    ld e, a
    call CellType
    jr c, @walked
    cp 2                             ; stairs or a door
    jr c, @walked
    cp 7
    call c, Mark3x3
@walked:
    ld a, ($C30D)
    inc a
    ld (MapLast), a
    ld a, ($C30C)
    ld (MapLastPos), a
    ld d, (ix+MK_X)
    ld e, (ix+MK_Y)
    call Mark3x3
    ld (ix+MK_N), 1
@view:                               ; LABEL_6C46: up to 3 cells ahead, each with its left and right while
    ld a, d                          ; the way is open; the first closed cell ends the view; the 4th cell
    add a, (ix+MK_DX)                ; ahead only when it is closed
    ld d, a
    ld a, e
    add a, (ix+MK_DY)
    ld e, a
    call CellType
    jr c, @done
    ld c, a
    ld a, (ix+MK_N)
    cp 4
    jr nz, +
    ld a, c
    or a
    call nz, MarkXY
    jr @done
+   call MarkXY
    ld a, c
    or a
    jr nz, @done
    push de
    ld a, d
    add a, (ix+MK_LX)
    ld d, a
    ld a, e
    add a, (ix+MK_LY)
    ld e, a
    call MarkXY
    pop de
    push de
    ld a, d
    sub (ix+MK_LX)
    ld d, a
    ld a, e
    sub (ix+MK_LY)
    ld e, a
    call MarkXY
    pop de
    inc (ix+MK_N)
    jr @view
@done:
    ld hl, 8
    add hl, sp
    ld sp, hl
    pop iy
    pop ix
    ret

CellType:                            ; D = x, E = y -> carry: off the floor; else A = the cell's type (0-7);
    ld a, d                          ; keeps BC, DE
    or e
    and $F0
    scf
    ret nz
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or d
    ld l, a
    ld h, $CB                        ; the floor in RAM
    ld a, (hl)
    and 7
    ret

MarkXY:                              ; cell (D, E) seen, when on the floor (IY = its bits); keeps BC, DE
    ld a, d
    or e
    and $F0
    ret nz
    push bc
    push de
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or d
    push iy
    pop hl
    call BitAddr
    call SramOr
    pop de
    pop bc
    ret

Mark3x3:                             ; (D, E) and the 8 cells around it; keeps BC, DE
    push de
    dec e
    call MarkRow3
    inc e
    call MarkRow3
    inc e
    call MarkRow3
    pop de
    ret
MarkRow3:
    push de
    dec d
    call MarkXY
    inc d
    call MarkXY
    inc d
    call MarkXY
    pop de
    ret

; --- the Pause menu (GAME = PLUS: PAUSE on a map or in a dungeon), or the player menu ---------------
Far_MenuEnter:
    ld a, (PauseReq)
    or a
    jr nz, @pause
    ld a, MENU_OPEN
    call Stub_Far
    jp DrawPartyBoxes
@pause:
    xor a
    ld (PauseReq), a
    ld (PauseRow), a
    inc a
    ld (PauseMenu), a
    ld a, MENU_W * 2
    ld (MenuShownW), a
    ld a, PAUSE_ROWS
    ld (MenuShown), a                ; the game's close path puts this much back
    ld bc, PAUSE_ROWS << 8 | (MENU_W * 2)
    ld de, $7842
    ld hl, MenuBuf
    call CopyFromVram
    ld bc, PAUSE_ROWS << 8 | (MENU_W * 2)
    ld hl, PausePicture
    ld de, $7842
    call CopyToVramAnimated
    call DrawPartyBoxes
    xor a
    ld (OptBlink), a
@loop:
    ld a, $08
    call WaitForVInt
    ld a, (PauseReq)
    or a
    jp nz, @close
    ld a, (OptBlink)
    dec a
    and $0F
    ld (OptBlink), a
    bit 3, a
    ld a, CURSOR
    jr nz, +
    ld a, FRAME_L
+   call PauseCursor
    ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: back to the game
    jr nz, @close
    bit 5, a
    jr nz, @choose
    and $03                          ; up / down: the entry above / below (round)
    jr z, @loop
    push af
    ld a, FRAME_L
    call PauseCursor
    pop af
    ld hl, PauseRow
    rrca
    ld a, (hl)
    jr nc, @down
    dec a
    jp p, +
    ld a, PAUSE_ENTRIES - 1
    jr +
@down:
    inc a
    cp PAUSE_ENTRIES
    jr c, +
    xor a
+   ld (hl), a
    xor a
    ld (OptBlink), a
    jr @loop
@choose:
    ld a, CURSOR
    call PauseCursor
    ld a, (PauseRow)
    or a
    jr nz, +
    call MapScreen
    jr @back
+   dec a
    jr nz, +
    ld a, FAR_STATS
    call Stub_Far
    jr @back
+   ld a, MENU_OPTIONS
    call Stub_Far
@back:
    xor a
    ld (OptBlink), a
    ld a, (PauseReq)
    or a
    jp z, @loop
@close:
    xor a
    ld (PauseReq), a
    ld (PauseMenu), a
    dec a
    ld ($C2D8), a                    ; LABEL_1BEE: leave the menu
    ret

PauseCursor:                         ; tile A at the cursor's cell (the frame's attribute, as the game's cursor)
    ld hl, CursorCell
    ld (hl), a
    inc hl
    ld (hl), FRAME_ATTR_L
    ld a, (PauseRow)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                       ; x 128: two screen rows an entry
    ld de, PAUSE_CURSOR
    add hl, de
    ex de, hl
    ld hl, CursorCell
    ld bc, 1 << 8 | 2
    jp DrawFromBank27Now             ; (RAM source: the bank does not matter)

; --- the MAP screen ---------------------------------------------------------------------------------
; Pages: 0-2 the planets (only when opened on a planet or in a town, and once seen), 3 + n the dungeon floors
; seen. Left / right go through them.
MapScreen:
    ld hl, $C900                     ; no sprites (but the party's mark on a planet), no scroll meanwhile
    ld de, MapSat
    ldi
    ldi
    ld hl, $C980
    ldi
    ldi
    ld a, $D0
    ld ($C900), a
    ld a, ($C300)
    ld (MapSc0), a
    ld a, ($C304)
    ld (MapSc4), a
    xor a
    ld ($C300), a
    ld ($C304), a
    ld (MapDrawn), a
    ld (MapDunDrawn), a
    ld (MapHere), a
    ld (NtPend), a
    ld a, (SceneAnim)                ; the picture's animation off (it writes tiles from $040 and colors 8-15,
    ld (MapAnim), a                  ; ours meanwhile); back at the end
    ld a, $08
    ld (MapVMode), a
    xor a
    ld (SceneAnim), a
    ld (FvOn), a
    ld (NtRows), a
    ld (NtSaved), a
    ld (TbParked), a
    ld a, NT2
    ld (NtDraw), a
    ld a, $78
    ld (NtOut), a
    ld hl, MAP_SAVE
    ld de, $7800
    ld bc, 24 << 8 | 64
    call SramSave
    ld de, $4000 + MAP_TILE0 * 32
    ld hl, MapTileBak
    ld bc, (MAP_TILES / 2) << 8 | 64
    call CopyFromVram
    ld hl, MapTiles
    ld de, $4000 + MAP_TILE0 * 32
    ld bc, MAP_TILES * 32
    call VramRaw
    ld hl, MapPalette
    ld de, $C010                     ; the sprite palette
    ld bc, 16
    call VramRaw
    xor a                            ; planet pages: on a map, over the game's picture (LABEL_3D47 can load it
    ld (MapPlanetOk), a              ; again)
    ld (MapPlanets), a
    ld a, (GameMode)
    cp $0B
    jr z, +
    ld a, (InteractionType)
    dec a
    cp $1F
    jr nc, +
    ld a, 1
    ld (MapPlanetOk), a
+   call MapReady
    ld hl, TxtNeedRam
    jp nc, @message
    ld hl, MapTileBak                ; MapTileBak to the cartridge RAM for MAP's time: its room is ViewBuild's
    ld de, TILEBAK_PARK              ; and then the cells shown (VCache)
    ld bc, MAP_TILES * 32
    call SramCopy1
    ld a, 1
    ld (TbParked), a
    ld hl, MAP_REC0 + REC_FLOORS
    ld de, MapFloors
    ld bc, 8
    call SramCopy1
    ld hl, MapFloors                 ; MAP REVEAL = ALL: every floor
    ld b, 8
    call RevealFill
    ld a, (MapPlanetOk)
    or a
    jr z, +
    ld hl, PREC0 + PLAN_SEEN
    ld c, $0C
    call SramRd
    ld a, b
    ld (MapPlanets), a
    call RevealOn                    ; (ALL: every planet)
    jr z, +
    ld a, 7
    ld (MapPlanets), a
+   xor a
    ld (ViewLook), a
    dec a
    ld (MapParty), a
    ld a, (GameMode)                 ; the first page: in a dungeon the party's (its floor's part)
    cp $0B
    jr nz, +
    ld a, ($C30C)
    ld c, a
    ld a, ($C30D)
    cp MAP_FLOORS
    jr nc, +
    call PartPage
    ld (MapParty), a
    jr @show
+   ld a, (MapPlanetOk)              ; on a map: its town, else its planet
    or a
    jr z, +
    call TownHere
    jr nz, @show
    ld a, ($C309)
    cp 24
    jr nc, +
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld a, (hl)
    push af
    call MapPageShown
    pop bc
    ld a, b
    jr nz, @show
+   ld a, (MapLastPos)               ; else the floor seen last (its part), else the first page there is
    ld c, a
    ld a, (MapLast)
    dec a
    cp MAP_FLOORS
    jr nc, +
    call PartPage
    push af
    call MapPageShown
    pop bc
    ld a, b
    jr nz, @show
+   xor a
    ld (MapPage), a
    call MapPageShown
    jr nz, @first
    ld c, 1
    call MapNextPage
    ld hl, TxtNoMap
    jp z, @message
@first:
    ld a, (MapPage)
@show:
    ld (MapPage), a
    call ShowPage
@loop:
    ld a, (MapVMode)
    call WaitForVInt
    call NtApply                     ; (in the vertical blank: a ZOOM step's picture is shown)
    ld a, (FvOn)
    or a
    jr nz, @full
    ld a, (PauseReq)
    or a
    jp nz, @exit
    call MapBlinkTick
    ld a, (ViewLook)
    or a
    jr nz, @look
    ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: back to the menu
    jp nz, @exit
    bit 5, a                         ; button 2: ZOOM (a planet, a town bigger than the screen)
    jr z, +
    call ZoomIn
    jr @loop
+   ld c, $FF
    bit 2, a                         ; left / right: the group before / after (a planet, a town, a dungeon)
    jr nz, ++
    ld c, 1
    bit 3, a
    jr nz, ++
    ld c, 1
    bit 0, a                         ; up / down: a dungeon's floor above / below; the planet before / after
    jr nz, +
    ld c, $FF
    bit 1, a
    jr z, @loop
+   call MapUpDown
    jr +++
++  call MapNextPage
+++ jr z, @loop
    call PageLoad                    ; (the loading screen while the page is drawn)
    jr @loop
@look:                               ; ZOOM: the arrows move the picture, a button goes back to the page
    ld a, (Ctrl_1_pressed)
    and $30
    jr z, +
    xor a
    ld (ViewLook), a
    call ZoomLeave
    jr @loop
+   call ViewScroll
    jr @loop
@full:                               ; the full view (TEST): a button goes back to the page, PAUSE closes MAP
    ld a, FAR_FV_TICK                ; (first: it writes in the vertical blank)
    call Stub_Far
    ld a, (FvWant)
    or a
    jr z, +
    xor a
    ld (FvWant), a
    call FvFrameOn
+   call MapBlinkTick
    ld a, (PauseReq)
    or a
    jr nz, +
    ld a, (Ctrl_1_pressed)
    and $30
    jp z, @loop
    call FvOff                       ; (the full view taken down unseen, then the page behind the loading screen)
    call FvLeave
    call PageLoad
    jp @loop
+   call FvOff                       ; (on again in @exit, once the colors are black)
    call FvLeave
    jp @exit
@message:
    call MapMessage
-   ld a, $08
    call WaitForVInt
    ld a, (PauseReq)
    or a
    jp nz, @exit
    ld a, (Ctrl_1_pressed)
    and $30
    jr z, -
@exit:
    ld a, $D0                        ; (the mark off before the tiles change)
    ld ($C900), a
    call NtHome                      ; (the name table at $3800 shown)
    ld a, $08
    call WaitForVInt
    call CramBlack                   ; all colors black while the screen is put back (LABEL_3D47 makes the
    call ScreenOnNow                 ; game's picture a bit plane at a time): the colors last (the display:
    ld a, (TbParked)                 ; on, if the full view's end turned it off)
    or a
    jr z, +
    ld hl, TILEBAK_PARK
    ld de, MapTileBak
    ld bc, MAP_TILES * 32
    call SramCopy1
+   ld hl, MapTileBak                ; everything back
    ld de, $4000 + MAP_TILE0 * 32
    ld bc, MAP_TILES * 32
    call VramRaw
    call NtRestore                   ; (the second name table's tiles, if a ZOOM took them)
    ld a, (MapDunDrawn)              ; a floor's ZOOM took the dungeon view's tiles: the view again (before the
    or a                             ; screen comes back: the menu's windows stay)
    jr z, +
    ld a, FAR_VIEW_RELOAD
    call Stub_Far
+   ld hl, MAP_SAVE
    ld de, $7800
    ld b, 24
-   push bc
    push de
    ld de, MapRow
    ld bc, 64
    call SramCopy                    ; HL: on to the next row
    pop de
    push hl
    ld hl, MapRow
    ld bc, 64
    call VramRaw
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop hl
    pop bc
    djnz -
    ld a, (MapDrawn)                 ; the planet's picture took the game's tiles: load its picture again
    or a
    jr z, +
    ld a, FAR_MAP_RELOAD
    call Stub_Far
+   ld a, $08                        ; the colors back (both palettes: a town's page or a planet's took the
    call WaitForVInt                 ; background one), in the vertical blank
    ld hl, $C220
    ld de, $C000
    ld bc, 32
    call VramRaw
    ld hl, MapSat
    ld de, $C900
    ldi
    ldi
    ld de, $C980
    ldi
    ldi
    ld a, (MapSc0)
    ld ($C300), a
    ld a, (MapSc4)
    ld ($C304), a
    ld a, (MapAnim)
    ld (SceneAnim), a
    ret

ShowPage:
    ld a, (MapPage)
    cp TOWN_PAGE0
    jp nc, ShowTown
    cp 3
    jp c, MapDrawPlanet
    sub 3                            ; a part: its floor and its name index there
    ld e, a
    ld d, 0
    ld hl, PartFloor
    add hl, de
    ld a, (hl)
    ld (MapF), a
    ld hl, PartK
    add hl, de
    ld a, (hl)
    ld (MapK), a
    xor a                            ; the party's mark is a tile
    ld (MapSprMode), a
    ld a, $D0                        ; no mark sprite
    ld ($C900), a
    ld hl, MapPalette
    ld de, $C010
    ld bc, 16
    call VramRaw
    jp MapDraw

MapPageShown:                           ; A = page -> NZ if it can be shown
    cp TOWN_PAGE0
    jp nc, TownShown
    cp 3
    jr nc, @part
    ld b, a
    ld a, (MapPlanets)
    inc b
    jr +
-   rrca
+   djnz -
    and 1
    ret
@part:
    sub 3
    jp PartShown

; --- the dungeon pages: a page a part of a floor (a floor's name; the game packs several places onto some
; floors: each is a page of its own dungeon), grouped by dungeon (MapGroups: Left / Right), its floors from the
; lowest up (Up / Down) -----------------------------------------------------------------------------------------
FloorNames:                          ; A = floor -> HL = its names (MapNameTab: the count, then with a count over 1
    add a, a                         ; the cells' name indices, 128 bytes, then the names), A = the count; keeps BC
    ld e, a
    ld d, 0
    ld hl, MapNameTab
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld a, (hl)
    ret

NibbleOf:                            ; A = floor, C = cell -> A = the cell's name index (0 on a floor of one name;
    call FloorNames                  ; WALL_PART: a wall); keeps BC
    cp 2
    jr nc, +
    xor a
    ret
+   inc hl
    ld a, c
    srl a
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    ld a, (hl)
    bit 0, c
    jr nz, +
    rrca
    rrca
    rrca
    rrca
+   and $0F
    ret

PartPage:                            ; A = floor, C = a cell on it -> A = the page of its part (3 + part)
    push af
    call NibbleOf
    cp WALL_PART                     ; (a wall: the floor's first part)
    jr c, +
    xor a
+   ld b, a
    pop af
    ld e, a
    ld d, 0
    ld hl, FloorPart0
    add hl, de
    ld a, (hl)
    add a, b
    add a, 3
    ret

PartShown:                           ; A = part -> NZ if its page can be shown: the party is in it, or its floor was
    ld e, a                          ; seen and (a floor of several names) a cell of the part (MAP REVEAL = ALL:
    ld d, 0                          ; every part)
    ld hl, PartK
    add hl, de
    ld a, (hl)
    ld (PartTmpK), a
    ld hl, PartFloor
    add hl, de
    ld c, (hl)                       ; C = the floor
    ld a, (GameMode)
    cp $0B
    jr nz, @seen
    ld a, ($C30D)
    cp c
    jr nz, @seen
    push bc
    ld a, ($C30C)
    ld c, a
    ld a, ($C30D)
    call NibbleOf
    pop bc
    ld hl, PartTmpK
    cp (hl)
    jr nz, @seen
    or 1
    ret
@seen:
    push bc
    ld a, c
    ld hl, MapFloors
    call BitAddr
    ld a, (hl)
    and b
    pop bc
    ret z
    call RevealOn
    ret nz
    ld a, c
    call FloorNames
    cp 2
    jr nc, +
    or a                             ; (one name: NZ)
    ret
+   inc hl
    push hl                          ; (the cells' name indices)
    ld a, c
    call FloorBase                   ; its cells seen -> MapRow (bits)
    ld de, MapRow
    ld bc, 32
    call SramCopy1
    pop hl
    ld de, MapRow
    ld c, 1                          ; C = the cell's bit in (DE)
    ld b, 128
-   ld a, (hl)
    rrca
    rrca
    rrca
    rrca
    call @cell
    ret nz
    ld a, (hl)
    call @cell
    ret nz
    inc hl
    djnz -
    xor a
    ret
@cell:                               ; A = a cell's name index (low nibble) -> NZ: it is the part's and seen
    and $0F
    push hl
    ld hl, PartTmpK
    cp (hl)
    pop hl
    jr nz, +
    ld a, (de)
    and c
    ret nz
+   rlc c
    jr nc, +
    inc de
+   xor a
    ret

PagePlace:                           ; E = MapPage's place in MapOrder (none: 0), D = 0
    ld a, (MapPage)
    ld hl, MapOrder
    ld b, N_ORDER
    ld de, 0
-   cp (hl)
    ret z
    inc hl
    inc e
    djnz -
    ld e, d
    ret

GroupSet:                            ; A = group -> GrpFirst, GrpCount, GrpEntry
    ld l, a
    add a, a
    add a, l
    ld e, a
    ld d, 0
    ld hl, MapGroups
    add hl, de
    ld a, (hl)
    ld (GrpFirst), a
    inc hl
    ld a, (hl)
    ld (GrpCount), a
    inc hl
    ld a, (hl)
    ld (GrpEntry), a
    ret

TryPlace:                            ; A = a place in the group (GrpFirst) -> NZ, A = its page if it can be shown
    ld hl, GrpFirst
    add a, (hl)
    ld e, a
    ld d, 0
    ld hl, MapOrder
    add hl, de
    ld a, (hl)
    push af
    call MapPageShown
    pop bc
    ld a, b
    ret

GroupLand:                           ; A = group -> NZ, A = the page Left / Right shows there: a dungeon's the
    call GroupSet                    ; party's floor, else its way in's, else the floor seen nearest to that
    ld a, (GrpFirst)                 ; (the lower one first)
    ld e, a
    ld d, 0
    ld hl, MapOrder
    add hl, de
    ld a, (GrpCount)
    ld b, a
    ld a, (MapParty)
-   cp (hl)
    jr z, @party
    inc hl
    djnz -
    xor a
    ld (GrpDist), a
@try:
    ld a, (GrpEntry)                 ; the way in - GrpDist ...
    ld hl, GrpDist
    sub (hl)
    jr c, +
    call TryPlace
    ret nz
+   ld a, (GrpDist)                  ; ... and + GrpDist
    or a
    jr z, +
    ld hl, GrpEntry
    add a, (hl)
    ld hl, GrpCount
    cp (hl)
    jr nc, +
    call TryPlace
    ret nz
+   ld hl, GrpDist
    inc (hl)
    ld a, (hl)
    ld hl, GrpCount
    cp (hl)
    jr c, @try
    xor a
    ret
@party:
    ld a, (MapParty)
    or a                             ; (a page from 3 on: NZ)
    ret

MapNextPage:                            ; C = +1 / -1: MapPage = the page of the next group that way that has one
    call PagePlace                      ; (GroupLand); Z = none
    ld hl, OrderGroup
    add hl, de
    ld d, (hl)                          ; D = the group
    ld b, N_GROUPS - 1
@next:
    ld a, d
    add a, c
    cp N_GROUPS
    jr c, +
    ld a, N_GROUPS - 1                  ; before the first: the last
    bit 7, c
    jr nz, +
    xor a                               ; after the last: the first
+   ld d, a
    push bc
    push de
    call GroupLand
    pop de
    pop bc
    jr nz, @found
    djnz @next
    xor a
    ret
@found:
    ld (MapPage), a
    or 1
    ret

MapUpDown:                           ; C = +1 (up) / -1 (down): a dungeon's floor above / below that can be shown
    ld a, (MapPage)                  ; (none past its top or bottom); on a planet's or a town's page the planet
    cp TOWN_PAGE0                    ; before / after in MapOrder; Z = none
    jr nc, @planet
    cp 3
    jr c, @planet
    call PagePlace
    ld hl, OrderGroup
    add hl, de
    ld a, (hl)
    call GroupSet
    call PagePlace
    ld a, (GrpFirst)
    ld b, a
    ld a, e
    sub b
    ld (GrpDist), a                  ; (the page's place in its group)
-   ld a, (GrpDist)
    add a, c
    ld hl, GrpCount
    cp (hl)
    jr nc, @none                     ; (-1 is 255: past too)
    ld (GrpDist), a
    push bc
    call TryPlace
    pop bc
    jr z, -
    ld (MapPage), a
    or 1
    ret
@none:
    xor a
    ret
@planet:                             ; the places before (up) / after (down), round, to a planet's page shown
    ld a, c
    neg
    ld c, a
    call PagePlace
    ld b, N_ORDER - 1
@p:
    ld a, e
    add a, c
    cp N_ORDER
    jr c, +
    ld a, N_ORDER - 1
    bit 7, c
    jr nz, +
    xor a
+   ld e, a
    ld d, 0
    ld hl, MapOrder
    add hl, de
    ld a, (hl)
    cp 3
    jr nc, @pn
    push bc
    push de
    push af
    call MapPageShown
    pop hl                           ; (H = the page)
    pop de
    pop bc
    jr z, @pn
    ld a, h
    ld hl, MapPage
    cp (hl)
    jr z, @none                      ; (the only planet)
    ld (MapPage), a
    or 1
    ret
@pn:
    djnz @p
    jr @none

; a planet page: the name, the picture (built in bank 35: tiles $000-$0BF, the colors in the sprite palette),
; the party's mark (a sprite) when it is on that planet
MapDrawPlanet:
    ld a, 1
    ld (MapDrawn), a
    ld (MapSprMode), a
    xor a
    ld (MapHere), a
    ld a, $D0
    ld ($C900), a
    ld a, (MapPage)
    ld b, a
    ld hl, PlanetNames
    inc b
    jr +
-   ld e, (hl)
    ld d, 0
    inc hl
    add hl, de
+   djnz -
    call RowTop
    ld de, $7800
    call PutRow
    ld b, 22                         ; rows 1-22: blank, with a frame round the picture
    ld c, 1
@frame:
    push bc
    push de
    call RowBlank
    ld a, c
    cp PIC_ROW - 1
    jr z, @top
    cp PIC_ROW + 12
    jr z, @bottom
    jr c, +
    jr @put
+   cp PIC_ROW
    jr c, @put
    ld hl, MapRow + (PIC_COL - 1) * 2
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    ld hl, MapRow + (PIC_COL + 16) * 2
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    jr @put
@top:
    ld de, FRAME_TL << 8 | FRAME_ATTR_TOP
    ld bc, FRAME_H << 8 | FRAME_ATTR_TOP
    ld a, FRAME_ATTR_TOP | 2
    jr @hline
@bottom:
    ld de, FRAME_BL << 8 | FRAME_ATTR_BOTTOM
    ld bc, FRAME_B << 8 | FRAME_ATTR_BOTTOM
    ld a, FRAME_ATTR_BOTTOM | 2
@hline:                              ; D, E = the corner, B, C = the line, A = the right corner's attribute
    ld hl, MapRow + (PIC_COL - 1) * 2
    ld (hl), d
    inc hl
    ld (hl), e
    inc hl
    push af
    ld a, 16
-   ld (hl), b
    inc hl
    ld (hl), c
    inc hl
    dec a
    jr nz, -
    pop af
    ld (hl), d
    inc hl
    ld (hl), a
@put:
    pop de
    call PutRow
    pop bc
    inc c
    djnz @frame
    call RowBottom
    ld hl, TxtZoomHelp
    call FrameText
    call PutRow
    ld a, (MapPage)                  ; the picture, made from the ROM (a moment)
    call ViewSetup
    ld a, FAR_PLANET_TILES
    call Stub_Far
    ld de, $7800 + PIC_ROW * 64 + PIC_COL * 2
    xor a
    ld (MapScr), a                   ; the next tile
    ld b, 12
-   push bc
    push de
    ld hl, MapRow
    ld a, (MapScr)
    ld b, 16
--  ld (hl), a
    inc hl
    ld (hl), $00                     ; (the background palette: the tile set's colors)
    inc hl
    inc a
    djnz --
    ld (MapScr), a
    pop de
    push de
    ld hl, MapRow
    ld bc, 32
    call VramRaw
    pop hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    ld a, ($C309)                    ; the party's mark: on this planet itself (not in a town)
    cp 4
    ret nc
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld a, (MapPage)
    cp (hl)
    ret nz
    call PartyMT                     ; the metatile: one pixel of the picture
    ld a, d
    add a, PIC_COL * 8 - 3
    ld ($C980), a
    ld a, MT_MARK
    ld ($C981), a
    ld a, e
    add a, PIC_ROW * 8 - 4           ; (a sprite shows a line below its y)
    ld (MapSprY), a
    ld ($C900), a
    ld a, $D0
    ld ($C901), a
    ld a, 1
    ld (MapHere), a
    ld (MapShown), a
    xor a
    ld (MapBlink), a
    ret

VramRaw:                             ; BC bytes (1 or more) from HL to VRAM / CRAM at DE (VDP address form); keeps
    push de                          ; DE. In pieces of 128 bytes with the interrupts on a moment between them (the
@piece:                              ; frame interrupt plays the music: never held off a frame); each piece sets the
    ld a, b                          ; address again (the interrupt writes the VDP's too)
    or a
    jr nz, +
    ld a, c
    cp 129
    jr c, ++
+   ld a, 128
++  push bc
    ld b, a
    push af
    di
    rst $08
-   ld a, (hl)
    out ($BE), a                     ; (37 cycles a byte: safe with the display on)
    inc hl
    djnz -
    ei
    pop af
    pop bc
    push hl
    ld l, a                          ; DE on by the piece, BC down by it
    ld h, 0
    ex de, hl
    add hl, de
    ex de, hl
    ld a, c
    sub l
    ld c, a
    jr nc, +
    dec b
+   pop hl
    ld a, b
    or c
    jr nz, @piece
    pop de
    ret

RevealOn:                            ; NZ = MAP REVEAL = ALL (everything shown, as if seen; the records stay as
    ld a, (OptByte0)                 ; explored, so SEEN shows them again)
    and REVEAL_BIT
    ret
RevealSeen:                          ; MAP REVEAL = ALL: MapSeen all seen
    ld hl, MapSeen
    ld b, 32
RevealFill:                          ; MAP REVEAL = ALL: B bytes at HL = $FF
    call RevealOn
    ret z
-   ld (hl), $FF
    inc hl
    djnz -
    ret

ScreenOff:                           ; the display off (register 1 = $A0: the backdrop only) while the full view
    ld a, $A0                        ; is taken down or written: nothing half made is seen
    jr +
ScreenOnNow:                         ; the display on (MAP's register 1 = $E0): in a vertical blank, or with all
    ld a, $E0                        ; colors black
+   di
    out ($BF), a
    ld a, $81
    out ($BF), a
    ei
    ret

; --- the loading screen: a new page or view is drawn into the name table not shown, while the one shown has the
; frame (with the new name as soon as the page writes it: NtMirror), black inside; then it is shown at once -------
PageLoad:                            ; Left / Right, back from the full view: ShowPage behind the loading screen
    ld a, $D0
    ld ($C900), a                    ; (no mark on the loading screen)
    call NtHome                      ; ($3800 shown, NtDraw = NT2)
    call NtPrep                      ; ($2800's tiles kept in the cartridge RAM)
    ld d, NT2
    ld bc, MT_BLACK << 8 | MAP_ATTR
    call LoadScreen
    call NtShow2
    ld a, 1
    ld (NtMirror), a
    ld a, $78
    ld (NtOut), a                    ; (ViewOut: $3800)
    call ShowPage
    xor a
    ld (NtMirror), a
    jp NtShow1

LoadScreen:                          ; the frame without words into the name table at D (VDP address high byte),
    ld e, 0                          ; inside tile B, attribute C (black)
    push bc
    push de
    call RowTopPlain
    pop de
    call LsRow
    pop bc
    ld a, 22
-   push af
    push bc
    push de
    ld d, b
    ld e, c
    call RowFill
    call RowSides
    pop de
    call LsRow
    pop bc
    pop af
    dec a
    jr nz, -
    call RowBottom                   ; (keeps DE)
LsRow:                               ; MapRow -> the name table row at DE; DE on to the next
    ld hl, MapRow
    ld bc, 64
    call VramRaw                     ; (keeps DE)
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    ret

NtShow2:                             ; after the next frame interrupt: $2800 shown, $3800 drawn next; the display on
    ld a, $08
    call WaitForVInt
    ld b, $FB
    ld a, $78
    jr +
NtShow1:                             ; after the next frame interrupt: $3800 shown, $2800 drawn next; the display on
    ld a, $08
    call WaitForVInt
    ld b, $FF
    ld a, NT2
+   ld (NtDraw), a
    xor a
    ld (NtPend), a
    call NtReg2
    jp ScreenOnNow

SprBlack:                            ; the sprite palette's 16 colors black
    ld de, $C010
    ld b, 16
    jr +
CramBlack:                           ; all 32 colors black
    ld de, $C000
    ld b, 32
+   di
    rst $08
    xor a
-   out ($BE), a
    push af
    pop af
    djnz -
    ei
    ret

; --- a ZOOM step without tearing: drawn into the name table not shown, which the next frame interrupt shows ---
NtApply:                             ; (just after a frame interrupt) NtPend: show NtDraw, the other one is drawn next
    ld a, (NtPend)
    or a
    ret z
    xor a
    ld (NtPend), a
    ld a, (NtDraw)
    cp $78
    ld b, $FF                        ; register 2: $FF = $3800, $FB = $2800
    jr z, +
    ld b, $FB
+   xor $78 - NT2                    ; (the other one: $78 <-> $68)
    ld (NtDraw), a
NtReg2:                              ; register 2 = B
    di
    ld a, b
    out ($BF), a
    ld a, $82
    out ($BF), a
    ei
    ret

NtHome:                              ; the name table at $3800 shown again (all other drawing goes there)
    xor a
    ld (NtPend), a
    ld (NtRows), a
    ld a, (NtDraw)
    cp NT2
    ret z
    ld a, NT2
    ld (NtDraw), a
    ld a, $08
    call WaitForVInt
    ld b, $FF
    jr NtReg2

NtPrep:                              ; before a ZOOM step: NtOut = the table not shown; the second one has the
    ld a, (NtDraw)                   ; frame rows of the first (its tiles kept the first time)
    ld (NtOut), a
    cp NT2
    ret nz
    ld a, (NtRows)
    or a
    ret nz
    inc a
    ld (NtRows), a
    ld a, (NtSaved)
    or a
    jr nz, @rows
    inc a
    ld (NtSaved), a
    ld de, NT2 << 8                  ; VRAM $2800-$2DFF (rows 0-23 of the second table) -> the cartridge RAM
    ld hl, NT2_PARK
    ld b, 24
-   push bc
    push hl
    push de
    ld hl, MapRow
    ld bc, 1 << 8 | 64
    call CopyFromVram
    pop de
    pop hl
    push de
    ld de, MapRow
    ex de, hl
    ld bc, 64
    call SramCopy1                   ; (DE: on by 64)
    ex de, hl
    pop de
    call NtNext
    pop bc
    djnz -
@rows:
    ld de, $7800                     ; rows 0 and 23 as the first table has them
    call NtRowCopy
    ld de, $7800 + 23 * 64
NtRowCopy:                           ; the row at DE of $3800 -> the same row of the second table
    push de
    ld hl, MapRow
    ld bc, 1 << 8 | 64
    call CopyFromVram
    pop de
    ld a, d
    sub $78 - NT2
    ld d, a
    ld hl, MapRow
    ld bc, 64
    jp VramRaw

NtNext:                              ; DE (VRAM) on a row; HL (the cartridge RAM) to NT2_PARK2 after row 19
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    ld a, e
    cp $00
    ret nz
    ld a, d
    cp NT2 + 5                       ; (row 20 = $6D00)
    ret nz
    ld hl, NT2_PARK2
    ret

NtRestore:                           ; (MAP's end) the second table's tiles back, if a ZOOM took them
    ld a, (NtSaved)
    or a
    ret z
    xor a
    ld (NtSaved), a
    ld de, NT2 << 8
    ld hl, NT2_PARK
    ld b, 24
-   push bc
    push de
    ld de, MapRow
    ld bc, 64
    call SramCopy1                   ; (HL: on by 64)
    pop de
    push hl
    ld hl, MapRow
    ld bc, 64
    call VramRaw                     ; (keeps DE)
    pop hl
    call NtNext
    pop bc
    djnz -
    ret

CellValue:                           ; A = cell of the floor shown -> A = its value (0-15); keeps BC, DE
    push de
    ld e, a
    ld a, (MapHere)
    or a
    jr z, +
    ld l, e                          ; the party's floor: as it is now (doors open)
    ld h, $CB
    ld a, (hl)
    and $0F
    pop de
    ret
+   ld hl, 0                         ; another: from the ROM's layouts (MapLay)
    ld a, e
    srl a
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    push bc
    ld bc, MapLay
    add hl, bc
    pop bc
    ld a, (hl)
    bit 0, e
    jr nz, +
    rrca
    rrca
    rrca
    rrca
+   and $0F
    pop de
    ret

CellTile:                            ; A = cell of the floor shown -> A = its map tile; keeps C
    push bc
    ld d, a
    ld hl, MapSeen
    call BitAddr
    ld a, (hl)
    and b
    ld a, MT_BLACK
    jr z, @end
    ld a, d
    call CellValue
    cp 8
    jr z, @object
    ld e, a
    ld d, 0
    ld hl, CellTiles
    add hl, de
    ld a, (hl)
@end:
    pop bc
    ret
@object:                             ; a chest or an event, else a pit
    ld hl, MapObjects
    ld a, (MapF)
    ld c, a
-   ld a, (hl)
    cp $FF
    ld a, MT_PIT
    jr z, @end
    ld a, (hl)
    inc hl
    cp c
    jr nz, +
    ld a, (hl)
    cp d
    jr z, @found
+   inc hl
    inc hl
    inc hl
    inc hl
    jr -
@found:
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)                       ; its flag
    inc hl
    ld c, (hl)                       ; its kind
    ld b, 0                          ; B = 1: done ($FF)
    ld a, d
    cp $C0
    jr c, +
    ld a, (de)
    inc a
    jr nz, +
    inc b
+   ld a, c
    and $7F
    cp 2
    jr nc, @event
    bit 7, c                         ; hidden at the start: $FF = no chest (yet)
    jr z, +
    dec b
    ld a, MT_FLOOR
    jr z, @end
    inc b
+   dec b
    ld a, MT_CHEST
    jr nz, @end
    ld a, MT_OPENED
    jr @end
@event:
    dec b
    ld a, MT_EVENT
    jr nz, @end
    ld a, MT_FLOOR
    jr @end

; the screen: the name in the top frame, the map (16 x 16 tiles) with the key beside it, the help line
MapDraw:
    ld a, FAR_MAP_LAYOUT
    call Stub_Far
    ld a, (MapF)
    call FloorBase
    ld de, MapSeen
    ld bc, 32
    call SramCopy1
    call RevealSeen                  ; (ALL: the whole floor)
    call PartMask                    ; (a floor of several names: only the part's cells)
    xor a
    ld (MapHere), a
    ld a, (GameMode)
    cp $0B
    jr nz, +
    ld a, (MapF)
    ld hl, $C30D
    cp (hl)
    jr nz, +
    ld a, ($C30C)                    ; (the party on the floor: in this part?)
    ld c, a
    ld a, (MapF)
    call NibbleOf
    ld hl, MapK
    cp (hl)
    jr nz, +
    ld a, 1
    ld (MapHere), a
    ld a, ($C30C)
    ld (MapPos), a
+   call PartName                    ; HL = the name: length, tiles
    call RowTop
    ld de, $7800
    call PutRow
    ld a, 1
    ld (MapScr), a
    ld c, 0                          ; C = the cell starting the next map row
@row:
    push de
    call RowBlank
    ld a, (MapScr)
    cp MAP_TOP
    jr c, @key
    cp MAP_TOP + 16
    jr nc, @key
    ld hl, MapRow + MAP_LEFT * 2
    ld b, 16
-   push bc
    push hl
    ld a, c
    call CellTile
    pop hl
    pop bc
    push af
    ld a, (MapHere)
    or a
    jr z, +
    ld a, (MapPos)
    cp c
    jr nz, +
    pop af
    call YouTile
    push af
+   pop af
    ld (hl), a
    inc hl
    ld (hl), MAP_ATTR
    inc hl
    inc c
    djnz -
@key:                                ; the key: on every other row from row 2, a tile and its word
    ld a, (MapScr)
    bit 0, a
    jr nz, @put
    sub 2
    jr c, @put
    srl a
    cp MAP_KEYS
    jr nc, @put
    push bc
    ld l, a
    add a, a
    add a, a
    add a, l
    add a, a
    add a, l                         ; x 11
    ld e, a
    ld d, 0
    ld hl, MapKey
    add hl, de
    ld a, (hl)
    inc hl
    ld de, MapRow + 19 * 2
    ld (de), a
    inc de
    ld a, MAP_ATTR
    ld (de), a
    ld de, MapRow + 21 * 2
    ld b, 10
    call PutTiles
    pop bc
@put:
    pop de
    push bc
    call PutRow
    pop bc
    ld hl, MapScr
    inc (hl)
    ld a, (hl)
    cp 23
    jp c, @row
    call RowBottom
    call FloorZoomOk
    ld hl, TxtZoomHelp
    jr nz, +
    ld hl, TxtMapHelp
+   call FrameText
    call PutRow
    xor a
    ld (MapBlink), a
    inc a
    ld (MapShown), a
    ret

YouTile:                             ; A = the party's mark (it faces Dungeon_direction)
    ld a, ($C30A)
    and 3
    add a, MT_YOU_N
    ret

NameCell:                            ; A = the cell whose name is shown: the party's, else the first seen
    ld a, (MapHere)                  ; cell that is not a wall
    or a
    ld a, (MapPos)
    ret nz
    ld c, 0
-   ld a, c
    ld hl, MapSeen
    call BitAddr
    ld a, (hl)
    and b
    jr z, +
    ld a, c
    call CellValue
    and 7
    cp 1
    ld a, c
    ret nz
+   inc c
    jr nz, -
    xor a
    ret

PartName:                            ; HL = the name of the part shown (MapF, MapK): length, tiles
    ld a, (MapF)
    call FloorNames
    inc hl
    cp 2
    jr c, +
    ld de, 128                       ; (past the cells' name indices)
    add hl, de
+   ld a, (MapK)
    or a
    ret z
    ld b, a
-   ld e, (hl)
    ld d, 0
    inc hl
    add hl, de
    djnz -
    ret

; a floor of several names: MapSeen keeps only the part's cells and the walls that touch them (also corner to
; corner). MapRow: the part's cells (bits as MapSeen's: a row 2 bytes, bit = column), MapRow + 32: the walls.
PartMask:
    ld a, (MapF)
    call FloorNames
    cp 2
    ret c
    inc hl
    push hl
    ld hl, MapRow
    ld b, 64
    xor a
-   ld (hl), a
    inc hl
    djnz -
    pop hl                           ; HL = the cells' name indices (a nibble a cell, the even cell high)
    ld de, MapRow
    ld c, 1                          ; C = the cell's bit in (DE)
    ld b, 128
-   ld a, (hl)
    rrca
    rrca
    rrca
    rrca
    call @cell
    ld a, (hl)
    call @cell
    inc hl
    djnz -
    ld b, 0                          ; each row B: MapSeen &= the part's | (walls & the part's grown by a cell)
@row:
    ld a, b
    dec a
    call GrowRow
    ex de, hl
    ld a, b
    call GrowRow
    call OrDeHl
    ld a, b
    inc a
    call GrowRow
    call OrDeHl                      ; DE = the part's cells of rows B - 1 to B + 1, a cell wider
    ld a, b
    add a, a
    ld l, a
    ld h, 0
    push hl
    push bc
    ld bc, MapRow + 32
    add hl, bc
    ld a, (hl)                       ; & the walls
    and e
    ld e, a
    inc hl
    ld a, (hl)
    and d
    ld d, a
    ld bc, -33
    add hl, bc                       ; (row B's part cells, MapRow + 2B)
    ld a, (hl)
    or e
    ld e, a
    inc hl
    ld a, (hl)
    or d
    ld d, a
    pop bc
    pop hl
    push bc
    ld bc, MapSeen
    add hl, bc
    ld a, (hl)
    and e
    ld (hl), a
    inc hl
    ld a, (hl)
    and d
    ld (hl), a
    pop bc
    inc b
    ld a, b
    cp 16
    jr c, @row
    ret
@cell:                               ; A = a cell's name index (low nibble): its bit C in (DE) (the part's) or in
    and $0F                          ; (DE + 32) (a wall); C, DE on to the next cell
    push hl
    ld hl, MapK
    cp (hl)
    jr nz, +
    ld a, (de)
    or c
    ld (de), a
    jr ++
+   cp WALL_PART
    jr nz, ++
    ld hl, 32
    add hl, de
    ld a, (hl)
    or c
    ld (hl), a
++  pop hl
    rlc c
    ret nc
    inc de
    ret

GrowRow:                             ; A = row (-1 to 16) -> HL = its part cells (MapRow) with the cells left and
    cp 16                            ; right of them (outside the floor: none); keeps BC, DE
    jr c, +
    ld hl, 0
    ret
+   push de
    add a, a
    ld e, a
    ld d, 0
    ld hl, MapRow
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                       ; DE = the row (bit = column)
    ld h, d
    ld l, e
    add hl, hl                       ; HL = it moved a column right ...
    ld a, l
    or e
    ld l, a
    ld a, h
    or d
    ld h, a
    srl d                            ; ... and left
    rr e
    ld a, l
    or e
    ld l, a
    ld a, h
    or d
    ld h, a
    pop de
    ret

OrDeHl:                              ; DE |= HL
    ld a, e
    or l
    ld e, a
    ld a, d
    or h
    ld d, a
    ret

PutRow:                              ; MapRow to the screen row at DE (DE: the next row); while a page is drawn
    ld a, (NtMirror)                 ; behind the loading screen, its rows 0 and 23 (the name, the help line) also
    or a                             ; go to the loading screen ($2800, shown)
    jr z, PutRowNow
    ld a, d
    cp $78
    jr nz, +
    ld a, e
    or a
    jr z, @both
    jr PutRowNow
+   cp $7D
    jr nz, PutRowNow
    ld a, e
    cp $C0
    jr nz, PutRowNow
@both:
    push de
    ld a, d
    sub $78 - NT2
    ld d, a
    call PutRowNow
    pop de
PutRowNow:
    ld hl, MapRow
    ld bc, 1 << 8 | 64
    jp DrawFromBank27Now             ; (as the game's windows: with the letters' case of LETTERS)

PutTiles:                            ; B tiles from HL to MapRow at DE, attribute $10
-   ld a, (hl)
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    inc de
    inc hl
    djnz -
    ret

RowFill:                             ; MapRow = 32 x (tile D, attribute E)
    ld hl, MapRow
    ld b, 32
-   ld (hl), d
    inc hl
    ld (hl), e
    inc hl
    djnz -
    ret

RowBlank:                            ; the frame's sides, blanks between; keeps C, DE
    push de
    ld de, $C0 << 8 | $10
    call RowFill
    pop de
RowSides:                            ; the frame's sides in MapRow (columns 0 and 31); keeps BC, DE
    ld hl, MapRow
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    ld hl, MapRow + 62
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    ret

RowTopPlain:                         ; the top frame, no name
    ld de, FRAME_H << 8 | FRAME_ATTR_TOP
    call RowFill
    ld hl, MapRow
    ld (hl), FRAME_TL
    inc hl
    ld (hl), FRAME_ATTR_TOP
    ld hl, MapRow + 62
    ld (hl), FRAME_TR
    inc hl
    ld (hl), FRAME_ATTR_TOP | 2
    ret

RowTop:                              ; the top frame with the name at HL (length, tiles) in its middle
    push hl
    call RowTopPlain
    pop hl
FrameText:                           ; the text at HL (length, tiles) in the middle of the frame row in MapRow,
    push de                          ; with a blank on each side; keeps DE
    ld a, (hl)
    inc hl
    ld b, a
    add a, 2
    neg
    add a, 32
    srl a                            ; the first column
    add a, a
    ld e, a
    ld d, 0
    push hl
    ld hl, MapRow
    add hl, de
    ex de, hl
    pop hl
    ld a, $C0
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    inc de
    call PutTiles
    ld a, $C0
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    pop de
    ret

RowBottom:                           ; keeps DE
    push de
    ld de, FRAME_B << 8 | FRAME_ATTR_BOTTOM
    call RowFill
    ld hl, MapRow
    ld (hl), FRAME_BL
    inc hl
    ld (hl), FRAME_ATTR_BOTTOM
    ld hl, MapRow + 62
    ld (hl), FRAME_BR
    inc hl
    ld (hl), FRAME_ATTR_BOTTOM | 2
    pop de
    ret

MapMessage:                          ; the frame, "MAP" in it, the text at HL (two lines: length, tiles)
    push hl
    ld hl, TxtMapTitle
    call RowTop
    ld de, $7800
    call PutRow
    call RowBlank
    ld b, 10
-   push bc
    call PutRow
    pop bc
    djnz -
    pop hl
    ld b, 2
-   push bc
    push de
    push hl
    call RowBlank
    pop hl
    ld a, (hl)
    inc hl
    ld b, a
    neg
    add a, 32
    and $FE                          ; centered (the column x 2)
    ld e, a
    ld d, 0
    push hl
    ld hl, MapRow
    add hl, de
    ex de, hl
    pop hl
    call PutTiles
    pop de
    push hl
    call PutRow
    call RowBlank                    ; a blank row under each line
    call PutRow
    pop hl
    pop bc
    djnz -
    ld b, 8
-   push bc
    call PutRow
    pop bc
    djnz -
    call RowBottom
    jp PutRow

MapBlinkTick:                        ; the party's mark blinks
    ld a, (MapHere)
    or a
    ret z
    ld hl, MapBlink
    inc (hl)
    ld a, (hl)
    and $0F
    ret nz
    ld a, (MapShown)
    xor 1
    ld (MapShown), a
    ld b, a
    ld a, (MapSprMode)
    or a
    jr z, @floor
    ld a, (MapSprY)                  ; a planet or a town: the sprite on / off
    dec b
    jr z, +
    ld a, $D0
+   ld ($C900), a
    ret
@floor:
    ld a, b
    or a
    ld a, (MapPos)
    jr z, +
    call YouTile
    jr ++
+   call CellTile
++  ld c, a                          ; C = the tile
    ld a, (ViewLook)
    or a
    jp nz, ZoomCell
    ld a, (MapPos)
    and $F0                          ; (row x 16) -> the screen row's address
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl                       ; row x 64
    ld a, (MapPos)
    and $0F
    add a, a
    ld e, a
    ld d, 0
    add hl, de
    ld de, $7800 + MAP_TOP * 64 + MAP_LEFT * 2
    add hl, de
    ex de, hl
    di
    rst $08
    ld a, c
    out ($BE), a
    push af
    pop af
    ld a, MAP_ATTR
    out ($BE), a
    ei
    ret

; the key: 11 bytes an entry (the tile and 10 letters)
MapKey:
    .DB MT_UP
    .ASC "UPSTAIRS  "
    .DB MT_DOWN
    .ASC "DOWNSTAIRS"
    .DB MT_XUP
    .ASC "EXIT      "
    .DB MT_DOOR
    .ASC "DOOR      "
    .DB MT_LOCKED
    .ASC "LOCKED    "
    .DB MT_MAGIC
    .ASC "MAGIC DOOR"
    .DB MT_CHEST
    .ASC "CHEST     "
    .DB MT_EVENT
    .ASC "EVENT     "
    .DB MT_PIT
    .ASC "PIT       "
    .DB MT_SECRET
    .ASC "FAKE WALL "
TxtMapHelp:  .DB 19                  ; in the bottom frame (left / right: a place, up / down: a floor, a planet)
             .ASC "ARROWS PAGE  1 BACK"
TxtZoomHelp: .DB 27                  ; a page with a ZOOM (button 2)
             .ASC "ARROWS PAGE  2 ZOOM  1 BACK"
TxtLookHelp: .DB 21                  ; in the ZOOM
             .ASC "ARROWS MOVE  1 2 BACK"
TxtMapTitle: .DB 3
             .ASC "MAP"
TxtNeedRam:  .DB 22                  ; MapMessage: two lines, each its length and tiles
             .ASC "THE MAP NEEDS 32 KB OF"
             .DB 14
             .ASC "CARTRIDGE RAM."
TxtNoMap:    .DB 16
             .ASC "NOTHING HAS BEEN"
             .DB 13
             .ASC "EXPLORED YET."
.ENDS

; --- a town's page at half size (the areas: view_inc in build/moved.inc) ------------------------------------
; One tile a metatile (tiles $000-$0BF, made from the ROM by ViewBuild in bank 35; the background palette = the
; area's 16 colors); the screen shows 30 x 22 of them on rows 1-22 under the name, over the help line. Each row's
; metatiles come from the ROM's screens (MtRow), their tiles from VS_MAP. ViewSetup also serves the planets (the
; full view, TownHere).
.SECTION "map_view" FREE
AreaAddr:                            ; A = area -> HL = its ViewArea entry (16 bytes); keeps BC, DE
    push de
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, ViewArea
    add hl, de
    pop de
    ret

PartyMT:                             ; D, E = the metatile the party stands on (on its tile set's 128 x 96 map):
    ld hl, ($C301)                   ; the camera + (128, 96)
    ld de, 128
    add hl, de
    ld a, h
    and $07
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, h                          ; (x / 16 = the high byte after x 16)
    ld a, ($C306)                    ; y: screens of 12 metatiles, 192 lines
    and $07
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a                         ; x 12
    ld b, a
    ld a, ($C305)
    add a, 96
    jr c, +
    cp 192
    jr c, ++
+   sub 192                          ; the next screen (a line of 192 or more)
    ld c, a
    ld a, b
    add a, 12
    ld b, a
    ld a, c
++  rrca
    rrca
    rrca
    rrca
    and $0F
    add a, b
    cp 96
    jr c, +
    sub 96                           ; (round the planet)
+   ld e, a
    ret

ViewSetup:                           ; A = area: ViewA, its tile set, screens and size, the party's metatile in it
    ld (ViewA), a                    ; (ViewPX / PY)
    call AreaAddr
    inc hl
    ld a, (hl)
    ld (ViewSx), a
    inc hl
    ld a, (hl)
    ld (ViewSy), a
    inc hl
    ld a, (hl)
    ld (ViewW), a
    inc hl
    ld a, (hl)
    ld (ViewH), a
    push hl
    ld de, 8
    add hl, de                       ; +12: the tile set
    ld a, (hl)
    ld (ViewTs), a
    pop hl
    ld de, 5
    add hl, de                       ; +9: flags
    ld a, (hl)
    ld (ViewWrap), a
    ld a, $FF
    ld (ViewPX), a
    ld a, (MapPlanetOk)              ; the party's place is known on a map only
    or a
    ret z
    inc hl                           ; +10: the planet
    ld a, (ViewWrap)
    or a
    jr z, @town
    ld a, ($C309)                    ; a planet: the party is on its map (not in a town)
    cp 4
    ret nc
    push hl
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld a, (hl)
    pop hl
    cp (hl)
    ret nz
    jr @pos
@town:
    inc hl
    inc hl                           ; +12: the tile set
    ld a, ($C308)
    cp (hl)
    ret nz
    dec hl
    dec hl
@pos:
    inc hl
    inc hl
    inc hl                           ; +13: the area's first column on the tile set's map
    push hl
    call PartyMT
    pop hl
    ld a, d
    sub (hl)
    ret c
    ld b, a
    ld a, (ViewW)
    dec a
    cp b
    ret c
    inc hl
    ld a, e
    sub (hl)
    ret c
    ld c, a
    ld a, (ViewH)
    dec a
    cp c
    ret c
    ld a, b
    ld (ViewPX), a
    ld a, c
    ld (ViewPY), a
    ret

ViewHome:                            ; ViewOX / OY: the party in the middle (else the area's middle); an area
    ld a, (ViewW)                    ; smaller than the screen in its middle
    ld b, a
    ld a, (ViewPX)
    ld c, a
    ld e, 32
    call HomeAxis
    ld (ViewOX), a
    ld a, (ViewH)
    ld b, a
    ld a, (ViewPX)
    inc a
    jr z, +                          ; (A = 0: not in it)
    ld a, (ViewPY)
    inc a
+   dec a
    ld c, a                          ; ($FF when ViewPX is)
    ld e, 24
    call HomeAxis
    ld (ViewOY), a
    ret

HomeAxis:                            ; B = the size, C = the party ($FF: none), E = the screen's -> A = the first
    ld a, c                          ; metatile on the screen
    inc a
    jr nz, +
    ld a, b
    srl a
    ld c, a                          ; none: the middle
+   dec e                            ; (inside the frame: E - 2, from screen column / row 1)
    dec e
    ld a, b
    sub e
    jr nc, @big
    neg                              ; smaller: in its middle (negative)
    srl a
    inc a
    neg
    ret
@big:
    ld d, a                          ; D = the last first metatile inside
    srl e
    ld a, c
    sub e
    jr nc, +
    xor a
+   cp d
    jr c, +
    ld a, d
+   dec a                            ; (the frame covers screen column / row 0)
    ret

TownHere:                            ; the town the party is in: NZ, A = its page (ViewSetup done for it)
    ld a, ($C308)
    cp 4
    jr c, @none
    ld a, 3
-   push af
    call ViewSetup
    ld a, (ViewPX)
    inc a
    jr nz, @found
    pop af
    inc a
    cp N_AREAS
    jr c, -
@none:
    xor a
    ret
@found:
    pop af
    add a, TOWN_AREA
    ret                              ; (NZ: the page is 64 or more)

TownShown:                           ; A = page (a town) -> NZ if it can be shown: opened on a map, visited
    sub TOWN_AREA
    ld b, a
    ld a, (MapPlanetOk)
    or a
    ret z
    call RevealOn                    ; (ALL: every town)
    ret nz
    ld a, b
    call AreaAddr
    ld de, 11
    add hl, de
    ld a, (hl)                       ; its place (TELEPORT's visited bit)
    ld c, a
    and 7
    ld b, a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld e, a
    ld d, 0
    ld hl, Visited
    add hl, de
    ld a, (hl)
    inc b
    jr +
-   rrca
+   djnz -
    and 1
    ret

ShowTown:                            ; MapPage = a town: the picture in the middle (the party, if it is in it)
    sub TOWN_AREA
    call ViewSetup
    call ViewHome
    jp ViewDraw

ZoomIn:                              ; button 2 on a page: a floor's ZOOM, a planet's or a town's full view
    xor a
    ld (ViewLook), a
    ld a, (MapPage)
    cp TOWN_PAGE0
    jr nc, @town
    cp 3
    jp nc, ZoomFloor
    call ViewSetup
    jp FvEnter
@town:
    sub TOWN_AREA
    call ViewSetup
    jp FvEnter

ViewDraw:                            ; the town ViewA from ViewOX / OY, with its name and the help line
    ld a, 1
    ld (MapDrawn), a
    ld (MapSprMode), a
    xor a
    ld (MapHere), a
    ld a, $D0
    ld ($C900), a
    ld a, (ViewA)                    ; the name in the top frame
    add a, a
    ld e, a
    ld d, 0
    ld hl, ViewName
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call RowTop
    ld de, $7800
    call PutRow
    ld de, MT_BLACK << 8 | MAP_ATTR  ; rows 1-22 black while the tiles change, the frame's sides
    call RowFill
    call RowSides
    ld b, 22
    ld de, $7840
-   push bc
    ld hl, MapRow
    ld bc, 64
    call VramRaw
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    call ViewHelp
    xor a
    ld (VNoTiles), a
    ld a, FAR_VIEW_BUILD             ; the tiles -> $000-, made from the ROM (a moment)
    call Stub_Far
    ld hl, OutPal                    ; their colors -> the background palette (the letters' 1 and 2 stay)
    ld de, $C000
    ld bc, 16
    call VramRaw
ViewRedraw:                          ; rows 1-22 made (VCache), to the screen (NtOut), and the party's mark
    xor a
    ld (VcC0), a
    ld a, 32
    ld (VcN), a
    ld a, 1
-   push af
    call ViewCells
    pop af
    inc a
    cp 23
    jr c, -
    call ViewOut
    jp ViewMark

ViewOut:                             ; VCache -> rows 1-22 of the name table at NtOut (32 x 22 cells): columns 1-30,
    ld a, (NtOut)                    ; the frame's sides on 0 and 31 (the area as before: the frame covers its edge,
    ld d, a                          ; as rows 0 and 23 do)
    ld e, $40
    ld hl, VCache
    ld c, 22
--  di
    rst $08
    ld a, FRAME_L
    out ($BE), a
    inc hl                           ; (column 0's cell)
    ld a, FRAME_ATTR_L
    nop
    nop
    out ($BE), a
    ld b, 30
-   ld a, (hl)
    inc hl
    cp VC_BLACK
    jr z, @black
    out ($BE), a                     ; (26 cycles or more between two writes: safe with the display on)
    xor a
    jr @attr
@black:
    ld a, MT_BLACK
    out ($BE), a
    ld a, MAP_ATTR
    jr @attr
@attr:
    out ($BE), a
    djnz -
    inc hl                           ; (column 31's cell)
    ld a, FRAME_R
    out ($BE), a
    ld a, FRAME_ATTR_R
    nop
    nop
    nop
    out ($BE), a
    ei
    ld a, e                          ; the next row
    add a, 64
    ld e, a
    jr nc, +
    inc d
+   dec c
    jr nz, --
    ret

ViewHelp:                            ; the help line in the bottom frame (row 23)
    call RowBottom
    ld hl, TxtZoomHelp               ; (every town has its full view)
    call FrameText
    ld de, $7800 + 23 * 64
    jp PutRow

ViewCells:                           ; screen row A (1-22), columns VcC0 to VcC0 + VcN - 1: the area's cells there
    ld (ViewS), a                    ; (row ViewOY + A, columns from ViewOX) -> VCache (VC_BLACK: none / not seen)
    call VcAddr
    ld a, (VcN)
    ld b, a
-   ld (hl), VC_BLACK
    inc hl
    djnz -
    ld a, (ViewS)
    ld hl, ViewOY
    add a, (hl)
    ld c, a                          ; C = the metatile row
    ld a, (ViewH)
    ld b, a
    ld a, c
    cp b                             ; (a negative row is 128 or more: outside too)
    ret nc
    ld a, (ViewSy)                   ; MrY = the row on the tile set's map
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a                         ; (x 12)
    add a, c
    ld (MrY), a
    ld a, (ViewOX)                   ; the screen columns inside the area, of those wanted
    ld e, 0
    bit 7, a
    jr z, +
    neg
    ld e, a                          ; (the area starts right of column 0)
+   ld a, (VcC0)
    cp e
    jr c, +
    ld e, a                          ; E = the first screen column made
+   ld a, (ViewW)
    ld hl, ViewOX
    sub (hl)                         ; the screen column after the area's last ...
    cp 33
    jr c, +
    ld a, 32                         ; ... or the screen's end
+   ld d, a
    ld a, (VcC0)
    ld hl, VcN
    add a, (hl)                      ; the column after the last one wanted
    cp d
    jr c, +
    ld a, d
+   sub e
    ret z
    ret c
    ld b, a                          ; B = the cells
    ld (MrN), a
    ld a, (ViewOX)
    add a, e
    ld c, a                          ; the area's column
    ld a, (ViewSx)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, c
    ld (MrX), a
    ld hl, ViewBuf
    ld (MrDst), hl
    push bc
    push de
    call MtRow
    pop de
    pop bc
    ld a, e
    call VcCol
    ld de, ViewBuf
-   ld a, (de)
    call MtTile
    ld (hl), a
    inc hl
    inc de
    djnz -
    ret
VcAddr:                              ; HL = VCache at row ViewS (1-22), column VcC0 (VcCol: column A); keeps BC, DE
    ld a, (VcC0)
VcCol:
    push de
    ld e, a
    ld a, (ViewS)
    dec a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, 0
    add hl, de
    ld de, VCache
    add hl, de
    pop de
    ret

MtTile:                              ; A = a metatile -> A = its tile (VS_MAP); keeps BC, DE, HL
    push hl
    push bc
    ld l, a
    ld h, VS_MAP >> 8
    ld c, $08
    call SramRd
    ld a, b
    pop bc
    pop hl
    ret

; MtRow (also FAR_MT_ROW): MrN (1-128) metatiles of the map's row MrY (0-95) from column MrX (round at 128) ->
; (MrDst), from the screens' runs in the ROM (VScrBank, VScrTab: ViewBuild), slot 1 with the interrupts off a
; screen at a time
MtRow:
    ld a, (MrY)                      ; the screen row, and the row in it
    ld c, 0
-   cp 12
    jr c, +
    sub 12
    inc c
    jr -
+   ld b, a
    ld a, c
    ld (MrSy), a
    ld a, b
    add a, a
    add a, a
    add a, a
    add a, a
    ld b, a                          ; B = the screen's cells before the row
@seg:
    ld a, (MrN)
    or a
    ret z
    push bc
    ld a, (MrX)                      ; the cells before the first one wanted
    and 15
    add a, b
    ld (MrSkip), a
    ld a, (MrX)                      ; the cells taken from this screen: to its edge, or MrN
    and 15
    neg
    add a, 16
    ld c, a
    ld a, (MrN)
    cp c
    jr c, +
    ld a, c
+   ld (MrTake), a
    ld a, (MrX)
    rrca
    rrca
    rrca
    rrca
    and 7
    ld b, a
    ld a, (MrSy)
    ld c, a
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    call ScrAddr                     ; HL = the screen's runs
    ld de, (MrDst)
    ld a, (MrSkip)
    ld c, a                          ; C = the cells still to skip
@run:
    ld a, (hl)                       ; a run (the screen's end is never reached: 192 cells)
    inc hl
    bit 7, a
    jr nz, @lit
    ld b, a                          ; a repeat of B: skipped whole?
    ld a, c
    sub b
    jr c, +
    ld c, a
    inc hl
    jr @run
+   neg                              ; B - C of it are wanted
    ld b, a
    ld c, 0
    ld a, (hl)
    inc hl
-   ld (de), a
    inc de
    push af
    ld a, (MrTake)
    dec a
    ld (MrTake), a
    jr z, @full
    pop af
    djnz -
    jr @run
@lit:
    and $7F
    ld b, a                          ; a literal run of B: skipped whole?
    ld a, c
    sub b
    jr c, +
    ld c, a
    ld a, l
    add a, b
    ld l, a
    jr nc, @run
    inc h
    jr @run
+   ld a, l                          ; C of it skipped
    add a, c
    ld l, a
    jr nc, +
    inc h
+   ld a, b
    sub c
    ld b, a
    ld c, 0
-   ld a, (hl)
    inc hl
    ld (de), a
    inc de
    ld a, (MrTake)
    dec a
    ld (MrTake), a
    jr z, @done
    djnz -
    jr @run
@full:
    pop af
@done:
    ld a, 1
    ld ($FFFE), a
    pop af
    jp po, +
    ei
+   ld (MrDst), de
    ld a, (MrX)                      ; on to the next screen (round at 128)
    ld b, a
    and 15
    neg
    add a, 16
    ld c, a
    ld a, (MrN)
    cp c
    jr nc, +
    ld c, a
+   ld a, (MrN)
    sub c
    ld (MrN), a
    ld a, b
    add a, c
    and $7F
    ld (MrX), a
    pop bc
    jp @seg

ScrAddr:                             ; B = screen column, C = row (slot 1 = the screens' bank) -> HL = its runs
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, c                         ; (9 a row)
    add a, b
    ld l, a
    ld h, 0
    add hl, hl
    ld de, (VScrTab)
    add hl, de
    ld e, (hl)
    inc hl
    ld a, (hl)
    sub $40                          ; (a slot 2 address -> slot 1)
    ld h, a
    ld l, e
    ret

ViewMark:                            ; the party's mark: a sprite on its metatile, inside the frame only (rows 1-22,
                                     ; columns 1-30)
    xor a
    ld (MapHere), a
    ld a, $D0
    ld ($C900), a
    ld a, (ViewPX)
    cp $FF
    ret z
    ld hl, ViewOX
    sub (hl)                         ; the screen column
    ret z
    cp 31
    ret nc
    add a, a
    add a, a
    add a, a
    inc a                            ; x 8 + 1: the mark's middle on the metatile's
    ld ($C980), a
    ld a, (ViewPY)
    ld hl, ViewOY
    sub (hl)                         ; the screen row
    ret z
    cp 23
    ret nc
    add a, a
    add a, a
    add a, a                         ; x 8 (a sprite shows a line below its y)
    ld (MapSprY), a
    ld ($C900), a
    ld a, MT_MARK
    ld ($C981), a
    ld a, $D0
    ld ($C901), a
    ld a, 1
    ld (MapHere), a
    ld (MapShown), a
    xor a
    ld (MapBlink), a
    ret

ViewScroll:                          ; a floor's ZOOM: an arrow moves the picture a row; held, it goes on after
    ld a, (Ctrl_1_held)              ; VIEW_REPEAT frames
    and $0F
    ret z
    ld c, a
    ld a, (Ctrl_1_pressed)
    and $0F
    jr z, +
    ld a, VIEW_REPEAT                ; pressed: a step now
    ld (ViewRep), a
    jr ++
+   ld a, (ViewRep)                  ; held: a step every frame once the wait is over
    or a
    jr z, ++
    dec a
    ld (ViewRep), a
    ret
++
    jp ZoomScroll

; --- a floor's ZOOM: the cells at 16 x 16 (ZoomTiles at $000-, ZoomQuarters: 2 x 2 tiles a symbol), 16 columns
; (the frame's sides cover the outer half of the first and the last) and ZOOM_ROWS rows from ViewOY on screen rows
; 1-22; up / down move it a row -----------------------------------------------------------------------------------
FloorZoomOk:                         ; NZ = the tiles under a ZOOM can be given back: on a map (the game's
    ld a, (MapPlanetOk)              ; picture) or in a dungeon (its view)
    or a
    ret nz
    ld a, (GameMode)
    cp $0B
    jr nz, +
    or a
    ret
+   xor a
    ret

ZoomFloor:                           ; button 2 on a floor's page
    call FloorZoomOk
    ret z
    call NtHome                      ; the ZOOM into the name table not shown ($2800; its tiles go to $000-, which
    call NtPrep                      ; the page does not use), shown after the next frame interrupt
    ld a, 1
    ld (ViewLook), a
    ld a, (MapPlanetOk)
    or a
    ld hl, MapDrawn
    jr nz, +
    ld hl, MapDunDrawn
+   ld (hl), 1
    ld hl, ZoomTiles
    ld de, $4000
    ld bc, ZOOM_TILES * 32
    call VramRaw
    call NameCell                    ; the first row: 5 above the party's (else the name's cell's)
    rrca
    rrca
    rrca
    rrca
    and $0F
    sub 5
    jr nc, +
    xor a
+   cp 16 - ZOOM_ROWS
    jr c, +
    ld a, 16 - ZOOM_ROWS
+   ld (ViewOY), a
    call RowBottom
    ld hl, TxtLookHelp
    call FrameText
    ld de, (NT2 << 8) + 23 * 64      ; the help line (into $3800 too once it is not shown: the steps draw into
    call PutRow                      ; either table)
    call ZoomRows
    ld a, $78
    ld (NtOut), a
    call NtShow2
    call RowBottom
    ld hl, TxtLookHelp
    call FrameText
    ld de, $7800 + 23 * 64
    jp PutRow

ZoomLeave:                           ; a button in a floor's ZOOM: the ZOOM stays shown (in $2800: copied there if
    ld a, (NtDraw)                   ; $3800 shows it) while the floor's page is drawn into $3800, then the page
    cp NT2
    jr nz, @shown
    call NtPrep
    ld de, $7800
    ld b, 24
-   push bc
    push de
    call NtRowCopy
    pop de
    ld hl, 64
    add hl, de
    ex de, hl
    pop bc
    djnz -
    call NtShow2
@shown:
    ld a, $78
    ld (NtOut), a
    call ShowPage
    jp NtShow1
ZoomRows:                           ; screen rows 1-22: the floor's rows ViewOY on, two screen rows each
    ld b, 0
-   push bc
    ld a, (ViewOY)
    add a, b
    rlca
    rlca
    rlca
    rlca
    and $F0
    ld c, a                          ; C = the row's first cell
    ld a, b
    add a, a
    inc a                            ; its first screen row
    push af
    push bc
    ld e, 0
    call ZoomLine
    pop bc
    pop af
    inc a
    ld e, 2
    call ZoomLine
    pop bc
    inc b
    ld a, b
    cp ZOOM_ROWS
    jr c, -
    ret

ZoomLine:                            ; screen row A: the top (E = 0) or bottom (E = 2) half of 16 cells from C
    ld (ViewS), a
    ld hl, MapRow
    ld b, 16
-   push bc
    push de
    push hl
    ld a, c
    call CellTile                    ; (keeps C)
    ld d, a
    ld a, (MapHere)
    or a
    jr z, +
    ld a, (MapPos)
    cp c
    jr nz, +
    call YouTile
    ld d, a
+   ld a, d
    pop hl
    pop de
    push de
    call ZoomPair
    pop de
    pop bc
    inc c
    djnz -
    call RowSides                    ; (the edge cells: their inner halves, the picture in the frame's middle)
    ld a, (ViewS)
RowToScreen:                         ; MapRow -> screen row A (of the name table at NtOut)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (NtOut)
    ld d, a
    ld e, 0
    add hl, de
    ex de, hl
    ld hl, MapRow
    ld bc, 64
    jp VramRaw

ZoomPair:                            ; symbol A, half E (0 / 2): its two tiles to (HL) (attribute $08: the
    add a, a                         ; sprite palette = MapPalette), HL on by 4
    add a, a
    add a, e
    push hl
    ld e, a
    ld d, 0
    ld hl, ZoomQuarters
    add hl, de
    ld a, (hl)
    inc hl
    ld e, (hl)
    pop hl
    ld (hl), a
    inc hl
    ld (hl), $08
    inc hl
    ld (hl), e
    inc hl
    ld (hl), $08
    inc hl
    ret

ZoomCell:                            ; the blink in a ZOOM: symbol C on the party's cell, when it is on screen
    ld a, (MapPos)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld hl, ViewOY
    sub (hl)
    ret c
    cp ZOOM_ROWS
    ret nc
    add a, a
    inc a                            ; its screen row
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (MapPos)
    and $0F
    add a, a
    add a, a                         ; its column x 2 tiles x 2 bytes
    ld e, a
    ld a, (NtDraw)
    xor $78 - NT2
    ld d, a
    add hl, de                       ; (the name table shown)
    push hl
    ld hl, ViewBuf
    ld a, c
    push af
    ld e, 0
    call ZoomPair
    pop af
    ld e, 2
    call ZoomPair
    pop de
    ld hl, ViewBuf
    ld bc, 4
    ld a, (MapPos)                   ; an edge cell: its inner tile only (the frame's side on the other)
    and $0F
    jr z, +
    cp 15
    jr nz, ++
    ld c, 2
    jr ++
+   ld c, 2
    inc hl
    inc hl
    inc de
    inc de
++  push bc
    push hl
    call VramRaw                     ; (keeps DE)
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop hl
    ld bc, 4
    add hl, bc
    pop bc
    jp VramRaw

ZoomScroll:                          ; C = the arrows held: up / down a row
    ld a, (ViewOY)
    ld b, a
    bit 0, c
    jr z, +
    or a
    ret z
    dec b
+   bit 1, c
    jr z, +
    ld a, b
    cp 16 - ZOOM_ROWS
    ret nc
    inc b
+   ld a, (ViewOY)
    cp b
    ret z
    ld a, b
    ld (ViewOY), a
    call NtPrep                      ; into the name table not shown, shown after the frame interrupt
    call ZoomRows
    ld a, $78
    ld (NtOut), a
    ld a, 1
    ld (NtPend), a
    ret
.ENDS

; --- the full view: the game's own tiles at full size, smooth scrolling (button 2 on a planet's or a town's page) -
; The camera (FvCX, FvCY) is the tile set's map pixel at the screen's top left (its 8 x 8 screens: 2048 x 1536);
; the scroll registers show it ($C300 = -x, $C304 = FvVs: the name table's 28 rows go round on their own, FvVs
; moves with y). The name table holds the map's tile columns c0 + 1 to c0 + 32 (c0 = x / 8: column 0 is hidden
; while moving) and rows r0 to r0 + 24 (r0 = y / 8). A planet goes round; a town's camera stays inside its
; rectangle and what lies around it is black, as a planet's quarters not seen (MAP REVEAL = ALL: none). A step (16
; pixels, a metatile) goes at 4 pixels a frame, 8 from the third step on; each frame the new column / row is made
; and written in the next vertical blank, with the scroll that shows it. Standing still for FV_IDLE frames: the
; frame, the name and the help line over the edge; an arrow takes them away first.
.BANK 34 SLOT 2
.SECTION "map_full" FREE
FvEnter:                             ; (ViewSetup done for the page's area)
    ld a, $D0
    ld ($C900), a
    call NtHome                      ; the loading screen while the tiles change: the frame without words (the
    call NtPrep                      ; letters' tiles are taken), black inside; first in $2800 (shown), then in
    ld d, NT2                        ; $3800 with a frame tile in the sprite palette, all black meanwhile (the
    ld bc, MT_BLACK << 8 | MAP_ATTR  ; full view's tiles cover $2800 and MAP's black tile)
    call LoadScreen
    call NtShow2
    call SprBlack
    ld d, $78
    ld bc, FRAME_H << 8 | $09
    call LoadScreen
    call NtShow1
    call NtRestore                   ; (the second name table's tiles are the planet's; its park is ours now)
    ld a, $0C
    ld (FvPg), a
    ld de, $5800                     ; the font -> the cartridge RAM
    ld hl, FV_PARK_A
    ld b, 20
    call FvPark
    ld hl, FV_PARK_B
    ld b, 12
    call FvPark
    ld de, $7E00                     ; the name table's rows 24-27 (the frames' tiles)
    ld hl, FV_PARK_C
    ld b, 4
    call FvPark
    ld de, $4000 + $195 * 32         ; tiles $195-$19C (the planets' set reaches them, the towns' does not)
    ld hl, FV_PARK_F
    ld b, 4
    call FvPark
    ld a, $08
    ld (FvPg), a
    ld de, $4000 + $0BC * 32         ; tiles $0BC-$0BF (below the font; what MAP's page left there)
    ld hl, FV_PARK_E
    ld b, 2
    call FvPark
    ld a, FAR_FV_PREP                ; (bank 35) the area: its free tiles, bounds, tile set, camera
    call Stub_Far
    call FvMarkAddr                  ; the mark's 4 tiles as they are -> FV_PARK_D (FvPg: the first page)
    ld hl, FV_PARK_D
    ld b, 2
    call FvPark
    ld a, FAR_FV_TILES               ; its tile set -> $000- (a moment)
    call Stub_Far
    ld a, FAR_FV_GLYPHS              ; the letters, the frame pieces, black -> its free tiles
    call Stub_Far
    call FvMarkAddr                  ; the full view's mark (16 x 16) -> its 4 free tiles from $100 on
    ld hl, FvMarkTiles
    ld bc, 128
    call VramRaw
    xor a
    ld (FvVs), a
    ld (FvDX), a
    ld (FvDY), a
    ld (FvSteps), a
    ld (FvIdle), a
    ld (FvFrame), a
    ld (FvPendC), a
    ld (FvPendR), a
    ld (FvRowTop), a
    ld (FvWant), a
    dec a
    ld (FvMask), a
    ld (FvSx), a
    ld (FvSy), a
    ld a, 1
    ld (FvOn), a
    ld (MapSprMode), a
    ld (MapShown), a
    xor a
    ld (MapBlink), a
    call ScreenOff                   ; (the picture is written over the loading screen: unseen)
    ld a, FAR_FV_FILL                ; (bank 35) the whole screen, the mark
    call Stub_Far
    call FvFrameOn
    ld a, (FvCX)
    neg
    ld ($C300), a
    xor a
    ld ($C304), a
    ld a, $FF
    ld (FvMask), a
    ld hl, (FvPal)                   ; the tile set's colors; the sprites': MAP's (the mark), the first the tile
    ld de, $C000                     ; set's 17th (its town metatiles with the sprite palette; column 0)
    ld bc, 16
    call VramRaw
    call FvSprColors
    di
    ld a, FV_REG0                    ; (column 0 hidden from the first frame on)
    out ($BF), a
    ld a, $80
    out ($BF), a
    ei
    ld a, $08
    call WaitForVInt                 ; (the scroll applied)
    call ScreenOnNow                 ; (in the same vertical blank)
    ld hl, (FvPal)                   ; the sprite palette's first color only now: it is the backdrop while the
    ld de, 16                        ; display is off
    add hl, de
    ld de, $C010
    ld bc, 1
    call VramRaw
    ld a, $02                        ; MAP's frame wait: the sound only from here on (FvTick does the rest)
    ld (MapVMode), a
    ret

FvOff:                               ; the full view's end begins: in a vertical blank the backdrop (the sprite
    ld a, (MapVMode)                 ; palette's first color, the tile set's 17th) black and the display off
    call WaitForVInt
    ld de, $C010
    di
    rst $08
    xor a
    out ($BE), a
    ei
    jp ScreenOff

FvSprColors:
    ld hl, MapPalette
    ld de, $C010
    ld bc, 16
    jp VramRaw

FvLeave:                             ; the full view ends: the tiles, the font and the game's screens as before
    ld a, $08
    ld (MapVMode), a
    ld a, $D0
    ld ($C900), a
    xor a
    ld (FvOn), a
    ld (MapHere), a
    ld ($C300), a
    ld ($C304), a
    ld a, $08
    call WaitForVInt                 ; (no scroll from here on)
    call CramBlack
    di
    ld a, FV_REG0
    out ($BF), a
    ld a, $80
    out ($BF), a
    ei
    ld a, $0C
    ld (FvPg), a
    ld hl, FV_PARK_A
    ld de, $5800
    ld b, 20
    call FvUnpark
    ld hl, FV_PARK_B
    ld b, 12
    call FvUnpark
    ld hl, FV_PARK_C
    ld de, $7E00
    ld b, 4
    call FvUnpark
    ld hl, FV_PARK_F
    ld de, $4000 + $195 * 32
    ld b, 4
    call FvUnpark
    ld a, $08
    ld (FvPg), a
    ld hl, FV_PARK_E
    ld de, $4000 + $0BC * 32
    ld b, 2
    call FvUnpark
    ld a, ($C308)                    ; the tile set the game walks on: if ours was the other one, its tiles
    cp 4                             ; $116-$194 back (as far as both sets go)
    ld a, 0
    jr c, +
    inc a
+   ld hl, FvTSet
    cp (hl)
    jr z, +
    ld (hl), a
    ld hl, $116
    ld (FvTFirst), hl
    ld hl, TW_TILES_N - $116
    ld (FvTN), hl
    ld a, FAR_FV_TILES
    call Stub_Far
+   call FvMarkAddr                  ; the mark's 4 tiles as they were
    ld hl, FV_PARK_D                 ; (FvPg: the first page)
    ld b, 2
    call FvUnpark
    ld hl, MapTiles                  ; MAP's own tiles
    ld de, $4000 + MAP_TILE0 * 32
    ld bc, MAP_TILES * 32
    call VramRaw
    ld hl, FvSave
    ld de, $C260
    ld bc, 3
    ldir
    ld a, FAR_FV_SCREENS             ; ($CC00-$CFFF for the game's own camera again: $C302 / $C306 are its)
    call Stub_Far
    ld hl, $C220                     ; the colors (the page's frame and letters; MAP's sprite colors)
    ld de, $C000
    ld bc, 16
    call VramRaw
    jp FvSprColors

FvMarkAddr:                          ; DE = the VRAM address of the mark's first tile (FvMarkT)
    ld hl, (FvMarkT)
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, $4000
    add hl, de
    ex de, hl
    ret

FvPark:                              ; B x 64 bytes from VRAM at DE to the cartridge RAM's page FvPg at HL
-   push bc
    push hl
    push de
    ld hl, MapRow
    ld bc, 1 << 8 | 64
    call CopyFromVram
    pop de
    pop hl
    push de
    ex de, hl
    ld hl, MapRow
    ld bc, 64
    call FvSram                      ; (DE: on by 64)
    ex de, hl
    pop de
    push hl
    ld hl, 64
    add hl, de
    ex de, hl
    pop hl
    pop bc
    djnz -
    ret

FvUnpark:                            ; B x 64 bytes from the second page at HL to VRAM at DE
-   push bc
    push de
    ld de, MapRow
    ld bc, 64
    call FvSram                      ; (HL: on by 64)
    pop de
    push hl
    ld hl, MapRow
    ld bc, 64
    call VramRaw                     ; (keeps DE)
    ld hl, 64
    add hl, de
    ex de, hl
    pop hl
    pop bc
    djnz -
    ret

FvSram:                              ; BC bytes from HL to DE with the cartridge RAM's page FvPg in slot 2
    ld a, (FvPg)
    jp SramCopy + 2

FvFrameOn:                           ; at rest (the camera on whole tiles): the frame, the name, the help line
    ld a, (ViewA)
    add a, a
    ld e, a
    ld d, 0
    ld hl, ViewName
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call RowTop                      ; the top row -> FvRowBuf, the bottom one in MapRow
    ld hl, MapRow
    ld de, FvRowBuf
    ld bc, 64
    ldir
    call RowBottom
    ld hl, TxtLookHelp
    call FrameText
    ld a, FAR_FV_FRAME               ; (bank 35) their letters and pieces to the copies, all to the screen
    jp Stub_Far
.ENDS

.BANK 35 SLOT 2
.SECTION "map_full35" FREE
FvCodes:                             ; the tiles each area's FvAreaTab entry has copies of, in this order: the
    .ASC " ABCDEFGHIJKLMNOPQRSTUVWXYZ12"   ; blank (the first: for any other), the letters, 1, 2, the frame pieces,
    .DB FRAME_TL, FRAME_H, FRAME_L, $FF    ; black ($FF, made here)
FvCodeIx:                            ; tile $C0 + n -> its entry in FvCodes (0: the blank)
    .DB 0, 0, 27, 28, 0, 0, 0, 0, 0, 0, 0                ; $C0-$CA: blank, 0, 1, 2, 3-9
    .DB 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13        ; $CB-$D7: A-M
    .DB 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26   ; $D8-$E4: N-Z
    .DB 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0              ; $E5-$F0
    .DB 29, 30, 31, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 32     ; $F1-$FF: FRAME_TL, FRAME_H, FRAME_L, ..., black
.IF FRAME_TL != $F1 || FRAME_H != $F2 || FRAME_L != $F3
.FAIL "FvCodeIx: the frame pieces are not $F1-$F3"
.ENDIF

FvPrep:                              ; FvEnter's bank 35 part: the area ViewA's free tiles (FvAreaTab), its tile
    ld a, (ViewA)                    ; set, bounds, colors, the quarters seen, the camera; the mark's tile kept
    add a, a
    ld l, a
    ld h, 0
    ld de, FvAreaTab
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    ld (FvMarkT), de
    ld (FvAreaP), hl
    ld de, FV_N - 1
    add hl, de
    ld a, (hl)
    ld (FvBlack), a
    ld a, (ViewTs)                   ; the tile set: its tiles from $000 on, all of them; only to $115 when the
    cp 4                             ; game walks on the same set (the Pause menu has replaced only $000-$0FF,
    ld hl, OW_TILES_N                ; MAP $100-$115)
    ld a, 0
    jr c, +
    ld hl, TW_TILES_N
    inc a
+   ld (FvTSet), a
    ld (FvTN), hl
    ld b, a
    ld a, ($C308)
    cp 4
    ld a, 0
    jr c, +
    inc a
+   cp b
    jr nz, +
    ld hl, $116
    ld (FvTN), hl
+   ld hl, 0
    ld (FvTFirst), hl
    ld a, (ViewWrap)                 ; the bounds (a town): tile columns / rows, the camera's pixels
    xor 1
    ld (FvTown), a
    ld a, (ViewSx)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, a
    ld (FvAreaX0), a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld (FvMinX), hl
    ld a, (ViewW)
    add a, a
    ld (FvAreaW2), a
    ld a, (ViewW)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, -256
    add hl, de
    ld de, (FvMinX)
    add hl, de
    ld (FvMaxX), hl
    ld a, (ViewSy)
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a
    add a, a
    ld (FvAreaY0), a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld (FvMinY), hl
    ld a, (ViewH)
    add a, a
    ld (FvAreaH2), a
    ld a, (ViewH)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, -192
    add hl, de
    ld de, (FvMinY)
    add hl, de
    ld (FvMaxY), hl
    ld hl, $C260                     ; the game's tile set (LABEL_723D) and screens, as they are
    ld de, FvSave
    ld bc, 3
    ldir
    ld a, ($C302)
    ld (de), a
    inc de
    ld a, ($C306)
    ld (de), a
    ld a, (ViewTs)                   ; the area's: $0DF1 + 14 x (bank 0)
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, de
    add hl, hl
    add hl, de
    add hl, hl
    ld de, $0DF1
    add hl, de
    ld de, $C260                     ; its screens' table and bank
    ld bc, 3
    ldir
    ld bc, 6
    add hl, bc
    ld a, (hl)                       ; its metatiles' bank
    ld (FvMtBank), a
    inc hl
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld (FvPal), hl                   ; its 17 colors (bank 0 / 1)
    ld a, (FvTown)                   ; a planet: its quarters seen (MAP REVEAL = ALL: all)
    or a
    jr nz, @cam
    ld a, (ViewA)
    rrca
    rrca
    rrca
    ld l, a
    ld h, PREC0 >> 8
    ld de, MapSeen
    ld bc, 32
    call SramCopy1
    ld a, (OptByte0)
    and REVEAL_BIT
    jr z, @cam
    ld hl, MapSeen
    ld b, 32
-   ld (hl), $FF
    inc hl
    djnz -
@cam:                                ; the camera: the party's metatile in the middle (else the area's)
    ld a, (ViewW)
    srl a
    ld c, a
    ld a, (ViewH)
    srl a
    ld b, a
    ld a, (ViewPX)
    cp $FF
    jr z, +
    ld c, a
    ld a, (ViewPY)
    ld b, a
+   ld a, (FvAreaX0)
    srl a
    add a, c
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, -128
    add hl, de
    ld a, h
    and 7
    ld h, a
    ld (FvCX), hl
    ld a, (FvAreaY0)
    srl a
    add a, b
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, -96
    add hl, de
    bit 7, h
    jr z, +
    ld de, 1536
    add hl, de
+   ld (FvCY), hl
    ld a, (FvTown)                   ; a town: inside its rectangle
    or a
    ret z
    ld hl, (FvCX)
    ld de, (FvMinX)
    ld bc, (FvMaxX)
    call FvClamp
    ld (FvCX), hl
    ld hl, (FvCY)
    ld de, (FvMinY)
    ld bc, (FvMaxY)
    call FvClamp
    ld (FvCY), hl
    ret

FvClamp:                             ; HL -> DE to BC
    push hl
    or a
    sbc hl, de
    pop hl
    jr nc, +
    ex de, hl
    ret
+   push hl
    or a
    sbc hl, bc
    pop hl
    ret c
    ld h, b
    ld l, c
    ret

FvGlyphs:                            ; FvCodes' tiles (from the parked font and frame rows; black made here) -> the
    ld b, 0                          ; area's free tiles (FvAreaP)
@loop:
    push bc
    ld c, b
    ld b, 0
    ld hl, FvCodes
    add hl, bc
    ld a, (hl)
    cp $FF
    jr z, @black
    cp $F0
    jr nc, @frame
    sub $C0                          ; a letter: tile $0C0 + n, parked in FV_PARK_A, then FV_PARK_B
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, -1280
    add hl, de
    jr c, +
    ld de, 1280 + FV_PARK_A
    jr @copy
+   ld de, FV_PARK_B
    jr @copy
@frame:
    sub $F0                          ; a frame piece: tile $1F0 + n, parked in FV_PARK_C
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, FV_PARK_C
@copy:
    add hl, de
    ld de, FvGlyph
    push bc
    ld bc, 32
    call SramCopy1
    pop bc
    jr @out
@black:                              ; color 1 everywhere (black in every tile set)
    ld hl, FvGlyph
    ld b, 8
-   ld (hl), $FF
    inc hl
    ld (hl), 0
    inc hl
    ld (hl), 0
    inc hl
    ld (hl), 0
    inc hl
    djnz -
@out:
    ld hl, (FvAreaP)
    ld b, 0
    add hl, bc
    ld l, (hl)
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, $4000
    add hl, de
    ex de, hl
    ld hl, FvGlyph
    ld bc, 32
    call FvVram
    pop bc
    inc b
    ld a, b
    cp FV_N
    jr c, @loop
    ret

FvVram:                              ; BC bytes from HL to VRAM at DE (48 cycles a byte)
    di
    rst $08
-   ld a, (hl)
    out ($BE), a
    inc hl
    dec bc
    ld a, b
    or c
    jr nz, -
    ei
    ret

FvSlotOf:                            ; A = the game's tile (a letter, a frame piece) -> A = the area's copy of it
    push hl                          ; (none: the blank's); FvCodeIx: $C0-$FF -> its place in FvCodes
    push de
    sub $C0
    jr nc, +
    xor a                            ; (below $C0: the blank)
+   ld e, a
    ld d, 0
    ld hl, FvCodeIx
    add hl, de
    ld e, (hl)
    ld hl, (FvAreaP)
    add hl, de
    ld a, (hl)
    pop de
    pop hl
    ret

FvRemap:                             ; the 32 cells at HL: the game's letters and frame pieces -> their copies
    ld b, 32
-   ld a, (hl)
    call FvSlotOf
    ld (hl), a
    inc hl
    res 0, (hl)
    inc hl
    djnz -
    ret

FvBlackOut:                          ; a black cell at DE (DE on)
    ld a, (FvBlack)
    ld (de), a
    inc de
    xor a
    ld (de), a
    inc de
    ret

FvFill:                              ; the whole screen from the camera (name table rows 0-24: FvVs = 0), the mark
    call FvScreenCheck
    xor a
-   push af
    ld c, a
    call FvTileY
    add a, c
    cp 192
    jr c, +
    sub 192
+   ld b, a
    call FvTileX
    inc a
    ld c, a
    push bc
    call FvRowMake
    pop bc
    pop af
    push af
    ld e, a
    ld a, c
    and 31
    ld c, a
    ld a, e
    ld hl, FvRowBuf
    call FvPutRow
    pop af
    inc a
    cp 25
    jr c, -
    jp FvMark

FvFrameOut:                          ; FvFrameOn's rows and sides to the screen's edge (the camera on whole tiles)
    ld hl, FvRowBuf                  ; (their letters and frame pieces -> the area's copies)
    call FvRemap
    ld hl, MapRow
    call FvRemap
    ld a, FRAME_L
    call FvSlotOf
    ld (FvT), a
    call FvRow0
    ld b, a
    call FvTileX
    and 31
    ld c, a
    ld a, b
    ld hl, FvRowBuf
    call FvPutRow
    call FvRow0
    add a, 23
    cp 28
    jr c, +
    sub 28
+   ld b, a
    call FvTileX
    and 31
    ld c, a
    ld a, b
    ld hl, MapRow
    call FvPutRow
    ld a, (FvT)                      ; the sides: rows 1-22 of screen columns 0 and 31
    ld hl, FvColBuf
    ld b, 22
-   ld (hl), a
    inc hl
    ld (hl), FRAME_ATTR_L & $FE
    inc hl
    djnz -
    call FvRow0
    inc a
    cp 28
    jr c, +
    xor a
+   ld c, a
    push bc
    call FvTileX
    and 31
    ld hl, FvColBuf
    ld b, 22
    call FvPutCol
    ld hl, FvColBuf + 1
    ld b, 22
-   ld (hl), FRAME_ATTR_R & $FE
    inc hl
    inc hl
    djnz -
    pop bc
    call FvTileX
    add a, 31
    and 31
    ld hl, FvColBuf
    ld b, 22
    call FvPutCol
    ld a, FV_REG0                    ; column 0 shown from the next vertical blank
    ld (FvMask), a
    ld a, 1
    ld (FvFrame), a
    ret

FvFrameOff:                          ; the map back under the frame; column 0 hidden at once
    di
    ld a, FV_REG0 | $20
    out ($BF), a
    ld a, $80
    out ($BF), a
    ei
    xor a
    ld (FvFrame), a
    call FvTileY                     ; the top row
    ld b, a
    call FvTileX
    inc a
    ld c, a
    call FvRowMake
    call FvTileX
    inc a
    and 31
    ld c, a
    call FvRow0
    ld hl, FvRowBuf
    call FvPutRow
    call FvTileY                     ; the bottom row
    add a, 23
    cp 192
    jr c, +
    sub 192
+   ld b, a
    call FvTileX
    inc a
    ld c, a
    call FvRowMake
    call FvTileX
    inc a
    and 31
    ld c, a
    call FvRow0
    add a, 23
    cp 28
    jr c, +
    sub 28
+   ld hl, FvRowBuf
    call FvPutRow
    call FvTileX                     ; the columns: c0 + 31 (the right edge), c0 + 32 (column 0's)
    add a, 31
    call FvColOut
    call FvTileX
    add a, 32
FvColOut:                            ; planet column A (round at 256), rows r0 to r0 + 24 -> the name table
    ld c, a
    push bc
    call FvTileY
    ld b, a
    call FvColMake
    pop bc
    ld a, c
    and 31
    push af
    call FvRow0
    ld c, a
    pop af
    ld hl, FvColBuf
    ld b, 25
    jp FvPutCol

FvRow0:                              ; A = the name table row at the screen's top (FvVs / 8)
    ld a, (FvVs)
    rrca
    rrca
    rrca
    and $1F
    ret

FvTileX:                             ; A = the planet's tile column at the screen's left (x / 8)
    ld hl, (FvCX)
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    ld a, l
    ret

FvTileY:                             ; A = the planet's tile row at the screen's top (y / 8, 0-191)
    ld hl, (FvCY)
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    ld a, l
    ret

FvTick:                              ; a frame of the full view, just after the frame interrupt (MapVMode $02: it
    di                               ; only played the sound): in the vertical blank the scroll registers,
    ld a, ($C300)                    ; register 0, the mark (sprites 0-3, the only ones), the cells the new scroll
    out ($BF), a                     ; shows (the top row first: it is shown first), then the pad
    ld a, $88
    out ($BF), a
    ld a, ($C304)
    out ($BF), a
    ld a, $89
    out ($BF), a
    ld a, (FvMask)
    cp $FF
    jr z, +
    out ($BF), a
    ld a, $80
    out ($BF), a
    ld a, $FF
    ld (FvMask), a
+   ld de, $7F00                     ; the mark: sprites 0-3, 2 x 2 from $C900 (y; $D0: none) and $C980 / $C981
    rst $08                          ; (x, the first of its 4 tiles)
    ld a, ($C900)
    out ($BE), a
    cp $D0
    jr z, @nomark
    nop
    out ($BE), a
    add a, 8
    nop
    out ($BE), a
    push af
    pop af
    out ($BE), a
    ld a, $D0
    nop
    out ($BE), a
    ld de, $7F80
    rst $08
    ld a, ($C981)
    ld b, a
    ld a, ($C980)
    ld c, a
    out ($BE), a                     ; (x, tile: top left, top right, bottom left, bottom right)
    ld a, b
    nop
    out ($BE), a
    ld a, c
    add a, 8
    out ($BE), a
    inc b
    ld a, b
    out ($BE), a
    ld a, c
    nop
    out ($BE), a
    inc b
    ld a, b
    out ($BE), a
    ld a, c
    add a, 8
    out ($BE), a
    inc b
    ld a, b
    out ($BE), a
@nomark:
    ei
    ld a, (FvRowTop)
    or a
    call nz, FvOutRow
    ld a, (FvPendC)
    or a
    jr z, +
    xor a
    ld (FvPendC), a
    ld a, (FvColR0)
    ld c, a
    ld a, (FvColNt)
    ld hl, FvColBuf
    ld b, 25
    call FvPutCol
+   call FvOutRow
    call ReadPad
    call FvMove
    jp FvMark

FvOutRow:                            ; the row waiting, if any
    ld a, (FvPendR)
    or a
    ret z
    xor a
    ld (FvPendR), a
    ld (FvRowTop), a
    ld a, (FvRowC0)
    ld c, a
    ld a, (FvRowNt)
    ld hl, FvRowBuf
    jp FvPutRow

FvMove:                              ; the arrows: a step, its new column / row (written in the next blank)
    ld a, (FvDX)
    ld b, a
    ld a, (FvDY)
    or b
    jp nz, @go
    ld a, (Ctrl_1_held)
    and $0F
    jr nz, @start
    xor a
    ld (FvSteps), a
    ld a, (FvFrame)
    or a
    ret nz
    ld hl, FvIdle
    inc (hl)
    ld a, (hl)
    cp FV_IDLE
    ret c
    ld a, 1                          ; (bank 34 draws it: FvWant)
    ld (FvWant), a
    ret
@start:
    ld c, a
    xor a
    ld (FvIdle), a
    ld a, (FvFrame)
    or a
    jp nz, FvFrameOff                ; (the step starts in the next frame)
    ld de, 0                         ; D = y, E = x
    bit 0, c
    jr z, +
    dec d
+   bit 1, c
    jr z, +
    inc d
+   bit 2, c
    jr z, +
    dec e
+   bit 3, c
    jr z, +
    inc e
+   ld a, e
    ld (FvDX), a
    ld a, d
    ld (FvDY), a
    ld a, (FvTown)                   ; a town: not past its edge
    or a
    jr z, @free
    ld a, (FvDX)
    or a
    jr z, @cy
    ld hl, (FvCX)
    bit 7, a
    ld de, (FvMinX)
    jr nz, +
    ld de, (FvMaxX)
+   or a
    sbc hl, de
    jr nz, @cy
    xor a
    ld (FvDX), a
@cy:
    ld a, (FvDY)
    or a
    jr z, @free
    ld hl, (FvCY)
    bit 7, a
    ld de, (FvMinY)
    jr nz, +
    ld de, (FvMaxY)
+   or a
    sbc hl, de
    jr nz, @free
    xor a
    ld (FvDY), a
@free:
    ld a, (FvDX)
    ld e, a
    ld a, (FvDY)
    or e
    ret z
    ld a, (FvSteps)
    cp 2
    ld a, 4
    jr c, +
    ld a, 8
+   ld (FvSpd), a
    ld hl, FvSteps
    inc (hl)
    jr nz, @go
    dec (hl)
@go:
    call FvTileX
    ld (FvOldC), a                   ; the tile column and row before the move
    call FvTileY
    ld (FvOldR), a
    ld a, (FvSpd)
    ld e, a
    ld d, 0
    ld a, (FvDX)
    or a
    jr z, @y
    ld hl, (FvCX)
    bit 7, a
    jr z, +
    or a
    sbc hl, de
    jr ++
+   add hl, de
++  ld a, h
    and 7
    ld h, a
    ld (FvCX), hl
    ld a, l
    neg
    ld ($C300), a
@y:
    ld a, (FvDY)
    or a
    jr z, @moved
    ld hl, (FvCY)
    bit 7, a
    jr z, +
    or a                             ; up: round at 0
    sbc hl, de
    jr nc, ++
    ld bc, 1536
    add hl, bc
    jr ++
+   add hl, de                       ; down: round at 1536
    ld bc, 1536
    or a
    sbc hl, bc
    jr nc, ++
    add hl, bc
++  ld (FvCY), hl
    ld a, (FvDY)
    bit 7, a
    ld a, (FvVs)
    jr z, +
    sub e
    jr nc, ++
    add a, 224
    jr ++
+   add a, e
    cp 224
    jr c, ++
    sub 224
++  ld (FvVs), a
    ld ($C304), a
@moved:
    call FvScreenCheck
    call FvTileX                     ; a new column: c0 + 32 (right) or c0 + 1 (left)
    ld b, a
    ld a, (FvOldC)
    cp b
    jr z, @row
    ld a, (FvDX)
    bit 7, a
    ld a, b
    jr nz, +
    add a, 31
+   inc a
    ld c, a
    and 31
    ld (FvColNt), a
    call FvTileY
    ld b, a
    call FvColMake
    call FvRow0
    ld (FvColR0), a
    ld a, 1
    ld (FvPendC), a
@row:
    call FvTileY                     ; a new row: r0 + 24 (down) or r0 (up)
    ld b, a
    ld a, (FvOldR)
    cp b
    jr z, @end
    ld a, (FvDY)
    bit 7, a
    ld a, b
    ld c, 0
    jr nz, +
    ld c, 24
    add a, c
    cp 192
    jr c, +
    sub 192
+   ld b, a
    push bc
    call FvTileX
    inc a
    ld c, a
    and 31
    ld (FvRowC0), a
    call FvRowMake
    pop bc
    call FvRow0
    add a, c
    cp 28
    jr c, +
    sub 28
+   ld (FvRowNt), a
    ld a, c
    or a
    ld a, 1
    ld (FvPendR), a
    jr nz, @end
    ld (FvRowTop), a
@end:
    ld a, (FvCX)                     ; on whole metatiles again: the step is done
    ld b, a
    ld a, (FvCY)
    or b
    and 15
    ret nz
    xor a
    ld (FvDX), a
    ld (FvDY), a
    ret

FvScreenCheck:                       ; $CC00-$CFFF: the screens around the camera (else LABEL_723D again)
    ld a, (FvCX + 1)
    ld b, a
    ld hl, (FvCY)
    ld de, 192
    ld c, 0
-   or a
    sbc hl, de
    jr c, +
    inc c
    jr -
+   ld a, (FvSx)
    cp b
    jr nz, +
    ld a, (FvSy)
    cp c
    ret z
+   ld a, b
    ld (FvSx), a
    ld a, c
    ld (FvSy), a
FvScreens:                           ; $CC00-$CFFF = the 2 x 2 screens from (FvSx, FvSy) on (the game's own)
    ld a, ($C302)
    push af
    ld a, ($C306)
    push af
    ld a, (FvSx)
    ld ($C302), a
    ld a, (FvSy)
    ld ($C306), a
    ld a, FAR_FV_SCREENS
    call Stub_Far
    pop af
    ld ($C306), a
    pop af
    ld ($C302), a
    ret

FvRowMake:                           ; FvRowBuf = 32 cells: the map's tile row B from tile column C on (black: a
    ld de, FvRowBuf                  ; town's outside, a planet's quarters not seen). The row's screen and place
    ld a, (FvTown)                   ; in it once; a metatile's 8 bytes at $4000 + 8 n in slot 1 = its bank
    or a
    jr z, @planet
    ld a, b                          ; a town: the row inside its rectangle?
    ld hl, FvAreaY0
    sub (hl)
    jr c, @none
    ld hl, FvAreaH2
    cp (hl)
    jr c, @rowok
@none:
    ld b, 32
-   call FvBlackOut
    djnz -
    ret
@planet:
    ld a, b                          ; a planet: its quarter row's bits (metatile row / 6)
    srl a
    ld l, 0
-   cp 6
    jr c, +
    sub 6
    inc l
    jr -
+   ld a, l
    add a, a
    add a, MapSeen & $FF
    ld l, a
    ld h, MapSeen >> 8
    ld (FvSeenP), hl
@rowok:
    ld a, b
    and 1
    add a, a
    add a, a
    ld (FvQ), a                      ; its quarter row: bytes 0-3 or 4-7
    srl b
    ld a, b
    ld h, 0
-   cp 12
    jr c, +
    sub 12
    inc h
    jr -
+   add a, a
    add a, a
    add a, a
    add a, a
    ld (FvIr), a                     ; the metatile row in its screen x 16
    ld a, (FvSy)
    neg
    add a, h
    and 1
    add a, a
    add a, $CC
    ld (FvHb), a                     ; its screens at $CC00 / $CE00
    ld b, 32
@cell:
    push bc
    ld a, (FvTown)
    or a
    jr z, @seen
    ld a, c                          ; a town: the column inside?
    ld hl, FvAreaX0
    sub (hl)
    ld hl, FvAreaW2
    cp (hl)
    jr nc, @black
    jr @meta
@seen:
    ld a, c                          ; a planet: the quarter (column / 16) seen?
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld b, a
    rrca
    rrca
    rrca
    and 1
    ld hl, (FvSeenP)
    add a, l
    ld l, a
    ld a, b
    and 7
    push hl
    ld hl, VBitTab
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    ld a, (hl)
    pop hl
    and (hl)
    jr z, @black
@meta:
    ld a, c
    rrca
    and $7F                          ; the metatile column
    ld l, a
    rrca
    rrca
    rrca
    rrca
    and 7
    ld h, a
    ld a, (FvSx)
    neg
    add a, h
    and 1
    ld h, a
    ld a, (FvHb)
    add a, h
    ld h, a
    ld a, l
    and 15
    ld l, a
    ld a, (FvIr)
    or l
    ld l, a
    ld l, (hl)                       ; the metatile
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (FvQ)
    bit 0, c
    jr z, +
    add a, 2
+   or l
    ld l, a
    ld a, h
    add a, $40
    ld h, a
    ld a, (FvMtBank)
    di
    ld ($FFFE), a
    ldi
    ldi
    ld a, 1
    ld ($FFFE), a
    ei
    jr @next
@black:
    call FvBlackOut
@next:
    pop bc
    inc c                            ; (round at 256)
    dec b
    jp nz, @cell
    ret

FvColMake:                           ; FvColBuf = 25 cells: the map's tile column C from tile row B on (black as
    ld de, FvColBuf                  ; FvRowMake's; the column's screen and place in it once)
    ld a, (FvTown)
    or a
    jr z, @planet
    ld a, c                          ; a town: the column inside?
    ld hl, FvAreaX0
    sub (hl)
    ld hl, FvAreaW2
    cp (hl)
    jr c, @colok
    ld b, 25
-   call FvBlackOut
    djnz -
    ret
@planet:
    ld a, c                          ; a planet: the quarter column's byte and bit (FvT, FvT + 1)
    rrca
    rrca
    rrca
    rrca
    and $0F
    push af
    rrca
    rrca
    rrca
    and 1
    ld (FvT), a
    pop af
    and 7
    ld hl, VBitTab
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    ld a, (hl)
    ld (FvT + 1), a
@colok:
    ld a, c
    and 1
    add a, a
    ld (FvQ), a                      ; its quarter column: bytes 0-1 or 2-3
    srl c
    ld a, c
    and 15
    ld (FvIr), a                     ; the metatile column in its screen
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and 7
    ld c, a
    ld a, (FvSx)
    neg
    add a, c
    and 1
    add a, $CC
    ld (FvHb), a                     ; its screens at $CC00 / $CD00 (+ $200 the next row)
    ld c, b
    ld b, 25
@cell:
    push bc
    ld a, (FvTown)
    or a
    jr z, @seen
    ld a, c                          ; a town: the row inside?
    ld hl, FvAreaY0
    sub (hl)
    jr c, @black
    ld hl, FvAreaH2
    cp (hl)
    jr nc, @black
    jr @meta
@seen:
    ld a, c                          ; a planet: the quarter (metatile row / 6) seen?
    srl a
    ld l, 0
-   cp 6
    jr c, +
    sub 6
    inc l
    jr -
+   ld a, l
    add a, a
    ld l, a
    ld a, (FvT)
    add a, l
    add a, MapSeen & $FF
    ld l, a
    ld h, MapSeen >> 8
    ld a, (FvT + 1)
    and (hl)
    jr z, @black
@meta:
    ld a, c
    srl a                            ; the metatile row
    ld h, 0
-   cp 12
    jr c, +
    sub 12
    inc h
    jr -
+   add a, a
    add a, a
    add a, a
    add a, a
    ld l, a
    ld a, (FvIr)
    or l
    ld l, a
    ld a, (FvSy)
    neg
    add a, h
    and 1
    add a, a
    ld h, a
    ld a, (FvHb)
    add a, h
    ld h, a
    ld l, (hl)                       ; the metatile
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (FvQ)
    bit 0, c
    jr z, +
    add a, 4
+   or l
    ld l, a
    ld a, h
    add a, $40
    ld h, a
    ld a, (FvMtBank)
    di
    ld ($FFFE), a
    ldi
    ldi
    ld a, 1
    ld ($FFFE), a
    ei
    jr @next
@black:
    call FvBlackOut
@next:
    pop bc
    ld a, c
    inc a
    cp 192
    jr c, +
    xor a
+   ld c, a
    dec b
    jp nz, @cell
    ret

FvPutRow:                            ; 32 cells at HL -> name table row A, the first to column C (round at 32)
    ld (FvPr), a
    ld a, c
    ld (FvPc), a
    push hl
    ld a, (FvPr)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, $7800
    add hl, de
    push hl                          ; the row's start
    ld a, (FvPc)
    add a, a
    ld e, a
    ld d, 0
    add hl, de
    ex de, hl
    pop bc
    pop hl
    push bc
    ld a, (FvPc)
    neg
    add a, 32
    add a, a
    ld b, a
    di
    rst $08
    ld c, $BE
-   outi                             ; (28 cycles a byte: safe with the display on)
    jr nz, -
    pop de
    ld a, (FvPc)
    add a, a
    jr z, +
    ld b, a
    rst $08
-   outi
    jr nz, -
+   ei
    ret

FvPutCol:                            ; B cells at HL -> name table column A from row C on (round at 28)
    ld (FvPc), a
    ld a, c
    ld (FvPr), a
-   push bc
    push hl
    ld a, (FvPr)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (FvPc)
    add a, a
    ld e, a
    ld d, $78
    add hl, de
    ex de, hl
    pop hl
    di
    rst $08
    ld a, (hl)
    out ($BE), a
    inc hl
    ld a, (hl)
    nop
    out ($BE), a
    ei
    inc hl
    ld a, (FvPr)
    inc a
    cp 28
    jr c, +
    xor a
+   ld (FvPr), a
    pop bc
    djnz -
    ret

FvMark:                              ; the party's mark (sprites 0-3, FvTick: $C900 its y, $C980 / $C981 its x and
                                     ; first tile) over its metatile, if that is on the screen
    xor a
    ld (MapHere), a
    ld a, $D0
    ld ($C900), a
    ld a, (ViewPX)
    cp $FF
    ret z
    ld c, a                          ; (+ the area's first metatile column / row on the map)
    ld a, (FvAreaX0)
    srl a
    add a, c
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, (FvCX)
    or a
    sbc hl, de
    ld a, h
    and 7
    ret nz
    ld a, l
    cp 241
    ret nc
    ld ($C980), a                    ; (the 2 x 2 sprites cover the metatile)
    ld a, (ViewPY)
    ld c, a
    ld a, (FvAreaY0)
    srl a
    add a, c
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, (FvCY)
    or a
    sbc hl, de
    jr nc, +
    ld de, 1536
    add hl, de
+   ld a, h
    or a
    ret nz
    ld a, l
    cp 177
    ret nc
    dec a                            ; (a sprite shows a line below its y; 0 -> $FF: the top line)
    ld (MapSprY), a
    ld b, a
    ld a, (MapShown)
    or a
    jr z, +
    ld a, b
    ld ($C900), a
+   ld a, (FvMarkT)                  ; (its copy: sprite tile = the tile - $100)
    ld ($C981), a
    ld a, $D0
    ld ($C901), a
    ld a, 1
    ld (MapHere), a
    ret
.ENDS

; --- the pictures at half size, made by the console from your ROM (bank 35, PLANET_BANK) --------------------
; The patch holds none of the game's pictures. ViewBuild (FAR_VIEW_BUILD; ViewSetup first) makes the area's:
; first each ROM tile its metatiles use that is not made yet, into the cartridge RAM (kept: VS_DONE, VS_KEY;
; every area of the set uses them), in the order the ROM packs them: a town's 4 x 4 in palette indices (bit
; planes, VS_TW), a planet's two main colors (VS_OWST); then a town's one tile a metatile from its four (tiles
; $000-, the same tile once; VS_MAP), or for a planet's
; picture each metatile's main color (VB_MAINS: PlanetTiles, one pixel a metatile, 128 x 96 = 16 x 12 tiles into
; $000-$0BF; quarters not seen black). The colors are the tile set's (the background palette; the frames' and
; letters' colors 1 and 2 are the same in every tile set); the sprite palette's first color is the background
; color that equals it (VSpr). ps_map_inc.py view_build / planet_picture make the same, for the build's checks and
; the tests.
.BANK 35 SLOT 2
.SECTION "planet_code" FREE
PlanetDispatch:                      ; A = FAR_PLANET_FIRST and up (Call35)
    cp FAR_FV_TICK
    jp z, FvTick
    cp FAR_FV_TILES
    jp z, FvTiles
    cp FAR_FV_FILL
    jp z, FvFill
    cp FAR_FV_FRAME
    jp z, FvFrameOut
    cp FAR_FV_PREP
    jp z, FvPrep
    cp FAR_FV_GLYPHS
    jp z, FvGlyphs
    cp FAR_VIEW_RELOAD
    jr nz, +
    xor a                            ; the view at rest, as after an event (LABEL_6925); it returns into Stub_Far
    jp $6AE5
+   cp FAR_VIEW_BUILD
    jr nz, +
    jp ViewBuild
+   cp FAR_MAP_LAYOUT
    jp nz, PlanetTiles
    ld a, (MapF)                     ; MapLayout: the floor's 128 bytes -> MapLay
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, MapLayouts
    add hl, de
    ld de, MapLay
    ld bc, 128
    ldir
    ret

FvTiles:                             ; the full view: tiles FvTFirst on (FvTN of them) of the set FvTSet (0 the
    push ix                          ; planets', 1 the towns'; LABEL_3FA's four streams) straight to VRAM, a tile at
    ld a, (FvTSet)                   ; a time (the colors are black meanwhile)
    or a
    ld a, VIEW_OW_BANK
    jr z, +
    ld a, VIEW_TOWN_BANK
+   ld (VM), a
    ld a, (FvTSet)
    call StreamsInit
    call VbSlot1
    ld hl, (FvTFirst)                ; (8 bytes a tile in each stream)
    add hl, hl
    add hl, hl
    add hl, hl
    call SkipAll
    call VbSlot1End
    ld hl, (FvTFirst)
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, $4000
    add hl, de
    ex de, hl
    ld bc, (FvTN)
-   push bc
    push de
    call VbSlot1
    call DecodeTile
    call VbSlot1End
    pop de
    di
    rst $08
    ld hl, VB_TILE
    ld bc, 32 << 8 | $BE
--  outi                             ; (28 cycles a byte: safe with the display on)
    jr nz, --
    ei
    ld hl, 32
    add hl, de
    ex de, hl
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, -
    pop ix
    ret

ViewBuild:                           ; (see above) MapTileBak is parked (MapScreen): its room is ours
    push ix
    call VbSetup
    call VbUsed
    call VbTiles
    call VbMetas
    pop ix
    ret

VbSetup:                             ; the tile set's banks (LABEL_DF1 + 14 x ViewTs), its colors (OutPal) and VSpr
    ld a, (ViewTs)
    ld l, a
    ld h, 0
    add hl, hl
    ld e, l
    ld d, h
    add hl, hl
    add hl, hl
    add hl, hl
    or a
    sbc hl, de                       ; (x 14)
    ld de, $0DF1
    add hl, de
    ld e, (hl)                       ; +0: the screens' table, +2: their bank
    inc hl
    ld a, (hl)
    sub $40                          ; (slot 1)
    ld d, a
    ld (VScrTab), de
    inc hl
    ld a, (hl)
    ld (VScrBank), a
    ld de, 7
    add hl, de
    ld a, (hl)                       ; +9: the metatiles' bank
    ld (VMtBank), a
    inc hl
    ld a, (hl)                       ; +10: the palette (bank 0: 16 colors, then the sprite palette's first)
    inc hl
    ld h, (hl)
    ld l, a
    ld de, OutPal
    ld b, 16
-   ld a, (hl)
    and $3F
    ld (de), a
    inc hl
    inc de
    djnz -
    ld a, (hl)                       ; VSpr: the first of the 16 that is the sprite palette's color
    and $3F
    ld hl, OutPal
    ld bc, 16
    cpir
    ld a, 15
    sub c
    ld (VSpr), a
    ret

VbUsed:                              ; VB_USED: the metatiles on the area's screens (VB_FLAGS while the screens
    ld hl, VB_REF                    ; are read); VB_REF: the ROM tiles they use (not the sprite palette's
    ld b, 64                         ; quarters)
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld hl, VB_FLAGS                  ; (B = 0: 256)
-   ld (hl), a
    inc l
    djnz -
    ld a, (ViewH)                    ; ViewH / 12 rows of ViewW / 16 screens
    ld c, 0
-   inc c
    sub 12
    jr nz, -
    ld a, c
    ld (VCnt), a
    ld a, (ViewSy)
    ld c, a
@sy:
    ld a, (ViewW)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld (VM), a
    ld a, (ViewSx)
    ld b, a
@sx:
    push bc
    call ScrMark
    pop bc
    inc b
    ld hl, VM
    dec (hl)
    jr nz, @sx
    inc c
    ld hl, VCnt
    dec (hl)
    jr nz, @sy
@mt:                                 ; (VM = 0 now)
    ld a, (VM)
    ld l, a
    ld h, VB_FLAGS >> 8
    ld a, (hl)
    or a
    jr z, @next
    ld a, l
    ld de, VB_DESC
    call MtDescA
    ld hl, VB_DESC
    ld b, 4
-   ld e, (hl)
    inc hl
    ld a, (hl)
    inc hl
    bit 3, a
    jr nz, +                         ; (the sprite palette: no ROM tile)
    and 1
    ld d, a                          ; DE = the ROM tile
    push hl
    ex de, hl
    ld de, VB_REF
    call VBitAddr
    or (hl)
    ld (hl), a
    pop hl
+   djnz -
@next:
    ld hl, VM
    inc (hl)
    jr nz, @mt
    ld hl, VB_FLAGS                  ; the flags -> VB_USED's bits (bit n & 7 of byte n / 8)
    ld de, VB_USED
--  ld b, 8
-   ld a, (hl)
    inc l
    add a, $FF                       ; (carry: not 0)
    rr c
    djnz -
    ld a, c
    ld (de), a
    inc de
    ld a, l
    or a
    jr nz, --
    ret

ScrMark:                             ; screen (B, C): its metatiles in VB_FLAGS
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    call ScrAddr35
    ex de, hl                        ; DE = the runs
    ld h, VB_FLAGS >> 8
@run:
    ld a, (de)
    inc de
    or a
    jr z, @end
    jp m, @lit
    ld a, (de)                       ; a repeat: its metatile
    inc de
    ld l, a
    ld (hl), h
    jr @run
@lit:
    and $7F
    jr z, @run
    ld b, a
-   ld a, (de)
    inc de
    ld l, a
    ld (hl), h
    djnz -
    jr @run
@end:
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

ScrAddr35:                           ; B = screen column, C = row (slot 1 = the screens' bank) -> HL = its runs
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, c                         ; (9 a row)
    add a, b
    ld l, a
    ld h, 0
    add hl, hl
    ld de, (VScrTab)
    add hl, de
    ld e, (hl)
    inc hl
    ld a, (hl)
    sub $40                          ; (a slot 2 address -> slot 1)
    ld h, a
    ld l, e
    ret

MtIsUsed:                            ; A = a metatile -> NZ if it is on the area's screens
    ld l, a
    ld h, 0
    ld de, VB_USED
    call VBitAddr
    and (hl)
    ret

VBitAddr:                            ; HL = n, DE = the bits -> HL = its byte, A = its mask; keeps BC
    ld a, l
    and 7
    push af
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    add hl, de
    pop af
    push hl
    ld hl, VBitTab
    add a, l
    ld l, a
    jr nc, +
    inc h
+   ld a, (hl)
    pop hl
    ret
VBitTab: .DB 1, 2, 4, 8, 16, 32, 64, 128

MtDescA:                             ; A = a metatile: its four quarters (tile, flags) -> DE (its bank at $4000 + 8 A)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    push de
    ld de, $4000
    add hl, de
    pop de
    ld bc, 8
    ld a, (VMtBank)
RomCopy:                             ; BC bytes from HL (slot 1, bank A) to DE, the interrupts off meanwhile
    push bc
    ld b, a
    ld a, i                          ; (P/V = the interrupts were on)
    ld a, b
    pop bc
    push af
    di
    ld ($FFFE), a
    ldir
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

; the first part: the ROM tiles VB_REF has that VS_DONE has not, unpacked in order up to the last of them
; (LABEL_3FA's format: four streams, one a bit plane, of runs: a repeat (1-127, then the byte) or $80 + a
; literal count (then the bytes); 0 ends a stream); the others are skipped
VbTiles:
    call VbCache
    ld hl, VS_DONE                   ; the set's tiles made -> VB_DONE
    ld a, (ViewTs)
    cp 4
    jr c, +
    ld hl, VS_DONE + 52
+   ld de, VB_DONE
    ld bc, 52
    call SramCopy
    ld hl, VB_REF                    ; VB_REF: those not made yet
    ld de, VB_DONE
    ld b, 52
-   ld a, (de)
    cpl
    and (hl)
    ld (hl), a
    inc hl
    inc de
    djnz -
    ld hl, VB_REF + 51               ; the last of them -> VTmax (none: done)
    ld b, 52
-   ld a, (hl)
    or a
    jr nz, +
    dec hl
    djnz -
    ret
+   ld c, 7
-   rlca
    jr c, +
    dec c
    jr -
+   ld a, b
    dec a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    or c
    ld l, a
    ld (VTmax), hl
    ld a, (ViewTs)                   ; the streams: the four planes one after the other
    cp 4
    ld a, VIEW_OW_BANK
    ld c, 0
    jr c, +
    ld a, VIEW_TOWN_BANK
    inc c
+   ld (VM), a
    ld a, c
    call StreamsInit
    ld hl, 0
    ld (VT), hl
@tile:
    ld hl, (VT)                      ; not needed: skip it and those after it that are not
    ld de, VB_REF
    call VBitAddr
    and (hl)
    jr nz, @make
    ld bc, 0
-   inc bc
    push bc
    ld hl, (VT)
    add hl, bc
    ld de, VB_REF
    call VBitAddr
    pop bc
    and (hl)
    jr z, -
    ld hl, (VT)
    add hl, bc
    ld (VT), hl
    ld h, b
    ld l, c
    add hl, hl
    add hl, hl
    add hl, hl                       ; (8 bytes a tile in each stream)
    push hl
    call VbSlot1
    pop hl
    call SkipAll
    call VbSlot1End
@make:
    call VbSlot1
    call DecodeTile
    call VbSlot1End
    call Shrink
    ld hl, (VT)
    ld de, (VTmax)
    or a
    sbc hl, de
    jr z, +
    add hl, de
    inc hl
    ld (VT), hl
    jr @tile
+   ld hl, VB_DONE                   ; they are made now
    ld de, VB_REF
    ld b, 52
-   ld a, (de)
    or (hl)
    ld (hl), a
    inc hl
    inc de
    djnz -
    ld de, VS_DONE
    ld a, (ViewTs)
    cp 4
    jr c, +
    ld de, VS_DONE + 52
+   ld hl, VB_DONE
    ld bc, 52
    jp SramCopy

VbSlot1:                             ; slot 1 = the ROM tiles' bank (VM), the interrupts off (VIntOn: they were
    ld a, i                          ; on); keeps HL, DE, BC
    ld a, 0
    jp po, +
    inc a
+   ld (VIntOn), a
    di
    ld a, (VM)
    ld ($FFFE), a
    ret

VbSlot1End:                          ; slot 1 = bank 1 again, the interrupts as they were; keeps HL, DE, BC
    ld a, 1
    ld ($FFFE), a
    ld a, (VIntOn)
    or a
    ret z
    ei
    ret

VbCache:                             ; VS_KEY: else no ROM tile is made (VS_DONE cleared) and the key is set
    ld hl, VS_KEY
    ld de, VB_REC
    ld bc, 3
    call SramCopy
    ld hl, VB_REC
    ld a, (hl)
    cp $56                           ; "V"
    jr nz, @new
    inc hl
    ld a, (hl)
    cp $57                           ; "W"
    jr nz, @new
    inc hl
    ld a, (hl)
    cp VS_VERSION
    ret z
@new:
    ld hl, VB_DONE
    ld b, 104
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld hl, VB_DONE
    ld de, VS_DONE
    ld bc, 104
    call SramCopy
    ld hl, VB_REC
    ld (hl), $56
    inc hl
    ld (hl), $57
    inc hl
    ld (hl), VS_VERSION
    ld hl, VB_REC
    ld de, VS_KEY
    ld bc, 3
    jp SramCopy

StreamsInit:                         ; A = 0 the planets' tiles, else the towns' -> VB_STR: the four streams from
    ld hl, VStreams                  ; their starts (VStreams, made by the build: no scan with the interrupts off)
    or a
    jr z, +
    ld hl, VStreams + 8
+   ld ix, VB_STR
    ld b, 4
-   ld a, (hl)
    ld (ix+0), a
    inc hl
    ld a, (hl)
    ld (ix+1), a
    inc hl
    ld (ix+2), 0
    ld de, 5
    add ix, de
    djnz -
    ret

SkipAll:                             ; HL = bytes to skip in each of the four streams (VbSlot1 done: slot 1 = their
    ld a, h                          ; bank); in pieces of 64, with the interrupts on a moment between them (the
    or l                             ; frame interrupt plays the music: never a frame without it)
    ret z
    ld bc, 64
    ld a, h
    or a
    jr nz, +
    ld a, l
    cp c
    jr nc, +
    ld c, l                          ; (less than 64: the rest)
+   or a
    sbc hl, bc
    push hl
    ld h, b
    ld l, c
    call SkipPiece
    call VbSlot1End                  ; (a frame interrupt waiting is taken here)
    call VbSlot1
    pop hl
    jr SkipAll

SkipPiece:                           ; HL = bytes to skip in each of the four streams
    ld ix, VB_STR
    ld b, 4
-   push bc
    push hl
    call SkipStream
    pop hl
    ld de, 5
    add ix, de
    pop bc
    djnz -
    ret

SkipStream:                          ; HL = bytes to skip in the stream at IX
    ld e, (ix+0)
    ld d, (ix+1)
@loop:
    ld a, h
    or l
    jr z, @end
    ld a, (ix+2)
    or a
    jr nz, @have
    ld a, (de)                       ; a new run
    or a
    jr z, @stop
    inc de
    bit 7, a
    jr z, @rep
    and $7F
    jr z, @loop
    ld (ix+2), a
    ld (ix+4), 1
    jr @have
@rep:
    ld (ix+2), a
    ld a, (de)
    inc de
    ld (ix+3), a
    ld (ix+4), 0
    jr @have
@stop:                               ; the end: zeros from here (the 0 stays)
    ld (ix+3), a
    ld (ix+4), a
    dec a
    ld (ix+2), a
@have:
    ld c, (ix+2)                     ; C = what the run has left
    ld a, h
    or a
    jr nz, @all
    ld a, l
    cp c
    jr nc, @all
    ld a, c                          ; less than the run: HL of it
    sub l
    ld (ix+2), a
    ld c, l
    ld hl, 0
    jr @adv
@all:
    ld (ix+2), 0
    ld a, l
    sub c
    ld l, a
    jr nc, @adv
    dec h
@adv:
    ld a, (ix+4)                     ; a literal: past C bytes
    or a
    jr z, @loop
    ld a, e
    add a, c
    ld e, a
    jr nc, @loop
    inc d
    jr @loop
@end:
    ld (ix+0), e
    ld (ix+1), d
    ret

DecodeTile:                          ; the streams' next 8 bytes each -> VB_TILE (rows of 4 planes); slot 1 = their bank
    ld ix, VB_STR
    ld de, VB_TILE
    call StrTake
    ld ix, VB_STR + 5
    ld de, VB_TILE + 1
    call StrTake
    ld ix, VB_STR + 10
    ld de, VB_TILE + 2
    call StrTake
    ld ix, VB_STR + 15
    ld de, VB_TILE + 3
StrTake:                             ; the stream at IX: its next 8 bytes -> DE, DE + 4, ... (VB_TILE: one page)
    ld l, (ix+0)
    ld h, (ix+1)
    ld b, (ix+2)                     ; B = left of the run
    ld c, 8                          ; C = bytes still wanted
    ld a, (ix+4)
    or a
    jr nz, @lit
    ld a, (ix+3)
@rep:                                ; a repeat of A
    inc b
    dec b
    jr z, @new
-   ld (de), a
    inc e
    inc e
    inc e
    inc e
    dec c
    jr z, @endrep
    djnz -
    jr @new
@lit:                                ; a literal: the bytes at HL
    inc b
    dec b
    jr z, @new
-   ld a, (hl)
    inc hl
    ld (de), a
    inc e
    inc e
    inc e
    inc e
    dec c
    jr z, @endlit
    djnz -
@new:
    ld a, (hl)                       ; the next run
    or a
    jr z, @end
    inc hl
    jp m, +
    ld b, a
    ld a, (hl)
    inc hl
    ld (ix+4), 0
    jr @rep
+   and $7F
    ld b, a
    ld (ix+4), 1
    jr @lit
@end:                                ; the end: zeros from here (the 0 stays)
    ld b, $FF
    ld (ix+4), a
    jr @rep
@endrep:
    ld (ix+3), a
@endlit:
    dec b
    ld (ix+0), l
    ld (ix+1), h
    ld (ix+2), b
    ret

Shrink:                              ; VB_TILE -> its record (VB_REC) -> a town's: VS_TW; a planet's: only its two
    call TileToPix                   ; indices and counts (VS_OWST) at VT
    call PixHist
    call TopTwo
    ld a, c
    ld (VMain), a
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or c
    ld hl, VB_REC + 8
    ld (hl), a
    inc hl
    ld (hl), b
    inc hl
    ld (hl), d
    ld a, (ViewTs)
    cp 4
    jr c, @planet
    call Blocks
    call PackPlanes
    ld hl, (VT)
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, VS_TW
    add hl, de
    ex de, hl
    ld hl, VB_REC
    ld bc, 8
    jp SramCopy
@planet:
    ld hl, (VT)                      ; a planet's tile: its two indices
    ld d, h
    ld e, l
    add hl, hl
    add hl, de
    ld de, VS_OWST
    add hl, de
    ex de, hl
    ld hl, VB_REC + 8
    ld bc, 3
    jp SramCopy

TileToPix:                           ; VB_TILE -> VB_PIX: 64 palette indices
    ld hl, VB_TILE
    ld de, VB_PIX
    ld a, 8
@row:
    push af
    ld b, (hl)                       ; the planes 0-3: B, C, D, E
    inc hl
    ld c, (hl)
    inc hl
    push de
    ld d, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ex (sp), hl                      ; HL = VB_PIX's, the tile's on the stack
.REPT 8
    xor a
    rl e
    rla
    rl d
    rla
    rl c
    rla
    rl b
    rla
    ld (hl), a
    inc hl
.ENDR
    ex (sp), hl
    pop de
    pop af
    dec a
    jp nz, @row
    ret

PixHist:                             ; VB_TH (16 counts at the start of a page): VB_PIX's values counted
    ld hl, VB_TH
    xor a
.REPT 16
    ld (hl), a
    inc l
.ENDR
    ld de, VB_PIX
    ld b, 8
-
.REPT 8
    ld a, (de)
    inc e
    ld l, a
    inc (hl)
.ENDR
    djnz -
    ret

TopTwo:                              ; VB_TH -> C = the most common value (the first of equals), B = its count,
    ld hl, VB_TH                     ; E = the next one (the first of equals), D = its count (0, 0: none)
    ld bc, 0
    ld de, 0
.REPT 16 INDEX N
    ld a, (hl)
    inc l
    cp d
    jr c, +                          ; (not more than the second)
    jr z, +
    cp b
    jr c, ++                         ; (more than the second, not more than the first: the second)
    jr z, ++
    ld d, b                          ; (more than the first: the first, and the first the second)
    ld e, c
    ld b, a
    ld c, N
    jr +
++  ld d, a
    ld e, N
+
.ENDR
    ret

Blocks:                              ; VB_PIX's 16 blocks of 2 x 2 -> VB_TILE (16 indices): each its most common
    ld hl, VB_PIX                    ; index; equals: one that is not the tile's main one (VMain), then the first
    ld ix, VB_TILE                   ; (top left, top right, bottom left, bottom right)
@blk:
    ld b, (hl)                       ; B, C, D, E = the four
    inc l
    ld c, (hl)
    ld a, l
    add a, 7
    ld l, a
    ld d, (hl)
    inc l
    ld e, (hl)
    ld a, l
    sub 8
    ld l, a
    ld a, b
    cp c
    jr nz, @bc
    cp d                             ; B = C: B, unless it is B, B, D, D
    jr z, @put
    cp e
    jr z, @put
    ld a, d
    cp e
    ld a, b
    jr nz, @put
    ld a, (VMain)                    ; B, B, D, D: D if B is the main index, else B
    cp b
    ld a, b
    jr nz, @put
    ld a, d
    jr @put
@bc:
    cp d
    jr nz, @bd
    cp e                             ; B = D: B, unless it is B, C, B, C
    jr z, @put
    ld a, c
    cp e
    ld a, b
    jr nz, @put
@two:                                ; B and C twice each, or all four different: C if B is the main index, else B
    ld a, (VMain)
    cp b
    ld a, b
    jr nz, @put
    ld a, c
    jr @put
@bd:
    ld a, c
    cp d
    jr nz, @cd
    cp e                             ; C = D: C, unless it is B, C, C, B
    jr z, @put
    ld a, b
    cp e
    jr z, @two
    ld a, c
    jr @put
@cd:                                 ; B, C, D different: E if it is one of them (a pair)
    ld a, e
    cp b
    jr z, @put
    cp c
    jr z, @put
    cp d
    jr z, @put
    jr @two
@put:
    ld (ix+0), a
    inc ix
    inc l                            ; the next block; past the second pixel row at a block row's end
    ld a, l
    and 15
    jr nz, @blk
    ld a, l
    add a, 8
    ld l, a
    cp (VB_PIX + 64) & $FF
    jr c, @blk
    ret

PackPlanes:                          ; VB_TILE (4 x 4 indices) -> VB_REC + 0-7: a row, 2 bytes: plane 0 + 16 x plane 1,
    ld hl, VB_TILE                   ; plane 2 + 16 x plane 3 (bit 3 = the left pixel)
    ld ix, VB_REC
    ld a, 4
@row:
    push af
    ld bc, 0
    ld de, 0
.REPT 4
    ld a, (hl)
    inc hl
    rra
    rl b
    rra
    rl c
    rra
    rl d
    rra
    rl e
.ENDR
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, a
    or b
    ld (ix+0), a
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or d
    ld (ix+1), a
    inc ix
    inc ix
    pop af
    dec a
    jr nz, @row
    ret

; the second part: each metatile on the area's screens, from its ROM tiles' 4 x 4
VbMetas:
    ld hl, VB_TAB                    ; none yet
    ld b, 0
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld (VSlots), a
    ld (VM), a
@mt:
    ld a, (VM)
    call MtIsUsed
    jr z, @next
    ld a, (VM)
    ld de, VB_DESC
    call MtDescA
    ld hl, VB_DESC
    ld de, VB_QUAD
    call MtQuads
    ld a, (VNoTiles)
    or a
    jr z, +
    call MtMain
    jr @next
+   call MtTileMake
@next:
    ld hl, VM
    inc (hl)
    jr nz, @mt
    ret

MtQuads:                             ; HL = 4 x (tile, flags) -> DE: their ROM tiles' 4 x 4 (11 bytes each); with
    ld b, 4                          ; VNoTiles only their two indices (+ 8; the sprite palette's: nothing)
-   push bc
    ld c, (hl)
    inc hl
    ld a, (hl)
    inc hl
    push hl
    push de
    bit 3, a
    jr nz, @on
    and 1
    ld b, a                          ; BC = the ROM tile
    ld a, (VNoTiles)
    or a
    jr nz, @st
    ld h, b
    ld l, c
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, VS_TW                     ; (a town's: a planet's picture takes only the indices)
    add hl, bc
    ld bc, 8
    call SramCopy
    jr @on
@st:
    ld h, b
    ld l, c
    add hl, hl
    add hl, bc
    ld bc, VS_OWST
    add hl, bc
    ex de, hl
    ld bc, 8
    add hl, bc
    ex de, hl
    ld bc, 3
    call SramCopy
@on:
    pop de
    ld hl, 11
    add hl, de
    ex de, hl
    pop hl
    pop bc
    djnz -
    ret

MtMain:                              ; a planet's picture: VB_MAINS[VM] <- the most common color of its quarters'
    ld hl, VB_HIST                   ; two most common (counted; the sprite palette's: its first, 64); the first
    xor a                            ; of equals (VBlk: the best count so far, VBlk + 1 its color)
.REPT 16
    ld (hl), a
    inc hl
.ENDR
    ld (VBlk), a
    ld (VBlk + 1), a
    ld hl, VB_DESC + 1
    ld de, VB_QUAD + 8
    ld b, 4
@q:
    push bc
    push hl
    bit 3, (hl)
    jr z, @tile
    ld a, (VSpr)
    ld c, 64
    call HistAdd
    jr @on
@tile:
    push de
    ld a, (de)
    and $0F
    inc de
    ex de, hl
    ld c, (hl)
    call HistAdd
    pop de
    push de
    ld a, (de)
    rrca
    rrca
    rrca
    rrca
    and $0F
    inc de
    inc de
    ex de, hl
    ld c, (hl)
    call HistAdd
    pop de
@on:
    ld hl, 11
    add hl, de
    ex de, hl
    pop hl
    inc hl
    inc hl
    pop bc
    djnz @q
    ld a, (VM)
    ld l, a
    ld h, VB_MAINS >> 8
    ld a, (VBlk + 1)
    ld (hl), a
    ret

HistAdd:                             ; A = a color, C = a count: VB_HIST (at most 255); the best so far (VBlk: more,
    ld (VBlk + 2), a                 ; or as many and a smaller color); keeps BC, DE
    add a, VB_HIST & $FF
    ld l, a
    ld h, VB_HIST >> 8
    ld a, (hl)
    add a, c
    jr nc, +
    ld a, 255                        ; (only all four quarters one color reach 256)
+   ld (hl), a
    ld hl, VBlk
    cp (hl)
    ret c
    jr nz, @best
    ld a, (VBlk + 2)                 ; as many: the smaller color
    inc hl
    cp (hl)
    ret nc
    ld (hl), a
    ret
@best:
    ld (hl), a
    inc hl
    ld a, (VBlk + 2)
    ld (hl), a
    ret

MtTileMake:                          ; the metatile's tile from its four quarters -> $000- (one the same: that one);
    ld hl, VB_QN                     ; VS_MAP
    ld (VBlk), hl
    ld hl, VB_DESC + 1
    ld de, VB_QUAD
    ld b, 4
-   ld a, (hl)
    inc hl
    inc hl
    push hl
    push bc
    push de
    ld hl, (VBlk)
    call Straight
    ld (VBlk), hl
    pop de
    ld hl, 11
    add hl, de
    ex de, hl
    pop bc
    pop hl
    djnz -
    ld hl, VB_QN                     ; the rows: the left quarter's 4 pixels high, the right one's low (RLD: (HL)
    ld de, VB_OUT                    ; = the planes 0 or 2 of the row, A = 1 or 3 with the nibbles swapped)
    ld c, 2
@half:
    ld b, 8                          ; (4 rows, 2 bytes each)
-   set 3, l
    ld a, (hl)
    res 3, l
    rld
    rrca
    rrca
    rrca
    rrca
    inc e
    ld (de), a
    dec e
    ld a, (hl)
    ld (de), a
    inc e
    inc e
    inc l
    djnz -
    ld a, l                          ; the bottom two quarters
    add a, 8
    ld l, a
    dec c
    jr nz, @half
    ld hl, VB_OUT                    ; its sum: where to look in VB_TAB
    xor a
.REPT 32
    add a, (hl)
    inc l
.ENDR
    ld (VBlk), a
@probe:
    ld a, (VBlk)
    ld l, a
    ld h, VB_TAB >> 8
    ld a, (hl)
    or a
    jr z, @new
    dec a
    ld (VBlk + 1), a
    call TileSame
    ld a, (VBlk + 1)
    jr z, @found
    ld hl, VBlk
    inc (hl)
    jr @probe
@new:
    ld a, (VSlots)
    inc a
    ld (hl), a
    dec a
    call TileAddr
    ld a, d
    or $40                           ; (a VRAM write)
    ld d, a
    ld hl, VB_OUT
    ld b, 32
    ld a, i
    push af
    di
    rst $08
-   ld a, (hl)
    out ($BE), a
    inc hl
    djnz -
    pop af
    jp po, +
    ei
+   ld a, (VSlots)
    ld hl, VSlots
    inc (hl)
@found:
    ld (VBlk + 1), a
    ld a, (VM)
    ld e, a
    ld d, VS_MAP >> 8
    ld hl, VBlk + 1
    ld bc, 1
    jp SramCopy

Straight:                            ; A = flags (bit 1 mirrored, bit 2 upside down, bit 3 the sprite palette), DE =
    bit 3, a                         ; the ROM tile's 4 x 4 -> (HL): 8 bytes as they are shown; HL + 8
    jp nz, @spr
    ld b, MirrorTab >> 8
    bit 2, a
    jr nz, @flip
    bit 1, a
    jr nz, @mir
    ex de, hl
.REPT 8
    ldi
.ENDR
    ex de, hl
    ret
@mir:
.REPT 8
    ld a, (de)
    inc de
    ld c, a
    ld a, (bc)
    ld (hl), a
    inc hl
.ENDR
    ret
@flip:                               ; upside down: from the last row
    ex de, hl
    ld bc, 6
    add hl, bc
    bit 1, a
    jr nz, @fm
.REPT 4
    ldi
    ldi
    dec hl
    dec hl
    dec hl
    dec hl
.ENDR
    ex de, hl
    ret
@fm:
    ld b, MirrorTab >> 8
.REPT 4
    ld a, (hl)
    inc hl
    ld c, a
    ld a, (bc)
    ld (de), a
    inc de
    ld a, (hl)
    inc hl
    ld c, a
    ld a, (bc)
    ld (de), a
    inc de
    dec hl
    dec hl
    dec hl
    dec hl
.ENDR
    ex de, hl
    ret
@spr:                                ; the sprite palette's: VSpr everywhere
    ld a, (VSpr)
    ld c, 0
    rrca
    jr nc, +
    ld c, $0F
+   rrca
    jr nc, +
    set 4, c
    set 5, c
    set 6, c
    set 7, c
+   ld b, 0
    rrca
    jr nc, +
    ld b, $0F
+   rrca
    jr nc, +
    set 4, b
    set 5, b
    set 6, b
    set 7, b
+
.REPT 4
    ld (hl), c
    inc hl
    ld (hl), b
    inc hl
.ENDR
    ret

Mirror:                              ; A -> A with each nibble's 4 bits the other way round; keeps BC, DE
    add a, MirrorTab & $FF
    ld l, a
    ld a, MirrorTab >> 8
    adc a, 0
    ld h, a
    ld a, (hl)
    ret

TileAddr:                            ; A = a tile -> DE = A x 32; keeps HL, BC
    push hl
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    pop hl
    ret

TileSame:                            ; A = a tile -> Z if VRAM has VB_OUT there
    call TileAddr
    ld hl, VB_OUT
    ld b, 32
    ld a, i
    push af
    di
    rst $08                          ; (a read: VRAM address as it is)
-   in a, ($BE)
    cp (hl)
    jr nz, +
    inc hl
    djnz -
+   pop bc                           ; (C = the flags of ld a, i: P/V)
    push af                          ; (Z of the compare)
    push bc
    pop af
    jp po, +
    ei
+   pop af
    ret

; MapPage = a planet (ViewSetup done): its picture -> tiles $000-$0BF, a tile row at a time; colors -> the
; sprite palette
PlanetTiles:
    push ix
    ld a, 1
    ld (VNoTiles), a
    call ViewBuild                   ; the metatiles' main colors (VB_MAINS)
    ld hl, OutPal
    ld de, $C000
    ld b, 16
    di
    rst $08
-   ld a, (hl)
    out ($BE), a
    inc hl
    djnz -
    ei
    ld a, (MapPage)                  ; its quarters seen -> MapSeen
    rrca
    rrca
    rrca
    ld l, a
    ld h, PREC0 >> 8
    ld de, MapSeen
    ld bc, 32
    call SramCopy1
    ld a, (OptByte0)                 ; MAP REVEAL = ALL: the whole planet
    and REVEAL_BIT
    jr z, +
    ld hl, MapSeen
    ld b, 32
-   ld (hl), $FF
    inc hl
    djnz -
+
    ld hl, VB_PAIRK                  ; no smoothed pair yet (VB_PAIRK, VB_PAIRV)
    ld b, 160
    xor a
-   ld (hl), a
    inc hl
    djnz -
    xor a
    ld (PlY), a
    ld (PlQ), a
    ld (PlSc), a
    ld (PlSy), a
    ld a, 6
    ld (PlQn), a
@row:
    ld a, (PlSc)                     ; a new screen row: its 8 screens' runs from their starts
    or a
    call z, RsInit
    ld hl, PlSc
    dec (hl)
    call RsRow                       ; the row's metatiles (VB_IDS) -> its colors (MapLay)
    call PlRow
    ld a, (PlY)                      ; the row's VRAM address: (y / 8) x 512 + (y & 7) x 4
    and $07
    add a, a
    add a, a
    ld e, a
    ld a, (PlY)
    rrca
    rrca
    and $3E                          ; (y / 8) x 2 = the high byte of (y / 8) x 512
    or $40                           ; (a VRAM write)
    ld d, a
    ld (PlAddr), de
    ld a, (PlQ)                      ; the quarter row's seen bits: MapSeen[quarter row x 2 + x / 8], bit x & 7
    add a, a
    ld l, a
    ld h, 0
    ld de, MapSeen
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld (PlMask), de
    ld hl, MapLay
@tile:
    ld a, (hl)                       ; all 8 pixels one color (most of a planet): each plane $00 or $FF
.REPT 7
    inc l
    cp (hl)
    jr nz, @mixed
.ENDR
    inc l
    ld e, a
    rr e
    sbc a, a
    ld b, a
    rr e
    sbc a, a
    ld c, a
    rr e
    sbc a, a
    ld d, a
    rr e
    sbc a, a
    ld e, a
    jr @planes
@mixed:
    ld a, l
    and $F8
    ld l, a
.REPT 8                              ; 8 pixels: each color's bits into the four planes (B, C, D, E)
    ld a, (hl)
    inc l
    rrca
    rl b
    rrca
    rl c
    rrca
    rl d
    rrca
    rl e
.ENDR
@planes:
    push hl
    ld hl, (PlMask)                  ; seen? (the bit into carry)
    srl h
    rr l
    ld (PlMask), hl
    jr c, +
    ld bc, $FF00                     ; not seen: black (color 1 of every tile set)
    ld d, c
    ld e, c
+   ld hl, (PlAddr)
    di
    ld a, l
    out ($BF), a
    ld a, h
    out ($BF), a
    nop
    nop
    nop
    nop
    ld a, b
    out ($BE), a
    nop
    nop
    nop
    nop
    ld a, c
    out ($BE), a
    nop
    nop
    nop
    nop
    ld a, d
    out ($BE), a
    nop
    nop
    nop
    nop
    ld a, e
    out ($BE), a
    ei
    ld de, 32                        ; the next tile
    add hl, de
    ld (PlAddr), hl
    pop hl
    ld a, l
    cp 128
    jp c, @tile
    ld a, (PlQn)                     ; the quarter row: every 6 rows
    dec a
    jr nz, +
    ld a, (PlQ)
    inc a
    ld (PlQ), a
    ld a, 6
+   ld (PlQn), a
    ld a, (PlY)
    inc a
    ld (PlY), a
    cp 96
    jp c, @row
    pop ix
    ret

RsInit:                              ; the screen row PlSy: where its 8 screens' runs start (VB_RS); PlSc = 12
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    ld a, (PlSy)
    ld c, a
    inc a
    ld (PlSy), a
    ld a, 12
    ld (PlSc), a
    ld ix, VB_RS
    ld b, 0
-   push bc
    call ScrAddr35
    ld (ix+0), l
    ld (ix+1), h
    ld (ix+2), 0
    ld de, 5
    add ix, de
    pop bc
    inc b
    bit 3, b
    jr z, -
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

RsRow:                               ; the row's 128 metatiles -> VB_IDS: 16 from each screen, on from VB_RS
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    ld ix, VB_RS
    ld de, VB_IDS
    ld a, 8
-   push af
    call RsTake
    ld bc, 5
    add ix, bc
    pop af
    dec a
    jr nz, -
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

RsTake:                              ; the screen at IX (VB_RS): its next 16 cells -> (DE), DE on; slot 1 = the
    ld l, (ix+0)                     ; screens' bank (a row never reaches a screen's end: 192 cells)
    ld h, (ix+1)
    ld b, (ix+2)                     ; B = left of the run
    ld c, 16                         ; C = cells still wanted
    ld a, (ix+4)
    or a
    jr nz, @lit
    ld a, (ix+3)
@rep:                                ; a repeat of A
    inc b
    dec b
    jr z, @new
-   ld (de), a
    inc de
    dec c
    jr z, @endrep
    djnz -
    jr @new
@lit:                                ; a literal: the cells at HL
    ld a, b
    or a
    jr z, @new
    cp c
    jr c, @litall
    sub c                            ; the cells wanted; the run goes on
    ld (ix+2), a
    ld b, 0
    ldir
    ld (ix+0), l
    ld (ix+1), h
    ret
@litall:                             ; all of the run, then the next
    ld a, c
    sub b
    ld c, b
    ld b, 0
    ldir
    ld c, a
@new:
    ld a, (hl)                       ; the next run
    inc hl
    bit 7, a
    jr nz, +
    ld b, a
    ld a, (hl)
    inc hl
    ld (ix+4), 0
    jr @rep
+   and $7F
    ld b, a
    ld (ix+4), 1
    jr @lit
@endrep:
    ld (ix+3), a
    dec b
    ld (ix+0), l
    ld (ix+1), h
    ld (ix+2), b
    ret

PlRow:                               ; VB_IDS (the row's metatiles) -> their main colors, in VB_IDS and MapLay; where
    ld hl, VB_IDS                    ; the columns alternate, MapLay smoothed
    ld bc, MapLay
    ld d, VB_MAINS >> 8
-
.REPT 8
    ld e, (hl)
    ld a, (de)
    ld (hl), a
    ld (bc), a
    inc hl
    inc c
.ENDR
    bit 7, c
    jr z, -
    ld hl, (VB_IDS + 126)            ; round at 128: the last two before, the first two after
    ld (VB_PAD), hl
    ld hl, (VB_IDS)
    ld (VB_IDS + 128), hl
    ld hl, VB_IDS                    ; HL -> M(x)
    ld a, (VB_IDS - 1)
    ld c, a                          ; C = M(x - 1)
    ld b, 128
@x:
    ld a, (hl)
    cp c
    jr nz, @chg
@next:
    inc hl
    djnz @x
    ret
@chg:                                ; M(x) <> M(x - 1): smoothed when M(x + 1) = M(x - 1) and M(x - 2) or M(x + 2) =
    ld e, a                          ; M(x); E = M(x), D = M(x - 1)
    ld d, c
    ld c, a
    inc hl
    ld a, (hl)
    dec hl
    cp d
    jr nz, @next
    ld a, e
    dec hl
    dec hl
    cp (hl)
    inc hl
    inc hl
    jr z, @smooth
    inc hl
    inc hl
    cp (hl)
    dec hl
    dec hl
    jr nz, @next
@smooth:
    push hl
    push bc
    ld a, d                          ; the pair (left, this)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, e
    ld de, $10000 - VB_IDS
    add hl, de
    ld c, l                          ; C = x
    push bc
    call PairColor
    pop bc
    ld l, c
    ld h, MapLay >> 8
    ld (hl), a
    pop bc
    pop hl
    jr @next

PairColor:                           ; A = a pair of main colors (left x 16 + this), C = x -> A = the smoothed
    ld (VBlk + 2), a                 ; color: the first time from the two metatiles' sums (VB_PAIRK / PAIRV)
    ld l, a
    ld h, 0
    ld de, VB_PAIRK
    call VBitAddr
    and (hl)
    jp nz, PairGet
    ld a, (PlY)                      ; the two metatiles again: x - 1 and x
    ld (MrY), a
    ld a, c
    dec a
    and $7F
    ld (MrX), a
    ld a, 2
    ld (MrN), a
    ld hl, VBlk
    ld (MrDst), hl
    ld a, FAR_MT_ROW
    call Stub_Far
    ld a, (VBlk)
    call MtSums
    ld hl, VB_SSUM + 6
    ld de, VB_SSUM + 9
    ld bc, 3
    ldir
    ld a, (VBlk + 1)
    call MtSums
    ld hl, VB_SSUM + 6               ; VB_SSUM + 0-5: 2 x (left + this), three words
    ld de, VB_SSUM
    ld b, 3
-   push bc
    ld a, (hl)
    push hl
    inc hl
    inc hl
    inc hl
    add a, (hl)
    pop hl
    inc hl
    ld c, a
    ld a, 0
    adc a, 0
    ld b, a
    sla c
    rl b
    ex de, hl
    ld (hl), c
    inc hl
    ld (hl), b
    inc hl
    ex de, hl
    pop bc
    djnz -
    ld hl, $FFFF                     ; the nearest of the tile set's 16 colors (the first)
    ld (VB_SSUM + 12), hl
    ld b, 0
@k:
    push bc
    ld a, b
    ld (VB_SSUM + 14), a
    add a, OutPal & $FF
    ld l, a
    ld h, OutPal >> 8
    ld c, (hl)
    ld hl, 0
    ld de, (VB_SSUM)
    ld a, c
    and 3
    call AbsAdd
    ld de, (VB_SSUM + 2)
    ld a, c
    rrca
    rrca
    and 3
    call AbsAdd
    ld de, (VB_SSUM + 4)
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and 3
    call AbsAdd
    ld de, (VB_SSUM + 12)
    or a
    sbc hl, de
    jr nc, +
    add hl, de
    ld (VB_SSUM + 12), hl
    ld a, (VB_SSUM + 14)
    ld (VB_SSUM + 15), a
+   pop bc
    inc b
    bit 4, b
    jr z, @k
    ld a, (VBlk + 2)                 ; keep it
    ld l, a
    ld h, 0
    ld de, VB_PAIRK
    call VBitAddr
    or (hl)
    ld (hl), a
    ld a, (VBlk + 2)
    call PairAddr
    ld a, (VB_SSUM + 15)
    jr c, +
    rlca
    rlca
    rlca
    rlca
    or (hl)
    ld (hl), a
    jr PairGet
+   or (hl)
    ld (hl), a
PairGet:                             ; (VBlk + 2) = a pair -> A = its color
    ld a, (VBlk + 2)
    call PairAddr
    ld a, (hl)
    jr c, +
    rrca
    rrca
    rrca
    rrca
+   and $0F
    ret

PairAddr:                            ; A = a pair -> HL = its byte in VB_PAIRV, carry = the low nibble (odd)
    ld l, a
    srl l
    push af
    ld a, l
    add a, VB_PAIRV & $FF
    ld l, a
    ld a, VB_PAIRV >> 8
    adc a, 0
    ld h, a
    pop af
    rrca
    ret

MtSums:                              ; A = a metatile -> VB_SSUM + 6-8: its red, green, blue sums / 4 (of its
    ld de, VB_SDESC                  ; quarters' two most common indices, counted)
    call MtDescA
    ld hl, VB_SSUM
    ld b, 6
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld hl, VB_SDESC
    ld b, 4
@q:
    push bc
    ld c, (hl)
    inc hl
    ld a, (hl)
    inc hl
    push hl
    bit 3, a
    jr z, @tile
    ld a, (VSpr)
    ld c, 64
    call SumAdd
    jr @on
@tile:
    and 1
    ld b, a                          ; BC = the ROM tile: its two indices -> VB_SST
    ld h, b
    ld l, c
    add hl, hl
    add hl, bc
    ld bc, VS_OWST
    add hl, bc
    ld de, VB_SST
    ld bc, 3
    call SramCopy
    ld a, (VB_SST)
    and $0F
    ld hl, VB_SST + 1
    ld c, (hl)
    call SumAdd
    ld a, (VB_SST)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld hl, VB_SST + 2
    ld c, (hl)
    call SumAdd
@on:
    pop hl
    pop bc
    djnz @q
    ld hl, VB_SSUM                   ; / 4
    ld de, VB_SSUM + 6
    ld b, 3
-   ld c, (hl)
    inc hl
    ld a, (hl)
    inc hl
    srl a
    rr c
    srl a
    rr c
    ld a, c
    ld (de), a
    inc de
    djnz -
    ret

SumAdd:                              ; A = a color's number, C = a count: VB_SSUM's three words += C x its channels
    add a, OutPal & $FF
    ld l, a
    ld h, OutPal >> 8
    ld b, (hl)                       ; B = the color (--BBGGRR)
    ld hl, VB_SSUM
    ld e, 3
--  ld a, b
    and 3
    jr z, +
    ld d, a
---	ld a, (hl)
    add a, c
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, 0
    ld (hl), a
    dec hl
    dec d
    jr nz, ---
+   inc hl
    inc hl
    srl b
    srl b
    dec e
    jr nz, --
    ret

AbsAdd:                              ; HL += |DE - A x 256|; keeps C
    ld b, a
    ld a, d
    sub b
    ld d, a
    jr nc, +
    ld a, e
    cpl
    ld e, a
    ld a, d
    cpl
    ld d, a
    inc de
+   add hl, de
    ret
.ENDS

.SECTION "mirror_tab" ALIGN 256 FREE
MirrorTab:                           ; each nibble the other way round (a page: Straight)
.REPT 256 INDEX N
    .DB ((N & 1) << 3) | ((N & 2) << 1) | ((N & 4) >> 1) | ((N & 8) >> 3) | ((N & 16) << 3) | ((N & 32) << 1) | ((N & 64) >> 1) | ((N & 128) >> 3)
.ENDR
.ENDS
