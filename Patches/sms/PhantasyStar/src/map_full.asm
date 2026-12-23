; Phantasy Star Plus: MAP: the full view.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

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

