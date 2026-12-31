#!/bin/sh
# tests/gates/frontend/generic_double_pointer_infer.sh — 6.7.14
#
# A `pp: **T` PARAMETER BINDS T TO THE STRUCT ITS `**S` ARGUMENT POINTS THROUGH TO (the user's decision D40 A,
# 2026-10-16). `**T` carried nothing (`_gs_param` reads one `*`), so `st(pps)` with `fn st<T>(pp: **T)` and
# `pps: **P3` ran the i64 base: `*pp + 1` stepped 8, not sizeof(P3), and `take(**pp)` into `*P3` passed the first
# field as the address (x86_64 / IR=3 / aarch64 139, cx a guest fault, PE 5) — where `st<P3>(pps)` steps 24 and
# `tg<P3>(pps)` gives 42. A T that no `x: T` / `p: *T` parameter and no generic struct carries is now carried by the
# first parameter declared exactly `**T` (`_gen_infer_ind`, `_pp_tparam`): the struct its whole argument's pin names
# (`_ic_pp_arg`) — a `**S` local, parameter, capture or global, a field chain, a `: **S` call, `&p` / `&G` of a `*S`.
# Free calls and generic methods alike. 6.7.13 (and every release before), every target.
# Filed: docs/development/issues/archived/2026-10-16-generic-double-pointer-parameter-pointee-unbound.md
#
#   R  the two filed repros, verbatim: 120 (56 before) and 42 (139 / cx fault / PE 5 before) — on x86_64,
#      x86_64 CYRIUS_RELEASE=1, aarch64 (qemu), cx (cxvm) and PE (wine)
#   P  the same two generics with a `**P3` PARAMETER as the argument (`fn via(pps: **P3)`): 66 — every leg
#   M  a generic METHOD's `**T` (`s.gm(pps)`, `fn gm<T>(self, pp: **T)` in `impl P3`): 66 — every leg
#   E  the explicit spelling is unchanged: `st<P3>(pps) * 100 + tg<P3>(pps)` 2442 (the decision's reference) — every
#      leg
#   S  (6.7.15, the user's decision D11 (a), 2026-10-18) a SCALAR pointee binds too: `st(ppi)` with `ppi: **i32` steps
#      4 and `sz(ppi)` is 4, `gd(pph)` with `pph: **f64` is the f64 instance (its xmm result doubled: 5): 445 % 256 =
#      189 (was 112: the i64 base stepped 8 and returned the double's bits) — every leg (more sources:
#      tests/tcyr/crossos/generic_scalar_pointee_binding.tcyr's PP rows, generic_ptr_param_infer.sh PS)
#   W  (6.7.15, the user's decisions D22 A / D23 A, 2026-10-18) parentheses around the whole argument are transparent
#      and a typed pointer plus or minus n is still that pointer: W1 the filed repro verbatim, `tg((pps))` 42 (139,
#      cx 254, PE 5 before), W2 its table's `tg(pps + 0)` 42 (the same fault), W3 `tg((&ps))` 42 (the same fault),
#      W4 the single-star sibling through `p: *T` — `g((ps)) + g((&s)) + g(ps + 1) + g(1 + ps) + g((ps) - 1)`, each
#      step 24: 120 (72 before: the last three stepped 8); WK the controls — `g(ps + 1 & 3)` (a bitwise result),
#      `g(ps - ps)` (a distance), `g(&s + 0)` (a byte pointer, 6.7.11's D15) bind nothing (8 each), with the
#      explicit `tg<P3>((pps))` 42: 66 — every leg
#   D  (6.7.15, the user's decision D24 A, 2026-10-18) `ppp: ***T` and deeper bind T: D1 / D2 the filed repros
#      verbatim, `s3(ppps) * 10 + s3<P3>(ppps) / 24` 241 (81 before) and `t3(ppps)` 42 (139, cx 254, PE 5 before), D3
#      `t4(p4) + t3(&pps) - 42` with `p4: ****P3` and `&pps` of a `**P3` 42 (a fault before) — every leg
#   T  tests/tcyr/crossos/double_pointer_deref_step.tcyr (its GI / GK / GW / GD rows: every `**S` source, a method, a
#      `: T` result, two type parameters, a named argument, a forward call, a forwarder, and the controls — a direct or
#      a struct carrier wins, a `*S`, a `**Q2` that is no `**T`, `&ps + 0` bind nothing; 6.7.15 (D11 (a)): a `**i32`
#      binds i32; 6.7.15 (D22 A / D23 A): wrapped and computed arguments, a field / global / call + 0, a method, the
#      single-star `p: *T`, a generic forwarding the result into a method (the stub scan); (D24 A): `***T` / `****T`
#      from every source) on
#      x86_64 (default, CYRIUS_RELEASE=1), aarch64 (qemu), cx (cxvm) and PE (wine): "N passed, 0 failed (N total)", N
#      derived from the file; the release gate's cross-OS leg runs it on ecb / ach / cass / pi
#   B  (6.7.15, issues/archived/2026-10-17-generic-double-pointer-to-generic-struct-parameter-refused.md) a generic's
#      `pp: **Box<T>` parameter, T its own type parameter, COMPILES — its pin is read under the binding its body has
#      (`_param_pin`: the base's T -> i64, an instance's own); it was refused "unknown type 'T' as a type argument" at
#      the definition (one error, every target). B1 the filed repro verbatim (7), B2 the explicit `nb<i64>(&p)` and
#      `**pp` as the struct value (a declaration copy, a by-value argument: 77), B3 the `<Pt>` instances, `**pp` read
#      through the instance's own pin (n at 16: 99), B4 a concrete `**Box<Pt>` parameter (11, unchanged) — every leg; more rows are
#      tests/tcyr/crossos/double_pointer_struct_value.tcyr's gb_* (small_struct_handle_line.sh R16)
#   G  (6.7.16, issues/archived/2026-10-18-generic-double-pointer-generic-struct-parameter-infers-nothing.md) a `pp: **Box<T>`
#      parameter CARRIES T from its argument, as `p: *Box<T>` does: `_gs_param` read one `*`, so `nb(&q)` with
#      `q: *Box<Pt>` inferred nothing and ran the i64 base, reading `Box<Pt>.n` at `Box<i64>`'s offset (Pt.y). The
#      carrier is recorded with GFGM bit 9 (`_gs_pparam`) and a call reads its whole argument through its pointers
#      (`_gen_infer_sc` -> `_ic_pp_arg`, one pointee down per star past two). G1 the filed repro verbatim prints 99916
#      (92916 before); G2 a **Box<Pt> parameter, field, `: **Box<Pt>` call, `***Box<T>` from `&qq` and a generic
#      method, 9 each (45; 18 before); G3 a forwarder passing its `pp` (a parameter, a `**Box<T>` local) into a stub
#      generic is a stub (77; refused "generic 'st' has no i64 instance" before) — on every leg; GK1 `pp.v.n` on a
#      `**Box<T>` stays refused in an uncalled generic, GK2 an untyped `&u` binds nothing (8; a `*Pt`'s `&ps`, GK2b,
#      binds nothing either and is refused since 6.7.16, the user's D97: a `**Pt` into the base's `**Box<i64>`). More rows:
#      tests/tcyr/crossos/generic_ptr_struct_source.tcyr's pq_* (small_struct_handle_line.sh R12).
# (2026-10-20, 6.7.16 — the G rows; a scratch copy of the tree with the one change, its 2-stage cycc, CYCC= it:)
#   MG1 the tree before (03f7ab003)                       -> RED 15: G1 (92916), G2 (10) and G3 (refused "generic 'st'
#                                                            has no i64 instance") on every leg; the tcyr's pq_* 88s
#   MG2 `_gs_pparam` without its `_gcr_note`               -> RED 5: G3 on every leg (the forward unseen); the tcyr refused
#   MG3 `_gs_ppvar` noting nothing                        -> RED 5: G3 (fl's `**Box<T>` local) on every leg; the tcyr
#                                                            refused
#   MG4 `_gen_infer_sc` reading a bit-9 carrier as `*G<..>` -> RED 15, as MG1 (G3: "generic 'fw' has no i64 instance");
#                                                            the tcyr refused
#   MG5 `_gsc_stars` answering 2                           -> RED 5: G2 (38: n3's `***Box<T>` read one pointee short)
#                                                            on every leg; the tcyr's pq_deep (88088)
#   MG7 the `**` carrier's entries untagged (`_gcr_note(.., 0)`) -> RED 1: GK1 (rc 0 — `pp.v.n` read as a struct use
#                                                            of T made `bad` a stub, its refusal unprinted)
#   MG6 `_gs_cfield` without its `< 256` test              -> GREEN: `_gs_gtp` reads no slot 256 + n either, so the tag
#                                                            alone keeps a `**` carrier out (the test is for the reader)
#
# MUTATION LEDGER (2026-10-17; a scratch copy of the tree with the one change, its 2-stage cycc, this gate run FROM
# that copy with CYCC= it, so every leg's compiler carries the mutant):
#   MD1 the fix reverted (`_gen_infer_tp` / `_mcall_infer`  -> RED R1 (56) and R2 (139, cx 254, PE 5), P and M (139,
#       ask `_gen_infer_sc` alone)                            cx 6, PE 5) on every leg; T: the file does not build
#                                                             (`v.c` of `var v = gi_gd(pps);` — T bound i64); E green
#   MD2 `_mcall_infer` unchanged (only the free call binds) -> RED M (139, cx 6, PE 5) on every leg; T (gi_meth 50
#                                                             for 66)
#   MD3 `_ic_pp_addr` answers i64 (no `&p` / `&G`)         -> RED T: x86_64 / IR / aarch64 139, PE 5 (the i64 base's
#                                                             `**pp` faults), cx 2 failed (gi_addr, gi_uses 8)
#   MD4 `_ic_pp_chain` answers 0 (no field chain)          -> RED T: 139 / PE 5, cx 1 failed (gi_fields)
#   MD5 `_ic_pp_name` without its capture rung             -> RED T: 139 / PE 5, cx 1 failed (gi_cap)
#   MD6 `_pp_is_tp` takes any `**X` (no T check)           -> RED T on every leg: 2 failed (gi_pair 2424 — B bound
#                                                             from `pa: **A`; gi_ctl2 — `gi_nt(ppq)` bound GiQ2)
# (2026-10-18, 6.7.15 — the S row and GK's `**i32`; CYCC= the mutant, so its x86_64 / IR / PE legs carry it:)
#   MS1 the fix reverted (the lane's previous compiler)    -> RED S (112) and T (gi_ctl 80808)
#   MS2 `_ic_pscalar` answers i64 (no scalar pointee)      -> RED S and T
#   MS3 `_ic_pscalar` binds without marking `_gi_sc`       -> RED S and T
#   MS4 `_ic_pp_sid` without its scalar arm                -> RED S and T
# (2026-10-18, 6.7.15 — the B rows; a scratch copy, its compiler, this gate run from it:)
#   MB1 `_param_pin` reading the pin unbound (`_ek_pin`)  -> RED B1-B4 on every leg (refused at the definition: B4's
#                                                             program holds the B2 / B3 generics too); the lane's
#                                                             previous compiler (x86 / IR / PE legs) the same
# (2026-10-18, 6.7.15 — the W / D rows and GW / GD; a scratch copy with the one change, its 2-stage cycc, CYCC= it:)
#   MW1 the fix reverted (the lane's previous compiler)    -> RED 40: W1-W3 / D2 / D3 (139, cx 254, PE 5), W4 (72),
#                                                             D1 (81) and T (the file does not build) on every leg;
#                                                             WK green
#   MW2 `_ic_pp_arg` without the `_pwrap_in` peel          -> RED W1, W3 (139 / cx 254 / PE 5) and T (x86_64 / IR /
#                                                             aarch64 139, PE 5, cx 3 failed: gi_wrap, gi_wmeth, gi_deep3)
#   MW3 `_ic_pp_arg` without its arithmetic arm            -> RED W2 and T (139 / PE 5, cx 4 failed: gi_arith,
#                                                             gi_arith2, gi_wmeth, gi_deep3)
#   MW4 `_ic_arg` without its arithmetic arm               -> RED W4 (72) and T (the file does not build: the stub row's
#                                                             r.pick, as the parser bound nothing)
#   MW5 `_ic_arith_end` taking any loosest operator        -> RED WK (82: `g(ps + 1 & 3)` bound P3)
#   MD7 `_pp_is_tp` taking exactly two stars               -> RED D1 (81), D2 / D3 (139, cx 254, PE 5) and T (the file
#                                                             does not build: `v.c` of `var v = gi_r3(ppps);`)
#   MD8 `_ic_pp_deep` without its hops                     -> RED D1-D3 and T (as MD7)
#   MD9 `_ic_pp_addr` without its `d > 2` arm              -> RED D3 and T (139 / PE 5, cx 3 failed: gi_deep, gi_deep2,
#                                                             gi_dctl — `&ps` into `***T` bound P3)
# (2026-12-21, 6.8.0 — the F rows, met beside a23 by the gen lane's G1: the stub scan's forward readers followed a
# callee's direct and carrier positions only, so a T riding a `pp: **U` was never seen forwarded. F1-F3 on every leg;
# the tree before (3f4132aa0): RED F1 / F2 (refused at fw1's definition) and F3 (refused naming s2, no note), every leg)
# mutant: M-FP1 src/frontend/parse/fn/generic.cyr _gs_fwd_any "    if (_gs_fwd_pp(S, fi, cfi, open, mth, 0) == 1) { return 1; }" => "" -> "F1 "
# mutant: M-FP2 src/frontend/parse/fn/generic.cyr _gs_fwd_pp "    return _gs_cb_pp(S, fi, a, d, 0);" => "    return _gs_cb_pp(S, fi, a, 2, 0);" -> "F1 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=generic_double_pointer_infer
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit by
# gate.inc's `_wine_down`.
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null

fails=0
skips=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

TC=tests/tcyr/crossos/double_pointer_deref_step.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$TC" || true)
FLOOR=51
if [ "$N" -lt "$FLOOR" ]; then echo "FAIL: $G: only $N rows in $TC (floor $FLOOR) — rows were lost"; exit 1; fi
NGI=$(grep -cE 'assert_eq\(.*"G[IKWD]: ' "$TC" || true)
if [ "$NGI" -lt 25 ]; then echo "FAIL: $G: only $NGI GI / GK / GW / GD rows in $TC (floor 25) — rows were lost"; exit 1; fi

# The legs this box can run: aarch64 under qemu, cx under the tree's own cxvm, PE under wine.
A64=""; CXCC=""; WINE=0
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then
        chmod +x "$D/cc_a64"; A64="$D/cc_a64"
    else bad "aarch64: src/main_aarch64.cyr did not build"; fi
else echo "  SKIP: aarch64 legs (qemu-aarch64 not installed)"; skips=$((skips + 1)); fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] \
   && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then
    chmod +x "$D/cc_cx" "$D/cxvm"; CXCC="$D/cc_cx"
else bad "cx: src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP: PE legs (wine not installed)"; skips=$((skips + 1)); fi

# run_leg <leg> <src> <out-binary>: compile <src> for <leg>, run it; sets RC (exit, -1 = no build)
# and LAST (the last line of its output, CR stripped).
run_leg() {
    RC=-1; LAST=''
    case "$1" in
        x86)   "$CC" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        x86:*) env "${1#x86:}" "$CC" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        a64)   "$A64" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        cx)    "$CXCC" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        pe)    CYRIUS_TARGET_WIN=1 "$CC" < "$2" > "$3.exe" 2> "$3.err" || return 0 ;;
    esac
    RC=0
    case "$1" in
        x86|x86:*) chmod +x "$3"; timeout 60 "$3" > "$3.out" 2>&1 || RC=$? ;;
        a64)  chmod +x "$3"; timeout 300 qemu-aarch64 "$3" > "$3.out" 2>&1 || RC=$? ;;
        cx)   timeout 300 "$D/cxvm" < "$3" > "$3.out" 2>&1 || RC=$? ;;
        pe)   (cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$3.exe" > "$3.out" 2> /dev/null) || RC=$? ;;
    esac
    LAST=$(tail -1 "$3.out" | tr -d '\r')
}
OTHER=""
[ -n "$A64" ] && OTHER="$OTHER a64"
[ -n "$CXCC" ] && OTHER="$OTHER cx"
[ "$WINE" = 1 ] && OTHER="$OTHER pe"

# xr <id> <src> <want> <what>: the exit on every leg
xr() {
    for leg in x86 x86:CYRIUS_RELEASE=1 $OTHER; do
        n=$(printf '%s_%s' "$1" "$leg" | tr -c 'a-zA-Z0-9' '_')
        run_leg "$leg" "$2" "$D/x_$n"
        if [ "$RC" -eq -1 ]; then bad "$1 $leg: $4 did not build: $(grep -m1 'error' "$D/x_$n.err")"
        elif [ "$RC" -eq "$3" ]; then ok "$1 $leg: $4 exits $3"
        else bad "$1 $leg: $4 exits $RC, want $3"; fi
    done
}

echo "R. the filed repros, verbatim (D40 A)"
cat > "$D/r1.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn st<T>(pp: **T): i64 { var a = *pp + 1; var b = *pp; return a - b; }               # a parameter
fn stl<T>(p: *T): i64 { var pp: **T = &p; var a = *pp + 1; var b = *pp; return a - b; }   # a local
fn main(): i64 { var s: P3; var ps: *P3 = &s; var pps: **P3 = &ps; return st(pps) * 100 + stl(ps); }
syscall(60, main() % 256);
X
xr R1 "$D/r1.cyr" 120 "repro 1: st(pps) * 100 + stl(ps) (st steps 24)"
cat > "$D/r2.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn take(p: *P3): i64 { return p.c; }
fn tg<T>(pp: **T): i64 { return take(**pp); }
fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; var pps: **P3 = &ps; return tg(pps); }
syscall(60, main());
X
xr R2 "$D/r2.cyr" 42 "repro 2: tg(pps) passes the struct to take"

# The repros' two generics, for the rows below.
cat > "$D/head.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn take(p: *P3): i64 { return p.c; }
fn st<T>(pp: **T): i64 { var a = *pp + 1; var b = *pp; return a - b; }
fn tg<T>(pp: **T): i64 { return take(**pp); }
impl P3 { fn gm<T>(self, pp: **T): i64 { var a = *pp + 1; var b = *pp; return a - b + take(**pp); } }
X
echo "P. a **P3 PARAMETER as the argument"
{ cat "$D/head.cyr"; printf '%s\n' 'fn via(pps: **P3): i64 { return st(pps) + tg(pps); }' \
    'fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; return via(&ps); }' 'syscall(60, main());'; } > "$D/p.cyr"
xr P "$D/p.cyr" 66 "via(pps: **P3): st(pps) + tg(pps)"
echo "M. a generic method's **T"
{ cat "$D/head.cyr"; printf '%s\n' \
    'fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; var pps: **P3 = &ps; return s.gm(pps); }' \
    'syscall(60, main());'; } > "$D/m.cyr"
xr M "$D/m.cyr" 66 "s.gm(pps) with fn gm<T>(self, pp: **T)"
echo "E. the explicit spelling (unchanged)"
{ cat "$D/head.cyr"; printf '%s\n' \
    'fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; var pps: **P3 = &ps; return st<P3>(pps) * 100 + tg<P3>(pps); }' \
    'syscall(60, main() % 256);'; } > "$D/e.cyr"
xr E "$D/e.cyr" 138 "st<P3>(pps) * 100 + tg<P3>(pps) (2442 % 256)"
echo "S. a **i32 / **f64 binds its scalar (6.7.15, D11 (a))"
cat > "$D/s.cyr" <<'X'
include "lib/syscalls.cyr"
fn st<T>(pp: **T): i64 { var a = *pp + 1; var b = *pp; return a - b; }
fn sz<T>(pp: **T): i64 { return sizeof(T); }
fn gd<T>(pp: **T): T { return **pp; }
fn ms(): i64 {
    var a: i32[4]; var pa: *i32 = &a; var ppi: **i32 = &pa;
    var h: f64 = 2.5; var ph: *f64 = &h; var pph: **f64 = &ph;
    var v = gd(pph) * 2.0;
    return st(ppi) * 100 + sz(ppi) * 10 + f64_to(v);
}
syscall(60, ms() % 256);
X
xr S "$D/s.cyr" 189 "st(ppi) 4, sz(ppi) 4, gd(pph) * 2.0 at f64 5 (445 % 256)"

echo "B. a generic's pp: **Box<T> parameter compiles (6.7.15)"
cat > "$D/b1.cyr" <<'X'
include "lib/syscalls.cyr"
struct Box<T> { v: T; n; }
fn nb<T>(pp: **Box<T>): i64 { var b: *Box<T> = *pp; return b.n; }
fn main(): i64 { var x: Box<i64>; x.n = 7; var p: *Box<i64> = &x; return nb(&p); }
syscall(60, main());
X
xr B1 "$D/b1.cyr" 7 "the filed repro: nb(&p)"
cat > "$D/bh.cyr" <<'X'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn nb<T>(pp: **Box<T>): i64 { var b: *Box<T> = *pp; return b.n; }
fn nv<T>(pp: **Box<T>): i64 { var b: Box<T> = **pp; return b.n; }
fn tk(b: Box<i64>): i64 { return b.n; }
fn nt<T>(pp: **Box<T>): i64 { return tk(**pp); }
fn nc(pp: **Box<Pt>): i64 { var b: *Box<Pt> = *pp; return b.n + b.v.y; }
X
{ cat "$D/bh.cyr"; printf '%s\n' \
    'fn main(): i64 { var x: Box<i64>; x.n = 7; var p: *Box<i64> = &x; return nb<i64>(&p) + nv(&p) * 10 + nt(&p) - 7; }' \
    'syscall(60, main());'; } > "$D/b2.cyr"
xr B2 "$D/b2.cyr" 77 "nb<i64>(&p) + nv(&p) * 10 + nt(&p) - 7"
{ cat "$D/bh.cyr"; printf '%s\n' \
    'fn main(): i64 { var y: Box<Pt>; y.v.y = 2; y.n = 9; var q: *Box<Pt> = &y; return nb<Pt>(&q) * 10 + nv<Pt>(&q); }' \
    'syscall(60, main());'; } > "$D/b3.cyr"
xr B3 "$D/b3.cyr" 99 "nb<Pt>(&q) * 10 + nv<Pt>(&q): the instance's pin (**pp a Box<Pt>)"
{ cat "$D/bh.cyr"; printf '%s\n' \
    'fn main(): i64 { var y: Box<Pt>; y.v.y = 2; y.n = 9; var q: *Box<Pt> = &y; return nc(&q); }' \
    'syscall(60, main());'; } > "$D/b4.cyr"
xr B4 "$D/b4.cyr" 11 "nc(&q) through a concrete **Box<Pt>"

echo "W. a wrapped or computed pointer argument binds as the pointer (6.7.15, D22 A / D23 A)"
# W1 the filed repro, verbatim (issues/archived/2026-10-17-generic-double-pointer-argument-in-parentheses-binds-nothing.md).
cat > "$D/w1.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn take(p: *P3): i64 { return p.c; }
fn tg<T>(pp: **T): i64 { return take(**pp); }
fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; var pps: **P3 = &ps; return tg((pps)); }
syscall(60, main());
X
xr W1 "$D/w1.cyr" 42 "the filed repro: tg((pps))"
sed -e 's/return tg((pps));/return tg(pps + 0);/' "$D/w1.cyr" > "$D/w2.cyr"
xr W2 "$D/w2.cyr" 42 "its table's tg(pps + 0)"
sed -e 's/return tg((pps));/return tg((\&ps));/' "$D/w1.cyr" > "$D/w3.cyr"
xr W3 "$D/w3.cyr" 42 "tg((&ps))"
cat > "$D/w4.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn g<T>(p: *T): i64 { var a = p + 1; var b = p; return a - b; }
fn main(): i64 { var s: P3; var ps: *P3 = &s; return g((ps)) + g((&s)) + g(ps + 1) + g(1 + ps) + g((ps) - 1); }
syscall(60, main());
X
xr W4 "$D/w4.cyr" 120 "through p: *T, g((ps)) + g((&s)) + g(ps + 1) + g(1 + ps) + g((ps) - 1) (24 each)"
cat > "$D/wk.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn take(p: *P3): i64 { return p.c; }
fn tg<T>(pp: **T): i64 { return take(**pp); }
fn g<T>(p: *T): i64 { var a = p + 1; var b = p; return a - b; }
fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; var pps: **P3 = &ps; return g(ps + 1 & 3) + g(ps - ps) + g(&s + 0) + tg<P3>((pps)); }
syscall(60, main());
X
xr WK "$D/wk.cyr" 66 "controls: g(ps + 1 & 3), g(ps - ps), g(&s + 0) bind nothing (8 each), tg<P3>((pps)) 42"

echo "D. a ***T (and deeper) binds T (6.7.15, D24 A)"
# D1 / D2 the filed repros, verbatim (issues/archived/2026-10-17-generic-triple-pointer-parameter-carries-nothing.md).
cat > "$D/d1.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn s3<T>(ppp: ***T): i64 { var a = **ppp + 1; var b = **ppp; return a - b; }
fn main(): i64 { var s: P3; var ps: *P3 = &s; var pps: **P3 = &ps; var ppps: ***P3 = &pps; return s3(ppps) * 10 + s3<P3>(ppps) / 24; }
syscall(60, main());
X
xr D1 "$D/d1.cyr" 241 "repro 1: s3(ppps) * 10 + s3<P3>(ppps) / 24 (s3 steps 24)"
cat > "$D/d2.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn take(p: *P3): i64 { return p.c; }
fn t3<T>(ppp: ***T): i64 { return take(***ppp); }
fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; var pps: **P3 = &ps; var ppps: ***P3 = &pps; return t3(ppps); }
syscall(60, main());
X
xr D2 "$D/d2.cyr" 42 "repro 2: t3(ppps) passes the struct to take"
cat > "$D/d3.cyr" <<'X'
include "lib/syscalls.cyr"
struct P3 { a; b; c; }
fn take(p: *P3): i64 { return p.c; }
fn t3<T>(ppp: ***T): i64 { return take(***ppp); }
fn t4<T>(p4: ****T): i64 { return take(****p4); }
fn main(): i64 { var s: P3; s.c = 42; var ps: *P3 = &s; var pps: **P3 = &ps; var ppps: ***P3 = &pps; var p4: ****P3 = &ppps; return t4(p4) + t3(&pps) - 42; }
syscall(60, main());
X
xr D3 "$D/d3.cyr" 42 "t4(p4) of a ****P3 and t3(&pps) of a **P3"

echo "G. a pp: **Box<T> parameter carries T (6.7.16)"
# xo <id> <src> <want> <what>: exit 0 and the last line printed, on every leg
xo() {
    for leg in x86 x86:CYRIUS_RELEASE=1 $OTHER; do
        n=$(printf '%s_%s' "$1" "$leg" | tr -c 'a-zA-Z0-9' '_')
        run_leg "$leg" "$2" "$D/o_$n"
        if [ "$RC" -eq -1 ]; then bad "$1 $leg: $4 did not build: $(grep -m1 'error' "$D/o_$n.err")"
        elif [ "$RC" -eq 0 ] && [ "$LAST" = "$3" ]; then ok "$1 $leg: $4 prints $3"
        else bad "$1 $leg: $4 exits $RC, prints '$LAST', want '$3'"; fi
    done
}
# G1 the filed repro, verbatim (issues/archived/2026-10-18-generic-double-pointer-generic-struct-parameter-infers-nothing.md).
cat > "$D/g1.cyr" <<'X'
include "lib/syscalls.cyr"
include "lib/fmt.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn n1<T>(p: *Box<T>): i64 { return p.n; }
fn nb<T>(pp: **Box<T>): i64 { var b: *Box<T> = *pp; return b.n; }
fn np<T>(pp: **T): i64 { return sizeof(T); }
fn main(): i64 {
    var y: Box<Pt>; y.v.x = 1; y.v.y = 2; y.n = 9; var q: *Box<Pt> = &y;
    var pt: Pt; pt.x = 1; var ppt: *Pt = &pt;
    fmt_int(n1(q)); fmt_int(nb(&q)); fmt_int(nb<Pt>(&q)); fmt_int(np(&ppt));
    return 0;
}
syscall(60, main());
X
xo G1 "$D/g1.cyr" 99916 "the filed repro: n1(q) nb(&q) nb<Pt>(&q) np(&ppt)"
# G2 every source of a **Box<Pt>, each nb 9 (2 when the i64 base reads Pt.y): a **Box<Pt> parameter, a field, a
# `: **Box<Pt>` call, `***Box<T>` from `&qq`, a generic method's `pp: **Box<T>`
cat > "$D/g2.cyr" <<'X'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct HB { k; qq: **Box<Pt>; }
var GQ: *Box<Pt> = 0;
fn nb<T>(pp: **Box<T>): i64 { var b: *Box<T> = *pp; return b.n; }
fn n3<T>(ppp: ***Box<T>): i64 { var b: *Box<T> = **ppp; return b.n; }
impl Pt { fn mb<T>(self, pp: **Box<T>): i64 { var b: *Box<T> = *pp; return b.n; } }
fn via(qq: **Box<Pt>): i64 { return nb(qq); }
fn mk(): **Box<Pt> { return &GQ; }
fn main(): i64 {
    var y: Box<Pt>; y.v.x = 1; y.v.y = 2; y.n = 9; var q: *Box<Pt> = &y; GQ = &y;
    var h: HB; h.qq = &q; var qq: **Box<Pt> = &q; var p: Pt;
    return via(&q) + nb(h.qq) + nb(mk()) + n3(&qq) + p.mb(&q);
}
syscall(60, main());
X
xr G2 "$D/g2.cyr" 45 "nb through a **Box<Pt> parameter, field, : **Box<Pt> call, n3(&qq), p.mb(&q) (9 each)"
# G3 a forwarder's `pp` passed into a stub `fn st<T>(pp: **Box<T>)` whose body reads `b.v.y` (T as a struct): the
# forwarder is a stub too, so its base is not emitted ("generic 'st' has no i64 instance" at fw's call before)
cat > "$D/g3.cyr" <<'X'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn st<T>(pp: **Box<T>): i64 { var b: *Box<T> = *pp; return b.v.y; }
fn fw<T>(pp: **Box<T>): i64 { return st(pp); }
fn fl<T>(pp: **Box<T>): i64 { var qq: **Box<T> = pp; return st(qq); }
fn main(): i64 { var y: Box<Pt>; y.v.y = 7; y.n = 9; var q: *Box<Pt> = &y; return fw(&q) * 10 + fl(&q); }
syscall(60, main());
X
xr G3 "$D/g3.cyr" 77 "fw(&q) / fl(&q) forward a **Box<T> parameter / local into a stub (v.y 7)"
# GK the controls (x86_64): a `pp.v.y` on a `pp: **Box<T>` is still refused in an uncalled generic (a `**` has no
# fields, so the carrier is no struct use of T), and `nb(&ps)` of a `*Pt` into `**Box<T>` binds nothing (the base)
printf '%s\n' 'include "lib/syscalls.cyr"' 'struct Box<T> { v: T; n; }' \
    'fn bad<T>(pp: **Box<T>): i64 { return pp.v.n; }' 'syscall(60, 1);' > "$D/gk1.cyr"
r=0; "$CC" < "$D/gk1.cyr" > "$D/gk1" 2> "$D/gk1.err" || r=$?   # `|| r=$?`: a refusal is this row's pass, not `set -e`'s exit
if [ "$r" -ne 0 ] && [ "$(grep -c "no struct type in scope for 'pp'" "$D/gk1.err" || true)" -eq 1 ]; then ok "GK1: pp.v.n on a pp: **Box<T> refused once (uncalled)"
else bad "GK1: pp.v.n on a pp: **Box<T>: rc $r, $(grep -m1 '^error' "$D/gk1.err")"; fi
cat > "$D/gk2.cyr" <<'X'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn nb<T>(pp: **Box<T>): i64 { return sizeof(T); }
fn main(): i64 { var p: Pt; var u = &p; return nb(&u); }
syscall(60, main());
X
xr GK2 "$D/gk2.cyr" 8 "nb(&u) of an untyped pointer binds nothing (the base, sizeof 8)"
# GK2b: `&ps` of a `*Pt` binds nothing either, so the base's `**Box<i64>` meets a `**Pt` — a pointer to another struct,
# refused since 6.7.16 (the user's D97; it compiled and ran the base, 8).
cat > "$D/gk2b.cyr" <<'X'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn nb<T>(pp: **Box<T>): i64 { return sizeof(T); }
fn main(): i64 { var p: Pt; var ps: *Pt = &p; return nb(&ps); }
syscall(60, main());
X
for leg in x86 a64 cx pe; do
    r=0
    case $leg in
        x86) "$CC" < "$D/gk2b.cyr" > "$D/gk2b" 2> "$D/gk2b.err" || r=$? ;;
        a64) [ -n "$A64" ] || continue; "$A64" < "$D/gk2b.cyr" > "$D/gk2b" 2> "$D/gk2b.err" || r=$? ;;
        cx)  [ -n "$CXCC" ] || continue; "$CXCC" < "$D/gk2b.cyr" > "$D/gk2b" 2> "$D/gk2b.err" || r=$? ;;
        pe)  CYRIUS_TARGET_WIN=1 "$CC" < "$D/gk2b.cyr" > "$D/gk2b" 2> "$D/gk2b.err" || r=$? ;;
    esac
    if [ "$r" -ne 0 ] && [ "$(grep -c '^error' "$D/gk2b.err" || true)" -eq 1 ] \
       && grep -q "cannot pass 'ps' to a parameter of a different struct type in a call to 'nb'" "$D/gk2b.err"; then
        ok "GK2b $leg: nb(&ps) of a *Pt into the base's **Box<i64> refused once (D97)"
    else bad "GK2b $leg: nb(&ps): rc $r, $(grep -m1 '^error' "$D/gk2b.err")"; fi
done

echo "F. a forward through a pp: **U parameter makes the forwarder a stub (6.8.0)"
# F1 forwarders passing their T into a stub whose T rides only a `pp: **U` / `ppp: ***U` (reading `q.c` through it):
# `s2(pp)` with `pp: **T`, `s2(&p)` with `p: *T`, `s2(*ppp)` with `ppp: ***T` (6.8.0's a23), `s3(ppp)`, a `var qq: **T`
# local, a method `k.m2(pp)` — 7 each at T = H. Each was refused at the forwarder's definition, called or not ("generic
# 's2' has no i64 (or other scalar) instance"): the scan followed only the direct and carrier positions. More: the
# tcyr's GF row (T).
cat > "$D/f1.cyr" <<'X'
include "lib/syscalls.cyr"
struct H { a; b; c; }
struct K { k; }
fn s2<U>(pp: **U): i64 { var q: *U = *pp; return q.c; }
fn s3<U>(ppp: ***U): i64 { var q: *U = **ppp; return q.c; }
impl K { fn m2<U>(self, pp: **U): i64 { var q: *U = *pp; return q.c + self.k; } }
fn fw1<T>(pp: **T): i64 { return s2(pp); }
fn fw2<T>(p: *T): i64 { return s2(&p); }
fn fw3<T>(ppp: ***T): i64 { return s2(*ppp); }
fn fw4<T>(ppp: ***T): i64 { return s3(ppp); }
fn fw5<T>(pp: **T): i64 { var qq: **T = pp; return s2(qq); }
fn fw6<T>(pp: **T, k: K): i64 { return k.m2(pp); }
fn main(): i64 {
    var h: H; h.c = 7; var p0: *H = &h; var pp: **H = &p0; var ppp: ***H = &pp; var k: K; k.k = 0;
    return fw1(pp) + fw2(p0) + fw3(ppp) + fw4(ppp) + fw5(pp) + fw6(pp, k);
}
syscall(60, main());
X
xr F1 "$D/f1.cyr" 42 "fw1..fw6 forward a **T / &p / *ppp / ***T / a **T local / a method's **U (7 each)"
# F2 the same forwarders never called: each is a stub, the program compiles (refused at fw1's definition before)
sed -e '/^fn main/,$d' "$D/f1.cyr" > "$D/f2.cyr"
printf '%s\n' 'fn main(): i64 { return 42; }' 'syscall(60, main());' >> "$D/f2.cyr"
xr F2 "$D/f2.cyr" 42 "fw1..fw6 never called (stubs)"
# F3 a scalar call of the forwarder is the stub's refusal, at the call, with the note naming s2(pp)
sed -e '/^fn main/,$d' "$D/f1.cyr" > "$D/f3.cyr"
printf '%s\n' 'fn main(): i64 { var v = 5; var p0 = &v; return fw1(&p0); }' 'syscall(60, main());' >> "$D/f3.cyr"
for leg in x86 a64 cx pe; do
    r=0
    case $leg in
        x86) "$CC" < "$D/f3.cyr" > "$D/f3" 2> "$D/f3.err" || r=$? ;;
        a64) [ -n "$A64" ] || continue; "$A64" < "$D/f3.cyr" > "$D/f3" 2> "$D/f3.err" || r=$? ;;
        cx)  [ -n "$CXCC" ] || continue; "$CXCC" < "$D/f3.cyr" > "$D/f3" 2> "$D/f3.err" || r=$? ;;
        pe)  CYRIUS_TARGET_WIN=1 "$CC" < "$D/f3.cyr" > "$D/f3" 2> "$D/f3.err" || r=$? ;;
    esac
    if [ "$r" -ne 0 ] && [ "$(grep -c '^error' "$D/f3.err" || true)" -eq 1 ] \
       && grep -q "^error:<source>:13:53: generic 'fw1' has no i64 (or other scalar) instance" "$D/f3.err" \
       && grep -q "note: <source>:7:34: 'fw1' forwards its type parameter to 's2'" "$D/f3.err"; then
        ok "F3 $leg: fw1(&p0) with p0 a *i64 refused once naming fw1, its note at s2(pp)"
    else bad "F3 $leg: fw1(&p0): rc $r, $(grep -m1 '^error' "$D/f3.err") / $(grep -m1 'note' "$D/f3.err")"; fi
done

echo "T. $TC ($N rows, $NGI GI / GK / GW / GD)"
for leg in x86 x86:CYRIUS_RELEASE=1 $OTHER; do
    n=$(printf '%s' "$leg" | tr -c 'a-zA-Z0-9' '_')
    run_leg "$leg" "$TC" "$D/t_$n"
    if [ "$RC" -eq -1 ]; then bad "T $leg: the values file did not build: $(grep -m1 'error' "$D/t_$n.err")"
    elif [ "$RC" -eq 0 ] && [ "$LAST" = "$N passed, 0 failed ($N total)" ]; then ok "T $leg: $LAST"
    else bad "T $leg: exit $RC, '$LAST' (want '$N passed, 0 failed ($N total)') $(grep -m3 'FAIL' "$D/t_$n.out" | tr '\n' ' ')"; fi
done

if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails row(s) red"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — a \`pp: **T\` parameter binds T from a \`**S\` argument (D40 A): the filed repros (R), a \`**P3\` parameter (P), a generic method (M), the explicit spelling (E), a \`**i32\` / \`**f64\` (S, D11 (a)), a \`pp: **Box<T>\` parameter (B, 6.7.15), a wrapped or computed argument (W, D22 A / D23 A), a \`***T\` and deeper (D, D24 A), a \`pp: **Box<T>\` carries T (G, 6.7.16), a forward through \`pp: **U\` makes a stub (F, 6.8.0) and $N rows (T) on x86_64 / RELEASE / aarch64 / cx / PE"
