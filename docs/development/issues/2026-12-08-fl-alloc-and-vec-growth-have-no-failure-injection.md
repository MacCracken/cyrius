# `fl_alloc` and default-allocator `vec` growth cannot be made to fail in a test — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): the only failure injection is `test_allocator`'s `fail_after_n_allocs` (lib/alloc.cyr:889), reached through `alloc_via`; lib/freelist.cyr and lib/vec.cyr have none.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (placed at the 6.7.20 open, 2026-12-12, under the user's D5: the stdlib pass runs before the v6.7.x closeout; was: unpinned — 6.x-line backlog (never 7.x).) — never 7.x.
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
