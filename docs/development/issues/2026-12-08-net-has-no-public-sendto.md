# lib/net has no public `sendto`, and `sys_sendto` declines on Windows — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): lib/net.cyr sends only on a connected socket (`sock_send`, :791); `sys_sendto` is lib/syscalls' raw call, and on Windows it returns -38 (-ENOSYS, lib/syscalls_windows.cyr:739).
**Placement:** 6.7.21 — the net, async and sync repairs (picked at the 6.7.21 open, 2026-12-14, under the user's D1 — two proposals and the roadmap's 25 – 30 repairs; the agent's pick a1; was: unpinned — 6.x-line backlog) — never 7.x.
**Discovered:** 2026-12-08, by sandhi 1.14.6's mDNS one-shot query.
**Severity:** Low. A consumer reaches for a raw syscall and a private address filler, and cannot send a datagram to an address on Windows at all.
**Affects:** cyrius ≤ 6.7.18 (`lib/net.cyr`, `lib/syscalls_windows.cyr`).

## Summary

A socket connected to the mDNS group drops the answer, which comes from the responder's own address. sandhi 1.14.6's
default mDNS lookup is therefore an RFC 6762 §5.1 one-shot query: one unconnected socket on an ephemeral port sends to
224.0.0.251:5353 and reads the unicast answer. On Linux and macOS it sends with lib/syscalls' `sys_sendto` and fills
the address with lib/net's private `_net_sa4_fill`. On Windows `sys_sendto` declines (ws2_32's `sendto` is not
routed), so sandhi's Windows lookup keeps the older QU query, from two sockets bound to 5353 beside the host's
responder: a unicast datagram meant for the responder can be delivered to the lookup's socket, and two lookups at once
share the port, so one can miss the other's answer.

## Reproduction

```sh
grep -n '^fn sock_sendto\|^fn sock_send' lib/net.cyr     # sock_send only
grep -n 'fn sys_sendto' lib/syscalls_windows.cyr          # { return 0 - 38; }
```

## Proposed fix

`sock_sendto(fd, buf, len, addr, port)` (IPv4; an IPv6 twin if convenient), returning the bytes sent or a negative
errno, on every target — Windows through ws2_32's `sendto`. sandhi then sends the one-shot query through it
everywhere, drops the private call, and retires its Windows QU path.

## Consumer-side workaround

`sys_sendto` + `_net_sa4_fill` on Linux and macOS (`_sandhi_local_oneshot_open` and its send, src/discovery/local.cyr);
the QU query on Windows. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 14.
