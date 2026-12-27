# A kernel's load base that cannot be read is ignored on x86_64 and aarch64 — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1; the words are an agent default, a11). `40300000`, `0X40300000` and `zzz` are refused on x86_64, aarch64 and riscv64 with one text, exit 1 and no image, through `CYRIUS_KERNEL_BASE` and through `[sections] base`; `0x40300000` links where it did, and with none set the default holds. By an agent default `0x0` and a number of more than 64 bits are refused too. Rows: `fork_flag_parity.sh` kernel-base, `target_selectors_exclusive.sh` K2. Not covered: an x86_64 ELF32 image still cuts a base of 4 GiB or more to 32 bits ([its own issue](../2026-12-27-an-x86-elf32-kernel-cuts-a-load-base-of-4-gib-to-32-bits.md), which waits for the user). CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, answered: the user (2026-12-25) has it refused, as riscv64 does. Reproduced on 6.8.4.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, by the 6.8.4 lane bare
**Severity:** Low: the image links at the default address, and nothing says so
**Affects:** `[sections] base` in cyrius.cyml and `CYRIUS_KERNEL_BASE`, for `kernel;` images

## Reproduction

```sh
printf 'kernel;\nvar x = 1;\n' > k.cyr
for v in 0x40300000 40300000 0X40300000 zzz; do
  for c in cycc cycc_aarch64 cycc_riscv64; do
    CYRIUS_KERNEL_BASE=$v build/$c < k.cyr > k.bin 2> k.err; echo "$v $c rc $?"; readelf -lW k.bin | awk '/LOAD/ { print $3; exit }'
  done
done
```

| value | x86_64 | aarch64 | riscv64 |
|---|---|---|---|
| `0x40300000` | 0x40300000 | 0x40300000 | 0x40300000 |
| `40300000`, `0X40300000`, `zzz` | 0x00100000, the default, rc 0 | 0x40000000, the default, rc 0 | refused by name, rc 1 |

## Acceptance

The three values are refused on all three with one text, through the variable and through `[sections] base`. Every base that is
read today links where it does today, and with none set the default holds.
