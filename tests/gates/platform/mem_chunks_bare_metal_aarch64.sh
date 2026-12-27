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
# THE PROBE. tests/fixtures/mem_chunks_kernel.cyr, a `kernel;` image (CYRIUS_KERNEL=1, the aarch64
# cross compiler built from this tree's src/main_aarch64.cyr) booted by qemu-system-aarch64 -M virt;
# mem_chunks_bare_metal_riscv64.sh boots the same program on riscv64. It writes a PL011 marker, a digit,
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
#   U  _f64p_upto8 (lib/math.cyr's number parser: up to eight digits from one word) at offset 0..7, 0 to 9 digits:
#      their count and value, whatever is around them (6.8.5: the word is put together from two aligned ones)
# A wrong byte writes 'x'; a fault stops the stream (QEMU then runs to the timeout). Expected
# serial: "S1234567C1234567F1234567B1234567s01234567M1234567L1234567R1234567N01234567E01234567Q01234567"
# "H01234567Z01234567U01234567" (one string), compared whole, so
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
#
# Six of them, run by programs/dev/mutate.cyr. All but the fifth stop the stream at the unaligned word:
# mutant: fill_two_byte_step_dropped lib/string.cyr memset "            if (((dst + i) & 2) != 0) {\n                store16(dst + i, w);\n                i = i + 2;\n            }\n" => "" -> "the image wrote 'S' (QEMU"
# mutant: copy_loads_unaligned lib/string.cyr memcpy "            if ((gap & 7) != 0) { return _mem_fwd_mis(dst, src, n); }\n" => "" -> "B1234567s01234567M' (QEMU"
# mutant: length_read_from_s lib/string.cyr strlen "var a = s & (0 - 8);" => "var a = s;" -> "R1234567N0' (QEMU"
# mutant: compare_loads_unaligned lib/string.cyr memeq "if (((a ^ b) & 7) == 0) {" => "if (1 == 1) {" -> "N01234567E0' (QEMU"
# mutant: scan_sees_the_bytes_below lib/string.cyr memchr " | ((1 << ((s & 7) << 3)) - 1);" => ";" -> "Q01234567H0xxxxxxxZ"
# mutant: digits_loaded_unaligned lib/math.cyr _f64p_upto8 "    v = load64(a) >> s;\n    if (s != 0) { v = v | (load64(a + 8) << (64 - s)); }\n" => "    v = load64(p);\n" -> "Z01234567U0' (QEMU"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: mem_chunks_bare_metal_aarch64: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mem_chunks_bare_metal_aarch64: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
# A mode or a target of the shell's is not what this gate builds. CHANGELOG [6.8.4]
unset CYRIUS_KERNEL_BASE CYRIUS_KERNEL_FLAT CYRIUS_DCE CYRIUS_PIE CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM
[ -x "$CC" ] || { echo "FAIL: mem_chunks_bare_metal_aarch64: no build/cycc"; exit 1; }

# The image builds (needs no QEMU).
"$CC" < src/main_aarch64.cyr > "$T/cycc_a64" 2> "$T/a64.err" && [ -s "$T/cycc_a64" ] \
    || { echo "FAIL: mem_chunks_bare_metal_aarch64: cannot build src/main_aarch64.cyr: $(head -3 "$T/a64.err")"; exit 1; }
chmod +x "$T/cycc_a64"
CYRIUS_KERNEL=1 "$T/cycc_a64" < tests/fixtures/mem_chunks_kernel.cyr > "$T/k.elf" 2> "$T/k.err" && [ -s "$T/k.elf" ] \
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
timeout 30 "$QEMU" -M virt -cpu cortex-a72 -m 128M -display none -monitor none -no-reboot \
    -serial "file:$T/serial" -kernel "$T/k.elf" > "$T/qemu.out" 2>&1 || QR=$?
OUT=$(tr -d '\r\n' < "$T/serial" 2>/dev/null || true)
WANT=S1234567C1234567F1234567B1234567s01234567M1234567L1234567R1234567N01234567E01234567Q01234567H01234567Z01234567U01234567
if [ "$OUT" != "$WANT" ]; then
    echo "FAIL: mem_chunks_bare_metal_aarch64: the image wrote '$OUT' (QEMU exit $QR), want '$WANT' — the stream stops where a case faulted (an unaligned access on MMU-off Device memory); 'x' is a wrong byte"
    exit 1
fi
echo "PASS: mem_chunks_bare_metal_aarch64 (an aarch64 kernel image with the MMU off runs memset at every dst offset and n 0-64, memcpy and forward / backward memmove co-aligned and at every dst - src mod 8, n 8-64, strlen at every s offset, n 0-64, memeq and streq at every offset and every difference mod 8, n 0-40, memchr / strchr at every offset, n 0-64, and the number parser's run of up to eight digits at every offset: every access is aligned)"
exit 0
