#!/bin/sh
# float_truth_test_warn.sh — 6.7.20: a TRUTH TEST of a float warns (kind 6 of _FLT_TYPE_WARN, src/frontend/parse/expr/
# pexpr.cyr; the hook is wide.cyr `_flt_truth`, the first line of `_w128_truth`, which every truth site calls).
# issues/archived/2026-11-16-f64-truth-test-is-not-diagnosed.md (rasayan; bhava's table of f32 and expression forms).
#
# THE DEFECT. A bare condition (`if (x)`, `elif`, `while`, `do .. while`, a `for` condition, an if-expression), an
# `&&` / `||` operand and `!x` test the value's 64-bit WORD for zero (ECONDCMP's ETESTAZ, the logic operators' `cmp 0`,
# `!`'s `== 0`), whatever its type: -0.0 (0x8000000000000000) is true and `!(-0.0)` is 0, where `x != 0.0` says zero.
# Every f64 / integer mix the f64 hygiene warnings cover was diagnosed; a truth test passed silently.
#
# THE RULE (warn only — the issue's own proposal; the value stays the documented raw-bits test, guide § f64): a truth
# test of a value whose TYPE is f64 / f32 warns `a truth test of a float tests its bits (-0.0 is true) - compare with
# 0.0`, once per site: a typed name, a field, a global, a `: f64` call, an expression of one (`a * b`, `-x`, `d * e`),
# a float builtin's result (`_FBR_ST`). A comparison's result is an integer (`_int_resb`), so `x != 0.0` is silent.
#
# AXES
#   1  every form (bhava's table on f32 and f64, plus `do .. while`, `elif`, the builtin / field / global / call
#      values) warns at exactly its `L:C` on x86_64, PE, Mach-O (the env legs of $CC) and on the aarch64 / cx
#      compilers built from this tree, and RUNS to the raw-bits values (exit 26) on x86_64, aarch64 (qemu), cx
#      (cxvm) and PE (wine): the warning changes no value.
#   2  ANTI-FALSE-POSITIVE: `x != 0.0`, `a * b == f32_from(0.0)`, an integer / bool / u128 test, a comparison chain,
#      a `*f64` pointer, `f64_lt` / `f64_to` results, `load64(&d)`, `!(d != 0.0)`, `d == 0.0 || n`, a `do .. while` on a
#      comparison — no warning of any kind, on every compile leg, and the values (exit 11) on every run leg.
#   3  CYRIUS_TYPE_CHECK=0 silences it, as every float warning.
#   4  the filed repro's program verbatim (after the include lines standing in for `cyrius build`'s prelude): both
#      truth tests warn, and it still exits 1 (the bits are what is tested).
# MUTATION LEDGER (6.7.20, measured; a scratch copy of src/ with the one edit, this gate run as CYCC=<mutant> with the
# aarch64 / cx legs built from the same mutant tree):
#   `_flt_truth` answering 0 (no warning)           -> RED axis 1 on every compile leg (0 of 28 lines) and axis 4
#   `_flt_truth` reading GESTYPE, not `_FBR_ST`     -> RED axis 1 on every compile leg (28:33, `f32_from(c)` of an
#                                                     untyped c, missing: a builtin's result is marked, not typed)
# CHANGELOG [6.7.20]
set -u
NAME=float_truth_test_warn
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: $NAME: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $NAME: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# The PE runs use a PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit.
WP="$D/wine"
WHM="$D/whome"
_d_down() {
  [ -d "$WP" ] || return 0
  _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
  WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
  WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
  rm -rf "$_ws" || true
}
trap '_d_down; rm -rf "$D"' EXIT
fail=0
rows=0
bad() { echo "  FAIL: $NAME $1"; fail=$((fail + 1)); }
MSG="a truth test of a float tests its bits (-0.0 is true) - compare with 0.0"

LEGS="x86_64 pe macho"
if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then chmod +x "$D/cc_a64"; LEGS="$LEGS aarch64"
else bad "src/main_aarch64.cyr did not build"; fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then
  chmod +x "$D/cc_cx" "$D/cxvm"; LEGS="$LEGS cx"
else bad "src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
HAVE_QEMU=1; command -v qemu-aarch64 > /dev/null 2>&1 || { HAVE_QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 is not installed; the compiles still run)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
HAVE_WINE=1; command -v wine > /dev/null 2>&1 || { HAVE_WINE=0; echo "  SKIP: the PE runs (wine is not installed; the compiles still run)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }

_cc() {   # <leg> <name>: $D/<name>.<leg> (+ .err); rc in $rc
  rc=0
  case $1 in
    x86_64)  timeout 60 "$CC" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
    pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
    macho)   CYRIUS_MACHO=1 timeout 60 "$CC" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
    aarch64) timeout 60 "$D/cc_a64" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
    cx)      timeout 60 "$D/cc_cx" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
  esac
}
_run() {   # <leg> <name>: the exit in $got ('-' for a leg that does not run here)
  got=0
  case $1 in
    x86_64)  timeout 30 "$D/$2.$1" > /dev/null 2>&1 || got=$? ;;
    aarch64) if [ "$HAVE_QEMU" = 0 ]; then got=-; return 0; fi
             timeout 60 qemu-aarch64 "$D/$2.$1" > /dev/null 2>&1 || got=$? ;;
    cx)      timeout 60 "$D/cxvm" < "$D/$2.$1" > /dev/null 2>&1 || got=$? ;;
    pe)      if [ "$HAVE_WINE" = 0 ]; then got=-; return 0; fi
             mkdir -p "$WHM"; cp "$D/$2.$1" "$D/$2.exe"
             (cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
               WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$2.exe" > /dev/null 2>&1) || got=$? ;;
    *)       got=- ;;
  esac
}
# legs <row> <name> <want `L:C` list (the truth warning; no other error / warning line)> <want exit or ->
legs() {
  rows=$((rows + 1))
  : > "$D/$2.want"
  for lc in $3; do echo "warning:<source>:$lc: $MSG" >> "$D/$2.want"; done
  for leg in $LEGS; do
    _cc "$leg" "$2"
    grep -E '^(error|warning)' "$D/$2.$leg.err" > "$D/$2.$leg.got" || true
    if [ "$rc" -ne 0 ] || [ ! -s "$D/$2.$leg" ]; then bad "$1 ($leg): rc $rc: $(grep '^error' "$D/$2.$leg.err" | head -1)"; continue; fi
    if ! cmp -s "$D/$2.$leg.got" "$D/$2.want"; then
      bad "$1 ($leg): got $(wc -l < "$D/$2.$leg.got") line(s), want $(wc -l < "$D/$2.want"): $(diff "$D/$2.want" "$D/$2.$leg.got" | grep '^[<>]' | head -4 | tr '\n' '|')"
      continue
    fi
    if [ "$4" != - ]; then
      chmod +x "$D/$2.$leg"; _run "$leg" "$2"
      if [ "$got" != - ] && [ "$got" != "$4" ]; then bad "$1 ($leg): exit $got, want $4"; fi
    fi
  done
}

# ── axis 1: every form warns at its site, and the values are the raw-bits ones ──────────────────────────────────────
# Each fn returns its bits-path answer for -0.0 (or a = -1, b = 0, whose product is -0.0); main sums them: 26 (the
# IEEE answers would sum to 4).
cat > "$D/a1.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct V { x: f64; n; }
var GD: f64 = 0.0;
fn t1(x: f32): i64 { if (x) { return 1; } return 0; }
fn t2(x: f32): i64 { return !x; }
fn t3(x: f32): i64 { if (!x) { return 1; } return 0; }
fn t4(x: f32): i64 { var n = 0; while (x) { n = n + 1; x = f32_from(0.0); } return n; }
fn t5(a: f32, b: f32): i64 { if (a * b) { return 1; } return 0; }
fn t6(a: f32, b: f32): i64 { var n = 0; while (a - b) { n = n + 1; a = b; } return n; }
fn t7(a: f32, b: f32): i64 { var n = 0; for (var i = 0; a * b; i = i + 1) { n = n + 1; a = f32_from(0.0); } return n; }
fn t8(a: f32, b: f32, n): i64 { if (a * b && n > 0) { return 1; } return 0; }
fn t9(a: f32, b: f32, n): i64 { if (n > 0 && a * b) { return 1; } return 0; }
fn t10(x: f32, n): i64 { if (n > 0 && -x) { return 1; } return 0; }
fn t11(x: f32, n): i64 { return x || n; }
fn t12(d: f64, e: f64, n): i64 { return d * e || n; }
fn t13(d: f64): i64 { if (d) { return 1; } return 0; }
fn t14(d: f64): i64 { var v = if (d) { 1 } else { 0 }; return v; }
fn t15(d: f64): i64 { var k = 0; do { k = k + 1; } while (d && k < 2); return k; }
fn t16(d: f64): i64 { var n = 0; if (d == 1.0) { n = 3; } elif (d) { n = 1; } return n; }
fn t17(d: f64): i64 { return !d; }
fn t18(x: f32): i64 { var v = if (x) { 1 } else { 0 }; return v; }
fn t19(d: f64): i64 { var n = 0; while (d) { n = n + 1; d = 0.0; } return n; }
fn t20(d: f64): i64 { var n = 0; for (var i = 0; d; i = i + 1) { n = n + 1; d = 0.0; } return n; }
fn t21(d: f64, n): i64 { if (d && n > 0) { return 1; } return 0; }
fn t22(d: f64, n): i64 { if (n > 0 && d) { return 1; } return 0; }
fn t23(d: f64, n): i64 { return n || d; }
fn t24(d: f64): i64 { if (f64_sqrt(d)) { return 1; } return 0; }
fn t25(c): i64 { if (f32_from(c)) { return 1; } return 0; }
fn t26(v: *V): i64 { if (v.x) { return 1; } return 0; }
fn t27(): i64 { if (GD) { return 1; } return 0; }
fn same(d: f64): f64 { return d; }
fn t28(d: f64): i64 { if (same(d)) { return 1; } return 0; }
fn main(): i64 {
    var z: f32 = f32_from(0.0);
    var nz: f32 = -z;
    var m1: f32 = f32_from(0.0 - 1.0);
    var zd: f64 = 0.0;
    var nd: f64 = -zd;
    var md: f64 = 0.0 - 1.0;
    GD = nd;
    var v = V { nd, 0 };
    var s = t1(nz) + t2(nz) + t3(nz) + t4(nz) + t5(m1, z) + t6(nz, z) + t7(m1, z) + t8(m1, z, 1) + t9(m1, z, 1);
    s = s + t10(z, 1) + t11(nz, 0) + t12(md, zd, 0) + t13(nd) + t14(nd) + t15(nd) + t16(nd) + t17(nd) + t18(nz);
    s = s + t19(nd) + t20(nd) + t21(nd, 1) + t22(nd, 1) + t23(nd, 0) + t24(nd) + t25(nd) + t26(&v) + t27() + t28(nd);
    return s;
}
syscall(60, main());
EOF
legs "axis 1 (every float truth form warns; raw-bits values)" a1 "4:27 5:31 6:28 7:41 8:39 9:53 10:62 11:43 12:51 13:41 14:35 15:47 16:28 17:36 18:61 19:66 20:32 21:36 22:42 23:51 24:32 25:40 26:39 27:38 28:33 29:29 30:23 32:34" 26

# ── axis 2: the silent controls ─────────────────────────────────────────────────────────────────────────────────────
cat > "$D/a2.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct V { x: f64; n; }
fn c1(x: f32): i64 { if (x != f32_from(0.0)) { return 1; } return 0; }
fn c2(d: f64): i64 { if (d != 0.0) { return 1; } return 0; }
fn c3(n): i64 { if (n) { return 1; } return !n; }
fn c4(b: bool): i64 { if (b) { return 1; } return !b; }
fn c5(n): i64 { var u: u128 = n; if (u) { return 1; } if (u && n) { return 2; } return !u; }
fn c6(a: f32, b: f32, n): i64 { if (n > 0 && a * b == f32_from(0.0)) { return 1; } return 0; }
fn c7(d: f64, e: f64): i64 { if (d < e && e < 2.0 || d == 0.0) { return 1; } return 0; }
fn c8(p: *f64): i64 { if (p) { return 1; } return !p; }
fn c9(d: f64, e: f64): i64 { if (f64_lt(d, e)) { return 1; } return 0; }
fn c10(d: f64): i64 { if (f64_to(d)) { return 1; } return 0; }
fn c11(v: *V): i64 { if (v.n) { return 1; } while (v.n) { v.n = 0; } return 0; }
fn c12(d: f64): i64 { if (load64(&d)) { return 1; } return 0; }
fn c13(d: f64): i64 { return !(d != 0.0); }
fn c14(d: f64, n): i64 { return d == 0.0 || n; }
fn c15(d: f64, e: f64): i64 { var k = 0; do { k = k + 1; } while (d < e && k < 2); return k; }
var _c = c1(f32_from(0.0)) + c2(0.0) + c3(1) + c4(true) + c5(1) + c6(f32_from(1.0), f32_from(1.0), 1) + c7(1.0, 1.5);
_c = _c + c8(0) + c9(1.0, 2.0) + c10(1.0) + c12(0.0) + c13(0.0) + c14(0.0, 0) + c15(1.0, 2.0);
syscall(60, _c);
EOF
legs "axis 2 (comparisons, integer / bool / u128 / pointer tests, f64_lt / f64_to / load64 results silent)" a2 "" 11

# ── axis 3: CYRIUS_TYPE_CHECK=0 ─────────────────────────────────────────────────────────────────────────────────────
rows=$((rows + 1))
rc=0; CYRIUS_TYPE_CHECK=0 "$CC" < "$D/a1.cyr" > "$D/a3.bin" 2> "$D/a3.err" || rc=$?
n=$(grep -c "truth test of a float" "$D/a3.err" || true)
[ "$rc" = 0 ] && [ "$n" = 0 ] || bad "axis 3 (CYRIUS_TYPE_CHECK=0): rc $rc, $n warning(s), want 0"

# ── axis 4: the filed repro's program, verbatim below the prelude lines ────────────────────────────────────────────
{ printf '%s\n' 'include "lib/syscalls.cyr"' 'include "lib/string.cyr"' 'include "lib/alloc.cyr"' 'include "lib/str.cyr"' \
    'include "lib/fmt.cyr"' 'include "lib/io.cyr"'; cat <<'EOF'
# The truth of a typed f64 parameter, and its negation.
fn truth(x: f64): i64 {
    if (x) { return 1; }
    return 0;
}

fn negation(x: f64): i64 {
    if (!x) { return 1; }
    return 0;
}

fn main(): i64 {
    var z: f64 = 0.0;
    var nz: f64 = -z;
    var eq = 0;
    if (nz == 0.0) { eq = 1; }
    # IEEE: -0.0 == 0.0, so a numeric truth test would give truth 0 and negation 1 for -0.0.
    var t = truth(nz);
    var n = negation(nz);
    print("-0.0 == 0.0: ", 13);
    fmt_int(eq);
    print(", if (-0.0): ", 13);
    fmt_int(t);
    print(", if (!-0.0): ", 14);
    fmt_int(n);
    println("");
    if (t == 1 && n == 0) { return 1; }
    return 0;
}

var r = main();
sys_exit_group(r);
EOF
} > "$D/a4.cyr"
rows=$((rows + 1))
rc=0; "$CC" < "$D/a4.cyr" > "$D/a4.bin" 2> "$D/a4.err" || rc=$?
grep -E '^(error|warning)' "$D/a4.err" > "$D/a4.got" || true
printf 'warning:<source>:9:10: %s\nwarning:<source>:14:11: %s\n' "$MSG" "$MSG" > "$D/a4.want"
if [ "$rc" -ne 0 ]; then bad "axis 4 (the filed program): rc $rc: $(grep '^error' "$D/a4.err" | head -1)"
elif ! cmp -s "$D/a4.got" "$D/a4.want"; then bad "axis 4 (the filed program): $(tr '\n' '|' < "$D/a4.got") want $(tr '\n' '|' < "$D/a4.want")"
else chmod +x "$D/a4.bin"; x=0; "$D/a4.bin" > /dev/null 2>&1 || x=$?; [ "$x" = 1 ] || bad "axis 4 (the filed program): exit $x, want 1 (the bits)"; fi

[ "$rows" -ge 4 ] || bad "only $rows rows ran (floor 4)"
if [ "$fail" -ne 0 ]; then echo "FAIL $NAME: $fail failure(s)"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS $NAME: $rows rows — a float truth test (if / elif / while / do-while / for / if-expression / && / || / !, on f64 and f32 values, expressions, builtin results, fields, globals, calls) warns at its site on $LEGS and keeps its raw-bits value; comparisons, integer / bool / u128 / pointer tests are silent; CYRIUS_TYPE_CHECK=0 silences it"
exit 0
