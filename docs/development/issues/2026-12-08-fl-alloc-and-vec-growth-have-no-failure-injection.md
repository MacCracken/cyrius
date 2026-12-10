# `fl_alloc` and default-allocator `vec` growth cannot be made to fail in a test — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): the only failure injection is `test_allocator`'s `fail_after_n_allocs` (lib/alloc.cyr:889), reached through `alloc_via`; lib/freelist.cyr and lib/vec.cyr have none.
**Placement:** unpinned — 6.x-line backlog (never 7.x).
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
