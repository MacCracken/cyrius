# `o = &o2;` stores the address of `o2` in the first word of the struct `o`, with no message — RESOLVED

> ✅ **RESOLVED in v6.8.7** (the user's D4, 2026-12-29: `o = &o2;` with two structs of one type copies o2, and the address of another struct is refused). The filed program exits 0 (`o.a` is no address any more) and `o.a * 10 + o.b` is 56; a local, a global, a captured name and a field agree. Held by `crossos/struct_address_assign_copies.tcyr`. ⚠ One row of the table below was wrong: `var o: TT = &o2;` does not copy, it declares a handle, a second name for o2, before and after. `o = if (c) { &o2 } else { &o3 };` still stores an address (6.7.15's D15).

**Status:** ✅ **RESOLVED in v6.8.7** (see the banner). Was: 🟡 **OPEN** — reproduced on 6.8.5, 2026-12-28: a wrong value with no diagnostic; what to do needs the user's decision (below).
**Placement:** 6.8.7 (the user, 2026-12-29: it copies)
**Discovered:** 2026-12-28, by the scoping of 6.8.6's D1 (a pointer stored in a pointer to another struct); beside it, not part of it
**Severity:** Medium: a silent wrong value, compile rc 0, also under `--strict`
**Affects:** cycc 6.8.5 on x86_64, aarch64 and riscv64 (each run)

## Reproduction

```cyrius
struct TT { a: i64; b: i64; }
fn m(): i64 {
    var o = TT { 1, 2 };
    var o2 = TT { 5, 6 };
    o = &o2;
    return o.a == &o2;
}
syscall(60, m());
```

Exits **1**: `o.a` holds the address of `o2`, and `o.b` is still 2.

The declaration of the same shape does something else, and a word that is no address is at least warned about:

| statement, `o` an inline `TT` | result |
|---|---|
| `o = &o2;` | `o.a` is the address, `o.b` is untouched, **no message** |
| `var o: TT = &o2;` | copies `o2`: `o.a` is 5 |
| `o = o2;` | copies `o2`: 5 and 6 |
| `o = n;` with `n` a word | the first word, with the warning *assigning non-pointer to typed pointer* |

## The question

One of these, for the user to choose: copy, as the declaration does; or refuse it (*to copy it write `o = o2;`*). Either changes what
a program of today does or whether it compiles. A handle on the left (`var o: TT = alloc(16); o = &o2;`) is a rebind and stays as it
is (6.6.16's C2).

## Acceptance

The program above copies (`o.a * 10 + o.b` is 56) or is refused once, at the value, on every target. The rows for a local, a global, a
captured name and a field that is a struct (`w.s = &o2;`) agree.
