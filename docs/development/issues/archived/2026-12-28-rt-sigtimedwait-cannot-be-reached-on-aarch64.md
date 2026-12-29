# `rt_sigtimedwait` cannot be reached on aarch64: no `SYS_` name, no row for 128, no alias for 137 — RESOLVED

> ✅ **RESOLVED in v6.8.6.** `SYS_RT_SIGTIMEDWAIT` and `SYS_RT_SIGPENDING` are in both Linux peers and riscv64's, with `sys_sigtimedwait(set, info, timeout)` and `sys_sigpending(set)`. The filed program, with the name, exits 13 on x86_64, aarch64 and riscv64, and `-strace` shows `rt_sigtimedwait`. The aarch64 peer spells it 128, x86_64's number, with a row 128 → 137 below statfs's, not the private alias 1137 that is proposed below: the native 128 is `restart_syscall`, which no program calls, so the raw `syscall(128, …)` of the first row is right too. A raw 127 warns with the name to spell. `rt_sigpending` is its native 136, which no row takes. Not done: `rt_sigqueueinfo`, which nobody has asked for. macOS declines both with -78, Windows, agnos and cx with -38. Rows: `tests/tcyr/crossos/signal_timer_helpers.tcyr`. CHANGELOG [6.8.6].

**Status:** ✅ **RESOLVED in v6.8.6** (see the banner). Was: 🟡 **OPEN** — reproduced on 6.8.5, 2026-12-28. The renumbering is as the guide has it; what is missing is a way to the call.
**Placement:** 6.8.6, as a gap in `lib/`, which is always repaired when it is met (the user's rule of 2026-10-09). Was: unpinned, for the user to place.
**Discovered:** 2026-12-28 while cylander got its clipboard (0.2.0, on 6.7.24)
**Severity:** Medium: a hard failure with a known workaround. A SIGPIPE that the program meant to take ended it
**Affects:** 6.7.24 (as a variable, the way cylander had it) and 6.8.5 (every form below), Linux aarch64 under qemu 11.2.0.
x86_64 is right. Not run on hardware

## Summary

The guide gives three ways to a system call: its `SYS_*` name, its x86_64 number, or `1000+N` for the native one. For
`rt_sigtimedwait` (x86_64 128, aarch64 137) none exists. Neither Linux peer names it. 128 has no row, so on aarch64 it is
`restart_syscall`. 137 is the x86_64 number of `statfs` and becomes 43. The chain has no 1137.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
fn main(): i64 {
    var set[8];
    var info[128];
    var now: i64[2];
    now[0] = 0;
    now[1] = 0;
    store64(&set, 0x1000);                        # SIGPIPE, 13
    sys_sigprocmask(0, &set, 0);                  # SIG_BLOCK
    sys_kill(sys_getpid(), 13);                   # pending from here on
    return syscall(128, &set, &info, &now, 8);    # rt_sigtimedwait: the signal's number, 13
}
sys_exit_group(main());
```

Expected: exit **13** on both. x86_64: 13. On aarch64, by `qemu-aarch64 -strace`:

| written as | message at build | what ran | exit |
|---|---|---|---|
| `syscall(128, …)` | none | `restart_syscall(…)` = -38 | 218 |
| `syscall(137, …)`, a literal under `#ifdef CYRIUS_ARCH_AARCH64` | *renumbered → 43 (statfs); no 1000+N alias exists for native rt_sigtimedwait* | `statfs("", …)` = -2 | 254 |
| `var nr = 128;`, set to 137 under that guard, `syscall(nr, …)` | none | `statfs("", …)` = -2 | 254 |
| `syscall(SYS_RT_SIGTIMEDWAIT, …)` | refused: undefined variable, on x86_64 too | | |

The second row's message is right and says what is missing. `--strict` adds nothing to a number outside of such a region.

## Root cause

- `src/backend/common/syscall_rows.cyr:156`, `SYSX_ROW(S, 137, 43, SXR_RENUM)`: right for `statfs`, and it takes the native number.
- No row makes 137, and no `SYS_*` in `lib/syscalls_x86_64_linux.cyr` or `lib/syscalls_aarch64_linux.cyr` has the call. A number
  that neither peer names gets no diagnostic (the guide's rule 2).

Its neighbours have the same gap. `rt_sigqueueinfo` (129 / 138): a native 138 ran `fstatfs`. `rt_sigpending` (127 / 136): 136 arrives
today, because no row has claimed it, which is what rule 3 warns of.

## Proposed fix

As 6.6.8 did for `chroot`, `unshare` and six more:

1. `SYS_RT_SIGTIMEDWAIT` and `SYS_RT_SIGPENDING` in both Linux peers, with a wrapper each. On aarch64 through a private alias, as
   `SYS_SIGNALFD4 = 1074` is: 1137 → 137 (below the 137 → 43 row, or that takes it again) and 1136 → 136.
2. `rt_sigqueueinfo` with them or not: nobody here has asked for it.

`lib/tls.cyr` (`_tls_sigpipe_hold`, `_tls_sigpipe_release`) writes a raw 127 and 128. It is compiled for x86_64 only, so it is right, but
it is where cylander took the pattern from, and the names would make it safe to copy.

## Acceptance

The program above with the name exits 13 on x86_64 and aarch64, `-strace` shows `rt_sigtimedwait`, and `statfs_family_routed.sh` still
passes.

## Consumer-side workaround

A `signalfd` takes a pending signal as well, and has its name on both. It exits 13 on x86_64 and aarch64 with 6.8.5:

```cyrius
var fd = sys_signalfd(0 - 1, &set, 0x80800);      # SFD_CLOEXEC | SFD_NONBLOCK
sys_read(fd, &info, 128);                         # ssi_signo is the first u32
sys_close(fd);
```

cylander 0.2.0 has this in `src/clipboard.cyr`, `cyl__pipe_write`. It still asks with a raw 127 / 136 whether one was pending before.
