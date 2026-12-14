#!/bin/sh
# build.sh - build the demo programs with lwtools (lwasm).
#   sh build.sh                 the release set: SPLIT (80 columns),
#                               SPLIT40 (40 columns), SPLITS (shared timer,
#                               a tone), DIAG (timer measurements), all on
#                               SPLIT.DSK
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
    one SPLIT40 -DSS_COLS=40
    one SPLITS -DSHARED
    one DIAG -DDIAG
    python3 tools/mkdsk.py build/SPLIT.DSK build/SPLIT.BIN build/SPLIT40.BIN build/SPLITS.BIN build/DIAG.BIN
    ls -l build/SPLIT.BIN build/SPLIT40.BIN build/SPLITS.BIN build/DIAG.BIN build/SPLIT.DSK
fi
