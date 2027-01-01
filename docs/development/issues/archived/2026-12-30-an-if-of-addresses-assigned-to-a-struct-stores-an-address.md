# `o = if (c) { &o2 } else { &o3 };` stores an address in the first field of `o`, where `o = &o2;` copies — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (the user's E1; commit b40ed7f43): the program exits 6, and each other place copies too: a field, `*p`, a
global, a parameter, a `for` step, a captured name, an if inside an if. A branch that points at another struct is refused, a handle on the left
rebinds. Rows IE of spelling_twins.sh, OBs and OBt of refused_in_every_spelling.sh, crossos/struct_address_assign_copies.tcyr. CHANGELOG [6.8.8] E1.
Was: 🟡 **OPEN** — decided; run with 6.8.7, 2026-12-30. The change is written and needs its review.
**Placement:** 6.8.8 (the user, 2026-12-30: "Next release picksup the issues")
**Decision (user, 2026-12-30):** it copies the struct, as `o = &o2;` does since 6.8.7 (D4). This replaces what 6.7.15's D15 left an if-expression of
pointers in a struct's place: one word.
**Discovered:** 2026-12-29, by 6.8.7's lanes R and U
**Severity:** Medium: a wrong value; no message with two addresses, a warning when a branch is a pointer's name
**Affects:** cycc 6.8.7 and before, every target; the cause is in the front end

## Reproduction

Exits **2**: `o.a` holds the address of o2 and `o.b` is still 2. Want 6:

```cyrius
struct S { a: i64; b: i64; }
fn m(): i64 { var o = S { 1, 2 }; var o2 = S { 5, 6 }; var o3 = S { 7, 8 }; o = if (o.a) { &o2 } else { &o3 }; return o.b; }
syscall(60, m());
```

With a `var p: *S = &o2;` and `{ p } else { &o2 }` it is the same, with the warning *assigning non-pointer to typed pointer*.

## What is known

22 lines in `src/frontend/parse/decl/handle.cyr`: `_hl_psrc_asg` asks a new `_hl_psrc_ie`, which reads such an if-expression by `_pa_ie`. Lane U wrote
it with rows for `spelling_twins.sh` and `crossos/struct_address_assign_copies.tcyr`, a mutant and the guide's sentence. The patch is
`~/.cache/c6/s687_keep/0001-an-if-of-addresses-copies.patch` on anshan. Its `src/` part applies to 6.8.7; its hunk in the guide has to be put in by hand,
for lane V changed the lines around it.

## Acceptance

The program exits 6, on every target. So does each other place of a struct: a field `w.s = if ..`, `*p = if ..`, a global, a captured name, and an if inside
an if. A branch that points at another struct is refused, as today. A handle on the left still rebinds, and `var x: S = if (c) { &o2 } else { &o3 };` stays
the handle it is.
