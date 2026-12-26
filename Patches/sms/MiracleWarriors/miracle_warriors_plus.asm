; Miracle Warriors Plus - our own ROM patch of "Miracle Warriors - Seal of The Dark Lord".
; Built by Tools/sms/mw_build_patch.py from the user's ROM (No-Intro CRC32 0E333B6E), padded to
; 512 KB and used as the background image: only what is written here changes.
;
; What it adds: PAUSE opens our menu (STATS, OPTIONS) on the overworld, in towns and in caverns,
; and OPTIONS on the title screen; in a battle it starts AUTO BATTLE. ROM facts:
; Docs/notes/miracle-warriors.md and RESEARCH.md.
;
; GAME (NORMAL / PLUS) is the first row of the title's OPTIONS. NORMAL is the game as released: every setting
; off and no Pause menu. A new game takes the title's settings; a save keeps its own (one with none takes the
; title's). "(C) PLUS 2026" is on the title screen.
;
; Layout: hook sites in the game jump to small stubs in free bytes of banks 0 and 1; the code is in
; bank 16 (slot 2). The game's own slot-2 bank is kept in SavedBank while a hook runs.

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

.BACKGROUND "background.sms"     ; written by mw_build_patch.py into the build folder
.UNBACKGROUND $40000 $7FFFF      ; banks 16-31: free for our sections
.UNBACKGROUND $07EA9 $07FEF      ; bank 1: the original $FF padding before the header
.UNBACKGROUND $0003B $00065      ; bank 0: the unused bytes before the NMI handler
.UNBACKGROUND $0002D $00037     ; bank 0: the unused bytes before the IRQ vector
.UNBACKGROUND $02451 $0248A     ; bank 0: decimal add / subtract routines nothing calls

; The original header values (checksum range aside), size code $1 = 512 KB.
.SMSHEADER
    PRODUCTCODE $00, $75, $0
    VERSION $0
    REGIONCODE 4
    RESERVEDSPACE $FF, $FF
    ROMSIZE 1
    CHECKSUMSIZE 512*1024
.ENDSMS

; Text: the game's font (tile = code). $FF ends a string.
.ASCIITABLE
MAP " " = 0
MAP "A" TO "Z" = 1
MAP "0" TO "9" = $46
MAP "," = $1B
MAP "." = $1C
MAP "!" = $3E
MAP "?" = $3F
.ENDA

.INCLUDE "version.inc"           ; PATCH_VERSION, VERSION_LEN (made by mw_build_patch.py from app_info.toml)

; ---- the game's routines ----
.DEFINE SetVram     $0008        ; DE -> VDP control port
.DEFINE WaitVbl     $2079        ; wait one frame (the frame interrupt reads the pad into PadNew)
.DEFINE SaveNt      $3D2D        ; name table $3800, 1536 bytes -> $D400
.DEFINE LoadNt      $3D39        ; ... and back (display off)
.DEFINE DispOff     $3DC8
.DEFINE DispOn      $3DCE
.DEFINE ClearScreen $3DA7        ; sprites off, name table cleared (display off)
.DEFINE LoadFont    $28D4        ; the font and window tiles (maps bank 3 in slot 2!)
.DEFINE GamePalette $3DD4
.DEFINE BackdropBlack $208A     ; VDP register 7 = 2, as the game has it in play
.DEFINE SfxMove     $2A06        ; the menu cursor sound (also ours for choosing: $2A0C is a battle effect)
.DEFINE Rand        $243A
.DEFINE Mul16       $248B        ; DE:HL = DE * BC
.DEFINE Div16       $249F        ; HL = HL / DE, the rest in DE
.DEFINE PadNew      $C485        ; bits: 0 up, 1 down, 2 left, 3 right, 4 button 1, 5 button 2

; ---- window tiles (the game's menu box) ----
.DEFINE T_TL        $50
.DEFINE T_TOP       $51
.DEFINE T_TR        $52
.DEFINE T_LEFT      $53
.DEFINE T_RIGHT     $54
.DEFINE T_BL        $44
.DEFINE T_BOT       $55
.DEFINE T_BR        $45
.DEFINE T_CURSOR    $3B

; ---- our settings: in the block the game saves ($C400-$C8FF), one byte each, 0 = original ----
.DEFINE Options     $C4EF
.DEFINE OPT_AUTO    0            ; AUTO BATTLE: 0 OFF, 1 EVEN, 2 BEST (added in front: the others keep their bytes)
.DEFINE OPT_EXP     1
.DEFINE OPT_GUILD   2
.DEFINE OPT_FANGS   3
.DEFINE OPT_OUT     4
.DEFINE OPT_IN      5
.DEFINE OPT_POINTS  6
.DEFINE OPT_WALK    7
.DEFINE OPT_BATTLES 8
.DEFINE OPT_RUN     9
.DEFINE OPT_LIFE    10
.DEFINE OPT_SHOPS   11
.DEFINE OPT_FREEF   12
.DEFINE OPT_TELE    13           ; TELEPORT: 0 OFF, 1 SEEN (visited places), 2 ALL
.DEFINE OPT_GAME    14           ; 0 NORMAL, 1 PLUS (SET DEFAULTS keeps this and what follows)
.DEFINE OPT_VIS0    15           ; TELEPORT: the places visited (bit 0 the castle, 1-9 the towns) ...
.DEFINE OPT_VIS1    16           ; ... bit 0 of this byte (= place 8) .. bit 2 (the cavern, place 10)
.DEFINE OPT_BYTES   17
.DEFINE OPT_DEFAULTS $FF         ; the SET DEFAULTS row (no byte, no value)
.DEFINE OPT_EFFECT  $FE          ; SOUND TEST rows (title only): no setting byte, the numbers are in SndSong / SndEff
.DEFINE OPT_SONG    $FD
.DEFINE OPT_STOP    $FC

; ---- our work RAM (unused by the game; the boot code clears it) ----
.DEFINE PauseReq    $DE40        ; 1 = PAUSE was pressed
.DEFINE PauseStamp  $DE41        ; ... in this frame
.DEFINE FrameCnt    $DE42        ; counts frame interrupts
.DEFINE SavedBank   $DE43
.DEFINE MenuCur     $DE44        ; Pause menu: 0 STATS, 1 OPTIONS
.DEFINE Page        $DE45
.DEFINE Row         $DE46
.DEFINE OptPtr      $DE47        ; 2: the settings the OPTIONS page edits
.DEFINE OptDirty    $DE49        ; 1 = a full screen was drawn over the game
.DEFINE Attr        $DE4B        ; high byte for PutChar
.DEFINE NtPos       $DE4C        ; 2: next name table address
.DEFINE Halves      $DE4E        ; X0.5: bit 0 EXP, 1 guilders, 2 fangs, 3 character points
.DEFINE TitleOk     $DE4F        ; 1 = TitleOpts was read from the battery RAM
.DEFINE TitleOpts   $DE50        ; 17: what a new game starts with
.DEFINE TitleSum    $DE61        ; its check byte (must follow TitleOpts)
.DEFINE Count       $DE62
.DEFINE SpriteSave  $DE63        ; 64: the sprites' Y bytes ($C900) as they were when the menu opened ($DE63-$DEA2)
.DEFINE MenuN       $DEA3        ; Pause menu: 2 entries, 3 with TELEPORT on the overworld
.DEFINE MenuH       $DEA4        ; its box height
.DEFINE TeleN       $DEA5        ; TELEPORT list: the places shown
.DEFINE TeleCur     $DEA6
.DEFINE TeleSel     $DEA7        ; the place chosen ($FF = none)
.DEFINE TeleMap     $DEA8        ; 11: the places shown, by place number
.DEFINE SndSong     $DEC0        ; SOUND TEST: the song's number, 0-7 (shown 01-08)
.DEFINE SndEff      $DEC1        ; and the effect's, 0-30 (shown 01-31)
.DEFINE AutoOn      $DEC2        ; AUTO BATTLE: 1 = the party fights by itself
.DEFINE AutoSeen    $DEC3        ; the warnings the player went on after (SEEN_*)
.DEFINE AutoWarn    $DEC4        ; the last warning (SEEN_*), bit 7: its text is on the screen
.DEFINE AutoPad     $DEC5        ; buttons 1 and 2 at the last frame
.DEFINE AutoText    $DEC6        ; 1 = the next text of a spell is ours ($DB00)
.DEFINE AutoHit     $DEC7        ; 8: per character the enemy's hardest hit
.DEFINE AutoAble    $DECF        ; 4: 0 cannot attack, 1 could die of that hit, 2 can
.DEFINE AutoWeak    $DED3        ; 1 = that hit could kill somebody
.DEFINE AutoM       $DED4        ; the character looked at,
.DEFINE AutoWho     $DED5        ; the one chosen so far ($FF = nobody),
.DEFINE AutoLevel   $DED6        ; his level
.DEFINE AutoKey     $DED7        ; 2: his EXP bar / strength
.DEFINE AutoMin     $DED9
.DEFINE TitleTiles  $01B4        ; our letters on the title screen: VRAM $3680 (12 tiles, free there) ...
.DEFINE TagTiles    $01F0        ; ... and 8 over name table rows 24-27 (not shown; the title has no more)
.DEFINE SramTitle   $9A00        ; battery RAM $1A00 (the game's saves end at $19FF): the settings from OPT_EXP on, the
                                 ; check byte, OPT_AUTO (added last: a block from before it, with 0 there, is good)

; =============================================================================================
; hook sites

.BANK 0 SLOT 0
.ORGA $0006                      ; reset: was jr $0068 (the code after the NMI handler)
.SECTION "hook_reset" OVERWRITE
    jr ResetStub
.ENDS

.ORGA $003B                      ; 43 free bytes
.SECTION "nmi_stubs" FORCE
ResetStub:
    call $3F2B                   ; (was at $0068: sound off)
    jp $006B
PauseNmi:                        ; the Pause button: only noted
    push af
    ld a,1
    ld (PauseReq),a
    ld a,(FrameCnt)
    ld (PauseStamp),a
    pop af
    retn
SramCopy:                        ; LDIR with the battery RAM in slot 2 (interrupts off: the caller's job);
    ld a,$08                     ; the caller is in bank 16, which is back when this returns
    ld ($FFFC),a
    ldir
    ld a,$80
    ld ($FFFC),a
    ret
.ENDS

.ORGA $2451                      ; 58 bytes nothing uses
.SECTION "auto_stubs" FORCE
Hook_Tick:                       ; from $0135, in the frame interrupt (which puts the slot-2 bank back)
    ld a,16
    ld ($FFFF),a
    call TickH
    jp $3FA3
Hook_BattleMenu:                 ; from $0B3A: C = AUTO BATTLE answered
    call Enter16
    call BattleMenuH
    call Leave16
    ret c
    jp $40F8
Hook_SpellText:                  ; from $0D45: DE = the text's number
    call Enter16
    call SpellTextH
    jp Leave16
.ENDS

.ORGA $0066                      ; NMI: was retn (and the reset code from $0068)
.SECTION "hook_nmi" OVERWRITE
    jp PauseNmi
    nop
    nop
.ENDS

.ORGA $0135                      ; frame interrupt: was call $3FA3 (the second joypad port)
.SECTION "hook_tick" OVERWRITE
    call Hook_Tick
.ENDS

.ORGA $2E35                      ; overworld loop: was call $2F29
.SECTION "hook_walk_ow" OVERWRITE
    call Hook_WalkOw
.ENDS
.ORGA $2F29                      ; the move handlers' 16-frame gate: was ld a,($C44B) / or a / ret nz
.SECTION "hook_gate_ow" OVERWRITE
    call Hook_Gate
    ret nz
    nop
.ENDS
.ORGA $090A                      ; overworld encounter: was call $243A / cp $18
.SECTION "hook_enc_world" OVERWRITE
    call Hook_EncWorld
    nop
    nop
.ENDS
.ORGA $0925                      ; other encounters: was call $243A / cp $20
.SECTION "hook_enc_other" OVERWRITE
    call Hook_EncOther
    nop
    nop
.ENDS
.ORGA $03A0                      ; reward: fangs, guilders, character points (BC)
.SECTION "hook_fangs" OVERWRITE
    call Hook_Fangs
.ENDS
.ORGA $03A7
.SECTION "hook_guilders" OVERWRITE
    call Hook_Guilders
.ENDS
.ORGA $03B3                      ; was call z,$4AA1
.SECTION "hook_points" OVERWRITE
    call z,Hook_Points
.ENDS
.ORGA $0B3A                      ; the battle menu: was call $40F8
.SECTION "hook_battle_menu" OVERWRITE
    call Hook_BattleMenu
.ENDS
.ORGA $0B59                      ; no entry of the battle menu: was jp $0B14 (the menu again); now by way of the checks
.SECTION "hook_battle_member" OVERWRITE ; for the second menu's characters, which AUTO BATTLE answers at once
    jp $0B85
.ENDS
.ORGA $0D45                      ; a spell in a battle: was ld de,$0003 ("WHAT GOOD WILL A SPELL DO NOW?")
.SECTION "hook_spell_text" OVERWRITE
    call Hook_SpellText
.ENDS
.ORGA $0C96                      ; RETREAT: was ld a,($C145) (the monster's block value)
.SECTION "hook_retreat" OVERWRITE
    call Hook_Retreat
.ENDS
.ORGA $145A                      ; damage dealt HL: was ld c,l / ld b,h / jp $4878
.SECTION "hook_damage_out" OVERWRITE
    jp Hook_DamageOut
    nop
    nop
.ENDS
.ORGA $1570                      ; enemy hit HL on member 1-4: was ld c,l / ld b,h / call ...
.SECTION "hook_damage_in1" OVERWRITE
    call Hook_DamageIn1
    nop
    nop
.ENDS
.ORGA $162F
.SECTION "hook_damage_in2" OVERWRITE
    call Hook_DamageIn2
    nop
    nop
.ENDS
.ORGA $16E6
.SECTION "hook_damage_in3" OVERWRITE
    call Hook_DamageIn3
    nop
    nop
.ENDS
.ORGA $179D
.SECTION "hook_damage_in4" OVERWRITE
    call Hook_DamageIn4
    nop
    nop
.ENDS
.ORGA $20C1                      ; price check guilders: was or a / sbc hl,de / ret
.SECTION "hook_price_guilders" OVERWRITE
    jp Hook_PriceG
    nop
.ENDS
.ORGA $20CF                      ; price check fangs
.SECTION "hook_price_fangs" OVERWRITE
    jp Hook_PriceF
    nop
.ENDS

.BANK 1 SLOT 1
.ORGA $45CA                      ; the per-hit EXP bar add of member 1-4: was call $495D
.SECTION "hook_exp1" OVERWRITE
    call Hook_Exp
.ENDS
.ORGA $4632
.SECTION "hook_exp2" OVERWRITE
    call Hook_Exp
.ENDS
.ORGA $469A
.SECTION "hook_exp3" OVERWRITE
    call Hook_Exp
.ENDS
.ORGA $4702
.SECTION "hook_exp4" OVERWRITE
    call Hook_Exp
.ENDS
.ORGA $4A52                      ; paying guilders: was call $4969
.SECTION "hook_pay_guilders" OVERWRITE
    call Hook_PayG
.ENDS
.ORGA $4A92                      ; paying fangs
.SECTION "hook_pay_fangs" OVERWRITE
    call Hook_PayF
.ENDS
.ORGA $4DF6                      ; victory text: the fangs number: was call $4E78
.SECTION "hook_msg_fangs" OVERWRITE
    call Hook_MsgFangs
.ENDS
.ORGA $4E12                      ; ... the guilders number
.SECTION "hook_msg_guilders" OVERWRITE
    call Hook_MsgGuilders
.ENDS
.ORGA $4E19                      ; ... and its line: was ld hl,$4EE3 / ld bc,12 / ldir
.SECTION "hook_msg_tail" OVERWRITE
    call Hook_MsgTail
    nop
    nop
    nop
    nop
    nop
.ENDS
.ORGA $4F18                      ; town loop: was call $5007
.SECTION "hook_walk_town" OVERWRITE
    call Hook_WalkTown
.ENDS
.ORGA $5007
.SECTION "hook_gate_town" OVERWRITE
    call Hook_Gate
    ret nz
    nop
.ENDS
.ORGA $59E6                      ; fang dealer: was ld ($C434),bc (BC = 0)
.SECTION "hook_exchange" OVERWRITE
    call Hook_Exchange
    nop
.ENDS
.ORGA $65E4                      ; cavern loop: was call $682B
.SECTION "hook_walk_cave" OVERWRITE
    call Hook_WalkCave
.ENDS
.ORGA $682B
.SECTION "hook_gate_cave" OVERWRITE
    call Hook_Gate
    ret nz
    nop
.ENDS
.ORGA $6D1F                      ; title drawn (display still off): was call $3DCE
.SECTION "hook_title_hint" OVERWRITE
    call Hook_TitleHint
.ENDS
.ORGA $6D26                      ; title loop: was ld hl,($C482)
.SECTION "hook_title_loop" OVERWRITE
    call Hook_TitleLoop
.ENDS
.ORGA $6FA4                      ; a save was loaded into $C400-$C8FF: was call $29B8
.SECTION "hook_loaded" OVERWRITE
    call Hook_Loaded
.ENDS
.BANK 0 SLOT 0
.ORGA $02AE                      ; New Game: was ld hl,$0558
.SECTION "hook_new_game" OVERWRITE
    call Hook_NewGame
.ENDS

; =============================================================================================
; stubs (bank 1, 327 free bytes)
.BANK 1 SLOT 1
.ORGA $7EA9
.SECTION "mwplus_stubs" FORCE
Enter16:                         ; (AF kept)
    push af
    ld a,($FFFF)
    ld (SavedBank),a
    ld a,16
    ld ($FFFF),a
    pop af
    ret
Leave16:                         ; (AF kept)
    push af
    ld a,(SavedBank)
    ld ($FFFF),a
    pop af
    ret
Hook_WalkOw:
    call WalkPause
    jp $2F29
Hook_WalkTown:
    call WalkPause
    jp $5007
Hook_WalkCave:
    call WalkPause
    jp $682B
WalkPause:
    call Enter16
    call PauseCheck
    jp Leave16
Hook_Gate:                       ; NZ = no step this frame
    call Enter16
    call GateH
    jp Leave16
Hook_EncWorld:                   ; C = a battle
    call Enter16
    call EncWorldH
    jp Leave16
Hook_EncOther:
    call Enter16
    call EncOtherH
    jp Leave16
Hook_Exp:
    call Enter16
    call ExpH
    call Leave16
    jp $495D
Hook_Fangs:
    call Enter16
    call FangsH
    call Leave16
    jp $4A81
Hook_Guilders:
    call Enter16
    call GuildersH
    call Leave16
    jp $4A41
Hook_Points:
    call Enter16
    call PointsH
    call Leave16
    jp $4AA1
Hook_Retreat:                    ; -> A
    call Enter16
    call RetreatH
    jp Leave16
Hook_DamageOut:
    call Enter16
    call DamageOutH
    call Leave16
    ld c,l
    ld b,h
    jp $4878
Hook_DamageIn1:
    call DamageIn
    jp $45FD
Hook_DamageIn2:
    call DamageIn
    jp $4665
Hook_DamageIn3:
    call DamageIn
    jp $46CD
Hook_DamageIn4:
    call DamageIn
    jp $4735
DamageIn:
    call Enter16
    call DamageInH
    call Leave16
    ld c,l
    ld b,h
    ret
Hook_PriceG:                     ; carry clear = can pay
    call Enter16
    call PriceGH
    jp Leave16
Hook_PriceF:
    call Enter16
    call PriceFH
    jp Leave16
Hook_PayG:
    call Enter16
    call PayGH                   ; Z = pay
    jr PayEnd
Hook_PayF:
    call Enter16
    call PayFH
PayEnd:
    call Leave16
    jp z,$4969
    ret
Hook_Exchange:
    call Enter16
    call ExchangeH
    jp Leave16
Hook_MsgFangs:
    call Enter16
    call MsgFangsH
    jr MsgEnd
Hook_MsgGuilders:
    call Enter16
    call MsgGuildersH
MsgEnd:
    call Leave16
    jp $4E78
Hook_MsgTail:
    call Enter16
    call MsgTailH
    jp Leave16
Hook_NewGame:
    call Enter16
    call NewGameH
    call Leave16
    ld hl,$0558
    ret
Hook_Loaded:
    call Enter16
    call LoadedH
    call Leave16
    jp $29B8
Hook_TitleHint:
    call Enter16
    call TitleHintH
    call Leave16
    jp DispOn
Hook_TitleLoop:
    call Enter16
    call TitleLoopH              ; C = the OPTIONS page was shown
    call Leave16
    jr c,+
    ld hl,($C482)
    ret
+:  pop hl                       ; leave the title's state handler: the main loop draws the title again
    ret
FontStub:                        ; from bank 16: the font loader maps its own bank
    call LoadFont
    ld a,16
    ld ($FFFF),a
    ret
.ENDS

; =============================================================================================
; bank 16
.BANK 16 SLOT 2
.ORGA $8000
.SECTION "mwplus_code" FORCE

PlusMark:                        ; bank 16, offset 0: how the PC build knows this ROM (mw_qol.c)
    .db "MIRACLE WARRIORS PLUS", 0, 1

; ---- option hooks ---------------------------------------------------------------------------
; multipliers: the menu index -> factor; $FF = one half
Factors:     .db 1, 2, 4, 6, 8, 10, 25, 50, 100, 0, $FF
DmgFactors:  .db 1, 2, 4, 6, 8, 10, 0, $FF

; HL = HL * factor A (0..100), at most $FFFF. Changes A, BC, DE.
Multiply:
    or a
    jr nz,+
    ld hl,0
    ret
+:  ld e,l
    ld d,h
    ld b,a
    dec b
    ret z
-:  add hl,de
    jr c,+
    djnz -
    ret
+:  ld hl,$FFFF
    ret

; a reward / gain HL with menu index in A, its half bit in C. Keeps the half for next time when D = 1.
; -> HL. Changes A, BC, DE.
Reward:
    push de                      ; D = commit
    ld e,a
    ld d,0
    push hl
    ld hl,Factors
    add hl,de
    ld a,(hl)
    pop hl
    pop de
    cp $FF
    jp nz,Multiply
    ; one half: add the half left over from last time, keep the new remainder
    ld a,(Halves)
    and c
    jr z,+
    inc hl
+:  ld a,d
    or a
    jr z,++
    ld a,c
    cpl
    ld b,a
    ld a,(Halves)
    and b
    bit 0,l
    jr z,+
    or c
+:  ld (Halves),a
++: srl h
    rr l
    ret

ExpH:                            ; BC = the gain, HL = the bar (kept), DE = the limit (kept)
    ld a,(Options+OPT_EXP)
    or a
    ret z
    cp 11
    ret nc
    push de
    push hl
    ld h,b
    ld l,c
    ld c,1
    ld d,1
    call Reward
    bit 7,h
    jr z,+
    ld hl,$7FFF                  ; the bar is added to it: no wrap
+:  ld b,h
    ld c,l
    pop hl
    pop de
    ret

; BC = a reward, DE = the address of what it is added to, A = menu index, L = half bit
; -> BC scaled, at most $FFFF - the current amount
RewardBC:
    push de
    push bc
    ld c,l
    pop hl                       ; HL = reward
    ld d,1
    call Reward
    pop de                       ; DE = address
    push hl
    ex de,hl
    ld e,(hl)
    inc hl
    ld d,(hl)                    ; DE = current amount
    ld hl,$FFFF
    or a
    sbc hl,de                    ; HL = room
    pop de                       ; DE = scaled
    push hl
    or a
    sbc hl,de
    pop hl
    jr c,+                       ; scaled > room: the room
    ld h,d
    ld l,e
+:  ld b,h
    ld c,l
    ret

FangsH:
    ld a,(Options+OPT_FANGS)
    or a
    ret z
    cp 11
    ret nc
    push de
    push hl
    ld de,$C434
    ld l,4
    call RewardBC
    pop hl
    pop de
    ret
GuildersH:
    ld a,(Options+OPT_GUILD)
    or a
    ret z
    cp 11
    ret nc
    push de
    push hl
    ld de,$C430
    ld l,2
    call RewardBC
    pop hl
    pop de
    ret
PointsH:                         ; gains only (losses come through $4AAF)
    ld a,(Options+OPT_POINTS)
    or a
    ret z
    cp 11
    ret nc
    push de
    push hl
    ld de,$C436
    ld l,8
    call RewardBC
    pop hl
    pop de
    ret

; the victory text shows what will be added (the half is kept by the add that follows)
MsgFangsH:                       ; HL = fangs
    ld a,(Options+OPT_FANGS)
    ld c,4
    jr MsgScale
MsgGuildersH:                    ; HL = guilders
    ld a,(Options+OPT_GUILD)
    ld c,2
MsgScale:
    or a
    ret z
    cp 11
    ret nc
    push bc
    push de
    ld d,0
    call Reward
    pop de
    pop bc
    ret

; the guilders line is digits + "0 GUILDERS." and the box is 15 wide: with 5 digits drop the '.'
MsgTailH:
    ld a,($C305)
    or a
    jr nz,+
    ld hl,$4EE3
    ld bc,12
    ldir
    ret
+:  ld hl,$4EE3
    ld bc,10
    ldir
    ld a,($4EEE)
    ld (de),a
    inc de
    ret

; damage HL -> HL, menu index A; X0.5 rounds up (a hit never becomes nothing)
ScaleDamage:
    or a
    ret z
    cp 8
    ret nc
    push bc
    push de
    push hl
    ld e,a
    ld d,0
    ld hl,DmgFactors
    add hl,de
    ld a,(hl)
    pop hl
    cp $FF
    jr z,+
    call Multiply
    jr ++
+:  srl h
    rr l
    jr nc,++
    inc hl
++: pop de
    pop bc
    ret
DamageOutH:
    push af
    ld a,(Options+OPT_OUT)
    call ScaleDamage
    pop af
    ret
DamageInH:
    push af
    ld a,(Options+OPT_LIFE)
    cp 1
    jr nz,+
    ld hl,0
    pop af
    ret
+:  ld a,(Options+OPT_IN)
    call ScaleDamage
    pop af
    ret

; NZ = not this frame. One step every 16 / 8 / 4 frames ($C44B counts 0..15).
GateMasks:   .db 15, 7, 3
GateH:
    push de
    push hl
    ld a,(Options+OPT_WALK)
    cp 3
    jr c,+
    xor a
+:  ld e,a
    ld d,0
    ld hl,GateMasks
    add hl,de
    ld a,($C44B)
    and (hl)
    pop hl
    pop de
    ret

; BATTLES: NORMAL, DOUBLE, NONE, HALF; C = a battle (the game then does ret nc)
EncWorldLim: .db $18, $30, $00, $0C
EncOtherLim: .db $20, $40, $00, $10
EncWorldH:
    push hl
    ld hl,EncWorldLim
    jr EncH
EncOtherH:
    push hl
    ld hl,EncOtherLim
EncH:
    push bc
    ld a,(Options+OPT_BATTLES)
    and 3
    ld c,a
    ld b,0
    add hl,bc
    ld b,(hl)
    call Rand
    cp b
    pop bc
    pop hl
    ret

RetreatH:                        ; -> A = the monster's block value, 0 = the party always gets away
    ld a,(Options+OPT_RUN)
    cp 1
    jr z,+
    ld a,($C145)
    ret
+:  xor a
    ret

PriceGH:                         ; the game's `or a / sbc hl,de`; free: carry clear, HL not used
    push bc
    ld b,a
    ld a,(Options+OPT_SHOPS)
    cp 1
    jr PriceTail
PriceFH:
    push bc
    ld b,a
    ld a,(Options+OPT_FREEF)
    cp 1
PriceTail:
    ld a,b
    pop bc
    jr z,+
    or a
    sbc hl,de
    ret
+:  or a                         ; carry clear
    ret
PayGH:                           ; Z = pay, NZ = free
    ld a,(Options+OPT_SHOPS)
    cp 1
    jr PayTail
PayFH:
    ld a,(Options+OPT_FREEF)
    cp 1
PayTail:
    jr z,+
    xor a
    ret
+:  or a                         ; A = 1: NZ
    ret
ExchangeH:
    ld a,(Options+OPT_FREEF)
    cp 1
    ret z
    ld ($C434),bc
    ret

; ---- AUTO BATTLE ----------------------------------------------------------------------------
; One character attacks in a round, and the enemy hits back at him (or at everybody). His damage is the weapon and
; the level bonus less the enemy's defense: the same sum for all four, so no enemy has a weakness for a character,
; but for two things: GUY does eight times as much to the Skeleton, and one attack in four of MEDI has the
; weapon twice. The experience of a hit goes to the attacker, less the higher his level. So:
;   EVEN  the lowest level among those who win the fight alone (his least damage, the enemy's hardest hit in every
;         round) and still learn from this enemy; the same level: the shorter EXP bar. Nobody: as BEST
;   BEST  the hardest hitter among those who survive the enemy's next hit
; White monks, travellers and merchants (killing them costs character points, TALK does not) are talked to; with
; the points below zero the party leaves instead (the monk would hit everybody; leaving always works with them).
; It stops, with a text, before it attacks another enemy that costs points, and when the next hit could kill
; somebody; the next PAUSE then goes on.
; PAUSE in a battle starts it (every battle starts by hand), button 1 or 2 takes over. Off (NORMAL too): nothing here
; does anything. The PC build of the original game has the same in C (Common/sms/MiracleWarriors/mw_auto.c);
; Tools/sms/mw_auto_test.sh compares the two.
.DEFINE AUTO_EVEN   1
.DEFINE AUTO_BEST   2
.DEFINE SEEN_POINTS 1            ; AutoSeen / AutoWarn: it costs character points ...
.DEFINE SEEN_DANGER 2            ; ... the next hit could kill somebody
.DEFINE MON_SKELETON $36
.DEFINE MON_TREO    $58          ; (his battle has a menu of its own)

TickH:                           ; every frame interrupt, bank 16 in slot 2 (the interrupt puts the bank back)
    ld hl,FrameCnt
    inc (hl)
    in a,($DC)                   ; the game does not read the pad while its texts and waits run
    cpl
    and $30
    ld c,a
    ld hl,AutoPad
    ld a,(hl)
    cpl
    and c                        ; button 1 / 2 pressed since the last frame
    ld (hl),c
    ld hl,AutoOn
    bit 0,(hl)
    jr z,@off
    or a
    ret z
    ld (hl),0                    ; the player takes over: the menu is back in the next round
    ret
@off:
    ld a,(Options+OPT_AUTO)
    or a
    ret z
    ld a,(PauseReq)
    or a
    ret z
    ld a,($CD80)                 ; in a battle ...
    or a
    ret z
    ld a,($C179)                 ; ... with one of its menus open (the number of entries)
    or a
    ret z
    ld a,($C15D)
    cp MON_TREO
    ret z
    ld a,$10                     ; as button 1: every menu of a battle goes back to the battle menu, and there
    ld (PadNew),a                ; BattleMenuH sees the PAUSE
    ret

; The battle menu is about to open. -> C = answered: ($C468) = the choice as the menu leaves it ($8C-$8F, a
; character, goes past the second menu: $0B59)
BattleMenuH:
    ld a,(Options+OPT_AUTO)
    or a
    ret z
    push ix
    push iy
    ld a,(AutoOn)
    or a
    jr nz,@decide
    ld hl,AutoWarn
    ld a,(PauseReq)
    or a
    jr nz,@start
    ld a,(AutoSeen)              ; by hand: a danger accepted before does not count any more,
    and SEEN_POINTS
    ld (AutoSeen),a
    bit 7,(hl)                   ; and a warning counts only while the menu after it is open
    res 7,(hl)
    jr nz,@menu
    ld (hl),0
@menu:
    or a                         ; carry clear: the menu
    jr @end
@start:
    xor a
    ld (PauseReq),a
    ld a,(hl)
    and SEEN_POINTS|SEEN_DANGER
    ld (hl),0
    ld hl,AutoSeen
    or (hl)
    ld (hl),a
    ld a,1
    ld (AutoOn),a
@decide:
    call AutoDecide
    or a
    jr nz,@answer
    ld (AutoOn),a                ; stopped: B = why, HL = the text
    ld a,b
    or $80
    ld (AutoWarn),a
    ld a,1
    ld (AutoText),a
    ld de,$DB00                  ; the game's place for a text it puts together (its number is 0)
    ld bc,TXT_AUTO_MAX
    ldir
    ld a,$8B                     ; SPELL: "WHAT GOOD WILL A SPELL DO NOW?" and the menu again, with our text
@answer:
    ld ($C468),a
    scf
@end:
    pop iy
    pop ix
    ret

SpellTextH:                      ; -> DE = the text of a spell in a battle (was ld de,$0003), or ours
    ld de,$0003
    ld a,(AutoText)
    or a
    ret z
    ld e,0
    xor a
    ld (AutoText),a
    ret

; -> A = the choice ($88 RETREAT, $89 TALK, $8C-$8F a character's attack), or 0 and B = why not, HL = the text
AutoDecide:
    ld a,($C140)
    and $C0                      ; bit 7: killing it costs character points, bit 6: it can be talked to
    cp $C0
    jr nz,@enemy
    ld hl,($C436)
    ld de,32000                  ; = 0 points
    or a
    sbc hl,de
    ld a,$89
    ret nc
    dec a
    ret
@enemy:
    call AutoHits
    ld a,($C140)
    rlca
    jr nc,+
    ld a,(AutoSeen)
    and SEEN_POINTS
    ld b,SEEN_POINTS
    ld hl,TxtPoints
    jr z,@stop
+:  ld a,(AutoSeen)
    and SEEN_DANGER
    jr nz,@who
    ld a,($C141)                 ; it has an attack on everybody (bit 7) or puts to sleep and hits (bit 6):
    and $C0                      ; nobody may be too weak for a hit, else only the one who attacks counts
    jr z,@who
    ld a,(AutoWeak)
    or a
    jr nz,@danger
@who:
    ld a,(Options+OPT_AUTO)
    cp AUTO_EVEN
    jr nz,@best
    call AutoEven
    cp $FF
    jr nz,@attack
@best:
    ld a,2
    call AutoBest
    cp $FF
    jr nz,@attack
    ld a,(AutoSeen)
    and SEEN_DANGER
    jr z,@danger
    ld a,1
    call AutoBest
    cp $FF
    jr z,@danger                 ; (nobody can attack: the game does not ask then)
@attack:
    add a,$8C
    ret
@danger:
    ld b,SEEN_DANGER
    ld hl,TxtDanger
@stop:
    xor a
    ret

; AutoHit = the enemy's hardest hit on each character (as $152B works it out, with the largest roll), AutoAble = 0
; he cannot attack, 1 he can but that hit could kill him, 2 he can; AutoWeak = 1: it could kill somebody
AutoHits:
    xor a
    ld (AutoWeak),a
@next:
    ld (AutoM),a
    call MemberAt
    ld c,0
    ld a,(ix+0)                  ; dead, or not in the party
    or a
    jr z,@store
    ld a,(ix+$0A)
    or (ix+$0B)
    jr z,@store
    ld de,($C146)
    ld a,(ix+$04)                ; the level's, the shield's and the armor's percentages
    call Less
    ld a,(ix+$16)
    call Less
    ld a,(ix+$1C)
    call Less
    ld bc,256+15
    call Mul16
    ld l,h                       ; / 256
    ld h,0
    call DamageInH
    ex de,hl
    call HitAt
    ld (hl),e
    inc hl
    ld (hl),d
    ld l,(ix+$0A)
    ld h,(ix+$0B)
    or a
    sbc hl,de
    ld c,2
    jr z,+
    jr nc,++
+:  dec c
    ld a,c
    ld (AutoWeak),a
++: ld a,(ix+0)
    and $C0                      ; asleep
    jr z,@store
    ld c,0
@store:
    ld a,(AutoM)
    call AbleAt
    ld (hl),c
    ld a,(AutoM)
    inc a
    cp 4
    jr c,@next
    ret

; -> A = the lowest level that wins alone and learns something, $FF = nobody
AutoEven:
    ld a,$FF
    ld (AutoWho),a
    xor a
@next:
    ld (AutoM),a
    call MemberAt
    ld a,(AutoM)
    call AbleAt
    ld a,(hl)
    or a
    jp z,@skip
    ld a,(ix+1)
    cp 15                        ; the top level
    jr nc,@skip
    ld l,a                       ; the experience of a hit: the game's table, 16 bytes a level, by the enemy's class
    ld h,0
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,$4769
    add hl,de
    ld a,($C14C)
    ld e,a
    ld d,0
    add hl,de
    ld a,(hl)
    or a
    jr z,@skip
    call DamageOf
    ld a,h
    or l
    jr z,@skip
    push hl                      ; rounds = its HP / the damage, rounded up
    ld de,($C142)
    add hl,de
    dec hl
    pop de
    call Div16
    push hl
    call HitAt
    ld c,(hl)
    inc hl
    ld b,(hl)
    pop de
    call Mul16                   ; DE:HL = what he takes until then
    ld a,d
    or e
    jr nz,@skip
    ex de,hl
    ld l,(ix+$0A)
    ld h,(ix+$0B)
    or a
    sbc hl,de
    jr c,@skip
    jr z,@skip
    ld a,(AutoWho)
    cp $FF
    jr z,@take
    ld hl,AutoLevel
    ld a,(ix+1)
    cp (hl)
    jr c,@take
    jr nz,@skip
    ld l,(ix+6)
    ld h,(ix+7)
    ld de,(AutoKey)
    or a
    sbc hl,de
    jr nc,@skip
@take:
    ld a,(ix+1)
    ld (AutoLevel),a
    ld l,(ix+6)
    ld h,(ix+7)
    ld (AutoKey),hl
    ld a,(AutoM)
    ld (AutoWho),a
@skip:
    ld a,(AutoM)
    inc a
    cp 4
    jp c,@next
    ld a,(AutoWho)
    ret

; A = the least AutoAble that will do -> A = the hardest hitter, $FF = nobody
AutoBest:
    ld (AutoMin),a
    ld a,$FF
    ld (AutoWho),a
    xor a
@next:
    ld (AutoM),a
    call MemberAt
    ld a,(AutoM)
    call AbleAt
    ld a,(AutoMin)
    ld c,a
    ld a,(hl)
    cp c
    jr c,@skip
    call PowerOf                 ; four times his sum, for MEDI and the weapon once more: her average
    add hl,hl
    add hl,hl
    ld a,(AutoM)
    cp 2
    jr nz,+
    ld e,(ix+$10)
    ld d,(ix+$11)
    add hl,de
+:  ld a,(AutoWho)
    cp $FF
    jr z,@take
    push hl
    ld de,(AutoKey)
    or a
    sbc hl,de
    pop hl
    jr c,@skip
    jr z,@skip
@take:
    ld (AutoKey),hl
    ld a,(AutoM)
    ld (AutoWho),a
@skip:
    ld a,(AutoM)
    inc a
    cp 4
    jr c,@next
    ld a,(AutoWho)
    ret

; IX = character (AutoM) -> HL = what the damage formula $1432 starts from: weapon + level bonus
PowerOf:
    ld l,(ix+$10)
    ld h,(ix+$11)
    ld e,(ix+$02)
    ld d,(ix+$03)
    add hl,de
    ld a,(AutoM)
    dec a
    ret nz
    ld a,($C15D)                 ; GUY against the Skeleton ($1186)
    cp MON_SKELETON
    ret nz
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,de
    ret
; -> HL = the least his hit takes off the enemy
DamageOf:
    call PowerOf
    ex de,hl
    ld a,($C144)                 ; its defense
    call Less
    ex de,hl
    jp DamageOutH

; DE = DE * (100 - A) / 100, rounded down as the game does
Less:
    ld l,a
    ld a,100
    sub l
    ld c,a
    ld b,0
    call Mul16
    ld de,100
    call Div16
    ex de,hl
    ret
MemberAt:                        ; A = 0-3 -> IX = his block, $C500 + $40 * A
    rrca
    rrca
    ld l,a
    ld h,$C5
    push hl
    pop ix
    ret
HitAt:                           ; -> HL = his place in AutoHit
    ld a,(AutoM)
    add a,a
    add a,<AutoHit
    ld l,a
    ld h,>AutoHit
    ret
AbleAt:                          ; A = 0-3 -> HL = his place in AutoAble
    add a,<AutoAble
    ld l,a
    ld h,>AutoAble
    ret

; four lines of 15 in the game's message box ($62 = the next line, $63 = the end, $38 "!", $36 ".")
.DEFINE TXT_AUTO_MAX 60
TxtPoints:
    .asc "KILLING IT WILL"
    .db $62
    .asc "COST THEE FAME"
    .db $38, $62
    .asc "PAUSE AGAIN TO"
    .db $62
    .asc "FIGHT IT"
    .db $36, $63
TxtDanger:
    .asc "THE NEXT BLOW"
    .db $62
    .asc "COULD KILL"
    .db $38, $62
    .asc "PAUSE AGAIN TO"
    .db $62
    .asc "FIGHT ON"
    .db $36, $63
    .dsb 12, $63                 ; (the copy takes TXT_AUTO_MAX bytes)

; ---- settings of a new game -----------------------------------------------------------------
TitleSumOf:                      ; -> A = check byte of TitleOpts
    push hl
    push bc
    ld hl,TitleOpts
    ld b,OPT_BYTES
    ld a,$A5
-:  add a,(hl)
    inc hl
    djnz -
    pop bc
    pop hl
    ret
TitleLoad:                       ; once after power-on
    ld a,(TitleOk)
    or a
    ret nz
    inc a
    ld (TitleOk),a
    ld hl,SramTitle
    ld de,TitleOpts+OPT_EXP
    ld bc,OPT_BYTES              ; (one less, and the check byte)
    call SramCopy
    ld hl,SramTitle+OPT_BYTES
    ld de,TitleOpts+OPT_AUTO
    ld bc,1
    call SramCopy
    call TitleSumOf
    ld hl,TitleSum
    cp (hl)
    ret z
    ld hl,TitleOpts              ; never saved: the original game
    ld b,OPT_BYTES
-:  ld (hl),0
    inc hl
    djnz -
    ret
TitleToGame:                     ; the title's settings -> the game's: all 0 for NORMAL
    call TitleLoad
    ld a,(TitleOpts+OPT_GAME)
    cp 1
    jr nz,+
    ld hl,TitleOpts
    ld de,Options
    ld bc,OPT_BYTES
    ldir
    ret
+:  ld hl,Options
    ld b,OPT_BYTES
-:  ld (hl),0
    inc hl
    djnz -
    ret
LoadedH:                         ; a save with no setting at all (an original or a NORMAL one) takes the
    push af                      ; title's; else it keeps its own and is PLUS
    push bc
    push de
    push hl
    ld hl,Options
    ld b,OPT_BYTES
    xor a
-:  or (hl)
    inc hl
    djnz -
    or a
    jr nz,+
    call TitleToGame
    jr ++
+:  ld a,1
    ld (Options+OPT_GAME),a
++: xor a
    ld (Halves),a
    pop hl
    pop de
    pop bc
    pop af
    ret
NewGameH:
    push bc
    push de
    push hl
    call TitleToGame
    xor a
    ld (Halves),a
    pop hl
    pop de
    pop bc
    ret

; ---- drawing --------------------------------------------------------------------------------
; B = row, C = column -> NtPos (the address with the write bit). Keeps BC.
NtAt:
    push hl
    ld l,b
    ld h,0
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl                    ; row * 32
    ld a,l
    add a,c
    ld l,a
    jr nc,+
    inc h
+:  add hl,hl
    ld a,h
    or $78
    ld h,a
    ld (NtPos),hl
    pop hl
    ret
; A = tile; writes it with high byte Attr at NtPos and moves on
PutChar:
    push de
    push hl
    ld hl,(NtPos)
    ld e,l
    ld d,h
    inc hl
    inc hl
    ld (NtPos),hl
    di
    push af
    call SetVram
    pop af
    out ($BE),a
    push af
    pop af
    ld a,(Attr)
    out ($BE),a
    ei
    pop hl
    pop de
    ret
; HL -> text ending in $FF; returns HL behind it
PutText:
    ld a,(hl)
    inc hl
    cp $FF
    ret z
    call PutChar
    jr PutText
; A = count, D = tile
PutRun:
    ld e,a
    or a
    ret z
-:  ld a,d
    call PutChar
    dec e
    jr nz,-
    ret
; HL = number -> decimal, no leading zeros
PutNum:
    push bc
    push de
    ld c,0                       ; 1 = a digit was written
    ld de,-10000
    call PutDigit
    ld de,-1000
    call PutDigit
    ld de,-100
    call PutDigit
    ld de,-10
    call PutDigit
    ld a,l
    add a,$46
    call PutChar
    pop de
    pop bc
    ret
PutDigit:
    ld b,$45
-:  inc b
    add hl,de
    jr c,-
    sbc hl,de
    ld a,b
    cp $46
    jr nz,+
    bit 0,c
    ret z
+:  ld c,1
    jp PutChar

; a box: B = row, C = column, D = width, E = height (both with the frame)
Box:
    call NtAt
    ld a,T_TL
    call PutChar
    push de
    ld a,d
    sub 2
    ld d,T_TOP
    call PutRun
    pop de
    ld a,T_TR
    call PutChar
    ld a,e
    sub 2
    ld (Count),a
-:  inc b
    call NtAt
    ld a,T_LEFT
    call PutChar
    push de
    ld a,d
    sub 2
    ld d,0
    call PutRun
    pop de
    ld a,T_RIGHT
    call PutChar
    ld a,(Count)
    dec a
    ld (Count),a
    jr nz,-
    inc b
    call NtAt
    ld a,T_BL
    call PutChar
    push de
    ld a,d
    sub 2
    ld d,T_BOT
    call PutRun
    pop de
    ld a,T_BR
    jp PutChar

; ---- the Pause menu -------------------------------------------------------------------------
PauseCheck:                      ; every frame of the walking loops
    xor a                        ; no battle: the next one starts by hand
    ld (AutoOn),a
    ld (AutoSeen),a
    ld (AutoWarn),a
    ld (AutoText),a
    call MarkVisited
    ld a,(PauseReq)
    or a
    ret z
    xor a
    ld (PauseReq),a
    ld a,(FrameCnt)
    ld hl,PauseStamp
    sub (hl)
    cp 30                        ; an old press (made in a menu or a battle) is dropped
    ret nc
    ld a,(Options+OPT_GAME)
    cp 1
    ret nz                       ; NORMAL: the game ignores Pause
    push ix
    push iy
    call PauseMenu
    pop iy
    pop ix
    ret
PauseMenu:
    xor a
    ld (Attr),a
    ld (OptDirty),a
    ld (MenuCur),a
    ld a,$FF
    ld (TeleSel),a
    ld a,2                       ; STATS, OPTIONS, and TELEPORT on the overworld when it is on
    ld (MenuN),a
    ld a,(Options+OPT_TELE)
    or a
    jr z,+
    ld a,($C440)
    cp 1
    jr nz,+
    ld a,3
    ld (MenuN),a
+:  ld a,(MenuN)
    add a,a
    add a,3
    ld (MenuH),a                 ; the box: a row each, a blank row between, and the frame
    di
    call SaveNt
    ei
    call SfxMove
    ld hl,$C900
    ld de,SpriteSave
    ld bc,64
    ldir
    call SpritesAway
    call MenuDraw
MenuLoop:
    call WaitVbl
    ld a,(PauseReq)
    or a
    jr nz,MenuExit
    ld a,(PadNew)
    bit 4,a                      ; button 1: back
    jr nz,MenuExit
    bit 5,a                      ; button 2: choose
    jr nz,MenuPick
    and 3
    jr z,MenuLoop
    ld b,a
    ld a,(MenuN)
    ld c,a
    ld a,(MenuCur)
    bit 1,b                      ; down: the next entry, round; up: the one before
    jr z,@up
    inc a
    cp c
    jr c,@set
    xor a
    jr @set
@up:
    or a
    jr nz,+
    ld a,c
+:  dec a
@set:
    ld (MenuCur),a
    call SfxMove
    call MenuCursor
    jr MenuLoop
MenuPick:
    call ScreenBegin
    ld a,(MenuCur)
    or a
    jr nz,+
    call StatsScreen
    jr ++
+:  cp 2
    jr z,@tele
    ld hl,Options
    ld (OptPtr),hl
    call OptionsScreen
    jr ++
@tele:
    call TeleScreen              ; -> A = the place chosen, $FF = none
    ld (TeleSel),a
++: call ScreenEnd
    ld a,(PauseReq)
    or a
    jr nz,MenuExit
    ld a,(TeleSel)
    cp $FF
    jr z,+
    call DoWarp                  ; (the walking loop redraws the map from the new position)
    jr MenuExit
+:  call MenuDraw
    jr MenuLoop
MenuExit:
    xor a
    ld (PauseReq),a
    ld (PadNew),a
    call SpritesBack
    ; put the window's place back: rows 0-6, columns 21-30, from the copy at $D400
    ld b,0
-:  ld c,21
    call NtAt
    push bc
    ld a,b
    add a,a
    add a,a
    add a,a
    add a,a
    add a,a
    add a,a                      ; row * 64 (rows 0-3 fit in a byte)
    ld e,a
    ld a,b
    srl a
    srl a
    add a,$D4
    ld d,a
    ld hl,42
    add hl,de                    ; the copy of this row's column 21
    ld b,10
--: ld a,(hl)
    inc hl
    push af
    ld a,(hl)
    ld (Attr),a
    inc hl
    pop af
    call PutChar
    djnz --
    pop bc
    inc b
    ld a,(MenuH)
    ld c,a
    ld a,b
    cp c
    jr nz,-
    ret

SpritesBack:
    ld hl,SpriteSave
    ld de,$C900
    ld bc,64
    ldir
    ret
; the sprites that would cover the menu window (the position marker on the small map) go off the screen
SpritesAway:
    ld ix,$C980                  ; x, tile per sprite
    ld hl,$C900                  ; y
    ld b,64
-:  ld a,(hl)
    cp $D0                       ; the end of the list
    ret z
    cp 56
    jr nc,+
    ld a,(ix+0)
    cp 161
    jr c,+
    ld (hl),$E0
+:  inc hl
    inc ix
    inc ix
    djnz -
    ret

MenuDraw:
    xor a
    ld (Attr),a
    ld bc,$0015                  ; row 0, column 21
    ld a,(MenuH)
    ld e,a
    ld d,10
    call Box
    ld bc,$0217
    call NtAt
    ld hl,StrStats
    call PutText
    ld bc,$0417
    call NtAt
    ld hl,StrOptions
    call PutText
    ld a,(MenuN)
    cp 3
    jr c,MenuCursor
    ld bc,$0617
    call NtAt
    ld hl,StrTeleport
    call PutText
MenuCursor:                      ; the cursor before the entry in MenuCur, blanks before the others
    ld a,(MenuN)
    ld d,a
    ld e,0
-:  ld a,e
    add a,a
    add a,2
    ld b,a
    ld c,22
    call NtAt
    ld a,(MenuCur)
    cp e
    ld a,T_CURSOR
    jr z,+
    xor a
+:  call PutChar
    inc e
    ld a,e
    cp d
    jr c,-
    ret

; a full screen of ours: blank, no sprites
ScreenBegin:
    ld a,$D0
    ld ($C900),a
    ld a,1
    ld (OptDirty),a
    call WaitVbl
    di
    call DispOff
    call ClearScreen
    ei
    xor a
    ld (Attr),a
    ret
; ... and the game's screen again
ScreenEnd:
    di
    call DispOff
    call LoadNt
    ei
    call SpritesBack
    call SpritesAway
    call WaitVbl
    di
    call DispOn
    ei
    ret
ShowScreen:                      ; in the vertical blank: the screen appears whole
    di
    call WaitBlank
    call DispOn
    ei
    ret
; the first line of the vertical blank, read from the line counter (works with interrupts off)
WaitBlank:
    push af
-:  in a,($7E)
    cp $C0
    jr nz,-
    pop af
    ret

; ---- TELEPORT: the visited places, the list, the warp ------------------------------------------
; Places (the overworld, 98 x 76 cells at bank 2 $8000, cell = y * 98 + x): the start castle, the nine towns
; (cell types 11-19) and the cavern entrance (59), each once on the map. The party is put on the place's cell;
; button 2 there enters it as the game does. Visited: a bit each in OPT_VIS0 / OPT_VIS1, set while standing there.
.DEFINE N_PLACES    11
PlaceCell:   .dw 1368, 2247, 2021, 3665, 1401, 6543, 6035, 4538, 5801, 632, 2933
PlaceType:   .db 7, 11, 12, 13, 14, 15, 16, 17, 18, 19, 59
PlaceName:   .dw StrCastle, StrGaria, StrOruk, StrDoris, StrTorif, StrKadia, StrMenos, StrMinos, StrTegea, StrEratia, StrCavern

; B = a place -> HL = its byte in the settings, A = its bit's mask
VisBit:
    ld a,b
    ld hl,Options+OPT_VIS0
    cp 8
    jr c,+
    sub 8
    ld hl,Options+OPT_VIS1
+:  ld c,a
    ld b,c
    inc b
    xor a
    scf
-:  rla
    djnz -
    ret
; every frame: standing on one of the places of the overworld = visited
MarkVisited:
    ld a,(Options+OPT_GAME)
    cp 1
    ret nz
    ld a,($C440)
    cp 1
    ret nz
    ld a,($C443)
    ld hl,PlaceType
    ld b,0
-:  cp (hl)
    jr z,@here
    inc hl
    inc b
    ld c,a
    ld a,b
    cp N_PLACES
    ld a,c
    jr c,-
    ret
@here:
    push bc
    call VisBit
    pop bc
    or (hl)
    ld (hl),a
    ret
; TeleMap = the places the list shows (SEEN: the visited ones, ALL: every one), TeleN of them
TeleBuild:
    xor a
    ld (TeleN),a
    ld b,0
@next:
    ld a,(Options+OPT_TELE)
    cp 2
    jr z,@add
    push bc
    call VisBit
    and (hl)
    pop bc
    jr z,@skip
@add:
    ld a,(TeleN)
    ld e,a
    ld d,0
    ld hl,TeleMap
    add hl,de
    ld (hl),b
    inc a
    ld (TeleN),a
@skip:
    inc b
    ld a,b
    cp N_PLACES
    jr c,@next
    ret
; -> A = the place chosen, $FF = none
TeleScreen:
    call TeleBuild
    ld bc,$0002
    ld de,$1C17
    call Box
    ld hl,StrTeleport
    ld bc,$0200
    call Centre
    ld a,(TeleN)
    or a
    jr nz,@list
    ld hl,StrNoPlaces
    ld bc,$0600
    call Centre
    call ShowScreen
-:  call WaitVbl
    ld a,(PauseReq)
    or a
    jr nz,@none
    ld a,(PadNew)
    and $30
    jr z,-
@none:
    ld a,$FF
    ret
@list:
    ld b,0
-:  push bc
    ld a,b
    add a,4
    ld b,a
    ld c,6
    call NtAt
    pop bc
    push bc
    ld e,b
    ld d,0
    ld hl,TeleMap
    add hl,de
    ld e,(hl)                    ; the place number
    ld hl,PlaceName
    add hl,de
    add hl,de
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    call PutText
    pop bc
    inc b
    ld a,(TeleN)
    cp b
    jr nz,-
    xor a
    ld (TeleCur),a
    call TeleCursor
    call ShowScreen
@loop:
    call WaitVbl
    ld a,(PauseReq)
    or a
    jr nz,@none
    ld a,(PadNew)
    bit 4,a                      ; button 1: back
    jr nz,@none
    bit 5,a                      ; button 2: go
    jr nz,@go
    and 3
    jr z,@loop
    ld b,a
    ld a,(TeleN)
    ld c,a
    ld a,(TeleCur)
    bit 1,b
    jr z,@up
    inc a
    cp c
    jr c,@set
    xor a
    jr @set
@up:
    or a
    jr nz,+
    ld a,c
+:  dec a
@set:
    ld (TeleCur),a
    call SfxMove
    call TeleCursor
    jr @loop
@go:
    ld a,(TeleCur)
    ld e,a
    ld d,0
    ld hl,TeleMap
    add hl,de
    ld a,(hl)
    ret
TeleCursor:                      ; the cursor before the place in TeleCur
    ld e,0
-:  ld a,e
    add a,4
    ld b,a
    ld c,4
    call NtAt
    ld a,(TeleCur)
    cp e
    ld a,T_CURSOR
    jr z,+
    xor a
+:  call PutChar
    inc e
    ld a,(TeleN)
    cp e
    jr nz,-
    ret
; A = the place: the party stands on its cell; the walking loop sees the "moved" flag and redraws the map
DoWarp:
    ld e,a
    ld d,0
    ld hl,PlaceType
    add hl,de
    ld a,(hl)
    ld ($C443),a
    ld hl,PlaceCell
    add hl,de
    add hl,de
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ld ($C441),hl
    ld a,1
    ld ($C44A),a
    ret

; ---- STATS: a box per character -------------------------------------------------------------
StatBoxes:   ; row, column, member
    .db 1, 1, 0
    .db 1, 16, 1
    .db 12, 1, 2
    .db 12, 16, 3
StatsScreen:
    ld hl,StatBoxes
    ld a,4
-:  push af
    ld b,(hl)
    inc hl
    ld c,(hl)
    inc hl
    ld a,(hl)
    inc hl
    push hl
    call StatBox
    pop hl
    pop af
    dec a
    jr nz,-
    call ShowScreen
-:  call WaitVbl
    ld a,(PauseReq)
    or a
    ret nz
    ld a,(PadNew)
    and $30
    jr z,-
    ret

; A = member 0-3, B = row, C = column
StatBox:
    push af
    push bc
    ld de,$0F0B                  ; 15 wide, 11 high
    call Box
    pop bc
    pop af
    ; IX = the member's block $C500 + $40 * A
    ld e,a
    rrca
    rrca                         ; A * 64 (0..192)
    ld l,a
    ld h,$C5
    push hl
    pop ix
    ld a,(ix+1)                  ; level 0 = not in the party yet
    or a
    ret z
    inc b
    inc c
    call NtAt
    ld a,e
    call PutName
    inc b
    inc b
    call NtAt
    ld hl,StrLevel
    call PutText
    ld l,(ix+1)
    ld h,0
    call PutNum
    inc b
    inc b
    call NtAt
    ld a,(ix+0)
    or a
    jr z,+
    ld a,(ix+$0A)
    or (ix+$0B)
    jr z,+
    ld hl,StrHp
    call PutText
    ld l,(ix+$0A)
    ld h,(ix+$0B)
    call PutNum
    ld hl,StrOf
    call PutText
    ld l,(ix+$0C)
    ld h,(ix+$0D)
    call PutNum
    jr ++
+:  ld hl,StrDead
    call PutText
++: inc b
    inc b
    call NtAt
    ld hl,StrExp
    call PutText
    ld l,(ix+6)
    ld h,(ix+7)
    call PutNum
    inc b
    inc b
    call NtAt
    ld hl,StrNext
    call PutText
    ld a,(ix+1)
    cp 15                        ; the top level
    jr nc,+
    ld l,(ix+8)
    ld h,(ix+9)
    ld e,(ix+6)
    ld d,(ix+7)
    or a
    sbc hl,de
    jr nc,++
    ld hl,0                      ; (a bar above its limit: a big multiplier)
++: jp PutNum
+:  ld hl,StrMax
    jp PutText

; A = member: the hero's name is RAM, the others' are in the ROM; 4 tiles, 0 ends early
NameTable:   .dw $C464, $2600, $2617, $262E
PutName:
    add a,a
    ld e,a
    ld d,0
    ld hl,NameTable
    add hl,de
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ld d,4
-:  ld a,(hl)
    or a
    ret z
    call PutChar
    inc hl
    dec d
    jr nz,-
    ret

; ---- OPTIONS --------------------------------------------------------------------------------
; page: title, rows; a row: label, option, value list
.DEFINE PAGES  6                 ; the title has all of them, the Pause menu all but SOUND TEST
.DEFINE PAGE_SND 4
PageTable:   .dw Page1, Page2, Page3, Page4, PageSnd, Page5
Page1T:                          ; the title's first page: GAME, then as Page1
    .db 8
    .dw StrMultipliers
    .db OPT_GAME
    .dw StrGame, ValGame
    .db OPT_EXP
    .dw StrExperience, ValMult
    .db OPT_GUILD
    .dw StrGuilders, ValMult
    .db OPT_FANGS
    .dw StrFangs, ValMult
    .db OPT_OUT
    .dw StrDamageOut, ValDmg
    .db OPT_IN
    .dw StrDamageIn, ValDmg
    .db OPT_POINTS
    .dw StrPoints, ValMult
    .db OPT_BATTLES
    .dw StrBattles, ValBattles
Page1:
    .db 7
    .dw StrMultipliers
    .db OPT_EXP
    .dw StrExperience, ValMult
    .db OPT_GUILD
    .dw StrGuilders, ValMult
    .db OPT_FANGS
    .dw StrFangs, ValMult
    .db OPT_OUT
    .dw StrDamageOut, ValDmg
    .db OPT_IN
    .dw StrDamageIn, ValDmg
    .db OPT_POINTS
    .dw StrPoints, ValMult
    .db OPT_BATTLES
    .dw StrBattles, ValBattles
Page2:
    .db 2
    .dw StrTravel
    .db OPT_WALK
    .dw StrWalk, ValWalk
    .db OPT_TELE
    .dw StrTeleport, ValTele
Page3:
    .db 2
    .dw StrHelpers
    .db OPT_AUTO
    .dw StrAuto, ValAuto
    .db OPT_RUN
    .dw StrRun, ValRun
Page4:
    .db 3
    .dw StrCheats
    .db OPT_LIFE
    .dw StrLife, ValOnOff
    .db OPT_SHOPS
    .dw StrShops, ValOnOff
    .db OPT_FREEF
    .dw StrFreeFangs, ValOnOff
PageSnd:                         ; the sound driver's requests $81-$88 (songs), $89-$A7 (effects), $A8 (stop all)
    .db 3
    .dw StrSoundTest
    .db OPT_SONG
    .dw StrSong, 0
    .db OPT_EFFECT
    .dw StrEffect, 0
    .db OPT_STOP
    .dw StrStop, 0
Page5:
    .db 1
    .dw StrOther
    .db OPT_DEFAULTS
    .dw StrDefaults, ValOnOff

; value lists: count, then 6-character names
ValMult:
    .db 11
    .asc "X1    X2    X4    X6    X8    X10   X25   X50   X100  X0    X0.5  "
ValDmg:
    .db 8
    .asc "X1    X2    X4    X6    X8    X10   X0    X0.5  "
ValWalk:
    .db 3
    .asc "X1    X2    X4    "
ValBattles:
    .db 4
    .asc "NORMALDOUBLENONE  HALF  "
ValRun:
    .db 2
    .asc "NORMALALWAYS"
ValAuto:
    .db 3
    .asc "OFF   EVEN  BEST  "
ValOnOff:
    .db 2
    .asc "OFF   ON    "
ValTele:
    .db 3
    .asc "OFF   SEEN  ALL   "
ValGame:
    .db 2
    .asc "NORMALPLUS  "

.DEFINE OPT_COL     4            ; the cursor's column; the name follows
.DEFINE VAL_COL     22
.DEFINE PAGE_ROW    20

OptionsScreen:
    xor a
    ld (Page),a
    ld (Row),a
    call OptDraw                 ; (shows it)
OptLoop:
    call WaitVbl
    ld a,(PauseReq)
    or a
    jp nz,AskDefaults            ; PAUSE on this page: SET DEFAULTS?
    ld a,(PadNew)
    bit 4,a
    ret nz                       ; button 1: back
    bit 0,a
    jr nz,OptUp
    bit 1,a
    jr nz,OptDown
    bit 2,a
    jr nz,OptLeft
    and $28                      ; right or button 2
    jr nz,OptRight
    jr OptLoop
OptUp:
    ld a,(Row)
    or a
    jr nz,+
    call PageRows
    inc a                        ; from the first row up to < PAGE >
+:  dec a
    jr OptMoved
OptDown:
    call PageRows
    ld b,a
    ld a,(Row)
    cp b
    jr c,+
    xor a
    jr OptMoved
+:  inc a
OptMoved:
    ld (Row),a
    call SfxMove
    call OptCursor
    jr OptLoop
OptLeft:
    ld c,$FF
    jr OptChange
OptRight:
    ld c,1
OptChange:
    call SfxMove
    call PageRows
    ld b,a
    ld a,(Row)
    cp b
    jr z,OptTurn
    call RowRecord               ; IY = the row
    ld a,(iy+0)
    cp OPT_DEFAULTS
    jr nz,+
    ld a,(PadNew)                ; SET DEFAULTS: button 2 asks
    bit 5,a
    jp nz,AskDefaults
    jp OptLoop
+:  cp OPT_STOP
    jp nc,SoundRow               ; SOUND TEST
    call OptAddr                 ; HL = its byte
    ld e,(iy+3)
    ld d,(iy+4)                  ; DE = value list
    ld a,(de)
    ld b,a                       ; count
    ld a,(hl)
    cp b
    jr c,+
    xor a
+:  add a,c
    cp $FF
    jr nz,+
    ld a,b
    dec a
+:  cp b
    jr c,+
    xor a
+:  ld (hl),a
    call OptValue
    ld a,(OptPtr)                ; the title: another row than GAME makes the game PLUS (else it would not
    cp <TitleOpts                ; apply)
    jp nz,OptLoop
    ld a,(iy+0)
    cp OPT_GAME
    jp z,OptLoop
    ld a,(TitleOpts+OPT_GAME)
    cp 1
    jp z,OptLoop
    ld a,1
    ld (TitleOpts+OPT_GAME),a
    ld a,(Page)
    or a
    jp nz,OptLoop
    push iy
    xor a                        ; the GAME row shows it at once
    call OptValueA
    pop iy
    jp OptLoop
OptTurn:
    ld a,(Page)
@again:
    add a,c
    cp $FF
    jr nz,+
    ld a,PAGES-1
+:  cp PAGES
    jr c,+
    xor a
+:  cp PAGE_SND                  ; SOUND TEST: on the title only
    jr nz,@turned
    ld b,a
    ld a,(OptPtr)
    cp <TitleOpts
    ld a,b
    jr nz,@again
@turned:
    ld (Page),a
    call OptDraw
    call PageRows
    ld (Row),a                   ; the cursor stays on < PAGE >
    call OptCursor
    jp OptLoop

; SOUND TEST (the title's OPTIONS; the driver runs meanwhile): Left / Right pick the number, button 2 plays it
; (STOP: stops everything). A = the row's option
SoundRow:
    ld b,a
    ld a,(PadNew)
    bit 5,a
    jr nz,@play
    ld a,b
    cp OPT_STOP
    jp z,OptLoop
    ld hl,SndSong
    ld d,8
    cp OPT_SONG
    jr z,+
    ld hl,SndEff
    ld d,31
+:  ld a,(hl)
    add a,c
    cp $FF
    jr nz,+
    ld a,d
    dec a
+:  cp d
    jr c,+
    xor a
+:  ld (hl),a
    call OptValue
    jp OptLoop
@play:
    ld a,b
    cp OPT_STOP
    ld a,$A8                     ; stop all
    jr z,@send
    ld a,b
    cp OPT_SONG
    jr nz,@eff
    ld a,(SndSong)
    add a,$81
    jr @send
@eff:
    ld a,(SndEff)
    add a,$89
@send:
    ld ($DD03),a
    jp OptLoop

.DEFINE ASK_COL     13           ; NO / YES, the cursor one column left
; NO / YES, NO first (button 2 chooses; button 1 or PAUSE = no). YES: every setting on this screen's set
; (the game's, or a new game's) back to 0 = the original.
AskDefaults:
    xor a
    ld (PauseReq),a
    call SfxMove
    di
    call DispOff
    ei
    ld bc,$0002
    ld de,$1C17
    call Box
    ld bc,7*256+9
    call NtAt
    ld hl,StrAsk
    call PutText
    ld bc,10*256+ASK_COL
    call NtAt
    ld hl,StrNo
    call PutText
    ld bc,12*256+ASK_COL
    call NtAt
    ld hl,StrYes
    call PutText
    xor a
    ld (Row),a                   ; 0 = NO
    ld a,T_CURSOR
    call AskCursor
    call ShowScreen
-:  call WaitVbl
    ld a,(PauseReq)
    or a
    jr nz,@no
    ld a,(PadNew)
    bit 4,a
    jr nz,@no
    bit 5,a
    jr nz,@chosen
    and 3
    jr z,-
    xor a
    call AskCursor
    ld a,(Row)
    xor 1
    ld (Row),a
    ld a,T_CURSOR
    call AskCursor
    call SfxMove
    jr -
@chosen:
    ld a,(Row)
    or a
    jr z,@no
    ld hl,(OptPtr)
    ld b,OPT_GAME                ; (GAME stays as it is)
    xor a
-:  ld (hl),a
    inc hl
    djnz -
@no:
    call SfxMove
    xor a
    ld (PauseReq),a
    ld (PadNew),a
    ld (Row),a
    call OptDraw
    jp OptLoop

AskCursor:                       ; tile A before the choice in (Row)
    push af
    ld a,(Row)
    add a,a
    add a,10
    ld b,a
    ld c,ASK_COL-1
    call NtAt
    pop af
    jp PutChar

PageBase:                        ; -> HL = the page's record
    ld a,(Page)
    or a
    jr nz,+
    ld a,(OptPtr)
    cp <TitleOpts
    ld hl,Page1T                 ; the title: GAME first
    ret z
    xor a
+:  add a,a
    ld e,a
    ld d,0
    ld hl,PageTable
    add hl,de
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ret
PageRows:                        ; -> A = rows on this page
    push hl
    push de
    call PageBase
    ld a,(hl)
    pop de
    pop hl
    ret
RowRecord:                       ; A = row -> IY = option, label, values
    push hl
    push de
    ld e,a
    add a,a
    add a,a
    add a,e                      ; * 5
    push af
    call PageBase                ; (changes DE)
    pop af
    ld e,a
    ld d,0
    inc hl
    inc hl
    inc hl
    add hl,de
    push hl
    pop iy
    pop de
    pop hl
    ret
OptAddr:                         ; IY = row -> HL = its setting
    ld a,(iy+0)
    ld e,a
    ld d,0
    ld hl,(OptPtr)
    add hl,de
    ret
RowNumber:                       ; A = row -> B = its screen row (4, 6, ...)
    add a,a
    add a,4
    ld b,a
    ret

OptValue:                        ; draws the value of row (Row)
    ld a,(Row)
OptValueA:
    push af
    call RowRecord
    pop af
    ld b,a
    ld a,(iy+0)
    cp OPT_DEFAULTS
    ret z
    cp OPT_STOP
    ret z
    ld a,b
    call RowNumber
    ld c,VAL_COL
    call NtAt
    ld a,(iy+0)
    cp OPT_SONG
    jr c,@list
    ld a,(SndSong)               ; SOUND TEST: the number, two digits, then blanks
    jr z,+
    ld a,(SndEff)
+:  inc a
    ld b,$46
-:  cp 10
    jr c,+
    sub 10
    inc b
    jr -
+:  push af
    ld a,b
    call PutChar
    pop af
    add a,$46
    call PutChar
    ld b,4
-:  xor a
    call PutChar
    djnz -
    ret
@list:
    call OptAddr
    ld e,(iy+3)
    ld d,(iy+4)
    ld a,(de)
    ld b,a
    inc de
    ld a,(hl)
    cp b
    jr c,+
    xor a
+:  ld l,a
    ld h,0
    add hl,hl
    ld c,l
    ld b,h
    add hl,hl
    add hl,bc                    ; * 6
    add hl,de
    ld b,6
-:  ld a,(hl)
    inc hl
    call PutChar
    djnz -
    ret

OptDraw:
    di
    call DispOff
    ei
    ld bc,$0002                  ; the window: row 0, column 2, 28 x 23
    ld de,$1C17
    call Box
    call PageBase
    inc hl
    ld e,(hl)
    inc hl
    ld d,(hl)                    ; DE = the title
    ex de,hl
    ld bc,$0200
    call Centre
    call PageRows
    ld b,a
    xor a
-:  push bc
    push af
    call RowRecord
    pop af
    push af
    call RowNumber
    ld c,OPT_COL+1
    call NtAt
    ld l,(iy+1)
    ld h,(iy+2)
    call PutText
    pop af
    push af
    call OptValueA
    pop af
    inc a
    pop bc
    djnz -
    ld a,(Page)
    cp PAGES-1                   ; OTHER: VERSION below SET DEFAULTS, a line to read: no row for the cursor
    jr nz,+
    ld a,1
    call RowNumber
    push bc
    ld c,OPT_COL+1
    call NtAt
    ld hl,StrVersion
    call PutText
    pop bc
    ld c,VAL_COL
    call NtAt
    ld hl,StrVersionNr
    call PutText
+:
    ; < PAGE >
    ld bc,PAGE_ROW*256+12
    call NtAt
    ld a,$02                     ; the cursor mirrored
    ld (Attr),a
    ld a,T_CURSOR
    call PutChar
    xor a
    ld (Attr),a
    ld hl,StrPage
    call PutText
    ld a,T_CURSOR
    call PutChar
    ; n OF PAGES in the bottom frame
    ld bc,$1600+13
    call NtAt
    ld a,(OptPtr)
    cp <TitleOpts
    ld a,(Page)
    ld d,PAGES
    jr z,+
    dec d                        ; in game: no SOUND TEST page
    cp PAGE_SND
    jr c,+
    dec a
+:  add a,$47
    call PutChar
    ld hl,StrOf
    call PutText
    ld a,d
    add a,$46
    call PutChar
    call OptCursor
    jp ShowScreen

; HL = text, B = row: centred
Centre:
    push hl
    ld c,0
-:  ld a,(hl)
    inc hl
    inc c
    cp $FF
    jr nz,-
    dec c
    ld a,32
    sub c
    srl a
    ld c,a
    call NtAt
    pop hl
    jp PutText

OptCursor:                       ; the cursor before row (Row) or before < PAGE >
    call PageRows
    ld d,a
    xor a
-:  push af
    call RowNumber
    ld c,OPT_COL
    call NtAt
    pop af
    ld e,a
    ld a,(Row)
    cp e
    ld a,T_CURSOR
    jr z,+
    xor a
+:  call PutChar
    ld a,e
    inc a
    cp d
    jr c,-
    ld bc,PAGE_ROW*256+10
    call NtAt
    ld a,(Row)
    cp d
    ld a,T_CURSOR
    jr z,+
    xor a
+:  jp PutChar

; ---- the title screen -----------------------------------------------------------------------
TitleLoopH:                      ; -> C = OPTIONS was shown
    ld a,(PauseReq)
    or a
    ret z                        ; (carry clear)
    xor a
    ld (PauseReq),a
    ld (Attr),a
    call TitleLoad
    call WaitVbl
    di                           ; some 18 frames without the sound driver
    call Silence
    ld a,$A8                     ; the driver's "stop all": no music here (the title starts it again,
    ld ($DD03),a                 ; together with its own clock, when it is drawn again)
    call DispOff
    call ClearScreen
    call FontStub
    call WaitBlank               ; border color and palette between two pictures, else a bar flashes
    call BackdropBlack           ; (the title's color 0 is pale yellow in the game's palette)
    call GamePalette
    ei
    ld hl,TitleOpts
    ld (OptPtr),hl
    call OptionsScreen
    ld a,$A8                     ; a test song / effect: stopped (the driver runs two frames more)
    ld ($DD03),a
    call WaitVbl
    call WaitVbl
    call TitleSumOf
    ld (TitleSum),a
    di
    ld hl,TitleOpts+OPT_EXP
    ld de,SramTitle
    ld bc,OPT_BYTES
    call SramCopy
    ld hl,TitleOpts+OPT_AUTO
    ld de,SramTitle+OPT_BYTES
    ld bc,1
    call SramCopy
    ei
    xor a
    ld (PauseReq),a
    ld (PadNew),a
    call Silence                 ; the title is loaded without the sound driver (some 44 frames)
    scf
    ret

; Our screens are loaded with interrupts off: the sound driver stands still and the chips would hold what
; they play. All PSG channels off, and the FM unit's keys released; the driver writes the volumes again
; when it runs.
Silence:
    ld a,$9F
    out ($7F),a
    ld a,$BF
    out ($7F),a
    ld a,$DF
    out ($7F),a
    ld a,$FF
    out ($7F),a
    ld a,($DD00)                 ; the driver's chip: 1 = FM
    or a
    ret z
    ld bc,$0620                  ; 6 channels from register $20 (key on)
-:  ld a,c
    out ($F0),a
    push hl
    pop hl
    xor a
    out ($F1),a
    push hl
    pop hl
    push hl
    pop hl
    push hl
    pop hl
    inc c
    djnz -
    ret

; "PAUSE: OPTIONS" under START / CONTINUE, with our own few letters (the title has its own tiles)
TitleHintH:
    xor a
    ld (PauseReq),a
    push bc
    push de
    push hl
    call TitleLoad               ; (interrupts are off here: the screen is being drawn)
    ; our tiles: the game's title letters ("PAUSE: OPTIONS" as START / CONTINUE, the tag as the copyright
    ; lines, in gold), 4 planes each
    ld de,$4000+TitleTiles*32
    ld hl,TitleGlyphs
    ld bc,TITLE_LOW*32
    call @tiles
    ld de,$4000+TagTiles*32
    ld bc,TITLE_HIGH*32          ; (HL goes on)
    call @tiles
    ld de,$7800+19*64+9*2        ; row 19, "PAUSE: OPTIONS" from column 9
    ld bc,14*2
    call @tiles
    ld de,$7800+22*64+11*2       ; row 22, "(C)PLUS 2026" from column 11
    ld bc,10*2
    call @tiles
    pop hl
    pop de
    pop bc
    ret
@tiles:                          ; BC bytes from HL to VRAM (DE = the address command)
    call SetVram
-:  ld a,(hl)
    inc hl
    out ($BE),a
    dec bc
    ld a,b
    or c
    jr nz,-
    ret
.DEFINE TITLE_LOW   12
.DEFINE TITLE_HIGH  6
TitleGlyphs:                     ; TITLE_LOW tiles for TitleTiles, then TITLE_HIGH for TagTiles
    .db $00,$FE,$00,$FE,$00,$83,$00,$FF,$62,$9D,$62,$FF,$62,$9D,$00,$9D
    .db $7C,$83,$7C,$FF,$00,$9E,$00,$FE,$60,$F0,$00,$90,$00,$F0,$00,$F0
    .db $00,$3C,$00,$3C,$00,$66,$00,$7E,$24,$DB,$24,$FF,$62,$9D,$00,$9D
    .db $7E,$81,$7E,$FF,$00,$9D,$00,$FF,$62,$F7,$00,$95,$00,$F7,$00,$F7
    .db $00,$F7,$00,$F7,$00,$95,$00,$F7,$62,$95,$62,$F7,$62,$95,$00,$95
    .db $62,$95,$62,$F7,$00,$9D,$00,$FF,$3C,$FF,$00,$C3,$00,$7E,$00,$7E
    .db $00,$7E,$00,$7E,$00,$C3,$00,$FF,$62,$9D,$62,$FF,$38,$C6,$00,$C6
    .db $04,$7B,$04,$7F,$00,$9D,$00,$FF,$3C,$FF,$00,$C3,$00,$7E,$00,$7E
    .db $00,$FF,$00,$FF,$00,$81,$00,$FF,$60,$9F,$60,$FF,$7C,$82,$00,$82
    .db $60,$9E,$60,$FE,$00,$9F,$00,$FF,$7E,$FF,$00,$81,$00,$FF,$00,$FF
    .db $00,$00,$00,$00,$00,$78,$00,$78,$30,$48,$30,$78,$30,$48,$00,$48
    .db $00,$78,$00,$78,$00,$48,$00,$78,$30,$78,$00,$48,$00,$78,$00,$78
    .db $00,$7E,$00,$7E,$00,$C3,$00,$FF,$62,$9D,$62,$FF,$62,$9D,$00,$9D
    .db $62,$9D,$62,$FF,$00,$9D,$00,$FF,$3C,$FF,$00,$C3,$00,$7E,$00,$7E
    .db $00,$FF,$00,$FF,$00,$81,$00,$FF,$18,$E7,$18,$FF,$18,$24,$00,$24
    .db $18,$24,$18,$3C,$00,$24,$00,$3C,$18,$3C,$00,$24,$00,$3C,$00,$3C
    .db $00,$7E,$00,$7E,$00,$42,$00,$7E,$18,$66,$18,$7E,$18,$24,$00,$24
    .db $18,$24,$18,$3C,$00,$66,$00,$7E,$3C,$7E,$00,$42,$00,$7E,$00,$7E
    .db $00,$F7,$00,$F7,$00,$9D,$00,$FF,$72,$8D,$72,$FF,$6A,$95,$00,$95
    .db $66,$99,$66,$FF,$00,$95,$00,$F7,$62,$F7,$00,$95,$00,$F7,$00,$F7
    .db $00,$7E,$00,$7E,$3C,$C3,$3C,$FF,$5A,$A5,$5A,$FF,$62,$9D,$62,$FF
    .db $00,$9D,$00,$FF,$00,$A5,$00,$FF,$00,$C3,$00,$FF,$00,$7E,$00,$7E
    .db $00,$FE,$00,$FE,$7C,$83,$7C,$FF,$62,$9D,$62,$FF,$62,$9D,$62,$FF
    .db $00,$83,$00,$FF,$00,$9E,$00,$FE,$00,$90,$00,$F0,$00,$F0,$00,$F0
    .db $00,$F0,$00,$F0,$60,$90,$60,$F0,$60,$90,$60,$F0,$60,$90,$60,$F0
    .db $00,$90,$00,$F0,$00,$9F,$00,$FF,$00,$81,$00,$FF,$00,$FF,$00,$FF
    .db $00,$F7,$00,$F7,$62,$95,$62,$F7,$62,$95,$62,$F7,$62,$95,$62,$F7
    .db $00,$95,$00,$F7,$00,$9D,$00,$FF,$00,$C3,$00,$FF,$00,$7E,$00,$7E
    .db $00,$7E,$00,$7E,$3C,$C3,$3C,$FF,$62,$9D,$62,$FF,$38,$C6,$38,$FE
    .db $00,$7B,$00,$7F,$00,$9D,$00,$FF,$00,$C3,$00,$FF,$00,$7E,$00,$7E
    .db $00,$7E,$00,$7E,$3C,$C3,$3C,$FF,$66,$99,$66,$FF,$0C,$F3,$0C,$FF
    .db $00,$66,$00,$7E,$00,$CF,$00,$FF,$00,$81,$00,$FF,$00,$FF,$00,$FF
    .db $00,$7E,$00,$7E,$3C,$C3,$3C,$FF,$62,$9D,$62,$FF,$62,$9D,$62,$FF
    .db $00,$9D,$00,$FF,$00,$9D,$00,$FF,$00,$C3,$00,$FF,$00,$7E,$00,$7E
    .db $00,$7E,$00,$7E,$3C,$C2,$3C,$FE,$60,$9E,$60,$FE,$7C,$83,$7C,$FF
    .db $00,$99,$00,$FF,$00,$99,$00,$FF,$00,$C3,$00,$FF,$00,$7E,$00,$7E
; the two name table runs (must follow the tiles)
    .db $B4,$01,$B5,$01,$B6,$01,$B7,$01,$B8,$01,$B9,$01,$00,$00,$BA,$01
    .db $B4,$01,$BB,$01,$BC,$01,$BA,$01,$BD,$01,$B7,$01
    .db $BE,$01,$BF,$01,$F0,$01,$F1,$01,$F2,$01,$00,$00,$F3,$01,$F4,$01
    .db $F3,$01,$F5,$01

; ---- texts ----------------------------------------------------------------------------------
.MACRO TEXT
    .asc \1
    .db $FF
.ENDM
StrStats:       TEXT "STATS"
StrOptions:     TEXT "OPTIONS"
StrLevel:       TEXT "LEVEL "
StrHp:          TEXT "HP "
StrOf:          TEXT " OF "
StrDead:        TEXT "DEAD"
StrExp:         TEXT "EXP  "
StrNext:        TEXT "NEXT "
StrMax:         TEXT "MAX"
StrPage:        TEXT " PAGE "
StrGame:        TEXT "GAME"
StrDefaults:    TEXT "SET DEFAULTS"
StrVersion:     TEXT "VERSION"
StrVersionNr:   TEXT PATCH_VERSION
StrAsk:         TEXT "SET DEFAULTS?"
StrNo:          TEXT "NO"
StrYes:         TEXT "YES"
StrMultipliers: TEXT "MULTIPLIERS"
StrTravel:      TEXT "TRAVEL"
StrHelpers:     TEXT "HELPERS"
StrCheats:      TEXT "CHEATS"
StrTeleport:    TEXT "TELEPORT"
StrNoPlaces:    TEXT "NO PLACES SEEN YET"
StrCastle:      TEXT "CASTLE"
StrGaria:       TEXT "GARIA"
StrOruk:        TEXT "ORUK"
StrDoris:       TEXT "DORIS"
StrTorif:       TEXT "TORIF"
StrKadia:       TEXT "KADIA"
StrMenos:       TEXT "MENOS"
StrMinos:       TEXT "MINOS"
StrTegea:       TEXT "TEGEA"
StrEratia:      TEXT "ERATIA"
StrCavern:      TEXT "CAVERN"
StrOther:       TEXT "OTHER"
StrSoundTest:   TEXT "SOUND TEST"
StrSong:        TEXT "SONG"
StrEffect:      TEXT "EFFECT"
StrStop:        TEXT "STOP"
StrExperience:  TEXT "EXPERIENCE"
StrGuilders:    TEXT "GUILDERS"
StrFangs:       TEXT "FANGS"
StrDamageOut:   TEXT "DAMAGE OUT"
StrDamageIn:    TEXT "DAMAGE IN"
StrPoints:      TEXT "CHARACTER POINTS"
StrWalk:        TEXT "WALK SPEED"
StrBattles:     TEXT "BATTLES"
StrRun:         TEXT "RUN AWAY"
StrAuto:        TEXT "AUTO BATTLE"
StrLife:        TEXT "INFINITE LIFE"
StrShops:       TEXT "FREE SHOPS"
StrFreeFangs:   TEXT "FREE FANGS"
.ENDS
