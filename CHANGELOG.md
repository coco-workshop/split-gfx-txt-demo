# Changelog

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
