# Cyrius — Apple Silicon (arm64 Mach-O)

This tarball ships the full Apple Silicon toolchain as arm64 Mach-O:
the compiler (`cycc` / `cycc_aarch64`), the `cyrius` build-tool
wrapper, the quality tools (`cyrfmt`, `cyrlint`, `cyrdoc`), the
version manager (`cyriusly`), and the stdlib. The binaries are
cross-built on Linux and **unsigned**; `install.sh` ad-hoc codesigns
each at install time (an unsigned arm64 binary is AMFI-SIGKILL'd on
first exec), and `cyrius build` ad-hoc-signs its own output.

After install, `cyrius build foo.cyr foo && ./foo` works directly.

## Status

macOS on Apple Silicon is a shipped target. At every release the compiler
reproduces itself byte for byte on such a machine, and the whole test corpus
runs there. What each target can do: `docs/platform-status.md` in the
repository.

Cyrius binaries run through `libSystem` via classic dyld binds, use an
mmap-based heap, read command-line args from the Darwin ABI entry
registers, and call out to `_exit` / `_write` / `_read` through a bound
`__got`.

## How it works

### libSystem import layer (v5.5.11–14)

`EMITMACHO_ARM64` embeds a `__DATA_CONST` segment with a `__got`
section holding ten slots — bound by dyld at load time to:

| slot | libSystem symbol          | use                                          |
|------|---------------------------|----------------------------------------------|
| 0    | `_exit`                   | `syscall(60, code)` tail-call                |
| 1    | `_write`                  | `syscall(1, fd, buf, len)` reroute           |
| 2    | `_read`                   | `syscall(0, fd, buf, len)` reroute           |
| 3    | `_malloc`                 | imports-only (reserved for C FFI)            |
| 4    | `_fopen`                  | imports-only                                 |
| 5    | `_pthread_create`         | `syscall(1700, ...)` — `thread_create`       |
| 6    | `_clock_gettime_nsec_np`  | `syscall(228, id, buf)` reroute              |
| 7    | `_fork`                   | `syscall(1701)` — `sys_fork` (6.6.13)        |
| 8    | `___error`                | errno for a failed `_fork` (6.6.13)          |
| 9    | `_pthread_detach`         | `syscall(1702, t)` — `thread_create` (6.7.22) |

Reroutes compile to `adrp x16, __got@PAGE; ldr x16, [x16, #slot*8]; br/blr x16`.
`FIXUP_ADRP_LDR` (v5.5.14) scales the LDR imm12 field by /8 for
non-zero slots.

### Per-OS stdlib dispatch (v5.5.16)

When `CYRIUS_MACHO_ARM=1` is set, `cycc_aarch64` predefines
`CYRIUS_TARGET_MACOS` (instead of `CYRIUS_TARGET_LINUX`). Stdlib
modules dispatch per-OS:

- `lib/alloc.cyr` → `lib/alloc_macos.cyr` (mmap-based, no brk).
- `lib/args.cyr` → `lib/args_macos.cyr` (see argv plumbing below).
- `lib/io.cyr`'s `xflock` calls Darwin's `flock`, whose number and
  operation bits differ from Linux's.

### argv plumbing (v5.5.17)

At LC_MAIN entry the Darwin ABI hands `argc` in x0, `argv` in x1,
`envp` in x2, and `apple[]` in x3. `main_aarch64.cyr` emits an
entry prologue BEFORE any other code runs:

    stp x0, x1, [sp, #-16]!    ; push argc/argv
    mov x28, sp                 ; x28 = base pointer

x28 is callee-saved per AAPCS64 and the cyrius aarch64 backend
doesn't touch it, so the pointer stays durable for the program's
lifetime. `lib/args_macos.cyr` reads x28 via inline asm to expose
`argc()` and `argv(n)` with the same API as the Linux peer — no
`/proc/self/cmdline` reach-around (XNU has no procfs).

## Cross-compiling

Install the Linux x86_64 tarball on a Linux host and run:

    CYRIUS_MACHO_ARM=1 build/cycc_aarch64 < my.cyr > my.macho
    chmod +x my.macho
    scp my.macho apple-silicon-host:/tmp/
    ssh apple-silicon-host 'codesign -s - /tmp/my.macho && /tmp/my.macho'

Tool binaries ship pre-built in this tarball:

    ./cyrfmt file.cyr               # format to stdout
    ./cyrfmt --check file.cyr       # exit 1 if formatting differs
    ./cyrlint file.cyr              # lint warnings
    ./cyrdoc file.cyr               # generate markdown API reference
    ./cyrius vet file.cyr           # scan dependencies

## Known limitations

- `apple[]` is not exposed. The environment is: `getenv` and
  `env_block` (`lib/io.cyr`) read it from the entry stack.
- `_malloc` / `_fopen` are bound at load but have no
  `syscall()`-shape reroute. Reserved for future C-FFI calls.
