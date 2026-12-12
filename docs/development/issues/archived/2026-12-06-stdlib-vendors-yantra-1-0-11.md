# stdlib: `cyrius lib sync --full` vendors yantra 1.0.11 as `lib/yantra.cyr` — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane refold, commit fd8b0f9f1): `lib/yantra.cyr` is yantra 1.3.0, byte-identical to `cyrius distlib` at its tag `a4e2c93` on a clean `git archive` (reproducible; yantra's `dist/` is untracked), and `docs/ecosystem.md`'s fold table names the tag (`fold_table_matches_vendored.sh`). A full `cyrius lib sync` vendors the current fold. CHANGELOG [6.7.19]

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — observed on cyrius 6.7.18, 2026-12-06.
**Placement:** the next stdlib fold.
**Discovered:** 2026-12-06, by yantra 1.2.1's CI work (building `examples/` against the bundle).
**Severity:** Low. A consumer whose `lib/` comes from a full sync compiles against yantra 1.0.11, which is
four releases old. It misses 1.2.0's actionability and element-state verbs and 1.2.1's fixes, unless the
consumer overlays the current `dist/yantra.cyr`. Nothing warns.
**Affects:** cyrius 6.7.18's stdlib snapshot and `cyrius.lock`.

## Summary

`cyrius lib sync --full` writes `lib/yantra.cyr`, pinned in `cyrius.lock`, and that file is yantra 1.0.11's
bundle. yantra itself is at 1.2.1 (`dist/yantra.cyr`).

## Reproduction

In a fresh `cyrius init` project: `cyrius lib sync --full`, then `grep -n 'return "1\.' lib/yantra.cyr` shows
`yantra_version()` returning "1.0.11".

## Proposed fix

Re-fold yantra 1.2.1's `dist/yantra.cyr` into the stdlib snapshot, and re-lock it.

## Consumer-side workaround

Vendor yantra's `dist/yantra.cyr` over `lib/yantra.cyr`. yantra's CI does that before building its
`examples/` (`scripts/ci/no-undefined-fns.sh`), and restores the vendored file afterwards.
