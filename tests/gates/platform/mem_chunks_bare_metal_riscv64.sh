#!/bin/sh
# mem_chunks_bare_metal_riscv64.sh — 6.8.4. lib/string.cyr's fills, copies, compares and scans are right in a riscv64
# kernel image, at every offset.
#
# WHY. They move eight bytes at a time, and what they may load depends on the architecture: x86 loads a word at any
# address, every other one only at a multiple of 8. mem_chunks_bare_metal_aarch64.sh shows both halves on a machine that
# faults on an unaligned word: the bytes are right, and no word is unaligned. riscv64 takes the same arms of the same
# file (and, since 6.8.5, of lib/math.cyr's number parser), so that gate answers the second half for riscv64 too.
# ⛔ This one cannot: QEMU's riscv64 loads and stores a word at any address without a trap. What it shows is the first
# half: this backend's words give the right bytes.
#
# THE PROBE. The same program, tests/fixtures/mem_chunks_kernel.cyr, whose groups the aarch64 gate's header lists. The
# image is booted by qemu-system-riscv64 -M virt with its own firmware, writes through lib/sbi.cyr and powers off. The
# whole line is compared, so an image that prints nothing, or stops early, is red.
# Exit 77 without qemu-system-riscv64 or its firmware (package qemu-system-riscv), a FAIL under CYRIUS_REQUIRE_BOOT=1.
#
# MUTATION (programs/dev/mutate.cyr runs these; each writes `x` where a byte is wrong):
# mutant: merge_shifted_twice lib/string.cyr _mem_fwd_mis "store64(dst + i, (w >> sh) | (v << rs));" => "store64(dst + i, (w >> sh) | (v << sh));" -> "Mxxx4xxx"
# mutant: length_counts_the_bytes_below lib/string.cyr strlen " | ((1 << ((s & 7) << 3)) - 1);" => ";" -> "N0xxxxxxxE"
# mutant: shift_keeps_the_sign src/backend/riscv64/emit.cyr ESHRCL "    EW(S, 0x00B55533);   # srl a0, a0, a1\n" => "    EW(S, 0x40B55533);   # sra a0, a0, a1\n" -> "Mxxxxxxx"
# mutant: digits_from_one_word lib/math.cyr _f64p_upto8 "    if (s != 0) { v = v | (load64(a + 8) << (64 - s)); }\n" => "" -> "Z01234567U0xxxxxxx"
# CHANGELOG [6.8.4]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=mem_chunks_bare_metal_riscv64
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_KERNEL_BASE CYRIUS_KERNEL_FLAT CYRIUS_DCE CYRIUS_PIE CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
drv_cc main_riscv64 "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
CYRIUS_KERNEL=1 "$T/main_riscv64" < tests/fixtures/mem_chunks_kernel.cyr > "$T/k.elf" 2> "$T/k.err" && [ -s "$T/k.elf" ] \
    || { echo "FAIL: $G: the riscv64 kernel image did not build: $(grep -m2 -i error "$T/k.err" || true)"; exit 1; }

cannot() {
    if [ "${CYRIUS_REQUIRE_BOOT:-0}" = 1 ]; then echo "FAIL: $G: no $1, and CYRIUS_REQUIRE_BOOT=1"; exit 1; fi
    echo "SKIP: $G: no $1 (package qemu-system-riscv): the image was built and NOT booted"
    exit 77
}
command -v qemu-system-riscv64 > /dev/null 2>&1 || cannot qemu-system-riscv64
QR=0; : > "$T/serial"
timeout 30 qemu-system-riscv64 -M virt -m 128M -display none -monitor none -no-reboot -serial "file:$T/serial" \
    -kernel "$T/k.elf" > "$T/qemu.out" 2>&1 || QR=$?
if grep 'Unable to find the RISC-V BIOS' "$T/qemu.out" > /dev/null; then cannot "firmware for qemu-system-riscv64"; fi
# What stands behind the firmware's banner is the program's.
OUT=$(tr -d '\r' < "$T/serial" | awk 'on { print } /^Boot HART MEDELEG/ { on = 1 }' | tr -d '\n')
WANT=S1234567C1234567F1234567B1234567s01234567M1234567L1234567R1234567N01234567E01234567Q01234567H01234567Z01234567U01234567
if [ "$OUT" != "$WANT" ] || [ "$QR" != 0 ]; then
    echo "FAIL: $G: the image wrote '$OUT' (QEMU exit $QR), want '$WANT' and exit 0: an \`x\` is a wrong byte, and a line that ends early is a trap"
    exit 1
fi
echo "PASS: $G (a riscv64 kernel image fills, copies, moves, compares and scans the right bytes at every offset and every difference mod 8, and reads eight digits at every offset)"
exit 0
