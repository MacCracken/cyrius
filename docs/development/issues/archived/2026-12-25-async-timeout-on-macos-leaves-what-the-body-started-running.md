# `async_timeout` on macOS ends the body's process alone: what the body had started lives on — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D6, answer 1 below). The program below exits 0 on ecb and ach: the body runs in a session of its own, and at the limit `proc_kill_tree` ends it and all it started, with a TERM and some 5 s later a KILL. Two things met on the way are repaired: a body that has closed its descriptors is held to the limit, and a command that makes its process group only after its TERM is ended with it. What starts a session itself inside the body is out of reach on macOS, as before. Rows: `async_macos_verbs.tcyr`, `deadline_ends_late_child.tcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, answered: the user took answer 1 (2026-12-25): as on Linux.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, by unit R2 of the 6.8.4 lane refac and its review; the repro was run again in the lane's fix step
**Severity:** Medium: a process nobody waits for, left running past the limit that was to end it
**Affects:** both Macs. The lane refac did not cause it: `lib/async_macos.cyr` did the same before its commits.
Linux and agnos end the whole tree. Windows has no fork: `async_timeout` answers -1 there and runs nothing.

## Reproduction

A body that forks a child of 4 s, under a limit of 300 ms. The program exits 1 when the grandchild is still alive 200 ms after
`async_timeout` has answered.

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/chrono.cyr"
include "lib/async.cyr"
var pf: i64[1];
fn body(x): i64 {
    var p = sys_fork();
    if (p == 0) { sleep_ms(4000); sys_exit(0); }
    store64(&pf, p);
    sys_write(load32(x + 4), &pf, 8);
    sleep_ms(4000);
    return 5;
}
fn main(): i64 {
    alloc_init();
    var pp[8];
    sys_pipe(&pp);
    var r = async_timeout(&body, &pp, 300);
    var g[8];
    sys_read(load32(&pp), &g, 8);
    sleep_ms(200);
    var alive = sys_kill(load64(&g), 0);
    println("async_timeout: ");
    fmt_int(r); println(" kill(grandchild, 0): "); fmt_int(alive); println("");
    if (alive == 0) { sys_kill(load64(&g), 9); return 1; }
    return 0;
}
var e = main();
sys_exit(e);
```

| host | `async_timeout` | `kill(grandchild, 0)` | exit |
|---|---|---|---|
| wanted | -1 | -3 (no such process) | 0 |
| ecb (macOS arm64) | -1 | 0: it is alive | 1 |
| ach (macOS x86_64) | -1 | 0: it is alive | 1 |
| pi (aarch64 Linux) | -1 | -3 | 0 |
| rv (riscv64 Linux) | -1 | -3 | 0 |

## Cause

At the deadline `lib/async_macos.cyr`'s `async_timeout` does `sys_kill(pid, 9)` on the forked child and reaps it. Linux's
(`lib/async.cyr`) calls `proc_kill_tree(pid, ..)` since 6.6.11: TERM to the tree, a grace of 5 s, KILL to what is left. macOS has
no /proc to walk, so `proc_kill_tree` there means the child's process group, and this child leads none.

`docs/stdlib-reference.md` says "the child is ended" and the comment above the macOS fn "the child is SIGKILLed and reaped", so
neither tells the difference. `tests/tcyr/concurrency/async_timeout_result.tcyr` has the grandchild row for Linux;
`tests/tcyr/crossos/async_macos_verbs.tcyr` has none.

## The question for the user

May the body of `async_timeout` run in a session of its own on macOS?

1. Yes: the forked child calls `sys_setsid()` before the body, as `async_run_process`'s child does there, and the deadline calls
   `proc_kill_tree`, as Linux does. The body then has no controlling terminal: a Ctrl-C at the terminal no longer reaches it, and
   what it reads from `/dev/tty` fails. It gets a TERM and up to 5 s before the KILL, where it gets a KILL at once now, so
   `async_timeout` can answer up to 5 s after its limit, as on Linux.
2. A process group without a new session: the terminal stays, but the body is a background job of it, and reading the terminal
   stops it. lib/ has no wrapper for `setpgid` today.
3. No: the difference stays, and the reference and the comment say so.

The row: the program above as a group of `async_macos_verbs.tcyr`, the grandchild gone after `async_timeout` answers -1.
