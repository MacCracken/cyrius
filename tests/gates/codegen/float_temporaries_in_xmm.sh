#!/bin/sh
# float_temporaries_in_xmm.sh — 6.7.23: a float expression's temporaries stay in xmm registers, and no operand takes
# a trip round the stack when the other one's code leaves the registers alone.
#
# WHY. `a * b + c` on f64 locals was 24 instructions for a multiply and an add: each operation took its left operand
# from the stack and its right one from rax, through two GPR moves each, and put the result back in rax, where the
# next operation pushed it (docs/development/issues/2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md;
# sharira's and pravash's loops). x86 now reads the operands straight into xmm0 / xmm1, keeps a left operand in xmm0
# or xmm2-xmm5 while the right one is computed, and uses a value still in xmm0 from there (src/backend/x86/float.cyr
# `_fx_opnds`). No operand changes place and nothing is fused, so every result keeps its bits: that half is
# tests/tcyr/crossos/float_expression_shapes.tcyr's, on every host.
#
# ROWS. Built by the compiler from src/ (GNU or LLVM objdump reads them: FAIL by name without one).
#   (1) the instruction count of whole fns, f64 and f32: `a * b + c`, a sum of three products, a nest five deep, a
#       comparison, a pair loop's body. The counts are exact ceilings — a ratchet: lower one when the code shrinks.
#       No fn among them pushes a float operand: the pair loop's eight pushes and pops are its element addresses'.
#   (2) CYRIUS_IR=1 is analysis only: on every crossos file named for a float it builds the default build's
#       bytes (jmp_to_next.sh and const_rhs_fold.sh check that on the compiler's own source, which has no float).
#   (3) float_expression_shapes passes whole in the default build, under CYRIUS_DCE=1 and under CYRIUS_IR=3, whose
#       passes read the moved and re-recorded nodes.
#
# MUTATION PROOF (re-run by programs/dev/mutate.cyr): the xmm0 record kept across a landing, the operands swapped, the
# waiting register taken from under a nested operand, a moved fixup left where it was, the read of rax unrecorded
# before the pop and without one, the push's node left in the record, an f32's move taken for an f64's (3); the scan
# refusing everything, the value always moved through rax (1); the record consulted only with IR off (2).
# mutant: landing_keeps_xmm0 src/common/util.cyr _kfold_reset " _fx_cp = 0 - 1; return 0;" => " return 0;" -> "(3)"
# mutant: operands_swapped src/backend/x86/float.cyr _fx_binop "0xC0 | (_fx_d << 3) | _fx_s);" => "0xC0 | (_fx_s << 3) | _fx_d);" -> "(3)"
# mutant: nested_register_reused src/backend/x86/float.cyr _fx_scan "if (_fx_mx == 1) { return 2; }" => "if (_fx_mx > 0) { return 2; }" -> "(3)"
# mutant: fixup_not_moved src/backend/x86/float.cyr _fx_shift "S64(fa, q + d);" => "S64(fa, q);" -> "(3)"
# mutant: rax_read_unrecorded src/backend/x86/float.cyr _fx_opnds "    _IR_REC0(S, IR_RAW_EMIT);\n    if (r != 0) { _fx_movaps(S, 1, _fx_s); }" => "    if (r != 0) { _fx_movaps(S, 1, _fx_s); }" -> "(3)"
# mutant: operand_load_unrecorded src/backend/x86/float.cyr _fx_opnds "        _IR_REC0(S, IR_RAW_EMIT);\n        if (r == 0)" => "        if (r == 0)" -> "(3)"
# mutant: push_node_kept src/backend/x86/float.cyr _fx_left "    if (_ir_enabled != 0) { _fx_ir_left(S, p, a, n); }\n" => "" -> "(3)"
# mutant: movd_taken_for_f64 src/backend/x86/float.cyr _fx_at "if (k == 1 || load32(p)" => "if (load32(p)" -> "(3)"
# mutant: scan_refuses src/backend/x86/float.cyr _fx_scan "if (hi - p > 1024)" => "if (hi > p)" -> "(1)"
# mutant: result_through_rax src/backend/x86/float.cyr _fx_at "if (c != _fx_cp) { return 0; }" => "return 0;" -> "(1)"
# mutant: ir_mode_differs src/backend/x86/float.cyr _fx_at "if (c != _fx_cp) { return 0; }" => "if (c != _fx_cp || _ir_enabled != 0) { return 0; }" -> "(2)"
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

if [ "$fails" = 0 ]; then echo "PASS: float_temporaries_in_xmm — float temporaries stay in xmm registers, with the same bits and the same build under CYRIUS_IR=1"; exit 0; fi
echo "FAIL: float_temporaries_in_xmm — $fails check(s) failed"
exit 1
