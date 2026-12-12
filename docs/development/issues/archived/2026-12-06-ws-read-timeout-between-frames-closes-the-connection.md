# lib/ws.cyr: an `SO_RCVTIMEO` expiry between frames marks the connection closed — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane net, commit `ba4a14285`, with `64730adde`, `63ca81522` and `e6663ca84`; no user decision was needed, per the brief): resolved by the filing's SECOND proposed shape, `ws_recv_frame_timeout(ws, ms, opcode_out, len_out, status_out)` in lib/ws.cyr. It waits at most `ms` for the next frame to begin. It reads the bytes `ws_connect` kept past the 101 first, then waits with fd_wait_ready (poll on Linux / macOS, WSAPoll on Windows) on a monotonic deadline that survives -EINTR; `ms` 0 is one look, and < 0 or above 10^12 is no limit. When the time passes it reads nothing and returns `WS_RECV_TIMEOUT` with the connection still OPEN. The next call returns the frame that arrives later, and sends still work. Otherwise it returns `WS_RECV_OK` / `_CLOSED` / `_ERROR`; agnos answers ERROR until its fd_wait_ready lands. The filing's case, measured on x86_64: ws_recv_frame_timeout(1000) gives TIMEOUT and OPEN, the next call returns the frame, and ws_send_text gives 1. The FIRST shape is not taken, so ws_recv_frame's timeout handling is unchanged: the filed steps, run through ws_recv_frame with SO_RCVTIMEO, still close the connection, and its comment and reference row now say so. Reading -EAGAIN before the first byte as 'no frame' would make `while (ws_state(ws) == WS_OPEN)` loops go round again instead of ending, and a Winsock socket is indeterminate after an SO_RCVTIMEO expiry. The portable readiness wait the filing asked for has existed since 6.6.13 as `fd_wait_ready`, but it cannot see the kept bytes. ws_recv_frame_timeout handles them, so no `sock_wait_readable` was added. Row: tests/tcyr/crossos/ws_recv_frame_timeout.tcyr (41; mutants: the timeout path closing the connection, 14 RED; no pending-bytes check, RED), 41 / 41 on x86_64, qemu-aarch64, wine, pi, ecb, ach and cass. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux), 2026-12-06.
**Placement:** unpinned — 6.x-line backlog.
**Discovered:** 2026-12-06, by yantra 1.2.1's P(-1) audit (finding A03). yantra's CDP backend reads
replies with `ws_recv_frame` on a socket with a receive timeout.
**Severity:** Medium. A client that bounds its reads with `sock_set_recv_timeout` cannot tell "no frame
yet" from "the stream broke". The first timeout closes the connection for good, so every later send is
refused. The consumer has to set the timeout far above any real wait.
**Affects:** cyrius ≤ 6.7.18 (`lib/ws.cyr`).

## Summary

`ws_recv_frame` reads the 2-byte header through `_ws_recv_ws` → `_ws_recv_exact`, which returns -1 for any
`r <= 0` from the socket. That includes `-EAGAIN` (11), which is what an expired `SO_RCVTIMEO` returns.
`ws_recv_frame` then calls `_ws_recv_fail`, which stores `WS_CLOSED`, and `_ws_send_frame` refuses every
later send (`ws_state != WS_OPEN`). No byte of a frame was read, and the stream position is still known,
yet the connection is dead.

The stdlib also has no portable "wait until readable with a timeout" (a `poll` / `WSAPoll` wrapper the
way `net_connect_sa_nb` does it for writability). So a client cannot wait for readiness first and call
`ws_recv_frame` only when data is there.

## Reproduction

1. Open a WebSocket on a socket with `sock_set_recv_timeout(fd, 1, 0)`, to a server that stays silent
   for 2 s and then sends a text frame.
2. Call `ws_recv_frame` once: it returns 0 after ~1 s, and `ws_state(ws)` is `WS_CLOSED`.
3. Call it again after the server's frame has arrived: it returns 0 at once (state CLOSED), and the
   frame is never read. `ws_send_text` now returns -1.

Expected: the first call returns 0 with the state still `WS_OPEN` (nothing was consumed), and the second
returns the frame.

## Proposed fix

Either:
- in `ws_recv_frame`, treat `-EAGAIN` / `-EWOULDBLOCK` on the *first* header byte as "no frame" (return 0,
  leave the state `WS_OPEN`, perhaps with a distinct out-code), and keep a failure *after* the first byte
  fatal; or
- add a `ws_recv_frame_timeout(ws, ms, …)` that waits for readability (pending handshake bytes first, then
  `poll` / `WSAPoll`) and returns "timed out" without touching the stream.

A portable `sock_wait_readable(fd, ms)` in lib/net.cyr would serve both, and other clients.

## Consumer-side workaround

yantra 1.2.1 (`src/protocol/cdp.cyr`, `_cdp_attach`) sets the CDP socket's receive timeout to 30 s instead
of a per-command budget, so a slow navigation does not kill the session. A reply that takes longer still
does. yantra CHANGELOG [1.2.1]; its roadmap lists the repair under "Repair after cyrius fixes".
