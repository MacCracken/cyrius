# The ws client's `ws_recv_frame` (and `ws_server_recv_frame`) accept a peer's control frame over 125 bytes or fragmented; RFC 6455 §5.5 says fail the connection — open, needs the user's decision

**Status:** 🟡 **OPEN** — verified on the 6.7.19 tidy lane (branch l6719-tidy, cut from 5732d8515), 2026-12-11.
**Placement:** 6.7.19 — found by the 6.7.19 tidy review; every find stays in this release, integration assigns its
unit — never 7.x.
**Discovered:** 2026-12-11, by the 6.7.19 tidy lane (met beside 6.7.19's a7, the senders' 125-byte refusal).
**Severity:** **Low: a silent wrong value.** A protocol-violating frame from the peer is returned to the caller as a
valid PING / PONG / CLOSE and the connection stays OPEN.
**Affects:** `lib/ws.cyr` `ws_recv_frame` (and `ws_recv_frame_timeout`, which reads through it) and `lib/ws_server.cyr`
`ws_server_recv_frame`. `ws_server_recv` already refuses a control frame over 125 bytes (`if (n > 125) { return 0; }`).
**Decision needed (the user's):** failing the connection (state CLOSED, with or without a 1002 close) changes what
`ws_recv_frame` / `ws_server_recv_frame` answer for such a frame (today: the frame, connection OPEN).

## The defect

RFC 6455 §5.5: "All control frames MUST have a payload length of 125 bytes or less and MUST NOT be fragmented." The
client reads any opcode's length up to `WS_RECV_MAX_PAYLOAD` and never reads the FIN bit (`h[0] & 0x80`), so an 8-15
opcode with a 126-byte payload, or with FIN = 0, is returned like any other frame. Since 6.7.19's a7 the client's
auto-pong refuses to echo a ping over 125 bytes, but the frame itself is still accepted.

## Repro

Pinned on the tidy lane by `tests/tcyr/crossos/ws_control_frame_limit.tcyr`'s group "client: a 125-byte ping gets its
pong, a 126-byte one gets none (nothing written)": over a loopback pair the peer writes `89 7E 00 7E` and 126 payload
bytes; `ws_recv_frame(cws, &op, &ln)` returns non-zero with `op` = WS_OP_PING and `ln` = 126, and
`ws_state(cws) == WS_OPEN` holds (90/90 rows green on x86_64, qemu-aarch64, wine, pi, ecb, ach and cass). A fix that
fails the connection turns that group's last two rows into its rows.

**Row:** a peer's control frame over 125 bytes, and one with FIN = 0, each fail the connection (the decided shape),
on the client and through `ws_server_recv_frame`.
