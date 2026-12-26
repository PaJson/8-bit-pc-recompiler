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
.DEFINE OptByte0 $C4EA   ; bit 0 GAME (NORMAL / PLUS), bit 1 SET DEFAULTS' row (never set), 2 MAP REVEAL, 3-4 MINI MAP
                         ; (OFF / NORTH / AHEAD), 5 free, 6-7 BATTLES (NORMAL / DOUBLE / NONE / HALF)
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
.DEFINE MINI_MASK $18    ; OptByte0: MINI MAP (src/mini_map.asm); 0 = OFF ...
.DEFINE MINI_NORTH $08   ; ... NORTH (else AHEAD)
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
.DEFINE MiniOn   $DFF1   ; MINI MAP (in a dungeon, where TitleBuf is not in use): 1 = it is in the view, its tiles and
                         ; colors are loaded, MsgBuf holds it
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
                                     ; (88-94: the full view, src/map.asm)
.DEFINE FAR_MINI_FIRST   95          ; from here up: bank 36 (through Call36; but the last three)
.DEFINE FAR_MINI_SCENE   95          ; MINI MAP: a battle is set up, a person appears: away, and the game's clearing (keeps E)
.DEFINE FAR_MINI_VIEW    96          ; ... a picture of the dungeon view is ready (B = its number)
.DEFINE FAR_MINI_HIDE    97          ; ... a window opens: away (keeps BC, DE, HL)
.DEFINE FAR_MINI_SHOW    98          ; ... the idle loop: back
.DEFINE FAR_MINI_SEEN    99          ; ... (bank 34) MapSeen = what MAP shows of the party's floor (carry = done)
.DEFINE FAR_MINI_CELL    100         ; ... (bank 34) CellTile: E = the cell
.DEFINE FAR_LOWER_TAIL   101         ; LETTERS = SMALL: the tiles $0EC-$0FF again (bank 33)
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
.DEFINE MsgBuf           $DA18       ; what the message box covers: 6 x 54 = 324 bytes ($DA18-$DB5B); MINI MAP's while no
                                     ; window is open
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
.INCLUDE "version.inc"                    ; PATCH_VERSION_6: the patch's number (app_info.toml), 6 characters

.DEFINE OPT_GAME  0                       ; GAME: only on the start screen's first page
.DEFINE OPT_ADDITEM 18                    ; ADD ITEM: the CHEATS page's last row, in game only
.DEFINE OPT_SONG  21                      ; SOUND TEST (start screen only): button 2 plays the song / effect, or stops
.DEFINE OPT_EFFECT 22
.DEFINE OPT_STOP  23
.DEFINE OPT_SOUND2 24                     ; SOUND again (the same setting), hidden without FM
.IFDEF HAS_FONT
.DEFINE OPT_FONT  25                      ; FONT's number in OptionTable (OTHER page)
.DEFINE OPT_LETTERS 26                    ; LETTERS: the row is there only with FONT = PRISTINE
.DEFINE N_OPT     30                      ; options (the table PageStart says which page has which)
.ELSE
.DEFINE N_OPT     28
.ENDIF
.DEFINE OPT_SOUND N_OPT - 3               ; SOUND: the row before SET DEFAULTS, hidden without FM
.DEFINE OPT_DEFAULTS N_OPT - 2            ; SET DEFAULTS: the last row of the OTHER page the cursor goes to
.DEFINE OPT_VERSION N_OPT - 1             ; VERSION: the patch's number, a line to read (OptSkip)

.DEFINE MINI_TILE0  $EC                   ; MINI MAP's symbols: tiles $0EC-$0FF, behind the game's font
.DEFINE MiniView    $D06C                 ; ... its box in the view's picture: $D000 + row 1 * 64 + column 22 * 2 (a door's
                                          ; picture, also while it opens, ends at column 21) ...
.DEFINE MINI_CORNER FRAME_ATTR_TOP << 8 | FRAME_TL   ; ... and the box's first cell, which no picture has there

; ---- the parts (src/), in this order: they are one source ----
.INCLUDE "src/hooks.asm"
.INCLUDE "src/stubs.asm"
.INCLUDE "src/menus.asm"
.INCLUDE "src/teleport.asm"
.INCLUDE "src/add_item.asm"
.INCLUDE "src/pause.asm"
.INCLUDE "src/words.asm"
.INCLUDE "src/items.asm"
.INCLUDE "src/title.asm"
.INCLUDE "src/text_sound.asm"
.INCLUDE "src/map.asm"
.INCLUDE "src/map_views.asm"
.INCLUDE "src/map_full.asm"
.INCLUDE "src/map_planets.asm"
.INCLUDE "src/mini_map.asm"
