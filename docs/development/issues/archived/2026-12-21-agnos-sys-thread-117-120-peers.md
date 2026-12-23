# `lib/syscalls_x86_64_agnos.cyr` has no `thread_create`#117 / `thread_exit`#118 / `futex`#119 / `thread_self`#120 peers, and `lib/thread_agnos.cyr` is still serial — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane agnos, commits `1cc78866c`, `f463c4246`. `sys_thread_create`, `sys_thread_exit`, `sys_futex` and `sys_thread_self` are in the peer, and threads, the mutex, the blocking channel and thread-local slots run at the same time on agnos 1.58.0 and later; an older kernel keeps the serial body, from one binary (agent default a8). The filed thrx.cyr passes its 30 phases on 1.58.0 and 1.58.2 under qemu, with 4 CPUs and with 1; no physical agnos machine was run. Rows: tests/gates/platform/agnos_threads.sh). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — filed by agnos (2026-12-21). agnos has assigned and built the numbers in its 1.58.0 cut, where they
are gated (`scripts/smoke/thread-ring3-smoke.sh`). Do not mint them here before agnos's `1.58.0` tag.
**Placement:** 6.8.1 — agnos lane, wave 1, unit A1 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Where:** `lib/syscalls_x86_64_agnos.cyr` (the `SysNrAgnos` constants after `SYS_BOOT_KERNEL`, and the wrappers);
`lib/thread_agnos.cyr`, `lib/thread_local.cyr` and `lib/sync.cyr` (the agnos arms).
**Affects:** cyrius **6.7.24** (agnos's pin). The calls exist from agnos **1.58.0**.
**Severity:** **medium.** The kernel half of agnos's issue `2026-12-21-ring-3-has-no-threads-so-a-server-answers-one-client-at-a-time`
is done and no program can use it: `THREADS_CONCURRENT` is 0, so hoosh still answers one request at a time and thoth's worker
runs inline.

## The ask

```
SYS_THREAD_CREATE = 117;   # thread_create(desc, 40) → tid (≥ 1) / -1 bad descriptor or the process is ending / -11 no free slot
SYS_THREAD_EXIT   = 118;   # thread_exit() — ends the calling thread, never returns
SYS_FUTEX         = 119;   # futex(uaddr, op, val, timeout_ms) → WAIT: 0 / -11 / -110 / -1 · WAKE: how many
SYS_THREAD_SELF   = 120;   # thread_self(op, val) → op 0: tid · op 1: set the FS base, 0 / -1 · op 2: read it
```

Then `lib/thread_agnos.cyr` as a real peer with `THREADS_CONCURRENT = 1` on a kernel that has the calls, and the serial body it
has today on one that does not. Names are suggestions.

## The contract (agnos `docs/development/agnos-userland-abi.md` rows 117–120 and § 4.12 — authoritative)

- **`thread_create`**: `desc` is five u64: entry, stack top, argument, FS base (0 = none), address of a u32 tid word (0 =
  none). The thread starts at `entry` with `rsp` = the stack top **exactly**, `rdi` = the argument, every other register 0.
  There is no return address. A cyrius fn wants `rsp` ≡ 8 (mod 16) at its first instruction, so pass `top - 8` for a
  16-aligned `top`, and never return from it.
- **Join**: the kernel writes the tid to the tid word before the thread can run, and at `thread_exit` stores 0 there and wakes
  every waiter. `while (load32(w) != 0) { futex(w, WAIT, load32(w), -1); }`. After it reads 0 the kernel touches none of the
  thread's memory, so the joiner may free or reuse the stack.
- **Detached**: a thread that frees its own stack has to `munmap` it and then `thread_exit` without touching memory in between
  (two `syscall` instructions back to back). Neither call uses the user stack.
- **`exit`#0 ends every thread.** So does a fault. The last `thread_exit` ends the process with status 0.
- **`futex`**: 4-aligned u32, private to the process. -11 the word was not `val`, -110 timed out, 0 woken (may be spurious).
  `a4` is the timeout in ms, < 0 for none; always pass it.
- **FS base**: the first thread starts with 0. `thread_self(1, block)` sets it, so `thread_local.cyr`'s `%fs` path works as on
  Linux with that call in place of `arch_prctl`. A `fork`#96 child keeps its creator's.
- **`mmap`#27 hands out 2 MB units.** One mapping per stack costs 2 MB a thread; carving stacks out of one mapping costs far less.
- 48 slots are shared by every process and thread on the machine. -11 is an answer a pool has to expect.
- `munmap`#28 answers -1 for a range that another thread's system call is using.

**Probe:** `syscall(120, 0, 0, 0, 0) >= 0`. An unknown number answers -1, so every kernel before 1.58.0 answers -1.

## What else the switch to real threads touches here

`lib/alloc.cyr`'s `_threads_active` lock, `lib/sync.cyr`'s agnos arm (its cell never waits today), the serial channel ring and
the `CHAN_BLOCKING = 0` contract, and every "agnos is one thread" shortcut: `grep -n "AGNOS" lib/*.cyr`.

## Reproduction

agnos `tests/thread/thrx.cyr` is a complete ring-3 program over the raw numbers (create, join, a futex mutex, thread pointers,
every way such a process ends). It builds with 6.7.24 and passes on agnos 1.58.0 at `-smp 1` and `-smp 4`.
