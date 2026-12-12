# A closure's captured `f64` is an untyped word in arithmetic: `k * x` multiplies the bit patterns — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane parse, commits `c24968237`, `7f0c7b808`, `a4f87eaf3`, `0f62a476a`, `f99490d2f`; no 6.7.19 decision — the issue's ask, carry the capture's declared type, is the operand twin of 6.7.16's D3, "binds f64, like the local it captures", and for `*(&k)` 6.7.16's D70, "f itself, with f's type"): a captured `f64` / `f32` (a local or a parameter) is that float in the closure body — `_CL_CAP_OPTYPE` stamps the enclosing slot's snapshot type — so `k * x`, `x * k`, `k + x`, `k - x`, `k / x`, every comparison, `-k`, `var y = k;` (an f64), `var h: f32 = k;` and `*(&k)` compute the float, nested closures included. The filed repro (with `cyrius build`'s [deps] prelude) prints 0x3fe8000000000000 for both closures and exits 0 with no warning (it printed 0x0 WRONG, exit 1, two warnings) on x86_64, aarch64 (qemu-aarch64 and pi), cx (cxvm), PE (wine and cass), Mach-O arm64 (ecb) and Mach-O x86_64 (ach); bhava's f32 table (`k + x`, `k - x`, `k * x`, `k / x`, `k < x`) computes the float, so the silent f32 forms are gone. pramana's rule (copy into a typed local) keeps working and is no longer needed; a closure parameter is still untyped, so `|x| k * x` with x the raw parameter warns "f64 arithmetic with a non-f64 right operand" (bind `var xf: f64 = x;`). Met beside it and fixed: a captured float-initialised variable's negation warns kind 3, as in its fn (`7f0c7b808`); a captured name's dyn-source fix-it names its type (`a4f87eaf3`); and, from the review, `*(&b)` of a captured bool is b (`0f62a476a`) and a captured narrow integer is read, and `*(&n)` stored, at its width (`f99490d2f`, 6.7.16's D21). Rows: tests/tcyr/crossos/closure_captured_float_operands.tcyr (40; 14 passed before), tests/gates/diagnostics/f64_int_mix_warn.sh axes 21 (the filed repro verbatim + 14 rows) and 22, address_of_pointer_param.tcyr (73, incl. the captured f64 and bool rows), address_of_pointer_param.sh R5e, closure_capture_narrow_scalar.tcyr W1 - W10, dyn_checked.sh F4a - F4p. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-11-15.
**Discovered:** 2026-11-15, by pramana's Rust → Cyrius port (M0 step 9, probe P3;
`pramana/docs/development/port-parity.md` §6.2).
**Reporter:** pramana 2.0.0 port (filed with no stand-in: a coding rule covers it, `pramana-port-plan.md` §8.3, §10).
**Severity:** **Medium.** It computes a wrong answer with only a warning, in the form a numerical library reaches for
first: a closure over a parameter (`|x| k * x` for Monte Carlo integrands, MH targets, Gibbs conditionals).

## Summary

Inside a capturing closure, a captured `var k: f64` reads as an untyped word when it is an arithmetic operand:
- `k * x` (the capture on the left) is an **integer** multiply of the two bit patterns. 3.0 × 0.25 gives the bits
  `0x0`, under the warning *integer arithmetic with an f64 right operand*;
- `x * k` (the capture on the right) gives the right value, 0.75, but warns *f64 arithmetic with a non-f64 right
  operand*.

The guide (6.7.16, its D3) says a captured f64 binds `T = f64` when it is passed as a generic argument, so arithmetic
is the one place the capture loses its type. Copying it into a typed local first (`var kf: f64 = k;`) is right and
warning-free.

## Reproduction

[`repros/2026-11-15-closure-captured-f64-is-untyped-in-arithmetic.cyr`](repros/2026-11-15-closure-captured-f64-is-untyped-in-arithmetic.cyr),
from the repo root:

```sh
cyrius build docs/development/issues/repros/2026-11-15-closure-captured-f64-is-untyped-in-arithmetic.cyr /tmp/capf
# warning:<source>:31:28: integer arithmetic with an f64 right operand
# warning:<source>:36:28: f64 arithmetic with a non-f64 right operand
/tmp/capf; echo "exit=$?"
# (|x| k * x)(0.25), k = 3.0 = 0x0   WRONG, want 0x3fe8000000000000
# (|x| x * k)(0.25), k = 3.0 = 0x3fe8000000000000
# exit=1
```

## Ask

**Carry the capture's declared type into the closure body**, so a captured `f64` is an `f64` operand, as a local or
a parameter is. Failing that, make the left-operand case an error rather than a warning: it never computes what the
source says.

## Meanwhile

pramana's rule (its port plan §8.3, CLAUDE.md "Float hygiene"): inside a closure, copy every captured f64 into a typed
local before using it. Its `cyrius test` must be warning-free, so the warning catches a missed copy. Probe P3 measured
the closure forms against `callptr` with a context word: every form costs the same within 1–3 ns, and the
function-pointer-plus-context form (pramana's D7) needs no such rule.

## bhava (2026-12-09)

bhava (Rust 2.1.0 → Cyrius 3.0.0, emotion and personality) computes in f32 first. At f32 the left-operand case has no
warning: a captured `var k: f32` left of `+`, `-`, `*`, `/` or `<` is an integer operand, and the build is silent. So at
f32 there is no warning to catch a missed copy, which pramana's rule above relies on.

The issue's repro with every `f64` written `f32`, x = 0.1 and the right value 0x3E99999A (3.0 × 0.1 in binary32) prints
one warning, at the `x * k` closure (*f32 arithmetic with a non-f32 right operand*), and then:

```text
(|x| k * x)(0.1), k = 3.0 = 0xf82a66673400000   WRONG, want 0x3e99999a
(|x| x * k)(0.1), k = 3.0 = 0x3e99999a
```

The wrong value is the 64-bit integer product of the bit patterns 0x40400000 and 0x3dcccccd, kept whole in the f32's
8-byte slot. The other operators, each in a build of its own with no diagnostic, with the closure binding
`var xf: f32 = x;` and returning `load64(&r)` of `var r: f32 = <form>;` (the compare returns 0 or 1):

| Form | k, x | Result | Right |
|---|---|---|---|
| `k + xf` | 3.0, 0.1 | 0x7e0ccccd (about 4.7 × 10^37) | 0x40466666 |
| `k - xf` | 3.0, 0.1 | 0x02733333 | 0x4039999a |
| `k / xf` | 3.0, 0.1 | 0x00000001 (the integer quotient) | 0x41f00000 |
| `if (k < xf)` | −1.0, 0.5 | 0 | 1 |

Copied into a typed local first (`var kf: f32 = k;`), `kf * xf` and `kf < xf` are right, with no warning. At f64 the
compare is an integer compare as well, but it warns: with `k: f64` = −1.0 and x = −0.5, `k < xf` is 0 (IEEE 1), under
*comparison mixes f64 and integer operands*. All of this was measured on cyrius 6.7.18, the same on x86_64 ELF, aarch64
(qemu-aarch64) and PE (wine).

**Root cause, read at 6.7.18.** `_CL_CAP_OPTYPE` (`src/frontend/parse/expr/closure.cyr:299`) types a capture's read
only for a typed pointer or an inline aggregate, so a captured f64 or f32 is an untyped word. The f64 forms warn only
because their right operand is an f64: kind 2 (`_INT_F64_MIX`, `src/frontend/parse/expr/pexpr.cyr:249`) and kind 0 in
`_PLOGIC_ATOM`'s integer arm (`pexpr.cyr:304`) test for `F64_TYID`, and nothing tests an integer operator's f32 right
operand. The ask above (carry the declared type into the body) fixes both precisions; its fallback, an error for the
left-operand case, reaches f32 only with that test added.

**bhava meanwhile.** No closures in `src/` (`bhava/CLAUDE.md`), and `bhava/scripts/gen_f64.py --check` refuses a
closure literal in every tier and shared file. Probe P0 pins the forms on the three targets
(`bhava/scripts/probes/p0_lang.cyr`: P0-11.01, the silent `k * x`; P0-11.02, the typed copy; P0-11.06, `x * k` and its
warning, held in `p0_lang.compile`).
