#!/bin/sh
# riscv64_values.sh: 6.8.2
#
# A VALUE THAT IS NOT ONE INTEGER REGISTER HAS X86_64'S BITS ON RISCV64: A u128, A PAIR, A STRUCT, A FLOAT, A VECTOR.
#
# WHY. RISC-V has no carry flag and no 128-bit compare, and a fn's second value and the high half of a struct's pair,
# one register on x86_64, are two here. Its float unit answers one NaN whatever went in, sign-extends an f32, has no
# instruction that rounds to an integer and converts a NaN to the greatest i64. A vector is eight-byte pieces there and
# its verbs loops over single lanes, where a dot's sum depends on the order. riscv64_core.sh reads each emitter's
# words; that they are the right ones, at a carry out of the low half, at two halves that differ in sign, with one
# variable on both sides, for a NaN on either side, for three lanes of a kernel that takes four, only a run shows.
#
# Rows:
#   run      each program of tests/fixtures/riscv64_values/ prints what the same source prints on x86_64: as built, with
#            --pie, and with CYRIUS_WX=0
#              wide.cyr    u128 plus, minus, compare and truth over all pairs of sixteen edge values
#              pairs.cyr   a struct, a `Str`, a `dyn` and an `enum E: union` as a result, in two registers or copied
#              scalar.cyr  f64 and f32: operators, builtins, comparisons, conversions, literals, parameters, over all
#                          pairs of 28 edge values and 400 random pairs
#              lanes.cyr   every batch verb, 0 to 17 lanes and a count below 0, dst one of the sources or not (its x86_64
#                          kernels need a CPU with AVX2 and FMA; without them this program is a SKIP by name)
#              vectors.cyr vectors as arguments at all eight ordinals and as results, over a `defer` too
#              forms.cyr   vector locals worked on in place: an operation on three of them, dst one of the sources or not,
#                          an inlined fn's vector parameter read before and after a write, single lanes read, and vectors
#                          built lane by lane
#   base     no instruction of the last three programs is a vector one or a compressed one: every riscv64 Linux runs them
#   direct   a turn of two products through value forms runs no loop: 1,000 turns execute at most 105,000 instructions,
#            two thirds of the 157,287 they took through the batch verbs' loops. And lib/simd.cyr's splats are inlined:
#            1,000 turns of two of them, each a factor, at most 95,000, where calling them took 129,195. qemu counts, in
#            an empty environment, for a program's start walks its own: 3 instructions a variable
#   fused    f64_fma is `fmadd.d`: tests/tcyr/crossos/f64_fma.tcyr passes (glibc's bits, a NaN always
#            0xFFF8000000000000), and with an integer path that answers a marker f64_fma answers still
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
# mutant: ordinal_4_on_ordinal_0 src/backend/riscv64/vector.cyr _rv_vreg "return i - 8;" => "return i + 2;" -> "run: vectors"
# mutant: third_word_lost_to_defer src/backend/riscv64/emit.cyr EDEFER_RESTORE "    EW(S, 0x03013607);   # fld fa2, 48(sp)\n" => "" -> "run: vectors"
# mutant: one_lane_too_many src/backend/riscv64/vector.cyr _rv_vopen "return _rv_mv(S, 15, 10);" => "return _rv_addi(S, 15, 10, 1);" -> "run: lanes"
# mutant: count_below_zero_runs src/backend/riscv64/vector.cyr _rv_vclose "_rv_b(5, 0, 15, GCP(S) + 4 - top)" => "_rv_b(0, 0, 15, GCP(S) + 4 - top)" -> "run: lanes"
# mutant: one_running_sum src/backend/riscv64/vector.cyr _rv_vdot "_rv_vsum(S, k, i, i * w);" => "_rv_vsum(S, k, 0, i * w);" -> "run: lanes"
# mutant: fold_in_order src/backend/riscv64/vector.cyr _rv_vdot "_rv_vfold4(S, k, 0, 2, 1, 3);" => "_rv_vfold4(S, k, 0, 1, 2, 3);" -> "run: lanes"
# mutant: factor_first src/backend/riscv64/vector.cyr _rv_vscale "_rv_vop(S, 2, 1, 10, 11, 0);" => "_rv_vop(S, 2, 1, 10, 0, 11);" -> "run: lanes"
# mutant: product_unasked src/backend/riscv64/vector.cyr _rv_vmuladd "    _rv_vnan(S, k, k, 10, a, b);\n" => "" -> "run: lanes"
# mutant: fma_rounds_twice src/backend/riscv64/vector.cyr - "return _rv_vfmadd(S, 2, vbase, 1);" => "return _rv_vfmadd(S, 2, vbase, 0);" -> "run: lanes"
# mutant: third_nan_lost src/backend/riscv64/float.cyr ENAN_STUBS "EW(S, 0x20D68653);" => "EW(S, 0x00000013);" -> "run: lanes"
# mutant: byte_dot_unsigned src/backend/riscv64/vector.cyr EMIT_IVEC_DP8 "EW(S, 0x0005051B);" => "EW(S, 0x00000013);" -> "run: lanes"
# mutant: shift_count_unwrapped src/backend/riscv64/vector.cyr EMIT_IVEC_SHIFT "EW(S, _rv_i(0x13, 7, 13, 13, 8 * w - 1));" => "" -> "run: lanes"
# mutant: a_vector_instruction src/backend/riscv64/vector.cyr EMIT_IVEC_TBL8 "    _rv_mv(S, 12, 13);\n" => "    _rv_mv(S, 12, 13);\n    EW(S, 0x02A00057);   # vadd.vv v0, v10, v0\n" -> "base:"
# mutant: written_parameter_read_stale src/backend/riscv64/emit.cyr EFLSTORE "_prov_kill(idx); " => "" -> "run: forms"
# mutant: second_half_from_the_first src/backend/riscv64/vector.cyr _rv_vdirect "_rv_vfld(S, k, i, ra, da + o + i * w);" => "_rv_vfld(S, k, i, ra, da + i * w);" -> "run: forms"
# mutant: one_lane_asked_for_a_nan src/backend/riscv64/vector.cyr _rv_vside "EW(S, (l << 20) | (_rv_vtest(i) << 15)" => "EW(S, (l << 20) | (_rv_vtest(0) << 15)" -> "run: forms"
# mutant: right_nan_of_a_lane_first src/backend/riscv64/vector.cyr _rv_vside "_rv_vanew(S, k, k, 13 + i, i, b + i);" => "_rv_vanew(S, k, k, 13 + i, b + i, i);" -> "run: forms"
# mutant: far_vector_twice_as_far src/backend/riscv64/vector.cyr _rv_vdirect "    if (ra != 8) { da = 0; }\n" => "" -> "run: forms"
# mutant: gathered_and_loaded src/backend/riscv64/vector.cyr _lb_held "    return 1;\n}" => "    return 0;\n}" -> "run: forms"
# mutant: upper_lane_dropped src/backend/riscv64/vector.cyr _rv_vtwo "        r = 7;\n" => "" -> "run: forms"
# mutant: splat_with_what_is_above src/backend/riscv64/vector.cyr EVSPLAT "    if (w == 4) {" => "    if (w == 5) {" -> "run: forms"
# mutant: lane_sign_extended src/backend/riscv64/vector.cyr EVLANE_LD "_rv_width(w)" => "_rv_width(0 - w)" -> "run: forms"
# mutant: kernel_again src/backend/riscv64/emit.cyr - "var _BACKEND_VEC_IN_PLACE = 1;" => "var _BACKEND_VEC_IN_PLACE = 0;" -> "direct:"
# mutant: splat_called lib/simd.cyr - "#ifdef CYRIUS_ARCH_RISCV64\n#inline\n#endif\n#ifdef CYRIUS_ARCH_AARCH64\n#inline\n#endif\nfn f32v4_splat(" => "#ifdef CYRIUS_ARCH_AARCH64\n#inline\n#endif\nfn f32v4_splat(" -> "direct: 1,000 turns of two splats"
# mutant: fma_toward_zero lib/math.cyr f64_fma "0x43; 0x70; 0x10; 0x12;" => "0x43; 0x10; 0x10; 0x12;" -> "fused: f64_fma.tcyr"
# mutant: fma_by_the_integer_path lib/math.cyr f64_fma "    #ifndef CYRIUS_ARCH_RISCV64\n" => "    #ifdef CYRIUS_ARCH_RISCV64\n" -> "fused: the instruction"
# CHANGELOG [6.8.2]
#
# Exit 77 = could not run (no qemu-riscv64, or no AVX2 and FMA for lanes.cyr), named.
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
SKIPS=
while read -r p bytes flags; do
    np=$((np + 1))
    for f in $flags; do
        grep -qw "$f" /proc/cpuinfo 2> /dev/null && continue
        echo "  SKIP: run: $p: this CPU has no $f, so there is nothing to compare with"; SKIPS="$SKIPS $p"; continue 2
    done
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
lanes 1802352 avx2 fma
vectors 9928
forms 459200
LIST
nf=$(find "$F" -name '*.cyr' | wc -l | tr -d ' ')
[ "$np" = "$nf" ] || bad "run: $nf programs in $F, and $np of them run here"

# ── base ──
# The code segment from behind the headers on, word by word: none of the programs has a string there. A compressed
# instruction is one whose two low bits are not 11; a vector one has the opcode 57, or a float load's or store's (07,
# 27) with a width that is neither 4 bytes nor 8.
for p in lanes vectors forms; do
    [ -s "$T/$p.plain" ] || continue   # skipped, or red above
    size=$(od -An -v -tu8 -j96 -N8 "$T/$p.plain" | tr -d ' ')
    od -An -v -tx4 -w4 -j176 -N$((size - 176)) "$T/$p.plain" | tr -d ' ' > "$T/i"
    n=$(wc -l < "$T/i" | tr -d ' ')
    a=$(grep -cE '[^37bf]$' "$T/i" || true)
    b=$(grep -cE '[5d]7$|^.{4}[^23ab].[028a]7$' "$T/i" || true)
    [ "$a $b" = "0 0" ] && [ "$n" -ge 10000 ] && ok "base: $p: $n instructions, none compressed, none a vector's" \
        || bad "base: $p: of $n instructions (floor 10000) $a are compressed and $b a vector's: $(grep -m1 -E '[^37bf]$|[5d]7$|^.{4}[^23ab].[028a]7$' "$T/i" || true)"
done

# ── direct ──
# qemu writes a line for each instruction it runs, one to a block. `env -i`: the count is not the caller's environment's.
turns() {   # turns <what> <exit> <ceiling>: the program on stdin, for riscv64, runs at most <ceiling> instructions
    rc=0; "$T/rv" > "$T/turns" 2> "$T/m.err" || rc=$?
    chmod +x "$T/turns"
    rq=0; timeout 60 env -i "$(command -v qemu-riscv64)" -one-insn-per-tb -d exec,nochain -D "$T/turns.log" "$T/turns" > /dev/null 2>&1 || rq=$?
    n=$(grep -c '^Trace' "$T/turns.log" || true)
    if [ "$rc $rq" = "0 $2" ] && [ "$n" -ge 20000 ] && [ "$n" -le "$3" ]; then ok "direct: $1: $n instructions, at most $3"
    else bad "direct: $1: compile $rc, exit $rq, $n instructions, want exit $2 and at most $3: $(grep -m1 '^error' "$T/m.err" || true)"; fi
    rm -f "$T/turns.log"
}
turns "1,000 turns of two products" 50 105000 <<'CYR'
include "lib/simd.cyr"
fn vm(a: f32v4, b: f32v4): f32v4 { var c: f32v4 = f32v4_mul(a, b); return c; }
fn vd(a: f64v2, b: f64v2): f64v2 { var c: f64v2 = f64v2_mul(a, b); return c; }
fn main(): i64 {
    var x: f32v4 = f32v4_splat(0x3F800000);
    var p: f64v2 = f64v2_make(0x3FF0000000000000, 0x3FF0000000000000);
    var i = 0;
    while (i < 1000) { x = vm(x, x); p = vd(p, p); i = i + 1; }
    return (load32(&x) >> 23) + (load64(&p) >> 52) - 1100;
}
syscall(60, main());
CYR

turns "1,000 turns of two splats" 63 95000 <<'CYR'
include "lib/simd.cyr"
fn main(): i64 {
    var x: f32v4 = f32v4_splat(0x3F800000);
    var p: f64v2 = f64v2_splat(0x3FF0000000000000);
    var k = 0x3F800000;
    var i = 0;
    while (i < 1000) { x = f32v4_mul(x, f32v4_splat(k)); p = f64v2_mul(p, f64v2_splat(k << 32)); i = i + 1; }
    return load32(&x) >> 24;
}
syscall(60, main());
CYR

# ── fused ──
rc=0; "$T/rv" < tests/tcyr/crossos/f64_fma.tcyr > "$T/fma" 2> "$T/m.err" || rc=$?
chmod +x "$T/fma"
rq=0; timeout 60 qemu-riscv64 "$T/fma" > "$T/fma.out" 2>&1 || rq=$?
[ "$rc $rq" = "0 0" ] && grep -qx 'f64_fma: path = fmadd.d' "$T/fma.out" && grep -q '^116 passed, 0 failed' "$T/fma.out" \
    && ok "fused: f64_fma.tcyr: 116 rows, by fmadd.d" \
    || bad "fused: f64_fma.tcyr: compile $rc, exit $rq: $(grep -m1 '^error' "$T/m.err" || true) $(grep -m2 -E 'path =|FAIL' "$T/fma.out" | tr '\n' ' ' || true)"
mkdir "$T/m" && cp -R lib "$T/m/lib" || { echo "FAIL: $G: cannot copy lib/"; exit 1; }
awk '{ print } /^fn _f64_fma_soft\(a, b, c\): i64 \{$/ { print "    return 0x4242;" }' lib/math.cyr > "$T/m/lib/math.cyr"
[ "$(diff lib/math.cyr "$T/m/lib/math.cyr" | grep -c '^>' || true)" = 1 ] || bad "fused: lib/math.cyr's _f64_fma_soft is not where this row marks it"
cat > "$T/m/p.cyr" <<'CYR'
include "lib/math.cyr"
var r: f64 = f64_fma(0x3FF0000000400000, 0x3FEFFFFFFF800000, 0xBFF0000000000000);
var rc = 3;
if (load64(&r) == 0xBC30000000000000) { rc = 42; }
if (load64(&r) == 0x4242) { rc = 4; }
syscall(60, rc);
CYR
rc=0; ( cd "$T/m" && "$T/rv" < p.cyr ) > "$T/fma" 2> "$T/m.err" || rc=$?
rq=0; timeout 60 qemu-riscv64 "$T/fma" > /dev/null 2>&1 || rq=$?
[ "$rc $rq" = "0 42" ] && ok "fused: the instruction, not the integer path" \
    || bad "fused: the instruction: compile $rc, exit $rq, want 42 (4: the integer path answered): $(grep -m1 '^error' "$T/m.err" || true)"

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
if [ -n "$SKIPS" ]; then echo "SKIP: $G: not run:$SKIPS; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: what is wider than a register, a float and a vector are on riscv64 what they are on x86_64, in $np program(s)"
exit 0
