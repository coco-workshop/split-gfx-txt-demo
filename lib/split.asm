*************************************************************
* split.asm - CoCo 3 split screen: graphics above, GIME text
* (80 columns, attributes) below, in one picture.
* Part of split-gfx-txt-demo (lib/). Copyright (c) 2026 Daniel Spears.
* Licence: GPL-3.0-or-later
*
* Include this file in your program after setting the SS_
* settings you need (defaults below). It takes over the FIRQ
* (vector $FEF4) and the GIME timer, so the timer can't be used for
* anything else (e.g. sound); it does not touch $FF92 (the GIME IRQ
* sources) or the CPU's IRQ, so your program keeps those.
*
* Settings (define before the include; defaults in brackets). All
* are fixed when assembling. The picture is always 200 lines with
* 320 x 16-colour graphics (160 bytes a line) above the text: the
* setup checked on a real CoCo 3 with a GIME87. Text: 80 columns
* with attributes (40 columns left out: see README).
*   SS_SPLIT  graphics lines, 16-184, a multiple of 8      [128]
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
* - don't keep FIRQ masked for more than about 80 cycles (see the
*   FIRQ below);
* - don't write $FF93, $FF94, $FF95, $FF98, $FF99, $FEF4-$FEF6;
*   $FF91 is set to task 0, timer on the line clock (TINS 0);
* - run at 1.79 MHz ($FFD9).
*
* How it works: see README.md ("How the split works").
*************************************************************

        ifndef  SS_SPLIT
SS_SPLIT equ    128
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

SS_TROWS equ    (SS_LINES-SS_SPLIT)/8  text rows
SS_GFX  equ     (SS_GMODE*256)+SS_LPF+SS_GRES  $FF98/$FF99 graphics
SS_TLPR equ     $03                     $FF98: text, 8 lines per row
SS_TXM  equ     $0000+SS_LPF+$15        $FF98/$FF99 at the split: text,
*                                       1 line per row, 80 col, attributes
SS_TXF  equ     (SS_TLPR*256)+SS_LPF+$15  then mid-line: 8 lines per row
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
* $FF93 (timer + HBORD), polled through SYNC with FIRQ masked: each
* SYNC wakes on an HBORD (about 12 cycles before /HS; a line is about
* 114 cycles at 1.79 MHz) and $FF93 is read about 13 cycles later,
* the same point in every line, so a timer event is seen the same
* number of lines after it comes, each time, and the count between
* two is the period. (On the GIME87 tried: T87, and DIAG M1 = 11.)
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
* from $FF94/$FF95 and counts on, locked to the picture. Every period
* is 263 lines (a frame, measured on a GIME87 in every mode), so the
* event comes at the same line every frame. A period of p lines takes
* reload p - 1 - ss_cald. The first period is D + 263 (D = SS_D, the
* VBORD line to the split), so that its MSB (1) is the same as the
* later periods': after the start only the LSB is rewritten, and that
* is used from the next reload. On the GIME87 tried: restart from
* stopped, the LSB-alone write and the n+1 count all measured (DIAG
* M1-M4, 2026-12-14); the split right (2026-12-17).
*************************************************************
SsSetRl pshs    d
        ldd     #SS_D+262       first period: D + 263
        subb    ss_cald
        sbca    #0
        std     ss_f
        ldb     #(262&255)      later periods: 263 (MSB 1, as the first's)
        subb    ss_cald
        stb     ss_r
        puls    d,pc

*************************************************************
* SsStart: waits for VBORD (polled, interrupts masked), starts the
* timer (restart from stopped) and turns the library's FIRQs on
* (timer, VBORD). Unmask FIRQ afterwards. Takes up to a frame; the
* first split comes in the frame after.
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
        ldb     ss_r            later periods (LSB alone: no restart)
        stb     $FF95
        lda     #$28            timer + VBORD -> /FIRQ
        sta     $FF93
        puls    d,pc

*************************************************************
* The FIRQ. Stacks PC, CC; we save D.
*
* Timings in CPU cycles (1.79 MHz) from the /HS fall that starts a
* line; a line is about 114. In this 320-pixel mode the picture starts
* about 22 cycles after /HS and HBORD comes about 102 (12 before the
* next /HS): the GIME's dot timings in gime-data, 8 dots a cycle.
*
* Split: the timer event comes at the start of the last graphics
* line. Then:
* 1. HBORD on in $FF93, at least 34 cycles after the event: inside
*    this line's picture, before its HBORD. Enabled later, in the
*    border, HBORD fires at once (measured on a GIME87, gime-data);
*    the writes then still land before the next picture line (about
*    136) if HBORD goes on by about 117: that leaves about 80 cycles
*    for whatever holds the FIRQ up (the instruction it comes in,
*    an IRQ's entry, FIRQ masked).
* 2. SYNC to HBORD; one STD: text with 1 line per row. It ends about
*    4 cycles before the next /HS, in the border.
* 3. About 33 cycles into the first text line: 8 lines per row (one
*    STD, with the width). On the GIME87 tried, the step into the
*    first text row takes the lines per row in force somewhere
*    between about 13 and 21 cycles into that line (written at about
*    5 or 13: no step, the first text row shows the last graphics
*    line again; at about 21 or 33: right). So it goes in with 1
*    line per row and gets 8 after that. (Measured 2026-12-14; the
*    cycle figures are counted from the code, give or take 2 or 3
*    for the SYNC's wake.)
* 4. Clear HBORD and turn it off again.
* VBORD: graphics again for the next frame (any time in the border).
*************************************************************
ss_firq pshs    d               7
        ldb     $FF93           5  reading clears the flags
        bitb    #$20            2  timer?
        beq     ssf_vb          3
        lda     #$38            2  HBORD on (with timer, VBORD)
        sta     $FF93           5  (34 cycles at least after the event)
        pshs    b               (keep the flags for the VBORD test)
        ldd     #SS_TXM
        sync
        std     $FF98           text, 1 line per row, from the next line
        ldb     #4              2 + 20
        decb
        bne     *-1
        nop                     6
        nop
        nop
        ldd     #SS_TXF         3
        std     $FF98           6  8 lines per row: 37 after the first
        lda     $FF93           clear HBORD
        lda     #$28
        sta     $FF93           HBORD off
        puls    b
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
ss_r    rmb     1               later periods' reload LSB
ss_cald rmb     1
