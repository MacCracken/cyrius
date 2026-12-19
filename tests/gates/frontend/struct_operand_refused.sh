#!/bin/sh
# tests/gates/frontend/struct_operand_refused.sh — 6.7.23
#
# THE RIGHT OPERAND OF AN OPERATOR ON A STRUCT: WHERE IT ENDS, AND WHAT IT MAY BE. The values are tests/tcyr/crossos/
# struct_operator_grouping.tcyr; here are the refusals, and one run per reader of the operand's end, so that a mutant of
# each has a row to turn red (issues/archived/2026-12-19-struct-operators-star-and-slash-group-to-the-right.md).
#
#   G   the operand of `*` and `/` is one factor and the chain goes on with the result, for each reader that asks where it
#       ends: the parse, the field's whole-operand record, a generic operator fn's binding, an inline enum's bare tag.
#       Through 6.7.22 `a / b / c` was `a / (b / c)`, and `q * q * 2.0` gave 2.0's bits to R_mul as its struct (139)
#   B   parentheses: `a + (b) * c` wraps the term's first factor, not the operand; `a + ((h.f))` wraps all of it, twice.
#       The first dropped `* c` or passed a word as an address, the second looked behind one pair only (139)
#   T   another struct than the operator fn's parameter is refused in any parentheses, as without: one error at the
#       operand, no binary, the next statement's own error still reported. `q + ((p))` and `q + (mkp())` compiled
#   S   a float or a constant given for a struct passed by value over 8 bytes is refused, in an operator, a method, a free
#       call, a named, a tail and a generic one, a variant's payload: one error at the argument that says what it is and
#       what the fn takes. Through 6.7.22 each compiled and the callee copied the struct from that number (139). An
#       inline enum is such a parameter too; its bare tags keep their own refusal, alone (S13). A tuple keeps its own
#       rule, under which a name is an address (tuple_checked.sh R17w12)
#   K   what stands beside them runs: an address, a pointer, a handle, an untyped word, a string, a local that hides a
#       constant's name, and a number into a struct of 8 bytes or less, whose word it is
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: operand_is_a_term src/frontend/parse/fn/call_agg.cyr _op_rhs "if (_op_fac(S, rb) == 1) { _fac_q(S); } else { PARSE_TERM(S); }" => "PARSE_TERM(S);" -> "G1 "
# mutant: slash_is_a_term src/frontend/parse/fn/call_agg.cyr _op_fac "t == 8 || t == 9 || t == 119" => "t == 8 || t == 119" -> "G1 "
# mutant: wrapping_star_is_a_term src/frontend/parse/fn/call_agg.cyr _op_fac "t == 8 || t == 9 || t == 119" => "t == 8 || t == 9" -> "G3 "
# mutant: field_ends_a_term src/frontend/parse/decl/field.cyr _fla_lit_end "_op_opd_cont(S, _fla_opd, PEEKT(S))" => "_op_term_cont(PEEKT(S))" -> "G4 "
# mutant: generic_binds_a_term src/frontend/parse/fn/def.cyr _opr_end "_op_opd_cont(S, rb, t)" => "_op_term_cont(t)" -> "G5 "
# mutant: tag_ends_a_term src/frontend/parse/types/enum_union.cyr _eu_whole "_op_opd_cont(S, _eu_opd, t)" => "_op_term_cont(t)" -> "G6 "
# mutant: wrapping_forms_untyped src/frontend/parse/fn/generic.cyr _gs_top_op "elif (_is_op_dispatch_tok(t) == 1) {" => "elif (t >= 6 && t <= 9) {" -> "G8 "
# mutant: wrapping_star_fn_unknown src/frontend/parse/fn/generic.cyr _gs_op_fn "if (t == 8 || t == 119)" => "if (t == 8)" -> "G9 "
# mutant: wrap_of_the_first_factor src/frontend/parse/fn/call_agg.cyr _op_wrap "if (_op_opd_cont(S, rb, TOKTYP(S, _pw_end)) == 1) { return 0; }" => "" -> "B1 "
# mutant: wrap_of_one_pair src/frontend/parse/fn/call_agg.cyr _op_wrap "    return k;" => "    return 1;" -> "B3 "
# mutant: type_behind_one_pair src/frontend/parse/expr/term.cyr _op_in "    return k;" => "    return 1;" -> "T2 "
# mutant: float_taken src/frontend/parse/fn/call_args.cyr _sfs_arg "if (st == F64_TYID) { w = \"an f64\"; }" => "if (st == F64_TYID) { w = 0; }" -> "S1 "
# mutant: f32_taken src/frontend/parse/fn/call_args.cyr _sfs_arg "elif (st == F32_TYID) { w = \"an f32\"; }" => "elif (st == F32_TYID) { w = 0; }" -> "S2 "
# mutant: constant_taken src/frontend/parse/fn/call_args.cyr _sfs_arg "elif (_sfs_const(S, b, GTI(S)) == 1) {" => "elif (0 == 1) {" -> "S3 "
# mutant: operand_unjudged src/frontend/parse/fn/call_agg.cyr _op_rhs "    _sfs_arg(S, fi, 1, rb, er);" => "" -> "S1 "
# mutant: expression_unjudged src/frontend/parse/fn/call_agg.cyr _push_struct_expr_arg "    if (t == 0 - 2) { _sfs_arg(S, fi, argc, st, er); }" => "" -> "S7 "
# mutant: argument_unjudged src/frontend/parse/expr/stamp.cyr _bx_pcmpe_arg "    _sfs_arg(S, fi, ord, t, en);" => "" -> "S6 "
# mutant: own_error_then_refused src/frontend/parse/fn/call_args.cyr _sfs_arg "if (_err_n + _tsc_n != en) { return 0; }" => "" -> "S16 "
# mutant: pointer_parameter_judged src/frontend/parse/fn/call_args.cyr _sfs_arg "    var ps = _pa_bv(S, fi, ord);" => "    var ps = GFPSID(S, fi, ord);" -> "K3 "
# mutant: tag_said_twice src/frontend/parse/fn/call_args.cyr _sfs_arg "if (_eu_tagd(S, b) == 1) { return 1; }" => "" -> "S13 "
# mutant: tuple_judged src/frontend/parse/fn/call_args.cyr _sfs_arg "if (_tup_is(S, ps) == 1) { return 0; }" => "" -> "K6 "
# mutant: one_branch_is_enough src/frontend/parse/fn/call_args.cyr _sfs_ifc "if (_sfs_const(S, i + 1, c) == 0) { return 0; }" => "if (_sfs_const(S, i + 1, c) == 1) { return c + 1; }" -> "K2 "
# mutant: if_operand_unread src/frontend/parse/fn/call_args.cyr _sfs_const "elif (t == 15) { b = _sfs_ifc(S, b); }" => "" -> "S19 "
# mutant: float_compared_unread src/frontend/parse/fn/call_args.cyr _sfs_const "t == 1 || t == 61 ||" => "t == 1 ||" -> "S8 "
# mutant: bool_const_unread src/frontend/parse/fn/call_args.cyr _sfs_name "if (k < 2 || k == 3) { return 0; }" => "return 0;" -> "S8 "
# mutant: local_bool_const_unread src/frontend/parse/fn/call_args.cyr _sfs_nkind "if (_lc_n > 0) {" => "if (0 == 1) {" -> "S17 "
# mutant: string_const_judged src/frontend/parse/fn/call_args.cyr _sfs_name "k < 2 || k == 3" => "k < 2" -> "K5 "
# mutant: closure_const_unread src/frontend/parse/fn/call_args.cyr _sfs_name "    _cl_capturing = 0;" => "" -> "S18 "
# mutant: capture_judged src/frontend/parse/fn/call_args.cyr _sfs_name "if (cc == 1) { if (_cl_snap_find(S, TOKVAL(S, i)) >= 0) { return 0; } }" => "" -> "K7 "
# mutant: hiding_local_judged src/frontend/parse/fn/call_args.cyr _sfs_nkind "if (GINFN(S) == 1) { if (FINDLOCAL(S, noff) >= 0) { return 0; } }" => "" -> "K7 "
# mutant: type_unwrapped src/frontend/parse/expr/term.cyr _op_in "if (_pw_end != e) { return 0; }" => "return 0;" -> "T1 "
set -u
G=struct_operand_refused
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
# runs <row> <what> <source>: builds with no error or warning from each compiler, and exits 9.
runs() {
    printf '%b' "$3" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ] || [ -n "$got" ]; then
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

# F is 24 bytes, N 8; `mul` 3l + r, `div` 5l - r, `add` 2l + r: every grouping another number. R has a dot product.
F='struct F { v: i64; p: i64; q: i64; }\nstruct H { z: i64; f: F; }\nfn mk(v): F { var r: F; r.v = v; r.p = 0; r.q = 0; return r; }\nfn F_mul(l: F, r: F): F { return mk(l.v * 3 + r.v); }\nfn F_div(l: F, r: F): F { return mk(l.v * 5 - r.v); }\nfn F_add(l: F, r: F): F { return mk(l.v * 2 + r.v); }\n'
L='fn main(): i64 { var a = mk(1); var b = mk(10); var c = mk(100); var h: H; h.z = 7; h.f = b; var r: F;\n'
N='struct N { v: i64; }\nfn N_mul(l: N, r: N): N { var x: N; x.v = l.v * 3 + r.v; return x; }\nfn N_div(l: N, r: N): N { var x: N; x.v = l.v * 5 - r.v; return x; }\n'
X='}\nsyscall(60, main());\n'

echo "G. the right operand of * and / is one factor"
runs G1 "a / b / c is (a / b) / c" "${F}${L}r = a / b / c; return r.v + 134; $X"
runs G2 "q * q * 2.0, a dot product's f64" "struct R { a: f64; b: f64; }\nimpl R { fn mul(self, o: R): f64 { return self.a * o.a + self.b * o.b; } }\nfn main(): i64 { var q = R { 1.0, 1.0 }; var d: f64 = q * q * 2.0; return f64_to(d) + 5; $X"
runs G3 "*% is *" "${N}fn main(): i64 { var a = N { 1 }; var b = N { 10 }; var c = N { 100 }; var r = a *% b / c; return r.v + 44; $X"
runs G4 "a field in the middle" "${F}${L}r = a / h.f / c; return r.v + 134; $X"
runs G5 "a generic operator fn binds the operand alone" "${F}struct V { v: i64; }\nfn V_mul<T>(a: V, b: T): V { var r: V; r.v = a.v * 100 + sizeof(T); return r; }\nfn main(): i64 { var v = V { 1 }; var f = mk(1); var n = V { 1 }; var r = v * f * n; return r.v - 12399; $X"
G6S='enum E: union { V(i64); W(); }\nfn E_mul(a: E, b: E): E { return a; }\nfn main(): i64 { var e: E = V(1); var d: E = e * W * e; return d.tag; '
refused G6 "an inline enum's bare tag before the next *" "error:<source>:3:50: 'W' alone is a tag, not a value of 'E' - write \`W()\`" "${G6S}$X"
runs G7 "a + b * c keeps its precedence" "${F}${L}r = a + b * c; return r.v - 123; $X"
PR='include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/result.cyr"\nstruct O { v: i64; }\nfn N_add(l: N, r: N): N { var x: N; x.v = l.v * 2 + r.v; return x; }\nimpl N { fn h(self, d: i64): Result { return Ok(self.v + d); } }\nimpl O { fn h(self, d: i64): i64 { return d; } }\n'
runs G8 "(a +% b).h(d)? is the pair (a + b).h(d)? is" "${N}${PR}fn g(a: N, b: N): Result { var v = (a +% b).h(1)?; return Ok(v); }\nfn main(): i64 { var a = N { 1 }; var b = N { 6 }; var t, v = g(a, b); return v; $X"
runs G9 "... (a *% b).h(d)?" "${N}${PR}fn g(a: N, b: N): Result { var v = (a *% b).h(1)?; return Ok(v); }\nfn main(): i64 { var a = N { 1 }; var b = N { 5 }; var t, v = g(a, b); return v; $X"

echo "B. parentheses: the first factor's, and the whole operand's"
D='struct D { v: i64; p: i64; }\nfn D_mul(l: D, r: D): D { var x: D; x.v = l.v * 3 + r.v; x.p = 0; return x; }\nfn D_add(l: D, r: D): D { var x: D; x.v = l.v * 2 + r.v; x.p = 0; return x; }\n'
runs B1 "a + (b) * c of 16 bytes: the product is the operand" "${D}fn main(): i64 { var a = D { 1, 0 }; var b = D { 10, 0 }; var c = D { 100, 0 }; var r = a + (b) * c; return r.v - 123; $X"
runs B2 "a + (h.f) * c" "${F}${L}r = a + (h.f) * c; return r.v - 123; $X"
runs B3 "a + ((h.f))" "${F}${L}r = a + ((h.f)); return r.v - 3; $X"
runs B4 "a / ((h.f)) / ((c))" "${F}${L}r = a / ((h.f)) / ((c)); return r.v + 134; $X"

Q='struct Q { a: i64; b: i64; }\nstruct P { a: i64; }\nfn Q_add(a: Q, b: Q): i64 { return a.a + b.b; }\nfn Q_mul(a: Q, b: Q): i64 { return a.a + b.b; }\nfn mkp(): P { var r: P; r.a = 5; return r; }\n'
M='fn main(): i64 { var q = Q { 1, 8 }; var p = P { 3 };\n'
diff() { printf '%s' "error:<source>:$1: cannot pass '$2' to a parameter of a different struct type in a call to '$3'"; }
echo "T. another struct, in parentheses"
refused T1 "q + (p)" "$(diff 7:12 p Q_add)" "${Q}${M}return q + (p); $X"
refused T2 "q + ((p))" "$(diff 7:12 p Q_add)" "${Q}${M}return q + ((p)); $X"
refused T3 "q + (mkp())" "$(diff 7:12 mkp Q_add)" "${Q}${M}return q + (mkp()); $X"
refused T4 "q * ((mkp())) * 2" "$(diff 7:12 mkp Q_mul)" "${Q}${M}return q * ((mkp())) * 2; $X"
refused T5 "... and the next statement's own error" "$(diff 7:11 p Q_add)\nerror:<source>:8:8: undefined variable 'zz' (missing include or enum?)" "${Q}${M}q.a = q + ((p));\nreturn zz; $X"
runs T6 "q + ((q)) is that struct" "${Q}${M}return q + ((q)); $X"

V='include "lib/syscalls.cyr"\nstruct R { a: f64; b: f64; }\nstruct W { a: i64; b: i64; c: i64; }\nstruct N { v: i64; }\nenum E: union { P(W); Z(); }\nenum C { EA = 7; }\nconst K = 5;\nconst KF = 2.5; const KB = true; const KS = "0123456701234567\\t\\0\\0\\0\\0\\0\\0\\0";\nimpl R { fn mul(self, o: R): f64 { return self.a * o.a; } }\nfn W_add(a: W, b: W): i64 { return b.c; }\nfn E_mul(a: E, b: E): i64 { return b.tag; }\nfn take(o: R): f64 { return o.a; }\nfn tw(n: i64, o: W): i64 { return o.c + n; }\nfn te(e: E): i64 { return e.tag; }\nfn tt(t: (i64, i64)): i64 { return t.0; }\nfn tn(n: N): i64 { return n.v; }\nfn tp(p: *W): i64 { if (p == 0) { return 4; } return p.c; }\nfn gen<T>(x: T, n: i64): i64 { return n; }\nfn fl(): f64 { return 2.0; }\nfn mw(v): W { var w: W; w.a = v; w.b = v; w.c = v; return w; }\n'
Y='fn main(): i64 { var q = R { 4.5, 1.0 }; var w = mw(9); var d: f64 = 2.0; var f: f32 = 2.0; var n = 5; var e: E = Z(); var r: f64 = 0.0; var i = 0;\n'
# no <line:col> <what> <the parameter, of which fn, and what it takes>
no() { printf '%s' "error:<source>:$1: cannot pass $2 to $3"; }
tag() { printf '%s' "error:<source>:$1: '$2' alone is a tag, not a value of 'E' - write \`$3\` in an if statement: an if expression gives no struct over 8 bytes"; }
RM="struct parameter 'o' of 'R.mul' - it takes the struct 'R'"
TK="struct parameter 'o' of 'take' - it takes the struct 'R'"
TW="struct parameter 'o' of 'tw' - it takes the struct 'W'"
WA="struct parameter 'b' of 'W_add' - it takes the struct 'W'"
echo "S. a float or a constant is no struct"
refused S1 "q * 2.0, q * d, q * fl(), q * (d + 1.0), q * KF" "$(no 22:9 'an f64' "$RM")\n$(no 23:9 'an f64' "$RM")\n$(no 24:9 'an f64' "$RM")\n$(no 25:9 'an f64' "$RM")\n$(no 26:9 'an f64' "$RM")" "${V}${Y}r = q * 2.0;\nr = q * d;\nr = q * fl();\nr = q * (d + 1.0);\nr = q * KF;\nreturn 0; $X"
refused S2 "q * f, take(f)" "$(no 22:9 'an f32' "$RM")\n$(no 23:10 'an f32' "$TK")" "${V}${Y}r = q * f;\nr = take(f);\nreturn 0; $X"
refused S3 "q * 5, -5, (5), K, EA, C.EA, 'A', 0" "$(no 22:9 'an integer' "$RM")\n$(no 23:9 'an integer' "$RM")\n$(no 24:9 'an integer' "$RM")\n$(no 25:9 'an integer' "$RM")\n$(no 26:9 'an integer' "$RM")\n$(no 27:9 'an integer' "$RM")\n$(no 28:9 'an integer' "$RM")\n$(no 29:9 'an integer' "$RM")" "${V}${Y}r = q * 5;\nr = q * -5;\nr = q * (5);\nr = q * K;\nr = q * EA;\nr = q * C.EA;\nr = q * 'A';\nr = q * 0;\nreturn 0; $X"
refused S4 "a whole term: w + 2 * 3, w + d * 2.0, w + sizeof(W)" "$(no 22:9 'an integer' "$WA")\n$(no 23:9 'an f64' "$WA")\n$(no 24:9 'an integer' "$WA")" "${V}${Y}i = w + 2 * 3;\ni = w + d * 2.0;\ni = w + sizeof(W);\nreturn 0; $X"
refused S5 "a method and its fn by name" "$(no 22:11 'an f64' "$RM")\n$(no 23:14 'an integer' "$RM")" "${V}${Y}r = q.mul(2.0);\nr = R_mul(q, 5);\nreturn 0; $X"
refused S6 "a free call: 2.0, 5, d, (5), K, 0" "$(no 22:10 'an f64' "$TK")\n$(no 23:10 'an integer' "$TK")\n$(no 24:10 'an f64' "$TK")\n$(no 25:10 'an integer' "$TK")\n$(no 26:10 'an integer' "$TK")\n$(no 27:10 'an integer' "$TK")" "${V}${Y}r = take(2.0);\nr = take(5);\nr = take(d);\nr = take((5));\nr = take(K);\nr = take(0);\nreturn 0; $X"
refused S7 "... an expression: -5, 2 * 3, d * 2.0, q.a, fl()" "$(no 22:10 'an integer' "$TK")\n$(no 23:10 'an integer' "$TK")\n$(no 24:10 'an f64' "$TK")\n$(no 25:10 'an f64' "$TK")\n$(no 26:10 'an f64' "$TK")" "${V}${Y}r = take(-5);\nr = take(2 * 3);\nr = take(d * 2.0);\nr = take(q.a);\nr = take(fl());\nreturn 0; $X"
refused S8 "... a bool constant: true, 1 == 1, KB, (KB), !KB, KB && true, KF > 1.0, 2.0 == 2.5" "$(no 22:10 'a bool' "$TK")\n$(no 23:10 'a bool' "$TK")\n$(no 24:10 'a bool' "$TK")\n$(no 25:10 'a bool' "$TK")\n$(no 26:10 'a bool' "$TK")\n$(no 27:10 'a bool' "$TK")\n$(no 28:10 'a bool' "$TK")\n$(no 29:10 'a bool' "$TK")" "${V}${Y}r = take(true);\nr = take(1 == 1);\nr = take(KB);\nr = take((KB));\nr = take(!KB);\nr = take(KB && true);\nr = take(KF > 1.0);\nr = take(2.0 == 2.5);\nreturn 0; $X"
refused S17 "... a bool const in an operator, a local one, and one at top level" "$(no 22:9 'a bool' "$WA")\n$(no 23:42 'a bool' "$TK")\n$(no 24:9 'a bool' "$WA")\n$(no 26:28 'a bool' "$TK")" "${V}${Y}i = w + KB;\nconst LB = !KB; const LF = 1.5; r = take(LB);\ni = w + (LF > 1.0);\nreturn 0; }\nvar G: f64 = 0.0; G = take(KB);\nsyscall(60, main());\n"
refused S18 "... a constant's name in a closure that captures" "$(no 23:19 'an integer' "$TW")\n$(no 24:19 'a bool' "$TW")\n$(no 25:19 'an integer' "$TW")\n$(no 26:19 'an integer' "$TW")" "${V}${Y}var cap = 3;\nvar c = |x| tw(x, K) + cap;\nvar g = |x| tw(x, KB) + cap;\nvar h = |x| tw(x, EA) + cap;\nvar k = |x| tw(x, C.EA) + cap;\nreturn fncall1(c, 1) + fncall1(g, 1) + fncall1(h, 1) + fncall1(k, 1); $X"
refused S9 "... an if expression, its every branch one" "$(no 22:10 'an f64' "$TK")\n$(no 23:10 'an integer' "$TK")\n$(no 24:10 'a bool' "$TK")" "${V}${Y}r = take(if (n == 5) { 2.0 } else { 3.0 });\nr = take(if (n == 5) { 5 } elif (n == 6) { K } else { 6 });\nr = take(if (n == 5) { KB } else { false });\nreturn 0; $X"
refused S19 "... and that one an operand: (if ..) + 3, 3 * (if ..), -(if ..)" "$(no 22:10 'an integer' "$TK")\n$(no 23:10 'an integer' "$TK")\n$(no 24:10 'an integer' "$TK")" "${V}${Y}r = take((if (n == 5) { 1 } else { 2 }) + 3);\nr = take(3 * (if (n == 5) { 1 } else { 2 }));\nr = take(-(if (n == 5) { 1 } else { 2 }));\nreturn 0; $X"
refused S10 "... the second argument, named, and a tail call" "$(no 21:48 'an f64' "$TW")\n$(no 24:11 'an integer' "$TW")\n$(no 25:17 'an integer' "$TW")" "${V}fn tail(d: f64): i64 { var z = 1; return tw(1, d); }\n${Y}\ni = tw(1, 5);\ni = tw(n: 1, o: 5);\nreturn 0; $X"
refused S11 "a generic's parameter at a struct" "$(no 22:12 'an integer' "struct parameter 'x' of 'gen<W>' - it takes the struct 'W'")\n$(no 23:12 'an f64' "struct parameter 'x' of 'gen<W>' - it takes the struct 'W'")" "${V}${Y}i = gen<W>(5, 1);\ni = gen<W>(d, 1);\nreturn 0; $X"
refused S12 "an inline enum, and a variant's payload" "$(no 22:8 'an integer' "enum parameter 'e' of 'te' - it takes the enum 'E'")\n$(no 23:9 'an f64' "enum parameter 'b' of 'E_mul' - it takes the enum 'E'")\n$(no 24:7 'an integer' "the payload of 'P' - it takes the struct 'W'")" "${V}${Y}i = te(5);\ni = e * d;\ne = P(5);\nreturn 0; $X"
refused S15 "at top level, and the next statement's error" "$(no 23:17 'an integer' "$TK")\n$(no 24:17 'an f64' "$RM")\nerror:<source>:25:9: undefined variable 'zz' (missing include or enum?)" "${V}var Q0 = R { 1.0, 1.0 };\nvar G = 0;\nG = f64_to(take(5));\nG = f64_to(Q0 * 2.0);\nG = 1 + zz;\nsyscall(60, 0);\n"
refused S16 "an argument's own error is its one error" "error:<source>:22:10: undefined variable 'zz' (missing include or enum?)" "${V}${Y}r = take(zz * 2.0 + d);\nreturn 0; $X"
refused S13 "an if expression of bare tags is refused as tags alone" "$(tag 22:22 Z 'Z()')\n$(tag 22:33 Z 'Z()')" "${V}${Y}i = te(if (n == 5) { Z } else { Z });\nreturn 0; $X"
echo "K. what stands beside them"
runs K1 "an address, a pointer, a handle, an untyped word" "${V}${Y}var p: *R = &q; var h: R = &q; var u = &q; var K = &q; var EA = &q;\ni = f64_to(take(&q) + take(p) + take(h) + take(u) + take(K) + take((EA)) + q * &q + q * p + q * (&q) + q * u + q * K);\nif (i != 128) { return 1; } return 9; $X"
runs K2 "an if expression with an address in a branch" "${V}${Y}var u = &w; i = tw(0, if (n == 5) { u } else { 0 });\nreturn i; $X"
runs K3 "a *W parameter takes 0" "${V}${Y}return tp(0) + 5; $X"
runs K4 "a number is the word of a struct of 8 bytes" "${V}${Y}return tn(4) + tn(K); $X"
runs K5 "a string is an address, a string const's too" "${V}${Y}return tw(0, \"0123456701234567\\\\t\\\\0\\\\0\\\\0\\\\0\\\\0\\\\0\\\\0\") + tw(0, KS) - 9; $X"
runs K7 "a local that hides a bool const's name, in a closure too" "${V}fn tk(KB, n): i64 { return tw(n, KB); }\n${Y}var KB = &w; var K = &w; var EA = &w; var cap = 3;\nvar c = |x| tw(x, K) + cap; var g = |x| tw(x, KB) + cap; var h = |x| tw(x, EA) + cap; var k = |KB| tw(0, KB) + cap;\nif (tw(0, KB) + tw(0, (KB)) + (w + KB) + tk(&w, 0) != 36) { return 1; }\nif (fncall1(c, 0) + fncall1(g, 0) + fncall1(h, 0) + fncall1(k, &w) != 48) { return 2; } return 9; $X"
runs K6 "a tuple parameter's own rule: a name is an address" "${V}var T0: (i64, i64) = (9, 1);\n${Y}var u = &T0; var K = &T0; if (n == 4) { i = tt(KF); i = tt(d); }\nreturn tt(u) + tt(K) - 9; $X"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((176 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: a struct operator's right operand ends where its grouping says, and a struct parameter takes a struct"
