# f32 as a first-class type for GPU-facing code: `fn f(): f32` and `const K: f32` are refused, and there are no f16 helpers — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane flang, wave 3; FL-10 – FL-13, FL-15 and FL-17 – FL-19, commits `42543d8c0`, `b9fa73296`, `012b3712e`, `83168a170`, `d83cd91e5`, `031d40880`, `b2edfc4c0`, `f9cb7d945`, with the review fixes `abbbcdd4f`, `deb52d574`, `bcfaf508a`, `777349add`. All three requests are in. **1:** `fn half(x: f32): f32` compiles for a fn, a method, a trait member and a `const fn`, and an element of `: (f32, i64)` is an f32, so `half(x) * x` and `var r = half(x);` are f32 arithmetic (D20, the user's, 2026-12-19). **2:** `const K: f32 = 0.99;` is an f32 constant, `: f32` the only annotation a const takes (D21, the user's, 2026-12-19); the literal suffix `0.99f`, the request's other spelling, was not added. Its literal, like every decimal literal stored into an f32, is rounded once from its digits (D3, the user's, 2026-12-19). **3:** `f16_from(x: f32)` answers the nearest binary16's pattern, ties to even, and `f16_to(h): f32` is exact; they are functions of `lib/math.cyr`, where the request says builtins, and give the same bits on every target. sharira's ask is items 1 and 2. Rows: tests/tcyr/crossos/f32_literal_once.tcyr, f32_return.tcyr, f32_const.tcyr, f16_convert.tcyr (exhaustive) and operator_float_result.tcyr, const_checked.sh F1 – F16, FM3 and FM4, and type_name_refused.sh ret_f32, which runs now. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — feature request, verified on cyrius 6.7.18 (x86_64), 2026-11-15.
**Placement:** 6.7.23 — floats: f32, fma and float text (flang lane, wave 3, unit F2; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D3 — Yes, every decimal literal stored into an f32 rounds once.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D20 — Yes, f32 is a return type everywhere f64 is.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D21 — `const K: f32 = 0.99;`.
**Discovered:** 2026-11-15, by soorat's Rust → Cyrius port, probes P1–P3:
- the probes: `soorat/scripts/probes/math/tests/p2_math.tcyr`, `p1_layout.tcyr`;
- the write-up: `soorat/docs/development/port-parity.md` §1.1–1.3, conversion ledger L8.

**Reporter:** soorat 2.0 port (`soorat/docs/development/soorat-port-plan.md` §10). ranga and pravash hit the
same ground (`ranga/src/composite.cyr`'s `_rg_f32_*` helpers; pravash's `PackedParticles`).
**Severity:** Low to medium. Everything is expressible today, but every GPU-facing library pays a boilerplate
tax, and the workarounds hide the f32 type from the compiler.

## Summary

soorat is a renderer: its math is f32 because the GPU's is. P2 ported soorat's whole `math_util` to Cyrius f32
and got **15,318 values bit-identical** to Rust. So the arithmetic is right; the gaps are in the type
surface:

| Gap | Today | Workaround soorat uses |
|---|---|---|
| `fn f(): f32` | refused | return the binary32 bits in an i64; the caller must know they are f32 |
| `const K: f32 = 0.99;` | refused ("a const takes no type annotation") | `var K = 0x3F7D70A4;`, the bits from rustc, because `f32_from(0.99)` rounds twice (the open `2026-11-12-no-f32-decimal-parse.md`) |
| an f32 left operand reads the right operand's low 32 bits | warns only under `--bounds` | every operation through a helper with `: f32` parameters (`fa`, `fs`, `fm`, `fd`), as ranga does |
| binary16 | no `f16_from` / `f16_to` | hand-written conversion (round to nearest even, subnormals, ±inf, NaN) for HDR environment maps |

## Request

1. Allow `: f32` as a **return type**. The value is returned in the low 32 bits, typed, so the caller's
   expression is f32 arithmetic without a helper.
2. Allow an **f32 constant**: `const K: f32 = 0.99;`, rounded once from the decimal (this needs the decimal →
   f32 parse of the open issue above), or an f32 literal suffix (`0.99f`).
3. Two builtins, `f16_from(f32) -> u16 bits` (round to nearest even) and `f16_to(u16) -> f32`, as
   `f32_from` / `f32_to` do for f64 → f32.

## Close

soorat's `mathx` can drop its bit-pattern constants and its `: f32` helper wrappers. soorat's P2 replay stays
bit-identical (`soorat/scripts/probes/math/p2_compare.py`).

## Also needed: sharira (2026-12-02, cyrius 6.7.18)

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L6) is f32 throughout, as soorat and jantu are. In 1.2.0's
library code, 32 functions return `f32`, 21 of them public, and 9 named constants are `f32` (`C_ECC`,
`DEFAULT_FATIGUE_RATE`, `DEFAULT_RECOVERY_RATE`, `TENDON_STRAIN_AT_MAX_FORCE`, …). Its vector layer returns nothing
by value: every glam operation writes through an out pointer, so items 1 and 2 cover what remains.

Probe P0 (`sharira/scripts/probes/p0_lang.cyr`, run with `-D` in every gate) pins both refusals on 6.7.18:
- `fn f(x: f32): f32` gives *type 'f32' cannot be a fn return type*;
- `const K: f32 = 0.5;` gives *a const takes no type annotation*.

**Meanwhile** (`sharira/CLAUDE.md`, port plan §0.3):
- every f32 result is its bits in an `i64`, which the caller binds with `var r: f32 = …`;
- every f32 constant is a typed global generated from the Rust source, its literal parsed once and checked against
  the correctly rounded value (D9: none of 1.2.0's 406 float literals double-rounds through `f32_from`).

The cost is a convention the compiler can't check. With `half(x: f32): i64` returning its f32 result's bits, and
`x: f32` = 3.0:
- `var r = half(x);` with no `: f32` binds the bits as an integer;
- `r * x` is then an integer multiplication, 1152903912420802560, with no warning;
- `x * r` warns (*f32 arithmetic with a non-f32 right operand*), and reads r's low 32 bits as the f32 they are.

sharira's f64 tier is generated, so this shows in its 2.1.0 API too: an f64 function returns a typed `: f64`, and its
f32 twin returns an `i64`.

**Ask.** As soorat's items 1 and 2. When `: f32` returns land, sharira changes its f32 API from `i64` to `: f32` in a
2.x release, with a migration note (its ADR 002).
