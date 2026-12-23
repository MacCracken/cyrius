# A bare-metal riscv64 target: `--target=riscv64-bare-metal-elf`

**Filed:** 2026-12-23, from the review of the language the user asked for while 6.8.1 closed.
**Status:** 🟡 **PROPOSED — scoped, not started.**
**Placement:** [roadmap_6.md](../roadmap_6.md) § *The line after 6.8.1*, item 2: inside v6.8.x, after 6.8.2 makes rv64
whole (the user, 2026-12-23: "yes; we have hw but doen't need to support agnos on rv64 in 6.8"). 6.8.1's agent default
a9 left the kernel image mode out. Never 7.x.
**Out of scope, by the user's word:** agnos on rv64. Also out: more than one hart, paging helpers, interrupt
controller drivers (a kernel's work, not the language's), compressed and vector instructions (6.8.1's D1: RV64GC).
**Affects:** `src/main_riscv64.cyr`, `src/backend/riscv64/fixup.cyr`, `cbt/cli_args.cyr`, `cbt/build.cyr`,
`cbt/commands/build_run.cyr`, `scripts/qemu-boot-gate.sh`, a new `lib/sbi.cyr`, the bare-metal gates, the guide's
*Kernel Mode* and target sections, `docs/platform-status.md`, `docs/development/dev-tools-linux.md`, vidya.
**Measured on:** a read-only export of `l681-int` at `7fed2e305`; the board over `ssh rv`, read-only, 2026-12-23.

## Summary

x86_64 and aarch64 have a bare-metal target: a triple that forces kernel mode, a settable load base, a module check,
and a QEMU boot gate. riscv64 has none: `src/main_riscv64.cyr` reads no `CYRIUS_KERNEL`, and the CLI knows two
triples. The work mirrors the aarch64 target's, plus what the board needs to load an image at all. The repeatable
proof is QEMU's `virt` machine. The board's kernel cannot `kexec`, so a proof there goes through U-Boot and the
serial console, which is the user's hardware call (below).

## What exists

| Piece | x86_64 / aarch64 today | riscv64 at 6.8.1 |
|---|---|---|
| the triple | `--target=x86_64-bare-metal-elf`, `--target=aarch64-bare-metal-elf` (`cbt/cli_args.cyr:846–923`), each sets `CYRIUS_KERNEL=1` | none |
| kernel mode in the driver | state cell `0x18FCA0` (`src/main_aarch64.cyr:218`) | not read |
| load base | cell `0x18FCE8` from `[sections] base` / `CYRIUS_KERNEL_BASE`; aarch64 defaults to `0x40000000` (`aarch64/fixup.cyr:_kernel_load_base`) | none |
| the image writer | `EMITELF_KERNEL` (78 lines on aarch64) | none |
| host-only module check | shared front end (`#host_only`, `parse/prog.cyr`) | inherited |
| bounds and coverage modes refused for a kernel | shared | inherited |
| raw-byte `asm { }`, `#naked`, fences | yes | yes (6.8.1: the atomics, thread starts and `setjmp`, held to an assembler's table by `riscv64_asm_arms.sh`) |
| boot gate | `scripts/qemu-boot-gate.sh`; `mem_chunks_bare_metal_aarch64.sh` boots `-M virt`, prints PL011 markers, powers off through PSCI | none |

anshan has `qemu-system-aarch64`, `-i386` and `-x86_64`. **`qemu-system-riscv64` is not installed.**

## The board (read over `ssh rv`)

- "ky x1 orangepi-rv2 board", Linux 6.18.64-current-spacemit, 8 harts, sv39, RV64GCV with Zba, Zbb, Zbs, Zicond, Zfh.
- Firmware: SBI specification v1.0, OpenSBI 1.3 (`SBI implementation ID=0x1 Version=0x10003`). The kernel's early
  console is `earlycon=sbi`, so the legacy console call answers there.
- RAM starts at address 0 (`00080000-2ff3ffff : System RAM`).
- It boots through U-Boot and `/boot/extlinux/extlinux.conf`, which has one label; the console is `ttyS0` at 115200.
- **No `kexec`**: the kernel has no `CONFIG_KEXEC` and the tool is not installed. No `fw_setenv` either.

So a bare-metal image can only be started there by U-Boot, and what it prints can only be read on the serial line.

## Deliverables

1. **The triple.** `--target=riscv64-bare-metal-elf` in the CLI, with the pairing rule `--aarch64` has (6.7.x's D20)
   for `--riscv64`, and the Windows and macOS CLIs' refusal by name.
2. **Kernel mode in the driver and the image writer.** `CYRIUS_KERNEL` and `CYRIUS_KERNEL_BASE` read in
   `src/main_riscv64.cyr`; `_kernel_load_base` defaulting to `0x80200000`, where OpenSBI enters a supervisor-mode
   payload on QEMU's `virt`; `EMITELF_KERNEL` for riscv64. The entry keeps `a0` (the hart id) and `a1` (the device
   tree) for the program and sets the stack.
3. **A flat image with the 64-byte RISC-V boot header** (`RISCV` at 0x30, `RSC\x05` at 0x38), so U-Boot's `booti` and
   an extlinux `kernel` line load it. QEMU takes the ELF; the board needs this. It zeroes its own `.bss`.
4. **`lib/sbi.cyr`.** The firmware calls a bare-metal program needs before it has a driver: console write (the legacy
   call, which both QEMU's firmware and the board's answer) and system reset (shutdown, reboot). Each `ecall` is raw
   words in an `asm { }` block, with a row in `tests/data/riscv64_asm_arms.txt`.
5. **The library's arms under kernel mode.** The allocator's first chunk (the twin of
   `alloc_first_chunk_small_board.sh`) and `lib/string.cyr`'s chunked copies. What an unaligned load does in a
   supervisor-mode image before paging is on is measured by the gate, not assumed.
6. **A trap taken and returned.** A `#naked` handler in `stvec` that returns with `sret`, proven in the boot gate by
   one deliberate trap. Control-register access is raw words behind named helper fns.

## Gates

- `scripts/qemu-boot-gate.sh` gains riscv64: `qemu-system-riscv64 -M virt -bios default -kernel <image> -nographic`.
  The image writes its markers through the firmware and powers off through a system reset, and QEMU exits. Without
  the emulator the gate exits 77, a SKIP named as one and never a pass; under `CYRIUS_REQUIRE_BOOT=1` it fails.
- `mem_chunks_bare_metal_riscv64.sh`, the small-board allocator twin, the host-only module row for the third triple,
  and the CLI's rows for three triples.
- The flat image: its header fields checked byte for byte, and booted by QEMU (which loads that form too).
- `dev-tools-linux.md` and CI gain `qemu-system-riscv64` and its firmware.

## The board proof (the user's call)

| Way | What it needs | What it gives |
|---|---|---|
| (a) one manual run at the arc's close | a second extlinux label for the image, picked at U-Boot's menu on the serial console | a transcript for the CHANGELOG; not a gate |
| (b) a gate leg | the board's UART wired to a dev box, and a script that picks the label at the menu and reads the markers | a sixth leg of the release gate for the bare-metal image |

⚠ The image is never made the default label: a probe that hangs would leave the fifth verification host unbootable
until someone holds its SD card.

With no `kexec`, the board cannot start the image from Linux and hand the result back, so the repeatable proof is
QEMU. On the board it is (a) unless the serial line is wired to a dev box, which this scope could not see.

## Sizing

One lane. The image writer needs only the integer emitters 6.8.1 has, but 6.8.2's port lanes own the driver, the
fixup file and the CLI plumbing, so this lane runs in the release after 6.8.2 or as a late wave of it, not beside them.

## Questions for the user at its open

1. The board proof: (a) or (b)?
2. The load base for the board build: RAM starts at 0 there, so its image links at `0x200000` through
   `[sections] base`, while QEMU's links at `0x80200000`. Two builds of one program (recommended), or a
   position-independent kernel image, which aarch64 does not have either?
3. Inline-assembly mnemonics for riscv64 (`csrr`, `csrw`, `sret`, `wfi`, `ecall`), as x86 has for its kernel
   instructions, or raw words behind helper fns (recommended: raw words now; mnemonics change what compiles and can
   follow on a filed need).
