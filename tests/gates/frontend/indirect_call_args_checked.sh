#!/bin/sh
# tests/gates/frontend/indirect_call_args_checked.sh — 6.7.23
#
# WHAT A CALL THROUGH A FN POINTER SAYS ABOUT ITS ARGUMENTS. The values are tests/tcyr/crossos/indirect_struct_args.tcyr.
#
#   R   the callee written `&f`, an argument its by-value struct parameter does not take: refused as `f(..)` refuses it, in
#       its words, by ONE error at the argument, no warning, no binary, the next error still reported. Another struct of
#       each size, a field, a call's result, `&p`; an inline enum's bare tag, also named through it and in parentheses; a
#       literal; a tuple; at top level a call's result, which has no frame. Through 6.7.22 each compiled and the callee
#       read the argument's first word as the struct's address
#   K   runs: what stands beside them, exit 9
#   N   the count `fncallN` names is judged of that call alone: with a `callptr` or another fncallN in its arguments or its
#       callee a right one builds (it was refused at the inner `)`), and a short or a long one is refused (it built, its
#       missing argument whatever the register held)
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: struct_word_pushed src/frontend/parse/expr/callee.cyr _icall_sarg "if (cfi < 0) { return 0; }" => "if (cfi < 0 || cfi >= 0) { return 0; }" -> "R1 "
# mutant: dyn_word_pushed src/frontend/parse/expr/callee.cyr _icall_dynp "return _dyn_is(S, ps);" => "return 0;" -> "K4 "
# mutant: nested_count_leaks src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "var _fe = _fncall_expect;               # this call's, taken before a call in its callee or arguments reads it\n    _fncall_expect = 0 - 1;\n    var cst = _icall_mark(S);\n    PCMPE(S);                               # eval callee → rax" => "var cst = _icall_mark(S);\n    PCMPE(S);\n    var _fe = _fncall_expect;" -> "N1 "
# mutant: count_kept_for_arguments src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "    _fncall_expect = 0 - 1;\n    var cst" => "    var cst" -> "N6 "
# mutant: count_unjudged src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (_fe >= 0) {" => "if (0 == 1) {" -> "N3 "
set -u
G=indirect_call_args_checked
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "${T:?}"' EXIT
. "$ROOT/tests/gates/gate.inc"
LEGS="x86_64 aarch64 cx pe"
for p in "main_aarch64 cc_aarch64" "main_cx cc_cx"; do
    set -- $p
    if ! timeout 120 "$CC" < "src/$1.cyr" > "$T/$2" 2> /dev/null || [ ! -s "$T/$2" ]; then echo "FAIL: $G: src/$1.cyr did not build"; exit 1; fi
done
if ! timeout 120 "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null || [ ! -s "$T/cxvm" ]; then echo "FAIL: $G: programs/cxvm.cyr did not build"; exit 1; fi
chmod +x "$T/cc_aarch64" "$T/cc_cx" "$T/cxvm"
SKIPS=0
QEMU=1
command -v qemu-aarch64 > /dev/null 2>&1 || { QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 not installed); their programs are compiled"; }

build() {   # <leg> <file>
    rc=0
    case $1 in
        x86_64)  timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        *)       timeout 60 "$T/cc_$1" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
    esac
    got=$(grep -aE '^(error|warning)' "$2.err" || true)
}
# refused <row> <what> <every error and warning line, \n between> <source>: those lines alone and no binary, from each.
refused() {
    printf '%b' "$4" > "$T/$1.cyr"
    printf '%b' "$3" > "$T/$1.want"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -eq 0 ]; then bad "$1 ($leg): $2: BUILT"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 ($leg): $2: refused, with a binary"
        elif [ "$got" != "$(cat "$T/$1.want")" ]; then bad "$1 ($leg): $2: $(echo "$got" | head -3 | tr '\n' '|')"
        else ok "$1 ($leg): $2"; fi
    done
}
# warns <row> <what> <the warning lines; none: ''> <source>: builds with those alone, from each compiler, and exits 9.
warns() {
    printf '%b' "$4" > "$T/$1.cyr"
    printf '%b' "$3" > "$T/$1.want"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ] || [ "$got" != "$(cat "$T/$1.want")" ]; then
            bad "$1 ($leg): $2: rc $rc $(echo "$got" | head -3 | tr '\n' '|')"; continue
        fi
        chmod +x "$T/$1.$leg"
        x=0
        case $leg in
            x86_64)  timeout 20 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            aarch64) if [ "$QEMU" -eq 0 ]; then SKIPS=$((SKIPS + 1)); continue; fi
                     timeout 60 qemu-aarch64 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            cx)      timeout 60 "$T/cxvm" < "$T/$1.$leg" > /dev/null 2>&1 || x=$? ;;
            pe)      x=9 ;;   # compiled only: tests/tcyr/ runs on real Windows
        esac
        if [ "$x" -eq 9 ]; then ok "$1 ($leg): $2"; else bad "$1 ($leg): $2: exit $x, want 9"; fi
    done
}
runs() { warns "$1" "$2" '' "$3"; }

N='include "lib/fnptr.cyr"\n'
D='struct A { a: i64; }\nstruct B { b: i64; }\nstruct E { t: i64; p: i64; }\nstruct P { a: i64; b: i64; c: i64; }\nstruct H { z: i64; p: P; }\nenum U: union { V(i64); N(); }\nfn fa(k: i64, s: A): i64 { return s.a + k; }\nfn fe(k: i64, s: E): i64 { return s.t + k; }\nfn fp(k: i64, s: P): i64 { return s.c + k; }\nfn fu(k: i64, u: U): i64 { return u.tag + k; }\nfn ft(k: i64, q: (i64, i64)): i64 { return q.0 + k; }\nfn mp(x): P { var r: P; r.a = x; r.b = x; r.c = x; return r; }\n'
L='fn main(): i64 { var a: A; a.a = 7; var b: B; b.b = 7; var e: E; e.t = 7; e.p = 1; var p = mp(7); var h: H; h.p = p;\n'
# diff <line:col> <the argument> <the fn>: another struct; tag <line:col> <name> <what to write>: a bare tag.
diff() { printf '%s' "error:<source>:$1: cannot pass '$2' to a parameter of a different struct type in a call to '$3'"; }
tag() { printf '%s' "error:<source>:$1: '$2' alone is a tag, not a value of 'U' - write \`$3\`"; }

echo "R. a known callee's by-value struct parameter refuses what the direct call refuses"
refused R1 "another struct over 16 bytes" "$(diff 14:24 p fe)" "${D}${L}return callptr(&fe, 2, p); }\n"
refused R2 "... through fncall2" "$(diff 15:24 p fe)" "${N}${D}${L}return fncall2(&fe, 2, p); }\n"
refused R3 "... of 8 bytes" "$(diff 14:24 b fa)" "${D}${L}return callptr(&fa, 2, b); }\n"
refused R4 "... of 16 into one of 8" "$(diff 14:24 e fa)" "${D}${L}return callptr(&fa, 2, e); }\n"
refused R5 "... a field" "$(diff 14:24 p fe)" "${D}${L}return callptr(&fe, 2, h.p); }\n"
refused R6 "... a call's result" "$(diff 14:24 mp fe)" "${D}${L}return callptr(&fe, 2, mp(1)); }\n"
refused R7 "... its address" "$(diff 14:24 p fe)" "${D}${L}return callptr(&fe, 2, &p); }\n"
refused R8 "... the callee in parentheses" "$(diff 14:26 p fe)" "${D}${L}return callptr((&fe), 2, p); }\n"
refused R9 "... the callee declared below" "$(diff 4:26 p late)" "struct E { t: i64; p: i64; }\nstruct P { a: i64; b: i64; c: i64; }\nfn main(): i64 { var p: P; p.a = 1;\nreturn callptr(&late, 2, p) + callptr(&late, 2, p); }\nfn late(k: i64, s: E): i64 { return s.t + k; }\n"
refused R10 "an inline enum's bare tag" "$(tag 14:24 N 'N()')" "${D}${L}return callptr(&fu, 2, N); }\n"
refused R11 "... named through its enum, with a payload" "$(tag 14:24 V 'V(..)')" "${D}${L}return callptr(&fu, 2, U.V); }\n"
refused R12 "... in parentheses, through fncall2" "$(tag 15:25 N 'N()')" "${N}${D}${L}return fncall2(&fu, 2, (N)); }\n"
refused R13 "a literal" "error:<source>:14:24: a struct literal is an initializer: declare \`var t: A = A { .. };\` and assign or pass t" "${D}${L}return callptr(&fa, 2, A { 1 }); }\n"
refused R14 "a tuple literal into a struct" "error:<source>:14:24: a tuple literal is passed only to a tuple parameter - this parameter of 'fp' is not a tuple" "${D}${L}return callptr(&fp, 2, (1, 2)); }\n"
refused R15 "a call's result at top level" "error:<source>:14:29: 'mp' returns a struct by value, and a struct result needs storage in a fn's frame — call it inside a fn" "${D}var gp: P = P { 1, 2, 3 };\nsyscall(60, callptr(&fp, 2, mp(1)));\n"
refused R16 "... another struct there" "$(diff 14:29 gp fe)" "${D}var gp: P = P { 1, 2, 3 };\nsyscall(60, callptr(&fe, 2, gp));\n"
refused R17 "two calls and the next error" "$(diff 14:23 p fe)\n$(tag 15:23 N 'N()')\nerror:<source>:16:8: undefined variable 'zz' (missing include or enum?)" "${D}${L}a.a = callptr(&fe, 2, p);\na.a = callptr(&fu, 2, N);\nreturn zz; }\n"

echo "K. what it takes"
runs K1 "its struct, a constructor, a tuple literal" "${D}${L}return callptr(&fa, 2, a) + callptr(&fe, 2, e) + callptr(&fp, 2, p) + callptr(&fu, 2, N()) + callptr(&ft, 2, (3, 4)) - 26; }\n"
runs K2 "a word, a float, a pointer and an address elsewhere" "struct E { t: i64; p: i64; }\nfn w(k: i64, x, y: i64): i64 { return k + x + y; }\nfn f(k: i64, d: f64): i64 { return f64_to(d) + k; }\nfn q(k: i64, s: *E): i64 { return s.t + k; }\nfn main(): i64 { var e: E; e.t = 1; e.p = 2; var pe: *E = &e;\nreturn callptr(&w, 1, 1, 1) + callptr(&f, 1, 1.0) + callptr(&q, 1, pe) + callptr(&q, 1, &e); }\n"
runs K3 "a typed pointer and an address into a by-value struct" "${D}${L}var pa: *A = &a;\nreturn callptr(&fa, 2, pa) + callptr(&fe, 2, &e) - 9; }\n"
runs K4 "a dyn, and &x that forms one" "trait T { fn v(self): i64; }\nstruct E { t: i64; p: i64; }\nimpl T for E { fn v(self): i64 { return self.t; } }\nfn f(k: i64, o: dyn T): i64 { return o.v() + k; }\nfn main(): i64 { var e: E; e.t = 3; var d: dyn T = &e; return callptr(&f, 1, d) + callptr(&f, 2, &e); }\n"

echo "N. the count fncallN names"
C='fn add(a, b) { return a + b; }\nfn one(a) { return a + 1; }\nfn pick(k) { return &add; }\n'
CNT="fncallN argument count does not match the N in its name"
runs N1 "a callptr among its arguments" "${N}${C}fn main(): i64 {\nreturn fncall2(&add, 3, callptr(&one, 5)); }\n"
runs N2 "... in its callee, and fncallN among callptr's" "${N}${C}fn main(): i64 {\nreturn fncall2(callptr(&pick, 1), 3, callptr(&add, 1, fncall1(&one, 4))); }\n"
refused N3 "one short, a fncall1 among them" "error:<source>:6:39: $CNT" "${N}${C}fn main(): i64 {\nreturn fncall2(&add, fncall1(&one, 5)); }\n"
refused N4 "one long, a fncall1 among them" "error:<source>:6:45: $CNT" "${N}${C}fn main(): i64 {\nreturn fncall2(&add, 1, fncall1(&one, 5), 2); }\n"
refused N5 "one short, a fncall1 in its callee" "error:<source>:6:37: $CNT" "${N}${C}fn main(): i64 {\nreturn fncall2(fncall1(&pick, 1), 5); }\n"
runs N6 "a statement, a callptr among its arguments" "${N}${C}fn main(): i64 {\nfncall2(&add, 3, callptr(&one, 5)); return 9; }\n"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((108 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: through a known callee an argument is taken or refused as the direct call takes or refuses it"
