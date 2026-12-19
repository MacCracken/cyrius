# `CYRIUS_DCE=1` keeps a global that only dead fns use — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane dce, wave 1; commit `b1dd39743`, its guide text corrected by `8904a2fe7`. Under `CYRIUS_DCE=1` a global that no surviving code names takes no place in the image: no memory, and no file bytes for one with a value. The filed repro's `deadbuf` now builds to `without`'s 4,520 B with the same data segment, memsz 0x1018; 6.7.20 kept 0x2018. The file-size half had already closed in 6.7.20, when zero globals left the file. An initializer list that only a dead fn reads drops its 4 KiB of file (8,616 -> 4,520 B). This holds on x86 ELF (static, --pie, kernel;, shared;, CYRIUS_WX=0), aarch64 ELF, PE and both Mach-Os. A dead fn the pass keeps keeps the globals it names. The image caps count only the kept globals. sakshi's two 4 KiB rings stay in a program that logs through sakshi, because sakshi_info's live run-time target switch names them: a program including sakshi that logs one line went 22,672 -> 22,472 B. With the flag unset, builds are byte-identical, and the `large static data` hint now names what the flag drops. No decision was needed: it is a fix to what the source says. Rows: tests/gates/codegen/dce_drops_dead_globals.sh G1 – G7 (G1 the filed repro, G3 soundness, G5 every target, G7 the caps), with mutations M1 – M3 RED; tests/gates/diagnostics/dead_static_hint_every_backend.sh's hint rows. CHANGELOG [6.7.21] § Dead-code elimination, DC-7)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07, with
[`repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh`](../repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh).
**Placement:** 6.7.21 — the DCE and runtime repairs (dce lane, wave 1, unit X2; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit (size and performance lens).
**Severity:** Low — no wrong value; a size cost. Every byte of every global ships, used or not. A zero buffer also costs
file bytes today (see [the zero-initialised globals issue](archived/2026-12-07-zero-initialised-globals-are-written-into-the-file.md)).
**Affects:** cyrius 6.7.18 (the repro), x86_64. Earlier releases not checked.

## Summary

DCE removes unreachable fns but never a global. A top-level buffer that only dead fns use stays in the image, at its
full size.

This is the global-variable side of
[`2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md`](2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md),
which covers string literals only. The two live in different places (the var area and the string pool), so a fix for
one does not fix the other; triage may merge them. The archived
[commandress papercuts](archived/2026-05-17-commandress-stdlib-papercuts.md) item 2 saw the same thing ("DCE drops the
fn but the static lives"); it was closed by moving `lib/toml.cyr`'s buffer to the heap, not by a compiler change.

## Reproduction

```sh
sh docs/development/issues/repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh
```

**Actual** (cyrius 6.7.18, x86_64 Linux, `CYRIUS_DCE=1`):

```
without     4456 B   data LOAD filesz 0x000008 memsz 0x001008
deadbuf     8552 B   data LOAD filesz 0x001008 memsz 0x002008
```

`deadbuf` adds `var _ring: u8[4096];` and one fn that writes it. DCE reports that fn dead, and the 4,096 B buffer is
still in the data segment.

**Expected:** `deadbuf` builds to the same size as `without`.

**In sakshi:** a program that includes sakshi carries its two 4 KiB rings (`_sk_ring_buf`, `_sk_aring_buf`), whether or
not it selects a ring target. A probe that logs one line with sakshi 2.6.2's bundle under `CYRIUS_DCE=1` has an
11,648 B var area against 2,360 B without sakshi.

## Root cause

`FIXUP` lays out every global (the prefix sum at `src/backend/x86/fixup.cyr:418-464`) before the reachability walk
(`fixup.cyr:688` on), and `EMITELF_USER` writes all `totvar` bytes (`fixup.cyr:1717-1722`). Nothing asks whether a
global is referenced from live code.

## Proposed fix

Speculation, not checked against the internals: after the reachability walk, mark a global live when a var-address
fixup (type 0) sits in a live fn or outside every fn. Lay out only live globals, then patch. Data addresses would then
depend on DCE, which the 6.5.72 compaction notes say they do not today ("Data does NOT follow code"), so this needs
the same care as the compaction arc.

## Consumer-side workaround

Allocate a large buffer on first use (`alloc`) instead of declaring it static. That costs a heap allocation and a null
check on every use. sakshi keeps its rings static (it allocates nothing on the hot path) and records the cost in its
`docs/architecture/overview.md`.

## Also measured: bhava (2026-12-09, cyrius 6.7.18)

bhava (the Cyrius port of the bhava 2.1.0 crate) builds its core beside up to seven optional sibling bundles: jantu,
bodh, sangha, sharira, jivanu, mastishk and tanmatra. Its probe P9 (`bhava/scripts/p9_bundles.py`,
`bhava/docs/development/port-parity.md` §14.7; bhava ledger L10 in `bhava/docs/development/bhava-port-plan.md` §10)
builds each set with DCE on. The figures below are x86_64 ELF with `CYRIUS_DCE=1`, for a program whose `main` calls
`alloc_init` and `println` and nothing of the bundles, built with `cyrius build --features
instinct,psychology,sociology,physiology,microbiology,neuroscience,atomic_time` (bhava's feature names for the seven).

| Program | Binary | Var area (`.bss`) |
|---|---|---|
| bhava's stdlib list alone | 18,112 B | 3,864 B |
| with the seven bundles at their 2026-12-08 tags | 873,464 B | **357,664 B**, and the advisory prints |
| with the seven bundles at their 2026-12-09 tags | 625,528 B | 50,168 B |

**At the 2026-12-08 tags** six of the bundles (jantu 2.0.1, bodh 2.0.1, sangha 2.0.1, sharira 2.1.1, jivanu 2.0.2,
mastishk 2.0.1) each carried a renamed copy of kimiya 2.0.1's correctly rounded math tables as writable arrays
(`var _JNT_KM_CR_EXP_T: i64[2048] = {…};` and so on): 34 arrays, 253,632 B declared. `CYRIUS_DCE_VERBOSE=1` lists 5,955
of the program's 6,172 fns as dead. Every fn that names one of 32 of the arrays (236,864 B) is in that list. The other
two are jivanu's exp tables (16,768 B), whose readers stay live only through `&f` roots in dead fns: the dead
`jvn_iv_time_kill` and `jvn_oral_time_kill` take `&_jvn_tk_iv_conc` and `&_jvn_tk_oral_conc`, whose callees call
`_jvn_km_cr_exp` (the case of
[`2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.md`](2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.md)). A fix
for this issue alone would have dropped the 32 arrays; jivanu's two need that fix as well.

bhava's core held a seventh copy then (46,792 B), so the core plus one bundle crossed the 131,072 B advisory: with
sharira 2.1.1, 137,480 B of var area (aarch64 137,200 B, PE 135,960 B); with mastishk 2.0.1, 132,952 B (aarch64
132,512 B, PE 131,416 B). On ELF, 19 of the 28 builds of the core with two of its eight optional features (the seven
bundles and patra) crossed too. bhava requires its core and every one-bundle build to compile warning-free, so both
single-bundle crossings broke that rule.

**What the libraries did** was not the workaround above (allocate at first use). kimiya 2.0.2 (2026-12-08) writes the
tables as `const` string literals, and the six carriers re-released with them: jantu 2.0.2, bodh 2.0.2, sangha 2.0.2,
sharira 2.1.2, jivanu 2.0.3 and mastishk 2.0.2. That took 307,496 B out of the var area (357,664 → 50,168 B). Equal
literal bytes are stored once, so the 34 copies are 8 literals, 53,152 B, in the string pool, where
[`2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md`](2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md) keeps
them. bhava's section there has those figures.

**What this issue still costs bhava** at the 2026-12-09 tags is 46,304 B of var area (50,168 B against 3,864 B) in a
program that calls none of the seven bundles, where DCE lists 6,056 of its 6,195 fns as dead. 14,768 B of it comes
with the stdlib modules the bundles require: the same program with those modules and no bundle has 18,632 B, sakshi's
two 4 KiB rings among them. The other 31,536 B are the bundles' own globals: tanmatra 11,872 B, mastishk 6,144 B,
sharira 4,320 B, jivanu 3,808 B, jantu 3,304 B, bodh 1,352 B and sangha 736 B, each bundle built alone beside those
modules (the seven add up to the 31,536 B). No build of bhava's crosses the advisory now (all eight features: 55,152 B),
so nothing fails, and the bytes ship in every binary.
