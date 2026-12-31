# Development Tools — Linux (x86_64 development and verification host)

What to install on the Linux machine where cyrius is built, cross-compiled and checked, and what runs without which package. The
machine it is measured on is anshan: **Arch Linux** (`pacman`). The `apt` names are for Ubuntu: the aarch64 host `pi` (26.04) and
GitHub's Linux runners (`ubuntu-26.04`).

Two things make a fault on another platform cheap to find, so install them first:

- **The other targets' programs run here.** `qemu-user` runs the aarch64 and riscv64 compilers and `wine` runs `cycc.exe`, so a
  compiler that miscompiles itself is found again in seconds, without a round trip to `pi`, `rv` or `cass`.
- **Every target's code can be read here.** `llvm-objdump` disassembles x86-64, aarch64, riscv64, PE and Mach-O.

## Install

Arch:

```sh
sudo pacman -S --needed \
  qemu-user qemu-system-x86 qemu-system-aarch64 qemu-system-riscv wine llvm binutils gcc clang gdb \
  lldb openssh python python-yaml vim file coreutils diffutils cpio parted mtools edk2-ovmf \
  openssl curl git tar gzip rustup nodejs mpfr
rustup default stable
```

Ubuntu / Debian:

```sh
sudo apt-get install -y \
  qemu-user qemu-system-x86 qemu-system-arm qemu-system-riscv wine llvm binutils gcc clang gdb lldb \
  openssh-client python3 python3-yaml xxd file coreutils diffutils cpio parted mtools ovmf openssl \
  curl git tar gzip rustup nodejs libmpfr-dev
rustup default stable
```

- **On a machine that gates releases every one of these is required.** A gate whose tool is missing ends as a SKIP, and
  `release-gate.sh` refuses every SKIP (*What the gates need*, below).
- `xxd` comes with `vim` on Arch. `tinyxxd` has it too, and cannot be installed beside `vim`.
- On an older Ubuntu / Debian the package `qemu-user-static` names its programs `qemu-aarch64-static`; this page's commands
  call `qemu-aarch64`, which `qemu-user` has.
- The compiler itself is no package: `sh bootstrap/bootstrap.sh` makes it from the seed (`seed → cybs → cycc`).

**For the comparisons, not for the gates:** `go` and `zig` (beside gcc, clang and Rust) build the other languages' rows of
[size-comparisons.md](../size-comparisons.md), and `re2` is Google's library, which niyama's RE2 engine is compared with. On Arch
each is a package of that name.

## What each tool is for

| Tool | Package (Arch / apt) | By hand | Check |
|---|---|---|---|
| `qemu-aarch64`, `qemu-riscv64` | `qemu-user` | Run a program or a compiler of that target. Some tests cannot pass under it: *Local self-host repro* and *riscv64*, below | `qemu-aarch64 --version` |
| `qemu-system-x86_64`, `-aarch64`, `-riscv64` | `qemu-system-x86`, `qemu-system-aarch64` / `qemu-system-arm`, `qemu-system-riscv` | Boot a kernel. The riscv64 machine starts under OpenSBI, which its package pulls in (`qemu-system-riscv-firmware` / `opensbi`). Ctrl-A X ends a machine that does not power off | `ls /usr/share/qemu/opensbi-riscv64-generic-fw_dynamic.bin` |
| `wine` | `wine` | Run a Windows program or `cycc.exe` | `wine --version` |
| `llvm-objdump` | `llvm` | Disassemble any target. For riscv64 name the extensions, or every float instruction reads `<unknown>`: `llvm-objdump -d --mattr=+m,+a,+f,+d`. binutils' `objdump` refuses riscv64 here ("can't disassemble for architecture UNKNOWN") | `llvm-objdump --version` |
| `llvm-mc` | `llvm` | Assemble one instruction to its word (*riscv64*, below) | `llvm-mc --version` |
| `objdump`, `readelf`, `nm` | `binutils` | Read an x86-64 ELF | `objdump --version` |
| `gdb`, `lldb` | `gdb`, `lldb` | Debug a program; without one, [crash-localization.md](crash-localization.md) names the function | `gdb --version` |
| `ssh`, `scp` | `openssh` / `openssh-client` | The five verification hosts: `ecb`, `ach`, `cass`, `pi`, `rv` | `ssh -V` |
| `python3` with PyYAML | `python python-yaml` / `python3 python3-yaml` | Check `.github/workflows/*.yml` | `python3 -c "import yaml"` |
| `file`, `xxd` | `file`, `vim` / `file`, `xxd` | See what format a file is | `file --version` |
| `curl` | `curl` | Reach the GitHub API (`gh` is not used in this project) | `curl --version` |

## What the gates need

Read over every file that check.sh and the release gate run (6.8.7). "base" is in a minimal install. The last column is what
happens without the tool. **SKIP** is one rule: the gate names each part that did not run, runs the rest, and exits 77 (a red row
in the rest is still exit 1). check.sh then ends `GREEN, with N gate(s) SKIPPED` and exits 0, and step 3 of `release-gate.sh` is
RED for every SKIP that `RG_SKIP_ALLOW` does not name. It names none.

| Package (Arch / apt) | Tools | What runs them | Missing → |
|---|---|---|---|
| `qemu-user` | `qemu-aarch64` | about 165 gates that run a program built for aarch64 | SKIP |
| `qemu-user` | `qemu-riscv64` | the `tests/gates/platform/riscv64_*.sh` gates that run a program, the `rv64` row of the gates that read `tests/gates/drivers.inc`, `qemu_corpus_runs.sh`, `cli_riscv64_target.sh` and the gates that run the riscv64 CLI, the two gates of the riscv64 archive | SKIP; `qemu_corpus_runs.sh` and `cli_riscv64_target.sh` run nothing |
| `qemu-user` | `qemu-x86_64` | seven gates that run a program on an older CPU model (`simd_avx2_os_check.sh`) or count its system calls (`freelist_large_block_maps_once.sh`) | SKIP |
| `qemu-system-x86` | `qemu-system-x86_64` | `scripts/qemu-boot-gate.sh` (boots the `kernel;` build and reads `AGNOS` on its serial line), `dce_kernel_compaction_boots.sh`, `kernel_upper_half_boots.sh`, the boot rows of `dce_drops_dead_globals.sh`, `dce_drops_dead_literals.sh` and `zero_globals_memory_only.sh`, the driver's EFI rows (`programs/checks/platform_efi.cyr`), the opt-in row 4 of `alloc_first_chunk_small_board.sh` | SKIP; under `CYRIUS_REQUIRE_BOOT=1`, which CI sets, the boot gates FAIL |
| `qemu-system-aarch64` / `qemu-system-arm` | `qemu-system-aarch64` | `mem_chunks_bare_metal_aarch64.sh`, `aarch64_kernel_fn_address.sh`, `kernel_upper_half_boots.sh`, and rows of `future_closure_no_memory_stops.sh` and `zero_globals_memory_only.sh` | SKIP, as above |
| `qemu-system-riscv` | `qemu-system-riscv64`, OpenSBI | `scripts/qemu-boot-gate.sh` (`programs/boot_sbi.cyr`, the ELF and the flat file), `riscv64_kernel_boots.sh`, `mem_chunks_bare_metal_riscv64.sh`, `kernel_upper_half_boots.sh`, a row of `future_closure_no_memory_stops.sh` | SKIP, as above; shapes and headers are still checked |
| `wine` | `wine`, `winepath`, `wineserver` | about 170 gates that run a Windows build | SKIP |
| `llvm` | `llvm-objdump` | about 15 gates, `float_temporaries_in_xmm.sh` and `lazy_init_release_fence.sh` among them | FAIL or SKIP, by gate |
| `llvm` | `llvm-mc` | `riscv64_identity.sh`, `riscv64_core.sh`, `riscv64_asm_arms.sh`, `asm_mnemonics_whole.sh` | SKIP; most run their other rows |
| `binutils` | `objdump`, `readelf`, `ld` | `objdump` in about 40 gate files, `readelf` in 13, `ld` in `dyn_checked.sh` | FAIL or SKIP, by gate |
| `gcc` | `gcc`, `cc` | `call_site_stack_alignment.sh` and `ffi_stack_protected_extern_c.sh` (gcc); `default_named_args_checked.sh`, `header_spellings_and_size.sh` and the oracles `f64_fmod_glibc_oracle.sh`, `exp_polyfill_mpfr_oracle.sh`, `f64_fma_no_fma3.sh` (any C compiler). `scripts/install.sh` builds the dlopen helper with it into check.sh's own `CYRIUS_HOME`: the libssl tests, the live TLS row and `tls_libssl_hostname_binding.sh` need that helper | SKIP |
| `mpfr` / `libmpfr-dev` | `mpfr.h`, `libmpfr` | `exp_polyfill_mpfr_oracle.sh` | SKIP |
| `clang` | `clang` | `header_spellings_and_size.sh` (the aarch64, Darwin and Win64 rows) | SKIP |
| `rustup` (then `rustup default stable`) | `rustc` (on PATH or in `~/.cargo/bin`) | the five oracles `derive_debug_rustc_oracle.sh`, `f32_parse_rustc_oracle.sh`, `f64_rust_surface_oracle.sh`, `float_shortest_rustc_oracle.sh`, `float_text_rustc_oracle.sh`; step 3c of `release-gate.sh` runs their mutants | SKIP |
| `nodejs` | `node` | `emit_js_runs_under_node.sh` runs what `--emit-js` writes | SKIP |
| `parted`, `mtools`, `edk2-ovmf` / `ovmf` | `parted`, `mformat` / `mcopy` / `mmd`, `OVMF_CODE.4m.fd` and `OVMF_VARS.4m.fd` | the driver's EFI rows boot an EFI image | SKIP. ⚠ They read OVMF at Arch's path, `/usr/share/edk2-ovmf/x64/`; Ubuntu's `ovmf` installs elsewhere, so there they SKIP |
| `cpio` | `cpio` | the opt-in row 4 of `alloc_first_chunk_small_board.sh` (`CYRIUS_ALLOC_VM=1`) | FAIL when the row is asked for |
| `diffutils` (base on Ubuntu) | `diff`, `cmp` | byte-for-byte comparisons all over the gates | FAIL, or SKIP where a gate looks for them first |
| `python` / `python3` | `python3` | about 20 gates, `sign-efi-gate.sh`, `cycc_parser_fuzz.sh` and `recursion_depth_bounded.sh` among them | FAIL or SKIP, by gate |
| `openssl` | `openssl` | `sign-efi-gate.sh` (an independent judge of the signature that `cyrius sign-efi` makes) and the TLS gates that talk to its `s_server` | SKIP |
| `vim` or `tinyxxd` / `xxd` | `xxd` | `macos_tarball_ships_release_scripts.sh` (the macOS archive builders read Mach-O magic with it) | SKIP |
| `file` | `file` | `ci_installs_the_release_tarball.sh`, `aarch64_tarball_ships_release_bins.sh`, the image row of `riscv64_core.sh` | SKIP |
| `git` | `git` | about 50 gates (the deps and lock rows, `removed_symbol_census.sh`, …) | FAIL or SKIP, by gate |
| `tar`, `gzip` | `tar`, `gzip` | the gates of the release archives | SKIP |
| `openssh` / `openssh-client` | `ssh`, `scp` | step 4 of `release-gate.sh` (`scripts/cross-os-selfhost.sh`) | step 4 RED |
| base (`coreutils`, `util-linux`, `findutils`, `procps`, `gawk` / `mawk`, `sed`, `grep`, `bash`) | `timeout`, `sha256sum`, `od`, `mkfifo`, `stat`, `setsid`, `setarch`, `setpriv`, `unshare`, `mount`, `find`, `xargs`, `ps`, `awk`, … | everywhere | FAIL |

`tests/gates/toolchain/deps_relock_refused.sh` also wants one installed cyrius older than 6.6.4 and SKIPs without it:
`cyriusly install 6.6.3`, then `cyriusly use <the current version> --global` (an install switches the active version).

No gate reads another project's checkout (`tests/gates/toolchain/gates_read_only_the_tree.sh` refuses one).

### The network

**A box that gates releases needs outbound TCP to 1.1.1.1:443.** The check driver's row `TLS live` (`_tls_live_gate`,
`programs/checks/services.cyr`) makes one TLS connection there through libssl and the dlopen helper. When the address does not
answer in 3 s the row is a SKIP, and step 3 of `release-gate.sh` is RED. `tests/tcyr/crypto/tls_native_realpeer.tcyr` dials it
too, and without it leaves its live rows out and says so inside the test (exit 0). The TLS gates run against an OpenSSL
`s_server` on this machine.

## Building for every target from here

Each target has its own driver file, so the source changes with the target and not only the environment variable
(`scripts/build-macos-*-tarball.sh` and `scripts/cross-os-selfhost.sh` hold the right pairs):

| Target | From the repo root |
|---|---|
| aarch64 ELF | `cat src/main_aarch64.cyr \| build/cycc > cc_a64 && chmod +x cc_a64` is the cross compiler; `cat src/main_aarch64_native.cyr \| ./cc_a64 > cycc_a64` the compiler that runs on aarch64 and ships (`build/cycc-native-aarch64`) |
| riscv64 ELF | `cat src/main_riscv64.cyr \| build/cycc > cc_rv && chmod +x cc_rv`, and the same source through `./cc_rv` for the compiler that runs on riscv64: one driver for both |
| x86_64 Mach-O | `cat src/main_x86_macho.cyr \| CYRIUS_MACHO=1 build/cycc` |
| arm64 Mach-O | `cc_a64` as above, then `cat src/main_aarch64_macho.cyr \| CYRIUS_MACHO_ARM=1 ./cc_a64` |
| Windows PE | `cat src/main_win.cyr \| build/cycc > cycc_win && chmod +x cycc_win`, then `cat src/main_win.cyr \| ./cycc_win > cycc.exe` |
| cx bytecode | `cat src/main_cx.cyr \| build/cycc` |

⚠ **arm64 Mach-O needs the two steps.** `CYRIUS_MACHO_ARM=1 build/cycc` is refused (*"requires the aarch64 backend. Use
./build/cycc_aarch64"*), exits 1 and writes 0 bytes, so a `>` leaves an empty file behind.

## Local self-host repro

`qemu-aarch64 ./cycc_a64 < src/main_aarch64_native.cyr` and `wine ./cycc.exe < src/main_win.cyr`, from the repo root with the files
of the table above, compile the compiler with itself: each output equals its compiler byte for byte. Each takes under 3 s.
`cyrius run programs/dev/xb.cyr <file>` builds and runs one program for five targets.

What an emulator cannot do, and how it shows:

- ⚠ **A test that starts itself needs a `binfmt_misc` entry under `qemu-aarch64`.** qemu-user runs one process; the kernel refuses to
  start an aarch64 child without an entry (`ENOEXEC`), the spawn answers 127, and the rows that read the child fail, with nothing
  wrong in the target. Without an entry `crossos/exec_capture_status.tcyr` reads 13 passed / 14 failed and
  `crossos/process_capture_closed_std_fds.tcyr` 7 / 45; both are green on `pi`. Run such a file with
  `sh scripts/qemu-corpus.sh aarch64 <file.tcyr>`, which needs nothing installed (*riscv64*, below), or install `qemu-user-binfmt`
  (`ls /proc/sys/fs/binfmt_misc/qemu-aarch64` shows the entry). Which files do it:
  `grep -rlE 'argv\(0\)|/proc/self/exe' tests/tcyr --include='*.tcyr'`.
- ⚠ **qemu-user has no `process_vm_readv` / `process_vm_writev`**: both answer -38, so `crossos/ns_rootfs_syscalls.tcyr` reads 14
  passed / 5 failed. On hardware a -38 there is a defect, so the test does not excuse it: read those five rows on `pi` or `rv`.
- `cxvm` and `wine` name what they lack: `not run: this host has no <call> route`, `not run: this wine prefix has no system roots`,
  `not run: wine's crypt32 does not set certificate property <id>`. None of these lines appears on hardware.

**Real hardware is the gate.** `sh scripts/cross-os-selfhost.sh <ecb|ach|pi|cass|rv> [<directory under tests/tcyr>]` checks one
host: the compiler compiles itself there, and when a directory is named the tests run. All five hosts are in the script's
`CO_FULL_HOSTS`, so that is the whole corpus, whichever directory it is; `CYRIUS_CROSS_OS_FULL=0` keeps it to the directory. A name
that is no directory ends in `LIBTEST_FAIL`. Several runs may go on at once.
The release gate starts the five legs beside check.sh and waits for them at step 4 (`CYRIUS_GATE_SERIAL=1` walks them one at a
time after it).

## riscv64

A program is `cyrius build --riscv64 prog.cyr prog` or `cyrius run --riscv64 prog.cyr`, with the installed toolchain
([the guide](../guides/cyrius-guide.md#targeting-riscv64-linux); what works is in [platform-status.md](../platform-status.md), the
decisions in [ADR-008](../adr/008-riscv64-target.md)). For work on the compiler itself, build it from the tree, at the repo root:

```sh
cat src/main_riscv64.cyr | build/cycc > build/cycc_riscv64 && chmod +x build/cycc_riscv64
build/cycc_riscv64 < prog.cyr > prog && chmod +x prog
ulimit -c 0; qemu-riscv64 ./prog
```

In a cyrius checkout that has a `build/cycc`, `cyrius build --riscv64` runs the `cycc_riscv64` in `build/`, not the installed one:
build it again after a change.

**Under qemu.**

- ⚠ **Set `ulimit -c 0` first.** When the program crashes, qemu-user writes a core file into the working directory
  (`qemu_<program>_<date>-<time>_<pid>.core`) as large as the memory the program had mapped: 8 MB for the smallest program, 1.9 GB
  for the compiler.
- **The corpus: `sh scripts/qemu-corpus.sh riscv64 [<directory under tests/tcyr> | <file.tcyr> | <list file>]`** (`aarch64` too). It
  builds the cross compiler from the tree, compiles the files and runs them, together with the programs that they start: the
  kernel refuses those without a `binfmt_misc` entry, so the script gives each of its jobs one of its own, with no root and
  nothing installed (Linux 6.7 or later). Where the system refuses a user namespace it uses the host's own entry (package
  `qemu-user-binfmt`), as CI's `riscv64` job does. On anshan with qemu 11.2 it takes
  two minutes for either target: 1,053 files, 1,042 pass, 8 skip and 3 fail as listed.
- ⚠ **When a test fails here, run it on the board before you look for a bug.** What qemu-user cannot do is the list in that script,
  with the reasons: `ns_rootfs_syscalls`, `path_failure_errno` and `thread_detach` in `tests/tcyr/crossos/`, and two more under an
  older qemu (Ubuntu 26.04 has 10.2.1).
- A test that measures time can miss it beside others. A file marked `# corpus: serial` runs alone, after the rest. A file that
  fails is run once more, alone, and its failed rows are printed; when it passes then and its source reads a clock or sets a
  timeout, it is named (`ran again alone, and passed`) and the run is not red.
- A file may take 600 s there (`CYRIUS_LIBTEST_TIMEOUT` sets another limit), on the board 90. A qemu before 11.2 runs a riscv64
  program with threads many times slower.
- `qemu-riscv64 -strace -D <log>` writes every system call to a file, the children's too. A child that could not start shows as
  `execve(…) = -1 errno=8`.

The compiler compiles itself in two steps: `r0` is the compiler for riscv64 built here, `r1` what it makes of itself. They are the
same bytes. `tests/gates/platform/riscv64_selfhost_qemu.sh` holds it, on a CPU with RV64GC and nothing more too.

```sh
cat src/main_riscv64.cyr | build/cycc_riscv64 > r0 && chmod +x r0
qemu-riscv64 ./r0 < src/main_riscv64.cyr > r1 && [ -s r1 ] && cmp r0 r1
```

**The release archive.** `sh scripts/build-linux-riscv64-tarball.sh <directory>` writes `cyrius-<version>-riscv64-linux.tar.gz` and
its `.sha256` from the tree, as the release does. It runs no riscv64 program, so it needs no emulator. On the machine,
`CYRIUS_VERSION=<version> CYRIUS_INSTALL_TARBALL=<the archive> sh install.sh` installs it; without `CYRIUS_VERSION` the installer
asks GitHub for the newest release and refuses an archive of another version. Give that run a `HOME` of its own: the installer
adds a `PATH` line to the shell's start-up files. `tests/gates/toolchain/riscv64_tarball_installs.sh` does it under qemu.

**A kernel image.** `qemu-system-riscv64` starts the ELF and the flat file alike. Six lines of the program follow the firmware's,
and QEMU ends by itself:

```sh
cyrius build --target=riscv64-bare-metal-elf programs/boot_sbi.cyr boot_sbi.elf
cyrius build --target=riscv64-bare-metal-bin programs/boot_sbi.cyr boot_sbi.bin
qemu-system-riscv64 -M virt -nographic -kernel boot_sbi.elf
qemu-system-riscv64 -M virt -nographic -kernel boot_sbi.bin
```

A boot there does not show that an image makes no unaligned load: QEMU's riscv64 takes one without a trap. With `-smp 4` the
firmware starts the image on one core, another from run to run. Nobody has run an image on the board: its kernel has no
`kexec`, so only U-Boot can start one, typed at the serial console.

**An instruction's word.** `llvm-mc` gives the word of a line of assembly; name the extensions, or `mul` is refused:

```sh
echo 'mul a0, a0, a1' | llvm-mc -triple=riscv64 -mattr=+m,+a,+f,+d -show-encoding
```

`sh tests/gates/platform/riscv64_core.sh --write` makes the backend's table of words again; read its diff.

**The board, `ssh rv`.** An Orange Pi RV2: 8 SpacemiT X60 cores (RVA22 with the vector extension, which cyrius does not use), 8 GB of
memory, 4 KB pages. It runs Armbian with an Ubuntu 24.04 userland on Linux 6.18. gcc 13.3, binutils 2.42 (so `objdump -d` works
there), python3 and curl are installed; git, `file`, gdb and xxd are not. Work in a directory of your own under the home directory
and remove it when done.

```sh
sh scripts/cross-os-selfhost.sh rv crossos
```

is its leg of the release gate. The compiler built here compiles itself on the board, twice, and the three files must be the same
bytes; then cxvm, the native CLI and the compiler's flags are checked, the release archive is built here, installed there and worked
with (`INSTALL_FAIL: rv` when that fails), and the whole corpus runs: about half an hour on the idle board.

## Verify your env

```sh
for t in qemu-aarch64 qemu-riscv64 qemu-system-x86_64 qemu-system-aarch64 qemu-system-riscv64 wine \
         llvm-objdump llvm-mc objdump nm readelf gcc cc clang gdb lldb ssh scp tar gzip xxd file sha256sum \
         diff cmp cpio parted mformat python3 openssl curl git node rustc; do
  command -v "$t" >/dev/null 2>&1 && echo "ok       $t" || echo "MISSING  $t"
done
python3 -c "import yaml" 2>/dev/null && echo "ok       pyyaml" || echo "MISSING  pyyaml"
[ -f /usr/include/mpfr.h ] && echo "ok       mpfr.h" || echo "MISSING  mpfr.h"
[ -f /usr/share/edk2-ovmf/x64/OVMF_CODE.4m.fd ] && echo "ok       OVMF (Arch path)" || echo "MISSING  OVMF at /usr/share/edk2-ovmf/x64/"
```

On anshan nothing is missing (2026-12-30: qemu 11.2.0, wine 11.23, llvm 23.1.7, gcc 16.2.1, Rust 1.100.1, node 26.15.1, go 1.27.5,
zig 0.17.1, re2 2026.12.08). What it does not have: `qemu-user-binfmt`, which `scripts/qemu-corpus.sh` does without, `strace`, and a
program for a serial line, which a kernel image on the board needs (`picocom`).
