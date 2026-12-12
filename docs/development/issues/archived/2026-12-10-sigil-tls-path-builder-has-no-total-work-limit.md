# The TLS path builder has no limit on the total work one peer's certificates can cause — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** — **CYRIUS-2026-0052** (a vulnerability, judged at the 6.7.19 integration; the ledger row has the attacker and boundary) (lane net, commit `0a2ad9317`; no user decision was needed, per the brief; weighting the signature charge is the lane's default): both halves of the proposed fix. First, one budget per path search, charged before each step, for both roles. Signature work is capped at 64 P-256 verifies: P-256 / Ed25519 count 1, P-384 3, RSA ⌈n_len² × 8 × e_len / 2^22⌉ (RSA-4096 2, RSA-4096 with a 128-bit exponent 8). nameConstraints are capped at 2^20 units, sigil's names × subtree weight, with a check past `X509_NC_CHECK_MAX` charged the cap. A search that runs out fails with `TLS_ERR_CERT_INVALID`. Second, `_tn_nc_below_ok` no longer re-checks the pair `_x509_verify_link` has just checked. The exception is a CA-flagged leaf, which the link checks as a CA and the walker still checks as the leaf. The total the filing left unmeasured, measured on adversarial chains: before, 5.7–24 s of CPU per Certificate message on a Raspberry Pi and 0.6–9 s on the other hosts; after, 1.6–2.8 s on the Pi, 0.73–1.1 s on cass and 0.15–0.36 s on x86_64 Linux, ecb and ach. Real chains spend a handful of signatures and a few dozen units. Raising sigil's per-check limit, which the filing names as the step after a total exists, is sigil's own call and unchanged here. Rows: tests/tcyr/crossos/tls_native_name_constraints.tcyr 84 → 156. They pin the exact spend of real chains; the bud_x cycle refused at [64, 540] and the bud_h cycle at [18, 1,042,416]; a forged RSA leaf under 16 × RSA-4096-e128 refused after 8 checks; and the CA-flagged leaves. Seven mutants go RED. 156 / 156 on x86_64, qemu-aarch64, wine, pi, ecb, ach and cass; tls_native_name_constraints_openssl and tls_native_client_auth_openssl are green. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — sigil 3.14.1 limits one name-constraint check; nothing limits their sum.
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
