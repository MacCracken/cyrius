# `lib/sync.cyr` has no trylock or timed lock, so a waiter with a deadline has to poll — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane netsync, wave 1; commits `53165a4a9` (NS-5) and `6c430d4d4` (NS-10r, comments): the filed repro's `grep -n '^fn mutex' lib/sync.cyr lib/sync_macos.cyr lib/sync_windows.cyr` now lists `mutex_trylock` and `mutex_timedlock` in every arm, so both of the issue's options landed, on every target. `mutex_trylock(m)` answers 1 when it took the lock and 0 when it is held (one CAS). `mutex_timedlock(m, deadline_ns)` answers 1 when taken and 0 when the absolute `clock_now_ns` deadline passed first; a past deadline, INT64_MIN included, is a trylock. The Linux futex, macOS `__ulock` and Windows arms park with the remaining time, and a timed waiter that parked gives up only with the cell at 2, so no wake is lost. Windows' SRWLOCK, which had no timed acquire, is replaced by the same 3-state cell on kernelbase's WaitOnAddress / WakeByAddressSingle (a 1 ms Sleep retry before Windows 8; MUTEX_SIZE stays 8, and a zeroed cell is free). On agnos and cx the cell records the hold and both verbs answer from it at once. A deadline exchange can now block instead of polling. No user decision was needed; the issue was picked at the open under the agent's a1 (D1, 2026-12-14). Rows: tests/tcyr/crossos/sync_mutex_trylock_timedlock.tcyr (T1 – T6; agnos / cx T1, T2, T5; 41/41 on x86_64, qemu-aarch64, wine, cass, ecb, ach and pi), sync_mutex_contended.tcyr (unchanged, green on all four hosts), and sync_mutex_three_state.sh axes 4 and 7. lib/sandhi.cyr is untouched: sandhi drops its ticket poll in its own release. CHANGELOG [6.7.21] § net and sync — `sock_sendto`, the socket-timeout getters, `trylock` and timed locks (lane netsync, wave 1))

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): lib/sync.cyr, sync_macos.cyr and sync_windows.cyr define only `mutex_new`, `mutex_lock` and `mutex_unlock`.
**Placement:** 6.7.21 — the net, async and sync repairs (netsync lane, wave 1, unit N3; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-07, by the review of sandhi 1.14.1's repairs.
**Severity:** Low. No longer a correctness problem in sandhi; the cost is polling.
**Affects:** cyrius ≤ 6.7.18 (`lib/sync*.cyr`).

## Summary

sandhi's `_auto` HTTP request can share a pooled HTTP/2 connection, and waits for it under its `total_ms`. In the
first 1.14.1 build it polled the connection's in-exchange flag and then took the connection's mutex, so a waiter that
lost the mutex to another thread waited out that thread's whole exchange, past its own deadline. sandhi closed that
itself: the flag is an admission ticket taken by compare-and-swap before the mutex (`_h2_conn_admit`,
src/http/h2/dispatch.cyr), so an exchange with a deadline never waits in the mutex behind another one. What is left
is cost: such an exchange polls the ticket every 1 to 4 ms while the connection is busy.

## Reproduction

```sh
grep -n '^fn mutex' lib/sync.cyr lib/sync_macos.cyr lib/sync_windows.cyr   # new / lock / unlock only
```

## Proposed fix

`mutex_trylock(m)` (1 when taken, 0 when held) or `mutex_timedlock(m, deadline_ns)`, on every target. With either, a
deadline exchange blocks instead of polling.

## Consumer-side workaround

sandhi's CAS admission ticket plus a 1–4 ms poll (`_h2_conn_admit`). sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 3.
