# Native TLS: a write that fails on a reset fails the ctx, and the peer's alert already queued is never read — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): a `TLS_ERR_IO` from the record write path fails the ctx, and nothing reads the records already queued on the socket first.
**Placement:** 6.7.22 — native TLS and the resolver (picked at the open, 2026-12-18; wave 1, lane tls, unit T1) — never 7.x.
**Discovered:** 2026-12-07, by the review of sandhi 1.14.1's repairs.
**Severity:** Low. A server's TLS refusal reads as a socket failure, which a client may retry.
**Affects:** cyrius ≤ 6.7.18 (`lib/tls_native_conn.cyr`).

## Summary

A TLS 1.3 server that refuses the client's certificate sends its fatal alert (`certificate_required` or
`bad_certificate`) after the client's handshake has completed, and closes. When it closes with the client's bytes
still unread, its kernel resets the connection, and the client's next `tls_write` (the request) fails `TLS_ERR_IO`
and fails the ctx. Every later `tls_read` then answers `TLS_ERR_IO`, and the alert is never read, although it arrived
before the reset and is still in the socket's receive queue (Linux keeps queued data readable after a reset). The
client reports a socket failure for what was the server's refusal.

## Reproduction

A native TLS 1.3 server requiring a client certificate, and a client connecting without one, on loopback: the
client's handshake completes, `tls_write` returns -12 (`TLS_ERR_IO`), then `tls_read` returns -12. Measured by sandhi
on cyrius 6.7.18 in 5 of 5 tries.

## Proposed fix

When a record write fails with `TLS_ERR_IO` on a connected ctx, read the records already queued on the socket without
waiting before failing the ctx; when one opens to an alert, fail the ctx with `TLS_ERR_ALERT` instead, so a later
`tls_read` reports it, as a read that met the alert would. (A stack whose reset discards the receive queue loses the
alert either way.)

## Consumer-side workaround

None that recovers the alert. Since 1.14.1 sandhi classifies a failed read by the code the ctx recorded (an alert
reads as a TLS error), so this case alone reads as a connection error. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 12.
