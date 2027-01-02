# A TLS 1.2 server that warns *unrecognized_name* (112) before its ServerHello ends our handshake — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.9** (commit 97b3d3785): as proposed. One alert of two bytes, at the warning level and with the number 112, in front of the ServerHello of a TLS 1.2
handshake, is passed over. A second one, a fatal one, one behind the ServerHello, one in TLS 1.3 and every other number end the handshake as before, and the certificate has to be the host's. The program
above connects against OpenSSL 4.1.1. Rows N1 to N3 of tests/gates/platform/tls_fallback_openssl.sh, and group N of tests/tcyr/crossos/tls_native_fallback.tcyr on the five machines.
CHANGELOG [6.8.9].
Was: 🟡 **OPEN** — run with 6.8.7 and with 6.8.8's tree against OpenSSL 4.1.1, 2026-12-31: the native backend refuses
the server with both, and OpenSSL's own client connects.
**Placement:** 6.8.9 (agent default, 2026-12-31: beside sandhi 1.15.0, which makes the second try with TLS 1.2)
**Discovered:** 2026-12-31, by the review of 6.8.8's second try with TLS 1.2
**Severity:** Medium: a server that other clients reach cannot be reached. The libssl backend reaches it
**Affects:** the native TLS backend since 6.6.13, every target

## Summary

A server may not know the host name that a client sends. RFC 6066 §3 lets it go on, and says that sending the alert
*unrecognized_name* at the warning level is not recommended, for clients do not agree on what it means. Older servers send
it, and then their ServerHello. Our TLS 1.2 client takes any alert in a handshake for the peer's refusal and gives up. It
matters more since 6.8.8: a second try with TLS 1.2 (`tls_set_fallback`) goes to just such servers.

## Reproduction

`c.pem`, `k.pem`: a self-signed certificate for `localhost` and its key. `c2.pem` is a copy of `c.pem`.

```sh
openssl s_server -accept 127.0.0.1:4433 -cert c.pem -key k.pem -tls1_2 -rev \
    -servername foo.example -cert2 c2.pem -key2 k.pem
```

A client through `lib/tls.cyr` that trusts `c.pem`, asks for `localhost` and is set to TLS 1.2 in its hook
(`tls_native_set_version_range(handle, TLS_VERSION_1_2, TLS_VERSION_1_2)`):

| | 6.8.7 | 6.8.8 |
|---|---|---|
| native | `tls_connect_complete` 0, `TLS_ERR_ALERT` | the same; `tls_get_peer_alert` says 112 |
| libssl (`tls_set_backend(TLS_BACKEND_LIBSSL)`) | connects | connects |
| `openssl s_client -connect 127.0.0.1:4433 -servername localhost -tls1_2` | connects | connects |

Want: the native client connects.

## Root cause

`_tn_hs_expect_ct` (`lib/tls_native_conn.cyr`): any alert where a handshake record is due fails the ctx, whatever its level
(6.6.13). The TLS 1.2 client reads its first record through it (`lib/tls_native_hs12.cyr`).

## Proposed fix

In a TLS 1.2 handshake, and only there, an alert of two bytes with the level *warning* and the number 112, read before the
ServerHello, is passed over, once. Every other alert ends the handshake as now, and nothing changes in TLS 1.3, whose alerts
have no level that counts (RFC 8446 §6). The host's name in the certificate is checked as before, so the client never goes on
with a server that it did not ask for.

## Workaround

The libssl backend, for that server.

## Acceptance

The program above connects, and is refused when the certificate is another host's. A second 112, a fatal one, one behind the
ServerHello, and one in TLS 1.3 end the handshake. Rows in `tests/gates/platform/tls_fallback_openssl.sh` or beside it, and a
line in [the contract](../../lib-tls-contract.md#why-it-failed).
