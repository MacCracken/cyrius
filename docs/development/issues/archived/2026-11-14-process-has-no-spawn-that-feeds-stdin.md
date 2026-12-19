# lib/process.cyr has no spawn that feeds the child's stdin while reading its stderr — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane walk, wave 1; commit `f471a5cd0`, with the review fixes `6427fbc9f`, `8724f8532` and `cc99c6012`. `exec_feed(args, data, n, err_buf, err_cap, err_len_out, status_out)`, the filed signature, runs on Linux, macOS, Windows and agnos (kernel 1.57.9 or later); on cx it answers -1, since cxvm starts no process. A call was refused before: `undefined function 'exec_feed'`. The filing's four cases hold at their filed sizes: 1 MiB of input is read whole; 4 MiB to a child that exits without reading leaves the parent alive; 300 KB of stderr with 1 MiB of input does not deadlock; a death by signal reports 137 and the signal bit. The four points: input and stderr move together; the parent holds the stdin pipe's read end while it writes, so SIGPIPE is never raised and no signal state is touched; the child's exit ends the call, not the end of its stderr; a bare name is looked up on PATH and the child gets this process's environment. No user decision was needed. Agent defaults: stdout is dropped (the filing allowed /dev/null or a buffer), the answer is the input bytes the child's stdin took, -1 when nothing ran, and the deadline is the captures' idle one (agnos has none). Not added, because the verb does not need them: the `SYS_RT_SIGPENDING` / `SYS_RT_SIGTIMEDWAIT` names, a public `_read_environ_envp`, and `O_CLOEXEC` / `sys_dup2` / `sys_execve` on agnos, so a bundle that keeps its own spawn still finds those three undefined there. Not run: a real agnos kernel (its syscalls are checked against a fake one) and the reporter's own `capture.tcyr` (its cases were rebuilt from this text). Rows: tests/tcyr/crossos/exec_feed.tcyr (49 passed on x86_64, ecb, ach and pi; 45 on cass and wine; 2 on cxvm), one row each in exec_child_signal_state.tcyr and process_capture_closed_std_fds.tcyr, and tests/gates/platform/exec_feed_contract.sh with 8 mutants RED. CHANGELOG [6.7.22] § The stdlib pass P3 - print and walk syscalls, and exec_feed, WK-4)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — cyrius 6.7.18, read 2026-11-14.
**Placement:** 6.7.22 — process: a spawn that feeds stdin (picked at the open, 2026-12-18; wave 1, lane walk, unit K2) — never 7.x.
**Filed:** 2026-11-14, by **selah** (Rust → Cyrius port, M5: the clipboard; ledger L3 in
`selah/docs/development/selah-port-plan.md` §6).
**Affects:** `lib/process.cyr`. Every consumer that pipes data into a tool (`wl-copy`, `xclip`, `gpg`, `zstd`, a
formatter).
**Severity:** Medium for selah: copying a screenshot to the clipboard means writing the image to `wl-copy` or `xclip`
on stdin. selah carries its own spawn (`selah/src/spawn.cyr`) until the stdlib has one.

## Summary

`run`, `spawn`, `exec_capture*` and `exec_env*` cover a child's stdout and exit status, with the deadline and death
signal of 6.6.6–6.6.11. None of them gives the child a stdin to write to. A consumer that needs one rebuilds fork,
pipes, `dup2`, `execve`, PATH lookup, the environment and the child's signal reset, and then has to get four things
right that the stdlib already knows about:

1. **Deadlock.** Writing stdin while the child fills its stderr pipe blocks both. The writes and the stderr reads
   have to be interleaved (a poll loop), or the write done from another thread (Rust's `Command` users do that).
2. **SIGPIPE.** A child that exits before reading all of its input makes the next write raise SIGPIPE, which ends the
   parent. The parent has to block SIGPIPE around the writes and take the one raised off its pending set before
   restoring the mask. On aarch64 a raw `rt_sigtimedwait` (137) inside an `#ifdef CYRIUS_ARCH_AARCH64` region is
   renumbered (the compiler warns: no 1000+N alias for it), so selah takes it off with a `signalfd` through
   `sys_signalfd` instead. There are no `SYS_RT_SIGPENDING` / `SYS_RT_SIGTIMEDWAIT` names or wrappers.
3. **Background children holding the pipes.** `wl-copy` and `xclip` fork a process that keeps serving the selection
   and inherits the pipes, so the parent must not wait for stderr EOF, only for the exit status.
4. **PATH lookup and the environment.** `exec_*` take a full path and an explicit environment; a tool named by its
   bare name, run with this process's environment (`_read_environ_envp` is private), needs both.

## Proposed

A verb in `lib/process.cyr` along the lines of

```cyrius
# Run argv (argv[0] looked up on PATH) with data[0..n) on stdin, stdout to /dev/null or a buffer, stderr kept up to
# err_cap bytes; wait for the exit only. Fills status_out like exec_capture_status.
fn exec_feed(args, data, n, err_buf, err_cap, err_len_out, status_out): i64
```

honouring `proc_set_timeout_ms`, with the four points above handled inside. selah's `_sl_spawn_feed` is one
implementation (a poll loop, SIGPIPE blocked and consumed through a signalfd, no wait for EOF), tested in
`selah/tests/capture.tcyr` on x86_64 and under qemu-aarch64: a 1 MiB input read whole, a 4 MiB input to a child that
exits without reading (the parent survives), a 300 KB stderr flood with 1 MiB of input (no deadlock), a signal death.

## Reproduction

`selah/tests/capture.tcyr`, the `spawn:` groups.

## Data point: soorat, 2026-12-03 (x86_64-agnos)

soorat's `screenshot` profile (its Cyrius port, M8 part e: `soorat/docs/development/port-parity.md` §1.30, ledger
row L34) takes selah 1.0.2's core bundle for `copy_to_clipboard`, so it carries selah's `src/spawn.cyr`. `cyrius
distlib` then reports three names undefined on x86_64-agnos for `dist/soorat-screenshot.cyr`: `O_CLOEXEC`, `sys_dup2`
and `sys_execve`. `syscalls_x86_64_agnos.cyr` defines none of them, and selah's own bundles report the same three. A
stdlib `exec_feed` that covers AGNOS would let selah drop its spawn, and the bundle would build for every target.
