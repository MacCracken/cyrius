# A receiver, a branch or a type list that one reader does not know: fourteen older defects that 6.8.6 left — RESOLVED

> ✅ **RESOLVED in v6.8.7** (the user's D3, 2026-12-29: what one spelling refuses, every spelling refuses). Run again on 6.8.7: C1 exits 3, C2 15, C3 4, D1 44, D3 19, D4 6; A1, A2, A3, B, C4, D2 and E2 are refused once, at the value, with a message. **E1 is no defect** and is unchanged: the guide gives `1 + t` and the unary operators the first word (agent default a10). F: sixteen nested calls take 25 M instructions. Held by `tests/gates/frontend/spelling_twins.sh`, `refused_in_every_spelling.sh` and `crossos/spelling_twins.tcyr`.

**Status:** ✅ **RESOLVED in v6.8.7** (see the banner). Was: 🟡 **OPEN** — each program below was run with 6.8.5 and with the tree of 6.8.6, 2026-12-29: both have each defect. Six can be
repaired as they are (C1, C2, C3, D1, D3, D4). The other eight refuse, or may refuse, what compiles today and need the user's word (*The
questions*).
**Placement:** 6.8.7 (the user, 2026-12-29: what one spelling refuses, every spelling refuses)
**Discovered:** 2026-12-28 and 2026-12-29, by the checks and the reviews of 6.8.6 (random programs, and lines compared with their twins)
**Severity:** Medium: compile rc 0 and no message, three die with SIGSEGV (A1, A2, C3) and six give a wrong value (B, C4, D1, D2, E1, E2). C1 gives
one with a warning, and C2, D3 and D4 refuse a right program
**Affects:** cycc 6.8.5 and 6.8.6 on x86_64, aarch64 and riscv64 (each run, the last two under qemu). The causes are in the front end

They are one kind of defect. A value is typed before it is parsed, by a reader that walks its tokens, and each of these readers knows some
spellings of a receiver, a branch or a list and not others. Where it does not know one it answers "a word", and nothing is said.

Programs with `fncallN` or a closure begin with these lines, the others need nothing:

```cyrius
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
```

## A. `fncallN(&f, ..)` as a branch of an `if` value

6.8.6 types such a branch as what `f` returns, where that is a struct of 8 bytes or less or a float (`_ie_icall`, `_ie_rcl`,
`src/frontend/parse/ctrl.cyr`). `_ie_rcl` answers "an integer" for the rest.

**A1. A struct over 8 bytes.** SIGSEGV, with no message; `{ mt(6) }` there is *an if expression branch cannot be a struct value over 8 bytes*:

```cyrius
struct T3 { a: i64; b: i64; }
fn mt(k: i64): T3 { var r = T3 { k, 9 }; return r; }
fn m(): i64 { var c = 1; var b: T3 = if (c) { fncall1(&mt, 6) } else { fncall1(&mt, 7) }; return b.a; }
alloc_init();
syscall(60, m());
```

A vector is the same: with `fn mv(k: i64): i64v2`, `var b = if (c) { fncall1(&mv, 6) } else { fncall1(&mv, 7) };` is a word that is no lane.
To repair: `_ie_rcl` answers the struct and the vector, and `_ie_kind` refuses them. It then refuses `{ fncall1(&mt, 6) } else { 5 }` too,
which gives the first word today (question 1). A callee held in a variable stays a word: nobody knows its type.

**A2. Two kinds of such a call, stored in a struct.** SIGSEGV, with no message. Beside a call of another kind the branch is a word again, and
the word is taken for the struct's address:

```cyrius
struct Q { a: i64; }
fn mk(k: i64): Q { var r = Q { k }; return r; }
fn mf(k: i64): f64 { return 2.5; }
fn m(): i64 { var c = 1; var b: Q = if (c) { fncall1(&mf, 1) } else { fncall1(&mk, 2) }; return b.a; }
alloc_init();
syscall(60, m());
```

**A3. Beside an integer `fncall1(&mk, 6)` is taken and `callptr(&mk, 6)` is refused.** With `Q` and `mk` as above,
`var x = if (c) { fncall1(&mk, 6) } else { 5 };` is 6, and with `callptr` it is *if expression branches differ in type: an integer here,
struct 'Q' before it*, as with `mk(6)`. 6.8.6 left the first as it was, for programs use it (question 2). One rule would settle A2 as well.

## B. In a closure a captured vector is a branch

Exit **0**, with no message: `x` is the address of the closure's copy. In the function `{ v } else { v }` is refused, *an if expression branch
cannot be a vector, u128 or slice value*:

```cyrius
fn m(): i64 {
    var v: i64v2;
    store64(&v, 6);
    var f = |n| { var x = if (n) { v } else { v }; return x == 6; };
    return fncall1(f, 1);
}
alloc_init();
syscall(60, m());
```

`_ie_wide_name` (`ctrl.cyr`) asks for a local and for a global and not for a capture. Three lines, and they refuse what compiles (question 3).

## C. Receivers that a reader does not know

**C1. A method that returns an f64, on a receiver in parentheses.** Exit **0** with the warning *integer arithmetic with an f64 right operand*,
want 3. `var x = l.f(5);` is an f64; `(l).f(5)` and `(*lp).f(5)` leave `x` an integer:

```cyrius
struct S { a: i64; b: i64; }
impl S { fn f(self, k: i64): f64 { return 1.5; } }
fn m(): i64 { var l = S { 1, 2 }; var x = (l).f(5); return f64_to(x * 2.0); }
syscall(60, m());
```

The untyped declaration's reader (what sets `_ti_inferred_sid`, `src/frontend/parse/decl/var.cyr`) takes a name as the receiver, and no `(`.

**C2. A method with its list on `(*pp)`, in a generic.** *multi-value destructure needs a call on the right-hand side*, where the generic is
written, called or not. `(*pp).m(5)` without the list is right since 6.8.6 and exits 15:

```cyrius
struct S { a: i64; b: i64; }
impl S { fn m<A>(self, x: A): (i64, i64) { return (1, x); } }
fn g<T>(pp: **T): i64 { var a, b = (*pp).m<i64>(5); return a * 10 + b; }
fn m(): i64 { var l = S { 1, 2 }; var p: *S = &l; return g(&p); }
syscall(60, m());
```

The scan that finds a use of `T` as a struct does not take `(*pp).m<..>` for one, so the body is judged at an i64.

**C3. A forwarder of a `: stack` pair that stands below its caller, on a dereferenced call.** SIGSEGV, with no message; want 4. `gp.rg(3)` and
`(*pp).rg(3)` in `fw` are right since 6.8.6, and `var v = (*gpf()).rg(3)?;` in `q` itself is:

```cyrius
enum R: stack { OK(v); ER(e); }
struct S { a: i64; b: i64; }
struct O { k: i64; }
impl S { fn rg<V>(self, x: V): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
impl O { fn rg<V>(self, x: V): i64 { return x; } }
var g: S = S { 1, 2 };
fn gpf(): *S { return &g; }
fn q() { var v = fw()?; return OK(v); }
fn fw() { return (*gpf()).rg(3); }
fn m(): i64 { var t, v = q(); return t * 100 + v; }
syscall(60, m());
```

`_tok_mch_whead` (`src/frontend/parse/decl/vector.cyr`) asks for the pointee of a name behind the `*` (`_tok_ta_pderef`). `(*gpf())`, a field
declared `*S`, `(*(&g))` and `(gp + 0)` are not asked: the readers that `_mch_dsid` has in the parser would answer them.

**C4. A method that returns a vector, on a receiver in parentheses, where a number is wanted.** Exit **9**, a lane, with no message. `tk(s.vv(5))`
is *a vector value cannot be passed to an integer parameter*. A field (`o.a = (s).vv(5);`) is the same:

```cyrius
struct S { a: i64; b: i64; }
impl S { fn vv(self, k: i64): i64v2 { var v: i64v2; store64(&v, k); store64(&v + 8, 9); return v; } }
fn tk(n: i64): i64 { return n; }
fn m(): i64 { var s = S { 1, 2 }; return tk((s).vv(5)); }
syscall(60, m());
```

The checks of a vector's result read the receiver by its name (`_recv_sid`). It refuses what compiles, as `s.vv(5)` is refused (question 4).

## D. A list of type arguments, and what stands behind it

**D1. `width(o.m(pn) + 1)`, a step on what a generic method returns.** Exit **84** (88 with 6.8.5), want 44, with no message: `width` runs at an
i64 for the first and at an i32 for the second. With its list written out, `o.m<i32>(pn) + 1`, it is the same; a function that is no method is
right:

```cyrius
struct S { a: i64; b: i64; }
impl S { fn m<T>(self, p: *T): *T { return p; } }
fn width<T>(p: *T): i64 { return sizeof(T); }
fn m(): i64 { var o = S { 1, 2 }; var n: i32 = 7; var pn: *i32 = &n; return width(o.m(pn) + 1) * 10 + width(o.m(pn)); }
syscall(60, m());
```

`_hl_cw` (`src/frontend/parse/decl/handle.cyr`) reads a method step from its template (`_fn_ret_ps`). It needs what `_gen_call_word` does for a
free call, at the step's binding (`_mch_bind`). ⚠ It feeds the refusals of 6.8.6's D1 as well, so it wants a comparison of its own.

**D2. A vector stored through a destination that is a call with two type arguments.** Exit **9**, a lane, with no message. `idp2(&o, 1).a = mv(5);`
is *vector return type does not match the assigned variable*:

```cyrius
struct S { a: i64; b: i64; }
fn mv(k: i64): i64v2 { var v: i64v2; store64(&v, k); store64(&v + 8, 9); return v; }
fn idp2<T, U>(x: *T, y: U): *T { return x; }
fn m(): i64 { var o = S { 3, 4 }; idp2<S, i64>(&o, 1).a = mv(5); return o.a; }
syscall(60, m());
```

`_vsl_comma` (`src/frontend/parse/decl/vector.cyr`) takes the list's comma for the one of `a, b = ..`. To repair: step over the list with
`_targs_copen`, as `_slit_eend` does since 6.8.6. It refuses what compiles, as the same store without the list is refused.

**D3. The same comma, beside a program's own `struct cstring`.** *missing struct field in initializer* at the literal in the library's file. With
`w_two(1, 2)`, no list, it exits 19:

```cyrius
# lib/wlib.cyr
struct W { n: i64; q: cstring; }
fn w_two<A, B>(a: A, b: B): i64 { return a * 10 + b; }
fn w_mk(): i64 { var w = W { w_two<i64, i64>(1, 2), "abc" }; return sizeof(W); }
```

```cyrius
# the program
struct cstring { a: i64; b: i64; c: i64; }
include "lib/wlib.cyr"
fn m(): i64 { var c = cstring { 1, 2, 3 }; return w_mk() + c.c; }
syscall(60, m());
```

`_csn_items` (`src/frontend/parse/types/own_cstring.cyr`) counts a literal's elements by their commas and steps over no list, so the `"abc"` is
not found at the place of `q`, and the library's `cstring` is taken for the program's struct.

**D4. A dereferenced call with a closure among its arguments, whose body is a block.** *a field is read only from a struct value - the value in these
parentheses is not a struct (or a pointer to one)*; want 6. `mkpq(..).b`, and a closure `|d| d + 3` there, are right:

```cyrius
struct P { a: i64; b: i64; }
var gg: P = P { 5, 6 };
var gn = 0;
fn mkpq(k: i64): *P { return &gg; }
fn ap(c, k: i64): i64 { return fncall1(c, k); }
fn m(): i64 { return (*mkpq(ap(|d| { gn = 2; return 4; }, 1))).b; }
alloc_init();
syscall(60, m());
```

The parentheses are typed by their tokens, and that reading ends at the first `;`, here the one in the closure's body. The reader was not looked for.

## E. A struct that is read as its first word

`t + 1` with a `t: P` over 8 bytes looks for `P_add` and is refused where there is none, and `mk() & 127` is *a struct value cannot be used as an
integer - 'mk' returns the struct 'P'*. Two neighbours are not asked, and nothing is said.

**E1. The struct on the right of an integer, and behind a unary operator.** Exit **6**, the first word plus 1. `-t`, `~t` and `!t` read the first
word in the same way:

```cyrius
struct P { a: i64; b: i64; }
fn m(): i64 { var t: P = P { 5, 6 }; return 1 + t; }
syscall(60, m());
```

**E2. In the body of an expression closure.** Exit **5**; in a function `return mk() & 127;` is refused:

```cyrius
struct P { a: i64; b: i64; }
fn mk(): P { var t: P = P { 5, 6 }; return t; }
fn m(): i64 { var f = |z| mk() & 127; return fncall1(f, 1); }
alloc_init();
syscall(60, m());
```

## F. The compile time of nested calls of a generic method

Not a wrong value. Calls of a generic method with TWO type parameters inside each other, both bound by one argument, double the compiler's work at
each depth: 16 deep takes 5.6 G instructions, and 3.4 G with 6.8.5. With one type parameter 6.8.6 is fast (CHANGELOG [6.8.6]).

## The questions

1. **A1:** is `{ fncall1(&mt, 6) } else { 5 }` refused with it? It gives the struct's first word today.
2. **A2, A3:** one rule for `fncallN(&f, ..)`, `callptr(&f, ..)` and `f(..)` beside an integer: refuse all three, or leave the first as a word.
3. **B:** refuse a captured vector as a branch, as in the function.
4. **C4, D2:** refuse the vector where it is refused for the other spelling.
5. **E1, E2:** refuse the struct where it is refused for the other spelling.

Each refuses programs that compile today, with a value that is no lane, an address, or a crash behind most of them.

## Acceptance

- A1, A2: the program is refused once, at the branch, or gives the struct; no SIGSEGV. A3, B, C4, D2, E1, E2: as the user answers, once, at the value.
- C1 exits 3, C2 15, C3 4, D1 44, D3 19, D4 6. The spelling that is right today keeps its bytes.
- On every target, in a function, at top level, in a closure and in a generic, each line compared with its twin.
