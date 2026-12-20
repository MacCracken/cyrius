# An inlined fn that returns a struct still calls, and a float local goes back to memory after each statement — open (performance)

**Status:** 🟡 **OPEN** — split out of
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
