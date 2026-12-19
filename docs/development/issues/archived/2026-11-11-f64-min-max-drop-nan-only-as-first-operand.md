# `f64_min` / `f64_max` ignore a NaN only as the first operand, and the stdlib lacks the rest of the Rust f64 surface — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane math, wave 1; commits `41f64eb67` (item 1) and `19c79388d` (item 2 and the appended asks), with `586eeb063` met on the way and the review fixes `216f8e5d1`, `a96b418a8` and `de07bb615`. The filed min / max repro exited 1 and now exits 0 on x86_64, qemu-aarch64, cx and PE, and on ecb, ach, cass and pi. `f64_min` / `f64_max` now follow Rust's `f64::min` / `max`: a NaN on either side is ignored, quiet or signalling; two NaNs return b (a17); `f64_clamp` is unchanged. Item 2, with the ushma, pramana, rasayan, sharira, bodh and bhava asks, ships in lib/math.cyr as 38 public fns and 12 typed constants. They are the class tests, copysign, `f64_sin_cos`, `f64_total_cmp` / `f32_total_cmp`, `f64_fract_trunc`, `f64_round_ties_away` / `f32_round_ties_away`, `f64_from_u64`, `u64_add_sat`, the saturating `f64_to_*_sat` / `f32_to_*_sat` casts (`as i8` included), `f32_min` / `f32_max` / `f32_clamp`, and the typed `F64_*` / `F32_*` constants. Each gives x86_64 rustc's bits on every target, except `f64_sin_cos`, which gives the polyfill bits, within 1 ulp. The guide now states `f64_round`'s ties-to-even rule. pramana's repro, run verbatim, still exits 1 by its own design: it calls `f64_fract` / `f64_from`, which keep their values. With the three calls changed to `f64_fract_trunc` / `f64_from_u64`, as its header allows, it exits 0 with Rust's values. Decision: the user's D2 (2026-12-14) carries the issue, picked at the open as a1 under D1; a17 (2026-12-14) keeps two NaNs → b. Rows: `tests/tcyr/crossos/f64_min_max_nan.tcyr` (73), `tests/tcyr/crossos/f64_rust_surface.tcyr` (180, including the 1,379 rustc rows of `tests/data/f64_rust_surface_oracle.txt`) and `tests/gates/stdlib/f64_rust_surface_oracle.sh` (10^6 rows recomputed by rustc). CHANGELOG [6.7.21] § Math — exact `f64_fmod` / `f64_rem_euclid` (the proposal, D2), NaN-aware `f64_min` / `f64_max`, the Rust f64 surface, exp subnormals)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-11-11.
**Placement:** 6.7.21 — with the f64 fmod proposal (math lane, wave 1, unit M1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-11-11, by pravash's Rust → Cyrius port (M0 step 4, `pravash/docs/development/port-parity.md` §1).
impetus found the same at its M0 (its port plan §8, "Stdlib math", not filed).
**Reporter:** pravash 2.0.0 port (conversion ledger L2; `pravash/docs/development/pravash-port-plan.md` §8).
**Severity:** **Medium.** Every Rust port needs its own helpers today, and code that takes `f64_min` / `f64_max` for
`fmin` / `fmax` gets NaN wherever a NaN is the second operand.

## Summary

`f64_min(NaN, 1.0)` is 1.0, but `f64_min(1.0, NaN)` is NaN; `f64_max` the same. IEEE 754-2008 minNum / maxNum, C's
`fmin` / `fmax` and Rust's `f64::min` / `f64::max` all return the number whichever operand is the NaN. The asymmetry
looks like the `minsd` / `maxsd` instruction's own rule (it returns the second operand when either is NaN) leaking
through. pravash's Rust oracle calls `min` / `max` at 165 sites and `clamp` at 22. Over its 760-row golden sweep,
`f64_min` and `f64_max` each differ on exactly the 69 rows with a NaN second operand.

## Reproduction

[`repros/2026-11-11-f64-min-max-drop-nan-only-as-first-operand.cyr`](../repros/2026-11-11-f64-min-max-drop-nan-only-as-first-operand.cyr),
from the repo root:

```sh
cyrius build docs/development/issues/repros/2026-11-11-f64-min-max-drop-nan-only-as-first-operand.cyr /tmp/minnan
/tmp/minnan; echo "exit=$?"
# f64_min(1.0, NaN) = 0x7ff8000000000000   WRONG, want 0x3ff0000000000000   (and f64_max likewise)
# exit=1
```

## Ask

1. **Make `f64_min` / `f64_max` minNum / maxNum** (return the other operand when exactly one is NaN), or add
   `f64_min_num` / `f64_max_num` with that rule if existing behaviour must stay. For equal operands, including
   +0 and −0, pravash's oracle (rustc 1.99.1 on x86_64) returns the second operand for both min and max, and the
   current functions already agree there.
2. **The rest of the f64 surface a Rust port needs**, each a one-liner today in every port (impetus's `mathx.cyr`,
   kimiya's, pravash's):
   - public `f64_is_nan`, `f64_is_finite`, `f64_copysign`, and `f64_sin_cos` (the pair);
   - typed constants `F64_MAX`, `F64_INFINITY`, `F64_NEG_INFINITY`, `F64_NAN`, `F64_EPSILON`, `F32_EPSILON`. The
     `F64_*` names today are untyped `var`s holding bits, so `F64_PI * x` is integer arithmetic unless the caller
     re-types them;
   - **saturating float → integer conversions** with Rust's `as` rules: NaN → 0, out of range → the type's
     bound, and negatives → 0 for an unsigned target. For example `f64_to_i32_sat`, `f64_to_u32_sat` and
     `f64_to_u64_sat`. `f64_to` is the i64 conversion: `f64_to(-3.7)` is −3, where `as usize` gives 0, and
     `f64_to(1e10)` is 10,000,000,000, where `as i32` gives `i32::MAX`. pravash has 24 such cast sites (grid
     indices, the SPH cell key, the Morton code).

## Also needed: ushma (2026-11-11, cyrius 6.7.18)

ushma's port measured the same asymmetry on its golden corpus. `f64_max` and `f64_min` differ from Rust on 59 of 600
rows each, and every one has a NaN second operand (`ushma/docs/development/port-parity.md` §2a). `f64_clamp` matches
Rust on all 617 of its rows with valid bounds.

ushma 1.4.0's library code (tests excluded) calls this surface at:

| Rust | Call sites |
|---|---|
| `f64::max` / `f64::min` | 11 / 6 |
| `is_finite()` / `is_nan()` | 21 / 5 |
| `f64::NAN` / `f64::INFINITY` / `f64::NEG_INFINITY` / `f64::EPSILON` | 11 / 1 / 1 / 1 |
| `clamp` | 9 (`f64_clamp` is fine) |

Its stand-in is kimiya's `_km_min`, `_km_max`, `_km_is_finite`, `_km_is_nan` and `_km_powi`, vendored into ushma's
`src/mathx.cyr` as `_us_*`. That is a fourth private copy, after impetus's, kimiya's and pravash's.

## Also needed: pramana (2026-11-15, cyrius 6.7.18)

pramana's semantics probe (its M0 step 4, `pramana/docs/development/port-parity.md` §1) checked every f64 operation
pramana 1.3.0 uses against a release-built Rust twin. `f64_min` and `f64_max` differ from Rust on all 69 of its golden
rows with a NaN second operand, as above. pramana calls `min` / `max` at 30 sites and `clamp` at 10, and needs Rust's
saturating `as usize` at 3: `percentile`'s rank, an iteration budget and a histogram bin.

Two more pieces of the surface that are not asked above:
- **A trunc-based fract.** `f64_fract` is x − floor(x), so `f64_fract(−2.75)` is 0.25, where Rust's `fract` (and C's
  `modf`) give −0.75. pramana's golden corpus has 871 `fract` rows. Ask: a trunc-based form, say `f64_fract_trunc`,
  with the current one documented as floor-based.
- **An unsigned u64 → f64.** `f64_from` reads its word as signed: 2⁶³ becomes −9.2e18 and u64::MAX becomes −1, where
  Rust's `n as f64` rounds the unsigned value to nearest. pramana's golden corpus has 536 rows of the conversion
  (Binomial's `n` is a u64). Ask: `f64_from_u64`, rounding to nearest.

[`repros/2026-11-15-f64-fract-floor-and-f64-from-signed.cyr`](../repros/2026-11-15-f64-fract-floor-and-f64-from-signed.cyr):

```sh
cyrius build docs/development/issues/repros/2026-11-15-f64-fract-floor-and-f64-from-signed.cyr /tmp/fractu64
/tmp/fractu64; echo "exit=$?"
# f64_fract(-2.75) = 0x3fd0000000000000   WRONG, want 0xbfe8000000000000
# f64_from(2^63 as u64) = 0xc3e0000000000000   WRONG, want 0x43e0000000000000
# f64_from(u64::MAX) = 0xbff0000000000000   WRONG, want 0x43f0000000000000
# exit=1
```

pramana's stand-ins go in its `src/mathx.cyr` (ledger L2), marked `UPSTREAM(L2)`: `_pmn_min` / `_pmn_max` with Rust's
rule, `x − f64_trunc(x)` for `fract`, `_pmn_u64_to_f64` (halve with a sticky bit, convert, double; exact on 2⁶³,
2⁶³ + 2¹¹ + 1 and u64::MAX) and `_pmn_sat_usize`. That is a fifth private copy of this surface.

## Also needed: rasayan (2026-11-16, cyrius 6.7.18)

rasayan's guard layer (Rust 1.2.0's `guard.rs` and the clamps across 18 modules) is built on Rust's NaN rules: a NaN
input to `x.max(0.0)` comes out 0, and `clamp` passes NaN through to the `is_finite` checks after it. Its golden
corpus (`rasayan/docs/development/port-parity.md` §0.1, §2a) has the same asymmetry ushma and pramana measured:
`f64_max` / `f64_min` differ from Rust on 59 of 931 rows each, every one a NaN second operand; `f64_clamp` matches all
845 of its rows; `f64_to` differs from `as u32` on 14 of 99 (negatives, ±∞, 2³² and past).

rasayan 1.2.0's library code (tests excluded) calls:

| Rust | Call sites |
|---|---|
| `f64::min` / `f64::max` / `clamp` | 26 / 22 / 10 |
| `is_finite()` / `is_nan()` | 23 / 3 |
| `as u32` from f64 (the sub-step counts of the metabolic network, calcium and MAPK) | 3 |

Its stand-ins are `_ry_min`, `_ry_max`, `_ry_is_finite`, `_ry_is_nan` and `_ry_powi` in its `src/mathx.cyr` (from
ushma's, kimiya's originally), and `_ry_clamp` and a saturating `_ry_f64_to_u32` (M1): the sixth private copy, after
impetus, kimiya, pravash, ushma and pramana. Item 2's saturating conversions would retire `_ry_f64_to_u32`; its
`f64_is_finite` / `f64_is_nan` the two bit tests.

## Also needed: sharira (2026-12-02, cyrius 6.7.18), at f32, with `total_cmp`

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L3) is f32 with f64 islands, and its 2.1.0 adds a generated
f64 tier, so it needs the whole surface at both precisions. 1.2.0's library code calls:
- `f32::min` 6 times, `f32::max` 8 and `f32::clamp` 13, every `clamp` with literal bounds (0..1, −1..1, 0..0.1,
  0..0.5);
- `AxisLimit::clamp`, its own joint-limit clamp, written `angle.max(lo).min(hi)`. A NaN limit there is a NaN second
  operand, the case where `f64_max` and `f64_min` differ from Rust;
- `is_nan` 18 times and `is_finite` 15, mostly as guards: `if x.is_nan() { 0.0 } else { x.max(0.0) }`;
- one saturating float → unsigned cast: allometry's `(bone_count as f32 * 0.4).max(1.0) as u16`;
- one `total_cmp`, in `GaitController::new`'s `sort_by(|a, b| a.0.total_cmp(&b.0))`.

**Measured** (`sharira/docs/development/port-parity.md` §0 and §2: shadow lines on the golden `math` rows, and probe
P1):
- `f64_max` and `f64_min` each differ from Rust on 45 of their 624 rows: exactly the rows with a NaN second operand;
- `f64_clamp` agrees on all 272;
- `f64_to` for `as u16` truncates but doesn't saturate: `f64_to(70000.0)` is 70000 and `f64_to(-3.5)` is −3, where
  Rust gives 65535 and 0.

**Stand-ins** (`sharira/src/mathx.cyr`): `_shar_is_nan`, `_is_finite`, `_max`, `_min`, `_clamp` and `_to_u16`, each with
a `_shar64_` twin, in the forms rasayan, mastishk and jantu proved; `total_cmp`'s key arrives with the gait controller.
The f64 forms are one more private copy after theirs, and the f32 forms the second after jantu's
(`jantu/src/mathx.cyr`).

**Ask.** The surface this issue asks for, at f32 as well (`f32_min`, `f32_max`, `f32_clamp`, `f32_is_nan`,
`f32_is_finite` and a saturating f32 → unsigned conversion), plus **`f32_total_cmp` / `f64_total_cmp`**: Rust's total order on the bit patterns (−NaN < −∞ < … < −0 < +0 < … < +∞ < +NaN), which a sort
needs to be deterministic when a NaN or a signed zero is among the keys.

## Also needed: bodh (2026-12-02, cyrius 6.7.18)

bodh 1.1.0's library code (tests excluded) calls:

| Rust | Call sites |
|---|---|
| `f64::min` / `f64::max` / `clamp` | 3 / 7 / 24 |
| bodh's `clamp01` (`x.max(0.0).min(1.0)`: NaN → 0) | 2 |
| `is_finite()` / `is_nan()` / `is_normal()` | 17 / 5 / 4 |
| `usize as f64` | 31 |
| `usize::saturating_add` | 2 |
| `Iterator::sum` on f64 (folds from −0.0) | 4 |

What its golden corpus measured (bodh `docs/development/port-parity.md` §0.1, all 21,303 math rows):
- **`f64_max` / `f64_min` differ from Rust on 89 of 860 rows each**, every one a NaN second operand, the asymmetry
  this issue describes. `f64_clamp` matches all 423 of its rows.
- **`f64_from` is not `usize as f64`.** It reads a word at or above 2⁶³ as a negative i64, so 8 of 152 rows differ. A
  usize conversion needs the halved word with a sticky bit, then a doubling.
- **The stdlib's `+|` saturates signed i64**, which is not `usize::saturating_add`. An unsigned add needs the carry
  out of bit 63.
- **There is no `is_normal`**, besides the missing `is_nan` and `is_finite`.
- **The typed f64 constants:** `F64_*` are untyped words, so bodh generates its own `_BDH_F64_EPSILON`,
  `MIN_POSITIVE`, `MAX`, the infinities and NaN.

bodh's stand-ins are `_bdh_max`, `_bdh_min`, `_bdh_clamp`, `_bdh_clamp01`, `_bdh_is_nan`, `_bdh_is_finite`,
`_bdh_is_normal`, `_bdh_sum`, `_bdh_u64_to_f64` and `_bdh_usize_sat_add`, in `src/mathx.cyr`, each checked on every
class-A row on three targets. The requests:
- this issue's NaN-correct `f64_min` / `f64_max`;
- `f64_is_nan`, `f64_is_finite` and `f64_is_normal`;
- `u64_to_f64`, and an unsigned saturating add;
- typed f64 constants.

Together they would retire all of them.

## Also needed: bhava (2026-12-09, cyrius 6.7.18)

bhava (Rust 2.1.0 → Cyrius 3.0.0, emotion and personality) is f32 with f64 islands, and its 3.1.0 adds a generated f64
tier, so it needs this surface at both precisions, as sharira's section asks. Two of its calls are in no ask above.
bhava 2.1.0's library code (tests excluded; bhava's tag `2.1.0`) calls:

| Rust | Call sites |
|---|---|
| `f32::round`, each result then `as i8` | 2: `src/traits/kind.rs:237`, `src/traits/profile.rs:266` |
| `f64::is_infinite` | 1: `src/psychology.rs:351` |

The two `as i8` casts are callers of item 2's saturating conversions, at a target type its examples do not name.

What bhava measured (its probe P1, `scripts/probes/p1_math.expected`, P1-12.01 to .18, the same on x86_64 ELF, aarch64
and PE):
- **`f64_round` rounds ties to even**, where Rust's `round` rounds half away from zero: 0.5 gives +0 and −0.5 gives −0
  (Rust: 1 and −1), 2.5 gives 2 and −2.5 gives −2 (Rust: 3 and −3). Both native backends emit a ties-to-even
  instruction, `roundsd` with immediate 0 (`src/backend/x86/float.cyr:116`) and `frintn`
  (`src/backend/aarch64/emit.cyr:4148`). The guide lists `f64_round` with no tie rule
  (`docs/guides/cyrius-guide.md:780`). bhava's first site meets the tie on ordinary input:
  `TraitLevel::from_normalized(0.25)` rounds 0.5, which Rust makes 1 (`High`) and `f64_round` 0 (`Balanced`).
- **There is no `f32_round`.** The fold's `ganita_f32_round` is `f32_from(f64_round(f32_to(x)))`, documented "Round to
  nearest, ties to even", both in 6.7.18's ganita 1.2.15 (`lib/ganita.cyr:4905`) and in ganita 1.5.0 (its
  `src/math_f32.cyr:440`). Built from ganita 1.5.0's `dist/ganita.cyr` with 6.7.18, it gives 2.0f for 2.5f.
- **There is no public infinity test.** ganita's bit test is private, and its name changed between releases:
  `_f64_is_inf` in 1.2.15 (`lib/ganita.cyr:3252`), `_gn_is_inf` in 1.5.0 (its `src/math_advanced.cyr:91`).

```cyrius
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/alloc.cyr"
include "lib/ganita.cyr"
fn show(x: f64): i64 { var r: f64 = f64_round(x); fmt_hex(load64(&r)); println(""); return 0; }
fn main(): i64 {
    show(0.5); show(-0.5); show(2.5); show(-2.5);
    var h: f32 = 2.5;
    fmt_hex(ganita_f32_round(load32(&h))); println("");
    return 0;
}
syscall(60, main());
```

Saved as `build/round.cyr`, `cyrius build build/round.cyr build/round && build/round` prints `0`, `8000000000000000`,
`4000000000000000`, `c000000000000000` and `40000000` on all three targets. Rust's `round` gives `3ff0000000000000`,
`bff0000000000000`, `4008000000000000`, `c008000000000000` and `40400000`.

The half-away round has private copies of its own, in six siblings: abaco 2.8.0's `f64_round_half_away`
(`src/dsp.cyr:91`), kimiya 2.0.2's `_km_round_half_away` (`src/mathx.cyr:106`), nidhi 2.3.0's `n_round_half_away`
(`src/f64_util.cyr:56`), ranga 2.4.0's `_icc_round_half_away` (`src/icc.cyr:701`), sankhya 3.4.0's
`f64_round_half_away` (`src/f64_util.cyr:121`) and tanmatra 2.1.0's `_tm_round_half_away` (`src/numerics.cyr:120`).
abaco's and sankhya's are public and share one name. They do not all agree with Rust: ranga's is `floor(x + 0.5)`,
mirrored below zero, and on 6.7.18 it gives 1 for 0.49999999999999994 and 2⁵² + 2 for 2⁵² + 1 (Rust: 0 and 2⁵² + 1).

bhava's stand-ins are in `src/mathx.cyr`, marked `UPSTREAM(L16)`, beside the rest of this surface at both precisions:
`_bhv_round` / `_bhv64_round` (exact on the bits, `_bhv_round_core`), `_bhv_is_infinite` / `_bhv64_is_infinite` (a
bit test) and `_bhv_to_i8` / `_bhv64_to_i8`. A Python model of Rust 1.100 holds them, with 0 mismatches on the three
targets, and it caught a ties-to-even `round` planted as a mutant (bhava `docs/development/port-parity.md` §3). The
requests:
- Rust's `round` at both precisions, under names no sibling defines (a stdlib `f64_round_half_away` would be a second
  definition of abaco's and sankhya's public name), with `f64_round`'s ties-to-even rule written into the guide.
  aarch64 has the instruction (`frinta`). x86 has no `roundsd` mode for it, so a short sequence: the Rust `libm`
  crate's generic `round` computes `trunc(x + copysign(0.5 − 0.25·ε, x))`, with ε the format's machine epsilon, the
  form kimiya's and tanmatra's copies transcribe;
- public `f64_is_infinite` and `f32_is_infinite`;
- `as i8` among item 2's saturating conversions, from f32 and from f64.
