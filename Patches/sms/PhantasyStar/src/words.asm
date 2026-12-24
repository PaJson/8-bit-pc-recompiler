; Phantasy Star Plus: FULL WORDS: the stats window, the words, windows kept in cartridge RAM, the names.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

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
.IFDEF HAS_FONT
    cp FAR_LOWER_TAIL
    jp z, LoadLowerTail
.ENDIF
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
    ld a, FAR_MINI_HIDE
    call Stub_Far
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

