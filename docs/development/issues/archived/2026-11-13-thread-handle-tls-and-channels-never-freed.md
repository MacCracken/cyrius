# `thread_join` keeps the thread's handle and TLS block, and a channel can't be freed — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane alloc, wave 1; commits `10cb925b1` and `4bee851a6`, with `d65e11416` for the macOS half of item 1 and the review fix `6c2aa3149`. Item 1, the handle and the TLS block: done on Linux in 6.7.19; on macOS and Windows those blocks now go to the next thread. 10,000 joined threads leave 0 new slab mappings (164 on ecb, 7 on ach, 159 on cass before). Item 2: `chan_free(ch)` releases a channel no thread is using. A channel is one lib/freelist.cyr block, so 1,000 x chan_new(128) made and freed take nothing from the heap and reuse one block; ten of them kept 11,200 bytes. `chan_free(0)` answers 0, and on cx `chan_free` keeps the memory (a5, an agent default of 2026-12-18): that target's half of item 2 is not closed, its freelist having no memory to give. On agnos the change is compiled only, with no host to run it. `alloc_pop()` and `alloc_reset()` no longer release a channel. Rows: tests/tcyr/crossos/chan_free.tcyr (22), tests/tcyr/crossos/thread_churn_flat.tcyr (10), stdlib_alloc_refusal_sentinels.sh, tls_window_matches_max_slots.sh. CHANGELOG [6.7.22] § The stdlib pass P2b - allocator and thread lifetimes, AL-4, AL-5, AL-5r)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN**, verified on cyrius 6.7.18 (x86_64), 2026-11-13.
**Placement:** 6.7.22 — the stdlib pass P2b: allocator and thread lifetimes (picked at the open, 2026-12-18; wave 1, lane alloc, unit A2) — never 7.x.
**Update (6.7.19, 2026-12-11):** item 1 is DONE on Linux — `thread_join` releases the handle and the TLS block
(the iotls lane, lib/thread.cyr and lib/thread_local.cyr's `_tlocal_slab`; CHANGELOG [6.7.19]). On macOS and Windows
the handle, control block and slot block now come from that never-freed slab: they are still never released, but
`alloc_used()` no longer counts them, so pravash's `alloc_used()` measurement reads 0 there WITHOUT a real fix —
measure those targets by the slab's mapped bytes instead. Item 2 (`chan_free`) is untouched.
**Discovered:** 2026-11-13, by pravash 2.0.1's hardening review (its worker pool, `pravash/src/par.cyr`).
**Reporter:** pravash (conversion ledger L17; `pravash/docs/development/pravash-port-plan.md` §8).
**Also affects:** sandhi's pooled servers (`sandhi_server_run_pooled` / `_run_pooled_tls`), added 2026-12-08 by sandhi 1.14.7 — the `chan_free` half; re-verified that day against cyrius main (`lib/` unchanged since the 6.7.18 tag): lib/thread.cyr still has no `chan_free`.
**Severity:** Low–medium. Nothing is corrupted. A library that starts and stops threads grows the heap without bound.

## Summary

`thread_create` takes the thread's 24-byte handle (`THREAD_SIZE`) and its 4,096-byte TLS block (`THREAD_TLS_SIZE`)
from `alloc`, the bump heap. `thread_join` unmaps the stack, but it can't return either block, because `alloc` never
frees. `chan_new` takes its 56-byte record (`CHAN_SIZE`), the ring buffer (`cap · 8 + 32`) and a mutex from the same
heap, and there is no `chan_free`.

## pravash's numbers

A solver's pool of T threads is the caller plus T − 1 workers, each on its own job channel, with one answer channel.
Starting and stopping one pool of 4 threads leaves **12,792 bytes** on the bump heap. That is 3 × (4,096 + 24) for
the threads, and the four channels with their rings and mutexes. Measured with `alloc_used()` around
`new → set_threads(4) → step → drop` of a `FluidGrid`.

pravash starts a pool once per thread-count change, never per step, so a step's heap stays flat. A consumer that
makes a threaded solver per effect, or changes its thread count each frame, grows by that much each time. Before
2.0.1, `set_threads` with an unchanged count also restarted the pool: 12.8 KB a frame.

## Asked for

1. **`thread_join` releases the handle and the TLS block.** For example, take both from the freelist (`fl_alloc`), or
   from the stack mapping, which `thread_join` already unmaps.
2. **A `chan_free(ch)`** for a channel no thread is using, which releases the record, the ring and the mutex.

pravash converts its L17 row when both land: the pool frees its channels on stop, and par.cyr's note goes.

## sandhi (added 2026-12-08)

sandhi's pooled servers hand each accepted connection to their workers over one channel per start, sized by the
`backlog` option, and close it at stop so the workers exit. Since sandhi 1.14.7 everything else a pooled start takes
(its workers' start-up slots and arguments, its peer table, its accept state) is one lib/freelist block, freed by
the last of its threads to let go of it. The channel is what a start still keeps: 56 + `backlog` · 8 + 32 bytes and
an 8-byte mutex, 1,120 B at the default backlog of 128 (Linux). Measured with `alloc_used()` around ten start/stop
cycles of a 16-worker, backlog-128 pool: 1,136 B a start, the channel and `sock_bind`'s sockaddr (filed separately,
`archived/2026-12-08-sock-bind-allocates-its-sockaddr.md`); 4,792 B before 1.14.7.

sandhi needs only item 2. With `chan_free`, it frees the channel in `_sandhi_pool_rec_release`
(sandhi `src/server/mod.cyr`), which runs once the start's last thread has let go, so no thread can touch the channel
again. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`,
ask 15.
