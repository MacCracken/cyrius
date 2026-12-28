#!/bin/sh
# Instructions of four loops: cyrius by default, under CYRIUS_IR=3, and gcc -O0 / -O2, plus two loops rewritten by hand.
# Instruction counts do not depend on the machine's load. Needs perf and gcc. Run it from a project whose lib/ has
# alloc, fmt, string and syscalls (the .cyr files take them from the manifest); it writes only to a temp directory.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
n() { perf stat -x, -e instructions:u "$1" 2>&1 >"$t/out" | awk -F, '/instructions/ { printf "%6.0f M", $1 / 1e6 }'; }
printf '%-16s %8s %8s %8s %8s   answer\n' program default IR=3 gcc-O0 gcc-O2
for p in sieve collatz fib matmul collatz_shift matmul_hoisted; do
    CYRIUS_DCE=1 cyrius build "$here/$p.cyr" "$t/d" >/dev/null 2>&1
    CYRIUS_IR=3 CYRIUS_DCE=1 cyrius build "$here/$p.cyr" "$t/i" >/dev/null 2>&1
    printf '%-16s %s %s' "$p" "$(n "$t/d")" "$(n "$t/i")"
    if [ -f "$here/$p.c" ]; then
        gcc -std=c23 -O0 "$here/$p.c" -o "$t/c0"; gcc -std=c23 -O2 "$here/$p.c" -o "$t/c2"
        printf ' %s %s' "$(n "$t/c0")" "$(n "$t/c2")"
    fi
    printf '   %s\n' "$(cat "$t/out")"
done
