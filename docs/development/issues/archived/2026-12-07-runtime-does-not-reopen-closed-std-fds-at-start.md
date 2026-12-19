# The runtime never reopens a closed fd 0, 1 or 2 at start, even in a set-id exec — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane sys, wave 1; commit `cfc763fb1`; `bd6cc3961` and `51999342f` are two gates that read the entry code. Judged a vulnerability at the 6.7.22 wave-1 integration: CYRIUS-2026-0059, P2. When the kernel sets AT_SECURE, the entry code of every Linux executable (x86_64 and aarch64, static, `--pie`, cyrld-linked) opens `/dev/null` on each closed fd 0, 1 or 2 before any initializer runs, and exits 127 when it cannot. The filed repro in a real set-id exec, on x86_64 and on pi, exited 2 with fd 2 closed and left LOG LINE in the file; it exits 3 and the file is empty. An ordinary start still exits 2 under `2>&-`, as under libc, and issues no syscall more. Agent default a6 (2026-12-18), not the user's decision. The test is AT_SECURE alone; the filing's alternative, comparing real and effective ids, is not used. A cyrld-linked program has to be relinked. NOT covered: macOS, which the filing left unchecked. cyrius adds no check there, and a real set-id test needs root on a Mac. Rows: tests/tcyr/crossos/secure_start_std_fds.tcyr (15) and tests/gates/platform/secure_exec_reopens_std_fds.sh, which rebuilds three mutants each run. CHANGELOG [6.7.22] § Clocks, the at-family, the set-id start and RFC 3339, SY-5, SY-7, SY-8)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07 (x86_64 Linux; aarch64 under qemu-user).
**Placement:** 6.7.22 — clocks, syscall wrappers, start-up, RFC 3339 (picked at the open, 2026-12-18; wave 1, lane sys, unit S2) — never 7.x.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit (sakshi `docs/audit/2026-12-07-2.6.1-audit.md`,
check 8).
**Severity:** Medium. Security hardening, exploitable only under specific conditions. A set-id cyrius
program started with fd 2 closed writes its stderr into the first file it opens, with its own
privileges. glibc and musl close this hole for set-id execs; cyrius does not. No exploit against a
shipping program was built.
**Affects:** cyrius 6.7.18 executables on Linux ELF (x86_64, aarch64). The Mach-O, PE and agnos landings
were not checked.

## Summary

A cyrius executable's entry is a jump to its top-level code. Nothing before that code checks fds 0-2.
If the process starts with one closed, the next `open` returns that number:

- fd 2 closed: every write to stderr goes into the file.
- fd 1 closed: every write to stdout goes into the file.
- fd 0 closed: reads of stdin read the file.

For an ordinary program, libc behaves the same way. For a set-id exec it does not. From their sources
(not run here):

- glibc calls `__libc_check_standard_fds` (`csu/check_fds.c`) when `__libc_enable_secure` is set. It
  reopens a closed fd 0 on `/dev/null` write-only and fd 1 / fd 2 read-only, so stray I/O fails. If
  that open fails, it aborts.
- musl's `__init_libc` (`src/env/__libc_start_main.c`), on `AT_SECURE` or a uid/gid mismatch, polls
  fds 0-2 and opens `/dev/null` for each one that reports `POLLNVAL`.

An unprivileged user can run a set-id cyrius program with `2>&-`. Its diagnostics, often holding
argv text, then land in a file it opened as root. This is the classic closed-std-fd attack on set-id
binaries.

cyrius has set-id consumers. `docs/development/threat-model.md:28` names shakti as one. shakti
0.7.2 (`f04d26d`) writes argv text to fd 2 (`src/cli.cyr:92-94`), opens root-owned files
`O_WRONLY | O_CREAT | O_TRUNC` (`src/timestamp.cyr:183-184`), and has no fd 0-2 guard in `src/`.
Whether one run reaches both the open and a later stderr write was not analysed. sakshi's default
log target is fd 2.

## Reproduction

`repros/2026-12-07-runtime-does-not-reopen-closed-std-fds-at-start.cyr` opens `./fd2-out.txt` for
writing, writes `LOG LINE\n` to fd 2, and exits with the fd the open returned.

```
$ cyrius build 2026-12-07-runtime-does-not-reopen-closed-std-fds-at-start.cyr fd2
$ cyrius build --aarch64 2026-12-07-runtime-does-not-reopen-closed-std-fds-at-start.cyr fd2-a64
$ ./fd2; echo "exit=$?"; wc -c < fd2-out.txt
LOG LINE
exit=3
0
$ ./fd2 2>&-; echo "exit=$?"; cat fd2-out.txt
exit=2
LOG LINE
$ qemu-aarch64 ./fd2-a64 2>&-; echo "exit=$?"; cat fd2-out.txt
exit=2
LOG LINE
```

Expected, for a set-id exec: the open returns 3 and the stderr write goes to `/dev/null`, as under
glibc or musl. For a non-set-id exec, today's behaviour matches libc.

Not run: a real set-id exec. Making one needs root, because a set-id binary owned by its runner gets
no `AT_SECURE`.

## Root cause

There is no such step in the start code. The x86_64 ELF landing is `src/main.cyr`: the initial `jmp`
over fn bodies is emitted at `:1220`. The first top-level code is `_tl_enum_inits` at `:1498`, then
`EMIT_GVAR_INITS` at `:1518` / `:1532`. aarch64 uses `src/main_aarch64.cyr:272-317` and
`src/main_aarch64_native.cyr:245-273`, with the same order.

A top-level initializer such as `var log = file_open(...)` runs inside `EMIT_GVAR_INITS`, before
`main()`. So a guard written as the first line of `main()` is too late for it.

## Proposed fix

In executable mode only, emit a check at the landing, before `_tl_enum_inits`. Object and shared mode
run inside a host process that owns its own fds.

1. Decide whether this is a secure exec: `AT_SECURE` (23) in the auxv, or real ≠ effective uid or gid.
   The auxv sits on the entry stack after envp, so no `/proc` read is needed.
   `lib/fdlopen.cyr:372` `_fdlopen_secure_exec` already makes the same test from `/proc/self/auxv`.
2. If it is, run `fcntl(fd, F_GETFD)` for fd 0, 1 and 2. On `EBADF`, open `/dev/null` with
   `O_NOFOLLOW`: write-only for fd 0, read-only for 1 and 2, as glibc does. If that open fails, exit
   non-zero.

Gate it on secure exec, as both libcs do. Run unconditionally, it would add three syscalls to every
start and change the premise of gates that run programs with std fds closed on purpose, such as
`tests/gates/toolchain/cli_child_redirect_closed_std_fds.sh`.

## Consumer-side workaround

A set-id program can run the same check itself as its first top-level statement, ahead of any
initializer that opens a file. A library cannot do it for its users. sakshi documents the gap
(audit check 8, and roadmap § "Blocked on cyrius").
