# A TLS server parses a DER private key on every accept, a PEM key once — under a microsecond today — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commit `a8458e1a1`. A DER key joins the decode-once cache, with the parser that took it recorded, so an accept parses no key. Rows: tests/tcyr/crossos/tls_native_pem_key_once.tcyr). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-22 on 6.8.0: the parse is 0.2–0.6 µs of a 1.4–5.7 ms accept, so there is
nothing to repair today. It is on file for the condition below.
**Placement:** 6.8.1 — tls lane, wave 1, unit T3 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22 during sigil's 3.16.0 release check
**Severity:** Low
**Affects:** `lib/tls_native_hs13.cyr`, measured on 6.8.0 (0a08e05ed) with its own sigil 3.14.10; the same with sigil
3.15.3 and the unreleased 3.16.0 in `lib/`. PEM keys have been cached since 6.6.16, DER keys never.

## Summary

`_tls_native_accept_alloc_in` loads the server's credentials on every accept. Since 6.6.16 a PEM key is decoded once per
process and answered from a cache (`archived/2026-10-04-sandhi-tls-server-pem-key-decoded-per-accept.md`); a DER key goes
through sigil's parsers each time. That costs 0.12–0.54 µs more than the cache, under 0.02 % of the accept, and leaves
nothing more behind than a PEM key does: 0 B of global heap, and 48 bytes from the connection's allocator that `tls_close`
zeroises. (With either form, an accept refused after the key was loaded, by a bad certificate or by the hook, answers 0
and leaves that copy of the key unwiped.)

It would matter if a load did elliptic-curve work. sigil has an open question for its 3.16.1: should its key parsers
refuse a key whose embedded public key is not the private key's? That needs one base-point multiplication per parse.
Here that operation takes 1.23 ms on P-256 (`ecdh_p256_keygen`) and 3.73 ms on P-384 (`ecdh_p384_keygen`). With one such
call put into a scratch copy of the parser as a cost model, an accept took (best of 6 runs; PKCS#8 keys):

| key | PEM (cached) | DER |
|---|---|---|
| P-256 | 2.2 ms | 3.3 ms |
| P-384 | 4.8 ms | 9.3 ms |

A check in `lib/tls` of the key against the certificate has the same cost if it derives the public key, for a PEM key too
unless its answer is cached.

## Reproduction

From a cyrius checkout; it writes only to a temporary directory. The probe borrows the keys and the in-memory TLS 1.3
handshake of the 6.6.16 test, and prints the fastest of 200 runs.

```sh
T=$(mktemp -d); mkdir "$T/build"; cp -r lib "$T/"; cp build/cycc "$T/build/"
sed '/^fn _pk_all()/,$d' tests/tcyr/crossos/tls_native_pem_key_once.tcyr > "$T/derkey.cyr"
cat >> "$T/derkey.cyr" <<'EOF'
fn best(cert, cn, key, kn, whole): i64 {      # ns: one key load, or one whole server accept
    var min = 0;
    var b = 0;
    while (b < 200) {
        reset_via(_pk_arena);
        var c = tls_native_new_server_in(_pk_arena, cert, cn, key, kn);
        var n = 2000;
        if (whole == 1) { n = 1; }
        var t = clock_now_ns();
        var i = 0;
        while (i < n) {
            if (whole == 1) { _pk_server_run(cert, cn, key, kn); }
            else { _tn_load_privkey(c); }
            i = i + 1;
        }
        t = (clock_now_ns() - t) / n;
        if (b == 0) { min = t; }
        if (t < min) { min = t; }
        b = b + 1;
    }
    return min;
}
fn form(name, cert, cn, key, kn): i64 {
    _pk_row(0, cert, cn, key, kn);             # settle the replayed TLS 1.3 handshake
    if (_pk_obs[2] != TLS_OK) { println("handshake failed"); return 1; }
    print(name, strlen(name)); print_num(best(cert, cn, key, kn, 0));
    print(" ns a load, ", 12); print_num(best(cert, cn, key, kn, 1) / 1000);
    print(" us an accept, ", 15); print_num(_pk_growth(cert, cn, key, kn));
    println(" B of global heap over 40 accepts");
    return 0;
}
alloc_init();
_pk_fixtures();
_pk_arena = arena_allocator(2097152);
_pk_ca = arena_allocator(2097152);
_pk_cs = alloc(PK_LOG_CAP); _pk_cs_next = alloc(PK_LOG_CAP);
_pk_sc = alloc(PK_LOG_CAP); _pk_sc_next = alloc(PK_LOG_CAP);
tls_native_set_transport(&_pk_read, &_pk_write, &_pk_now);
tls_native_set_entropy(&_pk_rand);
form("Ed25519 DER      ", _pk_ed_crt, 322, _pk_ed_der, 48);
form("Ed25519 PEM      ", _pk_ed_crt, 322, _pk_ed_pem, 119);
form("P-256 PKCS#8 DER ", _pk_p256_crt, 387, _pk_p256_p8, 138);
form("P-256 SEC1 DER   ", _pk_p256_crt, 387, _pk_p256_sec1, 121);
form("P-256 PKCS#8 PEM ", _pk_p256_crt, 387, _pk_p256_p8_pem, 241);
form("P-384 PKCS#8 DER ", _pk_p384_crt, 448, _pk_p384_p8, 185);
form("P-384 SEC1 DER   ", _pk_p384_crt, 448, _pk_p384_sec1, 167);
form("P-384 PKCS#8 PEM ", _pk_p384_crt, 448, _pk_p384_p8_pem, 306);
# "What the fix must not copy", below: a load of each form after alloc_reset().
alloc_reset();
memset(alloc(8000000), 0x55, 8000000);          # the program's next cycle
_pk_fixtures();
var d = tls_native_new_server(_pk_ed_crt, 322, _pk_ed_der, 48);
print("after alloc_reset, DER load answers ", 36); print_num(tls_native_server_load_creds(d)); println("");
var p = tls_native_new_server(_pk_ed_crt, 322, _pk_ed_pem, 119);
print("after alloc_reset, PEM load answers ", 36); print_num(tls_native_server_load_creds(p)); println("");
syscall(60, 0);
EOF
(cd "$T" && ./build/cycc < derkey.cyr > derkey && chmod +x derkey && CYRIUS_TEST_ENV=1 ./derkey); echo "exit $?"
rm -rf "$T"
```

Got on x86_64 Linux. The machine was shared and single runs varied by a factor of two, so each row is the lowest of 14 runs;
the heap column and the last two lines were the same in all of them.

```
Ed25519 DER      164 ns a load, 1452 us an accept, 0 B of global heap over 40 accepts
Ed25519 PEM      41 ns a load, 1408 us an accept, 0 B of global heap over 40 accepts
P-256 PKCS#8 DER 409 ns a load, 2530 us an accept, 0 B of global heap over 40 accepts
P-256 SEC1 DER   330 ns a load, 2548 us an accept, 0 B of global heap over 40 accepts
P-256 PKCS#8 PEM 56 ns a load, 2531 us an accept, 0 B of global heap over 40 accepts
P-384 PKCS#8 DER 604 ns a load, 5637 us an accept, 0 B of global heap over 40 accepts
P-384 SEC1 DER   444 ns a load, 5652 us an accept, 0 B of global heap over 40 accepts
P-384 PKCS#8 PEM 67 ns a load, 5474 us an accept, 0 B of global heap over 40 accepts
after alloc_reset, DER load answers 0
after alloc_reset, PEM load answers            <- SIGSEGV, exit 139
```

## Root cause

`_tn_load_privkey` (`lib/tls_native_hs13.cyr:1551`) sends text that starts with `-` through `_tn_pem_privkey` and its
cache. Anything else goes to `ed25519_privkey_from_der`, then `ecdsa_p256_privkey_from_der`, then
`ecdsa_p384_privkey_from_der` (from :1572), so a P-384 key goes through all three. A parser that refuses a key does so in
0.05–0.17 µs and before it copies the scalar, so under the condition above only the accepting one would do the expensive
part.

## Proposed fix

None today. When the condition comes, let the 6.6.16 cache take DER keys too: it is keyed on the key's bytes already, and
the entry would record which parser accepted them. That does not loosen the verdict the way the archived issue feared:
its case was re-parsing the DER out of a PEM, and here the DER is what the caller passed. A key check against the
certificate would want the certificate in the cache's key as well.

**What the fix must not copy.** The cache entry comes from plain `alloc()` (`_tn_pk_new`, :1502) and `_tn_pk_head` keeps
pointing at it after `alloc_reset()`. The last lines of the probe show it: the DER load answers 0 (`TLS_OK`), the PEM load
is a SIGSEGV. That is a defect of its own today, filed as
[`2026-12-22-native-tls-pem-key-cache-does-not-survive-alloc-reset.md`](2026-12-22-native-tls-pem-key-cache-does-not-survive-alloc-reset.md). A DER key is free of it only because it is not cached. A cached key is also a copy that lives as long as the
process, which `tls_close` cannot wipe.

## Consumer-side workaround

None needed. If the condition comes first, a PEM key takes the cached path in a program that never calls `alloc_reset()`.
