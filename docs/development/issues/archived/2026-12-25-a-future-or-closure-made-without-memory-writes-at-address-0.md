# Calling an `async fn`, or making a closure that captures, writes through address 0 when the heap refuses — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D5, answer 2: the program stops with a message). The programs below write *out of memory: a Future's object* or *out of memory: a closure's environment* to stderr and exit with 70 (the text and the code are an agent default, a10) on every target; cx has no `await` in a body and refuses the first by name, as before. A kernel image halts its core, a UEFI image returns 70 to the firmware. Rows: `future_closure_no_memory_stops.sh`, `closure_no_memory_stops.tcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, answered: the user took answer 2 (2026-12-25): the program stops with a message.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, by unit C1 of the 6.8.4 lane coro and its review; the repros were run again in the lane's fix step
**Severity:** Medium: a crash where the caller could test the result for 0
**Affects:** every `async fn`, a coroutine or not, and every closure with a capture; 6.8.3 does the same

## Reproduction

Build with `CYRIUS_ASYNC=1`.

```cyrius
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/async.cyr"
fn np(): i64 { return 0; }
async fn f(a) { var z = await np(); return a; }
fn main(): i64 { alloc_init(); ALLOC_MAX = 0; var C = f(1); return C == 0; }
syscall(60, main());
```

A closure does the same, without `async`:

```cyrius
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
fn main(): i64 { alloc_init(); var k = 3; ALLOC_MAX = 0; var g = |x| x + k; return g == 0; }
syscall(60, main());
```

| | exit |
|---|---|
| wanted | 1: the value is 0 |
| both programs, 6.8.3's compiler on x86_64; the lane's on x86_64, aarch64 (qemu) and riscv64 (qemu) | 139 |
| the first with `async fn f(a) { return a; }` (no `await`), the same four | 139 |

## Cause

The Future's constructor (src/frontend/parse/fn/def.cyr, `# obj = alloc(_obj_bytes)`) stores `alloc`'s answer in a slot and
writes `obj[0] = &f$impl` through it without a test. The closure's (src/frontend/parse/expr/factor.cyr, `cl_alloc_fi`) does
so with its environment.

## The question for the user

`alloc` answers 0 when it cannot, and the library hands that on. Two answers:

1. The constructor answers 0 before its first store. `future_force(0)` is 0 already; what `future_pending(0)`, `await` of it,
   `async_spawn_future` and a call through a closure that is 0 do has to be settled with it.
2. It stops the program by name ("out of memory: a Future's object"), for a value nobody tests is the usual case.

Either adds a test and a branch to every `async fn` called and every capturing closure made: every such program's bytes change.
