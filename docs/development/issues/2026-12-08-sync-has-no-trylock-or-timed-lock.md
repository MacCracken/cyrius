# `lib/sync.cyr` has no trylock or timed lock, so a waiter with a deadline has to poll — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): lib/sync.cyr, sync_macos.cyr and sync_windows.cyr define only `mutex_new`, `mutex_lock` and `mutex_unlock`.
**Placement:** 6.7.21 — the net, async and sync repairs (picked at the 6.7.21 open, 2026-12-14, under the user's D1 — two proposals and the roadmap's 25 – 30 repairs; the agent's pick a1; was: unpinned — 6.x-line backlog) — never 7.x.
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
