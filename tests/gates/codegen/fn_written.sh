#!/bin/sh
# fn_written.sh — 6.8.8: with CYRIUS_RELEASE=1 the x86-64 compiler writes a fn again from its nodes, and the program does what it did.
#
# WHY. src/common/fn_nodes.cyr and src/backend/x86/fn_write.cyr give a whole fn registers and write it again over the code
# that the emitters left. No byte of that is the default build's, so nothing that holds those bytes says anything of it.
# These rows hold what the programs do. ⚠ They are the shapes that somebody thought of: the generated programs
# (generated_programs.sh, modes x86.r, x86.rd, pie.r and mx.r) are the others, and wiped_keys.sh has what a wipe promises.
#
# ROWS
#   C <mode>    the compiler itself, plain, with CYRIUS_DCE=1 and with CYRIUS_PIE=1: written by the pass it writes the
#               plain compiler's bytes (CYRIUS_RELEASE=0, for src/main.cyr asks for the pass itself), and itself, once more.
#   C size      it is at most 72 of 100 bytes of the plain one.
#   B <mode>    b.cyr: each value it prints is the one worked out by hand (a model of its own, in Python); the default
#               build, the pass in three modes, and for Intel macOS through tests/fixtures/darwin_x86_run.cyr. `(a && b) || c`
#               in loops, a sum that wraps round, arguments in a ring, nine of them, a tail call in a loop, two results,
#               structs, divisions, shifts, globals of each width, more locals than registers, 300 slots, floats, an f64 result
#               that the caller takes from rax, three results handed on, an address made from a slot that has another value now,
#               two and three results handed on by a fn that wipes, or asked for where the arms of a replayed body meet; slices;
#               three results loaded, handed on and taken; masks of 32 bits; vector loops over memory of each width, with lanes
#               behind the last whole register; float operations and compares with memory; x87 code; locals and
#               whole vectors in xmm registers, more than there are, over a call, at one place at different times;
#               structs that go to the caller's result pointer; the tables of `switch`es; loads that the operation which
#               reads the value does itself, of each width; sums as one instruction; locals that
#               are one constant; a vector that is copied into, and the eight bytes of an f32.
#   A           asm: a block behind a call finds its result in rax, a constant one too; a fn that ends in a block hands
#               back its rax; param_load; a `#naked` callee has its last argument in rax, called by a jump too.
#   X <trap>    a load that nobody reads still faults, and a quotient or a remainder that nobody reads still stops at 0; a
#               slice's index stops at the length and below 0, with rsp at a multiple of 16 in the call that says so.
#   G           a struct that is copied for a call in an `#inline` call's argument list, whose slots go back when the arguments
#               are done and are another body's locals later: the call gets all three words. The default build is asked too,
#               for its register picker judges aggregates by the same rule (`_agg_bar`).
#   S           the frame (`_fz_frame`): rsp is a multiple of 16 at every call, with none to seven values kept over it, with
#               words in the frame and with arguments on the stack; a fn that reads nothing by rbp has none, and one
#               that needs a frame has no room in it for slots that are gone.
#   K           a local that is one constant all the time has no register in a loop.
#   E           a fn that is declared again: the jump over its first five bytes stands, whatever waited there, or right behind
#               them: a call of a fn that goes with CYRIUS_DCE=1, one that is known and one that waits for its distance.
#   D <source>  with CYRIUS_DCE=1 the same fns go as in the default build: a fn that ends without `leave; ret` too.
#   N           what only code behind a `return` names is not in the program (CYRIUS_DCE=1): a global, a literal, a fn. But a
#               call of a fn that is nowhere is refused there as in the plain build, and let through in a dead fn.
#   V <fn>      a local that float code reads, an f32, a whole vector have an xmm register in a loop, and nothing is loaded.
#   T <test>    a test of the corpus, in the three modes.
#   R           a fn that does not fit is left alone (reason 50) with its jumps and its fixups: a compiler with some
#               hundreds of those writes the plain one's bytes.
#
# mutant: ring_not_seen src/backend/x86/fn_write.cyr _fe_wanted "== r) { return 1; }" => "== 99) { return 1; }" -> "B plain"
# mutant: meeting_flags_of_nothing src/backend/x86/fn_read.cyr _fz_land "{ _rset(1, _z(Z_A)); _fz_fl(4, 0, p); }" => "{ _rset(2, 0); _fz_fl(4, 0, p); }" -> "B plain"
# mutant: constant_behind_rip src/backend/x86/fn_write.cyr _fe_st "    elif (_z(Z_EA_B) == 16 && w == 2)" => "    elif (_z(Z_EA_B) == 17)" -> "B plain"
# mutant: shift_count_not_spent src/backend/x86/fn_write.cyr _fz_clobn "if (load64(p + N_BK) == 1) { _fz_spend(i, 2); }" => "" -> "B plain"
# mutant: restored_in_order src/backend/x86/fn_write.cyr _fe_epi "                _o_bp(r, 0 - (n + 1) * 8);" => "                _o_bp(r, 0 - (_fz_nused() - n) * 8);" -> "B plain"
# mutant: naked_callee_unknown src/backend/x86/fn_read.cyr _fz_note "        if (v == 0 - 3) { nk = 4096; }" => "        if (v == 0 - 99) { nk = 4096; }" -> "A "
# mutant: unread_load_goes src/common/fn_nodes.cyr _fz_deadld "    if (k == 4) { return 1; }" => "    if (k > 0) { return 1; }" -> "X a load"
# mutant: unread_remainder_goes src/common/fn_nodes.cyr _fz_pure "    if (op >= FZ_MOV && op <= FZ_NEG) { return 1; }" => "    if (op >= FZ_MOV && op <= FZ_MOD) { return 1; }" -> "X a "
# mutant: address_of_an_old_value src/common/fn_nodes.cyr _fz_addr "        if (_fz_same(load64(p + N_AK), av, d) == 0 || _fz_same(bk, bv, d) == 0) { return 0; }\n" => "" -> "B plain"
# mutant: index_of_an_old_value src/common/fn_nodes.cyr _fz_adix "    if (_fz_same(1, load64(e + N_AV), load64(_zv(bv) + V_DEF)) == 0) { return 0; }\n" => "" -> "B plain"
# mutant: f64_result_not_in_rax src/backend/x86/fn_read.cyr _fz_insreg " && _fz_isret(_z(Z_P) + n) == 0) {" => ") {" -> "B plain"
# mutant: older_value_not_asked_for src/common/fn_nodes.cyr _fz_live "{ _fz_bail(88); return 0; }" => "{ }" -> "B plain"
# mutant: given_back_and_forgotten src/frontend/parse/fn/body_pass.cyr _agg_bar "    while (b < _flc_hwm && b < 256) {" => "    while (b < 0) {" -> "G "
# mutant: other_results_cleared src/backend/x86/fn_write.cyr _fz_onway " || op == FZ_BLOB) { return 1; }" => ") { return 1; }" -> "B plain"
# mutant: third_result_lost src/common/fn_nodes.cyr _fz_gloc "if (g != _z(Z_A) || _fz_resr(h) == 0) { if (_fz_try(h, s, e) == 1) { r = h; } }" => "if (_fz_try(h, s, e) == 1) { r = h; }" -> "B plain"
# mutant: written_though_too_long src/backend/x86/fn_write.cyr _fz_emit "    if (_z(Z_WHY) != 0) { return 0; }\n" => "" -> "R "
# mutant: fixups_filled_too_soon src/backend/x86/fn_write.cyr _o_fix "{ return _o_wait(0 - 2, fx); }" => "{ store64(_fixup_base + fx * 16, 0 - 1); return _o_wait(0 - 2, fx); }" -> "R "
# mutant: padding_the_other_way src/backend/x86/fn_write.cyr _fz_odd "    return (n + _z(Z_BARE) + 1) & 1;" => "    return (n + _z(Z_BARE)) & 1;" -> "S rsp"
# mutant: third_result_on_the_way src/backend/x86/fn_write.cyr _fz_clobn "    if (op == FZ_GR8) { return _fz_since(i, 8); }" => "" -> "B plain"
# mutant: first_result_over_the_second src/backend/x86/fn_write.cyr _fz_since "    return _fz_iadd(r, c * 2 + 1, i * 2);" => "    if (r == 8) { return _fz_iadd(r, c * 2 + 1, i * 2); }\n    return _fz_spend(i, 4);" -> "B plain"
# mutant: mask_in_the_frame src/backend/x86/fn_write.cyr _fe_alu "else { _o2(0x8B40 | ((t >> 3) << 2)); _o_bp(t, _fz_disp(a)); }" => "else { _o2(0x8B41 | ((t >> 3) << 2)); _o_bp(t, _fz_disp(a)); }" -> "C plain"
# mutant: mask_asked_for_as_64_bits src/backend/x86/fn_write.cyr _fe_cmp "        if (bv == 0xFFFFFFFF) {" => "        if (bv == 0xFFFFFFFE) {" -> "B plain"
# mutant: result_pointer_not_kept src/backend/x86/fn_read.cyr _fz_lift0 "{ _fz_wg(_z(Z_NS) + 23, 1, _z(Z_NG)); }" => "{ _fz_wg(_z(Z_NS) + 23, 1, _z(Z_NG) + 1); }" -> "B plain"
# mutant: a_word_of_the_struct_lost src/backend/x86/fn_read.cyr _fz_retcopy "    while (i < n && _z(Z_WHY) == 0) {" => "    while (i + 8 < n && _z(Z_WHY) == 0) {" -> "B plain"
# mutant: a_large_struct_in_registers src/backend/x86/fn_read.cyr _fz_retcopy "        _fz_taint(src, n);\n" => "" -> "B plain"
# mutant: a_table_of_old_places src/backend/x86/fn_write.cyr _fz_pltab "load64(_zb(b) + B_NEW) - to);" => "load64(_zb(b) + B_NEW) - to + 1);" -> "B plain"
# mutant: a_place_nobody_goes_to src/backend/x86/fn_read.cyr _fz_switch "        if (k != last) {" => "        if (k != last && i != 3) {" -> "B plain"
# mutant: xmm_registers_of_the_fn_before src/common/fn_nodes.cyr _fz_alloc "    store64(_fzs + Z_XUSED, 0);\n" => "" -> "V xmm registers cleared"
# mutant: xmm_registers_keep_a_key src/backend/x86/fn_write.cyr _fe_zxmm "    while (x < 16) {" => "    while (x < 0) {" -> "V xmm registers cleared"
# mutant: no_xmm_registers src/backend/x86/fn_write.cyr _fz_xkind "    if ((f & 3) != 2 " => "    if ((f & 3) != 3 " -> "V v_f64"
# mutant: vectors_stay_in_memory src/backend/x86/fn_read.cyr _fz_ins "{ n = _fz_vecslot(w, _z(Z_G_DP)); }" => "{ n = 0; }" -> "V v_two"
# mutant: vector_copied_into src/backend/x86/fn_read.cyr _fz_vecslot " && _fz_vover(s, d) == 0) {" => ") {" -> "B plain"
# mutant: all_bytes_of_an_f32 src/backend/x86/fn_write.cyr _fe_st "if (l < 32 || w == 4) { if (l > 15" => "if (w > 3) { if (l > 15" -> "B plain"
# mutant: xmm_over_a_call src/backend/x86/fn_write.cyr _fz_xplace "_z(Z_NCL), s, e) == 1) { k = 10; }" => "_z(Z_NCL), s, e) == 1) { }" -> "B plain"
# mutant: upper_half_of_an_f32 src/backend/x86/fn_write.cyr _fe_gx "        if (w == 0x1997E && d < 32) { return _fe_low32(d & 15, x); }\n" => "" -> "B plain"
# mutant: vectors_that_share_a_place src/backend/x86/fixup.cyr _fz_whole "if (_fz_vfight() == 0) { return 1; }" => "return 1;" -> "B plain"
# mutant: frame_a_slot_short src/backend/x86/fn_write.cyr _fz_frame "            n = (s + 1 + _z(Z_SB)) * 8;" => "            n = (s + _z(Z_SB)) * 8;" -> "B plain"
# mutant: rbp_for_nothing src/backend/x86/fn_read.cyr _fz_lift0 "    store64(_fzs + Z_BARE, 2);" => "    store64(_fzs + Z_BARE, 1);" -> "S frames"
# mutant: stack_arguments_without_rbp src/common/fn_nodes.cyr _fz_met "    elif (_z(Z_BARE) == 2) { store64(_fzs + Z_BARE, 1); }\n" => "" -> "S rsp"
# mutant: shorter_than_a_jump src/backend/x86/fn_write.cyr _fz_emit "    while (_z(Z_O) < 5) { _o1(0x90); }\n" => "" -> "E "
# mutant: a_fixup_over_the_jump src/backend/x86/emit.cyr EFNREDIRECT "{ S64(f, 0 - 1); }" => "{ }" -> "E "
# mutant: a_call_over_the_jump src/backend/x86/emit.cyr EFNREDIRECT "{ S64(_wpjs_base + i * 8, 0 - 1); }" => "{ }" -> "E "
# mutant: a_known_call_behind_the_jump src/backend/x86/emit.cyr EFNREDIRECT "p > old_off && p < old_off + 6" => "p > old_off && p < old_off + 5" -> "E "
# mutant: a_waiting_call_behind_the_jump src/backend/x86/emit.cyr EFNREDIRECT "L64(f) < old_off + 6" => "L64(f) < old_off + 5" -> "E "
# mutant: dead_calls_of_nothing_stay src/backend/x86/fixup.cyr _fx_leaves "    if (o == 0x0B0F) { return 1; }\n" => "" -> "D tests/tcyr/crossos/cli_host_pie_refusal"
# mutant: dead_fns_stay src/backend/x86/fixup.cyr _fx_dead_safe "    if (safe == 0 && _z(Z_RN) > 0) { safe = _fx_leaves(dfoff, dfend); }\n" => "" -> "D "
# mutant: gone_code_names_things src/backend/x86/fn_write.cyr _fz_place "0 - 2 - fi);" => "0 - 1);" -> "N "
# mutant: gone_code_calls_nothing src/backend/common/runtime.cyr _dce_undef_check "        if (coff != 0 - 1) {" => "        if (coff >= 0) {" -> "N a call"
# mutant: gone_code_is_live src/backend/common/runtime.cyr _dce_undef_site "    var host = 0 - 2 - coff;" => "    var host = 0 - 1;" -> "N a call"
# mutant: a_store_in_between src/common/fn_nodes.cyr _fz_late "((0x2019010FFF >> k) & 1)" => "((0x201901CFFF >> k) & 1)" -> "B plain"
# mutant: an_address_of_another_time src/common/fn_nodes.cyr _fz_late "{ if (_fz_reads(q, v) == 1) { return 0; } }" => "{ }" -> "B plain"
# mutant: bytes_below_zero src/backend/x86/fn_write.cyr _fz_cclow "    if (w > 0 && c > 0x8B) {" => "    if (w > 9 && c > 0x8B) {" -> "B plain"
# mutant: constant_of_more_bytes src/backend/x86/fn_write.cyr _fz_ownimm "    if (v < 0 || v >= 1 << n) { return 0; }" => "    if (v < 0 || v >= 2 << n) { return 0; }" -> "B plain"
# mutant: loads_of_two_widths src/backend/x86/fn_write.cyr _fz_ownreg "    if (load64(_zn(d) + N_X) != w) { return 0; }\n" => "" -> "B plain"
# mutant: a_difference_turned_round src/backend/x86/fn_write.cyr _fz_ownld "if (d == 0 && op != FZ_SUB) {" => "if (d == 0) {" -> "B plain"
# mutant: written_before_the_address_is_read src/backend/x86/fn_write.cyr _fe_opmem "{ t = 11; }\n        _o_rl" => "{ }\n        _o_rl" -> "C plain"
# mutant: two_operands_in_r10 src/backend/x86/fn_write.cyr _fe_cmpmem "{ _o_rm(0x8B, 11, r); r = 11; }" => "{ _o_rm(0x8B, 10, r); r = 10; }" -> "B plain"
# mutant: a_byte_behind_the_distance src/backend/x86/fixup.cyr _fx_behind "{ return 1; }" => "{ return 0; }" -> "B plain"
# mutant: a_word_behind_the_distance src/backend/x86/fixup.cyr _fx_behind "if (o == 0xC7 || o == 0x81 || o == 0xF7)" => "if (o == 0xC7)" -> "B plain"
# mutant: index_and_constant src/backend/x86/fn_write.cyr _fz_sumof "(load64(_zn(d) + N_BV) << load64(p + N_SC))" => "load64(_zn(d) + N_BV)" -> "B plain"
# mutant: read_twice_counted_once src/backend/x86/fn_write.cyr _fz_twice "    store64(_zv(v) + V_USES, load64(_zv(v) + V_USES) + 1);\n" => "" -> "B plain"
# mutant: one_of_two_constants src/common/fn_nodes.cyr _fz_const1 "v != load64(_fzs + Z_ORDER + d * 8))" => "v != load64(_fzs + Z_ORDER + d * 8) && v != 9)" -> "B plain"
# mutant: a_constant_at_first src/common/fn_nodes.cyr _fz_const0 " else { _fz_noconst(d); }" => " elif (load64(p + N_OP) != FZ_XOR) { _fz_noconst(d); }" -> "B plain"
# mutant: the_value_of_another_one src/common/fn_nodes.cyr _fz_const1 "{ is = _fz_isconst(v) & _fz_hasval(v); v = load64(_fzs + Z_ORDER + v * 8); }" => "{ v = load64(_fzs + Z_ORDER + v * 8); }" -> "B plain"
# mutant: constants_in_registers src/backend/x86/fixup.cyr _fz_run "if (_fz_consts() == 1) {" => "if (_fz_consts() == 2) {" -> "K "
# mutant: absolute_globals src/backend/x86/fn_write.cyr _fe_ea "{ b = 16; }" => "{ b = 5; }" -> "C size"
# CHANGELOG [6.8.8]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: fn_written: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: fn_written: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: fn_written: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fn_written: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
unset CYRIUS_FZ CYRIUS_FZ_OFF CYRIUS_FZ_CAP CYRIUS_FZ_FROM CYRIUS_FZ_ROOM CYRIUS_RELEASE CYRIUS_DCE CYRIUS_PIE CYRIUS_MACHO
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_AGNOS CYRIUS_REGALLOC_AUTO_CAP CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON
# built <out> <compiler> <source> <env...>
built() {
  _o=$1; _c=$2; _s=$3; shift 3
  env "$@" "$_c" < "$_s" > "$_o" 2> "$_o.e" && [ -s "$_o" ] && chmod +x "$_o"
}
# ran <out of it> <program...>: its exit in rc
ran() { _w=$1; shift; rc=0; timeout 60 "$@" > "$_w" 2> "$_w.e" < /dev/null || rc=$?; }
MODES="A=0 CYRIUS_DCE=1 CYRIUS_PIE=1"
name() { case $1 in A=0) echo plain ;; CYRIUS_DCE=1) echo dce ;; CYRIUS_PIE=1) echo pie ;; CYRIUS_MACHO=1) echo macos ;; esac; }

# ── C: the compiler ──────────────────────────────────────────────────────────────────────────
built "$T/cc" "$CC" src/main.cyr CYRIUS_RELEASE=0 || bad "C: the plain compiler does not build: $(sed -n 1p "$T/cc.e")"
for m in $MODES; do      # (no `=` in a program's name: env would take it for a variable)
  (
    x=$(name $m)
    if ! built "$T/w_$x" "$CC" src/main.cyr "$m" CYRIUS_RELEASE=1; then bad "C $x: it does not build: $(grep -v '^note' "$T/w_$x.e" | sed -n 1p)"
    elif ! built "$T/a_$x" "$T/w_$x" src/main.cyr CYRIUS_RELEASE=0; then bad "C $x: the compiler that the pass wrote builds nothing"
    elif ! cmp -s "$T/a_$x" "$T/cc"; then bad "C $x: the compiler that the pass wrote does not write the plain one"
    elif ! built "$T/b_$x" "$T/w_$x" src/main.cyr "$m" CYRIUS_RELEASE=1 || ! cmp -s "$T/b_$x" "$T/w_$x"; then bad "C $x: with the switch it does not write itself"
    else ok "C $x: it writes the plain compiler, and itself"; fi
    echo "$GATE_FAILS" > "$T/f_$x"
  ) > "$T/r_$(name $m)" 2>&1 &
done
wait
for x in plain dce pie; do
  cat "$T/r_$x"
  if [ "$(cat "$T/f_$x" 2>/dev/null)" = 0 ]; then GATE_ROWS=$((GATE_ROWS + 1)); else GATE_FAILS=$((GATE_FAILS + 1)); fi
done
n=$(wc -c < "$T/w_plain"); d=$(wc -c < "$T/cc")
if [ "$n" -gt 1000000 ] && [ $((n * 100)) -le $((d * 72)) ]; then ok "C size: $n bytes, $((n * 100 / d)) of 100"; else bad "C size: $n bytes of $d, more than 72 of 100"; fi

# ── B: values ────────────────────────────────────────────────────────────────────────────────
cat > "$T/b.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/slice.cyr"
include "lib/alloc.cyr"
include "lib/simd.cyr"
struct Two { a: i64; b: i64; }
struct Three { a: i64; b: i64; c: i64; }
var g = 0;
var g_w: i64[4] = { 11, 22, 33, 44 };
fn num(v): i64 {
    var b[32]; var i = 31; var m = 0;
    store8(&b + 31, 10);
    if (v < 0) { m = 1; }
    if (v == 0) { i = i - 1; store8(&b + i, 48); }
    while (v != 0) { var d = v % 10; if (d < 0) { d = 0 - d; } i = i - 1; store8(&b + i, 48 + d); v = v / 10; }
    if (m == 1) { i = i - 1; store8(&b + i, 45); }
    syscall(1, 1, &b + i, 32 - i);
    return 0;
}
fn say(s: cstring, n, v): i64 { syscall(1, 1, s, n); return num(v); }
fn o(x): i64 { g = g + 1; return x; }
# flags where two ways meet
fn b_or(a, b, c): i64 { var n = 0; var i = 0; while (i < 9) { if ((a > i && b > i) || c == i) { n = n + 1; } i = i + 1; } return n; }
fn b_value(a, b, c): i64 { var n = 0; while ((a && b) || c) { n = n + 1; if (a > 0) { a = a - 1; } else { c = 0; } } return n; }
fn b_nested(a, b): i64 { var n = 0; var i = 0; while (i < 20) { if (a == i || ((a > i && (b > i || a == 7)) || b == 4)) { n = n * 3 + i; } i = i + 1; } return n; }
# add and sub leave flags that say only whether the result is 0
fn b_wrap(a, b): i64 { var n = 0; if (a + b < 0) { n = 1; } if (a - b < 0) { n = n + 2; } if ((a & b) > 0) { n = n + 4; } if (a + b != 0) { n = n + 8; } return n; }
# the arguments of a call, all at once
fn sub4(a, b, c, d): i64 { return a - b * 10 + c * 100 - d * 1000; }
fn b_ring(a, b, c, d): i64 { var r = sub4(b, c, d, a); r = r + sub4(d, c, b, a) * 3; return r + sub4(b, a, d, c); }
fn eight(a, b, c, d, e, f, k, l): i64 { return a + b * 2 + c * 3 + d * 4 + e * 5 + f * 6 + k * 7 + l * 8; }
fn nine(a, b, c, d, e, f, k, l, m): i64 { return eight(a, b, c, d, e, f, k, l) * 10 + m; }
fn b_wide(x): i64 { return nine(x, o(x + 1), 3, eight(1, 2, x, 4, 5, 6, o(7), 8), 5, x * x, 7, o(x) - 1, 9) + eight(x, x, x, x, x, x, x, x); }
# a tail call in a loop: its arguments are in place before the jump that chooses
fn b_tail(a, n): i64 { while (n > 0) { if (a > 20) { return sub4(n, a, a - 1, 2); } a = a + n; n = n - 1; } return a; }
fn b_deep(n, s): i64 { if (n == 0) { return s; } return b_deep(n - 1, s + n); }
# a second result, and a struct of two and of three words
fn pair(x): (i64, i64) { return (x + 1, x * 7); }
fn hand(x): (i64, i64) { if (x > 3) { return pair(x); } return (o(x), x - 9); }
fn b_pair(x): i64 { var a, b = hand(x); var c, d = hand(x + 3); return a * 1000 + b * 100 + c * 10 + d; }
fn mk2(x): Two { var t = Two { x, x + 5 }; return t; }
fn b_two(x): i64 { var t = mk2(x); var u = mk2(t.b); u.a = u.a + t.a; return u.a * 100 + u.b; }
fn sum3(t: Three): i64 { t.a = t.a + 1; return t.a * 100 + t.b * 10 + t.c; }
fn b_three(x): i64 { var t = Three { x, 2, 3 }; return sum3(t) + sum3(t); }
# divisions and shifts
fn b_div(a, b): i64 { return a / 8 + a % 8 * 10 + a / b * 100 + a % b * 1000 + (0 - a) / 4 * 7 + (0 - a) % 4 * 11; }
fn b_odd(a): i64 { var n = 0; while (a != 1) { if (a % 2 == 0) { a = a / 2; } else { a = 3 * a + 1; } n = n + 1; } return n; }
fn b_shift(a, k): i64 { var c = k + 1; var d = a << c; var e = a >> k; return (d ^ e) + ((0 - a) >> 60) + (k << k) + (c << a); }
fn b_high(a, b): i64 { return mulh64(a, b) + a * b; }
# globals: loaded, stored, a constant stored, by their address, in each width
var g8: u8 = 0; var g16: u16 = 0; var g32: i32 = 0; var g64 = 0;
fn b_globals(x): i64 { g8 = x; g16 = 0 - 1; g32 = 0 - 7; g64 = x * 3; g64 = g64 + g8; var p = &g64; store64(p, load64(p) + 1); g64 = g64 + load64(&g_w + 8) + g_w[x & 3]; return g64 * 1000 + g16 + g32; }
fn b_text(i): i64 { return load8("pass" + i) * 1000 + load8("pass"); }
# more locals than registers, and slots past the ones that the pass follows
fn b_many(x): i64 {
    var a = x; var b = a + 1; var c = b * 2; var d = c - 3; var e = d ^ a; var f = e + b; var h = f * 3; var i = h - c; var j = i + 9; var k = j ^ 5; var l = k + a; var m = l - 2;
    var n = 0;
    while (n < 3) { a = a + o(b); b = b ^ c; c = c + d; d = d - e; e = e + f; f = f ^ h; h = h + i; i = i + o(j); j = j ^ k; k = k + l; l = l - m; m = m + n; n = n + 1; }
    return a + b * 2 + c * 3 + d * 4 + e * 5 + f * 6 + h * 7 + i * 8 + j * 9 + k * 10 + l * 11 + m * 12;
}
# five values over two calls that take every register themselves, and values beside a shift by a variable
fn b_keep(x): i64 { var a = x + 1; var b = x * 2; var c = x - 3; var d = x ^ 9; var e = b_many(x); e = e + b_many(a) * 3; return a * 1000 + b * 100 + c * 10 + d + e; }
fn b_beside(a, k): i64 { var n = 0; var i = 0; while (i < 4) { n = n + (a + 1) * ((a + 2) << k) + (a + 3) * ((a + 4) >> i) - (n ^ (k << a)); i = i + 1; } return n; }
fn b_far(x): i64 { var w[2400]; var i = 0; while (i < 300) { store64(&w + i * 8, i * x); i = i + 1; } var s = 0; while (i > 0) { i = i - 1; s = s + load64(&w + i * 8); } return s; }
# system calls: six arguments, and an answer below 0
fn b_sys(n): i64 { var p = syscall(9, 0, n, 3, MAP_PRIVATE | MAP_ANONYMOUS, 0 - 1, 0); store64(p + n - 8, 77); var r = load64(p + n - 8); syscall(11, p, n); return r + syscall(3, 0 - 1); }
# floats beside words
fn b_float(x: f64, n): i64 { var s: f64 = 0.5; var i = 0; while (i < n) { s = s + x * f64_from(i); if (s > 100.0) { s = s - 100.0; } i = i + 1; } return f64_to(s * 100.0) + n; }
# code behind an `if` with a `return` in both arms; a value pushed over a call
fn b_arms(a): i64 { if (a > 3) { return a * 2; } else { return a - 1; } return 703; }
fn b_over(a): i64 { return a * 3 + (o(a) - (o(2) + a * (o(4) - a))); }
# a `: f64` fn has its value in rax too: handed on by a call that is no jump, for a frame address was taken, and read there
struct Rec { n: i64; d: f64; }
var g_f: f64[2] = { 6.25, 0.5 };
fn half(p: *Rec): f64 { return p.d; }
fn at(p): f64 { return f64_from(load64(p)); }
fn item(i): f64 { return g_f[i]; }
fn back(x): f64 { var r = Rec { x, 2.5 }; if (at(&r) > 5.0) { return half(&r); } return item(0); }
fn b_back(x): i64 { var r = Rec { x, 0.75 }; var fp = &half; return f64_to((back(x) + back(9)) * 100.0) + (callptr(fp, &r) >> 52); }
# a call's three results handed on, where rsi and rdi are taken and a value crosses a division
fn three(a, b): (i64, i64, i64) { return (a, b, a + b); }
fn thirds(c, d, b, a): (i64, i64, i64) {
    if (a == 1) { return (three(b, c)); }
    var i = 0; var t = 0;
    while (i < d) { t = t + i * c; i = i + 1; }
    var m = (if (c > 4) { c } else { d }) + (t / d);
    return three(m, t);
}
fn b_third(x): i64 { var a, b, c = thirds(30, 4, x, 1); var d, e, f = thirds(30, 4, x, 2); return a + b * 10 + c * 100 + d * 1000 + e * 10000 + f * 100000; }
# a replayed `#inline` body has its slot from the one before it, while an address or an index made from that one waits
var g_a: i64[32]; var g_i = 0;
#inline
fn past(p, k): i64 { g_i = p; return p + k; }
#inline
fn plus3(x): i64 { g_i = x; return x + 3; }
fn b_slots(i, j): i64 {
    for k in 0..32 { g_a[k] = k * k + 5; }
    store64(past(&g_a + i * 8, 8), load64(past(&g_a + j * 8, 16)) + 1);
    g_a[plus3(i * 2)] = plus3(j * 2);
    return g_a[i + 1] * 1000 + g_a[i * 2 + 3];
}
# a fn that wipes clears rdx and r8 at its end, but not the other results of a call whose first one is made an f64 on the way
fn h_two(x): (f32, i64) { var y: f32 = 1.5; return (y, x * 7); }
fn h_three(x): (f32, i64, i64) { var y: f32 = 2.5; return (y, x * 7, x * 9); }
fn h_wide(x): (f64, i64) { return (3.25, x * 11); }
fn wipe2(x): (f64, i64) { var k = x * 3; g_i = k; k = 0; return h_two(x); }
fn wipe3(x): (f64, i64, i64) { var k = x * 3; g_i = k; k = 0; return h_three(x); }
fn wipe1(x): f64 { var k = x * 3; g_i = k; k = 0; return (h_wide(x)); }
fn b_wiped(x): i64 { var a, b = wipe2(x); var c, d, e = wipe3(x); var f, h = wipe1(x); return f64_to((a + c + f) * 4.0) + b * 100 + d * 10000 + e * 1000000 + load64(&h) * 100000000; }   # (h is typed as f is)
# the results of a call that is the end of an `#inline` body's arm, asked for where its arms meet
#inline
fn pick2(x): Two { if (x > 3) { return mk2(x); } return mk2(x + 10); }
#inline
fn pick3(x): (i64, i64, i64) { if (x > 3) { return three(x, 1); } return three(x, 2); }
fn meet2(x, y, z): i64 { var t = pick2(x); return t.a * 100 + t.b + y - z; }
fn meet3(x, y, z, u, v): i64 { var a, b, c = pick3(x); return a * 100 + b * 10 + c + y - z + u - v; }
fn b_meet(x): i64 { return meet2(x, 6, 6) + meet2(x - 4, 7, 7) * 10000 + (meet3(x, 6, 6, 9, 9) + meet3(x - 4, 7, 7, 8, 8) * 1000) * 100000000; }
# a slice's index waits in r8 for the length, and the call that stops the program comes back to nobody: indexes that are
# constants, loaded, called for, beside values that are pushed; an element's place asked for before its value; a wiped local
fn s_sum(p, n): i64 { var s: [u8] = 0; slice_set(&s, p, n); var t = 0; var i = 0; while (i < n) { t = t * 3 + s[i]; i = i + 1; } return t; }
fn s_fill(p, n, a, b, c): i64 { var s: [i64] = 0; slice_set(&s, p, n); for i in 0..n { s[i] = i * a + b; } s[1] = s[2] + s[n - 1] * c; return s[0] + s[1] * 10 + a - c; }
fn s_beside(p, n, x): i64 { var s: [i64] = 0; slice_set(&s, p, n); return x * 7 + (s[s[0] - 3] - (x + s[o(1)])) * 2 + sub4(s[x], s[1], x, s[s[x - 1] - s[x - 1]]); }
fn s_wipe(p, n): i64 { var s: [u16] = 0; slice_set(&s, p, n); var k = s[1] * 3; g_i = k; k = 0; return s[0] + k; }
fn b_slice(x): i64 { var b: i64[8]; var r = s_fill(&b, 8, x, 3, 2) + s_sum(&b, 20) * 1000; return r + s_beside(&b, 8, 2) + s_wipe(&b, 4) * 100000000000000; }
# three results: on every way out, taken in a loop, over a call, beside a fifth parameter, changed on the way, one an f32
fn t_arms(a): i64 { if (a > 6) { return (1, 2, a); } if (a == 2) { return three(a, 9); } if (a > 3) { var x, y, z = three(a, a); return (z, x, y + 1); } return (a, 5, 6); }
fn t_five(a, b, c, d, e): i64 { var x, y, z = t_arms(a); var u, v, w = t_arms(b + x); return (x * e + u, y + d * v, z + c + w * e); }
fn t_f32(x): (i64, i64, f64) { return (x, x + 1, 0.75); }
fn t_hand(x): (i64, i64, f32) { return t_f32(x * 2); }
fn t_late(a, b): i64 { var x, y, z = three(a, b); return ((z * z + z) ^ y) * y * z - x + a * b; }
# (the first result, that nobody reads, is stored all the same, for it wipes a: not where the second one waits)
fn t_drop(x, b, a): i64 { a, b = pair(x); return b; }
fn b_results(x): i64 { var t = t_late(x, 9) + t_drop(x, 0, 0); for i in 0..9 { var a, b, c = t_five(i, x, 3, 4, 5); t = t * 7 + a + b * 10 + c * 100; } var d, e, f = t_hand(x); return t * 100 + d + e + f; }
# 32 bits of a value: kept, stored, asked for, of locals in registers and in the frame
fn b_mask(x): i64 {
    var a = x * 0x100000003; var b = a * 7; var c = b ^ a; var d = c * 5; var e = d + b; var f = e * 3; var h = f - c; var i = h * 9; var j = i ^ d; var k = j * 11; var l = k + e; var m = l * 13; var n = 0; var t = 0;
    while (n < 6) {
        a = (a * 5 + b) & 0xFFFFFFFF; b = (b ^ c) & 0xFFFFFFFF; c = c + (d & 0xFFFFFFFF); d = (d - e) & 0xFFFFFFFF; e = e * 3 + (f & 0xFFFFFFFF); f = (f + h) & 0xFFFFFFFF; h = h ^ i; i = (i * 7) & 0xFFFFFFFF; j = j + k; k = (k ^ l) & 0xFFFFFFFF; l = l + m; m = (m * 3) & 0xFFFFFFFF;
        if ((a & 0xFFFFFFFF) == 0) { t = t + 1; } if (((l << 32) & 0xFFFFFFFF) == 0) { t = t + 2; } if ((c & 0xFFFFFFFF) != 0) { t = t + 4; }
        store32(&g_w + 24, c); t = t + load32(&g_w + 24) - (c & 0xFFFFFFFF); n = n + 1;
    }
    return ((a ^ b ^ c ^ d) + (e ^ f ^ h ^ i) * 3 + (j ^ k ^ l ^ m) * 7 + t) & 0xFFFFFFFFFFFF;
}
# vector loops over memory and the lanes behind the last whole register, each width; a count known when it runs
var v_a: i64[8]; var v_b: i64[8]; var v_r: i64[8]; var v_t = 0;
fn v_set(): i64 { for i in 0..64 { store8(&v_a + i, i * 7 + 3); store8(&v_b + i, i * 13 + 5); store8(&v_r + i, 0); } return 0; }
fn v_sum(w): i64 { for i in 0..8 { v_t = v_t * 31 + v_r[i] + w; } v_set(); return 0; }
fn v_ints(n, k): i64 {
    v_set();
    iv_add(&v_r, &v_a, &v_b, n * 4, 1); v_sum(1); iv_sub(&v_r, &v_a, &v_b, n * 2, 2); v_sum(2); iv_mul(&v_r, &v_a, &v_b, n + 1, 4); v_sum(3); iv_mul(&v_r, &v_a, &v_b, n, 8); v_sum(4);
    iv_mul(&v_r, &v_a, &v_b, n * 3, 2); v_sum(5); iv_xor(&v_r, &v_a, &v_b, n + 9, 1); v_sum(6); iv_and(&v_r, &v_a, &v_b, n + 3, 4); v_sum(7); iv_or(&v_r, &v_a, &v_b, n, 8); v_sum(8);
    iv_shl(&v_r, &v_a, k, n * 5, 1); v_sum(9); iv_shr(&v_r, &v_a, k, n * 5, 1); v_sum(10); iv_shl(&v_r, &v_a, k, n + 6, 2); v_sum(11); iv_shr(&v_r, &v_a, k, n + 2, 4); v_sum(12); iv_shr(&v_r, &v_a, k, n, 8); v_sum(13);
    iv_tbl8(&v_r, &v_b, &v_a, n * 7); v_sum(14); v_t = v_t * 31 + iv_dp8(&v_a, &v_b, n * 7);
    return v_t;
}
fn v_floats(n): i64 {
    var a: f64[9]; var b: f64[9]; var r: f64[9]; var x: f32[9]; var y: f32[9]; var z: f32[9]; var s: f64 = 0.0;
    for i in 0..9 { a[i] = f64_from(i * 3 + 1); b[i] = f64_from(20 - i); r[i] = 0.0; x[i] = f32_from(f64_from(i + 2)); y[i] = f32_from(f64_from(9 - i)); z[i] = f32_from(0.0); }
    f64v_add(&r, &a, &b, n); s += f64v_dot(&r, &a, n); f64v_fmadd(&r, &a, &b, &r, n); s += r[n - 1]; f64v_scale(&r, &r, 0.5, n); s += r[0]; f64v_axpy(&r, &a, 2.0, n); s += r[n - 1];
    f64v_sqrt(&r, &r, 1); f32v_mul(&z, &x, &y, n); s += f32_to(z[n - 1]); s += f32_to(f32v_dot(&z, &x, n));
    if (a[n] > s) { s = 0.0; } if (s < b[0]) { s = 1.0; }
    return f64_to(s * 4.0) * 1000 + f64_to(f64_exp(0.0) * 100.0 + f64_log2(8.0) * 10.0 + f64_ln(1.0) + a[2] / b[0] * 20.0);
}
fn b_vecs(x): i64 { return v_ints(x, 3) + v_ints(x - 1, 1) * 7 + v_floats(x + 2) * 11 + v_floats(x); }
# the table of a `switch`: in a loop, two of them, with gaps and a default, one that nobody comes to, a value over it; and a
# struct of three bytes
struct Odd { a: u8; b: u8; c: u8; }
fn t_vm(n): i64 {
    var acc = 1; var pc = 0; var i = 0; var s: f64 = 0.0;
    while (i < n) {
        switch (pc) { case 3: { acc = acc * 3; pc = 5; } case 4: { acc = acc + 7; pc = 3; } case 5: { acc = acc ^ 0x55; pc = 9; s = s + 1.5; } case 6: { acc = acc - 1; pc = 4; } case 9: { acc = acc & 0xFFFFF; pc = 6; } case 10: { acc = acc + i; pc = 4; } case 11: { acc = 0; pc = 1; } default: { acc = acc + 100; pc = 10; } }
        i = i + 1;
    }
    return acc + f64_to(s);
}
fn t_two(a, b): i64 {
    var t = 0;
    switch (a) { case 0: { t = 1; } case 1: { return b * 3; } case 2: { t = 7; } case 3: { t = 11; } case 4: { t = 13; } case 5: { t = 17; } default: { t = 100; } }
    switch (b & 7) { case 0: { t = t * 2; } case 1: { t = o(t) * 3; } case 2: { t = t * 5; } case 3: { t = t + a; } case 4: { t = t - a; } case 5: { t = t ^ 3; } case 6: { t = t << 2; } case 7: { t = 0 - t; } }
    return t * 10 + a;
}
fn t_dead(a): i64 { if (a > 0) { return a; } else { return 0 - a; } switch (a) { case 0: { a = 1; } case 1: { a = 2; } case 2: { a = 3; } case 3: { a = 4; } case 4: { a = 5; } case 5: { a = 6; } } return a; }
fn t_odd(x): i64 { var p: Odd; p.a = x; p.b = x * 3; p.c = x * 5; var q = p; return q.a + q.b * 256 + q.c * 65536; }
fn b_table(x): i64 { var t = 0; for i in 0..40 { t = t * 3 + t_two(i % 9, i); } return t * 100000 + t_vm(x * 100) + t_dead(x) + t_odd(x); }
# a struct of more than 16 bytes goes to the caller's result pointer: made here, handed on, on two ways, in a loop, of 160
# bytes, with floats, by a fn that wipes or that has a large array, while a value waits; read back through a pointer
struct Six { a: i64; b: f64; c: i64; d: i64; e: f64; f: i64; }
struct Twenty { w: i64[20]; }
struct Nine { a: i64; b: i64; c: i64; d: i64; e: i64; f: i64; h: i64; i: i64; j: i64; }
fn r_three(x, y): Three { var a = x * y; var t: Three; t.a = a; t.b = a + x; t.c = a - y; return t; }
fn r_arms(x): Three { if (x > 3) { return r_three(x, 5); } var t = Three { 1, 2, x }; if (x == 2) { t.b = 9; } return t; }
fn r_loop(x, n): Three { var t = r_three(x, 3); while (n > 0) { t.a = t.a + t.c; t = r_three(t.a & 1023, n); n = n - 1; } return t; }
fn r_six(x: f64, n): Six { var s: Six; s.a = n; s.b = x * 2.0; s.c = n * 7; s.d = o(n); s.e = x + s.b; s.f = s.a - s.c; return s; }
fn r_twenty(x): Twenty { var t: Twenty; for i in 0..20 { t.w[i] = x * i + 1; } return t; }
fn r_nine(x): Nine { var t: Nine; t.a = x; t.b = x + 1; t.c = x * 2; t.d = x - 3; t.e = x ^ 4; t.f = x * 5; t.h = x + 6; t.i = x * 7; t.j = x - 8; return t; }
fn r_wipes(x): Three { var k = x * 77; g_i = k; k = 0; return r_three(x, 2); }
fn r_large(x): Three { var w[1200]; store64(&w + 800, x); return r_three(load64(&w + 800), 4); }
fn b_big(x): i64 {
    var r = sum3(r_three(x, 7)) + sum3(r_arms(x)) * 3 + sum3(r_arms(2)) * 5 + sum3(r_loop(x, 6)) * 7 + sum3(r_wipes(x)) * 11 + sum3(r_large(x)) * 13; var s = r_six(1.25, x); var t = r_twenty(x); var p = &t; var n = r_nine(x); r = r + n.a + n.b * 2 + n.c * 3 + n.d * 4 + n.e * 5 + n.f * 6 + n.h * 7 + n.i * 8 + n.j * 9;
    return r * 1000 + s.a + s.c * 3 + s.d * 5 + s.f * 7 + f64_to(s.b * 100.0 + s.e * 8.0) + t.w[19] * 17 + load64(p + 8) * 19 + load64(p + 72);
}
# locals in xmm registers: more of them than there are, over a call, read as words, made from an f32's 32 bits, wiped; the
# operation that takes its right side where it is
fn x_many(n, x: f64): i64 {
    var a: f64 = x; var b: f64 = a + 1.0; var c: f64 = b * 2.0; var d: f64 = c - 3.0; var e: f64 = d + a; var f: f64 = e + b; var h: f64 = f - c; var i: f64 = h + 5.0; var j: f64 = i - a; var k: f64 = j + d; var l: f64 = k - e; var m: f64 = l + 0.5; var t = 0;
    while (t < n) { var q: f64 = a; a = b + 1.0; b = c - d; c = d + e; d = e - f; e = f + h; f = h - i; h = i + j; i = j - k; j = k + l; k = l - m; l = m + q; m = q + a; if (m > 1000.0) { m = m - 1000.0; } t = t + 1; }
    return f64_to((a + b * 2.0 + c * 3.0 + d * 4.0 + e * 5.0 + f * 6.0 + h * 7.0 + i * 8.0 + j * 9.0 + k * 10.0 + l * 11.0 + m * 12.0) * 2.0);
}
fn x_over(n, x: f64): i64 { var s: f64 = x; var w: f64 = x * 0.5; for i in 0..n { s = s + w; if (i == 3) { g = g + 1; s = s + f64_from(o(i) + x_many(0, 1.5) * 0); } w = w * 2.0; } return f64_to(s * 8.0) + (w >> 52); }
fn x_conv<T>(x: f64): T { var r: T = x; return r; }
fn x_f32(n, x: f32): i64 { var s: f32 = x; var t: f32 = f32_from(0.25); for i in 0..n { var u: f32 = s * t; s = s + u; t = t + x; } var r = load32(&g_w); store32(&g_w, s); r = r + load32(&g_w); store32(&g_w, 11); return r + f64_to(f32_to(t) * 4.0); }
fn x_wiped(x: f64): i64 { var k: f64 = x * 3.0; var j: f64 = k + x; g_i = f64_to(j); k = 0.0; j = 0.0; return g_i; }
fn b_xmm(x): i64 { store64(&g_w + 24, x_conv<f32>(0.1)); return x_many(x * 4, 1.5) * 1000 + x_over(x + 3, 2.5) + x_f32(x, f32_from(1.5)) * 100000 + load64(&g_w + 24) * 7 + x_wiped(f64_from(x)); }
# vectors that are moved whole: their loop, over a call, more than there are registers, two at one place at different times,
# one whose lanes are read as words
fn w_loop(n, a: f64v2, b: f64v2): f64v2 { var s: f64v2 = f64v2_mul(a, b); var i = 0; while (i < n) { var t: f64v2 = f64v2_mul(s, b); s = f64v2_add(s, t); s = f64v2_sub(s, a); if (i == 2) { g = g + x_many(0, 0.5) * 0 + o(1) - 1; } i = i + 1; } return s; }
fn w_wide(n, a: f64v4, b: f64v4): f64v4 { var s: f64v4 = f64v4_add(a, b); var u: f64v4 = b; for i in 0..n { var t: f64v4 = f64v4_mul(s, b); s = f64v4_sub(t, a); u = f64v4_add(u, s); } return f64v4_add(u, s); }
fn w_ints(n, a: i32v4, b: i32v4): i32v4 { var s: i32v4 = a; for i in 0..n { s = i32v4_mul(i32v4_add(s, b), a); s = i32v4_xor(s, b); } return s; }
fn w_many(n, x: f64): i64 {
    var a: f64v2 = f64v2_splat(x); var b: f64v2 = f64v2_add(a, a); var c: f64v2 = f64v2_mul(b, a); var d: f64v2 = f64v2_sub(c, b); var e: f64v2 = f64v2_add(d, c); var f: f64v2 = f64v2_sub(e, a); var h: f64v2 = f64v2_add(f, b); var i: f64v2 = f64v2_sub(h, d); var j: f64v2 = f64v2_add(i, e); var k: f64v2 = f64v2_sub(j, f); var l: f64v2 = f64v2_add(k, a);
    for q in 0..n { var t: f64v2 = a; a = f64v2_sub(b, c); b = f64v2_add(c, d); c = f64v2_sub(d, e); d = f64v2_add(e, f); e = f64v2_sub(f, h); f = f64v2_add(h, i); h = f64v2_sub(i, j); i = f64v2_add(j, k); j = f64v2_sub(k, l); k = f64v2_add(l, t); l = f64v2_sub(t, a); }
    var r: f64v2 = f64v2_add(f64v2_add(f64v2_add(a, b), f64v2_add(c, d)), f64v2_add(f64v2_add(e, f), f64v2_add(h, i))); r = f64v2_add(r, f64v2_mul(f64v2_add(j, k), l)); var lo: f64 = f64v2_lo(r); var hi: f64 = f64v2_hi(r); return f64_to(lo * 3.0 + hi);
}
fn w_places(x: f64): i64 {
    var p: f64v2 = f64v2_make(x, 2.0); var y = f64_to(x) * 9; var q: f64v2 = f64v2_make(0.5, x); var z = y * y; var r: f64v2 = f64v2_mul(p, q); z = z + y;
    var u: f64v2 = f64v2_make(x, x); r = f64v2_add(r, u); var lo: f64 = f64v2_lo(r); var hi: f64 = f64v2_hi(r); return f64_to(lo * 100.0 + hi) + z;
}
fn b_whole(x): i64 {
    var a: f64v2 = w_loop(x + 2, f64v2_make(1.0, 2.0), f64v2_make(3.0, 0.5)); var b: f64v4 = w_wide(x, f64v4_make(1.0, 2.0, 3.0, 4.0), f64v4_make(2.0, 1.0, 0.5, 3.0)); var c: i32v4 = w_ints(x, i32v4_make(3, 5, 7, 9), i32v4_make(11, 13, 17, 19));
    var l: f64 = f64v2_lo(a); var h: f64 = f64v2_hi(a); var o0: f64 = f64v4_lane0(b); var o1: f64 = f64v4_lane1(b); var o2: f64 = f64v4_lane2(b); var o3: f64 = f64v4_lane3(b); var s: f64 = l * 16.0 + h * 64.0 + o0 + o1 * 2.0 + o2 * 4.0 + o3 * 8.0;
    return f64_to(s * 16.0) + w_many(x, 1.5) * 1000 + w_places(3.0) * 1000000 + (i32v4_lane0(c) + i32v4_lane1(c) * 3 + i32v4_lane2(c) * 5 + i32v4_lane3(c) * 7) * 10000000;
}
# a load that the operation does itself: of every operation, beside a register, a constant and one more load, of every width
# and order, of a global by its name; a word that is stored between the load and who reads it, an address whose slot has
# another value by then, and more values than registers
struct Mix { a: i32; b: i32; c: i16; d: i8; e: u8; f: u16; h: u32; }
var l_a: i64[8]; var l_m: Mix = Mix { 0 - 7, 90000, 0 - 300, 0 - 5, 200, 40000, 0xF0000000 };
#inline
fn l_put(k, v): i64 { l_a[k] = v; return v + k; }
#inline
fn l_at(p): i64 { p = p + 8; return load64(p); }
#inline
fn l_mix(x): i64 { x = x ^ 5; return x + 3; }
#inline
fn l_shl(x): i64 { x = x ^ 1; return x << 3; }
fn l_ops(p, x): i64 {
    var r = (x + load64(p)) * 3 + (x - load64(p + 8)) * 5 + (load64(p + 16) - x) * 7 + (x & load64(p + 24)) * 11;
    return r + (load64(p) | x) + (x ^ load64(p + 8)) + x * load64(p + 16) + load64(p + 24) * 12 + load64(p + 24) * 1000 + (x - load64(load64(p + 32))) * 13;
}
fn l_sub(p, x): i64 { var r = x - load64(load64(p) - 16); return r * 5 + x; }
fn l_below(x): i64 { return x - load64(load64(&l_a + 32) - 16); }
fn l_bit(n, c): i64 { return n * 2 + c; }
fn l_bytes(p, x): i64 {
    var n = (load8(p) < 201) + (load8(p) >= 128) * 2 + (load8(p) == 456) * 4 + (load8(p) > 0 - 1) * 8 + (load8(p) < 300) * 16 + (load8(p) < load8(p + 1)) * 32 + (load8(p + 1) != load8(p + 2)) * 64 + (load16(p) > load8(p)) * 128;
    if (load8(p) > 127) { n = l_bit(n, 1); } if (load8(p + 1) <= 5) { n = l_bit(n, 0); } if (load8(p) < x) { n = l_bit(n, 1); } if (load8(p + 2) >= load8(p)) { n = l_bit(n, 0); } if (load8(p + 1) == 0) { n = 0; }
    return n;
}
fn l_mixed(m: *Mix): i64 {
    var n = 1;
    if (m.a < 0) { n = l_bit(n, 1); } if (m.a > 0 - 8) { n = l_bit(n, 0); } if (m.a < m.b) { n = l_bit(n, 1); } if (m.b < 100000) { n = l_bit(n, 1); } if (m.b == 90000) { n = l_bit(n, 0); } if (m.c < 0 - 299) { n = l_bit(n, 1); } if (m.c > 0) { n = 0; }
    if (m.d < 0) { n = l_bit(n, 1); } if (m.d == 251) { n = 0; } if (m.d >= 0 - 5) { n = l_bit(n, 0); } if (m.e > 199) { n = l_bit(n, 1); } if (m.f > 100) { n = l_bit(n, 0); } if (m.f < 40001) { n = l_bit(n, 1); } if (m.f == 127) { n = 0; }
    if (m.h > 5) { n = l_bit(n, 1); } if (m.h < 0xF0000001) { n = l_bit(n, 0); } if (m.h == 0xF0000000) { n = l_bit(n, 1); } if (m.h < 0) { n = 0; } if (m.a == 0xFFFFFFF9) { n = 0; }
    return n;
}
fn l_tests(p, x): i64 { var n = 0; if ((load64(p) & 6) != 0) { n = 1; } if ((load64(p) & x) == 0) { n = n + 2; } if ((x & load64(p + 8)) != 0) { n = n + 4; } if ((load64(p + 8) & 0xFFFFFFFF) != 0) { n = n + 8; } if (x < load64(p)) { n = n + 16; } if (load64(p) <= x) { n = n + 32; } if (load64(p) > load64(p + 8)) { n = n + 64; } return n; }
fn l_names(x): i64 {
    var n = 0; g64 = 5; g8 = 201; g16 = 300; g32 = 0 - 70000;
    if (g64 < 6) { n = 1; } if (g8 == 201) { n = n + 2; } if (g32 < 0 - 69999) { n = n + 4; } if (g16 == 300) { n = n + 8; } g64 = 100000; if (g64 == 100000) { n = n + 16; } if ((g64 & 32) != 0) { n = n + 32; } if (g64 > x) { n = n + 64; }
    g64 = 0 - 3; n = n + g64 * 100 + (x - g64) * 1000 + (g64 - x) * 10000; g64 = x; while (g64 > 3) { g64 = g64 - 1; n = n + 100000; }
    return n + g8 + g16 + g32;
}
fn l_order(p, k): i64 {
    var a = load64(p + 16) + l_put(2, k); var b = load64(p + 16) * 2 - l_put(2, k + 5); var c = load64(p + 16) < l_put(2, 1); l_a[2] = 30;
    return a * 10000 + b * 100 + c * 10 + (l_at(p) + l_mix(k)) * 1000000 + (l_at(p + 8) - l_mix(p - p + 9)) * 100000000 + (l_at(p) ^ l_mix(k)) * 7 + (l_at(p) < l_mix(k)) * 5 + (l_shl(k) + l_mix(k + 1)) * 3;
}
fn l_many(p, x): i64 {
    var a = x; var b = a + 1; var c = b * 2; var d = c - 3; var e = d ^ a; var f = e + b; var h = f * 3; var i = h - c; var j = i + 9; var k = j ^ 5; var l = k + a; var m = l - 2; var n = 0; var q = p + 8; var u = 0; var z = x * 3 - 200;
    while (n < 4) {
        a = a + load64(p); b = b - load64(p + 8); c = load64(p + 16) + c; d = d ^ load64(p + 24); e = e * load64(p); f = f | load64(p + 8); h = h & load64(p + 24); i = load64(p + 8) - i; j = j + k; k = k + l; l = l + m * 3 + 7; m = m + (n << 3) + a;
        if (load64(p) > h) { a = a + 1; } if (i < load64(p + 16)) { b = b + 1; } if ((load64(p + 24) & j) != 0) { c = c + 1; } if (load64(q) < i) { u = u + 1; } if (load64(q) < z) { u = u + 2; } if (z < load64(q)) { u = u + 9; } n = n + 1;
    }
    return a + b * 2 + c * 3 + d * 4 + e * 5 + f * 6 + h * 7 + i * 8 + j * 9 + k * 10 + l * 11 + m * 12 + u;
}
fn b_loads(x): i64 {
    l_a[0] = 12; l_a[1] = 0 - 40; l_a[2] = 30; l_a[3] = 0x7FFF; l_a[4] = &l_a + 24; g_w[0] = 0x05C805C8;
    return l_ops(&l_a, x) + l_bytes(&g_w, 250) * 7 + l_mixed(&l_m) * 1001 + l_tests(&l_a, x) * 3 + l_names(x) + l_order(&l_a, x) + l_many(&l_a, x) + l_sub(&l_a + 32, x) + l_below(x) * 3;
}
# a sum as one instruction: products by 3, 5, 9, shifted parts on either side, one alone, constants in them, a shift too large
fn s_one(a, b): i64 {
    return (3 * a + 1) + (5 * b - 7) * 2 + (a * 9) * 3 + (a + (b << 3) - 16) * 5 + ((a << 2) + b + 100) * 7 + ((a + 5) * 8 + b) * 11 + ((a + a) * 2 + 9) * 13 + (a * 8 + 3) * 17 + (a * 2 + 3) * 19 + ((a << 4) + b) * 23 + ((a + b) * 4 + (b + 1)) * 29 + (b << 2) * 31 + ((a + 0x40000000) * 8 + b) + (a + 0x7FFFFFF0 + b + 0x7FFFFFF0);
}
fn s_keep(a, b): i64 { var t = a * 8; var u = b + 6; var v = t + u + 2; return v * 100 + t * 10 + u + (t + b * 4) * (u + a * 2); }
fn b_sums(x): i64 { var t = 0; for i in 0..6 { t = t * 3 + s_one(i * x, x - i * 7) + s_keep(i - x, i * 5); } return t + s_one(l_at(&l_a), 3); }
# a local that is one constant all the time, in loops: a bound, a factor, a mask, a divisor; two constants, and a parameter
fn c_loop(x, k): i64 {
    var n = 40; var w = 8; var mask = 0xFFFFFFFF; var small = 63; var big = 0x123456789AB; var two = 5; var t = 0;
    for i in 0..n { t = (t * 31 + i * w + (x & small)) & mask; if (i == small) { t = 0; } t = t ^ (big >> w); if (i % w == 3) { two = 9; } t = t + two * i; if (i > 30) { k = 7; } t = t + k + i / w; w = 8; }
    return t;
}
fn c_chain(x): i64 { var a = 6; var t = 0; while (t < 90) { var b = a; for i in 0..b { t = t + b * x + i; } if (t > 50) { a = 9; } } return t; }
fn c_late(x): i64 { var t = 0; var i = 0; var c = 0; while (i < 9) { if (i > 2) { t = t + c * x; } c = 11; i = i + 1; if (i == 7) { c = 0 - 2; } } return t; }
fn c_mix(x): i64 { var h = 7; for i in 0..5 { h = h ^ (x + i * 9); } return h; }
fn b_const(x): i64 { return c_loop(x, 1) * 100 + c_late(x) + c_chain(x - 36) * 1000 + c_mix(x); }
# a vector that is stored whole and then copied into, a word at a time
fn w_into(p: f64v2, q: f64v2): f64v2 { var a: f64v2; f64v_add(&a, &p, &q, 2); a = p; f64v_add(&a, &a, &q, 2); return a; }
fn w_last(p: f64v2, q: f64v2): f64v2 { var a: f64v2; f64v_add(&a, &p, &q, 2); a = q; return a; }
fn b_copied(): i64 {
    var p: f64v2 = f64v2_make(1.0, 2.0); var q: f64v2 = f64v2_make(4.0, 8.0); var a: f64v2 = w_into(p, q); var b: f64v2 = w_last(p, q);
    var al: f64 = f64v2_lo(a); var ah: f64 = f64v2_hi(a); var bl: f64 = f64v2_lo(b); var bh: f64 = f64v2_hi(b);
    return f64_to(al * 10000.0 + ah * 1000.0 + bl * 10.0 + bh);
}
# all eight bytes of an f32 local that has an xmm register
fn b_eight(d: f64, n): i64 { var x: f32 = f32_from(d); for i in 0..n { x = x + x; } store64(&g_w + 16, x); return load64(&g_w + 16); }
fn main(): i64 {
    say("or ", 3, b_or(5, 3, 7)); say("value ", 6, b_value(4, 1, 1) * 10 + b_value(0, 3, 0)); say("nested ", 7, b_nested(7, 5) + b_nested(3, 4));
    say("wrap ", 5, b_wrap(0x7FFFFFFFFFFFFFFF, 1) * 100 + b_wrap(5, 0 - 5) * 10 + b_wrap(3, 9));
    say("ring ", 5, b_ring(1, 2, 3, 4)); say("wide ", 5, b_wide(4)); say("tail ", 5, b_tail(3, 9)); say("deep ", 5, b_deep(100000, 1));
    say("pair ", 5, b_pair(2)); say("two ", 4, b_two(4)); say("three ", 6, b_three(6));
    say("div ", 4, b_div(29, 6) - b_div(0 - 29, 7)); say("odd ", 4, b_odd(27)); say("shift ", 6, b_shift(77, 5)); say("high ", 5, b_high(0x123456789ABCDEF, 0 - 0x1000001));
    say("globals ", 8, b_globals(201)); say("text ", 5, b_text(2)); say("many ", 5, b_many(5)); say("keep ", 5, b_keep(8)); say("beside ", 7, b_beside(9, 5)); say("far ", 4, b_far(7)); say("sys ", 4, b_sys(8192));
    say("float ", 6, b_float(1.25, 40)); say("arms ", 5, b_arms(7) * 10 + b_arms(2)); say("over ", 5, b_over(5)); say("back ", 5, b_back(3)); say("third ", 6, b_third(20)); say("slots ", 6, b_slots(4, 9)); say("wiped ", 6, b_wiped(5)); say("slice ", 6, b_slice(4)); say("mask ", 5, b_mask(41)); say("vecs ", 5, b_vecs(3)); say("xmm ", 4, b_xmm(5)); say("big ", 4, b_big(6)); say("table ", 6, b_table(7)); say("whole ", 6, b_whole(5)); say("results ", 8, b_results(4)); say("meet ", 5, b_meet(5)); say("loads ", 6, b_loads(21)); say("sums ", 5, b_sums(9)); say("const ", 6, b_const(37)); say("copied ", 7, b_copied()); say("eight ", 6, b_eight(0.125, 2)); say("calls ", 6, g);
    return 0;
}
syscall(60, main());
CYR
cat > "$T/want" <<'WANT'
or 4
value 50
nested 871697726
wrap 1354
ring -5714
wide 10603
tail 336
deep 5000050001
pair 1395
two 1314
three 1446
div 6786
odd 111
shift 54257
high -7460683158682411846
globals 914528
text 115112
many 5662
keep 47151
beside 1996
far 313950
sys 68
float 7590
arms 141
over 23
back 1897
third 27380320
slots 127021
wiped 5545353529
slice 303499716426086
mask 98041424807692
vecs 5237738168690576660
xmm 114750317248288
big 249005333
table -474610217332735701
whole 145482155638064
results 92921525739429
meet 12351611160510
loads 1548292987
sums 4702989642270
const 457839053011
copied 60048
eight 1056964608
calls 33
WANT
values() {      # <row> <out> <program...>
  _r=$1; _p=$2; shift 2
  ran "$_p" "$@"
  if [ "$rc" -eq 0 ] && cmp -s "$_p" "$T/want"; then ok "B $_r: $(wc -l < "$_p") values"
  else bad "B $_r: exit $rc; got and want: $(diff "$_p" "$T/want" | sed -n 's/^[<>] //p' | tr '\n' ',' | cut -c1-200)"; fi
}
if built "$T/b0" "$CC" "$T/b.cyr" A=0; then values "the default build" "$T/b0.o" "$T/b0"; else bad "B the default build does not compile: $(grep -m1 error "$T/b0.e")"; fi
for m in $MODES; do
  if built "$T/b1" "$CC" "$T/b.cyr" "$m" CYRIUS_RELEASE=1; then values "$(name $m)" "$T/b1.o" "$T/b1"; else bad "B $(name $m): it does not compile: $(grep -m1 error "$T/b1.e")"; fi
done
if ! built "$T/dxr" "$CC" tests/fixtures/darwin_x86_run.cyr A=0; then bad "B macos: tests/fixtures/darwin_x86_run.cyr does not compile"
elif ! built "$T/bm" "$CC" "$T/b.cyr" CYRIUS_MACHO=1 CYRIUS_RELEASE=1; then bad "B macos: it does not compile: $(grep -m1 error "$T/bm.e")"
else values macos "$T/bm.o" "$T/dxr" "$T/bm"; fi

# ── A, X: asm, #naked, and what must still stop ──────────────────────────────────────────────
cat > "$T/x.cyr" <<'CYR'
include "lib/syscalls.cyr"
var g = 0;
#inline fn k(): i64 { return 42; }
fn three(x): i64 { g = g + 1; return x * 3 + 1; }
fn a_const(): i64 { var r = 0; k(); asm { 0x48; 0x89; 0x45; 0xF8; } return r; }            # mov [rbp-8], rax
fn a_call(x): i64 { var r = 0; three(x); asm { 0x48; 0x89; 0x45; 0xF0; } return r; }       # mov [rbp-16], rax
fn a_load(a, b): i64 { asm { param_load(rax, 1); } }
fn a_end(): i64 { asm { 0xB8; 0x07; 0x00; 0x00; 0x00; } }                                  # mov eax, 7
#naked
fn a_last(a, b, c): i64 { asm { 0xC3; } }
#naked
fn a_first(a, b): i64 { asm { 0x48; 0x89; 0xF8; 0xC3; } }                                  # mov rax, rdi
fn a_naked(x, y): i64 { return a_last(x, y, x * 2) + a_first(y, x) * 100; }
fn a_tail(x): i64 { var y = three(x); return a_last(1, 2, y); }
fn a_uses(x): i64 { return a_const() + a_call(x) * 100 + a_load(x, x + 1) * 10000 + a_end() * 1000000; }
fn t_load(p): i64 { var v = load64(p); return 5; }
fn t_rem(a, b): i64 { var r = a % b; return 5; }
fn t_div(a, b): i64 { var r = a / b; return 5; }
fn t_slice(p, i): i64 { var s: [i64] = 0; store64(&s, p); store64(&s + 8, 5); return s[i]; }
fn _slice_bounds_trap(): i64 { asm { 0x48; 0x89; 0xE8; 0x83; 0xE0; 0x0F; 0x48; 0x8D; 0xB8; 0x4D; 0x00; 0x00; 0x00; 0xB8; 0x3C; 0x00; 0x00; 0x00; 0x0F; 0x05; } }   # exit(77 + rbp & 15)
fn main(): i64 {
    if (what > 3) { var b: i64[8]; b[5] = 9; b[4] = 3; if (what == 4) { return t_slice(&b, 4) - 3; } if (what == 5) { return t_slice(&b, 5); } return t_slice(&b, 0 - 1); }
    if (what == 0) { if (a_uses(3) != 7041042) { return 1; } if (a_naked(4, 9) != 908) { return 2; } if (a_tail(5) != 16) { return 3; } return 0; }
    if (what == 1) { return t_load(g); }
    if (what == 2) { return t_rem(7, g); }
    return t_div(7, g);
}
syscall(60, main());
CYR
stops() {      # <what> <exit> <row>
  { echo "var what = $1;"; cat "$T/x.cyr"; } > "$T/x1.cyr"
  _g=""
  for m in $MODES; do
    if built "$T/x1" "$CC" "$T/x1.cyr" "$m" CYRIUS_RELEASE=1; then ran "$T/x1.o" "$T/x1"; else rc="no program"; fi
    [ "$rc" = "$2" ] || _g="$_g $(name $m) ends with $rc,"
  done
  if [ -z "$_g" ]; then ok "$3: exit $2"; else bad "$3:$_g not with $2"; fi
}
stops 0 0 "A asm and #naked beside fns that the pass wrote"
{ stops 1 139 "X a load that nobody reads"
  stops 2 136 "X a remainder that nobody reads"
  stops 3 136 "X a quotient that nobody reads"
  stops 4 0 "X a slice's last element"
  stops 5 77 "X a slice's index at the length"
  stops 6 77 "X a slice's index below 0"; } 2> /dev/null

# ── G: a temporary whose slots were given back ────────────────────────────────────────────────
cat > "$T/g.cyr" <<'CYR'
include "lib/syscalls.cyr"
struct Three { a: i64; b: i64; c: i64; }
var g = 0;
var g_t: Three = Three { 5, 6, 7 };
fn show(t: Three, k): i64 { return t.a * 100 + t.b * 10 + t.c; }
fn change(x): i64 { g_t.b = x; return x; }
fn dirt(x): i64 { var w[1000]; var i = 0; while (i < 125) { store64(&w + i * 8, x); i = i + 1; } return 0; }
#inline
fn larger(a, b): i64 { if (a > b) { return a; } return b * 2; }
#inline
fn three_of(a, b): i64 { var p = a * 2; var q = a ^ b; var r = a - b; g = p; g = q; g = r; return a + b; }
fn given_back(x, y): i64 { return larger(y, show(g_t, change(x))) * 3 + three_of(x, y); }
fn main(): i64 { dirt(1000); if (given_back(1, 2) == 3405) { return 0; } return 1; }
syscall(60, main());
CYR
_g=""
if built "$T/g1" "$CC" "$T/g.cyr" A=0; then ran "$T/g1.o" "$T/g1"; else rc="no program"; fi
[ "$rc" = 0 ] || _g=" the default build ends with $rc,"
for m in $MODES; do
  if built "$T/g1" "$CC" "$T/g.cyr" "$m" CYRIUS_RELEASE=1; then ran "$T/g1.o" "$T/g1"; else rc="no program"; fi
  [ "$rc" = 0 ] || _g="$_g $(name $m) ends with $rc,"
done
if [ -z "$_g" ]; then ok "G a struct copied for a call in an \`#inline\` call's arguments"; else bad "G a struct copied for a call in an \`#inline\` call's arguments:$_g not with 0"; fi

# ── S: the frame ──────────────────────────────────────────────────────────────────────────────
# `al` answers how far its frame is from a multiple of 16; every caller has another number of values over its calls, of
# places in the frame and of arguments on the stack. `raw`, which has no frame of its own, answers rsp mod 16 at its call.
cat > "$T/s.cyr" <<'CYR'
include "lib/syscalls.cyr"
struct Three { a: i64; b: i64; c: i64; }
fn al(x): i64 { asm { 0x48; 0x89; 0xE8; 0x83; 0xE0; 0x0F; 0x48; 0x01; 0xF8; } }                  # rbp & 15, + rdi
#naked
fn raw(): i64 { asm { 0x48; 0x89; 0xE0; 0x83; 0xE0; 0x0F; 0xC3; } }                               # rsp & 15
fn leaf(a, b): i64 { return a * 3 + b; }
fn s_none(): i64 { return al(0) + raw(); }
fn s_one(a): i64 { return al(a) + a + raw(); }
fn s_two(a, b): i64 { return al(a) + al(b) + a * b + raw(); }
fn s_three(a, b, c): i64 { return al(a) + al(b) + al(c) + a * b * c + raw(); }
fn s_four(a, b, c, d): i64 { return al(a) + al(b) + al(c) + al(d) + a * b * c * d + raw(); }
fn s_five(a, b, c, d, e): i64 { return al(a) + al(b) + al(c) + al(d) + al(e) + a * b * c * d * e + raw(); }
fn s_more(a, b, c, d, e, f): i64 { return al(a) + al(b) + al(c) + al(d) + al(e) + al(f) + a * b * c * d * e * f + al(a + f) + raw(); }
fn s_stack(a, b, c, d, e, f, k): i64 { return al(k) + a + b + c + d + e + f + k + raw(); }
fn s_seventh(a, b, c, d, e, f, k): i64 { return al(k) + a; }
fn s_eight(a, b, c, d, e, f, k, l): i64 { return al(k) * al(l) + a - b + c - d + e - f + k + l + raw(); }
fn s_mem(a): i64 { var t = Three { a, a + 1, a + 2 }; var p = &t; store64(p + 8, al(a)); return t.a + t.b * 10 + t.c * 100 + raw(); }
fn s_leaves(a, b, c, d, e, f, k): i64 { return leaf(a, leaf(b, leaf(c, d))) - leaf(e, f) * k; }
fn k_bound(x): i64 { var n = 40; var w = 8; var t = x; for i in 0..n { t = t + leaf(i, w); } return t; }
fn s_tail(a, b): i64 { if (a > 9) { return s_three(a, b, 2); } return s_more(a, b, a, b, 1, 2); }
fn main(): i64 {
    var r = s_none() + s_one(3) + s_two(2, 5) + s_three(1, 2, 3) + s_four(1, 2, 3, 4) + s_five(1, 2, 3, 4, 5) + s_more(1, 2, 3, 4, 5, 6);
    r = r + s_stack(1, 2, 3, 4, 5, 6, 7) + s_seventh(1, 2, 3, 4, 5, 6, 9) + s_eight(1, 2, 3, 4, 5, 6, 7, 8) + s_mem(5) + s_leaves(1, 2, 3, 4, 5, 6, 7) + s_tail(3, 4) + s_tail(11, 4);
    if (r != WANT) { return 1; }
    return 0;
}
syscall(60, main());
CYR
# plain: raw is 8 at each of the calls, for the return address is pushed there
want=$(( (0+8) + (3+3+8) + (2+5+10+8) + (6+6+8) + (10+24+8) + (15+120+8) + (21+720+7+8) + (7+28+8) + (9+1) + (56-3+15+8) + (5+5*10+7*100+8) + (3+(6+13)-(15+6)*7) + (3+4+3+4+1+2+3*4*3*4*2+5+8) + (11+4+2+88+8) ))
sed "s/WANT/$want/" "$T/s.cyr" > "$T/s1.cyr"
_g=""
if built "$T/s1" "$CC" "$T/s1.cyr" A=0; then ran "$T/s1.o" "$T/s1"; else rc="no program"; fi
[ "$rc" = 0 ] || _g=" the default build ends with $rc,"
for m in $MODES; do
  if built "$T/s1" "$CC" "$T/s1.cyr" "$m" CYRIUS_RELEASE=1; then ran "$T/s1.o" "$T/s1"; else rc="no program"; fi
  [ "$rc" = 0 ] || _g="$_g $(name $m) ends with $rc,"
done
if [ -z "$_g" ]; then ok "S rsp is a multiple of 16 at each call, whatever the caller pushed"; else bad "S rsp is no multiple of 16 at a call, or a value is lost:$_g not with 0"; fi
# begins <fn>: the first bytes of it, in hex (the image is mapped at 0x400000, code first)
CYRIUS_RELEASE=1 CYRIUS_SYMS="$T/s.syms" "$CC" < "$T/s1.cyr" 2> /dev/null | od -An -v -tx1 | tr -d ' \n' > "$T/s.hex"
begins() { _a=$(awk -v f="$1" '$2 == f { print $1 }' "$T/s.syms"); cut -c$((0x${_a:-400000} * 2 - 0x800000 + 1))-$((0x${_a:-400000} * 2 - 0x800000 + 24)) "$T/s.hex"; }
_g=""
case $(begins leaf) in 55*|""|7f45*) _g=" leaf pushes rbp," ;; esac                     # 55: push rbp
case $(begins s_one) in 53*) ;; *) _g="$_g s_one does not begin with push rbx," ;; esac
case $(begins s_seventh) in 554889e5*) ;; *) _g="$_g s_seventh has no rbp for its seventh argument," ;; esac
case $(begins s_mem) in 554889e5*4883ec*) ;; *) _g="$_g s_mem has no frame of less than 128 bytes," ;; esac
if [ -z "$_g" ]; then ok "S no rbp where nothing is read by it, and no room for slots that are gone"; else bad "S frames:$_g see $(begins leaf) $(begins s_one) $(begins s_seventh) $(begins s_mem)"; fi
# push rbx; push r12; sub rsp, 8: for the sum and the counter, and nothing for the bound and the factor
case $(begins k_bound) in 5341544883ec08*) ok "K a local that is one constant has no register in a loop" ;; *) bad "K k_bound saves more than two registers, or others: $(begins k_bound)" ;; esac

# ── V: xmm registers ──────────────────────────────────────────────────────────────────────────
# A place is 16 + x for xmm<x> and 32 + x for an f32 there; op29 is float code that loads (CYRIUS_FZ=3). (A replay's own
# temporary past the fn's last slot is stored, as in the default build.)
cat > "$T/v.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/simd.cyr"
fn v_f64(n): f64 { var x: f64 = 0.5; var s: f64 = 0.0; for i in 0..n { var y: f64 = x * x; s = s + (x * 0.25 + 0.5) * y; x = x + 0.125; } return s; }
fn v_f32(n, x: f32): f32 { var s: f32 = x; for i in 0..n { var u: f32 = s * x; s = s + u; } return s; }
fn v_two(n, a: f64v2, b: f64v2): f64v2 { var s: f64v2 = f64v2_mul(a, b); var i = 0; while (i < n) { var t: f64v2 = f64v2_mul(s, b); s = f64v2_add(s, t); i = i + 1; } return s; }
fn v_four(n, a: f64v4, b: f64v4): f64v4 { var s: f64v4 = f64v4_mul(a, b); var i = 0; while (i < n) { s = f64v4_add(f64v4_mul(s, b), a); i = i + 1; } return s; }
syscall(60, 0);
CYR
CYRIUS_FZ=3 "$CC" < "$T/v.cyr" 2>&1 > /dev/null | awk '
  function out() { if (f ~ /^v_/) { n = 0; for (v in at) n++; print f, n, mem + 0 } }
  /^fz: fn / { out(); f = $5; split("", at); mem = 0; next }
  / op29 / { mem++ }
  { s = $0; while (match(s, / v[0-9]+@(2[2-9]|3[01]|3[89]|4[0-7]) /)) { at[substr(s, RSTART, RLENGTH)] = 1; s = substr(s, RSTART + RLENGTH - 1) } }
  END { out() }' > "$T/v"
while read -r f n; do
  g=$(sed -n "s/^$f //p" "$T/v")
  if [ "$g" = "$n 0" ]; then ok "V $f: $n values in xmm registers, nothing loaded"; else bad "V $f: values in xmm registers, and float loads: '$g', not '$n 0'"; fi
done <<'ROWS'
v_f64 3
v_f32 3
v_two 3
v_four 6
ROWS
# A fn that wipes clears the xmm registers that its locals had at its return, and no others: z_float has one, z_word none.
cat > "$T/z.cyr" <<'CYR'
include "lib/syscalls.cyr"
var g = 0;
fn z_float(x: f64): i64 { var k: f64 = x * 3.0; var s: f64 = 0.0; for i in 0..4 { s = s + k; } var w = f64_to(s); g = w; w = 0; return 1; }
fn z_word(a): i64 { var k = a * 77; g = k; k = 0; return a; }
fn z_end(a): i64 { return a; }
syscall(60, z_float(1.5) + z_word(2) + z_end(3));
CYR
CYRIUS_RELEASE=1 CYRIUS_SYMS="$T/z.syms" "$CC" < "$T/z.cyr" 2> /dev/null | od -An -v -tx1 | tr -d ' \n' > "$T/z.hex"
# cleared <fn>: how often its code has `xorps xmm<n>, xmm<n>` for n 6 and 7
cleared() {
  _a=$(awk -v f="$1" '$2 == f { print $1 }' "$T/z.syms"); _e=$(sort "$T/z.syms" | awk -v f="$1" 'on { print $1; exit } $2 == f { on = 1 }')
  cut -c$((0x${_a:-400000} * 2 - 0x800000 + 1))-$((0x${_e:-400000} * 2 - 0x800000)) "$T/z.hex" | awk '{ print gsub(/0f57f6|0f57ff/, "") }'
}
f=$(cleared z_float); w=$(cleared z_word); e=$(awk '$2 == "z_end"' "$T/z.syms" | wc -l)
if [ "$f" -ge 2 ] && [ "$w" -eq 0 ] && [ "$e" -eq 1 ]; then ok "V a fn that wipes clears its locals' xmm registers, and no others"; else bad "V xmm registers cleared: $f times in z_float, $w in z_word, not two or more and none"; fi

# ── E: declared again ─────────────────────────────────────────────────────────────────────────
# The first five bytes of a fn that is declared again become a jump to the last one. Here they hold what waits to be
# filled in: a call of code that is known (the third byte on), a global's address, a string's.
cat > "$T/e.cyr" <<'CYR'
var g = 5;
fn dead_0(x): i64 { return x * 7 + g; }
fn w(x): i64 { return x + 1; }
fn e_call(): i64 { var r = w(0); return w(r) * 10 + r; }
fn e_load(): i64 { return g; }
fn e_text(): i64 { return "never"; }
fn e_short(): i64 { return 0; }
fn u(): i64 { return e_call() + e_load() * 10 + (e_text() + e_short() * 10) * 100; }
fn dead_a(x): i64 { return x * 3 + g; }
fn e_call(): i64 { return w(6); }
fn dead_b(x): i64 { return dead_a(x) * 5; }
fn e_load(): i64 { g = g + 1; return g; }
fn e_text(): i64 { return w(7); }
fn e_short(): i64 { return w(3); }
fn main(): i64 { if (u() == 4867) { return 0; } return 1; }
syscall(60, main());
CYR
# `sub rsp, 8; call f`: the jump ends where the call's opcode stood, and f is called from nowhere else.
cat > "$T/e2.cyr" <<'CYR'
fn back(x): i64 { return x * 7 + 1; }
fn e_known(x): i64 { return back(x) * 2; }
fn e_waits(x): i64 { return ahead(x) * 2; }
fn e_kept(x): i64 { var r = ahead(x); if (r == 5) { return 1; } return r; }
fn u(x): i64 { return e_known(x) * 10000 + e_waits(x) * 100 + e_kept(x); }
fn e_known(x): i64 { return x + 1; }
fn e_waits(x): i64 { return x + 2; }
fn e_kept(x): i64 { return x + 3; }
fn ahead(x): i64 { return x * 9 + back(x); }
fn main(): i64 { if (u(4) == 50607) { return 0; } return 1; }
syscall(60, main());
CYR
_g=""
for m in $MODES; do for e in e e2; do
  if built "$T/e1" "$CC" "$T/$e.cyr" "$m" CYRIUS_RELEASE=1; then ran "$T/e1.o" "$T/e1"; else rc="no program"; fi
  [ "$rc" = 0 ] || _g="$_g $(name $m) $e ends with $rc,"
done; done
if [ -z "$_g" ]; then ok "E a fn that is declared again: every call reaches the last one"; else bad "E a fn that is declared again:$_g not with 0"; fi

# ── D: dead fns ───────────────────────────────────────────────────────────────────────────────
# With CYRIUS_DCE=1 the image holds the same fns as the default build's, by their names. A fn without a frame ends in
# `pop rbx; ret`, `ret` or a jump, where the sweep looked for `leave; ret`.
names() { CYRIUS_DCE=1 CYRIUS_SYMS="$T/d.syms" env "$2" "$CC" < "$1" > /dev/null 2>&1; awk '{ print $2 }' "$T/d.syms" | sort; }
for s in src/main.cyr programs/cyrfmt.cyr cbt/cyrius.cyr tests/tcyr/crossos/cli_host_pie_refusal.tcyr; do      # (the last one: a dead fn calls one that is nowhere)
  names "$s" CYRIUS_RELEASE=0 > "$T/d0"; names "$s" CYRIUS_RELEASE=1 > "$T/d1"
  if [ "$(wc -l < "$T/d0")" -gt 15 ] && cmp -s "$T/d0" "$T/d1"; then ok "D $s: $(wc -l < "$T/d0") fns stay, the default build's"
  else bad "D $s: not the default build's $(wc -l < "$T/d0") fns; more: $(comm -13 "$T/d0" "$T/d1" | head -5 | tr '\n' ' ') fewer: $(comm -23 "$T/d0" "$T/d1" | head -5 | tr '\n' ' ')"; fi
done

# ── N: code that is gone ─────────────────────────────────────────────────────────────────────
cat > "$T/n.cyr" <<'CYR'
var ring: u8[600000];
var last = 0;
fn apply(f, x): i64 { return callptr(f, x); }
fn big(x): i64 { var s = 0; var i = 0; while (i < x) { s = s * 31 + i; i = i + 1; } return s; }
fn live(x): i64 { return x + 1; ring[x] = 4; return apply(&big, load8("a literal that nobody reads" + x)); }
syscall(60, live(1) - 2);
CYR
there() {      # what of the three is in the program that CYRIUS_RELEASE=$1 gives, and its exit
  rc=0; CYRIUS_DCE=1 CYRIUS_RELEASE=$1 CYRIUS_SYMS="$T/n.syms" "$CC" < "$T/n.cyr" > "$T/n" 2> "$T/n.e" || rc=$?
  chmod +x "$T/n"; if [ "$rc" = 0 ]; then "$T/n" || rc=$?; fi
  echo "$rc $(grep -c 'large static data' "$T/n.e") $(grep -ac 'a literal that nobody reads' "$T/n") $(grep -c ' big$' "$T/n.syms")"
}
g="$(there 0), $(there 1)"
if [ "$g" = "0 1 1 1, 0 0 0 0" ]; then ok "N the global, the literal and the fn that only code behind a return names are gone"; else bad "N code behind a return: exit, global, literal and fn are '$g', not '0 1 1 1, 0 0 0 0'"; fi
printf 'fn f(x): i64 { return 1; nowhere(x); }\nsyscall(60, f(1) - 1);\n' > "$T/n1.cyr"
printf 'fn f(x): i64 { return 1; nowhere(x); }\nsyscall(60, 0);\n' > "$T/n2.cyr"
g=""
for n in n1 n2; do for r in 0 1; do
  rc=0; CYRIUS_RELEASE=$r "$CC" < "$T/$n.cyr" > "$T/n" 2> "$T/n.e" || rc=$?
  g="$g$rc$(grep -c "undefined function 'nowhere' (reachable call site)" "$T/n.e") "
done; done
if [ "$g" = "11 11 00 00 " ]; then ok "N a call of a fn that is nowhere, behind a return: refused in a live fn, let through in a dead one"; else bad "N a call of a fn that is nowhere, behind a return: '$g', not '11 11 00 00 '"; fi

# ── T: tests of the corpus ───────────────────────────────────────────────────────────────────
cat > "$T/t1.sh" <<'SH'
o=$T/t.$$
r=0
env "$2" CYRIUS_RELEASE=1 "$CC" < "tests/tcyr/$1.tcyr" > "$o" 2> "$o.e" && chmod +x "$o" || r="no program"
[ "$r" = 0 ] && { timeout 100 "$o" > "$o.o" 2>&1 < /dev/null || r=$?; }
echo "$1 $2 $r $(grep -a -m1 FAIL "$o.o" 2>/dev/null | cut -c1-90)"
rm -f "$o" "$o".*
SH
export T CC
for t in crossos/operand_shapes crossos/argument_shapes crossos/generated_programs crossos/inline_struct_values crossos/store_shapes \
         crossos/constant_operands crossos/memory_operand_shapes crossos/float_locals_in_registers crossos/question_operand_precedence \
         crossos/divide_by_constant crossos/fn_redefinition_last_wins crossos/dead_stack_holds_no_key crossos/defer_every_return_path codegen/callptr \
         crypto/tls_native_key_update text/regex; do
  for m in $MODES; do echo "$t $m"; done
done > "$T/list"
xargs -P 4 -L 1 sh "$T/t1.sh" < "$T/list" > "$T/done" 2>&1
while read -r t m; do
  g=$(grep "^$t $m " "$T/done" | sed "s|^[^ ]* [^ ]* ||; s/ *$//")
  if [ "$g" = 0 ]; then ok "T $t $(name $m)"; else bad "T $t $(name $m): exit ${g:-none}"; fi
done < "$T/list"

# ── R: no room ───────────────────────────────────────────────────────────────────────────────
rc=0; CYRIUS_FZ=2 CYRIUS_FZ_ROOM=4400 "$CC" < src/main.cyr > "$T/r" 2> "$T/r.e" || rc=$?
chmod +x "$T/r"
n=$(sed -n 's/^fz: \([0-9]*\) left alone, [0-9]* bytes: reason 50, .*/\1/p' "$T/r.e")
if [ "$rc" -ne 0 ] || [ "${n:-0}" -lt 500 ]; then bad "R a compile with little room: exit $rc, ${n:-0} fns did not fit"
elif built "$T/r1" "$T/r" src/main.cyr CYRIUS_RELEASE=0 && cmp -s "$T/r1" "$T/cc"; then ok "R $n fns did not fit, and the compiler writes the plain one"
else bad "R $n fns did not fit, and the compiler with them does not write the plain one"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: fn_written: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
echo "PASS: fn_written: $GATE_ROWS rows, a fn that is written again does what it did"
