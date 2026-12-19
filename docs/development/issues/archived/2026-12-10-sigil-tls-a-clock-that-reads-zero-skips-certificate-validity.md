# A clock that reads 0 turns off certificate validity checks in native TLS — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane tls, TL-2, commit `70f6448a9`. A handshake that verifies its peer fails `TLS_ERR_CLOCK` (-24), client and server, TLS 1.3 and 1.2, when the wall clock answers 0 or less or `clock_gettime` fails. With the filed `now_fn` that returns 0 an expired certificate was accepted. A host without a clock opts out by name with `tls_native_set_time_unchecked(ctx, 1)`, the setter the filing proposed; `TLS_VERIFY_NONE` reads no clock. This is a2, an agent default taken at the open (2026-12-18), not a user decision. sigil is unchanged: 0 is still its "do not check the dates". Rows: tests/tcyr/crossos/tls_native_client_auth.tcyr (a clock of 0 and of -5, an expired and a valid leaf, the opt-out, and a seccomp filter that makes `clock_gettime` fail on x86_64 and pi) and tests/tcyr/crypto/tls_native_scaffold.tcyr; two mutants RED. Not run on agnos, which has no host here. CHANGELOG [6.7.22])

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — by design today: `_tn_now_unix`'s comment chooses it for a dead RTC.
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
