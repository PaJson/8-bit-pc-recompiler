; Golden Axe Warrior Plus - our own ROM patch of "Golden Axe Warrior".
; Built by Tools/sms/gaw_build_patch.py from the user's ROM (No-Intro CRC32 C7DED988), padded to
; 512 KB and used as the background image: only what is written here changes.
;
; What it adds: a start screen with GAME = NORMAL / PLUS and its OPTIONS, and with PLUS the game's
; pause box gets a menu (MAP, TELEPORT, OPTIONS). MAP: the rooms seen, the world as a square a room by
; terrain, the labyrinths with their doors (its data is made by gaw_build_patch.py from the user's ROM). ROM facts: Docs/notes/golden-axe-warrior.md and RESEARCH.md.
;
; Title: "(C) PLUS 2026" below "(C) SEGA 1991"; the NEW GAME / LOAD DATA box gets OPTIONS: GAME
; (NORMAL = the game as released, PLUS), WALK SPEED (X1, X2, X4) and SET DEFAULTS. A new game takes
; the title's settings, a save keeps its own (one without any, such as an original save, takes the
; title's). With PLUS, the pause box's OPTIONS opens the same pages. Five pages (options-spec.md): MULTIPLIERS (MONEY,
; DAMAGE OUT / IN), TRAVEL (WALK SPEED, TELEPORT), HELPERS (AUTO TORCH, SWORD WIDTH, CRYSTAL RETURN), CHEATS (INFINITE
; LIFE / MAGIC, NO KNOCKBACK, FREE SHOPS, KEEP MONEY ON DEATH, RUST FREE), OTHER (SET DEFAULTS, and below it the patch's VERSION).
; TELEPORT (VISITED or ALL, on the overworld): the pause box lists the towns and the labyrinths'
; entrances; the chosen one is entered as through a house's exit.
;
; Memory, all in the saved block ($C0B0-$C2FF) and not used by the game (checked: it does use $C0C4-$C0C5
; and $C0C6): settings $C0F9-$C0FF (0 = the original), two work bytes $C0C7-$C0C8, the visited places
; $C0C9-$C0CB, the last room seen $C0CC-$C0CD. Battery RAM $9600-$9BFF = the screen kept under OPTIONS,
; $9F00 = the title's 7 setting bytes, $9F07 = their check byte (sum xor $A5). $9500 = the rooms seen
; (a bit a room, 64 bytes), $9C00-$9EFF = the video tiles the map borrows; each save slot's copy of the
; rooms seen is behind it ($87C0 + $400 n, a mark byte before it). The game's own battery RAM: the saves,
; $9000-$93FF and $9400-$949F.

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
.UNBACKGROUND $07B33 $07FEF      ; bank 1: the original $00 padding before the header

; The original header values (checksum range aside), size code $1 = 512 KB.
.SMSHEADER
    PRODUCTCODE $05, $75, $0
    VERSION $0
    REGIONCODE 4
    RESERVEDSPACE $20, $20
    ROMSIZE 1
    CHECKSUMSIZE 512*1024
.ENDSMS

.INCLUDE "version.inc"           ; PATCH_VERSION, VERSION_LEN (made by gaw_build_patch.py from app_info.toml)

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
.DEFINE MenuChoice  $C0A0        ; the title menu's choice, as the game keeps it
; settings ($C0F9-$C0FF, in the saved block; 0 = the original game), then work bytes and visited places
.DEFINE Settings    $C0F9
.DEFINE SndSong     $DF90        ; SOUND TEST (the title only): the song's number, 0-14 (requests $81-$8F); under the stack, above the driver's $DE05-$DF8F
.DEFINE SndEff      $DF91        ; the effect's, 0-30 (requests $90-$AE)
.DEFINE SndUsed     $DF92        ; 1 = a test sound was started: leaving OPTIONS starts the title's music again
.DEFINE SND_MARK    $FE          ; a row record's mask byte: SOUND TEST (the value is the whole byte; button 2 plays)
.DEFINE OptMoney    $C0F9        ; index into MoneyMul
.DEFINE OptDmgOut   $C0FA        ; ... DamageMul
.DEFINE OptDmgIn    $C0FB
.DEFINE OptFlags    $C0FC        ; FL_*, bits 6-7 = TELEPORT
.DEFINE SwordWidth  $C0FD        ; bits 0-1: 0 off, 1 = 4 px, 2 = 8 px; bit 4 AUTO TORCH, bit 5 RUST FREE
.DEFINE SW_MASK     $03
.DEFINE SW_TORCH    $10
.DEFINE SW_RUST     $20
.DEFINE WalkSpeed   $C0FE        ; 0 = X1 (the game's), 1 = X2, 2 = X4
.DEFINE GamePlus    $C0FF
.DEFINE SETTINGS    7
.DEFINE HalfMoney   $C0C7        ; MONEY X0.5: the half carried to the next time
.DEFINE CrystalWait $C0C8        ; CRYSTAL RETURN: frames left, 0 = none
.DEFINE Visited     $C0C9        ; 3 bytes, a bit a place: 0 the first village, 1-9 towns, 10-19 labyrinths
.DEFINE Area        $C040        ; 0 overworld, 1 inside, 2 labyrinth
.DEFINE Room        $C0B9        ; the room's low byte
.DEFINE Labyrinth   $C037        ; 1-10
.DEFINE TP_MASK     $C0          ; OptFlags: TELEPORT 0 off, $40 VISITED, $80 ALL
.DEFINE PLACES      20
.DEFINE LastRoom    $C0CC        ; 2 bytes: the room last marked as seen ($FFFF = none yet)
.DEFINE OutsideRoom $C0BB        ; in a house: the overworld room it is in
.DEFINE Explored    $9500        ; battery RAM: a bit a room (0-255 outside, 256-511 the labyrinths)
.DEFINE SlotMark    'M'          ; before a slot's copy of Explored
.DEFINE TileKeep    $9C00        ; battery RAM: the 24 video tiles under the map's
.DEFINE MapVram     $1400        ; tiles $A0-$B7
.DEFINE MapTile     $A0
.DEFINE MapsSeen    $9540        ; battery RAM: the labyrinths with a room seen (bit n of 2 bytes)
.DEFINE FL_LIFE     $01
.DEFINE FL_MAGIC    $02
.DEFINE FL_KNOCK    $04          ; NO KNOCKBACK
.DEFINE FL_FREE     $08          ; FREE SHOPS
.DEFINE FL_KEEP     $10          ; KEEP MONEY ON DEATH
.DEFINE FL_CRYSTAL  $20
.DEFINE Horns       $C0DD
.DEFINE ShadowKeep  $9600        ; battery RAM: the play screen's shadow while OPTIONS covers it
.DEFINE SpriteY     $DD40        ; the sprite buffer's first Y ($D0 = no sprites)
.DEFINE WalkStep    $C069        ; the game's: where this step's velocities are (4 bytes a direction)
.DEFINE SramTitle   $9F00
.DEFINE T_PERIOD    $EB
.DEFINE OwnColour   $0982        ; the title menu's cursor (name table word)
.DEFINE Inside      $18FF        ; an empty cell inside a box
.DEFINE Outside     $01FA        ; an empty cell of the black screen
; 256 + $C0 = VRAM $3800, name table rows 0-3: the title shows rows 4-27 (scroll 32), so they are free.
; Every ordinary tile is used by one of the title's phases (the silhouette's cape has $1A0-$1A7).
.DEFINE TagTile     $C0

; the pause box: the game has loaded its font at tiles $D0-$FF (A = $D0, '-' = $FE, space = $FF)
.DEFINE T_SPACE     $FF
.DEFINE T_CURSOR    $EE          ; the small sword
.DEFINE T_ATTR      $08          ; the text's colours (sprite palette)
.DEFINE ROW_TITLE   20
.DEFINE ROW_MENU    22
; The chosen entry (0 MAP, 1 TELEPORT, 2 OPTIONS) is kept in B: the frame wait and the screen copy keep every
; register, so the menu needs no RAM of the game's.

.ASCIITABLE
MAP "A" TO "Z" = $D0
MAP "0" TO "9" = $F0
MAP "-" = $FE
MAP " " = $FF
MAP "?" = $ED
MAP "." = $EB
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
ReadTitle:                       ; the title's settings into Settings (none kept: all 0)
    call SramOn
    ld hl,SramTitle
    ld de,Settings
    ld bc,SETTINGS
    ldir
    call TitleSum
    ld hl,SramTitle+SETTINGS
    cp (hl)
    jr z,+
    call ZeroSettings
+:  call SramOff
    xor a
    ld (HalfMoney),a
    ld (CrystalWait),a
    ret
WriteTitle:                      ; Settings -> the title's
    call SramOn
    ld hl,Settings
    ld de,SramTitle
    ld bc,SETTINGS
    ldir
    call TitleSum
    ld (SramTitle+SETTINGS),a
    jp SramOff
TitleSum:                        ; A = the check byte of Settings
    ld hl,Settings
    ld b,SETTINGS
    xor a
-:  add a,(hl)
    inc hl
    djnz -
    xor $A5
    ret
ZeroSettings:
    ld hl,Settings
    ld b,SETTINGS
    xor a
-:  ld (hl),a
    inc hl
    djnz -
    ret
Hook_NewGame:
    call $1C97
    push af
    push bc
    push de
    push hl
    call SramOn
    call NoRooms
    call SramOff
    call ApplyTitle
    pop hl
    pop de
    pop bc
    pop af
    ret
Hook_Loaded:                     ; a save without settings takes the title's
    push af
    push bc
    push de
    push hl                      ; (HL = the slot + $250: the game has just copied it)
    inc h
    ld l,$BF
    ld a,(hl)
    cp SlotMark
    jr nz,+
    inc hl
    ld de,Explored
    ld bc,64
    ldir
    jr ++
+:  call NoRooms                 ; a save of the original game: nothing seen yet
++: ld hl,$FFFF
    ld (LastRoom),hl
    call SramOff
    xor a
    ld (CrystalWait),a
    ld a,(GamePlus)
    or a
    call z,ApplyTitle
    pop hl
    pop de
    pop bc
    pop af
    ret
NoRooms:                         ; battery RAM on: Explored = nothing
    ld hl,Explored
    ld (hl),0
    ld de,Explored+1
    ld bc,63
    ldir
    ld hl,$FFFF
    ld (LastRoom),hl
    ret
Hook_Saved:                      ; the game has written slot $C036 (1-3), battery RAM still on
    push af
    push bc
    push de
    push hl
    ld a,(LastSlot)
    dec a
    and 3
    add a,a
    add a,a
    add a,$87
    ld d,a
    ld e,$BF
    ld a,SlotMark
    ld (de),a
    inc de
    ld hl,Explored
    ld bc,64
    ldir
    pop hl
    pop de
    pop bc
    pop af
    jp SramOff
CopySram:                        ; HL -> DE, BC bytes, with the battery RAM on (no source in slot 2)
    call SramOn
    ldir
    jp SramOff
SramPeek:                        ; A = the battery RAM byte at HL
    call SramOn
    ld a,(hl)
    push af
    call SramOff
    pop af
    ret
SramPoke:                        ; A -> the battery RAM byte at HL
    push af
    call SramOn
    pop af
    ld (hl),a
    jp SramOff
.ENDS

.BANK 1 SLOT 1
.ORGA $743B                      ; a slot is written: was call $043A (battery RAM off)
.SECTION "hook_saved" OVERWRITE
    call Hook_Saved
.ENDS

; =============================================================================================
; the options' hooks (the code is in bank 1: it runs under any bank in slot 2)
.BANK 0 SLOT 0
.ORGA $277B                      ; a hit's damage is in C: was bit 6,(ix+3)
.SECTION "hook_damage" OVERWRITE
    call Hook_Damage
    nop
.ENDS
.BANK 0 SLOT 0
.ORGA $28F0                      ; one horn: was add a,1 / jr nc / ld a,$FF
.SECTION "hook_horn1" OVERWRITE
    call Hook_Horn1
    nop
    nop
    nop
.ENDS
.BANK 0 SLOT 0
.ORGA $295C                      ; five horns: the same with 5
.SECTION "hook_horn5" OVERWRITE
    call Hook_Horn5
    nop
    nop
    nop
.ENDS
.BANK 0 SLOT 0
.ORGA $30CE                      ; a spell's cost: was ld ($C0DB),a
.SECTION "hook_magic_spell" OVERWRITE
    call Hook_Magic
.ENDS
.BANK 1 SLOT 1
.ORGA $4FCA                      ; an enemy drains a pot
.SECTION "hook_magic_drain1" OVERWRITE
    call Hook_Magic
.ENDS
.BANK 1 SLOT 1
.ORGA $4FEB
.SECTION "hook_magic_drain2" OVERWRITE
    call Hook_Magic
.ENDS
.BANK 0 SLOT 0
.ORGA $386A                      ; the push of the hero's hit: was ld a,(hl) / add a,d / ld (hl),a
.SECTION "hook_knock" OVERWRITE
    call Hook_Knock
.ENDS
.BANK 0 SLOT 0
.ORGA $262E                      ; dying costs a quarter of the horns: was rrca ... ld ($C0DD),a
.SECTION "hook_death" OVERWRITE
    call Hook_Death
    nop
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS
.BANK 1 SLOT 1
.ORGA $61D6                      ; price checks: was ld a,($C0DD)
.SECTION "hook_price1" OVERWRITE
    call Hook_Price
.ENDS
.BANK 1 SLOT 1
.ORGA $74AB
.SECTION "hook_price2" OVERWRITE
    call Hook_Price
.ENDS
.BANK 1 SLOT 1
.ORGA $6876
.SECTION "hook_price3" OVERWRITE
    call Hook_Price
.ENDS
.BANK 1 SLOT 1
.ORGA $7A78
.SECTION "hook_price4" OVERWRITE
    call Hook_Price
.ENDS
.BANK 1 SLOT 1
.ORGA $7AA3
.SECTION "hook_price5" OVERWRITE
    call Hook_Price
.ENDS
.BANK 1 SLOT 1
.ORGA $61E8                      ; the shops' count-down: was ld hl,$C0DD / dec (hl)
.SECTION "hook_pay_dec" OVERWRITE
    call Hook_PayDec
    nop
.ENDS
.BANK 0 SLOT 0
.ORGA $2F8D                      ; a loss of horns: was ld ($C0DD),a
.SECTION "hook_pay1" OVERWRITE
    call Hook_Pay
.ENDS
.BANK 1 SLOT 1
.ORGA $6514
.SECTION "hook_pay2" OVERWRITE
    call Hook_Pay
.ENDS
.BANK 1 SLOT 1
.ORGA $686A                      ; a counting loop, C = 1 gains, $FF takes
.SECTION "hook_pay_step" OVERWRITE
    call Hook_PayStep
.ENDS
.BANK 2 SLOT 2
.ORGA $A3FA                      ; horns drained on a timer
.SECTION "hook_pay3" OVERWRITE
    call Hook_Pay
.ENDS
.BANK 0 SLOT 0
.ORGA $23AF                      ; the hit test's box, to $23CF: was the two range checks
.SECTION "hook_box" OVERWRITE
    call Hook_Box
    jp z,$23D6                   ; hit
    jp $23D0                     ; miss
.ENDS
.BANK 0 SLOT 0
.ORGA $2AA8                      ; the crystal's pickup is done: was jp $1CAF
.SECTION "hook_crystal" OVERWRITE
    jp Hook_Crystal
.ENDS
.BANK 0 SLOT 0
.ORGA $2502                      ; every walking frame, after the room scripts: was call $699C
.SECTION "hook_tick" OVERWRITE
    call Hook_Tick
.ENDS

.BANK 0 SLOT 0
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
.SECTION "gawplus_walk" FREE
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
    call ReadTitle
    ld a,(GamePlus)
    or a
    ret nz
    jp ZeroSettings
.ENDS

; --- the options' hooks ----------------------------------------------------------------------
.SECTION "gawplus_hooks" FREE
; a hit: C = the damage the object IX takes now. Returns with the game's bit 6,(ix+3).
Hook_Damage:
    push af
    push hl
    push de
    push ix
    pop de
    ld a,d
    cp $C3
    jr nz,@dealt
    ld a,e
    or a
    jr nz,@dealt
    ld a,(OptFlags)
    and FL_LIFE
    jr z,+
    ld c,0
    jr @done
+:  ld a,(OptDmgIn)
    jr @scale
@dealt:
    ld a,(OptDmgOut)
@scale:
    or a
    jr z,@done
    ld e,a
    ld d,0
    ld hl,DamageMul
    add hl,de
    ld a,(hl)                    ; twice the multiplier
    ld hl,0
    or a
    jr z,@half
    ld e,c
-:  add hl,de
    dec a
    jr nz,-
@half:
    inc hl                       ; X0.5 rounds up: a hit does something
    srl h
    rr l
    ld a,h
    or a
    ld c,l
    jr z,@done
    ld c,$FF
@done:
    pop de
    pop hl
    pop af
    bit 6,(ix+3)
    ret
DamageMul:  .db 2, 4, 8, 12, 16, 20, 0, 1
MoneyMul:   .db 2, 4, 8, 12, 16, 20, 50, 100, 200, 0, 1

; horns picked up: A = the horns -> A = the new count (the game stores it)
Hook_Horn1:
    push bc
    ld b,1
    jr Horn
Hook_Horn5:
    push bc
    ld b,5
Horn:
    ld c,a
    ld a,(OptMoney)
    or a
    jr nz,@scaled
    ld a,c
    add a,b
    jr nc,@out
    ld a,$FF
@out:
    pop bc
    ret
@scaled:
    push hl
    push de
    ld e,a
    ld d,0
    ld hl,MoneyMul
    add hl,de
    ld e,(hl)                    ; twice the multiplier
    ld hl,0
-:  add hl,de
    djnz -
    ld a,(HalfMoney)             ; X0.5: the half from the last time
    and 1
    ld e,a
    add hl,de
    srl h
    rr l
    ld a,0
    rla
    ld (HalfMoney),a
    ld e,c
    add hl,de
    ld a,h
    or a
    ld a,l
    jr z,+
    ld a,$FF
+:  pop de
    pop hl
    pop bc
    ret

Hook_Magic:                      ; was ld ($C0DB),a
    push af
    ld a,(OptFlags)
    and FL_MAGIC
    jr nz,+
    pop af
    ld ($C0DB),a
    ret
+:  pop af
    ret
Hook_Knock:                      ; was ld a,(hl) / add a,d / ld (hl),a
    push af
    ld a,(OptFlags)
    and FL_KNOCK
    jr nz,+
    pop af
    ld a,(hl)
    add a,d
    ld (hl),a
    ret
+:  pop af
    ret
Hook_Death:                      ; A = the horns: a quarter is lost, unless kept
    push bc
    ld b,a
    ld a,(OptFlags)
    and FL_FREE|FL_KEEP
    ld a,b
    jr nz,+
    rrca
    rrca
    and $3F
    ld b,a
    add a,a
    add a,b
    ld (Horns),a
+:  pop bc
    ret
Hook_Price:                      ; was ld a,($C0DD), before a sub / cp
    ld a,(OptFlags)
    and FL_FREE
    ld a,$FF
    ret nz
    ld a,(Horns)
    ret
Hook_PayDec:                     ; was ld hl,$C0DD / dec (hl)
    ld hl,Horns
    push af
    ld a,(OptFlags)
    and FL_FREE
    jr nz,+
    pop af
    dec (hl)
    ret
+:  pop af
    ret
Hook_PayStep:                    ; C = $FF: a loss (1: a gain)
    push af
    ld a,c
    inc a
    jr nz,PayStore
    jr PayCheck
Hook_Pay:                        ; was ld ($C0DD),a
    push af
PayCheck:
    ld a,(OptFlags)
    and FL_FREE
    jr z,PayStore
    pop af
    ret
PayStore:
    pop af
    ld (Horns),a
    ret

; SWORD WIDTH: the hit test of the attack box of IY (HL = its x offset; B, C / D, E = the other's
; bounds) -> Z = hit. The hero's swings 10 / 11 (up, down) are widened in x, 12 / 13 in y.
Hook_Box:
    ld a,(hl)
    inc l
    call SubX
    add a,(iy+$13)
    jr nc,@miss
    cp c
    jr nc,@miss
    add a,(hl)
    jr c,@miss
    call AddX
    jr c,@miss
    cp b
    jr c,@miss
    inc l
    ld a,(hl)
    call SubY
    add a,(iy+$11)
    jr nc,@miss
    cp e
    jr nc,@miss
    inc l
    add a,(hl)
    jr c,@miss
    call AddY
    jr c,@miss
    cp d
    jr c,@miss
    xor a
    ret
@miss:
    or 1
    ret
SubX:                            ; A -= the pixels added on this side
    push bc
    ld b,a
    call ExtX
    jr SubEnd
SubY:
    push bc
    ld b,a
    call ExtY
SubEnd:
    ld c,a
    ld a,b
    sub c
    pop bc
    ret
AddX:                            ; A += twice that (the far edge: both shifts back), carry as add
    push bc
    ld b,a
    call ExtX
    jr AddEnd
AddY:
    push bc
    ld b,a
    call ExtY
AddEnd:
    add a,a
    add a,b
    pop bc
    ret
ExtX:                            ; A = the extra pixels on the x axis
    push de
    ld d,10
    jr Ext
ExtY:
    push de
    ld d,12
Ext:
    ld a,(SwordWidth)
    and SW_MASK
    jr z,@out
    push hl
    push iy
    pop hl
    ld a,h
    cp $C3
    jr nz,@no
    ld a,l
    or a
    jr nz,@no
    ld a,($C31C)
    sub d
    cp 2
    jr nc,@no
    ld a,(SwordWidth)
    and SW_MASK
    add a,a
    add a,a
    pop hl
@out:
    pop de
    ret
@no:
    xor a
    pop hl
    pop de
    ret

Hook_Crystal:                    ; then the game's jp $1CAF
    push af
    ld a,(OptFlags)
    and FL_CRYSTAL
    jr z,+
    ld a,60
    ld (CrystalWait),a
+:  pop af
    jp $1CAF

; every walking frame: INFINITE LIFE keeps the hearts full, CRYSTAL RETURN's wait ends
Hook_Tick:
    push af
    push bc
    push de
    push hl
    push ix
    push iy
    ld a,($FFFF)                 ; (the game's bank of slot 2, as its mirror has it)
    push af
    ld a,16
    ld ($FFFF),a
    call Visit
    call Explore
    jr z,+
    call SramOn                  ; a room not marked last: its bit
    ld a,(hl)
    or c
    ld (hl),a
    call SramOff
+:  pop af
    ld ($FFFF),a
    ld a,(OptFlags)
    and FL_LIFE
    jr z,+
    ld a,($C300)
    cp 2
    jr nz,+
    ld a,($C318)
    or a
    jr z,+
    ld a,($C0DA)
    ld ($C318),a
+:  ld a,(SwordWidth)
    and SW_RUST
    jr z,+
    xor a
    ld ($C0BF),a                 ; RUST FREE: the armor never stays rusty
+:  ld a,(SwordWidth)
    and SW_TORCH
    jr z,+
    ld a,($C072)                 ; a dark room ...
    or a
    jr z,+
    ld a,($C0AD)                 ; ... not lit yet ...
    or a
    jr nz,+
    ld a,($C0E3)                 ; ... with the torch in the pack ...
    or a
    jr z,+
    ld a,($C300)
    cp 2
    jr nz,+                      ; ... and the hero walking: the torch item's own routine
    ld a,($FFFF)
    push af
    call $2FD2
    pop af
    ld ($FFFF),a
+:  ld a,(CrystalWait)
    or a
    jr z,@done
    dec a
    ld (CrystalWait),a
    jr nz,@done
    ld a,($C040)                 ; still in the labyrinth?
    cp 2
    jr nz,@done
    ld a,($C318)
    or a
    jr z,@done
    ld a,($C300)
    cp 2
    jr z,+
    ld a,1                       ; not ready: the next frame
    ld (CrystalWait),a
    jr @done
+:  ld a,($C037)                 ; the labyrinth, 1-10: its start room
    dec a
    cp 10
    jr nc,@done
    inc a
    ld e,a
    ld d,0
    ld hl,$6589
    add hl,de
    ld l,(hl)
    ld h,1
    call $18E2                   ; as a house's exit: the room, the hero's place, a fade, state 8
    ld a,$98
    ld ($C311),a
    ld a,$80
    ld ($C313),a
    xor a
    ld ($C30A),a
    ld ($C066),a                 ; load the area again (its colors)
    ld a,8
    ld (State),a
    call $0B12
@done:
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    jp $699C

; a chosen place (HL = the room, D = the hero's X, E = Y), from the pause box's list: leave the pause
; screen as the game does (but for its sound and wait), then as a house's exit. The pause box's loop
; was reached from $010B; that return is dropped, so the game's "back to walking" is skipped.
TpGo:
    pop bc
    push hl
    push de
    call $6384                   ; the room's tiles back where the font was
    xor a
    ld ($DE0A),a                 ; the music goes on
    ld (CrystalWait),a
    pop de
    pop hl
    push de
    call $18E2
    pop de
    ld a,d
    ld ($C313),a
    ld a,e
    ld ($C311),a
    xor a
    ld ($C30A),a
    ld ($C066),a                 ; load the area again (its colors)
    ld a,8
    ld (State),a
    jp $0B12                     ; fade out; state 8 loads the room

SpriteVram:                      ; A = the first sprite's Y, also to VRAM $3F00
    ld (SpriteY),a
    ld b,a
    di
    xor a
    out ($BF),a
    ld a,$7F
    out ($BF),a
    ld a,b
    out ($BE),a
    ei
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
    ld hl,StrPause
    ld de,Shadow+ROW_TITLE*64+12*2
    call PutText
    ld b,0                       ; the cursor on MAP
    ; fall through
DrawEntries:                     ; row 22: the entries and the sword before the chosen one (B)
    push bc
    ld hl,Shadow+ROW_MENU*64+2*2
    ld c,28
-:  ld (hl),T_SPACE
    inc hl
    ld (hl),T_ATTR
    inc hl
    dec c
    jr nz,-
    call TpShown
    jr nz,+
    ld hl,StrMap
    ld de,Shadow+ROW_MENU*64+10*2
    call PutText
    ld hl,StrOptions
    ld de,Shadow+ROW_MENU*64+18*2
    call PutText
    ld hl,CursorTwo
    jr ++
+:  ld hl,StrMap
    ld de,Shadow+ROW_MENU*64+5*2
    call PutText
    ld hl,StrTeleport
    ld de,Shadow+ROW_MENU*64+12*2
    call PutText
    ld hl,StrOptions
    ld de,Shadow+ROW_MENU*64+22*2
    call PutText
    ld hl,CursorThree
++: pop bc
    ld e,b
    ld d,0
    add hl,de
    ld a,(hl)                    ; the cursor's column
    add a,a
    ld e,a
    ld hl,Shadow+ROW_MENU*64
    add hl,de
    ld (hl),T_CURSOR
    inc hl
    ld (hl),T_ATTR
    ret
CursorTwo:   .db 8, 8, 16
CursorThree: .db 3, 10, 20
TpShown:                         ; NZ = the TELEPORT entry is there (the option on, on the overworld)
    ld a,(Area)
    or a
    jr nz,+
    ld a,(OptFlags)
    and TP_MASK
    ret
+:  xor a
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
    bit 5,a                      ; button 2: choose
    jr nz,@choose
    and $0F
    jr z,-
    and $0A                      ; down, right: the next entry; up, left: the one before
    jr z,@before
    inc b
    call @skip
    jr z,+
    inc b
+:  ld a,b
    cp 3
    jr c,@moved
    ld b,0
    jr @moved
@before:
    ld a,b
    or a
    jr nz,+
    ld a,3
+:  dec a
    ld b,a
    call @skip
    jr z,@moved
    ld b,0
@moved:
    ld a,$95
    ld (Sound),a
@redraw:
    call DrawEntries
    call ShowTiles
    jr -
@skip:                           ; NZ = B is TELEPORT and that entry is not there
    ld a,b
    cp 1
    jr nz,+
    call TpShown
    jr nz,+
    or 1
    ret
+:  xor a
    ret
@choose:
    ld a,$AB
    ld (Sound),a
    ; a screen of ours over the play screen
    push bc
    ld hl,Shadow                 ; the play screen's shadow to battery RAM
    ld de,ShadowKeep
    ld bc,$600
    call CopySram
    ld a,(SpriteY)
    push af
    ld a,$D0
    call SpriteVram
    pop af
    pop bc
    push bc
    push af
    ld a,b
    cp 1
    jr z,@teleport
    or a
    jr z,@map
    ld bc,0                      ; OPTIONS: page 0, row 0
    call OptDraw
    call ShowTiles
    call OptLoop
    ld a,$FF
    jr @back
    jr @back
@map:
    call MapScreen
    jr @back
@teleport:
    call TpScreen
@back:                           ; A = a place, $FF = back to the box, $FE = leave the pause
    ld c,a                       ; (ShadowLoad changes BC: the stack is made cursor, answer, sprites)
    pop de
    pop hl
    push hl
    push bc
    push de
    ld hl,ShadowKeep
    ld de,Shadow
    ld bc,$600
    call CopySram
    call ShowTiles
    pop af
    call SpriteVram
    pop bc
    ld a,c
    pop bc
    cp $FF
    jr z,@redraw
    cp $FE
    ret z
    ld e,a                       ; the place: its room and where the hero stands
    ld d,0
    ld hl,Places
    add hl,de
    add hl,de
    add hl,de
    ld a,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld e,(hl)
    ld l,a
    ld h,0
    jp TpGo

; ---- what the walking loop notes (called with bank 16 in slot 2) ----------------------------
; where the hero walks: a town (or the first village) on the overworld, or a labyrinth, is visited
Visit:
    ld a,(Area)
    cp 2
    jr z,@labyrinth
    or a
    ret nz                       ; a house, a shop, a cave
    ld a,(Room)
    ld hl,TownRooms
    ld bc,10
    cpir
    ret nz
    ld a,9
    sub c                        ; its number, 0-9
    jr @set
@labyrinth:
    ld a,(Labyrinth)
    dec a
    cp 10
    ret nc
    add a,10
@set:
    call PlaceBit
    or (hl)
    ld (hl),a
    ret
PlaceBit:                        ; A = a place -> HL = its byte in Visited, A = its bit
    ld b,a
    and 7
    ld c,a
    ld a,b
    rrca
    rrca
    rrca
    and 3
    ld e,a
    ld d,0
    ld hl,Visited
    add hl,de
    ld a,1
    inc c
-:  dec c
    ret z
    add a,a
    jr -
TownRooms:   .db $94, $22, $2E, $4C, $55, $57, $C7, $CE, $F0, $FE

; -> NZ: a room not marked last time, HL = its byte of Explored, C = its bit
Explore:
    ld a,(Area)
    cp 1
    jr z,@none                   ; a house, a shop, a cave
    ld a,(Room)
    ld e,a
    ld a,(Room+1)
    and 1
    ld d,a                       ; DE = the room, 0-511
    ld hl,(LastRoom)
    or a
    sbc hl,de
    jr z,@none
    ld (LastRoom),de
    ld a,e
    and 7
    ld hl,BitMask
    add a,l
    ld l,a
    jr nc,+
    inc h
+:  ld c,(hl)
    srl d
    rr e
    srl e
    srl e                        ; room / 8
    ld d,0
    ld hl,Explored
    add hl,de
    or 1
    ret
@none:
    xor a
    ret
BitMask:     .db 1, 2, 4, 8, 16, 32, 64, 128

; ---- MAP ------------------------------------------------------------------------------------
; A grid of 15 x 15 rooms. B = the map (0 the world, 1-10 a labyrinth), C = the cursor's room (its
; low byte: rows 1-15, columns 0-14), E = the cursor's blink. Arrows move, button 2 = the next map
; with a room seen, button 1 = back, PAUSE leaves. -> A = $FF back to the box, $FE leave the pause.
.DEFINE MAP_ROW     4            ; a room's screen row = its row + 4 (5-19), column = its column + 8
.DEFINE MAP_COL     8
MapScreen:
    call TilesKeep
    ld hl,Shadow                 ; a black screen while the tiles change
    ld de,T_ATTR*256+T_SPACE
    call FillShadow
    call ShowTiles
    call FindMaps
    ld b,0
    ld a,(Area)
    cp 2
    jr nz,+
    ld a,(Labyrinth)
    dec a
    cp 10
    jr nc,+
    inc a
    ld b,a
+:  call HeroCell
    call OnGrid
    ld c,a
@map:
    call LoadMapTiles
    ld e,0
@show:
    call MapDraw
@loop:
    call MapBlink
    call ShowTiles
    inc e
    ld a,(PauseNew)
    or a
    jr z,+
    ld a,$FE
    jr @out
+:  ld a,(PadNew)
    ld d,a
    bit 4,d
    jr z,+
    ld a,$AB
    ld (Sound),a
    ld a,$FF
    jr @out
+:  bit 5,d
    jr z,+
    ld a,b
    call NextMap
    cp b
    jr z,@loop                   ; no other map
    ld b,a
    ld a,$AB
    ld (Sound),a
    call HeroCell
    call OnGrid
    ld c,a
    jr @map
+:  ld a,d
    and $0F
    jr z,@loop
    call MoveCursor
    ld a,$95
    ld (Sound),a
    ld e,0                       ; the cursor shows at once
    jr @show
@out:
    push af
    ld hl,Shadow
    ld de,T_ATTR*256+T_SPACE
    call FillShadow
    call ShowTiles
    call TilesRestore
    pop af
    ret

; C moved by the arrows in D, round the 15 x 15 grid
MoveCursor:
    bit 0,d
    jr z,+
    ld a,c
    sub 16
    ld c,a
    and $F0
    ret nz
    ld a,c
    add a,$F0                    ; row 0 -> row 15
    ld c,a
    ret
+:  bit 1,d
    jr z,+
    ld a,c
    add a,16
    ld c,a
    ret nc
    add a,16                     ; past row 15 -> row 1
    ld c,a
    ret
+:  bit 2,d
    jr z,+
    ld a,c
    and $0F
    jr z,@wrapl
    dec c
    ret
@wrapl:
    ld a,c
    add a,14
    ld c,a
    ret
+:  ld a,c
    and $0F
    cp 14
    jr z,+
    inc c
    ret
+:  ld a,c
    sub 14
    ld c,a
    ret

; A = a map -> the next one that has something to show (the world, or a labyrinth with a room seen)
NextMap:
    inc a
    cp 11
    jr c,+
    xor a
    ret
+:  push bc
    ld c,a
    call MapSeen
    ld a,c
    pop bc
    ret nz
    jr NextMap
MapSeen:                         ; A = labyrinth 1-10 -> NZ: a room of it has been seen
    push hl
    push de
    ld d,a
    ld hl,MapsSeen+1
    call SramPeek
    ld e,a
    dec hl
    call SramPeek
    ld l,a
    ld h,e
    ld a,d
-:  srl h
    rr l
    dec a
    jr nz,-
    ld a,l
    rrca                         ; (bit n of MapsSeen, moved down n places: bit 0)
    pop de
    pop hl
    jr c,+
    xor a
    ret
+:  or 1
    ret
FindMaps:                        ; MapsSeen: bit n = labyrinth n has a room seen
    ld de,0                      ; DE = the bits
    ld b,1                       ; (Seen: the labyrinths' half)
    ld c,0
@room:
    ld a,c
    call Seen
    jr z,@next
    ld a,c
    ld hl,LabOf
    call ByteAt
    or a
    jr z,@next
    ld hl,1
-:  add hl,hl
    dec a
    jr nz,-
    ld a,e
    or l
    ld e,a
    ld a,d
    or h
    ld d,a
@next:
    inc c
    jr nz,@room
    ld hl,MapsSeen
    ld a,e
    call SramPoke
    inc hl
    ld a,d
    jp SramPoke

Seen:                            ; A = a room's low byte, B = the map -> NZ: seen. Keeps BC, DE, HL.
    push hl
    push de
    ld e,a
    and 7
    ld hl,BitMask
    add a,l
    ld l,a
    jr nc,+
    inc h
+:  ld d,(hl)                    ; D = its bit
    ld a,e
    rrca
    rrca
    rrca
    and $1F
    ld e,a                       ; E = its byte in the world's or the labyrinths' half
    ld a,b
    or a
    jr z,+
    ld a,32
+:  add a,e
    ld hl,Explored
    add a,l
    ld l,a
    jr nc,+
    inc h
+:  call SramPeek
    and d
    pop de
    pop hl
    ret

; A = a room -> carry: a town or the first village, A = which (0-9). Keeps BC, DE, HL.
TownOf:
    push hl
    push bc
    ld hl,TownRooms
    jr FindRoom
; A = a room -> carry: a labyrinth's entrance, A = which (0-9)
EntranceOf:
    push hl
    push bc
    ld hl,Entrances
FindRoom:
    ld bc,10
    cpir
    jr nz,+
    ld a,9
    sub c
    scf
    jr ++
+:  or a                         ; (no carry)
++: pop bc
    pop hl
    ret
Entrances:   .db $B9, $D6, $62, $10, $49, $8B, $1B, $29, $EB, $89

ByteAt:                          ; -> A = (HL + A). Keeps BC, DE.
    add a,l
    ld l,a
    jr nc,+
    inc h
+:  ld a,(hl)
    ret

CellTile:                        ; A = a room, B = the map -> A = its tile (0 = not seen). Keeps BC, DE, HL.
    push hl
    push de
    ld e,a
    call Seen
    jr z,@none
    ld a,b
    or a
    jr nz,@lab
    ld a,e
    call TownOf
    jr nc,+
    ld a,8
    jr @out
+:  ld a,e
    call EntranceOf
    jr nc,+
    ld d,a
    inc a
    call MapSeen                 ; its icon once the labyrinth has been entered (entrances can be secrets)
    ld a,d
    jr z,+
    ld hl,$C0CF                  ; its crystal
    call ByteAt
    rlca
    ld a,9
    jr nc,@out
    ld a,10
    jr @out
+:  ld a,e
    ld hl,Terrain
    call ByteAt
    jr @out
@lab:
    ld a,e
    ld hl,LabOf
    call ByteAt
    cp b
    jr nz,@none
    ld a,b
    dec a
    ld hl,LabStart
    call ByteAt
    cp e
    ld a,17
    jr z,@out
    ld a,e
    ld hl,LabDoors
    call ByteAt
    inc a
    jr @out
@none:
    xor a
@out:
    pop de
    pop hl
    ret

OnGrid:                          ; A = a room -> the same column in rows 1-15 (row 0 is above the grid)
    cp 16
    ret nc
    add a,16
    ret
HeroCell:                        ; -> A = the hero's room on map B (a labyrinth he is not in: its start)
    ld a,b
    or a
    jr nz,@lab
    ld a,(Area)
    cp 1
    jr z,+
    cp 2
    jr z,@entrance
    ld a,(Room)
    ret
+:  ld a,(OutsideRoom)
    ret
@entrance:
    ld a,(Labyrinth)
    dec a
    cp 10
    jr nc,+
    ld hl,Entrances
    jp ByteAt
+:  ld a,(Room)
    ret
@lab:
    call HeroOnMap
    jr z,+
    ld a,(Room)
    ret
+:  ld a,b
    dec a
    ld hl,LabStart
    jp ByteAt
HeroOnMap:                       ; NZ = the hero is somewhere on map B
    ld a,b
    or a
    jr nz,+
    or 1
    ret
+:  ld a,(Area)
    cp 2
    jr nz,+
    ld a,(Labyrinth)
    cp b
    jr nz,+
    or 1
    ret
+:  xor a
    ret

CellAt:                          ; A = a room -> HL = its cell in the shadow. Keeps BC, DE.
    push de
    ld e,a
    and $F0
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl                    ; row * 64
    ld a,e
    and $0F
    add a,MAP_COL
    add a,a
    ld e,a
    ld d,0
    add hl,de
    ld de,Shadow+MAP_ROW*64
    add hl,de
    pop de
    ret
PutCell:                         ; map tile A at HL
    add a,MapTile
    ld (hl),a
    inc hl
    ld (hl),T_ATTR
    ret

MapBlink:                        ; the cursor's cell: the cursor, or the room, by E
    ld a,c
    call CellAt
    bit 4,e
    jr nz,@room
    ld a,b
    or a
    ld a,12
    jr z,PutCell
    ld a,19
    jr PutCell
@room:
    call HeroOnMap
    jr z,+
    push hl
    call HeroCell
    pop hl
    cp c
    jr nz,+
    ld a,b
    or a
    ld a,11
    jr z,PutCell
    ld a,18
    jr PutCell
+:  ld a,c
    call CellTile
    jr PutCell

; the whole screen of map B (MapBlink draws the cursor's cell after it). Keeps BC, DE.
MapDraw:
    push bc
    push de
    ld hl,Shadow
    ld de,T_ATTR*256+T_SPACE
    call FillShadow
    ld de,Shadow+WIN_T*64+2*2
    ld bc,$1C15
    call DrawBox
    pop de
    pop bc
    push bc
    push de
    ld hl,StrWorld               ; the map's name
    ld a,b
    or a
    jr z,+
    add a,9
    call PlaceName
+:  ld de,Shadow+3*64
    call Centred
    ld a,$10                     ; rows 1-15, columns 0-14
@row:
    ld c,a
    call CellTile
    push af
    ld a,c
    call CellAt
    pop af
    call PutCell
    ld a,c
    inc a
    ld c,a
    and $0F
    cp 15
    ld a,c
    jr c,@row
    add a,1
    jr nc,@row
    pop de
    pop bc
    push bc
    push de
    call HeroOnMap
    jr z,+
    call HeroCell
    call CellAt
    ld a,b
    or a
    ld a,11
    jr z,@hero
    ld a,18
@hero:
    call PutCell
+:  call CursorName
    call MapNumber
    pop de
    pop bc
    ret

PlaceName:                       ; A = a place 0-19 -> HL = its name
    add a,a
    ld hl,PlaceNames
    add a,l
    ld l,a
    jr nc,+
    inc h
+:  ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ret
Centred:                         ; HL = text, DE = a row's start in the shadow: in the middle. Keeps BC.
    push bc
    push hl
    ld b,32
-:  ld a,(hl)
    or a
    jr z,+
    inc hl
    dec b
    jr -
+:  ld a,b
    and $FE                      ; half the room left, in cells of 2 bytes
    add a,e
    ld e,a
    jr nc,+
    inc d
+:  pop hl
    pop bc
    jp PutText

CursorName:                      ; row 20: what the cursor's room is (C = the cursor, B = the map)
    ld a,c
    call Seen
    ret z
    push bc
    ld a,b
    or a
    jr nz,@lab
    ld a,c
    call TownOf
    jr c,@place
    ld a,c
    call EntranceOf
    jr nc,@out
    ld d,a
    inc a
    call MapSeen
    ld a,d
    jr z,@out
    add a,10
@place:
    call PlaceName
    jr @put
@lab:
    dec a
    ld hl,LabStart
    call ByteAt
    cp c
    jr nz,@out
    ld hl,StrEntrance
@put:
    ld de,Shadow+20*64
    call Centred
@out:
    pop bc
    ret

MapNumber:                       ; "n OF m" in the bottom frame, when there is more than one map
    ld a,b
    push bc
    ld d,1                       ; D = this map's number, E = how many
    ld e,1
    ld c,a                       ; C = the map shown
    ld b,1                       ; the labyrinth looked at
-:  ld a,b
    call MapSeen
    jr z,+
    inc e
    ld a,c
    cp b
    jr c,+
    inc d
+:  inc b
    ld a,b
    cp 11
    jr c,-
    ld a,e
    cp 2
    jr c,@out
    ld hl,Shadow+(WIN_T+20)*64+12*2
    ld a,d
    call PutDigits
    push de
    ex de,hl
    ld hl,StrOfMaps
    call PutText
    ex de,hl
    pop de
    ld a,e
    call PutDigits
@out:
    pop bc
    ret
PutDigits:                       ; A = 0-19 at HL in the shadow (no leading zero); HL past it. Keeps DE.
    cp 10
    jr c,+
    ld (hl),$F1
    inc hl
    ld (hl),T_ATTR
    inc hl
    sub 10
+:  add a,$F0
    ld (hl),a
    inc hl
    ld (hl),T_ATTR
    inc hl
    ret

; ---- the map's tiles: borrowed from $A0-$B7, kept in battery RAM meanwhile --------------------
TilesKeep:
    di
    xor a
    out ($BF),a
    ld a,>MapVram
    out ($BF),a
    ld hl,Shadow
    ld c,$BE
    ld a,3
    ld b,0
-:  ini
    jr nz,-                      ; (28 cycles a byte: safe with the display on)
    dec a
    jr nz,-
    ei
    ld hl,Shadow
    ld de,TileKeep
    ld bc,$300
    jp CopySram
TilesRestore:
    ld hl,TileKeep
    ld de,Shadow
    ld bc,$300
    call CopySram
    ld hl,Shadow
    ld de,MapVram
    ld a,24
    ; A tiles from HL to VRAM at DE
TilesOut:
    di
    push af
    ld a,e
    out ($BF),a
    ld a,d
    or $40
    out ($BF),a
    pop af
    ld c,$BE
@tile:
    ld b,32
-:  outi
    jr nz,-
    dec a
    jr nz,@tile
    ei
    ret
LoadMapTiles:                    ; map B's tiles. Keeps BC.
    push bc
    ld a,b
    or a
    jr nz,+
    ld hl,WorldTiles
    ld de,MapVram
    ld a,13
    call TilesOut
    jr @out
+:  ld hl,LabTiles
    ld de,MapVram
    ld a,20
    call TilesOut
    pop bc
    push bc
    ld a,b                       ; the entrance's tile: its own doors
    dec a
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,StartTiles
    add hl,de
    ld de,MapVram+17*32
    ld a,1
    call TilesOut
@out:
    pop bc
    ret

.INCLUDE "map.inc"

; ---- TELEPORT: the places, a page of towns and one of labyrinths ------------------------------
; C = the page, B = the row (= the listed places on - PAGE -). Button 2 goes there (on - PAGE - and
; left / right: the other page), button 1 = back, PAUSE leaves the pause. -> A = a place, $FF, $FE.
TpScreen:
    ld bc,0
@page:
    call TpDraw
@loop:
    call ShowTiles
    ld a,(PauseNew)
    or a
    jr z,+
    ld a,$FE
    ret
+:  ld a,(PadNew)
    ld e,a
    bit 4,e
    jr z,+
    ld a,$AB
    ld (Sound),a
    ld a,$FF
    ret
+:  call TpCount                  ; A = the listed places
    ld d,a
    bit 0,e
    jr z,+
    ld a,b
    or a
    jr nz,++
    ld a,d
    inc a
++: dec a
    ld b,a
    jr @moved
+:  bit 1,e
    jr z,+
    inc b
    ld a,d
    cp b
    jr nc,@moved
    ld b,0
    jr @moved
+:  ld a,e
    and $2C                      ; left, right, button 2
    jr z,@loop
    ld a,b
    cp d
    jr z,@turn
    bit 5,e
    jr z,@turn
    call TpNth                   ; A = the place on row B
    push af
    ld a,$AB
    ld (Sound),a
    pop af
    ret
@turn:
    ld a,c
    xor 1
    ld c,a
    call TpCount
    ld b,a                       ; the cursor stays on - PAGE -
    ld a,$95
    ld (Sound),a
    jr @page
@moved:
    ld a,$95
    ld (Sound),a
    jr @page

TpListed:                        ; NZ = place A is listed. Keeps BC, DE, A.
    push bc
    push de
    push hl
    ld d,a
    ld a,(OptFlags)
    and $80                      ; ALL
    jr nz,+
    ld a,d
    push de
    call PlaceBit
    pop de
    and (hl)
+:  ld a,d
    pop hl
    pop de
    pop bc
    ret
TpCount:                         ; -> A = the places listed on page C. Keeps BC, DE.
    push bc
    push de
    ld a,c
    or a
    jr z,+
    ld a,10
+:  ld b,10
    ld d,0
-:  call TpListed
    jr z,+
    inc d
+:  inc a
    djnz -
    ld a,d
    pop de
    pop bc
    ret
TpNth:                           ; -> A = the place on row B of page C. Keeps BC, DE.
    push bc
    ld a,c
    or a
    jr z,+
    ld a,10
+:  inc b
-:  call TpListed
    jr z,+
    dec b
    jr z,++
+:  inc a
    jr -
++: pop bc
    ret

TpDraw:                          ; page C with the cursor on row B (rows: screen 7 and down)
    push bc
    ld hl,Shadow
    ld de,T_ATTR*256+T_SPACE
    call FillShadow
    ld de,Shadow+WIN_T*64+2*2
    ld bc,$1C15
    call DrawBox
    pop bc
    ld hl,StrTowns
    ld de,Shadow+4*64+13*2
    ld a,c
    or a
    jr z,+
    ld hl,StrLabyrinths
    ld de,Shadow+4*64+11*2
+:  call PutText
    ld a,c
    add a,$F1                    ; 1 / 2
    ld (Shadow+(WIN_T+20)*64+13*2),a
    ld a,T_ATTR
    ld (Shadow+(WIN_T+20)*64+13*2+1),a
    ld hl,StrOfTwo
    ld de,Shadow+(WIN_T+20)*64+14*2
    call PutText
    ld hl,StrPage
    ld de,Shadow+ROW_PAGE*64+12*2
    call PutText
    call TpCount
    or a
    jr nz,+
    ld hl,StrNone
    ld de,Shadow+9*64+12*2
    call PutText
    jr @cursor
+:  push bc
    ld d,a                       ; rows to draw
    ld b,0
-:  push de
    call TpNth
    add a,a
    ld e,a
    ld d,0
    ld hl,PlaceNames
    add hl,de
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    push hl
    ld a,b
    call TpRow
    ld de,8*2
    add hl,de
    ex de,hl
    pop hl
    call PutText
    pop de
    inc b
    ld a,b
    cp d
    jr c,-
    pop bc
@cursor:
    call TpCount
    ld hl,Shadow+ROW_PAGE*64+10*2
    cp b
    jr z,+
    ld a,b
    call TpRow
    ld de,6*2
    add hl,de
+:  ld de,OwnColour
    ld (hl),e
    inc hl
    ld (hl),d
    ret
TpRow:                           ; A = a list row -> HL = its line in the shadow, column 0
    add a,ROW_FIRST
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,Shadow
    add hl,de
    ret

; a place: the room, the hero's X and Y. Towns: free ground (the PC build's spots); labyrinths: right
; under the doorway, so walking up goes in
Places:
    .db $94,128,88,  $22,104,88,  $2E,128,88,  $4C,136,88,  $55,120,96
    .db $57,128,88,  $C7,128,80,  $CE,136,88,  $F0,128,96,  $FE,128,72
    .db $B9,128,112, $D6,112,96,  $62,128,112, $10,128,128, $49,96,128
    .db $8B,128,128, $1B,128,128, $29,128,128, $EB,128,128, $89,112,112
PlaceNames:
    .dw StrVillage, StrNumibi, StrEren, StrSid, StrKari, StrDagorald, StrSaylun, StrHalls, StrRiksas
    .dw StrAires, StrLab1, StrLab2, StrLab3, StrLab4, StrLab5, StrLab6, StrLab7, StrLab8, StrLab9
    .dw StrCastle

; ---- the title picture's tag -----------------------------------------------------------------
; "(C) PLUS 2026" in the letters of "(C) SEGA 1991": 8 tiles in color 8 (yellow once the picture has its
; colors) on color 0, and row 23 of the shadow (screen row 23, under "(C) SEGA 1991"), columns 21-30.
; The (C) is the game's own glyph (8 rows, touching the line above); the letters and digits leave pixel row 0 empty.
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
    .db $7C,$C6,$BA,$A2,$A2,$BA,$C6,$7C   ; (C): the game's own, all 8 rows (tile $F2)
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
    push bc                      ; (the fade changes BC)
    call CopyShadow
    call FadeIn
    pop bc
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
    cp 2
    jr z,+
    ld (MenuChoice),a            ; 0 new, 1 load: the game's own variable, read further on
+:  or a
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
OptionsPage:
    call FadeOut                 ; (the palette goes black with it)
    call ReadTitle
    call MenuPalette             ; the colors of the window and its text, for the fade in
    ld bc,0
    call OptDraw
    call CopyShadow
    call FadeIn
    ld bc,0                      ; (the fade changes BC: page 0, row 0)
    xor a
    ld (SndSong),a
    ld (SndEff),a
    ld (SndUsed),a
    call OptLoop
    ld a,(SndUsed)
    or a
    jr z,@quiet
    call StopAll                 ; a test sound: off, and the title's music again (request $81, as the title starts it)
    ld a,$81
    ld (Sound),a
@quiet:
    call WriteTitle
    ld hl,Shadow                 ; the menu's black screen again
    ld de,Outside
    call FillShadow
    jp TitleExitMenu

; ---- the OPTIONS pages (title and pause) -----------------------------------------------------
; C = the page, B = the row (= the page's row count on - PAGE -). Up / down move, left / right /
; button 2 change (SET DEFAULTS: button 2), on < PAGE > they turn the page; PAUSE asks SET
; DEFAULTS?; button 1 returns. Every page is copied with $229C: rows 0-22.
OptLoop:
    call ShowTiles          ; (waits a frame; $20F5 copies only rows 0-19)
    ld a,(PauseNew)
    or a
    jp nz,@ask
    ld a,(PadNew)
    ld e,a
    bit 4,e
    jp nz,@back
    bit 0,e
    jp z,@notup
    ld a,b
    or a
    jr nz,+
    call PageCount
    ld b,a
    jp @moved
+:  dec b
    jp @moved
@notup:
    bit 1,e
    jp z,@notdown
    call PageCount
    cp b
    jr z,+
    inc b
    jp @moved
+:  ld b,0
    jp @moved
@notdown:
    ld a,e
    and $2C                      ; left, right, button 2
    jp z,OptLoop
    call PageCount
    cp b
    jp nz,@change
    ld a,c                       ; < PAGE >: the next or the one before
    bit 2,e
    jr nz,+
    inc a
    cp PAGES
    jr c,++
    xor a
    jr ++
+:  or a
    jr nz,+
    ld a,PAGES
+:  dec a
++: cp PAGE_SND                  ; SOUND TEST: on the title only (in play go on the same way)
    jr nz,@pageset
    ld c,a
    ld a,(State)
    or a
    ld a,c
    jr z,@pageset
    bit 2,e
    jr nz,@pageleft
    inc a
    jr @pageset
@pageleft:
    dec a
@pageset:
    ld c,a
    call PageCount
    ld b,a
    jp @moved
@change:
    call RowRecord               ; IX = the row
    ld a,(ix+4)                  ; SOUND TEST: button 2 plays (left / right pick the number as any value)
    cp SND_MARK
    jr nz,@plain
    bit 5,e
    jp nz,@play
@plain:
    ld a,(ix+2)
    or (ix+3)
    jr nz,+
    bit 5,e                      ; SET DEFAULTS
    jp z,OptLoop
@ask:
    ld a,$AB
    ld (Sound),a
    call AskDefaults
    call OptDraw
    jp OptLoop
+:  call RowGet                  ; A = its value
    bit 2,e
    jr nz,+
    inc a
    cp (ix+5)
    jr c,++
    xor a
    jr ++
+:  or a
    jr nz,+
    ld a,(ix+5)
+:  dec a
++: call RowSet
    ld a,(ix+4)
    cp SND_MARK
    jr z,@moved                  ; (SOUND TEST is no setting)
    ld a,(State)                 ; the title: another row than GAME makes the game PLUS (else it would
    or a                         ; not apply)
    jr nz,@moved
    ld a,(ix+2)
    cp <GamePlus
    jr z,@moved
    ld a,1
    ld (GamePlus),a
@moved:
    ld a,$95
    ld (Sound),a
    call OptDraw
    jp OptLoop
@play:                           ; SOUND TEST: SONG n = request $81 + n, EFFECT n = $90 + n, STOP = the game's "stop all"
    ld a,1
    ld (SndUsed),a
    ld a,(ix+2)
    or (ix+3)
    jr z,@stop
    call RowGet                  ; A = the number
    ld d,a
    ld a,(ix+2)
    cp <SndSong
    ld a,d
    ld e,$90                     ; (BC = row / page stay)
    jr nz,@request
    ld e,$81
@request:
    add a,e
    ld (Sound),a
    jp OptLoop
@stop:
    call StopAll
    jp OptLoop
@back:
    ld a,$AB
    ld (Sound),a
    ret

; the game's own "stop all" ($83EF, bank 6): the driver's requests and channel slots ($DE05-$DF8F) cleared, the PSG channels off
StopAll:
    push bc
    push de
    push hl
    di
    ld hl,$DE05
    ld de,$DE06
    ld bc,$018A
    ld (hl),0
    ldir
    ld hl,PsgOff
    ld bc,$0A7F
    otir
    ei
    pop hl
    pop de
    pop bc
    ret
PsgOff:      .db $80, $00, $A0, $00, $C0, $00, $9F, $BF, $DF, $FF

; NO / YES, NO first (button 2 chooses; button 1 or PAUSE = no). YES: everything but GAME back to
; the original game.
AskDefaults:
    push bc
    ld de,Shadow+9*64+7*2
    ld bc,$1207
    call DrawBox
    ld hl,StrAsk
    ld de,Shadow+10*64+9*2
    call PutText
    ld a,(State)                 ; "?" is in the title's font only (in play that tile is a mark)
    or a
    jr nz,+
    ld a,$ED
    ld (Shadow+10*64+21*2),a
    ld a,T_ATTR
    ld (Shadow+10*64+21*2+1),a
+:
    ld hl,StrNo
    ld de,Shadow+12*64+15*2
    call PutText
    ld hl,StrYes
    ld de,Shadow+13*64+15*2
    call PutText
    ld b,0                       ; NO
    call AskCursor
@loop:
    call ShowTiles          ; (waits a frame; $20F5 copies only rows 0-19)
    ld a,(PauseNew)
    or a
    jr nz,@done
    ld a,(PadNew)
    ld e,a
    bit 4,e
    jr nz,@done
    bit 5,e
    jr nz,@chosen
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
@chosen:
    ld a,b
    or a
    jr z,@done
    ld hl,Settings
    ld b,SETTINGS-1              ; (GAME, the last byte, stays)
    xor a
-:  ld (hl),a
    inc hl
    djnz -
    ld (HalfMoney),a
@done:
    ld a,$AB
    ld (Sound),a
    pop bc
    ret

AskCursor:                       ; before NO (B = 0) or YES
    ld hl,OwnColour
    ld de,Inside
    ld a,b
    or a
    jr z,+
    ex de,hl
+:  ld (Shadow+12*64+13*2),hl
    ld (Shadow+13*64+13*2),de
    ret

; ---- rows ----
PageTable:                       ; -> HL = the page's table: title text, its column, rows, records
    push de
    ld a,c
    or a
    jr nz,+
    ld a,(State)
    or a
    jr nz,+
    ld hl,Page1T                 ; the title's first page has GAME
    pop de
    ret
+:  ld a,c
    add a,a
    ld e,a
    ld d,0
    ld hl,PageList
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    ex de,hl
    pop de
    ret
PageCount:                       ; -> A = rows on page C
    push hl
    call PageTable
    inc hl
    inc hl
    inc hl
    ld a,(hl)
    pop hl
    ret
RowRecord:                       ; -> IX = the record of row B on page C
    push de
    push hl
    call PageTable
    ld de,4
    add hl,de
    ld a,b
    add a,a
    ld e,a
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    push de
    pop ix
    pop hl
    pop de
    ret
RowGet:                          ; -> A = the value of record IX
    push hl
    ld l,(ix+2)
    ld h,(ix+3)
    ld a,(ix+4)                  ; a bit of a flag byte, or 0 = the whole byte
    or a
    jr z,@byte
    cp SND_MARK
    jr z,@byte
    cp TP_MASK
    jr nz,+
    and (hl)                     ; two bits at the top: 0-2
    rlca
    rlca
    jr @out
+:  cp SW_MASK
    jr nz,+
    and (hl)                     ; SWORD WIDTH: the two low bits
    jr @out
+:
    and (hl)
    jr z,@out
    ld a,1
    jr @out
@byte:
    ld a,(hl)
    cp (ix+5)
    jr c,@out
    xor a
@out:
    pop hl
    ret
RowSet:                          ; A = the new value of record IX
    push hl
    ld l,(ix+2)
    ld h,(ix+3)
    push de
    ld d,a
    ld a,(ix+4)
    or a
    jr nz,@flag
    ld (hl),d
    jr @out
@low:                            ; SWORD WIDTH: the value into the low two bits
    ld a,(hl)
    and $FC
    or d
    ld (hl),a
    jr @out
@two:                            ; TELEPORT: the value into the top two bits
    ld a,d
    rrca
    rrca
    ld d,a
    ld a,(hl)
    and $3F
    or d
    ld (hl),a
    jr @out
@flag:
    cp SND_MARK
    jr nz,@notsnd
    ld (hl),d
    jr @out
@notsnd:
    cp TP_MASK
    jr z,@two
    cp SW_MASK
    jr z,@low
    ld e,a
    ld a,d
    or a
    ld a,e
    jr z,+
    or (hl)
    ld (hl),a
    jr @out
+:  cpl
    and (hl)
    ld (hl),a
@out:
    pop de
    pop hl
    ret

; ---- drawing ----
.DEFINE WIN_T       2
.DEFINE ROW_FIRST   7
.DEFINE ROW_PAGE    19
FillShadow:                      ; HL = the shadow, DE = the name table word; all 24 rows
    push bc
    ld bc,$300
-:  ld (hl),e
    inc hl
    ld (hl),d
    inc hl
    dec bc
    ld a,b
    or c
    jr nz,-
    pop bc
    ret

OptDraw:                         ; the whole page C with the cursor on row B
    push bc
    ld hl,Shadow
    ld de,T_ATTR*256+T_SPACE
    call FillShadow
    ld de,Shadow+WIN_T*64+2*2
    ld bc,$1C15
    call DrawBox
    pop bc
    push bc
    call PageTable
    ld e,(hl)                    ; the title and its column
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    push de
    add a,a
    ld e,a
    ld d,0
    ld hl,Shadow+4*64
    add hl,de
    ex de,hl
    pop hl
    call PutText
    ; the footer: n OF 5
    ld a,(State)                 ; in play the SOUND TEST page is not counted
    or a
    ld a,c
    jr z,@pagenr
    cp PAGE_SND
    jr c,@pagenr
    dec a
@pagenr:
    add a,$F1
    ld (Shadow+(WIN_T+20)*64+13*2),a
    ld a,T_ATTR
    ld (Shadow+(WIN_T+20)*64+13*2+1),a
    ld a,(State)
    or a
    ld a,$F6                     ; 6 pages on the title, 5 in play
    jr z,@total
    ld a,$F5
@total:
    ld (Shadow+(WIN_T+20)*64+18*2),a
    ld a,T_ATTR
    ld (Shadow+(WIN_T+20)*64+18*2+1),a
    ld hl,StrOf
    ld de,Shadow+(WIN_T+20)*64+14*2
    call PutText
    ld hl,StrPage
    ld de,Shadow+ROW_PAGE*64+12*2
    call PutText
    ; the rows
    call PageCount
    ld b,0
    or a
    jr z,@cursor
@row:
    push af
    call RowRecord
    call DrawRow
    pop af
    inc b
    cp b
    jr nz,@row
    ld a,c
    cp PAGES-1                   ; OTHER: VERSION below SET DEFAULTS, a line to read: no row for the cursor
    jr nz,@cursor
    ld hl,StrVersion
    ld de,Shadow+(ROW_FIRST+2)*64+5*2
    call PutText
    ld hl,StrVersionNr
    ld de,Shadow+(ROW_FIRST+2)*64+(28-VERSION_LEN)*2
    call PutText
@cursor:
    pop bc
    push bc
    call PageCount
    ld hl,Shadow+ROW_PAGE*64+10*2
    cp b
    jr z,+
    ld a,b
    call RowAddr
    ld de,3*2
    add hl,de
+:  ld de,OwnColour
    ld (hl),e
    inc hl
    ld (hl),d
    pop bc
    ret
RowAddr:                         ; A = row -> HL = its line in the shadow, column 0
    add a,a
    add a,ROW_FIRST
    ld l,a
    ld h,0
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,Shadow
    add hl,de
    ret
DrawRow:                         ; IX = its record, B = the row: the label and the value
    push bc
    ld a,b
    call RowAddr
    push hl
    ld de,5*2
    add hl,de
    ex de,hl
    ld l,(ix+0)
    ld h,(ix+1)
    call PutText
    pop de                       ; DE = the line
    ld a,(ix+2)
    or (ix+3)
    jr z,@out                    ; SET DEFAULTS has no value
    push de
    call RowGet
    add a,a
    ld e,a
    ld d,0
    ld l,(ix+6)
    ld h,(ix+7)
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)                    ; DE = the value's name
    ld h,d
    ld l,e
    ld c,28                      ; right-aligned to column 27
-:  ld a,(hl)
    or a
    jr z,+
    inc hl
    dec c
    jr -
+:  ld a,c
    add a,a
    ld l,a
    ld h,0
    pop bc                       ; BC = the line
    add hl,bc
    ex de,hl                     ; HL = the name, DE = where
    call PutText
@out:
    pop bc
    ret

; ---- the pages ----
.DEFINE PAGES       6                ; the title has all of them, play all but SOUND TEST
.DEFINE PAGE_SND    4
.MACRO PAGE_HEAD ARGS TEXT, LEN, COUNT
    .dw TEXT
    .db (32-LEN)/2, COUNT
.ENDM
PageList:   .dw Page1, Page2, Page3, Page4, PageS, Page5
Page1T:     PAGE_HEAD StrMultipliers, 11, 4
            .dw RowGame, RowMoney, RowDmgOut, RowDmgIn
Page1:      PAGE_HEAD StrMultipliers, 11, 3
            .dw RowMoney, RowDmgOut, RowDmgIn
Page2:      PAGE_HEAD StrTravel, 6, 2
            .dw RowWalk, RowTp
Page3:      PAGE_HEAD StrHelpers, 7, 3
            .dw RowTorch, RowSword, RowCrystal
Page4:      PAGE_HEAD StrCheats, 6, 6
            .dw RowLife, RowMagic, RowKnock, RowFree, RowKeep, RowRust
PageS:      PAGE_HEAD StrSound, 10, 3           ; SOUND TEST (title only)
            .dw RowSong, RowEff, RowStop
Page5:      PAGE_HEAD StrOther, 5, 1
            .dw RowDefaults                                              ; SET DEFAULTS: the last row of the last page (VERSION: OptDraw)

; label, byte, flag bit (0 = the byte is the value), values, their names
.MACRO ROW ARGS LABEL, ADDR, MASK, COUNT, NAMES
    .dw LABEL, ADDR
    .db MASK, COUNT
    .dw NAMES
.ENDM
RowGame:     ROW StrGame,     GamePlus,   0,          2,  GameNames
RowMoney:    ROW StrMoney,    OptMoney,   0,          11, MultNames11
RowDmgOut:   ROW StrDmgOut,   OptDmgOut,  0,          8,  MultNames8
RowDmgIn:    ROW StrDmgIn,    OptDmgIn,   0,          8,  MultNames8
RowWalk:     ROW StrWalk,     WalkSpeed,  0,          3,  WalkNames
RowTp:       ROW StrTeleport,  OptFlags,   TP_MASK,    3,  TpNames
RowLife:     ROW StrLife,     OptFlags,   FL_LIFE,    2,  OnOffNames
RowMagic:    ROW StrMagic,    OptFlags,   FL_MAGIC,   2,  OnOffNames
RowKnock:    ROW StrKnock,    OptFlags,   FL_KNOCK,   2,  OnOffNames
RowFree:     ROW StrFree,     OptFlags,   FL_FREE,    2,  OnOffNames
RowKeep:     ROW StrKeep,     OptFlags,   FL_KEEP,    2,  OnOffNames
RowDefaults: ROW StrDefaults, 0,          0,          0,  0
RowSword:    ROW StrSword,    SwordWidth, SW_MASK,    3,  SwordNames
RowCrystal:  ROW StrCrystal,  OptFlags,   FL_CRYSTAL, 2,  OnOffNames
RowTorch:    ROW StrTorch,    SwordWidth, SW_TORCH,   2,  OnOffNames
RowRust:     ROW StrRust,     SwordWidth, SW_RUST,    2,  OnOffNames
RowSong:     ROW StrSong,     SndSong,    SND_MARK,   15, NumNames
RowEff:      ROW StrEffect,   SndEff,     SND_MARK,   31, NumNames
RowStop:     ROW StrStop,     0,          SND_MARK,   0,  0

GameNames:   .dw StrNormal, StrPlus
NumNames:    .dw StrN01, StrN02, StrN03, StrN04, StrN05, StrN06, StrN07, StrN08, StrN09, StrN10, StrN11, StrN12, StrN13, StrN14, StrN15, StrN16, StrN17, StrN18, StrN19, StrN20, StrN21, StrN22, StrN23, StrN24, StrN25, StrN26, StrN27, StrN28, StrN29, StrN30, StrN31
MultNames11: .dw StrX1, StrX2, StrX4, StrX6, StrX8, StrX10, StrX25, StrX50, StrX100, StrX0, StrHalf
MultNames8:  .dw StrX1, StrX2, StrX4, StrX6, StrX8, StrX10, StrX0, StrHalf
WalkNames:   .dw StrX1, StrX2, StrX4
OnOffNames:  .dw StrOff, StrOn
TpNames:     .dw StrOff, StrVisited, StrAll
SwordNames:  .dw StrOff, Str4Px, Str8Px

.MACRO TEXT
    .asc \1
    .db 0
.ENDM
StrPause:   TEXT "- PAUSE -"
StrMap:     TEXT "MAP"
StrOptions: TEXT "OPTIONS"
StrNewGame: TEXT "NEW GAME"
StrLoadData: TEXT "LOAD DATA"
StrMultipliers: TEXT "MULTIPLIERS"
StrTravel:  TEXT "TRAVEL"
StrHelpers: TEXT "HELPERS"
StrCheats:  TEXT "CHEATS"
StrOther:   TEXT "OTHER"
StrSound:   TEXT "SOUND TEST"
StrSong:    TEXT "SONG"
StrEffect:  TEXT "EFFECT"
StrStop:    TEXT "STOP"
StrN01:    TEXT "01"
StrN02:    TEXT "02"
StrN03:    TEXT "03"
StrN04:    TEXT "04"
StrN05:    TEXT "05"
StrN06:    TEXT "06"
StrN07:    TEXT "07"
StrN08:    TEXT "08"
StrN09:    TEXT "09"
StrN10:    TEXT "10"
StrN11:    TEXT "11"
StrN12:    TEXT "12"
StrN13:    TEXT "13"
StrN14:    TEXT "14"
StrN15:    TEXT "15"
StrN16:    TEXT "16"
StrN17:    TEXT "17"
StrN18:    TEXT "18"
StrN19:    TEXT "19"
StrN20:    TEXT "20"
StrN21:    TEXT "21"
StrN22:    TEXT "22"
StrN23:    TEXT "23"
StrN24:    TEXT "24"
StrN25:    TEXT "25"
StrN26:    TEXT "26"
StrN27:    TEXT "27"
StrN28:    TEXT "28"
StrN29:    TEXT "29"
StrN30:    TEXT "30"
StrN31:    TEXT "31"
StrPage:    TEXT "- PAGE -"
StrOf:      TEXT " OF "
StrGame:    TEXT "GAME"
StrMoney:   TEXT "MONEY"
StrDmgOut:  TEXT "DAMAGE OUT"
StrDmgIn:   TEXT "DAMAGE IN"
StrWalk:    TEXT "WALK SPEED"
StrLife:    TEXT "INFINITE LIFE"
StrMagic:   TEXT "INFINITE MAGIC"
StrKnock:   TEXT "NO KNOCKBACK"
StrFree:    TEXT "FREE SHOPS"
StrKeep:    TEXT "KEEP MONEY ON DEATH"
StrDefaults: TEXT "SET DEFAULTS"
StrVersion: TEXT "VERSION"
StrVersionNr: TEXT PATCH_VERSION
StrSword:   TEXT "SWORD WIDTH"
StrCrystal: TEXT "CRYSTAL RETURN"
StrTorch:   TEXT "AUTO TORCH"
StrRust:    TEXT "RUST FREE"
StrNormal:  TEXT "NORMAL"
StrPlus:    TEXT "PLUS"
StrOff:     TEXT "OFF"
StrOn:      TEXT "ON"
Str4Px:     TEXT "4 PX"
Str8Px:     TEXT "8 PX"
StrX0:      TEXT "X0"
StrHalf:    TEXT "X0.5"
StrX1:      TEXT "X1"
StrX2:      TEXT "X2"
StrX4:      TEXT "X4"
StrX6:      TEXT "X6"
StrX8:      TEXT "X8"
StrX10:     TEXT "X10"
StrX25:     TEXT "X25"
StrX50:     TEXT "X50"
StrX100:    TEXT "X100"
StrAsk:     TEXT "SET DEFAULTS"
StrNo:      TEXT "NO"
StrYes:     TEXT "YES"
StrTeleport: TEXT "TELEPORT"
StrVisited: TEXT "VISITED"
StrAll:     TEXT "ALL"
StrTowns:   TEXT "TOWNS"
StrLabyrinths: TEXT "LABYRINTHS"
StrOfTwo:   TEXT " OF 2"
StrNone:    TEXT "NONE YET"
StrWorld:   TEXT "WORLD"
StrEntrance: TEXT "ENTRANCE"
StrOfMaps:  TEXT " OF "
StrVillage: TEXT "THE FIRST VILLAGE"
StrNumibi:  TEXT "NUMIBI"
StrEren:    TEXT "EREN"
StrSid:     TEXT "SID"
StrKari:    TEXT "KARI-KARI"
StrDagorald: TEXT "DAGORALD"
StrSaylun:  TEXT "SAYLUN"
StrHalls:   TEXT "HALLS"
StrRiksas:  TEXT "RIKSAS"
StrAires:   TEXT "AIRES"
StrLab1:    TEXT "LABYRINTH 1"
StrLab2:    TEXT "LABYRINTH 2"
StrLab3:    TEXT "LABYRINTH 3"
StrLab4:    TEXT "LABYRINTH 4"
StrLab5:    TEXT "LABYRINTH 5"
StrLab6:    TEXT "LABYRINTH 6"
StrLab7:    TEXT "LABYRINTH 7"
StrLab8:    TEXT "LABYRINTH 8"
StrLab9:    TEXT "LABYRINTH 9"
StrCastle:  TEXT "THE CASTLE"
.ENDS
