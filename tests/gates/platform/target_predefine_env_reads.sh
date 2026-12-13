#!/bin/sh
# tests/gates/platform/target_predefine_env_reads.sh — 6.7.20
#
# src/main.cyr predefines the stdlib's target macro (CYRIUS_TARGET_WIN / _MACOS / _AGNOS, else _LINUX)
# from the target knobs in the environment BEFORE it preprocesses, so lib/ picks its per-OS arm.
# `_read_env` answers with a pointer into ONE scratch buffer (src/backend/common/env.cyr), and the
# Mach-O arm read CYRIUS_MACHO, then CYRIUS_MACHO_ARM, and only then tested the first: any
# CYRIUS_MACHO_ARM in the environment (`=0`, empty, anything) overwrote CYRIUS_MACHO's "1". So
# `CYRIUS_MACHO=1 CYRIUS_MACHO_ARM=0 cycc` wrote an x86_64 Mach-O built against CYRIUS_TARGET_LINUX —
# lib/alloc.cyr's brk heap, which macOS does not have — with rc 0 and no word. Since 6.7.20 each knob
# is tested where it is read (`_env_var_is_1`). CHANGELOG [6.7.20]
#
#   A  CYRIUS_MACHO=1 alone: TARGET_MACOS predefined, TARGET_LINUX not (the baseline — anti-vacuous)
#   B  CYRIUS_MACHO=1, then CYRIUS_MACHO_ARM=0 in the environment: the same
#   C  the two in the other order: the same
#   D  CYRIUS_TARGET_WIN=1 with CYRIUS_TARGET_EFI=0 after it: TARGET_WIN, not LINUX
#   E  CYRIUS_TARGET_AGNOS=1 with CYRIUS_MACHO=0 after it: TARGET_AGNOS, not LINUX
#   F  no target knob, CYRIUS_MACHO=0 and CYRIUS_MACHO_ARM=0 set: TARGET_LINUX (the knobs at 0 select nothing)
#
# MUTATION (6.7.20, a scratch copy of the tree, its compiler built by build/cycc): main.cyr's two early
# Mach-O reads put back as read, read, test -> B and C RED (TARGET_LINUX predefined); A, D, E, F green.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=target_predefine_env_reads
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT INT TERM
cd "$ROOT"

# probe M: compiles only when M is predefined (tgt() is defined) and CYRIUS_TARGET_LINUX is not
# (the Linux arm is a syntax error).
probe() {
    {
        printf '#ifdef CYRIUS_TARGET_LINUX\nvar linux_was_predefined = ;\n#endif\n'
        printf '#ifdef %s\nfn tgt(): i64 { return 1; }\n#endif\n' "$1"
        printf 'fn main(): i64 { return tgt(); }\n'
    } > "$D/p_$1.cyr"
}
probe CYRIUS_TARGET_MACOS
probe CYRIUS_TARGET_WIN
probe CYRIUS_TARGET_AGNOS
printf '#ifdef CYRIUS_TARGET_LINUX\nfn tgt(): i64 { return 1; }\n#endif\nfn main(): i64 { return tgt(); }\n' > "$D/p_CYRIUS_TARGET_LINUX.cyr"

FAIL=0
# row ROW MACRO ENV... — the environment is exactly the listed assignments, in that order.
row() {
    r=$1; m=$2; shift 2
    rc=0
    env -i "$@" "$CC" < "$D/p_$m.cyr" > "$D/out" 2> "$D/err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$D/out" ] || grep -q 'undefined' "$D/err"; then
        echo "FAIL: $G [$r]: env -i $* — $m not predefined, or CYRIUS_TARGET_LINUX was (rc $rc)"
        sed -n 1,2p "$D/err" | sed 's/^/    /'
        FAIL=1
    fi
}
row A CYRIUS_TARGET_MACOS CYRIUS_MACHO=1
row B CYRIUS_TARGET_MACOS CYRIUS_MACHO=1 CYRIUS_MACHO_ARM=0
row C CYRIUS_TARGET_MACOS CYRIUS_MACHO_ARM=0 CYRIUS_MACHO=1
row D CYRIUS_TARGET_WIN CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=0
row E CYRIUS_TARGET_AGNOS CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=0
row F CYRIUS_TARGET_LINUX CYRIUS_MACHO=0 CYRIUS_MACHO_ARM=0

[ "$FAIL" -eq 0 ] || exit 1
echo "PASS: $G — 6 rows: CYRIUS_MACHO=1 predefines CYRIUS_TARGET_MACOS whatever CYRIUS_MACHO_ARM holds and wherever it sits; WIN / AGNOS likewise; knobs at 0 leave LINUX"
