#!/bin/sh
# decode_len_fast_path.sh — 6.7.20. The x86 length decoder's class-table fast path answers exactly
# what the full decoder answers.
#
# WHY. `DECODE_LEN` (src/backend/x86/decode.cyr) looks a one-byte opcode up in `_dlt` (after at most
# one REX) and sends everything else to `_DECODE_LEN_SLOW`, the full decoder. A table entry that is
# wrong is a WRONG LENGTH, not a missing one — the length walks (RA_SCAN_LOOPS, the dead-code span
# walk) go out of step and can step over a backward edge (the v5.6.22 miscompile the loop scan
# guards) or a call. And every call leaves the class in `_dl_c`, which RA_SCAN_LOOPS reads to skip
# `_cf_jump_target`: a class that hides a jump drops a backward edge the same way.
#
# HOW. A harness compiled from the tree's decoder (include "src/backend/x86/decode.cyr") runs
#   1. over cycc's own image (stage1, built from this tree's source) at EVERY byte offset — a
#      superset of every instruction start the compiler emits — and
#   2. over every REX state (none + 16) x opcode x ModR/M x SIB byte in {24, 25, ED} (the SIB
#      bytes: a base, no base, no base with an index) — 3,342,336 cases,
# and counts, for each: the offsets / cases, the ones the fast path answered, the lengths that
# differ from `_DECODE_LEN_SLOW`, and the ones whose class says "no jump" where `_cf_jump_target`
# finds one. Pass: no difference, no miss, and both passes really exercised the fast path.
#
# Mutation (6.7.20): 0x81's class with an imm8 (0x51) -> RED (lengths differ at 11,334 image offsets
# and in 13,104 synthetic cases); the fast path's SIB-base-101 rule dropped -> RED (78 and 15,504); E9
# without its jump bit (0x44) -> RED (a jump hidden at 19,625 image offsets, in 13,104 cases).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: decode_len_fast_path: cannot cd to $R"; exit 1; }
G=decode_len_fast_path
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no build/cycc"; exit 1; }
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE

"$CC" < src/main.cyr > "$T/stage1" 2> "$T/s.err" && [ -s "$T/stage1" ] \
  || { echo "FAIL: $G: stage1 (src/main.cyr) did not build"; sed -n 1,3p "$T/s.err"; exit 1; }

cat > "$T/h.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "src/backend/x86/decode.cyr"

fn pnum(n): i64 {
    var t = alloc(24);
    var i = 23;
    if (n == 0) { store8(t + i, 48); i = i - 1; }
    while (n > 0) { store8(t + i, 48 + n % 10); n = n / 10; i = i - 1; }
    syscall(1, 1, t + i + 1, 23 - i);
    return 0;
}
fn pline(tag, tl, a, b, c, d): i64 {
    syscall(1, 1, tag, tl);
    pnum(a); syscall(1, 1, " ", 1); pnum(b); syscall(1, 1, " ", 1);
    pnum(c); syscall(1, 1, " ", 1); pnum(d); syscall(1, 1, "\n", 1);
    return 0;
}
# One position: 1 when the two decoders' lengths differ, 2 when the class hides a jump, 0 when both agree.
fn one(buf, off): i64 {
    var a = DECODE_LEN(buf, off);
    var c = _dl_c;
    var r = 0;
    if (a != _DECODE_LEN_SLOW(buf, off)) { r = 1; }
    if (c < 0x80) { if (_cf_jump_target(buf, off) != 0 - 1) { r = r + 2; } }
    return r;
}
fn image_pass(img, n): i64 {
    var off = 0; var mis = 0; var jm = 0; var fast = 0;
    while (off < n) {
        var r = one(img, off);
        if ((_dl_c & 0x40) != 0) { fast = fast + 1; }
        if ((r & 1) != 0) { mis = mis + 1; }
        if ((r & 2) != 0) { jm = jm + 1; }
        off = off + 1;
    }
    pline("image ", 6, n, fast, mis, jm);
    return mis + jm;
}
fn synth_pass(): i64 {
    var buf = alloc(64);
    var k = 0;
    while (k < 64) { store8(buf + k, 0x11); k = k + 1; }
    var sibs = alloc(24);
    store64(sibs, 0x24); store64(sibs + 8, 0x25); store64(sibs + 16, 0xED);
    var cases = 0; var mis = 0; var jm = 0; var fast = 0;
    var rx = 0;
    while (rx < 17) {
        var q = 0;
        if (rx > 0) { store8(buf, 0x40 + rx - 1); q = 1; }
        var op = 0;
        while (op < 256) {
            store8(buf + q, op);
            var mr = 0;
            while (mr < 256) {
                store8(buf + q + 1, mr);
                var si = 0;
                while (si < 3) {
                    store8(buf + q + 2, load64(sibs + si * 8));
                    var r = one(buf, 0);
                    if ((_dl_c & 0x40) != 0) { fast = fast + 1; }
                    if ((r & 1) != 0) { mis = mis + 1; }
                    if ((r & 2) != 0) { jm = jm + 1; }
                    cases = cases + 1;
                    si = si + 1;
                }
                mr = mr + 1;
            }
            op = op + 1;
        }
        rx = rx + 1;
    }
    pline("synth ", 6, cases, fast, mis, jm);
    return mis + jm;
}
fn main(): i64 {
    var cap = 33554432;
    var img = alloc(cap + 64);
    var n = 0;
    var go = 1;
    while (go == 1) {
        var got = syscall(0, 0, img + n, cap - n);
        if (got > 0) { n = n + got; } else { go = 0; }
        if (n >= cap) { go = 0; }
    }
    var z = 0;
    while (z < 64) { store8(img + n + z, 0); z = z + 1; }
    var bad = image_pass(img, n);
    bad = bad + synth_pass();
    if (bad != 0) { return 1; }
    return 0;
}
syscall(60, main());
EOF
"$CC" < "$T/h.cyr" > "$T/h" 2> "$T/h.err" && [ -s "$T/h" ] \
  || { echo "FAIL: $G: the harness did not compile"; sed -n 1,5p "$T/h.err"; exit 1; }
chmod +x "$T/h"
hrc=0; "$T/h" < "$T/stage1" > "$T/out" 2>&1 || hrc=$?
IMG=$(awk '$1 == "image" { print $2, $3, $4, $5 }' "$T/out")
SYN=$(awk '$1 == "synth" { print $2, $3, $4, $5 }' "$T/out")
[ -n "$IMG" ] && [ -n "$SYN" ] || { echo "FAIL: $G: the harness printed no counts (rc $hrc)"; sed -n 1,5p "$T/out"; exit 1; }
set -- $IMG; IN=$1; IF=$2; IM=$3; IJ=$4
set -- $SYN; SN=$1; SF=$2; SM=$3; SJ=$4
SZ=$(wc -c < "$T/stage1" | tr -d ' ')
FAIL=0
if [ "$IN" -ne "$SZ" ] || [ "$IN" -lt 1000000 ]; then echo "FAIL: $G: the image pass read $IN of stage1's $SZ bytes (floor 1,000,000)"; FAIL=1; fi
if [ "$IF" -lt $((IN / 4)) ]; then echo "FAIL: $G: the fast path answered only $IF of $IN image offsets — the table is not being used"; FAIL=1; fi
if [ "$SN" -ne 3342336 ]; then echo "FAIL: $G: the synthetic pass ran $SN cases, not 17 x 256 x 256 x 3 = 3,342,336"; FAIL=1; fi
if [ "$SF" -lt 1000000 ]; then echo "FAIL: $G: the fast path answered only $SF synthetic cases (floor 1,000,000)"; FAIL=1; fi
if [ "$IM" -ne 0 ] || [ "$SM" -ne 0 ]; then echo "FAIL: $G: the fast path's length differs from _DECODE_LEN_SLOW at $IM image offsets and in $SM synthetic cases — a wrong table entry desynchronises every length walk"; FAIL=1; fi
if [ "$IJ" -ne 0 ] || [ "$SJ" -ne 0 ]; then echo "FAIL: $G: a class without the jump bit hides a jump _cf_jump_target finds ($IJ image offsets, $SJ synthetic cases) — RA_SCAN_LOOPS would drop that backward edge"; FAIL=1; fi
if [ "$hrc" -ne 0 ] && [ "$FAIL" -eq 0 ]; then echo "FAIL: $G: the harness exits $hrc with clean counts"; FAIL=1; fi
[ "$FAIL" -eq 0 ] || exit 1
echo "PASS: $G: the class table agrees with the full decoder at all $IN offsets of cycc's image ($IF fast) and in all $SN REX x opcode x ModR/M x SIB cases ($SF fast); no jump hidden"
exit 0
