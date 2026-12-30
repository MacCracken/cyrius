#!/bin/sh
# derive_accessors_inlined.sh — v6.5.71. `#derive(accessors)` getters/setters are inlined at
# their call sites, and stacked `#derive` blocks still work.
#
# ⛔ WHY THE SECOND HALF IS IN THE SAME GATE. The obvious implementation — emit `#inline` into
# the generated text — DOES NOT WORK AND CANNOT BE MADE TO. Derive bodies are FLATTENED ONTO A
# SINGLE LINE to keep the user's line numbering honest, and `#` opens a COMMENT in cyrius, so
# the `#` comments out the rest of that line: the user's tail AND the following `#derive`.
# Measured on a compiler built with that emit: a two-struct fixture that gives exit 10 normally
# fails with `error: <source>:5:1: unexpected struct` — the SECOND derive never fires and its
# `struct` reaches the parser. The request therefore travels beside the text, as a recorded
# hash the parser consults, and axis 2 exists so nobody "simplifies" it back to a text emit.
# (Same fact as v6.4.81's "`#` is a COMMENT so `#include` probes are inert".)
#
# ⚠ MUTATION-PROVEN: with `_pp_inl_add` stubbed to a no-op, axis 1's call count does not drop
# (4 callq over the baseline, not 0 — "7, not 3" when this counted the whole binary) while every answer stays correct — which is exactly why axis 1 asserts the
# CALL COUNT and not just the value. An inlining change is invisible to a result assertion.
# Axis 3's mirror: with `_pp_inl_has` answering 1 for every name, plain_get reads 0 callq over
# its baseline and the row fails (the absolute `>= 2` it replaced passed that mutant at 5).
# Each probe's exit code is its ANSWER (120, 10, 42), taken as `x=0; "$T/aN" || x=$?`, and each callq
# count is `|| true`'d (grep -c prints 0 and exits 1 on no match): under `bash -eo pipefail` (GitHub's
# shell) a probe's non-zero exit ended the gate with no output (exit 120). CHANGELOG [6.7.19]
#
# 6.7.23 — INLINED IS NOT FREE, SO AXIS 4 COUNTS INSTRUCTIONS. With no call left, a setter still cost 6 instructions and
# a getter 2 over the store64 / load64 they stand for: each argument copied into a frame slot and loaded back, the
# body's last `return` jumping to the next byte, a setter's second 0 (issues/2026-11-16-derived-accessor-costs-more-
# than-load-store.md). Axis 4 compiles each use of an accessor and the same program with the load or store written out,
# on x86_64 and aarch64, and wants the same mnemonics in the same order and no `jmp +0`. An argument is now evaluated
# where the body reads its parameter, so axis 5 runs the rows that can tell (evaluation order, aliasing, the caller's
# names, the result's type, its tail calls and its temps) as built by default and under CYRIUS_IR=1, CYRIUS_IR=3 and
# CYRIUS_DCE=1. Axis 6: an argument that faults does so whether or not the body comes to its parameter.
# mutant: last_return_jumps src/frontend/parse/fn/inline.cyr _rp_jmp "if (_inl_end >= 0)" => "if (0 == 1)" -> "axis4 x86_64 get_local"
# mutant: arguments_copied src/frontend/parse/fn/inline.cyr _ila_plan "if (pc < 1 || " => "if (pc > 0 || " -> "axis4 x86_64 set_local"
# mutant: second_zero src/frontend/lex/pp/accessor.cyr PP_DACC_ONE "\", v); }\\n\"" => "\", v); return 0; }\\n\"" -> "axis4 x86_64 set_local"
# mutant: array_setter_called src/frontend/lex/pp/accessor.cyr PP_DACC_ARR "_pp_inl_add(_pp_inl_hash3(_pp_dsn, \"set_\", PP_DFN(S, fi)));" => "" -> "axis4 x86_64 set_element"
# mutant: store_ignored src/frontend/parse/fn/inline.cyr _ila_calm "if (load64(&_ilb_ef + k * 8) == 1) { return 0; }" => "" -> "f(&x, x): the body stores first"
# mutant: argument_skipped src/frontend/parse/fn/inline.cyr _ila_calm "if (load64(&_ilb_br + k * 8) == 0) { return 1; }" => "return 1;" -> "axis6 and_divides inlined"
# mutant: skipped_after_return src/frontend/parse/fn/inline.cyr _ila_body "if (ret == 1) { seen = 1; br = 0; }" => "if (ret == 1) { seen = 1; }" -> "axis6 after_a_return inlined"
# mutant: branch_never_joins src/frontend/parse/fn/inline.cyr _ila_body "if (d < br) { br = 0 - 1; }" => "" -> "axis4 x86_64 read_after_the_join"
# mutant: branch_joins_early src/frontend/parse/fn/inline.cyr _ila_body "if (d < br) { br = 0 - 1; }" => "br = 0 - 1;" -> "axis6 inside_parentheses inlined"
# A replayed body never reads the caller's type parameters, though `_inl_body` keeps the caller's binding (6.8.0 removed
# its clear): every type parameter spelled like a type the body can name has a name of its own (`_tpn_fold`: a struct,
# union or enum's since 6.7.23, a builtin's since 6.8.0's a14). So the mutant is the builtin's hiding.
# mutant: callers_types_seen src/frontend/parse/types/type.cyr _tpn_named "return _tpn_bi(S, TOKVAL(S, k));" => "return 0;" -> "axis5 inline_body_names"
# mutant: later_effect_ignored src/frontend/parse/fn/inline.cyr _ila_plan "if (calm == 1)" => "if (0 == 0)" -> "read out of order, a later argument changes the first"
# mutant: order_ignored src/frontend/parse/fn/inline.cyr _ila_body "if (k != due || seen == 1) { st = 0; }" => "" -> "a load before the last read"
# 6.8.0: a struct operator in the body runs its fn, which may store before a later read (`_ila_sop`). CHANGELOG [6.8.0]
# mutant: body_operator_no_store src/frontend/parse/fn/inline.cyr _ila_body "if (so == 3) { seen = 1; eff = 1; }" => "" -> "a struct operator in the body writes the argument's global: the value passed"
# mutant: expression_reread src/frontend/parse/fn/inline.cyr _ila_atom "if (e != b + 1) { return 0; }" => "if (e != b + 1) { return 1; }" -> "axis4 x86_64 read_twice"
# The compiler's own accessors are `#inline` since 6.8.2 and it derives none, so this defect is confined to a program that
# derives accessors (`_pp_inl_n`): applied to every program it breaks stage1, and axis 1 fails before it has an answer.
# mutant: parameter_names_seen src/frontend/parse/fn/inline.cyr _ila_read "_ila_names(S, r, 0);" => "if (_pp_inl_n == 0) { _ila_names(S, r, 0); }" -> "axis1: probe gave"
# mutant: falls_off_its_end src/frontend/parse/fn/inline.cyr _inl_replay_body "if (_inl_tail == 0) { _fo_inl(S, fi); }" => "_fo_zero(S, GFRS(S, fi));" -> "axis1: probe"
# mutant: tail_call_kept src/frontend/parse/fn/ret.cyr _tc_must_divert "if (_tc_inl_divert(S, cfi, ti_after) == 1) { return 1; }" => "" -> "axis4 x86_64 return_get"
# mutant: tail_through_calls src/frontend/parse/fn/inline.cyr _tc_inl_divert "return _ila_body(S, fi);" => "return 1;" -> "axis5 inline_keeps_tail_calls"
# mutant: asked_tail_through src/frontend/parse/fn/inline.cyr _tc_inl_divert "if ((_inl_w(rec, 0) & 2) != 0) { return 0; }" => "" -> "axis5 derive_accessor_argument_values"
# mutant: body_address_escapes src/frontend/parse/fn/inline.cyr _inl_replay_body "    _fn_local_addr = fla;" => "    if (fla == 1) { _fn_local_addr = 1; }" -> "axis5 inline_keeps_tail_calls"
# mutant: argument_address_lost src/frontend/parse/fn/inline.cyr _inl_replay_body "if (ilr != 0) { fla = load64(ilr + 192); tk = load64(ilr + 200); }" => "if (ilr != 0) { tk = load64(ilr + 200); }" -> "a derived setter stores `&b`, then a tail call"
# mutant: temps_released src/frontend/parse/fn/inline.cyr _inl_close "if (_inl_tk <= top) { _inl_flc_release(S, top); }" => "_inl_flc_release(S, top);" -> "a fn with a vector parameter and locals, given one"
# mutant: window_over_temps src/frontend/parse/fn/inline.cyr _inl_win_end "if (_inl_tk > lo) { _inl_xs = _inl_xs + _inl_tk - lo - tn; lo = _inl_tk; }" => "" -> "the argument read where the body reads it"
# mutant: attribute_seen src/frontend/parse/fn/inline.cyr _ila_attrs "if (_tl_flag_tok(t) == 1)" => "if (0 == 1)" -> "axis4 x86_64 attribute_in_body"
# mutant: caller_names_seen src/frontend/parse/fn/table.cyr FINDLOCAL "if (r < _inl_lo) { return 0 - 1; }" => "" -> "a global read, the caller's local of its name unread"
# mutant: body_type_kept src/frontend/parse/fn/inline.cyr _inl_close "_inl_ret_type(S);" => "" -> "untyped, f64 body: + 1 adds integers"
# CHANGELOG [6.7.23]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: derive_accessors_inlined: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: derive_accessors_inlined: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL derive_accessors_inlined: no compiler at $CC"; exit 1; }
command -v llvm-objdump >/dev/null 2>&1 || { echo "SKIP derive_accessors_inlined: no llvm-objdump"; exit 77; }

"$CC" < "$R/src/main.cyr" > "$T/stage1" 2>"$T/e1" || {
  echo "FAIL derive_accessors_inlined: stage1 build failed"; sed -n 1,3p "$T/e1"; exit 1; }
chmod +x "$T/stage1"

# ── axis 1 — the accessors are INLINED (call count drops) and the answer is unchanged ────
cat > "$T/a1.cyr" <<'EOF'
include "lib/syscalls.cyr"
#derive(accessors)
struct P { a; b; }
fn main(): i64 {
    var p: P;
    P_set_a(&p, 5);
    P_set_b(&p, 9);
    var t = 0;
    var i = 0;
    while (i < 100) { t = t + P_a(&p) + P_b(&p); i = i + 1; }
    syscall(60, t & 0xFF);
    return 0;
}
var e = main();
EOF
"$T/stage1" < "$T/a1.cyr" > "$T/a1" 2>/dev/null || { echo "FAIL derive_accessors_inlined axis1: probe did not compile"; exit 1; }
chmod +x "$T/a1"; got=0; "$T/a1" || got=$?
[ "$got" -eq 120 ] || { echo "FAIL derive_accessors_inlined axis1: probe gave $got, expected 120 — inlining changed the ANSWER"; exit 1; }
# ⚠ COUNTED AGAINST A BASELINE, not as an absolute. The probe links every function lib/syscalls.cyr
# defines, so its total callq count moves whenever a stdlib wrapper gains or loses a call: this
# gate shipped as "<= 5 in the whole binary" and went RED at 6.6.8 bite 3 when fd_set_nonblocking
# (three calls) landed in lib/syscalls_linux_common.cyr — with the accessors still inlined. The
# control below has the same includes and struct and a main that makes no accessor calls, so the
# DIFFERENCE is main's accessor calls alone: 0 inlined, 4 out of line. CHANGELOG [6.6.8]
printf '%s\n' 'include "lib/syscalls.cyr"' 'struct P { a; b; }' 'fn main(): i64 {' \
  '    var p: P;' '    syscall(60, 0);' '    return 0;' '}' 'var e = main();' > "$T/a0.cyr"
"$T/stage1" < "$T/a0.cyr" > "$T/a0" 2>/dev/null || { echo "FAIL derive_accessors_inlined axis1: the baseline did not compile"; exit 1; }
[ -s "$T/a0" ] || { echo "FAIL derive_accessors_inlined axis1: the baseline binary is empty"; exit 1; }
NB=$(llvm-objdump -d "$T/a0" 2>/dev/null | grep -c callq || true)
NC=$(llvm-objdump -d "$T/a1" 2>/dev/null | grep -c callq || true)
[ $((NC - NB)) -le 1 ] || {
  echo "FAIL derive_accessors_inlined axis1: the probe has $((NC - NB)) callq more than its baseline"
  echo "  ($NC vs $NB; inlined is 0 more, out-of-line is 4 more)."
  echo "  The accessors are not reaching the inline-replay path. A value assertion cannot see this,"
  echo "  which is why this row counts CALLS."
  exit 1; }

# ── axis 2 — ANTI-REGRESSION: STACKED derives still work ─────────────────────────────────
# This is the row that fails the moment someone re-implements the feature as an `#inline` text
# emit: the flattened line makes the `#` swallow the next `#derive`.
cat > "$T/a2.cyr" <<'EOF'
include "lib/syscalls.cyr"
#derive(accessors)
struct A { x; y; }
#derive(accessors)
struct B { p; q; }
fn main(): i64 {
    var a: A; A_set_x(&a, 7);
    var b: B; B_set_q(&b, 3);
    syscall(60, A_x(&a) + B_q(&b));
    return 0;
}
var e = main();
EOF
"$T/stage1" < "$T/a2.cyr" > "$T/a2" 2>"$T/a2.err" || {
  echo "FAIL derive_accessors_inlined axis2: the SECOND #derive did not fire."
  echo "  'unexpected struct' here means an emitted '#' commented out the rest of the flattened line."
  grep -m2 '^error' "$T/a2.err" | sed 's/^/    /'
  exit 1; }
chmod +x "$T/a2"; g2=0; "$T/a2" || g2=$?
[ "$g2" -eq 10 ] || { echo "FAIL derive_accessors_inlined axis2: stacked derives gave $g2, expected 10"; exit 1; }

# ── axis 3 — ANTI-VACUOUS: an ordinary fn is NOT swept into the inline path ──────────────
# The side channel is keyed on a name hash. A collision or an over-broad match would inline
# functions the user never asked for, so this row pins that a plain fn of the same shape stays
# out of line.
cat > "$T/a3.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn plain_get(p) { return load64(p + 0); }
fn main(): i64 {
    var buf: i64[2];
    store64(&buf, 42);
    var t = 0;
    var i = 0;
    while (i < 100) { t = t + plain_get(&buf); i = i + 1; }
    syscall(60, (t / 100) & 0xFF);
    return 0;
}
var e = main();
EOF
"$T/stage1" < "$T/a3.cyr" > "$T/a3" 2>/dev/null || { echo "FAIL derive_accessors_inlined axis3: control did not compile"; exit 1; }
chmod +x "$T/a3"; g3=0; "$T/a3" || g3=$?
[ "$g3" -eq 42 ] || { echo "FAIL derive_accessors_inlined axis3: control gave $g3, expected 42"; exit 1; }
# ⚠ Counted against a baseline too, for axis 1's reason: the probe links all of lib/syscalls.cyr,
# whose own callq count (6 at 6.6.8) cleared the old absolute `>= 2` on its own, so the row read
# GREEN with plain_get inlined. The control does the same load64 in main with no fn, so the
# DIFFERENCE is plain_get's one call site: 1 out of line, 0 if it was swept into the inline path.
# CHANGELOG [6.6.8]
printf '%s\n' 'include "lib/syscalls.cyr"' 'fn main(): i64 {' '    var buf: i64[2];' \
  '    store64(&buf, 42);' '    var t = 0;' '    var i = 0;' \
  '    while (i < 100) { t = t + load64(&buf + 0); i = i + 1; }' \
  '    syscall(60, (t / 100) & 0xFF);' '    return 0;' '}' 'var e = main();' > "$T/a3b.cyr"
"$T/stage1" < "$T/a3b.cyr" > "$T/a3b" 2>/dev/null || { echo "FAIL derive_accessors_inlined axis3: the baseline did not compile"; exit 1; }
[ -s "$T/a3b" ] || { echo "FAIL derive_accessors_inlined axis3: the baseline binary is empty"; exit 1; }
PB=$(llvm-objdump -d "$T/a3b" 2>/dev/null | grep -c callq || true)
PC=$(llvm-objdump -d "$T/a3" 2>/dev/null | grep -c callq || true)
[ $((PC - PB)) -ge 1 ] || {
  echo "FAIL derive_accessors_inlined axis3: a PLAIN fn was inlined ($PC callq vs $PB in the baseline;"
  echo "  out of line is 1 more). The side channel must fire only for names the preprocessor generated."
  exit 1; }

# ── axis 4 — an accessor costs what the load or store it stands for costs ────────────────────
"$T/stage1" < "$R/src/main_aarch64.cyr" > "$T/a64" 2> "$T/a64.err" && [ -s "$T/a64" ] || {
  echo "FAIL derive_accessors_inlined axis4: the aarch64 compiler did not build"; sed -n 1,3p "$T/a64.err"; exit 1; }
chmod +x "$T/a64"
cat > "$T/shapes" <<'EOF'
set_local|Rec_set_b(r, i);|store64(r + 8, i);
set_literal|Rec_set_b(r, 5);|store64(r + 8, 5);
set_expr|Rec_set_b(r, i + n);|store64(r + 8, i + n);
set_call|Rec_set_b(r, hh(i));|store64(r + 8, hh(i));
set_global|Rec_set_b(gp, gv);|store64(gp + 8, gv);
set_value|s = s + Rec_set_b(r, i);|s = s + store64(r + 8, i);
set_i16|Rec_set_n(r, i);|store16(r + 24, i);
set_f32|Rec_set_h(r, i);|store32(r + 26, i);
get_local|s = s + Rec_b(r);|s = s + load64(r + 8);
get_address|s = s + Rec_b(&rec);|s = s + load64(&rec + 8);
get_global|s = s + Rec_b(gp);|s = s + load64(gp + 8);
get_expr|s = s + Rec_b(r + i * 8);|s = s + load64(r + i * 8 + 8);
get_nested|s = s + Rec_b(Rec_c(r));|s = s + load64(load64(r + 16) + 8);
get_i16|s = s + Rec_n(r);|s = s + ((load16(r + 24) << 48) >>> 48);
get_bool|if (Rec_ok(r)) { s = s + 1; }|if (load64(r + 30) != 0) { s = s + 1; }
get_element|s = s + Rec_w(r, i);|s = s + ((load16(r + i * 2 + 40) << 48) >>> 48);
set_element|Rec_set_w(r, i, s);|store16(r + i * 2 + 40, s);
set_element_expr|Rec_set_w(r, i + 1, hh(s));|store16(r + (i + 1) * 2 + 40, hh(s));
read_modify_write|Rec_set_b(r, Rec_b(r) + 1);|store64(r + 8, load64(r + 8) + 1);
both_locals|s = s + both(r, i);|s = s + (r != 0 && i > 3);
read_after_the_join|s = s + joined(r, i, i + n);|s = s + ((r != 0 && i > 3) + (i + n));
return_get|if (i == 3) { return Rec_b(r); }|if (i == 3) { return load64(r + 8); }
return_set|if (i == 3) { return Rec_set_b(r, i); }|if (i == 3) { return store64(r + 8, i); }
EOF
# prog <the loop's body>: the program around it
prog() {
  printf '%s\n' 'var gp = 0;' 'var gv = 7;' 'fn hh(x) { return x + 1; }' '#inline' 'fn both(a, b): i64 { return a != 0 && b > 3; }' \
    '#inline' 'fn joined(a, b, c): i64 { return (a != 0 && b > 3) + c; }' '#derive(accessors)' \
    'struct Rec { a; b; c; n: i16; h: f32; ok: bool; w: i16[4]; }' 'fn work(r, n) {' '    var rec: i64[8];' \
    '    var s = 0;' '    var i = 0;' "    while (i < n) { $1 i = i + 1; }" '    return s;' '}' 'syscall(60, work(0, 0));'
}
# mnem <binary> <out>: its instructions' mnemonics, in order
mnem() { llvm-objdump -d --no-show-raw-insn "$1" 2> /dev/null | awk '/^ *[0-9a-f]+:/ { print $2 }' > "$2" || true; }
shapes=0
bad4=0
for tg in x86_64 aarch64; do
  cc4=$T/stage1
  [ $tg = aarch64 ] && cc4=$T/a64
  while IFS='|' read -r n acc raw; do
    prog "$acc" > "$T/s.cyr"; prog "$raw" > "$T/w.cyr"
    for x in s w; do
      "$cc4" < "$T/$x.cyr" > "$T/$x" 2> "$T/$x.err" && [ -s "$T/$x" ] || {
        echo "FAIL derive_accessors_inlined axis4 $tg $n: a program did not compile"; sed -n 1,3p "$T/$x.err"; exit 1; }
      mnem "$T/$x" "$T/$x.m"
    done
    ns=$(wc -l < "$T/s.m"); nw=$(wc -l < "$T/w.m")
    [ "$nw" -ge 100 ] || { echo "FAIL derive_accessors_inlined axis4 $tg $n: the twin disassembled to $nw instructions"; exit 1; }
    if ! cmp -s "$T/s.m" "$T/w.m"; then
      echo "FAIL derive_accessors_inlined axis4 $tg $n: \`$acc\` is not the code of \`$raw\` ($ns instructions, the twin $nw)"
      bad4=$((bad4 + 1))
    fi
    if [ $tg = x86_64 ]; then
      j=$(llvm-objdump -d "$T/s" 2> /dev/null | grep -c 'e9 00 00 00 00 ' || true)
      [ "$j" = 0 ] || { echo "FAIL derive_accessors_inlined axis4 $tg $n: $j jmp to the next byte"; bad4=$((bad4 + 1)); }
    fi
    shapes=$((shapes + 1))
  done < "$T/shapes"
done
# A parameter the body reads twice: its argument is evaluated once and kept. Two multiplications in `sq(i * n)`'s
# caller and one in sq itself; a third in the caller is the argument evaluated again.
printf '%s\n' '#inline' 'fn sq(x) { return x * x; }' 'fn work(i, n) { var s = sq(i * n); return s; }' 'syscall(60, work(2, 3) - 36);' > "$T/q.cyr"
"$T/stage1" < "$T/q.cyr" > "$T/q" 2> "$T/q.err" && [ -s "$T/q" ] || { echo "FAIL derive_accessors_inlined axis4: the read-twice program did not compile"; exit 1; }
chmod +x "$T/q"; gq=0; "$T/q" || gq=$?
nq=$(llvm-objdump -d --no-show-raw-insn "$T/q" 2> /dev/null | grep -c 'imul' || true)
if [ "$gq" -ne 0 ] || [ "$nq" -ne 3 ]; then
  echo "FAIL derive_accessors_inlined axis4 x86_64 read_twice: exit $gq (want 0), $nq multiplications (want 3)"
  bad4=$((bad4 + 1))
fi
# An attribute in a body marks nothing (6.7.20's D9), so it changes no code: before the body's work and after its `return`.
printf '%s\n' '#inline' 'fn at(p) {' '    #deprecated("in a body")' '    return load64(p + 8);' '    #pure' '}' \
  'fn work(r) { var s = at(r); return s; }' 'syscall(60, 0);' > "$T/att.cyr"
grep -v '^    #' "$T/att.cyr" > "$T/noatt.cyr"
for x in att noatt; do
  "$T/stage1" < "$T/$x.cyr" > "$T/$x" 2> "$T/$x.err" && [ -s "$T/$x" ] || { echo "FAIL derive_accessors_inlined axis4: the $x program did not compile"; exit 1; }
done
na=$(llvm-objdump -d "$T/att" 2> /dev/null | grep -c 'e9 00 00 00 00 ' || true)
if ! cmp -s "$T/att" "$T/noatt" || [ "$na" != 0 ]; then
  echo "FAIL derive_accessors_inlined axis4 x86_64 attribute_in_body: not the program without the attributes ($na jmp to the next byte)"
  bad4=$((bad4 + 1))
fi
[ "$bad4" = 0 ] || exit 1
[ "$shapes" -ge 46 ] || { echo "FAIL derive_accessors_inlined axis4: only $shapes shapes were compared, want 46"; exit 1; }

# ── axis 5 — the values, the order of evaluation, the names and the types, in each mode ──────
rows=0
for f in derive_accessor_argument_values inline_body_names inline_result_type inline_keeps_tail_calls inline_temp_addresses; do
  want=$(grep -cE '^[^#]*assert_eq\(' "$R/tests/tcyr/crossos/$f.tcyr" || true)
  for mode in CYRIUS_IR=0 CYRIUS_IR=1 CYRIUS_IR=3 CYRIUS_DCE=1; do
    env "$mode" "$T/stage1" < "$R/tests/tcyr/crossos/$f.tcyr" > "$T/v" 2> "$T/v.err" && [ -s "$T/v" ] || {
      echo "FAIL derive_accessors_inlined axis5 $f $mode: does not compile"; grep -m3 '^error' "$T/v.err"; exit 1; }
    chmod +x "$T/v"; g5=0; timeout 60 "$T/v" > "$T/v.out" 2>&1 < /dev/null || g5=$?
    if [ "$g5" -ne 0 ] || ! grep -q ' passed, 0 failed' "$T/v.out"; then
      echo "FAIL derive_accessors_inlined axis5 $f $mode: exit $g5 ($want assertions written)"
      grep 'FAIL' "$T/v.out" | head -5
      exit 1
    fi
    rows=$((rows + 1))
  done
done
[ "$rows" = 20 ] || { echo "FAIL derive_accessors_inlined axis5: $rows of 20 runs"; exit 1; }

# ── axis 6 — every argument runs, whether or not the body comes to its parameter ─────────────
# The second argument has no effect but the fault it ends in: a division by 0 (SIGFPE, 136), a load of address 0
# (SIGSEGV, 139). Called, it is evaluated before the body, which never reads it here. Read in place after `&&`, `||` or a
# `return` it was skipped, and the program went on to exit 9.
ulimit -c 0 2> /dev/null || true
runs6=0
runs_first() { # <label> <expected exit> <the helper> <its call in a fn of z, which is 0>
  printf '%s\n' "$3" "fn work(z): i64 { var r = $4; return r; }" 'var e = work(0);' 'syscall(60, 9);' > "$T/f.cyr"
  "$T/stage1" < "$T/f.cyr" > "$T/f" 2> "$T/f.err" && [ -s "$T/f" ] || { echo "FAIL derive_accessors_inlined axis6 $1: does not compile"; sed -n 1,3p "$T/f.err"; exit 1; }
  chmod +x "$T/f"; g6=0; (timeout 20 "$T/f" > /dev/null 2>&1; exit $?) 2> /dev/null || g6=$?
  [ "$g6" -eq "$2" ] || { echo "FAIL derive_accessors_inlined axis6 $1: exit $g6, want $2: \`$4\` is not evaluated before the body"; exit 1; }
  runs6=$((runs6 + 1))
}
AND='fn f(a, b): i64 { return a != 0 && b > 3; }'
OR='fn f(a, b): i64 { return a == 0 || b > 3; }'
EARLY='fn f(a, b): i64 { return a; return b; }'
NEST='fn f(a, b): i64 { return (a != 0 && (a + 1) > b) + a; }'
for h in '' '#inline'; do
  w=called; [ -n "$h" ] && w=inlined
  nl='
'
  runs_first "and_divides $w" 136 "$h$nl$AND" 'f(z, 100 / z)'
  runs_first "and_loads $w" 139 "$h$nl$AND" 'f(z, load64(z))'
  runs_first "or_loads $w" 139 "$h$nl$OR" 'f(z, load64(z))'
  runs_first "after_a_return $w" 139 "$h$nl$EARLY" 'f(z, load64(z))'
  runs_first "inside_parentheses $w" 139 "$h$nl$NEST" 'f(z, load64(z))'
  runs_first "control $w" 9 "$h$nl$AND" 'f(z, z + 100)'
done
runs_first "a small generic, unasked" 139 'fn f<T>(a: T, b: T): i64 { return a != 0 && b > 3; }' 'f(z, load64(z))'
[ "$runs6" = 13 ] || { echo "FAIL derive_accessors_inlined axis6: $runs6 of 13 runs"; exit 1; }

echo "PASS derive_accessors_inlined: generated accessors inlined ($((NC - NB)) callq over the baseline; out-of-line is 4) · stacked #derive still fires · a plain fn of the same shape stays out of line ($((PC - PB)) callq over its baseline) · $shapes accessor uses are their load / store, instruction for instruction (x86_64, aarch64) · values, order, names and types hold in 4 modes · every argument runs ($runs6 probes)"
exit 0
