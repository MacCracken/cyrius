#!/bin/sh
# check: serial — a timing/scaling measurement; the parallel check.sh runs it alone, after its pool (6.7.0)
# tests/gates/toolchain/bench_timer_floor_measured.sh — v6.5.19 bench-timer gate.
#
# `lib/bench.cyr` opened with `clock_gettime: ~120ns per call` for two years. Measured
# on the hosts 2026-08-11: 1,332-1,720 ns on this box, 3,691 ns on pi, 540-571 ns on ach
# and 11-39 ns on ecb — an 11-14× error here and a 335× spread across the four POSIX gate
# hosts, with cass's read below its 15 ms tick entirely. agnosai filed it 2026-08-11.
# `tests/tcyr/crossos/bench_timer_floor.tcyr` gates the RUNTIME behaviour; this gate
# covers the two things a runtime test cannot:
#
#  A. ⭐ THE CONSTANT MUST NOT COME BACK. The defect was never a wrong calculation —
#     `120` appeared in no arithmetic anywhere in the tree, only in a comment. It was a
#     wrong FACT that readers acted on: it is what made per-iteration timing look
#     affordable, which put all 18 benches on a ~2-clock-read floor and left 57 of 79
#     recorded micro rows measuring the timer. A runtime test cannot see a comment, so
#     a grep is the only thing standing between us and someone "helpfully" writing the
#     number back in the next time they measure it on one host.
#  B. Every timing path must route through the measured floor. A new path added later
#     that forgets `_bench_net` reintroduces the bias silently on that path alone.
#
# Plus axis D, which BUILDS AND MEASURES rather than greps (it was a pair of substring
# checks until v6.5.19 and passed the exact defect this release fixed — see its own
# header), axis D2, which reproves D's sensitivity every run against a deliberately
# broken stdlib copy, and an anti-vacuous check that the grep patterns still match
# something (a rename would otherwise make axis A pass by finding nothing).
#
# v6.6.5 adds axis D3 (a SCRIPTED clock plus ten mutants, self-reproving every run), axis
# D4 (a consumer's row grammar copied verbatim from goonj) and the axis-B statements about
# `bench_sub_floor` and the bounded tick spin.
#
# ── MUTATION LEDGER for the assertions added at the 6.6.5 review ─────
# Every one proven RED against a mutated copy of the tree, 2026-09-18 (scratch root with
# a private lib/; see the bite-6 impl report):
#   bench_sub_floor renamed away        → "bench_sub_floor() is gone"
#   'SUB-FLOOR' dropped from the report → "no longer says SUB-FLOOR"
#   _bench_tick_cap renamed away        → "_bench_tick_cap() is gone"
#   the 100,000,000 spin guard restored → "no longer bounds its spin by the derived cap"
#   a mutant that does not COMPILE      → "does not COMPILE — it proves nothing" (it used
#                                          to increment the kill count and return silently)
#   D3 mutant (10) sub_floor_never_flagged → probe rc 30
#
# ── MUTATION LEDGER, 6.6.5 review round 2 (axis A's pattern controls, axis B's derived
#    inventory, axis E) — all proven RED 2026-09-18 against a scratch tree with a private
#    lib/ and a private copy of this gate:
#   M1 PAT broken to match nothing        → "the axis-A pattern no longer matches"
#   M2 PAT widened to match prose too     → "the axis-A pattern now matches ordinary prose"
#   M3 a new window-closing fn (bench_stop_v2) that never books
#                                         → "fn bench_stop_v2 closes a timing window without booking"
#   M4 bench_report renamed away          → "axis B's non-window exclusion 'bench_report' is not a fn"
#   M5 chrono's WIN arm back on sys_qpc_ns → "lib/chrono.cyr is no longer self-sufficient for PE"
#   M6 bench's  WIN arm back on sys_qpc_ns → "lib/bench.cyr is no longer self-sufficient for PE"
#   M7 chrono's WIN arm reverted to GetTickCount64
#                                         → "has no CYRIUS_TARGET_WIN arm that returns a local call"
#      ⚠ M7 is why axis E does not rely on the PE import table alone: the reverted build
#        STILL carried both QueryPerformance imports, because the now-unreachable helper
#        stays in the binary. The source-derived check is what kills it.
#   M8 the raw helper drops the QPF read  → "does not read QueryPerformanceFrequency"
#   M9 the raw helper renamed out of the module → "no longer self-sufficient for PE"
# 6.7.22: chrono's clock is lib/syscalls.cyr's sys_clock_monotonic_ns, whose WIN arm IS sys_qpc_ns —
# chrono has included lib/syscalls.cyr since 6.6.9, the edge M5 was about — so axis E reads chrono's
# route there. M5, M7 and M8 re-derived for chrono; M6 and M9 stand for bench:
#   M5 clock_now_ns no longer the leaf's read → "is not lib/syscalls.cyr's sys_clock_monotonic_ns"
#   M7 sys_clock_monotonic_ns's WIN arm on GetTickCount64
#                                         → "has no CYRIUS_TARGET_WIN arm that returns a local call"
#   M8 sys_qpc_ns drops the sys_qpf read  → "does not read QueryPerformanceFrequency"
# The gate also runs clean under `bash -eo pipefail` (rc 0) as well as under /bin/sh,
# which is what `_gate_run` execs: every intentionally-failing invocation is written
# `rc=0; cmd || rc=$?`, since the bare form aborted the gate at exit 4 before its own
# bookkeeping. CHANGELOG [6.6.5].
#
# ── v6.6.9: THE RESOLUTION RULE IS DECIDED FOR THE ROW, BY OP COUNT ────
# 6.6.5 let each window claim a min/max on its OWN net (`net >= 100 × err`), and axis B
# REQUIRED that test inside `_bench_record`. hisab filed what it does 2026-09-21: on a
# fixed batch whose typical window is under the bar only the perturbed windows cross it,
# so min/max were the extremes of the slow windows and printed ABOVE the mean
# (`vec3_add: 16ns avg (min=39ns max=43ns)`). This gate pinned the defect as the rule.
# Now axis B requires the OPPOSITE of `_bench_record` (no duration test; an eligibility
# flag) and requires the decision in `bench_min_resolved` (min_k × mean vs the bar);
# probe legs (6) and (7) are re-derived for `bench_run`'s eligibility and absorbed
# remainder; legs (9) (the filed spike shape) and (10) (windows straddling the bar) are
# new; and the mutants re-anchor on the new rule. The review of that first cut added legs
# (11) (a small-n bench_run row: the pilot booked with the chunk after it) and (12) (a row
# ending on a held growth chunk), leg 9's max and leg 1's bench_stop eligibility — twenty-
# three mutants in all.
#
# ── MUTATION LEDGER, 6.6.9 (all proven RED 2026-09-28 by this gate's own run_mut, which
#    fails loudly on a survivor, plus the axis-B statements against hand-edited copies):
#   admission_by_own_duration (the 6.6.5 rule restored)  → probe rc 33 (leg 1's windows drop out)
#   row_resolves_on_any_window (6.6.5 bench_min_resolved) → probe rc 21
#   min_k_not_tracked                                    → probe rc 21
#   pilot_eligible                                       → probe rc 29
#   sized_chunks_ineligible                              → probe rc 29
#   growth_chunks_eligible                               → probe rc 29
#   tail_not_absorbed                                    → probe rc 29
#   no_margin (chunks sized ON the bar)                  → probe rc 29
#   the 6.6.5 duration test put back in _bench_record    → "_bench_record decides admission by the window's OWN duration"
#   bench_min_resolved without min_k                     → "no longer decides from min_k"
# ── and from the review of the first cut (it passed with the first two below, and the
#    third IS the first cut: a pilot booked as its own window, "a few ps" that was err/n):
#   max_on_any_window (6.6.5 bench_max_ps predicate)     → probe rc 31 (leg 9's max)
#   stop_ineligible (bench_stop books elig 0)            → probe rc 33
#   pilot_not_folded (the first cut of 6.6.9)            → probe rc 29 (and leg 11)
#   trailing_held_resolves                               → probe rc 35
#   sizing_ignores_held_pairs                            → probe rc 29
#   min_k_ignores_pairs                                  → probe rc 34
#   the every-pair-eligible test dropped from bench_min_resolved → "no longer requires every clock pair"
#   bench_run booking the held chunks apart again        → "no longer books its held pilot / growth chunks TOGETHER"
set -u
cd "$(dirname "$0")/../../.." || exit 2
ROOT=$(pwd)
# 6.6.11 (K8): the compiler under test, overridable like every gate's — the six build sites
# below used to run "$ROOT/build/cycc" inline, so a candidate binary could not be tested.
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "FAIL: bench_timer_floor_measured: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$TMP"' EXIT

F=lib/bench.cyr
fail() { echo "FAIL: $1"; exit 1; }
[ -f "$F" ] || fail "$F missing"

# ── A. no hardcoded per-call clock cost, anywhere in the file ───────
# Matches the shape `clock_gettime: ~120ns per call`, `clock read: 120 ns per call` —
# a stated per-call cost for the timer, in a comment or in code.
#
# A line marked `RETIRED:` is exempt, so the header can still QUOTE the figure it
# replaced — losing that history is how the same number gets re-derived on one host and
# written back. The exemption is capped at 3 lines below, so it cannot become a way to
# smuggle a live constant back in.
PAT='(clock_gettime|clock read|now_ns)[^\n]*[:~][^\n]*[0-9]+ *(ns|us) per call'
if grep -nE "$PAT" "$F" | grep -v 'RETIRED:' >/dev/null 2>&1; then
    grep -nE "$PAT" "$F" | grep -v 'RETIRED:'
    fail "$F states a per-call cost for the clock. It is 15ns on ecb and 3,550ns on pi — no single number is right, which is why bench_clock_overhead_ns() measures it"
fi
nret=$(grep -c 'RETIRED:' "$F")
[ "$nret" -le 3 ] || fail "$nret RETIRED: exemptions in $F (max 3) — the escape hatch is being used to keep live constants"
# The historical paragraph must still be there: it is the only thing that tells the
# next measurer why they must not write their own host's number down.
[ "$nret" -ge 1 ] || fail "the RETIRED: paragraph explaining the ~120ns figure is gone — axis A would pass vacuously and the lesson with it"

# ⭐ CONTROL FOR THE PATTERN ITSELF (6.6.5 review). `nret >= 1` counts the literal string
# `RETIRED:` — a DIFFERENT property from "PAT can still match a constant". Today PAT
# matches exactly one line in $F (the RETIRED paragraph), so rewording that paragraph, or
# breaking PAT, leaves axis A — the stated reason this gate exists — passing by matching
# NOTHING while nret stays 1. So the pattern is proved against SYNTHETIC lines it has
# never seen, which is an expected value computed a different way from $F entirely.
printf '%s\n' '# clock_gettime: ~120ns per call' '# clock read: 120 ns per call' > "$TMP/pat_yes.txt"
[ "$(grep -cE "$PAT" "$TMP/pat_yes.txt" || true)" -eq 2 ] \
    || fail "the axis-A pattern no longer matches a stated per-call clock cost — it cannot see a re-introduced constant, so axis A passes over anything"
printf '%s\n' '# the floor is measured at runtime, per host, per boot' '# 120 windows of 1000 iterations' > "$TMP/pat_no.txt"
[ "$(grep -cE "$PAT" "$TMP/pat_no.txt" || true)" -eq 0 ] \
    || fail "the axis-A pattern now matches ordinary prose — it would fail on any rewording, and a pattern that matches everything is not a check"

# ── B. the measured floor exists and every timing path books through it ──
#
# ⭐ v6.6.5: the inventory moved from `_bench_net(` to `_bench_record(`. Six timing
# functions each carried their own copy of the min/max/total bookkeeping, which is how
# ONE arithmetic mistake — a mean floor subtracted from a quantity whose MINIMUM is then
# reported — reached all six at once and printed `min=0ns` for real work. There is now a
# single accounting site and this axis pins every path to it.
grep -q '^fn bench_clock_overhead_ns()' "$F" || fail "bench_clock_overhead_ns() is gone — the floor is no longer measured"
grep -q '^fn _bench_calibrate_clock()' "$F" || fail "_bench_calibrate_clock() is gone"
grep -q '^fn bench_clock_tick_ns()' "$F" || fail "bench_clock_tick_ns() is gone — window sizing would be blind to a coarse counter again (cass: a 0 floor against a 15ms tick)"
grep -q '^fn bench_clock_recheck()' "$F" || fail "bench_clock_recheck() is gone — one calibration taken in a slow moment would be subtracted from every row again"
grep -q '^fn _bench_record(' "$F" || fail "_bench_record() is gone — the single accounting site is back to six copies"
grep -q '^fn _bench_net(' "$F" || fail "_bench_net() is gone — bench_stop's documented return value"
grep -q 'elapsed - bench_clock_overhead_ns()' "$F" || fail "_bench_net no longer subtracts the measured floor"

# Anti-vacuous for the loop below: the path inventory must actually match.
nrec=$(grep -c '_bench_record(' "$F")
[ "$nrec" -ge 7 ] || fail "only $nrec _bench_record references (expected >= 7: its definition, bench_stop, bench_batch_stop, bench_run and the three bench_run_batch* variants) — a timing path has stopped booking through the single accounting site"

# Per-function scan: every fn that closes a timing window must book through it.
scan() {
    awk -v want="$2" 'index($0, "fn " want "(") == 1 {f=1} f {print} f && /^}/ {exit}' "$1"
}

# ⭐ THE INVENTORY IS DERIVED, NOT LISTED (6.6.5 review). This loop used to run a
# hand-written list of six names against a fixed floor of 7, so a SEVENTH window-closing
# fn added later was neither scanned nor required to raise the floor — the self-drifting
# duplicate shape `capacity_meter_denominators` and `raw_syscall_literals_routed` exist to
# avoid. Derive instead: every fn in $F whose body calls now_ns() is a timing path unless
# it is one of the declared NON-window callers below (the clock itself, the calibration
# set, the two window OPENERS, and bench_report's recheck cadence). A new closer is then
# swept in automatically and must book; a new calibration helper fails loudly here and has
# to be declared, which is the direction the failure should point.
NONWIN='now_ns _bench_cal_round _bench_calibrate_clock _bench_measure_tick _bench_err_ns bench_clock_overhead_ns bench_clock_recheck bench_start bench_batch_start bench_report'
# Every declared exclusion must still EXIST, or the list is carrying a stale name and the
# derived set is smaller than it looks.
for x in $NONWIN; do
    grep -q "^fn $x(" "$F" || fail "axis B's non-window exclusion '$x' is not a fn in $F any more — re-derive the list rather than leaving a stale entry in it"
done
CLOSERS=$(awk '/^fn /{fn=$0; sub(/^fn /,"",fn); sub(/\(.*/,"",fn)} /now_ns\(\)/{if (fn != "") print fn}' "$F" | sort -u)
WINFNS=''
for fnname in $CLOSERS; do
    skip=0
    for x in $NONWIN; do [ "$fnname" = "$x" ] && skip=1; done
    [ "$skip" -eq 1 ] && continue
    WINFNS="$WINFNS $fnname"
done
nwin=$(echo "$WINFNS" | wc -w)
[ "$nwin" -ge 6 ] || fail "only $nwin derived window-closing fns in $F (expected >= 6: bench_stop, bench_batch_stop, bench_run and the three bench_run_batch* variants) — a timing path has been renamed out of the derivation or deleted"
for fnname in $WINFNS; do
    body=$(scan "$F" "$fnname")
    [ -n "$body" ] || fail "could not locate fn $fnname in $F"
    echo "$body" | grep -q '_bench_record(' || fail "fn $fnname closes a timing window without booking it through _bench_record"
    echo "$body" | grep -q 'load64(b + 32)' \
        && fail "fn $fnname touches the min slot directly — that is the per-path duplication _bench_record replaced, and it is how one arithmetic error reached six functions"
done
echo "  derived: $nwin window-closing timing paths, all booking through _bench_record ($(echo $WINFNS))"

# The resolution rule is what stops a row whose windows are shorter than the clock's own
# error from claiming an extreme. ⛔ v6.6.9: it is decided for the ROW at read time from
# the smallest eligible op count, and it must NOT be decided per window from that
# window's own duration — 6.6.5 did that inside `_bench_record`, and on a row whose
# typical window is under the bar it admitted only the windows something slow had landed
# in (hisab 2026-09-21: min printed ABOVE the mean). This axis used to REQUIRE that test
# there; it now forbids it.
grep -q '^fn _bench_record(b, raw, k, pairs, elig)' "$F" || fail "_bench_record no longer takes the clock-pair count and the eligibility flag — whether a window may claim an extreme must be decided by the CALLER that sized it, before it ran, and a window booked from several clock pairs must net one floor per pair"
scan "$F" _bench_record | grep -qE '_BENCH_RESOLVE|_bench_err_ns\(\)|_bench_resolves\(' \
    && fail "_bench_record decides admission by the window's OWN duration again — on a row of sub-bar windows that selects the perturbed ones and prints min above the mean (hisab 2026-09-21, the 6.6.5-6.6.8 rule)"
scan "$F" bench_min_resolved | grep -q '_BENCH_RESOLVE' || fail "bench_min_resolved no longer applies the resolution rule — a row too short to resolve reports per-op extremes again (the 2026-09-16 defect)"
scan "$F" bench_min_resolved | grep -q '_bench_err_ns()' || fail "bench_min_resolved's bar no longer uses the clock error (floor PLUS tick)"
scan "$F" bench_min_resolved | grep -q 'load64(b + 64)' || fail "bench_min_resolved no longer decides from min_k (the smallest eligible op count per clock pair) — the decision is not by op count any more"
# ⛔ v6.6.9 review: an op in the mean that no eligible window covers is what let a bench_run
# pilot put the mean under the min (139 of 200 rows PRINTED min > avg at n = 200 of a 2 us
# op). A row resolves only when EVERY clock pair of it is inside an eligible window, and
# bench_run books its held pilot / growth chunks together with the next sized chunk.
scan "$F" bench_min_resolved | grep -q 'load64(b + 56) != load64(b + 48)' || fail "bench_min_resolved no longer requires every clock pair of the row to lie in an eligible window — ops in the mean that no extreme covers can put the mean under the min again"
scan "$F" bench_run | grep -q '_bench_record(b, raw + hraw, chunk + hk, 1 + hp, 1)' || fail "bench_run no longer books its held pilot / growth chunks TOGETHER with the next sized chunk — a separate pilot window in the mean is the err/n inversion the first cut of 6.6.9 shipped"
scan "$F" _bench_chunk_for | grep -q '_BENCH_MARGIN' || fail "_bench_chunk_for no longer sizes for a MARGIN over the bar — chunks land ON it and half fall under"
grep -q 'bench_clock_overhead_ns() + _bench_clock_tick' "$F" || fail "_bench_err_ns is no longer floor + tick — floor-only error sizes for 0 on a coarse counter (cass)"
# v6.6.5 review: 0 IS still reachable, in exactly one case — an op at or under one clock
# read — and the fix for that is to NAME it, not to invent a number. The predicate and the
# words in the report line are the contract; axis 0 leg (g) of the tcyr and mutant (10)
# below check the behaviour.
grep -q '^fn bench_sub_floor(' "$F" || fail "bench_sub_floor() is gone — the one case where a row legitimately reports 0 (every window at or under one clock read) would be indistinguishable from the 2026-09-16 defect again"
scan "$F" _bench_report_ps | grep -q 'SUB-FLOOR' || fail "the report's supplementary line no longer says SUB-FLOOR — a reader seeing 0 has nothing telling them it means 'below the instrument' rather than the filed bug"
# The tick spin must stay bounded by a DERIVED read budget. The literal 100,000,000 that
# stood here was ~9 minutes on this box's 1.4us reads, x4 rounds, on a clock that stopped.
grep -q '^fn _bench_tick_cap(' "$F" || fail "_bench_tick_cap() is gone — the tick spin is unbounded or bounded by a hardcoded iteration count again"
scan "$F" _bench_measure_tick | grep -q 'guard < cap' || fail "_bench_measure_tick no longer bounds its spin by the derived cap"
scan "$F" _bench_measure_tick | grep -q 'b = a + 1' \
    && fail "_bench_measure_tick fabricates a 1ns tick again — the most broken possible clock would report the smallest possible error, and every window would 'resolve'"
# The book must keep the RAW total and net it at READ time; a per-window clamp biases
# the mean upward and freezes rows against a later floor correction.
scan "$F" bench_total_ns | grep -q 'bench_clock_overhead_ns()' || fail "bench_total_ns no longer nets the floor at read time — a re-measured floor could not correct rows already accumulated"

# `bench_run` must not be back to one clock pair per iteration.
scan "$F" bench_run | grep -q '_bench_chunk_for(' || fail "bench_run no longer sizes its own chunks — it is back to a clock pair per iteration, the shape that floored all 18 benches"

# ── C. provenance ships with the numbers ────────────────────────────
grep -q '^fn bench_report_clock()' "$F" || fail "bench_report_clock() is gone — reports would stop carrying the floor they were measured against"
scan "$F" bench_report | grep -q 'bench_report_clock()' || fail "bench_report no longer emits the measured floor; a wrong floor becomes invisible again"
# It must stay invisible to the history recorder, which selects on `*": "*" avg"*`.
scan "$F" bench_report_clock | grep -q ' avg' \
    && fail "bench_report_clock's line contains ' avg' — scripts/bench-history.sh would record it as a benchmark row"
[ -f docs/development/benchmark-regimes.md ] || fail "docs/development/benchmark-regimes.md missing — the pre-v6.5.19 recorded rows have no provenance"
grep -q 'benchmark-regimes.md' scripts/bench-history.sh || fail "scripts/bench-history.sh no longer points BENCHMARKS.md at the regime ledger"

# ── D. build and run: measure the BEHAVIOUR, not the text ────────────
# ⛔ THIS AXIS WAS VACUOUS FOR THE VERY DEFECT IT SHIPPED WITH. Until v6.5.19 it built a
# probe, greped that the report contained "timer floor" and "noop: ", and stopped —
# which a `_bench_chunk_for` forced to `return 1`, i.e. LITERALLY the pre-6.5.19
# one-clock-pair-per-iteration bug that floored all 18 benches, passes with rc=0.
# Measured, not supposed: the mutation was applied to a copy of the tree and this gate
# printed PASS. Axis B is no better on its own — it greps that `bench_run` still
# CONTAINS the string `_bench_chunk_for(`, and calling a function that returns 1 keeps
# the string.
#
# What cannot be faked is the COST OF MEASURING. Per-iteration timing performs 2n clock
# reads for n iterations; chunked timing performs a few dozen. The probe therefore COUNTS
# the windows `bench_run` consumed — one clock PAIR each — and separately refuses a
# reported average that still has a whole clock read in it. Exit codes are distinct so a
# failure says which property broke.
#
# ⛔ IT USED TO TIME THAT INSTEAD OF COUNTING IT, AND THE TIMED FORM WAS HOST-SPEED
# DEPENDENT. The check was `wall >= n * fl / 2`; divide through by n and it demands that
# the benchmarked op cost less than half a clock read. Here a read is ~1,330 ns and a
# no-op ~3 ns, so it passed by 400×; the identical assertion in
# tests/tcyr/crossos/bench_timer_floor.tcyr was RED 6 runs of 6 on ecb, where v6.6.5's own
# move to `mach_continuous_time` took a read down to 5 ns against a 2.698 ns op. The bar
# and the measurement both being host quantities is what disguises it. `bench_windows(b)`
# states the same property as a count: 3 windows here, 97 on ecb, 5 on a modelled 15 ms
# counter, and exactly n if the chunking is reverted — which is what D2 below proves it
# still catches. CHANGELOG [6.6.5].
cat > "$TMP/p.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/fnptr.cyr"
include "lib/bench.cyr"
var _s = 0;
fn op(): i64 { _s = _s + 1; return 0; }
fn main(): i64 {
    var fl = bench_clock_overhead_ns();
    var n = 50000;
    var b = bench_new("noop");
    bench_run(b, &op, n);
    bench_report(b);
    # No measurable floor on this clock — the cost assertions below would be
    # meaningless rather than green. Distinct code so the gate can say so.
    if (fl <= 0) { return 3; }
    # 2n clock reads vs a few dozen, COUNTED: one window is one clock pair, so this is
    # the read count with no wall clock in it. Per-iteration timing spends n windows.
    if (bench_windows(b) * 20 >= n) { return 4; }
    # A sub-floor op must not report a whole clock read: that is the floor still being
    # inside the number, which is the other half of the same defect.
    if (bench_avg_ns(b) >= fl) { return 5; }
    # fp is still called exactly n times — chunking changes the windows, not the work.
    if (bench_iterations(b) != n) { return 6; }
    return 0;
}
var rc = main();
syscall(60, rc);
EOF
cp "$TMP/p.cyr" "$TMP/probe.cyr"
"$CC" < "$TMP/probe.cyr" > "$TMP/p" 2> "$TMP/p.err" || fail "probe build"
chmod +x "$TMP/p"
prc=0
"$TMP/p" > "$TMP/out" 2> "$TMP/run.err" || prc=$?
case "$prc" in
  0) : ;;
  3) fail "the probe measured a floor of 0 — bench_clock_overhead_ns() is not calibrating on this host, so nothing below it can be trusted" ;;
  4) fail "bench_run spent close to one clock PAIR PER ITERATION measuring a no-op — it is back to the pre-v6.5.19 shape that put all 18 benches on a ~2-clock-read floor" ;;
  5) fail "bench_run reported a no-op as costing a whole clock read or more — the measured floor is not being subtracted" ;;
  6) fail "bench_run did not call the function exactly n times — chunking must change the windows, not the work" ;;
  *) cat "$TMP/out"; fail "probe run exited $prc" ;;
esac
grep -q 'timer floor' "$TMP/out" || { cat "$TMP/out"; fail "bench_report printed no timer-floor line"; }
grep -q 'noop: ' "$TMP/out" || { cat "$TMP/out"; fail "bench_report printed no result row"; }
# The floor line must not look like a benchmark row to the recorder.
if grep 'timer floor' "$TMP/out" | grep -q ' avg'; then
    fail "the timer-floor line would be recorded as a benchmark row by scripts/bench-history.sh"
fi

# ── D2. the axis proves its own sensitivity, every run ───────────────
# Same probe, against a COPY of the stdlib whose `_bench_chunk_for` returns 1 — the
# exact pre-v6.5.19 defect. It must FAIL. A behavioural axis that has quietly stopped
# being able to observe the behaviour is the thing this whole gate exists to prevent,
# and this one demonstrably was one.
mkdir -p "$TMP/mut/lib" || exit 2
cp lib/*.cyr "$TMP/mut/lib/" || exit 2
awk '
/^fn _bench_chunk_for\(per_ps, err, pairs\): i64 \{$/ { print; print "    return 1;"; skip = 1; next }
skip == 1 && /^\}$/ { print; skip = 0; next }
skip == 1 { next }
{ print }
' lib/bench.cyr > "$TMP/mut/lib/bench.cyr"
if cmp -s lib/bench.cyr "$TMP/mut/lib/bench.cyr"; then
    fail "the chunk-1 mutation is a no-op — _bench_chunk_for's signature changed (v6.6.9 made it (per_ps, err, pairs)), so axis D2 proves nothing and axis D could be vacuous again without anyone noticing"
fi
grep -q '^    return 1;$' "$TMP/mut/lib/bench.cyr" || fail "the chunk-1 mutant does not contain the forced return — the awk no longer matches lib/bench.cyr"
cp "$TMP/probe.cyr" "$TMP/mut/probe.cyr"
( cd "$TMP/mut" && "$CC" < probe.cyr > mut.bin 2> mut.err ) || fail "probe build against the chunk-1 stdlib"
chmod +x "$TMP/mut/mut.bin"
# `|| mrc=$?`, not a bare call: this mutant is EXPECTED to exit nonzero, and the bare
# form aborts the gate under `bash -eo pipefail` before the assertion below runs.
mrc=0
"$TMP/mut/mut.bin" > /dev/null 2>&1 || mrc=$?
[ "$mrc" != "0" ] || fail "the probe PASSED against a bench_run pinned to one iteration per clock pair — axis D cannot see the defect this release fixed (VACUOUS, which is exactly what it was before v6.5.19)"

# ── D2b. the runtime test's RETRIED rows still see a deterministic defect, every run ──
# tests/tcyr/crossos/bench_timer_floor.tcyr's three live comparisons (its axes 1, 2 and 4)
# re-measure both sides for up to 5 rounds and fail only when every round disagrees (6.7.16:
# 6 of 24 runs RED 24-way on a correct tree, the load alone). A retry must never pass a
# regression that is not noise, so the tcyr itself is built against two broken stdlib copies
# here and each row it guards must be RED after round 5 of 5:
#   MA  the pre-6.5.19 shape — `_bench_chunk_for` returns 1 (a clock pair per iteration) and
#       `_bench_calibrate_clock` returns 0 (nothing netted): axis 1 (the floor vs an independent
#       measurement, 0 against ~1,400 ns here) and axis 2 (the 256x row, 1,442 ns against 5)
#   MB  `bench_run` books each window as ONE op — a slow op reported per window: axis 4
#       (~1,050,000 ns against ~52,000), a window 16 ops at least. The clock sizes a window, and on a tsc clock
#       it was 3 ops: 3.06-3.26x the true time against the row's 3x band, so one low window in five rounds read as
#       agreement and the gate was RED on a correct tree (6.8.2). 16 ops are 16x on any clock.
# Measured at the commit: MA exits 71 in 3.4 s, MB 27 in 0.6 s, the rows RED on every run.
# The axis's own mutants (the tcyr edited, the gate run): `_btf_retry` answering 1 after its
# last round -> RED "mutant A left '…agrees with an independent measurement' GREEN";
# `_BTF_ROUNDS = 1` -> RED "mutant A never reached round 5 of 5"; mutant B's window left to the
# clock -> RED "reads within 4x of the true value" (on a tsc clock). CHANGELOG [6.7.16] [6.8.2]
BTF=tests/tcyr/crossos/bench_timer_floor.tcyr
[ -f "$BTF" ] || fail "$BTF is gone — axis D2b has nothing to prove"
for m in A B; do
    mkdir -p "$TMP/btf$m/lib" || exit 2
    cp lib/*.cyr "$TMP/btf$m/lib/" || exit 2
    cp "$BTF" "$TMP/btf$m/t.tcyr" || exit 2
done
awk '
/^fn _bench_chunk_for\(per_ps, err, pairs\): i64 \{$/ { print; print "    return 1;"; skip = 1; next }
skip == 1 && /^\}$/ { print; skip = 0; next }
skip == 1 { next }
/^fn _bench_calibrate_clock\(\): i64 \{$/ { cal = 1 }
cal == 1 && /^    return best;$/ { print "    return 0;"; cal = 0; next }
{ print }
' lib/bench.cyr > "$TMP/btfA/lib/bench.cyr"
grep -q '^    return 0;$' "$TMP/btfA/lib/bench.cyr" && grep -q '^    return 1;$' "$TMP/btfA/lib/bench.cyr" \
    || fail "axis D2b's mutant A lacks a forced return — the awk no longer matches _bench_chunk_for / _bench_calibrate_clock in lib/bench.cyr"
_d2b_site='            _bench_record(b, raw + hraw, chunk + hk, 1 + hp, 1);'
grep -qxF "$_d2b_site" lib/bench.cyr || fail "axis D2b's mutant B anchor (bench_run's sized-chunk _bench_record) is gone from lib/bench.cyr — re-derive it"
_d2b_size='        var nxt = _bench_chunk_for(ps, _bench_err_ns(), 1 + hp);'
grep -qxF "$_d2b_size" lib/bench.cyr || fail "axis D2b's mutant B anchor (bench_run's window size) is gone from lib/bench.cyr — re-derive it"
awk -v site="$_d2b_site" -v size="$_d2b_size" '
$0 == site { print "            _bench_record(b, raw + hraw, 1, 1 + hp, 1);"; next }
{ print }
$0 == size { print "        if (nxt > 0 && nxt < 16) { nxt = 16; }" }
' lib/bench.cyr > "$TMP/btfB/lib/bench.cyr"
[ "$(diff lib/bench.cyr "$TMP/btfB/lib/bench.cyr" | grep -c '^>' || true)" = 2 ] || fail "axis D2b's mutant B is not its two lines"
for m in A B; do
    ( cd "$TMP/btf$m" && "$CC" < t.tcyr > t.bin 2> t.err ) || fail "axis D2b: $BTF does not build against mutant $m's stdlib"
    chmod +x "$TMP/btf$m/t.bin"
    brc=0
    ( cd "$TMP/btf$m" && ./t.bin < /dev/null > t.out 2>&1 ) || brc=$?
    [ "$brc" != 0 ] || fail "axis D2b: $BTF PASSED against mutant $m's stdlib — its retried rows let a deterministic defect through"
done
_d2b_row() {
    grep -qF "retry: $2 disagreed on round 5 of 5" "$TMP/btf$1/t.out" \
        || fail "axis D2b: mutant $1 never reached round 5 of 5 of '$2' — the retry stopped early, or the row stopped retrying"
    # every round's two numbers stand clear of the row's 3x band, or the mutant is a coin toss on this clock
    awk -v row="retry: $2 disagreed on round " 'index($0, row) { n++; sub(/.*\(/, ""); a = $1 + 0; b = $4 + 0
            if (a > b) { t = a; a = b; b = t }
            if (b < a * 4) low = 1 } END { exit (n == 5 && !low) ? 0 : 1 }' "$TMP/btf$1/t.out" \
        || fail "axis D2b: mutant $1 reads within 4x of the true value on '$2' (the row's band is 3x): it is no deterministic defect on this clock: $(grep -F "retry: $2" "$TMP/btf$1/t.out" | head -1)"
    grep -qF "FAIL: $3" "$TMP/btf$1/t.out" \
        || fail "axis D2b: mutant $1 left '$3' GREEN — a retry hid a deterministic defect"
}
_d2b_row A "the floor vs an independent measurement" "bench_clock_overhead_ns() agrees with an independent measurement"
_d2b_row A "bench_run vs the batched path (a sub-floor op)" "bench_run does not report MORE than the batched path for a sub-floor op"
_d2b_row B "bench_run vs an independently timed slow op" "bench_run matches an independently timed slow op"
echo "  D2b: $BTF's three retried rows RED after round 5 of 5 on both deterministic mutants (MA: per-iteration, nothing netted; MB: per-window booking)"

# ── D3. the resolution rule, proved by a SCRIPTED clock, and by mutants ──
# ⭐ WHY A SCRIPTED CLOCK AND NOT A MEASUREMENT. The defect fixed in v6.6.5 is a
# STATISTICS defect: a mean floor subtracted from a quantity whose minimum is reported.
# tests/tcyr/crossos/bench_timer_floor.tcyr's own header records two previous attempts to
# gate this file with live timing statistics — one unsatisfiable by construction, one
# flaky enough to pass two runs in three — and the axis that survived them both had
# written the defect down as "not a defect". A host-jitter statistic cannot discriminate
# a bias of the same order as its noise, at any threshold.
#
# `lib/bench.cyr`'s `_bench_clock_fp` seam makes `now_ns()` return scripted virtual time,
# so the probe below states a per-read cost, a jitter, an op and a tick, and every
# expected value is CLOSED FORM from those four numbers — computed from the script, never
# read back from the library. It is identical on every host at any load.
#
# The probe is deliberately NOT the tcyr: two independent statements of the same
# expectations, so a mistake in one is visible against the other. The exit code says which
# property broke.
cat > "$TMP/sc.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/fnptr.cyr"
include "lib/bench.cyr"

var _sc_t = 1000000000000;
var _sc_step = 1000;
var _sc_q0 = 0;
var _sc_q1 = 0;
var _sc_qn = 0;
var _sc_qi = 0;
var _sc_quant = 0;
var _sc_switch_at = 0;
var _sc_step_after = 0;
var _op_ns = 0;

fn _sc_clock(): i64 {
    var s = _sc_step;
    if (_sc_switch_at > 0 && _sc_t >= _sc_switch_at) { s = _sc_step_after; }
    if (_sc_qi < _sc_qn) {
        if (_sc_qi == 0) { s = _sc_q0; } else { s = _sc_q1; }
        _sc_qi = _sc_qi + 1;
    }
    _sc_t = _sc_t + s;
    if (_sc_quant > 0) { return (_sc_t / _sc_quant) * _sc_quant; }
    return _sc_t;
}
fn _sc_reset(step): i64 {
    _bench_clock_fp = &_sc_clock;
    _sc_step = step;
    _sc_qn = 0; _sc_qi = 0; _sc_quant = 0; _sc_switch_at = 0;
    _bench_clock_ns = 0 - 1;
    _bench_floor_shown = 1;
    return bench_clock_overhead_ns();
}
fn _sc_queue2(a, b): i64 { _sc_q0 = a; _sc_q1 = b; _sc_qn = 2; _sc_qi = 0; return 0; }
fn _sc_advance(ns): i64 { _sc_t = _sc_t + ns; return 0; }
fn _sc_op(): i64 { _sc_t = _sc_t + _op_ns; return 0; }
var _sp_every = 0;
var _sp_ns = 0;
var _sp_calls = 0;
fn _sc_spike_op(): i64 {
    _sc_t = _sc_t + _op_ns;
    _sp_calls = _sp_calls + 1;
    if (_sp_calls >= _sp_every) { _sp_calls = 0; _sc_t = _sc_t + _sp_ns; }
    return 0;
}
var _ph_calls = 0;
fn _sc_phase_op(): i64 {
    if (_ph_calls < 533350) {
        _sc_t = _sc_t + 3;
    } else {
        if (_ph_calls >= 800017) { _sc_t = _sc_t + 10; }
    }
    _ph_calls = _ph_calls + 1;
    return 0;
}
fn _sc_window(b, op, c): i64 {
    bench_start(b);
    _sc_advance(op);
    _sc_queue2(c, c);
    bench_stop(b);
    _sc_qn = 0;
    return 0;
}

fn main(): i64 {
    alloc_init();
    # (1) a 250ns op, one per window, on a 1000ns clock jittering 400/1600: the filed
    #     shape. Net windows -350 and +850. Nothing resolves, so min reports the mean.
    _sc_reset(1000);
    var b = bench_new("j");
    var i = 0;
    while (i < 50) {
        _sc_window(b, 250, 400);
        _sc_window(b, 250, 1600);
        i = i + 1;
    }
    if (bench_min_ps(b) != 250000) { return 21; }
    if (bench_avg_ps(b) != 250000) { return 22; }
    #     Every bench_stop window is eligible: the caller chose its size (one op).
    if (bench_windows_eligible(b) != 100) { return 33; }
    # (2) 1000-op windows of 250.5ns: these resolve, and the arithmetic is sub-ns.
    _sc_reset(1000);
    var c = bench_new("r");
    i = 0;
    while (i < 10) {
        bench_batch_start(c);
        _sc_advance(250500);
        _sc_queue2(400, 400);
        bench_batch_stop(c, 1000);
        _sc_qn = 0;
        bench_batch_start(c);
        _sc_advance(250500);
        _sc_queue2(1600, 1600);
        bench_batch_stop(c, 1000);
        _sc_qn = 0;
        i = i + 1;
    }
    if (bench_min_ps(c) != 249900) { return 23; }
    if (bench_avg_ns(c) != 251) { return 24; }
    # (3) a floor calibrated in a slow moment is re-measured, and rows already booked are
    #     corrected by it.
    _sc_reset(3861);
    _sc_step = 733;
    var d = bench_new("s");
    i = 0;
    while (i < 20) { _sc_window(d, 5000, 733); i = i + 1; }
    _sc_advance(2000000000);
    _bench_floor_shown = 0;
    bench_report(d);
    if (bench_clock_overhead_ns() != 733) { return 25; }
    if (bench_avg_ps(d) != 5000000) { return 25; }
    # (4) a HIGHER re-measurement is reported and declined.
    _sc_reset(733);
    _sc_step = 3861;
    _sc_advance(2000000000);
    bench_report(d);
    if (bench_clock_overhead_ns() != 733) { return 26; }
    # (5) calibration repeats until two rounds agree.
    _bench_clock_fp = &_sc_clock;
    _sc_qn = 0; _sc_quant = 0;
    _sc_step = 3861;
    _sc_switch_at = _sc_t + 45000000;
    _sc_step_after = 733;
    _bench_clock_ns = 0 - 1;
    if (bench_clock_overhead_ns() != 733) { return 27; }
    _sc_switch_at = 0;
    # (6) bench_run's eligibility, held pilot and absorbed remainder (v6.6.9). err 2,000
    #     ns, bar 200,000 ns, MARGIN 4, and a chunk booked with p clock pairs is sized for
    #     p x err: 800,000 x p / 3 + 1 ops of the 3 ns op. Cheap pilot (closing read 0):
    #     0 ps, so it is HELD and the next chunk grows to 256 (held too); that reads 3 ns
    #     and sizes 800,001 for three pairs. Booked: (16+256+800,001 | 3 pairs) | 266,667 |
    #     266,667 | 266,677 (absorbing 10). The first window carries the cheap pilot:
    #     (48 + 1,768 + 2,401,003 - 3,000) / 800,273 = 2,998 ps = min; max 3,000; mean
    #     (2,402,819 + 2 x 801,001 + 801,031 - 6,000) / 1,600,284 = 2,999 ps, between them.
    _sc_reset(1000);
    _op_ns = 3;
    var e = bench_new("p");
    _sc_queue2(1000, 0);
    bench_run(e, &_sc_op, 1600284);
    if (bench_iterations(e) != 1600284) { return 29; }
    if (bench_windows(e) != 6) { return 29; }
    if (bench_windows_eligible(e) != 6) { return 29; }
    if (bench_min_resolved(e) != 1) { return 29; }
    if (bench_min_ps(e) != 2998) { return 29; }
    if (bench_max_ps(e) != 3000) { return 29; }
    if (bench_avg_ps(e) != 2999) { return 29; }
    #     Cold pilot, inside the margin (closing read 1,048): it reads 6 ns/op and sizes
    #     266,667 ops for two pairs — 2x the bar per pair, not 4x. Still resolves:
    #     (16+266,667 | 2) | 266,667 | 266,667, min = max = avg = 3,000.
    _sc_reset(1000);
    var e2 = bench_new("q");
    _sc_queue2(1000, 1048);
    bench_run(e2, &_sc_op, 800017);
    if (bench_windows(e2) != 4) { return 29; }
    if (bench_windows_eligible(e2) != 4) { return 29; }
    if (bench_min_resolved(e2) != 1) { return 29; }
    if (bench_min_ps(e2) != 3000) { return 29; }
    if (bench_avg_ps(e2) != 3000) { return 29; }
    # (7) a 15ms counter: windows are sized by the TICK, not by a 0 floor.
    _bench_clock_fp = &_sc_clock;
    _sc_qn = 0; _sc_switch_at = 0;
    _sc_step = 50;
    _sc_quant = 15000000;
    _bench_clock_ns = 0 - 1;
    if (bench_clock_overhead_ns() != 0) { return 28; }
    if (bench_clock_tick_ns() != 15000000) { return 28; }
    _op_ns = 2000;
    var f = bench_new("c");
    bench_run(f, &_sc_op, 4000000);
    if (bench_min_resolved(f) != 1) { return 28; }
    if (bench_windows_eligible(f) < 1) { return 28; }
    if (bench_min_ps(f) < 1960000) { return 28; }
    if (bench_min_ps(f) > 2040000) { return 28; }
    # (8) THE ONE CASE THAT MAY REPORT 0, and it must be FLAGGED rather than silent. An op
    #     at or under one clock read leaves raw_total <= windows*floor, the netted total
    #     clamps, and mean/min/max are 0 with it. The 6.6.5 header claimed "never 0 for
    #     real work" and review disproved it; 0 stays (reporting the raw mean would report
    #     the clock) and `bench_sub_floor` names it. The 250ns control on the SAME script
    #     must NOT be flagged, so "always 1" and "always 0" both fail here.
    _sc_reset(1000);
    var g = bench_new("s");
    i = 0;
    while (i < 100) { _sc_window(g, 0, 1000); i = i + 1; }
    if (bench_total_ns(g) != 0) { return 30; }
    if (bench_avg_ps(g) != 0) { return 30; }
    if (bench_min_ps(g) != 0) { return 30; }
    if (bench_sub_floor(g) != 1) { return 30; }
    var h = bench_new("t");
    i = 0;
    while (i < 50) {
        _sc_window(h, 250, 400);
        _sc_window(h, 250, 1600);
        i = i + 1;
    }
    if (bench_sub_floor(h) != 0) { return 30; }
    if (bench_min_ps(h) != 250000) { return 30; }
    # (9) THE FILED SHAPE (hisab 2026-09-21). A fixed batch whose plain window is 1/4 of
    #     the 200 us bar (10,000 x 5 ns), with a 400 us spike in every third window. The
    #     6.6.5 rule admitted only the spiked windows: min 45,000 ps over a 18,333 mean.
    #     The row's smallest window at the MEAN cost is 183 us < 200 us: unresolved.
    _sc_reset(1000);
    _op_ns = 5;
    _sp_every = 30000;
    _sp_ns = 400000;
    _sp_calls = 0;
    var s9 = bench_new("k");
    bench_run_batch(s9, &_sc_spike_op, 10000, 300);
    if (bench_windows_eligible(s9) != 300) { return 31; }
    if (bench_avg_ps(s9) != 18333) { return 31; }
    if (bench_min_resolved(s9) != 0) { return 31; }
    if (bench_min_ps(s9) != 18333) { return 31; }
    if (bench_min_ps(s9) > bench_avg_ps(s9)) { return 31; }
    if (bench_max_ps(s9) != 18333) { return 31; }
    # (10) THE RESOLVED MIRROR: 1,000-op windows of 0.9 and 1.3 x the bar. The row
    #     resolves (1,000 x 220 ns = 220 us) and min comes from the 0.9 windows — the
    #     6.6.5 rule dropped them and read 260,000 ps, above the 220,000 mean.
    _sc_reset(1000);
    var s10 = bench_new("m");
    i = 0;
    while (i < 10) {
        bench_batch_start(s10); _sc_advance(180000); bench_batch_stop(s10, 1000);
        bench_batch_start(s10); _sc_advance(260000); bench_batch_stop(s10, 1000);
        i = i + 1;
    }
    if (bench_min_resolved(s10) != 1) { return 32; }
    if (bench_min_ps(s10) != 180000) { return 32; }
    if (bench_max_ps(s10) != 260000) { return 32; }
    if (bench_avg_ps(s10) != 220000) { return 32; }
    # (11) A SMALL-n bench_run ROW (review of the first cut of 6.6.9). A 2 us op, n = 300,
    #     cheap pilot: the pilot plus one absorbing chunk. Kept as separate windows, the
    #     pilot's clock error sat in the mean and never in the min — mean 1,996,666 under a
    #     min of 2,000,000 (live: 139 of 200 rows PRINTED min > avg at n = 200 here). Now
    #     one window of two pairs: (32,000 + 569,000 - 2,000) / 300 = 1,996,666 = min =
    #     max = avg; 150 ops per pair x 1.997 us clears the bar. At n = 200 it is 100 per
    #     pair, 199.5 us, UNDER the bar: that row reports the mean.
    _sc_reset(1000);
    _op_ns = 2000;
    var s11 = bench_new("n");
    _sc_queue2(1000, 0);
    bench_run(s11, &_sc_op, 300);
    if (bench_windows(s11) != 2) { return 34; }
    if (bench_windows_eligible(s11) != 2) { return 34; }
    if (bench_min_resolved(s11) != 1) { return 34; }
    if (bench_avg_ps(s11) != 1996666) { return 34; }
    if (bench_min_ps(s11) != 1996666) { return 34; }
    _sc_reset(1000);
    var s11b = bench_new("o");
    _sc_queue2(1000, 0);
    bench_run(s11b, &_sc_op, 200);
    if (bench_min_resolved(s11b) != 0) { return 34; }
    if (bench_min_ps(s11b) != 1995000) { return 34; }
    # (12) A ROW ENDING ON A HELD GROWTH CHUNK DOES NOT RESOLVE. The op costs 3 ns for
    #     533,350 calls, 0 for 266,667, then 10 ns. The 0-ps sized chunk sends the last
    #     chunk down the growth path; it is held and booked ineligible at the end:
    #     (16+533,334 | 2) | 266,667 (0 ps) | 266,667 held. Its 2.67 ms are in the 3,999 ps
    #     mean and in no extreme; resolving would print max 3,000 under that mean.
    _sc_reset(1000);
    _ph_calls = 0;
    var s12 = bench_new("h");
    bench_run(s12, &_sc_phase_op, 1066684);
    if (bench_windows(s12) != 4) { return 35; }
    if (bench_windows_eligible(s12) != 3) { return 35; }
    if (bench_avg_ps(s12) != 3999) { return 35; }
    if (bench_min_resolved(s12) != 0) { return 35; }
    if (bench_max_ps(s12) != 3999) { return 35; }
    _bench_clock_fp = 0;
    return 0;
}
var rc = main();
syscall(60, rc);
EOF
"$CC" < "$TMP/sc.cyr" > "$TMP/sc" 2> "$TMP/sc.err" || { cat "$TMP/sc.err"; fail "scripted-clock probe build"; }
[ -s "$TMP/sc" ] || fail "the scripted-clock probe compiled to an EMPTY binary — an empty file runs with exit 0, so every mutant below would look killed and the baseline would look green"
chmod +x "$TMP/sc"
src=0
"$TMP/sc" > "$TMP/sc.out" 2>&1 || src=$?
case "$src" in
  0)  : ;;
  21) fail "scripted: a 250ns op timed one-per-window does not report min=250ns — a window shorter than the clock's own error is claiming a per-op minimum again (this is the 2026-09-16 filing verbatim)" ;;
  22) fail "scripted: the mean of the same windows is not exact — a per-window clamp at 0 is biasing it upward again" ;;
  23) fail "scripted: a resolved window's min is not exact to the picosecond" ;;
  24) fail "scripted: 250.5ps-per-op does not round HALF UP to 251ns — per-op values are truncating again" ;;
  25) fail "scripted: a floor calibrated in a slow moment is not re-measured, or rows already booked are not re-netted by the correction" ;;
  26) fail "scripted: a HIGHER re-measured floor was ADOPTED — over-subtraction is exactly what makes rows read 0" ;;
  27) fail "scripted: calibration stopped at one round, so a slow moment becomes the whole process's floor" ;;
  28) fail "scripted: on a 15ms counter the windows are not sized by the tick — floor-only sizing is back, which is what made cass thrash between 1 and 4096 iterations per window" ;;
  29) fail "scripted: bench_run's eligibility or chunking is wrong — the pilot or a growth chunk set min/max on its own (what made bench_run(noop, 1e5) report min=0 in 91 of 200 runs) or was not booked with the next sized chunk, the remainder was not absorbed, or chunks are not sized for 4x the bar per clock pair" ;;
  31) fail "scripted: a fixed batch whose plain windows are under the bar, with a spike in every third window, reports a per-op min other than the mean — the extremes are being taken over the PERTURBED windows (hisab 2026-09-21: min printed above avg)" ;;
  32) fail "scripted: a batch row whose windows straddle the bar (0.9 / 1.3) does not resolve with min from the short windows — admission is being decided per window by its own duration again" ;;
  33) fail "scripted: bench_stop windows are not eligible — a one-op-per-window row can never report an extreme, however long its op" ;;
  34) fail "scripted: a small-n bench_run row (pilot + one chunk) reports a min other than its mean, or resolves at 100 ops per clock pair — the pilot is a separate window in the mean again, or min_k is not counted per clock pair (review of the first cut of 6.6.9: 139 of 200 rows printed min > avg)" ;;
  35) fail "scripted: a bench_run row that ENDS holding an ineligible growth chunk resolved — ops in the mean that no eligible window covers put max under the mean" ;;
  30) fail "scripted: the sub-floor case is wrong — either an op at or under one clock read is no longer reported as 0-with-bench_sub_floor()==1, or a 250ns op on the same clock is being flagged sub-floor (0 is legitimate ONLY there, and it must be named)" ;;
  *)  cat "$TMP/sc.out"; fail "scripted-clock probe exited $src" ;;
esac

# Twenty-three mutants, applied to COPIES of lib/bench.cyr. Each must be a real edit (cmp) and
# each must turn the probe RED. The gate re-proves its own sensitivity on every run —
# axis D was demonstrably vacuous for the defect it shipped with, so "this axis can still
# see it" is not something to take on trust.
nmut=0
run_mut() {
    mname=$1; mold=$2; mnew=$3
    md="$TMP/mut3/$mname"
    mkdir -p "$md/lib" || exit 2
    cp lib/*.cyr "$md/lib/" || exit 2
    awk -v old="$mold" -v new="$mnew" \
        'BEGIN{n=0} $0==old {print new; n++; next} {print} END{ if (n!=1) exit 9 }' \
        lib/bench.cyr > "$md/lib/bench.cyr" \
        || fail "mutant $mname: its anchor line no longer appears EXACTLY once in lib/bench.cyr, so this mutant is not being applied and the axis is silently weaker"
    if cmp -s lib/bench.cyr "$md/lib/bench.cyr"; then
        fail "mutant $mname is a no-op — it proves nothing"
    fi
    cp "$TMP/sc.cyr" "$md/p.cyr"
    # ⛔ A MUTANT THAT DOES NOT COMPILE PROVES NOTHING, AND USED TO BE COUNTED AS KILLED.
    # Through the first cut of this axis a build failure incremented the kill count and
    # returned, so "9/9 mutants killed" could include a mutant that only demonstrated a
    # syntax error — the probe never ran and the axis was that much weaker, silently.
    # (Latent when found: all nine did build.) Now it is a loud FAIL. Same for an empty
    # binary: an empty file executes with exit 0, which would read as a SURVIVING mutant
    # here and produce a confusing failure instead of an accurate one.
    # ⚠ Every invocation below is written `rc=0; cmd || rc=$?` rather than `cmd; rc=$?`:
    # the mutant run is EXPECTED to fail, and the bare form aborts the whole gate under
    # `bash -eo pipefail` before the bookkeeping runs (measured: exit 4). CHANGELOG [6.6.5].
    mbrc=0
    ( cd "$md" && "$CC" < p.cyr > m.bin 2> m.err ) || mbrc=$?
    if [ "$mbrc" != "0" ]; then
        cat "$md/m.err" 2>/dev/null || true
        fail "mutant $mname does not COMPILE — it proves nothing about the axis, and counting it as killed is how a mutation ledger inflates itself"
    fi
    [ -s "$md/m.bin" ] || fail "mutant $mname compiled to an EMPTY binary — an empty file runs with exit 0, so it would be scored as a survivor rather than as the broken build it is"
    chmod +x "$md/m.bin"
    mrc2=0
    ( cd "$md" && ./m.bin > m.out 2>&1 ) || mrc2=$?
    # BTF_MUT_LOG=1 prints which probe exit killed each mutant (how the ledger is re-derived).
    [ -n "${BTF_MUT_LOG:-}" ] && echo "  mutant $mname -> rc $mrc2"
    [ "$mrc2" != "0" ] || fail "mutant $mname SURVIVED the scripted-clock probe — the axis cannot see that defect, which is what 'vacuous' looks like"
    nmut=$((nmut + 1))
}
# (1) v6.6.9: the 6.6.5 per-window duration test restored on top of eligibility — the
# filed defect itself.
run_mut admission_by_own_duration \
    '    if (elig == 1) {' \
    '    if (elig == 1 && raw - pairs * fl >= _BENCH_RESOLVE * _bench_err_ns()) {'
run_mut per_window_clamp_in_total \
    '    store64(b + 16, load64(b + 16) + raw);' \
    '    var rr = raw;\n    if (rr < fl) { rr = fl; }\n    store64(b + 16, load64(b + 16) + rr);'
run_mut integer_ns_per_op \
    '    var ps = (net / k) * 1000 + ((net % k) * 1000) / k;' \
    '    var ps = (net / k) * 1000;'
run_mut recheck_removed \
    'fn bench_clock_recheck(): i64 {' \
    'fn bench_clock_recheck(): i64 {\n    return 0;'
run_mut recheck_adopts_higher \
    '    _bench_puts("  [clock floor re-measured HIGHER: ");' \
    '    _bench_clock_ns = cur;\n    _bench_puts("  [clock floor re-measured HIGHER: ");'
run_mut single_calibration_round \
    '    var r = 1;' \
    '    var r = 8;'
run_mut err_is_floor_only \
    '    return bench_clock_overhead_ns() + _bench_clock_tick;' \
    '    return bench_clock_overhead_ns();'
run_mut truncating_round \
    '    return (ps + 500) / 1000;' \
    '    return ps / 1000;'
run_mut unresolved_min_is_zero \
    '    if (bench_min_resolved(b) == 1) { return load64(b + 32); }' \
    '    if (bench_min_resolved(b) == 1) { return load64(b + 32); }\n    return 0;'
# (10) v6.6.5 review. `bench_sub_floor` is the NAME on the one case that legitimately
# reports 0; a predicate that always answers 0 would leave that case looking exactly like
# the filed defect. The probe's leg (8) also runs a 250ns control, so the mirror mutant
# ("always 1") is caught by the same exit code.
run_mut sub_floor_never_flagged \
    'fn bench_sub_floor(b): i64 {' \
    'fn bench_sub_floor(b): i64 {\n    return 0;'
# (11-17) v6.6.9 — the row-level rule and bench_run's eligibility, each piece separately.
run_mut row_resolves_on_any_window \
    '    if (bench_avg_ps(b) >= need) { return 1; }' \
    '    return 1;'
run_mut min_k_not_tracked \
    '        if (kp < load64(b + 64)) { store64(b + 64, kp); }' \
    '        # min_k no longer tracked'
run_mut pilot_eligible \
    '    var elig = 0;' \
    '    var elig = 1;'
run_mut sized_chunks_ineligible \
    '        elig = 1;' \
    '        elig = 0;'
run_mut growth_chunks_eligible \
    '        if (nxt == 0) { nxt = chunk * 16; elig = 0; }' \
    '        if (nxt == 0) { nxt = chunk * 16; }'
run_mut tail_not_absorbed \
    '        if (n - done - nxt < nxt) { nxt = n - done; }' \
    '        if (nxt > n - done) { nxt = n - done; }'
run_mut no_margin \
    '    var want = (err * pairs * _BENCH_RESOLVE * _BENCH_MARGIN * 1000) / per_ps + 1;' \
    '    var want = (err * pairs * _BENCH_RESOLVE * 1000) / per_ps + 1;'
# (18-23) v6.6.9 review: the pieces the first rewrite of this gate did not kill, and the
# held-pilot fold that replaced the first cut's "pilot tolerance".
run_mut max_on_any_window \
    '    if (bench_min_resolved(b) == 1) { return load64(b + 40); }' \
    '    if (load64(b + 56) > 0) { return load64(b + 40); }'
run_mut stop_ineligible \
    '    _bench_record(b, raw, 1, 1, 1);' \
    '    _bench_record(b, raw, 1, 1, 0);'
run_mut pilot_not_folded \
    '            _bench_record(b, raw + hraw, chunk + hk, 1 + hp, 1);' \
    '            if (hp > 0) { _bench_record(b, hraw, hk, hp, 0); }\n            _bench_record(b, raw, chunk, 1, 1);'
run_mut trailing_held_resolves \
    '    if (load64(b + 56) != load64(b + 48)) { return 0; }' \
    '    # every-pair-eligible check removed'
run_mut sizing_ignores_held_pairs \
    '        var nxt = _bench_chunk_for(ps, _bench_err_ns(), 1 + hp);' \
    '        var nxt = _bench_chunk_for(ps, _bench_err_ns(), 1);'
run_mut min_k_ignores_pairs \
    '        var kp = k / pairs;' \
    '        var kp = k;'
[ "$nmut" -eq 23 ] || fail "only $nmut of 23 mutants ran"

# ── D4. a CONSUMER's grammar, copied verbatim, not this file's own ───
# ⭐ The row shape is an ecosystem contract: goonj, hisab, mabda, chitra, vani, libro and
# szal parse it. v6.6.5 moves per-op values to picoseconds internally and adds two
# supplementary lines, so the thing to check is not "bench_report still prints something"
# but "goonj can still read it". ROW_RE, TIME_RE and FLOOR_RE below are COPIED from
# goonj/scripts/bench-history.sh (they are EREs there too, matched with bash `=~`; the
# only change here is `grep -E`). The integer-ns check reproduces its `to_ns`, which does
# `$((10#${t%ns}))` and fails outright on a fractional ns.
TIME_RE='[0-9]+\.?[0-9]*(ns|us|ms|s)'
ROW_RE="^[[:space:]]*(.+): ($TIME_RE) avg \(min=($TIME_RE) max=($TIME_RE)\) \[([0-9]+) iters\][[:space:]]*$"
FLOOR_RE="\[timer floor ($TIME_RE) per clock read"

grep -E "$FLOOR_RE" "$TMP/out" >/dev/null || { cat "$TMP/out"; fail "the timer-floor line no longer matches goonj's FLOOR_RE — bench-history.sh would record no floor for any suite"; }
nrows=0
while IFS= read -r line; do
    # goonj's selector, verbatim: anything without ": " + " avg" is not a row.
    case "$line" in *": "*" avg"*) ;; *) continue ;; esac
    echo "$line" | grep -E "$ROW_RE" >/dev/null \
        || { echo "$line"; fail "a bench_report row matches goonj's ' avg' selector but NOT its ROW_RE — every consumer would warn and drop the row, which looks identical to the benchmark having been deleted"; }
    # Integer ns, or goonj's to_ns is a bash syntax error on the row.
    for t in $(echo "$line" | sed 's/.*: //; s/ avg (min=/ /; s/ max=/ /; s/).*//'); do
        case "$t" in
            *ns) echo "$t" | grep -q '\.' && fail "bench_report printed a FRACTIONAL ns ($t) — goonj's to_ns does \$((10#\${t%ns})) and fails outright; sub-nanosecond belongs on the supplementary line, not in the row" ;;
        esac
    done
    nrows=$((nrows + 1))
done < "$TMP/out"
[ "$nrows" -ge 1 ] || { cat "$TMP/out"; fail "no parseable result row in the probe output — axis D4 would be vacuous"; }

# Every line bench_report adds must be invisible to the recorders: it starts with '[' and
# never contains ' avg'. A supplementary line that looked like a row would land in
# bench-history.csv as a fake benchmark.
grep -v -E "$ROW_RE" "$TMP/out" | grep ' avg' \
    && fail "a non-row line in bench_report's output contains ' avg' — scripts/bench-history.sh and goonj both select on that and would record it as a benchmark"
sed 's/^[[:space:]]*//' "$TMP/out" | grep -v -E "$ROW_RE" | grep -v '^\[' | grep -v '^$' \
    && fail "bench_report emitted a line that is neither a result row nor bracketed — the consumer grammars assume every non-row line starts with '['"
# Anti-vacuous for the two checks above: there IS at least one non-row line to classify
# (the floor line, and on a sub-100ns row the picosecond line). Without this, deleting
# every supplementary line would make them pass by having nothing to look at.
nbr=$(sed 's/^[[:space:]]*//' "$TMP/out" | grep -c '^\[')
[ "$nbr" -ge 2 ] || fail "only $nbr bracketed line(s) in the probe output (expected >= 2: the timer-floor line and the per-op picosecond line for a sub-100ns row) — the two grammar checks above would be vacuous"

# ── E. the two clock modules stay SELF-SUFFICIENT for PE ────────────────────────────
#
# ⛔ 6.6.5 review. This bite's first cut routed the Windows clock through
# lib/syscalls_windows.cyr's `sys_qpc_ns()` from BOTH lib/chrono.cyr and lib/bench.cyr.
# chrono.cyr includes only atomic.cyr and bench.cyr includes nothing at all, so a consumer
# whose `[deps] stdlib` names "chrono" (or "bench") without "syscalls" stopped building for
# Windows with `undefined function 'sys_qpc_ns'` — where 6.6.4's `syscall(228)` had built.
# Nothing in-repo saw it: every in-repo consumer pulls lib/syscalls.cyr. The vendoring
# closure cannot rescue it either — it derives its edges from literal `include "lib/X.cyr"`
# lines, and neither file has one. (This comment named `_distlib_union_declared_stdlib`, which
# 6.6.18 removed — P4; the sidecar is compile-verified now.)
# bench spells 0xF038/0xF039 raw. chrono did too until 6.7.22; its clock is now the syscalls leaf's
# sys_clock_monotonic_ns, reached through the include it has carried since 6.6.9, so that include is
# what keeps it self-sufficient. This axis CROSS-BUILDS the two probes for PE rather than grepping
# for the wrapper name, so it also fails if either route stops compiling.
for mod in chrono bench; do
    if [ "$mod" = chrono ]; then
        cat > "$TMP/self_$mod.cyr" <<'EOS'
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/alloc.cyr"
include "lib/chrono.cyr"
fn main(): i64 { if (clock_now_ns() <= 0) { return 1; } return 0; }
EOS
    else
        cat > "$TMP/self_$mod.cyr" <<'EOS'
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/bench.cyr"
fn main(): i64 { var b = bench_new("x"); bench_start(b); var r = bench_stop(b); return 0; }
EOS
    fi
    erc=0
    CYRIUS_TARGET_WIN=1 "$CC" < "$TMP/self_$mod.cyr" > "$TMP/self_$mod.exe" 2> "$TMP/self_$mod.err" || erc=$?
    [ "$erc" -eq 0 ] || { grep -E "^(error|warning: undefined)" "$TMP/self_$mod.err" | head -4 | sed 's/^/    /'
        fail "lib/$mod.cyr is no longer self-sufficient for PE: a consumer declaring only \"$mod\" cannot cross-build for Windows (rc $erc)"; }
    # An empty file "runs" with exit 0, so the size floor is not decoration.
    [ "$(wc -c < "$TMP/self_$mod.exe")" -gt 4096 ] || fail "the PE build of the $mod-only consumer produced a $(wc -c < "$TMP/self_$mod.exe")-byte binary"
    grep -q "undefined function 'sys_" "$TMP/self_$mod.err" \
        && { grep "undefined function 'sys_" "$TMP/self_$mod.err" | head -3 | sed 's/^/    /'
             fail "lib/$mod.cyr references a lib/syscalls*.cyr wrapper the module does not include — spell the route raw, the way its other arms spell syscall(228)"; }
    # ANTI-VACUOUS #1, from the SOURCE rather than the compile: derive the fn the clock's
    # CYRIUS_TARGET_WIN arm actually calls, and require THAT fn to live in this same file
    # and to spell both raw routes. A compile-only check passes over a Windows arm that was
    # simply reverted to GetTickCount64 — measured: mutant M7 (chrono's arm rewritten to
    # `syscall(228, 1, &ts) * 1000000`) still built, and still carried both QueryPerformance
    # imports, because the now-unreachable helper is kept in the binary.
    entry=now_ns; cfile=lib/bench.cyr; afile=lib/bench.cyr
    if [ "$mod" = chrono ]; then
        # chrono's clock is one call down: clock_now_ns -> sys_clock_monotonic_ns (lib/syscalls.cyr)
        # -> sys_qpc_ns (lib/syscalls_windows.cyr), each file included by the one above it (6.7.22).
        grep -q '^include "lib/syscalls.cyr"$' lib/chrono.cyr \
            || fail "lib/chrono.cyr does not include lib/syscalls.cyr, where its clock (sys_clock_monotonic_ns) is defined"
        scan lib/chrono.cyr clock_now_ns | grep -q '^ *return sys_clock_monotonic_ns();$' \
            || fail "lib/chrono.cyr's clock_now_ns is not lib/syscalls.cyr's sys_clock_monotonic_ns — axis E would judge a clock chrono does not read"
        entry=sys_clock_monotonic_ns; cfile=lib/syscalls.cyr; afile=lib/syscalls_windows.cyr
        grep -q "^include \"$afile\"$" "$cfile" || fail "$cfile no longer includes $afile — the Windows clock route has moved"
    fi
    grep -q "^fn $entry(" "$cfile" || fail "$cfile has no fn $entry — axis E cannot find the clock entry point"
    armfn=$(scan "$cfile" "$entry" \
        | awk '/#ifdef CYRIUS_TARGET_WIN/{w=1;next} w&&/#endif/{w=0} w&&/^ *return [_A-Za-z0-9]+\(\);/{print; exit}' \
        | sed 's/^ *return //; s/().*//')
    [ -n "$armfn" ] || fail "$cfile's $entry has no CYRIUS_TARGET_WIN arm that returns a local call — the Windows clock route has been changed or removed"
    grep -q "^fn $armfn(" "$afile" \
        || fail "$cfile's Windows clock arm calls $armfn, which is NOT defined in $afile — that is exactly the self-sufficiency break (in lib/bench.cyr it was sys_qpc_ns, from lib/syscalls_windows.cyr)"
    # Each counter spelled raw in that fn (bench), or read through the peer's one-line wrapper
    # (sys_qpc / sys_qpf), which must then spell the number itself.
    scan "$afile" "$armfn" | sed 's/#.*//' > "$TMP/armfn_$mod"
    _reads() {  # number wrapper
        grep -q "syscall($1" "$TMP/armfn_$mod" && return 0
        grep -q "$2(" "$TMP/armfn_$mod" || return 1
        scan "$afile" "$2" > "$TMP/wrapfn_$mod"
        grep -q "syscall($1" "$TMP/wrapfn_$mod"
    }
    _reads 61496 sys_qpc \
        || fail "$afile's $armfn does not read QueryPerformanceCounter (61496 / 0xF038) — the Windows clock is back on a coarser source"
    _reads 61497 sys_qpf \
        || fail "$afile's $armfn does not read QueryPerformanceFrequency (61497 / 0xF039) — a QPC count with no frequency is not nanoseconds"
    # ANTI-VACUOUS #2: and the PE import table must name both routes, so a source that
    # merely MENTIONS them while the emitter stopped routing them fails here.
    nqp=$(strings -a "$TMP/self_$mod.exe" 2>/dev/null | grep -c 'QueryPerformance' || true)
    [ "$nqp" -ge 2 ] || fail "the PE build of the $mod-only consumer imports $nqp QueryPerformance* names (expected 2: Counter and Frequency) — the Windows clock arm is not in the binary, so this axis proved nothing"
    # And it must still build for the host, so a PE-only fix cannot pass here.
    lrc=0
    "$CC" < "$TMP/self_$mod.cyr" > "$TMP/self_$mod.elf" 2> "$TMP/self_$mod.lerr" || lrc=$?
    [ "$lrc" -eq 0 ] || { grep -E '^error' "$TMP/self_$mod.lerr" | head -3 | sed 's/^/    /'
        fail "the ELF build of the $mod-only consumer failed (rc $lrc)"; }
done

echo "PASS: bench timer floor is measured (no hardcoded per-call constant, 6 timing paths book through one accounting site, bench_run self-sizes and PROVES it by cost, resolution rule decided per ROW by op count per clock pair, proved by a scripted clock with $nmut/23 mutants killed, $nrows row(s) parse under goonj's own ROW_RE, report stays out of bench-history, chunk-1 mutant rejected with rc=$mrc, the runtime test's three retried rows RED after 5 rounds on two deterministic mutants, chrono-only and bench-only consumers both cross-build for PE)"
exit 0
