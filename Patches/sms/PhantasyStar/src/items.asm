; Phantasy Star Plus: ITEM SORT.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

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
.ENDS

; visits: the town around the party (each frame on a map: $C308 = the tile set, 4 and up = a town map;
; the party's screen from the camera) and the dungeon it enters ($C30D floor, $C30C cell)
.SECTION "far_seen" FREE
Far_SeenMap:
    xor a
    ld (MiniOn), a                   ; (MINI MAP is in dungeons only)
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
    ld (MiniOn), a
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

