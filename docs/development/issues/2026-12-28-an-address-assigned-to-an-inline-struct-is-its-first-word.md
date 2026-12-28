# `o = &o2;` stores the address of `o2` in the first word of the struct `o`, with no message

**Status:** 🟡 **OPEN** — reproduced on 6.8.5, 2026-12-28: a wrong value with no diagnostic; what to do needs the user's decision (below).
**Placement:** unpinned — 6.x-line backlog, for the user to place. Never 7.x.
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
