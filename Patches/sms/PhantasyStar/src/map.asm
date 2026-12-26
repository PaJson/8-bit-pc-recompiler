; Phantasy Star Plus: MAP: its RAM, the records, the hooks' far parts, the MAP screen, the dungeon pages, the
;   loading screen, ZOOM steps.
; Included by ../phantasy_star_plus.asm, in its order (the parts are one source).

; =================================================================================================
; MAP: the dungeon map of the Pause menu (bank 34; data from your ROM in build/moved.inc: MapLayouts,
; MapObjects, MapNameTab, MapTiles, MapPalette)
;
; Explored cells are bits in the second 16 KB page of the cartridge RAM ($FFFC bit 2), which the game's own
; 8 KB never touches: a record of 32 bytes a floor (61 floors) + 8 bytes of floors seen, for the game being
; played (record 0) and for each save slot (1-5). SAVE copies record 0 to the slot's record with a sum of the
; saved block; a load takes it back when that sum matches (else, and on New Game, record 0 starts empty). A
; cartridge with 8 KB shows the same chip in both pages: then nothing is written and MAP says so.
; Seen = the cells the dungeon view shows at rest (LABEL_6C46) and the 3 x 3 around the party (as the PC
; build's map, ps_automap.c), and after a passage (stairs, a door, a dungeon's way in) the 3 x 3 around it.
; =================================================================================================
.DEFINE MAP_REC0    $8800            ; record n at MAP_REC0 + n * $800 (second page)
.DEFINE REC_FLOORS  $7A0             ; + the floors seen (8 bytes)
.DEFINE REC_LEN     $7A8             ; cells and floors: what is copied
.DEFINE MAP_MARK    $4D              ; + REC_LEN: "M" and the saved block's sum (slots 1-5)
.DEFINE MAP_TILE0   $100             ; our tiles go to $100- (what they cover is kept in MapTileBak)
.DEFINE MAP_ATTR    $09              ; tile $100 + n, the sprite palette (no sprite is shown meanwhile)
.DEFINE MAP_TOP     4                ; the map's first screen row
.DEFINE MAP_LEFT    2                ; and column
.DEFINE MAP_KEYS    10               ; the key's entries (MapKey; the opened chest is left out: no room)
.DEFINE MAP_SAVE    $9800            ; the screen while MAP is shown: the wide windows' room in the cartridge
                                     ; RAM (24 rows of 64 bytes, to $9DFF; none of those windows is open)
; work RAM while MAP is shown: the STATS screen's buffer (StatsBuf, $D8A4-$DD23)
.DEFINE MapTileBak  $D8A4            ; MAP_TILES x 32 bytes (704: $D8A4-$DB63)
.DEFINE MapSeen     $DB70            ; the floor's 32 bytes of seen cells (a planet's quarters)
.DEFINE MapFloors   $DB90            ; the floors seen (8 bytes)
.DEFINE MapF        $DB98            ; the floor shown
.DEFINE MapBlink    $DB99
.DEFINE MapSc0      $DB9A            ; the two scroll registers, as they were
.DEFINE MapSc4      $DB9B
.DEFINE MapHere     $DB9C            ; 1 = the party is on the floor / planet shown
.DEFINE MapPos      $DB9D            ; its cell
.DEFINE MapShown    $DB9E            ; 1 = the party's mark is on screen (it blinks)
.DEFINE MapScr      $DB9F            ; the screen row being built
.DEFINE MapRow      $DBA0            ; one screen row being built (64 bytes, $DBA0-$DBDF)
.DEFINE MapPage     $DBE0            ; the page shown: 0-2 the planets, 3 + floor
.DEFINE MapPlanets  $DBE1            ; the planets that can be shown (bits)
.DEFINE MapPlanetOk $DBE2            ; 1 = opened on a planet or in a town: planet pages (the game's picture
                                     ; can be loaded again afterwards)
.DEFINE MapDrawn    $DBE3            ; 1 = a planet page has used tiles $000-$0BF
.DEFINE MapSprY     $DBE4            ; the party's mark (a sprite): its y
.DEFINE MapSat      $DBE5            ; $C900, $C901, $C980, $C981 as they were (4 bytes)
.DEFINE PlY         $DBE9            ; bank 35: the picture's row, the quarter row and its countdown, the
.DEFINE PlQ         $DBEA            ; next tile's VRAM address, the quarter row's seen bits (shifted out a
.DEFINE PlQn        $DBEB            ; tile at a time), the rows left of the screen row, the next screen row
.DEFINE PlAddr      $DBEC            ; (2 bytes)
.DEFINE PlMask      $DBEE            ; (2 bytes)
.DEFINE PlSc        $DBF0
.DEFINE PlSy        $DBF1
.DEFINE MapLay      $DC00            ; the floor shown, from the ROM's layouts (128 bytes, $DC00-$DC7F)
.DEFINE PREC0       $B800            ; the planets: record n at PREC0 + $80 n (second page): 3 x 32 bytes of
.DEFINE PREC_LEN    $61              ; quarter screens (bit x & 7 of byte y * 2 + x / 8) and a byte of planets
.DEFINE PLAN_SEEN   $60              ; seen (bits)
.DEFINE PIC_ROW     6                ; the planet's picture: screen rows 6-17, columns 8-23
.DEFINE PIC_COL     8
.DEFINE TOWN_PAGE0  128              ; pages 3 + part (MAP_PARTS: a floor's name), 128-: the towns (area = page -
                                     ; TOWN_AREA); ps_map_inc.py TOWN_PAGE0 is the same
.DEFINE MapK        $DC8C            ; the part of the floor shown (its name index; a page: PartFloor / PartK)
.DEFINE MapParty    $DC8D            ; the party's page in a dungeon ($FF: none)
.DEFINE PartTmpK    $DBF2            ; PartShown: the part's name index
.DEFINE WALL_PART   15               ; a wall's name index in MapNameTab's nibbles
.DEFINE GrpFirst    $DCB2            ; GroupSet: a group's first place in MapOrder, how many, its way in's place
.DEFINE GrpCount    $DCB3            ; (a dungeon's floor; from the first)
.DEFINE GrpEntry    $DCB4
.DEFINE GrpDist     $DCB5            ; GroupLand: the distance from the way in; MapUpDown: the place in the group
.DEFINE TOWN_AREA   TOWN_PAGE0 - 3
; the pictures at half size (a town's page; ViewSetup also for the full view): the rest of the STATS buffer
.DEFINE ViewA       $DC80            ; the area shown (ViewArea: 0-2 the planets, 3- the towns)
.DEFINE ViewLook    $DC81            ; 1 = a floor's ZOOM: the arrows move the picture
.DEFINE ViewOX      $DC82            ; the metatile at screen column 0 (signed)
.DEFINE ViewOY      $DC83            ; the metatile row at screen row 0 (rows 1-22 show the picture)
.DEFINE ViewW       $DC84            ; the area's size in metatiles
.DEFINE ViewH       $DC85
.DEFINE ViewWrap    $DC86            ; 1 = a planet (128 x 96, round)
.DEFINE ViewTs      $DC87            ; its tile set
.DEFINE ViewSx      $DC88            ; its first screen column and row on the tile set's map
.DEFINE ViewSy      $DC89
.DEFINE ViewPX      $DC8A            ; the party's metatile in the area ($FF: not in it)
.DEFINE ViewPY      $DC8B
.DEFINE ViewS       $DC8E            ; the screen row being drawn
.DEFINE MapSprMode  $DC8F            ; 1 = the party's mark is a sprite (a planet or a town)
.DEFINE ViewBuf     $DC90            ; a row's metatiles (32 bytes, $DC90-$DCAF)
.DEFINE MapDunDrawn $DCB0            ; 1 = a floor's ZOOM has used tiles $000- in a dungeon (FAR_VIEW_RELOAD)
.DEFINE VSpr        $DCB1            ; the tile set's color (0-15) that the sprite palette's first is
.DEFINE OutPal      $DCC2            ; the tile set's 16 colors (the background palette meanwhile)
.DEFINE VIntOn      $DCD3            ; ViewBuild: 1 = the interrupts were on (VbSlot1)
; a ZOOM step is drawn into the name table not shown (the second one at VRAM $2800, tiles $140-$16F, kept in the
; cartridge RAM's second page meanwhile: NT2_PARK, NT2_PARK2) and shown from the next frame interrupt on (NtApply)
.DEFINE NtDraw      $DCD4            ; the name table not shown (VDP address high byte): $68 ($2800) or $78 ($3800)
.DEFINE NtPend      $DCD5            ; 1 = NtDraw holds a finished picture: show it after the next frame interrupt
.DEFINE NtRows      $DCD6            ; 1 = the second table has rows 0 and 23 (the name, the help line)
.DEFINE NtSaved     $DCD7            ; 1 = VRAM $2800-$2DFF is kept in NT2_PARK / NT2_PARK2 (NtRestore at the end)
.DEFINE TbParked    $DCD8            ; 1 = MapTileBak is in TILEBAK_PARK (MAP's whole time, with 32 KB)
.DEFINE NtOut       $DCD9            ; the name table rows go to (VDP address high byte; $78 but in a ZOOM step)
.DEFINE VcC0        $DCDA            ; ViewCells: the first screen column and how many
.DEFINE VcN         $DCDB
.DEFINE ViewRep     $DCDC            ; ZOOM: the frames an arrow must still be held before it moves on by itself
.DEFINE VIEW_REPEAT 12
.DEFINE MapAnim     $DCDD            ; $C2D6 as it was: the picture's animation (LABEL_63A5) is off while MAP is shown
.DEFINE SceneAnim   $C2D6            ; not 0: the frame interrupt animates the picture behind the menu (the sea, ...)
.DEFINE NT2         $68              ; the second name table at VRAM $2800 (register 2 = $FB; $3800: $FF)
.DEFINE NT2_PARK    $BB00            ; (second page, after the planets' records: rows 0-19, 1280 bytes)
.DEFINE NT2_PARK2   $8300            ; (second page, after TILEBAK_PARK: rows 20-23)
; the full view (button 2 on a planet's or a town's page): the game's own tiles and metatiles at full size, moved
; with the scroll registers; the frame and the help line are drawn over the edge when it stands still. The area's
; tile set goes to $000- (the font, the frame rows 24-27 and the mark's tile are kept in the cartridge RAM
; meanwhile: NtRestore has freed NT2_PARK / NT2_PARK2 first); the letters, the frame pieces and black go to tiles
; its map never uses (FvAreaTab, made by the build); the game's 2 x 2 screens around the camera are at
; $CC00-$CFFF (LABEL_723D), as when walking.
.DEFINE FvOn        $DCDE            ; 1 = the full view is shown
.DEFINE FvCX        $DCDF            ; (2) the camera: the map's pixel at the screen's top left (0-2047)
.DEFINE FvCY        $DCE1            ; (2) (0-1535)
.DEFINE FvVs        $DCE3            ; the vertical scroll register (0-223; the name table's 28 rows)
.DEFINE FvDX        $DCE4            ; a step under way: -1 / 0 / 1 each way
.DEFINE FvDY        $DCE5
.DEFINE FvSpd       $DCE6            ; its pixels a frame
.DEFINE FvSteps     $DCE7            ; the steps since an arrow was pressed
.DEFINE FvIdle      $DCE8            ; the frames without an arrow
.DEFINE FvFrame     $DCE9            ; 1 = the frame is drawn (column 0 not hidden)
.DEFINE FvSx        $DCEA            ; the screens at $CC00: the camera's screen ($FF: none yet)
.DEFINE FvSy        $DCEB
.DEFINE FvPendC     $DCEC            ; 1 = a column waits for the vertical blank: its name table column, its
.DEFINE FvColNt     $DCED            ; first row (FvColBuf: 25 cells)
.DEFINE FvColR0     $DCEE
.DEFINE FvPendR     $DCEF            ; 1 = a row waits: its name table row, its first column (FvRowBuf: 32 cells)
.DEFINE FvRowNt     $DCF0
.DEFINE FvRowC0     $DCF1
.DEFINE FvSave      $DCF2            ; $C260-$C262, $C302, $C306 as they were (5 bytes)
.DEFINE FvMask      $DCF7            ; register 0 for the next vertical blank ($FF: none)
.DEFINE FvMtBank    $DCF8            ; the metatiles' bank (at $4000 + 8 n in slot 1)
.DEFINE FvT         $DCF9            ; (2 bytes) scratch: the side's tile / a column's seen byte and bit
.DEFINE NtMirror    $DCFB            ; 1 = a page is drawn behind the loading screen: rows 0 / 23 also to $2800
.DEFINE FvDst       $DCFD            ; (2) where the next cell goes
.DEFINE FvPc        $DCFF            ; FvPutRow / FvPutCol: the name table column, row
.DEFINE FvPr        $DD00
.DEFINE FvWant      $DD01            ; 1 = draw the frame (bank 35 asks, bank 34 has the text routines)
.DEFINE FvOldC      $DD02            ; FvMove: the tile column and row before the move
.DEFINE FvOldR      $DD03
.DEFINE FvQ         $DD04            ; FvRowMake / FvColMake: the quarter's byte in a metatile, the metatile's row
.DEFINE FvIr        $DD05            ; (x 16) / column in its screen, the screens' page ($CC-$CF)
.DEFINE FvHb        $DD06
.DEFINE MapVMode    $DD07            ; MAP's frame wait: $08 (the game's menus: scroll, sprites, pad), the full
                                     ; view $02 (sound only: it does the rest itself, the blank is its)
.DEFINE FvRowTop    $DD08            ; 1 = the row waiting is the screen's top one (written before the column)
.DEFINE FvAreaP     $DD09            ; (2) the area's FV_N free tiles (FvAreaTab)
.DEFINE FvMarkT     $DD0B            ; (2) the first of the 4 tiles the mark is copied to ($100-; the sprites' tile
                                     ; = - $100)
.DEFINE FvBlack     $DD0D            ; the black tile (the last of the FV_N)
.DEFINE FvTSet      $DD0E            ; FvTiles: the set (0 the planets', 1 the towns'), the first tile, how many
.DEFINE FvTFirst    $DD0F            ; (2)
.DEFINE FvTN        $DD11            ; (2)
.DEFINE FvTown      $DD13            ; 1 = a town (bounds, no seen quarters), 0 = a planet (round)
.DEFINE FvAreaX0    $DD14            ; a town's first tile column, its width in tiles, first tile row, height
.DEFINE FvAreaW2    $DD15
.DEFINE FvAreaY0    $DD16
.DEFINE FvAreaH2    $DD17
.DEFINE FvMinX      $DD18            ; (2 each) a town: the camera's first and last x, y
.DEFINE FvMaxX      $DD1A
.DEFINE FvMinY      $DD1C
.DEFINE FvMaxY      $DD1E
.DEFINE FvPal       $DD20            ; (2) the tile set's 17 colors
.DEFINE FvSeenP     $DD22            ; (2) FvRowMake: the quarter row's bytes in MapSeen ($DD23: StatsBuf's end)
.DEFINE FV_N        33               ; the tiles copied to each area's free ones (FvCodes)
.DEFINE FV_PARK_D   $A000            ; (the first page, 128 bytes: the room the planets' 4 x 4s had) the mark's 4
                                     ; tiles ($9E20-$9E5F after STAT_LAST's 30 bytes: free)
.DEFINE FV_PARK_E   $9E60            ; (the first page) tiles $0BC-$0BF (128 bytes, to $9EDF)
.DEFINE FV_PARK_F   $BF00            ; tiles $195-$19C (256 bytes: past the towns' set, the planets' go on)
.DEFINE FvPg        $DCFC            ; FvPark / FvUnpark: the cartridge RAM's page ($08 the first, $0C the second)
.DEFINE FAR_FV_PREP    93            ; bank 35: the area's free tiles, bounds, tile set, camera (FvEnter)
.DEFINE FAR_FV_GLYPHS  94            ; ... the letters, frame pieces, black to its free tiles
.DEFINE FAR_FV_TICK    90            ; bank 35: a frame of the full view
.DEFINE FAR_FV_FILL    91            ; ... the whole screen from the camera
.DEFINE FAR_FV_FRAME   92            ; ... the frame rows / sides FvFrameOn made, to the screen
.DEFINE FvColBuf    $D8A4            ; (VCache's room, unused on a planet page; 50 bytes)
.DEFINE FvRowBuf    $D8E0            ; (64 bytes; VB_STR / VB_TILE share the room, but only while the tiles load)
.DEFINE FvGlyph     $D940            ; (32 bytes) a tile on its way
.DEFINE FV_PARK_A   $8300            ; the font (tiles $0C0-$0FF): 1280 bytes here ...
.DEFINE FV_PARK_B   $BB00            ; ... 768 here
.DEFINE FV_PARK_C   $BE00            ; the name table's rows 24-27 (the frames' tiles $1F0-$1F7)
.DEFINE FV_IDLE     8                ; frames standing still before the frame is drawn
.DEFINE FV_REG0     $06              ; register 0 as the game has it; + $20 hides column 0 (while moving)
.DEFINE FAR_FV_TILES   88            ; bank 35: the planet's tiles $000-$0FF from the ROM
.DEFINE FAR_FV_SCREENS 89            ; bank 34: LABEL_723D (the 2 x 2 screens around $C302 / $C306)
; the cells of rows 1-22 as shown on a town's page (32 x 22: a tile $000-$0BF, or VC_BLACK), in MapTileBak's
; room (parked)
.DEFINE VCache      $D8A4            ; ($D8A4-$DB63)
.DEFINE VC_BLACK    $FF
; ViewBuild (bank 35): the area's banks; mapped in slot 1 with the interrupts off
.DEFINE VSlots      $DB64            ; the tiles made so far
.DEFINE VNoTiles    $DB65            ; 1 = only the metatiles' main colors (a planet's picture), no tiles
.DEFINE VScrBank    $DB66            ; the screens' bank and their table (slot 1)
.DEFINE VScrTab     $DB67            ; (2 bytes)
.DEFINE VMtBank     $DB69            ; the metatiles' bank (at $4000 in slot 1)
.DEFINE VM          $DB6A            ; the metatile / the ROM tiles' bank (first part)
.DEFINE VT          $DB6B            ; (2 bytes) the ROM tile (first part)
.DEFINE VTmax       $DB6D            ; (2 bytes) the last ROM tile to make
.DEFINE VCnt        $DB6F
; MtRow (bank 34): MrN metatiles of the map's row MrY from column MrX (round at 128) -> (MrDst)
.DEFINE MrY         $DBF3
.DEFINE MrX         $DBF4
.DEFINE MrN         $DBF5
.DEFINE MrDst       $DBF6            ; (2 bytes)
.DEFINE MrSkip      $DBF8            ; the cells before the first one wanted on the screen
.DEFINE MrTake      $DBF9            ; the cells taken from it
.DEFINE MrSy        $DBFA            ; the screen's row
.DEFINE VBlk        $DBFB            ; a 2 x 2 block (4 bytes, $DBFB-$DBFE)
.DEFINE VMain       $DBFF            ; the ROM tile's main index
; while MAP is shown (with 32 KB), MapTileBak is parked in the cartridge RAM (second page, TILEBAK_PARK): its
; room ($D8A4-$DB63) is ViewBuild's and PlanetTiles' buffers, and then VCache
.DEFINE TILEBAK_PARK $8008           ; (second page: free before the records at $8800)
.DEFINE VB_USED     $D8A4            ; the metatiles on the area's screens (bits, 32 bytes)
.DEFINE VB_REF      $D8C4            ; first part: the ROM tiles they use, then those not made yet (bits, 64 bytes)
.DEFINE VB_STR      $D904            ; ... the four bit planes' streams, 5 bytes each: address (slot 1), count,
                                     ; value, literal
.DEFINE VB_TILE     $D918            ; ... a ROM tile (32 bytes, 4 planes a row)
.DEFINE VB_PIX      $D938            ; first part: 8 x 8 palette indices (64 bytes)
.DEFINE VB_QN       $D940            ; second part: the four quarters as shown (Straight; 32 bytes; bit 3 of the
                                     ; address: a right quarter)
.DEFINE VB_HIST     $D978            ; 16 counts
.DEFINE VB_REC      $D988            ; ... the ROM tile's 4 x 4 (8 bytes: a row, plane 0 + 16 x plane 1, plane 2 +
                                     ; 16 x plane 3) and its two most common indices and counts (3, as VS_OWST)
.DEFINE VB_DONE     $D994            ; ... the ROM tiles made before (bits, 64 bytes; from VS_DONE)
.DEFINE VB_QUAD     $D994            ; second part: the metatile's four ROM tiles (12 bytes each, as VB_REC)
.DEFINE VB_OUT      $D9C4            ; ... the tile made (32 bytes)
.DEFINE VB_DESC     $D9E4            ; ... the metatile: 4 x (tile, flags) (8 bytes)
.DEFINE VB_TAB      $DA00            ; ... a tile's sum -> tile + 1 (0: none; open addressing), or (VNoTiles)
                                     ; metatile -> its main color (VB_MAINS, kept for PlanetTiles) (256 bytes)
.DEFINE VB_MAINS    VB_TAB
.DEFINE VB_FLAGS    VB_TAB           ; VbUsed meanwhile: a byte a metatile (not 0: on the area's screens)
.DEFINE VB_TH       VB_TAB           ; first part: a ROM tile's 16 counts (PixHist, TopTwo)
.DEFINE VB_PAD      $D8A4            ; PlanetTiles: the row's last two main colors (round at 128) ...
.DEFINE VB_IDS      $D8A6            ; ... the row's metatiles, then their main colors (128 bytes), then its first
                                     ; two again ($D926-$D927)
.DEFINE VB_PAIRK    $D928            ; ... the pairs of main colors (left x 16 + this) smoothed already (bits)
.DEFINE VB_PAIRV    $D948            ; ... their colors (nibbles, 128 bytes)
.DEFINE VB_RS       $D9C8            ; ... the 8 screens of the screen row: where their runs are (5 bytes each:
                                     ; address (slot 1), left of the run, its value, 1 = a literal; to $D9EF)
.DEFINE VB_SDESC    $DB00            ; ... a metatile again (MtSums): its quarters (8 bytes), their two indices'
.DEFINE VB_SST      $DB08            ; counts (4 x 3 bytes), the sums (3 words) and the nearest color's search
.DEFINE VB_SSUM     $DB18            ; (VB_SSUM: 16 bytes)
; the cartridge RAM's first page above the save slots and window buffers (MAP needs 32 KB: MapReady): each ROM
; tile made once (kept: VS_DONE), in palette indices, so every area of its set uses it: a town's 4 x 4, a planet's
; two main colors ($A000-$ACE7 held the planets' 4 x 4s for the half-size planet ZOOM, gone: FV_PARK_D is there)
.DEFINE VS_OWST     $ACE8            ; the planets' ROM tiles 0-412: two most common indices (+ 16 x the second) and counts (3 bytes)
.DEFINE VS_TW       $B1BF            ; the towns' ROM tiles 0-404: 4 x 4 indices (as VB_REC, 8 bytes each)
.DEFINE VS_DONE     $BE67            ; the ROM tiles made (bits): the planets' (52 bytes), the towns' (+ 52)
.DEFINE OW_TILES_N  413
.DEFINE TW_TILES_N  405
.DEFINE VS_KEY      $BEF0            ; "VW", VS_VERSION: the made tiles are of this code
.DEFINE VS_MAP      $BF00            ; metatile -> its tile ($000-$0BF): the area shown
.DEFINE VS_VERSION  2
.DEFINE ZOOM_ROWS   11              ; a floor's ZOOM: 11 of its 16 rows (2 x 2 tiles a cell), 16 columns
.DEFINE MK_X  0                      ; Map_Mark's frame on the stack (IX)
.DEFINE MK_Y  1
.DEFINE MK_DX 2
.DEFINE MK_DY 3
.DEFINE MK_LX 4
.DEFINE MK_LY 5
.DEFINE MK_N  6

; the map tile of a cell's value 0-15, from tile T on (value 8: CellTile looks further; also MINI MAP's, in bank 36)
.MACRO CELL_TYPES ARGS T
    .DB T + MT_FLOOR, T + MT_WALL, T + MT_UP, T + MT_DOWN, T + MT_DOOR, T + MT_LOCKED, T + MT_MAGIC, T + MT_SECRET
    .DB T + MT_PIT, T + MT_WALL, T + MT_XUP, T + MT_XDOWN, T + MT_XDOOR, T + MT_XDOOR, T + MT_XDOOR, T + MT_SECRET
.ENDM

.BANK 34 SLOT 2
.SECTION "map_code" FREE
MapDispatch:                         ; A = FAR_MAP_FIRST and up (Dispatch34)
    cp FAR_MT_ROW
    jp z, MtRow
    cp FAR_MINI_SEEN
    jp z, Mini_Seen
    cp FAR_MINI_CELL
    jr nz, +
    ld a, e
    jp CellTile
+
    cp FAR_FV_SCREENS
    jp z, $723D                      ; LABEL_723D (it maps its own bank; it returns into Stub_Far)
    cp FAR_PLANET_FIRST
    jp nc, Call35
    cp FAR_MAP_RELOAD
    jp z, $3D47                      ; LABEL_3D47 (it maps its own banks; it returns into Stub_Far)
    cp FAR_MAP_WALK
    jp z, Map_Walk
    cp FAR_MENU_ENTER
    jp z, Far_MenuEnter
    cp FAR_MAP_MARK
    jp z, Map_Mark
    cp FAR_MAP_SAVE
    jp z, Map_Save
    cp FAR_MAP_LOAD
    jp z, Map_Load
    jp Map_New

MapHeader:   .DB $50, $53, $50, $4C, $55, $53, $4D, $32   ; "PSPLUSM2" at the second page's start
MapDX:       .DB 0, 1, 0, $FF        ; a step north, east, south, west (Dungeon_direction)
MapDY:       .DB $FF, 0, 1, 0
CellTiles:   CELL_TYPES 0

; carry = the records can be used: the second page is not the first one seen again (a chip of 8 KB); a new
; one is set up first. Changes everything but IX, IY.
MapReady:
    ld hl, $8000                     ; the game's signature ("PHANTASY STAR ...") in the first page
    ld e, 8
-   ld c, $08
    call SramRd
    ld d, b
    ld c, $0C
    call SramRd
    ld a, b
    cp d
    jr nz, @own
    inc hl
    dec e
    jr nz, -
    or a
    ret
@own:
    ld hl, $8000
    ld de, MapHeader
    ld c, $0C
-   call SramRd
    ld a, (de)
    cp b
    jr nz, @new
    inc hl
    inc de
    ld a, l
    cp 8
    jr c, -
    scf
    ret
@new:                                ; first use: every record empty, then the header
    ld de, MAP_REC0
    ld bc, 6 * $800 + 6 * $80        ; the floors' records and the planets' (to $BAFF)
    call ZeroSram
    ld hl, -8
    add hl, sp
    ld sp, hl
    ex de, hl
    ld hl, MapHeader
    ld bc, 8
    ldir
    ld hl, 0
    add hl, sp
    ld de, $8000
    ld bc, 8
    call SramCopy1
    ld hl, 8
    add hl, sp
    ld sp, hl
    scf
    ret

ZeroSram:                            ; BC (2 or more) bytes of the second page from DE = 0
    push bc
    push de
    ld hl, 0
    push hl
    add hl, sp                       ; HL = a zero on the stack
    ld bc, 1
    call SramCopy1
    pop hl
    pop hl
    pop bc
    dec bc
    ld d, h
    ld e, l
    inc de
    jp SramCopy1

RecAddr:                             ; A = record 0-5 -> HL
    add a, a
    add a, a
    add a, a
    add a, MAP_REC0 >> 8
    ld h, a
    ld l, 0
    ret

FloorBase:                           ; A = floor -> HL = its 32 bytes in record 0
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, MAP_REC0
    add hl, de
    ret

BitAddr:                             ; HL = bits, A = a bit's number -> HL = its byte, B = its mask; keeps C, DE
    push af
    rrca
    rrca
    rrca
    and $1F
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    pop af
    and 7
    ld b, 1
    ret z
-   sla b
    dec a
    jr nz, -
    ret

BlockSum:                            ; DE = the sum of the save block's bytes ($C300-$C6FF)
    ld hl, $C300
    ld de, 0
    ld bc, $0400
-   ld a, e
    add a, (hl)
    ld e, a
    jr nc, +
    inc d
+   inc hl
    dec bc
    ld a, b
    or c
    jr nz, -
    ret

; --- the game was saved into slot ($C2C5): its record = record 0, with the block's sum ---------------
Map_Save:
    call MapReady
    ret nc
    ld a, ($C2C5)                    ; the planets' record
    call PRecAddr
    ex de, hl
    ld hl, PREC0
    ld bc, PREC_LEN
    call SramCopy1
    ld a, ($C2C5)
    call RecAddr
    ex de, hl
    ld hl, MAP_REC0
    ld bc, REC_LEN
    call SramCopy1                   ; DE: on to the record's mark
    push de
    call BlockSum
    ld hl, -4
    add hl, sp
    ld sp, hl
    ld (hl), MAP_MARK
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
    ld hl, 4
    add hl, sp
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld hl, 0
    add hl, sp
    ld bc, 3
    call SramCopy1
    ld hl, 6
    add hl, sp
    ld sp, hl
    ret

; --- a slot ($C2C5) was loaded: its record back if it was saved with this very block -----------------
Map_Load:
    call BlockSum
    push de
    xor a
    ld (MapLast), a
    ld (MapWalkKey), a
    call MapReady
    pop de
    ret nc
    ld a, ($C2C5)
    call RecAddr
    push hl
    ld bc, REC_LEN
    add hl, bc
    ld c, $0C
    call SramRd
    ld a, b
    cp MAP_MARK
    jr nz, @none
    inc hl
    call SramRd
    ld a, b
    cp e
    jr nz, @none
    inc hl
    call SramRd
    ld a, b
    cp d
    jr nz, @none
    pop hl
    ld de, MAP_REC0
    ld bc, REC_LEN
    call SramCopy1
    ld a, ($C2C5)
    call PRecAddr
    ld de, PREC0
    ld bc, PREC_LEN
    jp SramCopy1
@none:
    pop hl
MapClear:
    ld de, MAP_REC0
    ld bc, REC_LEN
    call ZeroSram
    ld de, PREC0
    ld bc, PREC_LEN
    jp ZeroSram

PRecAddr:                            ; A = record 0-5 -> HL = its planets (PREC0 + $80 A)
    ld h, a
    xor a
    srl h
    rra
    ld l, a
    ld a, h
    add a, PREC0 >> 8
    ld h, a
    ret

Map_New:
    xor a
    ld (MapWalkKey), a
    call MapReady
    ret nc
    jr MapClear

; --- a map frame (GameMode_Map): on a planet, the quarter screens the view covers have been seen --------
; A quarter = 8 x 6 metatiles = 128 x 96 pixels; the view (256 x 192 from the camera) covers 2 or 3 of them
; each way. Written only when the camera's quarter changes.
.DEFINE WK_QX 0
.DEFINE WK_QY 1
.DEFINE WK_NX 2
.DEFINE WK_NY 3
.DEFINE WK_P  4
Map_Walk:
    ld a, ($C309)                    ; a planet (map 0-3) with its own tiles loaded
    cp 4
    ret nc
    ld a, ($C308)
    cp 4
    ret nc
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld c, (hl)                       ; C = the planet
    ld a, ($C301)                    ; camera x / 128
    rlca
    and 1
    ld b, a
    ld a, ($C302)
    add a, a
    or b
    and $0F
    ld d, a                          ; D = its quarter x
    ld a, ($C305)                    ; camera y / 96 ($C306 screens of 192 lines)
    cp 96
    ld a, ($C306)
    rla                              ; x 2, + 1 when the line was 96 or more (no carry)
    xor 1                            ; (cp 96 left the carry set below 96: undo that)
    and $0F
    ld e, a                          ; E = its quarter y
    ld a, c
    rlca
    rlca
    rlca
    rlca
    or d
    inc a
    ld hl, MapWalkKey
    cp (hl)
    jr nz, +
    ld a, (MapWalkY)
    cp e
    ret z
+   ld (hl), a
    ld a, e
    ld (MapWalkY), a
    push ix
    ld hl, -6
    add hl, sp
    ld sp, hl
    push hl
    pop ix
    ld (ix+WK_QX), d
    ld (ix+WK_QY), e
    ld (ix+WK_P), c
    ld b, 2                          ; 3 quarters across when the camera is not on a quarter's edge
    ld a, ($C301)
    and $7F
    jr z, +
    inc b
+   ld (ix+WK_NX), b
    ld b, 2
    ld a, ($C305)
    or a
    jr z, +
    cp 96
    jr z, +
    inc b
+   ld (ix+WK_NY), b
    call MapReady
    jr nc, @done
    ld hl, PREC0 + PLAN_SEEN         ; the planet has been seen
    ld a, (ix+WK_P)
    call BitAddr
    call SramOr
    ld e, (ix+WK_QY)
    ld c, (ix+WK_NY)
@rows:
    ld d, (ix+WK_QX)
    ld b, (ix+WK_NX)
-   push bc
    push de
    ld a, (ix+WK_P)                  ; HL = the planet's 32 bytes
    rrca
    rrca
    rrca
    ld l, a
    ld h, PREC0 >> 8
    ld a, e
    and $0F
    rlca
    rlca
    rlca
    rlca
    ld b, a
    ld a, d
    and $0F
    or b                             ; the bit: y * 16 + x
    call BitAddr
    call SramOr
    pop de
    pop bc
    inc d
    djnz -
    inc e
    dec c
    jr nz, @rows
@done:
    ld hl, 6
    add hl, sp
    ld sp, hl
    pop ix
    ret

; --- the dungeon view is at rest: note what it shows --------------------------------------------------
Map_Mark:
    ld a, ($C315)                    ; a dark floor shows nothing
    or a
    ret z
    ld a, ($C30D)
    cp MAP_FLOORS
    ret nc
    call MapReady
    ret nc
    push ix
    push iy
    ld hl, -8
    add hl, sp
    ld sp, hl
    push hl
    pop ix
    ld a, ($C30D)
    call FloorBase
    push hl
    pop iy                           ; IY = the floor's bits in record 0
    ld hl, MAP_REC0 + REC_FLOORS
    ld a, ($C30D)
    call BitAddr
    call SramOr                      ; the floor has been seen
    ld a, ($C30A)
    and 3
    ld e, a
    ld d, 0
    ld hl, MapDX
    add hl, de
    ld a, (hl)
    ld (ix+MK_DX), a
    neg
    ld (ix+MK_LY), a                 ; left of the way it faces = (DY, -DX)
    ld hl, MapDY
    add hl, de
    ld a, (hl)
    ld (ix+MK_DY), a
    ld (ix+MK_LX), a
    ld a, ($C30C)
    and $0F
    ld (ix+MK_X), a
    ld a, ($C30C)
    rrca
    rrca
    rrca
    rrca
    and $0F
    ld (ix+MK_Y), a
    ; arrived (a dungeon entered, a load), another floor (stairs, a pit) or two cells in one move (a door,
    ; stairs): the passage behind and the cells around it have been seen
    ld a, (MapLast)
    or a
    jr z, @arrived
    dec a
    ld b, a
    ld a, ($C30D)
    cp b
    jr nz, @arrived
    ld a, (ix+MK_DY)
    add a, a
    add a, a
    add a, a
    add a, a
    add a, (ix+MK_DX)
    add a, a
    ld b, a
    ld a, (MapLastPos)
    add a, b
    ld b, a
    ld a, ($C30C)
    cp b
    jr nz, @walked
@arrived:
    ld a, (ix+MK_X)
    sub (ix+MK_DX)
    ld d, a
    ld a, (ix+MK_Y)
    sub (ix+MK_DY)
    ld e, a
    call CellType
    jr c, @walked
    cp 2                             ; stairs or a door
    jr c, @walked
    cp 7
    call c, Mark3x3
@walked:
    ld a, ($C30D)
    inc a
    ld (MapLast), a
    ld a, ($C30C)
    ld (MapLastPos), a
    ld d, (ix+MK_X)
    ld e, (ix+MK_Y)
    call Mark3x3
    ld (ix+MK_N), 1
@view:                               ; LABEL_6C46: up to 3 cells ahead, each with its left and right while
    ld a, d                          ; the way is open; the first closed cell ends the view; the 4th cell
    add a, (ix+MK_DX)                ; ahead only when it is closed
    ld d, a
    ld a, e
    add a, (ix+MK_DY)
    ld e, a
    call CellType
    jr c, @done
    ld c, a
    ld a, (ix+MK_N)
    cp 4
    jr nz, +
    ld a, c
    or a
    call nz, MarkXY
    jr @done
+   call MarkXY
    ld a, c
    or a
    jr nz, @done
    push de
    ld a, d
    add a, (ix+MK_LX)
    ld d, a
    ld a, e
    add a, (ix+MK_LY)
    ld e, a
    call MarkXY
    pop de
    push de
    ld a, d
    sub (ix+MK_LX)
    ld d, a
    ld a, e
    sub (ix+MK_LY)
    ld e, a
    call MarkXY
    pop de
    inc (ix+MK_N)
    jr @view
@done:
    ld hl, 8
    add hl, sp
    ld sp, hl
    pop iy
    pop ix
    ret

CellType:                            ; D = x, E = y -> carry: off the floor; else A = the cell's type (0-7);
    ld a, d                          ; keeps BC, DE
    or e
    and $F0
    scf
    ret nz
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or d
    ld l, a
    ld h, $CB                        ; the floor in RAM
    ld a, (hl)
    and 7
    ret

MarkXY:                              ; cell (D, E) seen, when on the floor (IY = its bits); keeps BC, DE
    ld a, d
    or e
    and $F0
    ret nz
    push bc
    push de
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or d
    push iy
    pop hl
    call BitAddr
    call SramOr
    pop de
    pop bc
    ret

Mark3x3:                             ; (D, E) and the 8 cells around it; keeps BC, DE
    push de
    dec e
    call MarkRow3
    inc e
    call MarkRow3
    inc e
    call MarkRow3
    pop de
    ret
MarkRow3:
    push de
    dec d
    call MarkXY
    inc d
    call MarkXY
    inc d
    call MarkXY
    pop de
    ret

; --- the Pause menu (GAME = PLUS: PAUSE on a map or in a dungeon), or the player menu ---------------
Far_MenuEnter:
    ld a, FAR_MINI_HIDE
    call Stub_Far
    ld a, (PauseReq)
    or a
    jr nz, @pause
    ld a, MENU_OPEN
    call Stub_Far
    jp DrawPartyBoxes
@pause:
    xor a
    ld (PauseReq), a
    ld (PauseRow), a
    inc a
    ld (PauseMenu), a
    ld a, MENU_W * 2
    ld (MenuShownW), a
    ld a, PAUSE_ROWS
    ld (MenuShown), a                ; the game's close path puts this much back
    ld bc, PAUSE_ROWS << 8 | (MENU_W * 2)
    ld de, $7842
    ld hl, MenuBuf
    call CopyFromVram
    ld bc, PAUSE_ROWS << 8 | (MENU_W * 2)
    ld hl, PausePicture
    ld de, $7842
    call CopyToVramAnimated
    call DrawPartyBoxes
    xor a
    ld (OptBlink), a
@loop:
    ld a, $08
    call WaitForVInt
    ld a, (PauseReq)
    or a
    jp nz, @close
    ld a, (OptBlink)
    dec a
    and $0F
    ld (OptBlink), a
    bit 3, a
    ld a, CURSOR
    jr nz, +
    ld a, FRAME_L
+   call PauseCursor
    ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: back to the game
    jr nz, @close
    bit 5, a
    jr nz, @choose
    and $03                          ; up / down: the entry above / below (round)
    jr z, @loop
    push af
    ld a, FRAME_L
    call PauseCursor
    pop af
    ld hl, PauseRow
    rrca
    ld a, (hl)
    jr nc, @down
    dec a
    jp p, +
    ld a, PAUSE_ENTRIES - 1
    jr +
@down:
    inc a
    cp PAUSE_ENTRIES
    jr c, +
    xor a
+   ld (hl), a
    xor a
    ld (OptBlink), a
    jr @loop
@choose:
    ld a, CURSOR
    call PauseCursor
    ld a, (PauseRow)
    or a
    jr nz, +
    call MapScreen
    jr @back
+   dec a
    jr nz, +
    ld a, FAR_STATS
    call Stub_Far
    jr @back
+   ld a, MENU_OPTIONS
    call Stub_Far
@back:
    xor a
    ld (OptBlink), a
    ld a, (PauseReq)
    or a
    jp z, @loop
@close:
    xor a
    ld (PauseReq), a
    ld (PauseMenu), a
    dec a
    ld ($C2D8), a                    ; LABEL_1BEE: leave the menu
    ret

PauseCursor:                         ; tile A at the cursor's cell (the frame's attribute, as the game's cursor)
    ld hl, CursorCell
    ld (hl), a
    inc hl
    ld (hl), FRAME_ATTR_L
    ld a, (PauseRow)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                       ; x 128: two screen rows an entry
    ld de, PAUSE_CURSOR
    add hl, de
    ex de, hl
    ld hl, CursorCell
    ld bc, 1 << 8 | 2
    jp DrawFromBank27Now             ; (RAM source: the bank does not matter)

; --- the MAP screen ---------------------------------------------------------------------------------
; Pages: 0-2 the planets (only when opened on a planet or in a town, and once seen), 3 + n the dungeon floors
; seen. Left / right go through them.
MapScreen:
    ld hl, $C900                     ; no sprites (but the party's mark on a planet), no scroll meanwhile
    ld de, MapSat
    ldi
    ldi
    ld hl, $C980
    ldi
    ldi
    ld a, $D0
    ld ($C900), a
    ld a, ($C300)
    ld (MapSc0), a
    ld a, ($C304)
    ld (MapSc4), a
    xor a
    ld ($C300), a
    ld ($C304), a
    ld (MapDrawn), a
    ld (MapDunDrawn), a
    ld (MapHere), a
    ld (NtPend), a
    ld a, (SceneAnim)                ; the picture's animation off (it writes tiles from $040 and colors 8-15,
    ld (MapAnim), a                  ; ours meanwhile); back at the end
    ld a, $08
    ld (MapVMode), a
    xor a
    ld (SceneAnim), a
    ld (FvOn), a
    ld (NtRows), a
    ld (NtSaved), a
    ld (TbParked), a
    ld a, NT2
    ld (NtDraw), a
    ld a, $78
    ld (NtOut), a
    ld hl, MAP_SAVE
    ld de, $7800
    ld bc, 24 << 8 | 64
    call SramSave
    ld de, $4000 + MAP_TILE0 * 32
    ld hl, MapTileBak
    ld bc, (MAP_TILES / 2) << 8 | 64
    call CopyFromVram
    ld hl, MapTiles
    ld de, $4000 + MAP_TILE0 * 32
    ld bc, MAP_TILES * 32
    call VramRaw
    ld hl, MapPalette
    ld de, $C010                     ; the sprite palette
    ld bc, 16
    call VramRaw
    xor a                            ; planet pages: on a map, over the game's picture (LABEL_3D47 can load it
    ld (MapPlanetOk), a              ; again)
    ld (MapPlanets), a
    ld a, (GameMode)
    cp $0B
    jr z, +
    ld a, (InteractionType)
    dec a
    cp $1F
    jr nc, +
    ld a, 1
    ld (MapPlanetOk), a
+   call MapReady
    ld hl, TxtNeedRam
    jp nc, @message
    ld hl, MapTileBak                ; MapTileBak to the cartridge RAM for MAP's time: its room is ViewBuild's
    ld de, TILEBAK_PARK              ; and then the cells shown (VCache)
    ld bc, MAP_TILES * 32
    call SramCopy1
    ld a, 1
    ld (TbParked), a
    ld hl, MAP_REC0 + REC_FLOORS
    ld de, MapFloors
    ld bc, 8
    call SramCopy1
    ld hl, MapFloors                 ; MAP REVEAL = ALL: every floor
    ld b, 8
    call RevealFill
    ld a, (MapPlanetOk)
    or a
    jr z, +
    ld hl, PREC0 + PLAN_SEEN
    ld c, $0C
    call SramRd
    ld a, b
    ld (MapPlanets), a
    call RevealOn                    ; (ALL: every planet)
    jr z, +
    ld a, 7
    ld (MapPlanets), a
+   xor a
    ld (ViewLook), a
    dec a
    ld (MapParty), a
    ld a, (GameMode)                 ; the first page: in a dungeon the party's (its floor's part)
    cp $0B
    jr nz, +
    ld a, ($C30C)
    ld c, a
    ld a, ($C30D)
    cp MAP_FLOORS
    jr nc, +
    call PartPage
    ld (MapParty), a
    jr @show
+   ld a, (MapPlanetOk)              ; on a map: its town, else its planet
    or a
    jr z, +
    call TownHere
    jr nz, @show
    ld a, ($C309)
    cp 24
    jr nc, +
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld a, (hl)
    push af
    call MapPageShown
    pop bc
    ld a, b
    jr nz, @show
+   ld a, (MapLastPos)               ; else the floor seen last (its part), else the first page there is
    ld c, a
    ld a, (MapLast)
    dec a
    cp MAP_FLOORS
    jr nc, +
    call PartPage
    push af
    call MapPageShown
    pop bc
    ld a, b
    jr nz, @show
+   xor a
    ld (MapPage), a
    call MapPageShown
    jr nz, @first
    ld c, 1
    call MapNextPage
    ld hl, TxtNoMap
    jp z, @message
@first:
    ld a, (MapPage)
@show:
    ld (MapPage), a
    call ShowPage
@loop:
    ld a, (MapVMode)
    call WaitForVInt
    call NtApply                     ; (in the vertical blank: a ZOOM step's picture is shown)
    ld a, (FvOn)
    or a
    jr nz, @full
    ld a, (PauseReq)
    or a
    jp nz, @exit
    call MapBlinkTick
    ld a, (ViewLook)
    or a
    jr nz, @look
    ld a, (Ctrl_1_pressed)
    bit 4, a                         ; button 1: back to the menu
    jp nz, @exit
    bit 5, a                         ; button 2: ZOOM (a planet, a town bigger than the screen)
    jr z, +
    call ZoomIn
    jr @loop
+   ld c, $FF
    bit 2, a                         ; left / right: the group before / after (a planet, a town, a dungeon)
    jr nz, ++
    ld c, 1
    bit 3, a
    jr nz, ++
    ld c, 1
    bit 0, a                         ; up / down: a dungeon's floor above / below; the planet before / after
    jr nz, +
    ld c, $FF
    bit 1, a
    jr z, @loop
+   call MapUpDown
    jr +++
++  call MapNextPage
+++ jr z, @loop
    call PageLoad                    ; (the loading screen while the page is drawn)
    jr @loop
@look:                               ; ZOOM: the arrows move the picture, a button goes back to the page
    ld a, (Ctrl_1_pressed)
    and $30
    jr z, +
    xor a
    ld (ViewLook), a
    call ZoomLeave
    jr @loop
+   call ViewScroll
    jr @loop
@full:                               ; the full view (TEST): a button goes back to the page, PAUSE closes MAP
    ld a, FAR_FV_TICK                ; (first: it writes in the vertical blank)
    call Stub_Far
    ld a, (FvWant)
    or a
    jr z, +
    xor a
    ld (FvWant), a
    call FvFrameOn
+   call MapBlinkTick
    ld a, (PauseReq)
    or a
    jr nz, +
    ld a, (Ctrl_1_pressed)
    and $30
    jp z, @loop
    call FvOff                       ; (the full view taken down unseen, then the page behind the loading screen)
    call FvLeave
    call PageLoad
    jp @loop
+   call FvOff                       ; (on again in @exit, once the colors are black)
    call FvLeave
    jp @exit
@message:
    call MapMessage
-   ld a, $08
    call WaitForVInt
    ld a, (PauseReq)
    or a
    jp nz, @exit
    ld a, (Ctrl_1_pressed)
    and $30
    jr z, -
@exit:
    ld a, $D0                        ; (the mark off before the tiles change)
    ld ($C900), a
    call NtHome                      ; (the name table at $3800 shown)
    ld a, $08
    call WaitForVInt
    call CramBlack                   ; all colors black while the screen is put back (LABEL_3D47 makes the
    call ScreenOnNow                 ; game's picture a bit plane at a time): the colors last (the display:
    ld a, (TbParked)                 ; on, if the full view's end turned it off)
    or a
    jr z, +
    ld hl, TILEBAK_PARK
    ld de, MapTileBak
    ld bc, MAP_TILES * 32
    call SramCopy1
+   ld hl, MapTileBak                ; everything back
    ld de, $4000 + MAP_TILE0 * 32
    ld bc, MAP_TILES * 32
    call VramRaw
    call NtRestore                   ; (the second name table's tiles, if a ZOOM took them)
    ld a, (MapDunDrawn)              ; a floor's ZOOM took the dungeon view's tiles: the view again (before the
    or a                             ; screen comes back: the menu's windows stay)
    jr z, +
    ld a, FAR_VIEW_RELOAD
    call Stub_Far
+   ld hl, MAP_SAVE
    ld de, $7800
    ld b, 24
-   push bc
    push de
    ld de, MapRow
    ld bc, 64
    call SramCopy                    ; HL: on to the next row
    pop de
    push hl
    ld hl, MapRow
    ld bc, 64
    call VramRaw
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop hl
    pop bc
    djnz -
    ld a, (MapDrawn)                 ; the planet's picture took the game's tiles: load its picture again
    or a
    jr z, +
    ld a, FAR_MAP_RELOAD
    call Stub_Far
+   ld a, $08                        ; the colors back (both palettes: a town's page or a planet's took the
    call WaitForVInt                 ; background one), in the vertical blank
    ld hl, $C220
    ld de, $C000
    ld bc, 32
    call VramRaw
    ld hl, MapSat
    ld de, $C900
    ldi
    ldi
    ld de, $C980
    ldi
    ldi
    ld a, (MapSc0)
    ld ($C300), a
    ld a, (MapSc4)
    ld ($C304), a
    ld a, (MapAnim)
    ld (SceneAnim), a
    ret

ShowPage:
    ld a, (MapPage)
    cp TOWN_PAGE0
    jp nc, ShowTown
    cp 3
    jp c, MapDrawPlanet
    sub 3                            ; a part: its floor and its name index there
    ld e, a
    ld d, 0
    ld hl, PartFloor
    add hl, de
    ld a, (hl)
    ld (MapF), a
    ld hl, PartK
    add hl, de
    ld a, (hl)
    ld (MapK), a
    xor a                            ; the party's mark is a tile
    ld (MapSprMode), a
    ld a, $D0                        ; no mark sprite
    ld ($C900), a
    jp MapDraw                       ; (the colors come with the floor's layout: a cave has its own)

MapPageShown:                           ; A = page -> NZ if it can be shown
    cp TOWN_PAGE0
    jp nc, TownShown
    cp 3
    jr nc, @part
    ld b, a
    ld a, (MapPlanets)
    inc b
    jr +
-   rrca
+   djnz -
    and 1
    ret
@part:
    sub 3
    jp PartShown

; --- the dungeon pages: a page a part of a floor (a floor's name; the game packs several places onto some
; floors: each is a page of its own dungeon), grouped by dungeon (MapGroups: Left / Right), its floors from the
; lowest up (Up / Down) -----------------------------------------------------------------------------------------
FloorNames:                          ; A = floor -> HL = its names (MapNameTab: the count, then with a count over 1
    add a, a                         ; the cells' name indices, 128 bytes, then the names), A = the count; keeps BC
    ld e, a
    ld d, 0
    ld hl, MapNameTab
    add hl, de
    ld a, (hl)
    inc hl
    ld h, (hl)
    ld l, a
    ld a, (hl)
    ret

NibbleOf:                            ; A = floor, C = cell -> A = the cell's name index (0 on a floor of one name;
    call FloorNames                  ; WALL_PART: a wall); keeps BC
    cp 2
    jr nc, +
    xor a
    ret
+   inc hl
    ld a, c
    srl a
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    ld a, (hl)
    bit 0, c
    jr nz, +
    rrca
    rrca
    rrca
    rrca
+   and $0F
    ret

PartPage:                            ; A = floor, C = a cell on it -> A = the page of its part (3 + part)
    push af
    call NibbleOf
    cp WALL_PART                     ; (a wall: the floor's first part)
    jr c, +
    xor a
+   ld b, a
    pop af
    ld e, a
    ld d, 0
    ld hl, FloorPart0
    add hl, de
    ld a, (hl)
    add a, b
    add a, 3
    ret

PartShown:                           ; A = part -> NZ if its page can be shown: the party is in it, or its floor was
    ld e, a                          ; seen and (a floor of several names) a cell of the part (MAP REVEAL = ALL:
    ld d, 0                          ; every part)
    ld hl, PartK
    add hl, de
    ld a, (hl)
    ld (PartTmpK), a
    ld hl, PartFloor
    add hl, de
    ld c, (hl)                       ; C = the floor
    ld a, (GameMode)
    cp $0B
    jr nz, @seen
    ld a, ($C30D)
    cp c
    jr nz, @seen
    push bc
    ld a, ($C30C)
    ld c, a
    ld a, ($C30D)
    call NibbleOf
    pop bc
    ld hl, PartTmpK
    cp (hl)
    jr nz, @seen
    or 1
    ret
@seen:
    push bc
    ld a, c
    ld hl, MapFloors
    call BitAddr
    ld a, (hl)
    and b
    pop bc
    ret z
    call RevealOn
    ret nz
    ld a, c
    call FloorNames
    cp 2
    jr nc, +
    or a                             ; (one name: NZ)
    ret
+   inc hl
    push hl                          ; (the cells' name indices)
    ld a, c
    call FloorBase                   ; its cells seen -> MapRow (bits)
    ld de, MapRow
    ld bc, 32
    call SramCopy1
    pop hl
    ld de, MapRow
    ld c, 1                          ; C = the cell's bit in (DE)
    ld b, 128
-   ld a, (hl)
    rrca
    rrca
    rrca
    rrca
    call @cell
    ret nz
    ld a, (hl)
    call @cell
    ret nz
    inc hl
    djnz -
    xor a
    ret
@cell:                               ; A = a cell's name index (low nibble) -> NZ: it is the part's and seen
    and $0F
    push hl
    ld hl, PartTmpK
    cp (hl)
    pop hl
    jr nz, +
    ld a, (de)
    and c
    ret nz
+   rlc c
    jr nc, +
    inc de
+   xor a
    ret

PagePlace:                           ; E = MapPage's place in MapOrder (none: 0), D = 0
    ld a, (MapPage)
    ld hl, MapOrder
    ld b, N_ORDER
    ld de, 0
-   cp (hl)
    ret z
    inc hl
    inc e
    djnz -
    ld e, d
    ret

GroupSet:                            ; A = group -> GrpFirst, GrpCount, GrpEntry
    ld l, a
    add a, a
    add a, l
    ld e, a
    ld d, 0
    ld hl, MapGroups
    add hl, de
    ld a, (hl)
    ld (GrpFirst), a
    inc hl
    ld a, (hl)
    ld (GrpCount), a
    inc hl
    ld a, (hl)
    ld (GrpEntry), a
    ret

TryPlace:                            ; A = a place in the group (GrpFirst) -> NZ, A = its page if it can be shown
    ld hl, GrpFirst
    add a, (hl)
    ld e, a
    ld d, 0
    ld hl, MapOrder
    add hl, de
    ld a, (hl)
    push af
    call MapPageShown
    pop bc
    ld a, b
    ret

GroupLand:                           ; A = group -> NZ, A = the page Left / Right shows there: a dungeon's the
    call GroupSet                    ; party's floor, else its way in's, else the floor seen nearest to that
    ld a, (GrpFirst)                 ; (the lower one first)
    ld e, a
    ld d, 0
    ld hl, MapOrder
    add hl, de
    ld a, (GrpCount)
    ld b, a
    ld a, (MapParty)
-   cp (hl)
    jr z, @party
    inc hl
    djnz -
    xor a
    ld (GrpDist), a
@try:
    ld a, (GrpEntry)                 ; the way in - GrpDist ...
    ld hl, GrpDist
    sub (hl)
    jr c, +
    call TryPlace
    ret nz
+   ld a, (GrpDist)                  ; ... and + GrpDist
    or a
    jr z, +
    ld hl, GrpEntry
    add a, (hl)
    ld hl, GrpCount
    cp (hl)
    jr nc, +
    call TryPlace
    ret nz
+   ld hl, GrpDist
    inc (hl)
    ld a, (hl)
    ld hl, GrpCount
    cp (hl)
    jr c, @try
    xor a
    ret
@party:
    ld a, (MapParty)
    or a                             ; (a page from 3 on: NZ)
    ret

MapNextPage:                            ; C = +1 / -1: MapPage = the page of the next group that way that has one
    call PagePlace                      ; (GroupLand); Z = none
    ld hl, OrderGroup
    add hl, de
    ld d, (hl)                          ; D = the group
    ld b, N_GROUPS - 1
@next:
    ld a, d
    add a, c
    cp N_GROUPS
    jr c, +
    ld a, N_GROUPS - 1                  ; before the first: the last
    bit 7, c
    jr nz, +
    xor a                               ; after the last: the first
+   ld d, a
    push bc
    push de
    call GroupLand
    pop de
    pop bc
    jr nz, @found
    djnz @next
    xor a
    ret
@found:
    ld (MapPage), a
    or 1
    ret

MapUpDown:                           ; C = +1 (up) / -1 (down): a dungeon's floor above / below that can be shown
    ld a, (MapPage)                  ; (none past its top or bottom); on a planet's or a town's page the planet
    cp TOWN_PAGE0                    ; before / after in MapOrder; Z = none
    jr nc, @planet
    cp 3
    jr c, @planet
    call PagePlace
    ld hl, OrderGroup
    add hl, de
    ld a, (hl)
    call GroupSet
    call PagePlace
    ld a, (GrpFirst)
    ld b, a
    ld a, e
    sub b
    ld (GrpDist), a                  ; (the page's place in its group)
-   ld a, (GrpDist)
    add a, c
    ld hl, GrpCount
    cp (hl)
    jr nc, @none                     ; (-1 is 255: past too)
    ld (GrpDist), a
    push bc
    call TryPlace
    pop bc
    jr z, -
    ld (MapPage), a
    or 1
    ret
@none:
    xor a
    ret
@planet:                             ; the places before (up) / after (down), round, to a planet's page shown
    ld a, c
    neg
    ld c, a
    call PagePlace
    ld b, N_ORDER - 1
@p:
    ld a, e
    add a, c
    cp N_ORDER
    jr c, +
    ld a, N_ORDER - 1
    bit 7, c
    jr nz, +
    xor a
+   ld e, a
    ld d, 0
    ld hl, MapOrder
    add hl, de
    ld a, (hl)
    cp 3
    jr nc, @pn
    push bc
    push de
    push af
    call MapPageShown
    pop hl                           ; (H = the page)
    pop de
    pop bc
    jr z, @pn
    ld a, h
    ld hl, MapPage
    cp (hl)
    jr z, @none                      ; (the only planet)
    ld (MapPage), a
    or 1
    ret
@pn:
    djnz @p
    jr @none

; a planet page: the name, the picture (built in bank 35: tiles $000-$0BF, the colors in the sprite palette),
; the party's mark (a sprite) when it is on that planet
MapDrawPlanet:
    ld a, 1
    ld (MapDrawn), a
    ld (MapSprMode), a
    xor a
    ld (MapHere), a
    ld a, $D0
    ld ($C900), a
    ld a, (MapPage)
    ld b, a
    ld hl, PlanetNames
    inc b
    jr +
-   ld e, (hl)
    ld d, 0
    inc hl
    add hl, de
+   djnz -
    call RowTop
    ld de, $7800
    call PutRow
    ld b, 22                         ; rows 1-22: blank, with a frame round the picture
    ld c, 1
@frame:
    push bc
    push de
    call RowBlank
    ld a, c
    cp PIC_ROW - 1
    jr z, @top
    cp PIC_ROW + 12
    jr z, @bottom
    jr c, +
    jr @put
+   cp PIC_ROW
    jr c, @put
    ld hl, MapRow + (PIC_COL - 1) * 2
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    ld hl, MapRow + (PIC_COL + 16) * 2
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    jr @put
@top:
    ld de, FRAME_TL << 8 | FRAME_ATTR_TOP
    ld bc, FRAME_H << 8 | FRAME_ATTR_TOP
    ld a, FRAME_ATTR_TOP | 2
    jr @hline
@bottom:
    ld de, FRAME_BL << 8 | FRAME_ATTR_BOTTOM
    ld bc, FRAME_B << 8 | FRAME_ATTR_BOTTOM
    ld a, FRAME_ATTR_BOTTOM | 2
@hline:                              ; D, E = the corner, B, C = the line, A = the right corner's attribute
    ld hl, MapRow + (PIC_COL - 1) * 2
    ld (hl), d
    inc hl
    ld (hl), e
    inc hl
    push af
    ld a, 16
-   ld (hl), b
    inc hl
    ld (hl), c
    inc hl
    dec a
    jr nz, -
    pop af
    ld (hl), d
    inc hl
    ld (hl), a
@put:
    pop de
    call PutRow
    pop bc
    inc c
    djnz @frame
    call RowBottom
    ld hl, TxtZoomHelp
    call FrameText
    call PutRow
    ld a, (MapPage)                  ; the picture, made from the ROM (a moment)
    call ViewSetup
    ld a, FAR_PLANET_TILES
    call Stub_Far
    ld de, $7800 + PIC_ROW * 64 + PIC_COL * 2
    xor a
    ld (MapScr), a                   ; the next tile
    ld b, 12
-   push bc
    push de
    ld hl, MapRow
    ld a, (MapScr)
    ld b, 16
--  ld (hl), a
    inc hl
    ld (hl), $00                     ; (the background palette: the tile set's colors)
    inc hl
    inc a
    djnz --
    ld (MapScr), a
    pop de
    push de
    ld hl, MapRow
    ld bc, 32
    call VramRaw
    pop hl
    ld bc, 64
    add hl, bc
    ex de, hl
    pop bc
    djnz -
    ld a, ($C309)                    ; the party's mark: on this planet itself (not in a town)
    cp 4
    ret nc
    ld e, a
    ld d, 0
    ld hl, MapPlanetOf
    add hl, de
    ld a, (MapPage)
    cp (hl)
    ret nz
    call PartyMT                     ; the metatile: one pixel of the picture
    ld a, d
    add a, PIC_COL * 8 - 3
    ld ($C980), a
    ld a, MT_MARK
    ld ($C981), a
    ld a, e
    add a, PIC_ROW * 8 - 4           ; (a sprite shows a line below its y)
    ld (MapSprY), a
    ld ($C900), a
    ld a, $D0
    ld ($C901), a
    ld a, 1
    ld (MapHere), a
    ld (MapShown), a
    xor a
    ld (MapBlink), a
    ret

VramRaw:                             ; BC bytes (1 or more) from HL to VRAM / CRAM at DE (VDP address form); keeps
    push de                          ; DE. In pieces of 128 bytes with the interrupts on a moment between them (the
@piece:                              ; frame interrupt plays the music: never held off a frame); each piece sets the
    ld a, b                          ; address again (the interrupt writes the VDP's too)
    or a
    jr nz, +
    ld a, c
    cp 129
    jr c, ++
+   ld a, 128
++  push bc
    ld b, a
    push af
    di
    rst $08
-   ld a, (hl)
    out ($BE), a                     ; (37 cycles a byte: safe with the display on)
    inc hl
    djnz -
    ei
    pop af
    pop bc
    push hl
    ld l, a                          ; DE on by the piece, BC down by it
    ld h, 0
    ex de, hl
    add hl, de
    ex de, hl
    ld a, c
    sub l
    ld c, a
    jr nc, +
    dec b
+   pop hl
    ld a, b
    or c
    jr nz, @piece
    pop de
    ret

RevealOn:                            ; NZ = MAP REVEAL = ALL (everything shown, as if seen; the records stay as
    ld a, (OptByte0)                 ; explored, so SEEN shows them again)
    and REVEAL_BIT
    ret
RevealSeen:                          ; MAP REVEAL = ALL: MapSeen all seen
    ld hl, MapSeen
    ld b, 32
RevealFill:                          ; MAP REVEAL = ALL: B bytes at HL = $FF
    call RevealOn
    ret z
-   ld (hl), $FF
    inc hl
    djnz -
    ret

ScreenOff:                           ; the display off (register 1 = $A0: the backdrop only) while the full view
    ld a, $A0                        ; is taken down or written: nothing half made is seen
    jr +
ScreenOnNow:                         ; the display on (MAP's register 1 = $E0): in a vertical blank, or with all
    ld a, $E0                        ; colors black
+   di
    out ($BF), a
    ld a, $81
    out ($BF), a
    ei
    ret

; --- the loading screen: a new page or view is drawn into the name table not shown, while the one shown has the
; frame (with the new name as soon as the page writes it: NtMirror), black inside; then it is shown at once -------
PageLoad:                            ; Left / Right, back from the full view: ShowPage behind the loading screen
    ld a, $D0
    ld ($C900), a                    ; (no mark on the loading screen)
    call NtHome                      ; ($3800 shown, NtDraw = NT2)
    call NtPrep                      ; ($2800's tiles kept in the cartridge RAM)
    ld d, NT2
    ld bc, MT_BLACK << 8 | MAP_ATTR
    call LoadScreen
    call NtShow2
    ld a, 1
    ld (NtMirror), a
    ld a, $78
    ld (NtOut), a                    ; (ViewOut: $3800)
    call ShowPage
    xor a
    ld (NtMirror), a
    jp NtShow1

LoadScreen:                          ; the frame without words into the name table at D (VDP address high byte),
    ld e, 0                          ; inside tile B, attribute C (black)
    push bc
    push de
    call RowTopPlain
    pop de
    call LsRow
    pop bc
    ld a, 22
-   push af
    push bc
    push de
    ld d, b
    ld e, c
    call RowFill
    call RowSides
    pop de
    call LsRow
    pop bc
    pop af
    dec a
    jr nz, -
    call RowBottom                   ; (keeps DE)
LsRow:                               ; MapRow -> the name table row at DE; DE on to the next
    ld hl, MapRow
    ld bc, 64
    call VramRaw                     ; (keeps DE)
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    ret

NtShow2:                             ; after the next frame interrupt: $2800 shown, $3800 drawn next; the display on
    ld a, $08
    call WaitForVInt
    ld b, $FB
    ld a, $78
    jr +
NtShow1:                             ; after the next frame interrupt: $3800 shown, $2800 drawn next; the display on
    ld a, $08
    call WaitForVInt
    ld b, $FF
    ld a, NT2
+   ld (NtDraw), a
    xor a
    ld (NtPend), a
    call NtReg2
    jp ScreenOnNow

SprBlack:                            ; the sprite palette's 16 colors black
    ld de, $C010
    ld b, 16
    jr +
CramBlack:                           ; all 32 colors black
    ld de, $C000
    ld b, 32
+   di
    rst $08
    xor a
-   out ($BE), a
    push af
    pop af
    djnz -
    ei
    ret

; --- a ZOOM step without tearing: drawn into the name table not shown, which the next frame interrupt shows ---
NtApply:                             ; (just after a frame interrupt) NtPend: show NtDraw, the other one is drawn next
    ld a, (NtPend)
    or a
    ret z
    xor a
    ld (NtPend), a
    ld a, (NtDraw)
    cp $78
    ld b, $FF                        ; register 2: $FF = $3800, $FB = $2800
    jr z, +
    ld b, $FB
+   xor $78 - NT2                    ; (the other one: $78 <-> $68)
    ld (NtDraw), a
NtReg2:                              ; register 2 = B
    di
    ld a, b
    out ($BF), a
    ld a, $82
    out ($BF), a
    ei
    ret

NtHome:                              ; the name table at $3800 shown again (all other drawing goes there)
    xor a
    ld (NtPend), a
    ld (NtRows), a
    ld a, (NtDraw)
    cp NT2
    ret z
    ld a, NT2
    ld (NtDraw), a
    ld a, $08
    call WaitForVInt
    ld b, $FF
    jr NtReg2

NtPrep:                              ; before a ZOOM step: NtOut = the table not shown; the second one has the
    ld a, (NtDraw)                   ; frame rows of the first (its tiles kept the first time)
    ld (NtOut), a
    cp NT2
    ret nz
    ld a, (NtRows)
    or a
    ret nz
    inc a
    ld (NtRows), a
    ld a, (NtSaved)
    or a
    jr nz, @rows
    inc a
    ld (NtSaved), a
    ld de, NT2 << 8                  ; VRAM $2800-$2DFF (rows 0-23 of the second table) -> the cartridge RAM
    ld hl, NT2_PARK
    ld b, 24
-   push bc
    push hl
    push de
    ld hl, MapRow
    ld bc, 1 << 8 | 64
    call CopyFromVram
    pop de
    pop hl
    push de
    ld de, MapRow
    ex de, hl
    ld bc, 64
    call SramCopy1                   ; (DE: on by 64)
    ex de, hl
    pop de
    call NtNext
    pop bc
    djnz -
@rows:
    ld de, $7800                     ; rows 0 and 23 as the first table has them
    call NtRowCopy
    ld de, $7800 + 23 * 64
NtRowCopy:                           ; the row at DE of $3800 -> the same row of the second table
    push de
    ld hl, MapRow
    ld bc, 1 << 8 | 64
    call CopyFromVram
    pop de
    ld a, d
    sub $78 - NT2
    ld d, a
    ld hl, MapRow
    ld bc, 64
    jp VramRaw

NtNext:                              ; DE (VRAM) on a row; HL (the cartridge RAM) to NT2_PARK2 after row 19
    ex de, hl
    ld bc, 64
    add hl, bc
    ex de, hl
    ld a, e
    cp $00
    ret nz
    ld a, d
    cp NT2 + 5                       ; (row 20 = $6D00)
    ret nz
    ld hl, NT2_PARK2
    ret

NtRestore:                           ; (MAP's end) the second table's tiles back, if a ZOOM took them
    ld a, (NtSaved)
    or a
    ret z
    xor a
    ld (NtSaved), a
    ld de, NT2 << 8
    ld hl, NT2_PARK
    ld b, 24
-   push bc
    push de
    ld de, MapRow
    ld bc, 64
    call SramCopy1                   ; (HL: on by 64)
    pop de
    push hl
    ld hl, MapRow
    ld bc, 64
    call VramRaw                     ; (keeps DE)
    pop hl
    call NtNext
    pop bc
    djnz -
    ret

CellValue:                           ; A = cell of the floor shown -> A = its value (0-15); keeps BC, DE
    push de
    ld e, a
    ld a, (MapHere)
    or a
    jr z, +
    ld l, e                          ; the party's floor: as it is now (doors open)
    ld h, $CB
    ld a, (hl)
    and $0F
    pop de
    ret
+   ld hl, 0                         ; another: from the ROM's layouts (MapLay)
    ld a, e
    srl a
    add a, l
    ld l, a
    adc a, h
    sub l
    ld h, a
    push bc
    ld bc, MapLay
    add hl, bc
    pop bc
    ld a, (hl)
    bit 0, e
    jr nz, +
    rrca
    rrca
    rrca
    rrca
+   and $0F
    pop de
    ret

CellTile:                            ; A = cell of the floor shown -> A = its map tile; keeps C
    push bc
    ld d, a
    ld hl, MapSeen
    call BitAddr
    ld a, (hl)
    and b
    ld a, MT_BLACK
    jr z, @end
    ld a, d
    call CellValue
    cp 8
    jr z, @object
    ld e, a
    ld d, 0
    ld hl, CellTiles
    add hl, de
    ld a, (hl)
@end:
    pop bc
    ret
@object:                             ; a chest or an event, else a pit
    ld hl, MapObjects
    ld a, (MapF)
    ld c, a
-   ld a, (hl)
    cp $FF
    ld a, MT_PIT
    jr z, @end
    ld a, (hl)
    inc hl
    cp c
    jr nz, +
    ld a, (hl)
    cp d
    jr z, @found
+   inc hl
    inc hl
    inc hl
    inc hl
    jr -
@found:
    inc hl
    ld e, (hl)
    inc hl
    ld d, (hl)                       ; its flag
    inc hl
    ld c, (hl)                       ; its kind
    ld b, 0                          ; B = 1: done ($FF)
    ld a, d
    cp $C0
    jr c, +
    ld a, (de)
    inc a
    jr nz, +
    inc b
+   ld a, c
    and $7F
    cp 2
    jr nc, @event
    bit 7, c                         ; hidden at the start: $FF = no chest (yet)
    jr z, +
    dec b
    ld a, MT_FLOOR
    jr z, @end
    inc b
+   dec b
    ld a, MT_CHEST
    jr nz, @end
    ld a, MT_OPENED
    jr @end
@event:
    dec b
    ld a, MT_EVENT
    jr nz, @end
    ld a, MT_FLOOR
    jr @end

; MINI MAP (bank 36): MapSeen, and MapF and MapHere for CellTile, for the floor the party is on. Carry = done; no
; carry = a cartridge with 8 KB, no records
Mini_Seen:
    call MapReady
    ret nc
    ld a, ($C30D)
    ld (MapF), a
    call FloorBase
    ld de, MapSeen
    ld bc, 32
    call SramCopy1
    call RevealSeen
    ld a, 1
    ld (MapHere), a
    scf
    ret

; the screen: the name in the top frame, the map (16 x 16 tiles) with the key beside it, the help line
MapDraw:
    ld a, FAR_MAP_LAYOUT
    call Stub_Far
    ld a, (MapF)
    call FloorBase
    ld de, MapSeen
    ld bc, 32
    call SramCopy1
    call RevealSeen                  ; (ALL: the whole floor)
    call PartMask                    ; (a floor of several names: only the part's cells)
    xor a
    ld (MapHere), a
    ld a, (GameMode)
    cp $0B
    jr nz, +
    ld a, (MapF)
    ld hl, $C30D
    cp (hl)
    jr nz, +
    ld a, ($C30C)                    ; (the party on the floor: in this part?)
    ld c, a
    ld a, (MapF)
    call NibbleOf
    ld hl, MapK
    cp (hl)
    jr nz, +
    ld a, 1
    ld (MapHere), a
    ld a, ($C30C)
    ld (MapPos), a
+   call PartName                    ; HL = the name: length, tiles
    call RowTop
    ld de, $7800
    call PutRow
    ld a, 1
    ld (MapScr), a
    ld c, 0                          ; C = the cell starting the next map row
@row:
    push de
    call RowBlank
    ld a, (MapScr)
    cp MAP_TOP
    jr c, @key
    cp MAP_TOP + 16
    jr nc, @key
    ld hl, MapRow + MAP_LEFT * 2
    ld b, 16
-   push bc
    push hl
    ld a, c
    call CellTile
    pop hl
    pop bc
    push af
    ld a, (MapHere)
    or a
    jr z, +
    ld a, (MapPos)
    cp c
    jr nz, +
    pop af
    call YouTile
    push af
+   pop af
    ld (hl), a
    inc hl
    ld (hl), MAP_ATTR
    inc hl
    inc c
    djnz -
@key:                                ; the key: on every other row from row 2, a tile and its word
    ld a, (MapScr)
    bit 0, a
    jr nz, @put
    sub 2
    jr c, @put
    srl a
    cp MAP_KEYS
    jr nc, @put
    push bc
    ld l, a
    add a, a
    add a, a
    add a, l
    add a, a
    add a, l                         ; x 11
    ld e, a
    ld d, 0
    ld hl, MapKey
    add hl, de
    ld a, (hl)
    inc hl
    ld de, MapRow + 19 * 2
    ld (de), a
    inc de
    ld a, MAP_ATTR
    ld (de), a
    ld de, MapRow + 21 * 2
    ld b, 10
    call PutTiles
    pop bc
@put:
    pop de
    push bc
    call PutRow
    pop bc
    ld hl, MapScr
    inc (hl)
    ld a, (hl)
    cp 23
    jp c, @row
    call RowBottom
    call FloorZoomOk
    ld hl, TxtZoomHelp
    jr nz, +
    ld hl, TxtMapHelp
+   call FrameText
    call PutRow
    xor a
    ld (MapBlink), a
    inc a
    ld (MapShown), a
    ret

YouTile:                             ; A = the party's mark (it faces Dungeon_direction)
    ld a, ($C30A)
    and 3
    add a, MT_YOU_N
    ret

NameCell:                            ; A = the cell whose name is shown: the party's, else the first seen
    ld a, (MapHere)                  ; cell that is not a wall
    or a
    ld a, (MapPos)
    ret nz
    ld c, 0
-   ld a, c
    ld hl, MapSeen
    call BitAddr
    ld a, (hl)
    and b
    jr z, +
    ld a, c
    call CellValue
    and 7
    cp 1
    ld a, c
    ret nz
+   inc c
    jr nz, -
    xor a
    ret

PartName:                            ; HL = the name of the part shown (MapF, MapK): length, tiles
    ld a, (MapF)
    call FloorNames
    inc hl
    cp 2
    jr c, +
    ld de, 128                       ; (past the cells' name indices)
    add hl, de
+   ld a, (MapK)
    or a
    ret z
    ld b, a
-   ld e, (hl)
    ld d, 0
    inc hl
    add hl, de
    djnz -
    ret

; a floor of several names: MapSeen keeps only the part's cells and the walls that touch them (also corner to
; corner). MapRow: the part's cells (bits as MapSeen's: a row 2 bytes, bit = column), MapRow + 32: the walls.
PartMask:
    ld a, (MapF)
    call FloorNames
    cp 2
    ret c
    inc hl
    push hl
    ld hl, MapRow
    ld b, 64
    xor a
-   ld (hl), a
    inc hl
    djnz -
    pop hl                           ; HL = the cells' name indices (a nibble a cell, the even cell high)
    ld de, MapRow
    ld c, 1                          ; C = the cell's bit in (DE)
    ld b, 128
-   ld a, (hl)
    rrca
    rrca
    rrca
    rrca
    call @cell
    ld a, (hl)
    call @cell
    inc hl
    djnz -
    ld b, 0                          ; each row B: MapSeen &= the part's | (walls & the part's grown by a cell)
@row:
    ld a, b
    dec a
    call GrowRow
    ex de, hl
    ld a, b
    call GrowRow
    call OrDeHl
    ld a, b
    inc a
    call GrowRow
    call OrDeHl                      ; DE = the part's cells of rows B - 1 to B + 1, a cell wider
    ld a, b
    add a, a
    ld l, a
    ld h, 0
    push hl
    push bc
    ld bc, MapRow + 32
    add hl, bc
    ld a, (hl)                       ; & the walls
    and e
    ld e, a
    inc hl
    ld a, (hl)
    and d
    ld d, a
    ld bc, -33
    add hl, bc                       ; (row B's part cells, MapRow + 2B)
    ld a, (hl)
    or e
    ld e, a
    inc hl
    ld a, (hl)
    or d
    ld d, a
    pop bc
    pop hl
    push bc
    ld bc, MapSeen
    add hl, bc
    ld a, (hl)
    and e
    ld (hl), a
    inc hl
    ld a, (hl)
    and d
    ld (hl), a
    pop bc
    inc b
    ld a, b
    cp 16
    jr c, @row
    ret
@cell:                               ; A = a cell's name index (low nibble): its bit C in (DE) (the part's) or in
    and $0F                          ; (DE + 32) (a wall); C, DE on to the next cell
    push hl
    ld hl, MapK
    cp (hl)
    jr nz, +
    ld a, (de)
    or c
    ld (de), a
    jr ++
+   cp WALL_PART
    jr nz, ++
    ld hl, 32
    add hl, de
    ld a, (hl)
    or c
    ld (hl), a
++  pop hl
    rlc c
    ret nc
    inc de
    ret

GrowRow:                             ; A = row (-1 to 16) -> HL = its part cells (MapRow) with the cells left and
    cp 16                            ; right of them (outside the floor: none); keeps BC, DE
    jr c, +
    ld hl, 0
    ret
+   push de
    add a, a
    ld e, a
    ld d, 0
    ld hl, MapRow
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                       ; DE = the row (bit = column)
    ld h, d
    ld l, e
    add hl, hl                       ; HL = it moved a column right ...
    ld a, l
    or e
    ld l, a
    ld a, h
    or d
    ld h, a
    srl d                            ; ... and left
    rr e
    ld a, l
    or e
    ld l, a
    ld a, h
    or d
    ld h, a
    pop de
    ret

OrDeHl:                              ; DE |= HL
    ld a, e
    or l
    ld e, a
    ld a, d
    or h
    ld d, a
    ret

PutRow:                              ; MapRow to the screen row at DE (DE: the next row); while a page is drawn
    ld a, (NtMirror)                 ; behind the loading screen, its rows 0 and 23 (the name, the help line) also
    or a                             ; go to the loading screen ($2800, shown)
    jr z, PutRowNow
    ld a, d
    cp $78
    jr nz, +
    ld a, e
    or a
    jr z, @both
    jr PutRowNow
+   cp $7D
    jr nz, PutRowNow
    ld a, e
    cp $C0
    jr nz, PutRowNow
@both:
    push de
    ld a, d
    sub $78 - NT2
    ld d, a
    call PutRowNow
    pop de
PutRowNow:
    ld hl, MapRow
    ld bc, 1 << 8 | 64
    jp DrawFromBank27Now             ; (as the game's windows: with the letters' case of LETTERS)

PutTiles:                            ; B tiles from HL to MapRow at DE, attribute $10
-   ld a, (hl)
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    inc de
    inc hl
    djnz -
    ret

RowFill:                             ; MapRow = 32 x (tile D, attribute E)
    ld hl, MapRow
    ld b, 32
-   ld (hl), d
    inc hl
    ld (hl), e
    inc hl
    djnz -
    ret

RowBlank:                            ; the frame's sides, blanks between; keeps C, DE
    push de
    ld de, $C0 << 8 | $10
    call RowFill
    pop de
RowSides:                            ; the frame's sides in MapRow (columns 0 and 31); keeps BC, DE
    ld hl, MapRow
    ld (hl), FRAME_L
    inc hl
    ld (hl), FRAME_ATTR_L
    ld hl, MapRow + 62
    ld (hl), FRAME_R
    inc hl
    ld (hl), FRAME_ATTR_R
    ret

RowTopPlain:                         ; the top frame, no name
    ld de, FRAME_H << 8 | FRAME_ATTR_TOP
    call RowFill
    ld hl, MapRow
    ld (hl), FRAME_TL
    inc hl
    ld (hl), FRAME_ATTR_TOP
    ld hl, MapRow + 62
    ld (hl), FRAME_TR
    inc hl
    ld (hl), FRAME_ATTR_TOP | 2
    ret

RowTop:                              ; the top frame with the name at HL (length, tiles) in its middle
    push hl
    call RowTopPlain
    pop hl
FrameText:                           ; the text at HL (length, tiles) in the middle of the frame row in MapRow,
    push de                          ; with a blank on each side; keeps DE
    ld a, (hl)
    inc hl
    ld b, a
    add a, 2
    neg
    add a, 32
    srl a                            ; the first column
    add a, a
    ld e, a
    ld d, 0
    push hl
    ld hl, MapRow
    add hl, de
    ex de, hl
    pop hl
    ld a, $C0
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    inc de
    call PutTiles
    ld a, $C0
    ld (de), a
    inc de
    ld a, $10
    ld (de), a
    pop de
    ret

RowBottom:                           ; keeps DE
    push de
    ld de, FRAME_B << 8 | FRAME_ATTR_BOTTOM
    call RowFill
    ld hl, MapRow
    ld (hl), FRAME_BL
    inc hl
    ld (hl), FRAME_ATTR_BOTTOM
    ld hl, MapRow + 62
    ld (hl), FRAME_BR
    inc hl
    ld (hl), FRAME_ATTR_BOTTOM | 2
    pop de
    ret

MapMessage:                          ; the frame, "MAP" in it, the text at HL (two lines: length, tiles)
    push hl
    ld hl, TxtMapTitle
    call RowTop
    ld de, $7800
    call PutRow
    call RowBlank
    ld b, 10
-   push bc
    call PutRow
    pop bc
    djnz -
    pop hl
    ld b, 2
-   push bc
    push de
    push hl
    call RowBlank
    pop hl
    ld a, (hl)
    inc hl
    ld b, a
    neg
    add a, 32
    and $FE                          ; centered (the column x 2)
    ld e, a
    ld d, 0
    push hl
    ld hl, MapRow
    add hl, de
    ex de, hl
    pop hl
    call PutTiles
    pop de
    push hl
    call PutRow
    call RowBlank                    ; a blank row under each line
    call PutRow
    pop hl
    pop bc
    djnz -
    ld b, 8
-   push bc
    call PutRow
    pop bc
    djnz -
    call RowBottom
    jp PutRow

MapBlinkTick:                        ; the party's mark blinks
    ld a, (MapHere)
    or a
    ret z
    ld hl, MapBlink
    inc (hl)
    ld a, (hl)
    and $0F
    ret nz
    ld a, (MapShown)
    xor 1
    ld (MapShown), a
    ld b, a
    ld a, (MapSprMode)
    or a
    jr z, @floor
    ld a, (MapSprY)                  ; a planet or a town: the sprite on / off
    dec b
    jr z, +
    ld a, $D0
+   ld ($C900), a
    ret
@floor:
    ld a, b
    or a
    ld a, (MapPos)
    jr z, +
    call YouTile
    jr ++
+   call CellTile
++  ld c, a                          ; C = the tile
    ld a, (ViewLook)
    or a
    jp nz, ZoomCell
    ld a, (MapPos)
    and $F0                          ; (row x 16) -> the screen row's address
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl                       ; row x 64
    ld a, (MapPos)
    and $0F
    add a, a
    ld e, a
    ld d, 0
    add hl, de
    ld de, $7800 + MAP_TOP * 64 + MAP_LEFT * 2
    add hl, de
    ex de, hl
    di
    rst $08
    ld a, c
    out ($BE), a
    push af
    pop af
    ld a, MAP_ATTR
    out ($BE), a
    ei
    ret

; the key: 11 bytes an entry (the tile and 10 letters)
MapKey:
    .DB MT_UP
    .ASC "UPSTAIRS  "
    .DB MT_DOWN
    .ASC "DOWNSTAIRS"
    .DB MT_XUP
    .ASC "EXIT      "
    .DB MT_DOOR
    .ASC "DOOR      "
    .DB MT_LOCKED
    .ASC "LOCKED    "
    .DB MT_MAGIC
    .ASC "MAGIC DOOR"
    .DB MT_CHEST
    .ASC "CHEST     "
    .DB MT_EVENT
    .ASC "EVENT     "
    .DB MT_PIT
    .ASC "PIT       "
    .DB MT_SECRET
    .ASC "FAKE WALL "
TxtMapHelp:  .DB 19                  ; in the bottom frame (left / right: a place, up / down: a floor, a planet)
             .ASC "ARROWS PAGE  1 BACK"
TxtZoomHelp: .DB 27                  ; a page with a ZOOM (button 2)
             .ASC "ARROWS PAGE  2 ZOOM  1 BACK"
TxtLookHelp: .DB 21                  ; in the ZOOM
             .ASC "ARROWS MOVE  1 2 BACK"
TxtMapTitle: .DB 3
             .ASC "MAP"
TxtNeedRam:  .DB 22                  ; MapMessage: two lines, each its length and tiles
             .ASC "THE MAP NEEDS 32 KB OF"
             .DB 14
             .ASC "CARTRIDGE RAM."
TxtNoMap:    .DB 16
             .ASC "NOTHING HAS BEEN"
             .DB 13
             .ASC "EXPLORED YET."
.ENDS

