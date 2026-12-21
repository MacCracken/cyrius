#!/bin/sh
# Gate: a `.field` on a CALL RESULT is refused by name wherever it cannot be compiled (6.6.12, R3).
#
# 6.6.12 made `f(mk(p).n)`, `var r = mkp(3).y;` and `mk(p).v.x + 1` compile inside a fn: the
# result lands in a frame temp and the field is loaded from it (`_call_field`,
# src/frontend/parse/expr/postfix.cyr). The acceptance rows live in
# tests/tcyr/crossos/generic_struct_inference.tcyr (CF). This gate pins the other half, the
# shapes that must NOT compile, each on its MESSAGE and on no binary being written, so a row
# cannot pass on an unrelated syntax error (every one of these was "expected ';', got '.'" or
# "expected ')', got '.'" on 6.6.11, which this gate would report as not refused):
#
#   T1-T5  AT TOP LEVEL there is no frame to hold the result, for any return class: a register
#          pair (`var G = mkpt(3).y;`), rax (`1 + mk8(2).a`), the retptr (`plus1(mk3(1).a);`),
#          the leading declaration block (`var G = mk3(2).b;` before the first statement) and a
#          struct-typed initialiser (`var G: Pt = mkpt(1).x;`). T3-T5 must be the ONLY error: on
#          6.6.11 T4 and T5 were refused too, but by the call itself, followed by the syntax error.
#   T6/T7  a METHOD on the result at top level — as a bare statement (`mk8(2).bump();`) and as
#          an initialiser (`var G = mk8(2).bump();`) — is refused once: the method's `(..)` is
#          skipped with the refused call, not reported again as "expected ';', got '('". T6 is
#          also the statement position itself, which PARSE_STMT sent to PARSE_FNCALL, so the `.`
#          was "expected ';', got '.'" (the 6.6.12 review find, `_stmt_call_field`).
#   A1     `mk8(1).a = 5;` in a fn: a field of a temporary is not an lvalue — named, exactly once.
#   N1     the callee returns no struct (`plain(3).y`): named, not a syntax error.
#   M1/M2  a struct-typed field of the result into a destination of a DIFFERENT struct type: a
#          `var q: Pt` declaration and a by-value `ptv(p: Pt)` argument, refused by name like the
#          named-receiver forms `var q: Pt = b.q` / `ptv(b.q)`.
#   R1/R2  `return mk3(1).a;` from a `: P3` fn and `return mkpt(1).x;` from a `: Pt` fn get the
#          struct-return diagnostic, not a syntax error (the whole-call return paths now step
#          aside for a call followed by `.field`).
#   S1/S2  --syntax-only (the `cyrius lint` pre-pass): a field of a call to a fn it cannot
#          resolve is NOT a syntax error (S1), and the call's arguments are still parsed, so a
#          grammar error inside them is still reported (S2).
#   G1/G2  (R2) an EXPLICIT generic call as a bare statement at top level, struct-returning (6.7.15: G1 names
#          the instance as the source spells it, `mkg<i32>` — it printed `mkg$i32`; C4 / C6-C8 the method `B.mk`,
#          not `B_mk` — issues/archived/2026-10-17-struct-receive-and-return-refusals-name-method-result-by-mangled-name.md)
#          (`mkg<i32>(1);`, `mkg<i32>(1).a;`), is refused by name exactly as `mk3(1);` is — it was
#          "expected '=', got '<'" plus two follow-on errors on 6.6.11.
#   G3     (R2) `mu<i32>(3);` on a `#must_use` generic warns that the result is discarded, as the
#          `IDENT (` statement does — and still compiles.
#   C1-C3  (6.6.17) a chain on a METHOD's result (`p.bump().sum()`; acceptance rows in
#          tests/tcyr/crossos/method_chain.tcyr): at top level, as an initialiser (C1) and as a
#          bare statement (C2), refused once with the rest of the chain skipped; in a fn, on a
#          method that returns no struct (C3), named. On 6.6.16 all three were "expected ';' /
#          ')', got '.'".
#   C4-C10 (6.7.14, issues/archived/2026-10-16-toplevel-method-chain-over-16b-refused-twice.md) a chain on a
#          result OVER 16 B at top level is refused ONCE: the call's own `_sc_pre` refuses it, and
#          `_method_chain` said it again (two errors for `b0.mk().b`, two columns apart). C4 the filed
#          repro verbatim (one error per line: the method on line 6, the free call on line 7); C5 a dyn
#          method; C6 a 9-16 B method (control: `_sc_pre` records it without a temp, the chain refuses
#          once); C7 `.tot()` on the result; C8 the statement form; C9 / C10 a known `&f` callee
#          (`fncall1(&mk3, 5).b`, `callptr(&mk3, 5).tot()`: D16's rows, whose own skip in `_icall_chain`
#          is now `_method_chain`'s).
#   L1-L9  (6.7.16) the rest of a REFUSED value's chain is stepped whole, a method's explicit list `.m<..>(..)`
#          too, so the refusal is the one error: a top-level struct result (`mk().mm<f64>(2.5)` and past a field
#          L1 / L2, `_call_field`; a method's L3 and a generic method's L4, `_method_chain` -> `_mchain_skip`), a
#          result with no struct in a fn (L5 a free call, L6 a method), a stray tuple literal (L7 `.m(3)`, L8
#          `.mm<f64>(2.5)`, L9 `.a[0]`, `_tup_lit_stray`). Each added "undefined variable 'f64'" / "expected ';',
#          got '>'" / "expected ';', got '('" / "cannot subscript field 'a'" (the chain skips stepped `.name` and
#          `(..)` but no list; `_tup_lit_stray` `.name` alone) — met in the review of 6.7.16's s16b lane.
#   N2/N3  (6.7.16) a method's result with no struct is named as the source spells it, `'P.sc'` (it printed the fn
#          table's `P_sc`), and a multi-value one's hint spells the call as written, `var t: (i64, i64) =
#          w.p.m2(..);` (it printed `P_m2(..)`) — `_call_fld_err` / `_mret_fld_err`, met with L6.
#   N4/N5  (6.7.16) an instance minted inside a statement already in error leaves its panic latch set: the inner
#          `gsz(q)` / `gsz(w.p)` cleared it (PARSE_FN_DEF, for the instance's own body) and the statement reported
#          again, "cannot take a field of the result of 'P.idv'" (or "binds 2 names, but 'P.idv' returns 1 value")
#          after the destructure's refusal (`_inst_relatch`, met with the review's inferred-step probes). 6.7.16's
#          rows spelled the inner call `q.idv(q)` / `w.p.idv(q)`, which bound the outer V i64 then; since 6.7.17 (the
#          user's D2, 2026-10-22) a generic method's struct result binds as a free call's, so those statements are
#          valid destructures: N4c / N5c compile and run (34). 6.7.17 (issues/2026-10-21-refused-source-cascades-or-names-
#          the-wrong-error.md, row 3): a chain ending in a method call reports its own error, not the destructure's
#          (`_dt_dfr_push`), so N4 / N5 are the chain's one error; N4o / N5o (`.. + 1`: the destructure's refusal
#          latched before the instance) keep `_inst_relatch` covered.
#
# MUTATION LEDGER (6.6.12, scratch trees, each rebuilt with the one change):
#   base 6.6.11 build/cycc                                  -> RED, 14 of 15 (S2 was already right)
#   `_call_field` without its top-level refusal             -> RED T1..T5 (a binary is emitted)
#   `_call_field` returning 0 for an unresolved callee      -> RED S1
#     under --syntax-only
#   `_call_field` skipping (not parsing) the arguments      -> RED S2
#     under --syntax-only
#   `_return_struct_call` without its `_call_dotted`        -> RED R1 (the syntax error)
#     step-aside
#   `_pair_ret_call_ok` without it                          -> RED R2 — and SILENT: the pair
#     return took `mkpt(1)` whole and a binary was emitted
#   `_refuse_toplevel_pair_init` without it                 -> RED T5 (two errors)
#   no `_stmt_call_field` call in PARSE_STMT (src/frontend/ -> RED T6, A1 ("expected ';', got '.'")
#     parse/stmt.cyr)
#   `_call_field`'s refusal not skipping a method's `(..)`   -> RED T6, T7 (two errors)
#   no `_stmt_explicit_generic` call in PARSE_STMT          -> RED G1, G2, G3
#   `_stmt_explicit_generic` without `_must_use_warn`       -> RED G3
#   real tree                                               -> GREEN
# 6.7.14 (C4-C10):
#   `_method_chain`'s top-level arm without its `_ret_agg_class` test (the tree before, less
#     `_icall_chain`'s own skip)                            -> RED C4 C5 C7 C8 C9 C10 (two errors); C6 green
# 6.7.16 (L1-L9):
#   the tree before (b140b51a9: `_mchain_skip` no list, `_call_field` / `_tup_lit_stray` stepping `.name` and one
#     `(..)`)                                               -> RED 9: L1-L9 (2 or 3 error lines each)
#   the tree before the method's name (f04b87953)           -> RED 2: N2 (`P_sc`), N3 (`P_m2`, `P_m2(..)`); and
#                                                              tuple_checked R15c, struct_value_codegen MP4 / MP5
#   the tree before `_inst_relatch` (be2efe073)             -> RED 2: N4, N5 (2 error lines each)
# 6.7.17 (2026-10-22, a scratch copy of src/ with the one change, its 2-stage cycc as CYCC):
#   `_inst_relatch` a no-op                                 -> RED 2: N4, N5 (2 error lines each); 6.7.17: N4o, N5o
#   the tree before D2 (3e8756f2a)                          -> RED 2: N4c, N5c (refused "multi-value destructure
#                                                              needs a call on the right-hand side")
#
# Exit 77 = could not run (the SKIP protocol): no compiler, or no scratch directory.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: compiler $CC missing"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: mktemp -d failed"; exit 77; }
trap 'rm -rf "$D"' EXIT

MT="returns a struct by value, and a struct result needs storage in a fn's frame"
pass=0; fail=0

# $1 label  $2 expected message  $3 source  [$4 compiler flag]  [$5 "one" = exactly one error line]
refuse() {
    printf '%s' "$3" > "$D/r.cyr"
    rc=0
    if [ -n "${4:-}" ]; then
        cat "$D/r.cyr" | "$CC" "$4" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    else
        cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    fi
    if ! grep -q -- "$2" "$D/r.err" 2>/dev/null; then
        printf '  FAIL: %-6s not refused (rc=%s, first line: %s)\n' \
            "$1" "$rc" "$(grep -v '^note' "$D/r.err" 2>/dev/null | head -1 || echo '(no output)')"
        fail=$((fail+1)); return
    fi
    if [ -s "$D/r.bin" ]; then
        printf '  FAIL: %-6s reported but still emitted a binary\n' "$1"; fail=$((fail+1)); return
    fi
    if [ "${5:-}" = "one" ]; then
        n=$(grep -c '^error:' "$D/r.err" || true)
        if [ "$n" != "1" ]; then
            printf '  FAIL: %-6s %s error lines, want exactly 1\n' "$1" "$n"; fail=$((fail+1)); return
        fi
    fi
    printf '  ok(refused): %s\n' "$1"; pass=$((pass+1))
}

T='struct P8 { a: i32; b: i8; }
struct Pt { x; y; }
struct P3 { a; b; c; }
struct Q8 { z; }
struct BQ { q: Q8; k; w; }
fn mk8(a): P8 { var p: P8; p.a = a; p.b = 1; return p; }
fn mkpt(a): Pt { var p: Pt; p.x = a; p.y = 5; return p; }
fn mk3(a): P3 { var r: P3; r.a = a; r.b = a + 1; r.c = a + 2; return r; }
fn mkbq(a): BQ { var b: BQ; b.q.z = a; b.k = 1; b.w = 2; return b; }
fn plus1(a): i64 { return a + 1; }
fn plain(a): i64 { return a; }
fn ptv(p: Pt): i64 { return p.x; }
fn P8_bump(self: P8): i64 { return self.a; }
fn mkg<T>(a: T): P3 { var r: P3; r.a = a; r.b = 1; r.c = 2; return r; }
'

echo "top level — no frame for the result:"
refuse T1 "'mkpt' $MT" "${T}var r = 0; syscall(60, r);
var G = mkpt(3).y;
"
refuse T2 "'mk8' $MT" "${T}var r = 0; syscall(60, r);
var H = 1 + mk8(2).a;
"
refuse T3 "'mk3' $MT" "${T}var r = 0;
plus1(mk3(1).a);
syscall(60, r);
" "" one
refuse T4 "'mk3' $MT" "${T}var G = mk3(2).b;
fn main(): i64 { return G; }
var r = main(); syscall(60, r);
" "" one
refuse T5 "'mkpt' $MT" "${T}var G: Pt = mkpt(1).x;
var r = 0; syscall(60, r);
" "" one

refuse T6 "'mk8' $MT" "${T}var r = 0;
mk8(2).bump();
syscall(60, r);
" "" one
refuse T7 "'mk8' $MT" "${T}var G = mk8(2).bump();
var r = 0; syscall(60, r);
" "" one

echo "top level — an explicit generic call as a bare statement (R2):"
refuse G1 "'mkg<i32>' $MT" "${T}var r = 0;
mkg<i32>(1);
syscall(60, r);
" "" one
refuse G2 "'mkg' $MT" "${T}var r = 0;
mkg<i32>(1).a;
syscall(60, r);
" "" one
printf '%s' "${T}#must_use
fn mu<T>(x: T): T { return x; }
fn m(): i64 { mu<i32>(3); return 0; }
var r = m(); syscall(60, r);
" > "$D/g3.cyr"
rc=0; cat "$D/g3.cyr" | "$CC" > "$D/g3.bin" 2>"$D/g3.err" || rc=$?
if [ "$rc" = 0 ] && grep -q "^warning:<source>:17:17: #must_use result of 'mu' is discarded" "$D/g3.err"; then
    printf '  ok(warned): G3\n'; pass=$((pass+1))
else
    printf '  FAIL: G3     no #must_use warning on `mu<i32>(3);` (rc=%s, first line: %s)\n' "$rc" "$(head -1 "$D/g3.err")"
    fail=$((fail+1))
fi

echo "a chain on a method's result (6.6.17):"
refuse C1 "'Pt_two' $MT" "${T}fn Pt_two(self: Pt): Pt { return mkpt(2); }
fn Pt_sx(self: Pt): i64 { return self.x; }
var gp = Pt { 1, 2 };
var G = gp.two().sx();
var r = 0; syscall(60, r);
" "" one
refuse C2 "'Pt_two' $MT" "${T}fn Pt_two(self: Pt): Pt { return mkpt(2); }
fn Pt_sx(self: Pt): i64 { return self.x; }
var gp = Pt { 1, 2 };
var r = 0;
gp.two().two().sx();
syscall(60, r);
" "" one
refuse C3 "cannot take a field of the result of 'Pt_sx': it does not return a struct" "${T}fn Pt_sx(self: Pt): i64 { return self.x; }
fn m(): i64 { var p = Pt { 1, 2 }; return p.sx().y; }
var r = m(); syscall(60, r);
" "" one

echo "a chain on a result over 16 B at top level, refused once (6.7.14):"
printf '%s' 'struct P3 { a; b; c; }
struct B { k; }
impl B { fn mk(self): P3 { var r: P3 = P3 { 1, 2, 3 }; return r; } }
fn mk3(a): P3 { var r: P3 = P3 { a, a + 1, a + 2 }; return r; }
var b0: B = B { 1 };
var g = b0.mk().b;
var h = mk3(5).b;
syscall(60, g + h);
' > "$D/c4.cyr"
rc=0; cat "$D/c4.cyr" | "$CC" > "$D/c4.bin" 2>"$D/c4.err" || rc=$?
n=$(grep -c '^error:' "$D/c4.err" || true)
n6=$(grep -c "^error:<source>:6:[0-9]*: 'B\\.mk' $MT" "$D/c4.err" || true)
n7=$(grep -c "^error:<source>:7:[0-9]*: 'mk3' $MT" "$D/c4.err" || true)
if [ "$rc" != 0 ] && [ ! -s "$D/c4.bin" ] && [ "$n" = 2 ] && [ "$n6" = 1 ] && [ "$n7" = 1 ]; then
    printf '  ok(refused): C4 (the filed repro: one error per line)
'; pass=$((pass+1))
else
    printf '  FAIL: C4     rc=%s, %s error lines (line 6: %s, line 7: %s), want 2 (1 + 1)
' "$rc" "$n" "$n6" "$n7"
    fail=$((fail+1))
fi
refuse C5 "'dyn Mk.mk' $MT" 'struct P3 { a; b; c; }
struct B { k; }
trait Mk { fn mk(self): P3; }
impl Mk for B { fn mk(self): P3 { var r: P3 = P3 { 1, 2, 3 }; return r; } }
var b0: B = B { 1 };
var d: dyn Mk = &b0;
var g = d.mk().b;
syscall(60, g);
' "" one
refuse C6 "'B\\.mk' $MT" 'struct P2 { a; b; }
struct B { k; }
impl B { fn mk(self): P2 { var r: P2 = P2 { 1, 2 }; return r; } }
var b0: B = B { 1 };
var g = b0.mk().b;
syscall(60, g);
' "" one
refuse C7 "'B\\.mk' $MT" 'struct P3 { a; b; c; }
struct B { k; }
impl B { fn mk(self): P3 { var r: P3 = P3 { 1, 2, 3 }; return r; } }
impl P3 { fn tot(self): i64 { return self.a + self.b + self.c; } }
var b0: B = B { 1 };
var g = b0.mk().tot();
syscall(60, g);
' "" one
refuse C8 "'B\\.mk' $MT" 'struct P3 { a; b; c; }
struct B { k; }
impl B { fn mk(self): P3 { var r: P3 = P3 { 1, 2, 3 }; return r; } }
var b0: B = B { 1 };
var r = 0;
b0.mk().b;
syscall(60, r);
' "" one
refuse C9 "'mk3' $MT" 'include "lib/fnptr.cyr"
struct P3 { a; b; c; }
fn mk3(a): P3 { var r: P3 = P3 { a, a + 1, a + 2 }; return r; }
var g = fncall1(&mk3, 5).b;
syscall(60, g);
' "" one
refuse C10 "'mk3' $MT" 'include "lib/fnptr.cyr"
struct P3 { a; b; c; }
impl P3 { fn tot(self): i64 { return self.a + self.b + self.c; } }
fn mk3(a): P3 { var r: P3 = P3 { a, a + 1, a + 2 }; return r; }
var g = callptr(&mk3, 5).tot();
syscall(60, g);
' "" one

echo "in a fn — named refusals:"
refuse A1 "cannot assign to a field of a call result: the result is a temporary" "${T}fn m(): i64 { mk8(1).a = 5; return 0; }
var r = m(); syscall(60, r);
" "" one
refuse N1 "cannot take a field of the result of 'plain': it does not return a struct" "${T}fn m(): i64 { var r = plain(3).y; return r; }
var r = m(); syscall(60, r);
"
refuse M1 "cannot copy 'q' into a variable of a different struct" "${T}fn m(): i64 { var q: Pt = mkbq(1).q; return q.x; }
var r = m(); syscall(60, r);
"
refuse M2 "cannot pass 'q' to a parameter of a different struct type in a call to 'ptv'" "${T}fn m(): i64 { return ptv(mkbq(1).q); }
var r = m(); syscall(60, r);
"
refuse R1 "struct-return fn: return must be a local, a global or a field of the fn's struct" "${T}fn f3(): P3 { return mk3(1).a; }
var r = 0; syscall(60, r);
"
refuse R2 "is returned in two registers, so \`return\` takes a local, a global or a field of that struct, or a call returning it" "${T}fn fp(): Pt { return mkpt(1).x; }
var r = 0; syscall(60, r);
"

echo "a refused value's chain is stepped whole, a method's explicit list too (6.7.16):"
L='include "lib/syscalls.cyr"
struct P { k; n; }
impl P { fn idv<V>(self, x: V): V { return x; } fn q(self): P { return self; } fn mm<V>(self, x: V): (V, i64) { return (x, 7); } fn sc(self): i64 { return 1; } }
fn mk(): P { var p: P; return p; }
fn fs(): i64 { return 1; }
var GP: P = P { 1, 2 };
'
refuse L1 "'mk' $MT" "${L}var gx = mk().mm<f64>(2.5);
syscall(60, 0);
" "" one
refuse L2 "'mk' $MT" "${L}var gx = mk().k.mm<f64>(1).n;
syscall(60, 0);
" "" one
refuse L3 "'P.q' $MT" "${L}var gx = GP.q().mm<f64>(2.5).k;
syscall(60, 0);
" "" one
refuse L4 "'P.idv<P>' $MT" "${L}var gx = GP.idv(GP).mm<f64>(2.5);
syscall(60, 0);
" "" one
refuse L5 "cannot take a field of the result of 'fs': it does not return a struct" "${L}fn main(): i64 { var x = fs().mm<f64>(2.5); return 0; }
syscall(60, main());
" "" one
refuse L6 "cannot take a field of the result of" "${L}fn main(): i64 { var p: P; var x = p.sc().mm<f64>(2.5); return 0; }
syscall(60, main());
" "" one
refuse L7 "a tuple \`( .. )\` is a value only as" "${L}fn main(): i64 { var x = (1, 2).m(3); return 0; }
syscall(60, main());
" "" one
refuse L8 "a tuple \`( .. )\` is a value only as" "${L}fn main(): i64 { var x = (1, 2).mm<f64>(2.5); return 0; }
syscall(60, main());
" "" one
refuse L9 "a tuple \`( .. )\` is a value only as" "${L}fn main(): i64 { var x = (1, 2).a[0]; return 0; }
syscall(60, main());
" "" one

echo "a method's result with no struct is named as the source spells it (6.7.16):"
NM='include "lib/syscalls.cyr"
struct P { k; n; }
struct W { p: P; }
impl P { fn m2(self): (i64, i64) { return (3, 4); } fn sc(self): i64 { return 1; } }
'
refuse N2 "cannot take a field of the result of 'P\\.sc': it does not return a struct" "${NM}fn main(): i64 { var p: P; var x = p.sc().k; return 0; }
syscall(60, main());
" "" one
refuse N3 "cannot take a field of the result of 'P\\.m2': it returns 2 values - bind them first, \`var t: (i64, i64) = w\\.p\\.m2(\\.\\.);\`" "${NM}fn main(): i64 { var w: W; var x = w.p.m2().k; return 0; }
syscall(60, main());
" "" one

echo "an instance minted inside a statement already in error reports nothing more (6.7.16):"
NL='include "lib/syscalls.cyr"
struct P { k; }
struct W { p: P; }
impl P { fn idv<V>(self, x: V): V { return x; } fn m2(self): (i64, i64) { return (3, 4); } }
fn gsz<T>(v: T): i64 { return sizeof(T); }
'
refuse N4 "6:62: cannot take a field of the result of 'P.idv': it does not return a struct" "${NL}fn main(): i64 { var q: P = P { 1 }; var a, b = q.idv(gsz(q)).m2(); return a * 10 + b; }
syscall(60, main());
" "" one
refuse N5 "6:76: cannot take a field of the result of 'P.idv': it does not return a struct" "${NL}fn main(): i64 { var w: W; var q: P = P { 1 }; var a, b = w.p.idv(gsz(w.p)).m2(); return a * 10 + b; }
syscall(60, main());
" "" one
refuse N4o "6:49: multi-value destructure needs a call on the right-hand side" "${NL}fn main(): i64 { var q: P = P { 1 }; var a, b = q.idv(gsz(q)).m2() + 1; return a * 10 + b; }
syscall(60, main());
" "" one
refuse N5o "6:59: multi-value destructure needs a call on the right-hand side" "${NL}fn main(): i64 { var w: W; var q: P = P { 1 }; var a, b = w.p.idv(gsz(w.p)).m2() + 1; return a * 10 + b; }
syscall(60, main());
" "" one
# runs34 <label> <source>: compiles, one binary, exits 34
runs34() {
    printf '%s' "$2" > "$D/n.cyr"
    rc=0; cat "$D/n.cyr" | "$CC" > "$D/n.bin" 2>"$D/n.err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$D/n.bin" ]; then
        printf '  FAIL: %-6s did not build (rc=%s): %s\n' "$1" "$rc" "$(grep -m1 '^error' "$D/n.err" || true)"; fail=$((fail+1)); return
    fi
    chmod +x "$D/n.bin"; erc=0; "$D/n.bin" || erc=$?
    if [ "$erc" -ne 34 ]; then printf '  FAIL: %-6s exited %s, want 34\n' "$1" "$erc"; fail=$((fail+1)); return; fi
    printf '  ok(runs): %s\n' "$1"; pass=$((pass+1))
}
runs34 N4c "${NL}fn main(): i64 { var q: P = P { 1 }; var a, b = q.idv(q.idv(q)).m2(); return a * 10 + b; }
syscall(60, main());
"
runs34 N5c "${NL}fn main(): i64 { var w: W; var q: P = P { 1 }; var a, b = w.p.idv(w.p.idv(q)).m2(); return a * 10 + b; }
syscall(60, main());
"

echo "--syntax-only (the lint pre-pass):"
printf '%s' 'fn main(): i64 {
    var r = other(3).y + mkq(1).v.w;
    take(other(2).z, 3);
    return r;
}
' > "$D/s1.cyr"
cat "$D/s1.cyr" | "$CC" --syntax-only > "$D/s1.bin" 2>"$D/s1.err" || true
if grep -q "expected\|unexpected" "$D/s1.err"; then
    printf '  FAIL: S1     a field of an unresolved call read as a syntax error: %s\n' "$(grep "expected" "$D/s1.err" | head -1)"
    fail=$((fail+1))
else
    printf '  ok(silent): S1\n'; pass=$((pass+1))
fi
printf '%s' 'fn main(): i64 {
    var r = other(3 +).y;
    return r;
}
' > "$D/s2.cyr"
cat "$D/s2.cyr" | "$CC" --syntax-only > "$D/s2.bin" 2>"$D/s2.err" || true
if grep -q "unexpected ')'" "$D/s2.err"; then
    printf '  ok(reported): S2\n'; pass=$((pass+1))
else
    printf '  FAIL: S2     the grammar error inside the arguments was not reported\n'; fail=$((fail+1))
fi

echo "call_result_field: $pass passed, $fail failed"
[ "$pass" -ge 45 ] || { echo "FAIL: call_result_field: only $pass of the 45 rows passed"; exit 1; }
[ "$fail" -eq 0 ]
