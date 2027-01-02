# More questions on what a few spellings mean: an if-expression of inline `Str`s, a number for a `cstring`, and four more

**Status:** 🟡 **OPEN** — each program below was run with 6.8.8 and with 6.8.9's tree on x86_64, 2027-01-01. Both give the same, but for
the sixth, which 6.8.9 refuses.
**Placement:** 6.8.10 (agent default, 2027-01-01: the answers are the user's, in the round at its open; 6.8.9's was closed when these were met)
**Discovered:** 2027-01-01, by the work on [6.8.9's questions](archived/2026-12-31-questions-on-what-a-few-spellings-mean.md)
**Severity:** Low to medium: a wrong value (1, 5) or a crash (4) with no message, a number taken for a text (2, 3)
**Affects:** cycc 6.8.8 and 6.8.9, every target: the causes are in the front end, and the fifth is in `lib/str.cyr`

## Summary

6.8.9 settled what a struct, a `Str`, a number and a float are in the places that 6.8.8 had left. These six lie beside those answers. Each
one changes what a program gives or what compiles, so each is a question. **Nothing here is decided.** The recommendations are the
implementers'.

The programs need `lib/syscalls.cyr`, `string`, `alloc`, `fmt` and `str`.

## The items

**1. An if-expression of inline `Str`s, where a handle is made.** Exits **4**; 7 would be right.

```cyrius
fn sl(s: Str): i64 { return str_len(s) == 3; }
fn f(c): i64 {
    var u = Str { "abc", 3 };
    var v = Str { "de", 2 };
    var h: Str = if (c) { u } else { v };
    return sl(h) + sl(if (c) { u } else { v }) * 2 + sl(u) * 4;
}
syscall(60, f(1));
```

h and the argument get the address of the text and not of the header, so the length is read out of the text, with no message. `var h: Str = u;`
and `sl(u)` are right, and so is `if (c) { &u } else { &v }`. `w.s = if (c) { u } else { v };` with a `Str` field s is the same. Into an inline
`Str`, `t = if (c) { u } else { v };` copies the one that is chosen since 6.8.9. The guide says what happens, under *Assigning a `Str`*.

*Recommended:* each branch gives its header, as `var h: Str = u;` does. Where the header would outlive its frame, in a global or a `return`, it is
refused, as `G = u;` is.

**2. A number in a `cstring`'s place that is no argument.** Exits **1**: every line is taken with no message.

```cyrius
struct R { c: cstring; n: i64; }
fn f(): i64 { var s: cstring = 42; var r = R { 42, 1 }; r.c = 1.5; return s == 42; }
syscall(60, f());
```

`return 42;` from a function `: cstring` is taken too. As an argument both numbers are refused, `g(42)` since 6.5.2 and `g(1.5)` since 6.8.9.

*Recommended:* refuse them in the argument's words. 0 stays, as the null of a `cstring`.

**3. A number as an argument for a `cstring` that is no bare literal**, where the function has no `_int` sibling. Exits **1**.

```cyrius
fn g(s: cstring): i64 { return s == 0 - 5; }
syscall(60, g(-5));
```

`g(5)` is refused, and so is `g(1 + 2)`, as *integer literal 1*. `g(-5)`, and `g(K)` with `const K = 7;`, compile.

*Recommended:* refuse every constant but 0, and name the value that is passed: *integer literal 3*.

**4. The name of an integer for a tuple parameter.** Crashes, compile rc 0.

```cyrius
fn t(y: (i64, i64)): i64 { return y.0 + y.1; }
fn m(n: i64): i64 { return t(n); }
syscall(60, m(7));
```

A name may hold an address, and that is why it passes (the decision of 2026-10-18, which 6.8.9 ended for floats alone): with
`var a = (3, 4); var n: i64 = &a;` the call is right. But `n: i32` and `n: bool` pass as well, and neither can hold an address.

*Recommended:* leave an `i64` and a name without a type as they are. Refuse a name, a field and a call of an integer type of less than 8 bytes, and a `bool`.

**5. `println(str_cstr(s))` prints an address.** So in every release from 6.8.0 on, and the program exits 0.

```cyrius
alloc_init();
var s = str_from("abc");
println(str_cstr(s));
syscall(60, 0);
```

`str_cstr` is declared `: i64`, and `println` prints a number for a call that is declared one. `println(s)` prints `abc`. The compiler's own hint for a
`Str` where a `cstring` is wanted says to write `str_cstr(..)`.

*Recommended:* declare it `fn str_cstr(s): cstring`. Tried on 6.8.9's tree: the program prints `abc`, and no other source of the tree (every `.cyr`,
`.tcyr`, `.bcyr` and `.fcyr` of `lib/`, `tests/tcyr/`, `programs/`, `benches/`, `fuzz/` and the CLI) gives another program or another message. The folds and vidya's examples were not tried.
What it changes for others: `var x: Str = str_cstr(s);` is refused then, and a program that printed the address prints the text.

**6. `var q: *S = if (c) { h } else { k };` of two handles.** Refused since 6.8.9, *an if expression branch cannot be a struct value where a '\*C' is
wanted*. Through 6.8.8 it compiled and crashed where the struct has 8 bytes or less.

```cyrius
struct C { a: i64; }
fn f(c): i64 {
    var x = C { 3 }; var y = C { 4 };
    var h: C = &x; var k: C = &y;
    var q: *C = if (c) { h } else { k };
    return q.a;
}
syscall(60, f(1));
```

`var q: *C = h;` is the handle's address. Shall the if-expression be the address of the handle that it chooses? Valid programs rely on the other reading
one line on: with a q that is a pointer already, `q = if (c) { h } else { k };` copies the struct into what q points at.

*Recommended:* leave it refused. The message names the way: `var ph: *C = h; var pk: *C = k; var q: *C = if (c) { ph } else { pk };`.
Beside it, `var q: *C = mk(3);` with `fn mk(n): C` of 8 bytes or less still compiles with the warning *assigning non-pointer to typed pointer* and crashes at
`q.a`. A call that gives another struct is refused there since 6.8.9.

## Workaround

1 `&u` and `&v` in the branches · 2, 3 nothing to write, the value is no text · 4 pass the tuple · 5 `println(s)`, or `var p: cstring = str_cstr(s); println(p);`
· 6 pointers in the branches, or `var q: C = mk(3);` for the call.

## Acceptance

Each item has an answer, and a row that holds it in `tests/gates/frontend/refused_in_every_spelling.sh`, `spelling_twins.sh` or
`overload_arity_dispatch.sh`, or the guide says that it stays.
