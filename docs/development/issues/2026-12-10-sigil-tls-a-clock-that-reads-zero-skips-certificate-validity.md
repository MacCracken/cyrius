# A clock that reads 0 turns off certificate validity checks in native TLS — open

**Status:** 🟡 **OPEN** — by design today: `_tn_now_unix`'s comment chooses it for a dead RTC.
**Placement:** 6.7.22 — native TLS and the resolver (picked at the open, 2026-12-18; wave 1, lane tls, unit T1) — never 7.x.
**Discovered:** 2026-12-10, by sigil 3.14.1's audit (finding X509-TIME-1).
**Severity:** Low. An expired or not-yet-valid certificate is accepted on a host whose clock cannot be read.
**Affects:** cyrius ≤ 6.7.18 (`lib/tls_native_conn.cyr`: `_tn_now_unix`; its callers in `tls_native_conn.cyr` and
`tls_native_hs13.cyr`).

## Summary

sigil's `_x509_in_window(cert, 0)` answers 1: 0 is the documented "do not check the dates" value, which SGX / TDX / SEV-SNP
callers pass on purpose. `_tn_now_unix` returns 0 when the clock cannot be read (agnos's `sys_time_unix`, a custom
transport's `now_fn`, whose contract says "0 = unknown"; a failed `clock_gettime`, whose result is not checked, leaves
whatever the buffer held). So a handshake on such a host verifies every certificate with its dates ignored, and says nothing.

One value means two things, and the second is a failure that reads as the first.

## Reproduction

By reading (not run): with a transport whose `now_fn` returns 0 (`tls_native_set_transport(0, 0, &zero_fn)`), every
`_x509_in_window` call of the handshake answers 1, so an expired certificate from a trusted root is accepted.

## Proposed fix

In the two callers of `_tn_now_unix`, fail the handshake when it answers 0 or less, and check `clock_gettime`'s return. A
host that really has no clock can opt out by name, for example a setter on the context, so that the choice is visible.

The alternative is sigil's: refuse 0 and add an explicit "unchecked" value. It changes every caller at once, so sigil's
maintainer prefers the change here.

## Consumer-side workaround

A freestanding host can install a `now_fn` that returns a fixed date after its build date instead of 0.
