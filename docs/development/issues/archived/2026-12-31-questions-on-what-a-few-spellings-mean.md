# Questions on what a few spellings mean: an operator with an untyped parameter, a `cstring` for a `Str`, and seven more — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.9**: each item has the user's answer of 2027-01-01 (Q1, Q2, Q8 and Q9, and what an earlier decision answered, a to f).
1 refused, "declare the type" (795d17f3b; a left operand for a parameter `: i64` too, 1ce3cf323) · 2 refused, "write str_from(p)", and `p + 1` with it (e66465f5d) · 3 `w.s = pa;` and `o = pa;`
copy the struct (3e9cc5173) · 4 `hs(pa)` binds S, and the program that crashed exits 56 (545acd301) · 5 both refused (790b2a263 the float, c4cae9586 the array) · 6 refused, as the assignment is (fe6daace3) · 7 `println(42)`
and `println(0)` print, `println(1.5)` is refused by name (7eaaa358e) · 8 refused everywhere, `s.len` or `s.data` (3c80278ea) · 9 `f(0)` calls `f_int` as `f(NUL)` does, with a warning where f asks for a 0 (7eaaa358e).
Rows in tests/gates/frontend/refused_in_every_spelling.sh (CP, AQ, DP, OL, UO, SN, TF), spelling_twins.sh (PN, GN) and overload_arity_dispatch.sh, and crossos/int_value_routes_int_overload.tcyr.
What the work left open is in [a new file](../2027-01-01-more-questions-on-what-a-few-spellings-mean.md). CHANGELOG [6.8.9].
Was: 🟡 **OPEN** — each program below was run with 6.8.7 and with 6.8.8's tree, 2026-12-31, on x86_64, and with the
new compiler on aarch64, riscv64 and cx too. Both compilers give the same but in item 9.
**Placement:** 6.8.9 (agent default, 2026-12-31: the answers are the user's, in one round at its open)
**Discovered:** 2026-12-30 by the documentation sweep (item 1, its small find 9), the others by 6.8.8's lanes
**Severity:** Low to medium: wrong values and crashes with no message. Item 2 stands in none of 3,490 sources (the tree's,
the folds', vidya's); the others were not counted
**Affects:** cycc 6.8.7 and 6.8.8, every target

## Summary

In each item two spellings of one thing do not agree, or one of them is neither right nor refused. Every answer changes what
a program gives or whether it compiles, so none was taken in passing. What is asked each time: shall the second spelling do
what the first does, or be refused?

## The items

The programs need `lib/syscalls.cyr`, `alloc`, `str`, `fnptr` and `tagged`. `S` is a struct of two words, `P3` one of three.

**1. An operator whose function has an untyped parameter passes an address, the call by name the first word.** The first
parameter: `fn P3_sub(x, y: P3)`, `p - q` and `P3_sub(p, q)`. The second: `fn S_add(x: S, y)`, `o + q` and `S_add(o, q)`. The
guide documents the address for an operator over 8 bytes. 6.8.7's rule is that one spelling is judged as the other. The
program for the first is in [the other file of this day](2026-12-31-four-forms-that-read-a-word-where-a-struct-is-meant.md),
its form 3; for the second (exits **2**):

```cyrius
struct S { a: i64; b: i64; c: i64; }
fn S_add(x: S, y): i64 { return y == 7; }
var g: S = S { 7, 1, 2 };
fn f(p: S, q: S): i64 { return (p + q) + S_add(p, q) * 2; }
syscall(60, f(g, g));
```

**2. A `cstring` as an ARGUMENT for a `Str`, and as an operator's operand.** `tl(p)` with `fn tl(s: Str)` and `p: cstring`
passes the address of the text as if it were the header, with no message, and so does `o + p`. The literal, `tl("abcd")`, is
wrapped. Everywhere else a `cstring` is refused for a `Str` since 6.8.8 (b16). `var s: Str = p + 1;` is not refused either.

```cyrius
fn tl(s: Str): i64 { return str_len(s) == 4; }
fn m(p: cstring): i64 { return tl(p) * 4; }
syscall(60, m("abcd"));      # 0; 4 with tl("abcd")
```

Refuse it, or wrap it as the literal is?

**3. The name of an array of pointers where a struct is wanted.** With `var pa: *S[2];` `w.s = pa;` stores the address of the
struct that the first pointer names in w.s's first field, with no message, and `o = pa;` does with a warning. `w.s = p;` and
`o = p;` with `p: *S` copy the struct. Since 6.8.8 `*pa` and `pa` are p's twins in other places (b30, b31).

**4. That name for a generic's `x: *T`** binds T to an `i64`, where `p: *S` binds S. `hs(pa)` with
`fn hs<T>(x: *T): i64 { return sizeof(T); }` is 8 and `hs(p)` 16. And this one crashes, compile rc 0:

```cyrius
struct S { a: i64; b: i64; }
var g: S = S { 5, 6 };
fn hh<T>(x: *T): T { return *x; }
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var o: S = hh(pa); return o.a * 10 + o.b; }
syscall(60, m());
```

**5. Two calls that crash with no message, where the operator is refused by name.** A name that holds an `f64` for a tuple
parameter, `S_mul(o, f)` with `fn S_mul(x: S, y: (i64, i64))` (the literal, `S_mul(o, 1.5)`, is refused), and the name of an
`i64[2]` for a `p: *Str`, `tp(a)` (on cx that one gives a wrong number).

**6. `var h: *P2 = *p;` with `p: *P3`** keeps p's first word and warns, where the assignment `h = *p;` is refused.

**7. `println` of a literal.** `println(42)` is refused, *passing integer literal 42 to 'println' which expects a cstring*,
`println(0)` compiles and crashes, and every other number prints since 6.8.8 (b50). `println(1.5)`, and a name that holds an
`f64`, crash too. One rule for all of them?

**8. Arithmetic with a `Str` that a call gave, outside what 6.8.8 refuses.** In a closure `x - s` is refused (b51). In a
function `x - s`, and in a closure `s * 2`, with the name in front, compute with the address of the header and say nothing.
In a function an inline `Str` gives its data pointer in `x - s`.

**9. A constant 0 for a `cstring` with an `_int` sibling.** With `fn f(s: cstring): i64`, `fn f_int(n: i64): i64` and
`const NUL = 0;`, `f(NUL)` calls `f_int` since 6.8.8 and called f before. The literal, `f(0)`, calls f, as NULL.

## Proposed fix

None is meant to be taken without an answer. Where to look (read, not tried; under `src/frontend/parse/`): 2 and 5
`_op_rhs_arg` in `fn/call_agg.cyr`, which holds the operator's operand to these rules; 3 and 4 `_anm_pw` in
`expr/deref.cyr`; 7 and 9 `_ik_arg` in `fn/call_kind.cyr`; 8 `_cwp_strh` in `expr/closure.cyr`.

## Workaround

Write the type: of the parameter (1), `str_from(p)` (2), `var p: *S = pa;` (3, 4), `println_int(x)` (7), `s.data` or `s.len`
(8), the literal 0 (9).

## Acceptance

Each item has an answer and a row that holds it, in `spelling_twins.sh`, `refused_in_every_spelling.sh` or
`crossos/int_value_routes_int_overload.tcyr`, or the guide says that it stays.
