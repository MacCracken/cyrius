#!/bin/sh
# generic_judged_where_used.sh — 6.8.5: a generic is not refused for an i64 that nothing calls it at.
#
# A generic's base is its T = i64 instance, parsed where the generic is written. What means something only at another type was
# refused there, whether the generic was called at that type, at several, or not at all: `if (n) { x } else { 1.5 }` with
# `x: T`, `idv(*r).a` with `r: *T`. The user's D1 of 2026-12-25: such an error waits on the base and is printed when something
# uses the generic at an i64 (parse/fn/held.cyr). One that is wrong at every T is printed where the generic is written.
# issues/archived/2026-12-25-a-generic-is-judged-at-an-integer-no-call-uses.md  CHANGELOG [6.8.5]
#
#   F  the two programs of the report, as they were filed: 5 and 7
#   T  the table below. A row's generic, never called: taken, without a word. Called at the type that takes it: its value.
#      Called at an i64 beside that: refused, each error once, at the places a `^` stands before
#   U  the ways to use a generic at an i64: a call below it or above it, `g<i64>`, `&g`, a method, a global's initializer,
#      another generic, a closure, `#inline`, a fn nothing calls. Q: another generic nothing calls is none
#   E  what is wrong at every T: refused where it is written, never called
#   T struct-*, E struct-*, 6.8.6: a struct that is the right one at some T alone, passed by value, copied, declared from a call,
#      stored in a field, written in a literal, returned. Each of these generics was refused, called at that T or not at all
#   O  what an `object;` and a `shared;` build give away by the generic's plain name: a base that has an i64 instance, and none
#      that has not (an error held, one that binds such a base, a slice's width, T used as a struct, a bound i64 misses). A
#      caller in another object got 0, or a value computed with 0, without a word; its link says now that the name is undefined
#
# mutant: mix_at_once src/frontend/parse/ctrl.cyr _ie_merge "} elif (mix == 1) { w = _gth_open(S); }" => "}" -> "F if"
# mutant: field_at_once src/frontend/parse/expr/postfix.cyr _call_fld_t "if (_gth_dep(S, a, e) == 1) { w = _gth_open(S); }" => "" -> "F field"
# mutant: held_and_lost src/frontend/parse/expr/pexpr.cyr _gtw_say "            elif (k >= 65536) { _gth_say(S, k - 65536); }" => "            elif (k >= 65536) { }" -> "T if-f64"
# mutant: said_twice src/frontend/parse/fn/held.cyr _gth_say "    if (id == 0) { if (_tn_once(S, ti) == 0) { return 0; } }\n    elif (_err_dup_at(ti, id) == 1) { return 0; }\n" => "" -> "U i32 too"
# mutant: kinds_unread src/frontend/parse/ctrl.cyr _ie_merge_t "    if (alive == 1 || L64(st + 152) == 0) { return 0; }\n    return 1;" => "    return 0;" -> "E if-deref"
# mutant: word_at_f64 src/frontend/parse/ctrl.cyr _ie_tkind "    if (TOKTYP(S, a) == 8) { return 1; }" => "" -> "E if-deref"
# mutant: nested_unread src/frontend/parse/ctrl.cyr _ie_merge_t "    if (t == 1) { if (_ie_last(S, a) == 1) { t = 2; } }" => "" -> "E if-nested"
# mutant: struct_operator_float src/frontend/parse/ctrl.cyr _ie_tkind "        if (cl == 1 || _gth_left(S, a, _ie_pe) == 1) { return _IE_ANY; }" => "" -> "T if-operator"
# mutant: name_a_struct src/frontend/parse/ctrl.cyr _ie_tkind "        if (a + 1 == _ie_pe) { return _IE_ANY; }" => "" -> "T if-name-of-a-word"
# mutant: kind_lost src/frontend/parse/ctrl.cyr _ie_kinds "    if (L64(st + 152) != 1) { return 0; }" => "    if (1 == 1) { return 0; }" -> "T if-nested-struct"
# mutant: big_at_once src/frontend/parse/ctrl.cyr _ie_big "if (_gth_dep(S, bti, GTI(S)) == 1) { w = _gth_open(S); }" => "" -> "T if-size"
# mutant: paren_at_once src/frontend/parse/expr/postfix.cyr _pf_value "        if (_gth_dep(S, a, e) == 1) { w = _gth_open(S); }" => "" -> "T deref"
# mutant: carrier_at_once src/frontend/parse/decl/field.cyr _fld_tail_bad "        if (_gth_dep(S, beg, nti) == 1) { w = _gth_open(S); }" => "" -> "T carrier"
# mutant: dyn_at_once src/frontend/parse/types/dyn.cyr _dyn_ebeg "    if (_dsr_t == 1) { _dsr_h = _gth_open(S); }" => "" -> "T dyn"
# mutant: dyn_never_a_source src/frontend/parse/types/dyn.cyr _dyn_src_in "    if (_dsr_t == 1) { _dsr_t = _ini_chain(S, a, b); }" => "" -> "E dyn-deref"
# mutant: dyn_token_taken src/frontend/parse/types/dyn.cyr _dyn_fsc "        if (_dsr_h == 0) { _tn_once(S, st); }" => "        _tn_once(S, st);" -> "T dyn-field"
# mutant: dyn_pair_remembered src/frontend/parse/types/dyn.cyr _dyn_pair "            if (_dsr_h == 0) { S64(_ti_dyn + ii * 8, 1); }" => "            S64(_ti_dyn + ii * 8, 1);" -> "U dyn pair"
# mutant: argument_at_once src/frontend/parse/fn/call_args.cyr _sfs_arg "    if (st == F64_TYID || st == F32_TYID) { _dsr_t = _gth_left(S, b, GTI(S)); }" => "" -> "T argument"
# mutant: name_unmarked src/frontend/parse/fn/def.cyr _ann_refd_said "    if (_had_error == 0) { return _gth_novar(); }" => "" -> "T bound-field"
# mutant: bound_at_once src/frontend/parse/decl/field.cyr _fld_sid0_said "    if (_gth_var(S, noff, kind) == 1) { return 1; }" => "" -> "T bound"
# mutant: copy_unread src/frontend/parse/fn/held.cyr _gth_var "nm = TOKVAL(S, d + 2); e = 0;" => "return 0;" -> "T bound-copy"
# mutant: name_untyped src/frontend/parse/fn/generic.cyr _gtd_load "    if (b >= 0) { _gtd_vars(S, fi, b); }" => "" -> "T if-name"
# mutant: list_unread src/frontend/parse/fn/generic.cyr _gtd_call "    return _gtd_any(S, fi, a + 1, b);" => "    return _gtd_any(S, fi, o + 1, b);" -> "T if-made"
# mutant: never_checked src/frontend/parse/fn/held.cyr _gth_close "    _gth_rec(S, fi);" => "" -> "E beside-in-the-call"
# mutant: no_narrow_type src/frontend/parse/fn/stub_check.cyr _gk_check "            if (w == 3) { c = 0 - 4; }" => "" -> "T if-size"
# mutant: head_unread src/frontend/parse/fn/held.cyr _gth_var "        if (TOKTYP(S, a) == 10) { a = _call_close(S, a) + 1; if (_pf_chain_end(S, a) != e) { return 0; } }\n        elif" => "        if" -> "T bound-deref"
# mutant: said_beside_its_cause src/frontend/parse/fn/held.cyr _gth_var "    if (_gth_in(d + 2, e) == 1) { return _gth_novar(); }" => "" -> "T bound-deref"
# mutant: rest_unread src/frontend/parse/fn/held.cyr _gth_tail "    _gth_step(S, _pf_chain_end(S, e));" => "    _gth_step(S, e);" -> "T bound-deep"
# mutant: inline_names src/frontend/parse/fn/held.cyr _gth_dep "    fi = _gtw_tf(fi);\n" => "" -> "Q an #inline generic in another"
# mutant: inline_bound_name src/frontend/parse/fn/held.cyr _gth_var "    fi = _gtw_tf(fi);\n" => "" -> "Q a name bound in"
# mutant: replay_unread src/frontend/parse/expr/pexpr.cyr _gtw_tf "    if (_inl_end >= 0) { if (_inl_rfi >= 0) { return _inl_rfi; } }" => "" -> "Q an #inline generic in another"
# mutant: closure_of_the_replay src/frontend/parse/expr/pexpr.cyr _gtw_tf "    if (_cur_fn_ix >= 0) { if (_cur_fn_ix == _gtw_cfi) { return _gtw_ctf; } }" => "" -> "Q a closure of"
# mutant: copy_uses src/frontend/parse/expr/pexpr.cyr _gtw_use " || _gk_on == 1" => "" -> "Q a stub"
# mutant: latch_unread src/frontend/parse/fn/held.cyr _gth_close "    if (k > _flt_en) { return 1; }" => "" -> "T two-fields"
# mutant: said_around_it_too src/frontend/parse/ctrl.cyr _ie_merge "    if (_gth_base(S) >= 0) { hk = _gth_in(bti, GTI(S)); }" => "" -> "T if-held-inside,"
# mutant: held_kind_kept src/frontend/parse/ctrl.cyr _ie_merge " || L64(st + 160) == 1" => "" -> "T if-held-inside,"
# mutant: held_is_no_mix src/frontend/parse/ctrl.cyr _ie_merge "            if (hk == 1) { if (_ie_last(S, _ie_unparen(S, bti, GTI(S))) == 1) { S64(st + 152, 1); } }" => "" -> "E if-held-its-own"
# mutant: words_of_an_i64 src/frontend/parse/ctrl.cyr _ie_merge "                        c0 = _ie_flt(0 - _ie_was(st, 0));\n                        cl = _ie_flt(_ie_wk);\n" => "" -> "E if-words"
# mutant: held_own_unsaid src/frontend/parse/ctrl.cyr _ie_merge "{ _gth_out(S, L64(st + 56), GTI(S)); }" => "{ }" -> "E if-held-its-own"
# mutant: two_integers src/frontend/parse/ctrl.cyr _ie_merge "if (_ie_wk == 0 || c0 + cl == 2) {" => "if (_ie_wk == 0) {" -> "E if-held-its-own-struct"
# mutant: object_plain_name src/backend/x86/fixup.cyr EMITELF_OBJ "        if (_gth_hole(fi) == 1) { sp = _fxo_put(strtab, sp, \"<T>\") - 1; }" => "" -> "O object: held"
# mutant: object_names_unsized src/backend/x86/fixup.cyr EMITELF_OBJ " + _gth_hole(stf) * 3" => "" -> "O sixty of them"
# mutant: object_strong src/backend/x86/fixup.cyr EMITELF_OBJ "        if (_gth_hole(fi) == 1) { store8(symp + 4, 0x22); }" => "" -> "O in two objects"
# mutant: shared_exported src/backend/x86/fixup.cyr _fn_exported "    if (_gth_hole(fi) == 1) { return 0; }" => "" -> "O shared: 1, a held"
# mutant: held_no_hole src/frontend/parse/fn/held.cyr _gth_holes "elif (k >= 65536) { h = 1; }" => "" -> "O object: held"
# mutant: width_no_hole src/frontend/parse/fn/held.cyr _gth_holes "elif (k >= 65536) { h = 1; }" => "elif (k >= 65536 && k < 0x100000000) { h = 1; }" -> "O object: width"
# mutant: capture_no_hole src/frontend/parse/fn/held.cyr _gth_holes "if (k < 0) { h = 1; } elif" => "if" -> "O object: capt"
# mutant: literal_targs_compared src/frontend/parse/fn/generic.cyr _gtd_targ_skip "{ if (TOKTYP(S, k + 1) != 13) { return j; } }" => "{ return j; }" -> "T if-listed-literal"
# mutant: list_of_a_list src/frontend/parse/fn/generic.cyr _gtd_targ_skip "    if (d < 0) { return j; }\n" => "" -> "T if-listed,"
# mutant: list_counted_flat src/frontend/parse/fn/generic.cyr _gtd_targ_skip "if (TOKTYP(S, i) == 19) { d = d + 1; } else" => "if (i == j + 1) { d = 1; } else" -> "T if-listed-literal"
# mutant: operator_at_once src/frontend/parse/fn/held.cyr _gth_var "        if (_gtd_lead(S, fi, a, e) == 0) { return 0; }" => "        return 0;" -> "T bound-operator,"
# mutant: any_operator_held src/frontend/parse/fn/held.cyr _gth_var "        if (_gtd_lead(S, fi, a, e) == 0) { return 0; }" => "" -> "E bound-integer"
# mutant: operator_of_no_struct src/frontend/parse/fn/held.cyr _gth_opfn "if (GFRS(S, f) > 0 || GFTP(S, f) != 0)" => "if (1 == 1)" -> "E bound-no-operator"
# mutant: comparison_of_t src/frontend/parse/fn/generic.cyr _gtd_lead "lv <= 1 || " => "" -> "E bound-comparison"
# mutant: remainder_of_t src/frontend/parse/fn/generic.cyr _gtd_lead " || _gtd_iop(TOKTYP(S, _gtd_op)) == 1" => "" -> "E bound-remainder"
# mutant: nested_list_unread src/frontend/parse/fn/generic.cyr _gtd_pp "if (_gtd_nested(S, fi, j + 1) == 1)" => "if (1 == 0)" -> "T nested,"
# mutant: label_a_name src/frontend/parse/fn/generic.cyr _gtd_nested " || TOKTYP(S, e + 1) == 10" => "" -> "E nested-label"
# mutant: plain_field_of_nested src/frontend/parse/fn/generic.cyr _gtd_name "    if (_gtd_plain(S, fi, i, e) == 1) { return 0; }\n" => "" -> "E nested-plain"
# mutant: plain_field_of_t src/frontend/parse/fn/generic.cyr _gtd_name "    if (_gtd_in(_gtd_v, v) + _gtd_in(_gtd_nv, v) == 0) { return 0; }" => "    if (_gtd_in(_gtd_v, v) == 1) { return 1; }\n    if (_gtd_in(_gtd_nv, v) == 0) { return 0; }" -> "E bound-plain-literal"
# mutant: carrier_a_value src/frontend/parse/fn/generic.cyr _gtd_lead "_gtd_plain(S, fi, a, b) == 2" => "_gtd_plain(S, fi, a, b) == 9" -> "E nested-bound"
# mutant: arguments_swapped src/frontend/parse/fn/generic.cyr _gtf_step "_gtf_env(_gs_gtp(S, lt, 0), _gtf_a + 2, _gs_gtp(S, lt, 1), _targ_2nd(S, _gtf_a + 2))" => "_gtf_env(_gs_gtp(S, lt, 1), _gtf_a + 2, _gs_gtp(S, lt, 0), _targ_2nd(S, _gtf_a + 2))" -> "E nested-second-plain"
# mutant: untyped_field_of_t src/frontend/parse/fn/generic.cyr _gtf_step "    if (f < 0) { return 1; }" => "    if (f < 0) { return 0; }" -> "E nested-untyped"
# mutant: operator_name_untyped src/frontend/parse/fn/generic.cyr _gtd_vars "if (_gtd_lead(S, fi, i + 3, e) == 1)" => "if (_gtd_split(S, i + 3, e) == 4 && _gtd_lead(S, fi, i + 3, e) == 1)" -> "T bound-operator-call"
# mutant: pointer_twice_unread src/frontend/parse/fn/generic.cyr _gtd_any "{ if (_gtd_in(_gtd_p2, TOKVAL(S, i)) == 1) { return 1; } }" => "{ }" -> "T deref-twice,"
# mutant: pointer_never_followed src/frontend/parse/fn/generic.cyr _gtd_any "if (d == 1 && TOKTYP(S, i - 1) != 41)" => "if (TOKTYP(S, i - 1) != 41)" -> "E pointer-to-a-pointer"
# mutant: binder_no_hole src/frontend/parse/fn/held.cyr _gth_holes "{ h = _gth_hole(k); }" => "{ }" -> "O object: binds"
# mutant: binders_read_once src/frontend/parse/fn/held.cyr _gth_holes "_gth_hole_set(fi); ch = 1; }" => "_gth_hole_set(fi); }" -> "O object: two"
# mutant: stub_no_hole src/frontend/parse/fn/def.cyr _fn_b3_stub "    _gth_hole_set(fi); " => "" -> "O object: stub"
# mutant: struct_arg_at_once src/frontend/parse/fn/call_args.cyr _sarg_type_errf "    var w = _ppd_hold(S, asid, ps);" => "    var w = 0;" -> "T struct-pass-struct"
# mutant: struct_field_arg_at_once src/frontend/parse/fn/call_agg.cyr _fla_addr "            var w = _ppd_hold(S, _fla_ft, ps);" => "            var w = 0;" -> "T struct-pass-field"
# mutant: struct_copy_at_once src/common/util.cyr _AGG_ASSIGN_TYPE_ERR "    var w = _ppd_hold(S, 0 - ts, 0 - td);" => "    var w = 0;" -> "T struct-copy-declared"
# mutant: struct_result_at_once src/frontend/parse/assign_copy.cyr _agg_sc_err "    var w = _ppd_hold(S, _sc_sid, 0 - td);" => "    var w = 0;" -> "T struct-copy-method"
# mutant: struct_declared_at_once src/frontend/parse/fn/call_agg.cyr _sc_decl_mismatch "    var w = _ppd_hold(S, sid, 0 - pscale);" => "    var w = 0;" -> "T struct-declared-method"
# mutant: struct_received_at_once src/frontend/parse/decl/var.cyr _var_srcv "        var w = _ppd_hold(S, csid, sid);" => "        var w = 0;" -> "T struct-declared-call"
# mutant: struct_field_at_once src/frontend/parse/decl/field.cyr _fsc_type_errf "    var w = _ppd_hold(S, ss, ds);" => "    var w = 0;" -> "T struct-field-stored"
# mutant: struct_short_at_once src/frontend/parse/decl/struct_lit.cyr _spi_short "    if (_gth_dep(S, _spi_open(S, e), e) == 1) { w = _gth_open(S); }" => "" -> "T struct-literal-short"
# mutant: struct_return_of_t src/frontend/parse/fn/ret_agg.cyr _rth_at "    return _gth_val(S, st, e);" => "    return 0;" -> "T struct-return-value"
# mutant: struct_return_of_another src/frontend/parse/fn/ret_agg.cyr _rth_at "        return _ppd_mend(S, vs, rs);" => "        return 0;" -> "T struct-return-struct"
# mutant: struct_return_own_list src/frontend/parse/fn/ret_agg.cyr _rth_at "    if (_rth_tr(S) == 1) { return 0; }" => "" -> "E struct-returned-its-own-T"
# mutant: struct_return_wide src/frontend/parse/fn/ret_agg.cyr _ret_err "    var w = _rth_open(S);" => "    var w = 0;" -> "T struct-return-wide"
# mutant: struct_return_pair src/frontend/parse/fn/call_agg.cyr _pair_ret_late "        var w = _rth_open(S);" => "        var w = 0;" -> "T struct-return-call"
# mutant: struct_return_small src/frontend/parse/fn/ret_agg.cyr _ret_sid_refuse "    var w = _rth_open(S);" => "    var w = 0;" -> "T struct-return-small"
# mutant: struct_return_deref src/frontend/parse/fn/ret_agg.cyr _ret_sid_refuse_d "    var w = _rth_open(S);" => "    var w = 0;" -> "T struct-return-deref"
# mutant: struct_return_pointer src/frontend/parse/fn/def.cyr _ret_ptr_refuse "    var w = _rth_open(S);" => "    var w = 0;" -> "T struct-return-pointer"
# mutant: struct_return_loud src/frontend/parse/fn/ret_agg.cyr _rth_close "    _panic = 1;\n" => "" -> "T struct-return-stepped"
# mutant: struct_return_cursor src/frontend/parse/fn/ret_agg.cyr _rth_end "    STI(S, _hl_dx_end(S, st, 5) + 1);\n" => "" -> "T struct-return-over-a-closure"
# mutant: struct_return_if_held src/frontend/parse/fn/ret_agg.cyr _rth_at "    if (TOKTYP(S, _ie_unparen(S, st, e)) == 15 && STRUCTSZ(S, rs - 1) > 8) { return 0; }" => "" -> "E struct-returned-if"
# mutant: struct_return_if_twice src/frontend/parse/fn/ret_agg.cyr _ret_struct_big "        if (PEEKT(S) == 15) { return _ret_big_if(S); }\n" => "" -> "E struct-returned-if"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=generic_judged_where_used
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/drivers.inc"
ulimit -c 0 2> /dev/null || true
fail=0
pass=0
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }   # after gate.inc, whose own has another format

# A driver of each target, as a compiler this box runs; RUN the ones whose programs it runs too. What is refused is the front
# end's alone: U, Q and E on x86_64 and the two sample drivers.
ALL=""
RUN=""
for f in $(drv_distinct target); do
    rc=0; drv_emit "$f" "$T" || rc=$?
    if [ "$rc" = 0 ]; then ALL="$ALL $f"
    elif [ "$rc" = 77 ]; then echo "  SKIP (named): $f: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); continue
    else bad "$f does not build: $DRV_WHY"; continue; fi
    if drv_runs "$f"; then RUN="$RUN $f"
    elif [ "$(drv "$f" runs)" != none ]; then echo "  SKIP (named): what $f writes: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
done

FEW=""
for f in main $(drivers sample=yes); do case " $ALL " in *" $f "*) FEW="$FEW $f" ;; *) bad "$f is no driver of its target" ;; esac; done

# comp <driver> <source>: its rc in RC, its error lines in $T/got (sorted by place), its warnings about the source in $T/warn
comp() {
    RC=0; "$T/$1.emit" < "$2" > "$T/bin" 2> "$T/err" || RC=$?
    { grep '^error' "$T/err" || true; } | sort -t: -k3,3n -k4,4n > "$T/got"
    { grep '^warning:<source>' "$T/err" || true; } > "$T/warn"
    return 0
}
refused() {   # <row> <driver>: the last compile stopped, wrote nothing, and said $T/want
    if [ "$RC" -ne 0 ] && [ ! -s "$T/bin" ] && cmp -s "$T/got" "$T/want"; then pass=$((pass + 1)); return 0; fi
    bad "$1 [$2]: rc $RC, $(wc -l < "$T/got") error(s) for $(wc -l < "$T/want"): $(diff "$T/got" "$T/want" | sed -n '2,4p' | cut -c1-170 | tr '\n' ' ')"
}
taken() {   # ... or was taken without a word
    if [ "$RC" -eq 0 ] && [ -s "$T/bin" ] && [ ! -s "$T/got" ] && [ ! -s "$T/warn" ]; then pass=$((pass + 1)); return 0; fi
    bad "$1 [$2]: rc $RC, want it to compile without a word: $(head -1 "$T/got" | cut -c1-170) $(head -1 "$T/warn" | cut -c1-170)"
    return 1
}
runs() {   # <row> <driver> <exit code>: taken, and what it wrote gives that code where this box runs it
    taken "$1" "$2" || return 0
    case " $RUN " in *" $2 "*) ;; *) return 0 ;; esac
    rc=0; drv_run "$2" "$T" "$T/bin" > /dev/null 2>&1 || rc=$?
    if [ "$rc" = "$3" ]; then pass=$((pass + 1)); else bad "$1 [$2]: exit $rc, want $3"; fi
}
MIX="if expression branches differ in type"
BIG="an if expression branch cannot be a struct value over 8 bytes"
NOF="it does not return a struct"
PAR="a field is read only from a struct value - the value in these parentheses is not a struct (or a pointer to one)"
DYN="a pointer to a scalar: the dyn of a scalar holds its value"
DX="a dyn is formed from a \`*T\` the compiler knows (\`&p\`, a \`*T\` name, a pointer-mode handle, a \`*T\` field or call), a declared scalar or a literal: bind it to a declared variable first"
said() {   # <a code of the tables> -> its words
    case $1 in
        "MIX: "*) echo "$MIX: ${1#MIX: }" ;;
        "BIG: "*) echo "$BIG: ${1#BIG: }" ;;
        "FLD "*) echo "cannot take a field of the result of '${1#FLD }': $NOF" ;;
        PAR) echo "$PAR" ;;
        "S0 "*) echo "no struct type in scope for '${1#S0 }'; a '.field' access needs its struct declaration (missing include?)" ;;
        "TAIL2 "*) echo "field 'v' is not a struct: it has no ${1#TAIL2 }" ;;
        "TAIL "*) echo "field 'u' is not a struct: it has no ${1#TAIL }" ;;
        DYN) echo "cannot form dyn Sh from 'h' - $DYN (bind it: \`var n: i64 = *h;\`)" ;;
        DX) echo "cannot form dyn Sh from this expression - $DX" ;;
        ARG) echo "cannot pass an f64 to struct parameter 'p' of 'take' - it takes the struct 'TT'" ;;
        "CAP "*) _nm=${1#CAP }; _nm=${_nm%.*}; echo "'$_nm' is the address of the closure's copy here - write \`&$_nm\` for the address, or a field: \`${1#CAP }\`" ;;
        "UN "*) echo "undefined variable '${1#UN }' (missing include or enum?)" ;;
        "UA "*) echo "undefined variable '${1#UA }'" ;;
        "PASS "*) _w=${1#PASS }; echo "cannot pass '${_w% *}' to a parameter of a different struct type in a call to '${_w##* }'" ;;
        "COPY "*) _w=${1#COPY }; echo "cannot copy '${_w% *}' into a variable of a different struct/vector type: '${_w##* }'" ;;
        "FCOPY "*) _w=${1#FCOPY }; echo "cannot copy '${_w% *}' into a struct field of a different struct type: '${_w##* }'" ;;
        DECL) echo "fn return struct-id differs from declared var type" ;;
        SHORT) echo "missing struct field in initializer" ;;
        "RET9 "*) _w=${1#RET9 }; echo "a fn returning the 9-16 byte struct \`${_w%% *}\` is returned in two registers, so \`return\` takes a local, a global or a field of that struct, or a call returning it — got \`${_w#* }\`" ;;
        "RETD "*) _w=${1#RETD }; _v=${_w#* }; echo "a fn returning the struct \`${_w%% *}\` takes a value of that struct, or a pointer to one — got \`${_v%% *}\` (a \`${_v#* }\`)" ;;
        RETID) echo "struct-return: identifier type != fn ret_sid" ;;
        RETNS) echo "struct-return: identifier is not struct-typed" ;;
        RETW) echo "struct-return fn: return must be a local, a global or a field of the fn's struct, or a call to a fn returning it" ;;
        *) echo "no such code: $1" ;;
    esac
}
# wants <line> <the text with its `^`s> <codes, `;` between them>: $T/want
wants() {
    : > "$T/want"
    _rest=$2; _col=1; _codes=$3
    while [ -n "$_codes" ]; do
        _one=${_codes%%;*}
        case $_codes in *";"*) _codes=${_codes#*;} ;; *) _codes="" ;; esac
        _at=${_rest%%^*}; _rest=${_rest#*^}; _col=$((_col + ${#_at}))
        printf 'error:<source>:%s:%s: %s\n' "$1" "$_col" "$(said "$_one")" >> "$T/want"
    done
}

# ── F ──
cat > "$T/f1.cyr" <<'EOF'
fn g<T>(x: T, n: i64): T { return if (n) { x } else { 1.5 }; }
fn m(): i64 { var v: f64 = g(2.5, 1); if (v > 2.0) { return 5; } return 6; }
syscall(60, m());
EOF
cat > "$T/f2.cyr" <<'EOF'
struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn g<T>(r: *T): i64 { return idv(*r).a; }
fn m(): i64 { var t = TT { 7, 8 }; return g(&t); }
syscall(60, m());
EOF
for f in $ALL; do
    comp "$f" "$T/f1.cyr"; runs "F if" "$f" 5
    comp "$f" "$T/f2.cyr"; runs "F field" "$f" 7
done

# ── T ──
# <row> ~ <the generic> ~ <its value at the type that takes it> ~ <the exit code> ~ <the call at an i64> ~ <what is said there,
# in the order of the places>. A `^` stands before each token an error is at.
cat > "$T/rows" <<'ROWS'
if-f64~fn g<T>(x: T, n: i64): T { return if (n) { x } else { ^1.5 }; }~f64_to(g(2.5, 1) * 2.0)~5~g(w, 1)~MIX: an f64 here, an integer before it
if-f64-first~fn g<T>(x: T, n: i64): T { return if (n) { 1.5 } else { ^x }; }~f64_to(g(2.5, 0) * 2.0)~5~g(w, 1)~MIX: an integer here, an f64 before it
if-f64-call~fn g<T>(x: T, n: i64): T { return if (n) { x } else { ^half(4.0) }; }~f64_to(g(2.5, 0) * 2.0)~4~g(w, 1)~MIX: an f64 here, an integer before it
if-f32~fn g<T>(x: T, h: f32, n: i64): T { return if (n) { x } else { ^h }; }~f64_to(f32_to(g(h, h, 0)) * 2.0)~5~g(w, h, 1)~MIX: an f32 here, an integer before it
if-struct~fn g<T>(x: T, s: S1, n: i64): i64 { var r: S1 = if (n) { x } else { ^s }; return r.a; }~g(s, s, 1)~7~g(w, s, 1)~MIX: struct 'S1' here, an integer before it
if-struct-field~fn g<T>(x: T, s: S1, n: i64): i64 { var r = if (n) { x } else { ^s }; return r.a; }~g(s, s, 1)~7~g(w, s, 1)~MIX: struct 'S1' here, an integer before it
if-argument~fn g<T>(x: T, n: i64): i64 { return twice(if (n) { x } else { ^1.5 }); }~g(2.5, 1)~5~g(w, 1)~MIX: an f64 here, an integer before it
if-carrier~fn g<T>(b: One<T>, c: One<f64>, n: i64): i64 { var r = if (n) { b } else { ^c }; return 7; }~g(o64, o64, 1)~7~g(oi, o64, 1)~MIX: struct 'One<f64>' here, struct 'One' before it
if-size~fn g<T>(a: Two<T>, b: Two<T>, n: i64): i64 { var r = if (n) { ^a } else { ^b }; return 7; }~g(t32, t32, 1)~7~g(ti, ti, 1)~BIG: struct 'Two' - branch on a pointer (`&x`, or a `*T` value);BIG: struct 'Two' - branch on a pointer (`&x`, or a `*T` value)
if-deref~fn g<T>(p: *T, s: S1, n: i64): i64 { var r: S1 = if (n) { *p } else { ^s }; return r.a; }~g(&s, s, 1)~7~g(&w, s, 1)~MIX: struct 'S1' here, an integer before it
if-operator~fn g<T>(x: T, s: S1, n: i64): i64 { var r: S1 = if (n) { s } else { ^x * 2.0 }; return r.a; }~g(s, s, 0)~14~g(w, s, 1)~MIX: an f64 here, struct 'S1' before it
if-elif~fn g<T>(x: T, n: i64): T { return if (n == 1) { x } elif (n == 2) { ^1.5 } else { x }; }~f64_to(g(2.5, 0) * 2.0)~5~g(w, 1)~MIX: an f64 here, an integer before it
if-nested~fn g<T>(x: T, y: T, n: i64): T { return if (n) { if (n) { x } else { y } } else { ^1.5 }; }~f64_to(g(2.5, 1.0, 1) * 2.0)~5~g(w, w, 1)~MIX: an f64 here, an integer before it
if-nested-struct~fn g<T>(x: T, s: S1, n: i64): i64 { var r = if (n) { if (n == 1) { x } else { ^s } } else { s }; return r.a; }~g(s, s, 1)~7~g(w, s, 1)~MIX: struct 'S1' here, an integer before it
if-held-inside~fn g<T>(x: T, n: i64): T { return if (n) { if (n == 1) { x } else { ^1.5 } } else { x }; }~f64_to(g(2.5, 1) * 2.0)~5~g(w, 1)~MIX: an f64 here, an integer before it
if-held-inside-last~fn g<T>(x: T, n: i64): T { return if (n) { x } else { (if (n == 1) { x } else { ^1.5 }) }; }~f64_to(g(2.5, 1) * 2.0)~5~g(w, 1)~MIX: an f64 here, an integer before it
if-held-inside-and-out~fn g<T>(x: T, n: i64): T { return if (n == 2) { if (n) { x } else { ^1.5 } } elif (n) { x } else { ^2.5 }; }~f64_to(g(1.5, 0) * 2.0)~5~g(w, 1)~MIX: an f64 here, an integer before it;MIX: an f64 here, an integer before it
if-held-in-a-call~fn g<T>(x: T, n: i64): i64 { var e: f64 = if (n) { half(if (n == 1) { x } else { ^1.5 }) } else { half(4.0) }; return f64_to(e * 4.0); }~g(2.5, 1)~5~g(w, 1)~MIX: an f64 here, an integer before it
if-assigned~fn g<T>(x: T, s: S1, n: i64): i64 { var r: S1 = S1 { 0 }; r = if (n) { x } else { ^s }; return r.a; }~g(s, s, 1)~7~g(w, s, 1)~MIX: struct 'S1' here, an integer before it
if-name-of-a-word~fn g<T>(p: *T, y: T, n: i64): i64 { var q = *p; return if (n == 1) { 1 } elif (n == 2) { q } else { ^y + 2.0 }; }~g(&s, s, 1)~1~g(&w, w, 1)~MIX: an f64 here, an integer before it
if-name~fn g<T>(x: T, n: i64): T { var o = O { 1 }; var e = o.mv(x); return if (n) { 1.5 } else { ^e }; }~f64_to(g(2.5, 0) * 2.0)~5~g(w, 1)~MIX: an integer here, an f64 before it
if-made~fn g<T>(x: T, n: i64): T { return if (n) { 1.5 } else { ^zero<T>() }; }~f64_to(g(2.5, 1) * 2.0)~3~g(w, 1)~MIX: an integer here, an f64 before it
if-listed~fn g<T>(b: One<T>, n: i64): T { return if (n) { idv<One<T>>(b).v } else { ^1.5 }; }~f64_to(g(o64, 1) * 2.0)~5~g(oi, 1)~MIX: an f64 here, an integer before it
if-listed-method~fn g<T>(b: One<T>, n: i64): T { var o = O { 1 }; return if (n) { (o.mv<One<T>>(b)).v } else { ^1.5 }; }~f64_to(g(o64, 1) * 2.0)~5~g(oi, 1)~MIX: an f64 here, an integer before it
if-listed-deep~fn g<T>(x: T, n: i64): T { var q = One<One<T>> { x }; return if (n) { idv<One<One<T>>>(q).v.v } else { ^1.5 }; }~f64_to(g(2.5, 1) * 2.0)~5~g(w, 1)~MIX: an f64 here, an integer before it
if-listed-literal~fn g<T>(x: T, n: i64): T { var q = One<One<T>> { x }; return if (n) { q.v.v } else { ^1.5 }; }~f64_to(g(2.5, 1) * 2.0)~5~g(w, 1)~MIX: an f64 here, an integer before it
field~fn g<T>(r: *T): i64 { return idv^(*r).a; }~g(&t)~7~g(&w)~FLD idv
field-pointer~fn g<T>(r: *T): i64 { return idp^(r).b; }~g(&t)~8~g(&w)~FLD idp
field-explicit~fn g<T>(r: *T): i64 { return idv^<T>(*r).a; }~g(&t)~7~g(&w)~FLD idv
field-deep~fn g<T>(r: *T): i64 { return idp^(r).ne.b; }~g(&n)~8~g(&w)~FLD idp
field-parentheses~fn g<T>(r: *T): i64 { return ^(idv(*r)).a; }~g(&t)~7~g(&w)~FLD idv
field-method~fn g<T>(r: *T): i64 { return idv^(*r).sum(); }~g(&t)~15~g(&w)~FLD idv
field-of-method~fn g<T>(r: *T): i64 { var o = O { 1 }; return o.mv(*r)^.a; }~g(&t)~7~g(&w)~FLD O.mv
field-float~fn g<T>(r: *T): i64 { return f64_to(idp^(r).f + 1.5); }~g(&fl)~4~g(&w)~FLD idp
field-compared~fn g<T>(r: *T): i64 { if (idp^(r).a > 6) { return 5; } return 6; }~g(&t)~5~g(&w)~FLD idp
field-argument~fn g<T>(r: *T): i64 { return take(idp^(r).ne); }~g(&n)~15~g(&w)~FLD idp
store~fn g<T>(r: *T): i64 { idp^(r).a = 9; return 0; }~g(&t) + t.a~9~g(&w)~FLD idp
store-compound~fn g<T>(r: *T): i64 { idp^(r).a += 9; return 0; }~g(&t) + t.a~16~g(&w)~FLD idp
statement~fn g<T>(r: *T): i64 { idp^(r).set(4); return 0; }~g(&t) + t.a~4~g(&w)~FLD idp
two-fields~fn g<T>(r: *T): i64 { return idp^(r).a + idp(r).b; }~g(&t)~15~g(&w)~FLD idp
two-statements~fn g<T>(r: *T): i64 { var q = idp^(r).a; return q + idp^(r).b; }~g(&t)~15~g(&w)~FLD idp;FLD idp
bound-field~fn g<T>(r: *T): i64 { var q = idp^(r).dup(); return q.a; }~g(&t)~7~g(&w)~FLD idp
bound-store~fn g<T>(r: *T): i64 { var q = idp^(r).dup(); q.a = 5; return q.a + q.b; }~g(&t)~13~g(&w)~FLD idp
bound-method~fn g<T>(r: *T): i64 { var q = idp^(r).dup(); return q.sum() + 1; }~g(&t)~16~g(&w)~FLD idp
bound-deep~fn g<T>(r: *T): i64 { var q = idp^(r).dup(); return q.dup().a + q.dup().sum(); }~g(&t)~22~g(&w)~FLD idp
bound-deref~fn g<T>(h: *T): i64 { var q = (*(h + 1))^.dup(); return q.a; }~g(tp)~9~g(&w)~PAR
bound~fn g<T>(x: T): i64 { var o = O { 1 }; var v = o.mv(x); return v.a^; }~g(s)~7~g(w)~S0 v
bound-copy~fn g<T>(x: T): i64 { var o = O { 1 }; var v = o.mv(x); var u = v; return u.a^; }~g(s)~7~g(w)~S0 u
bound-if~fn g<T>(x: T, n: i64): i64 { var o = O { 1 }; var v = if (n) { x } else { o.mv(x) }; return v.a^; }~g(s, 1)~7~g(w, 1)~S0 v
deref~fn g<T>(h: *T): i64 { return (*(h + 1))^.a; }~g(tp)~9~g(&w)~PAR
deref-method~fn g<T>(h: *T): i64 { return (*(h + 1))^.sum(); }~g(tp)~19~g(&w)~PAR
bound-operator~fn g<T>(x: T): i64 { var v = x * 2.0; return v.a^; }~g(t)~14~g(w)~S0 v
bound-operators~fn g<T>(x: T, p: *T): i64 { var v = (idv(*p) * 2.0) * 2.0; var u = v; return u.b^; }~g(t, &t)~32~g(w, &w)~S0 u
bound-operator-call~fn g<T>(x: T): i64 { var v = x * 2.0; return idv^(v).a; }~g(t)~14~g(w)~FLD idv
deref-twice~fn g<T>(h: **T): i64 { return (**h)^.a; }~g(&pt)~7~g(&pw)~PAR
deref-twice-parted~fn g<T>(h: **T): i64 { return (*(*h))^.b; }~g(&pt)~8~g(&pw)~PAR
deref-once-of-two~fn g<T>(h: **T): i64 { return (*h)^.b; }~g(&pt)~8~g(&pw)~PAR
deref-twice-call~fn g<T>(h: **T): i64 { return idv^(**h).a; }~g(&pt)~7~g(&pw)~FLD idv
deref-twice-bound~fn g<T>(h: **T): i64 { var c = |k| { var v = **h * 2.0; return k + v.a^; }; return fncall1(c, 1); }~g(&pt)~15~g(&pw)~S0 v
carrier~fn g<T>(t: Two<T>): i64 { return idv(t).u.^a; }~g(ts)~7~g(ti)~TAIL field 'a'
carrier-listed~fn g<T>(t: Two<T>): i64 { return idv<Two<T>>(t).u.^a; }~g(ts)~7~g(ti)~TAIL field 'a'
nested~fn g<T>(b: One<One<T>>, n: i64): T { return if (n) { b.v.v } else { ^1.5 }; }~f64_to(g<f64>(oo, 1) * 2.0)~5~g<i64>(ooi, 1)~MIX: an f64 here, an integer before it
nested-pointer~fn g<T>(b: *One<One<T>>, n: i64): T { return if (n) { 1.5 } else { ^b.v.v }; }~f64_to(g<f64>(&oo, 0) * 2.0)~5~g<i64>(&ooi, 1)~MIX: an integer here, an f64 before it
nested-second~fn g<T>(c: Pq<i64, One<T>>): i64 { return idv^(c.b.v).a; }~g<S1>(pq)~7~g<i64>(pqi)~FLD idv
nested-local~fn g<T>(x: T): i64 { var b: Px<Px<T>>; b.v.v = x; return b.v.v.^a; }~g(s)~7~g(w)~TAIL2 field 'a'
nested-operator~fn g<T>(b: One<One<T>>): i64 { var e = b.v.v * 2.0; return e.a^; }~g<TT>(ot)~14~g<i64>(ooi)~S0 e
carrier-method~fn g<T>(t: Two<T>): i64 { return idv(t).u.^one(); }~g(ts)~7~g(ti)~TAIL method 'one'
dyn~fn g<T>(h: *T): i64 { return show(^h); }~g(&t)~7~g(&w)~DYN
dyn-field~fn g<T>(h: *T, b: *Hd): i64 { b.d = ^h; return b.d.sh(); }~g(&t, hp)~7~g(&w, hp)~DYN
argument~fn g<T>(x: T): i64 { return take(^x * 2.0); }~g(t)~30~g(w)~ARG
closure-if~fn g<T>(x: T, n: i64): i64 { var c = |k| { var v: f64 = if (k) { x } else { ^1.5 }; return f64_to(v * 2.0); }; return fncall1(c, n); }~g(2.5, 1)~5~g(w, 1)~MIX: an f64 here, an integer before it
closure-field~fn g<T>(r: *T): i64 { var c = |k| { return idp^(r).a + k; }; return fncall1(c, 1); }~g(&t)~8~g(&w)~FLD idp
capture~fn g<T>(t: Two<T>): i64 { var c = |k| { return (k + ^t) & 255; }; return fncall1(c, 1); }~g(t32)~2~g(ti)~CAP t.u
capture-literal~fn g<T>(x: T): i64 { var s = Two<T> { x, x }; var c = |k| { return (k + ^s) & 255; }; return fncall1(c, 1); }~g<i32>(2)~3~g(w)~CAP s.u
struct-pass~fn g<T>(x: T, b: Px<TT>): i64 { return pxg<T>(^b); }~g(t, pxt)~5~g(w, pxt)~PASS b pxg
struct-pass-struct~fn g<T>(b: Px<T>): i64 { return pxt_n(^b); }~g(pxt)~5~g(pxi)~PASS b pxt_n
struct-pass-deref~fn g<T>(p: *Px<T>): i64 { return pxt_n(^*p); }~g(&pxt)~5~g(&pxi)~PASS *p pxt_n
struct-pass-call~fn g<T>(b: Px<T>): i64 { return pxt_n(^idv(b)) + 1; }~g(pxt)~6~g(pxi)~PASS idv pxt_n
struct-pass-field~fn g<T>(h: *Pf<T>): i64 { return pxt_n(^h.b); }~g(&pft)~5~g(&pfi)~PASS b pxt_n
struct-pass-method~fn g<T>(b: Px<T>): i64 { var o = O { 1 }; return o.pn(^b); }~g(pxt)~6~g(pxi)~PASS b O.pn
struct-pass-second~fn g<T>(x: T, b: Px<T>): i64 { return pick2(1, ^b); }~g(t, pxt)~6~g(w, pxi)~PASS b pick2
struct-copy-declared~fn g<T>(x: T, b: Px<TT>): i64 { var c: Px<T> ^= b; return c.n; }~g(t, pxt)~5~g(w, pxt)~COPY b c
struct-copy-assigned~fn g<T>(b: Px<T>): i64 { var c: Px<TT>; c = ^b; return c.n; }~g(pxt)~5~g(pxi)~COPY b c
struct-copy-deref~fn g<T>(p: *Px<T>): i64 { var c: Px<TT> ^= *p; return c.n; }~g(&pxt)~5~g(&pxi)~COPY *p c
struct-copy-call~fn g<T>(x: T): i64 { var c: Px<T>; c = ^pxmk(); return c.n; }~g(t)~5~g(w)~COPY pxmk c
struct-copy-method~fn g<T>(b: Px<T>): i64 { var o = O { 1 }; var c: Px<TT>; c = o.mv(b)^; return c.n; }~g(pxt)~5~g(pxi)~COPY O.mv<Px> c
struct-copy-field~fn g<T>(h: *Pf<T>): i64 { var c: Px<TT>; c = h.b^; return c.n; }~g(&pft)~5~g(&pfi)~COPY b c
struct-copy-nested~fn g<T>(b: One<Px<T>>): i64 { var c: One<Px<TT>> ^= b; return c.v.n; }~g<TT>(opt)~5~g<i64>(opi)~COPY b c
struct-declared-call~fn g<T>(x: T): i64 { var c: Px<T> = pxmk^(); return c.n; }~g(t)~5~g(w)~DECL
struct-declared-method~fn g<T>(b: Px<T>): i64 { var o = O { 1 }; var c: Px<TT> = o.mv(b)^; return c.n; }~g(pxt)~5~g(pxi)~DECL
struct-field-stored~fn g<T>(b: Px<T>, h: *Pf<TT>): i64 { h.b = ^b; return h.b.n; }~g(pxt, &pft)~5~g(pxi, &pft)~FCOPY b b
struct-field-stored-call~fn g<T>(x: T, h: *Pf<TT>): i64 { var b: Px<T>; b.n = 6; h.b = ^idv(b); return h.b.n; }~g(t, &pft)~6~g(w, &pft)~FCOPY idv b
struct-field-stored-deref~fn g<T>(p: *Px<T>, h: *Pf<TT>): i64 { h.b = ^*p; return h.b.n; }~g(&pxt, &pft)~5~g(&pxi, &pft)~FCOPY *p b
struct-literal-element~fn g<T>(b: Px<T>): i64 { var y = Pf<TT> { b^, 1 }; return y.b.n; }~g(pxt)~5~g(pxi)~FCOPY b b
struct-literal-short~fn g<T>(x: T): i64 { var y = Nt { x, 3 ^}; return y.t.b + y.k; }~g(t)~11~g(w)~SHORT
struct-literal-short-list~fn g<T>(x: T): i64 { var y = Px<TT> { x, 5 ^}; return y.v.b + y.n; }~g(t)~13~g(w)~SHORT
struct-return-value~fn g<T>(x: T): TT { return ^x; }~g(t).b~8~g(w).b~RET9 TT x
struct-return-pointed~fn g<T>(p: *T): TT { return ^*p; }~g(&t).b~8~g(&w).b~RET9 TT this expression
struct-return-struct~fn g<T>(b: Px<T>): Px<TT> { return ^b; }~g(pxt).n~5~g(pxi).n~RETID
struct-return-parentheses~fn g<T>(b: Px<T>): Px<TT> { return (^b); }~g(pxt).n~5~g(pxi).n~RETID
struct-return-call~fn g<T>(x: T): Px<T> { return ^pxmk(); }~g(t).n~5~g(w).n~RET9 Px pxmk
struct-return-deref~fn g<T>(p: *Px<T>): Px<TT> { return ^*p; }~g(&pxt).n~5~g(&pxi).n~RETD Px<TT> *p Px
struct-return-pointer~fn g<T>(p: *Px<T>): Px<TT> { return ^p; }~g(&pxt).n~5~g(&pxi).n~RETD Px<TT> p *Px
struct-return-field~fn g<T>(b: Px<T>): TT { return ^b.v; }~g(pxt).b~8~g(pxi).b~RET9 TT b
struct-return-small~fn g<T>(b: One<T>): One<S1> { return ^b; }~g(o1).v.a~7~g(oi).v.a~RETD One<S1> b One
struct-return-operator~fn g<T>(x: T): Tz { return x - x^; }~g(tz).a~2~g(w).a~RETW
struct-return-wide~fn g<T>(x: T): Tz { return ^x; }~g(tz).c~3~g(w).c~RETNS
struct-return-stepped~fn g<T>(p: *T): Tz { return ^*(p + 0); }~g(&tz).c~3~g(&w).c~RETW
struct-return-over-a-closure~fn g<T>(p: *T): Tz { return ^*(pw(p, |k| { var u = 1; return u + k; })); }~g(&tz).c~3~g(&w).c~RETW
struct-return-after-a-closure~fn g<T>(x: T, n: i64): TT { var c = |k| { return k + 1; }; if (fncall1(c, n) > 9) { return ^x; } var y = fncall1(c, 1); return ^x; }~g(t, 1).b~8~g(w, 1).b~RET9 TT x;RET9 TT x
struct-return-twice~fn g<T>(x: T, n: i64): TT { if (n) { return ^x; } return ^x; }~g(t, 1).b~8~g(w, 1).b~RET9 TT x;RET9 TT x
ROWS
cat > "$T/pre" <<'EOF'
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
trait Sh { fn sh(self): i64; }
struct TT { a: i64; b: i64; }
struct S1 { a: i64; }
struct Nx { k: i64; ne: TT; }
struct Fl { k: i64; f: f64; }
struct One<A> { v: A; }
struct Two<A> { u: A; w: A; }
struct Px<A> { v: A; n: i64; }
struct Pq<A, B> { a: A; b: B; }
struct Pw<A> { u: Two<A>; k; }
struct O { k: i64; }
struct Hd { k: i64; d: dyn Sh; }
impl Sh for TT { fn sh(self): i64 { return self.a; } }
impl TT { fn sum(self): i64 { return self.a + self.b; } fn set(self, v: i64): i64 { self.a = v; return 0; } fn dup(self): TT { var r: TT = TT { self.a, self.b }; return r; } }
impl S1 { fn one(self): i64 { return self.a; } }
fn S1_mul(p: S1, k: f64): S1 { var r: S1 = S1 { p.a * 2 }; return r; }
fn S1_add(p: S1, k: f64): i64 { return p.a; }
fn TT_mul(p: TT, k: f64): TT { var r: TT = TT { p.a * 2, p.b * 2 }; return r; }
fn show(d: dyn Sh): i64 { return d.sh(); }
fn take(p: TT): i64 { return p.a + p.b; }
fn half(x: f64): f64 { return x * 0.5; }
fn twice(x: f64): i64 { return f64_to(x * 2.0); }
fn idv<U>(z: U): U { return z; }
fn idp<U>(z: *U): *U { return z; }
fn zero<U>(): U { return 0; }
impl O { fn mv<U>(self, z: U): U { return z; } fn pn(self, b: Px<TT>): i64 { return b.n + self.k; } }
struct Pf<A> { b: Px<A>; k: i64; }
struct Nt { t: TT; k: i64; }
fn pxmk(): Px<TT> { var r: Px<TT>; r.v.a = 7; r.v.b = 8; r.n = 5; return r; }
fn pxt_n(b: Px<TT>): i64 { return b.n; }
fn pxg<U>(b: Px<U>): i64 { return b.n; }
fn pick2(k: i64, b: Px<TT>): i64 { return b.n + k; }
fn pw<U>(z: *U, c): *U { return z; }
struct Tz { a: i64; b: i64; c: i64; }
fn Tz_sub(p: Tz, q: Tz): Tz { var r = Tz { p.a + q.a, 0, 0 }; return r; }
EOF
cat > "$T/vars" <<'EOF'
    var w = 9; var h: f32 = f32_from(2.5); var t: TT = TT { 7, 8 }; var s: S1 = S1 { 7 };
    var tt: TT[2]; store64(&tt + 16, 9); store64(&tt + 24, 10); var tp: *TT = &tt;
    var n: Nx; n.k = 1; n.ne.a = 7; n.ne.b = 8; var fl: Fl = Fl { 1, 2.5 };
    var o64: One<f64>; o64.v = 2.5; var oi: One<i64>; oi.v = 3;
    var t32: Two<i32>; t32.u = 1; t32.w = 2; var ti: Two<i64>; ti.u = 1; ti.w = 2; var ts: Two<S1>; ts.u = s; ts.w = s;
    var oo: One<One<f64>>; oo.v = o64; var ooi: One<One<i64>>; ooi.v = oi; var ot: One<One<TT>>; ot.v.v = t;
    var o1: One<S1>; o1.v = s; var pq: Pq<i64, One<S1>>; pq.b = o1; var pqi: Pq<i64, One<i64>>; pqi.b = oi;
    var hp = alloc(24); var pt: *TT = &t; var pw: *i64 = &w;
    var pxt = pxmk(); var pxi: Px<i64>; pxi.v = 3; pxi.n = 4; var pft: Pf<TT>; pft.b = pxt; var pfi: Pf<i64>; pfi.b = pxi;
    var tz = Tz { 1, 2, 3 };
    var opt: One<Px<TT>>; opt.v = pxt; var opi: One<Px<i64>>; opi.v = pxi;
EOF
NL=$(($(wc -l < "$T/pre") + 1))
nrow=0
while IFS='~' read -r row gen right code wrong codes; do
    [ -n "$row" ] || continue
    nrow=$((nrow + 1))
    { cat "$T/pre"; printf '%s\n' "$gen" | tr -d '^'; } > "$T/base"
    { cat "$T/base"; printf 'syscall(60, 5);\n'; } > "$T/never.cyr"
    { cat "$T/base"; printf 'fn m(): i64 {\n'; cat "$T/vars"; printf '    return %s;\n}\nalloc_init();\nsyscall(60, m());\n' "$right"; } > "$T/right.cyr"
    { cat "$T/base"; printf 'fn m(): i64 {\n'; cat "$T/vars"; printf '    var q = %s;\n    var z = %s;\n    return %s;\n}\nalloc_init();\nsyscall(60, m());\n' "$right" "$wrong" "$wrong"; } > "$T/wrong.cyr"
    wants "$NL" "$gen" "$codes"
    for f in $ALL; do
        comp "$f" "$T/never.cyr"; taken "T $row, never called" "$f"
        comp "$f" "$T/right.cyr"; runs "T $row" "$f" "$code"
        comp "$f" "$T/wrong.cyr"; refused "T $row, at an i64 too" "$f"
    done
done < "$T/rows"
[ "$nrow" -ge 111 ] || bad "T: $nrow rows were read (floor 111)"

# ── U, Q ──
GI='fn g<T>(x: T, n: i64): T { return if (n) { x } else { ^1.5 }; }'
once() {   # <row> <line of the generic> <source, the generic written GI>: refused once, there
    printf '%b' "$3" > "$T/u.src"
    { while IFS= read -r _l; do if [ "$_l" = GI ]; then printf '%s\n' "$GI"; else printf '%s\n' "$_l"; fi; done < "$T/u.src"; } | tr -d '^' > "$T/u.cyr"
    wants "$2" "$GI" "MIX: an f64 here, an integer before it"
    for f in $FEW; do comp "$f" "$T/u.cyr"; refused "U $1" "$f"; done
}
AL='include "lib/alloc.cyr"\ninclude "lib/fnptr.cyr"\n'
once "a call below" 1 'GI\nfn m(): i64 { return g(2, 1); }\nsyscall(60, m());\n'
once "a call above" 2 'fn m(): i64 { return g(2, 1); }\nGI\nsyscall(60, m());\n'
once "two calls, and one at an f64" 1 'GI\nfn m(): i64 { var v: f64 = g(2.5, 1); return g(2, 1) + g(3, 0); }\nsyscall(60, m());\n'
once "g<i64>" 1 'GI\nsyscall(60, g<i64>(3, 1));\n'
once "i32 too" 1 'GI\nfn m(): i64 { return g<i32>(3, 1) + g(3, 1); }\nsyscall(60, m());\n'
once "i32 alone" 1 'GI\nsyscall(60, g<i32>(3, 1));\n'
once "&g" 1 'GI\nvar f = &g;\nsyscall(60, 5);\n'
once "a global" 1 'GI\nvar k = g(3, 1);\nsyscall(60, 5);\n'
once "a statement, in a defer" 1 'GI\nfn m(): i64 { defer { g(2, 1); } return 5; }\nsyscall(60, m());\n'
once "a fn nothing calls" 1 'GI\nfn dead(): i64 { return g(2, 1); }\nsyscall(60, 5);\n'
once "through another generic" 1 'GI\nfn ou<T>(x: T): T { return g(x, 1); }\nfn m(): i64 { var v: f64 = ou(2.5); return ou(2); }\nsyscall(60, m());\n'
once "through two, the lowest first" 3 'fn m(): i64 { var v: f64 = o2(2.5); return o2(2); }\nfn o2<T>(x: T): T { return ou(x); }\nGI\nfn ou<T>(x: T): T { return g(x, 1); }\nsyscall(60, m());\n'
once "in a closure of another generic" 3 "${AL}GI\nfn ou<T>(x: T): i64 { var c = |k| { return g(x, k); }; return fncall1(c, 1); }\nfn m(): i64 { return ou(2); }\nalloc_init();\nsyscall(60, m());\n"
once "#inline" 2 '#inline\nGI\nfn m(): i64 { return g(2, 1); }\nsyscall(60, m());\n'
GI='fn g<T>(x: T, n: i64): i64 { var c = |k| { var v: f64 = if (k) { x } else { ^1.5 }; return f64_to(v * 2.0); }; return fncall1(c, n); }'
once "a closure of an #inline one, in another generic" 4 "${AL}#inline\nGI\nfn ou<T>(x: T): i64 { return g(x, 1); }\nfn m(): i64 { return ou(2.5) + ou(2); }\nalloc_init();\nsyscall(60, m());\n"
GI='impl Q { fn g<T>(self, x: T, n: i64): T { return if (n) { x } else { ^1.5 }; } }'
once "a method" 2 'struct Q { k: i64; }\nGI\nfn m(): i64 { var q = Q { 1 }; return q.g(2, 1); }\nsyscall(60, m());\n'

# An error of the generic's own beside it: at an i64 both, each once.
cat > "$T/u.cyr" <<'EOF'
fn g<T>(x: T, n: i64): T { var k = zz9; return if (n) { x } else { 1.5 }; }
fn m(): i64 { return g(2, 1); }
syscall(60, m());
EOF
{
    echo "error:<source>:1:36: undefined variable 'zz9' (missing include or enum?)"
    echo "error:<source>:1:68: $MIX: an f64 here, an integer before it"
} > "$T/want"
for f in $FEW; do comp "$f" "$T/u.cyr"; refused "U beside another error" "$f"; done

# 6.8.6: ... and in the statement after a return that is held.
cat > "$T/u.cyr" <<'EOF'
struct Tz { a: i64; b: i64; c: i64; }
fn g<T>(x: T, n: i64): Tz { var y = 1; if (n) { return x; y = zz9; } return x; }
fn m(): i64 { var r = g(5, 1); return r.a; }
syscall(60, m());
EOF
{
    echo "error:<source>:2:56: $(said RETNS)"
    echo "error:<source>:2:63: undefined variable 'zz9' (missing include or enum?)"
    echo "error:<source>:2:77: $(said RETNS)"
} > "$T/want"
for f in $FEW; do comp "$f" "$T/u.cyr"; refused "U the statement after a held return" "$f"; done

# A trait and a type that make no dyn are refused at the first source that is printed, which the base's was not.
cat > "$T/u.cyr" <<'EOF'
trait Sh { fn sh(self): i64; }
struct S1 { a: i64; }
impl Sh for S1 { fn sh(self: S1): i64 { return self.a; } }
fn show(d: dyn Sh): i64 { return d.sh(); }
fn two<U, V>(t: *U, x: V): *U { return t; }
fn g<T>(x: T, t: *S1): i64 { return show(two(t, x)); }
fn m(): i64 { var k: S1 = S1 { 1 }; return show(&k); }
syscall(60, m());
EOF
for f in $FEW; do
    comp "$f" "$T/u.cyr"
    if [ "$RC" -ne 0 ] && grep -q '^error:<source>:7:49: ' "$T/got"; then pass=$((pass + 1)); else bad "U dyn pair [$f]: rc $RC, no error at 7:49: $(head -1 "$T/got")"; fi
done

quiet() {   # <row> <source> <exit code>
    printf '%b' "$2" > "$T/q.cyr"
    for f in $FEW; do comp "$f" "$T/q.cyr"; runs "Q $1" "$f" "$3"; done
}
FI='struct TT { a: i64; b: i64; }\nfn idv<U>(z: U): U { return z; }\nfn g<T>(r: *T): i64 { return idv(*r).a; }\n'
quiet "another generic" "${FI}fn h<T>(r: *T): i64 { return g(r) + 1; }\nsyscall(60, 5);\n" 5
quiet "a stub" "${FI}fn h<T>(r: *T): i64 { return r.b + g(r); }\nsyscall(60, 5);\n" 5
quiet "a stub, called" "${FI}fn h<T>(r: *T): i64 { return r.b + g(r); }\nfn m(): i64 { var t = TT { 7, 8 }; return h(&t); }\nsyscall(60, m());\n" 15
quiet "an #inline generic in another" 'struct TT { a: i64; b: i64; }\nfn idv<U>(z: U): U { return z; }\n#inline\nfn il<U>(q: *U): i64 { return idv(*q).a; }\nfn g<T>(r: *T): i64 { return il(r) + 1; }\nfn m(): i64 { var t = TT { 7, 8 }; return g(&t); }\nsyscall(60, m());\n' 8
IL='include "lib/alloc.cyr"\ninclude "lib/fnptr.cyr"\nstruct TT { a: i64; b: i64; }\nfn TT_mul(p: TT, k: f64): TT { var r: TT = TT { p.a * 2, p.b * 2 }; return r; }\nfn idv<U>(z: U): U { return z; }\n'
quiet "a closure of an #inline generic in another" "${IL}#inline\nfn il<U>(q: *U): i64 { var c = |k| { var d = |j| idv(*q).a + j; return fncall1(d, k); }; return fncall1(c, 1); }\nfn g<T>(r: *T): i64 { return il(r) + 1; }\nfn m(): i64 { alloc_init(); var t = TT { 7, 8 }; return g(&t); }\nsyscall(60, m());\n" 9
quiet "a name bound in an #inline generic in another" "${IL}#inline\nfn il<U>(x: U): i64 { var v = x * 2.0; return v.a; }\nfn g<T>(y: T): i64 { return il(y) + 1; }\nfn m(): i64 { var t = TT { 7, 8 }; return g(t); }\nsyscall(60, m());\n" 15
quiet "a method result by its name" 'struct O { k: i64; }\nimpl O { fn mv<U>(self, z: U): U { return z; } }\nfn g<T>(x: T): i64 { var o = O { 1 }; var e = o.mv(x); return f64_to(e + 1.5); }\nsyscall(60, g(2.5));\n' 4

quiet "a struct returned by an #inline generic in another" 'struct Tz { a: i64; b: i64; c: i64; }\n#inline\nfn il<U>(z: U): Tz { return z; }\nfn g<T>(x: T): Tz { return il(x); }\nfn m(): i64 { var t = Tz { 1, 2, 3 }; return g(t).c; }\nsyscall(60, m());\n' 3
quiet "a name of an operator's result" 'fn idv<U>(z: U): U { return z; }\nfn g<T>(x: T): i64 { var e = idv(x) + x; return f64_to(e + 1.5); }\nsyscall(60, g(2.5));\n' 6

# ── E ──
# <row> ~ <the generic, nothing calls it> ~ <what is said>
cat > "$T/erows" <<'ROWS'
if-hard~fn g<T>(x: T, n: i64): T { return if (n) { 1 } else { ^1.5 }; }~MIX: an f64 here, an integer before it
if-two-more~fn g<T>(x: T, n: i64): T { return if (n == 1) { x } elif (n == 2) { 1 } else { ^1.5 }; }~MIX: an f64 here, an integer before it
if-two-more-last~fn g<T>(x: T, n: i64): T { return if (n == 1) { x } elif (n == 2) { 1.5 } else { ^1 }; }~MIX: an integer here, an f64 before it
if-struct-and-float~fn g<T>(x: T, s: S1, n: i64): T { return if (n == 1) { x } elif (n == 2) { 1.5 } else { ^s }; }~MIX: struct 'S1' here, an integer before it
if-words~fn g<T>(x: T, n: i64): i64 { var e: T = if (n == 1) { x } elif (n == 2) { 1.5 } elif (n == 3) { x } else { ^1 }; return n; }~MIX: an integer here, an f64 before it
if-words-operator~fn g<T>(x: T, n: i64): i64 { var e: T = if (n == 1) { x } elif (n == 2) { 2.0 * x } else { ^1 }; return n; }~MIX: an integer here, an f64 before it
if-words-struct~fn g<T>(x: T, s: S1, n: i64): i64 { var e = if (n == 1) { x } elif (n == 2) { s } elif (n == 3) { x } else { ^1 }; return n; }~MIX: an integer here, struct 'S1' before it
if-held-inside~fn g<T>(x: T, n: i64): i64 { var e = if (n) { if (n == 1) { x } else { 1.5 } } else { ^1 }; return n; }~MIX: an integer here, an f64 before it
if-held-its-own~fn g<T>(x: T, n: i64): i64 { var e = if (n) { if (n == 1) { idv(x) } else { n } } else { if (n == 1) { x } else { ^1.5 } }; return n; }~MIX: an f64 here, an integer before it
if-held-its-own-struct~fn g<T>(x: T, s: S1, n: i64): i64 { var e = if (n == 1) { if (n) { x } else { n } } elif (n == 2) { if (n) { 2.0 * (if (n) { x } else { ^s }) } else { x } } else { x }; return n; }~MIX: struct 'S1' here, an integer before it
if-comparison~fn g<T>(x: T, n: i64): i64 { var r = if (n) { x < 2 } else { ^1.5 }; return 1; }~MIX: an f64 here, an integer before it
if-size-of~fn g<T>(x: T, n: i64): i64 { var r = if (n) { sizeof(T) } else { ^1.5 }; return 1; }~MIX: an f64 here, an integer before it
if-pointer~fn g<T>(p: *T, n: i64): i64 { var r = if (n) { p } else { ^1.5 }; return 1; }~MIX: an f64 here, an integer before it
if-deref~fn g<T>(p: *T, n: i64): T { return if (n) { 1.5 } else { ^*p }; }~MIX: an integer here, an f64 before it
if-float-first~fn g<T>(x: T, n: i64): T { return if (n) { 1 } else { ^half(2.0) * x }; }~MIX: an f64 here, an integer before it
if-nested~fn g<T>(x: T, p: *T, n: i64): T { return if (n) { if (n) { x } else { *p } } else { ^1.5 }; }~MIX: an f64 here, an integer before it
if-into-a-struct~fn g<T>(x: T, n: i64): i64 { return take(^if (n) { x } else { 1.5 }); }~ARG
field-of-an-integer~fn g<T>(x: T, n: i64): i64 { return plain^(n).a; }~FLD plain
field-of-a-count~fn g<T>(x: T): i64 { return count^(x).a; }~FLD count
bound-integer~fn g<T>(x: T, n: i64): i64 { var v = n * x; return v.a^; }~S0 v
bound-no-operator~fn g<T>(x: T): i64 { var v = x + 1.5; return v.a^; }~S0 v
bound-comparison~fn g<T>(x: T, n: i64): i64 { var v = x < n; return idv^(v).a; }~FLD idv
bound-remainder~fn g<T>(x: T, n: i64): i64 { var v = x % 3 + 1; return idv^(v).a; }~FLD idv
bound-plain-field~fn g<T>(b: Px<T>, x: T): i64 { var v = b.n * x; return v.a^; }~S0 v
bound-plain-literal~fn g<T>(x: T): i64 { var c = Px<T> { x, 1 }; var v = c.n * x; return v.a^; }~S0 v
nested-plain~fn g<T>(b: Px<Px<T>>, n: i64): i64 { var r = if (n) { b.v.n } else { ^1.5 }; return 1; }~MIX: an f64 here, an integer before it
nested-untyped~fn g<T>(b: One<Pw<T>>): i64 { return idv^(b.v.k).a; }~FLD idv
nested-second-plain~fn g<T>(c: Pq<i64, One<T>>): i64 { return idv^(c.a).a; }~FLD idv
nested-bound~fn g<T>(b: One<One<T>>): i64 { var e = b.v; return idv^(e.v).a; }~FLD idv
nested-label~fn g<T>(x: T, n: i64): i64 { var r = plain(n: count<T>(x)); var v = n * x; return v.a^; }~S0 v
pointer-to-a-pointer~fn g<T>(h: **T): i64 { return (h + 1)^.a; }~PAR
beside~fn g<T>(r: *T): i64 { return idp(r).a + ^zz9; }~UN zz9
beside-in-the-call~fn g<T>(r: *T): i64 { return pick(*r, ^zz9).a; }~UN zz9
beside-another-statement~fn g<T>(r: *T): i64 { var q = idp(r).a; ^zz9 = 1; return q; }~UA zz9
dyn-deref~fn g<T>(h: *T): i64 { return show(^*h); }~DX
literal-fields~fn g<T>(x: T): i64 { var s = TT { x, 0 }; var c = |k| k + ^s; return fncall1(c, 1); }~CAP s.a
literal-targs~fn g<T>(x: T): i64 { var s = Two<i64> { x, 0 }; var c = |k| k + ^s; return fncall1(c, 1); }~CAP s.u
struct-of-another-name~fn g<T>(x: T, b: One<TT>): i64 { return pxg<T>(^b); }~PASS b pxg
struct-of-another-second~fn g<T>(b: Pq<T, TT>): i64 { var c: Pq<TT, S1>; c = ^b; return 1; }~COPY b c
struct-field-of-another~fn g<T>(b: One<T>, h: *Pf<TT>): i64 { h.b = ^b; return 1; }~FCOPY b b
struct-declared-another~fn g<T>(x: T): i64 { var c: One<T> = pxmk^(); return 1; }~DECL
struct-literal-short~fn g<T>(x: T): i64 { var y = Nt { 1, 3 ^}; return y.k; }~SHORT
struct-returned-another~fn g<T>(b: One<T>): Px<TT> { return ^b; }~RETID
struct-returned-its-own-T~fn g<T>(x: T): Px<T> { return ^x; }~RET9 Px x
struct-returned-if~fn g<T>(x: T, n: i64): Tz { return ^if (n) { x } else { x }; }~RETW
ROWS
{ cat "$T/pre"; printf 'fn plain(n: i64): i64 { return n; }\nfn count<U>(z: U): i64 { return 1; }\nfn pick<U>(z: U, n: i64): U { return z; }\n'; } > "$T/epre"
NE=$(($(wc -l < "$T/epre") + 1))
erow=0
while IFS='~' read -r row gen codes; do
    [ -n "$row" ] || continue
    erow=$((erow + 1))
    { cat "$T/epre"; printf '%s\nsyscall(60, 5);\n' "$gen" | tr -d '^'; } > "$T/e.cyr"
    wants "$NE" "$gen" "$codes"
    for f in $FEW; do comp "$f" "$T/e.cyr"; refused "E $row" "$f"; done
done < "$T/erows"
[ "$erow" -ge 45 ] || bad "E: $erow rows were read (floor 45)"

# ── O ── (`object;` and `shared;` are x86_64 ELF's alone)
# `one` and `two` bind each other, and `two` is written above what makes it one of these.
cat > "$T/o.body" <<'EOF'
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/slice.cyr"
trait Sh { fn sh(self): i64; }
impl Sh for f64 { fn sh(self): i64 { return 4; } }
struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn two<T>(r: *T, n: i64): i64 { return one(r, n); }
fn one<T>(r: *T, n: i64): i64 { if (n > 0) { return two(r, n - 1); } return binds(r); }
fn binds<T>(r: *T): i64 { return held(r) + 1; }
fn held<T>(r: *T): i64 { return idv(*r).a + 5; }
fn mix<T>(x: T, n: i64): T { return if (n) { x } else { 1.5 }; }
fn width<T>(p: *T): i64 { var s: [T] = 0; slice_set(&s, p, 3); var r: [i8] = s; return r.len; }
fn stub<T>(r: *T): i64 { return r.b; }
fn bound<T: Sh>(x: T): i64 { return x.sh(); }
struct Bx<T> { u: T; w: T; }
fn capt<T>(x: T): i64 { var s = Bx<T> { x, x }; var c = |k| (k + s) & 1; return fncall1(c, 1); }
fn usf(): i64 {
    alloc_init();
    var t = TT { 7, 8 };
    var b[16];
    var bp: *i8 = &b;
    return held(&t) + binds(&t) + one(&t, 3) + width(bp) + stub(&t) + bound(2.5) + f64_to(mix(2.5, 1) * 2.0) + idv(1) + capt<i32>(4);
}
EOF
HOLES="held binds one two mix width stub bound capt"
"$CC" < programs/cyrld.cyr > "$T/cyrld" 2> "$T/err" && [ -s "$T/cyrld" ] && chmod +x "$T/cyrld" || bad "O cyrld does not build: $(head -1 "$T/err")"
obj() {   # <name>: $T/<name>.o of $T/<name>.cyr
    RC=0; "$CC" < "$T/$1.cyr" > "$T/$1.o" 2> "$T/err" || RC=$?
    [ "$RC" = 0 ] && [ -s "$T/$1.o" ] || bad "O $1.cyr does not compile, rc $RC: $(head -1 "$T/err" | cut -c1-170)"
}
links() {   # <row> <exit code> <object>...: cyrld links them and the program gives that code
    _l=$1; _w=$2; shift 2; rm -f "$T/linked"
    RC=0; "$T/cyrld" -o "$T/linked" "$@" > "$T/err" 2>&1 || RC=$?
    if [ "$RC" != 0 ] || [ ! -s "$T/linked" ]; then bad "O $_l: cyrld, rc $RC: $(grep -a -m2 '^error' "$T/err" | tr '\n' ' ')"; return 0; fi
    chmod +x "$T/linked"; RC=0; timeout 20 "$T/linked" > /dev/null 2>&1 || RC=$?
    if [ "$RC" = "$_w" ]; then pass=$((pass + 1)); else bad "O $_l: exit $RC, want $_w"; fi
}
{ echo 'object;'; cat "$T/o.body"; } > "$T/lib.cyr"
printf 'object;\nvar r = 9;\nr = usf() + idv(100);\nsyscall(60, r);\n' > "$T/use.cyr"
obj lib; obj use
links "object, each at the type that takes it, and idv at an i64 from the other object" 160 "$T/use.o" "$T/lib.o"
for h in $HOLES; do
    printf 'object;\nvar t: i64[4];\nvar r = 9;\nr = %s(&t, 0);\nsyscall(60, r);\n' "$h" > "$T/call.cyr"
    obj call
    RC=0; "$T/cyrld" -o "$T/linked" "$T/call.o" "$T/lib.o" > "$T/got" 2>&1 || RC=$?
    said=$(grep -a '^error' "$T/got" || true)
    if [ "$RC" != 0 ] && [ "$said" = "error: unresolved reference to '$h'" ]; then pass=$((pass + 1))
    else bad "O object: $h, called from another object: cyrld rc $RC, want one error, unresolved reference to '$h': $(echo "$said" | head -2 | cut -c1-120 | tr '\n' ' ')"; fi
done
# One library's generic, which nothing uses, in two objects of a program; and sixty in one, whose names are three bytes longer.
printf 'object;\nfn stub<T>(r: *T): i64 { return r.b; }\nfn usf(): i64 { return 5; }\n' > "$T/d1.cyr"
printf 'object;\nfn stub<T>(r: *T): i64 { return r.b; }\nvar r = 9;\nr = usf();\nsyscall(60, r);\n' > "$T/d2.cyr"
obj d1; obj d2
links "in two objects" 5 "$T/d2.o" "$T/d1.o"
{
    printf 'object;\nfn usf(): i64 { return 5; }\nfn us2(): i64 { return 1; }\n'
    i=0; while [ $i -lt 60 ]; do echo "fn s$i<T>(r: *T): i64 { return r.b; }"; i=$((i + 1)); done
} > "$T/d3.cyr"
printf 'object;\nvar r = 9;\nr = usf() + us2();\nsyscall(60, r);\n' > "$T/d4.cyr"
obj d3; obj d4
links "sixty of them" 6 "$T/d4.o" "$T/d3.o"

{ echo 'shared;'; cat "$T/o.body"; } > "$T/so.cyr"
RC=0; "$CC" < "$T/so.cyr" > "$T/x.so" 2> "$T/err" || RC=$?
[ "$RC" = 0 ] && [ -s "$T/x.so" ] || bad "O shared: so.cyr does not compile, rc $RC: $(head -1 "$T/err" | cut -c1-170)"
{
    for i in syscalls alloc string str fmt io vec hashmap mmap dynlib fnptr; do echo "include \"lib/$i.cyr\""; done
    printf 'fn host(h): i64 {\n'
    n=1; for h in $HOLES; do printf '    if (dynlib_sym(h, "%s") != 0) { return %s; }\n' "$h" "$n"; n=$((n + 1)); done
    cat <<'EOF'
    var u = dynlib_sym(h, "usf");
    var i = dynlib_sym(h, "idv");
    if (u == 0 || i == 0) { return 213; }
    return fncall0(u) + fncall1(i, 100);
}
fn m(): i64 {
    alloc_init();
    if (dynlib_bootstrap_cpu_features() != 0) { return 210; }
    var h = dynlib_open("./x.so");
    if (h == 0) { return 211; }
    if (dynlib_init(h) != 0) { return 212; }
    return host(h);
}
syscall(60, m());
EOF
} > "$T/host.cyr"
RC=0; "$CC" < "$T/host.cyr" > "$T/host" 2> "$T/err" || RC=$?
[ "$RC" = 0 ] && [ -s "$T/host" ] && chmod +x "$T/host" || bad "O shared: the host does not compile, rc $RC: $(head -1 "$T/err" | cut -c1-170)"
RC=0; (cd "$T" && timeout 30 ./host > /dev/null 2>&1) || RC=$?
if [ "$RC" = 160 ]; then pass=$((pass + 1))
else bad "O shared: $RC, a held one is exported (1 - 9 of $HOLES), 210 - 213 the loader; want 160"; fi

if [ "$fail" -ne 0 ]; then echo "FAIL: $G: $fail failed, $pass passed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $pass rows — a generic's error at an i64 is printed when something uses it at one, once; what no T mends, where it is written; an object gives away no base without an i64 instance; on [$(echo $ALL)]$DRV_NOTYET_SAID"
