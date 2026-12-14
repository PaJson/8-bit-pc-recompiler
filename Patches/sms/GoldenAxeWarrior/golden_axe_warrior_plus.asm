; Golden Axe Warrior Plus - our own ROM patch of "Golden Axe Warrior".
; Built by Tools/sms/gaw_build_patch.py from the user's ROM (No-Intro CRC32 C7DED988), padded to
; 512 KB and used as the background image: only what is written here changes.
;
; What it adds: the game's pause box gets a menu (MAP, OPTIONS). The entries do nothing yet: the
; menu and the room for them (banks 16-31) are the first step. ROM facts:
; Docs/notes/golden-axe-warrior.md and RESEARCH.md.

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
.UNBACKGROUND $07B33 $07B4F      ; bank 1: part of the original $00 padding before the header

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
MAP "-" = $FE
MAP " " = $FF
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

; =============================================================================================
; stubs (bank 1). The box's code runs from bank 16; the game maps its own banks again itself.
.BANK 1 SLOT 1
.ORGA $7B33
.SECTION "gawplus_stubs" FORCE
Hook_PauseDraw:
    ld a,16
    ld ($FFFF),a
    jp PauseDraw
Hook_PauseLoop:
    ld a,16
    ld ($FFFF),a
    jp PauseLoop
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
    ld b,0                       ; (MAP, as PauseDraw shows it)
    call WaitVbl
    ld a,(PauseNew)
    or a
    ret nz
    ld a,(PadNew)
    bit 4,a
    ret nz
    and $0F                      ; any direction: the other entry
    jr z,PauseLoop
    ld a,b
    xor 1
    ld b,a
    call Cursor
    call ShowTiles
    jr PauseLoop

.MACRO TEXT
    .asc \1
    .db 0
.ENDM
StrPause:   TEXT "- PAUSE -"
StrMap:     TEXT "MAP"
StrOptions: TEXT "OPTIONS"
.ENDS
