# The process-tree snapshot does not survive `alloc_reset()`: the next time limit overwrites the program's memory and can kill an unrelated process — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane proc, commit `75682a480`. Every kill lists the processes in a mapping of its own (agent default a7), so two threads whose limits run out together no longer share one list either. Rows: tests/tcyr/crossos/process_tree_survives_alloc_reset.tcyr, tests/data/mutants/process_kill.txt). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on the released 6.8.0, x86_64 Linux.
**Placement:** 6.8.1 — proc lane, wave 1, unit P1 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, from sigil, by a search for further caches of that shape.
**Severity:** High, to judge at triage. The archived issues of this shape were Medium, because only a program that reclaims memory between two of
these calls meets them. That holds here, we know of no such program, and there is a workaround. It is put higher because the effect leaves the
program: a SIGKILL to a process that has nothing to do with it. The second fault below needs no reset, only two threads.
**Affects:** `lib/process.cyr` and its twin in `lib/regression.cyr`, 6.6.8 – 6.8.0, on Linux: x86_64, and aarch64 under qemu-user. The scope case
since 6.7.19, which brought `alloc_push`. By reading, not run: macOS ends a process group and agnos asks its kernel, so neither has the snapshot.

## Summary

To end a command with everything it started, `lib/process.cyr` lists the processes in `_proc_tree`: 102,400 bytes from plain `alloc()`, taken once
(`_proc_tree_ready`, `:627`) and kept in a global for the life of the process. `alloc_reset()`, or the reset of an `alloc_push` scope that the first
kill ran in, hands that memory to the program while the global still points to it. From then on:

1. **The next kill writes over the program's data**: process ids, a directory listing, text from `/proc`. Nothing reports it.
2. **It can kill the wrong process.** For up to five seconds the kill reads the ids back from there (`_proc_snap_sweep`, `:678`), 8 bytes for each
   process that the command had started, and sends them SIGTERM and SIGKILL. If another thread writes to those bytes in that time, its data is
   taken for process ids. An unrelated process of the same user dies, and the command's own leftovers live on.

⚠ By reading, not run: `kill` takes 32 bits of the number (checked with signal 0: `kill(pid + 2^32, 0)` finds the process `pid`). So 4294967295
passes the test `p > 0` and arrives as -1, every process of the user but the program itself, and a number whose low half is 0 arrives as 0, the
program's own group. 6.7.23 closed the first for the pid given to `proc_kill_tree`, not for the ids in the snapshot. **Do not try it.**

What reaches the buffer: a time limit that really ends a command, in `exec_vec` and its relatives, `run`, `wait_pid`, `exec_feed` and the async
verbs, and every `proc_kill_tree`. `async_run_process` copies the ids at once, so there only the first point remains.

**A second fault, without any reset.** The one buffer serves all threads. When the time limits of two threads run out together, each overwrites the
other's list. Two threads, six rounds, commands that start three processes each: 12 to 18 of the 36 processes were still running afterwards. One
thread alone leaves none.

**Is it the program's fault?** The header of `alloc_reset` warns of pointers that the stdlib holds. But a program cannot see this one, the scope case
calls no `alloc_reset()`, and the same mistake was repaired as a defect of cyrius three times (getenv, sigil's thread-local block, niyama's memos).

## Reproduction

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/string.cyr"
include "lib/vec.cyr"
include "lib/args.cyr"
include "lib/thread.cyr"
include "lib/process.cyr"

# A command that its time limit stops, with a process of its own left to stop as well.
fn cut(script): i64 {
    var v = vec_new();
    vec_push(v, "/bin/sh"); vec_push(v, "-c"); vec_push(v, script);
    print("exec_vec answers ", 17); print_num(exec_vec(v)); println("");
    return 0;
}

# A block of the program's own, and how much of it is no longer what was written.
fn mine(n): i64 { var p = alloc(n); memset(p, 0x55, n); return p; }
fn check(p, n): i64 {
    var i = 0; var bad = 0;
    while (i < n) { if (load8(p + i) != 0x55) { bad += 1; } i += 1; }
    print("changed bytes ", 14); print_num(bad); print(" of ", 4); print_num(n); println("");
    return 0;
}

var _data = 0; var _word = 0; var _stop = 0;
fn writer(arg): i64 {                                # another thread, at work on the program's block
    while (_stop == 0) { var i = 0; while (i < 64) { store64(_data + i * 8, _word); i += 1; } syscall(7, 0, 0, 1); }
    return 0;
}

fn main(): i64 {
    alloc_init(); args_init();
    var how = atoi(argv(1));
    var N = 1000000;
    proc_set_timeout_ms(200);
    if (how == 1) {                                  # alloc_reset() between two time limits
        cut("sleep 9 & sleep 9");
        alloc_reset();
        var p = mine(N); cut("sleep 9 & sleep 9"); check(p, N);
    }
    if (how == 2) {                                  # no alloc_reset(): one scope per step
        var al = arena_allocator(2 * N);
        alloc_push(al); cut("sleep 9 & sleep 9"); alloc_pop(); reset_via(al);
        alloc_push(al); var q = mine(N); cut("sleep 9 & sleep 9"); check(q, N); alloc_pop();
    }
    if (how == 3) {                                  # control: nothing is given back
        cut("sleep 9 & sleep 9");
        var r = mine(N); cut("sleep 9 & sleep 9"); check(r, N);
    }
    if (how == 4) {                                  # a thread keeps the number argv(2) in the reused block
        _word = atoi(argv(2));
        cut("sleep 9 & sleep 9");
        alloc_reset();
        _data = mine(N);
        var t = thread_create(&writer, 0);
        cut("trap '' TERM; sleep 9 & while :; do sleep 1; done");
        _stop = 1; thread_join(t);
    }
    return 0;
}
var r = main();
sys_exit_group(r);
```

Built with `./build/cycc < tree.cyr > tree` in a copy of the 6.8.0 tree:

| Run | Got | Expected |
|---|---|---|
| `./tree 1`: `alloc_reset()` between two time limits | 102 of the block's bytes changed (varies a little with the ids) | 0 |
| `./tree 2`: a scope for each step, no `alloc_reset()` | 102 changed | 0 |
| `./tree 3`: nothing given back | 0 changed | 0 |
| `sleep 60 & ./tree 4 $!`: a thread at work on the block | the `sleep 60` is killed (status 137), and the command's own `sleep 9` lives on | the reverse |

⚠ Give `./tree 4` only the id of a process started for the purpose, and put no other data in that block.

## The same shape beside it

- `_regression_tree_pids`, `_regression_tree_dbuf`, `_regression_tree_cbuf` (`lib/regression.cyr:392`) and `_regression_termed` (`:689`), the twin in the
  test library. `regression_run_with_timeout` changed 102 bytes after a reset, 0 without.
- `_proc_sr_pre` (`lib/process.cyr:906`), the children to spare when an adoption window closes. A reset inside the window ended a child that should
  have been spared. Only the CLI's batch runner opens one, and the CLI never reclaims memory.

## Proposed fix

Give each kill a snapshot of its own. `_proc_kill_begin` takes the 102,400 bytes from a private mapping (`mmap_anon`, bounded by `ALLOC_MAX`, as
`_args_map` in `lib/args.cyr` is) into the `snap` word that its state already has, and `_proc_kill_finish` unmaps it. `lib/async.cyr` then needs no copy.
That closes both faults. Moving the one buffer out of the heap closes only the first: with that, 18 of 36 processes still ran on.

The adoption window's buffers and the four of `lib/regression.cyr` can stay for the life of the process, in the same kind of mapping. Static storage or
`fl_alloc` will not do in `lib/regression.cyr` as it stands: neither can be refused through `ALLOC_MAX`, and
`tests/gates/memory/harness_alloc_refused.sh` turns red. In `lib/process.cyr`, `fl_alloc` would add about 21 KB to a program; the mapping adds nothing.

A bound `p > 1 && p <= 0x7FFFFFFF` in `_proc_snap_sweep` would cost nothing and close the 32-bit case whatever is in the list.

Tried in a copy of 6.8.0 without that bound: every row above gives the expected result, no process is left with two threads, and the 24 existing tests
that cover these modules pass on x86_64 Linux as before. The full `check.sh` was not run.

**Rows**, in a file of their own beside the other `tests/tcyr/crossos/*_survives_alloc_reset.tcyr`: a planted block that no kill changes, a scope for each
step, a reset inside an adoption window, `regression_terminate_children`, and two threads whose limits run out together.

## Workaround

Since 6.7.21, before the first reset and before any thread starts: `alloc_push(fl_allocator())`, one command that its time limit really ends (or one
`proc_kill_tree`), `alloc_pop()`. ⚠ A command that finishes in time does not take the buffer, and the defect stays. It does not help against the
second fault.
