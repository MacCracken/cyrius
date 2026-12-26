# A kernel's load base that cannot be read is ignored on x86_64 and aarch64

**Status:** 🟡 **OPEN**, answered: the user (2026-12-25) has it refused, as riscv64 does. Reproduced on 6.8.4.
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
