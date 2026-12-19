# Poison mode never sees a write after `fl_free`: `fl_alloc` refills a quarantined block without checking it — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane alloc, wave 1; commits `4cd056abb` and its gate `2c7e23814`, with the review fixes `36bb7fbd6`, `94e8ab2a1`, `4914a85fd` and `70a22a949`. The free records the fill it left in the block's class word, and `fl_alloc` checks the block against it before it refills. The filed repro prints `fl block <addr> (100 bytes): 8 byte(s) changed [after-free]`, counts 1 and exits 0 (every count 0 and exit 1 before); with the default trap under CYRIUS_POISON it exits 86. A write to the record itself is `[header]`. The filing's optional delayed reuse was not taken, so a write to a block that is never handed out again is still not seen. stdlib-reference no longer says that freed blocks are never reused. No decision was needed. Rows: tests/tcyr/crossos/fl_quarantine_write_seen.tcyr (67), tests/gates/memory/poison_mode_observable.sh axes 10 (the filed repro), 11 (seven mutants) and 12. CHANGELOG [6.7.22] § The stdlib pass P2b - allocator and thread lifetimes, AL-2, AL-2r – AL-2r4)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09 (x86_64 Linux; aarch64 under qemu-user; PE under
wine 11.23). `lib/freelist.cyr` and `lib/poison.cyr` are unchanged on main since the 6.7.18 tag.
**Placement:** 6.7.22 — the stdlib pass P2b: allocator and thread lifetimes (picked at the open, 2026-12-18; wave 1, lane alloc, unit A1) — never 7.x.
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
