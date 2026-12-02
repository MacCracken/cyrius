# `simd_has_avx2()` and `simd_has_fma()` skip the OS-support check: a ymm kernel they gate dies with SIGILL where XSAVE is off — open

**Status:** 🟡 **OPEN** — reproduced on cyrius 6.7.18 (`2474ad137`), 2026-11-19, x86_64. Under
`qemu-x86_64 -cpu max,-xsave` `simd_has_avx2()` returns 1 and the next `f64v256_add` raises SIGILL. Under
`-cpu Haswell,level=4,-avx2` it returns 1 on a CPU without AVX2.
**Placement:** unpinned — 6.x-line backlog (a runtime item, so never 7.x).
**Discovered:** 2026-11-18, during dhvani 2.3.3's P(-1) audit. dhvani 2.3.2 gates every `f64v256_*` call on
`simd_has_avx2()` (`dh_simd_wide_len`, `dhvani/src/simd.cyr`).
**Severity:** **Medium.** It is a hard crash, but only where the OS has not enabled the AVX state or the CPU's
largest CPUID leaf is below 7. A consumer can do the check itself.
**Affects:** cycc 6.4.8 (where the probe landed) through 6.7.18, x86_64. aarch64 and cx are unaffected: the probe
is `#ifdef CYRIUS_ARCH_X86` and answers 0 there.

## Summary

`simd_has_avx2()` (`lib/simd.cyr:317`) answers from CPUID.7.0:EBX bit 5 alone. That bit says the *CPU* implements
AVX2. It does not say the *OS* saves and restores the ymm registers, and without that every VEX.256 instruction
raises #UD.

The Intel SDM (vol. 1 §14.3 for AVX, §14.7.1 for AVX2) requires three checks before using AVX2:
1. **CPUID.1:ECX.OSXSAVE (bit 27) = 1.** The OS has set CR4.OSXSAVE, which also makes `xgetbv` legal.
2. **XCR0 bits 2:1 = 11b** (`xgetbv` with ecx = 0). The OS has enabled the SSE and AVX state.
3. **CPUID.7.0:EBX.AVX2 (bit 5) = 1.** The CPU implements AVX2.

The probe does only the third.

It also never checks that leaf 7 exists. The SDM's CPUID entry says a leaf above the maximum basic leaf
(CPUID.0:EAX) returns *the data for the highest basic leaf*. So on a CPU or VM whose maximum basic leaf is below 7,
bit 5 is a bit of some other leaf's EBX. On leaf 4 it is part of the cache line size minus one (63 for a 64-byte
line), which has bit 5 set.

**`simd_has_fma()` (`lib/simd.cyr:414`) has the same gap.** FMA3 is VEX-encoded, and the SDM's FMA detection
(§14.5.3) requires the same OSXSAVE and XCR0 checks. `f32v8_fma_ptr` (`:428`) gates a ymm `vfmadd231ps` on
`simd_has_fma()` alone, so it is also exposed to an AVX-less OS state.

Where it bites:
- **Linux booted with `noxsave`.** CR4.OSXSAVE stays clear, so OSXSAVE reads 0 while leaf 7 still reports AVX2.
- **A hypervisor that passes leaf 7 through but masks XSAVE.** `-cpu host,-xsave` under KVM is the same shape as
  the qemu model below.
- **A VM or BIOS that caps the maximum CPUID leaf** below 7 ("Limit CPUID Maxval").

The stdlib's own gated wrappers all take the ymm path on these machines:
- `f64v4_fmadd_ptr` (`:195`) and `f64v4_dot_ptr` (`:204`);
- `f32v8_dot_ptr` (`:438`);
- the value forms at `:674` and `:682`;
- `f32v8_fma_ptr`, through `simd_has_fma()`.

So does every consumer that follows the guide (`docs/guides/cyrius-guide.md`, the `simd_has_avx2()` section).

## Reproduction

[`repros/2026-11-19-simd-has-avx2-skips-the-os-check.cyr`](repros/2026-11-19-simd-has-avx2-skips-the-os-check.cyr)
computes the SDM check beside `simd_has_avx2()`. Like a consumer, it runs `f64v256_add` whenever
`simd_has_avx2()` says 1. From the repo root (`qemu-x86_64` is qemu's user-mode emulator):

```sh
cyrius build docs/development/issues/repros/2026-11-19-simd-has-avx2-skips-the-os-check.cyr /tmp/avx2os
ulimit -c 0          # qemu writes a ~270 MB core into the cwd on the SIGILL
/tmp/avx2os; echo $?
qemu-x86_64 -cpu max,-xsave /tmp/avx2os; echo $?
qemu-x86_64 -cpu Haswell,level=4,-avx2 /tmp/avx2os; echo $?
qemu-x86_64 -cpu Nehalem /tmp/avx2os; echo $?
```

Measured on cyrius 6.7.18 (`2474ad137`), 2026-11-19:

| Run | `simd_has_avx2()` | SDM check | Result |
|---|---|---|---|
| native (AVX2 host) | 1 | 1 | ymm kernel runs, exit 0 |
| `-cpu max,-xsave` | **1** | 0 | **SIGILL** in `f64v256_add`, exit 132 |
| `-cpu Haswell,level=4,-avx2` | **1** | 0 | `MISMATCH`, exit 1 |
| `-cpu Nehalem` | 0 | 0 | exit 0 |

In the leaf-4 row the kernel happens to run. `f64v256_add` is `vaddpd ymm`, which is AVX1, and that model still has
AVX and its OS state. A kernel that uses an AVX2-only instruction would fault there too.

**Expected once fixed:** every row exits 0.

## Root cause

- `_avx2_cpuid_probe` / `simd_has_avx2` (`lib/simd.cyr:301`, `:317`) read leaf 7 unconditionally and test bit 5
  only.
- `_fma_cpuid_probe` / `simd_has_fma` (`:398`, `:414`) read leaf 1 and test bit 12 only.
- Neither reads CPUID.0:EAX or XCR0.

## Proposed fix

One shared, cached probe that both answers go through:

```
_simd_os_ymm():  CPUID.1:ECX bit 27 (OSXSAVE) and bit 28 (AVX) set,
                 then xgetbv(0) & 6 == 6     (0F 01 D0; only after OSXSAVE is confirmed,
                                              since xgetbv #UDs without it)
simd_has_avx2(): _simd_os_ymm() && CPUID.0:EAX >= 7 && CPUID.7.0:EBX bit 5
simd_has_fma():  _simd_os_ymm() && CPUID.1:ECX bit 12
```

The repro's `rp_avx2_usable` is this check, written out.

Both caches stay idempotent: CPUID and XCR0 are fixed for the life of the process. The probe still compiles to
nothing off x86.

Two more pieces:
- **A gate:** run the repro under `qemu-x86_64 -cpu max,-xsave` and `-cpu Haswell,level=4,-avx2`, so a later
  probe edit cannot drop the check silently.
- **The guide's note** (cyrius-guide.md, "`simd_has_avx2()` tests `CPUID.7.EBX` bit 5") should say what the probe
  now checks.

## Consumer-side workaround

None shipped yet. dhvani sends every ymm call through one cached gate, `dh_simd_wide_len` in `dhvani/src/simd.cyr`,
so a stopgap there means one extra condition plus the probe above. Until then, dhvani's 256-bit kernels inherit
this crash.
