# `thread_local_alloc` is a plain read-then-bump, so two threads claiming at once can get the same slot — open

**Status:** 🟡 **OPEN** — re-verified against cyrius main on 2026-12-08 (`lib/` unchanged since the 6.7.18 tag): `thread_local_alloc` (lib/thread_local.cyr:396) reads `_tlocal_next_slot` and stores `s + 1` with no lock or CAS.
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
