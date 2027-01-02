#!/bin/sh
# tests/gates/frontend/dead_fn_body_syntax_checked.sh — v6.5.17
#
# EVERY fn body is parsed, whether or not anything calls it.
#
# THE FILED DEFECT (hisab, 2026-08-09). A function that nothing called, AND whose
# name contained no underscore, had its body SKIPPED: pass 2 emitted a 3-byte
# `xor eax,eax; ret` stub and brace-skipped the tokens, so arbitrary garbage inside
# it compiled green and `build` / `lint` / `vet` / `check` all agreed. Both
# conditions were required, and the second is the one that makes this a bug rather
# than a policy: whether your function was syntax-checked depended on a CHARACTER IN
# ITS IDENTIFIER. (The underscore guard was there because `mod_fn` name mangling
# makes the offset-keyed reference bitmap unreliable — a real problem, guarded by a
# proxy that happens to cover snake_case and expose camelCase.)
#
# It was also FORK-DIVERGENT: the skip lived in main.cyr / main_win.cyr /
# main_x86_macho.cyr / main_cx.cyr and never in the three aarch64 drivers, so the
# same source was accepted on x86/PE/Mach-O and REJECTED on aarch64.
#
# WHAT THIS GATE ASSERTS — on the COMPILER'S EXIT CODE, not on stdout text:
#   1. a syntax error in an uncalled underscore-free fn FAILS the build,
#   2. across a spread of name shapes, because the old behaviour was keyed on the
#      name (one name proves nothing — `n` and `len` were already checked by
#      accident, since some stdlib file uses them as locals),
#   3. the underscore and called variants still fail (no regression),
#   4. a CLEAN file with an uncalled underscore-free fn still compiles, so the gate
#      cannot pass by rejecting everything,
#   5. the diagnostic names a line — a bare non-zero exit is not a diagnostic.
#
# MUTATION PROOF: restore the `dce_has_us == 0` + bitmap skip in src/main.cyr and
# case 1 goes RED for gg / victim / abcdefghij / a while the underscore case stays
# green — which is exactly the filed truth table.
# mutant: M-NH1 src/frontend/parse/fn/stub_check.cyr _gk_dup "    if (_unp_hv != 0) {" => "    if (0 == 1) {" -> "NS28 "
# mutant: M-NS1 src/common/util.cyr _unp_syn_say "    if (_unp_syn == 1) { _unp_say(); }" => "" -> "NS21 "
# mutant: M-NS3 src/frontend/parse/stmt.cyr _PARSE_BREAK "        _unp_syn = 1;" => "" -> "NS28 "
# mutant: M-NS4 src/frontend/parse/fn/def.cyr _unp_local "    if (ix < _unp_np) { return 0; }" => "" -> "NSK1 "
# mutant: M-NS5 src/frontend/parse/fn/call_named.cyr _pd_eo "    _unp_syn_say();" => "" -> "NS28 "
# mutant: M-NS6 src/frontend/parse/decl/receive.cyr _dt_rhs_check_t "        if (_dt_chain_m(S, term) == 1) { return _dt_dfr_push(S); }   # 6.7.17: the chain's own error first\n        if (_dt_tlist_m(S, term) == 1) { return _dt_dfr_push(S); }   # 6.7.20: `g<u8>(a)`, the list's own error\n        if (_unp_on == 1) { if (_dt_mlist_m(S, term) == 1) { return 0; } }" => "        if (_dt_tlist_m(S, term) == 1) { return _dt_dfr_push(S); }   # 6.7.20: `g<u8>(a)`, the list's own error\n" -> "NSK3 "
# mutant: M-NS7 src/common/util.cyr _die "    if (_ew_mute == 1 && _ew_hn > 0) { _ew_mute = 0; _ew(_ew_hp, _ew_hn); }" => "" -> "NS27 "
# mutant: M-NS8 src/frontend/parse/fn/def.cyr _fn_b3_stub "_gen_open_at(S, _defstart_ti)" => "_gen_def_open(S, fi)" -> "NSK4 "

set -e
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}

if [ ! -x "$CC" ]; then
    printf "  SKIP: dead-fn-body-syntax-checked — %s not built\n" "$CC"
    exit 77
fi

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: dead_fn_body_syntax_checked: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fail=0

# The body is the filing's verbatim garbage. `$1` is the fn name, `$2` is either
# "call" (main calls it) or "dead" (nothing does).
emit_broken() {
    if [ "$2" = "call" ]; then
        printf 'fn %s() { var x = ; this is not cyrius at all ]] ((\n    return 0; }\nfn main() { return %s(); }\nvar r = main();\n' "$1" "$1" > "$T/p.cyr"
    else
        printf 'fn %s() { var x = ; this is not cyrius at all ]] ((\n    return 0; }\nfn main() { return 0; }\nvar r = main();\n' "$1" > "$T/p.cyr"
    fi
}

compile() {
    # Never merge stderr into the output stream — that produces a "binary" that
    # looks runnable. Separate files, and the exit code is what we judge.
    "$CC" < "$T/p.cyr" > "$T/out.bin" 2> "$T/err.txt" && echo 0 || echo 1
}

echo "axis 1 — a syntax error in an UNCALLED fn fails the build, whatever the name:"
for n in gg victim abcdefghij a broken_fn victim_x; do
    emit_broken "$n" dead
    rc=$(compile)
    if [ "$rc" = 1 ]; then
        echo "  ok: uncalled '$n' rejected (1)"
    else
        echo "  FAIL: uncalled '$n' COMPILED — a body with a syntax error was never parsed"
        fail=$((fail + 1))
    fi
done

echo "axis 2 — the same fn, called, still fails (no regression on the path that always worked):"
for n in gg broken_fn; do
    emit_broken "$n" call
    rc=$(compile)
    if [ "$rc" = 1 ]; then
        echo "  ok: called '$n' rejected (1)"
    else
        echo "  FAIL: called '$n' compiled"
        fail=$((fail + 1))
    fi
done

echo "axis 3 — the diagnostic NAMES the offending line (a bare exit 1 is not a diagnostic):"
emit_broken gg dead
compile > /dev/null
if grep -q "unexpected ';'" "$T/err.txt" 2>/dev/null; then
    echo "  ok: error text present (1)"
else
    echo "  FAIL: no 'unexpected' diagnostic for the uncalled fn"
    head -3 "$T/err.txt" 2>/dev/null || true
    fail=$((fail + 1))
fi
if grep -qE '<source>:[0-9]+:[0-9]+' "$T/err.txt" 2>/dev/null; then
    echo "  ok: line:column cited (1)"
else
    echo "  FAIL: diagnostic carries no line:column"
    head -3 "$T/err.txt" 2>/dev/null || true
    fail=$((fail + 1))
fi

echo "axis 4 — ⭐ ANTI-VACUOUS: a CLEAN file with an uncalled underscore-free fn still builds:"
printf 'fn gg() { var x = 1;\n    return x; }\nfn main() { return 0; }\nvar r = main();\n' > "$T/p.cyr"
rc=$(compile)
if [ "$rc" = 0 ]; then
    echo "  ok: clean dead fn compiles (0)"
else
    echo "  FAIL: a CLEAN uncalled fn was rejected — this gate would pass by rejecting everything"
    head -3 "$T/err.txt" 2>/dev/null || true
    fail=$((fail + 1))
fi

# ── AXIS 5 (6.7.17, the D33 review's finding) — A BODY PASS 2 NEVER PARSES IS READ FOR ITS SYNTAX. A trait default no
# impl inherits (or every impl overrides) and a generic base pass 2 steps — a stub (`p.x` on a T) or a bounded generic
# i64 does not satisfy — that no instance re-parses were never parsed, so `trait T { fn d(self): i64 { return 1 +; } }`
# compiled (rc 0, exit 3). Now each is parsed once after the image is built (`_unp_run`, parse/fn/def.cyr), MUTED
# through `_ew` (diagnostic_writer_census.sh): only a syntax error is said, at its token, in the words a plain dead fn's
# gets; one refuses the build and no image is written. Five legs: the x86_64, PE and Mach-O compilers and the aarch64
# and cx compilers built from this tree. NP1 the filed repro verbatim; NP2 a bounded generic fn, NP3 a bounded generic
# method, NP4 a stub generic, never instantiated; NP5 a default every impl overrides; NP6 axis 1's garbage in a
# default (one line, as in a plain dead fn); NP7 two bodies, each its own line; NP8 / NP9 controls — an instantiated
# generic's and an inherited default's error said ONCE (their parse said it; the read is not run); NP10 --syntax-only;
# NP11 beside another error (said after it). NPV ⭐ ANTI-VACUOUS: never-parsed bodies full of what only an instance can
# judge — `x.show()`, `p.x`, `return &n` from a struct-returning generic, a forward of T into a stub, `Box<T>`,
# `sizeof(T)`, a capturing closure, `for y in x.a..10`, an untyped `self.k` — compile clean and run (exit 3).
# MUTATIONS (2026-10-22, measured): the merged tree's compiler before this (no read) -> RED 27, NP1-NP7, NP10, NP11 on
# the x86_64 / PE / Mach-O legs (rc 0 / the line missing; the a64 / cx compilers are built from this tree); `_unp_run`
# without its mute (`_ew_mute` never set) -> RED 5, NPV on every leg ("a capturing closure needs include .." and the
# other instance-only refusals printed).
LEGS="x86 pe macho"
if "$CC" < src/main_aarch64.cyr > "$T/cc_a64" 2> /dev/null && [ -s "$T/cc_a64" ]; then chmod +x "$T/cc_a64"; LEGS="$LEGS a64"
else echo "  FAIL: src/main_aarch64.cyr did not build"; fail=$((fail + 1)); fi
if "$CC" < src/main_cx.cyr > "$T/cc_cx" 2> /dev/null && [ -s "$T/cc_cx" ]; then chmod +x "$T/cc_cx"; LEGS="$LEGS cx"
else echo "  FAIL: src/main_cx.cyr did not build"; fail=$((fail + 1)); fi
NPN=0
npc() {   # <leg> <src> <out> [cc-arg]: rc in NRC
    NRC=0
    case "$1" in
        x86)   timeout 60 "$CC" ${4:-} < "$2" > "$3" 2> "$3.err" || NRC=$? ;;
        pe)    CYRIUS_TARGET_WIN=1 timeout 60 "$CC" ${4:-} < "$2" > "$3" 2> "$3.err" || NRC=$? ;;
        macho) CYRIUS_MACHO=1 timeout 60 "$CC" ${4:-} < "$2" > "$3" 2> "$3.err" || NRC=$? ;;
        a64)   timeout 60 "$T/cc_a64" ${4:-} < "$2" > "$3" 2> "$3.err" || NRC=$? ;;
        cx)    timeout 60 "$T/cc_cx" ${4:-} < "$2" > "$3" 2> "$3.err" || NRC=$? ;;
    esac
}
np5() {   # <id> <what> <source> <want-lines> [cc-arg]: refused, exactly <want> as its error / warning lines, no image
    printf '%s' "$3" > "$T/$1.cyr"
    printf '%s\n' "$4" > "$T/$1.want"
    for leg in $LEGS; do
        o="$T/$1_$leg"
        npc "$leg" "$T/$1.cyr" "$o" "${5:-}"
        NPN=$((NPN + 1))
        grep -E '^(error|warning)' "$o.err" > "$o.got" || true
        if [ "$NRC" -eq 0 ]; then echo "  FAIL: $1 $leg: $2: rc 0"; fail=$((fail + 1))
        elif ! cmp -s "$o.got" "$T/$1.want"; then echo "  FAIL: $1 $leg: $2: got $(tr '\n' '|' < "$o.got")"; fail=$((fail + 1))
        elif [ -s "$o" ] && [ -z "${5:-}" ]; then echo "  FAIL: $1 $leg: $2: refused, but an image was written"; fail=$((fail + 1))
        else echo "  ok: $1 $leg: $2"; fi
    done
}
npok() {   # <id> <what> <source> <exit>: compiles clean on every leg, runs <exit> on x86_64
    printf '%s' "$3" > "$T/$1.cyr"
    for leg in $LEGS; do
        o="$T/$1_$leg"
        npc "$leg" "$T/$1.cyr" "$o"
        NPN=$((NPN + 1))
        if [ "$NRC" -ne 0 ] || [ ! -s "$o" ] || grep -qE '^(error|warning)' "$o.err"; then
            echo "  FAIL: $1 $leg: $2: rc $NRC: $(grep -E '^(error|warning)' "$o.err" | head -3 | tr '\n' '|')"; fail=$((fail + 1))
        elif [ "$leg" = x86 ]; then
            chmod +x "$o"; x=0; ( ulimit -c 0; timeout 30 "$o" ) > /dev/null 2>&1 || x=$?
            if [ "$x" = "$4" ]; then echo "  ok: $1 $leg: $2 (exit $x)"; else echo "  FAIL: $1 $leg: $2: exit $x, want $4"; fail=$((fail + 1)); fi
        else echo "  ok: $1 $leg: $2"; fi
    done
}
echo "axis 5 — a body pass 2 never parses (an un-inherited trait default, an uninstantiated generic) is read for its syntax:"
MN='fn main(): i64 { return 3; }
var r = main();
syscall(60, r);
'
SH='trait Show { fn s(self): i64; }
'
np5 NP1 "filed: a trait default no impl inherits" "trait T { fn d(self): i64 { return 1 +; } }
$MN" "error:<source>:1:39: unexpected ';'"
np5 NP2 "an uninstantiated bounded generic fn" "${SH}fn gg<T: Show>(x: T): i64 { return 1 +; }
$MN" "error:<source>:2:39: unexpected ';'"
np5 NP3 "an uninstantiated bounded generic method" "${SH}struct Q { k; }
impl Q { fn m<T: Show>(self, v: T): i64 { return 1 +; } }
$MN" "error:<source>:3:53: unexpected ';'"
np5 NP4 "an uncalled stub generic (p.x on a T)" "fn wrap<T>(p: T): i64 { var a = p.x; return 1 +; }
$MN" "error:<source>:1:48: unexpected ';'"
np5 NP5 "a default every impl overrides" "trait T { fn d(self): i64 { return 1 +; } }
struct P { k; }
impl T for P { fn d(self): i64 { return 5; } }
$MN" "error:<source>:1:39: unexpected ';'"
np5 NP6 "axis 1's garbage in a default: one line, as a plain dead fn's" "trait T { fn d(self) { var x = ; this is not cyrius at all ]] ((
    return 0; } }
fn main() { return 0; }
var r = main();
" "error:<source>:1:32: unexpected ';'"
np5 NP7 "two never-parsed bodies: each its own line" "trait T { fn d(self): i64 { return 1 +; } }
${SH}fn gg<T: Show>(x: T): i64 { return 2 *; }
$MN" "error:<source>:1:39: unexpected ';'
error:<source>:3:39: unexpected ';'"
np5 NP8 "control: an instantiated generic's error, once" "${SH}struct P { k; }
impl Show for P { fn s(self): i64 { return self.k; } }
fn gg<T: Show>(x: T): i64 { return x.s() +; }
fn main(): i64 { var p = P { 3 }; return gg(p); }
var r = main();
syscall(60, r);
" "error:<source>:4:43: unexpected ';'"
np5 NP9 "control: an inherited default's error, once" "trait T { fn d(self): i64 { return 1 +; } }
struct P { k; }
impl T for P { }
fn main(): i64 { var p = P { 3 }; return p.d(); }
var r = main();
syscall(60, r);
" "error:<source>:1:39: unexpected ';'"
np5 NP10 "--syntax-only: the filed repro" "trait T { fn d(self): i64 { return 1 +; } }
$MN" "error:<source>:1:39: unexpected ';'" --syntax-only
np5 NP11 "beside another error: said after it" "trait T { fn d(self): i64 { return 1 +; } }
fn main(): i64 { return zz; }
var r = main();
syscall(60, r);
" "error:<source>:2:25: undefined variable 'zz' (missing include or enum?)
error:<source>:1:39: unexpected ';'"
npok NPV "ANTI-VACUOUS: never-parsed bodies only an instance can judge compile clean" 'trait Show { fn show(self): i64; }
struct S8 { a; }
struct Box<T> { v: T; n; }
fn gx<U>(b: U): i64 { return b.x; }
fn g1<T: Show>(x: T): i64 { var c = |k| { return x.show() + k; }; return fncall1(c, 1) + sizeof(T); }
fn g2<T>(x: T): S8 { var n: T = x; return &n; }
fn g3<T>(x: T): i64 { var q: Box<T>; q.n = 1; return gx(x) + q.n; }
fn g4<T>(x: T): i64 { var s = 0; for y in x.a..10 { s = s + y; } return s; }
struct Q { k; }
impl Q { fn m<T: Show>(self, v: T): i64 { return v.show() + self.k; } }
trait Tr { fn d(self): i64 { return self.k + self.other(); } fn e(self): i64 { var p: S8 = self; return p.a; } }
fn main(): i64 { return 3; }
var r = main();
syscall(60, r);
' 3
[ "$NPN" -ge 60 ] || { echo "  FAIL: axis 5 ran $NPN row-legs (floor 60)"; fail=$((fail + 1)); }

# ── AXIS 6 (6.7.17, D110 — an agent default the user reviews at the release) — AN UNDEFINED NAME IN A BODY PASS 2 NEVER
# PARSES IS REFUSED, as a never-called plain fn's is. `fn gg<T: Show>(x: T): i64 { return zz; }` never instantiated
# compiled (rc 0, exit 3); a name undefined there is undefined in every instance (it does not depend on T), so axis 5's
# read says it too — "undefined variable 'zz'", where a plain dead fn says it — not under --syntax-only (lint's names
# are a sibling file's). NU1 the review's repro verbatim; NU2 every undefined-name site (a read, an assignment, a for
# step, `&v`, a `.field` base) — exactly a plain dead fn's lines (NU2p; each column 13 on, the header's length); NU3 an un-inherited trait default, NU4 a bounded
# generic method, NU5 a stub generic, all never parsed; NU6 --syntax-only: no line, rc 0; NU7 ANTI-VACUOUS: every name
# a body declares or reaches (parameters, locals, a closure's, a loop's, a destructure's, a local const, globals,
# consts, enum members) resolves — clean, exit 3. NU8 the boundary (the finish-pass review, 2026-10-22): a global
# declared after the first top-level statement, below the generic, is in scope in the read, as in an instance a call
# below that declaration mints (an instance minted above it, or a plain fn above it, refuses the name) — clean, exit 3.
# MUTATIONS (2026-10-22, measured, every leg built from the mutated tree): the bite before (axis 5's read, names as
# under --syntax-only) -> RED 25, NU1-NU5 on every leg (rc 0); `_unp_names` never set -> RED 25, the same rows.
echo "axis 6 — an undefined name in a body pass 2 never parses is refused, as a never-called plain fn's (D110):"
NUN0=$NPN
np5 NU1 "the review's repro: an uninstantiated bounded generic's zz" "${SH}fn gg<T: Show>(x: T): i64 { return zz; }
$MN" "error:<source>:2:36: undefined variable 'zz' (missing include or enum?)"
NUF='{ var a = zz; yy = 2; for (var i = 0; i < 2; ww = 1) { } var q = &vv; return uu.f + a; }'
np5 NU2p "control: every undefined-name site in a plain dead fn" "fn h(): i64 $NUF
$MN" "error:<source>:1:23: undefined variable 'zz' (missing include or enum?)
error:<source>:1:27: undefined variable 'yy'
error:<source>:1:58: undefined variable 'ww'
error:<source>:1:79: undefined variable 'vv'
error:<source>:1:90: undefined variable 'uu'"
np5 NU2 "... the same sites in an uninstantiated bounded generic: the same lines" "fn h<T: Show>(x: T): i64 $NUF
${SH}$MN" "error:<source>:1:36: undefined variable 'zz' (missing include or enum?)
error:<source>:1:40: undefined variable 'yy'
error:<source>:1:71: undefined variable 'ww'
error:<source>:1:92: undefined variable 'vv'
error:<source>:1:103: undefined variable 'uu'"
np5 NU3 "an un-inherited trait default's zz" "trait T { fn d(self): i64 { return zz; } }
$MN" "error:<source>:1:36: undefined variable 'zz' (missing include or enum?)"
np5 NU4 "an uninstantiated bounded generic method's zz" "${SH}struct Q { k; }
impl Q { fn m<T: Show>(self, v: T): i64 { return zz + self.k; } }
$MN" "error:<source>:3:50: undefined variable 'zz' (missing include or enum?)"
np5 NU5 "an uncalled stub generic's zz" "fn wrap<T>(p: T): i64 { return p.x + zz; }
$MN" "error:<source>:1:38: undefined variable 'zz' (missing include or enum?)"
printf '%s' "${SH}fn gg<T: Show>(x: T): i64 { return zz; }
$MN" > "$T/NU6.cyr"
for leg in $LEGS; do
    npc "$leg" "$T/NU6.cyr" "$T/NU6_$leg" --syntax-only
    NPN=$((NPN + 1))
    if [ "$NRC" -ne 0 ] || grep -qE '^(error|warning)' "$T/NU6_$leg.err"; then
        echo "  FAIL: NU6 $leg: --syntax-only: rc $NRC: $(grep -E '^(error|warning)' "$T/NU6_$leg.err" | tr '\n' '|')"; fail=$((fail + 1))
    else echo "  ok: NU6 $leg: --syntax-only says no name (rc 0)"; fi
done
npok NU7 "ANTI-VACUOUS: every name a never-parsed body reaches resolves" 'include "lib/alloc.cyr"
trait Show { fn s(self): i64; }
enum E { A, B }
const K = 4;
var gl = 5;
fn two(): (i64, i64) { return (1, 2); }
fn gg<T: Show>(x: T, n): i64 {
    var a = n + gl + K + E.B + B;
    var c = |y| { return y + a; };
    for i in 0..n { a = a + i; }
    var p, q = two();
    const L = 2;
    return x.s() + fncall1(c, 1) + p + q + L;
}
trait Tr { fn d(self, k): i64 { var z = k + gl; return self.k + z; } }
fn main(): i64 { return 3; }
var r = main();
syscall(60, r);
' 3
npok NU8 "D110's boundary: a global declared after the first statement, below the generic, is in scope" "${SH}fn gg<T: Show>(x: T): i64 { return LATE; }
${MN}var LATE = 4;
" 3
[ "$((NPN - NUN0))" -ge 45 ] || { echo "  FAIL: axis 6 ran $((NPN - NUN0)) row-legs (floor 45)"; fail=$((fail + 1)); }

# NH (6.8.0, met beside a12): a statement the stub's skip REPORTED is not reported again by the read. The skip reports a
# rebound T-typed name's `x.z` in the parser's words (6.7.17's D1, `_rbs_tok`); the read after the image (`_unp_run`)
# parsed that statement for its syntax and said its error too — `|x| { x.z; return 1; }` in a never-called stub was two
# errors at one token (*.. '.field' assignment ..* and *expected '=', got ';'*), where a called stub's instance says
# the first alone. What the read has in the reported statements is not said (`_gk_dup`). NH1 one error; NH2 another
# statement's syntax error in the same body is still said. Measured: the commit before it -> RED 6: NH1 (two lines),
# NH2 (three) on the x86_64, PE and Mach-O legs (the a64 / cx compilers build from this tree); `# mutant: M-NH1`.
np5 NH1 "a reported statement's syntax is not said again" "fn gg<T>(x: T): i64 { var q = x.z; var f = |x| { x.z; return 1; }; return q; }
$MN" "error:<source>:1:53: no struct type in scope for 'x'; a '.field' assignment needs its struct declaration (missing include?)"
np5 NH2 "another statement's syntax error is still said" "fn gg<T>(x: T): i64 { var q = x.z; var f = |x| { x.z; return 1; }; return 1 +; }
$MN" "error:<source>:1:53: no struct type in scope for 'x'; a '.field' assignment needs its struct declaration (missing include?)
error:<source>:1:78: unexpected ';'"

# NS (6.8.0, met beside a12): a statement refused by its SHAPE is refused in a never-parsed body too. A store after
# parentheses (6.7.14's D24 (a)), a parenthesised destination (6.7.15's D19), a subscript store through a parenthesised
# base (6.7.16's D22) and a call-free field read alone (6.7.15's D60) are refused under --syntax-only — the rules read
# no type — but the read said only ERR's and ERR_EXPECT's lines, so each compiled in a never-called stub (a plain dead
# fn refuses it). `_unp_syn` marks the four reports said (`_unp_syn_say`). NS1-NS4 each once in its words; NS5 a
# rebound name's `(x).a = 1;` (the skip leaves it, `_rbs_pdst`): the store's refusal once; NS6 `(x).a;` on a rebound x:
# the skip's refusal alone, not the read's D60 line. Measured: the commit before it -> RED 15: NS1-NS5
# on the x86_64, PE and Mach-O legs (rc 0; the a64 / cx compilers build from this tree); `# mutant: M-NS1`.
NSH='struct P1 { a: i64; }
'
np5 NS1 "a store after parentheses (D24 (a))" "${NSH}fn gg<T>(x: T): i64 { var q = x.a; var s = P1 { 1 }; (s).a = 1; return q; }
$MN" "error:<source>:2:57: cannot assign to a field after parentheses - write the store without them (\`s.a = v\`)"
np5 NS2 "a parenthesised destination (D19)" "${NSH}fn gg<T>(x: T): i64 { var q = x.a; var n = 1; (n) = 7; return q; }
$MN" "error:<source>:2:47: an assignment's destination is not parenthesised - write \`n = 7\`"
np5 NS3 "a subscript store through a parenthesised base (D22)" "${NSH}fn gg<T>(x: T): i64 { var q = x.a; var pn: *i64 = &q; (pn)[0] = 1; return q; }
$MN" "error:<source>:2:55: a subscript's base is a name, a *T field or a call returning *T - name the pointer first (var q: *T = ..; q[i])"
np5 NS4 "a call-free field read alone (D60)" "${NSH}fn gg<T>(x: T): i64 { var q = x.a; var s = P1 { 1 }; (s).a; return q; }
$MN" "error:<source>:2:58: the field read 'a' is discarded - a statement is an assignment or a call"
np5 NS5 "a rebound name's (x).a = 1;: the store's refusal once" "${NSH}fn gg<T>(x: T): i64 { var q = x.a; var f = |x| { (x).a = 1; return 1; }; return q; }
$MN" "error:<source>:2:53: cannot assign to a field after parentheses - write the store without them (\`s.a = v\`)"
np5 NS6 "a rebound name's (x).a;: the skip's refusal alone" "${NSH}fn gg<T>(x: T): i64 { var q = x.a; var f = |x| { (x).a; return 1; }; return q; }
$MN" "error:<source>:2:55: no struct type in scope for 'x'; a '.field' access needs its struct declaration (missing include?)"
# NS7-NS26 (6.8.0, the typing review): the siblings of NS1-NS4, the same root cause — the read says only the reports
# marked `_unp_syn` — each refused under --syntax-only and in a plain dead fn but compiled in a never-called stub:
# break / continue outside a loop and out of a defer body, a destructure with no call or whose call goes on, a typed or
# defaulted closure parameter, an if expression with no else, and the subscript family (the review's `bb[0][1] = 2;`):
# an untyped or bare body-local, a second [..], `a[i].x`, `&a[i]`, a parenthesised base, a float index, `&s.f`, a
# closure parameter's subscript, a u128 element. A body-local's is said (`_unp_local`), a parameter's is not: `h: *T`
# is untyped in the read, typed in every instance (NSK1). NS26 an un-inherited trait default, one error per statement.
# NSK2: the valid shapes beside them still compile. Measured: 7a6ed4384 -> RED 60: NS7-NS26 (rc 0) on the x86_64, PE and
# Mach-O legs (the a64 / cx compilers build from this tree);
# `# mutant:` M-NS3 / M-NS4 / M-NS5.
NSH2='struct P1 { a: i64; }
fn two(): (i64, i64) { return (1, 2); }
'
np5 NS7 "break outside a loop" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; break; return q; }
$MN" "error:<source>:3:43: break outside a loop or switch"
np5 NS8 "continue outside a loop" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; continue; return q; }
$MN" "error:<source>:3:46: continue outside a loop"
np5 NS9 "break out of a defer body" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; defer { break; } return q; }
$MN" "error:<source>:3:51: break cannot leave a defer body"
np5 NS10 "continue out of a defer body" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; defer { continue; } return q; }
$MN" "error:<source>:3:54: continue cannot leave a defer body"
np5 NS11 "a destructure with no call" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var a, b = 5; return q; }
$MN" "error:<source>:3:47: multi-value destructure needs a call on the right-hand side"
np5 NS12 "a destructure whose call goes on" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var a, b = two() + 1; return q; }
$MN" "error:<source>:3:47: multi-value destructure needs a call on the right-hand side"
np5 NS13 "a typed closure parameter" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var f = |a: i64| a; return q; }
$MN" "error:<source>:3:46: a closure's parameters are untyped — drop \`: T\`"
np5 NS14 "a defaulted closure parameter" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var f = |a = 1| a; return q; }
$MN" "error:<source>:3:47: a closure's parameters take no defaults"
np5 NS15 "an if expression with no else" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var e = 1; e = if (e) { 1 }; return q; }
$MN" "error:<source>:3:63: an if expression needs an else - its value must come from every path"
np5 NS16 "the review's bb[0][1] = 2; on an untyped body-local" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var bb = 1; bb[0][1] = 2; return q; }
$MN" "error:<source>:3:50: cannot subscript 'bb': it is not a typed array, a *T or a slice local - declare \`var a: T[N]\` or \`p: *T\` (T an integer, f64, f32 or bool), or load / store at an explicit byte offset"
np5 NS17 "a bare array's subscript" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var bb[8]; var y = bb[0]; return q; }
$MN" "error:<source>:3:57: cannot subscript 'bb': a bare \`var a[N]\` states no element width - declare \`var a: T[N]\` (T an integer, f64, f32 or bool), or load / store at an explicit byte offset"
np5 NS18 "a second [..]" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var bb: i64[4]; var y = bb[0][1]; return q; }
$MN" "error:<source>:3:65: a subscript's result is an element, not an array - a second [..] is not supported"
np5 NS19 "a field of an element" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var bb: i64[4]; var y = bb[0].a; return q; }
$MN" "error:<source>:3:65: a subscript's result is an element, not a struct - it has no field or method"
np5 NS20 "&a[i]" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var bb: i64[4]; var y = &bb[0]; return q; }
$MN" "error:<source>:3:63: &a[i] is not supported - write &a + i * sizeof(T) (or p + i)"
np5 NS21 "a subscript of a parenthesised value" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var y = (q + 1)[0]; return q; }
$MN" "error:<source>:3:51: a subscript's base is a name, a *T field or a call returning *T - name the pointer first (var q: *T = ..; q[i])"
np5 NS22 "a float index" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var bb: i64[4]; var y = bb[1.5]; return q; }
$MN" "error:<source>:3:63: a subscript's index is an integer, and this one is an f64 - convert it, \`f64_to(x)\`"
np5 NS23 "the address of a field" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var s = P1 { 1 }; var y = &s.a; return q; }
$MN" "error:<source>:3:64: the address of a field is not taken - write \`&s + offsetof(P1, a)\`"
np5 NS24 "a closure parameter's subscript" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var f = |a| a[0]; return q; }
$MN" "error:<source>:3:49: cannot subscript 'a': it is not a typed array, a *T or a slice local - declare \`var a: T[N]\` or \`p: *T\` (T an integer, f64, f32 or bool), or load / store at an explicit byte offset"
np5 NS25 "a u128 element" "${NSH2}fn gg<T>(x: T): i64 { var q = x.a; var bb: u128[2]; var y = bb[0]; return q; }
$MN" "error:<source>:3:63: cannot subscript 'bb': a u128 element does not fit one register - use load64/store64 on its two halves"
np5 NS26 "an un-inherited trait default: one error per statement" "trait Tr { fn d(self): i64 { var bb = 1; bb[0] = 2; break; return 1; } }
$MN" "error:<source>:1:44: cannot subscript 'bb': it is not a typed array, a *T or a slice local - declare \`var a: T[N]\` or \`p: *T\` (T an integer, f64, f32 or bool), or load / store at an explicit byte offset
error:<source>:1:60: break outside a loop or switch"
npok NSK1 "a *T parameter's subscript is no refusal in the read (untyped there)" "${NSH2}fn gg<T>(h: *T): i64 { var y = h[0]; h[1] = 2; var p: *T = h; var z = p[0]; var w: T[4]; w[0] = 1; var f = || h[0]; var g = |a| { var c: *i64 = a; return c[0]; }; return h.a; }
$MN" 3
npok NSK2 "a loop's break / continue, an if with an else, a destructure of a call, an untyped closure" "${NSH2}fn ff<T>(x: T): i64 { var q = x.a; var e = 1; while (e) { e = 0; break; } for (var i = 0; i < 2; i = i + 1) { continue; } e = if (e) { 1 } else { 2 }; var a, b = two(); var k = |m| m; return q; }
$MN" 3
# NSK3 (6.8.1, met beside D4): `var a, b = p.mm<T>(t);` in a never-called stub was "multi-value destructure needs a call on
# the right-hand side" (6.8.0's NS11 / NS12 said it in the read, where no parameter has a type, so `p.mm<..>(` was no
# generic method's call), while the same body called compiles. Every spelling: a destructure, an assignment, a for step,
# parentheses, a method on a field; the read says nothing about a right-hand side ending in `.m<..>(..)`
# (`_dt_mlist_m`). Measured: e88d88b2a -> RED 3 (x86_64, PE, Mach-O; the a64 / cx compilers build from this tree);
# `# mutant: M-NS6`.
npok NSK3 "a destructure of a generic method's explicit call" "struct Mx { q; }
fn Mx_mm<T>(self: Mx, t: T): (i64, i64) { return (1, 2); }
struct Mw { p: Mx; }
fn gg<T>(p: Mx, w: Mw, t: T): i64 { var q = t.a; var a, b = p.mm<T>(t); a, b = p.mm<i64>(1); var c, d = ((w.p.mm<T>(t))); for (var i = 0; i < 1; a, b = p.mm<T>(t)) { break; } return q + a + b + c + d; }
$MN" 3
# NSK4 (6.8.1, met beside D4): the first of two definitions was read with the last one's parameter names (*undefined
# variable 'p'*), so a valid pair was refused. Its own error is still said. Measured: e88d88b2a -> RED 3; `# mutant: M-NS8`.
np5 NSK4 "the first of two definitions is read with its own parameters" "fn hh<T>(p: *T): i64 { var q: T = *p; return q.x + zz; }
fn hh<U>(r: *U): i64 { var q: U = *r; return q.x; }
$MN" "warning:<source>:2:1: duplicate fn 'hh' (last definition wins; first defined in <source>)
error:<source>:1:52: undefined variable 'zz' (missing include or enum?)"
# NS27 (6.8.1, met beside D4): a body nested past the 256 levels ended the compile at exit 1 with nothing on stderr: the
# refusal was written inside the muted read. It is the plain fn's now, at its column. Measured: e88d88b2a -> RED 3;
# `# mutant: M-NS7`.
np5 NS27 "a body nested past 256 levels says why" "fn gg<T>(x: T): i64 { var q = x.a; $(awk 'BEGIN { for (i = 0; i < 260; i++) printf "if (1) { " }')$(awk 'BEGIN { for (i = 0; i < 260; i++) printf "} " }') return q; }
$MN" "error:<source>:1:2308: nesting too deep (over 256 levels — truncated or hostile source)"
# NS28 (6.8.1, D4): with no room in the struct table for the body check's own structs, a never-called body is read
# for its syntax alone, as NS1-NS26's were in 6.8.0: a shape's refusal is said all the same, and nothing more
# in a statement the skip reported. The program has every struct that the table holds, a number the compiler gives
# (CYRIUS_STATS=1): 1,010 written here left room from 6.8.9 on, where the table holds 2,047, and the row read nothing of
# this. `# mutant:` M-NS3 / M-NS5 / M-NH1. CHANGELOG [6.8.9]
SMAX=$(printf 'syscall(60, 0);\n' | CYRIUS_STATS=1 timeout 60 "$CC" 2>&1 > /dev/null | sed -n 's|^ *structs: *[0-9]* / \([0-9][0-9]*\)$|\1|p') || true
[ "${SMAX:-0}" -ge 1000 ] || { echo "  FAIL: NS28: the compiler does not say how many structs it holds: '$SMAX'"; fail=$((fail + 1)); SMAX=1000; }
np5 NS28 "a full struct table: a shape's refusal is said" "$(awk -v n="$SMAX" 'BEGIN { for (i = 0; i < n; i++) printf "struct S%d { a; } ", i }')
fn gg<T>(x: T): i64 { var q = x.a; var h = |x| { (x).a; return 1; }; if (q) { break; } var f = |a: i64| a; return q; }
$MN" "error:<source>:2:55: no struct type in scope for 'x'; a '.field' access needs its struct declaration (missing include?)
error:<source>:2:86: break outside a loop or switch
error:<source>:2:98: a closure's parameters are untyped — drop \`: T\`"

if [ "$fail" != 0 ]; then
    echo "FAIL: dead-fn-body-syntax-checked — $fail assertion(s) failed"
    exit 1
fi
echo "PASS: dead-fn-body-syntax-checked — every fn body is parsed, name-independent"
exit 0
