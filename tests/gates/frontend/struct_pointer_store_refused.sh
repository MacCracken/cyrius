#!/bin/sh
# tests/gates/frontend/struct_pointer_store_refused.sh — 6.8.6
#
# A POINTER TO ONE STRUCT IS NOT STORED IN A POINTER TO ANOTHER (the user's D1 of 6.8.6, 2026-12-28;
# docs/development/issues/archived/2026-12-28-a-pointer-to-another-struct-is-stored-in-a-typed-pointer-unchecked.md).
#
# THE DEFECT (6.8.5 and before). `var s: *Size = &at;` with `at` a `Pos` compiled with no message, and `s.w` read at.y:
# the filed program exits 7. `width(&at)` is refused since 6.7.16 (D97), and storing the pointer first was a way past it.
# A pointer of another DEPTH was refused in a declaration and an assignment alone (6.7.17's D107).
#
# ROWS (each program's exit status and every error and warning line it gets, on every target)
#   R0  the filed program, and the way out it names: an untyped name
#   D A F L S R M  where a pointer is stored: a declaration, an assignment, a field, an element of a literal, `*pp = ..`,
#       a return (each value of several), `a, b = f();`. Another struct, and another depth. One error each, at the value
#   H I N  what the value is: a handle, a branch of an if value, a pointer stepped (it names the way to a field's address:
#       6.7.21's warning, an error now where the slot points to a struct; agent default a5)
#   T   an argument asks the same question: a branch, a `: Str` method (agent default a7)
#   G   a generic: right at P is right; wrong at the type it is used at, or at every type, is refused, once
#   C   what a generic call or a generic method gives (`o.m(&b)` of a `: *Bx<T>`, `h.p.m<i64>(5)`), read before it is compiled
#   K   what is taken as before: the same struct, an untyped name (of another struct's memory into a handle too, where a pointer to it is
#       refused since 6.8.7 and a handle of it since 6.8.8: refused_in_every_spelling.sh, HR, HH), `0`, a payload bound to its own struct
#
# The values the right programs compute, on real machines too: tests/tcyr/crossos/struct_pointer_stores.tcyr.
#
# mutant: depth_alone src/frontend/parse/types/ptr_ann.cyr _ppd_bad "if (sa == ds) { if (_pa_d == dd) { return 0; } }" => "if (_pa_d == dd) { return 0; }" -> "R0 (x86"
# mutant: handle_unread src/frontend/parse/types/ptr_ann.cyr _ppd_bad "sa = _hl_hdl(S, b, be);" => "sa = 0;" -> "D9 (x86"
# mutant: handle_behind_two_stars src/frontend/parse/types/ptr_ann.cyr _ppd_bad "        if (dd > 1) { return 0; }\n" => "" -> "K10 (x86"
# mutant: branches_unread src/frontend/parse/types/ptr_ann.cyr _ppd_bad "    if (TOKTYP(S, b) == 15) { return _ppd_ie(S, b, be, ds, dd); }\n" => "" -> "A2 (x86"
# mutant: first_branch_alone src/frontend/parse/types/ptr_ann.cyr _ppd_ie "if (t > 0) { return t; }" => "return t;" -> "S2 (x86"
# mutant: payload_judged src/frontend/parse/types/ptr_ann.cyr _ppd_val "    if (_eu_hold != 0) { return 0; }" => "" -> "K5 (x86"
# mutant: warned_too src/frontend/parse/types/ptr_ann.cyr _ppd_say "    _tp_refd_at = b;" => "" -> "I2 (x86"
# mutant: step_warned_too src/frontend/parse/decl/gvar_init.cyr _tps_warn "    if (_tp_refd_at >= st) { if (_tp_refd_at < e) { return 0; } }" => "" -> "N1 (x86"
# mutant: step_unadvised src/frontend/parse/types/ptr_ann.cyr _ppd_say "    if (d + h == dd) { _tps_adv_at(S, b, pe); }\n" => "" -> "F2 (x86"
# mutant: no_step_advised src/frontend/parse/decl/gvar_init.cyr _tps_adv_at "    if (_tps_step0(S, a, k, pe) == 1) { return 0; }\n" => "" -> "D5 (x86"
# mutant: said_at_once src/frontend/parse/types/ptr_ann.cyr _ppd_say "    if (d == dd) { w = _ppd_hold(S, sa, ds); }\n" => "" -> "G1 (x86"
# mutant: depth_held src/frontend/parse/types/ptr_ann.cyr _ppd_say "    if (d == dd) { w = _ppd_hold(S, sa, ds); }" => "    w = _ppd_hold(S, sa, ds);" -> "G7 (x86"
# mutant: no_type_mends src/frontend/parse/types/ptr_ann.cyr _ppd_mend "if (a == b || a == 0 - 8 || b == 0 - 8) { return 1; }" => "if (a == b) { return 1; }" -> "G1 (x86"
# mutant: base_is_no_generic src/frontend/parse/types/ptr_ann.cyr _ppd_gen "    return c;" => "    return 0;" -> "G1 (x86"
# mutant: name_unasked src/frontend/parse/assign_copy.cyr _try_aggregate_copy_assign "    if (_ppd_asg(S, noff, term) == 1) { return 0; }" => "" -> "A1 (x86"
# mutant: said_and_copied src/frontend/parse/assign_copy.cyr _try_aggregate_copy_assign "    if (_ppd_asg(S, noff, term) == 1) { return 0; }" => "    _ppd_asg(S, noff, term);" -> "A5 (x86"
# mutant: field_unasked src/frontend/parse/decl/field.cyr _fst_on "    _ppd_fld(S, GTI(S), _hl_dx_end(S, GTI(S), term), GTI(S) - 1, _rlf_si, _rlf_fi);" => "" -> "F1 (x86"
# mutant: field_of_the_instance src/frontend/parse/decl/field.cyr _fst_on "    _rlf_put(lfd);" => "" -> "F7 (x86"
# mutant: element_unasked src/frontend/parse/decl/struct_lit.cyr EMIT_STRUCT_FIELD_W "                _ppd_fld(S, t0, GTI(S), 0, lsi, lfi);" => "" -> "F5 (x86"
# mutant: element_of_the_closure src/frontend/parse/decl/struct_lit.cyr EMIT_STRUCT_FIELD_W "_ppd_fld(S, t0, GTI(S), 0, lsi, lfi);" => "_ppd_fld(S, t0, GTI(S), 0, lsi, _sfw_fi);" -> "L6 (x86"
# mutant: first_leaf_unasked src/frontend/parse/decl/struct_lit.cyr _spi_expr "    _ppd_fld(S, st, GTI(S), 0, _spi_first_si, _spi_first_fi);" => "" -> "L3 (x86"
# mutant: store_unasked src/frontend/parse/deref_store.cyr _deref_store "    _ppd_der(S, d + 1, oe, term);" => "" -> "S1 (x86"
# mutant: return_unasked src/frontend/parse/fn/ret.cyr PARSE_RETURN "    _ppd_ret(S, st);" => "" -> "R1 (x86"
# mutant: element_of_several_unasked src/frontend/parse/expr/stamp.cyr _bx_pcmpe_mret "    _ppd_mret(S, k, t);" => "" -> "R4 (x86"
# mutant: ret2_unasked src/frontend/parse/expr/intrin.cyr PARSE_SIMD_EXT "        _ppd_mret(S, 1, r2v);\n" => "" -> "R4 (x86"
# mutant: handed_on_unasked src/frontend/parse/types/ptr_ann.cyr _ppd_ret "    if (TOKTYP(S, c + 1) == 10) { return _ppd_rfwd(S, st, c + 1); }\n" => "" -> "R5 (x86"
# mutant: list_unasked src/frontend/parse/stmt.cyr _masg_stmt "    _ppd_masg(S, t0, n, fi);" => "" -> "M1 (x86"
# mutant: callee_unbound src/frontend/parse/types/ptr_ann.cyr _ppd_cel "    _bind_inl_generic(S, fi, 0 - 8, 0 - 8);\n" => "" -> "M2 (x86"
# mutant: call_said_at_once src/frontend/parse/types/ptr_ann.cyr _ppd_csay "    if (d == dd) { w = _ppd_hold(S, sa, ds); }\n" => "" -> "G3 (x86"
# mutant: last_definition_judges src/frontend/parse/decl/vector.cyr _vsc_rt_at "    if (_rdef_loser(S, _cur_fn_ix) == 1) { o = _gen_open_at(S, _rpd_ti); }" => "" -> "K7 (x86"
# mutant: t_behind_two_stars src/frontend/parse/types/ptr_ann.cyr _ppd_ann "        if (t <= 0) { if (_fld_tp_struct(S, ann + d) == 1) { t = _tp_resolve(S, TOKVAL(S, ann + d)); } }\n" => "" -> "G4 (x86"
# mutant: bindings_overwritten src/frontend/parse/decl/handle.cyr _gen_call_targs "        c0 = _gen_infer_tp(S, fi, o, 0);\n        c1 = _gen_infer_tp(S, fi, o, 1);\n        _gi_sc = sg;\n    }\n    _gct_c0 = c0;\n" => "        _gct_c0 = _gen_infer_tp(S, fi, o, 0);\n        c1 = _gen_infer_tp(S, fi, o, 1);\n        _gi_sc = sg;\n    }\n    if (o != b + 1) { _gct_c0 = c0; }\n" -> "C1 (x86"
# mutant: method_of_the_template src/frontend/parse/decl/handle.cyr _hl_psteps "t = _mch_pres(S, mf, rs, i + 1, mo);" => "t = _hl_fn_psid(mf);" -> "C2 (x86"
# mutant: step_of_the_template src/frontend/parse/decl/vector.cyr _mch_mres "return _mch_pres(S, mf, sid, nt, o);" => "return _hl_fn_psid(mf);" -> "C4 (x86"
# mutant: argument_of_the_template src/frontend/parse/decl/vector.cyr _acv_mptr "return _mch_pres(S, mf, rs, nt, o);" => "return _hl_fn_psid(mf);" -> "C4 (x86"
# mutant: binding_not_read_is_none src/frontend/parse/decl/vector.cyr _mch_bind2 "    if (c0 == 0) { c0 = 0 - 8; }\n" => "" -> "C15 (x86"
# mutant: second_binding_is_none src/frontend/parse/decl/vector.cyr _mch_bind2 "        if (c1 == 0) { c1 = 0 - 8; }\n" => "" -> "C15 (x86"
# mutant: scalar_binding_of_the_template src/frontend/parse/decl/vector.cyr _mch_gres "            if (s > 0) { return s; }\n" => "" -> "C5 (x86"
# mutant: pointer_call_unread src/frontend/parse/decl/handle.cyr _gu_ircs "{ return _gu_ircp(S, fi, r); }" => "{ _gu_miss = 1; return r; }" -> "C5 (x86"
# mutant: pointed_scalar_unread src/frontend/parse/decl/handle.cyr _gu_ircp "            if (w > 0) { return _ic_pscalar(w); }\n" => "" -> "C5 (x86"
# mutant: carrier_call_unread src/frontend/parse/fn/generic.cyr _gsc_call "{ return _gen_call_psid(S, a, o, gf); }" => "{ }" -> "C2 (x86"
# mutant: locals_unread src/frontend/parse/decl/handle.cyr _gu_ircs "    if (GINFN(S) == 1) { return _gu_ircf(S, fi, r); }\n" => "" -> "C2 (x86"
# mutant: float_binding_unread src/frontend/parse/decl/handle.cyr _gu_ircf "    if (t == 0 - 9 || t == 0 - 10) { return t; }\n" => "" -> "C5 (x86"
# mutant: no_type_argument_kept src/frontend/parse/fn/impl.cyr _infer_conc_at "                if (_ic_ret <= 0 - 16) { return 0 - 8; }\n" => "" -> "C10 (x86"
# mutant: scalar_beside_a_struct_is_i64 src/frontend/parse/decl/vector.cyr _mch_gres "    if (c0 != 0) { if (c1 != 0 || two == 0) {" => "    if (c0 < 0) { if (c1 < 0 || two == 0) {" -> "C12 (x86"
# mutant: scalar_pointer_is_i64 src/frontend/parse/decl/vector.cyr _acv_meth "return _acv_mpsc(S, mf, rs, nt, o);" => "return 0 - 8;" -> "C6 (x86"
# mutant: fixed_pointer_is_i64 src/frontend/parse/decl/vector.cyr _acv_mpsc "return _ic_pscalar(_fn_ret_ps(mf));" => "return 0 - 8;" -> "C6 (x86"
# mutant: chain_head_lost src/frontend/parse/decl/handle.cyr _gz_split "                i = i + 2;\n                continue;\n" => "                opd = 0;\n" -> "C7 (x86"
# mutant: argument_asks_no_branch src/frontend/parse/types/ptr_ann.cyr _pa_chk "        sa = _ppd_bad(S, a, e, sp, dw);\n" => "" -> "T1 (x86"
# mutant: argument_said_twice src/frontend/parse/types/ptr_ann.cyr _pa_chk "        if (_tn_has(_pa_b) == 1) { return 0; }" => "" -> "T4 (x86"
# mutant: argument_said_at_once src/frontend/parse/types/ptr_ann.cyr _pa_chk "    var w = _ppd_hold(S, sa, sp);" => "    var w = 0;" -> "T5 (x86"
# mutant: any_two_mend src/frontend/parse/types/ptr_ann.cyr _ppd_mend "if (g == 0 || g != _ppd_gen(S, b)) { return 0; }" => "if (g == 0 && _ppd_gen(S, b) == 0) { return 0; }" -> "T9 (x86"
# mutant: arguments_unread src/frontend/parse/types/ptr_ann.cyr _ppd_mend "    if (_ppd_mend(S, _ppd_garg(S, a, g, 0), _ppd_garg(S, b, g, 0)) == 0) { return 0; }\n    return _ppd_mend(S, _ppd_garg(S, a, g, 1), _ppd_garg(S, b, g, 1));" => "    return 1;" -> "T9 (x86"
# mutant: argument_of_t_unread src/frontend/parse/fn/stub_copy.cyr _gk_gcall "if (vec_get(v, k * 5 + 2) != 2 && _gk_pcarr(S, op, px) == 1) {" => "if (0 == 1) {" -> "T9 (x86"
# mutant: argument_right_at_none src/frontend/parse/fn/stub_copy.cyr _gk_gcall "{ _gk_cu = 1; }" => "{ }" -> "T8 (x86"
# mutant: argument_with_t_unknown src/frontend/parse/fn/stub_copy.cyr _gk_pcarr "    if (_gk_qt < 0) { return 0; }\n" => "" -> "T8 (x86"
#
set -u
G=struct_pointer_store_refused
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
skips=0
hung=0   # 1 = a program did not end (red): the rest are compiled, and not run
mkdir -p "$T/cc"

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; skips=$((skips + 1)); }
done

# row <id> <what> <exit status, or no: refused> <the lines wanted, `-` none> <source>
row() {
    printf '%b' "$5" > "$T/p.cyr"
    : > "$T/want"
    [ "$4" = - ] || printf '%s\n' "$4" > "$T/want"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        grep -aE '^(error|warning):' "$T/err" > "$T/got" || true
        if ! cmp -s "$T/got" "$T/want"; then
            bad "$1 ($leg): $2: rc $rc, not as wanted: $(diff "$T/want" "$T/got" | grep '^[<>]' | cut -c1-200 | head -3 | tr '\n' '|')"
            continue
        fi
        if [ "$3" = no ]; then
            if [ "$rc" = 0 ] || [ -s "$T/p.$leg" ]; then bad "$1 ($leg): $2: BUILT"; else ok "$1 ($leg): $2: refused"; fi
            continue
        fi
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        [ "$hung" = 0 ] || continue
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        [ "$x" -ne 124 ] || hung=1
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
        rm -f "$T/p.$leg.exe"
    done
}

# The lines, each from its place `line:column`. The last word is how it ends: a pointer to another struct when left out.
DT=" - a pointer to a different struct type"
DD=" - a pointer of another depth"
BR='an if expression branch cannot be a struct value over 8 bytes: struct '\''Z'\'' - branch on a pointer (`&x`, or a `*T` value)'
adv() { printf '%s' "$DT - for a field's address add \`offsetof(Z, f)\` to an untyped copy (\`var a = $1; a + offsetof(Z, f)\`)"; }
X() { printf 'error:<source>:%s: %s\n' "$1" "$2"; }
N() { printf 'warning:<source>:%s: assigning non-pointer to typed pointer\n' "$1"; }
W() { printf "warning:<source>:%s: duplicate fn '%s' (last definition wins; first defined in <source>)\n" "$1" "$2"; }
I() { X "$1" "cannot initialise '$2: $3' from '$4', a '$5'${6:-$DT}"; }                      # name, its type, value, its type
A() { X "$1" "cannot assign '$2: $3' from '$4', a '$5'${6:-$DT}"; }
IH() { I "$1" "$2" "$3" "$4', a handle of '$5" "" "$DT" | sed "s/', a ''/'/"; }                # ... a handle of that struct
AH() { A "$1" "$2" "$3" "$4', a handle of '$5" "" "$DT" | sed "s/', a ''/'/"; }
R() { X "$1" "cannot return '$2', a '$3', from '$4', which returns '$5'${6:-$DT}"; }          # value, its type, fn, its type
V() { X "$1" "cannot return '$2', a '$3', as value $4 of '$5', a '$6'${7:-$DT}"; }            # ... its value number $4
F() { X "$1" "cannot return value $2 of '$3', a '$4', as value $5 of '$6', a '$7'${8:-$DT}"; }  # a call handed on
C() { X "$1" "cannot assign '$2: $3' from value $4 of '$5', a '$6'${7:-$DT}"; }               # a, b = f();
P() { X "$1" "cannot pass '$2' to a parameter of a different struct type in a call to '$3'"; }
Q() { X "$1" "cannot pass '$2', a '$3', to a '$4' parameter in a call to '$5'$DD"; }

P1='struct P { a; b; } struct Z { y; x; } struct S8 { w; } struct Str { d; n; } struct H { p: *P; k; pp: **P; } '\
'struct O { h: H; n; } struct Hz { q: *Z; s: Str; } struct Bx<T> { v: T; n; }\n'
P2='enum E: union { V(P); A(*P); N(i64); } union U { p: *P; i: i64; } var gz: Z = Z { 1, 2 }; var gq: *Z = 0; '\
'var gp: *P = 0; var gs: S8 = 3;\n'
P3='fn take(p: *P): i64 { return p.b; } fn take2(p: **P): i64 { return 0; } fn tby(p: P): i64 { return p.b; } '\
'fn mkz(): *Z { return &gz; } fn mkpp(): **P { return 0; } fn mkh(): *H { return 0; } fn mkstr(): Str { '\
'var s: Str = 0; return s; }\n'
P4='impl Z { fn zp(self): *Z { return self; } fn str(self): Str { var s: Str = 0; return s; } }\n'
PRE="$P1$P2$P3$P4"
LOC='fn main(): i64 { var c = 1; var z = Z { 1, 2 }; var o = P { 3, 6 }; var q: *Z = &z; var qq: **Z = &q; '\
'var p: *P = &o; var pp: **P = &p; var h: H = H { &o, 1, &p }; var hz: Hz = Hz { &z, 0 }; var u: U; '\
'var e: E = N(4); var hh: S8 = 5; var s: Str = 0; var i = 0;\n'
GEN='fn tk<T>(b: *Bx<T>): i64 { return b.n; } fn tv<T>(b: Bx<T>): i64 { return b.n; } struct D2<T, U> { t: T; u: U; '\
'} struct HB<T> { b: *Bx<T>; k; }\n'
AL='include "lib/alloc.cyr"\n'
# m <statements> [<what is returned>] [<lines above main>]: main, its variables on one line and the statements on the next
m() { printf '%s' "$PRE${3:-}$LOC$1\\nreturn ${2:-0}; }\\n"; }
# g <generic fns> <statements>
g() { m "$2" 0 "$GEN$1"; }

echo "R0. the filed program"
SZ='include "lib/syscalls.cyr"\nstruct Size { w; h; }\nstruct Pos { y; x; }\nfn width(s: *Size): i64 { return s.w; }\n'
SM='fn main(): i64 {\n    var at = Pos { 7, 3 };\n'
SE='    return width(s);\n}\nsys_exit_group(main());\n'
row R0 "as it was filed" no "$(I 7:20 s '*Size' '&at' '*Pos')" "$SZ$SM"'    var s: *Size = &at;\n'"$SE"
row R0w "... through an untyped name" 7 "$(N 8:21)" "$SZ$SM"'    var a = &at;\n    var s: *Size = a;\n'"$SE"

echo "D. a declaration: in a fn, at top level, in the declaration zone, a for init, a closure"
row D1 "a *Z by its name" no "$(I 6:13 r '*P' q '*Z')" "$(m 'var r: *P = q;')"
row D2 "&z" no "$(I 6:13 r '*P' '&z' '*Z')" "$(m 'var r: *P = &z;')"
row D3 "the zone: a global" no "$(I 5:13 r '*P' '&gz' '*Z'; I 6:13 t '*P' gq '*Z')" \
    "$PRE"'var r: *P = &gz;\nvar t: *P = gq;\n'
row D4 "after a statement" no "$(I 6:13 r '*P' '&gz' '*Z'; I 7:13 t '*P' gq '*Z')" \
    "$PRE"'gq = 0;\nvar r: *P = &gz;\nvar t: *P = gq;\n'
row D5 "a call, a method, *qq, a field, q + 0, (q)" no \
    "$(I 6:14 a1 '*P' 'mkz()' '*Z'; I 6:34 a2 '*P' 'q.zp()' '*Z'; I 6:55 a3 '*P' '*qq' '*Z'
    I 6:73 a4 '*P' hz.q '*Z'; I 6:92 a5 '*P' 'q + 0' '*Z'; I 6:114 a6 '*P' q '*Z')" \
    "$(m 'var a1: *P = mkz(); var a2: *P = q.zp(); var a3: *P = *qq; var a4: *P = hz.q; var a5: *P = q + 0; '\
'var a6: *P = ((q));')"
row D6 "a for init" no "$(I 6:18 r '*P' q '*Z')" "$(m 'for (var r: *P = q; c < 1; c += 1) { }')"
row D7 "a closure and what it captured" no "$(I 7:27 r '*P' q '*Z')" \
    "$AL""$(m 'var f = |x| { var r: *P = q; return x; };')"
row D8 "a union, an inline enum, a union as the pointee" no \
    "$(I 6:14 a1 '*P' '&u' '*U'; I 6:31 a2 '*P' '&e' '*E'; I 6:48 a3 '*U' '&z' '*Z'; I 6:65 a4 '*E' '&z' '*Z')" \
    "$(m 'var a1: *P = &u; var a2: *P = &e; var a3: *U = &z; var a4: *E = &z;')"
row D9 "a parameter: its address, a pointer, a Str" no \
    "$(I 5:54 a1 '*P' '&v' '*Z'; I 5:71 a2 '*P' '&w' '*S8'; I 5:88 a3 '*P' x '*Z'; IH 5:104 a4 '*P' y Str)" \
    "$PRE"'fn f(v: Z, w: S8, x: *Z, y: Str): i64 { var a1: *P = &v; var a2: *P = &w; var a3: *P = x; '\
'var a4: *P = y; return 0; }\n'
row D10 "two stars, and a Z behind two" no \
    "$(I 6:15 a1 '**P' qq '**Z'; I 6:33 a2 '**P' '&q' '**Z'; I 6:52 a3 '***P' '&qq' '***Z')" \
    "$(m 'var a1: **P = qq; var a2: **P = &q; var a3: ***P = &qq;')"
row D11 "a generic struct against another of its instances" no \
    "$(I 6:45 a1 '*Bx<P>' '&b' '*Bx<Z>'; I 6:68 a2 '*Bx<i64>' '&b' '*Bx<Z>'; I 6:85 a3 '*P' '&b' '*Bx<Z>')" \
    "$(m 'var b = Bx<Z> { 1, 2, 3 }; var a1: *Bx<P> = &b; var a2: *Bx<i64> = &b; var a3: *P = &b;')"
row D12 "a value with an error of its own: that error alone" no \
    "$(X 6:15 "expected identifier, got '('"; X 6:33 "undefined variable 'zz9' (missing include or enum?)"
    X 6:55 "unknown field 'zz' on struct 'Z'")" \
    "$(m 'var a1: *P = &(z); var a2: *P = zz9; var a3: *P = q.zz;')"

echo "A. an assignment, and a for step"
row A1 "a local, a global, a parameter" no "$(A 5:46 r '*P' x '*Z'; A 5:54 gp '*P' x '*Z'; A 5:61 v '*P' x '*Z')" \
    "$PRE"'fn f(v: *P, x: *Z): i64 { var r: *P = 0; r = x; gp = x; v = x; return 0; }\n'
row A2 "two stars, a branch, a call" no "$(A 6:6 pp '**P' qq '**Z'; A 6:23 p '*P' q '*Z'; A 6:43 p '*P' 'mkz()' '*Z')" \
    "$(m 'pp = qq; p = if (c) { q } else { p }; p = mkz();')"
row A3 "at top level" no "$(A 5:6 gp '*P' '&gz' '*Z'; A 6:6 gp '*P' gq '*Z')" "$PRE"'gp = &gz;\ngp = gq;\n'
row A4 "a for step" no "$(A 6:24 p '*P' q '*Z')" "$(m 'for (c = 0; c < 1; p = q) { c = 1; }')"
row A5 "a closure, what it captured: one error" no "$(A 7:20 gp '*P' q '*Z'; A 7:42 r '*P' q '*Z')" \
    "$AL""$(m 'var f = |x| { gp = q; var r: *P = 0; r = q; return x; };')"
row A6 "an impl's self" no "$(A 5:42 self '*P' x '*Z')" \
    "$PRE"'impl P { fn f(self, x: *Z): i64 { self = x; return 0; } }\n'
row A7 "a payload that is a *P" no "$(A 6:25 x '*P' q '*Z'; A 6:32 q '*Z' x '*P')" \
    "$(m 'match e { A(x) => { x = q; q = x; } V(x) => { } N(x) => { } }')"
row A8 "a name of another type in a block, and past it" no "$(A 6:31 p '*P' q '*Z')" \
    "$(m '{ var p: *Z = 0; p = q; } p = q;')"

echo "F. a field, an element of a literal"
row F1 "h.p of a local, of a *H, of a call, of a nested struct, of a union, of a global" no \
    "$(A 7:34 h.p '*P' q '*Z'; A 7:44 ph.p '*P' q '*Z'; A 7:57 'mkh().p' '*P' q '*Z'; A 7:70 w.o.h.p '*P' q '*Z'
    A 7:79 u.p '*P' q '*Z'; A 7:89 gh.p '*P' q '*Z')" \
    "$(m 'var ph: *H = &h; var w: W; h.p = q; ph.p = q; mkh().p = q; w.o.h.p = q; u.p = q; gh.p = q;' 0 'struct W { '\
'o: O; } var gh: H = H { 0, 0, 0 };\n')"
row F2 "every value a field may be given" no \
    "$(A 6:7 h.p '*P' '&z' '*Z'; A 6:17 h.p '*P' 'mkz()' '*Z'; A 6:30 h.p '*P' 'q.zp()' '*Z'
    A 6:44 h.p '*P' '*qq' '*Z'; A 6:55 h.p '*P' hz.q '*Z'; A 6:68 h.p '*P' q '*Z'; AH 6:78 h.p '*P' hz.s Str
    AH 6:90 h.p '*P' 'q.str()' Str; A 6:114 h.p '*P' q '*Z'; A 6:136 h.p '*P' 'q + 1' '*Z' "$(adv q)")" \
    "$(m 'h.p = &z; h.p = mkz(); h.p = q.zp(); h.p = *qq; h.p = hz.q; h.p = (q); h.p = hz.s; h.p = q.str(); '\
'h.p = if (c) { q } else { 0 }; h.p = q + 1;')"
row F3 "a for step" no "$(A 6:26 h.p '*P' q '*Z')" "$(m 'for (c = 0; c < 1; h.p = q) { c = 1; }')"
row F4 "right after a label" no "$(A 6:28 h.p '*P' q '*Z'; A 6:53 h.p '*P' '&z' '*Z')" \
    "$(m 'switch (c) { case 1: h.p = q; break; default: h.p = &z; }')"
row F5 "a generic struct's" no "$(A 7:20 l.p '*P' q '*Z'; A 7:44 p '*P' q '*Z')" \
    "$(m 'var l: L<P>; l.p = q; var k: L<P> = L<P> { q, 5 };' 0 'struct L<T> { p: *T; n; }\n')"
row F6 "two stars, and another depth" no \
    "$(A 6:8 h.pp '**P' qq '**Z'; A 6:19 h.pp '**P' q '*Z' "$DD"; A 6:28 h.p '*P' pp '**P' "$DD"
    A 6:38 h.p '*P' '&p' '**P' "$DD")" \
    "$(m 'h.pp = qq; h.pp = q; h.p = pp; h.p = &p;')"
row F7 "the value is a generic's first call at a type, whose body has a field of its own: right" 6 - \
    "$(g 'fn k<T>(x: T): *P { var w: Hz; w.q = &gz; return gp; }\n' 'gp = &o; h.p = k(o); return h.p.b;')"
row F8 "... wrong" no "$(A 8:7 h.p '*P' 'k(o)' '*Z')" \
    "$(g 'fn k<T>(x: T): *Z { var w: Hz; w.q = &gz; return w.q; }\n' 'h.p = k(o);')"
row L1 "a literal: by place, by name, inferred" no \
    "$(A 6:16 p '*P' q '*Z'; A 6:58 p '*P' '&z' '*Z'; A 6:76 p '*P' 'mkz()' '*Z')" \
    "$(m 'var a: H = H { q, 1, 0 }; var b: H = H { k: 1, pp: 0, p: &z }; var d = H { mkz(), 1, 0 };')"
row L2 "... two stars, and another depth" no \
    "$(A 6:22 pp '**P' qq '**Z'; A 6:49 pp '**P' q '*Z' "$DD"; A 6:69 p '*P' pp '**P' "$DD")" \
    "$(m 'var a: H = H { 0, 1, qq }; var b: H = H { 0, 1, q }; var d: H = H { pp, 1, 0 };')"
row L3 "a nested struct's first field" no \
    "$(A 6:16 p '*P' '&z' '*Z'; A 6:46 p '*P' 'mkz()' '*Z'; A 6:79 p '*P' hz.q '*Z'; A 6:120 p '*P' q '*Z')" \
    "$(m 'var a: O = O { &z, 1, 0, 9 }; var b: O = O { mkz(), 1, 0, 9 }; var d: O = O { hz.q, 1, 0, 9 }; '\
'var f: O = O { if (c) { q } else { 0 }, 1, 0, 9 };')"
row L4 "... a later field, an array's element" no \
    "$(A 7:22 pp '**P' qq '**Z'; A 7:46 p '*P' '&z' '*Z'; A 7:59 p '*P' '&z' '*Z')" \
    "$(m 'var a: O = O { 0, 1, qq, 9 }; var b: W = W { &z, 1, 0, 9, &z, 1, 0, 9 };' 0 'struct W { a: O[2]; }\n')"
row L5 "the zone, and after a statement" no \
    "$(A 5:16 p '*P' '&gz' '*Z'; A 6:16 p '*P' '&gz' '*Z'; A 8:16 p '*P' gq '*Z'; A 9:13 p '*P' '&gz' '*Z')" \
    "$PRE"'var a: H = H { &gz, 1, 0 };\nvar b: O = O { &gz, 1, 0, 9 };\ngq = 0;\nvar d: H = H { gq, 1, 0 };\n'\
'var f = O { &gz, 1, 0, 9 };\n'
row L6 "a literal in a closure in the element is not the element's" no \
    "$(A 8:118 pp '**P' q '*Z' "$DD"; A 8:137 q '*Z' p '*P'; A 8:140 r '*P' q '*Z')" \
    "$AL""$(m 'var a: K = K { ap(|x| { var t: H = H { 0, 1, 0 }; return 0; }), q, p }; var b: K = K { ap(|x| { '\
'var t: H = H { 0, 1, q }; return 0; }), p, q };' 0 'struct K { k; q: *Z; r: *P; } fn ap(f): *Z { return 0; }\n')"

echo "S. a store through a pointer to a pointer"
row S1 "*pp, *(pp + 1), *h.pp, *(&p), *mkpp()" no \
    "$(A 6:7 '*pp' '*P' q '*Z'; A 6:22 '*(pp + 1)' '*P' q '*Z'; A 6:33 '*h.pp' '*P' '&z' '*Z'
    A 6:45 '*(&p)' '*P' q '*Z'; A 6:58 '*mkpp()' '*P' q '*Z')" \
    "$(m '*pp = q; *(pp + 1) = q; *h.pp = &z; *(&p) = q; *mkpp() = q;')"
row S2 "a branch, a handle, a method, a for step" no \
    "$(A 6:27 '*pp' '*P' q '*Z'; AH 6:38 '*pp' '*P' s Str; AH 6:47 '*pp' '*P' 'q.str()' Str
    A 6:81 '*pp' '*P' q '*Z')" \
    "$(m '*pp = if (c) { 0 } else { q }; *pp = s; *pp = q.str(); for (c = 0; c < 1; *pp = q) { c = 1; }')"
row S3 "another depth, a third star" no \
    "$(A 6:7 '*pp' '*P' pp '**P' "$DD"; A 6:17 '*pp' '*P' '&p' '**P' "$DD"; A 6:49 '*ppp' '**P' qq '**Z'
    A 6:60 '*ppp' '**P' p '*P' "$DD")" \
    "$(m '*pp = pp; *pp = &p; var ppp: ***P = &pp; *ppp = qq; *ppp = p;')"

echo "R. a return"
row R1 "a fn, a method, a branch, a label" no \
    "$(R 5:26 q '*Z' f '*P'; R 6:70 '&gz' '*Z' P.g '*P'; R 7:40 q '*Z' h '*P'; R 8:47 q '*Z' k '*P')" \
    "$PRE"'fn f(q: *Z): *P { return q; }\nimpl P { fn g(self, q: *Z): *P { if (q == 0) { return self; } return &gz; '\
'} }\nfn h(q: *Z): *P { return if (q != 0) { q } else { 0 }; }\nfn k(q: *Z): *P { switch (1) { '\
'case 1: return q; default: return 0; } }\n'
row R2 "an #inline fn, called twice: once" no "$(R 6:26 q '*Z' f '*P')" \
    "$PRE"'#inline\nfn f(q: *Z): *P { return q; }\nfn g(q: *Z): i64 { var r: *P = f(q); var t: *P = f(q); return 0; }\n'
row R3 "two stars, and another depth" no \
    "$(R 5:28 q '**Z' f '**P'; R 6:27 q '**P' g '*P' "$DD"; R 7:27 q '*P' h '**P' "$DD")" \
    "$PRE"'fn f(q: **Z): **P { return q; }\nfn g(q: **P): *P { return q; }\nfn h(q: *P): **P { return q; }\n'
row R4 "a value of several" no \
    "$(V 5:37 q '*Z' 2 f '*P'; V 6:39 q '*Z' 1 g '*P'; V 6:45 '&q' '**Z' 3 g '**P'; V 7:34 q '*Z' 2 h '*P'
    V 8:27 q '*Z' 1 k '*P')" \
    "$PRE"'fn f(q: *Z): (i64, *P) { return (1, q); }\nfn g(q: *Z): (*P, i64, **P) { return (q, 1, &q); }\n'\
'fn h(q: *Z): (i64, *P) { ret2(1, q); }\nfn k(q: *Z): *P { return (q, 2); }\n'
row R5 "a call that returns several, handed on" no "$(F 6:33 2 f '*Z' 2 g '*P'; F 7:34 2 f '*Z' 2 h '**Z' "$DD")" \
    "$PRE"'fn f(q: *Z): (i64, *Z) { return (1, q); }\nfn g(q: *Z): (i64, *P) { return f(q); }\n'\
'fn h(q: *Z): (i64, **Z) { return (f(q)); }\n'

echo "M. a, b = f();"
row M1 "a local, a global, a for step" no "$(C 7:19 b '*Z' 2 f '*P'; C 7:31 gq '*Z' 2 f '*P'; C 7:63 b '*Z' 2 f '*P')" \
    "$(m 'var b: *Z = 0; i, b = f(); i, gq = f(); for (c = 0; c < 1; i, b = f()) { c = 1; }' 0 'fn f(): (i64, *P) { '\
'return (1, 0); }\n')"
row M2 "another depth, a generic's, a method's" no \
    "$(C 7:1 pp '**P' 1 'f<P>' '*P' "$DD"; C 7:18 q '*Z' 1 'f<P>' '*P'; C 7:31 q '*Z' 1 P.m '*P')" \
    "$(m 'pp, i = f<P>(p); q, i = f(p); q, i = p.m();' 0 'fn f<T>(x: *T): (*T, i64) { return (x, 1); } impl P { '\
'fn m(self): (*P, i64) { return (self, 1); } }\n')"

echo "H. a handle holds the address of its struct"
row H1 "a local, a global, a Str by its name" no \
    "$(IH 6:14 a1 '*P' hh S8; IH 6:31 a2 '*P' gs S8; IH 6:48 a3 '*P' s Str)" \
    "$(m 'var a1: *P = hh; var a2: *P = gs; var a3: *P = s;')"
row H2 "a : Str call, method and field" no \
    "$(IH 6:14 a1 '*P' 'mkstr()' Str; IH 6:36 a2 '*P' 'q.str()' Str; IH 6:58 a3 '*P' hz.s Str)" \
    "$(m 'var a1: *P = mkstr(); var a2: *P = q.str(); var a3: *P = hz.s;')"
row H3 "its own address is a pointer to a pointer" no \
    "$(I 6:14 a1 '*P' '&s' '**Str' "$DD"; I 6:33 a2 '*Str' '&s' '**Str' "$DD"; I 6:51 a3 '*S8' '&hh' '**S8' "$DD")" \
    "$(m 'var a1: *P = &s; var a2: *Str = &s; var a3: *S8 = &hh;')"

echo "I. an if value: the branch that is wrong"
row I1 "each of the two, an elif, an if in it, parentheses" no \
    "$(A 6:14 p '*P' q '*Z'; A 6:54 p '*P' q '*Z'; A 6:87 p '*P' q '*Z'; A 6:136 p '*P' q '*Z'
    A 6:169 p '*P' q '*Z')" \
    "$(m 'p = if (c) { q } else { q }; p = if (c) { p } else { q }; p = if (c) { 0 } elif (i) { q } else { p }; '\
'p = if (c) { if (i) { 0 } else { q } } else { 0 }; p = (if (c) { (q) } else { 0 });')"
row I2 "another depth, a handle" no \
    "$(A 6:14 p '*P' '&q' '**Z' "$DD"; A 6:55 p '*P' pp '**P' "$DD"; AH 6:74 p '*P' s Str)" \
    "$(m 'p = if (c) { &q } else { 0 }; p = if (c) { 0 } else { pp }; p = if (c) { s } else { 0 };')"

echo "N. a pointer stepped: the line for a field's address"
row N1 "a declaration, an assignment, a field, i + q" no \
    "$(I 6:13 r '*P' 'q + 1' '*Z' "$(adv q)"; A 6:24 p '*P' 'q - i' '*Z' "$(adv q)"
    A 6:37 h.p '*P' 'i + q' '*Z' "$(adv q)"; A 6:57 p '*P' 'q + 1' '*Z' "$(adv q)")" \
    "$(m 'var r: *P = q + 1; p = q - i; h.p = i + q; p = if (c) { q + 1 } else { 0 };')"
row N2 "a for step" no "$(A 6:24 p '*P' 'q + 1' '*Z' "$(adv q)")" "$(m 'for (c = 0; c < 1; p = q + 1) { c = 1; }')"
row N3 "a return, a call's result" no \
    "$(R 5:26 'q + 1' '*Z' f '*P' "$(adv q)"; R 6:21 'mkz() + 1' '*Z' g '*P' "$(adv p)")" \
    "$PRE"'fn f(q: *Z): *P { return q + 1; }\nfn g(): *P { return mkz() + 1; }\n'

echo "T. an argument: the same question"
row T1 "a branch: a *P, a **P, a P by value" no "$(P 6:15 q take; P 6:47 qq take2; P 6:89 q tby)" \
    "$(m 'take(if (c) { q } else { 0 }); take2(if (c) { qq } else { 0 }); tby(if (c) { 0 } else { q });')"
row T2 "... another depth" no "$(Q 6:15 '&q' '**Z' '*P' take; Q 6:48 p '*P' '**P' take2; Q 6:78 pp '**P' P tby)" \
    "$(m 'take(if (c) { &q } else { 0 }); take2(if (c) { p } else { 0 }); tby(if (c) { pp } else { 0 });')"
row T3 "a : Str method and a branch that is one, a payload" no \
    "$(P 6:6 'q.str()' take; P 6:20 'q.str()' tby; P 6:44 s take; P 6:76 q A)" \
    "$(m 'take(q.str()); tby(q.str()); take(if (c) { s } else { 0 }); e = A(if (c) { q } else { 0 });')"
row T4 "a branch refused for itself: that error alone" no "$(X 6:15 "$BR"; X 6:72 "$BR")" \
    "$(m 'take(if (c) { z } else { 0 }); var t: Z = &z; take(if (c) { 0 } else { t });')"
row T5 "a generic that is right at P" 66 - \
    "$(g 'fn f<T>(x: *T, b: *Bx<P>): i64 { return tk<T>(b) + tv<T>(b) * 10; }\n' 'var b = Bx<P> { 1, 2, 6 }; '\
'return f<P>(&o, &b);')"
row T6 "... a branch" 6 - \
    "$(g 'fn f<T>(x: *T, b: *Bx<P>): i64 { return tk<T>(if (b != 0) { b } else { 0 }); }\n' 'var b = Bx<P> { '\
'1, 2, 6 }; return f<P>(&o, &b);')"
row T7 "... wrong at an i64" no "$(P 6:39 b tk; P 6:49 b tv; P 6:80 b tk)" \
    "$(g 'fn f<T>(x: T, b: *Bx<P>): i64 { tk<T>(b); tv<T>(b); return tk<T>(if (b != 0) { b } else { 0 }); }\n'\
'' 'var b = Bx<P> { 1, 2, 6 }; f(5, &b);')"
row T8 "... that nothing uses: right at some T" 6 - \
    "$(g 'fn f<T>(x: *T, b: *Bx<P>): i64 { tk<T>(b); tv<T>(b); return tk<T>(if (b != 0) { b } else { 0 }); } '\
'fn tw<T>(b: *Bx<T>, x: T): i64 { return 0; }\nfn g<T>(x: *T, b: *Bx<P>): i64 { tk<T>(b); return x.a; } '\
'fn h<T>(x: T, b: *Bx<P>): i64 { var c: Bx<P>; tv<T>(c); tw(b, x); tw(b, x.v); return x.a; }\n' 'return o.b;')"
row T9 "... at none: another struct, another argument, T inferred, a body that reads T" no \
    "$(P 7:43 b tk; P 9:46 b tw; P 9:56 d tw; P 8:50 b 'td<T>'; P 10:65 b 'tk<T>'; P 10:75 b 'tv<T>'
    P 10:85 d 'td<T>'; P 10:95 e 'tk<T>')" \
    "$(g 'fn td<T>(d: *D2<T, i64>): i64 { return 0; } fn tw<T>(d: *D2<T, P>, x: T): i64 { return 0; }\n'\
'fn f<T>(x: *T, b: *Z): i64 { return tk<T>(b); }\nfn g<T>(x: *T, b: *D2<T, P>): i64 { return td<T>(b); }\n'\
'fn k<T>(x: T, b: *Z, d: *D2<T, Z>): i64 { tw(b, x); tw(d, x); return 0; }\n'\
'fn l<T>(x: *T, b: *Z, d: *D2<T, P>, e: *Bx<Bx<T>>): i64 { tk<T>(b); tv<T>(b); td<T>(d); tk<T>(e); return x.a; '\
'}\n' '')"

echo "G. a generic is judged at the types it is used at"
row G1 "right at P: a declaration, an assignment, a field, an element, a return" 6 - \
    "$(g 'fn f<T>(x: *T, b: *Bx<P>): *Bx<T> { var r: *Bx<T> = b; r = b; var h: HB<T> = HB<T> { b, 1 }; h.b = b; '\
'var s: **Bx<T> = &r; *s = b; return b; }\n' 'var b = Bx<P> { 1, 2, 6 }; return f<P>(&o, &b).n;')"
row G2 "... two parameters, one inside another" 6 - \
    "$(g 'fn f<T>(x: *T, b: *D2<P, P>, d: *Bx<Bx<P>>): i64 { var r: *D2<T, P> = b; var s: *D2<P, T> = b; '\
'var t: *Bx<Bx<T>> = d; return s.t.b; }\n' 'var b: D2<P, P>; b.t.b = 6; return f<P>(&o, &b, 0);')"
row G3 "... several values, and handed on" 6 - \
    "$(g 'fn g<T>(b: *Bx<T>): (i64, *Bx<T>) { return (1, b); } fn f<T>(x: *T, b: *Bx<P>): (i64, *Bx<T>) { '\
'if (b == 0) { return (0, b); } return g<P>(b); }\n' 'var b = Bx<P> { 1, 2, 6 }; var r: *Bx<P> = 0; '\
'i, r = f<P>(&o, &b); return r.n;')"
row G4 "wrong at Z" no \
    "$(I 6:60 r '*Bx<Z>' b '*Bx<P>'; I 6:75 s '*Z' d '*P'; R 6:85 b '*Bx<P>' 'f<Z>' '*Bx<Z>'
    I 6:133 r '**Z' d '**P'; A 6:140 r '**Z' d '**P'; R 6:150 d '**P' 'g<Z>' '**Z')" \
    "$(g 'fn f<T>(x: *T, b: *Bx<P>, d: *P): *Bx<T> { var r: *Bx<T> = b; var s: *T = d; return b; } '\
'fn g<T>(x: *T, d: **P): **T { var r: **T = d; r = d; return d; }\n' 'var b = Bx<P> { 1, 2, 6 }; '\
'f<Z>(&z, &b, &o); g<Z>(&z, &p); g<P>(&o, &p);')"
row G5 "wrong at an i64" no \
    "$(I 6:52 r '*Bx<i64>' b '*Bx<P>'; A 6:75 h.b '*Bx<i64>' b '*Bx<P>'; R 6:85 b '*Bx<P>' f '*Bx<i64>')" \
    "$(g 'fn f<T>(x: T, b: *Bx<P>): *Bx<T> { var r: *Bx<T> = b; var h: HB<T>; h.b = b; return b; }\n'\
'' 'var b = Bx<P> { 1, 2, 6 }; f(5, &b);')"
row G6 "a base nothing uses: right at some T" 6 - \
    "$(g 'fn f<T>(x: *T, b: *Bx<P>, d: *P): *Bx<T> { var r: *Bx<T> = b; var s: *T = d; return b; }\n' 'return o.b;')"
row G7 "... at none, by its struct, by its depth" no \
    "$(I 7:56 r '*D2<i64, Z>' b '*D2<i64, P>'; I 8:44 r '**Bx<i64>' b '*Bx<i64>' "$DD"; I 9:41 r '*P' b '*Z'
    I 6:54 r '*Bx<T>' b '*Bx<Bx<T>>')" \
    "$(g 'fn e<T>(x: *T, b: *Bx<Bx<T>>): i64 { var r: *Bx<T> = b; return 0; }\nfn f<T>(x: *T, b: *D2<T, P>): i64 { '\
'var r: *D2<T, Z> = b; return 0; }\nfn g<T>(b: *Bx<T>): i64 { var r: **Bx<T> = b; return 0; }\n'\
'fn k<T>(x: T, b: *Z): i64 { var r: *P = b; return 0; }\n' '')"
row G8 "a plain mistake in one used at two types: once, no warning with it" no "$(AH 6:60 r '*P' hh S8)" \
    "$(g 'fn f<T>(x: T, w): i64 { var hh: S8 = w; var r: *P = 0; r = hh; return 0; }\n' 'f(5, 0); f(o, 0);')"
row G9 "... what follows it in the body is said too" no "$(I 6:41 r '*P' b '*Z'; X 6:44 "undefined variable 'zz9'")" \
    "$(g 'fn f<T>(x: T, b: *Z): i64 { var r: *P = b; zz9 = 1; return 0; }\n' 'f(5, 0); f(o, 0);')"
row G10 "a body that reads T, nothing calls it: a value of T's is not judged" 6 - \
    "$(g 'fn f<T>(x: *T, b: *Bx<T>, z: *Z): *P { var r: *P = x; r = x; var h: H = H { x, x.a, 0 }; h.p = x; '\
'var t: *Bx<P> = b; r = if (x.a) { x } else { 0 }; return x; }\n' 'return o.b;')"
row G11 "... a branch that is wrong at every T is" no "$(I 6:64 r '*P' z '*Z')" \
    "$(g 'fn f<T>(x: *T, z: *Z): i64 { var r: *P = if (x.a) { x } else { z }; return 0; }\n' '')"
row G12 "... right at a T that is a second argument, one inside another, one of two" 6 - \
    "$(g 'fn f<T>(x: *T, b: *D2<Z, P>): i64 { var r: *D2<Z, T> = b; return x.a; } '\
'fn k<T, U>(x: *T, y: *U, b: *D2<Bx<Z>, P>): i64 { var r: *D2<Bx<T>, U> = b; var s: *D2<U, T> = 0; return x.a; '\
'}\n' 'return o.b;')"

echo "C. what a generic call or a generic method gives, read before it is compiled"
CG='fn idv<U>(x: U): U { return x; } fn idp<U>(x: *U): *U { return x; } fn idq<U>(x: *U): *U { var r: *U = idp(x); return r; } '\
'fn fg<U, V>(x: *U, y: *V): *U { return x; } fn sz<U>(x: U): i64 { return sizeof(U); } fn szp<U>(p: *U): i64 { return sizeof(U); } '\
'fn szb<U>(b: *Bx<U>): i64 { return sizeof(U); } fn rd<U>(p: *U): U { return *p; }\n'
CM='impl P { fn mb<U>(self, b: *Bx<U>): *Bx<U> { return b; } fn vb<U>(self, x: U, b: *Bx<U>): *Bx<U> { return b; } '\
'fn mv<U>(self, x: U): Bx<U> { var r: Bx<U>; r.v = x; r.n = 9; return r; } fn pv<U>(self, p: *U): Bx<U> { var r: Bx<U>; r.v = *p; return r; } '\
'fn mp<U>(self, p: *U): *U { return p; } fn mi<U>(self, x: U): U { return x; } fn m2<U, V>(self, x: U, b: *Bx<V>): *Bx<V> { return b; } fn pf<U>(self, x: U, p: *i32): *i32 { return p; } fn pm<U>(self, x: U): *P { return self; } fn two(self): (i64, i64) { return (self.a, self.b); } }\n'
BL='var b = Bx<P> { 1, 2, 6 }; var d = Bx<Z> { 3, 4, 7 }; var j = Bx<i64> { 5, 8 }; '
# cg <statements>: the statements on line 9
cg() { g "$CG$CM" "$1"; }
row C1 "a call of two bindings, the second read from a first call at a type" 6 - "$(cg 'var l = P { 0, 0 }; l = *fg(&o, idq(&z)); return l.b;')"
CK='fn k1(o: P, x: *Bx<i64>): i64 { return o.mb(x).n; } fn k2(o: P, x: *Bx<i64>): i64 { return o.m2(o, x).n; }\n'
row C2 "a generic method's : *Bx<T>, by its list, by its argument, through a generic call: right in each place" 80 - \
    "$(g "$CG$CM$CK" "$BL"'var r: *Bx<P> = o.mb<P>(&b); r = o.mb(&b); var h2: HB<P> = HB<P> { o.mb(idp(&b)), 1 }; h2.b = o.vb(idv(o), &b); '\
'return r.n + h2.b.n + tk<P>(if (c) { o.mb(&b) } else { 0 }) + o.mb(&d).n + o.mb<i64>(&j).n + tk<P>(o.mb(&b)) + r.n + (*o.mb(&b)).n + o.mb(&j).n + o.m2(o, &j).n + k1(o, &j) + k2(o, &j) - 3;')"
row C3 "... wrong" no \
    "$(I 9:97 r '*Bx<Z>' 'o.mb<P>(&b)' '*Bx<P>'; A 9:114 r '*Bx<Z>' 'o.mb(idp(&b))' '*Bx<P>'
    A 9:151 h2.b '*Bx<P>' 'o.mb(&d)' '*Bx<Z>'; P 9:167 'o.vb(idv(z), &d)' 'tk<P>'; I 9:204 t '*Bx<i64>' 'o.mb(&b)' '*Bx<P>')" \
    "$(cg "$BL"'var r: *Bx<Z> = o.mb<P>(&b); r = o.mb(idp(&b)); var h2: HB<P>; h2.b = o.mb(&d); tk<P>(o.vb(idv(z), &d)); var t: *Bx<i64> = o.mb(&b);')"
row C4 "... copied whole, and what it binds" 84 - \
    "$(cg "$BL"'var l: Bx<P> = *o.mb(&b); var m2: Bx<P>; m2 = *o.mb<P>(&b); var a1, a2 = o.mb(&b).v.two(); '\
'return l.n + l.v.b + m2.v.b * 10 + tv<P>(*o.mb(&b)) + szb(o.mb(&b)) + sz(o.mb(&b).v) + a2 * 10 - 2 * a1;')"
row C5 "a generic method's : Bx<T> at an f64 and an i32" 44 - \
    "$(cg 'var f = 1.5; var n: i32 = 5; return szb(o.mv(1.5)) + szb(o.mv(idv(1.5))) + szb(o.mv(idv(f))) + szb(o.mv<i32>(5)) + szb(o.pv(&n)) + szb(o.pv(idp(&n))) + szb(o.pv(idp(&f)));')"
row C6 "its : *T at an i32 and an f64: what it points at is read by its size" 126 - \
    "$(cg 'var w: i32[2]; w[0] = 5; w[1] = 6; var pw: *i32 = &w; var f = 1.5; var k = szp(o.mp(pw)) + szp(o.pf(1, pw)) + szp(o.mp(&f)); if (rd(o.mp(pw)) == 5) { k = k + 10; } '\
'if (rd(o.mp<i32>(pw)) == 5) { k = k + 20; } if (rd(o.pf(1, pw)) == 5) { k = k + 80; } return k;')"
HK='struct HK { kp: *P; n: P; } var gk: HK = HK { 0, 0, 0 };\n'   # kp and n: no local has the name
row C7 "a chain that ends in a method with its list: wrong" no \
    "$(I 10:25 r '*Z' 'gk.kp.pm<i64>(5)' '*P'; A 10:47 q '*Z' 'gk.kp.pm<i64>(5)' '*P'; A 10:72 hz.q '*Z' 'gk.kp.pm(1).pm<i64>(5)' '*P'
    A 10:102 '*qq' '*Z' 'gk.n.pm<i64>(5)' '*P'; I 10:131 t '*Z' '(gk.kp).pm<i64>(5)' '*P')" \
    "$(g "$HK$CG$CM" 'gk.kp = &o; var r: *Z = gk.kp.pm<i64>(5); q = gk.kp.pm<i64>(5); hz.q = gk.kp.pm(1).pm<i64>(5); *qq = gk.n.pm<i64>(5); '\
'var t: *Z = (gk.kp).pm<i64>(5);')"
row C8 "... right, and copied whole" 30 - \
    "$(g "$HK$CG$CM" 'gk.kp = &o; gk.n = *gk.kp.pm<i64>(5); var l: P = *gk.kp.pm<i64>(5); var r: *P = gk.kp.pm<i64>(5); '\
'return gk.n.b + l.b + r.b + tby(*gk.n.pm<i64>(5)) + take(gk.kp.pm(1).pm<i64>(5));')"

# nst <fn> <value>: the value in 24 calls. Each is read once; read twice at every depth, the compiler ran for hours
nst() { v=$2; i=0; while [ "$i" -lt 24 ]; do v="$1($v)"; i=$((i + 1)); done; printf '%s' "$v"; }
row C9 "a call in a call, 24 deep" 32 - \
    "$(cg 'var n: i32 = 5; var f = 1.5; return szp('"$(nst o.mp '&n')"') + szp(o.mp('"$(nst idp '&n')"')) + szb(o.mv('"$(nst idv f)"')) + sz('"$(nst o.mi f)"') + szb(o.mv('"$(nst idv n)"'));')"
CV='fn nm(k: i64): cstring { return "abc"; } fn sv(k: i64): (i64, i64) { return (1, 2); } fn wr<U>(x: U): Bx<U> { var r: Bx<U>; r.v = x; r.n = 9; return r; } '\
'fn pw<U>(x: U): *Bx<U> { return 0; } impl P { fn mq<U>(self, x: U): *Bx<U> { return 0; } fn md<U, V>(self, x: U, y: V): D2<U, V> { var r: D2<U, V>; r.t = x; r.u = y; return r; } } '\
'fn tk2(d: D2<i64, P>): i64 { return d.u.b; }\n'
row C10 "an argument that is a call of a cstring or of several values: an i64, as the call binds it" 85 - \
    "$(g "$CG$CM$CV" 'var r: *Bx<i64> = o.mq(nm(1)); r = pw(nm(1)); r = o.mq(sv(1)); var l: Bx<i64> = wr(nm(1)); '\
'return o.mv(nm(1)).n + wr(nm(1)).n + o.mv(sv(1)).n + l.n + szb(o.mq(nm(1))) + sz(o.mv(nm(1)).v) + tk2(o.md(nm(1), o)) + sz(o.md(sv(1), o)) + (load8(o.mv(nm(1)).v) == 97) * 3;')"
row C11 "... into another struct's: wrong" no "$(I 10:17 r '*Bx<P>' 'o.mq(nm(1))' '*Bx<i64>')" "$(g "$CG$CM$CV" 'var r: *Bx<P> = o.mq(nm(1));')"
CW='fn szd<U, V>(d: D2<U, V>): i64 { return sizeof(U) + sizeof(V) * 2; } fn tpf(d: D2<P, f64>): i64 { return d.t.b; } fn tpi(d: D2<P, i32>): i64 { return d.t.b; } '\
'impl P { fn mw<U, V>(self, x: U, y: V): D2<V, U> { var r: D2<V, U>; r.t = y; r.u = x; return r; } fn me<U, V>(self, d: D2<U, V>): D2<U, V> { return d; } }\n'
row C12 "a generic method's result of a struct and an f64, an i32 or an f32" 174 - \
    "$(g "$CG$CM$CV$CW" 'var f: f32 = 1.5; var n: i32 = 5; var l: D2<P, f64> = o.md(o, 1.5); l = o.me(o.md(o, 1.5)); '\
'return szd(o.md(o, 1.5)) + szd(o.md<P, i32>(o, n)) + szd(o.md<i32, P>(n, o)) + szd(o.mw(1.5, o)) + tpf(o.md(o, 1.5)) + sz(o.md(o, f).u) + sz(o.mw(f, o).u) + l.t.b + tpi(o.md<P, i32>(o, n)) + szd(o.me(l)) - 8;')"
row C13 "... wrong" no "$(P 11:27 'P.md<P, f64>' tpi)" "$(g "$CG$CM$CV$CW" 'var l = o.md(o, 1.5); tpi(o.md(o, 1.5));')"
row C14 "*o.mm<P, f64>(..), a dereferenced call of two type arguments, as an argument" 78 - \
    "$(g "$CG$CM$CV"'fn szv<U>(b: Bx<U>): i64 { return sizeof(U) + b.n; } impl P { fn mm<U, V>(self, x: *Bx<U>, y: *Bx<V>): *Bx<V> { return y; } fn mk<U, V>(self, x: *U, y: *V): *V { return y; } }\n' \
"$BL"'var f = 1.5; var bf: Bx<f64>; bf.n = 9; return szv(*o.mm<P, f64>(&b, &bf)) + szv(*o.mm<f64, P>(&bf, &b)) + szv((*o.mm<P, f64>(&b, &bf))) + sz(*o.mk<f64, P>(&f, &o)) + tv<P>(*o.mm<f64, P>(&bf, &b));')"

UT="as a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)"
row C15 "a method's list with a name that is no type: said at that name, not at the method's own type parameter" no \
    "$(X 9:16 "unknown type 'Nope' $UT")" "$(cg 'return o.m2<P, Nope>(o, 0).n;')"

echo "K. what is taken, as before"
row K1 "a pointer to the same struct, everywhere" 66 - \
    "$(m 'var r: *P = &o; r = p; h.p = r; h.pp = &r; *pp = *h.pp; var l: H = H { r, 1, pp }; var f: O = O { '\
'r + 0, 1, 0, 9 }; r = if (c) { p } else { p };' 'r.b + l.p.b + f.h.p.b + take(if (c) { p } else { '\
'p }) + h.p.b + p.b * 5 + take(r)')"
row K2 "an untyped name, an address moved, 0" 11 - \
    "$(m 'var a = q; var r: *P = &z + 0; h.p = a; *pp = a; r = 0; r = &z + 0; var l: H = H { '\
'a, 1, 0 };' 'r.b + h.p.b + p.b + l.p.b + take(a) + take(&z + 0) - 1')"
row K3 "... in a declaration and an assignment it is said that a type is given up" 4 "$(N 6:25; N 6:32)" \
    "$(m 'var a = q; var r: *P = a; p = a;' 'r.b + p.b')"
row K4 "a handle of the same struct; and a handle as the destination takes another's memory by an untyped name (a pointer to another it refuses since 6.8.7, a handle since 6.8.8)" 14 - \
    "$(m 'var t: P = &o; var r: *P = t; p = t; h.p = t; var qh: Z = &z; var un = qh; var t2: P = un;' 'r.b + p.b + t2.b' 'struct T2 { a; b; }\n')"
row K5 "a payload bound to its own struct" 18 - \
    "$(m 'e = V(o); var n = 0; match e { V(x) => { var r: *P = x; p = x; n = r.b + p.b + take(x); } A(x) => { } '\
'N(x) => { } }' 'n')"
row K6 "a word's address, a *i64, a *u8" 9 - \
    "$(m 'var w = 9; var a: *i64 = &w; var b: *u8 = q; var r: *P = &w; p = a; h.p = b;' 'r.a')"
row K7 "a fn defined twice: each return by its own type" 2 "$(W 6:1 f; W 8:1 g)" \
    "$(m '' 'f().x' 'fn f(): *P { return gp; }\nfn f(): *Z { return &gz; }\nfn g(): (*P, i64) { return (gp, 1); }\n'\
'fn g(): (*Z, i64) { return (&gz, 1); }\n')"
row K8 "a closure returns for itself" 3 - \
    "$AL""$(m 'gp = &o;' 'f(q).a' 'fn f(q: *Z): *P { var c = |x| { return q; }; '\
'if (load64(callptr(c, 0) + 8) == 2) { return gp; } return 0; }\n')"
row K9 "a *P stepped, a compound" 6 - \
    "$(m 'var a: i64[4]; p = &a; p += 1; h.p = &a; h.p += 1; p = p - 1; p = p + 1; *pp = p - 1; h.p = h.p - 1; '\
'p.b = 3;' 'p.b + h.p.b')"
row K10 "a handle into a pointer to a pointer, as an argument takes it" 5 - \
    "$(m 'var r: **P = hh; h.pp = s; take2(hh);' 'c + 4')"

echo
floor=700   # 100 programs on 7 targets
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a pointer to one struct is not stored in a pointer to another, and what is right is taken"
