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
#
# On real machines too: tests/tcyr/crossos/option_propagation.tcyr.
#
# mutant: constructor_marked_late src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "                    if (is_stack_enum == 1) { _enum_ctor_class(S, rfi, ctor_arity); }\n" => "" -> "B (x86"
# mutant: six_rounds src/frontend/parse/pair_scan.cyr _pair_prescan "        back = 1 - back;" => "        back = back + 2;\n        if (back >= 12) { go = 0; }" -> "C (x86"
# mutant: units_in_one_direction src/frontend/parse/pair_scan.cyr _pair_prescan "        back = 1 - back;" => "        go = 0;" -> "C (x86"
# mutant: comparison_is_a_pair src/frontend/parse/pair_check.cyr _ret_mark "        if (_ret_more(S, ti) == 1) { return 0; }\n" => "" -> "T (x86"
# mutant: comparison_below_is_a_pair src/frontend/parse/pair_scan.cyr _tok_ret_flags "    if (b != 0) { if (_ret_more(S, t) == 1) { return 0; } }\n" => "" -> "T+a (x86"
# mutant: comparison_is_a_variant src/frontend/parse/pair_check.cyr _ret_is_variant "    if (_ret_more(S, t) == 1) { return 1; }" => "" -> "T+b (x86"
# mutant: comparison_makes_a_closure_a_pair src/frontend/parse/pair_check.cyr _warn_closure_walk " && _ret_more(S, j + 1) == 0" => "" -> "T+d (x86"
# mutant: parentheses_are_more src/frontend/parse/pair_check.cyr _ret_more " + 1 + a - t) == 5" => " + 1) == 5" -> "T+c (x86"
# mutant: tag_is_a_box src/frontend/parse/pair_check.cyr _q_how "    if ((fl & 512) != 0) { return 2; }\n" => "" -> "N (x86"
# mutant: tag_has_a_payload src/frontend/parse/expr/term.cyr _q_split "    if (how == 2) { EMOVI(S, 0); }\n    else { EMOVRA_RDX(S); }" => "    EMOVRA_RDX(S);" -> "N+v (x86"
# mutant: tag_is_not_forwarded src/frontend/parse/pair_scan.cyr _pair_body_walk "            nul = nul | b;\n" => "" -> "N+a (x86"
# mutant: tag_of_an_instance_unmarked src/frontend/parse/pair_check.cyr _ret_mark "    return SFLG(S, _cur_fn_ix, GFLG(S, _cur_fn_ix) | b);" => "    if (b == 512) { return 0; }\n    return SFLG(S, _cur_fn_ix, GFLG(S, _cur_fn_ix) | b);" -> "N+a (x86"
# mutant: bare_variant_is_a_word src/frontend/parse/pair_scan.cyr _tok_ret_flags "    if (f >= 0) { return 512; }\n" => "" -> "N+a (x86"
# mutant: local_is_the_variant src/frontend/parse/pair_scan.cyr _ret_bare "    elif (_tok_name_decl(S, a, t, TOKVAL(S, t)) >= 0) { return 0 - 1; }\n" => "" -> "N+k (x86"
# mutant: tag_handed_on_is_a_word src/frontend/parse/pair_check.cyr _tok_q_is_pair "    if (_tok_call_flags(S, a, c) == 0) { return 0; }" => "    if (_tok_call_is_pair(S, a, c) == 0) { return 0; }" -> "N+b (x86"
# mutant: statement_asks_the_template src/frontend/parse/stmt.cyr _stmt_call_pair "    return _q_how(S, GTI(S) - 1);" => "    var ff = FINDFN(S, TOKVAL(S, GTI(S) - 1));\n    if (ff < 0 || (GFLG(S, ff) & 768) == 0) { return 0; }\n    return 1;" -> "N+s (x86"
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
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_IR CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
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
        got=$(grep -aE '^(error|warning):' "$T/err" | sed 's/^error:<source>://')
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
        got=$(grep -aE '^(error|warning):' "$T/err" | sed 's/^warning:<source>://')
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
row N+k 155 "control: \`return no();\` beside a pair with no warning, one name for it, a local and a parameter of a variant's name, a box in one" < "$T/t"

echo
floor=119   # 17 programs on 7 targets
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: \`?\` asks what the called fn returns"
