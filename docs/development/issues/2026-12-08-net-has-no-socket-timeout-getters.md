# lib/net can set a socket's `SO_RCVTIMEO` / `SO_SNDTIMEO` but not read them back — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): lib/net.cyr has `sock_set_recv_timeout` / `sock_set_send_timeout` and no getter.
**Placement:** 6.7.21 — the net, async and sync repairs (picked at the 6.7.21 open, 2026-12-14, under the user's D1 — two proposals and the roadmap's 25 – 30 repairs; the agent's pick a1; was: unpinned — 6.x-line backlog) — never 7.x.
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
