# The stdlib wraps none of Linux's fd-based mount API (`fsopen` / `fsconfig` / `fsmount` / `move_mount` / `open_tree`) — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane sys, wave 1; commits `44f0710d2`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § System wrappers — statfs fields, sys_fchdir, the fd-based mount API)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-12-06.
**Placement:** 6.7.20 — repair release 2 (sys lane, wave 1, unit S1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Filed:** 2026-12-06, from yukti's 2.4.1 P(-1) audit (findings I024 and I163).
**Severity:** Low (feature gap). Nothing breaks today. But a consumer that needs a mount which cannot be redirected
between its check and the mount has no wrapper to call. The first-party rule against raw `syscall()` leaves it no
other route.
**Affects:** cyrius 6.7.18. `lib/syscalls_linux_common.cyr` has no wrapper; `lib/syscalls_macos.cyr`,
`lib/syscalls_windows.cyr` and `lib/syscalls_x86_64_agnos.cyr` have no declining arm.

## Summary

`sys_mount` (mount(2), `lib/syscalls_linux_common.cyr:470`) is the stdlib's only mount entry point. It resolves the
target path again at call time. A check-then-mount on a path therefore has two holes:

- a window between the check and the mount;
- a symlinked ancestor of the target, which is followed with no race at all.

yukti's `storage_mount` is that shape: it validates the string, `lstat`s the final component, `mkdir`s, then calls
`mount(2)`. Its audit measured the final-component swap winning 265 of 3,000 attempts.

Linux 5.2+ closes this with the fd-based mount API: the mount is built on file descriptors and attached to a
directory fd the caller opened and checked. On 6.7.18 the stdlib has none of it:

```
$ grep -nE 'fn sys_(fsopen|fsconfig|fsmount|move_mount|open_tree)\b' lib/*.cyr
$                                   # nothing; no SYS_* constant names them either
```

The numbers are the same on x86_64 and aarch64. These calls are past 424, where the syscall table is shared across
architectures, so ESYSXLAT's x86-number translation leaves them unchanged:

| call | number (x86_64 = asm-generic) |
|---|---|
| `open_tree(dfd, path, flags)` | 428 |
| `move_mount(from_dfd, from_path, to_dfd, to_path, flags)` | 429 |
| `fsopen(fsname, flags)` | 430 |
| `fsconfig(fd, cmd, key, value, aux)` | 431 |
| `fsmount(fd, flags, attr_flags)` | 432 |

(`/usr/include/asm/unistd_64.h:345-349`, `/usr/include/asm-generic/unistd.h:765-773`.)

## Why a consumer cannot work around it

The first-party standard forbids raw `syscall(N, …)` and `syscall(SYS_*, …)` in consumers. yukti's CI rejects any
site, and has allowed none since 2.3.17. A local `SYS_FSOPEN` declaration would also shadow the stdlib's per-target
values program-wide, which yukti's stdlib-name gate refuses.

So yukti's roadmap item "open_tree(2) + move_mount(2) atomic mount path" cannot be built on 6.7.18. Until the
wrappers exist, yukti can pin the target through `/proc/self/fd/<fd>` of an `O_DIRECTORY | O_NOFOLLOW` open, which
needs only existing wrappers. That is a workaround, though, not the API the kernel provides for this.

## Proposed fix

Five wrappers in `lib/syscalls_linux_common.cyr`, named `SYS_*` constants, and a declining arm on every other peer,
the way `sys_mount` declines (macOS `-78`, Windows and agnos `-38`):

```
fn sys_fsopen(fsname, flags): i64
fn sys_fsconfig(fd, cmd, key, value, aux): i64
fn sys_fsmount(fd, flags, attr_flags): i64
fn sys_move_mount(from_dfd, from_path, to_dfd, to_path, flags): i64
fn sys_open_tree(dfd, path, flags): i64
```

Optionally, the constants a caller needs to use them. Values are from `/usr/include/linux/mount.h` and were checked
on this host:

| name | value |
|---|---|
| `FSOPEN_CLOEXEC`, `FSMOUNT_CLOEXEC` | 1 |
| `FSCONFIG_SET_FLAG` / `FSCONFIG_SET_STRING` / `FSCONFIG_CMD_CREATE` | 0 / 1 / 6 |
| `MOUNT_ATTR_RDONLY` / `_NOSUID` / `_NODEV` / `_NOEXEC` | 1 / 2 / 4 / 8 |
| `MOVE_MOUNT_F_EMPTY_PATH` | 4 |
| `OPEN_TREE_CLONE` | 1 (`OPEN_TREE_CLOEXEC` is `O_CLOEXEC`) |

Program-wide globals win by last definition, so new public constants need names no consumer already uses. A scan
of the folded libraries before naming them would settle that.

## Consumer side

yukti — `docs/development/roadmap.md`, 2.5.0 "open_tree(2) + move_mount(2) atomic mount path"; yukti
`docs/audit/2026-12-06-audit.md` I024 / I163.
