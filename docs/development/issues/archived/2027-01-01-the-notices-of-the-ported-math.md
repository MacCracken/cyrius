# The notices of the math that the stdlib is ported from are missing — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.9** (commits 6ab676f11, 511cd13b6, 359c414e6, 23b3e8998, 8e5883165): the notices stand in `lib/math.cyr` in front of the code that they belong to, and in `lib/unicode`'s tables.
`LICENSE-THIRD-PARTY` has each text and names the functions, for a program to take along, in the repository and in every archive of a release. ganita's notices came with its 1.6.2, mabda's with its 4.6.0.
The look through the rest of `lib/` (ask 4) found Go's and RapidJSON's parts in the decimal reader of `lib/math.cyr`, Unicode's data, and eleven places in sigil, sankoch and bayan: their texts are in the file
now, and the comments come with [their next releases](../2027-01-01-three-folds-have-no-notices-in-their-source.md). Arm's first line is "2018-2026" today, and that is the one used.
Gate toolchain/third_party_notices.sh. CHANGELOG [6.8.9].
Was: 🟡 **OPEN** — a condition of two licenses, no wrong value. Read in 6.8.8's tree, 2027-01-01.
**Placement:** 6.8.9 (the user, 2027-01-01: "Yes, in 6.8.9"). No code changes: comments in one file, one new file, two sentences in the docs.
**Discovered:** 2027-01-01 while nidhi took shravan 2.12.11, which got the notices of libopus, FFmpeg and others that day.
**Severity:** Low. It concerns every program that holds `f64_sin`, `f64_cos`, `f64_ln`, `f64_exp` or what stands on them.
**Affects:** `lib/math.cyr` since 6.6.8 (ln, log2), 6.6.9 (sin, cos, atan) and 6.7.21 (Arm's exp and exp2), up to 6.8.8

## Summary

`lib/math.cyr` says itself what it is ported from:

| Here | From | License |
|---|---|---|
| ln, log2 | fdlibm 5.3 `e_log.c`; FreeBSD msun `e_log2.c`, `k_log.h` | Sun's, below |
| sin, cos, atan, the reduction by π/2 (`_f64_rem_pio2`), 2/π and π/2 in chunks | fdlibm 5.3 / FreeBSD msun `s_sin.c`, `s_cos.c`, `s_atan.c`, `k_sin.c`, `k_cos.c`, `e_rem_pio2.c`, `k_rem_pio2.c` | Sun's |
| exp, exp2 | Arm's optimized-routines, `math/exp.c`, `exp2.c`, `exp_data.c` | MIT, or Apache 2.0 with the LLVM exception |

Sun's license asks for one thing: "provided that this notice is preserved". MIT asks that its copyright line and its permission
notice go along with every copy. Neither text is in `lib/`, in `docs/` or in the release. The comment on exp names the license
and not the notice.

## Ask

1. The two texts as a comment in `lib/math.cyr`, in front of the code they belong to. A project vendors that file alone, so a
   file beside it in this repository never reaches it.
2. A file of the release with both, for the programs: a compiled program has no comments, and MIT wants the notice in "all
   copies". shravan, jalwa, dhvani and nidhi have such a file, `LICENSE-THIRD-PARTY`, since 2027-01-01, and a check in CI that
   it is still the text of the vendored source. One file for the whole stdlib would serve every project.
3. The folded libraries the same way, each in its own repository first: **ganita** (pow, tan, expm1, log1p from fdlibm; filed
   there today) and **mabda** (DirectXTex's BC7 tables; filed there today).
4. A look through the rest of `lib/` once. Only `math.cyr` and `ganita.cyr` were read for this. A search for "ported from",
   "a port of", "taken from" and "derived from" also finds sankoch, sigil, bayan, patra, sakshi, sandhi and a few more: most of
   them will be ports of our own code or of a standard.

## The texts

From FreeBSD's msun, `main`, 2027-01-01. `s_sin.c`, `s_cos.c`, `s_atan.c` and others say "SunPro" in place of "SunSoft":

```
Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.

Developed at SunSoft, a Sun Microsystems, Inc. business.
Permission to use, copy, modify, and distribute this
software is freely granted, provided that this notice
is preserved.
```

`e_rem_pio2.c` adds "Optimized by Bruce D. Evans."

Arm, from the head of `math/exp.c` and from `LICENSE` in optimized-routines, 2027-01-01:

```
Copyright (c) 2018-2019, Arm Limited.
Copyright (c) 1999-2022, Arm Limited.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
