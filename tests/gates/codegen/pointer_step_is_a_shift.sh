#!/bin/sh
# pointer_step_is_a_shift.sh — 6.8.7: a pointer's step by a power of two is no multiply, on any target.
#
# WHY. `p[i]` and `p + i` copied i away, loaded the size of what p points at and multiplied (`EPTR_SCALE`,
# src/frontend/parse/expr/term.cyr): three instructions, one of three cycles, for what one shift does, and for every
# scalar type there is. Every backend had the shift (`ESHLIMM`). x86_64's recorded no IR node, so under CYRIUS_IR=3 the
# constant fold before it took its bytes: `F[(2147483647 & 1)]` read 1 byte past F, not 8.
#
# ROWS. What is held is that no multiply is left, not that a shift stands there: a backend may take the scale into the
# address of the load.
# 6.8.8: x86_64 works a constant index out itself, and a wider one goes to its register with its shift, so no index is left
# whose shift the constant fold of CYRIUS_IR=3 could take: the rows stay, the mutant that took its record away is gone.
#   S <label>        six steps, by 2, 4, 8, 8, 16 and 32 bytes: as many multiplies as the program without them.
#   S <label> by 24  the same six by 24 bytes: six more, so the count sees a multiply.
#   R <mode>         tests/tcyr/crossos/pointer_step_scaled.tcyr on x86_64: default, CYRIUS_DCE=1, CYRIUS_RELEASE=1, both. The
#                    five machines and the qemu targets have it in the corpus.
#
# mutant: always_multiplies src/frontend/parse/expr/term.cyr EPTR_SCALE "if ((st & (st - 1)) == 0) {" => "if (st == 1) {" -> "S x86"
# mutant: every_size_shifts src/frontend/parse/expr/term.cyr EPTR_SCALE "if ((st & (st - 1)) == 0) {" => "if (st > 1) {" -> "R default"
# mutant: one_too_far src/frontend/parse/expr/term.cyr EPTR_SCALE "ESHLIMM(S, n);" => "ESHLIMM(S, n + 1);" -> "R default"
# CHANGELOG [6.8.7]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: pointer_step_is_a_shift: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: pointer_step_is_a_shift: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: pointer_step_is_a_shift: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: pointer_step_is_a_shift: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
unset CYRIUS_DCE CYRIUS_RELEASE CYRIUS_BOUNDS 2>/dev/null || :

# muls <driver> <source>: the multiplies in what the driver writes for it (x: no program). x86_64's are found at any
# byte (`imul` by rcx, by a constant, of two registers), the others' at every fourth, where their words start.
muls() {
    "$T/$1" < "$2" > "$T/m" 2> "$T/m.err" && [ -s "$T/m" ] || { echo x; return 0; }
    case $(drv "$1" backend) in
        x86) od -An -v -tx1 "$T/m" | tr '\n' ' ' | tr -s ' ' | { grep -oE ' 48 (f7 e9|6b c[09]|69 c[09]|0f af)' || :; } | wc -l ;;
        aarch64) od -An -v -tx4 "$T/m" | tr -s ' ' '\n' | grep -cE '^9b[01][0-9a-f]7c[0-3][0-9a-f]$' || : ;;
        riscv64) od -An -v -tx4 "$T/m" | tr -s ' ' '\n' | grep -cE '^0[23][0-9a-f]{2}[08][0-9a-f][3b]3$' || : ;;   # mul, of any registers
        cx) od -An -v -tx4 "$T/m" | tr -s ' ' '\n' | grep -cx '01000012' || : ;;
        *) echo x ;;
    esac
}
prog() {   # <the six pointee types> -> the program; with none, the fns step a plain word
    echo 'struct B2 { a: i64; b: i64; }'; echo 'struct B4 { a: i64; b: i64; c: i64; d: i64; }'
    echo 'struct B3 { a: i64; b: i64; c: i64; }'
    k=0
    for t in "$@"; do k=$((k + 1)); echo "fn f$k(p$t, i) { var q$t = p; return q + i; }"; done
    echo 'var r = f1(0, 1) + f2(0, 1) + f3(0, 1) + f4(0, 1) + f5(0, 1) + f6(0, 1);'; echo 'syscall(60, r);'
}
prog ": i64" ": i64" ": i64" ": i64" ": i64" ": i64" > "$T/none.cyr"
prog ": *i16" ": *i32" ": *i64" ": *f64" ": *B2" ": *B4" > "$T/pow.cyr"
prog ": *B3" ": *B3" ": *B3" ": *B3" ": *B3" ": *B3" > "$T/by24.cyr"
for d in $(drv_distinct backend); do
    l=$(drv "$d" label)
    crc=0; drv_cc "$d" "$T" || crc=$?
    if [ $crc -ne 0 ]; then bad "S $l: $DRV_WHY"; continue; fi
    a=$(muls "$d" "$T/none.cyr" | tr -d ' '); b=$(muls "$d" "$T/pow.cyr" | tr -d ' '); c=$(muls "$d" "$T/by24.cyr" | tr -d ' ')
    case $a$b$c in *x*) bad "S $l: a program does not compile ($a $b $c)"; sed -n 1,2p "$T/m.err"; continue ;; esac
    if [ $((b - a)) -eq 0 ]; then ok "S $l"; else bad "S $l: $((b - a)) multiplies for six steps by a power of two"; fi
    if [ $((c - a)) -eq 6 ]; then ok "S $l by 24"; else bad "S $l by 24: $((c - a)) multiplies counted for six steps by 24"; fi
done
run() {   # <row> [VAR=value]...
    row=$1; shift
    rc=0; env "$@" "$CC" < tests/tcyr/crossos/pointer_step_scaled.tcyr > "$T/p" 2> "$T/p.err" || rc=$?
    if [ $rc -ne 0 ] || [ ! -s "$T/p" ]; then bad "R $row: does not compile"; return 0; fi
    chmod +x "$T/p"; "$T/p" > "$T/p.out" 2>&1 || rc=$?
    if [ $rc -eq 0 ] && grep -qE '^[1-9][0-9]+ passed, 0 failed' "$T/p.out"; then ok "R $row"
    else bad "R $row: exit $rc"; { grep 'FAIL' "$T/p.out" || :; } | sed -n 1,5p; fi
}
run default CYRIUS_DCE=0
run CYRIUS_DCE=1 CYRIUS_DCE=1
run CYRIUS_RELEASE=1 CYRIUS_RELEASE=1
run "CYRIUS_RELEASE=1 CYRIUS_DCE=1" CYRIUS_RELEASE=1 CYRIUS_DCE=1

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: pointer_step_is_a_shift: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: pointer_step_is_a_shift: $GATE_ROWS rows: no multiply where a pointer steps by a power of two"
exit 0
