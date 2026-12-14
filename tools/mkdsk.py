#!/usr/bin/env python3
"""mkdsk.py - make a 35-track RS-DOS (Disk Extended Color BASIC) disk image.

    mkdsk.py OUT.DSK FILE [FILE ...]

Each FILE is copied as is. Its RS-DOS name comes from the file name (8.3,
upper case). .BIN files are stored as machine language (type 2, binary),
.BAS files as BASIC (type 0, binary); anything else as data (type 1).

Layout: 35 tracks x 18 sectors x 256 bytes = 161280 bytes. Track 17 holds
the directory: sector 2 the granule table (68 granules of 9 sectors),
sectors 3-11 the directory entries (32 bytes each).
Licence: GPL-3.0-or-later
"""
import os, sys

TRACKS, SECTORS, SSIZE = 35, 18, 256
DIRTRACK = 17
GRANS = 68

def gran_offset(g):
    track = g // 2 if g < 34 else g // 2 + 1         # track 17 is the directory
    return (track * SECTORS + (g % 2) * 9) * SSIZE

def make(out, files):
    disk = bytearray(b"\xff" * (TRACKS * SECTORS * SSIZE))
    fat = bytearray(b"\xff" * GRANS)
    dirents = []
    nextg = 0
    order = [g for g in range(GRANS)]                 # simple: fill from granule 0
    for path in files:
        data = open(path, "rb").read()
        base = os.path.basename(path).upper()
        name, _, ext = base.partition(".")
        assert 1 <= len(name) <= 8 and len(ext) <= 3, base
        ftype = {"BIN": 2, "BAS": 0}.get(ext, 1)
        nsect = max(1, -(-len(data) // SSIZE))
        ngran = -(-nsect // 9)
        grans = order[nextg:nextg + ngran]
        assert len(grans) == ngran, "disk full"
        nextg += ngran
        for i, g in enumerate(grans):
            chunk = data[i * 9 * SSIZE:(i + 1) * 9 * SSIZE]
            off = gran_offset(g)
            disk[off:off + len(chunk)] = chunk
            if i < ngran - 1:
                fat[g] = grans[i + 1]
            else:
                fat[g] = 0xC0 + (nsect - 9 * (ngran - 1))
        last = len(data) - (nsect - 1) * SSIZE
        ent = bytearray(32)
        ent[0:8] = name.ljust(8).encode()
        ent[8:11] = ext.ljust(3).encode()
        ent[11] = ftype
        ent[12] = 0x00                               # binary
        ent[13] = grans[0]
        ent[14:16] = last.to_bytes(2, "big")
        dirents.append(ent)
    assert len(dirents) <= 72
    base = DIRTRACK * SECTORS * SSIZE
    disk[base:base + SECTORS * SSIZE] = b"\xff" * (SECTORS * SSIZE)
    fsec = base + 1 * SSIZE                           # sector 2
    disk[fsec:fsec + SSIZE] = bytes(SSIZE)
    disk[fsec:fsec + GRANS] = fat
    dsec = base + 2 * SSIZE                           # sectors 3-11
    for i, ent in enumerate(dirents):
        disk[dsec + 32 * i:dsec + 32 * (i + 1)] = ent
    open(out, "wb").write(disk)

if __name__ == "__main__":
    make(sys.argv[1], sys.argv[2:])
