# FAE and DUST, version 1

**FAE** (Formatted AGNOS Executable) is the program format of AGNOS. **DUST** (Debug and Unwind Symbol Table) is its
debug information. cyrius writes both, and the agnos kernel loads a FAE file from 1.59.0 on. The head has room for
signatures, but no tool writes one yet. agnos owns the format: a change to it starts there
([the proposal](development/proposals/2026-12-28-agnos-fae-executable-format-and-dust.md)).

```sh
cyrius build --agnos --fae src/main.cyr build/app      # or `[build] fae = true` in cyrius.cyml, or CYRIUS_FAE=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1 cycc < app.cyr > app   # without the CLI: no name, no version
```

An agnos program is an ELF unless you ask for FAE (`--no-fae` asks for the ELF over the key and the variable). gdb and
`readelf` read only the ELF.

All numbers are little-endian and unsigned. "Page" is 4,096 bytes.

## The file

| Part | Where in the file | In memory |
|---|---|---|
| Head, one page | 0 | not loaded |
| Code | 4,096 | read + execute, at `0x400000` |
| Data | the next page after the code | read + write, at `data_addr`, then `zero_size` zero bytes |
| DUST, or nothing | the next page after the data | never loaded |

The bytes between the parts are zero. The code is padded even when no data follows it; the file ends with its last part.
Where a part lies and what may be done with it is not written down: both follow from the sizes and from which part it
is.

## The head

| Offset | Size | Field | Rule | cyrius writes |
|--:|--:|---|---|---|
| 0 | 4 | `magic` | `FAE` and a zero | |
| 4 | 4 | `version` | 1 | |
| 8 | 4 | `head_len` | 512, the signed length | |
| 12 | 4 | `machine` | 1 x86_64, 2 aarch64, 3 riscv64 | 1 |
| 16 | 4 | `kind` | 1, a program | |
| 20 | 4 | `flags` | 0 | |
| 24 | 4 | `entry` | an offset into the code, below `code_size` | 0: the first code byte jumps to the top level |
| 28 | 4 | `code_size` | the end of the data in the file is at most 16 MB | a multiple of 8 |
| 32 | 4 | `data_size` | bytes in the file | the globals with a value and the strings, a multiple of 8 |
| 36 | 4 | `zero_size` | `data_size + zero_size` is at most 32 MB | the zero globals and 4 KB more, as in an ELF |
| 40 | 4 | `data_addr` | a multiple of 2 MB, at or after the end of the code; data and zeros end by `0x10000000` | the address in the code. It need not be the first free one: code that nothing uses is taken out after it is chosen |
| 44 | 4 | `dust_size` | 0 for none | |
| 48 | 16 | | 0 | |
| 64 | 32 | `code_hash` | SHA-256 of the code | |
| 96 | 32 | `data_hash` | SHA-256 of the `data_size` bytes | |
| 128 | 32 | `dust_hash` | SHA-256 of the DUST, 0 when there is none | |
| 160 | 32 | `name` | up to 31 bytes, then zeros | `[package] name` |
| 192 | 16 | `release` | up to 15 bytes, then zeros | `[package] version` |
| 208 | 304 | | 0 | |
| 512 | 3,584 | signatures | a count, 4 zero bytes, then the signatures | 0: none |

The CLI hands the compiler the name, the version and the entry's path in `CYRIUS_FAE_NAME`, `CYRIUS_FAE_RELEASE` and
`CYRIUS_FAE_ENTRY`; unset, `name` and `release` are empty. A name or a version that is too long, that holds a control
byte or that is not UTF-8 is an error and no file is written. So is a program over one of the limits, `--pie`,
`CYRIUS_WX=0`, and a source with `kernel;`, `shared;` or `object;`.

## DUST

| Part | Contents |
|---|---|
| Header, 64 bytes | `DUST` · version 1 · entries · files · bytes of line data · bytes of names (4 bytes each) · zeros |
| Entries, 24 bytes each, by `start` | `start`, `size`, `name`, `lines` (4 bytes each) · `file` (2) · `frame` (1) · `saved` (1) · 4 zero bytes |
| Files, 4 bytes each | the offset of a path in the names |
| Line data | none yet: `lines` is `0xFFFFFFFF` |
| Names | each ends in a zero, UTF-8 |

**To look up an address**: subtract `0x400000`, take the last entry whose `start` is not above it, and see that it lies
within `size`. Entries never overlap, and there can be code that no entry covers: a reader stops there and says so. In a
file from cyrius that is the earlier body of a fn that is defined twice. All that runs of it is its first instruction, a
jump to the last definition.

- **A fn can have several entries.** A closure and an instance of a generic are compiled inside the fn that first needs
  them, with a jump over them. The outer fn is then written as the parts around them. A distance from a fn's start is
  counted from its first part.
- **The `name` offset says "the same fn", the text does not.** The parts of one fn have one offset, and no other fn has
  it. Two closures have the same text, and so have the private `_helper` of two files: each has a string of its own.
- **Names** are the source's: `P.sum`, `idv<i32>`. Two are made: `<closure>`, and `<top level>` for the code outside
  every fn, which runs first. A fn that dead-code elimination took out has no entry.
- **Files** are paths from the project's root, as the include spells them, with `.` and `x/..` folded. A file found
  beside the entry has the entry's folder in front. An absolute path is its last part alone, so two files can have one
  name. A byte that is not UTF-8 is written as U+FFFD. The entry is `<source>` when the compiler was not told its path.
  The top level and the two fns that cycc makes itself (`__cyrius_no_mem_future`, `__cyrius_no_mem_closure`) count as
  the entry's.
- **`frame`**: 0 the standard frame · 1 a stack begins here, stop (the top level, and `_thr_entry` of
  `lib/thread_agnos.cyr`) · 2 no frame, stop and say so (a `#naked` fn).
- **`saved`**: bit *i* is set when the fn stored a register at `frame − 8·(i + 1)`. On x86_64 bit 0 is rbx, then r12,
  r13, r14, r15. They are always the first ones: 0, 1, 3, 7, 15 or 31.

**To walk a stack**: the caller's frame is at `[frame]` and the return address at `[frame + 8]`. Look up the return
address minus 1, for a call can be a fn's last instruction before another fn. Only the address of the fault needs care.
The first two rows count from the fn's **first** part: at the start of a later part the frame stands.

| The fault is | The return address is at | The caller's frame is |
|---|---|---|
| at the first byte of the fn (`push rbp`) | `[rsp]` | rbp |
| at its second instruction (`mov rbp, rsp`) | `[rsp + 8]` | `[rsp]` |
| at the `ret` (C3) right behind a `leave` (C9) | `[rsp]` | rbp |
| at the `jmp` (E9) right behind `mov rsp, rbp; pop rbp` (48 89 EC 5D), a tail call | `[rsp]` | rbp |
| in no entry: a call to a bad address, or the jump of an earlier body | `[rsp]`, if an entry holds it | rbp |
| anywhere else | `[rbp + 8]` | `[rbp]` |

Compare all four bytes in front of the `jmp`: a loop's jump back can stand behind any single byte, an instruction's
last.

A fn that ended in a tail call is not in the list, and neither is one that was inlined (`#inline`): they have no frame
then.

DUST can be cut off the end of a signed file: the head and its signature stay as they are. `CYRIUS_DUST=0` builds
without it.

## The second opinion

`tests/fixtures/fae/fae_ref.cyr` applies all of this to a file, written from this text and not from the writer
(`src/backend/fae/`). `tests/gates/platform/agnos_fae_file.sh` holds it equal to agnos's reference script, runs FAE
programs under a fake agnos kernel beside their ELFs, and walks the stacks of programs that fault.
