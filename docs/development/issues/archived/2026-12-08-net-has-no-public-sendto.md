# lib/net has no public `sendto`, and `sys_sendto` declines on Windows — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane netsync, wave 1; commit `68d7bd4fd`, NS-1: the filed repro's `grep -n '^fn sock_sendto\|^fn sock_send' lib/net.cyr` now lists `sock_sendto` and `sock_sendto6`. `sock_sendto(fd, buf, len, addr, port)` and its IPv6 twin `sock_sendto6(fd, buf, len, addr16, port)` send one datagram to an address on a socket that need not be connected, and answer the bytes sent or -errno with no allocation. Linux uses sendto(2) with MSG_NOSIGNAL; macOS uses SO_NOSIGPIPE, then sendto. On Windows the verbs use ws2_32's `sendto`, resolved through GetModuleHandleA / GetProcAddress and called with `callptr` (no new reroute), so the RFC 6762 §5.1 one-shot query can be sent there too. The raw `sys_sendto` there still declines -38 (the raw-wrapper policy). agnos and cx answer -38: agnos has no BSD datagram socket, and cxvm serves no sendto. A datagram is never split: a `len` over INT_MAX, or a negative one, answers -EMSGSIZE (Linux 90, Darwin 40, Windows 10040) with nothing sent. No user decision was needed; the issue was picked at the open under the agent's a1 (D1, 2026-12-14). Rows: tests/tcyr/crossos/net_sock_sendto.tcyr (S1 – S6, N; 35/35 on x86_64, qemu-aarch64, pi, ecb, ach, wine and cass), net_plain_write_peer_reset.tcyr's `sendto` path, and pe_wsa_lasterr_masked.sh's axis 3, which now also scans lib/net.cyr's callptr sites. lib/sandhi.cyr is untouched: adopting the verb is sandhi's release. CHANGELOG [6.7.21] § net and sync — `sock_sendto`, the socket-timeout getters, `trylock` and timed locks (lane netsync, wave 1))

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): lib/net.cyr sends only on a connected socket (`sock_send`, :791); `sys_sendto` is lib/syscalls' raw call, and on Windows it returns -38 (-ENOSYS, lib/syscalls_windows.cyr:739).
**Placement:** 6.7.21 — the net, async and sync repairs (netsync lane, wave 1, unit N1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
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
