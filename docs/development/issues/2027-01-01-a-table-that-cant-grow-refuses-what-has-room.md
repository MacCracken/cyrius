# A hash table that can't grow refuses an entry, although there is room once the marks of deleted ones are dropped

**Status:** 🟡 **OPEN** — a small gap in the stdlib. Run on 6.8.8 and on 6.7.24, 2027-01-01.
**Placement:** unplaced — after 6.8.9, whose list was closed before it came.
**Discovered:** 2027-01-01 during joshua's Rust → Cyrius port (phase 5.1, the scene editor). **Severity:** Low: only when memory is refused, and joshua has a way with the public calls, below.
**Affects:** `map_set_a` in `lib/hashmap.cyr` since 6.6.20, when marks began to count toward the rebuild

## Summary

A new key rebuilds the table when live entries and marks together reach 70 %. With live entries past 35 % that is a doubling, and when its allocation is refused, `map_set_a` returns -1. That is as documented. But the live entries alone may be far below 70 %, and an in-place rebuild, which takes no memory, would make room.

So a table can refuse entries that it has held before. An editor meets that when it undoes: it had 600 entities, 300 were deleted, 800 came and went, and then the 300 come back.

[The example](repros/a-table-that-cant-grow.cyr), with an allocator that gives nothing from that point on. How many come back is another number in each run, as the seed of the hash is; 135 to 166 were seen:

```
157 of 300 come back, in a table of
1024 slots that had 600 entries before
300 of 300 after map_clear and entering the others again
```

## Ask

In `map_set_a`, when `_map_rehash_a` is refused and the live entries alone are below 70 %, rebuild in place and go on. Then -1 means that there is no room, and a table never refuses what it has held.

`map_u64_set_a` has the same shape, by reading; the example doesn't cover it.

## What joshua does meanwhile

`_joshua_world_enter` in its `src/world.cyr`: on -1 it calls `map_clear`, enters all that are there again, and tries once more. It stays right when this is repaired, and can go then.
