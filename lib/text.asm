*************************************************************
* text.asm - console routines for the text area of split.asm.
* Part of split-gfx-txt-demo (lib/). Copyright (c) 2026 Daniel Spears.
* Licence: GPL-3.0-or-later
*
* Settings (define before the include):
*   SS_TXT    CPU address of the text area (the bytes right after
*             the last graphics line, as your MMU maps them)
*   SS_TXT2   the same for a second screen buffer, if you flip
*             between two (set SS_NBUF equ 2); text goes to both
*   SS_NBUF   1 or 2                                          [1]
* The text area: SS_TROWS rows, numbered 0.. from the split down,
* each 160 bytes in 80 columns and 80 in 40 (the GIME reads them
* back to back). Reserve SS_TROWS*160 bytes.
* last row is only partly shown; the default window leaves it out.
*
* Character cells are 2 bytes: character, attribute. Attribute:
* bit 7 blink, bit 6 underline, bits 5-3 foreground (palette 8-15),
* bits 2-0 background (palette 0-7). So the text shares the
* graphics' 16 palette registers.
*
* Routines (registers not named are kept; all keep U, Y, DP):
*   TxCls     clear the whole text area, cursor to the window's top
*   TxWin     A = first row, B = last row + 1 of the console window
*             (where TxPutc writes and scrolls); default: all rows
*   TxAt      A = row, B = column (anywhere in the text area)
*   TxAttr    A = attribute for what follows
*   TxPutc    A = character; 13 = new line, 8 = backspace
*   TxPuts    X = zero-terminated string (X ends past the zero)
*   TxHex2    A as 2 hex digits; TxHex4: D as 4
*   TxDec     D as decimal, no leading zeros
*   TxScroll  scroll the console window up one row
*   TxCurOn / TxCurOff   show / hide the cursor (blink + underline)
*************************************************************

        ifndef  SS_NBUF
SS_NBUF equ     1
        endc

* TxCls: every row blank (spaces in the current attribute)
TxCls   pshs    d,x
        lda     #$20
        ldb     tx_attr
        ldx     #SS_TXT
txc1    std     ,x++
        cmpx    #SS_TXT+SS_TROWS*160
        bne     txc1
        ifeq    SS_NBUF-2
        ldx     #SS_TXT2
txc2    std     ,x++
        cmpx    #SS_TXT2+SS_TROWS*160
        bne     txc2
        endc
        lda     tx_top
        sta     tx_row
        clr     tx_col
        puls    d,x
        lbra    tx_cur

TxWin   sta     tx_top
        stb     tx_bot
        sta     tx_row
        clr     tx_col
        rts

TxAt    pshs    a
        lbsr    tx_uncur
        puls    a
        sta     tx_row
        stb     tx_col
        lbra    tx_cur

TxAttr  sta     tx_attr
        rts

TxCurOn pshs    a
        lda     #1
        sta     tx_con
        puls    a
        lbra    tx_cur
TxCurOff lbsr   tx_uncur
        clr     tx_con
        rts

* tx_off: D = offset of the cursor cell (row * row bytes + col * 2)
tx_off  lda     tx_row
        ldb     tx_rowb
        mul
        addb    tx_col
        adca    #0
        addb    tx_col
        adca    #0
        rts

* tx_put: write A (char), B (attr) at offset X in every buffer
tx_put  std     SS_TXT,x
        ifeq    SS_NBUF-2
        std     SS_TXT2,x
        endc
        rts

* cursor: shown as the cell's attribute with blink + underline
tx_cur  pshs    d,x
        tst     tx_con
        beq     txcu9
        lbsr    tx_off
        tfr     d,x
        lda     SS_TXT,x
        ldb     tx_attr
        orb     #$C0
        lbsr    tx_put
txcu9   puls    d,x,pc
tx_uncur pshs   d,x
        tst     tx_con
        beq     txuc9
        lbsr    tx_off
        tfr     d,x
        lda     SS_TXT,x
        ldb     tx_attr
        lbsr    tx_put
txuc9   puls    d,x,pc

TxPutc  pshs    d,x
        lbsr    tx_uncur
        lda     ,s
        cmpa    #13
        beq     txp_nl
        cmpa    #8
        beq     txp_bs
        lbsr    tx_off
        tfr     d,x
        lda     ,s
        ldb     tx_attr
        lbsr    tx_put
        inc     tx_col
        lda     tx_col
        cmpa    tx_cols
        blo     txp_x
txp_nl  clr     tx_col
        lda     tx_row
        inca
        cmpa    tx_bot
        blo     txp_r
        lbsr    TxScroll
        lda     tx_bot
        deca
txp_r   sta     tx_row
txp_x   lbsr    tx_cur
        puls    d,x,pc
txp_bs  lda     tx_col
        beq     txp_x
        dec     tx_col
        lbsr    tx_off
        tfr     d,x
        lda     #$20
        ldb     tx_attr
        lbsr    tx_put
        bra     txp_x

* TxScroll: rows tx_top+1..tx_bot-1 up one, the last blanked.
* A 16-bit copy: about 8 cycles a byte.
TxScroll pshs   d,x,y,u
        lda     tx_top
        ldb     tx_rowb
        mul
        std     tx_tmp          offset of the top row
        lda     tx_bot
        suba    tx_top
        deca                    rows to move
        beq     txs3
        ldb     tx_rowb
        mul
        tfr     d,y             bytes (even)
        ldu     tx_tmp
        leau    SS_TXT,u        destination
        tfr     u,x             source: one row down
        ldb     tx_rowb
        abx
        pshs    y
txs1    ldd     ,x++
        std     ,u++
        leay    -2,y
        bne     txs1
        puls    y
        ifeq    SS_NBUF-2
        ldu     tx_tmp
        leau    SS_TXT2,u
        tfr     u,x
        ldb     tx_rowb
        abx
txs2    ldd     ,x++
        std     ,u++
        leay    -2,y
        bne     txs2
        endc
txs3    lda     tx_bot          blank the last row
        deca
        ldb     tx_rowb
        mul
        tfr     d,x
        ldb     tx_cols
        clra
        tfr     d,y             Y = columns
        lda     #$20
        ldb     tx_attr
txs4    lbsr    tx_put
        leax    2,x
        leay    -1,y
        bne     txs4
        puls    d,x,y,u,pc

TxPuts  lda     ,x+
        beq     txps9
        lbsr    TxPutc
        bra     TxPuts
txps9   rts

TxHex4  pshs    b
        lbsr    TxHex2
        puls    a
TxHex2  pshs    a
        lsra
        lsra
        lsra
        lsra
        lbsr    txh1
        puls    a
        anda    #$0F
txh1    adda    #'0
        cmpa    #'9
        bls     txh2
        adda    #7
txh2    lbra    TxPutc

* TxDec: D (0-65535) in decimal, no leading zeros
TxDec   pshs    d,x
        ldx     #txd_t
        clr     tx_lead
txd1    clr     tx_dig
txd2    cmpd    ,x              subtract this power of ten while we can
        blo     txd3
        subd    ,x
        inc     tx_dig
        bra     txd2
txd3    pshs    d
        lda     tx_dig
        bne     txd4
        tst     tx_lead
        bne     txd4
        cmpx    #txd_t+8        always print the last digit
        bne     txd5
txd4    inc     tx_lead
        adda    #'0
        lbsr    TxPutc
txd5    puls    d
        leax    2,x
        cmpx    #txd_t+10
        bne     txd1
        puls    d,x,pc
txd_t   fdb     10000,1000,100,10,1

*************************************************************
* variables
*************************************************************
tx_cols fcb     SS_COLS
tx_rowb fcb     SS_COLS*2
tx_row  fcb     0
tx_col  fcb     0
tx_attr fcb     $08             white (palette 9) on palette 0
tx_top  fcb     0
tx_bot  fcb     SS_TROWS
tx_tmp  rmb     2
tx_con  fcb     0
tx_lead rmb     1
tx_dig  rmb     1
