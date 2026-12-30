# ADR-008: The riscv64 Target — RV64GC, One Driver, and a Number Rule Without Clashes

**Status**: Accepted — self-hosting since 6.8.1; the x86_64 Linux release has the cross compiler since 6.8.2; a release
runs on a riscv64 machine, and the compiler writes a bare-metal image, since 6.8.4
**Date**: 2026-12-23 (cyrius 6.8.1); brought up to 6.8.2 on 2026-12-24 and to 6.8.4 on 2026-12-25
**Related**: [ADR-003](003-fixed-heap-layout.md) (the heap map, shared by every driver),
[ADR-005](005-two-step-bootstrap.md) (the fixpoint this target is held to as well)

## Context

v6.8.x is the RISC-V minor (roadmap.md, *v6.8.x — Platform: RISC-V rv64*): a fourth instruction set after x86_64,
aarch64 and cx bytecode, accepted only when the compiler reproduces itself on real hardware. The hardware is an Orange
Pi RV2. Its cores have the vector extension; many 64-bit RISC-V Linux machines have not.

aarch64 had shown what a port costs when a question is left open. A raw system-call number there can be x86_64's or the
kernel's own, and the compiler cannot always tell which. Its compiler is two source files, one for the cross compiler
and one for the machine itself, and from v5.6.12 to v5.6.32 the second did not build, because an include had gone into
the first alone. This ADR records how riscv64 answers those questions.

Each decision below says whose it is. **User** is a decision of the user's; **agent default** is a default the port took
without asking, which the user can turn.

## Decision

1. **The baseline is RV64GC** (user, 2026-12-22). The output runs on every 64-bit RISC-V Linux machine. Nothing in it
   needs the vector extension: a vector operation is scalar code, lane by lane (6.8.2). A newer instruction may only come
   later, behind a run-time probe.
2. **Every instruction is 4 bytes** (user, 2026-12-22, for this minor). No compressed instruction is written, so an
   image states only the double-float ABI: `e_machine` 243, `e_flags` 4.
3. **A system-call number says which table it is from** (agent default). Under 1000 it is x86_64's, as everywhere in
   cyrius source, and the compiler translates it. `1000 + N` is riscv64's own `N`. The stdlib's `SYS_*` for riscv64 are
   `1000 +` the kernel's number, except three that keep x86_64's because the translation also rearranges their
   arguments: `SYS_RENAMEAT`, `SYS_POLL` and `SYS_EPOLL_WAIT`. A number that has no translation answers -ENOSYS (-38)
   and never runs another call; written as a literal, it is reported by name.
4. **The names** (agent default): `CYRIUS_ARCH_RISCV64`, `#ifplat riscv64` and `cycc_riscv64`; for the CLI, since 6.8.2,
   `--riscv64` and a dependency's `target = "riscv64"`, and since 6.8.4 `--target=riscv64-bare-metal-elf` and
   `--target=riscv64-bare-metal-bin`. The Windows, macOS and aarch64 Linux CLIs have no compiler for
   riscv64 and refuse all three by name. Programs run under `/usr/bin/qemu-riscv64`, or `qemu-riscv64-static` there.
   `cyrius distlib` compiles a bundle for riscv64 too, and a bundle that does not compile there alone is a warning, as for
   agnos.
5. **One driver for both hosts, and no tracked native binary** (agent default). `src/main_riscv64.cyr` is the cross
   compiler when `cycc` compiles it, and the native compiler when `cycc_riscv64` does. Decision 3 makes that possible:
   the driver's own raw numbers mean the same on both hosts. The cross-built native compiler and the one it builds of
   itself are the same bytes, so there is nothing like `build/cycc-native-aarch64` to keep in step. It is also why the
   cross compiler can write a riscv64 machine's own release (decision 11).
6. **`tp` is the thread's slot block, `gp` is nobody's** (agent default). `lib/thread_local.cyr` keeps the address of
   the thread's slots in `tp`: set for the first thread by the library, for the others by the kernel at `clone`. An
   executable starts with `tp` 0, no block yet: Linux leaves the calling process's `tp` in it across `execve`, so the
   entry clears it (6.8.2). No other emitter writes `tp`, and none writes `gp`; an `asm { }` block can.
7. **What the target does not have is refused, never dropped** (agent default). A source that asks for it stops the
   compile, exit 1, no image: the table below has the list. Another output format is refused before the compile. Every
   emitter shared code can call is written since 6.8.2, so one that is missing is an undefined fn of the compiler, and the
   compiler does not build, as with every other backend. The few that riscv64 does not have because shared code asks first
   (jump tables, the register allocator) end the compile by name if they are ever called.
8. **A division by zero answers as on aarch64** (agent default). `a / 0` is 0 and `a % 0` is `a`; the least i64 divided
   by -1 is itself, with remainder 0. RISC-V's own `div` answers -1 for `a / 0`, so each division carries two more
   instructions. x86_64, Windows and cx stop the program instead. The guide said nothing of it before 6.8.1 and now
   states both.
9. **The Orange Pi RV2 (`ssh rv`) is the fifth verification host** (user, 2026-12-22), from 6.8.1. `cycc_riscv64` must
   rebuild itself byte for byte on the board, not only under qemu, and the release gate asks for it. Since 6.8.2 the whole
   `tests/tcyr` corpus runs there too, as on the other four, and since 6.8.4 the release archive is installed there.
10. **Float and vector arithmetic gives x86_64's bits** (agent default, 6.8.2). RISC-V's float unit has one NaN for every
    answer; the compiler checks each result, and where it is a NaN makes the one x86_64 has. A dot sums in x86_64's order.
    `f64v_fmadd`, `f64v_dot` and `f64v_axpy` round twice and `f32v8_fma` once, as there.
11. **One archive for a riscv64 machine, written on x86_64** (agent default, 6.8.4): `cyrius-<version>-riscv64-linux.tar.gz`,
    with what aarch64's has: the cx compiler and no other cross compiler. One script writes it
    (`scripts/build-linux-riscv64-tarball.sh`), and the release job, CI and the release gate all call that script. GitHub has
    no riscv64 machine, so the board installs the archive and works with it before every tag. The seed is an x86_64
    program: a machine that cannot start it has no source install, and is told so by name.
12. **One bare-metal image, as an ELF and as a flat file** (agent default, 6.8.4). It runs in supervisor mode above the
    machine's firmware. No address in its code is absolute, so the same flat file is for QEMU and for a board. It begins
    with the 64-byte boot header U-Boot's `booti` reads. The entry sets the stack, `tp`, the float unit and the trap vector
    and clears `.bss`. `lib/sbi.cyr` has the firmware's calls.
13. **A `syscall(..)` in such an image takes a trap** (user, 2026-12-25), as on x86_64 and aarch64: the program's own
    handler can serve it, and without one the core stops there. The instruction is `ebreak`. An `ecall` would call the
    firmware, which reads Linux's numbers as its own: 8, Linux's `getxattr`, powers the machine off. An exit stops the
    core without a trap.
14. **`asm { sret; }` is a mnemonic** (user, 2026-12-25), as `eret` is aarch64's. The instructions that read and write the
    control registers are written as raw bytes.

### What riscv64 does not have

| Missing | What happens | Until |
|---|---|---|
| An `async fn` that awaits in its own body | refused by name through 6.8.3 | shipped in 6.8.4, with aarch64's: its locals live in a heap frame, as on x86_64 ([guide](../guides/cyrius-guide.md#async--await)) |
| `shared;` and `object;` | refused | no release named |
| Removing dead code under `CYRIUS_DCE=1` | filled with `nop`s through 6.8.3 | shipped in 6.8.4, with aarch64's ([guide](../guides/cyrius-guide.md#dead-code)) |
| Jump tables, the register allocator, compressed instructions | not used; programs run without | no release named |

The placements are [roadmap.md](../development/roadmap.md)'s. 6.8.1 had the integer half alone: it refused floats, vectors,
`u128` and a struct over 8 bytes as a fn's result by name, no release had the compiler, and the CLI had no option for it.
Through 6.8.3 no release ran on a riscv64 machine, and `kernel;` was refused by name.

## Implementation notes

- `src/backend/riscv64/` has six files: `emit`, `jump`, `fixup`, `syscalls`, `float` (the scalar floats) and `vector`
  (lane by lane: the base has no vector instruction). The dead-code pass is aarch64's own,
  moved to `src/backend/common/dce_words.cyr` for any backend whose instructions are all 4 bytes, and the rows of the
  system-call translation are the ones aarch64 reads, `src/backend/common/syscall_rows.cyr`.
- What shared code needs to know about a backend it asks by name (`src/backend/common/target.cyr`), and a backend that
  leaves an answer out does not build. "Not x86" and "aarch64" had been one flag until 6.8.1.
- `a0` is the accumulator and `a1` the second operand; `a0` to `a5` carry a call's first six arguments and `a7` a system
  call's number; `s0` is the frame. The hidden pointer to a large struct result is argument 0, as on x86_64. A push is
  16 bytes, so `sp` stays aligned.
- Every address and every far call is a pair relative to the program counter that starts with `auipc`, so `--pie` moves
  the image as it is.
- A branch reaches 4 KiB, a `jal` 1 MiB and an `auipc` pair 2 GiB. A distance is checked against its field and never cut
  to it. A condition over more than 1 MiB of code branches to a copy of itself at the far end.
- Two rules are easy to break. A comparison is only remembered, and the branch right after it writes the instruction, so
  nothing may be emitted between the two. And a `lui` of `0x80000` is a negative number on rv64.
- A kernel image (`EKERNEL_START` in `emit`, `EMITELF_KERNEL` in `fixup`) cannot have aarch64's layout. QEMU starts an ELF at
  its lowest loaded address and does not read `e_entry`, so the ELF headers lie outside the one segment, which is the flat
  file. The firmware picks the core that starts, and under QEMU it differs from run to run.

## Consequences

- The compiler's own source uses no float and no vector, so the self-host came a release before them. Compiled for riscv64
  the compiler is 3,611,880 bytes in 6.8.7 (5,901,408 in 6.8.6, 5,827,424 in 6.8.5, 5,695,184 in 6.8.4, 5,522,552 in 6.8.2, 4,957,728 in 6.8.1), the same under qemu-riscv64 and on the board.
- Every `.tcyr` file compiles for riscv64 since 6.8.2. On the board 1,046 of 1,053 pass (6.8.7, 2026-12-30; 1,029 of
  1,036 in 6.8.6), none fails, and 7 skip themselves by name: they test macOS or Windows, or need libssl. In 6.8.1 538 of
  966 compiled.
- A number the kernel itself reads, as a seccomp filter's is, must be written without the 1000: `SYS_IOCTL - 1000`.
- A float is its bits in `a0` between operations and as a fn's result (`_BACKEND_F64_IN_FP` is 0), as an integer is. Between
  fns the float registers carry vectors alone.
- A program for riscv64 that calls `f64_exp`, `f64_exp2`, `f64_ln`, `f64_log2` or `f64_atan` includes `lib/math.cyr`, as for
  aarch64: the float unit has no instruction for them. The result has aarch64's bits, within 1 ulp. Decision 10 does not
  cover them: x86_64 computes them on its x87 unit, and the last bit can differ.
- Nobody has run a kernel image on a board (6.8.4): the gates boot it under QEMU. `programs/boot_sbi.cyr` is the program to
  begin with on one.

## Tests

- `tests/gates/platform/`: `riscv64_identity.sh`, `riscv64_core.sh`, `riscv64_integer.sh`, `riscv64_values.sh` (floats, vectors,
  `u128` and struct results against x86_64's bytes), `riscv64_dead_code.sh`, `riscv64_syscall_routes.sh`,
  `riscv64_peer_calls.sh`, `riscv64_asm_arms.sh`, and `riscv64_selfhost_qemu.sh` (the compiler under qemu, on a CPU with
  RV64GC and nothing more too).
- The `rv64` rows of every gate that reads `tests/gates/drivers.inc`, and `tests/gates/codegen/far_condition_every_target.sh`.
- The CLI: `tests/gates/toolchain/cli_riscv64_target.sh`; the installed x86_64 release: `ci_installs_the_release_tarball.sh`;
  the riscv64 archive: `riscv64_tarball_installs.sh`.
- The kernel image, booted under `qemu-system-riscv64`: `scripts/qemu-boot-gate.sh` (`programs/boot_sbi.cyr`, both files), and in
  `tests/gates/platform/` `riscv64_kernel_boots.sh` and `mem_chunks_bare_metal_riscv64.sh`. CI's `bare-metal-boot` job runs
  the three.
- CI's `riscv64` job: the core, integer, values and self-host gates, a new project through `cyrius build`, `run` and `test`,
  the archive installed and used, and the whole corpus, all under qemu.
- The board: `scripts/cross-os-selfhost.sh rv crossos`, a leg of the release gate. It installs the archive too.

How to run them: [dev-tools-linux.md](../development/dev-tools-linux.md), *riscv64*.
