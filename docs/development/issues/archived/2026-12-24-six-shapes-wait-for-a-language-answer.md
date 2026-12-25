# Six shapes one rule refuses and the shape beside it takes: each waits for a language answer — RESOLVED

> ✅ **RESOLVED in v6.8.4** (the user's D3 – D8, one round, 2026-12-25). Rows 1 to 5 are refused, each once, at its place and in the words of the shape beside it: a second `var` in a top-level block, a struct over 8 bytes into an enum, `cstring`, `Vec`, `Result`, `Option` or `Tagged` parameter, a struct literal under a declared type that is no struct, a parameter named twice, and a stray `;` in an if value's branch of a generic that nothing calls. Row 6 compiles: a global's type may name a struct below it. Rows: `one_declaration_per_scope.sh`, `struct_and_word_arguments.tcyr`, `struct_literal_type_refused.sh`, `parameter_named_once.sh`, `stub_body_type_checked.sh`, `zone_literal_above_its_struct.sh`. CHANGELOG [6.8.4])

**Status:** ✅ **RESOLVED in v6.8.4** (see the banner). Was: 🟡 **OPEN** — each row reproduced 2026-12-24 on 6.8.1 and on 6.8.2's compiler, x86_64 Linux: the same on both.
**Placement:** 6.8.4 — the language lane (placed at the 6.8.4 open, 2026-12-25) — never 7.x.
**Decision (user, 2026-12-25, at the 6.8.4 open):** D3 - D8 — rows 1, 2, 3, 4 and 5 are refused, as the shape beside each is; row 6 is accepted.
**Discovered:** 2026-12-23 and 24, lane lang of 6.8.2 and its review, beside D2, D4 and the literal above its struct.
**Severity:** Low — no program computes what its author did not write but for rows 2 and 3, where a struct is read as its first word or
a declared `i64` is a struct.
**Affects:** every target; the front end is shared.

## Summary

6.8.2 made four rules hold everywhere their text reaches. Beside them stand six shapes the guide's text would refuse, or take, and the
compiler does the other thing. Answering any of rows 1 to 5 with "refuse" stops programs that compile today, so each is the user's
question. Nothing here is a crash or a wrong emission.

## The shapes

| # | Program | Today | The shape beside it |
|---|---|---|---|
| 1 | `if (q == 2) { var y = 7; var y = 3; q = y; }` at top level, and `var y = 7; var a, y = pr();` there | compiles, a new variable (3) | in a fn: `duplicate variable` (D2). The guide says such a block's `var` is "exactly like a `var` in a function body" |
| 2 | `fn h(x: C): i64 { return x; }` with `C` an enum, then `h(s)` with `s` a struct of three words | compiles, x is the struct's first word | `x: i64`: refused, "a struct value cannot be passed to an integer parameter" |
| 3 | `var x: i64 = Foo { 1, 2, 3 };` | compiles, and x is a `Foo` (`x.b` is 2) | `var x: i64 = l;` with `l` a `Foo`: refused |
| 4 | `fn m<X>(x: X): i64 { var v = if (x.a == 1) { x.b ; } else { 2 }; .. }`, called by nothing | compiles | with `2 ;` in the branch: refused, "holds one expression, without ';'" (6.8.1's D4) |
| 5 | `fn f(y, y)`, `\|y, y\|`, `fn m(self, self)` | compiles, the last one is read | a second `var y` in the body: `duplicate variable` |
| 6 | `var GL: Foo = Foo { 1, 2, 3 };` above `struct Foo` | refused, "type 'Foo' is declared after its use" | `var GL = Foo { 1, 2, 3 };` there: compiles since 6.8.2 |

## Reproduction

```
var q = 1; q = 2; if (q == 2) { var y = 7; var y = 3; q = y; } syscall(60, q);          # 1: exits 3

struct P3 { a: i64; b: i64; c: i64; }                                                   # 2: exits 9
enum C { A; B; }
fn h(x: C): i64 { return x; }
fn m(): i64 { var s = P3 { 9, 2, 3 }; return h(s); }
syscall(60, m());

struct Foo { a: i64; b: i64; c: i64; }                                                  # 3: exits 2
fn m(): i64 { var x: i64 = Foo { 1, 2, 3 }; return x.b; }
syscall(60, m());

fn m<X>(x: X): i64 { var v = if (x.a == 1) { x.b ; } else { 2 }; return 0; }            # 4: exits 0
syscall(60, 0);

fn f(y, y): i64 { return y; }                                                           # 5: exits 2
syscall(60, f(1, 2));

var GL: Foo = Foo { 1, 2, 3 };                                                          # 6: refused at 1:9
struct Foo { a: i64; b: i64; c: i64; }
syscall(60, GL.b);
```

## What an answer needs

- Rows 1, 2, 3 and 5: refuse as the shape beside it is, or say in the guide that they compile and what they mean. For each, first count the
  corpus and the twelve folds: a refusal is a migration row.
- Row 4: 6.8.1's D4 left every use of a `T` value to the instance; a `;` in the branch is no use of the value. One check, in the branch's
  parse (`src/frontend/parse/expr/`, `_br_*`).
- Row 6: let the annotation wait for its struct as the literal does (`src/frontend/parse/decl/struct_lit.cyr`). `*Foo` and `Foo[2]` above the
  struct are the same question.
