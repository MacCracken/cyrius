# A distrusted certificate is matched by its whole encoding, so a re-encoded copy is not — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane tls, TL-1, commit `270a518c3`. A copy of a distrusted certificate that carries the other valid ECDSA signature, (r, n - s), is refused: the policy's deny certs and the walk of Windows' Disallowed store compare the tbsCertificate, what the issuer signed, and not the whole DER. An entry whose DER cannot be read still matches itself, byte for byte. The certificate's TLV is read in place rather than through sigil's `x509_cert_tbs`. No decision was needed. Judged a vulnerability at the wave-1 integration: CYRIUS-2026-0060, P3, Windows with the native backend, 6.6.14 through 6.7.21. Rows: tests/tcyr/crossos/tls_system_trust_store.tcyr, `test_policy_deny_twin` on every target, both directions, and two memory-store rows on Windows; run on cass over its real stores, with two mutants RED. CHANGELOG [6.7.22])

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN**.
**Placement:** 6.7.22 — native TLS and the resolver (picked at the open, 2026-12-18; wave 1, lane tls, unit T1) — never 7.x.
**Discovered:** 2026-12-10, by sigil 3.14.1's audit (beside finding X509-IDENT-1).
**Severity:** Low. Anyone who holds the distrusted certificate can make the second form; the deny keys and signature
hashes still catch what they list.
**Affects:** cyrius ≤ 6.7.18 (`lib/tls_native_hs12.cyr`: the policy's deny certs, `_tn_pol_der_denied`, fed from Windows'
Disallowed store).

## Summary

`_tn_pol_der_denied` compares a certificate with the policy's deny certs byte for byte over the whole DER. The part of a
certificate that its issuer signed is the TBSCertificate; the signature around it is not covered by anything. An ECDSA
signature (r, s) always has a second valid form, (r, n − s), so anyone can turn a distrusted ECDSA-signed certificate into
another DER that verifies just the same, with the same key and names, and matches no deny cert.

sigil 3.14.1 refuses non-canonical DER outside the signed part, so the encodings other than that one are gone. The
second signature is not an encoding problem and cannot be refused: both forms are valid.

## Proposed fix

Compare the TBSCertificate: sigil 3.14.1 exports `x509_cert_tbs(cert)` and `x509_cert_tbs_len(cert)`, the signed bytes of a
parsed certificate. Take the deny cert's TBS once when the policy is built (it is a certificate, so sigil parses it;
keep the whole-DER compare for one that does not parse).

## Consumer-side workaround

None. A deny key (the CTL's public-key entries) matches whatever the signature is.
