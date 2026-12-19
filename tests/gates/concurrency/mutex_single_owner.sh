#!/bin/sh
# tests/gates/concurrency/mutex_single_owner.sh — v6.3.44 single-owner mutex gate.
#
# mutex_new/lock/trylock/timedlock/unlock + MUTEX_SIZE live in exactly ONE module — lib/sync.cyr,
# the purpose-built "lock alone" backend-routing module. Before v6.3.44,
# lib/thread.cyr (Linux/macOS futex), lib/thread_win.cyr (SRWLOCK) and
# lib/thread_agnos.cyr (no-op) EACH carried their own copy, so any consumer
# linking both `thread` and `sync` (sync arrives transitively via
# alloc/atomic/patra) saw 3 `duplicate fn 'mutex_*'` warnings, and a silent
# link-order winner if the impls ever drifted (issue
# 2026-07-03-duplicate-mutex-fns-thread-vs-sync-stdlib). thread*.cyr now delegate
# to sync.cyr (include at the top of thread.cyr) and include-once dedup collapses
# the both-included case to one definition.
#
# Asserts:
#   (1) a unit including BOTH lib/thread.cyr and lib/sync.cyr emits ZERO
#       `duplicate fn 'mutex_*'` warnings (the reported bug);
#   (2) mutex is still functional — 4 threads x 20000 locked increments, all released at
#       once, count exactly 80000 (exit 42), proving the delegated Linux futex
#       lock still guards the critical section (no lost updates);
#   (3) thread.cyr ALONE (no explicit sync include) still resolves mutex_*
#       transitively via sync;
#   (4) source integrity — no lib/*.cyr but sync.cyr and its arms (sync_macos, sync_windows)
#       DEFINES one of the mutex_* fns lib/sync.cyr defines (mutex_new, _lock, _trylock, _timedlock,
#       _unlock: the names are read from it), and thread.cyr includes lib/sync.cyr.
#
# 6.7.22 (test-suite pass D) — a mutex_lock that does nothing passed axis (2) in 6 of 40 runs: 1000
# increments end before the next thread starts, and the count was read mod 256. The workers wait for
# one start flag, run 20000 each, and the total is compared whole: red in 1000 of 1000 runs. Axis (4)
# read `mutex_new` in three files; a copy in thread_macos.cyr, or of the lock alone, passed.
# The mutants: a second definition beside the include, a lock that does nothing, the include gone,
# and a copy of the lock, of the trylock and of the timed lock in an arm no Linux build compiles.
# CHANGELOG [6.7.22]
# mutant: second_owner lib/thread.cyr - "include \"lib/sync.cyr\"\n" => "include \"lib/sync.cyr\"\nfn mutex_new(): i64 { var m = alloc(MUTEX_SIZE); store64(m, 0); return m; }\n" -> "(1) duplicate-fn warnings still present"
# mutant: lock_does_nothing lib/sync.cyr mutex_lock "    # Fast path — free → held-without-waiters.\n" => "    return 0;\n" -> "(2) contended counter"
# mutant: sync_not_included lib/thread.cyr - "include \"lib/sync.cyr\"\n" => "" -> "(3) thread-alone compile failed"
# mutant: macos_arm_copy lib/thread_macos.cyr - "include \"lib/mmap.cyr\"\n" => "include \"lib/mmap.cyr\"\nfn mutex_lock(m): i64 { return 0; }\n" -> "(4) lib/thread_macos.cyr defines a mutex fn"
# mutant: macos_arm_trylock lib/thread_macos.cyr - "include \"lib/mmap.cyr\"\n" => "include \"lib/mmap.cyr\"\nfn mutex_trylock(m): i64 { return 1; }\n" -> "(4) lib/thread_macos.cyr defines a mutex fn"
# mutant: windows_arm_timedlock lib/thread_win.cyr - "include \"lib/freelist.cyr\"\n" => "include \"lib/freelist.cyr\"\nfn mutex_timedlock(m, d): i64 { return 1; }\n" -> "(4) lib/thread_win.cyr defines a mutex fn"
set -u
cd "$(dirname "$0")/../../.." || exit 2
CYCC="${CYCC:-build/cycc}"
[ -x "$CYCC" ] || { echo "FAIL: mutex_single_owner: $CYCC missing"; exit 1; }
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "FAIL: mutex_single_owner: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$TMP"' EXIT
rc=0

# (1) both included -> no duplicate mutex warnings
cat > "$TMP/both.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/atomic.cyr"
include "lib/alloc.cyr"
include "lib/mmap.cyr"
include "lib/sync.cyr"
include "lib/thread.cyr"
fn main(): i64 { var m = mutex_new(); mutex_lock(m); mutex_unlock(m); return 0; }
EOF
"$CYCC" < "$TMP/both.cyr" > "$TMP/both.bin" 2> "$TMP/both.err" || { printf 'mutex_single_owner: both-included compile failed\n' >&2; cat "$TMP/both.err" >&2; rc=1; }
if grep -q "duplicate fn 'mutex" "$TMP/both.err"; then
    printf 'mutex_single_owner: FAIL (1) duplicate-fn warnings still present:\n' >&2
    grep "duplicate fn 'mutex" "$TMP/both.err" >&2
    rc=1
fi

# (2) mutex still guards the critical section under contention
cat > "$TMP/ctr.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/atomic.cyr"
include "lib/alloc.cyr"
include "lib/mmap.cyr"
include "lib/thread.cyr"
var g_m = 0;
var g_ctr = 0;
var g_go = 0;
fn worker(a): i64 {
    while (atomic_load(&g_go) == 0) { }
    var i = 0;
    while (i < 20000) { mutex_lock(g_m); g_ctr = g_ctr + 1; mutex_unlock(g_m); i = i + 1; }
    return 0;
}
fn main(): i64 {
    g_m = mutex_new();
    var t0 = thread_create(&worker, 0);
    var t1 = thread_create(&worker, 0);
    var t2 = thread_create(&worker, 0);
    var t3 = thread_create(&worker, 0);
    atomic_store(&g_go, 1);
    thread_join(t0); thread_join(t1); thread_join(t2); thread_join(t3);
    if (g_ctr == 80000) { return 42; }
    return 1;
}
EOF
if "$CYCC" < "$TMP/ctr.cyr" > "$TMP/ctr.bin" 2> "$TMP/ctr.err"; then
    chmod +x "$TMP/ctr.bin"
    # The probe's exit IS the answer (42): `got=0; … || got=$?`, or bash -eo pipefail ends the
    # gate there with no verdict. CHANGELOG [6.7.19]
    got=0; timeout 60 "$TMP/ctr.bin" || got=$?
    if [ "$got" -ne 42 ]; then
        printf 'mutex_single_owner: FAIL (2) contended counter: exit %s, want 42 (1 = updates lost, 124 = a stranded thread)\n' "$got" >&2
        rc=1
    fi
else
    printf 'mutex_single_owner: FAIL (2) contention program compile failed\n' >&2
    cat "$TMP/ctr.err" >&2; rc=1
fi

# (3) thread.cyr alone still resolves mutex_* (via transitive sync)
cat > "$TMP/alone.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/atomic.cyr"
include "lib/alloc.cyr"
include "lib/mmap.cyr"
include "lib/thread.cyr"
fn main(): i64 { var m = mutex_new(); mutex_lock(m); mutex_unlock(m); if (m == 0) { return 1; } return 42; }
EOF
if "$CYCC" < "$TMP/alone.cyr" > "$TMP/alone.bin" 2> "$TMP/alone.err"; then
    chmod +x "$TMP/alone.bin"; got=0; "$TMP/alone.bin" || got=$?
    [ "$got" -eq 42 ] || { printf 'mutex_single_owner: FAIL (3) thread-alone mutex = %s, want 42\n' "$got" >&2; rc=1; }
else
    printf 'mutex_single_owner: FAIL (3) thread-alone compile failed\n' >&2; cat "$TMP/alone.err" >&2; rc=1
fi

# (4) source integrity: the sync modules alone define the mutex; thread.cyr includes sync
owned=$(sed -nE 's/^[[:space:]]*(public |pub )?fn (mutex_[a-z0-9_]+)\(.*/\2/p' lib/sync.cyr | LC_ALL=C sort -u | tr '\n' '|')
for m in new lock trylock timedlock unlock; do
    case "|$owned" in *"|mutex_$m|"*) ;; *) printf 'mutex_single_owner: FAIL (4) read no mutex_%s in lib/sync.cyr\n' "$m" >&2; rc=1 ;; esac
done
nlib=0
for f in lib/*.cyr; do
    nlib=$((nlib + 1))
    case "$f" in lib/sync.cyr|lib/sync_macos.cyr|lib/sync_windows.cyr) continue ;; esac
    if grep -qE '^[[:space:]]*(public |pub |private )?fn ('"${owned%|}"')\(' "$f"; then
        printf 'mutex_single_owner: FAIL (4) %s defines a mutex fn (lib/sync.cyr owns it)\n' "$f" >&2
        rc=1
    fi
done
[ "$nlib" -ge 50 ] || { printf 'mutex_single_owner: FAIL (4) only %s lib/*.cyr read (floor 50)\n' "$nlib" >&2; rc=1; }
grep -q 'include "lib/sync.cyr"' lib/thread.cyr || { printf 'mutex_single_owner: FAIL (4) lib/thread.cyr does not include lib/sync.cyr\n' >&2; rc=1; }

if [ "$rc" -eq 0 ]; then
    printf 'PASS: mutex_single_owner — single owner, no dup warnings, lock correct\n'
else
    printf 'FAIL: mutex_single_owner — see the FAIL lines above\n'
fi
exit "$rc"
