; Phantasy Star Plus: MAP: the town pages at half size, a floor's ZOOM.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; --- a town's page at half size (the areas: view_inc in build/moved.inc) ------------------------------------
; One tile a metatile (tiles $000-$0BF, made from the ROM by ViewBuild in bank 35; the background palette = the
; area's 16 colors); the screen shows 30 x 22 of them on rows 1-22 under the name, over the help line. Each row's
; metatiles come from the ROM's screens (MtRow), their tiles from VS_MAP. ViewSetup also serves the planets (the
; full view, TownHere).
.SECTION "map_view" FREE
AreaAddr:                            ; A = area -> HL = its ViewArea entry (16 bytes); keeps BC, DE
    push de
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, ViewArea
    add hl, de
    pop de
    ret

PartyMT:                             ; D, E = the metatile the party stands on (on its tile set's 128 x 96 map):
    ld hl, ($C301)                   ; the camera + (128, 96)
    ld de, 128
    add hl, de
    ld a, h
    and $07
    ld h, a
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, h                          ; (x / 16 = the high byte after x 16)
    ld a, ($C306)                    ; y: screens of 12 metatiles, 192 lines
    and $07
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a                         ; x 12
    ld b, a
    ld a, ($C305)
    add a, 96
    jr c, +
    cp 192
    jr c, ++
+   sub 192                          ; the next screen (a line of 192 or more)
    ld c, a
    ld a, b
    add a, 12
    ld b, a
    ld a, c
++  rrca
    rrca
    rrca
    rrca
    and $0F
    add a, b
    cp 96
    jr c, +
    sub 96                           ; (round the planet)
+   ld e, a
    ret

ViewSetup:                           ; A = area: ViewA, its tile set, screens and size, the party's metatile in it
    ld (ViewA), a                    ; (ViewPX / PY)
    call AreaAddr
    inc hl
    ld a, (hl)
    ld (ViewSx), a
    inc hl
    ld a, (hl)
    ld (ViewSy), a
    inc hl
    ld a, (hl)
    ld (ViewW), a
    inc hl
    ld a, (hl)
    ld (ViewH), a
    push hl
    ld de, 8
    add hl, de                       ; +12: the tile set
    ld a, (hl)
    ld (ViewTs), a
    pop hl
    ld de, 5
    add hl, de                       ; +9: flags
    ld a, (hl)
    ld (ViewWrap), a
    ld a, $FF
    ld (ViewPX), a
    ld a, (MapPlanetOk)              ; the party's place is known on a map only
    or a
    ret z
    inc hl                           ; +10: the planet
    ld a, (ViewWrap)
    or a
    jr z, @town
    ld a, ($C309)                    ; a planet: the party is on its map (not in a town)
    cp 4
    ret nc
    push hl
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld a, (hl)
    pop hl
    cp (hl)
    ret nz
    jr @pos
@town:
    inc hl
    inc hl                           ; +12: the tile set
    ld a, ($C308)
    cp (hl)
    ret nz
    dec hl
    dec hl
@pos:
    inc hl
    inc hl
    inc hl                           ; +13: the area's first column on the tile set's map
    push hl
    call PartyMT
    pop hl
    ld a, d
    sub (hl)
    ret c
    ld b, a
    ld a, (ViewW)
    dec a
    cp b
    ret c
    inc hl
    ld a, e
    sub (hl)
    ret c
    ld c, a
    ld a, (ViewH)
    dec a
    cp c
    ret c
    ld a, b
    ld (ViewPX), a
    ld a, c
    ld (ViewPY), a
    ret

ViewHome:                            ; ViewOX / OY: the party in the middle (else the area's middle); an area
    ld a, (ViewW)                    ; smaller than the screen in its middle
    ld b, a
    ld a, (ViewPX)
    ld c, a
    ld e, 32
    call HomeAxis
    ld (ViewOX), a
    ld a, (ViewH)
    ld b, a
    ld a, (ViewPX)
    inc a
    jr z, +                          ; (A = 0: not in it)
    ld a, (ViewPY)
    inc a
+   dec a
    ld c, a                          ; ($FF when ViewPX is)
    ld e, 24
    call HomeAxis
    ld (ViewOY), a
    ret

HomeAxis:                            ; B = the size, C = the party ($FF: none), E = the screen's -> A = the first
    ld a, c                          ; metatile on the screen
    inc a
    jr nz, +
    ld a, b
    srl a
    ld c, a                          ; none: the middle
+   dec e                            ; (inside the frame: E - 2, from screen column / row 1)
    dec e
    ld a, b
    sub e
    jr nc, @big
    neg                              ; smaller: in its middle (negative)
    srl a
    inc a
    neg
    ret
@big:
    ld d, a                          ; D = the last first metatile inside
    srl e
    ld a, c
    sub e
    jr nc, +
    xor a
+   cp d
    jr c, +
    ld a, d
+   dec a                            ; (the frame covers screen column / row 0)
    ret

TownHere:                            ; the town the party is in: NZ, A = its page (ViewSetup done for it)
    ld a, ($C308)
    cp 4
    jr c, @none
    ld a, 3
-   push af
    call ViewSetup
    ld a, (ViewPX)
    inc a
    jr nz, @found
    pop af
    inc a
    cp N_AREAS
    jr c, -
@none:
    xor a
    ret
@found:
    pop af
    add a, TOWN_AREA
    ret                              ; (NZ: the page is 64 or more)

TownShown:                           ; A = page (a town) -> NZ if it can be shown: opened on a map, visited
    sub TOWN_AREA
    ld b, a
    ld a, (MapPlanetOk)
    or a
    ret z
    call RevealOn                    ; (ALL: every town)
    ret nz
    ld a, b
    call AreaAddr
    ld de, 11
    add hl, de
    ld a, (hl)                       ; its place (TELEPORT's visited bit)
    ld c, a
    and 7
    ld b, a
    ld a, c
    rrca
    rrca
    rrca
    and $1F
    ld e, a
    ld d, 0
    ld hl, Visited
    add hl, de
    ld a, (hl)
    inc b
    jr +
-   rrca
+   djnz -
    and 1
    ret

ShowTown:                            ; MapPage = a town: the picture in the middle (the party, if it is in it)
    sub TOWN_AREA
    call ViewSetup
    call ViewHome
    jp ViewDraw

ZoomIn:                              ; button 2 on a page: a floor's ZOOM, a planet's or a town's full view
    xor a
    ld (ViewLook), a
    ld a, (MapPage)
    cp TOWN_PAGE0
    jr nc, @town
    cp 3
    jp nc, ZoomFloor
    call ViewSetup
    jp FvEnter
@town:
    sub TOWN_AREA
    call ViewSetup
    jp FvEnter

ViewDraw:                            ; the town ViewA from ViewOX / OY, with its name and the help line
    ld a, 1
    ld (MapDrawn), a
    ld (MapSprMode), a
    xor a
    ld (MapHere), a
    ld a, $D0
    ld ($C900), a
    ld a, (ViewA)                    ; the name in the top frame
    add a, a
    ld e, a
    ld d, 0
    ld hl, ViewName
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call RowTop
    ld de, $7800
    call PutRow
    ld de, MT_BLACK << 8 | MAP_ATTR  ; rows 1-22 black while the tiles change, the frame's sides
    call RowFill
    call RowSides
    ld b, 22
    ld de, $7840
-   push bc
    ld hl, MapRow
    ld bc, 64
    call VramRaw
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    call ViewHelp
    xor a
    ld (VNoTiles), a
    ld a, FAR_VIEW_BUILD             ; the tiles -> $000-, made from the ROM (a moment)
    call Stub_Far
    ld hl, OutPal                    ; their colors -> the background palette (the letters' 1 and 2 stay)
    ld de, $C000
    ld bc, 16
    call VramRaw
ViewRedraw:                          ; rows 1-22 made (VCache), to the screen (NtOut), and the party's mark
    xor a
    ld (VcC0), a
    ld a, 32
    ld (VcN), a
    ld a, 1
-   push af
    call ViewCells
    pop af
    inc a
    cp 23
    jr c, -
    call ViewOut
    jp ViewMark

ViewOut:                             ; VCache -> rows 1-22 of the name table at NtOut (32 x 22 cells): columns 1-30,
    ld a, (NtOut)                    ; the frame's sides on 0 and 31 (the area as before: the frame covers its edge,
    ld d, a                          ; as rows 0 and 23 do)
    ld e, $40
    ld hl, VCache
    ld c, 22
--  di
    rst $08
    ld a, FRAME_L
    out ($BE), a
    inc hl                           ; (column 0's cell)
    ld a, FRAME_ATTR_L
    nop
    nop
    out ($BE), a
    ld b, 30
-   ld a, (hl)
    inc hl
    cp VC_BLACK
    jr z, @black
    out ($BE), a                     ; (26 cycles or more between two writes: safe with the display on)
    xor a
    jr @attr
@black:
    ld a, MT_BLACK
    out ($BE), a
    ld a, MAP_ATTR
    jr @attr
@attr:
    out ($BE), a
    djnz -
    inc hl                           ; (column 31's cell)
    ld a, FRAME_R
    out ($BE), a
    ld a, FRAME_ATTR_R
    nop
    nop
    nop
    out ($BE), a
    ei
    ld a, e                          ; the next row
    add a, 64
    ld e, a
    jr nc, +
    inc d
+   dec c
    jr nz, --
    ret

ViewHelp:                            ; the help line in the bottom frame (row 23)
    call RowBottom
    ld hl, TxtZoomHelp               ; (every town has its full view)
    call FrameText
    ld de, $7800 + 23 * 64
    jp PutRow

ViewCells:                           ; screen row A (1-22), columns VcC0 to VcC0 + VcN - 1: the area's cells there
    ld (ViewS), a                    ; (row ViewOY + A, columns from ViewOX) -> VCache (VC_BLACK: none / not seen)
    call VcAddr
    ld a, (VcN)
    ld b, a
-   ld (hl), VC_BLACK
    inc hl
    djnz -
    ld a, (ViewS)
    ld hl, ViewOY
    add a, (hl)
    ld c, a                          ; C = the metatile row
    ld a, (ViewH)
    ld b, a
    ld a, c
    cp b                             ; (a negative row is 128 or more: outside too)
    ret nc
    ld a, (ViewSy)                   ; MrY = the row on the tile set's map
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, a                         ; (x 12)
    add a, c
    ld (MrY), a
    ld a, (ViewOX)                   ; the screen columns inside the area, of those wanted
    ld e, 0
    bit 7, a
    jr z, +
    neg
    ld e, a                          ; (the area starts right of column 0)
+   ld a, (VcC0)
    cp e
    jr c, +
    ld e, a                          ; E = the first screen column made
+   ld a, (ViewW)
    ld hl, ViewOX
    sub (hl)                         ; the screen column after the area's last ...
    cp 33
    jr c, +
    ld a, 32                         ; ... or the screen's end
+   ld d, a
    ld a, (VcC0)
    ld hl, VcN
    add a, (hl)                      ; the column after the last one wanted
    cp d
    jr c, +
    ld a, d
+   sub e
    ret z
    ret c
    ld b, a                          ; B = the cells
    ld (MrN), a
    ld a, (ViewOX)
    add a, e
    ld c, a                          ; the area's column
    ld a, (ViewSx)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, c
    ld (MrX), a
    ld hl, ViewBuf
    ld (MrDst), hl
    push bc
    push de
    call MtRow
    pop de
    pop bc
    ld a, e
    call VcCol
    ld de, ViewBuf
-   ld a, (de)
    call MtTile
    ld (hl), a
    inc hl
    inc de
    djnz -
    ret
VcAddr:                              ; HL = VCache at row ViewS (1-22), column VcC0 (VcCol: column A); keeps BC, DE
    ld a, (VcC0)
VcCol:
    push de
    ld e, a
    ld a, (ViewS)
    dec a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, 0
    add hl, de
    ld de, VCache
    add hl, de
    pop de
    ret

MtTile:                              ; A = a metatile -> A = its tile (VS_MAP); keeps BC, DE, HL
    push hl
    push bc
    ld l, a
    ld h, VS_MAP >> 8
    ld c, $08
    call SramRd
    ld a, b
    pop bc
    pop hl
    ret

; MtRow (also FAR_MT_ROW): MrN (1-128) metatiles of the map's row MrY (0-95) from column MrX (round at 128) ->
; (MrDst), from the screens' runs in the ROM (VScrBank, VScrTab: ViewBuild), slot 1 with the interrupts off a
; screen at a time
MtRow:
    ld a, (MrY)                      ; the screen row, and the row in it
    ld c, 0
-   cp 12
    jr c, +
    sub 12
    inc c
    jr -
+   ld b, a
    ld a, c
    ld (MrSy), a
    ld a, b
    add a, a
    add a, a
    add a, a
    add a, a
    ld b, a                          ; B = the screen's cells before the row
@seg:
    ld a, (MrN)
    or a
    ret z
    push bc
    ld a, (MrX)                      ; the cells before the first one wanted
    and 15
    add a, b
    ld (MrSkip), a
    ld a, (MrX)                      ; the cells taken from this screen: to its edge, or MrN
    and 15
    neg
    add a, 16
    ld c, a
    ld a, (MrN)
    cp c
    jr c, +
    ld a, c
+   ld (MrTake), a
    ld a, (MrX)
    rrca
    rrca
    rrca
    rrca
    and 7
    ld b, a
    ld a, (MrSy)
    ld c, a
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    call ScrAddr                     ; HL = the screen's runs
    ld de, (MrDst)
    ld a, (MrSkip)
    ld c, a                          ; C = the cells still to skip
@run:
    ld a, (hl)                       ; a run (the screen's end is never reached: 192 cells)
    inc hl
    bit 7, a
    jr nz, @lit
    ld b, a                          ; a repeat of B: skipped whole?
    ld a, c
    sub b
    jr c, +
    ld c, a
    inc hl
    jr @run
+   neg                              ; B - C of it are wanted
    ld b, a
    ld c, 0
    ld a, (hl)
    inc hl
-   ld (de), a
    inc de
    push af
    ld a, (MrTake)
    dec a
    ld (MrTake), a
    jr z, @full
    pop af
    djnz -
    jr @run
@lit:
    and $7F
    ld b, a                          ; a literal run of B: skipped whole?
    ld a, c
    sub b
    jr c, +
    ld c, a
    ld a, l
    add a, b
    ld l, a
    jr nc, @run
    inc h
    jr @run
+   ld a, l                          ; C of it skipped
    add a, c
    ld l, a
    jr nc, +
    inc h
+   ld a, b
    sub c
    ld b, a
    ld c, 0
-   ld a, (hl)
    inc hl
    ld (de), a
    inc de
    ld a, (MrTake)
    dec a
    ld (MrTake), a
    jr z, @done
    djnz -
    jr @run
@full:
    pop af
@done:
    ld a, 1
    ld ($FFFE), a
    pop af
    jp po, +
    ei
+   ld (MrDst), de
    ld a, (MrX)                      ; on to the next screen (round at 128)
    ld b, a
    and 15
    neg
    add a, 16
    ld c, a
    ld a, (MrN)
    cp c
    jr nc, +
    ld c, a
+   ld a, (MrN)
    sub c
    ld (MrN), a
    ld a, b
    add a, c
    and $7F
    ld (MrX), a
    pop bc
    jp @seg

ScrAddr:                             ; B = screen column, C = row (slot 1 = the screens' bank) -> HL = its runs
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, c                         ; (9 a row)
    add a, b
    ld l, a
    ld h, 0
    add hl, hl
    ld de, (VScrTab)
    add hl, de
    ld e, (hl)
    inc hl
    ld a, (hl)
    sub $40                          ; (a slot 2 address -> slot 1)
    ld h, a
    ld l, e
    ret

ViewMark:                            ; the party's mark: a sprite on its metatile, inside the frame only (rows 1-22,
                                     ; columns 1-30)
    xor a
    ld (MapHere), a
    ld a, $D0
    ld ($C900), a
    ld a, (ViewPX)
    cp $FF
    ret z
    ld hl, ViewOX
    sub (hl)                         ; the screen column
    ret z
    cp 31
    ret nc
    add a, a
    add a, a
    add a, a
    inc a                            ; x 8 + 1: the mark's middle on the metatile's
    ld ($C980), a
    ld a, (ViewPY)
    ld hl, ViewOY
    sub (hl)                         ; the screen row
    ret z
    cp 23
    ret nc
    add a, a
    add a, a
    add a, a                         ; x 8 (a sprite shows a line below its y)
    ld (MapSprY), a
    ld ($C900), a
    ld a, MT_MARK
    ld ($C981), a
    ld a, $D0
    ld ($C901), a
    ld a, 1
    ld (MapHere), a
    ld (MapShown), a
    xor a
    ld (MapBlink), a
    ret

ViewScroll:                          ; a floor's ZOOM: an arrow moves the picture a row; held, it goes on after
    ld a, (Ctrl_1_held)              ; VIEW_REPEAT frames
    and $0F
    ret z
    ld c, a
    ld a, (Ctrl_1_pressed)
    and $0F
    jr z, +
    ld a, VIEW_REPEAT                ; pressed: a step now
    ld (ViewRep), a
    jr ++
+   ld a, (ViewRep)                  ; held: a step every frame once the wait is over
    or a
    jr z, ++
    dec a
    ld (ViewRep), a
    ret
++
    jp ZoomScroll

; --- a floor's ZOOM: the cells at 16 x 16 (ZoomTiles at $000-, ZoomQuarters: 2 x 2 tiles a symbol), 16 columns
; (the frame's sides cover the outer half of the first and the last) and ZOOM_ROWS rows from ViewOY on screen rows
; 1-22; up / down move it a row -----------------------------------------------------------------------------------
FloorZoomOk:                         ; NZ = the tiles under a ZOOM can be given back: on a map (the game's
    ld a, (MapPlanetOk)              ; picture) or in a dungeon (its view)
    or a
    ret nz
    ld a, (GameMode)
    cp $0B
    jr nz, +
    or a
    ret
+   xor a
    ret

ZoomFloor:                           ; button 2 on a floor's page
    call FloorZoomOk
    ret z
    call NtHome                      ; the ZOOM into the name table not shown ($2800; its tiles go to $000-, which
    call NtPrep                      ; the page does not use), shown after the next frame interrupt
    ld a, 1
    ld (ViewLook), a
    ld a, (MapPlanetOk)
    or a
    ld hl, MapDrawn
    jr nz, +
    ld hl, MapDunDrawn
+   ld (hl), 1
    ld hl, ZoomTiles
    ld de, $4000
    ld bc, ZOOM_TILES * 32
    call VramRaw
    call NameCell                    ; the first row: 5 above the party's (else the name's cell's)
    rrca
    rrca
    rrca
    rrca
    and $0F
    sub 5
    jr nc, +
    xor a
+   cp 16 - ZOOM_ROWS
    jr c, +
    ld a, 16 - ZOOM_ROWS
+   ld (ViewOY), a
    call RowBottom
    ld hl, TxtLookHelp
    call FrameText
    ld de, (NT2 << 8) + 23 * 64      ; the help line (into $3800 too once it is not shown: the steps draw into
    call PutRow                      ; either table)
    call ZoomRows
    ld a, $78
    ld (NtOut), a
    call NtShow2
    call RowBottom
    ld hl, TxtLookHelp
    call FrameText
    ld de, $7800 + 23 * 64
    jp PutRow

ZoomLeave:                           ; a button in a floor's ZOOM: the ZOOM stays shown (in $2800: copied there if
    ld a, (NtDraw)                   ; $3800 shows it) while the floor's page is drawn into $3800, then the page
    cp NT2
    jr nz, @shown
    call NtPrep
    ld de, $7800
    ld b, 24
-   push bc
    push de
    call NtRowCopy
    pop de
    ld hl, 64
    add hl, de
    ex de, hl
    pop bc
    djnz -
    call NtShow2
@shown:
    ld a, $78
    ld (NtOut), a
    call ShowPage
    jp NtShow1
ZoomRows:                           ; screen rows 1-22: the floor's rows ViewOY on, two screen rows each
    ld b, 0
-   push bc
    ld a, (ViewOY)
    add a, b
    rlca
    rlca
    rlca
    rlca
    and $F0
    ld c, a                          ; C = the row's first cell
    ld a, b
    add a, a
    inc a                            ; its first screen row
    push af
    push bc
    ld e, 0
    call ZoomLine
    pop bc
    pop af
    inc a
    ld e, 2
    call ZoomLine
    pop bc
    inc b
    ld a, b
    cp ZOOM_ROWS
    jr c, -
    ret

ZoomLine:                            ; screen row A: the top (E = 0) or bottom (E = 2) half of 16 cells from C
    ld (ViewS), a
    ld hl, MapRow
    ld b, 16
-   push bc
    push de
    push hl
    ld a, c
    call CellTile                    ; (keeps C)
    ld d, a
    ld a, (MapHere)
    or a
    jr z, +
    ld a, (MapPos)
    cp c
    jr nz, +
    call YouTile
    ld d, a
+   ld a, d
    pop hl
    pop de
    push de
    call ZoomPair
    pop de
    pop bc
    inc c
    djnz -
    call RowSides                    ; (the edge cells: their inner halves, the picture in the frame's middle)
    ld a, (ViewS)
RowToScreen:                         ; MapRow -> screen row A (of the name table at NtOut)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (NtOut)
    ld d, a
    ld e, 0
    add hl, de
    ex de, hl
    ld hl, MapRow
    ld bc, 64
    jp VramRaw

ZoomPair:                            ; symbol A, half E (0 / 2): its two tiles to (HL) (attribute $08: the
    add a, a                         ; sprite palette = MapPalette), HL on by 4
    add a, a
    add a, e
    push hl
    ld e, a
    ld d, 0
    ld hl, ZoomQuarters
    add hl, de
    ld a, (hl)
    inc hl
    ld e, (hl)
    pop hl
    ld (hl), a
    inc hl
    ld (hl), $08
    inc hl
    ld (hl), e
    inc hl
    ld (hl), $08
    inc hl
    ret

ZoomCell:                            ; the blink in a ZOOM: symbol C on the party's cell, when it is on screen
    ld a, (MapPos)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld hl, ViewOY
    sub (hl)
    ret c
    cp ZOOM_ROWS
    ret nc
    add a, a
    inc a                            ; its screen row
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (MapPos)
    and $0F
    add a, a
    add a, a                         ; its column x 2 tiles x 2 bytes
    ld e, a
    ld a, (NtDraw)
    xor $78 - NT2
    ld d, a
    add hl, de                       ; (the name table shown)
    push hl
    ld hl, ViewBuf
    ld a, c
    push af
    ld e, 0
    call ZoomPair
    pop af
    ld e, 2
    call ZoomPair
    pop de
    ld hl, ViewBuf
    ld bc, 4
    ld a, (MapPos)                   ; an edge cell: its inner tile only (the frame's side on the other)
    and $0F
    jr z, +
    cp 15
    jr nz, ++
    ld c, 2
    jr ++
+   ld c, 2
    inc hl
    inc hl
    inc de
    inc de
++  push bc
    push hl
    call VramRaw                     ; (keeps DE)
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop hl
    ld bc, 4
    add hl, bc
    pop bc
    jp VramRaw

ZoomScroll:                          ; C = the arrows held: up / down a row
    ld a, (ViewOY)
    ld b, a
    bit 0, c
    jr z, +
    or a
    ret z
    dec b
+   bit 1, c
    jr z, +
    ld a, b
    cp 16 - ZOOM_ROWS
    ret nc
    inc b
+   ld a, (ViewOY)
    cp b
    ret z
    ld a, b
    ld (ViewOY), a
    call NtPrep                      ; into the name table not shown, shown after the frame interrupt
    call ZoomRows
    ld a, $78
    ld (NtOut), a
    ld a, 1
    ld (NtPend), a
    ret
.ENDS

