#!/bin/sh
# Build the macOS arm64 (Apple Silicon) release tarball — the SINGLE
# SOURCE OF TRUTH for what ships to macOS users. Both the release
# pipeline (.github/workflows/release.yml build-macos-arm64) and the
# `cyrius audit` cross-OS install gate call this, so the thing we verify
# is byte-for-byte the thing we ship. It exists because the old release
# job shipped only a `smoke.macho` toy — every macOS install got NO
# compiler, undetected until a user installed on Apple Silicon and got
# nothing ("found by ports"). See CHANGELOG [6.0.38].
#
# Usage: sh scripts/build-macos-arm64-tarball.sh <out_dir>
#   Produces <out_dir>/cyrius-<VERSION>-aarch64-macos.tar.gz (+ .sha256).
# Requires: build/cycc (the x86_64 Linux seed compiler). Runs on Linux —
# all binaries are CROSS-emitted to arm64 Mach-O; they are unsigned (the
# installer ad-hoc codesigns them on the target).
set -e

OUT_DIR="${1:?usage: build-macos-arm64-tarball.sh <out_dir>}"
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
STAGE="cyrius-${VER}-aarch64-macos"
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

# Build the aarch64-emitting cross-compiler (Linux ELF; emits arm64).
cat src/main.cyr          | ./build/cycc > "$WORK/cc_l"  && chmod +x "$WORK/cc_l"
cat src/main_aarch64.cyr  | "$WORK/cc_l" > "$WORK/cc_x"  && chmod +x "$WORK/cc_x"

# The compiler that RUNS on macOS (native Mach-O, from the macho driver —
# carries the v6.0.37 auto-call-main fix). `cycc` and `cycc_aarch64` are
# the same native arm64 binary (no separate x86 cycc on Apple Silicon).
cat src/main_aarch64_macho.cyr | CYRIUS_MACHO_ARM=1 "$WORK/cc_x" > "$WORK/$STAGE/bin/cycc"
cp "$WORK/$STAGE/bin/cycc" "$WORK/$STAGE/bin/cycc_aarch64"
# The wrapper, cross-emitted to arm64 Mach-O without the stdlib fns it never reaches, as every CLI is built
# (install.sh's `_tool_cc`). CHANGELOG [6.8.4]
cat cbt/cyrius.cyr | CYRIUS_DCE=1 CYRIUS_MACHO_ARM=1 "$WORK/cc_x" > "$WORK/$STAGE/bin/cyrius"
# Every other cyrius.cyml [release] bins entry, read from the manifest and arch-checked by
# scripts/release-bins.sh: this builder built a hand list (cyrfmt cyrlint cyrdoc cyrius-init cyrsign
# cxvm cyaudit cyrius_api_surface), so a macOS binary install had no cyrius-lsp, ark, cyrld,
# ts_test_runner or cyrsign-efi. bin/cyriusly is now the compiled version manager, as on Linux; its
# shell twin is scripts/cyriusly below. (v6.6.5's round-3 review had added cyaudit +
# cyrius_api_surface to that hand list: `cyrius vet`, `deny` and `api-surface` said "tool not found".)
# tests/gates/toolchain/cli_args_never_dropped.sh axis 15 holds this builder to the manifest.
# CHANGELOG [6.7.16]
sh scripts/release-bins.sh macos-arm64 "$WORK/$STAGE/bin" "$WORK/cc_x"
# cx: both the RUNTIME (cxvm) and the COMPILER (cycc_cx) ship — a binary-install
# macOS user can `cyrius build --target=cx` AND `cyrius run *.cyx`. v6.4.22 fixed
# cycc_cx's Mach-O cross-native fault (the arena used brk, which XNU lacks → now
# mmap per-target); verified on ecb (native compile→run round-trip).
# cycc_cx source is src/main_cx.cyr (a fork), not programs/cycc_cx.cyr — own line.
cat src/main_cx.cyr | CYRIUS_MACHO_ARM=1 "$WORK/cc_x" > "$WORK/$STAGE/bin/cycc_cx"
chmod +x "$WORK/$STAGE/bin"/*
# 6.7.3 (the cyriusly cmdtools CWD-script bug): the shell twin at scripts/ — install.sh lands it at
# versions/<v>/scripts/cyriusly, where the compiled bin/cyriusly's `cmdtools` runs it, the one layout
# every POSIX slot has and scripts/verify-store.sh judges
mkdir -p "$WORK/$STAGE/scripts"
cp scripts/cyriusly "$WORK/$STAGE/scripts/"
chmod +x "$WORK/$STAGE/scripts/cyriusly"

# Validate the Mach-O binaries this builder compiles itself (magic cffaedfe, cputype 0x0100000C) —
# refuse to package a non-arm64 / empty artifact. release-bins.sh checks its own the same way.
for b in cycc cycc_aarch64 cyrius cycc_cx; do
    f="$WORK/$STAGE/bin/$b"
    magic=$(xxd -l4 -p "$f" | tr -d ' \n')
    cput=$(xxd -s4 -l4 -p "$f" | tr -d ' \n')
    [ "$magic" = "cffaedfe" ] || { echo "ERROR: $b wrong magic ($magic)"; exit 1; }
    [ "$cput" = "0c000001" ]  || { echo "ERROR: $b not arm64 ($cput)"; exit 1; }
done

# Full stdlib + macOS-specific modules.
sh scripts/release-lib.sh "$WORK/$STAGE/lib" >/dev/null
cp lib/syscalls_macos.cyr lib/alloc_macos.cyr "$WORK/$STAGE/lib/"
cp VERSION LICENSE LICENSE-THIRD-PARTY "$WORK/$STAGE/"
# v6.0.60: cyrius-init scaffolding templates. The cyrius-init binary resolves
# them at <install-root>/programs/cyrius-init-templates (via F_GETPATH of its
# own path); install.sh lands them in versions/<v>/programs/. Without these the
# binary fell through to the bash shim ("VERSION lookup failed").
mkdir -p "$WORK/$STAGE/programs"
cp -r programs/cyrius-init-templates "$WORK/$STAGE/programs/"
[ -f scripts/macos-arm64-README.md ] && cp scripts/macos-arm64-README.md "$WORK/$STAGE/README.md"

mkdir -p "$OUT_DIR"
( cd "$WORK" && tar czf "$STAGE.tar.gz" "$STAGE" && sha256sum "$STAGE.tar.gz" > "$STAGE.tar.gz.sha256" )
cp "$WORK/$STAGE.tar.gz" "$WORK/$STAGE.tar.gz.sha256" "$OUT_DIR/"
echo "built $OUT_DIR/$STAGE.tar.gz ($(wc -c < "$OUT_DIR/$STAGE.tar.gz") bytes)"
