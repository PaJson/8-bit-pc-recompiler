; Golden Axe Warrior Plus - our own ROM patch of "Golden Axe Warrior".
; Built by Tools/sms/gaw_build_patch.py from the user's ROM (No-Intro CRC32 C7DED988), padded to
; 512 KB and used as the background image: only what is written here changes.
;
; What it adds: a start screen with GAME = NORMAL / PLUS, and with PLUS the game's pause box gets a
; menu (MAP, OPTIONS). The entries do nothing yet: the menu, the title's OPTIONS page and the room
; for the rest (banks 16-31) are the first step. ROM facts: Docs/notes/golden-axe-warrior.md and
; RESEARCH.md.
;
; Title: "(C) PLUS 2026" below "(C) SEGA 1991"; the NEW GAME / LOAD DATA box gets OPTIONS: GAME
; (NORMAL = the game as released, PLUS), WALK SPEED (X1, X2, X4) and SET DEFAULTS. A new game takes
; the title's settings, a save keeps its own (one without any, such as an original save, takes the
; title's). With PLUS, WALK SPEED is also in the pause box's OPTIONS.
;
; Memory: WalkSpeed = $C0CA and GamePlus = $C0CB, in the saved block ($C0B0-$C2FF), never named by
; the game. Battery RAM $9F00 = the title's settings (bit 0 GAME, bits 1-2 WALK SPEED), $9F01 = its
; check byte (xor $A5); the game's saves end below $92D6.

.MEMORYMAP
    DEFAULTSLOT 0
    SLOTSIZE $4000
    SLOT 0 $0000
    SLOT 1 $4000
    SLOT 2 $8000
.ENDME

.ROMBANKSIZE $4000
.ROMBANKS 32
.EMPTYFILL $FF

.BACKGROUND "background.sms"     ; written by gaw_build_patch.py into the build folder
.UNBACKGROUND $40000 $7FFFF      ; banks 16-31: free for our sections
.UNBACKGROUND $07B33 $07CFF      ; bank 1: part of the original $00 padding before the header

; The original header values (checksum range aside), size code $1 = 512 KB.
.SMSHEADER
    PRODUCTCODE $05, $75, $0
    VERSION $0
    REGIONCODE 4
    RESERVEDSPACE $20, $20
    ROMSIZE 1
    CHECKSUMSIZE 512*1024
.ENDSMS

; ---- the game's routines and RAM ----
.DEFINE WaitVbl     $0B95        ; wait one frame (keeps every register)
.DEFINE ShowTiles   $229C        ; waits a frame, copies the name table shadow ($D600) to the screen
.DEFINE PadNew      $C021        ; bits: 0 up, 1 down, 2 left, 3 right, 4 button 1, 5 button 2
.DEFINE PauseNew    $C023        ; not 0 = PAUSE was just pressed
.DEFINE Shadow      $D600        ; name table shadow, 64 bytes a row
.DEFINE PrintText   $0812        ; HL = text, DE = where in the shadow (maps bank 3 in slot 2!)
.DEFINE DrawBox     $0877        ; DE = its corner in the shadow, B = width, C = height
.DEFINE CopyShadow  $0914        ; the shadow -> the screen (display off)
.DEFINE WaitShow    $20F5        ; wait one frame, then the shadow -> the screen (keeps every register)
.DEFINE FadeIn      $0AA4
.DEFINE FadeOut     $0B53        ; ... and the screen is cleared
.DEFINE MenuPalette $1DEB        ; the sprite palette (the menu's colors) into the fade's target
.DEFINE SramOn      $0444        ; the battery RAM over slot 2 (interrupts off)
.DEFINE SramOff     $043A        ; ... and off (interrupts on)
.DEFINE Sound       $DE08
.DEFINE State       $C01D
.DEFINE LastSlot    $C036        ; 0 = no saved game
.DEFINE GamePlus    $C0CB
.DEFINE WalkSpeed   $C0CA        ; 0 = X1 (the game's), 1 = X2, 2 = X4
.DEFINE WalkStep    $C069        ; the game's: where this step's velocities are (4 bytes a direction)
.DEFINE SramTitle   $9F00
.DEFINE OwnColour   $0982        ; the title menu's cursor (name table word)
.DEFINE Inside      $18FF        ; an empty cell inside a box
.DEFINE Outside     $01FA        ; an empty cell of the black screen
.DEFINE TagTile     $A0          ; 256 + $A0 ..: 8 tiles no phase of the title uses (the logo has $140-$17D)

; the pause box: the game has loaded its font at tiles $D0-$FF (A = $D0, '-' = $FE, space = $FF)
.DEFINE T_SPACE     $FF
.DEFINE T_CURSOR    $EE          ; the small sword
.DEFINE T_ATTR      $08          ; the text's colours (sprite palette)
.DEFINE ROW_TITLE   20
.DEFINE ROW_MENU    22
.DEFINE COL_MAP     10
.DEFINE COL_OPTIONS 18
; The chosen entry (0 MAP, 1 OPTIONS) is kept in B: the frame wait and the screen copy keep every
; register, so the menu needs no RAM of the game's.

.ASCIITABLE
MAP "A" TO "Z" = $D0
MAP "0" TO "9" = $F0
MAP "-" = $FE
MAP " " = $FF
MAP "?" = $ED
.ENDA

; =============================================================================================
; hook sites: state 2 (the pause screen, $00F4)

.BANK 0 SLOT 0
.ORGA $00F7                      ; was ld hl,$012D / ld de,$DB58 / call $0812 (print "- PAUSE -")
.SECTION "hook_pause_draw" OVERWRITE
    call Hook_PauseDraw
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS
.ORGA $010B                      ; was - : call $0B95 / ld a,($C023) / or a / jr z,- (until PAUSE)
.SECTION "hook_pause_loop" OVERWRITE
    call Hook_PauseLoop
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS

.ORGA $14C3                      ; title picture, before it is shown: was ld hl,$D600
.SECTION "hook_title_tag" OVERWRITE
    call Hook_TitleTag
.ENDS
.BANK 0 SLOT 0
.ORGA $1509                      ; NEW GAME / LOAD DATA: the box, its text and its loop, to $1570
.SECTION "hook_title_menu" OVERWRITE
    jp Hook_TitleMenu
.ENDS
.ORGA $1601                      ; a save was loaded into $C0B0: was call $043A (battery RAM off)
.SECTION "hook_loaded" OVERWRITE
    call Hook_Loaded
.ENDS
.ORGA $2463                      ; New Game: was call $1C97
.SECTION "hook_new_game" OVERWRITE
    call Hook_NewGame
.ENDS

; =============================================================================================
; stubs (bank 1). The box's code runs from bank 16; the game maps its own banks again itself.
.BANK 1 SLOT 1
.ORGA $7B33
.SECTION "gawplus_stubs" FORCE
Hook_PauseDraw:
    ld a,(GamePlus)
    or a
    jr nz,+
    ld hl,$012D                  ; NORMAL: the game's "- PAUSE -"
    ld de,$DB58
    jp PrintText
+:  ld a,16
    ld ($FFFF),a
    jp PauseDraw
Hook_PauseLoop:
    ld a,(GamePlus)
    or a
    jr nz,+
-:  call WaitVbl                 ; NORMAL: until PAUSE, as the game
    ld a,(PauseNew)
    or a
    jr z,-
    ret
+:  ld a,16
    ld ($FFFF),a
    jp PauseLoop
Hook_TitleTag:
    ld a,16
    ld ($FFFF),a
    call TagDraw
    ld a,7                       ; the title's bank again (its palette)
    ld ($FFFF),a
    ld hl,$D600
    ret
Hook_TitleMenu:
    ld a,16
    ld ($FFFF),a
    jp TitleMenu
TitleExitNew:                    ; NEW GAME: the name entry
    ld a,3                       ; (as the game left it)
    ld ($FFFF),a
    ld a,$12
    ld (State),a
    ret
TitleExitMenu:                   ; back from OPTIONS: the title menu from its start
    ld a,3
    ld ($FFFF),a
    jp $14ED
TitleExitLoad:                   ; LOAD DATA: the slot menu
    ld a,3
    ld ($FFFF),a
    jp $1571
ReadTitle:                       ; -> A = the title's settings (0 = NORMAL, also when none is kept)
    push bc
    call SramOn
    ld a,(SramTitle)
    ld b,a
    ld a,(SramTitle+1)
    ld c,a
    call SramOff
    ld a,b
    xor $A5
    cp c
    ld a,0
    jr nz,+
    ld a,b
    and 7
+:  pop bc
    ret
WriteTitle:                      ; A = the settings
    push bc
    ld b,a
    call SramOn
    ld a,b
    ld (SramTitle),a
    xor $A5
    ld (SramTitle+1),a
    call SramOff
    pop bc
    ret
Hook_NewGame:
    call $1C97
    push af
    call ApplyTitle
    pop af
    ret
Hook_Loaded:                     ; a save without settings takes the title's
    call SramOff
    ld a,(GamePlus)
    or a
    ret nz
    jp ApplyTitle
.ENDS

; =============================================================================================
; WALK SPEED. A step is 8 pixels: the hero's +4 = its frames (by terrain, $33DB / $3441), then 4
; velocities (8.8, a direction each). Faster = half or a quarter of the frames (rounded up) with the
; velocities for that count, so a step stays 8 pixels and he stays on the grid doors need.
.BANK 0 SLOT 0
.ORGA $32F7                      ; was ld a,(hl) / ld (ix+4),a / inc hl / ld ($C069),hl
.SECTION "hook_walk" OVERWRITE
    call Hook_Walk
    nop
    nop
    nop
    nop
    nop
.ENDS

.BANK 1 SLOT 1
.ORGA $7C00
.SECTION "gawplus_walk" FORCE
Hook_Walk:                       ; HL = the terrain's row; D (the direction) is kept
    ld a,(WalkSpeed)
    or a
    jr z,@game
    ld b,a
    ld a,(GamePlus)
    or a
    jr z,@game
    ld a,(hl)
-:  inc a
    srl a
    djnz -
    ld (ix+4),a
    dec a
    add a,a
    add a,a
    add a,a
    add a,a
    ld c,a
    ld b,0
    ld hl,WalkTab
    add hl,bc
    ld (WalkStep),hl
    ret
@game:
    ld a,(hl)
    ld (ix+4),a
    inc hl
    ld (WalkStep),hl
    ret
; up, down, left, right (Y word, X word) for a step of 1 .. 6 frames
.MACRO VELOCITIES ARGS DOWN, UP
    .dw UP, 0, DOWN, 0, 0, UP, 0, DOWN
.ENDM
WalkTab:
    VELOCITIES 2048, $10000-2048
    VELOCITIES 1024, $10000-1024
    VELOCITIES 683,  $10000-682
    VELOCITIES 512,  $10000-512
    VELOCITIES 410,  $10000-409
    VELOCITIES 342,  $10000-341
ApplyTitle:                      ; the title's settings into the game (NORMAL: all off)
    push bc
    call ReadTitle
    ld b,a
    and 1
    ld (GamePlus),a
    jr z,+
    ld a,b
    srl a
    and 3
+:  ld (WalkSpeed),a
    pop bc
    ret
.ENDS

; =============================================================================================
; bank 16
.BANK 16 SLOT 2
.ORGA $8000
.SECTION "gawplus_code" FORCE
PlusMark:                        ; bank 16, offset 0: how a program knows this ROM
    .db "GOLDEN AXE WARRIOR PLUS", 0, 1

; HL = text ending in $00, DE = where in the shadow
PutText:
    ld a,(hl)
    inc hl
    or a
    ret z
    ld (de),a
    inc de
    ld a,T_ATTR
    ld (de),a
    inc de
    jr PutText

PauseDraw:
    ld b,0
    ld hl,StrPause
    ld de,Shadow+ROW_TITLE*64+12*2
    call PutText
    ld hl,StrMap
    ld de,Shadow+ROW_MENU*64+COL_MAP*2
    call PutText
    ld hl,StrOptions
    ld de,Shadow+ROW_MENU*64+COL_OPTIONS*2
    call PutText
    ; fall through
Cursor:                          ; the sword before the chosen entry (B)
    ld a,b
    or a
    ld a,T_CURSOR
    jr z,+
    ld a,T_SPACE
+:  ld (Shadow+ROW_MENU*64+(COL_MAP-2)*2),a
    ld a,b
    or a
    ld a,T_CURSOR
    jr nz,+
    ld a,T_SPACE
+:  ld (Shadow+ROW_MENU*64+(COL_OPTIONS-2)*2),a
    ld a,T_ATTR
    ld (Shadow+ROW_MENU*64+(COL_MAP-2)*2+1),a
    ld (Shadow+ROW_MENU*64+(COL_OPTIONS-2)*2+1),a
    ret

PauseLoop:                       ; until PAUSE or button 1
    ld b,0                       ; the cursor (on MAP, as PauseDraw shows it)
-:  call WaitVbl
    ld a,(PauseNew)
    or a
    ret nz
    ld a,(PadNew)
    bit 4,a
    ret nz
    bit 5,a                      ; button 2: choose (MAP does nothing yet)
    jr nz,@choose
    and $0F                      ; any direction: the other entry
    jr z,-
    ld a,b
    xor 1
    ld b,a
--: call Cursor
    call ShowTiles
    jr -
@choose:
    ld a,b
    or a
    jr z,-
    ld a,$AB
    ld (Sound),a
    ; OPTIONS: WALK SPEED in the box; left / right / button 2 change it, button 1 goes back
    call PauseSpeed
---:call WaitVbl
    ld a,(PauseNew)
    or a
    ret nz
    ld a,(PadNew)
    ld e,a
    bit 4,e
    jr nz,@back
    and $2C
    jr z,---
    ld a,(WalkSpeed)
    bit 2,e
    jr nz,@left
    inc a
    cp 3
    jr c,+
    xor a
    jr +
@left:
    dec a
    cp $FF
    jr nz,+
    ld a,2
+:  ld (WalkSpeed),a
    ld a,$95
    ld (Sound),a
    call PauseSpeed
    jr ---
@back:
    ld a,$AB
    ld (Sound),a
    call PauseClear
    call PauseDraw
    ld b,1
    jr --

PauseSpeed:                      ; the box with the WALK SPEED line
    call PauseClear
    ld hl,StrOptions
    ld de,Shadow+ROW_TITLE*64+12*2
    call PutText
    ld hl,StrWalk
    ld de,Shadow+ROW_MENU*64+9*2
    call PutText
    ld a,(WalkSpeed)
    call SpeedName
    ld de,Shadow+ROW_MENU*64+21*2
    call PutText
    jp ShowTiles

PauseClear:                      ; rows 20 and 22 of the box, columns 7-24
    ld hl,Shadow+ROW_TITLE*64+7*2
    call @row
    ld hl,Shadow+ROW_MENU*64+7*2
@row:
    ld c,18
-:  ld (hl),T_SPACE
    inc hl
    ld (hl),T_ATTR
    inc hl
    dec c
    jr nz,-
    ret

SpeedName:                       ; A = 0-2 -> HL = "X1" / "X2" / "X4"
    ld hl,StrX1
    or a
    ret z
    ld hl,StrX2
    dec a
    ret z
    ld hl,StrX4
    ret

; ---- the title picture's tag -----------------------------------------------------------------
; "(C) PLUS 2026" in the letters of "(C) SEGA 1991": 8 tiles in color 8 (yellow once the picture has its
; colors) on color 0, and row 23 of the shadow (screen row 23, under "(C) SEGA 1991"), columns 21-30.
; Pixel row 0 is empty, so the two lines do not touch.
TagDraw:
    di
    ld a,<(TagTile*32+$2000)     ; VRAM write at tile 256 + TagTile
    out ($BF),a
    ld a,>(TagTile*32+$2000)|$40
    out ($BF),a
    ld hl,TagGlyphs
    ld b,8*8
-:  xor a
    out ($BE),a                  ; planes 0-2 empty, plane 3 = the glyph: color 8
    push af
    pop af
    out ($BE),a
    push af
    pop af
    out ($BE),a
    push af
    pop af
    ld a,(hl)
    inc hl
    out ($BE),a
    push af
    pop af
    djnz -
    ei
    ld hl,TagRow
    ld de,Shadow+23*64+21*2
    ld bc,10*2
    ldir
    ret
TagRow:                          ; (C) P L U S _ 2 0 2 6
    .db TagTile,1, TagTile+1,1, TagTile+2,1, TagTile+3,1, TagTile+4,1, 0,0
    .db TagTile+5,1, TagTile+6,1, TagTile+5,1, TagTile+7,1
TagGlyphs:
    .db $00,$7C,$C6,$BA,$A2,$BA,$C6,$7C   ; (C)
    .db $00,$FC,$66,$66,$7C,$60,$60,$F0   ; P
    .db $00,$F0,$60,$60,$60,$62,$66,$FE   ; L
    .db $00,$EE,$44,$C6,$C6,$C6,$C6,$7C   ; U
    .db $00,$7C,$C6,$C0,$7C,$06,$C6,$7C   ; S
    .db $00,$7C,$C6,$06,$1C,$30,$62,$FE   ; 2
    .db $00,$7C,$C6,$C6,$C6,$C6,$C6,$7C   ; 0
    .db $00,$3E,$63,$60,$7E,$63,$63,$3E   ; 6

; ---- the title menu: NEW GAME / LOAD DATA / OPTIONS ------------------------------------------
.DEFINE MENU_ROW    10
.DEFINE OPT_ROW     11           ; OPTIONS page: GAME; SET DEFAULTS below it
TitleMenu:
    ld de,Shadow+9*64+9*2
    ld bc,$0E05
    call DrawBox
    ld hl,StrNewGame
    ld de,Shadow+MENU_ROW*64+12*2
    call PutText
    ld hl,StrLoadData
    ld de,Shadow+(MENU_ROW+1)*64+12*2
    call PutText
    ld hl,StrOptions
    ld de,Shadow+(MENU_ROW+2)*64+12*2
    call PutText
    ld a,(LastSlot)              ; the cursor on LOAD DATA when there is a saved game, as the game
    or a
    ld b,0
    jr z,+
    inc b
+:  call MenuCursor
    call CopyShadow
    call FadeIn
@loop:
    call WaitShow
    ld a,(PadNew)
    ld c,a
    and $30
    jr nz,@chosen
    bit 0,c
    jr z,@notup
    ld a,b
    or a
    jr z,@loop
    dec b
    jr @moved
@notup:
    bit 1,c
    jr z,@loop
    ld a,b
    cp 2
    jr z,@loop
    inc b
@moved:
    ld a,$95
    ld (Sound),a
    call MenuCursor
    jr @loop
@chosen:
    ld a,$AB
    ld (Sound),a
    ld a,b
    or a
    jp z,TitleExitNew
    dec a
    jp z,TitleExitLoad
    jp OptionsPage

MenuCursor:                      ; the cursor before entry B, empty before the others
    ld hl,Shadow+MENU_ROW*64+11*2
    ld c,0
-:  ld de,Inside
    ld a,b
    cp c
    jr nz,+
    ld de,OwnColour
+:  ld (hl),e
    inc hl
    ld (hl),d
    ld de,63
    add hl,de
    inc c
    ld a,c
    cp 3
    jr c,-
    ret

; ---- the title's OPTIONS ---------------------------------------------------------------------
; B = the row (0 GAME, 1 WALK SPEED, 2 SET DEFAULTS), C = the settings (as at $9F00). Left / right /
; button 2 change a row, button 1 goes back to the title menu, SET DEFAULTS (button 2) or PAUSE asks
; first. A speed other than X1 makes the game PLUS (else it would not apply).
OptionsPage:
    call FadeOut                 ; (the palette goes black with it)
    call ClearRows
    call MenuPalette             ; the colors of the window and its text, for the fade in
    call ReadTitle
    ld c,a
    ld b,0
    call OptDraw
    call CopyShadow
    call FadeIn
@loop:
    call WaitShow
    ld a,(PauseNew)
    or a
    jp nz,AskDefaults
    ld a,(PadNew)
    ld e,a
    bit 4,e
    jr nz,@back
    bit 0,e
    jr z,@notup
    ld a,b
    or a
    jr z,@loop
    dec b
    jr @moved
@notup:
    bit 1,e
    jr z,@notdown
    ld a,b
    cp 2
    jr z,@loop
    inc b
@moved:
    ld a,$95
    ld (Sound),a
    call OptDraw
    jr @loop
@notdown:
    ld a,e
    and $2C                      ; left, right, button 2
    jr z,@loop
    ld a,b
    cp 2
    jr z,@defaults
    or a
    jr nz,@speed
    ld a,c
    xor 1
    ld c,a
    jr @moved
@speed:
    ld a,c
    srl a
    bit 2,e
    jr nz,@left
    inc a
    cp 3
    jr c,+
    xor a
    jr +
@left:
    dec a
    cp $FF
    jr nz,+
    ld a,2
+:  or a
    jr z,+
    add a,a
    or 1                         ; PLUS
    ld c,a
    jr @moved
+:  ld a,c
    and 1
    ld c,a
    jr @moved
@defaults:
    bit 5,e
    jr z,@loop
    jp AskDefaults
@back:
    ld a,$AB
    ld (Sound),a
    ld a,c
    call WriteTitle
    call ClearRows
    jp TitleExitMenu

; NO / YES, NO first (button 2 chooses; button 1 or PAUSE = no). YES: every option but GAME back to
; the original game's.
AskDefaults:
    ld a,$AB
    ld (Sound),a
    push bc
    ld de,Shadow+8*64+5*2
    ld bc,$1607
    call DrawBox
    ld hl,StrAsk
    ld de,Shadow+9*64+10*2
    call PutText
    ld hl,StrNo
    ld de,Shadow+11*64+15*2
    call PutText
    ld hl,StrYes
    ld de,Shadow+12*64+15*2
    call PutText
    ld b,0                       ; NO
    call AskCursor
@loop:
    call WaitShow
    ld a,(PauseNew)
    or a
    jr nz,@no
    ld a,(PadNew)
    ld e,a
    bit 4,e
    jr nz,@no
    bit 5,e
    jr nz,@done
    ld a,e
    and 3
    jr z,@loop
    ld a,b
    xor 1
    ld b,a
    ld a,$95
    ld (Sound),a
    call AskCursor
    jr @loop
@no:
    ld b,0
@done:
    ld a,$AB
    ld (Sound),a
    ld e,b                       ; 1 = YES
    pop bc
    bit 0,e
    jr z,+
    ld a,c
    and 1
    ld c,a
+:  call OptDraw
    jp OptionsPage@loop

AskCursor:                       ; before NO (B = 0) or YES
    ld hl,OwnColour
    ld de,Inside
    ld a,b
    or a
    jr z,+
    ex de,hl
+:  ld (Shadow+11*64+13*2),hl
    ld (Shadow+12*64+13*2),de
    ret

OptDraw:                         ; the window; B = row, C = the settings
    push bc
    ld de,Shadow+8*64+5*2
    ld bc,$1607
    call DrawBox
    ld hl,StrOptions
    ld de,Shadow+9*64+12*2
    call PutText
    ld hl,StrGame
    ld de,Shadow+OPT_ROW*64+8*2
    call PutText
    ld hl,StrWalk
    ld de,Shadow+(OPT_ROW+1)*64+8*2
    call PutText
    ld hl,StrDefaults
    ld de,Shadow+(OPT_ROW+2)*64+8*2
    call PutText
    pop bc
    ld hl,StrNormal
    bit 0,c
    jr z,+
    ld hl,StrPlus
+:  ld de,Shadow+OPT_ROW*64+19*2
    call PutText
    ld a,c
    srl a
    call SpeedName
    ld de,Shadow+(OPT_ROW+1)*64+19*2
    call PutText
    ld hl,Shadow+OPT_ROW*64+6*2  ; the cursor before row B
    push bc
    ld c,0
-:  ld de,Inside
    ld a,b
    cp c
    jr nz,+
    ld de,OwnColour
+:  ld (hl),e
    inc hl
    ld (hl),d
    ld de,63
    add hl,de
    inc c
    ld a,c
    cp 3
    jr c,-
    pop bc
    ret

ClearRows:                       ; the shadow's rows 8-15 empty (the windows' rows)
    ld hl,Shadow+8*64
    ld bc,8*32
-:  ld (hl),<Outside
    inc hl
    ld (hl),>Outside
    inc hl
    dec bc
    ld a,b
    or c
    jr nz,-
    ret

.MACRO TEXT
    .asc \1
    .db 0
.ENDM
StrPause:   TEXT "- PAUSE -"
StrMap:     TEXT "MAP"
StrOptions: TEXT "OPTIONS"
StrNewGame: TEXT "NEW GAME"
StrLoadData: TEXT "LOAD DATA"
StrGame:    TEXT "GAME"
StrNormal:  TEXT "NORMAL"
StrPlus:    TEXT "PLUS"
StrWalk:    TEXT "WALK SPEED"
StrX1:      TEXT "X1"
StrX2:      TEXT "X2"
StrX4:      TEXT "X4"
StrDefaults: TEXT "SET DEFAULTS"
StrAsk:     TEXT "SET DEFAULTS?"
StrNo:      TEXT "NO"
StrYes:     TEXT "YES"
.ENDS
