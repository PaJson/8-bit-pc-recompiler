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
.DEFINE CopyToVramAnimated    $3A68   ; LABEL_3A68: HL = source, DE = VRAM, B rows of C bytes, one frame per row
.DEFINE CopyFromVram          $3AA6   ; LABEL_3AA6: DE = VRAM, HL = RAM buffer, B rows of C bytes
.DEFINE Ctrl_1_pressed        $C205
.DEFINE CurrentBattle_EXPReward $C2D0
.DEFINE BattleMeseta          $C2DD   ; meseta of the battle (and of treasure chests)
.DEFINE DungeonEncounterRate  $C2E3   ; x / 256 per step
.DEFINE VehicleType           $C30E

; --- our settings, inside the save block ($C300-$C6FF is copied to / from the save slot) ----------
; $C4EA-$C4EF are never used by the game (RESEARCH.md: no reference in the ROM, no write in the
; 56 test scenarios). Cleared by New Game (LABEL_5E8 clears $C300-$C6FF). 0 = original everywhere.
; The multipliers (EXPERIENCE, MESETA, DAMAGE OUT / IN) all store 0-4 = X1, X2, X4, X8, X0.
.DEFINE OptByte0 $C4EA   ; bits 0-2 EXPERIENCE, 3-5 MESETA, 6-7 BATTLES (NORMAL / DOUBLE / NONE / HALF)
.DEFINE OptByte1 $C4EB   ; bits 0-2 DAMAGE OUT, 3-5 DAMAGE IN, 6 FREE SHOPS, bit 7 free
                         ; $C4EC-$C4EF: free for the next stages
.DEFINE MULT_X0  4       ; the stored value of X0

; --- work RAM (RESEARCH.md "Work RAM") ------------------------------------------------------------
; $DE96-$DFFB is never used by the game: ours.
.DEFINE MenuBuf  $DE96   ; what the player menu covers: 6 x 15 tiles = 180 bytes ($DE96-$DF49)
.DEFINE MENU_ROWS 13     ; 6 entries (15 with a seventh one)
.DEFINE OptSel   $DF4A   ; the row of the OPTIONS cursor
.DEFINE OptBlink $DF4B   ; its blink counter
.DEFINE RowBuf   $DF4C   ; one OPTIONS window row being built (42 bytes, $DF4C-$DF75)
                         ; $DF76-$DFFB: free
; Borrowed while the OPTIONS window is open: the buffers of the windows the other menu entries open
; (magic $DB74, items $DC04, character choice $DDA8), all closed again by then.
.DEFINE OptBuf   $DB74   ; what the OPTIONS window covers: OPT_ROWS x 42 bytes (13 rows: $DB74-$DD95;
                         ; up to 16 rows end before $DE14)

; the player menu window functions in bank 32 (Stub_Menu -> Far_Menu)
.DEFINE MENU_OPEN    0               ; LABEL_36DD: save the background, draw the window
.DEFINE MENU_REDRAW  1               ; LABEL_36EF: draw it again at once (after an entry's windows)
.DEFINE MENU_CLOSE   2               ; LABEL_36FB: put the background back
.DEFINE MENU_OPTIONS 3               ; the OPTN entry

; --- the OPTIONS window (name table at $3800, VRAM write address $7800 + row * 64 + column * 2) ----
.DEFINE N_OPT     6                       ; options in this stage
.DEFINE OPT_SPACING 2                     ; rows per option: the game's font fills its 8 pixels, so its
                                          ; menus leave a blank row between entries (1 = the mockup)
.DEFINE OPT_ROWS  (N_OPT - 1) * OPT_SPACING + 3
.DEFINE OPT_W     21                      ; tiles: frame, 10 label, 2 gap, 7 value, frame
.DEFINE OPT_VRAM  $7800 + 1 * 64 + 9 * 2  ; row 1, column 9 (the player menu is at columns 1-6)
.DEFINE CURSOR    $F0                     ; the game's menu cursor tile (LABEL_2E62)

; text in the game's font (name table tile numbers, attribute $10)
.ASCIITABLE
MAP " " = $C0
MAP "0" TO "9" = $C1
MAP "A" TO "Z" = $CB
MAP "," = $E5
MAP "." = $E7
MAP "-" = $EA
.ENDA

.BANK 32 SLOT 2
.ORG $0000
.SECTION "id_block" FORCE
    .DB "PHANTASY STAR PLUS", 0
    .DB 1                           ; format
    .DB 2                           ; level = the stage built
.ENDS

; the moved code and data, and the tiles of the player-menu window with OPTN (generated from the
; user's ROM into the build folder): Moved_*, MenuPicture, FRAME_* tile defines
.INCLUDE "moved.inc"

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
.ORGA $1BFB                          ; LABEL_1BEE: ld a,$04 ; ld (Option_total_num),a
.SECTION "hook_menu_count" OVERWRITE
    .DB 5
.ENDS
.ORGA $1C08                          ; ld hl,PlayerMenu_OptionTbl ; call GetPtrAndJump
.SECTION "hook_menu_table" OVERWRITE
    .DW PlayerMenuTable
.ENDS
; the menu window's open / redraw / close (LABEL_36DD / _36EF / _36FB: 11 rows, buffer $D8A4)
.ORGA $36DD
.SECTION "hook_menu_open" OVERWRITE
    ld a, MENU_OPEN
    jp Stub_Menu
.ENDS
.ORGA $36EF
.SECTION "hook_menu_redraw" OVERWRITE
    ld a, MENU_REDRAW
    jp Stub_Menu
.ENDS
.ORGA $36FB
.SECTION "hook_menu_close" OVERWRITE
    ld a, MENU_CLOSE
    jp Stub_Menu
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

; =================================================================================================
; Stubs in the freed room of bank 1 (fixed: they run whatever bank slot 2 holds)
; =================================================================================================
.BANK 1 SLOT 1
.SECTION "stub_load_name_entry" FREE
Stub_LoadNameEntry:
    ld a, ($FFFF)
    push af
    ld a, :Moved_LoadNameEntry
    ld ($FFFF), a
    call Moved_LoadNameEntry
    pop af
    ld ($FFFF), a
    jp FadeInScreen
.ENDS

; the player menu's entries (the game's table at $1C97 has five). At a fixed address: the PC build's
; game.toml lists it ([jump_tables] $4034, 6 entries); the last word is kept for a seventh entry.
.ORGA $4034
.SECTION "player_menu_table" FORCE
PlayerMenuTable:
    .DW PlayerMenu_Stats, PlayerMenu_Magic, PlayerMenu_Item, PlayerMenu_Search, PlayerMenu_Save
    .DW Stub_Options
    .DW $FFFF
.ENDS

; The player menu window (now 6 x 13 tiles) and the OPTIONS window: A = MENU_* -> Far_Menu in bank 32
.SECTION "stub_menu" FREE
Stub_Options:
    ld a, MENU_OPTIONS
Stub_Menu:
    ld c, a
    ld a, ($FFFF)
    push af
    ld a, :Far_Menu
    ld ($FFFF), a
    ld a, c
    call Far_Menu
    pop af
    ld ($FFFF), a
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

; EXPERIENCE and MESETA x1 / 2 / 4 / 8 (65535 at most, as the game's own 16-bit values) or x0. HL =
; the reward the battle setup computed; it continues with pop hl, so A and the flags are free.
; Meseta 0 is a battle without a chest (unless the enemy drops an item), as in the original.
.SECTION "stub_rewards" FREE
Stub_StoreMeseta:
    ld a, (OptByte0)
    rrca
    rrca
    rrca
    call ScaleHL
    ld (BattleMeseta), hl
    ret

Stub_StoreExp:
    ld a, (OptByte0)
    call ScaleHL
    ld (CurrentBattle_EXPReward), hl
    ret

ScaleHL:                             ; HL scaled by the multiplier in A bits 0-2; changes A, F
    and $07
    ret z                            ; X1
    cp MULT_X0
    jr z, ++
    ret nc                           ; (not stored by the menu: as the original)
-   add hl, hl
    jr c, +
    dec a
    jr nz, -
    ret
+   ld hl, $FFFF
    ret
++  ld hl, 0
    ret
.ENDS

; BATTLES: NORMAL = the original chance, DOUBLE = chance x 2 (255 at most), NONE = 0 (the random
; byte is never below it), HALF = (chance + 1) / 2; as the PC option at 200 / 0 / 50 %, rounded the
; same way. The map scales before the vehicle quarter, as the PC build scales the table.
.SECTION "stub_battles" FREE
Stub_MapRate:                        ; for ld b,(hl) ; ld a,(VehicleType)
    ld a, (hl)
    call ScaleRate
    ld b, a
    ld a, (VehicleType)
    ret

Stub_DungeonRate:                    ; for ld a,($C2E3) ; ld b,a
    ld a, (DungeonEncounterRate)
    call ScaleRate
    ld b, a
    ret

ScaleRate:                           ; A = chance -> A scaled by BATTLES; changes F only
    push bc
    ld b, a
    ld a, (OptByte0)
    rlca
    rlca
    and $03                          ; bits 6-7
    jr z, @normal
    dec a
    jr z, @double
    dec a
    jr z, @none
    ld a, b                          ; HALF: (chance + 1) / 2, 255 -> 128
    add a, 1
    rra
    pop bc
    ret
@double:
    ld a, b
    add a, a
    jr nc, +
    ld a, $FF
+   pop bc
    ret
@none:
    xor a
    pop bc
    ret
@normal:
    ld a, b
    pop bc
    ret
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
; Bank 32: the menu windows and the damage arithmetic (called through the stubs, bank 32 in slot 2)
; =================================================================================================
.BANK 32 SLOT 2

; --- the player menu window, A = MENU_* (from Stub_Menu, bank 32 in slot 2) -----------------------
.SECTION "far_menu" FREE
Far_Menu:
    cp MENU_OPTIONS
    jp z, OptionsMenu
    ld de, $7842                     ; the window: row 1, column 1, 6 x MENU_ROWS tiles
    ld bc, MENU_ROWS << 8 | $0C
    cp MENU_CLOSE
    jr z, @close
    cp MENU_REDRAW
    jr z, @redraw
    ld hl, MenuBuf                   ; open: one row per frame, as the game's windows
    call CopyFromVram
    ld hl, MenuPicture
    call CopyToVramAnimated
    ret
@redraw:
    ld hl, MenuPicture
    jp CopyToVramNow
@close:
    ld hl, MenuBuf
    call CopyToVramAnimated
    ret

; (CopyToVramAnimated starts with push bc: a `ld bc,n ; jp` to it would look to the PC recompiler like
; a jump with the continuation n pushed, so our code calls it.)
CopyToVramNow:                       ; HL = source, DE = VRAM write address, B rows of C bytes
    di
-   push bc
    rst $08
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
    ret
.ENDS

; DAMAGE OUT / IN, for add a,(ix+1) with A = 256 - damage and IX = the target's record: the party
; $C400-$C43F (DAMAGE IN), the enemies $C440-$C4BF (DAMAGE OUT). As the PC option: X2 / X4 / X8 =
; damage x N, 255 at most; X0 leaves the HP as it is (A = HP, carry set: the game stores it). Then
; the game's own `jr c` / 0 HP handling follows.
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
    ld a, b                          ; the party: DAMAGE IN
    rrca
    rrca
    rrca
@have:
    and $07
    jr z, @plain                     ; X1
    cp MULT_X0
    jr z, @none
    jr nc, @plain                    ; (not stored by the menu: as the original)
    ld b, a                          ; B = doublings
    ld a, c
    neg                              ; A = damage (1-255)
-   add a, a
    jr c, +
    djnz -
    jr @apply
+   ld a, $FF                        ; 255 at most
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
.ENDS


; one option: label (10 characters), settings byte, shift, mask, number of values, value texts
; (7 characters each, by stored value)
.MACRO OPTION ARGS label, byte, shift, mask, count, values
    .DW label
    .DW byte
    .DB shift, mask, count, 0
    .DW values
.ENDM
.DEFINE OPT_SIZE 10

.SECTION "options_data" FREE
OptionTable:
    OPTION TxtExp,     OptByte0, 0, $07, 5, ValMult
    OPTION TxtMeseta,  OptByte0, 3, $07, 5, ValMult
    OPTION TxtShops,   OptByte1, 6, $01, 2, ValNoYes
    OPTION TxtBattles, OptByte0, 6, $03, 4, ValBattles
    OPTION TxtDmgOut,  OptByte1, 0, $07, 5, ValMult
    OPTION TxtDmgIn,   OptByte1, 3, $07, 5, ValMult

TxtExp:     .ASC "EXPERIENCE"
TxtMeseta:  .ASC "MESETA    "
TxtShops:   .ASC "FREE SHOPS"
TxtBattles: .ASC "BATTLES   "
TxtDmgOut:  .ASC "DAMAGE OUT"
TxtDmgIn:   .ASC "DAMAGE IN "

; Right goes up, Left goes down; from the highest value Right wraps round to the lowest
ValMult:    .ASC "     X1", "     X2", "     X4", "     X8", "     X0"
ValNoYes:   .ASC "     NO", "    YES"
ValBattles: .ASC " NORMAL", " DOUBLE", "   NONE", "   HALF"
.ENDS

.SECTION "options_menu" FREE
OptionsMenu:
    ld hl, OptBuf                    ; save what the window covers
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyFromVram
    ld de, OPT_VRAM                  ; draw it one row per frame, as the game's windows open
    ld a, FRAME_TL
    ld b, FRAME_H
    ld c, FRAME_TR
    ld l, FRAME_ATTR_TOP
    call BuildFrameRow
    call DrawRow
    xor a
-   push af
    push de                          ; DE = the next window row in VRAM
    call BuildOptionRow
    pop de
    call DrawRow
    pop af
    inc a
    cp N_OPT
    jr nc, +
.IF OPT_SPACING == 2
    push af                          ; a blank row between two options, as in the game's menus
    call BuildBlankRow
    call DrawRow
    pop af
.ENDIF
    jr -
+
    ld a, FRAME_BL
    ld b, FRAME_B
    ld c, FRAME_BR
    ld l, FRAME_ATTR_BOTTOM
    call BuildFrameRow
    call DrawRow
    xor a
    ld (OptSel), a
    ld (OptBlink), a

@loop:
    ld a, $08
    call WaitForVInt
    call DrawCursor
    ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: close
    jr nz, @close
    ld c, a
    and $03                          ; up / down: another row
    jr z, @value
    ld a, FRAME_L                    ; take the cursor off the old row
    call PutCursorTile
    ld a, (OptSel)
    bit 0, c
    jr z, +
    sub 1
    jr nc, ++
    ld a, N_OPT - 1
    jr ++
+   inc a
    cp N_OPT
    jr c, ++
    xor a
++  ld (OptSel), a
    xor a
    ld (OptBlink), a                 ; the cursor shows at once on the new row
    jr @loop
@value:
    ld a, c
    and $2C                          ; left, right, button 2: change the value
    jr z, @loop
    ld a, (OptSel)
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
    jr @loop

@close:
    ld a, FRAME_L                    ; no cursor in the picture we put back
    call PutCursorTile
    ld hl, OptBuf                    ; put the background back, one row per frame
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyToVramAnimated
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

; RowBuf = option A's row: frame, label, gap, value, frame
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
    ld b, 10
    call PutText
    ld b, 2
-   ld (hl), $C0
    inc hl
    ld (hl), $10
    inc hl
    djnz -
    push hl
    call GetValue
    call ValueText                   ; DE = its text
    pop hl
    ld b, 7
    call PutText
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    pop af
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
    pop bc
    ret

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

; DE = the 7-character text of value A of option IX
ValueText:
    push hl
    ld l, a
    ld h, 0
    ld e, l
    ld d, h
    add hl, hl
    add hl, hl
    add hl, hl
    or a
    sbc hl, de                       ; x 7
    ld e, (ix+8)
    ld d, (ix+9)
    add hl, de
    ex de, hl
    pop hl
    ret

; write the value of the cursor's option (A = value, IX = option) into the window at once
DrawValue:
    call ValueText
    push de
    ld a, (OptSel)
    call RowAddress
    ld de, 13 * 2                    ; the value starts at column 13 of the window
    add hl, de
    ex de, hl                        ; DE = VRAM
    pop hl                           ; HL = text
    di
    rst $08
    ld b, 7
-   ld a, (hl)
    out ($BE), a
    inc hl
    ld a, $10
    nop
    out ($BE), a
    djnz -
    ei
    ret

; HL = VRAM write address of option row A (left frame column)
RowAddress:
.IF OPT_SPACING == 2
    add a, a
.ENDIF
    inc a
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
    ld a, (OptSel)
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
