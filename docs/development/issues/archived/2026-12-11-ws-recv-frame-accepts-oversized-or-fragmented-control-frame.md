# The ws client's `ws_recv_frame` (and `ws_server_recv_frame`) accept a peer's control frame over 125 bytes or fragmented; RFC 6455 §5.5 says fail the connection — open, needs the user's decision — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane wsproc, commit `9955f8054`; a11, the agent default taken at integration, 2026-12-11. This was not a user decision, though the filing asked for one; the CHANGELOG head lists a11 among the defaults the user can turn). The filed repro now fails the connection: the peer writes `89 7E 00 7E` + 126 bytes, and `ws_recv_frame` returns 0 with `len_out` 0 and `ws_state` CLOSED, leaving the 126 bytes unread. Before, it returned a 126-byte PING with the connection OPEN. One rule, lib/ws.cyr's private `_ws_control_frame_bad`: a control frame (opcode 8–15, the reserved 0xB–0xF included) over 125 bytes or with FIN clear (RFC 6455 §5.5). It is checked as soon as the length is decoded, before the mask or a payload byte is read, in both readers. `ws_recv_frame` (and `ws_recv_frame_timeout`, which gives `WS_RECV_CLOSED`) fails the connection its usual way, writing no pong and no close. `_wss_recv_header` refuses the frame, so `ws_server_recv_frame` returns -1 (the caller closes) and `ws_server_recv` returns 0, with nothing answered. `ws_server_recv` thereby also stops answering a fragmented PING with a pong and a fragmented CLOSE with a close. Its 6.7.18 `n > 125` arm stays as its 128-byte stack buffer's own bound. No reader sends a 1002 close on a protocol error, so none does here. Data frames with FIN clear are read as before. Rows: tests/tcyr/crossos/ws_control_frame_limit.tcyr (90 → 287). The tidy group's 126-byte rows became refusal rows. A 126-byte PING / PONG / CLOSE / 0xB, a 200-byte CLOSE in the 64-bit form, and a FIN-clear PING / PONG / CLOSE / 0xF each fail the connection on the client and on both server readers, with the mask, the payload and a following TEXT left unread and nothing written back. A 125-byte control frame and a FIN-clear TEXT are still read. 287 / 287 on x86_64, qemu-aarch64, wine, pi, ecb, ach and cass; the a7 lib fails 85, and six mutations each go RED. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — verified on the 6.7.19 tidy lane (branch l6719-tidy, cut from 5732d8515), 2026-12-11.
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
