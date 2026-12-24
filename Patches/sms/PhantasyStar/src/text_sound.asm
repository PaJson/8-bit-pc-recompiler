; Phantasy Star Plus: LOWERCASE, SOUND (the banked part), the rest of banks 33 and 34's dispatch.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; --- LOWERCASE (FONT = 3) ------------------------------------------------------------------------
; The script is in capitals. A letter is drawn as a capital when a sentence starts (CapState, kept as the
; text is drawn), when the script's byte is marked in CapMap (names, the word I: banks 2, 3, 12), or, for
; a name put into the text from elsewhere, when a word starts. Otherwise the small letter.
.BANK 33 SLOT 2

; --- SOUND (the fixed part is above) ---------------------------------------------------------------
; FAR_SND_NOTE: the command in $C004. Songs $81-$94 are remembered (the one before it too: $D9 plays it again),
; $80 and the effects ($A0-$D6) change nothing, anything else (stop, fade, a reset) forgets the song.
.BANK 34 SLOT 2
.SECTION "far_dispatch34" FREE
Dispatch34:                          ; A = FAR_* (from NameCall34)
    cp FAR_MAP_FIRST
    jp nc, MapDispatch
    cp FAR_SND_NOTE
    jp z, Far_SndNote
    cp FAR_SND_SET
    jp z, Far_SndSet
    cp FAR_SND_LOAD
    jp z, Far_SndLoad
    jp Far_SndSave
.ENDS
.SECTION "far_sound" FREE
Far_SndNote:
    ld a, ($C004)
    cp $80
    ret z
    jr c, @forget
    cp $95
    jr c, @song
    cp $A0
    jr c, @forget
    cp $D7
    ret c
    cp $D9
    jr z, @swap
@forget:
    xor a
    ld (SndLast), a
    ret
@song:
    ld hl, SndLast
    cp (hl)
    ret z
    ld b, (hl)
    ld (hl), a
    ld a, b
    ld (SndPrev), a
    ret
@swap:
    ld a, (SndLast)
    ld hl, SndPrev
    ld b, (hl)
    ld (hl), a
    ld a, b
    ld (SndLast), a
    ret

; FAR_SND_SET: $C000 and port $F2 for SndByte (bit 0 is only ever set when the unit is there: Far_SndLoad)
Far_SndSet:
    ld a, (SndByte)
    and 1
    rrca
    rrca
    rrca                             ; $20 for FM, else 0
    ld ($C000), a
    rlca
    rlca
    rlca                             ; $20 -> 1
    and 1
    out ($F2), a                     ; bit 0 = the unit sounds, bit 1 (PSG off) stays clear
    ret

; FAR_SND_LOAD: the setting from the cartridge RAM (a byte $50 | FM; anything else = PSG), bit 7 = FM can be
; played: the driver's bank holds code and a unit answers on port $F2 (without one the setting is PSG)
Far_SndLoad:
    xor a
    ld (SndByte), a
    ld hl, TITLE_SRAM + 7
    ld de, SndByte
    ld bc, 1
    call SramCopy
    ld a, (SndByte)
    ld b, a
    and $F0
    cp $50
    ld a, 0
    jr nz, +
    ld a, b
    and 1
+   ld (SndByte), a
    ld a, i                          ; is the driver in this ROM? slot 1 shows its first byte for a moment
    push af
    di
    ld a, FM_BANK
    ld ($FFFE), a
    ld a, ($4000)
    ld b, a
    ld a, 1
    ld ($FFFE), a
    pop af
    jp po, +
    ei
+   ld a, b
    inc a                            ; $FF = empty
    jr z, @none
    call FmDetect
    jr nz, @none
    ld hl, SndByte
    set 7, (hl)
    ret
@none:
    ld hl, SndByte
    res 0, (hl)
    ret

; FAR_SND_SAVE: SndByte's bit 0 to the cartridge RAM
Far_SndSave:
    ld a, (SndByte)
    and 1
    or $50
    ld c, a
    push bc                          ; the byte, on the stack (work RAM: SramCopy reads it with the cartridge RAM in)
    ld hl, 0
    add hl, sp
    ld de, TITLE_SRAM + 7
    ld bc, 1
    call SramCopy
    pop bc
    ret

; Z = something answers on port $F2 as the FM unit does (all 7 tries read back; NZ = no unit): what is written to it is read back. The console's own
; ports answer there too unless its I/O chip is off for the moment ($3E bit 2; the other bits as a game that
; set them itself would: cartridge and RAM on, the rest off).
FmDetect:
    ld a, i
    push af
    di
    ld a, $AC
    out ($3E), a
    ld bc, 7 << 8                    ; B = tries, C = matches
-   ld a, b
    and 1
    ld d, a
    out ($F2), a
    in a, ($F2)
    and 7
    cp d
    jr nz, +
    inc c
+   djnz -
    ld a, $A8
    out ($3E), a
    ld a, ($C000)                    ; the unit as it was: on while the Japanese driver plays ($C000 = $20), else off
    or a
    jr z, +
    ld a, 1
+   out ($F2), a
    pop af
    jp po, +
    ei
+   ld a, c
    cp 7
    ret
.ENDS
.BANK 33 SLOT 2
.SECTION "sram_rows_33" FREE
SramLoadRows:
    SRAM_LOAD_ROWS
.ENDS

.IFDEF HAS_FONT
.SECTION "far_case" FREE
; One window row is on screen: DE = its VRAM address, the game's BC (rows, bytes) on the stack above the far
; call. Then DE on to the next row, as the code this replaces did.
Far_Row:
    push hl
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, @small
    ld a, (SmallSeen)
    or a
    jr z, @next                      ; never small: the game's rows stay as they are
    jr @fix
@small:
    ld a, 1
    ld (SmallSeen), a
@fix:
    ld hl, 10                        ; our push, the far call's two words and the two returns
    add hl, sp
    ld a, (hl)                       ; the row's bytes
    srl a
    ld b, a
    ld h, d
    ld l, e
    call FixRow
@next:
    ld hl, 64
    add hl, de
    ex de, hl
    pop hl
    ret

; a stats row is on screen (DE = its VRAM address, 12 cells or fewer of ours): DE on to the next row
Far_Row12:
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, @small
    ld a, (SmallSeen)
    or a
    jr z, @next
    jr @fix
@small:
    ld a, 1
    ld (SmallSeen), a
@fix:
    ld h, d
    ld l, e
    ld b, 12
    call FixRow
@next:
    ld hl, 64
    add hl, de
    ex de, hl
    ret

; the 24 rows of the screen (the name table's last four hold the frames' tiles), two per frame
Far_Screen:
    push bc
    push de
    push hl
    ld hl, $7800
    ld c, 24
-   push bc
    push hl
    ld b, 32
    di
    call FixRow
    ei
    pop hl
    ld de, 64
    add hl, de
    pop bc
    bit 0, c
    jr z, +
    ld a, $08
    call WaitForVInt
+   dec c
    jr nz, -
    pop hl
    pop de
    pop bc
    ret

; HL = a row's VRAM write address, B = cells; interrupts off. With LETTERS = SMALL every letter after a
; word's first becomes small (HP, MP and EP stay; "of" is all small), else small ones become capitals. Keeps DE.
FixRow:
    ld a, b
    or a
    ret z
    push de
    ld c, 0                          ; C = the word's letters before this cell
@cell:
    call ReadCell                    ; DE = tile, attribute
    call IsLetter
    jr nc, @none
    ld a, (OptByte4)
    and $03
    cp 3
    jr nz, @upper
    ld a, e
    and $06
    jr nz, @count                    ; a flipped or small one already
    ld a, d
    cp $CB
    jr c, @count
    cp $E5
    jr nc, @count
    cp $D4
    jr z, @count                     ; (J has no tile of its own among the small ones here)
    ld a, c
    or a
    jr z, @first
    call IsKeep                      ; HP, MP, EP, FM, PSG stay capitals
    jr z, @count
@lower:
    call ToSmall
    jr @count
@first:
    ld a, d
    cp $D9                           ; "OF": the O too
    jr nz, @count
    call IsOf
    jr nz, @count
    jr @lower
@upper:
    ld a, c
    or a
    jr nz, +
    ld a, d                          ; at a word's start only the other small tiles: $D4 is J there
    cp $EC
    jr c, @count
+   call ToCapital
@count:
    inc c
    jr nz, @advance
    dec c
    jr @advance
@none:
    ld c, 0
@advance:
    inc hl
    inc hl
    djnz @cell
    pop de
    ret

; Z = the letter at HL (D = its tile, C = the letters before it in the word, B = cells left, this one too) is a
; capital that stays: the P of HP, MP, EP, the M of FM, the S and the G of PSG. Keeps HL, DE, B, C.
IsKeep:
    ld a, c
    cp 2
    jr z, @third
    cp 1
    ret nz
    ld a, d
    cp $DA
    jp z, IsAcronym
    push de
    cp $D7                           ; M
    jr z, @m
    cp $DD                           ; S
    jr nz, @no
    ld a, b                          ; PSG: a P before, a G after it, then no letter
    cp 2
    jr c, @no
    ld a, -1
    call TileAt
    ld a, d
    cp $DA
    jr nz, @no
    ld a, 1
    call TileAt
    ld a, d
    cp $D1
    jr nz, @no
    ld a, 2
    call NoLetterAt
    jr @out
@m:                                  ; FM: an F before, no letter after
    ld a, -1
    call TileAt
    ld a, d
    cp $D0
    jr nz, @no
    ld a, 1
    call NoLetterAt
    jr @out
@third:                              ; PSG's G: an S, a P before, no letter after
    ld a, d
    cp $D1
    ret nz
    push de
    ld a, -1
    call TileAt
    ld a, d
    cp $DD
    jr nz, @no
    ld a, -2
    call TileAt
    ld a, d
    cp $DA
    jr nz, @no
    ld a, 1
    call NoLetterAt
    jr @out
@no:
    or 1
@out:
    pop de                           ; (the flags stay)
    ret

; D = tile, E = attribute of the cell A cells from HL (-2 to 2). Keeps HL, BC.
TileAt:
    push hl
    add a, a
    ld e, a
    add a, a                         ; the sign
    sbc a, a
    ld d, a
    add hl, de
    call ReadCell
    pop hl
    ret

; Z = the cell A cells on (1 or 2) holds no letter, or is past the row's end (B cells left). Keeps HL, BC.
NoLetterAt:
    cp b
    jr c, +
    xor a
    ret
+   call TileAt
    call IsLetter
    sbc a, a                         ; $FF = a letter
    or a
    ret

; HL = a cell's write address -> D = tile, E = attribute
ReadCell:
    ld a, l
    out ($BF), a
    ld a, h
    and $3F
    out ($BF), a
    push af
    pop af
    in a, ($BE)
    ld d, a
    push af
    pop af
    in a, ($BE)
    ld e, a
    ret

; carry = the cell DE holds a letter of the font (capital or small)
IsLetter:
    bit 0, e
    jr nz, @no                       ; frames, cursor: tiles $1xx
    ld a, d
    cp $CB
    jr c, @no
    cp $E5
    ret c                            ; A-Z
    cp $E6
    jr z, @yes
    cp $EB
    jr z, @yes
    cp $EC
    jr c, @no
@yes:
    scf
    ret
@no:
    or a
    ret

; Z = the P at HL ends a word of two letters that starts with H, M or E. Keeps HL, DE, B, C.
IsAcronym:
    ld a, b
    cp 2
    jr c, +                          ; the row's last cell
    push de
    inc hl
    inc hl
    call ReadCell
    dec hl
    dec hl
    call IsLetter
    pop de
    jr c, @no
+   push de
    dec hl
    dec hl
    call ReadCell
    inc hl
    inc hl
    ld a, d
    pop de
    cp $D2                           ; H
    ret z
    cp $D7                           ; M
    ret z
    cp $CF                           ; E
    ret
@no:
    or 1
    ret

; Z = "OF" starts at HL. Keeps HL, DE, B, C.
IsOf:
    ld a, b
    cp 2
    jr c, @no
    push de
    inc hl
    inc hl
    call ReadCell
    dec hl
    dec hl
    ld a, d
    pop de
    cp $D0                           ; F
    ret nz
    ld a, b
    cp 3
    jr c, @yes
    push de
    inc hl
    inc hl
    inc hl
    inc hl
    call ReadCell
    dec hl
    dec hl
    dec hl
    dec hl
    call IsLetter
    pop de
    jr c, @no
@yes:
    xor a
    ret
@no:
    or 1
    ret

; the capital D at HL (attribute E) -> its small letter (LowerWords). Keeps HL, B, C.
ToSmall:
    push hl
    ld a, d
    sub $CB
    add a, a
    ld l, a
    ld h, 0
    push de
    ld de, LowerWords
    add hl, de
    pop de
    ld a, e
    and $FD
    ld e, a
    ld d, (hl)
    inc hl
    ld a, (hl)
    and $02                          ; d and q are b and p mirrored
    or e
    ld e, a
    pop hl
    jp WriteCell

; the small letter DE at HL -> its capital (the word of LowerWords it is). Keeps HL, B, C.
ToCapital:
    push hl
    push bc
    ld hl, LowerWords
    ld b, 26
    ld c, $CB
@letter:
    ld a, (hl)
    inc hl
    cp d
    jr nz, +
    ld a, (hl)
    bit 0, a
    jr nz, +                         ; (j: a tile of its own)
    xor e
    and $02
    jr z, @found
+   inc hl
    inc c
    djnz @letter
    pop bc
    pop hl
    ret
@found:
    ld d, c
    ld a, e
    and $FD
    ld e, a
    pop bc
    pop hl
    jp WriteCell

; D = tile, E = attribute to the cell at HL. Keeps them.
WriteCell:
    ld a, l
    out ($BF), a
    ld a, h
    out ($BF), a
    push af
    pop af
    ld a, d
    out ($BE), a
    push af
    pop af
    ld a, e
    out ($BE), a
    ret
.ENDS

.SECTION "far_lowercase" FREE
LoadLowerTail:                       ; the last 20 of the tiles below ($EC-$FF: MINI MAP had its symbols there); keeps BC
    push bc
    ld hl, LowerFont + 44 * 32
    ld de, $5800 + 44 * 32
    ld b, 20
    jr +
LoadLowerFont:                       ; the 64 tiles $C0-$FF; keeps BC
    push bc
    ld hl, LowerFont
    ld de, $5800
    ld b, 64
+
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
    pop bc
    ret

; LABEL_33D6's two tiles: the character CharCode, from HL; DE = VRAM; interrupts off. Keeps HL.
Far_Char:
    push hl
    push de
    call TextFix                     ; (BUG FIXES: may change CharCode)
    ld a, (CharCode)
    sub $20
    add a, a
    ld e, a
    ld d, 0
    push hl
    ld hl, NameTiles
    add hl, de
    ld b, (hl)                       ; the row above
    inc hl
    ld c, (hl)                       ; the letter
    pop hl
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, @lower
    ld l, c
    ld h, $10
    push hl
    ld l, b
    push hl
    jr @write
@lower:
    call LowerLetter                 ; HL = the letter row's word
    push hl
    ld a, b
    call TileWord
    push hl
@write:
    pop bc                           ; the upper word
    pop hl                           ; the letter word
    pop de
    push hl
    ld h, b
    ld l, c
    rst SetVramWrite
    call PutWord
    call NextRow
    rst SetVramWrite
    pop hl
    call PutWord
    pop hl
    ret

; BUG FIXES: Nero's speech ends a sentence on a quoted name as "ODIN." (bank 2); the script writes a
; quoted word and its period as "NO". elsewhere, so the two characters change places. HL = the source.
.DEFINE OdinPeriod $B591             ; the '.' in "ODIN." ; the '"' follows
TextFix:
    ld a, (OptByte2)
    and OPT_FIXES
    ret z
    ld a, (CharBank)
    cp 2
    ret nz
    ld a, h
    cp >OdinPeriod
    ret nz
    ld a, l
    cp <OdinPeriod
    ld a, '"'
    jr z, +
    ld a, l
    cp <(OdinPeriod + 1)
    ret nz
    ld a, '.'
+   ld (CharCode), a
    ret

; HL = the source, C = the game's tile of the letter row -> HL = the name-table word; keeps BC
LowerLetter:
    ld a, (CharCode)
    sub 'A'
    cp 26
    jr nc, @other
    call IsCapital
    ld (LastSrc), hl
    ld a, (CapState)                 ; (keeps the carry)
    ld a, 0
    ld (CapState), a
    jr c, @asIs
    ld a, (CharCode)
    sub 'A'
    add a, a
    ld e, a
    ld d, 0
    ld hl, LowerWords
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    bit 0, h                         ; tile $1xx: one of the extra ones (j)
    ret z
    jp LoadExtra
@other:
    ld (LastSrc), hl
    ld a, (CharCode)
    cp '.'
    jr z, @sentence
    cp '!'
    jr z, @sentence
    cp '?'
    jr z, @sentence
    cp ' '
    jr z, @word
    sub '0'
    cp 10
    jr nc, @asIs                     ; quotes, commas ...: as before
    xor a
    ld (CapState), a
    jr @asIs
@sentence:
    ld a, 3
    ld (CapState), a
    jr @asIs
@word:
    ld a, (CapState)
    or 2
    ld (CapState), a
@asIs:
    ld a, c
    jp TileWord

; HL = the source of a letter -> carry = a capital; keeps BC, HL
IsCapital:
    ld a, (CapState)
    rrca
    ret c                            ; a sentence starts
    ld a, h
    cp $80
    jr c, @name
    cp $C0
    jr nc, @name
    ld de, CapMap
    ld a, (CharBank)
    cp 2
    jr z, +
    ld de, CapMap + $800
    cp 3
    jr z, +
    ld de, CapMap + $1000
    cp 12
    jr nz, @no
+   push hl
    ld a, h
    and $3F
    ld h, a
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    add hl, de
    ld d, (hl)
    pop hl
    ld a, l
    and 7
    inc a
    ld e, a
    ld a, d
-   rrca                             ; bit (address & 7) -> carry
    dec e
    jr nz, -
    ret
@name:                               ; a character, item or enemy name: each word
    ld a, (CapState)
    and 2
    jr nz, @yes
    push hl
    ld de, (LastSrc)
    inc de
    or a
    sbc hl, de
    pop hl
    jr nz, @yes                      ; not the character after the last one: a name starts
@no:
    or a
    ret
@yes:
    scf
    ret

; A = a tile of the game's font -> HL = its word here: J ; " live in the extra tiles; keeps BC, DE
TileWord:
    ld l, $A0
    cp $D4
    jr z, LoadExtra1
    ld l, $A2
    cp $E6
    jr z, LoadExtra1
    ld l, $A3
    cp $EB
    jr z, LoadExtra1
    ld l, a
    ld h, $10
    ret
LoadExtra1:
    ld h, $11
; HL = the word of an extra tile ($11A0-$11A3): its 32 bytes into VRAM (interrupts off); keeps all but A
LoadExtra:
    push bc
    push de
    push hl
    ld a, l
    sub $A0
    rrca
    rrca
    rrca                             ; x 32
    ld e, a
    ld d, 0
    ld hl, OverFont
    add hl, de
    ld de, $4000 + $1A0 * 32
    add a, e
    ld e, a
    rst SetVramWrite
    ld bc, $20BE
-   outi
    jr nz, -                         ; (28 cycles a byte: safe with the display on)
    pop hl
    pop de
    pop bc
    ret

; PutName in LOWERCASE: a capital at the start of each word. B, C, HL as PutName's; keeps DE
PutNameLower:
    ld a, (CapState)                 ; the message's: a list drawn between two sentences keeps it
    push af
    ld a, 2
    ld (CapState), a
@next:
    ld a, (hl)
    cp $65
    jr z, @blank
    inc hl
    jr +
@blank:
    ld a, $20
+   push hl
    push de
    ld d, a                          ; D = the character
    sub $20
    add a, a
    add a, c
    ld e, a
    push de
    ld d, 0
    ld hl, NameTiles
    add hl, de
    ld a, (hl)                       ; the game's tile
    pop de
    ld l, a
    ld h, $10
    bit 0, c
    jr z, @put                       ; the row above: as the game's
    ld a, d
    sub 'A'
    cp 26
    jr nc, @put
    ld e, a
    ld a, (CapState)
    and 2
    jr nz, @put
    ld a, e
    add a, a
    ld e, a
    ld a, d                          ; (the character, for the state below)
    ld d, 0
    ld hl, LowerWords
    add hl, de
    ld d, a
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
@put:
    call PutWord
    ld a, d
    cp ' '
    ld a, 2
    jr z, +
    ld a, d
    cp '.'
    ld a, 2
    jr z, +
    xor a
+   ld (CapState), a
    pop de
    pop hl
    djnz @next
    pop af
    ld (CapState), a
    ret

; the save slots' window (LABEL_39B1): as the game's, then a J in a name from its own tile
Far_SaveList:
    ld hl, $8100
    ld de, $786E
    ld bc, $0C12
    call SramLoadRows
    ld a, (OptByte4)
    and $03
    cp 3
    ret nz
    ld hl, $8100
    ld de, $786E
    ld b, 12
@row:
    push bc
    push hl
    push de
    ld de, StatRow
    ld bc, 18
    call SramCopy
    pop de
    push de
    ld hl, StatRow
    ld b, 9
@cell:
    ld a, (hl)
    inc hl
    cp $D4
    jr nz, @skip
    ld a, (hl)
    cp $10
    jr nz, @skip
    push hl
    di
    ld hl, $11A0
    call LoadExtra
    rst SetVramWrite
    call PutWord
    ei
    pop hl
@skip:
    inc hl
    inc de
    inc de
    djnz @cell
    pop de
    call NextRow
    pop hl
    ld bc, 18
    add hl, bc
    pop bc
    djnz @row
    ret
.ENDS
.ENDIF


.BANK 33 SLOT 2
.SECTION "far_buildview" FREE
Far_BuildView:
    ld hl, Inventory
    ld de, ViewIds
    ld bc, 24
    ldir
    ld a, (OptByte5)
    and SORT_MASK
    ret z
    push ix
    ld ix, RankType
    cp SORT_TYPE
    jr z, +
    ld ix, RankName
    ld a, (OptByte5)
    and WORDS_BIT
    jr z, +
    ld ix, RankNameFull
+   ld b, 1                          ; insertion sort: B = the entry to place
@next:
    ld a, (InventoryCount)
    ld c, a
    ld a, b
    cp c
    jr nc, @done
    ld e, b
    ld d, 0
    ld hl, ViewIds
    add hl, de
    ld a, (hl)
    push af                          ; the item
    call Rank
    ld c, a                          ; C = its rank
    ld a, b                          ; D = entries before it still to look at
    ld d, a
@back:
    dec hl
    ld a, (hl)
    call Rank
    cp c
    jr z, @here                      ; the same item: keep the order
    jr c, @here
    ld a, (hl)
    inc hl
    ld (hl), a
    dec hl
    dec d
    jr nz, @back
    dec hl
@here:
    inc hl
    pop af
    ld (hl), a
    inc b
    jr @next
@done:
    pop ix
    ret

Rank:                                ; A = item -> its rank (IX = the table); keeps HL, BC, D
    push ix
    push de
    ld e, a
    ld d, 0
    add ix, de
    ld a, (ix+0)
    pop de
    pop ix
    ret
.ENDS

.BANK 33 SLOT 2
.SECTION "far_itemname" FREE
; the item's name at the start of RowBuf's text (the game's 8 letters, or FULL WORDS' 15). Letters, space
; and "." only; the lower case "e" ends a name.
Far_AddName:                        ; B = the item (Stub_Far keeps B, DE and HL)
    ld a, b
    ld e, a
    ld d, 0
    ld h, d
    ld l, e
    add hl, hl
    add hl, hl
    add hl, hl                       ; x 8
    ld bc, ItemNames
    ld a, (OptByte5)
    and WORDS_BIT
    ld a, 8
    jr z, +
    add hl, hl                       ; x 16
    ld bc, LongItems
    ld a, NAME_LEN
+   add hl, bc
    ld b, a
    ld de, RowBuf + 2 * 2
@char:
    ld a, (hl)
    inc hl
    cp $65
    ret z
    ld c, $C0                        ; a space
    cp $20
    jr z, +
    ld c, $E7                        ; "."
    cp $2E
    jr z, +
    add a, $8A                       ; "A" -> $CB
    ld c, a
+   ld a, c
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    inc de
    djnz @char
    ret
.ENDS

; --- bank 33: the rest (from NameDispatch: FAR_SCALE and up) ---------------------------------------
.BANK 33 SLOT 2
.SECTION "far_late" FREE
LateDispatch:
.IFDEF HAS_FONT
    cp FAR_CHAR
    jp z, Far_Char
    cp FAR_SAVE_LIST
    jp z, Far_SaveList
.ENDIF
    cp FAR_APPLY
    jp z, TitleToGame
    cp FAR_SCALE
    jr z, Far_Scale
    cp FAR_EXP_CAP
    jr z, Far_ExpCap
    cp FAR_NEW_GAME
    jr z, Far_NewGame
    cp FAR_LOADED
    jr z, Far_Loaded
    jp Far_TitleDraw

; BATTLES: B = the chance of a battle (x / 256) -> A. DOUBLE = x 2, 255 at most; NONE = 0; HALF =
; (chance + 1) / 2 (255 -> 128); as the PC option at 200 / 0 / 50 %, rounded the same way.
Far_Scale:
    ld a, (OptByte0)
    rlca
    rlca
    and $03                          ; bits 6-7
    jr z, @normal
    dec a
    jr z, @double
    dec a
    jr z, @none
    ld a, b
    add a, 1
    rra
    ret
@double:
    ld a, b
    add a, a
    ret nc
    ld a, $FF
    ret
@none:
    xor a
    ret
@normal:
    ld a, b
    ret

; an EXP sum over 65535: HL = 65535 (the game's value); carry = NORMAL
Far_ExpCap:
    ld hl, $FFFF
    ld a, (OptByte0)
    rrca
    ccf
    ret

Far_NewGame:                         ; LABEL_5E8 has cleared the save block
    ld a, FAR_MAP_NEW
    call Stub_Far
    ld a, FAR_SND_LOAD
    call Stub_Far
    call TitleToGame
    ld a, $08                        ; GameMode_LoadMap, as the game
    ld (GameMode), a
    ret

; a save has been loaded: every option byte 0 (an original save, or a NORMAL one) = the start screen's
; settings; else it is a Plus save (also one from before GAME) and keeps its own, as PLUS. Then the game's
; ld a,($C316) ; cp $0B.
Far_Loaded:
    ld a, FAR_MAP_LOAD               ; (first: it compares the block as saved)
    call Stub_Far
    ld a, FAR_SND_LOAD
    call Stub_Far
    ld hl, OptByte0
    ld b, 6
    xor a
-   or (hl)
    inc hl
    djnz -
    jr nz, +
    call TitleToGame
    jr ++
+   ld hl, OptByte0
    set 0, (hl)
++  ld a, ($C316)
    cp $0B
    ret

; the start screen's settings -> OptByte0-5: all 0 for NORMAL or when none are kept
TitleToGame:
    ld hl, TITLE_SRAM
    ld de, TitleBuf
    ld bc, 7
    call SramCopy
    ld hl, TitleBuf
    TITLE_SUM
    ld hl, TitleBuf + 6
    cp (hl)
    jr nz, @off
    ld a, (TitleBuf)
    rrca
    jr nc, @off
    ld hl, TitleBuf
    ld de, OptByte0
    ld bc, 6
    ldir
    ret
@off:
    ld hl, OptByte0
    ld b, 6
    xor a
-   ld (hl), a
    inc hl
    djnz -
    ret

; GameMode_LoadIntro, display off and interrupts off: the game's three instructions, then our tiles ($100
; and up: nothing uses them on the start screen) and the name table's OPTIONS entry and bottom line
.DEFINE TAG_COLOR 3                  ; "(C) PLUS 2026": a color of the start screen's palette 0 ...
.DEFINE TAG_PAL   $00                ; ... (or $08: palette 1, as "(C) SEGA 1988")
.DEFINE TAG_ATTR  $01 | TAG_PAL      ; (tiles $100-)
.DEFINE TitleNames $D000             ; the start screen's name table, unpacked by LABEL_6B62
Far_TitleDraw:
    ld a, FAR_SND_LOAD
    call Stub_Far
    xor a
    ld ($C304), a
    ld ($C300), a
    ld hl, TitleGlyphs
    ld de, $4000 | ($100 * 32)
    ld b, (TitleCopies - TitleGlyphs) / 9
-   push bc
    ld c, (hl)
    inc hl
    call PutGlyph
    pop bc
    djnz -
    ld b, 3                          ; the start screen's own (C), S and U in the line's color
-   push bc
    ld a, (hl)
    inc hl
    push hl
    call ReadMask
    ld hl, RowBuf
    ld c, TAG_COLOR
    call PutGlyph
    pop hl
    pop bc
    djnz -
    ld de, TitleNames + 20 * 64 + 10 * 2    ; (the frame interrupt copies the buffer to the screen)
    ld hl, TitleOptionsRow
    ld bc, 7 * 2
    ldir
    ld de, TitleNames + 22 * 64 + 2 * 2
    ld bc, 23 * 2
    ldir
.IFDEF HAS_FONT
    call TitleFont
.ENDIF
    ret

.IFDEF HAS_FONT
; with FONT = PRISTINE or POLARIS kept for the start screen (and GAME = PLUS, as for a New Game), START,
; CONTINUE and OPTIONS are drawn in those letters, one tile per cell from $109; else the title's own stay
TitleFont:
    ld hl, TITLE_SRAM
    ld de, TitleBuf
    ld bc, 7
    call SramCopy
    ld hl, TitleBuf
    TITLE_SUM
    ld hl, TitleBuf + 6
    cp (hl)
    ret nz
    ld a, (TitleBuf)
    rrca
    ret nc
    ld a, (TitleBuf + 4)             ; OptByte4: FONT
    and $03
    ret z
    ld hl, TitleWords - 20 * 8
    ld de, 20 * 8
-   add hl, de
    dec a
    jr nz, -
    ld de, $4000 | ($109 * 32)
    ld b, 20
-   push bc
    ld c, 2                          ; the color of the title's own letters
    call PutGlyph
    pop bc
    djnz -
    ld de, TitleNames + 16 * 64 + 10 * 2
    ld a, $09                        ; tile $109
    ld b, 5                          ; START
    call @word
    ld de, TitleNames + 18 * 64 + 10 * 2
    ld b, 8                          ; CONTINUE
    call @word
    ld de, TitleNames + 20 * 64 + 10 * 2
    ld b, 7                          ; OPTIONS
@word:                               ; B cells from DE: tiles $100 + A and up
-   ld (de), a
    inc de
    inc a
    ld l, a
    ld a, $01
    ld (de), a
    inc de
    ld a, l
    djnz -
    ret
.ENDIF

PutGlyph:                            ; HL = 8 rows of pixels, C = their color: one tile at VRAM DE; DE += 32
    rst $08
    ld b, 8
@row:
    push bc
    ld a, (hl)
    inc hl
    push de
    ld d, a
    ld b, 4
@plane:
    xor a
    rrc c
    jr nc, +
    ld a, d
+   out ($BE), a
    djnz @plane
    pop de
    pop bc
    djnz @row
    push hl
    ld hl, 32
    add hl, de
    ex de, hl
    pop hl
    ret

ReadMask:                            ; tile A's letter pixels (color 2 = plane 1) -> RowBuf; keeps DE
    push de
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ex de, hl
    rst $08                          ; (a read address: bits 14-15 clear)
    ld hl, RowBuf
    ld b, 8
-   in a, ($BE)
    in a, ($BE)
    ld (hl), a
    inc hl
    in a, ($BE)
    in a, ($BE)
    djnz -
    pop de
    ret

; our letters in the start screen's style (7 rows, 2-pixel strokes): the color, then 8 rows
TitleGlyphs:
    .DB 2,         $FC, $C6, $C6, $FC, $C0, $C0, $C0, $00   ; $100 P (OPTIONS)
    .DB TAG_COLOR, $FC, $C6, $C6, $FC, $C0, $C0, $C0, $00   ; $101 P
    .DB TAG_COLOR, $C0, $C0, $C0, $C0, $C0, $C0, $FE, $00   ; $102 L
    .DB TAG_COLOR, $3C, $66, $06, $1C, $30, $60, $7E, $00   ; $103 2
    .DB TAG_COLOR, $3C, $66, $66, $66, $66, $66, $3C, $00   ; $104 0
    .DB TAG_COLOR, $3C, $66, $60, $7C, $66, $66, $3C, $00   ; $105 6
TitleCopies:
    .DB $CB, $C1, $F2                                        ; $106 (C), $107 S, $108 U
TxtMesetaTiles:                      ; FULL WORDS: the item list's money row (the game's MST)
    .DB $D7, $CF, $DD, $CF, $DE, $CB
TitleOptionsRow:                     ; row 20, columns 10-16: OPTIONS under CONTINUE
    .DB $C6, 0, $00, 1, $C2, 0, $C8, 0, $C6, 0, $C7, 0, $C1, 0
TitleBottomRow:                      ; row 22, columns 2-24: (C) SEGA 1988  (C) PLUS 2026
    .DB $CB, $08, 0, 0, $C1, $08, $CC, $08, $CD, $08, $C3, $08, 0, 0, $CE, $08, $FC, $08, $FD, $08, $FD, $08
    .DB 0, 0
    .DB $06, TAG_ATTR, 0, 0, $01, TAG_ATTR, $02, TAG_ATTR, $08, TAG_ATTR, $07, TAG_ATTR, 0, 0
    .DB $03, TAG_ATTR, $04, TAG_ATTR, $03, TAG_ATTR, $05, TAG_ATTR
.ENDS

