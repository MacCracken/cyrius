#!/bin/sh
# loop_instruction_counts.sh — 6.8.7: eight hot loops run no more instructions than they did, on x86_64, aarch64, riscv64
# and cx; 6.8.8: and on x86_64 with CYRIUS_RELEASE=1 (x86_64.r), where whole fns are written again.
#
# WHY. Nothing held what the code of a loop costs. bench rows are times, and a time says little about a change to the
# compiler: a loop's place in its 64-byte line moves it by up to a factor of two, and the box's load by more. The number
# of instructions a program runs is exact, the same on every box. tests/data/loop_instructions.txt has one for each loop
# of benches/loops.cyr and each target; benches/loop_instructions.sh counts.
#
# ROWS
#   <target> <loop>   the count is at most the held one, and not more than 2 % under it: a gain is written down in the
#                     change that makes it, or the next loss up to the old number goes unseen.
#   lines             8 counts for each target, and every held line was counted, but those of a target named as not run.
# A red row prints the line to write when the change is meant. A target without its qemu-<arch> is named: exit 77.
#
# mutant: a_step_multiplies src/frontend/parse/expr/term.cyr EPTR_SCALE "if ((st & (st - 1)) == 0) {" => "if (st == 1) {" -> "aarch64 matmul"
# mutant: a64_one_step_more src/backend/aarch64/emit.cyr EDIVPOW2 "    if (k == 1) {" => "    EW(S, 0xAA0003E0);\n    if (k == 1) {" -> "aarch64 collatz"
# mutant: rv_one_step_more src/backend/riscv64/emit.cyr EDIVPOW2 "    _rv_pow2_bias(S, k);" => "    _rv_mv(S, 10, 10);\n    _rv_pow2_bias(S, k);" -> "riscv64 collatz"
# mutant: cx_dividend_copied src/backend/cx/emit.cyr EMODR "CX_EMIT(S, 20, 0, 0, 1);" => "CX_EMIT(S, 2, 13, 0, 0); CX_EMIT(S, 20, 0, 0, 1);" -> "cx collatz"
# mutant: wrong_loop benches/loops.cyr loop_fib_of "return loop_fib_of(n - 1) + loop_fib_of(n - 2);" => "return loop_fib_of(n - 2) + loop_fib_of(n - 2);" -> "the counter"
# mutant: half_the_loops benches/loop_instructions.sh - "fib matmul lexid hash fields switch\"" => "fib\"" -> "lines"
# mutant: one_target_less benches/loop_instructions.sh - "set -- x86_64 x86_64.r aarch64 riscv64 cx" => "set -- x86_64 x86_64.r aarch64 riscv64" -> "lines"
# mutant: a_loop_tests_twice src/backend/x86/fn_write.cyr _fz_rot "    return 1;\n}" => "    return 0;\n}" -> "x86_64.r sieve"
# mutant: loads_on_their_own src/backend/x86/fn_write.cyr _fz_ownld "if ((_z(Z_OFF) & 64) != 0)" => "if ((_z(Z_OFF) & 64) == 0)" -> "x86_64.r sieve"
# mutant: sums_one_by_one src/backend/x86/fn_write.cyr _fz_sum "if ((_z(Z_OFF) & 128) != 0)" => "if ((_z(Z_OFF) & 128) == 0)" -> "x86_64.r collatz"
# mutant: parameters_moved_away src/common/fn_nodes.cyr _fz_wished "m = m | (1 << h);" => "m = 0;" -> "x86_64.r hash"
# mutant: a_loss_passes tests/data/loop_instructions.txt - "x86_64 fib " => "x86_64 fib 1\n#" -> "x86_64 fib"
# mutant: a_gain_unsaid tests/data/loop_instructions.txt - "x86_64 hash " => "x86_64 hash 9" -> "x86_64 hash"
# CHANGELOG [6.8.7]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: loop_instruction_counts: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: loop_instruction_counts: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: loop_instruction_counts: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: loop_instruction_counts: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
HELD=tests/data/loop_instructions.txt
grep -E '^[a-z][a-z0-9_.]* [a-z]+ [0-9]+$' "$HELD" > "$T/held" || :

crc=0
CYCC="$CC" sh benches/loop_instructions.sh > "$T/now" 2> "$T/err" || crc=$?
case $crc in
    0|77) ok "the counter" ;;
    *) bad "the counter: exit $crc"; sed -n 1,8p "$T/err" ;;
esac
rows=0
while read -r t l n; do
    rows=$((rows + 1))
    h=$(awk -v t="$t" -v l="$l" '$1 == t && $2 == l { print $3 }' "$T/held")
    if [ -z "$h" ]; then bad "$t $l: $n instructions, and no line in $HELD: '$t $l $n'"
    elif [ "$n" -gt "$h" ]; then bad "$t $l: $n instructions, $((n - h)) more than the $h held; if that is meant: '$t $l $n'"
    elif [ $((n * 100)) -lt $((h * 98)) ]; then bad "$t $l: $n instructions, $h held: write the gain down: '$t $l $n'"
    else ok "$t $l: $n"; fi
done < "$T/now"
ts=$(cut -d' ' -f1 "$T/now" | LC_ALL=C sort -u | wc -l)
un=$(awk -v c="$crc" 'FILENAME ~ /now$/ { n[$1 " " $2]; t[$1]; next } !(($1 " " $2) in n) && (c != 77 || ($1 in t)) { printf " %s %s,", $1, $2 }' "$T/now" "$T/held")
if [ "$ts" -lt 1 ] || [ "$rows" -ne $((ts * 8)) ]; then bad "lines: $rows counts for $ts targets, not 8 for each"
elif [ -n "$un" ]; then bad "lines: held and not counted:$un"
else ok "lines: 8 loops on each of $ts targets"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: loop_instruction_counts: $GATE_FAILS row(s) red"; exit 1; fi
if [ $crc -eq 77 ]; then echo "SKIP: loop_instruction_counts: $GATE_ROWS rows green, but: $(tr '\n' ' ' < "$T/err")"; exit 77; fi
echo "PASS: loop_instruction_counts: $GATE_ROWS rows: eight loops, five targets, no instruction more"
exit 0
