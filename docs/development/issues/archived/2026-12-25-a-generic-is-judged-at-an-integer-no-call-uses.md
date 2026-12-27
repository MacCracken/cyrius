# A generic that joins a `T` value and an f64 in one `if` value is refused at its definition, though every call is at f64 — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1). The two filed programs give 5 and 7 on every target. Such an error waits and is printed once, at its place, when something uses the generic at an integer: with `g(2, 1)` in place of the f64 call the first program is refused at 1:55, as before. What is wrong at every type is still refused where it is written, but for one kind the review of the repair found: an if value inside an operator or a call, in a branch of another, is quiet until something uses the generic. Rows: `generic_judged_where_used.sh`, `generic_judged_where_used.tcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, answered: the user (2026-12-25): a generic is not judged at an i64 that nothing calls it at. Reproduced on 6.8.3 and
6.8.4.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, checking 13,000 random generic bodies of the lane's row 4 (D7) against real instantiations
**Severity:** Medium — valid programs are refused; the way out is to write the f64 fn, or to take the field read out
**Affects:** 6.8.3 and the 6.8.4 lang lane, every target (the front end); not tested on earlier versions

## Summary

A generic's body is parsed once with `T` read as i64 (its base), and that reading is judged where the generic is written.
When the body means something only at another type, the definition is refused whether the generic is called at that type,
at several, or not at all. Two shapes, one cause.

## Reproduction

**1. An `if` value of a `T` and an f64** — `g` is called at f64 alone:

```cyr
fn g<T>(x: T, n: i64): T { return if (n) { x } else { 1.5 }; }
fn m(): i64 { var v: f64 = g(2.5, 1); if (v > 2.0) { return 5; } return 6; }
syscall(60, m());
```

```text
error:<source>:1:55: if expression branches differ in type: an f64 here, an integer before it
```

Expected: exit 5. The same line without the call is refused too. These compile in the same generic, and give 5:

```cyr
fn fl(a: f64): f64 { return a; }
fn g<T>(x: T, n: i64): T { var v = x + 1.5; if (x == 1.5) { return fl(x); } return x; }
fn m(): i64 { var v: f64 = g(2.5, 1); if (v > 2.0) { return 5; } return 6; }
syscall(60, m());
```

**2. A field of a generic call's `T` result** — `g` is called at a struct alone:

```cyr
struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn g<T>(r: *T): i64 { return idv(*r).a; }
fn m(): i64 { var t = TT { 7, 8 }; return g(&t); }
syscall(60, m());
```

```text
error:<source>:3:33: cannot take a field of the result of 'idv': it does not return a struct
```

Expected: exit 7. With a field read of a `T`-typed name in the body as well (`x: T` and `+ x.b`), the generic is known to have
no integer instance (6.7.16's D1) and the program compiles: 15.

Of the random bodies about 220 of 13,000 were refused though one of twelve types satisfies them: nearly all by shape 1 in the
set that reads no field of a `T`, and in the other set by shape 2, by a `dyn` formed from a `*T` (`dd(h)`) and by
`(*(h + 1)).a`.

## Root cause

The base is one reading, and only a field read of a `T`-typed name, found in the tokens, makes the generic one with no
integer instance. Every other error of the base is said at once. The report of shape 1 is `_ie_mix_err`'s, asked by
`_ie_kind` (`src/frontend/parse/ctrl.cyr`).

## Acceptance

- Both programs give their exit code on x86_64, aarch64, riscv64, cx and Windows.
- A call that does bind the generic to an integer is refused, once, naming the error: `fn m(): i64 { return g(2, 1); }` in
  place of shape 1's `m`.
- A generic nothing calls whose body is wrong at every type is still refused where it is written (6.8.1's D4; 6.8.4's D7).
- Rows in `tests/gates/frontend/stub_body_type_checked.sh` or `if_expr_checked.sh`; the review's generators
  (`tw3.py`, `tw5.py`) find no body refused that one of their twelve types satisfies.
