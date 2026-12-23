# `tls_set_idle_timeout` ends a TLS write whose peer is reading steadily (Linux) — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane tls, commits `d34f0b055`, `64656db0f` and `119e5fd25`. A write ends only when nothing left the send queue for the whole timeout, on both backends and on Linux, macOS and Windows. Rows: tests/tcyr/crossos/tls_native_idle_write.tcyr, tests/tcyr/crypto/tls_libssl_idle_timeout.tcyr). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on the released 6.8.0, x86_64 Linux.
**Placement:** 6.8.1 — tls lane, wave 1, unit T4 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, by sandhi 1.14.11 adopting the 6.7.22 idle timeout (the 6.8.0 fold wave).
**Severity:** Medium — a healthy upload fails with `TLS_ERR_TIMEOUT` when the idle timeout is shorter than the time the
peer takes to free a third of the send buffer.
**Affects:** `lib/tls_native_conn.cyr`, 6.7.22 – 6.8.0. The feature's own issue is the archived
`2026-12-08-native-tls-has-no-idle-timeout-beside-the-deadline.md`.

## Summary

`tls_set_idle_timeout(ctx, ms)` is documented to end a call that waits `ms` milliseconds with no byte moving. On a write
it ends one whose peer reads 16 KiB every 4 ms: `_tn_nb_write_all` gets EAGAIN and waits for POLLOUT, and Linux reports a
socket writable only once about a third of its send buffer is free (`sk_stream_is_writeable`). With an autotuned buffer
of a few MB that takes the peer hundreds of ms, all of it with bytes leaving the buffer. The same upload under
SO_SNDTIMEO at the same value succeeds: at its expiry the kernel looks at the buffer again and finds room.

## Reproduction

`cert.der` and `key.pem` are sandhi's `programs/_tls_fixtures/`. `[deps] stdlib =
["syscalls","alloc","fmt","string","net","thread","chrono","io","tls"]`.

```cyrius
# tls_set_idle_timeout on a live, steadily read upload: a peer that reads 16 KiB every 4 ms.
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/string.cyr"
include "lib/net.cyr"
include "lib/thread.cyr"
include "lib/chrono.cyr"
include "lib/io.cyr"
include "lib/tls.cyr"

const N = 8388608;
var lfd = 0 - 1;
var cert = 0; var cert_len = 0; var key = 0; var key_len = 0;
var got = 0; var gap_max = 0;

fn srv(arg): i64 {
    var at, c = sock_accept(lfd);
    var t = tls_accept(c, cert, cert_len, key, key_len);
    if (t == 0) { return 0; }
    var b = alloc(16384);
    var last = clock_now_ms();
    loop {
        var n = tls_read(t, b, 16384);
        if (n <= 0) { break; }
        var now = clock_now_ms();
        if (now - last > gap_max) { gap_max = now - last; }
        last = now;
        got = got + n;
        sleep_ms(4);
    }
    tls_close(t); sock_close(c);
    return 0;
}

fn noverify(ctx, handle): i64 {
    tls_set_verify(handle, 0, 0);
    return 0;
}

fn trial(idle, port): i64 {
    var lt, l = tcp_socket();
    lfd = l; sock_reuse(l);
    sock_bind(l, INADDR_LOOPBACK(), port); sock_listen(l, 4);
    got = 0; gap_max = 0;
    var th = thread_create(&srv, 0);
    var ct, c = tcp_socket();
    sock_connect(c, INADDR_LOOPBACK(), port);
    if (idle == 0) { sock_set_send_timeout(c, 0, 150000); }      # SO_SNDTIMEO 150 ms instead
    var t = tls_connect_alloc(c, 0, &noverify, 0);
    var hs = tls_connect_complete(t);
    if (idle > 0) { tls_set_idle_timeout(t, idle); }
    var body = alloc(N);
    memset(body, 120, N);
    var t0 = clock_now_ms();
    var w = 0;
    if (hs == 1) { w = tls_write(t, body, N); }
    var ms = clock_now_ms() - t0;
    tls_close(t); sock_close(c); thread_join(th); sock_close(l);
    if (idle > 0) { print("idle timeout 150 ms:  ", 22); } else { print("SO_SNDTIMEO 150 ms:   ", 22); }
    print("handshake ", 10); print_num(hs);
    print(" tls_write ", 11); print_num(w); print(" after ms ", 10); print_num(ms);
    print("; the peer read ", 16); print_num(got); print(" bytes, longest gap between its reads ms ", 41); print_num(gap_max); print("\n", 1);
    return 0;
}

fn main() {
    alloc_init();
    cert = alloc(8192); key = alloc(8192);
    cert_len = file_read_all("cert.der", cert, 8192);
    key_len = file_read_all("key.pem", key, 8192);
    trial(0, 24901);
    trial(150, 24902);
    return 0;
}
var r = main();
syscall(60, r);
```

Got (6.8.0; three runs, one outcome):

```
SO_SNDTIMEO 150 ms:   handshake 1 tls_write 8388608 after ms 1761; the peer read 8388608 bytes, longest gap between its reads ms 5
idle timeout 150 ms:  handshake 1 tls_write -22 after ms 163; the peer read 2736128 bytes, longest gap between its reads ms 5
```

Expected on the second line: `tls_write 8388608`.

## Proposed fix

In `_tn_nb_write_all`, when `_tn_wait` runs out at the idle bound and not at the deadline, try the write once more before
calling it silence (what the blocking send does), or watch the queue (SIOCOUTQ); `TLS_ERR_TIMEOUT` only when nothing
moved. Check the same wait on macOS and Windows, whose writable marks differ.

## Workaround

sandhi 1.14.11 gives reads and the handshake the idle timeout and writes none, so its `write_ms` does nothing over TLS
while `total_ms` is set. It adopts the write half once this is fixed.
