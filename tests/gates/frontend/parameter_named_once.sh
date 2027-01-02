#!/bin/sh
# Gate: a parameter list names each parameter once: a fn's, a method's, a closure's and a trait member's (the user's D6
# of 6.8.4, 2026-12-25; row 5 of docs/development/issues/archived/2026-12-24-six-shapes-wait-for-a-language-answer.md).
#
# THE DEFECT. `fn f(y, y)`, `|y, y|` and `fn m(self, self)` compiled with no message and the last one was read, where a
# second `var y` in the body is `duplicate variable`. With two types the check of a value read the first one's and the
# code the last one's. `f(y: 1, y: 2)` was refused, so no call could name such a fn's parameters.
#
# ROWS (each program's exit status and every error and warning line it gets)
#   F  the filed programs
#   N  each kind of fn: typed, more than two, `_`, a default, `...`, vectors and structs by value, on the stack, const,
#      #inline, async, uncalled, in a module, in a block, defined twice
#   M  a method: untyped and typed self, an impl of a trait, a generic one
#   T  a trait member: required, a default no impl inherits, one that two impls inherit
#   G  a generic: never called, called at two types, called above its definition. Its type parameters are not asked
#   C  a closure: a block body, an argument, at top level, in a closure, in a generic called or never called
#   A  what stands beside the refusal keeps its own error, and a name refused already is not refused again
#   X  under --syntax-only (what `cyrius lint` runs) and CYRIUS_MONOMORPH=0
#   K  still allowed: one name in two lists, a closure's over its fn's, types written twice, names that only begin alike
# Each runs on every target this box can run and is compiled for the two Macs.
#
# mutant: fn_unasked src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL " { _pl_dup(S, pnoff, fi, _defstart_ti + 1); }" => " { }" -> "F1 "
# mutant: closure_unasked src/frontend/parse/expr/factor.cyr _pf_closure " { _pl_dup(S, cpnoff, 0 - 1, 0 - 1); }" => " { }" -> "F2 "
# mutant: trait_unasked src/frontend/parse/fn/traits.cyr _trs_pname "_pl_dup_say(S, noff, 0 - 1);" => "" -> "T1 "
# mutant: trait_list_not_emptied src/frontend/parse/fn/traits.cyr _trs_params "vec_truncate(_trs_pv, 0);" => "" -> "K6 "
# mutant: reserved_said_twice src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "if (_RSV_INTRINSIC_DECL(S, pnoff, GTI(S), 0) == 0) {" => "_RSV_INTRINSIC_DECL(S, pnoff, GTI(S), 0); {" -> "A4 "
# mutant: closure_reserved_said_twice src/frontend/parse/expr/factor.cyr _pf_closure "if (_RSV_INTRINSIC_DECL(S, cpnoff, GTI(S), 0) == 0) {" => "_RSV_INTRINSIC_DECL(S, cpnoff, GTI(S), 0); {" -> "A5 "
# mutant: said_at_an_instance src/frontend/parse/fn/call_named.cyr _pl_dup "if (fi >= 0 && _inst_name != 0) { return 0; }" => "" -> "G3 "
# mutant: async_body_name src/frontend/parse/fn/call_named.cyr _pl_dup_fn "if (_fn_async_impl(S, fi) == 1) { return TOKVAL(S, nti); }" => "" -> "N14 "
# mutant: once_per_impl src/frontend/parse/fn/call_named.cyr _pl_dup_say "if (_tn_once(S, GTI(S)) == 0) { return 0; }" => "" -> "T4 "
# mutant: latch_kept src/frontend/parse/fn/call_named.cyr _pl_dup_say "    _panic = 0;\n" => "" -> "N3 "
# mutant: never_called_body_silent src/frontend/parse/fn/call_named.cyr _pl_dup_say "_unp_syn = 1;" => "" -> "C11 "
set -u
G=parameter_named_once
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-unset})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "${T:?}"' EXIT
mkdir -p "$T/cc" "$T/w"
cp -R "$ROOT/lib" "$T/w/lib" || { echo "FAIL: $G: no copy of lib/"; exit 1; }
cd "$T/w" || exit 1

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
done

# line <a wanted line, short>: `L:C name/fn` a fn's parameter, `L:C name` a closure's or a trait member's; `error:..` and
# `warning:..` are whole.
line() {
    case $1 in error:* | warning:*) printf '%s\n' "$1"; return 0 ;; esac
    k=${1#* }
    case $k in
        */*) printf "error:<source>:%s: parameter '%s' is declared twice in '%s'\n" "${1%% *}" "${k%%/*}" "${k#*/}" ;;
        *) printf "error:<source>:%s: parameter '%s' is declared twice\n" "${1%% *}" "$k" ;;
    esac
}
RENV=A=1    # what the next rows' compiles run under
RFLAG=
RBACK=      # the one backend they are for, or every one
# row <id> <what> <exit status, or no: refused> <the lines wanted, | between, `-` none> <source>
row() {
    printf '%b' "$5" > p.cyr
    : > want
    if [ "$4" != - ]; then printf '%s\n' "$4" | tr '|' '\n' | while IFS= read -r l; do line "$l"; done > want; fi
    for d in $LEGS; do
        [ -z "$RBACK" ] || [ "$(drv "$d" backend)" = "$RBACK" ] || continue
        leg=$(drv "$d" label)
        rc=0
        env "$RENV" timeout 60 "$T/cc/$d.emit" $RFLAG < p.cyr > "p.$leg" 2> err || rc=$?
        DRV_IMAGE=0   # 0 with a row that is to run: its target has not got an emitter the program needs yet
        if [ "$3" != no ]; then drv_wrote "$d" "$rc" "p.$leg" err "$1 ($leg): $2" || DRV_IMAGE=1; fi
        grep -aE '^(error|warning):' err > got || true
        if ! cmp -s got want; then bad "$1 ($leg): $2: rc $rc, said: $(cut -c1-140 got | head -4 | tr '\n' '|')"; continue; fi
        if [ "$3" = no ]; then
            if [ "$rc" = 0 ] || [ -s "p.$leg" ]; then bad "$1 ($leg): $2: BUILT"; else ok "$1 ($leg): $2: refused"; fi
            continue
        fi
        [ "$DRV_IMAGE" = 1 ] || continue
        if [ "$rc" != 0 ] || [ ! -s "p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/w/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
        rm -f "p.$leg.exe"
    done
}
S='struct S { a: i64; }\n'
P='struct P { a: i64; b: i64; c: i64; }\n'
U='syscall(60, 1);\n'
MR='syscall(60, m());\n'

echo "F. the filed programs"
row F1 "a fn" no "1:9 y/f" 'fn f(y, y): i64 { return y; }\nsyscall(60, f(1, 2));\n'
row F2 "a closure" no "1:27 y" "fn m(): i64 { var c = |y, y| y; return callptr(c, 1, 2); }\n$MR"
row F3 "a method" no "2:21 self/S.m" "${S}impl S { fn m(self, self): i64 { return 6; } }\nfn g(): i64 { var s = S { 3 }; return s.m(s); }\nsyscall(60, g());\n"

echo "N. each kind of fn"
row N1 "typed" no "1:14 y/f" 'fn f(y: i64, y: i64): i64 { return y; }\nsyscall(60, f(1, 2));\n'
row N2 "one apart" no "1:12 y/f" 'fn f(y, z, y): i64 { return y; }\nsyscall(60, f(1, 2, 3));\n'
row N3 "three of one name: each one past the first" no "1:9 y/f|1:12 y/f" "fn f(y, y, y): i64 { return 1; }\n$U"
row N4 "two pairs" no "1:12 a/f|1:15 b/f" "fn f(a, b, a, b): i64 { return 1; }\n$U"
row N5 "_ is a name" no "1:9 _/f" "fn f(_, _): i64 { return 4; }\n$U"
row N6 "... with types" no "1:14 _/f" "fn f(_: i64, _: i64): i64 { return 4; }\n$U"
row N7 "one with a default" no "1:9 y/f" 'fn f(y, y = 3): i64 { return y; }\nsyscall(60, f(1));\n'
row N8 "before a ..." no "1:9 a/f" "fn f(a, a, ...): i64 { return a; }\n$U"
row N9 "a vector, then a word" no "1:24 y/f" "fn f(y: f64v2, w: i64, y): i64 { return w; }\n$U"
row N10 "structs by value" no "2:18 y/f" "${P}fn f(y: P, z: P, y: P): i64 { return 1; }\n$U"
row N11 "a struct and a word, the last one read" no "2:14 y/f" "${P}fn f(y: i64, y: P): i64 { return y.b; }\n$U"
row N12 "the eighth over the sixth" no "1:27 y/f" 'fn f(a, b, c, d, e, y, g, y): i64 { return y; }\nsyscall(60, f(1, 2, 3, 4, 5, 6, 7, 8));\n'
row N13 "a const fn" no "1:15 y/f" 'const fn f(y, y): i64 { return y; }\nconst K = f(1, 2);\nsyscall(60, K);\n'
RENV=CYRIUS_ASYNC=1
AS='include "lib/alloc.cyr"\ninclude "lib/fnptr.cyr"\ninclude "lib/async.cyr"\nasync fn h(a): i64 { return a; }\n'
row N14 "an async fn" no "5:15 y/f" "${AS}async fn f(y, y): i64 { return y; }\n$U"
RBACK=x86   # an await in the body is refused by the other backends: a second error of its own
row N15 "... that awaits" no "5:18 y/f" "${AS}async fn f(y, z, y): i64 { var r = await h(y); return r; }\n$U"
RBACK=
RENV=A=1
row N16 "an #inline fn" no "2:9 y/f" '#inline\nfn f(y, y): i64 { return y + 1; }\nsyscall(60, f(1, 2));\n'
row N17 "a fn nothing calls" no "1:9 y/f" 'fn f(y, y): i64 { return y; }\nsyscall(60, 0);\n'
row N18 "in a module" no "2:9 y/f" "mod app;\nfn f(y, y): i64 { return y; }\n$U"
row N19 "in a top-level block" no "2:23 y/f" 'var q = 1; q = 2;\nif (q == 2) { fn f(y, y): i64 { return y; } q = f(1, 2); }\nsyscall(60, q);\n'
row N20 "a list on several lines" no "4:3 alpha/f" "fn f(\n  alpha: i64,\n  beta: i64,\n  alpha: i64\n): i64 { return alpha; }\n$U"
row N21 "names longer than a word" no "1:34 abcdefghijkl/f" "fn f(abcdefghijkl, abcdefghijkm, abcdefghijkl): i64 { return 1; }\n$U"
row N22 "an operator's fn" no "2:16 a/S_add" "${S}fn S_add(a: S, a: S): i64 { return 1; }\n$U"
row N23 "both definitions of one fn" no "1:9 y/f|warning:<source>:2:1: duplicate fn 'f' (last definition wins; first defined in <source>)|2:9 y/f" "fn f(y, y): i64 { return 1; }\nfn f(y, y): i64 { return 2; }\n$U"

echo "M. a method"
row M1 "two past self" no "2:24 k/S.m" "${S}impl S { fn m(self, k, k): i64 { return k; } }\n$U"
row M2 "self, then a typed self" no "2:21 self/S.m" "${S}impl S { fn m(self, self: i64): i64 { return self; } }\n$U"
row M3 "a trait's, in its impl" no "3:30 k/S.m" "trait T { fn m(self, a, b): i64; }\n${S}impl T for S { fn m(self, k, k): i64 { return k; } }\n$U"
row M4 "a generic one, called at two types" no "2:31 x/S.gm" "${S}impl S { fn gm<U>(self, x: U, x: U): i64 { return 1; } }\nfn g(): i64 { var s = S { 1 }; return s.gm<i32>(1, 2) + s.gm<i64>(1, 2); }\nsyscall(60, g());\n"
row M5 "self twice in a fn that is no method" no "1:12 self/m" "fn m(self, self): i64 { return self; }\n$U"

echo "T. a trait member"
row T1 "a required one" no "1:25 k" "trait T { fn m(self, k, k): i64; }\n$U"
row T2 "a default no impl inherits" no "1:25 k" "trait T { fn m(self, k, k): i64 { return k; } }\n${S}impl T for S { fn m(self, a, b): i64 { return a; } }\n$U"
row T3 "a trait no type implements" no "1:22 self" "trait T { fn m(self, self): i64 { return 1; } }\n$U"
row T4 "a default two impls inherit: once" no "1:25 k/S.m" "trait T { fn m(self, k, k): i64 { return k; } }\n${S}struct U { a: i64; }\nimpl T for S { }\nfn mid(a): i64 { return callptr(|x| x, a); }\nimpl T for U { }\n$U"
row T5 "past a fn pointer's and a tuple's types" no "1:60 k" "trait T { fn m(self, k: *fn(i64, i64): i64, j: (i64, i64), k: i64): i64; }\n$U"
row T6 "three, in the second member" no "1:48 k|1:51 k" "trait T { fn m(self, k): i64; fn n(self, j, k, k, k): i64; }\n$U"

echo "G. a generic"
row G1 "never called" no "1:15 y/f" "fn f<T>(y: T, y: T): i64 { return 1; }\n$U"
row G2 "called at two types" no "1:15 y/f" 'fn f<T>(y: T, y: T): i64 { return 1; }\nsyscall(60, f<i64>(1, 2) + f<i32>(1, 2));\n'
row G3 "... above its definition" no "2:15 y/f" 'fn g(): i64 { return f<i32>(1, 2) + f<i64>(1, 2); }\nfn f<T>(y: T, y: T): i64 { return 1; }\nsyscall(60, g());\n'
row G4 "at two structs" no "3:15 y/f" "${S}${P}fn f<T>(y: T, y: T): i64 { return 1; }\nfn g(): i64 { var s = S { 1 }; var p = P { 1, 2, 3 }; return f(s, s) + f(p, p); }\nsyscall(60, g());\n"
row G5 "two type parameters of one name are no parameters" 3 - 'fn f<T, T>(y: T): i64 { return y; }\nsyscall(60, f(3));\n'

echo "C. a closure"
row C1 "a block body" no "1:27 y" "fn m(): i64 { var c = |y, y| { return y; }; return callptr(c, 1, 2); }\n$MR"
row C2 "_ is a name" no "1:27 _" "fn m(): i64 { var c = |_, _| 4; return callptr(c, 1, 2); }\n$MR"
row C3 "three of one name" no "1:27 y|1:30 y" "fn m(): i64 { var c = |y, y, y| 1; return callptr(c, 1, 2, 3); }\n$MR"
row C4 "an argument" no "2:19 y" 'fn h(c): i64 { return callptr(c, 1, 2); }\nsyscall(60, h(|y, y| y));\n'
row C5 "at top level, before and after the first statement" no "1:13 y|3:13 z" "var c = |y, y| y;\nvar q = 1; q = 2;\nvar d = |z, z| z;\n$U"
row C6 "in a closure" no "1:41 b" "fn f(): i64 { var c = |a| { var d = |b, b| b; return callptr(d, 1, 2); }; return callptr(c, 1); }\nsyscall(60, f());\n"
row C7 "in a generic nothing calls" no "1:34 y" "fn f<T>(z: T): i64 { var c = |y, y| y; return callptr(c, 1, 2); }\n$U"
row C8 "in one called at two types: once" no "1:34 y" 'fn f<T>(z: T): i64 { var c = |y, y| y; return callptr(c, 1, 2); }\nsyscall(60, f<i32>(1) + f<i64>(1));\n'
row C9 "in a default no impl inherits" no "1:51 y" "trait T { fn m(self, k): i64 { return callptr(|y, y| y, 1, 2); } }\n$U"
row C10 "in a generic whose body reads a field of T, called by nothing" no "1:34 y|1:52 w" "fn f<T>(z: T): i64 { var c = |y, y| y; var d = |w, w| w; return z.x; }\n$U"
# The program has every struct that the table holds, a number the compiler gives (CYRIUS_STATS=1): 1,002 written here left the
# check its room from 6.8.9 on, where the table holds 2,047 (1,024 before). The warning is the full table's. CHANGELOG [6.8.9]
N=$(printf 'syscall(60, 0);\n' | CYRIUS_STATS=1 timeout 60 "$CC" 2>&1 > /dev/null | sed -n 's|^ *structs: *[0-9]* / \([0-9][0-9]*\)$|\1|p') || true
[ "${N:-0}" -ge 1000 ] || { bad "C11: the compiler does not say how many structs it holds: '$N'"; N=1000; }
Z=$(awk -v n="$N" 'BEGIN { for (i = 0; i < n; i++) printf "struct Z%d { a: i64; }\\n", i }')
row C11 "... with no room in the struct table for its check: its syntax read says it" no "warning: structs at 100% ($N/$N): a program that has more than that is refused|$((N + 1)):34 y" "${Z}fn f<T>(z: T): i64 { var c = |y, y| y; return z.x; }\n$U"
row C12 "one that captures" no "2:38 y" "include \"lib/alloc.cyr\"\nfn m(): i64 { var z = 5; var c = |y, y| y + z; return callptr(c, 1, 2); }\n$MR"

echo "A. what stands beside it"
UZ="(missing include or enum?)"
row A1 "the body's own error, and the next fn's" no "1:9 y/f|error:<source>:1:26: undefined variable 'zz' $UZ|error:<source>:2:22: undefined variable 'zy' $UZ" "fn f(y, y): i64 { return zz; }\nfn g(): i64 { return zy; }\n$U"
row A2 "the type after the name" no "1:14 y/f|error:<source>:1:17: unknown type 'Nope' for parameter 'y'" "fn f(y: i64, y: Nope): i64 { return 1; }\n$U"
row A3 "a second var in the body" no "1:9 y/f|error:<source>:1:28: duplicate variable" "fn f(y, y): i64 { var y = 3; return y; }\n$U"
RS="reserved intrinsic name 'sizeof' (cannot be used as an identifier: the compiler lowers every call to it; rename the fn/variable/param)"
row A4 "a reserved name is that refusal alone" no "error:<source>:1:6: $RS|error:<source>:1:14: $RS" "fn f(sizeof, sizeof): i64 { return 1; }\n$U"
row A5 "... in a closure" no "error:<source>:1:24: $RS|error:<source>:1:32: $RS" "fn m(): i64 { var c = |sizeof, sizeof| 1; return callptr(c, 1, 2); }\n$MR"
row A6 "a number where a name belongs" no "error:<source>:1:9: expected identifier, got number 140737488355327" "fn f(a, 140737488355327, a): i64 { return 1; }\n$U"
row A7 "... before the names" no "error:<source>:1:24: expected identifier, got number 140737488355327" "fn m(): i64 { var c = |140737488355327, a, a| a; return 1; }\n$MR"
row A8 "a trait member's unknown type" no "1:25 k|error:<source>:1:28: unknown type 'Nope' for parameter 'k'" "trait T { fn m(self, k, k: Nope): i64; }\n$U"

echo "X. other modes"
RFLAG=--syntax-only
row X1 "--syntax-only: a fn, a closure, a trait member" no "1:25 k|2:9 y/f|2:31 z" "trait T { fn m(self, k, k): i64; }\nfn f(y, y): i64 { var c = |z, z| z; return 1; }\n$U"
row X2 "--syntax-only: a closure in a generic nothing calls" no "1:34 y" "fn f<T>(z: T): i64 { var c = |y, y| y; return callptr(c, 1, 2); }\n$U"
RFLAG=
RENV=CYRIUS_MONOMORPH=0
row X3 "CYRIUS_MONOMORPH=0: a generic" no "1:15 y/f" 'fn f<T>(y: T, y: T): i64 { return 1; }\nsyscall(60, f(1, 2));\n'
RENV=A=1

echo "K. still allowed"
row K1 "two fns' lists" 6 - 'fn a1(y, z): i64 { return y; }\nfn a2(z, y): i64 { return y; }\nfn a3(y): i64 { return a1(y, 1) + a2(1, y); }\nsyscall(60, a3(3));\n'
row K2 "a closure's over its fn's, and two closures'" 8 - 'fn f(y, z): i64 { var c = |y, z| y + z; var d = |z, y| y; return callptr(c, y, z) + callptr(d, 1, 5); }\nsyscall(60, f(1, 2));\n'
row K3 "a closure's over the one around it" 34 - "fn m(): i64 { var c = |y| callptr(|y, z| y * 10 + z, y + 2, 4); return callptr(c, 1); }\n$MR"
row K4 "a global's, and a block's var over a parameter" 45 - 'var y = 9;\nfn f(y): i64 { var r = y; { var y = 5; r = r * 10 + y; } return r; }\nsyscall(60, f(4));\n'
row K5 "names that begin alike, and in the other case" 74 - 'fn f(ab, abc, a, A, _, _a, _b): i64 { return ab * 10 + A; }\nsyscall(60, f(7, 2, 3, 4, 5, 6, 8));\n'
row K6 "a trait's members' lists" 9 - "trait T { fn m(self, k): i64; fn n(self, k): i64; }\n${S}impl T for S { fn m(self, k): i64 { return self.a + k; } fn n(self, k): i64 { return self.m(k) + k; } }\nfn g(): i64 { var s = S { 5 }; return s.n(2); }\nsyscall(60, g());\n"
row K7 "a type written twice: a generic struct's, a fn pointer's, a tuple's" 16 - 'struct Two<A, B> { a: A; b: B; }\nfn k(a: i64, b: i64): i64 { return a + b; }\nfn f(a: Two<i64, i64>, b: Two<i64, i64>, c: *fn(i64, i64): i64, d: *fn(i64, i64): i64, e: (i64, i64), g: (i64, i64)): i64 { return a.a + b.b + callptr(c, 1, 0) + e.0 + g.1; }\nfn m(): i64 { var p = Two<i64, i64> { 3, 4 }; var q = Two<i64, i64> { 5, 6 }; return f(p, q, &k, &k, (2, 9), (9, 4)); }\nsyscall(60, m());\n'
row K8 "a default's own names, and a named call" 27 - 'const y = 7;\nfn f(a, b = y, c = 1): i64 { return a * 10 + b * c; }\nsyscall(60, f(2, c: 1));\n'
row K9 "a generic's instances, one from another" 12 - 'fn g<T>(x: T, y: T): i64 { return x + y; }\nfn h<T>(x: T, y: T): i64 { return g<T>(x, y) + g<i32>(y, x); }\nsyscall(60, h<i64>(2, 4));\n'
row K10 "a vector's and a struct's slots before a word" 9 - "${P}fn f(p: P, v: f64v2, w: f64v4, z: i64): i64 { return p.b + z; }\nfn m(): i64 { var p = P { 1, 2, 3 }; var v: f64v2; var w: f64v4; return f(p, v, w, 7); }\n$MR"

if [ "$GATE_ROWS" -lt 500 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 500)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a parameter list names each parameter once$DRV_NOTYET_SAID"
