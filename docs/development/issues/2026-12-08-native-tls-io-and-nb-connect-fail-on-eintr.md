# Native TLS's blocking I/O and `net_connect_sa_nb` treat a signal (-EINTR) as a dead connection — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `_tn_io_read_full` (lib/tls_native_conn.cyr:803) returns `TLS_ERR_IO` on `r <= 0`, the blocking loop of `_tn_io_write_all` (:841) on `w <= 0`, and `net_connect_sa_nb`'s poll (lib/net.cyr:1084) leaves `_NET_CONN_NB_ERR` when poll returns < 0.
**Placement:** unpinned — 6.x-line backlog (never 7.x).
**Discovered:** 2026-12-07, by the review of sandhi 1.14.1's repairs.
**Severity:** Medium. A stop/continue or a signal handler during an HTTPS request (no deadline set) fails the TLS session for good.
**Affects:** cyrius ≤ 6.7.18 (`lib/tls_native_conn.cyr`, `lib/net.cyr`).

## Summary

With no ctx deadline, `_tn_io_read_full` and the blocking loop of `_tn_io_write_all` treat a `read(2)` / `write(2)`
that a signal interrupted (-EINTR) as a dead connection: they return `TLS_ERR_IO` and the ctx is failed. On Linux a
socket call with `SO_RCVTIMEO` / `SO_SNDTIMEO` set is never restarted after a stop/continue or a handler, so a signal
during a handshake, read or write (job control, a debugger) fails the session, and a caller cannot recover: by the time
the error reaches it the session has failed. With a deadline the layer waits in `_tn_wait`, which already retries
EINTR (:674), as `_tn_nb_write_all` does (:941).

`net_connect_sa_nb` (under `net_connect_nb` and `net_connect_nb6`) has the same gap: when its `poll` for the connect's
completion returns -EINTR, which it does whenever a signal handler runs during it (poll(2) is never restarted after a
handler, `SA_RESTART` or not), the result stays `_NET_CONN_NB_ERR`, though the connect may still be on its way.

## Reproduction

```sh
sed -n 825,835p lib/tls_native_conn.cyr    # if (r <= 0) { return TLS_ERR_IO; }  — no EINTR arm
sed -n 1084,1100p lib/net.cyr              # pr < 0 (EINTR included) falls through to _NET_CONN_NB_ERR
```

A process with a SIGALRM handler that fires during `tls_read` on a ctx with no deadline gets `TLS_ERR_IO`, and every
later call on that ctx fails.

## Proposed fix

Retry -EINTR in `_tn_io_read_full` and `_tn_io_write_all`, as `_tn_wait` and `_tn_nb_write_all` already do, and in
`net_connect_sa_nb` poll again for what is left of `timeout_ms` instead of failing the connect.

## Consumer-side workaround

sandhi reports the failure as a connection error, which its `_retry` verbs retry, and retries EINTR itself on
plaintext since 1.14.1; requests with `total_ms` set survive because they take the deadline path. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 10.
