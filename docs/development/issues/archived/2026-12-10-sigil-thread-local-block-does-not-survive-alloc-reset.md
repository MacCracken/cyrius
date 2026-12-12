# `thread_local_init`'s block does not survive `alloc_reset()`: a slot reads the program's bytes, and a store to it writes into the program's memory — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (iotls lane, unit L2, `59f68cc0f` (L-3) and the met `4d4c23582` (L-5) and `6e7b28335` (L-6) + review fixes `70d62cd9b` (L-6r), `9095fd6e3` (L-6r2); no decision needed): the filed program (tl.cyr) prints `1234 / 1234 / 0`, exit 0, on x86_64, aarch64 (qemu-aarch64 and pi) and Windows (wine and cass), where it printed `1234 / 7777 / 1`, exit 1; ecb, ach and cxvm (a static array for the main thread) print it both ways. Linux's `thread_local_init` block is a private mapping (`_tlocal_map`, bounded by ALLOC_MAX, 1 / 0 as before), and every Windows block comes from a never-freed, lock-free private slab (`_tlocal_slab`, 63 one-KiB blocks to a 64 KB mapping), as the proposed fix asked; the Windows `thread_local_init` now answers 0 when its block cannot be had (it answered 1: proposed fix 3's return codes). "The same shape nearby" is closed too, measured: a `thread_create` worker's slot block, its Linux handle (one mapping with the stack, which `thread_join` unmaps), the macOS control blocks, the arm64-macOS registry chunks (a lookup past the 64th thread was SIGSEGV on ecb) and Windows' CreateThread parameter block (a stack block) — a reset with 70 workers running leaves every slot, the plant and every join intact on x86_64, qemu-aarch64, pi, ecb, ach, wine and cass. Rows: tests/tcyr/crossos/thread_local_survives_alloc_reset.tcyr (R0 the refusal, R1 the filed shape, R2 a 1 MB plant, W1–W3 70 workers on every real-thread target, H a thread start takes 0 heap bytes), tls_window_matches_max_slots.sh axis 3, stdlib_alloc_refusal_sentinels.sh's `thread_create` row, macos_arm64_real_threads.sh's mechanism grep. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-10: x86_64 Linux, aarch64 under qemu-user, and the Windows
build under wine, the same output on all three. `lib/thread_local.cyr` is unchanged on main since the tag.
**Placement:** unpinned — 6.x-line backlog. Filed by sigil for triage.
**Discovered:** 2026-12-10, by the review of sigil 3.14.5, which moved sigil's own tables off the bump heap for the same
reason.
**Severity:** Medium. Only a program that rewinds the default heap can meet it: `alloc_reset()`, or
`reset_via(default_alloc())`, which is the same call. That program gets silent memory corruption: a library's store to
its slot lands in whatever the program keeps there now, and a pointer a library reads back can be the program's data.
**Affects:** cyrius 6.7.18, Linux and Windows. Earlier versions were not checked. By reading, not run: macOS, agnos and cx
are safe for the main thread, whose slots are a static array there.

## Summary

On Linux `thread_local_init()` takes the calling thread's 4 KB slot block from `alloc()` and points the thread register
(`%fs`, `TPIDR_EL0`) at it. `alloc_reset()` zeroes that block and issues its memory again, and the register still points
there. On Windows the block also comes from `alloc()`, and `TlsGetValue` goes on answering it.

From then on every library's slots on that thread are inside the program's memory:
- at first they read 0, and the first store to one changes the program's next allocation;
- once the program has written there, they read its bytes.

`alloc_reset`'s header (`lib/alloc.cyr:346`) does warn that it invalidates every pointer handed out, "including ones the
STDLIB itself is holding". A program cannot see this one: `thread_local_init`'s header does not mention a reset, and the
program need not have called it. sigil's `crypto_tls_main_init` does, which `lib/tls.cyr` calls, and so does `patra_init`.

It is the defect [2026-08-05](archived/2026-08-05-alloc-reset-invalidates-the-memoized-default-allocator.md) fixed for the
default Allocator, and the one
[`getenv` has](2026-12-10-getenv-reads-freed-memory-after-alloc-reset.md). Those read freed memory; this one also writes it.

## Reproduction

Stdlib only. Save it as `tl.cyr`:

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/syscalls.cyr"
include "lib/thread_local.cyr"

fn say(s, v): i64 { sys_write(1, s, strlen(s)); fmt_int(v); sys_write(1, "\n", 1); return 0; }

fn main(): i64 {
    alloc_init();
    thread_local_init();
    var slot = thread_local_alloc();
    thread_local_set(slot, 1234);
    say("the slot holds:                              ", thread_local_get(slot));

    alloc_reset();
    var req = alloc(4096);                         # the program's next allocation
    var i = 0;
    while (i < 512) { store64(req + i * 8, 7777); i = i + 1; }
    var got = thread_local_get(slot);
    say("after a reset and one request, it reads:     ", got);

    thread_local_set(slot, 1234);
    var hit = 0;
    i = 0;
    while (i < 512) { if (load64(req + i * 8) != 7777) { hit = hit + 1; } i = i + 1; }
    say("a store to it changed words of the request:  ", hit);
    if (got == 7777) { return 1; }
    if (hit != 0) { return 1; }
    return 0;
}
var rc = main();
sys_exit(rc);
```

```sh
cyrius build tl.cyr tl && ./tl; echo "exit=$?"
```

```text
the slot holds:                              1234
after a reset and one request, it reads:     7777
a store to it changed words of the request:  1
exit=1
```

Expected: the slot never reads 7777, no word of the request changes, exit 0.

## What it does to a library

sigil's handle-less Poly1305 stream (`poly1305_init` / `_update` / `_finalize`) finds its state through its slot. Measured on
x86_64 after `crypto_tls_main_init(); alloc_reset(); p = alloc(4096);`, then `poly1305_init(&key)` on the main thread:

| What the program has at `p` | sigil 3.14.5 | the fold here, 3.13.15 |
|---|---|---|
| zeroes | returns 0; `p + 128` is overwritten | returns 0; `p + 128` and `p + 136` are overwritten |
| a pointer of its own at `p + 128` | returns 0, and 47 non-zero bytes of key-derived state are written where it points | returns 0; nothing written there |
| `0x55` throughout | SIGSEGV | returns |

sigil 3.14.4 does the same as 3.14.5. With either, a program that handles a request, rewinds the heap and handles the
next would be writing key-derived bytes to an address out of the request. Nothing in cyrius's `lib/tls*.cyr` calls these three,
and sigil's AEADs do not use them; a program has to call them itself. sigil 3.14.5 warns against it in their headers.

In the fold the slot holds the thread's crypto lane number instead. By reading, not measured: after a reset that number comes
from the program's bytes, and two threads on one lane was the cause of CYRIUS-2026-0040.

patra keeps its SQL scratch in slots too, but it also keeps mutexes and pages from `alloc()`, so a reset breaks it whatever
happens here.

## Root cause

- Linux: `thread_local_init` (`lib/thread_local.cyr:460`), `var tls = alloc(TLOCAL_BLOCK_SIZE);`, then `_tlocal_install(tls)`.
- Windows: `_tlocal_win_block` (`lib/thread_local.cyr:604`), `blk = alloc(NB);`, then `TlsSetValue`.

## Proposed fix

Take the block from memory a reset does not touch:
1. **Linux:** a private mapping of its own, one page, in `thread_local_init`. Not one static array: a thread that
   `thread_create` did not start may call it too, so there can be more than one block. (Static data is also stored in the
   binary, 4 KB in every program that includes the file.)
2. **Windows:** the same for `_tlocal_win_block`, which serves every thread.
3. The stores that fill the block and the two return codes stay as they are: 1 on success, 0 when the memory is refused.

A gate beside `tests/gates/memory/alloc_reset_default_allocator.sh` could hold it, with the program above.

## The same shape nearby

By reading, not measured. All three need worker threads alive, or reused records, across a reset, which is harder to argue
for than the main thread's block:
- `thread_create` on Linux takes each worker's slot block from `alloc()` (`lib/thread.cyr:405`), and so does macOS
  (`lib/thread_macos.cyr:88`).
- arm64 macOS: past 64 live threads `_tls_grow` links one more registry chunk from `alloc()` (`lib/thread_local.cyr:169`). It is
  never unlinked, so after a reset every later lookup that walks that far reads the program's memory.

## Consumer-side workaround

Do not call `alloc_reset()` in a program that uses sigil, patra or another library with thread-local slots on the main
thread. Put the work that needs resetting in an arena of its own (`arena_new`, `arena_reset`). On Linux, calling
`thread_local_init()` again after each reset also gives the thread a fresh block, with every slot back at 0 (measured). On
Windows it does not: it finds the old block and keeps it.
