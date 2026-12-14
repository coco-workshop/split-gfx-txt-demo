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
        ifeq    SS_COLS-80
SS_TXM  equ     $0000+SS_LPF+$15        text, 1 line per row, 80 col, attr
        else
SS_TXM  equ     $0000+SS_LPF+$05        text, 1 line per row, 40 col, attr
        endc
SS_TLPR equ     $03                     $FF98: text, 8 lines per row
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
* Two restarts, each from a known point:
* - start (SsStart, at VBORD): the first split comes D = SS_D lines
*   on (the /HS fall that starts the last graphics line);
* - every split (mid-line in the first text line, after the HBORD
*   SYNC, so its timing doesn't depend on when the FIRQ began):
*   the next comes 262 lines on (a frame is 263 lines, measured on
*   a GIME87 in every mode; the restart is in the line after).
* A period of p lines takes reload p - 1 - ss_cald.
* Owned: one period, p. Shared: a first period P0 (so a tick lands
* on the split line), then SS_TICK: P0 = ((p-1) mod N) + 1, raised
* by N if under 3; the split is tick k = (p - P0) / N + 1.
*************************************************************
SsSetRl pshs    d,x
        ldd     #SS_D
        ldx     #ss_st          start values
        lbsr    ss_per
        ldd     #262
        ldx     #ss_sp          values after each split
        lbsr    ss_per
        ifne    SS_TICK
        ldb     #SS_TICK-1      later periods' reload (LSB)
        subb    ss_cald
        stb     ss_nrl
        endc
        puls    d,x,pc

* ss_per: D = lines to the split; X -> reload (2 bytes), ticks (1)
ss_per
        ifeq    SS_TICK
        subd    #1
        subb    ss_cald
        sbca    #0
        std     ,x
        rts
        else
        pshs    d
        subd    #1
        clr     2,x
ssp1    cmpd    #SS_TICK        (p-1) mod N, counting (p-1) div N
        blo     ssp2
        subd    #SS_TICK
        inc     2,x
        bra     ssp1
ssp2    addd    #1              P0
        cmpd    #3
        bhs     ssp3
        addd    #SS_TICK
        dec     2,x
ssp3    inc     2,x             ticks to the split, the split included
        subd    #1
        subb    ss_cald
        sbca    #0
        std     ,x              first period's reload
        puls    d,pc
        endc

*************************************************************
* SsStart: waits for VBORD (polled, interrupts masked), starts the
* timer for the first split, and turns the library's FIRQs on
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
        ldd     ss_st           restart in the VBORD line: LSB, then MSB
        stb     $FF95
        sta     $FF94
        ifne    SS_TICK
        ldb     ss_nrl
        stb     $FF95           later periods (LSB only: no restart)
        lda     ss_st+2
        sta     ss_cnt
        endc
        ifdef   SS_T_HB92       (test build: HBORD always on in $FF92)
        lda     #$10
        sta     $FF92
        lda     $FF92
        endc
        lda     #$28            timer + VBORD -> /FIRQ
        sta     $FF93
        puls    d,pc

*************************************************************
* The FIRQ. Stacks PC, CC; we save D.
*
* Split tick: the timer event comes at the /HS fall that starts the
* last graphics line. Then:
* 1. HBORD on in $FF93. We are at least 34 cycles past /HS, inside
*    this line's picture (it starts 11 cycles after /HS); HBORD
*    comes at 51. If we are later than that, HBORD (a level in the
*    border) fires at once, still in the border, so the writes still
*    land before the next picture line (about 68 cycles after /HS).
* 2. SYNC to HBORD; one STD: text with 1 line per row. It ends
*    about 3 cycles after the next /HS (the first text line's).
* 3. Clear HBORD and turn it off again.
* 4. Restart the timer for the next frame's split, about 30 cycles
*    into the first text line: a known point, whenever the FIRQ began.
* 5. About 37 cycles into that line: 8 lines per row. (On a GIME87,
*    writing 8 lines per row at the switch makes the first text row
*    show the last graphics line again: the address does not move
*    on. Measured 2026-12-14.)
* VBORD: graphics again for the next frame (any time in the border).
*************************************************************
ss_firq pshs    d               7
        ldb     $FF93           5  reading clears the flags
        bitb    #$20            2  timer?
        beq     ssf_vb          3
        ifne    SS_TICK
        dec     ss_cnt          7
        bne     ssf_hk          3
        endc
        ifdef   SS_T_HB92       (test build: v0.1's way, HBORD in $FF92)
        lda     $FF92           clear the HBORD flag from the line before
        pshs    b
        ldd     #SS_TXM
        sync
        std     $FF98
        lda     $FF92
        nop
        nop
        nop
        nop
        else
        lda     #$38            2  HBORD on (with timer, VBORD)
        sta     $FF93           5
        pshs    b               (keep the flags for the VBORD test)
        ldd     #SS_TXM
        sync
        std     $FF98           text, 1 line per row, from the next line
        lda     $FF93           5  clear HBORD        (+8 after /HS)
        lda     #$28            2
        sta     $FF93           5  HBORD off           (+15)
        endc
        ifdef   SS_T_VBRST      (test build: restart at VBORD, as v0.1)
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        else
        ldd     ss_sp           6  restart: LSB, then MSB
        stb     $FF95           5
        sta     $FF94           5                      (+31)
        endc
        lda     #SS_TLPR        2
        sta     $FF98           5  8 lines per row     (+38)
        ifne    SS_TICK
        ldb     ss_nrl          later periods (LSB only)
        stb     $FF95
        lda     ss_sp+2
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
        ifdef   SS_T_VBRST
        ldd     ss_st
        stb     $FF95
        sta     $FF94
        endc
        ldd     ss_frame
        addd    #1
        std     ss_frame
ssf_x   puls    d
        rti

*************************************************************
* variables
*************************************************************
ss_frame rmb    2
ss_st   rmb     3               start: reload, ticks
ss_sp   rmb     3               after each split: reload, ticks
ss_cald rmb     1
        ifne    SS_TICK
ss_cnt  rmb     1
ss_nrl  rmb     1
        endc
