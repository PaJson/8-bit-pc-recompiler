; Phantasy Star Plus: bank 32: the menu windows, the damage arithmetic, the OPTIONS page.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; =================================================================================================
; Bank 32: the menu windows and the damage arithmetic (called through the stubs, bank 32 in slot 2)
; =================================================================================================
.BANK 32 SLOT 2

; --- A = MENU_* / FAR_* (from Stub_Far, bank 32 in slot 2) ----------------------------------------
.SECTION "far_menu" FREE
Far_Call:
    cp FAR_PAD                       ; (every frame: first)
    jp z, Far_Pad
    cp FAR_STATS
    jp z, StatsScreen
    cp FAR_TITLE_MENU
    jp z, Far_TitleMenu
    cp FAR_STATUS
    jp z, Far_Status
    cp FAR_STATUS_END
    jp z, Far_StatusEnd
    cp FAR_MSG_OPEN                  ; full names and the rest from there: bank 33
    jp nc, NameCall
    cp FAR_BATTLE_BEGIN
    jp z, Far_BattleBegin
    cp FAR_WALK_ANIM
    jp z, Far_WalkAnim
    cp FAR_SEEN_MAP
    jp z, Far_SeenMap
    cp FAR_SEEN_DNG
    jp z, Far_SeenDungeon
    cp MENU_FLY
    jp z, FlyMenu
    cp FAR_WARP
    jp z, Far_Warp
    cp FAR_COUNT
    jp z, Far_MenuCount
    cp FAR_ITEM_BOX
    jp z, Far_ItemBox
    cp FAR_ITEM_CLOSE
    jp z, Far_ItemClose
    cp FAR_ITEM_OPEN
    jp z, Far_ItemOpen
    cp FAR_ITEM_PICK
    jp z, Far_ItemPick
    cp FAR_DNG_BUTTON
    jp z, Far_DungeonButton
    cp FAR_BATTLE_OPEN
    jp z, Far_BattleOpen
    cp FAR_BATTLE_DRAW
    jp z, Far_BattleDraw
    cp FAR_BATTLE_CLOSE
    jp z, Far_BattleClose
    cp FAR_SPELL_OPEN
    jp z, Far_SpellOpen
    cp FAR_SPELL_CLOSE
    jp z, Far_SpellClose
    cp FAR_RUN
    jp z, NameCall                   ; (Far_RunAway: in bank 33, to make room here)
    cp FAR_CHEST
    jp z, NameCall                   ; (Far_CastleChest: in bank 33, to make room here)
    cp FAR_SHIP
    jp z, NameCall                   ; (Far_ShipDone: in bank 33, to make room here)
    cp FAR_EXP
    jp z, Far_StoreExp
    cp FAR_MESETA
    jp z, Far_StoreMeseta
    cp MENU_OPTIONS
    jp z, OptionsMenu
    cp FAR_PETRIFY
    jp z, NameCall                   ; (Far_Petrify: in bank 33, to make room here)
    cp FAR_MAGIC
    jp z, NameCall                   ; (Far_SpellCost: in bank 33, to make room here)
    cp FAR_TRAP
    jp z, NameCall                   ; (Far_ChestTrap: in bank 33, to make room here)
    cp FAR_DIAG
    jp z, NameCall                   ; (Far_DiagStep: in bank 33, to make room here)
    cp FAR_FACE
    jp z, NameCall                   ; (Far_DiagFace: in bank 33, to make room here)
    cp FAR_DOOR
    jp z, NameCall                   ; (Far_Door: in bank 33, to make room here)
.IFDEF HAS_FONT
    cp FAR_FONT
    jp z, Far_Font
.ENDIF
    cp MENU_CLOSE
    jr z, @close
    cp MENU_REDRAW
    jr z, @redraw
    call MenuHeight                  ; open: B = rows, HL = picture
    ld a, b
    ld (MenuShown), a
    ld a, c
    ld (MenuShownW), a
    push hl
    call SaveUnderMenu               ; one row per frame, as the game's windows
    pop hl
    ld de, $7842
    call CopyToVramAnimated
    ret
@redraw:
    call MenuHeight
    ld a, (MenuShownW)
    cp c
    jr nz, @resize
    ld a, (MenuShown)
    cp b
    jr z, +
@resize:
    push bc                          ; TELEPORT or FULL WORDS was switched: put the old background back,
    push hl                          ; save the new size
    ld a, (MenuShownW)
    ld c, a
    ld a, (MenuShown)
    ld b, a
    ld hl, MenuBuf
    ld de, $7842
    call CopyToVramNow
    pop hl
    pop bc
    ld a, b
    ld (MenuShown), a
    ld a, c
    ld (MenuShownW), a
    push bc
    push hl
    call SaveUnderMenu
    pop hl
    pop bc
+   ld de, $7842
    jp CopyToVramNow
@close:
    xor a                            ; (a PAUSE during the player menu is spent)
    ld (PauseReq), a
    ld a, (MenuShownW)
    ld c, a
    ld a, (MenuShown)
    ld b, a
    ld hl, MenuBuf
    ld de, $7842
    call CopyToVramAnimated
    ret

MenuHeight:                          ; B = the menu's rows, C = its bytes per row, HL = its picture
    ld a, (OptByte0)
    rrca
    jr c, +
    ld bc, MENU_ROWS_NORMAL << 8 | (MENU_W_SHORT * 2)
    ld hl, MenuPictureNormal         ; NORMAL: the game's window, five entries
    ret
+   ld a, (OptByte5)
    and WORDS_BIT
    jr nz, @full
    ld bc, MENU_ROWS << 8 | (MENU_W_SHORT * 2)
    ld hl, MenuPictureShort
    ld a, (OptByte5)
    and $03
    ret z
    ld b, MENU_ROWS_FLY
    ld hl, MenuPictureFlyShort
    ret
@full:
    ld bc, MENU_ROWS << 8 | (MENU_W * 2)
    ld hl, MenuPicture
    ld a, (OptByte5)
    and $03
    ret z
    ld b, MENU_ROWS_FLY
    ld hl, MenuPictureFly
    ret

SaveUnderMenu:                       ; B rows of C bytes under the menu -> MenuBuf
    ld de, $7842                     ; row 1, column 1
    ld hl, MenuBuf
    call CopyFromVram
    ret

; (CopyToVramAnimated starts with push bc: a `ld bc,n ; jp` to it would look to the PC recompiler like
; a jump with the continuation n pushed, so our code calls it.)
CopyToVramNow:                       ; HL = source, DE = VRAM write address, B rows of C bytes
.IFDEF HAS_FONT
    ld a, (OptByte4)                 ; small letters take longer a row than the screen takes to draw one:
    and $03                          ; start when the beam has passed the first row, so it stays ahead and
    cp 3                             ; the next picture shows the whole window, never capitals
    jr nz, +
    ld a, b
    cp 2
    call nc, WaitRowDrawn
+
.ENDIF
    di
-   push bc
    rst $08
    ld b, c
    ld c, $BE
--  outi
    jp nz, --
.IFDEF HAS_FONT
    ld a, FAR_ROW                    ; the row's letters (LETTERS), then DE on to the next row
    call Stub_Far
    ld a, (OptByte4)                 ; (so long with interrupts off would delay the frame's: let it in
    and $03                          ; between two rows)
    cp 3
    jr nz, +
    ei
    nop
    di
+
.ELSE
    ex de, hl
    ld bc, $0040
    add hl, bc
    ex de, hl
.ENDIF
    pop bc
    djnz -
    ei
    ret

.IFDEF HAS_FONT
WaitRowDrawn:                        ; DE = a VRAM write address: waits until the beam has left its row
    push hl
    ld a, e
    rlca
    rlca
    and $03
    ld l, a
    ld a, d
    and $07
    add a, a
    add a, a
    or l                             ; the screen row
    add a, a
    add a, a
    add a, a
    add a, 8                         ; the line below it
    ld l, a
-   in a, ($7E)
    cp l
    jr nz, -
    pop hl
    ret
.ENDIF
.ENDS

; DAMAGE OUT / IN, for add a,(ix+1) with A = 256 - damage and IX = the target's record: the party
; $C400-$C43F (DAMAGE IN), the enemies $C440-$C4BF (DAMAGE OUT). X2 ... X10 = damage x N, 255 at
; most; X0.5 = half, rounded up (a hit of 1 stays 1); X0 leaves the HP as it is (A = HP, carry set:
; the game stores it). Then the game's own `jr c` / 0 HP handling follows.
.BANK 33 SLOT 2
.SECTION "far_damage" FREE
Far_Damage:
    or a
    jr z, @orig                      ; (no damage byte: as the original)
    push hl
    push bc
    ld c, a                          ; C = 256 - damage
    push ix
    pop hl
    ld a, h
    cp $C4
    jr nz, @plain
    ld a, (OptByte1)
    ld b, a
    ld a, l
    cp $40
    jr c, @in
    cp $C0
    jr nc, @plain
    ld a, b                          ; an enemy: DAMAGE OUT
    jr @have
@in:
    ld a, (OptByte2)                 ; the party: INFINITE LIFE, else DAMAGE IN
    and OPT_LIFE
    jr nz, @none
    ld a, b
    rrca
    rrca
    rrca
@have:
    and $07
    jr z, @plain                     ; X1
    cp MULT_X0
    jr z, @none
    cp MULT_HALF
    jr z, @half
    ld l, a
    ld h, 0
    push de
    ld de, DamageFactors
    add hl, de
    pop de
    ld b, (hl)                       ; B = the factor
    ld a, c
    neg
    ld c, a                          ; C = damage (1-255)
    xor a
-   add a, c
    jr c, +
    djnz -
    jr @apply
+   ld a, $FF                        ; 255 at most
    jr @apply
@half:
    ld a, c
    neg
    srl a
    adc a, 0                         ; (damage + 1) / 2
@apply:
    neg
    pop bc
    pop hl
    add a, (ix+1)
    ret
@none:
    pop bc
    pop hl
    ld a, (ix+1)
    add a, 0                         ; Z = HP already 0
    scf
    ret
@plain:
    ld a, c
    pop bc
    pop hl
@orig:
    add a, (ix+1)
    ret

DamageFactors:                       ; by stored value, below X0
    .DB 1, 2, 4, 6, 8, 10
.ENDS
.BANK 32 SLOT 2

; INFINITE LIFE, petrification: Z = stopped, as by Odin's Mirror Shield (the game's own test)
.BANK 33 SLOT 2
.SECTION "far_infinite" FREE
Far_Petrify:
    ld a, (OptByte2)
    and OPT_LIFE
    jr z, +
    xor a
    ret
+   ld a, (Odin)
    or a
    jr z, +
    ld a, (Odin + $0C)               ; his shield
    cp $1F                           ; the Mirror Shield
    ret
+   or 1
    ret

; INFINITE MAGIC: DE = the character's MP, A = MP - cost with the carry of the subtraction, as the
; end of LABEL_1B87; YES: A = MP (the caller stores it), carry still set when the MP is too low.
; HL = the spell's cost.
Far_SpellCost:
    ld a, ($C267)                    ; the character
    add a, a
    add a, a
    add a, a
    add a, a
    ld de, Alis + 2
    add a, e
    ld e, a
    ld a, (OptByte2)
    and OPT_MAGIC
    jr nz, +
    ld a, (de)
    sub (hl)
    ret
+   ld a, (de)
    cp (hl)
    ret

; INFINITE LIFE, a chest: Z = no trap ($3D = none, as the game's own test)
Far_ChestTrap:
    ld a, (OptByte2)
    and OPT_LIFE
    jr z, +
    xor a
    ret
+   ld a, ($C80F)
    cp $3D
    ret
.ENDS
.BANK 32 SLOT 2

.SECTION "far_name_entry" FREE         ; the name screen shows capitals, J ; " too: under LOWERCASE their
Far_NameEntry:                        ; tiles hold small letters, so it gets Pristine's capitals
    call Moved_LoadNameEntry
.IFDEF HAS_FONT
    ld a, (OptByte4)
    and $03
    cp 3
    ret nz
    ld a, 1
    jp ShowFont
.ELSE
    ret
.ENDIF
.ENDS
.IFDEF HAS_FONT
.SECTION "far_font" FREE
Far_Font:
    ld a, 3                          ; a text screen: a sentence starts
    ld (CapState), a
    ld a, (OptByte4)
    and $03
    jr z, +
    call LoadNewFont
    xor a                            ; Z: nothing left to load
    ret
+   ld hl, GameFont                  ; NZ: the game's own load (its bank is in slot 2 again by then)
    ld de, $5800
    or 1
    ret

ShowFont:                            ; A = FONT, chosen in the OPTIONS window; keeps BC
    or a
    jr nz, LoadNewFont
    push bc
    ld hl, GameFontCopy              ; the game's own is in bank 16, out of reach from here
    ld de, $5800
    call LoadTiles                   ; (bank 0, switches no banks)
    pop bc
    ret

LoadNewFont:                         ; font A: 1, 2 into the letters' tiles $C0-$EB; 3 also into $EC-$FF
    cp 3
    jp z, Stub_LowerFont
    push bc                          ; (keeps BC)
    ld b, FONT_TILES
    ld hl, NewFont1
    cp 2
    jr nz, +
    ld hl, NewFont2
+
    ld de, $5800
-   push bc
    di
    rst $08                          ; VRAM write address DE
    ld bc, $20BE                     ; 32 bytes to the data port
--  outi
    jr nz, --                        ; 28 cycles a byte: safe with the display on
    ei
    ld bc, $0020
    ex de, hl
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    pop bc
    ret
.ENDS
.ENDIF

; DIAGONAL WALKING: Z = the step is as the game's (one direction held, or the up / down step's turn),
; NZ = try A = 6 (left) / 8 (right). Keeps HL.
.BANK 33 SLOT 2
.SECTION "far_diagonal" FREE
Far_DiagStep:
    xor a
    ld (DiagSide), a
    ld a, (OptByte2)
    and OPT_DIAG
    jr z, @off
    ld a, (Ctrl_1_held)
    and $03
    jr z, @off
    ld a, (Ctrl_1_held)
    and $0C
    jr z, @off
    ld a, (DiagTurn)
    xor 1
    ld (DiagTurn), a
    ret z
    ld a, (Ctrl_1_held)
    and $04                          ; left
    ld a, 6
    jr nz, +
    ld a, 8
+   or a
    ret
@off:
    xor a
    ld (DiagTurn), a
    ret

; for ld a,(Ctrl_1_held) ; and $0F: on a sideways step with two directions still held, the leader
; faces sideways
Far_DiagFace:
    ld a, (DiagSide)
    or a
    jr z, @pad
    ld a, (Ctrl_1_held)
    and $03
    jr z, @pad
    ld a, (Ctrl_1_held)
    and $0C
    ret nz
@pad:
    ld a, (Ctrl_1_held)
    and $0F
    ret
.ENDS
.BANK 32 SLOT 2

; EXPERIENCE and MONEY x1 / 2 / 4 / 6 / 8 / 10 / 25 / 50 / 100 (65535 at most, as the game's own
; 16-bit values), x0 or x0.5, for ld (CurrentBattle_EXPReward),hl / ld (BattleMeseta),hl with HL =
; the reward; only in random battles (RandomBattle), the set battles keep theirs. Meseta 0 is a
; battle without a chest (unless the enemy drops an item), as in the original. X0.5 carries the
; half to the next reward, so two rewards of 1 give 1. Keeps DE.
.SECTION "far_rewards" FREE
Far_StoreExp:
    ld bc, HalfExp
    ld a, (RandomBattle)
    or a
    ld a, (OptByte3)
    call nz, ScaleReward
    ld (CurrentBattle_EXPReward), hl
    ret

Far_StoreMeseta:
    ld bc, HalfMeseta
    ld a, (RandomBattle)
    or a
    ld a, (OptByte3)
    rrca
    rrca
    rrca
    rrca
    call nz, ScaleReward
    ld (BattleMeseta), hl
    ret

RewardFactors:
    .DB 1, 2, 4, 6, 8, 10, 25, 50, 100, 0

ScaleReward:                         ; HL x the factor of value A bits 0-3 (65535 at most); BC = the
    and $0F                          ; reward's carried half; keeps DE
    cp N_REWARD
    ret nc                           ; (not stored by the menu: as the original)
    cp REW_HALF
    jr z, @half
    push de
    ex de, hl                        ; DE = the reward
    ld l, a
    ld h, 0
    push de
    ld de, RewardFactors
    add hl, de
    pop de
    ld a, (hl)                       ; A = the factor
    ld hl, 0
    ld b, 8                          ; shift and add, highest bit first (Stub_Far keeps BC)
-   add hl, hl
    jr c, @max
    rla
    jr nc, +
    add hl, de
    jr c, @max
+   djnz -
    pop de
    ret
@max:
    ld hl, $FFFF
    pop de
    ret
@half:                               ; (reward + carried half) / 2, the remainder is carried on
    push de
    ld a, (bc)
    ld e, a
    ld d, 0
    add hl, de                       ; 17 bits: rr h takes the carry in
    rr h
    rr l
    ld a, d
    rla
    ld (bc), a
    pop de
    ret
.ENDS

; RUN AWAY. Z = the party gets away, NZ = "... BLOCKS YOUR RETREAT." NORMAL is the game's own test
; (a random byte below the enemy's chance, and in a random dungeon battle an open cell behind or
; beside the party); ALWAYS gets away, except from the five bosses with chance 0 (the game never lets
; the party flee them, the Escaper item neither), which keep the game's test.
.BANK 33 SLOT 2
.SECTION "far_run_away" FREE
Far_RunAway:
    ld a, (OptByte2)
    and OPT_RUN
    jr z, @test
    ld a, (RunChance)
    or a
    jr nz, @away
@test:
    ld a, (RunChance)
    ld b, a
    call UpdateRNGSeed
    cp b
    jr nc, @blocked
    ld a, (InteractionType)
    or a
    jr nz, @away
    call RetreatBlocked
    ret
@away:
    xor a
    ret
@blocked:
    ld a, 1
    or a
    ret
.ENDS
.BANK 32 SLOT 2

; AUTO UNLOCK DOORS: Z = open the door ahead, A = what the game's open routine takes (2 = unlocked, as the
; original; 3 = dungeon key door, 4 = magically sealed door, as the key items set $C2D8); NZ = no door to
; open. The keys are not used up, as in the game.
.BANK 33 SLOT 2
.SECTION "far_door" FREE
Far_Door:
    ld b, 1
    call CellAhead                   ; (switches no banks)
    ld b, 2
    cp 4
    jr z, @open
    ld c, a
    ld a, (OptByte4)
    and OPT_DOORS
    jr z, @no
    ld a, c
    ld d, ITEM_DUNGEONKEY            ; D, E = the keys that open this door
    ld e, ITEM_MIRACLEKEY
    ld b, 3
    cp 5
    jr z, @keys
    ld d, ITEM_MIRACLEKEY
    ld b, 4
    cp 6
    jr nz, @no
@keys:
    ld a, (InventoryCount)
    or a
    jr z, @no
    ld c, a
    ld hl, Inventory
-   ld a, (hl)
    cp d
    jr z, @open
    cp e
    jr z, @open
    inc hl
    dec c
    jr nz, -
@no:
    or 1
    ret
@open:
    ld a, b
    cp a                             ; Z
    ret
.ENDS
.BANK 32 SLOT 2

; BUG FIXES, both found by the PS retranslation (PSRP) and redone here.
; The Air Castle: leaving it needs the Laerma nuts with Myau alive, else Alis's Fly, Noah's Rise or a
; TranCarpet, and there is no inn up there. If none of them is left, the chest of the Lassic battle,
; or of any later battle at the castle, holds a TranCarpet (the game's own chest texts and full-
; inventory prompt follow). Keeps DE.
.BANK 33 SLOT 2
.SECTION "far_castle_chest" FREE
Far_CastleChest:
    ld a, (OptByte2)
    and OPT_FIXES
    ret z
    ld a, (BattleEnemy)
    cp $48                           ; Lassic
    jr z, @castle
    ld a, (LassicBeaten)
    or a
    ret z
    ld a, (MapNumber)
    cp $17
    jr z, @castle
    ld a, (DungeonNumber)
    sub $35
    cp 5
    ret nc
@castle:
    ld a, (Myau)
    rrca
    ret c                            ; Myau alive: the nuts
    ld a, (Alis)
    rrca
    jr nc, +
    ld a, (Alis + $0F)
    cp 2
    jr c, +
    ld a, (Alis + 2)
    cp 8
    ret nc                           ; Alis can cast Fly
+   ld a, (Noah)
    rrca
    jr nc, +
    ld a, (Noah + $0F)
    cp 5
    jr c, +
    ld a, (Noah + 2)
    cp 12
    ret nc                           ; Noah can cast Rise
+   ld a, (InventoryCount)
    cp 25
    jr c, +
    ld a, 24
+   or a
    jr z, @give
    ld b, a
    ld hl, Inventory
-   ld a, (hl)
    cp ITEM_TRANCARPET
    ret z
    inc hl
    djnz -
@give:
    ld a, ITEM_TRANCARPET
    ld (BattleChestItem), a
    ret
.ENDS
.BANK 32 SLOT 2

; The ship: when the Luveno is finished the spaceports close, so with Paseo (Motavia) as the last
; church, Fly or a TranCarpet would leave the party on Motavia and the ship on Palma. The last church
; becomes Camineet's. Then the game's own ld a,7 ; ld (ShipProgress),a.
.BANK 33 SLOT 2
.SECTION "far_ship_done" FREE
Far_ShipDone:
    ld a, (OptByte2)
    and OPT_FIXES
    jr z, +
    ld a, (LastChurch)
    cp 4
    jr nz, +
    ld a, 1
    ld (LastChurch), a
+   ld a, 7
    ld (ShipProgress), a
    ret
.ENDS
.BANK 32 SLOT 2


; one option: label (18 characters, less when the values are wider than OPT_VALUE), settings byte, shift,
; mask, number of values, value width, value texts (by stored value)
.MACRO OPTION ARGS label, byte, shift, mask, count, values, width
    .DW label
    .DW byte
    .IF NARGS == 7
    .DB shift, mask, count, width
    .ELSE
    .DB shift, mask, count, OPT_VALUE
    .ENDIF
    .DW values
.ENDM
.DEFINE OPT_SIZE 10

.SECTION "options_data" FREE
OptionTable:                         ; page 1 MULTIPLIERS: GAME (on the start screen), EXPERIENCE ...
    OPTION TxtGame,    OptByte0, 0, $01, 2, ValGame
    OPTION TxtExp,     OptByte3, 0, $0F, N_REWARD, ValReward
    OPTION TxtMoney,   OptByte3, 4, $0F, N_REWARD, ValReward
    OPTION TxtDmgOut,  OptByte1, 0, $07, 8, ValMult
    OPTION TxtDmgIn,   OptByte1, 3, $07, 8, ValMult
                                     ; page 2 TRAVEL (BATTLES stays here: with GAME the first page would have 6 rows)
    OPTION TxtWalk,    OptByte2, 0, $03, 3, ValWalk
    OPTION TxtBattles, OptByte0, 6, $03, 4, ValBattles
    OPTION TxtTeleport, OptByte5, 0, $03, 3, ValTeleport, 8
    OPTION TxtMini,    OptByte0, 3, $03, 3, ValMini
                                     ; page 3 HELPERS
    OPTION TxtAuto,    OptByte1, 7, $01, 2, ValNoYes
    OPTION TxtRun,     OptByte2, 2, $01, 2, ValRun
    OPTION TxtDiag,    OptByte2, 6, $01, 2, ValNoYes
    OPTION TxtHover,   OptByte2, 7, $01, 2, ValNoYes
    OPTION TxtDoors,   OptByte4, 2, $01, 2, ValNoYes
                                     ; page 4 CHEATS
    OPTION TxtLife,    OptByte2, 4, $01, 2, ValNoYes
    OPTION TxtMagic,   OptByte2, 5, $01, 2, ValNoYes
    OPTION TxtShops,   OptByte1, 6, $01, 2, ValNoYes
    OPTION TxtReveal,  OptByte0, 2, $01, 2, ValReveal     ; MAP: SEEN = what you explored, ALL = everything
    OPTION TxtAddItem, OptByte0, 1, $01, 1, ValBlank      ; button 2: the item list (no value of its own)
                                     ; page 5 FIXES
    OPTION TxtFixes,   OptByte2, 3, $01, 2, ValNoYes
    OPTION TxtWords,   OptByte5, 4, $01, 2, ValNoYes     ; (here and not on OTHER: that page is full, OPT_PAGE rows)
                                     ; page 6 SOUND TEST (start screen only)
    OPTION TxtSong,    SndTestSong, 0, $FF, 20, 0         ; (values 0 = shown as the number 01-20)
    OPTION TxtEffect,  SndTestEff, 0, $FF, 53, 0         ; (01-53)
    OPTION TxtStop,    SndTestSong, 0, $00, 1, ValBlank     ; button 2: all sound off (no value)
    OPTION TxtSound,   SndByte, 0, $01, 2, ValSound
                                     ; page 7 OTHER
.IFDEF HAS_FONT
    OPTION TxtFont,    OptByte4, 0, $03, 3, ValFont, 9    ; 3 = PRISTINE with LETTERS = SMALL
    OPTION TxtLetters, OptByte4, 1, $01, 2, ValLetters, 8  ; FONT's bit 1, with PRISTINE (bit 0) only
.ENDIF
    OPTION TxtSound,   SndByte, 0, $01, 2, ValSound      ; only with the FM driver in the ROM (OptHidden)
    OPTION TxtDefaults, OptByte0, 1, $01, 1, ValBlank    ; button 2: "SET DEFAULTS?" (no value of its own)
    OPTION TxtVersion, OptByte0, 1, $00, 1, ValVersion   ; (always its first text) the cursor passes it (OptSkip)

PageStart:  .DB 1, 5, 9, 14, 19, 21, 25, N_OPT   ; the first option of each page, and the end of the last (the
                                         ; start screen's first page starts with GAME, option 0)
PageTitle:  .DW TxtMult, TxtTravel, TxtHelp, TxtCheats, TxtFixesPage, TxtSoundTest, TxtOther
TxtSoundTest: .DB 12
            .ASC " SOUND TEST "
TxtOther:   .DB 7
            .ASC " OTHER "
TxtFixesPage: .DB 7
            .ASC " FIXES "
TxtMult:    .DB 13                  ; in the top frame: length, text
            .ASC " MULTIPLIERS "
TxtTravel:  .DB 8
            .ASC " TRAVEL "
TxtHelp:    .DB 9
            .ASC " HELPERS "
TxtCheats:  .DB 8
            .ASC " CHEATS "
TxtPalma:   .DB 7
            .ASC " PALMA "
TxtMotavia: .DB 9
            .ASC " MOTAVIA "
TxtDezoris: .DB 9
            .ASC " DEZORIS "
TxtSpecial: .DB 9
            .ASC " SPECIAL "
TxtFly:     .DB 10
            .ASC " TELEPORT "
PlanetTitle: .DW TxtPalma, TxtMotavia, TxtDezoris, TxtSpecial
TxtNone:    .ASC "NO PLACES VISITED YET"

TxtExp:     .ASC "EXPERIENCE        "
TxtMoney:   .ASC "MONEY             "
TxtBattles: .ASC "BATTLES           "
TxtRun:     .ASC "RUN AWAY          "
TxtDmgOut:  .ASC "DAMAGE OUT        "
TxtDmgIn:   .ASC "DAMAGE IN         "
TxtWalk:    .ASC "WALK SPEED        "
TxtLife:    .ASC "INFINITE LIFE     "
TxtMagic:   .ASC "INFINITE MAGIC    "
TxtShops:   .ASC "FREE SHOPS        "
TxtDoors:   .ASC "AUTO UNLOCK DOORS "
TxtFixes:   .ASC "BUG FIXES         "
TxtAuto:    .ASC "AUTO BATTLE       "
TxtDiag:    .ASC "DIAGONAL WALKING  "
TxtHover:   .ASC "HOVERCRAFT ON LAND"
TxtFont:    .ASC "FONT              "
TxtLetters: .ASC "LETTERS           "
ValLetters: .ASC "CAPITALS", "   SMALL"
TxtSound:   .ASC "SOUND             "
ValSound:   .ASC "   PSG", "    FM"
TxtWords:   .ASC "FULL WORDS        "
TxtAddItem: .ASC "ADD ITEM          "
TxtReveal:  .ASC "MAP REVEAL        "
ValReveal:  .ASC "  SEEN", "   ALL"
TxtSong:    .ASC "SONG              "
TxtEffect:  .ASC "EFFECT            "
TxtStop:    .ASC "STOP              "
TxtTeleport: .ASC "TELEPORT          "
TxtMini:    .ASC "MINI MAP          "
ValMini:    .ASC "   OFF", " NORTH", " AHEAD"
TxtGame:    .ASC "GAME              "
TxtDefaults: .ASC "SET DEFAULTS      "
TxtVersion: .ASC "VERSION           "
ValVersion: .ASC PATCH_VERSION_6         ; (OPT_VALUE characters, right-aligned as every value)
ValGame:    .ASC "NORMAL", "  PLUS"
ValBlank:   .ASC "      "
ValTeleport: .ASC "     OFF", " VISITED", "     ALL"
ValFont:    .ASC "  DEFAULT", " PRISTINE", "  POLARIS"
TxtPage:    .ASC "PAGE"                  ; the last row: <PAGE>
.DEFINE DEF_COL  (OPT_W - 14) / 2       ; (whole cells: WLA does not round)
TxtAsk:     .ASC "SET DEFAULTS?"
TxtNo:      .ASC "     NO      "
TxtYes:     .ASC "     YES     "
TxtBlank:   .ASC "             "

; the original first, then upward, the values below it last: Right goes up, Left goes down, and the
; list wraps round, so the original sits between the two directions
ValMult:    .ASC "    X1", "    X2", "    X4", "    X6", "    X8", "   X10", "    X0", "  X0.5"
ValReward:  .ASC "    X1", "    X2", "    X4", "    X6", "    X8", "   X10", "   X25", "   X50"
            .ASC "  X100", "    X0", "  X0.5"
ValNoYes:   .ASC "    NO", "   YES"
ValBattles: .ASC "NORMAL", "DOUBLE", "  NONE", "  HALF"
ValRun:     .ASC "NORMAL", "ALWAYS"
ValWalk:    .ASC "    X1", "    X2", "    X4"
.ENDS

.SECTION "options_menu" FREE
OptionsMenu:
    ld a, (PauseMenu)                ; in this window PAUSE is SET DEFAULTS: only noted
    ld (OptPauseSave), a
    ld a, 1
    ld (PauseMenu), a
    xor a
    ld (PauseReq), a
    ld hl, OptBuf                    ; save what the window covers
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyFromVram
    xor a
    ld (OptRow), a
    ld (OptPage), a
    ld (OptBlink), a
    ld de, OPT_VRAM                  ; draw it one row per frame, as the game's windows open
    call DrawPage

@loop:
    ld a, $08
    call WaitForVInt
    call DrawCursor
    ld a, (PauseReq)
    or a
    jr z, +
    xor a
    ld (PauseReq), a
    call AskDefaults
    jp @loop
+   ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: close
    jp nz, @close
    ld c, a
    and $03                          ; up / down: the page's options and the PAGE row, round
    jp z, @value
    ld a, FRAME_L                    ; take the cursor off the old row
    call PutCursorTile
    call PageCount
    ld b, a                          ; B = options on this page
@step:
    ld a, (OptRow)
    bit 0, c
    jr z, @down
    or a
    jr z, @toPage                    ; up from the first option
    cp OPT_PAGE
    jr z, @toLast
    dec a
    jr @move
@down:
    cp OPT_PAGE
    jr z, @toFirst
    inc a
    cp b
    jr c, @move
@toPage:
    ld a, OPT_PAGE
    jr @move
@toLast:
    ld a, b
    dec a
    jr @move
@toFirst:
    xor a
@move:
    ld (OptRow), a
    cp OPT_PAGE
    jr z, +                          ; (the PAGE row is always there, and no option: its sum is another page's)
    call SelOption
    call OptSkip
    jr z, @step                      ; hidden, or only to read: on to the next row
+   xor a
    ld (OptBlink), a                 ; the cursor shows at once on the new row
    jp @loop
@value:
    ld a, c
    and $2C                          ; left, right, button 2: change the value
    jp z, @loop
    ld a, (OptRow)
    cp OPT_PAGE
    jr z, @turn
    call SelOption
    cp OPT_DEFAULTS
    jr nz, +
    bit 5, c                         ; SET DEFAULTS: button 2 asks
    jp z, @loop
    call AskDefaults
    jp @loop
+   cp OPT_ADDITEM
    jr nz, +
    bit 5, c                         ; ADD ITEM: button 2 opens the list
    jp z, @loop
    call AddItemMenu
    jp @loop
+   cp OPT_SONG
    jr c, @normal
    cp OPT_SOUND2
    jr nc, @normal                   ; (SOUND again: as on the TEXT page)
    bit 5, c
    jr nz, @play                     ; SOUND TEST: button 2 plays, Left / Right pick the number
    cp OPT_STOP
    jp z, @loop                      ; (nothing to turn on STOP)
    jr @normal
@play:                               ; A = SONG, EFFECT or STOP
    ld hl, SndTestSong
    ld b, $81                        ; songs $81-$94
    cp OPT_SONG
    jr z, +
    ld hl, SndTestEff
    ld b, $A0                        ; effects $A0-$D4
    cp OPT_EFFECT
    jr z, +
    ld a, $DA                        ; STOP: the driver's "stop all"
    jr @send
+   ld a, (hl)
    add a, b
@send:
    ld ($C004), a
    jp @loop
@normal:
    call OptionDesc                  ; IX = the option
    call GetValue                    ; A = value
    bit 2, c
    jr nz, @prev
    inc a                            ; right / button 2: the next value
    cp (ix+6)
    jr c, +
    xor a
    jr +
@prev:
    sub 1
    jr nc, +
    ld a, (ix+6)
    dec a
+   call SetValue
    call DrawValue
.IFDEF HAS_FONT
    call FontChanged
.ENDIF
    call AutoPlus
    jp @loop
@turn:                               ; on PAGE: left = the page before, else the next one
    ld a, (OptPage)
    bit 2, c
    jr nz, @before
    inc a
    cp N_RAWPAGE
    jr c, @skip
    xor a
    jr @skip
@before:
    or a
    jr nz, +
    ld a, N_RAWPAGE
+   dec a
@skip:
    cp PG_SOUNDTEST                  ; the sound test is on the start screen only: in game on past it
    jr nz, +
    ld b, a
    ld a, (TitleCtx)
    or a
    ld a, b
    jr nz, +
    bit 2, c
    jr nz, @back
    inc a
    jr +
@back:
    dec a
+   ld (OptPage), a
    ld de, OPT_VRAM                  ; title, rows and page number, one row per frame
    call DrawPage
    xor a
    ld (OptBlink), a
    jp @loop

@close:
    ld a, FRAME_L                    ; no cursor in the picture we put back
    call PutCursorTile
    ld hl, OptBuf                    ; put the background back, one row per frame
    ld de, OPT_VRAM
    ld bc, OPT_ROWS << 8 | (OPT_W * 2)
    call CopyToVramAnimated
    ld a, (OptPauseSave)
    ld (PauseMenu), a
    xor a
    ld (PauseReq), a
    ld a, FAR_SND_SAVE               ; SOUND is kept apart from the game's options
    jp Stub_Far

; SET DEFAULTS (its row, or PAUSE in the window): "SET DEFAULTS?" NO / YES (button 2 chooses, button 1 or
; PAUSE = no). YES puts every option back to the original game's value. Then the page again, the cursor
; where it was.
AskDefaults:
    ld a, (OptRow)
    ld (OptRowSave), a
    ld de, DEF_TOP
    ld b, OPT_ROWS - 2
-   push bc
    ld a, b
    ld hl, TxtAsk
    cp OPT_ROWS - 2 - 3              ; rows 4, 7, 9 of the window have text
    jr z, +
    ld hl, TxtNo
    cp OPT_ROWS - 2 - 6
    jr z, +
    ld hl, TxtYes
    cp OPT_ROWS - 2 - 8
    jr z, +
    ld hl, TxtBlank
+   push de
    push hl
    call BuildBlankRow
    pop de                           ; the row's 13 letters
    ld hl, RowBuf + DEF_COL * 2
    ld b, 13
    call PutText
    pop de
    call DrawRow
    pop bc
    djnz -
    xor a
    ld (OptRow), a                   ; 0 = NO
@loop:
    ld a, CURSOR
    call @cursor
    ld a, $08
    call WaitForVInt
    ld a, (PauseReq)
    or a
    jr nz, @no
    ld a, (Ctrl_1_pressed)
    bit 4, a
    jr nz, @no
    bit 5, a
    jr nz, @chosen
    and $03
    jr z, @loop
    ld a, $C0
    call @cursor
    ld a, (OptRow)
    xor 1
    ld (OptRow), a
    jr @loop
@cursor:                             ; tile A left of the choice in OptRow
    push af
    ld a, (OptRow)
    ld de, DEF_TOP + 6 * 64 + (DEF_COL + 4) * 2
    or a
    jr z, +
    ld de, DEF_TOP + 8 * 64 + (DEF_COL + 4) * 2
+   pop af
    ld b, FRAME_ATTR_L
    cp $C0                           ; the blank is a font tile, the cursor a frame one
    jr nz, +
    ld b, $10
+   di
    push af
    rst $08
    pop af
    out ($BE), a
    push af
    pop af
    ld a, b
    out ($BE), a
    ei
    ret
@chosen:
    ld a, (OptRow)
    or a
    call nz, SetDefaults
@no:
    xor a
    ld (PauseReq), a
    ld (OptBlink), a
    ld a, (OptRowSave)
    ld (OptRow), a
    ld de, OPT_VRAM
    call DrawPage
    ret

SetDefaults:                         ; every option = 0 = the original; GAME stays as it is
    ld hl, OptByte0
    ld a, (hl)
    and PLUS_BIT
    ld (hl), a
    inc hl
    xor a
    ld b, 5
-   ld (hl), a
    inc hl
    djnz -
    ld hl, SndByte
    res 0, (hl)                      ; SOUND = PSG
.IFDEF HAS_FONT
    call LettersChanged              ; (FONT 0: the game's letters again)
.ENDIF
    ret

; the whole window (DE = its VRAM address): the top frame with the page's title, the page's options
; with blank rows between them, the PAGE row, the bottom frame; one row per frame
DrawPage:
    ld a, (OptPage)
    add a, a
    ld c, a
    ld b, 0
    ld hl, PageTitle
    add hl, bc
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    call TopRows
    call PageCount
    ld b, a
    call SelPage                     ; A = the page's first option
    ld c, a
    add a, b
    ld (PageEnd), a
    ld a, c
    ld b, OPT_PAGE
@row:
    push bc
    push af
    push de                          ; DE = the next window row in VRAM
    ld hl, PageEnd
    cp (hl)
    jr nc, +
    call BuildOptionRow
    jr ++
+   call BuildBlankRow               ; (a shorter page)
++  pop de
    call DrawRow
    pop af
    pop bc
.IF OPT_SPACING == 2
    dec b
    jr z, @pageRow
    push bc                          ; a blank row between two options, as in the game's menus
    push af
    call BuildBlankRow
    call DrawRow
    pop af
    pop bc
    inc a
    jr @row
.ELSE
    inc a
    djnz @row
.ENDIF
@pageRow:
    ld a, (OptPage)
    inc a
    ld b, a                          ; B = the page's number: in game the SOUND TEST page is not counted
    ld a, (TitleCtx)
    or a
    jr nz, +
    ld a, b
    cp PG_SOUNDTEST + 2
    jr c, +
    dec b
+   call PageTotal
    ld c, a
    jp BottomRows

; A = the number of pages: the SOUND TEST page is there on the start screen only
PageTotal:
    ld a, (TitleCtx)
    add a, N_PAGE
    ret

; the rows below a page's entries: two blank rows, "<PAGE>" (our arrow tile, the left one mirrored), a
; blank row and the bottom frame with " B OF C " (DE = the VRAM row). Both 6 cells wide, centered.
BottomRows:
    push bc
    call LoadArrow
    call BuildBlankRow
    call DrawRow
    call BuildBlankRow
    call DrawRow
    call BuildBlankRow
    push de
    ld de, TxtPage
    ld hl, RowBuf + (PAGE_COL + 1) * 2
    ld b, 4
    call PutText
    ld hl, RowBuf + PAGE_COL * 2
    ld (hl), ARROW_TILE & $FF
    inc hl
    ld (hl), $11 | $02
    ld hl, RowBuf + (PAGE_COL + 5) * 2
    ld (hl), ARROW_TILE & $FF
    inc hl
    ld (hl), $11
    pop de
    call DrawRow
    call BuildBlankRow
    call DrawRow
    ld a, FRAME_BL
    ld b, FRAME_B
    ld c, FRAME_BR
    ld l, FRAME_ATTR_BOTTOM
    call BuildFrameRow
    pop bc
    push de
    ld hl, RowBuf + (PAGE_COL - 1) * 2
    ld a, $C0
    call PutChar
    ld a, b
    call PutNumber
    ld a, $C0
    call PutChar
    ld a, $D9                        ; O
    call PutChar
    ld a, $D0                        ; F
    call PutChar
    ld a, $C0
    call PutChar
    ld a, c
    call PutNumber
    ld a, $C0
    call PutChar
    pop de
    jp DrawRow

PutChar:                             ; tile A at HL, attribute $10
    ld (hl), a
    inc hl
    ld (hl), $10
    inc hl
    ret

PutNumber:                           ; A (0-99) at HL, one or two digits
    cp 10
    jr c, ++
    ld d, $C0                        ; "0" - 1
-   inc d
    sub 10
    jr nc, -
    add a, 10
    push af
    ld a, d
    add a, 0
    call PutChar
    pop af
++  add a, $C1                       ; "0"
    jp PutChar

; DE = the window's first row, HL = the title (length, text): the top frame and the blank row under it
TopRows:
    push hl
    ld a, FRAME_TL
    ld b, FRAME_H
    ld c, FRAME_TR
    ld l, FRAME_ATTR_TOP
    call BuildFrameRow
    pop hl
    push de
    ld b, (hl)
    inc hl
    ex de, hl
    ld hl, RowBuf + 2 * 2            ; after the corner and one piece of frame
    call PutText
    pop de
    call DrawRow
    call BuildBlankRow
    jp DrawRow

; A = the first option of the page shown (the start screen's first page: GAME, option 0)
SelPage:
    ld a, (OptPage)
    or a
    jr nz, PageEntry
    ld a, (TitleCtx)
    or a
    ld a, OPT_GAME
    ret nz
    xor a
PageEntry:                           ; A = PageStart[A]
    push hl
    push de
    ld e, a
    ld d, 0
    ld hl, PageStart
    add hl, de
    ld a, (hl)
    pop de
    pop hl
    ret

; A = the number of options on the page shown
PageCount:
    push bc
    call SelPage
    ld c, a
    ld a, (OptPage)
    inc a
    call PageEntry
    sub c
    pop bc
    ret

; the PAGE row's arrow, loaded here (bank 32); the item list's NEXT row loads it in bank 33
LoadArrow:
    ARROW_LOAD

; the start screen: another option than GAME makes the game PLUS (else it would not apply); the GAME row
; on the first page shows it at once
AutoPlus:
    ld a, (TitleCtx)
    or a
    ret z
    call SelOption
    or a                             ; (OPT_GAME)
    ret z
    cp OPT_SOUND                     ; (the sound is the console's, not a Plus feature)
    ret z
    cp OPT_SONG                      ; (nor is the sound test)
    jr c, +
    cp OPT_SOUND2 + 1
    ret c
+
    ld hl, OptByte0
    bit 0, (hl)
    ret nz
    set 0, (hl)
    ld a, (OptPage)
    or a
    ret nz
    ld a, (OptRow)
    push af
    xor a
    ld (OptRow), a
    call OptionDesc                  ; IX = GAME
    call GetValue
    call DrawValue
    pop af
    ld (OptRow), a
    ret

; A = the option under the cursor (not on the PAGE row)
SelOption:
    push bc
    call SelPage
    ld b, a
    ld a, (OptRow)
    add a, b
    pop bc
    ret

; A = the cursor's row on the page
SelRow:
    ld a, (OptRow)
    ret

; RowBuf = a frame row: A left corner, B middle, C right corner (tiles), L attribute
BuildFrameRow:
    ld ix, RowBuf
    ld (ix+0), a
    ld (ix+1), l
    ld a, b
    ld b, OPT_W - 2
-   ld (ix+2), a
    ld (ix+3), l
    inc ix
    inc ix
    djnz -
    ld (ix+2), c
    ld a, l
    or $02                           ; the right corner is the left one flipped
    ld (ix+3), a
    ret

; RowBuf = a row with only the frame
BuildBlankRow:
    ld hl, RowBuf
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    inc hl
    ld b, OPT_W - 2
-   ld (hl), $C0
    inc hl
    ld (hl), $10
    inc hl
    djnz -
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    ret

; RowBuf = option A's row: frame, label, value, frame
BuildOptionRow:
    push af
    call OptionDesc
    ld hl, RowBuf
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    inc hl
    ld e, (ix+0)
    ld d, (ix+1)
    ld a, OPT_W - 2
    sub (ix+7)
    ld b, a                          ; the name's room
    call PutText
    push hl
    call GetValue
    call ValueText                   ; DE = its text
    pop hl
    ld b, (ix+7)
    call PutText
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    pop af
    push af
    call OptHidden
    call z, BuildBlankRow            ; no small letters in this font, no FM driver: no row
    pop af
    ret

; Z = the cursor does not stop at option A: VERSION, or a row that is not there
OptSkip:
    cp OPT_VERSION
    ret z
; Z = option A is not there: LETTERS with a font that has no small letters, SOUND with no FM
OptHidden:
.IFDEF HAS_FONT
    cp OPT_LETTERS
    jp z, LettersOn
.ENDIF
    cp OPT_ADDITEM
    jr nz, +++
    ld a, (TitleCtx)                 ; no items to add before a game: hidden on the start screen
    xor 1
    ret
+++ cp OPT_SOUND
    jr z, +
    cp OPT_SOUND2
    jr nz, ++
+   ld a, (SndByte)
    and $80
    ret
++  or 1
    ret

PutText:                             ; B characters from DE to HL as tile, attribute $10
-   ld a, (de)
    ld (hl), a
    inc hl
    ld (hl), $10
    inc hl
    inc de
    djnz -
    ret

DrawRow:                             ; RowBuf to the next window row (DE), one frame
    ld hl, RowBuf
    ld bc, 1 << 8 | (OPT_W * 2)
    call CopyToVramAnimated          ; DE moves on to the row below
    ret

; IX = the descriptor of option A
OptionDesc:
    push de
    ld e, a
    ld d, 0
    ld ix, OptionTable
    add ix, de
    add ix, de                       ; x 10 = x 2 + x 8
    sla e
    sla e
    sla e
    add ix, de
    pop de
    ret

; A = the stored value of option IX
GetValue:
    push bc
    ld l, (ix+2)
    ld h, (ix+3)
    ld a, (hl)
    ld b, (ix+4)
    inc b
    jr +
-   rrca
+   djnz -
    and (ix+5)
.IFDEF HAS_FONT
    call FontValue
.ENDIF
    pop bc
    ret

.IFDEF HAS_FONT
; NZ = LETTERS is there: FONT is PRISTINE (1, or 3 with small letters)
LettersOn:
    ld a, (OptByte4)
    and $01
    ret

; A = option IX's stored value -> the one shown: FONT 3 is PRISTINE
FontValue:
    ld c, a
    ld a, (ix+0)
    cp <TxtFont
    jr nz, +
    ld a, (ix+1)
    cp >TxtFont
    jr nz, +
    ld a, c
    cp 3
    ret nz
    ld a, 1
    ret
+   ld a, c
    ret

; after a change on the screen: FONT and LETTERS load their letters at once and set the case of everything
; on screen. FONT: the LETTERS row (the one below) comes or goes first, so it is never seen with the other
; font
FontChanged:
    call SelOption
    cp OPT_LETTERS
    jr z, LettersChanged
    cp OPT_FONT
    ret nz
    ld a, OPT_LETTERS
    call BuildOptionRow              ; (blank with no small letters in this font)
    ld a, (OptRow)
    inc a
    call DrawRowAt

; load the letters of the setting and set the case of what is on screen: to small letters after their tiles
; are there, to capitals before those go (no scan of the screen when there never were small ones)
LettersChanged:
    ld a, (OptByte4)
    and $03
    cp 3
    jr z, ++
    ld a, (SmallSeen)
    or a
    jr z, +
    ld a, FAR_SCREEN
    call Stub_Far
+   ld a, (OptByte4)
    and $03
    jp ShowFont
++  ld (SmallSeen), a                ; (A = 3: not 0)
    call ShowFont
    ld a, FAR_SCREEN
    jp Stub_Far
.ENDIF

; store A as the value of option IX
SetValue:
    push bc
    push af
    ld b, (ix+4)
    ld c, (ix+5)                     ; C = mask << shift
    inc b
    jr +
-   rlca
    sla c
+   djnz -
    ld b, a                          ; B = value << shift
    ld l, (ix+2)
    ld h, (ix+3)
    ld a, c
    cpl
    and (hl)
    or b
    ld (hl), a
    pop af
    pop bc
    ret

; DE = the text ((ix+7) characters) of value A of option IX
ValueText:
    push hl
    push bc
    ld c, a
    ld a, (ix+9)
    or a
    ld a, c
    jr nz, +
    inc a                            ; no text list (SOUND TEST): the number A + 1, "    NN", in ListIdx
    ld b, 0
-   cp 10
    jr c, ++
    sub 10
    inc b
    jr -
++  ld c, a
    ld hl, ListIdx
    ld a, $C0
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld a, b
    add a, $C1                       ; (two digits always: 01)
    ld (hl), a
    inc hl
    ld a, c
    add a, $C1
    ld (hl), a
    ld de, ListIdx
    pop bc
    pop hl
    ret
+   ld e, (ix+7)
    ld d, 0
    ld hl, 0
    or a
    jr z, +
    ld b, a
-   add hl, de
    djnz -
+   ld e, (ix+8)
    ld d, (ix+9)
    add hl, de
    ex de, hl
    pop bc
    pop hl
    ret

; write the value of the cursor's option (A = value, IX = option) into the window at once
DrawValue:                           ; the cursor's row again (IX = its option), through the window copy
    push ix
    call SelOption
    call BuildOptionRow
    ld a, (OptRow)
    call DrawRowAt
    pop ix
    xor a
    ld (OptBlink), a                 ; the cursor shows at once
    ret

DrawRowAt:                           ; RowBuf to the page's row A
    ld de, OPT_VRAM + 2 * 64
    or a
    jr z, +
-   ld hl, OPT_SPACING * 64
    add hl, de
    ex de, hl
    dec a
    jr nz, -
+   jp DrawRow

; HL = VRAM write address of row A of the page (left frame column)
RowAddress:
.IF OPT_SPACING == 2
    add a, a
    cp OPT_PAGE * 2
    jr nz, +
    inc a                            ; the PAGE row: a blank row more above it
.ENDIF
+   add a, 2                         ; below the top frame and its blank row
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                       ; x 64
    ld de, OPT_VRAM
    add hl, de
    ret

; the cursor blinks as the game's (LABEL_2E62: 8 frames on, 8 frames off)
DrawCursor:
    ld a, (OptBlink)
    dec a
    and $0F
    ld (OptBlink), a
    bit 3, a
    ld a, CURSOR
    jr nz, PutCursorTile
    ld a, FRAME_L

PutCursorTile:                       ; tile A at the left frame of the cursor's row
    push af
    call SelRow
    call RowAddress
    ex de, hl
    pop hl                           ; H = tile
    di
    rst $08
    ld a, h
    out ($BE), a
    ei
    ret
.ENDS

