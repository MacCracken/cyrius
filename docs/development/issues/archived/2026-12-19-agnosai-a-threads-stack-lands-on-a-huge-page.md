# A thread's stack lands on a huge page, and its first push zeroes 2 MiB: `mmap_stack` sets no `MAP_STACK` — RESOLVED

> ✅ **RESOLVED in v6.7.22** (the integration, commit `c529397c1`: `mmap_stack` in `lib/thread.cyr` passes `MAP_STACK` on Linux, for `thread_create` and `thread_create_detached` alike; on Darwin the constant is 0. The acceptance, a thread started and joined 20,000 times on a quiet box (Linux 7.3.8, Ryzen 7 5800H, min of 5 runs): 85.7 µs with huge pages `always` and 37.7 µs with them off before, 37.6 µs and 37.8 µs after. Row: `tests/gates/concurrency/thread_stack_no_huge_page.sh`, which reads `nh` in the mapping's VmFlags, with one mutant. Linux before 6.7 ignores the flag). CHANGELOG [6.7.22]

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: open — fixed on 6.7.22's branch (`c529397c1`), archived when it ships
**Placement:** 6.7.22 — the stdlib pass P2b, thread lifetimes
**Filed by:** agnosai, 2026-12-19 (its 2.7.3, looking for why a benchmark of one crew read 505 µs or 773 µs)
**Affects:** `lib/thread.cyr`'s `mmap_stack`, cyrius 6.7.18 as pinned; 6.7.21's reads the same. Linux 6.7 and later, where
`/sys/kernel/mm/transparent_hugepage/enabled` is `always`.
**Severity:** performance. About 50 µs for each `thread_create` on the machine below. No wrong result.

## What happens

`mmap_stack` maps `THREAD_STACK_SIZE + THREAD_GUARD_SIZE`, 2 MiB and a page, `MAP_PRIVATE | MAP_ANONYMOUS`. Since 6.7 Linux
lines an anonymous mapping of 2 MiB or more up with a huge page. With huge pages `always`, the thread's first push then
faults in a whole one, which the kernel zeroes, and `munmap` gives it back when the thread ends.

Whether the mapping can be lined up depends on what else is mapped, so a program pays it or does not by accident. One
sleeping thread made ours not pay, and 256 MiB more heap made it pay again.

## Without cyrius

`mmap` of 2 MiB + 4 KiB, a write to its last page, `munmap`, 20,000 times, best of five, gcc -O2, Linux 7.3.8, x86_64:

| flags | a stack |
|---|---|
| `MAP_PRIVATE \| MAP_ANONYMOUS` | 58.3 µs |
| the same and `MAP_STACK` (0x20000) | 7.6 µs |

## With it

One agnosai crew of ten tasks, four at a time, a thread each. Two builds of the same source against 6.7.18, which differ in
this flag alone. Each row is a process of its own, best of seven, interleaved:

| | as it is | with `MAP_STACK` |
|---|---|---|
| nothing else in the process | 745 µs | 504 µs |
| one sleeping thread beside it | 489 µs | 478 µs |

Page faults go from 15 a crew to 20 and kernel time from 837 to 516 µs: fewer, larger faults cost more. With huge pages off
for the process (`prctl(PR_SET_THP_DISABLE)`) every arrangement we tried read 508 to 539 µs.

## Ask

`MAP_STACK` in `mmap_stack`'s flags on Linux. Since 6.7 the kernel takes it to mean no huge page for that mapping
(`VM_NOHUGEPAGE`), and before 6.7 it does nothing. glibc passes it for the stacks it maps.

## Acceptance

A row that creates and joins a thread some thousands of times reads the same with huge pages `always` and `never`.
