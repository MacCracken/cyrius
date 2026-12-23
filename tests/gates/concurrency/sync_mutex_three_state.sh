#!/bin/sh
# check: serial — a timing/scaling measurement; the parallel check.sh runs it alone, after its pool (6.7.0)
# Gate: the Linux mutex is the THREE-state futex lock, and stays that way (v6.5.9).
#
# WHAT CHANGED. `mutex_unlock` used to enter the kernel with FUTEX_WAKE on EVERY release,
# because a 0/1 cell cannot tell the releaser whether anyone is parked. Measured: 392 ns per
# uncontended lock/unlock pair against a 7 ns `atomic_cas` — the syscall was ~98 % of it, on
# a primitive every lock-guarded structure in the stdlib sits on. The third state (2 =
# held-with-waiters) makes the uncontended path syscall-free: **392 ns → 48 ns**.
#
# ⭐ AND IT NEEDED NO NEW PRIMITIVE. The roadmap recorded this as blocked on `atomic_swap`
# plus a value-returning CAS. Wrong: a SUCCESSFUL boolean `atomic_cas(m, 1, 0)` already
# proves the pre-value was exactly 1 — the same information `atomic_swap` would return.
#
# ⚠ WHY THIS FILE EXISTS ALONGSIDE tests/tcyr/crossos/sync_mutex_contended.tcyr. Mutation
# testing put each plausible regression in one of three buckets, and only two are reachable
# from a runtime test:
#
#   CAUGHT BY HANGING (the .tcyr's completion assertion) —
#     · unlock never wakes             → every waiter stranded
#     · FUTEX_WAIT re-reads the cell instead of passing the constant 2
#       (exactly the two-independent-loads shape that deadlocked `thread_join` at v6.5.8)
#
#   CAUGHT BY THE .tcyr's PERF TRIPWIRE —
#     · unlock's fast path removed or pointed at the wrong state → syscalls on every
#       release (perfectly CORRECT, just 8x slower — a correctness-only gate passes it).
#       Axis 6 below re-proves this on every run by building the .tcyr against exactly
#       that mutant and requiring the perf assertion — and only it — to go RED.
#
#   ⛔ CAUGHT BY NOTHING AT RUNTIME, WHICH IS WHY THE STRUCTURAL AXIS BELOW EXISTS —
#     · dropping the `atomic_cas(m, 1, 2)` upgrade after waking. The lock stays CORRECT
#       (totals exact, no hang) and the UNCONTENDED path is untouched, so the perf tripwire
#       cannot see it either; it degrades only CONTENDED throughput, turning parked waiters
#       into spinners. Measuring contended throughput reliably enough to assert on would
#       depend on core count and scheduling. Reading the source does not.
#     · an atomic_fence back on x86_64, or gone elsewhere (axis 8). The first is correct and
#       slow — the tripwire sees it only where a syscall is cheap (it went RED on a Ryzen AI 9
#       HX PRO 370, 68 ns against a bound of 45, and stayed GREEN on a Ryzen 7 5800H, 44
#       against 178) — and no x86 run can see the second.
#
# MUTATION (programs/dev/mutate.cyr runs these). CHANGELOG [6.8.0]
# mutant: x86_lock_fence lib/sync.cyr mutex_lock "        #ifndef CYRIUS_ARCH_X86\n        atomic_fence();   # acquire barrier\n        #endif\n        return 0;" => "        atomic_fence();   # acquire barrier\n        return 0;" -> "LNX: no atomic_fence on x86"
# mutant: arm_release_fence_gone lib/sync.cyr mutex_unlock "    #ifndef CYRIUS_ARCH_X86\n    atomic_fence();   # release barrier\n    #endif\n" => "" -> "LNX: all five acquire / release points fence on every architecture but x86"
# mutant: arm_alone_again lib/sync.cyr mutex_trylock "#ifndef CYRIUS_ARCH_X86" => "#ifdef CYRIUS_ARCH_AARCH64" -> "LNX: all five acquire / release points fence on every architecture but x86"
# mutant: x86_unlock_fence_mac lib/sync_macos.cyr mutex_unlock "    #ifndef CYRIUS_ARCH_X86\n    atomic_fence();   # release barrier\n    #endif\n" => "    atomic_fence();   # release barrier\n" -> "MAC: no atomic_fence on x86"
# mutant: win_fence lib/sync_windows.cyr mutex_unlock "    if (atomic_cas(m, 1, 0) == 1) { return 0; }" => "    atomic_fence();\n    if (atomic_cas(m, 1, 0) == 1) { return 0; }" -> "WIN: no atomic_fence at all"
# mutant: agnos_no_upgrade lib/sync.cyr _mutex_wait "        atomic_cas(m, 1, 2);\n        if (expired == 1 && atomic_load(m) == 2) { return 0; }\n    }\n    return 1;" => "        if (expired == 1 && atomic_load(m) == 2) { return 0; }\n    }\n    return 1;" -> "AGN: a woken waiter UPGRADES"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # axis 6 compiles in a scratch dir
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: sync_mutex_three_state: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A failed mktemp prints nothing, and with D="" every "$D/..." path below becomes ROOT-ABSOLUTE
# (/m.bin, /mt, /mt/lib) — the AGNOS CI container runs as root, so axis 6 would create /mt and
# copy lib/ into the filesystem root. It would not touch the tree; refuse to run anyway.
trap 'rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

BODY=$(awk '/^#ifdef CYRIUS_TARGET_LINUX/,/^#endif/' lib/sync.cyr)

echo "axis 1 — three states, not two:"
check "lock announces waiters by taking the cell to 2" 1 \
    "$(printf '%s\n' "$BODY" | grep -c 'atomic_cas(m, 0, 2)' || true)"
# ⛔ The un-runtime-testable one. Without this, a waiter that finds the cell at 1 can never
# mark it 2, so the holder's unlock takes the no-syscall path and the waiter spins instead
# of parking. Correct, silent, and 8x slower under contention.
check "a woken waiter UPGRADES a held cell 1->2 before re-parking" 1 \
    "$(printf '%s\n' "$BODY" | grep -c 'atomic_cas(m, 1, 2)' || true)"

echo "axis 2 — unlock has a syscall-free fast path (the entire point):"
check "unlock returns early on a successful 1->0" 1 \
    "$(printf '%s\n' "$BODY" | grep -c 'if (atomic_cas(m, 1, 0) == 1) { return 0; }' || true)"
# The wake must still be reachable for the contended case — an unlock that NEVER wakes
# strands every waiter (mutation-verified: it hangs).
check "unlock still wakes when the cell said 2" 1 \
    "$(printf '%s\n' "$BODY" | grep -c 'FUTEX_WAKE | FUTEX_PRIVATE_FLAG' || true)"

echo "axis 3 — the FUTEX_WAIT expected-value is the CONSTANT 2:"
# Never a re-read. Two independent loads of a futex word is the shape that made thread_join
# park on a value that was already stale — a permanent, silent deadlock (v6.5.8).
check "waits on the literal 2" 1 \
    "$(printf '%s\n' "$BODY" | grep -c 'FUTEX_WAIT | FUTEX_PRIVATE_FLAG, 2,' || true)"
check "no load()/re-read in the FUTEX_WAIT argument" 0 \
    "$(printf '%s\n' "$BODY" | grep -c 'FUTEX_WAIT | FUTEX_PRIVATE_FLAG, load' || true)"

# 6.7.21 — the macOS arm (v6.5.44) and the Windows arm (6.7.21: it was an SRWLOCK, which cannot
# wait with a deadline) are the same three-state lock, so the axes that cannot be seen at runtime
# hold on each of them too. This axis read "the other backends are untouched" and checked only that
# lib/sync_macos.cyr existed. CHANGELOG [6.7.21]
# 6.8.1 — and the agnos arm is one too, on a kernel that has futex#119. CHANGELOG [6.8.1]
AGN=$(awk '/^#ifdef CYRIUS_TARGET_AGNOS/,/^#endif/' lib/sync.cyr)
MAC=$(cat lib/sync_macos.cyr)
WIN=$(cat lib/sync_windows.cyr)
echo "axis 4 — the macOS, Windows and agnos arms are the same three-state lock:"
for arm in MAC WIN AGN; do
    eval "A=\$$arm"
    check "$arm: lock announces waiters by taking the cell to 2" 1 \
        "$(printf '%s\n' "$A" | grep -c 'atomic_cas(m, 0, 2)' || true)"
    check "$arm: a woken waiter UPGRADES a held cell 1->2 before re-parking" 1 \
        "$(printf '%s\n' "$A" | grep -c 'atomic_cas(m, 1, 2)' || true)"
    # The agnos arm says it the other way round: only a cell that was NOT 1 is stored and woken.
    fast='if (atomic_cas(m, 1, 0) == 1) { return 0; }'
    [ "$arm" = AGN ] && fast='if (atomic_cas(m, 1, 0) == 0) {'
    check "$arm: unlock makes no call after a successful 1->0" 1 \
        "$(printf '%s\n' "$A" | grep -cF "$fast" || true)"
done
check "AGN: parks on the literal 2 (futex#119)" 1 \
    "$(printf '%s\n' "$AGN" | grep -c 'sys_futex(m, FUTEX_WAIT, 2, ms);' || true)"
check "MAC: parks on the literal 2 (__ulock_wait)" 1 \
    "$(printf '%s\n' "$MAC" | grep -c 'sys_ulock_wait(1, m, 2, ' || true)"
check "WIN: parks on the literal 2 (WaitOnAddress's compare value)" 1 \
    "$(printf '%s\n' "$WIN" | grep -c 'store64(&cmp, 2);' || true)"
check "WIN: no SRWLOCK reroute left in the mutex (0xF008 / 0xF009 / 0xF00A = 61448-61450)" 0 \
    "$(printf '%s\n' "$WIN" | grep -cE 'syscall\((6144[89]|61450)' || true)"
check "MUTEX_SIZE stays 8 (no ABI/layout change)" 1 \
    "$(grep -c 'MUTEX_SIZE = 8' lib/sync.cyr || true)"

echo "axis 5 — runtime: contended correctness + the perf tripwire:"
"$CC" < tests/tcyr/crossos/sync_mutex_contended.tcyr > "$D/m.bin" 2>/dev/null || true
chmod +x "$D/m.bin" 2>/dev/null || true
rc=0
timeout 180 "$D/m.bin" > "$D/m.out" 2>&1 || rc=$?
check "crossos/sync_mutex_contended.tcyr exits 0 (124 = a stranded waiter)" 0 "$rc"
check "no failed assertions" 1 "$(grep -c '0 failed' "$D/m.out" || true)"

echo "axis 6 — the perf tripwire is RELATIVE and it FIRES on a syscall-per-release lock (6.6.6):"
# ⛔ It was `assert(per < 250, ...)` — an absolute ns bound set on one x86 box. Measured on
# real ecb (arm64 macOS) at 6.6.5: fast path 16-25 ns, syscall-per-release mutant 113-174 ns,
# i.e. UNDER 250 — the tripwire read GREEN on the broken lock in 10 of 10 runs. The .tcyr now
# requires pair < floor + ref/2 with all three timed in the same run (see its PERF AXIS
# note). An absolute bound would still pass the mutant check below ON THIS BOX (378 > 250),
# so the relative form is pinned structurally as well — only ecb could see the difference.
#
# MUTATION LEDGER (2026-09-19, scratch tree, this box):
#   real tree ........................................... GREEN (0 FAIL)
#   the .tcyr reverted to the 6.6.5 absolute `per < 250` .. RED — relative-form pin, the
#       no-absolute-bound pin, and "the perf assertion is the one that fired" (its message
#       differs) — 3 fails
#   bound loosened to `floor + ref * 2` ..................... RED — relative-form pin + the
#       mutant now exits 0 — 4 fails
#   the reference inflated 4x, the pinned line untouched .... RED — the mutant exits 0,
#       i.e. the runtime half catches what the structural half cannot — 3 fails
# Real hardware for the .tcyr itself (fast path GREEN, syscall-per-release mutant RED) is
# recorded in its PERF AXIS note: x86 Linux, cass, pi, ecb, ach.
T=tests/tcyr/crossos/sync_mutex_contended.tcyr
check "the bound is relative to the same run (pair < floor + ref/2)" 1 \
    "$(grep -c 'var ok = pair_ps < floor_ps + ref_ps / 2;' "$T" || true)"
check "no absolute ns bound on the pair" 0 \
    "$(grep -cE 'assert\((per|pair_ps) *< *[0-9]' "$T" || true)"
# The mutant: sync.cyr's Linux arm with unlock's fast path DELETED, so every release takes
# atomic_store + FUTEX_WAKE. Correct (no hang, exact totals) and a syscall per release.
FAST='    if (atomic_cas(m, 1, 0) == 1) { return 0; }'
mkdir -p "$D/mt"
cp -r "$ROOT/lib" "$D/mt/lib"
grep -vxF "$FAST" "$ROOT/lib/sync.cyr" > "$D/mt/lib/sync.cyr"
check "mutant applied: the fast-path line is gone from the scratch sync.cyr" 0 \
    "$(grep -cxF "$FAST" "$D/mt/lib/sync.cyr" || true)"
check "mutant applied: nothing else changed (1 line removed)" 1 \
    "$(( $(wc -l < "$ROOT/lib/sync.cyr") - $(wc -l < "$D/mt/lib/sync.cyr") ))"
( cd "$D/mt" && "$CC" < "$ROOT/$T" > "$D/mt.bin" 2>/dev/null )
if [ ! -s "$D/mt.bin" ]; then
    check "the mutant .tcyr compiled to a non-empty binary" 1 0
else
    chmod +x "$D/mt.bin"
    rc=0
    timeout 180 "$D/mt.bin" > "$D/mt.out" 2>&1 || rc=$?
    check "the mutant does not hang (124) — it is a correct lock, only slower" 1 \
        "$([ "$rc" -ne 124 ] && echo 1 || echo 0)"
    check "the mutant exits NON-zero" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
    check "the perf assertion is the one that fired" 1 \
        "$(grep -c 'FAIL: uncontended lock/unlock costs under HALF a syscall' "$D/mt.out" || true)"
    check "and nothing else fired (the preconditions and correctness hold)" 1 \
        "$(grep -c ' 1 failed' "$D/mt.out" || true)"
fi

# ⛔ 6.7.21 — mutex_timedlock's give-up, on every blocking arm. An unlock that finds the cell at 2
# clears it and wakes ONE waiter, trusting that waiter to re-acquire as 2. A timed waiter that took
# that wake and then gives up — its deadline passed and a barger took the cell first — would leave
# the cell at 1 with others parked: the barger's unlock takes the no-syscall path and they are
# stranded. So a waiter that parked gives up only once the cell reads 2 (or it takes the lock), and
# one that never parked returns at once and leaves the cell alone (a trylock's answer). The window
# is nanoseconds wide: the woken waiter's own `cas(m, 1, 2)` re-marks a cell a barger took first,
# so a waiter that gives up at once, parked or not, went GREEN on x86_64 in 30 of 30 runs of the
# T6 stress — only the source can pin it. The deadline is COMPARED with the clock, never subtracted first: `deadline - now`
# wraps for a deadline near INT64_MIN and waits for ever (T5 hangs; mutation-measured).
# MUTATION LEDGER (2026-12-14, a scratch root, this box), one FAIL each: the Linux arm's
# `parked == 0` guard disabled; the macOS give-up without the `== 2` test; the Windows deadline
# subtracted; the Windows `cas(m, 1, 2)` deleted (axis 4); a Windows mutex_lock back on the SRWLOCK
# reroute (axis 4); the macOS __ulock_wait value re-read from the cell (axis 4).
echo "axis 7 — a timed waiter gives up without stranding a waiter (6.7.21):"
LNX=$BODY
for arm in LNX MAC WIN AGN; do
    eval "A=\$$arm"
    check "$arm: a waiter that never parked answers 0 at once (no wake taken)" 1 \
        "$(printf '%s\n' "$A" | grep -c 'if (parked == 0) { return 0; }' || true)"
    check "$arm: a waiter that parked gives up only with the cell at 2" 1 \
        "$(printf '%s\n' "$A" | grep -c 'if (expired == 1 && atomic_load(m) == 2) { return 0; }' || true)"
    check "$arm: the deadline is compared with the clock, never subtracted first" 1 \
        "$(printf '%s\n' "$A" | grep -c 'if (deadline <= now) {' || true)"
done

# 6.8.0 — which architecture fences. On x86_64 atomic_cas is `lock cmpxchg`, a full barrier whether
# it swaps or not, so an atomic_fence (an `mfence`) beside it orders nothing more and was 80 % of
# the uncontended pair; on aarch64 it is ldaxr / stlxr and the `dmb ish` stays. The five points:
# mutex_lock, mutex_trylock, mutex_timedlock, the end of _mutex_wait, mutex_unlock.
echo "axis 8 — no fence on x86, all of them on every other architecture (6.8.0, 6.8.1):"
for arm in LNX MAC; do
    eval "A=\$$arm"
    total=$(printf '%s\n' "$A" | grep -cE '^ *atomic_fence\(\);' || true)
    gated=$(printf '%s\n' "$A" | grep -E -B1 '^ *atomic_fence\(\);' | grep -cE '^ *#ifndef CYRIUS_ARCH_X86$' || true)
    check "$arm: all five acquire / release points fence on every architecture but x86" 5 "$gated"
    check "$arm: no atomic_fence on x86" 0 "$((total - gated))"
done
for arm in WIN AGN; do
    eval "A=\$$arm"
    check "$arm: no atomic_fence at all (the target is x86_64 only)" 0 \
        "$(printf '%s\n' "$A" | grep -cE '^ *atomic_fence\(\);' || true)"
done

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: sync-mutex-three-state — syscall-free uncontended, waiters tracked, no lost wakeup"
    exit 0
fi
echo "FAIL: sync-mutex-three-state — $fails assertion(s) failed"
exit 1
