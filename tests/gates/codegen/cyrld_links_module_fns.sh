#!/bin/sh
# tests/gates/codegen/cyrld_links_module_fns.sh — 6.8.5
#
# WHAT cyrld LINKS OUT OF SEVERAL `object;` MODULES COMPUTES WHAT THE SAME SOURCE COMPUTES IN ONE UNIT.
#
# THE DEFECT. address: cyrld keeps the fns that something reaches and packs them. It looked for calls and jumps alone, so
# a fn that is only reached through its address (`&f`, a closure in a closure, what an `async fn` runs) was dropped. The
# address then named other code or none: exit 139, and the linker had said nothing.
#
# THE FIX. `dce_scan_fn` (programs/cyrld.cyr) follows `lea r, [rip + d]` too.
#
# ROWS. Each program is compiled as modules, linked in the orders given, and run; its exit code is the one the sources
# give as one unit, which is compiled and run beside it.
#
# mutant: address_not_followed programs/cyrld.cyr dce_scan_fn "if (op == 0x8D && p + 6 <= end) {" => "if (op == 0x8D && p + 6 <= 0) {" -> "address: the filed program"
# mutant: address_one_byte_off programs/cyrld.cyr dce_scan_fn "& 0xC7) == 5)" => "& 0xC7) == 4)" -> "address: a table"
# CHANGELOG [6.8.5]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=cyrld_links_module_fns
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_IR CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_PIE CYRIUS_POISON \
    CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
export CYRIUS_ASYNC=1
ulimit -c 0 2> /dev/null || true
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
"$CC" < programs/cyrld.cyr > "$T/cyrld" 2> "$T/err" && [ -s "$T/cyrld" ] && chmod +x "$T/cyrld" \
    || { echo "FAIL: $G: programs/cyrld.cyr did not build: $(grep -m1 '^error' "$T/err")"; exit 1; }

# run <program>: its exit code in RC, what it wrote to stderr in $T/said
run() {
    chmod +x "$1"; RC=0
    timeout 60 "$1" > /dev/null 2> "$T/said" || RC=$?
}
# row <label> <exit code wanted> <module>...: each $T/<module>.cyr compiled, and all linked in this order
row() {
    l=$1; want=$2; shift 2
    objs=""
    for m in "$@"; do
        rc=0; "$CC" < "$T/$m.cyr" > "$T/$m.o" 2> "$T/err" || rc=$?
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$m.o" ]; then bad "$l: module $m did not build: $(grep -m1 '^error' "$T/err")"; return; fi
        objs="$objs $T/$m.o"
    done
    rc=0; "$T/cyrld" -o "$T/exe" $objs > "$T/plan" 2> "$T/err" || rc=$?
    if [ "$rc" -ne 0 ]; then bad "$l: cyrld exits $rc: $(head -1 "$T/err")"; return; fi
    run "$T/exe"
    if [ "$RC" -eq "$want" ]; then ok "$l: $want"; else bad "$l: exits $RC, want $want"; fi
}
# unit <label> <exit code wanted> <module>...: the same sources as one unit, in an order one unit takes
unit() {
    l=$1; want=$2; shift 2
    for m in "$@"; do grep -v '^object;$' "$T/$m.cyr"; done > "$T/unit.cyr"
    rc=0; "$CC" < "$T/unit.cyr" > "$T/unit" 2> "$T/err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$T/unit" ]; then bad "$l: one unit did not build: $(grep -m1 '^error' "$T/err")"; return; fi
    run "$T/unit"
    if [ "$RC" -eq "$want" ]; then ok "$l: $want as one unit"; else bad "$l: one unit exits $RC, want $want"; fi
}

# --- address: the filed program, then the other places that hold one
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/fnptr.cyr"
fn seven(p): i64 { return p + 7; }
fn addr(): i64 { return fncall1(&seven, 3); }
syscall(60, addr());
EOS
row "address: the filed program" 10 a
unit "address: the filed program" 10 a
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/fnptr.cyr"
fn t1(x): i64 { return x + 1; }
fn t2(x): i64 { return x * 2; }
fn t3(x): i64 { return x * 3; }
var tab: i64[2];
var gp = &t1;
struct H { f; g; }
var h = H { &t3, &t1 };
fn go(): i64 {
    store64(&tab, &t2);
    store64(&tab + 8, gp);
    return fncall1(load64(&tab), 5) * 100 + fncall1(load64(&tab + 8), 2) * 10 + fncall1(h.f, 3) - 950;
}
syscall(60, go());
EOS
row "address: a table, a global, a struct's field" 89 a
unit "address: a table, a global, a struct's field" 89 a
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/fnptr.cyr"
fn go(): i64 {
    var plain = |x| x + 3;
    var out = |x| { var inn = |y| y * 2; return fncall1(inn, x) + 1; };
    return fncall1(plain, 4) * 10 + fncall1(out, 5);
}
syscall(60, go());
EOS
row "address: a closure in a closure" 81 a
unit "address: a closure in a closure" 81 a
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"
async fn a_one(k) { return k + 1; }
async fn a_two(k) { var z = await a_one(k); return z * 2; }
fn a_drive(C): i64 { var v = future_force(C); while (future_pending(C) == 1) { v = future_force(C); } return v; }
fn a_go(k): i64 { return a_drive(a_two(k)) + future_force(a_one(k)); }
EOS
cat > "$T/b.cyr" <<'EOS'
object;
alloc_init();
syscall(60, a_go(2));
EOS
row "address: what an async fn runs" 9 a b
row "address: what an async fn runs, linked the other way" 9 b a
unit "address: what an async fn runs" 9 a b

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL $G: $GATE_FAILS of $((GATE_FAILS + GATE_ROWS)) rows"; exit 1; fi
echo "PASS $G: $GATE_ROWS rows, what cyrld links computes what the sources compute as one unit"
exit 0
