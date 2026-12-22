# On Windows a socket send fails WSAENOBUFS, or an overlapped one may never complete, when the box is low on memory — RESOLVED

> ✅ **RESOLVED in v6.8.0** (the integration, commit `04b4ce540`, moved from 6.8.1 the same day — the agent's default, the user's to turn: it turned two of three release-gate runs RED on cass). A Winsock send Windows refuses WSAENOBUFS is asked again for half, down to 64 KiB: `_win_send_nobufs` (lib/syscalls_windows.cyr) for `_net_os_send`, `_asw_relay_write` and `_tn_os_write`, and `_async_send_task`'s overlapped `WSASend` reissued the same way. `net_rw_over_int_max.tcyr`'s A1 gives its overlapped send a peer that drains from a thread, on Windows and under wine. **Measured on cass**, the old and the fixed binary alternately at cass's own load (~1.9 GB commit free): the old failed S1 / S2 WSAENOBUFS in 13 of 30 runs, the fixed in 0 of 30, neither hung; with the fixed lib the 31 other cross-host tests on the changed send paths pass there. ⚠ The Acceptance's controlled-load run (a helper taking cass to its commit limit, 200 runs) was NOT run: cass is the user's desktop, and that load can fail the applications open on it. Rows: tests/gates/platform/win_send_chunk_bound.sh (the helper's calls counted apart from the raw sends; axis 1b requires both retry loops — each removed reads RED; a blinded raw-send rule reads RED; the wine floor for this test 27 -> 32) and tests/tcyr/crossos/net_rw_over_int_max.tcyr, 32 / 32 on cass. The cass leg's hang cascade and its per-test limit were fixed beside it (`c1f9db3b4`, `f768c8a0a`). CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-21 on cass (Windows, 8 GB), with 6.8.0's integration tree (a20256ecd);
fixed in 6.8.0 (below), archived at its close.
**Placement:** 6.8.0 — moved from 6.8.1 by the integration the same day (the agent's default; the user's to turn): it
turned two of three release-gate runs RED on cass, so the release could not tag around it, and the fix packed small.
Filed at 6.8.1 first because its fix was thought to need a controlled memory load on cass.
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
  ⚠ Not run as written (6.8.0): cass is the user's desktop, with their applications open, and a helper that takes it to
  its commit limit can fail those. The evidence instead: the old and the fixed binary run alternately on cass at its
  own load (~1.9 GB commit free), 30 pairs — the old failed S1 / S2 WSAENOBUFS in 13, the fixed in 0, and neither hung.

## The fix (6.8.0)

- `_win_send_nobufs` (lib/syscalls_windows.cyr): one send of at most `_win_send_chunk(len)`, asked again for half while
  Windows answers WSAENOBUFS, down to 64 KiB; `_net_os_send`, `_asw_relay_write` and `_tn_os_write` send through it, and
  `_async_send_task` reissues its overlapped `WSASend` the same way. A short count is legal for every caller.
- `net_rw_over_int_max.tcyr`'s A1 gives the overlapped send a peer that drains it from a thread, on Windows and under
  wine (it was skipped by name there), so the row is about the request's length, not how much Windows buffers.
- `win_send_chunk_bound.sh` counts the helper's calls apart from the raw sends (a blinded raw-send rule reads RED) and
  axis 1b requires both retry loops (each removed: RED); its wine floor for this test is 32.
- On cass with the fixed lib: this test 32 / 32 and the 31 other cross-host tests on the changed send paths (async
  relay, http, tls_native, ws, net) all pass.
