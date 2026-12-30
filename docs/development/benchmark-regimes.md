# Benchmark regimes — what the recorded numbers mean, and when they changed

`bench-history.csv` and `BENCHMARKS.md` span several **measurement regimes** and two machines. Rows from
different regimes are not comparable, and in two of the regimes some numbers are no measurements of the
code at all. This file lists the boundaries: read it before you quote or compare a historical row.

## The regimes

| # | Window | What the micro rows mean |
|---|---|---|
| 1 | 2026-04-05 → 2026-04-14 | A pair of clock reads around every iteration. Floor ~400–490 ns (the box still had a usable TSC). Real work below that cannot be seen. |
| 2 | 2026-04-14 → 2026-06-16 | **Not measurements.** The report printed whole microseconds, so every value between 1,000 and 1,999 ns was recorded as exactly `1000`: 2,498 of the window's 3,108 rows. Repaired in v6.2.15. |
| 3 | 2026-06-16 → 2026-08-11 | A pair of clock reads around every iteration again, but the box had lost its TSC to the kernel's clocksource watchdog and read HPET, so the floor rose to ~1,320–1,720 ns. **57 of 79 micro rows sit within 20 % of that floor**: they measure the clock, not the code. |
| 4 | v6.5.19 onward | `bench_run` sizes its own batches, and every path subtracts the **measured** cost of a clock read. Micro rows are the code. Every report prints the floor that it measured. |
| 5 | v6.6.5 onward | Figures per operation are kept in **picoseconds** and rounded half up, the floor is subtracted when a figure is **read** and not for each window, and it is measured again at the first report. Each window decided by its own length whether it may give a `min` / `max`. |
| 6 | v6.6.9 onward | Whether a row has a `min` / `max` is decided for the **row**, by its operation count: every operation is in a window that may give one, and the smallest such window, at the row's mean cost, is at least 100 times the clock's error (one read and one tick). `bench_run` sizes its windows for 4 times that. `min <= avg` holds on every row. |
| 7 | v6.8.0 onward (the run of 2026-12-21) | The same measurement on **another machine**: anshan (Ryzen AI 9 HX PRO 370, TSC, floor ~65 ns), pinned to its fast cores. Everything before it is archaemenid's (Ryzen 7 5800H). No row says which machine it is from. |

Compare a run only with runs of its own regime. The one exception: `avg` did not move between regimes 5 and 6.

## Which rows hold

- **`size/*` rows are clean in every regime.** They are byte counts.
- **`compiler/*` rows are clean through all changes of `lib/bench.cyr`**, for they do not use it: `bench_cmd()` in
  `scripts/bench-history.sh` times them with `date +%s%N`, and the `phase_*` rows come from the compiler's `CYRIUS_PROF`.
  They are times all the same, so regime 7's are not comparable with those before it: the same 6.7.24 took 556 ms on
  archaemenid and 302 ms on anshan.
- **`compiler/phase_gvar` and `compiler/phase_parse` name other work since 6.8.2.** Through 6.8.1 `phase_gvar` was everything
  between the lexer and the top-level statements (the declaration scan, every fn body and the initialisers), and `phase_parse`
  the top-level statements alone. Since 6.8.2 `phase_scan` is the declaration scan, `phase_parse` the fn bodies and the
  top-level statements, and `phase_gvar` the initialisers. Across that boundary compare the sums: `gvar + parse` before,
  `scan + parse + gvar` after. The rows were whole milliseconds before, so `phase_emit` and `phase_write` read 0; they are
  microseconds now, recorded in ns.
- **`instructions/*` rows (since 6.8.7) are counts and belong to no regime.** `instructions/<loop>_<target>` is what one of the
  eight loops of `benches/loops.cyr` runs on x86_64, aarch64, riscv64 or cx, counted under qemu-user (cxvm for cx) by
  `benches/loop_instructions.sh`: exact, and the same on every box and under any load. `tests/data/loop_instructions.txt` holds
  them. The `loop/*` rows time the same loops through `lib/bench.cyr`, and move by up to a factor of two with a loop's place in
  its 64-byte line: judge a change by the counts.
- **Rows of regime 3 at the floor (57 of 79) cannot be repaired.** The floor's own noise from run to run is ±50 ns and the true
  work is 0.4–5 ns. `float/f64_from` recorded 1,327 ns on 2026-08-11 and 4 ns on the next day.
- **Rows of regime 3 above the floor (22 of 79)** can: subtract about 1,420 ns. That is 0.6 % of `keccak/shake256/4KB`
  (254,019 ns) and 40 % of `vec/push_100` (3,566 → about 2,146; the next day's row reads 2,110).
- **Rows of regime 2 that read `1000`**: discard them.

## What moved at each step

None of these steps is a change of the code's speed. Do not bisect one, and do not count one as a gain.

**3 → 4.** Micro rows drop by one to three orders of magnitude: the instrument is gone from them. Two rows of the last run of
regime 3 (`cd50baa4`) and the first of regime 4 (`664c3721`), a day apart on one box:

| row | regime 3 | regime 4 |
|---|--:|--:|
| `freelist/alloc_free_64` | 1,426 ns | 20 ns |
| `freelist/calloc_64` | 1,453 ns | 106 ns |

**4 → 5.** Regime 4 subtracted the *mean* cost of a clock read from each window and then reported the *minimum*, which read low by
the clock's own spread and reached 0 for real work.

- `min` and `max` of rows with short windows change the most. A row whose windows cannot show them reports the **mean** for both,
  and `bench_min_resolved(b)` is 0 then.
- `avg` moves by up to a nanosecond, and slightly down where windows used to be cut off at 0.
- Windows has a real clock (QueryPerformanceCounter; it was GetTickCount64, in steps of 15 ms), so cass's rows are measurements
  from here on. macOS arm64 reads one with a finer step.

**5 → 6.** Regime 5 let a window give a `min` / `max` when its own length passed the bar. In a row of short windows only the
disturbed ones did, so `min` was printed above `avg`.

- `avg` does not move.
- Rows whose windows are under the bar print `min = max = avg`. A row whose windows straddle it resolves as a whole or not at all,
  and then its `min` moves down.
- `bench_run` uses fewer and longer windows. A short row (about `n × per_op` under twice the bar) prints `min = max = avg`.
- The second line of a report, `[per op in ps: ...]`, says how many windows count: `E of W windows eligible`.

**6 → 7.** All times move with the machine.

⛔ **A row can still read 0, and that speaks of the instrument.** When all windows of a row together are no longer than the clock
reads around them, the mean, the `min` and the `max` are 0: an operation at or under one clock read, such as
`bench_run(noop, 16)`. `bench_sub_floor(b)` is 1 exactly there, and the report says `SUB-FLOOR`. Raise `n`, or time a batch.

## Why the cost of a clock read is measured and not written down

| host | clock path | cost of one read |
|---|---|---|
| anshan (x86_64 Linux, `tsc`) | raw `syscall(228)` | ~65 ns (the vDSO: 20 ns) |
| archaemenid (x86_64 Linux, `hpet`) | raw `syscall(228)` | ~1,320–1,720 ns (the vDSO: the same) |
| pi (aarch64 Linux) | raw `syscall(228)` | ~3,550 ns (the vDSO: 55 ns) |
| ecb (macOS arm64) | libSystem `clock_gettime_nsec_np` | ~15–32 ns |
| ach (macOS x86_64) | libSystem `clock_gettime_nsec_np` | ~64–68 ns |

So `lib/bench.cyr` measures it: `bench_clock_overhead_ns()`.

⚠ **It can also move between two boots of one machine.** Whether the kernel drops the TSC (`Marking TSC unstable due to clocksource
watchdog`) is decided at each boot, and `bench-history.csv` has no column for the clocksource. That is regime 1 against regime 3
on a machine whose hardware never changed. `cat /sys/devices/system/clocksource/clocksource0/current_clocksource` says what a
box reads now.

**The vDSO.** cyrius reads the clock with a system call where libc goes through the vDSO. The vDSO is about 64 times faster on pi
and 3 times on anshan, and gives nothing where the clocksource is `hpet`, for it has to make the same call there. A binding is not
scheduled; measure on more than one machine before you build it.
