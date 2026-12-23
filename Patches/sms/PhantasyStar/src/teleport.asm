; Phantasy Star Plus: TELEPORT.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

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

