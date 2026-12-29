# An x86_64 `kernel;` image that is an ELF32 cuts a load base of 4 GiB or more to 32 bits, without a word — RESOLVED

> ✅ **RESOLVED in v6.8.6** (the user's D4: refused by name; that the image's end counts and not its base alone is an agent default, a2). `0x140300000` and `0xFFFFFFFFFFFFF000` are exit 1 with nothing written, *.. is no load address for this ELF32 kernel image, which must end by 4 GiB: write a lower one, or set CYRIUS_ELF64_KERNEL=1 for an ELF64*; so is a base below 4 GiB whose image ends past it, which had the same wrong addresses. `0x40300000` links where it did, with the bytes it had, and the ELF64 image, `--pie`, aarch64 and riscv64 take such a base as before. Rows: `fork_flag_parity.sh` kernel-base. CHANGELOG [6.8.6].

**Status:** ✅ **RESOLVED in v6.8.6** (see the banner). Was: 🟡 **OPEN**. Reproduced on 6.8.4 and on 6.8.5's tree.
**Decision (user, 2026-12-28, at the 6.8.6 open):** D4 — refuse it, naming `CYRIUS_ELF64_KERNEL=1`.
**Placement:** 6.8.6 — found by 6.8.5's review of the kernel load base. Never 7.x.
**Discovered:** 2026-12-27, by the 6.8.5 lane tool (unit T4, the kernel load base)
**Severity:** Low: a silent wrong address, and the CLI's bare-metal targets are not hit
**Affects:** `CYRIUS_KERNEL_BASE` with `build/cycc` for a `kernel;` source, without `CYRIUS_ELF64_KERNEL=1`

## Reproduction

```sh
printf 'kernel;\nvar x = 1;\n' > k.cyr
for v in 0x40300000 0x140300000 0xFFFFFFFFFFFFF000; do
  CYRIUS_KERNEL_BASE=$v build/cycc < k.cyr > k.bin; echo "$v rc $? $(readelf -lW k.bin | awk '/LOAD/ { print $3; exit }')"
done
```

| value | x86_64 (an ELF32) | x86_64 with `CYRIUS_ELF64_KERNEL=1`, aarch64, riscv64 |
|---|---|---|
| `0x40300000` | 0x40300000 | 0x40300000 |
| `0x140300000` | **0x40300000**, rc 0, nothing on stderr | 0x140300000 |
| `0xFFFFFFFFFFFFF000` | **0xfffff000**, rc 0, nothing on stderr | 0xfffffffffffff000 |

## Root cause

Without `CYRIUS_ELF64_KERNEL=1` the image is an ELF32, whose addresses are 32 bits wide. The writer stores the low half of
the base. `cyrius build --target=x86_64-bare-metal-elf` writes an ELF64 and is right.

## The question, for the user

6.8.5's answer (D1, a11) refuses a base that cannot be read, and keeps every base that is read today where it links today.
This one is read, and links somewhere else. Refuse it too, naming the ELF64 switch? It is a few lines beside
`_k_base_refused` (src/backend/common/runtime.cyr) and one row in `fork_flag_parity.sh`; it waits for the answer alone.

## Acceptance

A base of 4 GiB or more is refused for an ELF32 image, rc 1, nothing written, with a text that names
`CYRIUS_ELF64_KERNEL=1`. The three other compilers and the ELF64 image are as they are.
