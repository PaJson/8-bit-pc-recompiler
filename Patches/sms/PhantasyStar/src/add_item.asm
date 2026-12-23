; Phantasy Star Plus: ADD ITEM (OPTIONS, in game only).
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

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

