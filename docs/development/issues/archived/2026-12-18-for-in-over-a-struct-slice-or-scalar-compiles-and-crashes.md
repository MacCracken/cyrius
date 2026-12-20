# `for x in` over a struct, a slice or a typed scalar compiles as a vec walk and crashes at run time — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane enum, wave 2; commit `fcec5ad49`, with the review fixes `e5d6d027d` and `5bcfb9d33`, and `b94135c30` for a gate row that walked a literal. **The filed repros**, verbatim, are one error at the collection and no binary, on the x86_64, aarch64, cx and PE compilers: `` `for .. in` walks a range or a vec, and 'q' is the struct 'Q' `` for the struct, the same with 'an i32', 'a u128' and 'an f64' in its place, and for the slice `` 's' is a slice - write `for i in 0..s.len { .. s[i] .. }` ``; `for x in &s` over the filed `[i64]` still gives 6. Refusing a slice and naming the loop is D12, and refusing by name a value that cannot be a vec is D13, both the user's (2026-12-19). **Not as the filing's acceptance words it:** the advice for a slice is D12's counted loop, not `for x in &s`, because that walk reads 8 bytes a step; over elements of any other width it is refused too. **Beyond the two decisions, agent defaults:** that `&s`, an integer constant, a string literal, a vector value and a one-word struct that can hold no address. A `Str`, which gave wrong values and no crash, is refused under D13, and an inline enum (`enum E: union`, new in this release) and its `tag` are refused by name. An untyped, `i64`, `u64`, `cstring`, `Vec` or `*T` value, a struct handle and a one-word struct that may hold a vec's address are walked as before. Rows: tests/gates/frontend/misread_forms_refused.sh G1 - G72 (refused), the GV rows (what still runs) and LG1 - LG4 (`--syntax-only`), 783 rows in all, 28 mutants on the judge's classes; closure_declared_names_not_captured.sh IC1. CHANGELOG [6.7.23] § Enums that carry their data inline: `enum E: union`, EN-1, EN-1r, EN-1r2, EN-8)

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-18 on 6.7.22's wave-3 base (`806b94f90`) and on its finds lane, x86_64.
**Placement:** 6.7.23 — `for x in` over a value that is no vec (enum lane, wave 2, unit E1; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D12 — Refuse it and name the loop to write.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D13 — Refuse it by name.
**Discovered:** 2026-12-18, by the review of 6.7.22's lane finds (f1, `for x in a` over a fixed array). Older than that lane.
**Severity:** Medium (a crash with no message).
**Needs the user's decision:** refuse these by name as f1 refuses a fixed array, or iterate a slice. f1 names fixed arrays
only, and a refusal stops programs that compile today.

## Reproduction

```cyrius
include "lib/alloc.cyr"
include "lib/vec.cyr"
struct Q { x; y; }
fn main(): i64 {
    var q: Q;
    q.x = 1; q.y = 2;
    for x in q { }
    return 0;
}
```

Compiles with rc 0 and no message, then exits 139 (SIGSEGV). The same with `var t: i32 = 10;`, `var t: u128 = 10;` and
`var t: f64 = 1.5;` in place of `q`. A slice, with lib/slice.cyr included:

```cyrius
fn main(): i64 {
    alloc_init();
    var a: i64[3];
    a[0] = 1; a[1] = 2; a[2] = 3;
    var s: [i64] = 0;
    s.ptr = &a; s.len = 3;
    var n = 0;
    for x in s { n += x; }     # rc 0, exit 139; `for x in &s` gives 6
    return n;
}
```

## Cause

PARSE_FOR (src/frontend/parse/ctrl.cyr) takes any collection that is no range for a vec's address. Since f1, `_for_in_arr`
refuses one that is a fixed array; a struct value, a slice's value and a typed scalar still go through `vec_len`. A slice's
value is its data pointer, so the first element's storage is read as a vec's header.

## Acceptance

The user picks the rule. If it is a refusal: one error at the collection with what to write (`for x in &s` for a slice),
rows beside misread_forms_refused.sh's F rows, on the four compilers. If a slice is iterated: `for x in s` gives what `for x
in &s` gives. An untyped variable that holds a vec's address, and an `i64` one, stay as they are. The guide's for section and
the migration note say it.
