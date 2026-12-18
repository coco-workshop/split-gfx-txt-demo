# Changelog

## Unreleased

- `bench/firqcost.asm`: how much CPU time is left under HBORD-every-line timing against the GIME timer, for the split
  alone and with a sample every 2 or 4 lines. Results so far from XRoar, in [bench/README.md](bench/README.md).

## v0.2.1 (2026-12-17)

- Docs: a 14-second video of the demo in XRoar ([docs/demo-xroar-gime87.mp4](docs/demo-xroar-gime87.mp4)), linked from the
  README. No change to the code or the release files (rebuilt: the same bytes).

## v0.2.0 (2026-12-17)

- Repository renamed split-gfx-txt-demo; the split is now reusable source: `lib/split.asm` (the split) and
  `lib/text.asm` (a text console), included by the demo (`demo/demo.asm`).
- Settings fixed when assembling: `SS_SPLIT`, `SS_TOFF`. 200 lines with 320 x 16-colour graphics and 80-column
  text only (the setup checked on hardware). The F1 40/80 switch and the UP/DOWN split adjust are gone.
- The library owns the GIME timer. A mode sharing it with the program (for sound) was tried and left out: on a
  GIME87 it split a tick early now and then. That work is on the branch `shared-timer-wip`.
- The library uses only $FF93 for its interrupts (HBORD is turned on just for the split), so programs keep $FF92
  and the IRQ. The timer-type check uses only $FF93 too.
- The timer is restarted only once, from stopped, at a polled VBORD in `SsStart`; after that it reloads itself
  every 263 lines (one frame) and only its low byte is rewritten. VBORD only puts the graphics mode back.
  Restarting at each split while the timer ran (test build B4) worked in XRoar but lost the split on a GIME87;
  why is not known. Found with test builds B1-B4 on the hardware, each adding one change.
- 40 columns dropped. On a GIME87 the step into the first text row takes the lines per row and the row length in
  force between about 13 and 21 cycles into that line (test builds on the hardware), so in 40 columns either the
  first text row repeats half the last graphics line or its top pixel row is drawn at 80-column width. 8 lines per
  row is written about 33 cycles into the first text line (right on the GIME87; at about 5 it wasn't).
- Cycle figures in the comments and README corrected: a line is about 114 CPU cycles at 1.79 MHz (they had used
  57). The code was not affected; the margins for a held-up FIRQ are larger than stated before (about 80 cycles).
- DIAG: timer measurements M1-M6 shown on screen. On the GIME87 M1-M5 gave the same as XRoar (restart from stopped,
  low byte alone, n+1 count, restart of a running timer).
- Console: `TxCls`, `TxWin`, `TxAt`, `TxAttr`, `TxPutc`, `TxPuts`, `TxHex2`, `TxHex4`, `TxDec`, `TxScroll`
  (16-bit copy), cursor on/off; one or two screen buffers (two not tested).
- Demo: the band colours come from a table and the status line rewrites only its numbers each frame: the ball
  slowed near the bottom of the graphics area (seen on hardware) because the main loop no longer fitted in a frame.
  Measured in XRoar over a full sweep: at least 20,865 cycles spare a frame.
- Checked in XRoar 1.13.1 (1987 and 1986 GIME, real ROMs): split line at several settings; cost 170 cycles a frame;
  the disk. On the GIME87: SPLIT right (2026-12-14 and 2026-12-17, the same split code as this release).
- Release files: `SPLIT.BIN`, `DIAG.BIN`, `SPLIT.DSK`.

## v0.1.1 (2026-12-14)

- Fixed on the GIME87: the first text row showed the bytes of the last graphics line (a blinking row of `0`s from
  the marker line) and pushed the last console row off the screen. Seen on a real CoCo 3 (GIME87) with v0.1.0; XRoar
  does not show it. The text mode now goes in with 1 line per row at the switch and 8 lines per row is written in
  the middle of the first text line. Checked on the same machine: no extra row, status bar 8 lines tall.
- `-DONESTEP` builds the old switch for comparison.
- XRoar shows the first text row 9 lines tall with the fix (its line counter differs from the GIME87 here).
- Status line shows v0.1.1. README: real-hardware results, the two-step switch, what is still to check. Screenshots
  regenerated.
- Release files: `SPLIT.BIN`, `SPLIT.DSK`.

## v0.1.0 (2026-12-13)

- First version. 320 x 128 16-colour graphics above 9 rows of 80- or 40-column text (F1), in a 200-line picture.
- The split: a VBORD FIRQ restarts the GIME timer (line clock) and sets graphics; a timer FIRQ, one line before the
  split, SYNCs on HBORD (IRQ masked) and writes the text mode with one STD to $FF98/$FF99. The text rows follow the
  graphics lines in memory, because the screen start is read once a frame.
- Start-up check of the timer count (1987: n+1 lines, 1986: n+2), shown as T87 / T86.
- Console: typing, backspace (LEFT), scrolling, CLEAR; UP/DOWN move the split a line, for checking.
- Build settings: `SPLIT` (16-184 lines, multiple of 8), `TOFF`, `MEASURE`, `NOSPLIT`.
- Checked in XRoar 1.13.1 (1987 and 1986 GIME): split on the right line, steady across 12 screenshots for each GIME
  type, cost about 123 CPU cycles a frame, splits of 72-184 lines, disk image. Not yet run on real hardware.
- Release files: `SPLIT.BIN`, `SPLIT.DSK` (`LOADM"SPLIT":EXEC`).
