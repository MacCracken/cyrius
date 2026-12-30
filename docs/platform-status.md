# Platform Status

Current platform coverage for the Cyrius toolchain. **Refresh
target**: every closeout pass (CLAUDE.md step 11).
[`CHANGELOG.md`](../CHANGELOG.md) is the per-release add history and
[`roadmap.md`](development/roadmap.md) holds the pinned future targets;
this file is the "what works now" snapshot. Volatile per-release figures
(sizes, gate counts, the hosts' last result) are in
[`development/state.md`](development/state.md).

> **Last verified against live code: 2026-10-12, at 6.7.9** (the tree a few doc / lib commits past
> the tag; the compiler unchanged). Every row was re-read against `src/`, `lib/`, the CHANGELOG
> and the open issue queue (`docs/development/issues/`), not against this file's prior text. The
> real-hardware results are the 6.7.9 release gate's (CHANGELOG [6.7.9]); the full-corpus figures
> are older single measurements and carry their version.
>
> **2026-12-19, at 6.7.24:** the two compiler sizes below re-measured from the tagged install slot;
> the 6.7.24 release gate re-verified the self-host and the whole `tests/tcyr` corpus on real ecb,
> ach, cass and pi (CHANGELOG [6.7.24]). The rows' other claims were not re-read in this pass.
>
> **2026-12-23, in 6.8.1's tree:** the fifth host, `rv`, added. **2026-12-24, in 6.8.2's tree:** the riscv64 row, the cx
> row's list of hosts and the x86_64 row's list of SIMD backends, from the code and from runs under qemu-riscv64 and on the
> board, at commit `ed80eee38`; the sizes and the board's corpus count are the release tree's. Eleven issues the rows called open were closed
> long ago: they are gone, and Windows' row names the one that is open. Nothing else in the rows was re-read.
>
> **2026-12-25, in 6.8.4's tree:** the riscv64 row, what the bare-metal row says of riscv64, and `rv`'s line, from the code,
> from an install of the archive on the board and from boots under QEMU. Nothing else in the rows was re-read.
>
> **2026-12-28, in 6.8.6's tree:** what the rows say of dead code, the AGNOS row's program formats and the bare-metal row's upper half, from the
> code, from builds for each target and from boots under QEMU. Nothing else in the rows was re-read.
>
> **2026-12-30, in 6.8.7's tree:** the sizes of the compilers and the riscv64 corpus count. Nothing else in the rows was re-read.

| Platform | Format | Status |
|----------|--------|--------|
| Linux x86_64 | ELF | **✅ Narrow + Broad** — primary host. cycc **2,705,496 B** at 6.8.7 (`wc -c build/cycc`); the seed → cybs → cycc chain and the cycc fixpoint are byte-identical every release (release-gate steps 1–2). SIMD Phase 5 is complete on every backend (x86 SSE / AVX2, aarch64 NEON, Win64 PE, and lane by lane on cx and, since 6.8.2, riscv64). **W^X** by default since v6.3.12 (text `R E` / data `RW ` `PT_LOAD` split; `CYRIUS_WX=0` opts out). `CYRIUS_DCE=1` performs REAL elimination: on a plain W^X executable (123,048 → 16,552 B measured on the v6.6.1 repro) and, since 6.7.11, on a `kernel;` image and a `CYRIUS_WX=0` executable (which put the data right after the code: it moves down with the code, and every data address the code holds moves with it; both declined from 6.6.20 to 6.7.10); on `--pie` and `shared;` images too since 6.8.6. The `cyrius` CLI does it by default since 6.8.6, for every target but cx and an `object;` file; `cycc` only when asked. |
| Linux aarch64 | ELF | **✅ Narrow + Broad** — cross compiler `build/cycc_aarch64` plus the native compiler `build/cycc-native-aarch64` (tracked; 2,954,632 B at 6.8.7, held in lockstep by release-gate step 1b), which self-hosts byte-identical on real `pi` every release (native self-host repaired v5.6.32). `CYRIUS_DCE=1` removes dead code since 6.8.4 (it NOP-filled before). `lib/net.cyr` spells its socket syscalls with x86_64 numbers **by design** — the stdlib rule is the x86 number plus an `ESYSXLAT` row — and `tests/gates/platform/net_esysxlat_coupling.sh` holds both aarch64 rows per number. Full corpus on real hardware: **593 / 593** on the 6.7.12 windows lane's tree (2026-10-15); the release gate runs the full corpus here from 6.7.12 (D8). |
| cyrius-x bytecode | .cyx | **✅ Narrow + Broad** — portable target since v6.4.20: one `.cyx` doing I/O runs on x86_64 and aarch64 Linux, both Macs, Windows and (since 6.8.2) riscv64 Linux through `cxvm`. SIMD lowers to per-lane scalar loops (v6.4.32); 64-bit immediates (`movhk`, v6.4.58); indirect calls — `callptr`, `fncall*`, allocator vtables, `vec_sort_by` — through `callind` (0x69, v6.5.13); a 9–16 B struct is returned by value (6.7.8). `programs/cxvm.cyr`'s header lists the opcodes (the 0x6x band runs to `ftrunc`, 0x6E, 6.6.13) and an opcode it does not implement traps. Single-threaded: `THREADS_CONCURRENT` and `CHAN_BLOCKING` are 0. **Program size** (6.7.12): cx bytecode goes into a fixed 4 MiB code region (it was 512 KiB, which a ~900 KB program such as `tests/tcyr/crossos/yukti_statfs_and_stdlib_constants.tcyr` overflowed with a bare "codebuf overflow"); past it `cycc_cx` refuses by name — `error: cx bytecode exceeds the cx code region (4194304 B): <n> B emitted when fn '<name>' (its code starts at byte <off>) reached it — build this program for a native target` — and cxvm's guest memory is 8 MiB, its `.cyx` read cap that plus the header. **A `.cyx` carries no zero-initialised global** (6.7.20's a7): format version 2's 16-byte header holds the zero tail's size — the 16-byte gap after the strings and the zero globals, laid out as the native writers lay them — and cxvm reserves the tail past the file part, where it reads zero (the issue's `var zb: u8[65536];` repro went 65,680 -> 152 B); cxvm still reads a version-1 `.cyx` (an 8-byte header, every global in the file), and an older cxvm refuses a version-2 one (`error: unsupported .cyx format version`). An image whose code and globals pass the 8 MiB guest memory is refused by `cycc_cx` (`globals too large (N/8388608 bytes of memory)`) and by cxvm at load. `alloc()` gets the free guest memory between the image and the stack through the guest `brk` cxvm serves (6.7.14 — a 128 KB static heap until then), and past it stops with `alloc: cx heap exhausted at <N> B (…)`. **Out of scope by name** (6.6.11, kept at 6.7.12): `lib/tls.cyr`, `lib/tls_native.cyr` and the `lib/sigil.cyr` fold — several MB of bytecode (2.4–2.9 MB `.cyx` measured at 6.7.12) for a single-threaded test VM — are refused at compile time. **Syscalls**: the authority is `programs/cxvm.cyr`'s op-0x70 dispatch — `read`(0) / `write`(1) / `open`(2) issued with pointer translation, `getrandom`(318) / `clock_gettime`(228) served through the HOST's stdlib (v6.6.8), `brk`(12) served in guest space (6.7.14), a short list of scalar-only calls (`close`, `lseek`, `exit`, `getpid`, `kill`, `fork`, `fsync` … — `_cx_host_sys`) served through the HOST's own stdlib wrappers (6.7.15 — until then they went out as the guest's x86-Linux number, which the aarch64 and Mach-O hosts renumbered into other calls), and the path calls `mkdir`(83) / `rmdir`(84) / `unlink`(87) / `rename`(82) / `symlink`(88) / `readlink`(89) / `stat`(4) translated and served the same way (6.7.15; -38 until then), `getdents64`(217) / `mknodat`(259) / `wait4`(61) / `truncate`(76) translated and served too and `poll`(7) as `poll(NULL, 0, ms)`, a sleep (6.7.16; -38 until then), and `access`(21) translated and served through the host's `sys_access`, its mode a scalar (6.7.20; -38 until then, so `path_which` missed every file on cx — a Windows host answers it as existence but has no `stat` route, and a guest's `path_which` keeps Linux's `PATH` rules there and answers 0, 6.7.20's a6); the guest's **environment** through two cx host calls at cyrius-private numbers, `_CX_SYS_ENVIRON` (0x10000, the block) and `_CX_SYS_GETENV` (0x10001, one name), which serve cxvm's own environment on every host (6.7.20's D16 — until then a guest opened `/proc/self/environ`, so on a Mac's and a Windows host's cxvm every variable read as unset), and off Linux a guest path naming `/proc` answers -2 without reaching the host — on a Windows host a path naming any Linux system root (`/etc`, `/dev`, `/tmp`, … — 6.7.20's a11) too; every other number answers -ENOSYS (-38) without reaching the host (6.7.14, D55 — until then it went to the host raw, **without** pointer translation). The stdlib's cx arms answer the same way (6.7.12): `cyr_mmap` / `mmap_stack` -1 (so `mmap_anon` and `fl_alloc` 0) and `sys_pipe` / `sys_fstat` -38 (`sys_unlink` too until 6.7.15) — see the guest contract below. ⚠ **cxvm is NOT a sandbox** — see *cyrius-x guest contract* below. |
| macOS x86_64 | Mach-O | **✅ Narrow + Broad** — the full toolchain (wrapper + `cycc`) self-hosts byte-identical on real Intel hardware (`ach`), a release-gate host since v6.4.59. Apple Intel is EOL upstream, so arm64 (`ecb`) stays the primary macOS target, but x86 is release-gated, not parity-only. **Real threads** since 6.6.19 (raw `bsdthread_*` — this static, libSystem-free binary owns the one-shot registration — with per-thread TLS in the gs base; before 6.6.19 every thread body ran inline). `CYRIUS_DCE=1` removes dead code since 6.8.6 (`cyrfmt` 102,400 -> 45,056 B; it NOP-filled before), and the shipped `cyrius` CLI is built with it. Full corpus on real hardware: **593 / 593** on the 6.7.12 windows lane's tree (2026-10-15; 585 / 589 at the slot open — the last failure, `platform/pwd_grp.tcyr`, was the stdlib's passwd / group readers parsing Darwin's uid -2 as 0, fixed in 6.7.12); the release gate runs the full corpus here from 6.7.12 (D8). **Directory reads, both Macs** (6.7.16, D77): `xgetdents(fd, buf, n)` answers as Linux's getdents64 does — the whole records that fit in `n`, then -EINVAL (-22) when the next one does not; `n` under 64 is -EINVAL, Darwin's own floor. Darwin's `getdirentries64` is never handed a buffer under 1048 bytes (its largest record): until 6.7.16 a buffer no record fits never returned on macOS 13 (`ach`: the process spun in the kernel, unkillable, its directory locked) and on macOS 27 a buffer the next record does not fit answered 0, a false end that lost the rest of the listing. Under 1048 the stdlib reads a private 1048-byte buffer and, when the caller's holds fewer records, puts the directory back (its lseek cookie) and reads exactly the fitting records again, so nothing is lost or repeated; on devfs / fdesc that re-read can return fewer or none, so a `/dev` listing under 1048 bytes may end early with -22 (`ecb`: 96 bytes after 591 of 634 entries, 64 bytes after 288; 200 bytes lists them all) — never with an entry repeated. Row: `tests/tcyr/crossos/xgetdents_small_buffer.tcyr`. |
| macOS aarch64 | Mach-O | **✅ Narrow + Broad** — cycc self-hosts byte-identical on real hardware (`ecb`) since v6.0.45, re-verified every release. **Real threads** since v6.5.44: `thread_create` starts a Darwin thread through libSystem `pthread_create` (`__got[5]`; the raw `bsdthread_register` is already spent by libpthread in a libSystem process), `thread_join` and the channel park on `__ulock`, `lib/sync_macos.cyr` is a blocking three-state `__ulock` lock, and each thread's TLS block is keyed on `TPIDRRO_EL0` (`tests/gates/platform/macos_arm64_real_threads.sh`). `CYRIUS_DCE=1` removes dead code since 6.8.4 (it NOP-filled before), and the shipped `cyrius` CLI is built with it. `sys_openat` keeps its dirfd (Darwin `openat`, 6.7.12 — it reached BSD `open` with the dirfd dropped, so cbt's `[embed]` open could not walk from the project root). Full corpus on real hardware: **593 / 593** on the 6.7.12 windows lane's tree (2026-10-15; 585 / 589 at the slot open — the last failure, `platform/pwd_grp.tcyr`, was the stdlib's passwd / group readers parsing Darwin's uid -2 as 0, fixed in 6.7.12); the release gate runs the full corpus here from 6.7.12 (D8). |
| Windows x86_64 | PE/COFF | **✅ Narrow + Broad** — cycc self-hosts byte-identical on real `cass` (Windows 11) every release; `cycc_win` ships in the release tarball. Process creation, real Win32 threads (v6.0.61), environment, file I/O and directory enumeration (`lib/fs_win.cyr`, v6.1.18) through `EPE_SYSCALL_DYNAMIC` dispatch; the 3-state mutex parked on WaitOnAddress (6.7.21; an SRWLOCK before); **no Linux system file is opened**, by the stdlib or by a fold (yukti's `/proc`, `/sys`, `/run` and `/dev` queries and mabda's `/dev/dri` opens answer as for a missing file since 6.7.22) — a `/` path is rooted on the current drive, where any local user may create `C:\etc`, so the resolver never reads `/etc/hosts` (6.6.11), the trust store never reads `/etc/ssl/…` (CYRIUS-2026-0020), and `pwd` / `grp` / `shadow` have no database there: every lookup answers -1, as a missing file does on Linux (6.7.20's a12, CYRIUS-2026-0056 — a planted `C:\etc\passwd` was the program's user database on cass), `dynlib_read_auxv` answers -1 (no `C:\proc\self\auxv`), and the CLI's `audit --internal` / `repl` start no `C:\bin\sh` (a planted one ran as the victim on cass); `xflock` through `LockFileEx` / `UnlockFileEx` on a sentinel byte (6.7.12 — it answered -1); `xsymlink` creates a link at a path of any length, and to an absolute target of any length (`\\?\` at 248+ units, 6.7.12 — past 260 units it failed -1); cbt's `[embed]` / `${file:}` open refuses a file whose final path (`GetFinalPathNameByHandleW`) is outside the project root, so a junction planted after the link check is not followed (6.7.12); .reloc + ASLR with HIGH_ENTROPY_VA. ⚠ Before v6.4.64 a call with **10+ arguments** silently corrupted argument 1 (`tests/tcyr/crossos/win64_stack_args.tcyr` holds the fix). `CYRIUS_DCE=1` removes dead code since 6.8.6 (`cyrfmt` 144,896 -> 63,488 B; it NOP-filled before), and the shipped `cyrius` CLI is built with it. Full corpus on real hardware: **627 / 627** on the 6.7.14 platform lane's tree (2026-10-16; 589 / 590 on the 6.7.12 windows lane's tree, 563 / 589 at the 6.7.12 slot open, 7f57e532) — the PE-inapplicable rows (socketpair / fork, the stdout / stderr captures, `mprotect`, `uname` / `sysinfo`, `/etc/passwd`, the Win64 setjmp stub) carry named `CYRIUS_TARGET_WIN` arms that still assert, the fixture defects (`/tmp` scratch paths, file-fed sockets, an environment-sized trust-store floor) were fixed at 6.7.12, and the last two PE defects — an open was -1 for every failure, a failed `ReadFile` read as end of file — were fixed at 6.7.14: a failed `CreateFileW` / `ReadFile` / `WriteFile` / `SetFilePointerEx` answers a negative errno through `GetLastError`. So the release gate runs the whole corpus on cass too (D8). |
| Compiler optimization (O1–O6) | — | **✅ Closed** (v5.6.5 + v5.6.7–v5.6.27). |
| AGNOS userspace | ELF, or FAE when asked (ring-3, agnos ABI) | **✅ Shipped** — `CYRIUS_TARGET_AGNOS` ring-3 target (`cyrius build --agnos`; boot-to-prompt v6.0.55–.56). The syscall peer (`lib/syscalls_x86_64_agnos.cyr`, standalone) tracks the live kernel through agnos 1.58.0: the channel band and endowment, `sys_spawn_path_env` / `sys_spawn_argv`, blocking waits, the non-blocking read / write forms, and declines (-38) for the calls agnos lacks (`sys_ppoll`, `sys_ioctl`, `sys_fstatat`, 6.7.9; `sys_fstat` and `sys_access`, 6.7.20's a5 — -1 through 6.7.19). **FAE**, agnos's own program format, since 6.8.6: `cyrius build --agnos --fae`, `[build] fae` or `CYRIUS_FAE=1` writes it, with DUST, a table of the functions ([fae-format.md](fae-format.md)); an ELF stays the default. It needs agnos 1.59.0 or later. Its files booted on agnos 1.59.0 under QEMU, with one and with four processors (2026-12-28, by agnos); ⚠ none has run on hardware. The gates run FAE programs under a fake kernel. Threads are real on agnos 1.58.0 and later (6.8.1, #117–#120); on an older kernel thread bodies run inline, and `THREADS_CONCURRENT` says which. Rot gates: `scripts/agnos-crossbuild-gate.sh`, `tests/gates/platform/io_rdwr_agnos.sh`, `tests/gates/platform/folds_agnos_parity.sh` (every fold that builds for Linux must build for agnos), the fake-kernel peer gate `tests/gates/platform/agnos_peer_fake_kernel.sh`, the thread gate `tests/gates/platform/agnos_threads.sh`, and for FAE `tests/gates/platform/agnos_fae_file.sh` and `tests/gates/toolchain/build_agnos_fae.sh`. Distinct from the bare-metal KERNEL target below. |
| UEFI Application | PE32+ (Subsystem 10) | **✅ Shipped** — `_TARGET_EFI_APPLICATION` emit mode (PE32+ container + Subsystem 10 + EFI-variant EEXIT + zeroed Data Dirs [1]/[12]), landed across the v5.11.47–v5.11.49 gnoboot arc. OVMF runtime smoke proven; structural gate in `programs/checks/platform_efi.cyr`. **Secure Boot**: native Authenticode PE signing (`cyrius sign-efi <pe> <key.der> <cert.der> <out>`, v6.4.47, through the `cyrsign-efi` helper) + variable enrollment (`.esl` / `.auth` — `efi_signature_list_from_cert` / `efi_auth_from_esl` / `efi_time`, v6.4.48, in the folded sigil). |
| Linux riscv64 (RV64GC) | ELF | **✅ Narrow + Broad** — a riscv64 machine has a release of its own since 6.8.4: `install.sh` and `cyriusly` install `cyrius-<version>-riscv64-linux.tar.gz`, with every program the aarch64 archive has ([guide](guides/cyrius-guide.md#targeting-riscv64-linux)). On x86_64 Linux the release has the cross compiler, `cycc_riscv64`, since 6.8.2: `cyrius build --riscv64` runs it, and `run`, `test` and the other verbs start the program under qemu-riscv64. One driver, `src/main_riscv64.cyr`, is the compiler on both hosts; it reproduces itself byte for byte under qemu-riscv64 and on real hardware, an Orange Pi RV2 (`rv`), every release: 3,611,880 B at 6.8.7. **Corpus:** every `.tcyr` file compiles for riscv64; on the board 1,046 of 1,053 pass (6.8.7, 2026-12-30), none fails, and 7 skip themselves by name, for they test macOS or Windows or need libssl. **No source install:** the seed is an x86_64 program, so a checkout there is built with an installed release's compiler. **Not there:** `shared;` and `object;` are refused (an `async fn` that awaits in its own body was, through 6.8.3). `CYRIUS_DCE=1` removes dead code since 6.8.4 (it NOP-filled before). `kernel;` writes a bare-metal image since 6.8.4 (the row below). The base has no vector instruction, so SIMD goes lane by lane, with x86_64's bits. Through 6.8.3 no release ran on a riscv64 machine; through 6.8.1 none had the compiler, and it refused floats, vectors, `u128` and a struct over 8 bytes as the result of a fn. The decisions are in [ADR-008](adr/008-riscv64-target.md). |
| Bare-metal | ELF (no-libc) | **✅ Shipped** — all seven design deliverables: #1–#3 (target triple `--target=<arch>-bare-metal-elf` / no-libc ELF / `#naked`, v6.2.27–.28; QEMU boot gate + freestanding-TLS entropy .28), #5 `[sections]` settable kernel load base + #6 inline-asm memory fences (v6.3.3), #7 freestanding `lib/tls_native.cyr` kernel link + in-kernel handshake smoke (v6.3.4), and **#4 the forbidden-module check (v6.5.24)**: a host-OS-only module marks itself with a first-column `#host_only` line (`lib/fs.cyr`, `lib/process.cyr`, `lib/net.cyr`), and a kernel build that pulls one fails naming it (`tests/gates/platform/bare_metal_forbidden_module.sh`). The bounds-checked mode is refused for a kernel / EFI image (6.7.8). `CYRIUS_DCE=1` shrinks an x86_64 `kernel;` image since 6.7.11 (a `--pie` kernel since 6.8.6), and an aarch64 and a riscv64 one since 6.8.4 ([`2026-10-10-agnos-kernel-dce-compaction-moves-data.md`](development/issues/archived/2026-10-10-agnos-kernel-dce-compaction-moves-data.md); `tests/gates/codegen/dce_kernel_compaction_boots.sh` boots one under QEMU). **In the upper half of the address space since 6.8.6**: an aarch64 kernel has its stack and its addresses there, and a call through a function's address or a closure works on x86_64, aarch64 and riscv64 (`tests/gates/platform/kernel_upper_half_boots.sh` boots each under QEMU); an x86_64 image that is an ELF32 has to end by 4 GiB. **riscv64 since 6.8.4**: `cyrius build --target=riscv64-bare-metal-elf` writes an ELF, and `--target=riscv64-bare-metal-bin` the image alone with the 64-byte boot header (for the compiler itself: `kernel;` or `CYRIUS_KERNEL=1`, and `CYRIUS_KERNEL_FLAT=1`), for supervisor mode over OpenSBI; a `syscall` takes a trap and never calls the firmware ([guide](guides/cyrius-guide.md#a-riscv64-kernel-image-684)). Three gates boot such images under `qemu-system-riscv64` (`scripts/qemu-boot-gate.sh`, `riscv64_kernel_boots.sh`, `mem_chunks_bare_metal_riscv64.sh`); nobody has run one on a board, and `programs/boot_sbi.cyr` is the program to begin with there. AGNOS kernel target (not the userspace target above). |

## Verification hosts (cross-arch SSH-wired)

Every compiler-backend or stdlib change is verified on real hardware on every host below
(CLAUDE.md, *Cross-OS self-host is non-negotiable*). They are step 4 of
`scripts/release-gate.sh` — a gate on **every** `.NN`, not just at closeout. Since 6.7.0 the
legs (`ecb`, `ach`, `cass`, `pi`, and `rv` from 6.8.1) start in the background beside `check.sh`;
`CYRIUS_GATE_SERIAL=1` walks them in turn. At **6.7.9** (the 2026-10-11 release gate) the first four all
report `SELFHOST_OK` + `LIBTEST_OK` over the `crossos/` subset — **267** files; DERIVE it with
`find tests/tcyr/crossos -name '*.tcyr' | wc -l`.

⚠ **`LIBTEST_OK` is the full corpus on every host** — `ecb`, `ach` and `pi` from 6.7.12, `cass` from 6.7.14, `rv` from
6.8.2 (in 6.8.1 it ran the files its compiler could compile). 6.7.12's D8: a host runs the whole corpus by default once
its full run is at zero (`CO_FULL_HOSTS` in `scripts/cross-os-selfhost.sh`; `CYRIUS_CROSS_OS_FULL=0` forces the
`tests/tcyr/crossos/` subset), and the gate prints its own numerator / denominator so a subset never
reads as the whole. `CYRIUS_CROSS_OS_FULL=1 sh
scripts/cross-os-selfhost.sh <host>` runs the whole corpus on any of the five. Measured on real hardware
on the 6.7.12 windows lane's tree (2026-10-15, 590 tcyr): **590 / 590** on `pi`; **589 / 590** on
`ecb` and `ach` (`platform/pwd_grp.tcyr` — the stdlib's passwd / group readers parsed Darwin's uid -2
as 0, fixed in the same release: **593 / 593** on both at the lane's review fix, 593 tcyr);
**589 / 590** on `cass` (`stdlib/result_stdlib.tcyr`, two filed PE defects). At the 6.7.12 slot open
(7f57e532, 589 tcyr) they were 589 / 589, 585 / 589, 585 / 589 and 563 / 589. Quote each with its
version, never as a current figure.

| Host | Arch / OS | Role |
|------|-----------|------|
| `pi` | aarch64 Linux (Pi 4) | Native aarch64 self-host + multi-thread / mutex shakedown. |
| `cass` | Windows x86_64 | PE/COFF broad-scope on real Win11. |
| `ecb` | macOS Apple Silicon | Mach-O native verification (broad-scope). |
| `ach` | macOS Intel x86_64 | x86_64 Mach-O self-host — release-gate host since v6.4.59. |
| `rv` | riscv64 Linux (Orange Pi RV2, 8 cores) | riscv64 self-host, the native CLI and `cxvm` — the fifth host, from 6.8.1. Since 6.8.4 its leg also installs the release archive and works with it: CI has no riscv64 machine to do that on. |

> "NO EXCUSE THAT SHIT [is] BEING FOUND BY PORTS" — user
> 2026-05-04. SSH-wired hosts mean cross-test is mechanical, not
> aspirational.

## cyrius-x guest contract (cxvm)

*Stated at 6.6.10, revised at 6.6.12 when cxvm gained its memory and stack traps and at 6.7.14
when its syscall dispatch began refusing what it does not translate (D55), extended at 6.7.15 and
6.7.16 as calls were translated; the matching statement is in `programs/cxvm.cyr`'s header.*

**cxvm is an interpreter for TRUSTED bytecode. It is not a sandbox: through the calls it translates
or passes, a guest acts on the host with the cxvm process's privileges.** What it does and does not
guarantee:

- **The VM keeps a guest inside its own memory (6.6.12, the cxvm host-memory bug).** Every load and store
  (`load8/16/32/64`, `store8/16/32/64`) is checked for its FULL width against the data segment
  `[8, _CX_MEM_SIZE)`; `[0, 8)` is refused as the null page (guest 0 is the in-memory copy of the
  bytecode, so a null store used to succeed silently). The data segment is 8 MiB (1 MB until
  6.7.12). The data and call stacks (524288 entries each since 6.7.12, so the segment rather than
  they bounds recursion) trap on overflow and underflow; the guest stack (`sub sp`, growing down
  from the top of the segment) traps before it reaches the guest break — the loaded image (the
  program's globals) and the `lib/alloc_cx.cyr` heap above it (6.7.14; the image end until then); a
  negative program counter traps; an opcode cxvm does not implement traps. Each trap prints
  `cxvm: <what> <value> at pc <N>` (or `cxvm: unknown opcode 0xNN at pc <N>`) and exits 1.
  Before 6.6.12 none of this was checked: a guest address past the segment read and wrote cxvm's own heap
  (the register file, the stacks, the loaded code), the 513th nested call overwrote the loaded
  code, and an unknown opcode was a silent no-op.
- **The syscall opcode (0x70) translates, serves, passes scalars, and refuses the rest (6.7.14,
  D55).** The translated calls (`read` 0, `write` 1, `open` 2) check their buffer — the whole
  `[buf, buf + count)`, or a path up to its NUL — and answer `-EFAULT` without reaching the host
  when it leaves the data segment (6.6.12); a NULL path answers `-EFAULT` on every host — a POSIX
  host's kernel answers it, and a Windows host's cxvm answers it itself (6.7.20: its wrappers read
  the path, so `open` / `mkdir` / `rename` … answered -1, `readlink` / `stat` -38, and
  `symlink(NULL, …)` killed cxvm with a page fault; the native PE path wrappers answer -14 for a
  NULL path too); an empty path answers `-ENOENT` (-2) on every host, as Linux's `getname` answers it
  for every path call (6.7.20: a Windows host's PE routes cannot widen `""`, so `open`, `mkdir`,
  `rmdir`, `unlink`, `truncate`, `access`, `rename` and `symlink`'s link name answered -1 there and
  `stat` / `readlink` / `mknodat` -38; the native PE path wrappers answer -2 too); an empty `symlink`
  target answers `-ENOENT` (-2) on every host, as Linux answers it before the link name is read
  (6.7.20: a Darwin host made the link and a Windows one answered -1 — natively a Mac still makes it,
  and the native PE `sys_symlink` answers -2 too); `getrandom` (318) / `clock_gettime` (228) are
  host-served with the same check (ids 0, 5, 8 and 11 are the host's wall clock — 0 alone until
  6.7.22 — and 1, 4, 6, 7 and 9 its monotonic one; since 6.7.22 the CPU-time clocks, 2 and 3, are
  **cxvm's own CPU time, the guest's plus the interpreter's**, on a Linux or arm64 macOS host and -22 on
  an Intel Mac or Windows one, which have no route to a CPU clock, and an id Linux has no clock
  for is -22 with the buffer untouched — both read the host's uptime until then).
  **`brk` (12) is served in guest space (6.7.14):** the break starts
  at the image end rounded up to 16 — past the zero tail since 6.7.20's a7 — and moves while it stays
  1 MiB below both the live guest sp and the segment's top — sp is a register the guest can raise
  past the segment, and the break is bounded by the segment whatever sp says (otherwise brk answers
  the old break, as Linux does); memory a move grants reads zero.
  `lib/alloc_cx.cyr`'s heap bumps over it — up to ~7 MiB less the image — where it was a static
  128 KB buffer written into every allocating `.cyx`; a `.cyx` built by the 6.7.14 `cycc_cx` that
  allocates needs a 6.7.14 cxvm (an older one answers brk -38 or with a host address, and
  `alloc_init` names it). A short list of **scalar-only** calls — every argument and
  the result an fd, pid, id, flag or length — is served through the HOST's own stdlib wrappers,
  each running the call the guest names on every host (6.7.15). A failure answers x86_64 Linux's
  errno on every host (6.7.16): a Darwin host's is mapped back by name (`_cx_errno_linux`), and a
  Darwin-only one reads as the Linux code nearest its meaning (`EPROCLIM` `EAGAIN`, the Sun RPC band
  `EPROTO`, `EBADEXEC` / `EBADARCH` / `EBADMACHO` `ENOEXEC`, …) — a Mac's cxvm answered Darwin's
  numbers until then, `open(link, O_RDONLY | O_NOFOLLOW)` -62 (`ELOOP`) where Linux says -40.
  `kill`'s signal is x86_64 Linux's number too (6.7.16): a Darwin host gets its own (`_cx_sig_host`;
  SIGUSR1 10 is Darwin's 30), and a Linux signal Darwin lacks (`SIGSTKFLT`, `SIGPWR`, the realtime
  band 32-64) answers -22 there — until then the guest's number went as it was, so `kill(pid,
  SIGUSR1)` delivered Darwin's SIGBUS, `SIGCHLD` its SIGSTOP and `SIGSTOP` its SIGCONT. And
  `F_GETFL` answers x86_64 Linux's word on every host (6.7.16's D29; below). The calls: `close`,
  `lseek`, `exit` / `exit_group`, `dup` /
  `dup2`, `getpid` / `getppid`, the four uid / gid getters, `kill`, `fork`, `sched_yield`, `fsync` /
  `fdatasync`, `flock`, `ftruncate`, `fchmod` / `fchown`, `socket`, `listen`, `unshare`,
  `timerfd_create`, `epoll_create1`, and `fcntl` for its scalar commands (`F_DUPFD`, `F_GETFD` /
  `F_SETFD`, `F_GETFL` / `F_SETFL`, `F_DUPFD_CLOEXEC`) — `_cx_host_call` in `programs/cxvm.cyr` is
  the list, derived from a run of the cx corpus. `open`'s flags and `fcntl`'s status flags travel in
  x86-Linux bits both ways: the access mode plus `O_CREAT`, `O_EXCL`, `O_TRUNC`, `O_APPEND`,
  `O_NONBLOCK`, `O_DIRECTORY`, `O_NOFOLLOW` and `O_CLOEXEC` are mapped to the host's bits, any other
  bit is dropped off x86_64 Linux and Windows (several mean another flag there) — except that
  `F_GETFL` also reports `O_LARGEFILE` (0x8000) wherever x86_64 Linux would, which sets it on every
  `open()` of a 64-bit process and never on a pipe or a socket (6.7.16's D29): aarch64 Linux's own
  0x20000 is reported as 0x8000, and a Darwin host, which has no such flag, reports it for every fd
  whose `st_mode` is neither a FIFO nor a socket — so an `open()`ed FIFO reads without it there
  (Darwin's `st_mode` cannot tell it from a pipe), where x86_64 Linux sets it. Until 6.7.16 every host
  but x86_64 Linux dropped it (`fcntl(1, F_GETFL)` with stdout on `/dev/null`: 0x8001 on the x86_64
  Linux cxvm, 0x1 elsewhere). Where the host has no
  route the answer is -38: `socket`, `listen`, `unshare`, `timerfd_create` and `epoll_create1` off
  Linux, and on Windows every call whose PE peer is a stub (`getppid`, `kill`, `dup`, `dup2`, `flock`,
  `fchmod`, `fchown`, the uid / gid getters, `sched_yield`, `fork`, `fcntl`). Until 6.7.15 these
  calls went out as `syscall(<the guest's number>, …)`, which each host's compiler renumbers as if it
  were the host stdlib's own: on aarch64 Linux a guest `lseek` ran `getxattr`, `kill` ran `lseek`,
  `exit_group(77)` exited 0 and `fork` ran `close` (the parent took the child branch); on arm64 macOS
  `kill` ran `lseek` and `getppid` / `dup` / `lseek` / `getuid` / `sched_yield` / `exit_group` died
  of SIGSYS; on both Macs `open`'s Linux flags read as other Darwin flags.
  `umask` (95) is among them since 6.8.7: the guest's files are created by the runner, so the mask is the runner's own.
  **The path calls (6.7.15):** `mkdir` (83), `rmdir` (84), `unlink` (87), `rename` (82), `symlink`
  (88), `readlink` (89) and `stat` (4) translate their paths (up to the NUL) and buffers (readlink's
  `n` bytes, stat's 144) like `open`'s — -EFAULT without reaching the host when one leaves the
  segment — and are served through the host's wrappers. The guest's `struct stat` is x86_64 Linux's:
  on an x86_64 Linux host the kernel fills it; on every other host cxvm reads the host's own struct
  (the generic layout of aarch64 and riscv64 Linux, Darwin's) through its peer's `Stat` names and writes the fields
  those name — `st_mode`, `st_nlink`, `st_uid`, `st_gid`, `st_size`, `st_mtime` and its nanoseconds —
  at the x86 offsets, every other byte 0. On a Windows host cxvm serves no `readlink` and no `stat`
  (-38; natively the stdlib's `xreadlink` reads a link there since 6.8.7, and `xstat` answers -1). Until 6.7.15 each answered -38, so `xmkdir`,
  `xsymlink`, `is_symlink` and `file_write_atomic` (its `rename`, and the `unlink` that cleans up its
  temp) failed on cx. `truncate` (76) translates its path the same way and is served through the
  host's `sys_truncate` (6.7.16; -38 until then, while `ftruncate` was served); a negative length is
  -22 before the path is read, whatever the path, as Linux checks it (6.7.20: every host's cxvm
  answered -14 for a path outside the guest's memory first, a Windows host's -14 for a null path and
  -2 for a refused root). `access` (21)
  translates its path the same way; its mode (`F_OK` / `X_OK` / `W_OK` / `R_OK`, the same bits on
  every POSIX host) is a scalar, and it is served through the host's `sys_access` (6.7.20). Until
  6.7.20 it answered -38, so `lib/process.cyr`'s `path_which` (a hit is `stat` + `access(X_OK)`)
  missed every file on cx. It answers x86_64 Linux's errno on every host (6.7.20's a14): a mode
  past `R_OK | W_OK | X_OK` (Linux's `int`, its low 32 bits) is -22 before the path is read,
  whatever the path, as Linux checks it — Darwin ignores such a bit and Windows reads no mode, so a
  Mac's cxvm answered 0 / -2 and a Windows host's 0 / -1, and a null path or a refused root answered
  its own -14 / -2 first; and on a Windows host a failure answers `GetFileAttributesW`'s
  `GetLastError` through the PE errno table every PE open answers through (0xF04F) — a missing file
  or directory -2, a refusal -13 (a sharing violation too: `C:\pagefile.sys` reads -13 on cass, as
  its open does), a code with no row -1 (a missing UNC server, `ERROR_BAD_NETPATH`). A path the PE
  routes cannot widen makes no `GetFileAttributesW` call and sets the code itself (6.7.21's D4, the
  user, 2026-12-14: "Darwin's answers"): a name that is not valid UTF-8 -2 and a full form past
  32,767 units -36, as its open answers. Until 6.7.21 the access answered the code the widen
  reported — invalid UTF-8 -1 (`ERROR_NO_UNICODE_TRANSLATION`, no row), a full form past the limit
  -2 on real Windows (`ERROR_INVALID_NAME`) and -1 under wine, which reported no code (6.7.20's cxvm
  primed the code first, and wine's access read the guest's previous failure until it did) — and
  its open -1. The PE peer's `sys_access` answered -1 for every failure until 6.7.21 (it answers
  through the same table since, 6.7.21's a11), and until 6.7.20 cxvm passed that on: a guest read
  `EPERM` where the file did not exist (the staged repro printed `access -1` on cass and under
  wine). The mode is existence there, as the native `sys_access` decides: `W_OK` of a read-only
  file and `X_OK` of any file answer 0 (a DOS read-only bit is not write permission, and Windows has
  no execute bit), where a POSIX host answers -13 for a file without the permission. A symlink is
  followed there, as Linux follows it: `GetFileAttributesW` reads a final reparse point itself (a
  dangling link would read 0), so a name surrogate (a symlink or a junction) is opened following it,
  a file or a directory alike, and that open's errno answers — a dangling link -2, a loop -40, a link
  to a file or a directory 0, and a target the open reached but would not open 0 too, for it
  exists: a file another program holds without sharing (-13 under wine), a FILE link whose target
  became a directory (real Windows does not follow one, and the guest's open of it answers -13;
  6.7.20's cxvm answered -13 for its access too; wine follows it), and its mirror, a DIRECTORY link
  (or junction) whose target became a file (real Windows refuses to follow it `ERROR_DIRECTORY`,
  -20, which the 6.7.21 peer answered until its review; wine follows it); any other reparse point (a
  cloud placeholder, a dedup file) is a file, and exists. Since 6.7.21 this is the native PE `sys_access` (6.7.21's D5,
  the user, 2026-12-14: "Follow the link" — it answered 0 for a dangling link), which cxvm serves a
  guest through on every host. As its open does, a name under a regular file
  (`f/x`) answers -2 there (Linux -20; `f/` is -20 on cass, -2 under wine) and a component past 255
  bytes, or a path past 4095, -2 (Linux -36). A guest's `path_which` keeps Linux's `PATH` rules on
  every host — the entry named `PATH` exactly, split on `:`, only `/`-absolute entries — and on a
  Windows host it answers 0 (6.7.20's a6): the guest is Linux-ABI code, the host's `Path` holds
  `;`-separated drive paths with no `/`-absolute entry (the `/`-rooted fragment `:` cuts from a
  `C:/bin` entry is stat'd and answered -38), and cxvm there serves the environment and `access` (as
  existence, as the PE `sys_access` reads it) but no `stat` and no exec — `fork`, `execve` and
  `execveat` answer -38, and the exec calls have no route on any host, so a program a guest finds is
  never run by cxvm. `tests/gates/codegen/cx_guest_environment.sh` E11 holds it under wine: three
  Windows-shaped `PATH`s (`C:\a;C:\b`, `C:/a;C:/b`, and as `Path=`) answer 0 with a runnable `sh`
  planted wherever an entry or a fragment of one lands, and no host file call reaches a plant.
  **The command line and stdin (6.8.2).** `cxvm prog.cyx a b` runs the file its first argument names and gives
  the guest the rest: before the program starts cxvm writes the strings into guest memory, between the image and
  the break, and answers two cx host calls defined in `lib/args.cyr`, `_CX_SYS_ARGC` (0x10002) `()` with their
  count, the path included, and `_CX_SYS_ARGV` (0x10003) `(n)` with the guest address of argument n, or 0. The
  guest's stdin is cxvm's own. Arguments that do not fit beside the image, with the stack's 1 MiB kept, are
  refused by name (exit 1), and so is a first argument that starts with `-` (cxvm has no options). `cxvm <
  prog.cyx` still reads the program from stdin: that guest has no arguments and its stdin is at end of file. An
  older cxvm answers both calls -38, and `argc()` is 0 there.
  `tests/gates/toolchain/cx_guest_command_line.sh` holds the rows, and every cross-OS leg runs one on its host.
  **The environment (6.7.20, the user's D16: "a cx guest sees the host's environment on every
  host").** cxvm serves a guest ITS OWN process environment, on every host, through two cx host calls
  at cyrius-private numbers above x86_64 Linux's table and the PE reroutes' 0xF0xx band, defined in
  `lib/io.cyr`: `_CX_SYS_ENVIRON` (0x10000) `(buf, cap)` answers the block's length and copies its first
  `min(length, cap)` bytes — NUL-terminated `NAME=value` entries, as `/proc/self/environ` holds them —
  which `env_block` reads (and `path_which`, through it); `_CX_SYS_GETENV` (0x10001) `(name, buf, cap)`
  answers the length of `name`'s value, or -2 when it is not set, with the same copy, which `getenv`
  reads. Their buffers and the name are checked like `read`'s and `open`'s. A Linux or macOS host's
  block is `lib/io.cyr`'s `env_block` (`/proc/self/environ`, the entry-stack envp), byte for byte, and a
  lookup reads it as `getenv` does there; a Windows host's block is `GetEnvironmentStringsW`'s as UTF-8,
  less the entries whose name is empty (`=C:=C:\dir`, each drive's working directory — Windows's own
  records, not variables), and a lookup is `GetEnvironmentVariableW`'s, case-insensitive as `getenv` is
  natively there — so `getenv("PATH")` finds Windows's `Path`, while the block holds it as `Path=`.
  **No `/proc` path off Linux:** on a macOS or Windows host every path a served call resolves
  (`open`, `stat`, `access`, `readlink`, `mkdir`, `rmdir`, `unlink`, `rename`, `truncate`, `mknodat`,
  `symlink`'s link) answers -2 (`ENOENT`) without reaching the host when, read as Linux reads it, its
  first component is `proc` — past any run of `/` and any `.` / `..` at the root (`/proc`,
  `//proc/…`, `/./proc/…`, `/../proc/…`); a relative `proc/…` and a `proc` deeper in a path are other
  names. On a Windows host it is refused too when Windows resolves it to `<drive>:\proc` — the
  reading the host itself applies, where `\` separates, names match in any case, `..` collapses
  through any component, a component's trailing `.` goes and `C:/`, `\\?\`, `\\.\` and `\??\` are taken:
  `GetFullPathNameW`'s form of the path, less a `\\?\` / `\\.\` prefix, whose first component under a
  drive's `X:\` or a share's `\\server\share\` is `proc` in any case (in another device namespace,
  `\\?\Volume{…}\` or `\\?\GLOBALROOT\…`, any `proc` component). So `/PROC/…`, `/proc\self`,
  `\proc\…`, `/x/../proc/…`, `/proc./…`, `C:/proc/…`, `//?/C:/proc/…` and `\??\C:\proc\…` answer -2
  there, while a drive-relative `C:proc\…` or a relative `proc\…` reach the host: the Windows reading
  is applied to a path that carries its own root (`/` or `\` first, or a drive and a separator), which
  is every path a guest's stdlib opens. A path without its own root, relative or drive-relative, is the
  guest's own spelling: Windows resolves it against the working directory, or that drive's (its root
  unless one was set), `..` included — `..\etc\passwd` from `C:\cyrius-tests` is `C:\etc\passwd`, and
  `D:etc` can be `D:\etc` — and it reaches the host unrefused (6.7.20's a11 review — read against the
  working directory, every relative path a guest opened from inside `C:\dev` or `C:\tmp` was refused).
  On a Mac the Linux reading is the only one: its root is the read-only system volume, which holds no
  `/proc` and takes no new name. A Linux host's `/proc` is its kernel's, so
  there the path reaches the host as before. Until 6.7.20 a guest's `lib/io.cyr` opened
  `/proc/self/environ` through the host `open`: a Mac has no `/proc` and Windows none either, so on ecb's, ach's and cass's cxvm
  `env_block` answered 0 and `getenv` 0 for every name, and cass's open reached `\proc\self\environ` on
  the current drive, a directory any local user can create — measured on cass: a planted
  `C:\proc\self\environ` holding `PATH=C:\planted` became the guest's whole environment. A `.cyx`
  built by an older `cycc_cx` still opens `/proc/self/environ`: on a Linux host it reads the host's
  environment as before, and off Linux it now sees none (the plant is never read). A `.cyx` built by
  the 6.7.20 `cycc_cx` needs a 6.7.20 cxvm to see an environment: an older one answers both calls
  -38, and `env_block` and `getenv` answer 0. `tests/gates/codegen/cx_guest_environment.sh` holds the
  rows (x86_64 and aarch64 against the native program, PE under wine), and the cx crossos leg of
  `scripts/cross-os-selfhost.sh` runs `getenv_environment.tcyr` and `env_block_matches_getenv.tcyr` on
  every host's cxvm and `path_which_rules.tcyr` on the POSIX hosts' — on cass's it is named as not
  run, with the reason: a guest's `path_which` answers 0 on a Windows host (a6, above), and the file's
  fixtures live under `/tmp`, which a Windows host's cxvm refuses (a11, below).
  **No Linux system root on a Windows host (6.7.20's a11, CYRIUS-2026-0055):** there the same refusal
  covers every root a guest's stdlib opens, stats or runs from — `/bin`, `/dev`, `/etc`, `/lib`, `/lib64`, `/proc`, `/run`, `/sbin`, `/sys`, `/tmp`, `/usr`
  (`programs/cxvm.cyr` `_cx_sysroots`) — read both ways as `/proc` is (Linux's reading, the name exact;
  Windows's, the name in any ASCII case, as NTFS compares — on cass `ſys` and `bın` name no `sys` /
  `bin`). Windows roots each on the current drive, where any local user can create the directory:
  measured on cass at the 6.7.20 base, a planted `C:\etc\passwd` became the guest's passwd (the filed
  repro's `pwd_getpwnam("root")` printed the plant's home), a planted `C:\dev\urandom` its
  `/dev/urandom`, and `regression_exec_capture` made its capture file in a planted `C:\tmp` and left it
  there. Refused, never mapped: a guest's `pwd` / `grp` / `shadow` lookups find no database there, its
  entropy is `getrandom` (cxvm's ProcessPrng route — `lib/net.cyr`'s `/dev/urandom` fallback now fails
  the lookup closed), and a temp file under `/tmp` fails closed. A relative path reaches the host from
  any working directory, `C:\dev\proj` included; an absolute path into a drive-root directory bearing
  a root's name (`C:\dev\proj\x`, `\tmp\x`) is refused as the root is. A `symlink` whose **target**
  names a root, read the same two ways, answers -2 and makes nothing (6.7.20's a13; `_cx_win_refused`,
  the one test for both): `symlink`'s target is text the call stores, but Windows resolves it when the
  link is followed — measured on cass at the 6.7.20 base, a guest's `symlink("/etc/passwd", "pw")`
  then `open("pw")` read a planted `C:\etc\passwd`. A relative target, a drive-relative one, or a
  rooted one outside the roots (`C:\work\x`, the drive root `/`) is stored as before: what it reaches
  through a relative path under it, a relative open reaches unrefused already. The other calls that
  store or follow a path have no Windows route in cxvm (`link`, `linkat`, `symlinkat`, `renameat`,
  `renameat2`, `openat`, `chdir` and `fchdir` answer -38 on every host; `readlink`, `stat` and
  `mknodat` -38 on a Windows host), and `rename` reads both its paths by the open rule. A Linux or
  macOS host's cxvm is byte-identical (its guest reaches the host's own roots).
  `tests/gates/codegen/cx_guest_system_roots.sh` holds the rows (wine, a `C:` plant among them) and
  the cx crossos leg runs `cx_guest_system_roots.tcyr` on every host's cxvm.
  **The directory, FIFO and child calls (6.7.16):** `getdents64` (217) translates its `n`-byte
  buffer, `mknodat` (259) its path (the guest's `AT_FDCWD`, -100, given as the host's; `dev` from the
  fifth register), `wait4` (61) its 4-byte status and its 144-byte `struct rusage` (either may be
  null), each served through the host's own call. A Linux host's records are the guest's
  `linux_dirent64`; a Darwin host converts `getdirentries64`'s records — `d_off` is Darwin's
  `d_seekoff`, 0 on APFS — reading at least 1048 bytes (macOS 13's call never returns when handed a
  buffer no record fits) and, when the guest's buffer holds fewer records than it read, putting the
  directory back, reading those records again and handing the guest exactly the records that re-read
  returned, so no entry is lost or repeated. On APFS the re-read returns them all; on a filesystem
  without extended readdir (devfs, fdesc), which converts from smaller old dirents, it can return fewer
  or none — then the directory is put back again and the call answers -EINVAL, so a buffer under 1048
  bytes may end such a listing early (ecb's `/dev`: 96 bytes ended after 592 of its 635 entries, 200
  bytes listed all; ach's: 64 bytes ended after 328 of 334) — never with an entry repeated (until the
  6.7.16 review fix a 200-byte `/dev` listing on ecb read 953 names for 635, and a 96-byte one never
  ended). A count under 64 answers -EINVAL there (Darwin's own floor). A Darwin host makes a FIFO
  only (`mknod`; any other node -38, the stdlib's own answer) and answers `wait4` in Linux terms
  both ways: `WCONTINUED` (8) is Darwin's 0x10, and the status word's signal numbers are mapped back
  (`_cx_sig_linux`: a child killed
  by SIGUSR1 reads 10, not Darwin's 30), a continued child 0xffff (Darwin reports it stopped by
  SIGCONT, 0x137f). `poll` (7) is served only as `poll(NULL, 0, ms)` — a sleep, the host's own poll
  (Sleep on Windows, where a negative `ms` sleeps 0), and what `sleep_ms` issues on cx (a no-op there
  until 6.7.16, so a cx wait loop ended at once); a poll with pollfds is -38. Windows has no route for
  `getdents64`, `mknodat` or `wait4` (-38; its `fork` is -38 too). Until 6.7.16 all four answered -38,
  so `tests/tcyr/crossos/audit_walk_fifo.tcyr` read `2 passed, 6 failed` on every host's cxvm.
  **A Windows host (6.7.16):** an `O_CREAT | O_EXCL` `open` that CreateFileW refuses with
  `ERROR_ACCESS_DENIED` (-13) over a name that exists — `CREATE_NEW` over an existing directory, on
  Windows 11 — answers -17 (`EEXIST`), Linux's answer and the rule `lib/io.cyr`'s
  `file_create_exclusive` applies natively on Windows, which a cx guest (compiled for x86_64 Linux)
  never reached: its `file_create_exclusive` over a directory read -13 on cass's cxvm. Where a crossos
  row needs a call a Windows host has no route for (`readlink` for `is_symlink`, and `getdents64`,
  `mknodat`, `wait4`, `fork` for `audit_walk_fifo.tcyr`'s walk and FIFO rows), the row sees cxvm's -38
  and prints `not run: this host has no <call> route` instead of failing (6.7.16's D28): cass's cxvm
  reads `open_flags_per_target` 41 passed + 3 not run, `atomic_write_temp_exclusive` 21 + 1,
  `audit_walk_fifo` 2 + 6, `pe_open_failure_errno` 10, 0 failed — the cx crossos leg of
  `scripts/cross-os-selfhost.sh` runs the four on every host's cxvm.
  `tests/gates/codegen/cx_host_dispatch.sh` and the cross-OS legs run one fixture on every host.
  **Every other number answers `-ENOSYS` (-38) without reaching the host** — `lstat`, `statfs`,
  `munmap`, `mprotect`, `mmap`, `nanosleep`, a `poll` with pollfds, the socket calls that take an
  address, a raw `syscall(5, fd, buf)` (`fstat`). Until 6.7.14 every other number went to the host with the guest's raw
  register values, and since the 8 MiB guest (6.7.12) a guest address could be cxvm's own image on
  a Linux host (cxvm links at 0x400000 / 0x600000): `cyr_munmap(0x400000, 65536)` unmapped cxvm's
  code (exit 139), `syscall(5, 1, 0x600100)` wrote a `struct stat` over its globals. Translation
  of further calls can be added one at a time when a cx program needs one.
- **The stdlib's cx arms refuse the pointer-taking wrappers the old pass-through broke
  (6.7.12, D13).** `cyr_mmap` answers -1 on cx, so `mmap_anon` answers 0 — cxvm forwarded the
  mapping to the host, which returned a HOST address no guest access can reach (the first store
  trapped), behind a non-zero pointer a null check passed. `sys_pipe` (its fd buffer left as it
  was) and `sys_fstat` answer -ENOSYS (-38): their buffers are guest offsets, which the host
  answered with -EFAULT. `sys_unlink` did too from 6.7.12 (the host's -EFAULT left the file) until
  cxvm translated its path (6.7.15). `thread_create`
  answers 0 (6.6.11). The two raw mmap paths D13 missed take the same -1 (6.7.14): `mmap_stack`
  (lib/thread.cyr) and the freelist's mapping, so `fl_alloc` answers 0 instead of faulting the VM on
  a host address. Since 6.7.14 (D55) cxvm itself answers every other pointer-taking call -38
  (above), so these arms keep the same answers under any cxvm.
- **Control flow:** `callind` traps a non-positive target (v6.5.13), a negative pc traps (6.6.12),
  and a program counter at or past the end of the image halts the run.

**What that means for untrusted bytecode:** the translated `open` / `write` and the scalar-only
calls (`kill`, `fork`, `unshare`, `ftruncate` …) still act on the host with cxvm's privileges,
so running a `.cyx` you did not build (or whose producer you do not trust) is close to running a
native binary with them. Treat `.cyx` files like executables: verify their origin (e.g. a detached
signature over the file) before running them, and run cxvm under the OS's own isolation (a separate
user, a container, seccomp / sandbox-exec, a job object) when the input is not yours. The bytecode
format has no verifier and none is planned for 6.x. `tests/gates/codegen/cx_tailcall_and_vm_traps.sh`
holds every trap above; `tests/gates/codegen/cx_guest_syscall_refusal.sh` the syscall dispatch.

## Closeout audit checklist

Run during CLAUDE.md step 11 (vidya / docs sync) at every minor:

- [ ] Update compiler size for primary host (Linux x86_64) row —
      re-measure `wc -c build/cycc`, do not copy the prior number.
- [ ] Verify each "✅ Narrow + Broad" row still holds by **running the
      compiler on the host**, not by reading a CI lane. A green
      checkmark is not verification (the macOS rot, v5.3.13 → v6.0.32).
- [ ] Re-derive every named gap from live code / the open issue queue.
      A row naming a file, a lib or a bug is a claim with an expiry date.
- [ ] Move any "Queued" platform that landed mid-minor to a ✅
      row with the landing version.
- [ ] Cross-check pinned future targets against
      [roadmap.md](development/roadmap.md) and [roadmap_6.md](development/roadmap_6.md) — no version-skew.
- [ ] Re-verify the SSH-wired hosts: `cyrius audit --internal=platform-check` runs the
      cross-OS self-host on ecb / ach / cass / pi / rv (plain `cyrius audit` is the local item
      suite only); `sh scripts/cross-os-selfhost.sh <host>` runs one host.
