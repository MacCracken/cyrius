# `sock_bind` allocates its 16-byte sockaddr from the global heap on every call — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane growth, wave 1; commits `a63ee13b7` and `ea4180d20`. The filed loop of 100 × udp_socket + sock_bind(fd, 0, 0) + sock_close now keeps `alloc_used` unchanged; it kept 1,600 B. `sock_bind` fills a stack `sockaddr_in` with `_net_sa4_fill`, as `net_connect_nb` already did, so a bind allocates nothing, failed or not, and its `Err(12)` answer is gone with the allocation. `sock_connect`, met beside it with the same 16 B per call, does the same. `sockaddr_in()` is unchanged, and the agnos arms are untouched. No decision was needed: this is the filing's proposed fix, in the stdlib pass's phase P2a. Row: tests/tcyr/crossos/sock_bind_allocates_nothing.tcyr (binds, refused binds, getsockname, and TCP / UDP / refused connects), on x86_64, aarch64, macOS arm64 and x86_64, and Windows. CHANGELOG [6.7.21] § Growth paths, the stdlib pass P2a and P1's string builder — freelist failure injection, `vec` / `str_builder` / the map rehash free what they outgrow, two-block constructors, `sock_bind`: GR-9, GR-10)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `sock_bind` (lib/net.cyr:658) builds its address with `sockaddr_in()` (:166), an `alloc(16)` that is never freed.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (growth lane, wave 1, unit G4; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-07, by the review of sandhi 1.14.1's repairs (finding SERVER-1).
**Severity:** Low. 16 bytes per bind, without bound.
**Affects:** cyrius ≤ 6.7.18 (`lib/net.cyr`).

## Summary

Every bind, failed or not, keeps 16 bytes of the no-free heap. A server restarted in a loop, or one retrying a busy
port, grows by 16 bytes a try. sandhi's serve loops keep nothing else per start since 1.14.1 (the pooled loops since
1.14.7, apart from their channel), so these 16 bytes are what is left.

## Reproduction

```cyrius
var g0 = alloc_used();
var i = 0;
while (i < 100) {
    var t, fd = udp_socket();
    sock_bind(fd, 0, 0);
    sock_close(fd);
    i = i + 1;
}
# alloc_used() - g0 == 1600 on x86_64 Linux (measured 2026-12-08)
```

## Proposed fix

Fill the address into a stack buffer with `_net_sa4_fill`, as the allocator-free paths already do, so a bind
allocates nothing.

## Consumer-side workaround

None. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 7.
