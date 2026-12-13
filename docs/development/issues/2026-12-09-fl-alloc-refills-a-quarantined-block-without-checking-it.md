# Poison mode never sees a write after `fl_free`: `fl_alloc` refills a quarantined block without checking it — open

**Status:** 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09 (x86_64 Linux; aarch64 under qemu-user; PE under
wine 11.23). `lib/freelist.cyr` and `lib/poison.cyr` are unchanged on main since the 6.7.18 tag.
**Placement:** 6.7.22 — the stdlib pass, phase P2b: allocator and thread lifetimes (placed at the 6.7.20 open, 2026-12-12, under the user's D5: the stdlib pass runs before the v6.7.x closeout; was: Unplaced — filed by bhava for triage.) — never 7.x.
**Discovered:** 2026-12-09, bhava's memory soak, probe P3 (bhava `scripts/probes/p3_soak.cyr`,
`docs/development/port-parity.md` §14.9).
**Severity:** Low–Medium. A detection the stdlib reference promises ("freed blocks quarantined as fill") does not happen.
**Affects:** `lib/freelist.cyr` with poison mode on, every target.

## Summary

`fl_free` fills a freed class block with `fl_poison_byte()`. When `fl_alloc` hands the block out again it fills it
again and never checks the old fill, so a write through a pointer after its free is never reported: not by
`fl_poison_violations()`, not by `poison_sweep()`, not by `poison_violations()`. Bump blocks get this check already
(`_poison_report`, side 3).

## Reproduction

`repros/2026-12-09-fl-alloc-refills-a-quarantined-block-without-checking-it.cyr`: after `fl_free(p)` and
`store64(p, 7)`, all three counts stay 0 and the next `fl_alloc` of the class returns `p`; a redzone write, the
control, is reported. In bhava's P3, a `patra_close` that wrote into its freed handle passed every poison check until
the probe counted, itself, the class-list blocks whose capacity is not all fill (P3-04.05).

## Proposed fix

In poison mode, check a recycled block's fill in `fl_alloc` before refilling it and report a difference (side 3).
Optionally delay reuse. Correct `stdlib-reference.md`'s "freed blocks quarantined as fill and never reused".

## Consumer-side workaround

bhava's P3 counts unfilled class-list blocks after each call under test, reading `_fl_heads` and `_fl_capacity`
(private names), with a control that writes one word into a freed block.
