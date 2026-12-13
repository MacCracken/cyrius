# `clock_epoch_secs` reads `CLOCK_REALTIME` for a whole-second answer; `CLOCK_REALTIME_COARSE` gives the same second without the clocksource read — open

**Status:** 🟡 **OPEN** — read against cyrius 6.7.18 (`lib/chrono.cyr`), 2026-12-06.
**Placement:** 6.7.22 — the stdlib pass, phase P3: print and walk syscalls, chrono (placed at the 6.7.20 open, 2026-12-12, under the user's D5: the stdlib pass runs before the v6.7.x closeout; was: unpinned — 6.x-line backlog. The user places it.) — never 7.x.
**Filed:** 2026-12-06, from yukti's 2.4.1 P(-1) audit (finding I084).
**Severity:** Low (performance). Nothing is wrong. Each call costs about a
microsecond and a half more than its answer needs.
**Affects:** cyrius 6.7.18. `lib/chrono.cyr` `clock_epoch_secs`, the Linux arm
(`#ifndef CYRIUS_TARGET_MACOS` / `#ifndef CYRIUS_TARGET_WIN`).

## Summary

`clock_epoch_secs` returns whole seconds since the epoch. On Linux it reads
`CLOCK_REALTIME`, which pays a full clocksource read. On an HPET host that is
about 1.3 µs: 1.315 µs per call in
`archived/2026-08-11-lib-bench-documents-clock-gettime-at-120ns-it-is-1300ns.md`.

`CLOCK_REALTIME_COARSE` (clock id 5 on x86_64 and aarch64) returns the
tick-cached wall time. Its resolution is a scheduler tick, a few
milliseconds, and the vDSO serves it without touching the clocksource. Whole
seconds can never tell the two apart, except within one tick of a second
boundary, where any two reads can differ anyway.

## Who pays

yukti stamps every hotplug `DeviceEvent` with `clock_epoch_secs()`, and the
2.4.1 audit measured that read at about 88% of `device_event/create` (1.35 µs
on an HPET host). yukti cannot work around this locally. The stdlib's
`clock_epoch_secs` is the only epoch-seconds API, and first-party consumers
may not issue a raw `syscall()` to pick another clock id.

## Proposed fix

Read `CLOCK_REALTIME_COARSE` in the Linux arm only:
- leave `clock_now_ns` / `clock_epoch_ns` (sub-second callers) on
  `CLOCK_REALTIME`;
- leave the Darwin, Windows and agnos arms unchanged.

A named constant (`CLOCK_REALTIME_COARSE = 5`) would let consumers that want
coarse time for their own reasons ask for it too.

## Consumer side

yukti `docs/audit/2026-12-06-audit.md` I084.
