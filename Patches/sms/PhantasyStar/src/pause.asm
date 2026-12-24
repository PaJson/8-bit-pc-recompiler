; Phantasy Star Plus: the Pause menu.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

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
+   ld a, (OptByte0)
    and MINI_MASK
    call nz, MiniIdle
    ld a, (Ctrl_1_pressed)
    and $30
    ret

MiniIdle:                            ; MINI MAP: put it into the view when it is not there (a window was open, an enemy)
    ld a, (MiniOn)
    or a
    jr z, +
    ld hl, (MiniView)
    ld de, MINI_CORNER
    or a
    sbc hl, de
    ret z
+   ld a, FAR_MINI_SHOW
    jp Stub_Far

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

