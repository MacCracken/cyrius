#!/bin/sh
# riscv64_values.sh: 6.8.2
#
# A VALUE THAT IS NOT ONE INTEGER REGISTER HAS X86_64'S BITS ON RISCV64: A u128, A PAIR, A STRUCT, A FLOAT.
#
# WHY. RISC-V has no carry flag and no 128-bit compare, and a fn's second value and the high half of a struct's pair,
# one register on x86_64, are two here. Its float unit answers one NaN whatever went in, sign-extends an f32, has no
# instruction that rounds to an integer and converts a NaN to the greatest i64. riscv64_core.sh reads each emitter's
# words; that they are the right ones, at a carry out of the low half, at two halves that differ in sign, with one
# variable on both sides, for a NaN on either side, only a run shows.
#
# Rows:
#   run      each program of tests/fixtures/riscv64_values/ prints what the same source prints on x86_64: as built, with
#            --pie, and with CYRIUS_WX=0
#              wide.cyr    u128 plus, minus, compare and truth over all pairs of sixteen edge values
#              pairs.cyr   a struct, a `Str`, a `dyn` and an `enum E: union` as a result, in two registers or copied
#              scalar.cyr  f64 and f32: operators, builtins, comparisons, conversions, literals, parameters, over all
#                          pairs of 28 edge values and 400 random pairs
#   folded   a program whose one float operation the compiler works out itself, and takes the code of back, carries no
#            stub that makes a NaN
#
# mutant: carry_dropped src/backend/riscv64/emit.cyr EW128_ACCM "            EW(S, 0x01E383B3);   # add t2, t2, t5\n" => "" -> "run: wide"
# mutant: borrow_dropped src/backend/riscv64/emit.cyr EW128_ACCM "            EW(S, 0x41E383B3);   # sub t2, t2, t5\n" => "" -> "run: wide"
# mutant: integer_carry_dropped src/backend/riscv64/emit.cyr EW128_ACCI "EW(S, 0x01EE83B3);" => "EW(S, 0x000E8393);" -> "run: wide"
# mutant: integer_borrow_dropped src/backend/riscv64/emit.cyr EW128_ACCI "EW(S, 0x41EE83B3);" => "EW(S, 0x000E8393);" -> "run: wide"
# mutant: high_words_signed src/backend/riscv64/emit.cyr EW128_CMP "EW(S, 0x01D3B533);" => "EW(S, 0x01D3A533);" -> "run: wide"
# mutant: low_words_always src/backend/riscv64/emit.cyr EW128_CMP "    EW(S, 0x01D39463);   # bne t2, t4, 8\n" => "" -> "run: wide"
# mutant: truth_of_the_low_word src/backend/riscv64/emit.cyr EW128_TST "EW(S, 0x00853383);" => "EW(S, 0x00053383);" -> "run: wide"
# mutant: second_value_unwritten src/backend/riscv64/emit.cyr EFLLOAD_STRUCT_INT_PAIR "return _rv_mv(S, 12, 11);" => "return 0;" -> "run: pairs"
# mutant: copy_one_word_short src/backend/riscv64/emit.cyr ESTRUCT_BYVAL_COPY "_rv_add(S, 13, 11, aligned);" => "_rv_add(S, 13, 11, aligned - 8);" -> "run: pairs"
# mutant: pointer_past_the_end src/backend/riscv64/emit.cyr ESTRUCT_BYVAL_COPY "    EW(S, 0xFED598E3);   # bne a1, a3, -16\n    return 0;" => "    EW(S, 0xFED598E3);\n    return _rv_mv(S, 10, 12);" -> "run: pairs"
# mutant: float_operands_swapped src/backend/riscv64/float.cyr _rv_fbinop "_rv_fopk(fop * 4, k, 12, 11, 7, 10)" => "_rv_fopk(fop * 4, k, 11, 12, 7, 10)" -> "run: scalar"
# mutant: single_not_zero_extended src/backend/riscv64/float.cyr _rv_fout "    if (k == 2) { return _rv_zx32(S); }\n" => "" -> "run: scalar"
# mutant: single_unboxed src/backend/riscv64/float.cyr _rv_fin "_rv_fopk(0x78, k, 0, 10, 0, fd)" => "_rv_fopk(0x78, 1, 0, 10, 0, fd)" -> "run: scalar"
# mutant: nan_unchecked src/backend/riscv64/float.cyr _rv_fresult "return _rv_nan_call(S, nk);" => "return 0;" -> "run: scalar"
# mutant: right_nan_first src/backend/riscv64/float.cyr _rv_nan_pair "    EW(S, _rv_fopk(0x50, k, 11, 11, 2, 6));   # feq t1, fa1, fa1\n    EW(S, _rv_fopk(0x70, k, 0, 11, 0, 10));" => "    EW(S, _rv_fopk(0x50, k, 12, 12, 2, 6));\n    EW(S, _rv_fopk(0x70, k, 0, 12, 0, 10));" -> "run: scalar"
# mutant: made_nan_positive src/backend/riscv64/float.cyr _rv_nan_pair "    EW(S, 0xFFF00513);   # li a0, -1\n" => "    EW(S, 0x00000513);   # li a0, 0\n" -> "run: scalar"
# mutant: narrowed_nan_unsigned src/backend/riscv64/float.cyr _rv_nan_narrow "EW(S, 0x01F31313);" => "EW(S, 0x02031313);" -> "run: scalar"
# mutant: taken_back_site_patched src/backend/riscv64/float.cyr _rv_nan_asks "if (load32(_codebuf_base + at) != 0xC0001073) { return 0; }" => "if (load32(_codebuf_base + at) != 0xC0001073) { return 1; }" -> "run: scalar"
# mutant: taken_back_site_asked src/backend/riscv64/float.cyr _rv_nan_asks "    if (at + 8 > end) { return 0; }\n" => "" -> "folded:"
# mutant: less_is_less_or_equal src/backend/riscv64/float.cyr _rv_fcmp "{ rm = 1; }" => "{ rm = 0; }" -> "run: scalar"
# mutant: not_equal_is_equal_or_nan src/backend/riscv64/float.cyr _rv_fcmp "    if (tok == 18) {\n        EW(S, 0x00154513);   # xori a0, a0, 1\n    }\n" => "" -> "run: scalar"
# mutant: floor_to_nearest src/backend/riscv64/float.cyr - "{ return _rv_fround(S, 2); }" => "{ return _rv_fround(S, 0); }" -> "run: scalar"
# mutant: rounding_past_2_52 src/backend/riscv64/float.cyr _rv_fround "    EW(S, 0x00030A63);   # beqz t1, 20\n" => "" -> "run: scalar"
# mutant: rounding_drops_the_sign src/backend/riscv64/float.cyr _rv_fround "    EW(S, 0x22B50553);   # fsgnj.d fa0, fa0, fa1\n" => "    EW(S, 0x00000013);   # nop\n" -> "run: scalar"
# mutant: nan_to_the_greatest src/backend/riscv64/float.cyr EF2I "    EW(S, 0x00657533);   # and a0, a0, t1\n" => "" -> "run: scalar"
# mutant: literal_without_room src/backend/riscv64/float.cyr _rv_flit "if (_rv_flit_f32(v) == 1) { end = 0; }" => "end = 0;" -> "run: scalar"
# mutant: literal_zero_extended src/backend/riscv64/float.cyr EFLIT_AT "    if (k == 2) { v = _rv_sext(v, 32); }\n" => "" -> "run: scalar"
# CHANGELOG [6.8.2]
#
# Exit 77 = could not run (no qemu-riscv64), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_values
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
ulimit -c 0
command -v qemu-riscv64 > /dev/null 2>&1 || { echo "SKIP: $G: no qemu-riscv64, so no program was run (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
F=tests/fixtures/riscv64_values

rc=0; "$CC" < src/main_riscv64.cyr > "$T/rv" 2> "$T/rv.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/rv" ] || { echo "FAIL: $G: src/main_riscv64.cyr does not build: $(grep -m1 '^error' "$T/rv.err" || true)"; exit 1; }
chmod +x "$T/rv"

# ── run ──
make_() {   # make_ <program> <mode>: $T/<program>.<mode>
    rc=0
    case $2 in
        plain) "$T/rv" < "$F/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
        pie) "$T/rv" --pie < "$F/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
        wx0) CYRIUS_WX=0 "$T/rv" < "$F/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
    esac
    chmod +x "$T/$1.$2"
    [ "$rc" = 0 ] && [ -s "$T/$1.$2" ] && return 0
    bad "run: $1 ($2) does not compile, rc $rc: $(grep -m1 '^error' "$T/m.err" || true)"
    return 1
}
# Each program, and how many bytes x86_64 prints: a program that stops early on both would print the same.
np=0
while read -r p bytes; do
    np=$((np + 1))
    rc=0; "$CC" < "$F/$p.cyr" > "$T/$p.x86" 2> "$T/m.err" || rc=$?
    chmod +x "$T/$p.x86"
    rx=0; timeout 60 "$T/$p.x86" > "$T/$p.want" 2>&1 || rx=$?
    n=$(wc -c < "$T/$p.want" | tr -d ' ')
    if [ "$rc $rx $n" != "0 42 $bytes" ]; then
        bad "run: $p on x86_64: compile $rc, exit $rx, $n bytes, want exit 42 and $bytes bytes: $(grep -m1 '^error' "$T/m.err" || true)"
        continue
    fi
    for m in plain pie wx0; do
        make_ "$p" $m || continue
        rc=0; timeout 60 qemu-riscv64 "$T/$p.$m" > "$T/$p.out" 2> "$T/q.err" || rc=$?
        if [ "$rc" = 42 ] && cmp -s "$T/$p.want" "$T/$p.out"; then ok "run: $p ($m): exit 42, the $bytes bytes x86_64 prints"
        else
            at=$(cmp "$T/$p.want" "$T/$p.out" 2>&1 | sed 's/.*differ: //; s/.*EOF/ends early:/' | head -1)
            bad "run: $p ($m): exit $rc, want 42; $(wc -c < "$T/$p.out" | tr -d ' ') bytes of $bytes, first difference: ${at:-none}"
        fi
    done
done <<'LIST'
wide 129296
pairs 6008
scalar 395072
LIST
nf=$(find "$F" -name '*.cyr' | wc -l | tr -d ' ')
[ "$np" = "$nf" ] || bad "run: $nf programs in $F, and $np of them run here"

# ── folded ──
# A stub is the one place that returns by `jr t0`. The control is the same program with an operation left to run.
stubs() {   # stubs <source>: how many the image of that program has, or `none built`
    rc=0; printf '%s\n' "$1" | "$T/rv" > "$T/f" 2> "$T/m.err" || rc=$?
    [ "$rc" = 0 ] && [ -s "$T/f" ] || { echo "none built"; return 0; }
    od -An -v -tx4 -w4 "$T/f" | grep -c 00028067 || true
}
a=$(stubs 'var g: f64 = 0.1 + 2; syscall(60, 42);')
b=$(stubs 'var g: f64 = 0.1 + 2; g = g * 3.0; syscall(60, 42);')
[ "$a $b" = "0 1" ] && ok "folded: no stub for a NaN where no float operation is left to run, one where one is" \
    || bad "folded: stubs for a NaN: $a where every operation is taken back, $b where one operation runs; want 0 and 1"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: what is wider than a register, and a float, is on riscv64 what it is on x86_64, in $np program(s)"
exit 0
