#!/bin/sh
# tests/gates/codegen/coroutine_vector_operands.sh — 6.8.4
#
# A VECTOR VERB IN AN `async fn` THAT SUSPENDS READS ITS OPERANDS FROM THE COROUTINE'S HEAP FRAME.
#
# WHY. Such a fn keeps its locals in a heap object; its stack frame dies at every suspend and holds only the object's
# address. The emitters that load and store a local know that. The vector emitters did not, and read the stack:
#   - every pointer+count verb (f64v_* f32v_* iv_* f64v256_* f32v8_*) loads its pointers through one fn,
#     _EMIT_LOAD_RDX_FROM_LOCAL. It loaded what the dead stack held, and the program crashed.
#   - an operation on three vector locals (`f64v_add(&r, &a, &b, 2)`) is one packed instruction with no pointer
#     (EMIT_VEC_DIRECT, EMIT_VEC_DIRECT2). It added two dead slots into a third: `r` kept its old value, silently.
#   - a vector local passed to a fn goes in xmm registers (ELOAD_F64V2_TO_XMM, ELOAD_F64V4_TO_XMM). The callee was
#     handed what the dead stack held, silently. (Windows passes it by address, which was right.)
# aarch64 and riscv64 have a coroutine frame since 6.8.4, and each has the same readers in emitters of its own.
#
# ROWS
#   F  the four programs of the report, verbatim, and what they print (`F v1` on Windows too)
#   L  one row a verb family that has an emitter of its own, and the vector-local forms. Each body stands in a
#      coroutine and in a plain fn; both write the same bytes, the coroutine's before a suspend, after it, and on
#      global arrays. The stack is filled with a bad address before each force, so a stale slot never looks right.
#      The control must have written something (a row that writes nothing is red).
#   R  what a coroutine still refuses by name on every target but Windows: a call's vector result, and a vector
#      passed to a fn short enough to be replayed at its call. Four shapes, at 16 and at 32 bytes: the result of a
#      replayed fn, of a fn that stays a call and of a replayed one nothing takes, and the argument. One emitter alone
#      refuses the second (the store) and the third (the load). `both2` takes two vectors and gives one. The refusal is
#      the one error of the program, at the call in it: it stood in lib/simd.cyr, and a second time at the call.
#      Windows compiles all nine and they exit 42 there.
# LEGS  x86_64; CYRIUS_RELEASE=1; CYRIUS_DCE=1 (the compactor walks every instruction by its length); PE (wine); aarch64 and
#       riscv64 (qemu). R is a compile, so it is asked for macOS (both processors) and agnos too.
# The kernels' own values are the crossos files' (simd_flat_verbs_exact_n.tcyr and its neighbours): `async` needs
# CYRIUS_ASYNC=1, which a .tcyr cannot set, so these rows are here. cx refuses such an async fn.
#
# Exit 77 = a leg or a row could not run, named: no wine, no qemu, or a processor without AVX2 / FMA.
#
# mutant: pointer_from_stack src/backend/x86/float.cyr _EMIT_LOAD_RDX_FROM_LOCAL "if (_ECORO_SLOT(S, idx) == 1) {" => "if (0 == 1) {" -> "L x86_64 f64v_add sub mul div"
# mutant: direct_from_stack src/backend/x86/float.cyr EMIT_VEC_DIRECT "if (_ECORO_SLOT(S, dst_li) == 1) {" => "if (0 == 1) {" -> "L x86_64 local f64v2"
# mutant: direct2_from_stack src/backend/x86/float.cyr EMIT_VEC_DIRECT2 "if (_ECORO_SLOT(S, dst_li) == 1) {" => "if (0 == 1) {" -> "L x86_64 local f64v4"
# mutant: direct_high_half src/backend/x86/float.cyr _ECORO_VEC_DIRECT "if (by == 32) { _ECORO_XMM(S, 0x11, 1, dst_li, 16); }" => "" -> "L x86_64 local f32v8"
# mutant: argument_from_stack src/backend/x86/emit.cyr ELOAD_F64V2_TO_XMM "if (_ECORO_SLOT(S, named_idx) == 1) {" => "if (0 == 1) {" -> "L x86_64 passed f64v2"
# mutant: argument4_from_stack src/backend/x86/emit.cyr ELOAD_F64V4_TO_XMM "if (_ECORO_SLOT(S, named_idx) == 1) {" => "if (0 == 1) {" -> "L x86_64 passed f64v4"
# mutant: argument4_high_half src/backend/x86/emit.cyr ELOAD_F64V4_TO_XMM "simd_ord + 1, named_idx, 16);" => "simd_ord + 1, named_idx, 0);" -> "L x86_64 passed f64v4"
# mutant: vector_at_named_slot src/backend/x86/emit.cyr _ECORO_XMM "_ECORO_AGG_OFF(S, li)" => "_ECORO_OFF(S, li)" -> "L x86_64 local f64v2"
# mutant: store2_unrefused src/backend/x86/emit.cyr EFLSTORE_F64V2_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R x86_64 far2"
# mutant: store4_unrefused src/backend/x86/emit.cyr EFLSTORE_F64V4_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R x86_64 far4"
# mutant: load2_unrefused src/backend/x86/emit.cyr EFLLOAD_F64V2_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R x86_64 lost2"
# mutant: load4_unrefused src/backend/x86/emit.cyr EFLLOAD_F64V4_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R x86_64 lost4"
# mutant: refused_in_callee src/backend/common/runtime.cyr _ECORO_REFUSE "en = _inl_cen; STI(S, _inl_cti);" => "" -> "R x86_64 lost2"
# mutant: refused_each_time src/backend/common/runtime.cyr _ECORO_REFUSE "if (_err_n == en) { ERR_MSG(S, what, wlen); }" => "ERR_MSG(S, what, wlen);" -> "R x86_64 both2"
# mutant: a64_verb_from_stack src/backend/aarch64/emit.cyr EFLLOAD "if (_ECORO_SLOT(S, idx) == 1) {" => "if (0 == 1) {" -> "F aarch64 v1"
# mutant: a64_direct_from_stack src/backend/aarch64/emit.cyr _vq_li "if (_ECORO_SLOT(S, li) == 0) {" => "if (0 == 0) {" -> "L aarch64 local f64v2"
# mutant: a64_direct_high_half src/backend/aarch64/emit.cyr _vq_li "    if (n == 2) { EW(S, 0x3D800520 | (ld << 22) | (x + 1)); }" => "" -> "L aarch64 local f64v4"
# mutant: a64_vector_at_named_slot src/backend/aarch64/emit.cyr _vq_li "_ECORO_AGG_OFF(S, li)" => "_ECORO_OFF(S, li)" -> "L aarch64 local f64v2"
# mutant: a64_argument_from_stack src/backend/aarch64/emit.cyr ELOAD_F64V2_TO_XMM "if (_ECORO_SLOT(S, named_idx) == 1) {" => "if (0 == 1) {" -> "L aarch64 passed f64v2"
# mutant: a64_argument4_from_stack src/backend/aarch64/emit.cyr ELOAD_F64V4_TO_XMM "if (_ECORO_SLOT(S, named_idx) == 1) {" => "if (0 == 1) {" -> "L aarch64 passed f64v4"
# mutant: a64_store2_unrefused src/backend/aarch64/emit.cyr EFLSTORE_F64V2_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R aarch64 far2"
# mutant: a64_store4_unrefused src/backend/aarch64/emit.cyr EFLSTORE_F64V4_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R aarch64 far4"
# mutant: a64_load2_unrefused src/backend/aarch64/emit.cyr EFLLOAD_F64V2_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R aarch64 lost2"
# mutant: a64_load4_unrefused src/backend/aarch64/emit.cyr EFLLOAD_F64V4_PAIR "    _ECORO_NO_VEC(S);\n" => "" -> "R aarch64 lost4"
# mutant: rv64_pointers_from_stack src/backend/riscv64/vector.cyr _rv_vopen "var b = _rv_sbase(S, vbase + i);" => "var b = 8; _rv_so = _rv_slot(vbase + i);" -> "F riscv64 v1"
# mutant: rv64_factor_from_stack src/backend/riscv64/vector.cyr _rv_vfactor "var b = _rv_sbase(S, vbase + 2);" => "var b = 8; _rv_so = _rv_slot(vbase + 2);" -> "F riscv64 v2"
# mutant: rv64_count_from_stack src/backend/riscv64/vector.cyr EMIT_IVEC_SHIFT "var b = _rv_sbase(S, vbase + 2);" => "var b = 8; _rv_so = _rv_slot(vbase + 2);" -> "L riscv64 iv_shr shl"
# mutant: rv64_direct_from_stack src/backend/riscv64/vector.cyr _rv_vbase "var b = _rv_abase(S, li);" => "var b = 8; _rv_so = _rv_slot(li);" -> "L riscv64 local f64v2"
# mutant: rv64_argument_from_stack src/backend/riscv64/vector.cyr _rv_vget "var b = _rv_abase(S, idx);" => "var b = 8; _rv_so = _rv_slot(idx);" -> "L riscv64 passed f64v2"
# mutant: rv64_vector_at_named_slot src/backend/riscv64/emit.cyr _rv_abase "if (b == 6) { _rv_so = _ECORO_AGG_OFF(S, idx); }" => "" -> "L riscv64 local f64v2"
# mutant: rv64_load_unrefused src/backend/riscv64/vector.cyr _rv_vlocal "    _ECORO_NO_VEC(S);\n" => "" -> "R riscv64 lost2"
# mutant: rv64_store2_unrefused src/backend/riscv64/vector.cyr EFLSTORE_F64V2_PAIR "_ECORO_NO_VEC(S); " => "" -> "R riscv64 far2"
# mutant: rv64_store4_unrefused src/backend/riscv64/vector.cyr EFLSTORE_F64V4_PAIR "_ECORO_NO_VEC(S); " => "" -> "R riscv64 far4"
set -u
G=coroutine_vector_operands
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G — no compiler at $CC"; exit 1; }
cd "$ROOT" || { echo "FAIL: $G — cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-unset})"; exit 1; }
WP="$T/wp"   # a private wine prefix: its wineserver is stopped and its server dir removed on exit
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true
SKIPS=""

# ── the four programs of the report ──────────────────────────────────────────────────────
INC='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"'
cat > "$T/v1.cyr" <<EOF
$INC
include "lib/syscalls.cyr"
include "lib/async.cyr"
fn nopark(): i64 { return 0; }
async fn steps(d, a, b): i64 {
    var x = 7;
    f64v_add(d, a, b, 3);
    var s = await nopark();
    f64v_mul(d, d, b, 3);
    return x + 1;
}
var A: f64[3]; var B: f64[3]; var D: f64[3];
fn main(): i64 {
    alloc_init();
    store64(&A, f64_from(1)); store64(&A + 8, f64_from(2)); store64(&A + 16, f64_from(3));
    store64(&B, f64_from(2)); store64(&B + 8, f64_from(3)); store64(&B + 16, f64_from(4));
    var C = steps(&D, &A, &B); future_force(C); var r = future_force(C);
    if (r != 8) { return 1; }
    if (f64_to(load64(&D)) != 6) { return 2; }
    if (f64_to(load64(&D + 8)) != 15) { return 3; }
    if (f64_to(load64(&D + 16)) != 28) { return 4; }
    return 42;
}
var e = main();
syscall(60, e);
EOF
HEAD2="$INC"'
include "lib/str.cyr"
include "lib/syscalls.cyr"
include "lib/simd.cyr"
include "lib/async.cyr"
fn np(): i64 { return 0; }
async fn five(): i64 { return 5; }
fn show(v): i64 { fmt_int(v); print("\n", 1); return 0; }
fn drive(C): i64 { var k = 0; while (future_pending(C) != 0 && k < 1000) { future_force(C); k = k + 1; } return future_force(C); }
'
cat > "$T/t4.cyr" <<EOF
$HEAD2
var DA: f64[5]; var DB: f64[5]; var DD: f64[5];
fn init(): i64 { var i = 0; while (i < 5) { store64(&DA + i * 8, f64_from(i + 1)); store64(&DB + i * 8, f64_from(i + 2)); i = i + 1; } return 0; }
async fn f1(d, a, b): i64 { var s = await five(); var r = f64v_dot(a, b, 5); show(f64_to(r)); return s; }
async fn f2(d, a, b): i64 { var s = await five(); f64v_scale(d, a, f64_from(3), 5); show(f64_to(load64(d + 32))); return s; }
fn go(): i64 { init(); show(drive(f1(&DD, &DA, &DB))); show(drive(f2(&DD, &DA, &DB))); return 0; }

fn main(): i64 { alloc_init(); return go(); }
var e = main();
syscall(60, e);
EOF
cat > "$T/v2.cyr" <<EOF
$HEAD2
var DA: f64[5]; var DB: f64[5]; var DD: f64[5];
async fn f1(d, a, b): i64 { var s = await five(); f64v_scale(d, a, f64_from(3), 5); return s; }
fn go(): i64 { store64(&DA + 32, f64_from(5)); show(drive(f1(&DD, &DA, &DB))); show(f64_to(load64(&DD + 32))); return 0; }


fn main(): i64 { alloc_init(); return go(); }
var e = main();
syscall(60, e);
EOF
cat > "$T/v3.cyr" <<EOF
$HEAD2
var IA: i64[5]; var IB: i64[5]; var ID: i64[5];
async fn f1(d, a, b): i64 { var s = await five(); iv_add(d, a, b, 5, 8); return s; }
fn go(): i64 { store64(&IA + 32, 5); store64(&IB + 32, 6); show(drive(f1(&ID, &IA, &IB))); show(load64(&ID + 32)); return 0; }


fn main(): i64 { alloc_init(); return go(); }
var e = main();
syscall(60, e);
EOF

# ── the programs of R ────────────────────────────────────────────────────────────────────
NOVEC='a vector from a call, or one passed to a fn compiled in place, in an `async fn` is not supported yet'
RPROGS='made2 far2 lost2 short2 both2 made4 far4 lost4 short4'
# rprog <name>: stdin, between the head and a main that forces f(2) twice
rprog() {
    { printf '%s\n' "$HEAD2"; cat; cat <<'EOF'; } > "$T/$1.cyr"
fn main(): i64 { alloc_init(); var C = f(2); future_force(C); return future_force(C); }
var e = main();
syscall(60, e);
EOF
}
SUM2='return f64_to(f64_add(load64(&v), load64(&v + 8)));'
SUM4='return f64_to(f64_add(f64_add(load64(&v), load64(&v + 8)), f64_add(load64(&v + 16), load64(&v + 24))));'
# Long enough to stay a call.
LONG='var i = 0; var t = 0; while (i < 40) { if (i % 3 == 0) { t = t + i; } else { t = t - 1; } i = i + 1; }'
rprog made2 <<EOF
async fn f(a): i64 { var z = await np(); var v: f64v2 = f64v2_make(f64_from(40), f64_from(a)); $SUM2 }
EOF
rprog far2 <<EOF
fn far(a): f64v2 { var v: f64v2; $LONG store64(&v, f64_from(40)); store64(&v + 8, f64_from(a + t * 0)); return v; }
async fn f(a): i64 { var z = await np(); var v: f64v2 = far(a); $SUM2 }
EOF
rprog lost2 <<EOF
async fn f(a): i64 { var z = await np(); f64v2_make(f64_from(40), f64_from(a)); return a + 40; }
EOF
rprog short2 <<EOF
fn lane1(v: f64v2): i64 { return load64(&v + 8); }
async fn f(a): i64 { var v: f64v2; store64(&v, f64_from(7)); store64(&v + 8, f64_from(a + 40)); var z = await np(); return f64_to(lane1(v)); }
EOF
rprog both2 <<EOF
async fn f(a): i64 {
    var x: f64v2; store64(&x, f64_from(30)); store64(&x + 8, f64_from(a)); var y: f64v2; store64(&y, f64_from(5)); store64(&y + 8, f64_from(5));
    var z = await np(); var v: f64v2 = f64v2_add(x, y); $SUM2
}
EOF
rprog made4 <<EOF
async fn f(a): i64 { var z = await np(); var v: f64v4 = f64v4_make(f64_from(10), f64_from(20), f64_from(10), f64_from(a)); $SUM4 }
EOF
rprog far4 <<EOF
fn far(a): f64v4 {
    var v: f64v4; $LONG
    store64(&v, f64_from(10)); store64(&v + 8, f64_from(20)); store64(&v + 16, f64_from(10)); store64(&v + 24, f64_from(a + t * 0));
    return v;
}
async fn f(a): i64 { var z = await np(); var v: f64v4 = far(a); $SUM4 }
EOF
rprog lost4 <<EOF
async fn f(a): i64 { var z = await np(); f64v4_make(f64_from(40), f64_from(a), f64_from(a), f64_from(a)); return a + 40; }
EOF
rprog short4 <<EOF
fn lane3(v: f64v4): i64 { return load64(&v + 24); }
async fn f(a): i64 {
    var v: f64v4; store64(&v, f64_from(7)); store64(&v + 8, f64_from(8)); store64(&v + 16, f64_from(9)); store64(&v + 24, f64_from(a + 40));
    var z = await np(); return f64_to(lane3(v));
}
EOF

# ── the rows of L: `name | data | n | k | body` ──────────────────────────────────────────
# data: F f64, S f32, I bytes; `2` after it = needs AVX2, `3` = AVX2 and FMA. A body is a statement list on
# %D %A %B %C, laid down three times: on the parameters d a b c, a suspend, on them again 256 bytes on, and on the global arrays.
# A body that starts with `!` is taken as it is, `@` the suspend. A line that starts with a blank goes on the row above.
cat > "$T/rows" <<'EOF'
f64v_add sub mul div|F|5|0|f64v_add(%D, %A, %B, n); f64v_sub(%D + 48, %A, %B, n); f64v_mul(%D + 96, %A, %B, n); f64v_div(%D + 144, %A, %B, n);
f64v_fmadd|F|5|0|f64v_fmadd(%D, %A, %B, %C, n);
f64v_dot|F|5|0|store64(%D, f64v_dot(%A, %B, n));
f64v_sqrt abs|F|5|0|f64v_sqrt(%D, %A, n); f64v_abs(%D + 48, %C, n);
f64v_scale|F|5|3|f64v_scale(%D, %A, f64_from(k), n);
f64v_axpy|F|5|3|f64v_axpy(%D, %A, f64_from(k), n);
f32v_add sub mul|S|7|0|f32v_add(%D, %A, %B, n); f32v_sub(%D + 32, %A, %B, n); f32v_mul(%D + 64, %A, %B, n);
f32v_fmadd|S|7|0|f32v_fmadd(%D, %A, %B, %C, n);
f32v_dot|S|7|0|store32(%D, f32v_dot(%A, %B, n));
iv_add sub mul and or xor|I|19|0|iv_add(%D, %A, %B, n, 1); iv_sub(%D + 32, %A, %B, 11, 2); iv_mul(%D + 64, %A, %B, 7, 4);
  iv_mul(%D + 96, %A, %B, 5, 8); iv_and(%D + 144, %A, %B, n, 1); iv_or(%D + 176, %A, %B, n, 1); iv_xor(%D + 208, %A, %B, n, 1);
iv_shr shl|I|19|3|iv_shr(%D, %A, k, n, 1); iv_shl(%D + 32, %A, 5, n, 1); iv_shl(%D + 64, %A, k, 11, 2); iv_shr(%D + 96, %A, k, 7, 4); iv_shl(%D + 128, %A, k, 5, 8);
iv_tbl8|I|19|0|iv_tbl8(%D, %A, %B, n);
iv_dp8|I|19|0|store64(%D, iv_dp8(%A, %B, n));
f64v256_add sub mul div|F2|7|0|f64v256_add(%D, %A, %B, n); f64v256_sub(%D + 64, %A, %B, n); f64v256_mul(%D + 128, %A, %B, n); f64v256_div(%D + 192, %A, %B, n);
f64v256_fmadd|F2|7|0|f64v256_fmadd(%D, %A, %B, %C, n);
f64v256_dot|F2|7|0|store64(%D, f64v256_dot(%A, %B, n));
f64v256_scale|F2|7|3|f64v256_scale(%D, %A, f64_from(k), n);
f64v256_abs sqrt|F2|7|0|f64v256_abs(%D, %C, n); f64v256_sqrt(%D + 64, %A, n);
f32v8_add sub mul|S2|11|0|f32v8_add(%D, %A, %B, n); f32v8_sub(%D + 48, %A, %B, n); f32v8_mul(%D + 96, %A, %B, n);
f32v8_fma|S3|11|0|f32v8_fma(%D, %A, %B, %C, n);
f32v8_dot|S2|11|0|store32(%D, f32v8_dot(%A, %B, n));
in a replayed helper|F|5|0|addv(%D, %A, %B, n);
a verb as an argument|F|5|0|f64v_scale(%D, %A, f64v_dot(%A, %B, n), n);
a count that is awaited|F|5|3|!f64v_scale(d, a, f64_from(k), await five()); @ f64v_add(d + 64, a, b, await five());
a suspend in a loop|F|5|3|!var i = 0; while (i < 3) { f64v_axpy(d, a, f64_from(k), n); @ f64v_add(d + 64, d, b, n); i = i + 1; }
local arrays|F|5|0|!var la: f64[8]; var ld: f64[8]; put(&la, a, 64); put(&ld, c, 64); f64v_mul(&ld, &la, b, n); put(d, &ld, 64);
  @ f64v_sub(&ld, &ld, &la, n); put(d + 64, &ld, 64); put(d + 128, &la, 64);
local f64v2|F|2|0|!var x: f64v2; var g1 = 11; var y: f64v2; var g2 = 22; var z: f64v2; var g3 = 33; put(&x, a, 16); put(&y, b, 16); put(&z, c, 16);
  f64v_sub(&z, &x, &y, 2); put(d, &z, 16); @ f64v_div(&z, &y, &x, 2); put(d + 16, &z, 16); f64v_add(&x, &x, &y, 2);
  f64v_mul(&y, &x, &y, 2); put(d + 32, &x, 16); put(d + 48, &y, 16); r = g1 + g2 * 100 + g3 * 10000;
local f32v4|S|4|0|!var x: f32v4; var g1 = 11; var y: f32v4; var g2 = 22; var z: f32v4; var g3 = 33; put(&x, a, 16); put(&y, b, 16); put(&z, c, 16);
  f32v_sub(&z, &x, &y, 4); put(d, &z, 16); @ f32v_mul(&z, &y, &x, 4); put(d + 16, &z, 16); f32v_add(&x, &x, &y, 4);
  put(d + 32, &x, 16); put(d + 48, &y, 16); r = g1 + g2 * 100 + g3 * 10000;
local f64v4|F|4|0|!var x: f64v4; var g1 = 11; var y: f64v4; var g2 = 22; var z: f64v4; var g3 = 33; put(&x, a, 32); put(&y, b, 32); put(&z, c, 32);
  f64v_sub(&z, &x, &y, 4); put(d, &z, 32); @ f64v_div(&z, &y, &x, 4); put(d + 32, &z, 32); f64v_add(&x, &x, &y, 4);
  f64v_mul(&y, &x, &y, 4); put(d + 64, &x, 32); put(d + 96, &y, 32); r = g1 + g2 * 100 + g3 * 10000;
local f32v8|S|8|0|!var x: f32v8; var g1 = 11; var y: f32v8; var g2 = 22; var z: f32v8; var g3 = 33; put(&x, a, 32); put(&y, b, 32); put(&z, c, 32);
  f32v_sub(&z, &x, &y, 8); put(d, &z, 32); @ f32v_mul(&z, &y, &x, 8); put(d + 32, &z, 32); f32v_add(&x, &x, &y, 8);
  put(d + 64, &x, 32); put(d + 96, &y, 32); r = g1 + g2 * 100 + g3 * 10000;
passed f64v2|F|2|0|!var x: f64v2; var g1 = 11; var y: f64v2; put(&x, a, 16); put(&y, b, 16); r = take2(3, x, 4, y); put(d, &GD, 32);
  @ r = r * 100 + take2(5, y, 6, x); put(d + 32, &GD, 32); r = r * 100 + g1;
passed f64v4|F|4|0|!var x: f64v4; var g1 = 11; var y: f64v4; put(&x, a, 32); put(&y, b, 32); r = take4(3, x, 4, y); put(d, &GD, 64);
  @ r = r * 100 + take4(5, y, 6, x); put(d + 64, &GD, 64); r = r * 100 + g1;
EOF
{
    cat <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/syscalls.cyr"
include "lib/simd.cyr"
include "lib/async.cyr"
var GA[64]; var GB[64]; var GC[64]; var GD[64]; var KEEP[128];
var PA = 0; var PB = 0; var PC = 0; var PD = 0;
var g_red = 0;
fn np(): i64 { return 0; }
async fn five(): i64 { return 5; }
# The 32-byte verbs run on every aarch64 and riscv64 processor; on x86_64 they ask for AVX2, and the fused one for FMA.
#ifdef CYRIUS_ARCH_X86
fn wide(): i64 { return simd_has_avx2(); }
fn fused(): i64 { return simd_has_fma(); }
#else
fn wide(): i64 { return 1; }
fn fused(): i64 { return 1; }
#endif
fn say(a, b): i64 { syscall(SYS_WRITE, 1, a, strlen(a)); syscall(SYS_WRITE, 1, b, strlen(b)); syscall(SYS_WRITE, 1, "\n", 1); return 0; }
fn put(d, s, by): i64 { var i = 0; while (i < by) { store64(d + i, load64(s + i)); i = i + 8; } return 0; }
fn wipe(p, by): i64 { var i = 0; while (i < by) { store64(p + i, 0); i = i + 8; } return 0; }
#inline
fn addv(d, a, b, n): i64 { f64v_add(d, a, b, n); return 0; }
# Long enough to stay calls: a fn with a vector parameter that is short is replayed at its call, and such a replay in a
# coroutine is refused by name everywhere but on Windows (NOVEC, above).
fn take2(k, v: f64v2, j, w: f64v2): i64 {
    var i = 0; var t = 0;
    while (i < 2) { store64(&GD + i * 8, load64(&v + i * 8)); store64(&GD + 16 + i * 8, load64(&w + i * 8)); i = i + 1; }
    while (i < 40) { if (i % 3 == 0) { t = t + i; } else { t = t - 1; } i = i + 1; }
    return k * 10 + j + t * 0;
}
fn take4(k, v: f64v4, j, w: f64v4): i64 {
    var i = 0; var t = 0;
    while (i < 4) { store64(&GD + i * 8, load64(&v + i * 8)); store64(&GD + 32 + i * 8, load64(&w + i * 8)); i = i + 1; }
    while (i < 40) { if (i % 3 == 0) { t = t + i; } else { t = t - 1; } i = i + 1; }
    return k * 10 + j + t * 0;
}
# The stack below the next call is filled with an address no program has.
fn trash(n): i64 {
    var pad[1024]; var i = 0;
    while (i < 1024) { store64(&pad + i, 0x7EADBEEF1230); i = i + 8; }
    if (n > 0) { trash(n - 1); }
    return load64(&pad + 8);
}
fn drive(C): i64 {
    trash(6);
    var r = future_force(C);
    while (future_pending(C) == 1) { trash(6); r = future_force(C); }
    return r;
}
fn fill(kind): i64 {
    var i = 0;
    while (i < 32) {
        if (kind == 1) {
            store64(&GA + i * 8, f64_from(i + 2)); store64(&GB + i * 8, f64_from(3 * i + 1)); store64(&GC + i * 8, f64_from(0 - 100 - i));
        }
        if (kind == 2) {
            store32(&GA + i * 4, f32_from(f64_from(i + 2))); store32(&GB + i * 4, f32_from(f64_from(3 * i + 1))); store32(&GC + i * 4, f32_from(f64_from(0 - 100 - i)));
        }
        if (kind == 3) {
            store8(&GA + i, (i * 37 + 11) & 255); store8(&GB + i, (i * 91 + 5) & 255); store8(&GC + i, (i * 29 + 200) & 255);
            store8(&GA + 32 + i, (i * 53 + 17) & 255); store8(&GB + 32 + i, (i * 71 + 3) & 255);
        }
        i = i + 1;
    }
    put(PA, &GA, 512); put(PB, &GB, 512); put(PC, &GC, 512);
    wipe(&GD, 512); wipe(PD, 512);
    return 0;
}
# KEEP holds what the coroutine wrote; the plain fn has run since.
fn judge(name, x, y): i64 {
    var bad = 0; var some = 0; var i = 0;
    while (i < 512) {
        if (load64(PD + i) != load64(&KEEP + i)) { bad = bad + 1; }
        if (load64(&GD + i) != load64(&KEEP + 512 + i)) { bad = bad + 1; }
        if (load64(PD + i) != 0) { some = 1; }
        i = i + 8;
    }
    if (x != y) { bad = bad + 1; }
    if (some == 0) { bad = bad + 1; }
    if (bad == 0) { say("= ", name); return 0; }
    say("- ", name);
    g_red = g_red + 1;
    return 0;
}
EOF
    awk -F'|' '
    function put(site, d, a, b, c) { gsub(/%D/, d, site); gsub(/%A/, a, site); gsub(/%B/, b, site); gsub(/%C/, c, site); return site }
    function row(   s, k, need, x, kind) {
        if (name == "") return
        nr++
        if (substr(body, 1, 1) == "!") s = substr(body, 2)
        else s = put(body, "d", "a", "b", "c") " @ " put(body, "d + 256", "a", "b", "c") " " put(body, "\\&GD", "\\&GA", "\\&GB", "\\&GC")
        for (k = 0; k < 2; k++) {
            x = s
            gsub(/@/, k == 0 ? "zz = await np();" : "", x)
            printf "%sfn %s%d(d, a, b, c, n, k): i64 { var r = 0; var zz = 0; %s return r; }\n", (k == 0 ? "async " : ""), (k == 0 ? "co" : "pl"), nr, x
        }
        need = substr(data, 2)
        kind = index("FSI", substr(data, 1, 1))
        t = sprintf("fill(%d); say(\"+ \", \"%s\"); x = drive(co%d(PD, PA, PB, PC, %d, %d)); put(&KEEP, PD, 512); put(&KEEP + 512, &GD, 512); fill(%d); y = pl%d(PD, PA, PB, PC, %d, %d); judge(\"%s\", x, y);", kind, name, nr, n, kk, kind, nr, n, kk, name)
        if (need == "2") t = "if (wide() == 1) { " t " } else { say(\"? \", \"" name "\"); }"
        if (need == "3") t = "if (wide() == 1 && fused() == 1) { " t " } else { say(\"? \", \"" name "\"); }"
        calls = calls "    " t "\n"
        name = ""
    }
    /^ / { sub(/^ +/, ""); body = body " " $0; next }
    { row(); name = $1; data = $2; n = $3; kk = $4; body = $5 }
    END { row(); printf "fn main(): i64 {\n    alloc_init();\n    PA = alloc(512); PB = alloc(512); PC = alloc(512); PD = alloc(512);\n    var x = 0; var y = 0;\n%s    say(\". \", \"end\");\n    return g_red;\n}\nvar e = main();\nsyscall(60, e);\n", calls }
    ' "$T/rows"
} > "$T/rowsprog.cyr"
NROW=$(grep -c '^[^ ]' "$T/rows")

# ── the legs ─────────────────────────────────────────────────────────────────────────────
# compile <src> <out> [ENV=V]: rc 0 and a program, else the first error in $WHY. $XC compiles it.
XC=$CC
compile() {
    crc=0
    env CYRIUS_ASYNC=1 ${3:+"$3"} "$XC" < "$T/$1.cyr" > "$T/$2" 2> "$T/$2.err" || crc=$?
    if [ "$crc" -ne 0 ] || [ ! -s "$T/$2" ]; then WHY="does not compile (rc $crc): $(grep -m1 '^error' "$T/$2.err" || true)"; return 1; fi
    chmod +x "$T/$2"
}
# refused <leg> <name> [ENV=V]: the compile fails, with one error, the refusal, at a line of the program
refused() {
    xrc=0
    env CYRIUS_ASYNC=1 ${3:+"$3"} "$XC" < "$T/$2.cyr" > "$T/$2.bin" 2> "$T/$2.err" || xrc=$?
    said=$(grep '^error' "$T/$2.err" || true)
    case "$said" in
        *"
"*) one=0 ;;
        "error:<source>:"*"$NOVEC"*) one=1 ;;
        *) one=0 ;;
    esac
    if [ "$xrc" -ne 0 ] && [ "$one" -eq 1 ]; then ok "R $1 $2: refused by name"
    else bad "R $1 $2: compile rc $xrc, said '$(printf '%s' "$said" | cut -c1-110 | tr '\n' ' ')' (want one error, at a line of the program: '$NOVEC')"; fi
}
ROW=F
# filed <leg> <name> <want exit> <want stdout, blanks for newlines> <runner> [ENV=V]. A FAIL line shows the start of what
# the program printed: wine writes a whole crash dump there.
filed() {
    if ! compile "$2" "$2.bin" "${6:-}"; then bad "$ROW $1 $2: $WHY"; return; fi
    frc=0; out=$( (timeout 60 $5 "$T/$2.bin") 2>/dev/null) || frc=$?
    out=$(printf '%s' "$out" | tr -d '\r' | tr '\n' ' ')
    if [ "$frc" -eq "$3" ] && [ "$out" = "$4" ]; then ok "$ROW $1 $2: exit $frc${out:+, printed $out}"
    else bad "$ROW $1 $2: exit $frc, printed '$(printf '%.120s' "$out")' (want exit $3, '$4')"; fi
}
# rows <leg> <runner> [ENV=V]: one line a row; the row the program died in is the last one it named
rows() {
    if ! compile rowsprog "rows.bin" "${3:-}"; then bad "L $1: $WHY"; return; fi
    rrc=0; { (timeout 120 $2 "$T/rows.bin") > "$T/rows.raw"; } 2>/dev/null || rrc=$?
    tr -d '\r' < "$T/rows.raw" | grep '^[-+=?.] ' > "$T/rows.out" || true
    seen=0
    while read -r mark name; do
        case "$mark" in
            =) ok "L $1 $name"; seen=$((seen + 1)) ;;
            -) bad "L $1 $name: the coroutine and the plain fn differ"; seen=$((seen + 1)) ;;
            \?) SKIPS="$SKIPS [L $1 $name: no AVX2 or no FMA on this processor]"; seen=$((seen + 1)) ;;
        esac
    done < "$T/rows.out"
    last=$(tail -1 "$T/rows.out")
    case "$last" in
        ". end") [ "$seen" -eq "$NROW" ] || bad "L $1: $seen rows ran, the list has $NROW" ;;
        "+ "*) bad "L $1 ${last#+ }: the program died in this row (exit $rrc); the rows after it did not run" ;;
        *) bad "L $1: the program stopped after '$last' (exit $rrc)" ;;
    esac
}
[ "$NROW" -ge 32 ] || bad "the list holds $NROW rows (floor 32)"
echo "F — the reported programs:"
filed x86_64 v1 42 '' ''
filed x86_64 t4 0 '70 5 15 5' ''
filed x86_64 v2 0 '5 15' ''
filed x86_64 v3 0 '5 11' ''
echo "R — what is still refused:"
for p in $RPROGS; do
    refused x86_64 "$p"
    refused macOS "$p" CYRIUS_TARGET_MACHO=1
    refused agnos "$p" CYRIUS_TARGET_AGNOS=1
done
echo "L — a coroutine against a plain fn:"
rows x86_64 ''
rows CYRIUS_RELEASE=1 '' CYRIUS_RELEASE=1
rows CYRIUS_DCE=1 '' CYRIUS_DCE=1
if command -v wine > /dev/null 2>&1; then
    mkdir -p "$T/whome"
    printf '#!/bin/sh\ncp "$1" "$1.exe" || exit 1\ncd "%s" && WINEPREFIX="%s" HOME="%s" XDG_CACHE_HOME="%s/.cache" WINEDEBUG=-all WINEDLLOVERRIDES="winemenubuilder.exe=d;mscoree=d;mshtml=d" exec wine "$1.exe"\n' \
        "$T" "$WP" "$T/whome" "$T/whome" > "$T/winrun"; chmod +x "$T/winrun"
    filed PE v1 42 '' "$T/winrun" CYRIUS_TARGET_WIN=1
    ROW=R
    for p in $RPROGS; do filed PE "$p" 42 '' "$T/winrun" CYRIUS_TARGET_WIN=1; done
    rows PE "$T/winrun" CYRIUS_TARGET_WIN=1
else SKIPS="$SKIPS [the PE leg: wine is not installed]"; fi
# word_leg <arch> <driver's source> <its macOS form's ENV=V, or ''>: the same rows for a backend whose code is words
word_leg() {
    if ! "$CC" < "$ROOT/$2" > "$T/cc_$1" 2> "$T/cc_$1.err" || [ ! -s "$T/cc_$1" ]; then bad "the $1 leg: $2 does not build"; return; fi
    chmod +x "$T/cc_$1"
    XC="$T/cc_$1"
    for p in $RPROGS; do
        refused "$1" "$p"
        [ -z "$3" ] || refused "$1 macOS" "$p" "$3"
    done
    if command -v "qemu-$1" > /dev/null 2>&1; then
        ROW=F
        filed "$1" v1 42 '' "qemu-$1"
        filed "$1" t4 0 '70 5 15 5' "qemu-$1"
        filed "$1" v2 0 '5 15' "qemu-$1"
        filed "$1" v3 0 '5 11' "qemu-$1"
        rows "$1" "qemu-$1"
    else SKIPS="$SKIPS [the $1 rows F and L: qemu-$1 is not installed]"; fi
    XC=$CC
}
word_leg aarch64 src/main_aarch64.cyr CYRIUS_MACHO_ARM=1
word_leg riscv64 src/main_riscv64.cyr ''

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$SKIPS" ]; then echo "SKIP: $G — not run:$SKIPS; the $GATE_ROWS rows that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a vector verb in a coroutine reads its operands from the heap frame ($NROW shapes on x86_64, CYRIUS_RELEASE=1, CYRIUS_DCE=1, PE, aarch64 and riscv64)"
exit 0
