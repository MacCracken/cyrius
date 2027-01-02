# sigil, sankoch and bayan name the code they took over, and do not have its notices beside it

**Status:** 🟡 **OPEN** — comments in three folded libraries, no wrong value. Read in 6.8.8's `lib/`, 2027-01-01.
**Placement:** 6.8.11 (each fold has a second release there).
**Discovered:** 2027-01-01, by the look through `lib/` that [the filing on `lib/math.cyr`](archived/2027-01-01-the-notices-of-the-ported-math.md) asks for
**Severity:** Low. From 6.8.9 on, `LICENSE-THIRD-PARTY` has every one of these texts, in the repository and in each release.
**Affects:** sigil 3.16.5, sankoch 2.10.8, bayan 1.11.12, and their copies in `lib/`

## Summary

A project vendors a file of `lib/` alone, so the text belongs beside the code too. `lib/math.cyr` and `lib/unicode` have theirs since 6.8.9,
ganita since 1.6.2, mabda from 4.6.0 on. Three folds were released on 2027-01-01 before the look was made. Each was read beside its source:

| Where | From | What to put there |
|---|---|---|
| sigil `src/sha_ni.cyr`:25-30 | Linux's `sha256_ni_asm.S`, Intel | Intel's BSD notice. ⚠ The comment says that sigil takes the GPL half. That half names version 2 only and sigil is GPL-3.0-only, so it has to name the BSD half |
| sankoch `src/brotli_dict.cyr`:31, `src/brotli.cyr`:509, `src/brotli_enc.cyr`'s head | google/brotli 1.2.0 | the Brotli Authors' MIT text. The comment names a file that only sankoch's repository has, and calls the dictionary alone MIT: functions of the encoder are ports too |
| sankoch `src/bzip2.cyr`:74 | libbzip2 1.0.8 | bzip2's license |
| sankoch `src/zstd.cyr`:2158 and 2701 | facebook/zstd 1.5.7 | Zstandard's BSD license |
| sankoch `src/huffman.cyr`:179, `src/deflate.cyr`:153 | zlib's `puff.c` | the notice in `puff.h` |
| bayan `src/dtoa.cyr`:14 | RapidJSON's `dtoa.h` | RapidJSON's notice and dtoa-benchmark's copyright line |
| bayan `src/markdown.cyr`:46-48 | commonmark.js, cmark-gfm | John MacFarlane's BSD notice, and the sentence "the code is bayan's" put right |
| bayan `src/markdown_unicode.cyr`, by `scripts/gen-md-unicode.py`:161 | Unicode 18.0.0 | Unicode's notice, written by the generator |
| bayan `src/markdown_entities.cyr`, by `scripts/gen-md-entities.py`:36 | the WHATWG's `entities.json` | the WHATWG's notice, written by the generator |
| bayan `src/pdf.cyr`:405-412, by `scripts/gen-widths.py`:334-340; and :9319 | Adobe's font metrics and glyph list | Adobe's words on the metrics; the glyph list's notice |

## Ask

The text of each section of `LICENSE-THIRD-PARTY` as a comment at the place named above. Then the section loses its line "Not in the file yet.":
`tests/gates/toolchain/third_party_notices.sh` turns red at the refold until it does.

## Not settled, to be read once more there

- `_ctz_posixrules_a` in `lib/chrono_tz.cyr`, and the same function in bayan: about ten lines follow the three cases of glibc's `__tzfile_default`
  (LGPL 2.1 or later). They are written to give `date`'s answers, with data structures of their own.
- sigil's `_ghash_clmul_absorb` follows a sample function in a white paper of Intel's. The edition that the comment cites could not be read.
