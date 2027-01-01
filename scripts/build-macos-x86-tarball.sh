#!/bin/sh
# Build the macOS x86_64 (Intel) release tarball — the SINGLE SOURCE OF TRUTH
# for what ships to Intel-Mac users. Both the release pipeline
# (.github/workflows/release.yml build-macos-x86) and the `cyrius audit`
# cross-OS install gate should call this, so the thing we verify is
# byte-for-byte the thing we ship. Mirror of build-macos-arm64-tarball.sh.
#
# It exists because release.yml's build-macos job shipped only the quality
# tools (cyrfmt/cyrlint/cyrdoc) — NO cycc — so an Intel-Mac user running
# install.sh got no compiler, exactly the "found by ports" hole the arm64
# script was created to close at .38. The x86 Mach-O cycc itself has worked
# (self-hosts byte-identical on `ach`) since the .43-.45 carry-negate +
# main_x86_macho.cyr driver work; this just packages it. See CHANGELOG [6.0.58].
#
# Usage: sh scripts/build-macos-x86-tarball.sh <out_dir>
#   Produces <out_dir>/cyrius-<VERSION>-x86_64-macos.tar.gz (+ .sha256).
# Requires: build/cycc (the x86_64 Linux seed). Runs on Linux — all binaries
# are CROSS-emitted to x86_64 Mach-O via CYRIUS_MACHO=1 (build/cycc emits the
# x86 Mach-O container directly; no aarch64 cross step). Unsigned — the
# installer ad-hoc codesigns them on the target.
set -e

OUT_DIR="${1:?usage: build-macos-x86-tarball.sh <out_dir>}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
# 6.7.9 — every binary it ships is built here from src/ and programs/: an inherited
# CYRIUS_BOUNDS / CYRIUS_POISON would ship a bounds-checked / poison-mode toolchain
# (gate row E4, tests/gates/frontend/bounds_mode_checked.sh). CHANGELOG [6.7.9]
# 6.7.10 — CYRIUS_COVERAGE too: an inherited execution-coverage mode would instrument (or, with no
# CYRIUS_COVERAGE_FILE, refuse) every compile below. CHANGELOG [6.7.10]
# 6.7.20 — CYRIUS_DCE and CYRIUS_PIE too, the two other compile() modes that change what cycc
# emits: an inherited one built a compacted / position-independent compiler. CHANGELOG [6.7.20]
# 6.8.8 — CYRIUS_RELEASE too: an inherited 0 builds src/main.cyr plain, over its `#release`. CHANGELOG [6.8.8]
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE

VER=$(tr -d '[:space:]' < VERSION)
STAGE="cyrius-${VER}-x86_64-macos"
# v6.6.6: CHECKED — an unchecked mktemp leaves the variable EMPTY on a full or unwritable
# temp dir, and every "$V/x" below then becomes "/x". CHANGELOG [6.6.6]
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "error: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
trap 'rm -rf "$WORK"' EXIT

[ -x build/cycc ] || { echo "ERROR: build/cycc missing (run bootstrap first)"; exit 1; }

mkdir -p "$WORK/$STAGE/bin" "$WORK/$STAGE/lib"

# Every cyrius.cyml [release] scripts entry, read from the manifest: a hand-copied subset left
# cyrius-watch.sh out of every macOS tarball (the user's decision D4, 2026-10-15: ship every
# entry). First, so an entry with no file fails the build before anything compiles. CHANGELOG [6.7.12]
sh scripts/release-scripts.sh "$WORK/$STAGE/bin"

# The compiler that RUNS on Intel macOS (native x86_64 Mach-O, from the
# dedicated x86 macho driver — carries the .44 DCE-stub fix + .43 carry-negate
# keystone). build/cycc + CYRIUS_MACHO=1 emits the x86 Mach-O directly.
cat src/main_x86_macho.cyr | CYRIUS_MACHO=1 ./build/cycc > "$WORK/$STAGE/bin/cycc"
# The wrapper, cross-emitted to x86_64 Mach-O without the stdlib fns it never reaches, as the arm64 one is. CHANGELOG [6.8.6]
cat cbt/cyrius.cyr | CYRIUS_DCE=1 CYRIUS_MACHO=1 ./build/cycc > "$WORK/$STAGE/bin/cyrius"
# Every other cyrius.cyml [release] bins entry, read from the manifest and arch-checked by
# scripts/release-bins.sh (see the arm64 builder): bin/cyriusly is the compiled version manager, its
# shell twin scripts/cyriusly. CHANGELOG [6.7.16]
sh scripts/release-bins.sh macos-x86_64 "$WORK/$STAGE/bin" ./build/cycc
# cx: both cxvm (RUNTIME) + cycc_cx (COMPILER) ship — v6.4.22 fixed cycc_cx's
# Mach-O cross-native brk-fault (now mmap per-target). x86-macOS users can
# build+run .cyx natively. (cycc_cx line is separate — src/main_cx.cyr, a fork.)
cat src/main_cx.cyr | CYRIUS_MACHO=1 ./build/cycc > "$WORK/$STAGE/bin/cycc_cx"
chmod +x "$WORK/$STAGE/bin"/*
# 6.7.3 (the cyriusly cmdtools CWD-script bug): the shell twin at scripts/ — install.sh lands it at
# versions/<v>/scripts/cyriusly, where the compiled bin/cyriusly's `cmdtools` runs it, the one layout
# every POSIX slot has and scripts/verify-store.sh judges
mkdir -p "$WORK/$STAGE/scripts"
cp scripts/cyriusly "$WORK/$STAGE/scripts/"
chmod +x "$WORK/$STAGE/scripts/cyriusly"

# Validate the Mach-O binaries this builder compiles itself (magic cffaedfe = MH_MAGIC_64, cputype
# 07000001 = CPU_TYPE_X86_64) — refuse to package a non-x86 / empty artifact. release-bins.sh checks
# its own the same way.
for b in cycc cyrius cycc_cx; do
    f="$WORK/$STAGE/bin/$b"
    magic=$(xxd -l4 -p "$f" | tr -d ' \n')
    cput=$(xxd -s4 -l4 -p "$f" | tr -d ' \n')
    [ "$magic" = "cffaedfe" ] || { echo "ERROR: $b wrong magic ($magic)"; exit 1; }
    [ "$cput" = "07000001" ]  || { echo "ERROR: $b not x86_64 ($cput)"; exit 1; }
done

# Full stdlib + macOS-specific modules.
sh scripts/release-lib.sh "$WORK/$STAGE/lib" >/dev/null
cp lib/syscalls_macos.cyr lib/alloc_macos.cyr "$WORK/$STAGE/lib/"
cp VERSION LICENSE LICENSE-THIRD-PARTY "$WORK/$STAGE/"
# v6.0.60: cyrius-init scaffolding templates (see arm64 builder). Resolved at
# <install-root>/programs/cyrius-init-templates by the cyrius-init binary.
mkdir -p "$WORK/$STAGE/programs"
cp -r programs/cyrius-init-templates "$WORK/$STAGE/programs/"
# No README: this line used to copy scripts/macos-x86-README.md, a file that never existed, so
# it silently copied nothing (scripts/macos-arm64-README.md is Apple-Silicon-specific).
# tests/gates/toolchain/tarball_inputs_exist.sh refuses such a line. CHANGELOG [6.6.20]

mkdir -p "$OUT_DIR"
( cd "$WORK" && tar czf "$STAGE.tar.gz" "$STAGE" && sha256sum "$STAGE.tar.gz" > "$STAGE.tar.gz.sha256" )
cp "$WORK/$STAGE.tar.gz" "$WORK/$STAGE.tar.gz.sha256" "$OUT_DIR/"
echo "built $OUT_DIR/$STAGE.tar.gz ($(wc -c < "$OUT_DIR/$STAGE.tar.gz") bytes)"
