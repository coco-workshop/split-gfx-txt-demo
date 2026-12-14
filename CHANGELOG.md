# Changelog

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
