# No stable sort: `vec_sort_by` (introsort) reorders equal keys, and ports must carry their own merge sort — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane heap, wave 1; commit `9b4b3f3c9`, with the documentation review fixes `d5f519fe4` and `cf583b900`. Picked at the open (a1). The user's D2 (2026-12-14) carries the issue's `cmp(ctx, a, b)` shape with the binary heap; the issue needed no user decision of its own. The new opt-in `lib/sort.cyr` gives everything the filing asks for. `vec_sort_stable_by(v, cmp)` / `vec_sort_stable_by_a(a, v, cmp)` keep `vec_sort_by`'s `cmp(a, b)` (pravash). The slice form `sort_stable_words(ptr, n, tmp, cmp, ctx)` takes a caller scratch of n words (pravash, pramana, bodh). The stride-record form `sort_stable_sized(ptr, n, esize, tmp, cmp, ctx)` passes `cmp` pointers (sharira). `f64_sort_stable(ptr, n, tmp)` sorts in IEEE totalOrder with no comparator call (pramana). bhava's fixed comparison order is now the contract, stated as fixed across releases: a bottom-up merge, the right head taken only when `cmp(r, l) < 0`, no pre-scan, no cutoff. So `[1.0, NaN, 2.0]` descending by `partial_cmp` gives `[2.0, 1.0, NaN]`, and any comparator gives a permutation with no fault. The filed repro, switched to `vec_sort_stable_by` as its own header asks, prints `adjacent equal-key pairs out of input order: 0` and exits 0. Verbatim it still calls `vec_sort_by`, which is unchanged introsort and now documented not stable, and still prints 125 and exits 1. The vec forms' scratch is freed through a freeing Allocator; on the default bump allocator it stays until `alloc_reset` (documented). Pinned by `tests/tcyr/stdlib/sort_stable.tcyr` (112 asserts: the switched repro, bhava's two pins on three forms, 800 arrays hashed against a model of the contract, totalOrder over NaN payloads and ±0, the refusals, any comparator a permutation), by `tests/tcyr/crossos/sort_stable_order.tcyr` (11) on every host, and by `fuzz/sort_stable.fcyr`. CHANGELOG [6.7.21] § `lib/heap.cyr` — the binary-heap proposal (D2), and a stable sort)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** (feature request) — verified on cyrius 6.7.18 (x86_64), 2026-11-11.
**Placement:** 6.7.21 — with the binary-heap proposal (heap lane, wave 1, unit H2; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-11-11, by pravash's Rust → Cyrius port (M0 step 9, probe 5). impetus asked for the same at its M0
(its port plan §8, "Collections", not filed; its solvers sort on a total key instead).
**Reporter:** pravash 2.0.0 port (conversion ledger L9; `pravash/docs/development/pravash-port-plan.md` §8).
**Severity:** **Medium.** Deterministic simulations need a reproducible order among equal keys, so each port carries
its own merge sort.

## Summary

`vec_sort_by` is introsort, so elements with equal keys come out in an order that depends on the algorithm, not on
the input order. For a simulation that sorts particles by a spatial key (a Morton code: every particle in one cell
shares it), the order among equals decides the order of every later sum, and so the bits. A stable sort makes that
order the input order, which anyone can reproduce.

pravash's oracle uses Rust's `sort_unstable_by_key` (ipnsort). Its probe 5 found that ipnsort's tie order differs from
the stable order at 75–94% of positions on tie-heavy inputs, and that no reasonable port reproduces ipnsort. So
pravash sorts stably on (key, input index), a documented divergence (its ADR 0002 #3), and needs a stable sort to do
it.

## Reproduction

[`repros/2026-11-11-no-stable-sort.cyr`](../repros/2026-11-11-no-stable-sort.cyr), from the repo root:

```sh
cyrius build docs/development/issues/repros/2026-11-11-no-stable-sort.cyr /tmp/stable
/tmp/stable; echo "exit=$?"
# adjacent equal-key pairs out of input order: 125     (256 elements, 8 keys)
# exit=1
```

`vec_sort_by` isn't documented as stable, so this is not a defect in it. The repro shows what a stable sort would
change.

## Ask

**`vec_sort_stable_by(v, cmp)`**: a stable sort with the same comparator contract. A merge sort with a caller-provided
(or internally allocated, then freed) buffer of n words would do, plus a slice form for typed stride arrays if the
stdlib has one.

## Notes from the consumer (pravash M4 part b, 2026-11-12)

pravash's stand-in is a bottom-up merge sort over index words, `_pv_msort(idx, n, tmp, cmp, ctx)` in
`src/neighbor.cyr` (its ledger row L9), shared by the SPH neighbour grid and `sort_by_zorder`. Pinned to one core,
1,000 elements:
- **100–106 µs a sort,** about 10 ns a comparison, most of it the `fncall3` to the comparator (two loads and a
  compare). That is half of `sort_by_zorder`'s 191 µs, against Rust's 95 µs for the whole of `sort_unstable_by_key`.
- A stable sort in the stdlib would serve pravash with the same contract (`cmp(ctx, a, b)` negative, 0 or positive)
  and a caller buffer of n words. pravash's parity rows for both users are class A, so a conversion must keep the
  order on (key, input index) exactly.

## Also needed: pramana (2026-11-15, cyrius 6.7.18)

pramana needs a stable sort for its order statistics. Its probe P6 (`pramana/docs/development/port-parity.md` §6.1)
found that Rust's `select_nth_unstable_by` leaks the sign of a zero. On 20,000 zero-heavy inputs, `median` and eight
percentiles differ from a selection on a stable sort in 9,393 of 180,000 results, every one only in the sign of a
zero. Reproducing it would mean transcribing about 300 lines of rustc 1.100's core library. So pramana's `median`,
`percentile`, `quartiles` and `iqr` take the k-th element, and its successor, of a stable sort (its ADR 007 row 14).

Its arrays are not `vec`s. They are raw f64 buffers, a caller's `(ptr, n)` or pool scratch, with NaN refused before
the sort, so the key is total. Its flat-heap probe P4 sorted 10⁶ elements for a median in 22 ms (a NaN-checked copy
and a stable merge sort in two 8 MB claims; 10 medians in 222 ms).

So, besides `vec_sort_stable_by`:
- **a slice form over a raw word array with a caller buffer**, e.g. `sort_stable_words(ptr, n, tmp, cmp, ctx)`;
- **an f64 form on the total-order key** (`f64_sort_stable(ptr, n, tmp)`). That sort needs no comparator call, which
  pravash measured as most of its sort's cost.

pramana's stand-in is `src/sort.cyr` (ledger L3), marked `UPSTREAM(L3)`; its parity rows for the order statistics
are class A on the stable rule.

## Also needed: sharira (2026-12-02, cyrius 6.7.18): a stable sort whose ties are part of the API

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L11) sorts once, in `GaitController::new`:

```rust
pub fn new(mut gaits: Vec<(f32, Gait)>, transition_duration: f32) -> Self {
    gaits.sort_by(|a, b| a.0.total_cmp(&b.0));   // stable: equal speeds keep the caller's order
```

The controller picks a gait by index into the sorted list. When two gaits share a top speed, the caller's order
decides which comes first, and so which gait runs at that speed. `vec_sort_by` (introsort) would decide it by the
algorithm instead.

The list is short (a handful of gaits), so sharira's stand-in is a stable insertion sort on `total_cmp`'s key (M5),
a few lines. Unlike pravash's tie-heavy particle sorts, this case needs no speed, only the guarantee.

**Ask.** As above; the slice form for a typed stride array is the one sharira would use, since its gaits are
`(f32, Gait)` records. It also needs a total-order float key (`f32_total_cmp`, asked for in sharira's section of
`issues/archived/2026-11-11-f64-min-max-drop-nan-only-as-first-operand.md`).

## Also needed: bodh (2026-12-02, cyrius 6.7.18)

bodh 1.1.0's `cognition::attention_bottleneck` sorts `(index, salience)` pairs by descending salience with Rust's
stable `sort_by`, and returns the first `capacity` indices. Equal saliences, −0.0 and +0.0 among them, keep their index
order, and which items pass the bottleneck depends on it.

`vec_sort_by` is unstable and works on a `Vec` only. bodh 2.0.0 sorts a list of up to 32 saliences in its frame by a
stable insertion sort, and a longer one by its stand-in, probe P3: a bottom-up merge sort of an index array by an f64
key, in a work-table claim, with no heap per call. The merge sort matches Python's stable sort on 100,000 seeded
arrays (4,730,589 keys, heavy on ties and on both zeros) on x86_64 ELF, PE and aarch64 (bodh
`docs/development/port-parity.md` §3). A stable sort taking a raw array, a comparator and caller scratch would retire
it, and pravash's and pramana's too.

## Also needed: bhava (2026-12-09, cyrius 6.7.18): a fixed comparison order for a comparator that is no total order

bhava (Rust 2.1.0 → Cyrius 3.0.0, emotion and personality; ledger L5) ports nine stable `sort_by` calls that compare
an f32 or f64 key with `partial_cmp(..).unwrap_or(Equal)`: `actr.rs:239`, `belief.rs:416`, `intuition.rs:445` and
`:493`, `preference.rs:241` and `:256`, `reasoning.rs:102`, `salience.rs:170` and `zodiac.rs:1433` (in
`bhava/rust-old/src/`, the frozen 2.1.0 crate; `bhava/docs/adr/009-port-api-divergences.md`, row 14). A NaN key
compares equal to every key, so the comparator is no total order. Sorting 1.0, NaN, 2.0 in descending order, 2.0
must come before 1.0, while stability keeps 1.0 before NaN and NaN before 2.0. No output satisfies every pair. Since
Rust 1.81, `sort_by` may panic on such a comparator, as 2.1.0's comment beside its one `total_cmp` sort says
(`mood/memory.rs:171`).

Stability alone then leaves the result to the algorithm's comparison order. Take two stable merge sorts that keep the
left element unless `cmp(right, left) < 0`. On [1.0, NaN, 2.0], the top-down one (split 1 + 2) returns the input
unchanged and the bottom-up one (runs of 1, then 2) returns [2.0, 1.0, NaN]. A Python model of both counted every
arrangement of 0, 1, …, n − 1 with one key replaced by NaN:

| n | inputs | the two merge sorts differ |
|---|---|---|
| 3 | 18 | 3 |
| 5 | 600 | 170 |
| 7 | 35,280 | 16,548 |
| 2, 4, 8 | 4, 96, 322,560 | 0 (the two merge trees are the same) |

An insertion sort, the usual small-run cutoff, gives [0.5, NaN, 0.75, 0.25] for [0.5, NaN, 0.25, 0.75], where both
merge sorts give [0.75, 0.5, NaN, 0.25]. bhava's golden rows put a NaN key at every position and are class A against
one order, so a change of merge pattern or an added cutoff in a later release would change them.

**Ask.** Beside the stable sorts asked above, state their contract for a comparator that is no total preorder. The
result is still a permutation of the input, with no fault and no endless loop. It comes from a documented comparison
order that stays fixed across releases, so a port can transcribe Rust's comparator as written and a model can compute
the same answer. Otherwise each port must give NaN keys a place of its own before it sorts. bhava's stand-in is
`_bhv_sort_stable`, a bottom-up merge sort over index arrays (`bhava/src/owned.cyr`, M1b, `UPSTREAM(L5)`).
