#!/bin/sh
# scripts/seed-derive-cycc.sh — prove `build/cycc` is machine-derivable from
# the ~29 KB seed (the seed-chain cycc hardening item resolution, 2026-06-20). No bridge rung.
#
# Chain:
#   bootstrap/asm (seed) assembles bootstrap/cybs.cyr  -> cybs
#   CLOSURE:  cybs compiles bootstrap/asm.cyr           == bootstrap/asm
#   cybs compiles src/main.cyr                          -> gen1 (a working cycc)
#   gen1 compiles src/main.cyr                          -> gen2
#   gen2 == build/cycc        (the committed cycc IS seed-derived)
#   gen2 compiles src/main.cyr -> gen3 ; gen2 == gen3   (self-host fixpoint)
#
# SCOPE — this is SINGLE-ROOT CLOSURE validation, NOT diverse double
# compilation. It takes the committed bootstrap/asm binary as the TRUSTED root
# and proves the whole downstream chain is consistent with it (asm assembles
# cybs; cybs reproduces asm; cybs compiles main.cyr to a cycc that self-hosts to
# build/cycc). It does NOT re-derive the asm binary from source — so a backdoor
# baked into the committed asm binary itself would pass here.
#
# The INDEPENDENT re-derivation of the asm root (the diverse leg that defeats a
# Thompson "trusting-trust" tamper IN the asm binary) is a SEPARATE step:
# bootstrap/verify.sh rebuilds bootstrap/asm from the archived Rust seed
# (archive/seed/) and checks byte-identity. Run that on a clean machine to trust
# the asm binary; THEN this script proves build/cycc descends from it. Full
# trusting-trust resistance = BOTH legs. This script (in the trust-root-attest
# CI job, alongside build-cycc-verify.sh's build/cycc self-host fixpoint) is the
# closure leg only — CI does not run verify.sh (no Rust on the build path).
#
# Exit: 0 = all pass; 1 = a build step failed or a comparison diverged. A compile that fails is named, with what it said.

set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# 6.7.8 (C2-7) — the bounds-checked mode belongs to the CALLER's shell, never to a self-build: an
# inherited CYRIUS_BOUNDS=1 would switch it on for every compile below. A gate that tests the mode
# sets it itself.
# 6.7.10 — CYRIUS_COVERAGE too: an inherited execution-coverage mode would instrument (or, with no
# CYRIUS_COVERAGE_FILE, refuse) every compile below. CHANGELOG [6.7.10]
# 6.7.20 — CYRIUS_DCE and CYRIUS_PIE too, the two other compile() modes that change what cycc
# emits: an inherited one built a compacted / position-independent compiler. CHANGELOG [6.7.20]
# 6.8.8 — CYRIUS_RELEASE too: an inherited 0 builds src/main.cyr plain, over its `#release`. CHANGELOG [6.8.8]
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE
# 6.7.8 — so does the allocator poison mode: the compiler includes lib/alloc.cyr, which reads
# CYRIUS_POISON (`1` on; `0` or empty off; any other value refused — 6.7.11), so an inherited `1`
# builds a poison-mode compiler that is not build/cycc, and any other non-0 value stops the build.
# Unset, not blanked. Gate: tests/gates/toolchain/selfbuild_poison_scrubbed.sh
unset CYRIUS_POISON

SEED="bootstrap/asm"
[ -f "$SEED" ] || { echo "ERROR: $SEED missing" >&2; exit 1; }
[ -f build/cycc ] || { echo "ERROR: build/cycc missing" >&2; exit 1; }
chmod +x "$SEED" 2>/dev/null || true

# v6.6.6: CHECKED — an unchecked mktemp leaves the variable EMPTY on a full or unwritable
# temp dir, and every "$V/x" below then becomes "/x". CHANGELOG [6.6.6]
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "error: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
trap "rm -rf $TMP" EXIT

echo "=== seed -> cybs -> cycc derivation (seed: $(wc -c < "$SEED") bytes) ==="

echo "  [1/6] seed assembles bootstrap/cybs.cyr -> cybs"
cat bootstrap/cybs.cyr | "$SEED" > "$TMP/cybs"
chmod +x "$TMP/cybs"

echo "  [2/6] closure: cybs(bootstrap/asm.cyr) == bootstrap/asm"
cat bootstrap/asm.cyr | "$TMP/cybs" > "$TMP/asm2"
if ! cmp -s "$TMP/asm2" "$SEED"; then
    echo "  FAIL: closure broken — cybs does not reproduce the seed" >&2
    exit 1
fi

echo "  [3/6] cybs compiles src/main.cyr -> gen1"
cat src/main.cyr | "$TMP/cybs" > "$TMP/gen1"
chmod +x "$TMP/gen1"

# 6.8.8 — what gen1 and gen2 say goes into files, for step 6: a compile that failed (a knob that cycc refuses, CYRIUS_IR=3
# in the shell) ended the script at step 4 without a word. compile <out> <compiler> <its stderr, a file>
compile() {
    _rc=0; "$2" < src/main.cyr > "$1" 2> "$3" || _rc=$?
    if [ "$_rc" -ne 0 ]; then
        echo "  FAIL: $(basename "$2") does not compile src/main.cyr (exit $_rc):" >&2
        head -10 "$3" >&2
        exit 1
    fi
    chmod +x "$1"
}

echo "  [4/6] gen1 compiles src/main.cyr -> gen2 ; gen2 == build/cycc"
compile "$TMP/gen2" "$TMP/gen1" "$TMP/gen1.err"
if ! cmp -s "$TMP/gen2" build/cycc; then
    echo "  FAIL: seed-derived cycc != committed build/cycc" >&2
    echo "        gen2:       $(sha256sum "$TMP/gen2" | cut -d' ' -f1)" >&2
    echo "        build/cycc: $(sha256sum build/cycc | cut -d' ' -f1)" >&2
    exit 1
fi

echo "  [5/6] fixpoint: gen2 compiles src/main.cyr -> gen3 ; gen2 == gen3"
compile "$TMP/gen3" "$TMP/gen2" "$TMP/gen2.err"
if ! cmp -s "$TMP/gen2" "$TMP/gen3"; then
    echo "  FAIL: self-host fixpoint diverged" >&2
    exit 1
fi

# ⛔ 6.6.17 — gen2 == build/cycc proves gen1 EMITTED the right bytes, not that gen1 COMPUTED
# everything right. Until cybs's lexer arm for `_` (6.6.17) its lexer dropped the leading `_`s
# of EVERY name (`fn aq` / `fn _aq` were one fn, a local `_fi` the same slot as `fi`), so in
# _PARSE_FN_DEF_IMPL gen1 recorded every fn's code end at
# the wrong index, and the only trace for many releases was its DCE note (57 unreachable fns
# where cycc says 73). It turned into wrong BYTES the day the compiler passed 2048 fns and the
# fn table grew (the stray write overran into `_fnt_structmask`). gen1 must say what gen2 says.
echo "  [6/6] gen1 and gen2 report the same diagnostics compiling src/main.cyr"
if ! cmp -s "$TMP/gen1.err" "$TMP/gen2.err"; then
    echo "  FAIL: the seed-built gen1 computes differently from cycc (gen2) — a cybs miscompile" >&2
    diff "$TMP/gen1.err" "$TMP/gen2.err" | head -10 >&2
    exit 1
fi

echo ""
echo "=== OK: build/cycc is machine-derivable from the $(wc -c < "$SEED")-byte seed ==="
