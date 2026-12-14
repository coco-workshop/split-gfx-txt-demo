*************************************************************
* split-gfx-txt-demo: the demo program: 16-colour graphics above, 40/80-column text below,
* using lib/split.asm and lib/text.asm.
* Copyright (c) 2026 Daniel Spears. Licence: GPL-3.0-or-later
*
* Build settings (lwasm -D...): SS_SPLIT, SS_COLS (40/80), SS_TOFF,
* SHARED (shared timer: a 4-line tick plays a tone through the DAC
* and the status line shows the ticks in the last frame).
*
* Keys: CLEAR clears the console, SPACE (shared build) tone on/off;
* letters, digits, ENTER and LEFT (backspace) type into the console.
*************************************************************

        ifndef  SS_SPLIT
SS_SPLIT equ    128
        endc
        ifndef  SS_COLS
SS_COLS equ     80
        endc
        ifdef   SHARED
        ifndef  SS_TICK
SS_TICK equ     4               a tick every 4 lines (GIME87: about 3,930 a second)
        endc
        ifdef   HOOKNOP
SS_HOOK equ     hnop            measuring: an empty hook
        else
SS_HOOK equ     tone
        endc
        endc

SCRBLK  equ     $30             physical 8K blocks $30-$33 = $60000-$67FFF
SCR     equ     $4000           mapped at CPU $4000-$BFFF
SS_TXT  equ     SCR+SS_SPLIT*160

BALLW   equ     8               ball bytes across (16 pixels)
BALLH   equ     16
STATR   equ     $12             status line: yellow (palette 10) on blue (2)
CONA    equ     $08             console: white (palette 9) on black (0)

        org     $0E00
start   orcc    #$50
        lds     #$0E00
        lda     #$34            PIA0 interrupts off (they share /IRQ), DAC selected
        sta     $FF01
        sta     $FF03
        lda     $FF00
        lda     $FF02
        lda     #$3C            PIA1: sound on
        sta     $FF23
        ldx     #$FFA0          MMU task 0: $38,$39, screen $30-$33, $3E,$3F
        ldu     #mmutab
mmu     lda     ,u+
        sta     ,x+
        cmpx    #$FFA8
        bne     mmu
        sta     $FFDF           all-RAM map
        sta     $FFD9           1.79 MHz
        ldx     #$FFB0
        ldu     #paltab
pal     lda     ,u+
        sta     ,x+
        cmpx    #$FFC0
        bne     pal
        clr     $FF92           (no GIME IRQs in this demo)
        clr     $FF9A           border black
        clr     $FF9B
        clr     $FF9C
        clr     $FF9F
        ldd     #SCRBLK*$400    screen start (physical / 8)
        std     $FF9D

        lbsr    mkband
        lbsr    drawbg
        lda     #$6C            INIT0: native, MMU, GIME IRQ, vectors in RAM
        lbsr    SsInit          (adds FIRQ, measures the timer)
        ifdef   DIAG
        lbsr    dgrun
        endc
        lda     #CONA
        lbsr    TxAttr
        lbsr    newcon
        ldx     #hello
        lbsr    TxPuts
        ifdef   DIAG
        lbsr    dgshow
        endc
        lda     #2
        sta     bx
        sta     by
        lda     #1
        sta     bdx
        sta     bdy
        ifdef   NOSPLIT
        lda     #$08            measuring: the library's VBORD only
        sta     $FF93
        lda     $FF93
        else
        lbsr    SsStart
        endc
        andcc   #$BF            FIRQ on

main    lda     ss_frame+1
        ifdef   MEASURE
        ldx     #0
wfr     leax    1,x             idle passes: 13 cycles each
        cmpa    ss_frame+1
        beq     wfr
        ldb     ilog            log 128 frames at ilogb
        cmpb    #128
        bhs     ilx
        clra
        lslb
        rola
        ldu     #ilogb
        leau    d,u
        stx     ,u
        inc     ilog
ilx
        else
wfr     cmpa    ss_frame+1      once a frame
        beq     wfr
        endc
        lbsr    ball
        ifndef  NOSTAT
        lbsr    status          (-DNOSTAT leaves it out, for measuring)
        endc
        lbsr    kbd
        bra     main

* newcon: status line on row 0, console window rows 1.. , cursor
newcon  lda     #1
        ldb     #SS_TROWS
        lbsr    TxWin
        lbsr    TxCls
        ldx     #SS_TXT         row 0 all status colour
        ldd     #$2000+STATR
nc1     std     ,x++
        cmpx    #SS_TXT+SS_COLS*2
        bne     nc1
        lbsr    TxCurOn
        lbra    stfull

*************************************************************
* status line (row 0), redrawn every frame
*************************************************************
* status line: stfull draws all of it (after a clear), status only the
* numbers that change, from column stcol (cheap enough for every frame)
stfull  clr     stcol
status  lbsr    TxCurOff
        lda     tx_row          keep the console's cursor
        ldb     tx_col
        pshs    d
        lda     tx_top
        pshs    a
        clr     tx_top
        lda     #STATR
        lbsr    TxAttr
        clra
        ldb     stcol
        bne     sts3
        lbsr    TxAt            the labels, once
        ldx     #sttxt
        lbsr    TxPuts
        ldx     #sttm
        lda     ss_cald
        beq     sts2
        ldx     #sttm6
sts2    lbsr    TxPuts
        ldb     tx_col
        stb     stcol
        clra
sts3    lbsr    TxAt
        ldd     ss_frame
        lbsr    TxHex4
        ifdef   SHARED
        ldx     #sttk
        lbsr    TxPuts
        clra
        ldb     tpf
        lbsr    TxDec           ticks in the last whole frame
        lda     #$20
        lbsr    TxPutc
        endc
        lda     #CONA
        lbsr    TxAttr
        puls    a
        sta     tx_top
        puls    d
        sta     tx_row
        stb     tx_col
        lbra    TxCurOn

*************************************************************
* shared build: the tick hook (A, B free; keep the rest)
*************************************************************
        ifdef   SHARED
tone    lda     ss_frame+1      count the ticks in each frame
        cmpa    tframe
        beq     tn1
        sta     tframe
        lda     tcnt
        sta     tpf             the frame just ended
        clr     tcnt
tn1     inc     tcnt
        tst     toneon
        beq     tn9
        dec     tonec           every 4 ticks (16 lines) flip the DAC:
        bne     tn9             about 491 Hz on the GIME87
        lda     #4
        sta     tonec
        lda     dacv
        eora    #$40
        sta     dacv
        sta     $FF20
tn9     rts
hnop    rts
tframe  fcb     0
tcnt    fcb     0
tpf     fcb     0
toneon  fcb     1
tonec   fcb     4
dacv    fcb     $A0
        endc

*************************************************************
* graphics: 16 bands, white marker on the last line, a ball
*************************************************************
drawbg  ldx     #SCR
        clrb
dbl     lbsr    bandb
        ldy     #160
dbx     sta     ,x+
        leay    -1,y
        bne     dbx
        incb
        cmpb    #SS_SPLIT
        bne     dbl
        rts

* bandb: A = colour byte for graphics line B (B, X kept): a table, so
* the cost doesn't depend on the line (it did, and slowed the ball)
bandb   pshs    x
        ldx     #bandtab
        abx
        lda     ,x
        puls    x,pc

* mkband: bandtab[line] = band colour byte; the last line white
mkband  ldx     #bandtab
        clra                    band
        clrb                    lines left in the band
mkb1    tstb
        bne     mkb2
        ldb     #SS_SPLIT/16    next band
        inca
mkb2    pshs    a
        deca
        anda    #15
        pshs    b
        ldb     #$11
        mul
        stb     ,x+
        puls    b
        puls    a
        decb
        cmpx    #bandtab+SS_SPLIT
        bne     mkb1
        lda     #$99
        sta     bandtab+SS_SPLIT-1
        rts

ball    lda     by              erase: each line back to its band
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
        lda     bx              move
        adda    bdx
        cmpa    #160-BALLW
        bls     bm1
        neg     bdx
        adda    bdx
        adda    bdx
bm1     sta     bx
        lda     by
        adda    bdy
        cmpa    #SS_SPLIT-1-BALLH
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
        anda    BALLW,u
        ora     ,u+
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
* keyboard
*************************************************************
kbd     ldx     #keys
        ldb     #$FE
kb1     stb     $FF02
        lda     $FF00
        coma
        anda    #$7F
        sta     ,x+
        rolb
        orb     #1
        cmpx    #keys+8
        bne     kb1
        lda     #$FF
        sta     $FF02
        clrb
kb2     ldx     #okeys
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
        lda     krow
        lsla
        lsla
        lsla
        adda    1,s
        bsr     keyhit
        puls    a
kb4     inc     krow
        tsta
        bne     kb3
        puls    b
kb5     incb
        cmpb    #8
        bne     kb2
        ldx     #keys
        ldu     #okeys
kb6     lda     ,x+
        sta     ,u+
        cmpx    #keys+8
        bne     kb6
        rts

keyhit  cmpa    #6*8+1          CLEAR
        lbeq    newcon
        cmpa    #3*8+5          LEFT: backspace
        bne     kh1
        lda     #8
        lbra    TxPutc
kh1
        ifdef   SHARED
        cmpa    #3*8+7          SPACE: tone on/off
        bne     kh4
        com     toneon
        rts
kh4
        endc
        ldx     #keymap
        ldb     keys+7          SHIFT (row 6, column 7)
        andb    #$40
        beq     kh5
        ldx     #keyshf
kh5     lda     a,x
        lbne    TxPutc
        rts

*************************************************************
* data
*************************************************************
mmutab  fcb     $38,$39,SCRBLK,SCRBLK+1,SCRBLK+2,SCRBLK+3,$3E,$3F
* 0-7 dark (text backgrounds), 8-15 bright (text foregrounds)
paltab  fcb     $00,$01,$08,$02,$10,$04,$20,$07
        fcb     $38,$3F,$36,$1B,$12,$2D,$26,$09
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
        ifeq    SS_COLS-80
sttxt   fcc     " split-gfx-txt-demo  320x"
        fcb     '0+SS_SPLIT/100,'0+(SS_SPLIT/10)%10,'0+SS_SPLIT%10
        fcc     "x16 + 80 col  CLEAR clears "
        fcb     0
        else
sttxt   fcc     " SPLIT 40 col "
        fcb     0
        endc
sttm    fcc     " T87 "
        fcb     0
sttm6   fcc     " T86 "
        fcb     0
        ifdef   SHARED
sttk    fcc     " t"
        fcb     0
        endc
hello   fcc     "Graphics above, text below."
        fcb     13
        fcc     "Type. LEFT deletes, CLEAR clears."
        fcb     13,0

bx      rmb     1
by      rmb     1
bdx     rmb     1
bdy     rmb     1
tmp     rmb     2
keys    rmb     8
okeys   rmb     8
krow    rmb     1
stcol   fcb     0
bandtab rmb     SS_SPLIT
        ifdef   MEASURE
ilog    fcb     0
ilogb   rmb     256
        endc

        include "sprite.inc"
        ifdef   DIAG
        include "diag.asm"
        endc
        include "../lib/split.asm"
        include "../lib/text.asm"

        end     start
