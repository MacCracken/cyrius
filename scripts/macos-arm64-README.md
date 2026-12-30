# Cyrius for macOS on Apple silicon

This archive holds the whole Cyrius toolchain for Apple silicon (arm64, Mach-O): the compiler (`cycc`, and the same
program under the name `cycc_aarch64`), the `cyrius` command and every tool it starts, the language server
(`cyrius-lsp`), the version manager (`cyriusly`), the compiler and the virtual machine for portable bytecode (`cycc_cx`,
`cxvm`), and the standard library.

After the install, `cyrius build foo.cyr foo && ./foo` works.

## Signatures

macOS kills an arm64 program that has no code signature as soon as it starts (exit code 137). The programs in this
archive are built on Linux and have none. `install.sh` signs each one on your machine, ad hoc, and `cyrius build` and
`cyrius run` sign what they write.

`cycc` started by hand does not sign its output. Sign it yourself: `codesign -s - ./foo`.

## Status

At every release the compiler reproduces itself byte for byte on an Apple silicon Mac, and the whole test corpus runs
there. What each target can do is in
[docs/platform-status.md](https://github.com/MacCracken/cyrius/blob/main/docs/platform-status.md).

- `apple[]`, the fourth thing macOS hands a program at its start, cannot be read. The arguments can (`argc()` and
  `argv(n)`, `lib/args.cyr`), and so can the environment (`getenv` and `env_block`, `lib/io.cyr`).
- `_malloc` and `_fopen` are bound when a program loads, but nothing calls them.

## How a program runs

**System calls go through `libSystem`.** Every program has a table of ten addresses (`__got`) that `dyld` fills in when
the program loads. These calls use it; every other one is a direct system call.

| Slot | `libSystem` function | Used by |
|------|----------------------|---------|
| 0 | `_exit` | `syscall(60, code)` |
| 1 | `_write` | `syscall(1, fd, buf, len)` |
| 2 | `_read` | `syscall(0, fd, buf, len)` |
| 3 | `_malloc` | nothing |
| 4 | `_fopen` | nothing |
| 5 | `_pthread_create` | `thread_create` |
| 6 | `_clock_gettime_nsec_np` | `syscall(228, id, buf)` |
| 7 | `_fork` | `sys_fork` |
| 8 | `___error` | `sys_fork`, for the reason when it fails |
| 9 | `_pthread_detach` | `thread_create` |

**The library knows the system.** The compiler defines `CYRIUS_TARGET_MACOS`, and a module takes its macOS part by it:
`lib/alloc.cyr` takes `lib/alloc_macos.cyr`, whose heap comes from `mmap`, and `lib/args.cyr` takes
`lib/args_macos.cyr`.

**Arguments.** macOS has no `/proc`. It starts a program with `argc` in x0 and `argv` in x1. The program's first
instructions store both on the stack and keep that address in x28, which compiled code never writes. `argc()`, `argv(n)`
and `getenv` read them there.

## Building for this target on Linux

With the x86_64 Linux install:

```sh
CYRIUS_MACHO_ARM=1 cyrius build --aarch64 my.cyr my.macho
scp my.macho mac:/tmp/
ssh mac 'codesign -s - /tmp/my.macho && /tmp/my.macho'
```
