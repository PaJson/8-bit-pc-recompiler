; Phantasy Star Plus: the stubs in the fixed banks: TELEPORT's (bank 0), bank 1's, SOUND's shims, MAP's hooks.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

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
; MINI MAP: in the room of LABEL_5FFE's and LABEL_617D's loops (hooks.asm "MINI MAP")
.ORGA $6004                          ; (25 bytes, to $601C)
.SECTION "stub_mini_view" OVERWRITE
Stub_ViewEnd:                        ; for call $6C46 at the end of a picture of the dungeon view: C = its number
    push bc
    call $6C46
    pop bc
    ld a, (OptByte0)
    and MINI_MASK
    ret z
    ld b, c
    ld a, FAR_MINI_VIEW
    jp Stub_Far
.ENDS
.ORGA $6187                          ; (23 bytes, to $619D)
.SECTION "stub_mini_scene" OVERWRITE
SceneStart:                          ; a battle is set up, a person appears; keeps E
    ld a, FAR_MINI_SCENE
    call Stub_Far
    ld hl, $FFFF                     ; (the game has bank 3 there from here on)
    ld (hl), $03
    ret
Call36:                              ; from PlanetDispatch (bank 35): on to bank 36 (C = the FAR_* id); Stub_Far puts the bank back
    ld a, :MiniDispatch
    ld ($FFFF), a
    ld a, c
    jp MiniDispatch
.ENDS
.SECTION "stub_sram_copy1" FREE
SramCopy1:                           ; BC bytes from HL to DE with the second page in slot 2
    ld a, $0C
    jp SramCopy + 2
.ENDS

