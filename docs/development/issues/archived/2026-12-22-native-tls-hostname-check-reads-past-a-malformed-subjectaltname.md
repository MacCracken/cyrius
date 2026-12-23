# The native hostname check reads past a malformed `subjectAltName` into what follows it, and matches a name there — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commit `423d2a303`. A malformed list names no host, not even one before the damage (agent default a6), and native TLS's DER readers keep to the element they read in. A bug, no ledger id: only a CA the program trusts can sign such a certificate. Rows: tests/tcyr/crossos/tls_hostname_verdicts.tcyr, tests/data/mutants/tls_san.txt). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on `0a08e05ed` (6.8.0, sigil 3.14.10), x86_64 Linux: `tls_connect` accepts a
server certificate that OpenSSL 4.1.1, Python's `ssl` (OpenSSL 3.5.10) and cyrius's own libssl backend refuse.
**Placement:** 6.8.1 — tls lane, wave 1, unit T5 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22 during sigil's 3.16.0 release check
**Severity:** Low — a CA the program trusts, with no name constraints, must have signed the malformed extension, and such a
CA can sign the name itself. Filed as a bug; whether it is a ledger entry is triage's to judge (*Who can cause it*).
**Affects:** `_tn_cert_san_match` (`lib/tls_native_conn.cyr:151`), here since 6.0.30, in 6.8.0. Run with sigil 3.14.10 (what
6.8.0 folds), 3.15.3 and the unreleased 3.16.0: the same result with each.

## Summary

`_tn_cert_san_match` checks every DER length against the end of the certificate, never against the element it sits in. A
name list that claims to be longer than its extension is therefore read on into the next one, and a TLV there that looks
like a dNSName or an iPAddress is compared with the host like a listed name. sigil's `x509_parse` lets such a certificate
through when the extension is not critical, so the handshake completes. OpenSSL treats the whole certificate as invalid.

## Reproduction

From a cyrius checkout; everything is written to a temporary copy. The list claims 39 bytes and its extension holds 17 of
them: `www.good.test`, and the first two bytes of a URI that covers the next extension's header. The next extension,
`1.2.3.4`, holds the bytes of a dNSName `victim.test`.

```sh
T=$(mktemp -d); git archive HEAD lib | tar x -C "$T"; mkdir "$T/build"; cp build/cycc "$T/build/"; cd "$T"
cat > leaf.cnf <<'END'
[x]
subjectAltName = DER:30:27:82:0d:77:77:77:2e:67:6f:6f:64:2e:74:65:73:74:86:09
1.2.3.4 = DER:82:0b:76:69:63:74:69:6d:2e:74:65:73:74
END
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -subj /CN=ca -addext keyUsage=critical,keyCertSign
openssl req -newkey rsa:2048 -nodes -keyout leaf.key -out leaf.csr -subj /CN=leaf
openssl x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -extfile leaf.cnf -extensions x -out leaf.pem
openssl x509 -in ca.pem -outform DER -out ca.der; openssl x509 -in leaf.pem -outform DER -out leaf.der
cat > probe.cyr <<'END'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/tls.cyr"

fn ask(ca, can, leaf, host): i64 {
    var c = tls_native_new_client(host, strlen(host));
    tls_native_set_ca_bundle(c, ca, can, 1);
    store64(c + TLS_CTX_OFF_SERVER_CERT, leaf);          # as the server's Certificate message leaves it
    print(host, strlen(host));
    print(": chain ", 8);
    print_num(tls_native_client_verify_chain(c, clock_epoch_secs()));
    print(", hostname ", 11);
    print_num(tls_native_client_verify_hostname(c));
    print("\n", 1);
    return 0;
}

fn main() {
    alloc_init();
    var ca = alloc(8192);
    var can = file_read_all("ca.der", ca, 8192);
    var der = alloc(8192);
    var n = file_read_all("leaf.der", der, 8192);
    var leaf = alloc(X509_CERT_SIZE);
    print("x509_parse ", 11);
    print_num(x509_parse(der, n, leaf));
    print("\n", 1);
    ask(ca, can, leaf, "victim.test");
    ask(ca, can, leaf, "www.good.test");
    ask(ca, can, leaf, "other.test");
    return 0;
}
var r = main();
sys_exit(r);
END
./build/cycc < probe.cyr > probe && chmod +x probe && ./probe
openssl verify -CAfile ca.pem -verify_hostname victim.test leaf.pem
openssl verify -CAfile ca.pem -verify_hostname www.good.test leaf.pem
```

The `invalid certificate` lines `openssl x509` prints on the way are its complaint about this extension; it signs it all the
same.

Got (0 is `TLS_OK`, -7 `TLS_ERR_CERT_HOSTNAME_MISMATCH`):

```
x509_parse 1
victim.test: chain 0, hostname 0
www.good.test: chain 0, hostname 0
other.test: chain 0, hostname -7
```

Expected: no host matches. `openssl verify` refuses the certificate for both hosts, and with no host asked for: `error 20 at
0 depth lookup`, with `ossl_x509v3_cache_extensions:invalid certificate`.

The same through a real handshake: a certificate of this shape behind `openssl s_server`, `tls_connect_with_ctx_hook` with
that CA loaded. The native backend connects as `victim.test`. The libssl backend, Python's `ssl` and `openssl s_client`
refuse.

## What gets through, and what does not

Each row was run with sigil 3.14.10, 3.15.3 and 3.16.0; the three agree.

| certificate | `x509_parse` | chain | hostname |
|---|---|---|---|
| the one above, not critical | accepted | ok | **matches** |
| the same with an iPAddress `7f000001` outside, host `127.0.0.1` | accepted | ok | **matches** |
| the list fits its extension and its last entry is cut short; a name listed before that entry | accepted | ok | **matches** |
| a well-formed list with more bytes after it in the extension; a name in the list | accepted | ok | matches, as in OpenSSL |
| the overrunning list, marked critical | refused | — | — |
| under a CA with nameConstraints (a DNS one, an IP one) | accepted | refused | (matches) |
| the list reaches into the signature, and the name was written there afterwards | accepted | refused | (matches) |
| the list reaches past the certificate, and the name was appended after it | accepted | ok | no match |

- **Critical:** 3.14.10 refuses every critical `subjectAltName`; 3.15.3 and 3.16.0 refuse a malformed one.
- **A constrained CA:** sigil's name-constraint check walks the list inside its extension and refuses a malformed one. A
  constrained CA cannot use this to vouch for a name outside its constraints. Run with the constraints on the root and on an
  intermediate. Six million random changes per sigil version to the extensions of such certificates, signature check stubbed
  out, found no exception: none of those that matched `victim.test` passed a chain that permits only `good.test`.
- **Bytes outside the signed part:** the walk does read the signature, but the CA made that, over the malformed extension,
  and `_tn_connect_verify` (`:460`) runs the chain check first. The one change that still verifies is an ECDSA signature's
  other form (r, n - s), which anybody can compute and nobody can choose. sigil refuses an outer `signatureAlgorithm` that
  differs from the signed one. So nobody but the CA can supply the bytes that match.

## Who can cause it

A trusted CA has to sign the extension. One case is not the CA's own choice: a CA that copies extensions from a certificate
request without reading them. `openssl x509 -req -copy_extensions copyall` and `openssl ca` with `copy_extensions = copy`
both signed a request carrying the two extensions above, and the native check then matched `victim.test`. Such a CA signs a
well-formed `DNS:victim.test` just as readily, so this adds something only where the CA checks the names it can read and
signs bytes it cannot. Whether any CA does that was not looked into.

For triage: the ledger keeps two findings of this kind, a hostname check laxer than OpenSSL's that takes a certificate from
a trusted CA to exploit: `CYRIUS-2026-0018` (an IP host against dNSName entries) and `CYRIUS-2026-0022` (`*.com` as a
wildcard), both P3, the attacker an "on-path MITM" with such a certificate. The difference here is that the CA has to sign a
malformed extension. This file claims no id.

## Root cause

`_tn_der_hdr(buf, buf_len, pos, …)` checks a TLV against `buf_len`, and every call in `_tn_cert_san_match` passes `der_len`,
the whole certificate: `:160`, `:169`, `:177`, `:183`, `:187`, `:196`, `:199`, `:204`, `:210`. `:204` reads the GeneralNames
header without comparing its end with the OCTET STRING's (`vcp + vcl`), and the loop from `:207` runs to that claimed end.
It also returns 1 at the first match (`:215`, `:222`), before the rest of the list has been read.

The other readers built on `_tn_der_hdr`, all in `lib/tls_native_hs12.cyr`:

- `_tn_cert_eku_client_auth` (`:3133`) has the same shape, but nothing reaches it malformed. It is asked only about a
  certificate sigil parsed and found an extendedKeyUsage in, and `x509_parse` refuses one that does not fill its extension
  exactly (run: two overrunning ones, refused by all three versions).
- `_tn_spki_md5` (`:3512`), `_tn_tbs_sigalg` (`:3662`) and `_tn_der_tbs` (`:3769`) pass the end of the enclosing element,
  but for the TBSCertificate's own header in the first (read, not run).

## Proposed fix

Pass each call the end of the element it reads inside, and answer a match only after the whole list has been read:

```cyrius
if (_tn_der_hdr(der, vcp + vcl, vcp, &gp, &gl) != 0x30) { return 0; }
var hit = 0;                                    # set where the loop returned 1; `return hit;` after the loop
```

with `cp + cl` at `:160`, `tbs_end` at `:169`, the end of `[3]` at `:177`, `ext_end` at `:183`, `ext_next` at `:187` /
`:196` / `:199` and `gn_end` at `:210`. Tried on a copy, applied nowhere: the rows marked **matches** become -7 with all
three sigil versions, a well-formed certificate still matches, and 64 of the 65 `tests/tcyr/*/tls*.tcyr` files give the same
counts as before (sigil 3.14.10; `tls_native_realpeer.tcyr` needs the network and was not run). Giving
`_tn_cert_eku_client_auth` the same bounds would keep it from depending on sigil's check.

A choice, not part of the repair: adding `if (gp + gl != vcp + vcl) { return 0; }` also refuses a list with bytes after it.
That is what DER asks and what sigil does under a constrained CA, but `X509_check_host` and `openssl verify` accept such a
certificate, and `_tn_host_match` above it is documented to match exactly as OpenSSL does. The tests pass either way.

Rows for a test: the certificate above for both hosts, its iPAddress twin, and the list whose last entry is cut short.
`tests/tcyr/crossos/tls_hostname_verdicts.tcyr` already asks OpenSSL beside the native check (`X509_check_host`,
`X509_check_ip_asc`); 4.1.1 answers 0 for each of them.

## Consumer-side workaround

None is needed with CAs that do not sign malformed extensions. Otherwise: the libssl backend refuses these certificates, or
a program can pin the server's key with `tls_get_peer_spki_der` after the handshake.
