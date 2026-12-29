#!/bin/sh
# cyrlint_summary_lost.sh — 6.8.7: cyrlint names an `assert_summary()` whose result reaches neither a `return` nor an exit
# (programs/lint/summary_lost.cyr; an agent default that goes with the user's D2 of 2026-12-29).
#
# WHY. `fn main() { ..; var r = assert_summary(); }` ended in `}`: its exit code was what the accumulator held, the
# summary's result by accident, and since 6.8.7 it is 0 whatever fails. `cyrius test` reads the summary's line too; what
# reads the exit code alone takes the test for green. Two of this repository's tests were written so, and two more ended in `var r = assert_summary(); return 0;`,
# green whatever failed on every compiler (derive_from_json_str_guards.tcyr, f64_json_roundtrip.tcyr).
#
# ROWS. cyrlint is built here from programs/cyrlint.cyr. Each fixture's warnings are its lines that end in `# LOST`, and
# no others.
#   run     the fixture `main` compiled and run: a failing test, its summary lost, exits 0 — what the rule is about.
#   lost    each shape the rule names; found  each it does not.
#   tree    no .tcyr, .fcyr, .bcyr or .cyr of tests/, lib/, programs/, fuzz/, benches/ has one.
#
# mutant: alone_is_taken programs/lint/summary_lost.cyr _sl_lost "if (n < 0) { if (_sl_alone == 0) { return 0; } }" => "if (n < 0) { return 0; }" -> "lost: every other shape"
# mutant: given_on_is_lost programs/lint/summary_lost.cyr _sl_lost "    if (n < 0) { if (_sl_alone == 0) { return 0; } }\n" => "" -> "found: what the rule leaves alone"
# mutant: a_print_reads_it programs/lint/summary_lost.cyr _sl_unread "if (_sl_prints(buf, ss, p) == 0) { return 0; }" => "return 0;" -> "lost: every other shape"
# mutant: any_exit_is_one programs/lint/summary_lost.cyr _sl_then_fails "    if (last != 48) { return 1; }\n    return _is_id_cont(prev);" => "    return 1;" -> "lost: every other shape"
# mutant: number_60_is_none programs/lint/summary_lost.cyr _sl_sys60 "    return 1;\n" => "    return 0;\n" -> "found: what the rule leaves alone"
# mutant: next_exit_unseen programs/lint/summary_lost.cyr _sl_lost "    if (_sl_then_fails(buf, e, total) == 1) { return 0; }\n" => "" -> "found: what the rule leaves alone"
# mutant: counter_unseen programs/lint/summary_lost.cyr _sl_unread "hit = _sl_is(buf, p, e, \"_assert_fail\");" => "hit = 0;" -> "found: what the rule leaves alone"
# mutant: only_its_block programs/lint/summary_lost.cyr _sl_unread "while (p < total && d > 0) {" => "d = 1;\n    while (p < total && d > 0) {" -> "found: what the rule leaves alone"
# mutant: skip_unread programs/lint/summary_lost.cyr lint_summary_lost "\"#skip-lint\") == 0" => "\"#skip-lint\") >= 0" -> "found: what the rule leaves alone"
# mutant: top_level_too programs/lint/summary_lost.cyr lint_summary_lost "st == 2 && _sl_is" => "_sl_is" -> "found: what the rule leaves alone"
# mutant: not_its_own programs/lint/summary_lost.cyr _sl_lost "    if (n >= 0) { if (_sl_own(buf, fs, p, n) == 0) { return 0; } }\n" => "" -> "found: what the rule leaves alone"
# mutant: never_its_own programs/lint/summary_lost.cyr _sl_own "== 1) { return 1; } }" => "== 1) { return 0; } }" -> "lost: every other shape"
# mutant: a_field_is_a_name programs/lint/summary_lost.cyr _sl_name "                if (c == 40 || c == 44 || c == 46 || c == 91) { return 0 - 1; }   # `(` `,` `.` `[`\n" => "" -> "found: what the rule leaves alone"
# mutant: a_pointer_is_a_name programs/lint/summary_lost.cyr _sl_name "                if (c == 42) { if (nm < 0) { return 0 - 1; } }\n" => "" -> "found: what the rule leaves alone"
# mutant: an_ifs_value_is_lost programs/lint/summary_lost.cyr _sl_lost "    if (n < 0) { if (_sl_ends_a_block(buf, e, total) == 1) { return 0; } }\n" => "" -> "found: what the rule leaves alone"
# mutant: a_label_is_a_name programs/lint/summary_lost.cyr _sl_name "                if (_sl_label(buf, nm, p) == 1) { nm = 0 - 1; ty = 0; _sl_alone = 1; }\n" => "" -> "lost: every other shape"
# mutant: rule_off programs/cyrlint.cyr lint_file "    lint_summary_lost(buf, total);\n" => "" -> "lost: every other shape"
# CHANGELOG [6.8.7]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: cyrlint_summary_lost: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: cyrlint_summary_lost: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: cyrlint_summary_lost: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: cyrlint_summary_lost: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
if ! "$CC" < programs/cyrlint.cyr > "$T/lint" 2> "$T/lint.err" || [ ! -s "$T/lint" ]; then
    echo "FAIL: cyrlint_summary_lost: programs/cyrlint.cyr does not build"; sed -n 1,3p "$T/lint.err"; exit 1
fi
chmod +x "$T/lint"

# lines <file>: the lines cyrlint names for this rule, and `?` when it did not finish
lines() {
    lrc=0; timeout 20 "$T/lint" "$1" > "$T/l.out" 2> "$T/l.err" || lrc=$?
    [ $lrc -eq 0 ] && grep -q ' warnings$' "$T/l.out" || echo "?$lrc"
    sed -n 's/^  warn line \([0-9]*\): the result of assert_summary() is lost.*/\1/p' "$T/l.err" | tr '\n' ' '
}
want() { grep -n '# LOST$' "$1" | cut -d: -f1 | tr '\n' ' ' || :; }
row() {   # <row> <fixture> <how many it has, at least>
    w=$(want "$2"); g=$(lines "$2"); n=$(echo "$w" | wc -w)
    if [ "$g" = "$w" ] && [ "$n" -ge "$3" ]; then ok "$1"; else bad "$1: named lines '$g', not '$w'"; fi
    return 0
}

cat > "$T/main.tcyr" <<'E'
include "lib/assert.cyr"
fn main() {
    assert_eq(1, 2, "wrong");
    var r = assert_summary();   # LOST
}
E
rc=0
"$CC" < "$T/main.tcyr" > "$T/m" 2> "$T/m.err" && [ -s "$T/m" ] || rc=99
chmod +x "$T/m"
[ $rc -ne 0 ] || { "$T/m" > "$T/m.out" 2>&1 || rc=$?; }
if [ $rc -eq 0 ] && grep -q '^0 passed, 1 failed' "$T/m.out"; then ok "run: a failing test whose summary is lost exits 0"
else bad "run: exit $rc (99: no program), $(cat "$T/m.out" 2>/dev/null | tail -1)"; fi
row "lost: the filed shape" "$T/main.tcyr" 1

cat > "$T/lost.tcyr" <<'E'
include "lib/assert.cyr"
var out = 0;
fn alone() { assert_eq(1, 1, "a"); assert_summary(); }   # LOST
fn zero(): i64 { var r = assert_summary(); return 0; }   # LOST
fn given_zero(): i64 { var r = assert_summary(); syscall(60, 0); return 0; }   # LOST
fn exit_zero(): i64 {
    assert_summary();   # LOST
    sys_exit_group( 0 );
    return 0;
}
fn printed(): i64 {
    var r = assert_summary();   # LOST
    println_int(r);
    fmt_int(r);
    return 0;
}
fn in_a_block(x): i64 {
    if (x > 0) {
        var r = assert_summary();   # LOST
    }
    return x;
}
fn other_name(rr): i64 { var r = assert_summary(); return rr; }   # LOST
fn in_text(): i64 { var r = assert_summary(); println("return r;"); return 0; }   # LOST
fn in_a_comment(): i64 {
    var r =     # return r;
        assert_summary();   # LOST
    # return r;
    return 0;
}
fn in_a_closure(): i64 {
    var c = |x| { x = assert_summary(); };   # LOST
    return callptr(c, 1);
}
#inline
fn typed(): i64 { var r: i64 = assert_summary(); return 0; }   # LOST
fn added(rc): i64 { rc += assert_summary(); return 0; }   # LOST
fn by_label(x): i64 {
    var r = 0;
    switch (x) {
        case 1: assert_summary();   # LOST
        default: r = assert_summary();   # LOST
    }
    return x;
}
E
row "lost: every other shape" "$T/lost.tcyr" 14

cat > "$T/found.tcyr" <<'E'
include "lib/assert.cyr"
var out = 0;
fn returned(): i64 { return assert_summary(); }
fn by_name(): i64 { var r = assert_summary(); return r; }
fn by_exit(): i64 { syscall(60, assert_summary()); return 0; }
fn by_exit_name(): i64 { syscall(SYS_EXIT, assert_summary()); return 0; }
fn by_group(): i64 { sys_exit_group(assert_summary()); return 0; }
fn by_later_exit(): i64 { var r = assert_summary(); println("done"); syscall(60, r); return 0; }
fn by_condition(): i64 { if (assert_summary() > 0) { return 1; } return 0; }
fn by_compare(): i64 { while (0 != assert_summary()) { return 1; } return 0; }
fn by_returned_compare(): i64 { return 0 == assert_summary(); }
fn by_later_condition(): i64 { var r = assert_summary(); if (r != 0) { return 1; } return 0; }
fn by_global(): i64 { var r = assert_summary(); out = r; return 0; }
fn by_argument(): i64 { store64(&out, assert_summary()); return 0; }
fn by_counter(): i64 { assert_summary(); return _assert_fail; }
fn gives_up(): i64 { assert_summary(); sys_exit_group(1); return 0; }
fn gives_up_ten(): i64 { assert_summary(); syscall(60, 10); return 0; }
fn past_its_block(x): i64 {
    var r = 0;
    if (x > 0) { r = assert_summary(); }
    return r;
}
fn wrapped(): i64 {
    var r =
        assert_summary();
    println("a \" quote }");
    return r;
}
fn exempt(): i64 { var r = assert_summary(); return 0; }   #skip-lint
struct Tally { failed: i64; }
var slots: i64[4];
fn to_a_global() { out = assert_summary(); }
fn added_to_a_global(a, b) { if (a || b) { out += assert_summary(); } }
fn to_a_field(t: *Tally) { t.failed = assert_summary(); }
fn to_an_element() { slots[1] = assert_summary(); }
fn through_a_pointer(p: *i64) { *p = assert_summary(); }
fn in_a_defer(): i64 { defer { out = assert_summary(); } return 0; }
fn value_of_an_if(x): i64 { return if (x > 0) { assert_summary() } else { 3 }; }
fn behind_a_label(x): i64 {
    var r = 0;
    switch (x) {
        case 1: r = assert_summary();
        default: r = assert_summary();
    }
    return r;
}
fn from_a_closure(): i64 {
    var r = 0;
    var c = |x| { r = assert_summary(); };
    callptr(c, 1);
    return r;
}
fn assert_summary_text(): i64 { return 0; }
fn not_the_call(): i64 { assert_summary_text(); return 0; }
assert_summary();
var r = assert_summary();
E
row "found: what the rule leaves alone" "$T/found.tcyr" 0

find tests lib programs fuzz benches -type f \( -name '*.tcyr' -o -name '*.fcyr' -o -name '*.bcyr' -o -name '*.cyr' \) -exec grep -l 'assert_summary' {} + | LC_ALL=C sort > "$T/files" || :
n=$(wc -l < "$T/files")
if [ "$n" -lt 1000 ]; then bad "tree: $n files name assert_summary, fewer than 1,000: the search is blind"
else
    trc=0
    # shellcheck disable=SC2046 # paths of this repository, no blanks
    timeout 280 "$T/lint" $(cat "$T/files") > "$T/t.out" 2> "$T/t.err" || trc=$?
    hit=$(grep -c 'the result of assert_summary() is lost' "$T/t.err" || :)
    if [ $trc -eq 0 ] && tail -1 "$T/t.out" | grep -q ' warnings total$' && [ "$hit" = 0 ]; then ok "tree: $n files, none"
    else
        bad "tree: exit $trc, $hit warning(s)"
        while read -r f; do g=$(lines "$f"); [ -z "$g" ] || echo "    $f: $g"; done < "$T/files" | sed -n 1,8p
    fi
fi
if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: cyrlint_summary_lost: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: cyrlint_summary_lost: $GATE_ROWS rows: a test's lost summary is named"
exit 0
