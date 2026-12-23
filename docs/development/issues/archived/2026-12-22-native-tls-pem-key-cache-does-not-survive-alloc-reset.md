# The native TLS cache of PEM private keys does not survive `alloc_reset()`: a later accept crashes, or never returns — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commit `139a29607`. The decoded keys live on the freelist, and a decode that was refused memory is not remembered. Rows: tests/tcyr/crossos/tls_native_caches_survive_alloc_reset.tcyr, tests/data/mutants/tls_caches_reset.txt). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on the released 6.8.0, x86_64 Linux: SIGSEGV in two cases, an endless loop in a third.
**Placement:** 6.8.1 — tls lane, wave 1, unit T2 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, from sigil, while the DER-key issue
([`2026-12-22-tls-server-der-key-parsed-per-accept.md`](2026-12-22-tls-server-der-key-parsed-per-accept.md)) was being checked.
**Severity:** Medium — a TLS server with a PEM key crashes or hangs once it reclaims memory between connections; a DER key avoids it, and no
program known to us does both (sandhi's server resets an arena of its own, which the cache is not in). No ledger entry is claimed: see "Who can cause it".
**Affects:** `lib/tls_native_hs13.cyr`, 6.6.16 – 6.8.0 (case 3 since 6.7.19, which brought `alloc_push`), on every target that has the native
TLS stack; cx has none. The three cases give the same results on x86_64 Linux, on aarch64 under qemu-user, in the Windows build under wine and
in the agnos build under `tests/fixtures/agnos_sctrace.cyr`. macOS was compiled, not run.

## Summary

Since 6.6.16 a PEM private key is decoded once per process. `_tn_pk_new` (`lib/tls_native_hs13.cyr:1500`) takes the cache entry from plain
`alloc()` and publishes it in the global `_tn_pk_head`. `alloc_reset()` zeroes that memory and hands it out again, and `_tn_pk_head` still
points into it. The same happens without `alloc_reset()` when the first load runs inside an `alloc_push` scope: the entry lands in the
scope's arena and goes with its reset. Both texts about the cache promise otherwise: "must outlive every arena's reset_via"
(`lib/tls_native_hs13.cyr:1455`) and "stay on the global heap for the life of the process" (`docs/development/lib-tls-contract.md:635`).

Every server accept loads its key this way (`_tls_native_accept_alloc_in`, `lib/tls.cyr:1406`), and so does a native client that has a key of
its own (`lib/tls_native_hs12.cyr:3084`). Three things can follow:

1. **A crash**, when the memory has been used for something else: `_tn_pk_find` follows whatever is there as its next pointer.
2. **An endless loop at full CPU**, when the program does the same work again after the reset. The old entry reads as zeros, so the key is
   decoded again; `alloc()` gives the new entry the same address, and its next pointer is set to `_tn_pk_head`, which is that address. The
   list is now a ring. The same key is still found, in the first entry, so nothing shows until a different key is loaded, after a renewed
   certificate for instance: `_tn_pk_find` then never returns.
3. **A crash without any `alloc_reset()`**, for a server that gives each connection a scope of its own.

A smaller effect: `_tn_pk_count` is never set back, so every reset with a load after it uses up one of the 32 places. After 32 the cache takes no new entry, and
every load decodes again, as before 6.6.16.

**Is it the program's fault?** The contract does say `reset_via(a)`, "not `alloc_reset`", between connections (`lib-tls-contract.md:627`), and
the header of `alloc_reset` warns of pointers that the stdlib holds. It says nothing of this cache, case 3 calls no `alloc_reset()`,
and the same mistake was repaired as a defect of cyrius three times:
[getenv](archived/2026-12-10-getenv-reads-freed-memory-after-alloc-reset.md),
[sigil's thread-local block](archived/2026-12-10-sigil-thread-local-block-does-not-survive-alloc-reset.md) and
[niyama's memos](archived/2026-12-11-niyama-matcher-memos-do-not-survive-alloc-reset.md).

## Reproduction

```sh
openssl req -x509 -nodes -newkey ed25519 -subj /CN=a -keyout a.pem -outform DER -out a.der
openssl req -x509 -nodes -newkey ed25519 -subj /CN=b -keyout b.pem -outform DER -out b.der
openssl pkey -in a.pem -outform DER -out a.key; openssl pkey -in b.pem -outform DER -out b.key
```

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/args.cyr"
include "lib/tls.cyr"

# What every tls_accept does with its credentials.
fn load(crt, key): i64 {
    var cl = 0; var kl = 0;
    var c = file_read_whole(crt, &cl);
    var k = file_read_whole(key, &kl);
    print(key, strlen(key)); print(" -> ", 4);
    print_num(tls_native_server_load_creds(tls_native_new_server(c, cl, k, kl))); println("");
    return 0;
}

fn main(): i64 {
    alloc_init(); args_init();
    var how = atoi(argv(1)); var a = argv(2); var b = argv(3);
    if (how == 1) {                                  # the reused memory holds the program's own data
        load("a.der", a);
        alloc_reset();
        memset(alloc(100000), 0x55, 100000);
        load("a.der", a);
    }
    if (how == 2) {                                  # the same work after the reset, then another key
        load("a.der", a);
        alloc_reset();
        load("a.der", a);
        load("b.der", b);
    }
    if (how == 3) {                                  # no alloc_reset(): one scope per connection
        var al = arena_allocator(1000000);
        alloc_push(al); load("a.der", a); alloc_pop(); reset_via(al);
        alloc_push(al); memset(alloc(100000), 0x55, 100000); load("a.der", a); alloc_pop();
    }
    println("done");
    return 0;
}
var r = main();
sys_exit(r);
```

Built with `./build/cycc < pk.cyr > pk` in a copy of the 6.8.0 tree:

| Run | Got | Expected |
|---|---|---|
| `./pk 1 a.pem b.pem` | `a.pem -> 0`, then SIGSEGV (exit 139) | `0`, `0`, done |
| `./pk 2 a.pem b.pem` | `a.pem -> 0`, `a.pem -> 0`, then no answer for `b.pem`, at full CPU until killed | `0`, `0`, `0`, done |
| `./pk 3 a.pem b.pem` | `a.pem -> 0`, then SIGSEGV (exit 139) | `0`, `0`, done |
| the same three with `a.key b.key` (DER) | `0` each time, done | the same |

`tls_accept` with a client on loopback does the same in all three cases.

## Who can cause it

The program itself, by reclaiming memory. A peer does not choose the key that an accept loads. The reused memory may hold bytes that a peer
sent, and `_tn_pk_find` would then follow a pointer from them, but it only reads there and compares with the key's own text, so the worst
found is the crash. For the cache to answer from such bytes, wrong key and unchecked length included, they would have to hold the server's
PEM text, private key and all.

## Proposed fix

Take the entry from `fl_alloc` (`lib/tls_native_hs13.cyr:1502`), which neither a reset nor a scope reaches. In a scratch copy that one change
makes the three cases pass, and after 40 resets the cache still holds one entry for the key.

⚠ It is not enough alone. `pem_decode_privkey` answers -1 for a bad key and also when its own `alloc()` scratch is refused
(`lib/sigil.cyr:26523`), and `_tn_pk_new` keeps that -1. Today the entry is normally refused first, so nothing is kept. With `fl_alloc` the entry
is served, and one refusal at the first load leaves a good key refused (`TLS_ERR_KEY_UNSUPPORTED`) for the life of the process. So a -1 whose
scratch was refused must not be published. In the scratch copy, `_tn_pk_new` asked for `alloc(pem_len)` again after a -1 and dropped the entry
when that answered 0. An answer from the decoder that tells the two apart would be stricter; that part is sigil's.

With both changes `tests/tcyr/crossos/tls_native_pem_key_once.tcyr` passes as it is (210 assertions).

- **Rows:** the three cases, and a first load whose scratch is refused, in a file of their own beside the other
  `tests/tcyr/crossos/*_survives_alloc_reset.tcyr`. They cannot join `tls_native_pem_key_once.tcyr`: a reset takes its fixtures, and
  `alloc_push` refuses once its threads have run.
- **Texts:** "global heap" in `lib/tls_native_hs13.cyr:1455` and `:1476` and in `lib-tls-contract.md:636` would name the freelist. A reset then no
  longer zeroes the cached copy of the key, as it does today by accident; the comment should say so.
- **Include:** `lib/tls_native.cyr` includes what its own code calls, so it wants `lib/freelist.cyr`. It builds without, through sigil.

## Workaround

Give the server its key as DER: that path keeps nothing. Or load every PEM key once inside `alloc_push(fl_allocator())` before the first reset
and before any thread starts, since `alloc_push` refuses after that.

## Related

- [`2026-12-22-native-tls-system-roots-do-not-survive-alloc-reset.md`](2026-12-22-native-tls-system-roots-do-not-survive-alloc-reset.md): the same mistake in
  the system root set. A search of `lib/tls*.cyr` found no third.
- [`2026-12-22-native-tls-loads-a-key-that-is-not-the-certificates.md`](2026-12-22-native-tls-loads-a-key-that-is-not-the-certificates.md): one of its two
  remedies would add another record beside this cache.
- [`archived/2026-10-04-sandhi-tls-server-pem-key-decoded-per-accept.md`](archived/2026-10-04-sandhi-tls-server-pem-key-decoded-per-accept.md): why
  the cache exists.
