# `x < 0.5` on an f32, and four other float mixes, compile with no diagnostic and compute on the bits — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane flang, wave 3; FL-1 – FL-9, FL-14 and FL-16, commits `5817a84b8`, `875bc0da0`, `b3363ce42`, `6223c419e`, `fbfaa30ff`, `a17b99128`, `c85aed353`, `9779e0b4d`, `751eca964`, `0f83aa640`, `fef66d215`, with the review fixes `053771596`, `a414d93a6`, `049e9649b`, `e09a63b0f`. All eight items are in, and of the filed script's 22 open forms none is left: 8 compute the right value and 14 warn with the types named, their values unchanged. **Right now:** a float literal beside an f32 is an f32 on either side (F1a, F1b; D1, the user's, 2026-12-19), and an f32 stored into an f64 is widened exactly (F3a – F3f; D2, the user's, 2026-12-19). **Warned:** an f32 beside an integer or an f64 variable (F1c – F1f, F2a – F2d), an integer constant into a float builtin (F4a – F4c), `%` on a float (F5a, F5b), and W6 says "f64 and f32"; these are agent defaults under ADR-002. Items 7 and 8 are 6.7.22's f7 and f8 (the user's, 2026-12-18): `var x = a[i];` takes a float element's type, and `a *= 2.0;` on an f32 computes the f32 result. Run unedited the filed script still exits 2, "a control is silent": its control C5 wants `x + 0.25` to warn, and D1 makes it right and silent. Rows: tests/gates/diagnostics/f32_mix_warn.sh (the filed program verbatim, C5 judged by its value), tests/tcyr/crossos/f32_mixes.tcyr, f32_compound_literal.tcyr, float_element_copy.tcyr and f32_into_f64_widens.tcyr, f64_int_mix_warn.sh axes 24 – 26 and const_checked.sh FM1 / FM2. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09. The repro exits 1.
**Placement:** 6.7.23 — floats: f32, fma and float text (flang lane, wave 3, unit F1; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D1 — The literal is an f32 on either side.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D2 — 0.5, widened exactly.
**Discovered:** 2026-12-07 to 2026-12-09, by bhava's Rust → Cyrius port (bhava 2.1.0, an f32 library), probes P1 and
P0: `bhava/scripts/probes/p1_math.cyr` (P1-04.40) and `bhava/scripts/probes/p0_forms.cyr`, written up in
`bhava/docs/development/port-parity.md` §9 and §14.1.
**Severity:** Medium. Each form is a silent wrong value, and item 1 is the form every f32 port writes first: Rust's
`if x < 0.5` on an `f32`. A consumer-side checker works around it (below).
**Affects:** cycc 6.7.18, the front end, so every target: the repro's 27 values are the same on x86_64 ELF, aarch64
(qemu) and PE (wine).

## Summary

The float diagnostics at 6.7.18 cover an f64 on either side and f32 arithmetic: kind 0 (an f64 compared with a
non-f64), kinds 1 and 2 (`+ - * /` with an f64 on one side and not the other), kind 4 (an integer constant into an
f64 or f32 slot, a user fn's argument included since 6.7.11) and kind 5 (an f32's `+ - * /` with a non-f32 right
operand, since 6.6.11). Five mixes that involve an f32 or a float builtin are not covered. Each compiles with no
diagnostic and computes on the bit patterns:

1. **An f32 compared with a non-f32 right operand.** The f32 compare reads its right operand's low 32 bits as a
   binary32. `x < 0.5` compares x with +0.0 (0.5's binary64 has zero low bits), `x < 1` and `x < n` with the smallest
   subnormal, and `x < d` and `x == d` with the low word of d's binary64. Its f64 mirror `d < 1` warns (kind 0), and
   so does `x + 0.25` (kind 5).
2. **An integer left of an f32.** `n < x` compares n with x's word as integers, and `n * x`, `2 * x` and `0 - x` are
   integer arithmetic on x's bits (`2 * x` at x = 1.5 is 0x7F800000, +inf). Kinds 0 and 2 warn on the same forms when
   the right operand is an f64.
3. **An f32 value into an f64 slot keeps its binary32 bits.** `var e: f64 = x`, `e = x`, an f64 parameter, an f64
   field, `return x` from a `: f64` fn and `var e: f64 = a * b` all store the binary32 bits in the low word: 0.5
   becomes 0x000000003F000000, a subnormal. The mirror, an f64 value into an f32 slot, rounds since 6.7.6.
4. **An integer constant passed to a float builtin's f64 parameter.** `f64_sqrt(4)` is 2^-536 (0x1E70000000000000),
   `f64_floor(7)` is +0 and `f32_from(7)` is +0. The same constant passed to a user fn's f64 parameter warns (kind 4,
   6.7.11's ARG-7, whose list of argument paths names no builtin).
5. **`%` with a float left operand** is the integer remainder of the bit patterns: 5.5 % 2.0 is 0x00B00000 at f32 and
   7.5 % 2.0 is 0x001E000000000000 at f64. `proposals/archived/2026-12-02-exact-f64-fmod-and-rem-euclid.md` records the f64
   case under Interactions and leaves a diagnostic out of its bite.

And one text:

6. **Kind 0 names the wrong type** for an f64 compared with an f32: `d < x` and `0.5 < x` say "comparison mixes f64
   and integer operands".

**Measured but not asked here.** bhava's probe found these silent as well. Each is documented, deliberate or filed:

- an untyped `var u = <expr>` of anything but a typed name, a field or a `: f64` call holds an integer (6.6.11 M3's
  narrow default);
- a `*f64`'s deref is an integer operand, and a float stored through an untyped or integer pointer writes 8 bytes
  (the guide);
- an integer variable or a `: i64` call's result stored into a float slot keeps its bits (ADR-002's boxed idiom).
  The f32-return convention that sharira's section of `2026-11-15-f32-returns-consts-and-f16.md` describes, which
  jantu and bhava use too, `var r: f32 = f(x);` with `f` declared `: i64`, relies on it until `: f32` returns land;
- `var y: f32 = 0.1 * 0.1` is f64 constant arithmetic rounded once (6.7.6's rule);
- a truth test of a float (`archived/2026-11-16-f64-truth-test-is-not-diagnosed.md`), a float builtin's result as a
  comparison's operand (the subject of `archived/2026-11-16-guide-builtin-result-compare-note-is-stale.md`), a captured float
  in a closure (`archived/2026-11-15-closure-captured-f64-is-untyped-in-arithmetic.md`) and an `# f32` fn's bits as an operand
  (`2026-11-15-f32-returns-consts-and-f16.md`) have issues of their own.

## Reproduction

`repros/2026-12-09-f32-comparison-and-other-float-mixes-are-not-diagnosed.sh` writes one program under
`build/upstream-repros/f32-float-mixes/`. Each form is one fn on one line, so the script matches each warning to its
form by line. It builds the program once, runs it, and prints each form's value, the right value and the warnings on
its line. Two controls (C0, C5) must warn, and three exact forms (N1a, N1b, N4) must stay silent. A form counts as
fixed when it is diagnosed or its value is right. From the repo root, on cyrius 6.7.18, x86_64 Linux:

```
$ bash docs/development/issues/repros/2026-12-09-f32-comparison-and-other-float-mixes-are-not-diagnosed.sh; echo $?
F1a  x < 0.5 [x 0.25] = 0, right 1, wrong 1 | warned 0
F1b  x == 0.5 [x 0.5] = 0, right 1, wrong 1 | warned 0
F1c  x < 1 [x 0.5] = 0, right 1, wrong 1 | warned 0
F1d  x < n [x 0.5, n 1] = 0, right 1, wrong 1 | warned 0
F1e  x < d [x 0.25, d 0.5] = 0, right 1, wrong 1 | warned 0
F1f  x == d [x 0.5, d 0.5] = 0, right 1, wrong 1 | warned 0
F2a  n < x [n 1, x 0.5] = 1, right 0, wrong 1 | warned 0
F2b  n * x [n 2, x 1.5] = 0x7f800000, right 0x40400000, wrong 1 | warned 0
F2c  2 * x [x 1.5] = 0x7f800000, right 0x40400000, wrong 1 | warned 0
F2d  0 - x [x 1.5] = 0xc0400000, right 0xbfc00000, wrong 1 | warned 0
F3a  var e: f64 = x [x 0.5] = 0x000000003f000000, right 0x3fe0000000000000, wrong 1 | warned 0
F3b  e = x [x 0.5] = 0x000000003f000000, right 0x3fe0000000000000, wrong 1 | warned 0
F3c  x to an f64 parameter [x 0.5] = 0x000000003f000000, right 0x3fe0000000000000, wrong 1 | warned 0
F3d  p.w = x, w: f64 [x 0.5] = 0x000000003f000000, right 0x3fe0000000000000, wrong 1 | warned 0
F3e  return x from a : f64 fn [x 0.5] = 0x000000003f000000, right 0x3fe0000000000000, wrong 1 | warned 0
F3f  var e: f64 = a * b [a 0.5, b 3] = 0x000000003fc00000, right 0x3ff8000000000000, wrong 1 | warned 0
F4a  f64_sqrt(4) = 0x1e70000000000000, right 0x4000000000000000, wrong 1 | warned 0
F4b  f64_floor(7) = 0x0000000000000000, right 0x401c000000000000, wrong 1 | warned 0
F4c  f32_from(7) = 0x00000000, right 0x40e00000, wrong 1 | warned 0
F5a  x % y [x 5.5, y 2] = 0x00b00000, right 0x3fc00000, wrong 1 | warned 0
F5b  d % e [d 7.5, e 2] = 0x001e000000000000, right 0x3ff8000000000000, wrong 1 | warned 0
W6   d < x [d 0.25, x 0.5] = 0, right 1, wrong 1 | warned 1: comparison mixes f64 and integer operands
C0   d < 1 [d 0.5] = 0, right 1, wrong 1 | warned 1: comparison mixes f64 and integer operands
C5   x + 0.25 [x 0.5] = 0x3f000000, right 0x3f400000, wrong 1 | warned 1: f32 arithmetic with a non-f32 right operand
N1a  x < 0 [x -1] = 1, right 1, wrong 0 | warned 0
N1b  x < f32_from(0.5) [x 0.25] = 1, right 1, wrong 0 | warned 0
N4   f64_from(7) = 0x401c000000000000, right 0x401c000000000000, wrong 0 | warned 0
warnings on the forms' lines: 3; open: 22 of 22 (silent and wrong, or W6's text)
repro: DEFECT PRESENT (a float mix compiles silently and computes on the bits)
1
```

The same program built with `--aarch64` (run under qemu) and `--win` (run under wine) prints the same 27 rows, and
`--bounds` adds no warning. bhava's `p0_forms.cyr` pins a wider set on the same three targets, in a warning-free build
of 252 lines: item 1 is P0F-01.01–.03, .06, .08, .10–.11, .16, .20–.28 and P0F-02.02–.03 (an integer const, an
untyped integer global, a parenthesized sum, a `*f32`'s deref and a const chain on the right too); item 2 is
P0F-01.12–.15, .17 and P0F-05.01, .05, .06, .18, .20; item 3 is P0F-07.01–.05 and P0F-08.02–.03; item 4 is
P0F-07.38–.40, .57 and .58; item 5 is P0F-05.03–.04 (−1.5 % −1.5 at f32 gives +0, where fmod gives −0); item 6 is
`p0_forms.compile`'s facts P0F_01_19 (`0.5 < x`) and P0F_02_08 (`d < x`).

## Root cause

Read at the 6.7.18 tag (the tree's `src/` is unchanged since):

- **Item 1.** `src/frontend/parse/expr/pexpr.cyr:291–301`, `_PLOGIC_ATOM`: the f64 arm checks its right operand
  (`_FLT_TYPE_WARN(S, 0)` at :293, the integer literal 0 exempt), and the f32 arm (:297–301) calls `EF32_CMP` and
  checks nothing.
- **Item 2.** The integer-left compare arm (:304) warns only for an `F64_TYID` right operand, and so does
  `_INT_F64_MIX` (:249–256), which the integer `+ - * /` arms call.
- **Item 3.** `_f32_init_round` (`src/frontend/parse/expr/postfix.cyr:49`) narrows an f64 value stored into an f32
  slot and returns at once for any other slot type. Nothing widens an f32 value stored into an f64 slot. The slot
  paths call it and `_IFS_CHECK`, which judges integer constants only: `postfix.cyr:58` (a declaration),
  `assign.cyr:627`, `stamp.cyr:608` and `:795` (an f64 parameter, and an operator fn's f64 right operand:
  `_IFS_CHECK` only; the f32 arms at :609 and :796 also round), `decl/field.cyr:2213`, `decl/struct_lit.cyr:603`
  and `decl/gvar.cyr:592`. A `: f64` fn's `return` has no check either.
- **Item 4.** `_PARSE_INTRIN_IMPL` (`src/frontend/parse/expr/intrin.cyr:816`) parses each float builtin's argument
  with `PCMPE` and never calls `_IFS_CHECK`: `f64_sqrt` at :844, `f64_floor` at :852, `f32_from` at :862, and the
  other one-argument arms around them (read, not run).
- **Item 5.** The `%` arm (`src/frontend/parse/expr/term.cyr:213–214`) emits `EIDIV` whatever its left operand's type,
  where the `*` and `/` arms dispatch on it.
- **Item 6.** `_FLT_TYPE_WARN` (`pexpr.cyr:218`) has one kind-0 text, "f64 and integer", and :293 uses it for every
  non-f64 right operand.

## Proposed fix

Warn-only throughout, the ADR-002 posture of kinds 0 to 5, with `CYRIUS_TYPE_CHECK=0` silencing it. Triage may split
the items; they share `_FLT_TYPE_WARN` and one repro.

1. In `_PLOGIC_ATOM`'s f32 arm, warn when the right operand is not f32, with the test the f32 `+ - * /` arms use for
   kind 5 (`_FBR_ST(S) != F32_TYID`, `term.cyr:134`), so that `x < f32_from(0.5)` stays silent. Keep the literal-0
   exemption (`x < 0` is exact). `x < 0.0` is exact too (0.0's low 32 bits are +0.0) and could share it. A new text,
   for example "comparison mixes f32 and a non-f32 operand".
2. Treat an `F32_TYID` right operand as `F64_TYID` is treated in the integer-left compare arm (:304) and in
   `_INT_F64_MIX`, with an f32 text.
3. At the f64 slot paths, widen a typed f32 value exactly with `EF32_TO` (what `f32_to` emits), the mirror of
   `_f32_init_round`, or warn there ("an f32 stored into an f64 slot keeps its binary32 bits"). Widening changes what
   such code computes; the warning changes nothing.
4. In `_PARSE_INTRIN_IMPL`, `PF64BIN` and `PF64CMP`, run `_IFS_CHECK` with kind 1 on each binary64 parameter's
   argument (`f64_*`'s and `f32_from`'s), with kind 4's exemptions (0, a hex pattern at or above 2^52, a runtime
   value). `f64_from`'s integer parameter is not checked. `f32_to`'s binary32 parameter is better left out: a hex
   binary32 pattern passed to it is a bit idiom, and kind 4 at f32 warns on every nonzero pattern (bhava's P0F_07_64:
   `var f: f32 = 0x3F800000;` warns).
5. In the `%` arm, warn when the left operand is typed f64 or f32, or lower it to the proposal's `f64_fmod` once that
   lands.
6. Name the f32 in kind 0's text when the right operand is one: "comparison mixes f64 and f32 operands". Widening the
   f32 there (`EF32_TO`) would also make `d < x` exact.

## Two more forms, decided by the user (2026-12-18: "Yes, all eight")

Both were met by 6.7.22's lane arrays, reproduced on 6.7.21 and on 6.7.22's tree, x86_64. Unlike items 1 to 6 they are not
warn-only: each one's value changes, so each needs a migration note.

7. **An untyped variable takes a float element's type.** `var x = a[i]` of an f64 array holds an integer today, where
   `var x = s.y` of an f64 field holds an f64, so naming the element first changes the result:

   ```cyrius
   fn main(): i64 { var a: f64[2]; a[1] = 2.5; var x = a[1]; return f64_to(x * 2.0); }
   ```

   warns "integer arithmetic with an f64 right operand" and returns 0; `var x: f64 = a[1];` returns 5. The rule: the
   variable is an f64 (or f32) when the subscripted element is one, over an array, a `*T` name, a `*T` field and an inline
   array field. It takes these elements out of 6.6.11 M3's narrow default ("Measured but not asked here", above).
8. **`OP=` on an f32 with an f64 literal computes the f32 result.**

   ```cyrius
   fn main(): i64 { var a: f32 = 2.5; a *= 2.0; return f64_to(f32_to(a)); }
   ```

   warns "f32 arithmetic with a non-f32 right operand" and returns 0, not 5: the literal's binary64 bits are read as a
   binary32. The rule: a float literal on the right of an f32 target's `+= -= *= /=` is rounded to f32 (6.7.6's rule for
   a store), for a local, a global, a field, an element and a `*f32`. The plain forms (`a * 2.0`, kind 5) are the same
   mix and are settled with it.

Acceptance for both: the values on x86_64, aarch64, cx and PE for every base named, and the programs whose result changes
named in the migration notes.

## Consumer-side workaround

bhava's `scripts/gen_f64.py --check` refuses every form above in bhava's sources
(`bhava/docs/development/port-parity.md` §14.10), and bhava's `CLAUDE.md` (f32 hygiene) spells them out for review:
- compare an f32 only with `f32_from(<decimal>)` or a typed f32;
- convert an integer with `_bhv_of_int` before it meets an f32;
- cross from f32 to f64 only through `_bhv_widen` (`bhava/src/mathx.cyr:294`, which calls `f32_to`);
- pass `4.0`, never `4`, to a builtin;
- take a float remainder with `_bhv64_rem_euclid` (`bhava/src/mathx.cyr:568`).
