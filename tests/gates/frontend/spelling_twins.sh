#!/bin/sh
# tests/gates/frontend/spelling_twins.sh — 6.8.7
#
# A VALUE IS TYPED THE SAME HOWEVER IT IS WRITTEN. A receiver, a list of type arguments or a call among the arguments is typed
# before it is parsed, by a reader that walks its tokens. Each reader knew some spellings; one it did not know was "a word", with
# no message, or refused (docs/development/issues/archived/2026-12-29-a-receiver-a-branch-or-a-type-list-that-one-reader-does-
# not-know.md, groups C and D).
#
# ROWS: each program as it was filed, its exit status, on every target this box runs what it writes
#   C1  an untyped `var` of a `: f64` method on `(l)`: an integer before, exit 0 with a warning
#   C1+ ... and not filed: at top level, a receiver that is a generic's or a known callee's pointer, `callptr(&f)` of an f64
#   C2  a multi-value method with its list on `(*pp)` in a generic: refused before, *multi-value destructure needs a call ..*
#   C2+ ... and not filed: no call of the generic at all; a method behind a call's result
#   C3  a forwarder of a `: stack` pair below its caller, on `(*gpf())`: SIGSEGV before
#   C3+ ... and not filed: on a pointer plus or minus n that is no bare name, on `*pp` where pp is one, through `callptr(&f)`
#   D4  a dereferenced call with a block closure among its arguments: refused before, *a field is read only from a struct value ..*
#   D4+ ... and not filed: `o.s = (*mk(..));`, which stored the address with no message, and an element of a literal
#
# Each spelling beside its plain one, at top level, in a fn, in a closure and in a generic, on real machines too:
# tests/tcyr/crossos/spelling_twins.tcyr. D3, two files: row T of struct_named_cstring.sh.
#
# mutant: receiver_in_parentheses_unread src/frontend/parse/decl/field.cyr _var_rhs_mch2 "    elif (TOKTYP(S, ti) == 10 || TOKTYP(S, ti) == 137) { k = _mch_hend(S, ti); }" => "" -> "C1 (x86"
# mutant: zone_wrap_unread src/frontend/parse/decl/handle.cyr _gzf_res "        return _gzf_chain(S, b, _ie_pe);" => "        return 0;" -> "C1+a (x86"
# mutant: zone_head_unread src/frontend/parse/decl/handle.cyr _gz_unary "    if (t != 10 && _tok_callee(S, b) == 0) { return 0; }" => "    if (t != 2) { return 0; }" -> "C1+b (x86"
# mutant: zone_pointer_head_unread src/frontend/parse/decl/handle.cyr _gz_chain "        if (t <= 0) { t = _hl_psid(S, b + 1, i - 1); k = 6; }\n" => "" -> "C1+c (x86"
# mutant: zone_generic_pointer_unread src/frontend/parse/decl/handle.cyr _gz_chain "            t = _hl_pchain(S, b, c + 1);" => "            t = _hl_fn_psid(FINDFN(S, TOKVAL(S, b)));" -> "C1+d (x86"
# mutant: zone_callee_chain_unread src/frontend/parse/decl/handle.cyr _gzf_res "        if (_mchain_at(S, _call_close(S, ko) + 1) == 1) { return _gzf_chain(S, b, e); }" => "" -> "C1+e (x86"
# mutant: zone_callptr_unnoted src/frontend/parse/decl/handle.cyr _gzf_reg " && _tok_callee(S, ti) == 0" => " && t != 2" -> "C1+f (x86"
# mutant: type_list_hides_the_method src/frontend/parse/decl/receive.cyr _dt_chain_m "    var m = _tcb_group(S, i - 1);" => "    var m = _tok_open_back(S, i - 1) - 1;" -> "C2 (x86"
# mutant: closure_ends_the_operand src/frontend/parse/decl/handle.cyr _hl_dx_end "        elif (t == 5) { if (b <= 0) { return 0 - 1; } }" => "        elif (t == 5) { return 0 - 1; }" -> "D4 (x86"
# mutant: closure_ends_the_element src/frontend/parse/decl/struct_lit.cyr _slit_eend "        elif (t == 5) { if (b <= 0) { return 0 - 1; } }" => "        elif (t == 5) { return 0 - 1; }" -> "D4+b (x86"
# mutant: dereferenced_receiver_unread src/frontend/parse/decl/vector.cyr _tok_mch_whead "            if (t <= 0) { t = _gu_okc(_tok_ta_arg(S, a, ti, b + 1, 1)); }   # `(*gpf()).m(..)`, `(*o.p)`, `(*(&g))`\n" => "" -> "C3 (x86"
# mutant: operand_is_a_name src/frontend/parse/pair_scan.cyr _tok_ta_arith "    return _tok_ta_opnd(S, a, i, b, e);" => "    return 0;" -> "C3+a (x86"
# mutant: operand_chain_unread src/frontend/parse/pair_scan.cyr _tok_ta_opnd "        if (_acv_is == 1) { return _gu_okc(r); }\n" => "" -> "C3+a (x86"
# mutant: operand_ends_at_a_parenthesis src/frontend/parse/decl/vector.cyr _acv_walk "    if (ptr >= 3) { return t == 6 || t == 7 || t == 113 || t == 116; }\n" => "" -> "C3+a2 (x86"
# mutant: value_leaf_is_a_pointer src/frontend/parse/decl/vector.cyr _acv_bind "if (ptr == 3) { r = _acv_pleaf(S); }" => "if (ptr == 3) { r = 0; }" -> "C3+a (x86"
# mutant: known_callee_unread src/frontend/parse/pair_scan.cyr _tok_ta_pcall "        if (_hl_icp == 1) { return t; }\n" => "" -> "C3+b (x86"
# mutant: known_callee_of_two_stars_unread src/frontend/parse/pair_scan.cyr _tpl_call "        return _gu_okc(_ic_pp_deep(S, _fn_ret_ps(kf), d));\n" => "        return 0;\n" -> "C3+c2 (x86"
# mutant: double_pointer_operand_is_a_name src/frontend/parse/pair_scan.cyr _tok_pp_arith "    return _tok_pp_opnd(S, a, i, b, e, d);" => "    return 0;" -> "C3+c (x86"
# mutant: address_of_a_pointer_unread src/frontend/parse/pair_scan.cyr _tok_pp_opnd "        return _tpl_name(S, a, i, TOKVAL(S, b + 1), 1, d);" => "        return 0;" -> "C3+d (x86"
set -u
G=spelling_twins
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

# ── the filed programs, each with the rest of its class behind it ──
row C1 3 "var x = (l).f(5);" <<'P'
struct S { a: i64; b: i64; }
impl S { fn f(self, k: i64): f64 { return 1.5; } }
fn m(): i64 { var l = S { 1, 2 }; var x = (l).f(5); return f64_to(x * 2.0); }
syscall(60, m());
P
zone() {   # <id> <the initializer of x> <what m returns of x>: 3
    cat > "$T/zone" <<P
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct S { a: i64; b: i64; }
struct Q { v: i64; }
impl S { fn f(self, k: i64): f64 { return 1.5; } fn q(self, k: i64): Q { var r = Q { k - 2 }; return r; } }
var g: S = S { 1, 2 };
var gp: *S = &g;
fn gpf(): *S { return &g; }
fn id<T>(p: *T): *T { return p; }
fn mf(): f64 { return 1.5; }
var x = $2;
fn m(): i64 { return $3; }
syscall(60, m());
P
    row "$1" 3 "at top level, var x = $2;" < "$T/zone"
}
zone C1+a "(g).f(5)" "f64_to(x * 2.0)"
zone C1+b "(g).q(5)" "x.v"
zone C1+c "(gp + 0).q(5)" "x.v"
zone C1+d "id(&g).f(5)" "f64_to(x * 2.0)"
zone C1+e "fncall0(&gpf).f(5)" "f64_to(x * 2.0)"
zone C1+f "callptr(&mf)" "f64_to(x * 2.0)"
row C2 15 "var a, b = (*pp).m<i64>(5); in a generic" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<A>(self, x: A): (i64, i64) { return (1, x); } }
fn g<T>(pp: **T): i64 { var a, b = (*pp).m<i64>(5); return a * 10 + b; }
fn m(): i64 { var l = S { 1, 2 }; var p: *S = &l; return g(&p); }
syscall(60, m());
P
row C2+a 15 "... in one that nothing calls" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<A>(self, x: A): (i64, i64) { return (1, x); } }
fn g<T>(pp: **T): i64 { var a, b = (*pp).m<i64>(5); return a * 10 + b; }
fn m(): i64 { var l = S { 1, 2 }; var p: *S = &l; var a, b = (*(&p)).m<i64>(5); return a * 10 + b; }
syscall(60, m());
P
row C2+b 15 "var a, b = id<T>(p).m<U>(u); in a generic" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<A>(self, x: A): (i64, i64) { return (1, x); } }
fn id<T>(p: *T): *T { return p; }
fn g<T, U>(p: *T, u: U): i64 { var a, b = id<T>(p).m<U>(u); return a * 10 + b; }
fn m(): i64 { var l = S { 1, 2 }; return g(&l, 5); }
syscall(60, m());
P
row C3 4 "return (*gpf()).rg(3); below its caller" <<'P'
enum R: stack { OK(v); ER(e); }
struct S { a: i64; b: i64; }
struct O { k: i64; }
impl S { fn rg<V>(self, x: V): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
impl O { fn rg<V>(self, x: V): i64 { return x; } }
var g: S = S { 1, 2 };
fn gpf(): *S { return &g; }
fn q() { var v = fw()?; return OK(v); }
fn fw() { return (*gpf()).rg(3); }
fn m(): i64 { var t, v = q(); return t * 100 + v; }
syscall(60, m());
P

# ── the rest of C3: one forwarder a line, each below q ──
fwd() {   # <id> <what> <the receiver>
    cat > "$T/fwd" <<P
enum R: stack { OK(v); ER(e); }
struct S { a: i64; b: i64; }
struct O { k: i64; p: *S; pp: **S; }
impl S { fn rg<V>(self, x: V): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
impl O {
    fn rg<V>(self, x: V): i64 { return x; }
    fn mp(self): *S { return self.p; }
    fn mpp(self): **S { return self.pp; }
    fn fw(self) { return $3.rg(3); }
}
var g: S = S { 1, 2 };
var gp: *S = &g;
var o: O = O { 1, 0, 0 };
fn gpf(): *S { return &g; }
fn gppf(): **S { return &gp; }
fn q() { var v = f()?; return OK(v); }
fn f() { return o.fw(); }
fn m(): i64 { o.p = &g; o.pp = &gp; var t, v = q(); return t * 100 + v; }
syscall(60, m());
P
    row "$1" 4 "$2" < "$T/fwd"
}
fwd C3+a "((0 + self.mp()) - 0)" "((0 + self.mp()) - 0)"
fwd C3+a2 "(self.p + 0)" "(self.p + 0)"
fwd C3+b "(callptr(&gpf) + 0)" "(callptr(&gpf) + 0)"
fwd C3+c "(*(self.mpp() + 0))" "(*(self.mpp() + 0))"
fwd C3+c2 "(*callptr(&gppf))" "(*callptr(&gppf))"
fwd C3+d "(*(&gp) + 0)" "(*(&gp) + 0)"

row D4 6 "(*mkpq(ap(|d| { gn = 2; return 4; }, 1))).b" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct P { a: i64; b: i64; }
var gg: P = P { 5, 6 };
var gn = 0;
fn mkpq(k: i64): *P { return &gg; }
fn ap(c, k: i64): i64 { return fncall1(c, k); }
fn m(): i64 { return (*mkpq(ap(|d| { gn = 2; return 4; }, 1))).b; }
alloc_init();
syscall(60, m());
P
for x in 'D4+a|var o = W { 1, gg }; o.s.b = 1; o.s = (*mkpq(ap(|d| { gn = 2; return 4; }, 1))); return o.s.b;' \
         'D4+b|var o = W { 1, *mkpq(ap(|d| { gn = 2; return 4; }, 1)) }; return o.s.b;'; do
    cat > "$T/clo" <<P
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
struct P { a: i64; b: i64; }
struct W { n: i64; s: P; }
var gg: P = P { 5, 6 };
var gn = 0;
fn mkpq(k: i64): *P { return &gg; }
fn ap(c, k: i64): i64 { return fncall1(c, k); }
fn m(): i64 { ${x#*|} }
alloc_init();
syscall(60, m());
P
    row "${x%%|*}" 6 "${x#*|}" < "$T/clo"
done

echo
floor=140   # 20 programs on 7 targets
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a value is typed the same however it is written"
