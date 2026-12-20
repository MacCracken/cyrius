# Struct values cost 2.5× and f64v4 lanes 3.5× over f64 locals in a particle-pair loop — open (performance finding) — RESOLVED

> ✅ **RESOLVED in v6.7.23** (in part: two of its three pieces are in, and the third is an issue of its own, placed at 6.8.0. **Float temporaries (lane fxmm, wave 1; commits `de37eb216` and `9821d1123`, with the review fixes `d648529a5` and `d5288198a`):** within one expression they stay in floating-point registers, on x86_64 and aarch64. On x86_64 `a * b + c` is 17 instructions from 31, loop included, the pair loop on f64 locals 112.5 a pair from 192.5, on struct values 272.7 from 352.6. **f64v4 and f32v4 (lane inline, wave 1; commits `9da9b65a6`, `e8a59044e` and `c45334618`, with the review fixes `4e91a4fb3` and `7115962b1`), on x86 only:** a 4-lane f64 or 8-lane f32 operation on locals is two packed operations, a lane read is one load, and a vector built lane by lane is built in registers, a splat as one broadcast. The `f64v4` pair loop runs 159 instructions a pair from 292, sharira's `f32v4` column product 368 from 1,308 with the scalar one at 2,396, both measured without lane fxmm's part; aarch64 and cx keep the loads and stores. Both by a2, an AGENT DEFAULT (2026-12-19): the same bits, nothing fused, no calling convention changed. **Moved to 6.8.0 (D33, user 2026-12-19):** inlined struct returns, so `pi.pos - pj.pos` still calls its operator fn and copies the result through the hidden pointer, and float and vector locals kept in registers from one statement to the next: [2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md](../2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md). Small structs returned in registers, the filing's other ask, is not planned: it would change the calling convention. pravash's and sharira's benches were not run; the loops were rebuilt from this file's text. Rows: tests/gates/codegen/float_temporaries_in_xmm.sh and tests/tcyr/crossos/float_expression_shapes.tcyr (fxmm); tests/gates/codegen/simd_direct_form.sh axes 9 and 10, tests/gates/codegen/simd_lane_build.sh and tests/tcyr/crossos/simd_lane_build_and_read.tcyr (98) (inline). CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux ELF), 2026-11-11.
**Placement:** 6.7.23 — performance: inlining and struct values (inline lane, wave 1, unit P3; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D33 — Move both to 6.8.0, as one issue with numbers.
**Discovered:** 2026-11-11, by pravash's Rust → Cyrius port (M0 step 9, probe 2). impetus measured the same 2.5× on its
contact kernel (154 ns vs 56–63 ns; its `port-parity.md` §4.2, listed under "Compiler" in its port plan §8).
**Reporter:** pravash 2.0.0 port (`pravash/docs/development/port-parity.md` §4.2).
**Severity:** **Medium (performance).** Results are correct, the same bits in every form. But the readable forms are
2.5–3.5× slower, so hot loops are written on scalar locals.

## Summary

One SPH density pass, 4,096 particles and 141,376 candidate pairs. Per pair: `d = x_i − x_j`; `r² = d·d`; if
`r² < h²` then `ρ += m_j · (h² − r²)³`. Four forms, all giving the same bits (digest `0xb7fa6660c11c64c7`), timed in
three pinned runs on a quiet box:

| Form | Per pass | Per pair |
|---|---|---|
| a typed stride array of 144-byte records, fields read into `f64` locals | 1.83 ms | 12.9 ns |
| `f64` columns, `f64` locals | 2.01 ms | 14.2 ns |
| the same records with a struct value `struct V3 { x: f64; y: f64; z: f64; }` and an overloaded `-` (`var d: V3 = pi.pos - pj.pos;`) plus a `len2(d)` helper | **4.6 ms** | **32.5 ns** |
| `f64v4_make(x, y, z, 0)` per particle, `f64v4_sub`, `f64v4_mul`, three `f64v4_lane*` reads | **6.45 ms** | **45.6 ns** |

What the struct-value form adds, as impetus found:
- the 24-byte return through the hidden pointer;
- the field copies.

The f64v4 form pays for its `f64v4_make` (four loads and a pack) and three lane extractions on every pair. Those
outweigh one packed subtract and one packed multiply.

## Reproduction

pravash's bench: `pravash/scripts/probes/p2_layout.bcyr`:

```sh
cd pravash && taskset -c 15 cyrius bench scripts/probes/p2_layout.bcyr
```

## Ask

Performance work, measured against the same bench:
- **Struct values:** return small structs in registers (two xmm for 16 bytes, three for 24), or let `#inline`
  overloads and helpers keep their fields in registers. The goal is the `f64`-locals form's speed for `pi.pos - pj.pos`.
- **f64v4:** a cheaper `f64v4_make` from three or four f64 locals (a gather or insert sequence), and lane reads that
  don't spill.

These are not blockers: pravash writes its hot loops on `f64` locals. Its readable struct-value form waits for this.

## Also measured: sharira (2026-12-02, cyrius 6.7.18): the scalar float operation itself, about 1 ns and 11 instructions

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; probe P9, `sharira/scripts/probes/p9_cost.bcyr`; write-up
`sharira/docs/development/port-parity.md` §6) measured the shape of its forward kinematics before porting it. For each
bone it computes `Quat * Quat`, `Mat4::from_rotation_translation` and `parent * local`, in glam's scalar order, on
packed f32 records through out pointers:

| Bench (`taskset -c 3`, x86_64) | Cyrius 6.7.18 | Rust 1.2.0 (glam, SSE2) |
|---|---|---|
| `Quat * Quat` | 21 ns | — |
| `Mat4::from_rotation_translation` | 25 ns | — |
| `Mat4 * Mat4`, f32 | 111 ns | — |
| `Mat4 * Mat4`, f64 | 112 ns | — |
| `Mat4 * Mat4`, f32, `a`'s 16 entries read into locals once | 115 ns | — |
| a 100-bone chain (1.2.0's `fk_chain_100`) | 17.3 µs | 1,431 ns (12×) |

The product costs the same at both precisions and in the flat form, so the time is not in the loads, the struct
values or the precision. It is the 112 operations (64 multiplications, 48 additions), at about 1 ns each.

**What the compiler emits for `var r: f64 = a * b + c;`** (6.7.18, x86_64, `objdump -d -M intel`; `a`, `b`, `c`
parameters in the frame):

```text
mov    rax,QWORD PTR [rbp-0x30]     ; a
push   rax
mov    rax,QWORD PTR [rbp-0x38]     ; b
pop    rcx
push   rax
mov    rax,rcx
movq   xmm0,rax
pop    rax
mov    rcx,rax
movq   xmm1,rcx
mulsd  xmm0,xmm1                    ; a * b
movq   rax,xmm0
push   rax
mov    rax,QWORD PTR [rbp-0x40]     ; c
pop    rcx
push   rax
mov    rax,rcx
movq   xmm0,rax
pop    rax
mov    rcx,rax
movq   xmm1,rcx
addsd  xmm0,xmm1                    ; + c
movq   rax,xmm0
mov    QWORD PTR [rbp-0x48],rax     ; r
```

Each arithmetic operation is about 11 instructions: both operands through `rax` and the stack, two general-to-XMM
moves, the operation, and a move back. The f32 form is the same with `movd`. There, the locals sat in `rbx`, `r12` and
`r13`, and still crossed into XMM for every operation. A float value never stays in an XMM register from one operation
to the next.

**Ask.** Keep float temporaries in XMM registers within an expression, so `a * b + c` is a load, a `mulsd`, an
`addsd` and a store. Better still, keep float locals in XMM registers across statements. IEEE arithmetic with no
contraction gives the same bits in any register, so this is a pure speedup. sharira's `fk_chain_100` skeleton is a
ready benchmark: 17.3 µs today, against Rust's 1,431 ns.

sharira changes no formula to recover the time; its port allows only bit-identical speedups. One it will measure at
M1b: glam's column-major product sums each lane exactly as the scalar path does, so `f32v4` lanes (`lib/simd.cyr`)
give the same bits. pravash's finding above, that making a vector and reading its lanes cost more than they save,
suggests that will help only if the matrix stays in lanes from one bone to the next.

**Measured at M1b (2026-12-03, cyrius 6.7.18, x86_64 ELF, one pinned core).** `sharira/scripts/probes/p9_f32v4.bcyr`
runs glam's `Mat4 * Mat4` four ways over 1,024 transforms, eight alternating windows of 10⁶ products each. All four
agree bit for bit on 1,052,672 products, NaN, infinities and subnormals included:

| Form | Per product |
|---|---|
| scalar: 64 multiplies and 48 adds on `f32` locals (sharira's `src/vecmath.cyr`) | **105–108 ns** |
| per column, four splats (four `store32` each), four `f32v_mul` and three `f32v_add` of 4 lanes | 302–306 ns |
| the same with the adds as `f32v_fmadd` (mulps then addps) | 273–276 ns |
| all four columns at once: 16-lane `f32v_mul` / `f32v_add`, the operands built with `memcpy` and splats | 714 ns |

The packed arithmetic is not the cost. Building the operands is: every splat is four stores, and every builtin reads
its operands from memory and writes its result back. sharira keeps the scalar form. The 16-lane form is the slowest,
so operand building dominates even when there are 4× fewer calls. **Ask (added):** a broadcast that stays in a
register (`f32v4_splat` as one `movd` + `shufps`), and value-form `f32v4` locals that stay in XMM registers between
builtins, so a column product is 4 broadcasts, 4 `mulps` and 3 `addps`.
