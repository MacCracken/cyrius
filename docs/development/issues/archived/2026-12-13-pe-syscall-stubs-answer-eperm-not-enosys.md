# Nine PE syscall stubs answer -1 (EPERM) where the guide says a wrapper with no route declines with -38 — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane rpe, wave 2; commits `23dccfc85`, `6297acaa1`, `d381424a8`, `f551bd499`: the filed repro gives the decided result and its regression rows pin it — the user's D17 (2026-12-13). CHANGELOG [6.7.20] § PE — `#pe_import` honours its DLL (D13), EFI refuses non-kernel32 reroutes (D14), the stubs answer -38 (D17))

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — verified 2026-12-13 on the 6.7.20 sys lane tree (branch l6720-sys), under wine.
**Placement:** 6.7.20 — repair release 2 (rpe lane, wave 2, unit R3; filed at the wave-1 integration, 2026-12-13) — never 7.x.
**Decision (user, 2026-12-13, at the wave-1 integration):** D17 — The stubs answer -38; the guide was right.
**Discovered:** 2026-12-13, by the 6.7.20 sys lane (unit S2, adding `sys_fchdir` / `sys_dup` to the PE peer at -38
beside `sys_chdir` at -1), confirmed by the lane's review.
**Severity:** Low. It is a silent wrong value against the documented contract: a caller that branches on the
errno reads EPERM ("not permitted") where the call does not exist on the target. A caller testing `< 0` (the
stdlib's own: `lib/regression.cyr`, `lib/pam.cyr`) behaves the same either way.
**Affects:** cyrius 6.7.19 and the 6.7.20 lane tree; `lib/syscalls_windows.cyr` (the standalone PE peer) only.
**Needed the user's decision** (answered above): which side is wrong. Changing the stubs to -38 changes what a valid program computes
(a caller testing `== -1` stops matching); changing the guide sentence keeps PE's -1 as the documented contract for
these nine. Either answer is a one-commit fix.

## Summary

`docs/guides/cyrius-guide.md`, in the private-alias-band paragraph, says: "⭐ A stdlib wrapper with no route
declines in the HOST's numbering: -78 on both Macs (Darwin's ENOSYS; Darwin's 38 is ENOTSOCK), -38 on Linux,
Windows, agnos and cx." Nine PE stubs do not. Each is `return 0 - 1;`:

| Line | Stub | Its comment's reason |
|------|------|----------------------|
| 524 | `sys_chdir(path)` | no SetCurrentDirectoryW reroute ("the same honest degrade xstat and xrmdir already make") |
| 532 | `sys_fchownat(dirfd, path, uid, gid, flags)` | no POSIX uid/gid model |
| 596 | `sys_fork()` | no fork(); the CLI spawns via CreateProcessW |
| 598 | `sys_execve(path, argv, envp)` | no execve |
| 600 | `sys_waitpid(pid, status_ptr, options)` | no POSIX waitpid |
| 618 | `sys_kill(pid, sig)` | no POSIX signals |
| 632 | `sys_pipe(fds)` | no anonymous-pipe reroute ("fail closed with -1 so a caller's `< 0` path runs") |
| 667 | `sys_getppid()` | no parent pid on Windows |
| 745 | `sys_socketpair(domain, type, protocol, fds)` | no socketpair primitive |

Meanwhile the same peer's newer stubs answer -38: `sys_fchdir` and `sys_dup` (6.7.20), `sys_dup2`, `sys_statfs` /
`sys_fstatfs`, the mount API (6.7.20), and the fifteen 6.7.9 calls the guide names ("PE and agnos decline all
fifteen with -38"). So one peer answers two different errnos for the same condition, "this call has no route on
Windows", depending on which release added the stub.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
var r = sys_chdir("/");
syscall(SYS_EXIT, 0 - r);
```

Built with `CYRIUS_TARGET_WIN=1 ./build/cycc < repro.cyr > repro.exe` (compile rc 0, no warning) and run under
wine (private prefix): **exit 1**. The guide's contract gives exit 38. The same program with `sys_fchdir(3)` in
place of `sys_chdir("/")` exits 38, as documented.

## Acceptance

- The user decides which side changes.
- If the stubs change: all nine answer -38, each comment says so, a `tests/tcyr/crossos/` PE group asserts the nine
  values (the `pe_decline_peers` shape), and the CHANGELOG / `ecosystem-migration.md` name the changed value for a
  caller testing `== -1`.
- If the guide changes: the sentence names PE's -1 stubs as the exception (or the nine by name), and a gate pins
  the split so a new PE stub cannot pick either value by accident.
