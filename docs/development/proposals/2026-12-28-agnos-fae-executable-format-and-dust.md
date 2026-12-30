# FAE and DUST: write agnos programs in AGNOS's own format, with debug information of its own

**Filed:** 2026-12-28, by **agnos**, on the user's word ("can we look into that more for agnos so we can get it added and filed
for cyrius to update").
**Status:** 🟡 **PARTLY SHIPPED in v6.8.6**: items 1 – 3 under *What is asked*, the writer, the hashes and DUST's table of functions. Open: item 4,
DUST's line data, and item 5, signing a finished file. Run with 6.8.7, 2026-12-30: the script below accepts the file, every function of
its DUST has `lines` all ones, and it carries no signature. An ELF stays the default for `--agnos`. The format as it ships is
[fae-format.md](../../fae-format.md); this file is the filing, with what was measured and answered.
**Placement:** item 4 in v6.9.x, with the record of which line each instruction came from: [roadmap_6.md](../roadmap_6.md) § *Line-level debug
information*. Item 5 unplaced. (Items 1 – 3 were placed in 6.8.6 by the user, 2026-12-28.)
**Severity:** no build is broken. agnos programs are ELF today and stay buildable as ELF.
**Affects:** the agnos output of the executable writers (`EMITELF_USER` in `src/backend/x86/fixup.cyr`; the aarch64 and riscv64
twins once agnos runs there), `src/backend/common/runtime.cyr`, and the `cyrius` CLI. No language change. Linux, macOS,
Windows and bare-metal output does not change.
**Decided at its open:** the questions at the end are answered (§ *cyrius's answers*). The layout below is settled: agnos builds its loader against it, so a
change goes to the user and to agnos first.
**agnos's half:** `agnos/docs/development/proposals/2026-12-28-fae-executable-format.md`. This file repeats everything the
compiler side needs, so nobody has to open that one.
**Read on:** cyrius's live tree on anshan (6.8.5 open), 2026-12-28. **Measured with** cyrius 6.7.24 on archaemenid.

## Summary

**FAE** (Formatted AGNOS Executable) is AGNOS's own program format and **DUST** (Debug and Unwind Symbol Table) its debug
information. The user decided on 2026-12-27: cyrius writes it, the agnos kernel loads it, sigil signs it; the signature is in
the header from version 1; ELF stays for Linux builds and foreign programs.

The ask is a second container for bytes cyrius already makes. The code generator does not change.

## What agnos worked around (through 6.8.5)

- **A crash gives an address and nothing else.** The kernel logs the instruction pointer. To learn which function it was, the
  program is built again with `CYRIUS_SYMS` and the text file is searched by hand. The dump is written only when asked for,
  is not attached to the program, and names no line.
- **Nothing at launch shows that a program is the one that was built.** ELF has no standard place for a signature.
- **The agnos loader has needed five repairs for fields that agnos programs never use** (file offsets, the table offset, the
  entry address, overlapping segments, permission bits). FAE has none of those fields.

## What is asked

1. **A FAE writer for agnos**, chosen by a flag. ELF stays the default for `--agnos` until a kernel that loads FAE has shipped
   and run on hardware; agnos will say when. That kernel is agnos 1.59.0 (the user, 2026-12-28), released the same day.
   **agnos stays on cyrius 6.7.x until later in the 6.8 line** (the user, the same day), so nothing here is waited for before that. Both must stay available after that, since gdb and `readelf` read only ELF.
2. **The hashes filled in.** `cycc` can write them, or the CLI can after it, as `cyrsign-efi` works on a finished image. **A file
   whose hashes were not filled in must never be left as the output**: the kernel would refuse it with a message about damage.
3. **DUST, functions first.** The function table needs only what `_emit_sym_dump` already walks, plus each function's size,
   file and frame kind. It can ship before line data exists (`lines` is all ones).
4. **DUST's line data**, from the same record the DWARF arc will build. One record and two writers, not two records.
5. **Signing**, later: a way to add a signature to a finished FAE file. `cyrsign` already makes Ed25519 signatures. The message is
   bytes 0–511.

## The format, version 1

### The file

Four parts in this order, each starting on a 4 KB boundary. All numbers are little-endian and unsigned.

| Part | Where | Loaded into memory |
|---|---|---|
| Head, 4,096 bytes | 0 | no |
| Code | 4,096 | read + execute, at `0x400000` |
| Data | the next 4 KB boundary after the code | read + write, at `data_addr`, followed by `zero_size` zero bytes |
| DUST (may be absent) | the next 4 KB boundary after the data | never |

**The file never states where a part is or what may be done with it.** Both follow from the sizes and from which part it is.
Padding between parts is zero. The code is padded even when no data follows it.

### The head

Bytes 0–511 are what gets signed. Bytes 512–4,095 hold the signatures.

| Offset | Size | Field | Rule |
|--:|--:|---|---|
| 0 | 4 | `magic` | `FAE` and a zero byte: `46 41 45 00` |
| 4 | 4 | `version` | 1 |
| 8 | 4 | `head_len` | 512, the signed length |
| 12 | 4 | `machine` | 1 x86_64 · 2 aarch64 · 3 riscv64; a kernel takes only its own |
| 16 | 4 | `kind` | 1, a program. Any other value is refused; 2 is set aside for the kernel, longer term |
| 20 | 4 | `flags` | 0 |
| 24 | 4 | `entry` | an offset into the code, below `code_size` |
| 28 | 4 | `code_size` | bytes. The code and the data together, with the head and the padding, are at most 16 MB |
| 32 | 4 | `data_size` | bytes in the file |
| 36 | 4 | `zero_size` | bytes of zeroed memory after the data; `data_size` + `zero_size` is at most 32 MB |
| 40 | 4 | `data_addr` | a multiple of 2 MB, at or after the end of the code; the data and zero bytes end by `0x10000000` |
| 44 | 4 | `dust_size` | bytes, or 0 when none was written |
| 48 | 16 | reserved | 0 |
| 64 | 32 | `code_hash` | SHA-256 of the `code_size` code bytes |
| 96 | 32 | `data_hash` | SHA-256 of the `data_size` data bytes |
| 128 | 32 | `dust_hash` | SHA-256 of the DUST bytes; 0 exactly when `dust_size` is 0 |
| 160 | 32 | `name` | the project's name, up to 31 bytes, then zeros to the end of the field |
| 192 | 16 | `release` | its version, up to 15 bytes, then zeros to the end of the field |
| 208 | 304 | reserved | 0 |

A reserved byte or a flag that is not 0 is refused, so version 1 can never be handed a rule it does not know.

**Signatures**, from offset 512: a count (4 bytes; 0 means unsigned), 4 zero bytes, then for each one its algorithm (4 bytes),
its length (4 bytes), a 32-byte key id (SHA-256 of the public key) and the signature itself, padded to 8 bytes.
Algorithm 1 is Ed25519 (64 bytes) and 2 is ML-DSA-65 (3,309 bytes). One of each takes 3,464 of the 3,584 bytes, so a
post-quantum signature fits beside the first one with no new version. The message signed is bytes 0–511 exactly.

### DUST

A block of its own, so it can sit at the end of a FAE file or beside it as a separate file.

| Part | Contents |
|---|---|
| Header, 64 bytes | `DUST` · version 1 · function count · file count · size of the line data · size of the names · zeros. All 4-byte fields |
| Functions, 24 bytes each, sorted by `start` | `start` and `size` (offsets into the code) · `name` · `lines` (offset into the line data, all ones for none) · `file` (2 bytes) · `frame` (1 byte) · `saved` (1 byte) · 4 zero bytes |
| Files, 4 bytes each | the offset of a path in the names. **Paths are relative to the project's root, never absolute** |
| Line data | for each function, pairs of (code bytes advanced, lines advanced), as unsigned and signed LEB128. An advance of 0 code bytes means the next number is a new file index, for a body that was inlined from another file |
| Names | zero-terminated UTF-8 |

- `frame`: 0 the standard frame, 1 the start of a stack (stop here), 2 no frame (stop here, and say so).
- `saved`: which callee-saved registers the function stored, bit *i* for the slot at `frame − 8·(i + 1)`.

**Unwinding needs no table per instruction.** cyrius gives every function a frame pointer, on x86_64, aarch64 and riscv64
alike, except `#naked` functions and top-level code. On all three the caller's frame pointer is at `[frame]` and the return
address at `[frame + 8]`, so one rule walks every stack and `frame` only marks where it must stop. The few instructions
before the frame is set up and after it is taken down are recognised by their fixed bytes.

## What cyrius already has

| Needed | Where it is |
|---|---|
| Code and data on separate 2 MB pages | `_wx_active` / `_wx_data_vaddr`. 49 of 51 staged agnos programs have this shape; the other two are hand-built tests |
| The zeroed part kept out of the file | `EMITELF_USER` since 6.7.20: `memsz − filesz` becomes `zero_size`, the 4 KB tail included |
| Function names and offsets | `_emit_sym_dump` (`src/backend/common/runtime.cyr`), and again after `CYRIUS_DCE=1` moves the code |
| The same frame on every backend | `EFNPRO` in the x86, aarch64 and riscv64 `emit.cyr`: the caller's frame pointer at `[frame]`, the return address at `[frame + 8]` |
| Token to file and line | `GTLINE` / `FM_FILEID`. What is missing is the step from a token's line to the code offset it produced |

Two things differ from the ELF file:

- **The code starts at the entry of the program, not at an ELF header.** In ELF the header and its table are the first 176 bytes
  at `0x400000`. In FAE `0x400000` is the first code byte, so the text offset is 0 for the fixups.
- **`data_addr` is written, not derived.** It must be the address the fixups were patched against (`_wx_dbase_frozen`), which
  need not be the first free 2 MB page once dead code has been removed.

## Acceptance

1. **The same program both ways gives the same behaviour**, and `load` in the script below accepts the file and returns the entry,
   the code, `data_addr` and the data that the writer meant.
2. **The same source gives the same bytes.** No time, no host name, no absolute path anywhere, DUST included.
3. **Building with DUST and without it changes only** `dust_size`, `dust_hash` and the end of the file.
4. **Every function in DUST is found** by looking up its first and its last byte. `CYRIUS_DCE=1` builds included: no entry for a
   function that was removed, none at an old offset.
5. **A program too large for the format is refused by name**: over 4 GB in a size field, a name over 31 bytes, a version over 15.
6. ELF output for every target is byte-identical to the release before.

## What was measured

The 49 two-segment programs in agnos's `build/rootfs/bin` were repacked as FAE by the script below. All 49 load to the same
memory image as their ELF file, byte for byte. Each file is 3.7 KB larger than its ELF, most of it the 4 KB head. 20 altered
fields and 2 truncated files were each refused by the rule meant for it.

Size of the function table and the names, from `CYRIUS_SYMS` (6.7.24, `--agnos`, no dead-code removal):

| Program | File | Functions | Table and names | Share |
|---|--:|--:|--:|--:|
| kriya | 1,334,624 | 2,636 | 99,645 | 7.5 % |
| cyim | 1,173,984 | 2,371 | 94,628 | 8.1 % |
| aethersafha | 3,208,648 | 9,988 | 423,689 | 13.2 % |

**Line data is not measured**, since nothing records it yet. When this was filed no kernel had loaded a FAE file; agnos's boot of a
prototype's files, and of the shipped writer's, later the same day, is in § *cyrius's answers*.

## Questions for the open

1. **The flag's name**, and whether it is a build flag, a manifest key or both. ([Build profiles](../issues/2026-10-08-manifest-build-profiles-and-target-unread.md)
   is open and touches the same place.)
2. **Is DUST on by default for FAE?** agnos's proposal: yes. It is never loaded, and it can be cut off without breaking a signature.
3. **`saved`:** does frame-trim leave each register in its own slot, or close the gaps? If it closes them, `saved` needs another rule.
4. **If the optimizer ever drops the frame pointer**, `frame` = 2 stops an unwind there. A table of stack offsets would then be
   DUST version 2. Is that planned?

## cyrius's answers (2026-12-28, for 6.8.6)

6.8.6 takes items 1 – 3. The layout can be met as it stands and nothing in it is changed. A prototype wrote the test corpus as
FAE, with and without dead code, and the script below accepted every file. agnos accepted the eight points below as written and
booted files of that prototype on its 1.59.0 kernel the same day (QEMU, not hardware): its loader test, 31 of 31 at one and at four
processors, and a crash whose address DUST resolved to the faulting method. Its three additions are in points 1 and 2.

**The shipped writer, booted (2026-12-28).** agnos repeated it with files of 6.8.6's release candidate, on the kernel that it released as 1.59.0, under
QEMU at one and at four processors: the loader test 31 of 31, agnsh up to its prompt, ten commands with the output and exit code of their
ELFs, and a crash resolved to `P.poke + 51 in src/crash.cyr`. The loader refused nothing that the writer wrote, and refused each damaged copy
with the right code. Its own reader took 8 files with 4,543 entries of DUST. Not covered: hardware, a program of the writer's with more than 2 MB
of code, signatures. ELF stays the default until a kernel that loads FAE has run on hardware (*What is asked*, item 1).

**The four questions**

1. One switch in three places: `fae = true` under `[build]`, `CYRIUS_FAE=1`, and `cyrius build --agnos --fae` (`--no-fae` turns it
   off). The key says nothing to a build for another system; the argument is refused there by name, and so is the variable, which
   `--no-fae`, `--win`, `--target=js` and a bare-metal target pass over (as shipped). ELF stays the
   default for `--agnos`. The compiler makes the hashes before it writes the first byte, so no file without them is ever left.
2. Yes: DUST is written by default. `CYRIUS_DUST=0` leaves it out.
3. Each register keeps its own slot after the frame trim, so version 1's rule describes `saved`.
4. Not planned. A pass that wants to drop the frame pointer asks agnos first.

**Eight points that the text leaves open, and what cyrius writes.** None changes a byte rule; a reader has to know them.

1. The earlier body of a function that is defined twice is in no entry. An address there can only be its first instruction, a jump,
   and the return address is at `[rsp]`. Entries never overlap, and there can be code that no entry covers: a reader stops there and
   says so.
2. A function can have several entries: closures and generic instances are compiled inside other functions. Its parts share one
   `name` offset, and a distance from the start counts from the first part. So does the check for a frame that is not up yet. Two
   different functions with one name have two strings and two offsets: the offset is what says "the same function", so equal names
   are never merged.
3. The code outside every function is named `<top level>`, with `frame` 1. A closure is named `<closure>`.
4. Bit *i* of `saved` on x86_64 is rbx, r12, r13, r14, r15, in that order.
5. `file` has no value for "unknown", and cyrius needs none: such code counts as the entry file's.
6. The bytes of a frame that is already down are `C9` in front of `C3` (`leave; ret`), and `48 89 EC 5D` in front of `E9`
   (`mov rsp, rbp; pop rbp; jmp`, a tail call). At both, the return address is at `[rsp]` and rbp is the caller's frame. All four
   bytes have to be compared: a loop's jump can stand behind any single one. A function that ended in a tail call, and an
   `#inline` one, are not in a list of callers.
7. Look up the return address minus 1: a call can be the last instruction of its function.
8. DUST that was cut off leaves `dust_size` and `dust_hash` in the signed head. A file shorter than its head says is then right, as
   `load` takes it.

## Longer term: the kernel

The user, 2026-12-28: longer term the agnos kernel becomes a FAE file too, after the programs. **Nothing is asked for it here**, and
its layout is not specified. It will be a filing of its own. It is named now for one reason: `EMITELF64_KERNEL` writes the
kernel as a single segment that is writable and executable, and FAE needs code and data apart. Work that touches that writer
can keep the split in mind. It would help the ELF kernel as well.

## Not asked

FAE for shared or object files · FAE on any target but agnos ·
variable names and types in DUST · a debugger.

## The reference script

Independent of cyrius on purpose, so that it can check cyrius's output. `pack` repacks a two-segment agnos ELF. `load` applies
the kernel's rules and returns the memory image, or the name of the rule that refused the file. It does not check signatures,
padding or the inside of DUST. It is agnos's `scripts/tool/fae.py`, copied on 2026-12-28; the kernel's own loader agrees with it.

```python
#!/usr/bin/env python3
"""fae.py — pack an agnos ELF program as FAE, and check a FAE file (1.59.0).

FAE is AGNOS's own executable format; docs/development/proposals/2026-12-28-fae-executable-format.md is its design.
This is the host's independent copy of the rules in kernel/core/fae.cyr. It has no part in a build: the smoke packs its
programs with it, and it checks a file that cyrius or anything else has written.

    fae.py pack ELF FAE --name NAME --release VERSION [--dust FILE]
    fae.py check FAE [ELF]        exit 0 and a summary, or 1 and the rule that refused it; with ELF, the memory
                                  images must also be equal
"""
import argparse
import hashlib
import struct
import sys

BASE, PAGE, BIG, TOP, CAP, PART = 0x400000, 4096, 0x200000, 0x10000000, 0x1000000, 0x2000000
HEAD = '<4s11I'  # magic version head_len machine kind flags entry code data zero data_addr dust


def up(v, a):
    return (v + a - 1) // a * a


def sha(b):
    return hashlib.sha256(b).digest()


def segments(elf):
    entry, ph = struct.unpack_from('<QQ', elf, 24)
    n = struct.unpack_from('<H', elf, 56)[0]
    segs = [struct.unpack_from('<IIQQQQQQ', elf, ph + i * 56) for i in range(n)]
    segs = [s for s in segs if s[0] == 1]
    if elf[:4] != b'\x7fELF' or len(segs) != 2 or segs[0][1] != 5 or segs[1][1] != 6 or segs[0][3] != BASE:
        raise SystemExit('fae.py: not a two-segment agnos ELF (code at 0x400000, then data)')
    return entry, segs[0], segs[1]


def elf_image(elf):
    entry, c, d = segments(elf)
    return entry, elf[c[2]:c[2] + c[5]], d[3], elf[d[2]:d[2] + d[5]] + bytes(d[6] - d[5])


def build(code, data, zero, daddr, entry, name, release, machine=1, dust=b''):
    """A FAE file from its parts. `entry` is an offset into the code."""
    if len(name.encode()) > 31 or len(release.encode()) > 15:
        raise SystemExit('fae.py: a name has up to 31 bytes and a version up to 15')
    h = bytearray(PAGE)
    struct.pack_into(HEAD, h, 0, b'FAE\0', 1, 512, machine, 1, 0, entry,
                     len(code), len(data), zero, daddr, len(dust))
    h[64:160] = sha(code) + sha(data) + (sha(dust) if dust else bytes(32))
    h[160:192], h[192:208] = name.encode().ljust(32, b'\0'), release.encode().ljust(16, b'\0')
    f = bytes(h) + code
    f = f.ljust(up(len(f), PAGE), b'\0') + data
    return f.ljust(up(len(f), PAGE), b'\0') + dust if dust else f


def pack(elf, name, release, dust=b''):
    entry, c, d = segments(elf)
    code, data = elf[c[2]:c[2] + c[5]], elf[d[2]:d[2] + d[5]]
    return build(code, data, d[6] - d[5], d[3], entry - BASE, name, release, dust=dust)


def load(f, machine=1):
    """The memory image, or the name of the rule that refused the file."""
    if len(f) < PAGE:
        return 'short'
    magic, ver, hlen, mach, kind, flags, entry, cs, ds, zs, da, du = struct.unpack_from(HEAD, f, 0)
    if magic != b'FAE\0' or ver != 1 or hlen != 512:
        return 'format'
    if mach != machine or kind != 1:
        return 'machine'
    if flags or any(f[48:64]) or any(f[208:512]):
        return 'reserved'
    for text in (f[160:192], f[192:208]):
        if text[-1] or any(text[text.index(0):]):
            return 'text'
    if (du == 0) != (f[128:160] == bytes(32)):
        return 'dust'
    if entry >= cs:
        return 'entry'
    if da % BIG or da < BASE + cs or da + ds + zs > TOP:
        return 'address'
    at = up(PAGE + cs, PAGE)
    if at + ds > len(f):
        return 'short'
    if at + ds > CAP or ds + zs > PART:
        return 'large'
    code, data = f[PAGE:PAGE + cs], f[at:at + ds]
    if sha(code) != f[64:96]:
        return 'code hash'
    if sha(data) != f[96:128]:
        return 'data hash'
    return BASE + entry, code, da, data + bytes(zs)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    p = sub.add_parser('pack')
    p.add_argument('elf')
    p.add_argument('fae')
    p.add_argument('--name', required=True)
    p.add_argument('--release', required=True)
    p.add_argument('--dust')
    c = sub.add_parser('check')
    c.add_argument('fae')
    c.add_argument('elf', nargs='?')
    a = ap.parse_args()
    if a.cmd == 'pack':
        elf = open(a.elf, 'rb').read()
        f = pack(elf, a.name, a.release, dust=open(a.dust, 'rb').read() if a.dust else b'')
        if load(f) != elf_image(elf):
            raise SystemExit('fae.py: the packed file does not load to the ELF image: ' + str(load(f))[:40])
        open(a.fae, 'wb').write(f)
        return 0
    f = open(a.fae, 'rb').read()
    r = load(f)
    if isinstance(r, str):
        print(f'{a.fae}: refused ({r})')
        return 1
    if a.elf and r != elf_image(open(a.elf, 'rb').read()):
        print(f'{a.fae}: loads, but not to the image of {a.elf}')
        return 1
    name = f[160:192].split(b'\0')[0].decode('ascii', 'replace')
    rel = f[192:208].split(b'\0')[0].decode('ascii', 'replace')
    signed = struct.unpack_from('<I', f, 512)[0]
    print(f'{a.fae}: {name} {rel}, code {len(r[1])}, data+zero {len(r[3])}, entry {r[0]:#x}, signatures {signed}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
```
