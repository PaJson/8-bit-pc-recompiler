; Phantasy Star Plus: the hooks in the game's code (each as long as what it replaces).
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; =================================================================================================
; Hooks in the game's code (each the same length as what it replaces)
; =================================================================================================

; --- the game-mode table now enters name entry through our stub ---------------------------------
.BANK 0 SLOT 0
.ORGA GameModeLoadNameEntry
.SECTION "hook_load_name_entry" OVERWRITE
    .DW Stub_LoadNameEntry
.ENDS

; --- player menu: six entries, the sixth (OPTN) through our table ---------------------------------
.ORGA $1BFA                          ; LABEL_1BEE: ld a,$04 ; ld (Option_total_num),a
.SECTION "hook_menu_count" OVERWRITE
    call Stub_MenuCount
    nop
    nop
.ENDS
.ORGA $1C08                          ; ld hl,PlayerMenu_OptionTbl ; call GetPtrAndJump
.SECTION "hook_menu_table" OVERWRITE
    .DW PlayerMenuTable
.ENDS
; the menu window's open / redraw / close (LABEL_36DD / _36EF / _36FB: 11 rows, buffer $D8A4)
.ORGA $36DD
.SECTION "hook_menu_open" OVERWRITE
    ld a, MENU_OPEN
    jp Stub_Far
.ENDS
.ORGA $36EF
.SECTION "hook_menu_redraw" OVERWRITE
    ld a, MENU_REDRAW
    jp Stub_Far
.ENDS
.ORGA $36FB
.SECTION "hook_menu_close" OVERWRITE
    ld a, MENU_CLOSE
    jp Stub_Far
.ENDS

; --- PAUSE ---------------------------------------------------------------------------------------
; The game's PAUSE interrupt flips Paused, and the frame interrupt then draws nothing: that is the pause.
; On a map or in a dungeon (GAME = PLUS) ours only notes the press (PauseReq) and the game keeps running,
; until the map / dungeon code opens the Pause menu; a PAUSE while that menu is open asks it to close. The
; handler takes the game's 30 bytes ($0066-$0083: MainSetup starts at $0084) and two gaps before it.
.BANK 0 SLOT 0
.ORGA $0031                          ; 7 unused bytes before the frame interrupt's vector
.SECTION "stub_pause_note" OVERWRITE
PauseNote:
    ld (PauseReq), a                 ; (A is never 0 here)
PauseOut:
    pop af
    retn
.ENDS
.ORGA $005C                          ; 10 unused bytes before the PAUSE interrupt
.SECTION "stub_pause_toggle" OVERWRITE
PauseToggle:
    ld a, (Paused)                   ; the game's own pause
    cpl
    ld (Paused), a
    pop af
    retn
.ENDS
.ORGA $0066
.SECTION "pause_interrupt" OVERWRITE
    push af
    ld a, (PauseMenu)
    or a
    jr nz, PauseNote
    ld a, (GameMode)
    cp $05                           ; ship
    jr z, PauseToggle
    cp $0D                           ; interaction (talk, battle)
    jr z, PauseToggle
    cp $09                           ; map
    jr z, +
    cp $0B                           ; dungeon
    jr nz, PauseOut
+   jp Stub_PausePlus                ; PLUS: noted, NORMAL: the game's pause
.ENDS
.ORGA $1BE8                          ; LABEL_1BE1: call LABEL_36DD ; call LABEL_2ED9
.SECTION "hook_menu_enter" OVERWRITE
    ld a, FAR_MENU_ENTER
    call Stub_Far
    nop
.ENDS

.BANK 1 SLOT 1
.ORGA $6802                          ; the dungeon's buttons: ld a,(Ctrl_1_pressed) ; and $30
.SECTION "hook_dungeon_button" OVERWRITE
    ld a, FAR_DNG_BUTTON
    call Stub_Far
.ENDS
.BANK 0 SLOT 0

; --- full words: the battle menu and the spell lists ------------------------------------------
; The battle menu's open / redraw / close (LABEL_30C3 / _30D5 / _30E1: 6 tiles wide) and the spell
; list's open / close (LABEL_3478 / _34C9: A = the list, B = its spells).
.BANK 0 SLOT 0
.ORGA $30C3
.SECTION "hook_battle_open" OVERWRITE
    ld a, FAR_BATTLE_OPEN
    jp Stub_Far
.ENDS
.ORGA $30D5
.SECTION "hook_battle_draw" OVERWRITE
    ld a, FAR_BATTLE_DRAW
    jp Stub_Far
.ENDS
.ORGA $30E1
.SECTION "hook_battle_close" OVERWRITE
    ld a, FAR_BATTLE_CLOSE
    jp Stub_Far
.ENDS
.ORGA $3478
.SECTION "hook_spell_open" OVERWRITE
    ld e, a
    ld a, FAR_SPELL_OPEN
    jp Stub_Far
.ENDS
.ORGA $34C9
.SECTION "hook_spell_close" OVERWRITE
    ld a, FAR_SPELL_CLOSE
    jp Stub_Far
.ENDS

; --- AUTO BATTLE -------------------------------------------------------------------------------
; The frame interrupt of the plain waits ($C208 = 8, the one the menus use) reads the pad and moves the
; menu cursor: Far_Pad does both, and answers the battle menu with ATTACK. A battle's start: the loop
; that numbers $C2A0-$C2AB (LABEL_100F, 11 bytes) is in Far_BattleBegin.
.BANK 0 SLOT 0
.ORGA $01C5                          ; call ReadPad ; call LABEL_2E62
.SECTION "hook_frame_pad" OVERWRITE
    ld a, FAR_PAD
    call Stub_Far
    nop
.ENDS
.ORGA $1022                          ; ld hl,$C2AB ; ld b,12 ; - : ld a,b ; dec a ; ld (hl),a ; dec hl ; djnz -
.SECTION "hook_battle_begin" OVERWRITE
    ld a, FAR_BATTLE_BEGIN
    call Stub_Far
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS

.ORGA $0143                          ; the frame interrupt's end, every kind of frame: xor a ; ld ($C208),a
.SECTION "hook_frame_end" OVERWRITE
    call Stub_FrameEnd
    nop
.ENDS
.BANK 1 SLOT 1
.SECTION "stub_namecall34" FREE
NameCall34:                          ; from NameDispatch (bank 33): on to bank 34 (C = the FAR_* id); Stub_Far puts the bank back
    ld a, :Dispatch34
    ld ($FFFF), a
    ld a, c
    jp Dispatch34
.ENDS
.SECTION "stub_frame_end" FREE
Stub_FrameEnd:                       ; a button down = AUTO BATTLE is taken over (until the next battle;
    in a, ($DC)                      ; the game itself does not read the pad during texts and animations)
    cpl
    and $30
    jr z, +
    ld (AutoOff), a
+   xor a
    ld ($C208), a
    ret
.ENDS

; --- ITEM SORT ---------------------------------------------------------------------------------
; The list shows ViewIds (the inventory itself is never reordered); a chosen item is looked up again.
.BANK 0 SLOT 0
.ORGA $21D6                          ; PlayerMenu_Item: the USE / EQP / DRP box, 31 bytes to $21F5
.SECTION "hook_item_box" OVERWRITE
    ld a, FAR_ITEM_BOX
    call Stub_Far                    ; A = 0-2 the action, 3 = SORT was used, $FF = button 1
    cp 3
    jr z, @sorted
    jr nc, @close
    ld hl, ItemActionTbl
    call GetPtrAndJump
@close:
    ld a, FAR_ITEM_CLOSE
    call Stub_Far
    jr @end
@sorted:
    call CloseItemList               ; and open it again, in its new order
    jp PlayerMenu_Item
    nop
@end:
.ENDS
.ORGA $350F                          ; LABEL_34D5, after the cursor: slot = ListTop + A -> PickedSlot,
.SECTION "hook_item_pick" OVERWRITE  ; CurrentItem (18 bytes)
    ld l, a
    ld a, FAR_ITEM_PICK
    jp Stub_Far
    .DSB 12, $00
.ENDS
.ORGA $3521                          ; LABEL_3521: save what the list covers, then into LABEL_352D
.SECTION "hook_item_open" OVERWRITE
    ld a, FAR_ITEM_OPEN
    call Stub_Far
    jr @draw
    .DSB 5, $00
@draw:
.ENDS
.ORGA $34FC                          ; LABEL_34D5: the list's cursor (the wider list's first column)
.SECTION "hook_item_cursor" OVERWRITE
    call Stub_ListCursor
.ENDS

; --- LETTERS in the windows ------------------------------------------------------------------------
; Every window reaches the screen through one of these two loops, a row at a time. In place of the game's
; "ex de,hl ; ld bc,$40 ; add hl,bc ; ex de,hl" (DE on to the next row): the same, after the row's letters
; got the case chosen. Interrupts are off at both places.
.IFDEF HAS_FONT
.ORGA $3A73                          ; LABEL_3A68: a row per frame
.SECTION "hook_row_slow" OVERWRITE
    ld a, FAR_ROW
    call Stub_Far
    nop
.ENDS
.ORGA $3A97                          ; LABEL_3A83: all rows at once
.SECTION "hook_row_now" OVERWRITE
    ld a, FAR_ROW
    call Stub_Far
    nop
.ENDS
.ENDIF

; The stats window's rows come from two routines of their own; the same hook at their "DE on to the next row"
.IFDEF HAS_FONT
.ORGA $302A                          ; ld hl,$40 ; add hl,de ; ex de,hl
.SECTION "hook_stat_row_byte" OVERWRITE
    ld a, FAR_ROW12
    call Stub_Far
.ENDS
.ORGA $362D
.SECTION "hook_stat_row_word" OVERWRITE
    ld a, FAR_ROW12
    call Stub_Far
.ENDS
.ENDIF
; FULL WORDS: a wider stats window of our own, with the words spelled out
.ORGA $37DE                          ; ld hl,$DC04 ; ld de,$7920 ; ld bc,$0E18 ; call LABEL_3AA6
.SECTION "hook_status" OVERWRITE
    ld a, FAR_STATUS
    call Stub_Far                    ; (IX = the character)
    ret nz
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS
.ORGA $38C1                          ; ld hl,$DC04 ; ld de,$7920 ; ld bc,$0E18 ; jp $3A57
.SECTION "hook_status_end" OVERWRITE
    ld a, FAR_STATUS_END
    jp Stub_Far
    nop
    nop
    nop
    nop
    nop
    nop
    nop
.ENDS

; --- full names: the item list, the equipment, the shop, the message box, the enemy --------------
.ORGA $352D                          ; LABEL_352D: draw the list (LABEL_356B, its rows, has no caller left)
.SECTION "hook_list_draw" OVERWRITE
    ld a, FAR_LIST_DRAW
    jp Stub_Far
.ENDS
.ORGA $3540                          ; the freed room of LABEL_352D / _356B
.SECTION "stub_sram" OVERWRITE       ; HL = cartridge RAM, DE = VRAM, B rows of C bytes
SramSave:
    ld a, $08
    ld ($FFFC), a
    call CopyFromVram
    jr SramDone
SramDone:
    ld a, $80
    ld ($FFFC), a
    ret
NameCall:                            ; from Far_Call (bank 32): on to bank 33; Stub_Far puts the bank back
    ld a, :NameDispatch
    ld ($FFFF), a
    ld a, c
    jp NameDispatch
; the constants that depend on FULL WORDS: the message's two lines, the two list cursors
Stub_Line1:
    ld de, $7CCE
    ld bc, $1200
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld de, $7800 + 19 * 64 + 4 * 2   ; (B stays 18: the game's text breaks a full line by that count; a
    ret                              ; long name adds its extra letters, NameMsg)
Stub_Line2:
    ld de, $7D4E
    ld bc, $1201
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld de, $7800 + 21 * 64 + 4 * 2
    ret
Stub_ListCursor:
    ld hl, $796C
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld l, $5E
    ret
Stub_ShopCursor:
    ld hl, $788C
    ld a, (OptByte5)
    and WORDS_BIT
    ret z
    ld l, $80
    ret
.ENDS
.ORGA $3656                          ; CloseItemList
.SECTION "hook_list_close" OVERWRITE
    ld a, FAR_LIST_CLOSE
    jp Stub_Far
.ENDS
.ORGA $3707                          ; LABEL_3707: A = the character, kept
.SECTION "hook_equip" OVERWRITE
    ld e, a
    ld a, FAR_EQUIP
    call Stub_Far
    ld hl, $FFFF                     ; (the game leaves bank 2 here)
    ld (hl), $02
    ret
.ENDS
.ORGA $374D
.SECTION "hook_equip_close" OVERWRITE
    ld a, FAR_EQUIP_CLOSE
    jp Stub_Far
.ENDS
.ORGA $38CD
.SECTION "hook_shop_save" OVERWRITE
    ld a, FAR_SHOP_SAVE
    jp Stub_Far
.ENDS
.ORGA $38D9
.SECTION "hook_shop_top" OVERWRITE
    ld a, FAR_SHOP_TOP
    call Stub_Far
    jr @name_skip1
    .DSB 5, $00
@name_skip1:
.ENDS
.ORGA $3919
.SECTION "hook_shop_bottom" OVERWRITE
    ld a, FAR_SHOP_BOTTOM
    call Stub_Far
    .DSB 4, $00
.ENDS
.ORGA $3922
.SECTION "hook_shop_cursor" OVERWRITE
    call Stub_ShopCursor
.ENDS
.ORGA $393E                          ; a shop row, after rst $08 (HL = the item), C = the tile row
.SECTION "hook_shop_row" OVERWRITE
    ld d, c                          ; (DE is on the stack)
    ld a, (hl)
    or a
    jr nz, +
    ld c, a                          ; no item: no price either
+   ld b, a
    ld a, FAR_SHOP_ROW
    call Stub_Far
    jr @name_end2
    .DSB $3975 - $393E - 14, $00
@name_end2:
.ENDS
.ORGA $3999
.SECTION "hook_shop_close" OVERWRITE
    ld a, FAR_SHOP_CLOSE
    jp Stub_Far
.ENDS
.ORGA $31E1                          ; a message opens: save, draw the box (18 bytes)
.SECTION "hook_msg_open" OVERWRITE
    ld a, FAR_MSG_OPEN
    call Stub_Far
    jr @name_skip3
    .DSB 11, $00
@name_skip3:
.ENDS
.ORGA $31F4                          ; the text's first line: ld de,$7CCE ; ld bc,$1200
.SECTION "hook_msg_line1" OVERWRITE
    call Stub_Line1
    nop
    nop
    nop
.ENDS
.ORGA $3220                          ; code $5F: the box again, empty
.SECTION "hook_msg_clear" OVERWRITE
    ld a, FAR_MSG_CLEAR
    call Stub_Far
    jr @name_skip4
    .DSB 5, $00
@name_skip4:
.ENDS
.ORGA $323A                          ; the second line: ld de,$7D4E ; ld bc,$1201
.SECTION "hook_msg_line2" OVERWRITE
    call Stub_Line2
    nop
    nop
    nop
.ENDS
.ORGA $3267                          ; ld hl,CurrentBattle_EnemyName ; ld a,8
.SECTION "hook_msg_enemy" OVERWRITE
    ld a, FAR_ENEMY_NAME
    call NameMsg
.ENDS
.ORGA $3279                          ; ld a,(CurrentItem) ... ld a,8 (17 bytes)
.SECTION "hook_msg_item" OVERWRITE
    ld a, FAR_ITEM_NAME
    call NameMsg
    jr NameMsgEnd
NameMsg:                             ; the name in NameBuf ($65 after it), for Display65TerminatedString:
    call Stub_Far                    ; A = its letters beyond the game's name, added to the line's count
    add a, b                         ; (B), so the line still breaks where the game's would
    ld b, a
    ld a, 16
    ret
    .DSB 2, $00
NameMsgEnd:
.ENDS
.ORGA $3425                          ; LABEL_3420, a full line breaks by itself: ld de,$7D4E ; ld bc,$1201
.SECTION "hook_msg_wrap" OVERWRITE   ; (then ret)
    jp Stub_Line2
    nop
    nop
    nop
.ENDS
.ORGA $3439                          ; LABEL_3439: scroll (twice per new line)
.SECTION "hook_msg_scroll" OVERWRITE
    ld a, FAR_MSG_SCROLL
    jp Stub_Far
.ENDS
.ORGA $346C                          ; LABEL_3464, when a box is open
.SECTION "hook_msg_close" OVERWRITE
    ld a, FAR_MSG_CLOSE
    jp Stub_Far
.ENDS
.ORGA $30ED                          ; save under the enemy's name and HP (24 bytes)
.SECTION "hook_foe_save" OVERWRITE
    ld a, FAR_FOE_SAVE
    call Stub_Far
    jr @name_skip6
    .DSB 17, $00
@name_skip6:
.ENDS
.ORGA $3105                          ; LABEL_3105: the name's window (34 bytes)
.SECTION "hook_foe_draw" OVERWRITE
    ld a, FAR_FOE_DRAW
    call Stub_Far
    jr @name_skip7
    .DSB 27, $00
@name_skip7:
.ENDS
.ORGA $31AF                          ; LABEL_319E's end: restore under the name
.SECTION "hook_foe_close" OVERWRITE
    ld a, FAR_FOE_CLOSE
    jp Stub_Far
.ENDS

; --- MINI MAP: the end of every picture of the dungeon view, and the two routines that draw somebody into the view ----
; LABEL_5FFE (a battle's setup) and LABEL_617D (a person; A = who) start alike: bank 3 into slot 2 and two loops that
; clear $C800-$C8FF and $C440-$C4BF, 31 bytes. SceneStart does the same in its place (and takes the map away): the
; rest of the 31 bytes, twice, is room for stubs (stubs.asm "MINI MAP").
.BANK 1 SLOT 1
.ORGA $6B36                          ; LABEL_6AED's end: call $6C46 (the passages and doors into the picture) ; ret
.SECTION "hook_mini_view" OVERWRITE
    call Stub_ViewEnd
.ENDS
.ORGA $5FFE
.SECTION "hook_mini_battle" OVERWRITE
    call SceneStart
    jp $601D
.ENDS
.ORGA $617F                          ; (after its or a ; ret z)
.SECTION "hook_mini_person" OVERWRITE
    ld e, a
    call SceneStart
    ld a, e
    jp $619E
.ENDS

; --- TELEPORT: the jump, and the two places where a visit is noted -----------------------------
.BANK 0 SLOT 0
.ORGA $1C79                          ; the end of Fly: jp LABEL_787B (HL = the last church's record)
.SECTION "hook_warp" OVERWRITE
    jp Stub_Warp
.ENDS
.ORGA $0B14                          ; GameMode_Map, each frame: call LABEL_576A
.SECTION "hook_seen_map" OVERWRITE
    call Stub_SeenMap
.ENDS
.ORGA $0F80                          ; GameMode_LoadDungeon: call LABEL_6DE2
.SECTION "hook_seen_dungeon" OVERWRITE
    call Stub_SeenDungeon
.ENDS

; --- EXPERIENCE / MESETA: battle setup (LABEL_5FFE) stores the rewards ----------------------------
.BANK 1 SLOT 1
.ORGA $60BC                          ; ld ($C2DD),hl
.SECTION "hook_store_meseta" OVERWRITE
    call Stub_StoreMeseta
.ENDS
.ORGA $60D3                          ; ld (CurrentBattle_EXPReward),hl
.SECTION "hook_store_exp" OVERWRITE
    call Stub_StoreExp
.ENDS
; Only random battles get the multipliers; the set battles (story scripts, dungeon events: the bosses
; and their guards) keep their rewards. The two random-battle setups mark theirs:
.BANK 0 SLOT 0
.ORGA $3C1A                          ; GameMode_Interaction with $C29D set (Map_RunRandomBattles chose one)
.SECTION "hook_map_battle" OVERWRITE
    call Stub_RandomBattle
.ENDS
.ORGA $0F6F                          ; GameMode_Dungeon, after the encounter chance
.SECTION "hook_dungeon_battle" OVERWRITE
    call Stub_RandomBattle
.ENDS
.BANK 1 SLOT 1

; --- BATTLES: the encounter chance per step -------------------------------------------------------
.ORGA $5FA2                          ; Map_RunRandomBattles: ld b,(hl) ; ld a,(VehicleType)
.SECTION "hook_map_rate" OVERWRITE
    call Stub_MapRate
    nop
.ENDS
.BANK 0 SLOT 0
.ORGA $0F54                          ; GameMode_Dungeon: ld a,($C2E3) ; ld b,a
.SECTION "hook_dungeon_rate" OVERWRITE
    call Stub_DungeonRate
    nop
.ENDS

; --- DAMAGE OUT / IN: both places where battle damage is applied (add a,(ix+1)) -------------------
.ORGA $1268                          ; LABEL_125E: party attacks, party magic on enemies
.SECTION "hook_damage_1" OVERWRITE
    call Stub_Damage
.ENDS
.ORGA $15C2                          ; LABEL_15C2: enemy attacks and magic on the party
.SECTION "hook_damage_2" OVERWRITE
    call Stub_Damage
.ENDS

; --- FREE SHOPS: every price check, ld hl,(Current_money) ; or a ; sbc hl,de (8 places) -----------
.MACRO PAY_HOOK ARGS at
.ORGA at
.SECTION "hook_pay_\@" OVERWRITE
    call Stub_Pay
.ENDS
.ENDM
    PAY_HOOK $2A12
    PAY_HOOK $2AE8
    PAY_HOOK $2BFD
.BANK 1 SLOT 1
    PAY_HOOK $4B23
    PAY_HOOK $4E42
    PAY_HOOK $4FB8
    PAY_HOOK $508D
    PAY_HOOK $512A

; --- WALK SPEED: the map step (LABEL_7140) and the followers (LABEL_5A98 ...) ---------------------
; Where a hook is shorter than what it replaces, the rest stays as it was: it is never reached.
.ORGA $7166                          ; ld a,(VehicleType) ; or a ; ld a,$0F ; jr z,+ ; ld a,$07 ;
.SECTION "hook_walk_frames" OVERWRITE ; + ld (MoveCounter),a  (13 bytes)
    call Stub_WalkFrames
    jp $7173
.ENDS
.ORGA $7173                          ; ld de,1 ; ld a,(VehicleType) ; or a ; jr z,+ ; inc e  (10 bytes;
.SECTION "hook_walk_pixels" OVERWRITE ; also entered from $7159, the rest of a step)
    call Stub_WalkPixels
    jp $717D
.ENDS
.ORGA $5AA0                          ; (after ld a,(MoveCounter)) or a ; jp z,$5AFC ; cp $0F ; jp nz,$5B30
.SECTION "hook_walk_anim" OVERWRITE
    call Stub_WalkAnim               ; Z = counter 0, else carry = the step's first frame
    jp z, $5AFC
    jp nc, $5B30
.ENDS
.ORGA $5B3F                          ; ld (iy+$0E),7: the followers' animation timer
.SECTION "hook_walk_anim_timer" OVERWRITE
    call Stub_WalkAnimTimer
    nop
.ENDS
.ORGA $5B70                          ; or a ; jr nz,+ ; dec a ; + add a,(iy+2) ; ld (iy+2),a ; ret
.SECTION "hook_walk_follow_x" OVERWRITE
    jp Stub_WalkFollowX
.ENDS
.ORGA $5B7B                          ; sub 2 ; jr nz,+ ; dec a ; + add a,(iy+4) ; ld (iy+4),a ; ret
.SECTION "hook_walk_follow_y" OVERWRITE
    jp Stub_WalkFollowY
.ENDS

; --- RUN AWAY: BattleMenu_Run, from its chance test to the success path $19BA (21 bytes) ----------
.BANK 0 SLOT 0
.ORGA $19A5                          ; ld a,(RunChance) ; ld b,a ; call UpdateRNGSeed ; cp b ; jr nc,$19C5 ;
.SECTION "hook_run_away" OVERWRITE   ; ld a,(InteractionType) ; or a ; jr nz,$19BA ; call RetreatBlocked ; jr nz,$19C5
    ld a, FAR_RUN
    call Stub_Far                    ; Z = got away
    jp z, $19BA
    jp $19C5                         ; "... BLOCKS YOUR RETREAT."
.ENDS

; --- level-up: CalculateExp (LABEL_1754), once per living character after a battle ------------------
; The original gives one level per battle, so with EXPERIENCE above X1 the EXP runs past the next
; thresholds (the church then shows a wrapped number); and an EXP sum over 65535 is stored as 65535
; and skips the level check (ret c), for good once the EXP is there. Both stay as they were with
; GAME = NORMAL.
.BANK 0 SLOT 0
.ORGA $1774                          ; add hl,de ; jr nc,+ ; ld hl,$FFFF ; + ld (iy+exp),hl ; ret c
.SECTION "hook_exp_overflow" OVERWRITE
    call c, Stub_ExpCap              ; HL = 65535, carry kept only for NORMAL
    nop
    nop
.ENDS
; --- the start screen: START / CONTINUE / OPTIONS, and its settings into the game ---------------------
.ORGA $05DC                          ; GameMode_Intro: ld a,1 ; ld (Option_total_num),a ; call CheckOptionSelect ;
.SECTION "hook_title_menu" OVERWRITE ; or a ; jp nz,LABEL_634 (12 bytes)
    ld a, FAR_TITLE_MENU
    call Stub_Far                    ; 0 START, 1 CONTINUE, $FF = after OPTIONS (GameMode_LoadIntro is set)
    or a
    ret m
    jp nz, $0634
    nop
    nop
.ENDS
.ORGA $062B                          ; a New Game: call $42AC, the intro
.SECTION "hook_intro" OVERWRITE
    call Stub_Intro
.ENDS
.ORGA $062E                          ; LABEL_5E8's end (New Game): ld hl,Game_mode ; ld (hl),8 ; ret
.SECTION "hook_new_game" OVERWRITE
    ld a, FAR_NEW_GAME
    jp Stub_Far
.ENDS
.ORGA $06B9                          ; a save is loaded (the cartridge RAM is off again): ld a,($C316) ; cp $0B
.SECTION "hook_game_loaded" OVERWRITE
    ld a, FAR_LOADED
    call Stub_Far                    ; A and the flags of the game's cp
.ENDS
.ORGA $07A1                          ; GameMode_LoadIntro, display off: xor a ; ld ($C304),a ; ld ($C300),a
.SECTION "hook_title_draw" OVERWRITE  ; (the title's music follows, the game's own)
    ld a, FAR_TITLE_DRAW
    call Stub_Far
    nop
    nop
.ENDS

.ORGA $17A2                          ; inc (iy+level), after the "level up" text; bank 3 in slot 2
.SECTION "hook_level_up" OVERWRITE
    jp Stub_LevelUp                  ; on to LevelSpellCheck, or back to LevelUpText for one more level
.ENDS
.BANK 0 SLOT 0

; --- BUG FIXES ------------------------------------------------------------------------------------
.ORGA $169A                          ; after a battle, before the chest: ld hl,(BattleMeseta)
.SECTION "hook_battle_chest" OVERWRITE
    call Stub_BattleChest
.ENDS
.BANK 1 SLOT 1
.ORGA $4E91                          ; the Luveno is finished: ld a,7 ; ld (ShipProgress),a
.SECTION "hook_ship_done" OVERWRITE
    ld a, FAR_SHIP
    call Stub_Far
.ENDS

; --- INFINITE LIFE / MAGIC: with DAMAGE IN's place (Far_Damage), the other ways HP and MP go -----
.BANK 0 SLOT 0
.ORGA $151A                          ; an enemy's petrification (Medusa): ld a,(Odin) ... jp z,$1305
.SECTION "hook_petrify" OVERWRITE
    ld a, FAR_PETRIFY
    call Stub_Far                    ; Z = stopped, the enemy attacks instead
    jp z, PetrifyBlocked
    jp PetrifyDoes
.ENDS
.ORGA $1B8E                          ; LABEL_1B87: ld a,(character) ... ld a,(de) ; sub (hl) ; ret
.SECTION "hook_spell_cost" OVERWRITE
    ld a, FAR_MAGIC
    jp Stub_Far                      ; DE = the character's MP, A = the MP after the spell, carry = no
.ENDS
.ORGA $2902                          ; an opened chest: ld a,($C80F) ; cp $3D ; call nz,ChestTrap
.SECTION "hook_chest_trap" OVERWRITE
    ld a, FAR_TRAP
    call Stub_Far                    ; Z = no trap
    call nz, ChestTrap
.ENDS
.BANK 1 SLOT 1
.ORGA $79E2                          ; lava and gas: ld b,0 ; ld a,3 (C = the damage)
.SECTION "hook_field_damage" OVERWRITE
    call Stub_FieldDamage
    nop
.ENDS

; --- DIAGONAL WALKING: the pad bits of the step that starts, and the leader's facing ----------------
.ORGA $715E                          ; ld a,(Ctrl_1_held), before and $0F ; or $80 ; ld c,a
.SECTION "hook_diag_step" OVERWRITE
    call Stub_DiagStep
.ENDS
.ORGA $5B0E                          ; LABEL_5AFC: ld a,(Ctrl_1_held) ; and $0F
.SECTION "hook_diag_face" OVERWRITE
    ld a, FAR_FACE
    call Stub_Far
.ENDS

; --- HOVERCRAFT ON LAND: what blocks it, and boarding it -------------------------------------------
.ORGA $7532                          ; LABEL_74E4, the hovercraft's two probe points: call TileAttr,
.SECTION "hook_hover_probe_1" OVERWRITE  ; then and $0A
    call Stub_HoverAttr
.ENDS
.ORGA $753B
.SECTION "hook_hover_probe_2" OVERWRITE
    call Stub_HoverAttr
.ENDS
.BANK 0 SLOT 0
.ORGA $22FD                          ; ItemUse_Hovercraft: call WaterSearch
.SECTION "hook_hover_board" OVERWRITE
    call Stub_HoverBoard
.ENDS

; --- AUTO UNLOCK DOORS: a button in a dungeon: ld b,1 ; call CellAhead ; cp 4 ; jr nz,menu ; ld c,2 ;
; call open ($681B) ; ret z ; call the player menu. Far_Door returns Z and the door's picture for `open`.
.BANK 1 SLOT 1
.ORGA $680A                          ; call $6BCA ; cp $04 ; jr nz,$6817 ; ld c,$02
.SECTION "hook_door" OVERWRITE
    ld a, FAR_DOOR
    call Stub_Far
    jp nz, $6817                     ; nothing to open: the player menu
    ld c, a                          ; then the game's own call $681B
.ENDS

; --- FONT: the five places that load the game's letters (ld hl,GameFont ; ld de,$5800 ; call LoadTiles),
; each before a text screen. Far_Font loads ours and returns Z, or returns HL / DE for the game's own.
.IFDEF HAS_FONT
.MACRO FONT_HOOK ARGS at
.ORGA at
.SECTION "hook_font_\@" OVERWRITE
    ld a, FAR_FONT
    call Stub_Far
    call nz, LoadTiles
    nop
.ENDS
.ENDM
.BANK 0 SLOT 0
    FONT_HOOK $0664                       ; a game is loaded
    FONT_HOOK $0F8C                       ; a dungeon
    FONT_HOOK $3CBF                       ; menus, talk, battles
.BANK 1 SLOT 1
    FONT_HOOK $434B
    FONT_HOOK $4684

; the game draws its text a character at a time (LABEL_33D6): ours writes its two tiles, then on at $340B
.BANK 0 SLOT 0
.ORGA $33D6
.SECTION "hook_char" OVERWRITE
    di
    push bc
    push de
    ld a, ($FFFF)
    ld (CharBank), a
    ld a, (hl)
    ld (CharCode), a
    ld a, FAR_CHAR
    call Stub_Far
    jp $340B
Stub_LowerFont:                      ; from bank 32: the LOWERCASE tiles, which are in bank 33
    ld a, :LoadLowerFont
    ld ($FFFF), a
    call LoadLowerFont
    ld a, :Far_Font
    ld ($FFFF), a
    ret
    .DSB 18, $00
.ENDS
.ORGA $39B1                          ; the save slots' window (a picture in the cartridge RAM), 22 bytes
.SECTION "hook_save_list" OVERWRITE
    ld a, FAR_SAVE_LIST
    call Stub_Far
    jr @drawn
    .DSB 15, $00
@drawn:
.ENDS
.ENDIF

