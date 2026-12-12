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
# width, and every load too when src and dst are equal mod 8. A copy whose src and dst differ mod 8 still loads unaligned and faults there;
# lib/string.cyr says so, and it is not a row.
#
# THE PROBE. A `kernel;` image (CYRIUS_KERNEL=1, the aarch64 cross compiler built from this tree's
# src/main_aarch64.cyr) booted by qemu-system-aarch64 -M virt. It writes a PL011 marker, the
# offset's digit, after each case, then powers off through PSCI SYSTEM_OFF (QEMU exits). At dst
# offsets 1..7 mod 8 (every combination of the three steps):
#   S  memset, n 21: the bytes, and nothing on either side
#   C  memcpy, src at the same offset mod 8, n 40, and nothing on either side
#   F  memmove forward (dst 8 below src, overlapping), n 40
#   B  memmove backward (dst 16 inside the source, so its end is at the offset too), n 40
# A wrong byte writes 'x'; a fault stops the stream (QEMU then runs to the timeout). Expected
# serial: "S1234567C1234567F1234567B1234567". Exit 77 (a SKIP, never a pass) without
# qemu-system-aarch64; a FAIL instead under CYRIUS_REQUIRE_BOOT=1, as scripts/qemu-boot-gate.sh
# does.
#
# MUTATIONS (6.7.19, a scratch tree each): c64c1a44b's lib/string.cyr (no heads) -> serial "S"
# (memset faults at offset 1); memset's head dropped -> "S"; memset's 2-byte step dropped -> "S";
# memcpy's head -> "S1234567C"; memmove's forward head -> "S1234567C1234567F"; memmove's backward
# head -> "S1234567C1234567F1234567B".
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
WANT=S1234567C1234567F1234567B1234567
if [ "$OUT" != "$WANT" ]; then
    echo "FAIL: mem_chunks_bare_metal_aarch64: the image wrote '$OUT' (QEMU exit $QR), want '$WANT' — the stream stops where a case faulted (an unaligned access on MMU-off Device memory); 'x' is a wrong byte"
    exit 1
fi
echo "PASS: mem_chunks_bare_metal_aarch64 (an aarch64 kernel image with the MMU off runs memset, and co-aligned memcpy and forward / backward memmove, at dst offsets 1-7: every access is aligned)"
exit 0
