#!/bin/sh
# tests/gates/frontend/bool_checked.sh — 6.7.3 (B2)
#
# A WRITE INTO A BOOL IS CHECKED. The user's decisions (2026-10-07): a bool variable, field,
# parameter, fn return or const accepts only a BOOLEAN value — true / false, a comparison, `!`,
# `&&` / `||`, or another bool — and everything else is refused by name, the literals 0 and 1
# included; a bool READS as the integer 0 or 1 everywhere. The runtime half is
# tests/tcyr/crossos/bool_values.tcyr.
#
#   W  each write form refused once, by name, at the value: a local's initializer (an integer,
#      arithmetic over a boolean — `+ 0`, `* 1`, `0 +`, unary minus, `~` — an untyped variable
#      holding a comparison, an f64, a struct call), plain and compound assignment, a for step
#   A  ANTI-VACUOUS: every boolean producer builds and runs, and a bool reads as 0 / 1
#   R  `true` / `false` are reserved words
#
#   X  `--syntax-only` (cyrius lint's pre-pass) checks nothing
#
# Mutations (scratch trees, each RED here — run 2026-10-08): `_BX_IS` answering 1 -> 44 W rows
# BUILD; the comparison's mark (_PLOGIC_ATOM) dropped -> A1 A4-A8 A10 A11 A15 refused (and W52's
# message changes); `_bx_asg` a no-op -> W15 W16 W17 W27 BUILD; `_bx_pcmpe_arg`'s check removed ->
# W37-W43 W52 BUILD; `_bx_live` ignoring --syntax-only -> X1; the lexer dropping `!` again -> A1 A4
# A6 A7 A10; `_bx_falloff_fi` a no-op -> A13 A14 (exit 77 / 66); the undefined-name guard in
# `_bx_refuse` removed -> W58 two errors. 6.7.13 (D13): the tree before `_scv_rec_ann` (7c29f2e1) -> W13m W13o refused
# as "not a bool".
# W60-W65, 6.8.1: a refused `return` names its fn as the source spells it (`P.g`, `g<P>`); it printed the table's names
# (`P_g`, `g$P`). The tree before (e88d88b2a) -> RED 6, W60-W65.
# mutant: M-BN2 src/frontend/parse/expr/stamp.cyr _bx_tc_ret "_cur_fn_src(S)" => "_bx_fname(S, _cur_fn_ix)" -> "W64: a method's tail call"
# mutant: M-BN1 src/frontend/parse/expr/stamp.cyr _bx_pcmpe_ret "bool from bool fn \", _cur_fn_src(S), 0" => "bool from bool fn \", _bx_fname(S, _cur_fn_ix), 0" -> "W60: a method's return"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: bool_checked: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: bool_checked: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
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
    chmod +x "$T/$1.bin"; got=0; "$T/$1.bin" || got=$?
    if [ "$got" -eq "$2" ]; then ok "$3: exit $got"; else bad "$3: exit $got, want $2"; fi
}
M='fn main(): i64 {'
E='\nsyscall(60, main());\n'
DI="cannot initialize bool 'b'"
AS="cannot assign a value that is not a bool to bool 'b'"
CO="compound assignment to bool 'b' is refused"

refused w01 "$DI" "W1: var b: bool = 7"            "$M var b: bool = 7; return b; }$E"
refused w02 "$DI" "W2: var b: bool = 1"            "$M var b: bool = 1; return b; }$E"
refused w03 "$DI" "W3: var b: bool = 0"            "$M var b: bool = 0; return b; }$E"
refused w04 "$DI" "W4: = n + 1"                    "$M var n = 3; var b: bool = n + 1; return b; }$E"
refused w05 "$DI" "W5: = (a < b) + 1"              "$M var a = 1; var b: bool = (a < 2) + 1; return b; }$E"
refused w06 "$DI" "W6: = -ok"                      "$M var ok: bool = true; var b: bool = -ok; return b; }$E"
refused w07 "$DI" "W7: = ok + 0 (folds, still a token)" "$M var ok: bool = true; var b: bool = ok + 0; return b; }$E"
refused w08 "$DI" "W8: = ok * 1"                   "$M var ok: bool = true; var b: bool = ok * 1; return b; }$E"
refused w09 "$DI" "W9: = 0 + ok"                   "$M var ok: bool = true; var b: bool = 0 + ok; return b; }$E"
refused w10 "$DI" "W10: = ~ok"                     "$M var ok: bool = true; var b: bool = ~ok; return b; }$E"
refused w11 "$DI" "W11: an untyped var holding a comparison" "$M var x = 3 < 4; var b: bool = x; return b; }$E"
refused w12 "$DI" "W12: = 1.5"                     "$M var b: bool = 1.5; return 0; }$E"
# W13: 6.7.11 — a struct over 8 B into ANY annotation that names no struct is refused by that name
# (the user's decision, 2026-10-13; tests/gates/frontend/struct_receive_inference_checked.sh).
refused w13 "cannot initialise 'b: bool' from 'mk', which returns the struct 'Pt' - declare 'b: Pt' or bind a field" "W13: = a 24-byte struct call"   'struct Pt { x; y; z; }\nfn mk(): Pt { var p: Pt; p.x = 1; p.y = 2; p.z = 3; return p; }\nfn main(): i64 { var b: bool = mk(); return 0; }\nsyscall(60, main());\n'
refused w14 "$DI" "W14: = an 8-byte struct call"   'struct Q { a; }\nfn mq(): Q { var q: Q; q.a = 1; return q; }\nfn main(): i64 { var b: bool = mq(); return 0; }\nsyscall(60, main());\n'
# W13m / W13o: 6.7.13 (D13) — the same for a method or an operator result over 8 B: D24's words replace "not a bool".
refused w13m "cannot initialise 'b: bool' from 'Pt.mk', which returns the struct 'Pt' - declare 'b: Pt' or bind a field" "W13m: = a 24-byte struct method"   'struct Pt { x; y; z; }\nimpl Pt { fn mk(self): Pt { var p: Pt; p.x = 1; p.y = 2; p.z = 3; return p; } }\nfn main(): i64 { var s = Pt { 1, 2, 3 }; var b: bool = s.mk(); return 0; }\nsyscall(60, main());\n'
refused w13o "cannot initialise 'b: bool' from 'Pq_add', which returns the struct 'Pq' - declare 'b: Pq' or bind a field" "W13o: = a 16-byte struct operator"   'struct Pq { x; y; }\nfn Pq_add(a: *Pq, c: *Pq): Pq { var p: Pq; p.x = a.x + c.x; p.y = 0; return p; }\nfn main(): i64 { var s = Pq { 1, 2 }; var b: bool = s + s; return 0; }\nsyscall(60, main());\n'
refused w14m "$DI" "W14m: = an 8-byte struct method"   'struct Q { a; }\nimpl Q { fn mq(self): Q { var q: Q; q.a = 1; return q; } }\nfn main(): i64 { var s = Q { 1 }; var b: bool = s.mq(); return 0; }\nsyscall(60, main());\n'
refused w15 "$AS" "W15: b = 1"                     "$M var b: bool = true; b = 1; return b; }$E"
refused w16 "$AS" "W16: b = !b + 1"                "$M var b: bool = false; b = !b + 1; return 0; }$E"
refused w17 "$AS" "W17: a for step b = 5"          "$M var b: bool = true; for (var i = 0; i < 3; b = 5) { i = i + 1; } return b; }$E"
refused w18 "$CO" "W18: b += 1"                    "$M var b: bool = true; b += 1; return b; }$E"
refused w19 "$CO" "W19: b &= c (both bools)"       "$M var b: bool = false; var c: bool = true; b &= c; return b; }$E"
refused w20 "$CO" "W20: a for step b += 1"         "$M var b: bool = true; for (var i = 0; i < 3; b += 1) { i = i + 1; } return b; }$E"
GI="cannot initialize bool 'G'"
refused w21 "$GI" "W21: a static global = 1"              'var G: bool = 1;\nsyscall(60, G);\n'
refused w22 "$GI" "W22: a static global = true + 0 (folds to 1)" 'var G: bool = true + 0;\nsyscall(60, G);\n'
refused w23 "$GI" "W23: a static global = (7)"            'var G: bool = (7);\nsyscall(60, G);\n'
refused w24 "$GI" "W24: a deferred global = h()"          'fn h(): i64 { return 1; }\nvar G: bool = h();\nsyscall(60, G);\n'
refused w25 "$GI" "W25: a deferred global = 0"            'var G: bool = 0;\nsyscall(60, G);\n'
refused w26 "$GI" "W26: a global after the first statement" 'var x = 1;\nsyscall(60, 0);\nvar G: bool = 5;\n'
refused w27 "cannot assign a value that is not a bool to bool 'G'" "W27: G = 2 in a fn" 'var G: bool = true;\nfn main(): i64 { G = 2; return G; }\nsyscall(60, main());\n'
refused w28 "compound assignment to bool 'G' is refused" "W28: G += 1 in a fn" 'var G: bool = true;\nfn main(): i64 { G += 1; return G; }\nsyscall(60, main());\n'
FS="cannot store a value that is not a bool into bool field 'on'"
SP='struct P { a; on: bool; }\n'
refused w29 "$FS" "W29: p.on = 2"                 "${SP}fn main(): i64 { var p: P; p.a = 1; p.on = 2; return p.on; }$E"
refused w30 "$FS" "W30: a chain h.p.on = 5"       "${SP}struct H { n; p: P; }\nfn main(): i64 { var h: H; h.p.on = 5; return 0; }$E"
refused w31 "$FS" "W31: through a *P parameter"  "${SP}fn set(q: *P): i64 { q.on = 3; return 0; }\nfn main(): i64 { var p: P; set(&p); return 0; }$E"
refused w32 "$FS" "W32: self.on = 1 in an impl"  "${SP}impl P { fn flip(self): i64 { self.on = 1; return 0; } }\nfn main(): i64 { var p: P; p.flip(); return 0; }$E"
refused w33 "$FS" "W33: a positional literal P { 1, 2 }" "${SP}fn main(): i64 { var p = P { 1, 2 }; return p.on; }$E"
refused w34 "$FS" "W34: a named literal on: 7"   "${SP}fn main(): i64 { var p = P { a: 1, on: 7 }; return p.on; }$E"
refused w35 "$FS" "W35: a baked global literal"  "${SP}var G = P { 4, 9 };\nsyscall(60, G.on);\n"
refused w36 "$FS" "W36: a scalar carried into a nested struct's bool leaf" 'struct In { on: bool; x; }\nstruct Out { i: In; y; }\nfn main(): i64 { var o = Out { 5, 6, 7 }; return 0; }\nsyscall(60, main());\n'
PA="cannot pass a value that is not a bool to bool parameter 'b' of 'f'"
refused w37 "$PA" "W37: f(1)"                             'fn f(b: bool): i64 { return b; }\nfn main(): i64 { return f(1); }\nsyscall(60, main());\n'
refused w38 "$PA" "W38: f(x), x untyped"                  'fn f(b: bool): i64 { return b; }\nfn main(): i64 { var x = 3; return f(x); }\nsyscall(60, main());\n'
refused w39 "$PA" "W39: a tail call return f(n, 5)"       'fn f(n, b: bool): i64 { return n + b; }\nfn g(n): i64 { return f(n, 5); }\nsyscall(60, g(1));\n'
refused w40 "to bool parameter 'v' of 'P.set'" "W40: a method p.set(1)" 'struct P { a; }\nimpl P { fn set(self, v: bool): i64 { return v; } }\nfn main(): i64 { var p: P; return p.set(1); }\nsyscall(60, main());\n'
refused w41 "to bool parameter 'b' of 'later'" "W41: a forward call" 'fn main(): i64 { return later(2); }\nfn later(b: bool): i64 { return b; }\nsyscall(60, main());\n'
refused w42 "to bool parameter 'b' of 'inl'" "W42: an #inline fn's argument" '#inline\nfn inl(b: bool): i64 { return b + 1; }\nfn main(): i64 { return inl(4); }\nsyscall(60, main());\n'
refused w43 "to bool parameter 'b' of 'id'" "W43: a generic fn's bool parameter" 'fn id<T>(x: T, b: bool): T { return x; }\nfn main(): i64 { return id(3, 7); }\nsyscall(60, main());\n'
RT="cannot return a value that is not a bool from bool fn 'g'"
refused w44 "$RT" "W44: return 1"                         'fn g(): bool { return 1; }\nsyscall(60, g());\n'
refused w45 "$RT" "W45: return n"                         'fn g(n): bool { return n; }\nsyscall(60, g(1));\n'
refused w46 "cannot return 'h' (not a bool fn) from bool fn 'g'" "W46: a tail call to an i64 fn" 'fn h(x): i64 { return x; }\nfn g(x): bool { return h(x); }\nsyscall(60, g(1));\n'
refused w47 "a bare \`return;\` in bool fn 'g' returns 0" "W47: a bare return;" 'fn g(x): bool { if (x) { return; } return true; }\nsyscall(60, g(1));\n'
refused w48 "as a bool element of 'g'" "W48: a multi-value return's bool element" 'fn g(): (i64, bool) { return (1, 2); }\nfn main(): i64 { var a, b = g(); return a + b; }\nsyscall(60, main());\n'
refused w49 "to bool parameter 'b' of a const fn" "W49: a const fn's bool parameter in a const context" 'const fn neg(b: bool): bool { return !b; }\nconst X = neg(7);\nsyscall(60, X);\n'
refused w50 "$DI" "W50: an integer const into a bool"  'const N = 1;\nfn main(): i64 { var b: bool = N; return b; }\nsyscall(60, main());\n'
refused w51 "cannot return a value that is not a bool from bool fn 'f'" "W51: a bool const fn returning an integer" 'const fn f(x): bool { return x; }\nsyscall(60, 0);\n'
refused w52 "to bool parameter 'v' of 'sw_set_up'" "W52: a #derive(accessors) bool setter given 1" '#derive(accessors)\nstruct sw { id; up: bool; }\nfn main(): i64 { var s = sw { 5, false }; sw_set_up(&s, 1); return 0; }\nsyscall(60, main());\n'
refused w53 "a bool array's element takes a boolean value" "W53: a bool[N] list element 2" 'var A: bool[2] = {true, 2};\nsyscall(60, A);\n'
# Fixed in this feature's one review round (2026-10-08):
SL="a struct literal cannot initialize a bool"
refused w54 "$SL" "W54: var b: bool = P { 7, true }"      'struct P { a; on: bool; }\nfn main(): i64 { var b: bool = P { 7, true }; return b; }\nsyscall(60, main());\n'
refused w55 "$SL" "W55: a global var G: bool = P { 7, true }" 'struct P { a; on: bool; }\nvar G: bool = P { 7, true };\nsyscall(60, G);\n'
refused w56 "to bool parameter 'b' of 'P.add'" "W56: an operator's operand into its fn's bool parameter (p + 5)" 'struct P { a; }\nimpl P { fn add(self, b: bool): i64 { return b; } }\nfn main(): i64 { var p: P; p.a = 1; return p + 5; }\nsyscall(60, main());\n'
refused w57 "$RT" "W57: a tuple return (5, 1) from a single-value bool fn" 'fn g(): bool { return (5, 1); }\nfn main(): i64 { return g(); }\nsyscall(60, main());\n'
refused w58 "undefined variable 'zz'" "W58: an undefined name in the value is reported once (no bool cascade)" "$M var b: bool = false; b = zz; return b; }$E"
PB='struct P { a; b; }\n'
PM='fn main(): i64 { var p: P; p.a = 1; return p.g(); }\nsyscall(60, main());\n'
refused w60 "not a bool from bool fn 'P.g'" "W60: a method's return names it P.g" "${PB}impl P { fn g(self): bool { return 5; } }\n$PM"
refused w61 "in bool fn 'P.g' returns 0" "W61: a method's bare return;" "${PB}impl P { fn g(self): bool { return; } }\n$PM"
refused w62 "as a bool element of 'P.g'" "W62: a method's multi-value bool element" "${PB}impl P { fn g(self): (bool, i64) { return (5, 1); } }\nsyscall(60, 0);\n"
refused w63 "not a bool from bool fn 'g<P>'" "W63: a generic's instance is g<P>" "${PB}fn g<T>(x: T): bool { return x.a; }\nfn main(): i64 { var p: P; p.a = 1; return g(p); }\nsyscall(60, main());\n"
refused w64 "cannot return 'h' (not a bool fn) from bool fn 'P.g'" "W64: a method's tail call" "${PB}fn h(): i64 { return 5; }\nimpl P { fn g(self): bool { return h(); } }\n$PM"
refused w65 "not a bool from bool fn 'P.g'" "W65: a method's tuple return from a single-value bool fn" "${PB}impl P { fn g(self): bool { return (5, 1); } }\n$PM"
# W59 (a bool[N] element `1 < 2` refused as not a constant) is A16 since 6.7.4: a list element is a const context
# D9 — 6.7.14 (the user's decision D9 (a), 2026-10-16): bool-ness is part of a global's type, so a redeclaration
# that changes it is refused as a type change (issues/archived/2026-10-08-redeclared-global-bool-reads-own-stamp.md). The
# bool mark was the LAST declaration's, per slot: D91 (the filed repro) built a bool holding 5, D92 / D93 built.
# (D93 since 6.7.15: two errors, see there.)
# Mutations (scratch trees): `_gv_same_shape`'s bool test dropped -> D91-D97 RED (D91-D94 D97 BUILD, D95 / D96 the
# old "cannot initialize bool" only); `_gv_fold_b` not writing the mark before the fold -> D91-D93 D95 D98 D99 RED.
TC="global 'G' redeclared with a different type or size"
refused d91 "$TC" "D91: var G = 5; var G: bool = G (the filed repro)" 'var G = 5;\nvar G: bool = G;\nsyscall(60, G);\n'
refused d92 "$TC" "D92: var G = 5; var G: bool = true" 'var G = 5;\nvar G: bool = true;\nsyscall(60, G);\n'
# D93 — 6.7.15: X, between the two declarations, reads the FIRST (an integer) as the source says at its place, so
# `var X: bool = G;` is X's own error after the type change (as it is with the refused line removed); through 6.7.14 X
# read the refused bool declaration, which hid it — the mirror of shape 2, whose X was refused for reading the refused
# integer (issues/archived/2026-10-16-global-type-change-refusal-cascades-into-earlier-reader.md; global_redeclaration_one_
# definition.sh IC). Mutation: the replay's hiding dropped (`_gvr_hide` a no-op) -> D93 RED (one error). Printed in source
# order since 6.7.17 (ZR1: the parse's reports held and sorted): X's 2:15, then the type change's 3:13.
printf 'var G = 5;\nvar X: bool = G;\nvar G: bool = true;\nsyscall(60, G);\n' > "$T/d93.cyr"
build d93
e=$( (grep '^error' "$T/d93.err" || true) | sed 's/^error:<source>:\([0-9]*:[0-9]*\):.*/\1/' | tr '\n' ' ')
if [ "$rc" -eq 0 ]; then bad "D93: var G = 5; var X: bool = G; var G: bool = true (shape 3): BUILT"
elif [ "$e" != "2:15 3:13 " ] || ! grep -qF "$TC" "$T/d93.err" || ! grep -q "cannot initialize bool 'X'" "$T/d93.err"; then
    bad "D93: shape 3: want X's own refusal (2:15), then the type change (3:13): $(grep '^error' "$T/d93.err" | tr '\n' '|')"
else ok "D93: var G = 5; var X: bool = G; var G: bool = true (shape 3): X's own refusal, then the type change"; fi
refused d94 "$TC" "D94: var G: bool = true; var G = 1" 'var G: bool = true;\nvar G = 1;\nsyscall(60, G);\n'
refused d95 "$TC" "D95: var G = 0; var G: bool = false" 'var G = 0;\nvar G: bool = false;\nsyscall(60, G);\n'
# Shape 2 stays refused: the type change, then X's own refusal (a type-change refusal registers the second
# declaration apart, so X reads it — as for any type change).
printf 'var G: bool = true;\nvar X: bool = G;\nvar G = 5;\nsyscall(60, G);\n' > "$T/d96.cyr"
build d96
if [ "$rc" -eq 0 ]; then bad "D96: shape 2 BUILT"
elif ! grep -qF "$TC" "$T/d96.err"; then bad "D96: shape 2 refused, but not as a type change: $(grep '^error' "$T/d96.err" | head -1)"
else ok "D96: shape 2 refused as a type change"; fi
refused d97 "$TC" "D97: a bool then a destructure target" 'fn f(): (i64, i64) { return (1, 2); }\nvar G: bool = true;\nvar G, H = f();\nsyscall(60, G);\n'
exits d98 1 "D98: two bool declarations of one global" 'var G: bool = true;\nvar G: bool = 3 < 4;\nsyscall(60, G);\n'
exits d99 0 "D99: a bool redeclared reading itself" 'var G: bool = false;\nvar G: bool = G;\nsyscall(60, G);\n'

exits a1 255 "A1: every boolean producer into a local (true, false, <, !, &&, ||, parens, another bool, !!, f64_lt, a for step)" "$M var a = 3; var t: bool = true; var f: bool = false; var c: bool = a < 4; var d: bool = !a; var e: bool = (a > 1) && (a < 9); var g: bool = c || d; var h: bool = (c); var i: bool = ((a == 3)); var j: bool = c; var k: bool = !!a; var l: bool = f64_lt(1.0, 2.0); t = c; t = !t; t = a != 3; t = d && c; for (var q = 0; q < 2; t = q > 0) { q = q + 1; } return t + c * 2 + e * 4 + g * 8 + h * 16 + i * 32 + j * 64 + k * 128 + l * 256 + f; }\nsyscall(60, main() % 256);\n"
exits a2 10 "A2: a bool reads as 0 / 1 (n + ok, ok * 4)" "$M var ok: bool = true; var n = 5 + ok; var m = ok * 4; return n + m; }$E"
exits a3 7 "A3: a condition still takes an integer" "$M var n = 7; if (n) { return n; } return 0; }$E"
exits a4 127 "A4: bool globals — static, deferred, parenthesised, a comparison, !, read into a local" 'var A: bool = true;\nvar B: bool = false;\nvar C: bool = (true);\nvar D: bool = 3 < 4;\nfn h(): i64 { return 1; }\nvar E: bool = h() == 1;\nvar F: bool = !0;\nfn main(): i64 { var l: bool = A; B = A && D; return A + B * 2 + C * 4 + D * 8 + E * 16 + F * 32 + l * 64; }\nsyscall(60, main());\n'
exits a6 255 "A6: bool fields — a store, a chain, literals, a global literal, self, a method reading one" 'struct P { a; on: bool; }\nstruct H { n; p: P; }\nimpl P { fn flip(self): i64 { self.on = !self.on; return 0; } fn is(self): i64 { var b: bool = self.on; return b; } }\nvar G = P { 4, true };\nfn main(): i64 { var p: P; p.a = 1; p.on = p.a > 0; var q = P { a: 2, on: false }; var r = P { 3, (1 < 2) }; var h: H; h.p.on = true; var l: bool = p.on; q.flip(); var m: bool = q.on && r.on; return p.on + q.on * 2 + r.on * 4 + h.p.on * 8 + l * 16 + m * 32 + G.on * 64 + p.is() * 128; }\nsyscall(60, main() % 256);\n'
exits a7 221 "A7: bool fns — returns, a recursive tail call, ! over a call, bool parameters, off the end is false, a bool element, methods" 'fn even(n): bool { if (n == 0) { return true; } if (n == 1) { return false; } return even(n - 2); }\nfn pos(x): bool { return x > 0; }\nfn neg(x): bool { return !pos(x); }\nfn both(a: bool, b: bool): bool { return a && b; }\nfn fall(x): bool { if (x > 5) { return true; } }\nfn pair(x): (i64, bool) { return (x, x > 2); }\nstruct P { a; }\nimpl P { fn on(self): bool { return self.a > 0; } fn put(self, v: bool): i64 { self.a = v; return 0; } }\nfn take(n): i64 { return n * 2; }\nfn main(): i64 { var p: P; p.a = 1; var r = 0; r = r + even(10) + pos(3) * 2 + neg(3) * 4 + both(true, 3 < 4) * 8 + fall(9) * 16 + fall(1) * 32; var a, b = pair(5); r = r + b * 64; var c: bool = p.on(); p.put(c); r = r + p.a * 128 + take(c); return r; }\nsyscall(60, main() % 256);\n'
exits a8 2 "A8: a bool at parameter ordinal 7 (a stack argument)" 'fn f7(a, b, c, d, e, g, ok: bool): i64 { return ok + a; }\nfn main(): i64 { return f7(1, 2, 3, 4, 5, 6, 2 > 1); }\nsyscall(60, main());\n'
exits a9 11 "A9: a captured bool is a bool" 'include "lib/alloc.cyr"\nfn main(): i64 { alloc_init(); var ok: bool = true; var t = |q| { var z: bool = ok; return z + q; }; return callptr(t, 10); }\nsyscall(60, main());\n'
exits a10 119 "A10: bool consts (top level, local, from !, a comparison, a bool const fn), in #assert, a case label, an enum value, a global" 'const T = true;\nconst F = !T;\nconst C = 3 < 4;\nconst fn neg(b: bool): bool { return !b; }\nconst fn pos(x): bool { return x > 0; }\nconst N = neg(C);\nconst P = pos(5) && T;\nenum E { EA = T; EB = P + 1; }\n#assert T\n#assert !F\nvar GB: bool = T;\nfn main(): i64 { const L = 2 > 1; var b: bool = T; var c: bool = L; var d: bool = F || C; var e: bool = N; var g: bool = P; var s = 0; switch (1) { case T: s = 1; default: s = 2; } return b + c * 2 + d * 4 + e * 8 + g * 16 + GB * 32 + s * 64 + EB * 128; }\nsyscall(60, main() % 256);\n'
exits a11 5 "A11: a bool local in a const fn drives its loop" 'const fn cnt(n): i64 { var ok: bool = n > 0; var k = 0; while (ok) { k = k + 1; ok = k < n; } return k; }\nconst K = cnt(5);\nsyscall(60, K);\n'
exits a12 13 "A12: a bool[N] list of true / false / (true) / a bool const" 'const T = true;\nvar A: bool[4] = {true, false, (true), T};\nfn main(): i64 { return load64(&A) + load64(&A + 8) * 2 + load64(&A + 16) * 4 + load64(&A + 24) * 8; }\nsyscall(60, main());\n'
exits a13 0 "A13: an #inline bool fn run off its end is false" 'var A = 0;\n#inline\nfn g(p): bool { A = 77; }\nfn main(): i64 { var b: bool = g(&A); return b; }\nsyscall(60, main());\n'
exits a14 0 "A14: an auto-inlined generic bool fn run off its end is false" 'var A = 0;\nfn g<T>(x: T): bool { A = 66; }\nfn main(): i64 { var d: bool = g(5); return d; }\nsyscall(60, main());\n'
exits a15 1 "A15: an operator's bool parameter takes a parenthesised comparison" 'struct P { a; }\nimpl P { fn add(self, b: bool): i64 { return b; } }\nfn main(): i64 { var p: P; p.a = 1; return p + (2 > 1); }\nsyscall(60, main());\n'
exits a16 3 "A16: a bool[N] list takes comparisons and !, evaluated (6.7.4: a list element is a const context)" 'const K = 2;\nvar A: bool[3] = {1 < 2, K == 3, !false};\nfn main(): i64 { return load64(&A) + load64(&A + 8) * 4 + load64(&A + 16) * 2; }\nsyscall(60, main());\n'
exits a5 0 "A5: a global after the first statement takes a comparison" 'var x = 1;\nsyscall(60, 0);\nvar G: bool = x > 0;\n'

# K — 6.7.15 (the user's decision D30 (a), 2026-10-18): a known `&f` callee's `: bool` result is a boolean value, as
# the direct call `isb()`'s is — `var b: bool = fncall0(&isb);`, `callptr(&isb)`, `b = fncall0(&isb);`, a wrap, a
# fncall1, `return` in a bool fn and a bool parameter compile; a callee held in a variable (6.7.11's D31) and a `: i64`
# callee stay "not a bool" (issues/archived/2026-10-17-known-callee-bool-result-not-a-bool.md; the run-time value is
# tests/tcyr/crossos/fncall_scalar_result.tcyr). Mutation: `_icall_scalar` without its `_BX_MARK` -> K1-K7 refused.
KH='include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/fnptr.cyr"\nfn isb(): bool { return true; }\nfn isb1(x): bool { return x > 2; }\n'
exits k1 7 "K1: var b: bool = fncall0(&isb) (the filed repro)" 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/fnptr.cyr"\nfn isb(): bool { return true; }\nfn main(): i64 {\n    var b: bool = fncall0(&isb);\n    var c: bool = isb();\n    if (b) { return 7; }\n    return 3;\n}\nsyscall(60, main());\n'
exits k2 1 "K2: var b: bool = callptr(&isb)" "$KH$M var b: bool = callptr(&isb); return b; }$E"
exits k3 1 "K3: b = fncall0(&isb)" "$KH$M var b: bool = false; b = fncall0(&isb); return b; }$E"
exits k4 1 "K4: = (fncall0(&isb))" "$KH$M var b: bool = (fncall0(&isb)); return b; }$E"
exits k5 1 "K5: = fncall1(&isb1, 3)" "$KH$M var b: bool = fncall1(&isb1, 3); return b; }$E"
exits k6 1 "K6: return fncall0(&isb) in a : bool fn" "${KH}fn rb(): bool { return fncall0(&isb); }\n$M return rb(); }$E"
exits k7 2 "K7: a bool parameter takes fncall0(&isb)" "${KH}fn tb(q: bool): i64 { return q * 2; }\n$M return tb(fncall0(&isb)); }$E"
refused k8 "$DI" "K8: var f = &isb; = fncall0(f) (a callee in a variable)" "$KH$M var f = &isb; var b: bool = fncall0(f); return b; }$E"
refused k9 "$DI" "K9: = fncall0(&isi) (an i64 callee)" "${KH}fn isi(): i64 { return 1; }\n$M var b: bool = fncall0(&isi); return b; }$E"
refused k10 "$DI" "K10: = fncall0(&isb) + 0 (arithmetic over it)" "$KH$M var b: bool = fncall0(&isb) + 0; return b; }$E"

# X — `--syntax-only` (cyrius lint's pre-pass) checks nothing: a sibling file's names are unknown there.
printf 'fn main(): i64 { var b: bool = sibling_fn(); var c: bool = SIB; return 0; }\nsyscall(60, main());\n' > "$T/x1.cyr"
"$CC" --syntax-only < "$T/x1.cyr" > /dev/null 2> "$T/x1.err" || true
if grep -q 'bool' "$T/x1.err"; then bad "X1: --syntax-only reported a bool write: $(grep -m1 bool "$T/x1.err")"; else ok "X1: --syntax-only reports no bool write"; fi

refused r1 "reserved keyword 'true'"  "R1: var true"  'var true = 1;\nsyscall(60, 1);\n'
refused r2 "reserved keyword 'false'" "R2: fn false" 'fn false(): i64 { return 0; }\nsyscall(60, 1);\n'

if [ "$fails" -ne 0 ]; then echo "FAIL: bool_checked — $fails row(s) red"; exit 1; fi
echo "PASS: bool_checked — every write into a bool takes a boolean value (W), every boolean producer runs and a bool reads as 0 / 1 (A), true / false are reserved (R)"
