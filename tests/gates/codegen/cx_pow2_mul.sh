#!/bin/sh
# cx_pow2_mul.sh — `x * 2^k` on the cx target actually shifts.
#
# v6.6.4. `ESHLIMM` (src/backend/cx/emit.cyr) was a return-0 STUB, so the
# power-of-two multiply strength reduction in parse/expr/intrin.cyr `_TRY_MUL_BY_POW2`
# (`x * 2` -> `shl rax, 1`) emitted NOTHING on cx: `x * 2` and `x * 4` returned x
# unchanged under cxvm while `x * 3` and `x * k` (a variable) were correct — the
# v6.5.13 / v6.4.32 return-0-stub class. Surfaced by the 6.6.4 review's probe
# for cx_addr_past_64k. Same shell-gate-not-tcyr reason as cx_multi_return.sh.
#
# 6.8.7 — and `/` and `%` are one bytecode each (EDIVR, EMODR), as `*` is: each was two and three. Axis 4 has the values,
# and holds the length: a program that divides is as long as one that multiplies.
#
# Mutation-proven against the 6.6.3 compiler: axes 1-2 exit 11 (want 22 / 44).
# mutant: remainder_is_the_quotient src/backend/cx/emit.cyr EMODR "CX_EMIT(S, 20, 0, 0, 1);" => "CX_EMIT(S, 19, 0, 0, 1);" -> "a % b, both signs"
# mutant: dividend_copied src/backend/cx/emit.cyr EDIVR "CX_EMIT(S, 19, 0, 0, 1);" => "CX_EMIT(S, 2, 13, 0, 0); CX_EMIT(S, 19, 0, 0, 1);" -> "a / b is as long as a * b"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: cx_pow2_mul: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$D"' EXIT

CC=${CYCC:-"$ROOT/build/cycc"}
"$CC" < src/main_cx.cyr > "$D/cc" 2>/dev/null && [ -s "$D/cc" ] || { echo "FAIL: cx_pow2_mul: $CC built no cx compiler from src/main_cx.cyr"; exit 1; }
"$CC" < programs/cxvm.cyr > "$D/vm" 2>/dev/null && [ -s "$D/vm" ] || { echo "FAIL: cx_pow2_mul: $CC built no cxvm from programs/cxvm.cyr"; exit 1; }
chmod +x "$D/cc" "$D/vm"

pass=0; fail=0
run_case() {  # $1 label  $2 source  $3 expected exit code
    printf '%s' "$2" > "$D/c.cyr"
    cat "$D/c.cyr" | "$D/cc" > "$D/c.cyx" 2>/dev/null || true
    [ -s "$D/c.cyx" ] || { echo "  FAIL: $1 (empty .cyx)"; fail=$((fail+1)); return; }
    RC=0
    timeout 30 "$D/vm" < "$D/c.cyx" >/dev/null 2>&1 || RC=$?
    if [ "$RC" = "$3" ]; then
        printf '  ok: %-34s exit=%s\n' "$1" "$RC"; pass=$((pass+1))
    else
        printf '  FAIL: %-32s exit=%s (want %s)\n' "$1" "$RC" "$3"; fail=$((fail+1))
    fi
}

echo "axis 1 — local * 2 (the strength-reduced shl):"
run_case "a * 2" 'fn main(): i64 { var a = 11; var t = a * 2; return t; }
var r = main();
syscall(60, r);
' 22

echo "axis 2 — global * 4:"
run_case "g * 4" 'var g = 11;
fn main(): i64 { return g * 4; }
var r = main();
syscall(60, r);
' 44

echo "axis 3 — controls that never took the shl path (must stay right):"
run_case "g * 3 (imul)" 'var g = 11;
fn main(): i64 { return g * 3; }
var r = main();
syscall(60, r);
' 33
run_case "g * k (variable)" 'var g = 11; var k = 2;
fn main(): i64 { return g * k; }
var r = main();
syscall(60, r);
' 22

echo "axis 4 — a division and a remainder (6.8.7):"
run_case "a / b, both signs" 'fn d(a, b): i64 { return a / b; }
fn main(): i64 { return d(700, 7) + d(0 - 700, 7) + d(0 - 21, 0 - 4) * 10 + d(3, 9); }
var r = main();
syscall(60, r);
' 50
run_case "a % b, both signs" 'fn m(a, b): i64 { return a % b; }
fn main(): i64 { return m(12345, 100) + m(0 - 7, 4) + m(7, 0 - 4) * 10 + m(1, 9); }
var r = main();
syscall(60, r);
' 73
run_case "a /= b, a %= b" 'fn main(): i64 { var a = 1234; var b = 100; a /= b; var c = 1234; c %= b; return a * 10 + c; }
var r = main();
syscall(60, r);
' 154
run_case "by zero it stops" 'var z = 0;
fn main(): i64 { var a = 7 % z; return 3; }
var r = main();
syscall(60, r);
' 136
long() {   # <statements> -> the words of the program that has them, but for the zeroes that fill its file up
    printf 'fn f(a, b): i64 { %s }\nvar r = f(7, 3);\nsyscall(60, r);\n' "$1" > "$D/l.cyr"
    "$D/cc" < "$D/l.cyr" > "$D/l.cyx" 2>/dev/null || :
    od -An -v -tx4 "$D/l.cyx" | tr -s ' ' '\n' | grep -c '[1-9a-f]' || :
}
same_long() {   # <label> <a> <b>
    A=$(long "$2"); B=$(long "$3")
    if [ "$A" -gt 0 ] && [ "$A" = "$B" ]; then printf '  ok: %s\n' "$1"; pass=$((pass+1))
    else printf '  FAIL: %s: %s words, not %s\n' "$1" "$A" "$B"; fail=$((fail+1)); fi
}
same_long "a / b is as long as a * b" 'return a / b;' 'return a * b;'
same_long "a % b is as long as a * b" 'return a % b;' 'return a * b;'
same_long "a %= b is as long as a *= b" 'a %= b; return a;' 'a *= b; return a;'

echo "cx_pow2_mul: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
