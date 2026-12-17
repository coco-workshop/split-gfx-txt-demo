# Changelog

## v0.2.0 (2026-12-14)

- Repository renamed split-gfx-txt-demo; the split is now reusable source: `lib/split.asm` (the split) and
  `lib/text.asm` (a text console), included by the demo (`demo/demo.asm`).
- All settings fixed when assembling: `SS_SPLIT`, `SS_TICK`, `SS_TOFF`. 200 lines with 320 x 16-colour graphics
  and 80-column text only (the setup checked on hardware). The F1 40/80 switch and the UP/DOWN split adjust
  are gone.
- Timer owned (`SS_TICK` 0) or shared (a tick every `SS_TICK` lines calls `SS_HOOK`, e.g. for sound).
- The library uses only $FF93 for its interrupts (HBORD is turned on just for the split), so programs keep $FF92
  and the IRQ. The timer-type check uses only $FF93 too.
- The timer is restarted only once, from stopped, at a polled VBORD in `SsStart`; after that it reloads itself at
  each event and only its low byte is rewritten. Owned: 263-line periods (one frame). Shared: `SS_TICK`-line ticks
  and one shorter period a frame. VBORD only puts the graphics mode back.
  - Restarting at each VBORD (as v0.1) slipped a line in the shared mode when a tick landed next to VBORD (XRoar,
    1987 GIME, 4-line tick).
  - Restarting at each split while the timer ran worked in XRoar but lost the split on a GIME87 (garbage in the
    text area, flickering lines in SPLITS). Found with test builds B1-B4 on the hardware, each adding one change.
- DIAG: timer measurements M1-M5 shown on screen. On the GIME87 M1-M4 gave the same as XRoar (restart from stopped,
  low byte alone, n+1 count).
- Console: `TxCls`, `TxWin`, `TxAt`, `TxAttr`, `TxPutc`, `TxPuts`, `TxHex2`, `TxHex4`, `TxDec`, `TxScroll`
  (16-bit copy), cursor on/off; one or two screen buffers.
- Demo programs: SPLIT, SPLITS (shared timer, a tone through the DAC, ticks per frame shown; built, not released:
  wrong on a GIME87, see below).
  The band colours come from a table and the status line rewrites only its numbers each frame: the ball slowed
  near the bottom of the graphics area (seen on hardware) because the main loop no longer fitted in a frame.
  Measured in XRoar over a full sweep: at least 20,865 cycles spare a frame (owned), 9,763 (shared, 4-line tick).
- Checked in XRoar 1.13.1 (1987 and 1986 GIME): split line for owned and shared builds at several settings; cost
  (owned 170 cycles a frame; shared, 4-line tick, about 96 cycles a tick); tick timing from the recorded tone; the
  disk. The current timer scheme not yet run on hardware.
- 40 columns dropped. On a GIME87 the step into the first text row takes the lines per row and the row length in
  force between about 20 and 28 cycles into that line (test builds on hardware), so in 40 columns either the first
  text row repeats half the last graphics line or its top pixel row is drawn at 80-column width. 8 lines per row
  is written about 40 cycles into the first text line (right on the GIME87; at about 12 it wasn't).
- On the GIME87: SPLIT right (the release build checked 2026-12-17); SPLITS (shared timer) sometimes splits a tick early (a flickering row of `0`s), cause
  not found yet. Why test build B4 failed is not known either.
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
