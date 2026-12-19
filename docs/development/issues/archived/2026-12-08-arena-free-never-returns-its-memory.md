# `arena_free` never returns an arena's memory, so a library that frees its arenas has to keep them on its own reuse list — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane alloc, wave 1; commit `55f41987a`. `arena_free` gives the arena's chunks to later arenas of exactly the same capacity, zeroed (a5, an agent default of 2026-12-18). The filed loop reads 66,512 bytes where it read 656,480: one chunk, and 96 bytes for each later cycle. It is not the filing's proposed freelist- or mmap-backed arena, and it is partial against that wording: the memory stays with the process for later arenas, the 56-byte handle (96 bytes through `arena_allocator`) is kept each cycle until `alloc_reset()`, and an arena holding a chunk an `alloc_push` scope served gives nothing back. A mapping per arena was rejected because a program that drops its arenas with `alloc_reset()` alone would then leak one a cycle. Rows: tests/tcyr/crossos/arena_free_recycles.tcyr (38, eight mutants in its header). CHANGELOG [6.7.22] § The stdlib pass P2b - allocator and thread lifetimes, AL-3)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `arena_free` (lib/alloc.cyr:669) zeroes the arena's bounds and chunk chain; the chunks came from the global heap, which has no free.
**Placement:** 6.7.22 — the stdlib pass P2b: allocator and thread lifetimes (picked at the open, 2026-12-18; wave 1, lane alloc, unit A1) — never 7.x.
**Discovered:** 2026-12-07, by the review of sandhi 1.14.1's repairs (finding SERVER-1).
**Severity:** Low. A consumer either keeps a reuse list or grows per use.
**Affects:** cyrius ≤ 6.7.18 (`lib/alloc.cyr`).

## Summary

sandhi's serve loops give their arenas back when they return, so a restarted server does not grow. Because
`arena_free` cannot return the memory, sandhi 1.14.1 keeps each idle arena on a process-wide list keyed by its
capacity, for the next start to reuse (`_sandhi_server_arena_take` / `_give`, src/server/mod.cyr). For the same reason
its daimon resolver's per-lookup scratch is a small Allocator over `fl_alloc` / `fl_free`
(`_sandhi_daimon_scratch_*`, src/discovery/daimon.cyr), not a per-lookup arena.

Related, not the same ask: `archived/2026-11-09-no-scoped-allocator-for-alloc.md` (routing `alloc` into an arena) and
`archived/2026-11-05-arena-grow-keeps-a-chunk-per-larger-allocation.md` (chunk growth within one arena).

## Reproduction

```cyrius
var g0 = alloc_used();
var i = 0;
while (i < 10) {
    var a = arena_allocator(65536);
    arena_free(allocator_state(a));
    i = i + 1;
}
# alloc_used() - g0 == 656,480 on x86_64 Linux (10 x 65,648): each arena's chunk stays on the heap
```

## Proposed fix

An arena backed by memory it can return — freelist- or mmap-backed — whose `arena_free` gives it back. sandhi then
drops its reuse list and the scratch allocator.

## Consumer-side workaround

sandhi's capacity-keyed reuse list of idle arenas (src/server/mod.cyr, "A serve loop's own buffers"). sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 8.
