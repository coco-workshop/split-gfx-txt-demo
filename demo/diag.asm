*************************************************************
* diag.asm - timer measurements for the split (test build DIAG).
* Copyright (c) 2026 Daniel Spears. Licence: GPL-3.0-or-later
* Interrupts masked; $FF93 = timer + HBORD, polled through SYNC.
* Each count is the number of lines from the line of the restart
* to the timer event. Each SYNC wakes on an HBORD, about 12 cycles
* before /HS (a line is about 114 cycles at 1.79 MHz); $FF93 is read
* about 13 cycles after the wake, the same point in every line.
* Restart points below are counted from the code, in cycles after
* /HS, give or take 2 or 3 for the SYNC's wake.
*   M1  free-running reload 10: lines in a period
*   M2  restart (LSB, then MSB) about 25 cycles into a line, reload 20
*   M3  the same, about 1 cycle into the line
*   M4  as M2, then the LSB alone rewritten to 5: three periods
*   M5  timer running (reload 20); in the line of an event, about
*       26 cycles in, restart with 30: the next two periods
*   M6  the schedule of the shared-timer mode tried before v0.2.0
*       (now removed), polled: ticks of 4 lines, 66 a "frame" (one
*       period of 3), the LSB rewritten at the same ticks; 256 periods
*       counted. Shown: how many were 3 lines, 4 lines, and anything
*       else, then the first odd one's length and its index (0-255)
* XRoar 1.13.1 (1987 GIME) gives 11, 21, 21, 21 6 6, 31 31,
* M6: 5 251 0 0 0 (the first two periods are 3 lines here).
* On a GIME87 (2026-12-14): M1-M5 the same as XRoar.
*************************************************************
dgrun   lda     #$30
        sta     $FF93
        clr     $FF95
        clr     $FF94           timer stopped
        lda     $FF93
* M1
        ldd     #10
        stb     $FF95
        sta     $FF94
        lda     $FF93
dg1     sync                    to an event
        nop
        nop
        nop
        ldb     $FF93
        bitb    #$20
        beq     dg1
        lbsr    dgcnt
        sta     dres
* M2
        lbsr    dgstop
        sync                    HBORD (about 12 cycles before /HS)
        ldd     #20
        stb     $FF95
        nop                     11 nops: 22 cycles
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        sta     $FF94           about 25 cycles after /HS
        lda     $FF93
        lbsr    dgcnt
        sta     dres+1
* M3
        lbsr    dgstop
        sync
        ldd     #20
        stb     $FF95
        sta     $FF94           about 1 cycle after /HS
        lda     $FF93
        lbsr    dgcnt
        sta     dres+2
* M4
        lbsr    dgstop
        sync
        ldd     #20
        stb     $FF95
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        sta     $FF94
        ldb     #5
        stb     $FF95           LSB alone
        lda     $FF93
        lbsr    dgcnt
        sta     dres+3
        lbsr    dgcnt
        sta     dres+4
        lbsr    dgcnt
        sta     dres+5
* M5
        lbsr    dgstop
        ldd     #20
        stb     $FF95
        sta     $FF94           running
        lda     $FF93
dg5     sync                    to an event (read about 1 cycle after /HS)
        nop
        nop
        nop
        ldb     $FF93
        bitb    #$20
        beq     dg5
        ldd     #30             about 4 cycles after /HS here
        stb     $FF95           +9
        nop
        nop
        nop
        nop
        nop
        nop                     +21
        sta     $FF94           about 26 cycles after /HS: restart
        lbsr    dgcnt
        sta     dres+6
        lbsr    dgcnt
        sta     dres+7
* M6
        lbsr    dgstop
        clr     m6n3
        clr     m6n4
        clr     m6no
        clr     m6ol
        clr     m6oi
        ldd     #3              N = 4 lines (reload 3), restart from stopped
        stb     $FF95
        sta     $FF94
        ldb     #2              P1 = 3 lines (reload 2) at the next reload,
        stb     $FF95           as SsStart: the first event is the "split"
        lda     #1
        sta     m6c
        lda     $FF93
        clr     m6i
        lbsr    dgcnt           to the first event (its length not counted)
dg6     lbsr    dgcnt           A = lines in this period
        cmpa    #3
        bne     dg6a
        inc     m6n3
        bra     dg6c
dg6a    cmpa    #4
        bne     dg6b
        inc     m6n4
        bra     dg6c
dg6b    inc     m6no
        tst     m6ol
        bne     dg6c
        sta     m6ol
        ldb     m6i
        stb     m6oi
dg6c    dec     m6c             the handler's schedule: at the event
        bne     dg6d            ending the count, LSB = N
        ldb     #3
        stb     $FF95
        lda     #66
        sta     m6c
        bra     dg6e
dg6d    lda     m6c
        cmpa    #1              one before: LSB = P1
        bne     dg6e
        ldb     #2
        stb     $FF95
dg6e    inc     m6i             256 periods
        lbne    dg6
        lda     m6n3
        sta     dres+8
        lda     m6n4
        sta     dres+9
        lda     m6no
        sta     dres+10
        lda     m6ol
        sta     dres+11
        lda     m6oi
        sta     dres+12
        lbsr    dgstop
        clr     $FF93
        lda     $FF93
        rts
m6c     rmb     1
m6i     rmb     1
m6n3    rmb     1
m6n4    rmb     1
m6no    rmb     1
m6ol    rmb     1
m6oi    rmb     1

* dgstop: timer stopped, flags cleared, the next SYNC wakes on HBORD
dgstop  clr     $FF95
        clr     $FF94
        lda     $FF93
        sync                    an HBORD
        nop
        nop
        nop
        lda     $FF93           clear it (about 1 cycle after /HS)
        rts

* dgcnt: A = lines to the next timer event (255 = none in 255)
dgcnt   clra
dgc1    sync
        nop
        nop
        nop
        ldb     $FF93
        inca
        beq     dgc9
        bitb    #$20
        beq     dgc1
        rts
dgc9    deca
        rts

dres    rmb     13

dgshow  ldx     #dgt1
        lbsr    TxPuts
        ldu     #dres
        ldb     #13
dgs1    pshs    b
        lda     #$20
        lbsr    TxPutc
        ldb     ,u+
        clra
        lbsr    TxDec
        puls    b
        decb
        cmpb    #5
        bne     dgs2
        pshs    b
        ldx     #dgt3
        lbsr    TxPuts
        puls    b
dgs2    tstb
        bne     dgs1
        lda     #13
        lbsr    TxPutc
        ldx     #dgt2
        lbra    TxPuts
dgt1    fcc     "DIAG M1-M5:"
        fcb     0
dgt3    fcc     "  M6:"
        fcb     0
dgt2    fcc     "XRoar:       11 21 21 21 6 6 31 31  M6: 5 251 0 0 0"
        fcb     13,0
