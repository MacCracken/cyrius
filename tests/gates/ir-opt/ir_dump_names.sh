#!/bin/sh
# ir_dump_names.sh — 6.7.20: the CYRIUS_IR=2 dump names every IR op.
#
# WHY. `_ir_opname` (src/common/ir.cyr) is the dump's name table, and it had no arm for eleven of `enum IROp`'s
# members, so the dump printed "???" for them — six recorded on every x86 build (ALLOC_FRAME, PATCH_FRAME,
# CALL_KNOWN, TAIL_JMP, STORE_PARM, ADD_IMM_X1): 2,789 of the const_rhs_fold row's dump lines. Met while adding
# IR_LOAD_IMM_X1 (the constant-operand fold).
#
# ROWS. (1) structural: every member of `enum IROp` has an `op == IR_X` arm in `_ir_opname`. (2) the
# CYRIUS_IR=2 dump of tests/tcyr/crossos/const_rhs_fold.tcyr, built by the compiler from src/, holds at least
# 1,000 node lines and no "???".
# Mutation (6.7.20): the ADD_IMM_X1 arm dropped -> (1) RED (IR_ADD_IMM_X1 named) and (2) RED (51 "???").
# CHANGELOG [6.7.20]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: ir_dump_names: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: ir_dump_names: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: ir_dump_names: no compiler at $CC"; exit 1; }
fails=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# ── row 1: every IROp member has a name ─────────────────────────────────────────────────────────
IR=src/common/ir.cyr
sed -n '/^enum IROp/,/^}/p' "$IR" | sed 's/#.*//' | grep -o 'IR_[A-Z_0-9]* *=' | tr -d ' =' > "$T/ops"
sed -n '/^fn _ir_opname/,/^}/p' "$IR" > "$T/names"
nops=$(wc -l < "$T/ops")
if [ "$nops" -lt 60 ]; then bad "(1) found $nops members of enum IROp in $IR — the scan is broken"
else
    missing=""
    while read -r o; do grep -q "op == $o)" "$T/names" || missing="$missing $o"; done < "$T/ops"
    if [ -z "$missing" ]; then ok "(1) all $nops IROp members have a name in _ir_opname"
    else bad "(1) IROp members with no name in _ir_opname:$missing"; fi
fi

# ── row 2: a dump holds no "???" ───────────────────────────────────────────────────────────────
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: ir_dump_names: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"
src=tests/tcyr/crossos/const_rhs_fold.tcyr
if CYRIUS_IR=2 "$T/cc" < "$src" > /dev/null 2> "$T/dump"; then
    n=$(grep -c '^  [0-9][0-9]*: ' "$T/dump" || true)   # grep -c exits 1 on a 0 count (set -e)
    q=$(grep -c '???' "$T/dump" || true)
    if [ "$n" -ge 1000 ] && [ "$q" = 0 ]; then ok "(2) the CYRIUS_IR=2 dump of $src: $n nodes, every one named"
    else bad "(2) the CYRIUS_IR=2 dump of $src: $n nodes (want >= 1000), $q unnamed (want 0)"; fi
else
    bad "(2) CYRIUS_IR=2 does not compile $src"
fi

if [ "$fails" = 0 ]; then echo "PASS: ir_dump_names — the CYRIUS_IR=2 dump names every IR op"; exit 0; fi
echo "FAIL: ir_dump_names — $fails check(s) failed"
exit 1
