# `fmt_float_buf` is not Rust's `{:.N}`: no point-free `{:.0}`, a signed `nan`, exponent form from 1e20, and zeros past 18 decimals — open

**Status:** 🟡 **OPEN** (feature request), measured on cyrius 6.7.18 (x86_64), 2026-12-03, with
[`repros/2026-12-03-fmt-float-buf-fixed-precision.cyr`](repros/2026-12-03-fmt-float-buf-fixed-precision.cyr).
**Placement:** 6.7.23 — floats: f32, fma and float text (fnum lane, wave 2, unit M2; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D4 — Right digits, same layout.
**Discovered:** 2026-12-03, by sharira's Rust → Cyrius port (M2b part 2: the names `scale_skeleton` and
`allometric_skeleton` build with `format!("{}_scaled_{:.2}x", …)` and `format!("{plan:?}_{mass_kg:.1}kg")`).
**Reporter:** sharira 2.0.0 port (conversion ledger L17, `sharira/docs/development/sharira-port-plan.md` §10).
**Related:** [`2026-11-13-derive-debug-and-shortest-float-digits.md`](2026-11-13-derive-debug-and-shortest-float-digits.md)
asks for the shortest round-trip printer (`{}`, `{:?}`, serde_json). This asks for the fixed-precision form beside it;
the two would share a bignum. The archived carry fix
([`archived/2026-08-19-fmt-float-missing-carry-on-round-up.md`](archived/2026-08-19-fmt-float-missing-carry-on-round-up.md))
is in and holds.
**Severity:** Medium (the filing said Low, and that no value was wrong in the range most callers print: 109 of the 1000 values x.xx5
below 10 printed a wrong last digit at 2 decimals). A port that must write Rust's text byte for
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

## bhava (2026-12-09)

bhava (Rust 2.1.0 → Cyrius 3.0.0, emotion and personality; ledger L4) is a further caller, in library text rather
than examples. 2.1.0 formats eight f32 values with a precision, and the port must write each byte for byte:
- `{:.0}` of a percentage: `ActiveHoursSchedule`'s Display (`active_hours.rs:145`) and `compose_eq_prompt`
  (`eq.rs:279`);
- `{:.1}`: `DisplayRule`'s Display (`display_rules.rs:48` and `:49`) and `Spirit::compose_prompt` (`spirit.rs:153`,
  `:166` and `:179`);
- `{:.2}`: `DisplayRule::Qualify`'s Display (`display_rules.rs:59`).

The paths are in `bhava/rust-old/src/`, the frozen 2.1.0 crate. Both `{:.0}` sites print `x * 100.0` computed in f32,
so an exact tie k + 0.5 comes from an ordinary input: an activation of 0.125 prints `12` in 2.1.0, where
`fmt_float_buf(12.5, &buf, 0)` writes `12.0` (cyrius 6.7.18, x86_64). That is the shape of the table's `2.5, 0` row.

The ask already covers these values: an f32 printed from its own exact value. Until it ships, bhava uses sharira's
printers as `_bhv_text_fixed` and `_bhv64_text_fixed` (`bhava/docs/adr/014-time-and-text.md`, Text 4). bhava's model
of Rust's `{:.N}` is `fixed` in `bhava/scripts/oracle/text_ref.py`: the exact value rounded half to even, a `-` on
every negative value, `NaN` unsigned. Over 101,376,238 calls it agreed with three independent models, with 0 mismatches
(`bhava/docs/development/port-parity.md` §11). The calls were f64 and f32 patterns, subnormals, 72,510 constructed
ties and the specials, at precisions 0 to 40. A stdlib `fmt_float_fixed` could be checked against it.

## falak and tara (2026-12-18): the exponent form `{:.Ne}` too

This issue asks for `{:.N}`. Two ports also need Rust's `{:.Ne}` (`LowerExp` with a precision), which nothing in the
stdlib writes either. It is the same digits with a different layout, so a printer built for this issue could take both:
- **tara** 2.0.0 already works around it. Its examples print `{:.2e}` and `{:.4e}`, byte for byte, through
  `tara/docs/examples/print.cyr` (exact decimal digits, each rounded once, half to even).
- **falak** (Rust 1.1.0 → Cyrius 2.0.0, orbital mechanics; planned, ledger L3 of
  `falak/docs/development/falak-port-plan.md`) has it in library text: two error messages print an f64 with `{:.3e}`
  (`propagate.rs:1432`, `gamma2p`; `transfer.rs`, the stalled Lambert solver's relative error). A third message needs
  this issue's own form, `{:.4}`, three times (`propagate.rs:1443` and `:1444`). falak will carry both printers until
  the stdlib has them.

The form: `N + 1` significant digits of the exact value, `e`, then the exponent with a `-` when it is negative, no `+`
and no padding (`1.234e-5`, `1.000e3`); `NaN`, `inf` and `-inf` as in the table above.
