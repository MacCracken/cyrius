# On Windows a socket send fails WSAENOBUFS, or an overlapped one may never complete, when the box is low on memory

**Status:** 🟡 **OPEN** — reproduced 2026-12-21 on cass (Windows, 8 GB), with 6.8.0's integration tree (a20256ecd).
**Placement:** 6.8.1 — a `lib/` defect, so high priority (CLAUDE.md), beside the seams (the 6.8.0 integration's placement,
2026-12-21, the agent's default: older than 6.8.0, and its fix needs repeated runs on cass under a controlled memory
load) — never 7.x.
**Discovered:** 2026-12-21, by 6.8.0's release gate on a20256ecd: `tests/tcyr/crossos/net_rw_over_int_max.tcyr` hung past
the cass leg's 90 s. Older than 6.8.0: the test's binary is byte-identical to the one that passed on cass in the gate on
0d4fab880 an hour earlier, and 6.7.20 already lowered the per-send request to 16 MiB for the same WSAENOBUFS.
**Severity:** Medium (a Windows program sending a large buffer gets an error, or waits for ever, where a short count is
legal and every caller takes one; seen only on a box near its commit limit).
**Why filed, not fixed in 6.8.0:** the fix has to be shown on hardware under a controlled memory load, which nothing in the
corpus provides today, and the hang's cause is a hypothesis, not a measurement (below).

## What was measured

cass at the time: 8,016 MB total, 2,530 MB free, 1,866 MB of commit free, a browser holding several GB. The test
allocates one 2 GiB buffer (`alloc(0x80000000)`), which itself takes most of that commit.

- `sock_send(fd, buf, 0x80000000)` on a fresh non-blocking loopback pair (row S1) asks Winsock for 16 MiB
  (`_win_send_chunk`) and answered **Err(10055)** in 7 of 30, 1 of 20 and 1 of 40 runs of the test's binary, run one at a
  time by hand; row S2's `sock_send_all` answered -10055 in the same runs. No run hung (90 runs, each with a 30 s limit).
- In the release gate the same binary hung past 90 s once. The row that hung is not known (the leg keeps no output of a
  timed-out run). The likely one is A1: `async_send` of the 2 GiB buffer is one overlapped `WSASend` of 16 MiB, which
  completes only when Winsock has taken all of it, and the peer never reads. Under wine that row waits for ever and the
  test already skips it there by name.
- Separately, the cass leg turned that one hang into 578 more failures; that was the harness, fixed in 6.8.0 (c1f9db3b4,
  `crossos_runner_rejects_a_silent_binary.sh` row R).

## Acceptance

- A send that Winsock refuses WSAENOBUFS is asked again for less (down to a floor such as 64 KiB) before the error is
  reported, at every Winsock send site: `_net_os_send` (lib/net.cyr), `_asw_relay_write` and the overlapped `WSASend` in
  `_async_send_task` (lib/async_win.cyr).
- A1's row cannot wait for ever: the overlapped send is either bounded so that Winsock takes it whole without a reader,
  or the row's peer drains it — with the hang's actual cause measured first.
- Shown on cass under a controlled load (a helper that commits memory until the commit limit is close, then runs the
  test 200 times): 0 failures and 0 hangs, where the same load reproduces the failure without the fix.
