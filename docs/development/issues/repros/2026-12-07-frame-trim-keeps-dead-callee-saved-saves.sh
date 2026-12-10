#!/bin/sh
# repros/2026-12-07-frame-trim-keeps-dead-callee-saved-saves.sh
#
# Two small fns, default x86_64 build (frame-trim on):
#   one_local  — uses no callee-saved register
#   loop_sum   — the picker gives its two hot locals rbx and r12
#
# Measured on cyrius 6.7.18, x86_64 Linux:
#   one_local  saves: rbx r12 r13 r14 r15   restores: (none)
#   loop_sum   saves: rbx r12 r13 r14 r15   restores: r12 rbx
#   CYRIUS_FRAMETRIM=0: both fns save and restore all five.
#
# Expected: a register whose restore is trimmed is not saved either:
#   one_local  saves: (none), loop_sum saves: rbx r12.
#
# Usage: sh 2026-12-07-frame-trim-keeps-dead-callee-saved-saves.sh

set -eu
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

cat > "$W/ft.cyr" <<'EOF'
fn one_local(x): i64 {
    var a = x + 1;
    return a * 3;
}
fn loop_sum(n): i64 {
    var s = 0;
    var i = 0;
    while (i < n) { s = s + i; i = i + 1; }
    return s;
}
fn main(): i64 { return one_local(4) - 15 + loop_sum(10) - 45; }
var exit_code = main(); syscall(60, exit_code);
EOF

cyrius --version | head -1
( cd "$W" && cyrius build ft.cyr ft >/dev/null 2>&1 && CYRIUS_FRAMETRIM=0 cyrius build ft.cyr ft0 >/dev/null 2>&1 )
rc=0; "$W/ft" || rc=$?; echo "exit $rc (expected 0)"
# Per fn (a fn starts at `push rbp`): callee-saved saves to, and restores from, the
# reserved slots [rbp-0x8 .. rbp-0x28]. The first two fns are one_local, loop_sum.
report() {
    objdump -d -M intel --no-show-raw-insn "$1" | awk '
        /push +rbp$/ { if (n) print line; n++; line = (n == 1 ? "one_local" : n == 2 ? "loop_sum " : "main     "); sv = ""; rs = ""; next }
        /mov +QWORD PTR \[rbp-0x(8|10|18|20|28)\],(rbx|r1[2-5])$/ { split($0, a, ","); sv = sv " " a[2] }
        /mov +(rbx|r1[2-5]),QWORD PTR \[rbp-0x(8|10|18|20|28)\]$/ { match($0, /(rbx|r1[2-5]),/); rs = rs " " substr($0, RSTART, RLENGTH - 1) }
        { if (n) line = sprintf("%s  saves:%s   restores:%s", (n == 1 ? "one_local" : n == 2 ? "loop_sum " : "main     "), (sv == "" ? " (none)" : sv), (rs == "" ? " (none)" : rs)) }
        END { if (n) print line }' | head -2
}
echo "-- default"; report "$W/ft"
echo "-- CYRIUS_FRAMETRIM=0"; report "$W/ft0"
