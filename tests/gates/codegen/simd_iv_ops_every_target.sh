#!/bin/sh
# tests/gates/codegen/simd_iv_ops_every_target.sh — 6.7.22
#
# THE INTEGER VECTORS' BITWISE OPS, SHIFTS AND BYTE LOOKUP GIVE THE SCALAR ANSWER ON EVERY TARGET, FROM VECTOR CODE.
# iv_and / iv_or / iv_xor / iv_shr / iv_shl / iv_tbl8 (proposals/2026-11-09-integer-vector-bitwise-shift-and-byte-
# shuffle.md) and their lib/simd.cyr wrappers.
#
# WHY A GATE. The three crossos files run on the four hosts in the release gate; here they run on this box's x86,
# aarch64 (qemu), cx (cxvm) and PE (wine), from the tree's own compilers, so a kernel that is wrong on one target is
# red before a host is asked. Each target has a silent wrong answer of its own: x86 has no byte shift (the mask), NEON
# no `ushr #0` (the formula zeroes the lanes), SSE's and NEON's own count past the lane gives 0 and not the wrap, and
# pshufb / tbl disagree about an index past 15. And a per-lane scalar loop would pass every value row: axes X and A
# read the emitted instructions.
#
# AXES
#   R  simd_iv_bitwise_shift / simd_iv_tbl8 / simd_int_wrappers.tcyr: `<N> passed, 0 failed`, N from the source, a leg
#   P  a count written as a number: 8w - 1 compiles, 8w and -1 are refused, at w = 1 / 2 / 4 / 8; a const or an
#      expression of the same value compiles (it is computed, and wraps)
#   X  x86: the exact bytes of each packed op and their mnemonics; no tail loop for a literal n of whole registers
#   A  aarch64: the exact words, and no shift word at all for a written `iv_shr` by 0
#
# Exit 77 = could not run. A missing qemu-aarch64 or wine is a SKIP line by name; a cross compiler that does not build
# is RED.
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/codegen/simd_iv_ops_every_target.sh`):
# mutant: x86-byte-mask src/backend/x86/float.cyr _VK_IV_SHIFT_OP "if (w == 1) {" => "if (w == 0) {" -> "R simd_iv_bitwise_shift x86"
# mutant: x86-count-wrap src/backend/x86/float.cyr _VK_IV_SHIFT_SETUP "(w * 8 - 1) & 0x3F" => "0x7F" -> "R simd_iv_bitwise_shift x86"
# mutant: x86-index-mask src/backend/x86/float.cyr _VK_TBL8_OP "_VK_OP(S, 0x66, 0xDB, 0xCA);" => "" -> "R simd_iv_tbl8 x86"
# mutant: a64-ushr-0 src/backend/aarch64/emit.cyr _VKA_IV_SHIFT_SETUP "if (k == 0) { return 0; }" => "" -> "R simd_iv_bitwise_shift a64"
# mutant: a64-neg src/backend/aarch64/emit.cyr _VKA_IV_SHIFT_SETUP "if (op == 0) { EW(S, 0xCB0003E0); }" => "" -> "R simd_iv_bitwise_shift a64"
# mutant: a64-index-mask src/backend/aarch64/emit.cyr _VKA_TBL8_BODY "EW(S, 0x4E221C21);" => "" -> "R simd_iv_tbl8 a64"
# mutant: cx-count-wrap src/backend/cx/emit.cyr EMIT_IVEC_SHIFT "CX_EMIT(S, 32, 12, 12, 15);" => "" -> "R simd_iv_bitwise_shift cx"
# mutant: cx-table-half src/backend/cx/emit.cyr EMIT_IVEC_TBL8 "CX_EMIT(S, 18, 1, 1, 13);" => "" -> "R simd_iv_tbl8 cx"
# mutant: written-count src/frontend/parse/expr/intrin.cyr _iv_shift "k >= w * 8" => "k > w * 8" -> "P 8 at width 1"
# mutant: wrapper-width lib/simd.cyr i8v16_shr_ptr "iv_shr(&r, a_ptr, k, 16, 1)" => "iv_shr(&r, a_ptr, k, 8, 2)" -> "R simd_int_wrappers x86"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "SKIP: simd_iv_ops_every_target — no compiler at $CC"; exit 77; }
. "$ROOT/tests/gates/gate.inc"
cd "$ROOT" || { echo "FAIL: simd_iv_ops_every_target — cannot cd to $ROOT"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "SKIP: simd_iv_ops_every_target — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 77; }
WP="$T/wp"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
mkdir -p "$T/home"

LEGS="x86"
# cross <leg> <src> <out>: a cross compiler (or cxvm) from this tree
cross() {
    if "$CC" < "$2" > "$T/$3" 2> "$T/$3.err" && [ -s "$T/$3" ]; then chmod +x "$T/$3"; return 0; fi
    bad "$1: $2 did not build: $(grep -m1 '^error' "$T/$3.err")"; return 1
}
cross a64 src/main_aarch64.cyr cc_a64 && LEGS="$LEGS a64"
cross cx src/main_cx.cyr cc_cx && cross cx programs/cxvm.cyr cxvm && LEGS="$LEGS cx"
cross pe src/main_win.cyr cc_pe && LEGS="$LEGS pe"
cc_of() { case "$1" in x86) echo "$CC" ;; *) echo "$T/cc_$1" ;; esac; }
SKIPS=""

echo "R — the three crossos files on $LEGS:"
for f in simd_iv_bitwise_shift simd_iv_tbl8 simd_int_wrappers; do
    src=tests/tcyr/crossos/$f.tcyr
    n=$(grep -c '^assert_eq(' "$src")
    case $f in simd_iv_bitwise_shift) floor=23 ;; simd_iv_tbl8) floor=15 ;; *) floor=27 ;; esac
    [ "$n" -ge "$floor" ] || bad "R $f: $n assertions in the source (floor $floor)"
    for leg in $LEGS; do
        b="$T/$f.$leg"
        if ! "$(cc_of "$leg")" < "$src" > "$b" 2> "$b.err" || [ ! -s "$b" ]; then
            bad "R $f $leg: does not compile: $(grep -m1 '^error' "$b.err")"; continue
        fi
        chmod +x "$b"; rc=0
        case $leg in
            x86) timeout 120 "$b" > "$b.out" 2>&1 || rc=$? ;;
            cx)  timeout 300 "$T/cxvm" < "$b" > "$b.out" 2>&1 || rc=$? ;;
            a64) command -v qemu-aarch64 > /dev/null 2>&1 || { SKIPS="$SKIPS $f/a64(no-qemu-aarch64)"; continue; }
                 timeout 300 qemu-aarch64 "$b" > "$b.out" 2>&1 || rc=$? ;;
            pe)  command -v wine > /dev/null 2>&1 || { SKIPS="$SKIPS $f/pe(no-wine)"; continue; }
                 mv "$b" "$b.exe"
                 (cd "$T" && WINEPREFIX="$WP" HOME="$T/home" XDG_CACHE_HOME="$T/home/.cache" WINEDEBUG=-all \
                     WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' \
                     timeout 300 wine "$b.exe" > "$b.out" 2>&1) || rc=$? ;;
        esac
        last=$(tail -1 "$b.out" | tr -d '\r')
        case "$last" in
            "$n passed, 0 failed"*) if [ "$rc" = 0 ]; then ok "R $f $leg: $n passed"; else bad "R $f $leg: $n passed, exit $rc"; fi ;;
            *) bad "R $f $leg: want '$n passed, 0 failed', exit 0; got '$last', exit $rc: $(grep -a -m1 'FAIL' "$b.out" | tr -d '\r')" ;;
        esac
    done
done

echo "P — a written count is 0 .. 8w - 1; a const or an expression is computed:"
# count_rc <count> <width>: compile both shifts with it; the rc, and the error text in $T/p.err
count_rc() {
    printf 'const K = %s;\nfn f(d, a, n): i64 { iv_%s(d, a, %s, n, %s); return 0; }\nvar b[16];\nsyscall(60, f(&b, &b, 0));\n' \
        "$4" "$3" "$1" "$2" > "$T/p.cyr"
    "$CC" < "$T/p.cyr" > "$T/p" 2> "$T/p.err"
}
for w in 1 2 4 8; do
    last=$((8 * w - 1)); past=$((8 * w))
    for op in shr shl; do
        if count_rc $last $w $op $last; then ok "P $last at width $w (iv_$op): compiles"; else bad "P $last at width $w (iv_$op) refused: $(head -1 "$T/p.err")"; fi
        for c in $past -1; do
            if count_rc "$c" $w $op 0; then bad "P $c at width $w (iv_$op): compiled"
            elif grep -q "^error:<source>:2:35: iv shift count must be 0\.\.$last for width $w\$" "$T/p.err"; then ok "P $c at width $w (iv_$op): refused at the count"
            else bad "P $c at width $w (iv_$op): $(head -1 "$T/p.err")"; fi
        done
        for c in K "$last + 1" "(0 - 1)"; do
            if count_rc "$c" $w $op $past; then ok "P $c at width $w (iv_$op): a computed count compiles"
            else bad "P $c at width $w (iv_$op), computed: $(head -1 "$T/p.err")"; fi
        done
    done
done

# The probe: every op, a literal n of whole registers, so no tail; `computed` takes its count from a parameter.
cat > "$T/k.cyr" <<'PROBE'
fn written(d, a, b): i64 {
    iv_and(d, a, b, 16, 1); iv_or(d, a, b, 8, 2); iv_xor(d, a, b, 2, 8);
    iv_shr(d, a, 3, 16, 1); iv_shr(d, a, 3, 8, 2); iv_shr(d, a, 3, 4, 4); iv_shr(d, a, 3, 2, 8);
    iv_shl(d, a, 3, 16, 1); iv_shl(d, a, 3, 8, 2); iv_shl(d, a, 3, 4, 4); iv_shl(d, a, 3, 2, 8);
    iv_tbl8(d, a, b, 16);
    return 0;
}
fn computed(d, a, k): i64 {
    iv_shr(d, a, k, 16, 1); iv_shr(d, a, k, 8, 2); iv_shr(d, a, k, 4, 4); iv_shr(d, a, k, 2, 8);
    iv_shl(d, a, k, 16, 1); iv_shl(d, a, k, 8, 2); iv_shl(d, a, k, 4, 4); iv_shl(d, a, k, 2, 8);
    return 0;
}
var x[8];
var y[8];
var z[8];
written(&z, &x, &y);
computed(&z, &x, 3);
syscall(60, 0);
PROBE
echo "X — x86: the packed instructions, byte for byte:"
if ! command -v objdump > /dev/null 2>&1; then SKIPS="$SKIPS X(no-objdump)"
elif ! "$CC" < "$T/k.cyr" > "$T/k" 2> "$T/k.err" || [ ! -s "$T/k" ]; then bad "X: the probe does not compile: $(head -1 "$T/k.err")"
else
    objdump -d "$T/k" > "$T/k.dis" 2> /dev/null
    while IFS='|' read -r bytes mn; do
        if grep -qE "[[:space:]]$bytes +[[:space:]]*$mn" "$T/k.dis"; then ok "X $mn ($bytes)"; else bad "X $mn: no $bytes in the probe"; fi
    done <<'ROWS'
66 0f db c1|pand
66 0f eb c1|por
66 0f ef c1|pxor
66 0f 71 d0 03|psrlw
66 0f 72 d0 03|psrld
66 0f 73 d0 03|psrlq
66 0f 71 f0 03|psllw
66 0f 72 f0 03|pslld
66 0f 73 f0 03|psllq
66 0f d1 c3|psrlw
66 0f d2 c3|psrld
66 0f d3 c3|psrlq
66 0f f1 c3|psllw
66 0f f2 c3|pslld
66 0f f3 c3|psllq
66 0f db c2|pand
66 0f db ca|pand
66 0f 38 00 c1|pshufb
ROWS
    if grep -qE "48 83 c6 01 " "$T/k.dis"; then bad "X: a literal n of whole registers emitted a one-lane tail (add rsi, 1)"; else ok "X no tail for a literal n of whole registers"; fi
fi
echo "A — aarch64: the NEON words:"
# words <file>: the file's little-endian 32-bit words, one a line
words() { od -An -v -tx4 "$1" | tr -s ' ' '\n' | grep .; }
case " $LEGS " in *" a64 "*)
    if ! "$T/cc_a64" < "$T/k.cyr" > "$T/ka" 2> "$T/ka.err" || [ ! -s "$T/ka" ]; then bad "A: the probe does not compile: $(head -1 "$T/ka.err")"
    else
        words "$T/ka" > "$T/ka.w"
        while IFS='|' read -r word mn; do
            if grep -qx "$word" "$T/ka.w"; then ok "A $mn ($word)"; else bad "A $mn: no $word in the probe"; fi
        done <<'ROWS'
4e211c00|and v0.16b
4ea11c00|orr v0.16b
6e211c00|eor v0.16b
6f0d0400|ushr v0.16b, #3
6f1d0400|ushr v0.8h, #3
6f3d0400|ushr v0.4s, #3
6f7d0400|ushr v0.2d, #3
4f0b5400|shl v0.16b, #3
4f135400|shl v0.8h, #3
4f235400|shl v0.4s, #3
4f435400|shl v0.2d, #3
6e234400|ushl v0.16b
6e634400|ushl v0.8h
6ea34400|ushl v0.4s
6ee34400|ushl v0.2d
4e010060|tbl v0.16b
ROWS
        printf 'fn f(d, a): i64 { iv_shr(d, a, 0, 16, 1); iv_shr(d, a, 0, 8, 2); iv_shr(d, a, 0, 4, 4); iv_shr(d, a, 0, 2, 8); return 0; }\nvar x[8];\nsyscall(60, f(&x, &x));\n' > "$T/z.cyr"
        "$T/cc_a64" < "$T/z.cyr" > "$T/z" 2> /dev/null && [ -s "$T/z" ] && words "$T/z" > "$T/z.w" || echo 'no binary' > "$T/z.w"
        # ushr's immediate field 0001xxx .. 1xxxxxx is bits 22-16: every `6f??0400` word is a ushr of some lane
        if grep -q 'no binary' "$T/z.w"; then bad "A iv_shr by a written 0: the probe does not compile"
        elif grep -qE '^6f[0-9a-f]{2}0400$' "$T/z.w"; then bad "A iv_shr by a written 0 emits $(grep -E '^6f[0-9a-f]{2}0400$' "$T/z.w" | tr '\n' ' ')- a wider lane's shift by its whole width"
        else ok "A iv_shr by a written 0 emits no shift"; fi
    fi ;;
esac

[ -z "$SKIPS" ] || echo "  SKIP:$SKIPS"
ROW_FLOOR=96   # every row, when no leg is skipped
if [ -z "$SKIPS" ] && [ $((GATE_ROWS + GATE_FAILS)) -lt "$ROW_FLOOR" ]; then bad "only $((GATE_ROWS + GATE_FAILS)) rows ran (floor $ROW_FLOOR)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: simd_iv_ops_every_target — $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
echo "PASS: simd_iv_ops_every_target — $GATE_ROWS rows on $LEGS: the bitwise, shift and lookup kernels give the scalar answer, from vector code"
exit 0
