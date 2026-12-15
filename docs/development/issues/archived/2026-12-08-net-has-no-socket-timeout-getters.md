# lib/net can set a socket's `SO_RCVTIMEO` / `SO_SNDTIMEO` but not read them back — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane netsync, wave 1; commits `99e54701a` (NS-2, the getters), `32c218925` (NS-3, the TLS half), `0ec9a0556` (NS-4, met: the agnos setters' errno) and the review fixes `4ef532298`, `e69ccbc73`, `c616eb9e4`, `66adca70d` and `e8891ecec`. Lane lib2, wave 2, finished two answers the netsync lane met: `24d6b88b0` + `c19c8a841` (a22) and `062acc662` (a23): the filed repro's grep now lists `sock_get_recv_timeout` and `sock_get_send_timeout` beside the setters. Each answers milliseconds, 0 for none, or a negative errno. Linux and macOS read the timeval with getsockopt; Windows reads ws2_32 getsockopt's DWORD. On agnos the answer is the syscall peer's per-socket deadline: 30,000 (its default) when none was set, never 0. cx answers -38, because cxvm serves no getsockopt. A set timeout reads rounded UP to a whole ms, and a host whose getsockopt stores nothing (qemu-user 11.1) answers -EINVAL, never a false 0. The TLS half: an expired socket timeout now ends a native handshake / read / write with TLS_ERR_TIMEOUT (-22), and a dead or reset socket stays TLS_ERR_IO (-12) (6.7.21's a10, the agent's default, 2026-12-14). On Windows a WSAETIMEDOUT counts only with that direction's timeout armed. a22 makes the libssl backend answer TLS_ERR_TIMEOUT the same way, and a23 makes agnos `sys_write` answer -11 (EAGAIN) where it answered -1 when a socket's send timeout passes with nothing sent (both agent defaults, 2026-12-14, implemented by lane lib2). No user decision was needed; the issue was picked at the open under a1 (D1, 2026-12-14). Rows: tests/tcyr/crossos/net_socket_timeout_getters.tcyr (G1 – G7, E, N); tests/tcyr/crossos/tls_native_socket_timeout_reports_timeout.tcyr (T1 – T8 and the agnos classifier rows); tests/tcyr/crypto/tls_libssl_socket_timeout_reports_timeout.tcyr (C, L1 – L7); agnos_negative_fd_not_socket.sh A4 (M11 – M15); agnos_tls_deadline.sh axes 1 / 5; agnos_sock_send_deadline.sh axes 2 / 5 / 6 / 8 / 9. CHANGELOG [6.7.21] § net and sync — `sock_sendto`, the socket-timeout getters, `trylock` and timed locks (lane netsync, wave 1), and lane lib2's section for a22 / a23)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): lib/net.cyr has `sock_set_recv_timeout` / `sock_set_send_timeout` and no getter.
**Placement:** 6.7.21 — the net, async and sync repairs (netsync lane, wave 1, unit N2; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-07, by the review of sandhi 1.14.1's repairs.
**Severity:** Low. A wrapper cannot bound a retry by what is left of a timeout it did not arm, nor tell a timeout from a dead socket.
**Affects:** cyrius ≤ 6.7.18 (`lib/net.cyr`).

## Summary

Two places in sandhi need a socket timeout they cannot see:

- On a plaintext connection, sandhi's public `sandhi_conn_send_all` / `sandhi_conn_recv_all` (src/http/conn.cyr)
  retry a send or receive that a signal interrupted with the socket's whole timeout again (as `TEMP_FAILURE_RETRY`
  does), because they cannot re-arm only what is left.
- A manual h2 verb on a TLS connection the caller built, whose socket timeout the caller set, reports that timeout as
  a connection failure: native TLS reports an expired socket timeout as an I/O error, and sandhi can only tell a
  timeout from a dead connection when it knows what was armed.

## Reproduction

```sh
grep -n '^fn sock_set_recv_timeout\|^fn sock_set_send_timeout\|^fn sock_get' lib/net.cyr   # setters only
```

## Proposed fix

`sock_get_recv_timeout(fd)` / `sock_get_send_timeout(fd)` (milliseconds, 0 = none, or a negative errno) on every
target (`getsockopt`; a DWORD of milliseconds on Windows). Separately, native TLS reporting a read or write that its
socket's timeout ended (-EAGAIN) apart from a dead socket (`TLS_ERR_IO`) would let sandhi drop the elapsed-time checks
it uses meanwhile on TLS reads and handshakes (`_sandhi_conn_hs_err`, src/http/conn.cyr), where a slow exchange the
peer then resets reads as a timeout.

## Consumer-side workaround

Documented whole-timeout retries on plaintext; elapsed-time classification on TLS. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 9.
