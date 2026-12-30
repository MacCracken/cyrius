# `idv<i64>(t)` with a struct of 16 bytes passes its first word, with no message — RESOLVED

> ✅ **RESOLVED in v6.8.7** (the user's D3, 2026-12-29: what one spelling refuses, every spelling refuses). The filed program stops at 3:52, *a struct value cannot be passed to an integer parameter - 't' is the struct 'TT', passed to parameter 'x' of 'idv'*; so do `two<i64, i64>(1, t)` and a parameter that an argument before it makes an integer, `pick(1, t)`. Held by `tests/gates/frontend/refused_in_every_spelling.sh`.

**Status:** ✅ **RESOLVED in v6.8.7** (see the banner). Was: 🟡 **OPEN** — reproduced on 6.8.5, 2026-12-28: a wrong value with no diagnostic; what to do needs the user's decision (below).
**Placement:** 6.8.7 (the user, 2026-12-29: refused, as every other spelling is)
**Discovered:** 2026-12-28, by the check of 6.8.6's plan for the two generic calls (D3); not one of them, and not their cause
**Severity:** Medium: a silent wrong value, compile rc 0, also under `--strict`
**Affects:** cycc 6.8.5 on x86_64, aarch64 and riscv64 (each run)

## Reproduction

```cyrius
struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn m(): i64 { var t = TT { 7, 8 }; return idv<i64>(t); }
syscall(60, m());
```

Exits **7**, the struct's first word. The type argument says that the parameter is an `i64`, and a plain fn with an `i64` parameter
refuses the same struct:

| call, `t` a `TT` of 16 bytes | result |
|---|---|
| `idv<i64>(t)` | **7** |
| `two<i64, i64>(1, t)` with `fn two<A, B>(n: A, x: B): B` | **7** |
| `gi<i64>(t)` with `fn gi<U>(x: U): i64 { return sizeof(U); }` | 8: the instance is the `i64` one |
| `w(t)` with `fn w(n: i64): i64` | refused: *a struct value cannot be passed to an integer parameter - 't' is the struct 'TT', passed to parameter 'n' of 'w'* |
| `idv(t)`, `idv<TT>(t)` | right |

## The question

Refuse it at the argument, in the words `w(t)` gets, or leave it. Refusing stops programs from compiling that compile today, so it
is the user's. A struct of 8 bytes or less is its own word and is not part of this.

## Acceptance

If it is refused: each row above that gives 7 is refused once, at the argument, on every target, in a plain fn and in a generic
whose own parameter is the type argument. `idv<i64>(5)`, `idv<TT>(t)` and `idv<T>(x)` at each T keep their bytes.
