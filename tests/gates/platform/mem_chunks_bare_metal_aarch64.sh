#!/bin/sh
# mem_chunks_bare_metal_aarch64.sh — 6.7.19. memset, memcpy and memmove run in an aarch64
# bare-metal image before its MMU is on.
#
# THE DEFECT (6.7.19's memmove review). 6.7.19 made memcpy and memset (and the new memmove) move
# 8-byte chunks. An aarch64 image boots with the MMU off, and there every data access is
# Device-nGnRnE: an unaligned one takes an alignment fault. The first cut's chunks were unaligned
# whenever dst was, so `memset(&buf + 3, 7, 21)` faulted in a `kernel;` image where 6.7.18's byte
# loops ran. The fix (lib/string.cyr): a 1-, a 2- and a 4-byte step, each only if needed, to an
# 8-aligned dst first, and 4- / 2-byte steps after the chunks, so every store is aligned to its
# width, and every load too when src and dst are equal mod 8.
# THE SECOND DEFECT (6.7.19's release-docs pass, wave 2b). A copy whose src and dst DIFFER mod 8
# still loaded its chunks (and its 2- / 4-byte steps) unaligned: `memcpy(b + 1, b + 516, 40)`
# faulted where 6.7.18 ran it. The fix: on aarch64 such a copy goes through _mem_fwd_mis /
# _mem_bwd_mis — bytes to an 8-aligned dst, then each chunk merged by shifts from the two aligned
# source words it straddles, then bytes — so no access is wider than its own alignment.
#
# THE PROBE. A `kernel;` image (CYRIUS_KERNEL=1, the aarch64 cross compiler built from this tree's
# src/main_aarch64.cyr) booted by qemu-system-aarch64 -M virt. It writes a PL011 marker, a digit,
# after each group of cases, then powers off through PSCI SYSTEM_OFF (QEMU exits). Co-aligned, at
# dst offsets 1..7 mod 8 (every combination of the three steps):
#   S  memset, n 21: the bytes, and nothing on either side
#   C  memcpy, src at the same offset mod 8, n 40, and nothing on either side
#   F  memmove forward (dst 8 below src, overlapping), n 40
#   B  memmove backward (dst 16 inside the source, so its end is at the offset too), n 40
# Every shape, one digit per group (s: per dst offset 0..7; the rest: per dst - src mod 8, 1..7):
#   s  memset at dst offset 0..7, every n 0..64: the bytes, and nothing on either side
#   M  memcpy and memmove, disjoint, dst - src = d mod 8, dst offsets 0..7, n 8..64: the bytes, and
#      nothing on either side of dst
#   L  memmove forward, overlapping: dst = src - d and src - (8 + d), dst offsets 0..7, n 8..64
#   R  memmove backward, overlapping: dst = src + d and src + (8 + d), dst offsets 0..7, n 8..64
#      (L / R: the bytes, and the rest of the buffer as it was)
#   N  strlen at s offset 0..7 (one digit each), every n 0..64: NULs below s in its word, 0x01 after
#      the NUL (6.7.21: strlen reads the 8-aligned word holding s and masks the bytes before s, with
#      no byte prologue — issues/archived/2026-11-04-unaligned-literals-make-strlen-cost-layout-dependent.md)
#   E  memeq, a2 - a = d mod 8 (one digit per d, 0..7), a at offset 0..7, every n 0..40: 1 when equal
#      (the bytes around both ranges differ), 0 for a byte flipped at every position (6.7.21, stdlib pass
#      P1: aligned words when a and a2 are equal mod 8, a2 merged from aligned words otherwise)
#   Q  streq, y - x = d mod 8 (one digit per d, 0..7), x at offset 0..7, every length 0..40: 1 when equal
#      (NULs below x, 0xFF below y, the bytes after the NULs different), 0 for a byte flipped or y ending at
#      every position, and for y one byte longer (6.7.21: aligned words, the bytes before x and y forced to
#      0xFF, when they are equal mod 8; a byte loop otherwise)
#   H  memchr at s offset 0..7 (one digit each), every n 0..64: the byte below s and from s + n up -> -1,
#      at every position -> that position (6.7.21: aligned words from the one holding s, on every target)
#   Z  strchr at s offset 0..7, every length 0..64: the byte below s and after the NUL -> -1, at every
#      position -> that position (6.7.21: the NUL and c tested in the same aligned word)
# A wrong byte writes 'x'; a fault stops the stream (QEMU then runs to the timeout). Expected
# serial: "S1234567C1234567F1234567B1234567s01234567M1234567L1234567R1234567N01234567E01234567Q01234567"
# "H01234567Z01234567" (one string), compared whole, so
# an image that prints nothing (or stops early) cannot pass. Exit 77 (a SKIP, never a pass)
# without qemu-system-aarch64; a FAIL instead under CYRIUS_REQUIRE_BOOT=1, as
# scripts/qemu-boot-gate.sh does.
#
# MUTATIONS (6.7.19, a scratch tree each): c64c1a44b's lib/string.cyr (no heads) -> serial "S"
# (memset faults at offset 1); memset's head dropped -> "S"; memset's 2-byte step dropped -> "S";
# memcpy's head -> "S1234567C"; memmove's forward head -> "S1234567C1234567F"; memmove's backward
# head -> "S1234567C1234567F1234567B". Wave 2b (P = "S1234567C1234567F1234567B1234567s01234567"):
# 5732d8515's lib/string.cyr (no mutual-alignment rule) -> P"M" (memcpy faults at d 1); memcpy's
# _mem_fwd_mis arm dropped, or testing dst alone (`(dst & 7) != 0`, not `gap & 7`) -> P"M"; the
# same two in memmove's forward pass -> P"M" (its memmove half); in its backward pass (dropped, or
# testing `(dst + n) & 7`) -> P"M1234567L1234567R";
# _mem_fwd_mis's merge loading load64(src + i), or its head taking 2- / 4-byte steps -> P"M";
# _mem_bwd_mis's merge loading load64(src + i), or its head stopping 4-aligned -> P"M1234567L1234567R";
# memset's 1-byte step storing 16 bits -> "S". memset has no source: every store is aligned to its
# width, so the s row is green on 5732d8515 too (it pins that, at dst offsets 0-7, every n 0-64).
# 6.7.21 (Q = the serial through "R1234567"): strlen reading words from s itself (load64(s + n),
# unaligned, the masked aligned word dropped) -> Q"N0" (the offset-1 word faults); its mask dropped
# -> Q"N0xxxxxxx"; 6.7.20's strlen (a byte prologue, then aligned words) is green. memeq (Q2 = Q"N01234567"):
# aarch64 taking the x86 / cx / PE arm (unaligned words) -> Q2"E" (d 0, offset 1 faults); the
# equal-mod-8 arm taken for every pair (a2 loaded unaligned) -> Q2"E0"; 6.7.20's byte loop is green. streq
# (Q3 = Q2"E01234567"): aarch64 taking the x86 / cx / PE arm (unaligned words) -> Q3"Q" (d 0, offset 1
# faults); the equal-mod-8 arm taken for every pair -> Q3"Q0" (d 1 faults); its mask of the bytes before x
# dropped -> Q3"Qx1234567"; 6.7.20's streq (strlen twice, then memeq) is green. memchr / strchr
# (Q4 = Q3"Q01234567"): memchr reading words from s itself (unaligned) -> Q4"H0" (offset 1 faults); its
# mask of the bytes below s dropped -> Q4"H0xxxxxxxZ01234567"; strchr reading from s itself -> Q4"H01234567Z0";
# strchr's mask dropped -> Q4"H01234567Z0xxxxxxx"; 6.7.20's byte loops are green.
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: mem_chunks_bare_metal_aarch64: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mem_chunks_bare_metal_aarch64: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: mem_chunks_bare_metal_aarch64: no build/cycc"; exit 1; }

cat > "$T/k.cyr" <<'EOF'
kernel;
include "lib/string.cyr"
var kbuf[160];
fn uart(c): i64 { store8(0x09000000, c); return 0; }
# PSCI SYSTEM_OFF: movz x0, #8; movk x0, #0x8400, lsl #16; hvc #0 (QEMU exits).
fn power_off(): i64 {
    asm { 0x00; 0x01; 0x80; 0xD2; 0x00; 0x80; 0xB0; 0xF2; 0x02; 0x00; 0x00; 0xD4; }
    return 0;
}
# 1 when b[lo, hi) holds v, byte by byte.
fn all_eq(b, lo, hi, v): i64 {
    var k = lo;
    while (k < hi) {
        if (load8(b + k) != v) { return 0; }
        k = k + 1;
    }
    return 1;
}
# b[0, 512) = 0, b[512, 768) = 1, 2, 3, ... (byte loops only).
fn reset(b): i64 {
    var k = 0;
    while (k < 512) { store8(b + k, 0); k = k + 1; }
    while (k < 768) { store8(b + k, k - 511); k = k + 1; }
    return 0;
}
# 1 when b[d, d + n) holds what b[s, s + n) held after reset.
fn moved(b, d, s, n): i64 {
    var k = 0;
    while (k < n) {
        if (load8(b + d + k) != ((s + k - 511) & 255)) { return 0; }
        k = k + 1;
    }
    return 1;
}
# 1 when b[lo, hi) holds reset()'s pattern (b[k] = k - 511 above 512).
fn pat_eq(b, lo, hi): i64 {
    var k = lo;
    while (k < hi) {
        if (load8(b + k) != ((k - 511) & 255)) { return 0; }
        k = k + 1;
    }
    return 1;
}
# b[lo, hi) = reset()'s pattern again (lo >= 512; byte stores only).
fn refill(b, lo, hi): i64 {
    var k = lo;
    while (k < hi) { store8(b + k, k - 511); k = k + 1; }
    return 0;
}
# b[0, 128) = 0 (byte stores only).
fn zero_lo(b): i64 {
    var k = 0;
    while (k < 128) { store8(b + k, 0); k = k + 1; }
    return 0;
}
# memset at dst offset off, every n 0..64: 1 when each leaves the bytes and nothing else.
fn set_all(b, off): i64 {
    var ok = 1;
    var n = 0;
    while (n <= 64) {
        zero_lo(b);
        memset(b + off, 90, n);
        ok = ok & all_eq(b, off, off + n, 90) & all_eq(b, 0, off, 0) & all_eq(b, off + n, 128, 0);
        n = n + 1;
    }
    return ok;
}
# memcpy, then memmove, from b + 520.. (reset()'s pattern, which these copies never write) into
# b + off (disjoint), dst - src = d mod 8, at every dst offset 0..7 and every n 8..64.
fn copy_all(b, d): i64 {
    reset(b);
    var ok = 1;
    var off = 0;
    while (off <= 7) {
        var s = 520 + ((off - d) & 7);
        var n = 8;
        while (n <= 64) {
            zero_lo(b);
            memcpy(b + off, b + s, n);
            ok = ok & moved(b, off, s, n) & all_eq(b, 0, off, 0) & all_eq(b, off + n, 128, 0);
            zero_lo(b);
            memmove(b + off, b + s, n);
            ok = ok & moved(b, off, s, n) & all_eq(b, 0, off, 0) & all_eq(b, off + n, 128, 0);
            n = n + 1;
        }
        off = off + 1;
    }
    return ok;
}
# memmove inside the pattern, dst = src + dist (|dist| mod 8 = d, overlapping), at every dst offset
# 0..7 and every n 8..64: the bytes, and b[520, 640) outside dst as it was.
fn move_all(b, d, dist): i64 {
    var ok = 1;
    var off = 0;
    while (off <= 7) {
        var t = 560 + off;
        var n = 8;
        while (n <= 64) {
            refill(b, 520, 648);
            memmove(b + t, b + t - dist, n);
            ok = ok & moved(b, t, t - dist, n) & pat_eq(b, 520, t) & pat_eq(b, t + n, 640);
            n = n + 1;
        }
        off = off + 1;
    }
    return ok;
}
# strlen at s = b + 8 + off, every n 0..64: NULs below s (in its word), the string, a NUL, 0x01 after.
fn len_all(b, off): i64 {
    var ok = 1;
    var n = 0;
    while (n <= 64) {
        zero_lo(b);
        var k = 0;
        while (k < n) { store8(b + 8 + off + k, 97 + k); k = k + 1; }
        store8(b + 9 + off + n, 1);
        if (strlen(b + 8 + off) != n) { ok = 0; }
        n = n + 1;
    }
    return ok;
}
# memeq at a = b + 8 + off and a2 = b + 136 + ((off + d) & 7) (a2 - a = d mod 8), every n 0..40: equal
# (the bytes around the two ranges differ: 0x00 / 0xFF, and a2's byte just past n flipped) -> 1, and a2's
# byte flipped at every position below n -> 0.
fn eq_all(b, d): i64 {
    var ok = 1;
    var off = 0;
    while (off <= 7) {
        var x = b + 8 + off;
        var y = b + 136 + ((off + d) & 7);
        var k = 0;
        while (k < 128) { store8(b + k, 0); store8(b + 128 + k, 255); k = k + 1; }
        k = 0;
        while (k < 48) { store8(x + k, 1 + k * 5); store8(y + k, 1 + k * 5); k = k + 1; }
        var n = 0;
        while (n <= 40) {
            store8(y + n, load8(y + n) ^ 128);
            if (memeq(x, y, n) != 1) { ok = 0; }
            var p = 0;
            while (p < n) {
                store8(y + p, load8(y + p) ^ 1);
                if (memeq(x, y, n) != 0) { ok = 0; }
                store8(y + p, load8(y + p) ^ 1);
                p = p + 1;
            }
            store8(y + n, load8(y + n) ^ 128);
            n = n + 1;
        }
        off = off + 1;
    }
    return ok;
}
# streq at x = b + 8 + off and y = b + 136 + ((off + d) & 7) (y - x = d mod 8), every length n 0..40: equal
# (0x00 below x, 0xFF below y, the bytes after the two NULs different) -> 1; y's byte flipped, y ending
# early, at every position below n, and y one byte longer -> 0.
fn seq_all(b, d): i64 {
    var ok = 1;
    var off = 0;
    while (off <= 7) {
        var x = b + 8 + off;
        var y = b + 136 + ((off + d) & 7);
        var n = 0;
        while (n <= 40) {
            var k = 0;
            while (k < 128) { store8(b + k, 0); store8(b + 128 + k, 255); k = k + 1; }
            k = 0;
            while (k < n) { store8(x + k, 1 + k * 5); store8(y + k, 1 + k * 5); k = k + 1; }
            store8(x + n, 0);
            store8(x + n + 1, 1);
            store8(y + n, 0);
            if (streq(x, y) != 1) { ok = 0; }
            var p = 0;
            while (p < n) {
                store8(y + p, load8(y + p) ^ 128);
                if (streq(x, y) != 0) { ok = 0; }
                store8(y + p, load8(y + p) ^ 128);
                var c = load8(y + p);
                store8(y + p, 0);
                if (streq(x, y) != 0) { ok = 0; }
                store8(y + p, c);
                p = p + 1;
            }
            store8(y + n, 65);
            store8(y + n + 1, 0);
            if (streq(x, y) != 0) { ok = 0; }
            n = n + 1;
        }
        off = off + 1;
    }
    return ok;
}
# memchr at s = b + 8 + off, every n 0..64: 35 in the 8 bytes below s and from s + n up -> -1; 35 at
# every position below n -> that position.
fn chr_all(b, off): i64 {
    var ok = 1;
    var s = b + 8 + off;
    var n = 0;
    while (n <= 64) {
        var k = 0;
        while (k < 128) { store8(b + k, 35); k = k + 1; }
        k = 0;
        while (k < n) { store8(s + k, 97 + (k & 15)); k = k + 1; }
        if (memchr(s, 35, n) != 0 - 1) { ok = 0; }
        var p = 0;
        while (p < n) {
            store8(s + p, 35);
            if (memchr(s, 35, n) != p) { ok = 0; }
            store8(s + p, 97 + (p & 15));
            p = p + 1;
        }
        n = n + 1;
    }
    return ok;
}
# strchr at s = b + 8 + off, every length n 0..64: 35 in the 8 bytes below s and after the NUL -> -1; 35
# at every position below n -> that position.
fn schr_all(b, off): i64 {
    var ok = 1;
    var s = b + 8 + off;
    var n = 0;
    while (n <= 64) {
        var k = 0;
        while (k < 128) { store8(b + k, 35); k = k + 1; }
        k = 0;
        while (k < n) { store8(s + k, 97 + (k & 15)); k = k + 1; }
        store8(s + n, 0);
        if (strchr(s, 35) != 0 - 1) { ok = 0; }
        var p = 0;
        while (p < n) {
            store8(s + p, 35);
            if (strchr(s, 35) != p) { ok = 0; }
            store8(s + p, 97 + (p & 15));
            p = p + 1;
        }
        n = n + 1;
    }
    return ok;
}
fn mark(ok, off): i64 {
    if (ok == 1) { uart(48 + off); } else { uart(120); }
    return 0;
}
fn kmain(): i64 {
    var b = (&kbuf + 63) & (0 - 64);
    var off = 1;
    uart(83);
    while (off <= 7) {
        reset(b);
        memset(b + off, 165, 21);
        mark(all_eq(b, off, off + 21, 165) & all_eq(b, 0, off, 0) & all_eq(b, off + 21, 64, 0), off);
        off = off + 1;
    }
    uart(67);
    off = 1;
    while (off <= 7) {
        reset(b);
        memcpy(b + off, b + 512 + off, 40);
        mark(moved(b, off, 512 + off, 40) & all_eq(b, 0, off, 0) & all_eq(b, off + 40, 64, 0), off);
        off = off + 1;
    }
    uart(70);
    off = 1;
    while (off <= 7) {
        reset(b);
        memmove(b + 520 + off, b + 528 + off, 40);
        mark(moved(b, 520 + off, 528 + off, 40), off);
        off = off + 1;
    }
    uart(66);
    off = 1;
    while (off <= 7) {
        reset(b);
        memmove(b + 536 + off, b + 520 + off, 40);
        mark(moved(b, 536 + off, 520 + off, 40), off);
        off = off + 1;
    }
    uart(115);
    off = 0;
    while (off <= 7) {
        mark(set_all(b, off), off);
        off = off + 1;
    }
    uart(77);
    var d = 1;
    while (d <= 7) {
        mark(copy_all(b, d), d);
        d = d + 1;
    }
    uart(76);
    d = 1;
    while (d <= 7) {
        mark(move_all(b, d, 0 - d) & move_all(b, d, 0 - 8 - d), d);
        d = d + 1;
    }
    uart(82);
    d = 1;
    while (d <= 7) {
        mark(move_all(b, d, d) & move_all(b, d, 8 + d), d);
        d = d + 1;
    }
    uart(78);
    off = 0;
    while (off <= 7) {
        mark(len_all(b, off), off);
        off = off + 1;
    }
    uart(69);
    d = 0;
    while (d <= 7) {
        mark(eq_all(b, d), d);
        d = d + 1;
    }
    uart(81);
    d = 0;
    while (d <= 7) {
        mark(seq_all(b, d), d);
        d = d + 1;
    }
    uart(72);
    off = 0;
    while (off <= 7) {
        mark(chr_all(b, off), off);
        off = off + 1;
    }
    uart(90);
    off = 0;
    while (off <= 7) {
        mark(schr_all(b, off), off);
        off = off + 1;
    }
    uart(10);
    power_off();
    while (1 == 1) { }
    return 0;
}
kmain();
EOF

# The image builds (needs no QEMU).
"$CC" < src/main_aarch64.cyr > "$T/cycc_a64" 2> "$T/a64.err" && [ -s "$T/cycc_a64" ] \
    || { echo "FAIL: mem_chunks_bare_metal_aarch64: cannot build src/main_aarch64.cyr: $(head -3 "$T/a64.err")"; exit 1; }
chmod +x "$T/cycc_a64"
CYRIUS_KERNEL=1 "$T/cycc_a64" < "$T/k.cyr" > "$T/k.elf" 2> "$T/k.err" && [ -s "$T/k.elf" ] \
    || { echo "FAIL: mem_chunks_bare_metal_aarch64: the aarch64 kernel image did not build: $(grep -m2 -i 'error' "$T/k.err")"; exit 1; }

QEMU=$(command -v qemu-system-aarch64 || true)
if [ -z "$QEMU" ]; then
    if [ "${CYRIUS_REQUIRE_BOOT:-0}" = "1" ]; then
        echo "FAIL: mem_chunks_bare_metal_aarch64: qemu-system-aarch64 absent but CYRIUS_REQUIRE_BOOT=1"; exit 1
    fi
    echo "SKIP: mem_chunks_bare_metal_aarch64 — qemu-system-aarch64 not installed; the image was built but NOT booted"
    exit 77
fi
QR=0
timeout 60 "$QEMU" -M virt -cpu cortex-a72 -m 128M -display none -monitor none -no-reboot \
    -serial "file:$T/serial" -kernel "$T/k.elf" > "$T/qemu.out" 2>&1 || QR=$?
OUT=$(tr -d '\r\n' < "$T/serial" 2>/dev/null || true)
WANT=S1234567C1234567F1234567B1234567s01234567M1234567L1234567R1234567N01234567E01234567Q01234567H01234567Z01234567
if [ "$OUT" != "$WANT" ]; then
    echo "FAIL: mem_chunks_bare_metal_aarch64: the image wrote '$OUT' (QEMU exit $QR), want '$WANT' — the stream stops where a case faulted (an unaligned access on MMU-off Device memory); 'x' is a wrong byte"
    exit 1
fi
echo "PASS: mem_chunks_bare_metal_aarch64 (an aarch64 kernel image with the MMU off runs memset at every dst offset and n 0-64, memcpy and forward / backward memmove co-aligned and at every dst - src mod 8, n 8-64, strlen at every s offset, n 0-64, memeq and streq at every offset and every difference mod 8, n 0-40, and memchr / strchr at every offset, n 0-64: every access is aligned)"
exit 0
