#!/bin/sh
# Gate: a generic body's mix of a value typed by its type parameter with a declared float is judged where the i64
# base is bound, not at the definition (6.8.0, AGENT DEFAULT a30 — the coordinator's, 2026-12-21; met by 6.8.0's perf
# lane (B9), older than 6.8.0 — a generic's base is its T = i64 instance, compiled at the definition, 6.3.9).
#
# THE DEFECT (measured on d2e154eba's compiler, x86_64 / aarch64 under qemu / cx under cxvm / PE under wine alike —
# frontend): `fn blend<T>(a: T, b: T): T { var d: T = b - a; return a + half(d) * 2.0; }` with `fn half(x: f64): f64`
# warned "integer arithmetic with an f64 right operand" at 4:29 when blend was called only at f64 (exit 3, right) and
# when it was never called. The base parses `a: T` as an i64, so every mix whose INTEGER operand is typed by T warned at
# the definition — on the left of `+ - * /`, on the right of a float operation or comparison, on the left of a
# comparison, the place of `s += half(d)`, the right of `h += a` on an f64 h (kinds 0 1 2 5 8 9) — and a generic whose
# base binds another's (`ou<T>`'s `blend(x, y)`) made that one's say it too.
#
# THE RULE (a30): such a warning is held in the base (`_gtw_hold`, parse/expr/pexpr.cyr; the operand typed by T read
# from the tokens by `_gtd_dep`, parse/fn/generic.cyr: a name the stub scan types by T, a struct carrier, T itself
# outside `sizeof(T)`) and said where something binds the base (`_gtw_use`, from `_callee_site_checks`: `blend(3, 5)`,
# `blend<i64>(..)`, `&blend`, a method, an operator, a global's initializer), where it is true; a base bound inside
# another base not yet used is held on that base. An instance judges its own operands as before.
#
# ROWS — each on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix; a missing tool is a SKIP that
# names it): R0 the filed repro verbatim (exit 3, no warning); R1 its never-called twin (0, no warning); A1 the crossos
# file tests/tcyr/crossos/generic_base_float_mix.tcyr (every arm and spelling with its value, no warning); N1 every
# generic of it never called (no warning). W1-W8, W10-W12 (regression rows, green before — the warning that is TRUE
# stays, at its own line and column, said once): the base bound by an inferred call (a tail call), `blend<i64>`, a call
# above the definition, `&blend`, a method, a forwarder `ou(3, 5)` and `&ou`, an `#inline` generic at f64 and i64 and
# replayed in a forwarder at i64, a global's initializer, a dead plain fn's call; an operand typed without T (`k +
# half(d)` with `var k = 5`; `sizeof(T) * half(4.0)` never called); `*p + half(4.0)` with `p: *T` at f64 (`*p` of a
# `*f64` is the untyped word, the guide's rule: the bits' sum); an operator fn bound at i64; an f64 instance binding the
# base by literals. W9 (RED before on its base's line alone): blend at f32 only keeps its instance's own mix (kind 5).
#
# MUTATION LEDGER (2026-12-21, the gen lane's G2; each `# mutant:` below replayed by programs/dev/mutate.cyr):
#   d2e154eba's compiler                                   -> RED: R0 R1 A1 N1 W9 on every leg; the other W rows green
# mutant: M-GW1 src/frontend/parse/expr/pexpr.cyr _FLT_TYPE_WARN "    if (_gtw_a >= 0) { if (_gtw_hold(S, kind) == 1) { return 0; } }" => "" -> "R0 "
# mutant: M-GW2 src/frontend/parse/expr/pexpr.cyr _PEXPR_IMPL "if (addst <= 0) { _INT_F64_MIX(S, _xbeg, _rhs_b - 1); }" => "if (addst <= 0) { _INT_F64_MIX(S, 0 - 1, 0); }" -> "R0 "
# mutant: M-GW3 src/frontend/parse/expr/term.cyr _PARSE_TERM_IMPL "if (mulst <= 0) { _INT_F64_MIX(S, _tbeg, _rhf_b - 1); }" => "if (mulst <= 0) { _INT_F64_MIX(S, 0 - 1, 0); }" -> "A1 "
# mutant: M-GW4 src/frontend/parse/expr/pexpr.cyr _flt_join "    if (c == 0) { _flt_iwarn(S, 1, rb, rt); }" => "    if (c == 0) { _FLT_TYPE_WARN(S, 1); }" -> "A1 "
# mutant: M-GW5 src/frontend/parse/expr/pexpr.cyr _PLOGIC_ATOM "if (GESTYPE(S) == F64_TYID) { _mix_warn(S, 0, ab, ot); }" => "if (GESTYPE(S) == F64_TYID) { _FLT_TYPE_WARN(S, 0); }" -> "A1 "
# mutant: M-GW6 src/frontend/parse/assign.cyr _asg_compound_op "if (rt == F64_TYID) { _mix_warn(S, 2, _cop_dst_b(S, cti - 1), cti - 1); }" => "if (rt == F64_TYID) { _FLT_TYPE_WARN(S, 2); }" -> "A1 "
# mutant: M-GW7 src/frontend/parse/assign.cyr _asg_compound_float "    if (q == 0) { _flt_join(S, lt, 0, 0, 0, rb); }" => "    if (q == 0) { _flt_join(S, lt, 0, 0, 0, 0 - 1); }" -> "A1 "
# mutant: M-GW8 src/frontend/parse/expr/pexpr.cyr _gtw_use "            if (cb != fi) { _gtw_push(cb, 0 - 1, fi); }\n            return 0;" => "" -> "A1 "
# mutant: M-GW9 src/frontend/parse/fn/call.cyr _callee_site_checks "    if (_fnt_tparams != 0) { _gtw_use(S, fi); }" => "" -> "W1 "
# mutant: M-GW10 src/frontend/parse/fn/generic.cyr _gtd_skip "        if (g < 0) { return _call_close(S, o); }" => "" -> "W8 "
# mutant: M-GW11 src/frontend/parse/fn/generic.cyr _gtd_load "    while (i < _gsn_n) { vec_push(_gtd_v, TOKVAL(S, load64(_gsn + i * 8))); i = i + 1; }" => "" -> "R0 "
# mutant: M-GW12 src/frontend/parse/fn/generic.cyr _gtd_pp "if (_gtd_nested(S, fi, j + 1) == 1)" => "if (1 == 0)" -> "A1 "
# mutant: M-GW13 src/frontend/parse/fn/generic.cyr _gtd_walk "        if (t == 3) { _gs_var(S, fi, i); }" => "" -> "A1 "
# mutant: M-GW14 src/frontend/parse/expr/pexpr.cyr _gtw_hold "    if (_gtw_used(fi) == 1) { return 0; }" => "" -> "W3 "
# mutant: M-GW15 src/frontend/parse/expr/pexpr.cyr _gtw_hold "_gtd_dep(S, _gtw_tf(fi), _gtw_a, _gtw_b)" => "_gtd_dep(S, fi, _gtw_a, _gtw_b)" -> "A1 "
#
# I1 I2 (the gen lane's review fix, 2026-12-21; RED on 23fae2e6b's compiler, green on d2e154eba's): an instance's body
# is no base, even after a call in it mints another instance (`_gtw_base`) — `_inst_conc0` reads 0 again then, so the
# rest of `g$f64` was taken for a base and its own true warning held on it for ever (I1; `szt(a)` is also typed
# without T since D1-D6), and a base it binds by literals held on it rather than said (I2).
# M-GW16 (`_gtw_base` without its `if (_inst_base_fi >= 0) { return 0 - 1; }` -> I2) is withdrawn (6.8.0's integration,
# 2026-12-21; the release gate's step 3c on 41e57bb21: SURVIVED). Since the dstub lane's DS-2 (d871e6c0d) a nested
# instantiation puts `_inst_conc0` back, so `_ret_gen_base` already answers "no base" inside an instance's body and this
# guard is a second one nothing reaches. Measured: the compiler without the line compiles every tests/tcyr, benches,
# fuzz and programs source (1,078) to the same bytes, exit code and messages, and I1 / I2 stay green. The defect I1 / I2
# name is held at its root by struct_handle_deref.sh's M-IN1 / M-IN2 (V9m, V9n: DS-2's restore removed).
#
# D1-D6, O1 (the gen lane's review fix, 2026-12-21; RED on 23fae2e6b's compiler, each warning at d2e154eba's line and
# column): an operand typed without T warns at the definition, called or not, though its tokens name a T-typed name.
# The operand is read as the instance types it (`_gtd_x`): a field's name equal to one (`s.a` beside `a: T`, D1, D2 a
# compound place), the arguments of a callee that declares its return without T (`isf(a)`, D3; a method `s.m(a)`,
# `szt(a)` / `szt<T>(a)` with `: i64`, an untyped return `idu(a)`, `id(isf(a))`, a `*U` return read as the pointer
# `mkp(p)`, D6; a builtin `f64_to(a)`, O1), a subscript's index (`arr[a] +=`, D4), a pointer-like name read as the
# pointer (`p` of a `p: *T`, `q` of a `var q: T[4]`, D6), a field on the right of a float comparison (`half(1.0) <
# s.a`, D6), an operator whose result is an integer at every T (O1: a comparison, `&&`, `% & <<`, `&a`, `!a`, `~a`).
# D5: called at f64, said once. F1 F2 (RED on e3e4969f3's compiler, the first cut of this fix; `**pp` on 23fae2e6b's
# too): a dereference is the element through a narrow pointer (an f32 at T = f32, the guide's rule), so `*p`,
# `*(p + 0)`, `*mkp(p)` and `**pp` of a `pp: **T` stay held — at f32 only the instance's own kind 5 (F1), never
# called nothing (F2). K1-K3 (green before and after — the hold is not undone): `gen2(p, 0)` (a generic's argument
# binds it), `mkp(p)[0]`, `s.gm(a)` (a generic method), `id(a)`, `p[isf(1.0) - 7]`, `0.0 - a`, `(a * 1.0)`,
# `id<T>(a)` at f64 (silent, 13) and never called (silent); `k4(3)` says.
# mutant: M-GW17 src/frontend/parse/fn/generic.cyr _gtd_name "    if (TOKTYP(S, i - 1) == 41) { return 0; }" => "" -> "D1 "
# mutant: M-GW18 src/frontend/parse/fn/generic.cyr _gtd_skip "    if (_gtd_ret_t(S, g) == 0) { return _call_close(S, o); }" => "" -> "D3 "
# mutant: M-GW19 src/frontend/parse/fn/generic.cyr _gtd_any "        } elif (t == 28) { i = _gtd_sub(S, i); }" => "        }" -> "D4 "
# mutant: M-GW20 src/frontend/parse/fn/generic.cyr _gtd_ptr "                if (k == 2) { r = 1; }" => "" -> "D6 "
# mutant: M-GW21 src/frontend/parse/fn/generic.cyr _gtd_call "    if (c == b - 1) { if (_gtd_ret_t(S, FINDFN(S, TOKVAL(S, a))) == 2) { return 0; } }" => "" -> "D6 "
# mutant: M-GW22 src/frontend/parse/fn/generic.cyr _gtd_ret_t "    if (GFTP(S, g) == 0) { return 0; }" => "    if (GFTP(S, g) == 0) { return 1; }" -> "D3 "
# mutant: M-GW23 src/frontend/parse/fn/generic.cyr _gtd_skip "        g = _call_meth_fn(S, i, o);" => "        g = 0 - 1;" -> "D6 "
# mutant: M-GW24 src/frontend/parse/fn/generic.cyr _gtd_ret_t "    if (TOKTYP(S, j + 1) != 49) { return 0; }" => "    if (TOKTYP(S, j + 1) != 49) { return 1; }" -> "D6 "
# mutant: M-GW25 src/frontend/parse/fn/generic.cyr _gtd_ret_t "                if (_is_tparam_of(S, g, TOKVAL(S, j + 1)) == 1) { return 2; }" => "" -> "D6 "
# mutant: M-GW26 src/frontend/parse/fn/generic.cyr _gtd_bare "    if (_gtd_in(_gtd_pv, TOKVAL(S, i)) == 1) { return 0; }" => "" -> "D6 "
# mutant: M-GW27 src/frontend/parse/fn/generic.cyr _gtd_decl "    if (t == 2) { if (TOKTYP(S, j + 3) == 28) { return 2; } }" => "" -> "D6 "
# mutant: M-GW28 src/frontend/parse/fn/generic.cyr _gtd_split "            if (t == 2) { j = _gtd_targ_skip(S, j); }" => "            if (t == 2) { j = j; }" -> "K1 "
# mutant: M-GW29 src/frontend/parse/fn/generic.cyr _gtd_targ_skip "    return k;" => "    return j;" -> "K1 "
# mutant: M-GW33 src/frontend/parse/fn/generic.cyr _gtd_x "    if (lv <= 1) { return 0; }" => "" -> "O1 "
# mutant: M-GW34 src/frontend/parse/fn/generic.cyr _gtd_x "    if (_gtd_iop(TOKTYP(S, k)) == 1) { return 0; }" => "" -> "O1 "
# mutant: M-GW35 src/frontend/parse/fn/generic.cyr _gtd_f "    if (t == 27 || t == 171 || t == 37) { return 0; }" => "" -> "O1 "
# mutant: M-GW36 src/frontend/parse/fn/generic.cyr _gtd_any "        elif (TOKTYP(S, i + 1) == 10) { if (TOKNAME_BUILTIN(t) != 0) { i = _call_close(S, i + 1); } }" => "" -> "O1 "
# mutant: M-GW37 src/frontend/parse/fn/generic.cyr _gtd_dref "    return _gtd_any(S, fi, a, b);" => "    return 0;" -> "F1 "
# mutant: M-GW38 src/frontend/parse/fn/generic.cyr _gtd_pp "                        if (_gtd_ppt(S, fi, j + 3) == 1) { vec_push(_gtd_p2, TOKVAL(S, j - 1)); }" => "" -> "F1 "
# mutant: M-GW39 src/frontend/parse/fn/generic.cyr _gtd_x "    if (_gtd_x(S, fi, a, k) == 1) { return 1; }" => "" -> "A1 "
#
# C1-C7 (the gen lane's review fix, 2026-12-21; C1 C2 C4 C5 RED on 23fae2e6b's compiler): a closure literal in a
# generic's base is that base's (`_gtw_cl_enter` from `_pf_closure`, `_gtw_base`'s fallback) — it is its own fn, so a
# mix on a captured `a: T` (`|x| { var s: f64 = a + half(1.0); .. }`) warned at the definition, called at f64 (C1, 2)
# or never (C2); a closure in a closure, its mix inside and after the inner one (C4, 6); a base bound in one is held on
# the generic (C5: `ou<T>`'s closure calling `blend(a, a)`, ou at f64 only — blend's base unbound). Said where the base
# is bound: `g(3)` (C3), `ou(3)` (C6); an f32 instance's own true mix stays (C7).
# C8, C9 (6.8.5): a closure in the body of an #inline generic, written in place of its call in another one's: its names are
# the #inline one's (`_gtw_tf`), of which the other knows nothing.
# mutant: M-GW30 src/frontend/parse/expr/pexpr.cyr _gtw_base "    if (_cur_fn_ix >= 0) { if (_cur_fn_ix == _gtw_cfi) { return _gtw_cbase; } }" => "" -> "C1 "
# mutant: M-GW31 src/frontend/parse/expr/pexpr.cyr _gtw_cl_exit "    _gtw_cfi = (sv >> 40) - 1;" => "" -> "C4 "
# mutant: M-GW40 src/frontend/parse/expr/pexpr.cyr _gtw_cl_exit "    _gtw_ctf = (sv & 0xFFFFF) - 1;" => "" -> "C8 "
# mutant: M-GW43 src/frontend/parse/fn/generic.cyr _gtd_name "    if (_gtd_plain(S, fi, i, e) == 1) { return 0; }\n" => "" -> "L2 "
# mutant: M-GW42 src/frontend/parse/fn/generic.cyr _gtd_f "        if (TOKTYP(S, o) == 13) { return _gtd_any(S, fi, a + 1, o); }\n" => "" -> "L1 "
# mutant: M-GW41 src/frontend/parse/expr/pexpr.cyr _gtw_tf "    if (_cur_fn_ix >= 0) { if (_cur_fn_ix == _gtw_cfi) { return _gtw_ctf; } }" => "" -> "C8 "
# mutant: M-GW32 src/frontend/parse/expr/pexpr.cyr _gtw_use "    var cb = _gtw_base(S);" => "    var cb = 0 - 1;\n    if (_ret_gen_base(S) == 1) { cb = _cur_fn_ix; }" -> "C5 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; */*) CC="$(pwd)/$CC" ;; esac
G=generic_base_float_mix_warn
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
else echo "  SKIP the PE run leg — wine not installed (the PE warnings still checked)"; skips=$((skips + 1)); fi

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
# run <leg> <name>: the exit code in $got
run() {
    chmod +x "$T/$2.$1"; got=0
    case $1 in
        x86_64)  timeout 30 "$T/$2.$1" > /dev/null 2>&1 || got=$? ;;
        aarch64) timeout 60 qemu-aarch64 "$T/$2.$1" > /dev/null 2>&1 || got=$? ;;
        cx)      timeout 60 "$T/cxvm" < "$T/$2.$1" > /dev/null 2>&1 || got=$? ;;
        pe)      cp "$T/$2.$1" "$T/$2.exe"
                 (cd "$T" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                     WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$2.exe" > /dev/null 2>&1) || got=$? ;;
    esac
}
# warns <name> <want> <what>: compiles on every leg with exactly the warning lines of $T/<name>.want (none when it is
# empty), and exits <want>
warns() {
    rows=$((rows + 1))
    for leg in $(legs); do
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        grep '^warning' "$T/$1.$leg.err" > "$T/$1.$leg.got" || true
        if ! cmp -s "$T/$1.want" "$T/$1.$leg.got"; then
            bad "$1 $3 ($leg): warnings $(tr '\n' '|' < "$T/$1.$leg.got"), want $(tr '\n' '|' < "$T/$1.want")"; continue
        fi
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        run "$leg" "$1"
        if [ "$got" = "$2" ]; then ok "$1 $3 ($leg): exit $got, $(wc -l < "$T/$1.want") warning(s) as wanted"
        else bad "$1 $3 ($leg): exit $got, want $2"; fi
    done
}
# runs <name> <want> <what>: compiles with no warning and exits <want> on every leg
runs() {
    : > "$T/$1.want"
    warns "$@"
}
MIX='integer arithmetic with an f64 right operand'

# R0 — the filed repro, verbatim (a warning at 4:29 before; exit 3 then and now).
printf '%s\n' 'fn half(x: f64): f64 { return x * 0.5; }' 'fn blend<T>(a: T, b: T): T {' '    var d: T = b - a;' \
  '    return a + half(d) * 2.0;' '}' 'fn main(): i64 {' '    var x: f64 = 1.0;' '    var y: f64 = 3.0;' \
  '    var r: f64 = blend(x, y);' '    return f64_to(r);' '}' 'syscall(60, main());' > "$T/R0.cyr"
runs R0 3 "the filed repro: blend(x, y) at f64 (warned at 4:29 before)"
# R1 — its never-called twin (the brief's second shape).
printf '%s\n' 'fn half(x: f64): f64 { return x * 0.5; }' 'fn blend<T>(a: T, b: T): T {' '    var d: T = b - a;' \
  '    return a + half(d) * 2.0;' '}' 'fn main(): i64 { return 0; }' 'syscall(60, main());' > "$T/R1.cyr"
runs R1 0 "blend never called (warned at 4:29 before)"
# A1 — every arm and spelling, with its value (34 warnings before).
cp tests/tcyr/crossos/generic_base_float_mix.tcyr "$T/A1.cyr"
runs A1 0 "tests/tcyr/crossos/generic_base_float_mix.tcyr: the family at f64 / f32, a forwarder, an #inline replay"
# N1 — the same generics, none called.
sed -n '/^fn half/,/^fn P_bl/p' tests/tcyr/crossos/generic_base_float_mix.tcyr > "$T/N1.cyr"
printf '%s\n' 'fn main(): i64 { return 0; }' 'syscall(60, main());' >> "$T/N1.cyr"
runs N1 0 "the family never called"

H='fn half(x: f64): f64 { return x * 0.5; }
fn blend<T>(a: T, b: T): T { var d: T = b - a; return a + half(d) * 2.0; }'
src() { printf '%s\n%s\n' "$H" "$2" > "$T/$1.cyr"; printf '%s' "$3" > "$T/$1.want"; }
# ... with `half` alone above it (no blend, whose base no call binds there)
srch() { printf '%s\n%s\n' 'fn half(x: f64): f64 { return x * 0.5; }' "$2" > "$T/$1.cyr"; printf '%s' "$3" > "$T/$1.want"; }
W2L="warning:<source>:2:72: $MIX
"

src W1 'fn main(): i64 { return blend(3, 5); }
syscall(60, main());' "$W2L"
warns W1 5 "regression: blend(3, 5), the i64 base bound by a tail call — the warning is true there"
src W2 'fn main(): i64 { var r = blend<i64>(3, 5); return r; }
syscall(60, main());' "$W2L"
warns W2 5 "regression: blend<i64>(3, 5)"
printf '%s\n' 'fn half(x: f64): f64 { return x * 0.5; }' 'fn main(): i64 { return blend(3, 5); }' \
  'fn blend<T>(a: T, b: T): T { var d: T = b - a; return a + half(d) * 2.0; }' 'syscall(60, main());' > "$T/W3.cyr"
printf '%s\n' "warning:<source>:3:72: $MIX" > "$T/W3.want"
warns W3 5 "regression: blend(3, 5) above blend's definition (the base used before it is parsed)"
src W4 'fn ou<T>(x: T, y: T): T { return blend(x, y); }
fn main(): i64 { var f = &blend; var g = &ou; return callptr(f, 3, 5) + callptr(g, 1, 1) - 1; }
syscall(60, main());' "$W2L"
warns W4 5 "regression: &blend, and &ou whose base binds blend's"
srch W5 'struct P { k: i64; }
fn P_bl<T>(self: P, a: T, b: T): T { var d: T = b - a; return a + half(d) * 2.0; }
fn main(): i64 { var p: P = P { 1 }; return p.bl(3, 5); }
syscall(60, main());' "warning:<source>:3:80: $MIX
"
warns W5 5 "regression: p.bl(3, 5), a generic method at i64"
src W6 'fn ou<T>(x: T, y: T): T { return blend(x, y); }
fn main(): i64 { return ou(3, 5); }
syscall(60, main());' "$W2L"
warns W6 5 "regression: ou(3, 5), a forwarder at i64 — its base's binding of blend's base says blend's"
printf '%s\n' 'fn half(x: f64): f64 { return x * 0.5; }' '#inline fn bi<T>(a: T, b: T): T { var d: T = b - a; return a + half(d) * 2.0; }' \
  'fn ou<T>(x: T, y: T): T { return bi(x, y); }' \
  'fn main(): i64 { var x: f64 = 1.0; var y: f64 = 3.0; var r: f64 = bi(x, y); return f64_to(r) + bi(3, 5) + ou(3, 5) - 5; }' \
  'syscall(60, main());' > "$T/W7.cyr"
printf '%s\n' "warning:<source>:2:77: $MIX" > "$T/W7.want"
warns W7 8 "regression: an #inline generic at f64 and at i64, and replayed in a forwarder at i64 — said once"
srch W8 'fn gs<T>(a: T): i64 { var w = sizeof(T) * half(4.0); return 0; }
fn gk<T>(a: T, b: T): i64 { var k = 5; var d: T = b - a; var w = k + half(d); return 0; }
fn main(): i64 { var x: f64 = 1.0; return gk(x, x); }
syscall(60, main());' "warning:<source>:2:52: $MIX
warning:<source>:3:77: $MIX
"
warns W8 0 "regression: operands typed without T — sizeof(T) * half(4.0) never called, k + half(d) (k untyped) at f64"
src W9 'fn main(): i64 { var x: f32 = 1.0; var y: f32 = 3.0; var r: f32 = blend(x, y); return f64_to(f32_to(r)); }
syscall(60, main());' "warning:<source>:2:72: f32 arithmetic with a non-f32 right operand
"
warns W9 1 "blend at f32 only: its instance's own mix, true there (1 for 3), stays; the base's (2:72) goes"
srch W10 'fn gp<T>(p: *T): T { return *p + half(4.0); }
fn main(): i64 { var x: f64 = 1.0; var t: f64 = 2.0; var r: f64 = gp(&x); if (load64(&r) == load64(&x) + load64(&t)) { return 7; } return 0; }
syscall(60, main());' "warning:<source>:2:43: $MIX
"
warns W10 7 "regression: *p + half(4.0) with p: *T at f64 — *p of a *f64 is the untyped word (the guide's rule): the bits' sum"
src W11 'struct P { k: i64; }
fn P_add<T>(a: P, b: T): T { return b + half(2.0); }
fn ou<T>(a: T, b: T): T { return blend(3, 5) + a; }
fn main(): i64 { var p: P = P { 1 }; var x: f64 = 1.0; var r: f64 = ou(x, x); return p + 5; }
syscall(60, main());' "$W2L""warning:<source>:4:50: $MIX
warning:<source>:5:49: $MIX
"
warns W11 5 "regression: p + 5 binds an operator fn's base; ou at f64 binds blend's by literals (and mixes 5 with a)"
src W12 'fn dead(): i64 { return blend(3, 5); }
var g = blend(3, 5);
fn main(): i64 { return g; }
syscall(60, main());' "$W2L"
warns W12 5 "regression: a dead plain fn's call and a global's initializer bind the base"

# I1 — an f64 instance's own mix after `szt(a)` minted szt$f64 inside it: true there, said (silent on 23fae2e6b).
srch I1 'fn szt<T>(a: T): i64 { return sizeof(T); }
fn g<T>(a: T): i64 { var w = szt(a) + half(1.0); return 4; }
fn main(): i64 { var x: f64 = 2.0; return g(x); }
syscall(60, main());' "warning:<source>:3:48: $MIX
"
warns I1 4 "an f64 instance's own mix, after a call in it minted another instance — said (true there)"
# I2 — the same instance binding blend's base by literals after minting szt$f64: blend's warning said.
src I2 'fn szt<T>(a: T): i64 { return sizeof(T); }
fn ou<T>(a: T): i64 { var z = szt(a); return blend(3, 5) + z; }
fn main(): i64 { var x: f64 = 1.0; return ou(x); }
syscall(60, main());' "$W2L"
warns I2 13 "an f64 instance binding blend's base after minting another instance — blend's warning said"

# D1-D4 — the review's shapes, each never called: the operand's type is declared without T, so the warning is true at
# every T and said at the definition, at d2e154eba's line and column (silent on 23fae2e6b).
printf '%s\n' 'fn half(x: f64): f64 { return x * 0.5; }' 'fn isz(x: i64): i64 { return x; }' \
  'fn isf(x: f64): i64 { return 7; }' 'struct S { a: i64; b: f64; }' \
  'fn g<T>(a: T, s: *S): f64 { var r = s.a + half(1.0); return 1.0; }' 'fn main(): i64 { return 0; }' \
  'syscall(60, main());' > "$T/D1.cyr"
printf '%s\n' "warning:<source>:5:52: $MIX" > "$T/D1.want"
warns D1 0 "s.a + half(1.0), a field named as a T-typed parameter, never called — said at the definition"
srch D2 'struct S { a: i64; }
fn g<T>(a: T, s: *S): i64 { s.a += half(1.0); return 0; }
fn main(): i64 { return 0; }
syscall(60, main());' "warning:<source>:3:45: $MIX
"
warns D2 0 "s.a += half(1.0), the field as a compound place, never called — said at the definition"
srch D3 'fn isf(x: f64): i64 { return 7; }
fn g<T>(a: T): i64 { var r = isf(a) + half(1.0); return 0; }
fn main(): i64 { return 0; }
syscall(60, main());' "warning:<source>:3:48: $MIX
"
warns D3 0 "isf(a) + half(1.0), a plain fn's declared return, never called — said at the definition"
srch D4 'fn g<T>(a: T): i64 { var arr: i64[4]; arr[a] += half(1.0); return 0; }
fn main(): i64 { return 0; }
syscall(60, main());' "warning:<source>:2:58: $MIX
"
warns D4 0 "arr[a] += half(1.0), a subscript's index, never called — said at the definition"
# D5 — D2 called at f64: the warning is true there too, and said once.
srch D5 'struct S { a: i64; }
fn g<T>(a: T, s: *S): i64 { s.a += half(1.0); return 0; }
fn main(): i64 { var s: S; s.a = 0; var x: f64 = 1.0; return g(x, &s); }
syscall(60, main());' "warning:<source>:3:45: $MIX
"
warns D5 0 "s.a += half(1.0) in g called at f64 — said once"
# D6 — the class's other spellings, never called, each at d2e154eba's line and column.
cat > "$T/D6.cyr" <<'EOF6'
fn half(x: f64): f64 { return x * 0.5; }
fn isf(x: f64): i64 { return 7; }
fn szt<U>(x: U): i64 { return sizeof(U); }
fn idu<U>(x: U) { return x; }
fn id<U>(x: U): U { return x; }
fn mkp<U>(x: *U): *U { return x; }
struct S { a: i64; b: f64; }
fn S_m(self: *S, x: i64): i64 { return x; }
fn g1<T>(a: T, s: *S): i64 { var w = s.m(a) + half(1.0); return 0; }
fn g2<T>(a: T): i64 { var w = szt(a) + half(1.0); var v = szt<T>(a) - half(1.0); return 0; }
fn g3<T>(a: T): i64 { var w = idu(a) + half(1.0); return 0; }
fn g4<T>(p: *T): i64 { var w = p + half(4.0); return 0; }
fn g5<T>(a: T): i64 { var q: T[4]; var w = q + half(1.0); return 0; }
fn g6<T>(p: *T): i64 { var w = mkp(p) + half(1.0); return 0; }
fn g7<T>(a: T): i64 { var w = id(isf(a)) + half(1.0); return 0; }
fn g8<T>(a: T, s: *S): i64 { if (half(1.0) < s.a) { return 1; } return 0; }
fn main(): i64 { return 0; }
syscall(60, main());
EOF6
printf '%s\n' "warning:<source>:9:56: $MIX" "warning:<source>:10:49: $MIX" "warning:<source>:10:80: $MIX" \
  "warning:<source>:11:49: $MIX" "warning:<source>:12:45: $MIX" "warning:<source>:13:57: $MIX" \
  "warning:<source>:14:50: $MIX" "warning:<source>:15:53: $MIX" \
  "warning:<source>:16:49: comparison mixes f64 and integer operands" > "$T/D6.want"
warns D6 0 "a method's, szt's, an untyped return's, a *U return's operand, p of a *T, a T[4], id(isf(a)), s.a in a comparison — never called, said"
# O1 — operators whose result is an integer at every T, and a builtin's call, never called: said at the definition.
cat > "$T/O1.cyr" <<'EOFO'
fn half(x: f64): f64 { return x * 0.5; }
fn g<T>(a: T): i64 {
    var w1 = (a < 2) + half(1.0);
    var w2 = a % 2 + half(1.0);
    var w3 = &a + half(1.0);
    var w4 = !a + half(1.0);
    var w5 = f64_to(a) + half(1.0);
    var w6 = (a & 1) + half(1.0);
    var w7 = a << 1 + half(1.0);
    var w8 = (a == a) * half(1.0);
    var w9 = ~a - half(1.0);
    var w10 = (a > 1 && a < 3) + half(1.0);
    return 0;
}
fn main(): i64 { return 0; }
syscall(60, main());
EOFO
printf '%s\n' "warning:<source>:3:33: $MIX" "warning:<source>:4:31: $MIX" "warning:<source>:5:28: $MIX" \
  "warning:<source>:6:28: $MIX" "warning:<source>:7:35: $MIX" "warning:<source>:8:33: $MIX" \
  "warning:<source>:9:32: $MIX" "warning:<source>:10:34: $MIX" "warning:<source>:11:28: $MIX" \
  "warning:<source>:12:43: $MIX" > "$T/O1.want"
warns O1 0 "(a < 2), a % 2, &a, !a, f64_to(a), (a & 1), a << 1, (a == a), ~a, (a > 1 && a < 3) — an integer at every T, never called: said"
# F1 F2 — a dereference is the element through a narrow pointer: held, so at f32 only the instance's own mix (F1, 4).
cat > "$T/F.cyr" <<'EOFF'
fn half(x: f64): f64 { return x * 0.5; }
fn mkp<U>(x: *U): *U { return x; }
fn g<T>(p: *T): T { var u = *mkp(p) + half(4.0); var v = *(p + 0) + half(4.0); return *p + half(4.0); }
fn h<T>(pp: **T): T { return **pp + half(4.0); }
EOFF
cp "$T/F.cyr" "$T/F1.cyr"
printf '%s\n' 'fn main(): i64 { var x: f32 = 2.0; var p: *f32 = &x; var r: f32 = g(&x); var s: f32 = h(&p); return f64_to(f32_to(r)) + f64_to(f32_to(s)); }' \
  'syscall(60, main());' >> "$T/F1.cyr"
F32M='f32 arithmetic with a non-f32 right operand'
printf '%s\n' "warning:<source>:3:48: $F32M" "warning:<source>:3:78: $F32M" "warning:<source>:3:101: $F32M" \
  "warning:<source>:4:46: $F32M" > "$T/F1.want"
warns F1 4 "*mkp(p), *(p + 0), *p of a *T and **pp of a **T at f32 — the f32 instance's own mixes, no base warning"
cp "$T/F.cyr" "$T/F2.cyr"
printf '%s\n' 'fn main(): i64 { return 0; }' 'syscall(60, main());' >> "$T/F2.cyr"
runs F2 0 "the same never called — held, silent"
# K1-K3 — operands typed by T stay held: at f64 (12 = five 2.5s), never called, and k4 at i64 (said there).
cat > "$T/K.cyr" <<'EOFK'
fn half(x: f64): f64 { return x * 0.5; }
fn isf(x: f64): i64 { return 7; }
fn id<U>(x: U): U { return x; }
fn gen2<U>(x: *U, k: i64): U { return x[k]; }
fn mkp<U>(x: *U): *U { return x; }
struct S { a: i64; b: f64; }
fn S_gm<U>(self: *S, x: U): U { return x; }
fn k1<T>(p: *T): T { return gen2(p, 0) + half(1.0); }
fn k2<T>(p: *T): T { return mkp(p)[0] + half(1.0); }
fn k3<T>(a: T, s: *S): T { return s.gm(a) + half(1.0); }
fn k4<T>(a: T): T { return id(a) + half(1.0); }
fn k5<T>(p: *T): T { return p[isf(1.0) - 7] + half(1.0); }
fn k6<T>(a: T): T { return 0.0 - a + half(1.0) + (a * 1.0) * half(2.0) + id<T>(a) - a; }
EOFK
cp "$T/K.cyr" "$T/K1.cyr"
printf '%s\n' 'fn main(): i64 {' '    var x: f64 = 2.0;' '    var s: S;' '    s.a = 1;' '    var r1: f64 = k1(&x);' \
  '    var r2: f64 = k2(&x);' '    var r3: f64 = k3(x, &s);' '    var r4: f64 = k4(x);' '    var r5: f64 = k5(&x);' \
  '    var r6: f64 = k6(x);' '    return f64_to(r1 + r2 + r3 + r4 + r5 + r6);' '}' 'syscall(60, main());' >> "$T/K1.cyr"
runs K1 13 "gen2(p, 0), mkp(p)[0], s.gm(a), id(a), p[isf(1.0) - 7], 0.0 - a, (a * 1.0), id<T>(a) at f64 — typed by T, silent"
cp "$T/K.cyr" "$T/K2.cyr"
printf '%s\n' 'fn main(): i64 { return 0; }' 'syscall(60, main());' >> "$T/K2.cyr"
runs K2 0 "the same never called — silent"
cp "$T/K.cyr" "$T/K3.cyr"
printf '%s\n' 'fn main(): i64 { return k4(3); }' 'syscall(60, main());' >> "$T/K3.cyr"
printf '%s\n' "warning:<source>:11:45: $MIX" > "$T/K3.want"
warns K3 3 "k4(3), its base bound at i64 — said there"

# C1-C7 — a closure literal in a generic's base: its mixes on a captured value of T are the base's.
CH='include "lib/alloc.cyr"
include "lib/fnptr.cyr"
fn half(x: f64): f64 { return x * 0.5; }'
srcc() { printf '%s\n%s\n' "$CH" "$2" > "$T/$1.cyr"; printf '%s' "$3" > "$T/$1.want"; }
CG='fn g<T>(a: T): f64 { var f = |x| { var s: f64 = a + half(1.0); return f64_to(s); }; return f64_from(fncall1(f, 0)); }'
srcc C1 "$CG
fn main(): i64 { alloc_init(); var x: f64 = 2.0; var r: f64 = g(x); return f64_to(r); }
syscall(60, main());" ''
warns C1 2 "a closure in g's base mixing its captured a: T, g at f64 — silent (warned at 4:62 before)"
srcc C2 "$CG
fn main(): i64 { alloc_init(); return 0; }
syscall(60, main());" ''
warns C2 0 "the same, g never called — silent"
srcc C3 "$CG
fn main(): i64 { alloc_init(); return f64_to(g(3)); }
syscall(60, main());" "warning:<source>:4:62: $MIX
"
warns C3 0 "g(3) binds the base — the closure's mix said once, at its line and column"
srcc C4 'fn g<T>(a: T): i64 {
    var f = |x| { var h = |y| { var s: f64 = a + half(1.0); return f64_to(s); }; var t: f64 = a * half(4.0); return fncall1(h, 0) + f64_to(t); };
    return fncall1(f, 0);
}
fn main(): i64 { alloc_init(); var x: f64 = 2.0; return g(x); }
syscall(60, main());' ''
warns C4 6 "a closure in a closure: the inner one's mix and the outer one's after it, g at f64 — silent"
CB='fn blend<T>(a: T, b: T): T { var d: T = b - a; return a + half(d) * 2.0; }
fn ou<T>(a: T): T { var f = |x| { return blend(a, a); }; return a; }'
srcc C5 "$CB
fn main(): i64 { alloc_init(); var x: f64 = 2.0; var r: f64 = ou(x); return f64_to(r); }
syscall(60, main());" ''
warns C5 2 "ou's closure calling blend(a, a), ou at f64 only — blend's base unbound, silent (said before)"
srcc C6 "$CB
fn main(): i64 { alloc_init(); return ou(3); }
syscall(60, main());" "warning:<source>:4:72: $MIX
"
warns C6 3 "ou(3) binds ou's base, and through its closure blend's — said once"
srcc C7 'fn g<T>(a: T): i64 { var f = |x| { var s: f64 = a + half(1.0); return f64_to(s); }; return fncall1(f, 0); }
fn main(): i64 { alloc_init(); var x: f32 = 2.0; return g(x); }
syscall(60, main());' "warning:<source>:4:62: f32 arithmetic with a non-f32 right operand
"
warns C7 2 "the same closure at f32 — the instance's own mix, true there, stays"
CI='#inline
fn il<U>(a: U): i64 { var f = |x| { var h = |y| f64_to(a + half(1.0)); return fncall1(h, x) + f64_to(a * half(4.0)); }; return fncall1(f, 0); }
fn g<T>(b: T): i64 { var f = |x| { var n = il(b); var t: f64 = b * half(4.0); return n + f64_to(t); }; return fncall1(f, 0); }'
srcc C8 "$CI
fn main(): i64 { alloc_init(); var x: f64 = 2.0; return g(x); }
syscall(60, main());" ''
warns C8 10 "the closures of an #inline generic written in place of its call in g's, g at f64 — silent (warned at 5:69 and 5:115 before)"
srcc C9 "$CI
fn main(): i64 { alloc_init(); g(3); return 0; }
syscall(60, main());" "warning:<source>:5:69: $MIX
warning:<source>:5:115: $MIX
warning:<source>:6:77: $MIX
"
warns C9 0 "g(3) binds il's base through g's: each said once"

# L1 — 6.8.5: a struct's literal has the struct's type, whatever its fields are given.
srcc L1 'struct St { a: i64; b: i64; }
fn g<T>(x: T): i64 { var s = St { x, 1 }; var e = s.a; return f64_to(e + half(1.0)); }
fn main(): i64 { return 0; }
syscall(60, main());' "warning:<source>:5:83: $MIX
"
warns L1 0 "a name bound to an i64 field of St { x, 1 }, x: T, g never called - said at the definition"
srcc L2 'struct Bx<A> { v: A; n: i64; }
struct Pr<A, B> { a: A; b: B; }
fn g<T>(b: Bx<T>): i64 { return f64_to(b.v + half(1.0)) + f64_to(b.n + half(1.0)); }
fn h<T>(c: *Pr<i64, Bx<T>>): i64 { return f64_to(c.b.v + half(1.0)) + f64_to(c.a + half(1.0)) + f64_to(c.b.n + half(1.0)); }
fn main(): i64 { return 0; }
syscall(60, main());' "warning:<source>:6:81: $MIX
warning:<source>:7:93: $MIX
warning:<source>:7:121: $MIX
"
warns L2 0 "the i64 field beside T's one in Bx<T> and in a list of a list, never called - said at the definition, T's is not"

FLOOR=41
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: a generic base's mix of a value typed by T with a declared float is said where the base is bound, not at the definition (AGENT DEFAULT a30); a true one stays"
