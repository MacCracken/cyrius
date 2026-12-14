#!/bin/sh
# tests/gates/toolchain/bench_rows_pass_and_check.sh — 6.7.21 (stdlib pass P0)
#
# EVERY BENCH RUNS, EXITS 0 AND PRINTS ITS ROWS — AND A BENCH WHOSE ANSWERS ARE WRONG EXITS NON-ZERO.
#
# THE DEFECT. benches/bench_hashmap.bcyr filled its map from ONE stack buffer rewritten for each
# key, and map_set keeps the key POINTER, so every entry aliased one buffer: map_has(_map, "key5")
# answered 0 in 5 of 5 runs, map_count was 7, 8 or 9 by the per-process seed, and the
# hashmap/lookup_hit and has rows timed a seed-dependent MISS (52-82 ns over six runs) while the
# bench exited 0. Nothing checked an answer, and nothing ran the benches at all:
# bench_fuzz_sources_compile.sh compiles them (deliberately not run), the release gate's bench step
# is non-blocking, and `cyrius bench` reads only the exit code — which a bench timing the wrong
# work still sets to 0. Since 6.7.21 every row checks its answer and the bench exits 1 on a wrong
# one; this gate is what makes that a verdict.
#
# WHAT IS PINNED
#   row 1  every benches/**/*.bcyr compiles STANDALONE (cat | cycc, as scripts/bench-history.sh
#          builds them — no [deps] prepend, so a bench that leans on one fails here) and runs to
#          exit 0 under a timeout, from a private directory, with TMPDIR pointed at a private
#          directory of its own
#   row 2  each one printed at least one row (`... avg (...)` or `heap/<row>: N B`): a binary that
#          runs nothing exits 0 too
#   row 3  each one left nothing in its TMPDIR (bench_fs_io.bcyr builds its fixtures there)
#   row 4  FLOOR: the count of benches found is at least the count at 6.7.21 — an emptied or
#          mis-rooted find reads "0 failures" otherwise
#   row 5  benches/bench_include_cost.sh runs (one compile per probe) and prints one line per
#          module it names plus the [deps] prepend
#   row 6  MUTANT, through row 1's own runner: bench_hashmap.bcyr with its key stride set to 0 —
#          every key one borrowed buffer, the filed shape — must exit NON-ZERO and name the
#          hashmap row on stderr. The edit must apply (the line it targets is checked first).
#
# Timings are never asserted: this box is shared and its clock read costs ~1.3 us (lib/bench.cyr).
# MUTATION PROOF (6.7.21, each in a scratch copy of the tree, every one RED):
#   bench_hashmap.bcyr restored to its 6.7.20 body (the kbuf loop, no checks)  -> row 6 "mutant did not apply"
#   ... with a `var _HM_STRIDE = 8;` line added, so the mutant applies        -> row 6 "the mutant exited 0"
#   bench_regex.bcyr returning 0 before its rows                              -> row 2 "printed no row"
#   bench_fs_io.bcyr's _cleanup() call removed                                 -> row 3 "left files in its TMPDIR"
#   a module bench_include_cost.sh cannot compile added to its MODS           -> row 5 "19 of 20 lines"
#   three benches removed                                                      -> row 4 "23 benches found, floor 26"
# Every answer check in the benches was mutated one at a time (28 checks): each bench exits 1 naming
# the row.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: bench_rows_pass_and_check: compiler $CC missing"; exit 77; }
command -v timeout > /dev/null 2>&1 || { echo "SKIP: bench_rows_pass_and_check: no timeout(1) on PATH"; exit 77; }
cd "$ROOT"

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: bench_rows_pass_and_check: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT INT TERM
mkdir "$D/run" "$D/tmp"

FLOOR=26    # benches/**/*.bcyr at 6.7.21; raise it with the corpus, lower it only for a retired bench
fail=0

# run_one SRC LABEL -> sets RC (the bench's exit status, or 125 when it did not compile) and leaves its
# stdout / stderr in $D/out, $D/err. Shared by the corpus and the mutant, so the mutant proves THIS verdict.
run_one() {
    RC=0
    "$CC" < "$1" > "$D/bin" 2> "$D/cerr" || RC=$?
    if [ "$RC" -ne 0 ]; then
        echo "  FAIL: $2 does not compile standalone (rc=$RC)"
        grep -m2 '^error' "$D/cerr" | sed 's/^/      /' || true
        RC=125
        return 0
    fi
    chmod +x "$D/bin"
    rm -rf "$D/tmp" && mkdir "$D/tmp"
    RC=0
    (cd "$D/run" && TMPDIR="$D/tmp" timeout 120 "$D/bin" > "$D/out" 2> "$D/err") || RC=$?
    return 0
}

n=0
for f in $(find benches -name '*.bcyr' | LC_ALL=C sort); do
    n=$((n + 1))
    run_one "$f" "$f"
    [ "$RC" -eq 125 ] && { fail=1; continue; }
    if [ "$RC" -ne 0 ]; then
        echo "  FAIL: $f exited $RC"
        sed -n '1,3p' "$D/err" | sed 's/^/      /'
        fail=1
        continue
    fi
    rows=$(grep -c -e ' avg (' -e '^  heap/[^:]*: [0-9]* B' "$D/out" || true)
    if [ "$rows" -eq 0 ]; then
        echo "  FAIL: $f exited 0 and printed no row"
        fail=1
    fi
    if [ -n "$(ls -A "$D/tmp")" ]; then
        echo "  FAIL: $f left files in its TMPDIR: $(ls -A "$D/tmp" | head -3 | tr '\n' ' ')"
        fail=1
    fi
done
if [ "$n" -lt "$FLOOR" ]; then
    echo "  FAIL premise: $n benches found, floor $FLOOR — the find is wrong, not the tree"
    fail=1
else
    echo "  ok: rows 1-4: $n benches compile standalone, exit 0, print rows and leave no temp files (floor $FLOOR)"
fi

# row 5 — the include-cost probe, one compile per module
S="$ROOT/benches/bench_include_cost.sh"
nmods=$(sed -n 's/^MODS="\(.*\)"$/\1/p' "$S" | wc -w)
rc=0
CYCC="$CC" BENCH_INCLUDE_RUNS=1 TMPDIR="$D/tmp" sh "$S" > "$D/inc" 2>&1 || rc=$?
nl=$(grep -c '^  include/[^:]*: [0-9]* ms, [0-9]* B$' "$D/inc" || true)
if [ "$rc" -ne 0 ] || [ "$nmods" -lt 1 ] || [ "$nl" -ne $((nmods + 1)) ]; then
    echo "  FAIL: row 5: bench_include_cost.sh exited $rc with $nl of $((nmods + 1)) lines ($nmods modules + the [deps] prepend)"
    sed -n '1,6p' "$D/inc" | sed 's/^/      /'
    fail=1
else
    echo "  ok: row 5: bench_include_cost.sh measured $nmods modules and the [deps] prepend"
fi

# row 6 — the mutant: every hashmap key in one borrowed buffer
M="$D/bench_hashmap_mutant.bcyr"
sed 's/^var _HM_STRIDE = 8;$/var _HM_STRIDE = 0;/' benches/bench_hashmap.bcyr > "$M"
if [ "$(grep -c '^var _HM_STRIDE = 0;$' "$M" || true)" -ne 1 ]; then
    echo "  FAIL: row 6: mutant did not apply — bench_hashmap.bcyr has no 'var _HM_STRIDE = 8;' line to set to 0"
    fail=1
else
    run_one "$M" "the bench_hashmap mutant"
    if [ "$RC" -eq 125 ]; then
        fail=1
    elif [ "$RC" -eq 0 ]; then
        echo "  FAIL: row 6: the mutant exited 0 — a bench whose keys alias one buffer reads as a pass"
        fail=1
    elif ! grep -q '^FAIL: hashmap/' "$D/err"; then
        echo "  FAIL: row 6: the mutant exited $RC without naming its hashmap row on stderr"
        sed -n '1,3p' "$D/err" | sed 's/^/      /'
        fail=1
    else
        echo "  ok: row 6: the borrowed-key mutant exits $RC: $(head -1 "$D/err")"
    fi
fi

[ "$fail" -eq 0 ] || { echo "FAIL: bench_rows_pass_and_check"; exit 1; }
echo "PASS: bench_rows_pass_and_check — $n benches run clean and check their answers; the borrowed-key mutant is caught"
