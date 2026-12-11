# The TLS path builder has no limit on the total work one peer's certificates can cause — open

**Status:** 🟡 **OPEN** — sigil 3.14.1 limits one name-constraint check; nothing limits their sum.
**Placement:** unpinned.
**Discovered:** 2026-12-10, by sigil 3.14.1's audit (finding X509-NC-1, its residual).
**Severity:** Medium. CPU spent on a peer that has not been authenticated yet.
**Affects:** cyrius ≤ 6.7.18 (`lib/tls_native_hs12.cyr`: `_tn_verify_chain`, `_tn_nc_below_ok`); both roles, the server's
when it asks for client certificates.

## Summary

For each issuer-matching CA at each depth, `_tn_verify_chain` calls `_x509_verify_link` (a signature, then the CA's
nameConstraints against the child), and then `_tn_nc_below_ok`, which checks the same CA's nameConstraints against the
leaf and every other certificate already on the path. The child is therefore checked twice, and the number of checks
grows with both the candidates and the path length. All of it runs on certificates the peer chose.

sigil 3.14.1 made one check finite: names times subtree weight may not exceed `X509_NC_CHECK_MAX` (2^16; about 9 ms at
the limit on the development host), and a forged link is refused on its signature before any constraint work. It cannot
bound the sum, because only the builder sees the whole search. The total for a handshake has not been measured.

## Reproduction

By reading: `_tn_nc_below_ok` starts at `k = 0`, the leaf, for every `ca`; and at depth 0 `_x509_verify_link(cur, P)` has
already run `x509_name_constraints_check` on the same pair.

## Proposed fix

One budget for the whole search, held by `_tn_verify_chain` and spent by every signature and every constraint check;
when it runs out the handshake fails with `TLS_ERR_CERT_INVALID`. rustls's webpki does this
([`verify_cert.rs`](https://github.com/rustls/webpki/blob/main/src/verify_cert.rs)): 100 signatures and 250,000 name
comparisons per path search. sigil can export the cost of one check (names × subtree weight) if that is the unit
wanted; ask, it is a small addition.

A smaller first step: skip the pair `_x509_verify_link` has just checked (`path[depth]` against the new CA).

Once a total exists, sigil can raise its per-check limit. 2^16 is stricter than OpenSSL's 2^20 only because the check
repeats here, and it refuses a few real, now expired, certificates.

## Consumer-side workaround

None needed for correctness. sigil's per-check limit is the mitigation.
