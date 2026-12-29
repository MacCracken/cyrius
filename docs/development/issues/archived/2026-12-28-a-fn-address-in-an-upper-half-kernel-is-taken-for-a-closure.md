# In a kernel linked in the upper half, a call through `&f` is taken for a closure and faults — RESOLVED

> ✅ **RESOLVED in v6.8.6** (an agent default, a20: how a closure is marked was the open question). In a `kernel;` image a capturing closure's mark is a FLIPPED bit 63, and a value is a closure when its bits 63 and 62 differ: in an address of either half they are alike, so `&f` is never read through, and a closure whose environment is in the upper half works too. That one faulted on all three targets, in a kernel at a low base as well. `k_fncall.cyr`, unchanged, prints `S1 @ABCEF` plain, with `--pie` and without its dead code; *Acceptance* below says `S1 @ABEF`, which is `k.cyr`'s text (`fncall1(p, 66)` writes `B` and gives the `C`). x86_64 and riscv64 were booted for the first time: both faulted there before, and are right now. A call through a value is 2 bytes longer on x86_64, 4 on aarch64, 0 on riscv64; every file that is no kernel keeps its bytes. Not covered: a closure from an `object;`, a `shared;` or a PE file, which keeps the set bit, and an aarch64 address with a tag or a signature in its top byte (the guide's *Kernel Mode* says both). Rows: `kernel_upper_half_boots.sh`. CHANGELOG [6.8.6].

**Status:** ✅ **RESOLVED in v6.8.6** (see the banner). Was: 🟡 **OPEN** — measured by a boot on aarch64, 2026-12-28; on x86_64 read in the image, not booted.
**Placement:** 6.8.6, by the agent default a20: the release's own a3 made such a call fault in an aarch64 kernel that ran before. Was: unpinned, for the user
to place. Never 7.x.
**Discovered:** 2026-12-28, by the check of 6.8.6's plan for the kernel load base (its a3 makes such an aarch64 kernel run at all)
**Severity:** Medium: a fault at the first call through a fn's address; no user program is hit
**Affects:** a `kernel;` image linked where bit 63 of an address is set: `CYRIUS_KERNEL_BASE` or `[sections] base` at `0xFFFF...` on
aarch64, `0xFFFFFFFF80000000` and above in an x86_64 ELF64. riscv64 has the same code (read)

## Reproduction

[`repros/2026-12-28-upper-half-kernel-fn-address/`](../repros/2026-12-28-upper-half-kernel-fn-address/): `boot.sh <tree> <scratch>`
boots two kernels at `0xFFFF000043000000` under `qemu-system-aarch64`, with the MMU on and the lower half unmapped. With the
aarch64 repair of 6.8.6 in, `k.cyr` prints `S1 @ABEF`. `k_fncall.cyr` is the same kernel with one call written as `fncall1(p, 66)`,
`var p = &f;`, and stops there: a data abort at `0x7fff00004300046c`, which is `f`'s address without its top bit.

(6.8.5 does not get that far: its stack and its globals are in the lower half.)

## Root cause

A capturing closure's value is the address of its environment with bit 63 set (`ECLTAG`), and every call through a value asks that
bit (`ECLENV`, `ECLNORM`, in each backend's `emit.cyr`). The comment there says why it was free: "Bit 63 is free on every target we
emit for: user-space pointers are < 2^48". A kernel in the upper half has it set in every fn address. Direct calls are right.

## Directions, none tried

- Another mark in a kernel image: a fn's address and an environment's are both multiples of 8 at least, so bit 0 is free. The tag
  is one instruction in each of three helpers a backend, but every value that crosses into an older object file changes meaning.
- Ask the address and not the bit: a value inside the image's own code is a fn.
- Refuse a capturing closure in such a kernel and treat every value as a fn's address.

## Acceptance

`k_fncall.cyr` prints `S1 @ABEF` in the four modes of `boot.sh`; a capturing closure called through a parameter works in the same
kernel, or is refused by name; user programs keep their bytes.
