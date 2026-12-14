# split-demo

A split screen for the Tandy Color Computer 3, in 6809 assembly: **320-pixel 16-colour graphics at the top of the
screen and 40- or 80-column text below it**, in the same 200-line picture. Mid-frame, the GIME is switched from
graphics to text and back again every frame. This costs about 0.4 % of the CPU.

![80 columns, XRoar 1987 GIME emulation](docs/xroar-gime87-80col.png)

![40 columns, XRoar 1987 GIME emulation](docs/xroar-gime87-40col.png)

## Status: v0.1.1

| | |
|---|---|
| Top | 320 x 128 lines, 16 colours (160 bytes a line): 16 colour bands, a white marker on the last graphics line, and a bouncing ball |
| Bottom | 9 text rows of 8 lines, 80 or 40 columns with attributes: a status line and an 8-row console you type into |
| Keys | letters, digits, punctuation (SHIFT gives lower case, as on the CoCo), ENTER, LEFT (backspace), CLEAR (clear the console), **F1** (40 / 80 columns), **UP / DOWN** (move the split one line, for checking; shown as `adj`) |
| CPU | 1.79 MHz, interrupts: one VBORD FIRQ and one timer FIRQ a frame; IRQ stays masked |
| Status line | split adjust (`adj`, hex), frame count (hex), and `T87` / `T86` for the timer type the start-up check found |

Runs on a real CoCo 3 with a GIME87 (2026-12-14, see [Real hardware](#real-hardware-coco-3-with-gime87-2026-12-14)). Everything else
below comes from XRoar unless it says otherwise.

## How it works

### The memory layout

The GIME reads the screen start address ($FF9D/$FF9E) **once a frame**. gime-data measured this on a GIME87 (GSCR1),
so the text cannot come from a separate address. Instead, the text rows sit **directly after the graphics lines** in
memory, and the video address carries on into them. On a GIME87 it only does so if the text mode goes in with 1 line
per row (see the timer FIRQ below):

| Physical | CPU | Contents |
|---|---|---|
| $60000-$64FFF | $4000-$8FFF | 128 graphics lines x 160 bytes |
| $65000-$6559F | $9000-$959F | 9 text rows x 160 bytes (80 columns: character + attribute) or x 80 bytes (40 columns) |

One 320 x 16-colour line and one 80-column text row are both 160 bytes, which keeps the layout simple. The screen
uses 8K blocks $30-$33 (present on a 128K machine), mapped at CPU $4000-$BFFF.

### The interrupts (one of each a frame)

1. **VBORD FIRQ** (start of the bottom border): writes the graphics mode to $FF98/$FF99 and restarts the GIME timer
   in line-clock mode. The timer counts /HS falls.
2. **Timer FIRQ**, at the /HS fall of the line before the split:
   - reads $FF92 to clear the HBORD flag left over from the line before;
   - executes `SYNC`. HBORD is enabled in $FF92 but the CPU keeps IRQ masked, so HBORD only wakes the SYNC. That
     happens at the end of this line's picture;
   - does a single `STD $FF98`, which writes the text mode to $FF98 and $FF99 in the horizontal border, before the
     next line starts. The text mode goes in with **1 line per row** (LPR 0);
   - about 30 cycles later, in the middle of the first text line, writes $FF98 again with **8 lines per row**.

   Why two steps: v0.1.0 wrote 8 lines per row at the switch. On a GIME87 the video address then did not move on
   after the last graphics line, so the first text row showed that line's bytes (see Real hardware). Written with 1
   line per row, the address moves on as in graphics; changing to 8 lines per row during that first text line keeps
   it there for the rest of the row. XRoar moves the address on either way.

Why this way:

- **Exact.** A FIRQ starts a varying number of cycles after its event: it depends on the instruction it interrupts.
  Waking from SYNC takes a fixed time. In 320/640-pixel modes HBORD comes 96 dots before /HS (gime-data, measured),
  so after waking there are about 272 dots (17 CPU cycles at 1.79 MHz) before the next picture line. The writes
  land well inside that.
- **Cheap.** About 1 line of waiting a frame, against an HBORD interrupt on every line (about 200 a frame).
- **GIME sources, not the PIA's /HS and /FS.** They can go on FIRQ, have measured timing, and HBORD leaves more
  room before the picture than /HS does (/HS falls only 176 dots before the picture starts).

**Constraint for main code:** the timer FIRQ must read $FF92 before this line's HBORD, 51 CPU cycles after the /HS
fall. Worst case: the instruction being executed when the FIRQ comes (the longest 6809 instructions take about 20
cycles), FIRQ entry (10), and the first 15 cycles of the handler, 45 in all. So main code must not use anything
longer, nor mask FIRQ for long. If it is late, the split lands one line low. This is a calculation; it was not
tested by forcing the case.

### The timer revisions

The 1987 GIME counts a reload of n as n+1 lines and the 1986 GIME as n+2. The 1987 figure is measured in gime-data;
the 1986 one comes from XRoar's model. At start-up, `calib` counts the HBORDs in one period of a free-running timer
and allows for the difference. The status line shows `T87` or `T86`.

### The palette

In text with attributes, foreground colours come from palette 8-15 and background colours from palette 0-7. The
graphics use the same 16 registers, so the palette is chosen with dark colours in 0-7 (text backgrounds) and bright
ones in 8-15 (text foregrounds). Changing the palette at the split would take about 16 register writes, which is
more time than the border gives (not done).

## Measured (XRoar 1.13.1, 2026-12-13)

| Check | Result |
|---|---|
| Split line, 1987 GIME | The white marker (last graphics line) sits directly above the status row, with no garbage line between them. With `TOFF` 60 (2 lines early) the marker line is shown as text, and the switch lands where expected. Checked with v0.1.0; v0.1.1 looks the same apart from the first row's height |
| Stability | 12 screenshots per GIME type a fraction of a second apart: the split region is pixel-identical in all of them (frame counter excluded) |
| 1986 GIME (`-vdg-type gime1986`) | Start-up check shows `T86`, and the split lands on the same line as on the 1987 GIME (same pixels) |
| Video address carries on into the text | UP/DOWN show it: one line early, the marker line's bytes appear as a text row (rows of `0` glyphs) and the status row moves down by that much |
| CPU cost of the split | v0.1.0: 9-11 idle-loop passes of 13 cycles a frame: **about 123 cycles a frame (0.4 % of 29,870)**. Same 63 frames with and without the timer FIRQ (`-DMEASURE`, `-DMEASURE -DNOSPLIT`), read through XRoar's GDB target. v0.1.1 adds the mid-line write, 29 cycles by count (not re-measured) |
| First text row height (v0.1.1) | **9 lines in XRoar** (the status bar is one line taller than a text row; visible in the screenshots). The GIME87 shows 8 (see Real hardware): XRoar's line counter does not follow the GIME87 here |
| Split heights | SPLIT 72, 96, 128, 160 and 184 checked by screenshot. The assembler rejects values that aren't a multiple of 8 or fall outside 16-184 |
| Keys, 40/80, console | Typing, backspace, scrolling, CLEAR and F1 checked with key presses held for 50 ms |
| Disk | `LOADM"SPLIT":EXEC` from `SPLIT.DSK` runs it |

### Where `TOFF` = 62 comes from (emulator model, not a hardware measurement)

`TOFF` is the number of timer lines from VBORD to the split, less `SPLIT`. XRoar's GIME87 model for 200-line native
modes has 23 lines from VBORD to /FS, 7 lines of sync and blanking, then a 34-line top border. That puts the picture
start 64 lines after the VBORD line, and the switch is written 2 lines before it. gime-data measured the 23 lines
from VBORD to /FS on a GIME87. **The top border on real hardware has not been measured.**

## Real hardware (CoCo 3 with GIME87, 2026-12-14)

Daniel Spears' CoCo 3 with its original GIME87, through his monitor; photos and a short video, read by eye (the
photos are not kept here). Status line `T87`, `adj 00` in every run.

| Program | What the screen showed |
|---|---|
| v0.1.0 (`ONESTEP` build: 8 lines per row at the switch) | All 16 colour bands and the white marker line as graphics, then **a text row made of the marker line's bytes** ($99: blinking `0` characters on a near-black background), then the status bar, then 7 console rows: the last row is pushed below the picture. So the switch came on the right line, but the video address did not move on after the last graphics line |
| v0.1.1 (1 line per row at the switch, 8 mid-line) | Marker line directly on top of the status bar; no extra row. **Status bar 8 lines tall**: from the 80-column photo, the status text starts 115 photo pixels above the first console row's text, and the console rows are 113 apart (one line is about 14), so within about a fifth of a line of a normal row |

Not covered yet: 40 columns and all 8 console rows filled on hardware (not photographed), the mid-line $FF98 write
for a visible glitch at close range (none seen in the photos), the 1986 GIME, other split heights.

## Still to check

- The 1986 GIME on hardware (XRoar only so far).
- Whether the first text row starts on its first character line (it looked complete in the photos; not checked line
  by line).
- The top border: `TOFF` = 62 from XRoar's model gave the right line on the GIME87 (`adj 00`), so the model agrees
  here, but it was not measured on its own.
- When within the line the GIME87 takes the lines-per-row setting (the mid-line write is about 36 cycles after
  /HS; other positions not tried).

## Building

Needs lwtools (lwasm) and Python 3.

```sh
sh build.sh                 # -> build/SPLIT.BIN, build/SPLIT.DSK, build/split.lst
```

| Switch | Effect |
|---|---|
| `-DSPLIT=n` | graphics lines, 16-184, multiple of 8 (default 128); text rows = (200 - n) / 8 |
| `-DTOFF=n` | timer offset (default 62, see above) |
| `-DMEASURE` | idle-loop count per frame: 64 frames logged at `ilogb` (read with the devenv `xrmem.py`) |
| `-DMEASURE -DNOSPLIT` | the same without the timer FIRQ, for the cost comparison |
| `-DONESTEP` | v0.1.0's switch (8 lines per row at once), for comparison: shows the extra row on a GIME87 |

`src/gen_sprite.py` writes `src/sprite.inc` (the ball: 16 x 16 pixels, data and mask). `tools/mkdsk.py` makes the
RS-DOS disk image. The emulator setup used for testing (lwtools and XRoar on a virtual display, memory reads over
XRoar's GDB target) is described in coco-workshop/neo-private, `tools/devenv`.

## Running

`SPLIT.DSK` (or `SPLIT.BIN` on any disk):

```
LOADM"SPLIT":EXEC
```

Reset to leave. The program takes over the machine: all-RAM map, 1.79 MHz, its own FIRQ vector.

## Versions

The version is in [`VERSION`](VERSION) (vMAJOR.MINOR.PATCH); changes are in [`CHANGELOG.md`](CHANGELOG.md).
Release files: `release/SPLIT.BIN`, `release/SPLIT.DSK`.

## Licence

GPL-3.0-or-later ([LICENSE](LICENSE)). Documentation and screenshots: CC BY-SA 4.0.
Copyright (c) 2026 Daniel Spears.
