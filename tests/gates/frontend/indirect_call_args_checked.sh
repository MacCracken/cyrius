#!/bin/sh
# tests/gates/frontend/indirect_call_args_checked.sh — 6.7.23, 6.8.0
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
#       parentheses, a call's, a method's and an operator's result, an if expression, two in one call, at top level. The
#       argument to write compiles: a field's is `&h + offsetof(H, e)` (`&h.e` is refused), one behind a pointer or after
#       parentheses has none. Once in a generic called at two types. None for a word, a float, a bool, a string, a `Str`,
#       a vec, a slice, an array, a pointer, a handle, `&e`, a struct's field. A known callee's pointer parameter and its
#       word are F's since 6.8.0 (W17 - W20, W23, W26: through 6.7.24 its pointer parameter took the first word with this
#       warning, and an integer one a 16-byte struct's in silence)
#   S   6.8.0 (D3, the user's decision, 2026-12-20: "same value, plus a warning"): an inline `Str` (its first word is its
#       data pointer) to a callee held in a variable keeps that word and gains the struct's one warning, naming `&si` (`p`
#       for `*p` of a `*Str`): the filed repro verbatim (still 2), `*p`, in parentheses, `*(&si)`, a closure callee,
#       through fncall2, an inline global at top level, `*(&si)` of a closure's captured copy (whose name there is refused
#       since 6.8.5: closure_captured_struct_word.sh). None for a handle, `&si`, `h.s`, `str_from(..)`, a `*Str`, or a
#       known callee (whose `Str` parameter takes the header). Through 6.7.24 none was said anywhere
#       6.8.0 (AGENT DEFAULT a13): `*u` of a `Str` HANDLE is the header, as `*p` is (S7), and W21's `var si: Str = *s;` is an
#       inline copy since, so it is said there
#   F   6.8.0 (D2, the user's decision, 2026-12-20: "every argument, as f(..)"): the callee written `&f`, EVERY argument is
#       the one `f(..)` passes, through `callptr` and `fncallN` alike — converted (an f64 into an `f32` rounds, an `f32`
#       into an `f64` widens, a struct into a `*E` or an untyped `self` passes its address: `callptr(&walk, a)` 7, not 42),
#       a value-form vector in its register, refused in `f(..)`'s words (a `bool` given 5, a pointer to another struct or
#       of another depth, a struct into `*i64` / `**E` / `*fn` / an integer parameter, an integer literal into a
#       `cstring`, an integer into a vector, the wrong count) or warned (a `Str` into a `cstring`, an integer constant
#       into a float). Through 6.7.24 each was pushed as a word: 0 for the f32, 5 for the bool, a crash for the `*E`.
#       Kept: an untyped parameter, 8 bytes into an `i64`, `0` into a pointer, `&e` into a `*E`
#   D   6.8.2 (a7, AGENT DEFAULT beside the user's D4): a call through a `dyn`. The trait member's prototype has no definition,
#       and a struct over 8 bytes into its integer or float parameter passed its first word, where the direct call
#       (`o.ar(g)`) is refused; the refusal names the trait's parameter, and so does a bool's
#       D10 - D14: every other rule about a parameter's declared type, which the prototype's readers could not see (a `0` into
#       a `*P` and a 32-byte vector refused, a vector into a `*f64v2` a crash, an array's name and a struct into a `*i64` too)
#       D15, D16 (6.8.4): a struct over 8 bytes into an enum, a `cstring`, a `Vec`, a `Result`, an `Option`, a `Tagged`, as D1's
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: struct_word_pushed src/frontend/parse/expr/callee.cyr _icall_sarg "if (cfi < 0) { return 0; }" => "if (cfi < 0 || cfi >= 0) { return 0; }" -> "R1 "
# mutant: known_by_value_only src/frontend/parse/expr/callee.cyr _icall_sarg "    var sa = _icall_sa;\n" => "    if (_pa_bv(S, cfi, ord) <= 0) { return 0; }\n    var sa = _icall_sa;\n" -> "F1 "
# mutant: count_unjudged_known src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (cp_cnt == 0) { _icall_arity(S, cfi, cp_argc, cst); }" => "" -> "F12 "
# mutant: count_said_twice src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "            cp_cnt = 1;\n" => "" -> "F12 "
# mutant: short_default_counted src/frontend/parse/expr/callee.cyr _icall_arity "if (row != 0) { if (argc < L64(row)) { return _pd_icall_short(S, cfi, argc, cst); } }" => "" -> "F13 "
# mutant: vector_unloaded src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "_simd_arg_second_pass(S, &tbl, load64(&st + 8));\n        EFLLOAD(S, cp_v);" => "EFLLOAD(S, cp_v);" -> "F11 "
# mutant: vector_counted_as_word src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "cp_argc = load64(&st) + cp_n0;" => "cp_argc = cp_argc + cp_n0;" -> "F11 "
# mutant: nested_count_leaks src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "var _fe = _fncall_expect;               # this call's, taken before a call in its callee or arguments reads it\n    _fncall_expect = 0 - 1;\n    var cst = _icall_mark(S);\n    PCMPE(S);                               # eval callee → rax" => "var cst = _icall_mark(S);\n    PCMPE(S);\n    var _fe = _fncall_expect;" -> "N1 "
# mutant: count_kept_for_arguments src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "    _fncall_expect = 0 - 1;\n    var cst" => "    var cst" -> "N6 "
# mutant: count_unjudged src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (_fe >= 0) {" => "if (0 == 1) {" -> "N3 "
# mutant: word_unsaid src/frontend/parse/expr/callee.cyr _icall_word "if (r == 0) { return _icall_istr(S, ord, t); }" => "if (r >= 0) { return _icall_istr(S, ord, t); }" -> "W1 "
# mutant: one_word_struct_unsaid src/frontend/parse/expr/callee.cyr _icall_word "_ssc_pay = 1;" => "" -> "W2 "
# mutant: own_error_then_word src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (_err_n + _tsc_n == cp_en) { _icall_word(S, cp_argc, cp_at); }" => "_icall_word(S, cp_argc, cp_at);" -> "W16 "
# mutant: said_per_instance src/frontend/parse/expr/callee.cyr _icall_word "if (_warn_seen(_dsr_at, \"_icall_word\", ord) == 1) { return 0; }" => "" -> "W15 "
# mutant: instance_by_table_name src/frontend/parse/expr/callee.cyr _icall_word "\"' returns the struct '\"); }\n    _sn_pr(S, _dsr_sid);" => "\"' returns the struct '\"); }\n    PRSTR(S + 0xEC00000 + L64(S + 0x1A6018 + (_dsr_sid - 1) * 8));" -> "W22 "
# mutant: star_kept src/frontend/parse/expr/callee.cyr _icall_word_fix "if (TOKTYP(S, _ssv_a) == 8) { _ssv_a = _ssv_a + 1; } else { PRSTR(\"&\"); }" => "PRSTR(\"&\");" -> "W4 "
# mutant: field_address_advised src/frontend/parse/expr/callee.cyr _icall_word_fld "_aff_tx(S, \"&\", _ssv_a, \" + \");" => "return 0;" -> "W3 "
# mutant: pointer_field_advised src/frontend/parse/expr/callee.cyr _icall_word_fix "if (_ssv_e != _ssv_a + 1) { hold = 1; }" => "" -> "W24 "
# mutant: other_struct_advised src/frontend/parse/types/ptr_ann.cyr _pps_other "if (ps != sid || _pps_d != 1) { return 1; }" => "" -> "F6 "
# mutant: other_pointer_advised src/frontend/parse/types/ptr_ann.cyr _pps_other "if (t == 8 || t == 32) { return 1; }" => "" -> "W26 "
# mutant: inline_str_unsaid src/frontend/parse/expr/callee.cyr _icall_word "if (r == 0) { return _icall_istr(S, ord, t); }" => "if (r == 0) { return 0; }" -> "S1 "
# mutant: str_deref_unsaid src/frontend/parse/expr/callee.cyr _icall_istr "    if (k == 0) { if (_istr_dref(S, a, pe) == 0) { return 0; } }" => "    if (k == 0) { return 0; }" -> "S2 "
# mutant: capture_unsaid src/frontend/parse/expr/callee.cyr _icall_istr "    var a = _ie_unparen(S, t, e);\n" => "    if (k == 3) { return 0; }\n    var a = _ie_unparen(S, t, e);\n" -> "S4 "
# mutant: str_said_per_instance src/frontend/parse/expr/callee.cyr _icall_istr "if (_warn_seen(a, \"_icall_istr\", ord) == 1) { return 0; }" => "" -> "S6 "
# mutant: handle_deref_unsaid src/frontend/parse/expr/callee.cyr _istr_dref "if (_hl_psid(S, a + 1, pe) != ss) { if (_hl_hstr(S, a + 1, pe) != ss) { return 0; } }" => "if (_hl_psid(S, a + 1, pe) != ss) { return 0; }" -> "S7 "
# mutant: paren_field_unsaid src/frontend/parse/deref_store.cyr _ssv_at "    } elif (t == 10) {\n        sid = _ssv_pfld(S, a, pe);\n    }" => "    }" -> "W25 "
# mutant: refused_callee_warns src/frontend/parse/expr/callee.cyr _PINDIRECT_CALL_IN "if (_err_n + _tsc_n != ce_en) { ce_en = 0 - 1; }" => "" -> "R21 "
# mutant: vector_judged_twice src/frontend/parse/decl/vector.cyr _vop_whole "if (ti0 == _icall_sa) { return 0; }" => "" -> "R18 "
# mutant: tuple_judged_twice src/frontend/parse/fn/call_args.cyr _sarg_byval_small "if (_err_n + _tsc_n == eb) { _sarg_type_errf(S, fi, argc, asid, an, af); }" => "_sarg_type_errf(S, fi, argc, asid, an, af);" -> "R19 "
# mutant: depth_out_of_sync src/frontend/parse/types/ptr_ann.cyr _pa_derr "_refuse_in_sync(S);" => "" -> "R20 "
# mutant: prototype_unjudged src/frontend/parse/deref_store.cyr _ssc_arg "    if (pk < 2) { return 0; }" => "    if (GFDS(S, fi) == 0) { return 0; }\n    if (pk < 2) { return 0; }" -> "D1 "
# mutant: prototype_pointer_unread src/frontend/parse/fn/call_args.cyr _pptr_param "_dyn_def_open(S, fi)" => "_gen_def_open(S, fi)" -> "D10 "
# mutant: prototype_vector_pointer_unread src/frontend/parse/fn/call_args.cyr _pvec_param "_dyn_def_open(S, fi)" => "_gen_def_open(S, fi)" -> "D10 "
# mutant: prototype_wide_vector_unread src/frontend/parse/fn/call.cyr _pv32_param "_dyn_def_open(S, fi)" => "_gen_def_open(S, fi)" -> "D10 "
# mutant: prototype_vector_unjudged src/frontend/parse/decl/vector.cyr _vsc_arg "if (_dyn_pf_k(fi) < 0) { return 0; }" => "return 0;" -> "D11 "
# mutant: prototype_unnamed src/frontend/parse/expr/stamp.cyr _bx_ptok "_dyn_def_open(S, fi)" => "_gen_def_open(S, fi)" -> "D8 "
set -u
G=indirect_call_args_checked
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "${T:?}"' EXIT
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
LEGS="x86_64"
for d in $(drivers sample=yes); do   # aarch64 and cx
    drv_cc "$d" "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
    ln -s "$T/$d" "$T/cc_${d#main_}"
    LEGS="$LEGS ${d#main_}"
done
LEGS="$LEGS pe"
if ! timeout 120 "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null || [ ! -s "$T/cxvm" ]; then echo "FAIL: $G: programs/cxvm.cyr did not build"; exit 1; fi
chmod +x "$T/cxvm"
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
# warns <row> <what> <the warning lines; none: ''> <source> [<exit>]: builds with those alone, from each compiler, and
# exits 9 (or <exit>).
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
        if [ "$leg" = pe ]; then x=${5:-9}; fi
        if [ "$x" -eq "${5:-9}" ]; then ok "$1 ($leg): $2"; else bad "$1 ($leg): $2: exit $x, want ${5:-9}"; fi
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
refused R20 "a pointer of another depth and the next error, in a statement that begins with a (" "error:<source>:15:39: cannot pass '&q', a '**E', to a 'E' parameter in a call to 'fe' - a pointer of another depth\nerror:<source>:16:7: undefined variable 'zz' (missing include or enum?)" "${D}impl P { fn o(self, k): i64 { return k; } }\n${L}var q: *E = &e; a.a = callptr(&fe, 2, &q);\n(p).o(zz);\nreturn 0; }\n"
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
# word <line:col> <the value> <its struct> <what to pass>; from <line:col> <the fn> <its struct>: a call's.
TO=": the callee is a value, not \`&f\`, so its parameter is unknown - to pass the struct, have it take a \`*"
word() { printf '%s' "warning:<source>:$1: '$2' is the struct '$3', passed as its first word${TO}$3\` and pass $4"; }
from() { printf '%s' "warning:<source>:$1: '$2' returns the struct '$3', passed as its first word${TO}$3\` and pass the address of a variable that holds it"; }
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
# 6.8.0 (D2): a known callee's pointer parameter and its word are the direct call's (they warned, or took the word, as above)
runs W17 "a known callee's pointer to its struct: e's address" "${V}${X}if (a.a == 0) { return callptr(&pe, 9, e); } return callptr(&w, 9, 0); }\n"
NA="to a parameter that is not a pointer to its struct type in a call to"
refused W18 "... to a word: f(..)'s refusal" "error:<source>:13:40: cannot pass 'e' $NA 'pw' - a struct value is no address" "${V}${X}if (a.a == 0) { return callptr(&pw, 9, h.e); } return callptr(&w, 9, 0); }\n"
runs W19 "... an untyped self: e's address" "${V}${X}if (a.a == 0) { return callptr(&E_us, e, 9); } return callptr(&w, 9, 0); }\n"
refused W23 "a known callee's pointer to another struct: f(..)'s refusal" "error:<source>:13:40: cannot pass 'a' to a parameter of a different struct type in a call to 'pe'" "${V}${X}if (a.a == 0) { return callptr(&pe, 9, a); } return callptr(&w, 9, 0); }\n"
refused W26 "... to a \`**T\`, a \`*fn\`, a vector, a \`**S\`" "error:<source>:14:40: cannot pass 'e' $NA 'p2'\nerror:<source>:15:40: cannot pass 'e' $NA 'cb'\nerror:<source>:16:40: cannot pass 'e' to a parameter that is a pointer to a vector type in a call to 'pv'\nerror:<source>:17:40: cannot pass '*q' $NA 'ps' - a struct value is no address" "${V}fn p2(k: i64, x: **i64): i64 { return k; } fn cb(k: i64, x: *fn(i64): i64): i64 { return k; } fn pv(k: i64, x: *f64v2): i64 { return k; } fn ps(k: i64, x: **E): i64 { return k; }\n${X}if (a.a == 0) { return callptr(&p2, 9, e); }\nif (a.a == 0) { return callptr(&cb, 9, e); }\nif (a.a == 0) { return callptr(&pv, 9, e); }\nif (a.a == 0) { return callptr(&ps, 9, *q); }\nreturn 9; }\n"
warns W24 "a field through a pointer" "$(word 13:40 qh.e E 'the address of a variable that holds it')" "${V}${X}var qh: *H = &h; return callptr(fp, 9, qh.e); }\n"
HV='the address of a variable that holds it'
warns W25 "a field after parentheses" "$(word 14:22 '(h).e' E "$HV")\n$(word 15:22 '(*qh).e' E "$HV")" "${V}${X}var qh: *H = &h;\na.a = callptr(fp, 9, (h).e);\na.a = callptr(fp, 9, (*qh).e);\nreturn a.a; }\n"
runs W27 "the argument a warning names, written" "${V}fn rt(k: i64, x: *E): i64 { return x.t + k; }\n${X}var fr = &rt;\nreturn callptr(fr, 1, &e) + callptr(fr, 1, q) + callptr(fr, 1, &h + offsetof(H, e)) - 15; }\n"
refused W20 "a known callee's integer parameter given 16 bytes: f(..)'s refusal" "error:<source>:13:44: a struct value cannot be passed to an integer parameter - 'e' is the struct 'E', passed to parameter 'x' of 'iw'" "${V}${X}return callptr(&w, 3, e) + callptr(&iw, 3, e) + callptr(&iw, 3, a); }\n"
runs W20k "... an untyped one and 8 bytes into an i64 take the word" "${N}${V}${X}return callptr(&w, 3, e) + callptr(&iw, 3, a) + fncall2(&iw, 3, a) - 0; }\n"
# 6.8.0 (AGENT DEFAULT a13): `var si: Str = *s;` with s a `Str` handle copies the header, so si is an inline `Str` and
# D3's warning names it; through 6.7.24 si was a handle bound to the header's data word, and said nothing (W21 re-pinned)
SW5="is the struct 'Str', passed as its first word: the callee is a value, not \`&f\`, so its parameter is unknown - to pass the struct, have it take a \`Str\` or \`*Str\` and pass"
istr() { printf '%s' "warning:<source>:$1: '$2' $SW5 $3"; }
warns W21 "what is no struct value, and si: the inline copy \`*s\` of a handle is since 6.8.0 (a13), D3's warning" "$(istr 18:106 si '&si')" "include \"lib/alloc.cyr\"\ninclude \"lib/str.cyr\"\ninclude \"lib/vec.cyr\"\ninclude \"lib/slice.cyr\"\n${V}${X}alloc_init(); var hd: E = &e; var s = str_from(\"ab\"); var si: Str = *s; var vv = vec_new(); var fl = 1.5; var ar: i64[2]; ar[0] = 1; var sl: [i64] = 0;\nvar r = callptr(fp, 9, q) + callptr(fp, 9, &e) + callptr(fp, 9, hd) + callptr(fp, 9, s) + callptr(fp, 9, si) + callptr(fp, 9, vv) + callptr(fp, 9, fl) + callptr(fp, 9, e.t) + callptr(fp, 9, sl) + callptr(fp, 9, ar) + callptr(fp, 9, a.a == 7) + callptr(fp, 9, pp(q)) + callptr(fp, 9, \"x\") + callptr(&pe, 9, &e);\nreturn r - 117; }\n"

echo "S. 6.8.0 (D3): an inline Str to a callee held in a variable: its word, with the struct's warning"
SH='include "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/str.cyr"\ninclude "lib/fnptr.cyr"\nfn sk(s: Str, k: i64): i64 { return k; }\nfn st(s: Str, k: i64): i64 { return str_len(s) * 10 + k; }\nstruct HS { n: i64; s: Str; }\nvar gs: Str = Str { "abcd", 4 };\n'
warns S1 "the filed repro verbatim: its value (2) and one warning" "$(istr 5:74 si '&si')" 'include "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/str.cyr"\nfn st(s: Str, k: i64): i64 { return str_len(s) * 10 + k; }\nfn go(p: *Str): i64 { var si: Str = *p; var fp = &st; return callptr(fp, si, 2); }\nfn main(): i64 { alloc_init(); return go(str_from("abcd")); }\nsyscall(60, main());\n' 2
warns S2 "\`*p\` of a \`*Str\`, in parentheses, \`*(&si)\`, a closure callee, through fncall2" "$(istr 10:21 '*p' p)\n$(istr 11:23 si '&si')\n$(istr 12:21 '*(&si)' '&si')\n$(istr 14:20 si '&si')\n$(istr 15:22 '*p' p)" "${SH}fn go(p: *Str): i64 { var si: Str = *p; var fp = &sk;\nvar r = callptr(fp, *p, 1);\nr = r + callptr(fp, ((si)), 1);\nr = r + fncall2(fp, *(&si), 1);\nvar c = |s, k| k;\nr = r + fncall2(c, si, 1);\nr = r + callptr(fp, (*p), 5);\nreturn r; }\nfn main(): i64 { alloc_init(); return go(str_from(\"abcd\")); }\nsyscall(60, main());\n"
warns S3 "an inline global, at top level" "$(istr 11:25 gs '&gs')" "${SH}var gf = &sk;\nalloc_init();\nsyscall(60, callptr(gf, gs, 9));\n"
warns S4 "a closure's captured copy: \`&si\` the header, unsaid; \`*(&si)\` its word, said" "$(istr 9:115 '*(&si)' '&si')" "${SH}fn go(p: *Str): i64 { var si: Str = *p; var fp = &st; var fq = &sk; var c = |k| callptr(fp, &si, k) + callptr(fq, *(&si), 0) - 38; return fncall1(c, 7); }\nfn main(): i64 { alloc_init(); return go(str_from(\"abcd\")); }\nsyscall(60, main());\n"
runs S5 "none for a handle, \`&si\`, \`h.s\`, \`str_from(..)\`, a \`*Str\`, a known callee" "${SH}fn go(p: *Str): i64 { var s = str_from(\"abcd\"); var t: Str = str_from(\"abcd\"); var si: Str = *p; var h: HS; h.n = 1; h.s = t; var fp = &st;\nreturn callptr(fp, s, 2) + callptr(fp, t, 0) + callptr(fp, &si, 0) + callptr(fp, h.s, 0) + callptr(fp, str_from(\"abcd\"), 0) + callptr(fp, p, 0) + callptr(&st, si, 0) + fncall2(&st, *p, 0) - 313; }\nfn main(): i64 { alloc_init(); return go(str_from(\"abcd\")); }\nsyscall(60, main());\n"
warns S6 "once in a generic called at two types" "$(istr 9:83 si '&si')" "${SH}fn gn<T>(k: T, p: *Str): i64 { var si: Str = *p; var fp = &sk; return callptr(fp, si, 9); }\nfn main(): i64 { alloc_init(); var s = str_from(\"ab\"); return (gn(5, s) + gn(s, s)) / 2; }\nsyscall(60, main());\n"
# 6.8.0 (AGENT DEFAULT a13): `*u` of a `Str` HANDLE is the header u points at, as `*p` of a `*Str` is: its first word is
# the data pointer, so D3's warning names it, with u to pass (through 6.7.24 it was a word, unsaid)
warns S7 "\`*u\` of a handle (a local, a parameter, in parentheses, a \`: Str\` call), as \`*p\` is" "$(istr 10:21 '*u' u)\n$(istr 11:23 '*g' g)\n$(istr 12:21 '*str_from("x")' 'str_from("x")')\n$(istr 13:21 '*q' q)" "${SH}fn go(q: Str): i64 { var u = str_from(\"abcd\"); var g: Str = str_from(\"ab\"); var fp = &sk;\nvar r = callptr(fp, *u, 1);\nr = r + fncall2(fp, ((*g)), 1);\nr = r + callptr(fp, *str_from(\"x\"), 1);\nr = r + callptr(fp, *q, 6);\nreturn r; }\nfn main(): i64 { alloc_init(); return go(str_from(\"abcd\")); }\nsyscall(60, main());\n"

echo "F. 6.8.0 (D2): a known callee's every argument is f(..)'s, through callptr and fncallN"
F='include "lib/fnptr.cyr"\nstruct E { t: i64; p: i64; }\nstruct A { a: i64; b: i64; }\nstruct B { z: i64; y: i64; a: i64; }\nstruct N { next: *N; v: i64; }\nimpl E { fn us(self, k): i64 { return self.t + k; } }\n'
FV='fn mkv(a, b): f64v2 { var v: f64v2; store64(&v, a); store64(&v + 8, b); return v; }\nfn gv(k: i64, x: f64v2): i64 { return k + load64(&x) * 10 + load64(&x + 8); }\n'
runs F1 "an f64 into an f32 rounds" "${F}fn f(x: f32): i64 { return f64_to(f32_to(x) * 28.0); }\nfn main(): i64 { return callptr(&f, 1.5) + fncall1(&f, 1.5) - 75; }\n"
runs F2 "a typed f64 into an f32 rounds, an f32 into an f64 widens" "${F}fn g32(x: f32): i64 { return f64_to(f32_to(x) * 10.0); }\nfn g64(x: f64): i64 { return f64_to(x * 10.0); }\nfn main(): i64 { var d: f64 = 2.5; var h: f32 = 1.5; return callptr(&g32, d) + fncall1(&g32, d) + callptr(&g64, h) + fncall1(&g64, h) - 71; }\n"
runs F3 "a struct into a \`*E\`, an untyped self: its address (\`walk(a)\` is 7)" "${F}fn pe(k: i64, e: *E): i64 { return e.t + k; }\nfn walk(n: *N): i64 { return n.v; }\nfn main(): i64 { var e: E; e.t = 7; e.p = 1; var a: N; var b: N; a.next = &b; a.v = 7; b.v = 42;\nreturn callptr(&pe, 2, e) + fncall2(&pe, 2, e) + callptr(&walk, a) + fncall1(&walk, a) + callptr(&E_us, e, 2) + fncall2(&E_us, e, 2) - 41; }\n"
NB="cannot pass a value that is not a bool to bool parameter 'x' of 'bf'"
refused F4 "a bool given 5" "error:<source>:8:39: $NB\nerror:<source>:9:18: $NB" "${F}fn bf(x: bool): i64 { if (x == true) { return 1; } return 2; }\nfn main(): i64 { var r = callptr(&bf, 5);\nr = fncall1(&bf, 5);\nreturn 9; }\n"
DS="to a parameter of a different struct type in a call to 'pa'"
DP="cannot pass '&q', a '**A', to a '*A' parameter in a call to 'pa' - a pointer of another depth"
refused F5 "a pointer to another struct, of another depth" "error:<source>:9:22: cannot pass 'x' $DS\nerror:<source>:10:18: cannot pass 'x' $DS\nerror:<source>:11:18: $DP\nerror:<source>:12:18: $DP" "${F}fn pa(s: *A): i64 { return s.a; }\nfn main(): i64 { var x: B; x.z = 9; var y: A; y.a = 1; var q: *A = &y;\nvar r = callptr(&pa, &x);\nr = fncall1(&pa, &x);\nr = callptr(&pa, &q);\nr = fncall1(&pa, &q);\nreturn 9; }\n"
PI="- pass &e for its address"
SI="a struct value cannot be passed to an integer parameter - 'e' is the struct 'E', passed to parameter 'x' of 'iw'"
refused F6 "a struct into a \`*i64\`, a \`**E\`, a \`*fn\`, an \`i64\`" "error:<source>:11:61: cannot pass 'e' $NA 'pi' $PI\nerror:<source>:12:21: cannot pass 'e' $NA 'pi' $PI\nerror:<source>:13:21: cannot pass 'e' $NA 'pp'\nerror:<source>:14:21: cannot pass 'e' $NA 'pp'\nerror:<source>:15:21: cannot pass 'e' $NA 'pf'\nerror:<source>:16:21: cannot pass 'e' $NA 'pf'\nerror:<source>:17:21: $SI\nerror:<source>:18:21: $SI" "${F}fn pi(k: i64, x: *i64): i64 { return k; }\nfn pp(k: i64, x: **E): i64 { return k; }\nfn pf(k: i64, x: *fn): i64 { return k; }\nfn iw(k: i64, x: i64): i64 { return k; }\nfn main(): i64 { var e: E; e.t = 7; var r = callptr(&pi, 1, e);\nr = fncall2(&pi, 1, e);\nr = callptr(&pp, 1, e);\nr = fncall2(&pp, 1, e);\nr = callptr(&pf, 1, e);\nr = fncall2(&pf, 1, e);\nr = callptr(&iw, 1, e);\nr = fncall2(&iw, 1, e);\nreturn 9; }\n"
CS="passing integer literal 3 to 'cs' which expects a cstring (a POINTER, not a number)"
refused F7 "an integer literal into a cstring" "error:<source>:8:42: $CS\nerror:<source>:9:21: $CS" "${F}fn cs(k: i64, s: cstring): i64 { return k; }\nfn main(): i64 { var r = callptr(&cs, 1, 3);\nr = fncall2(&cs, 1, 3);\nreturn 9; }\n"
SW="passing Str-typed 's' to 'cs' which expects a cstring (a Str is a {data, len} header, not a char*)"
warns F8 "a Str into a cstring" "warning:<source>:11:85: $SW\nwarning:<source>:12:25: $SW" "include \"lib/alloc.cyr\"\ninclude \"lib/string.cyr\"\ninclude \"lib/str.cyr\"\n${F}fn cs(k: i64, s: cstring): i64 { return k; }\nfn main(): i64 { alloc_init(); var s: Str = str_from(\"ab\"); var r = callptr(&cs, 4, s);\nr = r + fncall2(&cs, 5, s);\nreturn r; }\n"
IB="an integer stored into an f64/f32 slot keeps its integer bits (write a float literal)"
warns F9 "an integer constant into an f64, an f32" "warning:<source>:9:40: $IB\nwarning:<source>:9:59: $IB" "${F}fn g64(x: f64): i64 { return 9; }\nfn g32(x: f32): i64 { return 0; }\nfn main(): i64 { return callptr(&g64, 3) + fncall1(&g32, 3); }\n"
VW="a value-form vector argument to 'gv' is a local of its type, a call declared to return it (by name, a method, or fncallN / callptr with the callee written \`&f\`) or a dereference of a pointer to its type (\`*p\`) - got \`5\`"
refused F10 "an integer into a value-form vector" "error:<source>:9:42: $VW\nerror:<source>:10:21: $VW" "${F}${FV}fn main(): i64 { var r = callptr(&gv, 7, 5);\nr = fncall2(&gv, 7, 5);\nreturn 9; }\n"
runs F11 "a vector local, a vector call: in its register" "${F}${FV}fn main(): i64 { var v: f64v2 = mkv(4, 0);\nvar w: f64v2 = mkv(50, 1);\nreturn callptr(&gv, 2, v) + fncall2(&gv, 2, v) + callptr(&gv, 2, mkv(4, 0)) + fncall2(&gv, 2, callptr(&mkv, 4, 0)) - 159; }\n"
CN="fncallN argument count does not match the N in its name"
refused F12 "the count: f(..)'s, after the name's own (one error a call)" "error:<source>:8: 'iw' expects 2 arguments, got 1\nerror:<source>:9: 'iw' expects 2 arguments, got 3\nerror:<source>:10: 'iw' expects 2 arguments, got 1\nerror:<source>:11:20: $CN" "${F}fn iw(k: i64, x: i64): i64 { return k; }\nfn main(): i64 { var r = callptr(&iw, 3);\nr = callptr(&iw, 3, 4, 5);\nr = fncall1(&iw, 3);\nr = fncall2(&iw, 3);\nreturn 9; }\n"
refused F13 "a callee with defaults: long is f(..)'s count, short is C15's" "error:<source>:8: 'fd' expects 1 to 2 arguments, got 3\nerror:<source>:9:13: a call through a fn pointer passes every argument: 'fd' takes 2 (defaults fill only direct calls)" "${F}fn fd(a, b = 2): i64 { return a + b; }\nfn main(): i64 { var r = callptr(&fd, 3, 4, 5);\nr = fncall1(&fd, 3);\nreturn 9; }\n"
runs F14 "kept: an untyped parameter, 8 bytes into an i64, 0 into a pointer, &e into a \`*E\`" "${F}struct W { w: i64; }\nfn un(x): i64 { return 2; }\nfn iw(x: i64): i64 { return x; }\nfn pe(e: *E): i64 { if (e == 0) { return 1; } return e.t; }\nfn main(): i64 { var e: E; e.t = 3; e.p = 1; var w: W; w.w = 1;\nreturn callptr(&un, e) + fncall1(&un, 5) + callptr(&iw, w) + fncall1(&pe, 0) + callptr(&pe, &e) - 0; }\n"

echo "D. 6.8.2 (a7): a call through a dyn refuses a struct where the direct call does"
DT='struct P { a: i64; b: i64; c: i64; }\nstruct S { s: i64; }\ntrait Sh { fn ar(self, n: i64): i64; fn fl(self, x: f64): i64; fn tw(self, k: i64, w: u8): i64; fn un(self, n): i64; fn bo(self, b: bool): i64; fn pt(self, p: *P): i64; fn st(self, v: P): i64; fn df(self, n: i64): i64 { return n; } }\nimpl Sh for S { fn ar(self, n: i64): i64 { return n; } fn fl(self, x: f64): i64 { return 5; } fn tw(self, k: i64, w: u8): i64 { return k; } fn un(self, n): i64 { return n; } fn bo(self, b: bool): i64 { return 1; } fn pt(self, p: *P): i64 { return p.b; } fn st(self, v: P): i64 { return v.c; } }\nvar g = P { 1, 2, 3 };\nvar o = S { 3 };\nfn mk(): P { var p = P { 1, 2, 3 }; return p; }\n'
DM="${DT}fn main(): i64 { var d: dyn Sh = &o;\n"
# into <line:col> <the value's half> <parameter> <method> [<its type>]
into() { printf '%s' "error:<source>:$1: a struct value cannot be passed to ${5:-an integer} parameter - $2, passed to parameter '$3' of 'dyn Sh.$4'"; }
refused D1 "a global, and the next statement's" "$(into 9:14 "'g' is the struct 'P'" n ar)\nerror:<source>:10:8: undefined variable 'zz' (missing include or enum?)" "${DM}var r = d.ar(g);\nreturn zz; }\n"
refused D2 "a call's result" "$(into 9:13 "'mk' returns the struct 'P'" n ar)" "${DM}return d.ar(mk()); }\n"
refused D3 "a float parameter" "$(into 9:13 "'g' is the struct 'P'" x fl "an f64")" "${DM}return d.fl(g); }\n"
refused D4 "the second parameter" "$(into 9:16 "'g' is the struct 'P'" w tw)" "${DM}return d.tw(1, g); }\n"
refused D5 "a method the trait defines" "$(into 9:13 "'g' is the struct 'P'" n df)" "${DM}return d.df(g); }\n"
refused D6 "at top level" "$(into 9:14 "'g' is the struct 'P'" n ar)" "${DT}var d: dyn Sh = &o;\nvar r = d.ar(g);\nsyscall(60, r);\n"
refused D7 "a dyn parameter, the trait and the call above the struct" "$(into 2:56 "'g' is the struct 'Q'" n ar)" "trait Sh { fn ar(self, n: i64): i64; }\nfn f(d: dyn Sh): i64 { return 1 + d.ar(0 + g.b) + d.ar(g); }\nstruct Q { a: i64; b: i64; }\nvar g = Q { 1, 2 };\n"
refused D8 "a bool parameter given 5 names the trait's parameter" "error:<source>:9:13: cannot pass a value that is not a bool to bool parameter 'b' of 'dyn Sh.bo'" "${DM}return d.bo(5); }\n"
runs D9 "kept: a field, 8 bytes, a pointer and a struct parameter, an untyped one's word" "${DM}var p: *P = &g;\nreturn d.ar(g.b) + d.ar(o) + d.pt(p) + d.st(g) + d.un(g) + d.df(1) - 4 + d.tw(1, 2); }\n"
# 6.8.4 (D4, the user's decision, 2026-12-25; issues/archived/2026-12-24-six-shapes-wait-for-a-language-answer.md, row 2): the other types of one word
DO='struct P { a: i64; b: i64; c: i64; }\nstruct S { s: i64; }\nenum C { A; B; }\ntrait So { fn en(self, x: C): i64; fn la(self, x: L): i64; fn cs(self, x: cstring): i64; fn ve(self, x: Vec<i64>): i64; fn re(self, x: Result): i64; fn op(self, x: Option): i64; fn ta(self, x: Tagged): i64; }\nimpl So for S { fn en(self, x: C): i64 { return x; } fn la(self, x: L): i64 { return x; } fn cs(self, x: cstring): i64 { return x; } fn ve(self, x: Vec<i64>): i64 { return x; } fn re(self, x: Result): i64 { return x; } fn op(self, x: Option): i64 { return x; } fn ta(self, x: Tagged): i64 { return x; } }\nenum L { LA; LB; }\nvar g = P { 1, 2, 3 };\nvar o = S { 3 };\n'
ow() { printf '%s' "error:<source>:$1:10: a struct value cannot be passed to an integer parameter - 'g' is the struct 'P', passed to parameter 'x' of 'dyn So.$2'"; }
refused D15 "an enum, a cstring, a Vec, a Result, an Option and a Tagged parameter" "$(ow 10 en)\n$(ow 11 la)\n$(ow 12 cs)\n$(ow 13 ve)\n$(ow 14 re)\n$(ow 15 op)\n$(ow 16 ta)" "${DO}fn main(): i64 { var d: dyn So = &o; var r = 0;\nr = d.en(g);\nr = d.la(g);\nr = d.cs(g);\nr = d.ve(g);\nr = d.re(g);\nr = d.op(g);\nr = d.ta(g);\nreturn r; }\n"
runs D16 "kept: 8 bytes, a field, a pointer into them" "${DO}fn main(): i64 { var d: dyn So = &o; var p: *P = &g;\nreturn d.en(o) + d.la(g.b) + d.cs(o) + d.ve(o) - load64(d.re(p) + 16) + d.op(3) - load64(d.ta(p) + 8); }\n"
DV='struct P { a: i64; b: i64; c: i64; }\nstruct S { s: i64; }\ntrait Sv { fn n(self, k: i64): i64; fn u(self, k): i64; fn pi(self, x: *i64): i64; fn pp(self, x: **P): i64; fn pt(self, x: *P): i64; fn pv(self, x: *f64v2): i64; fn v8(self, x: f32v8): i64; fn st(self, x: P): i64; }\nimpl Sv for S { fn n(self, k: i64): i64 { return k; } fn u(self, k): i64 { return k; } fn pi(self, x: *i64): i64 { return *x; } fn pp(self, x: **P): i64 { return 1; } fn pt(self, x: *P): i64 { if (x == 0) { return 1; } return x.b; } fn pv(self, x: *f64v2): i64 { return load64(x); } fn v8(self, x: f32v8): i64 { return load64(&x + 24); } fn st(self, x: P): i64 { return x.c; } }\nvar g = P { 1, 2, 3 };\nvar o = S { 3 };\nfn mkv(): f64v2 { var v: f64v2; store64(&v, 1); return v; }\n'
DW="${DV}fn main(): i64 { var d: dyn Sv = &o; var ar: i64[2]; ar[0] = 7; var pg: *P = &g; var v: f64v2; var r = 0;\n"
NP="to a parameter that is not a pointer to its struct type in a call to"
runs D10 "a 0 into a pointer to a struct, a vector into a pointer to one, a 32-byte vector" "${DV}fn main(): i64 { var d: dyn Sv = &o; var v: f64v2; store64(&v, 2); var w: f32v8; store64(&w + 24, 2); var x = 1;\nreturn d.pt(0) + d.pt(&g) + d.pv(v) + d.pv(mkv()) + d.pi(&x) + d.v8(w); }\n"
refused D11 "a vector into an integer, an untyped parameter" "error:<source>:9:9: a vector value cannot be passed to an integer parameter - 'v' is a vector, passed to parameter 'k' of 'dyn Sv.n'\nerror:<source>:10:9: a vector value cannot be passed to an integer parameter - 'mkv' returns a vector, passed to parameter 'k' of 'dyn Sv.u'" "${DW}r = d.n(v);\nr = d.u(mkv());\nreturn r; }\n"
refused D12 "a struct into a pointer of another kind, of another depth" "error:<source>:9:10: cannot pass 'g' $NP 'dyn Sv.pi' - pass &g for its address\nerror:<source>:10:10: cannot pass 'g' $NP 'dyn Sv.pp'\nerror:<source>:11:10: cannot pass '&pg', a '**P', to a '*P' parameter in a call to 'dyn Sv.pt' - a pointer of another depth" "${DW}r = d.pi(g);\nr = d.pp(g);\nr = d.pt(&pg);\nreturn r; }\n"
refused D13 "an array's name into a pointer" "error:<source>:9:10: cannot pass array 'ar' to pointer parameter 'x' of 'dyn Sv.pi' - an array's name is its first element; pass &ar for its address" "${DW}r = d.pi(ar);\nreturn r; }\n"
refused D14 "an integer into a struct names the parameter" "error:<source>:9:10: cannot pass an integer to struct parameter 'x' of 'dyn Sv.st' - it takes the struct 'P'" "${DW}r = d.st(5);\nreturn r; }\n"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
# FLOOR: the rows counted at 6.8.4 (396; 332 at 6.8.0): a lost block is RED.
FLOOR=$((396 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
if [ "$SKIPS" -gt 0 ]; then echo "SKIP: $G — $SKIPS run(s) of the aarch64 leg could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: through a known callee an argument is taken or refused as the direct call takes or refuses it"
