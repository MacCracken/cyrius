#!/bin/sh
# tests/gates/frontend/indirect_call_args_checked.sh — 6.7.23
#
# WHAT A CALL THROUGH A FN POINTER SAYS ABOUT ITS ARGUMENTS. The values are tests/tcyr/crossos/indirect_struct_args.tcyr.
#
#   R   the callee written `&f`, an argument its by-value struct parameter does not take: refused as `f(..)` refuses it, in
#       its words, by ONE error at the argument, no warning, no binary, the next error still reported. Another struct of
#       each size, a field, a call's result, `&p`; an inline enum's bare tag, also named through it and in parentheses; a
#       literal; a tuple; at top level a call's result, which has no frame. Through 6.7.22 a struct's value compiled and
#       the callee read its first word as the struct's address (a literal, a tuple's value, a vector and a top-level
#       result over 8 bytes were refused already, some in other words). A vector, a tuple into one of 8 bytes (the direct call
#       too) and a pointer of another depth: one error each, not two, and the next statement's. A callee refused itself:
#       its own error alone, no warning at the argument. An integer and a float, as the direct call (R22 - R24)
#   K   runs: what stands beside them, exit 9
#   N   the count `fncallN` names is judged of that call alone: with a `callptr` or another fncallN in its arguments or its
#       callee a right one builds (it was refused at the inner `)`), and a short or a long one is refused (it built, its
#       missing argument whatever the register held)
#   W   a struct whose first word alone is passed: one warning at the argument, with the argument to write. A callee held
#       in a variable, a field, a parameter, a closure, read from memory; a local of 8 and of 16 bytes, a field, `*p`, in
#       parentheses, a call's, a method's and an operator's result, an if expression, two in one call, at top level; a
#       known callee's pointer parameter. The argument to write compiles: a field's is `&h + offsetof(H, e)` (`&h.e` is
#       refused), one behind a pointer or after parentheses has none, nor has one for a pointer to another type (another
#       struct, `**T`, `*fn`, a vector). Once in a generic called at two types. None for a word, a float, a bool, a
#       string, a `Str`, a vec, a slice, an array, a pointer, a handle, `&e`, a struct's field, or into a known callee's
#       word
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: struct_word_pushed src/frontend/parse/expr/callee.cyr _icall_sarg "if (cfi < 0) { return 0; }" => "if (cfi < 0 || cfi >= 0) { return 0; }" -> "R1 "
# mutant: dyn_word_pushed src/frontend/parse/expr/callee.cyr _icall_dynp "return _dyn_is(S, ps);" => "return 0;" -> "K4 "
# mutant: nested_count_leaks src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "var _fe = _fncall_expect;               # this call's, taken before a call in its callee or arguments reads it\n    _fncall_expect = 0 - 1;\n    var cst = _icall_mark(S);\n    PCMPE(S);                               # eval callee → rax" => "var cst = _icall_mark(S);\n    PCMPE(S);\n    var _fe = _fncall_expect;" -> "N1 "
# mutant: count_kept_for_arguments src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "    _fncall_expect = 0 - 1;\n    var cst" => "    var cst" -> "N6 "
# mutant: count_unjudged src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (_fe >= 0) {" => "if (0 == 1) {" -> "N3 "
# mutant: word_unsaid src/frontend/parse/expr/callee.cyr _icall_word "if (r == 0) { return 0; }" => "if (r >= 0) { return 0; }" -> "W1 "
# mutant: one_word_struct_unsaid src/frontend/parse/expr/callee.cyr _icall_word "_ssc_pay = 1;" => "" -> "W2 "
# mutant: known_word_said src/frontend/parse/expr/callee.cyr _icall_word "if (_pps_uself(S, cfi, ord) == 0) { return 0; }" => "" -> "W20 "
# mutant: own_error_then_word src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (_err_n + _tsc_n == cp_en) { _icall_word(S, cfi, cp_argc, cp_at); }" => "_icall_word(S, cfi, cp_argc, cp_at);" -> "W16 "
# mutant: said_per_instance src/frontend/parse/expr/callee.cyr _icall_word "if (_warn_seen(_dsr_at, \"_icall_word\", ord) == 1) { return 0; }" => "" -> "W15 "
# mutant: instance_by_table_name src/frontend/parse/expr/callee.cyr _icall_word "\"' returns the struct '\"); }\n    _sn_pr(S, _dsr_sid);" => "\"' returns the struct '\"); }\n    PRSTR(S + 0xEC00000 + L64(S + 0x1A6018 + (_dsr_sid - 1) * 8));" -> "W22 "
# mutant: star_kept src/frontend/parse/expr/callee.cyr _icall_word_fix "if (TOKTYP(S, _ssv_a) == 8) { _ssv_a = _ssv_a + 1; } else { PRSTR(\"&\"); }" => "PRSTR(\"&\");" -> "W4 "
# mutant: every_parameter_by_value src/frontend/parse/expr/callee.cyr _icall_sarg "if (_icall_dynp(S, cfi, ord) == 0) { return 0; }" => "" -> "W20 "
# mutant: field_address_advised src/frontend/parse/expr/callee.cyr _icall_word_fld "_aff_tx(S, \"&\", _ssv_a, \" + \");" => "return 0;" -> "W3 "
# mutant: pointer_field_advised src/frontend/parse/expr/callee.cyr _icall_word_fix "if (_ssv_e != _ssv_a + 1) { hold = 1; }" => "" -> "W24 "
# mutant: other_struct_advised src/frontend/parse/types/ptr_ann.cyr _pps_other "if (ps != sid || _pps_d != 1) { return 1; }" => "" -> "W23 "
# mutant: other_pointer_advised src/frontend/parse/types/ptr_ann.cyr _pps_other "if (t == 8 || t == 32) { return 1; }" => "" -> "W26 "
# mutant: vector_pointer_advised src/frontend/parse/types/ptr_ann.cyr _pps_other "if (_pvec_param(S, fi, k) != 0) { return 1; }" => "" -> "W26 "
# mutant: paren_field_unsaid src/frontend/parse/deref_store.cyr _ssv_at "    } elif (t == 10) {\n        sid = _ssv_pfld(S, a, pe);\n    }" => "    }" -> "W25 "
# mutant: refused_callee_warns src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (_err_n + _tsc_n != ce_en) { ce_en = 0 - 1; }" => "" -> "R21 "
# mutant: vector_judged_twice src/frontend/parse/decl/vector.cyr _vop_whole "if (ti0 == _icall_sa) { return 0; }" => "" -> "R18 "
# mutant: tuple_judged_twice src/frontend/parse/fn/call_args.cyr _sarg_byval_small "if (_err_n + _tsc_n == eb) { _sarg_type_errf(S, fi, argc, asid, an, af); }" => "_sarg_type_errf(S, fi, argc, asid, an, af);" -> "R19 "
# mutant: depth_out_of_sync src/frontend/parse/types/ptr_ann.cyr _pa_derr "_refuse_in_sync(S);" => "" -> "R20 "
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
refused R18 "a vector, once" "error:<source>:14:38: cannot pass 'v' to a by-value struct parameter in a call to 'fe' - a vector is not a struct" "${D}${L}var v: f64v2; return callptr(&fe, 2, v); }\n"
TV="tuple 'q' used as a value - take an element (\`t.0\`) or copy it whole into a tuple"
refused R19 "a tuple into one of 8 bytes, once, as the direct call's" "error:<source>:14:51: $TV\nerror:<source>:15:14: $TV" "${D}${L}var q: (i64, i64) = (1, 2); a.a = callptr(&fa, 2, q);\nreturn fa(2, q); }\n"
refused R20 "a pointer of another depth and the next error" "error:<source>:14:39: cannot pass '&q', a '**E', to a 'E' parameter in a call to 'fe' - a pointer of another depth\nerror:<source>:15:7: undefined variable 'zz' (missing include or enum?)" "${D}${L}var q: *E = &e; a.a = callptr(&fe, 2, &q);\na.a = zz;\nreturn 0; }\n"
refused R21 "a callee with an error of its own: no warning at the argument" "error:<source>:5:28: cannot take the address of a generic instance: 'gn' - wrap the call in a fn that is not generic and take its address" "struct E { t: i64; p: i64; }\nfn gn<T>(k: T, e: E): i64 { return e.t; }\nfn main(): i64 {\nvar e: E; e.t = 7;\nreturn            callptr(&gn<i64>, 9, e); }\n"
# 6.7.23 (a17): what a by-value struct over 8 bytes refuses in `f(..)` it refuses here, once and in the same words
NS="struct E { t: i64; p: i64; }\nfn fe(k: i64, s: E): i64 { return s.t + k; }\n"
NW="to struct parameter 's' of 'fe' - it takes the struct 'E'"
refused R22 "an integer" "error:<source>:3:38: cannot pass an integer $NW" "${NS}fn m(): i64 { return callptr(&fe, 2, 4); }\nsyscall(60, m());\n"
refused R23 "a float" "error:<source>:3:38: cannot pass an f64 $NW" "${NS}fn m(): i64 { return callptr(&fe, 2, 1.5); }\nsyscall(60, m());\n"
refused R24 "an integer through fncall2" "error:<source>:4:38: cannot pass an integer $NW" "include \"lib/fnptr.cyr\"\n${NS}fn m(): i64 { return fncall2(&fe, 2, 4); }\nsyscall(60, m());\n"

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

echo "W. a struct passed as its first word"
V='struct A { a: i64; }\nstruct E { t: i64; p: i64; }\nstruct H { z: i64; e: E; f: i64; }\nimpl E { fn tw(self): E { var r: E; r.t = self.t; r.p = 1; return r; } fn us(self, k): i64 { return k; } }\nfn E_add(x: E, y: E): E { var r: E; r.t = x.t + y.t; r.p = 1; return r; }\nfn w(k, x) { return k; }\nfn iw(k: i64, x: i64): i64 { return k; }\nfn pe(k: i64, x: *E): i64 { return k; }\nfn pw(k: i64, x: *i64): i64 { return k; }\nfn me(x): E { var r: E; r.t = x; r.p = 1; return r; }\nfn pp(e: *E): *E { return e; }\n'
X='fn main(): i64 { var a: A; a.a = 7; var e: E; e.t = 7; e.p = 1; var h: H; h.e = e; var q: *E = &e; var fp = &w; h.f = fp;\n'
# word <line:col> <the value> <its struct> <what to pass>; from <line:col> <the fn> <its struct>: a call's; ptr <line:col>
# <the value> <its struct> <the fn>: a known callee's pointer.
TO=": the callee is a value, not \`&f\`, so its parameter is unknown - to pass the struct, have it take a \`*"
word() { printf '%s' "warning:<source>:$1: '$2' is the struct '$3', passed as its first word${TO}$3\` and pass $4"; }
from() { printf '%s' "warning:<source>:$1: '$2' returns the struct '$3', passed as its first word${TO}$3\` and pass the address of a variable that holds it"; }
ptr() { printf '%s' "warning:<source>:$1: '$2' is the struct '$3', passed as its first word to a pointer parameter of '$4' - pass ${5:-&$2}"; }
warns W1 "a local" "$(word 13:23 e E '&e')" "${V}${X}return callptr(fp, 9, e); }\n"
warns W2 "... of 8 bytes" "$(word 13:23 a A '&a')" "${V}${X}return callptr(fp, 9, a); }\n"
warns W3 "a field, the callee in one" "$(word 13:24 h.e E '&h + offsetof(H, e)')" "${V}${X}return callptr(h.f, 9, h.e); }\n"
warns W4 "*p" "$(word 13:23 '*q' E q)" "${V}${X}return callptr(fp, 9, *q); }\n"
warns W5 "in parentheses" "$(word 13:25 e E '&e')" "${V}${X}return callptr(fp, 9, ((e))); }\n"
warns W6 "a call's result" "$(from 13:23 me E)" "${V}${X}return callptr(fp, 9, me(1)); }\n"
warns W7 "a method's" "$(from 13:23 E.tw E)" "${V}${X}return callptr(fp, 9, e.tw()); }\n"
warns W8 "an operator's" "$(from 13:23 E_add E)" "${V}${X}return callptr(fp, 9, e + e); }\n"
warns W9 "two in one call, through fncall3" "$(word 14:23 a A '&a')\n$(word 14:26 e E '&e')" "${N}${V}${X}return fncall3(fp, 9, a, e); }\n"
warns W10 "an if expression's" "$(word 13:23 'if (a.a == 7) { a } else { a }' A 'the address of a variable that holds it')" "${V}${X}return callptr(fp, 9, if (a.a == 7) { a } else { a }); }\n"
warns W11 "through a parameter" "$(word 12:50 e E '&e')" "${V}fn via(f: *fn, e: E): i64 { return callptr(f, 9, e); }\nfn main(): i64 { return via(&w, me(1)); }\n"
warns W12 "through a closure" "$(word 14:22 e E '&e')" "${V}${X}var c = |k, x| k;\nreturn callptr(c, 9, e); }\n"
warns W13 "through a table" "$(word 14:36 e E '&e')" "${V}${X}var tb: i64[2]; tb[1] = fp;\nreturn callptr(load64(&tb + 8), 9, e); }\n"
warns W14 "at top level" "$(word 14:28 ge E '&ge')" "${V}var ge: E = E { 1, 2 };\nvar gf = &w;\nsyscall(60, callptr(gf, 9, ge));\n"
warns W15 "in a generic called at two types, once" "$(word 12:53 e E '&e')" "${V}fn gn<T>(k: T, f, e: E): i64 { return callptr(f, 9, e); }\nfn main(): i64 { var a: A; a.a = 1; return (gn(5, &w, me(1)) + gn(a, &w, me(1))) / 2; }\n"
warns W22 "a generic struct's instance, as the source spells it" "$(word 14:46 b 'Bx<E>' '&b')" "${V}struct Bx<T> { v: T; n: i64; }\n${X}var b: Bx<E>; b.n = 2; return callptr(fp, 9, b); }\n"
refused W16 "an argument with an error of its own" "error:<source>:14:26: undefined variable 'zz' (missing include or enum?)" "${V}${X}var k = 1;\nreturn callptr(fp, 9, me(zz)); }\n"
warns W17 "a known callee's pointer to its struct" "$(ptr 13:40 e E pe)" "${V}${X}if (a.a == 0) { return callptr(&pe, 9, e); } return callptr(&w, 9, 0); }\n"
warns W18 "... to a word" "$(ptr 13:40 h.e E pw '&h + offsetof(H, e)')" "${V}${X}if (a.a == 0) { return callptr(&pw, 9, h.e); } return callptr(&w, 9, 0); }\n"
warns W19 "... an untyped self" "$(ptr 13:39 e E E.us)" "${V}${X}if (a.a == 0) { return callptr(&E_us, e, 9); } return callptr(&w, 9, 0); }\n"
warns W23 "a known callee's pointer to another struct: no address to pass" "warning:<source>:13:40: 'a' is the struct 'A', passed as its first word to a pointer parameter of 'pe', which points to another type" "${V}${X}if (a.a == 0) { return callptr(&pe, 9, a); } return callptr(&w, 9, 0); }\n"
OT="passed as its first word to a pointer parameter of"
warns W26 "... to a \`**T\`, a \`*fn\`, a vector, a \`**S\`" "warning:<source>:14:40: 'e' is the struct 'E', $OT 'p2', which points to another type\nwarning:<source>:15:40: 'e' is the struct 'E', $OT 'cb', which points to another type\nwarning:<source>:16:40: 'e' is the struct 'E', $OT 'pv', which points to another type\nwarning:<source>:17:40: '*q' is the struct 'E', $OT 'ps', which points to another type" "${V}fn p2(k: i64, x: **i64): i64 { return k; } fn cb(k: i64, x: *fn(i64): i64): i64 { return k; } fn pv(k: i64, x: *f64v2): i64 { return k; } fn ps(k: i64, x: **E): i64 { return k; }\n${X}if (a.a == 0) { return callptr(&p2, 9, e); }\nif (a.a == 0) { return callptr(&cb, 9, e); }\nif (a.a == 0) { return callptr(&pv, 9, e); }\nif (a.a == 0) { return callptr(&ps, 9, *q); }\nreturn 9; }\n"
warns W24 "a field through a pointer" "$(word 13:40 qh.e E 'the address of a variable that holds it')" "${V}${X}var qh: *H = &h; return callptr(fp, 9, qh.e); }\n"
HV='the address of a variable that holds it'
warns W25 "a field after parentheses" "$(word 14:22 '(h).e' E "$HV")\n$(word 15:22 '(*qh).e' E "$HV")" "${V}${X}var qh: *H = &h;\na.a = callptr(fp, 9, (h).e);\na.a = callptr(fp, 9, (*qh).e);\nreturn a.a; }\n"
runs W27 "the argument a warning names, written" "${V}fn rt(k: i64, x: *E): i64 { return x.t + k; }\n${X}var fr = &rt;\nreturn callptr(fr, 1, &e) + callptr(fr, 1, q) + callptr(fr, 1, &h + offsetof(H, e)) - 15; }\n"
runs W20 "a known callee's word" "${V}${X}return callptr(&w, 3, e) + callptr(&iw, 3, e) + callptr(&iw, 3, a); }\n"
runs W21 "what is no struct value" "include \"lib/alloc.cyr\"\ninclude \"lib/str.cyr\"\ninclude \"lib/vec.cyr\"\ninclude \"lib/slice.cyr\"\n${V}${X}alloc_init(); var hd: E = &e; var s = str_from(\"ab\"); var si: Str = *s; var vv = vec_new(); var fl = 1.5; var ar: i64[2]; ar[0] = 1; var sl: [i64] = 0;\nvar r = callptr(fp, 9, q) + callptr(fp, 9, &e) + callptr(fp, 9, hd) + callptr(fp, 9, s) + callptr(fp, 9, si) + callptr(fp, 9, vv) + callptr(fp, 9, fl) + callptr(fp, 9, e.t) + callptr(fp, 9, sl) + callptr(fp, 9, ar) + callptr(fp, 9, a.a == 7) + callptr(fp, 9, pp(q)) + callptr(fp, 9, \"x\") + callptr(&pe, 9, &e);\nreturn r - 117; }\n"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((244 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: through a known callee an argument is taken or refused as the direct call takes or refuses it"
