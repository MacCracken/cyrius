# `lib/tls.cyr` — the contract

What a program may rely on when it calls the public functions of `lib/tls.cyr`: what each takes, answers and leaves
behind, on both of its backends. It holds for 6.8.8. A release in parentheses, `(6.8.3)`, is the first in which the
sentence before it holds; what has no mark held before 6.7.0. How a behaviour came to be is in the
[CHANGELOG](../../CHANGELOG.md); a short description of each function is in the
[reference](../stdlib-reference.md#tlscyr).

A change to `lib/tls.cyr` keeps what is written here, or changes this file in the same commit and says so in its
CHANGELOG entry. New functions may come at any time. What a program must not rely on is under [Stability](#stability).

## The two backends

One set of functions stands before two TLS stacks:

1. **native**, `lib/tls_native.cyr`: cyrius's own stack, and the default. TLS 1.3 and 1.2 (AEAD suites only), client and
   server, ALPN, client certificates, the system's roots, hostname checks. It runs on every target but cx, and is the
   only backend on macOS, Windows, agnos, aarch64, riscv64 and bare metal.
2. **libssl**, OpenSSL 3's `libssl.so.3` and `libcrypto.so.3`, on x86_64 Linux, loaded through `lib/fdlopen.cyr`, which
   needs the [dlopen helper](../stdlib-reference.md#fdlopencyr). Build with `-D CYRIUS_TLS_LIBSSL` for a program with
   this backend alone, or call `tls_set_backend(TLS_BACKEND_LIBSSL)` in a default build.

What is written here holds for both, unless a row names one of them.

- Every handle (a connection's `ctx`, the `handle` a hook receives, a `session`) is a number to keep and to pass on.
  Never read through one, and never assume what it points to: a hook's `handle` is an `SSL_CTX*` on libssl and the
  native ctx on native.
- Configure a connection with the `tls_set_*` and `tls_ctx_*` functions, which work on both backends. `tls_dlsym` is the
  one function that shows libssl itself (see [the escape hatch](#the-escape-hatch)).

| Function | Answers | Contract |
|---|---|---|
| `tls_set_backend(b)` | 0 / -1 | Which backend the NEXT connect or accept builds, and which one the probes below speak of: `TLS_BACKEND_NATIVE` (1) or `TLS_BACKEND_LIBSSL` (0). -1 for any other number, and for native in a libssl-only build. It is one setting for the whole process: make it once, before any thread connects. A ctx, and a hook's handle, stay with the backend that built them, whatever is set later |
| `tls_get_backend()` | the backend | What is set: native, or libssl in a libssl-only build |

## Probes

| Function | Answers | Contract |
|---|---|---|
| `tls_available()` | 1 / 0 | Can the active backend be used? Native: always 1. libssl: 1 once it is loaded and has every symbol a connection needs, those that bind a certificate to a host among them; the first call loads it. A load that failed is not tried again |
| `tls_init_main()` | 1 / 0 | Do the first use's work now: call it on the main thread before starting TLS threads. It answers as `tls_available()`. Native: it builds the tables of the cryptography and reads the system's roots. Recommended, not required (see [Thread safety](#thread-safety)). A second call does nothing and allocates nothing; on another thread it does no harm |
| `tls_supports_session_resumption()` | 1 / 0 | 1 only when libssl is the active backend, has been loaded, and can resume sessions. Ask before you install session callbacks |
| `tls_supports_early_data()` | 1 / 0 | The same for TLS 1.3 early data. Ask before every use of it |

## Connect

### In one call

| Function | Answers | Contract |
|---|---|---|
| `tls_connect(sock, host)` | ctx / 0 | `tls_connect_with_ctx_hook(sock, host, 0, 0)` |
| `tls_connect_with_ctx_hook(sock, host, hook_fp, hook_ctx)` | ctx / 0 | The two halves below in one; on a failed handshake it closes the ctx itself. `sock` is the caller's: connected before the call, closed by the caller after `tls_close` |

**The hook** is `fn hook(hook_ctx, handle)`. It runs after the defaults below are set and before the handshake, and may
change them. An answer other than 0 ends the connect with 0. `hook_fp` = 0: no hook.

### In two halves

Between the halves a program sets a deadline or an idle timeout for the handshake, or a session to resume.

| Function | Answers | Contract |
|---|---|---|
| `tls_connect_alloc(sock, host, hook_fp, hook_ctx)` | ctx / 0 | Build the connection: set the defaults, run the hook, bind the certificate to `host`. No handshake yet. After it the caller MUST call `tls_connect_complete`, or `tls_close` |
| `tls_connect_alloc_in(a, sock, host, hook_fp, hook_ctx)` | ctx / 0 | The same with all of the connection's memory from the Allocator `a`, an `arena_allocator`, so that `tls_close(ctx); reset_via(a);` gives it back whole. `a` = 0 is `tls_connect_alloc`. libssl has its own memory and ignores `a`. See [Memory](#memory) |
| `tls_connect_complete(ctx)` | 1 / 0 | The handshake, with the peer's certificate chain and host checked before it answers 1. 0 for a failure, a deadline that passed among them. **A 0 is final**, and the ctx is still the caller's to close: see [Failure](#failure). 0 for ctx 0 |

### The defaults

| | libssl | native |
|---|---|---|
| Trusted roots | OpenSSL's default store | The system's: see [below](#the-systems-roots-native) |
| Verification | `SSL_VERIFY_PEER` | The peer's certificate chain must reach a trusted root, and its certificate must be `host`'s |
| Versions, client | OpenSSL's | **TLS 1.3 alone.** A server that speaks only TLS 1.2 refuses it, and the connect fails (`TLS_ERR_ALERT`): see [below](#a-server-with-tls-12-only) how to reach one. A program that wants TLS 1.2 from the start asks for it in the hook, `tls_native_set_version_range(handle, TLS_VERSION_1_2, TLS_VERSION_1_2)`. A client offers the highest version of its range and no other |
| Versions, server | OpenSSL's | TLS 1.3 and TLS 1.2, as the client asks; the same function narrows it |

### A server with TLS 1.2 only

A native client offers TLS 1.3 alone, so to such a server it takes two connections (6.8.8). A libssl client offers both
versions at once and needs one.

1. Connect as ever, in two halves. When `tls_connect_complete` answers 0, `tls_get_last_error(ctx)` is `TLS_ERR_ALERT` and
   `tls_get_peer_alert(ctx)` is 70 (protocol_version) or 40 (handshake_failure), the server may have TLS 1.2 only. After
   any other failure there is nothing to try again.
2. Close the ctx and its socket, connect a new socket, and make the second try with a hook that calls
   `tls_set_fallback(handle)` and returns what it answers.

```
fn hook_again(hctx, handle): i64 { return tls_set_fallback(handle); }
```

- **40 or 70.** A server that can read a TLS 1.3 hello and has TLS 1.2 only says 70, as OpenSSL's and cyrius's do. One
  that is older than TLS 1.3 sees a hello without a suite that it knows, and says 40. So does a server that has TLS 1.3
  and shares no suite or group with the client: a second try costs one connection there, and is refused.
- **Why the call.** An alert before the handshake is over can be forged, and a connection can be cut, by anyone on
  the way. Without the call that would be enough to make two sides that both have TLS 1.3 speak TLS 1.2. With it a server
  that has TLS 1.3 refuses the second try: `TLS_ERR_ALERT` with 86 (inappropriate_fallback), because the hello says that
  it is one (RFC 7507), or `TLS_ERR_VERSION`, because the server's signed random says that it has TLS 1.3 (RFC 8446
  §4.1.3). Either means that something broke the first try. Go back to TLS 1.3, never to a second try without the call.
  (`TLS_ERR_VERSION` is also what a server older than TLS 1.2 ends in: it answers with its own version, and there is
  none in common.)

### Server identity

Every connect checks the chain to a trusted root **and** that the certificate belongs to `host`, with the same answers
on both backends. What kind of name `host` is, is decided once for both (`lib/tls_hostid.cyr`; RFC 9525 §6.3):

| `host` | Looked for among | Examples |
|---|---|---|
| An IP address: dotted-quad IPv4 without leading zeros, or an RFC 4291 IPv6 address (`::` and a dotted-quad tail allowed) | the certificate's iPAddress names only, byte for byte | `127.0.0.1`, `::1`, `::ffff:1.2.3.4` |
| Any other text without a `:`, a DNS name | its dNSName names only, without regard to ASCII case. A name is a wildcard only as `*.` before two or more labels of `[A-Za-z0-9-]` (none empty, none with a hyphen at an end, no second `*`, no dot at the end), and the star stands for exactly one such label: `*.example.com` is `a.example.com`, not `example.com`, `a.b.example.com` or `a_b.example.com`. Any other name with a star is compared as it is written. The subject's CN is not asked. No list of public suffixes: `*.co.uk` is `a.co.uk` | `localhost`; `010.0.0.1` and `127.1`, which are names here as they are to `net_parse_ipv4` |
| 0, `""`, a text with a `:` that is no address, one that starts with `.` | nothing: it names nobody | `[::1]`, `fe80::1%eth0`, `.example.com` |

- **A host that names nobody is refused** while the peer is verified: `tls_connect_alloc` answers 0 on libssl,
  `tls_connect_complete` 0 on native, and the one-call forms 0 on both.
- **A certificate of another host fails the handshake.**
- **A subjectAltName that is malformed names no host** (6.8.1), not even one that stands whole before the damage.
  Malformed is: a list longer than its extension; an entry that does not fit the list, or is no GeneralName; a length
  inside a directoryName or an otherName that does not fit; anything around the list that DER does not allow, a second
  subjectAltName among it. Bytes after a whole list, inside its extension, are ignored. ⚠ Native does not read what a
  name of another form says, so a directoryName whose lengths fit and whose types are wrong does not spoil the list;
  OpenSSL refuses that certificate.
- **A hook that turns verification off owns the consequence.** After `tls_set_verify(handle, 0, 0)` no host is checked,
  and `host` = 0 connects. On libssl a verify callback that accepts errors also accepts a wrong host.
- **`host` is the name that counts.** On libssl a name of the same kind that a hook has pinned on the `SSL_CTX` is
  replaced by it, and one of the other kind (an address beside a DNS name) must match as well. To check another name,
  pass it as `host`.
- **SNI** is sent for a DNS name only.
- **libssl is refused without what this needs**: `SSL_get0_param`, `SSL_get_verify_mode`, `X509_VERIFY_PARAM_set1_host`,
  `X509_VERIFY_PARAM_set_hostflags`, `X509_VERIFY_PARAM_set1_ip_asc`, `SSL_CTX_set_verify` and `SSL_CTX_free`. If one is
  missing, `tls_available()` is 0 and every connect answers 0.

`tests/tcyr/crossos/tls_hostname_verdicts.tcyr` runs one table of names through both backends, and
`tests/gates/platform/tls_libssl_hostname_binding.sh` both backends against OpenSSL's server.

### Certificate chains (native)

- The chain must reach a trusted root, every certificate within its dates, with keyUsage, extendedKeyUsage and pathLen
  as they say.
- **extendedKeyUsage binds every certificate of the path**, the root too: one that has it must list serverAuth (for a
  server's chain) or clientAuth (for a client's), or anyExtendedKeyUsage. OpenSSL honours anyExtendedKeyUsage nowhere.
- **nameConstraints bind every certificate below the CA that has them** (6.7.18), a self-issued intermediate excepted
  (RFC 5280 §6.1.3(b)): dNSName and iPAddress names permitted and excluded, directoryName permitted, and the CN of a
  certificate at the end of the chain that has no dNSName. A CA that constrains any other form of name refuses a
  certificate that has one. One dot at the end is dropped before the comparison, so `victim.example.` is inside an
  excluded `victim.example`; OpenSSL lets it out.
- A CA that does not fit is passed over and the next one tried, so a chain that also has a right one verifies. OpenSSL
  fails at the first that does not fit.
- **What the search costs is bounded** (6.7.19). All signature checks for a chain together may cost as much as 64 P-256
  ones, and all its nameConstraints checks 2^20 units, a unit being one name against one subtree; a chain that needs
  more is `TLS_ERR_CERT_INVALID`. A CA whose own constraints need more than 2^19 is passed over (6.8.1).
- **What sigil does not read is no certificate** (6.8.1): an RSA key under 2,048 bits, an extension that stands twice, a
  byte that belongs to nothing, an RSASSA-PSS salt of another length than its hash. A server whose own certificate is
  one fails the handshake (`TLS_ERR_CERT_INVALID`); an intermediate or a root that is one is left out. A critical
  subjectAltName and ECDSA with SHA-512 are read.
- **The dates need a clock.** Where the wall clock cannot be read, a handshake that verifies fails with `TLS_ERR_CLOCK`
  (6.7.22). `tls_native_set_time_unchecked(ctx, 1)` accepts certificates with their dates unchecked.

### The system's roots (native)

They are read and parsed once for the whole process and shared by every connection. `tls_native_ca_skipped(handle)`
counts the certificates that could not be used. Where there are none, every verifying connect fails until the hook
installs some.

**Linux and macOS:** the first of `/etc/ssl/cert.pem`, `/etc/ssl/certs/ca-certificates.crt`,
`/etc/pki/tls/certs/ca-bundle.crt` and `/etc/ssl/ca-bundle.pem` that can be read.

**Windows:** never those paths, which any local user could create there, but the current user's `ROOT` store, as Windows
opens it with its `ProtectedRoots` policy applied.

- A root is taken when its purposes in the store include the one asked for: serverAuth for a client's ctx, clientAuth
  for a server's that verifies clients. A Linux or macOS bundle tells no purposes, so there both have the same roots.
- A root with a Disable date or with name constraints of the root program is not taken, nor one with a property that
  cannot be read. A root with a NotBefore date vouches only for a certificate issued before it (6.7.12).
- **What Windows distrusts is distrusted** (6.7.12), anywhere in a path: the certificates in the `Disallowed` store, by
  what their issuer signed, so that a second signature over the same certificate does not help (6.7.22), and those the
  disallowed list names by public key or by signature hash. The hash is compared for certificates signed with SHA-1,
  SHA-256, SHA-384, SHA-512, MD5 and MD2; one signed with RSASSA-PSS or Ed25519 is not judged by it. A list that is
  there and cannot be read makes the whole store unusable; one that is not there is empty.
- This distrust belongs to the system's roots: a ctx with a bundle of its own has none of it.
- ⚠ Windows fetches a root that it does not have yet when its own programs need it. Native does no such thing, so a
  server whose root is not in the store fails (`TLS_ERR_CERT_INVALID`).

### Key exchange (native)

ECDHE on **x25519, secp256r1 and secp384r1**, in both versions and both roles. `tls_native_get_group` tells the one
agreed on.

- **The groups of a ctx** are x25519, secp256r1, secp384r1, in this order of preference, or the 1 to 3 that
  `tls_native_set_groups(ctx, groups, n)` sets before the handshake (`TLS_ERR_INVALID_PARAM` for any other list).
- **A TLS 1.3 client** lists all of them and sends a key for the first. To a server that wants another it answers one
  HelloRetryRequest; a second one, or one that asks for what the client did not offer, ends the handshake.
- **A TLS 1.3 server** takes the first of its groups that the client sent a key for, else asks once, with a
  HelloRetryRequest, for the first that the client lists.
- **A TLS 1.2 client** takes the group the server names, if it is one of its own; an ECDSA certificate on a curve it
  does not list is refused (6.7.12). **A TLS 1.2 server** takes the first of its own that the client lists, or its first
  when the client sends no list, and refuses a client whose list has none of them. The client's list also bounds the
  curve of the server's own ECDSA certificate (RFC 8422 §5.1), not an Ed25519 one.
- Every point a peer sends is checked to be on the curve, and an x25519 result of zeros is refused.
- The private key and the shared secret of the exchange are wiped as soon as the next secret is made from them, and
  again when the handshake ends, however it ends.

### What native refuses in a handshake

A message that is not framed exactly as the RFCs say ends the handshake, and the peer is told with the alert in this
table.

| Alert | For |
|---|---|
| decode_error | A length that does not fit, bytes after the last field or the last extension, an odd list of suites, an empty list where one entry must stand, an ALPN list that does not add up, a certificate list that does not frame (6.8.1), a session id over 32 bytes, a cookie or an extended master secret of the wrong shape |
| illegal_parameter | An extension type named twice, a compression list without the null method (TLS 1.3: any other than it alone), a key for a group that was not listed or two for one, a point that is not on the curve, a parameter the other side did not offer, a ServerHello whose random says that the version was lowered (a TLS 1.2 client: on an announced second try only, 6.8.8) |
| unsupported_extension | An extension that nobody asked for, in a ServerHello, a HelloRetryRequest or a certificate entry (6.8.1) |
| missing_extension | A TLS 1.3 hello with groups and no keys, or keys and no groups; a ServerHello without a key |
| unexpected_message | A message out of order; a byte after a message behind which the keys change (6.8.3); data or a ChangeCipherSpec between the records of one hello (6.8.3) |
| handshake_failure | Nothing in common: no suite, no group |
| protocol_version | A TLS 1.2 hello, a client's or a server's, to a ctx set to TLS 1.3 alone; a client that cannot do TLS 1.2, to a server set to it (6.8.8) |
| inappropriate_fallback | A TLS 1.2 hello that lists TLS_FALLBACK_SCSV (RFC 7507), to a server that has TLS 1.3 too (6.8.8) |

- **Which version a client asks for** is what its supported_versions says: with 0x0304 in it TLS 1.3, without it, or
  without the extension, TLS 1.2. A TLS 1.2 handshake begins only with a client that has TLS 1.2: 0x0303 is in its
  supported_versions, or, without the extension, its hello's own version is not below it (6.8.8).
- **A server that has TLS 1.3 and answers with TLS 1.2** ends its random in the mark of RFC 8446 §4.1.3, `DOWNGRD` and a
  1, under its signature (6.8.8). One set to TLS 1.2, and `tls_native_accept_12`, do not.
- **A TLS 1.2 server's suites** are ECDHE_ECDSA with AES-256-GCM-SHA384 and with ChaCha20-Poly1305: its key is ECDSA or
  Ed25519. A client that offers neither is told handshake_failure.
- **A hello may come in any number of records** (6.8.3), and so may a TLS 1.3 client's last flight. A peer that stops in
  the middle is `TLS_ERR_IO`, or `TLS_ERR_TIMEOUT` with a deadline: set one. A hello that announces more than one can be
  long, 131,396 bytes for a ClientHello and 65,607 for a ServerHello or a HelloRetryRequest, is refused at once. The TLS
  1.2 client takes at most 65,536 bytes from its server's hello to its ServerHelloDone.
- **A TLS 1.3 server answers a client that sent a session id with one ChangeCipherSpec** after its first message, for
  middleboxes (RFC 8446 §D.4), and sends none otherwise.
- `tls_native_accept_12`, called by itself, refuses a hello that is too long without an alert.

## Accept

`creds` is a pointer to four words, `[cert, cert_len, key, key_len]`: one DER certificate and its private key. **Only that
certificate is sent, no intermediate**, so a client needs its issuer among its own roots. The key is DER; native also
takes PEM (PKCS#8 or SEC1) of Ed25519, P-256 and P-384. libssl takes DER of any kind OpenSSL knows. The buffers are read
until the handshake is over: keep them until `tls_accept_complete` has answered.

| Function | Answers | Contract |
|---|---|---|
| `tls_accept_alloc(sock, creds, hook_fp, hook_ctx)` | ctx / 0 | Build a server's side of a connection and load `creds`, then run the hook. 0 for a certificate or a key that is bad, or a key that is not the certificate's (6.8.1) |
| `tls_accept_alloc_in(a, sock, creds, hook_fp, hook_ctx)` | ctx / 0 | The same with its memory from the Allocator `a`, as `tls_connect_alloc_in` |
| `tls_accept_complete(ctx)` | 1 / 0 | The handshake. A 0 is final, and the ctx the caller's to close, as for `tls_connect_complete` |
| `tls_accept(sock, cert, cert_len, key, key_len)` | ctx / 0 | Both halves without a hook; on a failed handshake it closes the ctx itself |

**A server that wants to know before it listens** whether its key is right calls
`tls_native_server_load_creds(tls_native_new_server(cert, cert_len, key, key_len))` once: `TLS_ERR_KEY_MISMATCH` says it
is not (6.8.1). The call also does the work that the first accept would do for the key, so a server that forks for each
connection makes it before it forks. With `sigil_observability_enable()` on, a pair that does not match is one line in
the log.

### Client certificates

A server's hook asks for one with `tls_set_verify(handle, mode, 0)`, and installs the roots it must chain to
(`tls_ctx_load_verify_locations`, or `tls_ctx_set_verify_paths` for the system's). `mode` is a sum of OpenSSL's bits:

| `mode` | A client without a certificate | One with a certificate |
|---|---|---|
| 0 | is not asked | |
| `SSL_VERIFY_PEER` (1), with or without 4 and 8 | is accepted, without an identity | MUST verify |
| `SSL_VERIFY_PEER` + `SSL_VERIFY_FAIL_IF_NO_PEER_CERT` (3), with or without 4 and 8 | is refused | MUST verify |
| 2, 4 or 8 without 1 | libssl: is not asked. Native never does less than was asked: with 2 it is refused, with 4 or 8 accepted | MUST verify (native) |

- **What native verifies**: the client's certificate, with the intermediates it sends, must chain to one of the ctx's
  roots by the rules above, for clientAuth, and its CertificateVerify must be made with the certificate's key. A server
  without roots refuses every certificate. No host is checked. It is the same in TLS 1.3 and 1.2. It asks for ECDSA
  (P-256, P-384) and Ed25519 certificates: **an RSA one is not accepted natively**; libssl accepts it.
- **A refusal**: `tls_accept_complete` answers 0, and `tls_native_get_last_error(handle)` is `TLS_ERR_CERT_INVALID`, or
  `TLS_ERR_AUTHN` for a CertificateVerify that is wrong. The client is told: certificate_required (TLS 1.3) or
  handshake_failure (TLS 1.2) when it showed no certificate, bad_certificate for one that does not verify, decrypt_error
  for a wrong CertificateVerify.
- **Who it was**: after the handshake `tls_get_peer_spki_der(ctx, …)` is the client's verified key, 0 when it showed no
  certificate or the handshake failed.
- **A callback is not run on native.** One that would accept a peer the rules refuse has no effect: install that
  certificate, or its CA, as a root. One that would refuse more: check `tls_get_peer_spki_der` after the handshake.
- **A native client** shows the certificate and key that its hook installed when a server asks, by itself without its
  chain, and none when it has none that the server's request accepts.
- A client's certificate messages may be 10,751 bytes together in TLS 1.3 and 16 KiB in TLS 1.2; a Certificate of 8 KiB
  has room.

## Read, write, close

| Function | Answers | Contract |
|---|---|---|
| `tls_write(ctx, buf, len)` | `len` / 0 / `TLS_ERR_*` | Send `len` bytes |
| `tls_read(ctx, buf, maxlen)` | bytes / 0 / `TLS_ERR_*` | Receive at most `maxlen` (> 0) bytes. Native answers at most one record's at a time and keeps the rest of it for the next calls |
| `tls_close(ctx)` | 0 | End the connection: tell the peer, as far as that is possible, and wait for nothing. **It never closes the socket.** Nothing for ctx 0. libssl frees its `SSL` and `SSL_CTX`. Native wipes every secret of the ctx, whatever became of the connection (6.7.18), and frees nothing: see [Memory](#memory). A read or a write after it is `TLS_ERR_PROTOCOL` on native. ⛔ Never close a ctx twice: libssl frees it twice |

### What a read or a write answers

| Answer | `tls_read` | `tls_write` |
|---|---|---|
| `> 0` | bytes in `buf` | bytes written: all of `len`. On libssl without a deadline or idle timeout a `len` over 1 GiB may be fewer: go on from there (6.8.3) |
| `0` | the peer has closed the connection. Every later read is 0 too | only for `len` = 0 |
| `-1` | ctx is 0 | ctx is 0 |
| `< 0` | a code below | a code below |

| Code | Value | Meaning | Backend |
|---|---|---|---|
| `TLS_ERR_IO` | -12 | The socket failed, or it closed without the peer's close message, so data may be missing | both |
| `TLS_ERR_TIMEOUT` | -22 | A [deadline or an idle timeout](#deadline-and-idle-timeout) passed, or the socket's own timeout (`sock_set_recv_timeout` / `sock_set_send_timeout`) (6.7.21), in a handshake too | both |
| `TLS_ERR_ALERT` | -17 | The peer sent an alert: any but a warning-level close_notify or user_canceled, and in a TLS 1.2 handshake [one warning about the name](#why-it-failed) (6.8.9). A write that the socket refuses looks for one that had arrived before (6.7.22) — not over a transport of your own, on Windows after a reset, nor on an agnos kernel before 1.57.18 | both |
| `TLS_ERR_PROTOCOL` | -19 | The peer broke the protocol; or a call on a ctx that is not connected, is closed, or, for a write, has failed. On libssl any failure without a code of its own, a record that does not authenticate among them. On native also 32 records in one read, or 33 key updates (6.7.18), without data between | both |
| `TLS_ERR_INVALID_PARAM` | -10 | `maxlen <= 0`, or `len < 0`. The connection goes on (6.8.3) | both |
| `TLS_ERR_CERT_INVALID` | -6 | The peer's certificate does not chain to a trusted root, or is not in its dates. From the handshake only | both; libssl since 6.8.8, it was -19 |
| `TLS_ERR_CERT_HOSTNAME_MISMATCH` | -7 | The server's certificate is another host's. From the handshake only | both; libssl since 6.8.8, it was -19 |
| `TLS_ERR_VERSION` | -14 | No version of TLS in common, or a second try with TLS 1.2 at a server that has TLS 1.3 ([above](#a-server-with-tls-12-only)). From the handshake only | both; since 6.8.8 on libssl, and on native for a server set to TLS 1.3 alone and for a ServerHello before TLS 1.2: it was -19 |
| `TLS_ERR_WOULD_BLOCK` | -9 | A non-blocking socket has nothing ready, and there is no deadline or idle timeout: call again, a write with the same `buf` and `len`, of which part may be out | libssl |
| `TLS_ERR_WRONG_THREAD` | -23 | The call was not made on the main thread. Nothing was done: make it there | libssl |
| `TLS_ERR_HANDSHAKE_FAILED` | -2 | The handshake had failed and libssl gave no reason, one that would have blocked among them | libssl |
| `TLS_ERR_DECRYPT` | -15 | A record does not authenticate | native |
| `TLS_ERR_BAD_RECORD` | -3 | A record that is malformed: too long, too short to open, an alert that is not 2 bytes, a handshake record with nothing in it (6.8.3) | native |
| `TLS_ERR_BAD_HANDSHAKE` | -4 | A malformed KeyUpdate after the handshake (6.7.18) | native |
| `TLS_ERR_RECORD_OVERFLOW` | -20 | A record whose text is over 2^14 bytes | native |
| `TLS_ERR_OOM` | -11 | No memory: the first read or write of a ctx in an arena that is too small | native |
| `TLS_ERR_CLOCK` | -24 | The wall clock cannot be read, so no certificate's dates can be checked (6.7.22). From the handshake only | native |
| `TLS_ERR_KEY_MISMATCH` | -25 | The private key is not the certificate's (6.8.1). From `tls_native_server_load_creds`, `tls_native_set_client_cert` and `tls_native_set_client_key` only | native |

Every code has a value of its own, and native may pass on others from its record layer. **A libssl-only build defines**
only `TLS_ERR_NOT_IMPLEMENTED`, `_HANDSHAKE_FAILED`, `_CERT_INVALID`, `_CERT_HOSTNAME_MISMATCH` and `_VERSION` (these
three since 6.8.8), `_WOULD_BLOCK`, `_INVALID_PARAM`, `_IO`, `_ALERT`, `_PROTOCOL`, `_TIMEOUT`, `_WRONG_THREAD`, `_CLOCK`
and `_KEY_MISMATCH`: a program that names another does not compile there, nor one that names a `TLS_AD_*` or a
`TLS_VERSION_*`.

**After a code below 0 the connection is over**, but for `TLS_ERR_INVALID_PARAM`, `TLS_ERR_WOULD_BLOCK` and
`TLS_ERR_WRONG_THREAD`. Every later `tls_read` answers the same code, every later `tls_write` of 1 byte or more
`TLS_ERR_PROTOCOL`, and `tls_close` tells the peer nothing.

⚠ **Native needs a blocking socket.** On a non-blocking one with nothing ready it is `TLS_ERR_IO`, and the connection is
over. To bound a wait, set a deadline or an idle timeout. A socket from `sock_accept` is blocking, whatever its listener
was.

### Deadline and idle timeout

| Function | Answers | Contract |
|---|---|---|
| `tls_set_deadline(ctx, abs_ns)` | 0 / `TLS_ERR_*` | A point in time for the handshake and every later read and write, on the clock of `clock_now_ns()`: `clock_now_ns() + 5000000000` is five seconds from now. 0 takes it away; it may be changed at any time. Set it between the two halves of a connect or an accept, so that it bounds the handshake |
| `tls_set_idle_timeout(ctx, ms)` | 0 / `TLS_ERR_*` | A time in which something must move, beside the deadline or alone (6.7.22). It begins with each call and again whenever bytes move, so a slow transfer that goes on is not cut. 0 takes it away |
| `tls_pending(ctx)` | bytes / `TLS_ERR_*` | The bytes the next `tls_read` answers without asking the socket (6.7.22). 0 when there are none, and on a connection that has failed or is closed. What waits in the socket is not counted |

When either passes, a read or a write is `TLS_ERR_TIMEOUT`, a `*_complete` 0, and the connection is over. While one is
set, the socket's own timeouts do not count. A bad argument is `TLS_ERR_INVALID_PARAM`; a libssl that cannot do it
answers `TLS_ERR_NOT_IMPLEMENTED`, and never ignores it.

**What moves** (6.8.1). For a read, the bytes that arrive. For a write, the bytes that leave: the system takes some, or
the peer takes some of what is queued.

- What an earlier write left in the queue does not count for a read: an answer that comes only once the peer has read a
  long upload needs an idle timeout longer than that takes.
- A peer that is silent ends a write one to two timeouts after the last byte moved.
- TCP tells a sender of the peer's reading in steps, which may be 256 KiB apart. A peer so slow that one step takes
  longer than the timeout counts as silent. Fewer than 64 bytes count as none.
- Where the system does not tell what is queued (Windows before 10 1703, wine, a filter that refuses `ioctl`), a write
  ends when the socket has taken nothing for the timeout.

**How exactly a wait is bounded:** on a socket each wait is given the time that is left. With a transport of your own
(`tls_native_set_transport`), and on a file or a pipe on Windows and agnos, the time is looked at between the calls
only. A write on an agnos kernel before 1.57.13 may take about 8 s longer. The socket is as blocking after a call as it
was before; on Windows it is left blocking.

On a bare native ctx the functions are `tls_native_set_deadline`, `tls_native_set_idle_timeout` and
`tls_native_pending`.

### ChangeCipherSpec (native)

A ChangeCipherSpec is not encrypted and proves nothing, so anyone on the way could send it. Native takes one, with the
single byte 1, where the RFCs allow it: in TLS 1.3 at most one, after the first ClientHello and before the peer's
Finished; in TLS 1.2 exactly one, directly before the peer's Finished. Any other ends the connection with
`TLS_ERR_PROTOCOL`. A native client sends none in TLS 1.3.

### SIGPIPE

A write to a peer that has gone never raises SIGPIPE, on either backend: it is `TLS_ERR_IO`, or `TLS_ERR_ALERT`. The
process's own handling of the signal is not touched, nor is another thread's.

- **Native** writes a socket with `sendto(2)` on Linux, and on macOS makes one `setsockopt(2)` for each connection. A
  pipe, a file and a transport of your own are written as they are, and may raise the signal.
- **libssl** has the signal blocked in the calling thread while a call runs.
- ⚠ **A seccomp filter** around a program with native TLS must allow `sendto`; with a deadline or an idle timeout also
  `fcntl` and `poll` (`ppoll` on aarch64 and riscv64), and with an idle timeout `ioctl` (6.8.1).

## Configuration in a hook

They are called from the hook, on its `handle`.

| Function | Answers | Contract |
|---|---|---|
| `tls_set_alpn(handle, protos, protos_len)` | **0 = success** / other | The ALPN names to offer or accept, each with its length in front: `\x02h2\x08http/1.1`. Native takes 1 to 255 bytes |
| `tls_set_verify(handle, mode, callback)` | 0 / other | Another verification than `SSL_VERIFY_PEER`: 0 none, else [the bits above](#client-certificates). On a client every `mode` but 0 is the same. `callback` 0: none; native never runs one |
| `tls_set_fallback(handle)` | **0 = success** / other | This connection is a second try with TLS 1.2 (6.8.8): it offers TLS 1.2 alone and says so. A client's hook only, which MUST end the connect on any other answer. See [above](#a-server-with-tls-12-only) |
| `tls_ctx_load_verify_locations(handle, cafile, capath)` | **1 = success** / 0 / -1 | Trust the PEM bundle `cafile`. libssl ADDS it to the roots and reads `capath`; native REPLACES the ctx's roots with it and ignores `capath`. Native takes at most 16 MiB, skips a certificate it cannot use, and answers 0 when none is left; on the global heap about twice the file's size stays for each call |
| `tls_ctx_set_verify_paths(handle)` | **1 = success** / 0 / -1 | Trust the system's roots |
| `tls_ctx_use_certificate_file(handle, path, type)` | **1 = success** / 0 / -1 | The certificate a client shows when a server asks. `type` 1: PEM, 2: DER. Native: clients only, at most 1 MiB |
| `tls_ctx_use_private_key_file(handle, path, type)` | **1 = success** / 0 / -1 | Its private key. Native looks for itself whether it is PEM or DER |

-1 is a handle of 0, or a libssl without the function.

**A client's pair** (6.8.1). The certificate and the key may come in either order, and the second answers 0 when they do
not belong together. A hook that ignores this 0 connects without a certificate. To replace a pair, load the new
certificate first and then its key: that order works on both backends. A file that native refuses for itself changes
nothing.

## After the handshake

| Function | Answers | Contract |
|---|---|---|
| `tls_get_alpn_selected(ctx, buf, bufmax)` | length / 0 | The ALPN name agreed on; 0 when there is none, or `bufmax` is too small |
| `tls_get_peer_spki_der(ctx, buf, bufmax)` | length / 0 / `TLS_ERR_BUFFER_FULL` | The public key of the peer's certificate (SubjectPublicKeyInfo, DER), which is what a pin hashes: the server's on a client, the client's on a server. 0 when there is none. `bufmax` too small: 0 on libssl, `TLS_ERR_BUFFER_FULL` (-18) on native |

## Sessions and early data (libssl only)

The native backend has neither. Every function here answers a native ctx, a native handle, or 0 with the "unsupported"
value of its row, and never touches libssl for it.

| Function | Answers | Contract |
|---|---|---|
| `tls_get_session(ctx)` | session / 0 | The session of a connected ctx, before `tls_close`. It is the caller's: release it with `tls_session_free` |
| `tls_set_session(ctx, session)` | 1 / 0 | Resume a session. **Between the two halves of a connect only**: later it does nothing. The session stays the caller's |
| `tls_session_free(session)` | 0 | Release a session; nothing for 0 |
| `tls_ctx_set_session_new_cb(handle, cb_fp)` | 0 | `int cb(SSL*, SSL_SESSION*)`, called for a session worth keeping. Answer 1 to keep it, 0 to leave it to libssl |
| `tls_ctx_set_session_remove_cb(handle, cb_fp)` | 0 | `void cb(SSL_CTX*, SSL_SESSION*)`, called when a session is no longer good |
| `tls_ctx_set_session_get_cb(handle, cb_fp)` | 0 | `SSL_SESSION* cb(SSL*, unsigned char *id, int len, int *copy)`, called to find a session. Set `*copy` to 1 to keep yours, to 0 to give it to libssl |
| `tls_ctx_set_session_cache_mode(handle, mode)` | the mode before / 0 | `SSL_SESS_CACHE_OFF`, `_CLIENT`, `_SERVER` (where a ctx starts) or `_BOTH` |
| `tls_ctx_set_max_early_data(handle, max)` | 1 / 0 | A server: how many bytes of early data it takes for a session; 0 none. ⚠ Early data can be sent again by an attacker: the program guards against it |
| `tls_write_early_data(ctx, buf, len)` | bytes / -1 | A client: send before the handshake is over, on a ctx whose session allows it |
| `tls_read_early_data(ctx, buf, maxlen)` | bytes / -2 / -1 | A server: read it. -2: there is no more, go on with `tls_read` |
| `tls_get_early_data_status(ctx)` | 0 / 1 / 2 | A client, after `tls_connect_complete`: `TLS_EARLY_DATA_NOT_SENT`, `_REJECTED` (send it again with `tls_write`) or `_ACCEPTED` |
| `tls_session_get_max_early_data(session)` | bytes / 0 | How much early data the session's server takes. 0: do not try |

The types of the callbacks are OpenSSL's own, so a program that writes one depends on them.

## Memory

- **Without an Allocator** a native connection lives on the global heap, which frees nothing: up to 175 KB stay for each
  connect. After the first read and the first write of a ctx, reads, writes and `tls_close` allocate nothing. A program
  that connects again and again uses the `_in` forms.
- **With an Allocator `a`** all of it comes from `a`, a hook's roots and ALPN list among it. The rules:
  - `a` MUST be an `arena_allocator`;
  - make it once, not for each connection;
  - `tls_close` first, then `reset_via(a)`, never `alloc_reset`;
  - it must hold one whole connection. Measured at 6.8.7 with P-256 certificates and no intermediates: a client takes up
    to 175,400 bytes in TLS 1.3 and 154,000 in TLS 1.2; a server that asks for a client certificate 88,700 and 108,700.
    A longer chain, or a hello in several records (up to four times what the peer sent), takes more. An arena that is
    too small is `TLS_ERR_OOM`.
- **What native keeps for the life of the process** is out of the reach of `alloc_reset`, of an `alloc_push` scope and
  of `reset_via` (6.8.1): the system's roots, and each private key it has decoded, a server's or a client's, with its
  public key, at most 32 of them. So a key that was loaded is in the process's memory until it exits. A further key is
  decoded again at each load. A first load that found no memory is tried again by the next.
- **A ctx's own copy of the private key** is wiped by `tls_close`, and when the ctx does not come to be (6.8.1).
- **libssl** uses OpenSSL's heap, and `tls_close` frees it; 56 bytes a connection stay on the global heap.

```
var a = arena_allocator(262144);              # once
while (serving) {
    var c = tls_connect_alloc_in(a, sock, host, hook, 0);
    if (c != 0) {
        tls_set_deadline(c, clock_now_ns() + 10000000000);   # optional: 10 s for the exchange
        if (tls_connect_complete(c) == 1) { ...tls_write / tls_read...; }
        tls_close(c);
    }
    # close `sock` (the caller's socket)
    reset_via(a);                             # the whole connection, back
}
```

## The life of a connection

```
   tls_init_main()   (optional; once, main thread)        tls_available()
                               |
   tls_connect_alloc(_in)(sock, host, hook, hctx)     tls_accept_alloc(_in)(sock, creds, hook, hctx)
        the hook runs here: tls_set_* / tls_ctx_* functions
                               |
                  0 --> nothing to close (see "Failure")
                               |
                      [ctx before the handshake]
                      tls_set_deadline?      (bounds the handshake and all that follows)
                      tls_set_idle_timeout?  (ends a wait in which no byte moves)
                      tls_set_session?       (libssl only)
                               |
          tls_connect_complete / tls_accept_complete --> 0 --+
                               | 1                          | tls_get_last_error?
                        [connected ctx]                     | tls_get_peer_alert?
                      tls_get_version?                      |
                      tls_write / tls_read (repeated)       |
                      tls_get_session? (libssl)             |
                               |                            |
                        tls_close(ctx) <--------------------+
                               |
                 the caller closes the socket;
                 an `_in` connection: reset_via(a)
```

## Failure

- **`tls_connect_alloc(_in)` or `tls_accept_alloc(_in)` answers 0**: there is nothing to close. What native had made is
  in its allocator.
- **`tls_connect_complete` or `tls_accept_complete` answers 0**: the ctx is still the caller's, who MUST call
  `tls_close`. Nothing resumes the handshake. Why it failed is asked before that ([below](#why-it-failed)). A libssl
  handshake on a non-blocking socket without a deadline fails so: set
  one.
- **A read or a write answers a code below 0**: the connection is over, but for the three codes named above. `tls_close`
  it.
- **A session or early-data function that is not supported** answers the value of its row.

### Which version it is

`tls_get_version(ctx)` is 0x0304 for TLS 1.3 and 0x0303 for TLS 1.2, `TLS_VERSION_1_3` and `TLS_VERSION_1_2` where the native
stack is built in (6.8.9). It is 0 until `tls_connect_complete` or `tls_accept_complete` has answered 1, and so for a handshake
that failed: what the ServerHello named is no agreement, for nobody has signed it yet. It stays when the connection ends. It
touches neither the socket nor libssl, and works on every thread; ctx 0 is `TLS_ERR_INVALID_PARAM`. A program that made a second
try asks the ctx that connected.

### Why it failed

| Function | Answers | Contract |
|---|---|---|
| `tls_get_last_error(ctx)` | `TLS_ERR_*` / 0 | What ended the handshake, or a read or a write after it; 0 for a connection that has not failed. A failed one always has a reason (6.8.8) |
| `tls_get_peer_alert(ctx)` | number / 0 | For `TLS_ERR_ALERT`, which alert the peer sent (RFC 8446 §6). 0: none, or a close_notify in the middle of a handshake, whose number is 0 (6.8.8) |

Ask between the failure and `tls_close`. They read what was recorded, touch neither the socket nor libssl, and work on
every thread; ctx 0 is `TLS_ERR_INVALID_PARAM`. `tls_connect` and `tls_connect_with_ctx_hook` close a ctx that failed
themselves, so a program that asks uses the two halves. On a bare native ctx they are `tls_native_get_last_error` and
`tls_native_get_peer_alert`.

| Why a client's handshake failed | native | libssl |
|---|---|---|
| The certificate is from nobody it trusts, or out of its dates | `TLS_ERR_CERT_INVALID` | the same |
| It is another host's | `TLS_ERR_CERT_HOSTNAME_MISMATCH` | the same |
| `host` names nobody | the same | `tls_connect_alloc` answers 0: there is no ctx to ask |
| The server refuses the version | `TLS_ERR_ALERT`, the alert 70 or 40, or `TLS_ERR_VERSION` when it answers a TLS 1.2 hello with an older one | the same; not for a server with TLS 1.2, which it connects to |
| A second try, and the server has TLS 1.3 | `TLS_ERR_ALERT` with 86, or `TLS_ERR_VERSION` | the same |
| The clock cannot be read | `TLS_ERR_CLOCK` | not told: OpenSSL reads the clock itself, and to a wrong one a certificate is out of its dates |
| The socket, or the time | `TLS_ERR_IO`, `TLS_ERR_TIMEOUT` | the same |

**A server that does not know the name.** It may send the alert unrecognized_name (112) at the warning level and go on (RFC
6066 §3), as older servers do. A TLS 1.2 client passes over one such alert in front of the ServerHello (6.8.9; libssl
always did), and the certificate must be the host's as ever. A second one, one at the fatal level, one that comes later and
one that answers a TLS 1.3 hello end the handshake with `TLS_ERR_ALERT`, and `tls_get_peer_alert` is 112.

⚠ An alert is the peer's word only once the handshake is over. Until then the reads take one in the clear too, behind
the ServerHello as well, because a peer that fails there may have no keys yet: anyone on the way can have written it, and
a refusal of the version always comes before.

## Thread safety

**Native**

- Any number of threads may connect, accept, read and write at the same time, each on its **own** ctx. One ctx is one
  thread's at a time.
- The first use may be on any thread, or on several at once. `tls_init_main()` on the main thread before that is worth
  its call: it takes the work of the first use off the first handshake.
- `tls_set_backend`, `tls_native_set_transport` and `tls_native_set_entropy` are settings of the whole process: make
  them before any thread connects.
- **No lane bound** (6.7.19): there is no limit to the threads that verify, sign and shake hands at once.
  `tests/tcyr/crossos/tls_crypto_retired_workers.tcyr` holds it.

**libssl: the main thread only.** glibc, which libssl needs, does not know a thread that cyrius started.

- Off the main thread every function refuses, without touching libssl, and the same call works on the main thread
  afterwards. `tls_read`, `tls_write`, `tls_set_deadline`, `tls_set_idle_timeout` and `tls_pending` answer
  `TLS_ERR_WRONG_THREAD`; `tls_set_alpn`, `tls_set_verify`, `tls_set_fallback`, the `tls_ctx_*` functions for roots and
  certificates, `tls_write_early_data` and `tls_read_early_data` answer -1; `tls_get_last_error`, `tls_get_peer_alert` and
  `tls_get_version` answer as they do on the main thread; every other answers 0. A `tls_close` there frees nothing.
- The main thread is the one whose id is the process's; in a forked child, the thread that lives on.
- To tell, and to hold SIGPIPE, takes a few system calls for each call into libssl; native makes none of them.

## The escape hatch

`tls_dlsym(name)` answers the address of any libssl or libcrypto function, or 0, whatever backend is active; call it
through `fncall*`, on the main thread. What it gives works on libssl's handles only, and binds a program to libssl's
names and types. A program that needs one of its functions asks for a `tls_*` function instead.

## Stability

The names, the parameters and the answers above are stable. What is not, and may change in any release: what a ctx or a
handle points to and its size, the names that start with `_`, how libssl is loaded, and the numbers under
[Memory](#memory).

## See also

- The code: `lib/tls.cyr`, `lib/tls_native.cyr` with its six `tls_native_*` parts, `lib/tls_hostid.cyr`.
- The [reference](../stdlib-reference.md#tls_nativecyr) of the `tls_native_*` functions.
- The tests: `tests/tcyr/crypto/tls*.tcyr` and `tests/tcyr/crossos/tls*.tcyr`, which every release runs on five
  machines, and the gates `tests/gates/platform/tls_*.sh`, `tests/gates/platform/agnos_tls_deadline.sh` and
  `tests/gates/concurrency/tls_first_use_thread_race.sh`.
