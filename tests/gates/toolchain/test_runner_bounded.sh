#!/bin/sh
# check: serial — a timing/scaling measurement; the parallel check.sh runs it alone, after its pool (6.7.0)
# tests/gates/toolchain/test_runner_bounded.sh — v6.5.19
#
# `cyrius test` never hangs on a spinning fixture, and never leaves a child behind
# when the runner dies.
#
# THE INCIDENT THIS EXISTS FOR. `run_binary` (cbt/build.cyr) was fork + execve +
# BLOCKING waitpid, with no deadline and nothing tying the child's lifetime to the
# runner's. So:
#   * a .tcyr that spins hangs the suite forever — the only exit is to kill the
#     runner; and
#   * killing the runner REPARENTS the child to PID 1, where it keeps burning a
#     core indefinitely.
# The v6.5.19 non-regression verifier found 19 such orphans, the oldest at 1h42m,
# together ~13 of 16 cores (load 20.66) — and they flipped the release gate's
# `alloc_via_no_plumbing` 14 ns tripwire RED. TWO separate implementers wrote that
# RED off as "environmental load" without anyone asking what the environment was
# doing. A release gate whose perf tripwires can be flipped red by its own leaked
# children is not a gate, so the runner is now bounded on both axes.
#
# ⭐ AXIS 2 IS THE ONE THAT MATTERS, AND IT IS THE ONE A TIMEOUT ALONE DOES NOT BUY.
# A parent that is SIGKILLed runs no cleanup, ever — so no amount of parent-side
# tidy-up can reach the child. The kernel has to do it: the child sets
# PR_SET_PDEATHSIG(SIGKILL) between fork and execve (Linux). Axis 2 kills the runner
# with SIGKILL specifically, because SIGTERM would let any parent-side handler take
# the credit.
#
# ANTI-VACUOUS: axis 0 proves a NORMAL test still passes and still exits 0 (a runner
# that killed everything would satisfy axes 1 and 2 trivially), and axis 1 checks the
# elapsed time against BOTH a floor and a ceiling — a runner that failed instantly,
# or one that never spawned the child at all, is not "bounded", it is broken.
#
# ⚠ FOUR OF THIS GATE'S OWN ASSERTIONS SHIPPED BROKEN, and the header claimed a
# mutation proof that had never been run against them. Recorded because each is a
# separate reusable trap, and three of the four FAILED OPEN rather than closed:
#   1. The orphan row grepped `ps -eo args=` for a bare `test_bin`, so it counted its
#      OWN grep command line: 1 with nothing running, and the row could never pass.
#      Fixed with the `[t]est_bin` bracket idiom. GREP OVER `ps` ALWAYS SEES ITSELF.
#   2. …and its pattern (`$T/../cyrius-.*test_bin`) could not have matched the real
#      argv (`/tmp/cyrius-<pid>/test_bin`) even so — it was unpassable AND blind.
#   3. The axis-0 "ordinary test still passes" fixture was `fn main() { return 0; }`
#      with NO assertions, so the runner printed no summary at all and the row it
#      anchors could never match. A .tcyr needs real assertions + `assert_summary()`.
#   4. Axis 3 counted `run_binary_timed` MENTIONS inside cmd_test, and the body
#      contains a comment naming it — 2, not 1, RED against correct code. Count call
#      sites (`name(`) with `#` lines stripped.
#   5. The hermetic CYRIUS_HOME had bin/ but no lib/, so axis 4's build died with
#      `cannot find cyrius stdlib` and its real assertion passed VACUOUSLY (no build,
#      no cpp_ file to leak). Only the premise row caught it — which is what premise
#      rows are for.
#
# MUTATION PROOF (all re-run at v6.5.19, RED then GREEN, against these assertions):
#   * v6.6.6 (bite 9h), axis 4 rewritten: delete the top-level `_cbt_tmpdir_cleanup()`
#     from cbt/cyrius.cyr and rebuild -> the "the build's own temp directory is gone"
#     row RED (it names the survivor), the 16-candidate-squeeze premise and every other
#     row GREEN. That separation is the point of the rewrite: the premise no longer
#     depends on the leak it used to read itself out of.
#   * `sys_kill(pid, 9)` -> `sys_kill(pid, 0)` + blocking wait -> `WNOHANG` in
#     `run_binary_timed` -> axis 1b RED (max live children 2 vs 1), every other axis
#     GREEN — including the single-file orphan row, which is precisely why axis 1b
#     had to be written against a multi-file suite. See axis 1b's own note.
#   * `run_binary_timed(tmpbin, _run_timeout_ms(), 0)` -> `run_binary_timed(tmpbin, 0, 0)` in
#     cmd_test (cbt/commands/tests.cyr) -> axis 1 RED (the runner hangs until the harness
#     `timeout` shoots it; elapsed pins at the ceiling) and axis 3 RED, axis 0 green.
#   * delete `sys_prctl(1, 9, 0, 0, 0)` + the getppid re-check from the child arm of
#     `run_binary_timed` -> axis 2 RED. Measured directly, outside this gate, on the
#     two builds: no-PDEATHSIG left `child 1985510 STILL ALIVE (reparented to
#     PPID=1)`; with PDEATHSIG `child 1985627 died too`.
#   * make `_cbt_env_int` return its default for a well-formed value -> axis 1 RED
#     (the 5 s override stops applying and the elapsed check hits the ceiling).
#   * 6.6.11 B01, axis 9 (run against runner shims, since B10's capture lands in lane T):
#     a runner that just `exit 1`s -> the four grading rows GREEN (the vacuous pass the
#     review named) but both controls and all seven "RAN" rows RED; a runner whose build
#     fails for every file but fine.tcyr -> the controls GREEN, the seven "RAN" rows RED;
#     a runner that grades the last summary line -> every axis-9 row GREEN.
set -u
# The CLI's temp base, derived exactly as cbt/build.cyr::_cbt_tmpbase derives it (6.6.9 bite
# 9): an ABSOLUTE $TMPDIR with trailing slashes dropped, else /tmp. A fixed /tmp here would
# count nothing under a set TMPDIR and read GREEN over directories it never looked at.
case "${TMPDIR:-}" in /*) CTB=$(printf '%s' "$TMPDIR" | sed 's:/*$::'); [ -n "$CTB" ] || CTB=/ ;; *) CTB=/tmp ;; esac
export CTB
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

for b in "$ROOT/build/cyrius" "$CC"; do
    if [ ! -x "$b" ]; then
        echo "FAIL: test-runner-bounded — $b not built"
        exit 1
    fi
done

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: test_runner_bounded: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/bin"
# The tree's CLI with the compiler under test beside it: it prefers the cycc in its own directory
# (find_tools, cbt/core.cyr), so run out of build/ it compiled every fixture with build/cycc.
# CHANGELOG [6.7.22]
CY="$T/home/bin/cyrius"
cp "$CC" "$T/home/bin/cycc" && cp "$ROOT/build/cyrius" "$CY" && chmod +x "$T/home/bin/cycc" "$CY" \
  || { echo "FAIL: test-runner-bounded — cannot stage the CLI beside $CC"; exit 1; }
# The hermetic home needs a lib/ as well as a bin/: `_auto_deps()` resolves the
# manifest's [deps].stdlib out of CYRIUS_HOME/lib, and a home with only bin/ fails
# the whole build with `cannot find cyrius stdlib`. That is not a neutral omission —
# it silently turned axis 4 into a vacuous pass (no build ⇒ no cpp_ file to leak),
# which is exactly what axis 4's premise row exists to catch. $T/lib is the same
# copy, for the fixtures' own `include "lib/…"` lines (resolved against the entry
# file's directory via the #@incdir marker).
cp -R "$ROOT/lib" "$T/home/lib"
cp -R "$ROOT/lib" "$T/lib"
CYRIUS_HOME="$T/home"
export CYRIUS_HOME

# The set of spinning test children currently on the box, by PID.
#   * `[t]est_bin` — the bracket idiom, and it is LOAD-BEARING: with a plain
#     `test_bin` pattern the `grep` matches its OWN command line in `ps -eo args=`
#     output, so the count is 1 when nothing is running at all and the row can
#     never pass. That is how this check shipped, and it made the assertion both
#     unpassable and incapable of seeing a real orphan.
#   * SETS, not counts: the row below compares before-vs-after, so an unrelated
#     stray from another session cannot flip this gate red on a shared box.
# `{ grep … || true; }`: none found is the CLEAN answer, and grep's exit 1 there failed the pipeline
# under `bash -eo pipefail` and ended the gate (at axis 1b's `orphan_pids > suite.pre`). The same
# for the pid walks below: a pid that exits between ps and /proc is ordinary. CHANGELOG [6.7.18]
orphan_pids() {
    ps -eo pid=,args= 2>/dev/null | { grep '/cyrius-[0-9]*/[t]est_bin' || true; } | awk '{print $1}' | sort
}

# The same set, but ONLY processes descended from $1 — used by axis 1b.
#
# ⚠ ARGV ALONE IS NOT ENOUGH ON A SHARED BOX, and that is the likeliest cause of this
# gate's long-standing "intermittent" red. `orphan_pids` matches ANY `/cyrius-NNN/test_bin`
# on the machine, and the before/after set subtraction only removes children that existed
# BEFORE the run — a `cyrius test` started mid-run by another session (a parallel build, a
# second agent, a developer in another terminal) lands in the "after" set and reads as an
# escaped child. v6.5.42 saw `max 2` once and could not reproduce it; v6.5.50 modelled it as
# a post-SIGKILL sampling artifact, which was ALSO wrong — the failure that finally
# reproduced showed two children across 18 CONSECUTIVE samples (4.5 s), far too long to be
# teardown.
#
# ⭐ ROOT CAUSE CONFIRMED 2026-09-04, by reading the process tree rather than reasoning
# about it: a SECOND Claude session was running `cyrius test` on this machine, continuously.
# Its children are also named `/tmp/cyrius-NNN/test_bin`, so the sampler counted a
# stranger's tests as this suite's escaped children. The chain read
#     test_bin -> .cyrius/versions/6.5.43/bin/cyrius test -> another ccd-cli session
# That is why it only appeared 'under load' and never reproduced on a quiet box: load was
# CORRELATED with the cause (someone else building), not the cause. Two implementers wrote
# this class off as 'environmental load' — it IS environmental, but the mechanism is
# nameable and the gate can be made immune to it.
# Ancestry makes the sample mean what the row claims: children of THIS suite.
descendant_pids() {
    _root=$1
    for _p in $(orphan_pids); do
        _cur=$_p
        _hops=0
        while [ -n "$_cur" ] && [ "$_cur" != 1 ] && [ "$_hops" -lt 12 ]; do
            if [ "$_cur" = "$_root" ]; then echo "$_p"; break; fi
            _cur=$(awk '{print $4}' "/proc/$_cur/stat" 2>/dev/null || true)
            _hops=$(( _hops + 1 ))
        done
    done | sort
}

# The survivors of ONE `cyrius test` process, by that process's pid: its children run from its
# private temp dir, /tmp/cyrius-<pid>[-t<nonce>]/test_bin. ⛔ v6.6.6: axis 1 used the box-wide
# `orphan_pids` before/after — and two check.sh runs at once (measured: two worktrees, both
# 254/255 on exactly this row) each counted the OTHER run's axis-1 child as its own escaped one.
# A survivor is reparented once the runner exits, so ancestry cannot scope it; the pid in its
# path can. CHANGELOG [6.6.6]
orphan_pids_of() {
    [ -n "$1" ] || { echo "no-pid"; return; }
    ps -eo pid=,args= 2>/dev/null | { grep -E "/cyrius-$1(-t[0-9]+)?/[t]est_bin" || true; } | awk '{print $1}' | sort
}

# A fixture that never terminates. `while (1 == 1)` with a live accumulator so no
# optimiser can fold it away, and no syscall in the loop so it is a genuine spin —
# the exact shape that produced the 1h42m orphans.
printf 'fn spin() { var i = 0; while (1 == 1) { i = i + 1; } return i; }\nfn main() { return spin(); }\nvar r = main();\n' > "$T/hang.tcyr"
# And a fixture that finishes immediately, for the anti-vacuous rows. It has to be a
# REAL .tcyr — assertions plus the closing `assert_summary()`. A bare
# `fn main() { return 0; }` runs and exits 0 but prints no summary at all, so the
# "reported as passed" row below could never match and axis 0 asserted nothing about
# the runner still working.
cat > "$T/fine.tcyr" <<'FINE'
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/alloc.cyr"
include "lib/vec.cyr"
include "lib/assert.cyr"

fn main(): i64 {
    var a = assert_eq(2 + 2, 4, "the runner still runs real assertions");
    return assert_summary();
}
# Not `var m = main(); var r = assert_summary();` — a defined main is auto-called AGAIN by the
# epilogue, so that shape runs the body twice (6.6.11; tests/gates/toolchain/tcyr_epilogue_shape.sh).
syscall(60, main());
FINE

# ── AXIS 0 — ANTI-VACUOUS. A well-behaved test still passes, exits 0, and is not
# collateral damage of the deadline.
echo "axis 0 — ANTI-VACUOUS: an ordinary test still passes and exits 0:"
rc=0
( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$CY" test "$T/fine.tcyr" > "$T/f.out" 2> "$T/f.err" ) || rc=$?
check "exit" 0 "$rc"
check "reported as passed" 1 "$(grep -c '1 passed, 0 failed' "$T/f.out" || true)"
check "not reported as a timeout" 0 "$(grep -c 'timed out' "$T/f.err" || true)"

# ── AXIS 1 — ⭐ a hanging test is KILLED, and the suite carries on.
echo "axis 1 — ⭐ a spinning test is killed at the deadline, not waited on forever:"
t0=$(date +%s)
rc=0
# The harness `timeout 120` is the backstop, NOT the mechanism: if it is what stops
# the run, the elapsed check below fails. CYRIUS_TEST_TIMEOUT=5 is the mechanism.
( cd "$T" && CYRIUS_TEST_TIMEOUT=5 timeout 120 sh -c 'echo $$ > "$0"; exec "$@"' "$T/h.pid" "$CY" test "$T/hang.tcyr" > "$T/h.out" 2> "$T/h.err" ) || rc=$?
t1=$(date +%s)
el=$((t1 - t0))
check "the runner returns at all (did not need the harness backstop)" "yes" \
    "$([ "$rc" != 124 ] && echo yes || echo no)"
check "and it reports a FAILURE, not a pass" "yes" \
    "$([ "$rc" != 0 ] && echo yes || echo no)"
check "names the timeout rather than leaving a bare nonzero code" 1 \
    "$(grep -c 'timed out after 5s' "$T/h.err" || true)"
check "tells the user the override knob" 1 \
    "$(grep -c 'CYRIUS_TEST_TIMEOUT' "$T/h.err" || true)"
# FLOOR and CEILING. The floor rejects a runner that never really ran the child;
# the ceiling rejects one that only stopped because the harness shot it.
check "elapsed >= 5s (the deadline was honoured, not short-circuited)" "yes" \
    "$([ "$el" -ge 5 ] && echo yes || echo no)"
check "elapsed < 60s (killed by the deadline, not by the harness backstop)" "yes" \
    "$([ "$el" -lt 60 ] && echo yes || echo no)"
# Plain files, not process substitution: this script is #!/bin/sh and `<(…)` is a
# bashism that dash does not parse. `comm -13` = "in after, not in before".
sleep 1
orph_new=$(orphan_pids_of "$(cat "$T/h.pid" 2>/dev/null || true)" | grep -c . || true)
check "nothing survives the single-file run (weak: PDEATHSIG alone would satisfy it)" 0 "$orph_new"

# ── AXIS 1b — ⭐ THE ROW THE WHOLE INCIDENT WAS ABOUT: the deadline must KILL the
# child, not merely STOP WAITING for it.
#
# ⚠ WHY THIS CANNOT BE MEASURED ON A SINGLE-FILE RUN, which is how it was written
# first and why that version was VACUOUS. After a one-file `cyrius test` hits the
# deadline the runner EXITS almost immediately — and the child carries
# PR_SET_PDEATHSIG(SIGKILL), so the kernel reaps it on the parent's exit no matter
# what the deadline did. Measured: with `sys_kill(pid, 9)` mutated to `sys_kill(pid,
# 0)` (a no-op existence probe) plus a non-blocking wait, the single-file axis stayed
# fully GREEN — the leak is real but invisible, because PDEATHSIG covers for it.
#
# The leak is only observable while the runner is STILL ALIVE, i.e. during a
# multi-file suite — which is also the shape that actually burned the box: a child
# abandoned by test 5 keeps a core busy through tests 6..269. So: two spinning
# fixtures, and sample the live child count throughout. Correct runner = never more
# than the ONE it is currently running. Two hanging fixtures rather than a hang plus
# a slow test makes this order-independent — whichever the runner picks first, the
# second one's deadline is the observation window.
# MUTATION-PROVEN at v6.5.19: pristine max = 1, `sys_kill(pid, 9)` -> `sys_kill(pid,
# 0)` + `WNOHANG` gives max = 2.
echo "axis 1b — ⭐ the deadline KILLS the child, it does not merely abandon it:"
mkdir -p "$T/suite"
for n in hang1 hang2; do cp "$T/hang.tcyr" "$T/suite/$n.tcyr"; done
orphan_pids > "$T/suite.pre"
( cd "$T/suite" && CYRIUS_TEST_TIMEOUT=5 timeout 300 "$CY" test "$T/suite" > "$T/s.out" 2> "$T/s.err" ) &
suite_pid=$!
# ⚠ SUSTAINED overlap, not a single sample. v6.5.42 saw this row go red once at
# `max 2` under load and it did not reproduce in four subsequent runs. The filing's
# leading hypothesis was that `orphan_pids` counts a SIGKILLed-but-unreaped child,
# and that hypothesis was TESTED AND REFUTED on 2026-09-04: a zombie's argv collapses
# to `[test_bin] <defunct>`, which cannot match the `/cyrius-NNN/test_bin` PATH pattern
# the sampler greps for, so a zombie is structurally invisible here. What a single
# sample CAN legitimately catch is the sub-200 ms window between `kill(pid, 9)` and the
# kernel finishing teardown, during which the dying child still carries its full argv
# — measured at under 0.2 s, against a 0.5 s sample interval.
#
# That transient is not what this row is about. The property is "the deadline KILLS the
# child rather than ABANDONING it", and an abandoned child stays alive for the REST OF
# THE SUITE — seconds, not milliseconds. So the assertion is on CONSECUTIVE samples at the
# 0.25 s interval, and the threshold is FOUR (>= 1.0 s of sustained overlap).
#
# ⚠ THE THRESHOLD WAS 2 AND THAT WAS TOO TIGHT — it went red inside check.sh on a loaded
# box the first time it ran for real. The sub-200 ms teardown window was measured on an
# IDLE machine; under a full gate suite it stretches past 0.5 s, so two consecutive samples
# no longer distinguishes teardown from escape. Four does, with room to spare: the
# abandon-mutation (`sys_kill(pid, 9)` -> `sys_kill(pid, 0)` + WNOHANG) holds the overlap
# for the whole second fixture's 5 s deadline and was MEASURED at 19 consecutive samples,
# so raising 2 -> 4 costs ~nothing in sensitivity and buys the headroom the box needs.
# Do not tighten it back without re-measuring under load.
maxlive=0
maxrun=0
run=0
while kill -0 "$suite_pid" 2> /dev/null; do
    descendant_pids "$suite_pid" > "$T/suite.now"
    live=$(grep -c . < "$T/suite.now" || true)
    [ "$live" -gt "$maxlive" ] && maxlive=$live
    if [ "$live" -gt 1 ]; then
        run=$(( run + 1 ))
        [ "$run" -gt "$maxrun" ] && maxrun=$run
    else
        run=0
    fi
    sleep 0.25
done
wait "$suite_pid" 2> /dev/null || true
check "premise: BOTH hanging fixtures really ran and hit the deadline" 2 \
    "$(grep -c 'timed out after 5s' "$T/s.err" || true)"
if [ "$maxlive" -gt 1 ] && [ "$maxrun" -le 3 ]; then
    echo "        note: saw $maxlive children in a single sample but never twice running —"
    echo "        that is the sub-200ms post-SIGKILL teardown window, not an abandoned child."
fi
check "never more than the one child it is currently running (sustained)" 0 \
    "$(if [ "$maxrun" -gt 3 ]; then echo 1; else echo 0; fi)"
if [ "$maxrun" -gt 3 ]; then
    echo "        $maxlive test children alive across $maxrun consecutive samples — a"
    echo "        timed-out child kept running while the suite moved on. The deadline is"
    echo "        abandoning, not killing: check sys_kill(pid, 9) in run_binary_timed"
    echo "        (cbt/build.cyr). Sustained, so this is not the post-SIGKILL teardown window."
fi

# ── AXIS 2 — ⭐ THE ORPHAN. SIGKILL the runner mid-test; the child must die with it.
# SIGKILL deliberately: a SIGTERM could be caught by a parent-side handler, and this
# axis is about what survives when the parent gets no chance to do anything at all.
echo "axis 2 — ⭐ SIGKILLing the runner does not leave the child running:"
# From $T: in the cyrius source repo's root the CLI takes ./build/cycc, whatever sits beside it. `exec`, so
# $! is the runner itself. CHANGELOG [6.7.22]
( cd "$T" && CYRIUS_TEST_TIMEOUT=0 && export CYRIUS_TEST_TIMEOUT && exec "$CY" test "$T/hang.tcyr" ) > "$T/o.out" 2> "$T/o.err" &
runner=$!
child=""
i=0
while [ "$i" -lt 600 ]; do
    child=$(ps -eo pid=,ppid=,args= 2>/dev/null | awk -v r="$runner" '$2==r && $0 ~ /test_bin/ {print $1}' | head -1 || true)
    [ -n "$child" ] && break
    sleep 0.1
    i=$((i + 1))
done
check "premise: the runner really did spawn a test child" "yes" \
    "$([ -n "$child" ] && echo yes || echo no)"
if [ -n "$child" ]; then
    kill -9 "$runner" 2>/dev/null || true
    alive=yes
    j=0
    while [ "$j" -lt 100 ]; do
        if _pid_runs "$child"; then sleep 0.1; j=$((j + 1)); else alive=no; break; fi
    done
    check "the child dies with the runner (no PPID=1 orphan)" "no" "$alive"
    if [ "$alive" = "yes" ]; then
        echo "        child $child survived, reparented to PPID=$(ps -o ppid= -p "$child" 2>/dev/null | tr -d ' ')"
        echo "        → PR_SET_PDEATHSIG is missing from run_binary_timed's child arm"
        echo "          (cbt/build.cyr). A timeout alone cannot fix this: a SIGKILLed"
        echo "          parent runs no cleanup, so the kernel has to do it."
        kill -9 "$child" 2>/dev/null || true
    fi
else
    kill -9 "$runner" 2>/dev/null || true
fi
wait 2>/dev/null || true
# A SIGKILLed runner runs no cleanup — by design, `_cbt_tmpdir_cleanup` cannot run in a
# process that got no chance to do anything — so its private temp dir (test_bin + test_out)
# stays behind, one per check.sh run, for ever. This gate made that runner, so the dir is
# its own to remove. The first row proves the dir is where the CLI puts it (a CTB that no
# longer matches `_cbt_tmpbase` would make the removal a silent no-op); the second that it
# is gone. CHANGELOG [6.6.20]
kdirs=0
for d in "$CTB/cyrius-$runner" "$CTB/cyrius-$runner"-*; do
    [ -d "$d" ] && kdirs=$((kdirs + 1))
done
check "premise: the SIGKILLed runner left its temp dir under \$CTB (it ran no cleanup)" "yes" \
    "$([ "$kdirs" -gt 0 ] && echo yes || echo no)"
rm -rf "$CTB/cyrius-$runner" "$CTB/cyrius-$runner"-*
kdirs=0
for d in "$CTB/cyrius-$runner" "$CTB/cyrius-$runner"-*; do
    [ -d "$d" ] && kdirs=$((kdirs + 1))
done
check "the SIGKILLed runner's temp dir is removed by this gate" 0 "$kdirs"

# ── AXIS 3 — `cyrius run` is NOT deadlined. A user running a server through the CLI
# must not be shot at 5 minutes; only the batch verbs carry a deadline. Asserted on
# the source, since waiting out a 300 s default to prove a negative is not a test.
echo "axis 3 — the deadline is applied to the batch verbs and NOT to 'cyrius run':"
# ⚠ COUNT CALL SITES, NOT MENTIONS. These rows grep a function body for a name, and
# a body contains PROSE as well as code: cmd_test carries a comment reading "See
# `run_binary_timed` in cbt/build.cyr for both halves", which made the count 2 and the
# row RED against a perfectly correct cmd_test. Strip whole-line `#` comments first,
# and require the open paren so only a real call counts.
calls_in() {   # $1 = fn name, $2 = symbol to count
    awk -v f="^fn $1\\\\(" '$0 ~ f,/^}/' $(find "$ROOT/cbt/commands" -name '*.cyr' | LC_ALL=C sort) \
        | sed 's/^[[:space:]]*#.*$//' | grep -c "$2(" || true
}
check "cmd_run does not deadline its child" 0 "$(calls_in cmd_run run_binary_timed)"
# `cmd_run` calls `run_binary_args` (v6.6.5: it forwards the program's own arguments,
# go-run style), which is `run_binary_timed(path, 0, args)` — no deadline — which is what
# the row is about. The argument-less `run_binary` wrapper had no caller left and was
# removed in 6.7.20. Two calls since 6.8.2: the program it compiled, and a .cyx it was given.
check "cmd_run does still run one (run_binary_args)" 2 "$(calls_in cmd_run run_binary_args)"
# 6.8.2: fuzz runs its harness through `_run_in_row` (cbt/build.cyr), which is run_binary_timed at the batch deadline.
check "_run_in_row passes the batch deadline" 1 \
    "$(awk '/^fn _run_in_row\(/,/^}/' "$ROOT/cbt/build.cyr" | grep -c 'run_binary_timed(path, _run_timeout_ms(), 0)' || true)"
check "_fuzz_run_one deadlines its child" 1 "$(calls_in _fuzz_run_one _run_in_row)"
for f in cmd_test _bench_run_one _fuzz_leg; do
    check "$f deadlines its child" 1 "$(calls_in "$f" run_binary_timed)"
done

# ── AXIS 4 — the preprocessed source is not left on disk. Found while fixing the
# above: `_materialize_source` writes <tmpdir>/cpp_<pid> and NOTHING ever removed it,
# one per compiling CLI invocation, forever. Measured on the maintainer's box before
# the fix: 21,289 leftover /tmp/cyrius-* directories holding 2.8 GB.
echo "axis 4 — a compiling run does not leave its preprocessed source behind:"
mkdir -p "$T/pj/src"
printf '[package]\nname = "pj"\nversion = "0.1.0"\n\n[deps]\nstdlib = ["syscalls","alloc","string","io"]\n' > "$T/pj/cyrius.cyml"
printf 'fn main() { return 0; }\nvar r = main();\n' > "$T/pj/src/main.cyr"
# ⚠ v6.5.34 — SCOPE THIS TO THE DIRECTORY THIS BUILD CREATES. The original scanned the
# three globally-newest /tmp/cyrius-* dirs, which made the axis **flaky by construction and
# self-inflicted**: AXIS 1 ABOVE DELIBERATELY SIGKILLS A RUNNER, and — as this gate's own
# header explains — a SIGKILLed parent runs no cleanup, ever, so it leaves exactly a
# `cpp_<pid>` + `test_bin.tmp.<pid>` pair behind. Whether that debris was still inside the
# global top-3 when axis 4 ran depended on how many unrelated cyrius processes had started
# in between, so the gate failed inside a full `check.sh` run and PASSED when run on its own.
# Observed at v6.5.34: `check.sh` red on `/tmp/cyrius-828621`, the same gate green standalone
# minutes later, with no code difference. Diff the directory listing across the build instead.
# ⛔ v6.6.6: and scope it to THIS PROCESS, not to "dirs that appeared during the build" — that
# also caught ANOTHER check.sh's in-flight build on the same box (concurrent worktrees, a CI
# matrix on one runner) and read its live cpp_* as this build's leak. The temp is named
# /tmp/cyrius-<pid>[-t<nonce>…] after the CLI's own pid; the build records it (the `exec`
# keeps the pid) and only that process's dirs are inspected. CHANGELOG [6.6.6]
# ⛔ v6.6.6 (bite 9h): THE PREMISE IS PROVED A DIFFERENT WAY, because the CLI now REMOVES
# the directory on the way out (`_cbt_tmpdir_cleanup`). This axis used to read its premise —
# "the build created a temp dir to inspect" — out of the LEFTOVER directory, i.e. it used
# another bug's symptom as its evidence, so closing that leak turned it RED with nothing
# wrong. (Polling for the directory while the build runs does not work either: this project
# is a 2-line main.cyr and the build is over in well under the poll interval.) The squeeze
# below is the technique cli_temp_dir_no_leak.sh axis 1 uses and it is deterministic: the
# occupying `sh -c` takes all 16 candidate names for ITS OWN pid and then `exec`s the CLI,
# which therefore inherits that pid and must fail closed with its documented message.
( cd "$T/pj" && timeout 300 sh -c '
    echo $$ > "$0"
    for s in "" -1 -2 -3 -4 -5 -6 -7 -8 -9 -10 -11 -12 -13 -14 -15; do
        mkdir -p "$CTB/cyrius-$$$s" || exit 90
    done
    shift
    exec "$@"' "$T/pj.sq.pid" x "$CY" build src/main.cyr "$T/pj/sqout" > "$T/pj.sq.out" 2>&1 ) || true
check "premise: 'cyrius build' allocates a private temp dir (16-candidate squeeze)" 1 \
    "$(grep -c '16 candidates were taken' "$T/pj.sq.out" || true)"
sqpid=$(cat "$T/pj.sq.pid" 2> /dev/null || true)
if [ -n "$sqpid" ]; then
    for s in "" -1 -2 -3 -4 -5 -6 -7 -8 -9 -10 -11 -12 -13 -14 -15; do
        rmdir "$CTB/cyrius-$sqpid$s" 2> /dev/null || true
    done
fi

( cd "$T/pj" && timeout 300 sh -c 'echo $$ > "$0"; exec "$@"' "$T/pj.pid" "$CY" build src/main.cyr "$T/pj/out" > "$T/pj.out" 2> "$T/pj.err" ) || true
check "premise: the build really did use the manifest prepend" 1 \
    "$([ -f "$T/pj/out" ] && echo 1 || echo 0)"
# ⭐ THE DIRECTORY IS GONE, which subsumes the old cpp_* count: `xrmdir` removes an EMPTY
# directory only, so a leaked `cpp_<pid>` keeps it alive and both rows name it. The
# survivor's contents are printed, because "it survived" without saying why is not a
# diagnostic.
leftover=0
survivors=0
bpid=$(cat "$T/pj.pid" 2> /dev/null || true)
if [ -n "$bpid" ]; then
    for d in "$CTB"/cyrius-"$bpid" "$CTB"/cyrius-"$bpid"-*; do
        if [ -d "$d" ]; then
            survivors=$((survivors + 1))
            n=$(ls -A "$d" 2>/dev/null | grep -c '^cpp_' || true)
            leftover=$((leftover + n))
            echo "    survived: $d ->$(ls -A "$d" 2>/dev/null | tr '\n' ' ')"
        fi
    done
fi
check "no cpp_* preprocessed source left by THIS build" 0 "$leftover"
check "⭐ and the build's own temp directory is gone afterwards" 0 "$survivors"

# ── AXES 5-8 — ⛔ 6.6.10: NO DESCENDANT OF A TEST OUTLIVES IT. Axes 1-2 are about the test
# child; nothing reached what the child STARTED. Measured before the fix (x86_64 Linux, and
# ecb): a test that spawned `/bin/sleep` left it at PPID=1 after the deadline (axis 5) AND
# after a clean pass (axis 6), and while that sleep held the runner's stdout,
# `cyrius test f | cat` did not return until an outer `timeout` shot it (axis 7). The kill
# paths were `sys_kill(pid, 9)` on the pid alone and the runner was not a subreaper.
# Each fixture spawns a `/bin/sleep <N>` with an N unique to this run, so a stranger's sleep
# on a shared box cannot be counted (`spawn` returns a `: stack` Result, so each binds both halves:
# a one-value top-level bind is refused since 6.7.6). MUTATION (6.6.10, run): `proc_kill_tree(pid, …)` ->
# `sys_kill(pid, 9)` + waitpid on both kill paths of `_run_wait_timed` AND `_run_end_leftovers`
# made a no-op -> axes 5, 6 and 7 RED (the sleep survives at PPID=1; the pipe hangs to the
# 30 s backstop); axis 8 stays GREEN. `_proc_sr_had` returning 0 -> axis 8 exit 3; dropping the
# `_proc_sr_open` guard from `_proc_subreap_end` -> axis 8 exit 4.
N5=$(( 41000 + $$ % 9000 ))
N6=$(( N5 + 9000 ))
survivor() {   # pids of `/bin/sleep $1` still running (a zombie is not "running")
    ps -eo pid=,stat=,args= 2>/dev/null | awk -v n="$1" '$3 == "/bin/sleep" && $4 == n && $2 !~ /^Z/ {print $1}'
}
printf 'include "lib/process.cyr"\nvar rt, r = spawn("/bin/sleep", "%s", 0);\nvar i = 0;\nwhile (1 == 1) { i = i + 1; }\n' "$N5" > "$T/fork_hang.tcyr"
printf 'include "lib/process.cyr"\ninclude "lib/assert.cyr"\nvar rt, r = spawn("/bin/sleep", "%s", 0);\nvar a = assert_eq(1, 1, "passes");\nvar s = assert_summary();\nsyscall(SYS_EXIT, s);\n' "$N6" > "$T/fork_pass.tcyr"

echo "axis 5 — ⭐ the deadline ends the test's own children, not only the test:"
( cd "$T" && CYRIUS_TEST_TIMEOUT=2 timeout 120 "$CY" test "$T/fork_hang.tcyr" > "$T/x5.out" 2> "$T/x5.err" ) || true
check "premise: the fixture hit the deadline" 1 "$(grep -c 'timed out after 2s' "$T/x5.err" || true)"
sleep 0.5
left=$(survivor "$N5")
check "its spawned /bin/sleep $N5 is gone" "" "$left"
for p in $left; do kill -9 "$p" 2>/dev/null || true; done

echo "axis 6 — ⭐ a test that PASSES leaves nothing running either:"
rc=0
( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 120 "$CY" test "$T/fork_pass.tcyr" > "$T/x6.out" 2> "$T/x6.err" ) || rc=$?
check "premise: it passed" "0 1" "$rc $(grep -c '1 passed, 0 failed' "$T/x6.out" || true)"
sleep 0.5
left=$(survivor "$N6")
check "its spawned /bin/sleep $N6 is gone" "" "$left"
for p in $left; do kill -9 "$p" 2>/dev/null || true; done
# The same with the deadline switched OFF (CYRIUS_TEST_TIMEOUT=0): still a batch run, still
# swept — `cyrius run` is the only verb exempt (axis 3).
( cd "$T" && CYRIUS_TEST_TIMEOUT=0 timeout 120 "$CY" test "$T/fork_pass.tcyr" > "$T/x6b.out" 2> "$T/x6b.err" ) || true
sleep 0.5
left=$(survivor "$N6")
check "…and with CYRIUS_TEST_TIMEOUT=0 too" "" "$left"
for p in $left; do kill -9 "$p" 2>/dev/null || true; done

echo "axis 7 — ⭐ 'cyrius test f | cat' returns within the bound:"
t0=$(date +%s)
rc=0
( cd "$T" && CYRIUS_TEST_TIMEOUT=2 timeout 30 sh -c '"$0" test "$1" 2>&1 | cat > /dev/null' "$CY" "$T/fork_hang.tcyr" ) || rc=$?
el=$(( $(date +%s) - t0 ))
check "the pipeline was not shot by the 30 s backstop" "yes" "$([ "$rc" != 124 ] && echo yes || echo no)"
check "it returned within 15 s (deadline 2 s + the TERM grace)" "yes" "$([ "$el" -lt 15 ] && echo yes || echo no)"
left=$(survivor "$N5")
for p in $left; do kill -9 "$p" 2>/dev/null || true; done

# ── AXIS 8 — the sweep is SCOPED. The adoption window ends only what was adopted inside it; a
# child that already existed when it opened (the CLI's analogue: a daemon from an implicit
# deps resolve) is not touched. Probed on the lib/process.cyr helpers directly.
echo "axis 8 — the window spares children that existed before it opened:"
cat > "$T/win.cyr" <<'WIN'
include "lib/process.cyr"
var pp = sys_fork();
if (pp == 0) { _exec3("/bin/sleep", "30", 0); }
_proc_subreap_begin();
var c = sys_fork();
if (c == 0) {
    if (sys_fork() == 0) { _exec3("/bin/sleep", "31", 0); }
    sys_exit(0);
}
var st[8];
sys_waitpid(c, &st, 0);
var found = _proc_subreap_end();
var rc = 0;
if (found != 1) { rc = rc + 1; }                # the orphaned sleep 31 was adopted and ended
if (sys_kill(pp, 0) != 0) { rc = rc + 2; }      # the pre-existing sleep 30 is still alive
# An end with NO window open (begin never ran again, or failed) touches nothing: the
# snapshot of the previous window is stale, and "every child not in it" is every child.
var late = sys_fork();
if (late == 0) { _exec3("/bin/sleep", "32", 0); }
_proc_subreap_end();
if (sys_kill(late, 0) != 0) { rc = rc + 4; }
if (late > 1) { sys_kill(late, 9); sys_waitpid(late, &st, 0); }   # a refused fork's -1 is every process
if (pp > 1) { sys_kill(pp, 9); sys_waitpid(pp, &st, 0); }
sys_exit(rc);
WIN
rc=0
( cd "$ROOT" && "$CC" < "$T/win.cyr" > "$T/win" 2> "$T/win.err" ) || rc=$?
if [ "$rc" = 0 ]; then
    chmod +x "$T/win"
    rc=0; timeout 60 "$T/win" || rc=$?
    check "one child adopted and ended, the pre-existing one untouched, and an end with no window open ends nothing (exit 0)" 0 "$rc"
else
    check "the window probe compiles" 0 "$rc"; sed -n 1,3p "$T/win.err"
fi

# ── AXIS 9 (6.6.11 B01 / B10, O3): `cyrius test` grades by the assert summary. `cmd_test` ran
# each binary through the exit-code-only `run_binary_timed`, so a test that died before
# assert_summary() and exited 0 — or ran its body twice (fn main + a top-level `main();`, the
# epilogue auto-calls a defined main again) and exited 0 with `1 failed` printed — scored PASS
# on `cyrius test`, `cyrius tests <dir>` and bare `cyrius test`. The rule is the one every
# .tcyr reader applies (programs/checks/selfhost.cyr `_tcyr_grade`): when the SOURCE calls
# assert_summary(, the LAST `N passed, M failed` line must exist with N >= 1 and M == 0, and the
# exit code must be 0. The capture lives in cbt (lane T, B10); these rows are RED against a CLI
# without it — MEASURED against the 6.6.10 build/cyrius: die_early, main_twice and zero all rc 0.
echo "axis 9 — 'cyrius test' fails a test whose assert summary is missing, empty or failing:"
# ANTI-VACUOUS (review of b20b36a3): "nonzero rc" alone is satisfied by ANY failure — a compile
# or include error, a crash, a usage error — so once B10 turned these rows green nothing would
# pin that the SUMMARY GRADING is what failed them. Three things close that:
#   (a) a PREMISE per fixture: compiled with $CC and run bare, it exits 0 — so the only
#       way `cyrius test` can score it nonzero is by reading its output;
#   (b) a POSITIVE CONTROL in the same staged dir, through the same verb: fine.tcyr exits 0 and
#       its `1 passed, 0 failed` reaches the user — the dir, the includes and the runner work;
#   (c) every failing row also requires the fixture's OWN output (its FAIL line or its summary)
#       in what the runner printed — the binary compiled and RAN before it was failed.
# Output is read from stdout+stderr together: assert.cyr prints FAIL lines to stderr and the
# summary to stdout, and which channel a capturing runner echoes on is the runner's choice.
mkdir -p "$T/sum" "$T/sumok"
printf 'include "lib/assert.cyr"\nassert_eq(1, 2, "dies before its summary");\nsyscall(60, 0);\nvar r = assert_summary();\n' > "$T/sum/die_early.tcyr"
printf 'include "lib/assert.cyr"\nfn main() {\n    assert_eq(1, 1, "right");\n    assert_eq(1, 2, "wrong");\n    return 0;\n}\nmain();\nvar r = assert_summary();\n' > "$T/sum/main_twice.tcyr"
printf 'include "lib/assert.cyr"\nvar r = assert_summary();\nsyscall(60, r);\n' > "$T/sum/zero.tcyr"
cp "$T/fine.tcyr" "$T/sum/fine.tcyr"
cp "$T/fine.tcyr" "$T/sumok/fine.tcyr"
# The marker each fixture prints when it actually runs.
sum_marker() {
    case "$1" in
        die_early) echo 'FAIL: dies before its summary' ;;
        main_twice) echo '1 passed, 1 failed' ;;
        zero) echo '0 passed, 0 failed' ;;
    esac
}
# (a) premise: bare, each fixture exits 0 and prints its marker. Compiled from $T, where the
# raw `include "lib/..."` resolves against $T/lib.
for n in die_early main_twice zero; do
    rc=0
    ( cd "$T" && "$CC" < "$T/sum/$n.tcyr" > "$T/sum_$n.bin" 2> /dev/null ) || rc=$?
    if [ "$rc" = 0 ]; then
        chmod +x "$T/sum_$n.bin"
        ( cd "$T" && timeout 60 "$T/sum_$n.bin" > "$T/sum_$n.bare" 2>&1 ) || rc=$?
    fi
    check "premise: $n.tcyr compiles and exits 0 when run bare (only the summary can fail it)" 0 "$rc"
    check "premise: $n.tcyr prints its marker when run bare" 1 \
        "$(grep -c "$(sum_marker "$n")" "$T/sum_$n.bare" || true)"
done
# (b) positive control, single-file verb, same staged dir.
rc=0
( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$CY" test "$T/sum/fine.tcyr" > "$T/sum_fine.out" 2> "$T/sum_fine.err" ) || rc=$?
check "control: cyrius test sum/fine.tcyr passes (exit)" 0 "$rc"
# The capture must not swallow the output: the passing test's summary still reaches the user.
check "control: the captured output is echoed back (sum/fine's summary is visible)" 1 \
    "$(cat "$T/sum_fine.out" "$T/sum_fine.err" | grep -c '^1 passed, 0 failed' || true)"
# (c) the failing rows: nonzero, not by timeout, and the fixture demonstrably ran.
for n in die_early main_twice zero; do
    rc=0
    ( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$CY" test "$T/sum/$n.tcyr" > "$T/sum_$n.out" 2> "$T/sum_$n.err" ) || rc=$?
    check "cyrius test $n.tcyr is a FAILURE" "yes" "$([ "$rc" != 0 ] && [ "$rc" != 124 ] && echo yes || echo no)"
    check "cyrius test $n.tcyr: the fixture RAN (its own output is in the runner's)" "yes" \
        "$(cat "$T/sum_$n.out" "$T/sum_$n.err" | grep -q "$(sum_marker "$n")" && echo yes || echo no)"
done
# The directory form (`cyrius tests <dir>` until 6.7.6): its positive control (fine alone passes) ...
rc=0
( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$CY" test "$T/sumok" > "$T/sumok_dir.out" 2> "$T/sumok_dir.err" ) || rc=$?
check "control: cyrius test <dir> with only fine.tcyr passes (exit)" 0 "$rc"
# ... and the same verb over the three beside that pass: nonzero, not by timeout, every file ran.
rc=0
( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$CY" test "$T/sum" > "$T/sum_dir.out" 2> "$T/sum_dir.err" ) || rc=$?
check "cyrius test <dir> with those three is a FAILURE" "yes" "$([ "$rc" != 0 ] && [ "$rc" != 124 ] && echo yes || echo no)"
for n in die_early main_twice zero; do
    check "cyrius test <dir>: $n.tcyr RAN" "yes" \
        "$(cat "$T/sum_dir.out" "$T/sum_dir.err" | grep -q "$(sum_marker "$n")" && echo yes || echo no)"
done
check "cyrius test <dir>: fine.tcyr RAN and passed" "yes" \
    "$(cat "$T/sum_dir.out" "$T/sum_dir.err" | grep -q '^1 passed, 0 failed' && echo yes || echo no)"

# ── AXIS 10 — ⭐ a test that PRINTS without pause is still ended AT its deadline (6.7.21).
# Its stdout is a pipe the runner reads every slice (cbt/build.cyr `_run_capture`), and while
# output flows the slice is 1 ms. A loop pass that reads the pipe costs more than its 1 ms sleep,
# so counting only the sleeps let the deadline run late — by how much depends on the box: a 5 s
# deadline measured 6.0 s, 11.3 s and 15.0 s, a 2 s one 2.4 s to 6.8 s. The time waited is the
# monotonic clock's now (5.02 s measured, under a load average of 25). FLOOR and CEILING in ms;
# the runner's stdout (the echoed output, ~100 MB held) goes to /dev/null. MUTATION: `_run_now_ms`
# answering 0 (count the sleeps only) -> the ceiling row RED alone (15.0 s). CHANGELOG [6.7.21]
echo "axis 10 — ⭐ a test printing without pause is ended at its deadline, not later:"
printf 'while (1 == 1) { syscall(1, 1, "spin-line-0123456789\\n", 21); }\n' > "$T/chatty.tcyr"
t0=$(date +%s%N)
rc=0
( cd "$T" && CYRIUS_TEST_TIMEOUT=5 timeout 120 "$CY" test "$T/chatty.tcyr" > /dev/null 2> "$T/c.err" ) || rc=$?
t1=$(date +%s%N)
elms=$(( (t1 - t0) / 1000000 ))
check "a printing spinner is a FAILURE named as the timeout" "yes" \
    "$([ "$rc" != 0 ] && [ "$rc" != 124 ] && grep -q 'timed out after 5s' "$T/c.err" && echo yes || echo no)"
check "elapsed >= 5000 ms (the deadline was honoured, not short-circuited)" "yes" \
    "$([ "$elms" -ge 5000 ] && echo yes || echo no)"
check "elapsed < 5600 ms (ended at the deadline, not late; measured ${elms} ms)" "yes" \
    "$([ "$elms" -lt 5600 ] && echo yes || echo no)"

# ── AXIS 11 — ⭐ a SKIP is a SKIP (6.7.21). lib/assert.cyr's assert_skip tallies a row that cannot
# run on this host apart (`N passed, M failed, K skipped (T total)`, N real passes only), and
# `cyrius test` grades a clean exit whose last summary reads `0 passed, 0 failed, K skipped`
# (K >= 1) SKIP: `  SKIP: <file> (no real assertion on this host)`, exit 0, never in the passed
# count, and the multi-file verdict adds `K skipped: …` after its byte-identical `P passed, F
# failed` line. Before 6.7.21 such a file held an `assert_eq(1, 1, ..)` placeholder and read PASS.
# MUTANT READERS (each built from a copy of cbt/, each run every time, each must misgrade the
# skip-only file): a skip counted as a pass -> `2 passed` and no SKIP row; the K tail ignored ->
# a FAIL (0 assertions), the 6.7.20 CLI's answer. CHANGELOG [6.7.21]
echo "axis 11 — ⭐ 'cyrius test' grades a skip-only test SKIP, by name, never a pass:"
mkdir -p "$T/skp" "$T/skpx"
printf 'include "lib/assert.cyr"\nassert_skip("this host has no frob route: the frob row");\nvar r = assert_summary();\nsyscall(60, r);\n' > "$T/skp/skiponly.tcyr"
printf 'include "lib/assert.cyr"\nassert_eq(2 + 2, 4, "real");\nassert_skip("this host has no frob route: the frob row");\nvar r = assert_summary();\nsyscall(60, r);\n' > "$T/skp/mixed.tcyr"
printf 'include "lib/assert.cyr"\nassert_skip("this host has no frob route: the frob row");\nvar r = assert_summary();\nsyscall(60, 3);\n' > "$T/skpx/skipexit3.tcyr"
# _skip_rows <cli> <tag> — runs the three shapes, leaves the outputs in $T/s11.<tag>.*
_skip_rows() {
    _r=0; ( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$1" test "$T/skp/skiponly.tcyr" > "$T/s11.$2.one.out" 2> "$T/s11.$2.one.err" ) || _r=$?
    echo "$_r" > "$T/s11.$2.one.rc"
    _r=0; ( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$1" test "$T/skp" > "$T/s11.$2.dir.out" 2> "$T/s11.$2.dir.err" ) || _r=$?
    echo "$_r" > "$T/s11.$2.dir.rc"
    _r=0; ( cd "$T" && CYRIUS_TEST_TIMEOUT=60 timeout 300 "$1" test "$T/skpx/skipexit3.tcyr" > "$T/s11.$2.x3.out" 2> "$T/s11.$2.x3.err" ) || _r=$?
    echo "$_r" > "$T/s11.$2.x3.rc"
}
_skip_rows "$CY" real
check "skip-only file: exit 0" 0 "$(cat "$T/s11.real.one.rc")"
check "skip-only file: named SKIP" 1 \
    "$(grep -cxF "  SKIP: $T/skp/skiponly.tcyr (no real assertion on this host)" "$T/s11.real.one.err" || true)"
check "skip-only file: its own summary echoed (0 passed, 0 failed, 1 skipped)" 1 \
    "$(grep -c '^0 passed, 0 failed, 1 skipped (1 total)$' "$T/s11.real.one.out" || true)"
check "skip-only file: no FAIL row" 0 "$(grep -c 'FAIL' "$T/s11.real.one.err" || true)"
check "directory: exit 0" 0 "$(cat "$T/s11.real.dir.rc")"
check "directory: the verdict counts the real file only, byte-identical line" 1 \
    "$(grep -cx '1 passed, 0 failed' "$T/s11.real.dir.out" || true)"
check "directory: the skip line follows it" "1 skipped: no real assertion on this host (each is named above as SKIP)" \
    "$(sed -n '/^1 passed, 0 failed$/{n;p;}' "$T/s11.real.dir.out")"
check "skip-only with exit 3: a FAILURE, not a SKIP" "yes" \
    "$([ "$(cat "$T/s11.real.x3.rc")" = 3 ] && grep -q 'FAIL: .*skipexit3.tcyr (exit 3)' "$T/s11.real.x3.err" && ! grep -q 'SKIP:' "$T/s11.real.x3.err" && echo yes || echo no)"
# The mutant CLIs: a staged cbt/ copy, one edit each.
_mut_cli() {   # $1 = tag, $2 = sed program over cbt/commands/tests.cyr
    rm -rf "$T/mcli.$1"; mkdir -p "$T/mcli.$1"
    cp -R "$ROOT/cbt" "$T/mcli.$1/cbt"
    ln -s "$ROOT/lib" "$T/mcli.$1/lib"
    [ -d "$ROOT/src" ] && ln -s "$ROOT/src" "$T/mcli.$1/src"
    sed "$2" "$ROOT/cbt/commands/tests.cyr" > "$T/mcli.$1/cbt/commands/tests.cyr"
    if cmp -s "$T/mcli.$1/cbt/commands/tests.cyr" "$ROOT/cbt/commands/tests.cyr"; then echo "no-edit"; return 0; fi
    ( cd "$T/mcli.$1" && "$CC" < cbt/cyrius.cyr > "$T/mcli.$1/cyrius" 2> "$T/mcli.$1/err" ) || { echo "no-build"; return 0; }
    chmod +x "$T/mcli.$1/cyrius"
    echo built
}
check "mutant skip-as-pass builds" built \
    "$(_mut_cli sp 's/load64(&sm + 16) > 0) { return 0 - 6; }/load64(\&sm + 16) > 0) { return 0; }/')"
if [ -x "$T/mcli.sp/cyrius" ]; then
    _skip_rows "$T/mcli.sp/cyrius" sp
    check "mutant skip-as-pass: the directory reads 2 passed (the skip counted)" 1 \
        "$(grep -cx '2 passed, 0 failed' "$T/s11.sp.dir.out" || true)"
    check "mutant skip-as-pass: no SKIP row" 0 "$(grep -c 'SKIP:' "$T/s11.sp.one.err" || true)"
fi
check "mutant K-ignored builds" built \
    "$(_mut_cli ki '/store64(out + 16, _test_skip_tail(buf, n, q + 7));/d')"
if [ -x "$T/mcli.ki/cyrius" ]; then
    _skip_rows "$T/mcli.ki/cyrius" ki
    check "mutant K-ignored: the skip-only file FAILS as 0 assertions" "yes" \
        "$([ "$(cat "$T/s11.ki.one.rc")" != 0 ] && grep -q 'the assert summary reports 0 assertions' "$T/s11.ki.one.err" && echo yes || echo no)"
fi

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: test-runner-bounded — hanging tests are killed, and no child outlives the runner"
    exit 0
fi
echo "FAIL: test-runner-bounded — $fails assertion(s) failed"
exit 1
