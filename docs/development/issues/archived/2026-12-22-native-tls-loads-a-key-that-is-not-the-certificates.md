# The native TLS backend loads a private key that is not the certificate's: handshakes fail, and only the peer says why — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commits `3320abac8` and `7db3c6816`. The pair is checked inside the load, by a server and by a client (agent default a4): native answers `TLS_ERR_KEY_MISMATCH` (-25) and logs one event, libssl is asked with `SSL_CTX_check_private_key`. Rows: tests/tcyr/crossos/tls_native_key_pair.tcyr (71) and tests/tcyr/crypto/tls_libssl_key_pair.tcyr (32)). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — run 2026-12-22 on 6.8.0 (0a08e05ed), x86_64 Linux: `tls_native_server_load_creds` and
`tls_accept_alloc` succeed for a P-256 certificate with another P-256 key, a P-384 key or an Ed25519 key. Found by reading;
no consumer has reported it.
**Placement:** 6.8.1 — tls lane, wave 1, unit T3 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22 during sigil's 3.16.0 release check
**Severity:** Low — a misconfiguration that is hard to diagnose. It is not a security defect: in every run the peer refused
the pair.
**Affects:** `lib/tls_native_hs13.cyr`, `lib/tls_native_hs12.cyr`, and `lib/tls.cyr` (libssl) for the two cases named below;
run on 6.8.0 only, with the same result with its own sigil 3.14.10, with 3.15.3 and with the unreleased 3.16.0 in `lib/`.

## Summary

Nothing compares the private key a program installs with the public key in its certificate. A server started with the
wrong key file loads it, listens, and fails every handshake, in TLS 1.3 and 1.2.

- **The server** learns nothing it can act on. The load answers 0, `tls_accept_alloc` returns a ctx, and
  `tls_accept_complete` answers 0 with `TLS_ERR_IO` (-12) or `TLS_ERR_ALERT` (-17), the codes of a client that hung up
  or refused for reasons of its own. With sigil's log on, the server logs no event.
- **The client** gets the reason: `TLS_ERR_AUTHN` (-16) from the native client, "bad signature" from OpenSSL 4.1.1's
  `s_client` (which sends an alert, so the server then reads -17; the native client sends one only in the P-384 case below).
- **A client certificate** has the same gap: `tls_ctx_use_certificate_file` and `tls_ctx_use_private_key_file` both answer 1
  in either order. Over TLS 1.3 `tls_connect_complete` then answers 1 too, and the first `tls_read` answers -17.

`docs/development/lib-tls-contract.md:317` says of `tls_accept_alloc` that "a bad certificate or key fails here, not in the
handshake". The libssl backend keeps that for a key of the certificate's kind, because `SSL_CTX_use_PrivateKey` compares
the two: another P-256 key, or a P-384 one, gives 0 from `tls_accept_alloc` ("key values mismatch"). It does not for an
Ed25519 key with a P-256 certificate, nor when a client installs the key before the certificate. In those cases
`SSL_CTX_check_private_key` answers 0, but `lib/tls.cyr` never calls it.

## Reproduction

From a cyrius checkout, with `openssl` for the certificates; it writes only to a temporary directory. The client runs in a
child process with sigil's log off, the server in the parent with it on.

```sh
T=$(mktemp -d); mkdir "$T/build"; cp -r lib "$T/"; cp build/cycc "$T/build/"
cat > "$T/pair.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/string.cyr"
include "lib/chrono.cyr"
include "lib/io.cyr"
include "lib/tls.cyr"
var g_ver = 0;                        # 0 = the default range, else the client's only version
var g_ckey = 0;                       # the client's key file (its certificate is b.crt), or 0
var g_cv = 0; var g_kv = 0;           # what the two client-credential verbs answered
fn say(s, n): i64 { print(s, strlen(s)); print_num(n); return 0; }
fn cli_hook(h, x): i64 {
    tls_ctx_load_verify_locations(x, "a.crt", 0);
    if (g_ver != 0) { tls_native_set_version_range(x, g_ver, g_ver); }
    if (g_ckey != 0) {
        g_cv = tls_ctx_use_certificate_file(x, "b.crt", 1);
        g_kv = tls_ctx_use_private_key_file(x, g_ckey, 1);
    }
    return 0;
}
fn srv_hook(h, x): i64 {
    if (g_ckey != 0) { tls_set_verify(x, 3, 0); tls_ctx_load_verify_locations(x, "b.crt", 0); }
    return 0;
}
fn creds(c, key): i64 {               # the server's certificate is always a.crt
    var n = 0;
    store64(c, file_read_whole("a.der", &n)); store64(c + 8, n);
    store64(c + 16, file_read_whole(key, &n)); store64(c + 24, n);
    return 0;
}
fn row(name, key, ver, ckey): i64 {
    println(name);
    g_ver = ver; g_ckey = ckey;
    var c: i64[4]; creds(&c, key);
    var fds[8]; sys_socketpair(1, 1, 0, &fds);
    var p = load64(&fds); var s = p & 0xFFFFFFFF; var k = (p >> 32) & 0xFFFFFFFF;
    var pid = sys_fork();
    if (pid == 0) {                   # the client, sigil's log off
        sigil_observability_disable(); sys_close(s);
        var x = tls_connect_alloc(k, "localhost", &cli_hook, 0);
        var ok = tls_connect_complete(x);
        var e = tls_native_get_last_error(load64(x));
        var b[8]; var r = 0;
        if (ok == 1) { r = tls_read(x, &b, 8); }
        if (ckey != 0) { say("   client: certificate_file=", g_cv); say(" private_key_file=", g_kv); println(""); }
        say("   client: connect_complete=", ok); say(" last_error=", e); say(" first read=", r); println("");
        sys_exit(0);
    }
    sigil_observability_enable();     # the server, sigil's log on
    sys_close(k);
    var l = tls_native_server_load_creds(tls_native_new_server(c[0], c[1], c[2], c[3]));
    var y = tls_accept_alloc(s, &c, &srv_hook, 0);
    var done = tls_accept_complete(y);
    if (done == 1) { tls_write(y, "pong", 4); }
    sys_close(s);
    var st = 0; sys_waitpid(pid, &st, 0);
    say("   server: load_creds=", l); say(" accept_alloc=", y != 0); say(" accept_complete=", done);
    say(" last_error=", tls_native_get_last_error(load64(y))); println("");
    return 0;
}
fn ossl(key): i64 {                   # the same pairs on the libssl backend
    var c: i64[4]; creds(&c, key);
    print(key, strlen(key)); say(": accept_alloc=", tls_accept_alloc(0, &c, 0, 0) != 0); println("");
    return 0;
}
alloc_init();
var v = 0;
loop {
    if (v == 0) { println("== TLS 1.3"); } else { println("== TLS 1.2"); }
    row("a.crt with its own key", "a.key", v, 0);
    row("a.crt with another P-256 key", "b.key", v, 0);
    row("a.crt with a P-384 key", "c.key", v, 0);
    row("a.crt with an Ed25519 key", "e.key", v, 0);
    row("a client with b.crt and another P-256 key", "a.key", v, "a.pem");
    if (v != 0) { break; }
    v = TLS_VERSION_1_2;
}
println("== libssl backend");
tls_set_backend(TLS_BACKEND_LIBSSL);
if (tls_available() == 1) { ossl("a.key"); ossl("b.key"); ossl("c.key"); ossl("e.key"); }
else { println("not available here"); }
sys_exit(0);
EOF
( cd "$T"
  for k in "a ec -pkeyopt ec_paramgen_curve:P-256" "b ec -pkeyopt ec_paramgen_curve:P-256" \
           "c ec -pkeyopt ec_paramgen_curve:P-384" "e ed25519"; do
    set -- $k; n=$1; shift
    openssl req -x509 -nodes -newkey "$@" -keyout $n.pem -out $n.crt -subj /CN=localhost \
      -addext subjectAltName=DNS:localhost 2>/dev/null
    openssl pkcs8 -topk8 -nocrypt -in $n.pem -outform DER -out $n.key
  done
  openssl x509 -in a.crt -outform DER -out a.der
  ./build/cycc < pair.cyr > pair && chmod +x pair && CYRIUS_TEST_ENV=1 ./pair )
rm -rf "$T"
```

Got, for TLS 1.3 (the compiler's note about unreachable functions left out). For TLS 1.2 there are three differences: the
P-384 row's server reads -12, and in the last row `connect_complete` is 0 with `last_error` -17 and nothing is read.

```
== TLS 1.3
a.crt with its own key
   client: connect_complete=1 last_error=0 first read=4
   server: load_creds=0 accept_alloc=1 accept_complete=1 last_error=0
a.crt with another P-256 key
   client: connect_complete=0 last_error=-16 first read=0
   server: load_creds=0 accept_alloc=1 accept_complete=0 last_error=-12
a.crt with a P-384 key
   client: connect_complete=0 last_error=-16 first read=0
   server: load_creds=0 accept_alloc=1 accept_complete=0 last_error=-17
a.crt with an Ed25519 key
   client: connect_complete=0 last_error=-16 first read=0
   server: load_creds=0 accept_alloc=1 accept_complete=0 last_error=-12
a client with b.crt and another P-256 key
[...] [WARN] tls_native client handshake: the signature does not verify under the certificate's key
   client: certificate_file=1 private_key_file=1
   client: connect_complete=1 last_error=0 first read=-17
   server: load_creds=0 accept_alloc=1 accept_complete=0 last_error=-16
== libssl backend
a.key: accept_alloc=1
b.key: accept_alloc=0
c.key: accept_alloc=0
e.key: accept_alloc=1
```

Expected: `load_creds` negative and `accept_alloc` 0 in the three rows with a foreign key, and 0 from the second of the two
client verbs in the fifth. On the libssl backend, 0 for `e.key` as well.

## Root cause

- Server: `tls_native_server_load_creds` (`lib/tls_native_hs13.cyr:1622`) calls `_tn_load_privkey` (:1551), then
  `_tn_load_cert`, and sets CREDS_LOADED. Neither looks at the other's result, not even at the kind of key: a P-256 key
  loads with an RSA certificate too (run: 0).
- Client: `tls_native_set_client_cert` and `tls_native_set_client_key` (`lib/tls_native_hs12.cyr:3037`, :3077) set
  CREDS_LOADED as soon as the other half is there.
- libssl: `tls_accept_alloc` (`lib/tls.cyr:1443`) stops at `SSL_CTX_use_PrivateKey`.

## Proposed fix

**1. The kind of key, always.** Compare KEY_ALGO with `x509_cert_curve(leaf)`. It costs next to nothing and catches a key of
another curve or algorithm, and an RSA certificate. ⚠ Through a mapping, never number against number: sigil counts the two
differently (`lib/sigil.cyr:22840` and `:25959`; P-256 is `X509_CURVE_P256` = 1 and `SIG_PRIVKEY_ECDSA_P256` = 2). `==` on the
two integers would refuse every right pair, and pass an Ed25519 key (1) with a P-256 certificate (1).

**2. The key itself, once per pair.** Public functions in `lib/sigil.cyr`, documented as constant-time in the key, do it
today: `ecdh_p256_shared(d, G, 65, x)` and `ecdh_p384_shared(d, G, 97, x)`, with G the curve's base point as 0x04 || X || Y,
give the X coordinate of d·G, to compare with the first 32 or 48 bytes of `x509_cert_pubkey(leaf)`; `ed25519_keypair` gives
the whole Ed25519 key. All three told the right key from another one when run. (X alone also fits the key n − d, which
nobody installs by mistake.) sigil has an undecided item for its 3.16.1, public functions that derive the public key from a
P-256 or P-384 scalar. They would be tidier here, but this does not depend on them.

It is too dear for every accept. Medians of 200 calls, the lowest and highest of eight runs (four with sigil 3.14.10, four
with the unreleased 3.16.0); the machine was shared, and other runs under more load read about 4 ms and 12 ms:

| | derive and compare | for scale |
|---|---|---|
| P-256 | 1.2–1.9 ms | one P-256 signature 1.3–2.1 ms |
| P-384 | 3.7–5.8 ms | |
| Ed25519 | 0.16–0.25 ms | loading any of the three pairs today, at most 0.007 ms |

A prototype that checked on every accept raised the server's CPU time per TLS 1.3 handshake, on the same shared machine,
from 3.6–6.9 to 5.7–10.8 ms (P-256) and from 5.7–15 to 12–28 ms (P-384): medians of 40 handshakes, over several runs.

**The choice:** (a) check inside the load and remember, per process, that this key and this certificate belong together; or
(b) leave the load with step 1 only and add a verb, the counterpart of `SSL_CTX_check_private_key`, that a server calls once
at start. (a) needs no change in consumers. Its record must hold both the key and the certificate, where the PEM cache
(`_tn_pk_find`) is keyed on the key's text alone, and must not sit in `alloc()` memory behind a global, as that cache does,
or `alloc_reset()` takes it away ([filed](2026-12-22-native-tls-pem-key-cache-does-not-survive-alloc-reset.md)).

**With either:**
- A `TLS_ERR_*` code of its own, and one log event in the process that holds the wrong key.
- A client verb that refuses must also take the pair out of the ctx. In the prototype `tls_native_set_client_key` answered
  negative, and a hook that ignored that still sent the pair over TLS 1.3, where `tls_native_client_finish` looks only at
  CERT_CHAIN (`lib/tls_native_hs13.cyr:1053`).
- libssl: call `SSL_CTX_check_private_key` after `SSL_CTX_use_PrivateKey` in `tls_accept_alloc`, and for a client pair once
  both halves are in.
- Three tests load mismatched pairs on purpose and need matching ones, or a way round the check. With the prototype,
  `crossos/tls_native_client_auth` fails 3 assertions, `crossos/tls_native_pem_key_once` 10 and
  `crypto/tls_native_scaffold` 16; the other 62 of `tests/tcyr/*/tls*` pass, and all 65 do on the unchanged tree.
  The gates in `tests/gates` were not run.

A server that treats a failed load like a failed handshake still says nothing. By reading, the folded sandhi is one:
`sandhi_server_run_tls` loads the pair only inside an accept, and `_sandhi_server_tls_handshake_ci`
(`lib/sandhi.cyr:26213`) returns 0 for both. It would have to load the pair once before it listens. sandhi's client
gains without a change: its hook already fails the connect when one of the two verbs does not answer 1 (:4107, :4110).

## Consumer-side workaround

Compare the two before a deployment; the outputs must be equal:

```sh
openssl x509 -in cert.pem -noout -pubkey
openssl pkey -in key.pem -pubout
```

A program can make the comparison of step 2 itself at start, with the same public functions.
