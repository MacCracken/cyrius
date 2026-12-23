# `lib/dynlib.cyr` keeps its library handles in `alloc()` memory: after `alloc_reset()`, `dynlib_open` returns a dead handle or another library's — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane proc, commit `188f79e57`. Handles, the block behind `%fs` and libc's empty environ are mappings of their own (agent default a7), and `dynlib_close` undoes one open. Rows: tests/tcyr/crossos/dynlib_survives_alloc_reset.tcyr, tests/data/mutants/dynlib.txt). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on the released 6.8.0, x86_64 Linux.
**Placement:** 6.8.1 — proc lane, wave 1, unit P2 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, from sigil, by a search for further caches of that shape.
**Severity:** Medium — a crash, a missing symbol or the wrong library's function in a program that loads libraries through `lib/dynlib.cyr` and reclaims
memory. There is a workaround, and we know of no program that does both.
**Affects:** `lib/dynlib.cyr` up to 6.8.0, on x86_64 Linux, the only target its loader serves. The scope case since 6.7.19, which brought
`alloc_push`. `lib/fdlopen.cyr` is not affected (run).

## Summary

`dynlib_open` describes each loaded library in a 120-byte handle from plain `alloc()` (`lib/dynlib.cyr:836`) and enters it in the static table
`_dynlib_registry` for the life of the process (`:428`). `alloc_reset()`, or the reset of an `alloc_push` scope the call ran in, takes the handles
away, while the table and its count stay. From then on:

- **The same library cannot be loaded again.** `dynlib_open` finds it in the table and returns the old handle as a success. Its fields read 0, so every
  `dynlib_sym` answers 0.
- **Or it is another library.** The next one opened gets the same address for its handle. After a reset, opening libz and then libm returns libz's
  handle: it does not know `cos`, and it answers libz's `crc32`.
- **Another library opens with imports missing.** They are looked up in the table's entries until one answers (`_dynlib_resolve_global`, `:438`). After a
  reset, `dynlib_open("libz.so.1")` reports success with 19 libc functions left at 0, `malloc` and `memcpy` among them.
- **Once the memory is reused**, both read the program's data as a handle. Usually that is a crash, for another library inside `dynlib_open` itself. Data of
  the right shape makes `dynlib_sym` answer an address taken from it (shown with a block filled by hand; the address was not called).

Two more places in the file have the same shape:

- `dynlib_bootstrap_tls` points `%fs` at a 4,096-byte block from `alloc()` (`:951`). After a reset, a libc call that fails writes its `errno` into the
  program's memory: `dup(-1)` changed 4 bytes of a block the program had just taken.
- `dynlib_bootstrap_environ` points libc's `environ` at 16 such bytes (`:1121`). After a reset, libc's `getenv` returned the program's own text.

**Is it the program's fault?** The header of `alloc_reset` warns that it ends every pointer, "including ones the STDLIB itself is holding", and the guide says
the same of library state made inside a scope. But neither `dynlib_open`'s comment nor its reference row says that the loader keeps such a block, the
program need not hold a handle to be hit, and nothing can load that library again. The same mistake was repaired as a defect three times (getenv,
sigil's thread-local block, niyama's memos).

## Reproduction

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/args.cyr"
include "lib/dynlib.cyr"

fn look(lib, sym): i64 {
    var h = dynlib_open(lib);
    print(lib, strlen(lib)); if (h == 0) { println(" not opened"); return 0; }
    print(" opened", 7);
    print(", ", 2); print(sym, strlen(sym));
    if (dynlib_sym(h, sym) != 0) { println(" found"); } else { println(" NOT found"); }
    return 0;
}
fn main(): i64 {
    alloc_init(); args_init();
    var how = atoi(argv(1));
    if (how == 4) {
        var al = arena_allocator(1000000);
        alloc_push(al); look("libm.so.6", "cos"); alloc_pop(); reset_via(al);
        alloc_push(al); memset(alloc(100000), 0x55, 100000); look("libm.so.6", "cos"); alloc_pop();
        println("done"); return 0;
    }
    look("libm.so.6", "cos");
    if (how != 0) { alloc_reset(); }
    if (how == 2 || how == 3) { memset(alloc(100000), 0x55, 100000); }
    if (how == 3) { look("libz.so.1", "crc32"); } else { look("libm.so.6", "cos"); }
    println("done");
    return 0;
}
var r = main();
sys_exit(r);
```

Built with `./build/cycc < dyn.cyr > dyn` in a copy of the 6.8.0 tree:

| Run | Got | Expected |
|---|---|---|
| `./dyn 0`: no reset | `cos` found, found | the same |
| `./dyn 1`: `alloc_reset()`, the same library | found, then opened but `cos` NOT found | found, found |
| `./dyn 2`: the same, memory reused | found, then SIGSEGV (exit 139) | found, found |
| `./dyn 3`: memory reused, another library | found, then SIGSEGV inside `dynlib_open` | found, found |
| `./dyn 4`: a scope for each step, no `alloc_reset()` | found, then SIGSEGV | found, found |

## Proposed fix

Take each handle from a small private mapping of its own (`mmap_anon`, bounded by `ALLOC_MAX`; the file already includes `lib/mmap.cyr`), and leave the
refusal path as it is. A static table of 16 handles would be too small: the registry stops at 16, but `dynlib_open` goes on to open further libraries
and returns working handles for them (22 of 22 in a test). The block behind `%fs` needs a mapping too, one for each call. The 16 bytes for `environ` can be
static; return code 3 of `dynlib_bootstrap_environ` then cannot happen, and its comment changes.

Tried in a copy of 6.8.0: every row above gives the expected result, and `dynlib_init.tcyr` and `fdlopen_dynlib_decline.tcyr` pass.

⚠ The table has one more way to a dead handle, with no reset: `dynlib_close` unmaps the library and leaves its entry (`:1248`). Open, close and open again
returns the old handle, and `dynlib_sym` crashes. The fix above does not touch that; clearing the entry in `dynlib_close` belongs to the same bite.

**Rows**, in a file of their own beside the other `tests/tcyr/crossos/*_survives_alloc_reset.tcyr`: the same library again, another library, the `%fs` block and
`environ`, each after a reset and a planted block, and open – close – open.

## Workaround

Make every `dynlib_open` and `dynlib_bootstrap_*` call inside `alloc_push(fl_allocator())` … `alloc_pop()` (6.7.21, `lib/freelist.cyr` included), before any
thread starts: after that `alloc_push` answers -1 and redirects nothing.
