# `fmt_float_buf` is not Rust's `{:.N}`: no point-free `{:.0}`, a signed `nan`, exponent form from 1e20, and zeros past 18 decimals — open

**Status:** 🟡 **OPEN** (feature request), measured on cyrius 6.7.18 (x86_64), 2026-12-03, with
[`repros/2026-12-03-fmt-float-buf-fixed-precision.cyr`](repros/2026-12-03-fmt-float-buf-fixed-precision.cyr).
**Discovered:** 2026-12-03, by sharira's Rust → Cyrius port (M2b part 2: the names `scale_skeleton` and
`allometric_skeleton` build with `format!("{}_scaled_{:.2}x", …)` and `format!("{plan:?}_{mass_kg:.1}kg")`).
**Reporter:** sharira 2.0.0 port (conversion ledger L17, `sharira/docs/development/sharira-port-plan.md` §10).
**Related:** [`2026-11-13-derive-debug-and-shortest-float-digits.md`](2026-11-13-derive-debug-and-shortest-float-digits.md)
asks for the shortest round-trip printer (`{}`, `{:?}`, serde_json). This asks for the fixed-precision form beside it;
the two would share a bignum. The archived carry fix
([`archived/2026-08-19-fmt-float-missing-carry-on-round-up.md`](archived/2026-08-19-fmt-float-missing-carry-on-round-up.md))
is in and holds.
**Severity:** Low. No value is wrong in the range most callers print, but a port that must write Rust's text byte for
byte (a name, a log line, a report a test compares) cannot use `fmt_float_buf` for it.

## Summary

Rust's `format!("{:.N}", x)` (core::fmt's exact mode, `flt2dec::to_exact_fixed_str`) writes the **exact** value of
the float rounded to N decimals, half to even; `-` before every negative value (−0 and a value that rounds to zero
included); `NaN` (never signed), `inf`, `-inf`; and no point when N is 0. `fmt_float_buf` agrees inside its range: a
Python model of its binary64 path (floor, scale, round) gave Rust's digits for 2 × 10⁵ random values in [0, 1000) at
1 and 2 decimals, and its ties go to even (`0.125` → `0.12`, measured). It differs at the edges, each measured with the repro:

| Value, decimals | `fmt_float_buf` | Rust's `{:.N}` |
|---|---|---|
| 2.5, 0 | `2.0` | `2` |
| 0.5, 0 | `0.0` | `0` |
| 0.0 / 0.0, 2 | `-nan` | `NaN` |
| 1e20, 1 | `1.0e+20` | `100000000000000000000.0` |
| f32::MAX as f64, 2 | `3.40e+38` | `340282346638528859811704183484516925440.00` |
| 0.1, 20 | `0.10000000000000000000` | `0.10000000000000000555` |

The causes are in its header: the fraction is scaled in binary64 and at most 18 digits are computed (the rest is `0`
padding), values from 1e20 take `_fmt_float_big`'s exponent form, the NaN test prints the sign bit, and the point is
written for any `decimals`.

## Ask

A fixed-precision printer with Rust's text, f64 and f32 (an f32 printed from its own exact value, which an f64 holds
exactly): `fmt_float_fixed(sb, x, decimals)` appending to a `str_builder`, say, with the rules above. It needs no more
than the bignum a shortest printer needs: N = m × 2^e × 10^decimals rounded half to even, then its decimal digits.
`fmt_float_buf` could keep its current contract and document the differences.

## Notes from the consumer (sharira M2b part 2, 2026-12-03)

sharira's stand-in is `_shar_text_fixed` / `_shar64_text_fixed` in `sharira/src/logging.cyr`, on the 32-bit-limb
bignum it vendors from selah (`src/fmtf.cyr`) plus a shift, an increment and a division by 10⁹. 2,148 golden rows pin
it against Python's exact `f` format (each tier's specials, exact ties such as 0.125, 2.5 and 8388607.5, their
neighbours, and 240 drawn floats, at 0, 1, 2, 3, 9 and 30 decimals); 1.2.0 itself prints `{:.2}` of any f32 factor
and `{:.1}` of any finite f64 mass, the largest finite one included. `_shar64_text_fixed(70.0, 1)` takes 220 ns.
