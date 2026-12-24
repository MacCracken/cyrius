#!/bin/sh
# tests/gates/frontend/struct_operand_refused.sh — 6.7.23
#
# THE RIGHT OPERAND OF AN OPERATOR ON A STRUCT: WHERE IT ENDS, AND WHAT IT MAY BE. The values are tests/tcyr/crossos/
# struct_operator_grouping.tcyr; here are the refusals, and one run per reader of the operand's end, so that a mutant of
# each has a row to turn red (issues/archived/2026-12-19-struct-operators-star-and-slash-group-to-the-right.md).
#
#   G   the operand of `*` and `/` is one factor and the chain goes on with the result, for each reader that asks where it
#       ends: the parse, the field's whole-operand record, a generic operator fn's binding, an inline enum's bare tag.
#       A wrapping form is typed as the plain one (G8 - G14): a generic's `var y: T = a +% b;` of a 16-byte result has no
#       scalar instance (G10 - G12; it compiled through 6.7.22), as `a + b` has none (G13).
#       Through 6.7.22 `a / b / c` was `a / (b / c)`, and `q * q * 2.0` gave 2.0's bits to R_mul as its struct (139)
#   B   parentheses: `a + (b) * c` wraps the term's first factor, not the operand; `a + ((h.f))` wraps all of it, twice.
#       The first dropped `* c` or passed a word as an address, the second looked behind one pair only (139)
#   T   another struct than the operator fn's parameter is refused in any parentheses, as without: one error at the
#       operand, no binary, the next statement's own error still reported. `q + ((p))` and `q + (mkp())` compiled
#   S   a float or a constant given for a struct passed by value over 8 bytes is refused, in an operator, a method, a free
#       call, a named, a tail and a generic one, a variant's payload: one error at the argument that says what it is and
#       what the fn takes. Through 6.7.22 each compiled and the callee copied the struct from that number (139). An
#       inline enum is such a parameter too; its bare tags keep their own refusal, alone (S13). A tuple keeps its own
#       rule, under which a name is an address (tuple_checked.sh R17w12). An argument that reports an error of its own
#       has that one alone (S16, S20-S27): each refusal made inside one is counted (`_err_n`), a repeat too
#   K   what stands beside them runs: an address, a pointer, a handle, an untyped word, a string, a local that hides a
#       constant's name, and a number into a struct of 8 bytes or less, whose word it is
#   R   an operator's struct result is the left operand of the next operator. `v * n % 4` is `(v * n) % 4`, where 6.7.22
#       gave `v * (n % 4)`: it, the shifts and `*| *?` are refused at any size, so that no value changes silently (R1,
#       R2). Over 8 bytes a result is no integer before any operator that does not dispatch, as it is none in parentheses
#       (R3), nor is a struct inside the operand (`v + w % 4`, R4): each compiled, and an address was read from the word
#       (139). R5, R6: the word of an 8-byte result, and a number an operator returns, go on as they did. R7 - R9: in a
#       return the struct's own refusal speaks, once, but for a struct inside the operand (R7: 139 through 6.7.22) and in
#       a fn of 8 bytes, which has none (R8); a result refused for its place at top level is refused once (R9)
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
# mutant: branch_error_uncounted src/frontend/parse/ctrl.cyr _ie_once "    _err_n = _err_n + 1;\n    return" => "    return" -> "S20 "
# mutant: named_arg_uncounted src/frontend/parse/fn/call_named.cyr _pd_eo "    _err_n = _err_n + 1;" => "" -> "S23 "
# mutant: type_args_uncounted src/frontend/parse/fn/generic.cyr _ta_xrefuse "    _err_n = _err_n + 1;" => "" -> "S23 "
# mutant: literal_uncounted src/frontend/parse/expr/undef.cyr _slit_err "    _err_n = _err_n + 1;" => "" -> "S23 "
# mutant: multi_value_uncounted src/frontend/parse/fn/call_args.cyr _mv_struct_err "    _err_n = _err_n + 1;" => "" -> "S24 "
# mutant: tuple_multi_value_uncounted src/frontend/parse/fn/call_args.cyr _tup_arg_mv_err "    _err_n = _err_n + 1;" => "" -> "S24 "
# mutant: tuple_count_uncounted src/frontend/parse/decl/tuple_lit.cyr _tup_arity_err "    _err_n = _err_n + 1;" => "" -> "S24 "
# mutant: u128_uncounted src/frontend/parse/expr/wide.cyr _w128_refuse_at "    _err_n = _err_n + 1;" => "" -> "S24 "
# mutant: private_fn_uncounted src/frontend/parse/fn/call.cyr _vis_check "    _err_n = _err_n + 1;" => "" -> "S25 "
# mutant: private_repeat_uncounted src/frontend/parse/types/lookup.cyr _vis_check_var "_err_n = _err_n + 1; return 1;" => "return 1;" -> "S25 "
# mutant: frame_operand_uncounted src/frontend/parse/expr/term.cyr _refuse_toplevel_op_operand "    _err_n = _err_n + 1;" => "" -> "S26 "
# mutant: frame_vector_uncounted src/frontend/parse/fn/call_args.cyr _svc_toplevel_err "    _err_n = _err_n + 1;" => "" -> "S26 "
# mutant: index_uncounted src/frontend/parse/expr/subscript.cyr _bck_creport "if (er == 1) { _err_n = _err_n + 1; }" => "" -> "S27 "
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
# mutant: result_unjudged src/frontend/parse/expr/term.cyr _PARSE_TERM_IMPL "        _sop_lchk(S, _tbeg, typ, opr);" => "" -> "R1 "
# mutant: small_result_unjudged src/frontend/parse/deref_store.cyr _sop_lchk "    _ssc_pay = opr;" => "    _ssc_pay = 0;" -> "R2 "
# mutant: sum_unjudged src/frontend/parse/expr/pexpr.cyr _PEXPR_IMPL "        _sop_lchk(S, _xbeg, typ, 0);" => "" -> "R3 "
# mutant: operand_head_exempt src/frontend/parse/deref_store.cyr _sop_ctx "if (_sop_rtx == 1 || _tal_binop(n) == 0 || _op_opd_cont(S, ti0, n) == 0) { return 0; }" => "return 0;" -> "R4 "
# mutant: small_result_never_a_word src/frontend/parse/deref_store.cyr _sop_lchk "    if (_op_term_cont(typ) == 0) { opr = 0; }" => "" -> "R5 "
# mutant: return_words_said_over src/frontend/parse/deref_store.cyr _sop_lchk "if (_ret_agg_class(S, _cur_fn_ix) != 0) { return 0; }" => "" -> "R7 "
# mutant: operand_head_left_to_return src/frontend/parse/deref_store.cyr _sop_rchk "if (ti0 != _sop_rti) { if (_ssc_rown(S, ti0) == 1) { return 0; } }" => "if (_ssc_rown(S, ti0) == 1) { return 0; }" -> "R7 "
# mutant: small_return_unjudged src/frontend/parse/deref_store.cyr _sop_lchk "if (_ret_agg_class(S, _cur_fn_ix) != 0) { return 0; }" => "return 0;" -> "R8 "
# mutant: place_then_word src/frontend/parse/expr/term.cyr _EMIT_OP_DISPATCH_AGG "if (_tsc_n != tn) { _sop_rtx = 1; }" => "" -> "R9 "
set -u
G=struct_operand_refused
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

GB='struct B { v: i64; }\nstruct Q { a: i64; b: i64; }\nfn mkq(v): Q { var q: Q; q.a = v; q.b = 0; return q; }\nfn B_add(l: B, r: B): Q { return mkq(l.v + r.v); }\nfn B_sub(l: B, r: B): Q { return mkq(l.v - r.v); }\nfn B_mul(l: B, r: B): Q { return mkq(l.v * r.v); }\n'
GM='fn main(): i64 { var a = B { 2 }; var b = B { 1 }; var q = mkq(1); return'
GE="has no i64 (or other scalar) instance: it uses its type parameter as a struct (a '.field' on a T-typed value, \`&x\` of one returned as a struct, or a struct over 8 bytes stored in one or returned through one — directly or in a generic it forwards T to) — pass a struct argument, or name a struct type argument"
for p in "G10 +%" "G11 -%" "G12 *%" "G13 +"; do
    refused "${p%% *}" "var y: T = a ${p#* } b at a scalar T: the result is a struct of 16 bytes" "error:<source>:8:77: generic 'g' $GE" "${GB}fn g<T>(x: T, a: B, b: B): i64 { var y: T = a ${p#* } b; return 3; }\n${GM} g(5, a, b); $X"
done
runs G14 "... and at that struct it is one" "${GB}fn g<T>(x: T, a: B, b: B): T { var y: T = a +% b; return y; }\nfn h<T>(x: T, a: B, b: B): T { var y: T = a *% b; return y; }\n${GM} g<Q>(q, a, b).a + h<Q>(q, a, b).a + 4; $X"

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
mix() { printf '%s' "error:<source>:$1: if expression branches differ in type: $2 here, $3 before it"; }
BIGW="an if expression branch cannot be a struct value over 8 bytes: struct 'W' - branch on a pointer (\`&x\`, or a \`*T\` value)"
refused S20 "... an if expression's, whose branches differ" "$(mix 23:35 'an integer' 'an f64')\n$(mix 24:37 'an integer' 'an f64')\n$(mix 25:38 'an integer' 'an f64')\n$(mix 26:35 'an f64' 'an f32')\n$(mix 27:40 'an integer' 'an f64')" "${V}fn fa(a: f64): f64 { return a; }\n${Y}r = take(if (n == 5) { d } else { 5 });\nr = take(if (n == 5) { 2.0 } else { &q });\nr = q * ((if (n == 5) { 2.0 } else { 3 }) * 2.0);\nr = take(if (n == 5) { f } else { d });\nr = take(fa(if (n == 5) { 2.0 } else { 3 }));\nreturn 0; $X"
refused S21 "... whose branch is a struct over 8 bytes" "error:<source>:22:24: $BIGW\nerror:<source>:23:35: $BIGW" "${V}${Y}r = take(if (n == 5) { w } else { d });\nr = take(if (n == 5) { d } else { mw(1) });\nreturn 0; $X"
refused S22 "... in a generic's base and instances, an #inline body and a generic small enough to be replayed" "$(mix 21:82 'an integer' 'an f64')\n$(mix 23:73 'an integer' 'an f64')\n$(mix 24:62 'an integer' 'an f64')" "${V}fn ga<T>(x: T, n): i64 { var d: f64 = 2.0; var r = take(if (n == 5) { d } else { 5 }); return 0; }\n#inline\nfn ia(n): i64 { var d: f64 = 2.0; var r = take(if (n == 5) { d } else { 5 }); return 0; }\nfn gs<T>(n: T): f64 { return take(if (n == 1) { 2.0 } else { 5 }); }\n${Y}gs(1); gs(2); gs<i32>(3); ga(1, 2); ga<i32>(1, 2); ga<f64>(d, 2); ia(1); ia(2);\nreturn 0; $X"
refused S23 "... a call's own: a name, a count of type arguments, a struct literal" "error:<source>:24:13: 'fa' has no parameter named 'b' - its parameters are: a\nerror:<source>:25:19: 'gid' takes 1 type argument, 2 given\nerror:<source>:26:13: a struct literal is an initializer: declare \`var t: W = W { .. };\` and assign or pass t" "${V}fn fa(a: f64): f64 { return a; }\nfn gid<T>(x: T): T { return x; }\n${Y}r = take(fa(b: 2.0));\nr = take(gid<f64, f64>(2.0));\nr = take(fa(W { 1, 2, 3 }));\nreturn 0; $X"
refused S24 "... a multi-value call, a tuple literal's count, a u128's operator" "error:<source>:25:13: a multi-value call 'pr' is not a struct 'W' argument - bind it first: \`var a, b = pr(..);\`\nerror:<source>:26:13: a multi-value call 'pr' is not a tuple argument - bind it first: \`var t: (i64, i64) = pr(..);\`, then pass \`t\`\nerror:<source>:27:13: tuple (i64, i64) has 2 elements - this literal has 3\nerror:<source>:28:29: \`*\` on u128 'u' is refused - it is not implemented for u128 yet (only \`+\` and \`-\` are; lib/bayan.cyr's bayan_u128_* helpers cover the rest)" "${V}fn fw(a: W): f64 { return 1.0; }\nfn ft(t: (i64, i64)): f64 { return 1.0; }\nfn pr() { return (1, 2); }\n${Y}r = take(fw(pr()));\nr = take(ft(pr()));\nr = take(ft((1, 2, 3)));\nvar u: u128 = 5; r = take(u * 2.0);\nreturn 0; $X"
printf 'private\nvar pv: f64 = 2.0;\nconst PB = true;\nfn pf(): f64 { return 2.0; }\n' > "$T/priv.inc.cyr"
pv() { printf '%s' "error:<source>:$1: '$2' is private to its file"; }
export CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1
refused S25 "... another file's private fn, global and const" "$(pv 23:13 pf)\n$(pv 24:10 pv)\n$(pv 25:10 PB)\n$(pv 26:11 PB)\n$(pv 27:12 pf)" "include \"$T/priv.inc.cyr\"\n${V}${Y}r = take(pf());\nr = take(pv);\nr = take(PB);\nr = take(!PB);\nr = q * pf();\nreturn 0; $X"
unset CYRIUS_ALLOW_ABSOLUTE_INCLUDES
NF="and a struct value that is not a variable needs a fn's frame to hold it — name it in a variable, or compute it inside a fn"
refused S26 "... at top level, an operand or a vector that needs a frame" "error:<source>:25:18: the left operand of 'R.mul' is passed by address (a \`*\` parameter), $NF\nerror:<source>:26:13: 'mkv' returns a vector by value, and a vector result needs storage in a fn's frame - call it inside a fn" "${V}fn mkr(): R { var r: R; return r; }\nfn fv(v: f64v2): f64 { return 1.0; }\nfn mkv(): f64v2 { var v: f64v2; return v; }\nvar Q = R { 1.0, 2.0 }; var G: f64 = 0.0;\nG = take(mkr() * Q);\nG = take(fv(mkv()));\nsyscall(60, 0);\n"
export CYRIUS_BOUNDS=1
refused S27 "... an index out of range, under the bounds-checked mode" "error:<source>:22:26: index 5 is out of range [0, 2) for 'a' (the bounds-checked mode; inside @unsafe { } it is a warning)" "${V}${Y}var a: f64[2]; r = take(a[5]);\nreturn 0; $X"
unset CYRIUS_BOUNDS
refused S13 "an if expression of bare tags is refused as tags alone" "$(tag 22:22 Z 'Z()')\n$(tag 22:33 Z 'Z()')" "${V}${Y}i = te(if (n == 5) { Z } else { Z });\nreturn 0; $X"
echo "R. an operator's struct result before the next operator"
W='include "lib/overflow.cyr"\nstruct W { a: i64; b: i64; }\nstruct E { a: i64; }\nfn W_mul(l: W, k: i64): W { var r: W; r.a = l.a * k; r.b = 0; return r; }\nfn W_div(l: W, k: i64): W { var r: W; r.a = l.a / k; r.b = 0; return r; }\nfn W_add(l: W, r: W): W { var q: W; q.a = l.a + r.a; q.b = 0; return q; }\nfn E_mul(l: E, k: i64): E { var r: E; r.a = l.a * k; return r; }\nfn E_add(l: E, r: E): E { var q: E; q.a = l.a + r.a; return q; }\nstruct I { a: i64; b: i64; }\nfn I_mul(l: I, r: I): i64 { return l.a * r.a + l.b * r.b; }\nfn I_add(l: I, r: I): i64 { return l.a + r.a; }\nfn tw(w: W): i64 { return w.a; }\nfn te(w: E): i64 { return w.a; }\n'
U='fn main(): i64 { var v = W { 8, 0 }; var e = E { 8 }; var n = 6; var r: W = v; var i = 0;\n'
# ng <line:col> <fn> <struct> [<operator>, at a grouping that moved]
ng() { printf '%s' "error:<source>:$1: a struct value cannot be used as an integer - '$2' returns the struct '$3'"; [ $# -lt 4 ] || printf '%s' ", the left operand of '$4' - operators on structs group left to right, as on numbers: parenthesise the right operand to compute it first"; }
refused R1 "v * n % 4, <<, >>, >>>, *|, *?, v / n % 4, and an argument" "$(ng 16:5 W_mul W '%')\n$(ng 17:5 W_mul W '<<')\n$(ng 18:5 W_mul W '>>')\n$(ng 19:5 W_mul W '>>>')\n$(ng 20:5 W_mul W '*|')\n$(ng 21:5 W_mul W '*?')\n$(ng 22:5 W_div W '%')\n$(ng 23:8 W_mul W '%')" "${W}${U}\nr = v * n % 4;\nr = v * n << 4;\nr = v * n >> 4;\nr = v * n >>> 4;\nr = v * n *| 4;\nr = v * n *? 4;\nr = v / n % 4;\ni = tw(v * n % 4);\nreturn i; $X"
refused R2 "... and of 8 bytes" "$(ng 16:5 E_mul E '%')\n$(ng 17:5 E_mul E '>>')\n$(ng 18:8 E_mul E '<<')" "${W}${U}\ni = e * n % 4;\ne = e * n >> 4;\ni = te(e * n << 4);\nreturn i; $X"
refused R3 "over 8 bytes: v + v & 3, |, ^, ==, <, +|, v * n & 3, if (v + v && n)" "$(ng 16:5 W_add W)\n$(ng 17:5 W_add W)\n$(ng 18:5 W_add W)\n$(ng 19:5 W_add W)\n$(ng 20:5 W_add W)\n$(ng 21:5 W_add W)\n$(ng 22:5 W_mul W)\n$(ng 23:5 W_add W)" "${W}${U}\nr = v + v & 3;\nr = v + v | 3;\nr = v + v ^ 3;\ni = v + v == v;\ni = v + v < 9;\ni = v + v +| 9;\ni = v * n & 3;\nif (v + v && n) { i = 1; }\nreturn i; $X"
refused R4 "a struct inside the operand: v + r % 4, v + r << 1" "error:<source>:16:9: a struct value cannot be used as an integer - 'r' is the struct 'W'\nerror:<source>:17:9: a struct value cannot be used as an integer - 'r' is the struct 'W'" "${W}${U}\nr = v + r % 4;\nr = v + r << 1;\nreturn i; $X"
SR="struct-return fn: return must be a local, a global or a field of the fn's struct, or a call to a fn returning it"
refused R7 "in a return: v + v & 3 in the return's words; v + v % 4, v * n % 4 in these, of 16 and 24 bytes" "error:<source>:14:42: $SR\n$(ng 15:33 W_mul W '%')\nerror:<source>:16:29: a struct value cannot be used as an integer - 'v' is the struct 'W'\nerror:<source>:19:29: a struct value cannot be used as an integer - 'v' is the struct 'G'" "${W}fn ra(v: W, n: i64): W { return v + v & 3; }\nfn rb(v: W, n: i64): W { return v * n % 4; }\nfn rc(v: W): W { return v + v % 4; }\nstruct G { a: i64; b: i64; c: i64; }\nfn G_add(l: G, r: G): G { var q: G; q.a = l.a + r.a; return q; }\nfn rd(v: G): G { return v + v % 4; }\n${U}return i; $X"
refused R8 "... and from a fn of 8 bytes: v + v & 3, (v + v) & 3" "$(ng 14:25 W_add W)\n$(ng 15:26 W_add W)" "${W}fn ra(v: W): E { return v + v & 3; }\nfn rb(v: W): E { return (v + v) & 3; }\n${U}return i; $X"
refused R9 "at top level, a result of 24 bytes and a struct inside its operand: one error" "error:<source>:18:9: 'G_add' returns a struct by value, and a struct result needs storage in a fn's frame — call it inside a fn" "${W}struct G { a: i64; b: i64; c: i64; }\nfn G_add(l: G, r: G): G { var q: G; q.a = l.a + r.a; return q; }\nvar v = G { 8, 0, 0 };\nvar x = 0;\nx = v + v % 4;\nsyscall(60, 0);\n"
runs R5 "v * (n % 4) is 16; of 8 bytes (e * n) % 5 is 3, e * n & 7 is 0, e + e % 5 is 11" "${W}${U}r = v * (n % 4); i = (e * n) % 5 + (e * n & 7) + te(e + e % 5) + r.a; return i - 21; $X"
runs R6 "a number an operator returns: q * q % 4, q * q >> 1, q + q & 6, q + q == 6" "${W}${U}var q = I { 3, 4 }; i = q * q % 4 + (q * q >> 1) + (q + q & 6); if (q + q == 6) { i = i + 1; } return i - 11; $X"
echo "K. what stands beside them"
runs K1 "an address, a pointer, a handle, an untyped word" "${V}${Y}var p: *R = &q; var h: R = &q; var u = &q; var K = &q; var EA = &q;\ni = f64_to(take(&q) + take(p) + take(h) + take(u) + take(K) + take((EA)) + q * &q + q * p + q * (&q) + q * u + q * K);\nif (i != 128) { return 1; } return 9; $X"
runs K2 "an if expression with an address in a branch" "${V}${Y}var u = &w; i = tw(0, if (n == 5) { u } else { 0 });\nreturn i; $X"
runs K3 "a *W parameter takes 0" "${V}${Y}return tp(0) + 5; $X"
runs K4 "a number is the word of a struct of 8 bytes" "${V}${Y}return tn(4) + tn(K); $X"
runs K5 "a string is an address, a string const's too" "${V}${Y}return tw(0, \"0123456701234567\\\\t\\\\0\\\\0\\\\0\\\\0\\\\0\\\\0\\\\0\") + tw(0, KS) - 9; $X"
runs K7 "a local that hides a bool const's name, in a closure too" "${V}fn tk(KB, n): i64 { return tw(n, KB); }\n${Y}var KB = &w; var K = &w; var EA = &w; var cap = 3;\nvar c = |x| tw(x, K) + cap; var g = |x| tw(x, KB) + cap; var h = |x| tw(x, EA) + cap; var k = |KB| tw(0, KB) + cap;\nif (tw(0, KB) + tw(0, (KB)) + (w + KB) + tk(&w, 0) != 36) { return 1; }\nif (fncall1(c, 0) + fncall1(g, 0) + fncall1(h, 0) + fncall1(k, &w) != 48) { return 2; } return 9; $X"
runs K6 "a tuple parameter's own rule: a name is an address" "${V}var T0: (i64, i64) = (9, 1);\n${Y}var u = &T0; var K = &T0; if (n == 4) { i = tt(KF); i = tt(d); }\nreturn tt(u) + tt(K) - 9; $X"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((264 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
if [ "$SKIPS" -gt 0 ]; then echo "SKIP: $G — $SKIPS run(s) of the aarch64 leg could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a struct operator's right operand ends where its grouping says, and a struct parameter takes a struct"
