# macOS: `thread_create_detached` keeps the thread's control block, and on arm64 its pthread stack, after it exits — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane alloc, wave 1; commits `37b413803` (the compiler binds `_pthread_detach`, `syscall(1702)`) and `d65e11416`, with the review fixes `61835e8a3` and `355347d5f`. On macOS a thread keeps nothing once it is gone, joined or detached. arm64 detaches every pthread at creation and hands its slot and control block to the next thread; on x86_64 a detached thread's control block is in its own stack mapping and a joinable one's is pooled. 10,000 detached threads: ecb 163 slab mappings and 330,432 KB of address space, ach 8 and 512 KB; 0 and 0 on both now. Two corrections to the filing, measured: arm64 kept about 33 KB a thread, not the whole pthread stack, and a joined thread kept as much. `alloc_used()` has not shown the leak since 6.7.19. The Windows 48-byte block the filing names was fixed in 6.7.19; the 1 KB slot block a Windows thread kept is fixed here too (`10cb925b1`). No decision was needed. Rows: tests/tcyr/crossos/thread_churn_flat.tcyr (10), macos_arm64_real_threads.sh axis 8, macho_route_parity.sh. CHANGELOG [6.7.22] § The stdlib pass P2b - allocator and thread lifetimes, AL-7, AL-5, AL-5r2, AL-5r3)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): lib/thread_macos.cyr's `thread_create_detached` (:239) is `thread_create` with the handle dropped; its own comment says the arm64 pthread is created joinable and never joined, and binding `_pthread_detach` is not done yet.
**Placement:** 6.7.22 — the stdlib pass P2b: allocator and thread lifetimes (picked at the open, 2026-12-18; wave 1, lane alloc, unit A2) — never 7.x.
**Discovered:** 2026-12-08, while sandhi 1.14.7 freed its pooled servers' per-start records.
**Severity:** Medium on macOS arm64. A program that starts and stops detached workers keeps each one's stack for the life of the process.
**Affects:** cyrius ≤ 6.7.18 on macOS (`lib/thread_macos.cyr`).

## Summary

On Linux `thread_create_detached` (6.5.8) keeps nothing once its thread exits: the TLS block is carved from the
thread's stack mapping, which the thread unmaps itself. On macOS it is `thread_create` with the handle dropped, so
each detached thread keeps:

- its control block on the global heap: 48 B on x86_64; on arm64 40 B plus a 1 KiB thread-local slot block
  (`_TLOCAL_MAX_SLOTS * 8`);
- on arm64, its pthread stack: the pthread is created joinable and never joined, so libpthread keeps the stack until
  the process exits.

sandhi's pooled servers (`sandhi_server_run_pooled` / `_run_pooled_tls`) start their workers detached, since 1.14.1,
so on macOS arm64 each start of a pool keeps, for every worker, about 1 KiB of heap and that worker's pthread stack
after it exits. A pool restarted in a loop grows by that each time.

Windows keeps less, the same way: `thread_create` (lib/thread_win.cyr) takes a 48-byte CreateThread parameter block
from the heap for every thread, detached or joined, and never frees it (48 B a thread, measured under wine by sandhi
1.14.7's test row). Freeing it once `CreateThread` returns, or passing it from the stack, would close that too.

Related: `2026-11-13-thread-handle-tls-and-channels-never-freed.md` (pravash) asks the same of `thread_join` on Linux.

## Reproduction

On macOS arm64: start and finish 1,000 `thread_create_detached` threads that return at once, then compare
`alloc_used()` (about 1 KiB a thread) and the process's virtual size (a pthread stack a thread) before and after.

## Proposed fix

A `thread_create_detached` on macOS that leaves nothing once its thread exits, as on Linux: on arm64 the pthread
detached (`pthread_detach`, or a detached attribute), and on both arches the control block and slot block released
with the thread (carved from the stack mapping, or freed).

## Consumer-side workaround

None needed in sandhi's code: its workers already start detached, and are fixed by this alone. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 16.
