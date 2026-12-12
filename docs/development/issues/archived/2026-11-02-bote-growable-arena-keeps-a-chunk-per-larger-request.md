# A growable arena keeps a chunk for every request a little larger than the last — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (alloc lane, unit A1, `f2f0baada`; review fixes `a3f2ac802`, `9eae61dc0`; no decision needed — what `arena_reset`'s own comment promised, and this filing's proposed fix): a GROW arena whose chunk is full moves to the FIRST chunk ahead with room (a smaller one is skipped for that cycle only), and otherwise appends a chunk at the tail sized the chunk size doubled until the request fits (from 16 when the chunk size is 0; sized to the request where a doubling would pass ALLOC_MAX; a doubled chunk `alloc()` refuses retried once at the request). The filed ramp (200 rounds of 60000 B then 70000 + 512 i B, on a 65536 arena) keeps 262,160 B — bote's own number — where 6.7.18 kept 24,121,984; the same rounds at one size keep 0. The chain is bounded by the largest request, not the request count; an oversized request's chunk can read up to about twice the request in `arena_capacity_total`. The filing's random-mix figure (786,480 B for six requests up to 200 KB, bote's own arena) was not reproduced: with a uniform 1..200,000 B mix the same algorithm holds 1.64 – 2.56 MB over 12 seeds, constant from round 2,000 to 20,000 (6.7.18: 11.25 MB at 2,000 rounds and growing), because a round of six requests over 128 KiB needs six 256 KiB chunks; the row asserts that bound. Rows: tests/tcyr/crossos/arena_growable.tcyr (18 → 48 rows: the filed ramp, the rising need of the companion filing, a sawtooth, a first-fit skip, a converging random mix, a 0 chunk size, a request past 2^62, the two ALLOC_MAX edges, and A-2's negative capacities; the 42-row file reads 10 FAIL on the 6.7.18 lib; 5 mutations RED), green plain and under CYRIUS_POISON on x86_64, qemu-aarch64, cxvm, wine, pi, ecb, ach and cass (cx under the flag skips the volume groups by name, 36 rows). CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — verified against `lib/alloc.cyr` `_arena_grow` on the 6.7.18 snapshot, 2026-11-02. bote 3.7.0 stopped using the growable arena for its request arena; every other consumer of `arena_allocator_growable` / `arena_new_growable` is exposed.
**Placement:** unpinned — 6.x-line backlog, never 7.x.
**Discovered:** 2026-11-02 by an unanchored review of bote 3.6.6
**Reporter:** bote v3.7.0 (MCP core service)
**Cyrius version at time of report:** 6.7.18
**Affected stdlib:** `lib/alloc.cyr` (`_arena_grow`, reached through `arena_alloc` under `ARENA_FULL_GROW`)
**Severity:** **High** — memory exhaustion a client can drive on any server that rewinds a growable arena per request, which is what the
arena is for. `alloc` never frees, so every chunk is kept for the life of the process.

## Summary

When the chunk in use cannot serve a request, `_arena_grow` looks at the **next** chunk only. If that one is too small, it allocates a
fresh chunk and links it **between** the current chunk and the too-small one, keeping both. `arena_reset` rewinds to the first chunk, so
the next request walks the same chain. A request whose largest allocation is a little larger than any before it therefore adds a chunk,
and the too-small chunks behind it are never used again. A client that sends each message a little larger than the last adds a chunk per
message, for good.

Measured on bote 3.6.6, end to end: 300 refused `resources/read` calls for an unknown URI, its length rising from 12 KB to 42 KB in
100-byte steps (inside the HTTP transport's 60 KB cap), kept **105,138,568 B**. The longest of those messages, sent 300 times, kept 0.

## Reproduction

`repros/2026-11-02-growable-arena-ramp.cyr`, the arena alone:

```cyr
var a = arena_allocator_growable(65536);
reset_via(a); alloc_via(a, 60000); alloc_via(a, 70000);     # warm: one round at the smallest size
var base = alloc_used();
var i = 0;
while (i < 200) {
    reset_via(a);
    alloc_via(a, 60000);            # fills most of the first chunk
    alloc_via(a, 70000 + i * 512);  # a little larger than last time
    i = i + 1;
}
# alloc_used() - base == 24,121,984 on 6.7.18; the same 200 rounds at one size keep 0
```

## Root cause

`_arena_grow` (lib/alloc.cyr):

```cyr
var nxt = load64(cur);
if (nxt != 0) {
    if (load64(nxt + 8) >= need) { ...use nxt...; return 1; }
}
var want = load64(a + 48);
if (need > want) { want = need; }     # exactly `need`, so the next larger request misses it too
var ch = alloc(want + 16);
store64(ch, nxt);                      # inserted in front of the chunk that was too small
store64(cur, ch);
```

Two things combine: only the immediate next chunk is considered, and a new chunk is sized to exactly the request, so a ramp never finds a
chunk that fits.

## Proposed fix

What bote 3.7.0 ships in its own arena (`src/protocol.cyr`, `_bote_ar_alloc`), which keeps the ramp above to one 256 KB chunk:

1. When the chunk in use cannot serve a request, take the **first chunk ahead** in the chain that can, skipping smaller ones for this
   cycle only.
2. Only when none can, **append** a chunk at the end of the chain, sized to the chunk size **doubled until the request fits**.

A chunk is then added only when a request needs more room than every chunk ahead of it has, and the doubling means a ramp of sizes adds
one chunk per power of two, so what a client can make the arena keep is bounded by the largest request it sends. Measured with bote's
version: the ramp above keeps 262,160 B; a sawtooth of 2,000 rounds keeps 524,304 B; 5,000 rounds of six random allocations up to
200 KB each keep 786,480 B.

## Consumer-side workaround

bote 3.7.0 has its own request arena (`bote_req_arena_new` in `src/protocol.cyr`, built on `allocator_new`), and its tests hold the ramp to
under 1 MB end to end and the arena alone to one chunk. A consumer that cannot write its own has none: sizing the first chunk large only
moves the threshold.

## Severity rationale

High, not Critical: the server must rewind a growable arena per request, and the client must control the size of one allocation. Both
hold for an HTTP server that copies or escapes a client's value onto its request arena, which is the arena's documented use ("a route
handler or a task runner wants... allocation scales with request size").

## Related

- [`2026-11-02-bote-ws-server-handshake-keeps-client-headers-on-heap.md`](./2026-11-02-bote-ws-server-handshake-keeps-client-headers-on-heap.md) — the same class: heap a client can grow.

## Pointers

- bote: `src/protocol.cyr` (`_bote_ar_alloc`, `bote_req_arena_new`); `tests/bote.tcyr` (the arena rows, "300 messages, each needing a little more").
