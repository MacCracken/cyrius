# `clock_epoch_secs` reads `CLOCK_REALTIME` for a whole-second answer; `CLOCK_REALTIME_COARSE` gives the same second without the clocksource read — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane sys, wave 1; commit `8d07345f5`. `clock_epoch_secs`'s Linux arm reads `CLOCK_REALTIME_COARSE` (5, a new `chrono` constant): 1687 -> 536 ns a call on an x86_64 HPET host, 1092 -> 1051 on pi. `clock_epoch_ns` and the macOS, Windows and agnos arms are unchanged, as filed. An agent default, not the user's decision: for up to one tick after a second begins it can be one below `clock_epoch_ns() / 1000000000`. cx takes the Linux arm but keeps `CLOCK_REALTIME`: cxvm served every id but 0 from the monotonic clock, so the filed fix there read the host's uptime as the epoch. cxvm serves ids 5, 8 and 11 as wall time now. Rows: tests/tcyr/crossos/chrono_datetime.tcyr and tests/gates/platform/clock_epoch_secs_coarse.sh, which reads the ids the kernel sees (four mutations, each RED). CHANGELOG [6.7.22] § Clocks, the at-family, the set-id start and RFC 3339, SY-2)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — read against cyrius 6.7.18 (`lib/chrono.cyr`), 2026-12-06.
**Placement:** 6.7.22 — clocks, syscall wrappers, start-up, RFC 3339 (picked at the open, 2026-12-18; wave 1, lane sys, unit S1) — never 7.x.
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
