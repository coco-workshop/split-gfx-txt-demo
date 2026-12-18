*************************************************************
* firqcost.asm - how much CPU time is left for the program under
* each way of timing a split and a sampled sound on a CoCo 3:
* the HBORD interrupt on every line (counting lines in the FIRQ)
* against the GIME timer (an interrupt only when one is wanted).
* Part of split-gfx-txt-demo (bench/). Copyright (c) 2026 Daniel
* Spears. Licence: GPL-3.0-or-later
*
* The main loop counts round and round for 30 frames under each
* setup in turn; the count, against the count with no FIRQ at all,
* is the share of the CPU left. Frames are counted by an IRQ on
* VBORD in every setup (the same small cost in each).
*
*  0 BASE   no FIRQ
*  1 HB     HBORD FIRQ every line: count the lines, the split at
*           line SPLIT (a border colour write)
*  2 HB/2   the same, and a sample out every 2nd line
*  3 HB/4   the same, a sample every 4th line
*  4 TM1    the timer: one FIRQ a frame (the split)
*  5 TM/2   the timer every 2 lines: a sample each
*  6 TM/4   the timer every 4 lines: a sample each
*
* Every sample is the same work in each setup: a byte from a
* 256-byte table to the DAC ($FF20) and a 16-bit sample count. The
* results stay on the screen (80 columns); the counts are also at
* 'res' in memory (2 bytes loop count, 2 bytes samples, per setup).
*************************************************************

SPLIT   equ     128             the split line (lines after VBORD)
NFR     equ     30              frames measured in each setup
SCR     equ     $6000           text screen (page $3B as BASIC maps it)

        org     $0E00
start   orcc    #$50
        lds     #$0E00
        lda     #$34            PIA0 interrupts off (they share /IRQ)
        sta     $FF01
        sta     $FF03
        lda     $FF00
        lda     $FF02
        sta     $FFD9           1.79 MHz
        clr     $FF91           task 0, timer on the line clock
        lda     #$7C            native, MMU, GIME IRQ + FIRQ, vectors $FExx
        sta     $FF90
        clr     $FF92
        clr     $FF93
        clr     $FF9B
        clr     $FF9C
        clr     $FF9F
        ldd     #$0335          text, 8 lines a row, 200 lines, 80 col, attr
        std     $FF98
        ldd     #$3B*$400       screen start (physical / 8)
        std     $FF9D
        clr     $FFB0           palette: 0 black, 15 white
        lda     #$3F
        sta     $FFBF
        lda     #$7E            IRQ ($FEF7) and FIRQ ($FEF4) vectors
        sta     $FEF7
        ldx     #irq
        stx     $FEF8
        sta     $FEF4
        lbsr    cls
        ldx     #title
        ldy     #SCR
        lbsr    puts
        lbsr    calib           1987 or 1986 timer count

        clra                    setup 0..6
mlp     sta     mode
        lbsr    run
        lda     mode
        inca
        cmpa    #7
        blo     mlp
        lbsr    show
        ldx     #done
        ldy     #SCR+160*12
        lbsr    puts
        orcc    #$50
        bra     *

*************************************************************
* run: setup 'mode': its FIRQ and timer, 2 frames to settle, then
* count for NFR frames. Results to res + mode*4.
*************************************************************
run     orcc    #$50
        clr     $FF93
        clr     $FF95           timer stopped
        clr     $FF94
        lda     $FF93
        lda     $FF92
        lda     mode
        lsla
        ldx     #vecs
        ldx     a,x
        stx     $FEF5           this setup's FIRQ
        lda     #SPLIT
        sta     lcnt
        lda     #1
        sta     sdiv
        ldb     #2              lines a sample, HBORD setups 2 and 3
        lda     mode
        cmpa    #2
        beq     run0
        ldb     #4
run0    stb     sdivr
        ldd     #0
        std     scnt
        lda     #$08            VBORD -> IRQ
        sta     $FF92
        lda     mode
        ldx     #f93
        lda     a,x
        sta     f93v            (this setup's $FF93)
        lda     mode
        cmpa    #4
        blo     run1
        lbsr    tstart          timer setups: wait for VBORD, start it
run1    lda     f93v
        sta     $FF93
        lda     $FF93
        andcc   #$AF            IRQ and FIRQ on
        lda     frm             2 frames to settle
        adda    #2
run2    cmpa    frm
        bne     run2
        ldd     scnt
        std     sc0
        lda     frm             count for NFR frames
        adda    #NFR
        sta     tgt
        ldy     #0
        clr     ovf
cnt     leay    1,y
        bne     cnt1
        inc     ovf
cnt1    lda     frm
        cmpa    tgt
        bne     cnt
        orcc    #$50
        ldd     scnt
        subd    sc0
        pshs    d
        lda     mode
        lsla
        lsla
        ldx     #res
        leax    a,x
        sty     ,x
        puls    d
        std     2,x
        clr     $FF93
        clr     $FF95
        clr     $FF94
        lda     $FF93
        rts

* tstart: wait for VBORD (polled), then start the free-running timer:
* every 1 line pair (mode 5) or 2 (mode 6) or once a frame (mode 4)
tstart  clr     $FF92
        lda     #$08
        sta     $FF93
        lda     $FF93
ts1     sync
        ldb     $FF93
        bitb    #$08
        beq     ts1
        lda     mode
        cmpa    #4
        bne     ts2
        ldd     #262            a frame: 263 lines
        bra     ts3
ts2     cmpa    #5
        bne     ts2a
        ldd     #1              2 lines
        bra     ts3
ts2a    ldd     #3              4 lines
ts3     subb    cald            (a period of p lines: reload p-1-cald)
        sbca    #0
        bne     ts4
        tstb                    (0 stops the timer: on a 1986 GIME the
        bne     ts4             shortest period is 3 lines, reload 1)
        incb
ts4
        stb     $FF95           LSB, then MSB (starts it)
        sta     $FF94
        lda     #$08
        sta     $FF92
        lda     $FF92
        rts

*************************************************************
* the interrupts
*************************************************************
* IRQ on VBORD: a frame; the line count and the border reset
irq     lda     $FF92           clear it
        inc     frm
        lda     #SPLIT
        sta     lcnt
        lda     #$09            border blue (the top part)
        sta     $FF9A
        rti

* 1: HBORD, count the lines, the split
fhb     tst     $FF93
        dec     lcnt
        beq     fsplit
        rti
fsplit  pshs    a
        lda     #$24            border red below the split
        sta     $FF9A
        puls    a
        rti

* 2, 3: HBORD, the split, and a sample every sdiv-th line
fhb2    tst     $FF93
        dec     lcnt
        beq     fh2s
fh2a    dec     sdiv
        bne     fh2x
        pshs    d,x
        lda     sdivr           (2 lines in setup 2, 4 in setup 3)
        sta     sdiv
        bra     samp
fh2x    rti
fh2s    pshs    a
        lda     #$24
        sta     $FF9A
        puls    a
        bra     fh2a

* 4: the timer, once a frame (the split)
ftm1    tst     $FF93
        pshs    a
        lda     #$24
        sta     $FF9A
        puls    a
        rti

* 5, 6: the timer, a sample each time
ftms    tst     $FF93
        pshs    d,x
* samp: the sample (the same in every setup): a byte from the table
* to the DAC, the count. Entered with D, X stacked
samp    ldx     #stab
        ldb     sidx
        lda     b,x
        sta     $FF20
        incb
        stb     sidx
        ldx     scnt
        leax    1,x
        stx     scnt
        puls    d,x
        rti

* 0: no FIRQ (never comes)
fnone   tst     $FF93
        rti

vecs    fdb     fnone,fhb,fhb2,fhb2,ftm1,ftms,ftms
f93     fcb     $00,$10,$10,$10,$20,$20,$20     $FF93 per setup

*************************************************************
* calib: lines in a timer period of reload 10, less 11: 0 on the
* 1987 GIME's count, 1 on the 1986's (as lib/split.asm's ss_calib)
*************************************************************
calib   lda     #$30
        sta     $FF93
        ldd     #10
        stb     $FF95
        sta     $FF94
        lda     $FF93
cb1     sync
        nop
        nop
        nop
        ldb     $FF93
        bitb    #$20
        beq     cb1
        clr     cald
cb2     sync
        nop
        nop
        nop
        ldb     $FF93
        inc     cald
        bitb    #$20
        beq     cb2
        clr     $FF93
        clr     $FF95
        clr     $FF94
        lda     $FF93
        lda     cald
        suba    #11
        cmpa    #1
        bls     cb3
        clra
cb3     sta     cald
        rts

*************************************************************
* show: a line per setup: name, loop count, samples, % of BASE
*************************************************************
show    clr     mode
        ldy     #SCR+160*3
        ldx     #hdr
        lbsr    puts
sh1     ldy     #SCR+160*4
        lda     mode
        ldb     #160
        mul
        leay    d,y
        lda     mode
        ldb     #9
        mul
        ldx     #names
        leax    d,x
        lbsr    puts
        lda     mode
        lsla
        lsla
        ldx     #res
        leax    a,x
        pshs    x
        ldd     ,x              the loop count
        leay    2*12,y
        lbsr    dec5
        puls    x
        pshs    x
        ldd     2,x             samples
        leay    2*3,y
        lbsr    dec5
        puls    x
        ldd     ,x              % of BASE, to 0.1: count*1000/base
        lbsr    permil
        leay    2*3,y
        lbsr    pct
        inc     mode
        lda     mode
        cmpa    #7
        blo     sh1
        ldy     #SCR+160*11
        ldx     #s_t87
        tst     cald
        beq     sh2
        ldx     #s_t86
sh2     lbra    puts

* permil: D = count; D = count*1000/base (base = res+0)
permil  std     mul1
        ldd     #1000
        std     mul2
        lbsr    mul16           q32 = mul1*mul2
        ldd     res
        std     dvs
        lbra    div32           D = q32 / dvs

* mul16: q32 = mul1 * mul2 (unsigned 16 x 16)
mul16   ldd     #0
        std     q32
        std     q32+2
        lda     mul1+1
        ldb     mul2+1
        mul
        std     q32+2
        lda     mul1
        ldb     mul2+1
        mul
        addd    q32+1
        std     q32+1
        bcc     mu1
        inc     q32
mu1     lda     mul1+1
        ldb     mul2
        mul
        addd    q32+1
        std     q32+1
        bcc     mu2
        inc     q32
mu2     lda     mul1
        ldb     mul2
        mul
        addd    q32
        std     q32
        rts

* div32: D = q32 / dvs (quotient fits 16 bits), shift and subtract
div32   ldd     #0
        std     rem
        ldb     #32
        stb     dcnt
dv1     lsl     q32+3
        rol     q32+2
        rol     q32+1
        rol     q32
        rol     rem+1
        rol     rem
        bcs     dv3             (the remainder past 16 bits: subtract)
        ldd     rem
        subd    dvs
        bcs     dv2
        bra     dv4
dv3     ldd     rem
        subd    dvs
dv4     std     rem
        inc     q32+3
dv2     dec     dcnt
        bne     dv1
        ldd     q32+2
        rts

* pct: D = per mille; "nnn.n%" at Y
pct     pshs    d
        ldx     #0              tenths: D / 10
pc1     subd    #10
        bcs     pc2
        leax    1,x
        bra     pc1
pc2     addd    #10
        pshs    b               the tenth
        tfr     x,d
        lbsr    dec3
        lda     #'.
        lbsr    putc
        puls    a
        adda    #'0
        lbsr    putc
        lda     #'%
        lbsr    putc
        puls    d,pc

* dec5: D as 5 digits at Y; dec3: 3 digits (D < 1000)
dec5    ldx     #p10
        bra     dc0
dec3    ldx     #p10+4
dc0     pshs    d
dc1     lda     #'0-1
        sta     dch
        puls    d
dc2     inc     dch
        subd    ,x
        bcc     dc2
        addd    ,x++
        pshs    d
        lda     dch
        bsr     putc
        cmpx    #p10+10
        blo     dc1
        puls    d,pc
p10     fdb     10000,1000,100,10,1

* putc: A at Y (white on black), Y on; puts: string X at Y
putc    ldb     #$38
        std     ,y++
        rts
puts    lda     ,x+
        beq     pu1
        bsr     putc
        bra     puts
pu1     rts

* cls: the screen blank
cls     ldx     #SCR
        ldd     #$2038
cl1     std     ,x++
        cmpx    #SCR+160*25
        blo     cl1
        rts

title   fcc     "FIRQ COST: CPU LEFT FOR THE PROGRAM, 30 FRAMES EACH"
        fcb     0
hdr     fcc     "SETUP               LOOPS   SAMPS   LEFT"
        fcb     0
names   fcc     "0 BASE  "
        fcb     0
        fcc     "1 HB    "
        fcb     0
        fcc     "2 HB/2  "
        fcb     0
        fcc     "3 HB/4  "
        fcb     0
        fcc     "4 TM1   "
        fcb     0
        fcc     "5 TM/2  "
        fcb     0
        fcc     "6 TM/4  "
        fcb     0
s_t87   fcc     "TIMER COUNT: N+1 LINES (1987 GIME)"
        fcb     0
s_t86   fcc     "TIMER COUNT: N+2 LINES (1986 GIME)"
        fcb     0
done    fcc     "DONE"
        fcb     0

* the sample table: any bytes will do (the cost is the same)
stab    zmb     256

mode    rmb     1
sdivr   rmb     1
f93v    rmb     1
frm     rmb     1
tgt     rmb     1
ovf     rmb     1
lcnt    rmb     1
sdiv    rmb     1
sidx    rmb     1
cald    rmb     1
dch     rmb     1
dcnt    rmb     1
scnt    rmb     2
sc0     rmb     2
mul1    rmb     2
mul2    rmb     2
dvs     rmb     2
rem     rmb     2
q32     rmb     4
res     rmb     4*7
        end     start
