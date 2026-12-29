#!/bin/sh
# tests/gates/frontend/inline_enum_refused.sh — 6.7.23
#
# WHAT `enum E: union { V(T); W(); }` REFUSES, each by ONE error at its token, no warning, no binary, the next statement's
# own error still reported. The layout and the values are tests/tcyr/crossos/inline_enum_layout.tcyr and
# inline_enum_values.tcyr.
#
#   D   the declaration: no payload, a bare member, two types or named fields in one variant (the user's D19), type
#       parameters, the enum by value in itself (also through a generic), an inline array, a tuple, a slice, a u128, a
#       dyn (also one a struct holds), a vector, an unknown type, one declared below (a pointer's and a generic's too), two
#       variants of one tag or one name, an unclosed list, a missing separator, another word after the `:`
#   P   where it stands: after the first statement, in a fn, in a block; again with other variants, where a struct of its
#       name stands; a field, an array and a `Vec` of it above it, as a struct declared below its use is refused
#   L   a literal `E { .. }`: a local, named, a global in both zones, an argument, a return, nested, a holder's leaves
#   S   a store to `.tag`: plain, compound, through a `*E`, a chain, a for step, a closure, a method, a multi-assignment
#   T   the tag given for a value: `var e: E = W;`, assigned, passed, returned in each size class, stored; a global's, in
#       both zones, also one that holds an address; a branch of an if expression in each place; an operator's right operand
#   Q   `?` on a value, and `match e.tag`'s arm that calls a variant
#   M   a `match` over a value: an arm that binds no name, two, a literal, or a name where there is no payload; an arm of
#       another enum, an unknown one, an integer, an expression; a match on the tag or on an untyped word that binds; the
#       subject's own error alone, a call's result at top level; the name after its arm, a wrong use of it; an arm
#       without its `=>`, a header without its `{`
#   V   coverage (the user's D18): a variant left out is a warning, and an error under --strict, over the value or its
#       tag; a plain enum's stays a warning there; a second arm for one
#   G   at top level: any other call's struct result into a global, a constructor's call under another type's annotation,
#       as an argument, in a larger expression; its own argument's error; a `;` left out; the enum below the global
#   K   runs: what stands beside each of those, exit 9
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: no_payload_taken src/frontend/parse/types/enum_union.cyr _eu_end "if (_eu_has == 0) {" => "if (0 == 1) {" -> "D1 "
# mutant: bare_member_taken src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "if (vnoff >= 0) { _eu_bare(S, vti, vnoff); }" => "" -> "D3 "
# mutant: second_type_dropped src/frontend/parse/types/enum_union.cyr _eu_shape "if (k > 0) {" => "if (0 == 1) {" -> "D4 "
# mutant: named_fields_misread src/frontend/parse/types/enum_union.cyr _eu_shape "if (n == 49) {" => "if (0 == 1) {" -> "D5 "
# mutant: type_parameters_taken src/frontend/parse/types/enum_union.cyr _eu_open "if (TOKTYP(S, eti + 1) == 19) { _eu_bad = 1; }" => "" -> "D7 "
# mutant: self_by_value src/frontend/parse/types/enum_union.cyr _eu_named "var self = STREQ(S, tn, own);" => "var self = 0;" -> "D9 "
# mutant: self_in_generic src/frontend/parse/types/enum_union.cyr _eu_named "self = _targs_name(S, a + 2, own);" => "" -> "D10 "
# mutant: array_by_value src/frontend/parse/types/enum_union.cyr _eu_shape "if (n == 28) {" => "if (0 == 1) {" -> "D11 "
# mutant: dyn_held_taken src/frontend/parse/types/enum_union.cyr _eu_named "if (_dyn_held(S, fs) == 1) {" => "if (0 == 1) {" -> "D17 "
# mutant: dyn_said_twice src/frontend/parse/types/dyn.cyr _dyn_pos_paren "if (_eu_find(o - 1) != 0) { return 0; }" => "" -> "D16 "
# mutant: generic_payload_said_twice src/frontend/parse/types/enum_union.cyr _eu_gen_prescan "if (_had_error == 1) { _eu_no(S, o - 1); }" => "" -> "D22 "
# mutant: one_tag_two_variants src/frontend/parse/types/enum_union.cyr _eu_tag "if (vec_get(_eu_seen, i + 1) == val) {" => "if (0 == 1) {" -> "D23 "
# mutant: one_name_two_variants src/frontend/parse/types/enum_union.cyr _eu_tag "if (STREQ(S, vec_get(_eu_seen, i), vnoff) == 1) {" => "if (0 == 1) {" -> "D25 "
# mutant: keyword_copied src/frontend/parse/types/enum_union.cyr _eu_pty "if (t == 168 || t == 60) {" => "if (t == 0) {" -> "D38 "
# mutant: refused_call_undefined src/frontend/parse/types/enum_union.cyr _eu_reg "_dl_fn_quiet(S, vnoff, vti, 0);" => "" -> "D3 "
# mutant: refused_value_untyped src/frontend/parse/types/enum_union.cyr _eu_reg "if (_eu_sid > 0) { SFRS(S, FINDFN(S, vnoff), _eu_sid); }" => "" -> "D33 "
# mutant: refused_call_unframed src/frontend/parse/fn/call_agg.cyr _refuse_toplevel_struct_call "if (_dl_fn_said(FINDFN(S, noff)) == 1) { _had_error = 1; return 0; }" => "" -> "D36 "
# mutant: frame_said_twice src/frontend/parse/types/enum_union.cyr _eu_big "_slots_said = 1;" => "" -> "D37 "
# mutant: redeclared_variant_undefined src/frontend/parse/types/enum_union.cyr _eu_redef "if (bad == 1) { _eu_redef_fn(S, L64(r)); }" => "" -> "P11 "
# mutant: redeclared_value_untyped src/frontend/parse/types/enum_union.cyr _eu_redef_fn "SFRS(S, FINDFN(S, TOKVAL(S, vti)), _eu_prev);" => "" -> "P12 "
# mutant: late_constructors_left src/frontend/parse/fn/def.cyr _dl_skip_at "_eu_step(S);" => "" -> "P1 "
# mutant: inner_union_said src/frontend/parse/fn/def.cyr _dl_inner_at "if (_eu_hdr(S, i) == 1) { return 0; }" => "" -> "P2 "
# mutant: redeclared_silently src/frontend/parse/types/enum_union.cyr _eu_redef "if (_eu_same(S) == 0) {" => "if (0 == 1) {" -> "P4 "
# mutant: nullary_not_compared src/frontend/parse/types/enum_union.cyr _eu_same "if (STREQ(S, TOKVAL(S, L64(ra)), TOKVAL(S, L64(rb))) == 0) { return 0; }" => "" -> "P5 "
# mutant: word_field_above src/frontend/parse/types/enum_union.cyr _eu_kw "if (_eu_at(S, k) > 0) { return 40; }" => "" -> "P7 "
# mutant: literal_taken src/frontend/parse/types/enum_union.cyr _eu_lit "if (_eu_is(S, sid) == 0) { return 0; }" => "return 0;" -> "L1 "
# mutant: leaves_taken src/frontend/parse/decl/struct_lit.cyr _spi_nested "if (_eu_is(S, ft) == 1) {" => "if (0 == 1) {" -> "L8 "
# mutant: tag_stored src/frontend/parse/decl/field.cyr _fst_on "if (_eu_tag_store(S, _rlf_si, _rlf_fi) == 1) { return 0; }" => "" -> "S1 "
# mutant: tag_for_a_local src/frontend/parse/decl/var.cyr PARSE_VAR "_eu_tagv(S, scv_start, 0 - pscale);" => "" -> "T1 "
# mutant: tag_assigned src/frontend/parse/types/enum_union.cyr _eu_taga "if (GLPTRP(S, li) != 0) { return 0; }" => "return 0;" -> "T4 "
# mutant: tag_passed src/frontend/parse/fn/sig.cyr _arg_push_snap "if (_eu_mk != 0) { _eu_tagp(S, fi, argc); }" => "" -> "T5 "
# mutant: tag_returned src/frontend/parse/fn/ret.cyr PARSE_RETURN "_eu_ret(S, st);" => "" -> "T8 "
# mutant: tag_in_a_field src/frontend/parse/decl/field.cyr _fst_on "_eu_tagv(S, fsrc, ft);" => "" -> "T9 "
# mutant: tag_through_a_pointer src/frontend/parse/deref_store.cyr _dst_struct "_eu_tagv(S, GTI(S), sid);" => "" -> "T10 "
# mutant: tag_in_the_zone src/frontend/parse/decl/gvar_init.cyr EMIT_GVAR_INITS "if (gps < 0) { _eu_tagv(S, GTI(S), 0 - gps); }" => "" -> "T12 "
# mutant: tag_into_a_global src/frontend/parse/assign_copy.cyr _pcmpe_struct_assign "if (_eu_mk != 0) { _eu_taga(S, noff); }" => "" -> "T14 "
# mutant: tag_into_a_handle src/frontend/parse/types/enum_union.cyr _eu_taga "if (vi < 0) { return 0; }" => "if (GVPM(S, vi) != 2) { return 0; }" -> "T16 "
# mutant: tag_into_a_pointer src/frontend/parse/types/enum_union.cyr _eu_taga "if (_gv_ptr_sid(S, vi) > 0) { return 0; }" => "" -> "K23 "
# mutant: tag_in_a_branch src/frontend/parse/types/enum_union.cyr _eu_tagv "if (TOKTYP(S, i) == 15) {" => "if (0 == 1) {" -> "T17 "
# mutant: branch_advice_refused src/frontend/parse/types/enum_union.cyr _eu_tagv "if (_eu_br == 1) {" => "if (0 == 1) {" -> "T17 "
# mutant: branch_types_differ_too src/frontend/parse/ctrl.cyr _ie_kind "if (_eu_mk != 0) { if (_eu_tagd(S, bti) == 1) { return 0; } }" => "" -> "T20 "
# mutant: nested_branch_differs_too src/frontend/parse/types/enum_union.cyr _eu_tagd "if (TOKTYP(S, i) == 15) {" => "if (0 == 1) {" -> "T20 "
# mutant: part_of_a_value_refused src/frontend/parse/types/enum_union.cyr _eu_tagv "if (_eu_whole(S, _eu_ifx(S, i, 0), k) == 0) { return 0; }" => "" -> "K21 "
# mutant: tag_as_an_operand src/frontend/parse/fn/call_agg.cyr _op_rhs "if (_eu_mk != 0) { _eu_tago(S, fi); }" => "" -> "T21 "
# mutant: part_of_an_operand_refused src/frontend/parse/types/enum_union.cyr _eu_whole "if (_op_opd_cont(S, _eu_opd, t) == 0) { return 1; }" => "return 1;" -> "K22 "
# mutant: hidden_constant_refused src/frontend/parse/types/enum_union.cyr _eu_const "if (FINDLOCAL(S, n) >= 0) { return 0 - 1; }" => "" -> "K4 "
# mutant: question_mark_on_a_call src/frontend/parse/expr/term.cyr _term_q "if (_eu_qmark(S) == 1) { STI(S, GTI(S) + 1); return 0; }" => "" -> "Q1 "
# mutant: question_mark_statement src/frontend/parse/stmt.cyr _stmt_qmark "if (_eu_qmark(S) == 1) { STI(S, GTI(S) + 1); return 0; }" => "" -> "Q2 "
# mutant: arm_without_a_name src/frontend/parse/match_enum.cyr _em_arm "elif (n != 1) { ok = 0; }" => "" -> "M2 "
# mutant: literal_for_a_name src/frontend/parse/match_enum.cyr _em_arm "elif (TOKTYP(S, _mva_o + 1) != 2) { ok = 0; }" => "" -> "M3 "
# mutant: name_without_payload src/frontend/parse/match_enum.cyr _em_arm "if (pl == 0) { if (n != 0) { ok = 0; } }" => "if (pl == 0) { }" -> "M4 "
# mutant: other_enum_taken src/frontend/parse/match_enum.cyr _em_vi "if (STREQ(S, TOKVAL(S, _mva_q), n) == 0) { return 0 - 1; }" => "" -> "M6 "
# mutant: expression_arm_said_twice src/frontend/parse/match_enum.cyr _em_noarm "if (_own_err(en, he) == 1) { return 0; }" => "" -> "M8 "
# mutant: subject_cascade src/frontend/parse/match_enum.cyr _em_quiet "if (_own_err(en, hd) == 1) { return 1; }" => "" -> "M11 "
# mutant: undefined_call_cascade src/frontend/parse/match_enum.cyr _em_nofn "if (fi < 0) { return 0; }" => "return 0;" -> "M12 "
# mutant: intrinsic_refused_unsaid src/frontend/parse/match_enum.cyr _em_nofn "if (fi < 0) { return 0; }" => "if (fi < 0) { return 1; }" -> "M24 "
# mutant: top_level_call_unframed src/frontend/parse/match_enum.cyr _em_call "_refuse_toplevel_struct_call(S, TOKVAL(S, a));" => "" -> "M13 "
# mutant: reserved_name_said_twice src/frontend/parse/match_enum.cyr _em_take "if (_RSV_INTRINSIC_DECL(S, nm, x, 0) == 1) { return 0; }" => "_RSV_INTRINSIC_DECL(S, nm, x, 0);" -> "M16 "
# mutant: half_an_arm_cascade src/frontend/parse/match_enum.cyr _em_noarm "if (_em_half(S) == 1) { return 0; }" => "" -> "M17 "
# mutant: refused_arm_warned src/frontend/parse/switch.cyr PARSE_MATCH "if (arm_vi < 0) { had_default = 1; }" => "" -> "M5 "
# mutant: strict_ignored src/frontend/parse/switch.cyr _match_cov_warn "if (eid > 0) { strict = _em_is_eid(S, eid); }" => "" -> "V3 "
# mutant: strict_for_every_enum src/frontend/parse/switch.cyr _match_cov_warn "strict = _em_is_eid(S, eid);" => "strict = 1;" -> "V5 "
# mutant: no_arm_uncounted src/frontend/parse/switch.cyr PARSE_MATCH "if (match_eid == 0) { match_eid = _em_eid(S, es); }" => "" -> "V2 "
# mutant: lint_refuses_unknown_subject src/frontend/parse/match_enum.cyr _em_quiet "if (_syntax_only == 1) { return 2; }" => "" -> "N1:"
# mutant: generic_call_arm_silent src/frontend/parse/fn/held.cyr _gth_open "    if (_gth_base(S) < 0) { return 0; }\n" => "" -> "M21 "
# mutant: generic_base_silent src/frontend/parse/match_enum.cyr _em_quiet "st) == 1) { return 3; }" => "st) == 1) { return 2; }" -> "M22 "
# mutant: generic_base_name_silent src/frontend/parse/match_enum.cyr _em_quiet "he) == 1) { return 3; }" => "he) == 1) { return 2; }" -> "M23 "
# mutant: generic_base_said_early src/frontend/parse/switch.cyr _mva_refused "g = _gth_open(S);" => "" -> "K16 "
# mutant: generic_base_name_refused src/frontend/parse/match_enum.cyr _em_quiet "    if (_gth_dep(S, st, he) == 1) { return 3; }" => "" -> "K25 "
# mutant: generic_base_refused src/frontend/parse/match_enum.cyr _em_quiet "if (_dsr_tdep(S, st, he, st) == 1) { return 3; }" => "" -> "K24 "
# mutant: closure_captures_the_arms_name src/frontend/parse/expr/closure.cyr _cl_prescan_body "if (_em_pat(S, GTI(S)) > 0) { _cl_prescan_arm(S); t = 0 - 1; }" => "if (0 == 1) { }" -> "K14 "
# mutant: outer_annotation_read src/frontend/parse/assign_copy.cyr _asa_back "h = _em_ann(S, noff, k);" => "" -> "M20 "
# mutant: if_expression_header_lost src/frontend/parse/ctrl.cyr _hdr_brace "if (d > 0) { ti = _tok_skip_block(S, ti, GTCNT(S)); t = 0; }" => "" -> "K13 "
# mutant: global_unframed src/frontend/parse/types/enum_union.cyr _eu_ginit "if (fi < 0) { return 0; }" => "return 0;" -> "K17 "
# mutant: late_global_unframed src/frontend/parse/types/enum_union.cyr _eu_gvar "if (fi < 0) { return 0; }" => "return 0;" -> "K18 "
# mutant: assigned_global_unframed src/frontend/parse/types/enum_union.cyr _eu_gasg "if (fi < 0) { return 0; }" => "return 0;" -> "K19 "
# mutant: any_call_framed src/frontend/parse/types/enum_union.cyr _eu_gsrc "if (_eu_is_ctor(S, fi) == 0) { return 0 - 1; }" => "if (fi < 0) { return 0 - 1; } if (GFRS(S, fi) <= 0) { return 0 - 1; }" -> "G1 "
# mutant: annotation_ignored src/frontend/parse/types/enum_union.cyr _eu_gvar "if (ann != 0) { if (pscale != 0 - GFRS(S, fi)) { return 0; } }" => "" -> "G2 "
# mutant: rest_of_expression_dropped src/frontend/parse/types/enum_union.cyr _eu_gsrc "if (_dt_rhs_end(S, e) == 0) { return 0 - 1; }" => "" -> "G4 "
# mutant: top_level_call_said_twice src/frontend/parse/deref_store.cyr _sop_rchk "if (_ret_agg_class(S, _dsr_afi) == 2) { return 1; }" => "" -> "G3 "
# mutant: arm_calls_constructor src/frontend/parse/switch.cyr _mva_refused "if (_var_ctor_get(vi) < 8) { vi = 0 - 1; }" => "vi = 0 - 1;" -> "Q4 "
set -u
G=inline_enum_refused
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
# runs <row> <what> <source>: no error and no warning from each compiler, and exit 9.
runs() {
    printf '%b' "$3" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ] || [ -n "$got" ]; then bad "$1 ($leg): $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; continue; fi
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
# e <line:col> <message>: one error line.
e() { printf '%s' "error:<source>:$1: $2"; }
# ref <row> <what> <its error> <source>: that error, then the next statement's, `syscall(60, 1 2);` on a line of its own.
ref() {
    n=$(printf '%b' "$4" | grep -c '')
    refused "$1" "$2" "$3\nerror:<source>:$((n + 1)):15: expected ')', got number 2" "$4\nsyscall(60, 1 2);\n"
}
U='enum E: union { V(i64); W(); }'
H='struct H { c: i64; e: E; d: i64; }'

echo "D. the declaration"
NOP="enum 'E' has no variant with a payload - declare it without \`: union\`"
ref D1 "no variant with a payload" "$(e 1:9 "$NOP")" 'enum E: union { A(); B(); }'
ref D2 "no variant" "$(e 1:9 "$NOP")" 'enum E: union { }'
ref D3 "a bare member, its uses silent" "$(e 1:25 "a variant of a \`: union\` enum that carries nothing is declared \`W()\`")" 'enum E: union { V(i64); W; }\nfn f(): i64 { var e: E = W(); return e.tag + W; }'
ref D4 "two types (D19)" "$(e 2:20 "variant 'V' takes one payload type - name a struct that holds them all")" 'struct A { x: i64; }\nenum E: union { V(A, i64); W(); }\nfn f(): i64 { var e: E = V(1, 2); return e.tag; }'
NF="variant 'V' takes one payload type, not named fields - name a struct that holds them"
ref D5 "a named field (D19)" "$(e 1:19 "$NF")" 'enum E: union { V(x: f64); W(i64); }'
ref D6 "... two" "$(e 1:19 "$NF")" 'enum E: union { V(a: f64, b: f64); W(i64); }'
TP="a \`: union\` enum takes no type parameters"
ref D7 "type parameters, and a use with arguments" "$(e 1:7 "$TP")" 'enum E<T>: union { V(T); W(); }\nfn f(e: E<i64>): i64 { var q: E<i64> = V(1); return 0; }'
ref D8 "... an unknown bound" "$(e 1:7 "$TP")" 'enum E<T: Nope>: union { V(i64); W(); }'
SV="variant 'V' cannot carry its own enum by value - carry a pointer to one, \`*E\`"
ref D9 "itself by value" "$(e 1:19 "$SV")" 'enum E: union { V(E); W(i64); }'
ref D10 "... in a generic" "$(e 2:19 "$SV")" 'struct Box<T> { v: T; }\nenum E: union { V(Box<E>); W(i64); }'
ref D11 "an inline array" "$(e 1:19 "variant 'V' cannot carry an inline array by itself - put it in a struct (\`struct K { b: u8[16]; }\`) and carry that")" 'enum E: union { V(u8[16]); W(i64); }\nfn f(): i64 { var e: E = V(1); return 0; }'
ref D12 "a tuple" "$(e 1:19 "variant 'V' cannot carry a tuple - name a struct that holds its elements")" 'enum E: union { V((i64, f64)); W(i64); }'
SL="variant 'V' cannot carry a slice (a slice is a fn's local) - carry a struct of its pointer and its length"
ref D13 "a slice" "$(e 1:19 "$SL")" 'enum E: union { V([i64]); W(i64); }'
ref D14 "... spelled out" "$(e 1:19 "$SL")" 'enum E: union { V(slice<i64>); W(i64); }'
ref D15 "a u128" "$(e 1:19 "variant 'V' cannot carry a u128 yet")" 'enum E: union { V(u128); W(i64); }'
DY="variant 'V' cannot carry a dyn - another variant's payload would write its words"
TR='trait Show { fn show(self): i64; }\n'
ref D16 "a dyn" "$(e 2:19 "$DY")" "${TR}enum E: union { V(dyn Show); W(i64); }"
ref D17 "a struct that holds one" "$(e 3:19 "$DY")" "${TR}struct D { o: dyn Show; }\nenum E: union { V(D); W(i64); }"
ref D18 "a vector" "$(e 1:19 "variant 'V' cannot carry a vector - carry a struct of its lanes")" 'enum E: union { V(f64v4); W(i64); }'
UK="unknown type 'Nope' for the payload of variant 'V'"
ref D19 "an unknown type" "$(e 1:19 "$UK")" 'enum E: union { V(Nope); W(i64); }\nfn f(): i64 { var e: E = V(1); return e.tag; }'
ref D20 "... a Vec's" "$(e 1:23 "$UK")" 'enum E: union { V(Vec<Nope>); W(i64); }'
ref D21 "a type declared below" "$(e 1:19 "payload type 'Late' is declared after its use; declare it above the enum of variant 'V'")" 'enum E: union { V(Late); W(i64); }\nstruct Late { a: i64; }\nfn f(x: Late): i64 { var e: E = V(x); return e.tag; }'
ref D22 "a generic's unknown argument" "$(e 2:23 "unknown type 'Nope' as a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)")" 'struct Box<T> { v: T; }\nenum E: union { V(Box<Nope>); W(i64); }'
ref D23 "two variants of one tag" "$(e 1:29 "variants 'V' and 'W' have one tag, 1 - each variant of a \`: union\` enum needs its own")" 'enum E: union { V(i64) = 1; W(i32) = 1; X(); }'
ref D24 "... one counted" "$(e 1:41 "variants 'V' and 'X' have one tag, 2 - each variant of a \`: union\` enum needs its own")" 'enum E: union { V(i64) = 2; U(i32) = 1; X(); }'
ref D25 "two variants of one name" "$(e 1:25 "variant 'V' is declared twice in this enum")" 'enum E: union { V(i64); V(f64); }\nfn f(): i64 { var e: E = V(1); return e.tag; }'
ref D26 "a number for a type" "$(e 1:19 "expected identifier, got number 5")" 'enum E: union { V(5); W(i64); }'
ref D27 "an unclosed list" "$(e 1:22 "expected ')', got ';'")" 'enum E: union { V(i64; W(i64); }'
ref D28 "no separator" "$(e 1:24 "expected ';' or ',' between enum members")" 'enum E: union { V(i64) W(i64); }\nfn f(): i64 { var e: E = W(3); return e.tag; }'
ref D29 "an array after a pointer" "$(e 1:23 "expected ')', got '['")" 'enum E: union { V(*i64[4]); W(i64); }'
ref D30 "another word after the :" "$(e 1:9 "expected stack or union, got identifier 'foo'")" 'enum E: foo { V(i64); }'
ref D31 "a payload too large for a frame, once" "$(e 2:17 "a value of 'E' is 120008 bytes, too large for a fn's frame - let the variant carry a pointer to its payload, \`*T\`")" 'struct K { b: u8[120000]; }\nenum E: union { V(K); W(); }'
ref D32 "a variant that is an intrinsic" "$(e 1:17 "reserved intrinsic name 'mulh64' (cannot be used as an identifier: the compiler lowers every call to it; rename the fn/variable/param)")" 'enum E: union { mulh64(i64); W(); }'
ref D38 "a const or an enum for a type, once" "$(e 1:20 "expected identifier, got reserved keyword 'const' (cannot be used as an identifier; rename the variable/field/fn)")" 'enum E: union { V(*const i64); W(i64); }'
ref D39 "... with no pointer" "$(e 1:19 "expected identifier, got reserved keyword 'enum' (cannot be used as an identifier; rename the variable/field/fn)")" 'enum E: union { V(enum); W(i64); }\nfn f(): i64 { var e: E = W(3); return e.tag; }'
FE='fn f(e: *E): i64 { return 0; }'
ref D33 "a refused variant, the uses of its value silent" "$(e 1:19 "$UK")" "enum E: union { V(Nope); T(i64); W(); }\n$FE\nfn g(): i64 { var e: E = V(1); e = V(2); e = W(); return f(&e); }"
ref D34 "... under type parameters" "$(e 1:7 "$TP")" "enum E<T>: union { V(i64); W(); }\n$FE\nfn g(): i64 { var e: E = V(1); match e { V(x) => { return x; } W() => { } } return f(&e) + e.tag; }"
ref D35 "... of two types, untyped" "$(e 1:22 "variant 'V' takes one payload type - name a struct that holds them all")" "enum E: union { V(i64, i64); T(i64); W(); }\n$FE\nfn g(): i64 { var e = V(1, 2); var d: E = V(1, 2); return f(&e) + f(&d); }"
ref D36 "... returned, matched, stored, an operand, at top level" "$(e 1:19 "$UK")" "enum E: union { V(Nope); T(i64); W(); }\nstruct H { c: i64; e: E; }\n$FE\nfn E_add(a: E, b: E): E { return a; }\nfn r(): E { return V(1); }\nvar g: E = V(1);\nvar h = V(2);\nfn u(p: *E): i64 { var e: E = V(1) + W() + V(2); var h2 = H { 1, V(2) }; h2.e = V(3); *p = V(4); g = V(5); match V(6) { T(y) => { return y; } _ => { } } return f(&g) + f(&h); }\ng = V(7);"
refused D37 "... too large for a frame, a local of it" "$(e 2:17 "a value of 'E' is 120008 bytes, too large for a fn's frame - let the variant carry a pointer to its payload, \`*T\`")" "struct K { b: u8[120000]; }\nenum E: union { V(K); W(); }\n$FE\nfn g(k: *K): i64 { var e: E = W(); e = V(*k); return f(&e); }\n"

echo "P. where it stands"
ref P1 "after the first statement" "$(e 3:1 "an \`enum\` declaration must come before the first top-level statement (line 2)")" "var k = 1;\nk = 2;\n$U\nfn f(): i64 { var e: E = V(1); return e.tag; }"
ref P2 "in a fn" "$(e 1:15 "an \`enum\` declaration belongs to the declaration section at top level, not inside a fn body")" "fn f(): i64 { $U var e: E = V(1); return e.tag; }"
ref P3 "in a block" "$(e 1:15 "an \`enum\` declaration belongs to the declaration section at top level, not inside a block")" "if (1 == 1) { $U var e: E = V(1); }"
AG="enum 'E' is declared again with other variants"
ref P4 "again, another payload" "$(e 2:6 "$AG")" "$U\nenum E: union { V(f64); W(); }\nfn f(): i64 { var e: E = V(1); return e.tag; }"
ref P5 "again, another name for one that carries nothing" "$(e 2:6 "$AG")" "$U\nenum E: union { V(i64); X(); }"
ref P6 "a struct of its name above" "$(e 2:6 "'E' is already declared as a struct or a union")" "struct E { a: i64; }\n$U"
AB="struct field type 'E' is declared after its use; declare it before 'H'"
ref P7 "a field of it above it" "$(e 1:23 "$AB")" "struct H { c: i64; e: E; }\n$U"
ref P8 "... a union's" "$(e 1:22 "$AB")" "union H { c: i64; e: E; }\n$U"
ref P9 "... a Vec's" "$(e 1:19 "$AB")" "struct H { v: Vec<E>; }\n$U"
refused P10 "an array of it above it: taken (6.8.4, D8), the next error alone" "$(e 3:15 "expected ')', got number 2")" "var g: E[2];\n$U\nsyscall(60, 1 2);\n"
ref P11 "declared again, the second's own variant and the first's used" "$(e 2:6 "$AG")" "$U\nenum E: union { V(f64); X(); }\n$FE\nfn g(): i64 { var e: E = V(1); e = X(); return f(&e); }"
ref P12 "a struct of its name above, a variant used" "$(e 2:6 "'E' is already declared as a struct or a union")" "struct E { a: i64; }\n$U\n$FE\nfn g(): i64 { var e: E = V(1); return f(&e); }"

echo "L. a literal"
LT="'E' is an enum: build its value with a variant, \`V(..)\`, not with a literal"
ref L1 "a local" "$(e 2:26 "$LT")" "$U\nfn f(): i64 { var e: E = E { 0, 5 }; return e.tag; }"
ref L2 "named" "$(e 2:23 "$LT")" "$U\nfn f(): i64 { var e = E { tag: 0 }; return e.tag; }"
ref L3 "a global" "$(e 2:9 "$LT")" "$U\nvar g = E { 0, 5 };\nfn f(): i64 { return g.tag; }"
ref L4 "a late global" "$(e 4:12 "$LT")" "$U\nvar k = 0;\nk = 1;\nvar g: E = E { 0, 5 };"
ref L5 "an argument" "$(e 3:24 "$LT")" "$U\nfn t(e: E): i64 { return e.tag; }\nfn f(): i64 { return t(E { 0, 5 }); }"
ref L6 "a return" "$(e 2:20 "$LT")" "$U\nfn f(): E { return E { 0, 5 }; }"
ref L7 "nested" "$(e 3:30 "$LT")" "$U\n$H\nfn f(): i64 { var h = H { 1, E { 0, 5 }, 2 }; return h.d; }"
LV="field 'e' is set from a whole value of the enum 'E', \`V(..)\`"
ref L8 "a holder's leaves" "$(e 3:30 "$LV")" "$U\n$H\nfn f(): i64 { var h = H { 1, 0, 5, 2 }; return h.d; }"
ref L9 "... a global" "$(e 3:16 "$LV")" "$U\n$H\nvar h = H { 1, 0, 2 };"
ref L10 "... the first field, two deep" "$(e 4:27 "$LV")" "$U\nstruct F { e: E; d: i64; }\nstruct K { h: F; z: i64; }\nfn f(): i64 { var h = K { 0, 2, 3 }; return h.z; }"
ref L11 "... a tag" "$(e 3:30 "$LV")" "$U\n$H\nfn f(): i64 { var h = H { 1, W, 2 }; return 0; }"

echo "S. a store to .tag"
TG="\`tag\` is read only: assign 'E' a whole value, \`V(..)\`"
ref S1 "plain" "$(e 2:34 "$TG")" "$U\nfn f(): i64 { var e: E = V(1); e.tag = 1; return e.tag; }"
ref S2 "compound" "$(e 2:34 "$TG")" "$U\nfn f(): i64 { var e: E = V(1); e.tag += 1; return e.tag; }"
ref S3 "through a *E" "$(e 2:22 "$TG")" "$U\nfn f(p: *E): i64 { p.tag = 1; return p.tag; }"
ref S4 "a chain, each store" "$(e 3:40 "$TG")\n$(e 3:53 "$TG")\n$(e 3:66 "$TG")" "$U\nstruct H { c: i64; e: E; p: *E; }\nfn f(): i64 { var h: H; h.e = W(); h.e.tag = 1; h.p.tag = 2; h.e.tag -= 3; return 0; }"
ref S5 "a for step" "$(e 2:57 "$TG")" "$U\nfn f(): i64 { var e: E = V(1); for (var i = 0; i < 2; e.tag = 1) { i = i + 1; } return e.tag; }"
ref S6 "a closure" "$(e 3:48 "$TG")" "include \"lib/alloc.cyr\"\n$U\nfn f(): i64 { var e: E = V(1); var g = |x| { e.tag = x; return 0; }; return callptr(g, 1); }"
ref S7 "a method's self" "$(e 2:35 "$TG")" "$U\nimpl E { fn bad(self): i64 { self.tag = 1; return 0; } }"
ref S8 "a multi-value assignment" "$(e 3:45 "$TG")" "$U\nfn two(): (i64, i64) { return (1, 2); }\nfn f(): i64 { var e: E = V(1); var b = 0; e.tag, b = two(); return b; }"

echo "T. a tag given for a value"
TW="'W' alone is a tag, not a value of 'E' - write \`W()\`"
TV="'V' alone is a tag, not a value of 'E' - write \`V(..)\`"
ref T1 "a declaration" "$(e 2:26 "$TW")" "$U\nfn f(): i64 { var e: E = W; return e.tag; }"
ref T2 "... a payload variant in parentheses" "$(e 2:27 "$TV")" "$U\nfn f(): i64 { var e: E = (V); return e.tag; }"
ref T3 "... through the enum" "$(e 2:26 "$TW")" "$U\nfn f(): i64 { var e: E = E.W; return e.tag; }"
ref T4 "an assignment" "$(e 2:35 "$TV")" "$U\nfn f(): i64 { var e: E = W(); e = V; return e.tag; }"
ref T5 "an argument" "$(e 3:27 "$TW")" "$U\nfn t(a: i64, e: E): i64 { return e.tag; }\nfn f(): i64 { return t(1, W); }"
ref T6 "a return, 16 bytes" "$(e 2:20 "$TW")" "$U\nfn f(): E { return W; }"
ref T7 "... 32 bytes" "$(e 3:20 "$TW")" "struct B { a: i64; b: i64; c: i64; }\nenum E: union { V(B); W(); }\nfn f(): E { return W; }"
ref T8 "... 8 bytes" "$(e 3:20 "$TW")" "struct Z { }\nenum E: union { V(Z); W(); }\nfn f(): E { return W; }"
ref T9 "a field" "$(e 3:31 "$TW")" "$U\n$H\nfn f(): i64 { var h: H; h.e = W; return 0; }"
ref T10 "through a *E" "$(e 2:25 "$TW")" "$U\nfn f(p: *E): i64 { *p = W; return 0; }"
ref T11 "a for step" "$(e 2:58 "$TW")" "$U\nfn f(): i64 { var e: E = W(); for (var i = 0; i < 1; e = W) { i = 1; } return 0; }"
ref T12 "a global's declaration: bare, through the enum, in parentheses" "$(e 2:12 "$TW")\n$(e 3:12 "$TW")\n$(e 4:13 "$TV")" "$U\nvar g: E = W;\nvar h: E = E.W;\nvar i: E = (V);\nfn f(): i64 { return g.tag; }"
ref T13 "... of 8 bytes, after a private, after the first statement" "$(e 4:12 "$TW")\n$(e 7:12 "$TW")" "private\nstruct Z { }\nenum E: union { V(Z); W(); }\nvar g: E = W;\nvar k = 0;\nk = 1;\nvar h: E = W;"
ref T14 "a global assigned: in a fn, at top level, in a block" "$(e 3:19 "$TW")\n$(e 4:5 "$TW")\n$(e 5:15 "$TV")" "$U\nvar g: E = V(5);\nfn f(): i64 { g = W; return 0; }\ng = E.W;\nif (1) { g = (V); }"
ref T15 "... in a for step" "$(e 3:28 "$TW")" "$U\nvar g: E = V(5);\nfor (var i = 0; i < 1; g = W) { i = 1; }"
ref T16 "... one that holds an address" "$(e 3:19 "$TW")\n$(e 4:5 "$TV")" "$U\nvar g: E = 0;\nfn f(): i64 { g = W; return g.tag; }\ng = V;"
IF="in an if statement: an if expression gives no struct over 8 bytes"
iw() { printf '%s\\n%s' "$(e "$1" "$TW $IF")" "$(e "$2" "$TV $IF")"; }   # an if expression's two branches, W and V
ref T17 "each branch of an if expression: a local, a global" "$(iw 2:36 2:47)\n$(iw 3:21 3:32)" "$U\nfn f(c): i64 { var e: E = if (c) { W } else { V }; return e.tag; }\nvar g: E = if (1) { W } else { V };"
ref T18 "... assigned to each, a for step" "$(iw 3:45 3:56)\n$(iw 3:76 3:87)\n$(iw 4:38 4:49)" "$U\nvar g: E = W();\nfn f(c): i64 { var e: E = W(); e = if (c) { W } else { E.V }; g = if (c) { W } else { V }; return e.tag; }\nfor (var i = 0; i < 1; g = (if (i) { W } else { V })) { i = 1; }"
ref T19 "... returned, in a field, through a *E, an argument" "$(iw 4:30 4:41)\n$(iw 5:48 5:59)\n$(iw 5:78 5:89)\n$(iw 5:115 5:126)" "$U\n$H\nfn t(a, e: E): i64 { return e.tag; }\nfn r(c): E { return if (c) { W } else { V }; }\nfn f(c, p: *E): i64 { var h: H; h.e = if (c) { W } else { V }; *p = if (c) { W } else { V }; return t(1, if (c) { W } else { V }); }"
Z8="struct Z { }\nenum E: union { V(Z); W(); }"
ref T20 "... of 8 bytes, beside a whole value, nested: no second error of its type" "$(e 3:42 "$TW")\n$(e 3:75 "$TV")\n$(e 3:87 "$TW")\n$(e 3:131 "$TW")" "$Z8\nfn f(c, w: E): i64 { var e: E = if (c) { W } elif (c > 1) { if (c > 2) { (V) } else { E.W } } else { w }; e = if (c) { w } else { W }; return e.tag; }"
ref T21 "an operator's right operand" "$(e 4:48 "$TW")\n$(e 4:53 "$TV")\n$(e 4:74 "$TW")\n$(iw 4:94 4:105)" "$U\nfn E_add(a: E, b: E): E { return a; }\nfn E_mul(a: E, b: E): i64 { return a.tag; }\nfn f(c): i64 { var e: E = V(3); var d: E = e + W + (V) + W(); return e * E.W + e * (if (c) { W } else { V }); }"
ref T22 "... of 8 bytes, a branch beside a whole value; an argument's, a method's, a named one's" "$(e 6:54 "$TW")\n$(e 6:75 "$TW")\n$(e 6:117 "$TW")\n$(e 6:149 "$TW")" "$Z8\nfn E_add(a: E, b: E): i64 { return a.tag; }\nfn t(a, e: E): i64 { return e.tag; }\nimpl E { fn m(self, o: E): i64 { return o.tag; } }\nfn f(c, w: E): i64 { return w + (if (c) { w } else { W }) + t(1, if (c) { W } else { w }) + w.m(if (c) { w } else { W }) + t(e: if (c) { w } else { W }, a: 1); }"

echo "Q. ? and an arm that calls"
QM="\`?\` propagates a Result or an Option, not the enum 'E' - \`match\` it"
ref Q1 "? on a call" "$(e 3:26 "$QM")" "$U\nfn g(): E { return V(2); }\nfn f(): i64 { var x = g()?; return x; }"
ref Q2 "... a statement" "$(e 3:18 "$QM")" "$U\nfn g(): E { return V(2); }\nfn f(): i64 { g()?; return 0; }"
ref Q3 "... a variable, a field" "$(e 3:59 "$QM")\n$(e 3:77 "$QM")" "$U\n$H\nfn f(): i64 { var e: E = W(); var h: H; h.e = e; var x = e? + 1; var y = h.e?; return x; }"
ref Q4 "an arm of a match on the tag" "$(e 2:46 "a match arm names a variant, and \`V(x)\` calls its constructor - write \`V =>\`; a match over a value of 'E', not its tag, binds the payload")\n$(e 2:68 "a match arm names a variant, and \`W()\` calls its constructor - write \`W =>\`")" "$U\nfn f(): i64 { var e: E = V(1); match e.tag { V(x) => { return x; } W() => { return 3; } } return 0; }"

echo "M. a match over a value"
ON="a match arm names the payload of 'V' with one name - write \`V(x) =>\`, or \`V =>\` for the tag alone"
ref M1 "no name" "$(e 2:30 "$ON")" "$U\nfn f(e: *E): i64 { match e { V() => { return 1; } W() => { return 2; } } return 0; }"
ref M2 "two names, silent in the body" "$(e 2:30 "$ON")" "$U\nfn f(e: *E): i64 { match e { V(a, b) => { return a + b; } W() => { return 2; } } return 0; }"
ref M3 "a literal" "$(e 2:30 "$ON")" "$U\nfn f(e: *E): i64 { match e { V(5) => { return 1; } W() => { return 2; } } return 0; }"
ref M4 "a name where nothing is carried" "$(e 2:49 "variant 'W' carries nothing - write \`W() =>\`")" "$U\nfn f(e: *E): i64 { match e { V => { return 1; } W(x) => { return x; } } return 0; }"
NV="is not a variant of 'E', the enum this match is over"
ref M5 "another enum's variant, an unknown one" "$(e 4:30 "'A' $NV")\n$(e 4:52 "'P' $NV")\n$(e 4:71 "'Nope' $NV")" "$U\nenum F: union { A(i64); B(); }\nenum G { P; Q; }\nfn f(e: *E): i64 { match e { A(x) => { return x; } P => { return 2; } Nope => { return 1; } } return 0; }"
ref M6 "... through its enum" "$(e 3:30 "'V' $NV")" "$U\nenum F { V; B; }\nfn f(e: *E): i64 { match e { F.V => { return 1; } _ => { } } return 0; }"
NA="an arm of a match over the enum 'E' is one of its variants, or \`_\` - match the value's \`tag\` to compare integers"
ref M7 "an integer, an expression" "$(e 2:30 "$NA")\n$(e 2:49 "$NA")" "$U\nfn f(e: *E): i64 { match e { 1 => { return 1; } V + 1 => { return 2; } _ => { } } return 0; }"
ref M8 "... with an error of its own" "$(e 2:30 "undefined variable 'zz' (missing include or enum?)")" "$U\nfn f(e: *E): i64 { match e { zz + 1 => { return 4; } _ => { } } return 0; }"
HV="a match arm names a variant, and \`V(x)\` calls its constructor - write \`V =>\`; a match over a value of 'E', not its tag, binds the payload"
ref M9 "an untyped word" "$(e 2:26 "$HV")" "$U\nfn f(e): i64 { match e { V(x) => { return x; } _ => { } } return 0; }"
ref M21 "a generic call's integer, in a plain fn (6.8.6, D3)" "$(e 3:30 "$HV")" "$U\nfn idv<T>(x: T): T { return x; }\nfn f(): i64 { match idv(5) { V(x) => { return x; } _ => { } } return 0; }"
ref M22 "a T in a generic's base, called at an i64 (6.8.6, D3)" "$(e 2:32 "$HV")" "$U\nfn g<T>(x: T): i64 { match x { V(x) => { return x; } _ => { } } return 0; }\nfn f(): i64 { var e: E = V(9); return g(e) + g(5); }"
ref M23 "... an untyped name bound to one" "$(e 2:43 "$HV")" "$U\nfn g<T>(x: T): i64 { var y = x; match y { V(x) => { return x; } _ => { } } return 0; }\nfn f(): i64 { var e: E = V(9); return g(e) + g(5); }"
ref M24 "\`sizeof\` and \`mulh64\`, no fns: refused with no word through 6.8.5" "$(e 2:35 "$HV")\n$(e 2:93 "$HV")" "$U\nfn f(): i64 { match sizeof(i64) { V(x) => { return x; } _ => { } } match mulh64(1, 2) + 1 { V(x) => { return x; } _ => { } } return 0; }"
ref M10 "another struct's value" "$(e 4:21 "a struct value cannot be used as an integer - 'mk' returns the struct 'A'")" "$U\nstruct A { a: i64; b: i64; }\nfn mk(): A { var a = A { 1, 2 }; return a; }\nfn f(): i64 { match mk() { V(x) => { return x; } _ => { } } return 0; }"
ref M11 "the subject's own error" "$(e 2:21 "undefined variable 'zz' (missing include or enum?)")\n$(e 3:33 "unknown field 'nope' on struct 'E'")" "$U\nfn f(): i64 { match zz { V(x) => { return x; } _ => { } } return 0; }\nfn g(e: *E): i64 { match e.nope { V(x) => { return x; } _ => { } } return 0; }"
printf '%b' "$U\nfn f(e: *E): i64 { match nofn(e) { V(x) => { return x; } _ => { } } return 0; }\nsyscall(60, f(0));\n" > "$T/M12.cyr"
for leg in $LEGS; do   # each target words its refusal of the undefined fn: no line of it is at a token
    build "$leg" "$T/M12"
    if [ "$rc" -ne 0 ] && [ ! -s "$T/M12.$leg" ] && echo "$got" | grep -q "undefined function 'nofn'" && ! echo "$got" | grep -q '<source>'; then ok "M12 ($leg): a fn nothing defines, alone"
    else bad "M12 ($leg): a fn nothing defines: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; fi
done
TL="returns a struct by value, and a struct result needs storage in a fn's frame — call it inside a fn"
ref M13 "a call's result at top level, 16 and 8 bytes" "$(e 6:7 "'mk' $TL")\n$(e 7:7 "'mz' $TL")" "$U\nstruct Z { }\nenum F: union { A(Z); B(); }\nfn mk(): E { return W(); }\nfn mz(): F { return B(); }\nmatch mk() { V(x) => { syscall(60, x); } W => { } }\nmatch mz() { A(x) => { } B => { } }"
ref M14 "the name after its arm" "$(e 2:56 "undefined variable 'x' (missing include or enum?)")" "$U\nfn f(e: *E): i64 { match e { V(x) => { } _ => { return x; } } return 0; }"
ref M15 "a wrong use of a binding" "$(e 3:51 "unknown field 'zz' on struct 'A'")\n$(e 3:69 "cannot assign a value that is not a bool to bool 'b'")" "struct A { a: i64; b: i64; }\nenum E: union { V(A); W(bool); }\nfn f(e: *E): i64 { match e { V(x) => { return x.zz; } W(b) => { b = 5; } } return 0; }"
ref M16 "an intrinsic's name" "$(e 2:32 "reserved intrinsic name 'mulh64' (cannot be used as an identifier: the compiler lowers every call to it; rename the fn/variable/param)")" "$U\nfn f(e: *E): i64 { match e { V(mulh64) => { return 1; } _ => { } } return 0; }"
ref M17 "no =>" "$(e 2:35 "expected '=', got '{'")" "$U\nfn f(e: *E): i64 { match e { V(x) { return x; } } return 0; }"
ref M18 "no {" "$(e 2:28 "expected '{', got identifier 'V'")" "$U\nfn f(e: *E): i64 { match e V(x) => { return x; } return 0; }"
ref M19 "a variant whose payload was refused" "$(e 1:19 "$UK")" "enum E: union { V(Nope); W(i64); }\nfn f(e: *E): i64 { match e { V(x) => { return x.a; } W(y) => { return y; } } return 0; }"
ref M20 "a struct call into a binding, named by the binding's type" "$(e 4:52 "cannot assign 'x: i64' from 'mk', which returns the struct 'A' - declare 'x: A' or bind a field")" "$U\nstruct A { a: i64; b: i64; }\nfn mk(): A { var a = A { 1, 2 }; return a; }\nfn f(e: *E, x: f64): i64 { match e { V(x) => { x = mk(); } W() => { } } return 0; }"

echo "V. coverage (D18)"
# warns / strict <row> <what> <every error and warning line> <source>: built with those lines; refused with them under --strict.
warns() {
    printf '%b' "$4" > "$T/$1.cyr"
    printf '%b' "$3" > "$T/$1.want"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 ($leg): $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"
        elif [ "$got" != "$(cat "$T/$1.want")" ]; then bad "$1 ($leg): $2: $(echo "$got" | head -3 | tr '\n' '|')"
        else ok "$1 ($leg): $2"; fi
    done
}
strict() {
    printf '%b' "$4" > "$T/$1.cyr"
    printf '%b' "$3" > "$T/$1.want"
    for leg in x86_64 aarch64 cx; do
        c="$T/cc_$leg"
        [ "$leg" = x86_64 ] && c=$CC
        rc=0
        timeout 60 "$c" --strict < "$T/$1.cyr" > "$T/$1.$leg" 2> "$T/$1.err" || rc=$?
        got=$(grep -aE '^(error|warning)' "$T/$1.err" || true)
        w=1
        grep -q '^error' "$T/$1.want" || w=0
        if [ "$rc" -ne "$w" ]; then bad "$1 ($leg): $2: rc $rc, want $w"
        elif [ "$w" -eq 1 ] && [ -s "$T/$1.$leg" ]; then bad "$1 ($leg): $2: refused, with a binary"
        elif [ "$got" != "$(cat "$T/$1.want")" ]; then bad "$1 ($leg): $2: $(echo "$got" | head -3 | tr '\n' '|')"
        else ok "$1 ($leg): $2"; fi
    done
}
U3='enum E: union { V(i64); W(); X(u8); }'
NX="non-exhaustive match over enum 'E' — covers"
OO="of 3 variants; add \`_ =>\` to opt out"
MF='fn f(e: *E): i64 { match e { V(x) => { return x; } } return 0; }'
MT='fn g(e: *E): i64 { match e.tag { V => { return 1; } W => { } } return 0; }'
warns V1 "one variant of three, over the value and over its tag" "warning:<source>:2: $NX 1 $OO\nwarning:<source>:3: $NX 2 $OO" "$U3\n$MF\n$MT\n"
warns V2 "no arm at all" "warning:<source>:2: $NX 0 $OO" "$U3\nfn f(e: *E): i64 { match e { } return 0; }\n"
SS="of 3 variants: under --strict a match over an inline enum covers each, or has a \`_ =>\`"
strict V3 "under --strict" "error:<source>:2: $NX 1 $SS\nerror:<source>:3: $NX 2 $SS" "$U3\n$MF\n$MT\n"
strict V4 "... every variant, and a _" "" "$U3\nfn f(e: *E): i64 { match e { V(x) => { return x; } W() => { } X => { } } match e { X(x) => { return x; } _ => { } } return 0; }\n"
strict V5 "... a plain enum's, a warning still" "warning:<source>:3: non-exhaustive match over enum 'P' — covers 1 of 2 variants; add \`_ =>\` to opt out" "$U3\nenum P { A; B; }\nfn f(n): i64 { match n { A => { return 1; } } return 0; }\n"
warns V6 "a second arm for one, however written" "warning:<source>:2:61: duplicate match arm 'V'\nwarning:<source>:2:70: duplicate match arm 'V'" "$U\nfn f(e: *E): i64 { match e { V(x) => { return x; } W => { } V => { } E.V(y) => { } } return 0; }\n"

echo "N. lint, the types in another file"
lint() {   # <row> <what> <source>: --syntax-only says nothing
    printf '%b' "$3" > "$T/$1.cyr"
    rc=0
    timeout 60 "$CC" --syntax-only < "$T/$1.cyr" > /dev/null 2> "$T/$1.err" || rc=$?
    got=$(grep -aE '^(error|warning)' "$T/$1.err" | grep -v "^warning: undefined function" || true)   # as for any other file's fn
    if [ "$rc" -eq 0 ] && [ -z "$got" ]; then ok "$1: $2"; else bad "$1: $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; fi
}
lint N1 "the subject's type" "$U\nfn f(h: *Other): i64 { match h.e { V(x) => { return x; } W() => { return 1; } } return 0; }\n"
lint N2 "the enum" "fn f(e: *E): i64 { match e { V(x) => { return x.v; } W() => { return 1; } } return 0; }\n"

echo "G. at top level"
B3='struct B { a: i64; b: i64; c: i64; }\n'
ref G1 "another call's result, both zones, assigned" "$(e 3:12 "'mk' $TL")\n$(e 6:12 "'mk' $TL")\n$(e 7:5 "'mk' $TL")" "$U\nfn mk(): E { return V(1); }\nvar a: E = mk();\nvar k = 0;\nk = 1;\nvar d: E = mk();\nd = mk();"
WA="which returns the struct 'E' - declare"
ref G2 "another type's annotation" "$(e 2:14 "cannot initialise 'a: i64' from 'V', $WA 'a: E' or bind a field")\n$(e 3:13 "cannot initialise 'p: *E' from 'V', $WA 'p: E' and take \`&p\`")\n$(e 6:14 "cannot initialise 'c: i64' from 'V', $WA 'c: E' or bind a field")" "$U\nvar a: i64 = V(1);\nvar p: *E = V(1);\nvar k = 0;\nk = 1;\nvar c: i64 = V(1);"
ref G3 "an argument, over 16 bytes and of 16" "$(e 4:13 "'L' $TL")\n$(e 5:13 "a struct value cannot be passed to an integer parameter - 'V' returns the struct 'E', passed to 'syscall'")" "${B3}enum F: union { L(B); M(); }\nvar b0 = B { 1, 2, 3 }; $U\nsyscall(60, L(b0));\nsyscall(60, V(1));"
ref G4 "a larger expression" "$(e 2:9 "'V' $TL")\n$(e 3:9 "a struct value cannot be used as an integer - 'V' returns the struct 'E'")" "$U\nvar d = V(1).tag;\nvar e = V(1) % 2;"
refused G5 "its own arguments" "error:<source>:2: 'V' expects 1 argument, got 0\nerror:<source>:3: 'V' expects 1 argument, got 2" "$U\nvar a: E = V();\nvar b = V(1, 2);\n"
refused G6 "a ; left out" "$(e 3:1 "expected ';', got var")" "$U\nvar a: E = V(1)\nvar b = 3;\n"

echo "K. what stays"
X='\nsyscall(60, f());\n'
runs K1 "the same enum twice" "$U\n$U\nfn f(): i64 { var e: E = V(9); return load64(&e + 8); }$X"
runs K2 "a tag compared, matched, kept in an integer" "$U\nfn f(): i64 { var e: E = W(); var n = W; var k: i64 = V; k = W; match e.tag { V => { return 1; } W => { if (e.tag == E.W) { return n + k + 7; } } } return 0; }$X"
runs K3 "a *E field above the enum" "struct H { c: i64; p: *E; }\n$U\nfn f(): i64 { var e: E = W(); var h: H; h.p = &e; return h.p.tag + 8; }$X"
runs K4 "a local that hides a variant, a value and an address" "$U\nfn g(W: E): i64 { var e: E = W; e = W; return e.tag + 8; }\nfn h(W): i64 { var e: E = W; return e.tag + 8; }\nfn f(): i64 { var x: E = W(); return g(x) + h(&x) - 9; }$X"
runs K5 "a plain enum's field above its enum" "struct H { c: i64; e: P; }\nenum P { A; B = 9; }\nfn f(): i64 { var h: H; h.e = B; return h.e; }$X"
runs K6 "explicit, negative and constant tags" "const C = 4;\nenum P { Z = 5; }\nenum E: union { V(i64) = -3; U(i8) = C + 1; W() = Z * 2 - 1; }\nfn f(): i64 { var e: E = V(1); if (e.tag != 0 - 3) { return 1; } var u: E = U(1); if (u.tag != 5) { return 2; } e = W(); return e.tag; }$X"
runs K7 "commas, a trailing one" "enum E: union { V(i64), W(), }\nfn f(): i64 { var e: E = W(); return e.tag + 8; }$X"
runs K8 "in a file with a mod and a private" "private\nmod us;\n$U\nfn f(): i64 { var e: E = V(9); return load64(&e + 8); }\nsyscall(60, us_f());\n"
runs K9 "a dyn after it, and an impl for it" "${TR}$U\nstruct P { a: i64; }\nimpl Show for P { fn show(self): i64 { return self.a; } }\nimpl Show for E { fn show(self): i64 { return self.tag; } }\nfn t(o: dyn Show): i64 { return o.show(); }\nfn f(): i64 { var p = P { 8 }; var e: E = W(); var a: dyn Show = &p; var b: dyn Show = &e; return t(a) + t(b); }$X"
runs K10 "named like a vector" "enum f64v2: union { V(i64); W(); }\nfn t(e: f64v2): i64 { return e.tag; }\nfn f(): i64 { var e: f64v2 = W(); return t(e) + 8; }$X"
runs K11 "in constants and a #pure fn" "$U\nconst S = sizeof(E) - 8 + W;\n#pure\nfn g(x: i64): i64 { var e: E = V(x); return e.tag; }\nfn f(): i64 { return S + g(1); }$X"
runs K12 "a payload of 40,000 bytes" "struct K { b: u8[40000]; }\nenum E: union { V(K); W(); }\nfn f(): i64 { var e: E = W(); return e.tag + 8 + load64(&e + 40000); }$X"
runs K13 "an if-expression's result matched" "struct Z { }\nenum E: union { V(Z); W(); }\nfn f(): i64 { var a: E = W(); var z: Z; var b: E = V(z); var r = 0; match (if (r == 0) { b } else { a }) { V(x) => { r = 4; } W() => { r = 1; } } match (if (r == 0) { b } else { a }) { V(x) => { r = 1; } W() => { r = r + 5; } } return r; }$X"
runs K14 "a closure's own arm, no capture of a local of its name (lib/alloc.cyr not included)" "$U\nvar g: E[1];\nfn f(): i64 { var x = 5; var p: *E = &g; *p = V(4); var h = || { var q: *E = &g; match q { V(x) => { return x; } _ => { } } return 0; }; return callptr(h) + x; }$X"
runs K15 "an arm's x, no i64 as the fn's x" "struct A { a: i64; b: i64; }\nenum E: union { V(*A); W(); }\nfn t(x: i64): i64 { return x; }\nfn f(): i64 { var x: i64 = 4; var s = A { 2, 5 }; var r = A { 0, 0 }; var e: E = V(&s); match e { V(x) => { r = *x; } W() => { } } return t(x) + r.b; }$X"
runs K16 "over a T in a generic's base" "$U\nfn g<T>(x: T): i64 { match x { V(n) => { return n; } _ => { } } return 2; }\nfn f(): i64 { var e: E = V(9); return g<E>(e); }$X"
runs K24 "... in one nothing calls, and through another call's T" "$U\nfn idv<U>(x: U): U { return x; }\nfn g<T>(x: T): i64 { match x { V(n) => { return n; } _ => { } } return 2; }\nfn h<T>(x: T): i64 { match idv(x) { V(n) => { return n; } _ => { } } return 2; }\nfn idp<U>(p: *U): *U { return p; }\nfn k<T>(p: *T): i64 { var q = p; match *idp(q) { V(n) => { return n; } _ => { } } return 2; }\nfn f(): i64 { var e: E = V(9); return h(e); }$X"
runs K25 "... an untyped name bound to one" "$U\nfn idv<U>(x: U): U { return x; }\nfn g<T>(x: T): i64 { var y = x; match y { V(n) => { return n; } _ => { } } return 2; }\nfn h<T>(x: T): i64 { var y = idv(x); var z = y; match z { V(n) => { return n; } _ => { } } return 2; }\nfn f(): i64 { var e: E = V(4); var k: E = V(5); return g(e) + h(k); }$X"
runs K26 "... one that a closure captured" "include \"lib/alloc.cyr\"\n$U\nfn g<T>(x: T): i64 { var h = |q| { match x { V(n) => { return n + q; } _ => { } } return 2; }; return callptr(h, 1); }\nfn f(): i64 { var e: E = V(8); return g(e); }$X"
runs K17 "a global set by a constructor" "${B3}enum E: union { V(i64); L(B); }\nvar b = B { 1, 2, 4 };\nvar g: E = L(b);\nvar u = V(5);\nfn f(): i64 { return load64(&g + 24) + load64(&u + 8); }$X"
runs K18 "... after the first statement" "$U\nvar k = 3;\nk = 4;\nvar g: E = V(k);\nvar u = V(k + 1);\nfn f(): i64 { return 0; }\nsyscall(60, load64(&g + 8) + load64(&u + 8));\n"
runs K19 "... assigned" "$U\nvar g: E = W();\nvar k = 3;\nk = 9;\ng = V(k);\nsyscall(60, load64(&g + 8));\n"
runs K20 "a tag where an integer belongs: each branch, a global's, an operator's i64 and untyped parameters" "$U\nfn E_sub(a: E, b: i64): i64 { return b; }\nfn E_div(a: E, b): i64 { return b; }\nvar g: i64 = V;\ng = if (g) { V } else { W };\nfn f(): i64 { var e: E = V(9); var n: i64 = if (g) { W } else { V }; g = W; n = if (g) { V } else { W }; return e - W + e / W + n + g + 6; }\nsyscall(60, f());\n"
runs K21 "an if expression that is part of an integer, an address" "$U\nfn t(e: E): i64 { return load64(&e + 8); }\nfn g(c): i64 { var e: E = V(9); var a: i64 = &e; return t((if (c) { W } else { V }) * 0 + a); }\nfn f(): i64 { return g(1); }$X"
runs K22 "... an operator's operand" "$U\nfn E_add(a: E, b: E): i64 { return load64(&b + 8); }\nfn f(): i64 { var e: E = V(9); var a: i64 = &e; return e + W * a; }$X"
warns K23 "a tag into a *E, as any integer: a warning" "warning:<source>:4:25: assigning non-pointer to typed pointer\nwarning:<source>:5:6: assigning non-pointer to typed pointer" "$U\nvar g: E = W();\nvar p: *E = &g;\nfn f(q: *E): i64 { q = W; return 9; }\np = W;\nsyscall(60, f(p));\n"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((631 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
if [ "$SKIPS" -gt 0 ]; then echo "SKIP: $G — $SKIPS run(s) of the aarch64 leg could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: each thing an inline enum refuses is one error at its token on four compilers, and what stands beside it runs"
