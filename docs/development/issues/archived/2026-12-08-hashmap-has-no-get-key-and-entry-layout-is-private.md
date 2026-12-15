# lib/hashmap has no lookup that returns the stored key, and its entry layout is not part of the contract — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane growth, wave 1; commit `a9cb71533`. The filed grep now finds `map_get_key(m, key)` and `map_iter_ctx(m, fp, ctx)` in lib/hashmap.cyr. `map_get_key` answers the key the map stores for `key`, or 0 when it is absent (Rust's `get_key_value`): that is the pointer the latest `map_set` of an equal key stored, so a caller keying entries with records of its own looks up with any equal key and stores again under the record. `map_iter_ctx` calls `fp(ctx, key, value)` once per live entry and allocates nothing. Both serve cstr and Str maps; a u64 map answers 0 and walks nothing. Of the issue's either/or, the triage's agent default (no id in the decisions file) took the context walk: the slot layout stays the file's, not part of `map_entries`' contract, which keeps the hash-in-entry option. sandhi can drop `_map_lookup` and its layout reads; `_map_lookup` keeps its name for the vendored sandhi. Row: tests/tcyr/stdlib/hashmap_get_key.tcyr. CHANGELOG [6.7.21] § Growth paths, the stdlib pass P2a and P1's string builder — freelist failure injection, `vec` / `str_builder` / the map rehash free what they outgrow, two-block constructors, `sock_bind`: GR-8)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): the public lookups are `map_get` (lib/hashmap.cyr:446) and `map_has` (:463); the key comes only from the private `_map_lookup` (:327); `map_iter` (:515) takes no context.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (growth lane, wave 1, unit G3; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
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
