# lib/async has no park with a deadline: a task parked on a quiet socket is never woken — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `async_wait_fd` / `async_wait_writable` take no time; with no ready task the epoll reactor polls with -1 (lib/async.cyr:217, `_async_poll(rt, 0 - 1)`); on Windows `async_wait_fd` (lib/async_win.cyr:274) does not park.
**Placement:** 6.7.21 — the net, async and sync repairs (picked at the 6.7.21 open, 2026-12-14, under the user's D1 — two proposals and the roadmap's 25 – 30 repairs; the agent's pick a1; was: unpinned — 6.x-line backlog) — never 7.x.
**Discovered:** 2026-12-08, by sandhi 1.14.6's work on its audit finding S2-06 (`run_async` cooperative I/O).
**Severity:** Medium. A cooperative server cannot give each connection its own idle and request timers, so one slow client holds the loop.
**Affects:** cyrius ≤ 6.7.18 (`lib/async*.cyr`).

## Summary

`async_wait_fd(rt, fd)` and `async_wait_writable(rt, fd)` park the running task until `fd` is ready, with no
deadline: when no task is ready the epoll reactor waits on its set without limit, and the kqueue one with a null
timeout. A task parked on a socket whose peer goes quiet is never woken. What the runtime offers around that does not
give one task a timer that moves:

- `async_with_timeout(rt, handle, ms)` bounds a task from outside, but retires it at the deadline, and each call
  spawns a sentinel task and its context from the runtime's allocator. An inactivity timer re-armed whenever bytes
  arrive costs a call per re-arm, so a peer that trickles bytes adds tasks to a runtime that frees nothing before
  `async_run` returns.
- `async_interval` can tick the reactor, but its task ends only on a tick after its token is set, so a runtime holding
  one finishes up to a period late; retiring it instead leaves its timerfd open (Linux).
- On Windows (IOCP) and agnos `async_wait_fd` is a no-op, so a task cannot park on a socket there at all.

sandhi's `sandhi_server_run_async` therefore reads and writes with blocking calls inside a batch: each connection's
budget starts at accept, so a batch of slow clients costs about one `request_ms`, but one slow client still holds the
loop for up to `request_ms`.

## Reproduction

```sh
grep -n '^fn async_wait_fd\|^fn async_wait_writable' lib/async.cyr   # (rt, fd): no time argument
sed -n 215,218p lib/async.cyr                                         # _async_poll(rt, 0 - 1): wait without limit
```

## Proposed fix

A park that takes a deadline, `async_wait_fd_ms(rt, fd, ms)` and `async_wait_writable_ms(rt, fd, ms)` (or a deadline
on the running task that the next park honours), on the epoll and kqueue reactors: the reactor waits no longer than
the soonest parked deadline and wakes that task at it, deregistering its fd, and the woken task can tell which fired
(a return code, or `async_timed_out(rt)`). On Windows, the same bound on an overlapped receive and send; agnos can keep
blocking. sandhi then parks each connection's request read, its refusals and their drain with the connection's own
`idle_ms` and `request_ms`.

## Consumer-side workaround

Blocking reads inside a batch, each budgeted from accept (sandhi 1.14.1). sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 13.
