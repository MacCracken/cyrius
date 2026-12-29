# Benchmark regimes — what the recorded numbers mean, and when they changed

`bench-history.csv` and `BENCHMARKS.md` span more than one **measurement regime**. Rows
from different regimes are not comparable, and two of the regimes contain numbers that
are not measurements of the code at all. This file is the ledger of those boundaries;
read it before quoting or diffing a historical row.

Created v6.5.19, from the agnosai filing
`2026-08-11-lib-bench-documents-clock-gettime-at-120ns-it-is-1300ns.md`.

## The regimes

| # | Window | What the micro rows mean |
|---|---|---|
| 1 | 2026-04-05 → 2026-04-14 | Per-iteration clock pair. Floor ~400–490 ns (this box still had a usable TSC). Real work below that is invisible. |
| 2 | 2026-04-14 → 2026-06-16 | **Fabricated.** `_fmt_time`'s `us` branch printed integer microseconds, so every value between 1,000 and 1,999 ns was recorded as exactly `1000`. 2,504 rows — 11 % of the 22,173 in the file — carry the literal value 1000. Fixed at v6.2.15 (PF-01). |
| 3 | 2026-06-16 → 2026-08-11 | Per-iteration clock pair again, but the box lost its TSC to the clocksource watchdog and fell back to HPET, so the floor rose to ~1,320–1,720 ns. **57 of 79 micro rows sit within 20 % of that floor**: they are measurements of the clock, not of the code. |
| 4 | v6.5.19 onward | `bench_run` sizes its own batches and every path subtracts the **measured** timer floor. Micro rows are the code. Every report prints the floor it measured. |
| 5 | v6.6.5 onward | Per-op figures are kept in **picoseconds** and rounded half up, the floor is netted at **read time** rather than per window, a window claims a `min`/`max` only if the clock's error is ≤1 % of it, and the floor is **re-measured** at the first report. `min=0ns` for real work is gone; so is the per-window clamp that biased means upward. |
| 6 | v6.6.9 onward | Whether a row reports a `min`/`max` is decided for the **row**, by op count: every op must be in an eligible window, and the smallest eligible window per clock pair, at the row's mean cost, must clear 100 × the clock error. No window is admitted on its own duration any more; `bench_run` sizes for 4× the bar, books its pilot and growth chunks together with the sized chunk after them, and absorbs its tail. **Averages are unchanged**; min/max move, and `min <= avg` now holds on every row. |

## What is and is not salvageable

- **Floor-pinned rows (regime 3, 57 of 79)** — **not** salvageable. The floor's own
  run-to-run noise is ±50 ns while the true work is 0.4–5 ns, so the signal-to-noise
  ratio is about 0.1. No arithmetic recovers a number that was never in the data.
  Example: `float/f64_from` recorded 1,327 ns and measures ~1 ns.
- **Above-floor rows (regime 3, 22 of 79)** — salvageable by subtracting ~1,420 ns.
  The correction is 0.6 % for `keccak/shake256/4KB` (254,019 ns) and 40 % for
  `vec/push_100` (3,566 → ~2,146).
- **Regime 2's clamped rows** — discard. `1000` there is a formatting artefact.
- **`compiler/*` and `size/*` rows — CLEAN in every regime.** `compiler/*` rows are timed
  by `date +%s%N` inside `bench_cmd()` (`scripts/bench-history.sh`; the `phase_*` rows by
  the compiler's `CYRIUS_PROF`), and `size/*` rows are byte counts (`size/cycc_bytes`,
  `size/cycc_text_bytes` — `BENCHMARKS.md` prints them in bytes since 6.7.11); neither touches
  `lib/bench.cyr`. **The release-gate headline (`self_compile` ms, `cycc` size) is
  unaffected by any of this** — the growth-tax series is intact.
- **`instructions/*` rows (since 6.8.7) are counts and belong to no regime.** `instructions/<loop>_<target>` is what
  one of the eight loops of `benches/loops.cyr` runs on x86_64, aarch64, riscv64 or cx, counted under qemu-user
  (cxvm for cx) by `benches/loop_instructions.sh`: exact, the same on every box and under any load.
  `tests/data/loop_instructions.txt` holds them. The `loop/*` rows time the same loops through `lib/bench.cyr`, and
  move by up to a factor of two with a loop's place in its 64-byte line: judge a change by the counts.
- **`compiler/phase_gvar` and `compiler/phase_parse` name other work since 6.8.2.** Through 6.8.1
  `phase_gvar` was everything between the lexer and the top-level statements: the declaration scan,
  every fn body and the initialisers. `phase_parse` was the top-level statements alone, about 1 ms
  of a self-compile. Since 6.8.2 `phase_scan` (new) is the declaration scan, `phase_parse` is the
  fn bodies and the top-level statements, and `phase_gvar` is the initialisers. Across that boundary
  compare the sums: `gvar + parse` before, `scan + parse + gvar` after. The other phases are the same
  work. The rows were whole milliseconds before, so `phase_emit` and `phase_write` read 0; they are
  microseconds now, recorded in ns. The CSV's old rows are kept as they were written.

## The regime-3 → regime-4 step is expected and is not a regression

The first v6.5.19 run shows micro rows dropping by one to three orders of magnitude.
That is the instrument being removed, not the code getting faster. Measured examples,
same commit, same box:

| row | regime 3 | regime 4 |
|---|---|---|
| `freelist/alloc_free_64` | `1us` (floor) | 46 ns |
| `freelist/alloc_free_1KB` | `1us` (floor) | 47 ns |
| `freelist/calloc_64` | `1us` (floor) | 251 ns |
| a bare no-op through `bench_run` | 2,302 ns | 8 ns |

Do **not** bisect this step, and do not treat the first regime-4 delta column as a
perf win. Compare regime-4 runs only against other regime-4 runs.

## The regime-4 → regime-5 step, and why regime 4's minima were not trustworthy

Regime 4 removed the instrument from the AVERAGE and left it in the MINIMUM. The floor it
subtracted is the **mean** cost of one clock read; the minimum over windows of
`op + c_i − mean(c)` is `op − (mean(c) − min(c_i))`, so a reported min read low by the
clock's own window-to-window spread and reached **0** as soon as that spread reached the
op. Filed from mabda on 2026-09-16 (`uniform_buffer_write: 2.825us avg (min=0ns ...)`);
`benches/bench_tagged.bcyr` and `benches/bench_float.bcyr` in this tree were printing
`min=0ns` on 5 of 14 rows at the same time, and 4 ns rows printed `max=27–60 ns` because
`bench_run`'s 16-op pilot chunk fed the extremes too.

⛔ **Subtracting the minimum read cost instead does not fix it.** Re-netting the same raw
windows by the smallest EMPTY window read 70 / 0 / 0 ns against a true ~280: on an hpet
box the minimum raw `getpid` window (907 ns) came out EQUAL to the minimum empty window
(907 ns). An empty window is not a lower bound on the clock cost inside a window that does
work.

What moves between regime 4 and regime 5:

- **Minima and maxima on short-window rows change the most.** Any row whose windows are
  shorter than 100 × (floor + tick) now reports the MEAN for min and max, and
  `bench_min_resolved(b)` says so. A row that used to read 0 now reads the mean.
- **Averages move by up to a nanosecond**, from half-up rounding of the picosecond value,
  and move slightly DOWN on rows whose windows used to clamp at 0 (the clamp only ever
  biased a mean upward).
- **Micro rows on coarse-clock hosts change a lot.** Window sizing now uses floor **plus
  tick**; on Windows the floor calibrates to 0, so floor-only sizing sized for nothing.
- **Windows gains a real clock.** `now_ns` moved from GetTickCount64 (15 ms steps) to
  QueryPerformanceCounter, so cass rows are measurements for the first time.
- **macOS arm64 gains resolution.** The Darwin clock id moved 6 → 4; id 6 is
  `gettimeofday - boottime` with microsecond resolution, which was the 1,000 ns tick
  measured on ecb.
- **`compiler/*` and `size/*` rows are unaffected**, as in every regime — they never touch
  `lib/bench.cyr`.

⛔ **Regime 5 still reports 0 in one case, and it is a statement about the instrument.**
When a row's windows do not in total outlast the clock reads that bracketed them
(`raw_total <= windows × floor`), the netted total clamps at 0 and the mean, min and max
go to 0 with it. That is an op at or under one clock read — `bench_run(noop, 16)` did it
in 69–317 of 500 reps on the box this was measured on, and `bench_run(noop, 100)` in 55.
`bench_sub_floor(b)` is 1 exactly there and the supplementary line says `SUB-FLOOR`. Real
work above the floor does not do it (`getpid` at n=16/n=100 and a 50-iteration loop at
n=16/100/1000 were 0/500). The first draft of these notes said min was "never 0 for real
work"; that is retracted — reporting the raw mean in that case would report the CLOCK as
the op, which is the regime-3 → regime-4 inflation all over again. Raise `n` or batch.

Compare regime-5 runs only against other regime-5 runs. Do not bisect the step.

## The regime-5 → regime-6 step: regime 5's minima were taken over the slow windows

Regime 5 let each window claim a min/max only if its OWN net cleared 100 × (floor + tick).
On a row whose typical window sits under that bar, the only windows that cross it are the
ones an interrupt, a page fault or a rehash landed in — so the extremes were the extremes of
the PERTURBED windows, and `min` printed **above** `avg`. Filed from hisab on 2026-09-21
(`vec3_add: 16ns avg (min=39ns max=43ns)`): 24 of 320 rows of its suite, every one a sub-40 ns
op on a fixed 2,000-op batch whose window sat at 30–60 µs against a 68 µs bar. `bench_run`
was exposed one notch weaker: it sized each chunk to land exactly ON the bar, so a chunk that
ran faster than its predecessor fell under and was dropped.

What moves between regime 5 and regime 6:

- **`avg` does not move.** The total and the iteration count are booked exactly as before.
- **Rows whose windows sit under the bar now print `min = max = avg`** and
  `bench_min_resolved(b)` is 0. In regime 5 some of them printed a `min` above the mean.
- **Rows whose windows straddle the bar** now resolve or not as a whole, and when they do,
  `min` comes from every window rather than from the slower ones — it moves DOWN.
- **`bench_run` rows** are sized for 4× the bar per clock pair, so each chunk is 4× longer
  and a row spends fewer windows; the tail is absorbed, and the 16-op pilot and
  geometric-growth chunks are booked together with the first sized chunk rather than as
  windows of their own. A short row — about `n × per_op` under twice the bar — now prints
  `min = max = avg` where regime 5 could print a min above the mean: the pilot's clock error
  is ~err/n per op, which at `n = 200` of a 2 µs op on the hpet box inverted 139 rows in 200
  under the first cut of this fix.
- **The supplementary `[per op in ps: ...]` line** now also says `E of W windows eligible`.
- **`compiler/*` and `size/*` rows are unaffected**, as in every regime.

Regime-6 `min`/`max` are comparable only with other regime-6 runs; `avg` is comparable across
the 5 → 6 step.

## Why a single timer constant cannot be written down

One clock read, measured on the dev box and three of the release gate's hosts:

| host | clock path | cost |
|---|---|---|
| dev box (x86_64 Linux, `hpet`) | raw `syscall(228)` | ~1,320–1,720 ns |
| pi (aarch64 Linux) | raw `syscall(228)` | ~3,550 ns (its vDSO: 55 ns) |
| ecb (macOS arm64) | libSystem `clock_gettime_nsec_np` | ~15–32 ns |
| ach (macOS x86_64) | libSystem `clock_gettime_nsec_np` | ~64–68 ns |

A 230× spread. The filing asked for the constant to be corrected to ~1,320 ns; that
value would have been wrong on three of the four hosts, and **about 40–90× too high** on ecb
(the documented ~120 ns it replaced was already 4–8× too high there).
So `lib/bench.cyr` measures it instead — `bench_clock_overhead_ns()`.

⚠ **It also moves between reboots of the same machine.** The TSC-watchdog trip
(`Marking TSC unstable due to clocksource watchdog`) is per-boot and
non-deterministic, and `bench-history.csv` records no clocksource column, so a ~3×
floor shift can appear in the series with nothing in the file explaining it. That is
regime 1 → regime 3 on one machine that never changed hardware.

## The vDSO question

The filing attributed the 11× to cyrius issuing a raw syscall where libc uses the
vDSO. **Not on this host.** libc's vDSO `clock_gettime` measured 2,456 ns against the
raw syscall's 2,277 ns in the same paired run — no benefit, because HPET has no
userspace fast path and Linux's vDSO falls back to the syscall for it. A bare
`syscall(getpid)` is 776 ns, so kernel entry is about a third of the cost and the HPET
read is the rest.

A vDSO binding is still worth having: it is a genuine ~64× win on pi and on any
x86 box with a usable TSC. It is simply a **no-op on this dev box** while `hpet` is
the selected clocksource, so it cannot be justified from this box's numbers alone.
Not scheduled here; recorded so the next person measures before building it.
