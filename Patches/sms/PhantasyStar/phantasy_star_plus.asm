; Phantasy Star Plus - our own ROM patch for Phantasy Star (USA, Europe) (Rev A)
; (512 KB, CRC32 00BEF1D7). Built by Tools/sms/ps_build_patch.py with WLA-DX (External/wla-dx):
; the user's ROM, padded to 1 MB with $FF, is the background image; this file only says what
; changes. No ROM content is stored here. ROM facts: RESEARCH.md.
;
; Stage 1: the ROM grows to 1 MB (banks 32-63 = new space), bank 32 starts with an ID block, and
;   the name-entry screen's loader moves from bank 1 to bank 32, which frees room in the two
;   fixed banks for the stubs of the next stages. The game plays exactly as before.
;
; Memory: banks 0 and 1 are always in slots 0 / 1 ($0000-$7FFF), slot 2 ($8000-$BFFF) is switched
; by the game (register $FFFF, readable in the RAM mirror) and also shows the battery RAM when
; $FFFC bit 3 is set. Our code lives in the new banks (slot 2): code there must never switch slot 2
; or map the battery RAM itself; that goes through stubs in the freed room of bank 1. Every bank
; switch uses a constant and every jump has a fixed target, so the PC recompiler can follow it.
;
; Freed room (the build tool moves what was there to bank 32, see moved.inc):
;   $4034-$40C4  GameMode_LoadNameInput + its sprite data (145 bytes)
;   $4166-$42AB  the name screen's layout code, palettes and tile map (326 bytes)

.MEMORYMAP
DEFAULTSLOT 2
SLOT 0 $0000 $4000
SLOT 1 $4000 $4000
SLOT 2 $8000 $4000
.ENDME

.ROMBANKSIZE $4000
.ROMBANKS 64
.EMPTYFILL $FF

.BACKGROUND "background.sms"       ; written by ps_build_patch.py into the build folder
.UNBACKGROUND $80000 $FFFFF        ; banks 32-63: free for our sections
.UNBACKGROUND $04034 $040C4        ; bank 1: GameMode_LoadNameInput (moved)
.UNBACKGROUND $04166 $042AB        ; bank 1: the name screen layout (moved)

; Header: the original values (export SMS, size code $0 = 256 KB, which is what Rev A declares:
; the BIOS only checks that range, so the new banks do not change the size code). WLA writes the
; new checksum.
.SMSHEADER
    PRODUCTCODE $00, $95, $0
    VERSION $3
    REGIONCODE 4
    RESERVEDSPACE $FF, $FF
    ROMSIZE $0
    CHECKSUMSIZE 256*1024
.ENDSMS

.DEFINE GameModeLoadNameEntry $00DE   ; GameModeTbl entry $10 (LoadNameInput)
.DEFINE FadeInScreen          $02FD   ; clears the sprites and fades in; LoadNameInput ended here

.BANK 32 SLOT 2
.ORG $0000
.SECTION "id_block" FORCE
    .DB "PHANTASY STAR PLUS", 0
    .DB 1                           ; format
    .DB 1                           ; level = the stage built
.ENDS

; the moved code and data (generated from the user's ROM into the build folder)
.INCLUDE "moved.inc"

; --- the game-mode table now enters name entry through our stub ---------------------------------
.BANK 0 SLOT 0
.ORGA GameModeLoadNameEntry
.SECTION "hook_load_name_entry" OVERWRITE
    .DW Stub_LoadNameEntry
.ENDS

; --- stubs in the freed room of bank 1 ----------------------------------------------------------
.BANK 1 SLOT 1
.SECTION "stub_load_name_entry" FREE
Stub_LoadNameEntry:
    ld a, ($FFFF)
    push af
    ld a, :Moved_LoadNameEntry
    ld ($FFFF), a
    call Moved_LoadNameEntry
    pop af
    ld ($FFFF), a
    jp FadeInScreen
.ENDS
