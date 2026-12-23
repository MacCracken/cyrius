# sigil 3.16.0 refuses a time of 0, so `tls_native_set_time_unchecked` refuses every certificate once it is folded — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commit `449cf6100`, with the refold. cyrius's 0 stays its word for *unchecked* and is given to sigil as `X509_TIME_UNCHECKED` at the one entry of the path search (agent default a5). The filed script: tls_native_client_auth 671 passed, 0 failed; tls_native_refusal_log 220, 0). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — nothing is broken in 6.8.0, which folds sigil 3.14.10. Measured 2026-12-22 on a copy of `0a08e05ed`
(6.8.0) with the unreleased sigil 3.16.0 bundle in `lib/`, x86_64 Linux: 67 rows of two test files fail.
**Placement:** 6.8.1 — tls lane, wave 1, unit T1 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, by sigil's 3.16.0 release check, which runs cyrius's own tests on the new bundle.
**Severity:** Medium — if the refold ships without it, a program that asked for unchecked dates by name cannot connect to or
authenticate anyone. It fails closed. None of the 20 consumer repositories sigil's check covers uses the mode.
**Affects:** `lib/tls_native_conn.cyr`, `lib/tls_native_hs12.cyr`, `lib/tls_native_hs13.cyr` since 6.7.22, with sigil >= 3.16.0.

## Summary

Up to 3.15.3, sigil's `_x509_in_window(cert, 0)` answers 1: 0 meant "do not check the dates", and a failed clock reads 0 too
(sigil's audit finding X509-TIME-1). From 3.16.0 sigil refuses 0 and every other time below 1, by decision of the maintainer. A
caller that wants no date check passes the new public constant `X509_TIME_UNCHECKED` (`0x8000000000000000`), which no clock returns.

6.7.22 closed cyrius's half: `_tn_verify_now` fails the handshake with `TLS_ERR_CLOCK` when the clock cannot be read. It still
answers 0 for a ctx that called `tls_native_set_time_unchecked(ctx, 1)`, and that 0 reaches `_x509_in_window`
(`lib/tls_native_hs12.cyr:4070` and `:4134`), which now refuses the leaf as out of its dates. A caller of
`tls_native_client_verify_chain(ctx, 0)`, whose comment says "0 checks no dates" (`:4175`), gets the same refusal.

The earlier filing: [2026-12-10-sigil-tls-a-clock-that-reads-zero-skips-certificate-validity.md](archived/2026-12-10-sigil-tls-a-clock-that-reads-zero-skips-certificate-validity.md).

## Reproduction

In a copy, so that the checkout stays as it is. `$SIGIL` is a sigil checkout at 3.16.0.

```sh
T=$(mktemp -d); git archive HEAD | tar x -C "$T"; mkdir -p "$T/build"; cp build/cycc "$T/build/"
cp "$SIGIL/dist/sigil.cyr" "$T/lib/sigil.cyr"; cd "$T"
for t in tls_native_client_auth tls_native_refusal_log; do
  ./build/cycc < tests/tcyr/crossos/$t.tcyr > $t && chmod +x $t && CYRIUS_TEST_ENV=1 ./$t | tail -1
done
```

| | sigil 3.15.3 | sigil 3.16.0 |
|---|---|---|
| `tls_native_client_auth.tcyr` | 671 passed, 0 failed | 608 passed, 63 failed |
| `tls_native_refusal_log.tcyr` | 200 passed, 0 failed | 196 passed, 4 failed |

The first failure is `the server, no clock, a valid leaf: authenticated (got -6, expected 0)`. The other 106 tests and fuzz
harnesses that include sigil, TLS, sandhi, HTTP or WebSocket give the same result with both versions.

## Root cause

One value for two layers: 0 is cyrius's word for "unchecked", and sigil no longer shares it.

## Proposed fix

Two forms, each tried on such a copy with the 67 test files that name TLS, sigil or X.509. Neither is applied anywhere.

1. **Translate at the one entry of the path search**, `_tn_chain_search` (`lib/tls_native_hs12.cyr:4062`):

   ```cyrius
   if (now_unix == 0) { now_unix = X509_TIME_UNCHECKED; }
   ```

   All 67 pass and no test changes. 0 stays cyrius's own word for "unchecked", so `tls_native_client_verify_chain(ctx, 0)` keeps
   its contract, and a dead clock still cannot get there: `_tn_verify_now` stops it first.
2. **Use the constant from the start.** `_tn_verify_now` returns `X509_TIME_UNCHECKED` (`lib/tls_native_conn.cyr:430`). Its two
   callers take any negative time for an error, and the constant is negative, so `if (now < 0)` becomes
   `if (now == TLS_ERR_CLOCK)` at `lib/tls_native_conn.cyr:463` and `lib/tls_native_hs13.cyr:2751`. One row then needs the new
   value (`tls_native_client_auth.tcyr:846`, which expects 0); the rest pass. `tls_native_client_verify_chain(ctx, 0)` refuses
   from then on, which is a change for its callers.

⚠ With form 2, changing only line 430 is not enough: 60 and 4 rows still fail, because the callers return the constant as if it
were an error code.

Comments that become untrue either way: `lib/tls_native_conn.cyr:368` ("to sigil's `_x509_in_window` it means …") and the ones
above `_tn_verify_now`.

## Consumer-side workaround

Only for a program that pins sigil 3.16.0 or later itself on cyrius 6.8.0 or older **and** uses this mode: install a `now_fn` that
returns a fixed date after its build date, in place of the mode, or keep the older sigil. No such program is known.
