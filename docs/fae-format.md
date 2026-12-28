# FAE and DUST, version 1

**FAE** (Formatted AGNOS Executable) is the program format of AGNOS. **DUST** (Debug and Unwind Symbol Table) is its
debug information. cyrius writes both, the agnos kernel loads a FAE file, sigil signs it. agnos owns the format: a
change to it starts there ([the proposal](development/proposals/2026-12-28-agnos-fae-executable-format-and-dust.md)).

```sh
cyrius build --agnos --fae src/main.cyr build/app      # or `[build] fae = true` in cyrius.cyml, or CYRIUS_FAE=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1 cycc < app.cyr > app   # without the CLI: no name, no version
```

An agnos program is an ELF unless you ask for FAE. gdb and `readelf` read only the ELF.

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
| 40 | 4 | `data_addr` | a multiple of 2 MB, at or after the end of the code; data and zeros end by `0x10000000` | the address in the code. With `CYRIUS_DCE=1` it need not be the first free one |
| 44 | 4 | `dust_size` | 0 for none | |
| 48 | 16 | | 0 | |
| 64 | 32 | `code_hash` | SHA-256 of the code | |
| 96 | 32 | `data_hash` | SHA-256 of the `data_size` bytes | |
| 128 | 32 | `dust_hash` | SHA-256 of the DUST, 0 when there is none | |
| 160 | 32 | `name` | up to 31 bytes, then zeros | `[package] name` |
| 192 | 16 | `release` | up to 15 bytes, then zeros | `[package] version` |
| 208 | 304 | | 0 | |
| 512 | 3,584 | signatures | a count, 4 zero bytes, then the signatures | 0: none |

The CLI hands the compiler the name and the version in `CYRIUS_FAE_NAME` and `CYRIUS_FAE_RELEASE`; unset, they are
empty. A name or a version that is too long, that holds a control byte or that is not UTF-8 is an error and no file is
written. So is a program over one of the limits, `--pie`, `CYRIUS_WX=0`, and a source with `kernel;`, `shared;` or
`object;`.

## The second opinion

`tests/fixtures/fae/fae_ref.cyr` applies all of this to a file, written from this text and not from the writer
(`src/backend/fae/`). `tests/gates/platform/agnos_fae_file.sh` holds it equal to agnos's reference script and runs FAE
programs under a fake agnos kernel beside their ELFs.
