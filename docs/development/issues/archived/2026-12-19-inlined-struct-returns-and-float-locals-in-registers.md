# An inlined fn that returns a struct still calls, and a float local goes back to memory after each statement — open (performance) — RESOLVED

> ✅ **RESOLVED in v6.8.0** (in three lanes; one acceptance line holds on x86 alone, see below. **Part 1, a struct-valued fn inlined (lane inl, wave 1; commits `ea71070df`, `591955f01`, `f9078f70e`, `15ba37bcf`, `1665e08a2`, with the review fixes `9e86921e1`, `a6ea1b630`, `9a26e4e9a`):** an 8-byte field of a frame struct is one move at its own slot; `#inline` replays a fn with struct parameters and results, an operator where it is written (`var d: V3 = pi.pos - pj.pos;` with `V3_sub` marked) and a method returning a struct over 8 bytes, and reads a struct argument the body only reads where it lives. Only a fn marked `#inline` is replayed so (a2, an agent default); a3's result built in its destination was not done, so a replayed result is always copied. **Part 2, locals in registers:** float locals in xmm6 - xmm15 on x86 System V and Win64, saved there (lane freg, wave 1; commits `6e2a8291d`, `264f009fa`, `f34562e76`, with the review fixes `e2d3327db`, `7aa944d5e`, `f22f90df7`, `07e2303ce`); then the words of a struct local whose address never escapes, an i64 word in rbx / r12 - r15 and an f64 word in xmm6 - xmm15 (a25), a replayed f64 result no longer boxed and unboxed, 16-byte vectors in xmm6 - xmm15 on x86 (a16 and a26, kept by the integration's quiet-box A/B: the column product in 0.647 of the time), and on aarch64 float locals and a struct's f64 words in v16 - v31 and a vector written lane by lane built with `ins` / `dup`, each measured faster on a Raspberry Pi 4 and an Apple M5 Pro before it landed (a16) (lane perf, wave 2; commits `f511d6e67`, `548b70adf`, `3e76b26bd`, `0cadc5b1e`, `2588c4ea0`, `75a883030`, with the review fixes `db1b12998`, `b789936c9`, `30caf1f39`, `ff058ef7c`, `d639ae86d`, `303b4c67d`). **The acceptance lines** (D33, the user, 2026-12-19, at the 6.7.23 open: both parts in 6.8.0, as one issue with numbers): the struct-value pair loop, operator and `len2` marked, costs 96.68 instructions a pair on x86_64 against the f64-locals loop's 78.68, 1.229x, and 98.68 against 80.68 on aarch64, 1.22x, both judged at 1.25x (on 6.7.24 the f64-locals loop was 106.68 a pair and the unmarked struct-value loop 251.46; it is 161.68, two calls a pair); the f64-locals loop is 78.68 a pair, at most 100; the f32v4 column product is 2.62x cheaper than the scalar one on x86_64 (527 against 1,382 instructions executed, judged 2.68x on the static count; a7's form), but NOT on aarch64, where every value form is a 4-lane kernel loop and the vector product costs more (2,334 against 1,744): [2026-12-21-aarch64-f32v4-value-forms-run-a-kernel-loop.md](../2026-12-21-aarch64-f32v4-value-forms-run-a-kernel-loop.md), placed at 6.8.2; aarch64's lane build was measured before it changed (the column product 231.6 -> 153.0 ms on pi, 130.6 -> 85.8 on ecb); the digests are bit-identical on all five targets, `CYRIUS_IR=1` builds the default's bytes and `CYRIUS_IR=3` is green; nothing is fused or reassociated, and no calling convention changed. **Not covered:** a vector local stays in memory on aarch64 (the same 6.8.2 issue) and, in a fn of the program's own, on Windows, where a vector is passed by address (only `lib/simd.cyr`'s value forms' own parameters are held there); cx has no register class. pravash's and sharira's benches were not run; the loops are struct_value_loop_cost.sh's. Rows: tests/gates/codegen/struct_value_loop_cost.sh ((3) the 1.25x line, (10), (6)), float_temporaries_in_xmm.sh ((12), (13), (13d) the 2x line), float_locals_in_v_registers.sh ((2) aarch64's 1.25x line), simd_lane_build.sh (axes 5 - 6) and inline_directive.sh; tests/tcyr/crossos/inline_struct_values.tcyr, struct_field_frame_slots.tcyr, float_locals_in_registers.tcyr, float_registers_win64_nonvolatile.tcyr and simd_lane_build_and_read.tcyr. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — split out of
[the struct values and f64v4 lanes issue](archived/2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md) at the 6.7.23 open, 2026-12-19.
**Placement:** 6.8.0 — performance: inlined struct returns and float locals in registers (the user, 2026-12-19, 6.7.23's D33; wave 1: part 1 in lane inl, units P1 - P4, part 2 in lane freg, units R1 - R2; the
last bites (fields of a struct that never escapes, aarch64's measurement) in wave 2; placed at the 6.8.0 open, 2026-12-20) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D33 — both parts move to 6.8.0, as one issue with numbers.
**Discovered:** 2026-11-11 by pravash's port, with impetus's and sharira's measurements; measured again at the 6.7.23 triage.
**Severity:** Medium (performance). Every form gives the same bits.

## Summary

6.7.23 keeps a float temporary in its register inside one expression, makes the `f64v4` / `f32v4` operations and small `#inline`
helpers cheaper, and leaves two parts of the filing:

1. **A struct-valued or struct-returning fn is never inlined.** `var d: V3 = pi.pos - pj.pos;` with an overloaded `-` calls a fn and
   copies the result through the hidden return pointer.
2. **A float or vector local lives in memory.** It is loaded and stored around each statement, so a loop of float statements pays
   for both, and an `f32v4` local does not stay in a register from one builtin to the next.

Returning small structs in registers is NOT the ask: it would change the documented calling convention (over 16 bytes through a
hidden pointer) for every target and every C caller.

## Measured

The 6.7.23 triage's prototypes, x86_64 ELF, executed instructions per particle pair of the filing's density loop (one `V3`
subtraction, a `len2` helper, the kernel): the struct-value form 339 on 6.7.22, about 269 with 6.7.23's parts, about 153 with the
struct fns inlined by hand; the `f64`-locals form 202 and 126. Part 2's gain is an estimate, about 30 of the 126.

## Where

1. The inline replay in `src/frontend/parse/fn/call.cyr` serves scalar and vector parameters; an operator or a declaration
   reaches its call through `EMIT_OP_DISPATCH` (`expr/term.cyr`), `_fnc_agg` and the declaration's receive.
2. The register picker has one class. System V has no callee-saved XMM register, so a call ends every such interval; Win64 and
   aarch64 have some, which a fn must then save.

## Acceptance

- The struct-value loop costs at most 1.25x the `f64`-locals loop's instructions.
- The `f64`-locals loop costs 100 instructions a pair or fewer.
- The `f32v4` column product of sharira's measurement stays at least 2x cheaper than the scalar one: 6.7.23 reached it on x86_64, 368
  instructions against 2,396.
- aarch64: a vector a body builds lane by lane still goes through its stores and loads (6.7.23 builds it in registers on x86 alone).
  Measured there before it is changed: on a Raspberry Pi 4 and an Apple M a column of splats ran faster called than inlined.
- Bit-identical digests on all five targets; `CYRIUS_IR=1` gives the default's bytes and `CYRIUS_IR=3` is green.
- Nothing is fused or reassociated, and no documented calling convention changes.

## Consumer-side workaround

Hot loops written on `f64` locals.
