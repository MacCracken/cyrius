# `thread_local_alloc` is a plain read-then-bump, so two threads claiming at once can get the same slot — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (iotls lane, unit L2, `35c418a60` (L-4); no decision needed): a claim is a CAS loop on `_tlocal_next_slot` (atomic_load, -1 past the last slot, atomic_cas s → s + 1), callable from any thread at any time — the proposed fix's first form; the header's "NOT atomic / main thread only" contract is gone. Two threads claiming at once get two slots: measured as four barrier-released workers × 28 claims × 100 rounds, 3,373 (pi) to 8,068 (ach) duplicate hand-outs before on every real-thread target (x86_64, qemu-aarch64, pi, ecb, ach, wine, cass), none after. Row: tests/tcyr/crossos/thread_local_alloc_concurrent.tcyr (C1 no slot twice and none refused, C2 the 113th claim is -1, S the single-thread order on every target, cx and agnos included). CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `thread_local_alloc` (lib/thread_local.cyr:396) reads `_tlocal_next_slot` and stores `s + 1` with no lock or CAS.
**Placement:** unpinned — 6.x-line backlog (never 7.x).
**Discovered:** 2026-12-07, by sandhi 1.14.1's P(-1) audit.
**Severity:** Medium. Two libraries can be handed one slot and overwrite each other's per-thread state.
**Affects:** cyrius ≤ 6.7.18 (`lib/thread_local.cyr`).

## Summary

`thread_local_alloc`'s contract is to be called on the main thread before any worker exists. A library cannot always
keep it: sandhi claims its request-arena slot lazily, and `sandhi_server_run_pooled` may make that claim while worker
threads already run. sandhi 1.14.1 serialises its own claim (a once-claim by CAS, `_sandhi_req_arena_slot_claim`,
src/server/mod.cyr), but another library claiming at the same moment on another thread — sigil's first crypto use on
a running TLS worker, for example — can still read the same `_tlocal_next_slot` and be handed the same slot.

## Reproduction

```sh
sed -n 393,403p lib/thread_local.cyr     # var s = _tlocal_next_slot; ... _tlocal_next_slot = s + 1;
```

Two threads calling `thread_local_alloc()` at once, with no other synchronisation, can both return `s`.

## Proposed fix

A CAS loop on `_tlocal_next_slot` (`atomic_cas`), so a claim is safe from any thread; or a documented, supported way
for a library to claim a slot after workers exist.

## Consumer-side workaround

sandhi's own claim is a CAS once-claim; nothing it can do covers another library's claim. sandhi's tracking copy: `sandhi/docs/development/issues/2026-12-07-stdlib-asks-from-the-1-14-1-audit.md`, ask 5.
