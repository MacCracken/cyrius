# lib/ws.cyr: an `SO_RCVTIMEO` expiry between frames marks the connection closed — open

**Status:** 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux), 2026-12-06.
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
