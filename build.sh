#!/bin/sh
# build.sh - build SPLIT.BIN with lwtools (lwasm).
#   LWASM  path to lwasm (default: lwasm on PATH, else the devenv build)
#   extra arguments go to lwasm, e.g.  sh build.sh -DSPLIT=96
# Output: build/SPLIT.BIN, build/SPLIT.DSK and build/split.lst
# Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-$(command -v lwasm || echo /home/claude/tools/src/lwtools-4.25/lwasm/lwasm)}
mkdir -p build
(cd src && python3 gen_sprite.py)
"$LWASM" -9 --format=decb "$@" -o build/SPLIT.BIN --list=build/split.lst src/split.asm
python3 tools/mkdsk.py build/SPLIT.DSK build/SPLIT.BIN
ls -l build/SPLIT.BIN build/SPLIT.DSK
