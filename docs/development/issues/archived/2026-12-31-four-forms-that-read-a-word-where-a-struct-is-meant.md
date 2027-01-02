# Four forms that read a word where a struct is meant — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.9**, each as proposed (the user, 2027-01-01, Q7, Q1 and Q9):
1. `t = if (c) { a } else { b };` copies the `Str` that it chooses (347e6e989): the program exits 3. It ends the decision D15 of 6.7.15. Into a handle, `var h: Str = if ..`, inline `Str`s in the
branches still give the address of their bytes: that is [a question of its own](../2027-01-01-more-questions-on-what-a-few-spellings-mean.md).
2. `MT { &t2, 1 }` copies t2, and the address of another struct is refused (b70fa65f6): exit 1, for `m.t.a` is 7.
3. The operator is refused, *declare it 'x: P3' or 'x: \*P3', and read its fields* (795d17f3b).
4. `callptr(p, x)?` is refused in a program that has a `: stack` enum (75735b549).
Rows SH and LP of tests/gates/frontend/spelling_twins.sh, LZ and UO of refused_in_every_spelling.sh, V of propagation_by_enum.sh. Of 3,501 sources (this tree, the folds, vidya's examples) thirteen are newly
refused by this release, all of them cyrius's own tests. CHANGELOG [6.8.9].
Was: 🟡 **OPEN** — each program below was run with 6.8.7 and with 6.8.8's tree, 2026-12-31, on x86_64, and with the
new compiler on aarch64, riscv64 and cx too: the same answers in each.
**Placement:** 6.8.9 (agent default, 2026-12-31: with what 6.8.8 leaves open; the user's to change)
**Discovered:** 2026-12-31, by 6.8.8's work on what one spelling refuses
**Severity:** Medium: a wrong value with no message (2, 3) or with a warning (1), a crash with no message (4)
**Affects:** cycc 6.8.7 and 6.8.8, every target; the causes are in the front end

## Summary

6.8.7 and 6.8.8 hold a struct's place to its type in nearly every spelling. These four are left. Each one could be changed
with a few lines, and each changes what a program gives or whether it compiles, so the meaning comes first.

## Reproduction

The programs need `lib/syscalls.cyr`, `alloc`, `str` and `fnptr`. Leave `lib/tagged.cyr` out of the fourth: it declares an
`Option` and an `Either`, and with them 6.8.8 refuses the line.

**1. An if-expression of two `Str` handles is one word.** Exits **0**, with the warning *assigning non-pointer to typed
pointer*. With `if (c) { t = a; } else { t = b; }` it exits 3.

```cyrius
fn f(a: Str, b: Str, c): i64 { var t = Str { "", 0 }; t = if (c) { a } else { b }; return t.len; }
alloc_init(); syscall(60, f(str_from("abc"), str_from("de"), 1));
```

The address of the chosen header goes into `t.data`, and `t.len` stays. 6.7.15's D15 settled it so, and the guide says it.
Since 6.8.8 the same line copies when a branch is `&u` or a `*Str` (the user's E1), so the handles are the one form left.

**2. A nested struct of one field takes an address for that field.** Exits **11**, with no message: `m.t.a` holds the
address of t2. With `var p: *T = &t2;` and `MT { p, 1 }` the struct is copied.

```cyrius
struct T { a: i64; }
struct MT { t: T; n: i64; }
var t2: T = T { 7 };
fn f(): i64 { var m = MT { &t2, 1 }; return (m.t.a == &t2) * 10 + m.n; }
syscall(60, f());
```

A literal's elements may stand flat, leaf by leaf, so `&t2` is a valid word for the leaf `a`. Or it is a struct's address,
which 6.8.7's D4 copies everywhere else. `MT { &z, 1 }` with a z of another struct goes in as a word too, where the name of
a `*Z` is refused. With two fields in T the line is *missing struct field in initializer*.

**3. An operator whose function has an untyped first parameter.** Exits **2**: `p - q` passes p's address, and
`P3_sub(p, q)`, the same function by its name, p's first word.

```cyrius
struct P3 { a: i64; b: i64; c: i64; }
fn P3_sub(x, y: P3): i64 { return x; }
var g: P3 = P3 { 5, 1, 2 };
fn f(p: P3, q: P3): i64 { return (p - q == 5) + (P3_sub(p, q) == 5) * 2; }
syscall(60, f(g, g));
```

With `x: i64` the call is refused, *a struct value cannot be passed to an integer parameter*, and the operator passes the
address. The question is asked in [the other file of this day](2026-12-31-questions-on-what-a-few-spellings-mean.md), item 1.

**4. `callptr(p, x)?` on a function that gives a pair, in a program with neither an `Option` nor an `Either`.** SIGSEGV,
compile rc 0. `callptr(&mk, 3)?` is right.

```cyrius
enum R: stack { Fine(v); Bad(e); }
fn mk(n) { if (n > 5) { return Bad(9); } return Fine(n); }
fn f(p) { return callptr(p, 3)?; }
syscall(60, f(&mk));
```

The function behind a variable is not known, so `?` reads its result as a box, and the tag is read as an address. A program
that has an `Option` or an `Either` is refused there by name (6.8.8, b5). One that has neither is not, for a box through a
variable is valid and such programs exist. A function declared `: Result` that only hands such a call on is the same.

## Proposed fix

1. Copy, as with `&u`: a few lines in `_hl_psrc_ie` (`src/frontend/parse/decl/handle.cyr`). It ends D15 for `Str` handles.
2. Copy where the element is the address of the nested struct's own type, and refuse another struct's address.
3. With the other file's item 1.
4. Refuse it by name in every program, as in one with an `Option`. ⚠ That stops a box through a variable from compiling:
   `var r = callptr(p, x); var v = r?;` is the way out there.

## Workaround

1: assign in each branch. 2: `MT { p, 1 }` with a `*T`. 3: give the parameter its type. 4: `var t, v = callptr(p, 3);`.

## Acceptance

Each program gives what is decided, with rows in `tests/gates/frontend/spelling_twins.sh` or `refused_in_every_spelling.sh`,
and no source of the tree, the folds and vidya's examples is newly refused without being named.
