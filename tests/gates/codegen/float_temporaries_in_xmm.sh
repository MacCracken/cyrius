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
# riscv64 has no row: its backend holds every float in a0 between two operations, so there is nothing kept to count.
#
# ROWS. Built by the compiler from src/ (GNU or LLVM objdump reads them: FAIL by name without one).
#   (1) the instruction count of whole fns, f64 and f32: `a * b + c`, a sum of three products, a nest five deep, a
#       comparison, a pair loop's body. The counts are exact ceilings — a ratchet: lower one when the code shrinks.
#       No fn among them pushes a float operand, and since 6.8.7 (x86/opnd.cyr) nothing else either: the pair loop had
#       eight pushes and pops for the addresses of its elements.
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
#   (8) 6.8.0 — the float register class (x86: float locals in xmm6-xmm15; parse/fn/body_pass.cyr
#       `_fr_pick`, backend/x86/float.cyr EFREG_*). (8a) the issue's f64-locals pair kernel: its inner loop, which a
#       pair executes whole, is at most 65 instructions (106 through 6.7.24, 78 through 6.8.6; the issue's acceptance is 100), and holds
#       its floats in xmm6-xmm15. (8b) tests/tcyr/crossos/float_locals_in_registers.tcyr, whose values row (3) runs:
#       the fns the class must engage on name xmm6-xmm15, a fn with a defer or a closure names none, and two f64
#       parameters homed before the 7th and 8th vector arguments' xmm6 / xmm7 are never moved there. (8c) its loop
#       of twelve float locals and an accumulator is at most 124 instructions (6.7.24: 158; spilling the interval that
#       ends last rather than the one used least: 130).
#   (9) CYRIUS_IR=2's node dump: each slot reference the class rewrote is a raw emit (`ir_retag_raw`), so no IR pass
#       reads it as a slot access; the fn still exits 48.
#  (10) every jump of the fns of the two float rows (crossos/f32_into_f64_widens.tcyr, float_locals_in_registers.tcyr,
#       its 16-byte vectors' fns too)
#       lands on an instruction start, in the ELF and in the Mach-O x86_64 build: a NOP run the class left inside a
#       batch kernel's loop, whose `jge` the compactor does not repair, was deleted and the loop's exit landed inside
#       the next instruction (a SIGSEGV on ach; the slot numbering there put the class on the kernel's stash).
#  (11) 6.8.0 — Win64 (PE, and UEFI under it): xmm6-xmm15 are nonvolatile, so a fn that uses the class saves the ones
#       it used and restores them at each epilogue and tail jump (parse/fn/body_pass.cyr `_fr_saves_fix`, x86/float.cyr
#       EFREG_SAVES). (11a) the PE build of tests/tcyr/crossos/float_registers_win64_nonvolatile.tcyr: each fn under
#       test names xmm6-xmm15, `ten` saves all ten and restores them, each one saves as many registers as it restores
#       at each exit and keeps no NOP of an unused one, an integer fn and a fn holding a closure lay down no block at
#       an exit (the class is off there and nothing compacts them), `gap` (an exit before its first float local) saves
#       none, CYRIUS_IR=1 builds the default bytes, and a UEFI build of `ten` saves and restores ten. (11b) the row passes under wine (a private prefix), and under
#       CYRIUS_IR=3; real Windows is cass's leg.
#  (12) 6.8.0 — an `#inline` fn's `: f64` result, replayed, is not boxed into xmm0 and taken straight back (x86/float.cyr
#       EMOVQ_X0_A / EMOVQ_A_X0: the replay's `return` left `movq rax, xmm0`, so both moves held the value already):
#       a declaration receiving it and a fn returning it, at instruction ceilings, with no `movq xmm0, rax` next to a
#       `movq rax, xmm0` the other way round; its values are float_locals_in_registers.tcyr's (`boxed_row`, row 3).
#  (13) 6.8.0 (the perf issue's B8) — 16-byte vectors in the class (x86: parse/fn/body_pass.cyr `_fr_vec_ok`, x86/float.cyr
#       `_fr_vrw`): a slot pair whose every reference is one whole 16-byte move at its base is held in one of
#       xmm6-xmm15. (13a) the f32v4 column product (float_locals_in_registers.tcyr `vprod_r`: four splats, four
#       multiplies, three adds a column) is at most 84 instructions a column (91 through 6.8.6; 104 through the lane's B6 / B9 tree), names
#       the class's registers, and an operation reads one in place (V1). (13b) each `_r` fn of its `vec_row` names them
#       and moves fewer vectors through the frame than its twin `_m` (the same code, its vectors' addresses taken).
#       (13c) a vector no move reads is stored nowhere (`vunread`); a word-by-word copy (`vcopy`) names none of them,
#       and a vector whose upper word is read alone (`vhi`) keeps its store. Values: row (3); on PE the value forms
#       hold their vector parameters and save them: row (11a) `f64v2_add`. (13d) one f32v4 column product
#       (`vprod_r`) costs at most 456 instructions and three fifths of the scalar product's (`sprod_v`), counted from their
#       loops (the issue's line was a half; 6.8.8 made the scalar one a tenth shorter).
#
# MUTATION PROOF (re-run by programs/dev/mutate.cyr): the xmm0 record kept across a landing, the operands swapped, the
# waiting register taken from under a nested operand, a moved fixup left where it was, the read of rax unrecorded
# before the pop and without one, the push's node left in the record, an f32's move taken for an f64's (3); the scan
# refusing everything, the value always moved through rax (1); the record consulted only with IR off (2). aarch64: the
# d0 record kept across a landing, a load before a landing made a float load, the operands swapped, the waiting
# register taken from under a nested operand, a push inside the right operand left unbalanced (5); the scan refusing
# everything (4); the stamps kept (6). x86: the stamps kept (3).
# The landings of a dropped literal left in place, on each backend (7). 6.8.0, the float register class: off (8a); an
# interval holding an instruction that names xmm6+ not refused (8b), nor one holding a call (3), nor a fn with a defer
# (8b); a slot with a reference the class cannot rewrite taken (3); the evicted interval the one ending last (8c); a
# move into a float operation taken as leaving rax dead without its record (3); a store's shortcut taken while rax is
# read after it (3); the emitters' records not moved with their code (8a); the IR nodes left as slot accesses (9);
# the loop extension dropped (3). (A NOP run inside a jump the compactor cannot repair, recorded, was one until 6.8.7:
# only a batch kernel's reads stood in such a jump, and those are not rewritten any more: `_ra_ref`, x86/decode.cyr.
# `_fr_in_uj` stays for an emitter to come.) Win64: the class
# off on PE (11a); its exit blocks laid down in a fn holding a closure (11a); the saves missing, the frame not grown
# for them, the tail jump's restore missing, the class on in a fn with an exit that laid down no block (11b).
# A replayed `: f64` result: boxed and brought back anyway (12); the box left out after any value, not only after the
# move it would undo — a body ending in a load then returns what xmm0 held (3). 16-byte vectors (B8): the class off for
# them (13a); a vector named by another reference taken anyway, and one whose upper word is read alone (3); the general
# class's flags on a judged vector kept, which bars it through its own span (13b); a vector some move reads taken for
# dead (3); the direct value form off, so a column runs the 4-lane kernel loop (13d).
# mutant: landing_keeps_xmm0 src/common/util.cyr _kfold_reset " _fx_cp = 0 - 1; _fx_box" => " _fx_box" -> "(3)"
# mutant: operands_swapped src/backend/x86/float.cyr _fx_binop "0xC0 | (_fx_d << 3) | _fx_s);" => "0xC0 | (_fx_s << 3) | _fx_d);" -> "(3)"
# mutant: nested_register_reused src/backend/x86/float.cyr _fx_scan "if (_fx_mx == 1) { return 2; }" => "if (_fx_mx > 0) { return 2; }" -> "(3)"
# mutant: fixup_not_moved src/backend/common/runtime.cyr _fx_shift "S64(fa, q + d);" => "S64(fa, q);" -> "(3)"
# mutant: rax_read_unrecorded src/backend/x86/float.cyr _fx_opnds "        _IR_REC0(S, IR_RAW_EMIT);\n        if (r != 0) { _fx_movaps(S, 1, _fx_s); }" => "        if (r != 0) { _fx_movaps(S, 1, _fx_s); }" -> "(3)"
# mutant: operand_load_unrecorded src/backend/x86/float.cyr _fx_opnds "        _IR_REC0(S, IR_RAW_EMIT);\n        if (r == 0)" => "        if (r == 0)" -> "(3)"
# mutant: movd_taken_for_f64 src/backend/x86/float.cyr _fx_at "if (k == 1 || load32(p)" => "if (load32(p)" -> "(3)"
# mutant: scan_refuses src/backend/x86/float.cyr _fx_run "if (hi - p > 1024)" => "if (hi > p)" -> "(1)"
# mutant: result_through_rax src/backend/x86/float.cyr _fx_at "if (c != _fx_cp) { return 0; }" => "return 0;" -> "(1)"
# mutant: ir_mode_differs src/backend/x86/float.cyr _fx_at "if (c != _fx_cp) { return 0; }" => "if (c != _fx_cp || _ir_enabled != 0) { return 0; }" -> "(2)"
# mutant: a64_landing_keeps_d0 src/common/util.cyr _kfold_reset " _fx_cp = 0 - 1; _fx_box" => " _fx_box" -> "(5)"
# mutant: a64_load_before_a_label src/backend/aarch64/emit.cyr _fx_ld "c == _fx_lbl || c < 4" => "c < 4" -> "(5)"
# mutant: a64_operands_swapped src/backend/aarch64/emit.cyr _fx_binop "(_fx_s << 16) | (_fx_d << 5)" => "(_fx_d << 16) | (_fx_s << 5)" -> "(5)"
# mutant: a64_nested_register_reused src/backend/aarch64/emit.cyr _fx_scan "if (_fx_mx == 1) { return 2; }" => "if (_fx_mx > 0) { return 2; }" -> "(5)"
# mutant: a64_fixup_not_moved src/backend/common/runtime.cyr _fx_shift "S64(fa, q + d);" => "if (_BACKEND_X86_CODE == 1) { S64(fa, q + d); }" -> "(5)"
# mutant: a64_scan_refuses src/backend/aarch64/emit.cyr _fx_scan "if (hi <= p || hi - p > 1024)" => "if (hi > 0)" -> "(4)"
# mutant: a64_stamps_kept src/backend/aarch64/emit.cyr _fx_opnds "    _cg_stamps_void((tk >> 4) - 12, c);\n" => "" -> "(6)"
# mutant: stamps_kept src/backend/x86/float.cyr _fx_opnds "    _cg_stamps_void((tk >> 10) - 9, GCP(S));\n" => "" -> "(3)"
# mutant: dropped_literal_keeps_targets src/frontend/parse/decl/gvar_init.cyr _gvs_undo "    S64(S + 0x19E000, load64(m + 232));\n" => "" -> "(7) cc:"
# mutant: a64_dropped_literal_keeps_label src/frontend/parse/decl/gvar_init.cyr _gvs_undo "    _fx_lbl = load64(m + 224);\n" => "" -> "(7) cca:"
# mutant: freg_class_off src/backend/x86/float.cyr EFREG_NREG "    return 10;" => "    return 0;" -> "(8a)"
# mutant: freg_x6_not_refused src/frontend/parse/fn/body_pass.cyr _fr_pick "if (_fr_hit(_frs_x6, f, e) == 0) {" => "if (1 == 1) {" -> "(8b) vec8"
# mutant: freg_call_not_refused src/frontend/parse/fn/body_pass.cyr _fr_pick "if (_fr_hit(_frs_calls, f, e) == 0) {" => "if (1 == 1) {" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: freg_defer_not_refused src/frontend/parse/fn/body_pass.cyr _fr_scan "_cur_fn_naked != 0 || _cur_fn_has_defer != 0 ||" => "_cur_fn_naked != 0 ||" -> "(8b) with_defer"
# mutant: freg_other_ref_taken src/frontend/parse/fn/body_pass.cyr _fr_cand "    if (c != _frs_get(3, li)) { return 0; }\n" => "" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: freg_spill_by_end src/frontend/parse/fn/body_pass.cyr _fr_pick "iv_reg, iv_cnt, nreg, 0, 1);" => "iv_reg, iv_cnt, nreg, 0, 0);" -> "(8c)"
# mutant: freg_l2_unrecorded src/backend/x86/float.cyr _fr_rw_load "    if (kind == 0) { return 0; }" => "    if (kind == 0) { kind = 1; }" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: freg_s1_rax_live src/backend/x86/float.cyr _fr_s1 "    if (_fr_dead(S, p + 7) == 0) { return 0; }\n" => "" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: freg_records_not_moved src/backend/common/runtime.cyr _fx_shift "    _fx_shift_frk(p, d);" => "" -> "(8a)"
# mutant: freg_ir_not_retagged src/common/ir.cyr ir_retag_raw "    if (_ir_enabled == 0) { return 0; }" => "    return 0;" -> "(9)"
# mutant: freg_no_loop_extension src/frontend/parse/fn/body_pass.cyr _fr_pick "if (_frs_bn > 0) { e = _ra_loop_extend" => "if (_frs_bn < 0) { e = _ra_loop_extend" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: freg_pe_class_off src/backend/x86/float.cyr EFREG_NREG "if (_TARGET_PE != 0) { if (_frx_ready(S) == 0) { return 0; } }" => "if (_TARGET_PE != 0) { return 0; }" -> "(11a) PE ten"
# mutant: freg_pe_blocks_after_closure src/backend/x86/float.cyr _frx_emit "    if (_cur_fn_has_closure != 0) { return 0; }\n" => "" -> "(11a) PE with_closure"
# mutant: freg_pe_saves_missing src/backend/x86/float.cyr EFREG_SAVES "    if (_frx_ready(S) == 0) { k = 0; }" => "    k = 0;" -> "(11b) wine float_registers_win64_nonvolatile.tcyr"
# mutant: freg_pe_gap_ignored src/backend/x86/float.cyr _frx_ready "    if (_frx_gap != 0) { return 0; }\n" => "" -> "(11b) wine float_registers_win64_nonvolatile.tcyr"
# mutant: freg_pe_frame_not_grown src/backend/x86/float.cyr EFREG_SAVES "    return k * 16;" => "    return 0;" -> "(11b) wine float_registers_win64_nonvolatile.tcyr"
# mutant: freg_pe_tail_restore_missing src/backend/x86/emit.cyr ETAILJMP "    if (_cur_fn_regalloc >= 1) { if (_frx_on == 1) { _frx_emit(S, 1); } }" => "" -> "(11b) wine float_registers_win64_nonvolatile.tcyr"
# mutant: box_kept src/backend/x86/float.cyr EMOVQ_X0_A "    if (_fx_at(S, 1) == 5) {" => "    if (_fx_at(S, 1) == 6) {" -> "(12) rdecl"
# mutant: box_left_out_always src/backend/x86/float.cyr EMOVQ_X0_A "    if (_fx_at(S, 1) == 5) {" => "    if (1 == 1) {" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: vec_class_off src/backend/x86/float.cyr EFREG_VEC "fn EFREG_VEC(S): i64 { return 1; }" => "fn EFREG_VEC(S): i64 { return 0; }" -> "(13a)"
# mutant: vec_other_ref_taken src/frontend/parse/fn/body_pass.cyr _fr_vec_ok "if (v == _frs_get(3, li)) {" => "if (1 == 1) {" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: vec_filler_unchecked src/frontend/parse/fn/body_pass.cyr _fr_vec_ok "if (_frs_get(3, li - 1) == 0) {" => "if (1 == 1) {" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# mutant: vec_flags_kept src/frontend/parse/fn/body_pass.cyr _fr_vec_unbar "        if (load8(ok + li) != 0) { store8(uns + li, 0); }\n" => "" -> "(13b) vacc_r"
# mutant: vec_direct_off src/frontend/parse/expr/intrin.cyr _try_vec_direct "    if (n != lanes && n != lanes * 2) { return 0; }" => "    return 0;" -> "(13d)"
# mutant: vec_read_taken_for_dead src/frontend/parse/fn/body_pass.cyr _fr_vec_dead "if (load8(_frs + 25344 + li) == 0) {" => "if (1 == 1) {" -> "(3) float_locals_in_registers.tcyr CYRIUS_IR=0"
# CHANGELOG [6.7.23] [6.8.0]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
cd "$R" || { echo "FAIL: float_temporaries_in_xmm: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: float_temporaries_in_xmm: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# Row 11's wine prefix is PRIVATE, under $T (never ~/.wine), torn down with its server dir on exit (gate.inc).
WP="$T/wine"
WHM="$T/whome"
. "$R/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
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
mad 14 0
mads 13 0
dot3 20 0
dot3s 20 0
nest 21 0
less 16 0
lesss 16 0
pair 75 0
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

# ── row 3: the crossos rows under the modes that rewrite or drop code ──────────────────────────
src=tests/tcyr/crossos/float_expression_shapes.tcyr
flr=tests/tcyr/crossos/float_locals_in_registers.tcyr
fnv=tests/tcyr/crossos/float_registers_win64_nonvolatile.tcyr
[ -f "$src" ] || { echo "FAIL: float_temporaries_in_xmm: $src is missing"; exit 1; }
[ -f "$flr" ] || { echo "FAIL: float_temporaries_in_xmm: $flr is missing"; exit 1; }
[ -f "$fnv" ] || { echo "FAIL: float_temporaries_in_xmm: $fnv is missing"; exit 1; }
for f in "$src" "$flr" "$fnv"; do
  for mode in CYRIUS_IR=0 CYRIUS_DCE=1 CYRIUS_IR=3; do
    if env "$mode" "$T/cc" < "$f" > "$T/row" 2> "$T/row.err" && [ -s "$T/row" ]; then
        chmod +x "$T/row"
        rc=0; (cd "$T" && timeout 60 ./row > row.out 2>&1) || rc=$?
        if [ "$rc" = 0 ] && tail -1 "$T/row.out" | grep -q " passed, 0 failed"; then ok "(3) $(basename "$f") $mode: $(tail -1 "$T/row.out")"
        else bad "(3) $(basename "$f") $mode: exit $rc, $(tail -1 "$T/row.out")"; grep 'FAIL' "$T/row.out" | head -3; fi
    else
        bad "(3) $(basename "$f") $mode: it does not compile: $(grep -m1 '^error' "$T/row.err")"
    fi
  done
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
    if [ -z "$Q" ]; then echo "  (5) NOT RUN: no qemu-aarch64 here - pi and ecb run $src"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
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

# ── row 8: the float register class (x86) ──────────────────────────────────────────────────────
# One line per instruction (no raw bytes: GNU objdump wraps a long one), Intel syntax in both objdumps.
dis() { "$OD" -d -M intel --no-show-raw-insn "$1" 2> /dev/null | grep -E '^ *[0-9a-f]+:'; }
# the instructions of fn $3 (dis $1, syms $2) that match the awk regex $4
fcount() {
    set -- "$1" "$2" "$3" "$4" $(awk -v f="$3" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$2")
    [ $# = 6 ] || { echo "-1"; return; }
    awk -v lo="$5" -v hi="$6" -v re="$4" 'function pad(h) { while (length(h) < 16) h = "0" h; return h }
        { a = $1; sub(/:$/, "", a); a = pad(a) } a >= pad(lo) && a < pad(hi) && $0 ~ re { n++ } END { print n + 0 }' "$1"
}
# the instructions of fn $3's innermost loop: its shortest range [target, branch] of a backward jump
inner() {
    set -- "$1" "$2" "$3" $(awk -v f="$3" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$2")
    [ $# = 5 ] || { echo "-1"; return; }
    awk -v lo="$4" -v hi="$5" 'function pad(h) { while (length(h) < 16) h = "0" h; return h }
        { a = $1; sub(/:$/, "", a); a = pad(a) }
        a >= pad(lo) && a < pad(hi) { n++; ad[n] = a; ln[n] = $0 }
        END { best = -1
            for (i = 1; i <= n; i++) if (ln[i] ~ /\tj[a-z]+[ \t]+(0x)?[0-9a-f]+/) {
                t = ln[i]; sub(/.*\tj[a-z]+[ \t]+(0x)?/, "", t); sub(/[^0-9a-f].*/, "", t); t = pad(t)
                if (t < ad[i]) { c = 0; for (j = 1; j <= i; j++) if (ad[j] >= t) c++; if (best < 0 || c < best) best = c } }
            print best }' "$1"
}
# fn $3's instruction count, then the sizes of its loops (each backward jump to a target inside the fn: [target,
# jump]), smallest first
loops() {
    set -- "$1" "$2" "$3" $(awk -v f="$3" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$2")
    [ $# = 5 ] || return 0
    awk -v lo="$4" -v hi="$5" 'function pad(h) { while (length(h) < 16) h = "0" h; return h }
        { a = $1; sub(/:$/, "", a); a = pad(a) }
        a >= pad(lo) && a < pad(hi) { n++; ad[n] = a; ln[n] = $0 }
        END { printf "%d", n; m = 0
            for (i = 1; i <= n; i++) if (ln[i] ~ /\tj[a-z]+[ \t]+(0x)?[0-9a-f]+/) {
                t = ln[i]; sub(/.*\tj[a-z]+[ \t]+(0x)?/, "", t); sub(/[^0-9a-f].*/, "", t); t = pad(t)
                if (t < ad[i] && t >= pad(lo)) { c = 0; for (j = 1; j <= i; j++) if (ad[j] >= t) c++; m++; sz[m] = c } }
            for (i = 1; i <= m; i++) for (j = i + 1; j <= m; j++) if (sz[j] < sz[i]) { x = sz[i]; sz[i] = sz[j]; sz[j] = x }
            for (i = 1; i <= m; i++) printf " %d", sz[i]
            print "" }' "$1"
}
X6='xmm([6-9]|1[0-5])([^0-9]|$)'
# (8a) the issue's f64-locals pair kernel: every pair takes the branch, so the inner loop's instructions are what a
# pair executes (106 through 6.7.24; the acceptance is 100 or fewer)
cat > "$T/kern.cyr" <<'PROBE'
struct V3 { x: f64; y: f64; z: f64; }
struct P { pos: V3; m: f64; }
var buf[4096];
fn kern(n: i64, h2: f64): f64 {
    var rho: f64 = 0.0;
    var i = 0;
    while (i < n) {
        var pi: *P = &buf + i * 32;
        var xi: f64 = pi.pos.x; var yi: f64 = pi.pos.y; var zi: f64 = pi.pos.z;
        var j = 0;
        while (j < n) {
            var pj: *P = &buf + j * 32;
            var dx: f64 = xi - pj.pos.x; var dy: f64 = yi - pj.pos.y; var dz: f64 = zi - pj.pos.z;
            var r2: f64 = dx * dx + dy * dy + dz * dz;
            if (r2 < h2) { var q: f64 = h2 - r2; rho = rho + pj.m * (q * q * q); }
            j = j + 1;
        }
        i = i + 1;
    }
    return rho;
}
fn after(): i64 { return 0; }
syscall(60, f64_to(kern(4, 9.0)));
PROBE
if CYRIUS_SYMS="$T/ksyms" "$T/cc" < "$T/kern.cyr" > "$T/kern" 2> "$T/kern.err" && [ -s "$T/kern" ]; then
    dis "$T/kern" > "$T/kern.dis"
    n=$(inner "$T/kern.dis" "$T/ksyms" kern)
    x=$(fcount "$T/kern.dis" "$T/ksyms" kern "$X6")
    if [ "$n" -gt 0 ] && [ "$n" -le 58 ] && [ "$x" -gt 0 ]; then ok "(8a) the f64-locals pair kernel: $n instructions a pair, $x naming xmm6-xmm15"
    else bad "(8a) the f64-locals pair kernel: $n instructions a pair (want 1..65), $x naming xmm6-xmm15 (want > 0)"; fi
else
    bad "(8a) the pair kernel does not compile: $(grep -m1 '^error' "$T/kern.err")"
fi
# (8b) the crossos row: the fns the class must engage on, and those it must leave alone (a defer, a closure; the two
# f64 parameters homed before the 7th and 8th vector arguments' xmm6 / xmm7)
if CYRIUS_SYMS="$T/fsyms" "$T/cc" < "$flr" > "$T/flr" 2> "$T/flr.err" && [ -s "$T/flr" ]; then
    dis "$T/flr" > "$T/flr.dis"
    for f in kern copies nan_keep nan_ops zeros singles narrowed int_and_float many eight rot sw tail; do
        x=$(fcount "$T/flr.dis" "$T/fsyms" "$f" "$X6")
        if [ "$x" -gt 0 ]; then ok "(8b) $f holds float locals in xmm6-xmm15 ($x instructions)"
        else bad "(8b) $f: no instruction names xmm6-xmm15 ($x)"; fi
    done
    for f in with_defer with_closure; do
        x=$(fcount "$T/flr.dis" "$T/fsyms" "$f" "$X6")
        if [ "$x" = 0 ]; then ok "(8b) $f: the class leaves it alone"
        else bad "(8b) $f: $x instructions name xmm6-xmm15 (a fn with a defer or a closure is refused)"; fi
    done
    x=$(fcount "$T/flr.dis" "$T/fsyms" vec8 'movq +(xmm[67], *r[sd]i|r[sd]i, *xmm[67])')
    if [ "$x" = 0 ]; then ok "(8b) vec8: its f64 parameters stay out of xmm6 / xmm7 until the vectors there are homed"
    else bad "(8b) vec8: $x moves between rdi / rsi and xmm6 / xmm7 (an interval holding an instruction that names the class's register)"; fi
    # (8c) more float locals than registers: the use-count spill keeps the accumulator in its register (6.7.24: 158;
    # spilling the interval that ends last: 130)
    x=$(fcount "$T/flr.dis" "$T/fsyms" many '.')
    if [ "$x" -gt 0 ] && [ "$x" -le 124 ]; then ok "(8c) many: $x instructions (6.7.24: 158)"
    else bad "(8c) many: $x instructions (want 1..124)"; fi
else
    bad "(8b) $flr does not compile: $(grep -m1 '^error' "$T/flr.err")"
fi

# ── row 9: under CYRIUS_IR the rewritten references are raw emits ─────────────────────────────
# CYRIUS_IR=2 prints the IR nodes: with the class, each slot reference it rewrote is no LOAD_L / STORE_L / ST_PARM
# any more; CYRIUS_REGALLOC_PICKER_CAP=0 (no register given) keeps all eight of this fn's and the top level's.
printf 'fn f(a: f64, b: f64): f64 { var x: f64 = a * b; var y: f64 = x + a; return y * x; }\nsyscall(60, f64_to(f(2.0, 3.0)));\n' > "$T/ir.cyr"
on=$(CYRIUS_IR=2 "$T/cc" < "$T/ir.cyr" 2>&1 > "$T/ir" | grep -cE 'LOAD_L|STORE_L|ST_PARM')
off=$(CYRIUS_REGALLOC_PICKER_CAP=0 CYRIUS_IR=2 "$T/cc" < "$T/ir.cyr" 2>&1 > "$T/ir0" | grep -cE 'LOAD_L|STORE_L|ST_PARM')
chmod +x "$T/ir" 2> /dev/null
rc=0; [ -s "$T/ir" ] && { "$T/ir" || rc=$?; }
if [ "$off" -gt "$on" ] && [ "$rc" = 48 ]; then ok "(9) the class's rewritten references are raw IR nodes ($on slot nodes, $off without the class), exit 48"
else bad "(9) slot nodes: $on with the class, $off without (want fewer with it); exit $rc (want 48)"; fi

# ── row 10: every jump in the class's fns lands on an instruction ────────────────────────────
# A rewrite's NOP run is deleted by the compactor, which repairs only the jumps their emitters recorded: one inside a
# batch kernel's loop (whose `jge` `_VK_HEAD` writes as bytes) moved the loop's exit into the next instruction on
# x86_64 macOS. The ELF and the Mach-O x86_64 builds of the two float rows, each named fn's jumps checked against its
# instruction starts. llvm-objdump reads both formats (GNU objdump no Mach-O): RED by name without it.
jcheck() {
    D=$1; Y=$2; shift 2
    awk -v want=" $* " 'NR == FNR { s[NR] = $1; n[NR] = $2; ns = NR; next }
        function pad(h) { while (length(h) < 16) h = "0" h; return h }
        { a = $1; sub(/:$/, "", a); a = pad(a); A[++N] = a; L[N] = $0; st[a] = 1 }
        END { bad = 0
            for (k = 1; k < ns; k++) if (index(want, " " n[k] " ") > 0) {
                lo = pad(s[k]); hi = pad(s[k + 1])
                for (i = 1; i <= N; i++) if (A[i] >= lo && A[i] < hi && L[i] ~ /\tj[a-z]+[ \t]+(0x)?[0-9a-f]+/) {
                    t = L[i]; sub(/.*\tj[a-z]+[ \t]+(0x)?/, "", t); sub(/[^0-9a-f].*/, "", t); t = pad(t)
                    if (t >= lo && t < hi && !(t in st)) { bad++; print "      " n[k] ": " L[i] } } }
            print bad }' "$Y" "$D"
}
if ! command -v llvm-objdump > /dev/null 2>&1; then
    bad "(10) llvm-objdump is not installed - the Mach-O x86_64 build's jumps cannot be read"
else
    w1=tests/tcyr/crossos/f32_into_f64_widens.tcyr
    f1="slots args rets builtins classes words"
    f2="kern with_calls copies nan_keep nan_ops zeros singles narrowed loop_f32 int_and_float many eight rot sw tail vec8"
    f2="$f2 vprod_r vacc_r vpar_r vcall_r vbr_r vint_r vnan_r vmany_r vwide_r vmix_r vunread"   # 6.8.0, B8
    for fmt in elf macho; do
        for pair in "$w1|$f1" "$flr|$f2"; do
            src=${pair%%|*}; fns=${pair#*|}
            if [ "$fmt" = macho ]; then CYRIUS_MACHO=1 CYRIUS_SYMS="$T/jsyms" "$T/cc" < "$src" > "$T/jbin" 2> "$T/jbin.err"
            else CYRIUS_SYMS="$T/jsyms" "$T/cc" < "$src" > "$T/jbin" 2> "$T/jbin.err"; fi
            if [ ! -s "$T/jbin" ]; then bad "(10) $fmt $(basename "$src") does not compile: $(grep -m1 '^error' "$T/jbin.err")"; continue; fi
            sort "$T/jsyms" > "$T/jssyms"
            llvm-objdump -d -M intel --no-show-raw-insn "$T/jbin" 2> /dev/null | grep -E '^ *[0-9a-f]+:' > "$T/jdis"
            out=$(jcheck "$T/jdis" "$T/jssyms" $fns)
            nb=$(printf '%s\n' "$out" | tail -1)
            if [ "$nb" = 0 ]; then ok "(10) $fmt $(basename "$src"): every jump of its fns lands on an instruction"
            else bad "(10) $fmt $(basename "$src"): $nb jump(s) land inside an instruction"; printf '%s\n' "$out" | sed '$d' | head -3; fi
        done
    done
fi

# ── row 11: Win64 — the class's callee saves ──────────────────────────────────────────────────
# PE's xmm6-xmm15 are nonvolatile: a fn that gives one out saves it in its prologue and restores it at each epilogue
# and tail jump, from a save area below its locals; the unused registers' moves were laid down as NOPs and the
# compactor deleted them. Intel syntax, one line per instruction (`dis`), symbols from CYRIUS_SYMS.
SV='movups[ \t]+[^,]*rbp[^,]*, *xmm([6-9]|1[0-5])$'
RS='movups[ \t]+xmm([6-9]|1[0-5]), *[^,]*rbp'
if CYRIUS_TARGET_WIN=1 CYRIUS_SYMS="$T/nsyms" "$T/cc" < "$fnv" > "$T/nv.exe" 2> "$T/nv.err" && [ -s "$T/nv.exe" ]; then
    dis "$T/nv.exe" > "$T/nv.dis"
    # fn: <saves> <restores> <nops> <xmm6-15>; the restores are one block per exit: an exact multiple of the saves
    for f in one ten via_tail loop_tail with_call f64v2_add; do
        sv=$(fcount "$T/nv.dis" "$T/nsyms" "$f" "$SV")
        rs=$(fcount "$T/nv.dis" "$T/nsyms" "$f" "$RS")
        np=$(fcount "$T/nv.dis" "$T/nsyms" "$f" '\tnop')
        x=$(fcount "$T/nv.dis" "$T/nsyms" "$f" "$X6")
        if [ "$sv" -gt 0 ] && [ "$rs" -ge "$sv" ] && [ $((rs % sv)) = 0 ] && [ "$np" = 0 ]; then
            ok "(11a) PE $f: saves $sv of xmm6-xmm15, restores them at $((rs / sv)) exit(s), no NOP left ($x instructions name them)"
        else bad "(11a) PE $f: $sv saves, $rs restores (want a multiple of the saves), $np NOPs (want 0)"; fi
    done
    sv=$(fcount "$T/nv.dis" "$T/nsyms" ten "$SV")
    if [ "$sv" = 10 ]; then ok "(11a) PE ten: all ten saved"; else bad "(11a) PE ten: $sv saves (want 10: twelve float locals live together)"; fi
    for f in plain gap; do
        sv=$(fcount "$T/nv.dis" "$T/nsyms" "$f" "$SV"); np=$(fcount "$T/nv.dis" "$T/nsyms" "$f" '\tnop')
        if [ "$sv" = 0 ] && [ "$np" = 0 ]; then ok "(11a) PE $f: neither saves nor keeps a NOP (an integer fn; an exit before the first float local)"
        else bad "(11a) PE $f: $sv saves, $np NOPs (want 0, 0)"; fi
    done
    CYRIUS_IR=1 CYRIUS_TARGET_WIN=1 "$T/cc" < "$fnv" > "$T/nv1.exe" 2> /dev/null
    if cmp -s "$T/nv.exe" "$T/nv1.exe"; then ok "(11a) PE: CYRIUS_IR=1 builds the default bytes"
    else bad "(11a) PE: the CYRIUS_IR=1 build differs from the default build"; fi
else
    bad "(11a) $fnv does not compile for PE: $(grep -m1 '^error' "$T/nv.err")"
fi
# A fn whose range holds a closure keeps the class off and nothing compacts it: its exits lay down no block (only the
# prologue's save block stays, ten NOPs).
printf 'include "lib/fnptr.cyr"\nfn with_closure(a: f64): f64 {\n    var x: f64 = a + 0.5;\n    var f = |v| v + 1;\n    if (a > 2.0) { return x; }\n    return x * x + f64_from(fncall1(f, 2));\n}\nfn after(): i64 { return 0; }\nsyscall(60, f64_to(with_closure(1.5)));\n' > "$T/clo.cyr"
if CYRIUS_TARGET_WIN=1 CYRIUS_SYMS="$T/csyms" "$T/cc" < "$T/clo.cyr" > "$T/clo.exe" 2> "$T/clo.err" && [ -s "$T/clo.exe" ]; then
    dis "$T/clo.exe" > "$T/clo.dis"
    np=$(fcount "$T/clo.dis" "$T/csyms" with_closure '\tnop')
    if [ "$np" -le 10 ]; then ok "(11a) PE with_closure: $np NOPs (the save block's at most; its exits lay down none)"
    else bad "(11a) PE with_closure: $np NOPs (want <= 10: an exit block in a fn the compactor cannot touch)"; fi
else
    bad "(11a) the closure probe does not compile for PE: $(grep -m1 '^error' "$T/clo.err")"
fi
# UEFI is PE too: the twelve-local loop saves and restores ten.
sed -n '/^fn ten(/,/^}/p' "$fnv" > "$T/efi.cyr"
printf 'fn bits(v) { return v; }\nfn after(): i64 { return 0; }\nsyscall(60, ten(0.3, 5) & 63);\n' >> "$T/efi.cyr"
if CYRIUS_TARGET_EFI=1 CYRIUS_SYMS="$T/esyms" "$T/cc" < "$T/efi.cyr" > "$T/efi" 2> "$T/efi.err" && [ -s "$T/efi" ]; then
    dis "$T/efi" > "$T/efi.dis"
    sv=$(fcount "$T/efi.dis" "$T/esyms" ten "$SV"); rs=$(fcount "$T/efi.dis" "$T/esyms" ten "$RS")
    if [ "$sv" = 10 ] && [ "$rs" -ge 10 ]; then ok "(11a) UEFI ten: saves ten, restores $rs"
    else bad "(11a) UEFI ten: $sv saves, $rs restores (want 10, >= 10)"; fi
else
    bad "(11a) the UEFI build does not compile: $(grep -m1 '^error' "$T/efi.err")"
fi
# (11b) the row itself: a caller's xmm6-xmm15 survive each fn, every value right
if ! command -v wine > /dev/null 2>&1; then echo "  (11b) NOT RUN: no wine here - cass runs $fnv"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    for mode in CYRIUS_IR=0 CYRIUS_IR=3; do
        if env "$mode" CYRIUS_TARGET_WIN=1 "$T/cc" < "$fnv" > "$T/nvr.exe" 2> "$T/nvr.err" && [ -s "$T/nvr.exe" ]; then
            rc=0; (cd "$T" && timeout 120 env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' wine ./nvr.exe > nvr.out 2>&1) || rc=$?
            last=$(tail -1 "$T/nvr.out" | tr -d '\r')
            if [ "$rc" = 0 ] && printf '%s\n' "$last" | grep -q " passed, 0 failed"; then ok "(11b) wine float_registers_win64_nonvolatile.tcyr $mode: $last"
            else bad "(11b) wine float_registers_win64_nonvolatile.tcyr $mode: exit $rc, $last"; grep 'FAIL' "$T/nvr.out" | head -5; fi
        else
            bad "(11b) $fnv $mode does not compile for PE: $(grep -m1 '^error' "$T/nvr.err")"
        fi
    done
fi

# ── row 12: a replayed `: f64` result is neither boxed nor brought back ─────────────────────────
printf '#inline\nfn hyp(a: f64, b: f64): f64 { return a * a + b * b; }\nfn rdecl(a: f64, b: f64): f64 { var r: f64 = hyp(a, b); return r; }\nfn rret(a: f64, b: f64): f64 { return hyp(a, b); }\nfn after(): i64 { return 0; }\nsyscall(60, f64_to(rdecl(1.0, 2.0) + rret(2.0, 0.0)));\n' > "$T/box.cyr"
if CYRIUS_SYMS="$T/bsyms" "$T/cc" < "$T/box.cyr" > "$T/box" 2> "$T/box.err" && [ -s "$T/box" ]; then
    dis "$T/box" > "$T/box.dis"
    chmod +x "$T/box"
    rc=0; "$T/box" || rc=$?
    while read -r f ceil; do
        n=$(fcount "$T/box.dis" "$T/bsyms" "$f" '.')
        set -- $(awk -v f="$f" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$T/bsyms")
        p=$(awk -v lo="$1" -v hi="$2" 'function pad(h) { while (length(h) < 16) h = "0" h; return h }
            { a = $1; sub(/:$/, "", a); a = pad(a) } a >= pad(lo) && a < pad(hi) { l = $2 " " $3
                if (pv == "movq xmm0,rax" && l == "movq rax,xmm0") c++; pv = l } END { print c + 0 }' "$T/box.dis")
        if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ] && [ "$p" = 0 ]; then ok "(12) $f: $n instructions, no box taken straight back"
        else bad "(12) $f: $n instructions (want 1..$ceil), $p \`movq xmm0, rax; movq rax, xmm0\` (want 0)"; fi
    done <<'WANT'
rdecl 17
rret 16
WANT
    if [ "$rc" = 9 ]; then ok "(12) the replayed f64 results exit 9"; else bad "(12) the replayed f64 results exit $rc, want 9"; fi
else
    bad "(12) the replayed f64 probe does not compile: $(grep -m1 '^error' "$T/box.err")"
fi

# ── row 13: 16-byte vectors in the class (6.8.0, B8) ──────────────────────────────────────────
# `flr`'s `vec_row`, x86 ELF: Intel syntax, one line per instruction (`dis`), symbols from CYRIUS_SYMS.
FM='movupd[ \t].*rbp'                     # a vector's move at a frame slot, either way
FS='movupd[ \t]+[^,]*rbp[^,]*, *xmm'     # a vector's store to a frame slot (GNU or LLVM objdump, Intel syntax)
if CYRIUS_SYMS="$T/vsyms" "$T/cc" < "$flr" > "$T/vec" 2> "$T/vec.err" && [ -s "$T/vec" ]; then
    dis "$T/vec" > "$T/vec.dis"
    # (13a) the column product: a column is the loop's whole body (every turn runs it)
    n=$(inner "$T/vec.dis" "$T/vsyms" vprod_r)
    x=$(fcount "$T/vec.dis" "$T/vsyms" vprod_r "$X6")
    v1=$(fcount "$T/vec.dis" "$T/vsyms" vprod_r '(mul|add)ps[ \t]+xmm[0-5], *xmm([6-9]|1[0-5])$')
    if [ "$n" -gt 0 ] && [ "$n" -le 80 ] && [ "$x" -ge 8 ] && [ "$v1" -ge 4 ]; then ok "(13a) vprod_r: $n instructions a column, $x naming xmm6-xmm15, $v1 operations reading one in place"
    else bad "(13a) vprod_r: $n instructions a column (want 1..80), $x naming xmm6-xmm15 (want >= 8), $v1 operations reading one in place (want >= 4)"; fi
    # (13b) each shape against its twin
    for f in vprod vacc vpar vcall vbr vint vnan vmany vwide vmix; do
        x=$(fcount "$T/vec.dis" "$T/vsyms" "${f}_r" "$X6")
        mr=$(fcount "$T/vec.dis" "$T/vsyms" "${f}_r" "$FM")
        mm=$(fcount "$T/vec.dis" "$T/vsyms" "${f}_m" "$FM")
        if [ "$x" -gt 0 ] && [ "$mr" -lt "$mm" ]; then ok "(13b) ${f}_r: $x instructions name xmm6-xmm15; $mr frame moves of a vector, its twin $mm"
        else bad "(13b) ${f}_r: $x instructions name xmm6-xmm15 (want > 0); $mr frame moves of a vector (want fewer than its twin's $mm)"; fi
    done
    # (13c) the dead vector, and two the class must leave in memory
    st=$(fcount "$T/vec.dis" "$T/vsyms" vunread "$FS")
    if [ "$st" = 0 ]; then ok "(13c) vunread: a vector no move reads is stored nowhere"
    else bad "(13c) vunread: $st vector stores to the frame (want 0: no move reads them)"; fi
    x=$(fcount "$T/vec.dis" "$T/vsyms" vcopy "$X6")
    if [ "$x" = 0 ]; then ok "(13c) vcopy: a word-by-word copy keeps its vectors in memory"
    else bad "(13c) vcopy: $x instructions name xmm6-xmm15 (want 0: its words are moved one at a time)"; fi
    st=$(fcount "$T/vec.dis" "$T/vsyms" vhi "$FS")
    if [ "$st" -ge 1 ]; then ok "(13c) vhi: a vector whose upper word is read alone keeps its store"
    else bad "(13c) vhi: no vector store to the frame (want >= 1: its upper word is read there)"; fi
    # (13d) the issue's acceptance line "the f32v4 column product stays at least 2x cheaper than the scalar one". 6.8.8 took a
    # tenth of the scalar one's instructions, and none of the column's 454, so the column is held by its own number too. Judged
    # on one product's instructions (every turn of both runs its whole loop body): vprod_r's column loop (its largest) 4
    # times, the rest of the fn once and its four `vcol` calls' bodies; sprod_v's inner loop (its smallest) 16 times, its
    # outer loop's (its largest) own words 4 times and the rest once (both end in the same `vdig`, not counted). A loop
    # inside the column is a value form's 4-lane kernel loop (the direct form off): 16 bytes a turn, one turn.
    lv=$(loops "$T/vec.dis" "$T/vsyms" vprod_r) || true
    ls=$(loops "$T/vec.dis" "$T/vsyms" sprod_v) || true
    nc=$(fcount "$T/vec.dis" "$T/vsyms" vcol '.')
    set -- $lv; vn=$#; vt=${1:-0}; eval "vc=\${$#}"
    set -- $ls; sn=$#; st=${1:-0}; si=${2:-0}; eval "so=\${$#}"
    if [ "$vn" -ge 2 ] && [ "$sn" -ge 3 ] && [ "$nc" -gt 0 ]; then
        vp=$((vt - vc + 4 * vc + 4 * nc)); sp=$((st - so + 4 * (so - si) + 16 * si)); rr=$((sp * 100 / vp))
        rr="$((rr / 100)).$((rr / 10 % 10))$((rr % 10))x"
        if [ "$vp" -le 456 ] && [ $((sp * 3)) -ge $((5 * vp)) ]; then ok "(13d) the f32v4 column product: $vp instructions, the scalar one $sp ($rr cheaper)"
        else bad "(13d) the f32v4 column product: $vp instructions (want at most 456), the scalar one $sp ($rr cheaper; want 5 / 3 at least)"; fi
    else bad "(13d) cannot read the products' loops (vprod_r '$lv', want its size and a loop; sprod_v '$ls', want its size and two; vcol $nc)"; fi
else
    bad "(13) $flr does not compile: $(grep -m1 '^error' "$T/vec.err")"
fi

if [ "$fails" != 0 ]; then echo "FAIL: float_temporaries_in_xmm — $fails check(s) failed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: float_temporaries_in_xmm — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: float_temporaries_in_xmm — float temporaries stay in xmm / d registers, with the same bits and the same build under CYRIUS_IR=1"
