# `async_relay_once`: the filed repro cannot pass under a16 — a relay into a non-blocking socket whose peer never reads now waits for ever — OPEN

**Status:** 🟡 **OPEN** — met by the 6.7.20 w4lib review (unit M2, a16 at 764a1e879), 2026-12-13; re-run at the
lane's fix step on the final lane tree (b19cbfa4e and after).
**Placement:** 6.7.21 — repair release 3 (async lane, wave 1, unit Y1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Decision (user, 2026-12-14, at the 6.7.21 open):** D3 — Stop at would-block.
**Discovered:** 2026-12-13, by the 6.7.20 w4lib review.
**Severity:** Low (P3) — a contract decision. The relay no longer loses bytes (a16), but the verbatim case of
`issues/2026-12-13-async-relay-once-drops-what-it-reads-past-a-short-write.md` now never returns on Linux and
macOS. No in-tree caller (lib/, cbt/, programs/: none).
**Needs the user's decision:** the relay's contract for a NON-blocking write side that never drains. a16 (agent
default, 2026-12-13) chose "write everything read": a would-block write waits on `fd_wait_ready` until `wfd` is
writable. The filed repro relays into a non-blocking socket whose peer — an fd in the same single-threaded
program — never reads, so nothing ever makes it writable and the relay waits for ever. Making the repro answer
`w == file pos` on Linux / macOS needs the OTHER contract the original issue listed — read no more than the write
side can take per call (e.g. a bounded read, or a read sized by what the socket's send buffer has room for, which a
socket cannot report exactly) — or a new one (hand the unsent remainder back; return -EAGAIN with the remainder kept
in `buf`). Each changes what a valid program's relay computes. (The w4lib review fix f2f085ce7 already ends a relay
into a BLOCKING socket with a send timeout: that shape returns -EAGAIN / -WSAETIMEDOUT — the issue here is only the
non-blocking, never-drained shape.)

## Repro

The original issue's code block, verbatim (x86_64 Linux, the 6.7.20 w4lib lane tree, built from the repo root with
`build/cycc`; probe copy: `/home/macro/.cache/c6/s6720/w4lib/review/rev/m2/relay_probe.cyr`):

```cyr
include "lib/assert.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/syscalls.cyr"
include "lib/io.cyr"
include "lib/net.cyr"
include "lib/async.cyr"
include "lib/chrono.cyr"

var M32 = 33554432;
var M64 = 67108864;

fn _port(fd): i64 {
    var sa[16];
    var sl[8];
    store64(&sl, 16);
    if (sys_getsockname(fd, &sa, &sl) != 0) { return 0 - 1; }
    return ((load8(&sa + 2) & 0xFF) << 8) | (load8(&sa + 3) & 0xFF);
}

alloc_init();
var buf = alloc(M64);
var src = "_relay_probe.bin";
file_write_all(src, buf, M32);
var sfd = file_open(src, 0, 0);
var lt, lfd = tcp_socket();
sock_bind(lfd, INADDR_LOOPBACK(), 0);
sock_listen(lfd, 4);
var ct, cfd = tcp_socket();
sock_connect(cfd, INADDR_LOOPBACK(), _port(lfd));
var at, afd = sock_accept(lfd);
sock_set_nonblocking(cfd);
var rt = async_new();
var w = async_relay_once(rt, sfd, cfd, buf, M64);
var pos = sys_lseek(sfd, 0, 1);
sys_write(1, "written ", 8); fmt_int_fd(1, w); sys_write(1, " file pos ", 10); fmt_int_fd(1, pos);
sys_write(1, "\n", 1);
assert_eq(w, pos, "relay writes every byte it read from the source (none dropped)");
file_close(sfd);
xunlink(src);
var r = assert_summary();
```

```
$ timeout 20 ./p; echo $?          # 79fa71edc's lib (before a16)
written 2633835 file pos 33554432
  FAIL: relay writes every byte it read from the source (none dropped) (got 2633835, expected 33554432)
0 passed, 1 failed (1 total)
1
$ timeout 20 ./p; echo $?          # the w4lib lane's lib (a16, and the review fixes)
124
```

The lane's run blocks in poll (wchan `poll_schedule_timeout`) with the file read to 33,554,432, the sender's Send-Q
2,505,862 and the peer's Recv-Q 127,973. The same hang was measured on qemu-aarch64 (124), pi, ecb and ach (a 30 s
alarm, 142). wine and cass pass it before and after: on Windows one read is at most one 16 MiB send, which Windows
takes whole, so `written 16777216 file pos 16777216`.

## Where

`async_relay_once(rt, rfd, wfd, buf, len)` — lib/async.cyr (`_async_relay_write_all` / `_async_relay_stall`),
lib/async_macos.cyr (`_asm_relay_write_all` / `_asm_relay_stall`); the Windows (lib/async_win.cyr) and agnos
(lib/async_agnos.cyr) arms share the contract.

## Acceptance

The user picks the contract for a non-blocking write side that does not drain. Whatever it is, the verbatim repro
above returns (no hang) and loses no byte — the source's position minus what the peer can still receive equals the
bytes the caller is told about — on x86_64 / aarch64 Linux, both Macs, Windows and agnos; the rows in
`tests/tcyr/crossos/async_relay_once_writes_every_byte.tcyr` (R1-R6) and `tests/gates/platform/
async_relay_once_writes_all.sh` (G1-G6) stay green or are changed with the decision.
