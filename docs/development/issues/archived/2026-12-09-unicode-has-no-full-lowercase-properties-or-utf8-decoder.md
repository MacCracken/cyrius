# `lib/unicode` has no full lowercase, the properties Rust's text functions read, or a strict UTF-8 decoder — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane uni, wave 2; UN-1 – UN-3 and UN-5 – UN-9, commits `d29da00ce`, `e5b8e1b54`, `f034793fb`, `e1248ae8a`, `ee7d21bb8`, `b8108f4d8`, `7ba4d8ef7`, `01c9a36f2`, with the review fixes `36b309d9b`, `2aad49382`, `451834aa7`. The filed repro, verbatim, exits 0; it was 12 on 6.7.18 and on 6.7.22. Every part of the proposed fix is in. **Data:** the tables are Unicode 18.0.0 (D7, the user, 2026-12-19). **Decoder:** UTF-8 is read strictly by the whole library, one U+FFFD a maximal subpart as Rust's `from_utf8_lossy` (D6), and is public in the new `lib/unicode/utf8.cyr`: `unicode_decode_utf8` and `unicode_utf8_valid`. **Full lowercase:** `str_lower_unicode` gives U+0130 as i and U+0307 and a word-final sigma as U+03C2 (D5); `unicode_to_lower` stays one to one. **Properties:** the new `lib/unicode/properties.cyr` has `unicode_is_alphabetic`, `unicode_is_whitespace` and `unicode_is_numeric`, as Rust's `char` methods, with `unicode_is_cased` and `unicode_is_case_ignorable`. **Speed:** a lookup searches one page of 256 code points: 81 to 89 % fewer instructions for `unicode_category`, 52 to 78 % for `unicode_to_lower`; the filed times were not measured again. Rows: tests/tcyr/text/unicode_tables_ucd.tcyr and unicode_properties_ucd.tcyr (every code point against the UCD), tests/tcyr/crossos/unicode_decode_strict.tcyr, unicode_lower_full.tcyr and unicode_properties.tcyr, axes 1c – 1g of tests/gates/toolchain/tool_writes_never_truncate.sh, and the 21 mutants of tests/data/mutants/unicode.txt. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09 (x86_64 Linux; aarch64 under qemu-user; PE under
wine 11.23).
**Placement:** 6.7.23 — stdlib: local time and Unicode (uni lane, wave 2, units U1 and U3; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D5 — Yes, str_lower_unicode becomes full lowercase.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D6 — Strict everywhere.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D7 — Move to 18.0.0.
**Discovered:** 2026-12-09, bhava's probe P5 (bhava `scripts/probes/p5_stdlib.cyr`, `docs/development/port-parity.md`
§14.12), which holds `lib/unicode` to bhava's Rust 1.100 reference (`scripts/oracle/text_ref.py`) over every code point.
**Severity:** Medium. A port of Rust text code cannot use `lib/unicode` for lowercase, `is_alphabetic`,
`is_whitespace` or `is_numeric`, and carries its own tables.
**Affects:** `lib/unicode/*` through 6.7.22 (Unicode 17.0.0 data), every target. What follows describes that state.

## Summary

Rust's `str::to_lowercase`, `char::is_alphabetic`, `is_whitespace` and `is_numeric` read full lowercase (SpecialCasing's
unconditional rows and Final_Sigma) and the Alphabetic, Cased, Case_Ignorable, White_Space and general-category-N
properties. `lib/unicode` has simple 1:1 lowercase and no Final_Sigma, no Alphabetic, Cased, Case_Ignorable or
White_Space table, and its decoder is not public and not strict.

## Reproduction

`repros/2026-12-09-unicode-has-no-full-lowercase-properties-or-utf8-decoder.cyr`. bhava's P5 measures, on three targets:
- lowercase departs from Rust at U+0130 (Rust gives `i̇`, two code points) and at Final_Sigma (P5-01), and at 20 more
  code points whose Age is 18.0 (P5-04: 21 in all);
- general category N departs at 323 code points, all Age 18.0 (P5-05); a sweep of every code point finds no others;
- the internal decoder (`lib/unicode/_decode.cyr`) decodes the overlongs C0 80 and E0 80 80 to U+0000, decodes the
  surrogate ED A0 80, F4 90 80 80 (past U+10FFFF) and the leads F5–F7, and gives one U+FFFD per byte of a truncated
  sequence where Rust gives one per maximal subpart; F8 was the first lead refused (P5-03).

## Proposed fix

Full lowercase with SpecialCasing's unconditional rows and Final_Sigma; tables for Alphabetic, Cased, Case_Ignorable,
White_Space and N; data at Unicode 18.0.0 (Rust 1.100's); a public strict UTF-8 decoder (refuse overlongs,
surrogates, values past U+10FFFF and F5–FF; one U+FFFD per maximal subpart, as Rust's `from_utf8_lossy`). A faster
category lookup too: `unicode_category` took 772 ns a call on x86_64 and 5,175 ns on a Raspberry Pi 4, `unicode_to_lower`
420 and 2,898 ns at 6.7.18 (bhava P7-06.03/.04, §14.14). jantu's unfiled Grapheme_Extend draft asks for the same lookup speed.
A separate memory-safety defect in `lib/unicode` was reported privately through SECURITY.md.

## Consumer-side workaround

bhava generates its own tables from UCD 18.0.0 (`scripts/oracle/gen_ucd.py`; `src/ucd.cyr` and `src/text.cyr` at M1b),
held to `text_ref.py` on 3,336,192 strings.
