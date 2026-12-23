# The native TLS system root set does not survive `alloc_reset()`: the next `tls_connect` reads it out of reused memory — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commit `7784b8316`. The root sets, their bundle and a Windows store's trust policy live on the freelist, where neither `alloc_reset()` nor a scope reaches. A crash bug, no ledger id (agent default a15). Rows: tests/tcyr/crossos/tls_native_caches_survive_alloc_reset.tcyr and its poisoned twin). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on the released 6.8.0, x86_64 Linux (exit 139 on the third connect).
**Placement:** 6.8.1 — tls lane, wave 1, unit T2 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, by the independent check of sandhi 1.14.11 (the 6.8.0 fold wave).
**Severity:** High — a crash in any program that reclaims memory between `https://` requests and uses the default trust;
the memory read as trust anchors is the program's own data by then.
**Affects:** `lib/tls_native_hs12.cyr` since the per-process root cache (6.6.13) – 6.8.0.

## Summary

`_tn_ca_load_into` reads and parses the system bundle once per process with plain `alloc()` and publishes it in globals:
`_tn_ca_buf`, `_tn_ca_sys_set`, `_tn_ca_sys_pol`, and the `_tn_ca_cl_*` cells of a Windows server context.
`alloc_reset()` hands that memory out again while `_tn_ca_state` stays 2, so the next connect under the default trust
walks whatever the program has since written there. The reset of an `alloc_push` scope the FIRST connect ran in does the
same. The class of the archived `2026-12-10-sigil-thread-local-block-does-not-survive-alloc-reset.md` and
`2026-12-11-niyama-matcher-memos-do-not-survive-alloc-reset.md`.

⚠ To judge at the fix, before it is called a plain bug: the reused memory may hold bytes a peer sent (an earlier
response body), and the set decides which certificates are accepted. If a peer's bytes can be made to read as a root,
the attacker is an on-path peer, the boundary is TLS server authentication, and the ledger's rule applies. Not shown
either way; only the crash is.

## Reproduction

`cert.der` and `key.pem` are sandhi's `programs/_tls_fixtures/` (a self-signed Ed25519 pair for 127.0.0.1, which the
system roots refuse). `[deps] stdlib = ["syscalls","alloc","fmt","string","net","thread","chrono","io","process","tls"]`.

```cyrius
# tls_connect under the system trust store, alloc_reset(), tls_connect again.
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/string.cyr"
include "lib/net.cyr"
include "lib/chrono.cyr"
include "lib/io.cyr"
include "lib/tls.cyr"

fn serve(lfd): i64 {
    var cert = alloc(8192);
    var key = alloc(8192);
    var cl = file_read_all("cert.der", cert, 8192);
    var kl = file_read_all("key.pem", key, 8192);
    loop {
        var at, c = sock_accept(lfd);
        var t = tls_accept(c, cert, cl, key, kl);
        if (t != 0) { tls_close(t); }
        sock_close(c);
    }
    return 0;
}

fn once(): i64 {
    var ct, c = tcp_socket();
    sock_connect(c, INADDR_LOOPBACK(), 24911);
    var t = tls_connect(c, "127.0.0.1");         # the system roots: refuses the self-signed fixture
    if (t != 0) { tls_close(t); }
    sock_close(c);
    print("connect answered ", 17); print_num(t); print("\n", 1);
    return 0;
}

fn main() {
    alloc_init();
    var lt, l = tcp_socket();
    sock_bind(l, INADDR_LOOPBACK(), 24911);
    sock_listen(l, 4);
    var pid = sys_fork();
    if (pid == 0) { serve(l); }
    once();
    once();
    alloc_reset();
    memset(alloc(4000000), 0x55, 4000000);       # the program's next cycle
    once();
    sys_kill(pid, 9);
    return 0;
}
var r = main();
syscall(60, r);
```

Got (6.8.0): `connect answered 0`, `connect answered 0`, then SIGSEGV (exit 139). Expected: the third connect answers 0
as the first two do.

## Proposed fix

The set, and the bundle bytes if they are still read, from `fl_alloc` / `fl_allocator()`, which neither a reset nor a
scope reaches; both `_tn_ca_*` and `_tn_ca_cl_*`. Rows: this repro, its `alloc_push` twin, and the `CYRIUS_POISON` run.
Read the other process-long caches of `lib/tls*` for the same shape in the same bite.

## Workaround

sandhi 1.14.11 runs the handshake in a scope over `fl_allocator()`, so in a program without threads the roots land on
the freelist. Once a thread has started `alloc_push` refuses, and the crash is back. A request with a trust-store policy
of its own does not read the system set.
