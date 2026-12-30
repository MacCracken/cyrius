#!/bin/sh
# tests/gates/frontend/if_expr_checked.sh — 6.7.4 (B3)
#
# THE IF-EXPRESSION. The user's decisions (2026-10-08): `if (c) { a } elif (d) { b } else { e }` where
# an expression is parsed; ONE expression per branch, `else` required, only the taken branch runs;
# every branch the same kind — integer (pointers and bools included), f64, f32, or one struct type of
# 8 bytes or less (the result keeps it); a struct value over 8 bytes refused; anywhere an expression
# goes, const contexts included. The runtime half is tests/tcyr/crossos/if_expr_values.tcyr.
#
#   R  refused once, by name, at the right token
#   A  ANTI-VACUOUS: built and run — values, only the taken branch, the join's flag / fold resets
#   C  const contexts: the compile-time evaluator runs the taken arm, walks the rest
#   S  the token / byte scanners that walk an expression unparsed: pass 1's #assert extent, the
#      #derive enum-member value, a `return` statement's end — and globals: array-list elements
#      (the evaluator), a kernel build's static bake (the folder's if-arm)
#   V  the shapes the feature's one review round found (a const fn's string mix, u128, an unknown
#      arm's bool-ness, cascades) and (V8-V13, 6.7.6 FE) a u128 `+` / `-` result as a branch
#
# Mutations (scratch trees, each RED here — run 2026-10-08): the join's `_flags_reflect_rax = 0`
# removed -> A4; every `_cfo` clear at the join removed (the helper's and both PARSE_INTRIN callers')
# -> A5; the final `_BX_MARK` dropped -> A8; the `_FBR_MARK` at the join dropped -> A6; the merge
# accepting every kind -> R8-R11 R17 R18 BUILD; the struct classifier answering "a word" -> R12-R18;
# `else` optional -> R1 R2; the `;` check dropped -> R3; the evaluator running every arm -> C1 C2
# (`1 / 0` faults, a false cycle); `_cst_kind_peek` answering 0 for an unevaluated const -> R24 C3;
# the deferred re-check removed -> R24 BUILDS; pass 1's line-break #assert walk restored -> S1 S2;
# the #derive member-value walk stopping after one operand -> S3; `_body_ends_in_return` ending a
# `return` at an if-expression's `}` -> S9 BUILDS; _gai_skip counting parentheses only -> S5 S6 S7;
# a bool[N] element's kind unchecked -> S7 BUILDS (and bool_checked W53); no folder if-arm -> S8
# (a kernel build names a constant-condition global as late). (The three peephole-tracker resets and the
# SESVAR / `_esv_name` reset are defensive: no row kills them.) FE, 2026-10-08: `_ie_kind` without its
# `_W128_IS` refusal -> V8-V12 BUILD (V13 green).
# 6.7.13 (D rows; issues/archived/2026-10-14-dereference-as-if-expression-branch.md, the user's D1 (a)): a whole dereference
# of a `*S` branch is a struct value — refused over 8 B (D1-D6, D8 the filed shape once per branch), mixed struct
# types refused (D7), an operator on one an integer (D11), and the runtime
# half tests/tcyr/crossos/if_expr_struct_deref.tcyr on every leg (D10). Mutations (2026-10-15, CYCC=the mutant;
# the a64 / cx legs build from the tree's src and stay fixed): `_ie_struct_sid` without its dereference arm -> RED
# D1-D8 BUILD, D10 does not build x5 (`{ *p } else { s }` refused); `_gz_bty` without kind 7 -> RED D10 x5 (the
# declaration zone misreads `var G: S3 = if (K) { *GP } else { GQ };`); `_ie_deref_sid` without the
# whole-dereference test (`_gz_split`) -> RED D11.
# 6.7.14 (D9, D12-D23; issues/archived/2026-10-15-vector-dereference-as-if-expression-branch-is-lane-zero.md): a whole
# dereference of a `*V` branch is a vector value, refused as a vector name is (D9 the filed repro, on the aarch64 /
# cx / PE compilers too); a `*i64` dereference and the pointer words stay integers (D22, D23). Mutation (2026-10-17,
# CYCC=the lane's compiler before the fix): RED 12 — D9 D12-D21 BUILD (D12 refused once, at its name branch) and D9 pe
# (the D9 a64 / cx legs build from the tree's src and stay fixed). `_dvd_whole`'s code-pointer test is defensive (a
# note matches only its own branch's span): no row kills it.
# 6.8.6 (F rows): a branch `fncallN(&f, ..)` is what f returns, as `callptr(&f, ..)` is (6.7.14's D26): it was an integer, so
# F1, beside a struct, was refused and F2, two of them into a struct, SIGSEGV'd; F3 an f64. F5: a mix with a struct is refused. F6: an
# if value of such calls is one. Its values on every target: K9 - K13 of crossos/if_expr_values.tcyr.
# 6.8.7 (the user's D3): and nothing else. F4 held the word such a branch was beside an integer and beside another kind of such a
# call; it is refused there, on either side, as `mk(6)` is, and so is an if value of such calls (F6). A call through a variable stays
# a word (F7). The filed programs on every target: refused_in_every_spelling.sh.
#
# mutant: call_through_unread src/frontend/parse/ctrl.cyr _ie_struct_sid "    if (rs != 0) {\n" => "    if (rs == 1 << 40) {\n" -> "F1"
# mutant: float_through_unread src/frontend/parse/ctrl.cyr _ie_call_fk "    if (rk != 0) { return rk; }\n" => "" -> "F3"
# mutant: any_callee_is_known src/frontend/parse/ctrl.cyr _ie_icall_rs "    if (_call_close(S, o) + 1 != b) { return 0; }\n" => "" -> "F7"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: if_expr_checked: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: if_expr_checked: mktemp -d failed"; exit 1; }
# D10's PE leg: a PRIVATE wine prefix and HOME under $T (never ~/.wine or the user's ~/.cache), torn down with its
# server dir on exit by gate.inc's `_wine_down`.
WP="$T/wine"
WHM="$T/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
cd "$ROOT"
fails=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }
build() { rc=0; timeout 60 "$CC" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$?; }
refused() {   # <name> <message fragment> <what> <source>
    printf '%b' "$4" > "$T/$1.cyr"
    build "$1"
    n=$(grep -c '^error' "$T/$1.err")
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif [ "$rc" -eq 124 ]; then bad "$3: the compiler did not finish (timeout)"
    elif ! grep -qF "$2" "$T/$1.err"; then bad "$3: refused, but not as expected: $(grep '^error' "$T/$1.err" | head -1)"
    elif [ "$n" -ne 1 ]; then bad "$3: $n error lines (want 1): $(grep '^error' "$T/$1.err" | head -2 | tr '\n' '|')"
    else ok "$3: refused once"; fi
}
exits() {   # <name> <want> <what> <source>
    printf '%b' "$4" > "$T/$1.cyr"
    build "$1"
    if [ "$rc" -ne 0 ]; then bad "$3: rc $rc: $(grep '^error' "$T/$1.err" | head -1)"; return; fi
    chmod +x "$T/$1.bin"; got=0; timeout 10 "$T/$1.bin" || got=$?
    if [ "$got" -eq "$2" ]; then ok "$3: exit $got"; else bad "$3: exit $got, want $2"; fi
}
E='\nsyscall(60, f(1));\n'
MIX="if expression branches differ in type"
BIG="an if expression branch cannot be a struct value over 8 bytes"

refused r01 "an if expression needs an else" "R1: no else"            "fn f(c): i64 { var x = if (c) { 1 }; return x; }$E"
refused r02 "an if expression needs an else" "R2: elif, no else"      "fn f(c): i64 { var x = if (c) { 1 } elif (c > 1) { 2 }; return x; }$E"
refused r03 "holds one expression, without ';'" "R3: a ';' in a branch" "fn f(c): i64 { var x = if (c) { 1; } else { 2 }; return x; }$E"
refused r04 "takes one expression, not a statement" "R4: a var in a branch" "fn f(c): i64 { var x = if (c) { var t = 1 } else { 2 }; return x; }$E"
refused r05 "takes one expression, not a statement" "R5: a return in a branch" "fn f(c): i64 { var x = if (c) { return 1 } else { 2 }; return x; }$E"
refused r06 "an if expression branch needs a value" "R6: an empty branch" "fn f(c): i64 { var x = if (c) { } else { 2 }; return x; }$E"
refused r07 "holds a value, not an assignment" "R7: an assignment in a branch" "fn f(c): i64 { var y = 0; var x = if (c) { y = 1 } else { 2 }; return x; }$E"
refused r08 "$MIX: an integer here, an f64 before it" "R8: f64 then an integer" "fn f(c): i64 { var x = if (c) { 1.5 } else { 2 }; return 0; }$E"
refused r09 "$MIX: an f64 here, an integer before it" "R9: an integer then f64_sqrt(..)" "fn f(c): i64 { var x = if (c) { 2 } else { f64_sqrt(4.0) }; return 0; }$E"
refused r10 "$MIX: an f32 here, an f64 before it" "R10: f64 then f32_from(..)" "fn f(c): i64 { var x = if (c) { 1.5 } else { f32_from(2.0) }; return 0; }$E"
refused r11 "declare it \`: f64\`" "R11: an untyped float variable is an integer (the note)" "fn f(c): i64 { var u = 1.5; var x = if (c) { u } else { 2.5 }; return 0; }$E"
refused r12 "$BIG: struct 'Big'" "R12: a 24-byte struct local" 'struct Big { a; b; c; }\nfn f(c): i64 { var p: Big; var x = if (c) { p } else { 0 }; return 0; }\nsyscall(60, f(1));\n'
refused r13 "$BIG: struct 'Big'" "R13: a 24-byte struct call" 'struct Big { a; b; c; }\nfn mk(): Big { var p: Big; p.a = 1; p.b = 2; p.c = 3; return p; }\nfn f(c): i64 { var x = if (c) { 0 } else { mk() }; return 0; }\nsyscall(60, f(1));\n'
refused r14 "$BIG: struct 'Big'" "R14: a parenthesised 24-byte struct (p)" 'struct Big { a; b; c; }\nfn f(c): i64 { var p: Big; var x = if (c) { (p) } else { 0 }; return 0; }\nsyscall(60, f(1));\n'
refused r15 "$BIG: struct 'P16'" "R15: a 16-byte struct field" 'struct P16 { a; b; }\nstruct H { k; p: P16; }\nfn f(c): i64 { var h: H; var x = if (c) { h.p } else { 0 }; return 0; }\nsyscall(60, f(1));\n'
refused r16 "cannot be a vector, u128 or slice value" "R16: an f64v2 local" "fn f(c): i64 { var v: f64v2; var x = if (c) { v } else { 0 }; return 0; }$E"
refused r17 "$MIX: struct 'T1' here, struct 'S1' before it" "R17: two small struct types" 'struct S1 { v; }\nstruct T1 { w; }\nfn f(c): i64 { var a: S1; a.v = 1; var t: T1; t.w = 2; var z = if (c) { a } else { t }; return 0; }\nsyscall(60, f(1));\n'
refused r18 "$MIX: an integer here, struct 'S1' before it" "R18: a small struct and an integer" 'struct S1 { v; }\nfn f(c): i64 { var a: S1; a.v = 1; var z = if (c) { a } else { 0 }; return 0; }\nsyscall(60, f(1));\n'
refused r19 "cannot initialize bool 'b'" "R19: an integer branch into a bool (B2)" "fn f(c): i64 { var b: bool = if (c) { 1 } else { false }; return b; }$E"
refused r20 "a \`: stack\` enum returns two values" "R20: a value-form pair" 'enum R : stack { Ok(v); Err(e); }\nfn f(c): i64 { var x = if (c) { Ok(1) } else { 0 }; return 0; }\nsyscall(60, f(1));\n'
refused r21 "an if expression needs an else" "R21: a const with no else" 'const X = if (1) { 1 };\nsyscall(60, 0);\n'
refused r22 "$MIX: an integer here, an f64 before it" "R22: a const mixing f64 and an integer" 'const X = if (1) { 1.5 } else { 2 };\nsyscall(60, 0);\n'
refused r23 "$MIX: an integer here, a string before it" "R23: a const mixing a string and an integer" 'const S = if (1) { "a" } else { 0 };\nsyscall(60, 0);\n'
refused r24 "$MIX: an f64 here, an integer before it" "R24: an untaken arm's forward f64 const (re-checked when every const is known)" 'const A = if (true) { 1 } else { B };\nconst B = 2.5;\nsyscall(60, A);\n'
refused r25 "$MIX: an integer here, an f64 before it" "R25: a const fn body's mix is reported once (by the parser)" 'const fn g(x) { return if (x) { 1.5 } else { 2 }; }\nsyscall(60, 0);\n'
refused r26 "holds one expression, without ';'" "R26: a ';' in a const's branch" 'const X = if (1) { 1; } else { 2 };\nsyscall(60, 0);\n'
# 6.8.4 (the user's D7): a const context's branch with an assignment, or a `;` first, in the words of any other branch. A
# branch in a generic nothing calls: stub_body_type_checked.sh B. RED before: R27 *expected '}', got '='*, R28 *not a
# compile-time expression*.
refused r27 "holds a value, not an assignment" "R27: an assignment in a const's branch" 'const X = if (1) { 1 = 2 } else { 2 };\nsyscall(60, 0);\n'
refused r28 "holds one expression, without ';'" "R28: a ';' first in a const's branch" 'const X = if (0) { 1 } else { ; 2 };\nsyscall(60, 0);\n'
# Fixed in this feature's one review round (2026-10-08):
refused v01 "$MIX: an integer here, a string before it" "V1: a const fn body's string / integer mix (the parser never reports it)" 'const fn g(x) { return if (x) { "abc" } else { 7 }; }\nconst Q = g(0);\nsyscall(60, Q);\n'
refused v02 "cannot be a vector, u128 or slice value" "V2: a u128 local" "fn f(c): i64 { var u: u128 = 0; var x = if (c) { u } else { 0 }; return x; }$E"
refused v03 "cannot initialize bool 'b'" "V3: an untaken arm naming a later const is not known to be a bool" 'const A = if (true) { true } else { B };\nconst B = 2;\nfn f(): i64 { var b: bool = A; return b; }\nsyscall(60, f());\n'
refused v04 "$MIX: an f64 here, an integer before it" "V4: a const-context mix inside #assert is reported once (no cascade)" '#assert if (true) { 1 } else { 2.5 } == 1, "m";\nsyscall(60, 0);\n'
refused v05 "$MIX: an f64 here, an integer before it" "V5: a nested if-expression of later f64 consts is reported once" 'const A = if (true) { 1 } else { if (true) { B } else { C } };\nconst B = 1.5;\nconst C = 2.5;\nsyscall(60, A);\n'
refused v06 "holds a value, not an assignment" "V6: { y += 1 }" "fn f(c): i64 { var y = 0; var x = if (c) { y += 1 } else { 2 }; return x; }$E"
refused v07 "this one goes on past it" "V7: { 1 2 }" "fn f(c): i64 { var x = if (c) { 1 2 } else { 2 }; return x; }$E"
# 6.7.23: a branch that reported an error of its own has no kind to differ in: that error is the one. Mutation: `_ie_branch`
# classifying it all the same -> V14-V16 RED (two errors).
refused v14 "undefined variable 'zz'" "V14: { zz } beside an f64" "fn f(c): i64 { var x: f64 = if (c) { zz } else { 2.0 }; return 0; }$E"
refused v15 "undefined variable 'zz'" "V15: ... and in the else branch, beside a small struct" 'struct S1 { v; }\nfn f(c): i64 { var a: S1; a.v = 1; var z = if (c) { a } else { zz }; return 0; }\nsyscall(60, f(1));\n'
refused v16 "$MIX: an integer here, an f64 before it" "V16: a nested if-expression's mix, beside an integer" "fn f(c): i64 { var x = if (c) { if (c) { 1.5 } else { 2 } } else { 3 }; return 0; }$E"
# FE (6.7.6, the 6.7.6 review): a u128 `+` / `-` RESULT is a u128 value, refused as the name is (V2) —
# it compiled and lost its high word (u9.cyr: hi = 0 where 9 is right).
U8='fn f(c): i64 {\n    var b: u128 = 0;\n    store64(&b + 8, 9);\n    var n = 3;\n    '
U8E='\n    return load64(&z + 8);\n}\nsyscall(60, f(1));\n'
WRB="cannot be a vector, u128 or slice value"
refused v08 "$WRB" "V8: { b - 0 } initialising a u128 (the filed repro)" "${U8}var z: u128 = if (c) { b - 0 } else { 0 };${U8E}"
refused v09 "$WRB" "V9: y = if (c) { b + 1 } else { 0 } (the filed repro)" "${U8}var z: u128 = 0;\n    z = if (c) { b + 1 } else { 0 };${U8E}"
refused v10 "$WRB" "V10: { (b + 1) }, the stamp carried across its )" "${U8}var z: u128 = if (c) { (b + 1) } else { 0 };${U8E}"
refused v11 "$WRB" "V11: the else branch { n + b }" "${U8}var z: u128 = if (c) { 0 } else { n + b };${U8E}"
refused v12 "$WRB" "V12: a nested if-expression's { b - 1 }" "${U8}var z = if (c) { if (c) { b - 1 } else { 0 } } else { 0 };${U8E}"
exits v13 12 "V13: a u128 comparison, a field read and an address are integer branches (built)" "${U8}var p = if (c) { &b } else { &b };\n    var z: u128 = 0;\n    var e = if (c) { (b != z) + 2 } else { 0 };\n    return load64(p + 8) + e + if (c) { load64(&b) } else { 1 } + if (c) { b == z } else { 1 };\n}\nsyscall(60, f(1));\n"

exits a01 35  "A1: if / else, both ways"          "fn f(c): i64 { return if (c) { 3 } else { 5 }; }\nsyscall(60, f(1) * 10 + f(0));\n"
exits a02 100 "A2: an elif chain"                  "fn g(n): i64 { return if (n == 0) { 10 } elif (n == 1) { 20 } elif (n == 2) { 30 } else { 40 }; }\nsyscall(60, g(0) + g(1) + g(2) + g(7));\n"
exits a03 212 "A3: only the taken branch runs"     'var cnt = 0;\nfn bump(v): i64 { cnt = cnt + 1; return v; }\nfn h(c): i64 { return if (c) { bump(1) } else { bump(2) }; }\nfn main(): i64 { var a = h(1); var b = h(0); return cnt * 100 + a * 10 + b; }\nsyscall(60, main() % 256);\n'
exits a04 33  "A4: an if-expression as a condition (the join resets the flags)" "fn f(c, x, y, z): i64 { if (if (c) { x } else { y + z }) { return 7; } return 3; }\nsyscall(60, f(1, 0, 5, 6) * 10 + f(0, 1, 0, 0));\n"
exits a05 43  "A5: a literal branch then + 3 (no fold across the join)" "fn g(c): i64 { return if (c) { 1 } else { 0 } + 3; }\nsyscall(60, g(1) * 10 + g(0));\n"
exits a06 86  "A6: float-builtin branches keep the float flag (f64_sqrt * 2)" "fn f(c, a, b): i64 { return f64_to(if (c) { f64_sqrt(a) } else { f64_sqrt(b) } * f64_from(2)); }\nsyscall(60, f(1, f64_from(16), f64_from(9)) * 10 + f(0, f64_from(16), f64_from(9)));\n"
exits a07 35  "A7: typed f64 branches"             "fn f(c): i64 { var x: f64 = if (c) { 1.5 } else { 2.5 }; return f64_to(x * 2.0); }\nsyscall(60, f(1) * 10 + f(0));\n"
exits a08 10  "A8: a bool result (B2)"             "fn f(c, n): i64 { var b: bool = if (c) { n > 0 } else { false }; return b; }\nsyscall(60, f(1, 5) * 10 + f(0, 5) + f(1, 0) * 100);\n"
exits a09 33  "A9: pointer branches"               "fn f(c): i64 { var a = 11; var b = 22; var p = if (c) { &a } else { &b }; return load64(p); }\nsyscall(60, f(1) + f(0));\n"
exits a10 49  "A10: a small struct keeps its type" 'struct S1 { v; }\nfn mk(n): S1 { var s: S1; s.v = n; return s; }\nfn f(c): i64 { var a = mk(4); var b = mk(9); var z: S1 = if (c) { a } else { b }; return z.v; }\nsyscall(60, f(1) * 10 + f(0));\n'
exits a11 104 "A11: ... and dispatches its operator" 'struct S1 { v; }\nfn mk(n): S1 { var s: S1; s.v = n; return s; }\nfn S1_add(a: S1, b: S1): S1 { var r: S1; r.v = a.v + b.v; return r; }\nfn f(c): i64 { var a = mk(4); var b = mk(9); var z: S1 = if (c) { a } else { b } + mk(100); return z.v; }\nsyscall(60, f(1));\n'
exits a12 92  "A12: as the 7th argument"           "fn f7(a, b, c, d, e, g, h): i64 { return a + h; }\nfn f(c): i64 { return f7(1, 2, 3, 4, 5, 6, if (c) { 40 } else { 50 }); }\nsyscall(60, f(1) + f(0));\n"
exits a13 111 "A13: nested if-expressions"         "fn f(c): i64 { return if (c) { if (c > 1) { 100 } else { 10 } } else { 1 }; }\nsyscall(60, f(2) + f(1) + f(0));\n"
exits a14 7   "A14: a global initializer"          'var A = 3;\nvar G = if (A > 2) { 7 } else { 9 };\nsyscall(60, G);\n'
exits c01 249 "C1: every const context — consts, an elif const, an array size, #assert, an enum value, a recursive const fn, an untaken 1 / 0, a bool const, a string const, a local const, a case label" 'const D = 1;\nconst X = if (D) { 10 } else { 20 };\nconst Y = if (D == 0) { 1 } elif (D == 1) { 2 } else { 3 };\nvar arr: i64[if (D) { 4 } else { 8 }];\n#assert X == 10\nenum E { EA = if (D) { 5 } else { 6 }; }\nconst fn fact(n) { return if (n <= 1) { 1 } else { n * fact(n - 1) }; }\nconst F = fact(5);\nconst Z = if (D) { 7 } else { 1 / 0 };\nconst B = if (D) { true } else { false };\nconst S = if (D) { "dbg" } else { "rel" };\nfn main(): i64 { const L = if (X > 5) { 3 } else { 4 }; var b: bool = B; var s = 0; switch (2) { case if (D) { 2 } else { 3 }: s = 1; default: s = 0; } return X + Y + EA + F + Z + L + b + s + load8(S); }\nsyscall(60, main() % 256);\n'
exits c02 2 "C2: an untaken arm naming a forward const is no cycle" 'const A = if (true) { 1 } else { B };\nconst B = A;\nsyscall(60, A + B);\n'
exits c03 3 "C3: an untaken arm's forward const of the same kind" 'const A = if (true) { 1.5 } else { B };\nconst B = 2.5;\nfn main(): i64 { return f64_to(A * 2.0); }\nsyscall(60, main());\n'
INC='include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/vec.cyr"\ninclude "lib/str.cyr"\ninclude "lib/result.cyr"\ninclude "lib/fmt.cyr"\ninclude "lib/io.cyr"\ninclude "lib/bayan.cyr"\n'
exits s01 4 "S1: a multi-line top-level #assert holding an if-expression, then a struct (pass 1's extent)" 'const D = 1;\n#assert if (D) {\n    1\n} else {\n    0\n} == 1, "multi-line"\nstruct P { a; }\nfn main(): i64 { var p: P; p.a = 4; return p.a; }\nsyscall(60, main());\n'
exits s02 5 "S2: #assert 1<LF> == 1 then a struct (the 6.7.2 continuation)" '#assert 1\n    == 1, "m";\nstruct P { a; }\nfn main(): i64 { var p: P; p.a = 5; return p.a; }\nsyscall(60, main());\n'
exits s03 7 "S3: #derive(Deserialize) on enum { A = 1 + 1; B = 5; C = 7; } decodes the LAST member" "${INC}#derive(Deserialize)\nenum EX { A = 1 + 1; B = 5; C = 7; }\nfn main(): i64 { alloc_init(); var t, v = EX_from_json_str(\"\\\"C\\\"\"); return t * 100 + v; }\nsyscall(60, main());\n"
exits s04 27 "S4: ... with an if-expression member value" "${INC}const D = 1;\n#derive(Deserialize)\nenum EX { A = if (D) { 2 } else { 3 }; B = 5; C = 7; }\nfn main(): i64 { alloc_init(); var t, v = EX_from_json_str(\"\\\"C\\\"\"); return t * 100 + v + A * 10; }\nsyscall(60, main());\n"
exits s05 53 "S5: a list element holding an if-expression (every element is a const context)" 'const K = 2;\nvar T: i64[2] = { if (K == 2) { 5 } else { 7 }, 3 };\nfn main(): i64 { return load64(&T) * 10 + load64(&T + 8); }\nsyscall(60, main());\n'
exits s06 2 "S6: a bool[N] list element that is an all-bool if-expression" 'const K = 2;\nvar B: bool[2] = { if (K == 2) { K > 1 } else { false }, false };\nfn main(): i64 { return load64(&B) * 2 + load64(&B + 8); }\nsyscall(60, main());\n'
refused s07 "a bool array's element takes a boolean value" "S7: a bool[N] list element that is an integer if-expression" 'const K = 2;\nvar B: bool[1] = { if (K == 2) { 1 } else { 0 } };\nsyscall(60, 0);\n'
printf 'kernel;\nconst D = 1;\nvar G = if (D) { 11 } else { 22 };\nvar H = if (D == 0) { 1 } elif (D == 1) { 33 } else { 3 };\nasm { 0xF4 }\n' > "$T/s08.cyr"
build s08
if [ "$rc" -ne 0 ]; then bad "S8: a kernel build of constant-condition if-expression globals: rc $rc"
elif grep -q 'runs after the top-level program' "$T/s08.err"; then bad "S8: a constant-condition if-expression global was left to the late replay"
else ok "S8: a kernel build bakes constant-condition if-expression globals (no late-replay warning)"; fi
printf 'kernel;\nfn f(): i64 { return 1; }\nvar G = if (f()) { 11 } else { 22 };\nasm { 0xF4 }\n' > "$T/s08b.cyr"
build s08b
if grep -q 'runs after the top-level program' "$T/s08b.err"; then ok "S8b: ... and a call condition is still named as late"; else bad "S8b: a call-condition if-expression global was not named as late"; fi
refused s09 "multi-value destructure binds 2 names, but 'f' returns 1 value" "S9: a fn returning an if-expression is provably single" 'fn f(c): i64 { return if (c) { 1 } else { 2 }; }\nfn main(): i64 { var a, b = f(1); return a + b; }\nsyscall(60, main());\n'
exits a16 132 "A16: Str handles are pointer words (not a struct value)" 'include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/str.cyr"\nfn pick(c, a: Str, b: Str): Str { return if (c) { a } else { b }; }\nfn main(): i64 { alloc_init(); var x = str_from("abc"); var y = str_from("de"); var u = if (1) { str_from("a") } else { str_from("b") }; return str_len(pick(1, x, y)) * 10 + str_len(pick(0, x, y)) + str_len(u) * 100; }\nsyscall(60, main());\n'
exits a17 66 "A17: a #derive member value with a comment holding a quote keeps the members after it" "${INC}const K = 3;\n#derive(Serialize)\nenum E8 {\n    A8 = if (K > 2) {   # it's big\n        1\n    } else { 2 };\n    B8 = 5;\n}\nfn main(): i64 { alloc_init(); var sb = str_builder_new(); E8_to_json(5, sb); var s = str_builder_build(sb); return load8(str_data(s) + 1); }\nsyscall(60, main());\n"
exits a15 3   "A15: a statement-start if is still the if statement" "fn f(c): i64 { var r = 0; if (c) { r = 3; } else { r = 4; } return r; }$E"


# 6.7.13 (issues/archived/2026-10-14-dereference-as-if-expression-branch.md) — A STRUCT DEREFERENCE AS A BRANCH IS A STRUCT
# VALUE (`_ie_deref_sid`, parse/ctrl.cyr; the declaration zone's `_gz_bty` reads it alike). Over 8 B it is refused
# as any struct value over 8 B is — branch on the pointer (the user's D1 (a), 2026-10-15); through 6.7.12 each D row
# compiled (an integer branch, the word `*p` read) and `var v: S = if (c) { *p } else { *q };` SIGSEGV'd.
DS='struct P16 { a; b; }\nstruct P24 { a; b; c; }\nstruct W24 { k; p: *P24; }\nvar G16 = P16 { 5, 6 };\nfn gp16(): *P16 { return &G16; }\n'
refused d01 "$BIG: struct 'P16'" "D1: { *p } else { 0 }, a 16-byte struct" "${DS}fn f(c): i64 { var t = P16 { 5, 6 }; var p: *P16 = &t; var x = if (c) { *p } else { 0 }; return 0; }\nsyscall(60, f(1));\n"
refused d02 "$BIG: struct 'P24'" "D2: { 0 } else { (*p) }, a 24-byte struct" "${DS}fn f(c): i64 { var t = P24 { 5, 6, 7 }; var p: *P24 = &t; var x = if (c) { 0 } else { (*p) }; return 0; }\nsyscall(60, f(1));\n"
refused d03 "$BIG: struct 'P16'" "D3: { *gp() } else { 0 }" "${DS}fn f(c): i64 { var x = if (c) { *gp16() } else { 0 }; return 0; }\nsyscall(60, f(1));\n"
refused d04 "$BIG: struct 'P24'" "D4: { *w.p } else { 0 }, a *T field" "${DS}fn f(c): i64 { var t = P24 { 5, 6, 7 }; var w = W24 { 0, &t }; var x = if (c) { *w.p } else { 0 }; return 0; }\nsyscall(60, f(1));\n"
refused d05 "$BIG: struct 'P16'" "D5: { *(&t) } else { 0 }, a dereference of an address-of" "${DS}fn f(c): i64 { var t = P16 { 5, 6 }; var x = if (c) { *(&t) } else { 0 }; return 0; }\nsyscall(60, f(1));\n"
refused d06 "$BIG: struct 'P16'" "D6: top level, var G = if (K) { *GP } else { 0 }" "${DS}var K = 1;\nvar GP: *P16 = &G16;\nvar G = if (K == 1) { *GP } else { 0 };\nsyscall(60, 0);\n"
refused d07 "$MIX: struct 'U1' here, struct 'S1' before it" "D7: { *ps } else { *pu }, two small struct types (as R17)" 'struct S1 { v; }\nstruct U1 { w; }\nfn f(c): i64 { var s: S1; s.v = 1; var u: U1; u.w = 2; var ps: *S1 = &s; var pu: *U1 = &u; var z = if (c) { *ps } else { *pu }; return 0; }\nsyscall(60, f(1));\n'
# The filed two-dereference shape over 8 B (16 B, the issue's third struct): refused, no binary — once per branch,
# as `{ t } else { s }` is.
printf 'struct S { a; b; }\nfn main(): i64 { var k = 1; var s: S; s.a = 1; var t: S; t.a = 5; var p: *S = &t; var q: *S = &s; var v: S = if (k == 1) { *p } else { *q }; return v.a; }\nsyscall(60, main());\n' > "$T/d08.cyr"
build d08
if [ "$rc" -eq 0 ]; then bad "D8: var v: S = if (k == 1) { *p } else { *q } (16 B) BUILT"
elif [ -s "$T/d08.bin" ]; then bad "D8: refused but still emitted a binary"
elif [ "$(grep -c "$BIG: struct 'S'" "$T/d08.err")" -ne 2 ]; then bad "D8: want the over-8-bytes refusal once per branch: $(grep '^error' "$T/d08.err" | head -2 | tr '\n' '|')"
else ok "D8: the filed { *p } else { *q } at 16 B is refused at each branch, no binary"; fi
# 6.7.16 (issues/archived/2026-10-18-top-level-untyped-if-expression-struct-result-binds-nothing.md, the user's D16 (a)) — A 16 B
# STRUCT GLOBAL AS A BRANCH IS REFUSED NAMING THE STRUCT, as a 16 B struct local is (R12-R15): `_ie_wide_name` took
# any 16 B global for a u128, so `var G = if (1 == 1) { B2 } else { B2 };` (top level, and a fn reading the global)
# was refused "cannot be a vector, u128 or slice value". G16a the top level, G16b a fn; G16c the control: a u128
# global keeps the vector / u128 wording. RED with `_ie_wide_name`'s struct test removed: G16a G16b.
twice_named() {   # <name> <message> <what> <source> — refused once at EACH of two branches with <message>, no binary
    printf '%b' "$4" > "$T/$1.cyr"
    build "$1"
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif [ -s "$T/$1.bin" ]; then bad "$3: refused but still emitted a binary"
    elif [ "$(grep -c '^error' "$T/$1.err")" -ne 2 ] || [ "$(grep -cF "$2" "$T/$1.err")" -ne 2 ]; then
        bad "$3: want '$2' once per branch: $(grep '^error' "$T/$1.err" | head -2 | tr '\n' '|')"
    else ok "$3: refused at each branch, naming it"; fi
}
twice_named g16a "$BIG: struct 'P2'" "G16a: top level, var G = if (..) { B2 } else { B2 } with B2 a 16 B struct global" 'struct P2 { a; b; }\nvar B2 = P2 { 33, 4 };\nvar G = if (1 == 1) { B2 } else { B2 };\nsyscall(60, 0);\n'
twice_named g16b "$BIG: struct 'P2'" "G16b: a fn's if-expression of a 16 B struct global" 'struct P2 { a; b; }\nvar B2 = P2 { 33, 4 };\nfn f(c): i64 { var g = if (c) { B2 } else { B2 }; return 0; }\nsyscall(60, f(1));\n'
twice_named g16c "cannot be a vector, u128 or slice value" "G16c: control, a u128 global keeps the vector / u128 wording" 'var U: u128 = 5;\nvar G = if (1 == 1) { U } else { U };\nsyscall(60, 0);\n'
# 6.7.14 (issues/archived/2026-10-15-vector-dereference-as-if-expression-branch-is-lane-zero.md) — A VECTOR DEREFERENCE IS A
# VECTOR VALUE (6.7.13's D34), refused as a vector name branch is (R16): through 6.7.13 `{ *pa } else { *pb }`
# compiled to lane 0's word (42), no diagnostic. D9 is the filed repro, refused at each branch as `{ a } else { b }`.
VEC="an if expression branch cannot be a vector, u128 or slice value"
VH='include "lib/syscalls.cyr"\ninclude "lib/simd.cyr"\n'
D9SRC="${VH}"'fn main(): i64 {\n    var a: f64v2 = f64v2_make(42, 7);\n    var b: f64v2 = f64v2_make(5, 6);\n    var pa: *f64v2 = &a;\n    var pb: *f64v2 = &b;\n    var c = 1;\n    var x = if (c == 1) { *pa } else { *pb };\n    return x;\n}\nsyscall(60, main());\n'
refused_twice() {   # <name> <what> <source> — refused once at EACH of two branches, no binary
    printf '%b' "$3" > "$T/$1.cyr"
    build "$1"
    if [ "$rc" -eq 0 ]; then bad "$2: BUILT (rc 0)"
    elif [ -s "$T/$1.bin" ]; then bad "$2: refused but still emitted a binary"
    elif [ "$(grep -c '^error' "$T/$1.err")" -ne 2 ] || [ "$(grep -c "$VEC" "$T/$1.err")" -ne 2 ]; then
        bad "$2: want the vector refusal once per branch: $(grep '^error' "$T/$1.err" | head -2 | tr '\n' '|')"
    else ok "$2: refused at each branch, no binary"; fi
}
refused_twice d09 "D9: { *pa } else { *pb } with *f64v2 operands (the filed repro; lane 0's 42 through 6.7.13)" "$D9SRC"
refused_twice d12 "D12: { (*pa) } else { a }, a parenthesised dereference beside the name" "${VH}"'fn main(): i64 { var a: f64v2 = f64v2_make(42, 7); var pa: *f64v2 = &a; var c = 1; var x = if (c == 1) { (*pa) } else { a }; return 0; }\nsyscall(60, main());\n'
refused d13 "$VEC" "D13: { *gpv() } else { 0 }, a : *f64v2 call" "${VH}"'var GV: f64v2 = 0;\nfn gpv(): *f64v2 { return &GV; }\nfn main(): i64 { var c = 1; var x = if (c == 1) { *gpv() } else { 0 }; return 0; }\nsyscall(60, main());\n'
refused d14 "$VEC" "D14: { *pa } else { 0 }, an f32v4 operand" "${VH}"'fn main(): i64 { var a: f32v4; var pa: *f32v4 = &a; var c = 1; var x = if (c == 1) { *pa } else { 0 }; return 0; }\nsyscall(60, main());\n'
refused d15 "$VEC" "D15: { 0 } else { *pa }, an f64v4 operand (32 B)" "${VH}"'fn main(): i64 { var a: f64v4; var pa: *f64v4 = &a; var c = 1; var x = if (c == 1) { 0 } else { *pa }; return 0; }\nsyscall(60, main());\n'
refused d16 "$VEC" "D16: { *&a } else { 0 }, a dereference of a vector's address-of" "${VH}"'fn main(): i64 { var a: f64v2 = f64v2_make(42, 7); var c = 1; var x = if (c == 1) { *&a } else { 0 }; return 0; }\nsyscall(60, main());\n'
refused d17 "$VEC" "D17: { *(&a) } else { 0 }" "${VH}"'fn main(): i64 { var a: f64v2 = f64v2_make(42, 7); var c = 1; var x = if (c == 1) { *(&a) } else { 0 }; return 0; }\nsyscall(60, main());\n'
refused d18 "$VEC" "D18: top level, var G = if (K == 1) { *GP } else { 0 } with GP: *f64v2" "${VH}"'var GA: f64v2 = 0;\nvar GP: *f64v2 = &GA;\nvar K = 1;\nvar G = if (K == 1) { *GP } else { 0 };\nsyscall(60, 0);\n'
refused d19 "$VEC" "D19: { **ppa } else { 0 } of a **f64v2" "${VH}"'fn f1(): i64 { var a: f64v2 = f64v2_make(42, 7); var pa: *f64v2 = &a; var ppa: **f64v2 = &pa; var c = 1; var x = if (c == 1) { **ppa } else { 0 }; return 0; }\nfn main(): i64 { return f1(); }\nsyscall(60, main());\n'
refused d20 "$VEC" "D20: { *w.p } else { 0 }, a *f64v2 field" "${VH}"'struct W { k; p: *f64v2; }\nfn main(): i64 { var a: f64v2 = f64v2_make(42, 7); var w = W { 0, &a }; var c = 1; var x = if (c == 1) { *w.p } else { 0 }; return 0; }\nsyscall(60, main());\n'
refused d21 "$VEC" "D21: { *(pa + 0) } else { 0 }, an *i32v4 operand" "${VH}"'fn main(): i64 { var a: i32v4; var pa: *i32v4 = &a; var c = 1; var x = if (c == 1) { *(pa + 0) } else { 0 }; return 0; }\nsyscall(60, main());\n'
# Controls: a word dereference is an integer branch; the pointers themselves are words; a vector dereference
# elsewhere in the fn leaves a later if-expression of integers alone (the note matches only its own branch).
exits d22 42 "D22: { *pi } else { 0 } of a *i64: an integer branch" "${VH}"'fn main(): i64 { var a = 42; var pi: *i64 = &a; var c = 1; var x = if (c == 1) { *pi } else { 0 }; return x; }\nsyscall(60, main());\n'
exits d23 6 "D23: { pa } else { &a } (pointer words) and an integer if-expression after a *pa read" "${VH}"'fn main(): i64 { var a: f64v2 = f64v2_make(42, 7); var pa: *f64v2 = &a; var c = 1; var x = if (c == 1) { pa } else { &a }; var y: f64v2 = *pa; var z = if (c == 1) { 5 } else { 3 }; return (x == pa) + z; }\nsyscall(60, main());\n'
# Not one whole dereference: `*p + 1` is its operator fn's result (an i64 here, 6.7.10 decision 11), so the
# branch is an integer beside `0`, as before.
exits d11 16 "D11: { *p + 1 } else { 0 } with S1_add returning i64: an integer branch" 'struct S1 { v; }\nfn S1_add(a: S1, b): i64 { return a.v + b; }\nfn f(c): i64 { var t: S1; t.v = 15; var p: *S1 = &t; var x = if (c) { *p + 1 } else { 0 }; return x; }\nsyscall(60, f(1));\n'
# A call through `fncallN(&f, ..)` (6.8.6)
FH='include "lib/syscalls.cyr"\ninclude "lib/fnptr.cyr"\nstruct S { a: i64; }\nstruct Q { q: i64; }\nvar g: S = S { 1 };\nfn mk(x: i64): S { var s: S = S { x }; return s; }\nfn mq(x: i64): Q { var s: Q = Q { x }; return s; }\nfn mf(x: i64): f64 { return 2.5; }\n'
exits f1 56 "F1: the filed program: { fncall1(&mk, 6) } else { g }" 'include "lib/fnptr.cyr"\nstruct S { a: i64; }\nvar g: S = S { 1 };\nfn mk(x: i64): S { var s: S = S { x }; return s; }\nfn main(): i64 {\n    var a: S = if (g.a) { mk(5) } else { g };\n    var b: S = if (g.a) { fncall1(&mk, 6) } else { g };\n    return a.a * 10 + b.a;\n}\nsyscall(60, main());\n'
exits f2 67 "F2: { fncall1(&mk, 6) } else { fncall1(&mk, 7) } into a struct, both ways" "${FH}"'fn f(c): i64 { var b: S = if (c) { fncall1(&mk, 6) } else { fncall1(&mk, 7) }; return b.a; }\nsyscall(60, f(1) * 10 + f(0));\n'
exits f3 53 "F3: { fncall1(&mf, 1) } else { 1.5 }, an f64" "${FH}"'fn f(c): i64 { var b: f64 = if (c) { fncall1(&mf, 1) } else { 1.5 }; return f64_to(b * 2.0); }\nsyscall(60, f(1) * 10 + f(0));\n'
refused f4a "$MIX: an integer here, struct 'S' before it" "F4a: { fncall1(&mk, 6) } else { 5 } (it was the struct's word, 6)" "${FH}"'fn f(c): i64 { var a = if (c) { fncall1(&mk, 6) } else { 5 }; return 0; }\nsyscall(60, f(1));\n'
refused f4b "$MIX: struct 'S' here, an integer before it" "F4b: { 5 } else { fncall1(&mk, 6) }" "${FH}"'fn f(c): i64 { var a = if (c) { 5 } else { fncall1(&mk, 6) }; return 0; }\nsyscall(60, f(1));\n'
refused f4c "$MIX: struct 'Q' here, struct 'S' before it" "F4c: { fncall1(&mk, 6) } else { fncall1(&mq, 5) }, two structs" "${FH}"'fn f(c): i64 { var a = if (c) { fncall1(&mk, 6) } else { fncall1(&mq, 5) }; return 0; }\nsyscall(60, f(1));\n'
refused f4d "$MIX: an integer here, an f64 before it" "F4d: { fncall1(&mf, 6) } else { 5 }" "${FH}"'fn f(c): i64 { var a = if (c) { fncall1(&mf, 6) } else { 5 }; return 0; }\nsyscall(60, f(1));\n'
refused f5 "$MIX: an integer here, struct 'S' before it" "F5: { fncall1(&mk, 6) } elif { g } else { 5 }" "${FH}"'fn f(c): i64 { var b = if (c) { fncall1(&mk, 6) } elif (c == 2) { g } else { 5 }; return 0; }\nsyscall(60, f(1));\n'
exits f6 30 "F6: an if value of such calls of one struct is that struct" "${FH}"'fn w4(c, d): S { var b: S = if (c) { if (d) { fncall1(&mk, 31) } else { fncall1(&mk, 30) } } else { g }; return b; }\nvar e: S = w4(1, 0);\nsyscall(60, e.a);\n'
refused f6b "$MIX: an integer here, struct 'S' before it" "F6b: ... refused beside an integer" "${FH}"'fn w1(c, d): i64 { return if (c) { if (d) { fncall1(&mk, 6) } else { fncall1(&mk, 7) } } else { 5 }; }\nsyscall(60, w1(1, 1));\n'
refused f6c "$MIX: struct 'S' here, an integer before it" "F6c: ... behind it, in parentheses" "${FH}"'fn w2(c, d): i64 { return if (c) { 5 } else { (if (d) { fncall1(&mk, 8) } else { fncall1(&mk, 9) }) }; }\nsyscall(60, w2(1, 1));\n'
exits f7 117 "F7: a callee held in a variable stays a word, and so does a field of what such a call gives" "${FH}"'fn mi(x: i64): i64 { return x; }\nfn f(c): i64 { var p = &mi; var a = if (c) { fncall1(p, 6) } else { 5 }; var b = if (c) { fncall1(&mk, 6).a } else { 1 }; return a * 10 + b; }\nsyscall(60, f(1) + f(0));\n'
# The runtime half at 1 / 3 / 8 B, on every leg this box can run (aarch64 / cx compilers built from this tree).
TI=tests/tcyr/crossos/if_expr_struct_deref.tcyr
NI=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$TI")
if [ "$NI" -lt 17 ]; then bad "D10: only $NI rows in $TI (floor 17) — rows were lost"; fi
legs="x86 x86:CYRIUS_IR=1 x86:CYRIUS_IR=3 x86:CYRIUS_DCE=1"
# A missing qemu-aarch64 is a named SKIP of the leg; the compiler under test failing to build the
# aarch64 compiler is a FAIL (6.7.21, test-suite pass B: it was the same SKIP line). CHANGELOG [6.7.21]
if ! command -v qemu-aarch64 > /dev/null 2>&1; then echo "  SKIP D10 aarch64: qemu-aarch64 not installed"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif "$CC" < src/main_aarch64.cyr > "$T/cc_a64" 2> /dev/null && [ -s "$T/cc_a64" ]; then
    chmod +x "$T/cc_a64"; legs="$legs a64"
else rm -f "$T/cc_a64"; bad "D10 aarch64: src/main_aarch64.cyr did not build with the compiler under test"; fi
if "$CC" < src/main_cx.cyr > "$T/cc_cx" 2> /dev/null && "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null && [ -s "$T/cxvm" ]; then
    chmod +x "$T/cc_cx" "$T/cxvm"; legs="$legs cx"
else bad "D10 cx: src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
if command -v wine > /dev/null 2>&1; then legs="$legs pe"; else echo "  SKIP D10 PE: wine not installed"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
# D9 on the aarch64, cx and PE compilers (the refusal is the shared front end's): refused at each branch, no output.
printf '%b' "$D9SRC" > "$T/d9x.cyr"
for xl in a64 cx pe; do
    rc=0
    case "$xl" in
        a64) [ -x "$T/cc_a64" ] || { echo "  not run: D9 aarch64 — no aarch64 compiler (D10 above says why)"; continue; }
             "$T/cc_a64" < "$T/d9x.cyr" > "$T/d9x.$xl" 2> "$T/d9x.$xl.err" || rc=$? ;;
        cx)  [ -x "$T/cc_cx" ] || { bad "D9 cx: no cx compiler"; continue; }
             "$T/cc_cx" < "$T/d9x.cyr" > "$T/d9x.$xl" 2> "$T/d9x.$xl.err" || rc=$? ;;
        pe)  CYRIUS_TARGET_WIN=1 "$CC" < "$T/d9x.cyr" > "$T/d9x.$xl" 2> "$T/d9x.$xl.err" || rc=$? ;;
    esac
    if [ "$rc" -ne 0 ] && [ ! -s "$T/d9x.$xl" ] && [ "$(grep -c "$VEC" "$T/d9x.$xl.err")" -eq 2 ]; then
        ok "D9 $xl: the filed repro is refused at each branch"
    else bad "D9 $xl: rc $rc, $(grep -c "$VEC" "$T/d9x.$xl.err") vector refusals (want 2, no output)"; fi
done
for leg in $legs; do
    out="$T/d10.$(printf '%s' "$leg" | tr -c 'a-zA-Z0-9' '_')"
    rc=0
    case "$leg" in
        x86)   "$CC" < "$TI" > "$out" 2> /dev/null || rc=$? ;;
        x86:*) env "${leg#x86:}" "$CC" < "$TI" > "$out" 2> /dev/null || rc=$? ;;
        a64)   "$T/cc_a64" < "$TI" > "$out" 2> /dev/null || rc=$? ;;
        cx)    "$T/cc_cx" < "$TI" > "$out" 2> /dev/null || rc=$? ;;
        pe)    CYRIUS_TARGET_WIN=1 "$CC" < "$TI" > "$out.exe" 2> /dev/null || rc=$? ;;
    esac
    if [ "$rc" -ne 0 ]; then bad "D10 $leg: $TI did not build"; continue; fi
    got=0
    case "$leg" in
        x86|x86:*) chmod +x "$out"; timeout 60 "$out" > "$out.out" 2>&1 || got=$? ;;
        a64) chmod +x "$out"; ( cd "$T" && ulimit -c 0 && timeout 120 qemu-aarch64 "$out" ) > "$out.out" 2>&1 || got=$? ;;
        cx)  timeout 120 "$T/cxvm" < "$out" > "$out.out" 2>&1 || got=$? ;;
        pe)  ( cd "$T" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$out.exe" ) > "$out.out" 2> /dev/null || got=$? ;;
    esac
    last=$(tail -1 "$out.out" | tr -d '\r')
    if [ "$got" -eq 0 ] && [ "$last" = "$NI passed, 0 failed ($NI total)" ]; then ok "D10 $leg: $last"
    else bad "D10 $leg: exit $got, '$last' $(grep -m2 'FAIL' "$out.out" | tr '\n' ' ')"; fi
done

if [ "$fails" -ne 0 ]; then echo "FAIL: if_expr_checked — $fails row(s) red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: if_expr_checked — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: if_expr_checked — the if-expression's refusals (R) and its values (A); a struct dereference branch (D)"
