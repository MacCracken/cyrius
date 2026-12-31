#!/bin/sh
# Gate: a `: stack` enum's value, a tag and a payload, returned from an `async fn` is refused by name at the `return`
# (6.8.4; a22, an AGENT DEFAULT that completes the user's D25 of 6.7.11 and D24 of 6.7.13; async_multi_value_return_refused.sh).
#
# THE DEFECT. A Future carries one i64. `return Ok(x);` writes two words, and the Future kept the tag: with
# `async fn d(a, b) { if (b == 0) { return Err(7); } return Ok(a / b); }` the reported program printed `0 1`, the 5 and
# the 7 were gone, and nothing was said, on every target. `return (a, b);`, `ret2(a, b)` and a forwarded call of two
# values were refused since 6.7.11 and 6.7.13; the enum's constructor, and a call that gives its value, were not asked.
#
# `var v = d(10, 0)?;` in such a body did the same: the error path of `?` returns the call's two words.
#
# THE FIX. `_ret_mv_fwd` (src/frontend/parse/fn/call_agg.cyr) asks the call for the pair flag, which every other pair
# check reads, and PARSE_RETURN refuses it in the same words once the value is parsed. `_async_q_pair` refuses the `?`.
#
# ROWS (each on every target this box can run, and compiled for the two Macs). In a program below, `#R` marks a line whose
# `return` must be refused and `#Q` one whose `?` must be, once, naming the `async fn` on that line; no other line may be,
# and no warning is printed.
#   V  the reported program, its two returns with their columns
#   C  the constructors: Ok, Err, Some, Left, a program's own, in parentheses
#   F  a forwarded call: undeclared, `: Result`, `: Option`, `: Tagged`, defined below, a method, a chain's method, a trait's
#      default, a dyn global's member, a generic (inferred, explicit, a pair at this binding alone), a library helper, a
#      callee written `&f`. F6 (6.8.8): the `async fn` opens the file, so no body before it has asked which fns give a pair
#   B  a coroutine (not on cx, which has none), a loop, a switch, a match arm, a fn with a `defer`, a declared return type
#   Q  `?` on a call that gives such a value: in an expression, as a statement, in a condition, after an await
#   O  one mistake is one error: the value's own error, the return type's, a caller that keeps the Future
#   N  the fn is named as its source spells it: below a `mod`, and in a bool `async fn`'s refusals
#   K  what still compiles, with its value: a constructor without a payload, a pointer to a record, a value stored
#      through a parameter, both halves bound and one returned, a callee held in a variable, a closure's own return, a
#      callee written `&f` that gives one word
#
# mutant: enum_not_asked src/frontend/parse/fn/call_agg.cyr _ret_mv_fwd "    if (asy == 1) { if (_ret_stk_pair(S, fi) == 1) { return st + k; } }\n" => "" -> "V1 "
# mutant: callee_of_callptr_unknown src/frontend/parse/fn/call_agg.cyr _ret_mv_fwd "        if (ic >= 0) { fi = ic; }\n" => "        if (_icall_open_at(S, st + k) >= 0) { fi = 0 - 1; }\n" -> "F5 "
# mutant: callee_of_part_of_the_value src/frontend/parse/fn/call_agg.cyr _ret_ic_fn "    if (TOKTYP(S, e + k) != 5) { return 0 - 1; }\n" => "" -> "K6 "
# mutant: flags_not_ready src/frontend/parse/fn/call_agg.cyr _ret_stk_pair "    _ensure_pair_flags(S);\n" => "" -> "F6 "
# mutant: refused_before_the_value src/frontend/parse/fn/ret.cyr PARSE_RETURN "    if (_err_n == en) {" => "    if (1 == 1) {" -> "O1 "
# mutant: ret2_before_its_arguments src/frontend/parse/expr/intrin.cyr PARSE_SIMD_EXT "if (_err_n == r2en) { _refuse_async_mv_body(S, r2ti, 2); }" => "_refuse_async_mv_body(S, r2ti, 2);" -> "O6 "
# mutant: constructor_is_a_pair src/frontend/parse/pair_scan.cyr _tok_async_fn "    if (TOKTYP(S, i - 1) != 134) { return 0; }\n    return 1;" => "    return 0;" -> "O3 "
# mutant: question_mark_not_asked src/frontend/parse/expr/term.cyr _term_q "        _async_q_pair(S, GTI(S) - 1);" => "" -> "Q1 "
# mutant: question_mark_statement src/frontend/parse/stmt.cyr _stmt_qmark "            _async_q_pair(S, GTI(S) - 1);" => "" -> "Q2 "
# mutant: question_mark_of_any_fn src/frontend/parse/fn/call_agg.cyr _async_q_pair "    if (_fn_async_impl(S, _cur_fn_ix) == 0) { return 0; }\n" => "" -> "K5 "
# mutant: question_mark_beside_an_error src/frontend/parse/fn/call_agg.cyr _async_q_pair "    if (_err_n != _flt_en) { return 0; }\n" => "" -> "O4 "
# mutant: question_mark_in_a_defer src/frontend/parse/fn/call_agg.cyr _async_q_pair "    if (_in_defer == 1) { return 0; }\n" => "" -> "O7 "
# mutant: return_in_a_defer src/frontend/parse/fn/call_agg.cyr _refuse_async_mv_body "    if (_in_defer == 1) { return 0; }\n" => "" -> "O8 "
# mutant: named_as_the_table_does src/frontend/parse/fn/call_agg.cyr _async_name "_mod_site_name(S, noff)" => "noff" -> "N1 "
# mutant: named_with_its_impl src/frontend/parse/fn/call_args.cyr _cur_fn_src "if (_fn_async_impl(S, fi) == 1) {" => "if (0 == 1) {" -> "N2 "
# mutant: question_mark_uncounted src/frontend/parse/fn/call_agg.cyr _async_q_pair "    _err_n = _err_n + 1;\n" => "" -> "O5 "
set -u
G=async_stack_enum_return_refused
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "${T:?}"' EXIT
ulimit -c 0 2>/dev/null || true
mkdir -p "$T/cc" "$T/w"
cp -R "$ROOT/lib" "$T/w/lib" || { echo "FAIL: $G: no copy of lib/"; exit 1; }
cd "$T/w" || exit 1

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
done
M2="returns 2 values, and a Future carries one i64 - return a pointer to a struct holding them"
MQ="and a Future carries one i64 - bind both: \`var tag, val = f();\`"

# emit <driver>: p.cyr compiled into p.bin, its error and warning lines into got; rc is the compiler's
emit() {
    rc=0
    CYRIUS_ASYNC=1 timeout 60 "$T/cc/$1.emit" < p.cyr > p.bin 2> err || rc=$?
    grep -aE '^(error|warning):' err > got || true
}
# refused <id> <what> [the backend to leave out]: p.cyr from stdin; its `#R` and `#Q` lines are refused and
# nothing else is said
refused() {
    { printf '%b' "$H"; cat; printf '%b' "fn main(): i64 { alloc_init(); return 0; }\n$R"; } > p.cyr
    awk -v m="$M2" -v q="$MQ" '/#[RQ]$/ { n = $0; sub(/^.*async fn /, "", n); sub(/\(.*$/, "", n)
        if ($0 ~ /#R$/) { print FNR ": `async fn " n "` " m } else { print FNR ": `?` returns 2 values from `async fn " n "`, " q } }' p.cyr > want
    if [ ! -s want ]; then bad "$1: $2: no line of the program is marked"; return 0; fi
    for d in $LEGS; do
        [ "$(drv "$d" backend)" = "${3:--}" ] && continue
        leg=$(drv "$d" label)
        emit "$d"
        sed -E 's/^error:<source>:([0-9]+):[0-9]+: /\1: /' got > said
        if [ "$rc" = 1 ] && [ ! -s p.bin ] && cmp -s want said; then ok "$1 ($leg): $2: refused ($(wc -l < want | tr -d ' '))"
        else bad "$1 ($leg): $2: rc $rc: $(diff want said | head -3 | tr '\n' ' ' | cut -c1-300)"; fi
    done
}
# said <id> <what> <the errors, one text per line> : p.cyr from stdin; those errors in that order, and nothing else
said() {
    { printf '%b' "$H"; cat; } > p.cyr
    printf '%b' "$3" > want
    for d in $LEGS; do
        leg=$(drv "$d" label)
        emit "$d"
        n=0; miss=""
        while IFS= read -r w; do
            n=$((n + 1))
            sed -n "${n}p" got | grep -qF -- "$w" || miss="$miss $n"
        done < want
        if [ "$rc" = 1 ] && [ ! -s p.bin ] && [ -z "$miss" ] && [ "$(wc -l < got)" = "$(wc -l < want)" ]; then ok "$1 ($leg): $2"
        else bad "$1 ($leg): $2: rc $rc, line(s)$miss: $(head -3 got | tr '\n' ' ' | cut -c1-300)"; fi
    done
}
# runs <id> <what> <exit status> [the backend to leave out]: p.cyr from stdin, silent
runs() {
    { printf '%b' "$H"; cat; printf '%b' "$R"; } > p.cyr
    for d in $LEGS; do
        [ "$(drv "$d" backend)" = "${4:--}" ] && continue
        leg=$(drv "$d" label)
        emit "$d"
        if [ "$rc" != 0 ] || [ ! -s p.bin ]; then bad "$1 ($leg): $2: does not compile, rc $rc: $(head -1 got | cut -c1-200)"; continue; fi
        if [ -s got ]; then bad "$1 ($leg): $2: said: $(head -1 got | cut -c1-200)"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/w/p.bin" > out 2>&1 < /dev/null || x=$?
        rm -f p.bin.exe
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
    done
}
H='include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/fmt.cyr"\ninclude "lib/vec.cyr"\ninclude "lib/fnptr.cyr"\ninclude "lib/tagged.cyr"\ninclude "lib/async.cyr"\nfn np(): i64 { return 0; }\nfn d(a, b) { if (b == 0) { return Err(7); } return Ok(a / b); }\n'
R='syscall(60, main());\n'

echo "V. the reported program"
h=$H; H=""
said V1 "the reported program, its two returns" ":8:41: \`async fn d\` $M2\n:8:58: \`async fn d\` $M2\n" <<'EOP'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/syscalls.cyr"
include "lib/tagged.cyr"
include "lib/async.cyr"
async fn d(a, b) { if (b == 0) { return Err(7); } return Ok(a / b); }
fn main(): i64 {
    alloc_init();
    var r = await d(10, 2);
    fmt_int(r);
    syscall(SYS_WRITE, 1, " ", 1);
    r = await d(10, 0);
    fmt_int(r);
    syscall(SYS_WRITE, 1, "\n", 1);
    return 0;
}
syscall(60, main());
EOP
H=$h

echo "C. the constructors"
refused C1 "Ok, Err, Some, Left, a program's own, in parentheses" <<'EOP'
enum U: stack { N0(); V1(x); W1(y); }
async fn g1(a) { return Ok(a); }   #R
async fn g2(a) { return Err(a); }   #R
async fn g3(a) { return Some(a); }   #R
async fn g4(a) { return Left(a); }   #R
async fn g5(a) { return V1(a); }   #R
async fn g6(a) { return W1(a + 1); }   #R
async fn g7(a) { return (Ok(a)); }   #R
async fn g8(a) { return ((V1(a))); }   #R
EOP

echo "F. a forwarded call"
refused F1 "a fn: undeclared, each declared type, lib/result.cyr's ok_via, the call in parentheses" <<'EOP'
fn dr(b): Result { return Ok(b); }
fn dq(b): Option { if (b) { return Some(b); } return None(); }
fn dt(b): Tagged { return Err(b); }
fn dw(b) { return dr(b); }
async fn g1(a) { return d(a, 2); }   #R
async fn g2(a) { return dr(a); }   #R
async fn g3(a) { return dq(a); }   #R
async fn g4(a) { return dt(a); }   #R
async fn g5(a) { return dw(a); }   #R
async fn g6(a) { return ok_via(0, a); }   #R
async fn g7(a) { return ((dr(a))); }   #R
EOP
refused F2 "a fn below the async fn, of the enum above it" <<'EOP'
enum U: stack { N0(); V1(x); }
async fn g1(a) { return below(a); }   #R
fn below(b) { return below2(b); }
fn below2(b) { return V1(b); }
EOP
refused F3 "a method: of a local, a global, a field, a call's result, a trait's default, and through a dyn global" <<'EOP'
struct Pt { x; }
struct W { p: Pt; n; }
trait Dv { fn half(self): Result { return Ok(1); } }
impl Pt { fn div(self, b) { return d(self.x, b); } }
impl Dv for Pt { }
var gp: Pt = Pt { 10 };
fn at(): *Pt { return &gp; }
async fn g1(a) { var p = Pt { a }; return p.div(2); }   #R
async fn g2(a) { return gp.div(a); }   #R
async fn g3(a) { var w: W; w.p.x = a; return w.p.div(2); }   #R
async fn g4(a) { return at().div(a); }   #R
async fn g5(a) { return gp.half(); }   #R
var ge: dyn Dv = &gp;
async fn g6(a) { return ge.half(); }   #R
async fn g7(a) { return (ge.half()); }   #R
EOP
refused F4 "a generic: inferred, explicit, a method, and one that is a pair at this binding alone" <<'EOP'
struct Pt { x; }
struct Qt { x; }
impl Pt { fn div(self, b) { return d(self.x, b); } fn gm<T>(self, b: T): Result { return Ok(b); } }
impl Qt { fn div(self, b) { return self.x / b; } }
fn gn<T>(a: T): Result { return Ok(a); }
fn gf<T>(p: T, b) { return p.div(b); }
async fn g1(a) { return gn(a); }   #R
async fn g2(a) { return gn<i64>(a); }   #R
async fn g3(a) { var p = Pt { a }; return p.gm(a); }   #R
async fn g4(a) { var p = Pt { a }; return p.gm<i64>(a); }   #R
async fn g5(a) { var p = Pt { a }; return gf(p, 2); }   #R
async fn one(a) { var q = Qt { a }; return gf(q, 2); }
EOP
refused F5 "a callee written &f: through callptr and fncallN, in parentheses, a generic, and a chain on its result" <<'EOP'
struct Pt { x; }
impl Pt { fn div(self, b) { return d(self.x, b); } }
var gp: Pt = Pt { 10 };
fn at(): *Pt { return &gp; }
fn gn<T>(a: T): Result { return Ok(a); }
async fn g1(a) { return callptr(&d, a, 0); }   #R
async fn g2(a) { return fncall2(&d, a, 0); }   #R
async fn g3(a) { return (callptr(&d, a, 0)); }   #R
async fn g4(a) { return ((fncall2((&d), a, 0))); }   #R
async fn g5(a) { return callptr(&gn, a); }   #R
async fn g6(a) { return callptr(&at).div(a); }   #R
async fn g7(a) { return fncall0(&at).div(a); }   #R
EOP
h=$H; H=""
refused F6 "an async fn that opens the file, its callee, the enum and the library below it" <<'EOP'
async fn g1(a) { return below(a); }   #R
fn below(b) { return below2(b); }
fn below2(b) { return V1(b); }
enum U: stack { N0(); V1(x); }
include "lib/alloc.cyr"
include "lib/async.cyr"
EOP
H=$h

echo "B. where the return stands"
refused B1 "a coroutine, before its await and after it" cx <<'EOP'
async fn g1(a) { if (a == 0) { return Err(1); } var s = await np(); return a; }   #R
async fn g2(a) { var s = await np(); return Ok(a + s); }   #R
async fn g3(a) { var s = await np(); return d(a, s); }   #R
EOP
refused B2 "a loop, a switch, a match arm, a fn with a defer" <<'EOP'
var GD = 0;
async fn g1(a) { while (a > 0) { if (a == 3) { return d(a, 1); } a = a - 1; } return 0; }   #R
async fn g2(a) { switch (a) { case 1: return Ok(1); default: return 0; } return 0; }   #R
async fn g3(a) { match a { 1 => { return Some(a); } _ => { GD = 1; } } return 0; }   #R
async fn g4(a) { defer { GD = GD + 1; } return Ok(a); }   #R
EOP
refused B3 "a declared return type: Result, i64, f64, a pointer, a struct of 8 bytes" <<'EOP'
struct P1 { a; }
struct P3 { a; b; c; }
async fn g1(a): Result { return Ok(a); }   #R
async fn g2(a): i64 { return Ok(a); }   #R
async fn g3(a): f64 { return Ok(a); }   #R
async fn g4(a): *P3 { return Ok(a); }   #R
async fn g5(a): P1 { return Ok(a); }   #R
EOP

echo "Q. the error path of a ?"
refused Q1 "in an expression: a fn, a method, a generic, an operand, a callee written &f, a return, a condition" <<'EOP'
struct Pt { x; }
impl Pt { fn div(self, b) { return d(self.x, b); } }
fn gn<T>(a: T): Result { return Ok(a); }
async fn g1(a) { var v = d(a, 2)?; return v; }   #Q
async fn g2(a) { var p = Pt { a }; var v = 1; v = p.div(2)?; return v; }   #Q
async fn g3(a) { return 1 + gn(a)?; }   #Q
async fn g4(a) { return -d(a, 2)?; }   #Q
async fn g5(a) { var v = callptr(&d, a, 2)?; return v; }   #Q
async fn g6(a) { return (d(a, 2))?; }   #Q
async fn g7(a) { if (d(a, 2)? == 4) { return 1; } return 0; }   #Q
async fn g8(a) { while (d(a, 2)? > 4) { a = a - 1; } return a; }   #Q
EOP
refused Q2 "a statement: a fn, a method, a generic, a callee written &f" <<'EOP'
struct Pt { x; }
impl Pt { fn div(self, b) { return d(self.x, b); } }
fn gn<T>(a: T): Result { return Ok(a); }
async fn g1(a) { d(a, 2)?; return 1; }   #Q
async fn g2(a) { var p = Pt { a }; p.div(2)?; return 1; }   #Q
async fn g3(a) { gn<i64>(a)?; return 1; }   #Q
async fn g4(a) { fncall2(&d, a, 2)?; return 1; }   #Q
EOP
refused Q3 "a coroutine, before its await and after it" cx <<'EOP'
async fn g1(a) { var v = d(a, 2)?; var s = await np(); return v + s; }   #Q
async fn g2(a) { var s = await np(); d(a, s)?; return a; }   #Q
EOP

echo "O. one mistake is one error"
said O1 "the value's own error comes alone, of an \`(a, b)\` and its forward too" "undefined variable 'zz'\nundefined variable 'yy'\n'Ok' expects 1 argument, got 2\nundefined variable 'xx'\nundefined variable 'ww'\nundefined variable 'vv'\n" <<'EOP'
fn mv(a) { return (a, 2); }
async fn g1(a) { return Ok(zz); }
async fn g2(a) { return d(a, yy); }
async fn g3(a) { return Ok(a, 2); }
async fn g4(a) { return mv(xx); }
async fn g5(a) { return (ww, 1); }
async fn g6(a) { return callptr(&mv, vv); }
fn main(): i64 { return 0; }
syscall(60, main());
EOP
said O2 "a struct and a vector return are refused as before, at the declaration and at the return" "\`async fn g1\` returns a struct by value\nstruct-return fn: return must be a local\n\`async fn g2\` returns a value-form vector\na vector-returning fn carries its result\n" <<'EOP'
struct P3 { a; b; c; }
async fn g1(a): P3 { return Ok(a); }
async fn g2(a): f64v2 { return Ok(a); }
fn main(): i64 { return 0; }
syscall(60, main());
EOP
said O3 "a caller that keeps the Future says nothing of its own" "\`async fn g1\` $M2\n" <<'EOP'
async fn g1(a) { if (a > 0) { return Ok(a); } return 0; }
fn main(): i64 { alloc_init(); var f = g1(3); f = g1(4); return await f; }
syscall(60, main());
EOP

said O4 "a \`?\` beside an error of its statement's own is silent" "undefined variable 'zz'\n" <<'EOP'
async fn g1(a) { var v = d(zz, 2)?; return v; }
fn main(): i64 { return 0; }
syscall(60, main());
EOP
said O5 "a \`?\` in a returned variant's payload, and two in one statement, are one error each" ":11:35: \`?\` returns 2 values from \`async fn g1\`, $MQ\n:12:33: \`?\` returns 2 values from \`async fn g2\`, $MQ\n" <<'EOP'
async fn g1(a) { return Ok(d(a, 2)?); }
async fn g2(a) { var v = d(a, 2)? + d(a, 3)?; return v; }
fn main(): i64 { return 0; }
syscall(60, main());
EOP
said O6 "a \`ret2\` beside its arguments' own error is silent" "undefined variable 'zz'\nundefined variable 'yy'\n" <<'EOP'
async fn g1(a) { ret2(zz, 1); }
async fn g2(a) { return ret2(a, yy); }
fn main(): i64 { return 0; }
syscall(60, main());
EOP
D="return inside a defer body (a defer block cannot leave its function)"
said O7 "a \`?\` in a defer block is the block's error alone" ":11:44: $D\n:12:36: $D\n:13:46: $D\n" <<'EOP'
async fn g1(a) { defer { var v = d(a, 1)?; } return a; }
async fn g2(a) { defer { d(a, 1)?; } return a; }
async fn g3(a) { defer { callptr(&d, a, 1)?; } return a; }
fn main(): i64 { return 0; }
syscall(60, main());
EOP
said O8 "a two-value return in a defer block is the block's error alone" "$D\n$D\n$D\n$D\n$D\n" <<'EOP'
fn mv(a) { return (a, 2); }
async fn g1(a) { defer { return Ok(a); } return a; }
async fn g2(a) { defer { return (a, 1); } return a; }
async fn g3(a) { defer { return mv(a); } return a; }
async fn g4(a) { defer { return callptr(&d, a, 1); } return a; }
async fn g5(a) { defer { ret2(a, 1); } return a; }
fn main(): i64 { return 0; }
syscall(60, main());
EOP
said O9 "an if value that gives one is refused at its branch, in the words it has in every fn" ":11:34: a \`: stack\` enum returns two values — bind both\n:12:35: a \`: stack\` enum returns two values — bind both\n" <<'EOP'
async fn g1(a) { return if (a) { Ok(a) } else { Err(1) }; }
async fn g2(a) { return (if (a) { d(a, 1) } else { 0 }); }
fn main(): i64 { return 0; }
syscall(60, main());
EOP

echo "N. the fn as its source spells it"
said N1 "below a \`mod\`, in the return's refusal, the \`?\`'s, a declared tuple's, a struct's and a vector's" "\`async fn g1\` $M2\n\`?\` returns 2 values from \`async fn g2\`, $MQ\n\`async fn g3\` $M2\n\`async fn g4\` returns a struct by value\n\`async fn g5\` returns a value-form vector\n" <<'EOP'
struct P3 { a; b; c; }
mod mm;
async fn g1(a) { return d(a, 1); }
async fn g2(a) { var v = d(a, 1)?; return v; }
async fn g3(a): (i64, i64) { return (a, 1); }
async fn g4(a): P3 { var p = P3 { a, 2, 3 }; return p; }
async fn g5(p: *f64v2): f64v2 { var v = *p; return v; }
EOP
NB="bool from bool fn"
said N2 "a bool \`async fn\`, below a \`mod\` too" "$NB 'g1'\nfrom bool fn 'g2'\nin bool fn 'g3' returns 0\n$NB 'g4'\n" <<'EOP'
async fn g1(a): bool { return a; }
async fn g2(a): bool { return Ok(a); }
async fn g3(a): bool { return; }
mod mm;
async fn g4(a): bool { return a; }
EOP

echo "K. what still compiles"
runs K1 "a constructor without a payload: None(), None, a program's own, a call that gives one" 31 <<'EOP'
enum U: stack { V1(x); N0(); N1(); }
fn nul(b): Option { return None(); }
async fn g1(a) { if (a) { return N1(); } return N0(); }
async fn g2(a) { return None(); }
async fn g3(a): Option { return None; }
async fn g4(a) { return nul(a); }
fn main(): i64 {
    alloc_init();
    return (await g1(1) == N1) + (await g1(0) == N0) * 2 + (await g2(0) == None) * 4 + (await g3(0) == None) * 8 + (await g4(0) == None) * 16;
}
EOP
runs K2 "what to write instead: a pointer to a record, a value stored through a parameter" 57 <<'EOP'
struct Res { tag; val; }
async fn g1(a, b) {
    var r: Res = alloc(sizeof(Res));
    var t, v = d(a, b);
    r.tag = t;
    r.val = v;
    return r;
}
async fn g2(a, b, out: *i64) { var t, v = d(a, b); *out = v; return t; }
fn main(): i64 {
    alloc_init();
    var ok: Res = await g1(10, 2);
    var er: Res = await g1(10, 0);
    if (ok.tag != 0) { return 1; }
    if (er.tag != 1) { return 2; }
    var w: i64 = 0;
    if (await g2(10, 0, &w) != 1) { return 3; }
    if (w != er.val) { return 4; }
    return ok.val * 10 + er.val;
}
EOP
runs K3 "one value of a pair, a boxed constructor, a callee held in a variable, a closure's own return" 63 <<'EOP'
enum Bx { Q1(x, y); Q2(z); }
async fn g1(a) { var t, v = d(a, 2); return v; }
async fn g2(a) { return is_ok(d(a, 2)); }
async fn g3(a) { return Q1(a, 9); }
async fn g4(a) { var fp = &d; return callptr(fp, a, 0); }
async fn g5(a) { var c = |x| { return Ok(x); }; var e = |x| Ok(x + 1); var t, v = fncall1(c, a); var u, w = fncall1(e, a); return v + w; }
fn fw(a) { return Ok(a); }
fn main(): i64 {
    alloc_init();
    var t, v = fw(6);
    return (await g1(10) == 5) + (await g2(10) == 1) * 2 + (load64(await g3(4) + 16) == 9) * 4 + (await g4(10) == 1) * 8 + (await g5(4) == 9) * 16 + (t == 0 && v == 6) * 32;
}
EOP
runs K5 "a \`?\` that returns no pair from the Future: a plain fn's, a closure's, a boxed value's" 31 <<'EOP'
enum Bx { Q1(x); Q2(z); }
fn bx(a) { if (a == 0) { return Q2(8); } return Q1(a); }
fn plain(a): Result { var v = d(a, 2)?; d(v, 1)?; return Ok(v + 1); }
async fn kb(a) { return bx(a); }
async fn g1(a) { var t, v = plain(a); return v; }
async fn g2(a) { var c = |x| { var q = d(x, 2)?; return Ok(q); }; var t, v = fncall1(c, a); return v; }
async fn g3(a) { var v = bx(a)?; return v; }
fn g4(a) { var v = (await kb(a))?; return v; }
fn main(): i64 {
    alloc_init();
    return (await g1(8) == 5) + (await g2(8) == 4) * 2 + (await g3(6) == 6) * 4 + (load64(await g3(0) + 8) == 8) * 8 + (g4(3) == 3) * 16;
}
EOP
runs K6 "a callee written &f that gives one word: a fn's, a constructor's without a payload, a method on its result, a test of the tag, one bound first" 63 <<'EOP'
struct Pt { x; }
impl Pt { fn twice(self) { return self.x * 2; } }
var gp: Pt = Pt { 10 };
fn at(): *Pt { return &gp; }
fn one(a) { return a + 1; }
fn nul(a): Option { return None(); }
async fn g1(a) { return callptr(&one, a); }
async fn g2(a) { return (fncall1(&one, a)); }
async fn g3(a) { return callptr(&nul, a); }
async fn g4(a) { return callptr(&d, a, 0) == 1; }
async fn g5(a) { return fncall0(&at).twice(); }
async fn g6(a) { var v = callptr(&one, a); return v; }
fn main(): i64 {
    alloc_init();
    return (await g1(4) == 5) + (await g2(6) == 7) * 2 + (await g3(0) == None) * 4 + (await g4(3) == 1) * 8 + (await g5(0) == 20) * 16 + (await g6(1) == 2) * 32;
}
EOP
runs K4 "a coroutine that binds both and returns one, and one that forwards a Future" 42 cx <<'EOP'
async fn g1(a, b) { var s = await np(); var t, v = d(a, b + s); if (t != 0) { return 0 - v; } return v; }
async fn g2(a) { return g1(a, 0); }
fn main(): i64 { alloc_init(); var f = g1(98, 2); var x = await f; x = await f; var h = await g2(5); var y = await h; y = await h; return x + y; }
EOP

if [ "$GATE_ROWS" -lt 200 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 200)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: an \`async fn\` that returns a \`: stack\` enum's value, tag and payload, is refused at the return and at the \`?\`; one word is not"
