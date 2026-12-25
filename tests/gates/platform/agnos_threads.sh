#!/bin/sh
# agnos_threads.sh — 6.8.1. lib/thread_agnos.cyr is a REAL thread backend on a kernel that has threads
# (agnos 1.58.0: thread_create#117, thread_exit#118, futex#119, thread_self#120) and 6.8.0's serial one,
# the body run inline, on a kernel that does not. One binary, asked at start-up.
#
# THE DEFECT. Through 6.8.0 every agnos thread ran inline inside thread_create, mutex_lock was a store, a
# full channel answered -1 and thread-local slots were one static array. agnos 1.58.0 gave ring 3 threads
# and none of it could reach them (issues/archived/2026-12-21-agnos-sys-thread-117-120-peers.md).
#
# HOW IT RUNS WITHOUT AGNOS. tests/fixtures/agnos_threads_kernel.cyr runs the agnos program under ptrace
# and answers its calls with Linux's own (clone, futex, munmap ...): the threads are real, they interleave,
# and a touch of an unmapped stack faults. It also holds the program to the kernel's contract (`bad`):
# the descriptor, no munmap under a live thread, nothing but thread_exit after the thread's own stack went.
# `slots` 0 is a kernel before 1.58.0. agnos's scheduler itself is not here: the release ran this unit's
# corpus on the released kernels in qemu.
#
# AXES
#   1  the wrappers' registers, against the scripted kernel (tests/fixtures/agnos_sctrace.cyr)
#   2  the shared thread corpus on a kernel with threads: green, threads made, no contract broken
#      (a test that ends in `syscall(60, r)` runs its main twice here, for 60 is not exit on agnos: sys_exit)
#   3  the same binaries on a kernel without: green, no thread made
#   4  what only agnos has: the machine's slot table running out, the detached exit that unmaps its own
#      stack, the overrun words, a thread_create nobody primed (a raw thread's slots), a forked child
#      that got its dead grandparent's pid back, and one forked while the lists' lock was held; a
#      thread-local slot outside 0 .. 127 (6.8.3)
#   5  the stand-in kernel itself: what it must not call broken, what it must, and its own table
#
# EVERY WAIT IS FOR THE THING ITSELF, never for a while. 5 of 24 runs on two contended CPUs were red before
# 6.8.1 shipped, for four reasons, and the library was none of them: a thread's body has counted long before
# the thread is gone (`alive` below waits for that), a thread in mutex_lock uses its stack for one more turn
# before it sleeps (`stand` uses none), and the stand-in took a thread that had unmapped its stack for one
# that stood on it, and kept the entries of ended threads.
#
# mutant: never_asks lib/syscalls_x86_64_agnos.cyr _agnos_threads "        if (sys_thread_self(THS_TID, 0) >= 0) { v = 1; }" => "" -> "threads made"
# mutant: rsp_at_top lib/thread_agnos.cyr _thr_start "    store64(&d + 8, slots - 8);" => "    store64(&d + 8, slots);" -> "contract"
# mutant: free_at_detach lib/thread_agnos.cyr _thr_reap "if (load64(r + _THR_STATE) != _THR_FREE && load32(r) == 0) {" => "if (load64(r + _THR_STATE) != _THR_FREE && (load32(r) == 0 || load64(r + _THR_STATE) == _THR_DETACHED)) {" -> "threads"
# mutant: detached_leaks lib/thread_agnos.cyr _thr_entry "if (spare == 1 && load64(u + _THU_USED) == 1 << load64(r + _THR_INDEX)) {" => "if (spare == 2) {" -> "a detached burst gives its mappings back"
# mutant: no_overrun_test lib/thread_agnos.cyr _thr_entry "if (load64(lo) != _THR_GUARD_WORD || load64(lo + 8) != _THR_GUARD_WORD) {" => "if (load64(lo) == 1) {" -> "a stack overrun ends the program with 70"
# mutant: refused_slot_kept lib/thread_agnos.cyr _thr_start "        store64(r, 0);\n        store64(r + _THR_STATE" => "        store64(r, 1);\n        store64(r + _THR_STATE" -> "a refused thread_create costs no stack"
# mutant: shared_slots lib/thread_agnos.cyr _thr_start "    store64(&d + 24, slots);" => "    store64(&d + 24, &_tlocal_agnos);" -> "threads"
# mutant: fork_unmarked lib/syscalls_x86_64_agnos.cyr sys_fork "if (pid == 0) { _agnos_forks = _agnos_forks + 1; }" => "" -> "a forked child with a pid the lists know"
# mutant: fork_exit_locks lib/thread_agnos.cyr _thr_entry "== _THR_DETACHED && _thr_pid == _thr_me()) {" => "== _THR_DETACHED) {" -> "a forked child leaves a detached body"
# mutant: fork_join_locks lib/thread_agnos.cyr thread_join "    if (_thr_pid != _thr_me()) { return 0; }\n" => "" -> "a forked child joins a thread that had ended"
# mutant: unmaps_in_use lib/thread_agnos.cyr _thr_reap "        if (e != mine && load64(e + _THU_BASE) != 0 && load64(e + _THU_USED) == 0) {" => "        if (e != mine && load64(e + _THU_BASE) != 0) {" -> "the kernel's contract holds"
# mutant: stands_on_the_gone tests/fixtures/agnos_threads_kernel.cyr _k_stack_in "load64(t + T_GONE) == 0 && " => "" -> "a mapping handed out again after its thread unmapped it"
# mutant: blind_to_a_live_stack tests/fixtures/agnos_threads_kernel.cyr _k_stack_in "{ hit = 1; }" => "{ hit = 0; }" -> "a munmap under a thread that stands there is still a broken contract"
# mutant: ended_threads_kept tests/fixtures/agnos_threads_kernel.cyr _k_ended "if (w != load64(t)) {" => "if (w == 1) {" -> "threads that have ended take no room"
# mutant: slot_not_looked_at lib/thread_local.cyr thread_local_get "    if (slot < 0 || slot >= _TLOCAL_MAX_SLOTS) { _tlocal_bad_slot(); }\n    #ifdef CYRIUS_TARGET_MACOS" => "    #ifdef CYRIUS_TARGET_MACOS" -> "thread_local_get(128) on the first thread"
# mutant: futex_no_wake lib/sync.cyr mutex_unlock "        sys_futex(m, FUTEX_WAKE, 1, 0);" => "        sys_sched_yield();" -> "threads"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 2
if [ "$(uname -s)" != Linux ] || [ "$(uname -m)" != x86_64 ]; then
    echo "SKIP: agnos_threads: the thread kernel is a Linux x86_64 ptrace program and this host is $(uname -s) $(uname -m)"
    exit 77
fi
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: agnos_threads: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
fails=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}
least() {
    if [ "${3:-0}" -ge "$2" ] 2>/dev/null; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected at least $2, got [${3:-}]"; fails=$((fails + 1)); fi
}
tool() {
    "$CC" < "tests/fixtures/$1.cyr" > "$T/$2" 2>"$T/$2.err" && chmod +x "$T/$2" || {
        echo "FAIL: agnos_threads: tests/fixtures/$1.cyr did not build"; head -3 "$T/$2.err"; exit 1; }
}
tool agnos_sctrace sct
tool agnos_threads_kernel kern
# ends <name> <status> <row>: how the last run ended, and when that is wrong, what it said.
ends() {
    check "$3" "$2" "$rc"
    [ "$rc" = "$2" ] || grep -E 'FAIL|agnos_threads_kernel:' "$T/$1.out" | head -4 || true
}
# agnos <name> <source>: the source built for agnos.
agnos() {
    CYRIUS_TARGET_AGNOS=1 "$CC" < "$2" > "$T/$1" 2>"$T/$1.err" || {
        echo "  FAIL: $1 did not build for agnos"; grep -E '^error' "$T/$1.err" | head -3; fails=$((fails + 1)); }
    chmod +x "$T/$1"
}
# run <name> <slots>: its exit status in $rc, its report's fields through `rep`.
run() {
    rc=0
    timeout 60 "$T/kern" "$2" "$T/$1" "$T/$1.rep" > "$T/$1.out" 2>&1 || rc=$?
}
rep() { sed -n "s/.*$2 \([0-9]*\).*/\1/p" "$T/$1.rep"; }

echo "axis 1 — the wrappers' registers:"
cat > "$T/regs.cyr" <<'SRC'
include "lib/syscalls.cyr"
sys_futex(4096, FUTEX_WAIT, 7, 250);
sys_futex(4100, FUTEX_WAKE, 1, 0);
sys_thread_self(THS_SET_FS, 8192);
sys_thread_create(12288);
sys_thread_exit();
sys_exit(0);
SRC
agnos regs "$T/regs.cyr"
"$T/sct" "$T/regs" plain > "$T/regs.log" 2>&1 || true
line() { sed -n "s/^sc $1 //p" "$T/regs.log" | sed -n "$2p"; }
check "sys_futex(u, FUTEX_WAIT, 7, 250) is #119(u, 0, 7, a4 = 250)" "4096 0 7 250" "$(line 119 1)"
check "sys_futex(u, FUTEX_WAKE, 1, 0) is #119(u, 1, 1, a4 = 0)" "4100 1 1 0" "$(line 119 2)"
check "sys_thread_self(THS_SET_FS, v) is #120(1, v)" "1 8192" "$(line 120 1 | cut -d' ' -f1-2)"
check "sys_thread_create(d) is #117(d, 40)" "12288 40" "$(line 117 1 | cut -d' ' -f1-2)"
check "sys_thread_exit() is #118, once" "1" "$(grep -c '^sc 118 ' "$T/regs.log" || true)"

echo "axis 2 — the thread corpus on a kernel with threads:"
CORPUS="thread_runs_concurrently thread_spawn thread_detach thread_churn_flat chan_blocking_threads
    sync_mutex_trylock_timedlock thread_local_many_live_threads thread_local_survives_alloc_reset
    thread_local_churn_keeps_slots alloc_thread_safe thread_safety freelist_thread_safe sync_mutex_contended
    thread_join_single_load threads thread_local_alloc_bounded_by_storage sankoch_concurrent_codecs"
n=0
for t in $CORPUS; do
    f=$(find tests/tcyr -name "$t.tcyr")
    [ -n "$f" ] || { echo "  FAIL: $t.tcyr is gone from tests/tcyr — the corpus list is stale"; fails=$((fails + 1)); continue; }
    n=$((n + 1))
    agnos "$t" "$f"
    slots=48
    [ "$t" != thread_churn_flat ] || slots=41          # its TCF_BATCH threads and the first one: it needs no more
    run "$t" "$slots"
    ends "$t" 0 "$t: green with threads"
    check "$t: the kernel's contract holds" 0 "$(rep "$t" bad)"
    least "$t: threads made" 1 "$(rep "$t" threads)"
done
least "the corpus list was read" 16 "$n"

echo "axis 3 — the same binaries on a kernel without threads:"
for t in thread_runs_concurrently thread_spawn thread_detach chan_blocking_threads sync_mutex_trylock_timedlock \
    alloc_thread_safe thread_local_churn_keeps_slots freelist_thread_safe sync_mutex_contended thread_join_single_load \
    threads; do
    run "$t" 0
    ends "$t" 0 "$t: green without"
    check "$t: no thread made" 0 "$(rep "$t" threads)"
done

echo "axis 4 — what only agnos has:"
cat > "$T/prelude" <<'SRC'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/chrono.cyr"
include "lib/thread.cyr"
include "lib/thread_local.cyr"
var go = 0;
var n = 0;
var bad = 0;
fn hold(a): i64 { atomic_fetch_add(&n, 1); while (atomic_load(&go) == 0) { sleep_ms(1); } return 0; }
fn quick(a): i64 { atomic_fetch_add(&n, 1); return 0; }
fn wait_n(want): i64 { while (atomic_load(&n) < want) { sleep_ms(1); } return 0; }
fn must(ok, code): i64 { if (ok == 0) { sys_exit(code); } return 0; }
# The library's threads that are not over: a body that has counted in `n` is, its thread may not be.
fn alive(): i64 {
    var k = 0;
    var r = _thr_list;
    while (r != 0) { if (load32(r) != 0) { k += 1; } r = load64(r + _THR_NEXT); }
    return k;
}
# A thread's body: writes 1 at `p`, then sleeps on it for good. From that write on it uses no stack.
fn stand(p): i64 {
    asm {
        param_load(rdi, 0);
        0x48; 0xC7; 0x07; 0x01; 0x00; 0x00; 0x00;  # mov qword [rdi], 1
        0xB8; 0x77; 0x00; 0x00; 0x00;              # mov eax, 119     ; futex(p, FUTEX_WAIT, 1, no limit)
        0x31; 0xF6;                                # xor esi, esi
        0xBA; 0x01; 0x00; 0x00; 0x00;              # mov edx, 1
        0x49; 0xC7; 0xC2; 0xFF; 0xFF; 0xFF; 0xFF;  # mov r10, -1
        0x0F; 0x05;                                # syscall
        0xEB; 0xE9;                                # jmp to the mov eax
    }
    return 0;
}
SRC
# 9 slots: the first thread and eight more.
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/full.cyr"
var hs: i64[16];
var made = 0;
for (var i = 0; i < 12; i += 1) { hs[made] = thread_create(&hold, i); if (hs[made] != 0) { made += 1; } }
must(made == 8, 1);
wait_n(8);
must(thread_create(&quick, 0) == 0, 2);
must(thread_create_detached(&quick, 0) == 0, 3);
atomic_store(&go, 1);
thread_join(hs[0]);
var h = thread_create(&quick, 0);
must(h != 0, 4);
thread_join(h);
for (var j = 1; j < 8; j += 1) { thread_join(hs[j]); }
sys_exit(0);
SRC
agnos full "$T/full.cyr"
run full 9
ends full 0 "a refused thread_create answers 0, and one ended thread frees a slot"
check "the refusals are the kernel's -11" 6 "$(rep full refused)"
check "never more live than the kernel has slots for, however late a new thread is seen (6.8.1)" 9 "$(rep full peak)"
check "a refused thread_create costs no stack: the heap, the free lists, two of stacks and the empty one kept" 5 \
    "$(sed -n 's,.*maps [0-9]*/\([0-9]*\) .*,\1,p' "$T/full.rep")"
# Four stacks are one mapping, and the fifth is alone in another. The four are over first, so the fifth finds an
# empty mapping kept already and takes its own along.
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/burst.cyr"
var last = 0;
fn until(p): i64 { atomic_fetch_add(&n, 1); while (atomic_load(p) == 0) { sleep_ms(1); } return 0; }
for (var r = 0; r < 5; r += 1) {
    atomic_store(&n, 0);
    atomic_store(&go, 0);
    atomic_store(&last, 0);
    for (var i = 0; i < 4; i += 1) { must(thread_create_detached(&until, &go) == 1, 1); }
    must(thread_create_detached(&until, &last) == 1, 1);
    wait_n(5);
    atomic_store(&go, 1);
    while (alive() > 1) { sleep_ms(1); }
    atomic_store(&last, 1);
    while (alive() > 0) { sleep_ms(1); }
}
sys_exit(0);
SRC
agnos burst "$T/burst.cyr"
run burst 48
ends burst 0 "detached bursts run to their end"
check "and break no contract" 0 "$(rep burst bad)"
check "a detached burst gives its mappings back: one thread of each unmapped its own stack" 5 "$(rep burst gone)"
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/over.cyr"
fn deep(k): i64 {
    var pad[4096];
    var i = 0;
    while (i < 4096) { store64(&pad + i, k); i = i + 8; }
    if (k == 0) { return 0; }
    return deep(k - 1) + load64(&pad) - k;
}
fn body(k): i64 { deep(k); atomic_fetch_add(&n, 1); return 0; }
var here = 0;
var below = thread_create(&stand, &here);  # the stack below: the overrun meets mapped memory, and nobody uses it
while (atomic_load(&here) == 0) { sleep_ms(1); }
var h = thread_create(&body, 100);         # 400 KB of 512
thread_join(h);
must(n == 1, 1);
h = thread_create(&body, 130);             # 520 KB
thread_join(h);
sys_exit(2);
SRC
agnos over "$T/over.cyr"
run over 48
ends over 70 "a stack overrun ends the program with 70 (400 KB of 512 fit)"
check "and says which limit it broke" 1 "$(grep -c 'overran its THREAD_STACK_SIZE bytes' "$T/over.out" || true)"
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/raw.cyr"
fn raw(a): i64 {
    if (thread_local_init() != 1 || thread_local_get(20) != 0) { atomic_fetch_add(&bad, 1); }
    thread_local_set(20, a);
    atomic_fetch_add(&n, 1);
    wait_n(2);
    if (thread_local_get(20) != a) { atomic_fetch_add(&bad, 1); }
    sys_thread_exit();
    return 0;
}
thread_local_init();
thread_local_set(20, 55);
var stk = sys_mmap(2097152);
var w0 = 0;
var w1 = 0;
var d[40];
store64(&d, &raw);
store64(&d + 8, stk + 262144 - 8);
store64(&d + 16, 7);
store64(&d + 24, 0);
store64(&d + 32, &w0);
must(sys_thread_create(&d) > 0, 1);
store64(&d + 8, stk + 524288 - 8);
store64(&d + 16, 9);
store64(&d + 32, &w1);
must(sys_thread_create(&d) > 0, 2);
while (atomic_load(&w0) != 0 || atomic_load(&w1) != 0) { sleep_ms(1); }
must(bad == 0, 3);
must(thread_local_get(20) == 55, 4);
sys_exit(0);
SRC
agnos raw "$T/raw.cyr"
run raw 48
ends raw 0 "a raw thread with no FS base gets slots of its own from thread_local_init"
# 6.8.3: a slot outside 0 .. 127, thread_local_alloc's -1 among them, ends the program from the first thread (its
# slots are the static array until a second one starts) and from a worker (at its FS base).
for c in "first thread_local_set(0-1,0)" "first thread_local_get(128)" "worker thread_local_set(128,0)" "worker thread_local_get(0-1)"; do
    who=${c%% *}; call=${c#* }
    { cat "$T/prelude"; echo "fn past(a): i64 { $call; return 0; }"
      if [ "$who" = first ]; then echo 'past(0);'; else echo 'thread_join(thread_create(&past, 0));'; fi
      echo 'sys_exit(11);'; } > "$T/past.cyr"
    agnos past "$T/past.cyr"
    run past 48
    ends past 70 "a slot outside the range: $call on the $who thread ends the program with 70 (11: it was let through)"
    check "and says so" 1 "$(grep -c 'refused: a slot outside 0 .. 127' "$T/past.out" || true)"
done
# A pid is a slot of agnos's table and is given out again: after a double fork the grandchild has the pid of
# the process that started the threads (measured on 1.58.2: 7 and 7). The child writes that pid by hand here.
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/again.cyr"
thread_join(thread_create(&quick, 0));
mutex_lock(&_thr_mtx);                     # another thread is inside thread_create at the fork
var p = sys_fork();
if (p == 0) {
    _thr_pid = (_thr_pid & 0xFFFFFFFF00000000) | sys_getpid();
    var h = thread_create(&quick, 0);
    must(h != 0, 3);
    thread_join(h);
    sys_exit(7);
}
var s = sys_waitpid(p);
while (s == 0 - 2) { sleep_ms(10); s = sys_waitpid(p); }
sys_exit(WEXITSTATUS(s));
SRC
agnos again "$T/again.cyr"
run again 48
ends again 7 "a forked child with a pid the lists know starts afresh (124 = its first thread_create hung)"
# A fork copies one thread, and the lock as whoever else was in thread_create or thread_join held it. On agnos
# 1.58.2, 4 CPUs, two threads creating and joining beside the forks: 20 of 41 such children never ended.
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/kidend.cyr"
var pid = 0;
fn forks(a): i64 {
    while (atomic_load(&go) == 0) { sleep_ms(1); }
    var p = sys_fork();
    if (p == 0) { return 0; }
    atomic_store(&pid, p);
    return 0;
}
must(thread_create_detached(&forks, 0) == 1, 1);
mutex_lock(&_thr_mtx);
atomic_store(&go, 1);
while (atomic_load(&pid) == 0) { sleep_ms(1); }
mutex_unlock(&_thr_mtx);
var s = sys_waitpid(pid);
while (s == 0 - 2) { sleep_ms(10); s = sys_waitpid(pid); }
sys_exit(WEXITSTATUS(s));
SRC
agnos kidend "$T/kidend.cyr"
run kidend 48
ends kidend 0 "a forked child leaves a detached body, the lists' lock held at the fork (124 = it hung)"
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/kidjoin.cyr"
var h = thread_create(&quick, 0);
while (thread_is_done(h) == 0) { sleep_ms(1); }
mutex_lock(&_thr_mtx);
var p = sys_fork();
if (p == 0) {
    thread_join(h);
    must(thread_join(thread_create(&quick, 0)) == 0 && n == 2, 3);
    sys_exit(7);
}
var s = sys_waitpid(p);
while (s == 0 - 2) { sleep_ms(10); s = sys_waitpid(p); }
sys_exit(WEXITSTATUS(s));
SRC
agnos kidjoin "$T/kidjoin.cyr"
run kidjoin 48
ends kidjoin 7 "a forked child joins a thread that had ended, that lock held, and starts one (124 = it hung)"

echo "axis 5 — the stand-in kernel itself:"
# `leaves` unmaps the stack it stands on, says so, and is held there, before its thread_exit, for as long as a
# scheduler could hold it. The next mmap answers the same range (Linux's does; 2 = it did not).
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/reuse"
fn leaves(rec): i64 {
    asm {
        param_load(rbx, 0);
        0x48; 0x8B; 0x3B;                                # mov rdi, [rbx]         ; the mapping
        0x48; 0x8B; 0x73; 0x08;                          # mov rsi, [rbx + 8]     ; its size
        0xB8; 0x1C; 0x00; 0x00; 0x00;                    # mov eax, 28            ; munmap
        0x0F; 0x05;                                      # syscall
        0x48; 0xC7; 0x43; 0x10; 0x01; 0x00; 0x00; 0x00;  # mov qword [rbx + 16], 1
        0xF3; 0x90;                                      # pause
        0x48; 0x83; 0x7B; 0x18; 0x00;                    # cmp qword [rbx + 24], 0
        0x74; 0xF7;                                      # je to the pause
        0xB8; 0x76; 0x00; 0x00; 0x00;                    # mov eax, 118           ; thread_exit
        0x0F; 0x05;                                      # syscall
        0x0F; 0x0B;                                      # ud2
    }
    return 0;
}
var stk = sys_mmap(2097152);
var rec: i64[4];
rec[0] = stk;
rec[1] = 2097152;
rec[2] = 0;
rec[3] = 0;
var w0 = 0;
var w1 = 0;
fn start(entry, arg, word): i64 {
    var d[40];
    store64(&d, entry);
    store64(&d + 8, stk + 524288 - 8);
    store64(&d + 16, arg);
    store64(&d + 24, 0);
    store64(&d + 32, word);
    return sys_thread_create(&d);
}
must(start(&leaves, &rec, &w0) > 0, 1);
while (atomic_load(&rec + 16) == 0) { sleep_ms(1); }
must(sys_mmap(2097152) == stk, 2);
SRC
{ cat "$T/reuse"; cat <<'SRC'; } > "$T/reused.cyr"
must(sys_munmap(stk, 2097152) == 0, 3);
atomic_store(&rec + 24, 1);
while (atomic_load(&w0) != 0) { sleep_ms(1); }
sys_exit(0);
SRC
agnos reused "$T/reused.cyr"
run reused 48
ends reused 0 "a mapping handed out again after its thread unmapped it is its new owner's to unmap, the thread not gone yet"
{ cat "$T/reuse"; cat <<'SRC'; } > "$T/under.cyr"
var here = 0;
must(start(&stand, &here, &w1) > 0, 3);
while (atomic_load(&here) == 0) { sleep_ms(1); }
must(sys_munmap(stk, 2097152) == 0, 4);
sys_exit(0);
SRC
agnos under "$T/under.cyr"
run under 48
ends under 99 "a munmap under a thread that stands there is still a broken contract, in the same range"
check "and it is the only one" "1 1" "$(rep under bad) $(grep -c 'a munmap under a live thread' "$T/under.out" || true)"
# Seventy processes, each a child of the last. The first thread of each starts a second and leaves, and Linux
# reports it only once the second is over: 70 threads alive, 70 more that have ended and were not reported.
{ cat "$T/prelude"; cat <<'SRC'; } > "$T/chain.cyr"
fn link(k): i64 {
    if (k == 0) { sys_exit(7); }
    var p = sys_fork();
    if (p == 0) {
        must(thread_create_detached(&link, k - 1) == 1, 3);
        sys_thread_exit();
    }
    must(p > 0, 4);
    var s = sys_waitpid(p);
    while (s == 0 - 2) { sleep_ms(1); s = sys_waitpid(p); }
    sys_exit(WEXITSTATUS(s));
    return 0;
}
must(thread_create_detached(&link, 69) == 1, 3);
sys_thread_exit();
SRC
agnos chain "$T/chain.cyr"
run chain 100
ends chain 7 "threads that have ended take no room in the stand-in's table, reported or not"

echo ""
if [ "$fails" = 0 ]; then
    echo "PASS: agnos_threads — concurrent on a kernel with threads, serial on one without, stacks given back"
    exit 0
fi
echo "FAIL: agnos_threads — $fails check(s) failed"
exit 1
