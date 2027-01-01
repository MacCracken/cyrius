#!/bin/sh
# Bootstrap the Cyrius toolchain from the committed asm binary.
# Requires: a machine that starts x86_64 Linux programs, sh, and cat, chmod, cmp, mkdir, od, tr, uname and wc. Nothing else.
#
# Produces: build/cybs (bootstrap compiler) and build/asm (assembler)
# After this, compile any .cyr program with:
#   cat program.cyr | ./build/cybs > program && chmod +x program

set -e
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
# CYRIUS_POISON (`1` on; `0` or empty off; any other value refused — 6.7.11). cybs and asm read no
# environment, so nothing below sees it today; unset here like every self-build script, so a
# compile added later cannot.
# Gate: tests/gates/toolchain/selfbuild_poison_scrubbed.sh
unset CYRIUS_POISON
DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$DIR")"

# Validate inputs
if [ ! -f "$DIR/asm" ]; then
    echo "ERROR: bootstrap/asm not found" >&2
    exit 1
fi
if [ ! -f "$DIR/cybs.cyr" ]; then
    echo "ERROR: bootstrap/cybs.cyr not found" >&2
    exit 1
fi

# The seed is a program for x86_64 Linux, and everything built below is too. It is started to find out whether this machine
# can: `uname` is not asked, for a machine with an x86_64 emulator can bootstrap. The question is scripts/install.sh's, word
# for word (its comment says why it looks for the ELF header). Through 6.8.3 this ended in "Exec format error" and left an
# empty build/cybs. The sources named are the ones `_self_host_src()` (cbt/build.cyr) gives those machines; the gate
# tests/gates/toolchain/self_host_src_per_target.sh compares them. CHANGELOG [6.8.4]
_seed_starts() {   # _seed_starts <the seed>
    [ -f "$1" ] || return 0
    chmod +x "$1" 2>/dev/null || true
    [ "$("$1" < /dev/null 2>/dev/null | od -An -tx1 -N4 | tr -d ' \n')" = 7f454c46 ]
}
if ! _seed_starts "$DIR/asm"; then
    _on="$(uname -s) $(uname -m)"
    if [ "$_on" = "Linux x86_64" ]; then   # the machine can; "Permission denied" was thrown away
        _why=$( ( "$DIR/asm" < /dev/null > /dev/null ) 2>&1 | tail -1 ) || true
        echo "ERROR: bootstrap/asm, the seed, does not start here: ${_why:-it started and wrote no program}; is this directory on a file system mounted noexec?" >&2
        exit 1
    fi
    echo "ERROR: bootstrap/asm, the seed, is an x86_64 Linux program, and this machine ($_on) cannot start it. Nothing was built" >&2
    echo "  Install a release instead: sh scripts/install.sh" >&2
    _sign=""
    case "$_on" in
        "Linux riscv64") _own=src/main_riscv64.cyr ;;
        "Linux aarch64") _own=src/main_aarch64_native.cyr ;;
        "Darwin arm64")  _own=src/main_aarch64_macho.cyr; _sign=" && codesign -s - -f cycc.new" ;;   # unsigned, it is killed
        "Darwin x86_64") _own=src/main_x86_macho.cyr ;;
        *) _own="" ;;
    esac
    [ -z "$_own" ] || echo "  The compiler it installs builds this checkout's: \"${CYRIUS_HOME:-$HOME/.cyrius}/bin/cycc\" < $_own > cycc.new$_sign" >&2
    exit 1
fi
mkdir -p "$ROOT/build"

echo "=== Cyrius Bootstrap ==="
echo "Seed: $DIR/asm ($(wc -c < "$DIR/asm") bytes)"

# Step 1: Assemble the bootstrap compiler from source
echo "Assembling cybs..."
cat "$DIR/cybs.cyr" | "$DIR/asm" > "$ROOT/build/cybs"
chmod +x "$ROOT/build/cybs"
SZ=$(wc -c < "$ROOT/build/cybs")
echo "  -> build/cybs ($SZ bytes)"
if [ "$SZ" -lt 10000 ]; then echo "ERROR: cybs output truncated" >&2; exit 1; fi

# Step 2: Compile the assembler from source (self-hosting verification)
echo "Compiling asm..."
cat "$DIR/asm.cyr" | "$ROOT/build/cybs" > "$ROOT/build/asm"
chmod +x "$ROOT/build/asm"
SZ=$(wc -c < "$ROOT/build/asm")
echo "  -> build/asm ($SZ bytes)"
if [ "$SZ" -lt 20000 ]; then echo "ERROR: asm output truncated" >&2; exit 1; fi

# Step 3: Verify bootstrap closure
echo "Verifying bootstrap closure..."
cat "$DIR/cybs.cyr" | "$ROOT/build/asm" > "$ROOT/build/cybs_check"
if cmp -s "$ROOT/build/cybs" "$ROOT/build/cybs_check"; then
    echo "  PASS: cybs assembled by build/asm matches cybs assembled by seed"
else
    echo "  FAIL: bootstrap mismatch!"
    exit 1
fi

echo ""
echo "Bootstrap complete. Toolchain ready:"
echo "  Compiler: $ROOT/build/cybs"
echo "  Assembler: $ROOT/build/asm"
echo ""
echo "Usage:"
echo "  cat program.cyr | ./build/cybs > program && chmod +x program"
echo "  cat assembly.cyr | ./build/asm > binary && chmod +x binary"
