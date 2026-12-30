#!/bin/sh
# Gate: a dereference passed to a generic's POINTER parameter binds its type parameter to what that pointer points at,
# as the named spelling does (6.8.0, AGENT DEFAULT a23 — the coordinator's, 2026-12-21; met by 6.8.0's typing3 lane,
# T7's Blocked line; older than 6.8.0 — 6.7.14's `p: *T` binding, the user's D8 (a)).
#
# THE DEFECT (measured on d2e154eba's compiler, x86_64 / aarch64 under qemu / cx under cxvm / PE under wine alike —
# frontend): with `fn sz<U>(p: *U): i64 { return sizeof(U); }` and `pp: **H` (H 24 B), `var p: *H = *pp; sz(p)` gave
# 24 but `sz(*pp)` 8 — the call-site inference (`_ic_arg`, parse/fn/generic.cyr) read a whole dereference only
# through an `x: T` parameter (`_ic_deref`), so through `p: *U` it ran the i64 instance; the brief's repro exited 56
# for 120. A stub `idp<U>(p: *U)` refused `idp(*pp)` ("no i64 instance"); a generic forwarding `*pp` of its `**T`
# into one was refused at its definition, called or not (a19's scan took `*` k times of a name declared with k only);
# `s2(*ppp)` through a `pp: **U` ran the i64 instance; `gx(*ppb)` into a `*Box<U>` / `Box<U>` carrier was refused "a
# different struct type"; and in a generic `var r = gd(*pp);` (`gd<U>(p: *U): U`) left r untyped, so `r.pick(t)` was
# refused at the definition ("no struct type in scope for 'r'"; with the binding alone, naming the stub `P.pick`).
#
# THE RULE (a23): a whole dereference `*` k times (through any wraps) into a parameter `*` d times then U binds U as
# the pointer it reads does — `_ic_arg`'s `p: *U` arm types it as pointer arithmetic is typed (`_ic_parith`: a struct
# pointee, or a scalar's `*i32` binding i32, 6.7.15's D11 (a)), `_ic_pp_arg` reads its operand d + k deep, a carrier
# reads the G<X> the pointer points at (`_gsc_pderef`). The stub scan (`_gs_dref`, `_gs_cb_dref`, `_gs_cb_carr`) takes
# `*` k times of a name, carrier or carrier field declared with k + 1 `*`s as forwarding T into a `p: *U` or a carrier
# position, and its token twins (`_tok_ta_pderef`, `_tok_pp_arg`, `_tok_sc_pderef`) type what the parser binds.
#
# ROWS — each on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix; a missing tool is a SKIP
# that names it): R0 the brief's repro verbatim (120); V1-V7 the call-site spellings and positions; GS1-GS8 and GS10 a
# generic forwarding or typing through them; A1 the crossos values file (tests/tcyr/crossos/generic_deref_pointer_param.tcyr,
# the release gate's real-hardware carrier); GS9 a scalar call refused as the stub, with its note. K1-K6 (regression
# rows, green before): `sz(*p)` with `p: *H` (a VALUE of H through a `p: *U`) stays refused in today's words, `sz(p)`
# and the explicit `sz<i64>(*pp)` unchanged, `*pp` through an `x: U` binds nothing, `*ppp` of a `***H` (a `**H`) binds
# nothing through `p: *U`, `rdv(*pp)` into an `x: U` stub stays refused at the definition, and `idp(*h)` with `h: *T`
# (a value of T) into a stub's `p: *U` stays refused at its instance.
#
# MUTATION LEDGER (2026-12-21, the gen lane's G1; each `# mutant:` below replayed by programs/dev/mutate.cyr):
#   the tree before (d2e154eba)                            -> RED: R0 V1-V7 GS1-GS8 A1 GS9 GS10 on every leg; K1-K6 green
# mutant: M-PD1 src/frontend/parse/fn/generic.cyr _ic_arg "        if (TOKTYP(S, a) == 8) { return _ic_parith(S, a, _arg_next(S, a)); }" => "" -> "R0 "
# mutant: M-PD2 src/frontend/parse/types/ptr_ann.cyr _ic_pp_arg "    if (t == 8 || _icall_open_at(S, a) >= 0) { return _ic_pp_deep(S, _hl_pw(S, a, _arg_next(S, a)), d); }" => "" -> "V6 "
# mutant: M-PD3 src/frontend/parse/fn/generic.cyr _gsc_pderef "    return _hl_psid(S, a, e);" => "    return 0;" -> "V6 "
# mutant: M-PD4 src/frontend/parse/fn/def.cyr _gs_dref "        if (car != 0) { if (_gs_nm_stars(S, fi, b, _gdr_k + 1) == 1) { return 1; } }" => "" -> "GS1 "
# mutant: M-PD5 src/frontend/parse/fn/def.cyr _gs_dref "        if (_gs_decl_stars(S, b) == _gdr_k + 1) { return 1; }" => "" -> "GS6 "
# mutant: M-PD6 src/frontend/parse/fn/def.cyr _gs_dref "    if (cs <= 0) { if (car != 0) { cs = _gs_cfv(S, b, k + 2); } }" => "" -> "GS4 "
# mutant: M-PD7 src/frontend/parse/fn/def.cyr _gs_cfv_ft "    if (j - ft != byval - 1) { return 0 - 1; }" => "    if (j - ft != byval) { return 0 - 1; }" -> "GS4 "
# mutant: M-PD8 src/frontend/parse/fn/generic.cyr _gs_arg_named "        return _gs_cfv_w(S, fi, a0, 2 * _ic_ptr_param(S, cfi, k - 1));" => "        return _gs_cfv_w(S, fi, a0, 0);" -> "GS1 "
# mutant: M-PD9 src/frontend/parse/fn/def.cyr _gs_cb_pp "    if (TOKTYP(S, a) == 8) { return _gs_cb_dref(S, fi, a, d); }" => "" -> "GS7 "
# mutant: M-PD10 src/frontend/parse/fn/def.cyr _gs_cb_carr "        if (ds != _gdr_k) { if (ds != _gdr_k + 1) { return 0; } }" => "        if (ds != _gdr_k) { return 0; }" -> "GS11 "
# mutant: M-PD11 src/frontend/parse/pair_scan.cyr _tok_ta_pderef "    var r = _tpl_as_sid(S, _tok_pp_arg(S, a, i, b, _gdr_k + 1));" => "    var r = 0;" -> "GS5 "
# mutant: M-PD12 src/frontend/parse/pair_scan.cyr _tok_pp_arg "        return _tok_pp_arg(S, a, i, b, d + _gdr_k);" => "        return 0;" -> "GS5 "
# mutant: M-PD13 src/frontend/parse/pair_scan.cyr _tok_sc_pderef "    var r = _tok_ann_walk(S, h, g, f);" => "    var r = 0;" -> "GS5 "
# mutant: M-PD14 src/frontend/parse/pair_scan.cyr _tok_sc_pderef "        if (_acv_is == 0) { return 0; }\n        return _tok_sc_cv(S, cv, g, f);" => "        return 0;" -> "GS10 "
# mutant: M-PD15 src/frontend/parse/pair_scan.cyr _tok_sc_pderef "    if (n != k) { if (n != k + 1) { return 0; } }" => "    if (n != k + 1) { return 0; }" -> "GS10 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; */*) CC="$(pwd)/$CC" ;; esac
G=generic_deref_pointer_param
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
# refused <name> <fragment> <what> [<errors>]: the source is $T/<name>.cyr; <errors> (default 1) `^error` lines, the
# first holding <fragment>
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
# runs <name> <want> <what>: compiles with no warning and exits <want> on every leg
runs() {
    rows=$((rows + 1))
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        if grep -q '^warning' "$T/$1.$leg.err"; then bad "$1 $3 ($leg): a warning: $(grep '^warning' "$T/$1.$leg.err" | head -1)"; fi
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

# R0 — the brief's repro, verbatim (exit 56 before: `sz(*pp)` 8).
printf '%s\n' 'struct H { a: i64; b: i64; c: i64; }' 'fn sz<U>(p: *U): i64 { return sizeof(U); }' \
  'fn main(): i64 { var h: H; var p0: *H = &h; var pp: **H = &p0; var p: *H = *pp; return sz(*pp) * 100 + sz(p); }' \
  'syscall(60, main());' > "$T/R0.cyr"
runs R0 120 "the brief's repro: sz(*pp) * 100 + sz(p), pp: **H (56 before: sz(*pp) 8)"

H='struct H { a: i64; b: i64; c: i64; }
struct B { v: **H; n: i64; }
struct K { k: i64; }
impl K { fn pickp<U>(self, p: *U): i64 { return p.c + self.k; } }
impl K { fn szm<U>(self, p: *U): i64 { return sizeof(U); } }
struct Box<T> { v: T; n: i64; }
struct PPBox<T> { v: **T; n: i64; }
fn sz<U>(p: *U): i64 { return sizeof(U); }
fn sx<U>(x: U): i64 { return sizeof(U); }
fn s2<U>(pp: **U): i64 { return sizeof(U); }
fn gsz<T>(b: *Box<T>): i64 { return sizeof(T); }
fn gvz<T>(b: Box<T>): i64 { return sizeof(T); }
fn idp<U>(p: *U): i64 { return p.c; }
fn rd2<U>(pp: **U): i64 { var q: *U = *pp; return q.c; }
fn gxp<T>(b: *Box<T>): i64 { return b.v.c; }
fn gxv<T>(b: Box<T>): i64 { return b.v.c; }
fn rdv<U>(x: U): i64 { return x.c; }
fn gdv<U>(p: *U): U { return *p; }
fn gd2<U>(pp: **U): U { return **pp; }
fn gvb<U>(b: Box<U>): Box<U> { return b; }
fn mkpp(pp: **H): **H { return pp; }
var G0 = H { 0, 0, 0 };
var GP: *H = &G0;
var GPP: **H = &GP;
'
M='fn main(): i64 { var h: H; h.a = 1; h.b = 2; h.c = 42; var p0: *H = &h; var pp: **H = &p0; var ppp: ***H = &pp;
    var k: K; k.k = 0; var bx: Box<H>; bx.v = h; bx.n = 0; var pb: *Box<H> = &bx; var ppb: **Box<H> = &pb;
    var cb: PPBox<H>; cb.v = pp; cb.n = 0;'
src() { printf '%s%s\n' "$H" "$2" > "$T/$1.cyr"; }

src V1 "$M return idp(*pp); }
syscall(60, main());"
runs V1 42 "idp(*pp) through a stub's p: *U (refused \"no i64 instance\" before)"
src V2 "$M return sz((*pp)) + sz(*(pp)) + sz(((*pp))) + sz(*((pp))) + sz(**ppp) + sz(*(*ppp)) - 102; }
syscall(60, main());"
runs V2 42 "sz((*pp)), sz(*(pp)), sz(((*pp))), sz(*((pp))), sz(**ppp), sz(*(*ppp)): each 24"
src V3 "$M return sz(p: *pp) + k.szm(*pp) - 6; }
syscall(60, main());"
runs V3 42 "sz(p: *pp), a named argument; k.szm(*pp), a method's p: *U"
src V4 "$M var b: B; b.v = pp; b.n = 0; return sz(*b.v) + sz(*mkpp(pp)) + sz(*&p0) + sz(*(pp + 0)) + sz(*GPP) - 78; }
syscall(60, main());"
runs V4 42 "sz(*b.v) of a v: **H field, sz(*mkpp(pp)), sz(*&p0), sz(*(pp + 0)), sz(*GPP) of a global"
src V5 "$M var x: i32 = 7; var px: *i32 = &x; var ppx: **i32 = &px; var y: i16 = 3; var py: *i16 = &y; var ppy: **i16 = &py;
    return sz(*ppx) * 10 + sz(*ppy); }
syscall(60, main());"
runs V5 42 "sz(*ppx) with **i32 binds i32, sz(*ppy) with **i16 binds i16 (as var q: *i32 = *ppx; sz(q))"
src V6 "$M return s2(*ppp) + gsz(*ppb) + gvz(*ppb) - 30; }
syscall(60, main());"
runs V6 42 "s2(*ppp) through pp: **U (8 before); gsz(*ppb), gvz(*ppb) into a *Box<T> / Box<T> carrier (refused before)"
src V7 "$M return idp(*pp) + k.pickp(*pp) + rd2(*ppp) + gxp(*ppb) + gxv(*ppb) - 168; }
syscall(60, main());"
runs V7 42 "stubs: idp(*pp), k.pickp(*pp), rd2(*ppp), gxp(*ppb), gxv(*ppb)"

F='fn g_fwd<T>(pp: **T): i64 { return idp(*pp); }
fn g_wraps<T>(pp: **T): i64 { return idp((*pp)) + idp(*(pp)) + idp(((*pp))) + idp(*((pp))) - 126; }
fn g_three<T>(ppp: ***T): i64 { return idp(**ppp) + idp(*(*ppp)) - 42; }
fn g_named<T>(pp: **T): i64 { return idp(p: *pp); }
fn g_meth<T>(pp: **T, k: K): i64 { return k.pickp(*pp); }
fn g_field<T>(b: PPBox<T>): i64 { return idp(*b.v); }
fn g_pfield<T>(pb: *PPBox<T>): i64 { return idp(*pb.v) + idp(*(pb.v)) + idp((*pb.v)) - 84; }
fn g_fval<T>(b: PPBox<T>): i64 { return rdv(**b.v); }
fn g_carr<T>(ppb: **Box<T>): i64 { return gxp(*ppb) + gxv(*ppb) - 42; }
fn g_tbox<T>(pp: **T): i64 { return gxv(*pp); }
fn g_tv1<T>(pp: **T): i64 { var r = gdv(*pp); return r.c; }
fn g_tv2<T>(ppp: ***T): i64 { var r = gd2(*ppp); return r.c; }
fn g_tv3<T>(ppb: **Box<T>): i64 { var r = gvb(*ppb); return r.v.c; }
'
src GS1 "$F$M return g_fwd(pp); }
syscall(60, main());"
runs GS1 42 "g_fwd(pp): idp(*pp) forwarded from a pp: **T (refused at its definition before)"
src GS2 "${F}fn main(): i64 { return 42; }
syscall(60, main());"
runs GS2 42 "never called: each forwarder above is a stub (refused at its definition before)"
src GS3 "$F$M return g_wraps(pp) + g_three(ppp) + g_named(pp) + g_meth(pp, k) - 126; }
syscall(60, main());"
runs GS3 42 "idp((*pp)) and its wraps, idp(**ppp) of a ***T, idp(p: *pp), k.pickp(*pp)"
src GS4 "$F$M return g_field(cb) + g_pfield(&cb) + g_fval(cb) - 84; }
syscall(60, main());"
runs GS4 42 "idp(*b.v) of a carrier's v: **T, idp(*pb.v) and its wraps, rdv(**b.v) (a value of T)"
printf '%s\n' 'struct H { a: i64; b: i64; z: i64; }' 'struct P { k: i64; }' 'struct Box<T> { v: T; n: i64; }' \
  'impl P { fn pick<T>(self, x: T): i64 { return x.z + self.k; } }' \
  'fn gd<U>(p: *U): U { return *p; }' 'fn gd2<U>(pp: **U): U { return **pp; }' 'fn gb<U>(b: *Box<U>): U { return b.v; }' \
  'fn g1<T>(t: T, pp: **P): i64 { var r = gd(*pp); return r.pick(t); }' \
  'fn g2<T>(t: T, ppp: ***P): i64 { var r = gd2(*ppp); return r.pick(t); }' \
  'fn g3<T>(t: T, ppb: **Box<P>): i64 { var r = gb(*ppb); return r.pick(t); }' \
  'fn main(): i64 { var q: P; q.k = 40; var p0: *P = &q; var pp: **P = &p0; var b: Box<P>; b.v = q; b.n = 0;' \
  '    var pb: *Box<P> = &b; var h: H; h.z = 2; return g1(h, pp) + g2(h, &pp) + g3(h, &pb) - 84; }' \
  'syscall(60, main());' > "$T/GS5.cyr"
runs GS5 42 "var r = gd(*pp); r.pick(t) — gd2(*ppp), gb(*ppb) too: the scan types r (refused at the definition before)"
# GS10 the carrier twin's other shapes: `gb(*w.ppb)` of a `**Box<P>` field (a value head and a pointer head), and
# `gv(**ppb)` — the `Box<P>` value — into a by-value carrier (refused "a different struct type" / naming P.pick before).
printf '%s\n' 'struct H { a: i64; b: i64; z: i64; }' 'struct P { k: i64; }' 'struct Box<T> { v: T; n: i64; }' \
  'struct W { ppb: **Box<P>; }' 'impl P { fn pick<T>(self, x: T): i64 { return x.z + self.k; } }' \
  'fn gb<U>(b: *Box<U>): U { return b.v; }' 'fn gv<U>(b: Box<U>): U { return b.v; }' \
  'fn g1<T>(t: T, w: W): i64 { var r = gb(*w.ppb); return r.pick(t); }' \
  'fn g2<T>(t: T, ppb: **Box<P>): i64 { var r = gv(**ppb); return r.pick(t); }' \
  'fn g3<T>(t: T, w: *W): i64 { var r = gb(*w.ppb); return r.pick(t); }' \
  'fn main(): i64 { var b: Box<P>; b.v.k = 40; b.n = 0; var pb: *Box<P> = &b; var w: W; w.ppb = &pb; var h: H;' \
  '    h.z = 2; return g1(h, w) + g2(h, &pb) + g3(h, &w) - 84; }' 'syscall(60, main());' > "$T/GS10.cyr"
runs GS10 42 "var r = gb(*w.ppb) (a **Box<P> field, w a value and a *W), var r = gv(**ppb): r typed"
src GS6 "$F$M return g_carr(ppb) + g_tbox(&pb) - 42; }
syscall(60, main());"
runs GS6 42 "gxp(*ppb), gxv(*ppb) with ppb: **Box<T>; gxv(*pp) at T = Box<H>"
src GS7 "$F$M return g_tv1(pp) + g_tv2(ppp) + g_tv3(ppb) - 84; }
syscall(60, main());"
runs GS7 42 "var r = gdv(*pp); var r = gd2(*ppp); var r = gvb(*ppb): r typed by T (refused at the definition before)"
src GS8 "$F$M return g_fwd<H>(pp) + 0 * g_fwd(&p0); }
syscall(60, main());"
runs GS8 42 "g_fwd<H>(pp), g_fwd(&p0)"
cp tests/tcyr/crossos/generic_deref_pointer_param.tcyr "$T/A1.cyr"
runs A1 0 "tests/tcyr/crossos/generic_deref_pointer_param.tcyr"
src GS9 "${F}fn main(): i64 { var v = 5; var p0 = &v; return g_fwd(&p0); }
syscall(60, main());"
refused GS9 "<source>:38:55: generic 'g_fwd' has no i64 (or other scalar) instance" "g_fwd(&p0) with p0 a *i64: the stub's refusal (idp's at g_fwd's definition before)"
for leg in $(legs); do
    grep -qF "note: <source>:25:36: 'g_fwd' forwards its type parameter to 'idp'" "$T/GS9.$leg.err" \
      || bad "GS9 ($leg): no note naming idp(*pp)'s line: $(grep 'note' "$T/GS9.$leg.err" | head -1 || true)"
done

# GS11 6.8.5: a generic is no longer refused at an i64 nobody calls it at, so GS7's `var r = gvb(*ppb);` runs without
# the scan's reading of `*ppb`. What it still decides is the words at a call with a scalar: the refusal at the call.
src GS11 'fn gg<T>(ppb: **Box<T>): i64 { var r = gvb(*ppb); return r.v.c; }
fn main(): i64 { var b: Box<i64>; b.v = 5; var pb: *Box<i64> = &b; return gg(&pb); } syscall(60, main());'
refused GS11 "<source>:26:78: generic 'gg' has no i64 (or other scalar) instance" "gg(&pb) with pb a *Box<i64>: the stub's refusal at the call, var r = gvb(*ppb) typed by T"

src K1 "$M var p: *H = &h; return sz(*p); }
syscall(60, main());"
refused K1 "cannot pass '*p' to a parameter that is not a pointer to its struct type in a call to 'sz' - a struct value is no address" "regression: sz(*p) with p: *H, a value of H through a p: *U — today's refusal"
src K2 "$M var p: *H = *pp; return sz(p) + sz<i64>(*pp) + 10; }
syscall(60, main());"
runs K2 42 "regression: sz(p) with var p: *H = *pp (24); sz<i64>(*pp), explicit (8)"
src K3 "$M return sx(*pp) + sx(**pp) + 10; }
syscall(60, main());"
runs K3 42 "regression: through x: U, sx(*pp) binds nothing (8), sx(**pp) the struct (24)"
src K4 "$M var q: **H = *ppp; return sz(*ppp) + sz(q) + 26; }
syscall(60, main());"
runs K4 42 "regression: sz(*ppp) of a ***H (a **H) binds nothing through p: *U, as sz(q) with var q: **H"
src K5 'fn gg<T>(pp: **T): i64 { return rdv(*pp); }
fn main(): i64 { return 42; }
syscall(60, main());'
refused K5 "<source>:25:37: generic 'rdv' has no i64 (or other scalar) instance" "regression: rdv(*pp) with pp: **T into an x: U stub — a *T, no value of T"
src K6 "fn gg<T>(h: *T): i64 { return idp(*h); }
$M return gg(&h); }
syscall(60, main());"
refused K6 "<source>:25:35: generic 'idp' has no i64 (or other scalar) instance" "regression: idp(*h) with h: *T at T = H — a value of H through a p: *U, refused at the instance"

FLOOR=26
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: a dereference into a generic's pointer parameter (p: *U, pp: **U, a *Box<U> / Box<U> carrier) binds as the pointer it reads, a forwarder of one is a stub, its result typed (AGENT DEFAULT a23); a value through p: *U, *pp through x: U and a **H through p: *U unchanged"
