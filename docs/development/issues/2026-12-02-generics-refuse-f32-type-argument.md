# Generics refuse `f32` as a type argument, so one source cannot serve both float precisions — open

**Status:** 🟡 **OPEN** — feature request, verified on cyrius 6.7.18 (x86_64), 2026-12-02.
**Placement:** 6.7.21 — the frontend repairs (picked at the 6.7.21 open, 2026-12-14, under the user's D1 — two proposals and the roadmap's 25 – 30 repairs; the agent's pick a1; was: unpinned — 6.x-line backlog a generics extension) — never 7.x.
**Discovered:** 2026-12-02, by jantu's Rust → Cyrius port (probe P0, `jantu/scripts/probes/p0_f32.cyr -D P0_F32_GENERIC`;
port plan §0.3, ledger L5).
**Severity:** Low–medium. Nothing is wrong; a library that serves both precisions must generate one tier from the
other.
**Related:** `archived/2026-10-10-generic-call-f64-result-untyped.md` (6.7.9: "An `f32` is not a type
argument (nor a return type)"); `archived/2026-10-19-6715-behaviour-changes-beyond-the-decisions-text.md` (GN-7,
D8 (a): the refusal's message); `2026-11-15-f32-returns-consts-and-f16.md` (the `: f32` return a `T` result needs).

## Summary

```cyrius
fn p0_twice<T>(x: T): T { var r: T = x + x; return r; }
fn p0_generic(): i64 { var a: f32 = 1.5; var b: f32 = p0_twice<f32>(a); return load32(&b); }
# error: unknown type 'f32' as a type argument
```

`f64` and the integer types are accepted. jantu 2.0.0 ships an f32 tier with 1.2.0's types, and 2.1.0 adds an f64
tier with the same formulas (its ADR 005). With `f32` refused, the f64 tier cannot be a generic instance.

## What the port does meanwhile

The f32 tier is written by hand to a set of conventions:
- literals as `f32_from(<decimal>)`;
- results as bits in an `i64`, marked `# f32`;
- transcendentals through `_jnt_cr_<fn>f`.

`jantu/scripts/gen_f64.py` rewrites each f32 module, test and bench into its f64 twin, and refuses anything outside
the rules. Probe P11 shows it works on a real module (`jantu/docs/development/port-parity.md` §4.7): stress.rs's numeric
surface, its tests and its bench give 0 differences in both tiers against their models, on three targets.

The cost is a second source of truth: a transform script, a second bundle (`[lib.f64]`), and comments that the
transform rewrites along with the code.

## Ask

Accept `f32` as a type argument wherever `f64` is accepted. Arithmetic and comparisons on a `T` value should be typed
by the argument, and a `T` return should come back as the argument's type. That part depends on `: f32` returns
(issue 2026-11-15-f32-returns-consts-and-f16). jantu would then replace `gen_f64.py` with generic functions
instantiated at both precisions.

## A second consumer: sharira (2026-12-02, cyrius 6.7.18), and a function defined differently at each precision

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L5) has the same plan as jantu: 2.0.0 ships an f32 tier with
1.2.0's types, and 2.1.0 a generated f64 tier (its ADR 005). Its `sharira/scripts/gen_f64.py` is jantu's transform,
with one extension. sharira 1.2.0 computes allometry's power laws, the bridges and the bioenergetics coupling in f64.
So the f32 tier has f64 islands, and the transform must leave them alone: an island calls the f64 tier's own names,
which no rule renames.

Still refused on 6.7.18, with this message in full:

```text
error:<source>:2:62: unknown type 'f32' as a type argument (a type argument is a struct, i8/i16/i32/i64, f64, or a
type parameter in scope)
```

**One thing for the design.** A port of glam can't be one generic body, because glam defines `slerp` differently at
each precision. f32 `Quat::slerp` uses `acos_approx`, a 7-degree polynomial (DirectXMath's `XMScalarAcos`), and f64
`DQuat::slerp` uses the true `acos` (glam `src/f64/math.rs:116`). sharira's transform keeps a table of hand-written
f64 twins for such functions (`EXCEPTIONS`, with `slerp` joining at M1b). Generics over `f32` would need the same
escape: a per-type specialization, or a `T`-dependent constant or function, so that one source can still say
"the polynomial at f32, the true function at f64".

**Ask.** As above, with a way to specialize one function for one type argument.
