# `poison_sweep()` walks its live lists without a bound, so a block linked twice hangs it — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (alloc lane, unit A3, `a6300b344`, met `a8fd423c3`, `ac96c96e5`; review fixes `925d4da52`, `9eae61dc0`; no decision needed — this filing's proposed fix, all three items): (1) `poison_sweep()` stops each walk at its list's count and reports `poison: sweep stopped after N block(s): the <bump|fl> list does not end`, counted in `poison_violations()`, +1 to the sweep's result, exit 86 when trapping; a `poison_allocator_over` wrapper's reset bounds its own list and the bump list the same way (`poison: reset stopped after …`), then cuts the bump list where it stopped and recounts it. (2) `fl_alloc` in poison mode refuses a popped block still live on the fl list (its meta word decodes as an fl block's and `_poison_fl_listed` confirms it), reports `poison: double free — fl block … (<req> bytes)` and takes the next block, leaving the live one alone. (3) A second `fl_free` of a poisoned block prints `poison: double free — fl block <addr> (0 bytes)`, not `[header]`. Under CYRIUS_POISON, cx and agnos `alloc_reset()` now forget the poison lists too. The three filed builds (default, `-D BUMP`, `-D AUTO`), which hung (exit 124), exit 0 on x86_64, qemu-aarch64, wine, pi, ecb, ach and cass — default: the double free reported, `same block: 0`, sweep 0; BUMP: `sweep stopped after 2 block(s): the bump list does not end`, sweep 1; AUTO: the double free, `2000 more returned`. On cxvm (outside the filing's targets) the BUMP build exits 0 and the default and AUTO builds exit 1: `fl_alloc` answers 0 there (no guest mapping). Rows: tests/tcyr/crossos/poison_sweep_bounded.tcyr (66 rows, 60 under CYRIUS_POISON; PE 52 / 48, cx 25 / 21: both filed shapes, an fl list cycle, the automatic sweep over each, a wrapper whose inner allocator was reset directly, a block freed with the mode off handed out again, the second poisoned free's line; 10 mutations RED, and the cx reset line and the second-free classification each RED when reverted). CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09 (x86_64 Linux; aarch64 under qemu-user; PE under
wine 11.23). `lib/poison.cyr` and `lib/freelist.cyr` are unchanged on main since the 6.7.18 tag.
**Placement:** Unplaced — filed by bhava for triage.
**Discovered:** 2026-12-09, bhava's M0 memory soak, probe P3 (bhava `docs/development/port-parity.md` §14.9,
`scripts/probes/p3_soak.cyr`): a double free planted in the soak hung `poison_sweep()`.
**Severity:** Medium. A double free that poison mode could report hangs the program instead, and no call to
`poison_sweep()` is needed for it: the automatic sweep at the 1,024th poisoned allocation never returns either. The
known workaround walks the list itself, through private names.
**Affects:** cyrius 6.6.18 – 6.7.18 (`poison_sweep` and `fl_alloc` read the same in 6.6.18's `lib/`).

## Summary

`poison_sweep()` (`lib/poison.cyr:368–395`) follows each live list until a link is 0: `while (b != 0)` at `:373` (the
bump list) and `:384` (the fl list). It counts the blocks it has seen, but uses the count only for the "older block(s)
not checked" line after a smashed header. `_poison_nlisted` and `_poison_fl_n` hold each list's length, and
`_poison_fl_listed`'s comment (`:671–675`) calls its own walk "Bounded by _poison_fl_n, like the sweep it mirrors"; the
sweep has no bound. A block linked into a list twice makes a cycle, and the sweep never returns.

Two ways to link a block twice, both measured:

- **The fl list.** A block freed twice as a plain block links to itself on its class list: the plain path of `fl_free`
  checks nothing. That holds before `fl_poison_enable()`, and after it for a block allocated before it. In poison mode
  two `fl_alloc` calls of that class then both return the block. The second refills its capacity over the live block's
  links, and `_poison_fl_link` (`:615–623`) stores the list's head, the block itself, as its next. `_poison_fl_n` reads
  2 and the list is one block in a cycle.
- **The bump list.** Without the compile flag, `poison_alloc`, `alloc_reset()` and `poison_alloc` again return one
  block twice, and `_poison_publish` (`:291–302`) stores the head, the same block, as its next. The comment at
  `:410–413` says a block listed there after a reset "reads as corrupt" when `poison_forget_all()` is not called. The
  sweep hangs instead.

A double free of a block allocated in poison mode is caught: `_fl_free_poisoned` finds no listed block and reports it,
and nothing is linked again. Its line reads `poison: redzone overwrite — fl block … (0 bytes): 8 byte(s) changed
[header]` (measured), not the `double free` line that `poison_free` prints for a bump block. The hang needs a plain
block, which a harness has when it switches poison mode on at run time after its setup.

`_poison_tick` (`:281–286`) starts a sweep at the 1,024th poisoned allocation and at each power of two after it, so a
program that never calls `poison_sweep()` hangs inside that allocation. Read, not run: with threads running, the hung
sweep holds `_poison_lock`, and every other thread's next poisoned allocation or free spins on it. The lock is free
until threads exist (`:159–168`), so the single-threaded repro takes no lock.

## Reproduction

`repros/2026-12-09-poison-sweep-walks-its-lists-without-a-bound.cyr`, built from the repository root. The default
build makes the fl cycle and sweeps, `-D BUMP` makes the bump cycle and sweeps, and `-D AUTO` makes the fl cycle and
allocates on without calling `poison_sweep()`:

```
$ R=docs/development/issues/repros/2026-12-09-poison-sweep-walks-its-lists-without-a-bound.cyr
$ cyrius build $R build/psweep && timeout 5 build/psweep; echo "exit=$?"
same block: 1
fl live list count (_poison_fl_n): 2
sweep...
exit=124
$ cyrius build -D BUMP $R build/psweep-bump && timeout 5 build/psweep-bump; echo "exit=$?"
same block: 1
bump list count (_poison_nlisted): 2
sweep...
exit=124
$ cyrius build -D AUTO $R build/psweep-auto && timeout 5 build/psweep-auto; echo "exit=$?"
same block: 1
fl live list count (_poison_fl_n): 2
allocating...
1023 poisoned allocations returned...
exit=124
```

The three builds print the same lines and reach the timeout on aarch64 (`--aarch64`, run under `qemu-aarch64`) and on
PE (`--win`, run under wine 11.23).

Expected: the sweep returns, having reported a list that does not end, or the second `fl_alloc` reports a double
free and does not hand the block out. The repro then exits 0, or 1 if it finishes with nothing reported. In a scratch
copy of `lib/poison.cyr` whose two walks stop once they have seen `_poison_nlisted` or `_poison_fl_n` blocks, each of
the three builds finishes and exits 0 (x86_64).

## Root cause

Neither walk in `poison_sweep()` stops at its list's count, and nothing refuses to link a block that is already on its
list. `fl_alloc`'s pop (`lib/freelist.cyr:475–487`) takes the class list's head without asking whether it is live;
after a self-linked double free the head it leaves behind is the block it just handed out. `_poison_fl_link` and
`_poison_publish` link whatever they are given.

## Proposed fix

1. Bound both walks of `poison_sweep()` by their counts: stop once `seen` reaches `_poison_nlisted` or `_poison_fl_n`
   with a link still to follow, print a line for it as `_poison_report_stop` does for a smashed header (for example
   `poison: sweep stopped after N block(s): the list does not end`), and count it in `poison_violations()`.
   `_poison_fl_listed` (`:680–689`) already bounds its walk this way. `_poison_va_reset`'s walk of the bump list
   (`:558–572`) has the same shape.
2. In `fl_alloc`'s poison path, before the refill (`lib/freelist.cyr:482–485`), refuse a popped block that is on the
   fl live list: report it as a double free (`_poison_report` side 5, kind 3) and take another block. A meta word at
   `head + 32` that decodes as an fl block's, confirmed by `_poison_fl_listed(head)`, which never reads the block,
   keeps the check off a clean hand-out's cost.
3. Optionally, give `fl_free`'s poisoned path the double-free line for a block it finds unlisted whose whole capacity
   is still fill, which is what a second free of a poisoned block leaves.

## Consumer-side workaround

bhava's probe sweeps through `_bhv_p3_sweep` (bhava `scripts/probes/p3_soak.cyr`). It walks the fl list itself, at most
`_poison_fl_n` blocks, with a copy of `_poison_fl_check`'s header test, and calls `poison_sweep()` only when that walk
ends; a list that does not end is counted as damage. It reads the private `_poison_fl_head` and `_poison_fl_n`, and it
cannot guard the automatic sweep, which the probe stays below (958 poisoned allocations in a run).
