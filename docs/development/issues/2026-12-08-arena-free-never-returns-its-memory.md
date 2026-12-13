# `arena_free` never returns an arena's memory, so a library that frees its arenas has to keep them on its own reuse list — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `arena_free` (lib/alloc.cyr:669) zeroes the arena's bounds and chunk chain; the chunks came from the global heap, which has no free.
**Placement:** 6.7.22 — the stdlib pass, phase P2b: allocator and thread lifetimes (placed at the 6.7.20 open, 2026-12-12, under the user's D5: the stdlib pass runs before the v6.7.x closeout; was: unpinned — 6.x-line backlog (never 7.x).) — never 7.x.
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
