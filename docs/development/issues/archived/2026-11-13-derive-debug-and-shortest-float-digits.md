# No `#derive(Debug)`, and no shortest round-trip float printer — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lanes ftext, wave 1, and codec, wave 3. **The derive is lane codec's:** commit `dd7448c1d`, CD-5, with its review fixes CD-5r – CD-5r7. `#derive(Debug)` on a struct or an enum writes one function, `T_debug(p, sb, alternate)`, as the filing spells it (the user's D29, 2026-12-19): 0 is Rust's `{:?}`, any other value `{:#?}`, and it answers -1 when the text cannot grow. `name = "DVec3"` gives the type's name in the text (D30, the same day). It takes nested derived types, tuples, `Vec`s of any depth and arrays, and an `enum E: union` prints `Lif(LifNeuron { .. })`. **The printers are lane ftext's,** in the new opt-in lib/float_text.cyr (`3b46e633b`, FT-5): `fmt_float_debug` is `{:?}`, `fmt_float_display` `{}` and `fmt_float_serde` serde_json's text, each with an `fmt_f32_*` twin, and `fmt_float_digits_buf` gives the digits and the exponent with the tie rule an argument. A type with a float field includes that file. **Not delivered as filed:** the Ryu-class speed the filing hoped for: the digit search is exact big-integer arithmetic, at about bayan's speed. The table's row for a variant with named fields: a variant carries one payload type (D19, the user, 2026-12-19), so the text is `Law(PowerLaw { consistency: 0.5, power_index: 0.8 })`, with the struct's name as well. The tuple-struct row needs `#derive(Serialize, array)` beside `#derive(Debug)`; `Debug` alone has no spelling for it. A character Rust escapes because it does not print, a control character aside, stands as it is. The ports' own golden rows were not run here. Rows: tests/tcyr/crossos/derive_debug.tcyr (47), tests/gates/frontend/derive_debug_rustc_oracle.sh (2,011 values in both forms, 2,126,525 bytes equal to rustc 1.100.1's), tests/gates/frontend/derive_debug_refused.sh (70, with 19 mutants), cx R63; for the printers tests/tcyr/crossos/float_text_shortest.tcyr, tests/tcyr/text/float_text_vectors.tcyr and tests/gates/stdlib/float_shortest_rustc_oracle.sh. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** (feature request), verified on cyrius 6.7.18 (x86_64), 2026-11-13.
**Placement:** 6.7.23 — the derives (codec lane, wave 3, unit T2; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D29 — `T_debug(p, sb, alternate)`.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D30 — The declared name, or the one given with `#derive(Debug, name = "DVec3")`.
**Discovered:** 2026-11-13, by pravash's Rust → Cyrius port (M8 part d: Rust's derived `Debug` on 36 public types,
`{:?}` and `{:#?}`).
**Reporter:** pravash 2.0.0 port (conversion ledger L16; `pravash/docs/development/pravash-port-plan.md` §8). impetus
solved the printer half locally first (its port plan's S2, `impetus/src/fmtf.cyr`, ADR 0010 there) and didn't file it.
**Severity:** Low. Nothing is wrong; a port carries the derive and the printer by hand meanwhile.

## Summary

Two gaps, met together whenever a Rust type's `Debug` text is ported:

1. **`#derive` has no `Debug`.** The derives are `Serialize`, `Deserialize`, `accessors`, `json` and `cyml` (the
   guide's *Derive* section). pravash writes a `debug(sb, alternate)` by hand for each of 35 types: 949 lines in
   `pravash/src/debug.cyr`, every one of them the same few shapes.
2. **The stdlib can't print a float as Rust, Python, JavaScript or serde_json do.** `fmt_float_buf` prints a fixed
   number of decimals, and bayan's Grisu2 round-tripped but wasn't always shortest (it was replaced by exact shortest digits in
   bayan 1.11.2, in two layouts, neither of them `{:?}`'s). The shortest digits that read back,
   the closest of them, are what every `{:?}`, `{}` and JSON writer of those languages prints.

## What the derive would generate

Core's builders, as pravash pins them (`pravash/tests/golden/debug.tsv`, 9,602 rows against rustc 1.99.1, all
matching):

| Rust | `{:?}` | `{:#?}` |
|---|---|---|
| a struct | `Name { a: 1.0, b: 2 }` | `Name {\n    a: 1.0,\n    b: 2,\n}` |
| a unit struct | `Name` | `Name` |
| a tuple struct | `DVec3(1.0, 2.0, 3.0)` | `DVec3(\n    1.0,\n    2.0,\n    3.0,\n)` |
| a `Vec` or an array | `[1.0, 2.0]`, `[]` | one element a line, each with `,`; `[]` |
| a unit variant | `Laminar` | `Laminar` |
| a variant with fields | `PowerLaw { consistency: 0.5, power_index: 0.8 }` | as a struct |
| a bool, an integer | `true`, `42` | the same |

In the pretty form a nested value's lines are indented four more spaces (core's `PadAdapter`). A float is Rust's
shortest text (below); an f32 is printed as an f32, with its own digits and thresholds.

## The float printer Rust's `Debug` uses

- the shortest digits that parse back to the same value, the closest to the exact value among them, and on an exact
  tie between two closest candidates the upper one (core's Grisu with a Dragon fallback: 2^-25 is
  `2.9802322387695313e-8`; serde_json's zmij takes the even one, `…5312e-8`);
- positional with at least one fractional digit (`1.0`, `0.0001`, `9999999999999998.0`), except a nonzero value
  below 1e-4 or from 1e16, which is `d.ddde<exp>` with no `+` (`1e16`, `9.999999999999999e-5`, `5e-324`);
- `NaN` (never signed), `inf`, `-inf`, `-0.0`.

## Ask

- **`#derive(Debug)`** on a struct (the field types the JSON derive takes, plus nested derived structs and tuples) and
  on an enum (its variant names), writing Rust's two forms onto a `str_builder` and returning -1 when it can't grow:
  `T_debug(p, sb, alternate)`, say. A data-carrying variant can wait for the tagged shapes of
  `2026-11-11-derive-json-no-vector-array-or-tagged-variant-shapes.md`.
- **A shortest round-trip printer** in the stdlib, f64 and f32: the digits and decimal exponent, with the tie rule a
  parameter (Rust's core rounds up, serde_json's zmij to even), and the forms above. Ryu or Schubfach would be far
  faster than the exact bignum search the ports use (numbers below).

## Notes from the consumer (pravash M8 part d, 2026-11-13)

pravash's stand-ins are `src/fmtf.cyr` (impetus's Burger & Dybvig printer with the f32 case added and every write
returning 0 or -1) and `src/debug.cyr` (the builders and the 35 types), ledger L16. The golden rows are 6,871 f64 and
2,565 f32 printings (the specials, every power of ten and of two with their neighbours, eight steps either side of
both thresholds, and seeded sweeps), 156 values of the 35 types, and 10 states after their own solver steps; pravash's
`validate.py` recomputes every one in Python.

Pinned to one core, two interleaved rounds, against rustc 1.99.1:

| Row | Rust | Cyrius | |
|---|---|---|---|
| `{:?}` of 8 f64s, positional and exponential, one at the subnormal edge | 0.59 µs | 32 µs | 54× |
| `{:?}` of a particle (17 floats, 11 of them 0.0) | 0.92 µs | 5.9 µs | 6.4× |
| `{:#?}` of the same | 2.2 µs | 8.2 µs | 3.8× |
| `{:?}` of an 8 × 8 fluid grid after a step (≈ 650 floats) | 39 µs | 1.25 ms | 32× |

The digit search is the cost: B&D scales the value by 10^k on a 40-limb bignum and divides by repeated subtraction.
A stdlib printer would replace `src/fmtf.cyr`, and the derive the hand-written `debug` methods, with the 9,602 rows
re-run.

## Also needed: pramana (2026-11-15, cyrius 6.7.18)

pramana 1.3.0 derives `Debug` on 38 types, and its port carries it (its decision D12). It needs both float forms the
ask above names:
- serde_json's text for JSON (its D5);
- Rust's `{}` / `{:?}` for `Debug` and `Display`.

Its probe P7 (`pramana/docs/development/port-parity.md` §6.3) checked impetus's `fmtf.cyr` on 280,562 doubles (every
f64 in its base values, the powers of two and ten with their neighbours, the integers to 1,000, 100,000 random bit
patterns, 50,000 short decimals; both signs):
- its serde_json form equals serde_json's text on all of them;
- its Display form equals Rust's `{}` on all of them;
- bayan's Grisu2 differs from serde_json's on 9,714.

pramana vendors one `src/fmtf.cyr` with both forms (impetus's digit core, pravash's Debug form), plus pravash's
`debug(sb, alternate)` builders, as ledger L10. It converts to the stdlib printer and `#derive(Debug)` with its JSON
text rows and `Debug` rows re-run.

## Also needed: sharira (2026-12-02, cyrius 6.7.18)

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L12) writes serde_json's text at both precisions. Its f32 tier
writes 1.2.0's documents byte for byte, so it needs the binary32 shortest digits in serde_json's f32 layout (positional
for decimal exponents −6 … 12). Its f64 tier and its f64 islands need the binary64 text, and its tracing events need
Display text.

**Stand-in:** `sharira/src/fmtf.cyr`, selah 1.0.1's printer (tag `1.0.1`, `7ed1908`; impetus's Burger & Dybvig,
generalised over the format), vendored mechanically by `sharira/scripts/vendor_fmtf.py`. That is one more copy after
impetus's, pravash's, selah's, mastishk's and jantu's.

**Measured** (`sharira/docs/development/port-parity.md` §10): 10,294 f32 and 15,130 f64 values give serde_json's
text byte for byte against a model on exact shortest digits (zmij's ties to even), on x86_64 ELF, aarch64 and PE. The
values are the spec's 406 literals, specials, every binade's first value and the value nearest every power of ten
with their neighbours, and seeded draws. One thing found while checking: a model that reads its candidates back with
`mpfr_set_str` must not pass that call's return value to `mpfr_subnormalize`. It is a success flag, not the ternary
value, and subnormal texts round twice; `mpfr_strtofr` returns the ternary value.

**No new ask:** the printer ask above, f32 and f64 with the tie rule as a parameter, covers sharira.
