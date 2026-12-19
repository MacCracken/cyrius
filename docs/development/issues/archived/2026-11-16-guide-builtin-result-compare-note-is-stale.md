# The guide's 6.6.10 note says a compare of builtin results is an integer compare of the bits; at 6.7.18 it is IEEE — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane fe, wave 1; commits `2bbfc8f2f`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § Front end — duplicate fields, struct redefinition, f64 truth tests, `#must_use` with `?`)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-11-16, against `docs/guides/cyrius-guide.md` at that
release. The repro exits 1.
**Placement:** 6.7.20 — repair release 2 (fe lane, wave 1, unit F2; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-11-16, by rasayan's Rust → Cyrius port (M0 step 9, probe 12, trap 11;
`rasayan/docs/development/port-parity.md` §3).
**Reporter:** rasayan 2.0.0 port.
**Severity:** **Low.** Documentation only; the compiler is right.
**Affects:** `docs/guides/cyrius-guide.md` ("Float builtin results in arithmetic (6.6.10)").

## Summary

The note says: "The result is still not a typed *value*: `==`, `!=`, `<` … on builtin results remain INTEGER compares
of the bit patterns (so `f64_neg(z) == z` is 0 for z = 0.0, and `f64_neg(a) < f64_neg(b)` is wrong for negative
values — compare with `f64_lt` / `f64_gt` / `f64_eq` / `f64_le` / `f64_ge`)".

At 6.7.18 both examples are IEEE compares: `f64_neg(z) == z` is **1** for z = +0.0 (−0 == +0), and `f64_neg(1.0) <
f64_neg(2.0)` is **0** (−1 < −2 is false) — the same answers as with each result bound to a `: f64` local first. A
reader who trusts the note rewrites correct compares through `f64_eq` / `f64_lt`, or distrusts code that is right.

## Reproduction

[`repros/2026-11-16-guide-builtin-result-compare-note-is-stale.sh`](../repros/2026-11-16-guide-builtin-result-compare-note-is-stale.sh)
(it reads the guide from
`docs/guides/cyrius-guide.md` there):

```sh
bash docs/development/issues/repros/2026-11-16-guide-builtin-result-compare-note-is-stale.sh; echo $?
# f64_neg(+0.0) == +0.0: 1 (IEEE 1, the note says 0); f64_neg(1.0) < f64_neg(2.0): 0 (IEEE 0)
# guide note present: 1 (…/cyrius-guide.md)
# repro: DEFECT PRESENT (the compares are IEEE; the guide says they are integer compares)
# 1
```

## Proposed fix

Replace the sentence with the 6.7.18 behaviour (and the release that changed it): a compare whose operands are float
builtin results is an IEEE compare. Keep the advice that matters still — `var x = f64_sqrt(u);` declares an untyped
`x`, so bind a result to a `: f64` local before later arithmetic on it.

## Consumer-side workaround

None needed in code. rasayan keeps the documented safe form anyway (bind a builtin's result to a `: f64` local before
an operator or comparison: CLAUDE.md, f64 hygiene).

## bhava (2026-12-09)

bhava (Rust 2.1.0 → Cyrius 3.0.0, emotion and personality) computes in f32 first. The compares in the repro are IEEE
because their arguments are typed f64. With other arguments the note's two examples are still the integer compares it
describes, so the replacement the fix proposes ("a compare whose operands are float builtin results is an IEEE
compare") would be wrong for them. Measured on cyrius 6.7.18, the same on x86_64 ELF, aarch64 (qemu-aarch64) and PE
(wine). `x` is an f32, `w`, `e` and `h` are f64, and an untyped argument is bound
`var u = load64(&v);` from a typed `v`, or `var z = 0;` for +0.0's bits:

| Compare | Values | Result | IEEE | Diagnostic |
|---|---|---|---|---|
| `f32_from(0.5) < x`; `f32_from(0.0) < x`; `(f32_from(0.5)) < x` | x = −1.0 | 1 | 0 | none |
| `-f32_from(0.5) < x` | x = 0.25 | 0 | 1 | none |
| `f32_from(-0.5) < f32_from(-0.25)` | | 0 | 1 | none |
| `f32_from(-0.0) == z`, `z: f32` | z = +0.0 | 0 | 1 | none |
| `f64_neg(z) == z`, z untyped | z = +0.0 | 0 | 1 | none |
| `f64_neg(a) < f64_neg(b)`, a and b untyped | a = 1.0, b = 2.0 | 1 | 0 | none |
| `f64_floor(u) < e`, u untyped | u = −1.5, e = −1.75 | 0 | 1 | *comparison mixes f64 and integer operands* |
| `f64_add(w, u) < h`, u untyped | w = u = −1.0, h = −1.5 | 0 | 1 | the same |
| `f64_add(u, w) < h` | the same | 1 | 1 | none |
| `f64_from(u) < e`, u untyped | u = −2 (an integer), e = −1.5 | 1 | 1 | none |
| `f32_to(u) < e`, u untyped | u = −1.0's binary32, e = −0.5 | 1 | 1 | none |
| `f64_floor(w) < e`; `f64_neg(a) < f64_neg(b)`, `a, b: f64` | as above | IEEE | | none |

The two `f64_neg` rows on untyped arguments are the note's own examples, and they give the note's answers. The
`f32_from` rows are how an f32 port writes a constant on the left, `f32_from(c) < x`, and nothing warns. Inside
arithmetic each of these results is a float operand, as the note says: `a * f32_from(2.0) < b` compares floats.

**Why, read at 6.7.18.** 6.6.10's float-builtin result flag (`src/frontend/parse/expr/stamp.cyr:301`, "option D")
marks a result instead of typing it. `_FBR_MARK` (:325) keeps the type the last argument left only when it is the
builtin's own float type, and `_PLOGIC_ATOM`'s comparison arm (`src/frontend/parse/expr/pexpr.cyr:281`) reads that
type, not the flag. The comment above the flag says this is by design: "a builtin-vs-builtin `<` stays an INTEGER
compare (wrong for negative values); the guide says so", because 41 ecosystem sites compare those bit patterns on
purpose. `f32_from`'s arm sets the result's type to 0 (`src/frontend/parse/expr/intrin.cyr:862`) and `f32_to`'s to f64
(:863).

**Text the fix could write instead.** "As a comparison's left operand, a float builtin's result is an IEEE compare only
when its last argument is a float of the builtin's result type, a typed one or a float literal (`f64_floor(w) < e`
with `w: f64`, `f64_neg(a) < f64_neg(b)` with `a, b: f64`), and always for `f64_from` and `f32_to`. Otherwise it
compares the bit patterns as integers: with untyped `z`, `a` and `b`, `f64_neg(z) == z` is 0 for z = 0.0 and
`f64_neg(a) < f64_neg(b)` is wrong for negative values, and `f32_from(c) < x` is always an integer compare. Bind the
result to a `: f64` or `: f32` local first."

**bhava meanwhile.** Bind a builtin's result to a typed local before it is a comparison's whole left operand
(`bhava/CLAUDE.md`, "Call results as operands"); `bhava/scripts/gen_f64.py --check` refuses the form. Probe P0 pins it
on the three targets (`bhava/scripts/probes/p0_forms.cyr`: P0F-03.06–.09, the `f32_from` forms, wrong and silent;
P0F-03.10–.14, `f32_from` inside a chain, right; P0F-04.01–.22, 18 f64 builtins with typed arguments, right).
