# The compiler written in full cyrius: a stage-1 rung between cybs and `src/`

**Filed:** 2026-12-23, from the review of the language the user asked for while 6.8.1 closed.
**Status:** 🟡 **PROPOSED — scoped, not started.** B0 and the rung were each tried on a scratch copy.
**Placement:** [roadmap.md](../roadmap.md) § *The line after 6.8.1*: B0 at item 1 (6.8.2, the user, 2026-12-23; it needs no rung), B1 at
item 7 (v6.9.x, the user, 2026-12-27), ahead of [the value-record arc](2026-12-23-one-value-record-and-one-type-reader-for-expressions.md), which is
its first user. Never 7.x.
**Decision (the user, 2026-12-23):** "yes - full cyrius - second rung if benifetial".
**Affects:** `bootstrap/` (a new `stage1/`, `SHA256SUMS`, `bootstrap.sh`), `scripts/seed-derive-cycc.sh`,
`scripts/release-gate.sh` step 2, `scripts/install.sh`'s from-source path, the trust-root CI job, the trust story in
`docs/architecture/cyrius.md` and an ADR. The seed (`bootstrap/asm`) and `bootstrap/cybs.cyr` do not change. The chain
line in `CLAUDE.md` is the user's to change.
**Measured on:** a read-only export of `l681-int` at `7fed2e305` (6.8.1 before its tag), on anshan, 2026-12-23, in
scratch copies that were not kept; `~/.cache/c6/plan_6x/probes/README.md` says how each was made.

## Summary

`src/` is written in what cybs compiles, because cybs compiles it: no field access (so no struct), no `const`, no
unary minus, no `x[i]`, no `loop`, no if-expression. The compiler's 151,853 lines declare no `struct`, `union`,
`impl`, `trait`, `const` or generic fn. Two routes lead out. A larger cybs cannot reach the whole language. A frozen
copy of today's compiler, compiled by cybs and used once to compile `src/`, can, with the seed and cybs untouched. It
was tried on a scratch copy and holds.

## The chain today (measured)

| Step | Time | Output |
|---|--:|--:|
| the seed (29,024 B) assembles `bootstrap/cybs.cyr` | 16 ms | cybs, 23,551 B |
| cybs compiles `bootstrap/asm.cyr` (the closure) | 3 ms | equal to the seed |
| cybs compiles `src/main.cyr` | 571 ms | gen1, 4,038,616 B |
| gen1 compiles `src/main.cyr` | 565 ms | gen2, 2,715,280 B, equal to `build/cycc` |
| gen2 compiles `src/main.cyr` | 394 ms | gen3, equal to gen2 |

The whole derivation is about 1.6 seconds. `bootstrap/cybs.cyr` is 121,408 of the seed's 131,072 input bytes and
508 of its 512 labels (the gate's own count): cybs has no room to grow without a new seed.

## What the subset costs (measured)

- **Self-host proves a subset.** The rv64 plan counted the emitters the compiler's own source reaches: 70 of the 173
  real ones (`~/.cache/c6/680_rv64_partial.json`). The other 103 (floats, SIMD, struct pairs, u128 and others) rest on
  the corpus; the fixpoint on each host says nothing about them.
- **The compiler's state is untyped words.** 1,038 module-level variables in `parse/`, and state at `S + 0x…`
  offsets behind accessor fns.
- **One-line accessor fns hold 20 % of the cycles** of a self-compile (`TOKTYP` 8.8, `PEEKT` 4.8, `GTI` 2.1,
  `L64` 1.8, `GCP` 0.9 and others). This one needs no rung, see B0.

## The two routes

**A larger cybs, behind a new seed.** cybs would need field access, structs, `const`, unary minus, subscripts and
then generics and traits, each written in assembly, inside caps a new seed would have to raise (a new trusted root,
its own minor by the user's rule of 2026-10-09). The hand-audited base grows with every feature, and cybs trails the
language for good. It reaches a bigger subset, never the language.

**A stage-1 rung.** A frozen copy of the compiler's source, as of one release, lives under `bootstrap/stage1/` and is
pinned by hash. The chain becomes:

```
seed → cybs → stage 1 = cybs(bootstrap/stage1/main.cyr)
            → gen2 = stage 1(src/main.cyr)
            → gen3 = gen2(src/main.cyr) == build/cycc
            → gen4 == gen3
```

`src/` may then use the language as the frozen release compiles it. The seed's sha256 stays what it is, and cybs's
caps stop bearing on the compiler at all, so the seed rotation keeps the one trigger the roadmap gives it.

**Tried (scratch copy `rung/`).** A struct, a `const`, a `+=` on a field and a unary minus were added to
`src/common/util.cyr` and called at the compiler's start (it exits 99 on a wrong sum):

| | Result |
|---|---|
| cybs compiles the changed source (today's chain) | refused: `cybs: the bootstrap compiler cannot lex this byte outside a string or comment: .` |
| stage 1 (cybs's build of the unchanged 6.8.1 source) compiles it | rc 0 |
| that compiler compiles it again, and again | byte-identical: the fixpoint holds |
| diagnostics of stage 1 and of its output on the source | identical |
| the new compiler compiles the ORIGINAL source | byte-identical to `l681-int`'s `build/cycc` |
| the probe fn in the new compiler's symbol dump | present, 6,941 symbols for 6,940 |

## Is the rung beneficial? (the user's condition)

| It buys | Measure |
|---|---|
| self-host on every host proves structs, struct returns, `const`, generics, `match`, `defer` | the emitter census (70 of 173 today) and `programs/dev/cccov.cyr`, recorded each release |
| typed compiler state, starting with the value record | the A0 census gates of the value-record arc |
| cybs's 4 free labels and 9,664 free bytes no longer limit the compiler | the gate row S stays for cybs's own fixes only |

| It costs | Measure |
|---|---|
| one more compile in the derivation | about 0.6 s (stage 1 is cybs's code: 43 % slower than gen2) |
| a frozen copy in the tree | the x86 driver's include closure: 137 files, 152,676 lines, 7.7 MB, never edited |
| the trusted base gains a source that is audited once | "equals tag X" is the whole audit when the copy is untrimmed |
| `src/` is held to the frozen release's language | the rung itself is the gate: stage 1 must compile `src/` |

Speed is not its argument: the 13.8 % below needs no rung. The argument is what self-host proves and what the
compiler's source can say. Recommended: land the rung when its first user is ready (the value record as a
struct), not ahead of it.

## Phases

**B0 — `#inline` on the hot accessors (no rung; any v6.8.x release).** ✅ Done in 6.8.2 with 47 fns: 6,088 M → 5,200 M
instructions for one source (−14.6 %; a self-compile, whose source has the marks, 5,675 M), the compiler +6.0 %, every host
self-hosting (CHANGELOG [6.8.2]). What follows is the
trial it came from. cybs reads `#inline` as a comment, so the chain
is unchanged. Tried on a scratch copy (`inl/`) with eleven fns marked (`TOKTYP`, `TOKVAL`, `PEEKT`, `PEEKV`, `S64`,
`L64`, `GCP`, `SCP`, `GTCNT`, `GTI`, `STI`):

| | Before | After |
|---|--:|--:|
| self-compile, min of 9, interleaved, pinned to the fast cores | 349.4 ms | 301.2 ms (−13.8 %) |
| instructions | 6,028 M | 5,289 M (−12.3 %) |
| cycles | 1,760 M | 1,523 M (−13.5 %) |
| the compiler | 2,715,280 B | 2,854,544 B (+5.1 %) |

The seed derives it, the fixpoint holds, gen1 and gen2 print the same diagnostics, and the marked compiler compiles
the original source byte-identical to `build/cycc`. Left for the real bite: the self-host on pi, ecb, ach, cass and
rv, `build/cycc-native-aarch64` in lockstep, the size ceilings in `tests/gates/codegen/`, and the next tier of
accessors from the profile. Beside it: `CYRIUS_PROF`'s buckets are stale (`parse`, `emit` and `write` read 0; the parse
is counted under `gvar`). Repaired in 6.8.2: `scan=` (new) is the declaration scan, `parse=` holds the fn bodies, and
every number has three decimals. `emit` and `write` were under 1 ms, not stale.

**B1 — the rung, with `src/` unchanged.** `bootstrap/stage1/` is written by a script from the freeze tag (the x86
driver's include closure, paths kept) and its tree hash joins `bootstrap/SHA256SUMS`. `seed-derive-cycc.sh` and
`bootstrap.sh` take the extra step; step 6's diagnostics parity moves to stage 1 against gen2. On that day `src/` is
the frozen copy, so `build/cycc` does not change by a byte: the release adds the rung and its gates and nothing else.
The installer's from-source path and the trust-root CI job follow. An ADR records the rung beside ADR-005.

**B2 — the first use.** From the first struct in `src/`, cybs no longer compiles `src/` and is no longer asked to:
`cybs(bootstrap/stage1/main.cyr)` is the gate. The value record is the intended first use.

**B3 — adoption as work passes.** No rewrite campaign. A file takes structs when a bite already rewrites it. Each
adoption changes the compiler's bytes and must leave every driver's output on the corpus byte-identical.

## Gates

- stage 1 is reproducible from the seed, byte for byte, on every run;
- `bootstrap/stage1/` equals its hash, and (untrimmed) equals the freeze tag's files;
- gen3 equals `build/cycc`, gen4 equals gen3;
- a mutant `src/` that uses a construct newer than the freeze is refused by stage 1, by name;
- the hosts are unaffected: they self-host with a compiler that already runs there, and none runs the seed chain.

## Questions for the user at B1's open

1. **The freeze release.** Recommended: the last release whose `src/` cybs compiles, cut right before B2.
2. **Is adding a rung its own minor, as a new seed is?** The root does not change. Recommended: its own release with
   nothing else in it, inside the running minor.
3. **Trim the frozen copy?** Dropping the TypeScript, JS, PE and Mach-O files saves 9,725 lines but ends "equals tag
   X". Recommended: no trimming.
4. **The dialect.** `src/` stays within the frozen release's language for the 6.x line; a second rung is never
   stacked. Recommended: yes.

## Risks

- **A codegen bug of the frozen compiler in a construct `src/` starts to use.** gen2 would be wrong and gen3 would
  differ from `build/cycc`: red, not silent. The construct is then avoided in `src/`, or the freeze moves once,
  before B2.
- **The frozen copy drifts.** It is never edited; its hash is in `SHA256SUMS` and a gate compares it.
- **A wording change in the trust story.** "seed → cybs → cycc" becomes "seed → cybs → stage 1 → cycc" everywhere
  it is written, in one release.
