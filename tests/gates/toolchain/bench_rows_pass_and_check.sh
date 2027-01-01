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
# work still sets to 0. The benches 6.7.21 wrote or repaired check every row's answer and exit 1 on a
# wrong one; this gate is what makes that a verdict. 6.7.22: eleven more dropped their answers (alloc, float,
# fmt, interning, memmove, mulmod, regalloc, shortcircuit, switch, tagged, vec) and check them now through
# benches/bench_check.cyr, outside the timed loop; and the three gemm benches read ONE cell of a result
# buffer the previous kernel had already filled, so a second kernel that stored nothing passed.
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
#   row 7  a mutant or more per bench 6.7.22 gave a check, through the same runner: the timed fn made to do
#          the wrong work (a memcpy over an overlap, a loop one short, a wrong case, another constructor, a
#          right operand that runs, a kernel that stores nothing) must exit NON-ZERO naming ITS row, and
#          must apply
#   row 8  CENSUS: every bench has a failure path in its code — the text `FAIL` it prints, or a call into
#          benches/bench_check.cyr; one without is RED unless UNCHECKED names it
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
# 6.7.22, re-runnable (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/bench_rows_pass_and_check.sh`):
# mutant: row_blind benches/bench_check.cyr bc_row "    if (fncall0(fp) != want) { return bc_fail(name, \"wrong result\"); }\n    bc_time(all, name, fp, n);\n    if (fncall0(fp) != want) {" => "    bc_time(all, name, fp, n);\n    if (fp == 0) {" -> "row 7: bench_float exits 0 with its float/f64_mul row"
# mutant: says_ok benches/bench_check.cyr bc_fail "return 1;" => "return 0;" -> "row 7: bench_vec exits 0 with its vec/push_100 row"
# mutant: stale_cell benches/bench_f32_gemm.bcyr _gemm_check "memset(_C, 0, M * N * 4);" => "" -> "row 7: bench_f32_gemm exits 0 with its simd/f32_gemm_48_scalar row"
# mutant: census tests/gates/toolchain/bench_rows_pass_and_check.sh - "_checks() { grep -vE '^[[:space:]]*#' \"$1\" |" => "_checks() { cat \"$1\" |" -> "row 8 self-test: a comment was read as a failure path"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: bench_rows_pass_and_check: compiler $CC missing"; exit 77; }
command -v timeout > /dev/null 2>&1 || { echo "SKIP: bench_rows_pass_and_check: no timeout(1) on PATH"; exit 77; }
cd "$ROOT"

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: bench_rows_pass_and_check: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT INT TERM
mkdir "$D/run" "$D/tmp"

FLOOR=30    # benches/**/*.bcyr at 6.8.9; raise it with the corpus, lower it only for a retired bench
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

# row 7 — mut BENCH ROW SED-SCRIPT: benches/bench_BENCH.bcyr, edited, must fail naming ROW
nmut=0
mut() {
    nmut=$((nmut + 1))
    M="$D/mut_$1.bcyr"
    sed "$3" "benches/bench_$1.bcyr" > "$M"
    if cmp -s "benches/bench_$1.bcyr" "$M"; then echo "  FAIL: row 7: the $1 mutant did not apply — re-derive it"; fail=1; return 0; fi
    run_one "$M" "the bench_$1 mutant"
    if [ "$RC" -eq 125 ]; then fail=1
    elif [ "$RC" -eq 0 ]; then echo "  FAIL: row 7: bench_$1 exits 0 with its $2 row doing the wrong work"; fail=1
    elif ! grep -qF "FAIL: $2: " "$D/err"; then
        echo "  FAIL: row 7: the bench_$1 mutant exited $RC without naming $2: $(head -1 "$D/err")"; fail=1
    fi
    return 0
}
mut alloc alloc/1KB 's/{ alloc(1024); return 0; }/{ alloc(8); return 0; }/'
mut fmt fmt/int_large 's/fmt_int_buf(1234567890, /fmt_int_buf(123456789, /'
mut float float/f64_mul 's/{ return f64_mul(_fa, _fb); }/{ return f64_add(_fa, _fb); }/'
mut float float/f64_parse_n_18 's/_num_next(_num_18), 19)/_num_next(_num_18), 18)/'
mut float float/f64_parse_5 's/return f64_parse(_num_next(_num_5))/return f64_parse(_num_next(_num_5) + 1)/'
mut interning intern/classify 's/var cmd = "delete";/var cmd = "list";/'
mut memmove memmove/memmove_4k 's/work_memmove_4k() { memmove(/work_memmove_4k() { memcpy(/'
mut mulmod mulmod/binary_slow 's/{ r = (r + a) % m; }/{ r = (r + a + 1) % m; }/'
mut regalloc regalloc/nested_plain 's/while (j < 4)/while (j < 3)/'
mut shortcircuit shortcircuit/and_skip 's/if (p != 0 && expensive(p) > 0)/if (expensive(p) > 0 \&\& p != 0)/'
mut switch dispatch/switch_8 's/case 5: { return 6; }/case 5: { return 7; }/'
mut switch dispatch/chain_8 's/while (i < 8) { sum = sum + dispatch_chain_8(/while (i < 7) { sum = sum + dispatch_chain_8(/'
mut switch dispatch/switch_16 's/while (i < 16) { sum = sum + dispatch_switch_16(/while (i < 1) { sum = sum + dispatch_switch_16(/'
mut tagged tagged/Ok 's/var t, v = Ok(42);/var t, v = Err(42);/'
mut tagged tagged/Err 's/var t, v = Err(1);/var t, v = Ok(1);/'
mut tagged tagged/Some 's/var t, v = Some(42);/var t, v = None();/'
mut tagged tagged/chain 's/var r_tag, r = Ok(10);/var r_tag, r = Err(10);/'
mut array_field array_field/inline_array '/^fn upd_inline/s/s.w\[i\] = .*; } return/} return/'
mut vec vec/push_100 's/while (i < 100) { vec_push(v, i)/while (i < 99) { vec_push(v, i)/'
mut f32_gemm simd/f32_gemm_48_scalar '/store32(_C.*, acc);/d'
mut f32v8_gemm simd/f32v8_gemm_64_sse_128 '/store32(_C.*, f32v_dot(/d'
mut i8_gemm simd/i8_gemm_64_scalar '/store32(_C.*, acc);/d'
mut derive_json derive/strict_4k 's/return _sum(_call(&SWorld_from_json_str, _large));/return _sum(_call(\&SWorld_from_json_str, _cut));/'
mut derive_json derive/refuse_4k 's/return _call(&_why, _cut);/return _call(\&_why, _large);/'
[ "$fail" -ne 0 ] || echo "  ok: row 7: $nmut mutants: each bench exits non-zero, naming the row whose timed fn does the wrong work"

# row 8 — the census. UNCHECKED: the benches still without a check (none is to be added).
UNCHECKED=""   # none since 6.7.22 (fmt was the last)
# No `grep -q`: it leaves at the first match, and under pipefail the grep before it, still writing, dies of SIGPIPE and
# the bench reads as unchecked: seen on a loaded box, 2 benches of 27. CHANGELOG [6.7.23]
_checks() { grep -vE '^[[:space:]]*#' "$1" | grep -E '"[^"]*FAIL|(^|[^A-Za-z0-9_])bc_(fail|row)\(' > /dev/null; }
c8=0
printf '# bc_row(all, "x", &f, 1, 0) and "FAIL: " in a comment\nfn main() { return 0; }\n' > "$D/c8.bcyr"
_checks "$D/c8.bcyr" && { echo "  FAIL: row 8 self-test: a comment was read as a failure path"; fail=1; c8=1; }
awk 'BEGIN { print "    bc_row(all, \"x\", &f, 1, 0);"; for (i = 0; i < 20000; i++) print "    var filler = 0;" }' > "$D/c8big.bcyr"
_checks "$D/c8big.bcyr" || { echo "  FAIL: row 8 self-test: a check at the top of a long bench was not seen"; fail=1; c8=1; }
for f in $(find benches -name '*.bcyr' | LC_ALL=C sort); do
    b=${f##*/bench_}; b=${b%.bcyr}
    chk=0; _checks "$f" && chk=1
    case " $UNCHECKED " in
        *" $b "*) [ "$chk" = 1 ] && echo "  note: $f has a failure path now — drop $b from UNCHECKED in this gate" ;;
        *) [ "$chk" = 1 ] || { echo "  FAIL: row 8: $f has no failure path: a row that times the wrong work exits 0 (benches/bench_check.cyr)"; fail=1; c8=1; } ;;
    esac
done
[ "$c8" -ne 0 ] || echo "  ok: row 8: every bench but $(echo $UNCHECKED | wc -w) named ones has a failure path"

[ "$fail" -eq 0 ] || { echo "FAIL: bench_rows_pass_and_check"; exit 1; }
echo "PASS: bench_rows_pass_and_check — $n benches run clean; the borrowed-key mutant and $nmut wrong-work mutants are caught"
