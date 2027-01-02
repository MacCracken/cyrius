#!/bin/sh
# inline_directive.sh — v6.5.63. `#inline` must actually inline, must say so when it cannot,
# and must not change results.
#
# WHY THIS GATE EXISTS. `#inline` had no handler anywhere in `src/` until v6.5.63: it lexed as
# a comment and did nothing, silently, while consumers wrote it. svara carries four markers in
# `src/formant.cyr` and its own `src/lod.cyr` records that adding one "moved `tract
# process_sample` by +0.7% -- noise" — a measurement of an optimisation that was not there.
# The failure mode of this feature is therefore NOT a crash; it is a directive that quietly
# reverts to doing nothing. A results-only test cannot see that (results are correct either
# way), so the gate has to assert the CODEGEN and the DIAGNOSTIC.
#
# ⭐ Axis 2 is what keeps the feature honest: a `#inline` that cannot be honoured must WARN.
# Without it, re-introducing "silently does nothing" is invisible again — the exact defect
# this directive was added to end, wearing a token.
#
# Correctness on every target lives in tests/tcyr/crossos/inline_directive.tcyr; the `callq`
# counts here are host-specific, which is why they are in a shell gate and not a .tcyr.
#
# Mutants (programs/dev/mutate.cyr), one per claim: the directive dropped from the admission test, its refusals
# unsaid, a `?` body replayed, a warning on a fn that was inlined, a replay whose result is lost.
# mutant: ignored src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "_INLINE_OK == 1 || _fn_inline_req == 1 ||" => "_INLINE_OK == 1 ||" -> "axis1: #inline removed no call sites"
# mutant: unsaid src/frontend/parse/fn/inline.cyr _inl_decide "if (why != 0) { return _inl_warn(S, why, anoff); }" => "if (why != 0) { return 0; }" -> "axis2: a #inline whose body holds inline asm was replayed (no warning)"
# mutant: question_replayed src/frontend/parse/fn/inline.cyr _inl_ask_why "if (t == 124) { return 9; }" => "" -> "axis2: a #inline with a postfix ?"
# mutant: loop_replayed src/frontend/parse/fn/inline.cyr _inl_ask_why "if (t == 16 || t == 55 || t == 172) { return 4; }" => "" -> "axis2: a #inline with a while"
# mutant: warns_always src/frontend/parse/fn/inline.cyr _inl_decide "if (why != 0) {" => "_inl_warn(S, 1, 0);\n    if (why != 0) {" -> "axis2: an HONOURABLE #inline warned"
# (result_lost: since 6.8.0 the struct-result row of axis 2 meets the lost value first, its pair's rax zeroed.)
# mutant: result_lost src/frontend/parse/fn/inline.cyr _inl_body "_ret_box_f64(S, cfrs);" => "if (_is_simd_any(S, cfrs) == 0) { EMOVI(S, 0); }" -> "axis2: a #inline with a struct result exits"
# mutant: asm_replayed src/frontend/parse/fn/inline.cyr _inl_ask_why "if (t == 48) { return 10; }" => "" -> "axis2: a #inline whose body holds inline asm was replayed"
# mutant: literal_unchecked src/frontend/parse/fn/inline.cyr _inl_arg_ra "_check_int_lit_cstring_arg(S, fi, k, noff);" => "" -> "axis6: a literal, #inline"
# mutant: str_unchecked src/frontend/parse/fn/inline.cyr _inl_arg_ra "_check_str_cstring_arg(S, fi, k, noff);" => "" -> "axis6: a Str, #inline"
# mutant: struct_param_refused src/frontend/parse/fn/inline.cyr _inl_ask_why "    if (GTI(S) - GFBS(S, fi) > 64) { return 2; }" => "    if (GTI(S) - GFBS(S, fi) > 64) { return 2; }\n    if (_inl_param_why(S) == 3) { return 3; }" -> "axis2: a #inline with a struct parameter was refused"
# mutant: struct_result_refused src/frontend/parse/fn/inline.cyr _inl_ask_why "    if (GTI(S) - GFBS(S, fi) > 64) { return 2; }" => "    if (GTI(S) - GFBS(S, fi) > 64) { return 2; }\n    if (_ret_agg_class(S, fi) != 0) { return 15; }" -> "axis2: a #inline with a struct result was refused"
# mutant: copy_uncaptured src/frontend/parse/fn/inline.cyr _inl_cap_copied "    if (_local_is_sptr_param(S, li) == 0) { return 0; }" => "    return 0;" -> "axis2: a #inline with a struct parameter was refused"
# mutant: generic_takes_struct src/frontend/parse/fn/inline.cyr _inl_auto "    if (_inl_param_why(S) != 0) { return 0; }" => "    if (_inl_param_why(S) == 6) { return 0; }" -> "axis2: a #inline with no #inline: a small generic given a struct is a call: 0 calls of f$P3 left, expected 1"
# mutant: caller_pure src/frontend/parse/fn/inline.cyr _inl_ctx "_cur_fn_is_pure = 0;" => "" -> "axis5: a #pure caller is not judged by its own calls alone"
# 6.8.0 (B4): an operator and a method returning a struct over 16 bytes replayed; an operator fn that did not ask a call.
# mutant: op_not_replayed src/frontend/parse/fn/inline.cyr _inl_op_ok "    if (_inl_w(rec, 1) != 2) { return 0; }" => "    return 0;" -> "axis2: a #inline with an operator returning a struct over 16 bytes: 1 calls of P3_sub left, expected 0"
# mutant: op_unasked src/frontend/parse/fn/inline.cyr _inl_op_ok "    if ((_inl_w(rec, 0) & 1) == 0) { return 0; }\n" => "" -> "axis2: a #inline with no #inline: an operator fn is a call"
# mutant: meth_late src/frontend/parse/decl/field.cyr _field_load_on "        if (_ret_agg_class(S, mfi) == 2) { m_il = _inl_meth_ok(S, mfi); }" => "" -> "axis2: a #inline with a method returning a struct over 16 bytes: 1 calls of P3_neg left, expected 0"
# mutant: meth_pair_unasked src/frontend/parse/fn/inline.cyr _inl_meth "    if (_ret_agg_class(S, fi) == 2) { return 0; }   # decided before its temp, in the method arm" => "    if (_ret_agg_class(S, fi) != 0) { return 0; }" -> "axis2: a #inline with a method returning 9 to 16 bytes: 1 calls of P2_sw left, expected 0"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: inline_directive: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: inline_directive: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL inline_directive: no compiler at $CC"; exit 1; }

# One fixture, generated twice: MARK becomes `#inline` or nothing. Identical otherwise, so the
# only variable is the directive.
cat > "$T/fix.tmpl" <<'EOF'
include "lib/syscalls.cyr"
var ST = 0;
MARK
fn A_f0(s) { return load64(s + 0); }
MARK
fn A_f1(s) { return load64(s + 8); }
MARK
fn A_f2(s) { return load64(s + 16); }
MARK
fn A_f3(s) { return load64(s + 24); }
MARK
fn A_f4(s) { return load64(s + 32); }
MARK
fn A_f5(s) { return load64(s + 40); }
MARK
fn A_f6(s) { return load64(s + 48); }
MARK
fn A_f7(s) { return load64(s + 56); }
fn main(): i64 {
    var b[64];
    var i = 0;
    while (i < 8) { store64(&b + i * 8, i + 1); i = i + 1; }
    ST = &b;
    var acc = 0;
    var k = 0;
    while (k < 1000000) {
        acc = acc + A_f0(ST) + A_f1(ST) + A_f2(ST) + A_f3(ST) + A_f4(ST) + A_f5(ST) + A_f6(ST) + A_f7(ST);
        k = k + 1;
    }
    syscall(60, acc % 251, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
sed 's/^MARK$/#inline/' "$T/fix.tmpl" > "$T/yes.cyr"
sed 's/^MARK$//'        "$T/fix.tmpl" > "$T/no.cyr"
for n in yes no; do
  "$CC" < "$T/$n.cyr" > "$T/$n" 2>/dev/null || { echo "FAIL inline_directive: $n fixture did not compile"; exit 1; }
  chmod +x "$T/$n"
done

# ── axis 1 — the directive must remove call sites ───────────────────────────────────────────
CY=$(objdump -d "$T/yes" 2>/dev/null | grep -c 'call' || true)
CN=$(objdump -d "$T/no"  2>/dev/null | grep -c 'call' || true)
[ "$CN" -gt 0 ] || { echo "FAIL inline_directive axis1: could not count calls (objdump missing?)"; exit 1; }
if [ "$CY" -ge "$CN" ]; then
  echo "FAIL inline_directive axis1: #inline removed no call sites (with=${CY} without=${CN})."
  echo "  The directive has reverted to doing nothing — the exact defect it was added to end."
  exit 1
fi

# ── axis 2 — an UNHONOURABLE #inline must WARN, and an honourable one must NOT ──────────────
# Anti-vacuous pair: warning on everything, or on nothing, both fail here.
# `|| true`: grep -c prints 0 AND exits 1 on no match, and under `bash -e` the honourable fixture's
# `W_OK=$(mkw ..)` (0 warnings, the expected answer) ended the gate at rc 1 with no message.
mkw() { printf '%s\n' "$2" > "$T/w.cyr"; "$CC" < "$T/w.cyr" > /dev/null 2>"$T/w.err"; grep -c "#inline ignored" "$T/w.err" || true; }
W_OK=$(mkw ok 'include "lib/syscalls.cyr"
#inline
fn f2(a, b) { return a + b; }
fn main(): i64 { syscall(60, f2(20,22), 0,0,0,0); return 0; }
var e = main();')
[ "$W_OK" -eq 0 ]    || { echo "FAIL inline_directive axis2: an HONOURABLE #inline warned — the warning is firing indiscriminately"; exit 1; }
# 6.7.23: inline asm reads its own fn's frame (`[rbp - 8]`, the first parameter); replayed it read the caller's, and the
# fn returned 0 for 5, silently. x86 bytes, so it is a gate row. `#inline` and the same shape as a small generic, which
# is replayed unasked.
mkw asm 'include "lib/syscalls.cyr"
#inline
fn rd(x) { asm { 0x48; 0x8B; 0x45; 0xF8; } }
fn gd<T>(x: T) { asm { 0x48; 0x8B; 0x45; 0xF8; } }
fn main(): i64 { var z = 9; var r = rd(5) * 10 + gd(6); syscall(60, r + 0 * z, 0,0,0,0); return 0; }
var e = main();' > /dev/null
"$CC" < "$T/w.cyr" > "$T/w" 2>/dev/null; chmod +x "$T/w"; R_ASM=0; "$T/w" || R_ASM=$?
grep -q "#inline ignored: body has inline asm" "$T/w.err" || { echo "FAIL inline_directive axis2: a #inline whose body holds inline asm was replayed (no warning)"; exit 1; }
[ "$R_ASM" -eq 56 ]  || { echo "FAIL inline_directive axis2: fns with an inline asm body gave $R_ASM, expected 56 — the asm read the caller's frame"; exit 1; }
# What `#inline` still refuses, each by its reason (6.7.23: the six below were one, "control flow or a var declaration"):
# the fn is called, so the program exits as it does without the directive. A postfix `?` is an early return that would
# leave what the expression had pushed (6.7.20: crossos/question_operand_precedence.tcyr I); a result over 8 bytes, an
# array with static storage and a large frame cannot be copied into the caller. A loop, 7 parameters and a 65-token body
# are past what it takes.
refuses() { # <label> <reason> <expected exit> <program>
  printf '%s\n' "$4" > "$T/w.cyr"
  "$CC" < "$T/w.cyr" > "$T/w" 2> "$T/w.err" || { echo "FAIL inline_directive axis2: a #inline with $1 did not compile: $(grep -m1 error "$T/w.err")"; exit 1; }
  [ "$(grep -c "#inline ignored" "$T/w.err" || true)" -eq 1 ] && grep -q "#inline ignored: $2\$" "$T/w.err" || { echo "FAIL inline_directive axis2: a #inline with $1: expected one warning, '#inline ignored: $2': $(grep "#inline" "$T/w.err" | head -2)"; exit 1; }
  chmod +x "$T/w"; r=0; "$T/w" || r=$?
  [ "$r" -eq "$3" ] || { echo "FAIL inline_directive axis2: a #inline with $1 exits $r, expected $3"; exit 1; }
}
refuses "7 parameters" "fn takes more than 6 parameters" 28 '#inline
fn f(a, b, c, d, e, g, h) { return a + b + c + d + e + g + h; }
syscall(60, f(1, 2, 3, 4, 5, 6, 7));'
refuses "65 tokens" "body exceeds 64 tokens" 32 '#inline
fn f(a) { return a + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + (1); }
syscall(60, f(1));'
refuses "a while" "body has a loop" 9 '#inline
fn f(a) { while (a < 9) { a = a + 1; } return a; }
syscall(60, f(1));'
refuses "a for" "body has a loop" 10 '#inline
fn f(a) { for (var i = 0; i < 9; i += 1) { a += 1; } return a; }
syscall(60, f(1));'
refuses "a postfix ?" 'body has a postfix `?`' 1 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
enum Bv { BOk(v); BErr(e); }
fn bx(x) { if (x == 0) { return BErr(7); } return BOk(x); }
#inline
fn fq(x) { return BOk(3 + bx(x)?); }
fn main(): i64 { alloc_init(); return load64(fq(0)); }
var e = main();
syscall(60, e);'
# 6.8.0 — a struct parameter and a struct result over 8 bytes are TAKEN, where both were refused ("struct/aggregate
# parameter", "fn returns a struct over 8 bytes"): no warning, no call of `f` left, the value its call gives. A small
# generic, replayed unasked, still takes no struct parameter: its struct instance stays a call while its i64 one is
# replayed (the code a program that asks for nothing gets is unchanged). Values on every target:
# tests/tcyr/crossos/inline_struct_values.tcyr; the cost: tests/gates/codegen/struct_value_loop_cost.sh.
takes() { # <label> <expected exit> <fn> <calls of it left> <program>
  printf '%s\n' "$5" > "$T/w.cyr"
  CYRIUS_SYMS="$T/w.sym" "$CC" < "$T/w.cyr" > "$T/w" 2> "$T/w.err" || { echo "FAIL inline_directive axis2: a #inline with $1 did not compile: $(grep -m1 error "$T/w.err")"; exit 1; }
  if grep -q "#inline ignored" "$T/w.err"; then echo "FAIL inline_directive axis2: a #inline with $1 was refused: $(grep -m1 '#inline' "$T/w.err")"; exit 1; fi
  fa=$(awk -v f="$3" '$2 == f { sub(/^0+/, "", $1); print $1 }' "$T/w.sym")
  [ -n "$fa" ] || { echo "FAIL inline_directive axis2: a #inline with $1: no symbol $3"; exit 1; }
  nc=$(objdump -d "$T/w" 2> /dev/null | grep -cE "call +0x$fa\$" || true)
  [ "$nc" -eq "$4" ] || { echo "FAIL inline_directive axis2: a #inline with $1: $nc calls of $3 left, expected $4"; exit 1; }
  chmod +x "$T/w"; r=0; "$T/w" || r=$?
  [ "$r" -eq "$2" ] || { echo "FAIL inline_directive axis2: a #inline with $1 exits $r, expected $2"; exit 1; }
}
takes "a struct result" 7 f 0 'struct P2 { a: i64; b: i64; }
#inline
fn f(a): P2 { var r: P2 = P2 { a, 4 }; return r; }
fn main(): i64 { var p: P2 = f(3); return p.a + p.b; }
var e = main();
syscall(60, e);'
takes "a struct parameter" 7 f 0 'struct P2 { a: i64; b: i64; }
#inline
fn f(p: P2): i64 { return p.a + p.b; }
fn main(): i64 { var p: P2 = P2 { 3, 4 }; return f(p); }
var e = main();
syscall(60, e);'
takes "a struct parameter and result over 16 bytes" 42 f 0 'struct P3 { a: i64; b: i64; c: i64; }
#inline
fn f(p: P3, k): P3 { var r: P3 = p; r.c = r.a * k + r.b; return r; }
fn main(): i64 { var p: P3 = P3 { 4, 2, 0 }; var q: P3 = f(p, 10); return q.c; }
var e = main();
syscall(60, e);'
# 6.8.0 (B4): an operator whose fn asked is replayed where it is written, and a method returning a struct over 8 bytes;
# an operator fn that did not ask stays a call (a2), even a small generic one, whose free call is replayed unasked.
takes "an operator returning a struct over 16 bytes" 33 P3_sub 0 'struct P3 { a: i64; b: i64; c: i64; }
#inline
fn P3_sub(x: P3, y: P3): P3 { var r: P3; r.a = x.a - y.a; r.b = x.b - y.b; r.c = x.c - y.c; return r; }
fn main(): i64 { var p: P3 = P3 { 40, 20, 9 }; var q: P3 = P3 { 1, 2, 3 }; var d: P3 = p - q; return d.a - d.c; }
var e = main();
syscall(60, e);'
takes "an operator returning a word" 31 P2_mul 0 'struct P2 { a: i64; b: i64; }
#inline
fn P2_mul(x: P2, y: P2): i64 { return x.a * y.a + x.b * y.b; }
fn main(): i64 { var p: P2 = P2 { 3, 4 }; var q: P2 = P2 { 5, 4 }; return p * q; }
var e = main();
syscall(60, e);'
takes "a method returning a struct over 16 bytes" 12 P3_neg 0 'struct P3 { a: i64; b: i64; c: i64; }
impl P3 {
    #inline
    fn neg(self: P3): P3 { var r: P3; r.a = 0 - self.a; r.b = 0 - self.b; r.c = 0 - self.c; return r; }
}
fn main(): i64 { var p: P3 = P3 { 4, 2, 9 }; var n: P3 = p.neg(); return n.a + n.b + n.c + 27; }
var e = main();
syscall(60, e);'
takes "a method returning 9 to 16 bytes" 11 P2_sw 0 'struct P2 { a: i64; b: i64; }
impl P2 {
    #inline
    fn sw(self: P2): P2 { var r: P2; r.a = self.b; r.b = self.a; return r; }
}
fn main(): i64 { var p: P2 = P2 { 1, 9 }; var n: P2 = p.sw(); return n.a + n.b + 1; }
var e = main();
syscall(60, e);'
# The operator fn that did not ask, a small generic. Its left operand is a struct of 8 bytes, which is its word: a struct
# over 8 bytes goes to a parameter with a type alone (6.8.9), and a small generic with a struct or a `*T` parameter is never
# replayed unasked, whatever calls it, so a row with one holds nothing of this.
takes "no #inline: an operator fn is a call" 33 P1_sub 1 'struct P1 { a: i64; }
fn P1_sub<T>(x, y: T): i64 { return x - y; }
fn main(): i64 { var p: P1 = P1 { 38 }; return p - 5; }
var e = main();
syscall(60, e);'
takes "no #inline: a small generic given a struct is a call" 9 'f$P3' 1 'struct P3 { a: i64; b: i64; c: i64; }
fn f<T>(x: T, k): i64 { return k + 1; }
fn main(): i64 { var p: P3 = P3 { 4, 2, 0 }; return f(p, 3) + f(1, 4); }
var e = main();
syscall(60, e);'
refuses "a static array" "an array of the body has static storage" 2 '#inline
fn f(p) { var b[200000]; store64(&b + p, load64(&b + p) + 1); return load64(&b + p); }
fn main(): i64 { var x = f(8); return f(8); }
var e = main();
syscall(60, e);'
refuses "a large frame" "locals take more than 512 bytes" 5 '#inline
fn f(p) { var b[1024]; store64(&b + 8, p); return load64(&b + 8); }
fn main(): i64 { return f(5); }
var e = main();
syscall(60, e);'
refuses "a variadic list" "fn is variadic" 4 '#inline
fn f(a, ...) { return a; }
fn main(): i64 { return f(4, 5, 6); }
var e = main();
syscall(60, e);'

# ── axis 5 — a replayed body is judged as its own fn's (6.7.23) ─────────────────────────────
# A `#pure` fn calling an `#inline` fn that calls an `#io` one was warned at the callee's line, about a call it does not
# make; the fn in between is not `#pure` and out of line says nothing. The call it does make to an `#io` fn still is.
# Values on every target: tests/tcyr/crossos/inline_body_context.tcyr.
cat > "$T/pure.cyr" <<'EOF'
include "lib/syscalls.cyr"
#io
fn io2(x) { return x + 1; }
#inline
fn mid(x) { return io2(x); }
#pure
fn p1(x): i64 { var r = mid(x); return r; }
#pure
fn p2(x): i64 { var r = io2(x); return r; }
fn main(): i64 { syscall(60, p1(4) + p2(4), 0, 0, 0, 0); return 0; }
var e = main();
EOF
"$CC" < "$T/pure.cyr" > "$T/pure" 2> "$T/pure.err" || { echo "FAIL inline_directive axis5: the #pure probe did not compile"; exit 1; }
[ "$(grep -c "#pure fn calls" "$T/pure.err" || true)" -eq 1 ] && grep -q ":9:29: #pure fn calls #io fn 'io2'" "$T/pure.err" || {
  echo "FAIL inline_directive axis5: a #pure caller is not judged by its own calls alone:"; grep "warning" "$T/pure.err"; exit 1; }

# ── axis 6 — a replayed call's arguments meet the call's own checks (6.7.23) ────────────────
# An integer literal into a `: cstring` parameter is refused and a Str into one warned, where the call was written out;
# with `#inline` on the callee, or a small generic, neither was said and the number was read as an address.
argchk() { # <label> <callee's definition> <argument> <expected line>
  printf 'include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/str.cyr"\n%s\nfn main(): i64 { alloc_init(); var q: Str = str_from("a"); return fc(%s); }\nvar e = main();\nsyscall(60, e);\n' "$2" "$3" > "$T/c.cyr"
  "$CC" < "$T/c.cyr" > /dev/null 2> "$T/c.err" || true
  [ "$(grep -cF "$4" "$T/c.err" || true)" -eq 1 ] || { echo "FAIL inline_directive axis6: $1: expected once: $4"; grep -E "error|warning" "$T/c.err"; exit 1; }
}
INL=$(printf '#inline\nfn fc(s: cstring): i64 { return load8(s); }')
CPY=$(printf '#inline\nfn fc(s: cstring): i64 { return load8(s) + load8(s); }')
GEN='fn fc<T>(s: cstring, x: T): i64 { return load8(s); }'
argchk "a literal, #inline" "$INL" 65 "passing integer literal 65 to 'fc' which expects a cstring"
argchk "a literal, copied" "$CPY" 65 "passing integer literal 65 to 'fc' which expects a cstring"
argchk "a literal, a small generic" "$GEN" "65, 1" "passing integer literal 65 to 'fc' which expects a cstring"
argchk "a Str, #inline" "$INL" q "passing Str-typed 'q' to 'fc' which expects a cstring"
argchk "a Str, a small generic" "$GEN" "q, 1" "passing Str-typed 'q' to 'fc' which expects a cstring"

# ── axis 7 — the small numeric helpers are honoured, wherever the call stands (6.7.23) ──────
# The issue's shapes (issues/archived/2026-11-11-inline-refuses-small-numeric-helpers.md): no warning, no call left in the fn that
# uses one — as a value, with an operand pending, as a statement, in tail position, as a method — and the plain twin's
# exit code. Values on every target: tests/tcyr/crossos/inline_numeric_helpers.tcyr.
cat > "$T/h.cyr" <<'EOF'
struct V3 { x: f64; y: f64; z: f64; }
struct Col { data: *i64; n: i64; }
#inline
fn hmax(x: f64, y: f64): f64 { if (x != x) { return y; } if (y != y) { return x; } if (x > y) { return x; } return y; }
#inline
fn upwind(f: *f64, i, vel: f64, stride, inv: f64): f64 { if (vel > 0.0) { return (f[i] - f[i - stride]) * inv; } return (f[i + stride] - f[i]) * inv; }
#inline
fn horner(c: f64, s: f64, acc: f64): f64 { return c + s * acc; }
#inline
fn clamp(x, lo, hi) { var r = x; if (r < lo) { r = lo; } elif (r > hi) { r = hi; } return r; }
#inline
fn v3_add(out: *V3, a: *V3, b: *V3) { out.x = a.x + b.x; out.y = a.y + b.y; out.z = a.z + b.z; }
#inline
fn larger<T>(a: T, b: T, c: T): T { var m = a; if (b > m) { m = b; } if (c > m) { m = c; } return m; }
impl Col {
    #inline
    fn at(self: *Col, i): i64 { return self.data[i]; }
}
fn probe(g: *f64, c: *Col, a: *V3, k): i64 {
    var m: f64 = hmax(g[0], g[1]);
    var u: f64 = 2.0 + upwind(g, 1, m, 1, 0.5) * horner(m, 2.0, horner(1.0, m, 3.0));
    v3_add(a, a, a);
    var t = 3 + clamp(k, 1, 5) * clamp(0 - k, 1, 5) + c.at(2) * c.at(clamp(k, 0, 1));
    var z: f64 = larger(u, m, 4.0);
    if (clamp(k, 0, 1) == 1) { t = t + larger(k, 7, 9); }
    return clamp(t + f64_to(z) + f64_to(a.y), 0, 250);
}
var G: f64[4] = { 1.0, 3.0, 5.0, 7.0 };
var W: i64[4] = { 2, 4, 6, 8 };
fn main(): i64 {
    var a: V3 = V3 { 1.0, 2.0, 3.0 };
    var c: Col = Col { &W, 4 };
    return probe(&G, &c, &a, 9);
}
var e = main();
syscall(60, e);
EOF
sed 's/^\( *\)#inline$/\1/' "$T/h.cyr" > "$T/hn.cyr"
for n in h hn; do
  CYRIUS_SYMS="$T/$n.sym" "$CC" < "$T/$n.cyr" > "$T/$n" 2> "$T/$n.err" || { echo "FAIL inline_directive axis7: $n did not compile: $(grep -m1 error "$T/$n.err")"; exit 1; }
  chmod +x "$T/$n"
done
if grep -q "#inline ignored" "$T/h.err"; then echo "FAIL inline_directive axis7: a helper was refused: $(grep -m1 '#inline' "$T/h.err")"; exit 1; fi
probe_calls() { # <binary> <symbols>: the calls and jumps out of `probe`
  lo=$(awk '$2 == "probe" { print $1 }' "$2"); hi=$(awk '$2 == "main" { print $1 }' "$2")
  objdump -D -b binary -mi386:x86-64 --adjust-vma=0x400000 --start-address=0x"$lo" --stop-address=0x"$hi" "$1" | grep -cE '\bcall\b' || true
}
CH=$(probe_calls "$T/h" "$T/h.sym"); CHN=$(probe_calls "$T/hn" "$T/hn.sym")
[ "$CHN" -ge 12 ] || { echo "FAIL inline_directive axis7: the plain twin makes $CHN calls, expected 12 or more — the count reads nothing"; exit 1; }
[ "$CH" -eq 0 ] || { echo "FAIL inline_directive axis7: $CH calls left in a fn whose every helper is #inline (the plain twin makes $CHN)"; exit 1; }
RH=0; "$T/h" || RH=$?
RHN=0; "$T/hn" || RHN=$?
[ "$RH" -eq "$RHN" ] && [ "$RH" -gt 0 ] || { echo "FAIL inline_directive axis7: the helpers inlined give $RH, called $RHN"; exit 1; }

# ── axis 4 — CONTROL: results must be identical with and without, and right ─────────────────
# 1,000,000 x (1 + .. + 8) = 36,000,000, mod 251 = 74. Until 6.7.22 the fixture exited `acc & 0xFF`, which is 0 for
# that sum: an inlined load reading zero, or an empty fixture, gave the same 0. It ran after the
# timing axis, which read a wrong load's slow run as "bought nothing". CHANGELOG [6.7.22]
RY=0; "$T/yes" || RY=$?
RN=0; "$T/no"  || RN=$?
[ "$RN" -eq $((36000000 % 251)) ] || { echo "FAIL inline_directive axis4: the fixture WITHOUT the directive exits ${RN}, expected $((36000000 % 251))"; exit 1; }
[ "$RY" -eq "$RN" ] || { echo "FAIL inline_directive axis4: #inline CHANGED THE RESULT (with=${RY} without=${RN})"; exit 1; }

# ── axis 3 — it must be worth something. Ratio, measured back-to-back. ──────────────────────
best() { b=999999; r=0; while [ $r -lt 5 ]; do s=$(date +%s%N); "$1"; e=$(date +%s%N); m=$(( (e - s) / 1000000 )); [ $m -lt $b ] && b=$m; r=$((r + 1)); done; echo $b; }
TY=$(best "$T/yes"); TN=$(best "$T/no")
if [ "$TN" -ge 4 ]; then
  P=$(( TY * 100 / TN ))
  # Measured at v6.5.63: 20.84 ms -> 6.04 ms = 29 %. Bound 70 % leaves wide headroom while
  # still failing if the directive degrades to a no-op (which would read ~100 %).
  if [ "$P" -ge 70 ]; then
    echo "FAIL inline_directive axis3: #inline bought nothing — ${TY}ms vs ${TN}ms (${P}%, bound 70%)."
    exit 1
  fi
else
  P="skipped(too-fast)"
fi

echo "PASS inline_directive: calls ${CN}->${CY}, the numeric helpers ${CHN}->${CH} · warns on unhonourable, silent on honourable · ${TY}ms vs ${TN}ms (${P}%) · results identical (${RY})"
exit 0
