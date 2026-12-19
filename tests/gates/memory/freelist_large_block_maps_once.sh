#!/bin/sh
# freelist_large_block_maps_once.sh — 6.7.22. A large (> 4096) fl_alloc block that is freed and
# allocated again is mapped ONCE (issues/archived/2026-11-11-freelist-maps-every-block-over-4k.md).
#
# Every large block was mapped at fl_alloc and unmapped at fl_free: 1,000 cycles of a 64 KB buffer
# were 1,000 mmap and 1,000 munmap, and a page fault per page each time. fl_free now keeps the
# mapping (up to 256 KB a block, 2 MB in all). The reuse is proved on every target by
# tests/tcyr/crossos/freelist_large_reuse.tcyr; the SYSCALLS can only be counted here, with
# qemu-x86_64's -strace (strace itself is not on the box). Without it: a SKIP by name, exit 77.
#
# ROWS
#   1  1,000 cycles of 65,536 bytes: exactly 1 mmap, 0 munmap
#   2  10 cycles of 300,000 bytes (past the cache): 10 mmap, 10 munmap
#   3  40 blocks of 64 KB freed together, then 100 cycles of 256 KB: every munmap releases exactly
#      the length its address was mapped with, and the full cache takes the new size (41 mmap)
#   4  fl_calloc of a reused block reads zero (the probe's own exit code)
#   5  poison mode maps and unmaps a large block at its exact size, no rounding, so a write past its
#      last page faults: 144,008 bytes are 36 pages there, and the store 150,000 bytes in, inside
#      the 40 pages a plain one gets, is a SIGSEGV
#
# MUTANTS, built from a copy of lib/ on every run; each must turn its row RED:
#   _fl_big_take always 0 (no cache)                  -> row 1
#   fl_calloc's zeroing skipped on every large block  -> row 4
#   the munmap given the unrounded length             -> row 3
#   no eviction from a full cache                     -> row 3
#   the poisoned mapping rounded up                   -> row 5
#   the poisoned munmap rounded up                    -> row 5
set -u
# 6.7.22: the mode keeps no large block, so rows 1 - 4 count the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
unset CYRIUS_POISON
G=freelist_large_block_maps_once
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
if [ "$(uname -s)" != Linux ] || [ "$(uname -m)" != x86_64 ]; then
    echo "SKIP: $G — runs on an x86_64 Linux host only (it counts the program's syscalls)"; exit 77
fi
if ! command -v qemu-x86_64 >/dev/null 2>&1; then
    echo "SKIP: $G — qemu-x86_64 is not installed (its -strace counts the syscalls)"; exit 77
fi
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0

mkdir -p "$T/src" || exit 1
cat > "$T/src/p1.cyr" <<'P'
include "lib/freelist.cyr"
var i = 0;
var bad = 0;
while (i < 1000) {
    var p = fl_alloc(65536);
    if (p == 0) { bad = 1; } else { store64(p + 65528, i); }
    if (fl_free(p) != 0) { bad = 2; }
    i = i + 1;
}
syscall(60, bad);
P
sed -e 's/65536/300000/; s/65528/299992/; s/i < 1000/i < 10/' "$T/src/p1.cyr" > "$T/src/p2.cyr"
cat > "$T/src/p3.cyr" <<'P'
include "lib/freelist.cyr"
var h: i64[40];
var i = 0;
while (i < 40) { store64(&h + i * 8, fl_alloc(65536)); i = i + 1; }
i = 0;
while (i < 40) { fl_free(load64(&h + i * 8)); i = i + 1; }
i = 0;
while (i < 100) { fl_free(fl_alloc(262144)); i = i + 1; }
syscall(60, 0);
P
cat > "$T/src/p4.cyr" <<'P'
include "lib/freelist.cyr"
var p = fl_calloc(20000);
var i = 0;
while (i < 20000) { store8(p + i, 0xAB); i = i + 1; }
fl_free(p);
var q = fl_calloc(20000);
i = 0;
while (i < 20000) { if (load8(q + i) != 0) { syscall(60, 4); } i = i + 1; }
syscall(60, 0);
P

cat > "$T/src/p5.cyr" <<'P'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
fl_poison_enable();
var n = 144008;
while (n < 180000) {
    var p = fl_alloc(n);
    if (p == 0) { syscall(60, 5); }
    if (fl_free(p) != 0) { syscall(60, 6); }
    n = n + 8192;
}
syscall(60, fl_poison_violations());
P
cat > "$T/src/p6.cyr" <<'P'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
fl_poison_enable();
var p = fl_alloc(144008);
store8(p + 150000, 1);
fl_free(p);
syscall(60, 0);
P

# rows <dir holding lib/>: prints one line per RED row, nothing when all five hold.
rows() {
    for n in 1 2 3 4 5; do
        if ! (cd "$1" && "$CC" < "$T/src/p$n.cyr" > "$T/p$n" 2> "$T/p$n.err") || [ ! -s "$T/p$n" ]; then
            echo "row $n: the probe did not compile: $(grep -m1 -i error "$T/p$n.err")"; continue
        fi
        chmod +x "$T/p$n"
        rc=0; timeout 60 qemu-x86_64 -strace "$T/p$n" > "$T/o$n" 2> "$T/tr$n" || rc=$?
        [ "$rc" = 0 ] || { echo "row $n: the probe exited $rc"; continue; }
        # maps / unmaps / unmaps whose length is not the one their address was mapped with / the
        # first length mapped
        set -- "$1" $(awk '
            / mmap\(/   { m++; split($0, a, ","); addr = $NF; len[addr] = a[2]; if (m == 1) f = a[2]; next }
            / munmap\(/ { u++; split($0, a, /[(,)]/); if (len[a[2]] != a[3]) w++; next }
            END { print m + 0, u + 0, w + 0, f + 0 }' "$T/tr$n")
        case $n in
            1) [ "$2 $3" = "1 0" ]   || echo "row 1: 1,000 cycles of 64 KB made $2 mmap and $3 munmap (want 1 and 0)";;
            2) [ "$2 $3" = "10 10" ] || echo "row 2: 10 cycles of 300,000 bytes made $2 mmap and $3 munmap (want 10 and 10)";;
            3) [ "$2" = 41 ] || echo "row 3: $2 mmap (want 41: forty 64 KB blocks, one 256 KB one)"
               [ "$3" -ge 15 ] || echo "row 3: only $3 munmap (want >= 15: the budget holds 25 of the forty)"
               [ "$4" = 0 ] || echo "row 3: $4 of $3 munmap(s) released a length other than the one mapped";;
            5) [ "$2 $3 $4" = "5 5 0" ] || echo "row 5: 5 poisoned cycles made $2 mmap, $3 munmap, $4 of another length (want 5, 5 and 0)"
               [ "$5" = 144112 ] || echo "row 5: a poisoned block of 144,008 bytes is a mapping of $5 (want 144112: the request, 88 and 16)";;
        esac
    done
    # Row 5's overrun, native: the block is the fresh process's first mapping, nothing is above it.
    if ! (cd "$1" && "$CC" < "$T/src/p6.cyr" > "$T/p6" 2> "$T/p6.err") || [ ! -s "$T/p6" ]; then
        echo "row 5: the overrun probe did not compile: $(grep -m1 -i error "$T/p6.err")"; return 0
    fi
    chmod +x "$T/p6"
    rc=0; { timeout 60 "$T/p6" > "$T/o6"; } 2> /dev/null || rc=$?
    [ "$rc" = 139 ] || echo "row 5: a poisoned store 6 KB past the block's last page exited $rc (want 139, a SIGSEGV)"
}

red=$(rows "$ROOT")
if [ -n "$red" ]; then echo "$red"; echo "FAIL: $G"; exit 1; fi
echo "  ok: 1,000 cycles of 64 KB: 1 mmap, 0 munmap; past 256 KB every cycle still maps and unmaps"
echo "  ok: every munmap releases the mapped length; a full cache takes a new size; fl_calloc reads zero"
echo "  ok: a poisoned large block is mapped and unmapped at its exact size; a store past it faults"

fail=0
# mutant <label> <row that must be RED> <sed expression>
mutant() {
    rm -rf "$T/m"; mkdir -p "$T/m/lib" || exit 1
    cp lib/*.cyr "$T/m/lib/" || exit 1
    sed -e "$3" lib/freelist.cyr > "$T/m/lib/freelist.cyr" || exit 1
    if cmp -s lib/freelist.cyr "$T/m/lib/freelist.cyr"; then
        echo "  FAIL: mutant '$1' changed nothing — its sed no longer matches lib/freelist.cyr"; fail=1; return
    fi
    rows "$T/m" > "$T/m.out"
    if grep -q "^row $2:" "$T/m.out" && ! grep -q "did not compile" "$T/m.out"; then
        echo "  ok: mutant '$1' is RED: $(grep -m1 "^row $2:" "$T/m.out")"
    else
        echo "  FAIL: mutant '$1' did not turn row $2 RED: $(cat "$T/m.out")"; fail=1
    fi
}
mutant "no cache"                    1 '/^fn _fl_big_take/,/^}/s/if (_fl_poison == 1) { return 0; }/return 0;/'
mutant "calloc skips a reused block" 4 's/if (load64(ptr - 16) == 0) { return ptr; }/return ptr;/'
mutant "unrounded munmap"            3 's/syscall(SYS_MUNMAP, blk, _fl_map_len(cls))/syscall(SYS_MUNMAP, blk, cls)/'
mutant "no eviction"                 3 's/while (i > 0 \&\& _fl_big_bytes/while (i < 0 \&\& _fl_big_bytes/'
mutant "poisoned mapping rounded"    5 's/var mlen = total;/var mlen = _fl_map_len(total);/'
mutant "poisoned munmap rounded"     5 's/syscall(SYS_MUNMAP, blk, cls)/syscall(SYS_MUNMAP, blk, _fl_map_len(cls))/'
[ "$fail" = 0 ] || { echo "FAIL: $G"; exit 1; }
echo "PASS: $G (5 rows, 6 mutants RED)"
exit 0
