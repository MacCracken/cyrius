# `if (x)` and `!x` on an f64 compile without a diagnostic and test the bits, so −0.0 is true — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane fe, wave 1; commits `f227ab299`, `f02e06f70`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § Front end — duplicate fields, struct redefinition, f64 truth tests, `#must_use` with `?`)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-11-16. The repro exits 1.
**Placement:** 6.7.20 — repair release 2 (fe lane, wave 1, unit F2; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-11-16, by rasayan's Rust → Cyrius port (M0 step 9, probe 12; `rasayan/docs/development/port-parity.md`
§3). ushma's probe 12 measured the same and recorded it without filing.
**Reporter:** rasayan 2.0.0 port (a coding rule covers it: rasayan's CLAUDE.md, "Never test an f64 for truth").
**Severity:** **Low–Medium.** Nothing warns, and the answer is wrong for exactly one value a numeric library meets
often: −0.0, which every product with a negative zero factor, every `-x` of a zero and every serde `-0.0` produces.
**Affects:** cycc 6.7.18 (every target: the test is on the 64-bit word).

## Summary

The f64 hygiene diagnostics at 6.7.18 catch every mix of an f64 with an integer that rasayan's probe 12 tried
(*integer arithmetic with an f64 right operand*, *an integer stored into an f64/f32 slot keeps its integer bits*,
*comparison mixes f64 and integer operands*). A truth test of an f64 is the one that passes silently: `if (x)` and
`!x` on a typed `f64` test the word for non-zero, so `-0.0` (`0x8000000000000000`) is true and `!(-0.0)` is 0, where
`x != 0.0` and `x == 0.0` say it is zero. A port that transcribes Rust's `if x != 0.0` as `if (x)` gets the wrong
branch on −0.0 and nothing says so.

## Reproduction

[`repros/2026-11-16-f64-truth-test-is-not-diagnosed.sh`](../repros/2026-11-16-f64-truth-test-is-not-diagnosed.sh) (filed as
`repros/2026-11-16-f64-truth-test-is-not-diagnosed.sh`), from the repo root:

```sh
bash docs/development/issues/repros/2026-11-16-f64-truth-test-is-not-diagnosed.sh; echo $?
# -0.0 == 0.0: 1, if (-0.0): 1, if (!-0.0): 0
# diagnostics on the truth tests: 0
# repro: DEFECT PRESENT (an f64 truth test compiles silently and tests the bits)
# 1
```

## Proposed fix

Diagnose it like the other f64 traps: *a truth test of an f64 tests its bits (−0.0 is true); compare with 0.0*, for
`if (x)`, `while (x)`, `!x`, `x && …` and `x || …` where `x` is typed `f64` (or `f32`). An IEEE truth test (`x !=
0.0`) would be the other choice, but it changes what existing code computes; the warning does not.

## Consumer-side workaround

rasayan's rule (CLAUDE.md, f64 hygiene): never test an f64 for truth; compare explicitly (`x != 0.0`, `x == 0.0`).
Reviews check it, since the build cannot.

## bhava (2026-12-09)

bhava (Rust 2.1.0 → Cyrius 3.0.0, emotion and personality) computes in f32 first, and measured the f32 forms and the
truth of an expression. Each is silent and wrong. Every build is warning-free, and the results are the same on x86_64
ELF, aarch64 (qemu-aarch64) and PE (wine) on cyrius 6.7.18. `a`, `b` and `x` are f32 parameters, `d` and `e` f64, `n`
an i64; "Rust" is the `!= 0.0` test the form transcribes.

| Form | Values | Result | Rust |
|---|---|---|---|
| `if (x)` | x = −0.0 | taken | not taken |
| `return !x`; `if (!x)` | x = −0.0 | 0; not taken | 1; taken |
| `while (x)` | x = −0.0 | one pass | none |
| `if (a * b)` | a = −1, b = 0 | taken | not taken |
| `while (a - b)` | a = −0.0, b = 0 | one pass | none |
| `for (var i = 0; a * b; i = i + 1)` | a = −1, b = 0 | one pass | none |
| `if (a * b && n > 0)`; `if (n > 0 && a * b)` | a = −1, b = 0, n = 1 | taken | not taken |
| `if (n > 0 && -x)` | x = +0.0, n = 1 | taken | not taken |
| `return x \|\| n` | x = −0.0, n = 0 | 1 | 0 |
| `return d * e \|\| n` | d = −1, e = 0, n = 0 | 1 | 0 |

`if (n > 0 && a * b == f32_from(0.0))` is right: a written comparison is a float compare. A diagnostic that judges a
typed f64 or f32 *name* would miss most of these; it has to judge the type of the value tested, as a condition and as
an operand of `&&`, `||` and `!`.

The test also reads an f32's whole 8-byte slot, not its binary32. With `hi: i64` = 0x100000000 and `var up: f32 = hi;`
(an integer variable stored into an f32 keeps its whole word, with no warning), the f32 compare `up == f32_from(0.0)`
is 1, but `if (up)` is taken. So the issue's other choice, an IEEE truth test, has to read the low 32 bits at f32.

**Root cause, read at 6.7.18.** A condition with no comparison operator (`ECONDCMP`, `src/frontend/parse/ctrl.cyr:32`)
tests the word for zero (`ETESTAZ`, :50) whatever the value's type. `&&` and `||` (`_PLOGIC_AND` and `PCMPE`,
`src/frontend/parse/expr/pexpr.cyr:325` and :365) compare each operand's word with 0, and `!` (`_bx_factor_tok`,
`src/frontend/parse/expr/intrin.cyr:790`) is `e == 0` on the word; its comment says that an f64 operand "is tested by
its raw bits, as `if (x)` tests it". The only type test at these sites is 6.7.6's u128 hook, `_w128_truth`
(`src/frontend/parse/expr/wide.cyr:614`), which each of them calls; a float test, a warning or a compare at the value's
width, fits beside it.

**bhava meanwhile.** Never test a float for truth (`bhava/CLAUDE.md`, "Float hygiene"), and
`bhava/scripts/gen_f64.py --check` refuses a float tested for truth, a chain's too, in every tier and shared file.
Probe P0 pins the forms on the three targets (`bhava/scripts/probes/p0_forms.cyr`, P0F-06.01–.13, with the issue's
`if (d)` as P0F-06.12).
