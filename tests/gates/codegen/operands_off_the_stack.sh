#!/bin/sh
# operands_off_the_stack.sh — 6.8.7: on aarch64 and riscv64 an operand that is straight code does not go to the stack, nor
# (6.8.8) does an argument, and no word that a branch skips is made to write another register.
#
# WHY. Both backends pushed the left side of every operator and every address, evaluated the other side and popped:
# `a - g` was nine instructions on riscv64, three of them the subtraction's. src/backend/common/operand_words.cyr takes
# the push away where the other side is straight code, and makes one of the two values in the second register. Since 6.8.8
# that side may have any number of steps, in spare registers (`a - (b - i)` was 8 and 10 instructions, and is 5), and each
# of a call's arguments is made in its own register (`f(a, b)` was 7 and 11, and is 4 and 6). The load of a
# local that the last instruction stored is left out. A constant on the right is the operator's own immediate, and a
# condition branches on its comparison without a 0 or 1 made of it. The last step of an address, a constant or an
# index, is the load's or the store's own. By a constant power of two nothing is divided. An index that is a constant
# is a part of the offset. The first form of it wrote wrong code: the word before the push may be one that a branch of
# the emitter's own skips (riscv64's quotient ends in `bnez a1, 8; li a0, 0`), and then the way past it left the other
# register as it was. No file of the corpus and no generated program had the shape.
#
# ROWS (a target that cannot run here is named, and the gate then ends in SKIP, exit 77)
#   W <target> <shape>   the instructions of one expression or statement, without the fn's frame: no more than the
#                        table says. The table is what the shape needs, so a later gain does not turn it red.
#   K <target>           every word that is changed for the other register is read against the branches before it, by a
#                        compiler with that check in it: none lands behind the word. The programs are the test below and
#                        the corpus files that hold the emitters with such branches, each in its modes (arm64 macOS too).
#   K <target> sees it   the same check with every landing said by the emitters taken out: it must find some. So the
#                        programs hold the shapes, and the check can see.
#   U <target> <mode>    the address of a fn that has no body (--allow-undef) is 0 in the register the operand is in, and
#                        a load through it stops the program
#   N <target>           a store to an address that is a number of two words (a device's, in a kernel): the second word
#                        alone is not made to write another register
#   R <target> <mode>    tests/tcyr/crossos/operands_off_the_stack.tcyr
#   D <target>           tests/tcyr/crossos/divide_by_constant_power_of_two.tcyr
#   P <target>           the word that pads the code to 8 bytes is a nop: a word of the code that a fold took back stood there
#   C <target>           a coroutine's locals as operands (the test cannot hold them: they need CYRIUS_ASYNC=1)
#
# mutant: quotient_landing src/backend/riscv64/emit.cyr _bow_div "    _fx_lbl = GCP(S);    # the bnez lands here (common/operand_words.cyr)\n" => "" -> "K riscv64"
# mutant: u128_landing src/backend/riscv64/emit.cyr EW128_CMP "    _fx_lbl = GCP(S);    # the bne lands here (common/operand_words.cyr)\n" => "" -> "K riscv64"
# mutant: fork_landing src/backend/aarch64/emit.cyr _esx_fork_post "    _fx_lbl = GCP(S);       # both branches land here (common/operand_words.cyr)\n" => "" -> "K aarch64"
# mutant: pipe_landing src/backend/aarch64/emit.cyr _esx_pipe_post "    _fx_lbl = GCP(S);       # both branches land here (common/operand_words.cyr)\n" => "" -> "K aarch64"
# mutant: got_fork_landing src/backend/aarch64/emit.cyr EMACHO_FORK_ARM "    _fx_lbl = GCP(S);              # the b.ne lands here (common/operand_words.cyr)\n" => "" -> "K aarch64"
# mutant: label_not_asked src/backend/common/operand_words.cyr _ow_popc "if (h >= 4 && _fx_lbl < h) {" => "if (h >= 4) {" -> "R aarch64 DCE=0"
# mutant: undef_in_a0 src/backend/riscv64/fixup.cyr _rv_patch_fn "(load32(a + 4) & 0xF80) | 0x13" => "0x513" -> "U riscv64 DCE=0 PIE=0"
# mutant: undef_first_word src/backend/aarch64/fixup.cyr _backend_fn_addr "0xD2800000 | (w & 31));" => "0xD2800000 | (load32(_codebuf_base + coff) & 31));" -> "U aarch64 DCE=0 PIE=1"
# mutant: undef_twice src/backend/aarch64/fixup.cyr _backend_fn_addr "    if (w == 0xD503201F) { return 0; }\n" => "" -> "U aarch64 DCE=1 PIE=1"
# mutant: pop_never_folds src/backend/common/operand_words.cyr _ow_pop "    if (p < 0 || p >= c - 4) { return 0; }\n" => "    return 0;\n" -> "W riscv64 a - g"
# mutant: popc_never_folds src/backend/common/operand_words.cyr _ow_popc "    if (p < 0) { return 0; }\n" => "    if (p < c) { return 0; }\n" -> "W aarch64 b8[i] = v"
# mutant: last_argument_pushed src/backend/common/operand_words.cyr _ow_args "    if (_ow_at(S, _xdepth) != c) { return n; }\n" => "    if (n > 0) { return n; }\n" -> "W riscv64 f(a, b)"
# mutant: arguments_shifted src/backend/riscv64/emit.cyr ECALLPOPS "_rv_ld(S, 10 + k, 2, (n - 1 - k) * 16);" => "_rv_ld(S, 10 + k, 2, (n - k) * 16);" -> "R riscv64 DCE=0"
# mutant: any_store_is_its src/backend/common/operand_words.cyr _ow_stored "    if (load32(_codebuf_base + _efl_store_cp - 4) == w) { return 1; }\n    return 0;" => "    return 1;" -> "R aarch64 DCE=0"
# mutant: a64_landing_forgets_no_store src/backend/aarch64/jump.cyr EPATCH "    _efl_store_cp = 0 - 1;\n" => "" -> "R aarch64 DCE=0"
# mutant: rv_landing_forgets_no_store src/backend/riscv64/jump.cyr EPATCH "    _efl_store_cp = 0 - 1;\n" => "" -> "R riscv64 DCE=0"
# mutant: a64_slot_loaded src/backend/aarch64/emit.cyr EFLSTORE "        _efl_store_cp = GCP(S);\n" => "" -> "W aarch64 var x = a + b; return x - i"
# mutant: rv_slot_loaded src/backend/riscv64/emit.cyr EFLSTORE "{ _efl_store_cp = GCP(S); }" => "{ }" -> "W riscv64 var x = a + b; return x - i"
# mutant: a64_twelve_bits src/backend/aarch64/emit.cyr _a64_kimm " || (v > 4095 && (v & 4095) != 0)" => "" -> "R aarch64 DCE=0"
# mutant: a64_below_0_the_same src/backend/aarch64/emit.cyr _a64_kimm "w = w ^ 0x40000000; " => "" -> "R aarch64 DCE=0"
# mutant: a64_all_ones src/backend/aarch64/emit.cyr _a64_klog " || _kfold_v == 0 - 1" => "" -> "R aarch64 DCE=0"
# mutant: a64_movk_ignored src/backend/aarch64/emit.cyr _bow_keval "        _kfold_v = (_kfold_v & (0 - 1 - (0xFFFF << (((w >> 21) & 3) * 16)))) | v;\n" => "" -> "R aarch64 DCE=0"
# mutant: a64_gap_in_the_ones src/backend/aarch64/emit.cyr _a64_klog "    if ((m & (m + 1)) != 0) { return 0; }\n" => "" -> "R aarch64 DCE=0"
# mutant: a64_ones_not_moved src/backend/aarch64/emit.cyr _a64_klog "(((64 - n) & 63) << 16)" => "((n & 63) << 16)" -> "R aarch64 DCE=0"
# mutant: a64_count_past_63 src/backend/aarch64/emit.cyr _a64_shr "((_kfold_v & 63) << 16)" => "(_kfold_v << 16)" -> "R aarch64 DCE=0"
# mutant: a64_cset_stays src/backend/aarch64/emit.cyr ESETCC_FUSE "if (_setcc_end < 8 || GCP(S) != _setcc_end) { return 0; }" => "return 0;" -> "W aarch64 if (a < 100) { return 1; }"
# mutant: a64_constant_loaded src/backend/common/operand_words.cyr _ow_pop "    _kfold_st = GCP(S);\n" => "" -> "W aarch64 a & 255"
# mutant: rv_twelve_bits src/backend/riscv64/emit.cyr _rv_kop "    if (_rv_imm12(v) == 0) { return 0; }\n" => "    if (v > 4095) { return 0; }\n    if (v > 2047) { v = v - 4096; }\n" -> "R riscv64 DCE=0"
# mutant: rv_subtracts_wrong src/backend/riscv64/emit.cyr _rv_kop "    if (neg == 1) { v = 0 - v; }\n" => "" -> "R riscv64 DCE=0"
# mutant: rv_any_constant_is_0 src/backend/riscv64/jump.cyr ECMPR "if (_kfold_v == 0) {" => "if (_kfold_v < 2) {" -> "R riscv64 DCE=0"
# mutant: rv_zero_loaded src/backend/riscv64/jump.cyr ECMPR "if (_kfold_v == 0) {" => "if (S == 0) {" -> "W riscv64 switch (a) { case 0: return 1; }"
# mutant: outer_push_not_found src/backend/common/operand_words.cyr _ow_at "load64(_ow_ps + (d & 63) * 8)" => "_last_push_cp" -> "W riscv64 load16(a + b * 2)"
# mutant: leaf_reads_a0 src/backend/riscv64/emit.cyr _bow_use "return 5; }         # an immediate operand; a load" => "return 1; }" -> "R riscv64 DCE=0"
# mutant: leaf_reads_x0 src/backend/aarch64/emit.cyr _bow_use_mem "    var r = 4;\n" => "    var r = 0;\n" -> "R aarch64 DCE=0"
# mutant: a64_odd_offset src/backend/aarch64/emit.cyr _a64_mem "(k & ((1 << sz) - 1)) == 0 && " => "" -> "R aarch64 DCE=0"
# mutant: a64_unscaled_too_far src/backend/aarch64/emit.cyr _a64_mem "k <= 255" => "k <= 511" -> "R aarch64 DCE=0"
# mutant: address_waits_for_the_stack src/backend/common/operand_words.cyr _ow_pop_at "    if (p < 0 || p >= c) { return 0; }\n" => "    return 0;\n" -> "W riscv64 s.y = v"
# mutant: a64_wipe_stands_still src/backend/aarch64/emit.cyr EADDIMM_X1 "    val = val + _a64_behind(S);\n" => "" -> "R aarch64 DCE=0"
# mutant: rv_wipe_stands_still src/backend/riscv64/emit.cyr EADDIMM_X1 "val + _rv_behind(S)" => "val" -> "R riscv64 DCE=0"
# mutant: a64_low_half_taken src/backend/aarch64/emit.cyr _a64_lo12 "    return 1;\n" => "    return 0;\n" -> "U aarch64 read through"
# mutant: a64_index_not_scaled src/backend/aarch64/emit.cyr _a64_load "else { w = 0x38217800; }" => "else { w = 0x38216800; }" -> "R aarch64 DCE=0"
# mutant: a64_other_scale src/backend/aarch64/emit.cyr _a64_load "w == (0x8B010000 | (sz << 10))" => "(w & 0xFFFFE3FF) == 0x8B010000" -> "R aarch64 DCE=0"
# mutant: a64_address_kept src/backend/aarch64/emit.cyr _a64_load "if (c >= 8 && c != _fx_lbl) {" => "if (c < 0) {" -> "W aarch64 load64(a + 8)"
# mutant: a64_label_before_load src/backend/aarch64/emit.cyr _a64_load "c >= 8 && c != _fx_lbl" => "c >= 8" -> "R aarch64 DCE=0"
# mutant: lift_over_a_branch src/backend/common/operand_words.cyr _ow_lift "if (at < 4 || _fx_lbl >= at" => "if (at < 4" -> "R riscv64 DCE=0"
# mutant: lift_loses_the_step src/backend/aarch64/emit.cyr _a64_store "{ k = 0; }\n    EW(S, _a64_mem(sz, 0, 1, k));" => "{ k = 0; }\n    EW(S, _a64_mem(sz, 0, 1, 0));" -> "R aarch64 DCE=0"
# mutant: a64_subtracts_wrong src/backend/aarch64/emit.cyr _a64_stepk "return 0 - ((w >> 10) & 4095);" => "return (w >> 10) & 4095;" -> "R aarch64 DCE=0"
# mutant: rv_offset_lost src/backend/riscv64/emit.cyr _rv_from "        off = off + k;\n" => "        off = k;\n" -> "R riscv64 DCE=0"
# mutant: rv_offset_too_far src/backend/riscv64/emit.cyr _rv_from "_rv_imm12(off + k) == 0 || " => "" -> "R riscv64 DCE=0"
# mutant: rv_label_before_load src/backend/riscv64/emit.cyr _rv_from "if (c < 8 || c == _fx_lbl) { break; }" => "if (c < 8) { break; }" -> "R riscv64 DCE=0"
# mutant: rv_half_of_a_fn src/backend/riscv64/emit.cyr _rv_from " || h == 3) { break; }" => ") { break; }" -> "U riscv64 read through"
# mutant: a64_constant_index_wraps src/backend/aarch64/emit.cyr ESHLIMM " && v <= 0xFFFF" => "" -> "R aarch64 DCE=0"
# mutant: a64_shifted_over_a_branch src/backend/aarch64/emit.cyr ESHLIMM "c >= 4 && c != _fx_lbl" => "c >= 4" -> "R aarch64 DCE=0"
# mutant: rv_constant_index_wraps src/backend/riscv64/emit.cyr ESHLIMM " && _rv_imm12(v) == 1" => " && _rv_imm12(v) * 0 == 0" -> "R riscv64 DCE=0"
# mutant: constant_step_kept src/backend/common/operand_words.cyr _ow_drop "    if (_fx_lbl > _ow_ixw || _ow_w_only(_ow_ixw, GCP(S)) == 0) { return 0; }\n" => "    return 0;\n" -> "W riscv64 q[3]"
# mutant: rounds_down src/backend/aarch64/emit.cyr EDIVPOW2 "((64 - k) << 10)" => "((63 - k) << 10)" -> "D aarch64"
# mutant: remainder_of_the_other_sign src/backend/aarch64/emit.cyr - "var _BOW_MODEND = 0xDA814400;" => "var _BOW_MODEND = 0xDA815400;" -> "D aarch64"
# mutant: rv_rounds_down src/backend/riscv64/emit.cyr _rv_pow2_bias "5, 11, 11, 64 - k)" => "5, 11, 11, 63 - k)" -> "D riscv64"
# mutant: rv_eleven_bits src/backend/riscv64/emit.cyr EANDPOW2 "10, 10, 64 - k));                               # srli" => "10, 10, 63 - k));                               # srli" -> "D riscv64"
# mutant: any_even_is_a_power src/backend/common/operand_words.cyr _ow_kpow2 "(_kfold_v & (_kfold_v - 1)) != 0" => "(_kfold_v & 1) != 0" -> "D aarch64"
# mutant: sign_ignored_for_any_constant src/backend/common/operand_words.cyr _ow_modz "_kfold_v != 0 || " => "" -> "R aarch64 DCE=0"
# mutant: sign_ignored_for_any_operator src/backend/aarch64/emit.cyr ESETCC "if (op == 17 || op == 18) { _ow_modz(S); }" => "_ow_modz(S);" -> "R aarch64 DCE=0"
# mutant: flags_of_another_word src/backend/aarch64/emit.cyr ETESTAZ "c >= 4 && c != _fx_lbl" => "c >= 4" -> "R aarch64 DCE=0"
# mutant: rv_le_is_lt src/backend/riscv64/jump.cyr _rv_setk "    if (op == 21) { i = k + 1; }\n" => "" -> "R riscv64 DCE=0"
# mutant: rv_past_the_field src/backend/riscv64/jump.cyr _rv_setk "_rv_imm12(k) == 0 || _rv_imm12(i) == 0" => "_rv_imm12(k) == 0" -> "R riscv64 DCE=0"
# mutant: rv_not_turned_round src/backend/riscv64/jump.cyr _rv_setk "    if (_rv_setk_two(op) == 1) { EW(S, _rv_set2(op)); }\n" => "" -> "R riscv64 DCE=0"
# mutant: rv_constant_forgotten src/backend/riscv64/jump.cyr ESETCC_FUSE "        _rv_addi(S, 11, 0, _rv_sk);                        # li a1, K\n" => "" -> "R riscv64 DCE=0"
# mutant: rv_comparison_loads src/backend/riscv64/jump.cyr ESETCC "    if (_rv_setk(S, op) == 0) {\n" => "    if (S != 0) {\n" -> "W riscv64 a <= 100"
# mutant: pad_left src/backend/aarch64/fixup.cyr FIXUP "    if ((cp & 7) != 0) { EW(S, 0xD503201F); }\n" => "" -> "P aarch64"
# mutant: rv_pad_left src/backend/riscv64/fixup.cyr FIXUP "    if ((GCP(S) & 7) != 0) { EW(S, 0x00000013); }   # nop\n" => "" -> "P riscv64"
# mutant: second_register_kept src/backend/common/operand_words.cyr _ow_pop "    if (_ow_clear(p, c - 4, k, _BOW_R1) == 0) { return 0; }\n" => "" -> "R aarch64 DCE=0"
# mutant: address_run_over src/backend/common/operand_words.cyr _ow_popc "    if (_ow_clear(p, c, k, _BOW_R1) == 0) { return 0; }\n" => "" -> "R riscv64 DCE=0"
# mutant: pushed_value_not_followed src/backend/common/operand_words.cyr _ow_popc "    if (li == 1) { _ow_ren_in(p, c, _BOW_R0, _BOW_R1); }\n" => "" -> "R aarch64 DCE=0"
# mutant: step_lifted_from_its_reader src/backend/common/operand_words.cyr _ow_popc "            if (li == 0) {\n" => "            if (li < 2) {\n" -> "R riscv64 DCE=0"
# mutant: pushed_value_renamed src/backend/common/operand_words.cyr _ow_ren "        if (on == 1) { x = _ow_rd(w, u, a, n); }\n" => "        x = _ow_rd(w, u, a, n);\n" -> "R aarch64 DCE=0"
# mutant: value_run_over src/backend/common/operand_words.cyr _ow_pop_at "        if (m == c) { if (_ow_clear(p, c, k, _BOW_R0) == 0) { return 0; } }\n" => "        if (m == c) { }\n" -> "R aarch64 DCE=0"
# mutant: any_spare src/backend/common/operand_words.cyr _ow_free "    k = _BOW_SPARE & (0 - 1 - k);\n" => "    k = _BOW_SPARE;\n" -> "R riscv64 DCE=0"
# mutant: one_level src/backend/common/operand_words.cyr _ow_clear "    var f = _ow_free(k);\n" => "    var f = _ow_free(k);\n    if ((k & _BOW_SPARE) != 0) { return 0; }\n" -> "W aarch64 a - (b - (i - (v - (a - (b - i)))))"
# mutant: arguments_stop_at_a_step src/backend/common/operand_words.cyr _ow_args "        if (_ow_args_clear(q, h, k, j) == 0) { break; }\n" => "        if ((k & (k - 1)) != 0) { break; }\n" -> "W riscv64 f3(a + b, i * v, b - v)"
# mutant: earlier_argument_run_over src/backend/common/operand_words.cyr _ow_args_clear "    while (i <= j) {\n" => "    while (i <= j && i < 2) {\n" -> "R aarch64 DCE=0"
# mutant: argument_in_the_next_register src/backend/common/operand_words.cyr _ow_args "        if (at >= 4 && _fx_lbl < at) { r = _ow_ret(S, at - 4, _BOW_R0 + j); }\n" => "        if (at >= 4 && _fx_lbl < at) { r = _ow_ret(S, at - 4, _BOW_R0 + j - 1); }\n" -> "R riscv64 DCE=0"
# mutant: argument_behind_a_branch src/backend/common/operand_words.cyr _ow_args "        if (at >= 4 && _fx_lbl < at) {" => "        if (at >= 4) {" -> "K aarch64"
# mutant: half_an_address src/backend/common/operand_words.cyr _ow_ret "(_bow_use(w) & 67) != 1" => "(_bow_use(w) & 3) != 1" -> "R aarch64 DCE=0"
# mutant: spare_given_twice src/backend/common/operand_words.cyr _ow_args_clear "            k = k | (1 << f);\n" => "" -> "R riscv64 DCE=0"
# mutant: a64_second_word_alone src/backend/aarch64/emit.cyr _bow_use_imm "{ return 3; }" => "{ return 1; }" -> "N aarch64"
# mutant: a64_half_of_a_fn src/backend/aarch64/emit.cyr _a64_half "    if (r >> 56 != 0) { return 0; }\n" => "    if (r >> 56 == 3) { return 1; }\n    if (r >> 56 != 0) { return 0; }\n" -> "U aarch64 read through"
# CHANGELOG [6.8.7] [6.8.8]
set -u
ulimit -c 0
G=operands_off_the_stack
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: $G: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
export WINEPREFIX="$T/wine"   # drivers.inc asks it of every gate that runs a program; no PE is run here
trap '_wine_down "$WINEPREFIX"; rm -rf "$T"' EXIT
unset CYRIUS_DCE CYRIUS_RELEASE CYRIUS_BOUNDS CYRIUS_PIE CYRIUS_MACHO_ARM CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_ASYNC 2>/dev/null || :
export CYRIUS_COVERAGE_FILE="$T/cov"   # where a program built with CYRIUS_COVERAGE=1 writes what it ran
TEST=tests/tcyr/crossos/$G.tcyr
DIV=tests/tcyr/crossos/divide_by_constant_power_of_two.tcyr
[ -f "$TEST" ] && [ -f "$DIV" ] || { echo "FAIL: $G: no $TEST, or no $DIV"; exit 1; }
skips=0
skip() { skips=$((skips + 1)); echo "  SKIP: $1"; }

# --- the shapes: <body>|<aarch64>|<riscv64>, the instructions of the body less those of `return 0;`, of which one is the
# value's. Every fn takes the same four parameters, so their frames are the same.
cat > "$T/table" <<'EOT'
return a + b;|3|3
return a - g;|4|4
return g - a;|4|4
return a - 7;|2|2
return a + 4000;|2|4
return a & 255;|2|2
return a ^ 6;|2|2
return a & 0xFFFFFFFF;|2|5
return a - 65536;|2|3
return a << 3;|2|2
return a >>> 63;|2|2
return a - (b - i);|5|5
return a - (b - (i - (v - (a - (b - i)))));|13|13
return (a + b) * (i - v);|7|7
return a - i % 7;|6|5
return (a < b) + (i == 7);|8|7
return a - (b * 8 + 1);|5|5
return a < b;|4|3
return q[i];|3|5
return q[3];|2|2
return e[2];|3|3
return e[0];|2|2
return gs.x;|2|2
return load8("ab");|2|2
e[5] = v;|4|4
return e[i] - a;|6|8
return s.y;|2|2
return b - s.y;|4|4
return load64(a + b);|3|4
return load64(a + 8);|2|2
return load16(a + b * 2);|3|5
return load64(a + b * 8 + 16);|4|5
return f(a, b);|4|6
return f3(a + b, i * v, b - v);|11|13
return f3(f(a, b), g, i);|8|10
return f3(a, f(b, i), v);|10|14
return f6(a, b, i, v, a, b);|8|10
b8[i] = v;|6|6
b8[3] = v;|4|4
q[i] = v;|5|6
store64(a + 8, v);|4|4
s.y = v;|3|3
gs.y = v;|4|4
store8(a + 4095, v);|4|7
store64(a + b * 8, v);|6|7
q[i] = b * 3 + v;|9|10
q[i] += v;|7|8
q[i + 1] = q[i] - v;|10|13
s.y += b - v;|8|8
return a < 100;|3|2
return a <= 100;|3|2
return a >= 100;|3|3
return a > 100;|3|3
return a == 100;|3|3
return a != 100;|3|3
return a == 0;|3|2
return a > 0;|3|2
if (a == b) { return 1; }|6|7
if (a < 100) { return 1; }|5|7
if (a == 0) { return 1; }|5|6
if (a == 0 - 1) { return 1; }|5|7
switch (a) { case 0: return 1; }|7|9
if (a < 8192) { return 1; }|5|7
return a / b;|3|5
return a % b;|4|3
return a / 8;|4|5
return a % 8;|5|6
return a / 0x100000;|4|5
return a % 7;|4|3
return a / 7;|3|3
if (a % 8 == 0) { return 1; }|5|7
var x = a + b; return x - i;|6|6
EOT
{
    echo 'struct S2 { x: i64; y: i64; }'
    echo 'var g = 5;'; echo 'var gs: S2 = S2 { 1, 2 };'; echo 'var b8: u8[16];'; echo 'var e: i64[4];'
    echo 'fn f(x, y): i64 { return x; }'
    echo 'fn f3(x, y, z): i64 { return x; }'
    echo 'fn f6(x, y, z, u, v, w): i64 { return x; }'
    echo 'fn s0(a, b, i, v): i64 { return 0; }'
    n=0
    while IFS='|' read -r body _; do
        n=$((n + 1)); p='a, b, i, v'
        case $body in *q\[*) p='q: *i64, b, i, v' ;; *gs.y*) ;; *s.y*) p='s: *S2, b, i, v' ;; esac
        case $body in *return*';') z='' ;; *) z=' return 0;' ;; esac
        echo "fn s$n($p): i64 { $body$z }"
    done < "$T/table"
    echo 'fn end(a): i64 { return a; }'
    echo 'syscall(60, end(0));'
} > "$T/shapes.cyr"
NSHAPE=$(grep -c . "$T/table")
[ "$NSHAPE" -ge 72 ] || bad "W: the table has lost rows ($NSHAPE)"

# sizes <driver>: "<fn> <instructions>" for each fn of the program, from the addresses CYRIUS_SYMS writes, in address order
sizes() {
    CYRIUS_SYMS="$T/syms" "$T/$1" < "$T/shapes.cyr" > "$T/shapes" 2> "$T/shapes.err" && [ -s "$T/shapes" ] || return 1
    awk '{ print $1, $NF }' "$T/syms" | sort | while read -r at name; do
        at=$((0x${at#0x})); [ -z "${pn:-}" ] || echo "$pn $(((at - pa) / 4))"
        pn=$name; pa=$at
    done
}

# --- the check in the compiler
cat > "$T/audit.cyr" <<'EOT'

fn _ow_audit(S, h, c): i64 {
    var q = h - 4;
    while (q >= 0 && q >= h - 1024) {
        var t = _backend_rel_at(q, c);
        if (t >= h && t <= c) {
            PRSTR("AUDIT: the code at "); PRNUM(h); PRSTR(" or before it is changed, and the branch at "); PRNUM(q); PRSTR(" lands in it\n");
            _die(1);
        }
        q = q - 4;
    }
    return 0;
}
EOT
# audited <driver> <out> [blind]: that driver with the check in it, and with no emitter's landing said (blind)
audited() {
    rm -rf "$T/au"; mkdir "$T/au" && cp -r src lib "$T/au/" || return 1
    o="$T/au/src/backend/common/operand_words.cyr"
    [ "$(grep -c '^fn _ow_ret(S, at, r): i64 {$' "$o")" = 1 ] && [ "$(grep -c '^    return have & ' "$o")" = 1 ] || return 1
    # A word that is changed alone: nothing lands behind it. A run that is taken: nothing lands in it.
    awk '/^    return have & / { print "    _ow_audit(S, p0, c);" }
         { print }
         /^fn _ow_ret\(S, at, r\): i64 \{$/ { print "    _ow_audit(S, at + 4, GCP(S));" }
         /^fn _ow_run\(S, p, c\): i64 \{$/ { print "    var p0 = p;" }' "$o" > "$T/o" && cat "$T/o" "$T/audit.cyr" > "$o"
    if [ "${3:-}" = blind ]; then
        for f in "$T"/au/src/backend/aarch64/emit.cyr "$T"/au/src/backend/riscv64/emit.cyr; do
            sed '/^ *_fx_lbl = GCP(S); .*(common\/operand_words.cyr)$/d' "$f" > "$T/o" && cat "$T/o" > "$f"
        done
    fi
    (cd "$T/au" && "$CC" < "src/$1.cyr") > "$2" 2> "$T/au.err" && [ -s "$2" ] && chmod +x "$2"
}
# heard <compiler> <VAR=value> <file>: 0 when the check speaks. A compile that fails without it is a red row's.
broke=""
heard() {
    hrc=0; env "$2" "$1" < "$3" > /dev/null 2> "$T/heard" || hrc=$?
    if grep -aq '^AUDIT' "$T/heard"; then return 0; fi
    [ $hrc -eq 0 ] || broke="$broke $3($2)"
    return 1
}
KFILES="$TEST tests/tcyr/crossos/u128_compare_all_bits.tcyr tests/tcyr/crossos/binop_one_word_operand.tcyr"
KFILES="$KFILES $(grep -rlE 'syscall\((n|k|nr|num|sc)[a-z0-9_]*,' tests/tcyr --include='*.tcyr' | sort | head -n 20 | tr '\n' ' ')"

cat > "$T/undef.cyr" <<'EOT'
var tab: i64[4];
fn k(x): i64 { if (x == 77) { return nofn(3); } return 0; }
fn f(x): i64 { if (x == &nofn) { return 7; } return 9; }
fn h(x): i64 { return x ^ &nofn; }
fn m(x, y): i64 { return mulh64(&nofn, x); }
fn t(i): i64 { tab[i] = &nofn; return tab[i] + 1; }
fn two(a, b): i64 { return a - b; }
fn c(x): i64 { return two(x, &nofn); }
fn dead(x): i64 { return x * 3 + nofn(x); }
var b = 0;
if (f(0) != 7) { b = b + 1; }
if (h(4) != 4) { b = b + 2; }
if (m(0 - 1, 1 << 40) != 0) { b = b + 4; }
if (t(2) != 1) { b = b + 8; }
if (c(5) != 5) { b = b + 16; }
if (k(1) != 0) { b = b + 32; }
syscall(60, b);
EOT
cat > "$T/coro.cyr" <<'EOT'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"
async fn step(x) { return x; }
async fn body(a, b): i64 {
    var x = a;
    var y = b * 2;
    var t = await step(x);
    y = y - t;
    return (x - y) * 1000 + (x << y) + await step(y) - x;
}
fn main(): i64 {
    alloc_init();
    var c = body(9, 6);
    future_force(c);   # each of the two awaits hands back once
    future_force(c);
    if (future_force(c) != 6000 + 72 + 3 - 9) { return 1; }
    return 0;
}
syscall(60, main());
EOT

for d in $(drv_distinct backend); do
    t=$(drv "$d" backend)
    grep -q '^include "src/backend/common/operand_words.cyr"' "src/$d.cyr" || continue
    case $t in aarch64) col=2 ;; riscv64) col=3 ;; *) bad "W $t: it includes operand_words.cyr, and the table has no column for it"; continue ;; esac
    rc=0; drv_cc "$d" "$T" || rc=$?
    if [ $rc -ne 0 ]; then bad "W $t: $DRV_WHY"; continue; fi

    if sizes "$d" > "$T/sizes"; then
        ref=$(awk '$1 == "s0" { print $2 }' "$T/sizes"); n=0
        while IFS='|' read -r body a64 rv64; do
            n=$((n + 1)); want=$a64; [ $col = 3 ] && want=$rv64
            got=$(awk -v f="s$n" '$1 == f { print $2 }' "$T/sizes")
            case $body in *return*';') one=1 ;; *) one=0 ;; esac
            row=$(echo "$body" | sed 's/^return //; s/;$//')
            if [ -z "$got" ] || [ -z "$ref" ]; then bad "W $t $row: the fn is not in CYRIUS_SYMS's list"; continue; fi
            got=$((got - ref + one))
            if [ "$got" -gt 0 ] && [ "$got" -le "$want" ]; then ok "W $t $row: $got"
            else bad "W $t $row: $got instructions, at most $want"; fi
        done < "$T/table"
    else bad "W $t: the shapes do not compile: $(grep -m1 -a '^error' "$T/shapes.err")"; fi

    # The code ends in the exit's system call. One with an even number of words has no pad.
    why=""; pads=0
    for x in '' 'h(1);' 'h(70000);' 'h(1); h(70000);' 'h(0x100010001);'; do
        printf '%s\n' 'fn f(a, b): i64 { return a + b; }' 'fn h(a): i64 { return 7; }' "$x" 'syscall(60, f(1, 3));' > "$T/pad.cyr"
        "$T/$d" < "$T/pad.cyr" > "$T/p" 2> "$T/p.err" || { why="$why does not compile"; break; }
        sh=$(od -An -v -tu8 -j40 -N8 "$T/p" | tr -d ' ')   # .text is the first section: its offset, its size
        end=$(($(od -An -v -tu8 -j$((sh + 88)) -N8 "$T/p") + $(od -An -v -tu8 -j$((sh + 96)) -N8 "$T/p")))
        w=$(od -An -v -tx4 -j$((end - 8)) -N8 "$T/p" | tr -s ' ')
        case $w in
            *" d503201f" | *" 00000013") pads=$((pads + 1)) ;;
            *" d4000001" | *" 00000073") ;;
            *) why="$why$w" ;;
        esac
    done
    if [ -z "$why" ] && [ $pads -gt 0 ]; then ok "P $t: $pads programs with a pad"; else bad "P $t: the code ends in:$why ($pads programs with a pad)"; fi

    if audited "$d" "$T/loud" && audited "$d" "$T/blind" blind; then
        modes="X_=1 CYRIUS_BOUNDS=1 CYRIUS_PIE=1 CYRIUS_COVERAGE=1"
        [ "$t" = aarch64 ] && modes="$modes CYRIUS_MACHO_ARM=1"
        why=""; seen=0; nf=0; broke=""
        for f in $KFILES; do
            nf=$((nf + 1))
            for e in $modes; do
                if heard "$T/loud" "$e" "$f"; then why="$why $f($e)"; fi
                if heard "$T/blind" "$e" "$f"; then seen=$((seen + 1)); fi
            done
        done
        if [ -n "$broke" ]; then bad "K $t: these do not compile:$broke"; fi
        if [ -z "$why" ]; then ok "K $t: $nf files"; else bad "K $t: a branch lands behind a word that is changed:$why"; fi
        if [ $seen -gt 0 ]; then ok "K $t sees it: $seen compiles without the landings"; else bad "K $t sees it: no program holds the shape"; fi
    else bad "K $t: the compiler with the check does not build: $(grep -m1 -a '^error' "$T/au.err" 2>/dev/null)"; fi

    rc=0; drv_runs "$d" || rc=$?
    if [ $rc -ne 0 ]; then skip "U R D C $t: $DRV_WHY"; continue; fi
    for e in "DCE=0 PIE=0" "DCE=1 PIE=0" "DCE=0 PIE=1" "DCE=1 PIE=1"; do
        rc=0; env $(echo "$e" | sed 's/\([A-Z]*=\)/CYRIUS_\1/g') "$T/$d" --allow-undef < "$T/undef.cyr" > "$T/u" 2> "$T/u.err" || rc=$?
        if [ $rc -ne 0 ] || [ ! -s "$T/u" ]; then bad "U $t $e: does not compile"; continue; fi
        chmod +x "$T/u"; drv_run "$d" "$T" "$T/u" > /dev/null 2>&1 || rc=$?
        if [ $rc -eq 0 ]; then ok "U $t $e"; else bad "U $t $e: exit $rc (a bit for each of the six uses)"; fi
    done
    echo 'fn k(x): i64 { if (x == 77) { return nofn(3); } return 0; } syscall(60, load64(&nofn) + k(1));' > "$T/undef2.cyr"
    rc=0; "$T/$d" --allow-undef < "$T/undef2.cyr" > "$T/u" 2> "$T/u.err" || rc=$?
    if [ $rc -ne 0 ] || [ ! -s "$T/u" ]; then bad "U $t read through: does not compile"; else
        chmod +x "$T/u"; (drv_run "$d" "$T" "$T/u") > /dev/null 2>&1 || rc=$?
        if [ $rc -ge 128 ]; then ok "U $t read through"; else bad "U $t read through: exit $rc, and not by a signal"; fi
    fi
    cat > "$T/number.cyr" <<'EOT'
fn put(v): i64 { store64(0x20010008, v * 3); return load64(0x20010008); }
fn narrow(v, i): i64 { store8(0x20010018 + i, v - 1); store32(0x20012344, v - (i - 5)); return load8(0x2001001B) * 1000 + load32(0x20012344); }
if (syscall(9, 0x20010000, 12288, 3, 0x32, 0 - 1, 0) != 0x20010000) { syscall(60, 9); }   # mmap: private, at that address
syscall(60, (put(14) != 42) + (narrow(100, 3) != 99102) * 2);
EOT
    rc=0; "$T/$d" < "$T/number.cyr" > "$T/u" 2> "$T/u.err" || rc=$?
    if [ $rc -ne 0 ] || [ ! -s "$T/u" ]; then bad "N $t: does not compile"; else
        chmod +x "$T/u"; (drv_run "$d" "$T" "$T/u") > /dev/null 2>&1 || rc=$?
        if [ $rc -eq 0 ]; then ok "N $t"; else bad "N $t: exit $rc (9: no memory at that address)"; fi
    fi
    for e in DCE=0 PIE=1 BOUNDS=1 COVERAGE=1; do   # a coverage build counts with `push; load what it points at; add; pop`
        rc=0; env "CYRIUS_$e" "$T/$d" < "$TEST" > "$T/r" 2> "$T/r.err" || rc=$?
        if [ $rc -ne 0 ] || [ ! -s "$T/r" ]; then bad "R $t $e: does not compile"; continue; fi
        chmod +x "$T/r"; (cd "$T" && DRV_TIMEOUT=60 drv_run "$d" "$T" "$T/r") > "$T/r.out" 2>&1 || rc=$?
        if [ $rc -eq 0 ] && grep -aqE '^[1-9][0-9]+ passed, 0 failed' "$T/r.out"; then ok "R $t $e"
        else bad "R $t $e: exit $rc"; { grep -a 'FAIL' "$T/r.out" || :; } | sed -n 1,5p; fi
    done
    rc=0; "$T/$d" < "$DIV" > "$T/d" 2> "$T/d.err" || rc=$?
    if [ $rc -ne 0 ] || [ ! -s "$T/d" ]; then bad "D $t: does not compile"; else
        chmod +x "$T/d"; drv_run "$d" "$T" "$T/d" > "$T/d.out" 2>&1 || rc=$?
        if [ $rc -eq 0 ] && grep -aqE '^[1-9][0-9]+ passed, 0 failed' "$T/d.out"; then ok "D $t"
        else bad "D $t: exit $rc"; { grep -a 'FAIL' "$T/d.out" || :; } | sed -n 1,5p; fi
    fi
    rc=0; CYRIUS_ASYNC=1 "$T/$d" < "$T/coro.cyr" > "$T/c" 2> "$T/c.err" || rc=$?
    if [ $rc -ne 0 ] || [ ! -s "$T/c" ]; then bad "C $t: does not compile: $(grep -m1 -a '^error' "$T/c.err")"; else
        chmod +x "$T/c"; drv_run "$d" "$T" "$T/c" > /dev/null 2>&1 || rc=$?
        if [ $rc -eq 0 ]; then ok "C $t"; else bad "C $t: exit $rc"; fi
    fi
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "SKIP: $G: $skips target(s) could not run here; every row that ran is green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: operands and arguments that are straight code stay off the stack, and no word a branch skips is changed"
exit 0
