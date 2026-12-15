# `f64_fmod` and `f64_rem_euclid` — an exact floating-point remainder in `lib/math.cyr` — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane math, wave 1; commit `00217fa86`. `f64_fmod` / `f64_rem_euclid` ship in lib/math.cyr under the proposal's hard rules. The open questions are settled as follows: (1) the invalid NaN is `0xFFF8000000000000`; (2) the core is `%`, ten binades a step, as the private `_f64_fmod`; (3) IEEE `remainder` stays out; (4) f64 `%` stays the integer remainder (6.7.13's D12); (5) `f64_fmod` is a public one-line wrapper. sharira's binary32 ask also ships, as `f32_fmod` / `f32_rem_euclid` (invalid NaN `0xFFC00000`). The proposal's 20 glibc rows pass verbatim on x86_64, qemu-aarch64, cx and PE, and on ecb, ach, cass and pi; a 1.25M-pair oracle stream hashes to glibc 2.44's on each. Under `--strict` a consumer's own `f64_fmod` now stops compiling (6.7.19's D6); the proposal predates D6 and says only "warning". Decision: the user's D2 (2026-12-14). Rows: `tests/tcyr/crossos/f64_fmod.tcyr` (46: the 20 rows, 19 binary32 rows, the 48 × 48 / 32 × 32 grid in `tests/data/f64_fmod_grid.txt`, two pinned hashes), `tests/gates/stdlib/f64_fmod_glibc_oracle.sh` (10^6 + 250,000 pairs against glibc), `fuzz/f64_fmod.fcyr` (the shift-subtract core as the oracle) and `benches/bench_float.bcyr` (gap 0 / 15 / 2,097 / mixed). CHANGELOG [6.7.21] § Math — exact `f64_fmod` / `f64_rem_euclid` (the proposal, D2), NaN-aware `f64_min` / `f64_max`, the Rust f64 surface, exp subnormals)

**Filed:** 2026-12-02 from mastishk (Rust 1.3.0 → Cyrius 2.0.0 port), cyrius 6.7.18. mastishk's circadian `wrap_24`
falls back to `x.rem_euclid(24.0)` (`mastishk/src/chronobiology.rs:144`); its port carries an `_msk_fmod` stand-in
(port plan §8.1, ledger L1) until this ships.
**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **PROPOSED** (picked for 6.7.21, the user's D2, 2026-12-14) — a missing stdlib primitive with measured consumer workarounds, not a capability gap. It is
the concrete design for ganita's open `ganita/docs/development/issues/2026-11-11-no-fmod.md`, placed in the stdlib.
**Placement:** 6.7.21 — picked by the user at the 6.7.21 open (D2, 2026-12-14; was: the maintainer's call). It is the same kind of bite as the Rust f64 surface asked in
[`issues/archived/2026-11-11-f64-min-max-drop-nan-only-as-first-operand.md`](../issues/archived/2026-11-11-f64-min-max-drop-nan-only-as-first-operand.md),
in the same file, and could ship with it. That issue does not list `%` or `rem_euclid`.
**Severity:** Low–medium. This is correctness for anyone who writes the remainder inline, plus duplication. Nobody is
blocked. Five repos carry an exact private fmod (mastishk's would be the sixth), and seven carry inexact inline forms.
**Affects:** `lib/math.cyr` only: a private core and two public fns, about 60 lines. There is no compiler, IR or
backend change, so every target inherits it, with identical bits.

## Summary

Cyrius 6.7.18 has no floating-point remainder:
- **The f64 builtins** are `f64_add` .. `f64_div`, `f64_from` / `f64_to`, the comparisons, `f64_neg` / `f64_abs` /
  `f64_sqrt`, `f64_floor` / `f64_ceil` / `f64_round` / `f64_trunc`, and `f64_sin` .. `f64_exp2` / `f64_atan` (guide
  L778–781; `src/` names no other `f64_*` builtin).
- **`lib/math.cyr`** adds the constants, clamp / min / max / lerp / sign, a floor-based `f64_fract`, gcd / lcm and
  parsing.
- **`lib/ganita.cyr`** (ganita 1.2.15) adds hyperbolics, pow, cbrt, tan, inverse trig, hypot, the f32 wrappers and
  matrices.

The only remainder routine in either file is math's private `_f64_rem_pio2` (`lib/math.cyr:559`), fdlibm's
reduction by π/2 for sin, cos and tan. `%` on two `f64` operands is the integer remainder of the bit patterns (see
Interactions). This proposal asks for:

```cyrius
fn f64_fmod(x, y): i64         # C fmod, Rust f64 `%`: x − trunc(x/y)·y, exact, with x's sign
fn f64_rem_euclid(x, y): i64   # Rust f64::rem_euclid: f64_fmod, then + |y| when it is negative
```

IEEE `remainder` is not part of this bite. The reasons are under Interactions.

**Prior requests.**
- **ganita's issue** (open; pravash ledger L14, soorat L22) asks for `ganita_f64_fmod` with these specials.
- **cyrius's f64-surface issue** (pravash, ushma, pramana, rasayan) lists the other Rust-shaped gaps but not this one.
- **cyrius's own tree has nothing.** No file in `docs/development/issues/`, `proposals/`, `proposals/archived/` or
  `roadmap*.md` asks for fmod or rem_euclid. The only `rem` there is `_f64_rem_pio2` (roadmap.md:152).

## Motivation

**mastishk.** 1.3.0's `wrap_24` (`src/chronobiology.rs:133–147`) takes fast paths for x in [−24, 48) and otherwise
calls `x.rem_euclid(24.0)`, then maps a rounded-up 24.0 to 0. The port is f64 throughout (port plan D1), and its
parity rows cross every 24 h multiple with both signs and huge values. The fmod is gated class A (bit-identical), so
the remainder must be exact; that path is rare, so speed does not matter. With this proposal the fallback is
`w = f64_rem_euclid(x, 24.0);`, with the guard kept.

**The hand-rolled remainders.** A scan of `~/Repos` `.cyr` code, excluding vendored `lib/`, `build/`, `dist/`,
`rust-old/`, `target/`, archives and soorat's probe copy of ranga, covered:
- floor or trunc of a quotient followed by a multiply-subtract;
- helpers named `*fmod*`, `*rem*`, `*euclid*`, `*wrap*`;
- 2π, 360, hour and phase wraps.

It found **11 inexact forms in 7 repos, reached from 25 call sites**:

| Repo | Site | Formula | Divisor, domain | Calls |
|---|---|---|---|---:|
| ranga | `src/color.cyr:860` `_rg_rem_euclid` | `a − m·floor(a/m)`, `+ m` if < 0 | 360; CIEDE2000 hue in (−180, 180] | 2 |
| ghurni | `src/error.cyr:165` `ghurni_fmod` | `a − b·floor(a/b)` | crank cycle 720, 2π, 1, chain periods | 11 |
| ghurni | `src/clock.cyr:252` | `p − floor(p/t)·t`, clamped at 0 | tick period | 1 |
| dhvani | `src/stretch.cyr:82` `dh_pv_wrap` | `x − 2π·floor((x + π)/2π)` | 2π; phase-vocoder phase | 3 |
| naad | `src/dsp_spectral.cyr:76` `_dsp_rem_euclid_12` | `x − 12·floor(x/12)` | 12; MIDI note | 1 |
| naad | `src/effects.cyr:328` | `x − 4·floor(x/4)` | 4; wavefolder | 1 |
| prani | `src/f64/tract.cyr:1027`, `src/tract.cyr:1127`, `:1137` `crtract_fmod`/`64` | `a − trunc(a/b)·b` | sr/2.5, sr/30; a sample index | 5 |
| szal | `src/mcp_tools_math.cyr:218` (hoosh vendors it: `src/vendor/szal-mcp.cyr:5012`) | `l − trunc(l/r)·r` | the calculator tool's `%`; any input | 1 |
| sankhya | `src/f64_util.cyr:23` `f64_fmod` | `x − floor(x/y)·y`, 0 if \|y\| < 1e-12 | no callers since 3.1.3 | 0 |

There are also **five exact private implementations**:
- **hisab** `src/f64_util.cyr:76` `f64_fmod`: fdlibm's shift-subtract, vendored as `lib/hisab.cyr` in 20 repos.
  jalwa's copy is hisab 2.11.2, still the trunc form.
- **pravash** `src/mathx.cyr:229` `_pv_fmod`: hisab's, transcribed.
- **sankhya** `src/f64_util.cyr:51` `f64_rem`: musl's. Its 3.1.3 found the floor form wrong on 154 of 2,000 sampled
  sidereal times.
- **soorat** `src/mathx.cyr:213` `_sr_f32_fmod`: f32.
- **ranga** `src/color.cyr:883` `_c_f64_fmod_pos`: binary long division in f64, for x ≥ 0.

dhvani, ghurni, naad and prani vendor hisab 3.5.0 and still use inexact forms. ghurni needs the floored result,
which is rem_euclid, and hisab does not offer it (`error.cyr:152` calls the floor "LOAD-BEARING").

**Left out of the count:**
- divisor-1 wraps, which are exact: dhvani `dh_fmod1`, ghurni `gear.cyr:241`;
- prakash `wave_nonlinear.cyr:90` (`x − 2·floor(x/2)` with x ≥ 0), which is exact;
- single conditional subtracts in phase accumulators: prani `f64/tract.cyr:751`, `:1183`; naad `osc_unison.cyr:180`,
  `:219`; svara `glottal.cyr:581`, `:773`. They are exact while the step stays below one period;
- integer wraps: aethersafha `gestures.cyr:306`.

**How inexact, counted.** A Python harness evaluates each real formula with the builtins' roundings and compares the
result with `math.fmod` and `math.remainder`, which are exact. The harness model matches the compiled Cyrius forms
bit for bit on about 798,000 rows per verification run, on all three targets. "Whole period" means the result is off
by about |y|.

| Site | Inputs | Differ from exact | Out of [0, y) |
|---|---|---|---|
| ghurni belt drive, `ghurni_fmod(a, F64_TAU)` | 10⁶ a uniform in [0, 1000·2π) | 957,360 (95.7%), the largest error ½ ulp of a: 509.14003931891375 → 0.20202943736728685, exact …26553 | 0 |
| same | 1.3 M a within 32 ulps of k·2π, k ≤ 20,000 | 1,295,815, 11,009 of them by a whole period | **2,310 negative** |
| ghurni engine, `ghurni_fmod(a, 720)` | 10⁶ uniform in [0, 1e6) and 1.3 M near multiples | 0 | 0 |
| ghurni `engine.cyr:678`, inline `pa + cycle` | pa ∈ [−2⁻⁴⁴, −2⁻¹⁰²¹) | 720 (cyl_norm 1.0), where Rust's `((pa % c) + c) % c` is 0 | **= y** |
| prani at sr 32 kHz / 16 kHz | every in-chirp sample, 4,267 / 2,134 | 1,067 / 534 (25%); one per chirp by a whole period: at 32 kHz pos 3200 → 0, exact 1066.6666666666665 | 0 |
| prani at 44.1 / 48 kHz | 5,880 / 6,400 | 0 (integer periods) | 0 |
| szal calculator | `1 % 0.1`, `10 % 0.1`, `5.5 % 1.1`, `1e17 % 3`, `1e22 % 7`, `−6 % 3` | **all 6**: 0, 0, 0, 0, 0, +0; exact 0.09999999999999995, 0.09999999999999945, 1.0999999999999996, 1, 4, −0 | — |
| dhvani `dh_pv_wrap` vs exact `remainder(x, 2π)` | 10⁶ in [−4π, 4π) / in [−1e4, 1e4) | 0 / 970,927 (97.1%; the largest error ¾ ulp of x) | 0 outside [−π, π) |
| naad `_dsp_rem_euclid_12` | 10⁶ MIDI in [21, 132), and near multiples | 0 | 0 |
| ranga `_rg_rem_euclid(h, 360)` | 10⁶ hues in [−180, 180] | 0. h = −0.0 gives +0, where Rust gives −0 | 0 |
| either form, any operands | 10⁶ pairs, \|x\| 2⁻³⁰–2⁸⁰, y 2⁻³⁰–2³⁰ | floor form ≠ rem_euclid 69.8%; trunc form ≠ fmod 69.7% | floor: 11,542 negative, 13,075 ≥ y; trunc: 21,745 with \|r\| ≥ \|y\| |

So the inline forms are exact with an integer divisor and moderate x, as with ghurni's 720, naad's 12 and ranga's
hues. They fail with a divisor that is not exactly representable (2π, sr/30 at 16 and 32 kHz, 0.1) or a large
quotient, which is where angle and phase code lives. hisab measured its own trunc form against glibc: it differed on
158,102 of 279,211 pairs before hisab replaced it.

## Proposed semantics — hard rules

1. **Exact.** `f64_fmod(x, y)` is x − n·y, where n = trunc(x / y) is taken as an exact integer, not from the rounded
   quotient. That value is always representable, so nothing rounds. It has x's sign, and |r| < |y|.
2. **C99 Annex F (F.9.7.1; C11 F.10.7.1) specials:**
   - x = ±∞ or y = ±0 → NaN (invalid);
   - y = ±∞ and x finite → x;
   - x = ±0 and y ≠ 0 → x, with the zero's sign kept;
   - an exact multiple → a zero with x's sign (fmod(−6, 3) = −0);
   - a NaN operand → NaN.
3. **The function fixes the NaN bits, not the hardware.**
   - A NaN operand comes back with its quiet bit set: x's when x is NaN, else y's.
   - The invalid cases return `0xFFF8000000000000`.
   - Those are glibc's x86-64 fmod bits, which hisab and pravash return too and Rust oracles on x86-64 record.
4. **Identical bits on every target.** The core uses only integer and, or, shift, subtract and compare. The faster
   core below adds integer `%` and one `f64_from` that is exact by construction.
   - `f64_rem_euclid` adds one `f64_add`, which is IEEE round-to-nearest everywhere. Cyrius has no scalar FMA, so
     nothing contracts.
   - Subnormal results are built in integers, so a flush-to-zero mode cannot change them.
   - No x87, no asm.
5. **`f64_rem_euclid` is Rust's `f64::rem_euclid`, line for line:** `r = x % y; if r < 0.0 { r + y.abs() } else { r }`.
   Its edges are Rust's:
   - the add can round a tiny negative x up to |y| itself (rem_euclid(−1e-20, 24) = 24.0, which Rust documents);
   - −0 stays −0;
   - rem_euclid(−1, ±∞) = +∞;
   - NaN in gives NaN out.

   A caller that needs a strict [0, |y|) adds one compare, as `wrap_24` already does.
6. **No allocation, no globals, no includes.** `lib/math.cyr` "uses f64 builtins directly, no other includes", and
   this keeps it so.
7. **The stdlib's own callers use a private core,** `_f64_fmod`. The public `f64_fmod` is a one-line wrapper (see name
   collisions, below).

## Implementation sketch

The shape of fdlibm and musl `e_fmod.c`, which hisab 3.4.1+ also ships: unpack both magnitudes, then
shift-subtract once per binade of exponent gap, branchlessly (t's sign bit decides), then renormalise and pack.
`>>` is the logical shift (guide L1080).

```cyrius
const _F64M_ABS  = 0x7FFF_FFFF_FFFF_FFFF;
const _F64M_SIGN = 0x8000_0000_0000_0000;
const _F64M_INF  = 0x7FF0_0000_0000_0000;
const _F64M_QBIT = 0x0008_0000_0000_0000;
const _F64M_DNAN = 0xFFF8_0000_0000_0000;   # what glibc's fmod returns on x86-64
const _F64M_IMPL = 0x0010_0000_0000_0000;   # 2^52, the implicit bit
const _F64M_FRAC = 0x000F_FFFF_FFFF_FFFF;

# |x| = mx·2^(ex−1075), |y| = my·2^(ey−1075); y is normalised to 2^52 <= my < 2^53 and the loop
# keeps mx < 2·my, subtracting my when it fits and doubling, once per binade of exponent gap.
fn _f64_fmod(x, y): i64 {
    var hx = x & _F64M_ABS;
    var hy = y & _F64M_ABS;
    var sx = x & _F64M_SIGN;
    if (hy == 0 || hx >= _F64M_INF || hy > _F64M_INF) {
        if (hx > _F64M_INF) { return x | _F64M_QBIT; }        # x is NaN
        if (hy > _F64M_INF) { return y | _F64M_QBIT; }        # y is NaN
        return _F64M_DNAN;                                    # y = ±0 or x = ±inf
    }
    if (hx <= hy) {
        if (hx == hy) { return sx; }                          # |x| = |y|: x's signed zero
        return x;                                             # |x| < |y|, y = ±inf included
    }
    var ex = hx >> 52;
    var mx = hx & _F64M_FRAC;
    if (ex == 0) { ex = 1; } else { mx = mx | _F64M_IMPL; }   # a subnormal x has a subnormal y
    var ey = hy >> 52;
    var my = hy & _F64M_FRAC;
    if (ey == 0) {
        ey = 1;
        while (my < _F64M_IMPL) { my = my << 1; ey = ey - 1; }
    } else {
        my = my | _F64M_IMPL;
    }
    var n = ex - ey;
    var t = 0;
    while (n > 0) {
        t = mx - my;
        mx = (t + (my & (0 - (t >> 63)))) << 1;
        n = n - 1;
    }
    t = mx - my;
    mx = t + (my & (0 - (t >> 63)));
    if (mx == 0) { return sx; }                               # an exact multiple
    while (mx < _F64M_IMPL) { mx = mx << 1; ey = ey - 1; }
    if (ey >= 1) { return sx | (ey << 52) | (mx & _F64M_FRAC); }
    return sx | (mx >> (1 - ey));                             # subnormal: only zero bits drop
}

fn f64_fmod(x, y): i64 { return _f64_fmod(x, y); }

fn f64_rem_euclid(x, y): i64 {
    var r = _f64_fmod(x, y);
    if (f64_lt(r, 0) == 1) { return f64_add(r, y & _F64M_ABS); }
    return r;
}
```

**A faster core, the same bits.** Replace everything from the y unpack to the pack with integer `%`, ten bits of gap
a step. r < 2⁵³, so r << 10 stays a positive i64. Cyrius has no count-leading-zeros, so `f64_from(r)`, which is
exact below 2⁵³, serves as one:

```cyrius
    if (ey == 0) { ey = 1; } else { my = my | _F64M_IMPL; }   # `%` needs no normalisation
    var n = ex - ey;
    var r = mx % my;
    while (n >= 10) { r = (r << 10) % my; n = n - 10; }
    if (n > 0) { r = (r << n) % my; }
    if (r == 0) { return sx; }
    var s = 1075 - (f64_from(r) >> 52);                       # 52 − floor(log2 r)
    if (s >= ey) { s = ey - 1; }                              # stop at the subnormal range
    return sx | (((ey - 1 - s) << 52) + (r << s));
```

**Verification** (a scratch harness, 2026-12-02, cyrius 6.7.18; not in-tree).
- **The program.** A Cyrius program prints x, y and every result as hex. The inputs are:
  - a 2,304-pair special grid: 24 values, each with both signs, every ordered pair. The values are 0, the smallest
    and largest subnormal, the smallest normal, 2⁻¹⁰²¹ and its predecessor, 2⁻⁵³, 0.1, 1, 1.5, 2, 3, 24, 360, 2π,
    1e17, 2¹⁰²³ and its predecessor, DBL_MAX, ∞, and quiet and signalling NaNs with payloads;
  - 10⁶ random pairs in eight classes: any bits; exponent gap within ±64; gap 0–10; within 2 ulps of an exact
    multiple; subnormal y; subnormal x and y; huge ratios (gaps up to about 2,046 binades); wraps (|x| ≤ 5e6 against
    24, 360, 720, 2π, 12, 0.1, 86,400 and 0.001).
- **The checker.** Python compares every line with glibc 2.44's `fmod` through ctypes, bit for bit, NaN payloads
  included. Every 50th finite pair, 20,024 per run, is also checked against exact `Fraction` arithmetic.
- **The runs.** 7 runs, **7,016,128 pairs**:
  - x86_64 ELF, 4 seeds;
  - aarch64, 2 seeds: built with `cyrius build --aarch64` and run under qemu-aarch64, as rasayan's oracle runs do;
  - PE under wine, 1 seed.
- **The results.** `f64_fmod` and `f64_rem_euclid` had **0 mismatches**, and the Fraction checks had 0. The `%` core
  and hisab 3.5.0's `f64_fmod` agree with `f64_fmod` on every pair. The hash of the result columns is the same on
  every target that ran a seed: x86_64, aarch64 and PE for seed 1, x86_64 and aarch64 for seed 2.
- **The code as printed.** Both blocks above, extracted from this file and compiled, passed another 1,002,304 pairs on
  x86_64 and on aarch64, with 0 mismatches.

**Cost** (x86_64, Ryzen 7 5800H, `cyrius bench`, with the timer floor subtracted). The C columns come from a separate
`gcc -O2` harness on the same rows. They are context, not a target.

| Row | `f64_fmod` (shift-subtract) | `%` core | glibc 2.44 `fmod` | x87 `fprem` |
|---|---:|---:|---:|---:|
| (3, 24): \|x\| < \|y\| | 11 ns | — | — | — |
| (25.5, 24): gap 0 | 21 ns | 15 ns | 3.8 ns | 10.0 ns |
| (1000.5, 24): gap 5 | 26 ns | 15 ns | 3.7 ns | 10.8 ns |
| (1e6 + 0.37, 24): gap 15 | 46 ns | 16 ns | 5.2 ns | 13.3 ns |
| (1e15, 24): gap 45 | 107 ns | 24 ns | 5.2 ns | 20.7 ns |
| (DBL_MAX, 2⁻¹⁰⁷⁴): gap 2,097 | 4.26 µs | 0.56 µs | 5.0 ns | 49.5 ns |
| 1,024 mixed pairs, x ∈ [−200, 200), y ∈ [4, 64) | 22 ns (the walk alone: 5) | 15 ns | 3.7 ns | 5.4 ns |

- **The rest.** `f64_rem_euclid(−1000.5, 24)` takes 27 ns (mixed: 23 ns). The inexact floor form it replaces takes
  7 ns (mixed: 9 ns).
- **The wrapper.** The public `f64_fmod` row goes through the wrapper, which costs 2–3 ns. The core alone measured 18,
  24 and 44 ns at gaps 0, 5 and 15, and 20 ns mixed. The `%` core was timed without it.
- **aarch64.** Under qemu-aarch64 (emulated, so only the ratios mean anything), mixed: `f64_fmod` 199 ns, `%` core
  138 ns, floor form 110 ns, the walk alone 44 ns.
- **Earlier numbers.** pravash measured the same shift-subtract body at 20 ns, against 7.3 ns for glibc through its
  Rust twin (ganita issue).

## Tests

Proposed gate rows:
- **`tests/tcyr/math/f64_fmod.tcyr`**, with expected bits from glibc:
  - fmod(1, 0.1) = `0x3FB9999999999996`
  - fmod(−7.5, 3) = −1.5
  - fmod(5.5, −2) = 1.5
  - fmod(1e17, 3) = 1
  - fmod(−6, 3) = −0
  - fmod(−0, 5) = −0
  - fmod(3, ∞) = 3
  - subnormals:
    - fmod(DBL_MAX, 3·2⁻¹⁰⁷⁴) = `0x0000000000000002`
    - fmod(2⁻¹⁰²², 3·2⁻¹⁰⁷⁴) = `0x0000000000000001`
    - fmod(DBL_MAX, 2⁻¹⁰⁷⁴) = +0
  - fmod(∞, 1), fmod(1, 0) and fmod(1, −0) = `0xFFF8000000000000`
  - fmod(`0x7FF0000000000001`, 1) = `0x7FF8000000000001`
  - fmod(1, `0xFFF8000000001234`) = `0xFFF8000000001234`
  - rem_euclid(−1e-20, 24) = 24.0
  - rem_euclid(−0, 24) = −0
  - rem_euclid(−1, ∞) = +∞
  - rem_euclid(−7.5, −3) = 1.5
  - rem_euclid(−25, 24) = 23
- **The 48 × 48 special grid** above, against a checked-in table of glibc's bits.
- **`tests/tcyr/crossos/`**: the same rows under `cyrius test --aarch64` and on PE, plus one determinism row: 10⁵
  xorshift pairs through `f64_fmod` folded into a hash, with the value pinned so it must match on every target.
- **`fuzz/f64_fmod.fcyr`**: random pairs checked against the other core as an independent oracle, plus the invariants
  |r| < |y|, sign(r) = sign(x), and r = x when |x| < |y|.
- **`benches/bench_float.bcyr`**: gap 0, gap 15, gap 2,097 and the mixed walk.

## Interactions

- **Builtin or `lib/math.cyr`: a library fn.**
  - Every builtin name is a reserved keyword (guide L701–709). A builtin `f64_fmod` would turn hisab's
    `public fn f64_fmod` into a compile error, in hisab's `src/`, its `dist/` and every vendored copy, and sankhya's
    `fn f64_fmod` / `fn f64_rem` too.
  - No SSE2 or AArch64 instruction computes it. x87 `fprem` is exact, but it is x86-only. aarch64 and agnos would need
    this body anyway, so x86 would be the odd target, and the gain would be speed only.
- **The polyfill convention does not apply.** math's `_f64_*_polyfill` fns exist because x86 lowers exp, ln, log2,
  exp2 and atan to x87 while aarch64 calls the polyfills, and the two are not bit-identical (`lib/math.cyr:53–71`).
  fmod has no hardware lowering. So there is one body, the same bits everywhere, no `_polyfill` name, and no "call the
  polyfill for identical bits" caveat.
- **Naming, next to `f64_floor` / `f64_trunc`.**
  - The builtins take C's names (`floor`, `trunc`, `sqrt`, `exp2`), so this is `f64_fmod`.
  - `f64_rem_euclid` takes Rust's name because it has Rust's semantics.
  - Rejected: `f64_rem` (sankhya's exact fn already has that name, and it reads as IEEE remainder), and `f64_mod`
    (it reads as a floored modulo, which neither fn is).
  - No repo under `~/Repos` defines `f64_rem_euclid` or `_f64_fmod`.
- **Name collisions.** A library `f64_fmod` duplicates hisab's, with the duplicate-fn warning and last definition
  winning ([`issues/archived/2026-11-11-duplicate-fn-across-bundles-last-wins.md`](../issues/archived/2026-11-11-duplicate-fn-across-bundles-last-wins.md)).
  - hisab 3.4.1+ (one body; 3.5.0's was run) returns the same bits on all 7.0 M pairs, so either definition winning
    is harmless.
  - sankhya's `f64_fmod` is the floor form with a 1e-12 guard and has no callers. It should go on sankhya's side.
  - jalwa's vendored hisab 2.11.2 has the trunc form. It should bump.
  - The private `_f64_fmod` keeps `f64_rem_euclid` right whichever public `f64_fmod` wins.
- **`%` on f64 operands.** 6.7.18 compiles `var c: f64 = a % b;` (`a`, `b` both `f64`) to the integer remainder of
  the bits, with no warning: 7.5 % 2.0 gives `0x001E000000000000`. Only `+ - * /` have f64 forms (guide L167). A
  later compiler change could lower that `%` to `f64_fmod`, or warn. That is not part of this bite.
- **ganita.** ganita includes `lib/math.cyr` (`lib/ganita.cyr:7`), so `f64_fmod` in math serves its consumers. Its
  issue can close by pointing here, or ganita can add `ganita_f64_fmod` as an alias.
- **The f64-surface issue.** Its `f64_fract` ask (trunc-based, Rust's `fract`) is not met by `f64_fmod(x, 1.0)`. That
  is x − trunc(x) exactly, but it gives −0 for a negative integer, where Rust's `fract` gives +0.
- **f32.** `f32_from(f64_fmod(f32_to(x), f32_to(y)))` is exact. Over 10⁶ random f32 pairs, 0 of 997,429 non-NaN
  results differ from glibc's `fmodf` (Python model). So soorat's f32 ask needs no second body.
- **IEEE `remainder`: not in this bite.**
  - Rust's std has no IEEE remainder, so no Rust port needs it for parity, and every motivating consumer is a Rust port.
  - The sites it would serve are centered wraps: dhvani's `dh_pv_wrap`, and sankhya's hour angle at
    `src/astro.cyr:974–975`. Those want a half-open [−π, π) or [−180, 180). `remainder` returns the closed
    [−|y|/2, |y|/2] with ties to even, so they would still need a fixup.
  - It is cheap to add later without touching these two: fdlibm `e_remainder.c` on `_f64_fmod`, a 24-line body, 32 ns.
    It passed the same 7.0 M pairs against glibc's `remainder`. The only differences were NaN results (256–265 per
    run), where glibc clears the sign bit and this family keeps the one rule above.

## Alternatives considered

1. **A compiler builtin**: x87 `fprem` on x86, this body elsewhere. Reserved names break hisab and sankhya. There is no
   accuracy gain, since both are exact. Two lowerings would need to agree on NaN bits.
2. **Put it in ganita, as its issue asks.** That works, but ganita is a 5,060-line fold released from its own repo.
   `lib/math.cyr` is the lighter include, and ganita includes it, so math serves both.
3. **Leave it to hisab.** "A library that needs only fmod would have to take all of hisab" (ganita issue). hisab has no
   rem_euclid, and four repos that vendor hisab 3.5.0 still wrote inexact forms.
4. **Only one of the two.** Ports need both. `%` serves pravash's sampler, prani and szal. `rem_euclid` serves
   mastishk, ranga, naad, soorat and ghurni's floored wraps. rem_euclid is three lines on top of fmod.
5. **Lower f64 `%` to it in the compiler first.** That is a language change, and it changes what code that compiles
   today computes. It belongs after the fn exists.
6. **Status quo.** mastishk adds a sixth private copy, and the inline forms keep being written.

## Open questions

1. **The invalid case's NaN bits.** The proposal returns `0xFFF8000000000000` (glibc x86-64, hisab, pravash; the
   ports' golden corpora were recorded on x86-64). The alternative is `0x7FF8000000000000`, Rust's `f64::NAN` and aarch64's
   default NaN. NaN operands keep their payload either way.
2. **Which core.** Core against core, the `%` core is 1.2–4.4× faster at gaps 0–45, 7.6× at the worst case, and
   bounded at 0.56 µs. The shift-subtract core is the shape fdlibm, musl, hisab and pravash share, with hisab's long
   verification record behind it. Both gave identical results on every pair. I'd land the `%` core.
3. **IEEE `remainder`.** Not in this bite, as argued above. Should it be next, beside `f64_fmod`?
4. **`%` on two f64 operands.** Should it lower to `f64_fmod`, warn, or stay the integer remainder of the bits?
5. **The wrapper.** It costs 2–3 ns. It goes away if hisab drops its copy once the stdlib pin has `f64_fmod`, and
   sankhya deletes its floor form.

## Another consumer: sharira (2026-12-02), `rem_euclid(1.0)` at both precisions

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L2) calls `rem_euclid(1.0)` in `Gait::limb_cycle_position`,
a limb's position in the stride cycle, for every limb every frame. Its tests call it 4 more times, for the phase lag
between limbs and the lift-off times. 1.2.0 is f32, so the f32 tier needs the binary32 remainder and 2.1.0's f64 tier
the binary64 one.

**Stand-in** (`sharira/src/mathx.cyr`). `_shar_fmod_core` is hisab 3.5.0's exact `f64_fmod`, by way of mastishk's and
jantu's copies. `_shar_fmod` widens, takes the binary64 remainder and narrows, which is exact. `_shar_rem_euclid` is core's line.

**Measured** (probe P2, `sharira/docs/development/port-parity.md` §6). 10⁶ seeded pairs per precision hash identically to
Rust's `rem_euclid` evaluated on Python's exact `math.fmod`, on x86_64 ELF, aarch64 and PE. The pairs are raw bit
patterns and near-integers (k, k ± 1 ulp, k + 0.25, k − 0.25, k − 0.75), mostly against 1.0. 94,329 of the binary32
results and 113,095 of the binary64 results are exactly |y|: the rounding edge in rule 5 (`rem_euclid(−1e-20, 24) =
24.0`), checked on three targets.

**For Interactions: a second strict-range caller.** sharira 1.2.0's `limb_cycle_position` is the caller rule 5
describes, with its own comment:

```rust
// rem_euclid keeps negative times in [0, 1); fract() does not.
// The result can round up to exactly 1.0 for tiny negative inputs.
let pos = (cycle_pos - offset).rem_euclid(1.0);
Some(if pos >= 1.0 { 0.0 } else { pos })
```

It is reachable in binary32. With an offset of 0.25 and `cycle_pos` one ulp below it, the difference is −2⁻²⁶, and
`−2⁻²⁶ + 1.0` rounds to exactly 1.0. mastishk's `wrap_24` and sharira's gait each add the same compare after the call.

**Ask.** The proposal as written, plus binary32 forms (`f32_fmod` / `f32_rem_euclid`), or a documented statement that
narrowing `f64_fmod` of two widened binary32 values is exact, which is what sharira's `_shar_fmod` relies on.
sharira's rem_euclid rows and P2's digests are the conversion check.
