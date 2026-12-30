# `var p: *P = &az;` with `az: Z[2]` compiles: the address of an array of structs has no struct type — RESOLVED

> ✅ **RESOLVED in v6.8.7** (the user's D3, 2026-12-29). The filed program stops at 7:17, *cannot initialise 'p: \*P' from '&az', a '\*Z' - a pointer to a different struct type*, and `take(&az)` the same way; `var z: *Z = &az;` and `var w = &az;` are as they were. The address of an array has the type everywhere now: `*(&az)` is its first element and a generic's `T` is bound by it. A tuple's address stays without a type. Held by `refused_in_every_spelling.sh` and `spelling_twins.sh`.

**Status:** ✅ **RESOLVED in v6.8.7** (see the banner). Was: 🟡 **OPEN** — reproduced on 6.8.5 and on the tree of 6.8.6, 2026-12-28. Refusing it changes what compiles, so it needs the
user's decision (below).
**Placement:** 6.8.7 (the user, 2026-12-29: refused, as every other spelling is)
**Discovered:** 2026-12-28, by the lane of 6.8.6 that refuses a pointer to one struct where a pointer to another is stored (its D1)
**Severity:** Low: a wrong value with no message, where the program names the wrong struct
**Affects:** cycc 6.8.5 and 6.8.6 on x86_64, aarch64 and riscv64 (each run)

## Reproduction

```cyrius
struct P { a: i64; b: i64; }
struct Z { y: i32; x: i32; z: i64; }
fn m(): i64 {
    var az: Z[2];
    var z: *Z = &az;
    z.y = 1; z.x = 2; z.z = 7;
    var p: *P = &az;
    return p.a == 1;
}
syscall(60, m());
```

Compiles with no message and exits **0**: `p.a` is `y` and `x` read as one word, 0x200000001.

| what is stored in a `*P` | 6.8.5 | 6.8.6 |
|---|---|---|
| `z`, a `*Z` | no message | refused: *a pointer to a different struct type* |
| `&s`, `s` a local `Z` | no message | refused, the same |
| `&az`, `az` a `Z[2]` | no message | **no message** |
| `take(&az)`, the parameter a `*P` | no message | **no message** |
| `&t`, `t` a tuple `(i64, i64)` | no message | **no message** |

6.7.17 left these addresses with no type on purpose, and 6.8.6's D1 lets an address with no type pass.

## The question

- `&az` counts as a `*Z`, so a `*P` refuses it and an untyped name stays the way out; or it stays as it is.
- A tuple has no name to compare, so `&t` stays as it is, unless its fields are to be compared with the struct's.

## Acceptance

If the first is chosen: the program above is refused once, at the value, in the words `&s` gets, at every place where D1 judges a store
and at an argument; `var z: *Z = &az;` and `var w = &az;` compile as they do today; on every target.
