# In a kernel linked in the upper half, a call through `&f` is taken for a closure and faults

**Status:** 🟡 **OPEN** — measured by a boot on aarch64, 2026-12-28; on x86_64 read in the image, not booted.
**Placement:** unpinned — 6.x-line backlog, for the user to place: how a closure is marked there is a design of its own. Never 7.x.
**Discovered:** 2026-12-28, by the check of 6.8.6's plan for the kernel load base (its a3 makes such an aarch64 kernel run at all)
**Severity:** Medium: a fault at the first call through a fn's address; no user program is hit
**Affects:** a `kernel;` image linked where bit 63 of an address is set: `CYRIUS_KERNEL_BASE` or `[sections] base` at `0xFFFF...` on
aarch64, `0xFFFFFFFF80000000` and above in an x86_64 ELF64. riscv64 has the same code (read)

## Reproduction

[`repros/2026-12-28-upper-half-kernel-fn-address/`](repros/2026-12-28-upper-half-kernel-fn-address/): `boot.sh <tree> <scratch>`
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
