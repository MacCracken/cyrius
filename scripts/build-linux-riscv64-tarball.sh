#!/bin/sh
# Build the riscv64 Linux release tarball: the one builder, called by release.yml's build-riscv64 job, by CI's riscv64
# job and by the rv leg of scripts/cross-os-selfhost.sh, so what they verify is what ships. CHANGELOG [6.8.4]
#
# Usage: sh scripts/build-linux-riscv64-tarball.sh <out_dir>
#   Produces <out_dir>/cyrius-<VERSION>-riscv64-linux.tar.gz (+ .sha256).
# Requires: build/cycc, on x86_64 Linux. Nothing here runs a riscv64 program: the compiler this builds writes the bytes
# the one on the board writes (src/main_riscv64.cyr is both), so no emulator is needed.
set -e

OUT_DIR="${1:?usage: build-linux-riscv64-tarball.sh <out_dir>}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
# A mode of the caller's shell would be built into what ships (gate row E4, bounds_mode_checked.sh).
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE

VER=$(tr -d '[:space:]' < VERSION)
STAGE="cyrius-${VER}-riscv64-linux"
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "error: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
trap 'rm -rf "$WORK"' EXIT

[ -x build/cycc ] || { echo "ERROR: build/cycc missing (run bootstrap first)"; exit 1; }
mkdir -p "$WORK/$STAGE/bin" "$WORK/$STAGE/lib"

# Every cyrius.cyml [release] scripts entry; first, so an entry with no file fails before anything compiles.
sh scripts/release-scripts.sh "$WORK/$STAGE/bin"

# The compiler that runs here and writes riscv64, then the three that are no programs/ source: the compiler, the CLI
# and the cx compiler. The CLI without the stdlib fns it never reaches, as install.sh's `_tool_cc` builds it.
# release-bins.sh builds every other [release] bins entry but cybs (x86_64 assembly).
./build/cycc < src/main_riscv64.cyr > "$WORK/cc_x"
chmod +x "$WORK/cc_x"
"$WORK/cc_x" < src/main_riscv64.cyr > "$WORK/$STAGE/bin/cycc"
CYRIUS_DCE=1 "$WORK/cc_x" < cbt/cyrius.cyr > "$WORK/$STAGE/bin/cyrius"
"$WORK/cc_x" < src/main_cx.cyr > "$WORK/$STAGE/bin/cycc_cx"
sh scripts/release-bins.sh linux-riscv64 "$WORK/$STAGE/bin" "$WORK/cc_x"
chmod +x "$WORK/$STAGE/bin"/*
for b in cycc cyrius cycc_cx; do
    [ "$(od -An -tx1 -j0 -N4 "$WORK/$STAGE/bin/$b" | tr -d ' \n')$(od -An -tx1 -j18 -N2 "$WORK/$STAGE/bin/$b" | tr -d ' \n')" = 7f454c46f300 ] \
        || { echo "ERROR: $b is not a riscv64 ELF"; exit 1; }
done

# The shell twin the compiled cyriusly's `cmdtools` runs, the templates of `cyrius init` and `cyrius port`, the stdlib.
mkdir -p "$WORK/$STAGE/scripts" "$WORK/$STAGE/programs"
cp scripts/cyriusly "$WORK/$STAGE/scripts/"
chmod +x "$WORK/$STAGE/scripts/cyriusly"
cp -r programs/cyrius-init-templates "$WORK/$STAGE/programs/"
sh scripts/release-lib.sh "$WORK/$STAGE/lib" > /dev/null
cp VERSION LICENSE LICENSE-THIRD-PARTY scripts/install.sh "$WORK/$STAGE/"

mkdir -p "$OUT_DIR"
( cd "$WORK" && tar czf "$STAGE.tar.gz" "$STAGE" && sha256sum "$STAGE.tar.gz" > "$STAGE.tar.gz.sha256" )
cp "$WORK/$STAGE.tar.gz" "$WORK/$STAGE.tar.gz.sha256" "$OUT_DIR/"
echo "built $OUT_DIR/$STAGE.tar.gz ($(wc -c < "$OUT_DIR/$STAGE.tar.gz") bytes)"
