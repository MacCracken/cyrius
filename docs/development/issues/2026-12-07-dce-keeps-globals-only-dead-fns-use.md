# `CYRIUS_DCE=1` keeps a global that only dead fns use — open

**Status:** 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07, with
[`repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh`](repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh).
**Placement:** Unplaced — filed by sakshi for triage.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit (size and performance lens).
**Severity:** Low — no wrong value; a size cost. Every byte of every global ships, used or not. A zero buffer also costs
file bytes today (see [the zero-initialised globals issue](2026-12-07-zero-initialised-globals-are-written-into-the-file.md)).
**Affects:** cyrius 6.7.18 (the repro), x86_64. Earlier releases not checked.

## Summary

DCE removes unreachable fns but never a global. A top-level buffer that only dead fns use stays in the image, at its
full size.

This is the global-variable side of
[`2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md`](2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md),
which covers string literals only. The two live in different places (the var area and the string pool), so a fix for
one does not fix the other; triage may merge them. The archived
[commandress papercuts](archived/2026-05-17-commandress-stdlib-papercuts.md) item 2 saw the same thing ("DCE drops the
fn but the static lives"); it was closed by moving `lib/toml.cyr`'s buffer to the heap, not by a compiler change.

## Reproduction

```sh
sh docs/development/issues/repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh
```

**Actual** (cyrius 6.7.18, x86_64 Linux, `CYRIUS_DCE=1`):

```
without     4456 B   data LOAD filesz 0x000008 memsz 0x001008
deadbuf     8552 B   data LOAD filesz 0x001008 memsz 0x002008
```

`deadbuf` adds `var _ring: u8[4096];` and one fn that writes it. DCE reports that fn dead, and the 4,096 B buffer is
still in the data segment.

**Expected:** `deadbuf` builds to the same size as `without`.

**In sakshi:** a program that includes sakshi carries its two 4 KiB rings (`_sk_ring_buf`, `_sk_aring_buf`), whether or
not it selects a ring target. A probe that logs one line with sakshi 2.6.2's bundle under `CYRIUS_DCE=1` has an
11,648 B var area against 2,360 B without sakshi.

## Root cause

`FIXUP` lays out every global (the prefix sum at `src/backend/x86/fixup.cyr:418-464`) before the reachability walk
(`fixup.cyr:688` on), and `EMITELF_USER` writes all `totvar` bytes (`fixup.cyr:1717-1722`). Nothing asks whether a
global is referenced from live code.

## Proposed fix

Speculation, not checked against the internals: after the reachability walk, mark a global live when a var-address
fixup (type 0) sits in a live fn or outside every fn. Lay out only live globals, then patch. Data addresses would then
depend on DCE, which the 6.5.72 compaction notes say they do not today ("Data does NOT follow code"), so this needs
the same care as the compaction arc.

## Consumer-side workaround

Allocate a large buffer on first use (`alloc`) instead of declaring it static. That costs a heap allocation and a null
check on every use. sakshi keeps its rings static (it allocates nothing on the hot path) and records the cost in its
`docs/architecture/overview.md`.
