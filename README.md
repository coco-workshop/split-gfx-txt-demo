# split-gfx-txt-demo

A split screen for the Tandy Color Computer 3, in 6809 assembly: **320 × 16-colour graphics at the top of the screen
and 80-column GIME text below it**, in one 200-line picture. It comes as two reusable source files you include in
your own program ([`lib/split.asm`](lib/split.asm) for the split, [`lib/text.asm`](lib/text.asm) for a text
console), and a demo program that uses them ([`demo/demo.asm`](demo/demo.asm)).

![The demo in XRoar (1987 GIME emulation)](docs/xroar-gime87-80col.png)

A 14-second clip of it running: [docs/demo-xroar-gime87.mp4](docs/demo-xroar-gime87.mp4) (XRoar, 1987 GIME, recorded at 10 frames a
second; on the machine the ball moves at 60).

## Status: v0.2.1

| | |
|---|---|
| Picture | 200 lines. Graphics on top: 320 pixels, 16 colours (160 bytes a line), `SS_SPLIT` lines (16-184, a multiple of 8). Text below: 80 columns with attributes, (200 - `SS_SPLIT`) / 8 rows |
| Timer | The library owns the GIME timer: one timer interrupt a frame, about 170 cycles a frame. Your program can't use the timer for anything else (e.g. sound) |
| Settings | Fixed when assembling: the split line and the timer offset |
| CPU | 1.79 MHz. The library uses the FIRQ, the GIME timer and $FF93; your program keeps the IRQ and $FF92 |
| Hardware | Right on a real CoCo 3 with a GIME87 (128 graphics lines): the last graphics line directly on the first text row, clean text. The timer behaviour the library relies on measured there with DIAG. See [Real hardware](#real-hardware-coco-3-with-gime87) |

## Using it

```asm
SS_SPLIT equ    128             graphics lines (default 128)
SS_TXT   equ    $4000+128*160   CPU address of the text area: right after the
*                               last graphics line, as your MMU maps it

        ... set up the MMU, the palette, $FF9D/$FF9E, 1.79 MHz ...
        orcc    #$50
        lda     #$6C            your $FF90 value
        lbsr    SsInit          measures the timer type, installs the FIRQ
        lbsr    SsStart         waits for VBORD, starts the timer
        andcc   #$BF            FIRQ on
        ldx     #msg
        lbsr    TxPuts          text in the console

        include "lib/split.asm"
        include "lib/text.asm"
```

**Memory.** The GIME reads the screen start ($FF9D/$FF9E) once a frame, so the text can't come from an address of
its own. It has to sit **directly after the graphics lines**: `SS_SPLIT` × 160 bytes of graphics, then
`SS_TROWS` × 160 bytes for the text. `SS_TXT` is where your MMU puts the text's first byte. For a second screen
buffer (page flipping), set `SS_NBUF equ 2` and `SS_TXT2`, and text is written to both (**not tested**: the demo
uses one buffer).

**Rules for your program** (from the timing below):
- don't keep FIRQ masked for more than about 80 cycles;
- run at 1.79 MHz;
- don't write $FF93, $FF94, $FF95, $FF98, $FF99 or the FIRQ vector at $FEF4. The library sets $FF91 to task 0 with
  the timer on the line clock.

### `lib/split.asm`

| Routine or variable | |
|---|---|
| `SsInit` | A = your $FF90 value (the library adds FIRQ enable). Interrupts masked. Writes the graphics mode, measures the timer type, installs the FIRQ |
| `SsStart` | Waits for VBORD (polled, up to a frame), starts the timer, turns on its FIRQs (timer, VBORD). Unmask FIRQ afterwards. The first split comes in the next frame |
| `ss_frame` | 16-bit frame count (read only) |
| `ss_cald` | 0 = 1987 GIME timer count, 1 = 1986 (read only) |
| `SS_TROWS` | text rows (an equate) |

### `lib/text.asm`

Rows are numbered from 0 at the split. A cell is a character and an attribute: bit 7 blink, bit 6 underline,
bits 5-3 foreground (palette 8-15), bits 2-0 background (palette 0-7). **The text shares the 16 palette registers
with the graphics**, so choose a palette with background colours in 0-7 and text colours in 8-15.

| Routine | |
|---|---|
| `TxCls` | clear the whole text area; cursor to the window's top |
| `TxWin` | A = first row, B = last row + 1 of the console window (where `TxPutc` writes and scrolls) |
| `TxAt` | A = row, B = column |
| `TxAttr` | A = attribute for what follows |
| `TxPutc` | A = character; 13 new line, 8 backspace |
| `TxPuts` | X = zero-terminated string |
| `TxHex2`, `TxHex4`, `TxDec` | A as 2 hex digits; D as 4; D in decimal |
| `TxScroll` | scroll the window up a row (a 16-bit copy, about 8 cycles a byte) |
| `TxCurOn`, `TxCurOff` | show or hide the cursor (blink + underline on its cell) |

## How the split works

Cycle figures are CPU cycles at 1.79 MHz, counted from the /HS fall that starts a line. A line is about 114 cycles.
In this 320-pixel mode the picture starts about 22 cycles after /HS and HBORD comes at about 102, 12 before the next
/HS (the GIME's dot timings measured in gime-data, 8 dots a cycle). Where a write lands is counted from the code,
give or take 2 or 3 cycles for the SYNC's wake.

1. **Start (`SsStart`)**, interrupts masked: wait for VBORD, then restart the GIME timer (stopped until then) on the
   line clock, where it ticks on each /HS fall. That is the only restart. From then on the timer reloads itself at
   each event and stays locked to the picture: every period is 263 lines, one frame, so the event comes at the
   start of the last graphics line every frame. The first period is one frame longer than needed, so that its high
   byte matches the later periods'; after the start only the low byte ($FF95) is rewritten, which takes effect at
   the next reload.
2. **The split (timer FIRQ):**
   - turn on HBORD in $FF93, at least 34 cycles after the event: inside that line's picture, before its HBORD. If
     the FIRQ is held up past HBORD, enabling HBORD inside the border fires it at once (measured on a GIME87,
     gime-data), and the writes still land before the next picture line (about 136) as long as HBORD goes on by
     about 117. That leaves about 80 cycles for whatever holds the FIRQ up;
   - `SYNC` on HBORD, then one `STD` writes the text mode to $FF98/$FF99 **with 1 line per row**, about 4 cycles
     before the next /HS;
   - about 33 cycles into the first text line, write **8 lines per row**;
   - clear and turn off HBORD.
3. **VBORD FIRQ:** graphics mode again, for the next frame; frame count.

**Why 1 line per row first:** on a GIME87, the step into the first text row takes the lines per row in force between
about 13 and 21 cycles into that line, about when the picture starts (measured, see Real hardware). With 8 lines per
row in force then, there is no step and the first text row shows the last graphics line's bytes again. With 1, the
address moves on; 8 lines per row written after that holds for the rest of the row. XRoar moves the address on
either way. The same step also takes the row length in force then: that is why there are no 40 columns (a
40-column row is 80 bytes, so the first row would start half way through the last graphics line).

**Why the timer is never restarted after the start:** restarting it at each VBORD (split-demo v0.1) works when
nothing else delays the VBORD FIRQ. Restarting it at each split while it runs (an intermediate v0.2.0, test build
B4) lost the split on a GIME87, though it worked in XRoar, and the reason is not known. The design now uses only
what DIAG measured on the GIME87: a restart from a stopped timer, the low byte written alone, the n+1 count.

**Timer types:** the 1987 GIME counts a reload of n as n+1 lines (measured), the 1986 as n+2 (XRoar's model).
`SsInit` counts the HBORDs in one timer period, with FIRQ masked and only $FF93 used, and adjusts.

**Sharing the timer** (with sound, say) is not in this version. A shared mode was tried before v0.2.0 and split a
tick early now and then on the GIME87; that work is on the branch
[`shared-timer-wip`](https://github.com/coco-workshop/split-gfx-txt-demo/tree/shared-timer-wip).
[Dungeon Escape](https://github.com/coco-workshop/dungeon-demo) shares its timer between the split and its sound in
its own way (`src/low3.asm`).

## Measured

### XRoar 1.13.1

| Check | Result |
|---|---|
| Split line (2026-12-14) | The white marker (the last graphics line) directly above the first text row, at 64, 128 and 184 graphics lines, on the 1987 and the 1986 GIME, two screenshots each |
| Timer type | `T87` / `T86` detected on the two GIME settings |
| Cost (62 frames against the same build with no split, idle-loop passes of 13 cycles) | **170 cycles a frame (0.57 %)** |
| DIAG | `11 21 21 21 6 6 31 31`, M6 `5 251 0 0 0` (1987 GIME); one more line on M1-M5 with the 1986 GIME |
| Disk (2026-12-17) | `SPLIT.DSK` runs SPLIT and DIAG with `LOADM"name":EXEC`, 1987 and 1986 GIME, real ROMs |

XRoar gets the GIME87's switch wrong (see above), and shows the first text row one line taller than a real GIME87
does.

### Real hardware (CoCo 3 with GIME87)

Daniel Spears' CoCo 3 with its original GIME87, through his monitor; photos and a short video, read by eye (the
photos are not kept here). 80 columns and 128 graphics lines, unless said. Cycle figures as above.

| Program | What the screen showed |
|---|---|
| split-demo v0.1.0 (8 lines per row at the switch, timer restarted at VBORD), 2026-12-14 | The white marker line as graphics, then **a text row made of the marker line's bytes** (blinking `0` characters), then the status bar; the last console row pushed below the picture |
| split-demo v0.1.1 (1 line per row at the switch, 8 mid-line) | Marker line directly on top of the status bar; no extra row. **Status bar 8 lines tall** (from the photo: text rows 113 photo pixels apart, the status row 115; one line is about 14) |
| Test builds B1-B4, each adding one change on the way to v0.2.0 | B1 (library, HBORD in $FF92, restart at VBORD, load at $2000), B2 (load at $0E00), B3 (HBORD in $FF93 during the split only): right. **B4 (timer restarted at each split, while running): wrong**: the text area shown as graphics, no split in the picture. **Why is not known**: DIAG M5 showed a restart of a running timer behaving as modelled |
| DIAG | `11 21 21 21 6 6 31 31`, the same as XRoar: free-running period; restart from stopped at about 25 and about 1 cycle into a line; a low byte written alone; a running timer restarted |
| 80 columns, the second write (8 lines per row) at about 5 or 33 cycles into the first text line (test builds S80W0, S80W28) | At about 5: a row of `0`s. At about 33: right (the timing used) |
| 40 columns, the second write (8 lines per row and the 40-column width) at about 5, 13, 21 or 33 (S40W0-S40W28) | At 5 or 13: two rows of `0`s. At 21 or 33: right, but the top pixel row of the first text row's characters corrupt (drawn at 80-column width until the write) |
| 40 columns, the width alone at about 3 or 11, then 8 lines per row at about 40 or 48 (S40E8, S40E16) | A row of `0`s: the row length was 80 bytes when the step was taken. So **the step takes both the lines per row and the row length in force between about 13 and 21 cycles into the line**. 40 columns were dropped |
| v0.2.0, the timer restarted once and then reloading (SPLIT), 2026-12-14 and 2026-12-17 | Right: marker line directly on the status bar, clean text, the ball's speed even all the way down. The 2026-12-17 build has the same split code as this release |

## Still to check on hardware

- The 1986 GIME (XRoar only).
- Whether the first text row starts on its first character line (it looked complete in the photos; not checked
  line by line).
- A second screen buffer (`SS_NBUF equ 2`).

## Building

Needs lwtools (lwasm) and Python 3.

```sh
sh build.sh                          # build/SPLIT.BIN, DIAG.BIN; SPLIT.DSK (both)
NAME=TEST sh build.sh -DSS_SPLIT=96  # one program with your settings
```

| Setting (`-D`) | Effect |
|---|---|
| `SS_SPLIT=n` | graphics lines, 16-184, multiple of 8 (default 128) |
| `SS_TOFF=n` | timer offset (default 62, see below) |
| `MEASURE` | idle count per frame, 128 frames logged at `ilogb` (read with XRoar's GDB target) |
| `MEASURE NOSPLIT` | the same without the split, for comparison |
| `NOSTAT` | leave out the status line update |
| `DIAG` | the timer measurements M1-M6 (see [`demo/diag.asm`](demo/diag.asm)), shown in the console. In the release set as DIAG |

`SS_TOFF` is the timer lines from VBORD to the split, less `SS_SPLIT`. 62 comes from XRoar's 200-line model: 23
lines from VBORD to /FS (also measured on a GIME87, gime-data), 7 of sync and blanking, 34 of top border, less 2.
It put the split on the right line on the GIME87 tried.

`demo/gen_sprite.py` writes the ball (`demo/sprite.inc`); `tools/mkdsk.py` makes the RS-DOS disk image. The
emulator setup used for testing is described in coco-workshop/neo-private, `tools/devenv`.

## Running

`release/SPLIT.DSK`, then `LOADM"SPLIT":EXEC` (the demo) or `LOADM"DIAG":EXEC` (timer measurements). Keys: letters,
digits, ENTER, LEFT (backspace), CLEAR. Reset to leave.

## Versions

The version is in [`VERSION`](VERSION) (vMAJOR.MINOR.PATCH); changes are in [`CHANGELOG.md`](CHANGELOG.md).
Release files: `release/SPLIT.BIN`, `release/DIAG.BIN`, `release/SPLIT.DSK`.

## Licence

Software GPL-3.0-or-later ([LICENSE](LICENSE)). Documentation and screenshots CC BY-SA 4.0.
Copyright (c) 2026 Daniel Spears.
