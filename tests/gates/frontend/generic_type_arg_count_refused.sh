#!/bin/sh
# tests/gates/frontend/generic_type_arg_count_refused.sh — 6.7.16
#
# A TYPE-ARGUMENT LIST LONGER THAN ITS GENERIC DECLARES IS REFUSED, ONCE, AT THE FIRST EXTRA ARGUMENT. With
# `struct Box<T>`, `var b: Box<i64, i64>;` compiled (the filed repro exited 3), and so did `g<i32, Pt>(5)` on
# `fn g<T>` (exit 4): every type-argument reader took two arguments whatever the generic declared — a
# one-parameter generic's second into c1, which it dropped — and a third argument was left to the enclosing
# statement ("expected '=', got ','"). Each reader now reads the arguments its generic declares, refuses the
# first one past them — "'Box' takes 1 type argument, 2 given" (the user's D5, 2026-10-19) — and steps the
# rest of the list, so the line reads as if the extra arguments were deleted and nothing cascades. A
# lookahead or typer that reads the list ahead of its parse says nothing (the parse reports it); a body
# parsed per instance reports it once; `--syntax-only` (cyrius lint) says nothing, as 6.7.15's D6 refusal.
# 6.3.33 - 6.7.15, every target. Filed: docs/development/issues/2026-10-18-excess-type-arguments-to-generic-
# struct-accepted.md
#
#   R   the filed repros, verbatim: ta.cyr (a local) refused at 2:34, ta2.cyr (a parameter) at 3:25 — one line each
#   P   every struct position, one line each at the extra argument: `sizeof(Box<i64, i64>)`, a global, a
#       `: Box<i64, i64>` return, a `*Box<i64, i64>` local, `Box<i64, Pt>` (a local and its sizeof: two lines),
#       three arguments ("3 given"), a two-parameter struct given three, a nested list (`Box<Box<i64, i64>>`,
#       `Pair<Box<i64, i64>, i64>`), an extra argument that is itself generic (`Box<i64, Box<i64>>`, its `>>`;
#       `Box<i64, P<P<i64>>>`, its `>>>`), a struct literal head, a generic struct's field (three instances),
#       a late `*Later<i64, i64>` field, a Vec element, a trait member's parameter and a `*fn( .. )` parameter
#   F   every fn-call position: `g<i32, Pt>(5)` on `fn g<T>`, a method `p.m<i32, Pt>(5)` ('P.m'), the
#       struct-valued receives (retptr and register pair), a global's initializer, `g2<i32, i16, i8>` on
#       `fn g2<A, B>` ("2 type arguments, 3 given")
#   B   a generic body with two instances reports once
#   X   --syntax-only says nothing (rc 0)
#   E   `Box<i64,>` keeps its refusal of an empty argument ("a type argument is a type name, got '>'"); 6.8.6: one
#       before a `,` says that alone (E2-E7: `Box<,Pt>` said "'Box' takes 1 type argument, 2 given" beside it)
#   C   controls, unchanged: `Box<i64>`, `Pair<i32, Pt>`, `Box<Box<i64>>`, `Box<Box<Pt>>`, `g<i32>(5)` and
#       `sizeof(Pair<i64, Pt>)` build and exit 38 on x86_64, aarch64 (qemu), cx (cxvm) and PE (wine)
#   A   R1 and F1 refused with the same line by the aarch64, cx and PE compilers
#
# MUTATION (2026-10-20): CYCC = the lane's previous compiler (f201704a2, before the fix) -> RED 26: every R, P,
# F and B row and A [pe] (each builds, or P6 / P7 / F6 report the enclosing statement's errors instead); X, E,
# C and A [a64] / [cx] green (those two cross compilers are built from the tree's src).
# mutant: empty_argument_counted src/frontend/parse/fn/generic.cyr _ta_extra "said = 1; gk = 0;" => "said = 1;" -> "E2: "
# mutant: second_empty_said src/frontend/parse/fn/generic.cyr _ta_extra "if (said == 0) { _parse_one_type_arg(S); }" => "_parse_one_type_arg(S);" -> "E6: "
#
#   M   (6.7.17, the user's D7, 2026-10-22: "Refuse it by name") AN EXPLICIT TYPE-ARGUMENT CALL UNDER
#       CYRIUS_MONOMORPH=0: `g<i32>(3)` of a defined `fn g<T>` was "undefined function 'g'" (the explicit arm was
#       compiled only under monomorphization; as a statement "expected '=', got '<'" and two more; a generic method's
#       `p.m<i32>(1)` "'Pt.m' is not a generic method"). Now "explicit type arguments need monomorphization
#       (CYRIUS_MONOMORPH=0 turns it off)" at the `<`, once, the list stepped and the BASE call parsed, so nothing
#       cascades: M1 the filed repro verbatim under the flag (one line) and in the default build (exit 2); M2 the next
#       statement's own error still reported; M3 every position — a statement, `.n` on the result, a field store, an
#       element store, a `var` initializer, an argument, a return, a classic-for step, a generic method (an expression
#       and a statement), a forward `g<T>(x)` in a generic body, a struct type argument `g<Pt>(p)` (never the i64
#       base silently) — one line each; M4 a fn that is not generic keeps 6.7.16's words under the flag ("'nf' is not
#       a generic fn"; it was the same cascade); M5 comparisons `h(a < b)`, `nf(c > a)` keep their reading (exit 2);
#       MX --syntax-only says nothing, as 6.7.15's D6; A [a64] / [cx] / [pe] / [macho] M1. Issue row 5:
#       issues/archived/2026-10-21-generic-parameter-and-type-argument-lists-judged-by-position.md. Mutant (2026-10-22): the
#       compiler before (9444bd9a2) -> RED M1-M4, MX on m3a (lint's "expected '=', got '<'") and A [pe] / [macho] M1
#       (the undefined-fn line, the cascades).
#
#   S   (6.8.8) A LIST ONE SHORT IS NO ERROR: the second parameter is an i64, wherever the generic names it. `g<Z>(&z)` of
#       `fn g<U, V>(x: *U): *D2<U, V>` was refused at the DEFINITION, "unknown type 'V'". Each red assertion of
#       tests/tcyr/crossos/generic_short_type_list.tcyr is named; S0 is the filed program, a fn's and a method's.
# mutant: short_list_leaves_v_unbound src/frontend/parse/fn/generic.cyr _ta_rest_f "return 0 - 8; } }" => "return 0; } }" -> "S0 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=generic_type_arg_count_refused
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null
unset CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_BOUNDS
fails=0
skips=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

# one <name> <expected text> <what> [compiler-cmd]: refused (rc != 0) with EXACTLY one error line, which carries
# <expected text>.
one() {
    rc=0
    if [ $# -ge 4 ]; then sh -c "$4" < "$D/$1.cyr" > "$D/$1.bin" 2> "$D/$1.err" || rc=$?
    else "$CC" < "$D/$1.cyr" > "$D/$1.bin" 2> "$D/$1.err" || rc=$?; fi
    n=$(grep -c '^error' "$D/$1.err")
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif [ "$n" -ne 1 ]; then bad "$3: $n error lines, want 1: $(grep '^error' "$D/$1.err" | tr '\n' '|')"
    elif ! grep -qF -- "$2" "$D/$1.err"; then bad "$3: refused, but not with \"$2\": $(grep '^error' "$D/$1.err")"
    else ok "$3: $2"; fi
}
# lines <name> <count> <expected text> <what>: refused with <count> error lines, each carrying <expected text>.
lines() {
    rc=0
    "$CC" < "$D/$1.cyr" > "$D/$1.bin" 2> "$D/$1.err" || rc=$?
    n=$(grep -c '^error' "$D/$1.err")
    k=$(grep '^error' "$D/$1.err" | grep -cF -- "$3")
    if [ "$rc" -eq 0 ]; then bad "$4: BUILT (rc 0)"
    elif [ "$n" -ne "$2" ] || [ "$k" -ne "$2" ]; then bad "$4: $n error lines ($k with \"$3\"), want $2: $(grep '^error' "$D/$1.err" | tr '\n' '|')"
    else ok "$4: $2 x \"$3\""; fi
}

# ── S: a list one short ──────────────────────────────────────────────────────────────────────────────────────
cat > "$D/s0.cyr" <<'EOF'
struct Z { a: i32; b: i32; }
struct P { a: i64; b: i64; }
struct D2<A, B> { x: A; y: B; n: i64; }
var gb: i64 = 0;
fn g2<U, V>(x: *U): *D2<U, V> { return gb; }
fn g3<U, V>(x: *U): i64 { return sizeof(V); }
impl P { fn m3<U, V>(self, x: *U): i64 { return sizeof(V); } fn m4<U, V>(self, x: *U): *D2<U, V> { return gb; } }
fn main(): i64 {
 var z = Z { 3, 4 }; var o = P { 1, 2 }; var d = D2<Z, i64> { 1, 2, 3, 9 }; gb = &d;
 return g2<Z>(&z).n + o.m4<Z>(&z).n + g3<Z>(&z) + o.m3<Z>(&z);
}
var r = main();
syscall(60, r);
EOF
cp tests/tcyr/crossos/generic_short_type_list.tcyr "$D/s1.cyr"
for s in s0 s1; do
    rc=0; "$CC" < "$D/$s.cyr" > "$D/$s.bin" 2> "$D/$s.err" || rc=$?
    x="refused: $(grep -m1 '^error' "$D/$s.err" || true)"
    if [ "$rc" -eq 0 ]; then chmod +x "$D/$s.bin"; x=0; "$D/$s.bin" > "$D/$s.out" 2>&1 || x=$?; fi
    if [ "$s" = s0 ]; then if [ "$x" = 34 ]; then ok "S0 the filed calls: 9 + 9 + 8 + 8"; else bad "S0 the filed calls: $x, want 34"; fi
    elif [ "$x" = 0 ]; then ok "S1 $(grep ' passed' "$D/$s.out")"
    else bad "S1 $x: $({ grep 'FAIL' "$D/$s.out" 2> /dev/null || true; } | tr '\n' ' ')"; fi
done

# ── R: the filed repros, verbatim ────────────────────────────────────────────────────────────────────────────
cat > "$D/ta.cyr" <<'EOF'
struct Box<T> { v: T; n; }
fn main(): i64 { var b: Box<i64, i64>; b.n = 3; return b.n; }
syscall(60, main());
EOF
cat > "$D/ta2.cyr" <<'EOF'
struct R2 { a; b; }
struct Box<T> { v: T; n; }
fn g(x: R2, y: Box<i64, i64>): i64 { return x.a + y.n; }
fn main(): i64 { var r: R2; r.a = 1; r.b = 2; var b: Box<i64>; b.n = 3; return g(r, b); }
syscall(60, main());
EOF
one ta "2:34: 'Box' takes 1 type argument, 2 given" "R1: ta.cyr (a local)"
one ta2 "3:25: 'Box' takes 1 type argument, 2 given" "R2: ta2.cyr (a parameter)"

# ── P: every struct position ─────────────────────────────────────────────────────────────────────────────────
BX='struct Box<T> { v: T; n; }'
printf '%s\nfn main(): i64 { return sizeof(Box<i64, i64>); }\n' "$BX" > "$D/p1.cyr"
one p1 "2:41: 'Box' takes 1 type argument, 2 given" "P1: sizeof(Box<i64, i64>)"
printf '%s\nvar G: Box<i64, i64> = 0;\nfn main(): i64 { return 4; }\n' "$BX" > "$D/p2.cyr"
one p2 "2:17: 'Box' takes 1 type argument, 2 given" "P2: a global"
printf '%s\nfn mk(): Box<i64, i64> { var b: Box<i64>; b.n = 6; return b; }\nfn main(): i64 { var b: Box<i64> = mk(); return b.n; }\n' "$BX" > "$D/p3.cyr"
one p3 "2:19: 'Box' takes 1 type argument, 2 given" "P3: a : Box<i64, i64> return"
printf '%s\nfn main(): i64 { var b: Box<i64>; b.n = 7; var p: *Box<i64, i64> = &b; return p.n; }\n' "$BX" > "$D/p4.cyr"
one p4 "2:61: 'Box' takes 1 type argument, 2 given" "P4: a *Box<i64, i64> local"
printf 'struct Pt { x; y; }\n%s\nfn main(): i64 { var b: Box<i64, Pt>; b.n = 8; return b.n + sizeof(Box<i64, Pt>); }\n' "$BX" > "$D/p5.cyr"
lines p5 2 "'Box' takes 1 type argument, 2 given" "P5: Box<i64, Pt>, a local and its sizeof"
printf '%s\nfn main(): i64 { var b: Box<i64, i64, i64>; b.n = 3; return b.n; }\n' "$BX" > "$D/p6.cyr"
one p6 "2:34: 'Box' takes 1 type argument, 3 given" "P6: three arguments"
printf 'struct Pair<A, B> { a: A; b: B; }\nfn main(): i64 { var p: Pair<i64, i64, i32>; p.b = 3; return p.b; }\n' > "$D/p7.cyr"
one p7 "2:40: 'Pair' takes 2 type arguments, 3 given" "P7: a two-parameter struct given three"
printf 'struct Pair<A, B> { a: A; b: B; }\n%s\nfn main(): i64 { var b: Box<Box<i64, i64>>; var c: Pair<Box<i64, i64>, i64>; b.n = 3; c.b = 2; return b.n + c.b; }\n' "$BX" > "$D/p8.cyr"
lines p8 2 "'Box' takes 1 type argument, 2 given" "P8: nested lists (Box<Box<..>>, Pair<Box<..>, i64>)"
printf 'struct P<T> { v: T; }\n%s\nfn main(): i64 { var d: Box<i64, Box<i64>>; var e: Box<i64, P<P<i64>>>; d.n = 4; e.n = 5; return d.n + e.n; }\n' "$BX" > "$D/p9.cyr"
lines p9 2 "'Box' takes 1 type argument, 2 given" "P9: a generic extra argument (its >> / >>> close kept)"
printf '%s\nfn main(): i64 { var b = Box<i64, i64> { 1, 5 }; return b.n; }\n' "$BX" > "$D/p10.cyr"
one p10 "2:35: 'Box' takes 1 type argument, 2 given" "P10: a struct literal head"
printf '%s\nstruct W<T> { b: Box<T, i64>; m; }\nfn main(): i64 { var a: W<i32>; var c: W<i64>; var d: W<i16>; a.m = 1; c.m = 2; return a.m + c.m; }\n' "$BX" > "$D/p11.cyr"
one p11 "2:25: 'Box' takes 1 type argument, 2 given" "P11: a generic struct's field, three instances"
printf 'struct A { p: *Later<i64, i64>; n; }\nstruct Later<T> { v: T; n; }\nfn main(): i64 { var a: A; a.n = 3; return a.n; }\n' > "$D/p12.cyr"
one p12 "1:27: 'Later' takes 1 type argument, 2 given" "P12: a late *Later<i64, i64> field"
printf 'include "lib/vec.cyr"\n%s\nfn main(): i64 { var w: Vec<Box<i64, i64>> = 0; return 5; }\n' "$BX" > "$D/p13.cyr"
one p13 "3:38: 'Box' takes 1 type argument, 2 given" "P13: a Vec element"
printf '%s\ntrait T1 { fn a(self, b: Box<i64, i64>): i64; }\nfn main(): i64 { return 5; }\n' "$BX" > "$D/p14.cyr"
one p14 "2:35: 'Box' takes 1 type argument, 2 given" "P14: a trait member's parameter"
printf '%s\nfn f(cb: *fn(Box<i64, i64>): i64): i64 { return 5; }\nfn main(): i64 { return f(0); }\n' "$BX" > "$D/p15.cyr"
one p15 "2:23: 'Box' takes 1 type argument, 2 given" "P15: a *fn( .. ) parameter"

# ── F: every fn-call position ────────────────────────────────────────────────────────────────────────────────
cat > "$D/f1.cyr" <<'EOF'
struct Pt { x; y; }
fn g<T>(a: T): i64 { return sizeof(T); }
fn main(): i64 { return g<i32, Pt>(5); }
syscall(60, main());
EOF
one f1 "3:32: 'g' takes 1 type argument, 2 given" "F1: g<i32, Pt>(5) on fn g<T>"
cat > "$D/f2.cyr" <<'EOF'
struct Pt { x; y; }
struct P { a; }
impl P { fn m<T>(self, v: T): i64 { return sizeof(T); } }
fn main(): i64 { var p: P; p.a = 1; return p.m<i32, Pt>(5); }
EOF
one f2 "4:53: 'P.m' takes 1 type argument, 2 given" "F2: a method p.m<i32, Pt>(5)"
cat > "$D/f3.cyr" <<'EOF'
struct Pt { x; y; z; }
fn mk<T>(x: T): Pt { var p: Pt; p.x = sizeof(T); p.y = 2; p.z = 3; return p; }
fn main(): i64 { var q: Pt = mk<i32, Pt>(5); return q.x; }
EOF
one f3 "3:38: 'mk' takes 1 type argument, 2 given" "F3: a retptr struct receive"
sed 's/struct Pt { x; y; z; }/struct Pt { x; y; }/; s/ p.z = 3;//' "$D/f3.cyr" > "$D/f4.cyr"
one f4 "3:38: 'mk' takes 1 type argument, 2 given" "F4: a register-pair struct receive"
printf 'struct Pt { x; y; }\nfn g<T>(a: T): i64 { return sizeof(T); }\nvar G = g<i32, Pt>(5);\nfn main(): i64 { return G; }\n' > "$D/f5.cyr"
one f5 "3:16: 'g' takes 1 type argument, 2 given" "F5: a global's initializer"
printf 'fn g2<A, B>(a: A, b: B): i64 { return sizeof(B); }\nfn main(): i64 { return g2<i32, i16, i8>(1, 2); }\n' > "$D/f6.cyr"
one f6 "2:38: 'g2' takes 2 type arguments, 3 given" "F6: g2<i32, i16, i8> on fn g2<A, B>"

# ── B: a generic body, two instances ─────────────────────────────────────────────────────────────────────────
printf '%s\nfn g<T>(x: T): i64 { var b: Box<T, i64>; b.n = 2; return b.n; }\nfn main(): i64 { return g(1) + g<i32>(2); }\n' "$BX" > "$D/b1.cyr"
one b1 "2:36: 'Box' takes 1 type argument, 2 given" "B1: a generic body with two instances"

# ── X: --syntax-only ─────────────────────────────────────────────────────────────────────────────────────────
rc=0; "$CC" --syntax-only < "$D/ta.cyr" > /dev/null 2> "$D/x.err" || rc=$?
if [ "$rc" -eq 0 ] && ! grep -q '^error' "$D/x.err"; then ok "X: --syntax-only says nothing"
else bad "X: --syntax-only rc $rc: $(grep '^error' "$D/x.err" | head -1)"; fi

# ── E: an empty argument keeps its refusal ───────────────────────────────────────────────────────────────────
printf '%s\nfn main(): i64 { var b: Box<i64,>; b.n = 3; return b.n; }\n' "$BX" > "$D/e1.cyr"
one e1 "2:33: a type argument is a type name, got '>'" "E1: Box<i64,>"
emp() {   # <name> <line:col> <the token> <the list and its use>: the empty argument is the one error
    printf 'struct Pt { x; y; }\n%s\nstruct Pair<A, B> { a: A; b: B; }\nfn g<T>(x: T): i64 { return x; }\nfn main(): i64 { %s return 3; }\n' "$BX" "$4" > "$D/$1.cyr"
    one "$1" "$2: a type argument is a type name, got '$3'" "$(echo "$1" | tr e E): $4"
}
emp e2 5:29 , 'var b: Box<,Pt>;'
emp e3 5:33 , 'var b: Pair<Pt,,Pt>;'
emp e4 5:20 , 'g<,Pt>(1);'
emp e5 5:33 , 'var b: Box<Box<,Pt>>;'
emp e6 5:29 , 'var b: Box<,>;'
emp e7 5:33 , 'var b: Pair<Pt,,>;'

# ── C: controls, every leg ───────────────────────────────────────────────────────────────────────────────────
cat > "$D/c.cyr" <<'EOF'
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct Pair<A, B> { a: A; b: B; }
fn g<T>(x: T): i64 { return sizeof(T); }
fn main(): i64 {
    var b: Box<i64>; b.n = 1;
    var p: Pair<i32, Pt>; p.a = 2;
    var bb: Box<Box<i64>>; bb.n = 3;
    var bp: Box<Box<Pt>>; bp.n = 4;
    return b.n + p.a + bb.n + bp.n + g<i32>(5) + sizeof(Pair<i64, Pt>);
}
syscall(60, main());
EOF
A64=""; CXCC=""; WINE=0
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then
        chmod +x "$D/cc_a64"; A64="$D/cc_a64"
    else bad "aarch64: src/main_aarch64.cyr did not build"; fi
else echo "  SKIP: aarch64 legs (qemu-aarch64 not installed)"; skips=$((skips + 1)); fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] \
   && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then
    chmod +x "$D/cc_cx" "$D/cxvm"; CXCC="$D/cc_cx"
else bad "cx: src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP: PE legs (wine not installed)"; skips=$((skips + 1)); fi
crun() {   # <leg>: build c.cyr for <leg> and run it; RC = its exit (-1 = no build)
    RC=-1
    case "$1" in
        x86) "$CC" < "$D/c.cyr" > "$D/c_$1" 2> /dev/null || return 0 ;;
        a64) "$A64" < "$D/c.cyr" > "$D/c_$1" 2> /dev/null || return 0 ;;
        cx)  "$CXCC" < "$D/c.cyr" > "$D/c_$1" 2> /dev/null || return 0 ;;
        pe)  CYRIUS_TARGET_WIN=1 "$CC" < "$D/c.cyr" > "$D/c_$1.exe" 2> /dev/null || return 0 ;;
    esac
    RC=0
    case "$1" in
        x86) chmod +x "$D/c_$1"; timeout 60 "$D/c_$1" > /dev/null 2>&1 || RC=$? ;;
        a64) chmod +x "$D/c_$1"; timeout 300 qemu-aarch64 "$D/c_$1" > /dev/null 2>&1 || RC=$? ;;
        cx)  timeout 300 "$D/cxvm" < "$D/c_$1" > /dev/null 2>&1 || RC=$? ;;
        pe)  (cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$D/c_$1.exe" > /dev/null 2>&1) || RC=$? ;;
    esac
}
LEGS="x86"
[ -n "$A64" ] && LEGS="$LEGS a64"
[ -n "$CXCC" ] && LEGS="$LEGS cx"
[ "$WINE" = 1 ] && LEGS="$LEGS pe"
for L in $LEGS; do
    crun "$L"
    if [ "$RC" -eq 38 ]; then ok "C [$L]: the controls exit 38"; else bad "C [$L]: exit $RC, want 38"; fi
done

# ── M: an explicit type-argument call under CYRIUS_MONOMORPH=0 (6.7.17, the user's D7) ─────────────────────────
NM="explicit type arguments need monomorphization (CYRIUS_MONOMORPH=0 turns it off)"
M0="CYRIUS_MONOMORPH=0 $CC"
cat > "$D/m1.cyr" <<'EOF'
fn g<T>(x: T): i64 { return 1; }
fn main(): i64 { return g(1) + g<i32>(3); }
syscall(60, main());
EOF
one m1 "2:33: $NM" "M1 [mono0]: the filed repro verbatim (it was \"undefined function 'g'\")" "$M0"
rc=0; "$CC" < "$D/m1.cyr" > "$D/m1d.bin" 2> "$D/m1d.err" || rc=$?
if [ "$rc" -ne 0 ]; then bad "M1 [default]: rc $rc: $(grep '^error' "$D/m1d.err" | head -1)"
else chmod +x "$D/m1d.bin"; got=0; "$D/m1d.bin" || got=$?
    if [ "$got" -eq 2 ]; then ok "M1 [default]: unchanged, exit 2"; else bad "M1 [default]: exit $got, want 2"; fi
fi
printf 'struct Pt { x; y; }\nfn g<T>(x: T): i64 { return sizeof(T); }\nfn main(): i64 { var p: Pt; var a = g<Pt>(p); var b = 1 2; return a; }\nsyscall(60, main());\n' > "$D/m2.cyr"
rc=0; CYRIUS_MONOMORPH=0 "$CC" < "$D/m2.cyr" > /dev/null 2> "$D/m2.err" || rc=$?
got=$(grep '^error' "$D/m2.err" | sed 's/^error:<source>://' | tr '\n' '|')
if [ "$rc" -ne 0 ] && [ "$got" = "3:38: $NM|3:57: expected ';', got number 2|" ]; then ok "M2 [mono0]: g<Pt>(p) refused, and the next statement's own error"
else bad "M2 [mono0]: rc $rc: $got"; fi
MH='struct Pt { x; y; }
struct H { n; m; }
var GHB[16];
fn g<T>(x: T): i64 { return 1; }
fn gp<T>(x: T): *H { return &GHB; }
fn ga<T>(x: T): *i64 { return &GHB; }
impl Pt { fn m<V>(self, k: V): i64 { return self.y + k; } }
fn h(a): i64 { return a; }
fn nf(a): i64 { return a; }'
mm() { printf '%s\n%s\nsyscall(60, main());\n' "$MH" "$2" > "$D/$1.cyr"; }
mm m3a 'fn main(): i64 { g<i32>(3); return 2; }'
one m3a "10:19: $NM" "M3a [mono0]: a statement (it was \"expected '=', got '<'\" + 2)" "$M0"
mm m3b 'fn main(): i64 { return gp<i32>(3).n + 2; }'
one m3b "10:27: $NM" "M3b [mono0]: .n on the result" "$M0"
mm m3c 'fn main(): i64 { gp<i32>(3).n = 5; return 1; }'
one m3c "10:20: $NM" "M3c [mono0]: a field store through the result" "$M0"
mm m3d 'fn main(): i64 { ga<i32>(3)[0] = 5; return 1; }'
one m3d "10:20: $NM" "M3d [mono0]: an element store through the result" "$M0"
mm m3e 'fn main(): i64 { var r = g<i32>(3); return r; }'
one m3e "10:27: $NM" "M3e [mono0]: a var initializer" "$M0"
mm m3f 'fn main(): i64 { return h(g<i8>(2)); }'
one m3f "10:28: $NM" "M3f [mono0]: an argument" "$M0"
mm m3g 'fn k(): i64 { return g<i32>(3); }
fn main(): i64 { return k(); }'
one m3g "10:23: $NM" "M3g [mono0]: a return" "$M0"
mm m3h 'fn main(): i64 { var i = 0; for (i = 0; i < 1; ga<i32>(3)[0] = 5) { i = 1; } return 1; }'
one m3h "10:50: $NM" "M3h [mono0]: a classic-for step" "$M0"
mm m3i 'fn main(): i64 { var p: Pt; p.y = 1; return p.m<i32>(1); }'
one m3i "10:48: $NM" "M3i [mono0]: a generic method (it was \"'Pt.m' is not a generic method\")" "$M0"
mm m3j 'fn main(): i64 { var p: Pt; p.y = 1; p.m<i32>(1); return 4; }'
one m3j "10:41: $NM" "M3j [mono0]: a generic method as a statement" "$M0"
mm m3k 'fn fw<T>(x: T): i64 { return g<T>(x); }
fn main(): i64 { return fw(1); }'
one m3k "10:31: $NM" "M3k [mono0]: a forward g<T>(x) in a generic body" "$M0"
mm m4 'fn main(): i64 { return nf<i64>(6); }'
one m4 "10:25: 'nf' is not a generic fn: it takes no type arguments" "M4 [mono0]: a fn that is not generic keeps 6.7.16's words (it cascaded)" "$M0"
mm m5 'fn main(): i64 { var a = 1; var b = 2; var c = 3; return h(a < b) + nf(c > a); }'
rc=0; CYRIUS_MONOMORPH=0 "$CC" < "$D/m5.cyr" > "$D/m5.bin" 2> "$D/m5.err" || rc=$?
if [ "$rc" -ne 0 ]; then bad "M5 [mono0]: rc $rc: $(grep '^error' "$D/m5.err" | head -1)"
else chmod +x "$D/m5.bin"; got=0; "$D/m5.bin" || got=$?
    if [ "$got" -eq 2 ]; then ok "M5 [mono0]: comparisons keep their reading (exit 2)"; else bad "M5 [mono0]: exit $got, want 2"; fi
fi
for x in m1 m3a m3i; do
    rc=0; CYRIUS_MONOMORPH=0 "$CC" --syntax-only < "$D/$x.cyr" > /dev/null 2> "$D/$x.so" || rc=$?
    if [ "$rc" -eq 0 ] && [ "$(grep -c '^error' "$D/$x.so")" -eq 0 ]; then ok "MX [mono0]: --syntax-only on $x is silent"
    else bad "MX [mono0]: --syntax-only on $x: rc $rc: $(grep '^error' "$D/$x.so" | tr '\n' '|')"; fi
done

# ── A: the refusal from every cross compiler ─────────────────────────────────────────────────────────────────
if [ -n "$A64" ]; then
    one ta "2:34: 'Box' takes 1 type argument, 2 given" "A [a64]: R1" "$A64"
    one f1 "3:32: 'g' takes 1 type argument, 2 given" "A [a64]: F1" "$A64"
fi
if [ -n "$CXCC" ]; then
    one ta "2:34: 'Box' takes 1 type argument, 2 given" "A [cx]: R1" "$CXCC"
    one f1 "3:32: 'g' takes 1 type argument, 2 given" "A [cx]: F1" "$CXCC"
fi
one ta "2:34: 'Box' takes 1 type argument, 2 given" "A [pe]: R1" "CYRIUS_TARGET_WIN=1 $CC"
one f1 "3:32: 'g' takes 1 type argument, 2 given" "A [pe]: F1" "CYRIUS_TARGET_WIN=1 $CC"
[ -n "$A64" ] && one m1 "2:33: $NM" "A [a64]: M1" "CYRIUS_MONOMORPH=0 $A64"
[ -n "$CXCC" ] && one m1 "2:33: $NM" "A [cx]: M1" "CYRIUS_MONOMORPH=0 $CXCC"
one m1 "2:33: $NM" "A [pe]: M1" "CYRIUS_MONOMORPH=0 CYRIUS_TARGET_WIN=1 $CC"
one m1 "2:33: $NM" "A [macho]: M1" "CYRIUS_MONOMORPH=0 CYRIUS_MACHO=1 $CC"

if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails row(s) red"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — a type-argument list longer than its generic declares is refused once, at the first extra argument (the user's D5): the filed repros (R), every struct position (P) and fn-call position (F), a generic body once (B), silent under --syntax-only (X), an empty argument alone (E), an explicit call under CYRIUS_MONOMORPH=0 refused by name (M, 6.7.17's D7), the controls on x86_64 / aarch64 / cx / PE (C) and the refusal from every cross compiler (A)"
exit 0
