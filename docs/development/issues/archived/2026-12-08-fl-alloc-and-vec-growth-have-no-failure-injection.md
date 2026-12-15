# `fl_alloc` and default-allocator `vec` growth cannot be made to fail in a test — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane growth, wave 1; commits `4514ec564` and `b6ab469e5`. The filed grep (`grep -n 'fail_after' lib/alloc.cyr lib/freelist.cyr lib/vec.cyr`) now also finds `fl_fail_after(n)` in lib/freelist.cyr. It has test_allocator_fail_after's semantics: the next n `fl_alloc` / `fl_calloc` calls are served, on the class and large paths and from a listed free block alike, and every later call returns 0 until `fl_fail_after(-1)`. It is a single-threaded test hook, and off it costs one load and a branch; it is always compiled in, where the filing proposed "compiled in for tests or behind a flag" (bench_freelist A/B within ±0.4 ns). Default-allocator `vec` growth takes no hook of its own: an `alloc_push(test_allocator())` scope with `test_allocator_fail_after(t, n)` (6.7.19) makes `vec_push_a(default_alloc(), v, x)` return -1 with the vec unchanged, and that recipe is now documented (stdlib-reference vec.cyr and alloc.cyr, the guide's Allocation scopes) with the row the issue lacked. bhava's accounting is public as `fl_capacity(ptr)`, `fl_class_free_count(size)` and `fl_live_count()`, so its soak needs no private name. `fl_allocator()` is a freeing Allocator over fl_alloc / fl_free. No decision was needed: this is the filing's proposed `fl_fail_after`, in the stdlib pass's phase P2a; its vec half is 6.7.19's alloc_push scope recipe, now documented with a row. Rows: tests/tcyr/memory/fl_fail_after.tcyr, fl_accounting.tcyr, fl_allocator.tcyr, vec_growth_refused_in_scope.tcyr, and alloc_iface.tcyr (+2). CHANGELOG [6.7.21] § Growth paths, the stdlib pass P2a and P1's string builder — freelist failure injection, `vec` / `str_builder` / the map rehash free what they outgrow, two-block constructors, `sock_bind`: GR-1, GR-2)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): the only failure injection is `test_allocator`'s `fail_after_n_allocs` (lib/alloc.cyr:889), reached through `alloc_via`; lib/freelist.cyr and lib/vec.cyr have none.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (growth lane, wave 1, unit G1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-07, by sandhi 1.14.1's P(-1) audit (finding S5-19(b)).
**Severity:** Low. An out-of-memory path that a consumer fixed has no regression test.
**Affects:** cyrius ≤ 6.7.18 (`lib/freelist.cyr`, `lib/vec.cyr`).

## Summary

sandhi's HPACK decoder now fails the field when its dynamic-table insert cannot allocate (`fl_alloc`, or vector
growth on the default allocator), but no test can make those fail. `alloc_via` has `test_allocator` with a
fail-after counter; `fl_alloc` and default-allocator `vec` growth have nothing equivalent, so the fix has no row.

## Reproduction

```sh
grep -n 'fail_after' lib/alloc.cyr lib/freelist.cyr lib/vec.cyr    # only lib/alloc.cyr's test_allocator
```

## Proposed fix

A test hook for `fl_alloc` and for `vec` growth on the default allocator: a fail-after counter, as `test_allocator`
has (`fl_fail_after(n)`, -1 = never), compiled in for tests or behind a flag.

## Consumer-side workaround

None; the fix ships without a regression row. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 4.

## bhava (2026-12-09) — also needed

bhava is a new caller of the hook this issue asks for: its soak (P3, `scripts/probes/p3_soak.cyr`) refuses one
`fl_alloc` each cycle (an array growth, an arena chunk, a head chunk) and checks that each refusal leaves the owner as
it was and that the retry succeeds (P3-03.03). Beside the hook, public freelist accounting would let such a soak use no
private names: per-class free-list lengths, a block's capacity, the live-list length. Today bhava reads `_fl_heads`,
`_fl_capacity` and `_poison_fl_n`, so a rename at a release fails its build.
