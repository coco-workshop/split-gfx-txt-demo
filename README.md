# split-gfx-txt-demo

A split screen for the Tandy Color Computer 3, in 6809 assembly: **320 × 16-colour graphics at the top of the screen
and 80-column GIME text below it**, in one 200-line picture. It comes as two reusable source files you include
in your own program ([`lib/split.asm`](lib/split.asm) for the split, [`lib/text.asm`](lib/text.asm) for a text
console), and a demo program that uses them.

![80 columns, XRoar 1987 GIME emulation](docs/xroar-gime87-80col.png)

![Shared timer (SPLITS): the status line ends with the ticks in the last frame](docs/xroar-gime87-shared.png)

## Status: v0.2.0

| | |
|---|---|
| Picture | 200 lines. Graphics on top: 320 pixels, 16 colours (160 bytes a line), `SS_SPLIT` lines (16-184, a multiple of 8). Text below: 80 columns with attributes, (200 - `SS_SPLIT`) / 8 rows |
| Timer | Built **owned** (one timer interrupt a frame, about 170 cycles a frame) or **shared** (the timer ticks every `SS_TICK` lines and calls your routine, e.g. for sound; the split happens on one of the ticks). **The shared mode does not yet work on a GIME87** (see Real hardware) |
| Settings | All fixed when assembling: split line, owned or shared, tick length, timer offset |
| CPU | 1.79 MHz. The library uses the FIRQ, the GIME timer and $FF93; your program keeps the IRQ and $FF92 |
| Hardware | Owned timer, 80 columns, 128 graphics lines: right on a real CoCo 3 with a GIME87 (the white marker line directly on the status bar, clean text). The timer behaviour the library relies on measured there (DIAG). **Shared timer: the split is sometimes a tick early (flickering row); cause not found yet** |

## Using it

```asm
SS_SPLIT equ    128             graphics lines (default 128)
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
`SS_TROWS` × 160 bytes for the text. `SS_TXT` is where your MMU puts the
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

1. **Start (`SsStart`)**, interrupts masked: wait for VBORD, then restart the GIME timer (stopped until then) on the
   line clock, where it ticks on each /HS fall. That is the only restart. From then on, the timer reloads itself at
   each event from $FF94/$FF95, so it stays locked to the picture; the library only rewrites the low byte ($FF95),
   which takes effect at the next reload.
   - **Owned:** every period is 263 lines, one frame, so the event comes at the /HS fall that starts the last
     graphics line, every frame. The first period is one frame longer than needed, so that its high byte matches
     the later periods'. The first split therefore comes in the second frame.
   - **Shared:** ticks every `SS_TICK` lines, and one shorter period a frame (P1 = 263 mod `SS_TICK`, raised by
     `SS_TICK` if under 3), so that a tick lands on the split line every frame. The low byte for P1 is written one
     tick before the split; the one for `SS_TICK` at the split.
2. **The split (timer FIRQ):**
   - turn on HBORD in $FF93. By then the handler is at least 34 cycles into that line, inside its picture;
     HBORD comes at about 51 cycles. If the FIRQ began late and HBORD has passed, enabling it inside the border
     fires at once (measured on a GIME87, gime-data), so the writes still land before the next picture line;
   - `SYNC` on HBORD, then one `STD` writes the text mode to $FF98/$FF99 **with 1 line per row**;
   - clear and turn off HBORD;
   - about 40 cycles into the first text line, write **8 lines per row**.
3. **VBORD FIRQ:** graphics mode again, for the next frame; frame count.

**Why 1 line per row first:** on a GIME87, the step into the first text row takes the lines per row in force between
about 20 and 28 cycles into that line (measured, see Real hardware). With 8 lines per row in force then, there is no
step and the first text row shows the last graphics line's bytes again. With 1, the address moves on; 8 lines per
row written at about 40 cycles then holds for the rest of the row. XRoar moves the address on either way. The same
step also takes the row length in force then, which is why 40 columns were dropped.

**Why the timer is never restarted after the start:** two earlier designs failed.
- Restarting the timer at each VBORD (split-demo v0.1) works on a GIME87 with the timer owned. But with a shared
  timer, a tick can land in the VBORD line; the VBORD FIRQ then waits behind it and the restart slips a line (seen
  in XRoar, 4-line tick, 1987 GIME).
- Restarting it at each split, while it runs (an intermediate v0.2.0), worked in XRoar but not on the GIME87: the
  split was lost (see Real hardware). DIAG showed that a restart from a stopped timer, the low byte written alone and
  the n+1 count all work as XRoar models them, so the design now uses only those.

**Timer types:** the 1987 GIME counts a reload of n as n+1 lines (measured), the 1986 as n+2 (XRoar's model).
`SsInit` counts the HBORDs in one timer period, with FIRQ masked and only $FF93 used, and adjusts.

**Timing limits** (counted from the 6809 instruction times; not tested by forcing them): the split's FIRQ must
enable HBORD before the next picture line starts, about 68 cycles after the /HS fall. In owned mode the handler
takes 34 cycles to get there, in shared mode 44. That leaves about 34 and 24 cycles for the instruction being
executed when the FIRQ comes, or for an IRQ entry in progress (up to 19).

## Measured

### XRoar 1.13.1 (2026-12-14, v0.2.0)

| Check | Result |
|---|---|
| Split line | White marker (the last graphics line) directly above the status row, for: owned at 64, 128 and 184 graphics lines; shared at ticks of 3, 4, 5 and 7 lines; shared at 184 lines. Each on the 1987 and the 1986 GIME, two screenshots each (checked before 40 columns were dropped; the 80-column code path is unchanged since) |
| Timer type | `T87` / `T86` detected on the two GIME settings |
| Ticks a frame (shared) | 66 for a 4-line tick, 53 for 5, as the schedule gives |
| Cost (empty hook, 62 frames against the same build with no split, idle-loop passes of 13 cycles) | Owned: **170 cycles a frame (0.57 %)**. Shared, 4-line tick: 6,336 (21.2 %), about 96 cycles a tick for the library, the call to the hook included |
| Shared tick timing (SPLITS, tick 4, tone flipped every 4 ticks, recorded from XRoar's audio) | Tone periods 2.04 ms (32 lines) for most; once a frame 1.97 ms (one line shorter: the 3-line P1 period) |
| DIAG | `11 21 21 21 6 6 31 31` (1987 GIME), one more line on each with the 1986 GIME |
| Disk | `SPLIT.DSK` (SPLIT, DIAG) runs each with `LOADM"name":EXEC`, 1987 and 1986 GIME (2026-12-17) |
| DIAG M6 | `5 251 0 0 0` (1987 GIME) |

XRoar gets the GIME87's split behaviour wrong in two ways (see Real hardware), so its screenshots show the first
text row one line taller than a real GIME87 does.

### Real hardware (CoCo 3 with GIME87, 2026-12-14)

Daniel Spears' CoCo 3 with its original GIME87, through his monitor; photos and a short video, read by eye (the
photos are not kept here). 80 columns, 128 graphics lines, timer owned, unless said.

| Program | What the screen showed |
|---|---|
| split-demo v0.1.0 (8 lines per row at the switch, timer restarted at VBORD) | The white marker line as graphics, then **a text row made of the marker line's bytes** (blinking `0` characters), then the status bar; the last console row pushed below the picture |
| split-demo v0.1.1 (1 line per row at the switch, 8 mid-line) | Marker line directly on top of the status bar; no extra row. **Status bar 8 lines tall** (from the photo: text rows 113 photo pixels apart, the status row 115; one line is about 14) |
| Intermediate v0.2.0 library, test builds B1-B4 (each adding one change) | B1 (library, HBORD in $FF92, restart at VBORD, load at $2000), B2 (load at $0E00), B3 (HBORD in $FF93 during the split only): right. **B4 (timer restarted at each split, while running): wrong**: below the marker, the text area's bytes and the memory after them shown as graphics, so no split in the picture. The first v0.2.0 builds (SPLIT, SPLIT40, SPLITS) had shown garbage in the same way. **Why B4 failed is not known**: DIAG M5 later showed a restart of a running timer behaving as modelled |
| DIAG (on B3) | `11 21 21 21 6 6`, the same as XRoar: free-running period, restart from stopped at 31 and at 9 cycles into a line, and a low byte written alone all behave as modelled |
| DIAG with M5 (2026-12-14) | `11 21 21 21 6 6 31 31`: a restart of a running timer also as modelled |
| Current timer scheme, owned (SPLIT) | Right: marker line directly on the status bar, clean text. The ball's speed even all the way down (after the demo fix) |
| The 80-column-only release build (SPLIT, 2026-12-17) | Right: looks as the line above |
| Current timer scheme, shared (SPLITS, 4-line tick) | **Wrong**: a flickering row of `0` characters (the marker line's bytes as text) just above the status bar, and band 15 shown partly as text: the split is sometimes about one tick early |
| 40 columns: when the second write lands (test builds S40W0-S40W28, S40E8, S40E16) | 8 lines per row and the 40-column width written together at about 12 or 20 cycles into the first text line: two rows of `0`s. At about 28 or 40: right, but the top pixel row of the first text row's characters corrupt (drawn as 80 columns until the write). The width alone written at about 10 or 18 cycles, 8 lines per row at about 47 or 55: a row of `0`s. So **the step into the first text row takes both the lines per row and the row length in force between about 20 and 28 cycles into the line**; in 40 columns the width can't be set before the picture starts there. 40 columns were dropped |
| 80 columns, the same tests (S80W0, S80W28) | Second write at about 12 cycles: a row of `0`s. At about 40: right (the timing now used) |

## Still to check on hardware

- **The shared timer**: why the split is sometimes a tick early. Next results needed, from the test disk
  `SPLIT-bisect-v020-d109013.DSK`: DIAG's M6 (the shared schedule, polled), and whether SPLITS8 (8-line ticks, no
  short reload values) and SPLITSN (4-line ticks, empty hook) flicker.
- The 1986 GIME (XRoar only).
- Whether the first text row starts on its first character line (it looked complete in the photos; not checked
  line by line).

## Building

Needs lwtools (lwasm) and Python 3.

```sh
sh build.sh                          # build/SPLIT.BIN, SPLITS.BIN, DIAG.BIN; SPLIT.DSK (SPLIT, DIAG)
NAME=TEST sh build.sh -DSS_SPLIT=96  # one program with your settings
```

| Setting (`-D`) | Effect |
|---|---|
| `SS_SPLIT=n` | graphics lines, 16-184, multiple of 8 (default 128) |
| `SHARED` | shared timer: a tick every `SS_TICK` lines (default 4) plays a tone, toggled by SPACE; the status line shows the ticks in the last frame. Not yet right on hardware |
| `SS_TICK=n` | tick length for `SHARED`, 3-255 |
| `SS_TOFF=n` | timer offset (default 62, see below) |
| `MEASURE` | idle count per frame, 128 frames logged at `ilogb` (read with XRoar's GDB target) |
| `MEASURE NOSPLIT` | the same without the split, for comparison |
| `NOSTAT` | leave out the status line update |
| `HOOKNOP` | shared build with an empty hook, for measuring the library alone |
| `DIAG` | the timer measurements M1-M6 (see `demo/diag.asm`), shown in the console. In the release set as DIAG |

`SS_TOFF` is the timer lines from VBORD to the split, less `SS_SPLIT`. 62 comes from XRoar's 200-line model: 23
lines from VBORD to /FS (also measured on a GIME87, gime-data), 7 of sync and blanking, 34 of top border, less 2.
It put the split on the right line on the GIME87 tried.

`demo/gen_sprite.py` writes the ball (`demo/sprite.inc`); `tools/mkdsk.py` makes the RS-DOS disk image. The
emulator setup used for testing is described in coco-workshop/neo-private, `tools/devenv`.

## Running

`release/SPLIT.DSK`, then `LOADM"SPLIT":EXEC` or `LOADM"DIAG":EXEC` (timer measurements). Keys: letters, digits,
ENTER, LEFT (backspace), CLEAR. Reset to leave. `build/SPLITS.BIN` (shared timer, with a tone; SPACE toggles it) is
built but not on the disk until it works on hardware.

## Versions

The version is in [`VERSION`](VERSION) (vMAJOR.MINOR.PATCH); changes are in [`CHANGELOG.md`](CHANGELOG.md).
Release files: `release/SPLIT.BIN`, `DIAG.BIN`, `SPLIT.DSK`.

## Licence

Software GPL-3.0-or-later ([LICENSE](LICENSE)). Documentation and screenshots CC BY-SA 4.0.
Copyright (c) 2026 Daniel Spears.
