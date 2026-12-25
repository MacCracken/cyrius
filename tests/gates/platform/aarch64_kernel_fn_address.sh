#!/bin/sh
# aarch64_kernel_fn_address.sh — 6.8.4. In an aarch64 kernel image the address of a fn is the fn's.
#
# WHY. The writer of the image puts 16 bytes that set sp in front of the code. They were counted for the globals and
# the strings, and not for a fn: `&f` was 16 bytes below f. A call through it ran the last four instructions of the fn
# before, which returned to that fn's own caller, or wherever the frame led: no fault, and f never ran. CYRIUS_SYMS
# wrote the same address. x86_64 and riscv64 count what stands in front.
#
# Rows, the image as it is and with CYRIUS_PIE=1, each with CYRIUS_DCE=1 too, where dead fns in front of the entry and
# of f have gone (the code is shorter by the bytes the note names):
#   map    CYRIUS_SYMS names f at an address where the image has a fn's first instruction (stp x29, x30, [sp, #-16]!)
#   boots  the image reads that word through `&f`, calls f through the pointer and a closure through its own, and
#          powers the machine off
#
# mutant: entry_before_the_stack_setup src/backend/aarch64/fixup.cyr _entry_base "return _kernel_load_base(S) + 0x78 + 16;" => "return _kernel_load_base(S) + 0x78;" -> "map: (CYRIUS_PIE=0"
# mutant: map_not_written_again src/backend/common/dce_words.cyr _dce_word_compact "    _emit_sym_dump(S, _entry_base(S), sw);" => "" -> "map: (CYRIUS_PIE=0 CYRIUS_DCE=1)"
# mutant: strings_left_behind src/backend/aarch64/fixup.cyr _a64_data "        sc = 1;\n" => "" -> "boots: (CYRIUS_PIE=0 CYRIUS_DCE=1)"
# mutant: pie_entry_first src/backend/aarch64/fixup.cyr _entry_base "    if (L64(S + 0x18FCA0) == 1) {" => "    if (_pie_mode == 1) { return 0x78; }\n    if (L64(S + 0x18FCA0) == 1) {" -> "boots: (CYRIUS_PIE=1"
# CHANGELOG [6.8.4]
#
# Exit 77 without qemu-system-aarch64, once the map rows are green; a FAIL under CYRIUS_REQUIRE_BOOT=1.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=aarch64_kernel_fn_address
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_KERNEL CYRIUS_KERNEL_BASE CYRIUS_DCE CYRIUS_PIE CYRIUS_WX CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
drv_cc main_aarch64 "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
QEMU=$(command -v qemu-system-aarch64 || true)

cat > "$T/k.cyr" <<'EOK'
kernel;
include "lib/fnptr.cyr"
fn putc(c): i64 { store32(0x09000000, c); return 0; }
fn dead(x): i64 { var y = x * 3; putc(y); return y + 1; }
# PSCI SYSTEM_OFF: movz x0, #8; movk x0, #0x8400, lsl #16; hvc #0 (QEMU exits)
fn power_off(): i64 { asm { 0x00; 0x01; 0x80; 0xD2; 0x00; 0x80; 0xB0; 0xF2; 0x02; 0x00; 0x00; 0xD4; } return 0; }
fn f(x): i64 { putc(x); return x + 1; }
var p = &f;
if (load32(p) == 0xA9BF7BFD) { putc(65); }
putc(fncall1(p, 66));
var c = |x| { return x + 2; };
putc(fncall1(c, 66));
var s = "\x45\x46";
putc(load8(s));
putc(load8(s + 1));
power_off();
EOK
u() { od -An -v -tu8 -j"$2" -N8 "$1" | tr -d ' '; }
for m in "CYRIUS_PIE=0 CYRIUS_DCE=0" "CYRIUS_PIE=0 CYRIUS_DCE=1" "CYRIUS_PIE=1 CYRIUS_DCE=0" "CYRIUS_PIE=1 CYRIUS_DCE=1"; do
    # shellcheck disable=SC2086 # $m is two assignments
    rc=0; env $m CYRIUS_SYMS="$T/syms" "$T/main_aarch64" < "$T/k.cyr" > "$T/k" 2> "$T/e" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/k" ]; then bad "map: ($m) the image does not build, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
    z=$(u "$T/k" $(($(u "$T/k" 40) + 96)))   # the size of .text, the first section
    case $m in
        *DCE=0) z0=$z ;;
        *) b=$(sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated$/\1/p' "$T/e"); d=$((z0 - z - ${b:-0}))
           [ "${b:-0}" -gt 0 ] && [ "$d" -ge -4 ] && [ "$d" -le 4 ] || bad "boots: ($m) the code is $z0 bytes without the flag and $z with it, and the note says that ${b:-none} went" ;;
    esac
    va=$(sed -n 's/ f$//p' "$T/syms")
    # The one segment's address in memory; it is loaded from the file's first byte.
    base=$(u "$T/k" 80)
    w=; [ -z "$va" ] || w=$(od -An -v -tx4 -j$((0x$va - base)) -N4 "$T/k" 2> /dev/null | tr -d ' ')
    [ "$w" = a9bf7bfd ] && ok "map: ($m) f is at $va, and a fn begins there" \
        || bad "map: ($m) f is said to be at '$va', where the image has the word '$w', not a fn's first"
    [ -n "$QEMU" ] || continue
    rc=0; timeout 30 "$QEMU" -M virt -cpu cortex-a72 -m 128M -display none -monitor none -no-reboot \
        -serial "file:$T/serial" -kernel "$T/k" > "$T/o" 2>&1 < /dev/null || rc=$?
    out=$(cat "$T/serial" 2> /dev/null || true)
    [ "$rc" = 0 ] && [ "$out" = ABCDEF ] && ok "boots: ($m) f runs through its address, and so does a closure" \
        || bad "boots: ($m) the image wrote '$out' (QEMU exit $rc), want 'ABCDEF'"
done
if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -z "$QEMU" ]; then
    [ "${CYRIUS_REQUIRE_BOOT:-0}" != 1 ] || { echo "FAIL: $G: qemu-system-aarch64 absent but CYRIUS_REQUIRE_BOOT=1"; exit 1; }
    echo "SKIP: $G: no qemu-system-aarch64, so no image was started; the $GATE_ROWS map rows are green (exit 77: a SKIP, not a PASS)"; exit 77
fi
echo "PASS: $G: $GATE_ROWS rows: the address of a fn in an aarch64 kernel image is where the fn is, and a call through it runs the fn"
exit 0
