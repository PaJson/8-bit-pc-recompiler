; Phantasy Star Plus: the start screen: START / CONTINUE / OPTIONS.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; =================================================================================================
; The start screen: START / CONTINUE / OPTIONS. OPTIONS opens our OPTIONS window on a screen of its own
; (as CONTINUE's questions: the game's letters and frames on black), with GAME (NORMAL / PLUS) at the top
; of its first page; the settings go to the cartridge RAM (TITLE_SRAM), and the start screen comes again.
; =================================================================================================
; the check byte of the six bytes at HL (A = TITLE_CHECK + their sum)
.MACRO TITLE_SUM
    push hl
    push bc
    ld b, 6
    ld a, TITLE_CHECK
-   add a, (hl)
    inc hl
    djnz -
    pop bc
    pop hl
.ENDM

.BANK 32 SLOT 2
.SECTION "far_title_menu" FREE
Far_TitleMenu:
    ld a, 2
    ld (OptionTotal), a
    call CheckOptionSelect
    cp 2
    ret c                            ; START, CONTINUE: the game's own way
    ld a, $DA                        ; the driver's "stop all": our window is silent but for its effects (the
    ld ($C004), a                    ; start screen loads again after it, with its music)
    call FadeOut2
    di
    call ClearNames
    ei
    ld hl, GameFontCopy
    ld de, $5800
    call LoadTiles
    ld hl, FrameTilesCopy
    ld de, FrameTilesVram
    call LoadTiles
    ld hl, TITLE_SRAM                ; the settings: as kept, or all off
    ld de, TitleBuf
    ld bc, 7
    call SramCopy
    ld hl, TitleBuf
    TITLE_SUM
    ld de, TitleBuf + 6
    ex de, hl
    cp (hl)
    ex de, hl
    ld de, OptByte0
    ld bc, 6
    jr nz, +
    ldir
    jr ++
+   ld b, 6
    xor a
-   ld (de), a
    inc de
    djnz -
++
.IFDEF HAS_FONT
    ld a, (OptByte4)                 ; the letters chosen
    and $03
    call nz, ShowFont
.ENDIF
    call FadeInScreen
    xor a
    ld (SndTestSong), a              ; SOUND TEST: SONG 01, EFFECT 01
    ld (SndTestEff), a
    inc a
    ld (TitleCtx), a
    call OptionsMenu
    xor a
    ld (TitleCtx), a
    ld a, $DA                        ; a test sound must not play on into the start screen
    ld ($C004), a
    ld hl, OptByte0                  ; kept for the next start (and the next power-on)
    ld de, TitleBuf
    ld bc, 6
    ldir
    ld hl, TitleBuf
    TITLE_SUM
    ld (TitleBuf + 6), a
    ld hl, TitleBuf
    ld de, TITLE_SRAM
    ld bc, 7
    call SramCopy
    call FadeOut2
    ld a, 2                          ; GameMode_LoadIntro: the start screen again
    ld (GameMode), a
    ld a, $FF
    ret
.ENDS

