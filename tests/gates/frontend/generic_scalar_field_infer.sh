#!/bin/sh
# Gate: a field chain whose last field is declared with a scalar type binds a generic's `x: T` parameter as its type
# does (6.8.0, AGENT DEFAULT a31 — the coordinator's, 2026-12-21; met by 6.8.0's gen lane review, older than 6.8.0 —
# the whole-argument inference of 6.7.9 (f64) and 6.7.21 (f32) named no field).
#
# THE DEFECT (measured on f8bc6e778's compiler, x86_64 / aarch64 under qemu / cx under cxvm / PE under wine alike —
# frontend): with `fn ad<T>(a: T, b: T): T { return a + b; }` and `struct V { x: f64; y: i32; }`, `ad(v.x, v.x)` ran the
# i64 base and added the two doubles' bits — the brief's repro exited 255, where `var t: f64 = v.x; ad(t, t)` gives 3 —
# and `szt(v.y) * 10 + szt(v.x)` was 88 (an i32 field and an f64 one both bound nothing). The call-site inference
# (`_ic_arg` -> `_acv_bind`, parse/decl/vector.cyr) answered a chain's leaf through `x: T` only when it was a struct.
# The same for a method leaf: `ad(o.mf(), o.mf())` with `fn mf(self): f64` ran the base where `ad(P_mf(&o), ..)` is 3.
#
# THE RULE (a31): through `x: T` a field leaf declared `f64` / `f32` binds f64 / f32, as a local of that type does, and
# one declared `i8` / `i16` / `i32` its width, as a call declared with it does (the brief's `szt(v.y)` 4) — `_acv_fsc`;
# a method leaf the scalar its free call infers — `_acv_msc` (a generic method's `: T` the f64 / f32 its step binds).
# Each marks `_gi_sc`, so a never-inlined generic reaches the instance too. Unsigned, `bool`, `i64`, untyped, pointer
# and array fields bind as before (i64; `u8` .. `u32` are no type argument); a struct field binds its struct as before.
# So does the free call a method leaf mirrors (the review's fix, a proposed agent default): a call declared `: i8` /
# `: i16` / `: i32` bound its width only in an INLINED body — `_infer_conc_at`'s call arm returned it unmarked, so
# `sz2(fi())` ran the i64 base (8) beside `szt(fi())` 4 and `sz2(o.mi())` 4; it is marked through `x: T` now (through
# `p: *T` such a call points at nothing and binds i64, as before).
#
# ROWS — each on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix; a missing tool is a SKIP that
# names it): R0 the brief's repro verbatim (3); R1 its `szt` statement (48); V1-V9 the chain spellings, positions and
# kinds; M1 the method leaves; W1 `blend(v.x, 3.0)` — a30's warning said where the i64 base was bound goes, the field
# now binds the f64 instance; X1 a mixed `ad(v.x, 2)` warns and runs as `ad(t, 2)` does; B1 a bound met at f64
# (`gb(v.x)` refused as `gb(t)` is); A1 the crossos values file (tests/tcyr/crossos/generic_scalar_field_infer.tcyr);
# C1 a narrow call binds its width never inlined (`sz2(fi())` 4, `sz2(P_mi(&o))` as `sz2(o.mi())`, a `var y: T`
# narrows); B2 / B3 `gb(fi())` / `gb(P_mi(&o))` meet the bound at i32 (refused naming `impl Show for i32`, as
# `gb(o.mi())` is; each ran `impl Show for i64` before); B4 / B5 a narrow FIELD `gb(v.y)` (`y: i32`) and a narrow method
# `gb(o.mi())` meet it at i32 too — refused without `impl Show for i32` where they ran i64's (a compile break; a narrow
# local `gb(t)` still binds i64) — and B6 with one, each calls it (`gb(v.y) * 10 + gb(t)` 41; 11 before).
# K1-K8 (regression rows, green before): an untyped field binds nothing, `ad<i64>(v.x, v.x)` keeps i64, a struct field
# binds its struct, a `*T` field binds nothing through `x: T` and its pointee through `p: *T`, `u8` / `u32` / `bool` /
# `i64` fields bind i64, a stub generic given a field keeps its refusal, an array field stays refused as a value, and
# an i32 call given to a `p: *T` binds nothing (8, inlined or not).
#
# MUTATION LEDGER (2026-12-21, the fld lane's F1; each `# mutant:` below replayed by programs/dev/mutate.cyr):
#   f8bc6e778's tree + its compiler                        -> RED: R0 R1 V1-V9 M1 W1 X1 B1-B6 C1 A1 on every leg; K1-K8 green
#   10d596f60's tree + its compiler (before the review fix) -> RED: C1 B2 B3 A1 on every leg; every other row green
#   (B4 / B5 / B6 are a31's own narrow-field / narrow-method bound rows: RED on f8bc6e778, green on 10d596f60)
# mutant: M-SF1 src/frontend/parse/decl/vector.cyr _acv_fld "    if (ptr == 0) { if (ta < 0) { return _acv_fsc(S, si, _acv_f, ft); } }   # 6.8.0 (a31)" => "" -> "R0 "
# mutant: M-SF2 src/frontend/parse/decl/vector.cyr _acv_fsc "    if (k == 1) { return _ic_sc_mark(0 - 9); }" => "" -> "R0 "
# mutant: M-SF3 src/frontend/parse/decl/vector.cyr _acv_fsc "    if (k == 2) { return _ic_sc_mark(0 - 10); }" => "" -> "V7 "
# mutant: M-SF4 src/frontend/parse/decl/vector.cyr _acv_fsc "    if (GFUNS(S, si, fi) != 0) { return 0 - 8; }" => "" -> "K5 "
# mutant: M-SF5 src/frontend/parse/decl/vector.cyr _acv_fsc "    if (ft == 0 - 1 || ft == 0 - 2 || ft == 0 - 4) { return _ic_sc_mark(ft); }" => "" -> "R1 "
# mutant: M-SF6 src/frontend/parse/decl/vector.cyr _acv_fsc "{ return _ic_sc_mark(ft); }" => "{ return ft; }" -> "V8 "
# mutant: M-SF7 src/frontend/parse/decl/vector.cyr _acv_meth "        if (ta < 0) { return _acv_msc(S, mf, rs, nt, o); }   # 6.8.0 (a31)" => "" -> "M1 "
# mutant: M-SF8 src/frontend/parse/decl/vector.cyr _acv_msc "            if (b == 0 - 9 || b == 0 - 10) { return _ic_sc_mark(b); }" => "" -> "M1 "
# mutant: M-SF9 src/frontend/parse/decl/vector.cyr _acv_msc "    if (r == 0 - 9 || r == 0 - 10) { return _ic_sc_mark(r); }" => "" -> "M1 "
# mutant: M-SF10 src/frontend/parse/decl/vector.cyr _acv_msc "    if (r == 0 - 1 || r == 0 - 2 || r == 0 - 4) { return _ic_sc_mark(r); }" => "" -> "M1 "
# mutant: M-SF11 src/frontend/parse/fn/impl.cyr _infer_conc_at "                    if (_ic_ret == 0 - 1 || _ic_ret == 0 - 2 || _ic_ret == 0 - 4) { return _ic_sc_mark(_ic_ret); }" => "" -> "C1 "
# mutant: M-SF12 src/frontend/parse/fn/impl.cyr _infer_conc_at "                if (ptr == 0) {" => "                if (ptr >= 0) {" -> "K8 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; */*) CC="$(pwd)/$CC" ;; esac
G=generic_scalar_field_infer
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
else echo "  SKIP the PE run leg — wine not installed (the PE refusals and warnings still checked)"; skips=$((skips + 1)); fi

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
# refused <name> <fragment> <what>: one `^error` line, holding <fragment>, no warning, no binary, on every leg
refused() {
    rows=$((rows + 1))
    for leg in $(legs); do
        compile "$leg" "$1"
        n=$(grep -c '^error' "$T/$1.$leg.err" || true)
        w=$(grep -c '^warning' "$T/$1.$leg.err" || true)
        if [ "$crc" -eq 0 ]; then bad "$1 $3 ($leg): BUILT (rc 0)"
        elif ! grep '^error' "$T/$1.$leg.err" | head -1 | grep -qF "$2"; then bad "$1 $3 ($leg): refused, but not as expected: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"
        elif [ "$n" -ne 1 ]; then bad "$1 $3 ($leg): $n error lines (want 1)"
        elif [ "$w" -ne 0 ]; then bad "$1 $3 ($leg): a warning beside the refusal: $(grep '^warning' "$T/$1.$leg.err" | head -1 || true)"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): refused, but a binary was written"
        else ok "$1 $3 ($leg): refused"; fi
    done
}

# R0 — the brief's repro, verbatim (exit 255 before: the i64 base added the doubles' bits).
printf '%s\n' 'fn ad<T>(a: T, b: T): T { return a + b; }' 'fn szt<T>(a: T): i64 { return sizeof(T); }' \
  'struct V { x: f64; y: i32; }' \
  'fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; var r: f64 = ad(v.x, v.x); return f64_to(r); }' \
  'syscall(60, main());' > "$T/R0.cyr"
runs R0 3 "the brief's repro: ad(v.x, v.x) with x: f64 calls the f64 instance (255 before)"
# R1 — the brief's second statement: an i32 field 4, an f64 one 8 (88 before).
printf '%s\n' 'fn ad<T>(a: T, b: T): T { return a + b; }' 'fn szt<T>(a: T): i64 { return sizeof(T); }' \
  'struct V { x: f64; y: i32; }' \
  'fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; return szt(v.y) * 10 + szt(v.x); }' \
  'syscall(60, main());' > "$T/R1.cyr"
runs R1 48 "szt(v.y) * 10 + szt(v.x): i32 4, f64 8 (88 before)"

H='fn ad<T>(a: T, b: T): T { return a + b; }
fn szt<T>(a: T): i64 { return sizeof(T); }
fn sz2<T>(a: T): i64 { var k = 0; while (k < 2) { k = k + 1; } return sizeof(T) + k * 0; }
fn adn<T>(a: T, b: T): i64 { var y: T = a + b; return y; }
fn gsz<T>(p: *T): i64 { return sizeof(T); }
struct V { x: f64; y: i32; }
struct W { v: V; n: i64; }
struct N { a: i8; b: i16; c: i32; f: f32; u: u8; h: u16; w: u32; k: bool; q: i64; }
struct Q { p: *f64; r: *i32; }
struct Box<T> { v: T; }
union UF { f: f64; i: i64; }
var GV: V = V { 0.75, 2 };
fn mk(): V { var v: V; v.x = 1.25; v.y = 4; return v; }
impl V { fn gm<T>(self, a: T): T { return a + a; } }
'
M='fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; var t: f64 = v.x;'
src() { printf '%s%s\n' "$H" "$2" > "$T/$1.cyr"; }

src V1 "$M var p: *V = &v; var pw: *V = &v; return f64_to(ad(p.x, p.x) * 10.0) + f64_to(ad((*pw).x, (*pw).x) * 10.0) - 18; }
syscall(60, main());"
runs V1 42 "ad(p.x, p.x) through a *V, ad((*pw).x, (*pw).x): 3.0 each (the bits' sum before)"
src V2 "$M var w: W; w.v = v; w.n = 0; return f64_to(ad(GV.x, GV.x) * 10.0) + f64_to(ad(w.v.x, w.v.x) * 10.0) - 3; }
syscall(60, main());"
runs V2 42 "ad(GV.x, GV.x) of a global (1.5), ad(w.v.x, w.v.x) nested (3.0)"
src V3 "$M return f64_to(ad((v.x), ((v).x)) * 10.0) + f64_to(ad(a: v.x, b: v.x) * 4.0); }
syscall(60, main());"
runs V3 42 "ad((v.x), ((v).x)) wrapped, ad(a: v.x, b: v.x) named"
src V4 "$M return f64_to(v.gm(v.x) * 10.0) + f64_to(ad(mk().x, mk().x) * 4.0) + 2; }
syscall(60, main());"
runs V4 42 "v.gm(v.x), a generic method's argument (3.0); ad(mk().x, mk().x), a call's struct result (2.5)"
src V5 "fn fw<U>(b: Box<U>): U { return ad(b.v, b.v); }
$M var b: Box<f64>; b.v = 2.5; var u: UF; u.f = 1.5; var tp: (f64, i64) = (1.5, 2);
    return f64_to(ad(b.v, b.v)) * 4 + szt(b.v) + f64_to(fw(b)) + f64_to(ad(u.f, u.f)) + f64_to(ad(tp.0, tp.0)) + 3; }
syscall(60, main());"
runs V5 42 "ad(b.v, b.v) of a Box<f64> (5.0, sizeof 8), fw(b) in Box<U>'s instance, a union's f64, a tuple's f64 element"
src V6 "var GR = ad(GV.x, GV.x);
fn rr(v: V): f64 { return ad(v.x, v.x); }
fn gbody<U>(u: U): f64 { var v: V; v.x = 1.5; return ad(v.x, v.x); }
$M var q = ad(v.x, v.x); var h: f64 = 0.0; h = ad(v.x, v.x);
    return f64_to(GR * 10.0) + f64_to(rr(v)) + f64_to(gbody(5)) + f64_to(q * 2.0) + f64_to(h) * 5 - 0; }
syscall(60, main());"
runs V6 42 "var GR = ad(GV.x, ..) at the top level (an f64), a return, a generic's body, var q = ad(..) (an f64), h = ad(..)"
src V7 "$M var n: N; n.a = 1; n.b = 2; n.c = 3; n.f = 1.5; var hf: f32 = ad(n.f, n.f);
    return szt(n.f) * 10 + f64_to(f32_to(hf)) - 1; }
syscall(60, main());"
runs V7 42 "an f32 field binds f32, as an f32 local does: sizeof 4, ad(n.f, n.f) the f32 instance (3.0)"
src V8 "$M var n: N; n.a = 1; n.b = 2; n.c = 3; n.f = 1.5;
    return sz2(n.a) * 1000 + sz2(n.b) * 100 + sz2(n.c) * 10 + sz2(n.f) - 1202; }
syscall(60, main());"
runs V8 42 "never inlined: sz2 of i8 / i16 / i32 / f32 fields is 1 / 2 / 4 / 4 (1244 - 1202; 8888 before)"
src V9 "$M var n: N; n.a = 100; n.b = 30000; n.c = 2000000000;
    if (adn(n.a, n.a) != 0 - 56) { return 1; } if (adn(n.b, n.b) != 0 - 5536) { return 2; }
    if (adn(n.c, n.c) != 0 - 294967296) { return 3; } return szt(n.a) * 10 + szt(n.b) * 10 + szt(n.c) * 3 + 0; }
syscall(60, main());"
runs V9 42 "i8 / i16 / i32 fields bind their width: adn's var y: T narrows as adn<i8>(..) does; sizeof 1 / 2 / 4"

# M1 — a method leaf binds what its free call binds (each the i64 base before).
printf '%s\n' 'fn ad<T>(a: T, b: T): T { return a + b; }' 'fn szt<T>(a: T): i64 { return sizeof(T); }' \
  'fn sz2<T>(a: T): i64 { var k = 0; while (k < 2) { k = k + 1; } return sizeof(T) + k * 0; }' \
  'struct P { a: i64; v: f64; }' \
  'impl P { fn mf(self): f64 { return self.v; } fn mi(self): i32 { return 3; } fn m32(self): f32 { return 1.5; } fn mg<T>(self, x: T): T { return x; } }' \
  'fn main(): i64 { var o: P; o.a = 0; o.v = 1.5; var h: f64 = 1.5;' \
  '    if (f64_to(ad(o.mf(), o.mf())) != 3) { return 1; } if (f64_to(ad(o.mg(h), o.mg(h))) != 3) { return 2; }' \
  '    return szt(o.mi()) * 10 + szt(o.m32()) - 2 + sz2(o.mi()) - 4 + 4 * 0; }' \
  'syscall(60, main());' > "$T/M1.cyr"
runs M1 42 "ad(o.mf(), o.mf()) a : f64 method, ad(o.mg(h), ..) a generic method's : T at f64, szt(o.mi()) / szt(o.m32()) 4"

# W1 — a30's warning was said where the i64 base was bound (by the field); the field now binds the f64 instance.
printf '%s\n' 'fn half(x: f64): f64 { return x * 0.5; }' 'fn blend<T>(a: T, b: T): T {' '    var d: T = b - a;' \
  '    return a + half(d) * 2.0;' '}' 'struct V { x: f64; y: i32; }' \
  'fn main(): i64 { var v: V; v.x = 1.0; var r: f64 = blend(v.x, 3.0); return f64_to(r); }' \
  'syscall(60, main());' > "$T/W1.cyr"
runs W1 3 "blend(v.x, 3.0): the f64 instance, no warning (before: the same 3, with a30's warning at 4:29)"
# X1 — a mixed call binds T from its first argument and warns at the `2` as `ad(t, 2)` with t: f64 does.
printf '%s\n' 'fn ad<T>(a: T, b: T): T { return a + b; }' 'struct V { x: f64; y: i32; }' \
  'fn main(): i64 { var v: V; v.x = 1.5; var r: f64 = ad(v.x, 2); return f64_to(r * 10.0); }' \
  'syscall(60, main());' > "$T/X1.cyr"
echo "warning:<source>:3:61: an integer stored into an f64/f32 slot keeps its integer bits (write a float literal)" > "$T/X1.want"
warns X1 15 "ad(v.x, 2): T = f64 from v.x, the 2 warned as in ad(t, 2) (before: the same 15 from the base, no warning)"

# B1 — a bound is met at f64, as `gb(t)` with t: f64 meets it (compiled at i64 before).
printf '%s\n' 'trait Show { fn show(self): i64; }' 'impl Show for i64 { fn show(self): i64 { return 1; } }' \
  'fn gb<T: Show>(x: T): i64 { return x.show(); }' 'struct V { x: f64; y: i32; }' \
  'fn main(): i64 { var v: V; v.x = 1.5; return gb(v.x); }' 'syscall(60, main());' > "$T/B1.cyr"
refused B1 "<source>:5:46: generic 'gb': its type argument does not implement trait 'Show'" "gb(v.x) needs impl Show for f64, as gb(t) does (ran impl Show for i64 before)"
for leg in $(legs); do
    grep -qF "note: the bound on type parameter 'T' needs \`impl Show for f64\`" "$T/B1.$leg.err" \
      || bad "B1 ($leg): no note naming impl Show for f64: $(grep 'note' "$T/B1.$leg.err" | head -1 || true)"
done

# C1 — a call declared `: i8` / `: i16` / `: i32` binds its width never inlined too (8 each before, beside the inlined
# `szt(fi())` 4 and the method leaf `sz2(o.mi())` 4): a free call, a method's free spelling, wrapped, a generic method's
# argument, a top-level initializer; `adn`'s `var y: T` narrows as `adn<i32>(..)` does.
printf '%s\n' 'fn szt<T>(a: T): i64 { return sizeof(T); }' \
  'fn sz2<T>(a: T): i64 { var k = 0; while (k < 2) { k = k + 1; } return sizeof(T) + k * 0; }' \
  'fn adn<T>(a: T, b: T): i64 { var k = 0; while (k < 2) { k = k + 1; } var y: T = a + b; return y + k * 0; }' \
  'fn fi(): i32 { return 2000000000; }' 'fn f8(): i8 { return 100; }' 'fn f16(): i16 { return 30000; }' \
  'struct P { a: i64; }' \
  'impl P { fn mi(self): i32 { return 3; } fn gm<T>(self, a: T): i64 { var k = 0; while (k < 2) { k = k + 1; } return sizeof(T) + k * 0; } }' \
  'var GZ = sz2(f16());' \
  'fn main(): i64 { var o: P; o.a = 0;' \
  '    if (sz2(P_mi(&o)) != sz2(o.mi())) { return 1; } if (adn(f8(), f8()) != 0 - 56) { return 2; }' \
  '    if (adn(fi(), fi()) != 0 - 294967296) { return 3; }' \
  '    return sz2(fi()) * 1000 + sz2(P_mi(&o)) * 100 + sz2(f8()) * 10 + sz2((f16())) + o.gm(fi()) + GZ + szt(fi()) - 4380; }' \
  'syscall(60, main());' > "$T/C1.cyr"
runs C1 42 "never inlined: sz2(fi()) 4, sz2(P_mi(&o)) 4 as sz2(o.mi()), i8 / i16 calls 1 / 2, o.gm(fi()) 4, var GZ = sz2(f16()) 2"
# B2 / B3 — a narrow call meets a bound at its width (it ran `impl Show for i64` before; B3 said "no struct type in
# scope for 'x'" — the inlined body at i32 — where `gb(fi())` ran the i64 impl).
printf '%s\n' 'trait Show { fn show(self): i64; }' 'impl Show for i64 { fn show(self): i64 { return 1; } }' \
  'fn gb<T: Show>(x: T): i64 { return x.show(); }' 'fn fi(): i32 { return 3; }' \
  'fn main(): i64 { return gb(fi()); }' 'syscall(60, main());' > "$T/B2.cyr"
refused B2 "<source>:5:25: generic 'gb': its type argument does not implement trait 'Show'" "gb(fi()) with fi: i32 needs impl Show for i32 (ran impl Show for i64 before)"
printf '%s\n' 'trait Show { fn show(self): i64; }' 'impl Show for i64 { fn show(self): i64 { return 1; } }' \
  'fn gb<T: Show>(x: T): i64 { return x.show(); }' 'struct P { a: i64; }' 'impl P { fn mi(self): i32 { return 3; } }' \
  'fn main(): i64 { var o: P; o.a = 0; return gb(P_mi(&o)); }' 'syscall(60, main());' > "$T/B3.cyr"
refused B3 "<source>:6:44: generic 'gb': its type argument does not implement trait 'Show'" "gb(P_mi(&o)) with mi: i32 needs impl Show for i32, as gb(o.mi()) does"
# B4 / B5 — a narrow field / method meets a bound at its width: refused without `impl Show for i32` (ran i64's before).
printf '%s\n' 'trait Show { fn show(self): i64; }' 'impl Show for i64 { fn show(self): i64 { return 1; } }' \
  'fn gb<T: Show>(x: T): i64 { return x.show(); }' 'struct V { x: f64; y: i32; }' \
  'fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; return gb(v.y); }' 'syscall(60, main());' > "$T/B4.cyr"
refused B4 "<source>:5:55: generic 'gb': its type argument does not implement trait 'Show'" "gb(v.y) with y: i32 needs impl Show for i32 (ran impl Show for i64 before)"
printf '%s\n' 'trait Show { fn show(self): i64; }' 'impl Show for i64 { fn show(self): i64 { return 1; } }' \
  'fn gb<T: Show>(x: T): i64 { return x.show(); }' 'struct P { a: i64; }' 'impl P { fn mi(self): i32 { return 3; } }' \
  'fn main(): i64 { var o: P; o.a = 0; return gb(o.mi()); }' 'syscall(60, main());' > "$T/B5.cyr"
refused B5 "<source>:6:44: generic 'gb': its type argument does not implement trait 'Show'" "gb(o.mi()) with mi: i32 needs impl Show for i32 (ran impl Show for i64 before)"
# B6 — with `impl Show for i32`, a narrow field, method and call each call it; a narrow local and `gb<i64>(v.y)` i64's.
printf '%s\n' 'trait Show { fn show(self): i64; }' 'impl Show for i64 { fn show(self): i64 { return 1; } }' \
  'impl Show for i32 { fn show(self): i64 { return 4; } }' 'fn gb<T: Show>(x: T): i64 { return x.show(); }' \
  'fn fi(): i32 { return 3; }' 'struct V { x: f64; y: i32; }' 'struct P { a: i64; }' \
  'impl P { fn mi(self): i32 { return 3; } }' \
  'fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; var t: i32 = 3; var o: P; o.a = 0;' \
  '    if (gb(o.mi()) != 4) { return 1; } if (gb(fi()) != 4) { return 2; } if (gb<i64>(v.y) != 1) { return 3; }' \
  '    return gb(v.y) * 10 + gb(t); }' 'syscall(60, main());' > "$T/B6.cyr"
runs B6 41 "with impl Show for i32: gb(v.y) 4, gb(o.mi()) 4, gb(fi()) 4; gb(t) of an i32 local and gb<i64>(v.y) 1 (11 before)"
for b in B2 B3 B4 B5; do
    for leg in $(legs); do
        grep -qF "note: the bound on type parameter 'T' needs \`impl Show for i32\`" "$T/$b.$leg.err" \
          || bad "$b ($leg): no note naming impl Show for i32: $(grep 'note' "$T/$b.$leg.err" | head -1 || true)"
    done
done

cp tests/tcyr/crossos/generic_scalar_field_infer.tcyr "$T/A1.cyr"
runs A1 0 "tests/tcyr/crossos/generic_scalar_field_infer.tcyr"

src K1 "struct U { x; }
fn main(): i64 { var u: U; u.x = 17; return szt(u.x) + ad(u.x, u.x); }
syscall(60, main());"
runs K1 42 "regression: an untyped field binds nothing (sizeof 8), ad(u.x, u.x) the integer 34"
src K2 "$M if (ad<i64>(v.x, v.x) != ad<i64>(t, t)) { return 1; } if (ad<i64>(v.x, v.x) != 0x7FF0000000000000) { return 2; } return 42; }
syscall(60, main());"
runs K2 42 "regression: ad<i64>(v.x, v.x) keeps i64 (the bits' sum), as ad<i64>(t, t)"
src K3 "$M var w: W; return szt(w.v) * 3 + 6; }
syscall(60, main());"
runs K3 42 "regression: a struct field binds its struct (szt(w.v) 12)"
src K4 "$M var q: Q; var e: f64 = 1.0; var i: i32 = 1; q.p = &e; q.r = &i; return szt(q.p) * 4 + gsz(q.p) + gsz(q.r) - 2; }
syscall(60, main());"
runs K4 42 "regression: a *f64 field binds nothing through x: T (8), its pointee through p: *T (gsz 8, a *i32's 4)"
src K5 "$M var n: N; n.u = 200; n.h = 3; n.w = 7; n.k = true; n.q = 9; return szt(n.u) + szt(n.h) + szt(n.w) + szt(n.k) + szt(n.q) + 2; }
syscall(60, main());"
runs K5 42 "regression: u8 / u16 / u32 / bool / i64 fields bind i64 (no type argument), 8 each"
printf '%s\n' 'struct H { a: i64; b: i64; c: i64; }' 'fn rdv<U>(x: U): i64 { return x.c; }' 'struct V { x: f64; y: i32; }' \
  'fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; return rdv(v.x); }' 'syscall(60, main());' > "$T/K6.cyr"
refused K6 "<source>:4:59: generic 'rdv' has no i64 (or other scalar) instance" "regression: a stub generic given an f64 field keeps its refusal"
printf '%s\n' 'fn szt<T>(a: T): i64 { return sizeof(T); }' 'struct AV { a: f64[4]; n: i64; }' \
  'fn main(): i64 { var s: AV; return szt(s.a); }' 'syscall(60, main());' > "$T/K7.cyr"
refused K7 "array field 'a' used as a value" "regression: an array field stays refused as a value"
printf '%s\n' 'fn gsz<T>(p: *T): i64 { var k = 0; while (k < 2) { k = k + 1; } return sizeof(T) + k * 0; }' \
  'fn gs1<T>(p: *T): i64 { return sizeof(T); }' 'fn fi(): i32 { return 3; }' \
  'fn main(): i64 { return gsz(fi()) * 4 + gs1(fi()) + 2; }' 'syscall(60, main());' > "$T/K8.cyr"
runs K8 42 "regression: an i32 call given to p: *T points at nothing and binds i64 (gsz 8 never inlined, gs1 8)"

FLOOR=30
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: a field chain whose leaf is declared f64 / f32 / i8 / i16 / i32 binds a generic's x: T as that type, a method leaf and a narrow call as its free call, never inlined too (AGENT DEFAULT a31); untyped, unsigned, bool, i64, pointer, struct and array fields unchanged"
