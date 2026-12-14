# lib/hashmap has no lookup that returns the stored key, and its entry layout is not part of the contract — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): the public lookups are `map_get` (lib/hashmap.cyr:446) and `map_has` (:463); the key comes only from the private `_map_lookup` (:327); `map_iter` (:515) takes no context.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (picked at the 6.7.21 open, 2026-12-14, under the user's D1 — two proposals and the roadmap's 25 – 30 repairs; the agent's pick a1; was: unpinned — 6.x-line backlog) — never 7.x.
**Discovered:** 2026-12-07, by the review of sandhi 1.14.1's repairs (finding R7-H2-1).
**Severity:** Low. A consumer depends on a private name and on the entry layout.
**Affects:** cyrius ≤ 6.7.18 (`lib/hashmap.cyr`).

## Summary

sandhi's h2 pool keys each route with a key record from the pool's own allocator, kept for the pool's life, and a
store must reuse that record, not the key the caller built (a conn stored in two pools once keyed one pool's route
with the other pool's record). The public lookups return only the value, so sandhi calls the private `_map_lookup`
and reads the key at offset 0 of the entry it returns (`_h2_pool_entry_key`, src/http/h2/pool_glue.cyr). Its pool
close walks the table through the public `map_entries` / `map_cap` and reads the same layout (key +0, value +8,
state +16, 24 bytes an entry), because `map_keys` allocates and `map_iter` passes no context.

## Reproduction

```sh
grep -n '^fn _map_lookup\|^fn map_get\b\|^fn map_has\|^fn map_iter\|^fn map_entries' lib/hashmap.cyr
```

## Proposed fix

`map_get_key(m, key)`: the key the map stores for `key`, or 0 (Rust's `HashMap::get_key_value`). And either the entry
layout documented as part of `map_entries`' contract, or a walk that passes a context, `map_iter_ctx(m, fp, ctx)`.
sandhi then drops the private call and the layout reads.

## Consumer-side workaround

The private `_map_lookup` and the layout reads (src/http/h2/pool_glue.cyr, src/http/pool.cyr). sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 11.
