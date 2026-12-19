# A GROW arena keeps a chunk for each slightly larger allocation — RESOLVED

> ✅ **RESOLVED in v6.7.19** (alloc lane, unit A1, `f2f0baada`, the same fix as 2026-11-02-bote-growable-arena-keeps-a-chunk-per-larger-request; review fix `a3f2ac802`; no decision needed — `arena_reset`'s own comment, and this filing's ask): both halves of the ask — `_arena_grow` walks the chain for the first chunk that fits, and when none does appends a chunk at the tail sized the chunk size doubled until the need fits, so rising needs make one chunk per power of two. The filed repro (`repros/arena-grow-rising-needs.cyr`, built with `cyrius build`'s [deps] stdlib prepend): the rising need, 200 cycles of 900000 + 16 k on a 65536 arena, holds 1,114,112 B, where 6.7.18 held 180,383,936; the same need holds 1,114,112 (was 965,536 — the geometric chunk is up to about twice the need, allocator accounting only), so `arena_reset`'s "converges on its high-water mark" now holds for rising needs. pravash's 2026-11-13 ask is this geometric sizing; its numbers were not re-measured (pravash's source was not opened): a run of rising documents now keeps one chunk per power of two up to the largest, not a chunk per document, and one document still holds the chunk its own parse needs. Rows: tests/tcyr/crossos/arena_growable.tcyr's rising-need group (same and rising each ≤ 2 × max + initial, and rising == same), beside the ramp, sawtooth, first-fit and random-mix rows; 10 FAIL on the 6.7.18 lib; green plain and under CYRIUS_POISON on x86_64, qemu-aarch64, cxvm, wine, pi, ecb, ach and cass (cx under the flag skips the volume groups by name). CHANGELOG [6.7.19])

**Discovered:** 2026-11-05, by agnostic's 0.2.2 audit. **Severity:** Medium for a server.
**Affects:** `_arena_grow` in `lib/alloc.cyr`, at 6.7.18.
**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🔴 OPEN.
**Repro:** [`repros/arena-grow-rising-needs.cyr`](../repros/arena-grow-rising-needs.cyr).

`arena_reset`'s comment says of GROW: "a request loop converges on its high-water mark and then
allocates nothing at all". That holds only while the needs do not keep rising.

`_arena_grow` looks at one chunk, the next. When that chunk is too small it allocates a new one, sized
exactly to the need when the need is over the chunk size, and links it in front. The chunk it passed
over is not looked at again in that position. So a need that rises a little each cycle adds a chunk
each cycle.

Measured in agnostic with a 64 KiB arena, one worker, and 900 KB JSON bodies: 300 identical bodies held
RSS flat, and 300 that each grew by 16 B took it from 75 MB to 340 MB, about 880 KB per request. A
client that can reach a body parser can do this, and each request costs it nothing.

**Ask:** size a chunk made for an oversized need geometrically, at twice the largest so far or the
need, whichever is more, so rising needs make O(log n) chunks. Or walk the chain for a chunk that fits.

**agnostic meanwhile** keeps its chunk size at least its body cap, so no body causes an oversized need
(ADR 0021). That does not cover responses, which have no cap.

## pravash's numbers (2026-11-13)

pravash 2.0.1's hardening review met this in its JSON decoder. Each read parses into one module arena,
`arena_allocator_growable(4096)`, which it resets before the next read. A parsed tree takes about 20× its document's
size: a 2 MB document took 41 MB. Across 10 documents of 0.2 to 2 MB, the arena kept 11 MB, the sum of their chunks,
not the largest. So one hostile 100 MB document pins about 2 GB for the life of the process. pravash documents the
cost in `src/json.cyr` meanwhile, and asks for the geometric chunk sizing above.
