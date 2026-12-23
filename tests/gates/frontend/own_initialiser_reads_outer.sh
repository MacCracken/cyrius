#!/bin/sh
# Gate: a use of the declared name inside its own initialiser reads the OUTER binding, and with none it is undefined —
# 6.8.1 (D3, the user's decision, 2026-12-22;
# issues/2026-12-21-a-typed-struct-declaration-initialised-by-a-free-call-reads-its-own-name.md).
#
# `var l: P3 = mk2(l);` in an inner block passed the NEW l, whose slot nothing had written, silently (the filed repro
# exited 10, not 11). A receive that lets the call write straight into the local — a struct result over 8 bytes
# (`_var_srcv`), a vector result (`_vrcv_decl`), and through the first an inline enum's and a `dyn`'s — reserved AND
# named the local's slot (`_sci_slots`) before it parsed the call. The slot is reserved anonymous now (`_sci_anon`,
# src/frontend/parse/decl/struct_copy.cyr) and named once the initialiser is read; the destination path is unchanged.
#
#   R0  the filed repro verbatim: mk2(l) exits 11 (10 before); R0b idv(l) 1 (0); R0c `var l = 5;` outside, mk1(l), 5
#       (refused as the struct it declares); R0d-R0f `l.dup()` 11, `l + l` 12, the literal 11 (regression rows).
#   T   tests/tcyr/crossos/own_initialiser_reads_outer.tcyr: the values of every shape; T1 / T3 / TD the same under
#       CYRIUS_IR=1, CYRIUS_IR=3 and CYRIUS_DCE=1 on x86_64. RED before (seven errors).
#   A   a coroutine's frame (x86_64 and PE; aarch64 and cx refuse a mid-body await): the call's arguments suspend after
#       the outer l is read, 13 (12 before).
#   X   no outer binding: `undefined variable 'l'` at the use, one error, no binary: X1-X11 the struct and enum forms in
#       a fn and X12 a loop's (each compiled before, or was refused as a mistyped argument); X13-X15 the copy, the
#       untyped word and the literal (regression rows).
#   K   K1 the name IS bound after its initialiser (a use in the next statement), and declaring it twice in one block is
#       still one duplicate error (K2), whatever the initialiser reads.
#
# Every row runs on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix); a missing tool is a SKIP
# that names it.
#
# mutant: M-OI1 src/frontend/parse/decl/var.cyr _var_srcv "_sci_anon(S, noff" => "_sci_slots(S, noff" -> "R0 "
# mutant: M-OI2 src/frontend/parse/decl/var.cyr _var_srcv "_sci_anon(S, noff" => "_sci_slots(S, noff" -> "X1 "
# mutant: M-OI3 src/frontend/parse/decl/vector.cyr _vrcv_decl "_sci_anon(S, noff" => "_sci_slots(S, noff" -> "T "
# mutant: M-OI4 src/frontend/parse/decl/struct_copy.cyr _sci_anon "    if (existing >= 0) { if (GLDEP(S, existing) == GSDEP(S)) { ERRDUPVAR(S); } }\n" => "" -> "K2 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=own_initialiser_reads_outer
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
WP="$T/wine"
WHM="$T/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true
cd "$ROOT" || exit 1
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
# refused <name> <line prefix> <what>: ONE `^error` line, opening with <prefix> (its position and its words); no
# warning, no binary
refused() {
    rows=$((rows + 1))
    for leg in $(legs); do
        compile "$leg" "$1"
        n=$(grep -c '^error' "$T/$1.$leg.err" || true)
        w=$(grep -c '^warning' "$T/$1.$leg.err" || true)
        e=$(grep '^error' "$T/$1.$leg.err" | head -1 || true)
        if [ "$crc" -eq 0 ]; then bad "$1 $3 ($leg): BUILT (rc 0)"; continue; fi
        case $e in "$2"*) ;; *) bad "$1 $3 ($leg): refused, but not as expected: $e"; continue ;; esac
        if [ "$n" -ne 1 ]; then bad "$1 $3 ($leg): $n error lines (want 1)"
        elif [ "$w" -ne 0 ]; then bad "$1 $3 ($leg): a warning beside the refusal: $(grep '^warning' "$T/$1.$leg.err" | head -1 || true)"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): refused, but a binary was written"
        else ok "$1 $3 ($leg): refused"; fi
    done
}
# runs <name> <want> <what>: compiles with no error or warning and exits <want> on every leg of $LEGS (all, unset)
runs() {
    rows=$((rows + 1))
    for leg in ${LEGS:-$(legs)}; do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        if grep -q '^warning' "$T/$1.$leg.err"; then bad "$1 $3 ($leg): a warning: $(grep '^warning' "$T/$1.$leg.err" | head -1)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" = "$2" ]; then ok "$1 $3 ($leg): exit $got"; else bad "$1 $3 ($leg): exit $got, want $2"; fi
    done
}
# tcyr <name> <file>: the crossos values file builds and passes every assertion on every leg of $LEGS (all, unset)
tcyr() {
    rows=$((rows + 1))
    [ -f "$2" ] || { bad "$1 $2 is missing"; return; }
    N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$2")
    cp "$2" "$T/$1.cyr"
    for leg in ${LEGS:-$(legs)}; do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $2 ($leg): did not build: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" -eq 0 ] && [ "$last" = "$N passed, 0 failed ($N total)" ]; then ok "$1 ($leg): $last"
        else bad "$1 ($leg): exit $got, '$last' (want $N passed): $(grep FAIL "$T/$1.$leg.out" | head -2 | tr '\n' ' ')"; fi
    done
}

echo "=== R: the filed repro, and the table's other initialisers ==="
cat > "$T/R0.cyr" <<'EOR'
struct P3 { x; y; z; }
fn mk2(a: P3): P3 { var r: P3 = P3 { a.x + 10, 0, 0 }; return r; }
fn idv<U>(u: U): U { return u; }
fn P3_add(a: P3, b: P3): P3 { var r: P3 = P3 { a.x + b.x + 10, 0, 0 }; return r; }
impl P3 { fn dup(self): P3 { var r: P3 = P3 { self.x + 10, 0, 0 }; return r; } }
fn f(c: i64): i64 { var l: P3 = P3 { 1, 2, 3 }; if (c) { var l: P3 = mk2(l); return l.x; } return 0; }
fn main(): i64 { return f(1); }
syscall(60, main());
EOR
inner() { sed "s/var l: P3 = mk2(l); return/var l: P3 = $2; return/" "$T/R0.cyr" > "$T/$1.cyr"; }
runs R0 11 "the filed repro verbatim, var l: P3 = mk2(l);"
inner R0b 'idv(l)';                  runs R0b 1 "var l: P3 = idv(l);"
sed -e 's/^fn mk2.*/fn mk1(a: i64): P3 { var r: P3 = P3 { a, 0, 0 }; return r; }/' \
    -e 's/var l: P3 = P3 { 1, 2, 3 }; if/var l = 5; if/' -e 's/= mk2(l);/= mk1(l);/' "$T/R0.cyr" > "$T/R0c.cyr"
runs R0c 5 "var l = 5; outside, var l: P3 = mk1(l);"
inner R0d 'l.dup()';                 runs R0d 11 "l.dup() (a regression row)"
inner R0e 'l + l';                   runs R0e 12 "l + l (a regression row)"
inner R0f 'P3 { l.x + 10, 0, 0 }';   runs R0f 11 "the literal (a regression row)"

echo "=== T: the values ==="
TC=tests/tcyr/crossos/own_initialiser_reads_outer.tcyr
tcyr T "$TC"
export CYRIUS_IR=1; LEGS=x86_64 tcyr T1 "$TC"
CYRIUS_IR=3;        LEGS=x86_64 tcyr T3 "$TC"
unset CYRIUS_IR
export CYRIUS_DCE=1; LEGS=x86_64 tcyr TD "$TC"
unset CYRIUS_DCE

echo "=== A: a coroutine ==="
cat > "$T/A.cyr" <<'EOR'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"
struct P3 { x; y; z; }
fn np(a): i64 { return a; }
fn mk2(a: P3, k: i64): P3 { var r: P3 = P3 { a.x + 10 + k, a.y, a.z }; return r; }
async fn tick(n): i64 { var q = await np(1); return n + q; }
async fn co(C): i64 {
    var l: P3 = P3 { 1, 2, 3 };
    if (C) { var l: P3 = mk2(l, await tick(1)); var z = await np(0); return l.x + z; }
    return 0;
}
fn main(): i64 {
    alloc_init();
    var f = co(1);
    var r = 0;
    var i = 0;
    while (i < 9) { r = future_force(f); i = i + 1; }
    return r;
}
syscall(60, main());
EOR
export CYRIUS_ASYNC=1
LEGS="x86_64 pe" runs A 13 "var l: P3 = mk2(l, await tick(1)); in an async fn"
unset CYRIUS_ASYNC

echo "=== X: no outer binding ==="
cat > "$T/xpre" <<'EOR'
include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { x; y; }
fn mk2(a: P3): P3 { return a; }
fn mk1(a: i64): P3 { var r: P3 = P3 { a, a, a }; return r; }
fn m2(a: P2): P2 { return a; }
fn m21(a: i64): P2 { var r: P2 = P2 { a, a }; return r; }
fn idv<U>(u: U): U { return u; }
#inline
fn imk2(a: P3): P3 { return a; }
fn ad(a: i64): i64 { return a; }
enum E: union { A(); B(P3); C(i64); }
fn eid(e: E): E { return e; }
EOR
XL=$(($(wc -l < "$T/xpre") + 2))
# x <id> <the declaration, the name l used in it once before its last `;`>: undefined at the use's own column
x() {
    { cat "$T/xpre"; printf 'fn main(): i64 {\n    %s\n    return 0;\n}\nsyscall(60, main());\n' "$2"; } > "$T/$1.cyr"
    c=$(printf '%s' "$2" | sed 's/^.*var l[^=]*=//')
    h=${c%%l[);.,]*}
    # a callee ending in l has none here: every name before the use is mk*, m2*, idv, imk2, ad, eid, C, P3
    refused "$1" "error:<source>:$XL:$((5 + ${#2} - ${#c} + ${#h})): undefined variable 'l'" "$2"
}
x X1 'var l: P3 = mk2(l);'
x X2 'var l = mk2(l);'
x X3 'var l: P3 = mk1(l);'
x X4 'var l: P3 = mk1(l.x);'
x X5 'var l: P3 = idv(l);'
x X6 'var l: P3 = imk2(l);'
x X7 'var l: P3 = mk2(mk2(l));'
x X8 'var l: P2 = m2(l);'
x X9 'var l: P2 = m21(l);'
x X10 'var l: E = eid(l);'
x X11 'var l: E = C(l);'
x X12 'while (1) { var l: P3 = mk2(l); }'
x X13 'var l: P3 = l;'
x X14 'var l = ad(l);'
x X15 'var l: P3 = P3 { l.x, 0, 0 };'

echo "=== K: the binding itself ==="
{ cat "$T/xpre"; printf '%s\n' 'fn main(): i64 { var l: P3 = mk1(4); var k: P3 = mk1(l.x + 1); var m: P2 = m21(l.x); return l.x * 10 + k.x + m.y; }' 'syscall(60, main());'; } > "$T/K1.cyr"
runs K1 49 "a use after the declaration reads it"
{ cat "$T/xpre"; printf '%s\n' 'fn main(): i64 {' '    var l: P3 = mk1(4);' '    var l: P3 = mk2(l);' '    return l.x;' '}' 'syscall(60, main());'; } > "$T/K2.cyr"
refused K2 "error:<source>:$((XL + 1)):" "a second l in one block is a duplicate"

if [ "$rows" -lt 28 ]; then bad "only $rows rows ran (floor 28)"; fi
if [ "$fails" -ne 0 ]; then echo "FAIL: $G ($fails failed, $rows rows)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G ($rows rows on every leg)"
