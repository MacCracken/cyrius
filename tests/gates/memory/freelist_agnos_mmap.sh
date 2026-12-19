#!/bin/sh
# tests/gates/memory/freelist_agnos_mmap.sh — v6.3.31 freelist agnos mmap-ABI gate.
#
# `lib/freelist.cyr`'s two mmap sites must dispatch by target: agnos `mmap#27` is
# SINGLE-ARG (length in arg1/rdi; kernel ignores addr/prot/flags/fd/off), while
# Linux/BSD mmap is 6-arg (length in arg2/rsi, addr=0 in arg1/rdi). The pre-fix
# freelist used the 6-arg form on agnos → length landed as arg1=0 → mmap returned 0
# → first store derefs NULL → SIGSEGV on every agnos `fl_alloc` consumer (libro's
# audit chain, sigil's crypto; found via mirshi-fanout running descent).
#
# Asserts: (1) the DEFAULT (Linux) freelist runs correct — a small (arena) + large
# (direct) alloc round-trip exits 42; (2) the same program built for agnos RUNS against the
# in-tree fake kernel (tests/fixtures/agnos_sctrace.cyr, mode `cli`: it logs each syscall and
# maps mmap#27's a1 bytes): it exits 42, and both its mappings hand the length in a1;
# (3) source integrity — every raw mmap is in `_fl_mmap`'s two branches.
#
# 6.7.22 (test-suite pass D) — (2) only compiled, and (3) read comments as code: an agnos branch
# commented out passed the gate. The comments are dropped, and the agnos calls are read off the
# kernel's side. The mutants: the agnos branch commented out, its length in the second argument, a
# site that maps on its own, and a large block mapped with a length of 0. CHANGELOG [6.7.22]
# mutant: agnos_branch_gone lib/freelist.cyr _fl_mmap "return syscall(SYS_MMAP, length);" => "# return syscall(SYS_MMAP, length);" -> "(2) the agnos build"
# mutant: agnos_length_second lib/freelist.cyr _fl_mmap "return syscall(SYS_MMAP, length);" => "return syscall(SYS_MMAP, 0, length);" -> "(2) the agnos build"
# mutant: site_maps_itself lib/freelist.cyr - "        var na = _fl_mmap(FL_ARENA_SIZE);\n" => "#ifdef CYRIUS_TARGET_AGNOS\n        var na = syscall(SYS_MMAP, FL_ARENA_SIZE);\n#endif\n#ifndef CYRIUS_TARGET_AGNOS\n        var na = _fl_mmap(FL_ARENA_SIZE);\n#endif\n" -> "(3) expected exactly 2 raw mmap"
# mutant: large_not_mapped lib/freelist.cyr fl_alloc "var blk = _fl_mmap(mlen);" => "var blk = _fl_mmap(0);" -> "(1) Linux fl_alloc round-trip"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: freelist_agnos_mmap: no compiler at $CC"; exit 1; }
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "FAIL: freelist_agnos_mmap: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/fl.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/mmap.cyr"
include "lib/freelist.cyr"
fn main(): i64 {
    var p = fl_alloc(32);          # small → arena mmap
    store64(p, 12345);
    var big = fl_alloc(200000);    # large → direct mmap
    store64(big, 67890);
    if (load64(p) != 12345) { return 1; }
    if (load64(big) != 67890) { return 2; }
    return 42;
}
EOF

# (1) default Linux path runs correct (small arena + large direct alloc round-trip).
"$CC" < "$TMP/fl.cyr" > "$TMP/fl_lin" 2>/dev/null && [ -s "$TMP/fl_lin" ] || { echo "FAIL: (1) Linux freelist build"; exit 1; }
# `el=0; … || el=$?`: the probe exits 42 when it passes, so under bash -eo pipefail a bare
# `…; el=$?` ended the gate there (rc 42, no verdict). CHANGELOG [6.7.19]
chmod +x "$TMP/fl_lin"; el=0; "$TMP/fl_lin" >/dev/null 2>&1 || el=$?
[ "$el" = "42" ] || { echo "FAIL: (1) Linux fl_alloc round-trip exit=$el (expect 42)"; exit 1; }

# (2) the agnos build, run on the fake kernel: its two mmap#27 calls carry the length in a1 (the arena's
# 65536, then at least the large block's 200000),.
CYRIUS_TARGET_AGNOS=1 "$CC" < "$TMP/fl.cyr" > "$TMP/fl_ag" 2>/dev/null && [ -s "$TMP/fl_ag" ] || { echo "FAIL: (2) the agnos build does not compile"; exit 1; }
"$CC" < tests/fixtures/agnos_sctrace.cyr > "$TMP/sct" 2>/dev/null && [ -s "$TMP/sct" ] || { echo "FAIL: (2) the fake-kernel tracer did not build"; exit 1; }
chmod +x "$TMP/fl_ag" "$TMP/sct"
timeout 60 "$TMP/sct" "$TMP/fl_ag" cli < /dev/null > "$TMP/ag.log" 2>&1 || true
grep -q '^sc ' "$TMP/ag.log" || { echo "FAIL: (2) the fake kernel traced nothing — ptrace refused here? Its output: $(sed -n 1,2p "$TMP/ag.log" | tr '\n' ' ')"; exit 1; }
sed -n 's/^sc 27 \([0-9-]*\) .*/\1/p' "$TMP/ag.log" > "$TMP/ag.len"
a1=$(sed -n 1p "$TMP/ag.len"); a2=$(sed -n 2p "$TMP/ag.len"); nm=$(grep -c . "$TMP/ag.len" || true)
if [ "$nm" != 2 ] || [ "$a1" != 65536 ] || [ "${a2:-0}" -lt 200000 ] || ! grep -q '^exit 42' "$TMP/ag.log"; then
    echo "FAIL: (2) the agnos build: want two mmap#27 with the length in a1 (65536, then 200000 or more) and exit 42, got:"
    sed -n 1,6p "$TMP/ag.log" | sed 's/^/    /'; exit 1
fi

# (3) source integrity, comments dropped: ALL raw mmap syscalls live in _fl_mmap's two branches (agnos
# 1-arg + else 6-arg) = exactly 2 `syscall(SYS_MMAP` occurrences; a 3rd means an alloc site still calls
# mmap directly instead of routing through _fl_mmap.
sed 's/#.*$//' lib/freelist.cyr > "$TMP/code"
nraw=$(grep -c "syscall(SYS_MMAP" "$TMP/code" || true)
if [ "$nraw" != "2" ]; then
    echo "FAIL: (3) expected exactly 2 raw mmap syscalls (the _fl_mmap agnos+else branches), found $nraw — an alloc site isn't routed through _fl_mmap"; exit 1
fi
# both alloc sites must call the dispatcher.
grep -q "_fl_mmap(FL_ARENA_SIZE)" "$TMP/code" || { echo "FAIL: (3) _fl_arena_alloc doesn't route through _fl_mmap"; exit 1; }
grep -q "var blk = _fl_mmap(mlen);" "$TMP/code" || { echo "FAIL: (3) fl_alloc large path doesn't route through _fl_mmap"; exit 1; }

echo "PASS: freelist_agnos_mmap — Linux round-trip=42; the agnos build maps $a1 and $a2 bytes, each length in a1, and exits 42"
exit 0
