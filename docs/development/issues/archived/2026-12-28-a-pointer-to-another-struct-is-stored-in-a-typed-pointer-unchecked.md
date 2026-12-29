# `var s: *Size = &at;` takes the address of another struct, which `width(&at)` refuses — RESOLVED

> ✅ **RESOLVED in v6.8.6** (the user's D1, the first proposal below). The filed program is refused at 7:20, *cannot initialise 's: \*Size' from '&at', a '\*Pos' - a pointer to a different struct type*, and so is each row of the table that was taken, and `*pp = q`, a value of several and `a, b = f();`; through an untyped name it compiles, warns and exits 7 as before. A handle of another struct and a `Str` count (agent default a6), `p + 36` between two structs is this error and no warning any more (a5), an argument is refused in a branch of an `if` value and for a method's `Str` (a7), and a pointer of another depth is refused at each of these places (an agent default). Taken as before: `&i` of a word, a match payload bound to its own struct, a handle as the destination (a8). Not covered: the address of an array of structs and of a tuple, which have no struct type ([its own issue](../2026-12-28-the-address-of-an-array-of-structs-has-no-struct-type.md), which waits for the user). Rows: `struct_pointer_store_refused.sh`, `struct_pointer_stores.tcyr`. CHANGELOG [6.8.6].

**Status:** ✅ **RESOLVED in v6.8.6** (see the banner). Was: 🟡 **OPEN** — reproduced on 6.8.5, 2026-12-28: a wrong value with no diagnostic; decided (D1, below).
**Placement:** 6.8.6 (the user, 2026-12-28). Never 7.x.
**Decision (user, 2026-12-28, at the 6.8.6 open):** D1 — refuse it: at the declaration, the assignment, the field, the literal's
element and the return, in the words an argument gets; a match payload bound to its own variant's struct stays legal.
**Discovered:** 2026-12-28 during vidya's rewrite of its 80 Cyrius examples to 6.8.5
**Severity:** Medium: a silent wrong value, compile rc 0
**Kind:** decision (refusing it stops such programs compiling)
**Affects:** every cycc tried: 6.6.3, 6.7.15, 6.7.24, 6.8.5; x86_64 and aarch64 (qemu)

## Summary

Since 6.7.16 (D97) a pointer to another struct is refused as the argument of a `*S` parameter, and since 6.7.17 (D10, D11, D107)
at more shapes of a call and, for a pointer of another depth, in a declaration or an assignment. A pointer of the same depth to
another struct is still taken everywhere a pointer is **stored**. The variable then has the declared type, so the argument check
passes too: storing the pointer first is a way past D97.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
struct Size { w; h; }
struct Pos { y; x; }
fn width(s: *Size): i64 { return s.w; }
fn main(): i64 {
    var at = Pos { 7, 3 };
    var s: *Size = &at;
    return width(s);
}
sys_exit_group(main());
```

Expected: refused at the declaration, as `width(&at)` is (*cannot pass 'at' to a parameter of a different struct type in a call to
'width'*). Actual: `cyrius build --strict` prints nothing, and it exits **7**, which is `at.y` read as a width.

Measured on 6.8.5 with `--strict`, x86_64, `z` a `Z` and `q` a `*Z`, into a `*P`:

| Shape | Today |
|---|---|
| `take(&z)`, `take(q)` | refused |
| `var p: *P = &z;` | taken, no message |
| `var p: *P = q;` | taken, no message |
| `p = &z;`, `p = q;` | taken, no message |
| `h.p = &z;` with `p: *P` | taken, no message |
| `H { &z }` | taken, no message |
| `return &gz;` from a `: *P` fn | taken, no message |
| `var gp: *P = &gz;` in the declaration zone | taken, no message |

Beside them, and perhaps their own question: `var p: *P = &i;` with `i` a word, and `var p: *i32 = &w;` with `w: i64[2]`, are
taken too. The first is how untyped memory gets a type, so a rule for structs should leave it alone.

## Root cause (if known)

Not looked for in `src/`. By what it does, the compare that D97 added runs for an argument alone (speculation).

## Proposed fix

The user's to decide, per D97's precedent ("Refuse it at the argument"):

1. **Refuse it** where both sides are known structs and differ, in the words an argument gets, at the declaration, the
   assignment, the field, the literal's element and the return. An untyped address, `alloc(..)`, `0` and a handle of the same
   struct still pass.
2. **Warn**, as *assigning non-pointer to typed pointer* does today, and refuse under `--strict`.

A program that means it can go through an untyped name, `var a = &at; var s: *Size = a;`, which already warns (*assigning
non-pointer to typed pointer*) and says that a type is being given up.

## Consumer-side workaround (if any)

None needed in vidya: no example does it. It was met while checking what the compiler catches.
