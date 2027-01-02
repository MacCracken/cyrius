#!/bin/sh
# Gate: a `.field` / `.m(..)` after PARENTHESES around a struct value reads it as unwrapped (6.7.14, the user's
# decision D24 (a), 2026-10-16; issues/archived/2026-10-16-field-of-parenthesised-expression-does-not-parse.md).
#
# THE DEFECT (measured on the 6.7.14 receives lane before the bite, x86_64 / aarch64 under qemu / cx under cxvm /
# PE under wine — refused alike, frontend): `return (s).a;` was `error:<source>:3:47: expected ';', got '.'` — the
# parenthesised factor returned at its `)` with no postfix step — and `(mk1()).a`, `(*p).a`, `(p).a`, `(s).m()`
# the same. A STATEMENT beginning `(` was "unexpected '('" whatever followed.
#
# THE RULE (D24 (a)): the wrap is transparent, as guide § Parentheses makes it for every struct source (6.7.6;
# 6.7.11's D35 / D44, 6.7.13's D16 / D17 / D19). The inside is taken as its unwrapped spelling takes it (`_paren_field`,
# src/frontend/parse/expr/postfix.cyr): a name through the field-load route, `*E` / a `*S` value through its pointer, a free
# call into a temp, a method / operator / known `&f` result or a struct-typed field from its record — then the wrap is
# closed and the chain goes on. A wrap around a value that is no struct (`(x + 1).a`) is refused by name; a STORE
# `(s).a = v;` / `(s).a += v;` is refused by name (`_stmt_paren_field`, one PARSE_STMT call); at top level a struct
# result is refused once (no frame), as unwrapped.
#
# ROWS — each on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix; a missing tool is a SKIP
# that names it): R0 the filed repro verbatim (33); V1-V12 the values; A1 the crossos values file
# (tests/tcyr/crossos/struct_receive_paren_call.tcyr, the release gate's real-hardware carrier); N1-N7 the refusals,
# each exactly one error line, no binary. 6.7.16: KC1-KC5 and A2 (a known `&f` callee's `*S`), PS0-PS11 (a subscript
# store through a parenthesised base, D22), FS1-FS10 (a classic-for step's parenthesised destination), below.
# 6.8.0 (met beside a13): V15 and A1's wsh_* rows — a `Str` handle in parentheses (a `: Str` method's result, a `Str`
# field, a method on one, after a head in parentheses) is read through; it was refused "not a struct" (N1's words).
#
# MUTATION LEDGER (2026-10-17, a scratch copy of src/ with the one edit, this gate run as CYCC=<mutant>; the
# aarch64 / cx compilers build from the tree's src/, so a mutant is RED on its x86_64 and PE legs):
#   the tree before (the lane's D25 / D26 commit)          -> RED 21: every row (R0 V1-V12 A1 "expected ';', got '.'",
#                                                             V9 N2 N3 "unexpected '('", N1 N6 N7 other words, N4 N5 two)
#   PARSE_FACTOR without its `_paren_field` call            -> RED 19: R0 V1-V12 A1 N1 N4-N7
#   PARSE_STMT without its `_stmt_paren_field` call         -> RED 4: V9 N2 N3 ("unexpected '('"), A1 (its statement rows)
#   `_pfl_beg` ignoring the wrap's `(` (GTI - 1 always)     -> RED 2: V11 (`var x: P2 = (b).mk();` took no temp), A1
#   `_pf_lsc` answering 0 (no struct-result stamp)          -> RED 5: V7 V8 V10 (a method / operator / known callee
#                                                             refused "not a struct"), N5 (two errors), A1
# 6.7.15 (D19, measured 2026-10-18; a scratch tree with the one edit, its 2-stage compiler, the gate run from it, so
# every leg is the mutant's):
#   `_stmt_paren_field` answering 0 when no `.` follows      -> RED 37: P1-P9 on every leg ("unexpected '('"), P9's
#   (no `_stmt_paren_dst`, as before)                          second refusal
#   `_pd_place` answering 1 for every inside                -> RED 4: P10 on every leg (`(n + 1) = 7;` named as a
#                                                             destination: "write `n + 1 = 7`")
# 6.7.15 (D60, measured 2026-10-18; the same scratch-tree mutants):
#   the lane before it (the D19 commit)                     -> RED 29: Q1-Q7 on every leg (compiled, rc 0), Q9
#   `_pf_read_stmt` taking a struct operator's result as    -> RED 4: V13 on every leg run (`(x + y).b;` refused)
#   no call (no `_lsc_beg` test)
#   `_pf_read_stmt` without its GTI test (a read that did   -> RED 4: Q10 on every leg ("the field read 'b' ...")
#   not parse whole is judged)
#   ... without its panic test                              -> GREEN: Q13's inner refusal latches the panic, and the
#                                                             refusal's own ERR_IDENT honours the latch (the test keeps
#                                                             the restore from clearing that latch); Q11-Q13 pin the
#                                                             one-error outcome
# 6.7.16 (a known `&f` callee typed by its tokens, measured 2026-10-19; the same scratch-tree mutants, each run with its
# 2-stage compiler, every leg the mutant's). Rows KC1-KC3 (the filed repro and its two other spellings), KC4 KC5 (a
# variable / a shadowed callee still refused), A2 (tests/tcyr/crossos/known_callee_struct_pointer_source.tcyr):
#   the fix reverted (the lane's S2 head)                   -> RED 16: KC1-KC3 refused "not a struct" on every leg, A2
#                                                             refused (`return *fncall0(&gp);`, the wraps)
#   `_hl_ic_fi` without its shadow test (a local, capture   -> RED 4: KC5 built on every leg (`&gp` of a local typed as
#   or global of the callee's name)                           the fn's `*P2`)
#   `_hl_psrc` without its `callptr` arm                    -> RED 4: A2 exit 5 on every leg (kc_asg_c kc_fld_c kc_chain
#                                                             kc_paren kc_top: the pointer word stored, b 0)
#   `_hl_cw` without its known-callee arm                   -> RED 4: A2 refused (kc_pp's `(*fncall0(&gpp)).b`)
#   `_hl_ic_psid` answering 0 for a struct by value         -> RED 4: A2 refused (kc_bv_chain's `(fncall0(&mkw).p).b`)
# 6.7.16 (D22, measured 2026-10-19; the same scratch-tree mutants). Rows PS0-PS11:
#   the fix reverted (the known-callee commit)              -> RED 35: PS1-PS8 on every leg ("unexpected '('"), PS1's
#                                                             second line, PS0 (the store's words are not the read's),
#                                                             PS11 (--syntax-only)
#   `_stmt_paren_sub` without its assignment test           -> RED 4: PS9 on every leg (`(pn)[0];` named in D22's words)
#   ... without restoring the latch (`_panic = p0`)         -> GREEN: `_cst_skip_sync` clears it at the statement's end, so
#                                                             PS3 / PS4 still report the next statement (kept as D19's
#                                                             sibling keeps it); `_psub_err`'s own `_derr_seen` makes
#                                                             the refusal once per site, a generic's three parses too (PS5)
# 6.7.16 (the s16 lane, unit SS1, 2026-10-20; the same scratch-tree mutants). Rows FS1-FS10:
#   `_for_step_replay` without its `_step_paren` call (= the tree before) -> RED 46: PS10 FS1-FS5 FS9 FS10 on every leg
#                                                             ("expected '=', got .."; FS1's lines 2-4; FS10's later
#                                                             statement's error swallowed by the latch), FS8
#   `_pf_store_err` silent under --syntax-only (= the tree before) -> RED 2: N8, FS11 (rc 0)
# mutant: M-SO1 src/frontend/parse/expr/postfix.cyr _pf_value "    _pf_e = e;" => "" -> "SO1 --syntax-only"
# mutant: M-GW1 src/frontend/parse/fn/generic.cyr _gs_use "        } elif (nx != 11) { return 0; }" => "        } else { return 0; }" -> "GP0 the review's repro"
# mutant: M-GW2 src/frontend/parse/fn/generic.cyr _gw_open "            po = po + 1;" => "" -> "GP0 the review's repro"
# mutant: M-GW3 src/frontend/parse/fn/traits.cyr _bnd_sites "            var d1 = _gw_read(S, i);" => "            var d1 = 0 - 1;\n            if (TOKTYP(S, i + 1) == 41) { d1 = _gw_read(S, i); }" -> "GP9 (h).show()"
# mutant: M-GW4 src/frontend/parse/expr/postfix.cyr _pf_bsv "    if (_bs_find(S, e + 1) < 0) { return 0; }" => "    return 0;" -> "GP13 "
# mutant: M-GW5 src/frontend/parse/fn/def.cyr _gs_cfv "    while (TOKTYP(S, a) == 10 || TOKTYP(S, a) == 8) { a = a + 1; }" => "" -> "GP15 "
# mutant: M-GW9 src/frontend/parse/fn/def.cyr _gs_cfv "    if (_gs_cfv_star(S, a0, a) == 0) { return 0; }" => "" -> "GDK3 "
# mutant: M-DR1 src/frontend/parse/fn/generic.cyr _gs_cfv_w "    return _gs_dref(S, fi, a, car);" => "    return 0;" -> "GDR0 "
# mutant: M-DR2 src/frontend/parse/fn/def.cyr _gs_cbind "    return _gs_dref(S, fi, at, 0);" => "    return 0;" -> "GDR13 "
# mutant: M-DR3 src/frontend/parse/fn/def.cyr _gs_dref "        if (_gs_decl_stars(S, b) == _gdr_k) { return 1; }" => "" -> "GDR8 "
# mutant: M-DR4 src/frontend/parse/fn/def.cyr _gs_cb_carr "    if (TOKTYP(S, a) == 8) {" => "    if (TOKTYP(S, a) == 0) {" -> "GDR14 "
# mutant: M-DR5 src/frontend/parse/fn/def.cyr _gs_cfv_by "    return p;" => "    return 1 - p;" -> "GPD1 "
# mutant: M-DR6 src/frontend/parse/fn/def.cyr _gs_dref "        if (_gs_nm_stars(S, fi, b, _gdr_k) == 1) { return 1; }" => "        if (_gs_nm_stars(S, fi, b, 1) == 1) { return 1; }" -> "GDR6 "
# mutant: M-DR7 src/frontend/parse/fn/def.cyr _gs_dref "        if (_gcr_live(S, b) == 0) { return 0; }\n" => "" -> "GDK7 "
# mutant: M-PC1 src/frontend/parse/decl/handle.cyr _hl_pchain "{ if (ko < 0) { return _hl_ppchain(S, b, e); } }" => "{ if (ko < 0) { return 0; } }" -> "PD1 "
# mutant: M-PC2 src/frontend/parse/decl/handle.cyr _hl_cw "{ if (ko < 0) { if (TOKTYP(S, b) != 10) { return 0; } } }" => "{ if (ko < 0) { return 0; } }" -> "PD9 "
# mutant: M-PC3 src/frontend/parse/decl/handle.cyr _hl_psrc "{ if (_icall_open_at(S, a) < 0) { if (TOKTYP(S, a) != 10) { return 0; } } }" => "{ if (_icall_open_at(S, a) < 0) { return 0; } }" -> "PD8 "
# mutant: M-PC4 src/frontend/parse/decl/handle.cyr _hl_ppchain "    if (c + 1 == e) { return _pf_ty(S, b, e); }" => "    if (c + 1 == e) { return 0; }" -> "PD10 "
# mutant: M-GW6 src/frontend/parse/fn/generic.cyr _gs_cfield "TOKVAL(S, d1 + 1), k) == 1) { return 1; }" => "TOKVAL(S, i + 2), k) == 1) { return 1; }" -> "GP19 "
# mutant: M-GW7 src/frontend/parse/fn/traits.cyr _bnd_fsite "    var m = TOKVAL(S, d2 + 1);" => "    var m = TOKVAL(S, i + 4);" -> "GP13 "
# mutant: M-GW8 src/frontend/parse/fn/traits.cyr _bnd_site_refuse "if (_gw_d2 + 1 == mti)" => "if (_gw_d2 + 3 == mti)" -> "the note does not name 'b.v'"
# mutant: M-GR1 src/frontend/parse/fn/def.cyr _rbs_use "    var d1 = _gw_read(S, t);" => "    var d1 = 0 - 1;\n    if (TOKTYP(S, t + 1) == 41) { d1 = t + 1; }" -> "GR3 "
# mutant: M-GR2 src/frontend/parse/fn/def.cyr _rbs_pstar "        if (TOKTYP(S, p) == 8) { return 1; }" => "" -> "GR1 ("
# mutant: M-GR3 src/frontend/parse/fn/def.cyr _rbs_use "    if (_rbs_pdst(S, t) == 1) { return 0; }" => "" -> "GR2 a called stub"
# mutant: M-SH1 src/frontend/parse/expr/postfix.cyr _paren_field "    if (ps > 0) { return _pf_ptr(S, st, a, k, ps); }\n    return _pf_value(S, st, a, k);" => "    return _pf_value(S, st, a, k);" -> "V15 "
# mutant: M-SH2 src/frontend/parse/expr/postfix.cyr _paren_field "    ps = _hl_hstr(S, a, ie);" => "    ps = 0;" -> "A1 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=paren_field_access
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
WP="$T/wine"
WHM="$T/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true
cd "$ROOT"
fails=0
skips=0
rows=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

A64="$T/cc_a64"
QEMU=0
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$A64" 2> "$T/cc_a64.err" && [ -s "$A64" ]; then chmod +x "$A64"; QEMU=1
    else bad "src/main_aarch64.cyr did not build: $(grep '^error' "$T/cc_a64.err" | head -1 || true)"; fi
else echo "  SKIP the aarch64 leg — qemu-aarch64 not installed"; skips=$((skips + 1)); fi
CX=0
CXC="$T/cc_cx"
if "$CC" < src/main_cx.cyr > "$CXC" 2> "$T/cc_cx.err" && [ -s "$CXC" ] \
   && "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> "$T/cxvm.err" && [ -s "$T/cxvm" ]; then
    chmod +x "$CXC" "$T/cxvm"; CX=1
else bad "src/main_cx.cyr or programs/cxvm.cyr did not build: $(grep '^error' "$T/cc_cx.err" "$T/cxvm.err" | head -1 || true)"; fi
WINE=0
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP the PE run leg — wine not installed (the PE refusals still run)"; skips=$((skips + 1)); fi

# compile <leg> <name>: $T/<name>.<leg> (+ .err); rc in $crc
compile() {
    crc=0
    case $1 in
        x86_64)  timeout 60 "$CC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        aarch64) timeout 60 "$A64" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        cx)      timeout 60 "$CXC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
    esac
}
legs() {
    l="x86_64"
    [ "$QEMU" -eq 1 ] && l="$l aarch64"
    [ "$CX" -eq 1 ] && l="$l cx"
    echo "$l pe"
}
# refused <name> <fragment> <what> [<errors>]: the source is $T/<name>.cyr; <errors> (default 1)
# `^error` lines, the first holding <fragment>
refused() {
    rows=$((rows + 1))
    want=${4:-1}
    for leg in $(legs); do
        compile "$leg" "$1"
        n=$(grep -c '^error' "$T/$1.$leg.err" || true)
        w=$(grep -c '^warning' "$T/$1.$leg.err" || true)
        if [ "$crc" -eq 0 ]; then bad "$1 $3 ($leg): BUILT (rc 0)"
        elif ! grep '^error' "$T/$1.$leg.err" | head -1 | grep -qF "$2"; then bad "$1 $3 ($leg): refused, but not as expected: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"
        elif [ "$n" -ne "$want" ]; then bad "$1 $3 ($leg): $n error lines (want $want)"
        elif [ "$w" -ne 0 ]; then bad "$1 $3 ($leg): a warning beside the refusal: $(grep '^warning' "$T/$1.$leg.err" | head -1 || true)"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): refused, but a binary was written"
        else ok "$1 $3 ($leg): refused ($n)"; fi
    done
}
# runs <name> <want> <what>: compiles clean and exits <want> on every leg
runs() {
    rows=$((rows + 1))
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        chmod +x "$T/$1.$leg"; got=0
        case $leg in
            x86_64)  timeout 30 "$T/$1.$leg" > /dev/null 2>&1 || got=$? ;;
            aarch64) timeout 60 qemu-aarch64 "$T/$1.$leg" > /dev/null 2>&1 || got=$? ;;
            cx)      timeout 60 "$T/cxvm" < "$T/$1.$leg" > /dev/null 2>&1 || got=$? ;;
            pe)      cp "$T/$1.$leg" "$T/$1.exe"
                     (cd "$T" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                         WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$1.exe" > /dev/null 2>&1) || got=$? ;;
        esac
        if [ "$got" = "$2" ]; then ok "$1 $3 ($leg): exit $got"; else bad "$1 $3 ($leg): exit $got, want $2"; fi
    done
}
REP=docs/development/issues/repros/2026-10-16-field-of-parenthesised-expression-does-not-parse.cyr
[ -f "$REP" ] || { echo "FAIL: $G: the issue's repro file is missing"; exit 1; }
cp "$REP" "$T/R0.cyr"
runs R0 33 "the filed repro verbatim: \`return (s).a;\` (expected ';' before)"

H='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
struct P1 { a; }
struct P2 { a; b; }
struct P3 { a; b; c; }
struct HQ { n; q: P2; }
impl P1 { fn m(self): i64 { return self.a + 1; } }
impl P2 { fn mk(self): P2 { var r = P2 { self.a * 2, self.b * 2 }; return r; } }
fn mk1(): P1 { var r = P1 { 33 }; return r; }
fn mk0(): i64 { return 5; }
fn mk3(v): P3 { var r = P3 { v, v * 2, v * 3 }; return r; }
fn P2_add(x: P2, y: P2): P2 { var r = P2 { x.a + y.a, x.b + y.b }; return r; }
var GS = P2 { 5, 6 };
fn gp(): *P2 { return &GS; }
'
src() { printf '%s%s\n' "$H" "$2" > "$T/$1.cyr"; }
src V1 'fn main(): i64 { return (mk1()).a; }
syscall(60, main());'
runs V1 33 "(mk1()).a, an 8 B call"
src V2 'fn main(): i64 { var s = P1 { 33 }; return ((s)).a; }
syscall(60, main());'
runs V2 33 "((s)).a"
src V3 'fn main(): i64 { var s = P1 { 33 }; var p: *P1 = &s; return (*p).a; }
syscall(60, main());'
runs V3 33 "(*p).a"
src V4 'fn main(): i64 { var s = P1 { 33 }; var p: *P1 = &s; return (p).a; }
syscall(60, main());'
runs V4 33 "(p).a, p a *P1"
src V5 'fn main(): i64 { var s = P1 { 32 }; return (s).m(); }
syscall(60, main());'
runs V5 33 "(s).m()"
src V6 'fn main(): i64 { return (mk3(5)).b + (mk3(1)).c; }
syscall(60, main());'
runs V6 13 "(mk3(5)).b, 24 B (a temp)"
src V7 'fn main(): i64 { var b = P2 { 3, 4 }; return (b.mk()).b * 10 + (b.mk()).a; }
syscall(60, main());'
runs V7 86 "(b.mk()).b, a 16 B method result"
src V8 'fn main(): i64 { var x = P2 { 3, 4 }; var y = P2 { 10, 20 }; return (x + y).b; }
syscall(60, main());'
runs V8 24 "(x + y).b, an operator result"
src V9 'fn main(): i64 { var s = P1 { 32 }; (s).m(); (mk1()).a; return (s).a + 1; }
syscall(60, main());'
runs V9 33 "(s).m(); (mk1()).a; as statements (unexpected '(' before)"
src V10 'fn main(): i64 { var h: HQ; h.n = 1; h.q.a = 7; h.q.b = 8; return (h.q).b * 10 + (gp()).a + (fncall1(&mk3, 2)).c; }
syscall(60, main());'
runs V10 91 "(h.q).b, a struct-typed field; (gp()).a, a : *P2 call; (fncall1(&mk3, 2)).c, a known callee"
src V11 'fn main(): i64 { var b = P2 { 3, 4 }; var x: P2 = (b).mk(); return x.a * 10 + x.b; }
syscall(60, main());'
runs V11 68 "var x: P2 = (b).mk(); a struct destination takes the method's temp"
src V12 'var S1 = P1 { 33 };
var X = (S1).a;
syscall(60, X);'
runs V12 33 "top level: var X = (S1).a;"
# V14 (the 6.7.20 pexpr review; D24 (a)): a `*S` after a head in PARENTHESES reads as its unwrapped spelling —
# `((s).me()).a` as `(s.me()).a`. `_hl_psid` types a chain from its first name, so a head `(s)` / `(p)` / `(*p)` /
# `(mk())` / `(gp())` gave the inside no `*S` and each was "a field is read only from a struct value - the value in
# these parentheses is not a struct" (6.7.19 and the lane base alike); `((s).cp()).a` (a struct value, its stamp)
# already read. `_pf_ty` types the head as its inside, then the steps (`_hl_psteps`). Measured 2026-12-13 (a scratch
# tree, the gate run from it, every leg the mutant's): the tree before the fix -> RED 8: V14 and A1 (its 6.7.20 group,
# tests/tcyr/crossos/struct_receive_paren_call.tcyr) refused on every leg.
printf '%s\n' 'include "lib/syscalls.cyr"' 'struct T { b; }' 'struct S { a; t: T; nx: *S; }' 'impl S {' \
  '    fn me(self): *S { return self; }' '    fn ga(self): i64 { return self.a; }' '}' \
  'var GT = T { 0 };' 'var GS = S { 5, GT, 0 };' 'fn gp(): *S { return &GS; }' \
  'fn mk(): S { var q: S; q.a = 6; return q; }' 'var X1 = ((GS).me()).a;' \
  'fn main(): i64 {' '    var s: S; s.a = 1; s.t.b = 2; s.nx = &s; var p: *S = &s;' \
  '    var v = ((s).me()).a + ((s).me().me()).a + (((s)).me()).a + ((p).me()).a + ((*p).me()).a;' \
  '    var w = ((s).nx).a + ((s).nx.me()).a + ((s).me()).me().a + ((s).me()).ga() + ((s).me()).t.b;' \
  '    var x = ((mk()).me()).a + ((gp()).me()).a;' '    ((s).me()).ga();' \
  '    return v + w * 10 + x * 2 + X1;' '}' 'syscall(60, main());' > "$T/V14.cyr"
runs V14 92 "((s).me()).a, ((p).me()).a, ((*p).me()).a, ((s).nx).a, ((mk()).me()).a, top level: a *S after a head in parentheses"
# 6.8.0 (met beside a13): a `Str` HANDLE in parentheses — a `: Str` method's result, a `Str` field, a method on one —
# is read through, as `(u).len` and the unwrapped `u.clone().len` are; each was refused "not a struct"
src V15 'include "lib/str.cyr"
struct WS { s: Str; n; }
fn main(): i64 { alloc_init(); var u = str_from("ab"); var w: WS = WS { str_from("abc"), 1 };
    return (u.clone()).len * 10 + (w.s).len + (w.s.clone()).len * 20; }
syscall(60, main());'
runs V15 83 "(u.clone()).len, (w.s).len, (w.s.clone()).len: a Str handle in parentheses (6.8.0; refused)"
cp tests/tcyr/crossos/struct_receive_paren_call.tcyr "$T/A1.cyr"
runs A1 0 "tests/tcyr/crossos/struct_receive_paren_call.tcyr (the D24 group and every earlier one)"

src N1 'fn main(): i64 { var x = 5; return (x + 1).a; }
syscall(60, main());'
refused N1 "a field is read only from a struct value - the value in these parentheses is not a struct" "(x + 1).a, no struct"
src N2 'fn main(): i64 { var s = P1 { 33 }; (s).a = 1; return s.a; }
syscall(60, main());'
refused N2 "cannot assign to a field after parentheses" "(s).a = 1; a store"
src N3 'fn main(): i64 { var s = P1 { 33 }; (s).a += 1; return s.a; }
syscall(60, main());'
refused N3 "cannot assign to a field after parentheses" "(s).a += 1; a compound store"
src N4 'var X = (mk3(5)).b;
syscall(60, X);'
refused N4 "'mk3' returns a struct by value, and a struct result needs storage in a fn's frame" "top level: (mk3(5)).b, no frame"
src N5 'var B = P2 { 3, 4 };
var X = (B.mk()).b;
syscall(60, X);'
refused N5 "'P2.mk' returns a struct by value, and a struct result needs storage in a fn's frame" "top level: (B.mk()).b, no frame"
src N6 'fn main(): i64 { var x = 5; return (x).a; }
syscall(60, main());'
refused N6 "no struct type in scope for 'x'" "(x).a, x no struct, as x.a"
src N7 'fn main(): i64 { return (mk0()).a; }
syscall(60, main());'
refused N7 "cannot take a field of the result of 'mk0': it does not return a struct" "(mk0()).a, as mk0().a"

# 6.7.15 (the user's D19, 2026-10-18): a statement whose assignment DESTINATION is parenthesised stays refused, by
# name — "an assignment's destination is not parenthesised - write `*pn += 1`" (the statement quoted without its wraps),
# once at the `(`, the statement stepped in sync; it was "unexpected '('". A parenthesised value that is no place
# keeps "unexpected '('" (P10 P11). issues/archived/2026-10-17-parenthesised-assignment-destination-is-unexpected-paren.md
PD="an assignment's destination is not parenthesised - write"
printf '%s\n' 'fn main(): i64 { var n = 5; var pn: *i64 = &n; (*pn) += 1; return n; }' 'syscall(60, main());' > "$T/P1.cyr"
refused P1 "<source>:1:48: $PD \`*pn += 1\`" "the filed repro verbatim: (*pn) += 1;"
src P2 'fn main(): i64 { var n = 5; var pn: *i64 = &n; (*pn) = 1; return n; }
syscall(60, main());'
refused P2 "$PD \`*pn = 1\`" "(*pn) = 1;"
src P3 'fn main(): i64 { var n = 5; (n) = 7; return n; }
syscall(60, main());'
refused P3 "$PD \`n = 7\`" "(n) = 7;"
src P4 'fn main(): i64 { var n = 5; ((n)) = 7; return n; }
syscall(60, main());'
refused P4 "$PD \`n = 7\`" "((n)) = 7;"
src P5 'fn main(): i64 { var s = P2 { 3, 4 }; (*(&s)) -= 1; return s.a; }
syscall(60, main());'
refused P5 "$PD \`*(&s) -= 1\`" "(*(&s)) -= 1; on a struct"
src P6 'var Q = 5;
(Q) += 2;
syscall(60, Q);'
refused P6 "$PD \`Q += 2\`" "top level: (Q) += 2;"
src P7 'fn main(): i64 { var s = P2 { 3, 4 }; (s.a)=9; return s.a; }
syscall(60, main());'
refused P7 "$PD \`s.a=9\`" "(s.a)=9; a field, as written"
src P8 'fn g<T>(x: T): i64 { var n: T = x; (n) = 7; return n; }
fn main(): i64 { return g(1) + g<i32>(2) + g<i16>(3); }
syscall(60, main());'
refused P8 "$PD \`n = 7\`" "a generic at three types: once"
src P9 'fn main(): i64 { var n = 5; (n) = 7; (n) <<= 1; return n; }
syscall(60, main());'
refused P9 "$PD \`n = 7\`" "two in a row: each once, the second \`n <<= 1\`" 2
if ! grep -qF "$PD \`n <<= 1\`" "$T/P9.x86_64.err"; then bad "P9 the second statement's refusal is missing"; fi
src P10 'fn main(): i64 { var n = 5; (n + 1) = 7; return n; }
syscall(60, main());'
refused P10 "unexpected '('" "(n + 1) = 7; no place: unchanged"
src P11 'fn main(): i64 { var a = 1; var b = 2; (a, b) = (3, 4); return a; }
syscall(60, main());'
refused P11 "unexpected '('" "(a, b) = (3, 4); a tuple literal: unchanged"

# 6.7.15 (the user's D60, 2026-10-18; 6.7.14's item 19): a STATEMENT that is a field read through parentheses with no
# call in it is refused as the unwrapped `s.a;` is — "the field read 'a' is discarded - a statement is an assignment or
# a call", once at the field; since 6.7.14's D24 (a) it compiled and did nothing. A call anywhere keeps it a statement,
# as unwrapped (V9, V13). A read that does not parse keeps its own one error (Q8).
# issues/archived/2026-10-17-6714-behaviour-changes-beyond-the-decisions-text.md (item 19)
QD="is discarded - a statement is an assignment or a call"
src Q1 'fn main(): i64 { var s = P1 { 33 }; (s).a; return s.a; }
syscall(60, main());'
refused Q1 "<source>:16:41: the field read 'a' $QD" "(s).a; alone (it compiled since 6.7.14)"
src Q2 'fn main(): i64 { var s = P1 { 33 }; var p: *P1 = &s; (p).a; return s.a; }
syscall(60, main());'
refused Q2 "the field read 'a' $QD" "(p).a; p a *P1"
src Q3 'fn main(): i64 { var s = P1 { 33 }; var p: *P1 = &s; (*p).a; return s.a; }
syscall(60, main());'
refused Q3 "the field read 'a' $QD" "(*p).a;"
src Q4 'fn main(): i64 { var h: HQ; h.q.a = 7; ((h)).q.b; return h.q.a; }
syscall(60, main());'
refused Q4 "the field read 'b' $QD" "((h)).q.b; two wraps, a chain: names its last field"
src Q5 '(GS).a;
syscall(60, GS.b);'
refused Q5 "the field read 'a' $QD" "top level: (GS).a;"
src Q6 'fn main(): i64 { var s = P1 { 33 }; var p: *P1 = &s; (s).a; (p + 0).a; return s.a; }
syscall(60, main());'
refused Q6 "the field read 'a' $QD" "(s).a; (p + 0).a; two in a row: each once" 2
src Q7 'fn g<T>(x: T): i64 { var s = P1 { 33 }; (s).a; return x; }
fn main(): i64 { return g(1) + g<i32>(2) + g<i16>(3); }
syscall(60, main());'
refused Q7 "the field read 'a' $QD" "a generic at three types: once"
src Q8 'fn main(): i64 { var s = P1 { 33 }; (s).zz; return s.a; }
syscall(60, main());'
refused Q8 "unknown field 'zz' on struct 'P1'" "(s).zz; a read that does not resolve keeps its own error"
src Q10 'struct P9 { a; b; }
fn main(): i64 { var s = P9 { 1, 2 }; (s).a.b; return s.a; }
syscall(60, main());'
refused Q10 "field 'a' is not a struct: it has no field 'b'" "(s).a.b; a chain that does not parse (a is no struct) keeps its own error (6.7.16: in its own words; it was \"expected ';', got '.'\")"
src Q11 'fn h(): i64 { return undefined_q; }
fn main(): i64 { var s = P1 { 33 }; (s).zz; return s.a + h(); }
syscall(60, main());'
refused Q11 "undefined variable 'undefined_q'" "an earlier error, then (s).zz;: its own error only" 2
if ! grep -qF "unknown field 'zz' on struct 'P1'" "$T/Q11.x86_64.err" || grep -qF "$QD" "$T/Q11.x86_64.err"; then bad "Q11 the second error is not (s).zz;'s own"; fi
src Q12 'fn main(): i64 { (zz).a; return 0; }
syscall(60, main());'
refused Q12 "undefined variable 'zz'" "(zz).a; an undefined name keeps its own one error"
src Q13 'fn h(): i64 { return undefined_q; }
fn main(): i64 { var x = 5; (x + 1).a; return h(); }
syscall(60, main());'
refused Q13 "undefined variable 'undefined_q'" "an earlier error, then (x + 1).a;: its own refusal only" 2
if ! grep -qF "a field is read only from a struct value" "$T/Q13.x86_64.err" || grep -qF "$QD" "$T/Q13.x86_64.err"; then bad "Q13 the second error is not (x + 1).a;'s own"; fi
src V13 'fn main(): i64 { var x = P2 { 3, 4 }; var y = P2 { 10, 20 }; (x + y).b; (x).mk().a; (x.mk()).a; (gp()).a; (mk3(1)).c; return (x).a * 10 + (gp()).a; }
syscall(60, main());'
runs V13 35 "(x + y).b; (x).mk().a; (x.mk()).a; (gp()).a; (mk3(1)).c; a call keeps each a statement"
printf '%s\n' 'struct P1 { a; }' 'fn main(): i64 { var s = P1 { 33 }; (s).a; return s.a; }' 'syscall(60, main());' > "$T/Q9.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/Q9.cyr" > /dev/null 2> "$T/Q9.err" || crc=$?
if [ "$crc" -ne 0 ] && [ "$(grep -c '^error' "$T/Q9.err")" -eq 1 ] && grep -qF "the field read 'a' $QD" "$T/Q9.err"; then ok "Q9 --syntax-only refuses (s).a; as it refuses s.a;"
else bad "Q9 --syntax-only: rc $crc: $(grep '^error' "$T/Q9.err" | head -2 | tr '\n' '|')"; fi

# 6.7.16 — a KNOWN `&f` callee's `*S` result inside the wrap is the `*S` the direct call's is (6.7.14's D26 (a), 6.7.13's
# D16): `(*fncall0(&gp)).b`, `(fncall0(&gp)).b` and `(*callptr(&gp)).b` with `gp: *P2` were refused "the value in these
# parentheses is not a struct" — the token typers (`_hl_pchain` / `_hl_cw`) read `gp()` but not `fncallN(&f, ..)` /
# `callptr(&f, ..)`. A callee held in a variable stays a word (6.7.11's D31), and so does `&gp` of a LOCAL named gp
# (the `&` factor takes the local): both still refused. The same typing is every token-typed consumer's — the copies,
# arguments, returns and top level of A2 (tests/tcyr/crossos/known_callee_struct_pointer_source.tcyr).
# issues/archived/2026-10-18-parenthesised-known-callee-pointer-to-struct-field-refused.md
cat > "$T/KC1.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
struct P2 { a; b; }
var G: P2 = P2 { 11, 22 };
fn gp(): *P2 { return &G; }
fn main(): i64 {
    var x = (*gp()).b;
    var y = (*fncall0(&gp)).b;
    return x + y;
}
syscall(60, main());
EOF
runs KC1 44 "the filed repro verbatim: (*fncall0(&gp)).b (refused 'not a struct' before)"
sed 's/(\*fncall0(&gp))\.b/(fncall0(\&gp)).b/' "$T/KC1.cyr" > "$T/KC2.cyr"
grep -qF 'var y = (fncall0(&gp)).b;' "$T/KC2.cyr" || bad "KC2 the repro's second spelling was not written"
runs KC2 44 "the repro with (fncall0(&gp)).b (refused before)"
sed 's/(\*fncall0(&gp))\.b/(*callptr(\&gp)).b/' "$T/KC1.cyr" > "$T/KC3.cyr"
grep -qF 'var y = (*callptr(&gp)).b;' "$T/KC3.cyr" || bad "KC3 the repro's third spelling was not written"
runs KC3 44 "the repro with (*callptr(&gp)).b (refused before)"
PV="a field is read only from a struct value - the value in these parentheses is not a struct"
src KC4 'fn main(): i64 { var f = &gp; return (fncall0(f)).b; }
syscall(60, main());'
refused KC4 "$PV" "(fncall0(f)).b, f a variable: a word (D31), still refused"
src KC5 'fn main(): i64 { var gp = 5; return (fncall0(&gp)).b; }
syscall(60, main());'
refused KC5 "$PV" "(fncall0(&gp)).b with a local gp: &gp is the local's address, still refused"
TK=tests/tcyr/crossos/known_callee_struct_pointer_source.tcyr
[ -f "$TK" ] || { echo "FAIL: $G: $TK is missing"; exit 1; }
NK=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$TK")
KFLOOR=24
if [ "$NK" -lt "$KFLOOR" ]; then bad "only $NK rows in $TK (floor $KFLOOR) — rows were lost"; fi
cp "$TK" "$T/A2.cyr"
runs A2 0 "$TK ($NK rows: a known callee's *P2 at every token-typed consumer)"


# 6.7.16 (the user's D22, 2026-10-19): a SUBSCRIPT store through a parenthesised base stays refused, in the words the
# parenthesised subscript READ gets — "a subscript's base is a name, a *T field or a call returning *T - name the pointer
# first (var q: *T = ..; q[i])" — once at the `(`, the statement stepped in sync (the next statement parsed normally); it
# was "unexpected '('" (`_stmt_paren_sub`, from `_stmt_paren_dst`). Not an assignment after the `[..]` steps
# (`(pn)[0];`) keeps "unexpected '('" (PS9). A classic-for STEP takes the same words since 6.7.16 (PS10; it was
# "expected '=', got identifier 'pn'"; the FS rows below).
# issues/archived/2026-10-18-subscript-store-through-parenthesised-base-is-unexpected-paren.md
SB="a subscript's base is a name, a *T field or a call returning *T - name the pointer first (var q: *T = ..; q[i])"
cat > "$T/PS1.cyr" <<'EOF'
fn main(): i64 {
    var buf[16];
    var pn: *i64 = &buf;
    (pn)[0] = 1;
    (*(&pn))[1] = 2;
    return pn[0] + pn[1];
}
syscall(60, main());
EOF
refused PS1 "<source>:4:5: $SB" "the filed repro verbatim: (pn)[0] = 1; (*(&pn))[1] = 2; (unexpected '(' before)" 2
if ! grep '^error' "$T/PS1.x86_64.err" | sed -n 2p | grep -qF "<source>:5:5: $SB"; then bad "PS1 the second line's refusal is not the read's words at 5:5"; fi
# the words ARE the read's: the read `return (pn)[0];` prints the same text after its position
printf '%s\n' 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; return (pn)[0]; }' 'syscall(60, main());' > "$T/PS0.cyr"
rows=$((rows + 1))
crc=0; "$CC" < "$T/PS0.cyr" > /dev/null 2> "$T/PS0.err" || crc=$?
rd=$(grep '^error' "$T/PS0.err" | head -1 | sed 's/^error:<source>:[0-9]*:[0-9]*: //')
st=$(grep '^error' "$T/PS1.x86_64.err" | head -1 | sed 's/^error:<source>:[0-9]*:[0-9]*: //')
if [ "$crc" -ne 0 ] && [ -n "$rd" ] && [ "$rd" = "$st" ]; then ok "PS0 the store's words are the read's: '$rd'"
else bad "PS0 the store says '$st', the read (rc $crc) '$rd'"; fi
src PS2 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; (pn)[0] += 1; return pn[0]; }
syscall(60, main());'
refused PS2 "$SB" "(pn)[0] += 1; a compound store"
src PS3 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; (pn)[0] = 1; zz = 2; return pn[0]; }
syscall(60, main());'
refused PS3 "$SB" "the next statement is parsed normally: its own error (undefined zz) is still reported" 2
if ! grep -qF "undefined variable 'zz'" "$T/PS3.x86_64.err"; then bad "PS3 the next statement's error is missing"; fi
src PS4 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; (pn)[0] <<= 1; ((pn))[1] = 2; return pn[0]; }
syscall(60, main());'
refused PS4 "$SB" "two in a row (<<=, two wraps): each once" 2
src PS5 'fn g<T>(x: T): i64 { var buf[16]; var pn: *i64 = &buf; (pn)[0] = 1; return x; }
fn main(): i64 { return g(1) + g<i32>(2) + g<i16>(3); }
syscall(60, main());'
refused PS5 "$SB" "a generic at three types: once"
src PS6 'var GB[16];
var GP: *i64 = &GB;
(GP)[0] = 1;
syscall(60, GP[0]);'
refused PS6 "<source>:18:1: $SB" "top level: (GP)[0] = 1;"
src PS7 'fn main(): i64 { var buf[32]; var pp: **i64 = &buf; (pp)[0][1] = 1; return 0; }
syscall(60, main());'
refused PS7 "$SB" "(pp)[0][1] = 1; two subscript steps"
src PS8 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; var i = 0; while (i < 1) { (pn)[0] = 1; i = i + 1; } return pn[0]; }
syscall(60, main());'
refused PS8 "$SB" "in a loop body"
src PS9 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; (pn)[0]; return pn[0]; }
syscall(60, main());'
refused PS9 "unexpected '('" "(pn)[0]; no assignment: unchanged"
src PS10 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; var i = 0; for (i = 0; i < 1; (pn)[0] = 7) { i = i + 1; } return pn[0]; }
syscall(60, main());'
refused PS10 "$SB" "a for STEP: the statement's words (6.7.16; it was expected '=', got identifier 'pn')"
printf '%s\n' 'fn main(): i64 { var buf[16]; var pn: *i64 = &buf; (pn)[0] = 1; return 0; }' 'syscall(60, main());' > "$T/PS11.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/PS11.cyr" > /dev/null 2> "$T/PS11.err" || crc=$?
if [ "$crc" -ne 0 ] && [ "$(grep -c '^error' "$T/PS11.err")" -eq 1 ] && grep -qF "$SB" "$T/PS11.err"; then ok "PS11 --syntax-only refuses (pn)[0] = 1; in the read's words"
else bad "PS11 --syntax-only: rc $crc: $(grep '^error' "$T/PS11.err" | head -2 | tr '\n' '|')"; fi

# 6.7.16 (issues/archived/2026-10-19-parenthesised-for-step-destination-is-expected-equals.md): a classic-for STEP whose
# destination is parenthesised is refused in its statement's words — 6.7.15's D19 (`(n) = 7`, `(*pn) += 1`), 6.7.16's
# D22 (`(pn)[0] = 2`), 6.7.14's D24 (a) (`(s).a = 3`) — once, at the statement's token (the `(`; the field store's `.`).
# It was "expected '=', got <the token after the `(`>": `_for_step_replay` took the `(` as the destination's name
# (`_step_paren` now asks the statement's readers, the step's `)` as the end). FS1 the filed repro verbatim (four
# refusals, one per line, no binary); FS2 `((n)) += 1`; FS3 `(*(&s)) -= 1`; FS4 `(pp)[0][1] = 1`; FS5 at top level;
# FS9 a generic at three types (once); FS10 two such steps, and a later statement's own error still reported.
# Controls: FS6 `(n + 1) = 7` and FS7 `(s).m()` keep "expected '='"; FS8 --syntax-only refuses the D19 / D22 steps alike.
cat > "$T/FS1.cyr" <<'EOF'
struct P1 { a; }
fn main(): i64 {
    var n = 5;
    var pn: *i64 = &n;
    var s = P1 { 1 };
    var i = 0;
    for (i = 0; i < 1; (n) = 7) { i = i + 1; }
    for (i = 0; i < 1; (*pn) += 1) { i = i + 1; }
    for (i = 0; i < 1; (pn)[0] = 2) { i = i + 1; }
    for (i = 0; i < 1; (s).a = 3) { i = i + 1; }
    return n;
}
syscall(60, main());
EOF
PD="an assignment's destination is not parenthesised - write"
FA="cannot assign to a field after parentheses - write the store without them (\`s.a = v\`)"
refused FS1 "<source>:7:24: $PD \`n = 7\`" "the filed repro verbatim: four steps (expected '=' before)" 4
for leg in $(legs); do
    _l2=$(grep '^error' "$T/FS1.$leg.err" | sed -n 2p); _l3=$(grep '^error' "$T/FS1.$leg.err" | sed -n 3p); _l4=$(grep '^error' "$T/FS1.$leg.err" | sed -n 4p)
    case $_l2 in *"<source>:8:24: $PD \`*pn += 1\`"*) ;; *) bad "FS1 ($leg): line 2 is not D19's at 8:24: $_l2" ;; esac
    case $_l3 in *"<source>:9:24: $SB"*) ;; *) bad "FS1 ($leg): line 3 is not D22's at 9:24: $_l3" ;; esac
    case $_l4 in *"<source>:10:27: $FA"*) ;; *) bad "FS1 ($leg): line 4 is not D24 (a)'s at 10:27: $_l4" ;; esac
done
src FS2 'fn main(): i64 { var n = 5; var i = 0; for (i = 0; i < 1; ((n)) += 1) { i = i + 1; } return n; }
syscall(60, main());'
refused FS2 "$PD \`n += 1\`" "((n)) += 1, two wraps"
src FS3 'fn main(): i64 { var s = 5; var i = 0; for (i = 0; i < 1; (*(&s)) -= 1) { i = i + 1; } return s; }
syscall(60, main());'
refused FS3 "$PD \`*(&s) -= 1\`" "(*(&s)) -= 1"
src FS4 'fn main(): i64 { var buf[32]; var pp: **i64 = &buf; var i = 0; for (i = 0; i < 1; (pp)[0][1] = 1) { i = i + 1; } return 0; }
syscall(60, main());'
refused FS4 "$SB" "(pp)[0][1] = 1, two subscript steps"
src FS5 'var FN = 5;
var FI = 0;
for (FI = 0; FI < 1; (FN) = 7) { FI = FI + 1; }
syscall(60, FN);'
refused FS5 "<source>:18:22: $PD \`FN = 7\`" "at top level"
src FS9 'fn g<T>(x: T): i64 { var n = 5; var i = 0; for (i = 0; i < 1; (n) = 7) { i = i + 1; } return n; }
fn main(): i64 { return g(1) + g<i32>(2) + g<i16>(3); }
syscall(60, main());'
refused FS9 "$PD \`n = 7\`" "a generic at three types: once"
src FS10 'fn main(): i64 { var s = P1 { 1 }; var i = 0; for (i = 0; i < 1; (s).a += 3) { i = i + 1; } for (i = 0; i < 1; (i) = 2) { i = i + 1; } zz = 1; return 0; }
syscall(60, main());'
refused FS10 "$FA" "two steps, then a statement's own error (undefined zz) still reported" 3
if ! grep -qF "undefined variable 'zz'" "$T/FS10.x86_64.err"; then bad "FS10 the later statement's error is missing"; fi
src FS6 'fn main(): i64 { var n = 5; var i = 0; for (i = 0; i < 1; (n + 1) = 7) { i = i + 1; } return n; }
syscall(60, main());'
refused FS6 "expected '=', got identifier 'n'" "control: (n + 1) = 7, a value, unchanged"
src FS7 'fn main(): i64 { var s = P1 { 1 }; var i = 0; for (i = 0; i < 1; (s).m()) { i = i + 1; } return 0; }
syscall(60, main());'
refused FS7 "expected '=', got identifier 's'" "control: (s).m(), a call, unchanged"
printf '%s\n' 'fn main(): i64 {' '    var n = 5;' '    var pn: *i64 = &n;' '    var i = 0;' '    for (i = 0; i < 1; (n) = 7) { i = i + 1; }' '    for (i = 0; i < 1; (*pn) += 1) { i = i + 1; }' '    for (i = 0; i < 1; (pn)[0] = 2) { i = i + 1; }' '    return n;' '}' > "$T/FS8.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/FS8.cyr" > /dev/null 2> "$T/FS8.err" || crc=$?
if [ "$crc" -ne 0 ] && [ "$(grep -c '^error' "$T/FS8.err" || true)" -eq 3 ] && grep -qF "<source>:5:24: $PD \`n = 7\`" "$T/FS8.err" \
   && grep -qF "<source>:6:24: $PD \`*pn += 1\`" "$T/FS8.err" && grep -qF "<source>:7:24: $SB" "$T/FS8.err"; then ok "FS8 --syntax-only refuses the D19 / D22 steps alike"
else bad "FS8 --syntax-only: rc $crc: $(grep '^error' "$T/FS8.err" | head -3 | tr '\n' '|')"; fi

# 6.7.16 (the s16 lane, met while landing the FS rows): --syntax-only refuses a store through parentheses as the build
# does — `(s).a = 1;`, `(s).a += 1;` (N8) and the step `(s).a = 3` (FS11) parsed silently under lint (rc 0), while its
# D19 / D22 / D60 siblings (PS11, FS8, Q9) are refused there; the rule reads no type.
printf '%s\n' 'struct P1 { a; }' 'fn main(): i64 { var s = P1 { 1 }; (s).a = 1; (s).a += 1; return s.a; }' 'syscall(60, main());' > "$T/N8.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/N8.cyr" > /dev/null 2> "$T/N8.err" || crc=$?
if [ "$crc" -ne 0 ] && [ "$(grep -c '^error' "$T/N8.err" || true)" -eq 2 ] && grep -qF "<source>:2:39: $FA" "$T/N8.err" \
   && grep -qF "<source>:2:50: $FA" "$T/N8.err"; then ok "N8 --syntax-only refuses (s).a = 1; and (s).a += 1; as the build does"
else bad "N8 --syntax-only: rc $crc: $(grep '^error' "$T/N8.err" | head -3 | tr '\n' '|')"; fi
printf '%s\n' 'struct P1 { a; }' 'fn main(): i64 { var s = P1 { 1 }; var i = 0; for (i = 0; i < 1; (s).a = 3) { i = i + 1; } return 0; }' > "$T/FS11.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/FS11.cyr" > /dev/null 2> "$T/FS11.err" || crc=$?
if [ "$crc" -ne 0 ] && [ "$(grep -c '^error' "$T/FS11.err" || true)" -eq 1 ] && grep -qF "<source>:2:69: $FA" "$T/FS11.err"; then ok "FS11 --syntax-only refuses the step (s).a = 3"
else bad "FS11 --syntax-only: rc $crc: $(grep '^error' "$T/FS11.err" | head -2 | tr '\n' '|')"; fi

# SO1 (6.8.0, met landing AGENT DEFAULT a12): a refused value inside a wrap that itself holds a wrap — `((b).v).z`,
# `(((b)).v).z` with `b` untyped — skips the rest of the chain from the OUTER wrap's `.`: `_pf_skip` read `_pf_e`, which
# the inner wrap's `_paren_field` had moved to its own `.`, so the skip ended on the outer `)`. The build's refusal
# latched the panic and hid it; --syntax-only (and the read of a never-called stub generic's body, `_unp_run`) said a
# false "expected ';', got ')'" on a file that parses. `_pf_value` puts its `.` back after the inside's parse.
# The fix reverted -> RED 1: SO1 (rc 1, "expected ';', got ')'" twice).
printf '%s\n' 'fn f(b): i64 { return ((b).v).z + 40; }' 'fn g(b): i64 { return (((b)).v).z + 40; }' \
  'fn main(): i64 { return 42; }' 'syscall(60, main());' > "$T/SO1.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/SO1.cyr" > /dev/null 2> "$T/SO1.err" || crc=$?
if [ "$crc" -eq 0 ] && [ "$(grep -c '^error' "$T/SO1.err" || true)" -eq 0 ]; then ok "SO1 --syntax-only: ((b).v).z and (((b)).v).z parse (no false \"expected ';'\")"
else bad "SO1 --syntax-only: rc $crc: $(grep '^error' "$T/SO1.err" | head -2 | tr '\n' '|')"; fi

# ⛔ 6.8.0 (AGENT DEFAULT a12) — A FIELD OR A METHOD AFTER PARENTHESES ON A GENERIC'S TYPE-PARAMETER VALUE reads as
# unwrapped (D24 (a) in a generic body). The stub scan (`_gs_use` / `_gs_cfield` / `_gs_bfield`, parse/fn/generic.cyr)
# and the bounded-site scan (`_bnd_sites` / `_bnd_fsite`, parse/fn/traits.cyr) read a T-typed name or a struct carrier
# only when a `.` follows it, so `fn gg<T>(h: T) { return (h).z + 40; }` kept its i64 base, whose parse refused the
# definition (*no struct type in scope for 'h'*), called or not, where `h.z` makes the base the stub and runs at
# T = H. Each chain is now read through the wrap (`_gw_read`): GP0 the review's repro verbatim, GP1-GP9 the shapes the
# review measured, GP10 `gg(5)` the stub's refusal with its note (the parse error before), GP11 6.8.0's D1 inside a
# generic body, GP12 / GP13 / GP15 the wraps' siblings (a carrier through `*` / nested wraps; the bounded field call
# `(b.v).show()` at a scalar T, `_pf_bsv`; a wrapped carrier T field forwarded, `_gs_cfv`), GP14 the bound's contract
# through a wrap, its note naming `b.v` / `h`, GP16 a never-called stub (SO1 above), GP17 `gg<i64>(5)` / `&gg`, GP18 a
# generic METHOD. GPK1 / GPK2 (green before: regression rows): a call's `(` is no wrap (`mkq(h).z`), `(h)` with no
# `.` after it is no use. Measured before (5ca892e23's compiler + this gate): RED GP0-GP18 on every leg, GPK green.
GH='struct E { t: i64; p: i64; }
struct H { z: i64; e: E; }
struct Box<T> { v: T; n: i64; }
trait Show { fn show(self): i64; }
trait Other { fn other(self): i64; }
impl Show for H { fn show(self): i64 { return self.z; } }
impl Show for i64 { fn show(self): i64 { return self; } }
fn mk(): H { var r: H; r.z = 2; r.e.t = 40; r.e.p = 1; return r; }
fn mkb(): Box<H> { var b: Box<H>; b.v = mk(); b.n = 0; return b; }
fn mkbi(): Box<i64> { var b: Box<i64>; b.v = 2; b.n = 0; return b; }
fn rdb<T>(x: T): i64 { return x.z; }
fn idt<T>(x: T): T { return x; }
struct K { k: i64; }
impl K { fn pick<T>(self, x: T): i64 { return x.z + self.k; } }
'
gsrc() { printf '%s%s\n' "$GH" "$2" > "$T/$1.cyr"; }
printf '%s\n' 'struct E { t: i64; p: i64; }' 'struct H { z: i64; e: E; }' \
  'fn mk(): H { var r: H; r.z = 2; r.e.t = 40; r.e.p = 1; return r; }' \
  'fn gg<T>(h: T): i64 { return (h).z + 40; } fn main(): i64 { return gg(mk()); } syscall(60, main());' > "$T/GP0.cyr"
runs GP0 42 "the review's repro verbatim: (h).z with h: T (no struct type in scope for 'h' before)"
gsrc GP1 'fn gg<T>(h: T): i64 { return ((h)).z + 40; } fn main(): i64 { return gg(mk()); } syscall(60, main());'
runs GP1 42 "((h)).z"
gsrc GP2 'fn gg<T>(h: *T): i64 { return (*h).z + 40; } fn main(): i64 { var a = mk(); return gg(&a); } syscall(60, main());'
runs GP2 42 "(*h).z with h: *T"
gsrc GP3 'fn gg<T>(h: *T): i64 { return (h).z + 40; } fn main(): i64 { var a = mk(); return gg(&a); } syscall(60, main());'
runs GP3 42 "(h).z with h: *T"
gsrc GP4 'fn gg<T>(b: Box<T>): i64 { return (b).v.z + 40; } fn main(): i64 { return gg(mkb()); } syscall(60, main());'
runs GP4 42 "(b).v.z with b: Box<T>"
gsrc GP5 'fn gg<T>(b: Box<T>): i64 { return (b.v).z + 40; } fn main(): i64 { return gg(mkb()); } syscall(60, main());'
runs GP5 42 "(b.v).z with b: Box<T>"
gsrc GP6 'fn gg<T>(h: T): i64 { var x: T = h; return (x).z + 40; } fn main(): i64 { return gg(mk()); } syscall(60, main());'
runs GP6 42 "(x).z with var x: T"
gsrc GP7 'fn gg<T>(h: T): i64 { return (h).e.t + 2; } fn main(): i64 { return gg(mk()); } syscall(60, main());'
runs GP7 42 "(h).e.t"
gsrc GP8 'fn gg<T>(h: T): i64 { var y: E = (h).e; return y.t + 2; } fn main(): i64 { return gg(mk()); } syscall(60, main());'
runs GP8 42 "var y: E = (h).e;"
gsrc GP9 'fn gg<T: Show>(h: T): i64 { return (h).show(); } fn main(): i64 { return gg(mk()) + gg(40); } syscall(60, main());'
runs GP9 42 "(h).show() with T: Show, at T = H and T = i64"
GS="generic 'gg' has no i64 (or other scalar) instance"
gsrc GP10 'fn gg<T>(h: T): i64 { return (h).z + 40; } fn main(): i64 { return gg(5); } syscall(60, main());'
refused GP10 "<source>:15:71: $GS" "gg(5): the stub's refusal (no struct type in scope for 'h' at the definition before)"
for leg in $(legs); do
    grep -qF "note: <source>:15:31: 'gg' takes a field of a value typed by its type parameter" "$T/GP10.$leg.err" \
      || bad "GP10 ($leg): no note naming (h).z's line: $(grep 'note' "$T/GP10.$leg.err" | head -1 || true)"
done
gsrc GP11 'fn gg<T>(h: T): i64 { var y = 0; y = (h).e; return y; } fn main(): i64 { return gg(mk()); } syscall(60, main());'
refused GP11 "cannot assign 'y' from '(h).e', which is the struct 'E' - declare 'y: E' or bind a field" "6.8.0's D1 in a generic body: y = (h).e;"
gsrc GP12 'fn g1<T>(b: Box<T>): i64 { return ((b).v).z + 5; }
fn g2<T>(b: Box<T>): i64 { return ((b)).v.z + 5; }
fn g3<T>(pb: *Box<T>): i64 { return (*pb).v.z + 5; }
fn g4<T>(pb: *Box<T>): i64 { return (pb.v).z + 5; }
fn g5<T>(pb: *Box<T>): i64 { return (pb).v.z + 5; }
fn g6<T>(h: T): i64 { return ((h).e).t - 33; }
fn main(): i64 { var b = mkb(); return g1(b) + g2(b) + g3(&b) + g4(&b) + g5(&b) + g6(mk()); } syscall(60, main());'
runs GP12 42 "((b).v).z, ((b)).v.z, (*pb).v.z, (pb.v).z, (pb).v.z, ((h).e).t"
gsrc GP13 'fn s1<T: Show>(b: Box<T>): i64 { return (b).v.show(); }
fn s2<T: Show>(b: Box<T>): i64 { return (b.v).show(); }
fn s3<T: Show>(b: Box<T>): i64 { return ((b).v).show(); }
fn s4<T: Show>(h: T): i64 { return ((h)).show(); }
fn s5<T: Show>(h: T): i64 { var y = h; return (y).show(); }
fn main(): i64 { var b = mkb(); var bi = mkbi(); return s1(b) + s1(bi) + s2(b) + s2(bi) + s3(b) + s3(bi) + s4(mk()) + s4(24) + s5(mk()) + s5(2); } syscall(60, main());'
runs GP13 42 "(b).v.show(), (b.v).show(), ((b).v).show(), ((h)).show(), (y).show() at T = H and T = i64"
gsrc GP14 'fn gg<T: Show>(b: Box<T>): i64 { return (b.v).other(); } fn main(): i64 { return 0; } syscall(60, main());'
refused GP14 "<source>:15:47: method 'other' is not in the bound on type parameter 'T'" "(b.v).other(): the bound's contract, once (+ 'not a struct' before)"
gsrc GP14b 'fn gg<T: Show>(h: T): i64 { return (h).other(); } fn ff<T: Show>(b: Box<T>): i64 { return (b).v.other(); } fn main(): i64 { return 0; } syscall(60, main());'
refused GP14b "<source>:15:40: method 'other' is not in the bound on type parameter 'T'" "(h).other(), (b).v.other(): the contract at each" 2
for leg in $(legs); do
    grep -qF "call only its traits' methods on 'b.v', or add" "$T/GP14.$leg.err" || bad "GP14 ($leg): the note does not name 'b.v'"
    grep -qF "call only its traits' methods on 'h', or add" "$T/GP14b.$leg.err" || bad "GP14b ($leg): the note does not name 'h'"
    grep -qF "call only its traits' methods on 'b.v', or add" "$T/GP14b.$leg.err" || bad "GP14b ($leg): the note does not name 'b.v'"
done
gsrc GP15 'fn f1<T>(b: Box<T>): i64 { return rdb((b).v); }
fn f2<T>(b: Box<T>): i64 { var r = idt((b).v); return r.z; }
fn f3<T>(b: Box<T>, k: K): i64 { return k.pick((b).v); }
fn f4<T>(b: Box<T>): i64 { return rdb(((b).v)); }
fn f5<T>(pb: *Box<T>): i64 { return rdb((*pb).v); }
fn f6<T>(b: Box<T>): i64 { return rdb(((b)).v); }
fn main(): i64 { var b = mkb(); var k: K; k.k = 30; return f1(b) + f2(b) + f3(b, k) + f4(b) + f5(&b) + f6(b); } syscall(60, main());'
runs GP15 42 "rdb((b).v), idt((b).v), k.pick((b).v), rdb(((b).v)), rdb((*pb).v), rdb(((b)).v) forward T"
gsrc GP16 'fn gn<T>(b: Box<T>): i64 { return ((b).v).z + 40; } fn main(): i64 { return 42; } syscall(60, main());'
runs GP16 42 "a never-called ((b).v).z: the stub, its body read for syntax only (SO1)"
gsrc GP17 'fn gg<T>(h: T): i64 { return (h).z + 40; } fn main(): i64 { var f = &gg; return gg<i64>(5); } syscall(60, main());'
refused GP17 "<source>:15:72: $GS" "&gg, gg<i64>(5): the stub's refusal at each" 2
# GP19 6.8.5: GP4's twin at a scalar, whose words the scan's reading of `(b).v` decides (GDR13's note)
gsrc GP19 'fn gg<T>(b: Box<T>): i64 { return (b).v.z + 40; }
fn main(): i64 { var b: Box<i64>; b.v = 5; return gg(b); } syscall(60, main());'
refused GP19 "<source>:16:54: $GS" "gg(b) with b: Box<i64>, (b).v.z: the stub's refusal at the call"
gsrc GP18 'impl K { fn rd<T>(self, h: T): i64 { return (h).z + self.k; } }
fn main(): i64 { var k: K; k.k = 40; return k.rd(mk()); } syscall(60, main());'
runs GP18 42 "a generic method: k.rd(mk()) with (h).z"
gsrc GP18b 'impl K { fn rd<T>(self, h: T): i64 { return (h).z + self.k; } }
fn main(): i64 { var k: K; k.k = 40; return k.rd(5); } syscall(60, main());'
refused GP18b "generic 'K.rd' has no i64 (or other scalar) instance" "k.rd(5): the stub method's refusal"
gsrc GPK1 'fn mkq<T>(x: T): H { return mk(); } fn gg<T>(h: T): i64 { return mkq(h).z + 40; } fn main(): i64 { return gg(5); } syscall(60, main());'
runs GPK1 42 "regression: mkq(h).z reads the call's result, h no struct use (green before)"
gsrc GPK2 'fn gg<T>(h: T): i64 { return (h) + 40; } fn main(): i64 { return gg(2); } syscall(60, main());'
runs GPK2 42 "regression: (h) with no field after it (green before)"
# GPD / GDR (6.8.0, AGENT DEFAULT a19 — the coordinator's, 2026-12-20): A DEREFERENCE OF A POINTER TO T FORWARDS T, as a
# T-typed name does. Every instance binds `rdb(*h)` with `h: *T` as `rdb(y)` with `var y: T = *h;` (T = H calls
# `rdb$H`), but the stub scan's forward readers (`_gs_arg_named`, `_gs_carries`, `_gs_cbind`) took a value of T only as
# a T-typed name or a carrier's T field: `fn gg<T>(h: *T) { return rdb(*h) + 40; }` kept its i64 base, whose `rdb(*h)`
# binds i64 — refused at the definition, called or not ("generic 'rdb' has no i64 ..."). A `*` is still a wrap's only
# as `(*pb)` (`_gs_cfv_star`, the typing review's 7a6ed4384); a dereference has its own reader (`_gs_dref`, parse/fn/
# def.cyr): `*` k times, through wraps, of a name declared `*` k times then T; `*` of a carrier's `v: *T` field; and in
# a carrier position `*` k times of a carrier declared with k `*`s (its value). GPD1-GPD5 (the review's rows, which
# pinned the refusal) now run: `rdb(*b.v)` / `rdb((*b.v))` with `v: *T`, called or never called, and `rdb(*h)`. GDR0 the
# brief's repro (H 24 B, z = 2), GDR1-GDR9 the class, GDRA the crossos values file, GDR10-GDR12 a scalar call refused as
# the stub with its note, GDK1-GDK6 (regression rows, green before) the shapes that are no value of T and stay refused
# at the definition: `*h` of an `h: T`, `*pp` of a `pp: **T` (a `*T`: no instance binds a `p: *U` through it), `*b.v`
# of a `v: T` field, `*h + 0`, `*y` of an untyped `var y = h;`, a closure's own `|h|`. Measured before (T6's head
# 039200b0d and its compiler, this gate): RED GPD1-GPD5, GDR0-GDR12 and GDRA on every leg; GDK1-GDK6 green.
# GDK7 / GDK8 (regression rows, green before): `*p` in a carrier position is a value of T only when p is one of the
# scan's carriers where it sits (`_gs_dref`'s `_gcr_live` test) — `gx(*p)` with `p: *Box<H>`, a CONCRETE carrier, is
# no forward: gg keeps its i64 base and runs (GDK7: without the test gg became a stub and `gg(5, &b)` was refused), and
# with `p: *i64` stays refused naming gx at the definition (GDK8: without the test it compiled, until 6.8.1's check of
# a never-called body refused it too). M-DR7.
GD='struct H { z: i64; w: i64; }
struct Box<T> { v: *T; k: i64; }
fn rdb<T>(x: T): i64 { return x.z; }
'
GDM='fn main(): i64 { var h: H; h.z = 2; var b: Box<H>; b.v = &h; return gg(b); } syscall(60, main());'
printf '%sfn gg<T>(b: Box<T>): i64 { return rdb(*b.v) + 40; }\n%s\n' "$GD" "$GDM" > "$T/GPD1.cyr"
runs GPD1 42 "rdb(*b.v) with v: *T, called (refused at the definition before)"
printf '%sfn gg<T>(b: Box<T>): i64 { return rdb((*b.v)) + 40; }\n%s\n' "$GD" "$GDM" > "$T/GPD2.cyr"
runs GPD2 42 "rdb((*b.v)) with v: *T, called"
printf '%sfn gg<T>(b: Box<T>): i64 { return rdb(*b.v) + 40; }\nfn main(): i64 { return 42; } syscall(60, main());\n' "$GD" > "$T/GPD3.cyr"
runs GPD3 42 "rdb(*b.v), never called: the stub"
printf '%sfn gg<T>(b: Box<T>): i64 { return rdb((*b.v)) + 40; }\nfn main(): i64 { return 42; } syscall(60, main());\n' "$GD" > "$T/GPD4.cyr"
runs GPD4 42 "rdb((*b.v)), never called"
printf '%sfn gg<T>(h: *T): i64 { return rdb(*h) + 40; }\nfn main(): i64 { var h: H; h.z = 2; return gg(&h); } syscall(60, main());\n' "$GD" > "$T/GPD5.cyr"
runs GPD5 42 "rdb(*h) with h: *T"
printf '%s\n' 'struct H { x: i64; y: i64; z: i64; }' 'fn rdb<T>(x: T): i64 { return x.z; }' \
  'fn gg<T>(h: *T): i64 { return rdb(*h) + 40; }' \
  'fn main(): i64 { var h: H = H { 1, 1, 2 }; return gg(&h); } syscall(60, main());' > "$T/GDR0.cyr"
runs GDR0 42 "the brief's repro: gg(&h) with rdb(*h), H 24 B (refused at gg's definition before)"
GE='include "lib/alloc.cyr"
struct H { x: i64; y: i64; z: i64; }
struct Pt { a: i64; y: i64; }
struct Box<T> { v: T; k: i64; }
struct PBox<T> { v: *T; k: i64; }
struct K { k: i64; }
impl K { fn pick<T>(self, x: T): i64 { return x.z + self.k; } }
fn rdb<T>(x: T): i64 { return x.z; }
fn idt<U>(x: U): U { return x; }
fn gx<T>(b: Box<T>): i64 { return b.v.y; }
fn gvb<U>(b: Box<U>): Box<U> { return b; }
fn mk1<T>(x: T): Box<T> { var b: Box<T>; b.v = x; b.k = 0; return b; }
'
esrc() { printf '%s%s\n' "$GE" "$2" > "$T/$1.cyr"; }
GDW='fn g1<T>(h: *T): i64 { return rdb((*h)); }
fn g2<T>(h: *T): i64 { return rdb(*(h)); }
fn g3<T>(h: *T): i64 { return rdb(((*h))) + rdb(*((h))) + rdb((*(h))); }
fn g4<T>(h: *T): i64 { var p: *T = h; return rdb(*p); }
fn g5<T>(h: *T, w: *T): i64 { return rdb(*h) * rdb(*w); }'
esrc GDR1 "$GDW
fn main(): i64 { var h: H = H { 1, 1, 2 }; return g1(&h) + g2(&h) + g3(&h) + g4(&h) + g5(&h, &h) * 7 + 2; } syscall(60, main());"
runs GDR1 42 "rdb((*h)), rdb(*(h)), rdb(((*h))), rdb(*((h))), rdb((*(h))), rdb(*p) with var p: *T, two *T"
esrc GDR2 "$GDW
fn f1<T>(b: PBox<T>): i64 { return rdb(*(b.v)) + rdb(*(b).v); }
fn f2<T>(pb: *PBox<T>): i64 { return rdb(*pb.v) + rdb(*(*pb).v); }
fn main(): i64 { return 42; } syscall(60, main());"
runs GDR2 42 "never called: each forwarder is a stub (its base was refused before)"
esrc GDR3 'fn gg<T>(h: *T, k: K): i64 { return k.pick(*h); }
fn main(): i64 { var h: H = H { 1, 1, 2 }; var k: K; k.k = 40; return gg(&h, k); } syscall(60, main());'
runs GDR3 42 "k.pick(*h): into a stub generic method"
esrc GDR4 'fn gg<T>(h: *T): i64 { var r = idt(*h); return r.z + 20; }
fn ff<T>(b: PBox<T>): i64 { var r = idt(*b.v); return r.z + 18; }
fn main(): i64 { var h: H = H { 1, 1, 2 }; var b: PBox<H>; b.v = &h; b.k = 0; return gg(&h) + ff(b); } syscall(60, main());'
runs GDR4 42 "var r = idt(*h); and idt(*b.v): r typed by T (\`_gs_cbind\`)"
esrc GDR5 'fn gg<T>(h: *T): i64 { return gx(*h) + 20; }
fn ff<T>(h: *T): i64 { return gx(mk1(*h)) + 18; }
fn main(): i64 { var p: Pt = Pt { 1, 2 }; var b: Box<Pt>; b.v = p; b.k = 0; var h: H = H { 1, 2, 2 }; return gg(&b) + ff(&h); } syscall(60, main());'
runs GDR5 42 "gx(*h) at T = Box<Pt> (the carrier position), gx(mk1(*h))"
esrc GDR6 'fn gg<T>(pp: **T): i64 { return rdb(**pp) + 40; }
fn main(): i64 { var h: H = H { 1, 1, 2 }; var p: *H = &h; return gg(&p); } syscall(60, main());'
runs GDR6 42 "rdb(**pp) with pp: **T"
esrc GDR7 'fn gg<T>(pb: *PBox<T>): i64 { return rdb(*pb.v) + 20; }
fn ff<T>(b: PBox<T>): i64 { return rdb(*(b.v)) + 18; }
fn main(): i64 { var h: H = H { 1, 1, 2 }; var b: PBox<H>; b.v = &h; b.k = 0; return gg(&b) + ff(b); } syscall(60, main());'
runs GDR7 42 "rdb(*pb.v) with pb: *PBox<T>, rdb(*(b.v))"
esrc GDR8 'fn gg<T>(pb: *Box<T>): i64 { return gx(*pb) + 20; }
fn ff<T>(pb: *Box<T>): i64 { var r = gvb(*pb); return r.v.y + 18; }
fn main(): i64 { var p: Pt = Pt { 1, 2 }; var b: Box<Pt>; b.v = p; b.k = 0; return gg(&b) + ff(&b); } syscall(60, main());'
runs GDR8 42 "gx(*pb) with pb: *Box<T>: the carrier's value; var r = gvb(*pb);"
esrc GDR9 'fn gg<T>(h: *T): i64 { return rdb(*h); }
fn ff<T>(h: *T): i64 { return gg(h) + 20; }
fn main(): i64 { var h: H = H { 1, 1, 2 }; return ff(&h) + gg<H>(&h) * 9 + 2; } syscall(60, main());'
runs GDR9 42 "a forwarder of a forwarder; gg<H>(&h)"
cp tests/tcyr/crossos/generic_deref_forward.tcyr "$T/GDRA.cyr"
runs GDRA 0 "tests/tcyr/crossos/generic_deref_forward.tcyr"
esrc GDR10 'fn gg<T>(h: *T): i64 { return rdb(*h) + 40; }
fn main(): i64 { var v = 5; return gg(&v); } syscall(60, main());'
refused GDR10 "<source>:14:39: generic 'gg' has no i64 (or other scalar) instance" "gg(&v), a scalar pointer: the stub's refusal (rdb's at gg's definition before)"
for leg in $(legs); do
    grep -qF "note: <source>:13:31: 'gg' forwards its type parameter to 'rdb'" "$T/GDR10.$leg.err" \
      || bad "GDR10 ($leg): no note naming rdb(*h)'s line: $(grep 'note' "$T/GDR10.$leg.err" | head -1 || true)"
done
esrc GDR11 'fn gg<T>(h: *T): i64 { return rdb(*h) + 40; }
fn main(): i64 { var v = 5; var f = &gg; return gg<i64>(&v); } syscall(60, main());'
refused GDR11 "<source>:14:40: generic 'gg' has no i64 (or other scalar) instance" "&gg, gg<i64>(&v): the stub's refusal at each" 2
esrc GDR12 'fn gg<T>(pb: *Box<T>): i64 { return gx(*pb) + 40; }
fn main(): i64 { var b: Box<i64>; b.v = 5; b.k = 0; return gg(&b); } syscall(60, main());'
refused GDR12 "<source>:14:63: generic 'gg' has no i64 (or other scalar) instance" "gg(&b) with b: Box<i64>: the stub's refusal"
# GDR13, GDR14 6.8.5: a generic is no longer refused at an i64 nobody calls it at, so GDR4 and GDR8 run without the
# scan's reading of the dereference. What it still decides is the words at a call with a scalar: the refusal at the call.
esrc GDR13 'fn gg<T>(h: *T): i64 { var r = idt(*h); return r.z + 20; }
fn main(): i64 { var v = 5; return gg(&v); } syscall(60, main());'
refused GDR13 "<source>:14:39: generic 'gg' has no i64 (or other scalar) instance" "gg(&v), var r = idt(*h) typed by T: the stub's refusal at the call"
esrc GDR14 'fn gg<T>(pb: *Box<T>): i64 { var r = gvb(*pb); return r.v.y + 18; }
fn main(): i64 { var b: Box<i64>; b.v = 5; b.k = 0; return gg(&b); } syscall(60, main());'
refused GDR14 "<source>:14:63: generic 'gg' has no i64 (or other scalar) instance" "gg(&b) with b: Box<i64>, var r = gvb(*pb) typed by T: the stub's refusal at the call"
GDK="generic 'rdb' has no i64 (or other scalar) instance"
esrc GDK1 'fn gg<T>(h: T): i64 { return rdb(*h) + 40; } fn main(): i64 { return 42; } syscall(60, main());'
refused GDK1 "<source>:13:34: $GDK" "regression: rdb(*h) with h: T — no value of T"
esrc GDK2 'fn gg<T>(pp: **T): i64 { return rdb(*pp) + 40; } fn main(): i64 { return 42; } syscall(60, main());'
refused GDK2 "<source>:13:37: $GDK" "regression: rdb(*pp) with pp: **T — a *T"
esrc GDK3 'fn gg<T>(b: Box<T>): i64 { return rdb(*b.v) + 40; } fn main(): i64 { return 42; } syscall(60, main());'
refused GDK3 "<source>:13:39: $GDK" "regression: rdb(*b.v) with v: T"
esrc GDK4 'fn gg<T>(h: *T): i64 { return rdb(*h + 0) + 40; } fn main(): i64 { return 42; } syscall(60, main());'
refused GDK4 "<source>:13:35: $GDK" "regression: rdb(*h + 0)"
esrc GDK5 'fn gg<T>(h: *T): i64 { var y = h; return rdb(*y) + 40; } fn main(): i64 { return 42; } syscall(60, main());'
refused GDK5 "<source>:13:46: $GDK" "regression: rdb(*y) of an untyped var y = h;"
esrc GDK6 'fn gg<T>(h: *T): i64 { var f = |h| rdb(*h); return 40; } fn main(): i64 { return 42; } syscall(60, main());'
refused GDK6 "<source>:13:40: $GDK" "regression: |h| rdb(*h), the closure's own h"
esrc GDK7 'fn gg<T>(h: T, p: *Box<H>): i64 { return gx(*p) + 40; }
fn main(): i64 { var hh: H = H { 0, 2, 0 }; var b: Box<H>; b.v = hh; b.k = 0; return gg(5, &b); } syscall(60, main());'
runs GDK7 42 "regression: gx(*p) with p: *Box<H>, a concrete carrier — no forward of T (gg keeps its i64 base)"
esrc GDK8 'fn gg<T>(h: T, p: *i64): i64 { return gx(*p) + h; } fn main(): i64 { return 42; } syscall(60, main());'
refused GDK8 "<source>:13:42: generic 'gx' has no i64 (or other scalar) instance" "regression: gx(*p) with p: *i64 — no carrier, refused at the definition"
# PD (6.8.0, met beside a19; 6.7.14's D24 (a)): A CHAIN AFTER A HEAD IN PARENTHESES IS A POINTER SOURCE AS UNWRAPPED —
# `*(b).v` is `*b.v`. The typed-pointer reader every dereference, pointer source and `Str` handle consumer asks
# (`_hl_pchain`, parse/decl/handle.cyr) read a chain only from a name or a call, so with `v: *H` the wrapped spellings
# were typed as an untyped word: PD1 / PD3 / PD7 / PD9 bound a handle to H's first word (SIGSEGV, 139), PD2 / PD8 stored
# a word (49; PD2 with a false *assigning non-pointer to typed pointer*), PD4 / PD5 / PD6 were refused, PD10 (`*(w).s`
# of a `Str` field) bound the data pointer, PD11 (`rdb(*(b).v)` in a generic) bound i64, and PDK1 / PDK2 compiled a
# `*H` into a `*Q` / an H into a Q where `b.v` is refused. Each now reads as its unwrapped spelling (`_hl_ppchain`: the
# head typed as `_pf_ty` types it, then its steps; `_hl_cw` and `_hl_psrc` let a head in parentheses through). PDA the
# crossos values file. Measured before (the a19 commit 0226d02b5 and its compiler, this gate): RED PD1-PD11, PDK1,
# PDK2, PDA on every leg.
PDH='include "lib/alloc.cyr"
include "lib/str.cyr"
struct H { x: i64; y: i64; z: i64; }
struct Q { a: i64; b: i64; c: i64; d: i64; }
struct QB { v: *H; pp: **H; k: i64; }
struct W { s: Str; k: i64; }
struct PBox<T> { v: *T; k: i64; }
fn take(h: H): i64 { return h.z; }
fn takeq(p: *Q): i64 { return p.a; }
fn mk(): H { var h: H = H { 7, 7, 9 }; return h; }
fn rdb<T>(x: T): i64 { return x.z; }
'
PDM='fn main(): i64 { var h: H = H { 1, 1, 2 }; var hp: *H = &h; var b: QB; b.v = &h; b.pp = &hp; b.k = 0; return f(b, &b); } syscall(60, main());'
psrc() { printf '%sfn f(b: QB, pb: *QB): i64 { %s }\n%s\n' "$PDH" "$2" "$PDM" > "$T/$1.cyr"; }
psrc PD1 'var y: H = *(b).v; var u: H = *((b)).v; var w: H = *(*pb).v; var q: H = *(pb).v; return y.z + u.z + w.z + q.z + 34;'
runs PD1 42 "var y: H = *(b).v; *((b)).v; *(*pb).v; *(pb).v (139 before)"
psrc PD2 'var y: H = mk(); y = *(b).v; return y.z + 40;'
runs PD2 42 "y = *(b).v; (49 and a false warning before)"
for leg in $(legs); do
    if grep -q '^warning' "$T/PD2.$leg.err"; then bad "PD2 ($leg): a warning: $(grep '^warning' "$T/PD2.$leg.err" | head -1)"; fi
done
psrc PD3 'return take(*(b).v) + 40;'
runs PD3 42 "take(*(b).v), a by-value H (139 before)"
psrc PD4 'return (*(b).v).z + (*(*pb).v).y + 39;'
runs PD4 42 "(*(b).v).z, (*(*pb).v).y (refused 'not a struct' before)"
psrc PD5 'var g: H = H { 5, 5, 2 }; *(b).v = g; return b.v.x + 37;'
runs PD5 42 "*(b).v = g; stores the whole H (refused before)"
psrc PD6 'var y: H = gh(b); return y.z + 40; } fn gh(b: QB): H { return *(b).v;'
runs PD6 42 "return *(b).v; from a : H fn (refused before)"
psrc PD7 'var y: H = *((b).v + 0); var u: H = *((b).v); return y.z + u.z + 38;'
runs PD7 42 "*((b).v + 0), *((b).v) (139 before)"
psrc PD8 'var l: H = mk(); l = (b).v; return l.z + 40;'
runs PD8 42 "l = (b).v; copies the H it points at, as l = b.v; (49 before)"
psrc PD9 'var y: H = **(b).pp; var q: *H = *(b).pp; return y.z + q.z + 38;'
runs PD9 42 "**(b).pp, *(b).pp with pp: **H (139 before)"
printf '%sfn f(w: W, pw: *W): i64 { var t: Str = *(w).s; return str_len(t) + str_len(*(w).s) + (*(*pw).s).len + 33; }\nfn main(): i64 { var w: W; w.s = str_from("abc"); w.k = 0; return f(w, &w); } syscall(60, main());\n' "$PDH" > "$T/PD10.cyr"
runs PD10 42 "*(w).s, *(*pw).s of a Str field: the header (6.8.0's a13 through a wrap)"
psrc PD11 'var p2: PBox<H>; p2.v = b.v; p2.k = 0; return gg(p2) + g2(&p2) + 38; }
fn gg<T>(b: PBox<T>): i64 { return rdb(*(b).v); }
fn g2<T>(pb: *PBox<T>): i64 { return rdb(*(*pb).v);'
runs PD11 42 "rdb(*(b).v), rdb(*(*pb).v) in a generic: T = H (a19's forward, its instance)"
cp tests/tcyr/crossos/paren_chain_pointer_source.tcyr "$T/PDA.cyr"
runs PDA 0 "tests/tcyr/crossos/paren_chain_pointer_source.tcyr"
psrc PDK1 'return takeq((b).v) + 41;'
refused PDK1 "cannot pass '(b).v' to a parameter of a different struct type in a call to 'takeq'" "takeq((b).v), a *H into a *Q: refused as takeq(b.v) is (compiled before)"
psrc PDK2 'var y: Q = *(b).v; return 40;'
refused PDK2 "cannot copy '*(b).v' into a variable of a different struct/vector type: 'y'" "var y: Q = *(b).v; refused as *b.v is (compiled before)"
# GR (6.8.0, met beside a12): 6.7.17's D1 refuses, at the definition, called or not, a use of a T-typed name REBOUND where
# it sits (`|x| x.z`, `for x in ..`) in a stub's skipped base, at the parser's token in its words (`_rbs_use`); the
# wrapped spelling was read nowhere, so a never-called stub compiled `|x| (x).z`, `((x)).z`, `(x).m()`, `(x).z;`,
# `for x in 0..2 { (x).z }`, `(x).m<i64>(1)` and `(*x).z`, each refused by an instance. GR1: each now refused once, as
# the instance refuses it (`(*x).z` in the paren-value's words). GR2: a destination inside a statement's parentheses
# keeps the parse's own refusal alone (a called stub: one error, not the skip's beside it). Measured before (the a12
# commit's compiler): GR1 built (rc 0); GR2 green (a regression row against `_rbs_use` reporting it).
printf '%s\n' 'struct H { z: i64; }' \
  'fn g1<T>(x: T): i64 { var q = x.z; var f = |x| (x).z; return q; }' \
  'fn g2<T>(x: T): i64 { var q = x.z; var f = |x| ((x)).z; return q; }' \
  'fn g3<T>(x: T): i64 { var q = x.z; var f = |x| (x).m(); return q; }' \
  'fn g4<T>(x: T): i64 { var q = x.z; var f = |x| { (x).z; return 1; }; return q; }' \
  'fn g5<T>(x: T): i64 { var q = x.z; for x in 0..2 { q = q + (x).z; } return q; }' \
  'fn g6<T>(x: T): i64 { var q = x.z; var f = |x| (x).m<i64>(1); return q; }' \
  'fn g7<T>(x: T): i64 { var q = x.z; var f = |x| (*x).z; return q; }' \
  'fn main(): i64 { return 42; }' 'syscall(60, main());' > "$T/GR1.cyr"
NS="no struct type in scope for 'x'; a"
refused GR1 "<source>:2:53: $NS '.field' access needs its struct declaration" "never-called: (x).z, ((x)).z, (x).m(), (x).z;, (x).z in a for, (x).m<i64>(1), (*x).z on a rebound x" 7
for leg in $(legs); do
    for at in "3:55: $NS '.field' access" "4:53: $NS method call" "5:55: $NS '.field' access" "6:65: $NS '.field' access" \
              "7:58: $NS method call" "8:52: a field is read only from a struct value - the value in these parentheses"; do
        grep -qF "error:<source>:$at" "$T/GR1.$leg.err" || bad "GR1 ($leg): no refusal $at"
    done
done
# GR3 (6.8.1): with no room in the struct table for the uncalled-body check's own structs, the definition's scan
# still says GR1's seven by itself (with room, the check says them too, in the same words: `# mutant:` M-GR1 is red here
# alone). The program has the table's whole number of structs, which the compiler gives (CYRIUS_STATS=1): 1,010 written
# here left the check its room from 6.8.9 on, where the table holds 2,047 (1,024 before). CHANGELOG [6.8.9]
SMAX=$(printf 'syscall(60, 0);\n' | CYRIUS_STATS=1 timeout 60 "$CC" 2>&1 > /dev/null | sed -n 's|^ *structs: *[0-9]* / \([0-9][0-9]*\)$|\1|p') || true
[ "${SMAX:-0}" -ge 1000 ] || { bad "GR3: the compiler does not say how many structs it holds: '$SMAX'"; SMAX=1000; }
{ awk -v n="$SMAX" 'BEGIN { for (i = 1; i < n; i++) printf "struct S%d { a; } ", i }'; cat "$T/GR1.cyr"; } > "$T/GR3.cyr"
refused GR3 "<source>:2:53: $NS '.field' access needs its struct declaration" "GR1's seven with a full struct table" 7
printf '%s\n' 'struct H { z: i64; }' \
  'fn g8<T>(x: T): i64 { var q = x.z; var f = |x| { (x).z = 1; return 1; }; return q; }' \
  'fn mk(): H { var r: H; r.z = 2; return r; }' \
  'fn main(): i64 { return g8(mk()); }' 'syscall(60, main());' > "$T/GR2.cyr"
refused GR2 "<source>:2:53: cannot assign to a field after parentheses" "a called stub's (x).z = 1;: the store's refusal alone (regression)"

# 6.7.20 (met by the fe lane landing issues/archived/2026-11-16-must-use-warns-on-question-mark-propagation.md): a postfix `?` on a
# parenthesised method call STATEMENT propagates as the unwrapped `s.m(x)?;` does — `(s).chk(x)?;`, `(*p).chk(x)?;`,
# `(mk()).chk(x)?;` (a #must_use method: silent, as `s.m(x)?;`), and a method with no `: Result` on its return. It was
# "expected ';', got '?'" (`_stmt_paren_field` stepped `;` after the factor, without the statement's `?` tail). QS2: a
# discarded `(s).chk(x);` still warns, once. The tree before the fix -> QS1 RED on every leg (four refusals).
printf '%s\n' 'include "lib/result.cyr"' 'struct St { a; }' 'var G = 0;' 'impl St {' '    #must_use' \
  '    fn chk(self, x): Result { if (x < 0) { return Err(9); } G = G + 1; return Ok(x * 2); }' \
  '    fn bx(self, x) { if (x < 0) { return Err(5); } G = G + 100; return Ok(x); }' '}' \
  'fn mk(): St { var t: St = St { 3 }; return t; }' \
  'fn o1(x): Result { var s = St { 1 }; (s).chk(x)?; return Ok(x + 1); }' \
  'fn o3(x): Result { var s = St { 1 }; (s).bx(x)?; return Ok(x + 1); }' \
  'fn o4(x): Result { var s = St { 1 }; var p: *St = &s; (*p).chk(x)?; return Ok(x + 1); }' \
  'fn o5(x): Result { (mk()).chk(x)?; return Ok(x + 1); }' \
  'var t, v = o1(0 - 1);' 'var t2, v2 = o1(3);' 'var t5, v5 = o3(0 - 1);' 'var t6, v6 = o3(3);' \
  'var t7, v7 = o4(0 - 1);' 'var t8, v8 = o4(3);' 'var t9, v9 = o5(0 - 1);' 'var ta, va = o5(3);' \
  'syscall(60, v + v2 * 10 + v5 + v6 * 10 + v7 + v8 + v9 + va + G);' > "$T/QS1.cyr"
runs QS1 223 "(s).chk(x)?; (*p).chk(x)?; (mk()).chk(x)?; (s).bx(x)?; propagate (expected ';', got '?' before)"
for leg in $(legs); do
    if [ "$(grep -c '^warning' "$T/QS1.$leg.err" || true)" -ne 0 ]; then bad "QS1 ($leg): a warning: $(grep '^warning' "$T/QS1.$leg.err" | head -1)"; fi
done
printf '%s\n' 'include "lib/result.cyr"' 'struct St { a; }' 'impl St {' '    #must_use' \
  '    fn chk(self, x): Result { if (x < 0) { return Err(9); } return Ok(x * 2); }' '}' \
  'fn o6(x): Result { var s = St { 1 }; (s).chk(x); return Ok(x + 1); }' \
  'var t, v = o6(3);' 'syscall(60, v);' > "$T/QS2.cyr"
rows=$((rows + 1))
crc=0; "$CC" < "$T/QS2.cyr" > "$T/QS2.bin" 2> "$T/QS2.err" || crc=$?
if [ "$crc" -eq 0 ] && [ "$(grep -c '^warning' "$T/QS2.err" || true)" -eq 1 ] \
   && grep -qF "warning:<source>:7:48: #must_use result of 'St.chk' is discarded" "$T/QS2.err"; then ok "QS2 a discarded (s).chk(x); still warns"
else bad "QS2 (s).chk(x);: rc $crc: $(grep -E '^(warning|error)' "$T/QS2.err" | head -3 | tr '\n' '|')"; fi
# QS3 (the 6.7.20 fe review): the `?` tail is taken only by a chain ENDING at a method call. A call-free field read
# through parentheses followed by `?` stays refused as in 6.7.19 (6.7.15's D60: a field read alone is not a statement):
# `(s).a?;`, `(*p).a?;`, `(mkq()).a?;`, `(s).t.b?;`, and `(s).me().a?;` (a field read after the call) — each "expected
# ';', got '?'" at its `?`. The first QS1 commit took the tail for any chain: all five built (rc 0) and the value-form
# `?` read the field's word as a Result pointer (SIGSEGV). Measured: CYCC = the lane's cycc before the fix -> QS3 RED
# (x86_64, pe).
printf '%s\n' 'include "lib/result.cyr"' 'struct Tq { b; }' 'struct Sq { a; t: Tq; }' 'impl Sq {' \
  '    fn me(self): *Sq { return self; }' '}' 'fn mkq(): Sq { var s: Sq; s.a = 1; return s; }' \
  'fn q1(x): Result { var s: Sq; s.a = 1; (s).a?; return Ok(4); }' \
  'fn q2(x): Result { var s: Sq; var p: *Sq = &s; (*p).a?; return Ok(4); }' \
  'fn q3(x): Result { (mkq()).a?; return Ok(4); }' \
  'fn q4(x): Result { var s: Sq; s.t.b = 1; (s).t.b?; return Ok(4); }' \
  'fn q5(x): Result { var s: Sq; s.a = 1; (s).me().a?; return Ok(4); }' \
  'var t, v = q1(0);' 'syscall(60, v);' > "$T/QS3.cyr"
refused QS3 "<source>:8:45: expected ';', got '?'" "(s).a?; (*p).a?; (mkq()).a?; (s).t.b?; (s).me().a?; stay refused" 5
for leg in $(legs); do
    for at in 9:54 10:29 11:49 12:50; do
        grep -qF "error:<source>:$at: expected ';', got '?'" "$T/QS3.$leg.err" || bad "QS3 ($leg): no refusal at $at"
    done
done
# QS4-QS8 (6.7.20, the user's D12, 2026-12-13): the UNWRAPPED method-chain statement takes the `?` tail only when the
# chain ENDS at a call too (`_qs_tail_ok`, parse/stmt.cyr: the `)` just before the `?`). `s.me().a?;` compiled through
# 6.7.20's wave 1 — rc 0 on every leg — and the value-form `?` read the field's word as a Result pointer (x86_64 SIGSEGV,
# 139), while `s.a?;`, `s.t.b?;`, `mk().a?;`, `(s).a?;`, `(*p).a?;` and `(s).me().a?;` were refused. Now each is
# "expected ';', got '?'" at its `?`, once, as `mk().a?;` and `(s).me().a?;` (the call-free `s.a?;` / `s.t.b?;` keep the
# store's "expected '=', got '?'", as in 6.7.19). QS4: the lane repro verbatim (the fe review's r1). QS5: every receiver
# and step the method statement takes — `*Sq`, a global, `self`, a deeper field, two calls, a field's method, a struct
# by value, a generic method, a `*Sq` field hop before / after the call, a generic body (once for two instances), top
# level. QS6: the decision's seven shapes, each once at its position in its own words. QS7 (controls): `var y = s.a?;`
# and `var y2 = s.me().a?;` (expressions), `s.me()?;`, `(s).me()?;`, `s.chk(x)?;`, `s.me().chk(x)?;`,
# `(s).me().chk(x)?;` compile and run (4 + 85 + 9 + 3). QS8: --syntax-only judges from the tokens as the build does —
# `s.me().a?;` refused, `s.chk(x)?;` / `s.me().chk(x)?;` accepted, on a struct declared in a sibling file (unknown here).
# Measured 2026-12-13 (a scratch tree with the one edit, the gate run from it, every leg the mutant's):
#   the tree before the fix (CYCC = its cycc)               -> RED 61: QS4 built (rc 0) on every leg, QS5 one refusal
#                                                             (top level's "only valid inside a fn body") and none of
#                                                             its 11 positions, QS6 6 refusals (no 9:48), QS8 rc 0
#   `_qs_tail_ok` reading `_mcall_last >= 0` (no method     -> RED 1: QS8 (y1's `s.chk(x)?;` / `s.me().chk(x)?;`
#   record under --syntax-only)                               refused on a sibling's struct)
cat > "$T/QS4.cyr" << 'EOF'
include "lib/result.cyr"
struct T { b; }
struct S { a; t: T; }
#must_use
fn S_chk(self, x): Result { if (x < 0) { return Err(7); } return Ok(x); }
fn S_me(self): *S { return self; }
fn mk(): S { var s: S; s.a = 1; return s; }
fn f(x): Result { var s: S; s.a = 1; s.me().a?; return Ok(4); }
fn main(): i64 { var t, v = f(0 - 1); return v; }
syscall(60, main());
EOF
refused QS4 "<source>:8:46: expected ';', got '?'" "the lane repro verbatim: s.me().a?; (it built, SIGSEGV)"
printf '%s\n' 'include "lib/result.cyr"' 'struct Tq { b; }' 'struct Sq { a; t: Tq; nx: *Sq; }' \
  'impl Tq { fn mt(self): *Tq { return self; } }' 'impl Sq {' '    fn me(self): *Sq { return self; }' \
  '    fn cp(self): Sq { var r: Sq; r.a = self.a; return r; }' '    fn gm<U>(self, x: U): *Sq { return self; }' \
  '    fn sf(self, x): Result { self.me().a?; return Ok(x); }' '}' 'var GT = Tq { 0 };' 'var GQ = Sq { 1, GT, 0 };' \
  'fn w1(x): Result { var s: Sq; s.a = 1; var p: *Sq = &s; p.me().a?; return Ok(4); }' \
  'fn w2(x): Result { GQ.me().a?; return Ok(4); }' \
  'fn w3(x): Result { var s: Sq; s.me().t.b?; return Ok(4); }' \
  'fn w4(x): Result { var s: Sq; s.me().me().a?; return Ok(4); }' \
  'fn w5(x): Result { var s: Sq; s.t.mt().b?; return Ok(4); }' \
  'fn w6(x): Result { var s: Sq; s.cp().a?; return Ok(4); }' \
  'fn w7(x): Result { var s: Sq; s.gm<i64>(1).a?; return Ok(4); }' \
  'fn w8(x): Result { var s: Sq; s.nx = &s; s.me().nx.a?; s.nx.me().a?; return Ok(4); }' \
  'fn w9<U>(x: U): Result { var s: Sq; s.me().a?; return Ok(4); }' \
  'var t, v = w9<i64>(1);' 'var t2, v2 = w9<Sq>(GQ);' 'GQ.me().a?;' 'syscall(60, v);' > "$T/QS5.cyr"
refused QS5 "<source>:9:41: expected ';', got '?'" "self / *Sq / global / deeper / two calls / by value / generic / hops / top level" 12
for leg in $(legs); do
    for at in 13:65 14:29 15:41 16:44 17:41 18:39 19:45 20:53 20:67 21:45 24:10; do
        grep -qF "error:<source>:$at: expected ';', got '?'" "$T/QS5.$leg.err" || bad "QS5 ($leg): no refusal at $at"
    done
done
printf '%s\n' 'include "lib/result.cyr"' 'struct Tq { b; }' 'struct Sq { a; t: Tq; }' \
  'impl Sq { fn me(self): *Sq { return self; } }' 'fn mkq(): Sq { var s: Sq; s.a = 1; return s; }' \
  'fn e1(x): Result { var s: Sq; s.a = 1; s.a?; return Ok(4); }' \
  'fn e2(x): Result { var s: Sq; s.t.b = 1; s.t.b?; return Ok(4); }' \
  'fn e3(x): Result { mkq().a?; return Ok(4); }' \
  'fn e4(x): Result { var s: Sq; s.a = 1; s.me().a?; return Ok(4); }' \
  'fn e5(x): Result { var s: Sq; s.a = 1; (s).a?; return Ok(4); }' \
  'fn e6(x): Result { var s: Sq; var p: *Sq = &s; (*p).a?; return Ok(4); }' \
  'fn e7(x): Result { var s: Sq; s.a = 1; (s).me().a?; return Ok(4); }' 'var t, v = e1(0);' 'syscall(60, v);' > "$T/QS6.cyr"
refused QS6 "<source>:6:43: expected '=', got '?'" "s.a?; s.t.b?; mkq().a?; s.me().a?; (s).a?; (*p).a?; (s).me().a?;" 7
for leg in $(legs); do
    for at in "7:47: expected '='" "8:27: expected ';'" "9:48: expected ';'" "10:45: expected ';'" "11:54: expected ';'" \
              "12:50: expected ';'"; do
        grep -qF "error:<source>:$at, got '?'" "$T/QS6.$leg.err" || bad "QS6 ($leg): no refusal at $at"
    done
done
printf '%s\n' 'include "lib/result.cyr"' 'struct Tq { b; }' 'struct Sq { a; t: Tq; }' 'impl Sq {' \
  '    fn me(self): *Sq { return self; }' \
  '    fn chk(self, x): Result { if (x < 0) { return Err(9); } return Ok(x * 2); }' '}' \
  'fn k1(x): Result { var s: Sq; s.a = 0; s.t.b = 0; s.me()?; (s).me()?; return Ok(x + 1); }' \
  'fn k2(x): Result { var q: i64[2]; q[0] = 0; q[1] = 42; var s: Sq; s.a = &q; var y = s.a?; var y2 = s.me().a?; return Ok(y + y2 + x); }' \
  'fn k3(x): Result { var s: Sq; s.a = 0; s.chk(x)?; s.me().chk(x)?; (s).me().chk(x)?; return Ok(x + 1); }' \
  'var t1, v1 = k1(3);' 'var t2, v2 = k2(1);' 'var t3, v3 = k3(0 - 1);' 'var t4, v4 = k3(2);' \
  'syscall(60, v1 + v2 + v3 + v4);' > "$T/QS7.cyr"
runs QS7 101 "controls: var y = s.a?; var y2 = s.me().a?; s.me()?; (s).me()?; s.chk(x)?; s.me().chk(x)?; (s).me().chk(x)?;"
printf '%s\n' 'include "lib/result.cyr"' 'fn mksib() { return 0; }' \
  'fn y1(x): Result { var s: Sib = mksib(); s.chk(x)?; s.me().chk(x)?; return Ok(4); }' \
  'fn y2(x): Result { var s: Sib = mksib(); s.me().a?; return Ok(4); }' > "$T/QS8.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/QS8.cyr" > /dev/null 2> "$T/QS8.err" || crc=$?
if [ "$crc" -ne 0 ] && [ "$(grep -c '^error' "$T/QS8.err" || true)" -eq 1 ] \
   && grep -qF "error:<source>:4:50: expected ';', got '?'" "$T/QS8.err"; then ok "QS8 --syntax-only: s.me().a?; refused, s.chk(x)?; accepted (a sibling's struct)"
else bad "QS8 --syntax-only: rc $crc: $(grep '^error' "$T/QS8.err" | head -3 | tr '\n' '|')"; fi
# QS9 (6.7.20, met landing D12): the parenthesised statement's `?` tail is judged by the same `_qs_tail_ok`, from the
# tokens. It read `_mcall_last`, which --syntax-only never sets on a struct declared in a sibling file, so `cyrius
# lint` refused `(s).chk(x)?;` and `(s).me().chk(x)?;` "expected ';', got '?'" that the build (QS1) propagates.
# Measured: the D12 commit's cycc -> QS9 RED (two more refusals, 3:52 and 3:70).
printf '%s\n' 'include "lib/result.cyr"' 'fn mksib() { return 0; }' \
  'fn y3(x): Result { var s: Sib = mksib(); (s).chk(x)?; (s).me().chk(x)?; return Ok(4); }' \
  'fn y4(x): Result { var s: Sib = mksib(); (s).me().a?; return Ok(4); }' > "$T/QS9.cyr"
rows=$((rows + 1))
crc=0; "$CC" --syntax-only < "$T/QS9.cyr" > /dev/null 2> "$T/QS9.err" || crc=$?
if [ "$crc" -ne 0 ] && [ "$(grep -c '^error' "$T/QS9.err" || true)" -eq 1 ] \
   && grep -qF "error:<source>:4:52: expected ';', got '?'" "$T/QS9.err"; then ok "QS9 --syntax-only: (s).chk(x)?; accepted, (s).me().a?; refused (a sibling's struct)"
else bad "QS9 --syntax-only: rc $crc: $(grep '^error' "$T/QS9.err" | head -3 | tr '\n' '|')"; fi
# QS10 / QS11 (6.7.20, met landing D12): the unwrapped twin of QS1's `(mk()).chk(x)?;` — a method call ending a free
# call's result chain, as a statement with a postfix `?` — propagates: `mk().chk(x)?;`, `mk().me().chk(x)?;`,
# `gp().chk(x)?;` (a `: *St` result), `gg<i64>(1).chk(x)?;`, `callptr(&gp).chk(x)?;`, `fncall0(&gp).chk(x)?;` (a #must_use
# method: silent, as `s.m(x)?;`). Through 6.7.19 each was "expected ';', got '?'" (`_stmt_call_field` never took the
# tail), while `s.me().chk(x)?;` and the expression `var y = mk().chk(x)?;` propagated. QS11: a field read there stays
# refused at its `?` (`_qs_tail_ok`). Measured 2026-12-13 (scratch trees, every leg the mutant's): the tree before ->
# QS10 RED on every leg (refused); `_scf_qpair` answering 0 (no pair flag: the boxed `?` lowering read the tag as a
# pointer) -> QS10 RED on every leg (x86_64 / aarch64 exit 139, cx 1, PE 5).
printf '%s\n' 'include "lib/result.cyr"' 'include "lib/fnptr.cyr"' 'struct St { a; }' 'var G = 0;' 'impl St {' '    #must_use' \
  '    fn chk(self, x): Result { if (x < 0) { return Err(9); } G = G + 1; return Ok(x * 2); }' \
  '    fn me(self): *St { return self; }' '}' 'fn mk(): St { var t: St = St { 3 }; return t; }' 'var GS = St { 5 };' \
  'fn gp(): *St { return &GS; }' 'fn gg<U>(x: U): St { var t: St = St { 3 }; return t; }' \
  'fn o1(x): Result { mk().chk(x)?; return Ok(x + 1); }' 'fn o2(x): Result { mk().me().chk(x)?; return Ok(x + 1); }' \
  'fn o3(x): Result { gp().chk(x)?; return Ok(x + 1); }' 'fn o4(x): Result { gg<i64>(1).chk(x)?; return Ok(x + 1); }' \
  'fn o5(x): Result { callptr(&gp).chk(x)?; return Ok(x + 1); }' 'fn o6(x): Result { fncall0(&gp).chk(x)?; return Ok(x + 1); }' \
  'var t1, v1 = o1(0 - 1);' 'var t2, v2 = o1(3);' 'var t3, v3 = o2(0 - 1);' 'var t4, v4 = o2(3);' 'var t5, v5 = o3(0 - 1);' \
  'var t6, v6 = o3(3);' 'var t7, v7 = o4(0 - 1);' 'var t8, v8 = o4(3);' 'var t9, v9 = o5(0 - 1);' 'var ta, va = o5(3);' \
  'var tb, vb = o6(0 - 1);' 'var tc, vc = o6(3);' \
  'syscall(60, v1 + v2 + v3 + v4 + v5 + v6 + v7 + v8 + v9 + va + vb + vc + G);' > "$T/QS10.cyr"
runs QS10 84 "mk().chk(x)?; mk().me().chk(x)?; gp().chk(x)?; gg<i64>(1).chk(x)?; callptr / fncall0 propagate"
for leg in $(legs); do
    if [ "$(grep -c '^warning' "$T/QS10.$leg.err" || true)" -ne 0 ]; then bad "QS10 ($leg): a warning: $(grep '^warning' "$T/QS10.$leg.err" | head -1)"; fi
done
# A3: tests/tcyr/crossos/question_statement_call_chain.tcyr, the release gate's real-hardware carrier of QS10 (each
# spelling's Ok and Err halves, 14 asserts). The QS10 mutants: refused / 139 (x86_64).
cp tests/tcyr/crossos/question_statement_call_chain.tcyr "$T/A3.cyr"
runs A3 0 "tests/tcyr/crossos/question_statement_call_chain.tcyr (mk().chk(x)?; and its spellings, Ok and Err)"
printf '%s\n' 'include "lib/result.cyr"' 'struct St { a; }' 'impl St { fn me(self): *St { return self; } }' \
  'fn mk(): St { var t: St = St { 3 }; return t; }' 'var GS = St { 5 };' 'fn gp(): *St { return &GS; }' \
  'fn gg<U>(x: U): St { var t: St = St { 3 }; return t; }' \
  'fn f1(x): Result { gp().a?; return Ok(4); }' 'fn f2(x): Result { mk().me().a?; return Ok(4); }' \
  'fn f3(x): Result { callptr(&gp).a?; return Ok(4); }' 'fn f4(x): Result { gg<i64>(1).a?; return Ok(4); }' \
  'var t, v = f1(0);' 'syscall(60, v);' > "$T/QS11.cyr"
refused QS11 "<source>:8:26: expected ';', got '?'" "gp().a?; mk().me().a?; callptr(&gp).a?; gg<i64>(1).a?; stay refused" 4
for leg in $(legs); do
    for at in 9:31 10:34 11:32; do
        grep -qF "error:<source>:$at: expected ';', got '?'" "$T/QS11.$leg.err" || bad "QS11 ($leg): no refusal at $at"
    done
done
# QS12 (6.7.20, met landing D12): a discarded #must_use method ending a free call's result chain warns, as QS2's
# `(s).chk(x);` and `s.me().chk(x);` do (6.6.17: the method the statement ENDED with is the one discarded):
# `mk().chk(x);`, `mk().me().chk(x);`, `gp().chk(x);`, `gg<i64>(1).chk(x);`, `callptr(&gp).chk(x);`,
# `fncall0(&gp).chk(x);` — each was silent through 6.7.19 (`_stmt_call_field` never asked). `mk().chk(x)?;` (the
# operand of `?`), `mk().n();` (no #must_use), `mk().me();`, `mk().a;` stay silent; the binary is unchanged.
# Measured: the QS10 commit's cycc -> QS12 RED (no warning).
printf '%s\n' 'include "lib/result.cyr"' 'include "lib/fnptr.cyr"' 'struct St { a; }' 'impl St {' '    #must_use' \
  '    fn chk(self, x): Result { if (x < 0) { return Err(9); } return Ok(x * 2); }' '    fn me(self): *St { return self; }' \
  '    fn n(self): i64 { return 1; }' '}' 'fn mk(): St { var t: St = St { 3 }; return t; }' 'var GS = St { 5 };' \
  'fn gp(): *St { return &GS; }' 'fn gg<U>(x: U): St { var t: St = St { 3 }; return t; }' \
  'fn o1(x): Result { mk().chk(x); mk().me().chk(x); gp().chk(x); gg<i64>(1).chk(x); callptr(&gp).chk(x); fncall0(&gp).chk(x); return Ok(x + 1); }' \
  'fn o2(x): Result { mk().chk(x)?; mk().n(); mk().me(); mk().a; return Ok(x + 1); }' \
  'var t, v = o1(3);' 'var t2, v2 = o2(3);' 'syscall(60, v + v2);' > "$T/QS12.cyr"
rows=$((rows + 1))
crc=0; "$CC" < "$T/QS12.cyr" > "$T/QS12.bin" 2> "$T/QS12.err" || crc=$?
qs12=0
for at in 14:31 14:49 14:62 14:81 14:102 14:123; do
    grep -qF "warning:<source>:$at: #must_use result of 'St.chk' is discarded" "$T/QS12.err" || qs12=1
done
if [ "$crc" -eq 0 ] && [ "$qs12" -eq 0 ] && [ "$(grep -c '^warning' "$T/QS12.err" || true)" -eq 6 ] \
   && [ "$(grep -c '^error' "$T/QS12.err" || true)" -eq 0 ]; then ok "QS12 mk().chk(x); and its five spellings warn once each, the rest silent"
else bad "QS12: rc $crc: $(grep -E '^(warning|error)' "$T/QS12.err" | head -3 | tr '\n' '|')"; fi
# QS13 (the 6.7.20 pexpr review): QS3's twin with the method call INSIDE the wrap — `(s.me()).a?;`, `(s.me()).t.b?;`,
# `(s.me().me()).a?;`, `(*s.me()).a?;` — a field read, refused once each at its `?`. The fe lane's `_stmt_paren_field`
# took the tail on `_mcall_last >= 0`, which the wrapped call sets: each built and the value-form `?` read the field's
# word as a Result pointer (x86_64 SIGSEGV, 139); a7af24528 judges the tail from the tokens (`_qs_tail_ok`). QS3's own
# shapes are refused under either criterion. Measured 2026-12-13 (scratch trees, the gate run from each, every leg the
# mutant's):
#   the D12 commit 7f5459d2c's tree (its `_stmt_paren_field` still reads `_mcall_last`) -> RED: QS13 built (rc 0) on
#                                                             every leg
#   `_stmt_paren_field`'s tail back to `_mcall_last >= 0`  -> RED 17: QS13 built (rc 0) and none of its positions on
#   (the one edit, on 7f5459d2c's successors)                 every leg; QS9 (lint) — before QS13 only QS9 caught it
printf '%s\n' 'include "lib/result.cyr"' 'struct Tq { b; }' 'struct Sq { a; t: Tq; }' 'impl Sq {' \
  '    fn me(self): *Sq { return self; }' '}' \
  'fn r1(x): Result { var s: Sq; s.a = 1; (s.me()).a?; return Ok(4); }' \
  'fn r2(x): Result { var s: Sq; s.t.b = 1; (s.me()).t.b?; return Ok(4); }' \
  'fn r3(x): Result { var s: Sq; s.a = 1; (s.me().me()).a?; return Ok(4); }' \
  'fn r4(x): Result { var s: Sq; s.a = 1; (*s.me()).a?; return Ok(4); }' \
  'var t, v = r1(0);' 'syscall(60, v);' > "$T/QS13.cyr"
refused QS13 "<source>:7:50: expected ';', got '?'" "(s.me()).a?; (s.me()).t.b?; (s.me().me()).a?; (*s.me()).a?; stay refused" 4
for leg in $(legs); do
    for at in 8:54 9:55 10:51; do
        grep -qF "error:<source>:$at: expected ';', got '?'" "$T/QS13.$leg.err" || bad "QS13 ($leg): no refusal at $at"
    done
done

FLOOR=94   # 6.7.16: + KC1-KC5, A2; + PS0-PS11 (D22); + FS1-FS11, N8 (the for step; --syntax-only's store); 6.7.20: QS1-QS13, A3, V14
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: a .field / .m() after parentheses around a struct value reads it as unwrapped (D24 (a)), a non-struct / a store / a top-level struct result refused once by name; a parenthesised assignment destination refused once by name (D19); a call-free field-read statement through parentheses refused once by name (D60); a known &f callee's *S read through the wrap; a subscript store through parentheses refused once in the read's words (D22); a postfix \`?\` on a parenthesised method-call statement propagates, on a field read stays refused, wrapped or not (D12)"
