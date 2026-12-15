# A string builder's grow never frees the outgrown buffer, whatever its allocator — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane growth, wave 1; commits `073ee2db5`, `b7a32e7f6`, `2716c9457` and `0b81f725b`; bayan 1.11.5 from lane bayanf, wave 2, `dc9c56f87`. The filed probe (4,096 × 64 B through a counting freeing Allocator) now makes 13 allocations and 11 frees; it made 0 frees. Its 12 grows start from the inline buffer, so 11 out-of-line buffers are outgrown, and the inline buffer is never freed. Under 6.7.21's a3 (agent default, 2026-12-14), a builder is one 96-byte block (it was 88) that records its Allocator at sb + 88. A grow on the bump heap goes through `realloc_via`, its top block in place: 1 MB of putc + build is 2.05x its result, 3.10x before. A grow through any other Allocator is `alloc_via` + copy + `free_via` through the owner. The plain appenders grow through the recorded owner, and an `_a` appender through the `a` it passes, which then becomes the owner. A builder in a full fixed arena now exits 'str_builder: alloc failed' where it spilled to the global heap. pramana's and bodh's asks are closed by `str_builder_putc_a`, `str_builder_add_byte_a`, `str_builder_add_json_str_a` and `str_builder_add_json_cstr_a` (a3's names), which return -1 with the builder unchanged; add_json_str_a takes the escaped length in one grow, so a refusal leaves no half-written string. `_sb_grow_a`, which they call to reserve room, refuses a negative or wrapping size (-1) where it answered 0. bayan 1.11.5, re-vendored byte-identical by lane bayanf, drops its own free of the outgrown buffer after `_sb_grow_a`; under 1.11.4, poison reported a double free. Rows: tests/tcyr/stdlib/str_builder_grow_frees.tcyr, tests/gates/memory/capacity_cap_exits.sh rows 7 – 11, tests/gates/memory/stdlib_alloc_refusal_sentinels.sh, and bayanf's tests/tcyr/stdlib/bayan_grow_frees_once.tcyr. CHANGELOG [6.7.21] § Growth paths, the stdlib pass P2a and P1's string builder — freelist failure injection, `vec` / `str_builder` / the map rehash free what they outgrow, two-block constructors, `sock_bind`: GR-16, GR-17, GR-19, GR-16r)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN**, verified on cyrius 6.7.18 (x86_64), 2026-11-13.
**Placement:** 6.7.21 — the stdlib pass, phase P1: the str builder (growth lane, wave 1, unit G5; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-11-13, by pravash 2.0.1's hardening review (its JSON writers, `pravash/src/json.cyr`).
**Severity:** Low–medium. Nothing is corrupted. A program that writes large texts into fresh builders grows the heap
by about twice each text's size.

## Summary

`_sb_grow_a(a, sb, n)` (lib/str.cyr) allocates the doubled buffer through `a`, copies, and drops the old buffer
without freeing it, even when `a` is a freeing allocator. A builder also doesn't record its allocator, so a writer
handed someone else's builder can't know which allocator its buffer came from, and so can't free it.

## pravash's numbers

One `VofField.to_json` of a 256 × 256 field (262 KB of text) into a new builder took 1.05 MB: every doubling's
buffer, from 64 bytes up. Ten such writes took 10.7 MB. A builder that is cleared and reused stops growing once it
holds the largest text, and pravash documents that meanwhile.

## Asked for

1. **`_sb_grow_a` frees the old buffer through `a`** (or the inline one stays as it is).
2. **A builder records its allocator** (`str_builder_new_a`'s), so a grow uses it without the caller passing it again.

## Also needed: pramana, non-aborting forms for the writers that have none (2026-11-15, cyrius 6.7.18)

Five builder writers end the process when a grow fails: `str_builder_putc`, `str_builder_add`, `str_builder_add_cstr`,
`str_builder_add_int` and `str_builder_add_json_str` (`lib/str.cyr`: each calls `_sb_die`, exit 1, after "str_builder:
alloc failed"). `add`, `add_cstr` and `add_int` have `_a` forms that return −1 instead. `putc` and `add_json_str` have
none, so a library can't escape a JSON string with the stdlib, or call a printer written on `putc`, without risking
its consumer's process. impetus's shortest f64 printer (`src/fmtf.cyr`, which pramana and pravash vendor for
serde_json's text) writes through `putc`, `add_cstr` and `add_int`.

**Asked for:** `str_builder_putc_a(a, sb, ch)` and `str_builder_add_json_str_a(a, sb, s)`, returning −1 on a failed
grow as the other `_a` forms do.

**Meanwhile** pramana's JSON writers (`src/json.cyr`, M1 part d4) reserve the room first with `_sb_grow_a`, which
returns −1:
- 32 bytes before each f64 (serde_json's longest f64 text is 24 bytes, measured over 25,200 doubles);
- the exact escaped length before each string.

Then `fmtf.cyr`'s printer and `str_builder_add_json_str` never grow the builder, so they never reach `_sb_die`. A
reservation that can't be had is `PMN_ERR_OUT_OF_MEMORY`; pramana's tests ask for 2^62 bytes and get it back as a
code. The reservations are marked `UPSTREAM(L14)` and go when the two `_a` forms ship.

## Also needed: bodh (2026-12-03, cyrius 6.7.18)

bodh 2.0.0's JSON writers (`src/json.cyr`, ledger L6) are pramana's, and carry its stand-in: `_bdh_json_w_reserve`
grows the caller's builder through `str_builder_add_a` before the printers run, so that `str_builder_putc`,
`_add_cstr` and `_add_int`, which end the process when they can't grow, never have to. A writer then returns
`BDH_ERR_OUT_OF_MEMORY` instead. bodh's docs tell a caller to reuse one cleared builder, since an outgrown buffer is
never freed. Non-aborting forms of those three writers would retire the reservation, and a grow that frees the old
buffer the advice.
