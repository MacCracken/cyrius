# On Windows `mmap_file_ro` and `mmap_file_rw` answer a mapping of zeros instead of the file — RESOLVED

> ✅ **RESOLVED in v6.8.3** (unit M1, commit `f10e2e741`; `sys_mmap` in `1bc57fb35`). The two read the file into memory of their own on Windows, and `cyr_mmap` and
> `sys_mmap` answer -38 for a file. The program below exits 0 on all five hosts. Rows: `tests/tcyr/crossos/mmap_files.tcyr`, and its PE build under wine in
> `tests/gates/platform/pe_mmap_reads_file.sh`.

**Status:** ✅ **RESOLVED in v6.8.3** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-23 on 6.8.1, on Windows 11 (cass) and under wine.
**Placement:** 6.8.3 — unit M1 of the stdlib review's S1 ([stdlib-review.md](../../stdlib-review.md) § *S1, as scoped*) — never 7.x.
**Discovered:** 2026-12-23, by the scoping of S1.
**Severity:** Medium. A silent wrong value: the call answers an address, and every byte read there is 0.
**Affects:** Windows, every version with `lib/mmap.cyr`'s PE arm. Linux and macOS map the file; agnos and cx refuse.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/mmap.cyr"
fn main(): i64 {
    alloc_init();
    var fd = file_open("m_probe.txt", O_RDWR | O_CREAT | O_TRUNC, 420);
    file_write(fd, "cyrius!!", 8);
    var p = mmap_file_ro(fd, 8);
    if (p <= 0) { println("refused"); return 2; }
    fmt_int(load8(p)); print("\n", 1);          # 99 is 'c'
    if (load8(p) == 99) { return 0; }
    return 1;
}
var r = main(); syscall(60, r);
```

x86_64 Linux prints 99 and exits 0. Built with `CYRIUS_TARGET_WIN=1` it prints 0 and exits 1, on cass and under wine.

## Root cause

`cyr_mmap` (`lib/mmap.cyr:28`) makes system call 9 on Windows, which is routed to `VirtualAlloc`: it reserves fresh, zeroed memory and
never looks at the fd or the offset. A bad fd is not noticed either.

## Proposed fix

`cyr_mmap` with an fd and no `MAP_ANONYMOUS` answers -38 on Windows, as `cyr_mprotect` does. `mmap_file_ro` and `mmap_file_rw` take an
anonymous mapping there and fill it from offset 0 of the file, read whole, with the fd's position put back; 0 on any failure.

## Acceptance

The program above exits 0 on every host that maps files. A `tests/tcyr/crossos/` row for both fns, a bad fd and a length past the
file's end, on all five hosts; a mutant that drops the read.
