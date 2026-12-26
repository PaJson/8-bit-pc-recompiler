; Phantasy Star Plus: MINI MAP: a small map in the corner of the dungeon view (bank 36).
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; =================================================================================================
; MINI MAP (TRAVEL page: OFF, NORTH, AHEAD): the 7 x 7 cells around the party in a window's frame, columns 22-30 and
; rows 1-9 of the view, in MAP's symbols and the cave's colors: what MAP shows of the floor (the cells seen, all of them with MAP
; REVEAL = ALL). NORTH: north is up and the mark points the way the party looks. AHEAD: the way it looks is up.
;
; The game puts every picture of the view together at $D000 and a frame interrupt copies that to the screen. The map is
; laid into it when a picture is ready (Mini_View), so it stays while the party walks: made new at rest, as it was during a
; step. Everything that opens a window or draws an enemy or a person takes it away first (Mini_Hide: FAR_MENU_ENTER,
; FAR_MSG_OPEN, SceneStart); the dungeon's idle loop (MiniIdle in bank 32) puts it back once the view is bare. So while it
; is there it has for itself: MsgBuf (its cells and what they cover), the tiles $0EC-$0FF (the small letters' with LETTERS =
; SMALL) and the sprite palette's colors 8-13 (an enemy, a person and a chest each set theirs).
; =================================================================================================
.DEFINE MINI_FLOORS $3B              ; the floors from here on are the ending's dungeon: no map while the ending walks there
.DEFINE MINI_N      7                ; cells across and down
.DEFINE MINI_W      18               ; the box: (MINI_N + 2) cells of 2 bytes a row ...
.DEFINE MINI_H      9                ; ... and as many rows
.DEFINE MiniBox     $DA18            ; the box as shown (MINI_W * MINI_H = 162 bytes: MsgBuf's first half) ...
.DEFINE MiniUnder   $DABA            ; ... and what it covers (the second)
.DEFINE MINI_TILES  20               ; MAP's symbols BLACK to YOU_W, in its order (MT_*), from tile MINI_TILE0
.DEFINE MINI_ATTR   $08              ; (tile $0xx, the sprite palette)
.DEFINE MINI_LIT    $3F              ; $C232, the text's white, when the screen is not faded out

.BANK 36 SLOT 2
.SECTION "mini_map" FREE
MiniDispatch:                        ; A = FAR_MINI_FIRST and up (Call36)
    cp FAR_MINI_VIEW
    jr z, Mini_View
    cp FAR_MINI_SHOW
    jr z, Mini_Show
    push bc                          ; FAR_MINI_HIDE, FAR_MINI_SCENE: BC, DE, HL are kept
    push de
    push hl
    push af
    call Mini_Hide
    pop af
    cp FAR_MINI_SCENE
    jr nz, +
    ld hl, $C800                     ; SceneStart: the two areas the game clears there
    ld de, $C801
    ld bc, $00FF
    ld (hl), $00
    ldir
    ld hl, $C440
    ld de, $C441
    ld bc, $007F
    ld (hl), $00
    ldir
+   pop hl
    pop de
    pop bc
    ret

Mini_View:                           ; a picture is ready at $D000: B = its number, 0 and 6 = the view at rest
    ld a, (PauseMenu)                ; (a floor's ZOOM in MAP draws the view again, under the Pause menu)
    dec a
    ret z
    ld a, b
    or a
    jr z, @rest
    cp 6
    jr z, @rest
    ld a, (MiniOn)                   ; a step's picture: the map as it was
    or a
    ret z
    jr MiniLay
@rest:
    ld a, ($C304)                    ; falling: the screen scrolls and the frame's tiles are blank meanwhile
    or a
    jr nz, Mini_Hide
    call MiniBuild
    jr nc, Mini_Hide
    ld a, (MiniOn)
    or a
    jr z, MiniAppear
    ld de, $C258                     ; (stairs can lead to a floor of other colors: they fade in with it)
    call MiniColorsTo
    jr MiniPut

Mini_Show:                           ; from the idle loop: the view is bare
    call MiniBuild
    ret nc
MiniAppear:                          ; its colors and tiles, then the map itself
    ld de, $C258
    call MiniColorsTo
    call MiniLoadTiles
    ld a, 1
    ld (MiniOn), a
    call MiniPut
    ld a, ($C232)                    ; faded out (a dungeon entered, the end of a scene): it comes with the view
    cp MINI_LIT
    ret nz
    ld de, $C238
    call MiniColorsTo
MiniRefresh:                         ; the frame interrupt that copies the colors and $D000 to the screen
    ld a, $10
    jp WaitForVInt

MiniColorsTo:                        ; the cave's colors for the map (MINI_COLORS of them) to DE
    push de
    ld a, ($C30D)
    ld e, a
    ld d, 0
    ld hl, MiniSet
    add hl, de
    ld e, (hl)
    ld hl, MiniColors
    add hl, de
    pop de
    ld bc, MINI_COLORS
    ldir
    ret

MiniPut:                             ; the map into the view; what it covers is kept
    ld hl, MiniView
    ld de, MiniUnder
    ld a, MINI_H
-   ld bc, MINI_W
    ldir
    ld c, 64 - MINI_W                ; (B = 0)
    add hl, bc
    dec a
    jr nz, -
MiniLay:
    ld hl, MiniBox
MiniRows:                            ; the box at HL into the view
    ld de, MiniView
    ld a, MINI_H
-   ld bc, MINI_W
    ldir
    ex de, hl
    ld c, 64 - MINI_W
    add hl, bc
    ex de, hl
    dec a
    jr nz, -
    ret

Mini_Hide:                           ; away with it, if it is there
    ld a, (MiniOn)
    or a
    ret z
    xor a
    ld (MiniOn), a
    ld hl, (MiniView)                ; (a new picture at $D000, of the view or of a scene, has no map in it)
    ld de, MINI_CORNER
    or a
    sbc hl, de
    jr nz, +
    ld hl, MiniUnder
    call MiniRows
    call MiniRefresh
+
.IFDEF HAS_FONT
    ld a, (OptByte4)                 ; LETTERS = SMALL: the small letters back into its tiles
    and $03
    cp 3
    ret nz
    ld a, FAR_LOWER_TAIL
    jp Stub_Far
.ELSE
    ret
.ENDIF

MiniLoadTiles:                       ; the symbols into the tiles MINI_TILE0 and up
    ld hl, MiniTiles
    ld de, $4000 + MINI_TILE0 * 32
    ld b, MINI_TILES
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
    ret

; MiniBox = the map as it is now. Carry = done; no carry: there is none here (a dark floor, the ending, a cartridge with
; 8 KB, a pit under the party)
MiniBuild:
    ld a, ($C315)
    or a
    ret z
    ld a, ($C30D)
    cp MINI_FLOORS
    jr c, +
    ld a, (GameMode)                 ; the ending is a scene (mode $0D); by TELEPORT the party walks there as anywhere
    cp $0B
    jr z, +
    or a
    ret
+   ld a, FAR_MINI_SEEN              ; MapSeen = the floor's cells to show
    call Stub_Far
    ret nc
    ld a, ($C30C)
    ld c, a
    call MiniTile
    cp MINI_TILE0 + MT_PIT
    ret z
    ld hl, MiniFrame
    ld de, MiniBox
    ld bc, MINI_W * MINI_H
    ldir
    call MiniUp
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, MiniTurn
    add hl, de
    ld a, ($C30C)
    and $0F
    add a, (hl)
    ld d, a                          ; D, E = the first cell's x and y
    inc hl
    ld a, ($C30C)
    rrca
    rrca
    rrca
    rrca
    and $0F
    add a, (hl)
    ld e, a
    inc hl
    ld b, (hl)                       ; B, C = the step to the next cell; the step to the next row is -C, B
    inc hl
    ld c, (hl)
    ld hl, MiniBox + MINI_W + 2
    ld a, MINI_N
@row:
    push af
    push de
    ld a, MINI_N
@cell:
    push af
    push bc
    push hl
    call MiniCell
    pop hl
    pop bc
    ld (hl), a
    inc hl
    inc hl
    ld a, d
    add a, b
    ld d, a
    ld a, e
    add a, c
    ld e, a
    pop af
    dec a
    jr nz, @cell
    ld de, MINI_W - 2 * MINI_N
    add hl, de
    pop de
    ld a, d
    sub c
    ld d, a
    ld a, e
    add a, b
    ld e, a
    pop af
    dec a
    jr nz, @row
    call MiniUp                      ; the party's mark in the middle, turned as the map is
    ld b, a
    ld a, ($C30A)
    sub b
    and 3
    add a, MINI_TILE0 + MT_YOU_N
    ld (MiniBox + (MINI_N + 1) / 2 * (MINI_W + 2)), a
    scf
    ret

MiniUp:                              ; A = the direction that is up on the map (0 north, 1 east, 2 south, 3 west)
    ld a, (OptByte0)
    and MINI_MASK
    cp MINI_NORTH
    jr z, +
    ld a, ($C30A)
    and 3
    ret
+   xor a
    ret

MiniCell:                            ; D = x, E = y -> A = its tile; keeps DE
    ld a, d
    or e
    and $F0
    ld a, MINI_TILE0 + MT_BLACK      ; off the floor
    ret nz
    ld a, e
    rlca
    rlca
    rlca
    rlca
    or d
    ld c, a
MiniTile:                            ; C = the cell -> A = its tile (as CellTile in bank 34); keeps DE
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    add a, <MapSeen                  ; (its 32 bytes are in one page)
    ld l, a
    ld h, >MapSeen
    ld a, c
    and 7
    ld b, a
    inc b
    ld a, (hl)
-   rrca
    djnz -                           ; carry = the cell is to be shown
    ld a, MINI_TILE0 + MT_BLACK
    ret nc
    ld h, $CB
    ld l, c
    ld a, (hl)
    and $0F
    push de
    cp 8                             ; a chest, an event or a pit: MAP's own code knows which
    jr z, +
    ld e, a
    ld d, 0
    ld hl, MiniTypes
    add hl, de
    ld a, (hl)
    pop de
    ret
+   ld e, c
    ld a, FAR_MINI_CELL
    call Stub_Far
    add a, MINI_TILE0
    pop de
    ret

MiniTurn:    .DB -3, -3, 1, 0        ; north up: the first cell from the party (x, y), the step to the next cell (x, y)
             .DB 3, -3, 0, 1         ; east up
             .DB 3, 3, -1, 0         ; south up
             .DB -3, 3, 0, -1        ; west up
MiniTypes:   CELL_TYPES MINI_TILE0   ; the tile of a cell's value
MiniFrame:   .DB FRAME_TL, FRAME_ATTR_TOP          ; the box without its cells
             .REPT MINI_N
             .DB FRAME_H, FRAME_ATTR_TOP
             .ENDR
             .DB FRAME_TR, FRAME_ATTR_TOP | 2
             .REPT MINI_N
             .DB FRAME_L, FRAME_ATTR_L
             .REPT MINI_N
             .DB MINI_TILE0, MINI_ATTR
             .ENDR
             .DB FRAME_R, FRAME_ATTR_R
             .ENDR
             .DB FRAME_BL, FRAME_ATTR_BOTTOM
             .REPT MINI_N
             .DB FRAME_B, FRAME_ATTR_BOTTOM
             .ENDR
             .DB FRAME_BR, FRAME_ATTR_BOTTOM | 2
.ENDS
