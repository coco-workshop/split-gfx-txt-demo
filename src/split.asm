*************************************************************
* SPLIT - CoCo 3 split screen: 16-colour graphics on top,
*         40 or 80 column text below (repository: split-demo)
*
* Top:    320 x SPLIT lines, 16 colours (160 bytes a line)
* Bottom: TROWS text rows of 8 lines, 40 or 80 columns with
*         attributes; F1 switches 40/80, CLEAR clears the console,
*         letters/digits/ENTER/LEFT (backspace) type into it.
* Picture: 200 lines (LPF 01), 1.79 MHz.
*
* How the split works (see README "How it works"):
* - The GIME reads the screen start ($FF9D/$FF9E) once a frame
*   (gime-data GSCR1), so the text rows live directly after the
*   graphics lines in memory and the video address carries on into
*   them - on a GIME87 only if the text mode goes in with 1 line per
*   row (see TXTLPR and firq; measured 2026-12-14).
* - VBORD on FIRQ, once a frame: graphics mode back on, and the
*   GIME timer (line clock, ticks on /HS falls) restarted.
* - Timer FIRQ, once a frame, at the /HS fall of the line before
*   the split: clear the HBORD flag, SYNC on HBORD (enabled in
*   $FF92, CPU IRQ always masked: it only wakes the SYNC), then one
*   STD writes the text mode (1 line per row) to $FF98/$FF99 in the
*   horizontal border before the first text line; 8 lines per row
*   follows in the middle of that line.
* - The timer counts n+1 lines on the 1987 GIME and n+2 on the
*   1986 GIME (gime-data; XRoar). CALIB measures it at start-up.
* - Main code must not use instructions longer than about 20 CPU
*   cycles, see the timer handler.
*
* Build: sh build.sh     Run: LOADM"SPLIT":EXEC   (reset to exit)
* Copyright (c) 2026 Daniel Spears. Licence: GPL-3.0-or-later
*************************************************************

        ifndef  SPLIT
SPLIT   equ     128             graphics lines: 16 to 184, a multiple of 8 (at least 2 text rows)
        endc
        if      (SPLIT%8)|(SPLIT<16)|(SPLIT>184)
        error   "SPLIT must be 16-184 and a multiple of 8"
        endc
TROWS   equ     (200-SPLIT)/8   text rows below
        ifndef  TOFF
TOFF    equ     62              timer lines from VBORD to the split, less SPLIT
        endc                    (1987 GIME count; CALIB adjusts for the 1986)
GBYTES  equ     SPLIT*160       graphics bytes

SCRBLK  equ     $30             physical 8K blocks $30-$33 = $60000-$67FFF
SCR     equ     $4000           CPU address of the screen (MMU slots 2-5, $4000-$BFFF)
TXT     equ     SCR+GBYTES      text rows follow the graphics lines
VOFF    equ     SCRBLK*$400     screen start for $FF9D/$FF9E (physical / 8)

GFXMODE equ     $803E           $FF98 graphics LPR 1 / $FF99 200 lines, 160 B, 16 col
* At the split the text mode goes in with 1 line per row (LPR 0), so the
* GIME87 still moves the video address on after the last graphics line;
* LPR 8 follows in the middle of the first text line (see firq).
        ifdef   ONESTEP         v0.1.0 behaviour, for comparison: LPR 8 at once
TXT80   equ     $0335           $FF98 text LPR 8 / $FF99 200 lines, 80 col, attributes
TXT40   equ     $0325           same, 40 columns
        else
TXT80   equ     $0035           $FF98 text LPR 1 / $FF99 200 lines, 80 col, attributes
TXT40   equ     $0025           same, 40 columns
        endc
TXTLPR  equ     $03             $FF98 text, LPR 8: written mid-line after the switch

ATTR    equ     $08             console: fg palette 9 (white), bg 0 (black)
ATTRST  equ     $12             status line: fg palette 10 (yellow), bg 2 (blue)
ATTRCUR equ     $C0+ATTR        cursor: blink + underline

BALLW   equ     8               ball bytes across (16 pixels)
BALLH   equ     16

*************************************************************
* variables (block $38, below the stack)
*************************************************************
        org     $1E00
frame   rmb     2               frames (VBORD count)
reload  rmb     2               timer reload for the split
adj     rmb     1               split adjust in lines (UP/DOWN keys)
calcnt  rmb     1               CALIB: HBORDs counted
cald    rmb     1               CALIB: 0 = 1987 GIME count, 1 = 1986
txtmode rmb     2               $FF98/$FF99 text values
cols    rmb     1               40 or 80
rowb    rmb     1               bytes a text row: 80 or 160
crow    rmb     1               cursor row (0..TROWS-2: console rows)
ccol    rmb     1               cursor column
bx      rmb     1               ball x in bytes (0..160-BALLW)
by      rmb     1               ball y in lines (0..SPLIT-BALLH)
bdx     rmb     1               +1 / -1
bdy     rmb     1
keys    rmb     8               key matrix this scan (1 = down), per column
okeys   rmb     8               last scan
lastf   rmb     1
tmp     rmb     2
krow    rmb     1
idle    rmb     2               MEASURE: idle passes in the last frame's wait
ilog    rmb     1               MEASURE: frames logged
ilogb   rmb     128             MEASURE: idle passes, 64 frames
STACK   equ     $1F00

*************************************************************
        org     $2000
start   orcc    #$50            no interrupts while we set up
        lds     #STACK
        lda     #$34            PIA0 interrupts off, flags cleared (they share /IRQ)
        sta     $FF01
        sta     $FF03
        lda     $FF00
        lda     $FF02
        lda     #$7C            INIT0: native, MMU, GIME IRQ + FIRQ, vectors in RAM, std SCS
        sta     $FF90
        clr     $FF91           task 0, timer on the line clock (TINS 0)
        clr     $FF92
        clr     $FF93
        ldx     #$FFA0          MMU task 0: $38,$39, screen $30-$33, $3E,$3F
        ldu     #mmutab
mmu     lda     ,u+
        sta     ,x+
        cmpx    #$FFA8
        bne     mmu
        sta     $FFDF           all-RAM map
        sta     $FFD9           1.79 MHz
        ldx     #$FFB0          palette
        ldu     #paltab
pal     lda     ,u+
        sta     ,x+
        cmpx    #$FFC0
        bne     pal
        lda     #$7E            FIRQ vector ($FEF4): JMP firq
        sta     $FEF4
        ldx     #firq
        stx     $FEF5

        lbsr    drawbg          graphics: 16 colour bands
        ldd     #TXT80
        std     txtmode
        lda     #80
        sta     cols
        lda     #160
        sta     rowb
        lbsr    conclr          text: status line and empty console
        ldx     #hello
        lbsr    puts

        ldd     #GFXMODE        video registers
        std     $FF98
        clr     $FF9A           border black
        clr     $FF9B
        clr     $FF9C
        ldd     #VOFF
        std     $FF9D
        clr     $FF9F

        lbsr    calib           timer count: 1987 or 1986 GIME
        clr     adj
        lbsr    setrl

        lda     #2
        sta     bx
        sta     by
        lda     #1
        sta     bdx
        sta     bdy
        clr     frame
        clr     frame+1
        clr     ilog

        lda     #$10            HBORD -> /IRQ (masked in the CPU: wakes SYNC only)
        sta     $FF92
        lda     #$28            timer + VBORD -> /FIRQ
        sta     $FF93
        lda     $FF92
        lda     $FF93
        andcc   #$BF            FIRQ on, IRQ stays masked

*************************************************************
* main loop: once a frame
*************************************************************
main    lda     frame+1
        ifdef   MEASURE
        ldx     #0
wfr     leax    1,x             idle count: 13 cycles a pass (5+5+3)
        cmpa    frame+1
        beq     wfr
        stx     idle            passes in the last wait
        ldb     ilog            log 64 frames: ilogb[ilog*2]
        cmpb    #64
        bhs     ilx
        lslb
        ldu     #ilogb
        stx     b,u
        inc     ilog
ilx
        ifdef   NOSPLIT
        lda     #$08            measure without the timer FIRQ (no split)
        sta     $FF93
        endc
        else
wfr     cmpa    frame+1         wait for VBORD
        beq     wfr
        endc
        lbsr    ball
        lbsr    status
        lbsr    kbd
        bra     main

*************************************************************
* FIRQ: VBORD or timer. Entered with F and I set; stacks PC, CC.
* Timer path timing (1.79 MHz, 57 CPU cycles a line, 16 dots a
* cycle): the timer flag sets at a /HS fall; this line's HBORD
* comes 816 dots (51 cycles) later. The read of $FF92 below must
* come before it, or the SYNC waits a line too long:
* instruction in progress (<= 20) + FIRQ entry (10) + 15 = 45.
*************************************************************
firq    sta     fsave           5
        lda     $FF93           5  read clears the flags
        bita    #$20            2  timer?
        beq     vbord           3
        lda     $FF92           5  clear the HBORD flag left from the line before
        stb     fsave+1
        ldd     txtmode
        sync                    wake on this line's HBORD (end of its picture)
        std     $FF98           text from the next line on (writes in the border)
        lda     $FF92           5  clear HBORD (/IRQ released)
        ifndef  ONESTEP
* About 30 cycles after the STD, i.e. in the middle of the first text
* line's picture (it runs from about 11 to 51 cycles after /HS; the STD
* ends about 2 cycles after /HS): 8 lines per row from here on. The
* address has already moved on into the text by now.
        ldb     #4              2
mdel    decb                    2  4 x 5 = 20
        bne     mdel            3
        lda     #TXTLPR         2
        sta     $FF98           5  lands about 36 cycles after /HS
        endc
        lda     fsave
        ldb     fsave+1
        rti
vbord   stb     fsave+1
        ldd     #GFXMODE        graphics again for the next frame
        std     $FF98
        ldd     reload          restart the timer: LSB first (no restart),
        stb     $FF95           then MSB (restarts with the new LSB; gime-data GTIMW)
        sta     $FF94
        ldd     frame
        addd    #1
        std     frame
        lda     fsave
        ldb     fsave+1
        rti
fsave   rmb     2

*************************************************************
* drawbg: 16 bands of 8 lines, colours 0-15 (SPLIT/16 lines each)
*************************************************************
drawbg  ldx     #SCR
        clrb                    line
dbl     lbsr    bandb           A = band byte for line B
        ldy     #160
dbx     sta     ,x+
        leay    -1,y
        bne     dbx
        incb
        cmpb    #SPLIT
        bne     dbl
        ldx     #SCR+(SPLIT-1)*160      last line white: shows where the split lands
        ldd     #$9999
dbw     std     ,x++
        cmpx    #SCR+SPLIT*160
        bne     dbw
        rts

* bandb: A = colour byte (both pixels) for graphics line B; B kept
bandb   cmpb    #SPLIT-1        last line: white marker
        bne     bb0
        lda     #$99
        rts
bb0     pshs    b
        lda     #SPLIT/16
        sta     tmp
        clra
bb1     subb    tmp
        bcs     bb2
        inca
        bra     bb1
bb2     ldb     #$11
        mul
        tfr     b,a
        puls    b,pc

*************************************************************
* ball: erase, move, draw (8 bytes x 16 lines, mask + data)
*************************************************************
ball    lda     by              erase: refill each line with its band byte
        ldb     #160
        mul
        addb    bx
        adca    #0
        addd    #SCR
        tfr     d,x
        ldb     by
        lda     #BALLH
        sta     tmp+1
bel     lbsr    bandb
        sta     ,x
        sta     1,x
        sta     2,x
        sta     3,x
        sta     4,x
        sta     5,x
        sta     6,x
        sta     7,x
        leax    160,x
        incb
        dec     tmp+1
        bne     bel

        lda     bx              move, bounce off the edges
        adda    bdx
        cmpa    #160-BALLW
        bls     bm1
        neg     bdx
        adda    bdx
        adda    bdx
bm1     sta     bx
        lda     by
        adda    bdy
        cmpa    #SPLIT-BALLH
        bls     bm2
        neg     bdy
        adda    bdy
        adda    bdy
bm2     sta     by

        lda     by              draw
        ldb     #160
        mul
        addb    bx
        adca    #0
        addd    #SCR
        tfr     d,x
        ldu     #sprite
        ldb     by
        lda     #BALLH
        sta     tmp+1
bdl     lbsr    bandb
        sta     tmp
        ldy     #BALLW
bdb     lda     tmp
        anda    BALLW,u         mask: background stays where set
        ora     ,u+             sprite pixels
        sta     ,x+
        leay    -1,y
        bne     bdb
        leau    BALLW,u
        leax    160-BALLW,x
        incb
        dec     tmp+1
        bne     bdl
        rts

*************************************************************
* calib: how many lines does a timer reload of CALR count?
* Polled with interrupts masked: timer flag via $FF93, HBORD via
* $FF92 (both wake SYNC). Restarted just after an HBORD; HBORDs
* before the timer event: CALR on the 1987 GIME, CALR+1 on the 1986.
*************************************************************
CALR    equ     10
calib   lda     #$10
        sta     $FF92           HBORD
        lda     #$20
        sta     $FF93           timer
        ldd     #CALR           free-running timer: LSB, then MSB (restart)
        stb     $FF95
        sta     $FF94
        lda     $FF93
        lda     $FF92
cal1    sync                    wait for a timer event
        lda     $FF93
        bita    #$20
        bne     cal2
        lda     $FF92
        bra     cal1
cal2    lda     $FF92
        clr     calcnt
cal3    sync                    count HBORDs up to the next timer event
        lda     $FF93
        bita    #$20
        bne     cal4
        lda     $FF92
        inc     calcnt
        bra     cal3
cal4    clr     $FF95           stop the timer
        clr     $FF94
        clr     $FF92
        clr     $FF93
        lda     $FF92
        lda     $FF93
        lda     calcnt          lines in a period: CALR+1 (1987), CALR+2 (1986)
        suba    #CALR+1
        cmpa    #1
        bls     cal5
        lda     #0              anything else: unknown, use the 1987 count
cal5    sta     cald
        rts

* setrl: reload = SPLIT + TOFF - cald + adj
setrl   ldb     adj
        sex
        addd    #SPLIT+TOFF
        subb    cald
        sbca    #0
        std     reload
        rts

*************************************************************
* text: status line (row 0) and console (rows 1..TROWS-1)
*************************************************************
* rowadr: X = address of text row A
rowadr  ldb     rowb
        mul
        addd    #TXT
        tfr     d,x
        rts

* conclr: whole text area blank, status row, console, cursor home
conclr  ldx     #TXT            clear all TROWS*160 bytes: no leftovers from the other width
        ldd     #$2000+ATTR
ccz     std     ,x++
        cmpx    #TXT+TROWS*160
        bne     ccz
        clra
        lbsr    rowadr
        ldb     #ATTRST
        lbsr    fillrow
        lda     #1
cc1     pshs    a
        lbsr    rowadr
        ldb     #ATTR
        lbsr    fillrow
        puls    a
        inca
        cmpa    #TROWS
        bne     cc1
        clr     crow
        clr     ccol
        lbsr    curon
        lbra    status

* fillrow: blanks with attribute B in the row at X
fillrow lda     cols
        sta     tmp
        lda     #$20
fr1     std     ,x++
        dec     tmp
        bne     fr1
        rts

* status: fixed text, split adjust (hex), frame count, timer revision
status  clra
        lbsr    rowadr
        ldu     #stxt80
        lda     cols
        cmpa    #80
        beq     st1
        ldu     #stxt40
st1     lda     ,u+
        beq     st2
        sta     ,x++
        bra     st1
st2     lda     adj
        lbsr    hex2
        ldu     #stfr
st2a    lda     ,u+
        beq     st2b
        sta     ,x++
        bra     st2a
st2b    lda     frame
        lbsr    hex2
        lda     frame+1
        lbsr    hex2
        lda     #$20
        sta     ,x++
        ldu     #st87
        lda     cald
        beq     st3
        ldu     #st86
st3     lda     ,u+
        beq     st4
        sta     ,x++
        bra     st3
st4     rts

hex2    pshs    a
        lsra
        lsra
        lsra
        lsra
        lbsr    hex1
        puls    a
        anda    #$0F
hex1    adda    #'0
        cmpa    #'9
        bls     hx1
        adda    #7
hx1     sta     ,x++
        rts

* curadr: X = cursor cell
curadr  lda     crow
        inca
        lbsr    rowadr
        ldb     ccol
        abx
        abx
        rts
curon   lbsr    curadr
        lda     #ATTRCUR
        sta     1,x
        rts
curoff  lbsr    curadr
        lda     #ATTR
        sta     1,x
        rts

* puts: zero-terminated string at X
puts    lda     ,x+
        beq     ps1
        pshs    x
        lbsr    putc
        puls    x
        bra     puts
ps1     rts

* putc: character A (13 = new line, 8 = backspace)
putc    pshs    a
        lbsr    curoff
        puls    a
        cmpa    #13
        beq     newln
        cmpa    #8
        beq     bksp
        pshs    a
        lbsr    curadr
        puls    a
        sta     ,x
        inc     ccol
        lda     ccol
        cmpa    cols
        blo     pcx
newln   clr     ccol
        lda     crow
        inca
        cmpa    #TROWS-1
        blo     nl1
        lbsr    scroll
        lda     #TROWS-2
nl1     sta     crow
pcx     bra     curon
bksp    lda     ccol
        beq     pcx
        dec     ccol
        lbsr    curadr
        lda     #$20
        sta     ,x
        bra     pcx

* scroll the console rows up one, blank the last
scroll
        if      TROWS>2         (one console row: nothing to move)
        lda     #1
        lbsr    rowadr
        tfr     x,u             destination: row 1
        lda     #2
        lbsr    rowadr          source: row 2
        lda     rowb
        ldb     #TROWS-2
        mul
        tfr     d,y
sc1     lda     ,x+
        sta     ,u+
        leay    -1,y
        bne     sc1
        endc
        lda     #TROWS-1
        lbsr    rowadr
        ldb     #ATTR
        lbra    fillrow

*************************************************************
* kbd: scan the matrix, act on new presses
*************************************************************
kbd     ldx     #keys
        ldb     #$FE            column 0
kb1     stb     $FF02
        lda     $FF00
        coma
        anda    #$7F
        sta     ,x+
        rolb                    next column (carry in = 1)
        orb     #1
        cmpx    #keys+8
        bne     kb1
        lda     #$FF
        sta     $FF02
        clrb                    column
kb2     ldx     #okeys          new presses in column B: down now, up last scan
        lda     b,x
        coma
        ldx     #keys
        anda    b,x
        beq     kb5
        pshs    b
        clr     krow
kb3     lsra
        bcc     kb4
        pshs    a
        lda     krow            key code = row * 8 + column
        lsla
        lsla
        lsla
        adda    1,s
        lbsr    keyhit
        puls    a
kb4     inc     krow
        tsta
        bne     kb3
        puls    b
kb5     incb
        cmpb    #8
        bne     kb2
        ldx     #keys           remember this scan
        ldu     #okeys
kb6     lda     ,x+
        sta     ,u+
        cmpx    #keys+8
        bne     kb6
        rts

* keyhit: A = row*8+column of a new press
keyhit  cmpa    #6*8+5          F1: 40/80 columns
        beq     k4080
        cmpa    #6*8+1          CLEAR
        lbeq    conclr
        cmpa    #3*8+5          LEFT: backspace
        bne     kh1
        lda     #8
        lbra    putc
kh1     cmpa    #3*8+3          UP: split one line later
        bne     kh1a
        inc     adj
        lbra    setrl
kh1a    cmpa    #3*8+4          DOWN: one line earlier
        bne     kh1b
        dec     adj
        lbra    setrl
kh1b    ldx     #keymap
        ldb     keys+7          SHIFT is row 6, column 7
        andb    #$40
        beq     kh2
        ldx     #keyshf
kh2     lda     a,x
        beq     kh3
        lbra    putc
kh3     rts

k4080   lda     cols
        cmpa    #80
        beq     k40
        ldd     #TXT80
        std     txtmode
        lda     #80
        sta     cols
        lda     #160
        sta     rowb
        lbra    conclr
k40     ldd     #TXT40
        std     txtmode
        lda     #40
        sta     cols
        lda     #80
        sta     rowb
        lbra    conclr

*************************************************************
* data
*************************************************************
mmutab  fcb     $38,$39,SCRBLK,SCRBLK+1,SCRBLK+2,SCRBLK+3,$3E,$3F

* palette: 0-7 dark (also the text backgrounds), 8-15 bright
* (also the text foregrounds: attribute bits 5-3 select 8-15)
paltab  fcb     $00,$01,$08,$02,$10,$04,$20,$07
        fcb     $38,$3F,$36,$1B,$12,$2D,$26,$09

* key codes row*8+column -> character (0 = none); row 6 handled above
keymap  fcc     "@ABCDEFG"
        fcc     "HIJKLMNO"
        fcc     "PQRSTUVW"
        fcb     'X,'Y,'Z,0,0,0,0,$20
        fcc     "01234567"
        fcc     "89:;,-./"
        fcb     13,0,0,0,0,0,0,0
keyshf  fcc     "@abcdefg"
        fcc     "hijklmno"
        fcc     "pqrstuvw"
        fcb     'x,'y,'z,0,0,0,0,$20
        fcb     '0,'!,'",'#,'$,'%,'&,$27
        fcc     "()*+<=>?"
        fcb     13,0,0,0,0,0,0,0

stxt80  fcc     " SPLIT v0.1.1 320x"
        fcb     '0+SPLIT/100,'0+(SPLIT/10)%10,'0+SPLIT%10
        fcc     "x16 + 80 col  F1 40/80  CLEAR  UP/DN adj "
        fcb     0
stxt40  fcc     " SPLIT 40  F1 80  adj "
        fcb     0
stfr    fcc     "  frame "
        fcb     0
st87    fcc     "T87"
        fcb     0
st86    fcc     "T86"
        fcb     0

hello   fcc     "Graphics above, text below: one GIME timer FIRQ and an HBORD SYNC a frame."
        fcb     13
        fcc     "Type here. LEFT deletes, ENTER new line, CLEAR clears, F1 switches 40/80."
        fcb     13,0

        include "sprite.inc"

        end     start
