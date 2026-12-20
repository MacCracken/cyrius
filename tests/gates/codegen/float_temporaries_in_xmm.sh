#!/bin/sh
# float_temporaries_in_xmm.sh — 6.7.23: a float expression's temporaries stay in xmm registers (d registers on
# aarch64), and no operand takes a trip round the stack when the other one's code leaves the registers alone.
#
# WHY. `a * b + c` on f64 locals was 24 instructions for a multiply and an add: each operation took its left operand
# from the stack and its right one from rax, through two GPR moves each, and put the result back in rax, where the
# next operation pushed it (docs/development/issues/archived/2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md;
# sharira's and pravash's loops). x86 now reads the operands straight into xmm0 / xmm1, keeps a left operand in xmm0
# or xmm2-xmm5 while the right one is computed, and uses a value still in xmm0 from there (src/backend/x86/float.cyr
# `_fx_opnds`); aarch64 does the same in d0-d7 (src/backend/aarch64/emit.cyr), where an operation was the push and
# five instructions, and loads a plain operand into its d register. No operand changes place and nothing is fused, so
# every result keeps its bits: that half is tests/tcyr/crossos/float_expression_shapes.tcyr's, on every host.
#
# ROWS. Built by the compiler from src/ (GNU or LLVM objdump reads them: FAIL by name without one).
#   (1) the instruction count of whole fns, f64 and f32: `a * b + c`, a sum of three products, a nest five deep, a
#       comparison, a pair loop's body. The counts are exact ceilings — a ratchet: lower one when the code shrinks.
#       No fn among them pushes a float operand: the pair loop's eight pushes and pops are its element addresses'.
#   (2) CYRIUS_IR=1 is analysis only: on every crossos file named for a float it builds the default build's
#       bytes (jmp_to_next.sh and const_rhs_fold.sh check that on the compiler's own source, which has no float).
#   (3) float_expression_shapes passes whole in the default build, under CYRIUS_DCE=1 and under CYRIUS_IR=3, whose
#       passes read the moved and re-recorded nodes.
#   (4) aarch64, cross-built from src/: the same fns' instruction counts (each fn's size by CYRIUS_SYMS / 4).
#   (5) aarch64: float_expression_shapes passes whole under qemu-aarch64 (the hardware runs it on pi and ecb).
#   (6) the frontend's result stamps: a float operation that took its left operand's push back can end where its right
#       operand did, so `var b: bool = a * c * ok;` must still be refused, and the 0 / 1 of a comparison whose right
#       operand ends in f64_sqrt must not pass for the root's f64 (a false warning; the wrong value is row 3's), on both
#       backends.
#   (7) a global literal whose stores are dropped leaves no landing behind (`_gvs_undo`, parse/decl/gvar_init.cyr): the
#       float code after it is the same bytes whether an element is spelled `1` or as an if-expression, on both
#       backends.
#
# MUTATION PROOF (re-run by programs/dev/mutate.cyr): the xmm0 record kept across a landing, the operands swapped, the
# waiting register taken from under a nested operand, a moved fixup left where it was, the read of rax unrecorded
# before the pop and without one, the push's node left in the record, an f32's move taken for an f64's (3); the scan
# refusing everything, the value always moved through rax (1); the record consulted only with IR off (2). aarch64: the
# d0 record kept across a landing, a load before a landing made a float load, the operands swapped, the waiting
# register taken from under a nested operand, a push inside the right operand left unbalanced (5); the scan refusing
# everything (4); the stamps kept (6). x86: the stamps kept (3).
# The landings of a dropped literal left in place, on each backend (7).
# mutant: landing_keeps_xmm0 src/common/util.cyr _kfold_reset " _fx_cp = 0 - 1; return 0;" => " return 0;" -> "(3)"
# mutant: operands_swapped src/backend/x86/float.cyr _fx_binop "0xC0 | (_fx_d << 3) | _fx_s);" => "0xC0 | (_fx_s << 3) | _fx_d);" -> "(3)"
# mutant: nested_register_reused src/backend/x86/float.cyr _fx_scan "if (_fx_mx == 1) { return 2; }" => "if (_fx_mx > 0) { return 2; }" -> "(3)"
# mutant: fixup_not_moved src/backend/common/runtime.cyr _fx_shift "S64(fa, q + d);" => "S64(fa, q);" -> "(3)"
# mutant: rax_read_unrecorded src/backend/x86/float.cyr _fx_opnds "    _IR_REC0(S, IR_RAW_EMIT);\n    if (r != 0) { _fx_movaps(S, 1, _fx_s); }" => "    if (r != 0) { _fx_movaps(S, 1, _fx_s); }" -> "(3)"
# mutant: operand_load_unrecorded src/backend/x86/float.cyr _fx_opnds "        _IR_REC0(S, IR_RAW_EMIT);\n        if (r == 0)" => "        if (r == 0)" -> "(3)"
# mutant: push_node_kept src/backend/x86/float.cyr _fx_left "    if (_ir_enabled != 0) { _fx_ir_left(S, p, a, n); }\n" => "" -> "(3)"
# mutant: movd_taken_for_f64 src/backend/x86/float.cyr _fx_at "if (k == 1 || load32(p)" => "if (load32(p)" -> "(3)"
# mutant: scan_refuses src/backend/x86/float.cyr _fx_scan "if (hi - p > 1024)" => "if (hi > p)" -> "(1)"
# mutant: result_through_rax src/backend/x86/float.cyr _fx_at "if (c != _fx_cp) { return 0; }" => "return 0;" -> "(1)"
# mutant: ir_mode_differs src/backend/x86/float.cyr _fx_at "if (c != _fx_cp) { return 0; }" => "if (c != _fx_cp || _ir_enabled != 0) { return 0; }" -> "(2)"
# mutant: a64_landing_keeps_d0 src/common/util.cyr _kfold_reset " _fx_cp = 0 - 1; return 0;" => " return 0;" -> "(5)"
# mutant: a64_load_before_a_label src/backend/aarch64/emit.cyr _fx_ld "c == _fx_lbl || c < 4" => "c < 4" -> "(5)"
# mutant: a64_operands_swapped src/backend/aarch64/emit.cyr _fx_binop "(_fx_s << 16) | (_fx_d << 5)" => "(_fx_d << 16) | (_fx_s << 5)" -> "(5)"
# mutant: a64_nested_register_reused src/backend/aarch64/emit.cyr _fx_scan "if (_fx_mx == 1) { return 2; }" => "if (_fx_mx > 0) { return 2; }" -> "(5)"
# mutant: a64_fixup_not_moved src/backend/common/runtime.cyr _fx_shift "S64(fa, q + d);" => "S64(fa, q);" -> "(5)"
# mutant: a64_scan_refuses src/backend/aarch64/emit.cyr _fx_scan "if (hi <= p || hi - p > 1024)" => "if (hi > 0)" -> "(4)"
# mutant: a64_stamps_kept src/backend/aarch64/emit.cyr _fx_opnds "    _cg_stamps_void((tk >> 4) - 12, c);\n" => "" -> "(6)"
# mutant: stamps_kept src/backend/x86/float.cyr _fx_opnds "    _cg_stamps_void((tk >> 6) - 9, GCP(S));\n" => "" -> "(3)"
# mutant: dropped_literal_keeps_targets src/frontend/parse/decl/gvar_init.cyr _gvs_undo "    S64(S + 0x19E000, load64(m + 232));\n" => "" -> "(7) cc:"
# mutant: a64_dropped_literal_keeps_label src/frontend/parse/decl/gvar_init.cyr _gvs_undo "    _fx_lbl = load64(m + 224);\n" => "" -> "(7) cca:"
# CHANGELOG [6.7.23]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
cd "$R" || { echo "FAIL: float_temporaries_in_xmm: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: float_temporaries_in_xmm: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL: float_temporaries_in_xmm: neither objdump nor llvm-objdump is installed - the instructions cannot be counted"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: float_temporaries_in_xmm: no compiler at $CC"; exit 1; }
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: float_temporaries_in_xmm: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"
fails=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# ── row 1: instruction counts ──────────────────────────────────────────────────────────────────
cat > "$T/shape.cyr" <<'PROBE'
fn mad(a: f64, b: f64, c: f64): f64 { var r: f64 = a * b + c; return r; }
fn mads(a: f32, b: f32, c: f32): i64 { var r: f32 = a * b + c; return r; }
fn dot3(a: f64, b: f64, c: f64): f64 { return a * a + b * b + c * c; }
fn dot3s(a: f32, b: f32, c: f32): i64 { var r: f32 = a * a + b * b + c * c; return r; }
fn nest(a: f64, b: f64, c: f64): f64 { return a - b * (c - a * (b - c)); }
fn less(a: f64, b: f64, c: f64): i64 { return a * b < c; }
fn lesss(a: f32, b: f32, c: f32): i64 { return a * b < c; }
fn pair(p: *f64, m: *f64, xi: f64, yi: f64, h2: f64, n: i64): f64 {
    var rho: f64 = 0.0;
    var j = 0;
    while (j < n) {
        var dx: f64 = xi - p[j * 2];
        var dy: f64 = yi - p[j * 2 + 1];
        var r2: f64 = dx * dx + dy * dy;
        if (r2 < h2) { var q: f64 = h2 - r2; rho = rho + m[j] * (q * q * q); }
        j = j + 1;
    }
    return rho;
}
fn after(): i64 { return 0; }
syscall(60, 0);
PROBE
if CYRIUS_SYMS="$T/syms" "$T/cc" < "$T/shape.cyr" > "$T/shape" 2> "$T/shape.err" && [ -s "$T/shape" ] && [ -s "$T/syms" ]; then
    "$OD" -d "$T/shape" 2> /dev/null | grep -E '^ *[0-9a-f]+:' > "$T/shape.dis"
    # count <fn>: "<instructions> <pushes and pops of rax / rcx>"
    count() {
        set -- $(awk -v f="$1" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$T/syms")
        [ $# = 2 ] || { echo "0 0"; return; }
        awk -v lo="$1" -v hi="$2" '
            function pad(h) { while (length(h) < 16) h = "0" h; return h }
            { a = $1; sub(/:$/, "", a); a = pad(a) }
            a >= pad(lo) && a < pad(hi) { n++; if ($2 ~ /^5[0189]$/) s++ }
            END { print n + 0, s + 0 }' "$T/shape.dis"
    }
    while read -r f ceil pp; do
        set -- $(count "$f")
        if [ "$1" -gt 0 ] && [ "$1" -le "$ceil" ] && [ "$2" = "$pp" ]; then ok "(1) $f: $1 instructions, $2 pushes / pops"
        else bad "(1) $f: $1 instructions (want 1..$ceil), $2 pushes / pops (want $pp)"; fi
    done <<'WANT'
mad 19 0
mads 18 0
dot3 29 0
dot3s 29 0
nest 28 0
less 21 0
lesss 21 0
pair 133 8
WANT
else
    bad "(1) the shapes do not compile: $(grep -m1 '^error' "$T/shape.err")"
fi

# ── row 2: CYRIUS_IR=1 emits the default build's bytes on float programs ───────────────────────
n=0
diffs=0
for f in $(find tests/tcyr/crossos -name '*f64*.tcyr' -o -name '*f32*.tcyr' -o -name '*float*.tcyr' | sort); do
    "$T/cc" < "$f" > "$T/d" 2> /dev/null
    CYRIUS_IR=1 "$T/cc" < "$f" > "$T/i" 2> /dev/null
    if [ ! -s "$T/d" ]; then bad "(2) $f does not compile"; diffs=$((diffs + 1))
    elif ! cmp -s "$T/d" "$T/i"; then bad "(2) $f: the CYRIUS_IR=1 build differs from the default build"; diffs=$((diffs + 1)); fi
    n=$((n + 1))
done
if [ "$n" -lt 30 ]; then bad "(2) only $n crossos files are named for a float (want >= 30)"
elif [ "$diffs" = 0 ]; then ok "(2) CYRIUS_IR=1 builds the default build's bytes on $n float programs"; fi

# ── row 3: the crossos row under the modes that rewrite or drop code ───────────────────────────
src=tests/tcyr/crossos/float_expression_shapes.tcyr
[ -f "$src" ] || { echo "FAIL: float_temporaries_in_xmm: $src is missing"; exit 1; }
for mode in CYRIUS_IR=0 CYRIUS_DCE=1 CYRIUS_IR=3; do
    if env "$mode" "$T/cc" < "$src" > "$T/row" 2> "$T/row.err" && [ -s "$T/row" ]; then
        chmod +x "$T/row"
        rc=0; (cd "$T" && timeout 60 ./row > row.out 2>&1) || rc=$?
        if [ "$rc" = 0 ] && tail -1 "$T/row.out" | grep -q " passed, 0 failed"; then ok "(3) $mode: $(tail -1 "$T/row.out")"
        else bad "(3) $mode: exit $rc, $(tail -1 "$T/row.out")"; grep 'FAIL' "$T/row.out" | head -3; fi
    else
        bad "(3) $mode: $src does not compile: $(grep -m1 '^error' "$T/row.err")"
    fi
done

# ── row 4: aarch64's instruction counts ────────────────────────────────────────────────────────
if "$T/cc" < src/main_aarch64.cyr > "$T/cca" 2> "$T/cca.err" && [ -s "$T/cca" ]; then
    chmod +x "$T/cca"
    if CYRIUS_SYMS="$T/symsa" "$T/cca" < "$T/shape.cyr" > "$T/shapea" 2> "$T/shape.err" && [ -s "$T/shapea" ] && [ -s "$T/symsa" ]; then
        while read -r f ceil; do
            set -- $(awk -v f="$f" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$T/symsa")
            n=0
            [ $# = 2 ] && n=$(((0x$2 - 0x$1) / 4))
            if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ]; then ok "(4) aarch64 $f: $n instructions"
            else bad "(4) aarch64 $f: $n instructions (want 1..$ceil)"; fi
        done <<'WANT'
mad 19
mads 19
dot3 23
dot3s 25
nest 23
less 17
lesss 17
pair 101
WANT
    else
        bad "(4) the shapes do not compile for aarch64: $(grep -m1 '^error' "$T/shape.err")"
    fi

    # ── row 5: the crossos row on aarch64 ──────────────────────────────────────────────────────
    Q=""
    for q in qemu-aarch64 qemu-aarch64-static; do command -v "$q" > /dev/null 2>&1 && { Q=$q; break; }; done
    if [ -z "$Q" ]; then echo "  (5) NOT RUN: no qemu-aarch64 here - pi and ecb run $src"
    elif "$T/cca" < "$src" > "$T/rowa" 2> "$T/row.err" && [ -s "$T/rowa" ]; then
        chmod +x "$T/rowa"
        rc=0; (cd "$T" && timeout 120 "$Q" ./rowa > row.out 2>&1) || rc=$?
        if [ "$rc" = 0 ] && tail -1 "$T/row.out" | grep -q " passed, 0 failed"; then ok "(5) aarch64: $(tail -1 "$T/row.out")"
        else bad "(5) aarch64: exit $rc, $(tail -1 "$T/row.out")"; grep 'FAIL' "$T/row.out" | head -3; fi
    else
        bad "(5) $src does not compile for aarch64: $(grep -m1 '^error' "$T/row.err")"
    fi
else
    bad "(4) the aarch64 cross compiler does not build: $(grep -m1 '^error' "$T/cca.err")"
fi

# ── row 6: the result stamps ───────────────────────────────────────────────────────────────────
echo 'fn f(a: f64, c: f64, ok: bool): i64 { var b: bool = a * c * ok; return 1; }
syscall(60, f(1.0, 2.0, true));' > "$T/stamp.cyr"
echo 'fn t(a: f64, b: f64, c: f64, d: f64, e: f64, f: f64): i64 {
    var n: i64 = (a * b > (c - d * e) - (c - d * e) * f64_sqrt(f)) + 1;
    return n;
}
syscall(60, t(3.0, 2.0, 5.0, 1.0, 2.0, 4.0));' > "$T/stamp1.cyr"
for c in cc cca; do
    [ -x "$T/$c" ] || continue
    if "$T/$c" < "$T/stamp.cyr" > /dev/null 2> "$T/stamp.err"; then bad "(6) $c compiles \`var b: bool = a * c * ok;\` (the product read as \`ok\`)"
    elif grep -q "cannot initialize bool 'b' with a value that is not a bool" "$T/stamp.err"; then ok "(6) $c refuses a float product as a bool"
    else bad "(6) $c: $(grep -m1 '^error' "$T/stamp.err")"; fi
    if ! "$T/$c" < "$T/stamp1.cyr" > "$T/stamp1" 2> "$T/stamp.err" || [ ! -s "$T/stamp1" ]; then bad "(6) $c: \`(a * b > ..) + 1\` does not compile: $(grep -m1 '^error' "$T/stamp.err")"
    elif grep -q '^warning' "$T/stamp.err"; then bad "(6) $c takes a comparison's 0 / 1 for a float: $(grep -m1 '^warning' "$T/stamp.err")"
    else ok "(6) $c: a comparison that ends in f64_sqrt is an integer"; fi
done

# ── row 7: a dropped global literal leaves nothing behind ──────────────────────────────────────
lit() {
    printf 'struct P { x: i64; y: i64; }\nvar a: f64 = 1.5; var b: f64 = 2.5; var c: f64 = 3.5;\n'
    printf 'var p: P = P { %s, 2 };\na = a * b + c * (a - b);\nsyscall(60, p.x + p.y + f64_to(a));\n' "$1"
}
lit '1' > "$T/lit1.cyr"
lit '(if (1 < 2) { 1 } else { 1 })' > "$T/lit2.cyr"
for c in cc cca; do
    [ -x "$T/$c" ] || continue
    if ! "$T/$c" < "$T/lit1.cyr" > "$T/lit1" 2> "$T/lit.err" || [ ! -s "$T/lit1" ] || ! "$T/$c" < "$T/lit2.cyr" > "$T/lit2" 2> "$T/lit.err" || [ ! -s "$T/lit2" ]; then
        bad "(7) $c: the literals do not compile: $(grep -m1 '^error' "$T/lit.err")"
    elif cmp -s "$T/lit1" "$T/lit2"; then ok "(7) $c: a dropped literal's spelling does not change the code after it"
    else bad "(7) $c: the code after a dropped literal depends on how the literal is spelled"; fi
done

if [ "$fails" = 0 ]; then echo "PASS: float_temporaries_in_xmm — float temporaries stay in xmm / d registers, with the same bits and the same build under CYRIUS_IR=1"; exit 0; fi
echo "FAIL: float_temporaries_in_xmm — $fails check(s) failed"
exit 1
