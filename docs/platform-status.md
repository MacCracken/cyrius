# Platform status

What works on which platform now. What a release changed is in the [CHANGELOG](../CHANGELOG.md), sizes, counts and the
results of the last release are in [`development/state.md`](development/state.md), and what is planned is in the
[roadmap](development/roadmap.md).

[Where the compiler runs](#where-the-compiler-runs) · [What it writes](#what-it-writes) ·
[Each platform](#each-platform) · [How it is checked](#how-it-is-checked) ·
[The bytecode machine](#cyrius-x-guest-contract-cxvm)

## Where the compiler runs

Cyrius installs on each of these, and the compiler rebuilds itself there to the same bytes.

| Platform | Format | Threads | Vectors |
|---|---|---|---|
| Linux x86_64 | ELF | yes | SSE, AVX2 |
| Linux aarch64 | ELF | yes | NEON |
| Linux riscv64 (RV64GC) | ELF | yes | one lane after another |
| macOS on Apple silicon | Mach-O | yes | NEON |
| macOS on Intel | Mach-O | yes | SSE, AVX2 |
| Windows x86_64 | PE32+ | yes | SSE, AVX2 |

The seed is a program for x86_64 Linux, so only there can the compiler be derived from it. On the others, a checkout of
cyrius is built with an installed release.

## What it writes

From x86_64 Linux: `cyrius build` with the option in the second column. On another machine it writes programs for that
machine and bytecode, on macOS and Linux also JavaScript, and on aarch64 and riscv64 Linux kernels for that processor. The
rest it refuses.

| Target | Ask with | Program | `--pie` | `shared;` | `object;` | `kernel;` | `--bounds` |
|---|---|---|---|---|---|---|---|
| Linux x86_64 | nothing | yes | yes | yes | yes | yes | yes |
| Linux aarch64 | `--aarch64` | yes | yes | – | – | yes | yes |
| Linux riscv64 | `--riscv64` | yes | yes | – | – | yes | yes |
| macOS, Apple silicon | `CYRIUS_MACHO_ARM=1` and `--aarch64` | yes | always | – | – | – | yes |
| macOS, Intel | `CYRIUS_MACHO=1` | yes | – | – | – | – | yes |
| Windows | `--win` | yes | – (it has ASLR) | – | – | – | yes |
| AGNOS | `--agnos` (`--fae` for its own format) | yes | yes | as Linux | as Linux | – | yes |
| UEFI | `CYRIUS_TARGET_EFI=1` | yes | – | – | – | – | – |
| No operating system | `--target=<machine>-bare-metal-elf` | the [kernel image](#kernels-without-an-operating-system) | x86_64 only | – | – | yes | – |
| Bytecode | `--target=cx` | a `.cyx` for `cxvm` | – | – | – | – | yes |
| JavaScript | `--target=js` | from TypeScript | – | – | – | – | – |

A `–` is refused by name, or means nothing there.

**Dead code.** `cyrius build` leaves out the functions, globals and literals that a program does not use, for every target
but bytecode and an `object;` file. `cycc` started by hand does so with `CYRIUS_DCE=1`.

**Optimized builds.** `cyrius build --release` (6.8.8) acts on programs for Linux x86_64, macOS on Intel and AGNOS.
Every other target takes the option and gives the plain build. The guide:
[*An optimized build*](guides/cyrius-guide.md#an-optimized-build).

## Each platform

### Linux

- No page of a program is both writable and executable. `CYRIUS_WX=0` turns that off.
- **x86_64** is the machine that Cyrius is developed on. `lib/dynlib.cyr`, `lib/fdlopen.cyr` and the libssl backend of
  `lib/tls.cyr` work here only. The library's own TLS works on every platform of the table above.
- **Sound** goes straight to the card (`lib/vani.cyr`), or through the desktop's sound server, PipeWire or PulseAudio, which
  holds the card on most desktops (`lib/vani-pipewire.cyr`, 6.8.9). Elsewhere the open of the second answers -38.
- **aarch64** has a release of its own. x86_64 Linux builds for it with `--aarch64`.
- **riscv64** has a release of its own since 6.8.4, with every program that the aarch64 one has. x86_64 Linux builds for it
  with `--riscv64` since 6.8.2, and runs what it built under `qemu-riscv64`. The base instruction set has no vectors, so a
  vector operation goes one lane after another, and gives x86_64's bits. The guide's *Targeting riscv64 Linux* has the
  rest, and [ADR-008](adr/008-riscv64-target.md) the decisions.

### macOS

- **Apple silicon.** A program calls `libSystem` for the calls that need it and the kernel for the others. macOS kills a
  program without a signature: `cyrius build` signs what it writes, `cycc` started by hand does not.
- **Intel.** A program is static, with no `libSystem` in it. Apple makes no new Intel Macs, but every release is checked on
  one.
- **Reading a directory** with a buffer under 1,048 bytes can end early in `/dev` and `/dev/fd`, with -22 and never with an
  entry twice. `dir_list` has a buffer large enough. See `xgetdents` in the [reference](stdlib-reference.md).

### Windows

- Files, directories, processes, threads, sockets, locks, links and the environment work. The guide's *Targeting Windows
  (PE)* says how each is done, and which calls answer -38.
- **No Linux system file is opened.** Windows takes a path such as `/etc/passwd` on the current drive, where any user may
  create it. So the resolver, the trust store and the hardware queries do not read such files, and a lookup of a user, a
  group or a shadow entry answers -1.
- The language server does not run there.

### AGNOS

The operating system that is written in Cyrius.

- A program is an ELF, or since 6.8.6 a FAE file, AGNOS's own format, when you ask for it: `--fae`, `[build] fae` or
  `CYRIUS_FAE=1`. FAE needs AGNOS 1.59.0. [fae-format.md](fae-format.md) describes it. ⚠ FAE programs have run on AGNOS
  under QEMU, not yet on hardware.
- The library knows the system calls up to AGNOS 1.58.0, `lib/syscalls_x86_64_agnos.cyr`. A call that AGNOS does not have
  answers -38.
- Threads run at the same time on AGNOS 1.58.0 and later. On an older one a thread's body runs inside `thread_create`;
  `THREADS_CONCURRENT` says which.
- Names are looked up since 6.8.8, over the kernel's datagram calls, and by sandhi since 6.8.9. So far that has run against a
  fake kernel, not on AGNOS.

### UEFI applications

`CYRIUS_TARGET_EFI=1 cyrius build` writes a PE32+ application. It is booted under OVMF by the gates. `cyrius sign-efi <pe>
<key.der> <cert.der> <out>` signs one for Secure Boot, and `lib/sigil.cyr` makes the variables that enroll a certificate
(`efi_signature_list_from_cert`, `efi_auth_from_esl`).

### Kernels, without an operating system

`--target=x86_64-bare-metal-elf`, `aarch64-bare-metal-elf` and `riscv64-bare-metal-elf` write an ELF without a system under
it, and `riscv64-bare-metal-bin` the bare image with the 64-byte header that a boot loader reads.

- `[sections] base` sets where the kernel is loaded, `#naked` gives a function no frame, and inline assembly has memory
  fences.
- A module that needs an operating system (`lib/fs.cyr`, `lib/process.cyr`, `lib/net.cyr`) is refused by name.
  `lib/tls_native.cyr` can be part of a kernel.
- A kernel may live in the upper half of the address space. An x86_64 image that is an ELF32, as a plain `kernel;` gives,
  has to end below 4 GiB.
- On riscv64 it runs in supervisor mode over OpenSBI. A `syscall` there takes a trap and never calls the firmware.
- ⚠ The gates boot images for all three under QEMU. No riscv64 image has been started on a board;
  `programs/boot_sbi.cyr` is the one to begin with.

### Bytecode

`--target=cx` writes a `.cyx` file. `cxvm` runs the same file on every platform of the first table.

- **One thread.** `THREADS_CONCURRENT` and `CHAN_BLOCKING` are 0, and `thread_create` answers 0.
- **8 MiB** hold the code, the globals, the heap and the stack. The code may take 4 MiB. The compiler refuses a program
  that does not fit, and `alloc` says when the heap is full.
- **Refused by name:** `lib/tls.cyr`, `lib/tls_native.cyr` and `lib/sigil.cyr`, which are several MB of bytecode.
- **System calls** are those that [`cxvm` serves](#cyrius-x-guest-contract-cxvm). ⚠ It is not a sandbox.

## How it is checked

Before every release the compiler rebuilds itself on real machines, and the whole test corpus runs on each of them.
`scripts/release-gate.sh` does it, and `sh scripts/cross-os-selfhost.sh <host>` does it for one. A test that a machine
cannot run is skipped by name.

| Host | Machine |
|------|-----------|
| (the development machine) | Linux x86_64 |
| `pi` | Linux aarch64, a Raspberry Pi 4 |
| `rv` | Linux riscv64, an Orange Pi RV2. It also installs the release archive, for GitHub has no such machine |
| `ecb` | macOS on Apple silicon |
| `ach` | macOS on Intel |
| `cass` | Windows 11 |

A green CI run is not this check. `CYRIUS_CROSS_OS_FULL=0` runs only `tests/tcyr/crossos/`, the part of the corpus that
is made for this.

## cyrius-x guest contract (cxvm)

**cxvm is an interpreter for bytecode that you trust. It is not a sandbox.** What a program does through the calls below, it
does with the rights of the `cxvm` process. Running a `.cyx` that somebody else made is close to running a native program
of theirs: check where it comes from, and use the system's own means (another user, a container) when it is not yours. The
format has no verifier.

### Memory and control

A program cannot reach the memory of `cxvm` itself. Each of these stops it, with `cxvm: <what> <value> at pc <n>` and exit
code 1:

- a read or write that is not wholly inside its 8 MiB, or that touches the first 8 bytes
- a stack that grows into the heap, a full or an empty data or call stack (524,288 entries each)
- a negative program counter, and a call through a pointer that is not positive
- an instruction that `cxvm` does not know

A program counter at or past the end of the image ends the run.

`brk` works inside the 8 MiB. The heap begins behind the program and stays 1 MiB below the stack; what is left is about 7 MiB
less the size of the program.

### Starting a program

`cxvm prog.cyx a b` gives the program its arguments (`argc()`, `argv(n)`) and its own standard input. `cxvm < prog.cyx`
gives it no arguments and an empty standard input. `cxvm` has no options.

The program sees the environment of `cxvm` on every host, through `getenv` and `env_block`. On Windows a name is found
in upper and lower case alike, as it is natively.

### System calls

The numbers, flags, error numbers and signal numbers are those of x86_64 Linux on every host; `cxvm` translates. A
pointer outside the 8 MiB answers -14, and an empty path -2. **Every call that is not in this table answers -38 and does not
reach the host**: `mmap`, `munmap`, `lstat`, `nanosleep`, a `poll` with descriptors, everything that takes a socket
address, `execve`, and more. `programs/cxvm.cyr` is the authority.

| Calls | Linux | macOS | Windows |
|---|---|---|---|
| `read`, `write`, `open`, `close`, `lseek`, `fsync`, `fdatasync`, `truncate`, `ftruncate`, `access`, `exit`, `exit_group`, `getpid`, `getrandom`, `umask` | yes | yes | yes |
| `mkdir`, `rmdir`, `unlink`, `rename`, `symlink` | yes | yes | yes |
| `clock_gettime` | yes | yes; the clocks of processor time on Apple silicon only | yes, without those clocks |
| `poll(NULL, 0, ms)`, a sleep | yes | yes | yes |
| `stat`, `readlink`, `getdents64`, `wait4`, `fork`, `kill`, `dup`, `dup2`, `flock`, `fchmod`, `fchown`, `getppid`, the four that read the user and group, `sched_yield`, `fcntl` for its commands without a pointer | yes | yes | -38 |
| `mknodat` | yes | a FIFO only | -38 |
| `socket`, `listen`, `unshare`, `timerfd_create`, `epoll_create1` | yes | -38 | -38 |

What to know about them:

- **`stat` on a host that is not x86_64 Linux** fills the mode, the links, the owner, the size and the time of the last
  change. Everything else is 0.
- **On Windows** `access` says whether the name exists, and follows a link, and `umask` changes nothing.
- **`clock_gettime`** of processor time measures the program and the interpreter together. A clock that Linux does not
  have is -22.
- **`getdents64` on macOS** with fewer than 1,048 bytes can end early in `/dev`, and answers -22 under 64 bytes.
- **`F_GETFL` on macOS** reports `O_LARGEFILE` as x86_64 Linux does, but not for a FIFO that was opened by name.
- **`kill` on macOS** answers -22 for a signal that macOS does not have.
- **The library's `mmap_anon`, `fl_alloc` and `thread_create` answer 0** on this target, and `sys_pipe` and `sys_fstat` -38.

### Paths that do not reach the host

- **`/proc`** exists on a Linux host only. On macOS and Windows every path into it answers -2.
- **On Windows** so does every path into a root of Linux: `/bin`, `/dev`, `/etc`, `/lib`, `/lib64`, `/proc`, `/run`, `/sbin`,
  `/sys`, `/tmp` and `/usr`, and a link that points into one. Windows would take it on the current drive, where any user may
  create it (CYRIUS-2026-0055). It holds for every way to write such a path (`/ETC`, `\etc`, `C:/etc`, `/x/../etc`,
  `\\?\C:\etc`), so an absolute path to `C:\dev\proj` is refused too. A relative path reaches the host.

  So on a Windows host a program finds no user database, has no `/tmp`, and `path_which` answers 0.

### Versions

The compiler writes format version 2 since 6.7.20. `cxvm` runs it and version 1. One older than 6.7.20 refuses version 2 by
name, and one older than 6.8.2 gives a program no arguments.

These hold it: `cx_tailcall_and_vm_traps.sh`, `cx_guest_syscall_refusal.sh`, `cx_host_dispatch.sh`, `cx_guest_environment.sh`
and `cx_guest_system_roots.sh` in `tests/gates/codegen/`, and `cx_guest_command_line.sh` in `tests/gates/toolchain/`. The
cross-OS check runs the same programs on every host.

## When you change this page

- Compile and run what a row says, on the machine it speaks of. Do not copy a row, and do not take a CI run for it.
- No sizes or counts here: they are in [`development/state.md`](development/state.md).
- Say what is, and from which version when a reader needs it. How it was is in the CHANGELOG.
