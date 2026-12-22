# The global allocator's spinlock still runs two `mfence`s on x86_64 — open (performance) — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane base, wave 1; BS-5, commit `226a17775`, with the review fix `a8e0abc18` and BS-9, `03ac0f773`, which makes the 8-thread test's rows named skips on cx, where `thread_create` starts no thread. `_alloc_lock_acquire` and `_alloc_lock_release` call no `atomic_fence()` on x86_64 (Linux, macOS, Windows, agnos): 98 -> 86 B and 70 -> 65 B, two out-of-line `mfence`s fewer per allocation in a threaded program. aarch64 keeps its `dmb ish` pair, its code byte-identical (cycc-native-aarch64, the aarch64-hosted cross compiler, the arm64 Mach-O compiler, the test as aarch64 ELF and Mach-O). No user decision (a performance fix); the agent default a6 writes the lock in the form 6.8.1's fail-closed sweep keeps: the spin and the store outside every arch ladder, each fence under `#ifndef CYRIUS_ARCH_X86`, the acquire arm keeping its own `return 0` so aarch64 stays byte-identical. The comment's two stale claims are gone, and every read of the allocator's state outside the lock is listed and judged (alloc_used, the scope and thread pre-checks, alloc_init's `_heap_base` test, sankoch's stranded-arena test, the reset counters, the default allocator's publish). Rows: tests/gates/concurrency/atomic_acquire_release_lowered.sh axis L (the x86 and source rows RED before; five mutants), tests/tcyr/memory/alloc_thread_safe.tcyr at 8 threads held to start together over 4 rounds (20 of 20 runs clean on x86_64, qemu-aarch64, wine, ecb, ach, pi and cass), and tests/data/mutants/alloc_lock.txt (the CAS split into a load and a store: RED 20 of 20 on all cores, 40 of 40 on two, 20 of 20 on each host; one core does not catch it, and the list says so). Fixpoint and seed-derive OK; the integration rebuilt both tracked compilers. Not closed by the lane: the threaded allocation bench before and after, which is the integration's quiet-box row. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🔴 **OPEN**, read on `ef1785ed2`, x86_64, 2026-12-19.
**Placement:** 6.8.0 — with [the three refactors that change the compiler's bytes](2026-12-19-three-refactors-that-change-the-compilers-bytes.md)
(lib/alloc.cyr is compiler source; base lane, wave 1, unit A5, placed at the 6.8.0 open, 2026-12-20) — never 7.x.
**Discovered:** 2026-12-19, by the review of the mutex's fences (CHANGELOG [6.8.0]).
**Severity:** Low. Correct, only slower, and only in a program that has started a thread (`_threads_active`).

`_alloc_lock_acquire` (lib/alloc.cyr) calls `atomic_fence()` after its winning `atomic_cas`, and `_alloc_lock_release` before its
`atomic_store(&_alloc_lock, 0)`, on both architectures. On x86_64 neither orders anything the lock needs: the CAS is `lock cmpxchg`, a
full barrier, and a plain store is a release under TSO. lib/freelist.cyr's lock dropped the same two for that reason, and lib/sync.cyr's
mutex did in 6.8.0. One `atomic_fence()` measured 16 ns on a Ryzen 7 5800H and 25 ns on a Ryzen AI 9 HX PRO 370, so every allocation in
a threaded program pays about 32 and 50 ns.

The comment above `_alloc_lock_acquire` is out of date on both counts: the fence is not "a cheap near-no-op", and the aarch64 CAS is
ldaxr / stlxr, not "plain ldxr/stxr (NO ordering)" (v6.1.38).

⚠ One difference from the mutex: without the release fence, a store made under the lock may become visible after a later load by the same
thread. That matters only to a lock-free reader of the allocator's state. The reads of `_heap_ptr` in `alloc_reset` and
`_poison_is_top` are under the lock; the others were not read.

## Acceptance

- No `atomic_fence()` in the two functions on x86_64; aarch64's generated code unchanged.
- Every read of the allocator's state outside the lock listed and judged.
- 8 threads of tagged allocations, 20 runs clean, and the same test RED on a lock whose CAS is a load and a store (both held in a
  scratch copy on 2026-12-19).
- Fixpoint, seed-derive, both tracked compilers; the threaded allocation bench before and after.
