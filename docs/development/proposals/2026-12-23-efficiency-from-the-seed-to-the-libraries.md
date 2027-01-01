# Efficiency from the seed to the libraries: what was measured on 2026-12-23, and the bites it names

**Filed:** 2026-12-23, from the review of the language the user asked for while 6.8.1 closed.
**Status:** 🟡 **PARTLY SHIPPED**: the `#inline` bite in 6.8.2 (47 fns, −14.6 % instructions for one source), dead-code elimination as the default build
in 6.8.6, and the first speed work of the library in 6.8.5. Open: one reader of an expression's type, the two single fns, and what
aarch64 and riscv64 lack. The figures are those of 2026-12-23; at 6.8.7 a self-compile takes 294 ms and the compilers are smaller
([roadmap_6.md](../roadmap_6.md) § *The pass over whole functions and integer register allocation for aarch64 and riscv64*).
**Placement:** [roadmap.md](../roadmap.md) § *The line after 6.8.1*: the rest with the arcs named in each row. Never 7.x.
**Decision (the user, 2026-12-23):** "yeah if we can make the language more efficient from seed to libs I'm for it, so
long as we are taking the proper approaches". Read here as: each bite shows a measured before and after, and passes
the proof the project already demands (the seed derivation, the fixpoint, the corpus on real hardware).
**Affects:** per row below. Nothing here changes what a program means, but for the few programs that rest on something they do not
name, which a default build without dead code changes (below).
**Measured on:** anshan, the fast cores (`taskset -c 0-3,12-15`), load 3 – 5, a read-only export of `l681-int` at
`7fed2e305` (6.8.1 before its tag) unless a row says otherwise. `perf` 7.4: `perf stat -r 5`, `perf record -e cycles:u
-F 25000` over three runs (29,768 samples, mapped to fns through the compiler's own `CYRIUS_SYMS` dump), and
`perf stat -e mem:<addr>:x` for exact call counts.

## Summary

| Where | Today | The bite | What proves it |
|---|---|---|---|
| the seed chain | 1.6 s end to end: the seed assembles cybs in 16 ms, cybs builds gen1 in 571 ms, gen1 builds gen2 in 565 ms, gen2 builds gen3 in 394 ms | none worth taking | — |
| the compiler's time | 349 ms a self-compile; 6,028 M instructions for the driver's 152,676 lines, about 39,500 a line | `#inline` on the one-line accessors | ✅ 6.8.2 |
| … token re-reading | 939,930 tokens added; `TOKTYP` called 28,525,408 times and `PEEKT` 7,733,696 times: 38.6 type reads a token | one reader of an expression's type | [the value-record proposal](2026-12-23-one-value-record-and-one-type-reader-for-expressions.md), its A0 gate |
| … single fns | `_pp_code_end` 3.4 % and `FNV1A_NOFF` 3.1 % of cycles | one look each: the preprocessor's per-line code end, and a name's hash kept with the name | a bench row before and after; output byte-identical |
| the compiler's size | 2,715,280 B for x86, 4,957,648 B for riscv64 (6.8.1's run log); 3,013,752 B native aarch64 at 6.8.0 | aarch64 and riscv64 have no integer register allocation and no IR passes | NOT measured here: it needs bench rows on pi and rv |
| what a program carries | dead-code elimination was opt-in | the default build eliminates | ✅ 6.8.6; below |
| the libraries | S3 of [the stdlib review](../stdlib-review.md) is the planned pass; its first part is done (6.8.5) | the rest: 6.8.11 | interleaved A/B, min of five, load stated |

## Where a self-compile's time goes

By file, of 29,768 samples: `src/frontend/parse/` 44.6 %, the token accessors (`src/backend/common/tokens.cyr`) 15.4 %,
`src/common/` (util, ir) 13.0 %, the preprocessor 11.0 %, the lexer 8.6 %, the x86 backend 6.6 %, `lib/` 0.7 %.

The fns above 1 %: `TOKTYP` 8.77, `PEEKT` 4.82, `_pp_code_end` 3.38, `FNV1A_NOFF` 3.07, `LEXID` 2.99, `PP_IFDEF_PASS`
2.36, `GTI` 2.09, `L64` 1.84, `_lex_eol` 1.79, `LEX` 1.74, `_pp_copy` 1.63, `_fn_lase` 1.35, `EB` 1.17,
`_dce_x86_prop` 1.04. One-line accessor fns (`TOKTYP`, `PEEKT`, `GTI`, `L64`, `GCP`, `PEEKV`, `GTCNT`, `S64`, `STI`)
hold 20.4 % in all. The x86 per-fn passes (`_fn_lase`, `DSE_PASS`, `_ra_patch_pass`, `_ra_scan_refs`, `_nop_shift_at`,
`_fn_ra_pick`, `DECODE_LEN`, `_dce_x86_prop`) hold 7.4 %.

Hardware counters for one self-compile: 1,786 M cycles, 6,028 M instructions, 825 M branches, 0.9 % mispredicted.

## Dead-code elimination as the default build

Until 6.8.5 elimination was asked for: `--dce`, `[build] dce = true` or `CYRIUS_DCE=1`, and a default build wrote every fn
of every file it included. Since 6.8.6 it is the default of the CLI.

| Program (6.8.0, x86_64 Linux) | Default | With `--dce` |
|---|--:|--:|
| a 15-line coroutine program including `lib/alloc.cyr`, `lib/fnptr.cyr`, `lib/async.cyr` | 149,608 B (704 unreachable fns, 129,440 B) | 21,080 B |
| `programs/cyrfmt.cyr` | 237,256 B | 43,648 B |
| the compiler itself (`l681-int`) | 2,715,280 B | 2,702,648 B, and 5.5 % slower to build (350 → 369 ms) |

**Decided** (the user, 2026-12-27): "default build will be DCE after we include Windows and Intel macOS targets
capabilities". Done in 6.8.6, with `dce = false` to turn it off. It changes what a default build writes and what its symbol dump
lists, and what a few programs compute that rest on something they do not name (the guide's *Dead code* lists them). Every
installer and archive builds the CLI this way since 6.8.6.

## What was not measured

- What register allocation and the IR passes would give on aarch64 and riscv64.
- The libraries: no bench row was run here.
