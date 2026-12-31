#!/bin/sh
# operands_without_the_stack.sh — 6.8.7, x86_64: an operator's operands do not go round the stack, nor a call's last
# arguments, nor a load's or (6.8.8) a store's address through a sum of its own.
#
# WHY. The parser gives every operator one shape: the left side, a push, the right side, a pop. On x86_64 that was 121,616
# pushes in the compiler itself, 10,829 of them round a single load. The emitters read back what was just written
# (src/backend/x86/opnd.cyr): a right side made in rax alone is made in rcx, and its last load is the operator's own operand;
# an argument is made in the register it is passed in.
#
# ROWS. Built by $CYCC, read by objdump (GNU or LLVM; named and red without one). What is held is what is gone, not which
# instruction stands in its place.
#   P <fn>       a fn of one expression has no push and no pop: each operator with a slot on its right; a right side that is
#                a sum, a product, a global, a constant past 32 bits, an address, a load of each kind; a store; a subscript; a right
#                side with an operator whose own right side is a register's (6.8.8).
#   M <fn>       an operator whose right side is a slot reads it itself: no `mov` of that slot.
#   A <fn>       a load through a sum does not make the sum: `p + 16`, `p + i * 8`, both, an element of an array of each
#                size, a constant element, a field through a pointer, a field of a global, a field of that field. And
#                `p + i` by a struct of 24 bytes is one multiply on the right of a sum. 6.8.8: nor does one with a constant in its
#                middle, `p + 16 + i * 8`, `a[i + 1]`, `p + (i - 3) * 8`, or one whose base is a pointer in a slot, `a[i]`.
#   W <fn>       (6.8.8) a store makes no sum either, and copies no address: a field through a pointer, of a global and of the
#                frame; an element, its index a sum; `store64` through a sum of three. A constant is the store's own operand, and a
#                `store64` that is a statement makes no 0. `p.f += v` and `p.d = x * x` add no offset to the pointer.
#   G <fn>       a global read or written, of each size, is one instruction: no address of it in a register. In a `kernel;` image
#                it is one (platform/kernel_upper_half_boots.sh runs what is copied elsewhere there): it is seen.
#   F            a global further than 2 GiB from the code that reads it is refused, by a compiler built here without the cap on
#                all globals that comes before (`_check_mem_cap`).
#   D <fn>       a division or a remainder by a constant is no division: a power of two, a literal, a `const`, `/=`, `%=`; any
#                other, of either kind of factor (10, 100), the difference of two pointers. Halving takes the sign from a
#                copy, not from the 128-bit dividend. One by a variable divides: it is seen.
#   T <fn>       `x % 8 == 0`, `if (x % 1024)` and an `&&` of the two are tests of bits: no sum, no copy.
#   N <fn>       a call: no push and no pop, and no more copies of rax than named: arguments that are slots, sums, loads and
#                constants, one that is a call and stands first, six of them (the last two are made in rax), a tail call. One
#                that is a call and stands second leaves the first on the stack, and the pad for it: they are seen.
#                (6.8.8) A call through a fn's address, whose callee is worked out behind its arguments (two copies of it are its
#                own), and a system call, whose number is loaded last. One with a call in an argument is seen as well.
#   S <fn>       `p[i] OP= v` leaves the stack alone: v a slot, a sum of products, a quotient; one with a call in v leaves the
#                address there: it is seen.
#   L <fn>       a float goes from memory to its operation and back without rax: (6.8.8) a local to a field; a product of two elements, a compare, a
#                square root, an f32, a global; an element that takes a product, and `p[i] += a * b`; a loop whose locals are in
#                registers. One that is handed back goes to rax: it is seen.
#   R <fn>       in a loop over locals every one of them is in a register, the operators' operands and the arguments too: no
#                operator, load or store names the frame but the one that brings the parameter there.
#   B <fn>       `for i in 0..50`: 50 is the compare's own operand on each pass, and is stored nowhere; an end that is a slot is
#                kept (it is read once): it is seen.
#   C            the compiler's own code: no push round one load, and at most 1 push in 40 instructions.
#   V <mode>     tests/tcyr/crossos/operand_shapes.tcyr, argument_shapes.tcyr, memory_operand_shapes.tcyr and store_shapes.tcyr: default,
#                CYRIUS_DCE=1, CYRIUS_IR=3, both.
#   I            the push of a float on the left is out of CYRIUS_IR=3's record too when a constant past 32 bits, which its fold
#                shortens, stands in the index on the right (exit 132 with the push left in).
#   E            CYRIUS_IR=3 keeps the landing in front of code that is taken back: a program that reads `a[3]` right behind
#                an `if` has the blocks and the edges of the one that reads `a[i]`. (12,500 lost edges once made CYRIUS_IR=3
#                twenty times slower, with every value right.)
#   X            a program that ends without an exit of its own ends with its last value, under CYRIUS_IR=3 too: the exit's move of
#                it is no part of the global's load before it. A `store64(..);` that ends a fn with an `asm` block leaves 0,
#                and a call's constant is there for an `asm` block behind it.
#   I            CYRIUS_IR=1 records and changes nothing: the default build's bytes, for the shapes test and the compiler.
#
# Mutants: tests/data/mutants/operands.txt and here:
# mutant: second_register_unknown src/backend/x86/opnd.cyr _rx_chain "if ((live & 1) == 1) { t = 2; }" => "if ((live & 1) == 1) { return 0; }" -> "P nested"
# mutant: element_shifted_first src/backend/x86/opnd.cyr _ea_mem "if (_rx_sh == 0 && _rx_mk < 0) { return 0; }" => "return 0;" -> "A elem_p"
# mutant: middle_constant_added src/backend/x86/opnd.cyr _rx_from "    if (k == 1 && load64(r + 40) != 0) {" => "    if (k == 9) {" -> "A at_mid"
# mutant: index_constant_added src/backend/x86/emit.cyr _sh_note "if (_ea_end == _sh_end - 4) {" => "if (_ea_end == 0) {" -> "A elem_i"
# mutant: inner_constant_added src/backend/x86/opnd.cyr _rx_tail "    if (n == 4) { return 4; }\n" => "" -> "A at_in"
# mutant: address_copied_first src/backend/x86/opnd.cyr _rx_store "if (c == _rb_end) {" => "if (c == 0) {" -> "W elem"
# mutant: field_address_last src/backend/x86/opnd.cyr _rx_store "elif (c == _po_end) {" => "elif (c == 0) {" -> "W field"
# mutant: field_at_zero_added src/backend/x86/opnd.cyr _rx_store "elif (c == _rx_end) {" => "elif (c == 0) {" -> "W const0"
# mutant: constant_through_rax src/backend/x86/opnd.cyr _sa_const "    var b = _codebuf_base + p;\n" => "    var b = _codebuf_base + p;\n    if (n > 0) { return 0; }\n" -> "W const"
# mutant: zero_nobody_reads src/backend/x86/emit.cyr EZERO_BACK "    if (c != _xz_end) {" => "    if (c > 0) {" -> "W st"
# mutant: value_gone_before_asm src/frontend/parse/stmt.cyr _stmt_drop "_cur_fn_asm == 0" => "_fo_asm == 0" -> "X a call before an asm block"
# mutant: asm_forgotten_by_an_instance src/frontend/parse/state.cyr _fnst_restore "    _cur_fn_asm = load64(b + 448);\n" => "" -> "X a call before an asm block"
# mutant: offset_waits_with_the_address src/backend/x86/opnd.cyr _rx_park "if (load64(_ps_r + 16) == 1 && load64(_ps_r + 40) != 0) {" => "if (load64(_ps_r + 16) == 9) {" -> "W fadd1"
# mutant: syscall_arguments_on_the_stack src/backend/x86/opnd.cyr _ag_syscall "    if (n < 1 || _ps_tb == 0) { return n + 1; }" => "    return n + 1;" -> "N scall"
# mutant: number_taken_from_under_a_call src/backend/x86/opnd.cyr _ag_syscall "    if (_ag_all == 0 || p < 1" => "    if (left > 0 || p < 1" -> "X a system call"
# mutant: fourth_argument_left_there src/backend/x86/emit.cyr ESCPOPS "    if (left >= 5) { EPOPR10(S); }" => "    if (left >= 6) { EPOPR10(S); }" -> "X a call among a system call's arguments"
# mutant: callee_before_its_arguments src/backend/x86/emit.cyr ECALL_LATE "if (_TARGET_PE == 0 && n <= _ARG_REG_COUNT()) {" => "if (n < 0) {" -> "N viaptr"
# mutant: environment_on_the_stack src/backend/x86/opnd.cyr _rx_ins "        if (o != 0xBA || i == 0) { return 0; }" => "        return 0;" -> "N viaptr"
# mutant: value_in_front_of_its_address src/backend/x86/opnd.cyr _sa_val "    if (load64(r + 8) == e - 7) {" => "    if (load64(r + 8) == 0) {" -> "L fput"
# mutant: chain_start_forgotten src/backend/x86/opnd.cyr _rx_void "    if (ll < lo) { _ll_st = ll; }" => "" -> "W elem1"
# mutant: right_side_on_the_stack src/backend/x86/opnd.cyr _rx_pop "if (p < 0 || cp != _last_emovca_cp) { return 0; }" => "return 0;" -> "P sub"
# mutant: left_side_on_the_stack src/backend/x86/opnd.cyr _rx_popc "if (p < 0) { return 0; }" => "return 0;" -> "A elem8"
# mutant: operand_loaded_first src/backend/x86/opnd.cyr _rx_op "if (hi != _rx_end) { return 0; }" => "return 0;" -> "M sub"
# mutant: picker_knows_two_moves src/backend/x86/decode.cyr _ra_ref "    if (o == 0x8B) { return 3; }\n" => "    if (o == 0x8B) { if (m == 0x85) { return 3; } }\n    if (o != 0x89) { return 0; }\n" -> "R "
# mutant: sum_made_first src/backend/x86/opnd.cyr _ea_take "if (c != _ea_end) { return 0; }" => "return 0;" -> "A at16"
# mutant: field_address_copied src/backend/x86/opnd.cyr _ea_field "    var c = GCP(S);\n" => "    var c = GCP(S);\n    if (c > 0) { return 0; }\n" -> "A field"
# mutant: index_shifted_first src/backend/x86/opnd.cyr _ea_reg "    if (_rx_sh > 0) {" => "    if (_rx_sh > 9) {" -> "A elem8"
# mutant: constant_index_shifted src/backend/x86/emit.cyr ESHLIMM "if (_kmv_at(GCP(S)) == 1) {" => "if (_kmv_at(GCP(S)) == 2) {" -> "A elem_k"
# mutant: step_loaded_first src/backend/x86/opnd.cyr _rx_kmul "    var c = GCP(S);\n" => "    var c = GCP(S);\n    if (c > 0) { return 0; }\n" -> "A step24"
# mutant: power_divided src/backend/x86/opnd.cyr _dv_pow "if (v < 2 || (v & (v - 1)) != 0) { return 0; }" => "return 0;" -> "T is0"
# mutant: constant_divided src/backend/x86/opnd.cyr _dv_rec "    if (d < 3) { return 0; }" => "    if (d > 2) { return 0; }" -> "D div10"
# mutant: halved_by_cqo src/backend/x86/opnd.cyr _dv_bias "if (k == 1) {" => "if (k == 9) {" -> "D div2"
# mutant: arguments_on_the_stack src/backend/x86/opnd.cyr _ag_fold "    if (p != c) { return n; }" => "    return n;" -> "N slots"
# mutant: first_argument_copied src/backend/x86/opnd.cyr _ag_fold "if (j == 0 && lo > 0) {" => "if (j == 9 && lo > 0) {" -> "N slots"
# mutant: picker_knows_two_registers src/backend/x86/decode.cyr _ra_ref "    if ((m & 0xC7) != 0x85) { return 0; }" => "    if ((m & 0xF7) != 0x85) { return 0; }" -> "R calls"
# mutant: address_on_the_stack src/backend/x86/opnd.cyr _rx_park "    if (p < 0 || p == c) { return 0; }" => "    return 0;" -> "S isum"
# mutant: address_copied_back src/backend/x86/opnd.cyr _rx_store "if (c == _pk_end) {" => "if (c == 0 - 1) {" -> "S isum"
# mutant: element_through_rax src/backend/x86/float.cyr _fm_at "    if (c != _ml_end) { return 0 - 1; }" => "    return 0 - 1;" -> "L fmul"
# mutant: result_through_rax src/backend/x86/opnd.cyr _rx_store "if (e == _fx_cp) {" => "if (e == 0 - 1) {" -> "L fset"
# mutant: left_element_through_rax src/backend/x86/float.cyr _fx_left_m "if (_rx_fresh(S, p) == 0) { return 0; }" => "return 0;" -> "L fmul"
# mutant: result_forgotten_when_parked src/backend/x86/opnd.cyr _rx_park "    if (x == c) { x = GCP(S); }" => "    if (x < 0) { x = GCP(S); }" -> "L fadd"
# mutant: local_stored_through_rax src/backend/x86/float.cyr _fr_rw_load "    if (load8(b + o) == 0x89) {" => "    if (load8(b + o) == 0x189) {" -> "L floop"
# mutant: local_loaded_through_rax src/backend/x86/float.cyr _fr_s2 "    if (load8(b) == 0x48) { o = 1; }\n" => "    return 0;\n" -> "L floop"
# mutant: constant_end_in_a_slot src/backend/x86/opnd.cyr EKONST_BACK "    if (_kmv_st != st || _kmv_at(GCP(S)) == 0 || _kmv_v < 0) { return 0 - 1; }" => "    return 0 - 1;" -> "B range"
# mutant: global_address_first src/backend/x86/emit.cyr _ev_rip "    if (_pie_mode == 1 || L64(S + 0x18FCA0) != 1) { return 1; }\n" => "" -> "G gread"
# mutant: far_global_cut src/backend/x86/fixup.cyr _fx_rel32 "{ _fx_too_far(); }" => "{ }" -> "F "
# mutant: draft_judged src/backend/x86/fixup.cyr FIXUP "    _fx_draft = dce;\n" => "" -> "F "
# mutant: exit_goes_with_the_load src/backend/x86/emit.cyr _EVRIP "    _IR_REC0(S, IR_RAW_EMIT);\n" => "" -> "X "
# mutant: remainder_made_first src/backend/x86/opnd.cyr _dm_test "if (e < 1 || e != _dm_end) { return 0; }" => "return 0;" -> "T is0"
# CHANGELOG [6.8.7]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: operands_without_the_stack: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: operands_without_the_stack: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: operands_without_the_stack: no compiler at $CC"; exit 1; }
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL: operands_without_the_stack: neither objdump nor llvm-objdump is installed: no instruction can be counted"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: operands_without_the_stack: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
unset CYRIUS_DCE CYRIUS_IR CYRIUS_BOUNDS CYRIUS_PIE CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_TARGET_WIN CYRIUS_MACHO 2> /dev/null || :

cat > "$T/shape.cyr" <<'PROBE'
include "lib/fnptr.cyr"
var g = 5;
var arr: i64[8];
struct S { a: i64; b: i32; n: *S; }
var brr: u16[8];
var crr: i8[8];
var gs = S { 1, 2, 0 };
fn add(a, b): i64 { return a + b; }
fn sub(a, b): i64 { return a - b; }
fn mul(a, b): i64 { return a * b; }
fn and_(a, b): i64 { return a & b; }
fn or_(a, b): i64 { return a | b; }
fn xor_(a, b): i64 { return a ^ b; }
fn less(a, b): i64 { if (a < b) { return 1; } return 2; }
fn shl_(a, b): i64 { return a << b; }
fn div(a, b): i64 { return a / b; }
fn rem(a, b): i64 { return a % b; }
fn sum(a, b): i64 { return a - (b + 70000); }
fn product(a, b): i64 { return a - b * 5; }
fn global(a, b): i64 { return a - g; }
fn far(a, b): i64 { return a - 0x123456789A; }
fn address(a, b): i64 { return a - &g; }
fn func(a, b): i64 { return a - &sub; }
fn load1(a, b): i64 { return a - load8(b); }
fn load4(a, b): i64 { return a - load32(b); }
fn load8_(a, b): i64 { return a - load64(b); }
fn not_(a, b): i64 { return a - ~b; }
fn store(a, b): i64 { store64(a, b + 1); return 0; }
fn index(a, b): i64 { arr[a] = b; return 0; }
fn two(a, b): i64 { return (a ^ b) - (a & 255); }
fn nested(a, b): i64 { return a - (b - (a ^ g)); }
fn nested2(a: *i64, b): i64 { return b - a[b] * (b + 3); }
fn at16(a, b): i64 { return load64(a + 16); }
fn at_i(a, b): i64 { return load64(a + b * 8); }
fn at_i4(a, b): i64 { return load32(a + b * 4 + 200); }
fn elem8(a, b): i64 { return arr[b]; }
fn elem2(a, b): i64 { return brr[b]; }
fn elem1(a, b): i64 { return crr[b]; }
fn elem_k(a: *i64, b): i64 { return a[3]; }
fn elem_0(a: *i64, b): i64 { return a[0]; }
fn elem_p(a: *i64, b): i64 { return a[b]; }
fn elem_i(a: *i64, b): i64 { return a[b + 1] ^ a[b - 1]; }
fn at_mid(a, b): i64 { return load64(a + 16 + b * 8); }
fn at_in(a, b): i64 { return load64(a + (b - 3) * 8); }
fn at_mid1(a, b): i64 { return load8(a + 400 + b); }
fn w_field(p: *S, v): i64 { p.b = v; return 0; }
fn w_field0(p: *S, v): i64 { p.a = v - g; return 0; }
fn w_gfield(a, v): i64 { gs.b = v; return 0; }
fn w_const(p: *S, v): i64 { p.n = 0; p.b = 7; return 0; }
fn w_const0(p: *S, v): i64 { p.a = 0; return 0; }
fn w_elem(a: *i64, i, v): i64 { a[i] = v; return 0; }
fn w_elem1(a: *i32, i, v): i64 { a[i + 1] = v; return 0; }
fn w_gelem(i, v): i64 { arr[i - 1] = v; return 0; }
fn w_elem2(a: *u8, i, v): i64 { a[i] = v; return 0; }
fn w_st(p, i, v): i64 { store64(p + 16 + i * 8, v); return 1; }
fn w_st3(p, i, v): i64 { store32(p + (i + 3) * 4 + 8, v - i); return 1; }
struct F { a: i64; d: f64; e: f32; }
fn w_float(p: *F, x: f64): i64 { p.d = x * x; return 0; }
fn w_fadd1(p: *F, v): i64 { p.a += v; p.d += 1.5; return 0; }
fn field(p: *S, b): i64 { return p.b; }
fn field0(p: *S, b): i64 { return p.a; }
fn gfield(a, b): i64 { return gs.b; }
fn field2(p: *S, b): i64 { return p.n.b; }
const C64 = 64;
fn div8(a, b): i64 { return a / 8; }
fn div2(a, b): i64 { return a / 2; }
fn rem8(a, b): i64 { return a % 8; }
fn divc(a, b): i64 { return a / C64 + a % C64; }
fn divin(a, b): i64 { a /= 16; b %= 4096; return a + b; }
fn pdiff(p: *S, q: *S): i64 { return p - q; }
fn div10(a, b): i64 { return a / 10; }
fn rem100(a, b): i64 { b /= 100; return a % 1000 + b; }
fn is0(a, b): i64 { if (a % 8 == 0) { return 1; } return 2; }
fn isnt0(a, b): i64 { if (a % 1024) { return 1; } return 2; }
fn both0(a, b): i64 { if (a % 2 != 0 && b % 512 == 0) { return 1; } return 2; }
fn step24(p: *S, i): i64 { return p + i; }
fn loop(n): i64 {
    var s = 1;
    var k = 3;
    var i = 0;
    while (i != 50) { s = s + k; s = s ^ i; s = s * k; k = k - i; if (s < k) { s = s | i; } i = i + 1; }
    return s;
}
var gi: i32 = 3;
var gb: i8 = 3;
fn gread(a, b): i64 { return g; }
fn gread4(a, b): i64 { return gi + gb; }
fn gwrite(a, b): i64 { g = a; gi = b; gb = b; return 0; }
fn iadd(p: *i64, i, v): i64 { p[i] += v; return 0; }
fn isum(p: *i64, i, v): i64 { p[i] -= v * (p[i] - v); return 0; }
fn iquo(p: *i32, i, v): i64 { p[i] /= 10; return 0; }
fn icall(p: *i64, i, v): i64 { p[i] += id1(v); return 0; }
var gf: f64 = 1.5;
fn fmul(p: *f64, i, q: *f64): i64 { if (p[i] * q[i + 1] - p[2] < q[i]) { return 1; } return 2; }
fn froot(p: *f64, i, q: *f64): i64 { if (f64_sqrt(p[i]) > gf) { return 1; } return 2; }
fn fone(p: *f32, i, q: *f32): i64 { if (p[i] / q[i] == p[i + 1]) { return 1; } return 2; }
fn fset(p: *f64, i, q: *f64): i64 { p[i] = q[i] * q[0]; q[1] = p[i] + p[0]; return 0; }
fn fadd(p: *f64, i, q: *f64): i64 { p[i] += q[i] * q[0]; p[1] -= q[1]; return 0; }
fn fput(p: *F, i, q: *f64): i64 { var x: f64 = q[i]; q[1] = x + x; p.d = x; p.d = x + x; q[2] = x; return 0; }
fn floop(p: *f64, n, q: *f64): i64 {
    for i in 0..n { var x: f64 = p[i]; q[i] = x; for j in 0..n { q[j] += x * p[j]; } q[0] = x; }
    return 0;
}
fn fback(p: *f64, i, q: *f64): f64 { return p[i] * q[i]; }
fn range(p: *i64, b): i64 { for i in 0..50 { p[i] = b; } return 0; }
fn range_b(p: *i64, b): i64 { for i in 0..b { p[i] = b; } return 0; }
fn id1(a): i64 { return a; }
fn id2(a, b): i64 { return a ^ b; }
fn id3(a, b, c): i64 { return a ^ b ^ c; }
fn id6(a, b, c, d, e, f): i64 { return a ^ b ^ c ^ d ^ e ^ f; }
fn slots(a, b): i64 { return id2(b, a) + 1; }
fn sums(a, b): i64 { return id3(a + 1, load64(b + 8), a - b + 70000) + 1; }
fn pairs(a: *i64, b): i64 { return id3(b, a[b], b - (b ^ g)) + 1; }
fn six(a, b): i64 { return id6(a, b, a - b, g, b * 5, &g) + 1; }
fn first(a, b): i64 { return id3(id1(a), b, 7) + 1; }
fn tail(a, b): i64 { return id3(b, 9, a + 1); }
fn second(a, b): i64 { return id3(a, id1(b), a) + 1; }
fn calls(n): i64 {
    var s = 1;
    var k = 3;
    var i = 0;
    while (i != 50) { s = s + id3(k, i + 1, s); k = id2(s - k, i); i = i + 1; }
    return s;
}
fn viaptr(f, a, b): i64 { return fncall2(f, a + 1, load64(b + a * 8)) + 1; }
fn viaptr5(f, a, b): i64 { return callptr(f, a, b, 3, a - b, b) + 1; }
fn scall(a, b): i64 { return syscall(1000, a + 8, b - (a ^ 1), 3, a, b); }
fn scall1(a, b): i64 { return syscall(1000, a, id1(b)); }
fn last(): i64 { return 0; }
syscall(60, 0);
PROBE
CYRIUS_SYMS="$T/syms" "$CC" < "$T/shape.cyr" > "$T/shape" 2> "$T/err" && [ -s "$T/shape" ] && [ -s "$T/syms" ] \
    || { echo "FAIL: operands_without_the_stack: the shapes do not compile: $(grep -m1 '^error' "$T/err")"; exit 1; }
"$OD" -d "$T/shape" 2> /dev/null | grep -E '^ *[0-9a-f]+:' > "$T/dis"
# body <fn>: its instructions, the bytes in front
body() {
    set -- $(awk -v f="$1" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$T/syms")
    [ $# = 2 ] || return 0
    awk -v lo="$1" -v hi="$2" 'function pad(h) { while (length(h) < 16) h = "0" h; return h }
        { a = $1; sub(/:$/, "", a); a = pad(a) } a >= pad(lo) && a < pad(hi) { sub(/^ *[0-9a-f]+:[ \t]*/, ""); print }' "$T/dis"
}
FNS="add sub mul and_ or_ xor_ less shl_ div rem sum product global far address func load1 load4 load8_ not_ store index two nested nested2"
for f in $FNS; do
    body "$f" > "$T/b"
    n=$(wc -l < "$T/b"); s=$(grep -cE '^(41 )?5[0189abef] ' "$T/b" || :); t=$(grep -cE '^55 ' "$T/b" || :)
    # the frame's own push of rbp is 55, which the pattern above leaves out: 1 of them shows that the fn was found
    if [ "$n" -gt 5 ] && [ "$t" = 1 ] && [ "$s" = 0 ]; then ok "P $f: $n instructions"
    else bad "P $f: $s pushes and pops in $n instructions (want 0)"; fi
done
# M: b lies one slot below a; `mov rcx, [b]` or `mov rax, [b]` is a load of its own
for f in add sub mul and_ or_ xor_ less; do
    body "$f" > "$T/b"
    n=$(grep -cE '^48 8b (85|8d) ' "$T/b" || :)
    if [ "$n" = 1 ]; then ok "M $f"; else bad "M $f: $n loads of a slot (want 1, the left side's)"; fi
done
# A: no add to rax or rcx and no shift of either, no copy of the address, and one load of memory more than its operands need
for f in at16:1 at_i:2 at_i4:2 elem8:1 elem2:1 elem1:1 elem_k:1 elem_0:1 elem_p:2 elem_i:3 at_mid:2 at_in:2 field:1 field0:1 gfield:0 field2:2; do
    w=${f#*:}; f=${f%:*}
    body "$f" > "$T/b"
    n=$(grep -cE '^48 (01 c8|05 |0[13] |2d |83 [ce][01] |83 e[89] |81 [ce][01] |81 e[89] |c1 e[01] |89 c1)' "$T/b" || :)
    m=$(grep -cE '^48 8b (85|8d|40|49|00|09) ' "$T/b" || :)
    if [ "$n" = 0 ] && [ "$m" -ge "$w" ]; then ok "A $f"; else bad "A $f: $n sums, shifts and copies of the address (want 0), $m loads"; fi
done
body elem_k > "$T/b"; n=$(grep -cE '^(b8|b9|ba) 03 ' "$T/b" || :)
if [ "$n" = 0 ]; then ok "A elem_k: 3 is in the address"; else bad "A elem_k: 3 is loaded $n times (want 0)"; fi
body at_mid1 > "$T/b"; n=$(grep -cE ' 90 01 00' "$T/b" || :); s=$(grep -cE '^48 0f b6 80 90 01 00' "$T/b" || :)
if [ "$n" = 1 ] && [ "$s" = 1 ]; then ok "A at_mid1"; else bad "A at_mid1: 400 stands in $n instructions, $s of them the load (want 1 1)"; fi
# W: what the values themselves need (`w`): v - i, v - g
for f in field:0:1 field0:1:1 gfield:0:1 const:0:2 const0:0:1 elem:0:1 elem1:0:1 gelem:0:1 st:0:1 st3:1:1 float:0:1 fadd1:1:2; do
    c=${f##*:}; f=${f%:*}; w=${f#*:}; f=${f%:*}
    body "w_$f" > "$T/b"
    n=$(grep -cE '^48 (01 |05 |0[13] |2[9bd] |83 [ce][012] |83 e[89a] |81 [ce][012] |81 e[89a] |c1 e[012] |89 c[1-7] |31 c0)' "$T/b" || :)
    s=$(grep -cE '^(41 )?5[0189abef] ' "$T/b" || :)
    m=$(grep -cE '^((66 )?(4[89] )?(88|89|c6|c7) ([04][0-7]|8[012346])|f2 (41 )?0f 11 ([04]|8[012346]))' "$T/b" || :)
    k=$(grep -cE '^(b8 07|48 89 [04][0-7])' "$T/b" || :); case $f in const*) ;; *) k=0 ;; esac
    if [ "$s" = 0 ] && [ "$n" = "$w" ] && [ "$m" = "$c" ] && [ "$k" = 0 ]; then ok "W $f"
    else bad "W $f: $s pushes and pops (want 0), $n sums, shifts, copies and zeroes (want $w), $m stores (want $c), $k constants through rax"; fi
done
# two bytes an element: the index and the base are one sum
body w_elem2 > "$T/b"; n=$(grep -cE '^48 89 c' "$T/b" || :)
if [ "$n" = 0 ]; then ok "W elem2"; else bad "W elem2: the address is copied $n times"; fi
body step24 > "$T/b"; n=$(grep -cE '^48 (6b|69) c[09] ' "$T/b" || :); s=$(grep -cE '^(48 (89 c1|f7 e9)|50|b8) ?' "$T/b" || :)
if [ "$n" = 1 ] && [ "$s" = 0 ]; then ok "A step24"; else bad "A step24: $n multiplies by a constant (want 1), $s copies, loads of it and pushes (want 0)"; fi
for f in gread gread4 gwrite; do
    body "$f" > "$T/b"
    n=$(wc -l < "$T/b"); s=$(grep -cE '^48 (b[89]|c7 c[01]|8b (01|00)|89 01)' "$T/b" || :)
    if [ "$n" -gt 5 ] && [ "$s" = 0 ]; then ok "G $f"; else bad "G $f: $s addresses made and used in $n instructions (want 0)"; fi
done
{ echo 'kernel;'; echo 'var g = 5;'; echo 'fn f(): i64 { return g; }'; echo 'g = f();'; } > "$T/k.cyr"
"$CC" < "$T/k.cyr" > "$T/k" 2> "$T/err"
s=$(od -An -v -tx1 "$T/k" | tr -d ' \n' | grep -o '48b9[0-9a-f]\{16\}488b01' | wc -l)
if [ "$s" -ge 1 ]; then ok "G kernel: by its address"; else bad "G kernel: no global is read by its address: $(grep -m1 '^error' "$T/err")"; fi
for f in div8 div2 rem8 divc divin is0 isnt0 both0 pdiff div10 rem100; do
    body "$f" > "$T/b"
    n=$(wc -l < "$T/b"); s=$(grep -cE '^48 f7 f[9ef]' "$T/b" || :)
    if [ "$n" -gt 5 ] && [ "$s" = 0 ]; then ok "D $f"; else bad "D $f: $s divisions in $n instructions"; fi
done
body div > "$T/b"; s=$(grep -cE '^48 f7 f[9ef]' "$T/b" || :)
if [ "$s" = 1 ]; then ok "D div by a variable divides: a division is seen"; else bad "D div: $s divisions by a variable (want 1)"; fi
body div2 > "$T/b"; if grep -qE '^48 99' "$T/b"; then bad "D div2: a cqo"; else ok "D div2 copies the sign"; fi
for f in is0 isnt0 both0; do
    body "$f" > "$T/b"
    n=$(grep -cE '^(a8|a9|48 85) ' "$T/b" || :); s=$(grep -cE '^48 (99|01|29|c1|83|89 c2)' "$T/b" || :)
    if [ "$n" -ge 1 ] && [ "$s" = 0 ]; then ok "T $f"; else bad "T $f: $s instructions that work the remainder out (want 0), $n tests"; fi
done
for f in slots:0:0 sums:0:0 pairs:0:0 six:0:2 first:0:1 tail:0:0 second:4:1 viaptr:0:2 viaptr5:0:4 scall:0:2 scall1:4:1; do
    w=${f#*:}; f=${f%%:*}; c=${w#*:}; w=${w%:*}
    body "$f" > "$T/b"
    n=$(wc -l < "$T/b"); s=$(grep -cE '^(41 )?5[0189abef] ' "$T/b" || :); m=$(grep -cE '^4[89] 89 c[0-9a-f] ' "$T/b" || :)
    if [ "$n" -gt 7 ] && [ "$s" = "$w" ] && [ "$m" -le "$c" ]; then ok "N $f"
    else bad "N $f: $s pushes and pops in $n instructions (want $w), $m copies of rax (want at most $c)"; fi
done
for f in iadd:0:0 isum:2:0 iquo:0:0 icall:4:2; do
    w=${f#*:}; f=${f%%:*}; c=${w#*:}; w=${w%:*}
    body "$f" > "$T/b"
    n=$(wc -l < "$T/b"); s=$(grep -cE '^(41 )?5[0189abef] ' "$T/b" || :); m=$(grep -cE '^(59|4c 89 d9) ' "$T/b" || :)
    if [ "$n" -gt 7 ] && [ "$s" = "$w" ] && [ "$m" = "$c" ]; then ok "S $f"
    else bad "S $f: $s pushes and pops in $n instructions (want $w), the address brought back to rcx $m times (want $c)"; fi
done
for f in fmul:0 froot:0 fone:0 fset:0 fadd:0 fput:0 floop:0 fback:2; do
    w=${f#*:}; f=${f%%:*}
    body "$f" > "$T/b"
    n=$(wc -l < "$T/b"); s=$(grep -cE '^66 (4[0-9a-f] )?0f [67]e ' "$T/b" || :); m=$(grep -cE '^(66|f2|f3) (4[0-9a-f] )?0f (10|11|2e|5[89cef]) [0-7]' "$T/b" || :)
    if [ "$n" -gt 7 ] && [ "$s" = "$w" ] && [ "$m" -ge 1 ]; then ok "L $f"
    else bad "L $f: $s moves between rax and a float register in $n instructions (want $w), $m floats straight from or to memory"; fi
done
for f in loop calls; do
    body "$f" > "$T/b"
    n=$(wc -l < "$T/b"); s=$(grep -cE '^48 ((0f af|[0-9a-f][3b]) (85|8d|95|b5|bd)|[0-9a-f][19] (85|8d)) ' "$T/b" || :)
    if [ "$n" -gt 20 ] && [ "$s" = 0 ]; then ok "R $f: $n instructions, its locals in registers"
    else bad "R $f: $s references to the frame in $n instructions (want 0)"; fi
done
body range > "$T/b"
s=$(grep -cE '^b8 32 00 00 00 ' "$T/b" || :); m=$(grep -cE '^4[89] 83 f[8-f] 32 ' "$T/b" || :)
if [ "$s" = 0 ] && [ "$m" = 1 ]; then ok "B range"; else bad "B range: 50 is loaded $s times (want 0) and compared with $m times (want 1)"; fi
body range_b > "$T/b"
m=$(grep -cE '^4[89c] (89|8b) ' "$T/b" || :); body range > "$T/b"; n=$(grep -cE '^4[89c] (89|8b) ' "$T/b" || :)
if [ "$m" -gt "$n" ]; then ok "B range_b keeps its end"; else bad "B range_b: $m moves, range has $n: its end is not kept"; fi

# C: the compiler, by itself
"$CC" < src/main.cyr > "$T/cc" 2> "$T/err" && [ -s "$T/cc" ] || { echo "FAIL: operands_without_the_stack: the compiler does not build: $(grep -m1 '^error' "$T/err")"; exit 1; }
chmod +x "$T/cc"
"$T/cc" < src/main.cyr > "$T/cc2" 2> /dev/null && chmod +x "$T/cc2"
set -- $("$OD" -d "$T/cc2" 2> /dev/null | awk '
    /^ *[0-9a-f]+:/ {
        sub(/^ *[0-9a-f]+:[ \t]*/, ""); k = split($0, t, /[ \t]+/); s = "";
        for (j = 1; j <= k; j++) { if (t[j] ~ /^[0-9a-f][0-9a-f]$/) { s = s (s == "" ? "" : " ") t[j] } else { break } }
        n++; if (s == "50") p++
        if (d == "50" && (c ~ /^48 8b (85|00|40|80)/ || c ~ /^b8 / || c == "31 c0") && b == "48 89 c1" && s == "58") r++
        if (c == "50" && (b ~ /^48 8b (85|00|40|80)/ || b ~ /^b8 / || b == "31 c0") && s == "59") r++
        d = c; c = b; b = s
    }
    END { print n + 0, p + 0, r + 0 }')
if [ "$1" -gt 300000 ] && [ "$3" = 0 ] && [ $(($2 * 40)) -lt "$1" ]; then ok "C the compiler: $2 pushes in $1 instructions, none round one load"
else bad "C the compiler: $2 pushes in $1 instructions (want under a fortieth of more than 300,000), $3 round one load (want 0)"; fi

run() {   # <row> [VAR=value]...
    row=$1; shift
    for p in operand argument memory_operand store; do
        rc=0; env "$@" "$CC" < tests/tcyr/crossos/${p}_shapes.tcyr > "$T/p" 2> "$T/p.err" || rc=$?
        if [ $rc -ne 0 ] || [ ! -s "$T/p" ]; then bad "V $row: ${p}_shapes does not compile"; continue; fi
        chmod +x "$T/p"; "$T/p" > "$T/p.out" 2>&1 || rc=$?
        if [ $rc -eq 0 ] && grep -qE '^[1-9][0-9]+ passed, 0 failed' "$T/p.out"; then ok "V $row: ${p}_shapes"
        else bad "V $row: ${p}_shapes: exit $rc"; { grep 'FAIL' "$T/p.out" || :; } | sed -n 1,5p; fi
    done
}
run default CYRIUS_DCE=0
run CYRIUS_DCE=1 CYRIUS_DCE=1
run CYRIUS_IR=3 CYRIUS_IR=3
run "CYRIUS_IR=3 CYRIUS_DCE=1" CYRIUS_IR=3 CYRIUS_DCE=1
cat > "$T/fi.cyr" <<'EOF'
fn bd(v: f64): i64 { var t: f64 = v; return load64(&t); }
var D: f64[16];
var g: i64 = 15;
fn f(): i64 { var x: f64 = f64_from(g); return bd((x * x) / D[(0xFFFFFFFF & 0x7FFFFFFF) % 16]) >> 52; }
for i in 0..16 { D[i] = 2.0; }
syscall(60, f() - 1000);
EOF
rc=0; CYRIUS_IR=3 "$CC" < "$T/fi.cyr" > "$T/fi" 2> "$T/fi.err" || rc=$?
if [ $rc -ne 0 ] || [ ! -s "$T/fi" ]; then bad "I a float on the left: does not compile"
else
    chmod +x "$T/fi"; "$T/fi" > /dev/null 2>&1 || rc=$?
    if [ $rc = 29 ]; then ok "I a float on the left"; else bad "I a float on the left: exit $rc (want 29)"; fi
fi
edges() {   # <index>: the blocks and edges of 20 fns that read an element right behind a landing
    { echo 'var a: i64[8];'; k=0
      while [ $k -lt 20 ]; do k=$((k + 1)); echo "fn e$k(c, i): i64 { if (c) { a[1] = i; } return a[$1] + $k; }"; done
      echo 'syscall(60, e1(0, 3) + e20(1, 3));'; } > "$T/e.cyr"
    CYRIUS_IR=3 "$CC" < "$T/e.cyr" 2>&1 > /dev/null | sed -n 's/^ir: [0-9]* nodes, \([0-9]* BBs, [0-9]* edges\),.*/\1/p'
}
a=$(edges i); b=$(edges 3)
if [ -n "$a" ] && [ "$a" = "$b" ]; then ok "E the landings stay: $a"; else bad "E a constant index leaves '$b', a variable one '$a'"; fi
printf 'fn f(): i64 { return 7; }\nvar x = 5;\nx = f();\n' > "$T/x.cyr"
for m in 0 3; do
    CYRIUS_IR=$m "$CC" < "$T/x.cyr" > "$T/x" 2> /dev/null && chmod +x "$T/x"; rc=0; "$T/x" || rc=$?
    if [ "$rc" = 7 ]; then ok "X CYRIUS_IR=$m"; else bad "X CYRIUS_IR=$m: exit $rc, the last value is 7"; fi
done
printf 'fn f(a): i64 { return a + 2; }\nvar x = 1;\nsyscall(60, f(39) + x);\n' > "$T/x.cyr"
"$CC" < "$T/x.cyr" > "$T/x" 2> "$T/err" && chmod +x "$T/x"; rc=0; "$T/x" || rc=$?
if [ "$rc" = 42 ]; then ok "X a system call with a call in it"; else bad "X a system call with a call in it: exit $rc, want 42: $(grep -m1 '^error' "$T/err")"; fi
# ... among six and among four: those before the call come from the stack, the fourth one too, and the rest are made in place
printf '%s\n' 'fn o(v): i64 { return v; }' 'fn f(): i64 {' '    var p = syscall(9, 0, 4096, 3, 0x22, o(0 - 1), 0); store64(p + 8, 5); var q = syscall(9, o(0), 4096, o(3), 0x22, 0 - 1, o(0)); store64(q, 6);' \
    '    var b: i64[2]; var fd = syscall(2, "/proc/self/exe", 0, 0); var n = syscall(17, fd, &b, 3, o(1)); n = n * 8 + syscall(17, fd, o(&b) + 8, o(4), 0);' \
    '    if (load8(&b) != 69 || load8(&b + 8) != 127) { return 1; }' '    return load64(p + 8) * load64(q) + n;' '}' 'syscall(60, f());' > "$T/x.cyr"
"$CC" < "$T/x.cyr" > "$T/x" 2> "$T/err" && chmod +x "$T/x"; rc=0; "$T/x" || rc=$?
if [ "$rc" = 58 ]; then ok "X a call among a system call's arguments"; else bad "X a call among a system call's arguments: exit $rc, want 58: $(grep -m1 '^error' "$T/err")"; fi
# a store that is a statement is worth 0 to a program without a global, and to a fn with an `asm` block that ends with it
printf 'fn f(a): i64 { asm { nop; } store64(a, 9); }\nfn g(): i64 { var t: i64[2]; return f(&t); }\nsyscall(60, g());\n' > "$T/x.cyr"
"$CC" < "$T/x.cyr" > "$T/x" 2> "$T/err" && chmod +x "$T/x"; rc=0; "$T/x" || rc=$?
if [ "$rc" = 0 ]; then ok "X a store behind an asm block"; else bad "X a store behind an asm block: exit $rc, want 0: $(grep -m1 '^error' "$T/err")"; fi
# ... and to an `asm` block that comes behind it: the block finds a call's value in rax, inlined or not (`mov [rbp-8], rax`), also when
# the instance of a generic fn, which holds no block, was compiled in between
printf '#inline\nfn k(): i64 { return 42; }\nfn ge<T>(x: T): T { var y = x; if (y > 5) { y = y - 1; } return y; }\nfn f(): i64 { var r = 7; k(); asm { 0x48; 0x89; 0x45; 0xF8; } return r; }\nfn i(): i64 { var r = 7; r = ge<i16>(7); k(); asm { 0x48; 0x89; 0x45; 0xF8; } return r; }\nsyscall(60, (f() == 42) + (i() == 42) * 2);\n' > "$T/x.cyr"
"$CC" < "$T/x.cyr" > "$T/x" 2> "$T/err" && chmod +x "$T/x"; rc=0; "$T/x" || rc=$?
if [ "$rc" = 3 ]; then ok "X a call before an asm block"; else bad "X a call before an asm block: exit $rc, want 3: $(grep -m1 '^error' "$T/err")"; fi
# F: the compiler with `_check_mem_cap` open; two arrays of 1.5 GB and a global behind them, in live code and in dead code
mkdir "$T/cap" && cp -R src lib "$T/cap/" && awk '/^    if \(extent <= lim\) \{ return 0; \}$/ { print "    if (extent > 0) { return 0; }"; n++; next } { print } END { exit n != 1 }' \
    src/common/util.cyr > "$T/cap/src/common/util.cyr" && (cd "$T/cap" && "$CC" < src/main.cyr > "$T/capless" 2> "$T/err") && chmod +x "$T/capless"
{ echo 'var a: u8[1500000000];'; echo 'var b: u8[1500000000];'; echo 'var z = 0;'; echo 'z = 6;'; echo 'store8(&a, 1);'; echo 'store8(&b, 1);'
  echo 'syscall(60, z);'; } > "$T/far.cyr"
{ echo 'var a: u8[1500000000];'; echo 'var b: u8[1500000000];'; echo 'var z = 0;'; echo 'fn gone(): i64 { store8(&a, 1); store8(&b, 1); return 0; }'
  echo 'z = 6;'; echo 'syscall(60, z);'; } > "$T/near.cyr"
for m in CYRIUS_DCE=0 CYRIUS_DCE=1 CYRIUS_TARGET_WIN=1; do
    rc=0; env "$m" "$T/capless" < "$T/far.cyr" > "$T/far" 2> "$T/err" || rc=$?
    if [ "$rc" = 1 ] && [ ! -s "$T/far" ] && grep '^error: internal: code and what it names are more than 2 GiB apart$' "$T/err" > /dev/null; then ok "F $m refused"
    else bad "F $m: rc $rc, $(wc -c < "$T/far") bytes: $(grep -m1 '^error' "$T/err")"; fi
done
rc=0; CYRIUS_DCE=1 "$CC" < "$T/near.cyr" > "$T/near" 2> "$T/err" && chmod +x "$T/near" && "$T/near" || rc=$?
if [ "$rc" = 6 ]; then ok "F the arrays of dead code go, and the layout before that is not judged"
else bad "F arrays that only dead code names, CYRIUS_DCE=1: rc $rc, want 6: $(grep -m1 '^error' "$T/err")"; fi
"$CC" < tests/tcyr/crossos/operand_shapes.tcyr > "$T/p" 2> /dev/null
CYRIUS_IR=1 "$CC" < tests/tcyr/crossos/operand_shapes.tcyr > "$T/q" 2> /dev/null
CYRIUS_IR=1 "$T/cc" < src/main.cyr > "$T/cci" 2> /dev/null
if [ -s "$T/p" ] && cmp -s "$T/p" "$T/q" && cmp -s "$T/cc2" "$T/cci"; then ok "I CYRIUS_IR=1 writes the default build's bytes"
else bad "I the CYRIUS_IR=1 build differs from the default build"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: operands_without_the_stack: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: operands_without_the_stack: $GATE_ROWS rows: operands and arguments are made in their registers or in an address"
exit 0
