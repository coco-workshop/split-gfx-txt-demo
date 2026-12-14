*************************************************************
* split.asm - CoCo 3 split screen: graphics above, GIME text
* (40 or 80 columns, attributes) below, in one picture.
* Part of split-gfx-txt-demo (lib/). Copyright (c) 2026 Daniel Spears.
* Licence: GPL-3.0-or-later
*
* Include this file in your program after setting the SS_
* settings you need (defaults below). It takes over the FIRQ
* (vector $FEF4) and the GIME timer; it does not touch $FF92 (the
* GIME IRQ sources) or the CPU's IRQ, so your program keeps those.
*
* Settings (define before the include; defaults in brackets). All
* are fixed when assembling. The picture is always 200 lines with
* 320 x 16-colour graphics (160 bytes a line) above the text: the
* setup checked on a real CoCo 3 with a GIME87.
*   SS_SPLIT  graphics lines, 16-184, a multiple of 8      [128]
*   SS_COLS   40 or 80 text columns (with attributes)       [80]
*   SS_TICK   0: the library owns the timer (one interrupt a
*             frame). N (3-255): shared, the timer ticks every N
*             lines and calls SS_HOOK on each tick            [0]
*   SS_HOOK   your routine for each tick (shared only). Called
*             from the FIRQ, interrupts masked; A and B are free,
*             keep every other register; keep it short
*   SS_TOFF   timer lines from VBORD to the split, less SS_SPLIT
*             [62: right on the GIME87 tried and in XRoar]
*
* Routines:
*   SsInit    A = the $FF90 value your program uses (FEN is added).
*             Call with interrupts masked, before SsStart. Measures
*             the timer type (1987 / 1986 GIME), installs the FIRQ.
*   SsStart   waits for VBORD (up to a frame), starts the timer and
*             enables the library's FIRQs. Then unmask FIRQ
*             (ANDCC #$BF) when you are ready.
*
* Variables you may read: ss_frame (16-bit frame count), ss_cald
* (0 = 1987 timer count, 1 = 1986).
*
* Rules for the rest of the program:
* - don't mask FIRQ for more than a few instructions;
* - no instruction longer than about 20 cycles (6809: none is);
* - don't write $FF93, $FF94, $FF95, $FF98, $FF99, $FEF4-$FEF6;
*   $FF91 is set to task 0, timer on the line clock (TINS 0);
* - run at 1.79 MHz ($FFD9).
*
* How it works: see README.md ("How the split works").
*************************************************************

        ifndef  SS_SPLIT
SS_SPLIT equ    128
        endc
        ifndef  SS_COLS
SS_COLS equ     80
        endc
        ifndef  SS_TICK
SS_TICK equ     0
        endc
        ifndef  SS_TOFF
SS_TOFF equ     62
        endc
SS_LINES equ    200             the only picture height supported (proven)
SS_LPF  equ     $20             $FF99 LPF bits: 200 lines
SS_GRES equ     $1E             320 pixels, 16 colours, 160 bytes a line
SS_GMODE equ    $80             $FF98: graphics, 1 line per row

        ifne    (SS_SPLIT%8)|(SS_SPLIT<16)|(SS_SPLIT>184)
        error   "SS_SPLIT must be 16-184 and a multiple of 8"
        endc
        ifne    (SS_COLS-80)*(SS_COLS-40)
        error   "SS_COLS must be 40 or 80"
        endc
        ifne    SS_TICK
        ifne    (SS_TICK<3)|(SS_TICK>255)
        error   "SS_TICK must be 0 or 3-255"
        endc
        endc

SS_TROWS equ    (SS_LINES-SS_SPLIT)/8  text rows
SS_GFX  equ     (SS_GMODE*256)+SS_LPF+SS_GRES  $FF98/$FF99 graphics
SS_TLPR equ     $03                     $FF98: text, 8 lines per row
* At the split the text goes in as 80 columns with 1 line per row,
* whatever SS_COLS: on a GIME87 the step to the next row at the
* switch takes the row length of the mode just written (40 columns:
* 80 bytes, half a graphics line). Mid-line in the first text line,
* one STD writes 8 lines per row ($FF98) and the real width ($FF99).
SS_TXM  equ     $0000+SS_LPF+$15        text, 1 line per row, 80 col, attr
        ifeq    SS_COLS-80
SS_TXF  equ     (SS_TLPR*256)+SS_LPF+$15  then: 8 lines per row, 80 col
        else
SS_TXF  equ     (SS_TLPR*256)+SS_LPF+$05  then: 8 lines per row, 40 col
        endc
SS_D    equ     SS_SPLIT+SS_TOFF+1      lines from the VBORD line's /HS
*                                       fall to the last graphics line's

*************************************************************
* SsInit: A = your $FF90 value. Interrupts masked.
*************************************************************
SsInit  ora     #$10            GIME FIRQ on (FEN)
        sta     $FF90
        clr     $FF91           task 0, timer on the line clock
        clr     $FF93
        lda     #$7E            FIRQ vector ($FFF6 -> $FEF4): JMP ss_firq
        sta     $FEF4
        ldx     #ss_firq
        stx     $FEF5
        clr     ss_frame
        clr     ss_frame+1
        ldd     #SS_GFX
        std     $FF98
        lbsr    ss_calib
        lbra    SsSetRl

* ss_calib: lines in one timer period of reload SS_CALR; ss_cald =
* that - (SS_CALR+1): 0 on the 1987 GIME, 1 on the 1986. Uses only
* $FF93 (timer + HBORD), polled through SYNC with FIRQ masked. Each
* SYNC wakes on an HBORD (6 cycles before /HS); $FF93 is read a few
* cycles after /HS, away from both events, and holds this line's
* HBORD and, if it came, the timer event at this /HS.
SS_CALR equ     10
ss_calib lda    #$30            timer + HBORD -> /FIRQ (masked: SYNC only)
        sta     $FF93
        ldd     #SS_CALR        free-running: LSB, then MSB (restarts)
        stb     $FF95
        sta     $FF94
        lda     $FF93
ssc1    sync                    to the first timer event
        nop
        nop
        nop
        ldb     $FF93
        bitb    #$20
        beq     ssc1
        clr     ss_cald
ssc2    sync                    count lines to the next one
        nop
        nop
        nop
        ldb     $FF93
        inc     ss_cald
        bitb    #$20
        beq     ssc2
        clr     $FF93
        clr     $FF95           stop the timer
        clr     $FF94
        lda     $FF93
        lda     ss_cald         lines in the period
        suba    #SS_CALR+1
        cmpa    #1
        bls     ssc3
        clra                    neither: assume the 1987 count
ssc3    sta     ss_cald
        rts

*************************************************************
* SsSetRl (internal, from SsInit): the timer values.
*
* The timer is restarted once, from stopped, in SsStart (at VBORD).
* After that it is never restarted: at each event it reloads itself
* from $FF94/$FF95 and counts on, locked to the picture. The program
* only rewrites the LSB, which is used from the next reload (a period
* of p lines takes reload p - 1 - ss_cald). On the GIME87 tried:
* restart from stopped, the LSB-alone write and the n+1 count all
* measured (DIAG M1-M4, 2026-12-14).
*
* Owned: every period 263 lines (a frame, measured on a GIME87 in
* every mode), so the event comes at the same line every frame. The
* first period is D + 263 (D = SS_D, VBORD line to the split), so
* its MSB (1) is the same as the later periods': only the LSB is
* rewritten after the start.
* Shared: periods P1, then N (SS_TICK) up to the split: k ticks a
* frame, P1 + (k-1)N = 263, P1 = 263 mod N (raised by N if under 3).
* The LSB for P1 is written at the tick before the split (so the
* reload at the split takes it), the LSB for N at the split.
*************************************************************
SsSetRl pshs    d
        ifeq    SS_TICK
        ldd     #SS_D+262       first period: D + 263
        subb    ss_cald
        sbca    #0
        std     ss_f
        ldb     #(262&255)      later periods: 263 (MSB 1, as the first's)
        subb    ss_cald
        stb     ss_r
        else
        ldd     #SS_D-1         first period: D (MSB 0)
        subb    ss_cald
        sbca    #0
        std     ss_f
        ldb     #SS_TICK-1      N
        subb    ss_cald
        stb     ss_r
        ldd     #263            P1 = 263 mod N, k = (263 - P1) / N + 1
        clr     ss_k
ssp1    cmpd    #SS_TICK
        blo     ssp2
        subd    #SS_TICK
        inc     ss_k
        bra     ssp1
ssp2    cmpb    #3
        bhs     ssp3
        addb    #SS_TICK
        dec     ss_k
ssp3    decb                    P1 - 1 - cald
        subb    ss_cald
        stb     ss_p1
        inc     ss_k
        endc
        puls    d,pc

*************************************************************
* SsStart: waits for VBORD (polled, interrupts masked), starts the
* timer (restart from stopped) and turns the library's FIRQs on
* (timer, VBORD). Unmask FIRQ afterwards. Takes up to a frame.
*************************************************************
SsStart pshs    d
        lda     #$08            VBORD only (SYNC wakes on it; other
        sta     $FF93           interrupt lines may wake it too)
        lda     $FF93
sss1    sync
        ldb     $FF93
        bitb    #$08
        beq     sss1
        ldd     ss_f            restart in the VBORD line: LSB, then MSB
        stb     $FF95
        sta     $FF94
        ifeq    SS_TICK
        ldb     ss_r            later periods (LSB alone: no restart)
        stb     $FF95
        else
        ldb     ss_p1           the period after the first split
        stb     $FF95
        lda     #1
        sta     ss_cnt          the first event is the split
        endc
        lda     #$28            timer + VBORD -> /FIRQ
        sta     $FF93
        puls    d,pc

*************************************************************
* The FIRQ. Stacks PC, CC; we save D.
*
* Split: the timer event comes at the /HS fall that starts the last
* graphics line. Then:
* 1. HBORD on in $FF93. We are at least 34 cycles past /HS, inside
*    this line's picture (it starts 11 cycles after /HS); HBORD
*    comes at 51. If we are later than that, HBORD (a level in the
*    border) fires at once, still in the border, so the writes still
*    land before the next picture line (about 68 cycles after /HS).
* 2. SYNC to HBORD; one STD: text with 1 line per row.
* 3. Clear HBORD and turn it off again.
* 4. About 40 cycles into the first text line: 8 lines per row and
*    the real width, in one STD. (On a GIME87, writing 8 lines per row
*    at the switch makes the first text row show the last graphics
*    line again: the address does not move on; and with 40 columns
*    written at the switch, the first row starts half way through the
*    last graphics line. Seen on hardware 2026-12-14.)
* VBORD: graphics again for the next frame (any time in the border).
*************************************************************
ss_firq pshs    d               7
        ldb     $FF93           5  reading clears the flags
        bitb    #$20            2  timer?
        beq     ssf_vb          3
        ifne    SS_TICK
        dec     ss_cnt          7
        beq     ssf_sp          3
        lda     ss_cnt
        cmpa    #1              the next event is the split: the reload
        bne     ssf_hk          there must give P1
        lda     ss_p1
        sta     $FF95
        bra     ssf_hk
        endc
ssf_sp  lda     #$38            2  HBORD on (with timer, VBORD)
        sta     $FF93           5
        pshs    b               (keep the flags for the VBORD test)
        ldd     #SS_TXM
        sync
        std     $FF98           text, 1 line per row, from the next line
*                                  (ends about 3 cycles after /HS)
        ifndef  SS_TXW
SS_TXW  equ     28              padding before the next write, in cycles
        endc
        ifeq    SS_TXW-8
        nop
        nop
        nop
        nop
        endc
        ifeq    SS_TXW-16
        ldb     #2              2 + 10
        decb
        bne     *-1
        nop
        nop
        endc
        ifeq    SS_TXW-28
        ldb     #4              2 + 20
        decb
        bne     *-1
        nop
        nop
        nop
        endc
        ifne    SS_TXW*(SS_TXW-8)*(SS_TXW-16)*(SS_TXW-28)
        error   "SS_TXW must be 0, 8, 16 or 28"
        endc
        ifdef   SS_WEARLY       (test: the width alone first, LPR 8 later)
        lda     #SS_TXF&255
        sta     $FF99           5  the real width: SS_WEARLY cycles in
        ldb     #4              2 + 20
        decb
        bne     *-1
        nop
        nop
        nop
        nop
        lda     #SS_TLPR
        sta     $FF98           8 lines per row, about 40 cycles in
        else
        ldd     #SS_TXF         3
        std     $FF98           6  8 lines per row, width: 12 + SS_TXW
        endc
        lda     $FF93           clear HBORD
        lda     #$28
        sta     $FF93           HBORD off
        ifne    SS_TICK
        ldb     ss_r            later periods: N (LSB alone)
        stb     $FF95
        lda     ss_k
        sta     ss_cnt
        endc
        puls    b
        ifne    SS_TICK
ssf_hk  pshs    b
        jsr     SS_HOOK
        puls    b
        endc
ssf_vb  bitb    #$08            VBORD?
        beq     ssf_x
        ldd     #SS_GFX         graphics for the next frame
        std     $FF98
        ldd     ss_frame
        addd    #1
        std     ss_frame
ssf_x   puls    d
        rti

*************************************************************
* variables
*************************************************************
ss_frame rmb    2
ss_f    rmb     2               first period's reload
ss_r    rmb     1               later periods' reload LSB (owned 263, shared N)
ss_cald rmb     1
        ifne    SS_TICK
ss_cnt  rmb     1               ticks to the split
ss_k    rmb     1               ticks a frame
ss_p1   rmb     1               P1's reload LSB
        endc
