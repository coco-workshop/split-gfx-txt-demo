#!/bin/sh
# build.sh - build the demo programs with lwtools (lwasm).
#   sh build.sh                 the release set: SPLIT (owned timer), DIAG
#                               (timer measurements), on SPLIT.DSK; SPLITS
#                               (shared timer, a tone) is built too but left
#                               off the disk until it works on hardware
#   NAME=X sh build.sh ARGS     one program, build/X.BIN (+ X.DSK), with
#                               lwasm settings, e.g. -DSS_SPLIT=96
#   LWASM  path to lwasm (default: lwasm on PATH, else the devenv build)
# Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-$(command -v lwasm || echo /home/claude/tools/src/lwtools-4.25/lwasm/lwasm)}
mkdir -p build
(cd demo && python3 gen_sprite.py)
one() {
    n=$1; shift
    (cd demo && "$LWASM" -9 --format=decb "$@" -o ../build/$n.BIN --list=../build/$n.lst demo.asm)
}
if [ -n "$NAME" ]; then
    one "$NAME" "$@"
    python3 tools/mkdsk.py build/$NAME.DSK build/$NAME.BIN
    ls -l build/$NAME.BIN
else
    one SPLIT
    one SPLITS -DSHARED
    one DIAG -DDIAG
    python3 tools/mkdsk.py build/SPLIT.DSK build/SPLIT.BIN build/DIAG.BIN
    ls -l build/SPLIT.BIN build/SPLITS.BIN build/DIAG.BIN build/SPLIT.DSK
fi
