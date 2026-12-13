# `sock_bind` allocates its 16-byte sockaddr from the global heap on every call — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `sock_bind` (lib/net.cyr:658) builds its address with `sockaddr_in()` (:166), an `alloc(16)` that is never freed.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (placed at the 6.7.20 open, 2026-12-12, under the user's D5: the stdlib pass runs before the v6.7.x closeout; was: unpinned — 6.x-line backlog (never 7.x).) — never 7.x.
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
