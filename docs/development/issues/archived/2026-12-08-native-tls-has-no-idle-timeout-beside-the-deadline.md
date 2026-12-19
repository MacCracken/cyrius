# Native TLS: with a deadline set there is no inactivity timeout, and no way to ask whether plaintext is held — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane tls, TL-5, commit `abc5df956`, its contract text completed by TL-17r, `83fcfe342`. Both proposals landed, on both backends: `tls_set_idle_timeout(ctx, ms)` ends a wait in which no byte moved for `ms` with `TLS_ERR_TIMEOUT`, beside the deadline or alone, and starts again whenever bytes move, so a slow live transfer is not cut; `tls_pending(ctx)` is the plaintext already held. `tls_native_set_idle_timeout` and `tls_native_pending` do the same on a bare ctx. No decision was needed; the code is 6.7.21's a10 / a22. Limits: a custom transport is bounded between its calls only, and Windows takes a 16 MiB send whole, so a slow reader there is not seen as progress. sandhi honours `read_ms` / `write_ms` under `total_ms` once a release of its own calls the verb. Rows: tests/tcyr/crossos/tls_native_idle_timeout.tcyr and tests/tcyr/crypto/tls_libssl_idle_timeout.tcyr, eight mutants RED; agnos on the fake kernel only, tests/gates/platform/agnos_tls_deadline.sh axis 6. CHANGELOG [6.7.22])

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `tls_set_deadline` (lib/tls.cyr:1271) is the only time bound a native ctx takes; there is no `tls_set_idle_timeout` and no `tls_pending`.
**Placement:** 6.7.22 — native TLS and the resolver (picked at the open, 2026-12-18; wave 1, lane tls, unit T1) — never 7.x.
**Discovered:** 2026-12-07, by sandhi 1.14.1's P(-1) audit (finding S3-04) and its review.
**Severity:** Medium. Under a deadline, a client cannot keep a per-read / per-write inactivity timeout on HTTPS.
**Affects:** cyrius ≤ 6.7.18 (`lib/tls_native_conn.cyr`, `lib/tls.cyr`).

## Summary

With a ctx deadline set, a native record read waits for readiness until the deadline (`_tn_wait`) and a write runs
non-blocking until it, so the socket's `SO_RCVTIMEO` / `SO_SNDTIMEO` no longer apply. sandhi arms the deadline with a
request's `total_ms`, which is what bounds a dribbled record or a stalled write. Its `read_ms` / `write_ms` are
inactivity timeouts, and under a deadline there is no way to keep them:

- Arming the deadline with `now + read_ms` caps a whole record (16 KiB) or a whole `tls_write`, so a slow but live
  transfer fails. The review of sandhi 1.14.1 caught exactly that, and it was reverted before release.
- sandhi cannot wait for readiness itself before `tls_read`, because the TLS layer may already hold plaintext and
  nothing says so.

The same accessor would let a client pool tell a TLS connection holding plaintext past its response (a server that
sent more than it framed) from a clean one.

## Reproduction

```sh
grep -n '^fn tls_set_deadline\|^fn tls_set_idle\|^fn tls_pending' lib/tls.cyr lib/tls_native*.cyr   # only the deadline
```

## Proposed fix

An idle timeout on the ctx, `tls_set_idle_timeout(ctx, ms)`, re-armed whenever bytes move and applied together with
the deadline in `_tn_wait`; or a `tls_pending(ctx)` accessor (bytes of plaintext held), so a caller can wait for
readiness itself. sandhi then honours `read_ms` / `write_ms` under `total_ms` too.

## Consumer-side workaround

With `total_ms` set, sandhi's client bounds a TLS read or write by the deadline only (documented in sandhi's
`docs/guides/timeouts.md`). sandhi's server waits for readiness itself up to `idle_ms` before the handshake and each
request read, and arms only `request_ms` on the TLS call; a peer that stops mid-record is then bounded by
`request_ms`, not `idle_ms`. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 6.
