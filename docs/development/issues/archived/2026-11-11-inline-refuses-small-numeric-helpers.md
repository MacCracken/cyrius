# `#inline` refuses the small helpers numeric kernels are made of (more than 2 parameters, a pointer parameter) — open (performance request) — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane inline, wave 1; commit `c0e370c26`, with the review fix `a1e5ab40f` and the eight defects repaired on the way, `a3c559e4b`, `5fa22aa2d`, `7f47a9fb6`, `c4732136c`, `f36e8ce62`, `7c4d7becf`, `fee323589` and `eedb98be9`. **The filed repro** exits 0 (1 before): all three forms of the check inline, with no warning. **Asks 1 to 4 are in**, by a1, an AGENT DEFAULT (2026-12-19), not the user's decision: up to 6 parameters, `*T` ones included, and a body of up to 64 tokens with `if` / `elif` / `else`, early returns and locals; a method call (`c.at(i)`) and a generic's instance too. pravash's NaN-aware max, upwind difference, depth and column load, pramana's Horner step, sharira's out-pointer vec3 add and clamp, and ushma's range checks and level-gated span each have a row, rebuilt from this file's text; the consumers' own benches were not run. Measured on x86_64, instructions a call, called / inlined / written out: the max 70 / 60 / 54, the Horner step 44 / 26 / 24, the vec3 add 87 / 75 / 69, an `if` range check 54 / 42 / 37. **Not taken:** `#inline(always)`, the filing's alternative. **Still a call, and warned by its reason:** more than 6 parameters, so M6's seven-argument distance helper, and more than 64 tokens, which its two-argument form of 25 lines probably passes (not measured); loops, a postfix `?`, defer, inline asm, a struct parameter, a struct result over 8 bytes, defaults, a variadic fn, locals over 512 bytes, an array with static storage. A fn whose ignored `#inline` compiled still compiles. Rows: tests/tcyr/crossos/inline_numeric_helpers.tcyr (24), tests/gates/codegen/inline_directive.sh axes 2 and 7 (10 mutants), tests/gates/codegen/jump_target_cap.sh (2 mutants). CHANGELOG [6.7.23] § `#inline`, derived accessors, vectors built in registers, IN-12)

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux ELF), 2026-11-11.
**Placement:** 6.7.23 — performance: inlining and struct values (inline lane, wave 1, unit P2; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Discovered:** 2026-11-11, by pravash's Rust → Cyrius port (M2, the shallow-water step).
**Reporter:** pravash 2.0.0 port (`pravash/docs/benchmarks-rust-v-cyrius.md`, M2).
**Severity:** **Low–medium (performance).** Nothing is wrong; the helpers simply stay calls.

## Summary

A shallow-water step on a 32 × 32 grid takes **221 µs in Cyrius against 30.7 µs in Rust** (7.2×). The step is
written on f64 locals and raw loads, as the language's performance notes advise. What remains is calls: per cell it
calls about 30 small helpers, none more than a few operations long. Each was marked `#inline` to try it, and the
compiler declined every one:

```text
warning:src/mathx.cyr:54:1: #inline ignored: body exceeds 32 tokens
warning:src/column.cyr:75:5: #inline ignored: pointer (*T) parameter
warning:src/shallow.cyr:225:1: #inline ignored: fn takes more than 2 parameters
```

The helpers are:
- **`_pv_max(x, y)`,** Rust's NaN-ignoring `f64::max`: three comparisons, 36 tokens;
- **an upwind difference** `(f, i, vel, stride, inv_dx)`: five parameters, two loads, a branch;
- **a depth** `(sh, ground, k)`: three parameters, two loads, a max;
- **a column's unchecked load** `c.at(i)`, a method on a `*PvColumn`.

Writing them out by hand works. pravash's `total_volume` went from 14.6 µs to 4.75 µs, 3.1×, once its two
helper calls per cell became inline code. But hand-inlining a 300-line kernel, and keeping it Rust's operation
order, is error-prone. Kernels of this shape are the rest of pravash: the SPH pair loops, the grid stencils, MPM's
transfers.

## Ask

Let `#inline` take more of these. In order of payoff here:
1. **More parameters:** up to 6, say. The rule could be on the body's size alone.
2. **A larger body limit,** about 64 tokens, so a three-branch `max` fits.
3. **`*T` parameters,** for methods on a pointer receiver.

Or an `#inline(always)` that skips the heuristics and is the author's responsibility. The before numbers are
pravash's `tests/pravash.bcyr` rows `shallow_step/*` and `shallow_volume/*`.

## Also needed: ushma (2026-11-12, cyrius 6.7.18): a fourth refusal, `if` and `var`

ushma's port hits a refusal this file doesn't list: **`#inline ignored: body has control flow or a var
declaration`**. It declines a body of 2 parameters and about a dozen tokens, inside the three limits above, for one
`if` or one local:

```text
warning:<source>:8:1: #inline ignored: body has control flow or a var declaration
warning:<source>:15:1: #inline ignored: body has control flow or a var declaration
```

**Where it costs** (ushma 2.0.0, `ushma/docs/benchmarks-rust-v-cyrius.md`, M1):
- **Range checks.** Every fallible function opens with one "finite and above a bound" check per argument. Written as
  an `if` around a call to an `is_finite` helper, three of them cost 21 ns; as one `if` in one fn, 12 ns; rewritten as
  the single expression `(x > b) & (x < INF)`, which `#inline` takes, 6 ns (the harness floor subtracted). The rewrite
  took ushma's thermal diffusivity from 33 to 16 ns (Rust 4.49), its Biot number from 29 to 15 (3.99) and its
  parallel resistance from 47 to 31 (9.28).
- **Level-gated spans.** `if (sakshi_get_level() >= SK_DEBUG) { sakshi_span_enter(name, len); }` has no single
  expression form, so each instrumented function pays 7 ns for its enter and exit with DEBUG off: 7 of
  `ideal_gas_pressure`'s 24 ns (Rust 9.58).

The expression rewrite works only for a predicate. A guard with an early return, a NaN-aware max (pravash's `_pv_max`
above) or a check that calls something has no branch-free form.

**Repro:** `repros/2026-11-11-inline-refuses-small-numeric-helpers-if-var.sh` builds the same check three ways (an
`if`, a local, one expression), confirms the three agree on 2.0 and NaN, and **exits 1 while the first two are
refused**. Run on cyrius 6.7.18, x86_64, 2026-11-12: exit 1, both warnings above.

**Ask (4):** let `#inline` take a body with `if` / `else`, early `return`s and local `var`s, inside the size limit:
each `return` a jump to the end of the inlined block, each local a slot in the caller's frame. With pravash's 1–3,
ushma's checks and span gates would inline as they are written.

### pravash M6 part a (2026-11-12)

The rigid-body coupling's distance loops call a signed-distance helper per particle:
- **The first form:** seven arguments (a shape pointer, the point, the body centre). `#inline` declines it: "fn takes
  more than 2 parameters".
- **The two-argument form:** a per-body context and the point. It is declined too: "body exceeds 32 tokens"
  (a sphere and a box branch, 25 lines).

Pinned to one core, on `drag_from_particles` over 625 particles:

| Form | Time | Rust 1.3.0 |
|---|---|---|
| the seven-argument call | 18.2–18.7 µs | 1.52 µs |
| the two-argument call (shipped) | 11.9–12.1 µs | |
| the distance written into the loop by hand | 9.7–9.9 µs | |

A two-argument call, declined, still costs 1.13× the hand-inlined loop. pravash ships it rather than a third copy of
the formula.

### pramana M2 part a1 (2026-11-15)

pramana's port of fdlibm's erf and erfc evaluates five polynomials of 6–9 terms, each in Rust's nested Horner order.
The natural helper for a step is three scalars, `c + s * acc`:

```text
warning:src/special.cyr:30:1: #inline ignored: fn takes more than 2 parameters
```

Pinned to one core, 1,024,000 calls a row, against 1.3.0's own fdlibm (glibc's exp) on the same arguments:

| Row | the step as a 3-argument call | the steps written out (shipped) | Rust 1.3.0 |
|---|---|---|---|
| erf, \|x\| < 0.84375 (10 steps, one division) | 65–66 ns | 47–48 ns | 3.6–3.7 ns |
| erf, 0.84375 ≤ x < 1.25 (12 steps) | 85–87 ns | 55–56 ns | 5.2–5.3 ns |
| erfc, 1.25 ≤ x < 2.857 (16 steps, two exps) | 194–196 ns | 157 ns | 21.0 ns |

Writing the 40 steps out took 18–38 ns off every row, and the bits are the same (28,290 golden rows at 0 ulp either
way). pramana ships the written-out form, which keeps Rust's order visibly, so it doesn't wait on this. Ask (1) would
have given the same result without the rewrite. The rest of the gap is the f64 code itself: the rational kernel alone
is about 40 ns against Rust's 2.5 (the bench loop alone is 4–8 ns against 1.0–1.2), which is not an inlining
question.

## Also measured: sharira (2026-12-02, cyrius 6.7.18): no out-pointer vector helper can inline

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; probe P9, `sharira/scripts/probes/p9_cost.bcyr`) writes glam's vector,
quaternion and matrix operations as out-pointer helpers over packed f32 records:

```cyrius
fn _shar_v3_add(out: *SharVec3, a: *SharVec3, b: *SharVec3) { … }   # every input read before any output written
```

The out-pointer form is the safe one. A struct returned by value goes through the hidden return pointer, and stored
into a field it meets the open field-store miscompile (`issues/archived/2026-11-09-field-store-of-struct-call-copies-a-field-argument.md`).
But each such helper has three parameters, at least two of them `*T`, so `#inline` refuses all of them on both counts.
P9 mapped what `#inline` does take: one `return` expression of at most 32 tokens, at most 2 parameters, none of them
`*T`.

**Measured** (`taskset -c 3`, x86_64, 10⁶ calls; the loop floor is 2–3 ns):

| Helper | ns |
|---|---|
| `x * x + y`, a plain fn | 5 |
| the same with `#inline` (accepted) | 2, the floor |
| `vec3 add (out, a, b)`, a plain fn (refused: 3 parameters, `*T`) | 6 |
| `vec3 add (acc, a)`, a plain fn (refused: `*T`) | 6 |
| `_shar_clamp`, Rust's NaN-semantic clamp (refused: 3 parameters, a `var`, two `if`s) | 7 |

So a call costs about 3 ns. For sharira that's small: forward kinematics makes three helper calls per bone, about
10 ns of a bone's 173. The arithmetic is the rest (sharira's section of
`issues/archived/2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md`).

**No new ask.** Asks 1 and 3 above (more parameters, `*T` parameters) would take every one of these helpers, whose
bodies are straight-line field loads and stores (`out.x = a.x + b.x; out.y = …; out.z = …;`), and ushma's ask 4 would
take the clamp. For sharira this ranks below the float codegen.
