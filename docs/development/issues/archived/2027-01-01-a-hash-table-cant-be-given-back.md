# A hash table can't be given back: vec has `vec_free_a`, and a map has nothing like it — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.9** (commit 6911c6a24): `map_free_a(a, m)`, one name for a map with any kind of key. The table and then the header go back to `a`, 0 for m == 0, nothing for
an Allocator that does not free, and `m` is dead afterwards. Keys and values stay the caller's. tests/tcyr/stdlib/hashmap_rehash_frees.tcyr (192 asserts). CHANGELOG [6.8.9].
Was: 🟡 **OPEN** — a request for the stdlib. Looked at in 6.8.8's `lib/hashmap.cyr`, 2027-01-01: no function gives a map's memory back.
**Placement:** 6.8.9 (the user, 2027-01-01: "include the hash table issue in 6.8.9").
**Discovered:** 2027-01-01 during joshua's Rust → Cyrius port (phase 2.1). kiran met it before (its port plan, L20).
**Severity:** Low. There are two ways around it, below.
**Affects:** `lib/hashmap.cyr`, every version up to 6.8.8

## Summary

`map_new_a(a)`, `map_new_str_a(a)` and `map_u64_new_a(a)` take a header and a table from an Allocator, and growing gives the old table back to it. When the program is done with the map, no call gives back the last two blocks. A vec has `vec_free_a(a, v)` for that since 6.7.21. For a program on the free list, whose
worlds come and go for hours, that is the one container that leaves something behind.

## Who works around it

- **kiran** gives both blocks back by hand in `src/store.cyr`: `map_entries(m)`, and then the header. That a map is two blocks, and which ones, is nothing that `lib/hashmap.cyr` promises.
- **joshua** keeps the table of each world in an arena of its own (`src/world.cyr`) and frees the arena. Each table that was outgrown stays in it until then.

## Ask

`map_free_a(a, m)` as `vec_free_a` is: both blocks go back to `a`, 0 for m == 0, nothing for an Allocator that doesn't free, and `m` is dead afterwards. The same for a `map_u64`, by the same name or `map_u64_free_a`.

Keys and values are the caller's, as they are in `map_delete`.
