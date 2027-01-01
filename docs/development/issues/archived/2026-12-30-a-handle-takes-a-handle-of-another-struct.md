# `h = hz;` binds a handle to a handle of another struct, where a pointer to that struct is refused — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (the user's E2; commit f2bc730d1): each row of the table is refused once, at the value, in the third row's
words. A `Str` counts as a handle of a struct. Rows HH of refused_in_every_spelling.sh. CHANGELOG [6.8.8] E2.
Was: 🟡 **OPEN** — decided; run with 6.8.7, 2026-12-30.
**Placement:** 6.8.8 (the user, 2026-12-30: "Next release picksup the issues")
**Decision (user, 2026-12-30):** refuse it when the two handles are of different structs. This replaces 6.6.16's rule that a handle rebinds at any pair of
struct types, for handles as 6.8.7 did for pointers.
**Discovered:** 2026-12-29, by 6.8.7's lane V
**Severity:** Medium: another struct's fields are read, with no message
**Affects:** cycc 6.8.7 and before, every target; the cause is in the front end

## Reproduction

Exits **7**, a field of z:

```cyrius
struct S { a: i64; b: i64; }
struct Z { z: i64; y: i64; }
fn m(): i64 { var z = Z { 7, 8 }; var o = S { 1, 2 }; var hz: Z = &z; var h: S = &o; h = hz; return h.a; }
syscall(60, m());
```

| where, `hz` a handle of a `Z` | 6.8.7 |
|---|---|
| `h = hz;` in a function | takes it |
| `var h: S = hz;`, hz a global, or at top level | takes it |
| `var h: S = hz;`, hz a local of the same function | refused: *cannot copy 'hz' into a variable of a different struct/vector type: 'h'* |
| `h = hz;` in a closure that captured hz, with an `h` of its own | refused, the same |
| `h = pz;` with `pz: *Z`, `h = &z;` | refused since 6.8.7 |

## Acceptance

Each row is refused once, at the value, in the words of the third row, on every target. A handle of the same struct, an untyped pointer, `alloc(..)`, a
byte buffer and an `i64` go on rebinding. Whoever means to lay S over the memory goes through an untyped name, `var a = hz; h = a;`, which 6.8.7 takes with
a warning; ecosystem-migration.md names it.

Lane V counted what it stops among the 2,787 sources of this tree and the twelve folds: four files, all cyrius's own tests. The guide says twice that a
handle of another struct rebinds.
