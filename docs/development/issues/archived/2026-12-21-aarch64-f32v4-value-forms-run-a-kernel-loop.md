# aarch64 compiles an f32v4 / f64v2 value form to a 4-lane kernel loop, so the f32v4 column product costs more than the scalar one — open (performance) — RESOLVED

> ✅ **RESOLVED in v6.8.2** (lane neon, commits `95682cdde`, `ec25690de` – `91d93324a` and `6c8dc3899`. An operation on vector locals is one NEON instruction; the 4 x 4 column product runs 672 instructions where it ran 2,312 and the scalar one 1,722; a 16-byte vector lives in v16 – v31. riscv64 answers the same question lane by lane, `94853d14f`. Two lines below are wrong: there is no `min` or `max` builtin and no f32 divide, and every `iv_*` is a kernel on x86 too; and the static count of row (13d) does not see the body of a called splat, 11 instructions, four times a column. Rows: tests/gates/codegen/simd_direct_form_aarch64.sh, 52 rows and 32 mutants, float_locals_in_v_registers.sh rows 8 – 10, tests/tcyr/crossos/simd_inline_param_provenance.tcyr). CHANGELOG [6.8.2]

**Status:** ✅ **RESOLVED in v6.8.2** (see the banner). Was: 🟡 **OPEN** — found by the 6.8.0 perf review (lane perf, unit B9), 2026-12-20; a NEON direct value-form
emitter for aarch64 is more than a day's work, so it was not fixed in the lane.
**Placement:** 6.8.2 — beside rv64's SIMD, which answers the same target question in `_try_vec_direct` (the 6.8.0 integration's placement, 2026-12-21, the agent's default: a NEON direct value-form emitter is more than a day's work, a filing under the five-per-release cap) — never 7.x.
**Discovered:** 2026-12-20, reviewing lane perf's B9 against
[the inlined struct returns and float locals issue](archived/2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md)'s
acceptance lines.
**Severity:** Medium (performance). Every form gives the same bits.
**Affects:** cycc_aarch64, the arm64 macOS and the native ARM compiler, every version with the value forms (6.7.23's
direct form is x86-only).

## Summary

`var c: f32v4 = f32v4_mul(a, b);` is one `mulps` on x86 (`EMIT_VEC_DIRECT`, src/backend/x86/float.cyr); on aarch64
the direct form is off (src/frontend/parse/expr/intrin.cyr `_try_vec_direct` opens with `if (_BACKEND_VEC_IN_PLACE == 0)
{ return 0; }`, which aarch64 answers 0, and src/backend/aarch64/emit.cyr's `EMIT_VEC_DIRECT` / `EMIT_VEC_DIRECT2` are
return-0 stubs), so every
value form becomes the batch kernel (`EMIT_F32V_LOOP` / `EMIT_F64V_LOOP`): the three operands' addresses put in frame slots, a loop of one turn that loads both
16-byte operands through those pointers, operates and stores the result through a third, then the result loaded back.
The issue's line "the `f32v4` column product stays at least 2x cheaper than the scalar one" holds on x86_64 (2.68x, now
judged by tests/gates/codegen/float_temporaries_in_xmm.sh (13d)) and is not met on aarch64, where the vector product
costs MORE than the scalar one. B9 did not cause it (it built lane-built vectors in registers: 2,934 -> 2,334
instructions a product); it was so before.

## Reproduction

`vm.cyr`:

```cyrius
include "lib/simd.cyr"
fn vm(a: f32v4, b: f32v4): f32v4 { var c: f32v4 = f32v4_mul(a, b); return c; }
fn after(): i64 { return 0; }
fn main(): i64 { var x: f32v4 = f32v4_splat(0x3F800000); var y: f32v4 = vm(x, x); return load32(&y) & 255; }
syscall(60, main());
```

`CYRIUS_SYMS=vm.syms ./build/cycc_aarch64 < vm.cyr > vm` (lane perf head): `vm` is 43 instructions — `stur q0` / `stur
q1` of the parameters, a copy of each into the kernel's operand slots, three `sub x0, x29, #..; stur x0, [x29, #-..]`
address slots, `mov x0, #4; mov x10, x0; mov x11, #0`, then the loop `cmp x11, x10; b.ge; ldur x0; mov x12, x0; add
x12, x12, x11, lsl #2; ldr q0, [x12]` (twice), `fmul v0.4s, v0.4s, v1.4s`, the same three for `str q0, [x12]`, `add x11,
x11, #4; b`, then `ldur q0` / `stur q0` / `ldur q0` of the result. x86 (`./build/cycc`): one `mulps`.

The column product (tests/tcyr/crossos/float_locals_in_registers.tcyr `vprod_r` against the scalar `sprod_v`, the
same digest), counted as float_temporaries_in_xmm.sh (13d) counts it, from `llvm-objdump` of the aarch64 build:
- `vprod_r` 514 instructions, its column loop 476 (eight kernel loops of 17-23 inside it, one turn each), `vcol` 34:
  one product (514 - 476) + 4 x 476 + 4 x 34 = **2,078**;
- `sprod_v` 161, its outer loop 149, its inner loop 91: (161 - 149) + 4 x (149 - 91) + 16 x 91 = **1,700**.
The vector product is 1.22x MORE than the scalar one (x86: 518 against 1,392, 2.68x cheaper). Lane perf's B9
measurements, executed: 2,334 against 1,744 instructions a product; 153 vs 57.7 ms on pi (Raspberry Pi 4), 85.8 vs
60.2 ms on ecb (Apple M5 Pro), medians of 25 interleaved runs.

## Fix

An aarch64 direct value-form emitter: `EMIT_VEC_DIRECT` / `EMIT_VEC_DIRECT2` in src/backend/aarch64/emit.cyr emitting
`ldur q0, [x29, #a]; ldur q1, [x29, #b]; <op> v0.4s|2d, v0.4s|2d, v1.4s|2d; stur q0, [x29, #r]` (two halves for the
256-bit forms), every op PARSE_SIMD_EXT routes there (add / sub / mul / div / min / max and the integer lanes x86's
direct form covers), `_try_vec_direct`'s aarch64 refusal removed, and the replay path (an `#inline` value form's
operands read through `_prov_src`, its result). Then, as B8 did on x86, the float class could hold a 16-byte vector in
v16-v31 (`EFREG_VEC` 1 on aarch64). Rows: an aarch64 twin of (13d) in tests/gates/codegen/float_locals_in_v_registers.sh
(the product at least 2x cheaper than the scalar one), `vm` one `fmul v0.4s` with no loop, and the value-form rows of
tests/tcyr/crossos/ (simd_lane_build_and_read.tcyr, float_locals_in_registers.tcyr `vec_row`) under qemu-aarch64 and on
pi / ecb. Measured on pi and ecb before landing (the issue's aarch64 rule: "measured there before it is changed").
