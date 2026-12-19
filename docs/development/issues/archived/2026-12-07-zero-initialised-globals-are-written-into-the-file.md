# Zero-initialised globals are written into the executable as zero bytes — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane zbss, wave 2; commits `e7edef683`, `908d78058`: the filed repro gives the decided result and its regression rows pin it — the full wave the user chose (D18); every native writer here, and the cx writer in wave 3 (lane w3cx, `e7edef683`, agent default a7: .cyx format version 2 carries the zero tail's size). CHANGELOG [6.7.20] § Zero-initialised globals out of the file; FIXUP split into its steps)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07, with
[`repros/2026-12-07-zero-initialised-globals-are-written-into-the-file.sh`](../repros/2026-12-07-zero-initialised-globals-are-written-into-the-file.sh).
**Placement:** 6.7.20 — repair release 2 (zbss lane, wave 2, unit Z2: the user chose the full wave 2, D18, 2026-12-13; was: Unplaced — filed by sakshi for triage) — never 7.x.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit (size and performance lens).
**Severity:** Low — no wrong value; a file-size cost. Every byte of every global is a byte in the file, zero or not.
**Affects:** cyrius 6.7.18 (the repro), x86_64 and aarch64 ELF executables. The kernel writers write the zeros the
same way (by reading); PE and Mach-O not checked.

## Summary

An ELF executable's data segment holds the global variables, then the string literals. The writer puts all of it in
the file: `p_filesz` covers every global, and the bytes of a zero-initialised global are written out as zeros. So a
64 KiB zero buffer adds 64 KiB to the file.

The section table calls the var area `.bss` (`SHT_NOBITS`), so `size(1)` reports it as bss. It is not zero-fill: the
loader reads it from the file. `p_memsz` is `p_filesz` + 4,096 (a runtime tail), not the var area.

The W^X proposal that set this layout ([archived](../proposals/archived/2026-06-29-elf-wx-separate-code-data-segments.md),
`.bss` bullet) says `.bss` is "already handled by `p_memsz > p_filesz`". In 6.7.18 it is not.

## Reproduction

```sh
sh docs/development/issues/repros/2026-12-07-zero-initialised-globals-are-written-into-the-file.sh
```

**Actual** (cyrius 6.7.18, default build):

```
x86_64   nobuf     4464 B   data LOAD filesz 0x000010 memsz 0x001010
x86_64   zbuf     70008 B   data LOAD filesz 0x010018 memsz 0x011018
aarch64  nobuf    65904 B   data LOAD filesz 0x000010 memsz 0x001010
aarch64  zbuf    131440 B   data LOAD filesz 0x010010 memsz 0x011010
x86_64 zbuf data segment: 65560 B in the file, 0 non-zero
```

`zbuf` adds one live `var zbuf: u8[65536];`. The file grows by 65,544 B on x86_64 and 65,536 B on aarch64, and every
byte of the x86_64 data segment is zero. `size zbuf` reports `bss 65560`.

**Expected:** the file grows by a few bytes of code. The zero bytes cost memory only (`p_memsz > p_filesz`).

**In sakshi:** a probe that logs one line with sakshi 2.6.2's bundle under `CYRIUS_DCE=1` has an 11,648 B var area in
its file, 11,575 B of it zero. Without sakshi the same probe has 2,360 B (2,322 zero). So about 9.2 KB of sakshi's
contribution to that binary is zero bytes.

## Root cause

`EMITELF_USER` (`src/backend/x86/fixup.cyr:1546`) sets `filesz = data_foff + totvar + spos` (`:1569`), puts the
string pool after the var area (`rod_foff = data_foff + totvar`, `:1658`), writes `totvar` zero bytes
(`:1717-1720`), then overwrites the statically initialised slots (`_EMIT_GVAR_STATIC_INITS`, `:1722`). `p_memsz` is
`dseg + 4096` (`:1699`). The aarch64 writer (`EMITELF`, `src/backend/aarch64/fixup.cyr:746`, `:763`, `:830`) is the same. The
kernel writers do the same at `x86/fixup.cyr:1263` and `:1472`.

## Proposed fix

Order the data segment so the zero bytes come last: string pool and statically initialised globals first, then the
zero-initialised globals. Set `p_filesz` to end before them and `p_memsz` to cover them, which is what `SHT_NOBITS`
already claims. Var offsets are a prefix sum in `FIXUP` (`x86/fixup.cyr:418-464`), so the order is decided in one
place; the string-address fixups (`dbase + totvar + idx`, `:552`) would change with it.

Speculation: putting the string pool in the read-only code segment instead would also make literals non-writable.

## Consumer-side workaround

Allocate the buffer at run time instead of declaring it static. That costs an allocation and a check on every use,
which a logging library's hot path cannot take. sakshi keeps its buffers static and pays the file bytes.
