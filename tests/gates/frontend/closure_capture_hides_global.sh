#!/bin/sh
# tests/gates/frontend/closure_capture_hides_global.sh — 6.8.5
#
# IN A CLOSURE A CAPTURED NAME IS THE ENCLOSING VARIABLE, WHATEVER GLOBAL HAS THE SAME NAME.
#
# THE DEFECT (6.8.4 and before, every target; met beside issues/archived/2026-12-25-a-captured-struct-by-its-bare-name-is-an-address.md).
# A read finds the capture first. The lookups that take or judge an argument asked for a local and then for a global: `|x| v3(s)`
# with a captured `var s = alloc(24);` and a `var s = K3 { 9, 9, 9 };` at top level passed the global's address, with no message,
# and others refused the call for the global's type. And T of a generic struct was never taken from a captured `b: Bx<i32>`:
# `gx(b)` was "a parameter of a different struct type", where the fn that declares b calls gx at i32.
#
# THE FIX. `_findvar_core` (src/frontend/parse/types/lookup.cyr), the one lookup of a global by a name in the source, finds none
# for a name the closure captured; `_gsc_cap` (parse/fn/generic.cyr) is the generic struct a capture holds.
#
# ROWS. A: a shape of use beside no global of the name, an inline struct, another struct, an integer, a typed array, a `Str`
# and a generic struct: one value for all seven, the fn's own, and no message. B: T of a captured generic struct, by its name,
# its address, a pointer to it and a handle, beside the same. C: a name nothing captured is the global; an enum of the captured name. T: tests/tcyr/crossos/
# closure_capture_hides_global.tcyr on every target.
#
# mutant: global_is_found src/frontend/parse/types/lookup.cyr _findvar_core "if (_cl_cap_esl(S, nm) >= 0) { return 0 - 1; }" => "if (_cl_cap_esl(S, nm) >= 0) { nm = nm; }" -> "A1 "
# mutant: carrier_not_seen src/frontend/parse/fn/generic.cyr _gsc_name "    if (_cl_cap_esl(S, noff) >= 0) { return _gsc_cap(S, noff, 0); }" => "" -> "B1 "
# mutant: carrier_address_not_seen src/frontend/parse/fn/generic.cyr _gsc_addr_of "    if (_cl_cap_esl(S, noff) >= 0) { return _gsc_cap(S, noff, 1); }" => "" -> "B3 "
# mutant: pointer_slot_is_the_struct src/frontend/parse/fn/generic.cyr _gsc_cap "    if (amp == 1) { if (_cl_snap_span(esl) < 1) { return 0; } }" => "" -> "B8 "
# mutant: enum_is_read src/frontend/parse/expr/factor.cyr _pf_ident "if (_cl_cap_esl(S, noff) >= 0) { _base_is_var = 1; }" => "" -> "C3 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC=$(pwd)/$CC ;; esac
G=closure_capture_hides_global
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
mkdir -p "$T/cc"
skips=0

cat > "$T/head" <<'X'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct K1 { x; }
struct K3 { x; y; z; }
struct Bx<T> { v: T; n; }
struct F2 { a; b; }
struct FS { s: Str; n; }
impl K1 { fn at(self, k: K3): i64 { return k.x * 10 + k.z; } fn len(self, t: Str): i64 { return str_len(t); } }
fn v3(k: K3): i64 { return k.x * 10 + k.z; }
fn p3(k: *K3): i64 { return k.x * 10 + k.z; }
#inline
fn v3i(k: K3): i64 { return k.x * 10 + k.z; }
fn gt<T>(k: T): i64 { return sizeof(T); }
fn gx<T>(b: Bx<T>): i64 { return sizeof(T) * 10 + b.n; }
fn gp<T>(b: *Bx<T>): i64 { return sizeof(T) * 10 + b.n; }
fn gq<T>(p: *T): i64 { return sizeof(T); }
fn mk(): i64 { var r = alloc(24); store64(r, 5); store64(r + 8, 6); store64(r + 16, 7); return r; }
X
# the globals of the name, `-` for none
cat > "$T/globals" <<'X'
-
var s = K3 { 9, 9, 9 };
var s = K1 { 9 };
var s = 9;
var s: i32[4];
var s: Str = 0;
var s: Bx<i8> = Bx<i8> { 9, 9 };
X
NG=$(grep -c . "$T/globals")
[ "$NG" = 7 ] || { echo "FAIL: $G: $NG globals (want 7)"; exit 1; }

# shape <id> <the value> <the enclosing variable> <the closure's body>: the same beside every global, in the fn too
shape() {
    red=""
    while IFS= read -r g; do
        [ "$g" != - ] || g=""
        { cat "$T/head"; printf '%s\n' "$g" "fn inf(x): i64 { $3 $4 }" "fn inc(): i64 { $3 var f = |x| { $4 }; return fncall1(f, 0); }" 'alloc_init();' 'var e = inc();' 'if (inf(0) != e) { e = 200; }' 'syscall(60, e);'; } > "$T/p.cyr"
        rc=0; timeout 60 "$CC" < "$T/p.cyr" > "$T/p" 2> "$T/err" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/p" ] || grep -qaE '^(error|warning)' "$T/err"; then red="$red [${g:-no global}: rc $rc: $(grep -aE -m1 '^(error|warning)' "$T/err" | cut -c1-140)]"; continue; fi
        chmod +x "$T/p"
        x=0; timeout 20 "$T/p" > /dev/null 2>&1 || x=$?
        [ "$x" = "$2" ] || red="$red [${g:-no global}: $x, want $2]"
    done < "$T/globals"
    if [ -z "$red" ]; then ok "$1 $4 is $2 beside each of $NG"; else bad "$1 $4:$red"; fi
}

echo "A. a captured name and a global of it"
shape A1 57 'var s = mk();' 'return v3(s);'
shape A2 57 'var s = mk();' 'return p3(s);'
shape A3 57 'var s = mk();' 'var m = K1 { 1 }; return m.at(s);'
shape A4 57 'var s = mk();' 'return v3i(((s)));'
shape A5 57 'var s = mk();' 'var q: K3 = s; return q.x * 10 + q.z;'
shape A6 57 'var s = mk();' 'var c = || v3(s) + x; return fncall0(c);'
shape A7 51 'var s = 5;' 'var q = (s, 1); return q.0 * 10 + q.1;'
shape A8 5 'var s = 5;' 'return if (x == 0) { s } else { 0 };'
shape A9 4 'var s = str_from("abcd");' 'return str_len(s);'
shape A10 4 'var s = str_from("abcd");' 'var m = K1 { 1 }; return m.len(s);'
shape A11 4 'var s = str_from("abcd");' 'var h = FS { s, 1 }; return str_len(h.s);'
shape A12 8 'var k = K3 { 5, 6, 7 }; var s: *K3 = &k;' 'return gt(s);'
shape A13 24 'var k = K3 { 5, 6, 7 }; var s: *K3 = &k;' 'return gq(s);'
shape A14 24 'var s = K3 { 5, 6, 7 };' 'return gt(s);'
shape A15 8 'var s = 5;' 'return gt(s) + gt<K3>(mk()) - 24;'

echo "B. T of a captured generic struct"
B32='var s: Bx<i32> = Bx<i32> { 5, 4 };'
shape B1 44 "$B32" 'return gx(s);'
shape B2 44 "$B32" 'return gp((s));'
shape B3 44 "$B32" 'return gx(&s);'
shape B4 44 "$B32" 'return gp(&s);'
shape B5 44 'var k: Bx<i32> = Bx<i32> { 5, 4 }; var s: *Bx<i32> = &k;' 'return gx(s);'
shape B6 44 'var s: Bx<i32> = alloc(16); s.n = 4;' 'return gx(s) + gp(s) - 44;'
shape B7 244 'var s: Bx<K3>; s.n = 4;' 'var c = || gx(s); return fncall0(c);'
# the address of a pointer is no struct's: refused in the fn's words
msg() { { cat "$T/head"; printf '%s\n' "fn inc(x): i64 { var k: Bx<i32> = Bx<i32> { 5, 4 }; var s: *Bx<i32> = &k; $1 }" 'alloc_init();' 'syscall(60, inc(0));'; } > "$T/p.cyr"
    timeout 60 "$CC" < "$T/p.cyr" 2>&1 > /dev/null | grep -a '^error' | sed 's/^error:<source>:[0-9]*:[0-9]*: //' || true; }
a=$(msg 'return gp(&s);'); b=$(msg 'var f = |x| { return gp(&s); }; return fncall1(f, 0);')
if [ -n "$a" ] && [ "$a" = "$b" ]; then ok "B8 gp(&s) of a captured pointer: $a"; else bad "B8 gp(&s) of a captured pointer: '$b', in the fn '$a'"; fi

echo "C. a name nothing captured"
shape_c() { # <id> <value> <body>: `t` is a global alone, `s` a captured name beside it
    { cat "$T/head"; printf '%s\n' 'var t = K3 { 5, 6, 7 };' "fn inc(): i64 { var s = mk(); var f = |x| { $3 }; return fncall1(f, 0); }" 'alloc_init();' 'var e = inc();' 'syscall(60, e);'; } > "$T/p.cyr"
    rc=0; timeout 60 "$CC" < "$T/p.cyr" > "$T/p" 2> "$T/err" || rc=$?
    chmod +x "$T/p"
    x=0; timeout 20 "$T/p" > /dev/null 2>&1 || x=$?
    if [ "$rc" = 0 ] && [ "$x" = "$2" ]; then ok "$1 $3 is $2"; else bad "$1 $3: rc $rc, exit $x, want $2: $(grep -a -m1 '^error' "$T/err")"; fi
}
shape_c C1 114 'return v3(t) + v3(s);'
shape_c C2 48 'return gt(t) + gq(&t) + (s == 0);'
# ... and an enum of the captured name: `Col.Blue` is the struct's field, as in the fn, not the enum's value (6.8.6)
{ cat "$T/head"; printf '%s\n' 'struct Cs { a; Blue; }' 'enum Col { Red; Green; Blue; }' "fn inc(): i64 { var Col: Cs = Cs { 3, 9 }; var f = |x| Col.Blue + x; return fncall1(f, 0) * 10 + Col.Blue; }" 'alloc_init();' 'var e = inc();' 'syscall(60, e);'; } > "$T/p.cyr"
rc=0; timeout 60 "$CC" < "$T/p.cyr" > "$T/p" 2> "$T/err" || rc=$?
chmod +x "$T/p"
x=0; timeout 20 "$T/p" > /dev/null 2>&1 || x=$?
if [ "$rc" = 0 ] && [ "$x" = 99 ]; then ok "C3 Col.Blue of a captured struct Col beside an enum Col"; else bad "C3 Col.Blue of a captured struct Col beside an enum Col: rc $rc, exit $x, want 99"; fi

echo "T. the corpus file"
TC=tests/tcyr/crossos/$G.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
NTC=$(grep -c '^assert_eq(' "$TC" || true)
[ "$NTC" -ge 13 ] || { echo "FAIL: $G: only $NTC rows in $TC (floor 13)"; exit 1; }
for d in $(drv_distinct target); do
    l=$(drv "$d" label)
    qrc=0; drv_emit "$d" "$T/cc" || qrc=$?
    [ "$qrc" = 0 ] || { bad "T ($l): $DRV_WHY"; continue; }
    rc=0; timeout 120 "$T/cc/$d.emit" < "$TC" > "$T/t" 2> "$T/err" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/t" ]; then bad "T ($l): rc $rc: $(grep -a -m1 '^error' "$T/err")"; continue; fi
    qrc=0; drv_runs "$d" || qrc=$?
    if [ "$qrc" != 0 ]; then ok "T ($l): compiled"; [ "$(drv "$d" runs)" = none ] || { echo "  SKIP: $l: $DRV_WHY"; skips=$((skips + 1)); }; continue; fi
    x=0; DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/t" > "$T/out" 2>&1 < /dev/null || x=$?
    last=$(tr -d '\r' < "$T/out" | tail -1)
    if [ "$x" = 0 ] && [ "$last" = "$NTC passed, 0 failed ($NTC total)" ]; then ok "T ($l): $last"
    else bad "T ($l): exit $x, '$last' (want $NTC passed): $(grep -a FAIL "$T/out" | head -2 | tr '\r\n' '  ')"; fi
done

if [ "$GATE_FAILS" = 0 ] && [ "$GATE_ROWS" -lt 33 ]; then bad "only $GATE_ROWS rows ran (floor 33)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G - $skips target(s) above could not run here; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G - $GATE_ROWS rows: a captured name is the enclosing variable, beside any global of the name"
