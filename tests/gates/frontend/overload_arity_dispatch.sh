#!/bin/sh
# Gate: overload-suffix dispatch must be ARITY-AWARE and POSITION-CONSISTENT.
#
# Covers the three v6.5.1 fixes. Each axis fails on the v6.5.0 compiler, so this
# gate is non-vacuous — see the mutation notes on each block.
#
# Background. cyrius auto-routes `base(a, ...)` to a sibling `base_str` / `base_int`
# when argument 1's type matches. Two defects had ridden along since the mechanism
# landed (v5.10.25):
#
#   1. The redirect never checked the TARGET's parameter count, so a 1-argument call
#      could be rewritten into a call to a 2-argument function — surplus parameter
#      bound to garbage, reported as a mere *warning*, binary emitted anyway. This
#      silently broke `bayan_json_v_parse(someStr)` across the whole ecosystem and
#      cost bayan a breaking public-API rename (1.3.0) to escape.
#   2. `PARSE_RETURN`'s tail-call fast path emits epilogue+jmp itself and never
#      consulted the overload tables at all, so `return f(s)` called the BASE while
#      `var r = f(s)` correctly routed to `f_str`. A `return` of an overloaded call
#      ran the wrong function, with no diagnostic.
#
# The corpus had ZERO coverage of either shape (fix 1 changes 0 of 253 .tcyr), which
# is exactly why both survived so long. Hence this gate.
#
# 6.7.9 — axis 7: the arity gate judges a sibling defined BELOW the call as it judges
# one above it. CYCC overrides the compiler (a candidate built from a patched src).
# 6.7.11 — axis 8: a sibling with NO definition never takes the call (the user's decision (b)).
# 6.8.8 — axis 9: a call routed to a `_ptr` sibling whose base nobody defines says nothing.
# 6.8.8 — axis 10: what the compiler knows is an integer reaches the `_int` sibling in every spelling (agent default b50).
# 6.8.9 — axes 6 and 10: a literal is one of them, 0 too, and a float for a cstring is refused.
#
# mutant: routed_name_is_registered src/frontend/parse/fn/call.cyr PARSE_FNCALL "    if (fi < 0) { _rfi = _fnc_ptr_only(S, noff); }" => "" -> "the filed program"
# mutant: any_unknown_name_is_routed src/frontend/parse/fn/call.cyr _fnc_ptr_only "    if (PEEKT(S) != 27) { return 0 - 1; }\n" => "" -> "a call that is not routed is undefined"
# mutant: a_range_variable_is_a_text src/frontend/parse/ctrl.cyr PARSE_FOR "if (fili >= 0) { SLINTD(S, fili); }" => "if (fili >= 0) { fili = fili; }" -> "N1: a range's variable"
# mutant: a_constant_is_a_text src/frontend/parse/fn/call_kind.cyr _ik_name "    if (GVECP(S, vi) == 1) { return 1; }\n" => "" -> "N3: a const that is a whole number"
# mutant: one_known_operand_is_enough src/frontend/parse/fn/call_kind.cyr _ik_val "        if (_ik_val(S, p + 1, e) == 0) { return 0; }" => "        if (_ik_val(S, p + 1, e) == 1) { return 1; }" -> "S18: an untyped name's sum may be an address"
# mutant: any_field_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_field "    return _cstr_tok_int(S, fi + 2);" => "    return 1;" -> "M16: a field declared T may hold anything"
# mutant: an_i64_element_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_elem "_ek_w(d) >= 8" => "_ek_w(d) > 8" -> "E1: an i64 array's element may be a text"
# mutant: a_bool_element_is_a_text src/frontend/parse/fn/call_kind.cyr _ik_elem "    if (_ek_fk(d) == 16) { return 1; }\n" => "" -> "E16: a bool array's"
# mutant: any_range_counts src/frontend/parse/ctrl.cyr PARSE_FOR "var firk = _ik_val(S, fiti + 2, GTI(S) - 2);" => "var firk = 1;" -> "N12: the variable of a range over a text's addresses"
# mutant: a_ranges_end_is_not_asked src/frontend/parse/ctrl.cyr PARSE_FOR "            if (firk == 0) { firk = _ik_rend(S); }" => "" -> "N14: a range whose end is a number"
# mutant: a_slices_len_is_a_text src/frontend/parse/fn/call_kind.cyr _ik_field "_noff_is(S, TOKVAL(S, dt + 1), \"len\", 3); } }" => "0; } }" -> "E19: a slice's len"
# mutant: only_an_i64_call_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_code "    if (c < 0 - 8) { return 0; }" => "    if (c != 0 - 8) { return 0; }" -> "C1: a call declared i32"
# mutant: a_closure_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_cmp "    if (t == 35 || t == 54) { return 0; }\n" => "" -> "S26: a closure whose body compares"
# mutant: a_t_of_i64_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_call "            if (w == 0 - 8) { return 0; }\n" => "" -> "C7: ... and at i64 it may be anything"
# mutant: a_method_of_t_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_ret "    if (_gen_ret_tparam(S, fi) >= 0) { return 0; }\n" => "" -> "M24: a method declared T may give anything"
# mutant: a_float_field_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_field "    if (GFFK(S, si, fi) != 0) { return 0; }\n" => "" -> "a float to cstring param, r.g"
# mutant: a_float_element_is_a_number src/frontend/parse/fn/call_kind.cyr _ik_elem "    if (_ek_lt(d) != 0) { return 0; }\n" => "" -> "a float to cstring param, a[0]"
# mutant: a_literal_is_not_routed src/frontend/parse/fn/call_kind.cyr _ik_arg "    return _ik_val(S, a, _arg_next(S, a));" => "    if (_ik_lit(S, a) == 1) { return 0; }\n    return _ik_val(S, a, _arg_next(S, a));" -> "literal 0, with an _int sibling"
# mutant: a_float_is_passed src/frontend/parse/expr/stamp.cyr _bx_pcmpe_arg "    _csf_arg(S, fi, ord, t, en);" => "" -> "a float to cstring param, 1.5"
# mutant: a_float_operand_is_passed src/frontend/parse/fn/call_agg.cyr _op_rhs "    _csf_arg(S, fi, 1, rb, er);" => "" -> "a float operand for a cstring"
# mutant: an_f32_is_passed src/frontend/parse/fn/call_args.cyr _csf_arg "    elif (st == F32_TYID) { w = \"an f32\"; w3 = 1; }\n" => "" -> "a float to cstring param, h"
# mutant: a_reader_of_numbers_is_a_sibling src/frontend/parse/fn/call.cyr _fnc_int_sib "    if (_ik_takes(S, t) == 0) { return 0 - 1; }" => "" -> "an _int sibling that takes a cstring"
# mutant: a_reader_through_a_pointer_is_a_sibling src/frontend/parse/fn/call_kind.cyr _ik_takes "    return 1 - _pptr_param(S, t, 0);" => "    return 1;" -> "an _int sibling that takes a *u8"
# mutant: a_reader_of_a_struct_is_a_sibling src/frontend/parse/fn/call_kind.cyr _ik_takes " || GFPSID(S, t, 0) != 0" => "" -> "an _int sibling that takes a Str"
# mutant: null_is_not_said src/frontend/parse/fn/call.cyr _fnc_int_sib "    if (_ik_lit(S, GTI(S)) == 1) { _ik_null(S, fi, t, _ie_pe - 1); }\n" => "" -> "ask(0), and ask's body is if (s == 0)"
# mutant: null_is_said_of_any_number src/frontend/parse/fn/call_kind.cyr _ik_null "TOKVAL(S, k) != 0 || " => "" -> "... the two ways it names"
# mutant: null_is_said_of_any_base src/frontend/parse/fn/call_kind.cyr _ik_null " || _ik_tests(S, fi) == 0" => "" -> "... a base that never asks"
# mutant: any_test_against_0_asks src/frontend/parse/fn/call_kind.cyr _ik_tests "if (STREQ(S, TOKVAL(S, i), nm) == 1) {" => "if (S != 0) {" -> "... a base that never asks"
# mutant: any_base_is_routed src/frontend/parse/fn/call.cyr _fnc_int_sib "    if (GFRS(S, fi) != 0 - 8) { return 0 - 1; }\n" => "" -> "a base that returns no i64"
# mutant: a_parameter_of_t_is_a_text src/frontend/parse/expr/stamp.cyr _bx_tp_kind "    if (c < 0 && c > 0 - 8) { return 6; }\n" => "" -> "println(x) in a generic"
# mutant: a_parameter_of_i64_is_a_number src/frontend/parse/expr/stamp.cyr _bx_tp_kind "c > 0 - 8) { return 6; }" => "c > 0 - 9) { return 6; }" -> "G6: of two, each its own"
# mutant: an_empty_value_without_end src/frontend/parse/fn/call_kind.cyr _ik_one "            if (e == a + 2) { return 0; }" => "" -> "an empty value, ()"
# mutant: a_wrapped_literal_is_passed src/frontend/parse/fn/call_kind.cyr _check_int_lit_cstring_arg "    if (TOKTYP(S, lt) != 1) { if (TOKTYP(S, lt) != 10) { return 0; } }" => "    if (TOKTYP(S, lt) != 1) { return 0; }" -> "literal (42) to cstring param"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC="${CYCC:-$ROOT/build/cycc}"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: overload_arity_dispatch: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix under $D for axis 8's PE row (never ~/.wine), torn down with its server dir on
# exit by gate.inc's `_wine_down`.
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
fails=0

# Compile $1 (source text; $2 an optional compiler flag) and echo the run exit code, or NOEMIT if no binary.
run() {
    printf '%s' "$1" > "$D/p.cyr"
    ( cd "$ROOT" && cat "$D/p.cyr" | "$CC" ${2:-} > "$D/p.bin" 2>"$D/p.err" ) || true
    if [ ! -s "$D/p.bin" ]; then echo "NOEMIT"; return; fi
    chmod +x "$D/p.bin"
    "$D/p.bin" >/dev/null 2>&1 && echo 0 || echo $?
}

check() { # check <label> <expected> <actual>
    if [ "$2" = "$3" ]; then
        echo "  ok: $1 ($3)"
    else
        echo "  FAIL: $1 — expected $2, got $3"
        fails=$((fails + 1))
    fi
}

HDR='include "lib/result.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
'
# str_new(data, len) — pass BOTH args. A 1-arg str_new is itself an arity error now.
MKSTR='var s: Str = str_new("x", 1);'

# ---------------------------------------------------------------------------
# AXIS 1 — SAME ARITY must redirect, in all three call positions.
# Mutation: revert the PARSE_RETURN divert (the _fnt_ovstr/_fnt_ovint block in
# parse/fn/ret.cyr) and the `return/tail` line drops to 11 — that WAS v6.5.0.
# ---------------------------------------------------------------------------
SAME='fn f(a): i64 { return 11; }
fn f_str(a): i64 { return 22; }
fn id(x): i64 { return x; }
'
echo "axis 1 — same arity redirects (want 22 in every position):"
check "same-arity assign"      22 "$(run "$HDR$SAME"'fn main(): i64 { '"$MKSTR"' var r = f(s); return r; }')"
check "same-arity return/tail" 22 "$(run "$HDR$SAME"'fn main(): i64 { '"$MKSTR"' return f(s); }')"
check "same-arity nested arg"  22 "$(run "$HDR$SAME"'fn main(): i64 { '"$MKSTR"' var r = id(f(s)); return r; }')"

# ---------------------------------------------------------------------------
# AXIS 2 — MISMATCHED ARITY must NOT redirect; the base is the correct callee.
# Mutation: drop the _OV_ARITY_OK guard from either dispatch arm and the assign
# and nested lines become 22 (the hijack) — that WAS v6.5.0.
# ---------------------------------------------------------------------------
MISM='fn g(a): i64 { return 11; }
fn g_str(buf, len): i64 { return 22; }
fn id(x): i64 { return x; }
'
echo "axis 2 — mismatched arity does NOT redirect (want 11 in every position):"
check "mismatch assign"      11 "$(run "$HDR$MISM"'fn main(): i64 { '"$MKSTR"' var r = g(s); return r; }')"
check "mismatch return/tail" 11 "$(run "$HDR$MISM"'fn main(): i64 { '"$MKSTR"' return g(s); }')"
check "mismatch nested arg"  11 "$(run "$HDR$MISM"'fn main(): i64 { '"$MKSTR"' var r = id(g(s)); return r; }')"

# ---------------------------------------------------------------------------
# AXIS 3 — a wrong argument count is an ERROR and withholds the binary.
# Mutation: change the `error:` back to `warning:` and drop `_had_error = 1` in
# _CHECK_ARITY; NOEMIT becomes an exit code and the binary ships with a garbage
# parameter — that WAS every release up to v6.5.0.
# ---------------------------------------------------------------------------
echo "axis 3 — wrong arg count is fatal:"
check "arity mismatch withholds binary" NOEMIT \
    "$(run 'fn two(a, b): i64 { return a + b; }
fn main(): i64 { return two(7); }')"

# Every bad call site is reported in ONE compile: _CHECK_ARITY must NOT set _panic
# (an arity mismatch is not a token-stream desync). Mutation: add `_panic = 1` and
# this collapses to 1.
printf 'fn two(a, b): i64 { return a + b; }\nfn main(): i64 { var x = two(1); var y = two(2); var z = two(3); return x; }\n' > "$D/m.cyr"
( cd "$ROOT" && cat "$D/m.cyr" | "$CC" > /dev/null 2>"$D/m.err" ) || true
check "all 3 bad sites reported in one compile" 3 "$(grep -c '^error:' "$D/m.err" || true)"

# ---------------------------------------------------------------------------
# AXIS 4 — the legitimate cstr+len / Str pair still works. This is the shape the
# whole mechanism exists for and the one a naive "just stop redirecting" fix breaks:
# base takes (buf, len), the _str sibling takes (s), and a 1-arg call with a Str
# must reach the sibling.
# ---------------------------------------------------------------------------
echo "axis 4 — the cstr+len / Str pair the mechanism exists for:"
PAIR='fn w(buf, len): i64 { return 11; }
fn w_str(s): i64 { return 22; }
'
check "1-arg Str call reaches _str sibling" 22 \
    "$(run "$HDR$PAIR"'fn main(): i64 { '"$MKSTR"' var r = w(s); return r; }')"
check "2-arg cstr+len call stays on base"  11 \
    "$(run "$HDR$PAIR"'fn main(): i64 { var r = w(0, 0); return r; }')"

# ---------------------------------------------------------------------------
# AXIS 5 — the `_int` route must fire ONLY when the base's param 0 is explicitly
# annotated `: cstring`. That annotation IS the condition the route was guessing at:
# "this param wants a POINTER, so convert the number for it". Without the gate, ANY
# base declaring an i64 return got its calls rerouted to a `_int` sibling whenever
# argument 1 was a bare fn call — so a plain user pair silently ran the wrong body
# (`take(make())` executed `take_int`), while `take(v)` and `take(42)` did not. The
# same value, routed differently depending on whether it passed through a variable.
# Mutation: drop the `& 1` cstrmask test from the _int arm in parse/fn/call.cyr → 22.
echo "axis 5 — the _int route requires an explicit ': cstring' param 0:"
UNANN='fn take(a): i64 { return 11; }
fn take_int(a): i64 { return 22; }
fn mk(): i64 { return 7; }
'
check "unannotated user pair stays on base" 11 \
    "$(run "$UNANN"'fn main(): i64 { var r = take(mk()); return r; }')"
ANN='fn emit(a: cstring): i64 { return 11; }
fn emit_int(a): i64 { return 22; }
fn mk(): i64 { return 7; }
'
check "cstring-annotated base still routes"  22 \
    "$(run "$ANN"'fn main(): i64 { var r = emit(mk()); return r; }')"

# ---------------------------------------------------------------------------
# AXIS 6 — an integer LITERAL passed to a `: cstring` param is a hard error.
# It used to compile with NO diagnostic and SIGSEGV, because the callee dereferences
# the number as a char*: `println(42)` printed nothing and died on signal 11. A literal
# is the one case cyrius CAN judge — an i64 variable or a fn-call result is genuinely
# indistinguishable from a pointer under ADR-002, but a literal is known at parse time
# to be a number. `0` stays legal: it is the idiomatic NULL.
# Mutation: revert `_had_error = 1` to a `warning:` prefix → an exit code, not NOEMIT.
echo "axis 6 — integer literal to a ': cstring' param is fatal:"
LIT='fn want(a: cstring): i64 { return 11; }
'
check "literal 42 to cstring param"  NOEMIT "$(run "$LIT"'fn main(): i64 { return want(42); }')"
check "literal 0 (NULL) still legal" 11     "$(run "$LIT"'fn main(): i64 { return want(0); }')"
# 6.8.8: in parentheses it is the same literal.
check "literal (42) to cstring param" NOEMIT "$(run "$LIT"'fn main(): i64 { return want((42)); }')"
check "literal ((0)) still legal"     11     "$(run "$LIT"'fn main(): i64 { return want(((0))); }')"
# 6.8.9: with an `_int` sibling a literal is a number as `-5` and a const are, 0 among them: both go to it. A base that does not return
# an i64 is never routed (6.0.3).
SIB="$LIT"'fn want_int(a: i64): i64 { return 22; }
fn data(a: cstring) { return 11; }
fn data_int(a: i64): i64 { return 22; }
'
check "literal 42, with an _int sibling" 22 "$(run "$SIB"'fn main(): i64 { return want(42); }')"
check "literal 0, with an _int sibling"  22     "$(run "$SIB"'fn main(): i64 { return want(0); }')"
# 6.8.9: a sibling whose first parameter is no number is none: parse_int reads a number out of a text, and parse(0), no text, called it.
for t in cstring Str '*Str' '*u8' '*P' P; do
    check "an _int sibling that takes a $t" "11 0 0" "$(run 'include "lib/string.cyr"
struct P { a: i64; }
struct Str { data: *u8; len: i64; }
const NUL = 0;
fn parse(s: cstring): i64 { if (s == 0) { return 11; } return 12; }
fn parse_int(s: '"$t"'): i64 { return 22; }
fn at0(k: i64): i64 { if (parse(NUL) != 11 || parse(k) != 11 || parse(k + 0) != 11) { return 33; } return parse(0); }
fn main(): i64 { return at0(0); }
syscall(60, main());
') $(grep -c '^warning:' "$D/p.err" || true) $(grep -c '^error:' "$D/p.err" || true)"
done
check "a base that returns no i64"       11     "$(run "$SIB"'fn go(x: i64): i64 { return data(x + 1); } fn main(): i64 { return go(1); }')"
check "... nor its 0"                    11     "$(run "$SIB"'fn main(): i64 { return data(0); }')"
# 6.8.9: a float is refused by name, with a sibling and without one: its bits were read as the text's address (rc 139).
flt() { # flt <base> <the value> : how many of the refusal's words the compiler wrote, and whether an image came
    fr=$(run "$SIB"'fn only(a: cstring): i64 { return 11; }
struct RF { f: f64; g: f32; s: cstring; }
impl RF { fn mc(self, a: cstring): i64 { return 11; } }
struct Z3 { a: i64; b: i64; c: i64; }
fn Z3_mul(x: Z3, a: cstring): i64 { return 11; }
fn ge(): f64 { return 2.5; }
fn go(d: f64, h: f32): i64 { var r = RF { 1.5, 1.5, "x" }; var z = Z3 { 1, 2, 3 }; var a: f32[2]; return '"$1"'; }
fn main(): i64 { var h: f32 = 1.5; return go(2.5, h); }')
    echo "$fr $(grep -c "^error:.*cannot pass an f[36][24] to cstring parameter 'a' of '.*' - a float is no text: fmt_float(" "$D/p.err" || true)"
}
for x in 1.5 -1.5 d 'd + 1.0' h r.f r.g 'a[0]' 'ge()' 'if (d > 1.0) { 1.5 } else { d }'; do
    check "a float to cstring param, $x" "NOEMIT 2" "$(flt "want($x) + only($x)")"
done
check "a float to a method, to callptr"  "NOEMIT 2" "$(flt 'r.mc(d) + callptr(&only, d)')"
check "a float operand for a cstring"    "NOEMIT 2" "$(flt 'z * d + (z * 1.5)')"
check "a float in a returned call"       "NOEMIT 1" "$(flt 'only(d)')"
check "a comparison of floats is a number" "22 0"   "$(flt 'want(d > 1.0)')"
# ... and in every kind of call: captured in a closure, a generic's own parameter and its T, an #inline fn, a default's place, named, at top level.
run 'include "lib/alloc.cyr"
include "lib/fnptr.cyr"
fn a(k: i64, s: cstring = 0): i64 { return 1; }
#inline
fn b(s: cstring): i64 { return 1; }
fn c<T>(x: T, s: cstring): i64 { return 1; }
fn e<T>(x: T): i64 { return b(x); }
var gf: f64 = 1.5;
fn t(f: f64): i64 { var g = |z| { return b(f); }; return a(1, f) + c(1, f) + c<i64>(1, 2.5) + a(s: f, k: 1) + fncall2(&a, 1, f) + b((f)) + fncall1(g, 1); }
var r = a(1, gf);
syscall(60, t(1.5) + e(1.5) + e("x"));
' > /dev/null
check "a float in every kind of call" "9 9" "$(grep -c '^error:' "$D/p.err" || true) $(grep -c "^error:.*cannot pass an f64 to cstring parameter 's' of '[abc]' - a float is no text: fmt_float(" "$D/p.err" || true)"
# The cure that the message names compiles and prints.
run 'include "lib/fmt.cyr"
fn m(): i64 { var h: f32 = 1.5; fmt_float(2.25, 2); fmt_float(f32_to(h), 2); return 0; }
syscall(60, m());
' > /dev/null
check "... and the cure it names" "2.251.50" "$("$D/p.bin" 2> /dev/null | tr -d '\n' || true)"
# 6.8.9: f(0) called f with no text through 6.8.8. Where f asks whether its text is there that was right, so the one 0 is said, with both ways to
# write it. A fn that never asks crashed on it, and println(0) is the number.
nul() { # nul <body of the base> <the call> : the exit status, and how many of the warning's words the compiler wrote
    nr=$(run 'include "lib/string.cyr"
fn ask(s: cstring): i64 { '"$1"' }
fn ask_int(n: i64): i64 { return 22; }
const NUL = 0;
fn main(): i64 { var t: cstring = 0; return '"$2"'; }
syscall(60, main());
')
    echo "$nr $(grep -c "^warning:.*: 0 is a number for 'ask_int' here (6.8.9), and 'ask' takes a 0 for no text - write \`ask_int(0)\` for the number, or \`var s: cstring = 0;\` and pass \`s\`" "$D/p.err" || true) $(grep -c '^warning:' "$D/p.err" || true)"
}
for b in 'if (s == 0) { return 11; } return 1;' 'if (0 != s) { return 1; } return 11;' 'if (!s) { return 11; } return 1;' 'if (s) { return 1; } return 11;'; do
    check "ask(0), and ask's body is $b" "22 1 1" "$(nul "$b" 'ask(0)')"
done
check "... in parentheses"                  "22 1 1" "$(nul 'if (s == 0) { return 11; } return 1;' 'ask((0))')"
check "... the two ways it names, a const, 7" "33 0 0" "$(nul 'if (s == 0) { return 11; } return 1;' 'ask(t) + ask_int(0) + (ask(NUL) + ask(7) - 44)')"
check "... a base that never asks, println" "22 0 0" "$(nul 'var n = 0; if (n == 0) { return load8(s); } return n;' 'ask(0) + println(0) - println(0)')"
# ... and an argument that is no value is an error, with an `_int` sibling too: the reader of the value asked `()` without end.
for x in '()' '(())' '-()' '1 + ()'; do
    printf 'fn wa(a: cstring): i64 { return 1; }\nfn wa_int(a: i64): i64 { return 2; }\nfn main(): i64 { return wa(%s); }\n' "$x" > "$D/n.cyr"
    rc=0; ( ulimit -c 0; timeout 20 "$CC" < "$D/n.cyr" > "$D/n.bin" 2> "$D/n.err" ) || rc=$?
    check "an empty value, $x" "1 1" "$rc $(grep -c '^error:.*unexpected' "$D/n.err" || true)"
done

# ---------------------------------------------------------------------------
# AXIS 7 — a sibling defined BELOW the call is judged as one defined ABOVE it (6.7.9).
# Pass 1 records every definition's count, defaults row and variadic flag before pass 2
# parses a call, yet `_OV_ARITY_OK` let a not-yet-emitted sibling through unjudged: `h(s)`
# reached a 2-parameter `h_str` defined below it — garbage for the second parameter on
# 6.5.1 – 6.7.6, refused naming `h_str` since 6.7.7 (F2 checks every forward call) — while
# the same sibling above the call was judged and `h` ran. Routing hung on definition order.
# One row per cell of the filing's table (2- / 1-parameter sibling, above / below), the
# _int arm, both count bounds, a defaulted and a variadic sibling, and the filed repro
# verbatim (docs/development/issues/archived/2026-10-09-overload-router-forward-target-arity-unjudged.md).
# Mutation: put back `if (L64(_fnt_offsets + fi * 8) < 0) { return 1; }` (the GFDS half
# dropped) and every "below, not routed" row goes NOEMIT; judge the count without
# `_pd_min` (min = the parameter count) and both defaulted rows drop to 11; move the
# variadic test below the count and the variadic row drops to 11.
# ---------------------------------------------------------------------------
echo "axis 7 — a sibling defined below the call is judged as one above it:"
H1='fn h(a): i64 { return 11; }
'
H_STR2='fn h_str(s: Str, k): i64 { return 22 + k; }
'
H_STR1='fn h_str(s: Str): i64 { return 22; }
'
H_MAIN='fn main(): i64 { '"$MKSTR"' var r = h(s); return r; }
'
check "2-param _str sibling above: not routed"   11 "$(run "$HDR$H1$H_STR2$H_MAIN")"
check "2-param _str sibling below: not routed"   11 "$(run "$HDR$H1$H_MAIN$H_STR2")"
check "2-param below, return/tail: not routed"   11 \
    "$(run "$HDR$H1"'fn main(): i64 { '"$MKSTR"' return h(s); }
'"$H_STR2")"
check "1-param _str sibling above: routed"       22 "$(run "$HDR$H1$H_STR1$H_MAIN")"
check "1-param _str sibling below: routed"       22 "$(run "$HDR$H1$H_MAIN$H_STR1")"
# The upper bound: a 2-argument call, a 1-parameter sibling (argc > max).
T2='fn t2(a, b): i64 { return 11; }
'
T2_STR='fn t2_str(s: Str): i64 { return 22; }
'
T2_MAIN='fn main(): i64 { '"$MKSTR"' var r = t2(s, 7); return r; }
'
check "2-arg call, 1-param sibling above: not routed" 11 "$(run "$HDR$T2$T2_STR$T2_MAIN")"
check "2-arg call, 1-param sibling below: not routed" 11 "$(run "$HDR$T2$T2_MAIN$T2_STR")"
# A defaulted forward sibling: its min (pass 1's defaults row) admits the 1-argument call,
# which reaches it with the default filled (20 + 5).
D1='fn d(a): i64 { return 11; }
'
D_STR='fn d_str(s: Str, k = 5): i64 { return 20 + k; }
'
D_MAIN='fn main(): i64 { '"$MKSTR"' var r = d(s); return r; }
'
check "defaulted sibling above: routed, default filled" 25 "$(run "$HDR$D1$D_STR$D_MAIN")"
check "defaulted sibling below: routed, default filled" 25 "$(run "$HDR$D1$D_MAIN$D_STR")"
# A variadic forward sibling takes any tail: a 3-argument call to its one named
# parameter is routed.
check "variadic _str sibling below, 3 args: routed" 22 \
    "$(run "$HDR"'fn v(a, b, c): i64 { return 11; }
fn main(): i64 { '"$MKSTR"' var r = v(s, 1, 2); return r; }
fn v_str(s: Str, ...): i64 { return 22; }
')"
# The _int arm runs the same gate.
E1='fn em(a: cstring): i64 { return 11; }
fn mk(): i64 { return 7; }
fn main(): i64 { var r = em(mk()); return r; }
'
check "_int arm, 2-param sibling below: not routed" 11 \
    "$(run "$E1"'fn em_int(a, k): i64 { return 22 + k; }
')"
check "_int arm, 1-param sibling below: routed"     22 \
    "$(run "$E1"'fn em_int(a): i64 { return 22; }
')"
# The filed repro, verbatim: `pr` runs for both calls (1 * 10 + 1).
check "filed repro: pr(s) reaches pr, exit 11" 11 \
    "$(run 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn pr(x): i64 { return 1; }
fn main(): i64 { alloc_init(); var s: Str = str_from("ab"); return pr(s) * 10 + pr(5); }
fn pr_str(s: Str, k): i64 { return k; }
syscall(60, main());
')"

# ---------------------------------------------------------------------------
# AXIS 8 — a sibling with NO definition never takes the call (6.7.11, the user's decision (b),
# 2026-10-13; docs/development/issues/archived/2026-10-11-overload-router-undefined-sibling-under-allow-undef-decision.md).
# `_OV_ARITY_OK` let a target with no recorded definition (offset < 0, GFDS 0 — a name only CALLED
# somewhere) through, "into the undefined-function diagnostic": `pr(s)`, written to the DEFINED `pr`,
# was sent to the undefined `pr_str`. The default build was refused only because that route made the
# name reachable; under --allow-undef the call trapped (x86 / aarch64 rc 132, PE 29). The route also
# hung on text order (a sibling first named BELOW the call was never registered in time: 11). Now the
# base takes the call in every build and position, and in an `object;` unit, where a sibling defined
# in another object is such a name too. cx refuses every undefined call (no --allow-undef): no row.
# Mutation: put back `return 1` for a target with no definition -> RED every row below but the
# below-named one (132 / NOEMIT / 2 relocations; aarch64 132, PE 29).
# ---------------------------------------------------------------------------
echo "axis 8 — a sibling with no definition never takes the call:"
OVR='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn pr(x): i64 { return 1; }
fn other(): i64 { return pr_str(0); }    # pr_str is named, never defined
fn main(): i64 { alloc_init(); var s: Str = str_from("ab"); return pr(s) * 10 + pr(5); }
syscall(60, main());
'
check "filed repro, --allow-undef: pr(s) reaches pr (was 132)"       11 "$(run "$OVR" --allow-undef)"
check "filed repro, default build: builds, pr(s) reaches pr (was refused)" 11 "$(run "$OVR")"
check "the undefined sibling named below the call (11 before too)"   11 \
    "$(run 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn pr(x): i64 { return 1; }
fn main(): i64 { alloc_init(); var s: Str = str_from("ab"); return pr(s) * 10 + pr(5); }
fn later(): i64 { return pr_str(0); }
syscall(60, main());
' --allow-undef)"
check "return / var / assignment, --allow-undef (was 132)"          111 \
    "$(run 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn pr(x): i64 { return 1; }
fn other(): i64 { return pr_str(0); }
fn t(s: Str): i64 { return pr(s); }
fn main(): i64 { alloc_init(); var s: Str = str_from("ab"); var a = pr(s); var b = 0; b = pr(s); return t(s) * 100 + a * 10 + b; }
syscall(60, main());
' --allow-undef)"
OVI='include "lib/syscalls.cyr"
fn em(a: cstring): i64 { return 11; }
fn mk(): i64 { return 7; }
fn other(): i64 { return em_int(0); }    # em_int is named, never defined
fn main(): i64 { var r = em(mk()); return r; }
syscall(60, main());
'
check "_int arm, an undefined em_int, --allow-undef (was 132)"      11 "$(run "$OVI" --allow-undef)"
check "_int arm, default build: builds (was refused)"               11 "$(run "$OVI")"
# A defined sibling still routes, above and below (axis 4 and axis 7's "routed" rows).
# An `object;` unit: `pr(s)` calls `pr`, so the only relocation against `pr_str` is `other`'s (was 2).
if command -v readelf > /dev/null 2>&1; then
    printf '%s' 'object;
include "lib/alloc.cyr"
include "lib/str.cyr"
fn pr(x): i64 { return 1; }
fn other(): i64 { return pr_str(0); }
fn app_main(): i64 { var s: Str = str_from("ab"); return pr(s) * 10 + pr(5); }
' > "$D/o.cyr"
    ( cd "$ROOT" && "$CC" < "$D/o.cyr" > "$D/o.o" 2> "$D/o.err" ) || true
    check "object; unit: one relocation against pr_str, other's (was 2)" 1 \
        "$(readelf -r "$D/o.o" 2> /dev/null | grep -c ' pr_str' || true)"
else
    echo "  SKIP: the object-mode row (readelf is not installed)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi
# The other forks: the filed repro under --allow-undef on aarch64 (qemu) and PE (wine), each compiler
# built from this tree by $CC. A fork this box cannot run is a SKIP by name, exit 77.
printf '%s' "$OVR" > "$D/x.cyr"
if ! command -v qemu-aarch64 > /dev/null 2>&1; then
    echo "  SKIP: the aarch64 row (qemu-aarch64 is not installed)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif ( cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null ) && [ -s "$D/cc_a64" ]; then
    chmod +x "$D/cc_a64"
    ( cd "$ROOT" && "$D/cc_a64" --allow-undef < "$D/x.cyr" > "$D/x_a64" 2> /dev/null ) || true
    r=NOEMIT
    if [ -s "$D/x_a64" ]; then chmod +x "$D/x_a64"; r=0; ( ulimit -c 0; qemu-aarch64 "$D/x_a64" ) > /dev/null 2>&1 || r=$?; fi
    check "aarch64 (qemu): filed repro, --allow-undef (was 132)" 11 "$r"
else
    echo "  FAIL: the aarch64 row: src/main_aarch64.cyr did not build"; fails=$((fails + 1))
fi
if command -v wine > /dev/null 2>&1; then
    ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" --allow-undef < "$D/x.cyr" > "$D/x_pe.exe" 2> /dev/null ) || true
    r=NOEMIT
    if [ -s "$D/x_pe.exe" ]; then
        r=0
        ( cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine ./x_pe.exe > /dev/null 2>&1 ) || r=$?
    fi
    check "PE (wine): filed repro, --allow-undef (was 29, the trap)" 11 "$r"
else
    echo "  SKIP: the PE row (wine is not installed)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

# ---------------------------------------------------------------------------
# AXIS 9 (6.8.8) — `base(&x)` WITH A `base_ptr` ALONE is `base_ptr(&x)`, with no message. The name `base` was entered in the fn table
# before the call was routed, and nothing defined it: "undefined function 'f32v8_lane7'" for a program that works (the filed
# program). A call that is not routed says it as before, and a base that is there keeps its own calls.
# ---------------------------------------------------------------------------
echo "axis 9 — a call that is routed to its _ptr sibling names no undefined function:"
wn() { r=$(run "$1"); echo "$r $(grep -c '^warning' "$D/p.err" || true) $(grep -c "undefined function '$2'" "$D/p.err" || true)"; }
PS='fn zz_ptr(p): i64 { return load64(p); }
'
check "f32v8_lane7(&a), the filed program" "8 0 0" "$(wn 'include "lib/simd.cyr"
fn m(): i64 { var a: f32v8 = f32v8_make(1, 2, 3, 4, 5, 6, 7, 8); return f32v8_lane7(&a); }
syscall(60, m());
' f32v8_lane7)"
check "returned, bound, an argument, a statement, in a closure, before its sibling" "18 0 0" "$(wn 'include "lib/fnptr.cyr"
include "lib/alloc.cyr"
fn g(p): i64 { var a = 2; zz(&a); var x = zz(&a); return zz(&a) + x; }
fn id(x): i64 { return x; }
fn m(): i64 { var b = 7; var f = |n| { var c = n; return zz(&c); }; return g(0) + id(zz(&b)) + fncall1(f, 7); }
'"$PS"'syscall(60, m());
' zz)"
check "a call that is not routed is undefined, named twice" "NOEMIT 2 2" "$(wn "$PS"'fn m(): i64 { var a = 2; return zz(&a) + zz(5); }
syscall(60, m());
' zz)"
check "a base of its own is not lost: zz(5) and zz(&a)" "7 0 0" "$(wn "$PS"'fn zz(v): i64 { return v; }
fn m(): i64 { var a = 2; return zz(&a) + zz(5); }
syscall(60, m());
' zz)"

# ---------------------------------------------------------------------------
# AXIS 10 (6.8.8, agent default b50) — A VALUE THE COMPILER KNOWS IS AN INTEGER GOES TO THE `_int` SIBLING IN EVERY SPELLING.
# `println` of a range's variable, a const, a field declared i64, `x + 1` and `-x` crashed (rc 139): only a name and a call
# declared an integer were routed. Each row is an assertion of the test, which runs on every machine; here its red rows are
# named. And the filed programs, by what they print.
# ---------------------------------------------------------------------------
echo "axis 10 — what is known to be an integer reaches the _int sibling:"
TV="$ROOT/tests/tcyr/crossos/int_value_routes_int_overload.tcyr"
got=NOEMIT
( cd "$ROOT" && "$CC" < "$TV" > "$D/v.bin" 2> "$D/v.err" ) || rm -f "$D/v.bin"
if [ -s "$D/v.bin" ]; then
    chmod +x "$D/v.bin"
    ( ulimit -c 0; timeout 60 "$D/v.bin" ) > "$D/v.out" 2>&1 || true
    grep -a '^  FAIL: ' "$D/v.out" || true
    got=$(grep -a ' passed, ' "$D/v.out" || true)
fi
n=$(grep -c 'assert_eq(' "$TV")
check "int_value_routes_int_overload.tcyr: every assertion" "$n passed, 0 failed ($n total)" "$got"
printf '%s' 'include "lib/syscalls.cyr"
include "lib/string.cyr"
struct S { n: i64; }
const N = 5;
fn m(x: i64): i64 {
    for i in 0..2 { println(i); }
    var s = S { 11 };
    println(N); println(s.n); println(x + 1); println(-x);
    println(42); println(0);
    return 0;
}
syscall(60, m(41));
' > "$D/f.cyr"
( cd "$ROOT" && "$CC" < "$D/f.cyr" > "$D/f.bin" 2> /dev/null ) || true
chmod +x "$D/f.bin"
printf '%s' 'include "lib/syscalls.cyr"
include "lib/string.cyr"
fn show<T>(x: T): i64 { println(x); return 0; }
show<i32>(7);
show<i64>("text");
syscall(60, 0);
' > "$D/t.cyr"
( cd "$ROOT" && "$CC" < "$D/t.cyr" > "$D/t.bin" 2> /dev/null ) || true
chmod +x "$D/t.bin"
check "println(x) in a generic, x: T at an i32 (6.8.9) and at an i64" "7 text " "$( (ulimit -c 0; "$D/t.bin") 2> /dev/null | tr '\n' ' ' || true)"
for x in "f64>(1.5)" "f32>(1.5)" "f64>(0.0)"; do
    got=$(run 'include "lib/syscalls.cyr"
include "lib/string.cyr"
fn show<T>(x: T): i64 { println(x); return 0; }
show<'"$x"';
syscall(60, 0);
')
    check "println(x) in a generic, show<$x: refused, a float is no text" "NOEMIT 1" "$got $(grep -c "^error:<source>:3:33: cannot pass an ${x%%>*} to cstring parameter 's' of 'println' - a float is no text" "$D/p.err" || true)"
done
check "println of the filed forms, 42 and 0 (6.8.9) among them" "0 1 5 11 42 -41 42 0 " "$( (ulimit -c 0; "$D/f.bin") 2> /dev/null | tr '\n' ' ' || true)"

echo ""
if [ "$fails" = "0" ]; then
    if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: overload-arity-dispatch — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
    echo "PASS: overload-arity-dispatch — arity-aware and consistent across assign / return / nested"
    exit 0
fi
echo "FAIL: overload-arity-dispatch — $fails assertion(s) failed"
exit 1
