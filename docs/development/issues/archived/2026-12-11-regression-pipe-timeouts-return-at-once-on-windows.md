# lib/regression.cyr on Windows: `regression_pipe_read_all` / `regression_pipe_write_all` with a timeout return at once — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane rt, wave 1; commits `fe4cc8c33`, `8a67062a0`, `31350ac81`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § Runtime — regression pipes on Windows, the agnos arena, fdlopen warnings, acquire loads, f64_parse exponents)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — met on the 6.7.19 iotls lane (unit L3, building io_rw_over_int_max.tcyr for PE), 2026-12-11.
Older than 6.7.19.
**Placement:** 6.7.20 — repair release 2 (rt lane, wave 1, unit R1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Decision (user, 2026-12-12, at the 6.7.20 open):** D8 — Refuse by name.
**Discovered:** 2026-12-11, by the 6.7.19 iotls lane (L3's "Blocked" line).
**Severity:** Low. No in-tree caller is affected: the module's child-spawning verbs never run on Windows (no fork). A
program that calls the two pumps itself on Windows with `timeout_ms > 0` gets 0 bytes moved, silently.

## Reproduction

Any PE build that includes `lib/regression.cyr` prints four `syscall 7 ... is not routed on CYRIUS_TARGET_WIN=1`
warnings (`lib/regression.cyr` `_regression_poll_fd`, and the sleeps at :651 and :776):

```sh
cat tests/tcyr/crossos/regression_capture_exclusive.tcyr | build/cycc_win_cross > /dev/null
```

`_regression_poll_fd` (poll(2), syscall 7) answers -38 (ENOSYS) on Windows, which both pumps read as "no progress":
`regression_pipe_read_all(fd, buf, cap, 1000)` returns 0 with bytes waiting in the pipe, and
`regression_pipe_write_all(fd, buf, n, 1000)` returns 0 without writing.

## What a fix needs

- **Reads:** Windows anonymous pipes have no poll. `PeekNamedPipe` (kernel32) answers "bytes available" and works on
  anonymous pipes; it is not routed in the PE backend today, so the fix is a reroute (or a `#pe_import` arm in
  lib/regression.cyr) plus the seed-derive gate if src/ changes. A wait is then a bounded loop of peek + sleep.
- **Writes:** Windows has no primitive for "room in an anonymous pipe". Either the timeout is unbounded on Windows
  (a blocking write, documented), or the write is refused by name when `timeout_ms > 0` — the user decides which.
- The two `syscall(7, 0, 0, 10)` sleeps at :651 / :776 want the PE sleep route (`Sleep`), whichever way the above goes.

## Acceptance

A PE build of lib/regression.cyr prints no unrouted-syscall warning; a tests/tcyr/crossos/ row (wine and cass) drains
a pipe holding bytes with `timeout_ms > 0` and gets them, and the write side behaves as decided.
