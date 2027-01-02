# Cyrius Benchmarks

This page says where each kind of figure is, and how to take one.

| You want | Read | Refreshed |
|---|---|---|
| How fast the compiler and the library are **now** | [`BENCHMARKS.md`](../BENCHMARKS.md), the last three runs side by side; every run since 2026-04-05 is in [`bench-history.csv`](../bench-history.csv) | at every release, by `sh scripts/bench-history.sh` |
| What a recorded row means, and which historical rows cannot be compared | [`benchmark-regimes.md`](development/benchmark-regimes.md) | when the way of measuring, or the machine, changes |
| The headline of one release: the time in which cycc compiles itself, its size, and the comparison with the release before | that release's entry in the [`CHANGELOG`](../CHANGELOG.md) | at every release |
| How fast a Cyrius program is beside C, Rust, Zig, Go and Blood | [*Beside other languages*](#beside-other-languages), below | when a release changes the speed of compiled programs |
| The size of the smallest program in Cyrius, C, Rust, Go, Zig and Blood | [`size-comparisons.md`](size-comparisons.md) | Cyrius's rows at every release that moves them |
| The size of the compiler and its tools | [`size-comparisons.md` § *Cyrius self-host context*](size-comparisons.md#cyrius-self-host-context) | at every release |
| How the optimizations of v5.6.x were measured | [`archive/benchmarks.md`](development/archive/benchmarks.md) | never: it is of its time, and so is [the page of v3.4.15](development/archive/2026-04-11-benchmarks.md) |

## Beside other languages

The same four programs in each language: the median of 11 rounds, the programs taking turns on one fast core of an idle Ryzen AI
9 HX PRO 370, on 2027-01-01 (Blood's column on 2026-12-30, the same way; the other languages gave that day's figures again within
4 %). GCC 16.2 `-O2`, rustc 1.100 `opt-level=3`, Zig 0.17.1 `-OReleaseFast -mcpu=baseline`, Go 1.27.5, Blood 0.0.25, and Cyrius
6.8.8 with no switch and as an [optimized build](guides/cyrius-guide.md#an-optimized-build) (`cyrius build --release`). 6.8.9 writes the
same code for the four, so the figures hold for it.

| Program, ms | C | Rust | Zig | Go | Blood | Cyrius `--release` | Cyrius | Cyrius 6.8.7 |
|---|--:|--:|--:|--:|--:|--:|--:|--:|
| Prime sieve to 20 million | 31.1 | 32.0 | 31.2 | 37.1 | 29.0 | **38.8** | 39.3 | 43.7 |
| Collatz below 1 million | 71.8 | 82.3 | 81.9 | 136.5 | 131.8 | **144.1** | 165.8 | 166.6 |
| Recursive Fibonacci of 38 | 28.6 | 64.0 | 65.9 | 114.8 | 111.6 | **112.6** | 114.4 | 114.0 |
| 400 × 400 `f64` matrix product | 9.2 | 9.0 | 14.6 | 15.5 | 6.0 | **26.8** | 35.1 | 38.4 |

- **An optimized build takes 1.2 to 3.9 times as long as C**, a plain one 1.3 to 4.0 times. 6.8.5 took 2.6 to 10 times.
- Rust, Zig and Blood build through LLVM. Go has a compiler of its own, as Cyrius has: the two are level on Fibonacci, and an
  optimized build of Cyrius takes 5 % longer on the sieve, 6 % on Collatz and 1.7 times as long on the matrix product.
- Blood compiles for AVX2 unless told otherwise, the others here for any x86-64. Rust, Go and Blood check array bounds; C, Zig's fast
  build and Cyrius's plain pointers do not.
- What is left of the distance, and when it is worked on: [roadmap.md](development/roadmap.md) § *The line after 6.8.1*, item 10.

The programs, the script that times them, and size, build time, memory and start-up over forty more are vidya's:
[its `BENCHMARKS.md`](https://github.com/MacCracken/vidya/blob/main/BENCHMARKS.md).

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
