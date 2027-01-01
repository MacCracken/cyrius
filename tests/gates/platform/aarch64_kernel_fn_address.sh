#!/bin/sh
# aarch64_kernel_fn_address.sh — 6.8.4. In an aarch64 kernel image the address of a fn is the fn's, and a global's page
# is counted from where the reading instruction stands.
#
# WHY. The writer of the image puts 16 bytes that set sp in front of the code. They were counted for the globals and
# the strings, and not for a fn: `&f` was 16 bytes below f. A call through it ran the last four instructions of the fn
# before, which returned to that fn's own caller, or wherever the frame led: no fault, and f never ran. CYRIUS_SYMS
# wrote the same address. x86_64 and riscv64 count what stands in front.
#
# Rows, the image as it is and with CYRIUS_PIE=1, each with CYRIUS_DCE=1 too, where dead fns in front of the entry and
# of f have gone (the code is shorter by the bytes the note names, and by the nops of the fns that stay: 6.8.7):
#   map    CYRIUS_SYMS names f at an address where the image has a fn's first instruction (stp x29, x30, [sp, #-16]!)
#   boots  the image reads that word through `&f`, calls f through the pointer and a closure through its own, and
#          powers the machine off
#   globals (CYRIUS_PIE=1) every read of a global is the global's. There an address is a page and an offset, the page counted
#          from the reading instruction's own; counted 16 bytes low, an `adrp` in the first 16 bytes of a page read 4096
#          bytes too high. 1,500 reads a program, over a dozen pages, at four places of the code: 16 bytes apart, so that
#          at two of them each page begins with one
#   addresses (CYRIUS_PIE=1) ... and 1,500 times `&g` in the same program is g's address. Since 6.8.8 a read of a whole global
#          is `adrp; ldr` and its address `adrp; add`: each has a writer of its own
#   copied (CYRIUS_PIE=0) a fn whose code is copied 64 MiB up and called there reads its global, its string and the address
#          of another fn as it does where it was linked: the start of a second core, or what runs before the map is on.
#          With `adrp`, as a program for Linux has it since 6.8.7, it would count from where it runs
#   stack  those 16 bytes set sp to the end of the image's segment, down to a multiple of 16. A processor refuses a load
#          or store through any other sp and QEMU does not, so no boot row can see it: half the kernels had one (6.8.6)
#   code   each address the code holds - a global's, a string's, a fn's - is in the image, at a low base, past 4 GiB and in
#          the upper half (0xFFFF..), where the top 16 bits of each, and of sp, were left 0 (6.8.6)
#
# mutant: entry_before_the_stack_setup src/backend/aarch64/fixup.cyr _entry_base "return _kernel_load_base(S) + 0x78 + 16;" => "return _kernel_load_base(S) + 0x78;" -> "map: (CYRIUS_PIE=0"
# mutant: map_not_written_again src/backend/common/dce_words.cyr _dce_word_compact "    _emit_sym_dump(S, _entry_base(S), sw);" => "" -> "map: (CYRIUS_PIE=0 CYRIUS_DCE=1)"
# mutant: strings_left_behind src/backend/aarch64/fixup.cyr _a64_data "        sc = 1;\n" => "" -> "boots: (CYRIUS_PIE=0 CYRIUS_DCE=1)"
# mutant: pie_entry_first src/backend/aarch64/fixup.cyr _entry_base "    if (L64(S + 0x18FCA0) == 1) {" => "    if (_pie_mode == 1) { return 0x78; }\n    if (L64(S + 0x18FCA0) == 1) {" -> "boots: (CYRIUS_PIE=1"
# mutant: page_of_a_global_16_low src/backend/aarch64/fixup.cyr FIXUP_ADRP_LDR "var pc = entry + coff;" => "var pc = entry + coff - 16;" -> "globals: (CYRIUS_PIE=1"
# mutant: page_of_an_address_16_low src/backend/aarch64/fixup.cyr FIXUP_ADRP_ADD "var pc = entry + coff;" => "var pc = entry + coff - 16;" -> "addresses: (CYRIUS_PIE=1"
# mutant: stack_not_a_multiple_of_16 src/backend/aarch64/fixup.cyr EMITELF_KERNEL "(base + memsz) & (0 - 16)" => "base + memsz" -> "stack: 0x40000000 0"
# mutant: upper_half_address_cut src/backend/aarch64/fixup.cyr _a64_adr0 "(v >> 48) == 0xFFFF" => "(v >> 48) == 0xFFFE" -> "code: 0xFFFF000040080000 0"
# mutant: low_address_set_high src/backend/aarch64/fixup.cyr _a64_adr0 "(v >> 48) == 0xFFFF" => "(v >> 32) != 0" -> "code: 0x140300000 0"
# mutant: upper_half_stack_cut src/backend/aarch64/fixup.cyr EMITELF_KERNEL "_a64_adr0(9, stack_top)" => "0xD2800009 | ((stack_top & 0xFFFF) << 5)" -> "stack: 0xFFFF000040080000 0"
# mutant: kernel_counts_from_where_it_runs src/backend/aarch64/emit.cyr _a64_pcrel "if (L64(S + 0x18FCA0) == 0 || _pie_mode == 1) { return 1; }\n    return 0;" => "return 1;" -> "copied: CYRIUS_DCE=0"
# CHANGELOG [6.8.4] [6.8.7] [6.8.8]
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
nn() { od -An -v -tx4 -w4 "$1" | grep -c '^ d503201f$' || true; }   # the nops of an image
for m in "CYRIUS_PIE=0 CYRIUS_DCE=0" "CYRIUS_PIE=0 CYRIUS_DCE=1" "CYRIUS_PIE=1 CYRIUS_DCE=0" "CYRIUS_PIE=1 CYRIUS_DCE=1"; do
    # shellcheck disable=SC2086 # $m is two assignments
    rc=0; env $m CYRIUS_SYMS="$T/syms" "$T/main_aarch64" < "$T/k.cyr" > "$T/k" 2> "$T/e" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/k" ]; then bad "map: ($m) the image does not build, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
    z=$(u "$T/k" $(($(u "$T/k" 40) + 96)))   # the size of .text, the first section
    case $m in
        *DCE=0) z0=$z; n0=$(nn "$T/k") ;;
        *) b=$(sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated (.*$/\1/p' "$T/e"); d=$((z0 - z - ${b:-0}))
           [ "${b:-0}" -gt 0 ] && [ "$d" -ge -4 ] && [ "$d" -le $(((n0 - $(nn "$T/k")) * 4 + 4)) ] || bad "boots: ($m) the code is $z0 bytes without the flag and $z with it, and the note says that ${b:-none} went" ;;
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
# at3 <word> <word> <word>: $a, the address that MOVZ, or for the upper half MOVN, and two MOVKs make.
at3() { a=$((($1 >> 5) & 0xFFFF)); [ $(($1 & 0x40000000)) != 0 ] || a=$((~a))
    a=$(((a & ~0xFFFF0000) | ((($2 >> 5) & 0xFFFF) << 16))); a=$(((a & ~0xFFFF00000000) | ((($3 >> 5) & 0xFFFF) << 32))); }
# The second kernel has 8 zero bytes more and no other code, so one of the two does not end at a multiple of 16.
cp "$T/k.cyr" "$T/k0.cyr"
{ cat "$T/k.cyr"; echo 'var z8[1];'; } > "$T/k8.cyr"
for m in "0x40000000 0" "0x140300000 0" "0xFFFF000040080000 0" "0xFFFF000040080000 1"; do   # a base, CYRIUS_DCE
    b=${m% *}; ends=
    for k in k0 k8; do
        rc=0; CYRIUS_DCE=${m#* } CYRIUS_KERNEL_BASE=$b "$T/main_aarch64" < "$T/$k.cyr" > "$T/k" 2> "$T/e" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/k" ]; then bad "stack: $m ($k) the image does not build, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
        lo=$(od -An -v -td8 -j80 -N8 "$T/k" | tr -d ' '); end=$((lo + $(od -An -v -td8 -j104 -N8 "$T/k")))
        ends="$ends $((end & 15))"
        # shellcheck disable=SC2046 # the words of .text
        set -- $(od -An -v -tu4 -j120 -N$(u "$T/k" $(($(u "$T/k" 40) + 96))) "$T/k")
        op=$(printf '%x %x %x %x' $(($1 & 0xBFE0001F)) $(($2 & 0xFFE0001F)) $(($3 & 0xFFE0001F)) "$4")
        at3 "$1" "$2" "$3"
        if [ "$op" = "92800009 f2a00009 f2c00009 9100013f" ] && [ "$a" = $((end & ~15)) ]; then
            ok "stack: $m ($k) sp is the end of the image, down to a multiple of 16"
        else bad "stack: $m ($k) sp is set to $a by '$op', and the image ends at $end"; fi
        shift 4; n=0; out=
        while [ $# -ge 3 ]; do
            r=$(($1 & 31))
            if [ $(($1 & 0xBFE00000)) = $((0x92800000)) ] && [ $(($2 & 0xFFE0001F)) = $((0xF2A00000 | r)) ] && [ $(($3 & 0xFFE0001F)) = $((0xF2C00000 | r)) ]; then
                at3 "$1" "$2" "$3"; n=$((n + 1))
                [ "$a" -ge "$lo" ] && [ "$a" -lt "$end" ] || out="$out $a"
            fi
            shift
        done
        [ "$n" -ge 8 ] && [ -z "$out" ] && ok "code: $m ($k) each of the $n addresses in the code is in the image" \
            || bad "code: $m ($k) $n addresses in the code (want 8 or more), and these are not in the image ($lo to $end):$out"
    done
    # With CYRIUS_DCE=1 the 8 bytes go, for no code names them: that image is here for its addresses, patched twice.
    case "${m#* }$ends" in "0 0 8" | "0 8 0" | 1*) ;; *) bad "stack: $m the two images end at$ends past a multiple of 16: want 0 and 8, else nothing here is measured" ;; esac
done
cat > "$T/c.cyr" <<'EOK'
kernel;
include "lib/fnptr.cyr"
fn putc(c): i64 { store32(0x09000000, c); return 0; }
fn dead(x): i64 { var y = x * 3; putc(y); return y + 1; }
fn power_off(): i64 { asm { 0x00; 0x01; 0x80; 0xD2; 0x00; 0x80; 0xB0; 0xF2; 0x02; 0x00; 0x00; 0xD4; } return 0; }
var g = 71; var seen = 0;
fn there(x): i64 { return x + 2; }
fn look(p): i64 { seen = g + load8("\x01"); store64(p, &there); return g; }
fn behind(x): i64 { return x; }
var at = 0x44000000; var got = 0;
fn move(): i64 { var i = 0; while (&look + i < &behind) { store32(at + i, load32(&look + i)); i = i + 4; } return i; }
if (move() > 40) { putc(fncall1(at, &got)); putc(seen); putc(fncall1(got, 71)); }
power_off();
EOK
[ -z "$QEMU" ] || for m in CYRIUS_DCE=0 CYRIUS_DCE=1; do
    rc=0; env "$m" "$T/main_aarch64" < "$T/c.cyr" > "$T/c" 2> "$T/e" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/c" ]; then bad "copied: $m the image does not build, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
    rc=0; : > "$T/serial"; timeout 30 "$QEMU" -M virt -cpu cortex-a72 -m 128M -display none -monitor none -no-reboot \
        -serial "file:$T/serial" -kernel "$T/c" > "$T/o" 2>&1 < /dev/null || rc=$?
    out=$(cat "$T/serial" 2> /dev/null || true)
    [ "$rc" = 0 ] && [ "$out" = GHI ] && ok "copied: $m the fn reads its global, its string and a fn's address from where it was copied to" \
        || bad "copied: $m the image wrote '$out' (QEMU exit $rc), want 'GHI'"
done
if [ -n "$QEMU" ]; then
    reads=$(i=0; while [ "$i" -lt 1500 ]; do echo 'n = n + g;'; i=$((i + 1)); done)
    addrs=$(echo "$reads" | sed 's/g;/\&g;/')
    for k in 0 4 8 12; do
        {   printf '%s\n' 'kernel;' 'fn putc(c): i64 { store32(0x09000000, c); return 0; }' \
                'fn power_off(): i64 { asm { 0x00; 0x01; 0x80; 0xD2; 0x00; 0x80; 0xB0; 0xF2; 0x02; 0x00; 0x00; 0xD4; } return 0; }' 'var g = 3;'
            printf 'fn pad(): i64 { asm { '; i=0; while [ "$i" -le "$k" ]; do printf '0x1F; 0x20; 0x03; 0xD5; '; i=$((i + 1)); done; echo '} return 0; }'
            printf '%s\n' 'fn sum(): i64 { var n = 0;' "$reads" 'return n; }' 'fn adr(): i64 { var n = 0;' "$addrs" 'return n; }' 'pad();' \
                'if (sum() == 4500) { putc(71); } else { putc(120); }' 'if (adr() == 1500 * &g) { putc(72); } else { putc(120); }' 'power_off();'
        } > "$T/g.cyr"
        rc=0; CYRIUS_PIE=1 "$T/main_aarch64" < "$T/g.cyr" > "$T/g" 2> "$T/e" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/g" ]; then bad "globals: (CYRIUS_PIE=1, $k instructions in front) the image does not build, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
        rc=0; timeout 30 "$QEMU" -M virt -cpu cortex-a72 -m 128M -display none -monitor none -no-reboot \
            -serial "file:$T/serial" -kernel "$T/g" > "$T/o" 2>&1 < /dev/null || rc=$?
        out=$(cat "$T/serial" 2> /dev/null || true)
        case $rc$out in 0G?) ok "globals: (CYRIUS_PIE=1, $k instructions in front) 1500 reads of a global are the global's" ;;
            *) bad "globals: (CYRIUS_PIE=1, $k instructions in front) the image wrote '$out' (QEMU exit $rc), want 'GH': a read of a global was not the global's" ;; esac
        case $rc$out in 0?H) ok "addresses: (CYRIUS_PIE=1, $k instructions in front) 1500 addresses of a global are the global's" ;;
            *) bad "addresses: (CYRIUS_PIE=1, $k instructions in front) the image wrote '$out' (QEMU exit $rc), want 'GH': an address of a global was not the global's" ;; esac
    done
fi
if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -z "$QEMU" ]; then
    [ "${CYRIUS_REQUIRE_BOOT:-0}" != 1 ] || { echo "FAIL: $G: qemu-system-aarch64 absent but CYRIUS_REQUIRE_BOOT=1"; exit 1; }
    echo "SKIP: $G: no qemu-system-aarch64, so no image was started; the $GATE_ROWS map rows are green (exit 77: a SKIP, not a PASS)"; exit 77
fi
echo "PASS: $G: $GATE_ROWS rows: the address of a fn in an aarch64 kernel image is where the fn is, a call through it runs the fn, a --pie image reads its globals and no other word, code that was copied elsewhere reads its own, sp starts at a multiple of 16, and at a base in the upper half each address is there"
exit 0
