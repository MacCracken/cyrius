#!/bin/sh
# benches/loop_instructions.sh — the instructions that each loop of benches/loops.cyr runs, on every architecture.
#
#   sh benches/loop_instructions.sh [x86_64 | x86_64.r | aarch64 | riscv64 | cx]...
#
# One line for each loop and target on stdout: `<target> <loop> <count>`. The programs are built by $CYCC (default
# build/cycc), as `cyrius build` builds them (CYRIUS_DCE=1), x86_64.r with CYRIUS_RELEASE=1 as well (whole fns written
# again, src/common/fn_nodes.cyr); the cross compilers from this tree's src/. Counts are exact and the same on every box
# and under any load, which a time is not: qemu-<arch> runs one instruction at a time and writes a line for each
# (`-one-insn-per-tb -d exec,nochain`), and a copy of cxvm that counts does so for cx. The start of a program walks its
# environment, so what a loop costs is the difference to the same program with a call that does nothing in its place.
#
# Exit: 0 · 1 a program does not build, or its answer is wrong · 77 a target could not be counted here (named on
# stderr; the others' lines are written). Held by tests/gates/codegen/loop_instruction_counts.sh. CHANGELOG [6.8.7]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/.." && pwd) || exit 1
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || exit 1
[ -x "$CC" ] || { echo "loop_instructions: no compiler at $CC" >&2; exit 1; }
unset CYRIUS_RELEASE CYRIUS_FZ CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_PIE CYRIUS_DCE CYRIUS_TARGET_WIN CYRIUS_MACHO 2>/dev/null || :
T=$(mktemp -d) && [ -d "$T" ] || { echo "loop_instructions: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
trap 'rm -rf "$T"' EXIT
LOOPS="sieve collatz fib matmul lexid hash fields switch"
fail=0
miss=0

# built <compiler> <source> <out>
built() { "$1" < "$2" > "$3" 2> "$T/err" && [ -s "$3" ] && chmod +x "$3"; }
# ran <program>: its count in N; rc 1 for a wrong answer or no count
ran() {
    N=""
    rm -f "$T/log"
    case $t in
        cx) "$T/vm" < "$1" > /dev/null 2> "$T/log" || return 1
            N=$(sed -n 's/^cx-count: \([0-9]*\)$/\1/p' "$T/log") ;;
        *) env -i "$Q" $ONE -d exec,nochain -D "$T/log" "$1" > /dev/null 2>&1 || return 1
            N=$(grep -c '^Trace' "$T/log") || : ;;
    esac
    [ "${N:-0}" -gt 0 ]
}
[ $# -gt 0 ] || set -- x86_64 x86_64.r aarch64 riscv64 cx
for t in "$@"; do
    C=$CC
    R=0
    case $t in
        x86_64|x86_64.r|aarch64|riscv64)
            [ "$t" != x86_64.r ] || R=1
            Q=$(command -v "qemu-${t%.r}") || { echo "loop_instructions: $t not counted: qemu-${t%.r} is not installed" >&2; miss=1; continue; }
            ONE=-one-insn-per-tb; "$Q" -help 2>/dev/null | grep -q -- "$ONE" || ONE=-singlestep   # before qemu 8.1
            if [ "${t%.r}" != x86_64 ]; then
                C="$T/cc_$t"
                built "$CC" "src/main_$t.cyr" "$C" || { echo "loop_instructions: src/main_$t.cyr does not build" >&2; fail=1; continue; }
            fi ;;
        cx)
            C="$T/cc_cx"
            awk '/^        _cx_pc = _cx_pc \+ 4;$/ { print; print "        _cx_count = _cx_count + 1;"; n++; next }
                 /^fn cx_run\(/ { print "var _cx_count = 0;"; n++ }
                 /^    if \(sn == 60\) \{ return sys_exit\(a\); \}$/ { print "    if (sn == 60) { sys_write(2, \"cx-count: \", 10); fmt_int_fd(2, _cx_count); sys_write(2, \"\\n\", 1); }"; n++ }
                 { print } END { exit n == 3 ? 0 : 1 }' programs/cxvm.cyr > "$T/vm.cyr" \
                || { echo "loop_instructions: programs/cxvm.cyr has changed: no place for the count" >&2; fail=1; continue; }
            built "$CC" "$T/vm.cyr" "$T/vm" && built "$CC" src/main_cx.cyr "$C" \
                || { echo "loop_instructions: cxvm or src/main_cx.cyr does not build" >&2; sed -n 1,2p "$T/err" >&2; fail=1; continue; } ;;
        *) echo "loop_instructions: no target '$t'" >&2; fail=1; continue ;;
    esac
    k=0
    for l in $LOOPS; do
        for f in "loop_$l()" "loop_none(w)"; do
            printf 'include "benches/loops.cyr"\nvar w = loop_want(%s);\nvar r = 1;\nif (%s == w) { r = 0; }\nsyscall(60, r);\n' "$k" "$f" > "$T/p.cyr"
            N=""
            if CYRIUS_RELEASE=$R CYRIUS_DCE=1 built "$C" "$T/p.cyr" "$T/p"; then ran "$T/p" || N=""; fi
            case $f in loop_none*) none=$N ;; *) all=$N ;; esac
        done
        if [ -n "$all" ] && [ -n "$none" ]; then echo "$t $l $((all - none))"
        else echo "loop_instructions: $t $l: it does not build, or its answer is wrong" >&2; fail=1; fi
        k=$((k + 1))
    done
done
[ $fail -eq 0 ] || exit 1
[ $miss -eq 0 ] || exit 77
exit 0
