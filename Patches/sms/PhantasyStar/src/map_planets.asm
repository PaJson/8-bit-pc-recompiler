; Phantasy Star Plus: MAP: the pictures at half size (bank 35).
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; --- the pictures at half size, made by the console from your ROM (bank 35, PLANET_BANK) --------------------
; The patch holds none of the game's pictures. ViewBuild (FAR_VIEW_BUILD; ViewSetup first) makes the area's:
; first each ROM tile its metatiles use that is not made yet, into the cartridge RAM (kept: VS_DONE, VS_KEY;
; every area of the set uses them), in the order the ROM packs them: a town's 4 x 4 in palette indices (bit
; planes, VS_TW), a planet's two main colors (VS_OWST); then a town's one tile a metatile from its four (tiles
; $000-, the same tile once; VS_MAP), or for a planet's
; picture each metatile's main color (VB_MAINS: PlanetTiles, one pixel a metatile, 128 x 96 = 16 x 12 tiles into
; $000-$0BF; quarters not seen black). The colors are the tile set's (the background palette; the frames' and
; letters' colors 1 and 2 are the same in every tile set); the sprite palette's first color is the background
; color that equals it (VSpr). ps_map_inc.py view_build / planet_picture make the same, for the build's checks and
; the tests.
.BANK 35 SLOT 2
.SECTION "planet_code" FREE
PlanetDispatch:                      ; A = FAR_PLANET_FIRST and up (Call35)
    cp FAR_MINI_FIRST
    jp nc, Call36
    cp FAR_FV_TICK
    jp z, FvTick
    cp FAR_FV_TILES
    jp z, FvTiles
    cp FAR_FV_FILL
    jp z, FvFill
    cp FAR_FV_FRAME
    jp z, FvFrameOut
    cp FAR_FV_PREP
    jp z, FvPrep
    cp FAR_FV_GLYPHS
    jp z, FvGlyphs
    cp FAR_VIEW_RELOAD
    jr nz, +
    xor a                            ; the view at rest, as after an event (LABEL_6925); it returns into Stub_Far
    jp $6AE5
+   cp FAR_VIEW_BUILD
    jr nz, +
    jp ViewBuild
+   cp FAR_MAP_LAYOUT
    jp nz, PlanetTiles
    ld a, (MapF)                     ; MapLayout: the floor's 128 bytes -> MapLay, and its page's colors
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, MapLayouts
    add hl, de
    ld de, MapLay
    ld bc, 128
    ldir
    ld a, (MapF)                     ; the sprite palette with the cave's own floor and bricks
    ld e, a
    ld d, 0
    ld hl, FloorSet
    add hl, de
    ld l, (hl)
    ld h, d
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, CavePalettes
    add hl, de
    ld de, $C010
    di
    rst $08
    ld bc, $10BE
-   outi
    jr nz, -
    ei
    ret

FvTiles:                             ; the full view: tiles FvTFirst on (FvTN of them) of the set FvTSet (0 the
    push ix                          ; planets', 1 the towns'; LABEL_3FA's four streams) straight to VRAM, a tile at
    ld a, (FvTSet)                   ; a time (the colors are black meanwhile)
    or a
    ld a, VIEW_OW_BANK
    jr z, +
    ld a, VIEW_TOWN_BANK
+   ld (VM), a
    ld a, (FvTSet)
    call StreamsInit
    call VbSlot1
    ld hl, (FvTFirst)                ; (8 bytes a tile in each stream)
    add hl, hl
    add hl, hl
    add hl, hl
    call SkipAll
    call VbSlot1End
    ld hl, (FvTFirst)
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, $4000
    add hl, de
    ex de, hl
    ld bc, (FvTN)
-   push bc
    push de
    call VbSlot1
    call DecodeTile
    call VbSlot1End
    pop de
    di
    rst $08
    ld hl, VB_TILE
    ld bc, 32 << 8 | $BE
--  outi                             ; (28 cycles a byte: safe with the display on)
    jr nz, --
    ei
    ld hl, 32
    add hl, de
    ex de, hl
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, -
    pop ix
    ret

ViewBuild:                           ; (see above) MapTileBak is parked (MapScreen): its room is ours
    push ix
    call VbSetup
    call VbUsed
    call VbTiles
    call VbMetas
    pop ix
    ret

VbSetup:                             ; the tile set's banks (LABEL_DF1 + 14 x ViewTs), its colors (OutPal) and VSpr
    ld a, (ViewTs)
    ld l, a
    ld h, 0
    add hl, hl
    ld e, l
    ld d, h
    add hl, hl
    add hl, hl
    add hl, hl
    or a
    sbc hl, de                       ; (x 14)
    ld de, $0DF1
    add hl, de
    ld e, (hl)                       ; +0: the screens' table, +2: their bank
    inc hl
    ld a, (hl)
    sub $40                          ; (slot 1)
    ld d, a
    ld (VScrTab), de
    inc hl
    ld a, (hl)
    ld (VScrBank), a
    ld de, 7
    add hl, de
    ld a, (hl)                       ; +9: the metatiles' bank
    ld (VMtBank), a
    inc hl
    ld a, (hl)                       ; +10: the palette (bank 0: 16 colors, then the sprite palette's first)
    inc hl
    ld h, (hl)
    ld l, a
    ld de, OutPal
    ld b, 16
-   ld a, (hl)
    and $3F
    ld (de), a
    inc hl
    inc de
    djnz -
    ld a, (hl)                       ; VSpr: the first of the 16 that is the sprite palette's color
    and $3F
    ld hl, OutPal
    ld bc, 16
    cpir
    ld a, 15
    sub c
    ld (VSpr), a
    ret

VbUsed:                              ; VB_USED: the metatiles on the area's screens (VB_FLAGS while the screens
    ld hl, VB_REF                    ; are read); VB_REF: the ROM tiles they use (not the sprite palette's
    ld b, 64                         ; quarters)
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld hl, VB_FLAGS                  ; (B = 0: 256)
-   ld (hl), a
    inc l
    djnz -
    ld a, (ViewH)                    ; ViewH / 12 rows of ViewW / 16 screens
    ld c, 0
-   inc c
    sub 12
    jr nz, -
    ld a, c
    ld (VCnt), a
    ld a, (ViewSy)
    ld c, a
@sy:
    ld a, (ViewW)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld (VM), a
    ld a, (ViewSx)
    ld b, a
@sx:
    push bc
    call ScrMark
    pop bc
    inc b
    ld hl, VM
    dec (hl)
    jr nz, @sx
    inc c
    ld hl, VCnt
    dec (hl)
    jr nz, @sy
@mt:                                 ; (VM = 0 now)
    ld a, (VM)
    ld l, a
    ld h, VB_FLAGS >> 8
    ld a, (hl)
    or a
    jr z, @next
    ld a, l
    ld de, VB_DESC
    call MtDescA
    ld hl, VB_DESC
    ld b, 4
-   ld e, (hl)
    inc hl
    ld a, (hl)
    inc hl
    bit 3, a
    jr nz, +                         ; (the sprite palette: no ROM tile)
    and 1
    ld d, a                          ; DE = the ROM tile
    push hl
    ex de, hl
    ld de, VB_REF
    call VBitAddr
    or (hl)
    ld (hl), a
    pop hl
+   djnz -
@next:
    ld hl, VM
    inc (hl)
    jr nz, @mt
    ld hl, VB_FLAGS                  ; the flags -> VB_USED's bits (bit n & 7 of byte n / 8)
    ld de, VB_USED
--  ld b, 8
-   ld a, (hl)
    inc l
    add a, $FF                       ; (carry: not 0)
    rr c
    djnz -
    ld a, c
    ld (de), a
    inc de
    ld a, l
    or a
    jr nz, --
    ret

ScrMark:                             ; screen (B, C): its metatiles in VB_FLAGS
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    call ScrAddr35
    ex de, hl                        ; DE = the runs
    ld h, VB_FLAGS >> 8
@run:
    ld a, (de)
    inc de
    or a
    jr z, @end
    jp m, @lit
    ld a, (de)                       ; a repeat: its metatile
    inc de
    ld l, a
    ld (hl), h
    jr @run
@lit:
    and $7F
    jr z, @run
    ld b, a
-   ld a, (de)
    inc de
    ld l, a
    ld (hl), h
    djnz -
    jr @run
@end:
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

ScrAddr35:                           ; B = screen column, C = row (slot 1 = the screens' bank) -> HL = its runs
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

MtIsUsed:                            ; A = a metatile -> NZ if it is on the area's screens
    ld l, a
    ld h, 0
    ld de, VB_USED
    call VBitAddr
    and (hl)
    ret

VBitAddr:                            ; HL = n, DE = the bits -> HL = its byte, A = its mask; keeps BC
    ld a, l
    and 7
    push af
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    add hl, de
    pop af
    push hl
    ld hl, VBitTab
    add a, l
    ld l, a
    jr nc, +
    inc h
+   ld a, (hl)
    pop hl
    ret
VBitTab: .DB 1, 2, 4, 8, 16, 32, 64, 128

MtDescA:                             ; A = a metatile: its four quarters (tile, flags) -> DE (its bank at $4000 + 8 A)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    push de
    ld de, $4000
    add hl, de
    pop de
    ld bc, 8
    ld a, (VMtBank)
RomCopy:                             ; BC bytes from HL (slot 1, bank A) to DE, the interrupts off meanwhile
    push bc
    ld b, a
    ld a, i                          ; (P/V = the interrupts were on)
    ld a, b
    pop bc
    push af
    di
    ld ($FFFE), a
    ldir
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

; the first part: the ROM tiles VB_REF has that VS_DONE has not, unpacked in order up to the last of them
; (LABEL_3FA's format: four streams, one a bit plane, of runs: a repeat (1-127, then the byte) or $80 + a
; literal count (then the bytes); 0 ends a stream); the others are skipped
VbTiles:
    call VbCache
    ld hl, VS_DONE                   ; the set's tiles made -> VB_DONE
    ld a, (ViewTs)
    cp 4
    jr c, +
    ld hl, VS_DONE + 52
+   ld de, VB_DONE
    ld bc, 52
    call SramCopy
    ld hl, VB_REF                    ; VB_REF: those not made yet
    ld de, VB_DONE
    ld b, 52
-   ld a, (de)
    cpl
    and (hl)
    ld (hl), a
    inc hl
    inc de
    djnz -
    ld hl, VB_REF + 51               ; the last of them -> VTmax (none: done)
    ld b, 52
-   ld a, (hl)
    or a
    jr nz, +
    dec hl
    djnz -
    ret
+   ld c, 7
-   rlca
    jr c, +
    dec c
    jr -
+   ld a, b
    dec a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    or c
    ld l, a
    ld (VTmax), hl
    ld a, (ViewTs)                   ; the streams: the four planes one after the other
    cp 4
    ld a, VIEW_OW_BANK
    ld c, 0
    jr c, +
    ld a, VIEW_TOWN_BANK
    inc c
+   ld (VM), a
    ld a, c
    call StreamsInit
    ld hl, 0
    ld (VT), hl
@tile:
    ld hl, (VT)                      ; not needed: skip it and those after it that are not
    ld de, VB_REF
    call VBitAddr
    and (hl)
    jr nz, @make
    ld bc, 0
-   inc bc
    push bc
    ld hl, (VT)
    add hl, bc
    ld de, VB_REF
    call VBitAddr
    pop bc
    and (hl)
    jr z, -
    ld hl, (VT)
    add hl, bc
    ld (VT), hl
    ld h, b
    ld l, c
    add hl, hl
    add hl, hl
    add hl, hl                       ; (8 bytes a tile in each stream)
    push hl
    call VbSlot1
    pop hl
    call SkipAll
    call VbSlot1End
@make:
    call VbSlot1
    call DecodeTile
    call VbSlot1End
    call Shrink
    ld hl, (VT)
    ld de, (VTmax)
    or a
    sbc hl, de
    jr z, +
    add hl, de
    inc hl
    ld (VT), hl
    jr @tile
+   ld hl, VB_DONE                   ; they are made now
    ld de, VB_REF
    ld b, 52
-   ld a, (de)
    or (hl)
    ld (hl), a
    inc hl
    inc de
    djnz -
    ld de, VS_DONE
    ld a, (ViewTs)
    cp 4
    jr c, +
    ld de, VS_DONE + 52
+   ld hl, VB_DONE
    ld bc, 52
    jp SramCopy

VbSlot1:                             ; slot 1 = the ROM tiles' bank (VM), the interrupts off (VIntOn: they were
    ld a, i                          ; on); keeps HL, DE, BC
    ld a, 0
    jp po, +
    inc a
+   ld (VIntOn), a
    di
    ld a, (VM)
    ld ($FFFE), a
    ret

VbSlot1End:                          ; slot 1 = bank 1 again, the interrupts as they were; keeps HL, DE, BC
    ld a, 1
    ld ($FFFE), a
    ld a, (VIntOn)
    or a
    ret z
    ei
    ret

VbCache:                             ; VS_KEY: else no ROM tile is made (VS_DONE cleared) and the key is set
    ld hl, VS_KEY
    ld de, VB_REC
    ld bc, 3
    call SramCopy
    ld hl, VB_REC
    ld a, (hl)
    cp $56                           ; "V"
    jr nz, @new
    inc hl
    ld a, (hl)
    cp $57                           ; "W"
    jr nz, @new
    inc hl
    ld a, (hl)
    cp VS_VERSION
    ret z
@new:
    ld hl, VB_DONE
    ld b, 104
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld hl, VB_DONE
    ld de, VS_DONE
    ld bc, 104
    call SramCopy
    ld hl, VB_REC
    ld (hl), $56
    inc hl
    ld (hl), $57
    inc hl
    ld (hl), VS_VERSION
    ld hl, VB_REC
    ld de, VS_KEY
    ld bc, 3
    jp SramCopy

StreamsInit:                         ; A = 0 the planets' tiles, else the towns' -> VB_STR: the four streams from
    ld hl, VStreams                  ; their starts (VStreams, made by the build: no scan with the interrupts off)
    or a
    jr z, +
    ld hl, VStreams + 8
+   ld ix, VB_STR
    ld b, 4
-   ld a, (hl)
    ld (ix+0), a
    inc hl
    ld a, (hl)
    ld (ix+1), a
    inc hl
    ld (ix+2), 0
    ld de, 5
    add ix, de
    djnz -
    ret

SkipAll:                             ; HL = bytes to skip in each of the four streams (VbSlot1 done: slot 1 = their
    ld a, h                          ; bank); in pieces of 64, with the interrupts on a moment between them (the
    or l                             ; frame interrupt plays the music: never a frame without it)
    ret z
    ld bc, 64
    ld a, h
    or a
    jr nz, +
    ld a, l
    cp c
    jr nc, +
    ld c, l                          ; (less than 64: the rest)
+   or a
    sbc hl, bc
    push hl
    ld h, b
    ld l, c
    call SkipPiece
    call VbSlot1End                  ; (a frame interrupt waiting is taken here)
    call VbSlot1
    pop hl
    jr SkipAll

SkipPiece:                           ; HL = bytes to skip in each of the four streams
    ld ix, VB_STR
    ld b, 4
-   push bc
    push hl
    call SkipStream
    pop hl
    ld de, 5
    add ix, de
    pop bc
    djnz -
    ret

SkipStream:                          ; HL = bytes to skip in the stream at IX
    ld e, (ix+0)
    ld d, (ix+1)
@loop:
    ld a, h
    or l
    jr z, @end
    ld a, (ix+2)
    or a
    jr nz, @have
    ld a, (de)                       ; a new run
    or a
    jr z, @stop
    inc de
    bit 7, a
    jr z, @rep
    and $7F
    jr z, @loop
    ld (ix+2), a
    ld (ix+4), 1
    jr @have
@rep:
    ld (ix+2), a
    ld a, (de)
    inc de
    ld (ix+3), a
    ld (ix+4), 0
    jr @have
@stop:                               ; the end: zeros from here (the 0 stays)
    ld (ix+3), a
    ld (ix+4), a
    dec a
    ld (ix+2), a
@have:
    ld c, (ix+2)                     ; C = what the run has left
    ld a, h
    or a
    jr nz, @all
    ld a, l
    cp c
    jr nc, @all
    ld a, c                          ; less than the run: HL of it
    sub l
    ld (ix+2), a
    ld c, l
    ld hl, 0
    jr @adv
@all:
    ld (ix+2), 0
    ld a, l
    sub c
    ld l, a
    jr nc, @adv
    dec h
@adv:
    ld a, (ix+4)                     ; a literal: past C bytes
    or a
    jr z, @loop
    ld a, e
    add a, c
    ld e, a
    jr nc, @loop
    inc d
    jr @loop
@end:
    ld (ix+0), e
    ld (ix+1), d
    ret

DecodeTile:                          ; the streams' next 8 bytes each -> VB_TILE (rows of 4 planes); slot 1 = their bank
    ld ix, VB_STR
    ld de, VB_TILE
    call StrTake
    ld ix, VB_STR + 5
    ld de, VB_TILE + 1
    call StrTake
    ld ix, VB_STR + 10
    ld de, VB_TILE + 2
    call StrTake
    ld ix, VB_STR + 15
    ld de, VB_TILE + 3
StrTake:                             ; the stream at IX: its next 8 bytes -> DE, DE + 4, ... (VB_TILE: one page)
    ld l, (ix+0)
    ld h, (ix+1)
    ld b, (ix+2)                     ; B = left of the run
    ld c, 8                          ; C = bytes still wanted
    ld a, (ix+4)
    or a
    jr nz, @lit
    ld a, (ix+3)
@rep:                                ; a repeat of A
    inc b
    dec b
    jr z, @new
-   ld (de), a
    inc e
    inc e
    inc e
    inc e
    dec c
    jr z, @endrep
    djnz -
    jr @new
@lit:                                ; a literal: the bytes at HL
    inc b
    dec b
    jr z, @new
-   ld a, (hl)
    inc hl
    ld (de), a
    inc e
    inc e
    inc e
    inc e
    dec c
    jr z, @endlit
    djnz -
@new:
    ld a, (hl)                       ; the next run
    or a
    jr z, @end
    inc hl
    jp m, +
    ld b, a
    ld a, (hl)
    inc hl
    ld (ix+4), 0
    jr @rep
+   and $7F
    ld b, a
    ld (ix+4), 1
    jr @lit
@end:                                ; the end: zeros from here (the 0 stays)
    ld b, $FF
    ld (ix+4), a
    jr @rep
@endrep:
    ld (ix+3), a
@endlit:
    dec b
    ld (ix+0), l
    ld (ix+1), h
    ld (ix+2), b
    ret

Shrink:                              ; VB_TILE -> its record (VB_REC) -> a town's: VS_TW; a planet's: only its two
    call TileToPix                   ; indices and counts (VS_OWST) at VT
    call PixHist
    call TopTwo
    ld a, c
    ld (VMain), a
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or c
    ld hl, VB_REC + 8
    ld (hl), a
    inc hl
    ld (hl), b
    inc hl
    ld (hl), d
    ld a, (ViewTs)
    cp 4
    jr c, @planet
    call Blocks
    call PackPlanes
    ld hl, (VT)
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, VS_TW
    add hl, de
    ex de, hl
    ld hl, VB_REC
    ld bc, 8
    jp SramCopy
@planet:
    ld hl, (VT)                      ; a planet's tile: its two indices
    ld d, h
    ld e, l
    add hl, hl
    add hl, de
    ld de, VS_OWST
    add hl, de
    ex de, hl
    ld hl, VB_REC + 8
    ld bc, 3
    jp SramCopy

TileToPix:                           ; VB_TILE -> VB_PIX: 64 palette indices
    ld hl, VB_TILE
    ld de, VB_PIX
    ld a, 8
@row:
    push af
    ld b, (hl)                       ; the planes 0-3: B, C, D, E
    inc hl
    ld c, (hl)
    inc hl
    push de
    ld d, (hl)
    inc hl
    ld e, (hl)
    inc hl
    ex (sp), hl                      ; HL = VB_PIX's, the tile's on the stack
.REPT 8
    xor a
    rl e
    rla
    rl d
    rla
    rl c
    rla
    rl b
    rla
    ld (hl), a
    inc hl
.ENDR
    ex (sp), hl
    pop de
    pop af
    dec a
    jp nz, @row
    ret

PixHist:                             ; VB_TH (16 counts at the start of a page): VB_PIX's values counted
    ld hl, VB_TH
    xor a
.REPT 16
    ld (hl), a
    inc l
.ENDR
    ld de, VB_PIX
    ld b, 8
-
.REPT 8
    ld a, (de)
    inc e
    ld l, a
    inc (hl)
.ENDR
    djnz -
    ret

TopTwo:                              ; VB_TH -> C = the most common value (the first of equals), B = its count,
    ld hl, VB_TH                     ; E = the next one (the first of equals), D = its count (0, 0: none)
    ld bc, 0
    ld de, 0
.REPT 16 INDEX N
    ld a, (hl)
    inc l
    cp d
    jr c, +                          ; (not more than the second)
    jr z, +
    cp b
    jr c, ++                         ; (more than the second, not more than the first: the second)
    jr z, ++
    ld d, b                          ; (more than the first: the first, and the first the second)
    ld e, c
    ld b, a
    ld c, N
    jr +
++  ld d, a
    ld e, N
+
.ENDR
    ret

Blocks:                              ; VB_PIX's 16 blocks of 2 x 2 -> VB_TILE (16 indices): each its most common
    ld hl, VB_PIX                    ; index; equals: one that is not the tile's main one (VMain), then the first
    ld ix, VB_TILE                   ; (top left, top right, bottom left, bottom right)
@blk:
    ld b, (hl)                       ; B, C, D, E = the four
    inc l
    ld c, (hl)
    ld a, l
    add a, 7
    ld l, a
    ld d, (hl)
    inc l
    ld e, (hl)
    ld a, l
    sub 8
    ld l, a
    ld a, b
    cp c
    jr nz, @bc
    cp d                             ; B = C: B, unless it is B, B, D, D
    jr z, @put
    cp e
    jr z, @put
    ld a, d
    cp e
    ld a, b
    jr nz, @put
    ld a, (VMain)                    ; B, B, D, D: D if B is the main index, else B
    cp b
    ld a, b
    jr nz, @put
    ld a, d
    jr @put
@bc:
    cp d
    jr nz, @bd
    cp e                             ; B = D: B, unless it is B, C, B, C
    jr z, @put
    ld a, c
    cp e
    ld a, b
    jr nz, @put
@two:                                ; B and C twice each, or all four different: C if B is the main index, else B
    ld a, (VMain)
    cp b
    ld a, b
    jr nz, @put
    ld a, c
    jr @put
@bd:
    ld a, c
    cp d
    jr nz, @cd
    cp e                             ; C = D: C, unless it is B, C, C, B
    jr z, @put
    ld a, b
    cp e
    jr z, @two
    ld a, c
    jr @put
@cd:                                 ; B, C, D different: E if it is one of them (a pair)
    ld a, e
    cp b
    jr z, @put
    cp c
    jr z, @put
    cp d
    jr z, @put
    jr @two
@put:
    ld (ix+0), a
    inc ix
    inc l                            ; the next block; past the second pixel row at a block row's end
    ld a, l
    and 15
    jr nz, @blk
    ld a, l
    add a, 8
    ld l, a
    cp (VB_PIX + 64) & $FF
    jr c, @blk
    ret

PackPlanes:                          ; VB_TILE (4 x 4 indices) -> VB_REC + 0-7: a row, 2 bytes: plane 0 + 16 x plane 1,
    ld hl, VB_TILE                   ; plane 2 + 16 x plane 3 (bit 3 = the left pixel)
    ld ix, VB_REC
    ld a, 4
@row:
    push af
    ld bc, 0
    ld de, 0
.REPT 4
    ld a, (hl)
    inc hl
    rra
    rl b
    rra
    rl c
    rra
    rl d
    rra
    rl e
.ENDR
    ld a, c
    add a, a
    add a, a
    add a, a
    add a, a
    or b
    ld (ix+0), a
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or d
    ld (ix+1), a
    inc ix
    inc ix
    pop af
    dec a
    jr nz, @row
    ret

; the second part: each metatile on the area's screens, from its ROM tiles' 4 x 4
VbMetas:
    ld hl, VB_TAB                    ; none yet
    ld b, 0
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld (VSlots), a
    ld (VM), a
@mt:
    ld a, (VM)
    call MtIsUsed
    jr z, @next
    ld a, (VM)
    ld de, VB_DESC
    call MtDescA
    ld hl, VB_DESC
    ld de, VB_QUAD
    call MtQuads
    ld a, (VNoTiles)
    or a
    jr z, +
    call MtMain
    jr @next
+   call MtTileMake
@next:
    ld hl, VM
    inc (hl)
    jr nz, @mt
    ret

MtQuads:                             ; HL = 4 x (tile, flags) -> DE: their ROM tiles' 4 x 4 (11 bytes each); with
    ld b, 4                          ; VNoTiles only their two indices (+ 8; the sprite palette's: nothing)
-   push bc
    ld c, (hl)
    inc hl
    ld a, (hl)
    inc hl
    push hl
    push de
    bit 3, a
    jr nz, @on
    and 1
    ld b, a                          ; BC = the ROM tile
    ld a, (VNoTiles)
    or a
    jr nz, @st
    ld h, b
    ld l, c
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, VS_TW                     ; (a town's: a planet's picture takes only the indices)
    add hl, bc
    ld bc, 8
    call SramCopy
    jr @on
@st:
    ld h, b
    ld l, c
    add hl, hl
    add hl, bc
    ld bc, VS_OWST
    add hl, bc
    ex de, hl
    ld bc, 8
    add hl, bc
    ex de, hl
    ld bc, 3
    call SramCopy
@on:
    pop de
    ld hl, 11
    add hl, de
    ex de, hl
    pop hl
    pop bc
    djnz -
    ret

MtMain:                              ; a planet's picture: VB_MAINS[VM] <- the most common color of its quarters'
    ld hl, VB_HIST                   ; two most common (counted; the sprite palette's: its first, 64); the first
    xor a                            ; of equals (VBlk: the best count so far, VBlk + 1 its color)
.REPT 16
    ld (hl), a
    inc hl
.ENDR
    ld (VBlk), a
    ld (VBlk + 1), a
    ld hl, VB_DESC + 1
    ld de, VB_QUAD + 8
    ld b, 4
@q:
    push bc
    push hl
    bit 3, (hl)
    jr z, @tile
    ld a, (VSpr)
    ld c, 64
    call HistAdd
    jr @on
@tile:
    push de
    ld a, (de)
    and $0F
    inc de
    ex de, hl
    ld c, (hl)
    call HistAdd
    pop de
    push de
    ld a, (de)
    rrca
    rrca
    rrca
    rrca
    and $0F
    inc de
    inc de
    ex de, hl
    ld c, (hl)
    call HistAdd
    pop de
@on:
    ld hl, 11
    add hl, de
    ex de, hl
    pop hl
    inc hl
    inc hl
    pop bc
    djnz @q
    ld a, (VM)
    ld l, a
    ld h, VB_MAINS >> 8
    ld a, (VBlk + 1)
    ld (hl), a
    ret

HistAdd:                             ; A = a color, C = a count: VB_HIST (at most 255); the best so far (VBlk: more,
    ld (VBlk + 2), a                 ; or as many and a smaller color); keeps BC, DE
    add a, VB_HIST & $FF
    ld l, a
    ld h, VB_HIST >> 8
    ld a, (hl)
    add a, c
    jr nc, +
    ld a, 255                        ; (only all four quarters one color reach 256)
+   ld (hl), a
    ld hl, VBlk
    cp (hl)
    ret c
    jr nz, @best
    ld a, (VBlk + 2)                 ; as many: the smaller color
    inc hl
    cp (hl)
    ret nc
    ld (hl), a
    ret
@best:
    ld (hl), a
    inc hl
    ld a, (VBlk + 2)
    ld (hl), a
    ret

MtTileMake:                          ; the metatile's tile from its four quarters -> $000- (one the same: that one);
    ld hl, VB_QN                     ; VS_MAP
    ld (VBlk), hl
    ld hl, VB_DESC + 1
    ld de, VB_QUAD
    ld b, 4
-   ld a, (hl)
    inc hl
    inc hl
    push hl
    push bc
    push de
    ld hl, (VBlk)
    call Straight
    ld (VBlk), hl
    pop de
    ld hl, 11
    add hl, de
    ex de, hl
    pop bc
    pop hl
    djnz -
    ld hl, VB_QN                     ; the rows: the left quarter's 4 pixels high, the right one's low (RLD: (HL)
    ld de, VB_OUT                    ; = the planes 0 or 2 of the row, A = 1 or 3 with the nibbles swapped)
    ld c, 2
@half:
    ld b, 8                          ; (4 rows, 2 bytes each)
-   set 3, l
    ld a, (hl)
    res 3, l
    rld
    rrca
    rrca
    rrca
    rrca
    inc e
    ld (de), a
    dec e
    ld a, (hl)
    ld (de), a
    inc e
    inc e
    inc l
    djnz -
    ld a, l                          ; the bottom two quarters
    add a, 8
    ld l, a
    dec c
    jr nz, @half
    ld hl, VB_OUT                    ; its sum: where to look in VB_TAB
    xor a
.REPT 32
    add a, (hl)
    inc l
.ENDR
    ld (VBlk), a
@probe:
    ld a, (VBlk)
    ld l, a
    ld h, VB_TAB >> 8
    ld a, (hl)
    or a
    jr z, @new
    dec a
    ld (VBlk + 1), a
    call TileSame
    ld a, (VBlk + 1)
    jr z, @found
    ld hl, VBlk
    inc (hl)
    jr @probe
@new:
    ld a, (VSlots)
    inc a
    ld (hl), a
    dec a
    call TileAddr
    ld a, d
    or $40                           ; (a VRAM write)
    ld d, a
    ld hl, VB_OUT
    ld b, 32
    ld a, i
    push af
    di
    rst $08
-   ld a, (hl)
    out ($BE), a
    inc hl
    djnz -
    pop af
    jp po, +
    ei
+   ld a, (VSlots)
    ld hl, VSlots
    inc (hl)
@found:
    ld (VBlk + 1), a
    ld a, (VM)
    ld e, a
    ld d, VS_MAP >> 8
    ld hl, VBlk + 1
    ld bc, 1
    jp SramCopy

Straight:                            ; A = flags (bit 1 mirrored, bit 2 upside down, bit 3 the sprite palette), DE =
    bit 3, a                         ; the ROM tile's 4 x 4 -> (HL): 8 bytes as they are shown; HL + 8
    jp nz, @spr
    ld b, MirrorTab >> 8
    bit 2, a
    jr nz, @flip
    bit 1, a
    jr nz, @mir
    ex de, hl
.REPT 8
    ldi
.ENDR
    ex de, hl
    ret
@mir:
.REPT 8
    ld a, (de)
    inc de
    ld c, a
    ld a, (bc)
    ld (hl), a
    inc hl
.ENDR
    ret
@flip:                               ; upside down: from the last row
    ex de, hl
    ld bc, 6
    add hl, bc
    bit 1, a
    jr nz, @fm
.REPT 4
    ldi
    ldi
    dec hl
    dec hl
    dec hl
    dec hl
.ENDR
    ex de, hl
    ret
@fm:
    ld b, MirrorTab >> 8
.REPT 4
    ld a, (hl)
    inc hl
    ld c, a
    ld a, (bc)
    ld (de), a
    inc de
    ld a, (hl)
    inc hl
    ld c, a
    ld a, (bc)
    ld (de), a
    inc de
    dec hl
    dec hl
    dec hl
    dec hl
.ENDR
    ex de, hl
    ret
@spr:                                ; the sprite palette's: VSpr everywhere
    ld a, (VSpr)
    ld c, 0
    rrca
    jr nc, +
    ld c, $0F
+   rrca
    jr nc, +
    set 4, c
    set 5, c
    set 6, c
    set 7, c
+   ld b, 0
    rrca
    jr nc, +
    ld b, $0F
+   rrca
    jr nc, +
    set 4, b
    set 5, b
    set 6, b
    set 7, b
+
.REPT 4
    ld (hl), c
    inc hl
    ld (hl), b
    inc hl
.ENDR
    ret

Mirror:                              ; A -> A with each nibble's 4 bits the other way round; keeps BC, DE
    add a, MirrorTab & $FF
    ld l, a
    ld a, MirrorTab >> 8
    adc a, 0
    ld h, a
    ld a, (hl)
    ret

TileAddr:                            ; A = a tile -> DE = A x 32; keeps HL, BC
    push hl
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    pop hl
    ret

TileSame:                            ; A = a tile -> Z if VRAM has VB_OUT there
    call TileAddr
    ld hl, VB_OUT
    ld b, 32
    ld a, i
    push af
    di
    rst $08                          ; (a read: VRAM address as it is)
-   in a, ($BE)
    cp (hl)
    jr nz, +
    inc hl
    djnz -
+   pop bc                           ; (C = the flags of ld a, i: P/V)
    push af                          ; (Z of the compare)
    push bc
    pop af
    jp po, +
    ei
+   pop af
    ret

; MapPage = a planet (ViewSetup done): its picture -> tiles $000-$0BF, a tile row at a time; colors -> the
; sprite palette
PlanetTiles:
    push ix
    ld a, 1
    ld (VNoTiles), a
    call ViewBuild                   ; the metatiles' main colors (VB_MAINS)
    ld hl, OutPal
    ld de, $C000
    ld b, 16
    di
    rst $08
-   ld a, (hl)
    out ($BE), a
    inc hl
    djnz -
    ei
    ld a, (MapPage)                  ; its quarters seen -> MapSeen
    rrca
    rrca
    rrca
    ld l, a
    ld h, PREC0 >> 8
    ld de, MapSeen
    ld bc, 32
    call SramCopy1
    ld a, (OptByte0)                 ; MAP REVEAL = ALL: the whole planet
    and REVEAL_BIT
    jr z, +
    ld hl, MapSeen
    ld b, 32
-   ld (hl), $FF
    inc hl
    djnz -
+
    ld hl, VB_PAIRK                  ; no smoothed pair yet (VB_PAIRK, VB_PAIRV)
    ld b, 160
    xor a
-   ld (hl), a
    inc hl
    djnz -
    xor a
    ld (PlY), a
    ld (PlQ), a
    ld (PlSc), a
    ld (PlSy), a
    ld a, 6
    ld (PlQn), a
@row:
    ld a, (PlSc)                     ; a new screen row: its 8 screens' runs from their starts
    or a
    call z, RsInit
    ld hl, PlSc
    dec (hl)
    call RsRow                       ; the row's metatiles (VB_IDS) -> its colors (MapLay)
    call PlRow
    ld a, (PlY)                      ; the row's VRAM address: (y / 8) x 512 + (y & 7) x 4
    and $07
    add a, a
    add a, a
    ld e, a
    ld a, (PlY)
    rrca
    rrca
    and $3E                          ; (y / 8) x 2 = the high byte of (y / 8) x 512
    or $40                           ; (a VRAM write)
    ld d, a
    ld (PlAddr), de
    ld a, (PlQ)                      ; the quarter row's seen bits: MapSeen[quarter row x 2 + x / 8], bit x & 7
    add a, a
    ld l, a
    ld h, 0
    ld de, MapSeen
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld (PlMask), de
    ld hl, MapLay
@tile:
    ld a, (hl)                       ; all 8 pixels one color (most of a planet): each plane $00 or $FF
.REPT 7
    inc l
    cp (hl)
    jr nz, @mixed
.ENDR
    inc l
    ld e, a
    rr e
    sbc a, a
    ld b, a
    rr e
    sbc a, a
    ld c, a
    rr e
    sbc a, a
    ld d, a
    rr e
    sbc a, a
    ld e, a
    jr @planes
@mixed:
    ld a, l
    and $F8
    ld l, a
.REPT 8                              ; 8 pixels: each color's bits into the four planes (B, C, D, E)
    ld a, (hl)
    inc l
    rrca
    rl b
    rrca
    rl c
    rrca
    rl d
    rrca
    rl e
.ENDR
@planes:
    push hl
    ld hl, (PlMask)                  ; seen? (the bit into carry)
    srl h
    rr l
    ld (PlMask), hl
    jr c, +
    ld bc, $FF00                     ; not seen: black (color 1 of every tile set)
    ld d, c
    ld e, c
+   ld hl, (PlAddr)
    di
    ld a, l
    out ($BF), a
    ld a, h
    out ($BF), a
    nop
    nop
    nop
    nop
    ld a, b
    out ($BE), a
    nop
    nop
    nop
    nop
    ld a, c
    out ($BE), a
    nop
    nop
    nop
    nop
    ld a, d
    out ($BE), a
    nop
    nop
    nop
    nop
    ld a, e
    out ($BE), a
    ei
    ld de, 32                        ; the next tile
    add hl, de
    ld (PlAddr), hl
    pop hl
    ld a, l
    cp 128
    jp c, @tile
    ld a, (PlQn)                     ; the quarter row: every 6 rows
    dec a
    jr nz, +
    ld a, (PlQ)
    inc a
    ld (PlQ), a
    ld a, 6
+   ld (PlQn), a
    ld a, (PlY)
    inc a
    ld (PlY), a
    cp 96
    jp c, @row
    pop ix
    ret

RsInit:                              ; the screen row PlSy: where its 8 screens' runs start (VB_RS); PlSc = 12
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    ld a, (PlSy)
    ld c, a
    inc a
    ld (PlSy), a
    ld a, 12
    ld (PlSc), a
    ld ix, VB_RS
    ld b, 0
-   push bc
    call ScrAddr35
    ld (ix+0), l
    ld (ix+1), h
    ld (ix+2), 0
    ld de, 5
    add ix, de
    pop bc
    inc b
    bit 3, b
    jr z, -
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

RsRow:                               ; the row's 128 metatiles -> VB_IDS: 16 from each screen, on from VB_RS
    ld a, i
    push af
    di
    ld a, (VScrBank)
    ld ($FFFE), a
    ld ix, VB_RS
    ld de, VB_IDS
    ld a, 8
-   push af
    call RsTake
    ld bc, 5
    add ix, bc
    pop af
    dec a
    jr nz, -
    ld a, 1
    ld ($FFFE), a
    pop af
    ret po
    ei
    ret

RsTake:                              ; the screen at IX (VB_RS): its next 16 cells -> (DE), DE on; slot 1 = the
    ld l, (ix+0)                     ; screens' bank (a row never reaches a screen's end: 192 cells)
    ld h, (ix+1)
    ld b, (ix+2)                     ; B = left of the run
    ld c, 16                         ; C = cells still wanted
    ld a, (ix+4)
    or a
    jr nz, @lit
    ld a, (ix+3)
@rep:                                ; a repeat of A
    inc b
    dec b
    jr z, @new
-   ld (de), a
    inc de
    dec c
    jr z, @endrep
    djnz -
    jr @new
@lit:                                ; a literal: the cells at HL
    ld a, b
    or a
    jr z, @new
    cp c
    jr c, @litall
    sub c                            ; the cells wanted; the run goes on
    ld (ix+2), a
    ld b, 0
    ldir
    ld (ix+0), l
    ld (ix+1), h
    ret
@litall:                             ; all of the run, then the next
    ld a, c
    sub b
    ld c, b
    ld b, 0
    ldir
    ld c, a
@new:
    ld a, (hl)                       ; the next run
    inc hl
    bit 7, a
    jr nz, +
    ld b, a
    ld a, (hl)
    inc hl
    ld (ix+4), 0
    jr @rep
+   and $7F
    ld b, a
    ld (ix+4), 1
    jr @lit
@endrep:
    ld (ix+3), a
    dec b
    ld (ix+0), l
    ld (ix+1), h
    ld (ix+2), b
    ret

PlRow:                               ; VB_IDS (the row's metatiles) -> their main colors, in VB_IDS and MapLay; where
    ld hl, VB_IDS                    ; the columns alternate, MapLay smoothed
    ld bc, MapLay
    ld d, VB_MAINS >> 8
-
.REPT 8
    ld e, (hl)
    ld a, (de)
    ld (hl), a
    ld (bc), a
    inc hl
    inc c
.ENDR
    bit 7, c
    jr z, -
    ld hl, (VB_IDS + 126)            ; round at 128: the last two before, the first two after
    ld (VB_PAD), hl
    ld hl, (VB_IDS)
    ld (VB_IDS + 128), hl
    ld hl, VB_IDS                    ; HL -> M(x)
    ld a, (VB_IDS - 1)
    ld c, a                          ; C = M(x - 1)
    ld b, 128
@x:
    ld a, (hl)
    cp c
    jr nz, @chg
@next:
    inc hl
    djnz @x
    ret
@chg:                                ; M(x) <> M(x - 1): smoothed when M(x + 1) = M(x - 1) and M(x - 2) or M(x + 2) =
    ld e, a                          ; M(x); E = M(x), D = M(x - 1)
    ld d, c
    ld c, a
    inc hl
    ld a, (hl)
    dec hl
    cp d
    jr nz, @next
    ld a, e
    dec hl
    dec hl
    cp (hl)
    inc hl
    inc hl
    jr z, @smooth
    inc hl
    inc hl
    cp (hl)
    dec hl
    dec hl
    jr nz, @next
@smooth:
    push hl
    push bc
    ld a, d                          ; the pair (left, this)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, e
    ld de, $10000 - VB_IDS
    add hl, de
    ld c, l                          ; C = x
    push bc
    call PairColor
    pop bc
    ld l, c
    ld h, MapLay >> 8
    ld (hl), a
    pop bc
    pop hl
    jr @next

PairColor:                           ; A = a pair of main colors (left x 16 + this), C = x -> A = the smoothed
    ld (VBlk + 2), a                 ; color: the first time from the two metatiles' sums (VB_PAIRK / PAIRV)
    ld l, a
    ld h, 0
    ld de, VB_PAIRK
    call VBitAddr
    and (hl)
    jp nz, PairGet
    ld a, (PlY)                      ; the two metatiles again: x - 1 and x
    ld (MrY), a
    ld a, c
    dec a
    and $7F
    ld (MrX), a
    ld a, 2
    ld (MrN), a
    ld hl, VBlk
    ld (MrDst), hl
    ld a, FAR_MT_ROW
    call Stub_Far
    ld a, (VBlk)
    call MtSums
    ld hl, VB_SSUM + 6
    ld de, VB_SSUM + 9
    ld bc, 3
    ldir
    ld a, (VBlk + 1)
    call MtSums
    ld hl, VB_SSUM + 6               ; VB_SSUM + 0-5: 2 x (left + this), three words
    ld de, VB_SSUM
    ld b, 3
-   push bc
    ld a, (hl)
    push hl
    inc hl
    inc hl
    inc hl
    add a, (hl)
    pop hl
    inc hl
    ld c, a
    ld a, 0
    adc a, 0
    ld b, a
    sla c
    rl b
    ex de, hl
    ld (hl), c
    inc hl
    ld (hl), b
    inc hl
    ex de, hl
    pop bc
    djnz -
    ld hl, $FFFF                     ; the nearest of the tile set's 16 colors (the first)
    ld (VB_SSUM + 12), hl
    ld b, 0
@k:
    push bc
    ld a, b
    ld (VB_SSUM + 14), a
    add a, OutPal & $FF
    ld l, a
    ld h, OutPal >> 8
    ld c, (hl)
    ld hl, 0
    ld de, (VB_SSUM)
    ld a, c
    and 3
    call AbsAdd
    ld de, (VB_SSUM + 2)
    ld a, c
    rrca
    rrca
    and 3
    call AbsAdd
    ld de, (VB_SSUM + 4)
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and 3
    call AbsAdd
    ld de, (VB_SSUM + 12)
    or a
    sbc hl, de
    jr nc, +
    add hl, de
    ld (VB_SSUM + 12), hl
    ld a, (VB_SSUM + 14)
    ld (VB_SSUM + 15), a
+   pop bc
    inc b
    bit 4, b
    jr z, @k
    ld a, (VBlk + 2)                 ; keep it
    ld l, a
    ld h, 0
    ld de, VB_PAIRK
    call VBitAddr
    or (hl)
    ld (hl), a
    ld a, (VBlk + 2)
    call PairAddr
    ld a, (VB_SSUM + 15)
    jr c, +
    rlca
    rlca
    rlca
    rlca
    or (hl)
    ld (hl), a
    jr PairGet
+   or (hl)
    ld (hl), a
PairGet:                             ; (VBlk + 2) = a pair -> A = its color
    ld a, (VBlk + 2)
    call PairAddr
    ld a, (hl)
    jr c, +
    rrca
    rrca
    rrca
    rrca
+   and $0F
    ret

PairAddr:                            ; A = a pair -> HL = its byte in VB_PAIRV, carry = the low nibble (odd)
    ld l, a
    srl l
    push af
    ld a, l
    add a, VB_PAIRV & $FF
    ld l, a
    ld a, VB_PAIRV >> 8
    adc a, 0
    ld h, a
    pop af
    rrca
    ret

MtSums:                              ; A = a metatile -> VB_SSUM + 6-8: its red, green, blue sums / 4 (of its
    ld de, VB_SDESC                  ; quarters' two most common indices, counted)
    call MtDescA
    ld hl, VB_SSUM
    ld b, 6
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ld hl, VB_SDESC
    ld b, 4
@q:
    push bc
    ld c, (hl)
    inc hl
    ld a, (hl)
    inc hl
    push hl
    bit 3, a
    jr z, @tile
    ld a, (VSpr)
    ld c, 64
    call SumAdd
    jr @on
@tile:
    and 1
    ld b, a                          ; BC = the ROM tile: its two indices -> VB_SST
    ld h, b
    ld l, c
    add hl, hl
    add hl, bc
    ld bc, VS_OWST
    add hl, bc
    ld de, VB_SST
    ld bc, 3
    call SramCopy
    ld a, (VB_SST)
    and $0F
    ld hl, VB_SST + 1
    ld c, (hl)
    call SumAdd
    ld a, (VB_SST)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld hl, VB_SST + 2
    ld c, (hl)
    call SumAdd
@on:
    pop hl
    pop bc
    djnz @q
    ld hl, VB_SSUM                   ; / 4
    ld de, VB_SSUM + 6
    ld b, 3
-   ld c, (hl)
    inc hl
    ld a, (hl)
    inc hl
    srl a
    rr c
    srl a
    rr c
    ld a, c
    ld (de), a
    inc de
    djnz -
    ret

SumAdd:                              ; A = a color's number, C = a count: VB_SSUM's three words += C x its channels
    add a, OutPal & $FF
    ld l, a
    ld h, OutPal >> 8
    ld b, (hl)                       ; B = the color (--BBGGRR)
    ld hl, VB_SSUM
    ld e, 3
--  ld a, b
    and 3
    jr z, +
    ld d, a
---	ld a, (hl)
    add a, c
    ld (hl), a
    inc hl
    ld a, (hl)
    adc a, 0
    ld (hl), a
    dec hl
    dec d
    jr nz, ---
+   inc hl
    inc hl
    srl b
    srl b
    dec e
    jr nz, --
    ret

AbsAdd:                              ; HL += |DE - A x 256|; keeps C
    ld b, a
    ld a, d
    sub b
    ld d, a
    jr nc, +
    ld a, e
    cpl
    ld e, a
    ld a, d
    cpl
    ld d, a
    inc de
+   add hl, de
    ret
.ENDS

.SECTION "mirror_tab" ALIGN 256 FREE
MirrorTab:                           ; each nibble the other way round (a page: Straight)
.REPT 256 INDEX N
    .DB ((N & 1) << 3) | ((N & 2) << 1) | ((N & 4) >> 1) | ((N & 8) >> 3) | ((N & 16) << 3) | ((N & 32) << 1) | ((N & 64) >> 1) | ((N & 128) >> 3)
.ENDR
.ENDS
