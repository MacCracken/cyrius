# Native TLS's blocking I/O and `net_connect_sa_nb` treat a signal (-EINTR) as a dead connection — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane net, commits `64730adde`, `0c86ebf21`, review fix `63ca81522`; no user decision was needed, per the brief): the proposed fix, at all three sites. `_tn_io_read_full` and the blocking loop of `_tn_io_write_all` make the default transport's interrupted (-EINTR) read / write again on Linux and macOS (the lane's default: Windows and agnos raise no EINTR), and a custom transport's -4 stays its own answer. So a stop / continue, or a handler without SA_RESTART, during a handshake, tls_native_read or tls_native_write no longer fails the session with TLS_ERR_IO. `net_connect_sa_nb`, under net_connect_nb / nb6, waits through the new `_net_wait_ms`: fd_wait_ready on a monotonic deadline that waits again for what is left after -EINTR or an early wake. A signal mid-connect is no longer `_NET_CONN_NB_ERR`. Met beside it and fixed: a timeout_ms above INT_MAX was cut to its low 32 bits (x86_64 Linux / macOS poll, Windows WSAPoll: 2^32 + 300 waited 300 ms). Every arm now honours it, and above 10^12 is no limit (the lane's default). Rows: tests/tcyr/crossos/tls_native_io_eintr.tcyr (19: read and write under a stop / continue and under a SIGALRM without SA_RESTART; 11 / 19 → 19 / 19 on x86_64, qemu-aarch64 and pi, 15 / 19 → 19 / 19 on ecb and ach). net_connect_nb_eintr.tcyr (20: a pending loopback connect under SIGALRM, the 2^32 + 300 and 2^32 + 100 rows, `_net_wait_ms(2^62)`; 20 / 20 on x86_64, qemu-aarch64, pi and ach, 8 / 8 on ecb, 2 / 2 on Windows). tests/fixtures/sig_interrupt.cyr (a handler without SA_RESTART on Linux x86_64 / aarch64 and Darwin x86_64 / arm64). tests/gates/platform/io_eintr_retried.sh (x86_64 + qemu-aarch64, six mutants RED). The dp8 lane later made both files hold on every leg: the raw-write witness accepts a short count (ecb), and a premise row runs where the rows cannot (PE and agnos for both files, cx for net_connect_nb_eintr). CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `_tn_io_read_full` (lib/tls_native_conn.cyr:803) returns `TLS_ERR_IO` on `r <= 0`, the blocking loop of `_tn_io_write_all` (:841) on `w <= 0`, and `net_connect_sa_nb`'s poll (lib/net.cyr:1084) leaves `_NET_CONN_NB_ERR` when poll returns < 0.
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
