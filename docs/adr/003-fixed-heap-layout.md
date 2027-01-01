# ADR-003: Fixed Heap Layout over Dynamic Allocation

**Status**: Accepted. Amended since 6.2.0: the tables that a large program fills grow (below)
**Date**: 2026-03-28
**Context**: The compiler needs storage for tokens, names, variables, functions, and code.

## Decision

Use fixed-offset heap arrays allocated via a single `brk` syscall. No malloc, no free, no dynamic
resizing within a compilation run.

## Rationale

- **Determinism**: Same input always produces same memory layout
- **No allocator needed**: The compiler itself has no alloc library dependency
- **Speed**: Direct offset calculation, no pointer chasing
- **Auditability**: Every buffer has a known address documented in the HEAP MAP

## What changed since

*Read against the tree on 2027-01-01, 6.8.9. The releases are in the [CHANGELOG](../../CHANGELOG.md).*

A fixed table is a limit on the program that can be compiled, and raising one limit after another was no answer (the
fixup table went from 16K to 1M entries in the 5.x releases). So the compiler has an allocator since 6.0.6
(`lib/alloc.cyr` and `lib/vec.cyr`), and what a large program fills grows. Most of these tables begin at their old
offset and move out of the fixed region when they are full:

| Since | What grows | From | To at most |
|---|---|---|---|
| 6.2.0 | the fixup table | 1,048,576 entries | 64M entries |
| 6.2.0 | the 17 tables of functions and their two hashes | 2,048 functions | 131,072 |
| 6.2.0 | the code buffer: outside the region from the start since 6.4.49 | 8 MiB | 64 MiB |
| 6.3.0 | the tables of variables | 8,192 | 1,048,576 |
| 6.6.9 | the globals that are initialized at the start | 4,096 | memory |
| 6.6.20, 6.7.14 | what the dead-code pass records | 49,152 jumps, 4,096 gaps, 4,096 jump tables | memory |
| 6.7.14 | the tables of the intermediate representation: one allocation, made only with `CYRIUS_IR`. 6.8.8 took that switch out, and the tables with it | | memory |
| 6.7.19 | the `#derive` registrations | 512 types | memory |
| 6.7.22 | the map from lines to files | 1,024 entries | memory |
| 6.8.9 | the float literals (their table grew since 6.7.23, for consts, and a question stopped the literals at the first size), the names of the files taken in | 16,384 and 256 | memory |

Since 6.8.9 a buffer whose size is known late, or that is outgrown, is a mapping of its own beside the region
(`src/common/util.cyr`, `_mem_block`), and goes back to the system when it is outgrown:

| What | When it is mapped | How large |
|---|---|---|
| the entry file's text | while it is read | as large as it is, 64 MiB at most; given back when the first pass has read it |
| what the second pass of the preprocessor reads | for each walk | the program's text |
| a program's text that is over 65 MiB on its way | when it outgrows `preprocess_out` | until it is small enough, or refused |
| the tokens' values and places, two words each | before the lexer begins, then by half as much again | 33,554,432 tokens at most |
| the output | when the writer knows the file's size | the file's size, 1 GiB at most |

So a compile asks the system for about 508 MiB at its start: the region and the allocator's first 256 MiB. Through 6.8.8 it
asked for 1,810 MiB, of which 1 GiB was for the output. Linux counts a page when it is written; Windows counts what is asked
for. The bytecode compiler has a fixed code buffer of 4 MiB and a fixup table of its own.

⚠ **Nobody may hold an address into such a block over a call that can move it.** Each has one function that gives the
address, and the code takes it from there again: `_output_open`, `_ppo_room`, and for a token the accessors (`TOKTYP`,
`TOKVAL`, `GTLINE`). `tests/gates/memory/blocks_of_their_own.sh` builds a compiler whose blocks end at a page that is not
there, and in which an outgrown one is gone.

The rationale holds for the rest. And the tables that grow stay deterministic: what is allocated, and when, follows from
the input alone, so the compiler still reproduces itself byte for byte.

## Layout (a summary, at 6.8.9)

The `HEAP MAP` comment in `src/main.cyr` is the authority. `tests/gates/memory/heapmap.sh` holds it to the code: no two
regions overlap, and every offset that the code uses is in the map (110 regions). ⚠ Before you touch an offset, read the
map and not this table.

The region is `S + 0xF600000`, 246 MiB of address space that is used as it is touched. It comes from `brk` on Linux and
from one anonymous mapping on macOS, Windows and AGNOS.

```
0x060000  what the dead-code pass records  640 KB   the first entries, then it grows (0x000000-0x060000 is free)
0x110000  fn hashes        32 KB    fn_name_hash + fn_start_hash, until the function tables grow
0x11A000  var tables      192 KB    var_noffs / var_sizes / var_types, until they grow
0x14A000  (free)          256 KB
0x18C100  compiler state ~568 KB    scalars, loop / patch / use-alias / pp tables, gvar side tables, #derive field
                                     scratch (0x1FC000-0x200800)
0x218000  (free)            5 MB
0x71A000  file map, gvar_toks       lines to files, file names, the first 4,096 globals to initialize (0x729000)
0x93A000  fn tables       ~1 MB     until they grow
0x107B000 fixup_tbl        16 MB    until it grows (the bytecode compiler's is at 0x150B000)
0x2080000 fn_nodes        ~29 MB    what the pass over whole functions reads a function into (6.8.8, x86_64)
0x457C000 lexid heads     ~130 KB   the identifiers' chains (their entries are at 0xF400000)
0x459D000 (free)           24 MB
0x5D9D000 local tables    512 KB    4 tables for the slots of one function
0x7400000 preprocess_out   65 MB    the program with every file taken in: 64 MiB, and 1 MiB behind it
0xB510000 tok_types        32 MB    a byte for each of 33,554,432 tokens
0xD520000 str_data          8 MB    the bytes of string literals
0xDD30000 struct and enum tables    names, field counts, variant counts: 4,096 entries each
0xDD58000 struct field pools 512 KB field types and names, packed: 32,768 entries each
0xEC00000 tok_names         8 MB    identifiers
0xF400000 lexid_entries     2 MB    262,144 entries
0xF600000 the end
```

### Preprocessing scratch

The preprocessor (`#derive`, includes, `#ifdef`) runs before the source is split into tokens and keeps its state in the
band of the compiler's state:

```
0x190400   the include file name, the expansion's output position, the #ifdef flags, the macro tables
0x197008   derive_op, field_count, cumul_off   (8 bytes each)
0x197F00   include count                        read by the drivers too
0x197F10   #ifdef state                         one byte for each level, 64 levels
0x1FC000   #derive field-name pointers          2 KB, 256 fields a struct
0x1FC800   #derive variant-name pointers        2 KB
0x1FE000   #derive field-type pointers          2 KB
0x200000   #derive field offsets                2 KB, ends at 0x200800
```

⚠ This band is full to the last gap. The registrations of `#derive` types are allocated and not here: an attempt to give
them a fixed place overwrote the globals' table.

## Consequences

- Fixed limits remain: 64 MiB of source after its includes, 33,554,432 tokens, 8 MB of identifiers, 8 MB of string
  literals, 2,047 structs, 16,384 stack slots in a function. Each has one name (`src/common/util.cyr`), which the table, the
  question and the meter read. `cyrius capacity` shows how much of each a program uses, and a compile warns at 85 %. The
  guide has the list ([Build Tool & Dependencies](../guides/cyrius-guide.md#build-tool--dependencies))
- Buffer overflow bugs are silent corruption — always add bounds checks
- Relocating buffers requires two-step bootstrap ([ADR-005](005-two-step-bootstrap.md))
- Adjacent buffers with no guard bytes are time bombs (tok_names overflow, v0.9.2)
- Heap consolidation (v2.1) saved 2MB by compacting scattered regions
