#!/bin/sh
# Gate: a fn returning a struct BY VALUE takes a global's value and a struct-typed field's value in its `return` and
# returns a copy — 6.8.0 (AGENT DEFAULT a35, the coordinator's, 2026-12-21; met by 6.8.0's sret lane, older than 6.8.0;
# issues/archived/2026-12-21-a-struct-returning-fn-refuses-a-globals-or-a-fields-value.md).
#
# The struct-return arms took a local's name or a call: over 16 B `return GL;`, `return (GL);`, `return GO.s;`,
# `return p.s;` through a `*O` and `return b.v;` of a local `Box<P3>` were refused ("struct-return: identifier is not a
# local", "struct-return fn: return must be a bare local identifier, or a call ..."), at 9-16 B "a fn returning the 9-16
# byte struct `P2` is returned in two registers, so `return` takes a local of that struct or a call returning it — got
# `GL`" — where `return &GL;` (6.7.13's D4 (a) makes it `return GL;`) and `var t: P3 = GL; return t;` compiled and
# returned the copy. The arm (`_ret_sval`, src/frontend/parse/fn/ret_agg.cyr, asked by `_ret_ptr_src`, which both
# classes and an inline replay carrying its class ask): the value's address — an inline global's static one, as `&GL`
# takes it (`_ret_gsid`: no local, capture or own-file fn of the name), or a struct-typed field's from its whole-field
# record (`_sfv_rret`), wherever the field lives — parked and S's bytes copied through it into a temp, exactly what
# `return &GL;` emits. A value of another struct is refused in the 8 B class's words (`_ret_sid_refuse`).
#
#   R0  the filed repro verbatim: exit 86 (77 + 9); its binary equals its `return &GL;` twin's on every leg; R0b the
#       9-16 B twin 78; R0c the 8 B twin 70 (a regression row: one word, green before).
#   R1  24 B: `return GL;`, `(GL)`, `((GL))`, `GO.s`, `(GO.s)`, `(GO).s`, `GWW.o.s`, `p.s` (p: `*O`), `b.v` of a local
#       `Box<P3>`, a local's `l.s`, a by-value parameter's `o.s`, a temporary's `mko().s` and `(mko()).s`, a `: *O`
#       call's `gpo().s`, a handle's `q.s`, `w.o.s` (w: `*WW`); the copies are copies (GL, GO as they were).
#   R2  the same at 16 B (two registers). R3 at 8 B (one word: a regression row, green before).
#   R4  24 B: an `#inline` fn's `return GL;`, `return (GO.s);`, `return p.s;` and two returns; a generic's `return GL;`,
#       `return p.v;` (p: `*Box<T>`), `return b.v;` of a local `Box<T>`, all at T = P3; a generic returning P3; a
#       method's `return self.s;` (self untyped, `self: O`, `self: *O`); under a `defer`; in a loop and after it.
#   R5  the same at 16 B. R6 at 8 B (a regression row, green before).
#   R7  odd sizes: 12 B (two registers) and 20 B (the result pointer), a global and a field; 3 B (one word) kept.
#   R8  a name that is no global here: the module file's own fn `gl` before another file's global `gl` (6.7.23's D9)
#       stays refused (a regression row, green before); R8b without the fn, the other file's global is the value.
#   R9  `--syntax-only` takes the repro (it refused it).
#   X   another struct's value stays refused, now naming it, once, in the 8 B class's words: *a fn returning the struct
#       `P3` takes a value of that struct, or a pointer to one — got `GO.q` (a `P2`)* — a global, `(GQ)`, a field, a
#       field through a pointer, an `#inline` fn's, a generic's instance at T = P3; X1 24 B, X2 16 B; X3 8 B (green
#       before, in the same words).
# Kept (regression rows, green before): K1 a local's `return t;`, a parameter's `return p;`, a handle's `return h;`,
# a call's `return mk();`, `return &GL;`, `return *gp;` at 24 and 16 B; K2 an inline `Str` global returned from a fn
# returning `Str` is its header's address and a frame's inline `Str` is refused (6.7.16's D19 / D20); K3 a scalar
# global into a struct fn stays refused. RA tests/tcyr/crossos/struct_return_global_field.tcyr.
#
#   M  (met beside a35, pre-existing) the three refusals that state what a struct fn's `return` takes said "a local or a
#      call" — *struct-return: identifier is not a local*, *struct-return fn: return must be a bare local identifier, or
#      a call to a fn returning the same struct*, *... two registers, so `return` takes a local of that struct or a call
#      returning it* — and a35 takes a global and a field too: each names them now. K3 a scalar global into a 24-byte
#      fn (*struct-return: identifier is not a local or a global of the fn's struct*), K3b into a 16-byte fn (*... takes
#      a local, a global or a field of that struct, or a call returning it — got `G`*), K3c `return 5;` from a 24-byte
#      fn (*struct-return fn: return must be a local, a global or a field of the fn's struct, or a call to a fn
#      returning it*). Each RED before (the old words); the rows of the other gates that quote them are re-pinned.
#   N  (met beside a35, pre-existing) the 8 B class named another struct's whole field by its last name (`return GO.v;`
#      *... got `v` (a `Q1`)*), where the wider classes name the chain since a35 (`GO.q`): `_ret_fld_nm` writes it as
#      the source spells it. X3b `GO.v`, X3c `(p.v)` (RED before: `v`).
#
# Every row runs on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix); a missing tool is a SKIP
# that names it. A refusal is one error line naming the value, no warning, no binary.
#
# MUTATION LEDGER (2026-12-21; replayed by programs/dev/mutate.cyr from the lines below):
#   the tree before (53be25e89, this gate laid over it) -> RED: R0, R0b, R1, R2, R4, R5, R7, R8b, R9, X1, X2, RA on every
#   leg (R0c, R3, R6, X3a, K1, K2 green; R8 and K3 green in that commit's refusal words)
#   the M commit's parent (4c4bad7df, this gate laid over it) -> RED: R8, K3, K3b, K3c on every leg
#   the N commit's parent (9216034b8, this gate laid over it) -> RED: X3b, X3c on every leg
#   M-RV1 `_ret_ptr_src` without `_ret_sval`              -> R0
#   M-RV2 `_ret_sval` without the field arm               -> R1
#   M-RV3 `_ret_sval` copying another struct              -> X1a
#   M-RV4 `_ret_gsid` taking a local                      -> K1
#   M-RV5 `_ret_gsid` before the file's own fn             -> R8
#   M-RV6 `_ret_sval` without the global's address        -> R0
#   M-RV7 `_ret_sval` naming no value                     -> X1c
#   M-RM1 the retptr name refusal's old words             -> K3
#   M-RM2 the pair refusal's old words (its two `_ew`s)   -> K3b
#   M-RM3 the retptr value refusal's old words            -> K3c
#   M-RN1 `_ret_fld_nm` naming the last name              -> X3b
# mutant: M-RV1 src/frontend/parse/fn/ret_agg.cyr _ret_ptr_src "{ return _ret_sval(S, a, pe, e); }" => "{ return 0 - 1; }" -> "R0 "
# mutant: M-RV2 src/frontend/parse/fn/ret_agg.cyr _ret_sval "    else { t = _sfv_ty(S, a, pe); }" => "" -> "R1 "
# mutant: M-RV3 src/frontend/parse/fn/ret_agg.cyr _ret_sval "    if (t != _cur_fn_ret_sid) {" => "    if (t == 0 - 7) {" -> "X1a "
# mutant: M-RV4 src/frontend/parse/fn/ret_agg.cyr _ret_gsid "        if (FINDLOCAL(S, noff) >= 0) { return 0; }" => "" -> "K1 "
# mutant: M-RV5 src/frontend/parse/fn/ret_agg.cyr _ret_gsid "    if (_mod_fn_first(S, noff) == 1) { return 0; }" => "" -> "R8 "
# mutant: M-RV6 src/frontend/parse/fn/ret_agg.cyr _ret_sval "        EVADDR(S, FINDVAR(S, TOKVAL(S, a)));" => "        PCMPE(S);" -> "R0 "
# mutant: M-RV7 src/frontend/parse/fn/ret_agg.cyr _ret_sval "_src_span_nm(S, a, pe, TOKVAL(S, pe - 1))" => "TOKVAL(S, a)" -> "X1c "
# mutant: M-RM1 src/frontend/parse/fn/ret_agg.cyr _ret_struct_big "is not a local or a global of the fn's struct\", 71" => "is not a local\", 40" -> "K3 "
# mutant: M-RM2 src/frontend/parse/fn/call_agg.cyr _refuse_pair_return "takes a local, a global or a field of that struct, \", 95);\n    _ew(\"or a call returning it — got `\", 32);" => "takes a local of that struct or a call returning it — got `\", 105);" -> "K3b "
# mutant: M-RM3 src/frontend/parse/fn/ret_agg.cyr _ret_struct_big "            ERR_MSG(S, \"struct-return fn: return must be a local, a global or a field of the fn's struct, or a call to a fn returning it\", 112);\n        }\n        var srn_noff" => "            ERR_MSG(S, \"struct-return fn: return must be a bare local identifier, or a call to a fn returning the same struct\", 101);\n        }\n        var srn_noff" -> "K3c "
# mutant: M-RN1 src/frontend/parse/fn/ret_agg.cyr _ret_fld_nm "    return _src_span_nm(S, ist, GTI(S) - k, dflt);" => "    return dflt;" -> "X3b "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=struct_return_global_field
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

# compile <leg> <name>: $T/<name>.<leg> (+ .err); rc in $crc. CYCC_SO=1: --syntax-only on x86_64.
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
# execute <leg> <name>: runs $T/<name>.<leg>; its exit in $got, its last output line in $last
execute() {
    got=0
    chmod +x "$T/$2.$1"
    case $1 in
        x86_64)  timeout 60 "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        aarch64) timeout 120 qemu-aarch64 "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        cx)      timeout 120 "$T/cxvm" < "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        pe)      cp "$T/$2.$1" "$T/$2.exe"
                 (cd "$T" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                     WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$2.exe" > "$T/$2.$1.out" 2> /dev/null) || got=$? ;;
    esac
    last=$(tail -1 "$T/$2.$1.out" | tr -d '\r')
}
# refused <name> <fragment> <what>: the source is $T/<name>.cyr; ONE `^error` line, holding <fragment>; no warning,
# no binary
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
# runs <name> <want> <what>: compiles with no error or warning and exits <want> on every leg
runs() {
    rows=$((rows + 1))
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        if grep -q '^warning' "$T/$1.$leg.err"; then bad "$1 $3 ($leg): a warning: $(grep '^warning' "$T/$1.$leg.err" | head -1)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" = "$2" ]; then ok "$1 $3 ($leg): exit $got"; else bad "$1 $3 ($leg): exit $got, want $2"; fi
    done
}
# tcyr <name> <file>: the crossos values file builds and passes every assertion on every leg
tcyr() {
    rows=$((rows + 1))
    [ -f "$2" ] || { bad "$1 $2 is missing"; return; }
    N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$2")
    cp "$2" "$T/$1.cyr"
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $2 ($leg): did not build: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" -eq 0 ] && [ "$last" = "$N passed, 0 failed ($N total)" ]; then ok "$1 ($leg): $last"
        else bad "$1 ($leg): exit $got, '$last' (want $N passed): $(grep FAIL "$T/$1.$leg.out" | head -2 | tr '\n' ' ')"; fi
    done
}

echo "=== R (a35): a struct-returning fn takes a global's value and a struct-typed field's value, a copy ==="
printf '%s\n' 'struct P3 { x; y; z; }' 'var GL: P3 = P3 { 77, 8, 9 };' 'fn r3(): P3 { return GL; }' \
  'fn main(): i64 { var t: P3 = r3(); return t.x + t.z; }' 'syscall(60, main());' > "$T/R0.cyr"
# the twin: `return &GL;` (6.7.13's D4 (a): the struct it points at) — the same copy, so the same bytes
sed 's/return GL; }$/return \&GL; }/' "$T/R0.cyr" > "$T/R0t.cyr"
runs R0 86 "the filed repro verbatim: return GL; from a 24-byte P3 fn is a copy (77 + 9; refused before)"
rows=$((rows + 1))
for leg in $(legs); do
    compile "$leg" R0
    c0=$crc
    compile "$leg" R0t
    if [ "$c0" -eq 0 ] && [ "$crc" -eq 0 ] && [ -s "$T/R0.$leg" ] && cmp -s "$T/R0.$leg" "$T/R0t.$leg"; then
        ok "R0 the repro's binary equals its return &GL; twin's ($leg)"
    else bad "R0 ($leg): the repro (rc $c0) and its return &GL; twin (rc $crc) differ"; fi
done
printf '%s\n' 'struct P2 { x; y; }' 'var GL: P2 = P2 { 70, 8 };' 'fn r2(): P2 { return GL; }' \
  'fn main(): i64 { var t: P2 = r2(); return t.x + t.y; }' 'syscall(60, main());' > "$T/R0b.cyr"
runs R0b 78 "the 9-16 B twin: return GL; from a 16-byte P2 fn (two registers; refused before)"
printf '%s\n' 'struct P1 { x; }' 'var GL: P1 = P1 { 70 };' 'fn r1(): P1 { return GL; }' \
  'fn main(): i64 { var t: P1 = r1(); return t.x; }' 'syscall(60, main());' > "$T/R0c.cyr"
runs R0c 70 "the 8 B twin: one word (a regression row)"

# The shape matrix at a size: struct P3 is <fields>; the checker compares <cmp>.
cat > "$T/R1.cyr" <<'EOF'
include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct O { n; s: P3; m; }
struct WW { k; o: O; }
struct Box<T> { v: T; n; }
var GL: P3 = P3 { 77, 8, 9 };
var GO: O = O { 1, 70, 6, 3, 2 };
var GWW: WW = WW { 5, 6, 60, 4, 2, 8 };
fn gpo(): *O { return &GO; }
fn mko(): O { var l: O = O { 1, 50, 5, 1, 2 }; return l; }
fn r1(): P3 { return GL; }
fn r2(): P3 { return (GL); }
fn r3(): P3 { return ((GL)); }
fn r4(): P3 { return GO.s; }
fn r5(): P3 { return (GO.s); }
fn r6(): P3 { return (GO).s; }
fn r7(): P3 { return GWW.o.s; }
fn r8(p: *O): P3 { return p.s; }
fn r9(): P3 { var b: Box<P3> = Box<P3> { GL, 9 }; b.v.y = 1; return b.v; }
fn r10(): P3 { var l: O = GO; l.s.x = 40; return l.s; }
fn r11(o: O): P3 { o.s.x = 30; return o.s; }
fn r12(): P3 { return mko().s; }
fn r13(): P3 { return gpo().s; }
fn r14(): P3 { var q: O = alloc(40); q.s.x = 20; q.s.y = 1; q.s.z = 2; return q.s; }
fn r15(w: *WW): P3 { return w.o.s; }
fn r16(): P3 { return (mko()).s; }
fn ck(t: P3, x, y, z): i64 { if (t.x != x) { return 1; } if (t.y != y) { return 1; } if (t.z != z) { return 1; } return 0; }
fn main(): i64 {
    alloc_init();
    var e = 0;
    e = e * 2 + ck(r1(), 77, 8, 9);
    e = e * 2 + ck(r2(), 77, 8, 9);
    e = e * 2 + ck(r3(), 77, 8, 9);
    e = e * 2 + ck(r4(), 70, 6, 3);
    e = e * 2 + ck(r5(), 70, 6, 3);
    e = e * 2 + ck(r6(), 70, 6, 3);
    e = e * 2 + ck(r7(), 60, 4, 2);
    e = e * 2 + ck(r8(&GO), 70, 6, 3);
    e = e * 2 + ck(r9(), 77, 1, 9);
    e = e * 2 + ck(r10(), 40, 6, 3);
    e = e * 2 + ck(r11(GO), 30, 6, 3);
    e = e * 2 + ck(r12(), 50, 5, 1);
    e = e * 2 + ck(r13(), 70, 6, 3);
    e = e * 2 + ck(r14(), 20, 1, 2);
    e = e * 2 + ck(r15(&GWW), 60, 4, 2);
    e = e * 2 + ck(r16(), 50, 5, 1);
    var t: P3 = r1();
    t.x = 1;
    var u: P3 = r4();
    u.x = 2;
    if (GL.x != 77) { e = e + 100000; }
    if (GO.s.x != 70) { e = e + 200000; }
    if (GO.n + GO.m != 3) { e = e + 400000; }
    if (e == 0) { return 42; }
    return e % 251 + 1;
}
syscall(60, main());
EOF
# R2: the same at 16 B (P3 = { x; z; }); R3: at 8 B ({ x; })
sed -e 's/struct P3 { x; y; z; }/struct P3 { x; z; }/' -e 's/P3 { 77, 8, 9 }/P3 { 77, 9 }/' \
    -e 's/O { 1, 70, 6, 3, 2 }/O { 1, 70, 3, 2 }/' -e 's/WW { 5, 6, 60, 4, 2, 8 }/WW { 5, 6, 60, 2, 8 }/' \
    -e 's/O { 1, 50, 5, 1, 2 }/O { 1, 50, 1, 2 }/' -e 's/b\.v\.y = 1;/b.v.z = 7;/' -e 's/q\.s\.y = 1; //' -e 's/alloc(40)/alloc(32)/' \
    -e 's/if (t\.y != y) { return 1; } //' -e 's/ck(r9(), 77, 1, 9)/ck(r9(), 77, 1, 7)/' "$T/R1.cyr" > "$T/R2.cyr"
sed -e 's/struct P3 { x; z; }/struct P3 { x; }/' -e 's/P3 { 77, 9 }/P3 { 77 }/' \
    -e 's/O { 1, 70, 3, 2 }/O { 1, 70, 2 }/' -e 's/WW { 5, 6, 60, 2, 8 }/WW { 5, 6, 60, 8 }/' \
    -e 's/O { 1, 50, 1, 2 }/O { 1, 50, 2 }/' -e 's/b\.v\.z = 7; //' -e 's/q\.s\.z = 2; //' -e 's/alloc(32)/alloc(24)/' \
    -e 's/if (t\.z != z) { return 1; } //' "$T/R2.cyr" > "$T/R3.cyr"
runs R1 42 "24 B: GL, (GL), ((GL)), GO.s, (GO.s), (GO).s, GWW.o.s, p.s, a local Box's b.v, l.s, a parameter's o.s, mko().s, (mko()).s, gpo().s, a handle's q.s, w.o.s — copies"
runs R2 42 "16 B (two registers): the same shapes — copies"
runs R3 42 "8 B (one word): the same shapes (a regression row)"

cat > "$T/R4.cyr" <<'EOF'
include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct O { n; s: P3; m; }
struct Box<T> { v: T; n; }
var GL: P3 = P3 { 77, 8, 9 };
var GO: O = O { 1, 70, 6, 3, 2 };
var GB: Box<P3> = Box<P3> { 11, 12, 13, 5 };
var GC = 0;
#inline fn i1(): P3 { return GL; }
#inline fn i2(): P3 { return (GO.s); }
#inline fn i3(p: *O): P3 { return p.s; }
#inline fn i4(k): P3 { if (k == 1) { return GL; } return GO.s; }
fn g1<T>(x: T): T { return GL; }
fn g2<T>(p: *Box<T>): T { return p.v; }
fn g3<T>(x: T): T { var b: Box<T> = Box<T> { x, 1 }; return b.v; }
fn g4<T>(x: T): P3 { return GO.s; }
fn g5<T>(x: T): T { return GB.v; }
impl O { fn gs(self): P3 { return self.s; } fn gv(self: O): P3 { return self.s; } fn gp(self: *O): P3 { return self.s; } }
fn rd(): P3 { defer { GC = GC + 1; } return GL; }
fn rl(n): P3 { var i = 0; while (i < 10) { if (i == n) { return GO.s; } i = i + 1; } return GL; }
fn ck(t: P3, x, y, z): i64 { if (t.x != x) { return 1; } if (t.y != y) { return 1; } if (t.z != z) { return 1; } return 0; }
fn main(): i64 {
    alloc_init();
    var e = 0;
    e = e * 2 + ck(i1(), 77, 8, 9);
    e = e * 2 + ck(i2(), 70, 6, 3);
    e = e * 2 + ck(i3(&GO), 70, 6, 3);
    e = e * 2 + ck(i4(1), 77, 8, 9);
    e = e * 2 + ck(i4(2), 70, 6, 3);
    e = e * 2 + ck(g1(GL), 77, 8, 9);
    e = e * 2 + ck(g2(&GB), 11, 12, 13);
    e = e * 2 + ck(g3(GO.s), 70, 6, 3);
    e = e * 2 + ck(g4(5), 70, 6, 3);
    e = e * 2 + ck(g5(GL), 11, 12, 13);
    e = e * 2 + ck(GO.gs(), 70, 6, 3);
    e = e * 2 + ck(GO.gv(), 70, 6, 3);
    e = e * 2 + ck(GO.gp(), 70, 6, 3);
    e = e * 2 + ck(rd(), 77, 8, 9);
    e = e * 2 + ck(rl(3), 70, 6, 3);
    e = e * 2 + ck(rl(20), 77, 8, 9);
    var t: P3 = i1();
    t.x = 1;
    var u: P3 = g1(GL);
    u.y = 2;
    if (GL.x != 77) { e = e + 100000; }
    if (GL.y != 8) { e = e + 200000; }
    if (GC != 1) { e = e + 400000; }
    if (e == 0) { return 42; }
    return e % 251 + 1;
}
syscall(60, main());
EOF
sed -e 's/struct P3 { x; y; z; }/struct P3 { x; z; }/' -e 's/P3 { 77, 8, 9 }/P3 { 77, 9 }/' \
    -e 's/O { 1, 70, 6, 3, 2 }/O { 1, 70, 3, 2 }/' -e 's/Box<P3> { 11, 12, 13, 5 }/Box<P3> { 11, 13, 5 }/' \
    -e 's/if (t\.y != y) { return 1; } //' -e 's/u\.y = 2;/u.z = 2;/' -e 's/GL\.y != 8/GL.z != 9/' "$T/R4.cyr" > "$T/R5.cyr"
sed -e 's/struct P3 { x; z; }/struct P3 { x; }/' -e 's/P3 { 77, 9 }/P3 { 77 }/' \
    -e 's/O { 1, 70, 3, 2 }/O { 1, 70, 2 }/' -e 's/Box<P3> { 11, 13, 5 }/Box<P3> { 11, 5 }/' \
    -e 's/if (t\.z != z) { return 1; } //' -e 's/u\.z = 2;/u.x = 2;/' -e 's/GL\.z != 9/GL.x != 77/' "$T/R5.cyr" > "$T/R6.cyr"
runs R4 42 "24 B: #inline fns, generics at T = P3 (GL, p.v, a local Box<T>'s b.v, GB.v), a generic returning P3, methods (self, self: O, self: *O), a defer, a loop — copies"
runs R5 42 "16 B: the same"
runs R6 42 "8 B: the same (a regression row)"

cat > "$T/R7.cyr" <<'EOF'
struct P12 { x; y: i32; }
struct P20 { x; y; z: i32; }
struct B3 { a: u8; b: u8; c: u8; }
struct O { n; s: P12; t: P20; u: B3; m; }
var G12: P12 = P12 { 70, 5 };
var G20: P20 = P20 { 60, 4, 3 };
var GB3: B3 = B3 { 1, 2, 3 };
var GO: O = O { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
fn r12(): P12 { return G12; }
fn r20(): P20 { return G20; }
fn rb3(): B3 { return GB3; }
fn f12(): P12 { return GO.s; }
fn f20(): P20 { return GO.t; }
fn fb3(): B3 { return GO.u; }
fn main(): i64 {
    GO.n = 1; GO.s.x = 50; GO.s.y = 6; GO.t.x = 40; GO.t.y = 7; GO.t.z = 8; GO.u.a = 9; GO.u.b = 10; GO.u.c = 11; GO.m = 12;
    var e = 0;
    var a: P12 = r12(); if (a.x != 70 || a.y != 5) { e = e + 1; }
    var b: P20 = r20(); if (b.x != 60 || b.y != 4 || b.z != 3) { e = e + 2; }
    var c: B3 = rb3(); if (c.a != 1 || c.b != 2 || c.c != 3) { e = e + 4; }
    var d: P12 = f12(); if (d.x != 50 || d.y != 6) { e = e + 8; }
    var f: P20 = f20(); if (f.x != 40 || f.y != 7 || f.z != 8) { e = e + 16; }
    var g: B3 = fb3(); if (g.a != 9 || g.b != 10 || g.c != 11) { e = e + 32; }
    if (e == 0) { return 42; }
    return e;
}
syscall(60, main());
EOF
runs R7 42 "odd sizes: a 12-byte (two registers) and a 20-byte (the result pointer) global and field; a 3-byte one (one word)"

# R8: a module file `fns.cyr` (mod us;) whose own fn `gl` comes before another file's global `gl` (6.7.23's D9)
mkdir -p "$T/m8" "$T/m8b"
printf '%s\n' 'mod us;' 'fn gl(): i64 { return 4; }' 'fn r3(): P3 { return gl; }' > "$T/m8/fns.cyr"
printf '%s\n' 'mod us;' 'fn r3(): P3 { return gl; }' > "$T/m8b/fns.cyr"
printf '%s\n' 'struct P3 { x; y; z; }' 'var gl: P3 = P3 { 77, 8, 9 };' "include \"$T/m8/fns.cyr\"" \
  'fn main(): i64 { var t: P3 = us_r3(); return t.x; }' 'syscall(60, main());' > "$T/R8.cyr"
sed "s#$T/m8/fns.cyr#$T/m8b/fns.cyr#" "$T/R8.cyr" > "$T/R8b.cyr"
export CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1   # the module files live in $T
refused R8 "fns.cyr:3:22: struct-return: identifier is not a local or a global of the fn's struct" "the module's own fn gl before another file's global gl: no global value (a regression row)"
runs R8b 77 "without that fn the other file's global gl is the value (refused before)"
unset CYRIUS_ALLOW_ABSOLUTE_INCLUDES
rows=$((rows + 1))
if "$CC" --syntax-only < "$T/R0.cyr" > /dev/null 2> "$T/R9.err" && ! grep -q '^error' "$T/R9.err"; then
    ok "R9 --syntax-only takes the repro (it refused it)"
else bad "R9 --syntax-only refused the repro: $(grep '^error' "$T/R9.err" | head -1 || true)"; fi
tcyr RA tests/tcyr/crossos/struct_return_global_field.tcyr

echo "=== X (a35): another struct's value stays refused, naming it ==="
MS='takes a value of that struct, or a pointer to one — got'
XH='include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct P1 { a; }
struct Q3 { a; b; c; }
struct Q1 { a; }
struct O { n; s: P3; q: P2; u: Q3; v: Q1; m; }
var GQ: Q3 = Q3 { 1, 2, 3 };
var G2: P2 = P2 { 1, 2 };
var G3: P3 = P3 { 1, 2, 3 };
var G1: Q1 = Q1 { 1 };
var GO: O = O { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 };
'
# xrow <name> <line:col> <value as named> <its struct> <fn> <what>: the fn at line 13, a `main` that calls none of it
xrow() {
    printf '%s%s\nfn main(): i64 { return 0; }\nsyscall(60, main());\n' "$XH" "$5" > "$T/$1.cyr"
    refused "$1" "$2: a fn returning the struct \`$7\` $MS \`$3\` (a \`$4\`)" "$6"
}
xrow X1a 13:21 GQ Q3 'fn r(): P3 { return GQ; }' "24 B: return GQ; of a Q3" P3
xrow X1b 13:22 GQ Q3 'fn r(): P3 { return (GQ); }' "24 B: return (GQ);" P3
xrow X1c 13:21 GO.u Q3 'fn r(): P3 { return GO.u; }' "24 B: return GO.u; of a Q3 field" P3
xrow X1d 13:21 GO.q P2 'fn r(): P3 { return GO.q; }' "24 B: return GO.q; of a 16-byte P2 field" P3
xrow X1e 13:26 p.u Q3 'fn r(p: *O): P3 { return p.u; }' "24 B: return p.u; through a *O" P3
xrow X1f 13:29 GQ Q3 '#inline fn r(): P3 { return GQ; }
fn c(): i64 { var t: P3 = r(); return t.x; }' "24 B: an #inline fn's return GQ; (replayed)" P3
xrow X1g 13:27 GQ Q3 'fn r<T>(x: T): T { return GQ; }
fn c(): i64 { var t: P3 = r(G3); return t.x; }' "24 B: a generic's return GQ; at T = P3 (once)" P3
xrow X2a 13:21 G3 P3 'fn r(): P2 { return G3; }' "16 B: return G3; of a P3" P2
xrow X2b 13:21 GO.s P3 'fn r(): P2 { return GO.s; }' "16 B: return GO.s; of a P3 field" P2
xrow X2c 13:26 p.u Q3 'fn r(p: *O): P2 { return p.u; }' "16 B: return p.u; through a *O" P2
xrow X2d 13:29 G3 P3 '#inline fn r(): P2 { return G3; }
fn c(): i64 { var t: P2 = r(); return t.a; }' "16 B: an #inline fn's return G3;" P2
xrow X3a 13:21 G1 Q1 'fn r(): P1 { return G1; }' "8 B: return G1; of a Q1 (a regression row)" P1
xrow X3b 13:21 GO.v Q1 'fn r(): P1 { return GO.v; }' "8 B: return GO.v; of a Q1 field, named as written (met)" P1
xrow X3c 13:26 p.v Q1 'fn r(p: *O): P1 { return (p.v); }' "8 B: return (p.v); through a *O, named as written (met)" P1

echo "=== K: kept (regression rows) ==="
cat > "$T/K1.cyr" <<'EOF'
include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { x; y; }
var GL: P3 = P3 { 77, 8, 9 };
var GL2: P2 = P2 { 70, 8 };
var GP: *P3 = 0;
fn mk(): P3 { var t: P3 = P3 { 1, 2, 3 }; return t; }
fn k1(): P3 { var t: P3 = GL; t.x = 5; return t; }
fn k2(p: P3): P3 { return p; }
fn k3(): P3 { var h: P3 = alloc(24); h.x = 4; h.y = 4; h.z = 4; return h; }
fn k4(): P3 { return mk(); }
fn k5(): P3 { return &GL; }
fn k6(): P3 { return *GP; }
fn k7(): P2 { var t: P2 = GL2; t.x = 6; return t; }
fn k8(): P2 { return &GL2; }
fn main(): i64 {
    alloc_init();
    GP = &GL;
    var a: P3 = k1(); var b: P3 = k2(GL); var c: P3 = k3(); var d: P3 = k4(); var e: P3 = k5(); var f: P3 = k6();
    var g: P2 = k7(); var h: P2 = k8();
    if (a.x != 5 || b.x != 77 || c.z != 4 || d.y != 2 || e.z != 9 || f.x != 77 || g.x != 6 || h.y != 8) { return 1; }
    return 42;
}
syscall(60, main());
EOF
runs K1 42 "a local's return t;, a parameter's return p;, a handle's return h;, return mk();, return &GL;, return *GP; at 24 and 16 B"
cat > "$T/K2.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
var GS: Str = Str { "abc", 3 };
fn rs(): Str { return GS; }
fn main(): i64 { alloc_init(); var s = rs(); return (s == &GS) * 40 + str_len(s) - 1; }
syscall(60, main());
EOF
runs K2 42 "an inline Str global returned from a fn returning Str is its header's address (6.7.16's D19 / D20)"
printf '%s\n' 'include "lib/alloc.cyr"' 'include "lib/string.cyr"' 'include "lib/str.cyr"' \
  'fn rt(): Str { var t: Str = Str { "abc", 3 }; return t; }' 'fn main(): i64 { return 0; }' 'syscall(60, main());' > "$T/K2b.cyr"
refused K2b "cannot return the inline Str" "a frame's inline Str returned stays refused (D19)"
printf '%s\n' 'struct P3 { x; y; z; }' 'var G = 5;' 'fn r(): P3 { return G; }' 'fn main(): i64 { return 0; }' 'syscall(60, main());' > "$T/K3.cyr"
refused K3 "3:21: struct-return: identifier is not a local or a global of the fn's struct" "a scalar global into a 24-byte struct fn stays refused, naming what return takes (met)"
printf '%s\n' 'struct P2 { x; y; }' 'var G = 5;' 'fn r(): P2 { return G; }' 'fn main(): i64 { return 0; }' 'syscall(60, main());' > "$T/K3b.cyr"
refused K3b "3:21: a fn returning the 9-16 byte struct \`P2\` is returned in two registers, so \`return\` takes a local, a global or a field of that struct, or a call returning it — got \`G\`" "a scalar global into a 16-byte struct fn: the pair refusal names what return takes (met)"
printf '%s\n' 'struct P3 { x; y; z; }' 'fn r(): P3 { return 5; }' 'fn main(): i64 { return 0; }' 'syscall(60, main());' > "$T/K3c.cyr"
refused K3c "2:21: struct-return fn: return must be a local, a global or a field of the fn's struct, or a call to a fn returning it" "return 5; from a 24-byte struct fn names what return takes (met)"

FLOOR=35
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: a struct-returning fn takes a global's value and a struct-typed field's value and returns a copy, at every size, inline and generic (a35); another struct's value refused by name"
