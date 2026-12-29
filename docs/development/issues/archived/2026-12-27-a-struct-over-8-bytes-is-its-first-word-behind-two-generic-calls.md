# A struct over 8 bytes becomes its first word behind two shapes of a generic call — RESOLVED

> ✅ **RESOLVED in v6.8.6** (the user's D3: refused as their neighbours are). The first program stops at 3:29, *a struct value cannot be returned as i64 - 'idv' returns the struct 'TT'*, the second at 3:69, *cannot assign 'idp(&u).a: i64' from 't', which is the struct 'TT' - store it through a '\*TT' or bind a field*, once each, on every target; at an integer and at a struct of 8 bytes or less both keep their bytes. By an agent default (a4) what had the same two causes is refused too: `idv<Bx<TT>>(b)` and its field used as a number in a plain function, a generic that something uses at an i64, and an inline enum's `V(n) =>` or `W() =>` over an integer that a generic call or a `T` gives. Not covered: `idv<i64>(t)`, whose list itself says i64 ([its own issue](../2026-12-28-an-explicit-i64-type-argument-takes-a-structs-first-word.md), which waits for the user). Rows: `struct_result_type_refused.sh` SWT, SWTS and TGD, `inline_enum_refused.sh` M21 and M22, `struct_behind_a_generic_call.tcyr`. CHANGELOG [6.8.6].

**Status:** ✅ **RESOLVED in v6.8.6** (see the banner). Was: 🟡 **OPEN**: a wrong value, no diagnostic. Reproduced on 6.8.4 and on 6.8.5's
tree, on x86_64, aarch64, riscv64 and cx.
**Decision (user, 2026-12-28, at the 6.8.6 open):** D3 — refuse both, as their neighbours are.
**Placement:** 6.8.6 — found by 6.8.5's review of the generics. Never 7.x.
**Discovered:** 2026-12-27, by lane decl's unit N2 and its review
**Severity:** Medium: a silent wrong value, compile rc 0
**Affects:** `return g<T>(x);` in a generic fn that returns `i64`, and a store through `g(&local).field`, `g` a generic fn

## Reproduction

```cyrius
struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn g<T>(x: T): i64 { return idv<T>(x); }
fn m(): i64 { var t = TT { 7, 8 }; return g(t); }
syscall(60, m());
```

Exits 7, the struct's first word. `return idv(x);` in the same fn is refused: *a struct value cannot be returned as i64 -
'idv' returns the struct 'TT'*.

```cyrius
struct TT { a: i64; b: i64; }
fn idp<U>(x: *U): *U { return x; }
fn m(): i64 { var t = TT { 7, 8 }; var u = TT { 1, 2 }; idp(&u).a = t; return u.a * 10 + u.b; }
syscall(60, m());
```

Exits 72: `t`'s first word went into the i64 field. Through a plain `fn ipp(x: *TT): *TT` it is refused: *cannot assign
'ipp(&u).a: i64' from 't', which is the struct 'TT'*.

Every neighbour measured is refused already, so these are two holes in one rule, not a rule of their own:

| shape | result |
|---|---|
| `return idv<T>(x);` in `fn g<T>(x: T): i64`, at a struct of 16 bytes | **7** |
| `return idv(x);` there; `return idv<TT>(x);` and `return idv(x);` in a plain fn | refused |
| `var v: i64 = idv<T>(x);`, `w(idv<T>(x))` with `w(n: i64)` there | refused |
| `idp(&u).a = t;`, `idp<TT>(&u).a = t;`, `idp(&u).a = mk();` | **72** |
| `idp(p).a = x;` with `p: *TT`; `ipp(&u).a = t;` with a plain `ipp` | refused |

## The question

Refusing the two makes programs stop compiling that compile today, so it is the user's: refuse them as their neighbours are
(the likely answer), or leave them.

## Acceptance

If they are refused: both programs stop at compile time, at the call and at the stored value, once, in the words of the
neighbour, on every target. `return idv<T>(x);` at a scalar T, and the store of an i64 through `idp(&u).a`, keep their bytes.
A row for each in the gates that hold the neighbours.
