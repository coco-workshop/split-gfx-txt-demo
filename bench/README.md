# bench: what the split's and the sound's interrupts cost

[`firqcost.asm`](firqcost.asm) measures how much CPU time is left for the program under two ways of timing a
split (and a sampled sound) on a CoCo 3:

- **HBORD on every line:** the GIME's horizontal border interrupt as the FIRQ, once a line (about 15,700 a second);
  the FIRQ counts the lines to the split, and plays a sample every 2nd or 4th line.
- **The GIME timer on the line clock** (what [`lib/split.asm`](../lib/split.asm) uses): an interrupt only when one
  is wanted, once a frame for the split, or once every 2 or 4 lines for the sound.

The main loop counts round and round for 30 frames under each setup in turn. Its count against the count with no
FIRQ at all is the share of the CPU left. Frames are counted by an IRQ on VBORD in every setup, the same small cost
in each. Every sample is the same work in every setup (a byte from a table to the DAC, a 16-bit count), so the
setups differ only in how the FIRQs are timed.

| Setup | What it does |
|---|---|
| 0 BASE | no FIRQ |
| 1 HB | HBORD every line: count the lines, the split (a border colour write) at line 128 |
| 2 HB/2 | the same, and a sample every 2nd line |
| 3 HB/4 | the same, and a sample every 4th line |
| 4 TM1 | the timer, once a frame (the split) |
| 5 TM/2 | the timer every 2 lines, a sample each |
| 6 TM/4 | the timer every 4 lines, a sample each |

Build and run:

```sh
lwasm -9 --format=decb -o build/FIRQCOST.BIN bench/firqcost.asm
python3 tools/mkdsk.py build/FIRQCOST.DSK build/FIRQCOST.BIN
```

then `LOADM"FIRQCOST":EXEC`. It takes about 8 seconds and shows a table. The counts are also in memory at `res`
(4 bytes a setup: loop count, samples).

## Results

Measured in **XRoar 1.13.1** (CoCo 3, 1.79 MHz), 2026-12-17. **Not yet run on a real CoCo 3.**

| Setup | Loops | Samples (30 frames) | CPU left, 1987 GIME | CPU left, 1986 GIME |
|---|---|---|---|---|
| 0 BASE | 42,739 | 0 | 100.0% | 100.0% |
| 1 HB | 28,810 | 0 | 67.4% | 67.4% |
| 2 HB/2 | 11,335 | 3,945 | 26.5% | 26.5% |
| 3 HB/4 | 18,190 | 1,972 | 42.5% | 42.5% |
| 4 TM1 | 42,673 | 0 | 99.8% | 99.8% |
| 5 TM/2 | 26,395 | 3,945 | 61.7% | 74.5% (2,630 samples: every 3 lines) |
| 6 TM/4 | 34,568 | 1,973 | 80.8% | 80.8% |

What they show (in XRoar):
- Counting lines with HBORD costs about **a third of the CPU** before anything else is done (67.4% left), against
  about 0.2% for one timer interrupt a frame.
- With a sound, the gap stays: a sample every 2 lines leaves 26.5% with HBORD and 61.7% with the timer; every 4
  lines, 42.5% against 80.8%. The samples themselves cost the same; the difference is the FIRQs on the lines in
  between.
- On the 1986 GIME's count (n+2 lines), the timer can't run every 2 lines: reload 0 stops it, so the shortest period
  is 3 lines (setup 5 then plays 2,630 samples, not 3,945).
- The border colour change at the split was not checked by eye here: these figures are CPU time only.

The figures depend on the handler's code: this one is short (an HBORD FIRQ that doesn't play a sample does
`TST $FF93`, `DEC`, a branch and `RTI`), so a real one costs at least as much.
