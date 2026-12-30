# Cyrius Benchmarks

This page says where each kind of figure is, and how to take one.

| You want | Read | Refreshed |
|---|---|---|
| How fast the compiler and the library are **now** | [`BENCHMARKS.md`](../BENCHMARKS.md), the last three runs side by side; every run since 2026-04-05 is in [`bench-history.csv`](../bench-history.csv) | at every release, by `sh scripts/bench-history.sh` |
| What a recorded row means, and which historical rows cannot be compared | [`benchmark-regimes.md`](development/benchmark-regimes.md) | when the way of measuring, or the machine, changes |
| The headline of one release: the time in which cycc compiles itself, its size, and the comparison with the release before | that release's entry in the [`CHANGELOG`](../CHANGELOG.md) | at every release |
| The size of the smallest program in Cyrius, C, Rust, Go, Zig and Blood | [`size-comparisons.md`](size-comparisons.md) | Cyrius's rows at every release that moves them |
| The size of the compiler and its tools | [`size-comparisons.md` § *Cyrius self-host context*](size-comparisons.md#cyrius-self-host-context) | at every release |
| How the optimizations of v5.6.x were measured | [`archive/benchmarks.md`](development/archive/benchmarks.md) | never: it is of its time, and so is [the page of v3.4.15](development/archive/2026-04-11-benchmarks.md) |

## The suite

`scripts/bench-history.sh` runs the suite, adds a row for each benchmark to `bench-history.csv` (time, commit, branch, name,
value) and writes `BENCHMARKS.md` from it. Nobody edits either by hand. The `Delta` column is the last of the three runs against
the first.

```sh
sh scripts/bench-history.sh            # everything: the library, the data structures, the compiler and its tools (~20 s)
sh scripts/bench-history.sh --tier1    # strings, the allocator and vec only (~1 s)
sh scripts/bench-history.sh --tier2    # and the other library benches
sh scripts/bench-history.sh --report   # BENCHMARKS.md from the CSV: nothing is run, no row is added
```

Rows named `size/*` are bytes. Rows named `instructions/<loop>_<target>` are counts: what eight hot loops (`benches/loops.cyr`)
run on x86_64, aarch64, riscv64 and cx, exact and the same on every box (`sh benches/loop_instructions.sh`). Every other row is
a time.

It is run at **every release**, before `version-bump.sh`: step 5 of `scripts/release-gate.sh` runs it, and the self-compile time
and the size of cycc go into the release's CHANGELOG entry. A slow result does not turn the gate red, but it has to be recorded:
once the compiler had become 65 % slower over a whole minor before anybody looked.

## Reading a run

⚠ **One run is not a figure.** Three runs of the same binary have read 649, 670 and 701 ms, and a box at load 8 read 1,768 ms
where a quiet one reads about 1,300. Take the runs on a quiet box and pinned to one kind of core, state the spread, and compare
two releases on the same machine, in turns, on the same input: `cyrius run programs/dev/ab.cyr <old> <new>` does that. The row
of the history is not that comparison.

A compiler that grows gets slower: take a small step as the price of what the release added, and look for a cause only when one
change stands out.
