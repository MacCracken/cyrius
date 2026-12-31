#!/bin/sh
# struct_value_loop_cost.sh — 6.8.0: what a struct value costs in a pair loop, against the same loop on f64 locals
# (docs/development/issues/archived/2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md).
#
# WHY. pravash's density loop on struct values (`var d: V3 = pi.pos - pj.pos;`, `len2(d)`) ran 2.33x the
# instructions of its f64-locals form. Part of it was the fields: an 8-byte field of a struct in the frame was read
# through a lea, an add and a load, and written through a push, lea, add, pop and store, where a local is one mov. A
# struct local named at frame slot li has its word k at slot li - k, so since 6.8.0 such a field (8 bytes, 8-aligned)
# is read and written at its slot: one EFLLOAD / EFLSTORE on every backend (src/frontend/parse/decl/field.cyr
# `_fld_slot`), in loads, stores, `OP=`, struct copies into and out of a field, a `*T` field's hop, a `Str` field's
# hop and an 8-byte `self`. The hand-inlined loop went from 135 instructions a pair to 114, the f64-fields form's.
# A narrow or f32 field, an offset no slot starts at (a packed struct), a global, a capture, a pointer-mode local
# and every local of a coroutine body (its heap frame ascends) keep the address form.
# The other part is the call: a fn with a struct parameter or result was never replayed, whatever `#inline` asked. Since
# 6.8.0 (B2) a marked one is (src/frontend/parse/fn/inline.cyr `_inl_param_in`, `_inl_dst`): its struct parameters and
# result copied as the call copies them, so `V3_sub(..)` and `len2(..)` by name went from 186 instructions a pair to 157.
# Since 6.8.0 (B3) a struct parameter the body only reads is not copied: each `a.f` reads its argument's field where it
# lives (`_ilsp_*`) — at its slot for a frame struct, through the pointer for `pi.pos` — when no later argument may
# have an effect and the body makes no call and stores only into its own locals: 157 a pair -> 122 (aarch64 132 -> 94).
# An argument that is no frame struct is read in place only where the body reads at most once a word (each read
# computes its address again), and through an address only where a read comes first on every path (a null one faults
# as the copy did).
# Since 6.8.0 (B4) the operator itself is replayed when its fn asked: `var d: V3 = pi.pos - pj.pos;` with V3_sub and
# len2 marked went from two calls a pair (163) to 126 (`_inl_op`): both operands read in place, the right one stepped
# over as the call's argument is, the left one's copy dropped when the right one can change nothing (its parse ran: the
# first word it loaded stays, 3 instructions). A method returning a struct over 8 bytes is replayed too, and a
# by-value `self` read in place (`_ilsp_plan`'s receiver).
# Since 6.8.0 (B6) the fields of a struct local whose address never escapes are register candidates: the picker barred
# every word of a struct local (and, after a replay, every slot one ever had), so `d`, the replay's `r` and `q` (a slot a
# replay gave back) stayed in the frame. A struct whose words only ever move at their own slots now gives each word an
# interval of its own (src/frontend/parse/fn/body_pass.cyr `_agg_bar`: a span is barred whole when any of its slots has a
# reference the picker cannot rewrite — `&a`, a struct passed or copied by its address, a pair's rdx half, a narrow
# field), an f64 word the float class's (`_agg_fw`), and `pi` / `pj` (`*P` locals) the general class's. With the box of a
# replayed `: f64` result left out (float_temporaries_in_xmm.sh (12)) the operator loop went from 119 to 96 a pair,
# 1.23x the f64 loop's 78 (the issue's acceptance: 1.25x, judged in (3)). What is left: pi's fields read again each
# pair (the f64 form hoists them by hand, 11), the replay's result copied into `d` (3: a3's copy), the left operand's
# first-word load and `_sc_post`'s (4, dead in the call path too). A straight-line fn now pays for a struct word in a
# callee-saved register what it pays for a local there (a save and a restore: `iadd` 24 -> 28, its locals' twin 28;
# `opair` 38 -> 46, its four words). 6.8.7: the x86 ceilings are lower, for an operator reads its right side where it lies and a
# load takes its own address (x86/opnd.cyr), and a call's arguments and a float element need no way round: the f64 loop 78 -> 58
# a pair, the operator loop 96 -> 67.
# riscv64 has no row: no local lives in a register there and a field's address and its load or store are not folded, so
# there is no count to hold.
#
# ROWS. Built by the compiler from src/ (GNU or LLVM objdump reads x86: FAIL by name without one).
#   (1) x86: `a.x += h` and the other field forms on a frame struct emit no lea, at instruction ceilings (a ratchet:
#       lower one when the code shrinks); an f32 field and a packed i64 keep theirs. (B6) `iadd`'s struct costs no
#       more than the same three locals (`iadd_s`): its words are given callee-saved registers as locals are.
#   (2) aarch64, cross-built: the same fns' instruction counts (each fn's size by CYRIUS_SYMS / 4).
#   (3) the pair loops (every pair takes the `r2 < h2` branch, so the loop is straight-line and its static
#       instructions, plus those of each fn it calls, are what one pair executes): f64 locals, struct fields
#       hand-inlined, struct values through an operator and `len2`, and (6.8.0, B2) the same two fns marked `#inline`
#       and called by name, replayed with their struct parameters and result copied (`named`: 186 a pair while they were
#       calls; 157 copying their struct parameters, B2), and (B4) the same two marked, the operator written `-`
#       (`opinl`) — ceilings, and one digest for all five. (B6) the issue's acceptance, judged: the operator loop
#       costs at most 1.25x the f64-locals loop; the unmarked loop's ratio (calls) is printed.
#   (4) CYRIUS_IR=1 builds the default build's bytes on the loops and the crossos rows.
#   (5) tests/tcyr/crossos/struct_field_frame_slots.tcyr and (6.8.0, B2) inline_struct_values.tcyr pass whole by
#       default and under CYRIUS_IR=3, CYRIUS_DCE=1,
#       CYRIUS_PIE=1, CYRIUS_BOUNDS=1, CYRIUS_COVERAGE=1 and CYRIUS_REGALLOC_PICKER_CAP=0, and the loops keep
#       their digest under each.
#   (6) a struct local across awaits in a suspending `async fn` (CYRIUS_ASYNC=1), read through `&v` too; and (B2)
#       replays of struct-valued fns there, and (B4) of an operator and a method; and (B6, a regression row) a struct
#       local's i64 and f64 words accumulated around a suspend in a loop against its address-taken twin.
#   (7) the crossos rows and the loops on aarch64 (qemu), cx (cxvm) and PE (wine).
#   (8) (6.8.0, B3) a struct parameter read in place: x86 and aarch64 instruction ceilings for an argument that is a
#       local, a local's field, a field through a `*T` parameter and through a global pointer, and a global, each read
#       once a word (no lea on x86), and the copy kept where the body reads a global twice a word, or on aarch64 a pointer's
#       struct (in place it cost more; on x86 up to four reads a word through a pointer cost less in place, 6.8.8); a null `*T`'s field passed to a body that reads it only on a path not taken faults, as
#       the copy did, and one read first faults too.
#   (9) (6.8.0, B4) operators and methods replayed: x86 instruction ceilings with no call and no lea for an operator on
#       local operands (a struct and a word result, a pair) and through pointers, one lea (the receiver's address, which
#       goes unused) for a method reading a by-value `self` in place and one returning 24 bytes; aarch64 ceilings.
#       6.8.7: `mmix` reads two of three fields through a pointer: a `self` that is copied costs it 5 more. `mlen` tells
#       that no longer, for the copy's fields may have float registers and the frame's may not.
#  (10) (6.8.0, B6) x86: a struct local of i64 words and one of f64 words, whose addresses never escape, hold their
#       words in registers through a loop (no frame reference in it); one whose address is taken (`&a`), one passed by
#       value to a call and one received as a 16-byte pair (rdx) keep theirs in the frame; the probe's value.
#
# MUTATION PROOF (re-run by programs/dev/mutate.cyr): no field at its slot (1, 3); word k at slot li + k, a narrow
# field at its slot, a packed i64 at a slot, a pointer-mode local's field at a slot (5); a coroutine's field at its
# stack slot (6). Not declared: a field store recorded to CYRIUS_IR=3 as a STORE_LOCAL (`_fld_st_slot`'s raw record
# dropped). Since 6.8.0 the dead-store pass ends its scan at every load through an address (src/common/ir.cyr
# `_ir_reads_mem`, declared by ir3_substrate_correctness.sh as reads_mem_ignored), so each guard alone keeps (5)'s
# "a slot store seen through &a" (`a.b = 20; t = p.b; a.b = 30;`) green; only both dropped fail it (got 2). One
# dropped changes IR=3's bytes, never a value: no row can tell, so no single mutant can stand for it.
# mutant: no_slot src/frontend/parse/decl/field.cyr _fld_slot "    if (w != 8) { return 0 - 1; }" => "    return 0 - 1;" -> "(1) cadd"
# mutant: slot_order src/frontend/parse/decl/field.cyr _fld_slot "    return li - k;" => "    return li + k;" -> "(5) default"
# mutant: narrow_at_slot src/frontend/parse/decl/field.cyr _fld_slot "    if (w != 8) { return 0 - 1; }" => "    if (w == 0) { return 0 - 1; }" -> "(5) default"
# mutant: packed_at_slot src/frontend/parse/decl/field.cyr _fld_slot "    if ((off & 7) != 0) { return 0 - 1; }\n" => "" -> "(5) default"
# mutant: ptrmode_at_slot src/frontend/parse/decl/field.cyr _fld_slot "    if (k >= GLSPAN(S, li)) { return 0 - 1; }" => "" -> "(5) default"
# mutant: coroutine_at_slot src/frontend/parse/decl/field.cyr _fld_slot "    if (_cur_fn_coro != 0) { return 0 - 1; }\n" => "" -> "(6)"
# The replay of a struct-valued fn (B2): its struct parameters refused again, so `named` is two calls a pair (3).
# A replayed pair left as an operator's unstamped left operand (5); a pair fn replayed in a coroutine body (6).
# mutant: lsc_unstamped src/frontend/parse/expr/term.cyr _lsc_free "    if (cls == 2) { if (t < 0) { return 0; } }" => "    if (cls == 2) { if (t < 0) { return 0; } }\n    if (cls == 1) { if (t < 0) { if (GFINL(S, fi) != 0) { return 0; } } }" -> "(5) default inline_struct_values"
# mutant: coro_pair_replayed src/frontend/parse/fn/inline.cyr _inl_coro_pair "    if (_cur_fn_coro != 1) { return 0; }" => "    return 0;" -> "(6) replays in a coroutine body"
# mutant: named_not_replayed src/frontend/parse/fn/inline.cyr _inl_ask_why "    if (GTI(S) - GFBS(S, fi) > 64) { return 2; }" => "    if (GTI(S) - GFBS(S, fi) > 64) { return 2; }\n    if (_inl_param_why(S) == 3) { return 3; }" -> "(3) named"
# Struct parameters read in place (B3): never (3, 8); each refusal dropped — a call, a store builtin, a later
# argument's effect (and a struct operator in it, a call of its fn), a field store into a global the body does not
# declare, a block's local taken for the global past it, a declared struct local with an initialiser (a handle), a
# struct operator in the body (a call of its fn; and its operand an untyped local given a struct, a struct field, a
# type parameter's local) — gives a wrong value (5); a write to the parameter or an
# `OP=` on it, a block's local of its name, a closure, and PARSE_FIELD_LOAD's redirect lost leave a read the scan
# counted unserved, which is refused by name, never read from the copy no one wrote (5); the read through a null
# address on a path not taken (8); the per-word rule (8); the offset of a field argument (5).
# mutant: inplace_off src/frontend/parse/fn/inline.cyr _ilsp_plan "    if (pc < 1 || pc > 6) { return 0; }" => "    return 0;" -> "(3) named"
# mutant: write_ok src/frontend/parse/fn/inline.cyr _ilsp_read "    if (t == 10 || t == 28 || t == 4) { return 0 - 1; }" => "    if (t == 10 || t == 28) { return 0 - 1; }" -> "internal: an inlined fn's struct parameter was not read where its argument is"
# mutant: call_ok src/frontend/parse/fn/inline.cyr _ilsp_tk "    if (c == 3) { if (un == 0) { return 0 - 1; } }" => "" -> "(5) default inline_struct_values"
# mutant: store_ok src/frontend/parse/fn/inline.cyr _ilsp_tk "    if (c == 0 || c == 8) { return 0 - 1; }" => "    if (c == 0) { return 0 - 1; }" -> "(5) default inline_struct_values"
# mutant: later_effect src/frontend/parse/fn/inline.cyr _ilsp_plan "        if (_ilsp_calm(S, load64(q + 32), load64(q + 40)) == 0) { calm = 0; }\n" => "" -> "(5) default inline_struct_values"
# mutant: operator_effect src/frontend/parse/fn/inline.cyr _ilsp_calm "    if (_span_may_write(S, b, e) == 1) { return 0; }\n" => "" -> "(5) default inline_struct_values"
# mutant: body_operator_ok src/frontend/parse/fn/inline.cyr _ilsp_body "        if (so == 3) { return 0 - 1; }\n" => "" -> "(5) default inline_struct_values"
# mutant: untyped_local_no_struct src/frontend/parse/fn/inline.cyr _ilsp_sv "        if (a == 4) { return _ilsp_ival(S, rec, bs, d + 3); }" => "        if (a == 4) { return 0; }" -> "(5) default inline_struct_values"
# mutant: struct_field_no_struct src/frontend/parse/fn/inline.cyr _ilsp_csv "            if (ft > 0) { return 1; }\n" => "" -> "(5) default inline_struct_values"
# mutant: type_param_scalar src/frontend/parse/fn/inline.cyr _ilsp_tsid "    return 0 - 1;" => "    return 0;" -> "(5) default inline_struct_values"
# mutant: own_any src/frontend/parse/fn/inline.cyr _ilsp_own_agg "    if (d < 0) { return 0 - 1; }" => "    if (d < 0) { return 0; }" -> "(5) default inline_struct_values"
# mutant: scope_flat src/frontend/parse/fn/inline.cyr _ilsp_decl "        if (t == 14) { d = d + 1; }\n" => "" -> "(5) default inline_struct_values"
# mutant: init_ok src/frontend/parse/fn/inline.cyr _ilsp_own_agg "    if (TOKTYP(S, d + 2) != 49 || TOKTYP(S, d + 4) != 5) { return 0 - 1; }" => "    if (TOKTYP(S, d + 2) != 49) { return 0 - 1; }" -> "(5) default inline_struct_values"
# mutant: opeq_ok src/frontend/parse/fn/inline.cyr _ilsp_read "    if (c == 5 || c == 6) { if (TOKTYP(S, j + 1) == 4) { return 0 - 1; } }" => "" -> "internal: an inlined fn's struct parameter was not read where its argument is"
# mutant: shadow_ok src/frontend/parse/fn/inline.cyr _ilsp_var "    if (STREQ(S, TOKVAL(S, i + 1), _inl_pw(rec, k, 0)) == 1) { return 0 - 1; }" => "" -> "internal: an inlined fn's struct parameter was not read where its argument is"
# mutant: closure_ok src/frontend/parse/fn/inline.cyr _ilsp_tk "    if (un == 1) { if (t == 35) { return 0 - 1; } }" => "" -> "internal: an inlined fn's struct parameter was not read where its argument is"
# mutant: late_null src/frontend/parse/fn/inline.cyr _ilsp_one "    if (_ilsp_addr(S, q) == 1) { if (_ilsp_early == 0) { return 0; } }" => "" -> "(8) a null"
# mutant: per_word_off src/frontend/parse/fn/inline.cyr _ilsp_one "    if (_ilsp_slot(S, q) == 0) { if (n > AGG_NSLOTS(S, _inl_pw(rec, k, 2)) * _ilsp_per(S, q)) { return 0; } }" => "" -> "(8) aarch64 pglob"
# mutant: pointer_read_once src/frontend/parse/fn/inline.cyr _ilsp_per "return 1 + 3 * _ilsp_addr(S, q);" => "return 1;" -> "(8) pmany"
# mutant: offset_lost src/frontend/parse/decl/field.cyr _field_load_on "    var off = FIELDOFF(S, si, fi) + xo;" => "    var off = FIELDOFF(S, si, fi);" -> "(5) default inline_struct_values"
# mutant: redirect_lost src/frontend/parse/decl/field.cyr PARSE_FIELD_LOAD "    if (_ilsp_cur != 0) { idx = _ilsp_base(S, idx); }" => "" -> "internal: an inlined fn's struct parameter was not read where its argument is"
# Operators and methods (B4): the operator not replayed (3); either operand's copy kept (3); the left one read in place
# though the right one writes it (5), a right operand that is a term taken for its first name (the rest of the term is
# then a syntax error, 5); the receiver's copy kept (9), or dropped though an argument writes it (5); a replayed struct
# result over 16 bytes given a hidden pointer push anyway, by an operator or a method (9).
# mutant: op_off src/frontend/parse/fn/inline.cyr _inl_op_ok "    if (_inl_w(rec, 1) != 2) { return 0; }" => "    return 0;" -> "(3) opinl"
# mutant: op_lhs_copied src/frontend/parse/fn/inline.cyr _ilsp_plan_op "    if (_ilsp_calm(S, rb, e) == 1) { m = m | _ilsp_one(S, fi, rec, 0, q0); }\n" => "" -> "(3) opinl"
# mutant: op_rhs_copied src/frontend/parse/fn/inline.cyr _ilsp_chain_end "    if (TOKTYP(S, rb) != 2) { return 0 - 1; }" => "    return 0 - 1;" -> "(3) opinl"
# mutant: op_lhs_calm src/frontend/parse/fn/inline.cyr _ilsp_plan_op "    if (_ilsp_calm(S, rb, e) == 1) { m = m | _ilsp_one(S, fi, rec, 0, q0); }" => "    m = m | _ilsp_one(S, fi, rec, 0, q0);" -> "(5) default inline_struct_values"
# mutant: op_term_rhs src/frontend/parse/fn/inline.cyr _ilsp_chain_end "    if (_op_opd_cont(S, rb, TOKTYP(S, j)) == 1) { return 0 - 1; }\n" => "" -> "(5) default: tests/tcyr/crossos/inline_struct_values.tcyr does not compile"
# mutant: self_copied src/frontend/parse/fn/inline.cyr _ilsp_plan "    if (p0 == 1) { if (load64(_ilsp_q(sp, 0) + 40) > 0) { s0 = 1; } }" => "" -> "(9) mmix"
# mutant: self_calm src/frontend/parse/fn/inline.cyr _ilsp_plan "    if (s0 == 1) { if (calm == 1) { m = m | _ilsp_one(S, fi, rec, 0, _ilsp_q(sp, 0)); } }" => "    if (s0 == 1) { m = m | _ilsp_one(S, fi, rec, 0, _ilsp_q(sp, 0)); }" -> "(5) default inline_struct_values"
# The aggregate bar (B6): re-imposed on every aggregate (3, 10); a span not tainted by the flags it is judged on (the
# float class's: a word reached through `&a` given a register, 5); the spans a replay's window registered ignored (the
# 6.7.23 vector copy's second word, and replays' parameter copies, 5); a replay window's f64 words not recorded for
# the float class (3).
# mutant: agg_bar_reimposed src/frontend/parse/fn/body_pass.cyr _agg_bar "            if (w > 0) { if (_agg_hit(li, w, taint, out) == 1) {" => "            if (w > 0) { if (1 == 1) {" -> "(10) gi"
# mutant: agg_taint_unread src/frontend/parse/fn/body_pass.cyr _agg_hit "            if (load8(taint + s) != 0) { return 1; }\n" => "" -> "(5) default inline_struct_values"
# mutant: agg_window_spans_ignored src/frontend/parse/fn/body_pass.cyr _agg_w "    if (_inl_any == 1 && _agg_span != 0) {" => "    if (_inl_any == 2 && _agg_span != 0) {" -> "(5) default inline_struct_values"
# mutant: agg_window_fw_lost src/frontend/parse/fn/inline.cyr _inl_win_end "    _agg_fw_take(S, lo, top);" => "" -> "(3) opinl"
# mutant: np_ignored src/frontend/parse/fn/call_agg.cyr _sc_pre "    if (_sc_np == 1) { return t; }   # 6.8.0: the replay's `return` copies into it (`_inl_dst`)\n" => "" -> "(9) osub"
# mutant: meth_np_unset src/frontend/parse/decl/field.cyr _field_load_on "        _sc_np = m_il;\n" => "" -> "(9) mneg"
# CHANGELOG [6.8.0]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
cd "$R" || { echo "FAIL: struct_value_loop_cost: cannot cd to $R"; exit 1; }
G=struct_value_loop_cost
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wine"
WHM="$T/whome"
. "$R/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL: $G: neither objdump nor llvm-objdump is installed - the instructions cannot be counted"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: $G: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"
ROW=tests/tcyr/crossos/struct_field_frame_slots.tcyr
ROW2=tests/tcyr/crossos/inline_struct_values.tcyr   # 6.8.0 (B2): the replay of struct parameters and results
[ -f "$ROW" ] || { echo "FAIL: $G: $ROW is missing"; exit 1; }
[ -f "$ROW2" ] || { echo "FAIL: $G: $ROW2 is missing"; exit 1; }
N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$ROW")
[ "$N" -ge 48 ] || { echo "FAIL: $G: only $N rows in $ROW (floor 48) - rows were lost"; exit 1; }
N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$ROW2")
[ "$N" -ge 80 ] || { echo "FAIL: $G: only $N rows in $ROW2 (floor 80) - rows were lost"; exit 1; }

# fn <name> of <syms>: "<lo> <hi>" (the next symbol's address), or nothing
span() { awk -v f="$1" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$2"; }
# the disassembly's instruction lines, `<address>: <mnemonic> <operands>` (Intel syntax, no bytes)
dis() { "$OD" -d --no-show-raw-insn -M intel "$1" 2> /dev/null | grep -E '^ *[0-9a-f]+:' > "$2"; }

# ── row 1: the field forms on a frame struct, x86 ───────────────────────────────────────────────
cat > "$T/shape.cyr" <<'PROBE'
struct V3 { x: f64; y: f64; z: f64; }
struct I3 { a: i64; b: i64; c: i64; }
struct Fm { f: f32; g: f32; d: f64; }
struct Pk { s: i32; w: i64; }
struct Ov { v: V3; n: i64; }
fn cadd(h: f64): f64 { var a: V3; a.x = h; a.y = h; a.z = h; a.x += h; a.z -= a.y; return a.x + a.z; }
fn iadd(k: i64): i64 { var a: I3; a.a = k; a.b = k; a.c = 3; a.b += k; a.c *= a.b; return a.c; }
fn iadd_s(k: i64): i64 { var a = k; var b = k; var c = 3; b += k; c *= b; return c; }
fn fcpy(h: f64): f64 { var a: V3; a.x = h; a.y = h; a.z = h; var o: Ov; o.v = a; o.n = 2; var q: V3 = o.v; q = o.v; return q.y; }
fn narrow(k: i64): i64 { var f: Fm; f.f = f32_from(1.5); f.g = f.f; f.d = 2.0; return f.g; }
fn packed(k: i64): i64 { var p: Pk; p.s = 1; p.w = k; p.w += 1; return p.w; }
fn after(): i64 { return 0; }
syscall(60, iadd(2) + packed(3) - 22 + iadd_s(1) - 6);
PROBE
if CYRIUS_SYMS="$T/syms" "$T/cc" < "$T/shape.cyr" > "$T/shape" 2> "$T/shape.err" && [ -s "$T/shape" ] && [ -s "$T/syms" ]; then
    dis "$T/shape" "$T/shape.dis"
    # count <fn>: "<instructions> <leas>"
    count() {
        set -- $(span "$1" "$T/syms")
        [ $# = 2 ] || { echo "0 0"; return; }
        awk -v lo="$1" -v hi="$2" '
            function pad(h) { while (length(h) < 16) h = "0" h; return h }
            { a = $1; sub(/:$/, "", a); a = pad(a) }
            a >= pad(lo) && a < pad(hi) { n++; if ($2 == "lea") l++ }
            END { print n + 0, l + 0 }' "$T/shape.dis"
    }
    while read -r f ceil leas; do
        set -- $(count "$f")
        if [ "$leas" = "+" ]; then
            if [ "$1" -gt 0 ] && [ "$2" -gt 0 ]; then ok "(1) $f keeps its address form: $2 lea"
            else bad "(1) $f: $1 instructions, $2 lea (want its address form: a lea)"; fi
        elif [ "$1" -gt 0 ] && [ "$1" -le "$ceil" ] && [ "$2" = "$leas" ]; then ok "(1) $f: $1 instructions, $2 lea"
        else bad "(1) $f: $1 instructions (want 1..$ceil), $2 lea (want $leas)"; fi
    done <<'WANT'
cadd 19 0
iadd 22 0
fcpy 22 0
narrow 0 +
packed 0 +
WANT
    set -- $(count iadd); ni=$1
    set -- $(count iadd_s); ns=$1
    if [ "$ni" -gt 0 ] && [ "$ni" -le "$ns" ]; then ok "(1) iadd's struct costs no more than its locals' twin ($ni <= $ns)"
    else bad "(1) iadd: $ni instructions, its locals' twin iadd_s $ns (want no more)"; fi
    chmod +x "$T/shape"
    rc=0; timeout 20 "$T/shape" || rc=$?
    if [ "$rc" = 250 ]; then ok "(1) the shapes exit 250"; else bad "(1) the shapes exit $rc, want 250"; fi
else
    bad "(1) the shapes do not compile: $(grep -m1 '^error' "$T/shape.err")"
fi

# ── the pair loops ──────────────────────────────────────────────────────────────────────────────
loop() {   # loop <name> <declarations> <inner-loop body>
    cat > "$T/$1.cyr" <<EOF
struct V3 { x: f64; y: f64; z: f64; }
struct P { pos: V3; m: f64; }
var buf[4096];
$2
fn fill(n: i64): i64 {
    var i = 0;
    while (i < n) {
        var p: *P = &buf + i * 32;
        var t: f64 = f64_from(i);
        p.pos.x = t * 0.013; p.pos.y = t * 0.007 - 0.1; p.pos.z = 0.3 - t * 0.011; p.m = 1.0 + t * 0.001;
        i = i + 1;
    }
    return 0;
}
fn kern(n: i64, h2: f64): f64 {
    var rho: f64 = 0.0;
    var i = 0;
    while (i < n) {
        var pi: *P = &buf + i * 32;
        var xi: f64 = pi.pos.x; var yi: f64 = pi.pos.y; var zi: f64 = pi.pos.z;
        var j = 0;
        while (j < n) {
            var pj: *P = &buf + j * 32;
            $3
            if (r2 < h2) { var q: f64 = h2 - r2; rho = rho + pj.m * (q * q * q); }
            j = j + 1;
        }
        i = i + 1;
    }
    return rho;
}
fn main(): i64 {
    fill(60);
    var k = 0;
    var d = 0;
    while (k < 4) { var r: f64 = kern(60, 9.0); d = (d * 31) ^ r; k = k + 1; }
    var b[24];
    var s = 0;
    while (s < 16) { var q = (d >> (s * 4)) & 15; store8(&b + s, 48 + q + (q > 9) * 39); s = s + 1; }
    store8(&b + 16, 10);
    syscall(1, 1, &b, 17);
    return 0;
}
syscall(60, main());
EOF
}
loop f64 '' 'var dx: f64 = xi - pj.pos.x; var dy: f64 = yi - pj.pos.y; var dz: f64 = zi - pj.pos.z; var r2: f64 = dx * dx + dy * dy + dz * dz;'
loop fields '' 'var d: V3; d.x = pi.pos.x - pj.pos.x; d.y = pi.pos.y - pj.pos.y; d.z = pi.pos.z - pj.pos.z; var r2: f64 = d.x * d.x + d.y * d.y + d.z * d.z;'
loop values 'fn V3_sub(a: V3, b: V3): V3 { var r: V3; r.x = a.x - b.x; r.y = a.y - b.y; r.z = a.z - b.z; return r; }
fn len2(a: V3): f64 { return a.x * a.x + a.y * a.y + a.z * a.z; }' 'var d: V3 = pi.pos - pj.pos; var r2: f64 = len2(d);'
loop named '#inline
fn V3_sub(a: V3, b: V3): V3 { var r: V3; r.x = a.x - b.x; r.y = a.y - b.y; r.z = a.z - b.z; return r; }
#inline
fn len2(a: V3): f64 { return a.x * a.x + a.y * a.y + a.z * a.z; }' 'var d: V3 = V3_sub(pi.pos, pj.pos); var r2: f64 = len2(d);'
loop opinl '#inline
fn V3_sub(a: V3, b: V3): V3 { var r: V3; r.x = a.x - b.x; r.y = a.y - b.y; r.z = a.z - b.z; return r; }
#inline
fn len2(a: V3): f64 { return a.x * a.x + a.y * a.y + a.z * a.z; }' 'var d: V3 = pi.pos - pj.pos; var r2: f64 = len2(d);'
LOOPS="f64 fields values named opinl"
DIG=""
# ── row 3: a pair's instructions, and one digest ────────────────────────────────────────────────
for l in $LOOPS; do
    if CYRIUS_SYMS="$T/$l.syms" "$T/cc" < "$T/$l.cyr" > "$T/$l" 2> "$T/$l.err" && [ -s "$T/$l" ]; then
        chmod +x "$T/$l"
        dg=$(timeout 60 "$T/$l" 2> /dev/null)
        [ -z "$DIG" ] && DIG=$dg
        dis "$T/$l" "$T/$l.dis"
        set -- $(span kern "$T/$l.syms")
        # the innermost loop of kern: from the highest backward jump's target to that jump, plus each called fn
        n=$(awk -v lo="$1" -v hi="$2" -v symsf="$T/$l.syms" '
            function pad(h) { while (length(h) < 16) h = "0" h; return h }
            BEGIN { while ((getline ln < symsf) > 0) { split(ln, s, " "); k++; sa[k] = pad(s[1]); sn[k] = s[2] }
                    for (i = 1; i < k; i++) { st[sa[i]] = sa[i]; en[sa[i]] = sa[i + 1] } }
            { a = $1; sub(/:$/, "", a); m++; A[m] = pad(a); OP[m] = $2; t = $3; sub(/^0x/, "", t); TG[m] = pad(t) }
            END {
                L = pad(lo); H = pad(hi); top = ""; bj = ""
                for (i = 1; i <= m; i++) if (A[i] >= L && A[i] < H && OP[i] == "jmp" && TG[i] < A[i] && TG[i] >= L && TG[i] > top) { top = TG[i]; bj = A[i] }
                if (top == "") { print 0; exit }
                c = 0
                for (i = 1; i <= m; i++) if (A[i] >= top && A[i] <= bj) {
                    c++
                    if (OP[i] == "call" && (TG[i] in en)) for (j = 1; j <= m; j++) if (A[j] >= TG[i] && A[j] < en[TG[i]]) c++
                }
                print c
            }' "$T/$l.dis")
        eval "N_$l=\$n"
        if [ "$dg" = "$DIG" ] && [ -n "$dg" ]; then ok "(3) $l: digest $dg"; else bad "(3) $l: digest '$dg', want '$DIG' (the f64 loop's)"; fi
    else
        eval "N_$l=0"
        bad "(3) the $l loop does not compile: $(grep -m1 '^error' "$T/$l.err")"
    fi
done
while read -r l ceil; do
    eval "n=\$N_$l"
    if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ]; then ok "(3) $l: $n instructions a pair"
    else bad "(3) $l: $n instructions a pair (want 1..$ceil)"; fi
done <<'WANT'
f64 58
fields 61
values 124
named 64
opinl 67
WANT
# 6.8.0 (B6): the issue's acceptance — the struct-value loop (its operator and len2 marked, a2) at most 1.25x the f64 one
if [ "$N_f64" -gt 0 ] && [ "$N_opinl" -gt 0 ] && awk -v a="$N_opinl" -v b="$N_f64" 'BEGIN { exit !(a * 100 <= b * 125) }'; then
    ok "(3) the struct-value loop / the f64-locals loop = $N_opinl / $N_f64 = $(awk -v a="$N_opinl" -v b="$N_f64" 'BEGIN { printf "%.3f", a / b }') (at most 1.25)"
else
    bad "(3) the struct-value loop / the f64-locals loop = $N_opinl / $N_f64 (want at most 1.25)"
fi
if [ "$N_f64" -gt 0 ]; then
    echo "  note: (3) the unmarked struct values (two calls a pair) / f64 locals = $N_values / $N_f64 = $(awk -v a="$N_values" -v b="$N_f64" 'BEGIN { printf "%.2f", a / b }')"
fi

# ── row 9 (6.8.0, B4): operators and methods replayed ───────────────────────────────────────────
cat > "$T/opsh.cyr" <<'PROBE'
struct V3 { x: f64; y: f64; z: f64; }
struct P2 { a: i64; b: i64; }
struct H { k: i64; v: V3; }
#inline
fn V3_sub(a: V3, b: V3): V3 { var r: V3; r.x = a.x - b.x; r.y = a.y - b.y; r.z = a.z - b.z; return r; }
#inline
fn V3_mul(a: V3, b: V3): f64 { return a.x * b.x + a.y * b.y + a.z * b.z; }
#inline
fn P2_add(a: P2, b: P2): P2 { var r: P2; r.a = a.a + b.b; r.b = a.b + b.a; return r; }
impl V3 {
    #inline
    fn len2(self: V3): f64 { return self.x * self.x + self.y * self.y + self.z * self.z; }
    #inline
    fn mix(self: V3, k: f64): f64 { return self.x * k - self.z; }
    #inline
    fn neg(self: V3): V3 { var r: V3; r.x = 0.0 - self.x; r.y = 0.0 - self.y; r.z = 0.0 - self.z; return r; }
}
fn osub(h: f64): f64 { var a: V3; a.x = h; a.y = h; a.z = h; var b: V3; b.x = 1.0; b.y = 2.0; b.z = 3.0; var d: V3 = a - b; return d.y; }
fn optr(p: *H, q: *H): f64 { var d: V3 = p.v - q.v; return d.z; }
fn odot(h: f64): f64 { var a: V3; a.x = h; a.y = h; a.z = h; var b: V3; b.x = 1.0; b.y = 2.0; b.z = 3.0; return a * b; }
fn opair(k: i64): i64 { var a: P2; a.a = k; a.b = 2; var b: P2; b.a = 3; b.b = 4; var c: P2 = a + b; return c.a * 10 + c.b; }
fn mlen(h: f64): f64 { var a: V3; a.x = h; a.y = h; a.z = h; return a.len2(); }
fn mmix(p: *H, k: f64): f64 { return p.v.mix(k); }
fn mneg(h: f64): f64 { var a: V3; a.x = h; a.y = h; a.z = h; var n: V3 = a.neg(); return n.z; }
fn after(): i64 { return 0; }
fn main(): i64 {
    var w: H; w.k = 1; w.v.x = 1.0; w.v.y = 2.0; w.v.z = 3.0;
    var u: H; u.k = 2; u.v.x = 0.5; u.v.y = 0.5; u.v.z = 1.0;
    var s: f64 = osub(2.0) + optr(&w, &u) + odot(1.0) + mlen(1.0) + mneg(2.0) + mmix(&w, 2.0) + 1.0;
    return f64_to(s) + opair(5);
}
syscall(60, main());
PROBE
if CYRIUS_SYMS="$T/opsh.syms" "$T/cc" < "$T/opsh.cyr" > "$T/opsh" 2> "$T/opsh.err" && [ -s "$T/opsh" ] && [ -s "$T/opsh.syms" ]; then
    dis "$T/opsh" "$T/opsh.dis"
    while read -r f ceil leas; do
        set -- $(span "$f" "$T/opsh.syms")
        n=0; l=0; c=0
        if [ $# = 2 ]; then
            set -- $(awk -v lo="$1" -v hi="$2" '
                function pad(h) { while (length(h) < 16) h = "0" h; return h }
                { a = $1; sub(/:$/, "", a); a = pad(a) }
                a >= pad(lo) && a < pad(hi) { n++; if ($2 == "lea") l++; if ($2 == "call") c++ }
                END { print n + 0, l + 0, c + 0 }' "$T/opsh.dis")
            n=$1; l=$2; c=$3
        fi
        if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ] && [ "$l" = "$leas" ] && [ "$c" = 0 ]; then ok "(9) $f: $n instructions, $l lea, no call"
        else bad "(9) $f: $n instructions (want 1..$ceil), $l lea (want $leas), $c call (want 0)"; fi
    done <<'WANT'
osub 32 0
optr 31 0
odot 28 0
opair 37 0
mlen 34 1
mmix 23 0
mneg 38 1
WANT
    chmod +x "$T/opsh"
    rc=0; timeout 20 "$T/opsh" || rc=$?
    if [ "$rc" = 104 ]; then ok "(9) the operator and method shapes exit 104"; else bad "(9) the operator and method shapes exit $rc, want 104"; fi
else
    bad "(9) the operator and method shapes do not compile: $(grep -m1 '^error' "$T/opsh.err")"
fi

# ── row 4: CYRIUS_IR=1 builds the default's bytes ───────────────────────────────────────────────
for s in "$T/f64.cyr" "$T/fields.cyr" "$T/values.cyr" "$T/named.cyr" "$T/opinl.cyr" "$T/shape.cyr" "$T/opsh.cyr" "$ROW" "$ROW2"; do
    "$T/cc" < "$s" > "$T/d" 2> /dev/null
    CYRIUS_IR=1 "$T/cc" < "$s" > "$T/i" 2> /dev/null
    if [ -s "$T/d" ] && cmp -s "$T/d" "$T/i"; then ok "(4) $(basename "$s"): CYRIUS_IR=1 builds the default's bytes"
    else bad "(4) $(basename "$s"): the CYRIUS_IR=1 build differs from the default build"; fi
done

# ── row 5: the crossos row and the loops under the modes that rewrite or drop code ──────────────
for mode in default CYRIUS_IR=3 CYRIUS_DCE=1 CYRIUS_PIE=1 CYRIUS_BOUNDS=1 CYRIUS_COVERAGE=1 CYRIUS_REGALLOC_PICKER_CAP=0; do
    m=$mode
    [ "$m" = default ] && m=CYRIUS_IR=0
    for rw in "$ROW" "$ROW2"; do
        rn=$(basename "$rw" .tcyr)
        if env "$m" CYRIUS_COVERAGE_FILE="$T/cov.out" "$T/cc" < "$rw" > "$T/row" 2> "$T/row.err" && [ -s "$T/row" ]; then
            chmod +x "$T/row"
            rc=0; (cd "$T" && timeout 60 ./row > row.out 2>&1) || rc=$?
            if [ "$rc" = 0 ] && tail -1 "$T/row.out" | grep -q " passed, 0 failed"; then ok "(5) $mode $rn: $(tail -1 "$T/row.out")"
            else bad "(5) $mode $rn: exit $rc, $(tail -1 "$T/row.out")"; grep 'FAIL' "$T/row.out" | head -3; fi
        else
            bad "(5) $mode: $rw does not compile: $(grep -m1 '^error' "$T/row.err")"
        fi
    done
    for l in $LOOPS; do
        env "$m" CYRIUS_COVERAGE_FILE="$T/cov.out" "$T/cc" < "$T/$l.cyr" > "$T/lm" 2> /dev/null
        chmod +x "$T/lm" 2> /dev/null
        dg=$(cd "$T" && timeout 60 ./lm 2> /dev/null)
        [ "$dg" = "$DIG" ] || bad "(5) $mode: the $l loop's digest is '$dg', want '$DIG'"
    done
done

# ── row 6: a coroutine's struct local keeps its address form ────────────────────────────────────
cat > "$T/coro.cyr" <<'PROBE'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/syscalls.cyr"
include "lib/async.cyr"
struct I3 { a: i64; b: i64; c: i64; }
fn nopark(): i64 { return 0; }
async fn steps(C): i64 {
    var k = 3;
    var v: I3;
    v.a = 1; v.b = 2; v.c = 4;
    var w = 5;
    var s1 = await nopark();
    v.b += v.c;
    v.c = v.a + w;
    var s2 = await nopark();
    var p: *I3 = &v;
    return v.a * 1000 + v.b * 100 + v.c * 10 + k + p.c * 10000 + p.a * 100000;
}
fn main(): i64 {
    alloc_init();
    var C = steps(0);
    var r1 = future_force(C);
    var r2 = future_force(C);
    var r3 = future_force(C);
    if (r3 != 161663) { syscall(60, 1); }
    syscall(60, 0);
    return 0;
}
var e = main();
PROBE
if CYRIUS_ASYNC=1 "$T/cc" < "$T/coro.cyr" > "$T/coro" 2> "$T/coro.err" && [ -s "$T/coro" ]; then
    chmod +x "$T/coro"
    rc=0; timeout 20 "$T/coro" || rc=$?
    if [ "$rc" = 0 ]; then ok "(6) a struct local across awaits, read at its slot and through &v"
    else bad "(6) a struct local across awaits: exit $rc, want 0"; fi
else
    bad "(6) the coroutine probe does not compile: $(grep -m1 '^error' "$T/coro.err")"
fi
# 6.8.0 (B2): replays in a coroutine body — a struct result over 16 bytes received, a struct parameter copied in, and a
# fn returning 9-16 bytes kept a call (the pair's frame load refuses a coroutine frame: replayed, the statement
# `mk2(4, 5);` was refused at mk2's line, where the call compiles).
sed -n '1,6p' "$T/coro.cyr" > "$T/coro2.cyr"
cat >> "$T/coro2.cyr" <<'PROBE'
struct I3 { a: i64; b: i64; c: i64; }
struct P2 { a: i64; b: i64; }
#inline
fn mk3(a): I3 { var r: I3; r.a = a; r.b = a + 1; r.c = a + 2; return r; }
#inline
fn mk2(a, b): P2 { var r: P2; r.a = a; r.b = b; return r; }
#inline
fn s3(p: I3): i64 { return p.a * 100 + p.b * 10 + p.c; }
fn nopark(): i64 { return 0; }
async fn steps(C): i64 {
    var v: I3 = mk3(1);
    var s1 = await nopark();
    mk2(4, 5);
    var k = s3(mk3(2));
    var s2 = await nopark();
    v = mk3(v.c);
    return s3(v) + k * 1000;
}
fn main(): i64 {
    alloc_init();
    var C = steps(0);
    var r1 = future_force(C);
    var r2 = future_force(C);
    var r3 = future_force(C);
    if (r3 != 234345) { syscall(60, 1); }
    syscall(60, 0);
    return 0;
}
var e = main();
PROBE
if CYRIUS_ASYNC=1 "$T/cc" < "$T/coro2.cyr" > "$T/coro2" 2> "$T/coro2.err" && [ -s "$T/coro2" ]; then
    chmod +x "$T/coro2"
    rc=0; timeout 20 "$T/coro2" || rc=$?
    if [ "$rc" = 0 ]; then ok "(6) replays in a coroutine body: a struct result, a struct parameter, a pair fn kept a call"
    else bad "(6) replays in a coroutine body: exit $rc, want 0"; fi
else
    bad "(6) replays in a coroutine body: the probe does not compile: $(grep -m1 '^error' "$T/coro2.err")"
fi

# 6.8.0 (B4): an operator and a method replayed in a coroutine body — results over 16 bytes received, a struct operand
# read in place (its coroutine frame slot, by address). (A 9-16 B operator result received there is refused today,
# "a 9 to 16 byte struct from a call in an `async fn` is not supported yet", replayed or not.)
sed -n '1,6p' "$T/coro.cyr" > "$T/coro3.cyr"
cat >> "$T/coro3.cyr" <<'PROBE'
struct I3 { a: i64; b: i64; c: i64; }
#inline
fn I3_sub(x: I3, y: I3): I3 { var r: I3; r.a = x.a - y.a; r.b = x.b - y.b; r.c = x.c - y.c; return r; }
impl I3 {
    #inline
    fn neg(self: I3): I3 { var r: I3; r.a = 0 - self.a; r.b = 0 - self.b; r.c = 0 - self.c; return r; }
}
fn nopark(): i64 { return 0; }
async fn steps(C): i64 {
    var v: I3; v.a = 9; v.b = 8; v.c = 7;
    var w: I3; w.a = 1; w.b = 2; w.c = 3;
    var s1 = await nopark();
    var d: I3 = v - w;
    var s2 = await nopark();
    var n: I3 = d.neg();
    return 0 - (n.a * 10000 + n.b * 100 + n.c);
}
fn main(): i64 {
    alloc_init();
    var C = steps(0);
    var r1 = future_force(C);
    var r2 = future_force(C);
    var r3 = future_force(C);
    if (r3 != 80604) { syscall(60, 1); }
    syscall(60, 0);
    return 0;
}
var e = main();
PROBE
if CYRIUS_ASYNC=1 "$T/cc" < "$T/coro3.cyr" > "$T/coro3" 2> "$T/coro3.err" && [ -s "$T/coro3" ]; then
    chmod +x "$T/coro3"
    rc=0; timeout 20 "$T/coro3" || rc=$?
    if [ "$rc" = 0 ]; then ok "(6) an operator and a method replayed in a coroutine body"
    else bad "(6) operators and methods in a coroutine body: exit $rc, want 0"; fi
else
    bad "(6) operators and methods in a coroutine body: the probe does not compile: $(grep -m1 '^error' "$T/coro3.err")"
fi

# 6.8.0 (B6; a regression row, green before it): a coroutine body's struct local accumulating its i64 and f64 words
# around a suspend, in a loop, against its twin with the struct's address taken (`var kp: *H3 = &a;`, read through kp).
# A coroutine body is off for both register classes (`_cur_fn_has_closure`) and its fields keep the heap frame's address
# form (`_fld_slot`), so B6's bar must change neither: the same 69112000. Here, not in inline_struct_values.tcyr with
# the other B6 shapes, because an `async fn` needs CYRIUS_ASYNC=1, which a .tcyr cannot set. x86_64 here: the frames of
# aarch64 and riscv64 are coroutine_midbody_suspend.sh's (6.8.4).
sed -n '1,6p' "$T/coro.cyr" > "$T/coro4.cyr"
cat >> "$T/coro4.cyr" <<'PROBE'
struct H3 { k: i64; v: f64; w: f64; }
fn nopark(): i64 { return 0; }
async fn b6coro_r(C): i64 {
    var a: H3;
    a.k = 2; a.v = 1.5; a.w = 0.25;
    var i = 0;
    while (i < 3) {
        a.k = a.k * 3 + i;
        a.v = a.v * 1.5 + a.w;
        var s = await nopark();
        a.w = a.w + a.v * 0.5;
        a.k = a.k + s;
        i = i + 1;
    }
    return a.k * 1000000 + f64_to(a.v * 1000.0) + f64_to(a.w * 10.0) * 100000;
}
async fn b6coro_m(C): i64 {
    var a: H3;
    var kp: *H3 = &a;
    a.k = 2; a.v = 1.5; a.w = 0.25;
    var i = 0;
    while (i < 3) {
        a.k = a.k * 3 + i;
        a.v = a.v * 1.5 + a.w;
        var s = await nopark();
        a.w = a.w + a.v * 0.5;
        a.k = a.k + s;
        i = i + 1;
    }
    return kp.k * 1000000 + f64_to(kp.v * 1000.0) + f64_to(kp.w * 10.0) * 100000;
}
fn drive(C): i64 {
    var r = 0;
    var n = 0;
    while (n < 8) { r = future_force(C); n = n + 1; }
    return r;
}
fn main(): i64 {
    alloc_init();
    var r1 = drive(b6coro_r(0));
    var r2 = drive(b6coro_m(0));
    if (r1 != r2) { syscall(60, 1); }
    if (r1 != 69112000) { syscall(60, 2); }
    syscall(60, 0);
    return 0;
}
var e = main();
PROBE
if CYRIUS_ASYNC=1 "$T/cc" < "$T/coro4.cyr" > "$T/coro4" 2> "$T/coro4.err" && [ -s "$T/coro4" ]; then
    chmod +x "$T/coro4"
    rc=0; timeout 20 "$T/coro4" || rc=$?
    if [ "$rc" = 0 ]; then ok "(6) B6 in a coroutine body: a struct local's i64 and f64 words around a suspend, its twin's value (69112000)"
    else bad "(6) B6 in a coroutine body: exit $rc, want 0 (1: the twin differs; 2: not 69112000)"; fi
else
    bad "(6) B6 in a coroutine body: the probe does not compile: $(grep -m1 '^error' "$T/coro4.err")"
fi

# ── row 8 (6.8.0, B3): a struct parameter the body only reads is read where its argument lives ────────────
cat > "$T/ips.cyr" <<'PROBE'
struct V3 { x: f64; y: f64; z: f64; }
struct H { k: i64; v: V3; }
var G = V3 { 1.0, 2.0, 3.0 };
var GH: *H = 0;
#inline
fn len2(a: V3): f64 { return a.x * a.x + a.y * a.y + a.z * a.z; }
#inline
fn sum(a: V3): f64 { return a.x + a.y + a.z; }
fn ploc(h: f64): f64 { var d: V3; d.x = h; d.y = h; d.z = h; return len2(d); }
fn pfld(h: f64): f64 { var w: H; w.k = 1; w.v.x = h; w.v.y = h; w.v.z = h; return len2(w.v); }
fn pptr(p: *H): f64 { return sum(p.v); }
fn pgptr(): f64 { return sum(GH.v); }
fn pglob1(): f64 { return sum(G); }
fn pglob(): f64 { return len2(G); }
fn pmany(p: *H): f64 { return len2(p.v); }
fn after(): i64 { return 0; }
fn main(): i64 {
    var w: H; w.k = 1; w.v.x = 1.0; w.v.y = 2.0; w.v.z = 3.0;
    GH = &w;
    var s: f64 = ploc(2.0) + pfld(1.0) + pptr(&w) + pgptr() + pglob1() + pglob() + pmany(&w);
    return f64_to(s);
}
syscall(60, main());
PROBE
if CYRIUS_SYMS="$T/ips.syms" "$T/cc" < "$T/ips.cyr" > "$T/ips" 2> "$T/ips.err" && [ -s "$T/ips" ] && [ -s "$T/ips.syms" ]; then
    dis "$T/ips" "$T/ips.dis"
    while read -r f ceil; do
        set -- $(span "$f" "$T/ips.syms")
        n=0; l=0
        if [ $# = 2 ]; then
            set -- $(awk -v lo="$1" -v hi="$2" '
                function pad(h) { while (length(h) < 16) h = "0" h; return h }
                { a = $1; sub(/:$/, "", a); a = pad(a) }
                a >= pad(lo) && a < pad(hi) { n++; if ($2 == "lea") l++ }
                END { print n + 0, l + 0 }' "$T/ips.dis")
            n=$1; l=$2
        fi
        if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ] && [ "$l" = 0 ]; then ok "(8) $f: $n instructions, no lea"
        else bad "(8) $f: $n instructions (want 1..$ceil), $l lea (want 0)"; fi
    done <<'WANT'
ploc 21
pfld 23
pptr 14
pgptr 13
pglob1 13
pglob 26
pmany 24
WANT
    chmod +x "$T/ips"
    rc=0; timeout 20 "$T/ips" || rc=$?
    if [ "$rc" = 61 ]; then ok "(8) the shapes exit 61"; else bad "(8) the shapes exit $rc, want 61"; fi
else
    bad "(8) the shapes do not compile: $(grep -m1 '^error' "$T/ips.err")"
fi
# A null `*H`'s field passed by value: the copy read it at the call and faulted. A body that reads it only on a path not
# taken keeps its copy (and its fault); one that reads it first is read in place and faults at that read.
for w in late early; do
    cat > "$T/nul_$w.cyr" <<PROBE
struct V3 { x: f64; y: f64; z: f64; }
struct H { k: i64; v: V3; }
#inline
fn late(a: V3, k): i64 { if (k > 0) { return f64_to(a.x); } return 7; }
#inline
fn early(a: V3, k): i64 { var t: f64 = a.y; if (k > 0) { return f64_to(t); } return 7; }
fn go(): i64 { var p: *H = 0; return $w(p.v, 0); }
syscall(60, go());
PROBE
    if "$T/cc" < "$T/nul_$w.cyr" > "$T/nul_$w" 2> "$T/nul_$w.err" && [ -s "$T/nul_$w" ]; then
        chmod +x "$T/nul_$w"
        rc=0; (cd "$T" && exec timeout 20 "./nul_$w" > /dev/null 2>&1) || rc=$?
        if [ "$rc" = 139 ]; then ok "(8) a null pointer's field, read $w: SIGSEGV, as the copy faulted"
        else bad "(8) a null pointer's field, read $w: exit $rc, want 139 (the copy's fault)"; fi
    else
        bad "(8) the null probe ($w) does not compile: $(grep -m1 '^error' "$T/nul_$w.err")"
    fi
done

# ── row 10 (6.8.0, B6): a struct local whose address never escapes keeps its words in registers ─────────────
cat > "$T/g10.cyr" <<'PROBE'
struct I3 { a: i64; b: i64; c: i64; }
struct V3 { x: f64; y: f64; z: f64; }
struct P2 { a: i64; b: i64; }
fn mk2(a, b): P2 { var r: P2; r.a = a; r.b = b; return r; }
fn sum3(v: V3): f64 { return v.x + v.y + v.z; }
fn gi(k: i64): i64 { var a: I3; a.a = k; a.b = 1; a.c = 2; var i = 0; while (i < 50) { a.a = a.a + a.b; a.b = a.c ^ i; a.c = a.a + 1; i = i + 1; } return a.a + a.b + a.c; }
fn gf(h: f64): f64 { var a: V3; a.x = h; a.y = 0.5; a.z = 0.0; var i = 0; while (i < 50) { a.z = a.z + a.x * a.y; a.x = a.x * 0.5 + a.y; i = i + 1; } return a.x + a.z; }
fn ge(h: f64): f64 { var a: V3; a.x = h; a.y = 0.5; a.z = 0.0; var p: *V3 = &a; var i = 0; while (i < 50) { a.z = a.z + a.x * a.y; a.x = a.x * 0.5 + a.y; i = i + 1; } return a.x + p.z; }
fn gc(h: f64): f64 { var a: V3; a.x = h; a.y = 0.5; a.z = 0.0; var s: f64 = 0.0; var i = 0; while (i < 50) { a.z = a.z + a.x * a.y; a.x = a.x * 0.5 + a.y; s = s + sum3(a); i = i + 1; } return s; }
fn gp(k: i64): i64 { var p: P2 = mk2(k, 3); var i = 0; while (i < 50) { p.a = p.a + p.b; p.b = p.b ^ i; i = i + 1; } return p.a + p.b; }
fn after(): i64 { return 0; }
fn main(): i64 {
    var s: f64 = gf(1.0) + ge(1.0) + gc(1.0);
    return (gi(3) + gp(2) + f64_to(s * 100.0)) & 255;
}
syscall(60, main());
PROBE
if CYRIUS_SYMS="$T/g10.syms" "$T/cc" < "$T/g10.cyr" > "$T/g10" 2> "$T/g10.err" && [ -s "$T/g10" ] && [ -s "$T/g10.syms" ]; then
    dis "$T/g10" "$T/g10.dis"
    # frame <fn>: "<instructions of fn's innermost loop> <its frame references>" (the shortest backward jump's range)
    frame() {
        set -- $(span "$1" "$T/g10.syms")
        [ $# = 2 ] || { echo "0 0"; return; }
        awk -v lo="$1" -v hi="$2" 'function pad(h) { while (length(h) < 16) h = "0" h; return h }
            { a = $1; sub(/:$/, "", a); a = pad(a) }
            a >= pad(lo) && a < pad(hi) { n++; ad[n] = a; ln[n] = $0 }
            END { best = -1; bi = 0; bt = ""
                for (i = 1; i <= n; i++) if (ln[i] ~ /\tj[a-z]+[ \t]+(0x)?[0-9a-f]+/) {
                    t = ln[i]; sub(/.*\tj[a-z]+[ \t]+(0x)?/, "", t); sub(/[^0-9a-f].*/, "", t); t = pad(t)
                    if (t < ad[i]) { c = 0; for (j = 1; j <= i; j++) if (ad[j] >= t) c++; if (best < 0 || c < best) { best = c; bi = i; bt = t } } }
                m = 0; for (j = 1; j <= bi; j++) if (ad[j] >= bt && ln[j] ~ /\[rbp-/) m++
                print best + 0, m + 0 }' "$T/g10.dis"
    }
    while read -r f want what; do
        set -- $(frame "$f")
        if [ "$1" -gt 0 ] && { { [ "$want" = 0 ] && [ "$2" = 0 ]; } || { [ "$want" = + ] && [ "$2" -ge 3 ]; }; }; then
            ok "(10) $f: $2 frame references in its loop ($what)"
        else bad "(10) $f: $2 frame references in its $1-instruction loop (want $want: $what)"; fi
    done <<'WANT'
gi 0 i64 words in registers
gf 0 f64 words in registers
ge + its address taken: in the frame
gc + passed by value to a call: in the frame
gp + a 16-byte pair result: in the frame
WANT
    chmod +x "$T/g10"
    rc=0; timeout 20 "$T/g10" || rc=$?
    if [ "$rc" = 77 ]; then ok "(10) the probe exits 77"; else bad "(10) the probe exits $rc, want 77"; fi
else
    bad "(10) the probe does not compile: $(grep -m1 '^error' "$T/g10.err")"
fi

# ── rows 2 and 7: aarch64, cx, PE ───────────────────────────────────────────────────────────────
A64=""; CXCC=""; WINE=0
if "$T/cc" < src/main_aarch64.cyr > "$T/cca" 2> /dev/null && [ -s "$T/cca" ]; then chmod +x "$T/cca"; A64="$T/cca"
else bad "(2) the aarch64 cross compiler does not build"; fi
if "$T/cc" < src/main_cx.cyr > "$T/ccx" 2> /dev/null && [ -s "$T/ccx" ] \
   && "$T/cc" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null && [ -s "$T/cxvm" ]; then
    chmod +x "$T/ccx" "$T/cxvm"; CXCC="$T/ccx"
else bad "(7) src/main_cx.cyr or programs/cxvm.cyr does not build"; fi
command -v wine > /dev/null 2>&1 && WINE=1
Q=""
for q in qemu-aarch64 qemu-aarch64-static; do command -v "$q" > /dev/null 2>&1 && { Q=$q; break; }; done

if [ -n "$A64" ]; then
    if CYRIUS_SYMS="$T/symsa" "$A64" < "$T/shape.cyr" > "$T/shapea" 2> "$T/shape.err" && [ -s "$T/shapea" ] && [ -s "$T/symsa" ]; then
        while read -r f ceil; do
            set -- $(span "$f" "$T/symsa")
            n=0
            [ $# = 2 ] && n=$(((0x$2 - 0x$1) / 4))
            if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ]; then ok "(2) aarch64 $f: $n instructions"
            else bad "(2) aarch64 $f: $n instructions (want 1..$ceil)"; fi
        done <<'WANT'
cadd 29
iadd 24
fcpy 36
narrow 31
packed 32
WANT
    else
        bad "(2) the shapes do not compile for aarch64: $(grep -m1 '^error' "$T/shape.err")"
    fi
    if CYRIUS_SYMS="$T/ipsa.syms" "$A64" < "$T/ips.cyr" > "$T/ipsa" 2> "$T/ipsa.err" && [ -s "$T/ipsa" ] && [ -s "$T/ipsa.syms" ]; then
        while read -r f ceil; do
            set -- $(span "$f" "$T/ipsa.syms")
            n=0
            [ $# = 2 ] && n=$(((0x$2 - 0x$1) / 4))
            if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ]; then ok "(8) aarch64 $f: $n instructions"
            else bad "(8) aarch64 $f: $n instructions (want 1..$ceil)"; fi
        done <<'WANT'
ploc 27
pfld 29
pptr 18
pgptr 23
pglob1 20
pglob 31
pmany 35
WANT
    else
        bad "(8) the in-place shapes do not compile for aarch64: $(grep -m1 '^error' "$T/ipsa.err")"
    fi
    if CYRIUS_SYMS="$T/opsha.syms" "$A64" < "$T/opsh.cyr" > "$T/opsha" 2> "$T/opsha.err" && [ -s "$T/opsha" ] && [ -s "$T/opsha.syms" ]; then
        while read -r f ceil; do
            set -- $(span "$f" "$T/opsha.syms")
            n=0
            [ $# = 2 ] && n=$(((0x$2 - 0x$1) / 4))
            if [ "$n" -gt 0 ] && [ "$n" -le "$ceil" ]; then ok "(9) aarch64 $f: $n instructions"
            else bad "(9) aarch64 $f: $n instructions (want 1..$ceil)"; fi
        done <<'WANT'
osub 48
optr 55
odot 37
opair 37
mlen 28
mneg 42
WANT
    else
        bad "(9) the operator and method shapes do not compile for aarch64: $(grep -m1 '^error' "$T/opsha.err")"
    fi
fi

# leg <name> <src> <out>: compile for the leg and run it; RC (-1 = no build), OUT (its output)
leg() {
    RC=-1; OUT=''
    case "$1" in
        a64) "$A64" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        cx)  "$CXCC" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        pe)  CYRIUS_TARGET_WIN=1 "$T/cc" < "$2" > "$3.exe" 2> "$3.err" || return 0 ;;
    esac
    RC=0
    case "$1" in
        a64) chmod +x "$3"; (cd "$T" && timeout 300 "$Q" "$3" > "$3.out" 2>&1) || RC=$? ;;
        cx)  (cd "$T" && timeout 300 "$T/cxvm" < "$3" > "$3.out" 2>&1) || RC=$? ;;
        pe)  (cd "$T" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$3.exe" > "$3.out" 2> /dev/null) || RC=$? ;;
    esac
    OUT=$(tr -d '\r' < "$3.out")
}
LEGS=""
if [ -n "$A64" ]; then
    if [ -n "$Q" ]; then LEGS="$LEGS a64"; else echo "  (7) NOT RUN: aarch64 - no qemu-aarch64 here (pi and ecb run $ROW)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
fi
[ -n "$CXCC" ] && LEGS="$LEGS cx"
if [ "$WINE" = 1 ]; then LEGS="$LEGS pe"; else echo "  (7) NOT RUN: PE - wine is not installed (cass runs $ROW)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
for lg in $LEGS; do
    for rw in "$ROW" "$ROW2"; do
        rn=$(basename "$rw" .tcyr)
        leg "$lg" "$rw" "$T/r_$lg"
        last=$(printf '%s\n' "$OUT" | tail -1)
        if [ "$RC" = -1 ]; then bad "(7) $lg: $rw does not compile: $(grep -m1 '^error' "$T/r_$lg.err")"
        elif [ "$RC" = 0 ] && printf '%s' "$last" | grep -q " passed, 0 failed"; then ok "(7) $lg $rn: $last"
        else bad "(7) $lg $rn: exit $RC, $last"; printf '%s\n' "$OUT" | grep 'FAIL' | head -3; fi
    done
    for l in $LOOPS; do
        leg "$lg" "$T/$l.cyr" "$T/l_$lg"
        if [ "$RC" = 0 ] && [ "$OUT" = "$DIG" ]; then ok "(7) $lg: the $l loop's digest"
        else bad "(7) $lg: the $l loop: exit $RC, digest '$OUT', want '$DIG'"; fi
    done
done

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS check(s) failed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — a frame struct's 8-byte fields are its slots, and a struct-valued #inline fn is replayed ($GATE_ROWS rows)"
