# split-gfx-txt-demo

A split screen for the Tandy Color Computer 3, in 6809 assembly: **320 × 16-colour graphics at the top of the screen
and 40- or 80-column GIME text below it**, in one 200-line picture. It comes as two reusable source files you include
in your own program ([`lib/split.asm`](lib/split.asm) for the split, [`lib/text.asm`](lib/text.asm) for a text
console), and a demo program that uses them.

![80 columns, XRoar 1987 GIME emulation](docs/xroar-gime87-80col.png)

![40 columns, XRoar 1987 GIME emulation](docs/xroar-gime87-40col.png)

![Shared timer (SPLITS): the status line ends with the ticks in the last frame](docs/xroar-gime87-shared.png)

## Status: v0.2.0

| | |
|---|---|
| Picture | 200 lines. Graphics on top: 320 pixels, 16 colours (160 bytes a line), `SS_SPLIT` lines (16-184, a multiple of 8). Text below: 40 or 80 columns with attributes, (200 - `SS_SPLIT`) / 8 rows |
| Timer | Built **owned** (one timer interrupt a frame, about 166 cycles a frame) or **shared** (the timer ticks every `SS_TICK` lines and calls your routine, e.g. for sound; the split happens on one of the ticks) |
| Settings | All fixed when assembling: split line, 40 or 80 columns, owned or shared, tick length, timer offset |
| CPU | 1.79 MHz. The library uses the FIRQ, the GIME timer and $FF93; your program keeps the IRQ and $FF92 |
| Hardware | The split (v0.1.1, owned timer, 80 columns, 128 graphics lines) checked on a real CoCo 3 with a GIME87. **v0.2.0's library (the re-anchored timer, the shared mode, 40 columns) is not yet run on hardware** |

## Using it

```asm
SS_SPLIT equ    128             graphics lines (default 128)
SS_COLS  equ    80              40 or 80 (default 80)
SS_TICK  equ    0               0 = owned timer; 3-255 = shared, a tick every N lines
* SS_HOOK equ   mytick          shared only: called on every tick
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
`SS_TROWS` × 160 bytes for the text (80 bytes a row are used in 40 columns). `SS_TXT` is where your MMU puts the
text's first byte. For a second screen buffer (page flipping), set `SS_NBUF equ 2` and `SS_TXT2`, and text is
written to both (**not tested yet**: the demo uses one buffer).

**Rules for your program** (from the timing below):
- don't mask FIRQ for more than a few instructions;
- run at 1.79 MHz;
- don't write $FF93, $FF94, $FF95, $FF98, $FF99 or the FIRQ vector at $FEF4. The library sets $FF91 to task 0 with
  the timer on the line clock.
- In shared mode, the hook runs inside the FIRQ with interrupts masked. It may use A and B; it must keep every
  other register, and it should be short.

### `lib/split.asm`

| Routine or variable | |
|---|---|
| `SsInit` | A = your $FF90 value (the library adds FIRQ enable). Interrupts masked. Writes the graphics mode, measures the timer type, installs the FIRQ |
| `SsStart` | Waits for VBORD (polled, up to a frame), starts the timer, turns on its FIRQs (timer, VBORD). Unmask FIRQ afterwards |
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

1. **Start (`SsStart`)**, interrupts masked: wait for VBORD, then restart the GIME timer on the line clock (it
   ticks on each /HS fall), so that a timer event comes at the /HS fall that starts the last graphics line.
2. **The split (timer FIRQ):**
   - turn on HBORD in $FF93. By then the handler is at least 34 cycles into that line, inside its picture;
     HBORD comes at about 51 cycles. If the FIRQ began late and HBORD has passed, enabling it inside the border
     fires at once (measured on a GIME87, gime-data), so the writes still land before the next picture line;
   - `SYNC` on HBORD, then one `STD` writes the text mode to $FF98/$FF99 **with 1 line per row**;
   - clear and turn off HBORD;
   - restart the timer for next frame's split: 262 lines on (a frame is 263 lines). This restart comes after the
     SYNC, so its timing doesn't depend on when the FIRQ began;
   - about 38 cycles into the first text line, write **8 lines per row**.
3. **VBORD FIRQ:** graphics mode again, for the next frame; frame count.

**Why 1 line per row first:** on a GIME87, writing 8 lines per row at the switch makes the first text row show the
last graphics line's bytes again: the video address does not move on (v0.1.0, see Real hardware). Going in with
1 line per row and changing to 8 during the first text line fixed it on the same machine. XRoar moves the address
on either way.

**Why the timer is re-anchored at each split:** v0.2.0 first restarted it at every VBORD, as v0.1 did. With a shared
timer, a tick can land in the same line as VBORD; the VBORD FIRQ then waits behind it, and the restart slipped a
line (seen in XRoar with a 4-line tick on the 1987 GIME). The split's restart happens at a fixed point after the
SYNC, so it can't slip. VBORD now only puts the graphics mode back.

**Timer types:** the 1987 GIME counts a reload of n as n+1 lines (measured, gime-data), the 1986 as n+2 (XRoar's
model). `SsInit` counts the HBORDs in one timer period, with FIRQ masked and only $FF93 used, and adjusts.

**Shared mode:** after each restart the first period is chosen so that a tick lands on the split line; the other
ticks are `SS_TICK` lines apart. A frame (263 lines) isn't a whole number of ticks, so one gap a frame has another
length: the split line, plus the first period (3 or more lines). For a 4-line tick that gap is 7 lines.

**Timing limits** (counted from the 6809 instruction times; not tested by forcing them): the split's FIRQ must
enable HBORD before the next picture line starts, about 68 cycles after the /HS fall. In owned mode the handler
takes 34 cycles to get there, in shared mode 44. That leaves about 34 and 24 cycles for the instruction being
executed when the FIRQ comes, or for an IRQ entry in progress (up to 19).

## Measured

### XRoar 1.13.1 (2026-12-14, v0.2.0)

| Check | Result |
|---|---|
| Split line | White marker (the last graphics line) directly above the status row, for: owned at 64 and 128 graphics lines; shared at ticks of 3, 4, 5 and 7 lines; shared at 184 lines; shared in 40 columns. Each on the 1987 and the 1986 GIME, two screenshots each |
| Timer type | `T87` / `T86` detected on the two GIME settings |
| Cost (empty hook, 62 frames against the same build with no split, idle-loop passes of 13 cycles) | Owned: **166 cycles a frame (0.56 %)**. Shared: tick of 3 lines 7,437 (24.9 %), 4 lines 5,587 (18.7 %), 8 lines 2,900 (9.7 %), which is about 86 cycles a tick for the library, the call to the hook included |
| Shared tick timing (SPLITS, tick 4, tone flipped every 4 ticks, recorded from XRoar's audio) | Tone periods 2.04 ms (32 lines) for most; about one in eight is 0.19 ms (3 lines) longer: the one longer gap a frame. Average 485 Hz |
| Disk | `SPLIT.DSK` lists SPLIT, SPLIT40, SPLITS; each runs with `LOADM"name":EXEC` |

XRoar gets the GIME87's split behaviour wrong in two ways (see Real hardware), so its screenshots show the first
text row one line taller than a real GIME87 does.

### Real hardware (CoCo 3 with GIME87, 2026-12-14, split-demo v0.1.0 and v0.1.1)

Daniel Spears' CoCo 3 with its original GIME87, through his monitor; photos and a short video, read by eye (the
photos are not kept here). These were the earlier single-program versions: owned timer restarted at VBORD,
80 columns, 128 graphics lines.

| Program | What the screen showed |
|---|---|
| v0.1.0 (8 lines per row at the switch) | The white marker line as graphics, then **a text row made of the marker line's bytes** (blinking `0` characters), then the status bar, then 7 console rows; the last row pushed below the picture |
| v0.1.1 (1 line per row at the switch, 8 mid-line) | Marker line directly on top of the status bar; no extra row. **Status bar 8 lines tall** (from the photo: text rows 113 photo pixels apart, the status row 115; one line is about 14) |

`TOFF` = 62, from XRoar's model, put the split on the right line on this machine.

## Still to check on hardware

- v0.2.0 itself: the timer restart at each split, the shared mode (SPLITS: the tone should be steady apart from the
  once-a-frame gap), 40 columns (SPLIT40).
- The 1986 GIME (XRoar only).
- A glitch from the mid-line $FF98 write, at close range (none seen in the v0.1.1 photos).
- Whether the first text row starts on its first character line (it looked complete in the photos; not checked
  line by line).
- When within the line the GIME87 takes the lines-per-row setting (only about 36-38 cycles tried).

## Building

Needs lwtools (lwasm) and Python 3.

```sh
sh build.sh                          # build/SPLIT.BIN, SPLIT40.BIN, SPLITS.BIN, SPLIT.DSK
NAME=TEST sh build.sh -DSS_SPLIT=96  # one program with your settings
```

| Setting (`-D`) | Effect |
|---|---|
| `SS_SPLIT=n` | graphics lines, 16-184, multiple of 8 (default 128) |
| `SS_COLS=40` | 40 columns (default 80) |
| `SHARED` | shared timer: a tick every `SS_TICK` lines (default 4) plays a tone, toggled by SPACE; the status line shows the ticks in the last frame |
| `SS_TICK=n` | tick length for `SHARED`, 3-255 |
| `SS_TOFF=n` | timer offset (default 62, see below) |
| `MEASURE` | idle count per frame, 64 frames logged at `ilogb` (read with XRoar's GDB target); leaves out the status line |
| `MEASURE NOSPLIT` | the same without the split, for comparison |
| `HOOKNOP` | shared build with an empty hook, for measuring the library alone |

`SS_TOFF` is the timer lines from VBORD to the split, less `SS_SPLIT`. 62 comes from XRoar's 200-line model: 23
lines from VBORD to /FS (also measured on a GIME87, gime-data), 7 of sync and blanking, 34 of top border, less 2.
It put the split on the right line on the GIME87 tried.

`demo/gen_sprite.py` writes the ball (`demo/sprite.inc`); `tools/mkdsk.py` makes the RS-DOS disk image. The
emulator setup used for testing is described in coco-workshop/neo-private, `tools/devenv`.

## Running

`release/SPLIT.DSK`, then `LOADM"SPLIT":EXEC` (80 columns), `LOADM"SPLIT40":EXEC` or `LOADM"SPLITS":EXEC` (shared
timer, with a tone). Keys: letters, digits, ENTER, LEFT (backspace), CLEAR; SPACE turns the tone on and off in
SPLITS. Reset to leave.

## Versions

The version is in [`VERSION`](VERSION) (vMAJOR.MINOR.PATCH); changes are in [`CHANGELOG.md`](CHANGELOG.md).
Release files: `release/SPLIT.BIN`, `SPLIT40.BIN`, `SPLITS.BIN`, `SPLIT.DSK`.

## Licence

Software GPL-3.0-or-later ([LICENSE](LICENSE)). Documentation and screenshots CC BY-SA 4.0.
Copyright (c) 2026 Daniel Spears.
