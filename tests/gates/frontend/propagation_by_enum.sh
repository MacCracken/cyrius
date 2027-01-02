#!/bin/sh
# tests/gates/frontend/propagation_by_enum.sh — 6.8.8
#
# `expr?` ASKS WHAT THE CALLED FN RETURNS. A `: stack` enum's value is two registers, the tag and the payload, and `?` has to know
# that before the call is parsed: it reads the fn's own `return`s, wherever the fn stands. What it did not see it took for the address
# of a box, and read through the tag (SIGSEGV, compile rc 0). docs/development/issues/archived/2026-12-30-propagation-of-a-fn-that-
# returns-only-empty-variants-crashes.md.
#
# ROWS: each program, its exit status, on every target this box runs what it writes
#   B   the enum declared below the functions that use it: `f(..)?` SIGSEGV, `var v = f(..);` kept the tag in silence
#   C   a chain of forwarders, each above what it forwards: SIGSEGV from the eighth link on. Each below it too, and methods between them
#   T   `return half(n) == 0;`, a call with something behind it, returns one value: `var x = g(4);` of such a fn was refused, *bind both*;
#       beside `return Go(n);` it is a single value, and warned about as `return 1 - half(n);` is
#   N   a fn whose every `return` is a variant without a field gives one register, the tag: `none()?`, SIGSEGV for the filed program and
#       every spelling of it, as an expression and as a statement. The tag decides, and one that goes on goes on with 0
#   O   `?` on an `Option` returns the `None` and goes on with the value of a `Some` (the user's E8): 105 for the filed program, the `Some`
#       handed back. How the callee is declared, where it stands and how it is reached change nothing
#   O+a ... one program, with an `Option`, a `Result`, an enum of its own and an `Option` whose `Some` has the tag 0: one answer; O+t with the tag 2
#   P   refused by name: an `Either` (the agent default b5), and what cannot be known: a call through a variable, a fn that hands one on, two
#       enums from one fn, a fn declared `: Option` that gives none, one declared `: Result` that gives an Option
#   V   ... a call through a variable in a program with no Option and no Either too (6.8.9, the user's Q9): where it has a `: stack` enum the fn may
#       give a pair, whose tag was read as the address of a box (SIGSEGV, compile rc 0). Without one every value is a box, and `?` goes on
#   H   refused by name, at the `?`: a `None` that would leave a fn that gives another enum, whose caller read an `Ok` (the filed one's tag is
#       0), and another enum's failing case out of a fn that gives an `Option`, which read as a `Some` (the agent default b14)
#   K   control: a box by name, in a variable, a field, behind `*p` and `load64`; an `Either` and an `Option` of the program's own that are none
#   L   --syntax-only of one file (lint) says nothing of a fn that hands on what a sibling's fn gives, and refuses what it can see
#
# On real machines too: tests/tcyr/crossos/option_propagation.tcyr.
#
# mutant: box_out_of_a_pair_fn src/frontend/parse/pair_check.cyr _warn_mixed_walk "        elif (t == 124) { if (_tok_q_is_box(k) == 1) { _warn_mixed_at(S, k, nm, fi, tn); return 1; } }\n" => "" -> "BX (x86"
# mutant: box_beside_an_error src/frontend/parse/pair_check.cyr _tok_q_is_box "_had_error == 1 || " => "" -> "BX+e (x86"
# mutant: box_out_of_a_pair_closure src/frontend/parse/pair_check.cyr _warn_closure_walk "{ if (_tok_q_is_box(j) == 1) { plain = j; } }" => "{ }" -> "BX+c (x86"
# mutant: constructor_marked_late src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "                        _enum_ctor_class(S, rfi, ctor_arity, ek);\n" => "" -> "B (x86"
# mutant: six_rounds src/frontend/parse/pair_scan.cyr _pair_prescan "        back = 1 - back;" => "        back = back + 2;\n        if (back >= 12) { go = 0; }" -> "C (x86"
# mutant: units_in_one_direction src/frontend/parse/pair_scan.cyr _pair_prescan "        back = 1 - back;" => "        go = 0;" -> "C (x86"
# mutant: comparison_is_a_pair src/frontend/parse/pair_check.cyr _ret_mark "        if (_ret_more(S, ti) == 1) { return 0; }\n" => "" -> "T (x86"
# mutant: comparison_below_is_a_pair src/frontend/parse/pair_scan.cyr _tok_ret_flags "    if (b != 0) { if (_ret_more(S, t) == 1) { return 0; } }\n" => "" -> "T+a (x86"
# mutant: comparison_is_a_variant src/frontend/parse/pair_check.cyr _ret_is_variant "    if (_ret_more(S, t) == 1) { return 1; }" => "" -> "T+b (x86"
# mutant: comparison_makes_a_closure_a_pair src/frontend/parse/pair_check.cyr _warn_closure_walk " && _ret_more(S, j + 1) == 0" => "" -> "T+d (x86"
# mutant: parentheses_are_more src/frontend/parse/pair_check.cyr _ret_more " + 1 + a - t) == 5" => " + 1) == 5" -> "T+c (x86"
# mutant: tag_is_a_box src/frontend/parse/pair_scan.cyr _fl_regs "    if ((fl & 512) != 0) { return 2; }\n" => "" -> "N+a (x86"
# mutant: tag_has_a_payload src/frontend/parse/expr/term.cyr _q_split "    if ((how & 2) != 0) { EMOVI(S, 0); }\n    else { EMOVRA_RDX(S); }" => "    EMOVRA_RDX(S);" -> "N+v (x86"
# mutant: tag_is_not_forwarded src/frontend/parse/pair_scan.cyr _pair_body_walk "fl = fl | _tok_ret_flags(S, a, k + 1);" => "fl = fl | (_tok_ret_flags(S, a, k + 1) & (0 - 513));" -> "N+a (x86"
# mutant: tag_of_an_instance_unmarked src/frontend/parse/pair_check.cyr _ret_mark "    return SFLG(S, _cur_fn_ix, GFLG(S, _cur_fn_ix) | b);" => "    if (b == 512) { return 0; }\n    return SFLG(S, _cur_fn_ix, GFLG(S, _cur_fn_ix) | b);" -> "N+a (x86"
# mutant: bare_variant_is_a_word src/frontend/parse/pair_scan.cyr _tok_ret_flags "    if (b != 0) { return b; }\n" => "" -> "N+a (x86"
# mutant: local_is_the_variant src/frontend/parse/pair_scan.cyr _ret_tagv "    elif (_tok_name_decl(S, a, q, n) >= 0) { return 0; }\n" => "" -> "N+k (x86"
# mutant: member_without_parentheses_is_a_word src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "                    _var_ctor_set(vcnt, 4);\n" => "" -> "N+n (x86"
# mutant: qualified_variant_is_a_word src/frontend/parse/pair_scan.cyr _ret_tag "    if (e == b + 3 && TOKTYP(S, b + 1) == 41) { return _ret_tagv(S, a, b, b + 2); }\n" => "" -> "N+n (x86"
# mutant: field_is_the_variant src/frontend/parse/pair_scan.cyr _ret_tagv "        if (vi >= 0) { return 0; }\n" => "" -> "N+f (x86"
# mutant: one_branch_is_enough src/frontend/parse/pair_scan.cyr _ret_tag "            if (r == 0) { return 0; }\n" => "" -> "N+f (x86"
# mutant: parser_asks_no_local src/frontend/parse/pair_scan.cyr _ret_tagv "    if (a < 0) { if (FINDLOCAL(S, n) >= 0 || _hl_capn(S, n) == 1) { return 0; } }" => "    if (a < 0) { }" -> "N+f (x86"
# mutant: variant_by_name_names_no_enum src/frontend/parse/types/enum.cyr _enum_vi_kind "    if (_qk_opt == 1)" => "    if (_qk_opt == 2)" -> "N+o (x86"
# mutant: forwarders_read_once src/frontend/parse/pair_scan.cyr _pair_dep "    if (t == 124) { return 1; }\n" => "" -> "C+d (x86"
# mutant: tag_handed_on_is_a_word src/frontend/parse/pair_check.cyr _tok_q_flags "    if ((fl & 768) == 0) { return 0; }" => "    if ((fl & 256) == 0) { return 0; }" -> "N+b (x86"
# mutant: statement_asks_the_template src/frontend/parse/stmt.cyr _stmt_call_pair "    return _q_how(S, GTI(S) - 1);" => "    var ff = FINDFN(S, TOKVAL(S, GTI(S) - 1));\n    if (ff < 0 || (GFLG(S, ff) & 768) == 0) { return 0; }\n    return 1;" -> "N+s (x86"
# mutant: option_is_a_result src/frontend/parse/pair_check.cyr _q_how "{ return r + 4; }" => "{ return r; }" -> "O (x86"
# mutant: some_is_one src/frontend/parse/expr/term.cyr _q_split "good = _qk_some;" => "good = 1;" -> "O+t (x86"
# mutant: enum_is_not_handed_on src/frontend/parse/pair_scan.cyr _tok_fn_flags "    var fl = GFLG(S, fi) & _qk_mask;" => "    var fl = GFLG(S, fi) & 768;" -> "O+a (x86): with lib/tagged.cyr's Option"
# mutant: first_return_decides src/frontend/parse/pair_scan.cyr _pair_body_walk "(fl & 256) != 0 && _qk_on == 0" => "(fl & 256) != 0" -> "P+e (x86"
# mutant: question_mark_names_no_enum src/frontend/parse/pair_check.cyr _tok_q_flags "    return (fl & _qk_mask & (0 - 513)) | 256;" => "    return 256;" -> "P+e2 (x86"
# mutant: instance_names_no_enum src/frontend/parse/expr/term.cyr _q_split "    if ((how & 4) != 0) { ek = 0x2000100; }\n" => "" -> "O+a (x86): with lib/tagged.cyr's Option"
# mutant: either_goes_on src/frontend/parse/pair_check.cyr _q_how "    if (k == 0x4000000) { return _q_no(1, fi); }\n" => "    if (k == 0x4000000) { return r; }\n" -> "P (x86"
# mutant: variable_is_a_box src/frontend/parse/pair_check.cyr _q_how "    if (r == 0 && (fl & 0x10000000) != 0) { return _q_no(5, fi); }" => "" -> "P+b (x86"
# mutant: declared_result_is_a_box src/frontend/parse/pair_check.cyr _q_how "    if (r == 0 && (fl & 0x10000000) != 0)" => "    if (r == 0 && d == 0 && (fl & 0x10000000) != 0)" -> "P+c2 (x86"
# mutant: tag_or_payload src/frontend/parse/pair_check.cyr _q_how "    if (r == 2 && (fl & 0x10000000) != 0) { return _q_no(5, fi); }" => "" -> "P+d (x86"
# mutant: declared_option_is_a_box src/frontend/parse/pair_check.cyr _q_how "        return _q_no(3, fi);" => "        return 0;" -> "P+f (x86"
# mutant: declaration_unasked src/frontend/parse/pair_check.cyr _q_how " && d != 0 - 17) { return r; }" => ") { return r; }" -> "P+g (x86"
# mutant: name_is_enough src/frontend/parse/types/enum.cyr _enum_field_mem "        if (t == 14) { return 0; }" => "        if (t == 14) { return 1; }" -> "K (x86"
# mutant: asked_with_no_option src/frontend/parse/pair_check.cyr _q_how "        return r;\n    }\n    var d = 0;" => "    }\n    var d = 0;" -> "V+k (x86"
# mutant: variable_is_a_box_with_no_option src/frontend/parse/pair_check.cyr _q_how "        if (r == 0 && _enum_stk == 1 && (fl & 0x10000000) != 0) { return _q_no(7, fi); }\n" => "" -> "V (x86"
# mutant: variable_is_refused_where_all_are_boxes src/frontend/parse/pair_check.cyr _q_how "r == 0 && _enum_stk == 1 && (fl" => "r == 0 && (fl" -> "V+k2 (x86"
# mutant: variable_gives_an_option_everywhere src/frontend/parse/pair_check.cyr _q_ok "        if (why == 7) {" => "        if (why == 8) {" -> "V (x86"
# mutant: dyn_names_no_enum src/frontend/parse/types/dyn_call.cyr _dyn_proto " | 256 | _enum_ann_kind(S, fi)" => " | 256" -> "O+a (x86): with lib/tagged.cyr's Result"
# mutant: slot_gives_what_it_likes src/frontend/parse/types/dyn_call.cyr _dyn_enum_odd "                if (q != 0 && q != ek) { return m; }\n" => "" -> "P+h (x86"
# mutant: name_is_an_option src/frontend/parse/pair_check.cyr _q_how "    if (d == 0 - 17 && _qk_opt == 0) { d = 0 - 18; }" => "" -> "K+e (x86"
# mutant: sibling_is_no_option src/frontend/parse/pair_check.cyr _q_no "    if (_syntax_only == 1) { if (why == 3 || why == 4) { return 0; } }\n" => "" -> "L"
# mutant: disagreeing_methods_name_one src/frontend/parse/pair_check.cyr _tok_call_flags "    if (ek == 1) { return fl & 768; }\n" => "" -> "K+c (x86"
# mutant: handed_out_unasked src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "    _qh_end(S);       # 6.8.8: its `?`s against what it gives\n" => "" -> "H (x86"
# mutant: closure_hands_out_what_it_likes src/frontend/parse/expr/factor.cyr _pf_closure "    _qh_end(S);\n" => "" -> "H+b (x86"
# mutant: expression_body_gives_nothing src/frontend/parse/expr/factor.cyr _pf_closure "        _qh_expr(S);\n" => "" -> "H+b (x86"
# mutant: none_leaves_alone src/frontend/parse/pair_check.cyr _qh_end "if ((g & 0xC000000) != 0) {" => "if (g == 0x4000000) {" -> "H (x86"
# mutant: err_leaves_alone src/frontend/parse/pair_check.cyr _qh_end "elif ((g & 0x2000000) != 0) {" => "elif (g == 0x6000000) {" -> "H+a (x86"
# mutant: declared_type_says_nothing src/frontend/parse/pair_check.cyr _qh_end "        if (GFRS(S, _cur_fn_ix) == 0 - 16) { g = 0x8000000; }\n" => "" -> "H+c (x86"
# mutant: declared_type_decides src/frontend/parse/pair_check.cyr _qh_end "    if (g == 0) {\n        by = 1;" => "    if (g == 0 || GFRS(S, _cur_fn_ix) == 0 - 16) {\n        by = 1;" -> "H+k (x86"
# mutant: question_marks_disagree src/frontend/parse/pair_check.cyr _qh_end "            if (g == 0) { g = k; by = 2; }\n" => "" -> "H+c (x86"
# mutant: closure_reads_its_fns_returns src/frontend/parse/pair_check.cyr _qh_end "        if ((w >> 32) != _cur_fn_ix) { break; }\n" => "" -> "H+k (x86"
# mutant: two_of_its_own_kind_disagree src/frontend/parse/pair_check.cyr _qh_end "elif ((g & 0x2000000) != 0) {" => "elif (g != k) {" -> "H+k (x86"
# mutant: some_of_tag_0_is_an_option src/frontend/parse/types/enum.cyr _enum_q_kind " && _enum_some0(S, j) == 0" => "" -> "H+l Some(v); None(); (x86"
# mutant: tag_that_is_written_unread src/frontend/parse/types/enum.cyr _enum_some0 "            if (TOKTYP(S, j + 1) == 1) { v = TOKVAL(S, j + 1); }\n" => "" -> "H+l None() = 1, Some(v) = 0 (x86"
# mutant: closure_takes_the_notes_before_it src/frontend/parse/pair_check.cyr _qh_end "    vec_truncate(_qh_v, b);\n" => "" -> "H+b (x86"
# mutant: last_return_speaks_alone src/frontend/parse/pair_check.cyr _qh_end "        if (vec_get(_qh_v, b) < 0) { g = g | (w & 0xE000000); }" => "        if (vec_get(_qh_v, b) < 0 && g == 0) { g = w & 0xE000000; }" -> "H (x86"
# mutant: a_return_is_not_noted src/frontend/parse/pair_check.cyr _ret_mark "    _qh_note(S, 0 - 1, b);\n" => "" -> "H (x86"
set -u
G=propagation_by_enum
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
mkdir -p "$T/cc"
skips=0

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; skips=$((skips + 1)); }
done

# row <id> <exit status> <what>, the program on stdin: it compiles with no error and no warning, and gives that status
row() {
    cat > "$T/p.cyr"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ] || grep -aqE '^(error|warning):' "$T/err"; then
            bad "$1 ($leg): $3: rc $rc: $(grep -aE '^(error|warning):' "$T/err" | head -1 | cut -c1-200)"
            continue
        fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $3: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$2" ]; then ok "$1 ($leg): $3: $2"; else bad "$1 ($leg): $3: exit $x, want $2"; fi
        rm -f "$T/p.$leg.exe"
    done
}

# refused <id> <what> <the error line wanted, `line:column: words`>, the program on stdin: that error alone, nothing written
refused() {
    cat > "$T/p.cyr"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        got=$(grep -aE '^(error|warning):' "$T/err" | sed 's/^error:<source>://' || true)
        if [ "$rc" != 0 ] && [ ! -s "$T/p.$leg" ] && [ "$got" = "$3" ]; then ok "$1 ($leg): $2: refused"
        else bad "$1 ($leg): $2: rc $rc, $(printf '%s' "$got" | head -2 | cut -c1-230 | tr '\n' '|') want $3"; fi
    done
}
# warned <id> <exit status> <what> <the warning line wanted, `line:column: words`>, the program on stdin: that line alone, and it runs
warned() {
    cat > "$T/p.cyr"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        got=$(grep -aE '^(error|warning):' "$T/err" | sed 's/^warning:<source>://' || true)
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ] || [ "$got" != "$4" ]; then
            bad "$1 ($leg): $3: rc $rc, $(printf '%s' "$got" | head -2 | cut -c1-230 | tr '\n' '|') want $4"
            continue
        fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $3: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$2" ]; then ok "$1 ($leg): $3: $2"; else bad "$1 ($leg): $3: exit $x, want $2"; fi
        rm -f "$T/p.$leg.exe"
    done
}
MIX='returns a `: stack` pair on another path but a SINGLE value here — the tag is dropped, so the caller reads this value as its TAG. Return a variant of the same enum on this path: `Err(x)` for a Result, `None()` for an Option.'
BOTH='a `: stack` enum returns two values — bind both: `var tag, val = f();`'

# ── B ── the enum below its use
row B 205 "v = half(n)?; with the enum below" <<'P'
fn t(n): i64 { var v = half(n)?; return Go(v + 200); }
fn half(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }
fn m(): i64 { var a, b = t(10); var c, d = t(7); return a * 100 + b + (c - 1) * 100 + d - 9; }
enum E: stack { Go(v); No(e); }
syscall(60, m());
P
refused B+a "var v = half(4);, the enum below" "2:21: $BOTH" <<'P'
fn half(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }
fn m(): i64 { var v = half(4); return v; }
enum E: stack { Go(v); No(e); }
syscall(60, m());
P

# ── C ── a long chain of forwarders
chain() {   # <where the caller stands> <1: each forwarder above what it forwards, 0: below> <1: every fourth one a method>: 205
    awk -v below="$1" -v up="$2" -v me="$3" 'BEGIN {
        print "enum E: stack { Go(v); No(e); }\nstruct S { a: i64; }\nvar s: S = S { 1 };"
        t = "fn t(n): i64 { var v = f0(n)?; return Go(v + 200); }"
        if (!below) print t
        for (i = 0; i <= 40; i++) {
            k = up ? i : 40 - i
            if (k == 40) print "fn f40(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }"
            else if (me && k % 4 == 3) print "impl S { fn g" k "(self, n) { return f" k + 1 "(n); } }\nfn f" k "(n) { return s.g" k "(n); }"
            else print "fn f" k "(n) { return f" k + 1 "(n); }"
        }
        if (below) print t
        print "fn m(): i64 { var a, b = t(10); var c, d = t(7); return a * 100 + b + (c - 1) * 100 + d - 9; }\nsyscall(60, m());"
    }' > "$T/chain"
}
chain 0 1 0; row C 205 "forty links, each above the next" < "$T/chain"
chain 1 0 0; row C+a 205 "forty links, each below the next" < "$T/chain"
chain 0 1 1; row C+b 205 "... above, every fourth through a method" < "$T/chain"
chain 0 0 1; row C+c 205 "... below, every fourth through a method, the caller above them all" < "$T/chain"
awk 'BEGIN {
    print "enum E: stack { Go(v); No(e); }"
    for (i = 0; i < 40; i += 2) print "fn f" i "(n) { f" i + 1 "(n)?; }"
    print "fn f39(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }"
    for (i = 37; i > 0; i -= 2) print "fn f" i "(n) { f" i + 1 "(n)?; }"
    print "fn m(): i64 { var a, b = f0(7); return a * 100 + b; }\nsyscall(60, m());"
}' > "$T/chain"
row C+d 109 "... by \`?\`, above and below in turn" < "$T/chain"

# ── T ── a returned call with something behind it
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
enum E: stack { Go(v); No(e); }
struct S { a: i64; }
fn half(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }
impl S { fn h(self, n) { return half(n); } }
var s: S = S { 1 };
var ps: *S = &s;'
G1='fn g1(n): i64 { return half(n) == 0; }
fn g2(n): i64 { return (*ps).h(n) == 0; }
fn g3(n): i64 { return (callptr(&half, n)) + 1; }'
M1='fn m(): i64 { var x = g1(4); var y = 0; y = g2(5); var z = g3(4) + g1(6); return x * 100 + y * 50 + z; }
syscall(60, m());'
printf '%s\n%s\n%s\n' "$PRE" "$G1" "$M1" > "$T/t"; row T 102 "var x = g(4); of fn g(n): i64 { return half(n) == 0; }" < "$T/t"
printf '%s\n%s\n%s\n' "$PRE" "${M1%syscall*}" "$G1
syscall(60, m());" > "$T/t"; row T+a 102 "... below the caller" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn g(n) { if (n > 5) { return Go(n); } return half(n) == 0; }
fn m(): i64 { var a, b = g(4); return a + 4; }
syscall(60, m());
P
warned T+b 5 "return half(n) == 0; beside return Go(n);" "9:40: \`g\` $MIX" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn t(n): i64 { var v = g(n)?; return Go(v + 200); }
fn g(n) { if (n > 5) { return (((*ps).h(n))); } return ((half(n))); }
fn m(): i64 { var a, b = t(4); var c, d = t(8); return b - 200 + d - 200; }
syscall(60, m());
P
row T+c 6 "control: parentheses around the call are nothing behind it" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn m(): i64 { var f = |n| { if (n > 5) { return 7; } return half(n) == 0; }; return fncall1(f, 4) + fncall1(f, 6); }
syscall(60, m());
P
row T+d 8 "in a closure, beside return 7;" < "$T/t"

# ── N ── the tag alone
warned N 5 "none()?, the filed program" "5:32: \`t\` $MIX" <<'P'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/tagged.cyr"
fn none(): i64 { return None(); }
fn t(): i64 { var v = none()?; return v; }
alloc_init();
t();
syscall(60, 5);
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
enum E: stack { Fine(); Go(v); No(); }
struct S { a: i64; }
struct Q { a: i64; }
trait Tr { fn q(self): i64; fn td(self) { return No(); } }
impl S { fn no(self) { return No(); } fn me(self): *S { return self; } }
impl Q { fn no(self) { return Go(3); } }
impl Tr for S { fn q(self): i64 { return 1; } }
var s: S = S { 1 };
var q: Q = Q { 1 };
fn mk(): *S { return &s; }
fn no() { return No(); }'
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn bare() { return No; }
fn fwd() { return no(); }
fn gen<T>(x: T) { return No(); }
fn by<T>(x: T) { return x.no(); }
fn a1() { var v = no()?; return Go(v + 1); }
fn a2() { var v = later()?; return Go(v + 1); }
fn a3() { return Go(bare()? + 1); }
fn a4() { return Go(1 + fwd()?); }
fn a5() { var v = (s.no())?; return Go(v + 1); }
fn a6() { var i: i32 = 4; var v = gen(i)?; return Go(v + 1); }
fn a7() { var v = callptr(&no)?; return Go(v + 1); }
fn a8() { var v = No()?; return Go(v + 1); }
fn a9() { var w = by(s)?; var v = by(q)?; return Go(v + w); }
fn a10() { var v = s.td()?; return Go(v + 1); }
fn a11<T>(x: T) { var v = no()?; return Go(v + 1); }
impl Q { fn a12(self) { var v = s.me().no()?; return Go(v + 1); } }
fn a13() { var v = blater()?; return Go(v + 1); }
fn later() { return No(); }
fn blater() { return No; }
fn m(): i64 {
    var i: i32 = 4;
    var n = 0;
    var f = |k| { var v = no()?; return Go(v + k); };
    { var t, v = a1(); n += (t == 2 && v == 0); }
    { var t, v = a2(); n += (t == 2); }
    { var t, v = a3(); n += (t == 2); }
    { var t, v = a4(); n += (t == 2); }
    { var t, v = a5(); n += (t == 2); }
    { var t, v = a6(); n += (t == 2); }
    { var t, v = a7(); n += (t == 2); }
    { var t, v = a8(); n += (t == 2); }
    { var t, v = a9(); n += (t == 2); }
    { var t, v = a10(); n += (t == 2); }
    { var t, v = a11(i); n += (t == 2); }
    { var t, v = q.a12(); n += (t == 2); }
    { var t, v = a13(); n += (t == 2); }
    { var t, v = fncall1(f, 1); n += (t == 2); }
    return n;
}
syscall(60, m());
P
row N+a 14 "in a method, a closure, a generic, by a method, a default, callptr(&f), the variant itself, the bare name" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn top() { var v = mid()?; return Go(v + 1); }
fn mid() { no()?; }
fn m(): i64 { var t, v = top(); return t; }
syscall(60, m());
P
row N+b 2 "handed on by a fn whose \`?\` is all it has, below its caller" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn gen<T>(x: T) { return No(); }
fn by<T>(x: T) { return x.no(); }
fn a1() { no()?; return Go(1); }
fn a2() { gen<i32>(4)?; return Go(1); }
fn a3() { s.no()?; return Go(1); }
fn a4() { (s).no()?; return Go(1); }
fn a5() { mk().no()?; return Go(1); }
fn a6() { fncall0(&no)?; return Go(1); }
fn a7() { No()?; return Go(1); }
fn a8() { by<S>(s)?; by<Q>(q)?; return Go(1); }
fn a9() { by(s)?; by(q)?; return Go(1); }
fn m(): i64 {
    var n = 0;
    { var t, v = a1(); n += (t == 2); }
    { var t, v = a2(); n += (t == 2); }
    { var t, v = a3(); n += (t == 2); }
    { var t, v = a4(); n += (t == 2); }
    { var t, v = a5(); n += (t == 2); }
    { var t, v = a6(); n += (t == 2); }
    { var t, v = a7(); n += (t == 2); }
    { var t, v = a8(); n += (t == 2); }
    { var t, v = a9(); n += (t == 2); }
    return n;
}
syscall(60, m());
P
row N+s 9 "as a statement" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn fine() { return Fine(); }
fn both(n) { if (n) { return Fine; } return No(); }
fn three(a, b, c) { return Fine(); }
fn a1() { var v = fine()?; return Go(v + three(7, 8, 9)? + 1); }
fn a2(n) { var v = both(n)?; return Go(v + 2); }
fn m(): i64 { var a, b = a1(); var c, d = a2(1); var e, f = a2(0); return a * 100 + b * 10 + c * 50 + d * 2 + e + f; }
syscall(60, m());
P
row N+v 166 "the tag 0 without a field goes on with 0" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
var box: i64[2];
fn above() { var No = &box; return No; }
fn boxes() { return Go(above()? + below()? + given(&box)?); }
fn below() { var No = &box; return No; }
fn given(No) { return No; }
fn pick(n) { if (n) { return Go(n); } return no(); }
fn loc() { var No = 40; return No; }
fn par(Fine) { return Fine; }
fn m(): i64 { var a, b = pick(4); var x = no(); var y = loc(); var z = par(3); box[1] = 2; var c, d = boxes(); return a * 100 + b + x + y + z + d; }
syscall(60, m());
P
warned N+k 155 "control: \`return no();\` beside a pair with no warning, one name for it, a local and a parameter of a variant's name, a box in one (its \`?\` in a fn that gives a pair: BX)" "16:31: \`boxes\` $MIX" < "$T/t"

{ printf 'include "lib/syscalls.cyr"\ninclude "lib/fnptr.cyr"\nenum E: stack { Go(v); No; Fine(); Off; }\n'; cat <<'P'; } > "$T/t"
fn a1() { b1()?; return Go(1); }
fn a2() { b2()?; return Go(1); }
fn a3() { b3()?; return Go(1); }
fn a4(n) { b4(n)?; return Go(1); }
fn a5(n) { b5(n)?; return Go(1); }
fn a6(n) { b6(n)?; return Go(1); }
fn a7() { var i: i32 = 1; b7(i)?; return Go(1); }
fn a8() { b8()?; return Go(1); }
fn b1() { return No; }
fn b2() { return E.No; }
fn b3() { return ((E.Fine)); }
fn b4(n) { return if (n == 1) { No } elif (n == 2) { (E.Fine) } elif (n == 3) { b1() } else { if (n == 4) { Off } else { Fine() } }; }
fn b5(n) { if (n == 1) { return Go(n); } return No; }
fn b6(n) { if (n == 1) { return Go(n); } if (n == 2) { return (E.Off); } return if (n == 3) { No } else { Off }; }
fn b7<T>(x: T) { return (E.No); }
fn b8() { return (No); }
fn m(): i64 {
    var n = 0;
    { var t, v = a1(); n += (t == 1); }
    { var t, v = a2(); n += (t == 1); }
    { var t, v = a3(); n += (t == 2); }
    { var t, v = a4(1); n += (t == 1); }
    { var t, v = a4(2); n += (t == 2); }
    { var t, v = a4(3); n += (t == 1); }
    { var t, v = a4(4); n += (t == 3); }
    { var t, v = a4(5); n += (t == 2); }
    { var t, v = a5(1); n += (t == 0 && v == 1); }
    { var t, v = a5(2); n += (t == 1); }
    { var t, v = a6(1); n += (t == 0 && v == 1); }
    { var t, v = a6(2); n += (t == 3); }
    { var t, v = a6(3); n += (t == 1); }
    { var t, v = a6(4); n += (t == 3); }
    { var t, v = a7(); n += (t == 1); }
    { var t, v = a8(); n += (t == 1); }
    var t = b1();
    var u = b4(4);
    return n * 10 + t + u;
}
syscall(60, m());
P
row N+n 164 "by its name: a member without parentheses, E.No, in parentheses, in each branch of an if-expression, beside a pair" < "$T/t"
{ printf 'include "lib/syscalls.cyr"\ninclude "lib/fnptr.cyr"\nenum E: stack { Go(v); No; Fine(); }\n'; cat <<'P'; } > "$T/t"
struct Q { a: i64; No: i64; }
var box: i64[2];
var q: Q = Q { 1, 2 };
var E: Q = Q { 1, 2 };
fn f1(E: *Q) { return E.No; }
fn f4() { return E.No; }
fn f2(n) { return if (n) { No } else { &box }; }
fn f3<T>(x: T) { var No = &box; return No; }
fn t1() { var v = f1(&q)?; return Go(v); }
fn t2() { var v = f2(0)?; return Go(v); }
fn t3() { var v = f3(4)?; return Go(v); }
fn t4() { var v = f4()?; return Go(v); }
fn m(): i64 {
    q.No = &box;
    E.No = &box;
    box[1] = 7;
    var No = &box;
    var c = |x| { return No; };
    var a, b = t1();
    var d, e = t2();
    var f, g = t3();
    var h, i = t4();
    return b + e * 10 + g * 2 + i * 3 + (fncall1(c, 1) == &box);
}
syscall(60, m());
P
warned N+f 113 "control: a field of a parameter and of a global that are called like the enum, a branch that is a box, a local in a generic: a box each (BX)" "12:25: \`t1\` $MIX
13:24: \`t2\` $MIX
14:24: \`t3\` $MIX
15:23: \`t4\` $MIX" < "$T/t"
row N+o 217 "an Option whose None has no parentheses" <<'P'
include "lib/syscalls.cyr"
enum Option: stack { None, Some(v) }
fn a1() { b1()?; return Some(4); }
fn a2() { b2()?; return Some(4); }
fn b1(): Option { return None; }
fn b2() { return (Option.None); }
fn half(n) { if (n % 2 == 0) { return Some(n / 2); } return None; }
fn a3(n) { var v = half(n)?; return Some(v + 11); }
fn m(): i64 {
    var a, b = a1();
    var c, d = a2();
    var e, f = a3(10);
    var g, h = a3(7);
    return a * 100 + c * 50 + e * 200 + f + g * 20 + 1;
}
syscall(60, m());
P

# ── O ── an Option
row O 205 "half(n)? with an Option, the filed program" <<'P'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/tagged.cyr"
fn half(n): i64 { if (n % 2 == 0) { return Some(n / 2); } return None(); }
fn t(n): i64 { var v = half(n)?; return Some(v + 100); }
alloc_init();
var tag, val = t(10);
syscall(60, tag * 100 + val);
P
cat > "$T/shapes" <<'P'
struct S { a: i64; }
struct Q { a: i64; }
struct W { p: *S; n: i64; }
trait Tr { fn d(self, n: i64): NAME; fn def(self, n): NAME { return half(n); } }
impl Tr for S { fn d(self, n: i64): NAME { return half(n); } }
impl S { fn h(self, n) { return half(n); } fn me(self): *S { return self; } }
impl Q { fn h(self, n) { return n; } }
var s: S = S { 1 };
fn mk(): *S { return &s; }
fn above(n) { return below(n); }
fn typed(n: i64): NAME { return half(n); }
fn word(n: i64): i64 { return half(n); }
fn gen<T>(x: T) { return half(x); }
fn by<T>(x: T, n) { return x.h(n); }
fn fwd(n) { return by(s, n); }
fn ptr(n) { return callptr(&half, n); }
fn rec<T>(x: T, k) { if (k > 0) { var v = rec(x, k - 1)?; return GOOD(v); } return half(x); }
fn only(n) { half(n)?; if (n) { return GOOD(n / 2); } }
fn a1(n) { var v = half(n)?; return GOOD(v); }
fn a2(n) { return GOOD(above(n)?); }
fn a3(n) { var v = 0; v = typed(n)?; return GOOD(v); }
fn a4(n) { var v = 0; v += word(n)?; return GOOD(v); }
fn a5(n) { var i: i32 = n; return GOOD(gen(i)? + gen<i64>(n)? - gen(n)?); }
fn a6(n) { var v = by(s, n)?; var u = fwd(n)?; return GOOD((v + u) / 2); }
fn a7(n) { return GOOD(ptr(n)? * 2 - callptr(&half, n)? * fncall1(&half, 2)?); }
fn a8(n) { var i: i32 = n; var v = rec(i, 3)?; return GOOD(v); }
fn a9(n) { var w: W; w.p = &s; w.n = w.p.h(n)?; return GOOD(w.n + -mk().me().h(n)? + (*mk()).h(n)?); }
fn a10(n) { half(n)?; s.h(n)?; (s).h(n)?; mk().h(n)?; gen<i32>(n)?; callptr(&half, n)?; return GOOD(5); }
fn dy(o: dyn Tr, n) { var v = o.d(n)?; return GOOD(v); }
fn a11(n) { return dy(&s, dfw(n)? * 2); }
fn dfw(n) { var o: dyn Tr = &s; return o.d(n); }
fn a12(n) { if (s.def(n)? == 5) { return GOOD(only(n)?); } return BAD; }
fn a13(n) { var f = |x| { var v = half(x)?; return GOOD(v); }; var t, v = fncall1(f, n); if (t == TAG) { return GOOD(v); } return BAD; }
fn ing<T>(x: T, n) { var v = x.h(n)?; return GOOD(v + sizeof(T) - 8); }
fn a14(n) { return ing(s, n); }
impl W { fn a15(self, n) { var v = (((half(n))))?; return GOOD(v); } }
fn a16(n) { BAD?; return GOOD(5); }
fn a17(n) { if (n % 2) { return BAD; } var v = GOOD(5)?; return GOOD(v); }
fn below(n) { return half(n); }
fn half(n) { if (n % 2 == 0) { return GOOD(n / 2); } return BAD; }
fn m(): i64 {
    var w: W;
    var n = 0;
LINES
    { var t, v = a16(10); n += (t == NOT); }
    return n;
}
syscall(60, m());
P
shapes() {   # <what> <the enum's lines> <GOOD> <BAD> <BAD's tag> <NAME>: 33
    { printf 'include "lib/syscalls.cyr"\ninclude "lib/fnptr.cyr"\n%s\n' "$2"
      for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 17; do
          f="a$i"; [ $i = 15 ] && f="w.a15"
          printf '    { var t, v = %s(10); n += (t == TAG \\&\\& v == 5); }\n    { var t, v = %s(7); n += (t == NOT); }\n' "$f" "$f"
      done | awk 'NR == FNR { l = l $0 "\n"; next } /^LINES$/ { printf "%s", l; next } { print }' - "$T/shapes" |
          sed "s/\\\\&/\\&/g; s/GOOD/$3/g; s/BAD/$4/g; s/\\bTAG\\b/$3/g; s/\\bNOT\\b/$5/g; s/\\bNAME\\b/$6/g"; } > "$T/t"
    row O+a 33 "with $1" < "$T/t"
}
shapes "lib/tagged.cyr's Option" 'include "lib/tagged.cyr"' Some 'None()' None Option
shapes "lib/tagged.cyr's Result" 'include "lib/tagged.cyr"' Ok 'Err(9)' Err Result
shapes "an enum of its own, named Result" 'enum Result: stack { Go(v); No(); Never(e); }' Go 'No()' No Result
shapes "enum Option: stack { Some(v); None(); }" 'enum Option: stack { Some(v); None(); }' Some 'None()' None Option
row O+t 250 "an Option whose Some has the tag 2" <<'P'
include "lib/syscalls.cyr"
enum Option: stack { None(); Later(e); Some(v); }
fn half(n) { if (n % 2 == 0) { return Some(n / 2); } return None(); }
fn t(n) { var v = half(n)?; return Some(v + 1); }
var a, b = t(8); var c, d = t(7);
syscall(60, a * 100 + b * 10 + c);
P

# ── P ── refused by name
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/tagged.cyr"
struct S { a: i64; }
struct Q { a: i64; }
fn half(n) { if (n % 2 == 0) { return Some(n / 2); } return None(); }
fn res(n) { if (n % 2 == 0) { return Ok(n / 2); } return Err(3); }
fn ei(n) { if (n % 2 == 0) { return Left(n / 2); } return Right(3); }
impl S { fn e(self, n) { return ei(n); } fn h(self, n) { return half(n); } }
impl Q { fn h(self, n) { return res(n); } }
var s: S = S { 1 };'
no() {   # <id> <what> <the words after "\`?\` "> <the program below $PRE, @@ in front of each refused `?`>
    { printf '%s\n' "$PRE"; printf '%s\n' "$4"; } > "$T/marked"
    sed 's/@@//g' "$T/marked" > "$T/t"
    at=$(awk '{ while ((k = index($0, "@@")) > 0) { print NR ":" k; $0 = substr($0, 1, k - 1) substr($0, k + 2) } }' "$T/marked")
    refused "$1" "$2" "$(for w in $at; do printf '%s: `?` %s\n' "$w" "$3"; done)" < "$T/t"
}
EITHER=" gives an Either: neither of its two cases is the one to go on with - bind both: \`var tag, val = f();\`"
HAND=": its caller reads the tag as that enum's - bind both, \`var tag, val = f();\`, and return one of its cases"
VIA=' gives an Option or a Result - call the fn by its name or as `&f`, or bind both: `var tag, val = f();`'
no P "an Either: ei(n)?" "takes a Result or an Option apart, and 'ei'$EITHER" 'fn t(n) { var v = ei(n)@@?; return Left(v); }
fn u(n) { ei(n)@@?; return Left(1); }
fn v(n) { var f = |x| { return Left(callptr(&ei, x)@@?); }; return fncall1(f, n); }
syscall(60, 0);'
no P+a "... a method, and in a generic, called at two types and by nobody" "takes a Result or an Option apart, and 'S.e'$EITHER" 'fn g<T>(x: T, n) { var v = s.e(n)@@?; return Left(v); }
fn h<T>(x: T, n) { s.e(n)@@?; return Left(1); }
fn t(n) { var i: i32 = 1; var a, b = g(i, n); var c, d = g(n, n); return a + c; }
syscall(60, 0);'
no P+b "a call through a variable, a parameter, a closure held in one" "cannot tell whether a call through a variable$VIA" 'fn t(n) { var p = &half; var v = callptr(p, n)@@?; return Some(v); }
fn u(p, n) { fncall1(p, n)@@?; return Some(1); }
fn v(n) { var f = |x| half(x); return Some(fncall1(f, n)@@? + 1); }
syscall(60, 0);'
no P+c "a fn that hands such a call on" "cannot tell whether 'hand', which hands on a call through a variable,$VIA" 'fn t(p, n) { var v = hand(p, n)@@?; return Some(v); }
fn hand(p, n) { return callptr(p, n); }
syscall(60, 0);'
no P+c2 "... declared : Result" "cannot tell whether 'hand', which hands on a call through a variable,$VIA" 'fn t(p, n) { var v = hand(p, n)@@?; return Ok(v); }
fn hand(p, n): Result { return callptr(p, n); }
syscall(60, 0);'
no P+d "... beside \`return None();\`" "cannot tell whether 'hand', which hands on a call through a variable,$VIA" 'fn t(p, n) { var v = hand(p, n)@@?; return Some(v); }
fn hand(p, n) { if (n) { return callptr(p, n); } return None(); }
syscall(60, 0);'
no P+e "an Option and a Result from one fn" "cannot tell which case goes on: 'two' gives an Option in one place and another enum in another - give one enum on every path" 'fn t(n) { var v = two(n)@@?; return Some(v); }
fn two(n) { if (n) { return half(n); } return res(n); }
syscall(60, 0);'
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn t(n) { var v = two(n)?; return Ok(v); }
fn two(n) { var v = half(n)?; return Ok(v); }
syscall(60, 0);
P
refused P+e2 "a Result's fn whose \`?\` hands a None on, called above it" "12:25: \`?\` cannot tell which case goes on: 'two' gives an Option in one place and another enum in another - give one enum on every path
13:28: \`?\` would hand a \`None\` out of 'two', which gives another enum$HAND" < "$T/t"
no P+f "declared : Option, a word returned" "finds no Option: 'f' is declared \`: Option\`, and no \`return\` in it gives one - return \`Some(v)\` or \`None()\`" 'fn f(n): Option { return n; }
fn t(n) { var v = f(n)@@?; return Some(v); }
syscall(60, 0);'
no P+g "declared : Option, a Result returned" "cannot tell which case goes on: 'f' is declared \`: Option\`, and its \`return\`s give another enum - declare the one that they give" 'fn f(n): Option { return res(n); }
fn t(n) { var v = f(n)@@?; return Some(v); }
syscall(60, 0);'
no P+g2 "declared : Result, an Option returned" "cannot tell which case goes on: 'f' is declared \`: Result\`, and its \`return\`s give another enum - declare the one that they give" 'fn f(n): Result { return half(n); }
fn t(n) { var v = f(n)@@?; return Ok(v); }
syscall(60, 0);'
no P+h "through a dyn, declared : Result, one of two methods gives an Option" "cannot tell which case goes on: 'Q.r' is declared \`: Result\`, and its \`return\`s give another enum - declare the one that they give" 'trait R { fn r(self, n): Result; }
impl R for S { fn r(self, n): Result { return res(n); } }
fn t(d: dyn R, n) { var v = d.r(n)@@?; return Ok(v); }
impl R for Q { fn r(self, n): Result { return half(n); } }
syscall(60, 0);'
no P+h2 "... declared : Option, a default gives a Result" "cannot tell which case goes on: 'S.r' is declared \`: Option\`, and its \`return\`s give another enum - declare the one that they give" 'trait R { fn r(self, n): Option { return res(n); } }
impl R for S { }
fn t(d: dyn R, n) { d.r(n)@@?; return Some(1); }
syscall(60, 0);'

# ── H ── handed out of a fn that gives another enum (the agent default b14)
hand() {   # <id> <what> <the program below $PRE; in front of each refused `?`: @N g@ a None out of g, whose returns give another enum, @F g@ another
    #        enum's failing case out of g, which gives an Option; @Nd g@ @Fd g@ by its declared type, @N2 g@ @F2 g@ by a `?` before>
    { printf '%s\n' "$PRE"; printf '%s\n' "$3"; } > "$T/marked"
    sed 's/@[NF][^@]*@//g' "$T/marked" > "$T/t"
    awk -v tail="$HAND" 'BEGIN {
            w["N"] = ", which gives another enum"; w["N2"] = ", which hands on another enum at a `?` before it"; w["Nd"] = ", which is declared `: Result`"
            w["F"] = ", which gives an Option"; w["F2"] = ", which hands on an Option at a `?` before it"; w["Fd"] = ", which is declared `: Option`" }
        { while (match($0, /@[NF][^@]*@/)) {
              m = substr($0, RSTART + 1, RLENGTH - 2); $0 = substr($0, 1, RSTART - 1) substr($0, RSTART + RLENGTH)
              i = index(m, " "); c = substr(m, 1, i - 1); g = substr(m, i + 1); if (g != "a closure") g = "\047" g "\047"
              print NR ":" RSTART ": `?` would hand " (c ~ /^N/ ? "a `None`" : "another enum\047s failing case") " out of " g w[c] tail } }' "$T/marked" > "$T/want"
    refused "$1" "$2" "$(cat "$T/want")" < "$T/t"
}
OWN='enum St: stack { Go(v); Stop(e); Halt; }
fn st(n) { if (n) { return Go(n); } return Stop(4); }
trait D { fn d(self, n): Option; }
impl D for S { fn d(self, n): Option { return half(n); } }'
hand H "a None: the filed program, each spelling of the call and of the enum" "$OWN"'
fn g(n) { var v = half(n)@N g@?; return Ok(v); }
fn g1(n) { half(n)@N g1@?; return mk(n); }
fn g2(n) { var v = 0; v = s.h(n)@N g2@?; return Go(v); }
fn g3(n) { if (callptr(&half, n)@N g3@? > 1) { return Halt; } return St.Halt; }
fn g4(n) { return Left(fncall1(&half, n)@N g4@? + 1); }
fn g5(n) { return Ok(half(half(n)@N g5@?)@N g5@?); }
fn g6(n): Tagged { var v = (half(n))@N g6@?; return callptr(&mk, v); }
fn g7(d: dyn D, n) { var v = d.d(n)@N g7@?; return res(v); }
fn g8(n) { if (n) { return half(n); } var v = half(n)@N g8@?; return Ok(v); }
fn g9(n) { return Ok(if (n > 1) { half(n)@N g9@? } else { 0 }); }
fn ga(n) { if (n > 3) { return Ok(1); } var v = half(n)@N ga@?; return Some(v); }
fn mk(n) { return Ok(n); }
syscall(60, 0);'
hand H+a "another enum's failing case out of a fn that gives an Option" "$OWN"'
fn g(n) { var v = res(n)@F g@?; return Some(v); }
fn g1(n) { res(n)@F g1@?; return None(); }
fn g2(n) { st(n)@F g2@?; return None; }
fn g3(n) { var v = callptr(&st, n)@F g3@?; return Option.None; }
fn g4(n) { return half(res(n)@F g4@?); }
fn g5(n) { var v = res(n)@F g5@?; return s.h(v); }
syscall(60, 0);'
hand H+b "a method, a trait's default, a closure's two bodies, each by its own returns" 'trait D { fn dd(self, n): i64 { var v = half(n)@N S.dd@?; return Ok(v); } }
impl D for S { }
impl Q { fn m(self, n) { var v = self.h(n)@F Q.m@?; return Some(v); } fn k(self, n) { var v = self.o(n)@N Q.k@?; return self.h(v); } fn o(self, n) { return half(n); } }
fn t(n) {
    var a = |x| { var v = half(x)@N a closure@?; return Ok(v); };
    var b = |x| Ok(half(x)@N a closure@?);
    var c = |x| (res(half(x)@N a closure@?));
    var v = half(n)?;
    return Some(v);
}
fn u(n) { var v = half(n)@N u@?; var a = |x| { var q = half(x)?; return Some(q); }; var t, w = fncall1(a, v); return res(w); }
syscall(60, 0);'
hand H+c "no \`return\` says it: the declared type does, or the first \`?\`" 'fn g(n): Result { half(n)@Nd g@?; }
fn g1(n): Option { res(n)@Fd g1@?; }
fn g2(n) { half(n)?; res(n)@F2 g2@?; half(n)?; }
fn g3(n): i64 { res(n)?; half(n)@N2 g3@?; }
syscall(60, 0);'
hand H+d "a generic at the binding that disagrees" 'fn g<T>(x: *T, n) { var v = x.h(n)@F g<Q>@?; return Some(v); }
fn g1<T>(x: *T, n) { var v = half(n)@N g1<Q>@?; return x.h(v); }
fn m(n) { var q = Q { 1 }; var a, b = g(&s, n); var c, d = g(&q, n); a, b = g1(&s, n); c, d = g1(&q, n); return a + c; }
syscall(60, 0);'
hand H+e "a trait's default that no impl takes, a generic that nothing calls" 'trait D { fn dd(self, n): i64 { var v = half(n)@N dd@?; return Ok(v); } }
fn g<T>(x: T, n) { var y = x.a; var v = half(n)@N g@?; return Ok(v); }
syscall(60, 0);'
{ printf '%s\n%s\n' "$PRE" "$OWN"; cat <<'P'; } > "$T/t"
fn g<T>(x: *T, n) { var v = x.h(n)?; return x.h(v * 2); }
fn g1<T>(x: T, n) { var y = x.a; var v = half(n)?; return Some(v); }
fn g2(n) { var v = half(n)?; var c = |x| { var v = res(x)?; return Ok(v); }; var t, w = fncall1(c, v); return Some(v + w); }
fn g3(n) { var v = st(n)?; var w = res(v)?; if (w > 90) { return Halt; } return Go(w); }
fn g4(n) { var v = res(n)?; return Left(v); }
fn g5(n): Result { var v = half(n)?; return Some(v); }
fn g6(n): Tagged { var v = half(n)?; return Some(v); }
fn g7(n) { if (n < 3) { return Some(n); } var v = g7(n - 1)?; return Some(v + 1); }
fn g8(n) { var t, v = half(n); if (is_none(t)) { return Err(1); } var w = res(v)?; return Ok(w); }
fn m(): i64 {
    var q = Q { 1 };
    var n = 0;
    { var t, v = g(&s, 8); n += (t == Some) * v; }
    { var t, v = g(&q, 8); n += (t == Ok) * v; }
    { var t, v = g2(8); n += (t == Some) * v; }
    { var t, v = g3(8); n += (t == Go) * v; }
    { var t, v = g4(8); n += (t == Left) * v; }
    { var t, v = g5(8); n += (t == Some) * v; }
    { var t, v = g6(8); n += (t == Some) * v; }
    { var t, v = g7(8); n += (t == Some) * v; }
    { var t, v = g8(8); n += (t == Ok) * v; }
    { var t, v = g8(7); n += (t == Err) * v; }
    return n;
}
syscall(60, m());
P
row H+k 41 "control: one enum in and out, two of the program's own kind, both bound" < "$T/t"
# ... and an `Option` whose `Some` has the tag 0: its `None` is a failing case to who wants an `Ok`, and an `Err` one to who wants a `Some`
for e in 'Some(v); None();' 'None() = 1, Some(v) = 0' 'Null() = 7; Some(v) = 0; None();'; do
    { printf '%s\n' 'include "lib/syscalls.cyr"' "enum Option: stack { $e }"; cat <<'P'
enum Result: stack { Ok(v); Err(e); }
fn half(n) { if (n % 2 == 0) { return Some(n / 2); } return None(); }
fn res(n) { if (n % 2 == 0) { return Ok(n / 2); } return Err(3); }
fn a(n) { var v = half(n)?; return Ok(v); }
fn b(n) { var v = res(n)?; return Some(v); }
fn c(n): Option { var v = res(n)?; if (v > 9) { return Ok(v); } return half(v); }
fn d(n) { return Ok(c(n)? + a(n)?); }
var t, v = a(8); var t2, v2 = a(7); var t3, v3 = b(8); var t4, v4 = b(7); var t5, v5 = d(8); var t6, v6 = d(6);
syscall(SYS_EXIT, (t == Ok) + (v == 4) + (t2 == Err) * 2 + (t3 == Some) + (v3 == 4) + (t4 == None) * 2 + (t5 == Ok) + (v5 == 6) + (t6 == Err) * 2);
P
    } > "$T/t"
    row "H+l $e" 12 "an Option whose Some has the tag 0 and a Result hand their failing cases on" < "$T/t"
done

# ── V ── a call through a variable with neither an Option nor an Either in the program
PREO=$PRE
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
enum R: stack { Fine(v); Bad(e); }
enum B { Go(v); No(e); }
struct S { f: i64; }
fn mk(n) { if (n > 5) { return Bad(9); } return Fine(n); }
fn bx(n) { if (n) { return Go(n); } return No(9); }'
BOXW=' gives a pair or the address of a box - call the fn by its name or as `&f`, or bind what it gives: `var tag, val = f();`, or `var b = f();` and `b?`'
no V "return callptr(p, 3)?; the filed program, SIGSEGV before" "cannot tell whether a call through a variable$BOXW" 'fn f(p) { return callptr(p, 3)@@?; }
syscall(60, f(&mk));'
no V+a "... a statement, a closure held in a variable, a field, in a closure, in a generic" "cannot tell whether a call through a variable$BOXW" 'fn a(p) { callptr(p, 3)@@?; return Fine(1); }
fn b() { var g = |x| mk(x); return Fine(fncall1(g, 3)@@? + 1); }
fn c(s: S) { var v = callptr(s.f, 3)@@?; return Fine(v); }
fn d(p) { var g = |x| { var v = fncall1(p, x)@@?; return Fine(v); }; return fncall1(g, 1); }
fn e<T>(x: T, p) { var v = callptr(p, 3)@@?; return Fine(v); }
fn m(): i64 { var a, b = e(1, &mk); return b; }
syscall(60, m());'
no V+b "... a fn that hands such a call on, above and below it, declared : Result or not" "cannot tell whether 'hand', which hands on a call through a variable,$BOXW" 'fn t(p, n) { var v = hand(p, n)@@?; return Fine(v); }
fn hand(p, n) { return callptr(p, n); }
fn u(p, n) { var v = hand(p, n)@@?; return Fine(v); }
syscall(60, 0);'
no V+c "... with lib/result.cyr" "cannot tell whether 'hand', which hands on a call through a variable,$BOXW" 'include "lib/result.cyr"
fn hand(p, n): Result { return callptr(p, n); }
fn t(p, n) { var v = hand(p, n)@@?; return Ok(v); }
syscall(60, 0);'
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
include "lib/alloc.cyr"
fn a(p) { var t, v = callptr(p, 3); if (t != 0) { return Bad(v); } return Fine(v); }
fn b(p) { var r = callptr(p, 4); return Go(r?); }
fn c() { var v = callptr(&mk, 5)?; return Fine(v); }
fn d() { var v = mk(6)?; return Fine(v); }
fn h(p, n) { var t, v = callptr(p, n); if (t != 0) { return Bad(v); } return Fine(v); }
fn e(p) { var v = h(p, 2)?; return Fine(v); }
fn m(): i64 { var t, v = a(&mk); var w, x = d(); var y, z = e(&mk); var q, k = c(); return t * 100 + v * 10 + load64(b(&bx) + 8) + k + w * 50 + x + z; }
alloc_init();
syscall(60, m());
P
row V+k 100 "control: the ways that it names: the pair bound, a box by its name, &f, a fn that hands it on by its parts" < "$T/t"
cat > "$T/t" <<'P'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
enum B { Go(v); No(e); }
fn bx(n) { if (n) { return Go(n); } return No(9); }
fn f(p, n) { return Go(callptr(p, n)? + hand(p, n)?); }
fn hand(p, n) { return callptr(p, n); }
fn m(): i64 { return load64(f(&bx, 4) + 8) * 10 + load64(f(&bx, 0) + 8); }
alloc_init();
syscall(60, m());
P
row V+k2 89 "control: in a program without a \`: stack\` enum every value is a box" < "$T/t"
PRE=$PREO

# ── K ── what is no Option
{ sed '/tagged/d' <<'P'; } > "$T/t"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
enum Either: stack { Good(v); Bad(e); }
enum Option: stack { Yes(v); Not(); }
fn e(n) { if (n) { return Good(n); } return Bad(9); }
fn o(n) { if (n) { return Yes(n); } return Not(); }
fn t(n) { return Good(e(n)? * 10 + o(n)?); }
fn m(): i64 { var a, b = t(4); var c, d = t(0); return a * 100 + b + c * d; }
syscall(60, m());
P
row K 53 "an Either and an Option of the program's own, with other cases" < "$T/t"
BOX='enum B { Go(v); No(e); }
struct F { r: i64; }
fn bx(n) { if (n) { return Go(n); } return No(9); }
fn a1(n) { var r = bx(n); var f: F; f.r = r; var p = &f; return Go(bx(n)? + r? + f.r? + *p? + load64(&r)? + callptr(&bx, n)?); }'
{ printf '%s\n' 'include "lib/syscalls.cyr"' 'include "lib/fnptr.cyr"' 'include "lib/alloc.cyr"' 'include "lib/result.cyr"' "$BOX"; cat <<'P'; } > "$T/t"
fn a2(n) { var p = &bx; var b = callptr(p, n); return Go(b?); }
fn m(): i64 { var r = a1(4); var q = a2(5); var z = a2(0); return load64(r + 8) * 2 + load64(q + 8) + load64(z) + load64(z + 8); }
alloc_init();
syscall(60, m());
P
row K+a 63 "a box, whatever holds it" < "$T/t"
{ printf '%s\n' 'include "lib/syscalls.cyr"' 'include "lib/fnptr.cyr"' 'include "lib/alloc.cyr"' 'include "lib/tagged.cyr"' "$BOX"; cat <<'P'; } > "$T/t"
fn a2(n) { var p = &bx; var r = callptr(p, n); return Go(r?); }
fn m(): i64 { var r = a1(4); var q = a2(5); return load64(r + 8) * 2 + load64(q + 8); }
alloc_init();
syscall(60, m());
P
row K+b 53 "... in a program with an Option" < "$T/t"
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/t"
fn t(n) { var v = k1(n)?; return Some(v + 1); }
fn u(n) { var v = k2(n)?; return Ok(v + 2); }
fn k1(n) { return by(s, n); }
fn k2(n) { var q = Q { 1 }; return by(q, n); }
fn by<T>(x: T, n) { return x.h(n); }
fn m(): i64 { var a, b = t(10); var c, d = u(10); var e, f = t(7); var g, h = u(7); return (a - c) * 100 + b * 10 + d + e + g + h; }
syscall(60, m());
P
row K+c 171 "one method name, an Option of one struct and a Result of the other, through one generic" < "$T/t"
cat > "$T/t" <<'P'
include "lib/syscalls.cyr"
include "lib/tagged.cyr"
struct S { a: i64; }
struct Q { a: i64; }
impl S { fn h(self, n) { if (n % 2) { return None(); } return Some(n / 2); } }
impl Q { fn h(self, n) { if (n % 2) { n += 1; } return Some(n); } }
fn t(n) { var v = one(n)?; return Some(v + 1); }
fn one(n) { var c = S { 1 }; return by(c, n); }
fn by<T>(x: T, n) { return x.h(n); }
fn m(): i64 { var a, b = t(10); var c, d = t(7); return a * 100 + b + c * 9; }
syscall(60, m());
P
row K+d 106 "... an Option of both, one of them with a None too" < "$T/t"
cat > "$T/t" <<'P'
include "lib/syscalls.cyr"
enum Either: stack { Left(a); Right(b); }
enum Option: stack { Yes(v); Not(); }
fn o(n: i64): Option { if (n) { return Yes(n); } return Not(); }
fn t(n) { var v = o(n)?; return Yes(v * 10); }
fn m(): i64 { var a, b = t(4); var c, d = t(0); return a * 100 + b + c; }
syscall(60, m());
P
row K+e 41 "an enum named Option with no Some, declared \`: Option\`, beside an Either" < "$T/t"

# ── BX ── a box's `?` in a fn that gives a pair hands one value out
BXP='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/tagged.cyr"
enum Bx { Oo(v); Ee(e); }
struct S { a: i64; }
fn bx(n) { if (n > 5) { return Ee(7); } return Oo(n); }
fn ok(n) { if (n > 5) { return Err(9); } return Ok(n); }'
{ printf '%s\n' "$BXP"; cat <<'P'; } > "$T/t"
fn g(n) { var v = bx(n)?; return Ok(v); }
fn m(): i64 { alloc_init(); var t, v = g(4); return t * 10 + v; }
syscall(60, m());
P
warned BX 4 "beside return Ok(v);" "9:24: \`g\` $MIX" < "$T/t"
{ printf '%s\n' "$BXP"; cat <<'P'; } > "$T/t"
fn g(n): Result { return Ok(bx(n)? + 1); }
fn m(): i64 { alloc_init(); var t, v = g(4); return t * 10 + v; }
syscall(60, m());
P
warned BX+a 5 "in a fn declared \`: Result\`" "9:34: \`g\` $MIX" < "$T/t"
{ printf '%s\n' "$BXP"; cat <<'P'; } > "$T/t"
impl S { fn g(self, n) { var v = ok(n)?; v = bx(v)?; return Ok(v); } }
fn m(): i64 { alloc_init(); var s = S { 1 }; var t, v = s.g(4); return t * 10 + v; }
syscall(60, m());
P
warned BX+b 4 "in a method, a pair's \`?\` before it" "9:51: \`S.g\` $MIX" < "$T/t"
{ printf '%s\n' "$BXP"; cat <<'P'; } > "$T/t"
fn m(): i64 { alloc_init(); var g = |n| { var v = bx(n)?; return Ok(v); }; var t, v = fncall1(g, 4); return t * 10 + v; }
syscall(60, m());
P
warned BX+c 4 "in a closure" "9:56: a closure in \`m\` $MIX" < "$T/t"
{ printf '%s\n' "$BXP"; cat <<'P'; } > "$T/t"
fn g(n) { var v = bx(n)?; return Oo(v); }
fn w(n) { return bx(n)?; }
fn q(n) { var v = ok(n)? + (ok(n))? + callptr(&ok, n)?; return Ok(v); }
impl S { fn h(self, n) { return ok(n); } }
fn i<T>(x: T, n) { var v = x.h(n)?; return Ok(v); }
fn m(): i64 { alloc_init(); var k = |n| { var v = bx(n)?; return Oo(v); }; var t, v = q(4); return load64(g(9) + 8) + load64(fncall1(k, 9) + 8) + w(3) + v; }
syscall(60, m());
P
row BX+d 29 "control: a box out of a fn that gives a box or a word, a pair out of one that gives a pair" < "$T/t"

refused BX+e "... no warning beside an error" "10:36: undefined variable 'zz' (missing include or enum?)" <<P
$BXP
fn g(n) { var v = bx(n)?; return Ok(v); }
fn m(): i64 { var t, v = g(4); v = zz; return v; }
syscall(60, m());
P

# ── L ── one file alone, as lint reads it: $CC
cat > "$T/l" <<'P'
include "lib/tagged.cyr"
fn half(n): Option { return a_siblings(n); }
fn t(n) { var v = half(n)?; return Some(v); }
fn u(p) { return Some(callptr(p, 1)?); }
fn w(n) { var v = a_siblings(n)?; return Ok(v); }
P
if "$CC" --syntax-only < "$T/l" 2>&1 > /dev/null | grep -aq "SINGLE value"; then bad "L+a: --syntax-only: a sibling's fn is called a box"; else ok "L+a: --syntax-only: a sibling's fn may give a pair"; fi
got=$("$CC" --syntax-only < "$T/l" 2>&1 > /dev/null | grep -a '^error' | sed 's/^error:<source>://' || true)
if [ "$got" = "4:36: \`?\` cannot tell whether a call through a variable$VIA" ]; then ok "L: --syntax-only: a sibling's fn may give the Option"
else bad "L: --syntax-only: $(printf '%s' "$got" | head -3 | cut -c1-200 | tr '\n' '|')"; fi

echo
floor=478   # 68 programs on 7 targets, one file read alone
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: \`?\` asks what the called fn returns"
