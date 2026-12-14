*************************************************************
* diag.asm - timer measurements for the split (test build DIAG).
* Copyright (c) 2026 Daniel Spears. Licence: GPL-3.0-or-later
* Interrupts masked; $FF93 = timer + HBORD, polled through SYNC.
* Each count is the number of lines from the line of the restart
* to the timer event (an event at the /HS fall that starts line
* L+m counts m). Reads of $FF93 come about 8 cycles after /HS.
*   M1  free-running reload 10: lines in a period
*   M2  restart (LSB, then MSB) about 31 cycles into a line, reload 20
*   M3  the same, about 9 cycles into the line
*   M4  as M2, then the LSB alone rewritten to 5: three periods
*   M5  timer running (reload 20); in the line of an event, about
*       31 cycles in, restart with 30: the next two periods
* XRoar 1.13.1 (1987 GIME) gives 11, 21, 21, 21 6 6, 31 31.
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
        sync                    HBORD (about 6 cycles before /HS)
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
        sta     $FF94           about 31 cycles after /HS
        lda     $FF93
        lbsr    dgcnt
        sta     dres+1
* M3
        lbsr    dgstop
        sync
        ldd     #20
        stb     $FF95
        sta     $FF94           about 9 cycles after /HS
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
dg5     sync                    to an event (read about 8 cycles after /HS)
        nop
        nop
        nop
        ldb     $FF93
        bitb    #$20
        beq     dg5
        ldd     #30             about 13 cycles after /HS here
        stb     $FF95           +18
        nop
        nop
        nop
        nop
        nop
        nop                     +30
        sta     $FF94           about 35 cycles after /HS: restart
        lbsr    dgcnt
        sta     dres+6
        lbsr    dgcnt
        sta     dres+7
        lbsr    dgstop
        clr     $FF93
        lda     $FF93
        rts

* dgstop: timer stopped, flags cleared, the next SYNC wakes on HBORD
dgstop  clr     $FF95
        clr     $FF94
        lda     $FF93
        sync                    an HBORD
        nop
        nop
        nop
        lda     $FF93           clear it (8 cycles after /HS)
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

dres    rmb     8

dgshow  ldx     #dgt1
        lbsr    TxPuts
        ldu     #dres
        ldb     #8
dgs1    pshs    b
        lda     #$20
        lbsr    TxPutc
        ldb     ,u+
        clra
        lbsr    TxDec
        puls    b
        decb
        bne     dgs1
        lda     #13
        lbsr    TxPutc
        ldx     #dgt2
        lbra    TxPuts
dgt1    fcc     "DIAG M1 M2 M3 M4abc M5ab:"
        fcb     0
dgt2    fcc     "XRoar gives:  11 21 21 21 6 6 31 31"
        fcb     13,0
