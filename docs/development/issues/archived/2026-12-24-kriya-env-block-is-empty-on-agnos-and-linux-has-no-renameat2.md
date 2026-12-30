# `env_block` answers 0 on agnos, and Linux has no `renameat2` wrapper — RESOLVED

> ✅ **RESOLVED in v6.8.7**, all three asks. `env_block` answers the environment on agnos, built once from the staged `envp` (`tests/gates/platform/agnos_peer_fake_kernel.sh`). `sys_renameat2` with `RENAME_NOREPLACE`, `RENAME_EXCHANGE` and `RENAME_WHITEOUT` is there on every target: Linux and macOS have the call, Windows, agnos and cx answer -38, a file system without the flag -22 (Linux) or -45 (macOS). `sys_umask` answers the old mask; on Windows and agnos it is 0. Companions: `crossos/syscalls_renameat2.tcyr`, `crossos/syscalls_umask.tcyr`.

**Status:** ✅ **RESOLVED in v6.8.7** (see the banner). Was: 🟡 **OPEN** — filed by kriya 1.9.5 from its hardening pass; both read and measured on 6.7.24. Read again 2026-12-29 on 6.8.6: all three asks stand.
**Placement:** 6.8.7 (the user, 2026-12-29)
**Severity:** Low. Each has a workaround in kriya; both are per-target code a program should not carry.

## 1. `env_block` has no agnos arm

`lib/io.cyr`'s `env_block(lenp)` returns 0 under `CYRIUS_TARGET_AGNOS`, although the kernel stages the environment on the entry stack (agnos 1.43.2) and
`getenv` reads it there through `_agnos_getenv`. So a program can read a variable whose name it knows, and cannot list them, copy them for a child, or count
their size.

```cyrius
fn main(): i64 {
    var n = 0;
    var b = env_block(&n);
    if (getenv("PATH") != 0) { if (b == 0) { return 1; } }   # agnos: 1. Linux: 0.
    return 0;
}
var r = main();
sys_exit_group(r);
```

What needs it: `env` with no command (print everything), `env NAME=V CMD` and `xargs` / `find -exec` (hand the environment on, and know its size against the
kernel's 1,024-byte blob). kriya walks the entry stack itself for this (`src/lib/argbatch.cyr`, `src/cmd/env.cyr`).

**The ask:** the agnos arm answers the block `getenv` reads, as `KEY=VALUE` strings with a NUL after each, built once from the staged `envp`, as the macOS arm does.

## 2. No wrapper for `renameat2`

`sys_renameat` replaces an existing name and cannot be told not to. `RENAME_NOREPLACE` is the only race-free way to rename a file that must not land on another
(`mv -n`, and setting a backup aside), so kriya makes the call by number, per architecture:

```cyrius
#ifdef CYRIUS_ARCH_AARCH64
var r = syscall(276, olddirfd, oldpath, newdirfd, newpath, 1);
#endif
#ifndef CYRIUS_ARCH_AARCH64
var r = syscall(316, olddirfd, oldpath, newdirfd, newpath, 1);
#endif
```

**The ask:** `sys_renameat2(olddirfd, oldpath, newdirfd, newpath, flags)` in `lib/syscalls_linux_common.cyr`, with `RENAME_NOREPLACE`, `RENAME_EXCHANGE` and `RENAME_WHITEOUT`,
beside the `symlinkat` / `readlinkat` / `fchmodat2` wrappers of 6.7.22. ⚠ A filesystem that does not know a flag answers `-EINVAL`, which a comment there should say: the caller
falls back to a check and a plain rename.

## 3. No wrapper for `umask` either

`mkdir -m`, `mkdir -p` and `cp` read and set the file mode creation mask. The number differs per architecture, and the x86-64 one is another call on aarch64
(95 there is `waitid`), which is the mistake a wrapper prevents:

```cyrius
#ifdef CYRIUS_ARCH_AARCH64
return syscall(166, mask);
#endif
#ifndef CYRIUS_ARCH_AARCH64
return syscall(95, mask);
#endif
```

**The ask:** `sys_umask(mask)` in the per-architecture syscall files beside `sys_chmod`, answering the old mask. agnos has no permission bits: 0 there.
