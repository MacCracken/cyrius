# `cyrius fuzz --poison` has no guard pages: a read that jumps a whole redzone is invisible — OPEN

**Status:** 🟡 **OPEN** — run with 6.8.7, 2026-12-30: under `#define CYRIUS_POISON` two `alloc(16)` blocks sit 104 B apart and
`load8(a + 104)` returns the neighbour's live byte with no trap and exit 0
(`repros/2026-10-08-poison-redzone-jumping-read.cyr`); the `--poison` banner (`cbt/cyrius.cyr`) says "no guard pages". Since 6.8.5
memory that is given back is closed (*Design notes*), so what is left is a read or write between two LIVE blocks.
**Placement:** open by design — a feature / arc, not a bug: roadmap-future.md § *Unpinned language and platform refinements* (placed 2026-10-09) — never 7.x.
**Discovered:** 6.6.18 (the P6 poison arc; CHANGELOG [6.6.18] *Known / not fixed*, and the archived
`proposals/archived/2026-09-20-fuzz-poison-should-follow-a-custom-allocator-seam.md` "Backlog: guard pages");
filed 2026-10-08 from roadmap.md.
**Severity:** Low — a coverage gap in fuzz tooling, stated in the tool's own banner; no wrong answer is reported.
**Affects:** cycc 6.6.18 – 6.8.7 (guard pages were never built).

## Summary

Poison mode catches writes into a redzone (trap, exit 86) and, under `--poison=ab`, overreads that land IN a
redzone or freed fill (the two fills differ). A read that strides past a whole 32-byte redzone into the next
block's user bytes reads live data that is identical under both fills, so neither mechanism can see it. Placing
an inaccessible page after (or before) a block is the one way to fault on such a read.

## Reproduction

`docs/development/issues/repros/2026-10-08-poison-redzone-jumping-read.cyr`:

```sh
cat docs/development/issues/repros/2026-10-08-poison-redzone-jumping-read.cyr | build/cycc > /tmp/pz \
  && chmod +x /tmp/pz && /tmp/pz; echo $?
```

Expected (with guard pages, in some opt-in mode): a SIGSEGV / poison report on the overread.
Actual (6.8.7): `a->b distance: 104  byte read through a: 66`, exit 0. 104 = 16 user bytes + 32 trailing redzone
+ 24-byte header + 32 leading redzone (`lib/poison.cyr:31` `_POISON_RZ = 32`, `:51` `_POISON_HDR = 24`).

## Root cause

Not a defect in what exists — the mechanism is absent. `lib/poison.cyr`'s block layout is
header + redzones packed back to back in the bump heap; no live block ends at a closed page. (`_poison_close` closes the pages of
memory that was given back, by a no-access mapping over them, on Linux and macOS: 6.8.5.)

## Proposed fix

An opt-in guard mode under `--poison` (it costs a page or two per block, so not the default): place each block so
its trailing (or leading) edge abuts a `PROT_NONE` page. Per-target constraints the roadmap names:

1. Linux: `mprotect` (`lib/mmap.cyr:43` `cyr_mprotect`), 4 KiB pages.
2. Apple arm64: 16 KiB pages — the page size must be queried or fixed per target, not assumed 4096.
3. Windows: `VirtualProtect` reaches no stdlib path today (`grep -rn VirtualProtect lib/ src/` is empty) — a new
   PE route is needed, or Windows reports "unguarded".
4. agnos: `cyr_mprotect` answers -38 since 6.8.3 (it was 0 and protected nothing), so an agnos run sees the
   refusal and must REPORT "unguarded" rather than claim coverage it does not have.

Then update the `--poison` banner (`cbt/cyrius.cyr`) to name the guard mode and its per-target coverage.

## Design notes (2026-12-25, from the review that led to the second-owner issue)

The placement stays as it is. [The second-owner issue](archived/2026-12-25-poison-mode-hands-an-address-to-a-second-owner.md)
shipped in 6.8.5 and takes the stale pointers, which were the larger part. Build this only when something still escapes. What is
left for guard pages is a read or a write that jumps a whole redzone into a live neighbour.

### A design

1. **One large reservation**, mapped with no access and without a promise of memory. Blocks are opened inside it.
2. **A block ends against a closed page.** An overlong read or write faults at its own instruction. Where the request is
   not a multiple of 8, the few bytes between its end and the page stay fill, checked at the free as today.
3. **A second choice guards the front**: the block starts behind a closed page. One block cannot have both ends exact.
4. **The free closes the block again** by mapping no-access memory over it. Its memory goes back to the kernel, and the
   range joins its closed neighbours. `mprotect` would keep the memory: over 10,000 heap resets it held 641 MB against
   2 MB (the second-owner issue's trial).
5. **The records stand outside the blocks**: size, state and fill in a table of their own, so that no overwrite reaches
   them and a freed block's record can still be read.
6. **Ask for the page size.** 4 KB on x86_64, 16 KB on Apple arm64; aarch64 Linux may have 64 KB.
7. **The kernel limits the number of mappings.** Each live block cuts one in two. A stock Linux allows 65,530 of them
   (known, not measured), so about 32,000 live blocks; this box allows 1,048,576 and took 200,000 blocks.
8. **What does not fit falls back to redzones, and is counted.** The run ends with a line that says how many blocks went
   unguarded. A run that guarded nothing must not read as covered.

### Targets

- **Windows may need no `VirtualProtect`**, which the issue asks for. `VirtualAlloc` can reserve without access and commit
  later, and `VirtualFree` can take a commit back; both are imported already. Their routes are in the way:
  `EMMAP_PE` (`src/backend/x86/emit.cyr`) drops the protection and the flags and always reserves and commits with
  read and write, and `EMUNMAP_PE` always releases the whole reservation. Both would have to pass them on.
  Read in the code, not tried.
- **agnos**: `cyr_mprotect` answers -38, so every block is unguarded and the run says so.
- **cx**: no mapping at all. `cyrius fuzz --poison --target=cx` is refused by name today, and stays so.
- macOS, Windows, aarch64 and riscv64 are not measured.

### Cost on Linux

x86_64, the 6.8.4 integration branch (`a8a28a3d1`), the least of 11 runs, on a busy box:

| one allocation and its free, 100 bytes | ns |
|---|---|
| plain `fl_alloc` / `fl_free` | 7 |
| the same under `CYRIUS_POISON` | 178 |
| a guarded block: a page opened with `mprotect`, one store, closed again with a mapping | 1,911 |

The last row is the two system calls alone, with no record kept. So the mode stays a choice beside `--poison`, never its
default.
