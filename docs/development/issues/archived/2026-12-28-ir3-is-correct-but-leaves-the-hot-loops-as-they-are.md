# `CYRIUS_IR=3` is correct and saves under 1 % of the instructions: re-review the IR, and make optimized builds release grade — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (the user's E5 and E6): `CYRIUS_IR=1` to `3` and their passes are gone, and `cyrius build --release` makes an optimized build
of another kind. Each function is read back from its own machine code as nodes and written again as a whole (src/common/fn_nodes.cyr,
src/backend/x86/fn_read.cyr and fn_write.cyr). cycc is such a build of itself. What came of each goal: *After 6.8.8*, below. What is left, the loop work,
cheaper calls and vector code, is roadmap.md § *The line after 6.8.1*, item 10. Gates frontend/release_switch.sh, codegen/fn_written.sh,
codegen/release_dce_corpus.sh, codegen/generated_programs.sh, codegen/loop_instruction_counts.sh. CHANGELOG [6.8.8].
Was: 🟡 **OPEN** — on 6.8.7 (2026-12-30) a cycc built with `CYRIUS_IR=3` writes the default's bytes, runs 0.9 % fewer instructions, and takes 51 % more to build. Measured whole on 6.8.5, 2026-12-28: four of four hot loops came out unchanged, and no wrong result was found (two since, repaired in 6.8.6: *Correctness*).
**Placement:** open by design — a feature / arc, not a bug: roadmap.md § *The line after 6.8.1*. What needs no IR came in 6.8.7 (*After 6.8.7*, below); the pass that rewrites whole functions is 6.8.8, a release of its own (the user, 2026-12-29); the loop work after it comes behind v6.9.x's compiler work, or in 7.x if a new seed brings 7.0.0 forward (the user, 2026-12-30).
**Asked by:** the user, 2026-12-28: "re-review IR and make improvements and attempt release grade performance".
**Discovered:** 2026-12-28 during vidya's comparison of Blood, Rust, Cyrius and C
**Severity:** Medium: the four programs take 2.6 to 10 times as long as `gcc -O2`'s; nothing is wrong or refused
**Affects:** cycc 6.8.5 – 6.8.7 on x86_64, the only architecture with the IR passes.

## Summary

The optimizer finds little to do, because what is slow is not something it can express. Its passes delete or patch bytes that are
already emitted (LASE, constant fold, DCE, dead stores). They cannot choose a shorter instruction for a division, keep an operand in
its register, or move work out of a loop. The first of them is most of the Collatz loop's time, and the first two need no IR.

The request: review what the IR is for, fix the cheap losses first, then decide what form of IR the loop work needs.

## Measurements

Time first: the median of 11 rounds, the programs taking turns on one fast core of a quiet Ryzen AI 9 HX PRO 370. `CYRIUS_DCE=1` in
every cyrius column. Two programs were timed under `CYRIUS_IR=3`; for the other two its instruction count is the default's.

| Program | default | `CYRIUS_IR=3` | gcc 16.2 `-O2` | rustc 1.100 `-O3` | default ÷ gcc |
|---|--:|--:|--:|--:|--:|
| prime sieve to 20 M | 81.6 ms | 84.1 ms | 31.1 ms | 32.1 ms | 2.6 |
| Collatz below 1 M | 463.5 ms | 452.8 ms | 71.9 ms | 82.3 ms | 6.4 |
| `fib(38)` | 121.4 ms | | 28.6 ms | 64.0 ms | 4.2 |
| 400 × 400 `f64` matrix product | 90.8 ms | | 9.3 ms | 9.3 ms | 9.8 |

Instructions in user mode, which do not depend on the machine's load:

| Program | default | `CYRIUS_IR=3` | gcc 16.2 `-O0` | gcc `-O2` | rustc 1.100 `-O3` |
|---|--:|--:|--:|--:|--:|
| prime sieve to 20 M | 1,342 M | 1,339 M | 621 M | 287 M | 293 M |
| Collatz below 1 M | 2,697 M | 2,697 M | 1,369 M | 714 M | 1,195 M |
| `fib(38)` | 2,214 M | 2,214 M | 2,024 M | 930 M | 1,241 M |
| 400 × 400 `f64` matrix product | 3,284 M | 3,284 M | 2,124 M | 263 M | 189 M |

Real programs:

| Program | default | `CYRIUS_IR=3` | Change |
|---|--:|--:|--:|
| cycc 6.8.5 compiling itself, by a cycc built each way | 1,996.6 M | 1,979.4 M | −0.9 % |
| vidya's benchmark, `tests/vidya.bcyr` | 1,893 M | 1,881 M | −0.6 % |
| size of vidya's 80 examples, summed | 3,138,528 B | 3,130,336 B | −0.3 % (2 smaller, 78 the same) |
| **cost:** instructions to compile cycc | 1,996.6 M | 3,205.7 M | **+61 %** |

On cycc the `ir:` line reads 7,744 LASE, 24 folds, 6,712 DCE and 18 DSE over 854,970 nodes.

**Correctness is good, and is the reason to build on it.** All 80 of vidya's Cyrius examples exit 0 under `CYRIUS_IR=3` with
`CYRIUS_DCE=1`. 78 print the same bytes as the default build; the other two print timestamps and timings, which differ between two
runs of one binary too. vidya's test suite passes 229 of 229, and the cycc built with it writes the default's bytes.

**It was not all correct.** 3,300 generated programs, compiled on 6.8.6's merged tree, found two defects that 6.8.5 has too. Seven
of the programs were wrong under `CYRIUS_IR=3`: six died with SIGSEGV, one printed a wrong value, and the compiler said nothing.

- The store of the callee of `callptr` or `fncallN` was deleted as a dead store when its slot was used again
  (`ir_dead_store_capped`). Six of the seven.
- A jump whose target lies between two removed runs of NOPs landed inside an instruction (`_wp_shift`).

Both are repaired in 6.8.6; axes 9 and 10 of `tests/gates/ir-opt/ir3_substrate_correctness.sh` hold them. No source of this
repository has either shape, so a corpus without a difference is not enough for "release grade": generated programs belong in its
list below.

## After 6.8.7

6.8.7 did step 1 of the *Proposed fix*, at emit and with no IR, for x86_64, aarch64 and riscv64. Items 1, 2 and 3 of *Where the instructions went* are done, and
of item 4 the constant end of a range `for`. The same four programs on the same machine, the default build, the median of 11 rounds in turns on one fast core:

| Program | 6.8.6 | 6.8.7 | gcc 16.2 `-O2` | 6.8.7 ÷ gcc | instructions, 6.8.6 → 6.8.7 |
|---|--:|--:|--:|--:|--:|
| prime sieve to 20 M | 76.2 ms | 49.7 ms | 31.0 ms | 1.6 | 1,342 M → 835 M |
| Collatz below 1 M | 452.0 ms | 159.4 ms | 71.5 ms | 2.2 | 2,697 M → 2,121 M |
| `fib(38)` | 119.2 ms | 111.6 ms | 28.1 ms | 4.0 | 2,214 M → 1,961 M |
| 400 × 400 `f64` matrix product | 89.7 ms | 36.0 ms | 9.0 ms | 4.0 | 3,284 M → 1,484 M |

Of the list under *What "release grade" could mean*, these are met without `CYRIUS_IR`: the sieve, the matrix product at under half of its time, the
self-compile at 20 % less, the generated programs (`programs/dev/oracle.cyr`, `tests/gates/ir-opt/generated_programs.sh`) and the rows in `benches/`
(`benches/loops.cyr`). Collatz is at 2.2 times and `fib` at 4.0.

**The pass that became 6.8.8's, tried on 6.8.7** (2026-12-30: the prototype, five hunks placed by hand). It reproduces itself, and none of 15,200 generated programs was wrong.

| | 6.8.7 | with the pass |
|---|--:|--:|
| cycc compiles its own source | 290 ms, 4,475 M instructions | 245 ms, 3,165 M (271 ms when it also optimizes what it compiles) |
| cycc, bytes | 2,705,496 | 2,165,056 |
| sieve, Collatz, `fib(38)`, matrix product | 44, 159, 113, 36 ms | 42, 152, 111, 36 ms |

So the loops have most of their gain already. What the pass adds is about 15 % on ordinary code, a fifth less code, and the form that loop work needs. Two things
stood before it could ship, and 6.8.8 did both: a key that a function wipes, or that its caller burns, could stay in dead stack (sigil's `ghash_clmul` saw one
word), and a direct call of a `#naked` function has to keep its last argument in rax.

**What the emitters still leave**, found by 6.8.7's work. 6.8.8 did the first, the second, the fourth and the fifth; the third, a base and an
index that are both in registers, is an optimized build's alone:
- a store through a sum, `p.f = v`, makes its address first: 6 to 8 instructions where 2 would do, the largest loss left in code with structs;
- an argument that needs rcx sends those before it to the stack; an indirect call and a system call fold no argument;
- a base and an index that are both in registers are added before the load, for only the register picker knows them;
- `x == -1` loads a 64-bit constant; `0 - 5` and `70000 * 3` are worked out at run time;
- aarch64 and riscv64: a nested expression, `a - (b - i)`, and every argument but the last still go over the stack.

## After 6.8.8

The optimized build, on the same machine. Cycles on one fast core, in millions: the median over eight places of the program in memory of the least of four
rounds (2026-12-31, beside other work; the figures of the release are CHANGELOG [6.8.8]'s). Instructions: `measure.sh`.

| Program | 6.8.7 | 6.8.8, plain | 6.8.8, `--release` | `--release` ÷ gcc 16.2 `-O2` | instructions, 6.8.7 → `--release` |
|---|--:|--:|--:|--:|--:|
| prime sieve to 20 M | 234 | 222 | 205 | 1.23 | 835 M → 298 M |
| Collatz below 1 M | 799 | 809 | 718 | 1.97 | 2,121 M → 1,280 M |
| `fib(38)` | 579 | 584 | 577 | 1.0 where gcc inlines nothing | 1,961 M → 1,708 M |
| 400 × 400 `f64` matrix product | 189 | 174 | 109 | 2.75 | 1,484 M → 775 M |

The goals under *What "release grade" could mean*, one by one:

- The sieve and Collatz are under twice `gcc -O2`'s, and the matrix product took under half of 6.8.5's time already with 6.8.7. **`fib` is not**: gcc puts calls of
  `fib` into `fib`, and takes a quarter of the time so. Small functions in place are in roadmap item 10.
- cycc, built so, compiles the same source in 24 % less time than 6.8.7's, and in 41 % fewer instructions.
- Such a build takes 10 % more instructions to compile.
- The corpus, 1,060 files, ends as in the plain build with no expected failure; the compiler reproduces itself and is derived from the seed; vidya's 80
  examples print what they print in the plain build, but for two that print times.
- More than 60,000 generated programs give what their model says, or what the plain build gives.
- `benches/loops.cyr` has the loops, and `tests/data/loop_instructions.txt` a row for each, plain and optimized.
- It has a name, `--release`. It is asked for: the default build stays as it is.

**What was tried and left**, with the measurement: a copy into a local, where the value could be made in the local's own register at
once (the compiler gains 0.1 %); a constant that no instruction can hold, taken out of its register (a loop over strings grew by 15 %). Not tried, for it is not
allowed: a load moved past another load or a store, for a loop may wait for a word that another thread writes.

## Reproduction

[`../repros/2026-12-28-ir3-leaves-hot-loops/`](../repros/2026-12-28-ir3-leaves-hot-loops/) holds the four programs in Cyrius and C, two
of them again with the loop rewritten by hand, and `measure.sh`, which prints the table of instructions without the Rust column (since 6.8.8 its second column is the optimized build):

```sh
cd <a project with alloc, fmt, io, string and syscalls in lib/> && sh <docs/development/issues>/repros/2026-12-28-ir3-leaves-hot-loops/measure.sh
```

## Where the instructions went (6.8.5)

**1. Division and remainder by a constant power of two are an `idiv`.** `x % 2` and `x / 2` in the Collatz loop, the same bytes in
both modes:

```
mov %r15,%rax ; mov $0x2,%ecx ; cqto ; idiv %rcx ; mov %rdx,%rax ; test %rax,%rax
```

Written by hand as `(x & 1) == 0` and `(x + (x >> 63)) >>> 1`, which is right for negative x too (`collatz_shift.cyr`), the program
takes **164.9 ms instead of 463.5 ms (−64 %)**, for 5 % fewer instructions: an `idiv` is one slow instruction. `*` had this
already (`_TRY_MUL_BY_POW2`).

**2. Operands that are already in registers go through the stack.** `s[j] = 0; j += i;` with s, i and j in rbx, r12 and r13:

```
mov %r13,%rax ; push %rax ; mov %rbx,%rax ; pop %rcx ; add %rcx,%rax ; push %rax ; xor %eax,%eax ; pop %rcx ; mov %al,(%rcx)
mov %r13,%rax ; push %rax ; mov %r12,%rax ; pop %rcx ; add %rcx,%rax ; mov %rax,%r13
```

gcc `-O1` needs one instruction for each line. In vidya's benchmark binary (29,424 instructions in the code segment, disassembled
linearly) 11.8 % are `push %rax`, and 844 places are exactly push, one load, pop. When the right operand is one load of a local, a
global or a constant, it can be loaded into rcx, or be the instruction's own operand, and the push and the pop are not needed.

**3. An index is scaled with `imul`.** `a[i]` on a `*f64` is `mov $0x8,%eax ; imul %rcx`, where a shift or a scaled address does it.

**4. Nothing leaves a loop.** `c[i * N + j] += x * b[k * N + j]` computes `i * N` and `k * N` on every pass. Naming the two rows
before the loop (`matmul_hoisted.cyr`) removes 19 % of the instructions **and saves no time to speak of** (90.8 → 90.1 ms), so this
item alone is not worth much here: the loop waits for something else, and the store and reload of j and of its bound through the
stack are the first thing to look at. That was not measured. The bound of a `for j in 0..N` is stored to a stack slot
and read back on every pass, though N is a `const`.

**5. A loop is entered and left at its top,** so each pass runs a compare, a jump and a jump back, where a test at the bottom needs
one jump.

## Root cause (if known)

Read in `src/common/ir.cyr` (6.8.5, and the same at 6.8.7; 6.8.8 took the file out), not tried in the compiler:

- The IR is recorded beside the x86 bytes (mode 1). Its header says mode 2, record and then emit, has no lowering path: the pair of
  fns for it was never wired up and was deleted at 6.5.50. So a pass can only make a byte span shorter in place.
- `ir_liveness_cfg` computes liveness over blocks. The archived
  [2026-07-02 issue](2026-07-02-ir-regalloc-rewrite-needs-reemit.md) recorded at 6.5.54 that nothing reads it. That still
  holds: `IR_LIVEIN` and `IR_LIVEOUT` are read by the fixpoint that computes them and by `ir_count_exit_bbs`, a counter.

## Proposed fix

In this order, each step with its own before and after:

1. **At emit, no IR.** Items 1, 2 and 3. They would help the default build, and the compiler itself. The `/` and `%` arms are in the
   shared parser, so item 1 reaches aarch64 too, where `EIDIV` is an `sdiv` whatever the divisor. What it saves there is not measured.
2. **The review.** Decide what the IR should be: whether it gets a lowering path, so that a pass can replace, reorder and move
   instructions. [roadmap_6.md](../../roadmap_6.md) § *The pass over whole functions and integer register allocation for aarch64 and riscv64* (v6.9.x)
   already asks whether the passes get a form that is not x86 bytes. It is the same decision, so take them together.
3. **On that form:** loop-invariant code, items 4 and 5, then the register picker over it.
4. **The compile time.** +61 % is too much for a mode that people should ship with.

## What "release grade" could mean

For the user to set. A proposal to start from, on x86_64:

- [ ] The sieve, Collatz and `fib` take at most twice `gcc -O2`'s time. The matrix product, which gcc vectorizes, takes at most half
      of today's.
- [ ] A cycc built with it compiles itself in at least 15 % less time than a default cycc does today.
- [ ] Building with it costs at most 15 % more instructions than a default build.
- [ ] `ir3_dce_corpus.sh` stays empty of expected failures, the self-host fixpoint holds, and vidya's 80 examples and its test suite
      give the default's results.
- [ ] Some thousands of generated programs give the default build's results.
- [ ] Rows for these programs in `benches/`, so that a later release cannot lose it unseen.
- [ ] The docs stop calling it opt-in and not release grade, and it has a name to build with (`--release`, or the default build).

## Consumer-side workaround (if any)

None is needed since 6.8.7. Before it, in a hot loop: `(x & 1) == 0` for `x % 2 == 0`, and `>>` for `/` by a power of two when the value is
never negative.
